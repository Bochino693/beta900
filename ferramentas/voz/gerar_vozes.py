#!/usr/bin/env python3
"""Gera as vozes do jogo a partir de ferramentas/voz/falas.json.

Cada fala vira audio/vozes/<chave>.ogg (OGG Vorbis mono) — ou
audio/vozes/<voz>/<chave>.ogg para o ala, que tem duas vozes — mais
<mesmo nome>.boca.json com a envoltória da boca (abertura 0..255 a 50 quadros
por segundo), que scripts/voz.gd usa para o lip-sync.

Síntese: TTS Kokoro (kokoro-onnx, Apache 2.0) em pt-br, com o vetor de estilo
de cada personagem misturado (pelo menos 70% de voz PT, para o sotaque) e a
velocidade própria. Depois o ffmpeg muda o tom (rubberband), aplica o efeito
do personagem (rádio nas transmissões da tripulação; eco, coro, robô,
distorção nos vilões) e normaliza o volume.

Uso (com o Python que tem kokoro-onnx, soundfile e numpy):
    python -I ferramentas/voz/gerar_vozes.py --modelo DIR_DO_KOKORO
        [--personagem vega,lira] [--limite N] [--refazer] [--listar]
DIR_DO_KOKORO tem kokoro-v1.0.onnx e voices-v1.0.bin (ou use KOKORO_MODELO).
Falas que já têm o .ogg e o .boca.json são puladas (rode em lotes).
"""

import argparse
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.dirname(os.path.dirname(AQUI))
FALAS = os.path.join(AQUI, "falas.json")

SR = 24000          # taxa do Kokoro
FPS_BOCA = 50       # quadros por segundo da envoltória da boca
QUALIDADE_OGG = "3"  # libvorbis -q:a (≈ 40 kbps em mono 24 kHz)

# -----------------------------------------------------------------------------
#  Efeitos (cadeias do ffmpeg -af). "{fx}" de cada perfil escolhe uma delas.
# -----------------------------------------------------------------------------
RADIO = ("highpass=f=260,lowpass=f=3900,"
         "acompressor=threshold=-22dB:ratio=3:attack=4:release=90:makeup=2,"
         "asoftclip=type=tanh:threshold=0.9,equalizer=f=1800:t=q:w=1.2:g=3")
RADIO_FRACO = ("highpass=f=420,lowpass=f=2700,tremolo=f=4.5:d=0.35,"
               "acompressor=threshold=-24dB:ratio=4:attack=4:release=90:makeup=3,"
               "asoftclip=type=tanh:threshold=0.7")
SALA = "aecho=0.85:0.6:38|67:0.10|0.06"
EFEITOS = {
    "limpo": "",
    "sala": SALA,
    "radio": RADIO,
    "radio_fraco": RADIO_FRACO,
    # vilões e máquinas
    "abismo": "equalizer=f=110:t=q:w=1:g=5,aecho=0.8:0.7:70|140|260:0.32|0.2|0.1,lowpass=f=6000",
    "colmeia": "vibrato=f=34:d=0.12,chorus=0.6:0.8:22|31:0.35|0.3:0.25|0.35:2|2.6,highpass=f=140",
    "pirata": RADIO + ",acrusher=bits=10:mode=log:aa=1:samples=1,aecho=0.8:0.5:24:0.15",
    "nebulosa": "chorus=0.55:0.85:45|60|75:0.4|0.32|0.28:0.3|0.4|0.5:1.5|2|2.5,aecho=0.8:0.75:180|360:0.35|0.2",
    "maquina": ("afftfilt=real='hypot(re,im)*cos(0.3)':imag='hypot(re,im)*sin(0.3)':win_size=512:overlap=0.75,"
                "aecho=0.8:0.85:7|13:0.35|0.25,equalizer=f=120:t=q:w=1:g=4"),
    "fornalha": ("equalizer=f=90:t=q:w=1:g=6,acompressor=threshold=-20dB:ratio=4:makeup=3,"
                 "asoftclip=type=tanh:threshold=0.6,aecho=0.8:0.8:11|23:0.3|0.2"),
    "fogo": ("equalizer=f=100:t=q:w=1:g=5,acompressor=threshold=-22dB:ratio=5:makeup=4,"
             "asoftclip=type=tanh:threshold=0.5,aecho=0.8:0.6:55|110:0.25|0.15"),
    "fortaleza": "equalizer=f=100:t=q:w=1:g=4,aecho=0.85:0.8:120|240|420:0.3|0.2|0.12",
    "gelo": ("highpass=f=120,equalizer=f=6500:t=q:w=1:g=4,flanger=delay=2:depth=3:speed=0.25:width=60,"
             "aecho=0.85:0.8:150|300:0.3|0.18"),
    "plasma": "flanger=delay=1:depth=4:speed=0.8:regen=20:width=70,acrusher=bits=12:mode=log:aa=1,aecho=0.8:0.6:30:0.2",
    "escaravelho": "equalizer=f=110:t=q:w=1:g=5,tremolo=f=11:d=0.25,aecho=0.8:0.75:90|200:0.3|0.18",
    "cristal": "chorus=0.6:0.9:18|27|39:0.4|0.35|0.3:0.4|0.5|0.6:2|2.5|3,aecho=0.85:0.8:130|260:0.3|0.18,equalizer=f=5000:t=q:w=1:g=3",
    "arquiteto": "aphaser=in_gain=0.6:out_gain=0.9:delay=2.5:decay=0.35:speed=0.3,aecho=0.85:0.7:60:0.18",
    "arauto": "equalizer=f=95:t=q:w=1:g=5,chorus=0.6:0.85:30|47:0.35|0.3:0.3|0.4:1.5|2,aecho=0.85:0.8:170|340|600:0.35|0.22|0.12",
    "trono": "equalizer=f=100:t=q:w=1:g=4,aecho=0.85:0.85:160|330|640:0.35|0.24|0.14",
    "computador": ("highpass=f=200,lowpass=f=6500,flanger=delay=0.6:depth=0.8:speed=3:width=40,"
                   "acompressor=threshold=-20dB:ratio=3:makeup=2"),
}

# -----------------------------------------------------------------------------
#  Perfis: mistura de estilos (pesos), velocidade, tom (semitons), efeito.
#  "coro": várias vozes ao mesmo tempo (lista de perfis parciais + atraso ms).
#  "fx" pode ser um dicionário {contexto: efeito} — contexto "cinematica"
#  (prólogo/final, ao vivo), "fraco" (sinal fraco) ou "transmissao".
# -----------------------------------------------------------------------------
TRIPULACAO = {"cinematica": "sala", "fraco": "radio_fraco", "transmissao": "radio"}
PERFIS = {
    "narrador": {"mistura": {"pm_santa": 0.8, "bm_george": 0.2}, "vel": 0.93, "tom": -1.0, "fx": "sala",
                 "descricao": "narrador grave e pausado"},
    "vega": {"mistura": {"pf_dora": 0.75, "bf_isabella": 0.25}, "vel": 0.97, "tom": -1.5, "fx": TRIPULACAO,
             "descricao": "almirante, mulher madura e firme"},
    "lira": {"mistura": {"pf_dora": 0.75, "af_bella": 0.25}, "vel": 1.05, "tom": 1.5, "fx": TRIPULACAO,
             "descricao": "cientista jovem, rápida"},
    "ayla_moreno": {"mistura": {"pf_dora": 0.7, "af_sky": 0.3}, "vel": 1.08, "tom": 0.7, "fx": TRIPULACAO,
                    "descricao": "a ala (jogador homem), piloto enérgica"},
    "caio_moreno": {"mistura": {"pm_alex": 0.75, "am_michael": 0.25}, "vel": 1.06, "tom": 0.0, "fx": TRIPULACAO,
                    "descricao": "o ala (jogadora mulher), piloto enérgico"},
    "piloto_homem": {"mistura": {"pm_alex": 0.8, "am_liam": 0.2}, "vel": 1.04, "tom": -0.5, "fx": TRIPULACAO,
                     "descricao": "protagonista (não fala hoje)"},
    "piloto_mulher": {"mistura": {"pf_dora": 0.8, "af_nova": 0.2}, "vel": 1.04, "tom": 0.0, "fx": TRIPULACAO,
                      "descricao": "protagonista (não fala hoje)"},
    "fenix_2": {"mistura": {"pm_santa": 0.7, "am_eric": 0.3}, "vel": 1.06, "tom": 0.5, "fx": TRIPULACAO,
                "descricao": "piloto da esquadra Fênix"},
    "salazar": {"mistura": {"pf_dora": 0.75, "bf_alice": 0.25}, "vel": 0.98, "tom": -2.5, "fx": TRIPULACAO,
                "descricao": "capitã veterana, voz grave"},
    "computador": {"mistura": {"pf_dora": 0.8, "af_alloy": 0.2}, "vel": 1.02, "tom": 0.5, "fx": "computador",
                   "descricao": "sensores e sistemas da X-1"},
    # vilões
    "talassor": {"mistura": {"pm_santa": 0.72, "am_onyx": 0.28}, "vel": 0.86, "tom": -5.0, "fx": "abismo",
                 "descricao": "titã do mar, grave com eco de caverna submersa"},
    "vespa_rainha": {"mistura": {"pf_dora": 0.72, "af_nicole": 0.28}, "vel": 0.95, "tom": -1.0, "fx": "colmeia",
                     "descricao": "imperatriz da colmeia, zumbido e coro"},
    "fragata_corsaria": {"mistura": {"pm_alex": 0.72, "am_fenrir": 0.28}, "vel": 1.0, "tom": -2.5, "fx": "pirata",
                         "descricao": "capitão pirata em rádio sujo"},
    "olho_nebulosa": {"mistura": {"pm_santa": 0.75, "am_echo": 0.25}, "vel": 0.85, "tom": -3.0, "fx": "nebulosa",
                      "descricao": "entidade, coro etéreo e eco longo"},
    "grande_soldador": {"mistura": {"pm_santa": 0.72, "am_onyx": 0.28}, "vel": 0.9, "tom": -4.0, "fx": "maquina",
                        "descricao": "máquina, voz robotizada e metálica"},
    "encouracado_fornalha": {"mistura": {"pm_santa": 0.75, "bm_george": 0.25}, "vel": 0.9, "tom": -5.0,
                             "fx": "fornalha", "descricao": "encouraçado, grave saturado"},
    "ignar": {"mistura": {"pm_alex": 0.7, "am_fenrir": 0.3}, "vel": 0.92, "tom": -4.0, "fx": "fogo",
              "descricao": "senhor do fogo, distorcido"},
    "cometa_fortaleza": {"mistura": {"pm_santa": 0.7, "bm_lewis": 0.3}, "vel": 0.9, "tom": -3.0, "fx": "fortaleza",
                         "descricao": "fortaleza, eco enorme"},
    "borea": {"mistura": {"pf_dora": 0.75, "bf_alice": 0.25}, "vel": 0.88, "tom": -2.5, "fx": "gelo",
              "descricao": "serpente de gelo, fria e sibilante"},
    "arraia_plasma": {"mistura": {"pm_alex": 0.72, "am_puck": 0.28}, "vel": 0.95, "tom": -2.0, "fx": "plasma",
                      "descricao": "criatura elétrica, flanger e chiado"},
    "kheprax": {"mistura": {"pm_santa": 0.75, "am_onyx": 0.25}, "vel": 0.88, "tom": -5.0, "fx": "escaravelho",
                "descricao": "escaravelho colossal, grave trêmulo"},
    "hidra_cristal": {"coro": [({"pm_santa": 0.75, "am_onyx": 0.25}, -5.0, 0), ({"pf_dora": 0.75, "bf_emma": 0.25}, -1.0, 23),
                               ({"pm_alex": 0.75, "am_adam": 0.25}, 2.0, 41)],
                      "vel": 0.9, "fx": "cristal", "descricao": "hidra de três cabeças, coro cristalino"},
    "arquiteto": {"mistura": {"pm_alex": 0.75, "bm_daniel": 0.25}, "vel": 0.9, "tom": -2.0, "fx": "arquiteto",
                  "descricao": "vice-rei frio e calmo, leve phaser"},
    "arauto_supremo": {"mistura": {"pm_santa": 0.7, "bm_fable": 0.3}, "vel": 0.88, "tom": -4.0, "fx": "arauto",
                       "descricao": "arauto dos Imperadores, grave com coro e eco"},
    "imperadores": {"coro": [({"pm_santa": 0.72, "am_onyx": 0.28}, -4.0, 0),     # Kravos
                             ({"pf_dora": 0.72, "bf_emma": 0.28}, -2.0, 19),     # Nyxara
                             ({"pm_alex": 0.72, "bm_george": 0.28}, -3.0, 37)],  # Xerion
                    "vel": 0.86, "fx": "trono", "descricao": "os três Imperadores em coro, ameaçadores"},
}


def contexto(fala):
    if fala.get("origem", "").startswith("prologo.gd"):
        return "cinematica"
    titulo = fala.get("titulo", "").upper()
    if "SINAL FRACO" in titulo or "SINAL INTERCEPTADO" in titulo or fala["texto_falado"].startswith("..."):
        return "fraco"
    return "transmissao"


def efeito_de(perfil, fala):
    fx = perfil.get("fx", "limpo")
    if isinstance(fx, dict):
        fx = fx.get(contexto(fala), "limpo")
    return fx


# -----------------------------------------------------------------------------
#  Texto para o TTS (a chave continua sendo a do texto falado)
# -----------------------------------------------------------------------------
def preparar_tts(t):
    t = t.replace("…", "...")
    t = re.sub(r"\s*[—–]\s*", ", ", t)          # travessão: pausa curta
    t = re.sub(r",\s*([,.!?])", r"\1", t)
    t = t.replace("\n", " ")
    # palavras em CAIXA ALTA (gritos dos vilões) em minúsculas; siglas curtas ficam
    t = re.sub(r"\b([A-ZÁÉÍÓÚÂÊÔÃÕÇÀÜ]{4,})\b", lambda m: m.group(1).lower(), t)
    t = re.sub(r"(^|[.!?]\s+)([a-záéíóúâêôãõçàü])", lambda m: m.group(1) + m.group(2).upper(), t)
    return re.sub(r"\s+", " ", t).strip()


# -----------------------------------------------------------------------------
#  Áudio
# -----------------------------------------------------------------------------
def ffmpeg(*args):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *args],
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError("ffmpeg: " + r.stderr.strip()[-800:])


def estilo(k, mistura):
    import numpy as np
    total = sum(mistura.values())
    s = None
    for nome, peso in mistura.items():
        v = k.get_voice_style(nome).astype(np.float32) * (peso / total)
        s = v if s is None else s + v
    return s


def sintetizar(k, texto, mistura, vel, tom, wav):
    import numpy as np
    import soundfile as sf
    audio, sr = k.create(texto, voice=estilo(k, mistura), speed=vel, lang="pt-br")
    assert sr == SR, sr
    audio = np.asarray(audio, dtype=np.float32)
    pico = float(np.max(np.abs(audio))) if audio.size else 0.0
    if pico > 0:
        audio *= 0.9 / pico
    audio = np.concatenate([np.zeros(int(0.06 * SR), np.float32), audio, np.zeros(int(0.12 * SR), np.float32)])
    bruto = wav + ".bruto.wav"
    sf.write(bruto, audio, SR, subtype="FLOAT")
    if abs(tom) > 0.01:
        ffmpeg("-i", bruto, "-af", "rubberband=pitch=%.5f:pitchq=quality:transients=smooth" % (2 ** (tom / 12.0)),
               "-ar", str(SR), "-ac", "1", "-c:a", "pcm_f32le", wav)
        os.remove(bruto)
    else:
        os.replace(bruto, wav)


def voz_seca(k, perfil, texto, pasta):
    """WAV seco (sem efeito) da fala: uma voz ou o coro misturado."""
    import numpy as np
    import soundfile as sf
    seco = os.path.join(pasta, "seco.wav")
    if "coro" not in perfil:
        sintetizar(k, texto, perfil["mistura"], perfil["vel"], perfil.get("tom", 0.0), seco)
        return seco
    faixas = []
    for i, (mistura, tom, atraso) in enumerate(perfil["coro"]):
        w = os.path.join(pasta, "coro%d.wav" % i)
        sintetizar(k, texto, mistura, perfil["vel"], tom, w)
        a, _ = sf.read(w, dtype="float32")
        faixas.append(np.concatenate([np.zeros(int(atraso * SR / 1000), np.float32), a]))
    n = max(len(a) for a in faixas)
    mix = np.zeros(n, np.float32)
    for i, a in enumerate(faixas):
        mix[:len(a)] += a * (1.0 if i == 0 else 0.8)
    mix *= 0.9 / max(1e-6, float(np.max(np.abs(mix))))
    sf.write(seco, mix, SR, subtype="FLOAT")
    return seco


def envoltoria(wav):
    """Abertura da boca (0..1) por quadro, pela energia das vogais (250–2800 Hz)."""
    import numpy as np
    import soundfile as sf
    a, sr = sf.read(wav, dtype="float32")
    if a.ndim > 1:
        a = a.mean(axis=1)
    passo = sr // FPS_BOCA
    jan = 1024
    janela = np.hanning(jan).astype(np.float32)
    freqs = np.fft.rfftfreq(jan, 1.0 / sr)
    banda = (freqs >= 250) & (freqs <= 2800)
    n = int(math.ceil(len(a) / passo))
    pad = np.concatenate([np.zeros(jan // 2, np.float32), a, np.zeros(jan, np.float32)])
    e = np.zeros(n, np.float32)
    for i in range(n):
        q = pad[i * passo:i * passo + jan]
        if len(q) < jan:
            q = np.pad(q, (0, jan - len(q)))
        m = np.abs(np.fft.rfft(q * janela))
        e[i] = math.sqrt(float(np.mean(m[banda] ** 2)) + 1e-12)
    db = 20.0 * np.log10(e + 1e-9)
    # 0 dB = vogal forte (percentil 97); 22 dB abaixo, boca fechada
    ref = float(np.percentile(db, 97)) if n else 0.0
    v = np.clip((db - (ref - 22.0)) / 22.0, 0.0, 1.0) ** 1.6
    # suaviza um quadro (a boca não treme a 50 Hz)
    if n > 2:
        v = np.convolve(v, np.array([0.25, 0.5, 0.25], np.float32), mode="same")
    return [int(round(float(x) * 255.0)) for x in v]


def finalizar(seco, fx, ogg):
    cadeia = EFEITOS[fx]
    filtros = (cadeia + "," if cadeia else "") + "loudnorm=I=-17:TP=-1.5:LRA=9,aresample=%d" % SR
    os.makedirs(os.path.dirname(ogg), exist_ok=True)
    tmp = ogg + ".tmp.ogg"
    ffmpeg("-i", seco, "-af", filtros, "-ac", "1", "-ar", str(SR), "-c:a", "libvorbis", "-q:a", QUALIDADE_OGG, tmp)
    os.replace(tmp, ogg)


def duracao_ogg(ogg):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", ogg],
                       capture_output=True, text=True)
    try:
        return float(r.stdout.strip())
    except ValueError:
        return 0.0


def caminhos(fala):
    ogg = os.path.join(RAIZ, fala["arquivo"])
    return ogg, ogg[:-4] + ".boca.json"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--modelo", default=os.environ.get("KOKORO_MODELO", ""),
                    help="pasta com kokoro-v1.0.onnx e voices-v1.0.bin")
    ap.add_argument("--falas", default=FALAS)
    ap.add_argument("--personagem", default="", help="só estes (separados por vírgula)")
    ap.add_argument("--limite", type=int, default=0, help="no máximo N falas nesta rodada")
    ap.add_argument("--refazer", action="store_true", help="refaz mesmo as que já existem")
    ap.add_argument("--listar", action="store_true", help="só lista perfis e o que falta")
    a = ap.parse_args()

    with open(a.falas, encoding="utf-8") as f:
        falas = json.load(f)
    so = {x.strip() for x in a.personagem.split(",") if x.strip()}
    pendentes = []
    for fala in falas:
        if so and fala["personagem"] not in so:
            continue
        if fala["personagem"] not in PERFIS:
            print("sem perfil de voz:", fala["personagem"], file=sys.stderr)
            continue
        ogg, boca = caminhos(fala)
        if a.refazer or not (os.path.exists(ogg) and os.path.exists(boca)):
            pendentes.append(fala)
    if a.listar:
        for nome, p in PERFIS.items():
            print("%-22s %s" % (nome, p.get("descricao", "")))
        print("faltam %d de %d falas" % (len(pendentes), len(falas)))
        return
    if a.limite:
        pendentes = pendentes[:a.limite]
    if not pendentes:
        print("nada a gerar")
        return
    if not a.modelo:
        sys.exit("informe --modelo (ou KOKORO_MODELO)")
    from kokoro_onnx import Kokoro
    k = Kokoro(os.path.join(a.modelo, "kokoro-v1.0.onnx"), os.path.join(a.modelo, "voices-v1.0.bin"))
    t0 = time.time()
    total_s = 0.0
    for i, fala in enumerate(pendentes):
        perfil = PERFIS[fala["personagem"]]
        fx = efeito_de(perfil, fala)
        ogg, boca = caminhos(fala)
        t1 = time.time()
        pasta = tempfile.mkdtemp(prefix="voz_")
        try:
            seco = voz_seca(k, perfil, preparar_tts(fala["texto_falado"]), pasta)
            env = envoltoria(seco)
            finalizar(seco, fx, ogg)
        finally:
            shutil.rmtree(pasta, ignore_errors=True)
        dur = duracao_ogg(ogg)
        # a envoltória cobre o arquivo inteiro (o eco pode alongar um pouco)
        falta = int(math.ceil(dur * FPS_BOCA)) - len(env)
        if falta > 0:
            env += [0] * falta
        with open(boca, "w", encoding="utf-8") as f:
            json.dump({"fps": FPS_BOCA, "duracao": round(dur, 3), "boca": "".join("%02x" % v for v in env)}, f)
        total_s += dur
        print("[%d/%d] %-20s %-12s %5.1fs áudio em %5.1fs  %s" % (
            i + 1, len(pendentes), fala["personagem"], fx, dur, time.time() - t1, os.path.relpath(ogg, RAIZ)),
            flush=True)
    print("pronto: %d falas, %.0f s de áudio, em %.0f s" % (len(pendentes), total_s, time.time() - t0))


if __name__ == "__main__":
    main()

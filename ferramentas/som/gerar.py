#!/usr/bin/env python3
"""
GALÁXIA X — gerador offline da sonora (músicas, efeitos e ambientes).

Tudo é composto e sintetizado por código (numpy/scipy/numba); nada é baixado.
Saída: OGG Vorbis 48 kHz estéreo em audio/musica/ e audio/sfx/.

Uso (a partir da raiz do projeto ou desta pasta):
    python3 ferramentas/som/gerar.py                 # tudo
    python3 ferramentas/som/gerar.py --musica        # só as músicas
    python3 ferramentas/som/gerar.py --sfx           # só efeitos e ambientes
    python3 ferramentas/som/gerar.py titulo laser    # só os nomes dados
    python3 ferramentas/som/gerar.py --analise       # mede o que já existe (sem regerar)

Requer: Python 3, numpy, scipy, numba e ffmpeg (com libvorbis). Pillow é
opcional (imagens de espectrograma em ferramentas/som/_analise/).
Cada música é gerada uma por vez (pico de ~1-2 GB de RAM).
"""
from __future__ import annotations

import gc
import json
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)

import numpy as np  # noqa: E402

import analise  # noqa: E402
import dsp  # noqa: E402
from composicao import gravar_ogg, ler_audio  # noqa: E402

RAIZ = os.path.normpath(os.path.join(AQUI, "..", ".."))
DIR_MUSICA = os.path.join(RAIZ, "audio", "musica")
DIR_SFX = os.path.join(RAIZ, "audio", "sfx")
DIR_ANALISE = os.path.join(AQUI, "_analise")
ARQ_LOOPS = os.path.join(AQUI, "loops.json")

QUALIDADE_MUSICA = 4.0
QUALIDADE_SFX = 5.0


def _loops() -> dict:
    if os.path.exists(ARQ_LOOPS):
        with open(ARQ_LOOPS) as fh:
            return json.load(fh)
    return {}


def _salvar_loops(d: dict) -> None:
    with open(ARQ_LOOPS, "w") as fh:
        json.dump(d, fh, indent=1, sort_keys=True)


def gerar_musica(nome: str, imagens: bool = True) -> dict:
    from faixas import FAIXAS
    t0 = time.time()
    f = FAIXAS[nome]()
    print(f"[música] {nome}: {f.bpm} bpm, intro {f.intro} + corpo {f.compassos} compassos")
    mix, I, L, T = f.renderizar()
    final, lu = f.masterizar(mix, I, L)
    del mix
    gc.collect()
    if not f.loop:
        # corta o silêncio do fim
        # corta a cauda quando ela cai 50 dB abaixo do pico (com 0,6 s de fade)
        env = np.max(np.abs(final), axis=0)
        ult = np.nonzero(env > float(env.max()) * dsp.db(-50))[0]
        fim = min(final.shape[1], int(ult[-1]) + dsp.amostras(0.3)) if ult.size else final.shape[1]
        final = dsp.desvanecer(final[:, :fim].copy(), 0.0, 0.6)
    os.makedirs(DIR_MUSICA, exist_ok=True)
    caminho = os.path.join(DIR_MUSICA, nome + ".ogg")
    gravar_ogg(caminho, final, QUALIDADE_MUSICA)
    dec = ler_audio(caminho)
    info = analise.relatorio(dec, I if f.loop else None)
    info.update({"loop": f.loop, "loop_inicio": round(I / dsp.SR, 6) if f.loop else 0.0, "bpm": f.bpm,
                 "kb": os.path.getsize(caminho) // 1024, "amostras": int(final.shape[1]),
                 "amostras_ogg": int(dec.shape[1])})
    if imagens:
        os.makedirs(DIR_ANALISE, exist_ok=True)
        try:
            analise.imagem(dec, os.path.join(DIR_ANALISE, f"musica_{nome}.png"),
                           f"{nome}  {info['lufs']:.1f} LUFS  pico {info['pico']:.1f}  loop {info['loop_inicio']:.2f}s")
        except Exception as e:  # noqa: BLE001
            print("   (sem imagem:", e, ")")
    print(f"   -> {info['dur']:.1f}s  {info['lufs']:.1f} LUFS  pico {info['pico']:.2f} dBFS  TP {info['true_peak']:.2f}"
          f"  DC {info['dc']:.5f}  corr {info['corr']:.2f}  costura {info.get('costura', 0):.2f}"
          f"  {info['kb']} KB  ({time.time() - t0:.0f}s)")
    print("      bandas:", analise.espectro_medio(dec))
    loops = _loops()
    loops[nome] = {"loop": f.loop, "inicio": info["loop_inicio"], "dur": round(info["dur"], 3), "bpm": f.bpm}
    _salvar_loops(loops)
    atualizar_tabela_gd()
    return info


ARQ_MUSICA_GD = os.path.join(RAIZ, "scripts", "musica.gd")


def atualizar_tabela_gd() -> None:
    """Escreve em scripts/musica.gd (entre # <lacos> e # </lacos>) o início do
    laço de cada faixa, lido de loops.json."""
    if not os.path.exists(ARQ_MUSICA_GD):
        return
    with open(ARQ_MUSICA_GD, encoding="utf-8") as fh:
        gd = fh.read()
    ini, fim = gd.find("# <lacos>\n"), gd.find("# </lacos>")
    if ini < 0 or fim < 0:
        return
    lp = _loops()
    linhas = [f'\t"{n}": {lp[n]["inicio"]},' for n in sorted(lp) if lp[n].get("loop")]
    bloco = "# <lacos>\nconst LACOS := {\n" + "\n".join(linhas) + "\n}\n"
    gd = gd[:ini] + bloco + gd[fim:]
    with open(ARQ_MUSICA_GD, "w", encoding="utf-8") as fh:
        fh.write(gd)


def gerar_sfx(nomes=None) -> None:
    import efeitos
    os.makedirs(DIR_SFX, exist_ok=True)
    for nome, fn in efeitos.EFEITOS.items():
        if nomes and nome not in nomes:
            continue
        t0 = time.time()
        audio, loop = fn()
        audio = audio.astype(np.float32)
        caminho = os.path.join(DIR_SFX, nome + ".ogg")
        gravar_ogg(caminho, audio, QUALIDADE_SFX)
        dec = ler_audio(caminho)
        info = analise.relatorio(dec, 0 if loop else None)
        print(f"[sfx] {nome:<16} {info['dur']:5.2f}s  pico {info['pico']:6.1f}  mom.max {dsp.loudness_max_momentaneo(dec):6.1f}"
              f"  DC {info['dc']:.4f}" + (f"  costura {info['costura']:.2f}" if loop else "")
              + f"  {os.path.getsize(caminho) // 1024} KB ({time.time() - t0:.1f}s)")


def main(argv):
    from faixas import FAIXAS
    so_musica = "--musica" in argv
    so_sfx = "--sfx" in argv
    nomes = [a for a in argv if not a.startswith("--")]
    if "--analise" in argv:
        for arq in sorted(os.listdir(DIR_MUSICA)):
            if arq.endswith(".ogg"):
                x = ler_audio(os.path.join(DIR_MUSICA, arq))
                lp = _loops().get(arq[:-4], {})
                r = analise.relatorio(x, int(lp.get("inicio", 0) * dsp.SR) if lp.get("loop") else None)
                print(arq, {k: round(v, 2) if isinstance(v, float) else v for k, v in r.items()})
        return
    musicas = [n for n in FAIXAS if (not nomes or n in nomes)]
    if not so_sfx:
        for n in musicas:
            gerar_musica(n)
            gc.collect()
    if not so_musica:
        import efeitos
        alvo = [n for n in nomes if n in efeitos.EFEITOS] if nomes else None
        if not nomes or alvo:
            gerar_sfx(alvo)


if __name__ == "__main__":
    main(sys.argv[1:])

#!/usr/bin/env python3
"""
GALÁXIA X — vozes e ruídos da fauna de Arenária e de Cristalis.

Sintetizados por código (numpy/scipy, com o dsp.py deste diretório, que NÃO é
alterado). Saída: OGG Vorbis 48 kHz estéreo em audio/fauna/ (lidos por
FaunaPlaneta, scripts/fauna_planeta.gd). Os nomes começam pela espécie
(andejo_, broquel_, ..., carrilhao_) ou terminam no tema (queda_areia,
queda_cristal, passo_duneiro, passo_carrilhao): não colidem com os de Ígnea e
Glacialis.

Arenária soa seca e quente (reverberação curta, de cânion aberto); Cristalis
soa vítrea (parciais inarmônicas e cauda longa de caverna de cristal).

Uso:  python3 ferramentas/som/fauna_areia_cristal_sons.py [nome ...]
"""
from __future__ import annotations

import os
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)

import numpy as np  # noqa: E402

import dsp  # noqa: E402
from composicao import gravar_ogg  # noqa: E402

SR = dsp.SR
SAIDA = os.path.normpath(os.path.join(AQUI, "..", "..", "audio", "fauna"))


def _n(seg):
    return dsp.amostras(seg)


def _t(n):
    return np.arange(n) / SR


def _ss(a, b, x):
    u = np.clip((x - a) / (b - a), 0.0, 1.0)
    return u * u * (3.0 - 2.0 * u)


def _env(n, ataque, soltura):
    """Envelope em fração da duração (ataque e soltura suaves)."""
    u = np.linspace(0.0, 1.0, n)
    return _ss(0.0, ataque, u) * (1.0 - _ss(1.0 - soltura, 1.0, u))


def _glide(pts, n):
    """Curva de frequência por pontos [(t_frac, hz), ...]."""
    xs, ys = zip(*pts)
    return np.interp(np.linspace(0, 1, n), xs, ys)


def _formante(x, fs, q=4.0):
    y = np.zeros_like(x)
    for f, g in fs:
        y += dsp.banda_rbj(x, f, q) * g
    return y


def _estalos(n, taxa, rng, brilho=3000.0, dur_estalo=0.004):
    """Impulsos esparsos filtrados (placas batendo, areia, vidro)."""
    x = np.zeros(n)
    k = max(1, int(taxa * n / SR))
    pos = rng.integers(0, n, k)
    x[pos] = rng.uniform(-1, 1, k)
    ir = np.exp(-np.arange(_n(dur_estalo)) / (SR * dur_estalo * 0.3))
    x = np.convolve(x, ir)[:n]
    return dsp.passa_altas(x, brilho * 0.5)


def _final(x, ganho_db=-1.5, rev=0.25, rt=1.2, brilho=0.5, pan=0.0):
    x = x / max(1e-9, np.max(np.abs(x)))
    st = dsp.estereo(x.astype(np.float64), pan)
    if rev > 0:
        ir = dsp.ir_reverb(rt60=rt, pre=0.015, brilho=brilho)
        st = st + dsp.convolver(st, ir)[:, :st.shape[1]] * rev
    st = st / max(1e-9, np.max(np.abs(st))) * dsp.db(ganho_db)
    return dsp.desvanecer(st, 0.002, 0.08).astype(np.float32)


def _cauda(x, seg):
    """Espaço em silêncio no fim, para a reverberação soar."""
    return np.concatenate([x, np.zeros(_n(seg))])


# -----------------------------------------------------------------------------
#  Fontes
# -----------------------------------------------------------------------------
def voz(rng, d, f_ini, f_meio, f_fim, form1, form2, asper=0.2, sopro=0.15, vib=0.02, form3=0.0):
    """Pulso glotal com sub-harmônico áspero, rosnado e sopro, por dois ou
    três formantes. A altura vai de f_ini a f_meio (primeiro terço) e cai a f_fim."""
    n = _n(d)
    t = _t(n)
    f = _glide([(0, f_ini), (0.3, f_meio), (1, f_fim)], n)
    f = f * (1.0 + np.sin(t * 33.0) * vib + np.sin(t * 7.0) * vib * 0.5)
    src = dsp.serra(f, n) - 0.6 * dsp.seno(f, n) + asper * 0.7 * dsp.serra(f * 0.5, n)
    ruido = dsp.ruido(n, rng)
    rosnado = dsp.passa_baixas(ruido, 900) * asper * (0.55 + 0.45 * np.sin(2 * np.pi * 31.0 * t)) * 2.0
    x = src * (1.0 - sopro) + dsp.passa_banda(ruido, 300, 6000) * sopro * 1.4 + rosnado
    fs = [(form1, 1.0), (form2, 0.7)] + ([(form3, 0.35)] if form3 > 0 else [])
    y = _formante(x, fs, q=4.5) + dsp.passa_baixas(x, f_meio * 1.6) * 0.35
    return y * _env(n, 0.12, 0.35)


def cristal(rng, d, parciais, decai, golpes, brilho=0.3):
    """Golpes num corpo de vidro: parciais inarmônicas que decaem."""
    n = _n(d)
    t = _t(n)
    x = np.zeros(n)
    for g in golpes:
        i0 = _n(g)
        amp_g = 1.0 / (1.0 + g * 2.0)
        tt = t[: n - i0]
        for k, fk in enumerate(parciais):
            fk = fk * rng.uniform(0.99, 1.01)
            dk = decai * (1.0 + k * 0.6)
            ak = amp_g / (1.0 + k * 0.5)
            x[i0:] += np.sin(2 * np.pi * fk * tt + rng.uniform(0, 2 * np.pi)) * np.exp(-tt * dk) * ak
            # leve batimento (o cristal não é perfeito)
            x[i0:] += np.sin(2 * np.pi * fk * 1.0031 * tt) * np.exp(-tt * dk * 1.3) * ak * 0.3
        m = min(_n(0.01), n - i0)
        x[i0:i0 + m] += dsp.passa_altas(rng.uniform(-1, 1, m), 3000) * brilho * np.linspace(1, 0, m)
    return x


def assobio(rng, d, f_ini, f_meio, f_fim, sopro=0.1, trinado=0.0):
    n = _n(d)
    t = _t(n)
    f = _glide([(0, f_ini), (0.3, f_meio), (1, f_fim)], n)
    if trinado > 0:
        f = f * (1.0 + 0.05 * np.sin(2 * np.pi * trinado * t))
    s = dsp.seno(f, n) + 0.18 * dsp.seno(f * 2.0, n)
    ar = dsp.banda_rbj(dsp.ruido(n, rng), f_meio, 6.0) * sopro * 6.0
    return (s + ar) * _env(n, 0.1, 0.4)


def chiado(rng, d, f_ini, f_fim, q=3.0, asper=0.4):
    """Ruído num passa-faixa que desliza (areia, vidro raspando)."""
    n = _n(d)
    t = _t(n)
    ruido = dsp.ruido(n, rng)
    blocos = 24
    y = np.zeros(n)
    tam = n // blocos + 1
    for b in range(blocos):
        i0, i1 = b * tam, min(n, (b + 1) * tam + _n(0.01))
        if i0 >= n:
            break
        fc = f_ini + (f_fim - f_ini) * (b + 0.5) / blocos
        seg = dsp.banda_rbj(ruido[i0:i1], fc, q)
        jan = np.ones(i1 - i0)
        y[i0:i1] += seg * jan
    am = 1.0 - asper * (0.5 + 0.5 * np.sin(2 * np.pi * 23.0 * t + np.sin(t * 9.0) * 2.0))
    return y * am * _env(n, 0.08, 0.45)


def canto(rng, d, f0, parciais, trem=0.12):
    """Acorde de tubos (pares levemente desafinados, tremolo por parcial)."""
    n = _n(d)
    t = _t(n)
    x = np.zeros(n)
    for k, (mult, amp) in enumerate(parciais):
        fk = f0 * mult
        a = amp * (1.0 + trem * np.sin(2 * np.pi * (0.9 + k * 0.37) * t + k))
        x += (dsp.seno(fk, n, rng.uniform(0, 1)) + dsp.seno(fk * 1.004, n, rng.uniform(0, 1))) * a
    return x * _env(n, 0.25, 0.4)


def baque(rng, d, f_ini, f_fim, areia=0.5):
    n = _n(d)
    t = _t(n)
    u = np.linspace(0, 1, n)
    f = f_ini + (f_fim - f_ini) * np.sqrt(u)
    corpo = dsp.seno(f, n) * np.exp(-t * 6.0)
    grao = dsp.passa_baixas(dsp.ruido_rosa(n, rng), 1400) * areia * 3.0 * np.exp(-t * 2.2) * _ss(0.0, 0.04, u)
    return corpo + grao


def estilhaco(rng, d, qtd):
    n = _n(d)
    t = _t(n)
    x = dsp.passa_altas(dsp.ruido(n, rng), 1500) * np.exp(-t / 0.03) * 0.8
    for _ in range(qtd):
        i0 = int(rng.random() ** 2 * d * 0.5 * SR)
        fk = rng.uniform(2200, 7800)
        dk = rng.uniform(18, 45)
        tt = t[: n - i0]
        x[i0:] += np.sin(2 * np.pi * fk * tt) * np.exp(-tt * dk) * rng.uniform(0.15, 0.5)
    return x


def _mix(*partes):
    n = max(len(p) for p, _ in partes)
    x = np.zeros(n)
    for p, g in partes:
        p = p / max(1e-9, np.max(np.abs(p)))
        x[:len(p)] += p * g
    return x


# -----------------------------------------------------------------------------
#  ARENÁRIA (seca: reverberação curta, sem brilho demais)
# -----------------------------------------------------------------------------
def _areia(x, rev=0.18, rt=0.9, ganho=-1.5):
    return _final(_cauda(x, 0.25), ganho_db=ganho, rev=rev, rt=rt, brilho=0.4)


def andejo_chamado(rng):
    """Chamado nasal de trompa, em duas sílabas (a segunda mais baixa)."""
    a = voz(rng, 0.62, 150, 205, 160, 720, 1550, asper=0.12, sopro=0.12, vib=0.02, form3=2600)
    b = voz(rng, 0.7, 170, 190, 118, 680, 1400, asper=0.15, sopro=0.14, vib=0.025, form3=2500)
    x = np.zeros(_n(1.42))
    x[:len(a)] += a
    x[_n(0.68):_n(0.68) + len(b)] += b * 0.9
    return _areia(x, rev=0.22, rt=1.3)


def andejo_urro(rng):
    """Urro grave e áspero, com o fôlego dos pulmões grandes."""
    x = voz(rng, 1.4, 96, 132, 70, 460, 1150, asper=0.6, sopro=0.25, vib=0.03, form3=2100)
    x = dsp.saturar(x / np.max(np.abs(x)), 1.6, 0.6)
    return _areia(x, rev=0.22, rt=1.3)


def broquel_chamado(rng):
    """Placas do casco batendo e um guincho curto."""
    n = _n(0.6)
    placas = _estalos(n, 26, rng, 2600, 0.006) * _env(n, 0.02, 0.4)
    g = voz(rng, 0.32, 520, 640, 470, 1250, 2700, asper=0.1, sopro=0.15, vib=0.03)
    return _areia(_mix((placas, 1.0), (g, 0.55)))


def broquel_urro(rng):
    """Guincho aflito, com as placas tremendo."""
    g = voz(rng, 0.55, 700, 830, 420, 1400, 3000, asper=0.3, sopro=0.3, vib=0.04)
    placas = _estalos(len(g), 60, rng, 3000, 0.004) * _env(len(g), 0.05, 0.3)
    return _areia(_mix((g, 1.0), (placas, 0.45)))


def sulcador_chamado(rng):
    """Sibilo de areia em fluxo (escamas raspando) com grãos soltos."""
    s = chiado(rng, 0.85, 2600, 5200, 3.0, 0.45)
    graos = _estalos(len(s), 220, rng, 4500, 0.002) * _env(len(s), 0.1, 0.5)
    return _areia(_mix((s, 1.0), (graos, 0.35)), rev=0.12)


def sulcador_urro(rng):
    """Rosnado sob a areia com chiado que desce."""
    g = voz(rng, 0.9, 112, 150, 80, 520, 1250, asper=0.8, sopro=0.4, vib=0.02)
    s = chiado(rng, 0.9, 3200, 1800, 2.5, 0.3)
    return _areia(_mix((g, 1.0), (s, 0.7)), rev=0.12)


def girandola_chamado(rng):
    """Assobio que sobe e desce, com o vento do disco girando."""
    x = assobio(rng, 0.75, 1400, 2200, 1700, 0.08)
    x = x * (0.75 + 0.25 * np.sin(2 * np.pi * 7.0 * _t(len(x))))
    return _areia(x, rev=0.25, rt=1.4)


def girandola_urro(rng):
    """Grito trinado, agudo."""
    return _areia(assobio(rng, 0.6, 2600, 3100, 1500, 0.15, 18.0), rev=0.25, rt=1.4)


def duneiro_chamado(rng):
    """Gemido de pedra, quase infra-grave, com areia escorrendo."""
    g = voz(rng, 2.6, 34, 45, 30, 230, 540, asper=0.45, sopro=0.2, vib=0.015)
    sub = dsp.seno(_glide([(0, 34), (0.3, 45), (1, 30)], len(g)), len(g)) * _env(len(g), 0.15, 0.4)
    areia = dsp.passa_banda(dsp.ruido_rosa(len(g), rng), 500, 3500) * _env(len(g), 0.3, 0.3) * 0.25
    return _final(_cauda(_mix((g, 1.0), (sub, 0.7), (areia, 0.25)), 0.6), rev=0.3, rt=2.2, brilho=0.3)


def duneiro_urro(rng):
    """Urro de pedra moída."""
    g = voz(rng, 2.2, 42, 58, 36, 270, 720, asper=0.85, sopro=0.35, vib=0.02)
    g = dsp.saturar(g / np.max(np.abs(g)), 2.0, 0.7)
    m = chiado(rng, 2.2, 650, 300, 1.2, 0.5)
    return _final(_cauda(_mix((g, 1.0), (m, 0.6)), 0.6), rev=0.3, rt=2.2, brilho=0.3)


def queda_areia(rng):
    """Corpo caindo na areia: baque abafado e areia espirrando."""
    x = baque(rng, 1.3, 72, 32, 0.7)
    spray = dsp.passa_banda(dsp.ruido(len(x), rng), 1500, 6000) * np.exp(-_t(len(x)) / 0.18) * 0.3
    return _areia(x + spray, rev=0.15)


def passo_duneiro(rng):
    """Pata do duneiro: baque fundo e areia escorrendo do pé."""
    x = baque(rng, 1.0, 46, 24, 0.5)
    esc = dsp.passa_banda(dsp.ruido_rosa(len(x), rng), 400, 2500) * _env(len(x), 0.2, 0.6) * 0.25
    return _final(_cauda(x + esc, 0.3), rev=0.22, rt=1.8, brilho=0.3)


# -----------------------------------------------------------------------------
#  CRISTALIS (vítrea: parciais inarmônicas e cauda longa)
# -----------------------------------------------------------------------------
def _vidro(x, rev=0.4, rt=2.4, ganho=-1.5):
    return _final(_cauda(x, 0.6), ganho_db=ganho, rev=rev, rt=rt, brilho=0.75)


def drusa_chamado(rng):
    """Pios de vidro: três toques no geodo do lombo."""
    return _vidro(cristal(rng, 0.9, [1760, 2640, 3960, 5300], 5.0, [0.0, 0.12, 0.3], 0.35))


def drusa_urro(rng):
    """Mugido com o cristal do corpo vibrando junto."""
    g = voz(rng, 1.2, 140, 190, 108, 620, 1700, asper=0.5, sopro=0.2, vib=0.02)
    c = cristal(rng, 1.2, [880, 1320, 2050, 2960], 2.5, [0.0], 0.3)
    return _vidro(_mix((g, 1.0), (c, 0.6)))


def talhador_chamado(rng):
    """Guincho agudo e seco."""
    return _vidro(voz(rng, 0.7, 900, 1350, 1000, 2000, 3400, asper=0.55, sopro=0.25, vib=0.03), rev=0.3)


def talhador_urro(rng):
    """Guincho com as lâminas raspando no vidro."""
    g = voz(rng, 0.9, 700, 1100, 500, 1800, 3200, asper=0.6, sopro=0.3, vib=0.03)
    s = chiado(rng, 0.9, 4200, 2500, 4.0, 0.3)
    return _vidro(_mix((g, 1.0), (s, 0.6)), rev=0.3)


def prismela_chamado(rng):
    """Sininhos (quatro toques)."""
    return _vidro(cristal(rng, 0.45, [3150, 4700, 6200], 9.0, [0.0, 0.07, 0.16, 0.22], 0.2), rev=0.35, ganho=-3.0)


def prismela_urro(rng):
    """Dois toques agudos e ásperos."""
    return _vidro(cristal(rng, 0.4, [4200, 5600, 7100], 12.0, [0.0, 0.05], 0.4), rev=0.35, ganho=-3.0)


def opalina_chamado(rng):
    """Um "uá" vítreo e macio, com dois sinos por cima."""
    g = voz(rng, 1.2, 380, 470, 330, 820, 2200, asper=0.0, sopro=0.05, vib=0.04)
    c = cristal(rng, 1.2, [1140, 1710], 2.0, [0.0], 0.0)
    return _vidro(_mix((g, 1.0), (c, 0.4)), rev=0.5, rt=3.0)


def opalina_urro(rng):
    return _vidro(voz(rng, 0.9, 520, 610, 260, 900, 2400, asper=0.1, sopro=0.1, vib=0.05), rev=0.5, rt=3.0)


def carrilhao_chamado(rng):
    """O canto: acorde de tubos de cristal."""
    x = canto(rng, 3.2, 65.0, [(1.0, 1.0), (1.5, 0.6), (2.0, 0.7), (3.0, 0.35), (4.0, 0.3), (6.0, 0.15)], 0.12)
    return _final(_cauda(x, 1.2), rev=0.55, rt=4.0, brilho=0.6)


def carrilhao_urro(rng):
    """Urro dissonante: os tubos fora de acordo e a garganta por baixo."""
    c = canto(rng, 2.4, 61.0, [(1.0, 1.0), (1.06, 0.8), (1.5, 0.6), (2.12, 0.5), (3.1, 0.3)], 0.3)
    g = voz(rng, 2.4, 50, 70, 40, 300, 800, asper=0.7, sopro=0.3, vib=0.02)
    return _final(_cauda(_mix((c, 1.0), (g, 0.7)), 1.0), rev=0.5, rt=3.6, brilho=0.6)


def queda_cristal(rng):
    """Corpo de cristal se partindo no chão."""
    x = estilhaco(rng, 1.2, 28)
    x = x + baque(rng, 1.2, 80, 40, 0.1) * 0.5
    return _vidro(x, rev=0.35, rt=2.0)


def passo_carrilhao(rng):
    """Pata do carrilhão: baque e os tubos do lombo tilintando."""
    b = baque(rng, 1.0, 46, 24, 0.3)
    c = cristal(rng, 1.0, [520, 780, 1170], 3.0, [0.0], 0.1)
    return _final(_cauda(_mix((b, 1.0), (c, 0.35)), 0.5), rev=0.4, rt=3.0, brilho=0.6)


SONS = {
    "andejo_chamado": andejo_chamado, "andejo_urro": andejo_urro,
    "broquel_chamado": broquel_chamado, "broquel_urro": broquel_urro,
    "sulcador_chamado": sulcador_chamado, "sulcador_urro": sulcador_urro,
    "girandola_chamado": girandola_chamado, "girandola_urro": girandola_urro,
    "duneiro_chamado": duneiro_chamado, "duneiro_urro": duneiro_urro,
    "queda_areia": queda_areia, "passo_duneiro": passo_duneiro,
    "drusa_chamado": drusa_chamado, "drusa_urro": drusa_urro,
    "talhador_chamado": talhador_chamado, "talhador_urro": talhador_urro,
    "prismela_chamado": prismela_chamado, "prismela_urro": prismela_urro,
    "opalina_chamado": opalina_chamado, "opalina_urro": opalina_urro,
    "carrilhao_chamado": carrilhao_chamado, "carrilhao_urro": carrilhao_urro,
    "queda_cristal": queda_cristal, "passo_carrilhao": passo_carrilhao,
}


def main():
    nomes = [a for a in sys.argv[1:] if not a.startswith("-")] or list(SONS)
    os.makedirs(SAIDA, exist_ok=True)
    for nome in nomes:
        rng = np.random.default_rng(2000 + sum(ord(c) for c in nome))
        audio = SONS[nome](rng)
        caminho = os.path.join(SAIDA, nome + ".ogg")
        gravar_ogg(caminho, audio, 4.0)
        print("%-18s %.2fs -> %s (%d KB)" % (nome, audio.shape[1] / SR, caminho, os.path.getsize(caminho) // 1024))


if __name__ == "__main__":
    main()

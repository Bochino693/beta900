#!/usr/bin/env python3
"""
GALÁXIA X — vozes e ruídos da fauna de Ígnea e de Glacialis.

Sintetizados por código (numpy/scipy, com o dsp.py deste diretório, que NÃO é
alterado). Saída: OGG Vorbis 48 kHz estéreo em audio/fauna/ (lidos por
FaunaFogoGelo, scripts/fauna_fogo_gelo.gd).

Uso:  python3 ferramentas/som/fauna_fogo_gelo_sons.py [nome ...]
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


def _env(n, a, s, r, dur):
    """Envelope ataque / sustentação / soltura (segundos)."""
    t = np.arange(n) / SR
    e = np.clip(t / max(a, 1e-4), 0, 1)
    e *= np.where(t > dur - r, np.clip((dur - t) / max(r, 1e-4), 0, 1), 1.0)
    return e ** 1.4 * s


def _glide(pts, n):
    """Curva de frequência por pontos [(t_frac, hz), ...]."""
    t = np.linspace(0, 1, n)
    xs, ys = zip(*pts)
    return np.interp(t, xs, ys)


def _formante(x, fs, q=4.0):
    y = np.zeros_like(x)
    for f, g in fs:
        y += dsp.banda_rbj(x, f, q) * g
    return y


def _estalos(n, taxa, rng, brilho=3000.0, dur_estalo=0.004):
    """Crepitar: impulsos esparsos filtrados (brasa, gelo trincando)."""
    x = np.zeros(n)
    k = int(taxa * n / SR)
    pos = rng.integers(0, n, k)
    x[pos] = rng.uniform(-1, 1, k)
    ir = np.exp(-np.arange(_n(dur_estalo)) / (SR * dur_estalo * 0.3))
    x = np.convolve(x, ir)[:n]
    return dsp.passa_altas(x, brilho * 0.5)


def _final(x, ganho_db=-1.5, rev=0.25, rt=1.2, pan=0.0):
    x = x / max(1e-9, np.max(np.abs(x)))
    st = dsp.estereo(x.astype(np.float64), pan)
    if rev > 0:
        ir = dsp.ir_reverb(rt60=rt, pre=0.015, brilho=0.5)
        st = st + dsp.convolver(st, ir)[:, :st.shape[1]] * rev
    st = st / max(1e-9, np.max(np.abs(st))) * dsp.db(ganho_db)
    return dsp.desvanecer(st, 0.002, 0.08).astype(np.float32)


# -----------------------------------------------------------------------------
#  ÍGNEA
# -----------------------------------------------------------------------------
def crostudo(rng):
    """Mugido grave e borbulhante (pulmões cheios de gás quente)."""
    d = 1.7
    n = _n(d)
    f = _glide([(0, 62), (0.15, 82), (0.6, 74), (1, 52)], n) * (1 + 0.02 * np.sin(np.arange(n) / SR * 2 * np.pi * 5.5))
    voz = dsp.serra(f, n) + 0.5 * dsp.pulso(f * 0.5, n, 0.3)
    voz = _formante(voz, [(320, 1.0), (720, 0.6), (1500, 0.25)], q=3.0) + dsp.passa_baixas(voz, 180) * 0.8
    voz = dsp.saturar(voz, 2.2, 0.8)
    bolhas = np.zeros(n)
    for _ in range(26):
        i = rng.integers(0, n - _n(0.08))
        m = _n(rng.uniform(0.02, 0.06))
        fb = rng.uniform(90, 260)
        bolhas[i:i + m] += np.sin(np.linspace(0, fb * m / SR * 2 * np.pi, m) * np.linspace(1, 1.6, m)) * np.hanning(m)
    sopro = dsp.passa_banda(dsp.ruido(n, rng), 300, 2500) * 0.25
    x = (voz * 0.9 + bolhas * 0.5 + sopro) * _env(n, 0.08, 1.0, 0.5, d)
    return _final(x, rev=0.2)


def ticao(rng):
    """Chiado áspero com o bater das mandíbulas laterais."""
    d = 1.25
    n = _n(d)
    f = _glide([(0, 520), (0.25, 880), (0.7, 760), (1, 430)], n)
    grito = dsp.saturar(_formante(dsp.serra(f, n), [(1100, 1.0), (2600, 0.7)], q=5.0), 3.0)
    chiado = dsp.passa_altas(dsp.ruido(n, rng), 2500) * 0.6
    cliques = np.zeros(n)
    t = 0.0
    while t < d * 0.8:
        i = _n(t)
        m = _n(0.006)
        cliques[i:i + m] += np.exp(-np.arange(m) / (SR * 0.0012)) * rng.uniform(0.6, 1.0)
        t += rng.uniform(0.03, 0.06)
    cliques = dsp.passa_banda(cliques, 1500, 6000) * 3.0
    x = (grito * 0.6 * _env(n, 0.06, 1.0, 0.4, d) + chiado * _env(n, 0.01, 1.0, 0.6, d) + cliques)
    return _final(x, rev=0.15)


def brasinha(rng):
    """Chilreio crepitante (três notas que sobem) + estalos de brasa."""
    d = 0.7
    n = _n(d)
    x = np.zeros(n)
    for k, t0 in enumerate((0.0, 0.16, 0.3)):
        m = _n(0.12)
        i = _n(t0)
        f = np.linspace(1900 + 250 * k, 2700 + 300 * k, m)
        x[i:i + m] += dsp.fm(f, 1.5, 1.2, m) * np.hanning(m)
    x += _estalos(n, 140, rng, 4000) * 0.6
    return _final(x * _env(n, 0.005, 1.0, 0.15, d), rev=0.15, rt=0.8)


def velabrasa(rng):
    """Grito longo de planador, com o sopro das asas."""
    d = 1.4
    n = _n(d)
    f = _glide([(0, 880), (0.2, 1450), (0.5, 1250), (1, 700)], n) * (1 + 0.03 * np.sin(np.arange(n) / SR * 2 * np.pi * 9))
    g = _formante(dsp.serra(f, n) + 0.4 * dsp.pulso(f * 1.5, n, 0.2), [(1600, 1.0), (3200, 0.5)], q=4.0)
    sopro = dsp.passa_banda(dsp.ruido(n, rng), 200, 1200) * (0.5 + 0.5 * np.sin(np.arange(n) / SR * 2 * np.pi * 2.2)) * 0.5
    x = dsp.saturar(g, 1.8) * _env(n, 0.04, 1.0, 0.6, d) + sopro * _env(n, 0.2, 1.0, 0.5, d)
    return _final(x, rev=0.35, rt=1.6)


def cratero(rng):
    """Urro do colosso-vulcão: rugido subgrave, ronco de rocha e estalos."""
    d = 3.6
    n = _n(d)
    f = _glide([(0, 34), (0.2, 46), (0.7, 40), (1, 28)], n)
    voz = dsp.serra(f, n) + dsp.serra(f * 1.51, n) * 0.5 + dsp.seno(f * 0.5, n) * 0.8
    voz = dsp.saturar(_formante(voz, [(180, 1.0), (420, 0.6), (900, 0.25)], q=2.5) + dsp.passa_baixas(voz, 120), 2.5)
    ronco = dsp.passa_baixas(dsp.ruido_rosa(n, rng), 260) * 1.2
    estalos = _estalos(n, 60, rng, 1500, 0.01) * 0.8
    x = (voz + ronco * 0.7) * _env(n, 0.35, 1.0, 1.4, d) + estalos * _env(n, 0.5, 1.0, 1.0, d)
    return _final(x, rev=0.45, rt=2.8)


def golpe_fogo(rng):
    """Tiro na couraça: estalo seco + chiado de vapor."""
    d = 0.45
    n = _n(d)
    est = dsp.passa_banda(dsp.ruido(n, rng), 800, 5000) * np.exp(-np.arange(n) / (SR * 0.02))
    vap = dsp.passa_altas(dsp.ruido(n, rng), 3000) * _env(n, 0.02, 0.5, 0.3, d)
    return _final(est + vap + _estalos(n, 200, rng, 3000) * 0.3, rev=0.08, rt=0.6)


def queda_fogo(rng):
    """Corpo caindo: baque surdo, rocha rolando e o chiado do vapor."""
    d = 1.8
    n = _n(d)
    baque = dsp.seno(_glide([(0, 70), (1, 34)], n), n) * np.exp(-np.arange(n) / (SR * 0.25))
    rolar = dsp.passa_baixas(dsp.ruido_rosa(n, rng), 500) * _env(n, 0.05, 0.7, 0.9, d)
    vap = dsp.passa_altas(dsp.ruido(n, rng), 2500) * _env(n, 0.3, 0.4, 1.0, d)
    return _final(baque * 1.4 + rolar + vap + _estalos(n, 70, rng, 1800) * 0.5, rev=0.3, rt=1.5)


def geiser(rng):
    """Gêiser de vapor: ronco subindo e o jato chiando."""
    d = 2.8
    n = _n(d)
    ronco = dsp.passa_baixas(dsp.ruido_rosa(n, rng), 180) * _env(n, 0.4, 1.0, 1.2, d)
    jato = dsp.svf(dsp.ruido(n, rng), _glide([(0, 900), (0.15, 4000), (1, 2500)], n), 0.8, "bp") * _env(n, 0.25, 1.0, 1.4, d)
    return _final(ronco + jato * 1.3 + _estalos(n, 40, rng, 2000) * 0.3, rev=0.35, rt=2.0)


# -----------------------------------------------------------------------------
#  GLACIALIS
# -----------------------------------------------------------------------------
def geadeiro(rng):
    """Gemido nasal e comprido de manada."""
    d = 1.9
    n = _n(d)
    f = _glide([(0, 95), (0.2, 128), (0.75, 118), (1, 88)], n) * (1 + 0.025 * np.sin(np.arange(n) / SR * 2 * np.pi * 4.8))
    voz = _formante(dsp.serra(f, n), [(560, 1.0), (1150, 0.55), (2400, 0.2)], q=5.0) + dsp.passa_baixas(dsp.serra(f, n), 300) * 0.5
    sopro = dsp.passa_banda(dsp.ruido(n, rng), 500, 3000) * 0.18
    x = (dsp.saturar(voz, 1.6) + sopro) * _env(n, 0.15, 1.0, 0.7, d)
    return _final(x, rev=0.4, rt=2.2)


def nevasco(rng):
    """Rosnado que vira uivo, com um brilho gelado por cima."""
    d = 1.7
    n = _n(d)
    t = np.arange(n) / SR
    rosn = dsp.passa_banda(dsp.ruido(n, rng), 120, 900) * (0.6 + 0.4 * np.sin(2 * np.pi * 34 * t)) * _env(n, 0.03, 1.0, 1.1, d * 0.55)
    f = _glide([(0, 300), (0.3, 300), (0.5, 470), (0.85, 430), (1, 290)], n) * (1 + 0.012 * np.sin(2 * np.pi * 6 * t))
    uivo = _formante(dsp.serra(f, n), [(700, 1.0), (1400, 0.5)], q=6.0) * np.clip((t - 0.35 * d) / 0.25, 0, 1)
    brilho = sum(dsp.seno(np.full(n, fh), n) for fh in (3150, 4420, 5870)) * (0.5 + 0.5 * np.sin(2 * np.pi * 13 * t)) * 0.04
    x = rosn * 1.2 + dsp.saturar(uivo, 1.4) * _env(n, 0.5, 1.0, 0.6, d) + brilho * _env(n, 0.4, 1.0, 0.8, d)
    return _final(x, rev=0.45, rt=2.4)


def floco(rng):
    """Trinado rápido e agudo."""
    d = 0.55
    n = _n(d)
    t = np.arange(n) / SR
    f = _glide([(0, 2300), (0.5, 3000), (1, 2600)], n)
    x = dsp.seno(f, n) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 28 * t))) + 0.3 * dsp.seno(f * 2.01, n)
    return _final(dsp.passa_baixas(x, 7000) * _env(n, 0.01, 1.0, 0.12, d), rev=0.25, rt=1.2)


def asavidro(rng):
    """Chamado de vidro: duas notas de sino inarmônico."""
    d = 1.1
    n = _n(d)
    x = np.zeros(n)
    for f0, t0 in ((1320, 0.0), (1760, 0.22)):
        i = _n(t0)
        m = n - i
        tt = np.arange(m) / SR
        s = sum(a * np.sin(2 * np.pi * f0 * r * tt) * np.exp(-tt / tau)
                for r, a, tau in ((1.0, 1.0, 0.5), (2.76, 0.5, 0.25), (5.4, 0.3, 0.12), (8.93, 0.15, 0.06)))
        x[i:] += s * np.clip(tt / 0.002, 0, 1)
    return _final(x, rev=0.5, rt=2.0)


def glaciaro(rng):
    """Gemido do colosso glacial: subgrave lento e o gelo rangendo."""
    d = 4.2
    n = _n(d)
    t = np.arange(n) / SR
    f = _glide([(0, 38), (0.3, 52), (0.8, 44), (1, 30)], n)
    voz = dsp.passa_baixas(dsp.serra(f, n) + 0.6 * dsp.serra(f * 1.498, n), 420) + 0.7 * dsp.seno(f * 0.5, n)
    voz = dsp.saturar(_formante(voz, [(260, 1.0), (610, 0.4)], q=2.0) + voz * 0.6, 1.8)
    # rangido: trem de pulsos com taxa variando, filtrado
    taxa = _glide([(0, 18), (0.3, 45), (0.5, 22), (0.8, 60), (1, 30)], n)
    fase = np.cumsum(taxa / SR)
    trem = (np.diff(np.floor(fase), prepend=0) > 0).astype(float)
    range_ = dsp.banda_rbj(np.convolve(trem, np.exp(-np.arange(_n(0.003)) / 30.0))[:n], 1600, 3.0) * 2.5
    x = voz * _env(n, 0.6, 1.0, 1.5, d) + range_ * _env(n, 0.8, 0.7, 1.2, d) * (0.5 + 0.5 * np.sin(2 * np.pi * 0.7 * t))
    return _final(x, rev=0.55, rt=3.2)


def golpe_gelo(rng):
    """Tiro no gelo: trinca aguda e lascas tilintando."""
    d = 0.5
    n = _n(d)
    tt = np.arange(n) / SR
    trinca = dsp.passa_altas(dsp.ruido(n, rng), 2500) * np.exp(-tt / 0.015)
    tin = sum(np.sin(2 * np.pi * f * tt) * np.exp(-tt / 0.07) for f in rng.uniform(3000, 7000, 4)) * 0.25
    return _final(trinca + tin + _estalos(n, 160, rng, 5000) * 0.4, rev=0.2, rt=1.0)


def queda_gelo(rng):
    """Corpo caindo na neve: baque abafado e gelo se partindo."""
    d = 1.8
    n = _n(d)
    baque = dsp.seno(_glide([(0, 64), (1, 30)], n), n) * np.exp(-np.arange(n) / (SR * 0.22))
    neve = dsp.passa_baixas(dsp.ruido_rosa(n, rng), 1200) * _env(n, 0.03, 0.6, 1.0, d)
    gelo = _estalos(n, 90, rng, 4000) * _env(n, 0.02, 1.0, 0.8, d)
    return _final(baque * 1.4 + neve + gelo * 0.7, rev=0.35, rt=1.6)


SONS = {
    "crostudo": crostudo, "ticao": ticao, "brasinha": brasinha, "velabrasa": velabrasa, "cratero": cratero,
    "golpe_fogo": golpe_fogo, "queda_fogo": queda_fogo, "geiser": geiser,
    "geadeiro": geadeiro, "nevasco": nevasco, "floco": floco, "asavidro": asavidro, "glaciaro": glaciaro,
    "golpe_gelo": golpe_gelo, "queda_gelo": queda_gelo,
}


def main():
    nomes = [a for a in sys.argv[1:] if not a.startswith("-")] or list(SONS)
    os.makedirs(SAIDA, exist_ok=True)
    for i, nome in enumerate(nomes):
        rng = np.random.default_rng(1000 + i * 17 + len(nome))
        audio = SONS[nome](rng)
        caminho = os.path.join(SAIDA, nome + ".ogg")
        gravar_ogg(caminho, audio, 5.0)
        print("%-12s %.2fs -> %s (%d KB)" % (nome, audio.shape[1] / SR, caminho, os.path.getsize(caminho) // 1024))


if __name__ == "__main__":
    main()

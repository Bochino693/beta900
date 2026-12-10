#!/usr/bin/env python3
"""
GALÁXIA X — vozes e ruídos da fauna mecânica de Ferrum.

Sintetizados por código (numpy/scipy, com o dsp.py deste diretório, que NÃO é
alterado). Saída: OGG Vorbis 48 kHz estéreo em audio/fauna/ (lidos por
FaunaFerrum, scripts/fauna_ferrum.gd). Nomes novos, que não colidem com os de
Ígnea, Glacialis, Arenária e Cristalis: guindarrao_*, passo_guindarrao,
chispim_*, ferrolho_*, escumeiro_*, vigia_*, queda_metal, golpe_metal,
respingo_metal.

Ferrum soa a máquina: chapas que ressoam (parciais inarmônicas), hidráulica,
servos, estalos elétricos e o chiado do metal derretido; reverberação longa
de cidade-fábrica entre prédios.

Uso:  python3 ferramentas/som/fauna_ferrum_sons.py [nome ...]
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
    u = np.clip((x - a) / max(b - a, 1e-6), 0.0, 1.0)
    return u * u * (3.0 - 2.0 * u)


def _env(n, ataque, soltura):
    u = np.linspace(0.0, 1.0, n)
    return _ss(0.0, ataque, u) * (1.0 - _ss(1.0 - soltura, 1.0, u))


def _glide(pts, n):
    xs, ys = zip(*pts)
    return np.interp(np.linspace(0, 1, n), xs, ys)


def _final(x, ganho_db=-1.5, rev=0.3, rt=1.8, brilho=0.5, pan=0.0):
    x = x / max(1e-9, np.max(np.abs(x)))
    st = dsp.estereo(x.astype(np.float64), pan)
    if rev > 0:
        ir = dsp.ir_reverb(rt60=rt, pre=0.02, brilho=brilho)
        st = st + dsp.convolver(st, ir)[:, :st.shape[1]] * rev
    st = st / max(1e-9, np.max(np.abs(st))) * dsp.db(ganho_db)
    return dsp.desvanecer(st, 0.002, 0.1).astype(np.float32)


def _cauda(x, seg):
    return np.concatenate([x, np.zeros(_n(seg))])


# -----------------------------------------------------------------------------
#  Fontes
# -----------------------------------------------------------------------------
def chapa(rng, n, t0, f0, decai, parciais=(1.0, 1.59, 2.14, 2.83, 3.49, 4.27, 5.11), brilho=0.5, amp=1.0):
    """Golpe numa chapa de aço: parciais inarmônicas com batimento."""
    x = np.zeros(n)
    i0 = _n(t0)
    if i0 >= n:
        return x
    tt = _t(n - i0)
    for k, r in enumerate(parciais):
        fk = f0 * r * rng.uniform(0.985, 1.015)
        dk = decai * (1.0 + k * 0.45)
        ak = amp / (1.0 + k * (1.2 - brilho))
        x[i0:] += np.sin(2 * np.pi * fk * tt + rng.uniform(0, 6.28)) * np.exp(-tt * dk) * ak
        x[i0:] += np.sin(2 * np.pi * fk * 1.004 * tt) * np.exp(-tt * dk * 1.4) * ak * 0.35
    m = min(_n(0.006), n - i0)
    x[i0:i0 + m] += dsp.passa_altas(rng.uniform(-1, 1, m), 2500) * amp * 0.6 * np.linspace(1, 0, m)
    return x


def estalos(rng, n, taxa, brilho=3000.0, dur=0.003):
    """Impulsos esparsos filtrados (servos, relés, cascalho de sucata)."""
    x = np.zeros(n)
    k = max(1, int(taxa * n / SR))
    pos = rng.integers(0, n, k)
    x[pos] = rng.uniform(-1, 1, k)
    ir = np.exp(-np.arange(_n(dur)) / (SR * dur * 0.3))
    x = np.convolve(x, ir)[:n]
    return dsp.passa_altas(x, brilho * 0.5)


def chiado(rng, n, f1, f2):
    return dsp.passa_banda(dsp.ruido(n, rng), f1, f2)


def baque(n, f_ini, f_fim, tau, t0=0.0):
    """Pancada grave com queda de altura."""
    x = np.zeros(n)
    i0 = _n(t0)
    m = n - i0
    f = _glide([(0, f_ini), (0.25, f_fim), (1, f_fim * 0.9)], m)
    x[i0:] = dsp.seno(f, m) * np.exp(-_t(m) / tau)
    return x


def chirp(n, t0, d, f_ini, f_fim, fm=0.0):
    x = np.zeros(n)
    i0 = _n(t0)
    m = min(_n(d), n - i0)
    if m <= 8:
        return x
    tt = _t(m)
    f = _glide([(0, f_ini), (1, f_fim)], m)
    if fm > 0:
        f = f * (1.0 + 0.06 * np.sin(2 * np.pi * fm * tt))
    s = dsp.seno(f, m) + 0.3 * dsp.seno(f * 2.01, m) + 0.12 * dsp.seno(f * 3.03, m)
    x[i0:i0 + m] = s * _env(m, 0.08, 0.5)
    return x


# -----------------------------------------------------------------------------
#  Guindarrão (colosso)
# -----------------------------------------------------------------------------
def guindarrao_chamado(rng):
    """Buzina de doca rouca e o ar escapando dos cilindros."""
    d = 4.2
    n = _n(d)
    t = _t(n)
    f = _glide([(0, 52), (0.12, 58), (0.8, 57), (1, 49)], n)
    corpo = dsp.serra(f, n) + 0.8 * dsp.serra(f * 1.498, n) + 0.5 * dsp.pulso(f * 2.005, n, 0.3)
    corpo = dsp.banda_rbj(corpo, 380, 2.2) * 1.4 + dsp.banda_rbj(corpo, 820, 3.0) * 0.8 + dsp.passa_baixas(corpo, 240) * 0.9
    corpo = dsp.saturar(corpo * 1.6, 2.2) * _env(n, 0.1, 0.25)
    corpo *= 1.0 + 0.08 * np.sin(2 * np.pi * 5.3 * t)
    ar = chiado(rng, n, 1500, 7000) * _ss(0.72, 0.8, t / d) * np.exp(-np.clip(t - 3.1, 0, None) * 2.5) * 0.35
    res = chapa(rng, n, 0.05, 97.0, 1.2, amp=0.35)
    return _final(_cauda(corpo + ar + res, 1.5), -1.0, rev=0.5, rt=3.4, brilho=0.35)


def guindarrao_urro(rng):
    """Gemido de aço torcido: atrito em ressonâncias que escorregam."""
    d = 2.6
    n = _n(d)
    t = _t(n)
    x = np.zeros(n)
    atrito = dsp.ruido(n, rng) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * _glide([(0, 34), (1, 22)], n).cumsum() / SR)))
    for f_i, f_f, g in ((190, 120, 1.0), (410, 300, 0.7), (1450, 1150, 0.45), (2250, 1900, 0.3)):
        fr = _glide([(0, f_i), (0.4, f_i * 1.05), (1, f_f)], n)
        x += dsp.seno(fr * (1 + 0.012 * np.sin(2 * np.pi * 6.0 * t)), n) * g
    x *= 0.6 + 0.4 * dsp.passa_baixas(np.abs(atrito), 30)
    x = dsp.saturar(x * 1.5, 2.0) * _env(n, 0.08, 0.4)
    x += chapa(rng, n, 0.0, 120.0, 2.0, amp=0.6) + chapa(rng, n, 0.9, 160.0, 2.5, amp=0.4)
    x += estalos(rng, n, 40, 2000) * 0.25
    return _final(_cauda(x, 1.2), -1.0, rev=0.45, rt=3.0, brilho=0.4)


def passo_guindarrao(rng):
    """Pata do colosso: hidráulica, baque fundo, truque batendo e corrente."""
    d = 1.7
    n = _n(d)
    t = _t(n)
    hid = chiado(rng, n, 1800, 6500) * np.exp(-t / 0.18) * 0.5
    b = baque(n, 72.0, 34.0, 0.35, 0.05) * 1.4
    c = chapa(rng, n, 0.06, 131.0, 3.2, amp=0.7) + chapa(rng, n, 0.08, 287.0, 6.0, amp=0.3)
    corr = estalos(rng, n, 120, 2500) * np.exp(-np.clip(t - 0.1, 0, None) / 0.25) * 0.35
    return _final(_cauda(hid + b + c + corr, 0.8), -1.0, rev=0.35, rt=2.6, brilho=0.35)


# -----------------------------------------------------------------------------
#  Chispim (bando)
# -----------------------------------------------------------------------------
def chispim_chamado(rng):
    """Bando levantando voo: pios de lata e o bater de chapinhas."""
    d = 1.4
    n = _n(d)
    t = _t(n)
    x = np.zeros(n)
    for i in range(14):
        t0 = rng.uniform(0.0, 0.9)
        f0 = rng.uniform(2300, 3600)
        x += chirp(n, t0, rng.uniform(0.05, 0.11), f0, f0 * rng.uniform(1.15, 1.45), fm=rng.uniform(30, 60)) * rng.uniform(0.3, 0.8)
    asas = chiado(rng, n, 600, 4000) * (0.5 + 0.5 * np.abs(np.sin(2 * np.pi * 11.0 * t))) * _env(n, 0.05, 0.5) * 0.45
    asas += estalos(rng, n, 160, 3500) * _env(n, 0.02, 0.6) * 0.3
    return _final(_cauda(x + asas, 0.4), -2.5, rev=0.3, rt=1.6, brilho=0.6)


def chispim_urro(rng):
    """Pássaro de sucata abatido: estalo, chispa e pio caindo."""
    d = 0.7
    n = _n(d)
    t = _t(n)
    pop = dsp.passa_altas(dsp.ruido(n, rng), 1200) * np.exp(-t / 0.02)
    pio = chirp(n, 0.01, 0.35, 3400, 700, fm=45)
    crep = estalos(rng, n, 300, 4000) * np.exp(-t / 0.15) * 0.4
    return _final(_cauda(pop + pio + crep, 0.3), -3.0, rev=0.25, rt=1.2, brilho=0.6)


# -----------------------------------------------------------------------------
#  Ferrolho (catador)
# -----------------------------------------------------------------------------
def ferrolho_chamado(rng):
    """Matraca de servos e um bipe nervoso."""
    d = 0.9
    n = _n(d)
    t = _t(n)
    cliques = estalos(rng, n, 45, 2200, 0.004) * 1.2
    f = _glide([(0, 600), (0.3, 950), (0.6, 700), (1, 1000)], n)
    servo = dsp.banda_rbj(dsp.serra(f, n), 1400, 3.0) * _env(n, 0.05, 0.3) * 0.5
    bip = chirp(n, 0.55, 0.12, 1850, 1850) * 0.6 + chirp(n, 0.7, 0.1, 2400, 2400) * 0.5
    return _final(_cauda(cliques + servo + bip, 0.3), -3.0, rev=0.2, rt=1.2, brilho=0.6)


def ferrolho_urro(rng):
    """Curto-circuito: zumbido que sobe, chiado elétrico e o casco amassando."""
    d = 1.5
    n = _n(d)
    t = _t(n)
    f = _glide([(0, 110), (0.7, 260), (1, 90)], n)
    zum = dsp.saturar(dsp.pulso(f, n, 0.2) * 2.0, 3.0) * _env(n, 0.03, 0.3) * 0.6
    arco = estalos(rng, n, 900, 3000, 0.002) * (0.4 + 0.6 * (rng.uniform(0, 1, n) > 0.6)) * _env(n, 0.0, 0.4) * 0.8
    amassa = chapa(rng, n, 0.75, 180.0, 4.0, amp=0.8) + estalos(rng, n, 200, 1500) * _ss(0.72, 0.78, t / d) * 0.4
    return _final(_cauda(zum + arco + amassa, 0.5), -1.5, rev=0.3, rt=1.6, brilho=0.5)


def ferrolho_fecha(rng):
    """Casco se fechando: sopro pneumático, duas batidas de chapa e a trava."""
    d = 0.8
    n = _n(d)
    t = _t(n)
    ar = chiado(rng, n, 1500, 6000) * np.exp(-t / 0.08) * 0.5
    c1 = chapa(rng, n, 0.08, 210.0, 7.0, amp=0.9)
    c2 = chapa(rng, n, 0.2, 260.0, 8.0, amp=0.6)
    trava = chirp(n, 0.32, 0.03, 3200, 2800) * 0.5
    return _final(_cauda(ar + c1 + c2 + trava, 0.3), -2.0, rev=0.2, rt=1.2, brilho=0.5)


# -----------------------------------------------------------------------------
#  Escumeiro (patinador do lago)
# -----------------------------------------------------------------------------
def escumeiro_chamado(rng):
    """Apito borbulhante da caldeira e a catraca dos remos."""
    d = 1.5
    n = _n(d)
    t = _t(n)
    f = _glide([(0, 420), (0.4, 760), (1, 610)], n)
    ap = (dsp.seno(f, n) + 0.25 * dsp.seno(f * 2, n)) * _env(n, 0.15, 0.4) * 0.6
    ap += dsp.banda_rbj(dsp.ruido(n, rng), 700, 5.0) * _env(n, 0.15, 0.4) * 0.5
    bolhas = np.zeros(n)
    for i in range(18):
        bolhas += chirp(n, rng.uniform(0, 1.2), 0.04, rng.uniform(180, 420), rng.uniform(500, 900)) * rng.uniform(0.2, 0.5)
    catraca = estalos(rng, n, 25, 1800, 0.005) * 0.6
    return _final(_cauda(ap + bolhas + catraca, 0.4), -2.5, rev=0.3, rt=1.8, brilho=0.5)


def escumeiro_urro(rng):
    """Caldeira estourando: ronco, gemido de chapa e o chiado do metal."""
    d = 2.2
    n = _n(d)
    t = _t(n)
    ronco = dsp.passa_baixas(dsp.ruido(n, rng), 160) * 3.0 * _env(n, 0.05, 0.5)
    f = _glide([(0, 170), (0.5, 120), (1, 70)], n)
    gem = dsp.saturar(dsp.serra(f, n) * 1.4, 2.0) * _env(n, 0.1, 0.5) * 0.5
    crep = np.clip(np.abs(estalos(rng, n, 400, 3000)) * 8.0, 0.0, 1.0)
    chia = dsp.passa_altas(dsp.ruido(n, rng), 3500) * (0.4 + 0.6 * crep) * _env(n, 0.02, 0.6) * 0.3
    return _final(_cauda(ronco + gem + chia, 0.8), -1.5, rev=0.35, rt=2.2, brilho=0.4)


# -----------------------------------------------------------------------------
#  Vigia (drone de propaganda)
# -----------------------------------------------------------------------------
def vigia_chamado(rng):
    """Vinheta do alto-falante do império: três badaladas e o chiado do PA."""
    d = 2.8
    n = _n(d)
    t = _t(n)
    x = np.zeros(n)
    for i, (t0, f0) in enumerate(((0.0, 784.0), (0.42, 659.3), (0.84, 523.3))):
        x += chapa(rng, n, t0, f0, 2.2, parciais=(1.0, 2.0, 2.76, 3.0, 4.07, 5.4), brilho=0.7, amp=1.0 - i * 0.1)
    x += chapa(rng, n, 1.35, 392.0, 1.6, parciais=(1.0, 2.0, 2.76, 3.0, 4.07), brilho=0.6, amp=0.9)
    # o alto-falante: banda estreita, saturado, com zumbido de rede
    pa = dsp.banda_rbj(x, 1400, 0.9) * 1.6 + dsp.passa_banda(x, 400, 3500)
    pa = dsp.saturar(pa * 1.8, 2.5)
    zum = (dsp.seno(np.full(n, 100.0), n) + 0.5 * dsp.seno(np.full(n, 200.0), n)) * 0.05 * _env(n, 0.02, 0.2)
    chi = chiado(rng, n, 2000, 6000) * 0.04 * _env(n, 0.02, 0.2)
    return _final(_cauda(pa + zum + chi, 1.0), -1.5, rev=0.5, rt=2.8, brilho=0.45)


def vigia_urro(rng):
    """Microfonia aguda e a lâmpada estalando."""
    d = 1.1
    n = _n(d)
    t = _t(n)
    f = _glide([(0, 2300), (0.6, 2900), (1, 1800)], n)
    mic = dsp.saturar(dsp.seno(f, n) * 2.5, 3.0) * _env(n, 0.05, 0.4) * 0.5
    est = estalos(rng, n, 250, 3500) * _env(n, 0.0, 0.5) * 0.5
    vidro = chapa(rng, n, 0.02, 2100.0, 9.0, parciais=(1.0, 1.47, 2.31, 2.9, 3.6), brilho=0.8, amp=0.4)
    return _final(_cauda(mic + est + vidro, 0.4), -3.0, rev=0.25, rt=1.4, brilho=0.6)


# -----------------------------------------------------------------------------
#  Comuns
# -----------------------------------------------------------------------------
def queda_metal(rng):
    """Carcaça batendo no chão: pancada, chapas e sucata espalhando."""
    d = 2.0
    n = _n(d)
    t = _t(n)
    b = baque(n, 90.0, 40.0, 0.25) * 1.3
    c = chapa(rng, n, 0.0, 150.0, 3.0, amp=1.0) + chapa(rng, n, 0.12, 233.0, 4.5, amp=0.6) + chapa(rng, n, 0.3, 310.0, 6.0, amp=0.4)
    suc = estalos(rng, n, 140, 2000, 0.004) * np.exp(-t / 0.5) * 0.6
    return _final(_cauda(b + c + suc, 0.6), -1.0, rev=0.35, rt=2.2, brilho=0.4)


def golpe_metal(rng):
    """Cabo de aço estourando: estalo seco, chicotada que zune e range."""
    d = 1.4
    n = _n(d)
    t = _t(n)
    est = dsp.passa_altas(dsp.ruido(n, rng), 1500) * np.exp(-t / 0.012) * 1.5
    zune = dsp.karplus(180.0, n, rng, decai=0.997, brilho=0.6) * 0.7
    f = _glide([(0, 1400), (0.2, 300), (1, 120)], n)
    chic = dsp.seno(f, n) * np.exp(-t / 0.3) * 0.4
    ran = chapa(rng, n, 0.15, 95.0, 1.8, amp=0.4)
    return _final(_cauda(est + zune + chic + ran, 0.6), -1.0, rev=0.4, rt=2.4, brilho=0.45)


def respingo_metal(rng):
    """Metal derretido espirrando: plop grave e o chiado que crepita."""
    d = 1.4
    n = _n(d)
    t = _t(n)
    plop = baque(n, 120.0, 55.0, 0.12) * 0.8
    chia = dsp.passa_altas(dsp.ruido(n, rng), 2500) * np.exp(-t / 0.45) * 0.45
    crep = estalos(rng, n, 220, 3500) * np.exp(-t / 0.6) * 0.5
    return _final(_cauda(plop + chia + crep, 0.4), -3.0, rev=0.25, rt=1.6, brilho=0.5)


SONS = {
    "guindarrao_chamado": guindarrao_chamado, "guindarrao_urro": guindarrao_urro,
    "passo_guindarrao": passo_guindarrao,
    "chispim_chamado": chispim_chamado, "chispim_urro": chispim_urro,
    "ferrolho_chamado": ferrolho_chamado, "ferrolho_urro": ferrolho_urro, "ferrolho_fecha": ferrolho_fecha,
    "escumeiro_chamado": escumeiro_chamado, "escumeiro_urro": escumeiro_urro,
    "vigia_chamado": vigia_chamado, "vigia_urro": vigia_urro,
    "queda_metal": queda_metal, "golpe_metal": golpe_metal, "respingo_metal": respingo_metal,
}


def main():
    nomes = [a for a in sys.argv[1:] if not a.startswith("-")] or list(SONS)
    os.makedirs(SAIDA, exist_ok=True)
    for nome in nomes:
        rng = np.random.default_rng(3000 + sum(ord(c) for c in nome))
        audio = SONS[nome](rng)
        caminho = os.path.join(SAIDA, nome + ".ogg")
        gravar_ogg(caminho, audio, 4.0)
        print("%-20s %.2fs -> %s (%d KB)" % (nome, audio.shape[1] / SR, caminho, os.path.getsize(caminho) // 1024))


if __name__ == "__main__":
    main()

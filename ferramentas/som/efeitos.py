"""
GALÁXIA X — efeitos sonoros e ambientes (48 kHz, estéreo, em camadas).

Cada efeito é uma função que devolve (áudio (2, n), loop). Os nomes são os
mesmos que o jogo já usa em Game.sfx.tocar(...). Para manter o equilíbrio de
volume que o jogo já tinha, cada efeito novo é normalizado ao loudness do som
sintetizado antigo de mesmo nome (o código antigo do sfx.gd está portado no
fim deste arquivo, só para medir). Os laços (ambientes, motor, vento...) são
periódicos por construção: ruídos e filtros rodam sobre três cópias e fica a
do meio, eventos dão a volta no fim, frequências fecham ciclos inteiros.
"""
from __future__ import annotations

import math
import zlib

import numpy as np
from numba import njit
from scipy import signal

import dsp
from dsp import SR, amostras

DOIS_PI = 2.0 * math.pi
EFEITOS: dict = {}
ALVOS: dict = {}  # nome -> loudness alvo (LUFS momentâneo máx. p/ efeitos, integrado p/ laços)


def efeito(alvo=None, laco=False, ref=None, ajuste=0.0):
    """Registra um efeito. alvo = LUFS fixo; ref = nome do som antigo cujo
    loudness serve de alvo (padrão: o próprio nome); ajuste = dB a somar."""
    def deco(fn):
        nome = fn.__name__.rstrip("_")

        def gerar():
            rng = np.random.default_rng(zlib.crc32(nome.encode()))
            x = fn(rng)
            return _finalizar(nome, x, laco, alvo, ref, ajuste), laco
        EFEITOS[nome] = gerar
        return fn
    return deco


# =============================================================================
#  Utilidades
# =============================================================================
def _t(n):
    return np.arange(n, dtype=np.float64) / SR


def _env(n, ataque, tau, forma=1.0):
    t = _t(n)
    e = np.exp(-t / max(tau, 1e-5))
    if ataque > 0:
        e *= np.clip(t / ataque, 0.0, 1.0) ** forma
    return e


def _sino_env(n, k=1.0):
    """Envelope em meia-senóide elevada a k (rajadas, sopros)."""
    return np.sin(np.linspace(0, math.pi, n)) ** k


def _st(m, pan=0.0):
    return dsp.estereo(np.asarray(m, dtype=np.float64), pan)


def _st2(l, r):
    return np.stack([l, r]).astype(np.float32)


def _vazio(seg):
    return np.zeros((2, amostras(seg)), np.float32)


def _somar(dest, src, seg):
    dsp.somar_em(dest, src.astype(np.float32), amostras(seg))


def _ruido_bp(n, rng, f1, f2, ordem=2):
    return dsp.passa_banda(rng.standard_normal(n), f1, f2, ordem)


def _sala(x, rt=0.8, mix=0.2, pre=0.008, brilho=0.6, seed=3, cauda=None):
    """Reverb curto; aumenta o sinal para caber a cauda."""
    cauda = rt * 0.9 if cauda is None else cauda
    y = np.concatenate([x, np.zeros((2, amostras(cauda)), np.float32)], axis=1)
    ir = dsp.ir_reverb(rt, pre, brilho, seed=seed)
    return (y + dsp.convolver(y, ir) * mix).astype(np.float32)


def _varredura_fase(f0, f1, n, curva="exp"):
    k = np.linspace(0, 1, n)
    f = f0 * (f1 / f0) ** k if curva == "exp" else f0 + (f1 - f0) * k
    return f


def _bolha(f0, dur, sobe=0.7):
    """Bolha (ressonância de Minnaert): seno que sobe de tom e morre rápido."""
    n = amostras(dur)
    t = _t(n)
    f = f0 * (1.0 + sobe * t / dur)
    ph = np.cumsum(f) / SR
    return np.sin(DOIS_PI * ph) * np.exp(-t / (dur * 0.33)) * np.minimum(1.0, t / 0.0015)


def _sino(f, dur, razao=3.5, indice=2.0, tau=0.3, tau_i=None, ataque=0.001):
    n = amostras(dur)
    t = _t(n)
    idx = indice * np.exp(-t / (tau_i if tau_i else tau * 0.4))
    return dsp.fm(f, razao, idx, n) * _env(n, ataque, tau)


def _metal(f0, dur, razoes, amps, taus, rng):
    n = amostras(dur)
    t = _t(n)
    y = np.zeros(n)
    for r, a, tau in zip(razoes, amps, taus):
        y += a * np.sin(DOIS_PI * f0 * r * t + rng.uniform(0, DOIS_PI)) * np.exp(-t / tau)
    return y * np.minimum(1.0, t / 0.0008)


@njit(cache=True)
def _segurar(x, passo):
    """Sample & hold (redução de taxa, som 'digital' rasgado)."""
    y = np.empty_like(x)
    v = 0.0
    acc = 1.0
    for i in range(x.shape[0]):
        acc += 1.0
        if acc >= passo:
            acc -= passo
            v = x[i]
        y[i] = v
    return y


@njit(cache=True)
def _passa_baixa_1p(x, coef):
    y = np.empty_like(x)
    z = 0.0
    for i in range(x.shape[0]):
        z += (x[i] - z) * coef[i]
        y[i] = z
    return y


def _estalos(n, rng, qtd, ini, fim, amp=1.0, f1=1500.0, f2=7000.0, decai=True, pan=0.7):
    """Estalidos (detritos, crosta, faíscas) espalhados no estéreo."""
    out = np.zeros((2, n), np.float32)
    for _ in range(qtd):
        u = rng.random()
        pos = ini + (fim - ini) * (u ** 1.7 if decai else u)
        m = amostras(rng.uniform(0.002, 0.012))
        clique = rng.standard_normal(m) * np.exp(-np.arange(m) / (m * 0.3))
        a = amp * rng.uniform(0.3, 1.0) * ((1.0 - (pos - ini) / max(fim - ini, 1e-6)) ** 1.2 if decai else 1.0)
        dsp.somar_em(out, _st(clique * a, rng.uniform(-pan, pan)), amostras(pos))
    out[0] = dsp.passa_banda(out[0], f1, f2)
    out[1] = dsp.passa_banda(out[1], f1, f2)
    return out


# --- laços periódicos ---------------------------------------------------------
def _per(n, gerar_ruido, processar):
    """Gera ruído de n amostras, repete 3x, processa e devolve a cópia do meio
    (filtros IIR e convoluções ficam exatamente periódicos)."""
    x = gerar_ruido(n)
    y = processar(np.concatenate([x, x, x], axis=-1))
    return y[..., n:2 * n]


def _f_laco(f, dur):
    """Arredonda a frequência para fechar ciclos inteiros no laço."""
    return round(f * dur) / dur


def _no_laco(dest, src, ini):
    """Soma src em dest dando a volta no fim (eventos em laço)."""
    n = dest.shape[-1]
    i = ini % n
    while src.shape[-1] > 0:
        k = min(src.shape[-1], n - i)
        dest[..., i:i + k] += src[..., :k]
        src = src[..., k:]
        i = 0


def _sala_laco(x, rt, mix, pre=0.02, brilho=0.6, seed=5):
    n = x.shape[-1]
    ir = dsp.ir_reverb(rt, pre, brilho, seed=seed)
    xx = np.concatenate([x, x, x], axis=1)
    return (x + dsp.convolver(xx, ir)[:, n:2 * n] * mix).astype(np.float32)


def _ruido_estereo_laco(n, rng, f1, f2, corr=0.5):
    """Ruído de banda em laço, parcialmente decorrelacionado entre os canais."""
    c = rng.standard_normal(n)
    a = rng.standard_normal(n)
    b = rng.standard_normal(n)
    l = c * corr + a * (1 - corr)
    r = c * corr + b * (1 - corr)

    def bp(v):
        vv = np.concatenate([v, v, v])
        return dsp.passa_banda(vv, f1, f2)[n:2 * n]
    return _st2(bp(l), bp(r))


def _lfo(n, dur, periodo, fase=0.0):
    """LFO senoidal 0..1 com período que divide o laço."""
    per = dur / max(1, round(dur / periodo))
    return 0.5 + 0.5 * np.sin(DOIS_PI * (_t(n) / per + fase))


# --- finalização -----------------------------------------------------------------
def _medir(x, laco):
    if laco:
        return dsp.loudness(np.concatenate([x, x], axis=1))
    m = x.shape[-1]
    if m < amostras(0.4):
        x = np.concatenate([x, np.zeros((2, amostras(0.4) - m), np.float32)], axis=1)
    return dsp.loudness_max_momentaneo(x)


def _finalizar(nome, x, laco, alvo, ref, ajuste):
    x = np.asarray(x, dtype=np.float64)
    if x.ndim == 1:
        x = np.stack([x, x])
    # remove DC e subgraves inúteis
    if laco:
        n = x.shape[1]
        xx = np.concatenate([x, x, x], axis=1)
        x = dsp.passa_altas(xx, 22.0, 2)[:, n:2 * n]
    else:
        x = dsp.passa_altas(x, 22.0, 2)
        # corta o silêncio do fim e suaviza as bordas
        env = np.max(np.abs(x), axis=0)
        ult = np.nonzero(env > env.max() * dsp.db(-62))[0]
        if ult.size:
            x = x[:, :min(x.shape[1], int(ult[-1]) + amostras(0.02))]
        x = dsp.desvanecer(x.copy(), 0.0005, 0.015)
    if alvo is None:
        alvo = referencia(ref or nome)
    alvo += ajuste
    ALVOS[nome] = alvo
    lu = _medir(x.astype(np.float32), laco)
    x = x * dsp.db(alvo - lu)
    pico = float(np.max(np.abs(x)))
    if pico > dsp.db(-1.0):
        if laco:
            x = x * (dsp.db(-1.0) / pico)
        else:
            x = dsp.limitador(x.astype(np.float32), -1.0, 0.002, 0.08)
    return x.astype(np.float32)


# =============================================================================
#  TIROS
# =============================================================================
@efeito()
def laser(rng):
    """Tiro da X-1: pulso brilhante que despenca + 'zap' FM + clique + soco grave."""
    n = amostras(0.2)
    t = _t(n)
    f = _varredura_fase(2300.0, 480.0, n)
    corpo = dsp.pulso(f, n, larg=dsp.rampa(n, 0.28, 0.5))
    corpo = dsp.svf(corpo, _varredura_fase(9000.0, 2200.0, n), 1.2, "lp")
    corpo *= _env(n, 0.001, 0.05)
    zap = dsp.fm(_varredura_fase(3600.0, 900.0, n), 1.5, 2.5 * np.exp(-t / 0.02), n) * _env(n, 0.0005, 0.025)
    clique = dsp.passa_banda(rng.standard_normal(n), 2500, 9000) * _env(n, 0.0002, 0.004)
    soco = np.sin(DOIS_PI * np.cumsum(_varredura_fase(170.0, 80.0, n)) / SR) * _env(n, 0.001, 0.03)
    m = corpo * 0.6 + zap * 0.35 + clique * 0.25 + soco * 0.5
    x = _st2(m, dsp.svf(m, 7000.0, 0.7, "lp") * 0.92 + m * 0.08)
    return _sala(x, 0.35, 0.12, seed=11)


@efeito()
def plasma(rng):
    """Tiro carregado: supersaw que desaba, sub, chiado de plasma e estalos."""
    n = amostras(0.34)
    t = _t(n)
    f = _varredura_fase(950.0, 150.0, n)
    s = dsp.supersaw(f, n, rng, desafino=0.35, mistura=0.7)
    corte = _varredura_fase(7000.0, 700.0, n)
    s = np.stack([dsp.svf(s[0], corte, 1.6, "lp"), dsp.svf(s[1], corte, 1.6, "lp")]) * _env(n, 0.002, 0.09)
    sub = np.sin(DOIS_PI * np.cumsum(_varredura_fase(130.0, 48.0, n)) / SR) * _env(n, 0.002, 0.08)
    chiado = dsp.passa_banda(rng.standard_normal(n), 1800, 9000) * _env(n, 0.001, 0.05) * 0.35
    est = _estalos(n, rng, 14, 0.0, 0.16, 0.5, 2000, 8000)
    x = s * 0.8 + _st(sub * 0.7 + chiado) + est
    return _sala(dsp.saturar(x.astype(np.float32), 1.6, 0.5), 0.5, 0.15, seed=12)


@efeito()
def laser_inimigo(rng):
    """Tiro inimigo: mais grave e áspero, com trêmulo zumbido e anel metálico."""
    n = amostras(0.24)
    t = _t(n)
    f = _varredura_fase(720.0, 230.0, n)
    q = dsp.pulso(f, n, larg=0.5) * 0.6 + dsp.serra(f * 1.007, n) * 0.4
    q *= 0.75 + 0.25 * np.sin(DOIS_PI * 42.0 * t)
    q = dsp.banda_rbj(q, 1100.0, 1.2) * 1.4 + dsp.svf(q, 2600.0, 0.8, "lp") * 0.5
    anel = q * np.sin(DOIS_PI * 1730.0 * t) * 0.25
    m = (q + anel) * _env(n, 0.001, 0.07)
    m += dsp.passa_banda(rng.standard_normal(n), 800, 4000) * _env(n, 0.0003, 0.006) * 0.3
    return _sala(_st2(m, dsp.svf(m, 5000.0, 0.7, "lp")), 0.4, 0.12, seed=13)


# =============================================================================
#  EXPLOSÕES E IMPACTOS
# =============================================================================
def _explosao(rng, dur, boom_f0, boom_f1, tau_corpo, n_detritos, rt, mix, segunda=False):
    n = amostras(dur)
    t = _t(n)
    # estalo inicial
    crack = dsp.passa_altas(rng.standard_normal(n), 900) * _env(n, 0.0002, 0.009)
    # corpo: ruído com filtro fechando, dois canais meio decorrelacionados
    corte = 300.0 + 5200.0 * np.exp(-t / (tau_corpo * 0.5))
    c = rng.standard_normal(n)
    corpo = []
    for _ in range(2):
        v = c * 0.65 + rng.standard_normal(n) * 0.35
        corpo.append(dsp.svf(v, corte, 0.9, "lp", 2) * _env(n, 0.003, tau_corpo))
    corpo = np.stack(corpo) * 1.6
    # boom grave
    boom = np.sin(DOIS_PI * np.cumsum(_varredura_fase(boom_f0, boom_f1, n)) / SR) * _env(n, 0.004, tau_corpo * 0.9)
    boom = np.tanh(boom * 1.8)
    x = corpo + _st(crack * 0.7 + boom * 0.9)
    if segunda:
        k = amostras(0.13)
        seg = corpo[:, :n - k] * 0.55
        x[:, k:] += seg
    x += _estalos(n, rng, n_detritos, 0.03, dur * 0.8, 0.6, 1200, 6500)
    x = dsp.saturar(x.astype(np.float32), 1.3, 0.6)
    return _sala(x, rt, mix, brilho=0.45, seed=21)


@efeito()
def explosao(rng):
    return _explosao(rng, 1.0, 120.0, 40.0, 0.22, 26, 1.1, 0.22)


@efeito()
def explosao_grande(rng):
    return _explosao(rng, 2.2, 85.0, 28.0, 0.5, 60, 2.0, 0.3, segunda=True)


@efeito()
def bomba(rng):
    """A bomba da X-1: boom enorme, onda de choque varrendo o estéreo, ronco e
    chuva de detritos."""
    x = _explosao(rng, 3.0, 70.0, 24.0, 0.75, 90, 2.8, 0.34, segunda=True)
    n = x.shape[1]
    t = _t(n)
    # onda de choque: ruído com banda descendo, de um lado ao outro
    choque = dsp.svf(rng.standard_normal(n), 3200.0 * np.exp(-t / 0.35) + 180.0, 2.0, "bp")
    choque *= _env(n, 0.03, 0.35)
    pan = np.clip(-0.9 + t / 0.6, -0.9, 0.9)
    a = (pan + 1.0) * 0.25 * math.pi
    x[0] += (choque * np.cos(a) * 0.9).astype(np.float32)
    x[1] += (choque * np.sin(a) * 0.9).astype(np.float32)
    ronco = dsp.passa_baixas(rng.standard_normal(n), 140, 4) * _env(n, 0.15, 1.3) * 2.2
    x += _st(ronco)
    return x


@efeito()
def impacto(rng):
    """Bala acertando casco: clique, soco curto e um 'ting' de metal."""
    n = amostras(0.2)
    clique = dsp.passa_altas(rng.standard_normal(n), 2000) * _env(n, 0.0002, 0.006)
    soco = np.sin(DOIS_PI * np.cumsum(_varredura_fase(190.0, 85.0, n)) / SR) * _env(n, 0.001, 0.035)
    ting = _metal(1150.0, 0.2, [1.0, 2.76, 5.4], [0.5, 0.3, 0.15], [0.06, 0.035, 0.02], rng)
    corpo = dsp.svf(rng.standard_normal(n), 2400.0, 0.8, "lp") * _env(n, 0.001, 0.025)
    m = clique * 0.6 + soco * 0.8 + ting * 0.25 + corpo * 0.6
    return _sala(_st(m), 0.3, 0.12, seed=22)


@efeito()
def dano(rng):
    """A X-1 leva dano: estalo elétrico, ronco quadrado rasgado e baque."""
    n = amostras(0.42)
    t = _t(n)
    f = _varredura_fase(240.0, 65.0, n)
    q = dsp.pulso(f, n, 0.5) * 0.6 + rng.uniform(-1, 1, n) * 0.5 * (1 - t / t[-1])
    q = _segurar(q, 7.0)  # ~6,9 kHz: som digital, rasgado
    q = dsp.svf(q, 5000.0, 0.7, "lp") * _env(n, 0.001, 0.12)
    zap = dsp.fm(_varredura_fase(2100.0, 380.0, n), 0.51, 6.0 * np.exp(-t / 0.06), n) * _env(n, 0.0005, 0.05)
    baque = np.sin(DOIS_PI * np.cumsum(_varredura_fase(120.0, 45.0, n)) / SR) * _env(n, 0.002, 0.07)
    m = q * 0.7 + zap * 0.35 + baque * 0.8
    x = dsp.saturar(_st2(m, m * 0.97 + np.roll(m, 37) * 0.03), 2.0, 0.6)
    return _sala(x, 0.45, 0.15, seed=23)


@efeito()
def impacto_metal(rng):
    """Pancada metálica: placa inarmônica, golpe de ruído e soco grave."""
    n = amostras(0.9)
    clang = _metal(310.0, 0.9, [1.0, 1.59, 2.14, 2.65, 3.42, 4.07, 5.4, 6.8],
                   [0.6, 0.45, 0.4, 0.3, 0.25, 0.2, 0.12, 0.08], [0.55, 0.42, 0.33, 0.26, 0.2, 0.15, 0.1, 0.07], rng)
    golpe = dsp.passa_banda(rng.standard_normal(n), 1500, 9000) * _env(n, 0.0002, 0.012)
    soco = np.sin(DOIS_PI * np.cumsum(_varredura_fase(110.0, 55.0, n)) / SR) * _env(n, 0.001, 0.06)
    m = clang * 0.6 + golpe * 0.5 + soco * 0.7
    l = m + _metal(318.0, 0.9, [1.0, 2.14, 3.42], [0.15, 0.1, 0.05], [0.5, 0.3, 0.2], rng) * 0.6
    return _sala(dsp.saturar(_st2(l, m), 1.4, 0.4), 1.0, 0.2, seed=24)


# =============================================================================
#  ITENS, MENU E INTERFACE
# =============================================================================
def _arpejo_sinos(freqs, passo, tau=0.25, razao=3.5, indice=1.6, brilho_ruido=0.0, rng=None, abrir=0.6):
    dur = passo * len(freqs) + tau * 4
    x = _vazio(dur)
    for i, f in enumerate(freqs):
        pan = -abrir + 2 * abrir * (i / max(1, len(freqs) - 1))
        s = _sino(f, tau * 4, razao, indice, tau) * 0.7 + _sino(f * 2.0, tau * 4, 1.0, 0.5, tau * 0.5) * 0.18
        _somar(x, _st(s, pan), i * passo)
    if brilho_ruido > 0 and rng is not None:
        n = x.shape[1]
        brilho = dsp.passa_altas(rng.standard_normal((2, n)), 6500) * _env(n, 0.01, passo * len(freqs) * 0.8)
        x += (brilho * brilho_ruido).astype(np.float32)
    return x


@efeito()
def item(rng):
    """Pegou um item: arpejo de sinos subindo (Mi, Lá, Dó#, Mi, Lá)."""
    x = _arpejo_sinos([659.26, 880.0, 1108.73, 1318.51, 1760.0], 0.045, 0.16, 3.5, 1.4, 0.06, rng)
    return _sala(x, 0.9, 0.22, seed=31)


@efeito()
def anel(rng):
    """Anel coletado: duas notas de vidro e um brilho no ar."""
    x = _arpejo_sinos([987.77, 1479.98], 0.07, 0.2, 1.41, 1.2, 0.08, rng, abrir=0.3)
    return _sala(x, 0.8, 0.2, seed=32)


@efeito()
def menu(rng):
    """Navegar no menu: 'blip' macio com clique."""
    n = amostras(0.1)
    s = np.sin(DOIS_PI * 880.0 * _t(n)) * 0.8 + np.sin(DOIS_PI * 1760.0 * _t(n)) * 0.18
    s *= _env(n, 0.0015, 0.028)
    s += dsp.passa_altas(rng.standard_normal(n), 3000) * _env(n, 0.0001, 0.0015) * 0.15
    return _sala(_st2(s, s), 0.25, 0.08, seed=33)


@efeito(ref="menu", ajuste=-7.0)
def interface(rng):
    """Passar o cursor (hover): toque agudo bem discreto."""
    n = amostras(0.06)
    s = np.sin(DOIS_PI * 1760.0 * _t(n)) * 0.8 + np.sin(DOIS_PI * 3520.0 * _t(n)) * 0.12
    s *= _env(n, 0.001, 0.012)
    return _sala(_st2(s, s), 0.2, 0.06, seed=34)


@efeito()
def confirmar(rng):
    """Confirmar: duas notas brilhantes subindo (Mi, Si) e um sopro curto."""
    x = _vazio(0.4)
    for i, f in enumerate((659.26, 987.77)):
        n = amostras(0.3)
        p = dsp.svf(dsp.pulso(f, n, 0.25), 4200.0, 0.8, "lp") * _env(n, 0.001, 0.07)
        s = np.sin(DOIS_PI * f * _t(n)) * _env(n, 0.002, 0.1)
        _somar(x, _st(p * 0.35 + s * 0.6, -0.15 + 0.3 * i), i * 0.06)
    n = x.shape[1]
    x += _st(dsp.passa_banda(rng.standard_normal(n), 2000, 7000) * _env(n, 0.01, 0.04) * 0.08)
    return _sala(x, 0.5, 0.15, seed=35)


@efeito()
def checkpoint(rng):
    """Checkpoint: arpejo de Dó maior em sinos sobre um acorde que abre."""
    x = _arpejo_sinos([523.25, 659.26, 783.99, 1046.5], 0.09, 0.3, 3.5, 1.5, 0.05, rng)
    n = x.shape[1]
    t = _t(n)
    acorde = sum(np.sin(DOIS_PI * f * t) for f in (523.25, 659.26, 783.99)) * dsp.adsr(n, 0.12, 0.3, 0.6, 0.5, 0.45)
    x += _st(acorde * 0.12)
    return _sala(x, 1.3, 0.25, seed=36)


@efeito()
def vitoria(rng):
    """Vitória: arpejo de Ré maior em sinos e metais curtos (casa com a fanfarra)."""
    notas = [587.33, 739.99, 880.0, 1174.66, 880.0, 1174.66, 1479.98]
    x = _arpejo_sinos(notas, 0.12, 0.3, 3.5, 1.6, 0.05, rng)
    for i, f in enumerate(notas):
        n = amostras(0.4)
        m = dsp.serra(f * 0.5, n) * 0.5 + dsp.serra(f * 0.5 * 1.004, n) * 0.5
        m = dsp.svf(m, 900.0 + 2500.0 * _env(n, 0.02, 0.1), 1.0, "lp") * dsp.adsr(n, 0.015, 0.1, 0.5, 0.15, 0.1)
        _somar(x, _st(m * 0.18, 0.0), i * 0.12)
    return _sala(x, 1.4, 0.25, seed=37)


@efeito()
def tink(rng):
    """'Tink': ricochete metálico minúsculo."""
    s = _metal(2600.0, 0.12, [1.0, 1.41, 2.76], [0.7, 0.3, 0.15], [0.03, 0.02, 0.012], rng)
    s += dsp.passa_altas(rng.standard_normal(s.shape[0]), 4000) * _env(s.shape[0], 0.0001, 0.002) * 0.2
    return _sala(_st(s, 0.1), 0.25, 0.1, seed=38)


@efeito()
def brilho(rng):
    """Brilho: cintilação aguda de sinos e ar faiscando."""
    x = _arpejo_sinos([1318.51, 1760.0, 2637.02, 3520.0], 0.05, 0.18, 1.0, 1.0, 0.0, rng, abrir=0.8)
    n = x.shape[1]
    t = _t(n)
    fa = dsp.passa_altas(rng.standard_normal((2, n)), 7000) * _env(n, 0.04, 0.18)
    fa *= (0.6 + 0.4 * np.sin(DOIS_PI * 23.0 * t))
    x += (fa * 0.12).astype(np.float32)
    return _sala(x, 1.4, 0.32, seed=39)


@efeito(ref="menu", ajuste=1.0)
def trava_mira(rng):
    """Trava de mira: dois bipes subindo e um clique de travamento."""
    x = _vazio(0.35)
    for i, f in enumerate((1567.98, 2093.0)):
        n = amostras(0.05)
        b = dsp.svf(dsp.pulso(f, n, 0.5), 6000.0, 0.7, "lp") * dsp.adsr(n, 0.002, 0.02, 0.6, 0.01, 0.04)
        _somar(x, _st(b * 0.5), i * 0.07)
    n = amostras(0.12)
    trava = _metal(3100.0, 0.12, [1.0, 2.3], [0.5, 0.2], [0.02, 0.01], rng)
    trava += dsp.passa_altas(rng.standard_normal(n), 2500) * _env(n, 0.0001, 0.003) * 0.5
    _somar(x, _st(trava), 0.15)
    return _sala(x, 0.3, 0.1, seed=40)


@efeito(ref="menu", ajuste=-2.0)
def radio_clique(rng):
    """Rádio: clique do botão, chiado de estática e clique de soltar."""
    x = _vazio(0.22)
    n = amostras(0.004)
    clique = dsp.passa_altas(rng.standard_normal(n), 1500) * np.exp(-np.arange(n) / (n * 0.25))
    _somar(x, _st(clique * 0.9), 0.0)
    n = amostras(0.16)
    est = dsp.passa_banda(rng.standard_normal(n), 1400, 3600) * dsp.adsr(n, 0.004, 0.05, 0.6, 0.03, 0.13)
    est *= 0.7 + 0.3 * (rng.random(n) > 0.97)
    est = _segurar(est, 2.0)
    _somar(x, _st(est * 0.35), 0.008)
    _somar(x, _st(clique * 0.6), 0.17)
    return x


# =============================================================================
#  ALERTA, WARP, MANOBRAS, CINEMÁTICAS
# =============================================================================
@efeito()
def alerta(rng):
    """Alerta de chefe: sirene de dois tons, encorpada e com sala."""
    dur = 1.6
    n = amostras(dur)
    t = _t(n)
    alvo = np.where((t // 0.2) % 2 == 0, 740.0, 520.0)
    f = _passa_baixa_1p(alvo, np.full(n, 1.0 - math.exp(-1.0 / (0.012 * SR))))
    s = dsp.serra(f, n) * 0.5 + dsp.pulso(f * 1.003, n, 0.5) * 0.4
    s = dsp.banda_rbj(s, 1250.0, 1.3) * 1.5 + dsp.svf(s, 2400.0, 0.7, "lp") * 0.5
    s += np.sin(DOIS_PI * np.cumsum(f * 0.5) / SR) * 0.35
    env = np.minimum(1.0, t * 40.0) * np.minimum(1.0, (dur - t) * 6.0)
    pulso_tom = 0.85 + 0.15 * np.exp(-((t % 0.2) / 0.05))
    m = dsp.saturar((s * env * pulso_tom * 0.5).astype(np.float32), 1.5, 0.5)
    return _sala(_st2(m, m), 0.9, 0.2, seed=41)


@efeito()
def warp(rng):
    """Salto de dobra: tom subindo, ruído em subida, brilhos e um sopro final."""
    dur = 1.9
    n = amostras(dur)
    t = _t(n)
    k = t / dur
    f = 55.0 * (16.0 ** (k ** 1.6))
    tom = dsp.supersaw(f, n, rng, desafino=0.25, mistura=0.6)
    tom = np.stack([dsp.svf(tom[c], 300.0 + 6000.0 * k ** 2, 1.4, "lp") for c in range(2)])
    env = np.minimum(1.0, k * 6.0) * (1.0 - k) ** 0.6
    sobe = np.stack([dsp.svf(rng.standard_normal(n), 250.0 * (24.0 ** k), 3.0, "bp") for _ in range(2)])
    cint = dsp.fm(1760.0 * (2.0 ** k), 2.0, 1.5, n) * (k ** 2) * 0.15
    x = tom * env * 0.55 + sobe * env * 0.6 + _st(cint * env)
    m = amostras(0.5)
    sopro = dsp.svf(rng.standard_normal(m), np.linspace(4000, 400, m), 1.5, "bp") * _sino_env(m, 1.5)
    _somar(x, _st(sopro * 0.9), dur - 0.45)
    x = dsp.chorus(x.astype(np.float32), 0.4, 3.0, 12.0, 0.3)
    return _sala(x, 1.6, 0.3, seed=42)


@efeito()
def giro(rng):
    """Giro (tonneau): sopro de ar passando de um lado ao outro."""
    dur = 0.48
    n = amostras(dur)
    k = np.linspace(0, 1, n)
    centro = 600.0 + 2200.0 * np.sin(math.pi * k) ** 2
    s = dsp.svf(dsp.ruido_rosa(n, rng) * 3.0, centro, 1.8, "bp") * _sino_env(n, 1.4)
    ar = np.sin(DOIS_PI * np.cumsum(300.0 + 260.0 * np.sin(math.pi * k)) / SR) * _sino_env(n, 2.0) * 0.08
    m = s + ar
    pan = -0.8 + 1.6 * k
    a = (pan + 1.0) * 0.25 * math.pi
    x = _st2(m * np.cos(a) * 1.41, m * np.sin(a) * 1.41)
    return _sala(x, 0.5, 0.12, seed=43)


@efeito()
def sopro(rng):
    """Sopro / rajada (descida, transições): ar encorpado que cresce e passa."""
    dur = 0.85
    n = amostras(dur)
    k = np.linspace(0, 1, n)
    c = 380.0 + 1300.0 * np.sin(math.pi * k)
    l = dsp.svf(dsp.ruido_rosa(n, rng) * 3.0, c, 1.3, "bp")
    r = dsp.svf(dsp.ruido_rosa(n, rng) * 3.0, c * 1.06, 1.3, "bp")
    corpo = dsp.passa_baixas(rng.standard_normal(n), 220, 2) * 0.6
    env = _sino_env(n, 1.3)
    pan = 0.5 - k
    a = (pan + 1.0) * 0.25 * math.pi
    x = _st2((l * 0.7 + corpo) * env * np.cos(a) * 1.41, (r * 0.7 + corpo) * env * np.sin(a) * 1.41)
    return _sala(x, 0.7, 0.15, seed=44)


@efeito()
def braam(rng):
    """BRAAM de cinema em Ré: metais graves rasgados, sub e um golpe de taiko."""
    dur = 3.2
    n = amostras(dur)
    t = _t(n)
    env = dsp.adsr(n, 0.04, 0.6, 0.65, 1.1, 2.0)
    corte = 180.0 + 1700.0 * np.exp(-t / 0.45) * np.minimum(1.0, t / 0.05) + 380.0 * env
    x = np.zeros((2, n))
    for f, a in ((36.71, 0.8), (73.42, 1.0), (110.0, 0.55), (146.83, 0.45), (220.0, 0.2)):
        s = dsp.supersaw(f, n, rng, desafino=0.12, mistura=0.55, abertura=0.8)
        x += s * a
    x = np.stack([dsp.svf(x[c], corte, 1.1, "lp", 2) for c in range(2)]) * env
    x = dsp.saturar((x * 0.9).astype(np.float32), 2.2, 0.8).astype(np.float64)
    sub = np.sin(DOIS_PI * 36.71 * t) * env * 0.6
    golpe = (np.sin(DOIS_PI * np.cumsum(_varredura_fase(95.0, 42.0, n)) / SR) * _env(n, 0.002, 0.25)
             + dsp.passa_baixas(rng.standard_normal(n), 1200) * _env(n, 0.001, 0.05) * 0.8)
    x += _st(sub + golpe * 0.9)
    return _sala(x.astype(np.float32), 2.6, 0.32, brilho=0.45, seed=45)


@efeito(ref="explosao", ajuste=-2.0)
def rugido(rng):
    """Rugido de chefe: rosnado grave com formantes, subharmônico e bafo."""
    dur = 2.3
    n = amostras(dur)
    t = _t(n)
    k = t / dur
    jitter = dsp.passa_baixas(rng.standard_normal(n), 9.0, 2)
    jitter /= np.max(np.abs(jitter)) + 1e-9
    f0 = 64.0 * (1.0 + 0.07 * jitter) * (1.0 + 0.25 * np.sin(math.pi * np.minimum(1.0, k * 1.6))) * (1.0 - 0.3 * k ** 3)
    voz = dsp.serra(f0, n) + dsp.pulso(f0 * 0.5, n, 0.4) * 0.6
    voz *= 0.7 + 0.3 * np.sin(DOIS_PI * 27.0 * t)  # aspereza
    form1 = np.interp(k, [0, 0.5, 1], [720, 640, 460])
    form2 = np.interp(k, [0, 0.5, 1], [1180, 1050, 820])
    v = (dsp.svf(voz, form1, 5.0, "bp") * 1.2 + dsp.svf(voz, form2, 6.0, "bp") * 0.8
         + dsp.svf(voz, 2550.0, 7.0, "bp") * 0.35 + dsp.passa_baixas(voz, 300) * 0.6)
    bafo = dsp.svf(rng.standard_normal(n), form1 * 1.5, 2.0, "bp") * 0.35
    env = dsp.adsr(n, 0.12, 0.5, 0.8, 0.6, dur - 0.6)
    m = (v + bafo) * env
    m = dsp.saturar(_st2(m, dsp.svf(m, 3500.0, 0.7, "lp")), 2.5, 0.7)
    return _sala(m, 2.0, 0.28, brilho=0.4, seed=46)


@efeito(ref="checkpoint")
def escudo(rng):
    """Escudo: varredura FM subindo, zumbido de energia e um 'zing' que fica."""
    dur = 0.8
    n = amostras(dur)
    t = _t(n)
    k = t / dur
    f = 220.0 * (4.0 ** np.minimum(1.0, k * 2.2))
    s = dsp.fm(f, 2.0, 3.0 * (1 - k) + 0.4, n) * dsp.adsr(n, 0.03, 0.3, 0.5, 0.25, 0.5)
    hum = (np.sin(DOIS_PI * 110.0 * t) + 0.4 * np.sin(DOIS_PI * 220.0 * t)) * _sino_env(n, 0.8) * 0.4
    zing = _sino(1760.0, dur, 1.0, 0.8, 0.25) * np.clip((t - 0.3) / 0.02, 0, 1) * 0.25
    m = s * 0.5 + hum + zing
    x = dsp.chorus(_st(m).astype(np.float32), 1.2, 4.0, 8.0, 0.5)
    return _sala(x, 0.9, 0.2, seed=47)


@efeito(alvo=-15.0)
def canto_baleia(rng):
    """Canto da baleia ciborgue de Nerídia: glissando com formantes, anel
    metálico e a água em volta (abafado, longe)."""
    dur = 3.6
    n = amostras(dur)
    t = _t(n)
    k = t / dur
    f = np.interp(k, [0, 0.25, 0.55, 0.8, 1], [150, 255, 210, 290, 170]) * (1 + 0.012 * np.sin(DOIS_PI * 4.0 * t))
    ph = np.cumsum(f) / SR
    y = np.sin(DOIS_PI * ph) + 0.45 * np.sin(2 * DOIS_PI * ph + 0.3) + 0.15 * dsp.serra(f, n)
    y = dsp.banda_rbj(y, 480.0, 1.5) * 1.8 + dsp.banda_rbj(y, 1300.0, 2.5) * 0.8 + y * 0.25
    anel = y * np.sin(DOIS_PI * np.cumsum(f * 5.03) / SR) * 0.22
    env = dsp.adsr(n, 0.6, 0.8, 0.8, 1.0, dur - 1.0)
    m = dsp.passa_baixas((y + anel) * env, 2600, 2)
    x = _st2(m, np.roll(m, amostras(0.011)))
    return _sala(x, 4.5, 0.55, pre=0.05, brilho=0.3, seed=48)


@efeito(alvo=-10.0)
def mergulho(rng):
    """A nave rompe a superfície do mar: estouro de água, spray, o mundo fica
    abafado e um borbulhar grave que vai sumindo (~1,5 s)."""
    dur = 1.6
    n = amostras(dur)
    t = _t(n)
    x = np.zeros((2, n))
    # estouro: ruído largo com ataque seco + tapa grave
    estouro = dsp.passa_banda(rng.standard_normal(n), 400, 7000) * _env(n, 0.002, 0.07)
    tapa = np.sin(DOIS_PI * np.cumsum(_varredura_fase(140.0, 60.0, n)) / SR) * _env(n, 0.001, 0.05)
    x += _st(estouro * 1.0 + tapa * 0.9)
    # spray: chiado agudo granulado, dos dois lados
    for c in range(2):
        g = (rng.random(n) > 0.6).astype(float)
        spray = dsp.passa_altas(rng.standard_normal(n) * g, 2500) * _env(n, 0.01, 0.22)
        x[c] += spray * 0.45
    # mergulho: ronco abafado que cresce quando a água fecha por cima
    abafado = dsp.passa_baixas(rng.standard_normal(n), 320, 4) * dsp.adsr(n, 0.12, 0.3, 0.6, 0.7, 0.45) * 2.5
    x += _st(abafado)
    # borbulhar grave que some
    bolhas = np.zeros((2, n))
    for _ in range(70):
        u = rng.random() ** 1.5
        ini = 0.06 + u * 1.3
        f0 = rng.uniform(140.0, 520.0) * (1.0 + 0.6 * u)
        d = rng.uniform(0.025, 0.08)
        a = rng.uniform(0.35, 1.0) * (1.0 - u) ** 1.3
        dsp.somar_em(bolhas, _st(_bolha(f0, d, 0.8) * a, rng.uniform(-0.6, 0.6)), amostras(ini))
    x += dsp.passa_baixas(bolhas, 1800, 2) * 0.55
    x *= np.minimum(1.0, (dur - t) / 0.3)[None, :]
    return _sala(x.astype(np.float32), 1.1, 0.2, brilho=0.3, seed=49)


# =============================================================================
#  LAÇOS (motor, reentrada, hidrojato, vento)
# =============================================================================
@efeito(alvo=-24.0, laco=True)
def motor(rng):
    """Motor da X-1 (laço de 4 s): ronco grave, jato de ar e turbina aguda."""
    dur = 4.0
    n = amostras(dur)
    t = _t(n)
    lfo = _lfo(n, dur, 4.0)
    lfo2 = _lfo(n, dur, 1.0, 0.3)
    f1 = _f_laco(55.0, dur)
    ronco = dsp.serra(f1 * (1 + 0.004 * (lfo - 0.5)), n) * 0.5 + dsp.pulso(_f_laco(110.25, dur), n, 0.3) * 0.3
    ronco = dsp.svf(np.concatenate([ronco] * 3), 380.0, 0.9, "lp", 2)[n:2 * n] * (0.85 + 0.15 * lfo2)
    jato = _ruido_estereo_laco(n, rng, 700, 3200, 0.6) * (0.7 + 0.3 * lfo)[None, :] * 0.9
    turb = np.sin(DOIS_PI * _f_laco(1760.0, dur) * t + 0.6 * np.sin(DOIS_PI * t / 2.0)) * 0.05
    x = jato + _st(ronco + turb)
    return _sala_laco(x.astype(np.float32), 0.6, 0.15, seed=51)


@efeito(alvo=-23.0, laco=True)
def reentrada(rng):
    """Reentrada na atmosfera (laço de 4 s): ronco de fogo, apito e estalos."""
    dur = 4.0
    n = amostras(dur)
    t = _t(n)
    surto = 0.65 + 0.35 * _lfo(n, dur, 2.0) * _lfo(n, dur, 4.0 / 3.0, 0.2)
    ronco = np.stack([_per(n, lambda m: rng.standard_normal(m), lambda v: dsp.passa_baixas(v, 520, 3)) for _ in range(2)])
    ronco *= surto[None, :] * 2.2
    apito = _ruido_estereo_laco(n, rng, 1800, 4200, 0.7) * (0.25 + 0.2 * _lfo(n, dur, 1.0))[None, :]
    sub = np.sin(DOIS_PI * _f_laco(41.0, dur) * t) * 0.35 * surto
    est = np.zeros((2, n), np.float32)
    for _ in range(80):
        m = amostras(rng.uniform(0.002, 0.01))
        c = rng.standard_normal(m) * np.exp(-np.arange(m) / (m * 0.3)) * rng.uniform(0.2, 0.8)
        _no_laco(est, _st(c, rng.uniform(-0.8, 0.8)), int(rng.integers(n)))
    est = np.stack([_per(n, lambda m, c=c: est[c], lambda v: dsp.passa_banda(v, 1500, 6000)) for c in range(2)])
    x = ronco + apito + _st(sub) + est * 0.6
    return _sala_laco(x.astype(np.float32), 1.0, 0.2, seed=52)


@efeito(alvo=-27.0, laco=True)
def hidrojato(rng):
    """Hidrojatos debaixo d'água (laço de 3 s, sutil): fluxo abafado e bolhas."""
    dur = 3.0
    n = amostras(dur)
    t = _t(n)
    mod = 0.75 + 0.25 * _lfo(n, dur, 1.5) * _lfo(n, dur, 0.75, 0.4)
    fluxo = np.stack([_per(n, lambda m: rng.standard_normal(m), lambda v: dsp.passa_baixas(v, 650, 3)) for _ in range(2)])
    fluxo *= mod[None, :] * 1.8
    bolhas = np.zeros((2, n))
    for _ in range(90):
        b = _bolha(rng.uniform(380.0, 1500.0), rng.uniform(0.012, 0.04), 0.9) * rng.uniform(0.1, 0.4)
        _no_laco(bolhas, _st(b, rng.uniform(-0.7, 0.7)), int(rng.integers(n)))
    bolhas = np.stack([_per(n, lambda m, c=c: bolhas[c], lambda v: dsp.passa_baixas(v, 2200, 2)) for c in range(2)])
    hum = np.sin(DOIS_PI * _f_laco(70.0, dur) * t) * 0.18
    x = fluxo + bolhas * 0.6 + _st(hum)
    return _sala_laco(x.astype(np.float32), 0.9, 0.18, brilho=0.3, seed=53)


def _vento(rng, dur, f1, f2, apito=True, areia=False):
    n = amostras(dur)
    t = _t(n)
    rajada = 0.45 + 0.55 * (_lfo(n, dur, dur / 2) * 0.6 + _lfo(n, dur, dur / 3, 0.37) * 0.4)
    x = np.zeros((2, n))
    for c in range(2):
        base = _per(n, lambda m: dsp.ruido_rosa(m, rng) * 3.0, lambda v: v)
        corte = np.concatenate([f1 + (f2 - f1) * rajada] * 3)
        y = dsp.svf(np.concatenate([base] * 3), corte, 1.4, "bp")[n:2 * n]
        x[c] = y * rajada * 1.4
    if apito:
        f = _f_laco(760.0, dur)
        cf = f * (1.0 + 0.12 * (_lfo(n, dur, dur / 2, 0.1) - 0.5))
        w = dsp.svf(np.concatenate([rng.standard_normal(n)] * 3), np.concatenate([cf] * 3), 12.0, "bp")[n:2 * n]
        x += _st(w * rajada ** 2 * 0.35)
    if areia:
        chiado = _ruido_estereo_laco(n, rng, 3500, 12000, 0.3) * (np.maximum(0.0, rajada - 0.6) * 2.5)[None, :]
        x += chiado * 0.8
    return x


@efeito(alvo=-25.0, laco=True)
def vento(rng):
    """Vento em rajadas (laço de 8 s), para abismos, planaltos e cinemáticas."""
    return _sala_laco(_vento(rng, 8.0, 350.0, 1500.0).astype(np.float32), 1.2, 0.15, seed=54)


# =============================================================================
#  AMBIENTES (laços de 16 s)
# =============================================================================
D_AMB = 16.0


def _drone(n, dur, fs_amps, lfos=(16.0, 8.0)):
    t = _t(n)
    y = np.zeros(n)
    for i, (f, a) in enumerate(fs_amps):
        l = _lfo(n, dur, lfos[i % len(lfos)], i * 0.23)
        y += np.sin(DOIS_PI * _f_laco(f, dur) * t + i) * a * (0.6 + 0.4 * l)
    return y


def _cama(n, rng, corte, nivel, periodo=16.0):
    """Cama de ruído escuro, estéreo, com respiração lenta."""
    dur = n / SR
    l = _lfo(n, dur, periodo)
    x = np.stack([_per(n, lambda m: rng.standard_normal(m), lambda v: dsp.passa_baixas(v, corte, 2)) for _ in range(2)])
    return x * (0.7 + 0.3 * l)[None, :] * nivel


@efeito(alvo=-21.0, laco=True)
def espaco(rng):
    """Espaço profundo: drone em quintas, ar escuro e um brilho distante."""
    n = amostras(D_AMB)
    d = _drone(n, D_AMB, [(55.0, 0.3), (55.0625, 0.15), (82.5, 0.16), (110.0, 0.09), (164.875, 0.04)])
    brilho = _drone(n, D_AMB, [(880.0, 0.012), (1320.0, 0.008), (1760.0, 0.005)], lfos=(16.0 / 3, 4.0, 8.0))
    x = _st(d + brilho) + _cama(n, rng, 380.0, 1.2)
    return _sala_laco(x.astype(np.float32), 4.5, 0.45, seed=61)


@efeito(alvo=-21.0, laco=True)
def nebulosa(rng):
    """Nebulosa: o espaço com gás brilhando — sopros de banda e sinos de vidro."""
    n = amostras(D_AMB)
    d = _drone(n, D_AMB, [(55.0, 0.25), (82.5, 0.16), (110.0, 0.1), (164.875, 0.06), (247.5, 0.04)])
    x = _st(d) + _cama(n, rng, 500.0, 1.0)
    l = _lfo(n, D_AMB, 8.0, 0.1)
    gas = np.stack([_per(n, lambda m: rng.standard_normal(m),
                         lambda v: dsp.svf(v, np.concatenate([600.0 + 1800.0 * l] * 3), 3.0, "bp")) for _ in range(2)])
    x += gas * (0.3 + 0.7 * l)[None, :] * 0.35
    for i in range(7):
        f = [659.26, 987.77, 1318.51, 1479.98, 1975.53][int(rng.integers(5))]
        s = _sino(f, 3.5, 1.41, 1.2, 0.9) * rng.uniform(0.04, 0.08)
        _no_laco(x, _st(s, rng.uniform(-0.7, 0.7)), amostras(i * D_AMB / 7 + rng.uniform(0, 1.5)))
    return _sala_laco(x.astype(np.float32), 5.0, 0.5, brilho=0.7, seed=62)


@efeito(alvo=-21.0, laco=True)
def solar(rng):
    """Tempestade solar: ronco da estrela, chiado de plasma em surtos e estalos."""
    n = amostras(D_AMB)
    t = _t(n)
    surto = 0.55 + 0.45 * _lfo(n, D_AMB, 16.0) * _lfo(n, D_AMB, 4.0, 0.3)
    d = _drone(n, D_AMB, [(36.0, 0.32), (54.0, 0.16), (72.0, 0.06)]) * (0.7 + 0.3 * surto)
    plasma = _ruido_estereo_laco(n, rng, 2000, 9000, 0.4) * surto[None, :] * 0.55
    x = _st(d) + _cama(n, rng, 260.0, 2.0) + plasma
    est = np.zeros((2, n), np.float32)
    for _ in range(70):
        m = amostras(rng.uniform(0.002, 0.02))
        c = rng.standard_normal(m) * np.exp(-np.arange(m) / (m * 0.3)) * rng.uniform(0.1, 0.5)
        _no_laco(est, _st(c, rng.uniform(-0.8, 0.8)), int(rng.integers(n)))
    x += np.stack([_per(n, lambda m, c=c: est[c], lambda v: dsp.passa_banda(v, 900, 7000)) for c in range(2)])
    for i in range(2):
        m = amostras(2.5)
        flare = dsp.svf(rng.standard_normal(m), np.linspace(2500, 300, m), 1.5, "bp") * _sino_env(m, 2.0) * 0.4
        _no_laco(x, _st(flare, rng.uniform(-0.5, 0.5)), amostras(3.0 + i * 8.0))
    return _sala_laco(x.astype(np.float32), 3.0, 0.3, seed=63)


@efeito(alvo=-20.0, laco=True)
def oceano(rng):
    """Fundo do mar de Nerídia: pressão grave, correntes, bolhas e baleias ao longe."""
    n = amostras(D_AMB)
    d = _drone(n, D_AMB, [(41.25, 0.35), (61.875, 0.15)])
    x = _st(d) + _cama(n, rng, 300.0, 2.6, 8.0)
    for _ in range(40):
        b = _bolha(rng.uniform(300.0, 900.0), rng.uniform(0.03, 0.08), 0.9) * rng.uniform(0.04, 0.12)
        _no_laco(x, _st(b, rng.uniform(-0.7, 0.7)), int(rng.integers(n)))
    for i, f in enumerate((150.0, 190.0)):
        m = amostras(4.0)
        k = np.linspace(0, 1, m)
        fv = f * np.interp(k, [0, 0.3, 0.7, 1], [1.0, 1.5, 1.25, 1.1])
        y = np.sin(DOIS_PI * np.cumsum(fv) / SR) + 0.3 * np.sin(2 * DOIS_PI * np.cumsum(fv) / SR)
        y = dsp.banda_rbj(y, 480.0, 1.5) * 1.5 + y * 0.3
        y *= dsp.adsr(m, 0.9, 1.0, 0.8, 1.0, 3.0) * 0.07
        _no_laco(x, _st(dsp.passa_baixas(y, 1400), -0.5 + i), amostras(2.0 + i * 8.0))
    return _sala_laco(x.astype(np.float32), 5.0, 0.45, brilho=0.25, seed=64)


@efeito(alvo=-21.0, laco=True)
def selva(rng):
    """Selva de Verdânia: brisa nas folhas, insetos, pássaros e sapos."""
    n = amostras(D_AMB)
    t = _t(n)
    brisa = _ruido_estereo_laco(n, rng, 300, 2200, 0.3) * (0.5 + 0.5 * _lfo(n, D_AMB, 8.0))[None, :] * 0.5
    x = brisa + _st(_drone(n, D_AMB, [(65.0, 0.06), (97.5, 0.03)]))
    # cigarras: ruído agudo pulsando, crescendo e sumindo
    cig = _ruido_estereo_laco(n, rng, 4500, 7500, 0.5)
    pul = 0.5 + 0.5 * np.sin(DOIS_PI * _f_laco(55.0, D_AMB) * t)
    x += cig * (pul * (0.2 + 0.8 * _lfo(n, D_AMB, 16.0, 0.6)))[None, :] * 0.12
    insetos = np.sin(DOIS_PI * _f_laco(4100.0, D_AMB) * t) * (0.5 + 0.5 * np.sin(DOIS_PI * _f_laco(31.0, D_AMB) * t))
    x += _st(insetos * 0.012 * _lfo(n, D_AMB, 8.0, 0.2), 0.4)
    # pássaros
    for _ in range(14):
        f0 = rng.uniform(1800.0, 3400.0)
        notas = int(rng.integers(1, 5))
        pan = rng.uniform(-0.8, 0.8)
        ini = rng.uniform(0, D_AMB)
        for j in range(notas):
            d = rng.uniform(0.07, 0.2)
            m = amostras(d)
            k = np.linspace(0, 1, m)
            fv = f0 * (1.0 + rng.uniform(-0.3, 0.4) * k + 0.08 * np.sin(DOIS_PI * 28.0 * k * d))
            c = np.sin(DOIS_PI * np.cumsum(fv) / SR) * _sino_env(m, 1.0) * rng.uniform(0.02, 0.05)
            _no_laco(x, _st(c, pan), amostras(ini + j * (d + 0.04)))
    # sapos ao longe
    for _ in range(10):
        m = amostras(0.18)
        coaxo = dsp.pulso(rng.uniform(180, 260), m, 0.3) * (np.sin(DOIS_PI * 30.0 * _t(m)) > 0) * _sino_env(m, 1.0)
        coaxo = dsp.banda_rbj(coaxo, 700.0, 2.0) * 0.06
        _no_laco(x, _st(coaxo, rng.uniform(-0.6, 0.6)), int(rng.integers(n)))
    return _sala_laco(x.astype(np.float32), 1.8, 0.3, brilho=0.6, seed=65)


@efeito(alvo=-21.0, laco=True)
def cidade(rng):
    """Ferrum: zumbido elétrico, máquinas, marteladas ritmadas e vapor."""
    n = amostras(D_AMB)
    t = _t(n)
    zum = (np.sin(DOIS_PI * 50.0 * t) * 0.14 + np.sin(DOIS_PI * 100.0 * t) * 0.07
           + np.sin(DOIS_PI * 150.0 * t) * 0.03 * _lfo(n, D_AMB, 16.0))
    maq = dsp.serra(_f_laco(36.75, D_AMB), n) * (0.6 + 0.4 * _lfo(n, D_AMB, 4.0))
    maq = np.concatenate([maq] * 3)
    maq = dsp.passa_baixas(maq, 220, 2)[n:2 * n] * 0.35
    x = _st(zum + maq) + _cama(n, rng, 900.0, 1.4, 8.0)
    # marteladas: duas por segundo, a quarta mais grave
    for b in range(32):
        f0 = 620.0 if b % 4 != 3 else 410.0
        s = _metal(f0, 0.5, [1.0, 2.76, 5.4, 8.9], [0.6, 0.3, 0.15, 0.06], [0.08, 0.05, 0.03, 0.02], rng) * 0.09
        _no_laco(x, _st(s, 0.35 if b % 2 else -0.25), amostras(0.25 + b * 0.5 + rng.uniform(-0.01, 0.01)))
    # esteira chacoalhando
    est = np.zeros((2, n), np.float32)
    for i in range(int(D_AMB * 12)):
        m = amostras(0.006)
        c = rng.standard_normal(m) * np.exp(-np.arange(m) / (m * 0.3)) * 0.05
        _no_laco(est, _st(c, 0.6), amostras(i / 12.0))
    x += np.stack([_per(n, lambda m, c=c: est[c], lambda v: dsp.passa_banda(v, 1500, 5000)) for c in range(2)])
    # vapor
    for i in range(3):
        m = amostras(1.2)
        v = dsp.passa_altas(rng.standard_normal(m), 2500) * _sino_env(m, 0.7) * 0.09
        _no_laco(x, _st(v, rng.uniform(-0.6, 0.6)), amostras(1.5 + i * 5.3))
    return _sala_laco(x.astype(np.float32), 1.8, 0.3, seed=66)


@efeito(alvo=-21.0, laco=True)
def vulcao(rng):
    """Ígnea: ronco da terra, lava borbulhando, estalos de crosta e jatos."""
    n = amostras(D_AMB)
    d = _drone(n, D_AMB, [(32.0, 0.32), (48.0, 0.16), (24.0, 0.12)], lfos=(16.0, 16.0 / 3, 8.0))
    x = _st(d) + _cama(n, rng, 180.0, 3.0, 16.0 / 3)
    for _ in range(36):
        b = _bolha(rng.uniform(65.0, 150.0), rng.uniform(0.12, 0.25), 0.9) * rng.uniform(0.08, 0.2)
        _no_laco(x, _st(b, rng.uniform(-0.6, 0.6)), int(rng.integers(n)))
    est = np.zeros((2, n), np.float32)
    for _ in range(60):
        m = amostras(rng.uniform(0.004, 0.03))
        c = rng.standard_normal(m) * np.exp(-np.arange(m) / (m * 0.3)) * rng.uniform(0.15, 0.5)
        _no_laco(est, _st(c, rng.uniform(-0.8, 0.8)), int(rng.integers(n)))
    x += np.stack([_per(n, lambda m, c=c: est[c], lambda v: dsp.passa_banda(v, 600, 5000)) for c in range(2)])
    for i in range(2):
        m = amostras(1.8)
        jato = dsp.passa_banda(rng.standard_normal(m), 400, 3000) * _sino_env(m, 1.5) * 0.12
        _no_laco(x, _st(jato, -0.4 + 0.8 * i), amostras(4.0 + i * 7.5))
    return _sala_laco(x.astype(np.float32), 2.4, 0.3, brilho=0.4, seed=67)


@efeito(alvo=-21.0, laco=True)
def gelo(rng):
    """Glacialis: vento frio assobiando, gelo rangendo e cristais tilintando."""
    x = _vento(rng, D_AMB, 700.0, 2800.0, apito=True)
    n = x.shape[1]
    for _ in range(5):
        m = amostras(1.2)
        k = np.linspace(0, 1, m)
        r = dsp.fm(rng.uniform(90, 160) * (1 + 0.3 * k), 1.41, 2.5, m) * _sino_env(m, 2.0) * 0.06
        r = dsp.banda_rbj(r, 900.0, 1.5) * 1.5
        _no_laco(x, _st(r, rng.uniform(-0.7, 0.7)), int(rng.integers(n)))
    for _ in range(18):
        s = _sino(rng.uniform(2400, 4200), 0.8, 1.41, 1.0, 0.2) * rng.uniform(0.01, 0.03)
        _no_laco(x, _st(s, rng.uniform(-0.8, 0.8)), int(rng.integers(n)))
    return _sala_laco(x.astype(np.float32), 3.0, 0.3, brilho=0.8, seed=68)


@efeito(alvo=-21.0, laco=True)
def deserto(rng):
    """Arenária: vento quente e grave, areia chiando nas rajadas, drone distante."""
    x = _vento(rng, D_AMB, 220.0, 1100.0, apito=False, areia=True)
    n = x.shape[1]
    x += _st(_drone(n, D_AMB, [(55.0, 0.08), (82.5, 0.04)]))
    return _sala_laco(x.astype(np.float32), 2.0, 0.25, brilho=0.5, seed=69)


@efeito(alvo=-21.0, laco=True)
def cristal(rng):
    """Cristalis: drone em quintas, sinos de cristal soltos e cintilação."""
    n = amostras(D_AMB)
    d = _drone(n, D_AMB, [(55.0, 0.22), (82.5, 0.14), (110.0, 0.06), (330.0, 0.02)])
    x = _st(d) + _cama(n, rng, 400.0, 0.8)
    notas = [880.0, 987.77, 1174.66, 1318.51, 1567.98, 1760.0]
    for _ in range(16):
        s = _sino(notas[int(rng.integers(len(notas)))], 2.6, 2.76, 0.9, 0.7) * rng.uniform(0.03, 0.07)
        _no_laco(x, _st(s, rng.uniform(-0.8, 0.8)), int(rng.integers(n)))
    fa = _ruido_estereo_laco(n, rng, 7000, 14000, 0.2) * _lfo(n, D_AMB, 8.0, 0.5)[None, :] * 0.03
    x += fa
    return _sala_laco(x.astype(np.float32), 4.5, 0.45, brilho=0.8, seed=70)


# =============================================================================
#  REFERÊNCIA: a síntese antiga do sfx.gd (22050 Hz, mono), portada só para
#  medir o loudness e manter o equilíbrio de volumes que o jogo já tinha.
# =============================================================================
TX = 22050
_REF_CACHE: dict = {}


def _o_wav(a):
    a = np.clip(np.asarray(a, dtype=np.float64), -1.0, 1.0) * (32000.0 / 32768.0)
    y = signal.resample_poly(a, 320, 147)
    return np.stack([y, y]).astype(np.float32)


@njit(cache=True)
def _o_explosao_nb(n, dur, volume, f_boom, ruido):
    a = np.empty(n)
    lp = 0.0
    lp2 = 0.0
    fase = 0.0
    for i in range(n):
        t = i / 22050.0
        k = i / n
        corte = 0.6 + (0.04 - 0.6) * math.sqrt(k)
        lp += (ruido[i] - lp) * corte
        lp2 += (lp - lp2) * corte
        fase = (fase + (f_boom * 1.8 + (f_boom * 0.5 - f_boom * 1.8) * k) / 22050.0) % 1.0
        boom = math.sin(fase * 2 * math.pi) * math.exp(-t * 4.0 / dur)
        env = min(1.0, i / 30.0) * (1.0 - k) ** 1.5
        a[i] = (lp2 * 2.2 + boom * 0.8) * env * volume
    return a


def _o_varredura(f0, f1, dur, quad, ruido, r):
    n = int(dur * TX)
    k = np.arange(n) / n
    f = f0 + (f1 - f0) * np.sqrt(k)
    fase = np.cumsum(f / TX) % 1.0
    s = (1 - quad) * np.sin(fase * DOIS_PI) + quad * np.where(fase < 0.5, 1.0, -1.0)
    s = s + r.uniform(-1, 1, n) * ruido * (1 - k)
    env = np.minimum(1.0, np.arange(n) / 50.0) * (1 - k) ** 2
    return s * env * 0.45


def _o_explosao(dur, vol, fb, r):
    n = int(dur * TX)
    return _o_explosao_nb(n, dur, vol, fb, r.uniform(-1, 1, n))


def _o_arpejo(freqs, nota):
    nn = int(nota * TX)
    cauda = int(0.12 * TX)
    n = nn * len(freqs) + cauda
    a = np.zeros(n)
    for j, f in enumerate(freqs):
        ini = j * nn
        m = min(nn + cauda, n - ini)
        t = np.arange(m) / TX
        env = np.minimum(1.0, np.arange(m) / 40.0) * np.exp(-t * 14.0)
        a[ini:ini + m] += (np.sin(DOIS_PI * f * t) * 0.7 + np.sin(DOIS_PI * f * 2 * t) * 0.2) * env * 0.4
    return a


def _o_dano(r):
    n = int(0.32 * TX)
    k = np.arange(n) / n
    fase = np.cumsum((220.0 + (70.0 - 220.0) * k) / TX) % 1.0
    s = np.where(fase < 0.5, 1.0, -1.0) * 0.5 + r.uniform(-1, 1, n) * 0.5 * (1 - k)
    return s * (1 - k) ** 2 * 0.6


def _o_alerta():
    dur = 1.6
    n = int(dur * TX)
    t = np.arange(n) / TX
    f = np.where((t / 0.2).astype(int) % 2 == 0, 740.0, 520.0)
    fase = np.cumsum(f / TX) % 1.0
    s = np.sin(fase * DOIS_PI) * 0.6 + np.where(fase < 0.5, 1.0, -1.0) * 0.25
    env = np.minimum(1.0, t * 30.0) * np.minimum(1.0, (dur - t) * 6.0)
    return s * env * 0.4


def _o_warp(r):
    dur = 1.8
    n = int(dur * TX)
    k = np.arange(n) / n
    fase = np.cumsum((60.0 + 840.0 * k * k) / TX) % 1.0
    coef = 0.05 + 0.45 * k
    lp = _passa_baixa_1p(r.uniform(-1, 1, n), coef)
    env = np.minimum(1.0, k * 8.0) * (1 - k) ** 0.7
    return (np.sin(fase * DOIS_PI) * 0.5 + lp * 0.8) * env * 0.5


def _o_sopro(dur, r):
    n = int(dur * TX)
    k = np.arange(n) / n
    corte = 0.05 + 0.25 * np.sin(k * math.pi)
    x = r.uniform(-1, 1, n)
    lp = _passa_baixa_1p(x, corte)
    lp2 = _passa_baixa_1p(lp, corte)
    return (lp - lp2) * 2.5 * np.sin(k * math.pi)


def _o_ruido_laco(n, corte, r):
    m = int(0.5 * TX)
    x = r.uniform(-1, 1, n + m)
    c = np.full(n + m, corte)
    b = _passa_baixa_1p(_passa_baixa_1p(x, c), c)
    a = b[:n].copy()
    k = np.arange(m) / m
    a[:m] = b[:m] * k + b[n:n + m] * (1 - k)
    return a


def _o_ambiente(nome, r):
    dur = 8.0
    n = int(dur * TX)
    t = np.arange(n) / TX
    lfo = 0.5 + 0.5 * np.sin(DOIS_PI * t / dur)
    if nome in ("espaco", "nebulosa"):
        br = 1.5 if nome == "nebulosa" else 1.0
        a = _o_ruido_laco(n, 0.02, r)
        lfo2 = 0.5 + 0.5 * np.sin(DOIS_PI * t * 2 / dur + 1)
        s = (np.sin(DOIS_PI * 55 * t) * 0.3 + np.sin(DOIS_PI * 82.5 * t) * 0.18 * lfo
             + np.sin(DOIS_PI * 110.125 * t) * 0.1 * lfo2 + np.sin(DOIS_PI * 164.875 * t) * 0.05 * (1 - lfo) * br
             + np.sin(DOIS_PI * 220.25 * t) * 0.035 * lfo * br)
        return s * 0.55 + a * 1.2
    if nome == "cristal":
        a = _o_ruido_laco(n, 0.01, r)
        s = np.sin(DOIS_PI * 55 * t) * 0.22 + np.sin(DOIS_PI * 82.5 * t) * 0.14 * lfo
        return s * 0.55 + a * 0.8
    if nome == "oceano":
        a = _o_ruido_laco(n, 0.012, r)
        s = np.sin(DOIS_PI * 41.25 * t) * 0.35 + np.sin(DOIS_PI * 61.875 * t) * 0.15 * lfo
        return s * 0.6 + a * 3.0
    if nome == "selva":
        a = _o_ruido_laco(n, 0.03, r)
        s = np.sin(DOIS_PI * 65 * t) * 0.12 + np.sin(DOIS_PI * 97.5 * t) * 0.05 * lfo
        return s + a * 1.6
    if nome == "cidade":
        a = _o_ruido_laco(n, 0.018, r)
        z = np.sin(DOIS_PI * 50 * t) * 0.16 + np.sin(DOIS_PI * 100 * t) * 0.07 + np.sin(DOIS_PI * 150 * t) * 0.03 * lfo
        mq = np.sin(DOIS_PI * 36.75 * t) * 0.2 * (0.6 + 0.4 * np.sin(DOIS_PI * t * 4 / dur))
        return z + mq + a * 2.2
    if nome == "vulcao":
        a = _o_ruido_laco(n, 0.008, r)
        lfo2 = 0.5 + 0.5 * np.sin(DOIS_PI * t * 3 / dur + 0.7)
        s = (np.sin(DOIS_PI * 32 * t) * 0.32 * (0.6 + 0.4 * lfo) + np.sin(DOIS_PI * 48 * t) * 0.16 * lfo2
             + np.sin(DOIS_PI * 24 * t + np.sin(DOIS_PI * 0.5 * t) * 2) * 0.12)
        return s * 0.6 + a * 3.4
    if nome in ("gelo", "deserto"):
        quente = nome == "deserto"
        a = _o_ruido_laco(n, 0.035 if quente else 0.05, r)
        raj = 0.6 + 0.4 * np.sin(DOIS_PI * t / 4 + np.sin(DOIS_PI * t / 2))
        s = a * (3.2 if quente else 4.0) * raj
        if quente:
            ar = _o_ruido_laco(n, 0.35, r)
            s += ar * 0.9 * np.maximum(0, raj - 0.75) * 4 + np.sin(DOIS_PI * 55 * t) * 0.08
        else:
            f = 760 + 120 * np.sin(DOIS_PI * t / 8)
            s += np.sin(DOIS_PI * f * t + np.sin(DOIS_PI * t * 0.25) * 3) * 0.03 * raj * raj
        return s
    if nome == "solar":
        a = _o_ruido_laco(n, 0.02, r)
        s = np.sin(DOIS_PI * 36 * t) * 0.3 * (0.7 + 0.3 * lfo) + np.sin(DOIS_PI * 54 * t + np.sin(DOIS_PI * 0.25 * t) * 1.5) * 0.14
        return s * 0.6 + a * 2.2 * (0.6 + 0.4 * lfo)
    return None


def _o_som(nome, r):
    tabela = {
        "laser": lambda: _o_varredura(1900.0, 420.0, 0.14, 0.5, 0.12, r),
        "plasma": lambda: _o_varredura(1100.0, 180.0, 0.2, 0.7, 0.2, r),
        "laser_inimigo": lambda: _o_varredura(760.0, 220.0, 0.18, 0.35, 0.05, r),
        "explosao": lambda: _o_explosao(0.7, 0.9, 60.0, r),
        "explosao_grande": lambda: _o_explosao(1.9, 1.0, 42.0, r),
        "bomba": lambda: _o_explosao(2.6, 1.0, 32.0, r),
        "impacto": lambda: _o_explosao(0.1, 0.55, 140.0, r),
        "dano": lambda: _o_dano(r),
        "item": lambda: _o_arpejo([660.0, 880.0, 1320.0, 1760.0], 0.06),
        "anel": lambda: _o_arpejo([990.0, 1480.0], 0.07),
        "menu": lambda: _o_arpejo([880.0], 0.04),
        "confirmar": lambda: _o_arpejo([660.0, 990.0], 0.06),
        "checkpoint": lambda: _o_arpejo([523.0, 659.0, 784.0, 1046.0], 0.1),
        "vitoria": lambda: _o_arpejo([523.0, 659.0, 784.0, 1046.0, 784.0, 1046.0, 1318.0], 0.13),
        "tink": lambda: _o_arpejo([2600.0], 0.035),
        "alerta": _o_alerta,
        "warp": lambda: _o_warp(r),
        "giro": lambda: _o_sopro(0.42, r),
        "braam": lambda: _o_explosao(3.2, 1.0, 34.0, r),
        "impacto_metal": lambda: _o_explosao(0.35, 0.75, 95.0, r),
        "sopro": lambda: _o_sopro(0.7, r),
        "brilho": lambda: _o_arpejo([1320.0, 1760.0, 2637.0, 3520.0], 0.05),
    }
    if nome in tabela:
        return tabela[nome](), False
    a = _o_ambiente(nome, r)
    return (a, True) if a is not None else (None, False)


def referencia(nome: str) -> float:
    """Loudness do som antigo (momentâneo máximo). Os ambientes antigos variavam
    11 dB entre si; os novos usam um alvo único (-21 LUFS integrado), mais baixo,
    porque agora há música por cima."""
    if nome in _REF_CACHE:
        return _REF_CACHE[nome]
    r = np.random.default_rng(1234)
    a, laco = _o_som(nome, r)
    if a is None:
        raise KeyError(f"sem referência para {nome}")
    x = _o_wav(a)
    v = _medir(x, laco)
    _REF_CACHE[nome] = v
    return v

"""
GALÁXIA X — núcleo de processamento de sinal do gerador de som.

Tudo aqui é síntese e efeito feitos do zero, em numpy/scipy (e numba nos
laços amostra a amostra): osciladores com anti-aliasing (PolyBLEP), supersaw,
FM, tabelas de onda aditivas, envelopes, filtros ressonantes, reverberação por
convolução com resposta ao impulso gerada, eco, chorus, saturação, compressor,
limitador e medição de loudness (ITU-R BS.1770).

Convenções: taxa de 48 kHz; sinais estéreo são arrays (2, n) em float32.
"""
from __future__ import annotations

import math

import numpy as np
from numba import njit
from scipy import signal

SR = 48000
DOIS_PI = 2.0 * math.pi


# =============================================================================
#  Utilidades
# =============================================================================
def amostras(seg: float) -> int:
    return int(round(seg * SR))


def db(x: float) -> float:
    """Decibéis -> ganho linear."""
    return 10.0 ** (x / 20.0)


def para_db(x: float) -> float:
    return 20.0 * math.log10(max(x, 1e-12))


def midi_hz(m: float) -> float:
    return 440.0 * 2.0 ** ((m - 69.0) / 12.0)


def estereo(mono: np.ndarray, pan: float = 0.0) -> np.ndarray:
    """Mono -> estéreo com panorama de potência constante (pan -1..1)."""
    a = (pan + 1.0) * 0.25 * math.pi
    return np.stack([mono * math.cos(a), mono * math.sin(a)]).astype(np.float32) * math.sqrt(2.0)


def largura(st: np.ndarray, w: float) -> np.ndarray:
    """Ajusta a largura estéreo por meio/lado (w=0 mono, 1 igual, >1 mais largo)."""
    m = (st[0] + st[1]) * 0.5
    s = (st[0] - st[1]) * 0.5 * w
    return np.stack([m + s, m - s]).astype(np.float32)


def somar_em(dest: np.ndarray, src: np.ndarray, ini: int) -> None:
    """Soma src em dest a partir da amostra ini (corta o que passar do fim)."""
    if ini >= dest.shape[-1]:
        return
    if ini < 0:
        src = src[..., -ini:]
        ini = 0
    n = min(src.shape[-1], dest.shape[-1] - ini)
    if n > 0:
        dest[..., ini:ini + n] += src[..., :n]


def rampa(n: int, ini: float, fim: float, curva: float = 1.0) -> np.ndarray:
    k = np.linspace(0.0, 1.0, n, dtype=np.float64)
    if curva != 1.0:
        k = k ** curva
    return ini + (fim - ini) * k


def ruido(n: int, rng: np.random.Generator) -> np.ndarray:
    return rng.uniform(-1.0, 1.0, n)


def ruido_rosa(n: int, rng: np.random.Generator) -> np.ndarray:
    """Ruído rosa (-3 dB/oitava) pelo filtro de Kellet."""
    b = np.array([0.049922035, -0.095993537, 0.050612699, -0.004408786])
    a = np.array([1.0, -2.494956002, 2.017265875, -0.522189400])
    w = rng.standard_normal(n + 2000)
    p = signal.lfilter(b, a, w)[2000:]
    return p / (np.std(p) + 1e-12) * 0.3


# =============================================================================
#  Osciladores
# =============================================================================
def fase(freq, n: int, fase0: float = 0.0) -> np.ndarray:
    """Fase em ciclos [0,1) para frequência fixa ou por amostra."""
    if np.isscalar(freq):
        ph = fase0 + float(freq) / SR * np.arange(n, dtype=np.float64)
    else:
        f = np.asarray(freq, dtype=np.float64)
        ph = fase0 + np.concatenate(([0.0], np.cumsum(f[:-1]))) / SR
    return ph - np.floor(ph)


def _blep(ph: np.ndarray, dt) -> np.ndarray:
    """Correção PolyBLEP (resíduo de degrau limitado em banda) — versão numpy."""
    r = np.zeros_like(ph)
    dt = np.broadcast_to(np.asarray(dt, dtype=np.float64), ph.shape)
    m = ph < dt
    x = ph[m] / dt[m]
    r[m] = x + x - x * x - 1.0
    m = ph > 1.0 - dt
    x = (ph[m] - 1.0) / dt[m]
    r[m] = x * x + x + x + 1.0
    return r


@njit(cache=True, fastmath=True)
def _serra_nb(freq, razao, fase0):
    n = freq.shape[0]
    y = np.empty(n)
    ph = fase0
    for i in range(n):
        dt = freq[i] * razao / 48000.0
        v = 2.0 * ph - 1.0
        if ph < dt:
            x = ph / dt
            v -= x + x - x * x - 1.0
        elif ph > 1.0 - dt:
            x = (ph - 1.0) / dt
            v -= x * x + x + x + 1.0
        y[i] = v
        ph += dt
        if ph >= 1.0:
            ph -= 1.0
    return y


@njit(cache=True, fastmath=True)
def _pulso_nb(freq, razao, larg, fase0):
    n = freq.shape[0]
    y = np.empty(n)
    ph = fase0
    for i in range(n):
        dt = freq[i] * razao / 48000.0
        v = 2.0 * ph - 1.0
        if ph < dt:
            x = ph / dt
            v -= x + x - x * x - 1.0
        elif ph > 1.0 - dt:
            x = (ph - 1.0) / dt
            v -= x * x + x + x + 1.0
        p2 = ph + larg[i]
        if p2 >= 1.0:
            p2 -= 1.0
        w = 2.0 * p2 - 1.0
        if p2 < dt:
            x = p2 / dt
            w -= x + x - x * x - 1.0
        elif p2 > 1.0 - dt:
            x = (p2 - 1.0) / dt
            w -= x * x + x + x + 1.0
        y[i] = (v - w) * 0.5
        ph += dt
        if ph >= 1.0:
            ph -= 1.0
    return y


@njit(cache=True, fastmath=True)
def _supersaw_nb(freq, razoes, ganhos, gl, gr, fases):
    n = freq.shape[0]
    L = np.zeros(n)
    R = np.zeros(n)
    for v in range(razoes.shape[0]):
        ph = fases[v]
        r = razoes[v]
        a = ganhos[v] * gl[v]
        b = ganhos[v] * gr[v]
        for i in range(n):
            dt = freq[i] * r / 48000.0
            s = 2.0 * ph - 1.0
            if ph < dt:
                x = ph / dt
                s -= x + x - x * x - 1.0
            elif ph > 1.0 - dt:
                x = (ph - 1.0) / dt
                s -= x * x + x + x + 1.0
            L[i] += s * a
            R[i] += s * b
            ph += dt
            if ph >= 1.0:
                ph -= 1.0
    return L, R


@njit(cache=True, fastmath=True)
def _aditivo_nb(fs, amps, taus, fases, n):
    """Soma de senos com decaimento próprio, por rotação de fasor (rápido)."""
    y = np.zeros(n)
    for k in range(fs.shape[0]):
        w = 2.0 * math.pi * fs[k] / 48000.0
        dec = math.exp(-1.0 / (taus[k] * 48000.0)) if taus[k] > 0 else 1.0
        cr = math.cos(w) * dec
        ci = math.sin(w) * dec
        zr = math.cos(fases[k]) * amps[k]
        zi = math.sin(fases[k]) * amps[k]
        for i in range(n):
            y[i] += zi
            t = zr * cr - zi * ci
            zi = zr * ci + zi * cr
            zr = t
    return y


def _arr(freq, n):
    if np.isscalar(freq):
        return np.full(n, float(freq))
    return np.ascontiguousarray(freq, dtype=np.float64)


def serra(freq, n: int, fase0: float = 0.0) -> np.ndarray:
    """Dente-de-serra com PolyBLEP."""
    return _serra_nb(_arr(freq, n), 1.0, float(fase0) % 1.0)


def pulso(freq, n: int, larg: float = 0.5, fase0: float = 0.0) -> np.ndarray:
    """Onda de pulso (largura variável) com PolyBLEP nas duas bordas."""
    return _pulso_nb(_arr(freq, n), 1.0, _arr(larg, n), float(fase0) % 1.0)


def triangulo(freq, n: int, fase0: float = 0.0) -> np.ndarray:
    ph = fase(freq, n, fase0)
    return 4.0 * np.abs(ph - 0.5) - 1.0


def seno(freq, n: int, fase0: float = 0.0) -> np.ndarray:
    return np.sin(DOIS_PI * fase(freq, n, fase0))


DETUNE_SUPERSAW = np.array([-0.11002313, -0.06288439, -0.01952356, 0.0, 0.01991221, 0.06216538, 0.10745242])


def supersaw(freq, n: int, rng: np.random.Generator, desafino: float = 0.2, vozes: int = 7,
             mistura: float = 0.75, abertura: float = 1.0) -> np.ndarray:
    """Supersaw estéreo: serras desafinadas, fases aleatórias, vozes espalhadas
    no panorama. desafino 0..1 (1 ≈ ±10%); mistura = peso das vozes laterais."""
    offs = DETUNE_SUPERSAW if vozes == 7 else np.linspace(-0.11, 0.11, vozes)
    meio = vozes // 2
    razoes = 1.0 + offs * desafino * 0.9
    ganhos = np.array([(1.0 - mistura) * 1.6 if i == meio else mistura for i in range(vozes)])
    pans = np.array([0.0 if i == meio else ((i - meio) / meio) * abertura for i in range(vozes)])
    a = (pans + 1.0) * 0.25 * math.pi
    L, R = _supersaw_nb(_arr(freq, n), razoes, ganhos, np.cos(a), np.sin(a), rng.random(vozes))
    return np.stack([L, R]) / math.sqrt(vozes)


def fm(fc, fm_razao: float, indice, n: int, fase0: float = 0.0, realim: float = 0.0) -> np.ndarray:
    """FM de 2 operadores: portadora fc, moduladora fc*razão, índice (fixo ou envelope)."""
    if np.isscalar(fc):
        t = np.arange(n, dtype=np.float64) / SR
        pm = DOIS_PI * fc * fm_razao * t
        pc = DOIS_PI * fc * t + fase0 * DOIS_PI
    else:
        pc = DOIS_PI * fase(fc, n, fase0)
        pm = DOIS_PI * fase(np.asarray(fc) * fm_razao, n)
    mod = np.sin(pm + realim * np.sin(pm))
    return np.sin(pc + np.asarray(indice) * mod)


def aditivo(f0: float, amps, n: int, rng: np.random.Generator | None = None, inarm: float = 0.0,
            decaimentos=None) -> np.ndarray:
    """Síntese aditiva limitada em banda (cada parcial é um seno). amps[k] é a
    amplitude do harmônico k+1; inarm estica os parciais (como corda de piano);
    decaimentos[k] (s) dá um envelope exponencial próprio a cada parcial."""
    fs, aa, tt = [], [], []
    for k, a in enumerate(amps):
        if a == 0.0:
            continue
        h = k + 1
        f = f0 * h * math.sqrt(1.0 + inarm * h * h)
        if f >= SR * 0.45:
            break
        fs.append(f)
        aa.append(a)
        tt.append(decaimentos[k] if decaimentos is not None else 0.0)
    if not fs:
        return np.zeros(n)
    fases = rng.uniform(0, DOIS_PI, len(fs)) if rng is not None else np.zeros(len(fs))
    return _aditivo_nb(np.array(fs), np.array(aa), np.array(tt), fases, n)


def tabela_onda(f0: float, espectro_a, espectro_b, n: int, morph: np.ndarray,
                rng: np.random.Generator | None = None) -> np.ndarray:
    """Tabela de onda aditiva com morph entre dois espectros (sem aliasing)."""
    t = np.arange(n, dtype=np.float64) / SR
    out = np.zeros(n)
    for k in range(max(len(espectro_a), len(espectro_b))):
        a = espectro_a[k] if k < len(espectro_a) else 0.0
        b = espectro_b[k] if k < len(espectro_b) else 0.0
        if a == 0.0 and b == 0.0:
            continue
        f = f0 * (k + 1)
        if f >= SR * 0.45:
            break
        ph0 = rng.random() if rng is not None else 0.0
        out += (a + (b - a) * morph) * np.sin(DOIS_PI * (f * t + ph0))
    return out


# =============================================================================
#  Envelopes
# =============================================================================
def adsr(n: int, a: float, d: float, s: float, r: float, dur: float, curva: float = 3.0) -> np.ndarray:
    """ADSR com segmentos exponenciais. dur = tempo (s) até soltar a nota;
    o array tem n amostras (o release continua depois de dur)."""
    t = np.arange(n, dtype=np.float64) / SR
    env = np.empty(n)
    a = max(a, 1e-4)
    d = max(d, 1e-4)
    r = max(r, 1e-4)
    # ataque (levemente convexo)
    m = t < a
    env[m] = 1.0 - (1.0 - t[m] / a) ** 2.0
    # decaimento até o sustain
    m2 = ~m
    td = t[m2] - a
    env[m2] = s + (1.0 - s) * np.exp(-td * curva / d)
    # nível no momento em que solta
    if dur < a:
        nivel = 1.0 - (1.0 - dur / a) ** 2.0
    else:
        nivel = s + (1.0 - s) * math.exp(-(dur - a) * curva / d)
    m3 = t >= dur
    tr = t[m3] - dur
    env[m3] = nivel * np.exp(-tr * 6.9 / r)
    return env


def env_exp(n: int, tau: float, ataque: float = 0.002) -> np.ndarray:
    t = np.arange(n, dtype=np.float64) / SR
    e = np.exp(-t / max(tau, 1e-5))
    if ataque > 0:
        e *= np.minimum(1.0, t / ataque)
    return e


def desvanecer(x: np.ndarray, ent: float = 0.0, sai: float = 0.0) -> np.ndarray:
    """Rampas cosseno de entrada e saída (s)."""
    n = x.shape[-1]
    if ent > 0:
        k = min(n, amostras(ent))
        x[..., :k] *= 0.5 - 0.5 * np.cos(np.linspace(0, math.pi, k))
    if sai > 0:
        k = min(n, amostras(sai))
        x[..., n - k:] *= 0.5 + 0.5 * np.cos(np.linspace(0, math.pi, k))
    return x


# =============================================================================
#  Filtros
# =============================================================================
@njit(cache=True, fastmath=True)
def _svf(x, corte, q, modo, estagios):
    n = x.shape[0]
    y = np.empty(n)
    ic1 = np.zeros(estagios)
    ic2 = np.zeros(estagios)
    k = 1.0 / q
    a1 = 0.0
    a2 = 0.0
    a3 = 0.0
    for i in range(n):
        if (i & 3) == 0:
            fc = corte[i]
            if fc > 0.49 * 48000.0 * 0.95:
                fc = 0.49 * 48000.0 * 0.95
            if fc < 10.0:
                fc = 10.0
            g = math.tan(math.pi * fc / 48000.0)
            a1 = 1.0 / (1.0 + g * (g + k))
            a2 = g * a1
            a3 = g * a2
        v = x[i]
        for s in range(estagios):
            v3 = v - ic2[s]
            v1 = a1 * ic1[s] + a2 * v3
            v2 = ic2[s] + a2 * ic1[s] + a3 * v3
            ic1[s] = 2.0 * v1 - ic1[s]
            ic2[s] = 2.0 * v2 - ic2[s]
            if modo == 0:
                v = v2
            elif modo == 1:
                v = v1 * k
            else:
                v = v - k * v1 - v2
        y[i] = v
    return y


def svf(x: np.ndarray, corte, q: float = 0.707, modo: str = "lp", estagios: int = 1) -> np.ndarray:
    """Filtro de estado variável (TPT) com corte variável no tempo.
    modo: lp, bp (ganho unitário no pico), hp. estagios=2 dá 24 dB/oitava."""
    x = np.ascontiguousarray(x, dtype=np.float64)
    c = np.broadcast_to(np.asarray(corte, dtype=np.float64), x.shape).copy()
    return _svf(x, c, float(q), {"lp": 0, "bp": 1, "hp": 2}[modo], int(estagios))


def _sos(x: np.ndarray, sos: np.ndarray) -> np.ndarray:
    return signal.sosfilt(sos, x, axis=-1)


def passa_altas(x: np.ndarray, f: float, ordem: int = 2) -> np.ndarray:
    return _sos(x, signal.butter(ordem, f, "highpass", fs=SR, output="sos"))


def passa_baixas(x: np.ndarray, f: float, ordem: int = 2) -> np.ndarray:
    return _sos(x, signal.butter(ordem, min(f, SR * 0.49), "lowpass", fs=SR, output="sos"))


def passa_banda(x: np.ndarray, f1: float, f2: float, ordem: int = 2) -> np.ndarray:
    return _sos(x, signal.butter(ordem, [f1, min(f2, SR * 0.49)], "bandpass", fs=SR, output="sos"))


def _biquad_rbj(tipo: str, f: float, ganho_db: float = 0.0, q: float = 0.707):
    A = 10.0 ** (ganho_db / 40.0)
    w = DOIS_PI * f / SR
    cw, sw = math.cos(w), math.sin(w)
    al = sw / (2.0 * q)
    if tipo == "pico":
        b = [1 + al * A, -2 * cw, 1 - al * A]
        a = [1 + al / A, -2 * cw, 1 - al / A]
    elif tipo == "graves":
        sa = 2 * math.sqrt(A) * al
        b = [A * ((A + 1) - (A - 1) * cw + sa), 2 * A * ((A - 1) - (A + 1) * cw), A * ((A + 1) - (A - 1) * cw - sa)]
        a = [(A + 1) + (A - 1) * cw + sa, -2 * ((A - 1) + (A + 1) * cw), (A + 1) + (A - 1) * cw - sa]
    elif tipo == "agudos":
        sa = 2 * math.sqrt(A) * al
        b = [A * ((A + 1) + (A - 1) * cw + sa), -2 * A * ((A - 1) + (A + 1) * cw), A * ((A + 1) + (A - 1) * cw - sa)]
        a = [(A + 1) - (A - 1) * cw + sa, 2 * ((A - 1) - (A + 1) * cw), (A + 1) - (A - 1) * cw - sa]
    elif tipo == "banda":
        b = [al, 0.0, -al]
        a = [1 + al, -2 * cw, 1 - al]
    else:
        raise ValueError(tipo)
    b = np.array(b) / a[0]
    a = np.array(a) / a[0]
    return np.concatenate([b, a])[None, :]


def eq_pico(x, f, ganho_db, q=1.0):
    return _sos(x, _biquad_rbj("pico", f, ganho_db, q))


def eq_graves(x, f, ganho_db, q=0.707):
    return _sos(x, _biquad_rbj("graves", f, ganho_db, q))


def eq_agudos(x, f, ganho_db, q=0.707):
    return _sos(x, _biquad_rbj("agudos", f, ganho_db, q))


def banda_rbj(x, f, q):
    """Passa-banda RBJ com pico de ganho 0 dB (bom para formantes)."""
    return _sos(x, _biquad_rbj("banda", f, 0.0, q))


# =============================================================================
#  Cordas dedilhadas (Karplus-Strong estendido)
# =============================================================================
@njit(cache=True)
def _ks(exc, n, periodo, decai, brilho):
    L = int(periodo - 0.1)
    frac = periodo - L
    c = (1.0 - frac) / (1.0 + frac)
    buf = np.zeros(L)
    for i in range(min(exc.shape[0], L)):
        buf[i] = exc[i]
    y = np.zeros(n)
    idx = 0
    prev = 0.0
    apx1 = 0.0
    apy1 = 0.0
    for i in range(n):
        v = buf[idx]
        y[i] = v
        # filtro de perda de um zero (brilho 0.5 = média clássica) e decaimento
        lp = (brilho * v + (1.0 - brilho) * prev) * decai
        prev = v
        # all-pass: atraso fracionário para a afinação exata
        ap = c * lp + apx1 - c * apy1
        apx1 = lp
        apy1 = ap
        buf[idx] = ap
        idx += 1
        if idx >= L:
            idx = 0
    return y


def karplus(f0: float, n: int, rng: np.random.Generator, decai: float = 0.996, brilho: float = 0.5,
            dureza: float = 0.5) -> np.ndarray:
    periodo = SR / f0 - (1.0 - brilho)
    m = max(2, int(periodo))
    exc = rng.uniform(-1, 1, m)
    # palhetada mais macia = excitação filtrada
    exc = signal.lfilter([dureza], [1.0, -(1.0 - dureza)], exc)
    exc -= exc.mean()
    return _ks(exc, n, periodo, decai, brilho)


# =============================================================================
#  Efeitos
# =============================================================================
def ir_reverb(rt60: float = 2.5, pre: float = 0.02, brilho: float = 0.6, seed: int = 7,
              densidade_inicial: int = 14, tam: float | None = None) -> np.ndarray:
    """Resposta ao impulso estéreo gerada: reflexões iniciais esparsas + cauda
    de ruído decorrelacionado com decaimento exponencial por banda (agudos
    morrem antes dos graves)."""
    rng = np.random.default_rng(seed)
    dur = tam if tam is not None else min(rt60 * 1.25 + pre + 0.1, 9.0)
    n = amostras(dur)
    t = np.arange(n) / SR
    ir = np.zeros((2, n))
    bandas = [(20, 250, 1.25), (250, 1000, 1.1), (1000, 3000, 0.95), (3000, 7000, 0.55 + 0.35 * brilho),
              (7000, 20000, 0.3 + 0.35 * brilho)]
    for ch in range(2):
        w = rng.standard_normal(n)
        cauda = np.zeros(n)
        for f1, f2, fator in bandas:
            sos = signal.butter(2, [f1, min(f2, SR * 0.45)], "bandpass", fs=SR, output="sos")
            b = signal.sosfilt(sos, w)
            rt = rt60 * fator
            cauda += b * np.exp(-6.9078 * t / rt)
        # a cauda cresce suavemente (difusão)
        ataque = np.clip((t - pre) / 0.06, 0.0, 1.0) ** 1.5
        cauda *= ataque
        ir[ch] = cauda * 0.6
        # reflexões iniciais
        for k in range(densidade_inicial):
            tk = pre * 0.3 + rng.uniform(0.004, 0.07)
            i = amostras(tk)
            if i < n:
                ir[ch, i] += rng.uniform(0.15, 0.55) * (1.0 if rng.random() > 0.3 else -1.0) * math.exp(-tk * 12.0)
    # normaliza a energia
    e = math.sqrt(np.sum(ir ** 2) / 2.0)
    ir /= e
    desvanecer(ir, 0.0, min(0.3, dur * 0.2))
    return ir.astype(np.float32)


def convolver(x: np.ndarray, ir: np.ndarray) -> np.ndarray:
    """Reverb por convolução: x estéreo (2,n) com IR estéreo (2,m). A saída tem o
    mesmo tamanho de x (deixe espaço para a cauda)."""
    n = x.shape[-1]
    out = np.zeros((2, n), dtype=np.float32)
    mono = (x[0] + x[1]) * 0.5
    lado = (x[0] - x[1]) * 0.5
    # cada canal de entrada alimenta os dois canais da IR (cruzado reduzido)
    for ch in range(2):
        y = signal.oaconvolve(mono, ir[ch], mode="full")[:n]
        y2 = signal.oaconvolve(lado, ir[ch], mode="full")[:n] * (1.0 if ch == 0 else -1.0)
        out[ch] = (y + y2 * 0.7).astype(np.float32)
    return out


@njit(cache=True)
def _eco(xl, xr, atraso_l, atraso_r, fb, lp, cruzado):
    n = xl.shape[0]
    yl = np.zeros(n)
    yr = np.zeros(n)
    tam = max(atraso_l, atraso_r) + 2
    bl = np.zeros(tam)
    br = np.zeros(tam)
    w = 0
    zl = 0.0
    zr = 0.0
    for i in range(n):
        dl = bl[(w - atraso_l + tam) % tam]
        dr = br[(w - atraso_r + tam) % tam]
        zl += (dl - zl) * lp
        zr += (dr - zr) * lp
        yl[i] = zl
        yr[i] = zr
        if cruzado:
            bl[w] = xl[i] + zr * fb
            br[w] = xr[i] + zl * fb
        else:
            bl[w] = xl[i] + zl * fb
            br[w] = xr[i] + zr * fb
        w = (w + 1) % tam
    return yl, yr


def eco(x: np.ndarray, tempo_l: float, tempo_r: float, fb: float = 0.35, corte: float = 4500.0,
        pingpong: bool = True) -> np.ndarray:
    """Eco estéreo com realimentação filtrada (pingue-pongue opcional). Só o sinal molhado."""
    lp = 1.0 - math.exp(-DOIS_PI * corte / SR)
    xl = np.ascontiguousarray(x[0], dtype=np.float64)
    xr = np.ascontiguousarray(x[1], dtype=np.float64)
    if pingpong:
        # entrada mono no lado esquerdo: o eco pula de um lado para o outro
        xl = (xl + xr) * 0.5
        xr = np.zeros_like(xl)
    yl, yr = _eco(xl, xr, amostras(tempo_l), amostras(tempo_r), fb, lp, pingpong)
    return np.stack([yl, yr]).astype(np.float32)


@njit(cache=True)
def _linha_mod(x, atraso):
    n = x.shape[0]
    y = np.zeros(n)
    tam = 8192
    buf = np.zeros(tam)
    for i in range(n):
        buf[i % tam] = x[i]
        d = atraso[i]
        p = i - d
        i0 = int(math.floor(p))
        fr = p - i0
        if i0 - 1 < 0 or i - i0 >= tam - 2:
            y[i] = 0.0
        else:
            a = buf[i0 % tam]
            b = buf[(i0 + 1) % tam]
            y[i] = a + (b - a) * fr
    return y


def chorus(x: np.ndarray, taxa: float = 0.35, prof_ms: float = 4.0, base_ms: float = 14.0,
           mistura: float = 0.5, periodo: float | None = None) -> np.ndarray:
    """Chorus estéreo (3 linhas moduladas por canal). Se periodo (s) for dado, a
    taxa é ajustada para fechar ciclos inteiros nele (loops sem emenda)."""
    n = x.shape[-1]
    if periodo:
        ciclos = max(1, round(taxa * periodo))
        taxa = ciclos / periodo
    t = np.arange(n) / SR
    out = np.zeros_like(x, dtype=np.float32)
    for ch in range(2):
        acc = np.zeros(n)
        for v in range(3):
            fase0 = (v / 3.0 + ch * 0.25) * DOIS_PI
            atraso = (base_ms + prof_ms * 0.5 * (1.0 + np.sin(DOIS_PI * taxa * t + fase0))) * SR / 1000.0
            acc += _linha_mod(np.ascontiguousarray(x[ch], dtype=np.float64), atraso)
        out[ch] = (x[ch] * (1.0 - mistura) + acc / 3.0 * mistura * 1.4).astype(np.float32)
    return out


def saturar(x: np.ndarray, drive: float = 2.0, mistura: float = 1.0, assimetria: float = 0.0) -> np.ndarray:
    """Saturação suave (tanh) com assimetria opcional (harmônicos pares)."""
    y = np.tanh((x + assimetria) * drive) - math.tanh(assimetria * drive)
    y /= math.tanh(drive)
    return (x * (1.0 - mistura) + y * mistura).astype(np.float32)


@njit(cache=True)
def _detector(env_in, ataque, soltura):
    n = env_in.shape[0]
    y = np.empty(n)
    z = 0.0
    for i in range(n):
        v = env_in[i]
        if v > z:
            z += (v - z) * ataque
        else:
            z += (v - z) * soltura
        y[i] = z
    return y


def compressor(x: np.ndarray, limiar_db: float = -18.0, razao: float = 3.0, ataque: float = 0.01,
               soltura: float = 0.15, joelho: float = 6.0, ganho_db: float = 0.0,
               chave: np.ndarray | None = None) -> np.ndarray:
    """Compressor estéreo ligado (detector RMS-ish em dB). chave = sinal de
    sidechain opcional (por exemplo o bumbo, para 'bombear' o pad)."""
    src = x if chave is None else chave
    nivel = np.maximum(np.abs(src[0]), np.abs(src[1])) if src.ndim == 2 else np.abs(src)
    a = 1.0 - math.exp(-1.0 / (ataque * SR))
    r = 1.0 - math.exp(-1.0 / (soltura * SR))
    env = _detector(np.ascontiguousarray(nivel, dtype=np.float64), a, r)
    edb = 20.0 * np.log10(np.maximum(env, 1e-9))
    over = edb - limiar_db
    gr = np.zeros_like(over)
    m = over > joelho / 2
    gr[m] = over[m] * (1.0 - 1.0 / razao)
    mk = np.abs(over) <= joelho / 2
    gr[mk] = (1.0 - 1.0 / razao) * (over[mk] + joelho / 2) ** 2 / (2 * joelho)
    g = 10.0 ** ((-gr + ganho_db) / 20.0)
    return (x * g).astype(np.float32)


@njit(cache=True)
def _ganho_limitador(req, la, rel):
    n = req.shape[0]
    gmin = np.empty(n)
    # mínimo da janela À FRENTE [i, i+la-1] com fila monotônica
    dq = np.empty(n, np.int64)
    h = 0
    t = 0
    j = 0
    for i in range(n):
        while j < n and j <= i + la - 1:
            while t > h and req[dq[t - 1]] >= req[j]:
                t -= 1
            dq[t] = j
            t += 1
            j += 1
        while dq[h] < i:
            h += 1
        gmin[i] = req[dq[h]]
    # soltura suave (só sobe devagar)
    z = 1.0
    for i in range(n):
        v = gmin[i]
        if v < z:
            z = v
        else:
            z += (v - z) * rel
        gmin[i] = z
    # ataque: média móvel para trás (nunca passa do ganho exigido)
    out = np.empty(n)
    s = 0.0
    for i in range(n):
        s += gmin[i]
        if i >= la:
            s -= gmin[i - la]
        out[i] = s / min(i + 1, la)
    return out


def limitador(x: np.ndarray, teto_db: float = -1.0, antecipa: float = 0.004, soltura: float = 0.12) -> np.ndarray:
    """Limitador de pico com antecipação (brickwall): o ganho começa a baixar
    'antecipa' segundos antes de cada pico, sem atrasar o sinal."""
    teto = db(teto_db)
    la = max(1, amostras(antecipa))
    pico = np.maximum(np.abs(x[0]), np.abs(x[1])).astype(np.float64)
    req = np.minimum(1.0, teto / np.maximum(pico, 1e-9))
    g = _ganho_limitador(req, la, 1.0 - math.exp(-1.0 / (soltura * SR)))
    y = x * g[None, :]
    return np.clip(y, -teto, teto).astype(np.float32)


# =============================================================================
#  Medição
# =============================================================================
_K1 = (np.array([1.53512485958697, -2.69169618940638, 1.19839281085285]),
       np.array([1.0, -1.69065929318241, 0.73248077421585]))
_K2 = (np.array([1.0, -2.0, 1.0]), np.array([1.0, -1.99004745483398, 0.99007225036621]))


def _potencia_k(x: np.ndarray) -> np.ndarray:
    """Soma das potências K-ponderadas dos canais (um canal por vez: menos RAM)."""
    if x.ndim == 1:
        x = np.stack([x, x])
    p = None
    for ch in range(x.shape[0]):
        y = signal.lfilter(*_K1, x[ch].astype(np.float64))
        y = signal.lfilter(*_K2, y)
        y *= y
        p = y if p is None else p + y
    return p


def loudness(x: np.ndarray) -> float:
    """Loudness integrado (LUFS) pela ITU-R BS.1770-4 (estéreo, 48 kHz)."""
    sq = _potencia_k(x)
    bloco = amostras(0.4)
    passo = amostras(0.1)
    n = sq.shape[0]
    if n < bloco:
        return -0.691 + 10 * math.log10(max(float(sq.mean()), 1e-12))
    cs = np.concatenate([[0.0], np.cumsum(sq)])
    del sq
    ini = np.arange(0, n - bloco + 1, passo)
    z = (cs[ini + bloco] - cs[ini]) / bloco
    del cs
    lk = -0.691 + 10 * np.log10(np.maximum(z, 1e-12))
    z = z[lk > -70.0]
    if z.size == 0:
        return -70.0
    rel = -0.691 + 10 * math.log10(z.mean()) - 10.0
    lk2 = -0.691 + 10 * np.log10(np.maximum(z, 1e-12))
    z2 = z[lk2 > rel]
    return -0.691 + 10 * math.log10(z2.mean())


def loudness_max_momentaneo(x: np.ndarray) -> float:
    """Maior loudness momentâneo (janela de 400 ms) — bom para efeitos curtos."""
    sq = _potencia_k(x)
    bloco = min(amostras(0.4), sq.shape[0])
    cs = np.concatenate([[0.0], np.cumsum(sq)])
    z = (cs[bloco:] - cs[:-bloco]) / bloco
    return -0.691 + 10 * math.log10(max(float(z.max()), 1e-12))


def pico_verdadeiro(x: np.ndarray) -> float:
    """Pico (dBFS) com sobreamostragem 4x (estimativa de true peak)."""
    y = signal.resample_poly(x, 4, 1, axis=-1)
    return para_db(float(np.max(np.abs(y))))

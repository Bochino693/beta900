"""
GALÁXIA X — instrumentos sintéticos.

Cada instrumento sabe tocar uma nota: nota(freq, dur, vel, rng) devolve um
array estéreo (2, n) que já inclui a cauda de soltura. Instrumentos de
percussão e notas curtas guardam variações prontas (round robin) para não
sintetizar mil vezes o mesmo chimbal.

pos(stem) é o processamento da trilha inteira (formantes do coro, corpo dos
instrumentos, chorus...), aplicado depois de todas as notas somadas.
"""
from __future__ import annotations

import math

import numpy as np

import dsp
from dsp import SR, amostras


class Instrumento:
    cauda = 0.5          # segundos de soltura depois do fim da nota
    cache = False        # notas iguais podem reaproveitar o áudio?
    variacoes = 4        # quantas variações por nota guardadas (round robin)

    def __init__(self):
        self._memo: dict = {}

    def nota(self, f: float, dur: float, vel: float, rng: np.random.Generator) -> np.ndarray:
        raise NotImplementedError

    def pos(self, stem: np.ndarray, periodo: float | None = None) -> np.ndarray:
        return stem

    def tocar(self, f: float, dur: float, vel: float, rng: np.random.Generator) -> np.ndarray:
        if not self.cache:
            return self.nota(f, dur, vel, rng)
        chave = (round(f, 2), round(dur, 2), round(vel * 6) / 6, int(rng.integers(self.variacoes)))
        if chave not in self._memo:
            semente = np.random.default_rng(abs(hash(chave)) % (2 ** 32))
            self._memo[chave] = self.nota(f, dur, chave[2] if chave[2] > 0 else vel, semente)
        return self._memo[chave] * (vel / max(chave[2], 1e-3))


def _vibrato(n: int, rng, taxa=5.2, cents=8.0, atraso=0.35, subida=0.5) -> np.ndarray:
    t = np.arange(n) / SR
    onset = np.clip((t - atraso) / subida, 0.0, 1.0)
    taxa = taxa * (1.0 + rng.uniform(-0.06, 0.06))
    v = np.sin(2 * math.pi * taxa * t + rng.uniform(0, 6.28)) * cents * onset
    return 2.0 ** (v / 1200.0)


def _deriva(n: int, rng, cents=3.0, taxa=0.6) -> np.ndarray:
    """Desvio lento e aleatório de afinação (instrumentos 'vivos')."""
    k = max(4, int(n / SR * taxa * 4) + 4)
    pts = rng.uniform(-1, 1, k)
    x = np.interp(np.linspace(0, k - 1, n), np.arange(k), pts)
    return 2.0 ** (x * cents / 1200.0)


# =============================================================================
#  Cordas (naipe): várias supersaws filtradas, vibrato lento e deriva
# =============================================================================
class Cordas(Instrumento):
    def __init__(self, ataque=0.35, soltura=0.9, brilho=0.5, vibrato=1.0, tremolo=0.0,
                 decaimento=0.6, sustain=0.85, camadas=2, desafino=0.10):
        super().__init__()
        self.ataque, self.soltura, self.brilho = ataque, soltura, brilho
        self.vib, self.trem = vibrato, tremolo
        self.dec, self.sus = decaimento, sustain
        self.camadas, self.desafino = camadas, desafino
        self.cauda = soltura + 0.05
        self.cache = ataque < 0.05 and tremolo == 0.0

    def nota(self, f, dur, vel, rng):
        n = amostras(dur + self.cauda)
        out = np.zeros((2, n))
        for c in range(self.camadas):
            fv = f * _vibrato(n, rng, 5.0 + c * 0.35, 7.0 * self.vib, 0.3, 0.6) * _deriva(n, rng, 3.0)
            out += dsp.supersaw(fv, n, rng, desafino=self.desafino + 0.05 * c, mistura=0.62, abertura=0.85)
        env = dsp.adsr(n, self.ataque * (1.25 - 0.5 * vel), self.dec, self.sus, self.soltura, dur)
        if self.trem > 0:
            t = np.arange(n) / SR
            env *= 1.0 - self.trem * (0.5 + 0.5 * np.sin(2 * math.pi * (11.0 + rng.uniform(-1, 1)) * t))
        # mais forte = mais brilhante; o filtro acompanha o envelope (arco "abrindo")
        base = 700.0 + (1800.0 + 4200.0 * self.brilho) * vel ** 1.3 + f * 1.5
        corte = base * (0.45 + 0.55 * env)
        for ch in range(2):
            out[ch] = dsp.svf(out[ch], corte, 0.6, "lp")
        if self.ataque < 0.05:
            # ruído de arco no ataque (spiccato)
            b = dsp.passa_banda(dsp.ruido(n, rng), 2000, 7000) * dsp.env_exp(n, 0.02, 0.001) * 0.25 * vel
            out += b[None, :]
        return (out * env * vel).astype(np.float32)

    def pos(self, stem, periodo=None):
        s = dsp.eq_pico(stem, 2600, 2.0, 0.8)
        s = dsp.eq_agudos(s, 8000, -3.0)
        return dsp.eq_pico(s, 320, -1.5, 1.0).astype(np.float32)


# =============================================================================
#  Metais: serras filtradas com envelope de brilho ("blat"), subida de afinação
# =============================================================================
class Metais(Instrumento):
    def __init__(self, tipo="trompa", ataque=0.06, soltura=0.3, brilho=0.6):
        super().__init__()
        self.tipo, self.ataque, self.soltura, self.brilho = tipo, ataque, soltura, brilho
        self.cauda = soltura + 0.05
        self.cache = True
        self.variacoes = 3

    def nota(self, f, dur, vel, rng):
        n = amostras(dur + self.cauda)
        t = np.arange(n) / SR
        escala = {"trompa": 0.55, "trombone": 0.8, "trompete": 1.15, "tuba": 0.45}[self.tipo]
        subida = 2.0 ** ((-40.0 * np.exp(-t / 0.035)) / 1200.0)
        fv = f * subida * _vibrato(n, rng, 5.3, 9.0, 0.4, 0.4) * _deriva(n, rng, 2.0)
        osc = dsp.serra(fv * 1.0025, n, rng.random()) + dsp.serra(fv * 0.9975, n, rng.random())
        osc += 0.35 * dsp.pulso(fv, n, 0.38, rng.random())
        fe = dsp.adsr(n, self.ataque * 1.4, 0.35, 0.55, self.soltura, dur)
        corte = f * (1.0 + (2.0 + 10.0 * vel ** 1.6 * self.brilho) * fe * escala) + 250.0
        corte = np.minimum(corte, 9000.0)
        y = dsp.svf(osc, corte, 0.9, "lp", 2)
        sopro = dsp.passa_banda(dsp.ruido(n, rng), f * 2.5, min(f * 6.0, 12000)) * 0.05 * fe
        y = np.tanh((y + sopro) * (1.2 + vel)) * 0.7
        amp = dsp.adsr(n, self.ataque * (1.3 - 0.6 * vel), 0.25, 0.8, self.soltura, dur)
        mono = y * amp * vel
        return dsp.estereo(mono, rng.uniform(-0.08, 0.08))

    def pos(self, stem, periodo=None):
        s = dsp.eq_pico(stem, 1100 if self.tipo != "trompa" else 650, 2.0, 0.9)
        return dsp.eq_agudos(s, 6000, -4.0).astype(np.float32)


# =============================================================================
#  Coro "aah"/"ooh": fontes vocais (serra com vibrato e sopro) filtradas por
#  formantes na trilha inteira
# =============================================================================
FORMANTES = {
    ("soprano", "a"): ([800, 1150, 2900, 3900, 4950], [0, -6, -32, -20, -50], [80, 90, 120, 130, 140]),
    ("soprano", "o"): ([450, 800, 2830, 3800, 4950], [0, -11, -22, -22, -50], [70, 80, 100, 130, 135]),
    ("soprano", "u"): ([325, 700, 2700, 3800, 4950], [0, -16, -35, -40, -60], [50, 60, 170, 180, 200]),
    ("alto", "a"): ([800, 1150, 2800, 3500, 4950], [0, -4, -20, -36, -60], [80, 90, 120, 130, 140]),
    ("alto", "o"): ([450, 800, 2830, 3500, 4950], [0, -9, -16, -28, -55], [70, 80, 100, 130, 135]),
    ("tenor", "a"): ([650, 1080, 2650, 2900, 3250], [0, -6, -7, -8, -22], [80, 90, 120, 130, 140]),
    ("tenor", "o"): ([400, 800, 2600, 2800, 3000], [0, -10, -12, -12, -26], [40, 80, 100, 120, 120]),
    ("baixo", "a"): ([600, 1040, 2250, 2450, 2750], [0, -7, -9, -9, -20], [60, 70, 110, 120, 130]),
    ("baixo", "o"): ([400, 750, 2400, 2600, 2900], [0, -11, -21, -20, -40], [40, 80, 100, 120, 120]),
    ("baixo", "u"): ([350, 600, 2400, 2675, 2950], [0, -20, -32, -28, -36], [40, 80, 100, 120, 120]),
}


class Coro(Instrumento):
    def __init__(self, voz="soprano", vogal="a", ataque=0.4, soltura=1.0, vozes=4, sopro=0.12):
        super().__init__()
        self.voz, self.vogal = voz, vogal
        self.ataque, self.soltura, self.vozes, self.sopro = ataque, soltura, vozes, sopro
        self.cauda = soltura + 0.05

    def nota(self, f, dur, vel, rng):
        n = amostras(dur + self.cauda)
        out = np.zeros((2, n))
        for v in range(self.vozes):
            desaf = 2.0 ** (rng.uniform(-9, 9) / 1200.0)
            fv = f * desaf * _vibrato(n, rng, 5.4 + rng.uniform(-0.6, 0.6), 14.0, 0.2, 0.5) * _deriva(n, rng, 6.0, 1.2)
            src = dsp.serra(fv, n, rng.random()) * 0.8 + dsp.triangulo(fv, n, rng.random()) * 0.3
            src += dsp.ruido(n, rng) * self.sopro
            pan = (v / max(1, self.vozes - 1) * 2.0 - 1.0) * 0.7
            atr = amostras(rng.uniform(0.0, 0.05))
            src = np.concatenate([np.zeros(atr), src[:n - atr]])
            out += dsp.estereo(src, pan)
        env = dsp.adsr(n, self.ataque, 0.5, 0.9, self.soltura, dur)
        return (out * env * vel / math.sqrt(self.vozes)).astype(np.float32)

    def pos(self, stem, periodo=None):
        fr, amp, bw = FORMANTES[(self.voz, self.vogal)]
        y = np.zeros_like(stem, dtype=np.float64)
        for F, A, B in zip(fr, amp, bw):
            y += dsp.banda_rbj(stem, F, F / B) * dsp.db(A) * 2.2
        corpo = dsp.passa_baixas(stem, fr[0] * 0.9, 2) * 0.35
        y = y + corpo
        y = dsp.passa_altas(y, 110, 2)
        return dsp.eq_agudos(y, 9000, -6).astype(np.float32)


# =============================================================================
#  FM: sinos, celesta, vidro, piano elétrico, marimba
# =============================================================================
FM_PRESETS = {
    "sino": dict(razao=3.5, indice=3.5, tau_i=1.0, tau=3.2, extra=(2.0, 1.2, 0.4)),
    "sino_grave": dict(razao=1.4, indice=2.5, tau_i=1.5, tau=5.0, extra=(3.76, 0.8, 0.3)),
    "celesta": dict(razao=4.0, indice=1.3, tau_i=0.25, tau=1.1, extra=(1.0, 0.5, 0.3)),
    "vidro": dict(razao=2.76, indice=1.8, tau_i=0.6, tau=2.6, extra=(5.4, 0.6, 0.2)),
    "piano_el": dict(razao=1.0, indice=1.8, tau_i=0.5, tau=1.8, extra=(14.0, 0.9, 0.02)),
    "marimba": dict(razao=4.0, indice=1.6, tau_i=0.06, tau=0.45, extra=(10.0, 0.5, 0.01)),
    "kalimba": dict(razao=5.0, indice=1.1, tau_i=0.04, tau=0.7, extra=(1.0, 0.0, 0.1)),
    "cristal": dict(razao=1.5, indice=2.4, tau_i=0.8, tau=3.5, extra=(4.24, 0.7, 0.5)),
}


class FM(Instrumento):
    def __init__(self, preset="sino", brilho=1.0, soltura=0.3, sustentar=False):
        super().__init__()
        self.p = FM_PRESETS[preset]
        self.preset = preset
        self.brilho = brilho
        self.soltura = soltura
        self.sustentar = sustentar
        self.cauda = self.p["tau"] * 2.2
        self.cache = True

    def nota(self, f, dur, vel, rng):
        p = self.p
        n = amostras(dur + self.cauda)
        t = np.arange(n) / SR
        ind = p["indice"] * self.brilho * (0.4 + 0.8 * vel) * np.exp(-t / p["tau_i"])
        y = dsp.fm(f * (1.0 + rng.uniform(-0.0006, 0.0006)), p["razao"], ind, n, rng.random())
        r2, i2, tau2 = p["extra"]
        if i2 > 0:
            y += 0.35 * dsp.fm(f * r2, 1.0, i2 * np.exp(-t / max(tau2, 0.01)), n, rng.random()) * np.exp(-t / max(tau2 * 3, 0.02))
        tau = p["tau"] * (1.0 - 0.25 * min(1.0, f / 2000.0))
        amp = np.exp(-t / tau) * np.minimum(1.0, t / 0.0015)
        if not self.sustentar:
            # abafa depois do fim da nota (como soltar a tecla)
            solta = t > dur + 0.02
            amp[solta] *= np.exp(-(t[solta] - dur - 0.02) / max(self.soltura, 0.01) * 3.0)
        mono = y * amp * vel
        return dsp.estereo(mono, rng.uniform(-0.1, 0.1))


# =============================================================================
#  Piano (aditivo com inarmonicidade, cordas desafinadas e martelo)
# =============================================================================
class Piano(Instrumento):
    def __init__(self, brilho=0.7, soltura=0.35):
        super().__init__()
        self.brilho, self.soltura = brilho, soltura
        self.cauda = 3.0
        self.cache = True
        self.variacoes = 2

    def nota(self, f, dur, vel, rng):
        n = amostras(min(dur, 8.0) + self.cauda)
        t = np.arange(n) / SR
        B = 0.00012 * (f / 261.6) ** 1.2 + 0.00003
        nh = int(min(40, 9000.0 / f))
        rolagem = 1.6 - 0.7 * vel * self.brilho
        amps = [(1.0 / (h ** rolagem)) * (1.0 if h % 7 else 0.3) for h in range(1, nh + 1)]
        tau0 = 2.5 * (261.6 / f) ** 0.45 + 0.4
        decs = [tau0 / (1.0 + 0.22 * h) for h in range(1, nh + 1)]
        y = np.zeros(n)
        for c, desaf in enumerate((-0.6, 0.0, 0.7) if f > 120 else (-0.4, 0.4)):
            y += dsp.aditivo(f * 2 ** (desaf / 1200), amps, n, rng, B, decs)
        martelo = dsp.passa_banda(dsp.ruido(n, rng), 200, 3000) * dsp.env_exp(n, 0.006) * 0.4 * vel
        y = y * 0.5 + martelo
        amp = np.minimum(1.0, t / 0.002)
        solta = t > dur
        amp[solta] *= np.exp(-(t[solta] - dur) / self.soltura * 2.5)
        pan = np.clip((math.log2(f / 261.6)) * 0.25, -0.5, 0.5)
        return dsp.estereo(y * amp * vel, pan)

    def pos(self, stem, periodo=None):
        return dsp.eq_pico(stem, 180, -2.0, 1.0).astype(np.float32)


# =============================================================================
#  Baixos
# =============================================================================
class Baixo(Instrumento):
    """tipo: 'sub' (seno quente), 'synth' (serra filtrada), 'reese' (serras
    desafinadas e rosnando), 'pulso' (baixo de sequenciador)."""

    def __init__(self, tipo="sub", ataque=0.005, soltura=0.12, brilho=0.5, drive=1.5):
        super().__init__()
        self.tipo, self.ataque, self.soltura, self.brilho, self.drive = tipo, ataque, soltura, brilho, drive
        self.cauda = soltura + 0.05
        self.cache = True
        self.variacoes = 2

    def nota(self, f, dur, vel, rng):
        n = amostras(dur + self.cauda)
        t = np.arange(n) / SR
        amp = dsp.adsr(n, self.ataque, 0.3, 0.85, self.soltura, dur)
        if self.tipo == "sub":
            y = np.sin(2 * math.pi * f * t) + 0.12 * np.sin(4 * math.pi * f * t) + 0.04 * dsp.triangulo(f, n)
            y = np.tanh(y * self.drive) / math.tanh(self.drive)
        elif self.tipo == "reese":
            y = dsp.serra(f * 1.007, n, rng.random()) + dsp.serra(f * 0.993, n, rng.random())
            corte = 380.0 + 900.0 * self.brilho * vel + 300.0 * np.sin(2 * math.pi * 0.7 * t)
            y = dsp.svf(y, corte, 1.2, "lp", 2)
            y = np.tanh(y * self.drive * 1.5) * 0.7 + np.sin(2 * math.pi * f * t) * 0.55
        else:
            larg = 0.5 if self.tipo == "synth" else 0.25
            y = dsp.serra(f, n, rng.random()) * 0.7 + dsp.pulso(f, n, larg, rng.random()) * 0.4
            fe = dsp.env_exp(n, 0.09 + 0.15 * self.brilho, 0.002)
            corte = f * 1.2 + (400.0 + 3500.0 * self.brilho * vel) * fe + 120.0
            y = dsp.svf(y, corte, 1.6, "lp", 2)
            y = np.tanh(y * self.drive) * 0.8 + np.sin(2 * math.pi * f * t) * 0.45
        return dsp.estereo(y * amp * vel, 0.0)


# =============================================================================
#  Sintetizadores: pluck/arpejo, lead, pad analógico, pad de tabela de onda
# =============================================================================
class Pluck(Instrumento):
    def __init__(self, onda="serra", decai=0.18, brilho=0.6, q=1.4, soltura=0.08):
        super().__init__()
        self.onda, self.decai, self.brilho, self.q, self.soltura = onda, decai, brilho, q, soltura
        self.cauda = max(decai * 3.0, soltura) + 0.05
        self.cache = True
        self.variacoes = 3

    def nota(self, f, dur, vel, rng):
        n = amostras(dur + self.cauda)
        if self.onda == "serra":
            y = dsp.serra(f, n, rng.random()) + 0.5 * dsp.serra(f * 1.004, n, rng.random())
        elif self.onda == "pulso":
            y = dsp.pulso(f, n, 0.3, rng.random()) + 0.4 * dsp.serra(f * 0.998, n, rng.random())
        else:
            y = dsp.triangulo(f, n, rng.random()) + 0.3 * dsp.pulso(f * 2.0, n, 0.5, rng.random())
        fe = dsp.env_exp(n, self.decai * 0.6, 0.001)
        corte = f * 1.3 + (600.0 + 7000.0 * self.brilho * vel) * fe
        y = dsp.svf(y, corte, self.q, "lp", 2)
        amp = dsp.env_exp(n, self.decai * 2.0, 0.002)
        t = np.arange(n) / SR
        solta = t > dur
        amp[solta] *= np.exp(-(t[solta] - dur) / self.soltura * 3.0)
        return dsp.estereo(y * amp * vel * 0.8, 0.0)


class Lead(Instrumento):
    def __init__(self, tipo="supersaw", ataque=0.01, soltura=0.25, brilho=0.6, vibrato=1.0):
        super().__init__()
        self.tipo, self.ataque, self.soltura, self.brilho, self.vib = tipo, ataque, soltura, brilho, vibrato
        self.cauda = soltura + 0.05

    def nota(self, f, dur, vel, rng):
        n = amostras(dur + self.cauda)
        t = np.arange(n) / SR
        subida = 2.0 ** ((-60.0 * np.exp(-t / 0.03)) / 1200.0)
        fv = f * subida * _vibrato(n, rng, 5.6, 16.0 * self.vib, 0.28, 0.35)
        if self.tipo == "supersaw":
            st = dsp.supersaw(fv, n, rng, desafino=0.16, mistura=0.55, abertura=0.7)
            st += dsp.estereo(dsp.pulso(fv * 0.5, n, 0.5) * 0.35, 0.0) / math.sqrt(2)
        else:  # quadrada "chiptune" mais grossa
            m = dsp.pulso(fv, n, 0.25 + 0.1 * np.sin(2 * math.pi * 0.8 * t)) + 0.6 * dsp.serra(fv * 1.003, n)
            st = dsp.estereo(m, 0.0) / math.sqrt(2)
        corte = 1500.0 + 6000.0 * self.brilho * vel
        fe = dsp.adsr(n, 0.005, 0.25, 0.6, self.soltura, dur)
        for ch in range(2):
            st[ch] = dsp.svf(st[ch], corte * (0.6 + 0.4 * fe), 1.0, "lp")
        amp = dsp.adsr(n, self.ataque, 0.2, 0.85, self.soltura, dur)
        return (st * amp * vel).astype(np.float32)


class PadAnalogico(Instrumento):
    def __init__(self, ataque=1.2, soltura=2.0, corte=1400.0, movimento=0.4, brilho=0.5):
        super().__init__()
        self.ataque, self.soltura, self.corte, self.mov, self.brilho = ataque, soltura, corte, movimento, brilho
        self.cauda = soltura + 0.05

    def nota(self, f, dur, vel, rng):
        n = amostras(dur + self.cauda)
        t = np.arange(n) / SR
        st = np.zeros((2, n))
        for ch, d in ((0, -6.0), (1, 6.0)):
            fv = f * 2 ** (d / 1200.0) * _deriva(n, rng, 4.0, 0.4)
            st[ch] = dsp.serra(fv, n, rng.random()) + 0.6 * dsp.pulso(fv * 1.002, n, 0.4, rng.random()) \
                + 0.4 * dsp.serra(fv * 0.5, n, rng.random())
        lfo = np.sin(2 * math.pi * rng.uniform(0.08, 0.15) * t + rng.uniform(0, 6.28))
        corte = self.corte * (1.0 + self.mov * lfo) * (0.5 + vel) + f
        for ch in range(2):
            st[ch] = dsp.svf(st[ch], corte, 1.3, "lp", 2)
        env = dsp.adsr(n, self.ataque, 1.0, 0.9, self.soltura, dur)
        return (st * env * vel * 0.6).astype(np.float32)


class PadVidro(Instrumento):
    """Tabela de onda aditiva: morph lento entre um espectro suave (ímpares) e
    um brilhante e metálico — pads etéreos e cristais que 'cantam'."""

    def __init__(self, ataque=1.5, soltura=2.5, brilho=0.6, morph_hz=0.12):
        super().__init__()
        self.ataque, self.soltura, self.brilho, self.morph_hz = ataque, soltura, brilho, morph_hz
        self.cauda = soltura + 0.05

    def nota(self, f, dur, vel, rng):
        n = amostras(dur + self.cauda)
        t = np.arange(n) / SR
        a = [1.0, 0, 0.33, 0, 0.2, 0, 0.14, 0, 0.11, 0, 0.09]
        b = [0.8, 0.5, 0.15, 0.45, 0.05, 0.3, 0.0, 0.25, 0.0, 0.0, 0.0, 0.18, 0, 0, 0, 0.12]
        b = [x * self.brilho for x in b]
        st = np.zeros((2, n))
        for ch in range(2):
            morph = 0.5 + 0.5 * np.sin(2 * math.pi * self.morph_hz * (1 + 0.1 * ch) * t + rng.uniform(0, 6.28))
            fv = f * 2 ** (((ch * 2 - 1) * 4.0) / 1200.0)
            st[ch] = dsp.tabela_onda(fv, a, b, n, morph, rng)
        env = dsp.adsr(n, self.ataque, 1.0, 0.9, self.soltura, dur)
        return (st * env * vel * 0.5).astype(np.float32)


class Orgao(Instrumento):
    """Órgão de tubos sintético (registros aditivos 16', 8', 4', 2 2/3', 2', 1')
    com leve trêmulo — o trono dos Imperadores."""

    def __init__(self, registros=(0.6, 1.0, 0.7, 0.35, 0.45, 0.25), ataque=0.08, soltura=0.6, tremulo=0.15):
        super().__init__()
        self.reg, self.ataque, self.soltura, self.trem = registros, ataque, soltura, tremulo
        self.cauda = soltura + 0.05

    def nota(self, f, dur, vel, rng):
        n = amostras(dur + self.cauda)
        t = np.arange(n) / SR
        razoes = (0.5, 1.0, 2.0, 3.0, 4.0, 8.0)
        st = np.zeros((2, n))
        for ch in range(2):
            fs, aa = [], []
            for r, a in zip(razoes, self.reg):
                for k, ak in ((1, 1.0), (2, 0.25), (3, 0.08)):
                    fk = f * r * k * (1.0 + (ch - 0.5) * 0.0012 * r)
                    if fk < SR * 0.45 and a > 0:
                        fs.append(fk)
                        aa.append(a * ak)
            st[ch] = dsp._aditivo_nb(np.array(fs), np.array(aa), np.zeros(len(fs)), rng.uniform(0, 6.28, len(fs)), n)
        trem = 1.0 - self.trem * (0.5 + 0.5 * np.sin(2 * math.pi * 5.8 * t))
        chiff = dsp.passa_banda(dsp.ruido(n, rng), f * 2, min(f * 8, 15000)) * dsp.env_exp(n, 0.04, 0.003) * 0.3
        env = dsp.adsr(n, self.ataque, 0.2, 1.0, self.soltura, dur)
        return ((st * trem + chiff) * env * vel * 0.25).astype(np.float32)


class Sopro(Instrumento):
    """Flauta / ney: senoide com harmônicos, sopro filtrado, vibrato e 'chiff'.
    deslize > 0 faz a nota escorregar de baixo (ornamento oriental)."""

    def __init__(self, sopro=0.15, deslize=0.0, ataque=0.06, soltura=0.2, vibrato=1.0):
        super().__init__()
        self.sopro, self.deslize, self.ataque, self.soltura, self.vib = sopro, deslize, ataque, soltura, vibrato
        self.cauda = soltura + 0.05

    def nota(self, f, dur, vel, rng):
        n = amostras(dur + self.cauda)
        t = np.arange(n) / SR
        desl = 2.0 ** ((-100.0 * self.deslize * np.exp(-t / 0.07)) / 1200.0)
        fv = f * desl * _vibrato(n, rng, 5.0, 18.0 * self.vib, 0.25, 0.4) * _deriva(n, rng, 4.0)
        ph = dsp.fase(fv, n, rng.random())
        y = np.sin(2 * math.pi * ph) + 0.22 * np.sin(4 * math.pi * ph) + 0.07 * np.sin(6 * math.pi * ph)
        ar = dsp.passa_banda(dsp.ruido(n, rng), f * 1.2, min(f * 4.0, 14000)) * self.sopro * 2.0
        chiff = dsp.passa_banda(dsp.ruido(n, rng), 1500, 6000) * dsp.env_exp(n, 0.025, 0.002) * 0.3
        env = dsp.adsr(n, self.ataque, 0.2, 0.85, self.soltura, dur)
        mono = (y + ar) * env * vel + chiff * vel
        return dsp.estereo(mono, 0.0)


class Dedilhado(Instrumento):
    """Cordas dedilhadas por Karplus-Strong (oud, harpa, kalimba de corda)."""

    def __init__(self, tipo="harpa", decai=0.997, brilho=0.55):
        super().__init__()
        self.tipo, self.decai, self.brilho = tipo, decai, brilho
        self.cauda = 2.5
        self.cache = True
        self.variacoes = 3

    def nota(self, f, dur, vel, rng):
        n = amostras(min(dur, 4.0) + self.cauda)
        dureza = 0.18 + 0.25 * vel if self.tipo == "oud" else 0.25 + 0.3 * vel
        y = dsp.karplus(f, n, rng, self.decai ** (f / 220.0) if self.tipo != "oud" else self.decai, self.brilho, dureza)
        if self.tipo == "oud":
            y = dsp.eq_pico(y, 250, 5.0, 1.2)
            y = dsp.eq_pico(y, 1400, 3.0, 2.0)
            y = dsp.passa_baixas(y, 5500, 2)
        t = np.arange(n) / SR
        amp = np.ones(n)
        solta = t > dur + 0.3
        amp[solta] = np.exp(-(t[solta] - dur - 0.3) / 0.25)
        return dsp.estereo(y * amp * vel * 0.9, 0.0)


class Baleia(Instrumento):
    """Canto de baleia ciborgue: glissandos lentos, formantes e um anel metálico."""

    def __init__(self, metal=0.25):
        super().__init__()
        self.metal = metal
        self.cauda = 1.0

    def nota(self, f, dur, vel, rng):
        n = amostras(dur + self.cauda)
        t = np.arange(n) / SR
        k = np.clip(t / dur, 0, 1)
        forma = rng.integers(3)
        if forma == 0:
            curva = 1.0 + 0.5 * np.sin(math.pi * k) ** 2
        elif forma == 1:
            curva = 1.0 + 0.6 * k - 0.35 * k ** 3
        else:
            curva = 1.35 - 0.45 * k + 0.12 * np.sin(2 * math.pi * 2.5 * k)
        fv = f * curva * _vibrato(n, rng, 3.0, 25.0, 0.1, 0.5)
        ph = dsp.fase(fv, n, rng.random())
        y = np.sin(2 * math.pi * ph) + 0.4 * np.sin(4 * math.pi * ph + 0.3) + 0.25 * dsp.serra(fv, n) * 0.5
        y = dsp.banda_rbj(y, 480.0, 1.5) * 1.8 + dsp.banda_rbj(y, 1300.0, 2.5) * 0.9 + y * 0.25
        anel = y * np.sin(2 * math.pi * (f * 5.03) * t) * self.metal
        env = dsp.adsr(n, dur * 0.25, dur * 0.4, 0.7, 0.9, dur)
        return dsp.estereo((y + anel) * env * vel * 0.6, rng.uniform(-0.3, 0.3))


# =============================================================================
#  Percussão
# =============================================================================
class Percussao(Instrumento):
    """Peças de bateria e percussão sintetizadas. A frequência da nota afina as
    peças tonais (tímpano, taiko, tambores de mão); as outras a ignoram."""

    def __init__(self, peca="bumbo", **p):
        super().__init__()
        self.peca = peca
        self.p = p
        self.cauda = {"prato": 3.5, "timpano": 3.0, "taiko": 1.6, "bigorna": 2.5, "chimbal_aberto": 0.8,
                      "braam": 1.5, "gongo": 6.0, "sino_tubular": 5.0}.get(peca, 0.6)
        self.cache = peca not in ("riser", "braam", "reverso")
        self.variacoes = 5

    def nota(self, f, dur, vel, rng):
        return getattr(self, "_" + self.peca)(f, dur, vel, rng).astype(np.float32)

    # -- bumbo com queda de afinação, clique e corpo
    def _bumbo(self, f, dur, vel, rng):
        p = self.p
        f_fim = p.get("grave", 48.0)
        f_ini = p.get("ini", 160.0)
        dec = p.get("decai", 0.35)
        n = amostras(dec * 2.5 + 0.05)
        t = np.arange(n) / SR
        fq = f_fim + (f_ini - f_fim) * np.exp(-t / p.get("queda", 0.035))
        corpo = np.sin(2 * math.pi * np.cumsum(fq) / SR)
        env = np.exp(-t / dec) * np.minimum(1.0, t / 0.0008)
        clique = dsp.passa_altas(dsp.ruido(n, rng), 1800) * dsp.env_exp(n, 0.004, 0.0003) * p.get("clique", 0.5)
        y = corpo * env + clique
        y = np.tanh(y * p.get("drive", 1.6)) / math.tanh(p.get("drive", 1.6))
        return dsp.estereo(y * vel, 0.0)

    # -- caixa: corpo tonal + esteira (ruído)
    def _caixa(self, f, dur, vel, rng):
        p = self.p
        dec = p.get("decai", 0.16)
        n = amostras(dec * 4 + 0.05)
        t = np.arange(n) / SR
        fq = 185.0 + 120.0 * np.exp(-t / 0.01)
        corpo = (np.sin(2 * math.pi * np.cumsum(fq) / SR) + 0.5 * np.sin(2 * math.pi * np.cumsum(fq * 1.7) / SR))
        corpo *= np.exp(-t / 0.05)
        esteira = dsp.passa_banda(dsp.ruido(n, rng), 1200, 9000) * np.exp(-t / dec)
        esteira += dsp.passa_altas(dsp.ruido(n, rng), 5000) * np.exp(-t / (dec * 0.5)) * 0.5
        y = corpo * p.get("corpo", 0.6) + esteira * p.get("ruido", 0.9)
        y *= np.minimum(1.0, t / 0.0005)
        y = np.tanh(y * 1.5)
        return dsp.estereo(y * vel * 0.8, p.get("pan", 0.0))

    def _palma(self, f, dur, vel, rng):
        n = amostras(0.4)
        t = np.arange(n) / SR
        env = np.zeros(n)
        for k, atr in enumerate((0.0, 0.009, 0.018, 0.026)):
            i = amostras(atr)
            env[i:] += np.exp(-(t[i:] - atr) / (0.006 if k < 3 else 0.12))
        y = dsp.passa_banda(dsp.ruido(n, rng), 900, 4500) * env
        return dsp.estereo(y * vel * 0.7, self.p.get("pan", 0.0))

    # -- chimbal: banco de quadradas metálicas (estilo 808) + ruído
    def _metal_banco(self, n, rng, base=1.0):
        fr = np.array([205.3, 304.4, 369.6, 522.7, 540.0, 800.0]) * base * (1 + rng.uniform(-0.01, 0.01))
        y = np.zeros(n)
        for fk in fr:
            y += dsp.pulso(fk, n, 0.5, rng.random())
        return y

    def _chimbal(self, f, dur, vel, rng):
        dec = self.p.get("decai", 0.045)
        n = amostras(dec * 6 + 0.02)
        t = np.arange(n) / SR
        y = self._metal_banco(n, rng) * 0.3 + dsp.ruido(n, rng) * 0.6
        y = dsp.passa_altas(dsp.passa_banda(y, 6000, 16000), 7000)
        y *= np.exp(-t / dec) * np.minimum(1.0, t / 0.0004)
        return dsp.estereo(y * vel * 0.9, self.p.get("pan", 0.25))

    def _chimbal_aberto(self, f, dur, vel, rng):
        n = amostras(0.8)
        t = np.arange(n) / SR
        y = self._metal_banco(n, rng) * 0.3 + dsp.ruido(n, rng) * 0.6
        y = dsp.passa_altas(dsp.passa_banda(y, 5000, 16000), 6000)
        y *= np.exp(-t / 0.22) * np.minimum(1.0, t / 0.001)
        return dsp.estereo(y * vel * 0.8, self.p.get("pan", 0.25))

    def _prato(self, f, dur, vel, rng):
        n = amostras(3.5)
        t = np.arange(n) / SR
        st = np.zeros((2, n))
        for ch in range(2):
            y = self._metal_banco(n, rng, 1.0 + 0.37 * ch) * 0.35 + self._metal_banco(n, rng, 1.73) * 0.2 + dsp.ruido(n, rng)
            y = dsp.passa_altas(y, 3500)
            y = dsp.eq_pico(y, 6000, 4, 1.0)
            st[ch] = y * (np.exp(-t / self.p.get("decai", 1.1)) * 0.8 + np.exp(-t / 0.08) * 0.6)
        st *= np.minimum(1.0, t / 0.001)
        return st * vel * 0.45

    def _reverso(self, f, dur, vel, rng):
        """Prato ao contrário (cresce até o tempo forte)."""
        n = amostras(max(0.3, dur))
        st = self._prato(f, 3.5, 1.0, rng)[:, :n][:, ::-1].copy()
        k = np.linspace(0, 1, n) ** 2
        return st * k * vel

    # -- tímpano: modos de membrana + baqueta
    def _timpano(self, f, dur, vel, rng):
        n = amostras(3.0)
        t = np.arange(n) / SR
        glide = 1.0 + 0.012 * np.exp(-t / 0.05)
        y = np.zeros(n)
        for r, a, tau in ((1.0, 1.0, 1.4), (1.5, 0.55, 0.8), (1.99, 0.35, 0.6), (2.44, 0.22, 0.45), (2.89, 0.15, 0.35)):
            y += a * np.sin(2 * math.pi * np.cumsum(f * r * glide) / SR + rng.uniform(0, 6)) * np.exp(-t / tau)
        baqueta = dsp.passa_baixas(dsp.ruido(n, rng), 900) * dsp.env_exp(n, 0.015, 0.001) * 0.8
        y = (y * (0.6 + 0.4 * vel) + baqueta) * np.minimum(1.0, t / 0.002)
        return dsp.estereo(y * vel * 0.6, self.p.get("pan", 0.0))

    # -- taiko: tambor grande, pele grave e estalo da baqueta
    def _taiko(self, f, dur, vel, rng):
        fb = f if f > 20 else self.p.get("f", 62.0)
        n = amostras(1.6)
        t = np.arange(n) / SR
        fq = fb * (1.0 + 0.9 * np.exp(-t / 0.03))
        corpo = np.sin(2 * math.pi * np.cumsum(fq) / SR) * np.exp(-t / 0.42)
        corpo += 0.4 * np.sin(2 * math.pi * np.cumsum(fq * 1.58) / SR) * np.exp(-t / 0.18)
        pele = dsp.passa_banda(dsp.ruido(n, rng), 90, 900) * np.exp(-t / 0.09) * 0.9
        estalo = dsp.passa_banda(dsp.ruido(n, rng), 1000, 5000) * dsp.env_exp(n, 0.006, 0.0005) * 0.5
        y = np.tanh((corpo + pele + estalo) * 1.4) * np.minimum(1.0, t / 0.001)
        return dsp.estereo(y * vel, self.p.get("pan", 0.0))

    # -- tambor de mão (conga, bongô, darbuka): doum grave ou tek agudo
    def _mao(self, f, dur, vel, rng):
        fb = f if f > 20 else 200.0
        tapa = self.p.get("tapa", 0.5)
        n = amostras(0.6)
        t = np.arange(n) / SR
        fq = fb * (1.0 + 0.25 * np.exp(-t / 0.012))
        y = np.sin(2 * math.pi * np.cumsum(fq) / SR) * np.exp(-t / self.p.get("decai", 0.16))
        y += 0.3 * np.sin(2 * math.pi * np.cumsum(fq * 2.3) / SR) * np.exp(-t / 0.05)
        y += dsp.passa_banda(dsp.ruido(n, rng), 1500, 7000) * np.exp(-t / 0.012) * tapa
        y *= np.minimum(1.0, t / 0.0005)
        return dsp.estereo(np.tanh(y * 1.3) * vel * 0.8, self.p.get("pan", 0.0))

    def _chocalho(self, f, dur, vel, rng):
        n = amostras(0.15)
        t = np.arange(n) / SR
        env = (t / 0.012) * np.exp(1 - t / 0.012)
        y = dsp.passa_banda(dsp.ruido(n, rng), 4500, 12000) * env
        return dsp.estereo(y * vel * 0.6, self.p.get("pan", -0.3))

    def _tamborim(self, f, dur, vel, rng):
        """Platinelas (pandeiro / címbalos de dedo)."""
        n = amostras(0.5)
        t = np.arange(n) / SR
        y = np.zeros(n)
        for fk in (3150.0, 4410.0, 5930.0, 7270.0):
            y += np.sin(2 * math.pi * fk * (1 + rng.uniform(-0.01, 0.01)) * t) * rng.uniform(0.5, 1.0)
        y *= np.exp(-t / self.p.get("decai", 0.12))
        y += dsp.passa_altas(dsp.ruido(n, rng), 6000) * np.exp(-t / 0.02) * 0.5
        return dsp.estereo(y * vel * 0.25, self.p.get("pan", 0.35))

    # -- bigorna / martelo industrial (parciais inarmônicos)
    def _bigorna(self, f, dur, vel, rng):
        fb = f if f > 20 else self.p.get("f", 520.0)
        n = amostras(2.5)
        t = np.arange(n) / SR
        y = np.zeros(n)
        for r, a, tau in ((1.0, 1.0, 0.9), (2.32, 0.6, 0.5), (4.25, 0.4, 0.3), (6.63, 0.3, 0.2), (9.38, 0.2, 0.12)):
            y += a * np.sin(2 * math.pi * fb * r * t + rng.uniform(0, 6)) * np.exp(-t / (tau * self.p.get("decai", 1.0)))
        y += dsp.passa_altas(dsp.ruido(n, rng), 2500) * np.exp(-t / 0.01) * 0.8
        y *= np.minimum(1.0, t / 0.0005)
        return dsp.estereo(np.tanh(y) * vel * 0.6, self.p.get("pan", 0.0))

    def _gongo(self, f, dur, vel, rng):
        fb = f if f > 20 else 90.0
        n = amostras(6.0)
        t = np.arange(n) / SR
        y = np.zeros(n)
        for r in (1.0, 1.52, 2.01, 2.48, 2.99, 3.64, 4.17, 5.43):
            y += np.sin(2 * math.pi * fb * r * (1 + 0.004 * np.exp(-t / 0.4)) * t + rng.uniform(0, 6)) * \
                np.exp(-t / (3.5 / r ** 0.5)) / r ** 0.6
        y += dsp.passa_baixas(dsp.ruido(n, rng), 500) * np.exp(-t / 0.05)
        sw = np.minimum(1.0, t / 0.15)  # o gongo "abre" depois da batida
        return dsp.estereo(y * (0.4 + 0.6 * sw) * vel * 0.35, 0.0)

    # -- braam cinematográfico: metais graves em quinta, rasgados e abrindo
    def _braam(self, f, dur, vel, rng):
        fb = f if f > 20 else 36.7
        d = max(dur, 1.5)
        n = amostras(d + 1.5)
        t = np.arange(n) / SR
        y = np.zeros(n)
        for r, a in ((1.0, 1.0), (2.0, 0.8), (3.0, 0.5), (4.0, 0.35), (0.5, 0.6)):
            for dt in (-0.006, 0.0, 0.007):
                y += a * dsp.serra(fb * r * (1 + dt), n, rng.random())
        fe = dsp.adsr(n, 0.12, d * 0.6, 0.35, 1.0, d)
        corte = 120.0 + 2600.0 * fe * vel
        y = dsp.svf(y, corte, 1.4, "lp", 2)
        y = np.tanh(y * 2.5) + np.sin(2 * math.pi * fb * t) * 0.8
        amp = dsp.adsr(n, 0.03, d * 0.5, 0.6, 1.0, d)
        return dsp.estereo(y * amp * vel * 0.5, 0.0)

    def _riser(self, f, dur, vel, rng):
        """Subida: ruído com banda subindo + serra em glissando."""
        d = max(dur, 0.5)
        n = amostras(d + 0.3)
        t = np.arange(n) / SR
        k = np.clip(t / d, 0, 1)
        corte = 300.0 * (40.0 ** k)
        st = np.zeros((2, n))
        for ch in range(2):
            w = dsp.svf(dsp.ruido(n, rng), corte, 3.0, "bp")
            s = dsp.serra(220.0 * (8.0 ** k) * (1 + ch * 0.01), n) * 0.15
            s = dsp.svf(s, corte * 1.5, 1.0, "lp")
            st[ch] = (w + s) * (k ** 2) * np.where(t < d, 1.0, np.exp(-(t - d) / 0.05))
        return st * vel * 0.7

    def _sino_tubular(self, f, dur, vel, rng):
        fb = f if f > 20 else 440.0
        n = amostras(5.0)
        t = np.arange(n) / SR
        y = np.zeros(n)
        for r, a in ((1.0, 1.0), (2.76, 0.6), (5.40, 0.3), (8.93, 0.15), (0.5, 0.25)):
            y += a * np.sin(2 * math.pi * fb * r * t + rng.uniform(0, 6)) * np.exp(-t / (2.5 / r ** 0.4))
        y *= np.minimum(1.0, t / 0.001)
        return dsp.estereo(y * vel * 0.4, self.p.get("pan", 0.0))

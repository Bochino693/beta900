"""
GALÁXIA X — teoria musical, sequenciador, mixagem e masterização.

Uma Faixa tem andamento, compassos de introdução (números negativos) e de
corpo (0..N-1, o trecho que repete) e várias Partes (instrumento + mixagem).
As notas são escritas em compassos e tempos; acordes, arpejos, baixos e
ritmos de bateria têm ajudantes.

Loop sem emenda: o corpo é tocado duas vezes depois da introdução, com todos
os efeitos (reverb, eco, compressão) correndo no tempo; o arquivo final é
introdução + a SEGUNDA passada do corpo. Assim o fim do arquivo continua
exatamente no começo do loop (inclusive caudas de reverb), e o ponto de loop
é o fim da introdução.
"""
from __future__ import annotations

import math
import os
import subprocess
import tempfile
import zlib

import numpy as np
from scipy.io import wavfile

import dsp
from dsp import SR, amostras

# =============================================================================
#  Teoria
# =============================================================================
_LETRAS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def nm(s) -> int:
    """'C#4' -> 61 (C4 = 60). Inteiros passam direto."""
    if isinstance(s, (int, np.integer)):
        return int(s)
    s = s.strip()
    i = 1
    acc = 0
    while i < len(s) and s[i] in "#b":
        acc += 1 if s[i] == "#" else -1
        i += 1
    return 12 * (int(s[i:]) + 1) + _LETRAS[s[0].upper()] + acc


def classe(s: str) -> int:
    i = 1
    acc = 0
    while i < len(s) and s[i] in "#b":
        acc += 1 if s[i] == "#" else -1
        i += 1
    return (_LETRAS[s[0].upper()] + acc) % 12


QUALIDADES = {
    "": [0, 4, 7], "m": [0, 3, 7], "dim": [0, 3, 6], "aug": [0, 4, 8], "sus2": [0, 2, 7], "sus4": [0, 5, 7],
    "5": [0, 7], "7": [0, 4, 7, 10], "m7": [0, 3, 7, 10], "maj7": [0, 4, 7, 11], "m9": [0, 3, 7, 10, 14],
    "add9": [0, 4, 7, 14], "madd9": [0, 3, 7, 14], "6": [0, 4, 7, 9], "m6": [0, 3, 7, 9],
    "m7b5": [0, 3, 6, 10], "9": [0, 4, 7, 10, 14], "maj9": [0, 4, 7, 11, 14], "7sus4": [0, 5, 7, 10],
    "maj7#11": [0, 4, 7, 11, 18], "add#11": [0, 4, 7, 18], "7b9": [0, 4, 7, 10, 13], "mmaj7": [0, 3, 7, 11],
    "dim7": [0, 3, 6, 9], "sus4add9": [0, 5, 7, 14], "m11": [0, 3, 7, 10, 17], "b5": [0, 4, 6],
}


class Acorde:
    def __init__(self, nome: str):
        self.nome = nome
        base = nome
        self.baixo_pc = None
        if "/" in nome:
            base, b = nome.split("/")
            self.baixo_pc = classe(b)
        i = 1
        while i < len(base) and base[i] in "#b":
            i += 1
        self.raiz = classe(base[:i])
        self.qual = base[i:]
        self.intervalos = QUALIDADES[self.qual]
        if self.baixo_pc is None:
            self.baixo_pc = self.raiz

    def classes(self) -> list[int]:
        return [(self.raiz + i) % 12 for i in self.intervalos]

    def baixo(self, oitava: int = 2) -> int:
        return 12 * (oitava + 1) + self.baixo_pc

    def notas_no_intervalo(self, lo: int, hi: int) -> list[int]:
        pcs = set(self.classes())
        return [m for m in range(lo, hi + 1) if m % 12 in pcs]


def vozear(ac: Acorde, n: int = 4, centro: int = 62, anterior: list[int] | None = None,
           aberto: bool = False) -> list[int]:
    """Escolhe as notas do acorde perto de 'centro', com condução de vozes suave
    em relação ao acorde anterior. aberto=True espalha o acorde (a segunda voz
    de baixo sobe uma oitava)."""
    pcs = ac.classes()
    ints = ac.intervalos
    cands = []
    for inv in range(len(pcs)):
        ordem = pcs[inv:] + pcs[:inv]
        while len(ordem) < n:
            ordem = ordem + [ordem[len(ordem) % len(pcs)]]  # dobra a fundamental/quinta
        ordem = ordem[:n]
        for base in range(centro - 16, centro + 4):
            if base % 12 != ordem[0]:
                continue
            notas = [base]
            for pc in ordem[1:]:
                m = notas[-1] + 1
                while m % 12 != pc:
                    m += 1
                notas.append(m)
            if aberto and len(notas) >= 3:
                notas[1] += 12
                notas.sort()
            cands.append(notas)
    if not cands:
        return [centro]

    def custo(v):
        c = abs(float(np.mean(v)) - centro) * 0.7
        if anterior:
            a = sorted(anterior)
            b = sorted(v)
            k = min(len(a), len(b))
            c += sum(abs(a[i] - b[i]) for i in range(k)) * 0.8
        # terça muito grave embola
        if min(v) < 50 and len(ints) > 1 and (min(v) - ac.raiz) % 12 in (3, 4):
            c += 6
        # prefere a fundamental embaixo
        if (min(v) - ac.raiz) % 12 != 0:
            c += 1.5 if not aberto else 4.0
        # notas repetidas (uníssono) não ajudam
        c += 4 * (len(v) - len(set(v)))
        return c

    return min(cands, key=custo)


MODOS = {
    "jonio": [0, 2, 4, 5, 7, 9, 11], "dorico": [0, 2, 3, 5, 7, 9, 10], "frigio": [0, 1, 3, 5, 7, 8, 10],
    "lidio": [0, 2, 4, 6, 7, 9, 11], "mixolidio": [0, 2, 4, 5, 7, 9, 10], "eolio": [0, 2, 3, 5, 7, 8, 10],
    "locrio": [0, 1, 3, 5, 6, 8, 10], "menor_harm": [0, 2, 3, 5, 7, 8, 11], "menor_mel": [0, 2, 3, 5, 7, 9, 11],
    "frigio_dom": [0, 1, 4, 5, 7, 8, 10], "hungaro": [0, 2, 3, 6, 7, 8, 11],
}


class Escala:
    def __init__(self, tonica: str | int, modo: str):
        self.t = nm(tonica)
        self.iv = MODOS[modo]

    def __call__(self, grau: int) -> int:
        o, g = divmod(grau, 7)
        return self.t + 12 * o + self.iv[g]


# Leitmotiv da TEG (graus da escala a partir de 0 = tônica, durações em tempos).
#   frase A: "chamado"  — 1 . 5 5 | 4 5 6 5 3 | 4 3 2 7, | 1
#   frase B: "resposta" — 1 5 8 | 7 8 9 8 6 | 5 4 3 2 | 1
TEMA_A = [(0, 1.5), (4, 0.5), (4, 2.0), (3, 0.5), (4, 0.5), (5, 1.0), (4, 1.0), (2, 1.0),
          (3, 1.5), (2, 0.5), (1, 1.0), (-1, 1.0), (0, 4.0)]
TEMA_B = [(0, 1.5), (4, 0.5), (7, 2.0), (6, 0.5), (7, 0.5), (8, 1.0), (7, 1.0), (5, 1.0),
          (4, 1.5), (3, 0.5), (2, 1.0), (1, 1.0), (0, 4.0)]
# a "assinatura" curta (chamado de trompa)
TEMA_CHAMADO = [(0, 1.5), (4, 0.5), (4, 2.0)]


def tema(esc: Escala, frase, oitava: int = 0, escala_tempo: float = 1.0, transp: int = 0):
    return [(esc(g) + 12 * oitava + transp, d * escala_tempo) for g, d in frase]


# =============================================================================
#  Partes e faixas
# =============================================================================
class Parte:
    def __init__(self, nome, instr, ganho=0.0, pan=0.0, larg=1.0, hp=None, lp=None, sala=0.15, camara=0.0,
                 eco=0.0, eq=None, satura=None, duck=None, chorus=None, chave=False, nivel=None):
        """nivel: loudness (LUFS) desejado para a trilha sozinha — mixagem 'cega'
        por alvo, depois somada e normalizada no master."""
        self.nome, self.instr = nome, instr
        self.nivel = nivel
        self.ganho, self.pan, self.larg, self.hp, self.lp = ganho, pan, larg, hp, lp
        self.sala, self.camara, self.eco = sala, camara, eco
        self.eq = eq or []
        self.satura, self.duck, self.chorus, self.chave = satura, duck, chorus, chave
        self.notas: list = []  # (t_abs_s, dur_s, midi|None, vel)


def expandir(prog, dur_comp: float = 1.0):
    """["Dm", ("Bb", 0.5), ("C", 0.5), None] -> [(início_compassos, nome|None, dur_compassos)]."""
    out = []
    pos = 0.0
    for item in prog:
        if isinstance(item, tuple):
            nome, d = item
        else:
            nome, d = item, dur_comp
        out.append((pos, nome, d))
        pos += d
    return out


class Faixa:
    def __init__(self, nome, bpm, compassos, intro=0, metro=4, loop=True, cauda=7.0, semente=1,
                 reverb=(2.6, 0.025, 0.55), eco_tempos=(0.75, 0.5), eco_fb=0.33, alvo_lufs=-16.0,
                 swing=0.0, humano=0.006):
        self.nome, self.bpm, self.compassos, self.intro, self.metro = nome, bpm, compassos, intro, metro
        self.loop, self.cauda = loop, cauda
        self.rng = np.random.default_rng(semente)
        self.semente = semente
        self.reverb, self.eco_tempos, self.eco_fb = reverb, eco_tempos, eco_fb
        self.alvo = alvo_lufs
        self.swing, self.humano = swing, humano
        self.partes: dict[str, Parte] = {}
        self.marcas: list = []

    # -- tempo
    @property
    def tempo_s(self) -> float:
        return 60.0 / self.bpm

    def t(self, compasso: float, tempo: float = 0.0) -> float:
        """Segundos desde o começo da introdução."""
        return ((compasso + self.intro) * self.metro + tempo) * self.tempo_s

    def parte(self, nome, instr, **mix) -> Parte:
        p = Parte(nome, instr, **mix)
        self.partes[nome] = p
        return p

    # -- escrita de notas
    def nota(self, parte: str, compasso: float, tempo: float, dur: float, altura, vel: float = 0.8,
             exato: bool = False) -> None:
        p = self.partes[parte]
        t0 = self.t(compasso, tempo)
        if self.swing and not exato:
            # swing de semicolcheias: a semicolcheia fraca atrasa
            if abs((tempo * 4.0) % 2.0 - 1.0) < 1e-6:
                t0 += self.swing * self.tempo_s * 0.25
        if not exato and self.humano:
            t0 += float(self.rng.normal(0, self.humano))
            vel *= float(1.0 + self.rng.normal(0, 0.04))
        t0 = max(0.0, t0)
        m = None if altura is None else nm(altura)
        p.notas.append((t0, max(0.02, dur * self.tempo_s), m, max(0.02, min(1.2, vel))))

    def frase(self, parte: str, compasso: float, notas, vel: float = 0.8, transp: int = 0, legato: float = 0.95,
              tempo0: float = 0.0, cresc: float = 0.0) -> float:
        """Toca uma sequência [(altura|None, dur_tempos)] a partir do compasso.
        Devolve o tempo final (em tempos a partir do compasso)."""
        pos = tempo0
        total = sum(d for _, d in notas)
        for alt, d in notas:
            if alt is not None and alt != "r":
                v = vel * (1.0 + cresc * (pos - tempo0) / max(total, 1e-6))
                self.nota(parte, compasso, pos, d * legato, nm(alt) + transp, v)
            pos += d
        return pos

    def acordes(self, parte: str, compasso: float, prog, dur_comp: float = 1.0, n: int = 4, centro: int = 60,
                vel: float = 0.7, aberto: bool = False, legato: float = 1.02, oitava_baixo: bool = False,
                ritmo: str | None = None) -> None:
        """Acordes sustentados (ou num ritmo: 'x...x...' por compasso)."""
        anterior = None
        for pos, nome, d in expandir(prog, dur_comp):
            if nome is None:
                continue
            ac = Acorde(nome)
            v = vozear(ac, n, centro, anterior, aberto)
            anterior = v
            if ritmo is None:
                golpes = [(0.0, d * self.metro * legato, 1.0)]
            else:
                passos = len(ritmo)
                sub = self.metro / passos
                golpes = []
                for s in range(int(round(passos * d))):
                    c = ritmo[s % passos]
                    if c in "._":
                        continue
                    prox = s + 1
                    while prox < passos * d and ritmo[prox % passos] == "_":
                        prox += 1
                    golpes.append((s * sub, (prox - s) * sub * 0.92, {"X": 1.12, "x": 1.0, "o": 0.75, "-": 0.5}.get(c, 1.0)))
            for t0, dd, ve in golpes:
                for m in v:
                    self.nota(parte, compasso + pos, t0, dd, m, vel * ve)
                if oitava_baixo:
                    self.nota(parte, compasso + pos, t0, dd, ac.baixo(2), vel * ve)

    def baixo(self, parte: str, compasso: float, prog, ritmo: str = "x...............", oitava: int = 2,
              dur_comp: float = 1.0, vel: float = 0.85, padrao=None, legato: float = 0.9) -> None:
        """Linha de baixo: em cada golpe do ritmo (por compasso) toca a fundamental
        (ou o grau do padrão: 0=fund, 1=quinta, 2=oitava, 3=terça, -1=quinta abaixo, 4=sétima)."""
        passos = len(ritmo)
        dur_passo = self.metro / passos
        for pos, nome, d in expandir(prog, dur_comp):
            if nome is None:
                continue
            ac = Acorde(nome)
            fund = ac.baixo(oitava)
            k = 0
            total = int(round(passos * d))
            for s in range(total):
                c = ritmo[s % passos]
                if c in "._":
                    continue
                # sustenta até o próximo golpe (ou o fim do acorde); legato encurta
                prox = s + 1
                while prox < total and ritmo[prox % passos] in "._":
                    prox += 1
                v = vel * {"X": 1.1, "x": 1.0, "o": 0.75, "-": 0.5}.get(c, 1.0)
                alt = fund
                if padrao:
                    g = padrao[k % len(padrao)]
                    terca = ac.intervalos[1] if len(ac.intervalos) > 1 else 4
                    alt = {0: fund, 1: fund + 7, 2: fund + 12, 3: fund + terca, -1: fund - 5, 4: fund + 10}.get(g, fund)
                k += 1
                self.nota(parte, compasso + pos, s * dur_passo, (prox - s) * dur_passo * legato, alt, v)

    def arpejo(self, parte: str, compasso: float, prog, padrao=(0, 1, 2, 3), sub: float = 0.25, dur_comp: float = 1.0,
               centro: int = 64, vel: float = 0.6, n: int = 4, legato: float = 0.9, acentos=None) -> None:
        """Arpejo sobre os acordes: padrao indexa as notas do vozeamento (0 = grave);
        índices >= n sobem oitavas; None = pausa."""
        anterior = None
        for pos, nome, d in expandir(prog, dur_comp):
            if nome is None:
                continue
            ac = Acorde(nome)
            v = sorted(vozear(ac, n, centro, anterior))
            anterior = v
            passos = int(round(self.metro * d / sub))
            for s in range(passos):
                idx = padrao[s % len(padrao)]
                if idx is None:
                    continue
                o, j = divmod(idx, len(v))
                alt = v[j] + 12 * o
                ve = vel
                if acentos:
                    ve *= acentos[s % len(acentos)]
                self.nota(parte, compasso + pos, s * sub, sub * legato, alt, ve)

    def ritmo(self, parte: str, compasso: float, padrao: str, n_comp: int = 1, altura=60, vel: float = 0.9,
              dur: float | None = None) -> None:
        """Padrão de bateria: um caractere por subdivisão do compasso.
        X acento, x normal, o médio, - fantasma, . pausa."""
        passos = len(padrao)
        sub = self.metro / passos
        for c in range(n_comp):
            for s, ch in enumerate(padrao):
                if ch == ".":
                    continue
                v = vel * {"X": 1.15, "x": 1.0, "o": 0.7, "-": 0.38}.get(ch, 1.0)
                self.nota(parte, compasso + c, s * sub, dur if dur else sub, altura, v)

    def rufo(self, parte: str, compasso: float, tempo: float, dur_tempos: float, altura=None, vel0=0.2, vel1=1.0,
             densidade: float = 8.0) -> None:
        """Rufar (crescendo de batidas rápidas) — tímpanos, caixa, taiko."""
        n = max(2, int(dur_tempos * densidade))
        for k in range(n):
            x = k / (n - 1)
            self.nota(parte, compasso, tempo + dur_tempos * x, 0.2, altura, vel0 + (vel1 - vel0) * x ** 1.5)

    # -- renderização
    def _divide(self, notas, I_s):
        intro = [(t, d, m, v) for (t, d, m, v) in notas if t < I_s - 1e-9]
        corpo = [(t - I_s, d, m, v) for (t, d, m, v) in notas if t >= I_s - 1e-9]
        return intro, corpo

    def renderizar(self, verbose=True):
        """Renderiza em dois domínios curtos — introdução (I+T) e corpo (L+T) —
        porque tudo até o master é linear e invariante no tempo (ou periódico no
        loop): depois basta somar cópias deslocadas na linha do tempo."""
        I_s = self.intro * self.metro * self.tempo_s
        L_s = self.compassos * self.metro * self.tempo_s
        I, L, T = amostras(I_s), amostras(L_s), amostras(self.cauda)
        passadas = 2 if self.loop else 1
        periodo = L_s if self.loop else None
        tam = {"i": I + T, "b": L + T}
        bus = {d: {k: np.zeros((2, tam[d]), np.float32) for k in ("seco", "sala", "camara", "eco")} for d in tam}
        chaves: dict[str, dict] = {}
        ordem = sorted(self.partes.values(), key=lambda p: 0 if p.chave else 1)
        for p in ordem:
            if not p.notas:
                continue
            intro, corpo = self._divide(p.notas, I_s)
            rng = np.random.default_rng(zlib.crc32(f"{self.semente}:{p.nome}".encode()))  # determinístico
            stems = {}
            for d, notas in (("i", intro), ("b", corpo)):
                if not notas:
                    continue
                buf = np.zeros((2, tam[d]), np.float32)
                somar_notas(buf, p.instr, notas, 0, rng)
                buf = p.instr.pos(buf, periodo)
                stems[d] = cadeia_parte(buf, p, periodo)
            if p.duck and p.duck[0] in chaves:
                for d in stems:
                    if d in chaves[p.duck[0]]:
                        stems[d] = bombear(stems[d], chaves[p.duck[0]][d], p.duck[1])
            ganho = p.ganho
            if p.nivel is not None:
                ref = stems.get("b", stems.get("i"))
                lu = dsp.loudness(ref)
                if lu > -69.0:
                    ganho += p.nivel - lu
            g = dsp.db(ganho)
            for d in stems:
                s = stems[d] * g
                stems[d] = s
                bus[d]["seco"] += s
                if p.sala:
                    bus[d]["sala"] += s * p.sala
                if p.camara:
                    bus[d]["camara"] += s * p.camara
                if p.eco:
                    bus[d]["eco"] += s * p.eco
            if p.chave:
                chaves[p.nome] = stems
            if verbose:
                pk = max(float(np.abs(s).max()) for s in stems.values())
                print(f"    {p.nome:<14} {len(p.notas):5d} notas  pico {dsp.para_db(pk):6.1f} dB  ganho {ganho:+6.1f} dB")
            del stems
        del chaves
        rt, pre, brilho = self.reverb
        ir = dsp.ir_reverb(rt, pre, brilho, seed=self.semente + 3)
        ir2 = dsp.ir_reverb(0.85, 0.008, 0.7, seed=self.semente + 5)
        mixes = {}
        for d in tam:
            b = bus[d]
            seco = b["seco"]
            if np.any(b["eco"]):
                ecos = dsp.eco(b["eco"], self.eco_tempos[0] * self.tempo_s, self.eco_tempos[1] * self.tempo_s,
                               self.eco_fb, 4200.0)
                ecos = dsp.passa_altas(ecos, 250)
                seco += ecos
                b["sala"] += ecos * 0.35
            if np.any(b["sala"]):
                rev = dsp.convolver(dsp.passa_altas(b["sala"], 160), ir)
                seco += dsp.passa_baixas(rev, 9500) * 0.9
            if np.any(b["camara"]):
                seco += dsp.convolver(dsp.passa_altas(b["camara"], 120), ir2) * 0.8
            mixes[d] = seco
        del bus
        total = I + passadas * L + T
        linha = np.zeros((2, total), np.float32)
        if I > 0:
            dsp.somar_em(linha, mixes["i"], 0)
        for k in range(passadas):
            dsp.somar_em(linha, mixes["b"], I + k * L)
        return linha, I, L, T

    def masterizar(self, mix: np.ndarray, I: int, L: int):
        mix = dsp.passa_altas(mix, 30, 3).astype(np.float32)
        mix = dsp.eq_agudos(mix, 7000, 1.5).astype(np.float32)
        mix = dsp.eq_graves(mix, 55, -2.5).astype(np.float32)
        # remove DC residual
        mix -= mix.mean(axis=1, keepdims=True)
        # cola do master: compressão suave relativa ao nível da faixa
        ref = dsp.loudness(self._corte(mix, I, L))
        mix *= dsp.db(-20.0 - ref)
        mix = dsp.compressor(mix, limiar_db=-14.0, razao=1.8, ataque=0.03, soltura=0.3, joelho=8.0)
        ganho = 0.0
        for _ in range(4):
            y = dsp.limitador(mix * dsp.db(ganho), -1.5, 0.004, 0.12)
            f = self._corte(y, I, L)
            lu = dsp.loudness(f)
            erro = self.alvo - lu
            if abs(erro) < 0.15:
                break
            ganho += erro
        return f, lu

    def _corte(self, s: np.ndarray, I: int, L: int) -> np.ndarray:
        if not self.loop:
            return s
        f = np.concatenate([s[:, :I], s[:, I + L:I + 2 * L]], axis=1)
        if I > 0:
            # costura introdução -> loop: nos últimos 40 ms da introdução passa
            # para o contexto do fim do corpo (só caudas mudam: inaudível)
            x = min(I, amostras(0.04))
            w = np.linspace(0.0, 1.0, x)
            f[:, I - x:I] = s[:, I - x:I] * (1 - w) + s[:, I + L - x:I + L] * w
        return f


def somar_notas(buf: np.ndarray, instr, notas, desloc: int, rng) -> None:
    for (t, d, m, v) in notas:
        f = dsp.midi_hz(m) if m is not None else 0.0
        a = instr.tocar(f, d, v, rng)
        dsp.somar_em(buf, a, desloc + amostras(t))


def bombear(stem: np.ndarray, chave: np.ndarray, prof_db: float, soltura: float = 0.18) -> np.ndarray:
    """Sidechain: abaixa o stem quando a chave (ex.: o bumbo) bate."""
    nivel = np.maximum(np.abs(chave[0]), np.abs(chave[1])).astype(np.float64)
    env = dsp._detector(nivel, 1.0 - math.exp(-1.0 / (0.002 * SR)), 1.0 - math.exp(-1.0 / (soltura * SR)))
    ref = np.percentile(env[env > 1e-6], 99) if np.any(env > 1e-6) else 1.0
    k = np.clip(env / ref, 0.0, 1.0)
    return (stem * dsp.db(-prof_db * k)[None, :]).astype(np.float32)


def cadeia_parte(stem: np.ndarray, p: Parte, periodo) -> np.ndarray:
    """Cadeia de insertos da parte (filtros, EQ, saturação, chorus, largura, pan)."""
    if p.hp:
        stem = dsp.passa_altas(stem, p.hp, 2)
    if p.lp:
        stem = dsp.passa_baixas(stem, p.lp, 2)
    for tipo, f, g, q in p.eq:
        stem = {"pico": dsp.eq_pico, "graves": dsp.eq_graves, "agudos": dsp.eq_agudos}[tipo](stem, f, g, q)
    if p.satura:
        stem = dsp.saturar(stem, p.satura, 1.0)
    if p.chorus:
        taxa, prof, mist = p.chorus
        stem = dsp.chorus(stem, taxa, prof, 12.0, mist, periodo)
    if p.larg != 1.0:
        stem = dsp.largura(stem, p.larg)
    if p.pan:
        a = (p.pan + 1.0) * 0.25 * math.pi
        stem = np.stack([stem[0] * min(1.0, math.cos(a) * math.sqrt(2)),
                         stem[1] * min(1.0, math.sin(a) * math.sqrt(2))])
    return stem.astype(np.float32)


# =============================================================================
#  Exportação
# =============================================================================
def gravar_ogg(caminho: str, audio: np.ndarray, qualidade: float = 4.0) -> None:
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False, dir=os.environ.get("TMPDIR_SOM")) as tmp:
        nome = tmp.name
    try:
        wavfile.write(nome, SR, np.ascontiguousarray(audio.T.astype(np.float32)))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", nome, "-c:a", "libvorbis", "-q:a", str(qualidade),
                        "-ar", str(SR), caminho], check=True)
    finally:
        os.unlink(nome)


def ler_audio(caminho: str) -> np.ndarray:
    """Decodifica um arquivo (OGG) para (2, n) float32 pelo ffmpeg."""
    r = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", caminho, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                       check=True, capture_output=True)
    return np.frombuffer(r.stdout, dtype=np.float32).reshape(-1, 2).T.copy()

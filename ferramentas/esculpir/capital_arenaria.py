"""
GALÁXIA X — SERAKHET, a Necrópole das Esferas (capital de Arenária).

Kheprax, o Escaravelho-Rei, se proclama aquele que ROLA O SOL pelo céu. A
capital inteira repete o gesto: tudo nela é ESFERA — túmulos-esfera de
arenito meio enterrados nas encostas, cintados de bronze e fechados por uma
roda de pedra; pontes feitas de contas de pedra enfiadas numa haste de
bronze; o portão é um par de patas dianteiras de bronze (as tíbias dentadas
de escavador) erguendo a Esfera Solar sobre o cânion; o trono é uma esfera
colossal plantada em oito patas, com a coroa de chifres do rei.

Gera res://modelos3d/capital_arenaria.glb (lido por ModelosCapitalArenaria,
scripts/modelos_capital_arenaria.gd). Cada nó se chama "<peça>__<campo>";
frente = -Z (no jogo gira PI para encarar a nave), base em y = 0, metros.

Campos: pedra (arenito com glifos), bronze, ouro, lapis, sol (brasa acesa).

Peças:
  portao    Portão das Patas: plintos, fêmures e tíbias dentadas de bronze
            segurando a Esfera Solar (disco de ouro, raios, lápis)
  esfera    túmulo-esfera com cintas de bronze e porta de roda de pedra
  estatua   escaravelho de pedra num plinto com glifos, sol de ouro nas patas
  ponte     ponte de contas: esferas de pedra numa haste de bronze em arco
  incensario  braseiro-gaiola de bronze pendurado (brasa acesa)
  coluna    coluna de contas (obstáculo do caminho)
  trono     a Esfera do Trono: palácio-esfera em oito patas, coroa de chifres

Uso:  python capital_arenaria.py [--rapido] [--so=portao,ponte] [--saida=arq.glb] [--sem_glb]
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_capital_arenaria", "numba"))
os.environ.setdefault("NUMBA_NUM_THREADS", "2")

import numpy as np  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import (Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, UNIR, TEMP_INICIO,  # noqa: E402,F401
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR)
import mar  # noqa: E402
import arenaria as A  # noqa: E402  (malhador, facetado, glifos, sol_alado)

RAPIDO = "--rapido" in sys.argv
FATOR = 1.6 if RAPIDO else 1.0
CACHE = os.path.join(AQUI, "_cache_capital_arenaria", "rapido" if RAPIDO else "final")
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "capital_arenaria.glb")

DUROS = {"pedra": 36, "bronze": 32, "ouro": 32, "lapis": 30, "sol": 40}


def nz(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-12)


def peca(m, bmin, bmax, passo, alvos, extra=None, suavizar=None, banda=1.8, **kw):
    ad = {c: a for c, a in DUROS.items() if c in alvos}
    d = dict(modelo=m, bmin=bmin, bmax=bmax, passo=passo * FATOR, alvos=dict(alvos),
             extra=extra or {}, suavizar=suavizar or {}, angulo_duro=ad, banda=banda)
    d.update(kw)
    return d


def relevo(sem, amp=0.02, freq=2.0):
    return A.relevo_pedra(sem, amp=amp, freq=freq, fenda=0.045, fenda_freq=0.8, estr=0.012, estr_freq=4.0,
                          crista=0.012)


def gomo(m, campo, a, b, larg, esp, eixo_x=(0, 0, 1), k=0.05, nu=8, nv=4):
    """Segmento de pata blindado (elipsoide lapidado de a até b)."""
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    L = float(np.linalg.norm(b - a))
    R = base_y(b - a, eixo_x)
    A.facetado(m, campo, (a + b) * 0.5, (larg, L * 0.5 + larg * 0.25, esp), nu=nu, nv=nv, rot=R, k=k)


def dentes(m, campo, a, b, fora, n, tam, esp=None, k=0.03):
    """Dentes de escavador ao longo de a->b, apontando para 'fora'."""
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    fora = nz(fora)
    t = nz(b - a)
    for i in range(n):
        f = (i + 0.7) / (n + 0.2)
        p = a + (b - a) * f
        ponta = p + fora * tam * (0.8 + 0.4 * f) + t * tam * 0.35
        m.lamina(campo, p, ponta, tam * 0.55, esp or tam * 0.22, np.cross(t, fora), k=k)


def faixa_glifos(m, campo, origem, eu, ev, larg_total, alt_total, cel, rng, prof=0.035):
    nc = max(1, int(larg_total / cel))
    nl = max(1, int(alt_total / cel))
    A.glifos(m, campo, origem, eu, ev, cel, nc, nl, rng, prof, molduras=True)


def esfera_cintada(m, c, r, rng, faixas=3, cinta=True, sulcos=True):
    """Esfera de arenito com sulcos de latitude e cinta de bronze no equador."""
    c = np.asarray(c, float)
    m.esfera("pedra", c, r)
    if sulcos:
        for j in range(faixas):
            y = r * (-0.55 + 1.1 * (j + 0.5) / faixas)
            rr = math.sqrt(max(r * r - y * y, 0.01))
            m.toro("pedra", c + (0, y, 0), rr, r * 0.025, op=SUBTRAIR, k=r * 0.01)
    if cinta:
        m.toro("bronze", c, r * 1.005, r * 0.07, k=r * 0.02)


# =============================================================================
#  PORTÃO DAS PATAS (frente -Z; vão |x| < 8,9 até y ~ 15)
# =============================================================================
def portao():
    m = Modelo(["pedra", "bronze", "ouro", "lapis", "sol"])
    rng = np.random.default_rng(501)
    Pd, B, G = "pedra", "bronze", "ouro"
    for s in (-1, 1):
        xc = 12.5 * s
        # plinto em degraus, com talude
        m.caixa(Pd, (xc, 2.3, 0), (3.6, 2.3, 3.4), arred=0.08)
        m.caixa(Pd, (xc, 4.9, 0), (3.1, 0.5, 2.95), arred=0.06, k=0.05)
        m.caixa(Pd, (xc, 5.55, 0), (3.3, 0.18, 3.15), arred=0.05, k=0.03)
        m.caixa(Pd, (xc, 0.35, 0), (4.0, 0.35, 3.8), arred=0.05, k=0.05)
        # painel com glifos na frente e na face de dentro
        faixa_glifos(m, Pd, (xc - 2.9, 1.0, -3.42), (1, 0, 0), (0, 1, 0), 5.8, 3.0, 0.72, rng)
        faixa_glifos(m, Pd, (xc - s * 3.62, 1.0, -2.7), (0, 0, 1), (0, 1, 0), 5.4, 3.0, 0.72, rng)
        # escaravelho de ouro em relevo no plinto
        m.elipsoide(G, (xc, 3.2, -3.45), (0.9, 0.7, 0.25), k=0.05)
        m.caixa(G, (xc, 3.2, -3.62), (0.02, 0.6, 0.1), op=SUBTRAIR)
        # pata: coxa, fêmur e tíbia de bronze subindo e curvando para dentro
        coxa = np.array([xc, 6.0, 0.0])
        joelho = np.array([s * 11.6, 15.6, -0.4])
        m.esfera(B, coxa + (0, 0.4, 0), 1.9, k=0.2)
        m.toro(G, coxa + (0, -0.2, 0), 2.0, 0.22, k=0.05)
        gomo(m, B, coxa + (0, 0.6, 0), joelho, 2.2, 1.5)
        m.esfera(B, joelho, 1.85, k=0.25)
        m.toro(G, joelho, 1.95, 0.2, rot=base_y(joelho - coxa), k=0.05)
        # tíbia de escavador: curva, achatada, dentes para fora
        pts = A.catmull([joelho, (s * 9.6, 19.8, -0.6), (s * 6.4, 23.6, -0.8), (s * 3.6, 25.6, -0.9)], 6)
        pts = [np.array(p) for p in pts]
        for i in range(len(pts) - 1):
            larg = 1.9 - 0.6 * i / (len(pts) - 1)
            gomo(m, B, pts[i], pts[i + 1], larg, 1.1, eixo_x=(0, 0, 1), nu=6)
        fora = [nz(np.cross(pts[i + 1] - pts[i], (0, 0, 1)) * s) for i in range(len(pts) - 1)]
        for i in range(len(pts) - 1):
            if fora[i][1] < 0:
                fora[i] = -fora[i]
            dentes(m, B, pts[i], pts[i + 1], fora[i] + np.array([s * 0.3, 0.2, 0]), 1, 1.5)
        # garras do tarso agarrando a esfera
        for g, dz in ((0, -1.4), (1, 1.2)):
            a = pts[-1] + np.array([0, 0.2, dz * 0.4])
            b = np.array([s * 2.8, 27.6 + g * 0.8, dz * 1.4])
            m.cone(B, a, b, 0.5, 0.18, k=0.1)
        # incrustações de lápis no fêmur
        for f in (0.35, 0.65):
            p = coxa + (joelho - coxa) * f + np.array([0, 0, -1.2])
            m.elipsoide("lapis", p, (0.55, 0.8, 0.18), rot=base_y(joelho - coxa), k=0.04)
    # a Esfera Solar
    c = np.array([0.0, 30.6, 0.0])
    r = 5.2
    esfera_cintada(m, c, r, rng, faixas=5)
    m.toro(B, c, r * 1.01, 0.32, rot=rot_euler(z=90, y=0), k=0.05)
    # disco de ouro com raios na frente
    A.sol_alado(m, G, c + np.array([0, 0, -r * 0.93]), np.array([0, 0, -1.0]), 3.0, raios=16)
    m.cilindro("lapis", c + np.array([0, 0, -r * 0.98]), 0.12, 1.5, rot=rot_euler(x=90))
    m.toro("sol", c + np.array([0, 0, -r * 1.0]), 1.85, 0.16, rot=rot_euler(x=90))
    # resplendor: lâminas de bronze e ouro irradiando atrás da esfera
    for i in range(15):
        a = math.radians(-112 + i * 16)
        d = np.array([math.sin(a), math.cos(a), 0.0])
        L = 3.4 if i % 2 == 0 else 2.2
        m.lamina(G if i % 2 == 0 else B, c + d * r * 0.92 + np.array([0, 0, 1.6]),
                 c + d * (r + L) + np.array([0, 0, 1.9]), 1.0 if i % 2 == 0 else 0.7, 0.3, (0, 0, 1), k=0.05)
    m.toro(B, c + np.array([0, 0, 1.5]), r * 1.08, 0.35, rot=rot_euler(x=90), k=0.05)
    ex = {Pd: (relevo(511), 0.3), B: (relevo(512, amp=0.008, freq=3.0), 0.2)}
    return peca(m, (-16.8, -0.1, -4.4), (16.8, 42.5, 5.2), 0.07,
                {Pd: 26000, B: 26000, G: 7000, "lapis": 1200, "sol": 600}, extra=ex)


# =============================================================================
#  TÚMULO-ESFERA (r 4, meio enterrado; porta de roda na frente -Z)
# =============================================================================
def esfera():
    m = Modelo(["pedra", "bronze", "ouro", "sol"])
    rng = np.random.default_rng(502)
    Pd, B, G = "pedra", "bronze", "ouro"
    c = np.array([0.0, 2.6, 0.0])
    r = 4.0
    esfera_cintada(m, c, r, rng, faixas=4)
    for ang in (0.0, 90.0):
        m.toro(B, c, r * 1.004, 0.2, rot=rot_euler(y=ang + 45, z=90), k=0.04)
    m.cilindro(Pd, (0, 0.2, 0), 0.4, 4.35, arred=0.1, k=0.2)
    # porta: nicho redondo, roda de pedra rolada de lado e a brasa lá dentro
    d = np.array([0.0, 2.1, -3.2])
    m.cilindro(Pd, d + (0, 0, -0.4), 1.2, 1.75, rot=rot_euler(x=90), op=SUBTRAIR, k=0.08)
    m.toro(B, d + (0, 0, -0.62), 1.8, 0.2, rot=rot_euler(x=90), k=0.04)
    m.elipsoide("sol", d + (0, -0.1, 0.7), (1.5, 1.5, 0.6))
    roda = d + np.array([1.55, -0.25, -0.95])
    m.cilindro(Pd, roda, 0.28, 1.6, arred=0.08, rot=rot_euler(x=90), k=0.03)
    m.cilindro(Pd, roda + (0, 0, -0.3), 0.06, 0.6, rot=rot_euler(x=90), op=SUBTRAIR)
    for i in range(10):
        a = i * 2 * math.pi / 10
        m.caixa(Pd, roda + np.array([math.cos(a) * 1.25, math.sin(a) * 1.25, -0.3]), (0.05, 0.22, 0.05),
                rot=rot_euler(z=math.degrees(a)), op=SUBTRAIR)
    # janelas redondas acesas
    for (ang, y) in ((60, 4.2), (-60, 4.2), (150, 3.4), (-150, 3.4)):
        u = np.array([math.sin(math.radians(ang)), 0, -math.cos(math.radians(ang))])
        p = np.array([0, y, 0]) + u * math.sqrt(r * r - (y - c[1]) ** 2) * 0.98
        m.esfera(Pd, p, 0.55, op=SUBTRAIR, k=0.05)
        m.esfera("sol", p - u * 0.3, 0.42)
    # remate: haste de bronze com a esfera de ouro
    m.cone(B, (0, 6.4, 0), (0, 7.6, 0), 0.4, 0.18, k=0.08)
    m.esfera(G, (0, 7.95, 0), 0.55)
    ex = {Pd: (relevo(521, amp=0.025, freq=1.6), 0.3)}
    return peca(m, (-4.7, -0.6, -5.0), (4.7, 8.6, 4.6), 0.045, {Pd: 9000, B: 3600, G: 500, "sol": 500}, extra=ex)


# =============================================================================
#  ESTÁTUA — escaravelho de pedra com o sol de ouro (frente -Z)
# =============================================================================
def estatua():
    m = Modelo(["pedra", "ouro", "lapis"])
    rng = np.random.default_rng(503)
    Pd, G = "pedra", "ouro"
    m.caixa(Pd, (0, 1.15, 0.2), (1.75, 1.15, 2.7), arred=0.05)
    m.caixa(Pd, (0, 2.42, 0.2), (1.9, 0.14, 2.85), arred=0.04, k=0.03)
    m.caixa(Pd, (0, 0.15, 0.2), (2.0, 0.15, 3.0), arred=0.04, k=0.03)
    for s in (-1, 1):
        faixa_glifos(m, Pd, (s * 1.76, 0.45, -2.3), (0, 0, 1), (0, 1, 0), 4.9, 1.5, 0.5, rng, prof=0.03)
    faixa_glifos(m, Pd, (-1.5, 0.45, -2.52), (1, 0, 0), (0, 1, 0), 3.0, 1.5, 0.5, rng, prof=0.03)
    # corpo: élitros, pronoto, cabeça com o clípeo denteado
    m.elipsoide(Pd, (0, 3.45, 0.85), (1.45, 0.95, 1.95))
    m.caixa(Pd, (0, 4.3, 0.85), (0.04, 0.5, 1.9), op=SUBTRAIR, k=0.02)
    for x in (-1.0, -0.62, -0.3, 0.3, 0.62, 1.0):
        ys = 3.45 + 0.95 * math.sqrt(max(0.0, 1.0 - (x / 1.45) ** 2))
        m.elipsoide(Pd, (x, ys, 0.85), (0.045, 0.06, 1.7), op=SUBTRAIR)
    m.elipsoide(Pd, (0, 3.5, -1.15), (1.35, 0.8, 0.9), k=0.2)
    m.elipsoide(Pd, (0, 3.3, -2.05), (0.9, 0.5, 0.55), k=0.15)
    for i in range(6):
        x = -0.75 + i * 0.3
        m.lamina(Pd, (x, 3.3, -2.35), (x * 1.15, 3.25, -2.75), 0.18, 0.08, (1, 0, 0), k=0.02)
    for s in (-1, 1):
        m.elipsoide("lapis", (s * 0.55, 3.45, -2.2), (0.18, 0.14, 0.12))
        # patas de trás e do meio dobradas sobre o plinto
        for (z0, z1) in ((1.6, 2.4), (0.1, 0.5)):
            a = np.array([s * 1.1, 3.0, z0])
            b = np.array([s * 1.75, 2.62, z1])
            m.cone(Pd, a, b, 0.24, 0.16, k=0.08)
            m.cone(Pd, b, b + np.array([s * 0.1, -0.05, 0.6]), 0.15, 0.08, k=0.05)
        # patas da frente erguidas segurando o sol
        a = np.array([s * 0.85, 3.1, -1.6])
        j = np.array([s * 1.25, 3.7, -2.5])
        b = np.array([s * 0.95, 4.55, -3.05])
        A.segmento(m, Pd, a, j, 0.3, 0.22, k=0.05)
        A.segmento(m, Pd, j, b, 0.26, 0.18, k=0.05)
        dentes(m, Pd, j, b, (s, 0.2, 0), 3, 0.32)
    m.esfera(G, (0, 4.75, -3.45), 1.0)
    m.toro("lapis", (0, 4.75, -3.45), 1.0, 0.1, rot=rot_euler(z=90, y=90))
    ex = {Pd: (relevo(531, amp=0.012, freq=3.0), 0.2)}
    return peca(m, (-2.1, -0.05, -4.6), (2.1, 5.9, 3.3), 0.022, {Pd: 9000, G: 1200, "lapis": 500}, extra=ex)


# =============================================================================
#  PONTE DE CONTAS (vão x de -14 a 14, topo do eixo em y = 12; frente -Z)
# =============================================================================
PONTE = {"semi": 14.0, "alt": 12.0}


def curva_ponte(x):
    return PONTE["alt"] * (1.0 - (abs(x) / PONTE["semi"]) ** 2.0)


def ponte():
    m = Modelo(["pedra", "bronze", "ouro", "lapis"])
    rng = np.random.default_rng(504)
    Pd, B, G = "pedra", "bronze", "ouro"
    semi = PONTE["semi"]
    xs = np.linspace(-semi, semi, 400)
    curva = np.array([[x, curva_ponte(x), 0.0] for x in xs])
    comp = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(curva, axis=0), axis=1))])
    # haste de bronze pelo arco
    amostra = curva[::20].tolist() + [curva[-1].tolist()]
    for i in range(len(amostra) - 1):
        m.cone(B, amostra[i], amostra[i + 1], 0.42, 0.42, k=0.05)
    # contas: raio cai dos pés (2,1) para o alto (1,45); a do meio é o sol de ouro
    L = comp[-1]
    s = 0.0
    contas = []
    while s < L * 0.5:
        f = s / (L * 0.5)
        r = 2.5 - 0.8 * f
        contas.append((s + r, r))
        s += 2 * r + 0.5
    # reparte a sobra para a última conta encostar no sol do meio
    sobra = L * 0.5 - (contas[-1][0] + contas[-1][1]) - 2.0
    contas = [(a + sobra * (i + 1) / len(contas), r) for i, (a, r) in enumerate(contas)]
    for lado in (-1, 1):
        for (a, r) in contas:
            arco = a if lado < 0 else L - a
            i = int(np.searchsorted(comp, arco))
            i = min(max(i, 1), len(curva) - 1)
            p = curva[i]
            t = nz(curva[i] - curva[i - 1])
            m.esfera(Pd, p, r)
            Rt = base_y(t)
            for dy in (-0.45, 0.0, 0.45):
                m.toro(Pd, p + t * dy * r, math.sqrt(max(r * r - (dy * r) ** 2, 0.01)), r * 0.03,
                       rot=Rt, op=SUBTRAIR)
            # colares de bronze no encontro das contas
            for sgn in (-1, 1):
                m.toro(B, p + t * sgn * r * 0.98, 0.62, 0.2, rot=Rt, k=0.05)
    # o sol de ouro no fecho, com faixa de lápis e raios
    topo = np.array([0.0, PONTE["alt"], 0.0])
    m.esfera(G, topo, 2.05)
    m.toro("lapis", topo, 2.06, 0.16, rot=rot_euler(z=90, y=90))
    A.sol_alado(m, G, topo + np.array([0, 0, -1.9]), np.array([0, 0, -1.0]), 1.2, raios=12)
    # pés: plintos de arenito com glifos
    for lado in (-1, 1):
        x = lado * semi
        m.caixa(Pd, (x, 0.9, 0), (2.8, 1.7, 2.8), arred=0.06)
        m.caixa(Pd, (x, 2.75, 0), (2.4, 0.2, 2.4), arred=0.04, k=0.03)
        faixa_glifos(m, Pd, (x - 2.2, 0.0, -2.82), (1, 0, 0), (0, 1, 0), 4.4, 2.2, 0.55, rng, prof=0.03)
    # argolas de bronze por baixo (onde se penduram sarcófagos e braseiros)
    for x in (-7.5, -2.8, 2.8, 7.5):
        y = curva_ponte(x)
        m.toro(B, (x, y - 2.0, 0), 0.45, 0.12, rot=rot_euler(x=90), k=0.03)
        m.cone(B, (x, y - 1.6, 0), (x, y - 1.0, 0), 0.14, 0.2, k=0.03)
    ex = {Pd: (relevo(541, amp=0.02, freq=1.8), 0.3)}
    return peca(m, (-17.2, -0.6, -3.1), (17.2, 15.4, 3.1), 0.045, {Pd: 16000, B: 7000, G: 3200, "lapis": 500},
                extra=ex)


# =============================================================================
#  BRASEIRO-GAIOLA pendurado (argola em y = 2,1; brasa no meio)
# =============================================================================
def incensario():
    m = Modelo(["bronze", "ouro", "sol"])
    B, G = "bronze", "ouro"
    r = 1.4
    for i in range(8):
        m.toro(B, (0, 0, 0), r, 0.07, rot=rot_euler(y=i * 22.5, x=90), k=0.02)
    for y in (-0.7, 0.0, 0.7):
        m.toro(B, (0, y, 0), math.sqrt(r * r - y * y), 0.09, k=0.02)
    m.cone(B, (0, 1.2, 0), (0, 1.75, 0), 0.6, 0.12, k=0.05)
    m.toro(B, (0, 2.05, 0), 0.32, 0.08, rot=rot_euler(x=90), k=0.02)
    m.cone(B, (0, -1.25, 0), (0, -2.3, 0), 0.45, 0.02, k=0.05)
    m.toro(G, (0, 0, 0), r * 1.02, 0.12, k=0.02)
    for i in range(6):
        a = i * math.pi / 3
        u = np.array([math.cos(a), 0, math.sin(a)])
        m.lamina(G, u * r * 1.05, u * r * 1.6, 0.22, 0.06, (0, 1, 0), k=0.01)
    m.esfera("sol", (0, -0.15, 0), 0.85)
    return peca(m, (-1.75, -2.4, -1.75), (1.75, 2.25, 1.75), 0.012, {B: 5000, G: 900, "sol": 300})


# =============================================================================
#  COLUNA DE CONTAS (obstáculo; ~12 m)
# =============================================================================
def coluna():
    m = Modelo(["pedra", "bronze", "ouro"])
    rng = np.random.default_rng(506)
    Pd, B, G = "pedra", "bronze", "ouro"
    m.caixa(Pd, (0, 0.65, 0), (1.6, 0.65, 1.6), arred=0.05)
    m.caixa(Pd, (0, 1.38, 0), (1.45, 0.1, 1.45), arred=0.03, k=0.02)
    for (o, eu) in (((-1.2, 0.15, -1.61), (1, 0, 0)), ((1.61, 0.15, -1.2), (0, 0, 1)),
                    ((1.2, 0.15, 1.61), (-1, 0, 0)), ((-1.61, 0.15, 1.2), (0, 0, -1))):
        faixa_glifos(m, Pd, o, eu, (0, 1, 0), 2.4, 1.0, 0.48, rng, prof=0.025)
    m.cone(B, (0, 1.4, 0), (0, 11.6, 0), 0.32, 0.26, k=0.03)
    y = 1.5
    for r in (1.5, 1.35, 1.2, 1.02):
        c = (0, y + r, 0)
        esfera_cintada(m, c, r, rng, faixas=3, cinta=False)
        m.toro(B, (0, y + 0.05, 0), 0.55, 0.16, k=0.03)
        y += 2 * r + 0.18
    m.toro(B, (0, y + 0.05, 0), 0.5, 0.14, k=0.03)
    m.esfera(G, (0, y + 0.62, 0), 0.6)
    ex = {Pd: (relevo(561, amp=0.015, freq=2.4), 0.25)}
    return peca(m, (-1.75, -0.05, -1.75), (1.75, y + 1.35, 1.75), 0.02, {Pd: 8000, B: 2400, G: 500}, extra=ex)


# =============================================================================
#  A ESFERA DO TRONO (fundo da arena; frente -Z; ~30 m)
# =============================================================================
def trono():
    """A Esfera do Trono: o sol que o Escaravelho-Rei rolou até o meio do
    cânion, erguida no alto por seis patas de bronze fincadas nas paredes
    (no jogo os pés ficam enterrados nas encostas). Portão de ouro com o olho
    de lápis virado para a nave, janelas acesas, coroa de chifres e um sol
    pequeno pendurado embaixo."""
    m = Modelo(["pedra", "bronze", "ouro", "lapis", "sol"])
    rng = np.random.default_rng(507)
    Pd, B, G = "pedra", "bronze", "ouro"
    c = np.array([0.0, 26.0, 0.0])
    r = 11.0
    esfera_cintada(m, c, r, rng, faixas=7, cinta=False)
    # anel equatorial de bronze, inclinado, com rebites de ouro
    R_anel = rot_euler(x=9)
    m.toro(B, c, r * 1.03, 0.85, rot=R_anel, k=0.2)
    for i in range(24):
        a = i * 2 * math.pi / 24
        p = c + R_anel @ np.array([math.cos(a) * r * 1.03, 0.0, math.sin(a) * r * 1.03])
        m.esfera(G, p + R_anel @ np.array([math.cos(a), 0, math.sin(a)]) * 0.75, 0.3)
    # seis patas longas: ombro no anel, joelho alto, pé lá embaixo nas encostas
    for i in range(6):
        a = (i + 0.5) * 2 * math.pi / 6 + math.pi / 6
        u = np.array([math.cos(a), 0, math.sin(a)])
        ombro = c + u * r * 0.92 + np.array([0, 1.5, 0])
        joelho = u * (r + 9.0) + np.array([0, c[1] + 8.5, 0])
        pe = u * (r + 17.5) + np.array([0, -0.5, 0])
        m.esfera(B, ombro, 1.8, k=0.3)
        gomo(m, B, ombro, joelho, 1.7, 1.25, eixo_x=np.cross(u, (0, 1, 0)))
        m.esfera(B, joelho, 1.5, k=0.2)
        m.toro(G, joelho, 1.55, 0.2, rot=base_y(joelho - ombro), k=0.05)
        gomo(m, B, joelho, pe, 1.4, 0.9, eixo_x=np.cross(u, (0, 1, 0)))
        dentes(m, B, joelho, pe, u + np.array([0, 0.3, 0]), 5, 1.4)
        m.cone(B, pe, pe + u * 1.6 + np.array([0, -0.3, 0]), 0.7, 0.1, k=0.1)
    # o portão do trono: disco de ouro com raios e o olho de lápis aceso
    f = np.array([0.0, 0.0, -1.0])
    p = c + f * r * 0.9 + np.array([0, -1.0, 0])
    m.cilindro(Pd, p + f * 0.6, 1.2, 5.6, rot=rot_euler(x=90), op=SUBTRAIR, k=0.3)
    m.toro(B, p + f * 1.0, 5.7, 0.55, rot=rot_euler(x=90), k=0.1)
    A.sol_alado(m, G, p + f * 0.2, f, 4.2, raios=18)
    m.cilindro("lapis", p + f * 0.5, 0.22, 2.0, rot=rot_euler(x=90))
    m.elipsoide("sol", p + f * 0.62, (1.3, 0.75, 0.25))
    m.esfera("lapis", p + f * 0.75, 0.45)
    # o sol pequeno pendurado embaixo, numa gaiola de bronze
    fundo = c - np.array([0, r * 0.97, 0])
    m.cone(B, fundo + (0, 0.6, 0), fundo - (0, 1.6, 0), 1.3, 0.45, k=0.2)
    m.toro(G, fundo - (0, 0.3, 0), 1.15, 0.18, k=0.05)
    sol_p = fundo - np.array([0, 2.9, 0])
    m.esfera("sol", sol_p, 1.15)
    for k_ in range(4):
        R = rot_euler(y=45 * k_)
        m.toro(B, sol_p, 1.35, 0.12, rot=R @ rot_euler(x=90), k=0.05)
    # janelas acesas na latitude de cima
    for i in range(10):
        a = i * 2 * math.pi / 10 + 0.3
        u = np.array([math.cos(a), 0, math.sin(a)])
        q = c + nz(u + np.array([0, 0.62, 0])) * r * 0.99
        m.esfera(Pd, q, 0.85, op=SUBTRAIR, k=0.1)
        m.esfera("sol", q - nz(q - c) * 0.45, 0.7)
    # coroa de chifres e o sol de ouro no alto
    topo = c + np.array([0, r * 0.93, 0])
    m.cilindro(B, topo + (0, 0.4, 0), 0.6, 3.4, arred=0.2, k=0.3)
    for i in range(5):
        a = math.radians(-60 + i * 30)
        d = np.array([math.sin(a) * 0.7, 1.0, -0.35 * math.cos(a)])
        pts = A.catmull([topo + (0, 0.8, 0), topo + nz(d) * 4.0 + (0, 0.8, 0),
                         topo + nz(d) * 7.0 + np.array([0, 2.6, -1.4]) * (1.0 if i == 2 else 0.6)], 6)
        for j in range(len(pts) - 1):
            m.cone(B, pts[j], pts[j + 1], 0.85 * (1 - j / 6) + 0.12, 0.85 * (1 - (j + 1) / 6) + 0.08, k=0.1)
    m.esfera(G, topo + np.array([0, 5.2, 0.8]), 2.1)
    m.toro("lapis", topo + np.array([0, 5.2, 0.8]), 2.12, 0.16, rot=rot_euler(z=90, y=90))
    ex = {Pd: (relevo(571, amp=0.04, freq=1.0), 0.45)}
    return peca(m, (-31.5, -1.2, -31.5), (31.5, 48.5, 31.5), 0.14,
                {Pd: 36000, B: 30000, G: 7000, "lapis": 1200, "sol": 1800}, extra=ex)


PECAS = {
    "portao": portao,
    "esfera": esfera,
    "estatua": estatua,
    "ponte": ponte,
    "incensario": incensario,
    "coluna": coluna,
    "trono": trono,
}


# =============================================================================
#  Cache e exportação
# =============================================================================
def _salvar_cache(nome, malhas):
    os.makedirs(CACHE, exist_ok=True)
    d = {}
    for no, mm in malhas.items():
        d[no + "|v"] = np.asarray(mm.vertices, np.float32)
        d[no + "|f"] = np.asarray(mm.faces, np.int32)
        d[no + "|n"] = np.asarray(mm.vertex_normals, np.float32)
        d[no + "|c"] = np.asarray(mm.visual.vertex_colors, np.uint8)
    np.savez_compressed(os.path.join(CACHE, nome + ".npz"), **d)


def _ler_cache(nome):
    import trimesh
    caminho = os.path.join(CACHE, nome + ".npz")
    if not os.path.exists(caminho):
        return None
    z = np.load(caminho)
    out = {}
    for chave in z.files:
        no, tipo = chave.split("|")
        out.setdefault(no, {})[tipo] = z[chave]
    malhas = {}
    for no, d in out.items():
        mm = trimesh.Trimesh(d["v"], d["f"], process=False)
        mm.vertex_normals = d["n"]
        mm.visual.vertex_colors = d["c"]
        malhas[no] = mm
    return malhas


def construir(nome, fn):
    r = dict(fn())
    m = r.pop("modelo")
    bmin, bmax, passo, alvos = r.pop("bmin"), r.pop("bmax"), r.pop("passo"), r.pop("alvos")
    res = A.malhar(m, bmin, bmax, passo, alvos, verbose=True, **r)
    return {"%s__%s" % (nome, c): mm for c, mm in res.items()}


def main():
    so = None
    saida = SAIDA
    for a in sys.argv[1:]:
        if a.startswith("--so="):
            so = a[5:].split(",")
        elif a.startswith("--saida="):
            saida = a[8:]
    todas = {}
    t0 = time.time()
    for nome, fn in PECAS.items():
        malhas = None
        if not so or nome not in so:
            malhas = _ler_cache(nome)
        if malhas is None:
            t1 = time.time()
            print(nome, flush=True)
            malhas = construir(nome, fn)
            _salvar_cache(nome, malhas)
            print("  %.1fs" % (time.time() - t1), flush=True)
        for no in sorted(malhas):
            print("    %-30s %7d tri" % (no, len(malhas[no].faces)), flush=True)
        todas.update(malhas)
    if "--sem_glb" in sys.argv:
        return
    sdf.exportar(todas, saida)
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

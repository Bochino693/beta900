"""
GALÁXIA X — VERDÂNIA: CERÁTRIA, a Colmeia Imperial da Vespa-Rainha.

Gera res://modelos3d/capital_verdania.glb, lido por ModelosCapitalVerdania
(scripts/modelos_capital_verdania.gd). Cada nó se chama "<peça>__<campo>" e
já está nas coordenadas locais da peça (cima = +Y, frente = -Z, metros da
peça; a fase aplica a escala).

A cidade-colmeia é feita do que as vespas de Verdânia sabem construir:
PAPEL de fibra mastigada (faixas empilhadas e conchas sobrepostas, como o
envoltório de um vespeiro), FAVOS de cera endurecida, células de MEL e de
larvas acesas, e espinhos/nervuras de QUITINA que a Rainha manda crescer como
armadura. A prisão da elite dos Verdanos é uma cela de ÂMBAR.

Campos (materiais):
  papel    papel de vespa (fibra em faixas, relevo próprio)
  cera     cera/resina endurecida dos favos
  mel      mel e larvas acesas (emissivo)
  quitina  espinhos, nervuras e coroas de quitina escura
  ambar    resina translúcida (paredes da cela)

Peças:
  torre0   torre-fuso de papel com sacadas de favo e coroa de espinhos (~31 m)
  torre1   colmeia-bulbo sobre um caule torcido, com terraços de favo (~27 m)
  favo     painel de favos para os paredões (MultiMesh; células abertas, com
           tampa de cera ou cheias de mel)
  arco     ponte-arco de papel e cera que cruza o cânion (vão de ~28 m)
  arco_real  arco do Portão Real, com a máscara da Rainha e o resplendor
  larvario cacho de casulos de larva pendurado (janelas acesas)
  cela     cela hexagonal de âmbar (prisão da elite; os Verdanos vêm do
           personagens_povos.glb)
  mae      a Colmeia-Mãe: o ninho colossal no coração da capital (arena)

Uso:  python capital_verdania.py [--rapido] [--so=torre0,favo] [--saida=arquivo.glb]
Sem --so refaz só o que não estiver no cache (_cache_capital_verdania/<modo>).
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_capital_verdania", "numba"))
os.environ.setdefault("NUMBA_NUM_THREADS", "2")

import numpy as np  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import (Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, UNIR, TEMP_INICIO,  # noqa: E402,F401
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR)
import mar  # noqa: E402
import arenaria as A  # noqa: E402  (malhador com relevos + dual contouring, facetado, segmento)

RAPIDO = "--rapido" in sys.argv
FATOR = 1.6 if RAPIDO else 1.0
CACHE = os.path.join(AQUI, "_cache_capital_verdania", "rapido" if RAPIDO else "final")
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "capital_verdania.glb")

DUROS = {"cera": 36, "quitina": 30, "mel": 40}
COS30 = math.cos(math.radians(30))


def nz(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-12)


def base_z(d, ref=(0.0, 1.0, 0.0)):
    """Base local->mundo com o eixo Z ao longo de d (eixo dos prismas hexagonais)."""
    z = nz(d)
    x = np.cross(np.asarray(ref, float), z)
    if np.linalg.norm(x) < 1e-6:
        x = np.cross((1.0, 0.0, 0.0), z)
    x = nz(x)
    y = np.cross(z, x)
    return np.stack([x, y, z], axis=1)


def base_xyz(x, y, z):
    return np.stack([nz(x), nz(y), nz(z)], axis=1)


def peca(m, bmin, bmax, passo, alvos, extra=None, suavizar=None, banda=1.6, **kw):
    """Parâmetros de malhagem (orçamento de triângulos real, sem divisor)."""
    ad = {c: a for c, a in DUROS.items() if c in alvos}
    d = dict(modelo=m, bmin=bmin, bmax=bmax, passo=passo * FATOR, alvos=dict(alvos),
             extra=extra or {}, suavizar=suavizar or {}, angulo_duro=ad, banda=banda)
    d.update(kw)
    return d


# =============================================================================
#  Relevos
# =============================================================================
def relevo_papel(sem):
    """Fibra do papel: camadas finas horizontais (estratos) e grão mastigado."""
    return mar.relevo_rocha(amp=0.018, freq=5.0, oit=3, sem=sem, torcer=0.2, estr=0.022, estr_freq=11.0,
                            estr_ondular=0.6, poro=0.006, poro_freq=14.0)


def relevo_cera(sem):
    return mar.relevo_rocha(amp=0.006, freq=6.0, oit=2, sem=sem, torcer=0.1)


# =============================================================================
#  Construtores
# =============================================================================
def perfil(pontos):
    """r(y) suave a partir de [(y, r), ...] (Catmull-Rom amostrado)."""
    curva = np.array(A.catmull([(y, r, 0.0) for (y, r) in pontos], 160))
    ys, rs = curva[:, 0], curva[:, 1]
    ordem = np.argsort(ys)
    ys, rs = ys[ordem], rs[ordem]
    return lambda y: float(np.interp(y, ys, rs))


def faixas_papel(m, C, raio, y0, y1, passo_banda, rng, centro=None, lobos=7, k=0.2, achatar=1.0,
                 escamas=True, bojos=4, n_escamas=None, alt_escama=None):
    """Envoltório de papel de vespa: corpo liso (cones encadeados pelo perfil),
    bojos irregulares de "obra nova" e, por cima, CONCHAS IMBRICADAS com a
    borda livre para baixo (as faixas de fibra que cada operária acrescenta
    se sobrepõem como telhas)."""
    ys = np.linspace(y0, y1, max(4, int((y1 - y0) / (passo_banda * 0.9)) + 1))
    pts = []
    for y in ys:
        cx, cz = centro(y) if centro else (0.0, 0.0)
        pts.append((np.array([cx, y, cz]), raio(y)))
    for i in range(len(pts) - 1):
        (a, ra), (b, rb) = pts[i], pts[i + 1]
        m.cone(C, a, b, ra * 0.97, rb * 0.97, k=k * 2.0)
        if achatar != 1.0:
            pass
    # bojos: acréscimos irregulares de papel (o vespeiro nunca é simétrico)
    for j in range(bojos):
        y = rng.uniform(y0 + (y1 - y0) * 0.1, y0 + (y1 - y0) * 0.85)
        cx, cz = centro(y) if centro else (0.0, 0.0)
        a = rng.uniform(0, 2 * math.pi)
        r = raio(y)
        u = np.array([math.cos(a), 0.0, math.sin(a)])
        m.elipsoide(C, np.array([cx, y, cz]) + u * r * 0.62, (r * 0.62, r * rng.uniform(0.5, 0.9), r * 0.62),
                    k=r * 0.35)
    if escamas:
        rmed = float(np.mean([r for _, r in pts]))
        n = n_escamas or max(10, int(2 * math.pi * rmed / 1.55))
        alt = alt_escama if alt_escama is not None else min(0.26, 0.05 * rmed + 0.04)
        topo = pts[-1][0]
        m.escamas(C, (topo[0] * 0.5, y1 + 0.2, topo[2] * 0.5), n, passo_banda, alt, 0.0, (y1 - y0) + 0.4,
                  float(max(r for _, r in pts) * 1.6 + (y1 - y0)), raio_disco=0.8, fase=rng.uniform(0, 1))


def nervura(m, campo, pts, r0, r1, k=0.12):
    """Nervura de quitina ao longo de uma polilinha (afinando)."""
    n = len(pts)
    for i in range(n - 1):
        ra = r0 + (r1 - r0) * i / (n - 1)
        rb = r0 + (r1 - r0) * (i + 1) / (n - 1)
        m.cone(campo, pts[i], pts[i + 1], ra, rb, k=k if i == 0 else k * 0.5)


def espinho(m, campo, base, ponta, larg, eixo_larg, k=0.08):
    """Espinho de quitina de arestas vivas."""
    m.lamina(campo, base, ponta, larg, larg * 0.55, eixo_larg, k=k)


def favo(m, origem, eu, ev, en, a, ni, nj, rng, dentro, prof, campo="cera", mel=0.15, tampa=0.25,
         parede=None, base=0.25, gotas=0):
    """Favos hexagonais na grade (eu, ev), abertos para en. dentro(u, v) diz
    se há célula ali; prof(u, v) quanto ela sobressai. Células cheias de mel
    acendem (campo "mel"); outras têm tampa de cera abaulada."""
    origem = np.asarray(origem, float)
    eu, ev, en = nz(eu), nz(ev), nz(en)
    R = base_xyz(eu, ev, en)
    Rc = a / COS30
    parede = parede if parede is not None else a * 0.16
    cel = []
    for i in range(ni):
        for j in range(nj):
            u = i * 1.5 * Rc
            v = j * 2.0 * a + (a if i % 2 else 0.0)
            if not dentro(u, v):
                continue
            p = max(0.12, prof(u, v))
            cel.append((u, v, p, origem + eu * u + ev * v))
    # 1) corpos sólidos das células (encostados: dividem as paredes)
    for (u, v, p, c) in cel:
        m.prisma_hex(campo, c + en * (p - base) * 0.5, a + parede * 0.15, (p + base) * 0.5, rot=R)
    # 2) ocos
    for (u, v, p, c) in cel:
        fundo = p * 0.22
        m.prisma_hex(campo, c + en * (fundo + (p + 0.4 - fundo) * 0.5), a - parede, (p + 0.4 - fundo) * 0.5, rot=R, op=SUBTRAIR)
    # 3) tampas de cera e mel
    for (u, v, p, c) in cel:
        s = rng.random()
        if s < mel:
            m.prisma_hex("mel", c + en * (p * 0.22 + p * 0.33), a - parede - 0.004, p * 0.33, rot=R)
        elif s < mel + tampa:
            m.elipsoide(campo, c + en * (p - 0.1), (a * 0.84, a * 0.84, a * 0.16), rot=R, k=a * 0.08)
    # 4) gotas de cera escorrendo da borda
    for g in range(gotas):
        u, v, p, c = cel[int(rng.integers(len(cel)))]
        topo = c + en * p
        L = a * rng.uniform(1.0, 2.6)
        m.cone(campo, topo - ev * a * 0.7, topo - ev * (a * 0.7 + L) + en * 0.05, a * 0.2, a * 0.05, k=a * 0.15)
    return cel


def buraco(m, C, centro_eixo, y, ang, r_corpo, raio, rng, luz=True):
    """Boca de entrada: furo com lábio de papel e brilho de larvas lá dentro."""
    u = np.array([math.cos(ang), 0.0, math.sin(ang)])
    c = np.array([centro_eixo[0], y, centro_eixo[1]]) + u * r_corpo
    R = base_z(u)
    m.elipsoide(C, c, (raio * 0.85, raio * 1.15, raio * 1.6), rot=R, op=SUBTRAIR, k=raio * 0.2)
    m.toro_eli(C, c - u * raio * 0.15, raio * 0.95, raio * 1.25, raio * 0.22, rot=R @ rot_euler(x=90), k=raio * 0.25)
    if luz:
        m.elipsoide("mel", c - u * raio * 1.1, (raio * 0.7, raio * 0.9, raio * 0.5), rot=R)


def mascara_rainha(m, c, s, rng):
    """Máscara da Vespa-Rainha em relevo (olhando para -Z): cabeça larga,
    olhos compostos acesos, ocelos, antenas enroladas, mandíbulas em gancho e
    a crista de favos na testa. c = centro da cabeça, s = altura."""
    c = np.asarray(c, float)
    Q, P, W, M = "quitina", "papel", "cera", "mel"
    m.elipsoide(Q, c, (0.62 * s, 0.5 * s, 0.36 * s), k=0.05 * s)
    m.elipsoide(Q, c + (0, -0.22 * s, -0.12 * s), (0.36 * s, 0.3 * s, 0.26 * s), k=0.08 * s)
    # sulcos da face (clípeo)
    m.caixa(Q, c + (0, -0.12 * s, -0.33 * s), (0.02 * s, 0.22 * s, 0.05 * s), op=SUBTRAIR, k=0.02 * s)
    for lado in (-1, 1):
        # olho composto em rim, aceso
        m.elipsoide(M, c + (lado * 0.38 * s, 0.03 * s, -0.17 * s), (0.2 * s, 0.34 * s, 0.17 * s),
                    rot=rot_euler(z=lado * -14, y=lado * 25), k=0.0)
        m.toro_eli(Q, c + (lado * 0.38 * s, 0.03 * s, -0.19 * s), 0.21 * s, 0.35 * s, 0.035 * s,
                   rot=rot_euler(x=90, z=lado * -14), k=0.02 * s)
        # mandíbula em gancho
        pts = [c + (lado * 0.2 * s, -0.4 * s, -0.24 * s), c + (lado * 0.28 * s, -0.6 * s, -0.36 * s),
               c + (lado * 0.12 * s, -0.78 * s, -0.42 * s), c + (lado * -0.02 * s, -0.82 * s, -0.4 * s)]
        nervura(m, Q, pts, 0.09 * s, 0.025 * s, k=0.03 * s)
        for i in range(3):
            t = 0.25 + i * 0.22
            p = pts[1] * (1 - t) + pts[2] * t
            espinho(m, Q, p, p + np.array([-lado * 0.08 * s, -0.02 * s, 0.0]), 0.03 * s, (0, 0, 1), k=0.01 * s)
        # antena enrolada para trás
        ant = [c + (lado * 0.12 * s, 0.38 * s, -0.25 * s), c + (lado * 0.3 * s, 0.75 * s, -0.3 * s),
               c + (lado * 0.62 * s, 1.0 * s, -0.12 * s), c + (lado * 0.95 * s, 0.95 * s, 0.1 * s),
               c + (lado * 1.12 * s, 0.72 * s, 0.12 * s), c + (lado * 1.05 * s, 0.55 * s, 0.02 * s)]
        nervura(m, Q, A.catmull(ant, 14), 0.06 * s, 0.03 * s, k=0.02 * s)
    for i, (x, y) in enumerate([(0.0, 0.33), (-0.1, 0.27), (0.1, 0.27)]):
        m.esfera(M, c + (x * s, y * s, -0.32 * s), 0.045 * s)
    # crista de favos e coroa de espinhos sobre a testa
    favo(m, c + (-0.4 * s, 0.4 * s, 0.0), (1, 0, 0), (0, 1, 0.25), (0, 0.25, -1), 0.07 * s, 9, 4, rng,
         lambda u, v: abs(u - 0.4 * s) + v * 0.8 < 0.5 * s, lambda u, v: 0.16 * s, mel=0.35, tampa=0.2, base=0.12 * s)
    for i in range(7):
        a = math.radians(-60 + i * 20)
        d = np.array([math.sin(a), math.cos(a), 0.15])
        espinho(m, Q, c + d * 0.45 * s, c + d * (1.1 + 0.25 * (i % 2 == 1)) * s + (0, 0.1 * s, 0), 0.07 * s, (0, 0, 1))


# =============================================================================
#  TORRE 0 — fuso de papel com sacadas de favo e coroa de espinhos
# =============================================================================
def torre0():
    m = Modelo(["papel", "cera", "mel", "quitina"])
    rng = np.random.default_rng(301)
    P, Q = "papel", "quitina"
    raio = perfil([(-3.5, 3.9), (0, 3.6), (3, 4.2), (7, 4.6), (10, 4.0), (13, 4.3), (17, 3.2), (21, 2.2), (24.5, 1.4),
                   (27.5, 0.6)])
    centro = (lambda y: (0.7 * math.sin(y * 0.11), 0.45 * math.sin(y * 0.085 + 1.0)))
    faixas_papel(m, P, raio, -3.2, 27.6, 0.95, rng, centro=centro, k=0.25, bojos=6, alt_escama=0.24)
    # contrafortes de papel abraçando o chão
    for i in range(5):
        a = i * 2 * math.pi / 5 + 0.3 + rng.uniform(-0.25, 0.25)
        u = np.array([math.cos(a), 0, math.sin(a)])
        m.cone(P, u * 2.4 + (0, 3.5, 0), u * 5.4 + (0, -3.2, 0), 1.7, 1.0, k=1.3)
    # nervuras de quitina subindo pelo fuso em espiral
    for i in range(5):
        a0 = i * 2 * math.pi / 5 + 0.5
        pts = []
        for y in np.linspace(0.5, 24.5, 18):
            a = a0 + y * 0.045
            cx, cz = centro(y)
            r = raio(y) + 0.15
            pts.append(np.array([cx + math.cos(a) * r, y, cz + math.sin(a) * r]))
        nervura(m, Q, pts, 0.24, 0.1, k=0.12)
        for y in (4.0, 11.0, 18.0):
            j = int((y - 0.5) / 24.0 * 17)
            espinho(m, Q, pts[j], pts[j] + nz(pts[j] - np.array([centro(y)[0], y, centro(y)[1]])) * 1.4 + (0, 0.5, 0), 0.2,
                    (0, 1, 0))
    # sacadas de favo (abertas para baixo, como os favos de um vespeiro)
    for (y, ang, L, W) in [(9.2, 1.3, 3.0, 3.0), (15.8, 3.7, 2.3, 2.3), (20.6, 0.2, 1.6, 1.7)]:
        cx, cz = centro(y)
        u = np.array([math.cos(ang), 0, math.sin(ang)])
        t = np.array([-math.sin(ang), 0, math.cos(ang)])
        c = np.array([cx, y, cz]) + u * (raio(y) + L * 0.35)
        m.elipsoide(P, c + (0, 0.45, 0) - u * 0.3, (W * 1.15, 0.75, L * 1.05), rot=base_xyz(t, (0, 1, 0), -u), k=0.6)
        a_c = 0.3
        o = c - t * W * 1.1 - u * L * 0.95
        favo(m, o, t, u, (0, -1, 0), a_c, int(W * 2.2 / (1.5 * a_c / COS30)) + 2, int(L * 2.2 / (2 * a_c)) + 2, rng,
             lambda uu, vv, W=W, L=L: ((uu - W * 1.1) / (W * 1.05)) ** 2 + ((vv - L * 0.95) / (L * 0.95)) ** 2 < 1.0,
             lambda uu, vv, W=W, L=L: 0.55 + 0.55 * max(0.0, 1.0 - ((uu - W * 1.1) / (W * 1.1)) ** 2 - ((vv - L) / L) ** 2),
             mel=0.22, tampa=0.3, gotas=5)
    # bocas de entrada
    for (y, ang) in [(5.0, 0.4), (12.4, 2.4), (18.6, 4.9), (3.0, 3.6), (23.0, 2.0)]:
        cx, cz = centro(y)
        buraco(m, P, (cx, cz), y, ang, raio(y) * 0.98, 0.8 if y < 15 else 0.6, rng)
    # coroa de espinhos e agulha
    cx, cz = centro(25.0)
    for i in range(8):
        a = i * 2 * math.pi / 8
        d = np.array([math.cos(a) * 0.9, 1.0, math.sin(a) * 0.9])
        b = np.array([cx, 25.0, cz]) + np.array([math.cos(a), 0, math.sin(a)]) * 1.2
        espinho(m, Q, b, b + nz(d) * (3.6 if i % 2 == 0 else 2.6), 0.38, (-math.sin(a), 0, math.cos(a)))
    cx, cz = centro(27.5)
    m.cone(Q, (cx, 26.0, cz), (cx, 31.0, cz), 0.6, 0.04, k=0.3)
    ex = {P: (relevo_papel(31), 0.3), "cera": (relevo_cera(32), 0.15)}
    return peca(m, (-8.5, -3.8, -8.5), (8.5, 31.3, 8.5), 0.085, {P: 38000, "cera": 10000, "mel": 2000, Q: 7000},
                extra=ex)


# =============================================================================
#  TORRE 1 — colmeia-bulbo sobre caule torcido, com terraços de favo
# =============================================================================
def torre1():
    m = Modelo(["papel", "cera", "mel", "quitina"])
    rng = np.random.default_rng(302)
    P, Q = "papel", "quitina"
    # caule torcido de papel (três cordões trançados)
    for i in range(3):
        pts = []
        for y in np.linspace(-3.5, 10.5, 15):
            a = i * 2 * math.pi / 3 + y * 0.32
            r = 0.75 + 0.5 * max(0.0, (1.0 - (y + 3.5) / 5.0))
            pts.append(np.array([math.cos(a) * r, y, math.sin(a) * r]))
        nervura(m, P, pts, 1.1, 0.75, k=0.45)
    for i in range(5):
        a = i * 2 * math.pi / 5 + 0.7
        u = np.array([math.cos(a), 0, math.sin(a)])
        m.cone(P, u * 0.8 + (0, 1.0, 0), u * 4.2 + (0, -3.0, 0), 0.8, 0.4, k=0.5)
    raio = perfil([(8.0, 1.3), (9.6, 3.6), (12.5, 5.6), (16.0, 6.2), (19.5, 5.2), (22.3, 3.2), (24.2, 1.3), (25.2, 0.4)])
    faixas_papel(m, P, raio, 8.4, 25.0, 0.95, rng, k=0.25, bojos=5, alt_escama=0.26)
    # terraços de favo (três sacadas em volta do bulbo)
    for (y, ang) in [(12.0, 0.4), (15.5, 2.5), (18.8, 4.6)]:
        u = np.array([math.cos(ang), 0, math.sin(ang)])
        t = np.array([-math.sin(ang), 0, math.cos(ang)])
        r = raio(y)
        c = np.array([0.0, y, 0.0]) + u * (r + 0.6)
        m.elipsoide(P, c + (0, 0.4, 0) - u * 0.3, (2.1, 0.65, 1.8), rot=base_xyz(t, (0, 1, 0), -u), k=0.6)
        a_c = 0.28
        o = c - t * 2.1 - u * 1.5
        favo(m, o, t, u, (0, -1, 0), a_c, 10, 7, rng,
             lambda uu, vv: ((uu - 2.1) / 1.95) ** 2 + ((vv - 1.5) / 1.5) ** 2 < 1.0,
             lambda uu, vv: 0.45 + 0.3 * max(0.0, 1.0 - ((uu - 2.1) / 2.0) ** 2 - ((vv - 1.5) / 1.5) ** 2),
             mel=0.25, tampa=0.25, gotas=3)
    for (y, ang) in [(13.8, 1.5), (17.2, 3.6), (20.5, 5.6), (11.0, 5.0)]:
        buraco(m, P, (0.0, 0.0), y, ang, raio(y) * 0.97, 0.62, rng)
    # cinta de quitina (anel com espinhos) e agulha
    m.toro(Q, (0, 9.4, 0), 2.9, 0.28, k=0.25)
    for i in range(9):
        a = i * 2 * math.pi / 9
        u = np.array([math.cos(a), 0, math.sin(a)])
        espinho(m, Q, u * 2.9 + (0, 9.3, 0), u * 4.5 + (0, 8.2, 0), 0.22, (-u[2], 0, u[0]))
    for i in range(6):
        a = i * 2 * math.pi / 6 + 0.3
        pts = []
        for y in np.linspace(10.0, 23.5, 10):
            r = raio(y) + 0.04
            pts.append(np.array([math.cos(a) * r, y, math.sin(a) * r]))
        nervura(m, Q, pts, 0.18, 0.08)
    m.cone(Q, (0, 23.8, 0), (0, 27.5, 0), 0.5, 0.04, k=0.25)
    ex = {P: (relevo_papel(41), 0.3), "cera": (relevo_cera(42), 0.15)}
    return peca(m, (-8.4, -3.8, -8.4), (8.4, 27.8, 8.4), 0.08, {P: 34000, "cera": 10000, "mel": 2000, Q: 5000},
                extra=ex)


# =============================================================================
#  FAVO — painel para os paredões (células para -Z)
# =============================================================================
def favo_painel():
    m = Modelo(["papel", "cera", "mel"])
    rng = np.random.default_rng(303)
    a = 0.46
    # base de papel irregular encostada no paredão
    for i in range(9):
        c = (rng.uniform(-3.4, 3.4), rng.uniform(-3.0, 3.0), 0.35)
        m.elipsoide("papel", c, (rng.uniform(1.2, 2.0), rng.uniform(1.0, 1.7), 0.42), k=0.5)

    def dentro(u, v):
        x, y = u - 4.0, v - 3.6
        r = 3.9 + 0.5 * math.sin(math.atan2(y, x) * 3.0 + 0.7)
        return x * x / 1.0 + y * y / 0.85 < r * r

    def prof(u, v):
        x, y = u - 4.0, v - 3.6
        k = max(0.0, 1.0 - (x * x + y * y) / 16.0)
        return 0.35 + 0.95 * k + 0.12 * math.sin(u * 1.7) * math.cos(v * 1.3)

    favo(m, (-4.0, -3.6, 0.15), (1, 0, 0), (0, 1, 0), (0, 0, -1), a, 12, 9, rng, dentro, prof,
         mel=0.16, tampa=0.32, gotas=7, base=0.3)
    ex = {"papel": (relevo_papel(51), 0.3), "cera": (relevo_cera(52), 0.12)}
    return peca(m, (-4.9, -4.6, -1.6), (4.9, 4.4, 0.9), 0.032, {"papel": 3000, "cera": 9000, "mel": 1500}, extra=ex)


# =============================================================================
#  ARCO — ponte-arco de papel e cera (vão x de -14 a 14, topo y ~ 11.5)
# =============================================================================
def curva_arco(semi, alt, n, expo=2.2):
    pts = []
    for i in range(n):
        x = -semi + 2 * semi * i / (n - 1)
        y = alt * (1.0 - abs(x / semi) ** expo)
        pts.append(np.array([x, y, 0.0]))
    return pts


def _dist_curva(curva, x, y):
    d = curva[:, :2] - np.array([x, y])
    return float(np.sqrt((d * d).sum(1)).min())


def arco_favo(m, semi, alt, larg, a_c, rng, prof=0.9, r_aro=0.6, mel=0.2):
    """Arco de FAVO: uma lâmina de cera de duas faces (células para -Z e +Z,
    com a parede do meio como num favo de verdade) seguindo a curva do arco,
    debruada de papel por dentro e por fora, com nervuras e espinhos de
    quitina no dorso e estalactites de cera por baixo."""
    P, Q, W = "papel", "quitina", "cera"
    curva = np.array(curva_arco(semi, alt, 400))
    meia = larg * 0.5
    x0, y0 = -semi - meia - 1.0, -2.5
    for en, z in (((0, 0, -1), 0.0), ((0, 0, 1), 0.0)):
        favo(m, (x0, y0, z), (1, 0, 0), (0, 1, 0), en, a_c,
             int((2 * semi + larg + 2.0) / (1.5 * a_c / COS30)) + 2, int((alt + larg + 3.0) / (2 * a_c)) + 2, rng,
             lambda u, v: _dist_curva(curva, x0 + u, y0 + v) < meia and y0 + v > -1.6,
             lambda u, v: prof * (0.45 + 0.55 * (1.0 - (_dist_curva(curva, x0 + u, y0 + v) / meia) ** 2)),
             mel=mel, tampa=0.22, base=0.0, gotas=0)
    # debruns de papel por dentro e por fora (e o dorso mais grosso)
    amostra = curva_arco(semi, alt, 46)
    for lado, r in ((-1, r_aro), (1, r_aro * 1.35)):
        lin = []
        for i, p in enumerate(amostra):
            j = min(max(i, 1), len(amostra) - 1)
            t = nz(amostra[j] - amostra[j - 1])
            n = np.array([-t[1], t[0], 0.0])
            lin.append(p + n * lado * meia)
        nervura(m, P, lin, r * 1.4, r, k=0.35)
        # conchas de papel ao longo do debrum
        for i in range(2, len(lin) - 2, 2):
            for zz in (-1, 1):
                m.elipsoide(P, lin[i] + (0, 0, zz * r * 0.55), (r * 1.1, r * 0.9, r * 0.6), k=r * 0.5)
        # nervura de quitina sobre o debrum, nas duas faces
        for zz in (-1, 1):
            nervura(m, Q, [q + np.array([0.0, 0.0, zz * (prof + 0.12)]) for q in lin[1:-1]], 0.16, 0.16, k=0.1)
    # espinhos no dorso
    for x in np.linspace(-semi * 0.82, semi * 0.82, 11):
        y = alt * (1.0 - abs(x / semi) ** 2.2)
        i = int(np.argmin(np.abs(curva[:, 0] - x)))
        j = min(max(i, 1), len(curva) - 1)
        t = nz(curva[j] - curva[j - 1])
        n = np.array([-t[1], t[0], 0.0])
        if n[1] < 0:
            n = -n
        b = np.array([x, y, 0.0]) + n * (meia + r_aro)
        espinho(m, Q, b, b + n * (1.4 + 0.6 * rng.random()), 0.3, (0, 0, 1))
    # estalactites de cera por baixo
    for i in range(16):
        x = rng.uniform(-semi * 0.75, semi * 0.75)
        y = alt * (1.0 - abs(x / semi) ** 2.2) - meia - r_aro * 0.6
        z = rng.uniform(-0.6, 0.6)
        L = rng.uniform(0.5, 1.3)     # curtas: o vão do arco fica livre para o voo
        m.cone(W, (x, y + 0.5, z), (x + rng.uniform(-0.1, 0.1), y - L, z), 0.24, 0.03, k=0.25)
    return curva


def arco():
    m = Modelo(["papel", "cera", "mel", "quitina"])
    rng = np.random.default_rng(304)
    P = "papel"
    semi, alt = 14.0, 11.5
    arco_favo(m, semi, alt, 4.0, 0.42, rng, prof=0.95)
    # pés de papel (raízes alargadas)
    for lado in (-1, 1):
        for i in range(3):
            dz = (i - 1) * 1.7
            m.cone(P, (lado * 13.4, 1.5, dz * 0.4), (lado * (14.8 + i * 0.3), -1.8, dz), 1.7, 0.8, k=0.7)
    ex = {P: (relevo_papel(61), 0.3), "cera": (relevo_cera(62), 0.12)}
    return peca(m, (-17.2, -2.4, -3.3), (17.2, 16.6, 3.3), 0.065, {P: 14000, "cera": 30000, "mel": 4000, "quitina": 5000},
                extra=ex)


def arco_real():
    """Arco do Portão Real: favo mais largo, com a máscara da Rainha no fecho e
    um resplendor de favos e espinhos atrás dela."""
    m = Modelo(["papel", "cera", "mel", "quitina"])
    rng = np.random.default_rng(305)
    P, Q = "papel", "quitina"
    semi, alt = 13.5, 11.0
    arco_favo(m, semi, alt, 4.6, 0.46, rng, prof=1.1, r_aro=0.75, mel=0.26)
    # resplendor: disco de favos voltado para -Z, atrás da máscara
    c = np.array([0.0, alt + 3.4, 0.4])
    favo(m, c + np.array([-4.4, -4.4, 0.0]), (1, 0, 0), (0, 1, 0), (0, 0, -1), 0.36, 18, 13, rng,
         lambda uu, vv: 2.1 ** 2 < (uu - 4.4) ** 2 + (vv - 4.4) ** 2 < 4.2 ** 2 and vv > 2.2,
         lambda uu, vv: 0.4 + 0.45 * (1.0 - abs(math.hypot(uu - 4.4, vv - 4.4) - 3.1) / 1.2),
         mel=0.3, tampa=0.2, base=0.35)
    m.elipsoide(P, c + (0, 0.6, 0.55), (4.4, 3.6, 0.7), k=0.5)
    for i in range(11):
        a = math.radians(-75 + i * 15)
        d = np.array([math.sin(a), math.cos(a), 0.0])
        espinho(m, Q, c + d * 3.9, c + d * (6.0 + 1.0 * (i % 2 == 0)), 0.34, (0, 0, 1))
    mascara_rainha(m, c + np.array([0.0, -0.5, -1.1]), 3.4, rng)
    for lado in (-1, 1):
        for i in range(3):
            dz = (i - 1) * 1.9
            m.cone(P, (lado * 12.9, 1.6, dz * 0.4), (lado * (14.5 + i * 0.3), -1.8, dz), 1.9, 0.9, k=0.7)
    ex = {P: (relevo_papel(71), 0.3), "cera": (relevo_cera(72), 0.12)}
    return peca(m, (-17.0, -2.4, -3.9), (17.0, 21.6, 3.6), 0.06, {P: 18000, "cera": 36000, "mel": 5000, Q: 14000},
                extra=ex)


# =============================================================================
#  LARVÁRIO — cacho de casulos pendurado (topo em y = 0)
# =============================================================================
def larvario():
    m = Modelo(["papel", "mel", "quitina"])
    rng = np.random.default_rng(306)
    P, Q = "papel", "quitina"
    # pecíolo e guarda-chuva de papel
    m.cone(Q, (0, 1.0, 0), (0, -0.8, 0), 0.22, 0.3, k=0.1)
    raio = perfil([(-1.9, 0.5), (-1.5, 1.6), (-1.0, 2.1), (-0.5, 1.7), (-0.1, 0.6)])
    faixas_papel(m, P, raio, -1.9, -0.1, 0.38, rng, lobos=7, k=0.12)
    casulos = []
    for i in range(7):
        a = i * 2 * math.pi / 7 + rng.uniform(-0.2, 0.2)
        rr = 1.15 if i else 0.0
        c = np.array([math.cos(a) * rr, -3.4 - rng.uniform(0.0, 1.3) - (0.6 if i == 0 else 0.0), math.sin(a) * rr])
        L = rng.uniform(1.25, 1.6)
        casulos.append((c, L))
        m.cone(P, (c[0] * 0.6, -1.7, c[2] * 0.6), c + (0, L * 0.8, 0), 0.12, 0.18, k=0.12)
        A.facetado(m, P, c, (0.5, L, 0.5), nu=6, nv=5, rot=rot_euler(y=math.degrees(a)), k=0.04)
    # janelas acesas (fenda vertical) com a larva brilhando dentro
    for (c, L) in casulos:
        d = nz(np.array([c[0], 0.0, c[2]]) + np.array([0.0, 0.0, -0.8]))
        m.caixa(P, c + d * 0.5, (0.09, L * 0.45, 0.3), rot=base_z(d), op=SUBTRAIR, k=0.03)
        m.elipsoide("mel", c + d * 0.12, (0.28, L * 0.62, 0.28))
    ex = {P: (relevo_papel(81), 0.2)}
    return peca(m, (-2.6, -6.6, -2.6), (2.6, 1.2, 2.6), 0.03, {P: 9000, "mel": 1200, Q: 600}, extra=ex)


# =============================================================================
#  CELA — prisão hexagonal de âmbar (piso em y = -2.4, gancho no alto)
# =============================================================================
def cela():
    m = Modelo(["cera", "ambar", "quitina", "papel"])
    rng = np.random.default_rng(307)
    W, AM, Q, P = "cera", "ambar", "quitina", "papel"
    ap = 2.05
    Rc = ap / COS30
    Ry = rot_euler(x=90)       # eixo do prisma (Z local) para cima
    # piso e tampo: anéis hexagonais grossos de cera com favos
    for (y, h) in [(-2.55, 0.22), (2.75, 0.24)]:
        m.prisma_hex(W, (0, y, 0), ap + 0.32, h, rot=Ry)
    m.prisma_hex(W, (0, 2.75, 0), ap - 0.35, 0.5, rot=Ry, op=SUBTRAIR)
    # seis pilares de cera nos cantos (o hexágono do prisma tem quinas em ±X)
    for i in range(6):
        a = i * math.pi / 3
        p = np.array([math.cos(a) * Rc, 0.0, math.sin(a) * Rc])
        m.cone(W, p + (0, -2.4, 0), p + (0, 2.6, 0), 0.26, 0.22, k=0.1)
        for y in np.linspace(-1.8, 2.0, 5):
            m.esfera(W, p * 1.02 + (0, y, 0), 0.24, k=0.12)
    # paredes de âmbar abauladas entre os pilares (resina que endureceu)
    for i in range(6):
        a = (i + 0.5) * math.pi / 3
        u = np.array([math.cos(a), 0.0, math.sin(a)])
        t = np.array([-math.sin(a), 0.0, math.cos(a)])
        c = u * ap * 0.98
        m.caixa(AM, c, (Rc * 0.5, 2.45, 0.07), rot=base_xyz(t, (0, 1, 0), u), k=0.0)
        m.elipsoide(AM, c + u * 0.02, (Rc * 0.47, 2.3, 0.18), rot=base_xyz(t, (0, 1, 0), u), k=0.08)
        # escorridos de resina descendo pela parede
        for j in range(2):
            x = rng.uniform(-0.6, 0.6)
            p0 = c + t * x + u * 0.12 + (0, 2.1, 0)
            m.cone(AM, p0, p0 + (0, -rng.uniform(1.0, 2.6), 0) + u * 0.04, 0.09, 0.05, k=0.08)
    # tampa de papel em cúpula e o gancho de quitina
    raio = perfil([(2.95, 2.3), (3.4, 2.0), (3.9, 1.2), (4.2, 0.4)])
    faixas_papel(m, P, raio, 2.95, 4.2, 0.36, rng, lobos=7, k=0.12)
    nervura(m, Q, [np.array(p, float) for p in [(0, 4.0, 0), (0, 5.0, 0), (0.25, 5.7, 0.0), (0.7, 5.8, 0.0),
                                                 (0.95, 5.45, 0.0)]], 0.18, 0.1, k=0.1)
    for i in range(6):
        a = i * math.pi / 3 + 0.5
        u = np.array([math.cos(a), 0, math.sin(a)])
        espinho(m, Q, u * 2.1 + (0, 3.05, 0), u * 2.9 + (0, 3.8, 0), 0.2, (-u[2], 0, u[0]))
    # favo no tampo (a cela é uma célula de um favo gigante)
    ex = {W: (relevo_cera(91), 0.12), P: (relevo_papel(92), 0.2)}
    return peca(m, (-2.75, -2.95, -2.75), (2.75, 6.2, 2.75), 0.026, {W: 7000, AM: 2400, Q: 1200, P: 3000},
                extra=ex)


# =============================================================================
#  MÃE — a Colmeia-Mãe (frente = -Z, base em y = 0; ~48 m de altura)
# =============================================================================
def mae():
    """Colmeia-Mãe em três andares de papel ("bulbos") separados por cinturas
    onde se abrem grandes PRATOS DE FAVO horizontais, com as células viradas
    para baixo — o palácio é um vespeiro virado do avesso, mostrando os favos
    que deveriam estar escondidos dentro dele."""
    m = Modelo(["papel", "cera", "mel", "quitina"])
    rng = np.random.default_rng(308)
    P, Q = "papel", "quitina"
    raio = perfil([(-5, 11.5), (0, 12.0), (5, 13.8), (10, 13.0), (14.5, 8.2), (16.5, 7.6), (19, 10.4),
                   (24, 10.6), (28.5, 6.4), (30.5, 5.6), (33, 7.4), (36.5, 6.6), (39.5, 3.4), (42, 1.2)])
    centro = (lambda y: (0.5 * math.sin(y * 0.07), 0.4 * math.sin(y * 0.05 + 0.6)))
    faixas_papel(m, P, raio, -4.5, 42.0, 1.6, rng, centro=centro, bojos=7, k=0.45, alt_escama=0.3)
    # contrafortes: lâminas largas de papel que descem como raízes tabulares
    for i in range(6):
        a = i * 2 * math.pi / 6 + 0.25
        u = np.array([math.cos(a), 0, math.sin(a)])
        t = np.array([-math.sin(a), 0, math.cos(a)])
        for j in range(3):
            f = j / 2.0
            p = u * (11.0 + 4.0 * f) + np.array([0, 4.0 - 7.5 * f, 0])
            m.elipsoide(P, p, (3.4 - f * 0.8, 4.6 - f * 1.2, 1.1), rot=base_xyz(u, (0, 1, 0), t), k=1.2)
    # pratos de favo nas cinturas
    for (yc, R, rin, a_c) in [(15.2, 17.5, 7.0, 0.95), (29.6, 12.5, 5.2, 0.8)]:
        cx, cz = centro(yc)
        c = np.array([cx, yc, cz])
        m.elipsoide(P, c + (0, 0.5, 0), (R * 0.97, 1.0, R * 0.97), k=1.0)
        m.toro_eli(P, c + (0, 0.1, 0), R * 0.97, R * 0.97, 0.75, k=0.6)
        o = c + np.array([-R, -0.1, -R])
        ni = int(2 * R / (1.5 * a_c / COS30)) + 2
        nj = int(2 * R / (2 * a_c)) + 2
        favo(m, o, (1, 0, 0), (0, 0, 1), (0, -1, 0), a_c, ni, nj, rng,
             lambda u1, v1, R=R, rin=rin: rin ** 2 < (u1 - R) ** 2 + (v1 - R) ** 2 < (R * 0.93) ** 2,
             lambda u1, v1, R=R: 0.7 + 1.1 * (1.0 - math.hypot(u1 - R, v1 - R) / R),
             mel=0.3, tampa=0.3, base=0.3, gotas=10)
        # espinhos na borda do prato
        n_esp = int(R * 1.3)
        for i in range(n_esp):
            a = i * 2 * math.pi / n_esp + 0.13
            u = np.array([math.cos(a), 0, math.sin(a)])
            b = c + u * (R * 0.93) + (0, 0.4, 0)
            espinho(m, Q, b, b + nz(u + np.array([0, 0.35, 0])) * 2.6, 0.5, (-u[2], 0, u[0]))
    # o portal real (câmara da Rainha), voltado para -Z
    yb = 6.0
    u = np.array([0.0, 0.0, -1.0])
    c = np.array([centro(yb)[0], yb, centro(yb)[1]]) + u * raio(yb) * 0.95
    m.elipsoide(P, c, (4.2, 5.4, 5.0), op=SUBTRAIR, k=0.8)
    m.toro_eli(P, c + u * 0.4, 4.5, 5.7, 0.9, rot=rot_euler(x=90), k=0.9)
    m.elipsoide("mel", c - u * 3.2, (3.9, 5.0, 1.6))
    for i in range(13):
        a = math.radians(-160 + i * 26.7)
        d = np.array([math.cos(a) * 4.7, math.sin(a) * 5.9, 0.0])
        b = c + d + u * 0.6
        espinho(m, Q, b, b + nz(d) * 2.4 + u * 1.8, 0.55, (0, 0, 1))
    # bocas menores acesas
    for (y, ang) in [(21, 1.2), (24, 2.8), (20, 0.2), (8, 4.4), (22, 5.6), (34, 4.0), (9, 0.9), (35, 1.9)]:
        cx, cz = centro(y)
        buraco(m, P, (cx, cz), y, ang, raio(y) * 0.96, 1.3, rng)
    # nervuras-meridianos por andar
    for (y0, y1, n, r0) in [(0.5, 13.0, 8, 0.5), (17.0, 27.5, 7, 0.4), (31.0, 39.0, 6, 0.32)]:
        for i in range(n):
            a0 = i * 2 * math.pi / n + 0.4 + y0
            pts = []
            for y in np.linspace(y0, y1, 12):
                a = a0 + y * 0.025
                cx, cz = centro(y)
                r = raio(y) + 0.1
                pts.append(np.array([cx + math.cos(a) * r, y, cz + math.sin(a) * r]))
            nervura(m, Q, pts, r0, r0 * 0.5, k=0.3)
    # coroa
    cx, cz = centro(39)
    for i in range(9):
        a = i * 2 * math.pi / 9
        d = np.array([math.cos(a) * 0.9, 1.0, math.sin(a) * 0.9])
        b = np.array([cx, 38.5, cz]) + np.array([math.cos(a), 0, math.sin(a)]) * 3.0
        espinho(m, Q, b, b + nz(d) * 6.0, 0.8, (-math.sin(a), 0, math.cos(a)))
    m.cone(Q, (cx, 40.5, cz), (cx, 50.0, cz), 1.3, 0.08, k=0.6)
    ex = {P: (mar.relevo_rocha(amp=0.05, freq=1.6, oit=3, sem=99, torcer=0.2, estr=0.06, estr_freq=4.0,
                               estr_ondular=0.6), 0.5), "cera": (relevo_cera(98), 0.2)}
    return peca(m, (-21.5, -5.5, -21.5), (21.5, 50.5, 21.5), 0.17, {P: 60000, "cera": 26000, "mel": 5000, Q: 12000},
                extra=ex)


PECAS = {
    "torre0": torre0,
    "torre1": torre1,
    "favo": favo_painel,
    "arco": arco,
    "arco_real": arco_real,
    "larvario": larvario,
    "cela": cela,
    "mae": mae,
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

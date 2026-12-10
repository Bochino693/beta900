"""
GALÁXIA X — HIEMÁLIA, a capital de Bórea em Glacialis (o palácio-fortaleza
da Serpente do Inverno).

Gera res://modelos3d/capital_glacialis.glb, lido por ModelosCapitalGlacialis
(scripts/modelos_capital_glacialis.gd). Cada nó se chama "<peça>__<campo>" e
já está nas coordenadas da peça, em METROS (escala do jogo). Campos:

  gelo      cantaria de gelo azul (as juntas dos blocos vêm do shader)
  prata     prata fosca dos Glaciais escravizados (frisos, grades, emblemas)
  cristal   cristal de gelo aceso (seteiras, lanternas, coroas, pontas)
  escuro    ferro escuro (grades, argolas)
  tecido    estandartes congelados

Peças (as mesmas medidas da capital de Ígnea, para a mesma planta):
  cais        cais do canal (25 m em Z; face em +X, topo y=6)
  muralha     pano de muralha (30 m em Z; frente +X)
  torre       torre em espiral (o corpo da serpente enrolado no fuste)
  arco        portal: arco ogival com leque de lâminas de cristal (vão 40 m)
  ponte       ponte de gelo sobre o canal (68 m em X)
  lampadario  pilar de prata com cacho de cristais acesos (9 m)
  casa0/1     casas de gelo dos Glaciais (sextavada / torre-casa)
  trono       Paço de Bórea (torre de menagem em espiral, rosácea de cristal)
  estandarte  estandarte congelado (origem no topo da haste)
  gaiola      gaiola de cristal da elite (raio ~1.9 m, chão em y=-2.05)
  pedestal    pedestal da coluna-serpente (topo em y=8)

Arquitetura própria: o motivo é a SERPENTE ENROLADA — fustes torcidos em
gomos, rampas helicoidais que sobem as torres como o corpo de Bórea, o selo
da espiral (uma serpente em caracol com olho de cristal), merlões-lanceta
como presas de gelo, leques de lâminas de geada nos arcos e franjas de
pingentes sob as cornijas. Nada de formas cruas: tudo talhado, relevo de
gelo lascado e oclusão gravada nas cores dos vértices.

Uso:  NUMBA_NUM_THREADS=2 python capital_glacialis.py [--rapido] [--so=cais,torre] [--tudo]
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
RAPIDO = "--rapido" in sys.argv
CACHE = os.path.join(AQUI, "_cache_capital_glacialis", "rapido" if RAPIDO else "final")
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_capital_glacialis", "numba"))
os.environ.setdefault("NUMBA_NUM_THREADS", "2")

import numpy as np  # noqa: E402
import trimesh  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import (Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, UNIR, TEMP_INICIO,  # noqa: E402,F401
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR)
import ignea  # noqa: E402  (malhador com relevos e redução por orçamento)
from ignea import malhar, unit, reduzir_malha  # noqa: E402
import glacialis  # noqa: E402  (relevo de gelo, lanças e pingentes facetados)
from glacialis import lanca, prisma_conico, pingente, relevo_gelo  # noqa: E402
from capital_ignea import chanfrado, octo, pontudo  # noqa: E402  (ferramentas de cantaria)

FATOR = 1.8 if RAPIDO else 1.0
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "capital_glacialis.glb")
G, S, C, E, T = "gelo", "prata", "cristal", "escuro", "tecido"
CAMPOS = [G, S, C, E, T]
DUROS = {G: 30, S: 38, C: 24, E: 38, T: 60}


def ps(p):
    return p * FATOR


def peca(m, bmin, bmax, passo, alvos, **kw):
    d = dict(modelo=m, bmin=bmin, bmax=bmax, passo=ps(passo), alvos=alvos)
    d.update(kw)
    return d


def rel_gelo(**kw):
    d = dict(amp=0.035, freq=0.45, oit=3, sem=31, conchas=0.05, conchas_freq=0.32, fendas=0.018, fendas_freq=0.28)
    d.update(kw)
    return (relevo_gelo(**d), 0.3)


# =============================================================================
#  Ornamentos de Hiemália
# =============================================================================
def cristal(m, campo, base, eixo, r, comp, ponta=None, sem=0, enterrar=None):
    """Cristal sextavado regular (prisma + pirâmide), arestas vivas."""
    return lanca(m, campo, base, eixo, r, comp, lados=6, ponta=ponta if ponta is not None else r * 2.2,
                 gira=0.0, bisel=0.0, irreg=0.0, enterrar=r * 0.8 if enterrar is None else enterrar, sem=abs(int(sem)) % 100003)


def lanceta(m, c, larg, alt, prof, eixo_x=(1, 0, 0), sem=0):
    """Merlão-lanceta: bloco chanfrado com seteira de cristal e uma presa de
    gelo sextavada em cima, presa por um colar de prata."""
    c = np.asarray(c, float)
    ex = unit(eixo_x)
    ez = np.cross(ex, (0, 1, 0))
    R = np.stack([ex, np.array([0, 1.0, 0]), ez], axis=1)
    hb = alt * 0.42
    chanfrado(m, G, c + np.array([0, hb * 0.5, 0]), (larg * 0.5, hb * 0.5, prof * 0.5), ch=0.1, rot=R)
    m.caixa(G, c + np.array([0, hb * 0.5, 0]), (0.07, hb * 0.32, prof), rot=R, op=SUBTRAIR)
    m.caixa(C, c + np.array([0, hb * 0.5, 0]), (0.05, hb * 0.3, prof * 0.25), rot=R)
    m.caixa(S, c + np.array([0, hb + 0.06, 0]), (larg * 0.5 + 0.04, 0.09, prof * 0.5 + 0.04), rot=R)
    lanca(m, G, c + np.array([0, hb + 0.1, 0]), (0, 1, 0), min(larg, prof) * 0.42, alt - hb, lados=6,
          ponta=(alt - hb) * 0.62, gira=0.0, bisel=0.0, irreg=0.0, enterrar=0.3, sem=abs(int(sem)) % 100003)


def franja(m, campo, a, b, y, n, comp, r0, sem):
    """Fileira de pingentes pendendo de y entre a e b (x, z)."""
    rng = np.random.default_rng(sem)
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    for i in range(n):
        t = (i + rng.uniform(0.25, 0.75)) / n
        p = a + (b - a) * t
        pingente(m, campo, (p[0], y, p[2]), comp * rng.uniform(0.45, 1.15), r0 * rng.uniform(0.75, 1.2), rng, ramos=0.2)


def espiral_borea(m, c, raio, esp, frente=(0, 0, 1), laminas=True):
    """Selo de Bórea: disco de prata com a serpente enrolada em caracol (duas
    voltas), olho de cristal no centro e lâminas de geada em volta."""
    c = np.asarray(c, float)
    fz = unit(frente)
    R = base_y(fz, (1, 0, 0) if abs(fz[0]) < 0.9 else (0, 0, 1))
    m.cilindro(S, c, esp * 0.5, raio * 0.92, rot=R)
    m.toro(S, c + fz * esp * 0.45, raio * 0.9, esp * 0.2, rot=R)
    ex = unit(np.cross((0, 1, 0), fz)) if abs(fz[1]) < 0.9 else np.array([1.0, 0, 0])
    ey = np.cross(fz, ex)
    n = 28
    ant = None
    for i in range(n + 1):
        t = i / n
        a = t * 4.0 * math.pi
        rr = raio * (0.74 - 0.56 * t)
        p = c + fz * esp * 0.55 + (ex * math.cos(a) + ey * math.sin(a)) * rr
        if ant is not None:
            rc = raio * (0.11 - 0.05 * t)
            m.cone(S, ant, p, rc, rc)
        ant = p
    m.octaedro(C, c + fz * esp * 0.75, raio * 0.17, rot=R)
    if laminas:
        for j in range(8):
            a = j * math.pi / 4 + math.pi / 8
            d = ex * math.cos(a) + ey * math.sin(a)
            b = c + d * raio * 0.88
            pontudo(m, C if j % 2 == 0 else S, b, b + d * raio * (0.6 if j % 2 == 0 else 0.4), raio * 0.17, esp * 0.45, np.cross(fz, d))


def rampa_helice(m, r0, y0, y1, voltas, larg, esp, n, giro0=0.0, borda=True):
    """Rampa helicoidal (o corpo da serpente subindo a torre)."""
    for k in range(n):
        t0, t1 = k / n, (k + 1) / n
        a0 = giro0 + t0 * voltas * 2 * math.pi
        a1 = giro0 + t1 * voltas * 2 * math.pi
        p0 = np.array([math.cos(a0) * r0, y0 + (y1 - y0) * t0, math.sin(a0) * r0])
        p1 = np.array([math.cos(a1) * r0, y0 + (y1 - y0) * t1, math.sin(a1) * r0])
        mid = (p0 + p1) * 0.5
        tg = unit(p1 - p0)
        rad = unit(np.array([mid[0], 0.0, mid[2]]))
        up = np.cross(tg, rad)
        Rb = np.stack([rad, up, tg], axis=1)
        L = np.linalg.norm(p1 - p0) * 0.5 + 0.06
        m.caixa(G, mid, (larg * 0.5, esp * 0.5, L), rot=Rb)
        if borda:
            m.caixa(S, mid + rad * (larg * 0.5 + 0.05), (0.08, esp * 0.5 + 0.12, L), rot=Rb)
            if k % 2 == 0:
                # escamas: placas de cristal no dorso
                pontudo(m, C, mid + up * esp * 0.4 + rad * larg * 0.1, mid + up * (esp * 0.4 + 0.7) + rad * larg * 0.2,
                        0.38, 0.22, tg)


REL = rel_gelo()


# =============================================================================
#  CAIS (25 m em Z). Face do canal em +X (borda em x=0); chão da cidade em
#  y=5, topo da capa em y=6, fundo em y=-10.
# =============================================================================
def cais():
    m = Modelo(CAMPOS)
    L = 12.5
    m.caixa(G, (-3.0, -2.5, 0), (6.0, 7.5, L), op=TEMP_INICIO)
    m.plano(G, unit((15.0, 2.0, 0)), (0.0, 5.0, 0), op=TEMP_INTERSECTAR)
    m.gravar(G)
    chanfrado(m, G, (1.45, -2.7, 0), (1.25, 0.85, L + 0.02), ch=0.3)
    chanfrado(m, G, (-3.2, 5.55, 0), (4.1, 0.5, L + 0.02), ch=0.14)
    chanfrado(m, G, (0.55, 5.1, 0), (0.45, 0.3, L + 0.02), ch=0.1)
    m.caixa(S, (0.98, 5.55, 0), (0.1, 0.18, L + 0.02))
    for i in range(4):
        z = -L + 3.125 + 6.25 * i
        prisma_conico(m, G, (1.25, -3.2, z), (0.75, 5.0, z), 1.15, 0.8, lados=6, gira=0.0)
        cristal(m, C, (0.75, 5.0, z), (0.12, 1.0, 0.0), 0.42, 1.6, ponta=0.9, sem=i + 3)
    for i in range(3):
        z = -L + 6.25 * (i + 1)
        m.toro(E, (0.32, 2.2, z), 0.55, 0.11, rot=rot_euler(x=90, y=90))
        chanfrado(m, S, (0.15, 2.85, z), (0.18, 0.18, 0.3), ch=0.05)
    franja(m, G, (0.85, 0, -L + 0.8), (0.85, 0, L - 0.8), 5.0, 12, 1.5, 0.14, sem=5)
    m.plano(G, (0, -1, 0), (0, -9.9, 0), op=INTERSECTAR)
    alvos = {G: 8000, S: 900, C: 700, E: 500}
    return peca(m, (-9.4, -10.3, -L - 0.3), (3.4, 6.4, L + 0.3), 0.1, alvos, extra={G: REL}, duros=DUROS)


# =============================================================================
#  MURALHA (30 m em Z, frente +X): talude, cordão com prata, meias-colunas
#  sextavadas com pontas de cristal, seteiras-lanceta acesas, o selo da
#  espiral, franja de pingentes sob o parapeito e merlões-lanceta.
# =============================================================================
def muralha():
    m = Modelo(CAMPOS)
    L = 15.0
    m.caixa(G, (0, 3.0, 0), (5.2, 3.0, L), op=TEMP_INICIO)
    for s in (-1, 1):
        m.plano(G, unit((s * 6.0, 1.2, 0)), (s * 5.2, 0.0, 0), op=TEMP_INTERSECTAR)
    m.gravar(G)
    chanfrado(m, G, (0, 6.2, 0), (4.35, 0.32, L + 0.02), ch=0.12)
    m.caixa(G, (0, 14.0, 0), (3.6, 8.0, L))
    chanfrado(m, G, (0, 12.4, 0), (3.95, 0.32, L + 0.02), ch=0.12)
    m.caixa(S, (3.98, 12.4, 0), (0.05, 0.12, L))
    for z in (-10.0, 0.0, 10.0):
        prisma_conico(m, G, (3.75, 0.5, z), (3.75, 19.6, z), 1.2, 0.95, lados=6, gira=math.pi / 6)
        cristal(m, C, (3.85, 19.4, z), (0.1, 1.0, 0.0), 0.62, 2.4, ponta=1.4, sem=int(z) + 20)
    for z in (-5.0, 5.0):
        m.caixa(G, (3.6, 15.0, z), (0.6, 2.6, 0.34), op=SUBTRAIR)
        m.caixa(G, (3.6, 17.6, z), (0.6, 0.48, 0.48), rot=rot_euler(x=45), op=SUBTRAIR)
        m.caixa(C, (3.02, 15.4, z), (0.12, 2.9, 0.32))
        m.caixa(S, (3.66, 12.3 + 0.0, z), (0.1, 0.2, 0.55))
    espiral_borea(m, (3.65, 15.6, 0.0), 1.8, 0.45, frente=(1, 0, 0))
    for i in range(12):
        z = -L + 1.25 + 2.5 * i
        for j, (dx, dy) in enumerate(((0.45, 0.42), (0.95, 0.38), (1.45, 0.36))):
            chanfrado(m, G, (3.6 + dx * 0.5, 20.5 + j * 0.72, z), (dx * 0.5 + 0.05, dy, 0.42), ch=0.06)
    m.caixa(G, (4.25, 23.9, 0), (0.75, 1.75, L))
    m.caixa(G, (4.25, 22.25, 0), (0.62, 0.3, L - 0.3), op=SUBTRAIR)
    chanfrado(m, G, (4.25, 25.6, 0), (0.85, 0.12, L + 0.01), ch=0.04)
    m.caixa(S, (5.06, 24.6, 0), (0.05, 0.1, L))
    franja(m, G, (4.95, 0, -L + 0.5), (4.95, 0, L - 0.5), 22.15, 16, 1.9, 0.16, sem=11)
    for i in range(6):
        z = -L + 2.5 + 5.0 * i
        lanceta(m, (4.25, 25.7, z), 1.9, 4.6, 1.4, eixo_x=(0, 0, 1), sem=40 + i)
    m.caixa(G, (-3.2, 23.0, 0), (0.42, 1.0, L))
    for i in range(10):
        z = -L + 1.5 + 3.0 * i
        m.caixa(G, (-3.2, 23.9, z), (0.5, 0.55, 0.55), op=SUBTRAIR)
    m.plano(G, (0, -1, 0), (0, -0.4, 0), op=INTERSECTAR)
    alvos = {G: 12000, S: 1600, C: 1600, E: 100}
    return peca(m, (-5.8, -0.5, -L - 0.3), (6.6, 31.5, L + 0.3), 0.12, alvos, extra={G: REL}, duros=DUROS)


# =============================================================================
#  TORRE EM ESPIRAL: fuste octogonal de tambores torcidos, a rampa-serpente
#  subindo duas voltas e meia (cabeça de cristal no alto), janelas-lanceta,
#  coroa com franja de pingentes, merlões-lanceta e o pináculo de cristal.
#  Plataforma em y=40.4 (torreta entre o pináculo e o parapeito).
# =============================================================================
def torre():
    m = Modelo(CAMPOS)
    octo(m, G, (0, 0, 0), 8.6, 7.0, -0.5, 10.0)
    octo(m, G, (0, 0, 0), 7.35, 7.35, 9.6, 10.7)
    y = 10.0
    i = 0
    while y < 36.6:
        y1 = min(y + 2.4, 36.8)
        octo(m, G, (0, 0, 0), 6.55, 6.5, y, y1 + 0.02, giro=7.5 * i)
        y = y1
        i += 1
    # janelas-lanceta acesas
    for k in range(4):
        a = math.radians(90.0 * k + 45.0)
        d = np.array([math.cos(a), 0, math.sin(a)])
        Rr = rot_euler(y=-math.degrees(a))
        for yy in (19.0, 31.0):
            m.caixa(G, d * 6.4 + np.array([0, yy, 0]), (0.8, 1.9, 0.42), rot=Rr, op=SUBTRAIR)
            m.caixa(G, d * 6.4 + np.array([0, yy + 1.9, 0]), (0.8, 0.6, 0.6), rot=Rr @ rot_euler(x=45), op=SUBTRAIR)
            m.caixa(C, d * 5.9 + np.array([0, yy + 0.2, 0]), (0.14, 2.3, 0.38), rot=Rr)
    # a serpente: rampa helicoidal com dorso de cristal e cabeça no alto
    rampa_helice(m, 7.0, 11.0, 35.5, 2.5, 1.7, 0.5, 70)
    topo_a = 2.5 * 2 * math.pi
    pc = np.array([math.cos(topo_a) * 7.0, 35.7, math.sin(topo_a) * 7.0])
    tg = unit(np.array([-math.sin(topo_a), 0.18, math.cos(topo_a)]))
    cristal(m, C, pc, tg, 0.55, 2.2, ponta=1.4, sem=91)
    pontudo(m, S, pc + np.array([0, 0.3, 0]), pc + tg * 1.6 + np.array([0, 0.9, 0]), 0.3, 0.2, (0, 1, 0))
    # coroa: mísulas, franja de pingentes, parapeito e merlões-lanceta
    octo(m, G, (0, 0, 0), 6.5, 7.9, 36.6, 38.6)
    octo(m, G, (0, 0, 0), 7.9, 7.9, 38.6, 40.4)
    octo(m, S, (0, 0, 0), 8.0, 8.0, 38.5, 38.75)
    meio = 7.9 * math.tan(math.radians(22.5))
    for k in range(8):
        a = math.radians(45.0 * k)
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.cross(d, (0, 1, 0))
        Rr = rot_euler(y=-math.degrees(a))
        m.caixa(G, d * 7.45 + np.array([0, 41.1, 0]), (0.45, 0.75, meio + 0.18), rot=Rr)
        chanfrado(m, G, d * 7.45 + np.array([0, 41.9, 0]), (0.55, 0.1, meio + 0.25), ch=0.04, rot=Rr)
        lanceta(m, d * 7.45 + np.array([0, 42.0, 0]), 2.0, 4.6, 0.9, eixo_x=t, sem=60 + k)
        franja(m, G, d * 7.95 + t * (meio - 0.4), d * 7.95 - t * (meio - 0.4), 36.7, 3, 1.6, 0.18, sem=70 + k)
    # pináculo de cristal no centro
    octo(m, G, (0, 0, 0), 3.0, 2.4, 40.2, 45.8)
    octo(m, S, (0, 0, 0), 2.7, 2.7, 45.6, 46.2)
    cristal(m, C, (0, 45.8, 0), (0, 1, 0), 1.75, 15.0, ponta=6.5, sem=77, enterrar=0.5)
    for k in range(4):
        a = math.radians(90.0 * k + 45.0)
        d = np.array([math.cos(a), 0, math.sin(a)])
        cristal(m, C, d * 1.9 + np.array([0, 45.9, 0]), unit(d * 0.35 + np.array([0, 1.0, 0])), 0.6, 4.5, ponta=2.2, sem=80 + k)
    alvos = {G: 14000, S: 1800, C: 2600, E: 100}
    return peca(m, (-9.2, -0.6, -9.2), (9.2, 62.0, 9.2), 0.12, alvos, extra={G: REL}, duros=DUROS)


# =============================================================================
#  ARCO — portal: pilares com talude e meias-colunas sextavadas, arco ogival
#  (vão de 40 m, nascença em y=24, fecho em ~48.5) com um leque de lâminas de
#  cristal no extradorso, o selo da espiral no fecho, grade de prata com
#  pontas de gelo recolhida, nichos com lanternas de cristal, ático com
#  merlões-lanceta e franja de pingentes. Vão em X; espessura em Z.
# =============================================================================
def arco():
    m = Modelo(CAMPOS)
    Z = 7.0
    c_, R_ = 5.0, 25.0
    YN = 24.0
    rotz = rot_euler(x=90)
    for s in (-1, 1):
        m.caixa(G, (s * 25.5, 27.0, 0), (5.5, 27.0, Z))
        m.caixa(G, (s * 25.5, 3.5, 0), (6.8, 3.5, Z + 1.2), op=TEMP_INICIO)
        m.plano(G, unit((s * 7.0, 1.3, 0)), (s * 32.3, 0, 0), op=TEMP_INTERSECTAR)
        m.plano(G, unit((-s * 7.0, 1.3, 0)), (s * 18.7, 0, 0), op=TEMP_INTERSECTAR)
        for sz in (-1, 1):
            m.plano(G, unit((0, 1.3, sz * 7.0)), (0, 0, sz * (Z + 1.2)), op=TEMP_INTERSECTAR)
        m.gravar(G)
        chanfrado(m, G, (s * 25.5, 7.2, 0), (6.0, 0.4, Z + 0.45), ch=0.15)
    for cc in (-c_, c_):
        m.caixa(G, (0, 40.0, 0), (20.5, 16.0, Z), op=TEMP_INICIO)
        m.cilindro(G, (cc, YN, 0), Z + 1.0, R_, rot=rotz, op=TEMP_SUBTRAIR)
        m.gravar(G)
    # arquivolta lisa e leque de lâminas de cristal (alternando curtas/longas)
    for cc in (-c_, c_):
        m.cilindro(G, (-cc, YN, 0), Z + 0.6, R_ + 2.2, rot=rotz, op=TEMP_INICIO)
        m.cilindro(G, (cc, YN, 0), Z + 0.6, R_ + 2.2, rot=rotz, op=TEMP_INTERSECTAR)
        m.cilindro(G, (cc, YN, 0), Z + 2.0, R_, rot=rotz, op=TEMP_SUBTRAIR)
        m.plano(G, (0, -1, 0), (0, YN, 0), op=TEMP_INTERSECTAR)
        m.gravar(G)
    for lado in (-1, 1):
        cc = -lado * c_
        for i in range(1, 16):
            ang = math.radians(90.0 - i * 4.9)
            d = np.array([lado * math.cos(ang), math.sin(ang), 0])
            p = np.array([cc, YN, 0]) + d * (R_ + 1.6)
            if p[1] < YN + 0.5 or abs(p[0]) < 1.6:
                continue
            comp = 3.6 if i % 2 == 0 else 2.2
            for sz in (-1, 1):
                b = p + np.array([0, 0, sz * (Z + 0.2)])
                pontudo(m, C if i % 2 == 0 else G, b, b + d * comp, 0.9 if i % 2 == 0 else 0.7, 0.55, np.array([0, 0, 1.0]))
    # impostas e colunelos de cristal no intradorso
    for s in (-1, 1):
        chanfrado(m, G, (s * 20.6, YN - 0.4, 0), (1.4, 0.7, Z + 1.3), ch=0.2)
        m.caixa(S, (s * 20.6, YN + 0.35, 0), (1.45, 0.1, Z + 1.35))
        for sz in (-1, 1):
            m.caixa(G, (s * 20.0, 12.0, sz * (Z - 0.2)), (0.9, 12.0, 0.9), op=SUBTRAIR)
            prisma_conico(m, C, (s * 20.0, 0.2, sz * (Z - 0.25)), (s * 20.0, 23.6, sz * (Z - 0.25)), 0.55, 0.5, lados=6)
    # fecho com o selo da espiral (dos dois lados)
    for sz in (-1, 1):
        chanfrado(m, G, (0, YN + 24.4, sz * (Z + 0.3)), (2.8, 3.8, 1.2), ch=0.25)
        espiral_borea(m, (0, YN + 24.6, sz * (Z + 1.55)), 3.4, 0.8, frente=(0, 0, sz))
    # grade de prata recolhida, com pontas de gelo
    for i in range(-9, 10):
        x = i * 2.0
        topo = YN + math.sqrt(max(R_ * R_ - (abs(x) + c_) ** 2, 0.0)) - 0.4
        if topo < YN + 6.0:
            continue
        base = max(YN + 12.0, topo - 9.0)
        m.caixa(S, (x, (base + topo) * 0.5, 0), (0.15, (topo - base) * 0.5, 0.15))
        cristal(m, C, (x, base + 0.3, 0), (0, -1, 0), 0.22, 1.6, ponta=0.9, sem=200 + i)
    for y in (YN + 13.0, YN + 16.0, YN + 19.0):
        half = math.sqrt(max(R_ * R_ - (y - YN) ** 2, 0.0)) - c_ - 0.3
        if half > 1.0:
            m.caixa(S, (0, y, 0), (half, 0.13, 0.2))
    # meias-colunas sextavadas nas faces dos pilares e nichos com lanterna
    for s in (-1, 1):
        for sz in (-1, 1):
            for dx in (-2.6, 2.6):
                x = s * 25.5 + dx
                prisma_conico(m, G, (x, 7.0, sz * (Z + 0.2)), (x, 45.5, sz * (Z + 0.2)), 0.95, 0.8, lados=6, gira=math.pi / 6)
                cristal(m, C, (x, 45.3, sz * (Z + 0.2)), (0, 1, 0), 0.75, 4.2, ponta=2.4, sem=int(300 + x * 3 + sz))
            m.caixa(G, (s * 25.5, 15.0, sz * (Z + 0.1)), (1.3, 3.0, 0.9), op=SUBTRAIR)
            m.caixa(G, (s * 25.5, 18.0, sz * (Z + 0.1)), (1.3 * 0.72, 1.3 * 0.72, 0.9), rot=rot_euler(z=45), op=SUBTRAIR)
            for k in range(5):
                a = math.radians(-60 + 30 * k)
                cristal(m, C, (s * 25.5, 12.4, sz * (Z - 0.3)), (math.sin(a) * 0.5, 1.0, 0.0), 0.28, 2.4 - abs(k - 2) * 0.5, ponta=0.8, sem=400 + k)
            chanfrado(m, S, (s * 25.5, 12.3, sz * (Z - 0.2)), (1.1, 0.25, 0.55), ch=0.08)
    # ático, franja e merlões-lanceta
    chanfrado(m, G, (0, 54.6, 0), (31.6, 0.6, Z + 0.7), ch=0.2)
    m.caixa(S, (0, 54.1, 0), (31.4, 0.12, Z + 0.72))
    for sz in (-1, 1):
        franja(m, G, (-30.5, 0, sz * (Z + 0.55)), (30.5, 0, sz * (Z + 0.55)), 54.0, 22, 2.0, 0.2, sem=500 + sz)
    for i in range(12):
        x = -27.5 + 5.0 * i
        for sz in (-1, 1):
            lanceta(m, (x, 55.2, sz * (Z - 0.4)), 2.3, 5.4, 1.2, eixo_x=(1, 0, 0), sem=600 + i * 2 + sz)
    m.caixa(G, (0, 56.2, 0), (31.0, 1.0, Z - 1.3))
    m.plano(G, (0, -1, 0), (0, -0.4, 0), op=INTERSECTAR)
    alvos = {G: 22000, S: 3000, C: 6000, E: 100}
    return peca(m, (-34.0, -0.5, -Z - 3.0), (34.0, 64.0, Z + 3.0), 0.15, alvos, extra={G: REL}, duros=DUROS)


# =============================================================================
#  PONTE de gelo: tabuleiro de 68 m em X (origem embaixo, no centro), arcos
#  ogivais laterais, guarda-corpo com lancetas baixas e postes de cristal.
# =============================================================================
def ponte():
    m = Modelo(CAMPOS)
    LX, LZ = 34.0, 3.6
    chanfrado(m, G, (0, 1.1, 0), (LX, 1.1, LZ), ch=0.18)
    for i in range(-8, 9):
        chanfrado(m, G, (i * 4.0, -0.35, 0), (0.35, 0.45, LZ - 0.2), ch=0.08)
    for sz in (-1, 1):
        chanfrado(m, G, (0, 1.6, sz * (LZ + 0.15)), (LX, 0.32, 0.25), ch=0.08)
        m.caixa(S, (0, 0.65, sz * (LZ + 0.05)), (LX - 0.5, 0.11, 0.08))
        m.caixa(G, (0, 2.9, sz * (LZ - 0.25)), (LX, 0.75, 0.25))
        for i in range(-16, 17):
            m.caixa(G, (i * 2.0, 2.75, sz * (LZ - 0.25)), (0.55, 0.42, 0.4), op=SUBTRAIR)
            m.caixa(C, (i * 2.0, 2.75, sz * (LZ - 0.25)), (0.06, 0.4, 0.06))
        chanfrado(m, G, (0, 3.75, sz * (LZ - 0.25)), (LX, 0.12, 0.34), ch=0.05)
        for i in range(-3, 4):
            lanceta(m, (i * 9.0, 3.85, sz * (LZ - 0.25)), 1.0, 2.2, 0.5, eixo_x=(1, 0, 0), sem=700 + i * 2 + sz)
    for s in (-1, 1):
        chanfrado(m, G, (s * 30.0, -12.0, 0), (2.6, 12.5, LZ + 0.6), ch=0.25)
        chanfrado(m, G, (s * 30.0, -1.2, 0), (3.0, 0.5, LZ + 0.9), ch=0.15)
        m.caixa(G, (s * 24.0, -4.5, 0), (6.0, 4.5, LZ - 0.4), op=TEMP_INICIO)
        m.cilindro(G, (s * 20.8, -12.5, 0), LZ + 1.0, 9.5, rot=rot_euler(x=90), op=TEMP_SUBTRAIR)
        m.cilindro(G, (s * 16.2, -12.5, 0), LZ + 1.0, 9.5, rot=rot_euler(x=90), op=TEMP_SUBTRAIR)
        m.gravar(G)
        franja(m, G, (s * 19.0, 0, -LZ + 0.4), (s * 27.0, 0, -LZ + 0.4), -0.8, 4, 1.4, 0.16, sem=800 + s)
        franja(m, G, (s * 19.0, 0, LZ - 0.4), (s * 27.0, 0, LZ - 0.4), -0.8, 4, 1.4, 0.16, sem=810 + s)
        for sz in (-1, 1):
            chanfrado(m, G, (s * 30.0, 4.6, sz * (LZ - 0.2)), (0.6, 1.4, 0.6), ch=0.1)
            m.cilindro(S, (s * 30.0, 6.3, sz * (LZ - 0.2)), 0.3, 0.65)
            for j in range(5):
                a = math.radians(72 * j)
                d = np.array([math.cos(a) * 0.35, 1.0, math.sin(a) * 0.35])
                cristal(m, C, (s * 30.0, 6.4, sz * (LZ - 0.2)), d, 0.2, 1.4 if j else 2.0, ponta=0.6, sem=900 + j)
            cristal(m, C, (s * 30.0, 6.4, sz * (LZ - 0.2)), (0, 1, 0), 0.3, 2.4, ponta=1.0, sem=950)
    for sz in (-1, 1):
        espiral_borea(m, (0, 1.2, sz * (LZ + 0.45)), 1.25, 0.3, frente=(0, 0, sz), laminas=False)
    alvos = {G: 9000, S: 1200, C: 1600, E: 100}
    return peca(m, (-36.5, -24.7, -LZ - 1.5), (36.5, 9.6, LZ + 1.5), 0.12, alvos, extra={G: REL}, duros=DUROS)


# =============================================================================
#  LAMPADÁRIO: pedestal sextavado, haste de prata torcida e um cacho de
#  cristais acesos (o "braseiro frio" dos cais de Hiemália).
# =============================================================================
def lampadario():
    m = Modelo(CAMPOS)
    prisma_conico(m, G, (0, -0.2, 0), (0, 2.4, 0), 1.6, 1.35, lados=6)
    prisma_conico(m, G, (0, 2.3, 0), (0, 2.75, 0), 1.75, 1.75, lados=6)
    prisma_conico(m, S, (0, 0.9, 0), (0, 1.15, 0), 1.52, 1.52, lados=6)
    for i in range(3):
        a0 = math.radians(120 * i)
        pts = []
        for k in range(7):
            t = k / 6
            a = a0 + t * 1.6
            r = 0.5 + 0.15 * math.sin(t * math.pi)
            pts.append(np.array([math.cos(a) * r, 2.7 + t * 3.0, math.sin(a) * r]))
        ignea.tubo(m, S, pts, [0.14, 0.13, 0.12, 0.12, 0.11, 0.11, 0.1], k=0.03)
    prisma_conico(m, S, (0, 5.6, 0), (0, 6.0, 0), 0.9, 1.1, lados=6)
    rng = np.random.default_rng(13)
    cristal(m, C, (0, 5.9, 0), (0, 1, 0), 0.42, 3.2, ponta=1.5, sem=1)
    for k in range(7):
        a = k * math.tau / 7 + rng.uniform(-0.2, 0.2)
        d = unit(np.array([math.cos(a) * 0.6, 1.0, math.sin(a) * 0.6]))
        cristal(m, C, (math.cos(a) * 0.35, 5.95, math.sin(a) * 0.35), d, rng.uniform(0.18, 0.28), rng.uniform(1.2, 2.2), ponta=0.7, sem=10 + k)
    alvos = {G: 1200, S: 2000, C: 1400}
    return peca(m, (-2.3, -0.3, -2.3), (2.3, 9.8, 2.3), 0.035, alvos, extra={G: rel_gelo(amp=0.02, freq=1.2)}, duros=DUROS)


# =============================================================================
#  CASAS de gelo dos Glaciais: salão sextavado com telhado de lajes em
#  pirâmide e claraboia de cristal; torre-casa estreita com telhado torcido.
# =============================================================================
def casa(i):
    m = Modelo(CAMPOS)
    if i == 0:
        prisma_conico(m, G, (0, -0.4, 0), (0, 7.2, 0), 6.6, 6.0, lados=6, gira=0.0)
        prisma_conico(m, G, (0, 7.0, 0), (0, 7.6, 0), 6.5, 6.5, lados=6, gira=0.0)
        prisma_conico(m, S, (0, 7.55, 0), (0, 7.75, 0), 6.55, 6.55, lados=6, gira=0.0)
        lanca(m, G, (0, 7.6, 0), (0, 1, 0), 6.2, 6.5, lados=6, ponta=6.4, gira=0.0, bisel=0.0, irreg=0.0, enterrar=0.3, sem=5)
        # costelas de prata no telhado
        for k in range(6):
            a = k * math.tau / 6
            d = np.array([math.cos(a), 0, math.sin(a)])
            m.cone(S, d * 6.3 + np.array([0, 7.75, 0]), np.array([0, 13.9, 0]), 0.16, 0.08)
        cristal(m, C, (0, 13.4, 0), (0, 1, 0), 0.5, 2.6, ponta=1.4, sem=6)
        # porta ogival acesa (frente -Z) e janelas
        m.caixa(G, (0, 2.0, -5.6), (1.5, 2.2, 1.2), op=SUBTRAIR)
        m.caixa(G, (0, 4.2, -5.6), (1.06, 1.06, 1.2), rot=rot_euler(z=45), op=SUBTRAIR)
        m.caixa(C, (0, 2.4, -4.85), (1.45, 2.6, 0.14))
        for k in (1, 2, 4, 5):
            a = k * math.tau / 6 + math.tau / 12 - math.pi / 2
            d = np.array([math.cos(a), 0, math.sin(a)])
            Rr = rot_euler(y=-math.degrees(a))
            m.caixa(G, d * 5.9 + np.array([0, 4.0, 0]), (0.8, 1.2, 0.55), rot=Rr, op=SUBTRAIR)
            m.caixa(C, d * 5.45 + np.array([0, 4.0, 0]), (0.12, 1.1, 0.5), rot=Rr)
        franja(m, G, (-5.5, 0, -3.3), (5.5, 0, -3.3), 7.0, 5, 1.0, 0.12, sem=7)
        alvos = {G: 3600, S: 600, C: 500}
        return peca(m, (-7.4, -0.6, -7.4), (7.4, 16.5, 7.4), 0.08, alvos, extra={G: rel_gelo(amp=0.025)}, duros=DUROS)
    # torre-casa: fuste quadrado com talude, cornija, telhado torcido e ponta
    m.caixa(G, (0, 7.0, 0), (4.2, 7.2, 4.2), op=TEMP_INICIO)
    for s in (-1, 1):
        m.plano(G, unit((s * 14.0, 0.7, 0)), (s * 4.2, 0, 0), op=TEMP_INTERSECTAR)
        m.plano(G, unit((0, 0.7, s * 14.0)), (0, 0, s * 4.2), op=TEMP_INTERSECTAR)
    m.gravar(G)
    chanfrado(m, G, (0, 14.4, 0), (4.0, 0.35, 4.0), ch=0.1)
    m.caixa(S, (0, 12.0, 0), (4.1, 0.15, 4.1))
    for k in range(5):
        y0 = 14.7 + k * 1.5
        octo(m, G, (0, 0, 0), 3.6 - k * 0.6, 3.0 - k * 0.6, y0, y0 + 1.55, giro=12.0 * k)
    cristal(m, C, (0, 22.0, 0), (0, 1, 0), 0.6, 3.6, ponta=2.0, sem=9)
    for yy in (4.0, 9.5):
        for s in (-1, 1):
            m.caixa(G, (s * 1.3, yy, -4.0), (0.45, 1.0, 0.8), op=SUBTRAIR)
            m.caixa(C, (s * 1.3, yy, -3.45), (0.42, 0.95, 0.1))
            m.caixa(G, (4.0, yy, s * 1.3), (0.8, 1.0, 0.45), op=SUBTRAIR)
            m.caixa(C, (3.45, yy, s * 1.3), (0.1, 0.95, 0.42))
    franja(m, G, (-3.8, 0, -4.25), (3.8, 0, -4.25), 14.0, 5, 1.0, 0.12, sem=12)
    alvos = {G: 3400, S: 300, C: 400}
    return peca(m, (-5.4, -0.4, -5.4), (5.4, 26.2, 5.4), 0.08, alvos, extra={G: rel_gelo(amp=0.025)}, duros=DUROS)


# =============================================================================
#  TRONO — Paço de Bórea (frente +Z): dois terraços com talude, escadaria,
#  torre de menagem em espiral com a serpente subindo, rosácea de cristal,
#  duas torres em espiral na frente e o grande pináculo de cristal.
# =============================================================================
def trono():
    m = Modelo(CAMPOS)
    for (hx, hz, y0, y1) in ((72.0, 32.0, -1.0, 20.0), (54.0, 26.0, 20.0, 40.0)):
        m.caixa(G, (0, (y0 + y1) * 0.5, 0), (hx, (y1 - y0) * 0.5, hz), op=TEMP_INICIO)
        h = y1 - y0
        for s in (-1, 1):
            m.plano(G, unit((s * h, 4.0, 0)), (s * hx, y0, 0), op=TEMP_INTERSECTAR)
            m.plano(G, unit((0, 4.0, s * h)), (0, y0, s * hz), op=TEMP_INTERSECTAR)
        m.gravar(G)
        chanfrado(m, G, (0, y1 + 0.6, 0), (hx - 3.5, 0.9, hz - 3.5), ch=0.4)
        n = int((hx - 6) / 6)
        for i in range(-n, n + 1):
            if abs(i * 6.0) < 10.0:
                continue
            lanceta(m, (i * 6.0, y1 + 1.4, hz - 4.5), 2.6, 6.0, 1.4, eixo_x=(1, 0, 0), sem=1000 + i)
    for i in range(20):
        y = i * 2.0
        z = 32.0 + 4.0 - i * 1.6
        chanfrado(m, G, (0, y + 1.0, z), (8.0, 1.0, 1.3), ch=0.15)
    for s in (-1, 1):
        m.caixa(G, (s * 9.2, 20.0, 22.0), (1.2, 20.0, 12.0), op=TEMP_INICIO)
        m.plano(G, unit((0, 1.0, 0.8)), (0, 40.0, 4.0 + 16.0), op=TEMP_INTERSECTAR)
        m.gravar(G)
    # torre de menagem: tambores torcidos
    y = 40.0
    i = 0
    while y < 100.0:
        y1 = min(y + 4.0, 100.0)
        r0 = 22.0 - (y - 40.0) * 0.08
        r1 = 22.0 - (y1 - 40.0) * 0.08
        octo(m, G, (0, 0, -6.0), r0, r1, y, y1 + 0.05, giro=6.0 * i)
        y = y1
        i += 1
    # a serpente sobe a menagem (duas voltas)
    m.entrar((0, 0, -6.0))
    rampa_helice(m, 21.0, 42.0, 96.0, 2.0, 3.2, 1.0, 64)
    m.sair()
    # rosácea de cristal na frente da menagem
    cr = np.array([0, 72.0, -6.0 + 18.4])
    m.cilindro(G, cr, 2.5, 9.5, rot=rot_euler(x=90), op=SUBTRAIR)
    m.toro(S, cr + np.array([0, 0, 0.6]), 9.6, 0.45, rot=rot_euler(x=90))
    m.octaedro(C, cr, 2.6, rot=rot_euler(x=90))
    for k in range(12):
        a = k * math.tau / 12
        d = np.array([math.cos(a), math.sin(a), 0])
        pontudo(m, C if k % 2 == 0 else S, cr + d * 2.4, cr + d * 8.8, 1.6 if k % 2 == 0 else 0.7, 0.9, np.array([0, 0, 1.0]))
    m.caixa(C, cr - np.array([0, 0, 1.6]), (8.0, 8.0, 0.3))
    # coroa da menagem e o grande pináculo
    octo(m, G, (0, 0, -6.0), 17.2, 19.5, 98.0, 101.5)
    octo(m, S, (0, 0, -6.0), 19.6, 19.6, 101.3, 101.8)
    for k in range(16):
        a = k * math.tau / 16
        d = np.array([math.cos(a), 0, math.sin(a)])
        lanceta(m, d * 18.6 + np.array([0, 101.6, -6.0]), 3.0, 7.0, 1.6, eixo_x=np.cross(d, (0, 1, 0)), sem=1100 + k)
    octo(m, G, (0, 0, -6.0), 9.0, 7.0, 101.0, 110.0)
    cristal(m, C, (0, 109.5, -6.0), (0, 1, 0), 5.0, 22.0, ponta=12.0, sem=1200, enterrar=1.0)
    for k in range(6):
        a = k * math.tau / 6 + 0.3
        d = np.array([math.cos(a), 0, math.sin(a)])
        cristal(m, C, d * 6.0 + np.array([0, 109.0, -6.0]), unit(d * 0.4 + np.array([0, 1.0, 0])), 1.6, 8.0, ponta=4.0, sem=1210 + k)
    # torres em espiral da frente (x = +/-46)
    for s in (-1, 1):
        base = np.array([s * 46.0, 20.0, 14.0])
        y = 0.0
        i = 0
        while y < 58.0:
            y1 = min(y + 3.0, 58.0)
            octo(m, G, base, 7.6 - y * 0.03, 7.6 - y1 * 0.03, y, y1 + 0.03, giro=9.0 * i * s)
            y = y1
            i += 1
        m.entrar(base)
        rampa_helice(m, 7.6, 3.0, 54.0, 2.5, 1.8, 0.6, 50, giro0=0.0 if s > 0 else math.pi)
        m.sair()
        octo(m, G, base, 6.0, 7.6, 56.0, 60.0)
        for k in range(8):
            a = k * math.tau / 8
            d = np.array([math.cos(a), 0, math.sin(a)])
            lanceta(m, base + d * 7.0 + np.array([0, 60.0, 0]), 2.0, 4.6, 1.0, eixo_x=np.cross(d, (0, 1, 0)), sem=1300 + k + (8 if s > 0 else 0))
        cristal(m, C, base + np.array([0, 59.5, 0]), (0, 1, 0), 2.4, 16.0, ponta=7.0, sem=1400 + s)
    # portal da menagem (frente) e selos
    m.caixa(G, (0, 47.0, 16.0), (5.0, 7.0, 4.0), op=SUBTRAIR)
    m.caixa(G, (0, 54.0, 16.0), (3.6, 3.6, 4.0), rot=rot_euler(z=45), op=SUBTRAIR)
    m.caixa(C, (0, 49.0, 13.2), (4.8, 9.0, 0.4))
    for s in (-1, 1):
        espiral_borea(m, (s * 30.0, 30.0, 26.4 + 2.2), 5.0, 1.2, frente=(0, 0, 1))
    alvos = {G: 24000, S: 3500, C: 5000, E: 100}
    return peca(m, (-82.0, -1.5, -40.0), (82.0, 134.0, 46.0), 0.4, alvos, extra={G: rel_gelo(amp=0.12, freq=0.16, conchas=0.15, conchas_freq=0.1)}, duros=DUROS)


# =============================================================================
#  ESTANDARTE CONGELADO (origem no topo da haste): pano duro de geada com o
#  selo da espiral em prata, bainha recortada e pingentes pendurados.
# =============================================================================
def estandarte():
    m = Modelo(CAMPOS)
    m.cilindro(S, (0, 0, 0), 2.2, 0.12, rot=rot_euler(z=90))
    for s in (-1, 1):
        cristal(m, C, (s * 2.1, 0, 0), (s, 0.1, 0), 0.14, 0.7, ponta=0.4, sem=s + 3)
    cristal(m, C, (0, 0.05, 0), (0, 1, 0), 0.2, 1.1, ponta=0.6, sem=5)
    for j in range(13):
        x = -1.8 + j * 0.3
        pts = []
        for k in range(12):
            yy = -0.2 - k * 0.9
            z = math.sin(x * 1.6 + k * 0.3) * 0.07 + math.sin(k * 0.5) * 0.05
            pts.append((x, yy, z))
        m.fita(T, pts, [0.34] * 12, 0.12, eixo_largura=(1, 0, 0), k=0.06)
    m.caixa(T, (0, -10.4, 0), (0.9, 1.0, 0.6), rot=rot_euler(z=45), op=SUBTRAIR)
    m.caixa(S, (0, -9.3, 0.06), (1.95, 0.1, 0.12))
    m.caixa(S, (0, -0.55, 0.06), (1.95, 0.08, 0.12))
    espiral_borea(m, (0, -4.2, 0.16), 1.25, 0.16, frente=(0, 0, 1), laminas=False)
    rng = np.random.default_rng(21)
    for x in (-1.75, -1.2, -0.45, 0.45, 1.2, 1.75):
        yb = -10.4 + abs(abs(x) - 0.9) * 0.9 if abs(x) < 1.0 else -10.3
        pingente(m, G, (x, yb + 0.1, 0.0), rng.uniform(0.6, 1.2), 0.07, rng, ramos=0.0)
    alvos = {T: 1400, S: 900, C: 300, G: 300}
    return peca(m, (-3.0, -12.4, -0.7), (3.0, 1.3, 0.7), 0.03, alvos, duros=DUROS)


# =============================================================================
#  GAIOLA de cristal da elite (centro em y=0; chão em y=-2.05): base de prata
#  sextavada, barras de cristal, cintas e cúpula de nervuras com ponta.
# =============================================================================
def gaiola():
    m = Modelo(CAMPOS)
    prisma_conico(m, S, (0, -2.35, 0), (0, -2.05, 0), 1.95, 1.95, lados=6)
    prisma_conico(m, E, (0, -2.45, 0), (0, -2.3, 0), 1.7, 1.7, lados=6)
    for k in range(6):
        a = k * math.tau / 6 + math.tau / 12
        d = np.array([math.cos(a), 0, math.sin(a)])
        cristal(m, C, d * 1.3 + np.array([0, -2.35, 0]), unit(d * 0.3 + np.array([0, -1.0, 0])), 0.16, 0.9, ponta=0.5, sem=k)
    cristal(m, C, (0, -2.35, 0), (0, -1, 0), 0.3, 1.2, ponta=0.8, sem=9)
    for k in range(18):
        a = k * math.tau / 18
        d = np.array([math.cos(a), 0, math.sin(a)])
        prisma_conico(m, C, d * 1.78 + np.array([0, -2.1, 0]), d * 1.78 + np.array([0, 1.25, 0]), 0.075, 0.075, lados=6)
        if k % 3 == 0:
            pts = [d * 1.75 + np.array([0, 1.2, 0]), d * 1.45 + np.array([0, 2.0, 0]), d * 0.75 + np.array([0, 2.55, 0]), d * 0.2 + np.array([0, 2.7, 0])]
            ignea.tubo(m, S, pts, [0.07, 0.065, 0.06, 0.05], k=0.02)
    for yy in (-2.0, -0.3, 1.25):
        for k in range(6):
            a = k * math.tau / 6
            d = np.array([math.cos(a), 0, math.sin(a)])
            meio = 1.82 * math.tan(math.radians(30))
            m.caixa(S, d * 1.82 + np.array([0, yy, 0]), (0.05, 0.08, meio + 0.04), rot=rot_euler(y=-math.degrees(a)))
    cristal(m, C, (0, 2.6, 0), (0, 1, 0), 0.22, 1.0, ponta=0.6, sem=11)
    m.toro(E, (0, 3.45, 0), 0.22, 0.06, rot=rot_euler(x=90))
    m.caixa(E, (0, -0.3, -1.86), (0.22, 0.28, 0.1))
    alvos = {C: 6000, S: 2000, E: 400}
    return peca(m, (-2.2, -3.8, -2.2), (2.2, 3.7, 2.2), 0.025, alvos, duros=DUROS)


# =============================================================================
#  PEDESTAL da coluna-serpente (topo em y=8): degraus, tronco com talude,
#  cinta de prata e o selo da espiral nas quatro faces.
# =============================================================================
def pedestal():
    m = Modelo(CAMPOS)
    chanfrado(m, G, (0, 0.8, 0), (6.6, 1.1, 6.6), ch=0.2)
    chanfrado(m, G, (0, 2.2, 0), (5.9, 0.6, 5.9), ch=0.15)
    m.caixa(G, (0, 5.0, 0), (5.2, 2.6, 5.2), op=TEMP_INICIO)
    for s in (-1, 1):
        m.plano(G, unit((s * 10.0, 0.5, 0)), (s * 5.2, 2.4, 0), op=TEMP_INTERSECTAR)
        m.plano(G, unit((0, 0.5, s * 10.0)), (0, 2.4, s * 5.2), op=TEMP_INTERSECTAR)
    m.gravar(G)
    chanfrado(m, G, (0, 7.75, 0), (5.6, 0.32, 5.6), ch=0.12)
    m.caixa(S, (0, 6.85, 0), (5.25, 0.18, 5.25))
    for sx in (-1, 1):
        for sz in (-1, 1):
            cristal(m, C, (sx * 5.2, 8.0, sz * 5.2), (sx * 0.2, 1.0, sz * 0.2), 0.5, 2.6, ponta=1.3, sem=sx * 3 + sz)
    for a in range(4):
        d = np.array([math.cos(a * math.pi / 2), 0, math.sin(a * math.pi / 2)])
        espiral_borea(m, d * 5.05 + np.array([0, 4.6, 0]), 1.4, 0.3, frente=d, laminas=False)
    franja(m, G, (-5.4, 0, -5.75), (5.4, 0, -5.75), 7.4, 6, 0.8, 0.1, sem=31)
    franja(m, G, (-5.4, 0, 5.75), (5.4, 0, 5.75), 7.4, 6, 0.8, 0.1, sem=32)
    alvos = {G: 2600, S: 1600, C: 400}
    return peca(m, (-7.2, -0.4, -7.2), (7.2, 11.0, 7.2), 0.07, alvos, extra={G: rel_gelo(amp=0.02)}, duros=DUROS)


PECAS = {
    "cais": cais, "muralha": muralha, "torre": torre, "arco": arco, "ponte": ponte,
    "lampadario": lampadario, "casa0": lambda: casa(0), "casa1": lambda: casa(1), "trono": trono,
    "estandarte": estandarte, "gaiola": gaiola, "pedestal": pedestal,
}

ORCAMENTO = {
    "cais": 8000, "muralha": 12000, "torre": 15000, "arco": 26000, "ponte": 9500, "lampadario": 3600,
    "casa0": 4200, "casa1": 3600, "trono": 30000, "estandarte": 2400, "gaiola": 7000, "pedestal": 4000,
}


# =============================================================================
#  Malha, cache e exportação (o mesmo esquema da capital de Ígnea)
# =============================================================================
def construir(nome):
    t0 = time.time()
    r = PECAS[nome]()
    res = malhar(r["modelo"], r["bmin"], r["bmax"], r["passo"], r["alvos"], extra=r.get("extra"),
                 duros=r.get("duros"), banda=r.get("banda", 1.5), min_parte=r.get("min_parte", 0.0),
                 cores=r.get("cores", "ao_conv"))
    malhas = {"%s__%s" % (nome, campo): mm for campo, mm in res.items()}
    print("  %-12s %6.1fs  (%d prims)  %s" % (nome, time.time() - t0, r["modelo"].tamanho(),
                                             ", ".join("%s=%d" % (c, len(mm.faces)) for c, mm in res.items())), flush=True)
    return malhas


def orcar(nome, malhas):
    orc = ORCAMENTO.get(nome)
    total = sum(len(mm.faces) for mm in malhas.values())
    if orc is None or total <= orc * 1.05 or "--sem-orcamento" in sys.argv:
        return malhas
    f = orc / total
    out = {}
    for no, mm in malhas.items():
        n = len(mm.faces)
        alvo = max(int(n * f), min(n, 200))
        out[no] = reduzir_malha(mm, alvo) if alvo < n * 0.9 else mm
    return out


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


def main():
    so = None
    for a in sys.argv[1:]:
        if a.startswith("--so="):
            so = [s for s in a[5:].split(",") if s and s != "-"]
    tudo = "--tudo" in sys.argv
    saida = SAIDA.replace(".glb", "_rapido.glb") if RAPIDO else SAIDA
    for a in sys.argv[1:]:
        if a.startswith("--saida="):
            saida = a[8:]
    todas = {}
    t0 = time.time()
    for nome in PECAS:
        malhas = None if (tudo or (so is not None and nome in so)) else _ler_cache(nome)
        if malhas is None:
            if so is not None and nome not in so and not tudo:
                print("  (sem cache: %s)" % nome)
                continue
            malhas = construir(nome)
            _salvar_cache(nome, malhas)
        malhas = orcar(nome, malhas)
        print("  == %-12s %7d tri" % (nome, sum(len(x.faces) for x in malhas.values())), flush=True)
        todas.update(malhas)
    sdf.exportar(todas, saida)
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

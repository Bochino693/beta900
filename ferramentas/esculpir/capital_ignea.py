"""
GALÁXIA X — CALDÁRIA, a capital de Ignar em Ígnea (cidadela da caldeira).

Gera res://modelos3d/capital_ignea.glb, lido por ModelosCapitalIgnea
(scripts/modelos_capital_ignea.gd). Cada nó se chama "<peça>__<campo>" e já
está nas coordenadas da peça, em METROS (escala do jogo), frente indicada em
cada peça. Campos (materiais no Godot):

  pedra      cantaria de basalto (as juntas dos blocos vêm do shader)
  bronze     bronze escurecido pelo calor (frisos, grades, emblemas)
  obsidiana  chamas de vidro vulcânico nos merlões e coroas
  magma      fornalhas, bocas de lava, brasas
  ferro      ferro negro (grades e correntes)
  tecido     estandartes

Peças:
  cais        cais do canal de lava (25 m em Z; face do canal em +X, topo y=6)
  muralha     pano de muralha (30 m em Z; frente +X; adarve em y=22)
  torre       bastião-fornalha octogonal (48 m; plataforma em y=40.5)
  arco        portal da cidadela (vão de 40 m x 48 m; espessura em Z)
  ponte       ponte sobre o canal (tabuleiro de 68 m em X; origem embaixo do
              tabuleiro, no centro)
  braseiro    braseiro de bronze sobre pedestal (9 m)
  casa0/1     casas-forja do bairro dos escravos (salão / torre-casa)
  trono       Trono-Fornalha de Ignar (zigurate de 125 m; frente +Z)
  estandarte  estandarte de Ignar (origem no topo da haste; 11 m)
  gaiola      gaiola de bronze dos prisioneiros da elite (raio ~1.8 m)
  pedestal    pedestal das estátuas de Ignar (topo em y=8)

Arquitetura própria: muralhas com talude, mata-cães e merlões em forma de
chama com pontas de obsidiana, bastiões que são fornalhas, o emblema da
coroa de chamas de Ignar em bronze. Nada de formas cruas: tudo talhado
(chanfros, frisos, cornijas, mísulas, nichos), relevo de pedra lavrada e
oclusão gravada nas cores dos vértices.

Uso:  NUMBA_NUM_THREADS=2 python capital_ignea.py [--rapido] [--so=cais,torre] [--tudo]
Sem --so refaz só o que não estiver no cache (_cache_capital_ignea/); --so
força as peças pedidas; --so=- só regrava o .glb a partir do cache.
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
RAPIDO = "--rapido" in sys.argv
CACHE = os.path.join(AQUI, "_cache_capital_ignea", "rapido" if RAPIDO else "final")
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_capital_ignea", "numba"))
os.environ.setdefault("NUMBA_NUM_THREADS", "2")

import numpy as np  # noqa: E402
import trimesh  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import (Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, UNIR, TEMP_INICIO,  # noqa: E402,F401
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR)
import ignea  # noqa: E402  (malhador com relevos, redução por orçamento)
from ignea import malhar, basalto, crosta, unit, estilhaco, reduzir_malha  # noqa: E402

FATOR = 1.8 if RAPIDO else 1.0
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "capital_ignea.glb")
P, B, O, M, F, T = "pedra", "bronze", "obsidiana", "magma", "ferro", "tecido"
CAMPOS = [P, B, O, M, F, T]
DUROS = {P: 34, B: 38, O: 26, F: 38, M: 40, T: 60}


def ps(p):
    return p * FATOR


def peca(m, bmin, bmax, passo, alvos, **kw):
    d = dict(modelo=m, bmin=bmin, bmax=bmax, passo=ps(passo), alvos=alvos)
    d.update(kw)
    return d


# =============================================================================
#  Ferramentas de cantaria
# =============================================================================
def chanfrado(m, campo, c, meia, ch=0.15, rot=None, k=0.0):
    """Caixa com as 12 arestas chanfradas (bisel de 45 graus)."""
    hx, hy, hz = meia
    ch = min(ch, hx * 0.9, hy * 0.9, hz * 0.9)
    m.entrar(c, rot)
    m.caixa(campo, (0, 0, 0), meia, op=TEMP_INICIO)
    s = 1.0 / math.sqrt(2.0)
    for a, b, ha, hb in ((0, 1, hx, hy), (0, 2, hx, hz), (1, 2, hy, hz)):
        for sa in (-1, 1):
            for sb in (-1, 1):
                n = np.zeros(3)
                n[a] = sa * s
                n[b] = sb * s
                d = (ha + hb - ch) * s
                m.plano(campo, n, n * d, op=TEMP_INTERSECTAR)
    m.gravar(campo, k)
    m.sair()
    return m


def octo(m, campo, c, ap0, ap1, y0, y1, k=0.0, rot=None, giro=0.0):
    """Prisma/tronco octogonal: apótema ap0 embaixo (y0) e ap1 em cima (y1)."""
    m.entrar(c, rot)
    R = max(ap0, ap1) * 1.2
    m.caixa(campo, (0, (y0 + y1) * 0.5, 0), (R, (y1 - y0) * 0.5, R), op=TEMP_INICIO)
    h = y1 - y0
    for i in range(8):
        a = math.radians(giro + 45.0 * i)
        dx, dz = math.cos(a), math.sin(a)
        # face inclinada: passa por ap0 em y0 e ap1 em y1
        n = unit((dx * h, (ap0 - ap1), dz * h))
        pt = np.array([dx * ap0, y0, dz * ap0])
        m.plano(campo, n, pt, op=TEMP_INTERSECTAR)
    m.gravar(campo, k)
    m.sair()
    return m


def pontudo(m, campo, base, ponta, larg, esp=None, eixo=(1, 0, 0), k=0.0):
    """Lâmina/espinho facetado (seção de losango)."""
    return ignea.espinho(m, campo, base, ponta, larg, esp, eixo, k)


def chama(m, base, alt, larg, prof, eixo=(1, 0, 0), frente=(0, 0, 1), campo=O, k=0.0):
    """Remate em CHAMA: três línguas facetadas (a do meio mais alta), as de
    fora abertas para os lados, curvas como fogo."""
    base = np.asarray(base, float)
    ex = unit(eixo)
    up = np.array([0, 1.0, 0])
    pontudo(m, campo, base - up * 0.2, base + up * alt + ex * alt * 0.06, larg * 0.36, prof * 0.5, ex, k)
    for s in (-1, 1):
        b = base + ex * s * larg * 0.3 - up * 0.1
        meio = b + up * alt * 0.38 + ex * s * larg * 0.16
        topo = b + up * alt * 0.66 - ex * s * larg * 0.02
        pontudo(m, campo, b, meio, larg * 0.24, prof * 0.42, ex, k)
        pontudo(m, campo, meio - up * 0.15, topo, larg * 0.16, prof * 0.34, ex, k)
    return m


def merlao(m, c, larg, alt, prof, eixo_x=(1, 0, 0), com_chama=True):
    """Merlão: bloco chanfrado com seteira e remate de chama de obsidiana."""
    c = np.asarray(c, float)
    ex = unit(eixo_x)
    ez = np.cross(ex, (0, 1, 0))
    R = np.stack([ex, np.array([0, 1.0, 0]), ez], axis=1)
    chanfrado(m, P, c + np.array([0, alt * 0.5, 0]), (larg * 0.5, alt * 0.5, prof * 0.5), ch=0.12, rot=R)
    # seteira em cruz
    m.caixa(P, c + np.array([0, alt * 0.52, 0]), (0.09, alt * 0.3, prof), rot=R, op=SUBTRAIR)
    m.caixa(P, c + np.array([0, alt * 0.6, 0]), (larg * 0.18, 0.08, prof), rot=R, op=SUBTRAIR)
    # capa de bronze
    m.caixa(B, c + np.array([0, alt + 0.06, 0]), (larg * 0.55, 0.1, prof * 0.56), rot=R)
    if com_chama:
        chama(m, c + np.array([0, alt + 0.12, 0]), alt * 0.95, larg * 0.9, prof * 0.7, eixo=ex)


def coroa_ignar(m, c, raio, esp, frente=(0, 0, 1), n_chamas=7, magma=True):
    """Emblema de Ignar: disco de bronze com a coroa de chamas e a gema de magma."""
    c = np.asarray(c, float)
    fz = unit(frente)
    R = base_y(fz, (1, 0, 0))   # eixo Y do cilindro = frente
    m.cilindro(B, c, esp * 0.5, raio * 0.62, rot=R)
    m.toro(B, c + fz * esp * 0.4, raio * 0.6, esp * 0.22, rot=R)
    ex = unit(np.cross((0, 1, 0), fz)) if abs(fz[1]) < 0.9 else np.array([1.0, 0, 0])
    ey = np.cross(fz, ex)
    for i in range(n_chamas):
        a = math.radians(-70 + 140 * i / (n_chamas - 1))
        d = ey * math.cos(a) + ex * math.sin(a)
        L = raio * (1.0 if i == n_chamas // 2 else 0.78 - 0.08 * abs(i - n_chamas // 2) / (n_chamas // 2))
        b = c + d * raio * 0.5 + fz * esp * 0.2
        pontudo(m, B, b, b + d * L + ex * math.sin(a) * L * 0.08, raio * 0.17, esp * 0.5, ex)
    if magma:
        m.octaedro(M, c + fz * esp * 0.55, raio * 0.28, rot=R)
    else:
        m.octaedro(O, c + fz * esp * 0.55, raio * 0.28, rot=R)


REL_PEDRA = dict(amp=0.05, freq=0.55, sem=901, estr=0.0, crista=0.025, crista_freq=0.9)


def rel_pedra(**kw):
    d = dict(REL_PEDRA)
    d.update(kw)
    return (basalto(**d), 0.25)


# =============================================================================
#  CAIS do canal de lava (25 m em Z). Face do canal em +X, borda em x=0;
#  o chão da cidade fica em y=5 (topo da capa em y=6); fundo em y=-10.
# =============================================================================
def cais():
    m = Modelo(CAMPOS)
    L = 12.5
    # muro de arrimo com talude
    m.caixa(P, (-3.0, -2.5, 0), (6.0, 7.5, L), op=TEMP_INICIO)
    m.plano(P, unit((15.0, 2.6, 0)), (0.0, 5.0, 0), op=TEMP_INTERSECTAR)
    m.gravar(P)
    # embasamento na linha da lava
    chanfrado(m, P, (1.6, -2.4, 0), (1.25, 0.9, L + 0.02), ch=0.25)
    # capa (cornija) e friso de bronze
    chanfrado(m, P, (-3.2, 5.55, 0), (4.1, 0.5, L + 0.02), ch=0.14)
    chanfrado(m, P, (0.55, 5.1, 0), (0.45, 0.32, L + 0.02), ch=0.1)
    m.caixa(B, (0.98, 5.55, 0), (0.12, 0.2, L + 0.02))
    # contrafortes
    for i in range(4):
        z = -L + 3.125 + 6.25 * i
        m.caixa(P, (0.9, -2.4, z), (1.6, 7.0, 0.85), op=TEMP_INICIO)
        m.plano(P, unit((14.0, 2.2, 0)), (1.35, 4.6, z), op=TEMP_INTERSECTAR)
        m.gravar(P)
        chanfrado(m, P, (1.25, 4.55, z), (0.55, 0.42, 1.05), ch=0.1)
        chanfrado(m, P, (1.45, 1.0, z), (0.5, 0.25, 1.0), ch=0.08)
        # remate de bronze em ponta
        pontudo(m, B, (1.75, 4.9, z), (2.6, 5.4, z), 0.28, 0.22, (0, 0, 1))
    # baias: bocas de escoamento com língua de lava (1 e 3) e argolas (0 e 2)
    for i in range(3):
        z = -L + 6.25 * (i + 1)
        if i % 2 == 0:
            # boca em arco: nicho + cano de bronze + lava escorrendo
            m.cilindro(P, (0.6, 0.6, z), 1.6, 1.15, rot=rot_euler(z=90), op=SUBTRAIR)
            m.caixa(P, (0.6, -0.4, z), (1.6, 1.0, 1.15), op=SUBTRAIR)
            m.toro(B, (0.75, 0.6, z), 1.18, 0.16, rot=rot_euler(z=90))
            m.cilindro(B, (0.4, -0.2, z), 0.55, 0.62, rot=rot_euler(z=90))
            m.cilindro(M, (0.6, -0.2, z), 0.6, 0.5, rot=rot_euler(z=90))
            pts = [(0.9, -0.3, z), (1.9, -0.9, z), (2.4, -2.2, z), (2.6, -3.6, z)]
            ignea.tubo(m, M, pts, [0.5, 0.55, 0.65, 0.8], k=0.2)
        else:
            m.toro(B, (0.32, 2.2, z), 0.55, 0.11, rot=rot_euler(x=90, y=90))
            chanfrado(m, B, (0.15, 2.85, z), (0.18, 0.18, 0.3), ch=0.05)
    m.plano(P, (0, -1, 0), (0, -9.9, 0), op=INTERSECTAR)
    alvos = {P: 9000, B: 1600, M: 900}
    return peca(m, (-9.4, -10.3, -L - 0.3), (3.4, 6.4, L + 0.3), 0.1, alvos,
                extra={P: rel_pedra()}, duros=DUROS)


# =============================================================================
#  MURALHA (pano de 30 m em Z): talude, cordão, contrafortes, seteiras acesas,
#  mata-cães sob o parapeito da frente (+X), merlões de chama e adarve.
# =============================================================================
def muralha():
    m = Modelo(CAMPOS)
    L = 15.0
    # talude
    m.caixa(P, (0, 3.0, 0), (5.2, 3.0, L), op=TEMP_INICIO)
    for s in (-1, 1):
        m.plano(P, unit((s * 6.0, 1.2, 0)), (s * 5.2, 0.0, 0), op=TEMP_INTERSECTAR)
    m.gravar(P)
    chanfrado(m, P, (0, 6.2, 0), (4.35, 0.32, L + 0.02), ch=0.12)
    # corpo
    m.caixa(P, (0, 14.0, 0), (3.6, 8.0, L))
    # cordão
    chanfrado(m, P, (0, 12.4, 0), (3.95, 0.32, L + 0.02), ch=0.12)
    # contrafortes na frente
    for z in (-10.0, 0.0, 10.0):
        m.caixa(P, (4.3, 12.0, z), (1.0, 6.0, 1.1), op=TEMP_INICIO)
        m.plano(P, unit((12.0, 1.0, 0)), (4.9, 18.0, z), op=TEMP_INTERSECTAR)
        m.gravar(P)
        chanfrado(m, P, (4.5, 18.2, z), (0.75, 0.3, 1.25), ch=0.08)
    # seteiras altas com brasa dentro (as fornalhas da muralha)
    for z in (-5.0, 5.0):
        m.caixa(P, (3.6, 15.5, z), (0.6, 2.6, 0.22), op=SUBTRAIR)
        m.caixa(P, (3.6, 15.5, z), (0.6, 0.22, 0.75), op=SUBTRAIR)
        m.caixa(M, (2.95, 15.5, z), (0.12, 2.5, 0.7))
        m.caixa(B, (3.66, 18.35, z), (0.1, 0.22, 0.55))
    # emblema da coroa de chamas no centro
    coroa_ignar(m, (3.7, 15.6, 0.0), 1.7, 0.5, frente=(1, 0, 0))
    # mísulas dos mata-cães e parapeito saliente
    for i in range(12):
        z = -L + 1.25 + 2.5 * i
        for j, (dx, dy) in enumerate(((0.45, 0.42), (0.95, 0.38), (1.45, 0.36))):
            chanfrado(m, P, (3.6 + dx * 0.5, 20.5 + j * 0.72, z), (dx * 0.5 + 0.05, dy, 0.42), ch=0.06)
    m.caixa(P, (4.25, 23.9, 0), (0.75, 1.75, L))
    m.caixa(P, (4.25, 22.25, 0), (0.62, 0.3, L - 0.3), op=SUBTRAIR)
    for i in range(11):
        z = -L + 2.5 + 2.5 * i
        m.caixa(P, (4.4, 22.1, z), (0.42, 0.4, 0.6), op=SUBTRAIR)
    chanfrado(m, P, (4.25, 25.6, 0), (0.85, 0.12, L + 0.01), ch=0.04)
    # merlões de chama
    for i in range(6):
        z = -L + 2.5 + 5.0 * i
        merlao(m, (4.25, 25.7, z), 2.0, 2.2, 1.5, eixo_x=(0, 0, 1))
    # adarve e parapeito de trás
    m.caixa(P, (-3.2, 23.0, 0), (0.42, 1.0, L))
    for i in range(10):
        z = -L + 1.5 + 3.0 * i
        m.caixa(P, (-3.2, 23.9, z), (0.5, 0.55, 0.55), op=SUBTRAIR)
    m.plano(P, (0, -1, 0), (0, -0.4, 0), op=INTERSECTAR)
    alvos = {P: 11000, B: 1500, M: 300, O: 2600}
    return peca(m, (-5.8, -0.5, -L - 0.3), (6.6, 31.0, L + 0.3), 0.12, alvos,
                extra={P: rel_pedra()}, duros=DUROS)


# =============================================================================
#  TORRE — bastião-fornalha octogonal (48 m): talude, fuste com cintas de
#  bronze, câmara da fornalha com quatro bocas acesas, coroa de mata-cães,
#  merlões de chama e a chaminé-coroa no meio da plataforma (y=40.5).
# =============================================================================
def torre():
    m = Modelo(CAMPOS)
    octo(m, P, (0, 0, 0), 8.6, 7.0, -0.5, 10.0)
    octo(m, P, (0, 0, 0), 7.35, 7.35, 9.6, 10.7)
    octo(m, P, (0, 0, 0), 6.6, 6.4, 10.0, 38.8)
    for y in (17.0, 24.0):
        octo(m, P, (0, 0, 0), 6.85, 6.85, y, y + 0.7)
        octo(m, B, (0, 0, 0), 6.7, 6.7, y + 0.7, y + 1.0)
    # pilastras nas quinas (22.5 + 45 i)
    for i in range(8):
        a = math.radians(22.5 + 45.0 * i)
        d = np.array([math.cos(a), 0, math.sin(a)])
        chanfrado(m, P, d * 6.95 + np.array([0, 24.0, 0]), (0.55, 13.5, 0.55), ch=0.12, rot=rot_euler(y=-math.degrees(a)))
    # câmara da fornalha: bocas em arco nas faces 0, 90, 180, 270
    for i in range(4):
        a = math.radians(90.0 * i)
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.cross(d, (0, 1, 0))
        R = rot_euler(y=-math.degrees(a))
        c = d * 6.5 + np.array([0, 30.0, 0])
        m.caixa(P, c, (1.6, 2.2, 1.7), rot=R, op=SUBTRAIR)
        m.cilindro(P, c + np.array([0, 2.2, 0]), 1.6, 1.7, rot=R @ rot_euler(z=90), op=SUBTRAIR)
        m.caixa(M, d * 5.0 + np.array([0, 31.0, 0]), (0.2, 3.6, 1.6), rot=R)
        m.toro(B, d * 6.6 + np.array([0, 32.2, 0]), 1.85, 0.16, rot=R @ rot_euler(z=90))
        for j in range(-2, 3):
            m.caixa(B, d * 6.25 + np.array([0, 30.0, 0]) + t * j * 0.6, (0.07, 2.4, 0.07), rot=R)
        m.caixa(B, d * 6.25 + np.array([0, 29.0, 0]), (0.07, 0.07, 1.6), rot=R)
        # seteiras acesas no fuste e emblemas nas faces diagonais
        m.caixa(P, d * 6.5 + np.array([0, 14.0, 0]), (0.6, 1.6, 0.18), rot=R, op=SUBTRAIR)
        m.caixa(M, d * 6.05 + np.array([0, 14.0, 0]), (0.1, 1.5, 0.16), rot=R)
        a2 = math.radians(45.0 + 90.0 * i)
        d2 = np.array([math.cos(a2), 0, math.sin(a2)])
        coroa_ignar(m, d2 * 6.55 + np.array([0, 30.5, 0]), 1.5, 0.4, frente=d2, n_chamas=5)
    # coroa de mata-cães (mísulas em todas as faces)
    for i in range(8):
        a = math.radians(45.0 * i)
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.cross(d, (0, 1, 0))
        R = rot_euler(y=-math.degrees(a))
        for j, (dx, dy) in enumerate(((0.5, 0.45), (1.0, 0.4), (1.45, 0.38))):
            for s in (-1, 1):
                chanfrado(m, P, d * (6.4 + dx * 0.5) + t * s * 1.6 + np.array([0, 36.4 + j * 0.78, 0]),
                          (dx * 0.5 + 0.05, dy, 0.4), ch=0.05, rot=R)
    octo(m, P, (0, 0, 0), 7.9, 7.9, 38.6, 40.4)
    # parapeito: oito panos sobre as faces, com merlões de chama
    meio = 7.9 * math.tan(math.radians(22.5))
    for i in range(8):
        a = math.radians(45.0 * i)
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.cross(d, (0, 1, 0))
        R = rot_euler(y=-math.degrees(a))
        m.caixa(P, d * 7.45 + np.array([0, 41.1, 0]), (0.45, 0.75, meio + 0.18), rot=R)
        chanfrado(m, P, d * 7.45 + np.array([0, 41.9, 0]), (0.55, 0.1, meio + 0.25), ch=0.04, rot=R)
        merlao(m, d * 7.45 + np.array([0, 42.0, 0]), 2.2, 1.9, 0.9, eixo_x=t)
    # chaminé-coroa central
    octo(m, P, (0, 0, 0), 3.0, 2.3, 40.2, 48.0)
    octo(m, B, (0, 0, 0), 2.6, 2.6, 47.6, 48.4)
    octo(m, P, (0, 0, 0), 1.7, 1.7, 46.0, 48.6)
    for i in range(8):
        a = math.radians(45.0 * i)
        d = np.array([math.cos(a), 0, math.sin(a)])
        b = d * 2.3 + np.array([0, 48.2, 0])
        pontudo(m, B, b, b + d * 0.9 + np.array([0, 2.8, 0]), 0.36, 0.22, np.cross(d, (0, 1, 0)))
    m.cilindro(M, (0, 47.6, 0), 0.6, 1.65)
    alvos = {P: 14000, B: 2600, M: 600, O: 3200}
    return peca(m, (-9.2, -0.6, -9.2), (9.2, 52.0, 9.2), 0.12, alvos, extra={P: rel_pedra()}, duros=DUROS)


# =============================================================================
#  ARCO — portal da cidadela: dois pilares com talude e pilastras de chama,
#  arco ogival (vão de 40 m, nascença em y=24, fecho em ~48.5), arquivolta de
#  aduelas, fecho com a coroa de Ignar, grade levadiça de bronze recolhida,
#  ático com merlões de chama. Vão em X; espessura em Z (frente -Z e +Z).
# =============================================================================
def arco():
    m = Modelo(CAMPOS)
    W, Z = 31.0, 7.0
    c_, R_ = 5.0, 25.0       # centros dos arcos (+/-c) e raio
    YN = 24.0                # nascença
    rotz = rot_euler(x=90)   # cilindro com eixo em Z
    # bloco cheio: pilares + tímpano (acima do arco)
    for s in (-1, 1):
        m.caixa(P, (s * 25.5, 27.0, 0), (5.5, 27.0, Z))
        # talude dos pilares
        m.caixa(P, (s * 25.5, 3.5, 0), (6.8, 3.5, Z + 1.2), op=TEMP_INICIO)
        m.plano(P, unit((s * 7.0, 1.3, 0)), (s * 32.3, 0, 0), op=TEMP_INTERSECTAR)
        m.plano(P, unit((-s * 7.0, 1.3, 0)), (s * 18.7, 0, 0), op=TEMP_INTERSECTAR)
        for sz in (-1, 1):
            m.plano(P, unit((0, 1.3, sz * 7.0)), (0, 0, sz * (Z + 1.2)), op=TEMP_INTERSECTAR)
        m.gravar(P)
        chanfrado(m, P, (s * 25.5, 7.2, 0), (6.0, 0.4, Z + 0.45), ch=0.15)
    for cc in (-c_, c_):
        m.caixa(P, (0, 40.0, 0), (20.5, 16.0, Z), op=TEMP_INICIO)
        m.cilindro(P, (cc, YN, 0), Z + 1.0, R_, rot=rotz, op=TEMP_SUBTRAIR)
        m.gravar(P)
    # arquivolta: anel ogival saliente (aduelas) dos dois lados
    for cc in (-c_, c_):
        m.cilindro(P, (-cc, YN, 0), Z + 1.1, R_ + 3.2, rot=rotz, op=TEMP_INICIO)
        m.cilindro(P, (cc, YN, 0), Z + 1.1, R_ + 3.2, rot=rotz, op=TEMP_INTERSECTAR)
        m.cilindro(P, (cc, YN, 0), Z + 2.0, R_, rot=rotz, op=TEMP_SUBTRAIR)
        m.plano(P, (0, -1, 0), (0, YN, 0), op=TEMP_INTERSECTAR)
        m.gravar(P)
    # juntas radiais das aduelas (cortes finos só na arquivolta saliente)
    for lado in (-1, 1):
        cc = -lado * c_
        for i in range(3, 15):
            ang = math.radians(90.0 - i * 5.3)
            d = np.array([lado * math.cos(ang), math.sin(ang), 0])
            tg = np.array([-d[1], d[0], 0.0])
            p = np.array([cc, YN, 0]) + d * (R_ + 1.6)
            if p[1] < YN + 0.3:
                continue
            for sz in (-1, 1):
                m.caixa(P, p + np.array([0, 0, sz * (Z + 0.9)]), (0.07, 1.75, 0.35),
                        rot=base_y(d, tg), op=SUBTRAIR)
    # impostas (nascença) e colunelos de obsidiana no intradorso
    for s in (-1, 1):
        chanfrado(m, P, (s * 20.6, YN - 0.4, 0), (1.4, 0.7, Z + 1.3), ch=0.2)
        for sz in (-1, 1):
            m.caixa(P, (s * 20.0, 12.0, sz * (Z - 0.2)), (0.9, 12.0, 0.9), op=SUBTRAIR)
            chanfrado(m, O, (s * 20.0, 12.0, sz * (Z - 0.25)), (0.5, 11.6, 0.5), ch=0.18)
    # fecho com a coroa de Ignar (dos dois lados)
    for sz in (-1, 1):
        chanfrado(m, P, (0, YN + 24.4, sz * (Z + 0.4)), (2.6, 3.6, 1.3), ch=0.25)
        coroa_ignar(m, (0, YN + 24.6, sz * (Z + 1.7)), 3.4, 0.9, frente=(0, 0, sz))
    # grade levadiça recolhida no alto do vão
    for i in range(-9, 10):
        x = i * 2.0
        topo = YN + math.sqrt(max(R_ * R_ - (abs(x) + c_) ** 2, 0.0)) - 0.4
        if topo < YN + 6.0:
            continue
        base = max(YN + 12.0, topo - 9.0)
        m.caixa(B, (x, (base + topo) * 0.5, 0), (0.16, (topo - base) * 0.5, 0.16))
        pontudo(m, B, (x, base + 0.2, 0), (x, base - 1.6, 0), 0.24, 0.24, (1, 0, 0))
    for y in (YN + 13.0, YN + 16.0, YN + 19.0):
        half = math.sqrt(max(R_ * R_ - (y - YN) ** 2, 0.0)) - c_ - 0.3
        if half > 1.0:
            m.caixa(B, (0, y, 0), (half, 0.14, 0.2))
    # pilastras de chama nas faces dos pilares
    for s in (-1, 1):
        for sz in (-1, 1):
            for dx in (-2.6, 2.6):
                x = s * 25.5 + dx
                m.caixa(P, (x, 27.0, sz * (Z + 0.45)), (0.8, 19.0, 0.5), op=TEMP_INICIO)
                m.plano(P, unit((0, 1, sz * 0.02)), (x, 46.0, 0), op=TEMP_INTERSECTAR)
                m.gravar(P)
                chama(m, (x, 46.0, sz * (Z + 0.45)), 4.2, 1.9, 1.0, eixo=(1, 0, 0))
            # nicho com braseiro aceso entre as pilastras
            m.caixa(P, (s * 25.5, 15.0, sz * (Z + 0.1)), (1.3, 3.0, 0.9), op=SUBTRAIR)
            m.cilindro(P, (s * 25.5, 18.0, sz * (Z + 0.1)), 0.9, 1.3, rot=rotz, op=SUBTRAIR)
            m.caixa(M, (s * 25.5, 14.0, sz * (Z - 0.55)), (1.0, 1.2, 0.2))
            chanfrado(m, B, (s * 25.5, 12.3, sz * (Z - 0.2)), (1.1, 0.3, 0.55), ch=0.08)
    # ático com cornija e merlões de chama
    chanfrado(m, P, (0, 54.6, 0), (31.6, 0.6, Z + 0.7), ch=0.2)
    for i in range(12):
        x = -27.5 + 5.0 * i
        for sz in (-1, 1):
            merlao(m, (x, 55.2, sz * (Z - 0.4)), 2.4, 2.5, 1.2, eixo_x=(1, 0, 0))
    m.caixa(P, (0, 56.2, 0), (31.0, 1.0, Z - 1.3))
    m.plano(P, (0, -1, 0), (0, -0.4, 0), op=INTERSECTAR)
    alvos = {P: 22000, B: 3600, M: 400, O: 6000}
    return peca(m, (-34.0, -0.5, -Z - 3.0), (34.0, 64.0, Z + 3.0), 0.15, alvos, extra={P: rel_pedra()}, duros=DUROS)


# =============================================================================
#  PONTE sobre o canal: tabuleiro reto de 68 m em X (origem no centro, embaixo
#  do tabuleiro), arcos laterais apoiados em pilares fora do corredor de voo,
#  guarda-corpo com merlões de chama baixos e lanternas nos pilares.
# =============================================================================
def ponte():
    m = Modelo(CAMPOS)
    LX, LZ = 34.0, 3.6
    chanfrado(m, P, (0, 1.1, 0), (LX, 1.1, LZ), ch=0.18)
    # vigas transversais embaixo e frisos laterais
    for i in range(-8, 9):
        chanfrado(m, P, (i * 4.0, -0.35, 0), (0.35, 0.45, LZ - 0.2), ch=0.08)
    for sz in (-1, 1):
        chanfrado(m, P, (0, 1.6, sz * (LZ + 0.15)), (LX, 0.32, 0.25), ch=0.08)
        m.caixa(B, (0, 0.65, sz * (LZ + 0.05)), (LX - 0.5, 0.12, 0.08))
        # guarda-corpo vazado
        m.caixa(P, (0, 2.9, sz * (LZ - 0.25)), (LX, 0.75, 0.25))
        for i in range(-16, 17):
            m.caixa(P, (i * 2.0, 2.75, sz * (LZ - 0.25)), (0.55, 0.42, 0.4), op=SUBTRAIR)
        chanfrado(m, P, (0, 3.75, sz * (LZ - 0.25)), (LX, 0.12, 0.34), ch=0.05)
        for i in range(-3, 4):
            merlao(m, (i * 9.0, 3.85, sz * (LZ - 0.25)), 1.0, 0.8, 0.5, eixo_x=(1, 0, 0))
    # pilares e arcos laterais (|x| > 18)
    for s in (-1, 1):
        chanfrado(m, P, (s * 30.0, -12.0, 0), (2.6, 12.5, LZ + 0.6), ch=0.25)
        chanfrado(m, P, (s * 30.0, -1.2, 0), (3.0, 0.5, LZ + 0.9), ch=0.15)
        m.caixa(P, (s * 24.0, -4.5, 0), (6.0, 4.5, LZ - 0.4), op=TEMP_INICIO)
        m.cilindro(P, (s * 18.5, -12.5, 0), LZ + 1.0, 11.0, rot=rot_euler(x=90), op=TEMP_SUBTRAIR)
        m.gravar(P)
        # lanternas: poste com cesto de fogo
        for sz in (-1, 1):
            chanfrado(m, P, (s * 30.0, 4.6, sz * (LZ - 0.2)), (0.6, 1.4, 0.6), ch=0.1)
            m.cilindro(B, (s * 30.0, 6.3, sz * (LZ - 0.2)), 0.3, 0.7)
            for j in range(6):
                a = math.radians(60 * j)
                d = np.array([math.cos(a), 0, math.sin(a)])
                b = np.array([s * 30.0, 6.4, sz * (LZ - 0.2)]) + d * 0.5
                pontudo(m, B, b, b + d * 0.5 + np.array([0, 1.4, 0]), 0.14, 0.1, np.cross(d, (0, 1, 0)))
            m.octaedro(M, (s * 30.0, 7.1, sz * (LZ - 0.2)), 0.55)
    # emblema no centro (dos dois lados)
    for sz in (-1, 1):
        coroa_ignar(m, (0, 1.2, sz * (LZ + 0.45)), 1.25, 0.35, frente=(0, 0, sz))
    alvos = {P: 9000, B: 1800, M: 200, O: 1200}
    return peca(m, (-36.5, -24.7, -LZ - 1.5), (36.5, 9.2, LZ + 1.5), 0.12, alvos, extra={P: rel_pedra()}, duros=DUROS)


# =============================================================================
#  BRASEIRO: pedestal octogonal, tripé de bronze e bacia com brasas e chamas.
# =============================================================================
def braseiro():
    m = Modelo(CAMPOS)
    octo(m, P, (0, 0, 0), 1.6, 1.35, -0.2, 2.4)
    octo(m, P, (0, 0, 0), 1.75, 1.75, 2.3, 2.75)
    octo(m, B, (0, 0, 0), 1.5, 1.5, 0.9, 1.15)
    for i in range(3):
        a = math.radians(120 * i + 30)
        d = np.array([math.cos(a), 0, math.sin(a)])
        pts = [d * 0.9 + np.array([0, 2.7, 0]), d * 1.35 + np.array([0, 3.8, 0]), d * 1.1 + np.array([0, 5.0, 0]), d * 1.4 + np.array([0, 5.8, 0])]
        ignea.tubo(m, B, pts, [0.16, 0.14, 0.13, 0.12], k=0.05)
        pontudo(m, B, pts[-1], pts[-1] + d * 0.3 + np.array([0, 0.9, 0]), 0.14, 0.1, np.cross(d, (0, 1, 0)))
    m.cilindro(B, (0, 4.1, 0), 0.25, 0.4)
    # bacia: tronco octogonal oco
    octo(m, B, (0, 0, 0), 0.9, 1.75, 5.0, 6.3)
    octo(m, B, (0, 0, 0), 1.85, 1.85, 6.2, 6.45)
    m.caixa(B, (0, 6.4, 0), (1.55, 0.55, 1.55), op=SUBTRAIR)
    # brasas e línguas de fogo (magma)
    rng = np.random.default_rng(7)
    for i in range(9):
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(0, 1.0)
        c = np.array([math.cos(a) * r, 6.0, math.sin(a) * r])
        ignea.bloco(m, M, c, (0.35, 0.25, 0.3), giro=40.0)
    for i in range(6):
        a = math.radians(60 * i + 15)
        d = np.array([math.cos(a), 0, math.sin(a)])
        b = d * 0.6 + np.array([0, 6.0, 0])
        meio = b + np.array([0, 1.0, 0]) - d * 0.2
        pontudo(m, M, b, meio, 0.42, 0.3, np.cross(d, (0, 1, 0)))
        pontudo(m, M, meio - np.array([0, 0.2, 0]), meio + np.array([0, 1.2, 0]) + d * 0.15, 0.26, 0.2, np.cross(d, (0, 1, 0)))
    pontudo(m, M, (0, 6.0, 0), (0.1, 8.6, 0), 0.55, 0.45, (1, 0, 0))
    alvos = {P: 1400, B: 2400, M: 900}
    return peca(m, (-2.3, -0.3, -2.3), (2.3, 8.9, 2.3), 0.035, alvos, extra={P: rel_pedra(amp=0.03, freq=1.4)}, duros=DUROS)


# =============================================================================
#  CASAS-FORJA (bairro dos escravos)
# =============================================================================
def casa(i):
    m = Modelo(CAMPOS)
    if i == 0:
        # salão de forja: corpo com talude, telhado em degraus, chaminé acesa
        m.caixa(P, (0, 3.5, 0), (7.4, 3.6, 5.2), op=TEMP_INICIO)
        for s in (-1, 1):
            m.plano(P, unit((s * 9.0, 0.6, 0)), (s * 7.4, 0, 0), op=TEMP_INTERSECTAR)
            m.plano(P, unit((0, 0.6, s * 9.0)), (0, 0, s * 5.2), op=TEMP_INTERSECTAR)
        m.gravar(P)
        chanfrado(m, P, (0, 7.2, 0), (7.2, 0.35, 5.0), ch=0.12)
        chanfrado(m, P, (0, 8.1, 0), (5.8, 0.6, 3.8), ch=0.12)
        chanfrado(m, P, (0, 9.2, 0), (4.2, 0.55, 2.6), ch=0.12)
        # chaminé
        chanfrado(m, P, (4.8, 10.5, 1.6), (1.4, 4.0, 1.4), ch=0.12)
        chanfrado(m, P, (4.8, 14.6, 1.6), (1.7, 0.35, 1.7), ch=0.1)
        m.caixa(P, (4.8, 14.8, 1.6), (0.9, 0.6, 0.9), op=SUBTRAIR)
        m.caixa(M, (4.8, 14.1, 1.6), (0.92, 0.2, 0.92))
        # porta da fornalha (arco aceso) e janelas com grade
        m.caixa(P, (0, 2.0, -5.0), (1.6, 2.1, 0.9), op=SUBTRAIR)
        m.cilindro(P, (0, 4.1, -5.0), 0.9, 1.6, rot=rot_euler(x=90), op=SUBTRAIR)
        m.caixa(M, (0, 2.6, -4.3), (1.5, 2.4, 0.15))
        m.toro(B, (0, 4.1, -5.15), 1.7, 0.12, rot=rot_euler(x=90))
        for x in (-4.6, 4.6):
            m.caixa(P, (x, 4.3, -5.0), (0.8, 1.1, 0.9), op=SUBTRAIR)
            m.caixa(M, (x, 4.3, -4.45), (0.75, 1.0, 0.12))
            for j in range(-1, 2):
                m.caixa(F, (x + j * 0.4, 4.3, -4.85), (0.06, 1.1, 0.06))
        bmax = (8.6, 15.6, 6.4)
        alvos = {P: 4200, B: 500, M: 300, F: 300}
        return peca(m, (-8.6, -0.4, -6.4), bmax, 0.08, alvos, extra={P: rel_pedra(amp=0.04)}, duros=DUROS)
    # torre-casa: tronco com talude, cobertura com merlões e chaminé
    m.caixa(P, (0, 7.0, 0), (4.4, 7.2, 4.4), op=TEMP_INICIO)
    for s in (-1, 1):
        m.plano(P, unit((s * 14.0, 0.7, 0)), (s * 4.4, 0, 0), op=TEMP_INTERSECTAR)
        m.plano(P, unit((0, 0.7, s * 14.0)), (0, 0, s * 4.4), op=TEMP_INTERSECTAR)
    m.gravar(P)
    chanfrado(m, P, (0, 14.4, 0), (4.0, 0.35, 4.0), ch=0.1)
    for (x, z) in ((-3.2, -3.2), (3.2, -3.2), (-3.2, 3.2), (3.2, 3.2), (0, -3.2), (0, 3.2), (-3.2, 0), (3.2, 0)):
        chanfrado(m, P, (x, 15.4, z), (0.65, 0.7, 0.65), ch=0.1)
    m.caixa(P, (0, 15.0, 0), (3.0, 0.5, 3.0), op=SUBTRAIR)
    chanfrado(m, P, (1.4, 17.0, 1.2), (0.9, 2.5, 0.9), ch=0.1)
    m.caixa(P, (1.4, 19.3, 1.2), (0.55, 0.5, 0.55), op=SUBTRAIR)
    m.caixa(M, (1.4, 18.8, 1.2), (0.56, 0.15, 0.56))
    for y in (4.0, 9.5):
        for s in (-1, 1):
            m.caixa(P, (s * 1.3, y, -4.2), (0.45, 1.0, 0.8), op=SUBTRAIR)
            m.caixa(M, (s * 1.3, y, -3.6), (0.42, 0.95, 0.1))
            m.caixa(P, (4.2, y, s * 1.3), (0.8, 1.0, 0.45), op=SUBTRAIR)
            m.caixa(M, (3.6, y, s * 1.3), (0.1, 0.95, 0.42))
    m.caixa(B, (0, 12.0, 0), (4.25, 0.18, 4.25))
    m.caixa(B, (0, 12.0, 0), (4.05, 0.4, 4.05), op=SUBTRAIR)
    alvos = {P: 3800, B: 300, M: 200}
    return peca(m, (-5.4, -0.4, -5.4), (5.4, 20.2, 5.4), 0.08, alvos, extra={P: rel_pedra(amp=0.04)}, duros=DUROS)


# =============================================================================
#  TRONO-FORNALHA de Ignar (frente +Z): zigurate de três terraços, escadaria,
#  nicho do trono, cachoeiras de lava, chaminés-chifre e a coroa no topo.
# =============================================================================
def trono():
    m = Modelo(CAMPOS)
    # terraços com talude
    for (hx, hz, y0, y1) in ((70.0, 30.0, -1.0, 24.0), (52.0, 24.0, 24.0, 48.0), (34.0, 18.0, 48.0, 72.0)):
        m.caixa(P, (0, (y0 + y1) * 0.5, 0), (hx, (y1 - y0) * 0.5, hz), op=TEMP_INICIO)
        h = y1 - y0
        for s in (-1, 1):
            m.plano(P, unit((s * h, 4.0, 0)), (s * hx, y0, 0), op=TEMP_INTERSECTAR)
            m.plano(P, unit((0, 4.0, s * h)), (0, y0, s * hz), op=TEMP_INTERSECTAR)
        m.gravar(P)
        chanfrado(m, P, (0, y1 + 0.6, 0), (hx - 3.0, 0.9, hz - 3.0), ch=0.4)
        # merlões de chama na borda frontal do terraço
        n = int((hx - 6) / 6)
        for i in range(-n, n + 1):
            if abs(i * 6.0) < 9.0:
                continue
            merlao(m, (i * 6.0, y1 + 1.4, hz - 4.0), 2.6, 2.6, 1.4, eixo_x=(1, 0, 0))
    # escadaria central (frente +Z)
    for i in range(24):
        y = i * 2.0
        z = 30.0 + 4.0 - i * (16.0 / 24.0) * 2.0
        chanfrado(m, P, (0, y + 1.0, z), (7.5, 1.0, 1.4), ch=0.15)
    for s in (-1, 1):
        m.caixa(P, (s * 8.6, 24.0, 22.0), (1.2, 24.0, 12.0), op=TEMP_INICIO)
        m.plano(P, unit((0, 1.0, 0.75)), (0, 48.0, 18.0), op=TEMP_INTERSECTAR)
        m.gravar(P)
    # nicho do trono no terceiro terraço
    m.caixa(P, (0, 62.0, 16.0), (11.0, 13.0, 6.0), op=SUBTRAIR)
    m.cilindro(P, (0, 75.0, 16.0), 6.0, 11.0, rot=rot_euler(x=90), op=SUBTRAIR)
    chanfrado(m, O, (0, 51.5, 12.0), (7.0, 3.5, 3.5), ch=0.4)
    chanfrado(m, O, (0, 64.0, 9.5), (6.0, 12.0, 1.2), ch=0.4)
    for j in range(5):
        x = -5.0 + j * 2.5
        pontudo(m, O, (x, 75.0, 9.5), (x * 1.2, 80.0 + (3.0 if j == 2 else 0.0), 9.0), 1.0, 0.7, (1, 0, 0))
    m.caixa(M, (0, 62.0, 10.6), (9.0, 11.0, 0.3))
    # cachoeiras de lava saindo das bocas dos terraços
    for s in (-1, 1):
        for (x, y0, z0) in ((30.0, 46.0, 24.0), (44.0, 22.0, 30.0)):
            m.caixa(P, (s * x, y0 - 1.0, z0), (2.4, 2.2, 1.6), op=SUBTRAIR)
            ignea.tubo(m, M, [(s * x, y0 - 1.0, z0 - 0.5), (s * x, y0 - 2.5, z0 + 2.0), (s * x, y0 - 12.0, z0 + 4.5), (s * x, max(y0 - 26.0, -1.0), z0 + 6.0)],
                       [1.6, 1.9, 2.3, 2.8], k=0.6)
    # chaminés-chifre
    for s in (-1, 1):
        base = np.array([s * 58.0, 20.0, -6.0])
        for j in range(8):
            t0 = j / 8.0
            t1 = (j + 1) / 8.0
            p0 = base + np.array([s * 14.0 * t0 ** 2, 90.0 * t0, -6.0 * t0])
            p1 = base + np.array([s * 14.0 * t1 ** 2, 90.0 * t1, -6.0 * t1])
            r0 = 9.0 - 4.5 * t0
            r1 = 9.0 - 4.5 * t1
            d = unit(p1 - p0)
            R = base_y(d, (1, 0, 0))
            m.entrar(p0, R)
            octo(m, P, (0, 0, 0), r0, r1, 0.0, np.linalg.norm(p1 - p0) + 0.6)
            octo(m, B, (0, 0, 0), r0 + 0.35, r0 + 0.35, 0.0, 0.9)
            m.sair()
            if j % 2 == 1:
                m.caixa(P, p0 + np.array([0, 0, 1.0]) * r0, (1.2, 4.0, 1.6), op=SUBTRAIR)
                m.caixa(M, p0 + np.array([0, 0, 1.0]) * (r0 - 1.2), (1.0, 3.8, 0.3))
        topo = base + np.array([s * 14.0, 90.0, -6.0])
        m.cilindro(M, topo + np.array([0, 0.2, 0]), 0.8, 3.6)
        for j in range(8):
            a = math.radians(45 * j)
            d = np.array([math.cos(a), 0, math.sin(a)])
            b = topo + d * 4.2
            pontudo(m, B, b, b + d * 1.8 + np.array([0, 6.0, 0]), 0.9, 0.6, np.cross(d, (0, 1, 0)))
    # coroa no alto do zigurate
    coroa = np.array([0, 72.0, -4.0])
    octo(m, B, coroa, 15.0, 15.0, 0.0, 2.4)
    octo(m, P, coroa, 12.0, 12.0, -0.5, 2.6)
    for j in range(12):
        a = math.radians(30 * j)
        d = np.array([math.cos(a), 0, math.sin(a)])
        b = coroa + d * 13.5 + np.array([0, 2.0, 0])
        alt = 14.0 if j % 2 == 0 else 9.0
        pontudo(m, B, b, b + d * 2.5 + np.array([0, alt, 0]), 2.2, 1.4, np.cross(d, (0, 1, 0)))
    m.cilindro(M, coroa + np.array([0, 2.4, 0]), 0.3, 11.5)
    alvos = {P: 22000, B: 5000, M: 1500, O: 3000}
    return peca(m, (-82.0, -1.5, -38.0), (82.0, 126.0, 46.0), 0.4, alvos, extra={P: rel_pedra(amp=0.12, freq=0.2)}, duros=DUROS)


# =============================================================================
#  ESTANDARTE (origem no topo da haste): tecido pesado com a coroa de Ignar
#  aplicada em bronze, bainha recortada e peso de bronze na ponta.
# =============================================================================
def estandarte():
    m = Modelo(CAMPOS)
    m.cilindro(B, (0, 0, 0), 2.2, 0.12, rot=rot_euler(z=90))
    for s in (-1, 1):
        pontudo(m, B, (s * 2.1, 0, 0), (s * 2.8, 0.15, 0), 0.2, 0.2, (0, 0, 1))
    pontudo(m, B, (0, 0.05, 0), (0, 1.1, 0), 0.22, 0.18, (1, 0, 0))
    # tecido: fita com pregas (ondula em Z)
    for j in range(13):
        x = -1.8 + j * 0.3
        pts = []
        for k in range(12):
            y = -0.2 - k * 0.9
            z = math.sin(x * 2.4 + k * 0.35) * 0.12 + math.sin(k * 0.7) * 0.08
            pts.append((x, y, z))
        larg = [0.34] * 12
        m.fita(T, pts, larg, 0.12, eixo_largura=(1, 0, 0), k=0.06)
    # bainha em cauda de andorinha
    m.caixa(T, (0, -10.4, 0), (0.9, 1.0, 0.6), rot=rot_euler(z=45), op=SUBTRAIR)
    m.caixa(B, (0, -9.3, 0.06), (1.95, 0.1, 0.12))
    coroa_ignar(m, (0, -4.0, 0.16), 1.2, 0.16, frente=(0, 0, 1), n_chamas=5)
    alvos = {T: 1400, B: 900, M: 60}
    return peca(m, (-3.0, -11.4, -0.7), (3.0, 1.3, 0.7), 0.03, alvos, duros=DUROS)


# =============================================================================
#  GAIOLA de bronze da elite (centro em y=0): base octogonal com espinhos,
#  grades, cintas, cúpula de nervuras e argola no topo.
# =============================================================================
def gaiola():
    m = Modelo(CAMPOS)
    octo(m, B, (0, 0, 0), 1.75, 1.75, -2.35, -2.05)
    octo(m, F, (0, 0, 0), 1.55, 1.55, -2.45, -2.3)
    for i in range(8):
        a = math.radians(22.5 + 45 * i)
        d = np.array([math.cos(a), 0, math.sin(a)])
        pontudo(m, B, d * 1.2 + np.array([0, -2.3, 0]), d * 1.4 + np.array([0, -3.1, 0]), 0.2, 0.16, np.cross(d, (0, 1, 0)))
    pontudo(m, B, (0, -2.3, 0), (0, -3.4, 0), 0.32, 0.32, (1, 0, 0))
    for i in range(16):
        a = math.radians(22.5 * i)
        d = np.array([math.cos(a), 0, math.sin(a)])
        topo = d * 1.62 + np.array([0, 1.2, 0])
        m.caixa(B, d * 1.65 + np.array([0, -0.45, 0]), (0.05, 1.65, 0.05), rot=rot_euler(y=-math.degrees(a)))
        # nervura da cúpula até a coroa
        pts = [topo, d * 1.35 + np.array([0, 2.0, 0]), d * 0.7 + np.array([0, 2.55, 0]), d * 0.25 + np.array([0, 2.7, 0])]
        if i % 2 == 0:
            ignea.tubo(m, B, pts, [0.06, 0.06, 0.055, 0.05], k=0.02)
    meio = 1.7 * math.tan(math.radians(22.5))
    for y in (-2.0, -0.2, 1.2):
        for i in range(8):
            a = math.radians(45 * i)
            d = np.array([math.cos(a), 0, math.sin(a)])
            m.caixa(B, d * 1.7 + np.array([0, y, 0]), (0.05, 0.09, meio + 0.04), rot=rot_euler(y=-math.degrees(a)))
    m.toro(B, (0, 2.72, 0), 0.32, 0.08)
    m.toro(F, (0, 3.15, 0), 0.24, 0.07, rot=rot_euler(x=90))
    for i in range(6):
        a = math.radians(60 * i)
        d = np.array([math.cos(a), 0, math.sin(a)])
        pontudo(m, B, d * 0.3 + np.array([0, 2.72, 0]), d * 0.5 + np.array([0, 3.25, 0]), 0.09, 0.07, np.cross(d, (0, 1, 0)))
    # cadeado de ferro e chapa com a coroa de Ignar
    m.caixa(F, (0, -0.3, -1.72), (0.22, 0.28, 0.1))
    m.toro(F, (0, -0.02, -1.72), 0.14, 0.04, rot=rot_euler(x=90))
    alvos = {B: 8000, F: 700}
    return peca(m, (-2.1, -3.6, -2.1), (2.1, 3.5, 2.1), 0.025, alvos, duros=DUROS)


# =============================================================================
#  PEDESTAL das estátuas de Ignar (topo em y=8): três degraus, faixa de bronze
#  com chamas nas quinas e a coroa no meio das faces.
# =============================================================================
def pedestal():
    m = Modelo(CAMPOS)
    chanfrado(m, P, (0, 0.8, 0), (6.6, 1.1, 6.6), ch=0.2)
    chanfrado(m, P, (0, 2.2, 0), (5.9, 0.6, 5.9), ch=0.15)
    m.caixa(P, (0, 5.0, 0), (5.2, 2.6, 5.2), op=TEMP_INICIO)
    for s in (-1, 1):
        m.plano(P, unit((s * 10.0, 0.5, 0)), (s * 5.2, 2.4, 0), op=TEMP_INTERSECTAR)
        m.plano(P, unit((0, 0.5, s * 10.0)), (0, 2.4, s * 5.2), op=TEMP_INTERSECTAR)
    m.gravar(P)
    chanfrado(m, P, (0, 7.75, 0), (5.6, 0.32, 5.6), ch=0.12)
    m.caixa(B, (0, 6.85, 0), (5.25, 0.2, 5.25))
    for sx in (-1, 1):
        for sz in (-1, 1):
            chama(m, (sx * 5.3, 8.05, sz * 5.3), 2.2, 1.2, 0.8, eixo=unit((sx, 0, -sz)), campo=B)
    for a in range(4):
        d = np.array([math.cos(a * math.pi / 2), 0, math.sin(a * math.pi / 2)])
        coroa_ignar(m, d * 5.05 + np.array([0, 4.6, 0]), 1.4, 0.3, frente=d, n_chamas=5)
    alvos = {P: 2600, B: 2200, M: 120}
    return peca(m, (-7.2, -0.4, -7.2), (7.2, 10.6, 7.2), 0.07, alvos, extra={P: rel_pedra(amp=0.04)}, duros=DUROS)


PECAS = {
    "cais": cais, "muralha": muralha, "torre": torre, "arco": arco, "ponte": ponte,
    "braseiro": braseiro, "casa0": lambda: casa(0), "casa1": lambda: casa(1), "trono": trono,
    "estandarte": estandarte, "gaiola": gaiola, "pedestal": pedestal,
}

ORCAMENTO = {
    "cais": 7000, "muralha": 10000, "torre": 14000, "arco": 26000, "ponte": 9000, "braseiro": 3200,
    "casa0": 4200, "casa1": 3600, "trono": 30000, "estandarte": 1800, "gaiola": 7000, "pedestal": 3600,
}


# =============================================================================
#  Malha, cache e exportação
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

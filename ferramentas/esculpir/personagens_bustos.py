"""
GALÁXIA X — bustos de Vega, Lira e dos três Imperadores Supremos.

Mesmo princípio dos pilotos: roupa esculpida como superfície dura (cortes e
uniões secas, chanfros, costuras finas) sobre o tronco anatômico, nas
coordenadas da cabeça (dm). Só a parte de cima (busto) é malhada.

Campos (materiais):
  Vega (almirante): farda (azul-marinho), ouro (botões, dragonas, alamar),
      fita (barra de condecorações), insignia (prata)
  Lira (oficial de campo): jaqueta (oliva), camisa, metal (zíper, botões),
      acessorio (fone com microfone, na cabeça)
  Imperadores: armadura (bronze escuro), manto (veludo), ouro, joia;
      coroa (na cabeça)
"""
import math
import os
import time

import numpy as np

import humano_sdf as H
import personagens_piloto as PP
from personagens_piloto import _tronco, _braco, esqueleto, Y0, nzv
from sdf import Modelo, rot_euler, base_y, SUBTRAIR, TEMP_INICIO, TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR

CAMPOS = {
    "vega": ["farda", "ouro", "fita", "insignia", "camisa"],
    "lira": ["jaqueta", "camisa", "metal", "insignia"],
    "imperador_1": ["armadura", "manto", "ouro", "joia"],
    "imperador_2": ["armadura", "manto", "ouro", "joia"],
    "imperador_3": ["armadura", "manto", "ouro", "joia"],
}


def _base(m, campo, J, inf):
    """Tronco + ombros + braços (até o cotovelo) vestidos, inflados de 'inf'."""
    k, mx, Hh = J.k, J.mx, J.H
    _tronco(m, campo, J, inf=inf, partes=("torax", "peito", "escap", "dorsal", "abd"))
    m.cone(campo, (0, 0.865 * Hh, 0.1 * k), (0, 0.8 * Hh, 0.15 * k), mx(0.6, 0.53) * k + inf, mx(0.7, 0.6) * k + inf, k=0.2 * k)
    for sx in (-1, 1):
        m.cone(campo, (sx * 0.3 * k, 0.846 * Hh, 0.32 * k), J.acromio[sx] + np.array([-sx * 0.15 * k, 0, 0]), mx(0.5, 0.42) * k + inf,
               0.34 * k + inf, k=0.35 * k)
        _braco(m, campo, J, sx, inf=inf)


def _gola_alta(m, campo, J, altura=0.5, folga=0.0, aberta=0.06):
    k, mx, Hh = J.k, J.mx, J.H
    gy = 0.841 * Hh
    rg = mx(0.8, 0.72) * k + folga
    m.cilindro(campo, (0, gy, 0.12 * k), altura * k, rg, arred=0.02 * k, op=TEMP_INICIO)
    m.cilindro(campo, (0, gy + 0.4 * k, 0.12 * k), altura * k, rg - 0.1 * k, op=TEMP_SUBTRAIR)
    m.plano(campo, nzv((0, 1, -0.3)), (0, gy + (altura - 0.08) * k, 0.12 * k), op=TEMP_INTERSECTAR)
    if aberta > 0:
        m.caixa(campo, (0, gy + 0.32 * k, -rg), (aberta * k, 0.3 * k, 0.2 * k), op=TEMP_SUBTRAIR)
    m.gravar(campo, k=0.0)
    return gy, rg


# -----------------------------------------------------------------------------
#  VEGA — farda de almirante
# -----------------------------------------------------------------------------
def farda_vega(quem, e):
    J = esqueleto(quem)
    k, mx, Hh = J.k, J.mx, J.H
    m = Modelo(CAMPOS["vega"])
    m.entrar((0, -Y0(quem, e), 0))
    F = "farda"
    _base(m, F, J, 0.07 * k)
    # trespasse (abotoamento duplo): aba da frente com quina viva na diagonal
    _tronco(m, F, J, inf=0.1 * k, op=TEMP_INICIO, partes=("torax", "peito", "abd"))
    m.plano(F, nzv((-1, 0, -0.1)), (0.3 * k, 0, 0), op=TEMP_INTERSECTAR)
    m.plano(F, (0, 0, 1), (0, 0, -0.2 * k), op=TEMP_INTERSECTAR)
    m.plano(F, nzv((0.25, 1, 0)), (0, 0.82 * Hh, 0), op=TEMP_INTERSECTAR)
    m.gravar(F, k=0.0)
    gy, rg = _gola_alta(m, F, J, altura=0.52, folga=0.06, aberta=0.05)
    # vivo dourado no alto da gola e na borda do trespasse
    m.toro("ouro", (0, gy + 0.4 * k, 0.12 * k), rg - 0.02 * k, 0.018 * k, rot=rot_euler(x=17))
    # botões dourados (duas colunas)
    for i in range(3):
        y = (0.775 - i * 0.042) * Hh
        for x in (-0.42, 0.42):
            zf = _frente(J, x * k, y) - 0.105 * k
            m.cilindro("ouro", (x * k, y, zf), 0.022 * k, 0.07 * k, arred=0.015 * k, rot=rot_euler(x=90))
            m.esfera("ouro", (x * k, y, zf - 0.02 * k), 0.045 * k, k=0.01 * k)
    # dragonas: placa dourada sobre o ombro, três estrelas e franjas
    for sx in (-1, 1):
        a = J.acromio[sx]
        ini = np.array([sx * 0.55 * k, 0.835 * Hh, 0.15 * k])
        fim = a + np.array([sx * 0.05 * k, 0.12 * k, 0.0])
        d = nzv(fim - ini)
        meio = (ini + fim) * 0.5 + np.array([0, 0.12 * k, 0])
        m.caixa(F, meio, (np.linalg.norm(fim - ini) * 0.5, 0.04 * k, 0.26 * k), arred=0.02 * k, rot=base_y((0, 1, 0), d))
        m.caixa("ouro", meio + np.array([0, 0.045 * k, 0]), (np.linalg.norm(fim - ini) * 0.5 + 0.01 * k, 0.012 * k, 0.27 * k),
                arred=0.008 * k, rot=base_y((0, 1, 0), d))
        m.caixa(F, meio + np.array([0, 0.05 * k, 0]), (np.linalg.norm(fim - ini) * 0.5 - 0.03 * k, 0.02 * k, 0.23 * k),
                rot=base_y((0, 1, 0), d))
        for j in range(3):
            q = ini + (fim - ini) * (0.3 + 0.25 * j) + np.array([0, 0.19 * k, 0])
            _estrela(m, "insignia", q, 0.055 * k, base_y((0, 1, 0), d))
        # franjas (cordões dourados pendendo da ponta da dragona)
        cx = fim + np.array([sx * 0.05 * k, 0.1 * k, 0])
        for j in range(13):
            ang = math.radians(-80 + j * (160 / 12))
            b = cx + np.array([sx * math.cos(ang) * 0.05 * k, 0, math.sin(ang) * 0.26 * k])
            m.cone("ouro", b, b + np.array([sx * 0.06 * k, -0.42 * k, 0]), 0.022 * k, 0.018 * k, k=0.0)
            m.esfera("ouro", b + np.array([sx * 0.06 * k, -0.43 * k, 0]), 0.025 * k)
    # alamar (cordão trançado) do ombro direito até o botão de cima
    sx = 1
    pts = [J.acromio[sx] + np.array([-0.1 * k, 0.05 * k, -0.2 * k]), np.array([0.95 * k, 0.76 * Hh, -_frente(J, 0.95 * k, 0.76 * Hh) * 0 - 1.0 * k]),
           np.array([0.6 * k, 0.75 * Hh, -1.12 * k]), np.array([0.42 * k, 0.775 * Hh, -1.12 * k])]
    pts = [np.array(q) for q in H.catmull(np.array(pts), 14)]
    for i in range(len(pts) - 1):
        m.cone("ouro", pts[i], pts[i + 1], 0.03 * k, 0.03 * k, k=0.0)
    for i in range(0, len(pts), 2):
        m.toro("ouro", pts[i], 0.03 * k, 0.012 * k, rot=base_y(pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]))
    # barra de condecorações (lado esquerdo = -X): 2 x 3 fitas
    for r_ in range(2):
        for c_ in range(3):
            x = (-0.7 + c_ * 0.17) * k
            y = (0.79 - r_ * 0.011) * Hh
            zf = _frente(J, x, y) - 0.1 * k
            m.caixa("fita", (x, y, zf), (0.08 * k, 0.045 * k, 0.03 * k), arred=0.006 * k)
    # insígnia da TEG na gola
    for sx in (-1, 1):
        _estrela(m, "insignia", np.array([sx * 0.42 * k, gy + 0.18 * k, 0.12 * k - (rg - 0.02 * k) * 0.93]), 0.06 * k,
                 rot_euler(y=sx * 25) @ rot_euler(x=-90))
    # costuras: cava e ombro (secas)
    m.sair()
    m.J = J
    return m


def _frente(J, x, y):
    """Profundidade aproximada (z) da frente do tórax em (x, y) — para pousar peças."""
    k, mx = J.k, J.mx
    c = np.array([0, 0.733 * J.H, 0.05 * k])
    r = np.array([mx(1.42, 1.25) * k, mx(1.85, 1.7) * k, mx(1.05, 0.95) * k])
    q = 1 - ((x - c[0]) / r[0]) ** 2 - ((y - c[1]) / r[1]) ** 2
    z = c[2] - r[2] * math.sqrt(max(q, 0.0))
    if J.s < 0.5:
        for sx in (-1, 1):
            cb = np.array([sx * 0.5 * k, 0.716 * J.H, -0.6 * k])
            rb = np.array([0.5 * k, 0.47 * k, 0.46 * k])
            qb = 1 - ((x - cb[0]) / rb[0]) ** 2 - ((y - cb[1]) / rb[1]) ** 2
            if qb > 0:
                z = min(z, cb[2] - rb[2] * math.sqrt(qb))
    return z


def _estrela(m, campo, c, r, R):
    """Estrela de 5 pontas em relevo (plano XZ local, normal = Y local)."""
    for i in range(5):
        a = math.radians(90 + i * 72)
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.caixa(campo, c + R @ (d * r * 0.5), (r * 0.5, r * 0.12, r * 0.16), rot=R @ rot_euler(y=-math.degrees(a)), arred=r * 0.04)


# -----------------------------------------------------------------------------
#  LIRA — jaqueta de campo e fone com microfone
# -----------------------------------------------------------------------------
def jaqueta_lira(quem, e):
    J = esqueleto(quem)
    k, mx, Hh = J.k, J.mx, J.H
    m = Modelo(CAMPOS["lira"])
    m.entrar((0, -Y0(quem, e), 0))
    Jq = "jaqueta"
    # camiseta por baixo (aparece no decote)
    _tronco(m, "camisa", J, inf=0.03 * k, partes=("torax", "peito", "escap", "abd"))
    m.cone("camisa", (0, 0.86 * Hh, 0.1 * k), (0, 0.8 * Hh, 0.15 * k), 0.56 * k, 0.64 * k, k=0.2 * k)
    m.toro("camisa", (0, 0.835 * Hh, 0.08 * k), 0.6 * k, 0.03 * k, rot=rot_euler(x=12))
    # jaqueta aberta em V
    _base(m, Jq, J, 0.09 * k)
    m.elipsoide(Jq, (0, 0.8 * Hh, -1.1 * k), (0.42 * k, 1.1 * k, 0.6 * k), op=SUBTRAIR)
    # lapelas (gola virada): placas secas dos dois lados do decote
    for sx in (-1, 1):
        _tronco(m, Jq, J, inf=0.13 * k, op=TEMP_INICIO, partes=("torax", "peito"))
        m.elipsoide(Jq, (sx * 0.35 * k, 0.81 * Hh, -0.9 * k), (0.3 * k, 0.75 * k, 0.5 * k), op=TEMP_INTERSECTAR, rot=rot_euler(z=sx * 18))
        m.elipsoide(Jq, (0, 0.8 * Hh, -1.1 * k), (0.4 * k, 1.1 * k, 0.6 * k), op=TEMP_SUBTRAIR)
        m.gravar(Jq, k=0.0)
    # gola em pé atrás
    _gola_alta(m, Jq, J, altura=0.32, folga=0.12, aberta=0.5)
    # zíper (dentes) nas bordas
    for sx in (-1, 1):
        for i in range(14):
            y = (0.76 - i * 0.008) * Hh
            x = sx * (0.31 + 0.0 * i) * k
            zf = _frente(J, x, y) - 0.1 * k
            m.caixa("metal", (x, y, zf), (0.012 * k, 0.008 * k, 0.012 * k))
    # bolsos do peito com lapela e botão de pressão
    for sx in (-1, 1):
        x = sx * 0.72 * k
        y = 0.765 * Hh
        zf = _frente(J, x, y) - 0.12 * k
        m.caixa(Jq, (x, y, zf), (0.3 * k, 0.32 * k, 0.05 * k), arred=0.015 * k, rot=rot_euler(y=sx * 20))
        m.caixa(Jq, (x, y + 0.27 * k, zf - 0.03 * k), (0.32 * k, 0.09 * k, 0.05 * k), arred=0.01 * k, rot=rot_euler(y=sx * 20))
        m.cilindro("metal", (x, y + 0.24 * k, zf - 0.09 * k), 0.015 * k, 0.04 * k, rot=rot_euler(x=90))
        # passadeira no ombro
        a = J.acromio[sx]
        m.caixa(Jq, (a[0] * 0.75, 0.83 * Hh, 0.15 * k), (0.32 * k, 0.03 * k, 0.11 * k), arred=0.01 * k, rot=rot_euler(z=-sx * 12))
        m.cilindro("metal", (a[0] * 0.62, 0.836 * Hh, 0.15 * k), 0.015 * k, 0.035 * k)
    # emblema da TEG no braço esquerdo
    a = J.ombro[-1] + np.array([-0.55 * k, -0.6 * k, 0])
    m.cilindro("insignia", a, 0.02 * k, 0.24 * k, rot=rot_euler(z=90))
    m.sair()
    m.J = J
    return m


def fone_lira(e):
    """Fone de ouvido com microfone (lado direito), em coordenadas da cabeça."""
    m = Modelo(["acessorio", "metal"])
    A = "acessorio"
    # arco por cima da cabeça
    pts = []
    for i in range(13):
        a = math.radians(-90 + i * 15)
        pts.append(np.array([math.sin(a) * 0.82 * e, (0.38 + math.cos(a) * 0.98) * e, 0.05 * e]))
    for i in range(12):
        m.caixa(A, (pts[i] + pts[i + 1]) * 0.5, (0.05 * e, np.linalg.norm(pts[i + 1] - pts[i]) * 0.5 + 0.005 * e, 0.012 * e),
                rot=base_y(pts[i + 1] - pts[i]))
    # concha do ouvido (direito) e almofada do esquerdo
    c = np.array([0.8 * e, 0.06 * e, 0.06 * e])
    m.cilindro(A, c, 0.06 * e, 0.27 * e, arred=0.03 * e, rot=rot_euler(z=90))
    m.cilindro(A, c + np.array([0.06 * e, 0, 0]), 0.02 * e, 0.2 * e, arred=0.01 * e, rot=rot_euler(z=90))
    m.cilindro("metal", c + np.array([0.085 * e, 0, 0]), 0.008 * e, 0.12 * e, rot=rot_euler(z=90))
    m.cilindro(A, np.array([-0.79 * e, 0.06 * e, 0.06 * e]), 0.04 * e, 0.14 * e, arred=0.02 * e, rot=rot_euler(z=90))
    # haste do microfone
    pm = [c + np.array([0.04 * e, -0.05 * e, -0.15 * e]), np.array([0.7 * e, -0.3 * e, -0.55 * e]), np.array([0.42 * e, -0.45 * e, -0.9 * e]),
          np.array([0.2 * e, -0.45 * e, -1.02 * e])]
    pm = H.catmull(np.array(pm), 10)
    m.tubo(A, pm, [0.018 * e] * len(pm), k=0.0)
    m.elipsoide(A, pm[-1], (0.05 * e, 0.035 * e, 0.035 * e), rot=rot_euler(y=20))
    m.cilindro("metal", pm[-1] + np.array([-0.04 * e, 0, -0.01 * e]), 0.01 * e, 0.025 * e, rot=rot_euler(z=90))
    return m


# -----------------------------------------------------------------------------
#  IMPERADORES — armadura cerimonial, gola em leque, manto e coroa
# -----------------------------------------------------------------------------
def armadura_imperador(quem, e, var):
    J = esqueleto(quem)
    k, mx, Hh = J.k, J.mx, J.H
    m = Modelo(CAMPOS[quem])
    m.entrar((0, -Y0(quem, e), 0))
    A, Mn, O, Jo = "armadura", "manto", "ouro", "joia"
    _base(m, A, J, 0.06 * k)
    # manto: casca grossa pelas costas e ombros, com pregas (sulcos secos verticais)
    _tronco(m, Mn, J, inf=0.32 * k, op=TEMP_INICIO, partes=("torax", "escap", "dorsal", "abd"))
    for sx in (-1, 1):
        m.elipsoide(Mn, J.ombro[sx] + np.array([sx * 0.2 * k, -0.1 * k, 0.1 * k]), (0.85 * k, 0.8 * k, 0.9 * k), op=TEMP_UNIR, k=0.2 * k)
    m.plano(Mn, (0, 0, -1), (0, 0, -0.15 * k), op=TEMP_INTERSECTAR)
    for i in range(9):
        x = (-1.6 + i * 0.4) * k
        m.cilindro(Mn, (x, 0.7 * Hh, 1.45 * k), 1.0 * Hh, 0.12 * k, op=TEMP_SUBTRAIR)
    m.gravar(Mn, k=0.0)
    # peitoral com relevo: placa central chanfrada e o emblema (sol/olho)
    rr = (mx(1.42, 1.25) * k + 0.2 * k, mx(1.85, 1.7) * k + 0.08 * k, mx(1.05, 0.95) * k + mx(0.22, 0.38) * k)
    PP._placa_casca(m, A, ((0, 0.733 * Hh, 0.05 * k), rr, None), ((0, 0.74 * Hh, -1.0 * k), (1.15 * k, 1.0 * k, 0.8 * k), None),
                    planos=[(nzv((0, 1, -0.6)), (0, 0.74 * Hh + 0.75 * k, -1.2 * k)), (nzv((1, 0, -0.45)), (0.95 * k, 0, -1.2 * k)),
                            (nzv((-1, 0, -0.45)), (-0.95 * k, 0, -1.2 * k))],
                    sulcos=[((0, 0.74 * Hh, -1.6 * k), (0.012 * k, 1.2 * k, 0.5 * k))])
    yc = 0.765 * Hh
    zc = _frente(J, 0, yc) - 0.27 * k
    m.cilindro(O, (0, yc, zc), 0.04 * k, 0.3 * k, arred=0.02 * k, rot=rot_euler(x=90))
    m.cilindro(O, (0, yc, zc - 0.04 * k), 0.04 * k, 0.22 * k, rot=rot_euler(x=90), op=SUBTRAIR)
    for i in range(12):
        a = math.radians(i * 30)
        m.caixa(O, (math.cos(a) * 0.38 * k, yc + math.sin(a) * 0.38 * k, zc + 0.01 * k), (0.1 * k, 0.025 * k, 0.03 * k), rot=rot_euler(z=i * 30))
    m.esfera(Jo, (0, yc, zc - 0.02 * k), 0.13 * k)
    # ombreiras em três lâminas, borda dourada
    for sx in (-1, 1):
        c = J.ombro[sx] + np.array([sx * 0.2 * k, 0.05 * k, 0])
        for i in range(3):
            dy = -i * 0.22 * k
            rad = (0.72 * k + i * 0.04 * k, 0.5 * k, 0.78 * k + i * 0.04 * k)
            PP._placa_casca(m, A, (c + np.array([sx * 0.05 * i * k, dy, 0]), rad, None),
                            (c + np.array([sx * 0.4 * k, dy + 0.25 * k, 0]), (0.7 * k, 0.25 * k, 1.0 * k), None),
                            planos=[(nzv((-sx, 0.3, 0)), c + np.array([-sx * 0.42 * k, 0, 0]))])
            m.toro(O, c + np.array([sx * 0.05 * i * k, dy + 0.02 * k, 0]), rad[0] * 0.98, 0.022 * k, rot=rot_euler(z=-sx * 8))
    # gola em leque (lâminas atrás da cabeça)
    gy = 0.84 * Hh
    n = 9 if var != 2 else 7
    for i in range(n):
        a = math.radians(-70 + i * (140 / (n - 1)))
        base = np.array([math.sin(a) * 0.75 * k, gy, 0.35 * k + math.cos(a) * 0.35 * k])
        ponta = base + np.array([math.sin(a) * 0.55 * k, (1.6 + 0.4 * math.cos(a)) * k * (1.15 if var == 1 else 1.0), math.cos(a) * 0.35 * k])
        d = ponta - base
        m.caixa(A, (base + ponta) * 0.5, (0.16 * k, np.linalg.norm(d) * 0.5, 0.025 * k), arred=0.005 * k,
                rot=base_y(d, (math.cos(a), 0, -math.sin(a))))
        m.cone(O, base + d * 0.05, ponta, 0.02 * k, 0.012 * k, k=0.0)
    _gola_alta(m, A, J, altura=0.45, folga=0.04, aberta=0.0)
    m.toro(O, (0, gy + 0.37 * k, 0.12 * k), (0.76 + 0.04) * k, 0.025 * k, rot=rot_euler(x=17))
    m.sair()
    m.J = J
    return m


def coroa(e, var):
    m = Modelo(["ouro", "joia"])
    O = "ouro"
    if var == 1:
        # coroa alta de pontas
        m.cilindro(O, (0, 1.0 * e, 0.12 * e), 0.09 * e, 0.68 * e, arred=0.02 * e, op=TEMP_INICIO, rot=rot_euler(x=-12))
        m.cilindro(O, (0, 1.0 * e, 0.12 * e), 0.2 * e, 0.62 * e, op=TEMP_SUBTRAIR, rot=rot_euler(x=-12))
        m.gravar(O, k=0.0)
        for i in range(9):
            a = math.radians(i * 40)
            p0 = np.array([math.sin(a) * 0.66 * e, 1.05 * e - math.cos(a) * 0.14 * e, 0.12 * e - math.cos(a) * 0.66 * e])
            m.cone(O, p0, p0 + np.array([0, 0.42 * e * (1.3 if i == 0 else 1.0), 0]), 0.055 * e, 0.0 * e, k=0.0)
            m.esfera("joia", p0 + np.array([0, 0.0, -0.03 * e * math.cos(a)]), 0.04 * e)
    elif var == 2:
        # diadema (faixa fina na testa com a joia central)
        m.toro(O, (0, 0.72 * e, 0.08 * e), 0.86 * e, 0.035 * e, rot=rot_euler(x=-14))
        m.caixa(O, (0, 0.93 * e, -0.86 * e), (0.06 * e, 0.16 * e, 0.025 * e), rot=rot_euler(x=-18), arred=0.01 * e)
        m.esfera("joia", (0, 0.84 * e, -0.9 * e), 0.07 * e)
    else:
        # tiara em arco com pontas curvas
        m.toro(O, (0, 0.98 * e, 0.0), 0.62 * e, 0.035 * e, rot=rot_euler(x=-25))
        for i in range(5):
            a = math.radians(-50 + i * 25)
            p0 = np.array([math.sin(a) * 0.6 * e, 1.15 * e, -math.cos(a) * 0.5 * e])
            m.cone(O, p0 - np.array([0, 0.15 * e, 0]), p0 + np.array([math.sin(a) * 0.1 * e, 0.3 * e, -0.1 * e]), 0.04 * e, 0.0, k=0.0)
        m.esfera("joia", (0, 1.12 * e, -0.55 * e), 0.06 * e)
    return m


# -----------------------------------------------------------------------------
#  Construção
# -----------------------------------------------------------------------------
def construir(quem, P, saida_dir, rapido=False):
    import personagens_cabelo as PC
    t0 = time.time()
    p = P.PERFIS[quem]
    e = p["esc"]
    F = 1.8 if rapido else 1.0
    cic = None
    if quem == "vega":
        M0 = P.marcos(p)
        cic = (-1, np.array([-(M0.olho[0] + 0.04 * e), M0.olho[1] + 0.19 * e, -0.95 * e]))
    malhas, M, fendas = P.cabeca(quem, p, cic)
    print("cabeça %.0fs" % (time.time() - t0))
    if quem == "vega":
        mt = farda_vega(quem, e)
    elif quem == "lira":
        mt = jaqueta_lira(quem, e)
    else:
        mt = armadura_imperador(quem, e, int(quem[-1]))
    campos = CAMPOS[quem]
    hc = {}
    if quem in PC.ESTILOS:
        est = PC.ESTILOS[quem]
        col = (mt, campos.index("manto")) if "manto" in campos else (mt, 0)
        hm = PC.mechas(M.modelo_pele, p, est, P.tabela_cabeca, semente=p["semente"], colisor=col)
        hc = H.malhar(hm, (-1.4 * e, -4.0 * e, -1.15 * e), (1.4 * e, 1.6 * e, 2.0 * e), 0.0078 * e * F,
                      {c: 52000 for c in hm.campos}, ao_escala=0.1, extras={c: PC.extra_cabelo(hm.fios) for c in hm.campos})
        hc = {c: PC.aparar_pescoco(mm, e, est) for c, mm in hc.items()}
        print("cabelo %.0fs" % (time.time() - t0))
    # Imperadores: armadura/coroa mais leves para o busto caber em ~150 mil tri.
    imp = quem.startswith("imperador")
    alvos = {c: (5000 if imp else 7000) for c in campos}
    alvos[campos[0]] = 11000 if imp else 15000
    tb = H.malhar(mt, (-3.6, -4.7, -2.4), (3.6, 0.6, 2.4), 0.012 * F, alvos, ao_escala=0.5,
                  angulo_duro={c: 32 for c in campos if c not in ("manto", "camisa")})
    print("busto %.0fs" % (time.time() - t0))
    extra = {}
    if quem == "lira":
        fm = fone_lira(e)
        extra = H.malhar(fm, (-1.0 * e, -0.7 * e, -1.2 * e), (1.0 * e, 1.5 * e, 0.6 * e), 0.006 * e * F, {"acessorio": 8000, "metal": 1500},
                         ao_escala=0.2, angulo_duro={"acessorio": 32, "metal": 32})
    elif quem.startswith("imperador"):
        cm = coroa(e, int(quem[-1]))
        extra = H.malhar(cm, (-1.0 * e, 0.4 * e, -1.1 * e), (1.0 * e, 1.8 * e, 1.0 * e), 0.006 * e * F, {"ouro": 8000, "joia": 1500},
                         ao_escala=0.2, angulo_duro={"ouro": 32, "joia": 60})
    piv = {"cabeca": M.pivo_cabeca, "palpebras": np.array([0, M.olho[1], M.olho[2]]), "mandibula": M.dobradica,
           "olhoE": M.olho * np.array([-1, 1, 1]), "olhoD": M.olho.copy()}
    itens = []
    # Vega e Lira só aparecem no retrato (~220 px): cabeça e farda mais leves.
    # Os imperadores ficam em alta (hologramas grandes no prólogo).
    # Orçamento do busto: ~150 mil triângulos no total, a maior parte no rosto.
    leve = True
    alvo_leve = {"pele": 54000, "palp": 5000, "sobr": 9000, "dentes": 2200, "gengiva": 800, "dentes_inf": 2200, "gengiva_inf": 800,
                 "lingua": 800, "cabelo": 30000}

    def _lv(mm, mat):
        return PP.reduzir(mm, alvo_leve[mat]) if leve and mat in alvo_leve else mm

    for nome, mm in malhas.items():
        g, mat = nome.split("__")
        peca = g[len(quem) + 1:]
        mm = _lv(mm, "palp" if peca == "palpebras" and mat == "pele" else mat)
        if peca == "cabeca" and mat == "sobrancelha":
            peca, mat = "sobrancelha", "sobr"
        if peca == "cabeca" and mat in ("dentes", "gengiva"):
            peca = "dentes"
        itens.append(("busto_%s__%s" % (peca, mat),) + PP._copia(mm, piv.get(peca, piv["cabeca"])))
    for c, mm in hc.items():
        itens.append(("busto_cabelo__%s" % c,) + PP._copia(_lv(mm, "cabelo"), piv["cabeca"]))
    for c, mm in extra.items():
        itens.append(("busto_%s__%s" % ("capacete" if False else "acessorio", c),) + PP._copia(mm, piv["cabeca"]))
    for c, mm in tb.items():
        itens.append(("busto_torso__%s" % c,) + PP._copia(mm, np.zeros(3)))
    om = P.olho_malhas()
    for sx, lado in ((-1, "olhoE"), (1, "olhoD")):
        for kk, mm in om.items():
            mm2 = mm.copy()
            mm2.apply_translation(piv[lado])
            itens.append(("busto_%s__%s" % (lado, kk.split("__")[1]),) + PP._copia(mm2, piv[lado]))
    os.makedirs(saida_dir, exist_ok=True)
    PP.exportar(os.path.join(saida_dir, "personagens_%s.glb" % quem), itens)
    print("%s: busto %d tri, %.0fs" % (quem, sum(len(i[1].faces) for i in itens), time.time() - t0))

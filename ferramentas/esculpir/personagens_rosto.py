"""
GALÁXIA X — rosto humano esculpido (versão 2).

O rosto antigo era um ovo com bolinhas por cima (cara de manequim). Aqui as
MASSAS MOLES do rosto são esculpidas como relevo suave dentro da tabela
radial da cabeça (alta resolução: 0,5 mm na altura, 0,6° no ângulo), então
tudo se funde como pele de verdade, sem "bolas" aparentes:
    testa (eminências frontais), arcada supraorbital, glabela, násio, têmporas
    zigomas (maçãs), coxim da bochecha, vazio bucal, sulco nasolabial
    nariz (dorso, ponta bilobada, columela, asas) como campo de altura
    "focinho" da arcada dentária, lábios (vermelhão, arco do cupido,
    tubérculo, rolinho branco, filtro), sulco mentolabial, queixo, mandíbula
As operações de SDF ficam só para o que precisa de quina ou de cavidade:
órbitas e pálpebras, narinas e sulco alar, a FENDA da boca com a cavidade
oral, orelhas, pescoço e rugas.

A boca: a pele é cortada por uma fenda entre os lábios que desemboca na
cavidade oral (a "bolsa" da boca, parte da mesma malha). Os lábios de cima e
de baixo não têm triângulos ligando um ao outro, então a mandíbula abre sem
esticar nada (peso de cada vértice no canal alfa: lábio de cima 0, lábio de
baixo e queixo 1, transição larga e suave nas comissuras e bochechas).

Canais das cores da pele: R = oclusão, G = mucosa/fundo da boca (0 pele,
~0,2 mucosa úmida, 1 fundo escuro), B = vermelhão dos lábios, A = peso da
mandíbula.

Unidade = decímetro; origem entre os condutos auditivos; frente = -Z.
"""
import math

import numpy as np
from scipy.interpolate import PchipInterpolator

import humano_sdf as H
from sdf import Modelo, rot_euler, SUBTRAIR, UNIR  # noqa: F401

R_OLHO = 0.12
R_CORNEA = 0.085
D_CORNEA = 0.043
R_CAVIDADE = 0.123
R_PALP_DENTRO = 0.131
R_PALP_FORA = 0.146

DY_TAB = 0.005      # resolução da tabela (unidades da cabeça, antes da escala)
NA_TAB = 289


def _bbox_k(m, ini):
    """Estende o raio de descarte das primitivas pela suavização k: sem isso a
    união suave é cortada no limite do raio e aparece um degrau na pele."""
    for i in range(ini, len(m.prims)):
        t, op, ci, k, c, rot, par, raio = m.prims[i]
        if raio < 1e5 and k > 0:
            m.prims[i] = (t, op, ci, k, c, rot, par, raio + k * 1.05)


def _ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _smax(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.maximum(a, b) + h * h * k * 0.25


def _pchip(xs, ys):
    xs = np.asarray(xs, float)
    ys = np.asarray(ys, float)
    o = np.argsort(xs)
    return PchipInterpolator(xs[o], ys[o], extrapolate=True)


# =============================================================================
#  FORMA GERAL (tabela radial)
# =============================================================================
ANG_CHAVE = [0, 20, 40, 60, 75, 90, 110, 135, 160, 180]
# seções horizontais da cabeça SEM nariz/lábios/orelhas: altura -> raio por ângulo
ANEIS = [
    (1.29, [0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06]),
    (1.25, [0.30, 0.30, 0.29, 0.28, 0.275, 0.27, 0.275, 0.29, 0.31, 0.32]),
    (1.17, [0.50, 0.495, 0.48, 0.455, 0.44, 0.435, 0.44, 0.48, 0.52, 0.54]),
    (1.05, [0.68, 0.67, 0.64, 0.60, 0.575, 0.565, 0.575, 0.63, 0.69, 0.71]),
    (0.90, [0.80, 0.79, 0.75, 0.695, 0.665, 0.655, 0.67, 0.72, 0.78, 0.80]),
    (0.65, [0.905, 0.895, 0.845, 0.765, 0.715, 0.70, 0.72, 0.79, 0.87, 0.90]),
    (0.42, [0.925, 0.915, 0.855, 0.765, 0.705, 0.685, 0.71, 0.80, 0.89, 0.92]),
    (0.30, [0.915, 0.905, 0.84, 0.75, 0.69, 0.675, 0.70, 0.79, 0.88, 0.91]),
    (0.20, [0.89, 0.875, 0.81, 0.735, 0.68, 0.665, 0.69, 0.775, 0.865, 0.895]),
    (0.14, [0.88, 0.86, 0.795, 0.73, 0.675, 0.66, 0.68, 0.765, 0.85, 0.88]),
    (0.02, [0.89, 0.86, 0.795, 0.735, 0.675, 0.655, 0.665, 0.74, 0.825, 0.855]),
    (-0.12, [0.925, 0.87, 0.785, 0.705, 0.65, 0.63, 0.635, 0.69, 0.77, 0.80]),
    (-0.27, [0.975, 0.91, 0.77, 0.67, 0.62, 0.60, 0.60, 0.63, 0.69, 0.71]),
    (-0.43, [0.985, 0.905, 0.75, 0.635, 0.58, 0.56, 0.555, 0.57, 0.61, 0.63]),
    (-0.58, [0.955, 0.875, 0.72, 0.60, 0.545, 0.53, 0.52, 0.52, 0.55, 0.57]),
    (-0.68, [0.95, 0.86, 0.69, 0.555, 0.51, 0.50, 0.495, 0.50, 0.53, 0.55]),
    (-0.80, [0.94, 0.82, 0.635, 0.515, 0.495, 0.495, 0.49, 0.50, 0.53, 0.55]),
    (-0.90, [0.84, 0.70, 0.55, 0.495, 0.49, 0.49, 0.49, 0.50, 0.53, 0.55]),
    (-0.97, [0.60, 0.56, 0.51, 0.49, 0.485, 0.485, 0.49, 0.50, 0.53, 0.55]),
    (-1.07, [0.47, 0.475, 0.48, 0.485, 0.485, 0.485, 0.49, 0.50, 0.53, 0.55]),
    (-1.40, [0.47, 0.475, 0.48, 0.49, 0.495, 0.50, 0.505, 0.52, 0.55, 0.57]),
    (-1.70, [0.50, 0.51, 0.52, 0.54, 0.55, 0.56, 0.56, 0.57, 0.60, 0.62]),
    (-1.95, [0.56, 0.58, 0.60, 0.63, 0.65, 0.66, 0.66, 0.66, 0.68, 0.70]),
]


def _tabela_base(p):
    """Tabela fina (NY x NA) da forma geral, em unidades da cabeça (sem escala)."""
    s = p["sexo"]
    ang = np.radians(ANG_CHAVE)
    ys = np.array([a[0] for a in ANEIS])
    R = np.array([a[1] for a in ANEIS], float)

    def mexe(y_alvo, larg_y, a_alvo, larg_a, valor):
        gy = np.exp(-((ys - y_alvo) / larg_y) ** 2)
        ga = np.exp(-((np.array(ANG_CHAVE) - a_alvo) / larg_a) ** 2)
        R[:] += valor * gy[:, None] * ga[None, :]

    mb, qx, zg, mg = p["mandibula"], p["queixo"], p["zigoma"], p["magro"]
    mexe(-0.62, 0.12, 72, 22, 0.03 * mb)          # ângulo da mandíbula
    mexe(-0.78, 0.1, 22, 15, 0.022 * qx)          # queixo largo
    mexe(0.02, 0.1, 48, 14, 0.015 * zg)           # maçãs salientes
    mexe(-0.27, 0.12, 55, 14, -0.03 * mg)         # vazio da bochecha
    mexe(-0.12, 0.1, 50, 14, -0.015 * mg)
    mexe(0.45, 0.15, 62, 14, -0.012 * mg)         # têmporas fundas
    pc = p["pescoco"] - 1.0
    # pescoço mais grosso só para a base (gola): logo abaixo da mandíbula ele
    # continua fino, sem o "degrau" que alargava o pescoço sob o queixo
    for i, y in enumerate(ys):
        R[i] += 0.5 * pc * (1.0 - 0.3 * np.cos(ang)) * _ss(-0.95, -1.55, y)
    ca = p["cranio_alt"]
    if ca:
        mexe(0.9, 0.25, 180, 60, 0.04 * ca)
    # rosto feminino: terço inferior mais estreito (oval), mandíbula delicada
    mexe(-0.6, 0.14, 62, 22, -0.052 * (1 - s))
    mexe(-0.8, 0.1, 35, 18, -0.042 * (1 - s))
    mexe(-1.05, 0.12, 40, 70, -0.02 * (1 - s))   # pescoço feminino mais fino logo abaixo da mandíbula
    # masculino: mandíbula e queixo mais largos e quadrados
    mexe(-0.66, 0.12, 70, 25, 0.022 * s)
    mexe(-0.84, 0.08, 25, 20, 0.02 * s)
    if s > 0.5:
        mexe(-1.4, 0.4, 90, 60, 0.03 * s)
    angx = np.concatenate([-ang[:0:-1], ang, 2 * np.pi - ang[-2::-1]])
    afino = np.linspace(0, np.pi, NA_TAB)
    tmp = np.zeros((len(ys), NA_TAB))
    for i in range(len(ys)):
        vals = np.concatenate([R[i][:0:-1], R[i], R[i][-2::-1]])
        tmp[i] = PchipInterpolator(angx, vals)(afino)
    if s < 0.5:
        ys = np.where(ys < -0.35, -0.35 + (ys + 0.35) * (0.95 + 0.05 * s), ys)
    yf = np.arange(ys[-1], ys[0] + 1e-6, DY_TAB)
    tab = np.zeros((len(yf), NA_TAB))
    for j in range(NA_TAB):
        tab[:, j] = PchipInterpolator(ys[::-1], tmp[::-1, j])(yf)
    return tab, yf, afino


def tabela_cabeca(p, rosto=True):
    """Tabela radial da cabeça + pescoço (escalada), com o relevo do rosto."""
    e = p["esc"]
    tab, yf, angs = _tabela_base(p)
    if rosto:
        tab = _relevo(tab, yf, angs, p)
    return tab * e, yf[0] * e, DY_TAB * e, angs[1] - angs[0]


# =============================================================================
#  RELEVO DO ROSTO (dentro da tabela)
# =============================================================================
def _raio_campo(zf, Y, A, r_ini, r_fim, it=22):
    """Raio, ao longo do raio horizontal de ângulo A na altura Y, onde a
    superfície z = zf(x, y) é cruzada (bissecção). Onde o campo não cruza,
    devolve r_ini (nada muda depois do smax)."""
    S, C = np.sin(A), np.cos(A)
    lo = np.full(Y.shape, r_ini)
    hi = np.full(Y.shape, r_fim)
    # f(r) = (-r cos) - zf(r sin, y): >0 enquanto o ponto está atrás da superfície
    ok = ((-r_ini * C - zf(r_ini * S, Y)) > 0) & ((-r_fim * C - zf(r_fim * S, Y)) < 0) & (C > 0.08)
    for _ in range(it):
        mid = (lo + hi) * 0.5
        f = -mid * C - zf(mid * S, Y)
        atras = f > 0
        lo = np.where(atras, mid, lo)
        hi = np.where(atras, hi, mid)
    r = (lo + hi) * 0.5
    return np.where(ok, r, 0.0)


def boca_marcos(p, M=None):
    """Linha da boca (unidades da cabeça × esc se M for dado)."""
    s = p["sexo"]
    e = p["esc"] if M is not None else 1.0
    bl = p["boca_larg"] * (1 + 0.04 * s)
    sr = p.get("sorriso", 0.0)
    B = {}
    B["by"] = (-0.468 - 0.008 * s) * e
    B["xc"] = 0.232 * bl * e                       # meia largura (canto)
    B["zf"] = -1.0 * e                             # frente da fenda no meio
    B["curva"] = 0.125 * e                         # quanto os cantos recuam
    B["sobe"] = 0.012 * sr * e                     # cantos sobem (meio sorriso)
    B["gap"] = 0.016 * e                           # abertura da fenda em repouso
    return B


def z_boca(B, x):
    u = np.clip(np.abs(x) / B["xc"], 0, 1.4)
    return B["zf"] + B["curva"] * u ** 2.2


def y_boca(B, x):
    u = np.clip(np.abs(x) / B["xc"], 0, 1.4)
    return B["by"] + B["sobe"] * u ** 3


DEBUG = {}


def _relevo(R, ys, angs, p):
    s = p["sexo"]
    idade = p["idade"]
    jov = float(np.clip((32 - idade) / 10.0, 0.0, 1.0))
    vel = float(np.clip((idade - 30) / 30.0, 0.0, 1.0))
    mg = p["magro"]
    zg = p["zigoma"]
    arc = p["arcada"] + 0.4 * s
    qx = p["queixo"]
    Y = np.repeat(ys[:, None], len(angs), axis=1)
    A = np.repeat(angs[None, :], len(ys), axis=0)
    S, C = np.sin(A), np.cos(A)
    X0 = R * S
    Z0 = -R * C
    frente = _ss(-0.25, -0.6, Z0)

    def g2(cx, cy, sx, sy, rot=0.0, pot=2.0):
        u = X0 - cx
        v = Y - cy
        if rot:
            c, s_ = math.cos(math.radians(rot)), math.sin(math.radians(rot))
            u, v = u * c + v * s_, -u * s_ + v * c
        q = (u / sx) ** 2 + (v / sy) ** 2
        return np.exp(-q ** (pot / 2.0))

    def curva(pts, w, amps):
        """Gaussiana ao longo de uma polilinha (x, y) com amplitude interpolada."""
        pts = np.array(H.catmull(np.array(pts, float), 24))
        amps = np.interp(np.linspace(0, 1, len(pts)), np.linspace(0, 1, len(amps)), amps)
        out = np.zeros_like(X0)
        best = np.full(X0.shape, 1e9)
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            d = b - a
            L2 = max(d.dot(d), 1e-12)
            t = np.clip(((X0 - a[0]) * d[0] + (Y - a[1]) * d[1]) / L2, 0, 1)
            px = a[0] + d[0] * t - X0
            py = a[1] + d[1] * t - Y
            dist = np.hypot(px, py)
            melhor = dist < best
            best = np.where(melhor, dist, best)
            out = np.where(melhor, amps[i] + (amps[i + 1] - amps[i]) * t, out)
        return out * np.exp(-(best / w) ** 2)

    D = np.zeros_like(R)
    # ---------------- testa, arcada, glabela, násio, têmporas
    D += 0.008 * g2(0.2, 0.75, 0.17, 0.2) * frente
    D += curva([(0.0, 0.37), (0.13, 0.36), (0.28, 0.335), (0.41, 0.29), (0.5, 0.2)], 0.05,
               np.array([0.016, 0.016, 0.017, 0.014, 0.006]) * (0.7 + 0.8 * arc)) * frente
    D += 0.008 * (0.6 + arc) * g2(0.0, 0.37, 0.07, 0.05) * frente           # glabela
    D -= 0.014 * g2(0.0, 0.255, 0.06, 0.045) * frente                        # násio
    D -= (0.008 + 0.012 * mg + 0.006 * vel) * g2(0.66, 0.36, 0.07, 0.14) * _ss(-0.1, -0.35, Z0)   # têmporas
    # ---------------- maçãs, bochechas, vazio bucal
    D += (0.015 + 0.01 * zg) * g2(0.45, -0.02 + 0.02 * zg, 0.1, 0.065, rot=-20) * frente
    D += (0.004 + 0.003 * zg) * curva([(0.5, 0.0), (0.6, 0.02), (0.66, 0.03)], 0.075, [1, 0.8, 0.4]) * _ss(0.0, -0.3, Z0)   # arco zigomático
    # coxim malar alto (a "maçã" jovem fica logo abaixo do olho, não na boca)
    yb = -0.09 - 0.07 * vel
    D += (0.007 + 0.005 * jov - 0.01 * mg) * (1 - 0.4 * s) * g2(0.3, yb, 0.09, 0.08, pot=2.5) * frente
    # vazio sob o zigoma (todos um pouco; mais em homens, magros e velhos)
    D -= (0.013 + 0.008 * mg + 0.006 * s + 0.007 * vel) * g2(0.5, -0.33, 0.085, 0.12) * frente
    # olheira/arco infraorbital: a pele sobe da maçã até a pálpebra
    D += 0.006 * g2(0.3, -0.03, 0.12, 0.05) * frente
    # ---------------- "focinho" (arcada dentária) e mandíbula
    B = boca_marcos(p)
    by, xc = B["by"], B["xc"]
    D += 0.022 * g2(0.0, by + 0.03, 0.17, 0.17, pot=2.4) * frente
    D += 0.007 * (0.5 + 1.3 * s + 0.5 * p["mandibula"]) * curva([(0.12, -0.9), (0.3, -0.84), (0.43, -0.76), (0.5, -0.64)], 0.028, [0.6, 1, 1, 0.8]) * _ss(0.05, -0.2, Z0)
    # sulco nasolabial: a bochecha termina numa dobra que desce da asa do nariz
    pts_nl = np.array([(0.15, -0.2), (0.2, -0.3), (xc + 0.035, by + 0.015), (xc + 0.05, by - 0.08)])
    D += (0.004 + 0.012 * vel + 0.002 * jov) * curva([tuple(q + (0.035, 0.0)) for q in pts_nl], 0.035, [0.4, 1, 1, 0.5]) * frente
    D -= (0.003 + 0.009 * vel) * curva([tuple(q) for q in pts_nl], 0.012, [0.3, 1, 1, 0.4]) * frente
    # idade: papada lateral (jowl) com o sulco à frente, bolsa e sulco sob os olhos
    if vel > 0:
        D += 0.012 * vel * g2(0.37, -0.74, 0.07, 0.06) * frente
        D -= 0.007 * vel * g2(0.23, -0.76, 0.035, 0.06) * frente
        D += 0.006 * vel * g2(0.3, 0.065, 0.075, 0.025) * frente
        D -= 0.005 * vel * g2(0.25, 0.025, 0.07, 0.016, rot=-15) * frente
    # modíolo (o nó de músculo ao lado do canto da boca)
    D += 0.003 * g2(xc + 0.035, by - 0.01, 0.035, 0.04) * frente
    # ---------------- queixo e sulco mentolabial
    # queixo fixo (a boca desceu para o terço inferior ficar 1/3 lábio : 2/3 queixo)
    yq = -0.787 - 0.01 * s
    D += (0.045 + 0.01 * qx) * g2(0.0, yq, 0.1 + 0.03 * qx + 0.035 * s, 0.1, pot=3.0) * frente
    if s > 0.5:
        D += 0.008 * g2(0.075, yq - 0.04, 0.05, 0.05) * frente
    D -= 0.007 * curva([(0.0, by - 0.175), (0.08, by - 0.165), (0.16, by - 0.14)], 0.022, [1, 0.9, 0.4]) * frente
    R = R + D

    # ---------------- nariz (campo de altura) ----------------------------
    nc, nl, npj = p["nariz_comp"], p["nariz_larg"] * (1 + 0.07 * s), p["nariz_proj"]
    dor, pt = p["nariz_dorso"], p["nariz_ponta"]
    tab_n = np.array([
        # y       z       w      c     h
        (0.30, -0.900, 0.1, 1.0, 0.04),
        (0.24, -0.925, 0.086, 0.9, 0.05),
        (0.16, -0.952, 0.074, 0.7, 0.058),
        (0.08, -0.99, 0.068, 0.6, 0.062),
        (0.00, -1.032, 0.066, 0.55, 0.066),
        (-0.06, -1.074, 0.067, 0.6, 0.07),
        (-0.10, -1.112, 0.068, 0.7, 0.074),
        (-0.13, -1.142, 0.076, 1.0, 0.07),
        (-0.155, -1.157, 0.08, 1.1, 0.066),
        (-0.185, -1.142, 0.076, 1.1, 0.06),
        (-0.21, -1.100, 0.062, 1.0, 0.05),
        (-0.235, -1.050, 0.045, 0.8, 0.035),
        (-0.258, -1.005, 0.04, 0.8, 0.02),
        (-0.275, -0.975, 0.045, 0.8, 0.03),
        (-0.3, -0.92, 0.05, 0.8, 0.04),
    ])
    yy = 0.25 + (tab_n[:, 0] - 0.25) * nc
    yy = np.where(tab_n[:, 0] < -0.08, yy + 0.014 * pt, yy)
    zz = -0.95 + (tab_n[:, 1] + 0.95) * npj
    zz -= 0.014 * dor * np.exp(-((tab_n[:, 0] - 0.04) / 0.07) ** 2)
    zr = _pchip(yy, zz)
    wr = _pchip(yy, tab_n[:, 2] * nl)
    cr = _pchip(yy, tab_n[:, 3])
    hr = _pchip(yy, tab_n[:, 4])
    y_top, y_bot = yy.max(), yy.min()

    def z_nariz(x, y):
        yc = np.clip(y, y_bot, y_top)
        w = wr(yc)
        c = np.maximum(cr(yc), 0.05)
        t = np.abs(x) / w
        f = (np.sqrt(t * t + c * c) - c) / (np.sqrt(1 + c * c) - c)
        z = zr(yc) + hr(yc) * f
        z += 3.0 * np.maximum(y_bot - y, 0) + 3.0 * np.maximum(y - y_top, 0)
        z += 3.0 * np.maximum(np.abs(x) - 2.2 * w, 0)
        return z

    # ---------------- lábios (campos de altura) --------------------------
    ls, li = p["labio_sup"], p["labio_inf"]
    sub_y = -0.258 - 0.02 * (nc - 1)

    def borda_sup(x):
        u = np.clip(np.abs(x) / xc, 0, 1)
        h = (0.064 * ls * (1 - u ** 2.4) + 0.004)
        bow = 0.007 * ls * np.exp(-((np.abs(x) - 0.048) / 0.028) ** 2) - 0.006 * ls * np.exp(-(x / 0.016) ** 2)
        return y_boca(B, x) + h + bow * (1 - u)

    def z_lab_sup(x, y):
        u = np.clip(np.abs(x) / xc, 0, 1.3)
        xq = np.clip(x, -xc, xc)
        zm = z_boca(B, xq)
        ym = y_boca(B, xq)
        yb_ = borda_sup(x)
        t = (y - ym) / np.maximum(yb_ - ym, 1e-4)
        pro = 0.036 * ls * np.clip(1 - u ** 1.7, 0, 1) + 0.004
        # vermelhão: sai da fenda, cresce até ~45% e chega à borda ainda saliente
        gv = 0.25 + 0.75 * np.sin(np.clip(t, 0, 1) * math.pi * 0.62) ** 0.8 - 0.1 * np.clip(t - 0.75, 0, 1)
        z_v = zm - pro * gv
        # rolinho branco na borda
        z_v -= 0.0022 * np.exp(-((t - 1.0) / 0.09) ** 2) * (1 - u)
        # pele do lábio de cima (acima da borda): recua até o subnasal, côncava
        ts = np.clip((y - yb_) / np.maximum(sub_y - yb_, 1e-3), 0, 1)
        z_b = zm - pro * (0.25 + 0.75 * math.sin(math.pi * 0.62) ** 0.8 - 0.025)
        z_sub = -1.006 + 0.8 * (zm - B["zf"])
        z_s = z_b + (z_sub - z_b) * ts + 0.012 * np.sin(ts * math.pi) * (1 - u)
        # filtro: colunas e covinha
        z_s -= 0.003 * np.exp(-((np.abs(x) - 0.038) / 0.012) ** 2) * np.sin(np.clip(ts * 1.1, 0, 1) * math.pi) ** 0.5
        z_s += 0.002 * np.exp(-(x / 0.014) ** 2) * np.sin(np.clip(ts, 0, 1) * math.pi) ** 0.5
        z = np.where(t <= 1.0, z_v, z_s)
        # para os lados o lábio afunda na bochecha
        z += 0.03 * _ss(0.95, 1.3, np.abs(x) / xc)
        return z

    def z_lab_inf(x, y):
        u = np.clip(np.abs(x) / xc, 0, 1.3)
        xq = np.clip(x, -xc, xc)
        zm = z_boca(B, xq)
        ym = y_boca(B, xq)
        hl = 0.068 * li * (1 - np.clip(u, 0, 1) ** 2.1) + 0.004
        t = (ym - y) / hl
        pro = 0.033 * li * np.clip(1 - u ** 1.5, 0, 1) + 0.003
        gv = 0.2 + 0.8 * np.sin(np.clip(t, 0, 1.0) * math.pi * 0.72) ** 0.9
        z_v = zm - pro * gv
        # abaixo da borda: recua para o sulco mentolabial
        tb = np.clip(t - 1.0, 0, 3)
        g_b = 0.2 + 0.8 * math.sin(math.pi * 0.72) ** 0.9
        z_b = zm - pro * g_b + 0.055 * li * (1 - np.exp(-tb * 2.0)) * (1 - 0.5 * np.clip(u, 0, 1))
        z = np.where(t <= 1.0, z_v, z_b)
        z += 0.03 * _ss(0.95, 1.3, np.abs(x) / xc)
        return z

    def z_labios(x, y):
        return np.where(y >= y_boca(B, x), z_lab_sup(x, y), z_lab_inf(x, y))

    # os lábios SUBSTITUEM a face onde a máscara vale 1 (mistura no raio):
    # sem degraus nem placas nas bordas, a transição é suave e controlada.
    Rl = _raio_campo(z_labios, Y, A, 0.5, 1.3)
    Xs = R * S
    uu = np.abs(Xs) / xc
    ym = y_boca(B, Xs)
    hl = 0.068 * li * np.clip(1 - np.clip(uu, 0, 1) ** 2.1, 0, 1) + 0.004
    tinf = (ym - Y) / hl
    w = (1 - _ss(0.8, 1.5, uu))
    w = w * np.where(Y >= ym, 1 - _ss(sub_y - 0.06, sub_y + 0.008, Y), 1 - _ss(1.6, 3.0, tinf))
    w = w * (Rl > 0) * _ss(-0.5, -0.75, Z0)
    DEBUG["lab"] = (Rl, R.copy(), w, Y, Xs)
    R = R + w * (Rl - R)

    # ---------------- nariz por cima de tudo
    Rn = _raio_campo(z_nariz, Y, A, 0.5, 1.4)
    R = _smax(R, Rn, 0.03)
    # asas do nariz: volume somado (o sulco alar é cavado depois, em SDF)
    Xs = R * S
    cx, cy = 0.112 * nl, -0.2 + 0.01 * (1 - nc)
    q = ((np.abs(Xs) - cx) / (0.068 * nl)) ** 2 + ((Y - cy) / 0.05) ** 2
    R = R + 0.017 * np.maximum(1 - q, 0) ** 0.6 * _ss(-0.6, -0.8, Z0)
    return R


# =============================================================================
#  PELE: crânio, rosto, orelhas, pescoço
# =============================================================================
def cabeca_pele(m, p, M, P="pele", fenda_olhos=None, cortar_fenda=None, regiao_palpebra=None, orelha=None):
    s = p["sexo"]
    e = p["esc"]
    ini = len(m.prims)

    def V(x, y, z):
        return np.array([x * e, y * e, z * e])

    ca = p["cranio_alt"]
    ox, oy, oz = M.olho
    idade = p["idade"]
    nl, nc = p["nariz_larg"] * (1 + 0.07 * s), p["nariz_comp"]

    # ---------------- crânio + rosto (tabela radial com o relevo)
    tab, y0, dy, da = tabela_cabeca(p)
    H.radial(m, P, tab, y0, dy, da)
    m.elipsoide(P, V(0, 0.62 + 0.1 * ca, 0.3), (0.66 * e, (0.64 + 0.1 * ca) * e, 0.62 * e), k=0.16 * e)

    # ---------------- órbitas: a pele afunda entre a arcada e a maçã
    fo = min(max((idade - 20) / 35.0, 0.0), 1.0)
    for sx in (-1, 1):
        E = np.array([sx * ox, oy, oz])
        m.elipsoide(P, E + np.array([sx * 0.012 * e, 0.012 * e, (-0.165 + 0.02 * fo) * e]), (0.19 * e, 0.125 * e, 0.105 * e),
                    k=0.08 * e, op=SUBTRAIR)
        # pele das pálpebras envolvendo o globo (com a saliência da córnea)
        m.esfera(P, E, (R_PALP_FORA + 0.002) * e, k=0.035 * e)
        m.esfera(P, E + np.array([0, 0, -D_CORNEA * e]), (R_CORNEA + 0.02) * e, k=0.03 * e)
        # pálpebra inferior: o tarso (rolinho)
        m.tubo(P, [E + np.array([-sx * 0.11 * e, -0.062 * e, -0.1 * e]), E + np.array([sx * 0.0 * e, -0.084 * e, -0.112 * e]),
                   E + np.array([sx * 0.12 * e, -0.06 * e, -0.092 * e])], [0.01 * e, 0.013 * e, 0.008 * e], k=0.022 * e)

    # ---------------- nariz: narinas, sulco alar, soleira
    sub_y = (-0.258 - 0.02 * (nc - 1)) * e
    for sx in (-1, 1):
        base = np.array([sx * 0.15 * nl * e, -0.222 * e, -0.975 * e])
        sul = [base + np.array([-sx * 0.035 * e, 0.06 * e, -0.012 * e]), base + np.array([sx * 0.008 * e, 0.05 * e, -0.004 * e]),
               base + np.array([sx * 0.018 * e, 0.0, 0.0]), base + np.array([-sx * 0.004 * e, -0.03 * e, 0.012 * e])]
        m.tubo(P, sul, [0.005 * e, 0.0065 * e, 0.0065 * e, 0.004 * e], k=0.008 * e, op=SUBTRAIR)
        # narina: abertura em gota, por baixo, entre a columela e a asa
        m.elipsoide(P, np.array([sx * 0.05 * nl * e, sub_y + 0.03 * e, -1.06 * e]), (0.022 * nl * e, 0.014 * e, 0.042 * e),
                    k=0.008 * e, rot=rot_euler(y=-22 * sx, x=-14), op=SUBTRAIR)

    # ---------------- boca: comissuras, fenda e cavidade
    B = boca_marcos(p, M)
    xc = B["xc"]
    for sx in (-1, 1):
        cx = sx * xc
        cz = float(z_boca(B, np.array([xc]))[0])
        cy = float(y_boca(B, np.array([xc]))[0])
        m.cone(P, (cx * 0.95, cy, cz - 0.003 * e), (cx * 1.1, cy - 0.003 * e, cz + 0.03 * e), 0.004 * e, 0.0025 * e, k=0.008 * e, op=SUBTRAIR)
    _fenda_boca(m, P, B, e, op=SUBTRAIR)
    _cavidade(m, P, B, e, op=SUBTRAIR)

    # ---------------- olhos: fenda e cavidade do globo
    fendas = fenda_olhos(p, M)
    for sx, f in fendas.items():
        cortar_fenda(m, P, f, M, k=0.006 * e)
        E = f["E"]
        m.esfera(P, E, R_CAVIDADE * e, k=0.004 * e, op=SUBTRAIR)
        m.esfera(P, E + np.array([0, 0, -D_CORNEA * e]), (R_CORNEA + 0.004) * e, k=0.004 * e, op=SUBTRAIR)
        regiao_palpebra(m, P, f, M, R_PALP_FORA * e + 0.006 * e, grupo_sub=True)
        # carúncula: carninha rosada no canto interno, sobre o globo
        med = f["med"]
        m.elipsoide(P, (med[0] + sx * 0.012 * e, med[1] + 0.003 * e, E[2] - 0.11 * e), (0.009 * e, 0.012 * e, 0.009 * e), k=0.004 * e)

    # ---------------- orelhas
    for sx in (-1, 1):
        orelha(m, P, sx, p, M)

    # ---------------- pescoço
    pc = p["pescoco"]
    for sx in (-1, 1):
        m.tubo(P, [V(sx * 0.52, -0.3, 0.2), V(sx * 0.38, -1.0, -0.05), V(sx * 0.1, -1.8, -0.42)],
               [0.07 * e * pc, 0.065 * e * pc, 0.05 * e], k=0.1 * e)
    if s > 0.5:
        m.elipsoide(P, V(0, -1.12, -0.44), (0.065 * e, 0.09 * e, 0.06 * e), k=0.07 * e, rot=rot_euler(x=-20))
    else:
        m.elipsoide(P, V(0, -1.15, -0.405), (0.045 * e, 0.05 * e, 0.03 * e), k=0.07 * e)

    _bbox_k(m, ini)
    rugas(m, P, p, M, fendas, B)
    return fendas


def _fenda_boca(m, campo, B, e, op=SUBTRAIR, folga=0.0):
    """Lâmina da fenda: elipsoides finos ao longo da linha (curva) da boca, do
    canto ao canto, atravessando os lábios até a cavidade."""
    xc, g = B["xc"], B["gap"] + folga
    n = 15
    for i in range(n):
        u = -1 + 2 * i / (n - 1)
        x = u * xc * 0.97
        zb = float(z_boca(B, np.array([x]))[0])
        yb = float(y_boca(B, np.array([x]))[0])
        h = g * 0.5 * (max(1 - u * u, 0.0)) ** 0.3
        if h < 0.0012 * e:
            continue
        m.elipsoide(campo, (x, yb, zb + 0.08 * e), (xc * 0.14, h, 0.11 * e), k=0.002 * e, op=op, rot=rot_euler(y=-u * 30))


def _cavidade(m, campo, B, e, op=SUBTRAIR):
    by = B["by"]
    m.elipsoide(campo, (0, by - 0.008 * e, -0.73 * e), (0.19 * e, 0.075 * e, 0.2 * e), k=0.03 * e, op=op)
    # vestíbulo: o espaço logo atrás dos lábios, à frente dos dentes
    m.elipsoide(campo, (0, by, -0.9 * e), (0.19 * e, 0.04 * e, 0.055 * e), k=0.025 * e, op=op)


# =============================================================================
#  RUGAS e marcas de expressão
# =============================================================================
def rugas(m, P, p, M, fendas, B):
    e = p["esc"]
    a = float(np.clip((p["idade"] - 25) / 30.0, 0.0, 1.2))
    ox, oy, oz = M.olho
    sul = H.sulco
    xc = B["xc"]
    by = B["by"]
    for sx in (-1, 1):
        E = np.array([sx * ox, oy, oz])
        # dobra sob a pálpebra inferior (todo mundo) e sulco lacrimal (idade)
        sul(m, P, [E + np.array([-sx * 0.085 * e, -0.105 * e, -0.3 * e]), E + np.array([0, -0.118 * e, -0.3 * e]),
                   E + np.array([sx * 0.1 * e, -0.104 * e, -0.3 * e])], [0.006 * e, 0.008 * e, 0.006 * e],
            [0.0002 * e, (0.0007 + 0.002 * a) * e, 0.0002 * e], k=0.01 * e, n_amostras=8)
    if a <= 0.15:
        return
    for sx in (-1, 1):
        E = np.array([sx * ox, oy, oz])
        for j, ang in enumerate((-30, -8, 16)):
            t = math.radians(ang)
            ini = E + np.array([sx * 0.175 * e, 0.0, -0.2 * e])
            fim = ini + np.array([sx * math.cos(t) * 0.09 * e, math.sin(t) * 0.09 * e, 0.0])
            sul(m, P, [ini, (ini + fim) * 0.5, fim], [0.003 * e, 0.0035 * e, 0.002 * e], [0.0002 * e, 0.0014 * e * a, 0.0002 * e], k=0.006 * e,
                n_amostras=6)
        sul(m, P, [(sx * (xc + 0.02 * e), by - 0.04 * e, -1.0 * e), (sx * (xc + 0.01 * e), by - 0.14 * e, -1.0 * e),
                   (sx * (xc - 0.01 * e), by - 0.23 * e, -1.0 * e)],
            [0.006 * e, 0.009 * e, 0.006 * e], [0.0004 * e, 0.0022 * e * a, 0.0002 * e], k=0.012 * e, n_amostras=8)
    for j, y in enumerate((0.6, 0.69, 0.78)):
        pts = []
        for i in range(7):
            x = -0.34 + i * 0.113
            pts.append((x * e, (y + 0.01 * math.sin(i * 1.7 + j)) * e, -1.0 * e))
        sul(m, P, pts, [0.003 * e] + [0.0045 * e] * 5 + [0.003 * e], [0.0002 * e] + [0.0016 * e * a] * 5 + [0.0002 * e], k=0.008 * e,
            n_amostras=14)
    for sx in (-1, 1):
        sul(m, P, [(sx * 0.04 * e, oy + 0.13 * e, -1.0 * e), (sx * 0.048 * e, oy + 0.19 * e, -1.0 * e), (sx * 0.055 * e, oy + 0.24 * e, -1.0 * e)],
            [0.003 * e, 0.004 * e, 0.003 * e], [0.0002 * e, 0.0018 * e * a, 0.0002 * e], k=0.006 * e, n_amostras=6)


# =============================================================================
#  PESO DA MANDÍBULA e MÁSCARAS
# =============================================================================
def peso_mandibula(v, p, M):
    """0..1: quanto cada vértice gira com a mandíbula. Lábio de baixo e
    queixo 1, lábio de cima 0; a boca abre em elipse (cantos quase parados)
    e a transição é larga nas comissuras e nas bochechas (sem esticar)."""
    e = M.e
    B = boca_marcos(p, M)
    xc = B["xc"]
    x, y, z = v[:, 0], v[:, 1], v[:, 2]
    ax = np.abs(x)
    hy, hz = M.dobradica[1], M.dobradica[2]
    yb = y_boca(B, np.minimum(ax, xc))
    zb = z_boca(B, np.minimum(ax, xc))
    ang_b = np.arctan2(-(yb - hy), -(zb - hz))
    ang_v = np.arctan2(-(y - hy), -(z - hz))
    r = np.hypot(y - hy, z - hz)
    d = (ang_v - ang_b) * r                       # >0 abaixo da fenda (em dm)
    # largura da transição: fina entre os lábios, larga nos cantos e bochechas
    fora = np.clip((ax - xc * 0.82) / (xc * 0.55), 0, 1)
    L = 0.004 * e + 0.26 * e * fora ** 1.4
    dentro = _ss(-0.94 * e, -0.86 * e, z) * (1 - fora)
    L = L + 0.06 * e * dentro
    w = _ss(-L * 0.5, L * 0.5, d)
    # a boca abre em elipse: o lábio de baixo gira menos perto dos cantos;
    # o queixo (mais abaixo) gira inteiro
    u = np.clip(ax / xc, 0, 1)
    lente = 0.3 + 0.7 * np.sqrt(np.clip(1 - u ** 2, 0, 1))
    lente = np.where(ax > xc, 0.3, lente)
    baixo = _ss(0.03 * e, 0.17 * e, d)
    w = w * (lente + (1 - lente) * baixo)
    w *= 1.0 - _ss(58.0, 84.0, np.degrees(ang_v))
    w *= np.clip(-(z - hz) / (0.25 * e), 0, 1)
    w *= 1.0 - np.clip((ax - 0.55 * e) / (0.1 * e), 0, 1)
    return w


def mascara_boca(p, M):
    """Modelo auxiliar: fenda + cavidade (para a máscara de mucosa)."""
    e = p["esc"]
    m = Modelo(["boca"])
    B = boca_marcos(p, M)
    _fenda_boca(m, "boca", B, e, op=UNIR, folga=0.006 * e)
    _cavidade(m, "boca", B, e, op=UNIR)
    return m


def labio_mascara(v, p, M):
    """0..1 vermelhão (pela posição na linha da boca e as bordas)."""
    e = M.e
    B = boca_marcos(p, M)
    xc = B["xc"]
    ls, li = p["labio_sup"], p["labio_inf"]
    x, y, z = v[:, 0] / e, v[:, 1] / e, v[:, 2] / e
    Bu = boca_marcos(p)
    u = np.clip(np.abs(x) / Bu["xc"], 0, 1.5)
    ym = y_boca(Bu, x)
    hs = 0.064 * ls * (1 - np.clip(u, 0, 1) ** 2.4) + 0.004
    bow = 0.007 * ls * np.exp(-((np.abs(x) - 0.048) / 0.028) ** 2) - 0.006 * ls * np.exp(-(x / 0.016) ** 2)
    top = ym + hs + bow * (1 - np.clip(u, 0, 1))
    hl = 0.068 * li * (1 - np.clip(u, 0, 1) ** 2.1) + 0.004
    bot = ym - hl
    dentro_y = _ss(top + 0.006, top - 0.007, y) * _ss(bot - 0.013, bot + 0.008, y)
    dentro_x = 1 - _ss(1.0, 1.12, u)
    frente = _ss(-0.8, -0.9, z)
    return dentro_y * dentro_x * frente


def extra_pele(p, M, fendas):
    """Canais extras da pele: G = mucosa/profundidade da boca, B = vermelhão,
    A = peso da mandíbula."""
    mask = mascara_boca(p, M)
    e = M.e
    B = boca_marcos(p, M)

    def f(malha, aval):
        v = np.asarray(malha.vertices)
        d = H.avaliar(mask, v)[:, 0]
        na_boca = 1.0 - np.clip(d / (0.008 * e), 0, 1)
        zf = z_boca(B, np.minimum(np.abs(v[:, 0]), B["xc"]))
        fundo = np.clip((v[:, 2] - (zf + 0.015 * e)) / (0.17 * e), 0, 1)
        g = na_boca * (0.18 + 0.82 * fundo)
        for sx, fe in fendas.items():
            E = fe["E"]
            r = np.linalg.norm(v - E, axis=1)
            margem = 1.0 - np.clip((r - (R_OLHO + 0.004) * e) / (0.01 * e), 0, 1)
            frente = np.clip((E[2] - 0.05 * e - v[:, 2]) / (0.03 * e), 0, 1)
            g = np.maximum(g, 0.12 * margem * frente)
        lab = labio_mascara(v, p, M) * (1 - _ss(0.3, 0.6, g))
        a = peso_mandibula(v, p, M)
        a = _peso_harmonico(malha, v, a, na_boca > 0.5, B, e)
        return g, lab, a
    return f


def _peso_harmonico(malha, v, a, dentro, B, e):
    """Dentro da boca (fenda, vestíbulo, cavidade) o peso da mandíbula é a
    solução de Laplace na própria malha: o céu da boca fica preso ao crânio
    (0), o assoalho à mandíbula (1), e as paredes se esticam por igual ao abrir
    (sem triângulos que pulam de 0 para 1 = sem estilhaços)."""
    import scipy.sparse as sp
    from scipy.sparse.linalg import spsolve
    by = B["by"]
    zf = z_boca(B, np.minimum(np.abs(v[:, 0]), B["xc"]))
    atras = v[:, 2] > zf + 0.035 * e
    fixo = ~dentro
    a = a.copy()
    ceu = dentro & atras & (v[:, 1] > by + 0.03 * e)
    chao = dentro & atras & (v[:, 1] < by - 0.04 * e)
    a[ceu] = 0.0
    a[chao] = 1.0
    fixo = fixo | ceu | chao
    livre = ~fixo
    if livre.sum() == 0:
        return a
    ar = np.asarray(malha.edges_unique)
    n = len(v)
    W = sp.coo_matrix((np.ones(len(ar) * 2), (np.concatenate([ar[:, 0], ar[:, 1]]), np.concatenate([ar[:, 1], ar[:, 0]]))),
                      shape=(n, n)).tocsr()
    grau = np.asarray(W.sum(axis=1)).ravel()
    L = sp.diags(grau) - W
    il = np.where(livre)[0]
    ib = np.where(fixo)[0]
    Lff = L[il][:, il].tocsc()
    Lfb = L[il][:, ib]
    rhs = -Lfb.dot(a[ib])
    # vértices livres sem ligação com nada fixo: um pouquinho de ancoragem
    Lff = Lff + sp.diags(np.full(len(il), 1e-6))
    a[il] = np.clip(spsolve(Lff, rhs + 1e-6 * a[il]), 0, 1)
    return a


def extra_palp(fendas, e):
    """Pálpebras superiores: G = linha d'água (margem úmida encostada no
    globo), B = 0 (sem vermelhão), A = 0 (não gira com a mandíbula)."""
    def f(malha, aval):
        v = np.asarray(malha.vertices)
        g = np.zeros(len(v))
        for sx, fe in fendas.items():
            E = fe["E"]
            r = np.linalg.norm(v - E, axis=1)
            g = np.maximum(g, 0.12 * (1.0 - np.clip((r - (R_PALP_DENTRO - 0.002) * e) / (0.008 * e), 0, 1)))
        return g, np.zeros(len(v)), np.zeros(len(v))
    return f


# =============================================================================
#  SOBRANCELHAS E CÍLIOS DE BAIXO (cartões de fio)
# =============================================================================
def sobrancelha_fios(pele_m, p, M, cicatriz=None, n_por_lado=330):
    """Sobrancelhas como fios: cada fio é uma fita estreita (2 segmentos)
    deitada sobre a pele, nascendo na arcada e penteada como de verdade
    (para cima na cabeça, para fora no corpo, para baixo na cauda, em espinha
    de peixe no meio). O shader recorta a fita num fio fino com alfa.
    Cores: R = posição atravessada (0/1), G = raiz -> ponta, B = acaso, A = 1."""
    import trimesh
    e = p["esc"]
    ox, oy, oz = M.olho
    rng = np.random.default_rng(p["semente"] + 33)
    dens = p.get("sobr_dens", 1.0)
    esp = p.get("sobr_esp", 1.0)
    V, F, C, N = [], [], [], []
    for sx in (-1, 1):
        cab = np.array([sx * (ox - 0.15 * e), oy + 0.155 * e, -1.0 * e])
        pico = np.array([sx * (ox + 0.05 * e), oy + 0.2 * e + p.get("sobr_arco", 0.0) * e, -1.0 * e])
        cau = np.array([sx * (ox + 0.19 * e), oy + 0.15 * e, -1.0 * e])
        arco = np.array(H.catmull(np.array([cab, pico, cau]), 60))
        n = int(n_por_lado * dens)
        ts = rng.uniform(0, 1, n) ** 0.9
        vs = rng.uniform(-1, 1, n)
        bases = []
        for t, vv in zip(ts, vs):
            c = arco[min(int(t * 59), 59)]
            alt = (0.042 - 0.028 * t) * e * esp
            bases.append(c + np.array([0, vv * 0.5 * alt, 0]))
        s, nrm = H.projetar(pele_m, np.array(bases), "pele")
        for t, vv, b, nn in zip(ts, vs, s, nrm):
            if cicatriz is not None and cicatriz[0] == sx and abs(b[0] - cicatriz[1][0]) < 0.016 * e:
                continue
            # penteado: sobe na cabeça, deita para fora, desce na cauda;
            # no corpo os de cima apontam um pouco para baixo e os de baixo
            # para cima (espinha de peixe)
            ang = 82 - 110 * t ** 0.8 + rng.normal(0, 7)
            if t > 0.2:
                ang += -14 * vv
            a = math.radians(ang)
            d = np.array([sx * math.cos(a), math.sin(a), 0.0])
            d = d - nn * d.dot(nn)
            d /= np.linalg.norm(d)
            L = (0.05 + 0.035 * math.sin(math.pi * min(t * 1.2, 1.0))) * e * rng.uniform(0.7, 1.1)
            larg = 0.0075 * e * rng.uniform(0.85, 1.15)
            lado = np.cross(nn, d)
            lado /= np.linalg.norm(lado)
            ergue = 0.004 * e * rng.uniform(0.5, 1.2)
            pts = [b + nn * 0.0006 * e, b + d * L * 0.5 + nn * ergue, b + d * L + nn * ergue * 0.55]
            base = len(V)
            r = rng.uniform()
            for j, q in enumerate(pts):
                for k in (0, 1):
                    V.append(q + lado * (k - 0.5) * larg)
                    C.append((k, j / 2.0, r, 1.0))
                    N.append(nn)
            for j in range(2):
                a0 = base + j * 2
                F.append((a0, a0 + 2, a0 + 1))
                F.append((a0 + 1, a0 + 2, a0 + 3))
    m = trimesh.Trimesh(np.array(V), np.array(F), process=False)
    m.vertex_normals = np.array(N)
    m.visual.vertex_colors = (np.clip(np.array(C), 0, 1) * 255).astype(np.uint8)
    return m


def cilios_baixo(fendas, e, comp=0.04, n=40):
    """Cílios inferiores: faixa mais curta e rala presa na margem de baixo,
    saindo para fora e curvando para baixo (mesmas cores dos de cima:
    R = u ao longo, G = v raiz -> ponta)."""
    import trimesh
    V, F, C = [], [], []
    for sx, f in fendas.items():
        E = f["E"]
        ci, ri = f["ci"], f["ri"]
        base = len(V)
        nv = 4
        for i in range(n):
            u = i / (n - 1)
            x = f["med"][0] + (f["lat"][0] - f["med"][0]) * (0.08 + 0.9 * u)
            yy = ci[1] - math.sqrt(max(ri ** 2 - (x - ci[0]) ** 2, 0))
            d = np.array([x - E[0], yy - E[1], 0])
            zz = -math.sqrt(max((R_PALP_DENTRO * e + 0.002 * e) ** 2 - d[0] ** 2 - d[1] ** 2, 0))
            q = np.array([x, yy - 0.003 * e, E[2] + zz])
            fora = q - E
            fora /= np.linalg.norm(fora)
            L = comp * e * (0.35 + 0.75 * math.sin(math.pi * min(u * 1.05, 1.0)) ** 0.7)
            baixo = np.array([0, -1.0, 0])
            for j in range(nv):
                v = j / (nv - 1)
                V.append(q + fora * L * v * 0.75 + baixo * L * (0.25 * v + 0.45 * v * v))
                C.append((u * 0.6, v, 0.0, 1.0))
        for i in range(n - 1):
            for j in range(nv - 1):
                a0 = base + i * nv + j
                a1, b0 = a0 + 1, a0 + nv
                b1 = b0 + 1
                F += [(a0, b0, a1), (a1, b0, b1), (a0, a1, b0), (a1, b1, b0)]
    m = trimesh.Trimesh(np.array(V), np.array(F), process=False)
    m.visual.vertex_colors = (np.clip(np.array(C), 0, 1) * 255).astype(np.uint8)
    return m

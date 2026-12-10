"""
GALÁXIA X — PERSONAGENS: a Almirante Vega, a Dra. Lira Soren, os pilotos
(Tenente Duarte, homem e mulher), os Imperadores Supremos e os povos
libertados (Nerídios, Verdanos e operários de Ferrum).

Escultura por campos de distância (sdf.py + humano_sdf.py), com landmarks
antropométricos reais. Unidade = decímetro (1 = 10 cm); frente = -Z.

Cada nó do .glb se chama "<personagem>_<peça>__<material>" e está nas
coordenadas da cabeça (origem entre os condutos auditivos) ou do corpo; o
Godot (scripts/modelos_povos.gd) monta os pivôs animados:
    cabeca      pele (peso da mandíbula no alfa), cabelo, sobrancelhas, dentes
    palpebras   pálpebras superiores + cílios (giram em volta do olho: piscar)
    mandibula   dentes de baixo + língua (gira na articulação: falar)
    olho        globo (esclera + íris) + córnea — malha única para todos

Uso:  python personagens.py [--so=vega,piloto_homem,...] [--rapido]
"""
import math
import os
import sys
import time

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import sdf  # noqa: E402
import humano_sdf as H  # noqa: E402
from sdf import (Modelo, rot_euler, base_y, SUBTRAIR, UNIR, INTERSECTAR, TEMP_INICIO,  # noqa: E402
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR)
from humano_sdf import nz, catmull, subtrair_grupo, intersectar_grupo  # noqa: E402
import personagens_rosto as R  # noqa: E402

RAPIDO = "--rapido" in sys.argv
FATOR = 1.7 if RAPIDO else 1.0
CACHE = os.path.join(AQUI, "_cache_personagens" + ("_rapido" if RAPIDO else ""))
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d")

R_OLHO = 0.12          # globo ocular (24 mm)
R_CORNEA = 0.085       # curvatura da córnea
D_CORNEA = 0.043       # centro da córnea à frente do centro do olho
R_CAVIDADE = 0.123     # cavidade em que o globo encaixa
R_PALP_DENTRO = 0.131  # face interna da pálpebra superior
R_PALP_FORA = 0.146    # face externa da pálpebra superior


def tri(n):
    return int(n / (FATOR * FATOR))


def circulo3(a, b, c):
    """Centro e raio do círculo (2D) que passa por três pontos."""
    ax, ay = a
    bx, by = b
    cx, cy = c
    d = 2 * (ax * (by - cy) + bx * (cy - ay) + cx * (ay - by))
    ux = ((ax * ax + ay * ay) * (by - cy) + (bx * bx + by * by) * (cy - ay) + (cx * cx + cy * cy) * (ay - by)) / d
    uy = ((ax * ax + ay * ay) * (cx - bx) + (bx * bx + by * by) * (ax - cx) + (cx * cx + cy * cy) * (bx - ax)) / d
    return (ux, uy), math.hypot(ax - ux, ay - uy)


# =============================================================================
#  PERFIS (proporções de cada rosto)
# =============================================================================
BASE = {
    "sexo": 0.0,          # 0 mulher, 1 homem (mistura)
    "idade": 35,
    "olho_x": 0.315,      # meia distância interpupilar
    "olho_y": 0.14,
    "olho_z": -0.70,
    "fenda_alt": 1.0,     # abertura dos olhos
    "fenda_larg": 1.0,
    "inclina": 0.012,     # inclinação do canto externo
    "palp_cobre": 0.015,  # quanto a pálpebra cobre a íris
    "dobra": 0.085,       # altura da dobra da pálpebra acima do centro
    "testa": 0.0,         # inclinação da testa
    "arcada": 0.0,        # arcada supraorbital (0 suave .. 1 forte)
    "zigoma": 0.0,        # maçãs do rosto mais altas/salientes
    "bochecha": 1.0,      # volume das bochechas
    "nariz_comp": 1.0,
    "nariz_larg": 1.0,
    "nariz_proj": 1.0,
    "nariz_dorso": 0.0,   # giba do dorso
    "nariz_ponta": 0.0,   # ponta virada para cima (+) ou caída (-)
    "boca_larg": 1.0,
    "labio_sup": 1.0,
    "labio_inf": 1.0,
    "queixo": 0.0,        # projeção / largura do queixo
    "mandibula": 0.0,     # largura do ângulo da mandíbula
    "pescoco": 1.0,       # grossura do pescoço
    "cranio_alt": 0.0,    # crânio alongado (imperadores)
    "orelha_ponta": 0.0,  # ponta da orelha (imperadores)
    "magro": 0.0,         # rosto descarnado (bochechas fundas)
    "assimetria": 0.0,
    "semente": 1,
}


def perfil(**k):
    p = dict(BASE)
    p.update(k)
    s = p["sexo"]
    # medidas masculinas: rosto mais longo e largo, arcada e queixo fortes
    p.setdefault("esc", 1.0 + 0.055 * s)
    return p


PERFIS = {
    "vega": perfil(idade=55, olho_x=0.31, fenda_alt=0.9, inclina=0.004, palp_cobre=0.022, dobra=0.08, arcada=0.25,
                   zigoma=0.6, bochecha=0.8, nariz_comp=1.04, nariz_larg=0.96, nariz_proj=1.03, nariz_dorso=0.35,
                   nariz_ponta=-0.2, labio_sup=0.82, labio_inf=0.9, queixo=0.25, mandibula=0.3, magro=0.35, sobr_esp=0.85,
                   cilios=0.08, semente=3),
    "lira": perfil(idade=35, olho_x=0.315, fenda_alt=1.05, inclina=0.014, zigoma=0.35, bochecha=1.0, nariz_comp=0.96,
                   nariz_larg=0.95, nariz_proj=0.96, nariz_ponta=0.25, labio_sup=1.08, labio_inf=1.08, queixo=0.0, sobr_esp=0.82,
                   cilios=0.085, semente=5),
    # imperadores supremos: humanos "quase", crânio alongado, orelhas em ponta
    "imperador_1": perfil(sexo=1.0, idade=62, cranio_alt=1.0, orelha_ponta=0.6, magro=0.55, arcada=0.9, zigoma=0.9,
                          fenda_alt=0.85, palp_cobre=0.03, inclina=0.01, nariz_comp=1.1, nariz_proj=1.08, nariz_dorso=0.6,
                          nariz_larg=0.92, labio_sup=0.7, labio_inf=0.78, queixo=0.55, mandibula=0.45, semente=21),
    "imperador_2": perfil(sexo=1.0, idade=45, cranio_alt=1.6, orelha_ponta=1.0, arcada=1.0, zigoma=1.0, magro=0.3,
                          fenda_alt=0.88, palp_cobre=0.03, inclina=0.018, nariz_larg=0.9, nariz_proj=1.04, labio_sup=0.8,
                          labio_inf=0.88, queixo=0.75, mandibula=0.85, pescoco=1.25, semente=23),
    "imperador_3": perfil(sexo=0.0, idade=50, cranio_alt=0.8, orelha_ponta=0.7, zigoma=0.95, magro=0.3, inclina=0.024,
                          fenda_alt=0.9, palp_cobre=0.028, nariz_comp=1.0, nariz_larg=0.92, labio_sup=0.95, labio_inf=1.0,
                          sobr_arco=0.03, sobr_esp=0.85, cilios=0.085, semente=27),
    # piloto mulher: 23 anos, morena, rosto jovem, lábios cheios, sobrancelhas arqueadas
    "piloto_mulher": perfil(idade=23, olho_x=0.316, fenda_alt=1.0, cilios=0.088, inclina=0.014, palp_cobre=0.024, dobra=0.088, zigoma=0.5,
                            bochecha=1.0, nariz_comp=0.96, nariz_larg=0.97, nariz_proj=0.97, nariz_dorso=0.0, nariz_ponta=0.2,
                            labio_sup=1.12, labio_inf=1.16, queixo=0.1, mandibula=0.15, pescoco=1.12, sorriso=0.25, sobr_arco=0.025, palp_inf=0.057,
                            sobr_esp=0.8, sobr_dens=1.1, semente=7),
    # piloto homem: 24 anos, loiro, rosto limpo, mandíbula marcada, meio sorriso
    "piloto_homem": perfil(sexo=1.0, idade=24, olho_x=0.318, fenda_alt=0.94, inclina=0.006, palp_cobre=0.024, dobra=0.08,
                           arcada=0.45, zigoma=0.45, bochecha=0.9, nariz_comp=1.02, nariz_larg=1.0, nariz_proj=1.02,
                           nariz_dorso=0.0, labio_sup=0.95, labio_inf=1.05, queixo=0.45, mandibula=0.55, pescoco=1.3,
                           sorriso=0.5, palp_inf=0.057, sobr_esp=1.15, sobr_dens=1.2, sobr_arco=0.005, semente=11),
}


# =============================================================================
#  CABEÇA HUMANA (pele)
# =============================================================================
class Marcos:
    """Pontos de referência de um rosto (coordenadas da cabeça)."""


def marcos(p):
    s = p["sexo"]
    e = p["esc"]
    M = Marcos()
    M.e = e
    M.olho = np.array([p["olho_x"] * e, p["olho_y"] * e, p["olho_z"] * e])
    # articulação da mandíbula (eixo X)
    M.dobradica = np.array([0.0, -0.06 * e, -0.06 * e])
    M.boca_y = (-0.468 - 0.008 * s) * e
    M.boca_z = -0.995 * e
    M.pivo_cabeca = np.array([0.0, -1.45 * e, 0.12 * e])
    return M


ANG_CHAVE = [0, 20, 40, 60, 75, 90, 110, 135, 160, 180]
# seções horizontais (rosto sem nariz/lábios/orelhas): altura -> raio por ângulo
ANEIS = [
    (1.29, [0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06]),
    (1.25, [0.30, 0.30, 0.29, 0.28, 0.275, 0.27, 0.275, 0.29, 0.31, 0.32]),
    (1.17, [0.50, 0.495, 0.48, 0.455, 0.44, 0.435, 0.44, 0.48, 0.52, 0.54]),
    (1.05, [0.68, 0.67, 0.64, 0.60, 0.575, 0.565, 0.575, 0.63, 0.69, 0.71]),
    (0.90, [0.80, 0.79, 0.75, 0.70, 0.67, 0.66, 0.67, 0.72, 0.78, 0.80]),
    (0.65, [0.93, 0.91, 0.85, 0.77, 0.72, 0.70, 0.72, 0.79, 0.87, 0.90]),
    (0.42, [0.96, 0.94, 0.87, 0.775, 0.715, 0.69, 0.71, 0.80, 0.89, 0.92]),
    (0.30, [0.975, 0.955, 0.87, 0.765, 0.70, 0.68, 0.70, 0.79, 0.88, 0.91]),
    (0.20, [0.93, 0.93, 0.85, 0.75, 0.685, 0.665, 0.69, 0.775, 0.865, 0.895]),
    (0.14, [0.90, 0.89, 0.83, 0.74, 0.675, 0.655, 0.68, 0.765, 0.85, 0.88]),
    (0.02, [0.91, 0.875, 0.835, 0.745, 0.675, 0.65, 0.665, 0.74, 0.825, 0.855]),
    (-0.12, [0.95, 0.89, 0.81, 0.715, 0.655, 0.63, 0.635, 0.69, 0.77, 0.80]),
    (-0.27, [1.00, 0.94, 0.80, 0.69, 0.63, 0.605, 0.60, 0.63, 0.69, 0.71]),
    (-0.43, [0.99, 0.93, 0.79, 0.65, 0.585, 0.565, 0.555, 0.57, 0.61, 0.63]),
    (-0.58, [0.945, 0.89, 0.75, 0.62, 0.545, 0.53, 0.52, 0.52, 0.55, 0.57]),
    (-0.68, [0.95, 0.875, 0.70, 0.565, 0.51, 0.50, 0.495, 0.50, 0.53, 0.55]),
    (-0.80, [0.955, 0.84, 0.64, 0.52, 0.50, 0.495, 0.49, 0.50, 0.53, 0.55]),
    (-0.90, [0.87, 0.74, 0.56, 0.50, 0.49, 0.49, 0.49, 0.50, 0.53, 0.55]),
    (-0.97, [0.66, 0.60, 0.52, 0.49, 0.485, 0.485, 0.49, 0.50, 0.53, 0.55]),
    (-1.07, [0.47, 0.475, 0.48, 0.485, 0.485, 0.485, 0.49, 0.50, 0.53, 0.55]),
    (-1.40, [0.47, 0.475, 0.48, 0.49, 0.495, 0.50, 0.505, 0.52, 0.55, 0.57]),
    (-1.70, [0.50, 0.51, 0.52, 0.54, 0.55, 0.56, 0.56, 0.57, 0.60, 0.62]),
    (-1.95, [0.56, 0.58, 0.60, 0.63, 0.65, 0.66, 0.66, 0.66, 0.68, 0.70]),
]


def tabela_cabeca_v1(p):
    """(versão 1, sem uso) Tabela radial da cabeça + pescoço."""
    from scipy.interpolate import PchipInterpolator
    e = p["esc"]
    s = p["sexo"]
    ang = np.radians(ANG_CHAVE)
    ys = np.array([a[0] for a in ANEIS])
    R = np.array([a[1] for a in ANEIS], float)

    def mexe(y_alvo, larg_y, a_alvo, larg_a, valor):
        gy = np.exp(-((ys - y_alvo) / larg_y) ** 2)
        ga = np.exp(-((np.array(ANG_CHAVE) - a_alvo) / larg_a) ** 2)
        R[:] += valor * gy[:, None] * ga[None, :]

    mb, qx, zg, mg = p["mandibula"], p["queixo"], p["zigoma"], p["magro"]
    mexe(-0.6, 0.12, 75, 22, 0.035 * mb)          # ângulo da mandíbula
    mexe(-0.75, 0.1, 20, 15, 0.025 * qx)          # queixo largo
    mexe(-0.8, 0.08, 0, 12, 0.012 * qx)
    mexe(0.02, 0.1, 45, 14, 0.02 * zg)            # maçãs salientes
    mexe(-0.27, 0.12, 55, 14, -0.04 * mg)         # vazio da bochecha
    mexe(-0.12, 0.1, 50, 14, -0.02 * mg)
    mexe(0.3, 0.07, 10, 25, 0.02 * p["arcada"])   # arcada
    pc = p["pescoco"] - 1.0
    for i, y in enumerate(ys):
        if y < -1.0:
            R[i] += 0.5 * pc * (1.0 - 0.3 * np.cos(ang))
    ca = p["cranio_alt"]
    if ca:
        mexe(0.9, 0.25, 180, 60, 0.04 * ca)
    jov = float(np.clip((32 - p["idade"]) / 10.0, 0.0, 1.0))
    mexe(-0.22, 0.14, 48, 16, 0.022 * jov * p["bochecha"])   # coxim da bochecha (rosto jovem)
    mexe(-0.62, 0.12, 60, 20, -0.02 * (1 - s))                # mandíbula feminina mais estreita
    # mistura masculina já está na escala; homens têm pescoço mais largo dos lados
    if s > 0.5:
        mexe(-1.4, 0.4, 90, 60, 0.03 * s)
    # interpolação fina: ângulo (espelhado, periódico) e altura
    na = 73
    afino = np.linspace(0, np.pi, na)
    angx = np.concatenate([-ang[:0:-1], ang, 2 * np.pi - ang[-2::-1]])
    tmp = np.zeros((len(ys), na))
    for i in range(len(ys)):
        vals = np.concatenate([R[i][:0:-1], R[i], R[i][-2::-1]])
        tmp[i] = PchipInterpolator(angx, vals)(afino)
    if s < 0.5:
        # terço inferior do rosto mais curto (queixo sobe)
        ys = np.where(ys < -0.35, -0.35 + (ys + 0.35) * (0.95 + 0.05 * s), ys)
        ys = np.where(ys < -1.05, ys - 0.05 * (1 - s) * 0.0, ys)
    dy = 0.02
    yf = np.arange(ys[-1], ys[0] + 1e-6, dy)
    tab = np.zeros((len(yf), na))
    for j in range(na):
        tab[:, j] = PchipInterpolator(ys[::-1], tmp[::-1, j])(yf)
    return tab * e, yf[0] * e, dy * e, afino[1] - afino[0]


def cabeca_pele(m, p, M, P="pele"):
    """Esculpe crânio, rosto, orelhas e pescoço no campo P."""
    s = p["sexo"]
    e = p["esc"]
    idade = p["idade"]

    def V(x, y, z):
        return (x * e, y * e, z * e)

    ca = p["cranio_alt"]
    ox, oy, oz = M.olho
    arc = p["arcada"]
    # ---------------- crânio + forma geral do rosto e pescoço (tabela radial)
    tab, y0, dy, da = tabela_cabeca(p)
    H.radial(m, P, tab, y0, dy, da)
    m.elipsoide(P, V(0, 0.62 + 0.1 * ca, 0.3), (0.66 * e, (0.64 + 0.1 * ca) * e, 0.62 * e), k=0.2 * e)
    # arcada supraorbital e glabela (bordas nítidas)
    for sx in (-1, 1):
        m.elipsoide(P, (sx * (ox + 0.03 * e), oy + 0.16 * e, oz - 0.17 * e),
                    ((0.17 + 0.02 * arc) * e, (0.04 + 0.012 * arc) * e, (0.05 + 0.02 * arc) * e), k=0.06 * e,
                    rot=rot_euler(z=-12 * sx, y=-20 * sx))
    # maçã do rosto: aresta inferior definida
    zg = p["zigoma"]
    for sx in (-1, 1):
        m.elipsoide(P, (sx * 0.43 * e, (-0.0 + 0.03 * zg) * e, -0.66 * e), (0.14 * e, 0.075 * e, 0.11 * e), k=0.07 * e,
                    rot=rot_euler(z=-20 * sx, y=-35 * sx))
    # sulco mentolabial e queixo
    qx = p["queixo"]
    m.cone(P, V(-0.1, -0.6, -0.955), V(0.1, -0.6, -0.955), 0.016 * e, 0.016 * e, k=0.05 * e, op=SUBTRAIR)
    m.elipsoide(P, V(0, -0.76 - 0.015 * qx, -0.885), ((0.12 + 0.04 * qx) * e, 0.1 * e, 0.07 * e), k=0.06 * e)

    # ---------------- nariz
    nc, nl, npj = p["nariz_comp"], p["nariz_larg"], p["nariz_proj"]
    ny0 = oy + 0.11 * e            # násio
    nz0 = (-0.915 - 0.01 * arc) * e
    ponta = np.array([0, (-0.15 - 0.03 * (nc - 1)) * e, (-1.155 - 0.08 * (npj - 1)) * e])
    ponta[1] += 0.015 * p["nariz_ponta"] * e
    rhin = np.array([0, (0.05 - 0.02 * (nc - 1)) * e, (-1.03 - 0.04 * (npj - 1)) * e])
    rhin[2] -= 0.012 * p["nariz_dorso"] * e
    supra = ponta + np.array([0, 0.065 * e, 0.04 * e])
    sub = np.array([0, (-0.255 - 0.02 * (nc - 1)) * e, -1.0 * e])
    # pirâmide nasal: paredes laterais planas que encontram o dorso numa aresta
    # nítida e descem até a face (grupo temporário: caixa ∩ planos)
    N0 = np.array([0.0, ny0, nz0])
    d = supra - N0
    d /= np.linalg.norm(d)
    nf = np.array([0.0, -d[2], d[1]])
    nf /= np.linalg.norm(nf)
    meio = (N0 + supra) * 0.5
    m.caixa(P, (0, (ny0 + sub[1]) * 0.5, -0.95 * e), (0.2 * e, (ny0 - sub[1]) * 0.5 + 0.02 * e, 0.2 * e), op=TEMP_INICIO)
    m.plano(P, nf, N0 + nf * (0.036 * e), op=TEMP_INTERSECTAR)
    for sx in (-1, 1):
        a = math.radians(38)
        n0 = np.array([sx * math.cos(a), 0.0, -math.sin(a)])
        n0 -= d * n0.dot(d)
        n0 /= np.linalg.norm(n0)
        # parede mais larga embaixo: gira a normal um pouco para fora ao descer
        q = N0 + np.array([sx * (0.02 + 0.01 * s) * e, 0, 0]) + nf * 0.03 * e
        m.plano(P, n0 + np.array([0, -0.12, 0]), q, op=TEMP_INTERSECTAR)
    m.plano(P, (0, -1, 0.25), (0, sub[1] + 0.06 * e, -1.0 * e), op=TEMP_INTERSECTAR)
    m.gravar(P, k=0.035 * e)
    # arredonda de leve a aresta do dorso (osso -> cartilagem)
    m.cone(P, N0 + nf * 0.004 * e, rhin, 0.034 * e, (0.04 + 0.006 * s) * e, k=0.02 * e)
    m.cone(P, rhin, supra, (0.04 + 0.006 * s) * e, 0.042 * e, k=0.02 * e)
    # ponta (lóbulo) com os dois domos discretos
    m.elipsoide(P, ponta + np.array([0, 0.005 * e, 0.032 * e]), (0.058 * e * nl, 0.056 * e, 0.052 * e), k=0.04 * e)
    for sx in (-1, 1):
        m.elipsoide(P, ponta + np.array([sx * 0.024 * e, 0.01 * e, 0.024 * e]), (0.036 * e, 0.044 * e, 0.04 * e), k=0.03 * e)
    # columela
    m.cone(P, ponta + np.array([0, -0.03 * e, 0.03 * e]), sub + np.array([0, 0.01 * e, -0.008 * e]), 0.018 * e, 0.022 * e, k=0.025 * e)
    for sx in (-1, 1):
        asa = np.array([sx * 0.1 * nl * e, sub[1] + 0.045 * e, -1.0 * e])
        m.tubo(P, [ponta + np.array([sx * 0.045 * nl * e, -0.02 * e, 0.035 * e]), asa + np.array([sx * 0.0 * e, 0.01 * e, -0.03 * e]),
                   asa + np.array([sx * 0.008 * nl * e, 0.004 * e, 0.012 * e]), asa + np.array([-sx * 0.012 * e, -0.02 * e, 0.038 * e])],
               [0.022 * e, 0.034 * e, 0.033 * e, 0.016 * e], k=0.022 * e, k_interno=0.02 * e)
        # sulco alar: a asa pousa na face (aresta nítida)
        m.tubo(P, [asa + np.array([sx * 0.0 * e, 0.06 * e, 0.035 * e]), asa + np.array([sx * 0.04 * nl * e, 0.03 * e, 0.03 * e]),
                   asa + np.array([sx * 0.048 * nl * e, -0.01 * e, 0.025 * e]), asa + np.array([sx * 0.03 * e, -0.045 * e, 0.035 * e])],
               [0.004 * e, 0.007 * e, 0.007 * e, 0.004 * e], k=0.012 * e, op=SUBTRAIR)
        # narinas (embaixo, viradas para baixo e para dentro)
        m.elipsoide(P, np.array([sx * 0.048 * nl * e, sub[1] + 0.016 * e, -1.055 * e]), (0.021 * nl * e, 0.012 * e, 0.04 * e), k=0.008 * e,
                    rot=rot_euler(y=-22 * sx, x=-8), op=SUBTRAIR)
    # soleira do nariz se fundindo no lábio
    m.elipsoide(P, sub + np.array([0, 0.012 * e, 0.03 * e]), (0.085 * e, 0.025 * e, 0.035 * e), k=0.03 * e)

    # ---------------- boca
    bl = p["boca_larg"] * (1 + 0.04 * s)
    ls, li = p["labio_sup"], p["labio_inf"]
    by, bz = M.boca_y, M.boca_z - 0.012 * e
    sr = p.get("sorriso", 0.0)
    canto = np.array([0.235 * bl * e, by - 0.005 * e + 0.013 * sr * e, -0.895 * e + 0.008 * sr * e])
    # filtro: duas colunas e a covinha
    for sx in (-1, 1):
        m.cone(P, (sx * 0.024 * e, sub[1] - 0.02 * e, -0.99 * e), (sx * 0.032 * e, by + 0.055 * e * ls, -0.995 * e), 0.01 * e, 0.012 * e, k=0.04 * e)
    m.cone(P, (0, sub[1] - 0.02 * e, -1.006 * e), (0, by + 0.06 * e, -1.016 * e), 0.007 * e, 0.008 * e, k=0.025 * e, op=SUBTRAIR)
    # lábio superior (vermelhão): arco do cupido, tubérculo
    alt_s = 0.032 * ls * e
    for sx in (-1, 1):
        pts = [(0.0, by + 0.018 * e, bz - 0.022 * e * ls), (sx * 0.04 * e, by + 0.024 * e, bz - 0.022 * e * ls),
               (sx * 0.11 * bl * e, by + 0.017 * e, bz + 0.012 * e), (sx * 0.18 * bl * e, by + 0.006 * e, bz + 0.052 * e),
               (canto[0] * sx, canto[1], canto[2])]
        m.tubo(P, pts, [alt_s, alt_s * 0.95, alt_s * 0.78, alt_s * 0.48, 0.008 * e], k=0.014 * e, k_interno=0.012 * e)
        # borda do vermelhão (rolinho branco) e picos do arco do cupido
        borda = [(sx * 0.005 * e, by + 0.046 * e * ls, bz - 0.032 * e), (sx * 0.036 * e, by + 0.058 * e * ls, bz - 0.03 * e),
                 (sx * 0.1 * bl * e, by + 0.044 * e * ls, bz - 0.006 * e), (sx * 0.18 * bl * e, by + 0.024 * e, bz + 0.045 * e)]
        m.tubo(P, borda, [0.006 * e, 0.007 * e, 0.006 * e, 0.004 * e], k=0.008 * e)
    m.elipsoide(P, (0, by + 0.012 * e, bz - 0.03 * e * ls), (0.038 * e, 0.02 * e, 0.024 * e), k=0.015 * e)   # tubérculo
    # lábio inferior: mais cheio, com o sulco central discreto
    alt_i = 0.04 * li * e
    for sx in (-1, 1):
        pts = [(0.0, by - 0.036 * e * li, bz + 0.004 * e - 0.012 * e * li), (sx * 0.07 * e, by - 0.034 * e * li, bz + 0.008 * e - 0.01 * e * li),
               (sx * 0.13 * bl * e, by - 0.025 * e * li, bz + 0.03 * e), (sx * 0.19 * bl * e, by - 0.012 * e, bz + 0.065 * e),
               (canto[0] * sx, canto[1] - 0.004 * e, canto[2] + 0.005 * e)]
        m.tubo(P, pts, [alt_i, alt_i * 0.97, alt_i * 0.72, alt_i * 0.42, 0.007 * e], k=0.014 * e, k_interno=0.012 * e)
        m.elipsoide(P, (sx * 0.055 * e, by - 0.04 * e * li, bz + 0.002 * e - 0.014 * e * li), (0.05 * e, 0.03 * e * li, 0.03 * e * li), k=0.012 * e)
    # comissuras recolhidas (modíolo)
    for sx in (-1, 1):
        m.esfera(P, (canto[0] * sx * 1.06, canto[1], canto[2] + 0.03 * e), 0.03 * e, k=0.04 * e)
        m.cone(P, (canto[0] * sx * 0.98, canto[1] + 0.002 * e, canto[2] - 0.012 * e), (canto[0] * sx * 1.12, canto[1] + 0.004 * e, canto[2] + 0.03 * e),
               0.006 * e, 0.004 * e, k=0.012 * e, op=SUBTRAIR)
    # fenda da boca (os lábios ficam separados: a mandíbula abre)
    m.elipsoide(P, (0, by, bz + 0.12 * e), (0.25 * bl * e, 0.0075 * e, 0.16 * e), k=0.004 * e, op=SUBTRAIR)
    # cavidade da boca
    m.elipsoide(P, (0, by - 0.01 * e, -0.74 * e), (0.2 * e, 0.075 * e, 0.2 * e), k=0.02 * e, op=SUBTRAIR)

    # ---------------- olhos: órbita, pálpebras e fenda
    for sx in (-1, 1):
        E = np.array([sx * ox, oy, oz])
        # depressão da órbita (entre arcada, nariz e maçã)
        fo = min(max((p["idade"] - 20) / 35.0, 0.0), 1.0)
        m.elipsoide(P, E + np.array([sx * 0.01 * e, 0.0, (-0.165 + 0.025 * fo) * e]), (0.19 * e, 0.12 * e, 0.11 * e), k=0.09 * e, op=SUBTRAIR)
        # pele das pálpebras envolvendo o globo (com a saliência da córnea)
        m.esfera(P, E, (R_PALP_FORA + 0.003) * e, k=0.04 * e)
        m.esfera(P, E + np.array([0, 0, -D_CORNEA * e]), (R_CORNEA + 0.022) * e, k=0.03 * e)
        # pálpebra inferior: leve volume e o sulco abaixo
        m.cone(P, E + np.array([-sx * 0.1 * e, -0.085 * e, -0.105 * e]), E + np.array([sx * 0.12 * e, -0.07 * e, -0.09 * e]),
               0.01 * e, 0.009 * e, k=0.03 * e)
    fendas = fenda_olhos(p, M)
    for sx, f in fendas.items():
        _cortar_fenda(m, P, f, M, k=0.006 * e)
        E = f["E"]
        # cavidade do globo + região onde a pálpebra superior (peça própria) aparece
        m.esfera(P, E, R_CAVIDADE * e, k=0.004 * e, op=SUBTRAIR)
        m.esfera(P, E + np.array([0, 0, -D_CORNEA * e]), (R_CORNEA + 0.004) * e, k=0.004 * e, op=SUBTRAIR)
        _regiao_palpebra(m, P, f, M, R_PALP_FORA * e + 0.006 * e, grupo_sub=True)

    # ---------------- orelhas
    for sx in (-1, 1):
        orelha(m, P, sx, p, M)

    # ---------------- pescoço
    pc = p["pescoco"]
    for sx in (-1, 1):
        # esternocleidomastóideos
        m.cone(P, V(sx * 0.5, -0.25, 0.18), V(sx * 0.1, -1.75, -0.42), 0.06 * e * pc, 0.05 * e, k=0.1 * e)
    if s > 0.5:
        # proeminência laríngea
        m.elipsoide(P, V(0, -1.12, -0.44), (0.065 * e, 0.09 * e, 0.06 * e), k=0.07 * e, rot=rot_euler(x=-20))
    else:
        m.elipsoide(P, V(0, -1.15, -0.43), (0.05 * e, 0.06 * e, 0.035 * e), k=0.07 * e)

    # ---------------- rugas e marcas de expressão (idade)
    rugas(m, P, p, M, fendas)
    # irregularidade fina da pele (não deixa a superfície "de plástico")
    return fendas


def rugas(m, P, p, M, fendas):
    """Marcas de expressão e idade, assentadas na superfície já esculpida."""
    e = p["esc"]
    a = float(np.clip((p["idade"] - 25) / 30.0, 0.0, 1.2))
    ox, oy, oz = M.olho
    sul = H.sulco
    for sx in (-1, 1) if a > 0.25 else ():
        # sulco nasogeniano: vale largo e raso + a bochecha que cai sobre ele
        lin = [(sx * 0.13 * e, -0.17 * e, -1.0 * e), (sx * 0.185 * e, -0.29 * e, -1.0 * e), (sx * 0.235 * e, -0.4 * e, -1.0 * e),
               (sx * 0.26 * e, -0.5 * e, -1.0 * e)]
        jv = 0.3 + 0.7 * min(a / 0.6, 1.0)
        sul(m, P, lin, [0.014 * e, 0.024 * e, 0.024 * e, 0.014 * e], [0.0004 * e, (0.0018 + 0.0028 * a) * e * jv, (0.0014 + 0.0022 * a) * e * jv, 0.0003 * e],
            k=0.016 * e, n_amostras=10)
        lat = [(sx * 0.17 * e, -0.17 * e, -1.0 * e), (sx * 0.225 * e, -0.29 * e, -1.0 * e), (sx * 0.275 * e, -0.41 * e, -1.0 * e)]
        H.crista(m, P, lat, [0.025 * e, 0.035 * e, 0.025 * e], [0.0, (0.002 + 0.003 * a) * e * jv, 0.0], k=0.04 * e, n_amostras=8)
    if a <= 0.15:
        return
    for sx in (-1, 1):
        E = np.array([sx * ox, oy, oz])
        # pés de galinha (três linhas finas que se abrem do canto externo)
        for j, ang in enumerate((-30, -8, 16)):
            t = math.radians(ang)
            ini = E + np.array([sx * 0.175 * e, 0.0, -0.2 * e])
            fim = ini + np.array([sx * math.cos(t) * 0.09 * e, math.sin(t) * 0.09 * e, 0.0])
            sul(m, P, [ini, (ini + fim) * 0.5, fim], [0.003 * e, 0.0035 * e, 0.002 * e], [0.0002 * e, 0.0014 * e * a, 0.0002 * e], k=0.006 * e,
                n_amostras=6)
        # sulco lacrimal (olheira) e a bolsinha logo acima
        sul(m, P, [E + np.array([-sx * 0.1 * e, -0.115 * e, -0.3 * e]), E + np.array([0, -0.14 * e, -0.3 * e]),
                   E + np.array([sx * 0.12 * e, -0.125 * e, -0.3 * e])], [0.008 * e, 0.012 * e, 0.008 * e], [0.0004 * e, 0.0025 * e * a, 0.0004 * e],
            k=0.012 * e, n_amostras=8)
        # linha de marionete
        sul(m, P, [(sx * 0.255 * e, -0.47 * e, -1.0 * e), (sx * 0.245 * e, -0.57 * e, -1.0 * e), (sx * 0.225 * e, -0.66 * e, -1.0 * e)],
            [0.006 * e, 0.009 * e, 0.006 * e], [0.0004 * e, 0.0022 * e * a, 0.0002 * e], k=0.012 * e, n_amostras=8)
    # linhas da testa (três, levemente onduladas)
    for j, y in enumerate((0.6, 0.69, 0.78)):
        pts = []
        for i in range(7):
            x = -0.34 + i * 0.113
            pts.append((x * e, (y + 0.01 * math.sin(i * 1.7 + j)) * e, -1.0 * e))
        sul(m, P, pts, [0.003 * e] + [0.0045 * e] * 5 + [0.003 * e], [0.0002 * e] + [0.0016 * e * a] * 5 + [0.0002 * e], k=0.008 * e,
            n_amostras=14)
    # glabela: duas linhas verticais (quem franze a testa)
    for sx in (-1, 1):
        sul(m, P, [(sx * 0.04 * e, oy + 0.13 * e, -1.0 * e), (sx * 0.048 * e, oy + 0.19 * e, -1.0 * e), (sx * 0.055 * e, oy + 0.24 * e, -1.0 * e)],
            [0.003 * e, 0.004 * e, 0.003 * e], [0.0002 * e, 0.0018 * e * a, 0.0002 * e], k=0.006 * e, n_amostras=6)


def fenda_olhos(p, M):
    """Geometria da fenda palpebral de cada olho (no plano XY, vista de frente)."""
    e = p["esc"]
    ox, oy, oz = M.olho
    fa = p["fenda_alt"]
    fl = p["fenda_larg"]
    out = {}
    for sx in (-1, 1):
        E = np.array([sx * ox, oy, oz])
        med = (sx * (ox - 0.15 * fl * e), oy - 0.012 * e - p["inclina"] * 0.5 * e)
        lat = (sx * (ox + 0.152 * fl * e), oy + p["inclina"] * 0.5 * e)
        topo = (sx * (ox - 0.015 * e), oy + (0.058 - p["palp_cobre"]) * e * fa + 0.004 * e)
        baixo = (sx * (ox + 0.028 * e), oy - p.get("palp_inf", 0.063) * e * fa)
        cs, rs = circulo3(med, lat, topo)
        ci, ri = circulo3(med, lat, baixo)
        out[sx] = {"E": E, "med": med, "lat": lat, "topo": topo, "baixo": baixo, "cs": cs, "rs": rs, "ci": ci, "ri": ri,
                   "dobra": oy + p["dobra"] * e}
    return out


def _cortar_fenda(m, P, f, M, k):
    e = M.e
    E = f["E"]
    r90 = rot_euler(x=90)
    zc = E[2] - 0.16 * e
    m.cilindro(P, (f["cs"][0], f["cs"][1], zc), 0.2 * e, f["rs"], op=TEMP_INICIO, rot=r90)
    m.cilindro(P, (f["ci"][0], f["ci"][1], zc), 0.2 * e, f["ri"], op=TEMP_INTERSECTAR, rot=r90)
    # carúncula / canto interno arredondado
    m.esfera(P, (f["med"][0], f["med"][1] + 0.002 * e, E[2] - 0.12 * e), 0.011 * e, op=TEMP_UNIR, k=0.008 * e)
    m.esfera(P, E, 0.25 * e, op=TEMP_INTERSECTAR)
    subtrair_grupo(m, P, k)


def _regiao_palpebra(m, P, f, M, raio, grupo_sub=False, campo=None):
    """Região da pálpebra superior visível (da margem até a dobra)."""
    e = M.e
    E = f["E"]
    r90 = rot_euler(x=90)
    zc = E[2] - 0.16 * e
    campo = campo or P
    # acima da margem superior: fora do círculo inferior ... usamos o complemento
    # do círculo superior deslocado: região = disco grande da dobra - disco da fenda
    dob = f["dobra"]
    # disco da dobra: passa pelos cantos (levemente acima) e pela altura da dobra
    cd, rd = circulo3((f["med"][0], f["med"][1] + 0.012 * e), (f["lat"][0], f["lat"][1] + 0.01 * e), (E[0] - 0.01 * e, dob))
    m.cilindro(campo, (cd[0], cd[1], zc), 0.2 * e, rd, op=TEMP_INICIO, rot=r90)
    m.cilindro(campo, (f["cs"][0], f["cs"][1], zc), 0.2 * e, f["rs"], op=TEMP_SUBTRAIR, rot=r90)
    m.plano(campo, (0, -1, 0), (0, f["med"][1] - 0.01 * e, 0), op=TEMP_INTERSECTAR)
    m.esfera(campo, E, raio, op=TEMP_INTERSECTAR)
    if grupo_sub:
        subtrair_grupo(m, campo, 0.003 * e)
    return cd, rd


def palpebras(p, M, fendas, cilios_pts):
    """Pálpebras superiores (peça que gira em volta do eixo X dos olhos)."""
    e = p["esc"]
    m = Modelo(["palp"])
    P = "palp"
    r90 = rot_euler(x=90)
    for sx, f in fendas.items():
        E = f["E"]
        zc = E[2] - 0.16 * e
        # casca entre o globo e a pele, da margem até bem acima da dobra
        m.esfera(P, E, R_PALP_FORA * e, op=TEMP_INICIO)
        m.esfera(P, E + np.array([0, 0, -D_CORNEA * e]), (R_CORNEA + 0.019) * e, op=TEMP_UNIR, k=0.02 * e)
        m.esfera(P, E, R_PALP_DENTRO * e, op=TEMP_SUBTRAIR)
        m.esfera(P, E + np.array([0, 0, -D_CORNEA * e]), (R_CORNEA + 0.006) * e, op=TEMP_SUBTRAIR, k=0.01 * e)
        # abaixo: a margem (fora do disco superior = acima da curva da fenda)
        m.cilindro(P, (f["cs"][0], f["cs"][1], zc), 0.2 * e, f["rs"], op=TEMP_SUBTRAIR, rot=r90, k=0.004 * e)
        # metade da frente, entre os cantos
        m.plano(P, (0, 0, 1), (0, 0, E[2] + 0.02 * e), op=TEMP_INTERSECTAR)
        m.caixa(P, (E[0] + sx * 0.005 * e, E[1] + 0.12 * e, E[2] - 0.08 * e), (0.165 * e, 0.17 * e, 0.12 * e), arred=0.04 * e, op=TEMP_INTERSECTAR)
        m.gravar(P)
        # margem arredondada e espessa (onde nascem os cílios)
        pts = []
        for i in range(9):
            t = i / 8
            x = f["med"][0] + (f["lat"][0] - f["med"][0]) * t
            # altura na curva superior da fenda
            cx, cy = f["cs"]
            yy = cy + math.sqrt(max(f["rs"] ** 2 - (x - cx) ** 2, 0))
            d = np.array([x - E[0], yy - E[1], 0])
            zz = -math.sqrt(max((R_PALP_FORA * e - 0.004 * e) ** 2 - d[0] ** 2 - d[1] ** 2, 0))
            pts.append(np.array([x, yy + 0.002 * e, E[2] + zz]))
        cilios_pts[sx] = pts
        m.tubo(P, pts[1:-1], [0.006 * e] + [0.0085 * e] * 5 + [0.006 * e], k=0.01 * e)
    return m


def orelha(m, P, sx, p, M):
    e = p["esc"]
    c = np.array([sx * 0.705 * e, 0.03 * e, 0.07 * e])
    e = e * p.get("orelha_esc", 1.13)
    # referencial: x local = para trás, y = para cima, z = para fora
    tras = nz((0.3 * sx, 0, 1.0))
    cima = np.array([0, 1.0, 0.27])
    cima = nz(cima - tras * cima.dot(tras))
    fora = -sx * np.cross(tras, cima)
    R = np.stack([tras, cima, fora], axis=1)
    m.entrar(c, R)
    pt = p["orelha_ponta"]
    # concha da orelha (disco) presa à cabeça pela frente
    m.elipsoide(P, (0.01 * e, 0.01 * e, 0.0), (0.135 * e, 0.27 * e, 0.042 * e), k=0.03 * e)
    m.elipsoide(P, (-0.06 * e, -0.02 * e, -0.06 * e), (0.07 * e, 0.17 * e, 0.07 * e), k=0.05 * e)
    # hélice (borda enrolada)
    helice = [(-0.02, 0.02, 0.03), (-0.075, 0.12, 0.035), (-0.06, 0.23, 0.035), (0.01, 0.285 + 0.06 * pt, 0.035),
              (0.09 + 0.04 * pt, 0.25 + 0.08 * pt, 0.03), (0.14, 0.13, 0.025), (0.145, 0.0, 0.02), (0.12, -0.11, 0.02),
              (0.07, -0.18, 0.015)]
    helice = [np.array(h) * e for h in helice]
    m.tubo(P, helice, [0.014 * e, 0.02 * e, 0.024 * e, 0.025 * e, 0.024 * e, 0.023 * e, 0.021 * e, 0.018 * e, 0.012 * e], k=0.015 * e, k_interno=0.012 * e)
    # anti-hélice em Y
    ah = [np.array(h) * e for h in [(0.03, -0.13, 0.035), (0.07, -0.02, 0.045), (0.07, 0.08, 0.045), (0.02, 0.16, 0.04)]]
    m.tubo(P, ah, [0.012 * e, 0.018 * e, 0.016 * e, 0.01 * e], k=0.015 * e)
    m.tubo(P, [np.array(h) * e for h in [(0.07, 0.08, 0.045), (0.1, 0.17, 0.04)]], [0.013 * e, 0.008 * e], k=0.012 * e)
    # escafa (canaleta entre hélice e anti-hélice)
    m.tubo(P, [np.array(h) * e for h in [(0.01, 0.235, 0.05), (0.09, 0.2, 0.048), (0.115, 0.09, 0.045), (0.11, -0.04, 0.04)]],
           [0.012 * e, 0.014 * e, 0.013 * e, 0.009 * e], k=0.012 * e, op=SUBTRAIR)
    # fossa triangular
    m.elipsoide(P, (0.035 * e, 0.17 * e, 0.05 * e), (0.03 * e, 0.025 * e, 0.02 * e), k=0.012 * e, op=SUBTRAIR)
    # concha (bacia) e meato
    m.elipsoide(P, (0.0, -0.035 * e, 0.065 * e), (0.06 * e, 0.085 * e, 0.045 * e), k=0.018 * e, op=SUBTRAIR)
    m.esfera(P, (-0.045 * e, -0.045 * e, 0.0), 0.022 * e, k=0.01 * e, op=SUBTRAIR)
    # trago e antitrago
    m.elipsoide(P, (-0.085 * e, -0.045 * e, 0.025 * e), (0.022 * e, 0.032 * e, 0.024 * e), k=0.012 * e)
    m.elipsoide(P, (0.04 * e, -0.125 * e, 0.035 * e), (0.025 * e, 0.018 * e, 0.018 * e), k=0.012 * e)
    # lóbulo
    m.elipsoide(P, (0.045 * e, -0.215 * e, 0.0), (0.055 * e, 0.06 * e, 0.024 * e), k=0.03 * e)
    m.sair()


tabela_cabeca = R.tabela_cabeca


# =============================================================================
#  PESO DA MANDÍBULA (canal alfa da pele) e máscaras
# =============================================================================
def peso_mandibula(v, M):
    """0..1: quanto cada vértice acompanha a rotação da mandíbula."""
    e = M.e
    hz = M.dobradica[2]
    hy = M.dobradica[1]
    dy = v[:, 1] - hy
    dz = v[:, 2] - hz
    ang = np.degrees(np.arctan2(-dy, -dz))       # ângulo abaixo da horizontal, à frente da articulação
    ang_boca = math.degrees(math.atan2(-(M.boca_y - hy), -(M.boca_z - hz)))
    ax = np.abs(v[:, 0])
    # transição estreita entre os lábios, larga nas bochechas
    larg = 0.35 + 9.0 * np.clip((ax - 0.17 * e) / (0.22 * e), 0, 1)
    w = np.clip((ang - ang_boca + larg * 0.5) / larg, 0, 1)
    w = w * w * (3 - 2 * w)
    # o pescoço não acompanha: cai entre o queixo e o pescoço
    w *= 1.0 - np.clip((ang - 58.0) / 26.0, 0, 1)
    # atrás da articulação e nas orelhas: nada
    w *= np.clip((-dz) / (0.25 * e), 0, 1)
    w *= 1.0 - np.clip((ax - 0.55 * e) / (0.1 * e), 0, 1)
    return w


def mascaras_pele(p, M):
    """Modelo auxiliar: lábios (vermelhão) para a máscara de mucosa."""
    e = p["esc"]
    m = Modelo(["labio"])
    by, bz = M.boca_y, M.boca_z
    bl = p["boca_larg"] * (1 + 0.04 * p["sexo"])
    ls, li = p["labio_sup"], p["labio_inf"]
    sr = p.get("sorriso", 0.0)
    canto = np.array([0.235 * bl * e, by - 0.005 * e + 0.013 * sr * e, -0.895 * e + 0.008 * sr * e])
    for sx in (-1, 1):
        pts = [(0.0, by + 0.018 * e, bz - 0.022 * e * ls), (sx * 0.04 * e, by + 0.024 * e, bz - 0.022 * e * ls),
               (sx * 0.11 * bl * e, by + 0.017 * e, bz + 0.012 * e), (sx * 0.18 * bl * e, by + 0.006 * e, bz + 0.052 * e),
               (canto[0] * sx, canto[1], canto[2])]
        a = 0.032 * ls * e
        m.tubo("labio", pts, [a, a * 0.95, a * 0.78, a * 0.48, 0.008 * e], k=0.03 * e, k_interno=0.02 * e)
        pts = [(0.0, by - 0.036 * e * li, bz + 0.004 * e - 0.012 * e * li), (sx * 0.07 * e, by - 0.034 * e * li, bz + 0.008 * e - 0.01 * e * li),
               (sx * 0.13 * bl * e, by - 0.025 * e * li, bz + 0.03 * e), (sx * 0.19 * bl * e, by - 0.012 * e, bz + 0.065 * e),
               (canto[0] * sx, canto[1] - 0.004 * e, canto[2] + 0.005 * e)]
        a = 0.04 * li * e
        m.tubo("labio", pts, [a, a * 0.97, a * 0.72, a * 0.42, 0.007 * e], k=0.03 * e, k_interno=0.02 * e)
    m.elipsoide("labio", (0, by + 0.012 * e, bz - 0.03 * e * ls), (0.038 * e, 0.02 * e, 0.024 * e), k=0.015 * e)
    # interior da boca
    m.elipsoide("labio", (0, by - 0.01 * e, -0.74 * e), (0.205 * e, 0.08 * e, 0.205 * e), k=0.02 * e)
    return m


def extra_pele(p, M):
    mask = mascaras_pele(p, M)

    def f(malha, aval):
        v = np.asarray(malha.vertices)
        d = H.avaliar(mask, v)[:, 0]
        b = 1.0 - np.clip((d + 0.002 * M.e) / (0.006 * M.e), 0, 1)
        a = peso_mandibula(v, M)
        return b, a
    return f


# =============================================================================
#  OLHO (malha única para todos): globo com íris plana e córnea transparente
# =============================================================================
def torno(perfil, n=64, fechar=True):
    """Revolve o perfil [(r, z)] em volta do eixo Z. Devolve (verts, faces)."""
    import trimesh
    perfil = np.asarray(perfil, float)
    a = np.linspace(0, 2 * np.pi, n, endpoint=False)
    V = []
    for (r, z) in perfil:
        for t in a:
            V.append((r * math.cos(t), r * math.sin(t), z))
    V = np.array(V)
    F = []
    np_ = len(perfil)
    for i in range(np_ - 1):
        for j in range(n):
            a0 = i * n + j
            a1 = i * n + (j + 1) % n
            b0 = (i + 1) * n + j
            b1 = (i + 1) * n + (j + 1) % n
            F.append((a0, b0, a1))
            F.append((a1, b0, b1))
    m = trimesh.Trimesh(V, np.array(F), process=True)
    if m.volume < 0:
        m.invert()
    return m


def olho_malhas():
    import trimesh
    r = R_OLHO
    # limbo: onde a córnea encontra o globo
    zl = -0.1049
    rl = math.sqrt(r * r - zl * zl)
    pf = []
    # de trás (polo) até o limbo
    a_lim = math.atan2(rl, -zl)
    for t in np.linspace(math.pi, a_lim, 18):
        pf.append((r * math.sin(t), -r * math.cos(t)))
    # sulco do limbo e íris levemente côncava até a pupila
    pf.append((rl * 0.985, zl + 0.0015))
    for u in np.linspace(0.96, 0.0, 16):
        rr = rl * u
        zz = zl + 0.004 * (1 - u) * u * 4 - 0.0015 * (1 - u)
        pf.append((max(rr, 1e-4), zz))
    globo = torno(pf, 48)
    pc = []
    for u in np.linspace(1.0, 0.0, 16):
        rr = (rl + 0.002) * u
        zz = -D_CORNEA - math.sqrt(max(R_CORNEA ** 2 - rr * rr, 0))
        pc.append((max(rr, 1e-4), zz))
    cornea = torno(pc, 48)
    cornea.fix_normals()
    for mm in (globo, cornea):
        c = np.full((len(mm.vertices), 4), 255, np.uint8)
        c[:, 2] = 0
        mm.visual.vertex_colors = c
    globo.fix_normals()
    return {"olho__globo": globo, "olho__cornea": cornea}


# =============================================================================
#  CÍLIOS (cartões) e SOBRANCELHAS (fios esculpidos)
# =============================================================================
def cilios_malha(fendas, cilios_pts, e, comp=0.075, n=60):
    """Faixa de cílios presa na margem da pálpebra. Cores: R = u (ao longo),
    G = v (raiz -> ponta), B = 0, A = 255."""
    import trimesh
    V, F, C = [], [], []
    for sx, pts in cilios_pts.items():
        E = fendas[sx]["E"]
        curva = np.array(catmull(pts, n))
        base = len(V)
        nv = 6
        for i, q in enumerate(curva):
            u = i / (n - 1)
            fora = q - E
            fora = fora / np.linalg.norm(fora)
            # comprimento maior no meio e no terço externo
            pesou = u if sx > 0 else u   # (curva vai do canto interno ao externo)
            L = comp * e * (0.45 + 0.75 * math.sin(math.pi * min(pesou * 1.1, 1.0)) ** 0.8)
            cima = np.array([0, 1.0, 0])
            lado = np.array([sx * 0.25 * (pesou - 0.3), 0, 0])
            for j in range(nv):
                v = j / (nv - 1)
                # sai para fora e enrola para cima
                pp = q + (fora * 0.8 + lado) * L * v + cima * L * (0.15 * v + 0.7 * v * v)
                V.append(pp)
                C.append((u, v, 0.0, 1.0))
        for i in range(n - 1):
            for j in range(nv - 1):
                a0 = base + i * nv + j
                a1 = a0 + 1
                b0 = a0 + nv
                b1 = b0 + 1
                F.append((a0, b0, a1))
                F.append((a1, b0, b1))
                # face de trás (cartão de dois lados)
                F.append((a0, a1, b0))
                F.append((a1, b1, b0))
    m = trimesh.Trimesh(np.array(V), np.array(F), process=False)
    m.visual.vertex_colors = (np.clip(np.array(C), 0, 1) * 255).astype(np.uint8)
    return m


def sobrancelhas(pele_m, p, M, cicatriz=None):
    """Fios curtos deitados sobre a arcada, com direção que muda ao longo dela."""
    e = p["esc"]
    ox, oy, oz = M.olho
    rng = np.random.default_rng(p["semente"] + 3)
    m = Modelo(["sobr"])
    fios = []
    dens = p.get("sobr_dens", 1.0)
    esp = p.get("sobr_esp", 1.0)
    for sx in (-1, 1):
        # arco: cabeça (medial), pico, cauda
        cab = np.array([sx * (ox - 0.15 * e), oy + 0.155 * e, -1.0 * e])
        pico = np.array([sx * (ox + 0.05 * e), oy + 0.2 * e + p.get("sobr_arco", 0.0) * e, -1.0 * e])
        cau = np.array([sx * (ox + 0.19 * e), oy + 0.15 * e, -1.0 * e])
        arco = np.array(catmull([cab, pico, cau], 40))
        n = int(170 * dens)
        bases = []
        for i in range(n):
            t = rng.uniform(0, 1) ** 0.85
            c = arco[min(int(t * 39), 39)]
            alt = (0.04 - 0.025 * t) * e * esp
            bases.append((t, c + np.array([0, rng.uniform(-0.5, 0.5) * alt, 0])))
        pts_base = np.array([b for _, b in bases])
        s, nrm = H.projetar(pele_m, pts_base, "pele")
        for (t, _), b, nn in zip(bases, s, nrm):
            if cicatriz is not None and cicatriz[0] == sx:
                q = cicatriz[1]
                if abs(b[0] - q[0]) < 0.018 * e:
                    continue
            # direção: para cima na cabeça, para fora no meio, para baixo na cauda
            ang = math.radians(75 - 105 * t + rng.normal(0, 9))
            d = np.array([sx * math.cos(ang), math.sin(ang), 0.0])
            d = d - nn * d.dot(nn)
            d /= np.linalg.norm(d)
            L = (0.045 + 0.03 * math.sin(math.pi * t)) * e * rng.uniform(0.7, 1.15)
            r0 = (0.0042 + 0.0012 * (1 - t)) * e * esp
            p0 = b + nn * r0 * 0.4
            p1 = b + d * L * 0.5 + nn * r0 * 1.0
            p2 = b + d * L + nn * r0 * 0.3
            m.tubo("sobr", [p0, p1, p2], [r0, r0 * 0.8, r0 * 0.25], k=0.003 * e)
            fios.append((p0, p2))
    m.fios = fios
    return m


# =============================================================================
#  DENTES, GENGIVAS E LÍNGUA
# =============================================================================
def arcada(m, campo_d, campo_g, M, e, cima=True):
    by, bz = M.boca_y, M.boca_z
    sgn = 1 if cima else -1
    # bordas incisais: as de cima aparecem ~1 mm abaixo da linha dos lábios em
    # repouso; as de baixo ficam atrás delas (trespasse vertical e horizontal)
    y_borda = by + (-0.01 if cima else 0.004) * e
    z_frente = bz + (0.05 if cima else 0.082) * e
    # dentes: largura (mm/10) de incisivo central a 2º molar
    larg = [0.086, 0.066, 0.078, 0.07, 0.066, 0.1] if cima else [0.054, 0.059, 0.068, 0.07, 0.072, 0.11]
    alt = [0.1, 0.088, 0.1, 0.08, 0.075, 0.07] if cima else [0.09, 0.09, 0.1, 0.08, 0.078, 0.07]
    Rx = 0.2 * e
    Rz = 0.25 * e
    for sx in (-1, 1):
        s_acc = 0.0
        for i, (w, h) in enumerate(zip(larg, alt)):
            w *= e
            h *= e
            s_mid = s_acc + w * 0.5
            s_acc += w + 0.0004 * e
            th = s_mid / Rx
            if th > 1.45:
                break
            cx = sx * Rx * math.sin(th)
            cz = z_frente + Rz * (1 - math.cos(th))
            ang = math.degrees(th) * sx
            espessura = (0.025 + 0.02 * min(i, 3)) * e
            cy = y_borda + sgn * h * 0.5
            m.caixa(campo_d, (cx, cy, cz), (w * 0.47, h * 0.5, espessura), arred=min(w * 0.35, 0.02 * e), k=0.004 * e,
                    rot=rot_euler(y=-ang, x=(-8 if cima else 8)))
    # gengiva: tubo ao longo do arco, acima/abaixo das coroas
    pts = []
    for t in np.linspace(-1.35, 1.35, 15):
        pts.append((Rx * math.sin(t), y_borda + sgn * 0.1 * e, z_frente + Rz * (1 - math.cos(t)) + 0.012 * e))
    m.tubo(campo_g, pts, [0.032 * e] * len(pts), k=0.01 * e)


def boca_interna(p, M):
    e = p["esc"]
    m = Modelo(["dentes", "gengiva", "dentes_inf", "gengiva_inf", "lingua"])
    arcada(m, "dentes", "gengiva", M, e, cima=True)
    arcada(m, "dentes_inf", "gengiva_inf", M, e, cima=False)
    by = M.boca_y
    m.elipsoide("lingua", (0, by - 0.045 * e, -0.74 * e), (0.13 * e, 0.035 * e, 0.17 * e), k=0.02 * e)
    m.elipsoide("lingua", (0, by - 0.05 * e, -0.6 * e), (0.15 * e, 0.045 * e, 0.12 * e), k=0.05 * e)
    return m


# =============================================================================
#  PEÇAS DA CABEÇA
# =============================================================================
def cabeca(nome, p, cicatriz=None):
    M = marcos(p)
    e = p["esc"]
    m = Modelo(["pele"])
    fendas = R.cabeca_pele(m, p, M, fenda_olhos=fenda_olhos, cortar_fenda=_cortar_fenda, regiao_palpebra=_regiao_palpebra,
                           orelha=orelha)
    if cicatriz is not None:
        cicatriz_pele(m, p, M, cicatriz)
    bmin = (-0.86 * e, -1.95 * e, -1.26 * e)
    bmax = (0.86 * e, 1.42 * e, 1.02 * e)
    passo = 0.0052 * e * FATOR
    out = {}
    M.modelo_pele = m
    malhas = H.malhar(m, bmin, bmax, passo, {"pele": tri(150000)}, suavizar={"pele": 1},
                      extras={"pele": R.extra_pele(p, M, fendas)}, ao_escala=0.22, margem=max(0.06, passo * 11.0))
    out["%s_cabeca__pele" % nome] = malhas["pele"]
    # pálpebras superiores + cílios
    cil = {}
    mp = palpebras(p, M, fendas, cil)
    ox, oy, oz = M.olho
    pm = H.malhar(mp, (-ox - 0.2 * e, oy - 0.1 * e, oz - 0.2 * e), (ox + 0.2 * e, oy + 0.2 * e, oz + 0.05 * e), 0.0028 * e * FATOR,
                  {"palp": tri(16000)}, suavizar={"palp": 1}, ao_escala=0.12, extras={"palp": R.extra_palp(fendas, e)})
    out["%s_palpebras__pele" % nome] = pm["palp"]
    import trimesh as _tm
    cs = cilios_malha(fendas, cil, e, comp=p.get("cilios", 0.075))
    ci = R.cilios_baixo(fendas, e, comp=p.get("cilios", 0.075) * 0.5)
    cm = _tm.util.concatenate([cs, ci])
    cm.visual.vertex_colors = np.concatenate([np.asarray(cs.visual.vertex_colors), np.asarray(ci.visual.vertex_colors)])
    out["%s_palpebras__cilios" % nome] = cm
    # sobrancelhas: fios (cartões) deitados sobre a pele
    out["%s_cabeca__sobrancelha" % nome] = R.sobrancelha_fios(m, p, M, cicatriz)
    # boca por dentro
    bi = boca_interna(p, M)
    by = M.boca_y
    bm = H.malhar(bi, (-0.3 * e, by - 0.2 * e, -1.0 * e), (0.3 * e, by + 0.2 * e, -0.4 * e), 0.004 * e * FATOR,
                  {"dentes": tri(8000), "gengiva": tri(3000), "dentes_inf": tri(8000), "gengiva_inf": tri(3000), "lingua": tri(3000)},
                  ao_escala=0.15)
    for c, mm in bm.items():
        if c in ("dentes", "gengiva"):
            out["%s_cabeca__%s" % (nome, c)] = mm
        else:
            out["%s_mandibula__%s" % (nome, c.replace("_inf", ""))] = mm
    return out, M, fendas


def cicatriz_pele(m, p, M, cic):
    """Cicatriz fina atravessando a sobrancelha (crista clara + vale)."""
    e = p["esc"]
    sx, q = cic
    a = q + np.array([sx * 0.012 * e, 0.08 * e, 0])
    b = q + np.array([-sx * 0.012 * e, -0.07 * e, 0])
    pts = [a + (b - a) * t for t in np.linspace(0, 1, 5)]
    H.crista(m, "pele", pts, [0.004 * e] * 5, [0.0003 * e, 0.0012 * e, 0.0014 * e, 0.0012 * e, 0.0003 * e], k=0.004 * e, n_amostras=10)


def extra_fios(fios):
    """B = ângulo do fio no plano tangente (0..1 -> 0..pi), A = variação por fio."""
    seg_a = np.array([f[0] for f in fios])
    seg_b = np.array([f[1] for f in fios])
    meio = (seg_a + seg_b) * 0.5
    dirs = seg_b - seg_a
    dirs /= np.maximum(np.linalg.norm(dirs, axis=1, keepdims=True), 1e-9)
    rnd = np.random.default_rng(5).uniform(0, 1, len(fios))

    def f(malha, aval):
        from scipy.spatial import cKDTree
        v = np.asarray(malha.vertices)
        n = np.asarray(malha.vertex_normals)
        _, idx = cKDTree(meio).query(v)
        d = dirs[idx]
        ang = angulo_tangente(n, d)
        return ang / math.pi, rnd[idx]
    return f


def angulo_tangente(n, d):
    """Ângulo (0..pi) da direção d no referencial tangente (b1, b2) da normal n.
    O shader refaz o mesmo referencial: b1 = normalize(cross(Y, n)) (ou X nos polos)."""
    up = np.tile(np.array([0, 1.0, 0]), (len(n), 1))
    b1 = np.cross(up, n)
    fraco = np.linalg.norm(b1, axis=1) < 0.15
    b1[fraco] = np.cross(np.array([1.0, 0, 0]), n[fraco])
    b1 /= np.maximum(np.linalg.norm(b1, axis=1, keepdims=True), 1e-9)
    b2 = np.cross(n, b1)
    x = (d * b1).sum(1)
    y = (d * b2).sum(1)
    ang = np.arctan2(y, x)
    return np.mod(ang, math.pi)


if __name__ == "__main__" and "--teste" in sys.argv:
    t0 = time.time()
    nome = "vega"
    for a in sys.argv:
        if a.startswith("--quem="):
            nome = a[7:]
    p = PERFIS[nome]
    cic = None
    if nome == "vega":
        M0 = marcos(p)
        cic = (-1, np.array([-(M0.olho[0] + 0.04 * p["esc"]), M0.olho[1] + 0.19 * p["esc"], -0.95 * p["esc"]]))
    malhas, M, fendas = cabeca(nome, p, cic)
    om = olho_malhas()
    for sx in (-1, 1):
        for k, mm in om.items():
            m2 = mm.copy()
            m2.apply_translation(M.olho * np.array([sx, 1, 1]))
            malhas["olho%d_%s" % (sx, k)] = m2
    H.salvar_cache(CACHE, "teste_" + nome, malhas)
    print("ok %.0fs" % (time.time() - t0))


if __name__ == "__main__" and "--pilotos" in sys.argv:
    import personagens_piloto as PP
    qs = [a[7:] for a in sys.argv if a.startswith("--quem=")] or ["piloto_homem", "piloto_mulher"]
    for q in qs:
        PP.construir(q, sys.modules[__name__], os.path.join(AQUI, "..", "..", "modelos3d"), rapido=RAPIDO)


if __name__ == "__main__" and "--bustos" in sys.argv:
    import personagens_bustos as PB
    qs = [a[7:] for a in sys.argv if a.startswith("--quem=")] or ["vega", "lira", "imperador_1", "imperador_2", "imperador_3"]
    for q in qs:
        PB.construir(q, sys.modules[__name__], os.path.join(AQUI, "..", "..", "modelos3d"), rapido=RAPIDO)

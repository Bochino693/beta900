"""
GALÁXIA X — pilotos da TEG (Esquadrão Corvo): corpo inteiro, busto e capacete.

Coordenadas: as da cabeça (decímetros, origem entre os canais auditivos,
frente = -Z). O corpo é montado em "altura a partir do chão" e deslocado
para essas coordenadas (entrar((0, -Y0, 0))), assim o busto é só a parte
de cima do MESMO corpo, malhada com grade fina.

Traje de voo TEG (idêntico para os dois):
    traje   macacão grafite             colete  colete de sobrevivência
    placa   placas cinza-chumbo claro   faixa   faixa lateral (cor do papel: azul/laranja)
    luva    luvas pretas                bota    botas de voo
    metal   fivelas e presilhas         emblema emblema TEG e corvo prateados
Superfície dura com cortes e uniões SECAS e chanfros planos (dual contouring).
"""
import math

import numpy as np

import humano_sdf as H
from sdf import (Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, TEMP_INICIO, TEMP_INTERSECTAR, TEMP_SUBTRAIR,
                 TEMP_UNIR)

CAMPOS_TRAJE = ["traje", "colete", "placa", "faixa", "luva", "bota", "metal", "emblema"]
CAMPOS_CAPACETE = ["casco", "viseira", "faixa", "borracha", "metal"]

ALTURA = {"piloto_homem": 18.2, "piloto_mulher": 17.0, "vega": 16.8, "lira": 16.6, "imperador_1": 19.6, "imperador_2": 19.4,
          "imperador_3": 18.6}
SEXO = {"piloto_homem": 1.0, "piloto_mulher": 0.0, "vega": 0.0, "lira": 0.0, "imperador_1": 1.0, "imperador_2": 1.0, "imperador_3": 0.0}


def nzv(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-12)


def Y0(quem, e):
    """Altura (dm) da origem da cabeça acima do chão."""
    return ALTURA[quem] - 1.29 * e


class Esq:
    """Articulações (coordenadas do chão, dm) na pose heroica neutra."""


def esqueleto(quem):
    Hh = ALTURA[quem]
    s = SEXO[quem]

    def mx(a_m, a_f):
        return a_m * s + a_f * (1 - s)

    J = Esq()
    J.H = Hh
    J.s = s
    k = Hh / 18.2
    J.k = k
    J.ombro = {}
    J.acromio = {}
    J.cotovelo = {}
    J.punho = {}
    J.quadril = {}
    J.joelho = {}
    J.tornozelo = {}
    for sx in (-1, 1):
        J.acromio[sx] = np.array([sx * mx(0.11, 0.103) * Hh, 0.812 * Hh, 0.15 * k])
        J.ombro[sx] = np.array([sx * mx(0.098, 0.091) * Hh, 0.803 * Hh, 0.15 * k])
        # braços levemente afastados, cotovelos quase retos
        J.cotovelo[sx] = np.array([sx * mx(0.119, 0.111) * Hh, 0.623 * Hh, 0.32 * k])
        J.punho[sx] = np.array([sx * mx(0.127, 0.119) * Hh, 0.487 * Hh, 0.02 * k])
        J.quadril[sx] = np.array([sx * mx(0.047, 0.051) * Hh, 0.51 * Hh, 0.05 * k])
        J.joelho[sx] = np.array([sx * mx(0.054, 0.052) * Hh, 0.284 * Hh, -0.12 * k])
        J.tornozelo[sx] = np.array([sx * mx(0.059, 0.055) * Hh, 0.046 * Hh, 0.3 * k])
    J.mx = mx
    return J


# -----------------------------------------------------------------------------
#  Formas do corpo (reutilizadas inchadas para colete e faixas)
# -----------------------------------------------------------------------------
def _tronco(m, campo, J, inf=0.0, op=None, partes=("torax", "abd", "pelve", "dorsal", "escap", "peito")):
    """Volumes do tronco; 'inf' infla todos (roupa por cima). Devolve nada."""
    k, mx = J.k, J.mx
    prims = []
    if "torax" in partes:
        prims.append(("el", (0, 0.733 * J.H, 0.05 * k), (mx(1.42, 1.25) * k + inf, mx(1.85, 1.7) * k + inf, mx(1.05, 0.95) * k + inf), 0.0))
    if "peito" in partes:
        for sx in (-1, 1):
            if J.s > 0.5:
                prims.append(("el", (sx * 0.62 * k, 0.739 * J.H, -0.5 * k), (0.72 * k + inf, 0.52 * k + inf, 0.5 * k + inf), 0.3 * k))
            else:
                prims.append(("el", (sx * 0.5 * k, 0.716 * J.H, -0.6 * k), (0.5 * k + inf, 0.47 * k + inf, 0.46 * k + inf), 0.25 * k))
    if "escap" in partes:
        for sx in (-1, 1):
            prims.append(("el", (sx * 0.75 * k, 0.763 * J.H, 0.62 * k), (0.7 * k + inf, 0.85 * k + inf, 0.42 * k + inf), 0.3 * k))
    if "dorsal" in partes:
        for sx in (-1, 1):
            prims.append(("el", (sx * mx(1.12, 0.98) * k, 0.708 * J.H, 0.22 * k), (0.45 * k + inf, 1.3 * k + inf, 0.72 * k + inf), 0.4 * k))
    if "abd" in partes:
        prims.append(("el", (0, 0.615 * J.H, 0.0), (mx(1.28, 1.1) * k + inf, 1.5 * k + inf, mx(0.92, 0.86) * k + inf), 0.5 * k))
    if "pelve" in partes:
        prims.append(("el", (0, 0.525 * J.H, 0.08 * k), (mx(1.5, 1.6) * k + inf, 1.15 * k + inf, mx(1.0, 1.05) * k + inf), 0.5 * k))
        for sx in (-1, 1):
            prims.append(("el", (sx * 0.6 * k, 0.495 * J.H, 0.55 * k), (0.68 * k + inf, 0.75 * k + inf, 0.55 * k + inf), 0.3 * k))
    for i, (t, c, r, kk) in enumerate(prims):
        if op is None:
            m.elipsoide(campo, c, r, k=kk)
        else:
            o = op if i == 0 else TEMP_UNIR
            m.elipsoide(campo, c, r, k=kk, op=o)


def _perna(m, campo, J, sx, inf=0.0, op=None):
    k = J.k
    q, j, t = J.quadril[sx], J.joelho[sx], J.tornozelo[sx]
    mx = J.mx
    lst = [("cone", q + np.array([0, 0.3 * k, 0]), j, mx(0.95, 0.95) * k + inf, 0.56 * k + inf, 0.3 * k),
           ("esf", j, 0.5 * k + inf, 0.15 * k),
           ("cone", j, t, 0.5 * k + inf, 0.31 * k + inf, 0.15 * k),
           ("eli", q + (j - q) * 0.42 + np.array([0, 0, -0.25 * k]), (0.66 * k + inf, 1.7 * k + inf, 0.56 * k + inf), j - q, 0.3 * k),
           ("eli", j + (t - j) * 0.27 + np.array([0, 0, 0.28 * k]), (0.45 * k + inf, 1.25 * k + inf, 0.42 * k + inf), t - j, 0.25 * k)]
    for i, it in enumerate(lst):
        o = UNIR_OU(op, i)
        if it[0] == "cone":
            m.cone(campo, it[1], it[2], it[3], it[4], k=it[5], op=o)
        elif it[0] == "esf":
            m.esfera(campo, it[1], it[2], k=it[3], op=o)
        else:
            m.elipsoide(campo, it[1], it[2], k=it[4], rot=base_y(it[3]), op=o)


def UNIR_OU(op, i):
    from sdf import UNIR
    if op is None:
        return UNIR
    return op if i == 0 else TEMP_UNIR


def _braco(m, campo, J, sx, inf=0.0, op=None, so_antebraco=False):
    k = J.k
    o, c, p = J.ombro[sx], J.cotovelo[sx], J.punho[sx]
    mx = J.mx
    lst = []
    if not so_antebraco:
        lst += [("eli", J.ombro[sx] + np.array([sx * 0.15 * k, -0.2 * k, -0.02 * k]), (0.5 * k + inf, 0.62 * k + inf, 0.56 * k + inf), (sx * 0.15, 1, 0), 0.15 * k),
                ("cone", o, c, mx(0.54, 0.46) * k + inf, mx(0.4, 0.35) * k + inf, 0.2 * k),
                ("eli", o + (c - o) * 0.45 + np.array([0, 0, -0.08 * k]), (mx(0.47, 0.39) * k + inf, 0.8 * k + inf, mx(0.5, 0.41) * k + inf), c - o, 0.2 * k)]
    lst += [("cone", c, p, mx(0.45, 0.39) * k + inf, mx(0.29, 0.26) * k + inf, 0.12 * k),
            ("eli", c + (p - c) * 0.25, (mx(0.4, 0.35) * k + inf, 0.8 * k + inf, mx(0.38, 0.33) * k + inf), p - c, 0.15 * k)]
    for i, it in enumerate(lst):
        oo = UNIR_OU(op, i)
        if it[0] == "cone":
            m.cone(campo, it[1], it[2], it[3], it[4], k=it[5], op=oo)
        else:
            m.elipsoide(campo, it[1], it[2], k=it[4], rot=base_y(it[3]), op=oo)


def _mao(m, J, sx):
    """Mão enluvada relaxada ao lado da coxa (palma para dentro)."""
    k = J.k
    c, p = J.cotovelo[sx], J.punho[sx]
    d = nzv(p - c)
    fora = np.array([sx * 1.0, 0, 0])
    fora = nzv(fora - d * fora.dot(d))
    frente = np.cross(fora, d) * sx
    frente = nzv(frente)
    if frente[2] > 0:
        frente = -frente
    R = np.stack([fora, d, frente], axis=1) * 1.16  # local x = para fora, y = ao longo do braço, z = frente
    m.entrar(p, R)
    L = "luva"
    # punho da luva (cano)
    m.cilindro(L, (0, -0.05 * k, 0), 0.16 * k, 0.31 * k, arred=0.03 * k, k=0.0)
    # palma
    m.caixa(L, (0, 0.42 * k, 0), (0.15 * k, 0.4 * k, 0.37 * k), arred=0.1 * k, k=0.08 * k)
    # dedos (indicador..mínimo), curvados para dentro
    for i, (dz, comp) in enumerate([(-0.27, 1.0), (-0.09, 1.08), (0.09, 1.02), (0.26, 0.85)]):
        a = np.array([-0.02 * k, 0.78 * k, dz * k])
        pts = [a]
        ang = 0.0
        for seg, (Ls, cur) in enumerate([(0.42, 12), (0.27, 22), (0.2, 18)]):
            ang += math.radians(cur + 4 * i)
            pts.append(pts[-1] + np.array([-math.sin(ang) * 0.6, math.cos(ang), 0]) * Ls * comp * k)
        m.tubo(L, pts, [0.1 * k, 0.092 * k, 0.083 * k, 0.072 * k], k=0.02 * k, k_interno=0.012 * k)
        # nós dos dedos: vinco seco
        m.esfera(L, pts[1] + np.array([0.075 * k, 0, 0]), 0.018 * k, op=SUBTRAIR)
    # polegar (na frente, voltado para a coxa)
    t0 = np.array([-0.08 * k, 0.25 * k, -0.33 * k])
    m.tubo(L, [t0, t0 + np.array([-0.12, 0.3, -0.12]) * k, t0 + np.array([-0.2, 0.55, -0.08]) * k, t0 + np.array([-0.24, 0.75, -0.02]) * k],
           [0.13 * k, 0.1 * k, 0.085 * k, 0.07 * k], k=0.04 * k)
    # reforço nos nós (placa da luva)
    m.caixa(L, (0.15 * k, 0.62 * k, 0), (0.04 * k, 0.14 * k, 0.33 * k), arred=0.02 * k, k=0.0)
    m.sair()


def _bota(m, J, sx):
    k = J.k
    j, t = J.joelho[sx], J.tornozelo[sx]
    B = "bota"
    top = j + (t - j) * 0.42
    m.cone(B, top, t + np.array([0, -0.1 * k, 0]), 0.5 * k, 0.43 * k, k=0.0)
    # gola acolchoada da bota (borda seca)
    m.cone(B, top + np.array([0, 0.06 * k, 0]), top - np.array([0, 0.18 * k, 0]), 0.54 * k, 0.53 * k, k=0.0)
    x = t[0]
    # pé
    m.caixa(B, (x, 0.5 * k, -0.5 * k), (0.46 * k, 0.4 * k, 1.1 * k), arred=0.28 * k, k=0.15 * k)
    m.elipsoide(B, (x, 0.42 * k, -1.42 * k), (0.44 * k, 0.35 * k, 0.5 * k), k=0.12 * k)
    m.caixa(B, (x, 0.55 * k, 0.35 * k), (0.42 * k, 0.5 * k, 0.32 * k), arred=0.25 * k, k=0.15 * k)
    # sola (seca, mais larga) e salto
    m.caixa(B, (x, 0.1 * k, -0.6 * k), (0.52 * k, 0.1 * k, 1.32 * k), arred=0.06 * k, k=0.0)
    m.plano(B, (0, -1, 0), (0, 0.0, 0), op=INTERSECTAR)
    # sulcos da sola (cravos), secos
    for i in range(7):
        m.caixa(B, (x, 0.02 * k, (-1.72 + i * 0.3) * k), (0.6 * k, 0.03 * k, 0.05 * k), op=SUBTRAIR)
    # tiras com fivela
    for yy in (0.62, 0.38):
        c = j + (t - j) * (1 - yy * 0.55)
        m.cilindro(B, c, 0.08 * k, 0.5 * k, arred=0.01 * k, k=0.0)
        m.caixa("metal", c + np.array([sx * 0.47 * k, 0, -0.1 * k]), (0.05 * k, 0.1 * k, 0.12 * k), arred=0.01 * k)
        m.caixa("metal", c + np.array([sx * 0.52 * k, 0, -0.1 * k]), (0.03 * k, 0.05 * k, 0.07 * k), op=SUBTRAIR)


def _placa_casca(m, campo, eli, regiao, planos=(), sulcos=()):
    """Placa: elipsoide ∩ caixa de região ∩ planos de chanfro, tudo seco."""
    c, r, rot = eli
    m.elipsoide(campo, c, r, rot=rot, op=TEMP_INICIO)
    rc, rh, rrot = regiao
    m.caixa(campo, rc, rh, rot=rrot, op=TEMP_INTERSECTAR)
    for (n, q) in planos:
        m.plano(campo, n, q, op=TEMP_INTERSECTAR)
    for s in sulcos:
        m.caixa(campo, s[0], s[1], rot=s[2] if len(s) > 2 else None, op=TEMP_SUBTRAIR)
    m.gravar(campo, k=0.0)


def corvo(m, campo, k):
    """Corvo estilizado em relevo (no plano XY local, saindo para +Z)."""
    m.elipsoide(campo, (0, -0.02 * k, 0.0), (0.05 * k, 0.12 * k, 0.03 * k), rot=rot_euler(z=-20))
    m.esfera(campo, (0.045 * k, 0.1 * k, 0.0), 0.042 * k)
    m.cone(campo, (0.07 * k, 0.11 * k, 0), (0.14 * k, 0.09 * k, 0), 0.02 * k, 0.004 * k)
    for sx in (-1, 1):
        m.caixa(campo, (sx * 0.1 * k, 0.07 * k, -0.005 * k), (0.11 * k, 0.025 * k, 0.018 * k), rot=rot_euler(z=sx * 35))
        m.caixa(campo, (sx * 0.2 * k, 0.15 * k, -0.005 * k), (0.06 * k, 0.018 * k, 0.015 * k), rot=rot_euler(z=sx * 55))
    m.caixa(campo, (-0.03 * k, -0.17 * k, 0), (0.035 * k, 0.07 * k, 0.015 * k), rot=rot_euler(z=-15))


def traje(quem, e):
    """Modelo SDF do traje de voo completo (coordenadas da cabeça)."""
    J = esqueleto(quem)
    k = J.k
    s = J.s
    mx = J.mx
    m = Modelo(CAMPOS_TRAJE)
    m.entrar((0, -Y0(quem, e), 0))
    Hh = J.H
    T = "traje"
    # ---------------- corpo vestido
    _tronco(m, T, J)
    m.cone(T, (0, 0.865 * Hh, 0.1 * k), (0, 0.8 * Hh, 0.15 * k), mx(0.6, 0.53) * k, mx(0.7, 0.6) * k, k=0.2 * k)
    for sx in (-1, 1):
        m.cone(T, (sx * 0.3 * k, 0.846 * Hh, 0.32 * k), J.acromio[sx] + np.array([-sx * 0.15 * k, 0, 0]), mx(0.5, 0.42) * k, 0.34 * k, k=0.35 * k)
        _braco(m, T, J, sx)
        _perna(m, T, J, sx)
    # gola alta (casca seca com chanfro no topo e abertura na frente)
    gy = 0.841 * Hh
    rg = mx(0.8, 0.72) * k
    # (maciça: o pescoço entra nela com uma junção limpa, sem frestas)
    m.cilindro(T, (0, gy, 0.12 * k), 0.5 * k, rg, arred=0.02 * k, op=TEMP_INICIO)
    m.plano(T, nzv((0, 1, -0.3)), (0, gy + 0.42 * k, 0.12 * k), op=TEMP_INTERSECTAR)
    m.caixa(T, (0, gy + 0.32 * k, -rg), (0.06 * k, 0.3 * k, 0.2 * k), rot=rot_euler(z=0), op=TEMP_SUBTRAIR)
    m.gravar(T, k=0.0)
    m.elipsoide(T, (0, gy - 0.55 * k, 0.1 * k), (rg + 0.22 * k, 0.6 * k, rg + 0.04 * k), k=0.2 * k)
    for sx in (-1, 1):
        m.cilindro("metal", (sx * 0.15 * k, gy + 0.22 * k, 0.12 * k - rg * 0.97), 0.03 * k, 0.045 * k, rot=rot_euler(x=90))
    # bolsos da coxa (secos) com lapela
    for sx in (-1, 1):
        q, j = J.quadril[sx], J.joelho[sx]
        c = q + (j - q) * 0.42 + np.array([sx * 0.62 * k, 0, -0.38 * k])
        R = rot_euler(y=-sx * 38)
        m.caixa(T, c, (0.09 * k, 0.5 * k, 0.38 * k), arred=0.03 * k, rot=R)
        m.caixa(T, c + np.array([0, 0.42 * k, 0]), (0.12 * k, 0.1 * k, 0.41 * k), arred=0.015 * k, rot=R)
        m.cilindro("metal", c + np.array([0, 0.38 * k, 0]) + R @ np.array([0.13 * k, 0, 0]), 0.02 * k, 0.045 * k, rot=R @ rot_euler(z=90))
    # ---------------- colete de sobrevivência
    C = "colete"
    _tronco(m, C, J, inf=0.11 * k, op=TEMP_INICIO, partes=("torax", "peito", "escap", "dorsal", "abd"))
    m.caixa(C, (0, 0.718 * Hh, 0), (3.0 * k, 0.098 * Hh, 3.0 * k), op=TEMP_INTERSECTAR)
    for sx in (-1, 1):
        m.elipsoide(C, J.ombro[sx] + np.array([sx * 0.1 * k, -0.35 * k, 0]), (0.62 * k, 1.05 * k, 0.8 * k), op=TEMP_SUBTRAIR)
    m.cilindro(C, (0, 0.85 * Hh, 0.1 * k), 0.6 * k, 0.95 * k, op=TEMP_SUBTRAIR)
    m.elipsoide(C, (0, 0.79 * Hh, -1.0 * k), (0.5 * k, 0.85 * k, 0.7 * k), op=TEMP_SUBTRAIR)
    m.gravar(C, k=0.0)
    # bolsos do colete com lapela e presilha
    for sx in (-1, 1):
        for (yy, w) in ((0.632, 0.3), (0.615, 0.22)):
            pass
        c = np.array([sx * 0.72 * k, 0.628 * Hh, -mx(1.02, 0.98) * k])
        R = rot_euler(y=sx * 22)
        m.caixa(C, c, (0.3 * k, 0.36 * k, 0.15 * k), arred=0.03 * k, rot=R)
        m.caixa(C, c + np.array([0, 0.3 * k, 0]), (0.32 * k, 0.1 * k, 0.17 * k), arred=0.015 * k, rot=R)
        m.caixa("metal", c + np.array([0, 0.24 * k, 0]) + R @ np.array([0, 0, -0.17 * k]), (0.06 * k, 0.04 * k, 0.015 * k), arred=0.008 * k, rot=R)
        # alça de ombro do colete sobre o trapézio
    # fechamento: duas tiras com fivela no centro
    for yy in (0.672, 0.645):
        y = yy * Hh
        m.caixa(C, (0, y, -mx(1.12, 1.05) * k), (0.75 * k, 0.07 * k, 0.05 * k), arred=0.01 * k, rot=None)
        m.caixa("metal", (0, y, -mx(1.18, 1.11) * k), (0.13 * k, 0.1 * k, 0.03 * k), arred=0.012 * k)
        m.caixa("metal", (0, y, -mx(1.2, 1.13) * k), (0.08 * k, 0.05 * k, 0.03 * k), op=SUBTRAIR)
        m.caixa("metal", (0, y, -mx(1.2, 1.13) * k), (0.012 * k, 0.07 * k, 0.03 * k))
    # cinto
    _tronco(m, C, J, inf=0.08 * k, op=TEMP_INICIO, partes=("abd", "pelve"))
    m.caixa(C, (0, 0.571 * Hh, 0), (3 * k, 0.16 * k, 3 * k), op=TEMP_INTERSECTAR)
    m.gravar(C, k=0.0)
    zc = -mx(1.06, 0.98) * k
    m.caixa("metal", (0, 0.571 * Hh, zc), (0.2 * k, 0.15 * k, 0.04 * k), arred=0.02 * k)
    m.caixa("metal", (0, 0.571 * Hh, zc - 0.03 * k), (0.12 * k, 0.07 * k, 0.03 * k), op=SUBTRAIR)
    # ---------------- placas (cinza-chumbo claro), chanfradas e secas
    P = "placa"
    yp = 0.737 * Hh
    rr = (mx(1.42, 1.25) * k + 0.26 * k, mx(1.85, 1.7) * k + 0.1 * k, mx(1.05, 0.95) * k + mx(0.26, 0.4) * k)
    _placa_casca(m, P, ((0, 0.733 * Hh, 0.05 * k), rr, None),
                 ((0, yp, -1.0 * k), (mx(1.0, 0.9) * k, 0.92 * k, 0.8 * k), None),
                 planos=[(nzv((0, 1, -0.7)), (0, yp + 0.7 * k, -1.2 * k)), (nzv((0, -1, -0.8)), (0, yp - 0.75 * k, -1.2 * k)),
                         (nzv((1, 0, -0.5)), (0.8 * k, 0, -1.2 * k)), (nzv((-1, 0, -0.5)), (-0.8 * k, 0, -1.2 * k)),
                         (nzv((0, 1, 1.4)), (0, yp + 0.4 * k, -0.4 * k))],
                 sulcos=[((0, yp, -1.6 * k), (0.012 * k, 1.2 * k, 0.5 * k)),
                         ((0, yp - 0.38 * k, -1.6 * k), (1.2 * k, 0.012 * k, 0.5 * k))])
    # emblema TEG (delta + barra) sobre a placa do peito
    zf = 0.05 * k - rr[2] * math.sqrt(max(1 - ((0.733 * Hh - (yp + 0.32 * k)) / rr[1]) ** 2, 0)) - 0.01 * k
    ce = np.array([0, yp + 0.32 * k, zf])
    for a in (-30, 30):
        m.caixa("emblema", ce + np.array([math.sin(math.radians(a)) * 0.07 * k, 0, 0]), (0.018 * k, 0.12 * k, 0.03 * k), rot=rot_euler(z=a))
    m.caixa("emblema", ce + np.array([0, -0.1 * k, 0]), (0.2 * k, 0.016 * k, 0.03 * k))
    m.caixa("emblema", ce + np.array([0, -0.15 * k, 0]), (0.12 * k, 0.012 * k, 0.03 * k))
    # ombreiras: duas lâminas planas e chanfradas, em camadas sobre o deltoide (nada de bola)
    for sx in (-1, 1):
        o = J.ombro[sx]
        c = o + np.array([sx * 0.17 * k, -0.1 * k, -0.02 * k])
        for (pos, ang, meia) in (((sx * 0.24 * k, 0.44 * k, -0.02 * k), 14, (0.5 * k, 0.065 * k, 0.62 * k)),
                                 ((sx * 0.66 * k, -0.1 * k, -0.02 * k), 64, (0.34 * k, 0.06 * k, 0.58 * k))):
            m.entrar(o + np.array(pos), rot_euler(z=-sx * ang))
            m.caixa(P, (0, 0, 0), meia, arred=0.015 * k, op=TEMP_INICIO)
            ex, ez = meia[0], meia[2]
            for sz in (-1, 1):
                # quinas de fora chanfradas (vista de cima: hexágono) e bisel no alto das bordas
                m.plano(P, nzv((sx * 1.0, 0, sz * 1.0)), (sx * (ex - 0.16 * k), 0, sz * ez), op=TEMP_INTERSECTAR)
                m.plano(P, nzv((0, 1.0, sz * 1.2)), (0, meia[1], sz * (ez - 0.05 * k)), op=TEMP_INTERSECTAR)
            m.plano(P, nzv((sx * 1.2, 1.0, 0)), (sx * (ex - 0.05 * k), meia[1], 0), op=TEMP_INTERSECTAR)
            m.caixa(P, (sx * 0.1 * k, meia[1], 0), (0.012 * k, 0.012 * k, ez + 0.1 * k), op=TEMP_SUBTRAIR)
            m.gravar(P, k=0.0)
            m.sair()
        # remendo do Esquadrão Corvo (ombro ESQUERDO = -X)
        if sx == -1:
            pc = c + np.array([-0.66 * k, -0.42 * k, 0.0])
            R = np.stack([np.array([0, 0, -1.0]), np.array([0, 1.0, 0]), np.array([-1.0, 0, 0])], axis=1)
            m.entrar(pc, R)
            m.cilindro("luva", (0, 0, 0), 0.02 * k, 0.3 * k, rot=rot_euler(x=90))
            m.toro("emblema", (0, 0, 0.0), 0.29 * k, 0.018 * k, rot=rot_euler(x=90))
            m.entrar((0, 0, 0.02 * k))
            corvo(m, "emblema", k * 1.05)
            m.sair()
            m.sair()
    # braçadeiras (antebraço, lado de fora) e joelheiras
    for sx in (-1, 1):
        c, p = J.cotovelo[sx], J.punho[sx]
        a = c + (p - c) * 0.2
        b = c + (p - c) * 0.86
        m.cone(P, a, b, 0.47 * k, 0.33 * k, op=TEMP_INICIO)
        m.plano(P, (-sx, 0, 0), a + np.array([sx * 0.06 * k, 0, 0]), op=TEMP_INTERSECTAR)
        dd = nzv(b - a)
        m.plano(P, -dd, a + dd * 0.02 * k, op=TEMP_INTERSECTAR)
        m.plano(P, dd, b, op=TEMP_INTERSECTAR)
        m.caixa(P, (a + b) * 0.5 + np.array([sx * 0.45 * k, 0, 0]), (0.03 * k, 0.012 * k, 0.6 * k), rot=base_y(dd), op=TEMP_SUBTRAIR)
        m.gravar(P, k=0.0)
        j = J.joelho[sx]
        _placa_casca(m, P, (j + np.array([0, 0.02 * k, -0.12 * k]), (0.47 * k, 0.6 * k, 0.48 * k), None),
                     (j + np.array([0, 0, -0.5 * k]), (0.4 * k, 0.55 * k, 0.4 * k), None),
                     planos=[(nzv((0, 1, -1)), j + np.array([0, 0.35 * k, -0.4 * k])), (nzv((0, -1, -1)), j + np.array([0, -0.4 * k, -0.4 * k]))],
                     sulcos=[(j + np.array([0, -0.05 * k, -0.6 * k]), (0.5 * k, 0.012 * k, 0.2 * k))])
    # ---------------- faixas (slot próprio "faixa")
    F = "faixa"
    for sx in (-1, 1):
        # no colete, de cima a baixo nas laterais
        _tronco(m, F, J, inf=0.125 * k, op=TEMP_INICIO, partes=("torax", "dorsal", "abd"))
        m.caixa(F, (sx * 1.8 * k, 0.69 * Hh, 0.12 * k), (0.8 * k, 0.07 * Hh, 0.1 * k), op=TEMP_INTERSECTAR)
        m.gravar(F, k=0.0)
        # abaixo do colete até o quadril
        _tronco(m, F, J, inf=0.02 * k, op=TEMP_INICIO, partes=("abd", "pelve"))
        m.caixa(F, (sx * 1.8 * k, 0.55 * Hh, 0.12 * k), (0.8 * k, 0.03 * Hh, 0.1 * k), op=TEMP_INTERSECTAR)
        m.gravar(F, k=0.0)
        # pernas (lado de fora), do quadril até a bota
        _perna(m, F, J, sx, inf=0.02 * k, op=TEMP_INICIO)
        q, t = J.quadril[sx], J.tornozelo[sx]
        m.caixa(F, (q[0] + sx * 0.7 * k, 0.37 * Hh, 0.0), (0.7 * k, 0.15 * Hh, 0.09 * k), op=TEMP_INTERSECTAR)
        m.gravar(F, k=0.0)
    # ---------------- luvas e botas
    for sx in (-1, 1):
        _mao(m, J, sx)
        _bota(m, J, sx)
    m.sair()
    m.J = J
    return m


def costuras(m, quem, e):
    """Costuras secas no traje (ombros, cava, gancho)."""
    J = m.J
    k = J.k
    y0 = Y0(quem, e)
    for sx in (-1, 1):
        a = J.acromio[sx] - np.array([0, y0, 0])
        pts = [np.array([sx * 0.55 * k, 0.828 * J.H - y0, 0.2 * k]), (np.array([sx * 0.55 * k, 0.828 * J.H - y0, 0.2 * k]) + a) * 0.5 + np.array([0, 0.1 * k, 0]), a]
        H.sulco(m, "traje", pts, [0.012 * k] * 3, 0.008 * k, k=0.0, n_amostras=8)


# -----------------------------------------------------------------------------
#  Capacete
# -----------------------------------------------------------------------------
def capacete(e, viseira_erguida=True):
    """Capacete aberto: casco branco-gelo, viseira âmbar espelhada erguida,
    faixa central (slot "faixa"), forro e jugular de borracha, pivôs de metal."""
    m = Modelo(CAMPOS_CAPACETE)
    Cc = np.array([0, 0.3, 0.02]) * e
    R = np.array([0.9, 1.16, 1.1]) * e
    esp = 0.075 * e
    K = "casco"
    # casco: elipsoide oco, cortado embaixo (nuca/orelhas) e na frente (rosto)
    m.elipsoide(K, Cc, R, op=TEMP_INICIO)
    m.elipsoide(K, Cc, R - esp, op=TEMP_SUBTRAIR)
    m.plano(K, nzv((0, -1, 0.35)), (0, -0.45 * e, 0.6 * e), op=TEMP_INTERSECTAR)
    # abertura do rosto (borda chanfrada)
    m.elipsoide(K, (0, -0.32 * e, -1.0 * e), (0.66 * e, 0.98 * e, 1.0 * e), op=TEMP_SUBTRAIR)
    m.caixa(K, (0, -0.95 * e, -0.75 * e), (1.2 * e, 0.6 * e, 0.6 * e), op=TEMP_SUBTRAIR, rot=rot_euler(x=-25))
    # recorte das orelhas (protetores com nervura)
    m.gravar(K, k=0.0)
    for sx in (-1, 1):
        # protetor auricular: disco chanfrado
        c = np.array([sx * 0.86 * e, 0.08 * e, 0.05 * e])
        m.cilindro(K, c, 0.07 * e, 0.3 * e, arred=0.02 * e, rot=rot_euler(z=90))
        m.cilindro(K, c + np.array([sx * 0.08 * e, 0, 0]), 0.03 * e, 0.22 * e, rot=rot_euler(z=90), op=SUBTRAIR)
        m.cilindro("metal", c + np.array([sx * 0.06 * e, 0, 0]), 0.025 * e, 0.12 * e, arred=0.01 * e, rot=rot_euler(z=90))
        # pivô da viseira
        pv = np.array([sx * 0.9 * e, 0.62 * e, -0.2 * e])
        m.cilindro("metal", pv, 0.05 * e, 0.09 * e, arred=0.01 * e, rot=rot_euler(z=90))
        m.cilindro("metal", pv + np.array([sx * 0.05 * e, 0, 0]), 0.03 * e, 0.04 * e, rot=rot_euler(z=90), op=SUBTRAIR)
        # nervuras laterais (sulcos secos)
        m.toro(K, Cc, R[0] + 0.004 * e, 0.012 * e, rot=rot_euler(z=90) @ rot_euler(x=sx * 0), op=SUBTRAIR) if False else None
        # entradas de ar
        for i in range(3):
            m.caixa(K, (sx * 0.62 * e, (0.95 - i * 0.07) * e, 0.55 * e), (0.12 * e, 0.018 * e, 0.12 * e), rot=rot_euler(y=sx * 40, z=-sx * 35),
                    op=SUBTRAIR)
        # jugular
        m.tubo("borracha", [c + np.array([-sx * 0.03 * e, -0.2 * e, -0.05 * e]), np.array([sx * 0.55 * e, -0.75 * e, -0.45 * e]),
                            np.array([sx * 0.3 * e, -1.02 * e, -0.62 * e]), np.array([0, -1.08 * e, -0.66 * e])],
               [0.03 * e, 0.028 * e, 0.028 * e, 0.028 * e], k=0.0)
        # módulo de comunicação (lado direito)
        if sx == 1:
            m.caixa(K, c + np.array([0.05 * e, -0.06 * e, -0.38 * e]), (0.06 * e, 0.09 * e, 0.17 * e), arred=0.015 * e)
            m.cilindro("metal", c + np.array([0.08 * e, -0.06 * e, -0.5 * e]), 0.05 * e, 0.02 * e, rot=rot_euler(z=90))
    # sulco horizontal (junta do casco) e friso da nuca
    m.elipsoide(K, Cc, R + 0.004 * e, op=TEMP_INICIO)
    m.elipsoide(K, Cc, R - 0.01 * e, op=TEMP_SUBTRAIR)
    m.caixa(K, (0, 0.12 * e, 0.6 * e), (1.2 * e, 0.012 * e, 0.6 * e), rot=rot_euler(x=-12), op=TEMP_INTERSECTAR)
    m.gravar(K, k=0.0)
    from sdf import SUBTRAIR as SUB
    # (o grupo acima vira uma nervura; o corte abaixo é a junta)
    m.caixa(K, (0, 0.2 * e, 0.6 * e), (1.2 * e, 0.008 * e, 0.6 * e), rot=rot_euler(x=-12), op=SUB)
    # forro (borracha) aparece na borda do rosto
    m.elipsoide("borracha", Cc, R - esp + 0.002 * e, op=TEMP_INICIO)
    m.elipsoide("borracha", Cc, R - esp - 0.05 * e, op=TEMP_SUBTRAIR)
    m.plano("borracha", nzv((0, -1, 0.35)), (0, -0.4 * e, 0.6 * e), op=TEMP_INTERSECTAR)
    m.elipsoide("borracha", (0, -0.32 * e, -1.0 * e), (0.64 * e, 0.96 * e, 0.98 * e), op=TEMP_SUBTRAIR)
    m.gravar("borracha", k=0.0)
    # faixa central (do topo da testa até a nuca), em relevo
    m.elipsoide("faixa", Cc, R + 0.012 * e, op=TEMP_INICIO)
    m.caixa("faixa", (0, 0.6 * e, 0.2 * e), (0.075 * e, 1.0 * e, 1.3 * e), op=TEMP_INTERSECTAR)
    m.plano("faixa", nzv((0, -1, 0.35)), (0, -0.3 * e, 0.6 * e), op=TEMP_INTERSECTAR)
    m.elipsoide("faixa", (0, -0.32 * e, -1.0 * e), (0.66 * e, 1.05 * e, 1.0 * e), op=TEMP_SUBTRAIR)
    m.gravar("faixa", k=0.0)
    # viseira âmbar: casca em volta do casco, erguida sobre a testa
    Rv = R + 0.045 * e
    m.elipsoide("viseira", Cc, Rv, op=TEMP_INICIO)
    m.elipsoide("viseira", Cc, Rv - 0.022 * e, op=TEMP_SUBTRAIR)
    if viseira_erguida:
        m.caixa("viseira", (0, 1.0 * e, -0.55 * e), (0.83 * e, 0.36 * e, 0.6 * e), rot=rot_euler(x=-38), op=TEMP_INTERSECTAR)
    else:
        m.caixa("viseira", (0, 0.2 * e, -0.9 * e), (0.83 * e, 0.62 * e, 0.6 * e), op=TEMP_INTERSECTAR)
    m.plano("viseira", (0, 0, 1), (0, 0, 0.1 * e), op=TEMP_INTERSECTAR)
    m.gravar("viseira", k=0.0)
    # trilho da viseira (borda de casco por cima)
    m.elipsoide(K, Cc, Rv + 0.02 * e, op=TEMP_INICIO)
    m.elipsoide(K, Cc, R - 0.01 * e, op=TEMP_SUBTRAIR)
    m.caixa(K, (0, 1.24 * e, -0.2 * e), (0.86 * e, 0.06 * e, 0.6 * e), rot=rot_euler(x=-38), op=TEMP_INTERSECTAR)
    m.plano(K, (0, 0, 1), (0, 0, 0.12 * e), op=TEMP_INTERSECTAR)
    m.gravar(K, k=0.0)
    return m


# -----------------------------------------------------------------------------
#  Construção e exportação (busto + corpo)
# -----------------------------------------------------------------------------
def _copia(m, pivo, escala=0.1, off=(0, 0, 0)):
    """Malha local ao pivô (metros) + translação do nó."""
    import trimesh
    v = (np.asarray(m.vertices) - pivo) * escala
    mm = trimesh.Trimesh(vertices=v, faces=np.asarray(m.faces), vertex_normals=np.asarray(m.vertex_normals), process=False)
    if hasattr(m.visual, "vertex_colors") and m.visual.kind == "vertex":
        mm.visual.vertex_colors = np.asarray(m.visual.vertex_colors)
    T = np.eye(4)
    T[:3, 3] = (np.asarray(pivo, float) + np.asarray(off, float)) * escala
    return mm, T


def exportar(caminho, itens):
    """itens: lista de (nome_do_no, trimesh_local, transformação 4x4)."""
    import trimesh
    cena = trimesh.Scene()
    for nome, m, T in itens:
        cena.add_geometry(m, node_name=nome, geom_name=nome, transform=T)
    cena.export(caminho)


def reduzir(m, alvo):
    import pyfqmr
    import trimesh
    if len(m.faces) <= alvo:
        return m
    s = pyfqmr.Simplify()
    s.setMesh(np.asarray(m.vertices), np.asarray(m.faces))
    s.simplify_mesh(target_count=alvo, aggressiveness=5, preserve_border=True, verbose=False)
    v, f, _ = s.getMesh()
    r = trimesh.Trimesh(v, f, process=False)
    # cores e normais: do vértice original mais próximo
    from scipy.spatial import cKDTree
    _, idx = cKDTree(np.asarray(m.vertices)).query(v)
    r.vertex_normals = np.asarray(m.vertex_normals)[idx]
    if m.visual.kind == "vertex":
        r.visual.vertex_colors = np.asarray(m.visual.vertex_colors)[idx]
    return r


def construir(quem, P, saida_dir, rapido=False):
    """Gera personagens_<quem>.glb (busto + capacete) e personagens_<quem>_corpo.glb."""
    import os
    import time
    import personagens_cabelo as PC
    t0 = time.time()
    p = P.PERFIS[quem]
    e = p["esc"]
    F = 1.8 if rapido else 1.0
    # 1) cabeça em alta
    malhas, M, fendas = P.cabeca(quem, p, None)
    print("cabeça %.0fs" % (time.time() - t0))
    # 2) traje (SDF) — colisor do rabo de cavalo
    mt = traje(quem, e)
    # 3) cabelo
    est = PC.ESTILOS[quem]
    hm = PC.mechas(M.modelo_pele, p, est, P.tabela_cabeca, semente=p["semente"], colisor=(mt, CAMPOS_TRAJE.index("colete")))
    alvos_c = {"cabelo": 48000, "rabo": 36000, "elastico": 1500}
    hc = H.malhar(hm, (-1.1 * e, -3.4 * e, -1.15 * e), (1.1 * e, 1.6 * e, 2.0 * e), 0.0078 * e * F,
                  {c: alvos_c[c] for c in hm.campos}, ao_escala=0.1, extras={c: PC.extra_cabelo(hm.fios) for c in hm.campos if c != "elastico"})
    hc = {c: PC.aparar_pescoco(mm, e, est) for c, mm in hc.items()}
    print("cabelo %.0fs" % (time.time() - t0))
    # 4) busto do traje (grade fina)
    # o busto só mostra ombros e o começo do peito: traje leve (o orçamento vai para o rosto)
    alvos_b = {"traje": 12000, "colete": 7000, "placa": 5000, "faixa": 1800, "luva": 500, "bota": 500, "metal": 1600, "emblema": 2000}
    tb = H.malhar(mt, (-3.4, -4.7, -2.2), (3.4, -1.05, 2.0), 0.011 * F, alvos_b, ao_escala=0.5,
                  angulo_duro={c: 32 for c in CAMPOS_TRAJE if c != "traje"})
    print("busto %.0fs" % (time.time() - t0))
    # 5) capacete
    mc = capacete(e)
    cc = H.malhar(mc, (-1.2 * e, -1.3 * e, -1.4 * e), (1.2 * e, 1.6 * e, 1.4 * e), 0.007 * e * F,
                  {"casco": 12000, "viseira": 3500, "faixa": 1800, "borracha": 3000, "metal": 2200}, ao_escala=0.2,
                  angulo_duro={c: 32 for c in CAMPOS_CAPACETE})
    print("capacete %.0fs" % (time.time() - t0))
    # 6) corpo inteiro (grade média)
    y0 = Y0(quem, e)
    alvos_c2 = {"traje": 16000, "colete": 7000, "placa": 6000, "faixa": 2500, "luva": 3500, "bota": 4000, "metal": 1500, "emblema": 1200}
    tc = H.malhar(mt, (-3.4, -y0 - 0.05, -3.0), (3.4, -1.05, 2.2), 0.024 * F, alvos_c2, ao_escala=0.6,
                  angulo_duro={c: 32 for c in CAMPOS_TRAJE if c != "traje"})
    print("corpo %.0fs" % (time.time() - t0))
    # --- pivôs
    Ey, Ez = M.olho[1], M.olho[2]
    piv = {"cabeca": M.pivo_cabeca, "palpebras": np.array([0, Ey, Ez]), "mandibula": M.dobradica,
           "olhoE": M.olho * np.array([-1, 1, 1]), "olhoD": M.olho.copy()}
    om = P.olho_malhas()
    pecas = []  # (peça, material, malha em coords da cabeça (ou local do olho), pivô, local?)
    for nome, mm in malhas.items():
        g, mat = nome.split("__")
        peca = g.split("_", 1)[1] if g.startswith(quem) else g
        peca = g[len(quem) + 1:]
        if peca == "cabeca" and mat in ("sobrancelha",):
            peca = "sobrancelha"
            mat = "sobr"
        if peca == "cabeca" and mat in ("dentes", "gengiva"):
            peca = "dentes"
        pecas.append((peca, mat, mm))
    for c, mm in hc.items():
        pecas.append(({"cabelo": "cabelo", "rabo": "rabo", "elastico": "elastico"}[c], c, mm))
    for c, mm in tb.items():
        pecas.append(("torso", c, mm))
    for c, mm in cc.items():
        pecas.append(("capacete", c, mm))
    itens_b, itens_c = [], []
    alvo_corpo = {"pele": 16000, "palp": 1500, "cilios": 600, "sobr": 2500, "dentes": 1200, "gengiva": 500, "lingua": 400,
                  "cabelo": 9000, "rabo": 6000, "elastico": 300}
    off = np.array([0, y0, 0])
    # o busto dos pilotos só aparece no retrato (~220 px): cabeça mais leve
    alvo_busto = {"pele": 54000, "palp": 5000, "sobr": 9000, "dentes": 2200, "gengiva": 800, "dentes_inf": 2200, "gengiva_inf": 800,
                  "lingua": 800, "cabelo": 24000, "rabo": 13000}
    for peca, mat, mm in pecas:
        pv = piv.get(peca, piv["cabeca"] if peca != "torso" else np.zeros(3))
        nome_b = "busto_%s__%s" % (peca, mat)
        chave = "palp" if peca == "palpebras" and mat == "pele" else mat
        mb = reduzir(mm, alvo_busto[chave]) if chave in alvo_busto and peca not in ("torso", "capacete") else mm
        itens_b.append((nome_b,) + _copia(mb, pv))
        if peca in ("torso", "capacete"):
            continue
        mr = reduzir(mm, alvo_corpo.get(chave, 2000))
        itens_c.append(("corpo_%s__%s" % (peca, mat),) + _copia(mr, pv, off=off))
    for sx, lado in ((-1, "olhoE"), (1, "olhoD")):
        for k, mm in om.items():
            mat = k.split("__")[1]
            mm2 = mm.copy()
            mm2.apply_translation(piv[lado])
            itens_b.append(("busto_%s__%s" % (lado, mat),) + _copia(mm2, piv[lado]))
            mr = reduzir(mm2, 900)
            itens_c.append(("corpo_%s__%s" % (lado, mat),) + _copia(mr, piv[lado], off=off))
    for c, mm in tc.items():
        itens_c.append(("corpo_torso__%s" % c,) + _copia(mm, np.zeros(3), off=off))
    os.makedirs(saida_dir, exist_ok=True)
    exportar(os.path.join(saida_dir, "personagens_%s.glb" % quem), itens_b)
    exportar(os.path.join(saida_dir, "personagens_%s_corpo.glb" % quem), itens_c)
    nb = sum(len(i[1].faces) for i in itens_b)
    nc = sum(len(i[1].faces) for i in itens_c)
    print("%s: busto %d tri, corpo %d tri, %.0fs" % (quem, nb, nc, time.time() - t0))

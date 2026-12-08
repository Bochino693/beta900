"""
GALÁXIA X — povos aliados presos (Nerídios, Verdanos, operários de Ferrum)
e as peças esculpidas das prisões (âncora, jaula, cápsula industrial).

Corpos em 3 poses: "em_pe", "agachado" e "mao" (mão espalmada no vidro /
nas barras, à frente). Montados nas coordenadas da cabeça (dm) com o mesmo
tronco e membros dos pilotos (personagens_piloto), articulações reposicionadas
por IK de dois ossos, e exportados em metros, pés em y = 0, de frente para -Z.

Arquivo modelos3d/personagens_povos.glb, nós
    "<povo>-<pose>_corpo__<material>"     (origem no chão, entre os pés)
    "prisao-<tema>_<peça>__<material>"    (metros, centro da prisão)
"""
import math
import os
import time

import numpy as np

import humano_sdf as H
import personagens_piloto as PP
from personagens_piloto import _tronco, _braco, _perna, nzv
from sdf import Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, TEMP_INICIO, TEMP_INTERSECTAR

POSES = ["em_pe", "agachado", "mao"]
ALT = {"nerideo": 17.4, "verdano": 17.2, "operario": 17.6}
CAMPOS_POVO = {"nerideo": ["pele", "olho", "barbatana", "marca", "roupa"],
               "verdano": ["pele", "olho", "folha", "roupa", "detalhe"],
               "operario": ["placa", "metal", "junta", "cabo", "visor", "faixa"]}
# triângulos por peça (por ocupante)
ALVOS_POVO = {
    "nerideo": {"pele": 4200, "olho": 160, "barbatana": 900, "marca": 300, "roupa": 700},
    "verdano": {"pele": 4000, "olho": 160, "folha": 1500, "roupa": 350, "detalhe": 500},
    "operario": {"placa": 2200, "metal": 1500, "junta": 900, "cabo": 350, "visor": 120, "faixa": 200},
}


# -----------------------------------------------------------------------------
#  Pose: articulações por IK de dois ossos
# -----------------------------------------------------------------------------
def ik(a, alvo, l1, l2, polo):
    """Junta do meio (cotovelo/joelho) e ponta alcançável; 'polo' = para onde dobra."""
    d = np.asarray(alvo, float) - a
    L = float(np.linalg.norm(d))
    u = d / max(L, 1e-9)
    L = min(max(L, abs(l1 - l2) + 1e-3), l1 + l2 - 1e-3)
    x = (l1 * l1 - l2 * l2 + L * L) / (2 * L)
    h = math.sqrt(max(l1 * l1 - x * x, 0.0))
    pv = np.asarray(polo, float)
    pv = nzv(pv - u * pv.dot(u))
    return a + u * x + pv * h, a + u * L


def juntas(povo, pose, sexo):
    """Esqueleto (dm, coordenadas do chão) do povo na pose pedida.
    J.quadro = (posição, rotação) do tronco; J.cab = deslocamento da cabeça."""
    Hh = ALT[povo]
    s = sexo
    J = PP.Esq()
    J.H, J.s, J.k = Hh, s, Hh / 18.2
    k = J.k

    def mx(a_m, a_f):
        return a_m * s + a_f * (1 - s)

    J.mx = mx
    # pose neutra (igual à dos pilotos)
    acr, omb, cot, pun, qua = {}, {}, {}, {}, {}
    for sx in (-1, 1):
        acr[sx] = np.array([sx * mx(0.11, 0.103) * Hh, 0.812 * Hh, 0.15 * k])
        omb[sx] = np.array([sx * mx(0.098, 0.091) * Hh, 0.803 * Hh, 0.15 * k])
        cot[sx] = np.array([sx * mx(0.119, 0.111) * Hh, 0.623 * Hh, 0.32 * k])
        pun[sx] = np.array([sx * mx(0.127, 0.119) * Hh, 0.487 * Hh, 0.02 * k])
        qua[sx] = np.array([sx * mx(0.047, 0.051) * Hh, 0.51 * Hh, 0.05 * k])
    l_braco = float(np.linalg.norm(cot[1] - omb[1]))
    l_ante = float(np.linalg.norm(pun[1] - cot[1]))
    l_coxa = 0.2265 * Hh
    l_canela = 0.2395 * Hh
    # tronco: queda + inclinação para a frente, com pivô no meio do quadril
    queda, incl, avan = 0.0, 0.0, 0.0
    if pose == "agachado":
        # ajoelhado num joelho só (o direito no chão), tronco um pouco inclinado
        queda, incl, avan = 0.268 * Hh, -12.0, -0.2 * k
    elif pose == "mao":
        incl = -7.0
    R = rot_euler(x=incl)
    c0 = np.array([0, 0.51 * Hh, 0.05 * k])
    desl = np.array([0, -queda, avan])

    def T(p):
        return c0 + desl + R @ (np.asarray(p, float) - c0)

    J.quadro = (c0 + desl - R @ c0, R)
    J.T = T
    J.acromio = {sx: T(acr[sx]) for sx in (-1, 1)}
    J.ombro = {sx: T(omb[sx]) for sx in (-1, 1)}
    J.quadril = {sx: T(qua[sx]) for sx in (-1, 1)}
    # cabeça acompanha o topo do tronco, mas continua olhando para a frente
    topo = np.array([0, 0.87 * Hh, 0.1 * k])
    J.cab = T(topo) - topo
    J.cotovelo, J.punho, J.joelho, J.tornozelo, J.pe = {}, {}, {}, {}, {}
    for sx in (-1, 1):
        q = J.quadril[sx]
        J.pe[sx] = np.eye(3)
        if pose == "agachado" and sx == 1:
            # joelho no chão, canela para trás, dedos dobrados apoiando o pé
            ky = 0.3 * k
            dy = q[1] - ky
            dz = math.sqrt(max(l_coxa * l_coxa - dy * dy, 0.01))
            J.joelho[sx] = np.array([sx * 0.07 * Hh, ky, q[2] - dz * 0.35])
            jz = J.joelho[sx]
            ay = 1.0 * k
            J.tornozelo[sx] = jz + np.array([0, ay - ky, math.sqrt(l_canela ** 2 - (ay - ky) ** 2)])
            yv = nzv(jz - J.tornozelo[sx])
            xv = np.array([1.0, 0, 0])
            J.pe[sx] = np.stack([xv, yv, np.cross(xv, yv)], axis=1)
        else:
            if pose == "agachado":
                alvo_t = np.array([sx * 0.07 * Hh, 0.046 * Hh, -3.0 * k])
                polo_j = np.array([0.1 * sx, 1.0, -0.6])
            elif pose == "mao":
                alvo_t = np.array([sx * 0.06 * Hh, 0.046 * Hh, (-0.6 if sx > 0 else 0.55) * k])
                polo_j = np.array([0.05 * sx, 0.0, -1.0])
            else:
                alvo_t = np.array([sx * (0.064 if sx > 0 else 0.054) * Hh, 0.046 * Hh, (0.15 if sx > 0 else 0.45) * k])
                polo_j = np.array([0.05 * sx, 0.0, -1.0])
            J.joelho[sx], J.tornozelo[sx] = ik(q, alvo_t, l_coxa, l_canela, polo_j)
        # braços
        o = J.ombro[sx]
        if pose == "agachado" and sx == -1:
            alvo_p = J.joelho[sx] + np.array([sx * 0.05 * k, 0.4 * k, -0.15 * k])     # antebraço apoiado no joelho
            polo_c = np.array([sx * 1.0, -0.3, 0.3])
        elif pose == "agachado":
            alvo_p = q + np.array([sx * 0.25 * k, 0.6 * k, -1.9 * k])               # mão sobre a coxa
            polo_c = np.array([sx * 1.0, -0.2, 0.6])
        elif pose == "mao" and sx == 1:
            alvo_p = np.array([0.075 * Hh, 0.79 * Hh, -4.9 * k])
            polo_c = np.array([sx * 1.0, -1.0, 0.2])
        elif pose == "mao":
            alvo_p = T(pun[sx]) + np.array([sx * 0.1 * k, 0.6 * k, -0.4 * k])
            polo_c = np.array([sx * 0.4, 0.0, 1.0])
        else:
            alvo_p = pun[sx] + np.array([0, 0, -0.1 * k])
            polo_c = np.array([sx * 0.3, 0.0, 1.0])
        J.cotovelo[sx], J.punho[sx] = ik(o, alvo_p, l_braco, l_ante, polo_c)
    J.pose = pose
    return J


def _tronco_pose(m, campo, J, **kw):
    kw.setdefault("partes", ("torax", "peito", "dorsal", "abd", "pelve"))
    pos, R = J.quadro
    m.entrar(pos, R)
    _tronco(m, campo, J, **kw)
    m.sair()


def _pescoco_ombros(m, campo, J, r_pesc=0.55):
    k, Hh = J.k, J.H
    pos, R = J.quadro
    m.entrar(pos, R)
    m.cone(campo, (0, 0.87 * Hh, 0.1 * k), (0, 0.8 * Hh, 0.15 * k), r_pesc * k, (r_pesc + 0.1) * k, k=0.2 * k)
    m.sair()
    for sx in (-1, 1):
        m.cone(campo, J.T((sx * 0.3 * k, 0.846 * Hh, 0.32 * k)), J.acromio[sx] + np.array([-sx * 0.15 * k, 0, 0]),
               J.mx(0.5, 0.42) * k, 0.34 * k, k=0.35 * k)


def _lado_fora(d, sx):
    """Direção 'para fora do corpo' perpendicular ao osso d."""
    fora = nzv(np.cross(d, (0, 0, 1.0)) * sx) if abs(d[2]) < 0.85 else np.array([sx * 1.0, 0, 0])
    return fora if fora[0] * sx >= 0 else -fora


def _mao_nua(m, campo, J, sx, no_vidro=False, garra=False):
    """Mão nua: relaxada (palma para a coxa) ou espalmada à frente (no vidro/barras)."""
    k = J.k
    c, p = J.cotovelo[sx], J.punho[sx]
    if no_vidro:
        # local x = dorso (para trás), y = dedos (para cima), z = para fora (polegar para dentro)
        h = math.hypot(0.25, 1.0)
        R = np.stack([np.array([0, 0.25, 1.0]) / h, np.array([0, 1.0, -0.25]) / h, np.array([sx * 1.0, 0, 0])], axis=1)
        curva = 0.25
    else:
        d = nzv(p - c)
        fora = nzv(np.array([sx * 1.0, 0, 0]) - d * d[0] * sx)
        fr = nzv(np.cross(fora, d) * sx)
        if fr[2] > 0:
            fr = -fr
        R = np.stack([fora, d, fr], axis=1)
        curva = 1.0
    m.entrar(p, R)
    m.elipsoide(campo, (0, 0.05 * k, 0), (0.16 * k, 0.2 * k, 0.24 * k), k=0.08 * k)
    m.caixa(campo, (0, 0.4 * k, 0), (0.12 * k, 0.34 * k, 0.33 * k), arred=0.1 * k, k=0.1 * k)
    dedos = [(-0.25, 1.0), (-0.085, 1.08), (0.085, 1.02), (0.245, 0.84)] if not garra else [(-0.2, 1.1), (0.2, 1.1)]
    for i, (dz, comp) in enumerate(dedos):
        a = np.array([-0.01 * k, 0.72 * k, dz * k])
        pts = [a]
        ang = 0.0
        for Ls, cur in [(0.4, 10), (0.26, 20), (0.19, 16)]:
            ang += math.radians((cur + 3 * i) * curva)
            pts.append(pts[-1] + np.array([-math.sin(ang) * 0.7, math.cos(ang), dz * 0.08]) * Ls * comp * k)
        r0 = 0.085 if not garra else 0.1
        m.tubo(campo, pts, [r0 * k, r0 * 0.9 * k, r0 * 0.8 * k, r0 * 0.68 * k], k=0.03 * k, k_interno=0.012 * k)
    t0 = np.array([-0.07 * k, 0.22 * k, -0.3 * k])
    m.tubo(campo, [t0, t0 + np.array([-0.12, 0.28, -0.12]) * k, t0 + np.array([-0.18, 0.5, -0.08]) * k,
                   t0 + np.array([-0.2 * curva, 0.68, -0.03]) * k], [0.12 * k, 0.095 * k, 0.08 * k, 0.065 * k], k=0.04 * k)
    m.sair()


def _pe_nu(m, campo, J, sx, membrana=False):
    """Pé descalço com dedos, no referencial do tornozelo (J.pe: em pé = identidade)."""
    k = J.k
    t = J.tornozelo[sx]
    m.cone(campo, J.joelho[sx] + (t - J.joelho[sx]) * 0.8, t, 0.3 * k, 0.27 * k, k=0.12 * k)
    ah = 0.8 * k  # altura do tornozelo acima da sola
    m.entrar(t, J.pe[sx])
    m.elipsoide(campo, (0, -0.48 * k, 0.05 * k), (0.27 * k, 0.32 * k, 0.33 * k), k=0.15 * k)
    m.caixa(campo, (-sx * 0.03 * k, -0.6 * k, -0.62 * k), (0.32 * k, 0.17 * k, 0.6 * k), arred=0.15 * k, k=0.15 * k)
    for i in range(5):
        dx = (-0.24 + i * 0.12) * k * sx
        comp = (1.0, 0.92, 0.84, 0.76, 0.68)[i]
        a = np.array([dx * 0.9 - sx * 0.03 * k, 0.1 * k - ah, -1.12 * k + i * 0.05 * k])
        b = a + np.array([dx * 0.15, -0.02 * k, -0.3 * k * comp])
        m.cone(campo, a, b, (0.075 - 0.007 * i) * k, (0.06 - 0.006 * i) * k, k=0.04 * k)
    if membrana:
        m.caixa(campo, (-sx * 0.03 * k, 0.08 * k - ah, -1.3 * k), (0.28 * k, 0.012 * k, 0.16 * k), arred=0.01 * k, k=0.03 * k)
    m.sair()
    m.plano(campo, (0, -1, 0), (0, 0.0, 0), op=INTERSECTAR)


def _cabeca(m, P, p, M, J, campo="pele"):
    """Cabeça humana do personagens.py, levada para cima do tronco posado."""
    m.entrar(J.cab)
    P.cabeca_pele(m, p, M, campo)
    m.sair()


# -----------------------------------------------------------------------------
#  NERÍDIO — povo do oceano: guelras, barbatanas nos antebraços e crista,
#  pele lisa azul-petróleo com marcas bioluminescentes, faixas de alga
# -----------------------------------------------------------------------------
def nerideo(P, pose):
    p = dict(P.PERFIS["piloto_mulher"])
    p.update(idade=27, semente=31)
    M = P.marcos(p)
    e = p["esc"]
    J = juntas("nerideo", pose, 0.0)
    k, Hh = J.k, J.H
    y0 = Hh - 1.29 * e
    m = Modelo(CAMPOS_POVO["nerideo"])
    m.entrar((0, -y0, 0))
    S = "pele"
    _tronco_pose(m, S, J)
    _pescoco_ombros(m, S, J, 0.5)
    for sx in (-1, 1):
        _braco(m, S, J, sx)
        _perna(m, S, J, sx)
        _mao_nua(m, S, J, sx, no_vidro=(pose == "mao" and sx == 1))
        _pe_nu(m, S, J, sx, membrana=True)
        # barbatana em leque na borda de fora do antebraço
        c, pn = J.cotovelo[sx], J.punho[sx]
        d = nzv(pn - c)
        fora = _lado_fora(d, sx)
        raiz = c + (pn - c) * 0.18 + fora * 0.25 * k
        m.leque("barbatana", raiz, nzv(-d * 0.55 + fora), np.cross(d, fora), 0.75 * k, 55, 0.025 * k, n_raios=6,
                raio_raio=0.022 * k, k=0.03 * k)
        # marcas bioluminescentes (linha de pontos no braço e no flanco)
        o = J.ombro[sx]
        for i in range(6):
            q = o + (c - o) * (0.15 + 0.14 * i)
            m.esfera("marca", q + _lado_fora(nzv(c - o), sx) * 0.4 * k, (0.05 - 0.004 * i) * k)
        for i in range(7):
            m.esfera("marca", J.T((sx * 1.02 * k, (0.74 - i * 0.028) * Hh, -0.25 * k)), (0.045 - 0.003 * i) * k)
    # faixas de alga trançada (peito e quadril), com bordas secas
    pos, R = J.quadro
    m.entrar(pos, R)
    _tronco(m, "roupa", J, inf=0.05 * k, op=TEMP_INICIO, partes=("pelve",))
    m.caixa("roupa", (0, 0.515 * Hh, 0), (3 * k, 0.6 * k, 3 * k), op=TEMP_INTERSECTAR)
    m.gravar("roupa", k=0.0)
    _tronco(m, "roupa", J, inf=0.05 * k, op=TEMP_INICIO, partes=("torax", "peito"))
    m.caixa("roupa", (0, 0.728 * Hh, 0), (3 * k, 0.33 * k, 3 * k), op=TEMP_INTERSECTAR)
    m.gravar("roupa", k=0.0)
    # tiras de alga pendentes na cintura
    for i in range(9):
        a = math.radians(-70 + i * 17.5)
        b = np.array([math.sin(a) * 1.55 * k, 0.49 * Hh, 0.08 * k - math.cos(a) * 1.08 * k])
        pts = [b, b + np.array([math.sin(a) * 0.12 * k, -0.7 * k, -math.cos(a) * 0.08 * k]),
               b + np.array([math.sin(a) * 0.18 * k, -1.4 * k - 0.1 * k * (i % 3), -math.cos(a) * 0.1 * k])]
        m.fita("roupa", pts, [0.22 * k, 0.2 * k, 0.08 * k], 0.025 * k, eixo_largura=(math.cos(a), 0, math.sin(a)), k=0.0)
    m.sair()
    m.sair()
    # cabeça: guelras no pescoço, crista dorsal no crânio, marcas na testa
    _cabeca(m, P, p, M, J)
    m.entrar(J.cab)
    for sx in (-1, 1):
        m.esfera("olho", M.olho * np.array([sx, 1, 1]), P.R_OLHO * 0.99)
        for i in range(3):
            y = (-1.02 - i * 0.11) * e
            m.cone("pele", (sx * 0.47 * e, y, -0.12 * e), (sx * 0.46 * e, y - 0.04 * e, 0.16 * e), 0.016 * e, 0.012 * e, op=SUBTRAIR)
        for i in range(4):
            m.esfera("marca", (sx * (0.3 + 0.06 * i) * e, (0.52 - 0.05 * i) * e, (-0.86 + 0.09 * i) * e), (0.022 - 0.003 * i) * e)
    m.leque("barbatana", (0, 1.05 * e, -0.1 * e), nzv((0, 0.55, 1.0)), (1.0, 0, 0), 0.62 * e, 70, 0.02 * e, n_raios=7,
            raio_raio=0.018 * e, k=0.03 * e)
    m.sair()
    return m, y0


# -----------------------------------------------------------------------------
#  VERDANO — povo da selva: placas de casca nos ombros e antebraços,
#  folhagem viva no lugar do cabelo, saiote de folhas e contas de madeira
# -----------------------------------------------------------------------------
def verdano(P, pose):
    p = dict(P.PERFIS["piloto_homem"])
    p.update(idade=32, semente=41)
    M = P.marcos(p)
    e = p["esc"]
    J = juntas("verdano", pose, 1.0)
    k, Hh = J.k, J.H
    y0 = Hh - 1.29 * e
    m = Modelo(CAMPOS_POVO["verdano"])
    m.entrar((0, -y0, 0))
    S = "pele"
    _tronco_pose(m, S, J)
    _pescoco_ombros(m, S, J, 0.58)
    for sx in (-1, 1):
        _braco(m, S, J, sx)
        _perna(m, S, J, sx)
        _mao_nua(m, S, J, sx, no_vidro=(pose == "mao" and sx == 1))
        _pe_nu(m, S, J, sx)
        c, pn = J.cotovelo[sx], J.punho[sx]
        d = nzv(pn - c)
        fora = _lado_fora(d, sx)
        # placas de casca no antebraço (lâminas secas sobrepostas)
        for i in range(3):
            q = c + (pn - c) * (0.2 + 0.22 * i) + fora * 0.3 * k
            m.caixa("detalhe", q, (0.13 * k, 0.24 * k, 0.04 * k), arred=0.03 * k, rot=base_y(d, np.cross(d, fora)))
        # bracelete de fibra trançada no punho e no tornozelo
        m.toro("roupa", c + (pn - c) * 0.86, 0.29 * k, 0.05 * k, rot=base_y(d))
        m.toro("roupa", J.tornozelo[sx] + np.array([0, 0.45 * k, 0]), 0.32 * k, 0.05 * k)
        # placa de casca no ombro
        m.caixa("detalhe", J.acromio[sx] + np.array([sx * 0.05 * k, 0.12 * k, 0]), (0.36 * k, 0.07 * k, 0.4 * k), arred=0.04 * k,
                rot=rot_euler(z=-sx * 22))
    pos, R = J.quadro
    m.entrar(pos, R)
    # cinto de fibra + saiote de folhas largas
    yq = 0.548 * Hh
    m.toro_eli("roupa", (0, yq, 0.06 * k), 1.62 * k, 1.12 * k, 0.09 * k)
    for i in range(18):
        a = i / 18 * 2 * math.pi
        if J.pose == "agachado" and math.cos(a) > 0.6:
            continue
        b = np.array([math.sin(a) * 1.6 * k, yq - 0.05 * k, 0.06 * k - math.cos(a) * 1.12 * k])
        dirr = nzv(np.array([math.sin(a) * 0.22, -1.0, -math.cos(a) * 0.16]))
        m.entrar(b + dirr * 0.62 * k, base_y(dirr, (math.cos(a), 0, math.sin(a))))
        m.elipsoide("folha", (0, 0, 0), (0.27 * k, 0.66 * k, 0.03 * k), k=0.0)
        m.caixa("folha", (0, 0, -0.03 * k), (0.008 * k, 0.6 * k, 0.012 * k), op=SUBTRAIR)
        m.sair()
    # alça transversal com contas
    pts = H.catmull([(-1.25 * k, 0.8 * Hh, 0.25 * k), (-0.5 * k, 0.76 * Hh, -1.02 * k), (0.55 * k, 0.665 * Hh, -1.0 * k),
                     (1.3 * k, 0.6 * Hh, -0.15 * k), (0.6 * k, 0.66 * Hh, 1.05 * k), (-0.6 * k, 0.77 * Hh, 1.0 * k),
                     (-1.25 * k, 0.8 * Hh, 0.25 * k)], 26)
    m.tubo("roupa", pts, [0.06 * k] * len(pts), k=0.0)
    for q in pts[2:12:2]:
        m.esfera("detalhe", np.asarray(q) + np.array([0, 0, -0.06 * k]), 0.085 * k)
    m.sair()
    m.sair()
    # cabeça com folhagem em leque sobre o crânio (sem cobrir o rosto)
    _cabeca(m, P, p, M, J)
    m.entrar(J.cab)
    for sx in (-1, 1):
        m.esfera("olho", M.olho * np.array([sx, 1, 1]), P.R_OLHO * 0.99)
    rng = np.random.default_rng(5)
    n = 0
    while n < 44:
        th = rng.uniform(-160, 160)
        ph = rng.uniform(12, 82)
        if abs(th) < 55 and ph < 40:
            continue
        n += 1
        cth, sth = math.cos(math.radians(th)), math.sin(math.radians(th))
        cph, sph = math.cos(math.radians(ph)), math.sin(math.radians(ph))
        d = np.array([sth * cph, sph, -cth * cph])
        b = np.array([0, 0.5 * e, 0.15 * e]) + d * np.array([0.74, 0.8, 0.82]) * e
        dirr = nzv(d * 0.6 + np.array([0, 0.35, 0.55]))
        lado = nzv(np.cross(dirr, d)) if np.linalg.norm(np.cross(dirr, d)) > 1e-3 else np.array([1.0, 0, 0])
        m.entrar(b + dirr * 0.28 * e, base_y(dirr, lado))
        m.elipsoide("folha", (0, 0, 0), (0.15 * e, 0.4 * e, 0.022 * e), k=0.0)
        m.caixa("folha", (0, 0, 0.02 * e), (0.006 * e, 0.36 * e, 0.01 * e), op=SUBTRAIR)
        m.sair()
    m.sair()
    return m, y0


# -----------------------------------------------------------------------------
#  OPERÁRIO DE FERRUM — robô de trabalho reprogramado: placas chanfradas,
#  pistões nos membros, cabos, visor e gerador nas costas
# -----------------------------------------------------------------------------
def operario(P, pose):
    J = juntas("operario", pose, 1.0)
    k, Hh = J.k, J.H
    e = 1.0
    y0 = Hh - 1.29 * e
    m = Modelo(CAMPOS_POVO["operario"])
    m.entrar((0, -y0, 0))
    pos, R = J.quadro
    m.entrar(pos, R)
    PL, ME, JU = "placa", "metal", "junta"
    # tórax chanfrado, peitoral inclinado e grade de ventilação
    m.caixa(PL, (0, 0.735 * Hh, 0.05 * k), (1.25 * k, 1.3 * k, 0.85 * k), arred=0.1 * k)
    m.caixa(PL, (0, 0.745 * Hh, -0.83 * k), (0.95 * k, 0.88 * k, 0.07 * k), arred=0.02 * k, rot=rot_euler(x=-6))
    m.caixa(PL, (0, 0.745 * Hh, -0.92 * k), (0.42 * k, 0.4 * k, 0.04 * k), op=SUBTRAIR, arred=0.01 * k)
    for i in range(5):
        m.caixa(ME, (0, (0.728 + i * 0.009) * Hh, -0.87 * k), (0.4 * k, 0.025 * k, 0.03 * k))
    for sx in (-1, 1):
        m.caixa("faixa", (sx * 0.62 * k, 0.79 * Hh, -0.9 * k), (0.18 * k, 0.05 * k, 0.03 * k))
    # abdômen articulado (anéis) e pelve em bloco
    m.cilindro(JU, (0, 0.618 * Hh, 0.05 * k), 0.6 * k, 0.72 * k, arred=0.04 * k)
    for i in range(4):
        m.toro(ME, (0, (0.598 + i * 0.013) * Hh, 0.05 * k), 0.74 * k, 0.045 * k)
    m.caixa(PL, (0, 0.53 * Hh, 0.08 * k), (1.1 * k, 0.5 * k, 0.75 * k), arred=0.1 * k)
    m.caixa("faixa", (0, 0.53 * Hh, -0.68 * k), (0.5 * k, 0.07 * k, 0.04 * k))
    # gerador nas costas com aletas
    m.caixa(PL, (0, 0.72 * Hh, 1.05 * k), (0.8 * k, 0.95 * k, 0.32 * k), arred=0.08 * k)
    for i in range(6):
        m.caixa(PL, (0, (0.69 + i * 0.012) * Hh, 1.38 * k), (0.7 * k, 0.025 * k, 0.06 * k), op=SUBTRAIR)
    m.cilindro(JU, (0, 0.87 * Hh, 0.05 * k), 0.45 * k, 0.28 * k)
    m.sair()
    # cabeça em bloco com visor
    hc = np.array([0, 0.925 * Hh, 0.0]) + J.cab
    m.caixa(PL, hc, (0.6 * k, 0.68 * k, 0.68 * k), arred=0.15 * k)
    m.caixa(PL, hc + np.array([0, 0.1 * k, -0.68 * k]), (0.47 * k, 0.15 * k, 0.1 * k), op=SUBTRAIR, arred=0.02 * k)
    m.caixa("visor", hc + np.array([0, 0.1 * k, -0.62 * k]), (0.46 * k, 0.12 * k, 0.05 * k), arred=0.02 * k)
    for i in range(5):
        m.caixa(PL, hc + np.array([(-0.24 + i * 0.12) * k, -0.36 * k, -0.68 * k]), (0.035 * k, 0.12 * k, 0.05 * k), op=SUBTRAIR)
    for sx in (-1, 1):
        m.cilindro(JU, hc + np.array([sx * 0.64 * k, 0, 0.05 * k]), 0.08 * k, 0.26 * k, rot=rot_euler(z=90))
        m.cone(ME, hc + np.array([sx * 0.4 * k, 0.6 * k, 0.35 * k]), hc + np.array([sx * 0.46 * k, 1.15 * k, 0.45 * k]), 0.03 * k, 0.015 * k)
    # membros: tubos, juntas esféricas, pistões paralelos e placas
    for sx in (-1, 1):
        o, c, pn = J.ombro[sx], J.cotovelo[sx], J.punho[sx]
        q, j, t = J.quadril[sx], J.joelho[sx], J.tornozelo[sx]
        m.esfera(JU, o, 0.42 * k)
        m.caixa(PL, o + np.array([sx * 0.1 * k, 0.25 * k, 0]), (0.5 * k, 0.26 * k, 0.55 * k), arred=0.1 * k, rot=rot_euler(z=-sx * 15))
        for (a, b, r1, r2) in ((o, c, 0.27, 0.23), (c, pn, 0.23, 0.19), (q, j, 0.38, 0.31), (j, t, 0.31, 0.25)):
            L = float(np.linalg.norm(b - a))
            dd = nzv(b - a)
            lado = _lado_fora(dd, sx)
            m.cone(ME, a, b, r1 * k, r2 * k, k=0.0)
            m.cone(JU, a + dd * 0.15 * L + lado * (r1 + 0.1) * k, a + dd * 0.6 * L + lado * (r1 + 0.1) * k, 0.075 * k, 0.075 * k)
            m.cone(ME, a + dd * 0.55 * L + lado * (r1 + 0.1) * k, a + dd * 0.88 * L + lado * (r1 + 0.08) * k, 0.042 * k, 0.042 * k)
            fr = nzv(np.cross(lado, dd))
            fr = fr if fr[2] < 0 else -fr
            m.caixa(PL, (a + b) * 0.5 + fr * r1 * 0.75 * k, (r1 * 0.85 * k, L * 0.3, 0.06 * k), rot=base_y(dd, lado), arred=0.02 * k)
        for jj in (c, j):
            m.esfera(JU, jj, 0.29 * k)
        # cabo do ombro ao gerador
        pts = H.catmull([o + np.array([0, 0.15 * k, 0.35 * k]), J.T((sx * 0.85 * k, 0.78 * Hh, 1.0 * k)),
                         J.T((sx * 0.45 * k, 0.66 * Hh, 1.0 * k))], 10)
        m.tubo("cabo", pts, [0.06 * k] * len(pts), k=0.0)
        # mão (garra) e pé em bloco
        _mao_nua(m, ME, J, sx, no_vidro=(pose == "mao" and sx == 1), garra=True)
        m.caixa(PL, (t[0], 0.32 * k, t[2] - 0.4 * k), (0.4 * k, 0.28 * k, 0.85 * k), arred=0.1 * k)
        m.caixa(JU, (t[0], 0.06 * k, t[2] - 0.4 * k), (0.42 * k, 0.06 * k, 0.88 * k), arred=0.02 * k)
        m.caixa("faixa", (t[0] + sx * 0.41 * k, 0.32 * k, t[2] - 0.6 * k), (0.02 * k, 0.05 * k, 0.3 * k))
    m.plano(PL, (0, -1, 0), (0, 0, 0), op=INTERSECTAR)
    m.plano(JU, (0, -1, 0), (0, 0, 0), op=INTERSECTAR)
    m.sair()
    return m, y0


# -----------------------------------------------------------------------------
#  PRISÕES (peças esculpidas, metros, centradas na prisão)
# -----------------------------------------------------------------------------
def ancora():
    """Âncora de ferro (no fundo, na ponta da corrente): haste, cepo, braços com patas e argola."""
    m = Modelo(["ferro"])
    F = "ferro"
    m.cilindro(F, (0, 0, 0), 1.6, 0.15, arred=0.03)
    m.toro(F, (0, 1.95, 0), 0.3, 0.075, rot=rot_euler(x=90))
    m.cilindro(F, (0, 1.5, 0), 0.12, 0.21, arred=0.02)
    m.cilindro(F, (0, 1.3, 0), 1.25, 0.075, arred=0.02, rot=rot_euler(x=90))
    for sz in (-1, 1):
        m.esfera(F, (0, 1.3, sz * 1.28), 0.13)
    pts = []
    for i in range(15):
        a = math.radians(-78 + i * 156 / 14)
        pts.append(np.array([math.sin(a) * 1.4, -1.55 + (1 - math.cos(a)) * 1.25, 0]))
    m.tubo(F, pts, [0.16 - 0.06 * abs(i - 7) / 7 for i in range(15)], k=0.04)
    for sx, tip in ((-1, pts[0]), (1, pts[-1])):
        m.entrar(tip, rot_euler(z=-sx * 40))
        m.caixa(F, (0, -0.05, 0), (0.07, 0.42, 0.3), arred=0.02)
        m.cone(F, (0, 0.3, 0), (0, 0.72, 0), 0.08, 0.0)
        m.sair()
    m.esfera(F, (0, -1.6, 0), 0.22)
    return m


def capsula_ferrum():
    """Cápsula de contenção industrial de Ferrum: tampas chanfradas com rasgos,
    colunas com pistões, cabos grossos e lâmpadas de alerta."""
    m = Modelo(["casco", "escuro", "luz", "faixa"])
    C, E = "casco", "escuro"
    for sy in (-1, 1):
        y = sy * 2.48
        m.cilindro(C, (0, y, 0), 0.33, 2.5, arred=0.06)
        m.cilindro(C, (0, y + sy * 0.4, 0), 0.1, 1.9, arred=0.04)
        m.cilindro(E, (0, y - sy * 0.3, 0), 0.05, 2.25)
        for i in range(20):
            a = i / 20 * 2 * math.pi
            m.caixa(C, (math.cos(a) * 2.52, y, math.sin(a) * 2.52), (0.06, 0.2, 0.1), rot=rot_euler(y=-math.degrees(a)), op=SUBTRAIR)
        for i in range(10):
            a = (i + 0.5) / 10 * 2 * math.pi
            m.caixa("faixa", (math.cos(a) * 2.47, y + sy * 0.12, math.sin(a) * 2.47), (0.05, 0.07, 0.3),
                    rot=rot_euler(y=-math.degrees(a)))
    m.cilindro(C, (0, 3.1, 0), 0.25, 0.55, arred=0.05)
    m.toro(C, (0, 3.55, 0), 0.3, 0.085, rot=rot_euler(x=90))
    m.cilindro(E, (0, -3.0, 0), 0.2, 0.9, arred=0.04)
    for i in range(4):
        a = i / 4 * 2 * math.pi + math.pi / 4
        cx, cz = math.cos(a) * 2.3, math.sin(a) * 2.3
        m.cilindro(E, (cx, -0.65, cz), 1.5, 0.13)
        m.cilindro(C, (cx, 0.95, cz), 1.2, 0.085)
        m.cilindro(C, (cx, -2.05, cz), 0.12, 0.2, arred=0.03)
        m.cilindro(C, (cx, 2.05, cz), 0.12, 0.2, arred=0.03)
        al = a + 0.38
        m.caixa("luz", (math.cos(al) * 2.53, -2.48, math.sin(al) * 2.53), (0.05, 0.12, 0.2), rot=rot_euler(y=-math.degrees(al)))
    for i in range(3):
        a = i / 3 * 2 * math.pi + 0.3
        u = np.array([math.cos(a), 0, math.sin(a)])
        pts = H.catmull([u * 1.5 + np.array([0, 2.9, 0]), u * 2.45 + np.array([0, 2.75, 0]), u * 2.72 + np.array([0, 1.0, 0]),
                         u * 2.7 + np.array([0, -1.2, 0]), u * 2.5 + np.array([0, -2.75, 0])], 16)
        m.tubo(E, pts, [0.085] * len(pts), k=0.0)
    return m


def jaula():
    """Jaula pendurada de ferro batido: barras levemente onduladas, aros, cúpula
    com volutas, gancho e fundo com pontas."""
    m = Modelo(["ferro"])
    F = "ferro"
    nb = 14
    for i in range(nb):
        a = i / nb * 2 * math.pi
        pts = []
        for j in range(13):
            t = j / 12
            y = -2.3 + 4.6 * t
            r = 2.2 + 0.06 * math.sin(t * math.pi)
            aa = a + 0.06 * math.sin(t * 2 * math.pi)
            pts.append(np.array([math.cos(aa) * r, y, math.sin(aa) * r]))
        m.tubo(F, pts, [0.055] * len(pts), k=0.0)
    for y in (-2.32, -0.6, 1.2, 2.32):
        m.toro(F, (0, y, 0), 2.22, 0.075 if abs(y) > 2 else 0.05)
    for i in range(8):
        a = i / 8 * 2 * math.pi
        pts = []
        for j in range(9):
            t = j / 8
            r = 2.22 * math.cos(t * math.pi / 2) ** 0.9
            pts.append(np.array([math.cos(a) * r, 2.32 + 1.0 * math.sin(t * math.pi / 2), math.sin(a) * r]))
        m.tubo(F, pts, [0.065] * len(pts), k=0.0)
        c = np.array([math.cos(a + math.pi / 8) * 1.55, 2.95, math.sin(a + math.pi / 8) * 1.55])
        m.toro(F, c, 0.2, 0.03, rot=base_y((math.cos(a + math.pi / 8), 0, math.sin(a + math.pi / 8))))
    m.cilindro(F, (0, 3.35, 0), 0.12, 0.24, arred=0.03)
    pts = H.catmull([(0, 3.4, 0), (0, 4.0, 0), (0.22, 4.38, 0), (0.48, 4.22, 0), (0.45, 3.98, 0)], 14)
    m.tubo(F, pts, [0.085] * len(pts), k=0.0)
    m.cilindro(F, (0, -2.4, 0), 0.07, 2.25, arred=0.02)
    for i in range(12):
        a = (i + 0.5) / 12 * 2 * math.pi
        m.cone(F, (math.cos(a) * 2.2, -2.42, math.sin(a) * 2.2), (math.cos(a) * 2.38, -2.95, math.sin(a) * 2.38), 0.07, 0.0)
    return m


def construir(P, saida_dir, rapido=False, so=None):
    t0 = time.time()
    F = 1.7 if rapido else 1.0
    itens = []
    for povo, fn in (("nerideo", nerideo), ("verdano", verdano), ("operario", operario)):
        if so and povo not in so:
            continue
        for pose in POSES:
            m, y0 = fn(P, pose)
            campos = CAMPOS_POVO[povo]
            # orçamento de jogo: cada prisão leva 3 ocupantes (~6 mil triângulos cada)
            alvos = dict(ALVOS_POVO[povo])
            if povo == "operario":
                duro = {c: 32 for c in campos}
            else:
                duro = {c: 32 for c in campos if c not in ("pele", "olho", "folha", "barbatana")}
            mm = H.malhar(m, (-3.4, -y0 - 0.05, -3.6), (3.4, 2.2, 2.6), 0.04 * F, alvos, ao_escala=0.6, angulo_duro=duro,
                          verbose=False)
            for c, malha in mm.items():
                itens.append(("%s-%s_corpo__%s" % (povo, pose, c),) + PP._copia(malha, np.zeros(3), off=(0, y0, 0)))
            print("%s %s: %d tri, %.0fs" % (povo, pose, sum(len(x.faces) for x in mm.values()), time.time() - t0), flush=True)
    for nome, fn, bb, campos in (("oceano_ancora", ancora, ((-1.8, -2.0, -1.5), (1.8, 2.4, 1.5)), {"ferro": 4500}),
                                 ("cidade_capsula", capsula_ferrum, ((-2.9, -3.3, -2.9), (2.9, 3.75, 2.9)),
                                  {"casco": 8000, "escuro": 3600, "luz": 200, "faixa": 600}),
                                 ("selva_jaula", jaula, ((-2.6, -3.1, -2.6), (2.6, 4.6, 2.6)), {"ferro": 10000})):
        if so and nome.split("_")[0] not in so:
            continue
        m = fn()
        mm = H.malhar(m, bb[0], bb[1], 0.02 * F, campos, ao_escala=0.8, angulo_duro={c: 32 for c in campos}, verbose=False)
        tema, peca = nome.split("_")
        for c, malha in mm.items():
            itens.append(("prisao-%s_%s__%s" % (tema, peca, c),) + PP._copia(malha, np.zeros(3), escala=1.0))
        print(nome, "%d tri, %.0fs" % (sum(len(x.faces) for x in mm.values()), time.time() - t0), flush=True)
    os.makedirs(saida_dir, exist_ok=True)
    arq = os.path.join(saida_dir, "personagens_povos.glb")
    PP.exportar(arq, itens)
    print("povos: %d tri -> %s" % (sum(len(i[1].faces) for i in itens), arq))
    return itens

"""
GALÁXIA X — X-2 HARPIA, a nave do Ato II (casco e cabine).

Caça de ataque pesado da TEG, terminado às pressas nas oficinas da
nave-hospital Esperança depois da queda da Estação Aurora, com a liga e os
projetos da Legião abertos pelo Selo da Grande Forja. Maior, mais pesada e
mais agressiva que a X-1: nariz em bico de ave de rapina (quilha alta e
queixo com torreta de sensores), asas de enflechamento NEGATIVO com
canhões pesados nas pontas, canards, bloco de motores largo com dois bocais
retangulares vetorados, derivas duplas abertas e duas "garras" ventrais.
Canopi blindado facetado (para-brisa pentagonal, sobrancelha em V e espinha
no teto) — a cabine de dentro (hcab_*) segue o mesmo desenho.

Gera res://modelos3d/harpia.glb, no mesmo formato de naves.glb:
  harpia_corpo__pal-<campos...>   casco inteiro numa malha (paleta)
  harpia_corpo__vidro             vidro do canopi
  hcab_cockpit__pal-...           interior da cabine (origem nos olhos)
  hcab_manche__pal-..., hcab_manete__pal-...  (pivôs animados)
Frente = -Z, cima = +Y, metros. Usa o escultor de superfície dura de
naves.py (Duro, Peca, construir) — mesmo pipeline e mesma paleta da X-1.

Uso:  NUMBA_NUM_THREADS=2 python harpia.py [--rapido] [--so=harpia,hcab]
"""
import math
import os
import sys
import time

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sdf  # noqa: E402
from sdf import rot_euler, SUBTRAIR, TEMP_INICIO, TEMP_INTERSECTAR, TEMP_SUBTRAIR  # noqa: E402
import naves as nv  # noqa: E402
from naves import Duro, Peca, unit, base, construir, _final  # noqa: E402

AQUI = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "harpia.glb")
CACHE = os.path.join(AQUI, "_cache_harpia_rapido" if nv.RAPIDO else "_cache_harpia")

nv.ORCAMENTO["harpia"] = 118000


# =============================================================================
#  Utilidades
# =============================================================================
def plano3(m, campo, a, b, c, dentro, d=0.0, k=0.0, op=TEMP_INTERSECTAR):
    """Semiespaço do plano que passa por a, b, c, com o lado de "dentro"
    para dentro; d > 0 empurra o plano para fora (placas por cima)."""
    a, b, c, dentro = (np.array(v, float) for v in (a, b, c, dentro))
    n = unit(np.cross(b - a, c - a))
    if n.dot(dentro - a) > 0:
        n = -n
    m.plano(campo, n, a + n * d, k=k, op=op)
    return n, float(n.dot(a))


def semi(n, q):
    """(normal unitária, constante) do semiespaço n·p <= n·q."""
    n = unit(n)
    return n, float(n.dot(np.array(q, float)))


def corte3(planos):
    """Ponto comum a três planos [(n, d), ...]."""
    A = np.array([p[0] for p in planos])
    b = np.array([p[1] for p in planos])
    return np.linalg.solve(A, b)


def espelho(p):
    return np.array([-p[0], p[1], p[2]], float)


# =============================================================================
#  X-2 HARPIA — casco (~7,9 m de comprimento, ~6,9 m de envergadura)
# =============================================================================
PONTA = (0.0, -0.17, -4.45)     # bico
CHINE_W = 0.84                  # meia largura da quilha lateral (chine)
CHINE_Y = 0.03
TOPO_Y = 0.56
OMBRO_X = 0.36                  # largura do dorso plano (meia)
FUNDO_Y = -0.44
Z_CHEIO = -1.05                 # o chine chega à largura total aqui
TOPO_NARIZ = (0.2, 0.5, -2.55)  # o bico sobe até aqui (meia largura, altura, z)
MOTOR_X = 0.62
MOTOR_Y = -0.02
NAC_W = 0.5                     # meia largura da nacele
NAC_TOPO = 0.40
BOCAL_Z = 2.9                   # início do bocal retangular
SAIDA_Z = 3.36                  # plano de saída das chamas
BOCAL_W = 0.33                  # meia largura externa do bocal
BOCAL_H = 0.25                  # meia altura externa do bocal


def _fuselagem(m, campo, d=0.0, extra=(), k_final=0.0):
    """Fuselagem central: seção de dorso largo e plano, ombros chanfrados até
    o chine e ventre chato; na frente, o bico de rapina (facetas que descem
    do canopi até a ponta, gancho no alto da ponta e queixo fundo)."""
    m.caixa(campo, (0, 0.06, -1.3), (CHINE_W + d + 0.12, 0.7 + d, 3.3 + d), op=TEMP_INICIO)
    dentro = (0.0, 0.05, -1.0)
    a_cima = np.array([0.0, TOPO_NARIZ[1], TOPO_NARIZ[2]])
    for s in (-1, 1):
        chine = (s * CHINE_W, CHINE_Y, Z_CHEIO)
        topo = (s * TOPO_NARIZ[0], TOPO_NARIZ[1], TOPO_NARIZ[2])
        # seção constante: ombro chanfrado, faixa vertical do chine, flanco de baixo
        nv._plano_d(m, campo, (s, (CHINE_W - OMBRO_X) / (TOPO_Y - CHINE_Y), 0), (s * CHINE_W, CHINE_Y, 0), d, 0.0)
        nv._plano_d(m, campo, (s, 0, 0), (s * CHINE_W, 0, 0), d, 0.0)
        nv._plano_d(m, campo, (s, -1.4, 0), (s * CHINE_W, CHINE_Y - 0.08, 0), d, 0.0)
        # facetas do bico
        plano3(m, campo, PONTA, chine, topo, dentro, d)
        plano3(m, campo, PONTA, chine, (s * CHINE_W, CHINE_Y - 0.08, Z_CHEIO), dentro, d)
        plano3(m, campo, PONTA, (s * CHINE_W, CHINE_Y - 0.08, Z_CHEIO), (s * 0.25, FUNDO_Y, -1.7), dentro, d)
    plano3(m, campo, PONTA, (-TOPO_NARIZ[0], TOPO_NARIZ[1], TOPO_NARIZ[2]), (TOPO_NARIZ[0], TOPO_NARIZ[1], TOPO_NARIZ[2]),
           dentro, d)
    # gancho do bico (o alto da ponta cai mais que o resto)
    nv._plano_d(m, campo, (0, 1, -0.62), (0, 0.06, -3.55), d, 0.0)
    # dorso, ventre e queixo
    nv._plano_d(m, campo, (0, 1, 0), (0, TOPO_Y, 0), d, 0.0)
    nv._plano_d(m, campo, (0, -1, 0), (0, FUNDO_Y, 0), d, 0.0)
    plano3(m, campo, PONTA, (-0.25, FUNDO_Y, -1.7), (0.25, FUNDO_Y, -1.7), dentro, d)
    # atrás: o dorso desce até as naceles
    nv._plano_d(m, campo, (0, 1, 0.3), (0, NAC_TOPO, 1.6), d, 0.0)
    nv._plano_d(m, campo, (0, 0, 1), (0, 0, 2.0), d, 0.0)
    for (n, q, kk) in extra:
        m.plano(campo, n, q, k=kk, op=TEMP_INTERSECTAR)
    m.gravar(campo, k_final)


def _nacele(m, campo, d=0.0, extra=(), k_final=0.0):
    """Nacele do motor direito: seção octogonal achatada; na frente nasce sob
    o chine (a tomada de ar) e sobe em rampa; atrás afina para o bocal."""
    mx, my = MOTOR_X, MOTOR_Y
    x1 = mx + NAC_W
    m.caixa(campo, (mx, my, 0.95), (NAC_W + d + 0.05, 0.5 + d, 2.1 + d), op=TEMP_INICIO)
    nv._plano_d(m, campo, (1, 0, 0), (x1, 0, 0), d, 0.0)
    nv._plano_d(m, campo, (-1, 0, 0), (mx - NAC_W, 0, 0), d, 0.0)
    nv._plano_d(m, campo, (0, 1, 0), (0, NAC_TOPO, 0), d, 0.0)
    nv._plano_d(m, campo, (0, -1, 0), (0, FUNDO_Y, 0), d, 0.0)
    nv._plano_d(m, campo, (1, 1.1, 0), (x1 - 0.2, NAC_TOPO, 0), d, 0.0)
    nv._plano_d(m, campo, (1, -1.1, 0), (x1 - 0.17, FUNDO_Y, 0), d, 0.0)
    # rampa de cima desde o chine e boca inclinada da tomada
    nv._plano_d(m, campo, (0, 1, -0.32), (0, CHINE_Y - 0.03, -1.05), d, 0.0)
    nv._plano_d(m, campo, (0.12, -0.3, -1), (x1, FUNDO_Y, -1.12), d, 0.0)
    # cauda de barco até o bocal
    nv._plano_d(m, campo, (1, 0, 0.16), (x1, 0, 1.9), d, 0.0)
    nv._plano_d(m, campo, (0, 1, 0.14), (0, NAC_TOPO, 1.9), d, 0.0)
    nv._plano_d(m, campo, (0, -1, 0.1), (0, FUNDO_Y, 2.0), d, 0.0)
    nv._plano_d(m, campo, (0, 0, 1), (0, 0, BOCAL_Z + 0.06), d, 0.0)
    for (n, q, kk) in extra:
        m.plano(campo, n, q, k=kk, op=TEMP_INTERSECTAR)
    m.gravar(campo, k_final)


# --- canopi blindado (facetas planas) ---------------------------------------
CAN_BASE = 0.5
CAN_PLANOS = None


def canopi_planos():
    """Planos do canopi (normal para fora, constante): base, para-brisa,
    laterais, águas do teto (encontram-se na espinha) e traseira."""
    global CAN_PLANOS
    if CAN_PLANOS is None:
        P = {}
        P["base"] = semi((0, -1, 0), (0, CAN_BASE, 0))
        P["parabrisa"] = semi((0, 0.8, -0.45), (0, CAN_BASE, -2.6))
        P["lado_d"] = semi((1, 0.32, -0.06), (0.4, CAN_BASE, -2.6))
        P["lado_e"] = semi((-1, 0.32, -0.06), (-0.4, CAN_BASE, -2.6))
        P["agua_d"] = semi((0.62, 1, 0.0), (0, 0.95, 0))
        P["agua_e"] = semi((-0.62, 1, 0.0), (0, 0.95, 0))
        P["tras"] = semi((0, 0.8, 0.45), (0, CAN_BASE, -0.45))
        CAN_PLANOS = P
    return CAN_PLANOS


def canopi_vertices():
    P = canopi_planos()
    v = {}
    for s, l in ((1, "d"), (-1, "e")):
        v["pe_" + l] = corte3([P["base"], P["parabrisa"], P["lado_" + l]])
        v["pilar_" + l] = corte3([P["parabrisa"], P["lado_" + l], P["agua_" + l]])
        v["trilho_" + l] = corte3([P["lado_" + l], P["agua_" + l], P["tras"]])
        v["pe_tras_" + l] = corte3([P["base"], P["lado_" + l], P["tras"]])
    v["apice"] = corte3([P["parabrisa"], P["agua_d"], P["agua_e"]])
    v["cume"] = corte3([P["agua_d"], P["agua_e"], P["tras"]])
    return v


def _canopi_solido(m, campo, d, base=None, chao=None, so=None):
    """Sólido do canopi (planos deslocados d para fora). base: corta em cima
    da base (vidro); chao: corta em baixo da base (soleira blindada)."""
    m.caixa(campo, (0, 0.6, -1.5), (0.9, 0.8, 2.2), op=TEMP_INICIO)
    for nome, (n, c) in canopi_planos().items():
        if nome == "base":
            continue
        m.plano(campo, n, n * (c + d), op=TEMP_INTERSECTAR)
    if base is not None:
        m.plano(campo, (0, -1, 0), (0, base, 0), op=TEMP_INTERSECTAR)
    if chao is not None:
        m.plano(campo, (0, 1, 0), (0, chao[1], 0), op=TEMP_INTERSECTAR)
        m.plano(campo, (0, -1, 0), (0, chao[0], 0), op=TEMP_INTERSECTAR)
    if so is not None:
        n, c = canopi_planos()[so]
        m.plano(campo, -n, n * (c - 0.03), op=TEMP_INTERSECTAR)
    m.gravar(campo)


def _canopi(m, C, E):
    """Soleira blindada (as facetas continuam um pouco para baixo até o
    casco; a frente é escura, antiofuscante), vidro em cascas de 3 cm (uma
    por faceta) e moldura escura nas arestas."""
    _canopi_solido(m, C, 0.025, chao=(CAN_BASE - 0.3, CAN_BASE))
    n, c = canopi_planos()["parabrisa"]
    m.caixa(E, (0, 0.35, -2.75), (0.6, 0.3, 0.45), op=TEMP_INICIO)
    for nome in ("lado_d", "lado_e"):
        nn, cc = canopi_planos()[nome]
        m.plano(E, nn, nn * (cc + 0.03), op=TEMP_INTERSECTAR)
    m.plano(E, n, n * (c + 0.03), op=TEMP_INTERSECTAR)
    m.plano(E, -n, n * (c - 0.08), op=TEMP_INTERSECTAR)
    m.plano(E, (0, 1, 0), (0, CAN_BASE + 0.005, 0), op=TEMP_INTERSECTAR)
    m.plano(E, (0, -1, 0), (0, CAN_BASE - 0.3, 0), op=TEMP_INTERSECTAR)
    m.gravar(E)
    for face in ("parabrisa", "lado_d", "lado_e", "agua_d", "agua_e", "tras"):
        _canopi_solido(m, "vidro", 0.0, base=CAN_BASE, so=face)
    v = canopi_vertices()
    arestas = [("pe_d", "pe_e", 0.07, 0.05), ("pe_d", "pilar_d", 0.075, 0.05), ("pe_e", "pilar_e", 0.075, 0.05),
               ("pilar_d", "apice", 0.07, 0.045), ("pilar_e", "apice", 0.07, 0.045),
               ("apice", "cume", 0.06, 0.04), ("pilar_d", "trilho_d", 0.05, 0.04), ("pilar_e", "trilho_e", 0.05, 0.04),
               ("trilho_d", "cume", 0.06, 0.045), ("trilho_e", "cume", 0.06, 0.045),
               ("pe_d", "pe_tras_d", 0.06, 0.05), ("pe_e", "pe_tras_e", 0.06, 0.05),
               ("trilho_d", "pe_tras_d", 0.06, 0.045), ("trilho_e", "pe_tras_e", 0.06, 0.045)]
    centro = np.array([0, 0.7, -1.5])
    for a, b, w, h in arestas:
        pa, pb = v[a], v[b]
        dd = unit(pb - pa)
        nrm = unit((pa + pb) * 0.5 - centro)
        nrm = unit(nrm - dd * nrm.dot(dd))
        m.viga(E, pa - dd * 0.03, pb + dd * 0.03, w, h, normal=tuple(nrm), ch=0.012)
    # travessa no meio dos vidros laterais
    for l in ("d", "e"):
        a = v["pilar_" + l] * 0.45 + v["pe_" + l] * 0.55
        b = v["trilho_" + l] * 0.45 + v["pe_tras_" + l] * 0.55
        nrm = unit((a + b) * 0.5 - centro)
        m.viga(E, a, b, 0.035, 0.03, normal=tuple(nrm), ch=0.008)


def harpia_corpo():
    m = Duro(["casco", "escuro", "acento", "metal", "vidro", "luz_branca", "luz_painel", "luz_canhao"])
    C, E, A, M = "casco", "escuro", "acento", "metal"
    # ---------------- fuselagem central e espinha dorsal
    _fuselagem(m, C)
    m.bloco(C, (0, 0.5, 0.9), (0.3, 0.14, 1.5), ch=0.07,
            cortes=[(unit((0, 1, 0.12)), (0, 0.62, 0.0)), (unit((0.6, 1, 0)), (0.3, 0.56, 0))])
    # máscara escura do bico (placa em relevo no alto da ponta) e couraça do queixo
    _fuselagem(m, E, d=0.014, extra=nv._caixa_regiao(-2, 2, -0.08, 1.0, -4.6, -3.75, 0.0))
    _fuselagem(m, C, d=0.012, extra=nv._caixa_regiao(-2, 2, 0.0, 1.0, -3.6, -2.75, 0.0))
    _fuselagem(m, C, d=0.016, extra=nv._caixa_regiao(-2, 2, -1.0, -0.06, -3.2, -1.3, 0.0))
    # placa do dorso entre o canopi e as naceles, com vinco
    _fuselagem(m, C, d=0.014, extra=nv._caixa_regiao(-0.32, 0.32, 0.3, 1.0, -0.3, 0.2, 0.0))
    # sulcos de painel no bico
    for zc in (-3.7, -3.0):
        for s in (-1, 1):
            m.sulco(C, (0, 0.6, zc), (s * 0.95, -0.15, zc + 0.12), (0, 1, 0.15), 0.016, 0.03)
    # ---------------- cockpit: soleira, tina escura, assento, painel, vidro
    _canopi(m, C, E)
    m.caixa(C, (0, 0.42, -1.5), (0.33, 0.3, 0.85), arred=0.05, op=SUBTRAIR)
    m.caixa(E, (0, 0.42, -1.5), (0.345, 0.31, 0.865), arred=0.05, op=TEMP_INICIO)
    m.caixa(E, (0, 0.46, -1.5), (0.32, 0.33, 0.84), arred=0.05, op=TEMP_SUBTRAIR)
    m.plano(E, (0, 1, 0), (0, CAN_BASE + 0.01, 0), op=TEMP_INTERSECTAR)
    m.gravar(E)
    m.bloco(E, (0, 0.24, -1.2), (0.19, 0.06, 0.24), ch=0.02)
    m.bloco(E, (0, 0.48, -0.96), (0.18, 0.25, 0.05), ch=0.02, rot=rot_euler(x=-14))
    m.bloco(E, (0, 0.77, -0.9), (0.11, 0.07, 0.05), ch=0.02, rot=rot_euler(x=-14))
    m.bloco(E, (0, 0.5, -2.08), (0.28, 0.07, 0.14), ch=0.02, rot=rot_euler(x=28))
    m.caixa("luz_painel", (0, 0.555, -2.05), (0.19, 0.01, 0.07), rot=rot_euler(x=28))
    # ---------------- bico: torreta de sensores no queixo, canhão de queixo e sonda
    m.prisma_n(E, (0, -0.36, -3.0), 8, 0.2, 0.1, ch=0.04)
    m.prisma_n(M, (0, -0.47, -3.0), 8, 0.15, 0.05, ch=0.03)
    m.bloco("luz_painel", (0, -0.47, -3.14), (0.07, 0.03, 0.012), ch=0.008)
    m.bloco(E, (0, -0.27, -3.6), (0.09, 0.07, 0.3), ch=0.025)
    m.prisma_n(E, (0, -0.29, -3.95), 6, 0.055, 0.1, ch=0.012, rot=rot_euler(x=90))
    m.prisma_n(M, (0, -0.29, -4.2), 6, 0.035, 0.16, ch=0.008, rot=rot_euler(x=90))
    m.prisma_n(E, (0, -0.29, -4.38), 6, 0.05, 0.03, ch=0.008, rot=rot_euler(x=90))
    m.prisma_n("luz_canhao", (0, -0.29, -4.39), 6, 0.025, 0.035, rot=rot_euler(x=90))
    m.cone(M, (0, -0.1, -4.25), (0, -0.12, -4.95), 0.022, 0.008)
    # ---------------- o que é lateral (espelhado)
    ini = m.tamanho()
    # nacele do motor, com placas: topo escuro (escudo térmico) e flanco claro
    _nacele(m, C, k_final=0.0)
    _nacele(m, E, d=0.014, extra=nv._caixa_regiao(-2, 2, NAC_TOPO - 0.05, 1, 1.35, 2.85, 0.0))
    _nacele(m, C, d=0.016, extra=nv._caixa_regiao(MOTOR_X + NAC_W - 0.05, 2, -0.3, 0.2, 0.25, 1.7, 0.0))
    _nacele(m, E, d=0.012, extra=nv._caixa_regiao(-2, 2, -1, -0.27, -0.7, 2.85, 0.0))
    m.sulco(C, (MOTOR_X + 0.3, NAC_TOPO + 0.02, 1.55), (MOTOR_X + 0.7, -0.1, 1.55), (1, 1, 0), 0.016, 0.03)
    # tomada de ar sob o chine: boca, lábio escuro, divisor e rotor do compressor
    tx, ty = MOTOR_X + 0.32, -0.21
    m.caixa(C, (tx, ty, -1.3), (0.17, 0.19, 0.55), op=SUBTRAIR)
    m.bloco(E, (tx, ty, -0.82), (0.18, 0.2, 0.03), ch=0.01)
    m.bloco(E, (MOTOR_X + 0.12, ty, -1.0), (0.014, 0.21, 0.32), ch=0.006,
            cortes=[(unit((0.12, -0.3, -1)), (0, FUNDO_Y, -1.2))])
    m.prisma_n(M, (tx, ty, -0.86), 8, 0.06, 0.05, ch=0.02, rot=rot_euler(x=90))
    for i in range(8):
        a = math.radians(i * 45 + 22.5)
        dd = np.array([math.cos(a), math.sin(a), 0])
        m.regua(M, np.array([tx, ty, -0.87]) + dd * 0.07, np.array([tx, ty, -0.87]) + dd * 0.16,
                (0, 0, 1), 0.035, 0.012, arred=0.004)
    # grelhas de exaustão sobre a nacele e placa de acesso com parafusos
    m.caixa(C, (MOTOR_X + 0.05, NAC_TOPO + 0.01, 1.0), (0.2, 0.04, 0.24), op=SUBTRAIR)
    for i in range(7):
        m.bloco(M, (MOTOR_X + 0.05, NAC_TOPO - 0.012, 0.8 + i * 0.066), (0.18, 0.01, 0.02), ch=0.004,
                rot=rot_euler(x=-25))
    m.bloco(C, (MOTOR_X + 0.02, NAC_TOPO + 0.005, 0.25), (0.3, 0.012, 0.32), ch=0.008)
    m.parafusos(M, [(MOTOR_X + x, NAC_TOPO + 0.017, z) for x in (-0.24, 0.26) for z in (0.0, 0.5)], r=0.014, h=0.006)
    m.sulco(C, (MOTOR_X + 0.62, 0.3, 1.25), (MOTOR_X + 0.62, -0.4, 1.25), (1, 0, 0), 0.016, 0.03)
    m.sulco(C, (MOTOR_X + 0.62, 0.3, 0.1), (MOTOR_X + 0.62, -0.4, 0.1), (1, 0, 0), 0.016, 0.03)
    m.grelha(C, (MOTOR_X + NAC_W, -0.2, 2.1), (0, 0, 1), (0, 1, 0), 3, 0.05, 0.4, 0.02, 0.025)
    # faixa laranja de advertência de turbina e marca no flanco
    _nacele(m, A, d=0.006, extra=nv._caixa_regiao(-2, 2, -1, 2, 0.55, 0.64, 0.0) + [((0, -1, 0), (0, 0.1, 0), 0.0)])
    m.bloco(A, (MOTOR_X + NAC_W - 0.005, 0.12, 1.95), (0.012, 0.025, 0.24), ch=0.006)
    # anel escuro onde o bocal encaixa
    m.bloco(E, (MOTOR_X, MOTOR_Y, BOCAL_Z - 0.02), (BOCAL_W + 0.03, BOCAL_H + 0.03, 0.08), ch=0.03)
    # faixas laranja ao longo do chine (as "listras" da harpia), tira aplicada
    a = np.array([0.36, 0.1, -3.35])
    b = np.array([CHINE_W, 0.03, -1.1])
    dd = unit(b - a)
    nrm = unit(np.cross(dd, (0, 1, 0)))
    mid = (a + b) * 0.5
    _fuselagem(m, A, d=0.02, extra=[(nrm, mid + nrm * 0.036, 0.0), (-nrm, mid - nrm * 0.036, 0.0),
                                    ((0, 1, 0), (0, 0.4, 0), 0.0), ((0, -1, 0), (0, -0.12, 0), 0.0),
                                    ((-1, 0, 0), (0, 0, 0), 0.0),
                                    ((0, 0, -1), (0, 0, -3.4), 0.0), ((0, 0, 1), (0, 0, -1.1), 0.0)])
    # luz branca de formação no flanco do bico
    m.caixa("luz_branca", (0.8, 0.0, -1.6), (0.008, 0.012, 0.16), rot=rot_euler(y=-8))
    m.espelhar(ini)
    # ---------------- dorso: antena-lâmina, domo de satélite, antena de fio
    m.prisma(C, [(-0.04, 0.0), (0.2, 0.22), (0.2, 0.34), (-0.04, 0.32)], -0.014, 0.014,
             rot=rot_euler(z=90), c=(0, 0.6, 0.35), kb=0.01)
    m.prisma_n(E, (0, 0.58, 1.15), 8, 0.11, 0.025, ch=0.01)
    m.prisma_n(M, (0, 0.615, 1.15), 8, 0.075, 0.015, ch=0.01)
    m.cone(M, (0.18, 0.5, 1.6), (0.18, 0.88, 1.95), 0.014, 0.008)
    # ferrão central entre os bocais, com luz de cauda
    m.bloco(C, (0, 0.04, 2.75), (0.14, 0.13, 0.42), ch=0.04, cortes=[(unit((0, 1, 0.5)), (0, 0.14, 2.95))])
    m.prisma_n(E, (0, 0.02, 3.2), 6, 0.07, 0.05, ch=0.01, rot=rot_euler(x=90))
    m.prisma_n("luz_branca", (0, 0.02, 3.26), 6, 0.04, 0.02, rot=rot_euler(x=90))
    # faixa laranja no dorso, atrás do canopi
    m.bloco(A, (0, 0.635, -0.3), (0.18, 0.012, 0.045), ch=0.006)
    return Peca("corpo", m, (-1.25, -0.62, -5.0), (1.25, 1.05, 3.4), 0.0115,
                {"casco": 36000, "escuro": 13000, "acento": 1600, "metal": 4200, "vidro": 1600, "luz_branca": 200,
                 "luz_painel": 120, "luz_canhao": 60},
                suav=1, angulo=33)


# --- asa direita (enflechamento negativo; a esquerda é o espelho) -----------
ASA = [(1.0, -0.38), (3.06, -1.28), (3.3, -1.22), (3.3, -0.46), (1.0, 2.15)]
ASA_Y = 0.02
ANEDRO = -4.0


def _asa(m, campo, extra=(), subtrair=(), ini=None, d=0.0, k=0.0):
    m.entrar((1.0, ASA_Y, 0), rot_euler(z=ANEDRO))
    loc = [(x - 1.0, z) for (x, z) in ASA]
    if ini is None:
        m.caixa(campo, (1.2, 0, 0.4), (1.4, 0.3, 1.9), op=TEMP_INICIO)
    else:
        ini(m, campo)
    n = len(loc)
    for i in range(n):
        a, b = np.array(loc[i]), np.array(loc[(i + 1) % n])
        dd = b - a
        nn = np.array([dd[1], 0.0, -dd[0]])
        m.plano(campo, nn, (a[0], 0, a[1]), op=TEMP_INTERSECTAR)
    # espessura: 0,075 na raiz -> 0,03 na ponta (meia)
    m.plano(campo, (0.019, 1, 0), (0, 0.075 + d, 0), op=TEMP_INTERSECTAR)
    m.plano(campo, (0.015, -1, 0), (0, -0.06 - d, 0), op=TEMP_INTERSECTAR)
    # bordo de ataque em cunha (cima longo, baixo curto) e bordo de fuga
    le = unit(np.array(loc[1]) - np.array(loc[0]))
    nle = np.array([le[1], 0, -le[0]])
    if nle[2] > 0:
        nle = -nle
    m.plano(campo, unit(nle + np.array([0, 3.0, 0])), (loc[0][0], 0.0 + d, loc[0][1]), op=TEMP_INTERSECTAR)
    m.plano(campo, unit(nle + np.array([0, -2.0, 0])), (loc[0][0], 0.0 - d, loc[0][1]), op=TEMP_INTERSECTAR)
    te = unit(np.array(loc[4]) - np.array(loc[3]))
    nte = np.array([-te[1], 0, te[0]])
    if nte[2] < 0:
        nte = -nte
    m.plano(campo, unit(nte + np.array([0, 2.4, 0])), (loc[3][0], 0.0 + d, loc[3][1]), op=TEMP_INTERSECTAR)
    m.plano(campo, unit(nte + np.array([0, -2.4, 0])), (loc[3][0], 0.0 - d, loc[3][1]), op=TEMP_INTERSECTAR)
    for (nn, q) in extra:
        m.plano(campo, nn, q, op=TEMP_INTERSECTAR)
    for (c, meia, rot) in subtrair:
        m.caixa(campo, c, meia, rot=rot, op=TEMP_SUBTRAIR)
    m.sair()
    m.gravar(campo, k)


def _faixa_bf(x0, x1, prof, folga=0.0):
    """Caixa (local da asa) ao longo do bordo de fuga entre as envergaduras x0 e x1."""
    p4 = np.array(ASA[3]) - np.array([1.0, 0])
    p5 = np.array(ASA[4]) - np.array([1.0, 0])
    u = unit(p5 - p4)
    v = np.array([u[1], -u[0]])
    if v[1] > 0:
        v = -v

    def ponto(x):
        t = (x - p4[0]) / (p5[0] - p4[0])
        return p4 + (p5 - p4) * t
    a, b = ponto(x0), ponto(x1)
    meio = (a + b) * 0.5 + v * (prof * 0.5 - 0.05)
    L = np.linalg.norm(b - a)
    R = base((u[0], 0, u[1]), (0, 1, 0))
    return ((meio[0], 0, meio[1]), (L * 0.5 + folga, 0.3, prof * 0.5 + 0.05 + folga), R)


def harpia_asa():
    m = Duro(["casco", "escuro", "acento", "metal", "luz_nav", "luz_branca", "luz_canhao"])
    C, E, A, M = "casco", "escuro", "acento", "metal"
    folga = 0.012
    flap = _faixa_bf(1.25, 0.15, 0.42)
    ail = _faixa_bf(2.15, 1.35, 0.34)
    flap_f = _faixa_bf(1.25 + folga, 0.15 - folga, 0.42, folga)
    ail_f = _faixa_bf(2.15 + folga, 1.35 - folga, 0.34, folga)
    # asa interna (branca) até a faixa, faixa laranja e ponta escura
    _asa(m, C, extra=[((1, 0, 0), (1.63, 0, 0))], subtrair=[flap_f, ail_f])
    _asa(m, A, extra=[((-1, 0, 0), (1.63, 0, 0)), ((1, 0, 0), (1.85, 0, 0))], subtrair=[ail_f])
    _asa(m, E, extra=[((-1, 0, 0), (1.85, 0, 0))], subtrair=[ail_f])
    for (c, meia, rot) in (flap, ail):
        _asa(m, E, ini=lambda mm, cc, c=c, meia=meia, rot=rot: mm.caixa(cc, c, meia, rot=rot, op=TEMP_INICIO))
    m.entrar((1.0, ASA_Y, 0), rot_euler(z=ANEDRO))
    # placas de blindagem em relevo, vincos, grelha e parafusos
    for (pts, h) in (([(0.1, -0.2), (1.1, -0.62), (1.1, 0.18), (0.1, 1.3)], 0.088),
                     ([(1.15, -0.62), (1.55, -0.8), (1.55, -0.2), (1.15, 0.15)], 0.08)):
        m.prisma(C, pts, 0.0, h, kb=0.012, cortes=[((0.019, 1, 0), (0, h, 0))])
    m.sulco(C, (0.15, 0.085, -0.1), (1.3, 0.075, -0.1), (0, 1, 0), 0.018, 0.02)
    m.sulco(C, (0.6, 0.085, -0.5), (0.6, 0.085, 0.8), (0, 1, 0), 0.018, 0.02)
    m.grelha(C, (0.4, 0.09, 0.75), (1, 0, 0), (0, 0, 1), 5, 0.07, 0.36, 0.024, 0.02)
    m.parafusos(M, [(0.2, 0.088, -0.05), (0.2, 0.086, 1.0), (1.0, 0.07, -0.45), (1.0, 0.07, 0.05)], r=0.014, h=0.007)
    # carenagens dos atuadores sob a asa
    for xs in (0.35, 0.95, 1.7):
        t = xs / 2.3
        z_te = 2.15 + (-0.46 - 2.15) * t
        m.bloco(E, (xs, -0.07, z_te - 0.18), (0.04, 0.045, 0.32), ch=0.015)
    # pilone com dois mísseis lado a lado
    m.bloco(E, (1.05, -0.11, 0.25), (0.035, 0.06, 0.55), ch=0.015)
    m.bloco(E, (1.05, -0.17, 0.25), (0.13, 0.02, 0.5), ch=0.008)
    for dx in (-0.08, 0.08):
        cx = 1.05 + dx
        m.prisma_n(C, (cx, -0.24, 0.25), 8, 0.05, 0.62, ch=0.01, rot=rot_euler(x=90))
        m.cone(A, (cx, -0.24, -0.37), (cx, -0.24, -0.6), 0.05, 0.01)
        m.prisma_n(E, (cx, -0.24, -0.33), 8, 0.052, 0.012, ch=0.004, rot=rot_euler(x=90))
        for i in range(4):
            a = math.radians(45 + i * 90)
            dd = np.array([math.cos(a), math.sin(a), 0])
            m.regua(E, np.array([cx, -0.24, 0.7]) + dd * 0.06, np.array([cx, -0.24, 0.87]) + dd * 0.06,
                    tuple(dd), 0.012, 0.06, arred=0.004)
    m.sair()
    # ---------------- casulo da ponta com canhão pesado (seção hexagonal)
    px, py = 3.32, -0.2
    m.bloco(C, (px, py, -0.85), (0.13, 0.13, 0.95), ch=0.045,
            cortes=[(unit((0, 1, -0.2)), (0, py + 0.1, -1.6)), (unit((0, -1, -0.2)), (0, py - 0.1, -1.6)),
                    (unit((1, 0, 0.15)), (px + 0.1, 0, 0.0))])
    m.sulco(C, (px - 0.2, py + 0.2, -0.5), (px + 0.2, py - 0.2, -0.5), (0, 0, 1), 0.016, 0.04)
    m.bloco(A, (px + 0.12, py + 0.03, -0.3), (0.012, 0.05, 0.28), ch=0.006)
    m.prisma_n(E, (px, py, -1.85), 6, 0.085, 0.12, ch=0.02, rot=rot_euler(x=90))
    m.prisma_n(M, (px, py, -2.25), 6, 0.05, 0.32, ch=0.012, rot=rot_euler(x=90))
    for i in range(4):
        m.prisma_n(E, (px, py, -2.05 - i * 0.1), 6, 0.058, 0.014, ch=0.004, rot=rot_euler(x=90))
    # freio de boca com fendas e luz do canhão
    m.prisma_n(E, (px, py, -2.66), 6, 0.075, 0.09, ch=0.015, rot=rot_euler(x=90))
    m.cilindro(E, (px, py, -2.7), 0.2, 0.04, rot=rot_euler(x=90), op=SUBTRAIR)
    for s in (-1, 1):
        m.caixa(E, (px + s * 0.07, py, -2.66), (0.03, 0.022, 0.035), op=SUBTRAIR)
    m.prisma_n("luz_canhao", (px, py, -2.6), 6, 0.032, 0.03, rot=rot_euler(x=90))
    # luzes de navegação e estroboscópica
    m.bloco("luz_nav", (px + 0.13, py + 0.02, -0.75), (0.02, 0.025, 0.07), ch=0.008)
    m.bloco("luz_branca", (px, py + 0.02, 0.11), (0.03, 0.03, 0.012), ch=0.006)
    # aleta inferior da ponta (garra)
    m.prisma(E, [(0.0, -0.75), (0.0, -0.05), (0.26, 0.05), (0.26, -0.35)], -0.016, 0.016,
             rot=rot_euler(z=-70), c=(px + 0.02, py - 0.08, 0), kb=0.01, k=0.02)
    return Peca("asa_d", m, (0.8, -0.6, -2.95), (3.62, 0.3, 2.4), 0.009,
                {"casco": 15000, "escuro": 6000, "acento": 1600, "metal": 2400, "luz_nav": 100, "luz_branca": 60,
                 "luz_canhao": 60}, espelho="asa_e", suav=1, angulo=33)


# --- bocal retangular vetorado (direito; o esquerdo é o espelho) ------------
def harpia_bocal():
    m = Duro(["metal", "escuro", "luz_motor"])
    M, E = "metal", "escuro"
    mx, my = MOTOR_X, MOTOR_Y
    z0, z1 = BOCAL_Z, SAIDA_Z
    W, H = BOCAL_W, BOCAL_H
    # carcaça: paredes laterais grossas
    for s in (-1, 1):
        m.bloco(E, (mx + s * (W - 0.03), my, (z0 + z1) * 0.5), (0.03, H, (z1 - z0) * 0.5), ch=0.01,
                cortes=[(unit((s * 0.2, 0, 1)), (mx + s * W, 0, z1))])
    # pétalas de cima e de baixo (convergentes), em escamas de duas camadas
    for t in (-1, 1):
        for i in range(5):
            x = mx + (i - 2) * (W - 0.05) * 0.4
            R = rot_euler(x=t * 11.0)
            m.bloco(M, (x, my + t * (H - 0.03), (z0 + z1) * 0.5 + 0.02), (W * 0.2 - 0.004, 0.016, (z1 - z0) * 0.5),
                    ch=0.006, rot=R)
            if i < 4:
                m.bloco(E, (x + (W - 0.05) * 0.2, my + t * (H - 0.045), (z0 + z1) * 0.5), (0.02, 0.012, (z1 - z0) * 0.45),
                        ch=0.004, rot=R)
        # atuadores das pétalas
        for s in (-1, 1):
            m.haste(M, (mx + s * 0.18, my + t * (H + 0.02), z0 + 0.04), (mx + s * 0.18, my + t * (H - 0.01), z1 - 0.06), 0.014)
    # forro interno escuro e palhetas guia
    m.caixa(E, (mx, my, z0 + 0.12), (W - 0.05, H - 0.04, 0.12), op=TEMP_INICIO)
    m.caixa(E, (mx, my, z0 + 0.14), (W - 0.08, H - 0.07, 0.2), op=TEMP_SUBTRAIR)
    m.gravar(E)
    for i in range(5):
        m.bloco(E, (mx + (i - 2) * 0.1, my, z0 + 0.05), (0.008, H - 0.07, 0.04), ch=0.003, rot=rot_euler(y=12))
    # corpo central (cunha) e face quente da turbina
    m.bloco(M, (mx, my, z0 + 0.02), (W - 0.12, 0.05, 0.07), ch=0.02,
            cortes=[(unit((0, 1, 0.6)), (mx, my + 0.03, z0 + 0.06)), (unit((0, -1, 0.6)), (mx, my - 0.03, z0 + 0.06))])
    m.caixa("luz_motor", (mx, my, z0 - 0.03), (W - 0.07, H - 0.06, 0.012))
    m.bloco("luz_motor", (mx, my, z0 + 0.09), (W - 0.13, 0.01, 0.01), ch=0.003)
    return Peca("bocal_d", m, (mx - W - 0.06, my - H - 0.08, z0 - 0.1), (mx + W + 0.06, my + H + 0.08, z1 + 0.06), 0.0055,
                {"metal": 5200, "escuro": 3600, "luz_motor": 300}, espelho="bocal_e", suav=1, angulo=35, h_conv=0.012)


# --- deriva (aberta para fora) e garra ventral --------------------------------
def _lamina(m, c, R, pts, esp, faixas, campos_extra=(), luz=None):
    """Superfície vertical: planta pts (x = altura, z), espessura esp,
    faixas = [(campo, x0, x1)] ao longo da altura."""
    n = len(pts)
    a0 = np.array(pts[0])
    a1 = np.array(pts[1])
    le = unit(a1 - a0)
    nle = np.array([le[1], 0, -le[0]])
    if nle[2] > 0:
        nle = -nle
    cortes = [(unit((-0.02, 1, 0)), (0, esp, 0)), (unit((-0.02, -1, 0)), (0, -esp, 0)),
              (unit(nle + np.array([0, 2.6, 0])), (a0[0], 0, a0[1])), (unit(nle + np.array([0, -2.6, 0])), (a0[0], 0, a0[1]))]
    for campo, x0, x1 in faixas:
        m.entrar(c, R)
        xs = [p[0] for p in pts]
        zs = [p[1] for p in pts]
        m.caixa(campo, ((min(xs) + max(xs)) * 0.5, 0, (min(zs) + max(zs)) * 0.5),
                ((max(xs) - min(xs)) * 0.5 + 0.1, 0.2, (max(zs) - min(zs)) * 0.5 + 0.1), op=TEMP_INICIO)
        for i in range(n):
            a, b = np.array(pts[i]), np.array(pts[(i + 1) % n])
            dd = b - a
            nn = np.array([dd[1], 0.0, -dd[0]])
            m.plano(campo, nn, (a[0], 0, a[1]), op=TEMP_INTERSECTAR)
        for (nn, q) in cortes:
            m.plano(campo, nn, q, op=TEMP_INTERSECTAR)
        if x0 is not None:
            m.plano(campo, (-1, 0, 0), (x0, 0, 0), op=TEMP_INTERSECTAR)
        if x1 is not None:
            m.plano(campo, (1, 0, 0), (x1, 0, 0), op=TEMP_INTERSECTAR)
        m.sair()
        m.gravar(campo)


def harpia_deriva():
    m = Duro(["casco", "escuro", "acento", "luz_branca"])
    C, E, A = "casco", "escuro", "acento"
    R = rot_euler(z=72)          # X local = altura (aberta 18° para fora)
    c = (0.8, 0.36, 0)
    pts = [(0.0, 1.05), (1.18, 2.28), (1.18, 2.72), (0.0, 3.05)]
    _lamina(m, c, R, pts, 0.036, [(C, None, 0.95), (A, 0.95, 1.05), (E, 1.05, None)])
    m.entrar(c, R)
    # leme escuro (recorte no bordo de fuga)
    m.caixa(C, (0.5, 0, 2.86), (0.36, 0.1, 0.012), op=SUBTRAIR)
    m.bloco(E, (0.5, 0, 2.95), (0.36, 0.03, 0.08), ch=0.008, cortes=[((0, 0, 1), (0, 0, 2.98))])
    m.sulco(C, (0.1, 0.037, 1.6), (0.85, 0.037, 2.3), (0, 1, 0), 0.016, 0.018)
    m.sulco(C, (0.1, -0.037, 1.6), (0.85, -0.037, 2.3), (0, -1, 0), 0.016, 0.018)
    m.caixa("luz_branca", (1.2, 0, 2.6), (0.012, 0.016, 0.06))
    m.bloco(E, (0.02, 0, 2.0), (0.06, 0.06, 0.9), ch=0.025)
    m.sair()
    return Peca("deriva_d", m, (0.3, 0.2, 0.9), (1.4, 1.5, 3.2), 0.0065,
                {"casco": 2800, "escuro": 1500, "acento": 500, "luz_branca": 40}, espelho="deriva_e",
                suav=1, angulo=33, h_conv=0.015)


def harpia_garra():
    m = Duro(["casco", "escuro", "acento"])
    C, E, A = "casco", "escuro", "acento"
    R = rot_euler(z=-58)          # X local = para baixo e para fora
    c = (0.86, -0.4, 0)
    pts = [(0.0, 1.45), (0.62, 2.3), (0.62, 2.62), (0.0, 2.95)]
    _lamina(m, c, R, pts, 0.03, [(E, None, 0.5), (A, 0.5, None)])
    m.entrar(c, R)
    m.bloco(C, (0.02, 0, 2.2), (0.06, 0.05, 0.72), ch=0.02)
    m.sair()
    return Peca("garra_d", m, (0.6, -1.0, 1.3), (1.55, -0.2, 3.1), 0.0065,
                {"casco": 600, "escuro": 1300, "acento": 300}, espelho="garra_e", suav=1, angulo=33, h_conv=0.015)


def harpia_canard():
    m = Duro(["casco", "escuro", "acento"])
    C, E, A = "casco", "escuro", "acento"
    m.entrar((0.4, -0.02, 0), rot_euler(z=6))
    pts = [(0.0, -2.95), (0.95, -2.3), (0.95, -2.12), (0.0, -1.75)]
    cortes = [(unit((0.02, 1, 0)), (0, 0.028, 0)), (unit((0.02, -1, 0)), (0, -0.024, 0)),
              (unit((0.565, 3.0, -0.825)), (0, 0, -2.95)), (unit((0.565, -3.0, -0.825)), (0, 0, -2.95))]
    m.prisma(E, pts, -0.05, 0.05, kb=0.006, cortes=cortes + [((1, 0, 0), (0.76, 0, 0))])
    m.prisma(A, pts, -0.05, 0.05, kb=0.006, cortes=cortes + [((-1, 0, 0), (0.76, 0, 0))])
    m.bloco(C, (0.3, 0, -2.3), (0.08, 0.045, 0.34), ch=0.02)
    m.sair()
    return Peca("canard_d", m, (0.3, -0.15, -3.1), (1.45, 0.25, -1.6), 0.006,
                {"casco": 400, "escuro": 900, "acento": 300}, espelho="canard_e", suav=1, angulo=33, h_conv=0.012)


# =============================================================================
#  CABINE DA HARPIA (vista em primeira pessoa). Metros; origem nos olhos do
#  piloto, olhando para -Z, +X à direita.
#  Canopi BLINDADO: para-brisa pentagonal entre dois pilares grossos que se
#  inclinam para dentro, sobrancelha em V (sobe dos pilares até a espinha do
#  teto, no alto da tela) e janelas de teto dos dois lados da espinha. Painel
#  ALTO sob uma capota funda de borda em V: três telas numa face larga
#  (sistemas, radar grande, velocidade), duas telas baixas nas abas (status e
#  navegação), placa do emblema e chaves sob o radar; consoles laterais com
#  manche (direita) e manete (esquerda) mais robustos que os da X-1.
#  Telas, vidro e emblema entram no jogo (ModelosHarpia) nos referenciais que
#  hcab_referenciais() imprime.
# =============================================================================
H_CAMPOS = nv.CAB_CAMPOS
H_RX90 = nv._CAB_RX90
H_UP = np.array([0.0, 1.0, 0.0])
# pilares (direito; o esquerdo é o espelho): do pé até a sobrancelha
H_PILAR = [(0.66, -0.13, -0.70), (0.6, 0.08, -0.65), (0.5, 0.29, -0.585)]
# sobrancelha em V: do topo do pilar ao ápice (centro, no alto)
H_SOBR = [(0.5, 0.29, -0.585), (0.25, 0.345, -0.575), (0.0, 0.4, -0.565)]
# espinha do teto: do ápice para trás
H_ESPINHA = [(0.0, 0.4, -0.565), (0.0, 0.5, -0.3), (0.0, 0.52, 0.1)]
# trilho lateral do teto e soleira
H_TRILHO = [(0.5, 0.29, -0.585), (0.6, 0.33, -0.25), (0.6, 0.34, 0.15)]
H_SOLEIRA = [(0.66, -0.13, -0.70), (0.74, -0.15, -0.35), (0.76, -0.15, 0.15)]
# borda de baixo do para-brisa (some atrás da capota)
H_BASE_VIDRO = [(0.66, -0.13, -0.70), (0.4, -0.19, -0.82), (0.0, -0.2, -0.86)]
# capota do painel: borda em V vista de cima (x, z) e altura da borda
H_CAP_Y = -0.165
H_CAP = [(0.0, -0.585), (0.3, -0.62), (0.56, -0.585), (0.68, -0.5)]
H_CAP_PROF = 0.12        # quanto a capota avança sobre a face
H_FACE_TAU = 22.0        # inclinação da face principal (topo afastado)
H_FACE_Y0 = -0.2         # topo da face (sob a capota)
H_FACE_Z = -0.6          # face principal (no centro)
H_ABA_ANG = 36.0         # abas laterais giradas para o piloto
H_MANCHE = (0.42, -0.44, -0.33)
H_MANETE = (-0.44, -0.43, -0.32)
H_CONSOLE_Y = -0.44
H_X_LADO = 0.8
H_TELA_W = 0.006


def _h_face():
    """Referencial da face principal: origem no meio da borda de cima,
    X para a direita, Y subindo pela face, Z saindo para o piloto."""
    t = math.radians(H_FACE_TAU)
    Z = np.array([0.0, math.sin(t), math.cos(t)])
    X = np.array([1.0, 0.0, 0.0])
    Y = np.cross(Z, X)
    O = np.array([0.0, H_FACE_Y0, H_FACE_Z])
    return O, np.stack([X, Y, Z], axis=1)


def _h_aba(s):
    """Aba lateral do painel (s = 1 direita): girada H_ABA_ANG para o piloto e
    mais deitada; origem no meio da borda de cima."""
    t = math.radians(H_FACE_TAU + 10.0)
    g = math.radians(H_ABA_ANG) * s
    Ry = np.array([[math.cos(g), 0, -math.sin(g)], [0, 1, 0], [math.sin(g), 0, math.cos(g)]])
    Z0 = np.array([0.0, math.sin(t), math.cos(t)])
    X0 = np.array([1.0, 0.0, 0.0])
    Z = Ry @ Z0
    X = Ry @ X0
    Y = np.cross(Z, X)
    O = np.array([s * 0.48, H_FACE_Y0 - 0.012, H_FACE_Z + 0.13])
    return O, np.stack([X, Y, Z], axis=1)


# telas: (face "c" ou aba "d"/"e", centro (u, v), tamanho (l, a))
H_TELAS = {"tela_cen": ("c", (0.0, -0.105), (0.17, 0.17)),
           "tela_esq": ("c", (-0.245, -0.09), (0.21, 0.15)),
           "tela_dir": ("c", (0.245, -0.09), (0.21, 0.15)),
           "tela_sis": ("e", (0.02, -0.085), (0.165, 0.125)),
           "tela_nav": ("d", (-0.02, -0.085), (0.165, 0.125))}
H_EMBLEMA = ("c", (0.0, -0.243), 0.07)


def _h_ref(face):
    if face == "c":
        return _h_face()
    return _h_aba(1 if face == "d" else -1)


def hcab_referenciais(imprimir=False):
    out = {}
    for nome, (face, (u, v), tam) in H_TELAS.items():
        O, R = _h_ref(face)
        out[nome] = (O + R @ np.array([u, v, H_TELA_W]), nv._cab_euler(R), tam)
    B, n, R = _h_distintivo()
    out["emblema"] = (B + n * 0.0072, (math.degrees(math.asin(-n[1])), 0.0, 0.0), (0.066, 0.066))
    out["alerta"] = (np.array([0.0, H_CAP_Y - 0.012, H_CAP[0][1] + 0.003]), (0.0, 0.0, 0.0), (0.2, 0.007))
    if imprimir:
        for k, (p, r, t) in out.items():
            print('    "%s": [Vector3(%.4f, %.4f, %.4f), Vector3(%.2f, %.2f, 0), Vector2(%.3f, %.3f)],'
                  % (k, p[0], p[1], p[2], r[0], r[1], t[0], t[1]))
    return out


def hcab_coluna():
    """Pilar direito (o esquerdo é o espelho): perfil grosso em dois lances
    inclinados para dentro, cantoneira pesada com a sobrancelha, pé blindado
    com lâmpada e alça."""
    m = Duro(H_CAMPOS)
    S, M, Bo = "estrutura", "metal", "borracha"
    nv._cab_polilinha(m, S, H_PILAR, 0.085, 0.1, 0.016)
    p3 = np.array(H_PILAR[-1])
    bis = unit(unit(p3 - np.array(H_PILAR[-2])) + unit(np.array(H_SOBR[1]) - p3))
    Rg = nv._cab_ancora(p3, bis)
    m.bloco(S, p3 - Rg[:, 1] * 0.006, (0.085, 0.06, 0.06), ch=0.016, rot=Rg)
    m.entrar(p3 - Rg[:, 1] * 0.006, Rg)
    for x in (-0.06, 0.06):
        m.prisma_n(M, (x, 0.0605, 0.0), 6, 0.005, 0.002, ch=0.0008)
    m.caixa(S, (0.0, 0.06, 0.0), (0.035, 0.004, 0.01), op=SUBTRAIR)
    m.caixa("luz_ambar", (0.0, 0.0575, 0.0), (0.032, 0.0015, 0.007))
    m.sair()
    p0 = np.array(H_PILAR[0])
    dpil = unit(np.array(H_PILAR[1]) - p0)
    Rp = nv._cab_ancora(p0, dpil)
    c = p0 - dpil * 0.055 - Rp[:, 1] * 0.016
    m.bloco(S, c, (0.12, 0.075, 0.065), ch=0.02, rot=Rp)
    m.entrar(c, Rp)
    for x in (-0.09, 0.0):
        for z in (-0.04, 0.04):
            m.prisma_n(M, (x, 0.0755, z), 6, 0.005, 0.002, ch=0.0008)
    m.caixa(S, (-0.045, 0.075, 0.0), (0.03, 0.004, 0.014), op=SUBTRAIR)
    m.caixa("luz_vermelha", (-0.045, 0.0725, 0.0), (0.027, 0.0015, 0.01))
    m.sair()
    q0 = np.array(H_PILAR[1])
    q1 = np.array(H_PILAR[2])
    dd = unit(q1 - q0)
    nrm = nv._cab_ancora((q0 + q1) * 0.5, dd)[:, 1]
    pa = q0 + dd * 0.05 + nrm * 0.05
    pb = q0 + dd * 0.17 + nrm * 0.05
    for p in (pa, pb):
        m.viga(M, p, p + nrm * 0.034, 0.016, 0.014, normal=tuple(dd), ch=0.003)
    m.viga(Bo, pa + nrm * 0.034 - dd * 0.008, pb + nrm * 0.034 + dd * 0.008, 0.02, 0.018, normal=tuple(nrm), ch=0.004)
    return Peca("coluna_d", m, (0.38, -0.36, -0.86), (0.86, 0.42, -0.45), 0.003,
                {"estrutura": 3800, "metal": 900, "borracha": 150, "acento": 400, "luz_ambar": 30,
                 "luz_vermelha": 30}, espelho="coluna_e", suav=0, angulo=30, h_conv=0.005)


def hcab_arco():
    """Sobrancelha em V (dois lances que sobem até o ápice), cantoneira do
    ápice com luz branca e a espinha do teto, com canaleta e filete laranja."""
    m = Duro(H_CAMPOS)
    S, M = "estrutura", "metal"
    for s in (-1, 1):
        nv._cab_polilinha(m, S, H_SOBR, 0.07, 0.085, 0.014, s=s)
    nv._cab_polilinha(m, S, H_ESPINHA, 0.06, 0.075, 0.012)
    ap = np.array(H_SOBR[-1])
    Ra = nv._cab_ancora(ap, np.array([1.0, 0.0, 0.0]))
    m.bloco(S, ap - Ra[:, 1] * 0.006, (0.075, 0.05, 0.055), ch=0.016, rot=Ra)
    m.entrar(ap - Ra[:, 1] * 0.006, Ra)
    m.caixa(S, (0.0, 0.05, 0.0), (0.04, 0.004, 0.012), op=SUBTRAIR)
    m.caixa("luz_branca", (0.0, 0.0475, 0.0), (0.037, 0.0015, 0.009))
    for x in (-0.055, 0.055):
        m.prisma_n(M, (x, 0.0505, 0.0), 6, 0.0045, 0.0018, ch=0.0008)
    m.sair()
    # distintivo pendurado sob o ápice: placa octogonal (aro laranja) com o
    # emblema da TEG, presa à cantoneira por uma haste curta
    B, n, R = _h_distintivo()
    m.viga(S, B + n * 0.002, ap - Ra[:, 1] * 0.03, 0.03, 0.022, normal=tuple(n), ch=0.006)
    m.prisma_n("acento", B, 8, 0.047, 0.0045, ch=0.0018, rot=R)
    m.prisma_n("painel_claro", B + n * 0.002, 8, 0.0415, 0.0045, ch=0.0018, rot=R)
    m.entrar(B, R)
    for a_ in range(4):
        ang = math.radians(a_ * 90 + 45)
        m.prisma_n(M, (math.cos(ang) * 0.036, 0.0068, math.sin(ang) * 0.036), 6, 0.0032, 0.0014, ch=0.0006)
    m.sair()
    return Peca("arco", m, (-0.62, 0.2, -0.7), (0.62, 0.6, 0.2), 0.003,
                {"estrutura": 2600, "acento": 450, "metal": 500, "luz_branca": 30, "painel_claro": 300},
                suav=0, angulo=30, h_conv=0.005)


def _h_distintivo():
    """Centro, normal (para os olhos) e base (Y = normal) do distintivo."""
    B = np.array([0.0, 0.322, -0.578])
    n = unit(-B)
    return B, n, base(np.array([1.0, 0.0, 0.0]), n)


def hcab_banheira():
    """Lado direito (o esquerdo é o espelho): soleira, trilho do teto, base
    do para-brisa e parede lateral com nervuras e caixa de cabos."""
    m = Duro(H_CAMPOS)
    S, P, A = "estrutura", "painel", "acento"
    nv._cab_polilinha(m, S, H_SOLEIRA, 0.07, 0.08, 0.014, parafusos=0)
    nv._cab_polilinha(m, S, H_TRILHO, 0.06, 0.075, 0.012, frisos=False)
    nv._cab_polilinha(m, S, H_BASE_VIDRO, 0.05, 0.06, 0.01, frisos=False)
    x = H_X_LADO
    m.bloco(P, (x + 0.02, -0.36, -0.2), (0.02, 0.2, 0.5), ch=0.008)
    for y in (-0.24, -0.46):
        m.viga(S, (x, y, -0.62), (x, y, 0.28), 0.03, 0.022, normal=(-1, 0, 0), ch=0.006)
    for z in (-0.5, -0.18, 0.12):
        m.viga(S, (x, -0.17, z), (x, -0.58, z), 0.035, 0.02, normal=(-1, 0, 0), ch=0.006)
    m.bloco(P, (x - 0.01, -0.35, -0.34), (0.03, 0.05, 0.12), ch=0.01)
    m.bloco(A, (x - 0.04, -0.33, -0.34), (0.004, 0.012, 0.1), ch=0.002)
    return Peca("banheira_d", m, (-0.01, -0.66, -0.95), (0.9, 0.42, 0.32), 0.005,
                {"estrutura": 1900, "painel": 500, "acento": 120}, espelho="banheira_e", suav=0, angulo=30,
                h_conv=0.006)


def hcab_painel():
    """Painel alto: capota funda de borda em V (filete laranja e a fenda da
    luz de alerta), face principal larga com três telas, abas laterais com
    as telas baixas, placa do emblema e fileira de chaves protegidas."""
    m = Duro(H_CAMPOS)
    P, P2, A, M, B = "painel", "painel_claro", "acento", "metal", "branco"
    O, R = _h_face()
    # ---- corpo da face principal (convexo) ----
    face = (R[:, 2], O)
    nv._cab_convexo(m, P, [face, ((0, 1.0, 0), (0, H_FACE_Y0 + 0.005, 0)), ((0, -1.0, 0), (0, -0.72, 0)),
                           ((0, 0, -1.0), (0, 0, -0.95)), ((1, 0, 0), (0.42, 0, 0)), ((-1, 0, 0), (-0.42, 0, 0))],
                    (0, -0.45, -0.75), (0.45, 0.3, 0.25))
    # ---- abas laterais ----
    for s in (-1, 1):
        Oa, Ra = _h_aba(s)
        nv._cab_convexo(m, P, [(Ra[:, 2], Oa), ((0, 1.0, 0), (0, Oa[1] + 0.005, 0)), ((0, -1.0, 0), (0, -0.72, 0)),
                               ((s, 0, 0), (s * H_X_LADO, 0, 0)), ((-s * 0.9, 0, -0.43), (s * 0.4, 0, -0.62)),
                               ((0, 0, -1.0), (0, 0, -0.95))],
                        (s * 0.6, -0.45, -0.6), (0.25, 0.3, 0.35))
    # ---- capota em V: tampo, borda saliente (chanfrada) e laterais ----
    cap = [(-x, z) for (x, z) in reversed(H_CAP[1:])] + H_CAP
    for i in range(len(cap) - 1):
        a = np.array([cap[i][0], H_CAP_Y, cap[i][1]])
        b = np.array([cap[i + 1][0], H_CAP_Y, cap[i + 1][1]])
        X = unit(b - a)
        nh = np.array([-X[2], 0.0, X[0]])
        if nh[2] < 0:
            nh = -nh
        mid = (a + b) * 0.5
        L = float(np.linalg.norm(b - a))
        Rs = np.stack([X, H_UP, nh], axis=1)
        al = math.radians(20.0)
        tampo = (H_UP * math.cos(al) - nh * math.sin(al), a)
        frente = (nh, a)
        baixo = ((0, -1.0, 0), a - H_UP * 0.035)
        # meia-esquadria com os lances vizinhos
        pts_lim = []
        if i > 0:
            ant = unit(b - a) + unit(a - np.array([cap[i - 1][0], H_CAP_Y, cap[i - 1][1]]))
            pts_lim.append((-unit(np.array([ant[0], 0, ant[2]])), a))
        else:
            pts_lim.append(((-1.0, 0.0, 0.0), (-H_X_LADO, 0, 0)))
        if i < len(cap) - 2:
            prox = unit(np.array([cap[i + 2][0], H_CAP_Y, cap[i + 2][1]]) - b) + unit(b - a)
            pts_lim.append((unit(np.array([prox[0], 0, prox[2]])), b))
        else:
            pts_lim.append(((1.0, 0.0, 0.0), (H_X_LADO, 0, 0)))
        nv._cab_convexo(m, P, [frente, tampo, baixo, (-nh, a - nh * H_CAP_PROF - nh * 0.08)] + pts_lim +
                        [nv._cab_chanfro(frente, tampo, 0.006), nv._cab_chanfro(frente, baixo, 0.004)],
                        mid - nh * 0.08, (L * 0.5 + 0.1, 0.08, 0.16), rot=Rs)
        m.entrar(mid, Rs)
        if i in (2, 3):   # os dois lances do V no centro: fenda da luz de alerta
            m.caixa(P, (0, -0.0175, 0.0), (L * 0.5 - 0.03, 0.0045, 0.005), op=SUBTRAIR)
        else:
            m.bloco(A, (0, -0.0175, 0.0007), (L * 0.5 - 0.01, 0.0032, 0.0015), ch=0.0008)
        m.sair()
    # ---- detalhes na face principal ----
    m.entrar(O, R)
    for nome, (fc, (u, v), (w_, h_)) in H_TELAS.items():
        if fc != "c":
            continue
        cen = nome == "tela_cen"
        nv._cab_moldura_tela(m, u, v, w_, h_, 3 if cen else 4, 0 if cen else 5)
    # botões de alcance ao lado do radar
    (_, (u, v), (w_, h_)) = H_TELAS["tela_cen"]
    for s in (-1, 1):
        nv._cab_botao(m, M, (s * 0.12, v - h_ * 0.5 + 0.01), 0.008, 0.01, "luz_azul" if s < 0 else "luz_verde")
    (_, (u, ve), tam) = H_EMBLEMA
    # fileira de chaves protegidas dos dois lados do emblema
    for s in (-1, 1):
        for j in range(3):
            cor = ["luz_verde", "luz_ambar", "luz_vermelha"][j] if s > 0 else ["luz_verde", "luz_verde", "luz_ambar"][j]
            nv._cab_chave(m, (s * (0.075 + j * 0.032), ve + 0.005, 0.0), cor)
        # fileira de lâmpadas sob as telas laterais
        (_, (u2, v2), (w2, h2)) = H_TELAS["tela_dir" if s > 0 else "tela_esq"]
        yb = v2 - h2 * 0.5 - 0.034
        for j, c in enumerate(["luz_verde", P2, "luz_ambar", "luz_azul", P2, "luz_verde"]):
            x = u2 + (j - 2.5) * 0.031
            m.bloco(P2, (x, yb, 0.0025), (0.012, 0.0055, 0.0035), ch=0.0012)
            m.caixa(c, (x, yb, 0.0062), (0.0095, 0.0034, 0.0008))
        m.grelha(P, (u2, yb - 0.038, 0.0), (1, 0, 0), (0, 1, 0), 3, 0.011, w2 * 0.8, 0.0045, 0.006)
    m.sulco(P, (-0.42, -0.36, 0.0), (0.42, -0.36, 0.0), (0, 0, 1), largura=0.005, prof=0.004)
    m.sair()
    # ---- detalhes nas abas ----
    for s in (-1, 1):
        Oa, Ra = _h_aba(s)
        m.entrar(Oa, Ra)
        nome = "tela_nav" if s > 0 else "tela_sis"
        (_, (u, v), (w_, h_)) = H_TELAS[nome]
        nv._cab_moldura_tela(m, u, v, w_, h_, 3, 4)
        yb = v - h_ * 0.5 - 0.034
        nv._cab_botao(m, M, (u - 0.05, yb), 0.0085, 0.011, "luz_ambar")
        nv._cab_botao(m, M, (u - 0.015, yb), 0.0085, 0.011, "luz_verde")
        nv._cab_chave(m, (u + 0.04, yb - 0.002), "luz_vermelha")
        m.bloco(P2, (u, v + h_ * 0.5 + 0.03, 0.002), (0.07, 0.012, 0.004), ch=0.0015)
        m.grelha(P2, (u, v + h_ * 0.5 + 0.03, 0.006), (1, 0, 0), (0, 1, 0), 2, 0.01, 0.12, 0.0045, 0.005)
        m.sair()
    hcab_referenciais(imprimir=True)
    return Peca("painel", m, (-0.84, -0.74, -0.98), (0.84, -0.1, -0.2), 0.003,
                {"painel": 15000, "painel_claro": 6000, "acento": 900, "metal": 2600, "branco": 300,
                 "luz_verde": 160, "luz_ambar": 120, "luz_azul": 80, "luz_vermelha": 80},
                suav=0, angulo=30, h_conv=0.004)


def hcab_console(s):
    """Console lateral (s = 1 direita, base do manche; s = -1 esquerda,
    trilho da manete): tampo chanfrado, teclado e botões."""
    m = Duro(H_CAMPOS)
    P, P2, A, M, Bo = "painel", "painel_claro", "acento", "metal", "borracha"
    y0 = H_CONSOLE_Y
    xi, xo = 0.36 * s, (H_X_LADO + 0.01) * s
    cx = (xi + xo) * 0.5
    hw = abs(xo - xi) * 0.5
    m.bloco(P, (cx, y0 - 0.13, -0.1), (hw, 0.13, 0.46), ch=0.014,
            cortes=[((-s * 0.7071, 0.7071, 0.0), (-s * hw + s * 0.025, 0.13, 0.0))])
    m.bloco(A, (xi + s * 0.01, y0 - 0.035, -0.1), (0.003, 0.005, 0.44), ch=0.001)
    m.sulco(P, (cx, y0, -0.55), (cx, y0, 0.34), (0, 1, 0), largura=0.004, prof=0.003)
    piv = np.array(H_MANCHE if s > 0 else H_MANETE) * np.array([1, 0, 1.0]) + np.array([0, y0, 0])
    if s > 0:
        m.bloco(P2, piv + np.array([0, 0.003, 0]), (0.058, 0.007, 0.062), ch=0.003)
        for j in range(4):
            m.prisma_n(Bo, piv + np.array([0, 0.01 + j * 0.006, 0]), 8, 0.04 - j * 0.007, 0.003, ch=0.0015)
    else:
        m.bloco(P2, piv + np.array([0, 0.003, 0]), (0.04, 0.007, 0.11), ch=0.003)
        m.caixa(P2, piv + np.array([0, 0.007, 0]), (0.009, 0.01, 0.095), op=SUBTRAIR)
        for x in (-0.02, 0.02):
            m.bloco(M, piv + np.array([x, 0.011, 0]), (0.003, 0.0015, 0.1), ch=0.0008)
        for j in range(6):
            m.bloco(B_ := "branco", piv + np.array([0.03 * -s, 0.0105, -0.08 + j * 0.032]), (0.006, 0.0008, 0.0012))
    kz = piv[2] + 0.14
    for i in range(2):
        for j in range(4):
            p = np.array([piv[0] + (j - 1.5) * 0.026 * s, y0 + 0.003, kz + i * 0.026])
            m.bloco(P2, p, (0.0095, 0.004, 0.0095), ch=0.0015)
            m.caixa(M if (i + j) % 3 else "luz_ambar", p + np.array([0, 0.0042, 0]), (0.007, 0.0008, 0.007))
    for j, cor in enumerate(["luz_verde", "luz_ambar", "luz_azul"]):
        p = np.array([piv[0] + 0.07 * s, y0 + 0.004, piv[2] - 0.07 + j * 0.032])
        m.prisma_n(M, p, 8, 0.009, 0.006, ch=0.0015)
        m.caixa(cor, p + np.array([0, 0.0062, 0.004]), (0.0012, 0.0006, 0.003))
    m.grelha(P, (cx, y0, piv[2] - 0.15), (1, 0, 0), (0, 0, 1), 5, 0.012, 0.24, 0.0045, 0.006)
    nome = "console_d" if s > 0 else "console_e"
    lo = (min(xi, xo) - 0.03, y0 - 0.28, -0.6)
    hi = (max(xi, xo) + 0.03, y0 + 0.04, 0.4)
    return Peca(nome, m, lo, hi, 0.0035,
                {"painel": 2400, "painel_claro": 1100, "acento": 120, "metal": 700, "borracha": 500, "branco": 40,
                 "luz_verde": 40, "luz_ambar": 60, "luz_azul": 30},
                suav=0, angulo=30, h_conv=0.004)


def hcab_manche():
    """Manche pesado (HOTAS): haste octogonal com fole, empunhadura larga e
    facetada com guarda de dedos, cabeça com chapéus e gatilho duplo."""
    m = Duro(H_CAMPOS)
    P, P2, A, M, Bo = "painel", "painel_claro", "acento", "metal", "borracha"
    m.prisma_n(M, (0, 0.035, 0), 8, 0.012, 0.035, ch=0.002)
    m.prisma_n(P2, (0, 0.068, 0), 8, 0.02, 0.007, ch=0.002)
    m.entrar((0, 0.072, 0), rot_euler(x=-10))
    m.bloco(Bo, (0, 0.05, 0.0), (0.023, 0.05, 0.028), ch=0.008,
            cortes=[(unit((0, 0.25, -1)), (0, 0.05, -0.019)), (unit((0, -0.3, 1)), (0, -0.05, 0.024))])
    for y in (0.02, 0.04, 0.06):
        m.caixa(Bo, (0, y, -0.028), (0.026, 0.0035, 0.0045), op=SUBTRAIR)
    m.bloco(P, (0.0, 0.01, -0.035), (0.026, 0.006, 0.012), ch=0.002)
    m.bloco(P, (0, 0.112, -0.004), (0.026, 0.015, 0.033), ch=0.007)
    m.bloco(A, (0, 0.096, -0.003), (0.0245, 0.003, 0.0305), ch=0.001)
    m.prisma_n(M, (-0.01, 0.1275, -0.014), 6, 0.0055, 0.0035, ch=0.001)
    m.prisma_n(M, (0.01, 0.1275, -0.014), 6, 0.0045, 0.003, ch=0.001)
    m.prisma_n("luz_vermelha", (0.0, 0.1275, 0.008), 8, 0.0048, 0.0028, ch=0.0008)
    for dy in (0.068, 0.054):
        m.bloco(M, (0, dy, -0.035), (0.008, 0.006, 0.0045), ch=0.0015, rot=rot_euler(x=15))
    m.sair()
    return Peca("manche", m, (-0.07, -0.01, -0.08), (0.07, 0.22, 0.07), 0.0016,
                {"painel": 1000, "painel_claro": 500, "metal": 900, "borracha": 1700, "acento": 150,
                 "luz_vermelha": 40}, origem=H_MANCHE, suav=0, angulo=30, h_conv=0.003)


def hcab_manete():
    """Manete dupla (dois punhos lado a lado, um por motor) com botões."""
    m = Duro(H_CAMPOS)
    P, P2, A, M = "painel", "painel_claro", "acento", "metal"
    m.prisma_n(M, (0, 0, 0), 8, 0.013, 0.03, ch=0.002, rot=rot_euler(z=90))
    for dx in (-0.016, 0.016):
        m.bloco(M, (dx, 0.05, 0), (0.006, 0.05, 0.009), ch=0.002)
    m.bloco(P, (0.0, 0.113, 0.0), (0.034, 0.017, 0.025), ch=0.006, cortes=[(unit((0, 1, 0.5)), (0, 0.012, 0.0))])
    m.caixa(P, (0.0, 0.12, 0.0), (0.0015, 0.03, 0.03), op=SUBTRAIR)
    m.bloco(A, (0.0, 0.099, 0.0), (0.0335, 0.0028, 0.0245), ch=0.001)
    m.bloco(P2, (0.04, 0.11, 0.0), (0.004, 0.012, 0.016), ch=0.0015)
    m.prisma_n("luz_verde", (-0.012, 0.128, -0.012), 8, 0.004, 0.0025, ch=0.0008)
    m.prisma_n(M, (0.012, 0.127, -0.012), 6, 0.0045, 0.003, ch=0.001)
    return Peca("manete", m, (-0.06, -0.03, -0.05), (0.07, 0.15, 0.05), 0.0016,
                {"painel": 800, "painel_claro": 300, "metal": 700, "acento": 120, "luz_verde": 30},
                origem=H_MANETE, suav=0, angulo=30, h_conv=0.003)


# =============================================================================
#  Montagem, paleta e exportação
# =============================================================================
PECAS = {
    "harpia": lambda: [harpia_corpo(), harpia_asa(), harpia_bocal(), harpia_deriva(), harpia_garra(),
                       harpia_canard()],
    "hcab": lambda: [hcab_coluna(), hcab_arco(), hcab_banheira(), hcab_painel(), hcab_console(1),
                     hcab_console(-1), hcab_manche(), hcab_manete()],
}
SEPARADOS = {"vidro"}
POR_LADO = {"luz_nav"}
FUSAO = {
    "harpia": {"corpo": ["corpo", "asa_d", "asa_e", "bocal_d", "bocal_e", "deriva_d", "deriva_e", "garra_d", "garra_e",
                         "canard_d", "canard_e"]},
    "hcab": {"cockpit": ["coluna_d", "coluna_e", "arco", "banheira_d", "banheira_e", "painel", "console_d",
                         "console_e"]},
}


def _paletizar(nome, malhas):
    grupos = FUSAO.get(nome, {})
    destino = {p: g for g, lista in grupos.items() for p in lista}
    origens = {}
    for pc in PECAS[nome]():
        origens[pc.nome] = pc.origem
        if pc.espelho:
            origens[pc.espelho] = pc.origem * np.array([-1, 1, 1.0])
    pal = []
    blocos = {}
    out = {}
    for no, mm in malhas.items():
        peca, campo = no[len(nome) + 1:].split("__")
        if campo in SEPARADOS:
            out[no] = mm
            continue
        if campo in POR_LADO and peca[-2:] in ("_d", "_e"):
            campo += peca[-2:]
        g = destino.get(peca, peca)
        desloc = (origens[peca] - origens.get(g, np.zeros(3))) if g != peca else np.zeros(3)
        if campo not in pal:
            pal.append(campo)
        blocos.setdefault(g, []).append((mm, campo, desloc))
    assert len(pal) <= 16, (nome, pal)
    sufixo = "pal-" + "-".join(pal)
    for g, itens in blocos.items():
        vs, fs, ns, cs = [], [], [], []
        b0 = 0
        for mm, campo, desloc in itens:
            v = np.asarray(mm.vertices, float) + desloc
            c = np.asarray(mm.visual.vertex_colors, np.uint8).copy()
            c[:, 3] = 255 - 16 * pal.index(campo)
            vs.append(v)
            fs.append(np.asarray(mm.faces) + b0)
            ns.append(np.asarray(mm.vertex_normals, float))
            cs.append(c)
            b0 += len(v)
        out["%s_%s__%s" % (nome, g, sufixo)] = _final(np.vstack(vs), np.vstack(fs), np.vstack(ns), np.vstack(cs))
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
    return {no: _final(d["v"], d["f"], d["n"], d["c"]) for no, d in out.items()}


def main():
    so = None
    saida = SAIDA
    for a in sys.argv:
        if a.startswith("--so="):
            so = a[5:].split(",")
        if a.startswith("--saida="):
            saida = a[8:]
    if "--refs" in sys.argv:
        hcab_referenciais(imprimir=True)
        print(canopi_vertices())
        return
    todas = {}
    t0 = time.time()
    for nome, fn in PECAS.items():
        if so and nome not in so:
            antigas = _ler_cache(nome)
            if antigas is not None:
                todas.update(_paletizar(nome, antigas))
            continue
        print(nome)
        malhas = construir(nome, fn())
        _salvar_cache(nome, malhas)
        todas.update(_paletizar(nome, malhas))
    for no in todas:
        print("    %s: %d tri" % (no, len(todas[no].faces)))
    sdf.exportar(todas, saida)
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

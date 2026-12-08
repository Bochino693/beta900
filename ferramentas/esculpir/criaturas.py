"""
GALÁXIA X — CRIATURAS: os inimigos orgânicos esculpidos em alta resolução.

Gera res://modelos3d/criaturas.glb, lido por ModelosCriaturas
(scripts/modelos_criaturas.gd). Cada nó do .glb se chama
"<modelo>_<pivô>__<campo>" e já está nas coordenadas locais do pivô
correspondente (frente = -Z, cima = +Y), com as mesmas medidas dos modelos
procedurais antigos (as esferas de colisão continuam servindo).

    peixe       piranha-placoderma cibernética (crânio blindado, escamas)
    agua_viva   medusa bioluminescente (sino franjado, braços orais, fios)
    tubarao     tubarão blindado com propulsores na cauda
    torre_coral torreta viva: rocha coralina + vagem com sifão-canhão
    vespa       vespa alienígena de quitina listrada
    libelula    libélula de asas venadas e abdômen anelado luminoso
    besouro     besouro-rinoceronte couraçado
    planta      planta carnívora-torreta com boca de quatro lóbulos
    esporo      vagem de esporos couraçada (placas de Voronoi, poros acesos)
    rainha      CHEFE: vespa-rainha colossal de Verdânia (escala 1:5)

Alto definido (pedido do usuário: "nada arredondado"): as malhas saem por
DUAL CONTOURING (sdf.malhar, metodo="dc"), sem suavização Taubin, com
normais separadas por ângulo nas superfícies duras. A modelagem usa cortes
secos: placas de quitina recortadas a prumo (placa), juntas encaixadas com
aro saliente (segmento, que também faz troncos de seção poligonal),
abdômens de tergitos facetados (anel_facetado), lâminas de fio vivo
(gume, lamina), quilhas em losango (haste, espinho), covinhas de
pontuação e omatídios (pontuar, facetas), sulcos e nervuras.

Orçamento (desempenho em placa comum): até ~35 mil triângulos por criatura
comum e ~150 mil na rainha, nenhuma malha acima de ~25 mil; quando a
primeira decimação para antes do alvo, _redecimar faz a segunda passada.
O Godot ainda gera LODs na importação.

Uso:  python criaturas.py [--so=peixe,tubarao,...] [--saida=arquivo.glb]
Sem --so refaz tudo; com --so as demais criaturas vêm do cache
(_cache_criaturas/<modelo>.npz).
"""
import math
import os
import sys
import time

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sdf  # noqa: E402
from sdf import (Modelo, rot_euler, base_y, SUBTRAIR, TEMP_INICIO,  # noqa: E402
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR)

AQUI = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "criaturas.glb")
CACHE = os.path.join(AQUI, "_cache_criaturas")


# =============================================================================
#  Utilidades
# =============================================================================
def nz(v):
    v = np.array(v, float)
    return v / np.linalg.norm(v)


def catmull(pts, n):
    """Curva suave passando pelos pontos de controle (n amostras)."""
    pts = [np.array(p, float) for p in pts]
    pts = [pts[0]] + pts + [pts[-1]]
    out = []
    seg = len(pts) - 3
    for i in range(n):
        t = i / (n - 1) * seg
        k = min(int(t), seg - 1)
        u = t - k
        p0, p1, p2, p3 = pts[k], pts[k + 1], pts[k + 2], pts[k + 3]
        out.append(0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u ** 3))
    return out


def _dist_grad(m, fi, p, eps=0.004):
    d = np.eye(3) * eps
    todos = np.concatenate([p, p + d[0], p - d[0], p + d[1], p - d[1], p + d[2], p - d[2]])
    v = sdf.avaliar_pontos(m, todos)[:, fi].reshape(7, -1)
    g = np.stack([v[1] - v[2], v[3] - v[4], v[5] - v[6]], axis=1)
    g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-12)
    return v[0], g


def projetar(m, campo, pts, desloc=0.0, it=10):
    """Leva pontos até a superfície atual do campo (descida pelo gradiente do
    SDF) e os afasta 'desloc' ao longo da normal. Devolve (pontos, normais)."""
    fi = m.campos.index(campo)
    p = np.atleast_2d(np.array(pts, float)).copy()
    # longe demais o SDF descarta as primitivas (campo = 1e9 constante, sem
    # gradiente): puxa esses pontos para o centro das peças do campo
    centros = [pr[4] for pr in m.prims if pr[2] == fi and pr[0] != sdf.PLANO and pr[1] in (sdf.UNIR, TEMP_INICIO)]
    alvo = np.mean(centros, axis=0)
    for _ in range(40):
        d = sdf.avaliar_pontos(m, p)[:, fi]
        longe = d > 1e8
        if not longe.any():
            break
        p[longe] += (alvo - p[longe]) * 0.15
    for _ in range(it):
        d, g = _dist_grad(m, fi, p)
        p -= g * d[:, None]
    _, g = _dist_grad(m, fi, p)
    assert np.isfinite(p).all() and np.isfinite(g).all(), "projeção falhou"
    return p + g * desloc, g


def corte(m, campo, normal, ponto, k=0.0, ext=3.0):
    """Corte seco por um semiespaço (dentro do grupo temporário): o lado para
    onde 'normal' aponta é removido. Feito com uma caixa subtraída cuja face
    coincide com o plano — ao contrário do plano infinito, a caixa é
    descartada longe da peça, e a grade fica muito mais rápida."""
    n = nz(normal)
    p = np.array(ponto, float)
    m.caixa(campo, p + n * ext, (ext, ext, ext), rot=base_y(n), k=k, op=TEMP_SUBTRAIR)


def lamina(m, campo, base, ponta, largura, espessura, eixo_largura, k=0.0):
    """Lâmina/espinho de arestas vivas: cone afinando até a ponta preso numa
    seção de losango (largura x espessura) — quatro quinas afiadas."""
    base = np.array(base, float)
    ponta = np.array(ponta, float)
    eixo = nz(ponta - base)
    L = np.linalg.norm(ponta - base)
    u = np.array(eixo_largura, float)
    u = nz(u - eixo * u.dot(eixo))
    v = np.cross(eixo, u)
    m.cone(campo, base, ponta, largura, max(largura * 0.02, 0.004), op=TEMP_INICIO)
    for su in (-1, 1):
        for sv in (-1, 1):
            n = su * u / largura + sv * v / espessura
            nn = np.linalg.norm(n)
            corte(m, campo, n / nn, base + n / (nn * nn), ext=L + largura)
    return m.gravar(campo, k)


def aleta(m, campo, raiz, ponta, r1, r2, normal, esp, k=0.1, cortes=(), suave=0.02):
    """Barbatana/asa achatada: cone arredondado da raiz à ponta, fatiado entre
    dois planos paralelos (espessura 'esp'); 'cortes' = [(centro, raio)]
    escavam o bordo de fuga côncavo."""
    raiz = np.array(raiz, float)
    n = nz(normal)
    m.cone(campo, raiz, ponta, r1, r2, op=TEMP_INICIO)
    ext = np.linalg.norm(np.array(ponta, float) - raiz) + max(r1, r2) * 1.5
    corte(m, campo, n, raiz + n * esp * 0.5, k=suave, ext=ext)
    corte(m, campo, -n, raiz - n * esp * 0.5, k=suave, ext=ext)
    for c, r in cortes:
        m.esfera(campo, c, r, k=0.04, op=TEMP_SUBTRAIR)
    return m.gravar(campo, k)


def gume(m, campo, raiz, ponta, r1, r2, normal, esp, alto=0.9):
    """Lâmina de seção hexagonal: cone da raiz à ponta fatiado entre dois
    planos (espessura 'esp') e chanfrado nos quatro cantos por planos que
    convergem para o vértice do cone — o fio fica vivo em todo o
    comprimento (mandíbulas, garras). 'alto' = meia-altura do losango do
    chanfro em frações de 'esp'."""
    raiz = np.array(raiz, float)
    ponta = np.array(ponta, float)
    n = nz(normal)
    t = nz(ponta - raiz)
    w = nz(np.cross(n, t))
    L = np.linalg.norm(ponta - raiz)
    ext = L + max(r1, r2) * 1.5
    m.cone(campo, raiz, ponta, r1, r2, op=TEMP_INICIO)
    corte(m, campo, n, raiz + n * esp * 0.5, ext=ext)
    corte(m, campo, -n, raiz - n * esp * 0.5, ext=ext)
    kap = alto * esp / r1
    for sw in (-1, 1):
        for sn in (-1, 1):
            a0 = raiz + w * sw * r1
            a1 = ponta + w * sw * r2
            b0 = raiz + n * sn * r1 * kap
            nn = nz(np.cross(a1 - a0, b0 - a0))
            if nn.dot(w * sw + n * sn) < 0:
                nn = -nn
            corte(m, campo, nn, a0, ext=ext)
    return m.gravar(campo)


def membro(m, campo, pts, raios, k=0.03, junta=1.12, k_junta=0.03):
    """Membro articulado de inseto: segmentos afunilados com juntas salientes."""
    for i in range(len(pts) - 1):
        m.cone(campo, pts[i], pts[i + 1], raios[i], raios[i + 1] * 0.82, k=k if i == 0 else 0.0)
        if i + 1 < len(pts) - 1:
            m.esfera(campo, pts[i + 1], raios[i + 1] * junta, k=k_junta)
    return m


def tubo_sup(m, campo, pts, raios, k=0.02, op=sdf.UNIR):
    """Tubo por uma lista de pontos (já posicionados)."""
    for i in range(len(pts) - 1):
        m.cone(campo, pts[i], pts[i + 1], raios[i], raios[i + 1], k=k, op=op)
    return m


def fibonacci(n, semente=0.0):
    """Direções bem espalhadas na esfera (espiral de Fibonacci)."""
    out = []
    ga = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        y = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(1 - y * y)
        a = ga * i + semente
        out.append(np.array([math.cos(a) * r, y, math.sin(a) * r]))
    return out


def marchar_borda(dentro, origem, direcao, passo=0.01, maximo=5.0):
    """Primeiro ponto, a partir de origem, em que dentro(p) deixa de valer."""
    o = np.array(origem, float)
    d = nz(direcao)
    t = 0.0
    while t < maximo:
        if not dentro(o + d * (t + passo)):
            return o + d * t
        t += passo
    return o + d * maximo


def costura(m, campo, campo_luz, ctrl, r_sulco=0.026, r_luz=0.013, n=12, k=0.02):
    """Sulco entre placas de armadura seguindo a superfície do campo, com um
    filete aceso no fundo (campo_luz=None: só o sulco)."""
    c, _ = projetar(m, campo, ctrl)
    pts, ns = projetar(m, campo, catmull(list(c), n))
    tubo_sup(m, campo, list(pts), [r_sulco] * len(pts), k=k, op=SUBTRAIR)
    if campo_luz:
        tubo_sup(m, campo_luz, list(pts - ns * r_sulco * 0.4), [r_luz] * len(pts), k=0.0)
    return pts, ns


def inflado(m, campo, formas, o):
    """Repete as elipsoides do corpo [(centro, raios, k, rot)] inchadas de 'o'
    no grupo temporário: base de placas que acompanham a pele."""
    for i, (c, r, k, rot) in enumerate(formas):
        m.elipsoide(campo, c, tuple(x + o for x in r), k=k, rot=rot, op=TEMP_INICIO if i == 0 else TEMP_UNIR)


def pupila(m, campo, centro, n, raio, alto=0.12, largo=0.035):
    """Fenda vertical escura sobre um olho aceso (o olho 'olha' ao longo de n)."""
    cima = np.array([0, 1.0, 0])
    cima = nz(cima - n * cima.dot(n))
    R = base_y(cima, np.cross(cima, n))
    m.elipsoide(campo, np.array(centro) + n * (raio - 0.012), (largo, alto, 0.03), rot=R)


def rot_eixo(eixo, graus):
    """Rotação de 'graus' em torno de um eixo qualquer (Rodrigues)."""
    k = nz(eixo)
    a = math.radians(graus)
    K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + math.sin(a) * K + (1 - math.cos(a)) * (K @ K)


def folha_viva(m, campo, pts, larguras, esp, eixo_largura):
    """Folha de lâmina chata e bordas vivas: fatias de cone entre dois planos
    secos encadeadas ao longo da nervura (sem quinas arredondadas)."""
    for i in range(len(pts) - 1):
        a = np.array(pts[i], float)
        b = np.array(pts[i + 1], float)
        d = nz(b - a)
        n = nz(np.cross(d, eixo_largura))
        aleta(m, campo, a, b, max(larguras[i], 0.02), max(larguras[i + 1], 0.015), n, esp, k=0.0, suave=0.0)


def folha_lisa(m, campo, pts, larguras, esp, eixo_largura, k=0.08):
    """Folha/sépala macia: elipsoides achatadas encadeadas ao longo da curva
    (pontas afinando, sem quinas)."""
    for i in range(len(pts) - 1):
        a = np.array(pts[i], float)
        b = np.array(pts[i + 1], float)
        d = b - a
        L = np.linalg.norm(d)
        R = base_y(d, eixo_largura)
        w = max((larguras[i] + larguras[i + 1]) * 0.5, 0.025)
        m.elipsoide(campo, (a + b) * 0.5, (w, L * 0.64, esp), rot=R, k=k)


# =============================================================================
#  PEIXE — piranha-placoderma cibernética. Crânio e mandíbula de placas de
#  metal rebitadas (com presas em lâmina), corpo alto de escamas, linha
#  lateral acesa, nadadeiras em leque com espinhos de aço. Olhos laranja.
#  Pivôs: corpo (raiz) e cauda (0, 0, 1.6) — a cauda gira em Y.
# =============================================================================
def peixe_corpo():
    m = Modelo(["pele", "placa", "barbatana", "dente", "olho", "luz", "pupila"])
    P, H, B, D, O, L, K = "pele", "placa", "barbatana", "dente", "olho", "luz", "pupila"
    # corpo alto e comprimido, nuca elevada (silhueta de piranha)
    m.elipsoide(P, (0, 0.02, 0.15), (0.64, 0.88, 1.6))
    m.elipsoide(P, (0, 0.36, -0.45), (0.5, 0.6, 0.95), k=0.45)
    m.elipsoide(P, (0, -0.32, -0.12), (0.56, 0.62, 1.12), k=0.45)
    m.cone(P, (0, 0.06, 0.9), (0, 0.06, 1.95), 0.46, 0.2, k=0.45)
    # trilhas de luz calculadas sobre a pele lisa (antes do relevo das escamas)
    trilhas = []
    for s in (-1, 1):
        ctrl, _ = projetar(m, P, [(0.9 * s, 0.12, -0.45), (0.9 * s, 0.16, 0.25), (0.8 * s, 0.12, 0.95), (0.5 * s, 0.08, 1.55), (0.4 * s, 0.07, 1.95)])
        pts, _ = projetar(m, P, catmull(list(ctrl), 18))
        trilhas.append((pts, [0.03] * 17 + [0.016]))
        for j in range(3):
            g, _ = projetar(m, P, [(0.9 * s, y, -0.47 + 0.3 * y + j * 0.12) for y in (-0.42, 0.05, 0.5)])
            g, _ = projetar(m, P, catmull(list(g), 9))
            trilhas.append((g, [0.012, 0.02, 0.025, 0.026, 0.026, 0.026, 0.025, 0.02, 0.012]))
    fot, _ = projetar(m, P, [(0.8 * s, -0.75, z) for s in (-1, 1) for z in np.linspace(-0.55, 0.95, 6)])
    # escamas imbricadas do flanco (a cauda cresce para +Z: eixo Y local = -Z)
    m.escamas(P, (0, 0.05, -0.8), 26, 0.115, 0.024, 0.0, 2.75, 2.3, rot=base_y((0, 0, -1)))

    # ---- crânio blindado: casco facetado que cobre cabeça e focinho
    m.elipsoide(H, (0, 0.16, -1.0), (0.72, 0.88, 1.0), op=TEMP_INICIO)
    m.elipsoide(H, (0, -0.04, -1.45), (0.58, 0.66, 0.64), k=0.3, op=TEMP_UNIR)
    corte(m, H, nz((0, -0.3, 1)), (0, 0, -0.62))
    for s in (-1, 1):
        corte(m, H, nz((0.62 * s, 0.78, 0)), (0.44 * s, 0.7, 0))
        corte(m, H, nz((0.85 * s, -0.5, 0)), (0.52 * s, -0.3, 0))
    corte(m, H, nz((0, 0.55, -0.83)), (0, 0.55, -1.68))
    m.gravar(H)
    # mandíbula prognata (placa inferior) e queixo
    m.elipsoide(H, (0, -0.52, -1.42), (0.46, 0.25, 0.62), rot=rot_euler(x=-8), k=0.12)
    m.elipsoide(H, (0, -0.58, -1.86), (0.22, 0.16, 0.2), k=0.12)
    # arcadas supraorbitais (cenho) e crista sagital
    for s in (-1, 1):
        m.cone(H, (0.14 * s, 0.6, -1.66), (0.58 * s, 0.56, -1.1), 0.07, 0.11, k=0.02)
    m.cone(H, (0, 0.62, -1.72), (0, 1.0, -1.0), 0.05, 0.08, k=0.02)
    m.cone(H, (0, 1.0, -1.0), (0, 1.04, -0.38), 0.08, 0.05, k=0.08)
    # boca: fenda entre crânio e mandíbula
    m.elipsoide(H, (0, -0.3, -1.78), (0.4, 0.075, 0.45), k=0.04, op=SUBTRAIR)
    m.elipsoide(H, (0, -0.3, -1.45), (0.46, 0.06, 0.3), k=0.04, op=SUBTRAIR)
    # órbitas
    olhos, n_olhos = projetar(m, H, [(0.9 * s, 0.3, -1.4) for s in (-1, 1)])
    for p in olhos:
        m.esfera(H, p, 0.19, k=0.04, op=SUBTRAIR)
    # costuras entre as placas (sulco + filete aceso) e rebites
    seams = [[(0, 0.72, -1.82), (0, 0.98, -1.35), (0, 1.06, -0.8), (0, 1.0, -0.45)]]
    for s in (-1, 1):
        seams.append([(0.06 * s, 1.05, -0.86), (0.5 * s, 0.82, -0.86), (0.78 * s, 0.25, -0.88), (0.62 * s, -0.4, -1.0)])
        seams.append([(0.66 * s, 0.02, -0.95), (0.64 * s, -0.04, -1.38), (0.45 * s, -0.14, -1.8)])
        seams.append([(0.3 * s, 0.8, -0.86), (0.36 * s, 0.68, -0.5)])
    seams.append([(-0.5, 0.02, -1.62), (-0.25, 0.08, -2.1), (0.25, 0.08, -2.1), (0.5, 0.02, -1.62)])
    riv = []
    for c in seams:
        pts, ns = costura(m, H, L, c, r_sulco=0.03, r_luz=0.014, n=10)
        for i in range(1, len(pts) - 1, 2):
            lado = nz(np.cross(ns[i], pts[i + 1] - pts[i - 1]))
            riv.append(pts[i] + lado * 0.075)
            riv.append(pts[i] - lado * 0.075)
    rp, _ = projetar(m, H, riv)
    for p in rp:
        m.esfera(H, p, 0.024, k=0.01)
    for p, n in zip(olhos, n_olhos):
        m.toro(H, p - n * 0.01, 0.2, 0.038, rot=base_y(n), k=0.03)

    # ---- olhos acesos com pupila em fenda
    for p, n in zip(olhos, n_olhos):
        m.elipsoide(O, p - n * 0.05, (0.16, 0.15, 0.17), rot=base_y(n))
        pupila(m, K, p - n * 0.05, n, 0.165, alto=0.11, largo=0.032)

    # ---- presas em lâmina (placoderma) e dentes serrilhados
    for s in (-1, 1):
        lamina(m, D, (0.1 * s, -0.2, -1.9), (0.11 * s, -0.43, -1.98), 0.075, 0.035, (1, 0, 0))
        lamina(m, D, (0.2 * s, -0.42, -1.84), (0.22 * s, -0.19, -1.9), 0.07, 0.035, (1, 0, 0))
        for j in range(4):
            a = math.radians(32 + j * 14) * s
            b = np.array([0.36 * math.sin(a), -0.4, -1.5 - 0.36 * math.cos(a)])
            lamina(m, D, b, b + np.array([0, 0.15, -0.02]), 0.045, 0.025, (math.cos(a), 0, math.sin(a)))
            b2 = np.array([0.38 * math.sin(a), -0.2, -1.5 - 0.38 * math.cos(a)])
            lamina(m, D, b2, b2 + np.array([0, -0.12, -0.02]), 0.04, 0.022, (math.cos(a), 0, math.sin(a)))

    # ---- linha lateral, guelras acesas e fotóforos do ventre
    for pts, rs in trilhas:
        tubo_sup(m, L, list(pts), rs, k=0.02)
    for p in fot:
        m.esfera(L, p, 0.045)

    # ---- nadadeiras: dorsal com espinhos de aço, peitorais, pélvicas, anal
    e = nz((0, 0.78, 0.62))
    n = np.array([1.0, 0, 0])
    b = np.cross(n, e)
    raiz = np.array([0, 0.72, -0.15])
    m.leque(B, raiz, e, n, 0.98, 84, 0.035, n_raios=7, raio_raio=0.03, k=0.05)
    h = math.radians(42)
    for j in range(7):
        a = -h + 2 * h * j / 6
        d = e * math.cos(a) + b * math.sin(a)
        perp = -e * math.sin(a) + b * math.cos(a)
        lamina(m, H, raiz + d * 0.45, raiz + d * (1.2 - 0.03 * abs(j - 2)), 0.055, 0.04, perp, k=0.02)
    for s in (-1, 1):
        m.leque(B, (0.46 * s, -0.3, -0.42), nz((0.75 * s, -0.35, 0.6)), (0.3 * s, 1.0, 0.15), 0.78, 62, 0.03, n_raios=6, raio_raio=0.026, k=0.05)
        m.esfera(H, (0.5 * s, -0.3, -0.42), 0.1, k=0.05)
        m.leque(B, (0.2 * s, -0.7, 0.2), nz((0.25 * s, -0.7, 0.65)), (1.0 * s, 0, 0), 0.55, 50, 0.026, n_raios=5, raio_raio=0.022, k=0.05)
    m.leque(B, (0, -0.45, 0.95), nz((0, -0.62, 0.78)), (1, 0, 0), 0.72, 64, 0.03, n_raios=6, raio_raio=0.026, k=0.05)
    m.leque(B, (0, 0.5, 1.25), nz((0, 0.7, 0.72)), (1, 0, 0), 0.5, 50, 0.026, n_raios=4, raio_raio=0.022, k=0.05)
    return m, (-1.45, -1.35, -2.25), (1.45, 1.95, 2.1), 0.016, {
        P: 9500, H: 9000, B: 4800, D: 1300, O: 600, L: 2400, K: 120}, {H: 36, D: 30}, {P: 1}


def _caudal_lunada(m, campo, raios_campo, cE, rE, cB, rB, z_min, esp, n_raios=11, raio_raio=0.024, raiz=(0, 0, 0.2)):
    """Caudal bifurcada no plano YZ: elipse E (rE = (ry, rz)) menos o disco B
    (bordo de fuga côncavo), festões entre os raios e raios ósseos."""
    cE = np.array(cE, float)
    cB = np.array(cB, float)

    def dentro(p):
        e = ((p[1] - cE[1]) / rE[0]) ** 2 + ((p[2] - cE[2]) / rE[1]) ** 2 < 1.0
        f = (p[1] - cB[1]) ** 2 + (p[2] - cB[2]) ** 2 > rB ** 2
        return e and f and p[2] > z_min

    m.elipsoide(campo, cE, (esp, rE[0], rE[1]), op=TEMP_INICIO)
    m.esfera(campo, cB, rB, k=0.04, op=TEMP_SUBTRAIR)
    raiz = np.array(raiz, float)
    pontas = []
    for j in range(n_raios):
        a = math.radians(-64 + 128 * j / (n_raios - 1))
        pontas.append(marchar_borda(dentro, raiz, (0, math.sin(a), math.cos(a))))
    # festões: mordidas no bordo de fuga entre um raio e outro
    for j in range(n_raios - 1):
        meio = (pontas[j] + pontas[j + 1]) * 0.5
        d = nz(meio - raiz)
        m.esfera(campo, meio + d * 0.06, 0.07, k=0.03, op=TEMP_SUBTRAIR)
    m.gravar(campo, 0.04)
    for p in pontas:
        m.cone(raios_campo, raiz, raiz + (p - raiz) * 0.99, raio_raio, raio_raio * 0.35, k=0.03)
    return pontas


def peixe_cauda():
    m = Modelo(["pele", "placa", "barbatana", "luz"])
    P, H, B, L = "pele", "placa", "barbatana", "luz"
    m.cone(P, (0, 0.06, -0.35), (0, 0.06, 0.42), 0.32, 0.14, k=0.0)
    m.escamas(P, (0, 0.06, -0.35), 26, 0.09, 0.016, 0.0, 0.6, 1.0, rot=base_y((0, 0, -1)))
    # anel articulado cibernético e luz do anel
    m.toro(H, (0, 0.06, 0.02), 0.27, 0.055, rot=rot_euler(x=90))
    m.toro(H, (0, 0.06, 0.13), 0.23, 0.04, rot=rot_euler(x=90))
    m.toro(L, (0, 0.06, 0.075), 0.255, 0.025, rot=rot_euler(x=90))
    # caudal em lua bifurcada, raios ósseos e quilhas de aço
    _caudal_lunada(m, B, B, (0, 0.06, 0.78), (1.08, 0.72), (0, 0.06, 1.58), 0.8, 0.2, 0.026, n_raios=11, raiz=(0, 0.06, 0.22))
    for s in (-1, 1):
        lamina(m, H, (0, 0.06 + 0.22 * s, 0.2), (0, 0.06 + 1.15 * s, 0.98), 0.06, 0.05, (0, 0, 1), k=0.02)
    return m, (-0.45, -1.3, -0.5), (0.45, 1.4, 1.65), 0.012, {P: 1600, H: 1400, B: 3400, L: 300}, {H: 36}, {P: 1}


# =============================================================================
#  TUBARÃO — tubarão de assalto blindado: elmo de metal com viseira de olhos
#  rubros, goela acesa cheia de dentes serrilhados, guelras incandescentes,
#  placas de flanco rebitadas, quilhas e dois propulsores na cauda.
#  Pivôs: corpo (raiz) e cauda (0, 0, 2.6).
# =============================================================================
FORMAS_TUBARAO = [
    ((0, 0.05, 0.1), (0.86, 0.9, 2.45), 0.0, None),
    ((0, 0.32, -0.45), (0.7, 0.7, 1.6), 0.5, None),
    ((0, -0.02, -1.72), (0.78, 0.56, 1.05), 0.5, None),
    ((0, 0.06, -2.42), (0.46, 0.3, 0.72), 0.45, None),
]


def tubarao_corpo():
    m = Modelo(["pele", "placa", "dente", "olho", "luz"])
    P, H, D, O, L = "pele", "placa", "dente", "olho", "luz"
    for c, r, k, rot in FORMAS_TUBARAO:
        m.elipsoide(P, c, r, k=k, rot=rot)
    m.cone(P, (0, 0.12, 1.45), (0, 0.16, 2.85), 0.52, 0.2, k=0.5)
    # mandíbula inferior escancarada (a ponta cai para a frente)
    m.elipsoide(P, (0, -0.56, -2.1), (0.6, 0.15, 0.62), rot=rot_euler(x=-16), k=0.18)
    # goela: cavidade entre o focinho e a mandíbula
    m.elipsoide(P, (0, -0.33, -2.42), (0.5, 0.19, 0.62), rot=rot_euler(x=-8), k=0.06, op=SUBTRAIR)
    # guelras: cinco fendas por lado
    fendas = []
    for s in (-1, 1):
        pts, ns = projetar(m, P, [(1.2 * s, -0.05, -1.2 + i * 0.17) for i in range(5)])
        for i, (p, n) in enumerate(zip(pts, ns)):
            R = base_y((0, 1, 0.25), n)
            m.elipsoide(P, p, (0.035, 0.3 - i * 0.02, 0.03), rot=R, k=0.03, op=SUBTRAIR)
            fendas.append((p, n, R, i))
    # nadadeiras: peitorais grandes, dorsal, segunda dorsal, pélvicas e anal
    for s in (-1, 1):
        aleta(m, P, (0.62 * s, -0.4, -0.75), (1.95 * s, -1.0, 0.3), 0.55, 0.07, (-0.35 * s, 1, 0.05), 0.12, k=0.14,
              cortes=[((1.5 * s, -0.78, 0.78), 0.5)])
        aleta(m, P, (0.32 * s, -0.62, 1.0), (0.62 * s, -1.0, 1.45), 0.18, 0.03, (-0.6 * s, 1, 0), 0.06, k=0.1)
    aleta(m, P, (0, 0.82, -0.15), (0, 2.15, 0.78), 0.55, 0.045, (1, 0, 0), 0.13, k=0.18, cortes=[((0, 1.3, 1.12), 0.5)])
    aleta(m, P, (0, 0.55, 1.7), (0, 0.98, 2.05), 0.17, 0.025, (1, 0, 0), 0.06, k=0.1)
    aleta(m, P, (0, -0.48, 1.7), (0, -0.88, 2.0), 0.16, 0.025, (1, 0, 0), 0.06, k=0.1)
    # dentes: fileira de cima (borda do focinho) e de baixo (mandíbula)
    dentes = []
    for y0, dy, prof in ((-0.2, -0.17, 0.05), (-0.48, 0.15, 0.04)):
        ini = [(0.62 * math.sin(a), y0, -2.4 - 0.85 * math.cos(a)) for a in np.radians(np.linspace(-74, 74, 13))]
        lab, nl = projetar(m, P, ini)
        for p, n in zip(lab, nl):
            dentes.append((p - n * prof, dy, n))

    # ---- elmo: acompanha a pele do crânio e do focinho, facetado
    inflado(m, H, FORMAS_TUBARAO, 0.045)
    corte(m, H, (0, -1, 0), (0, -0.1, 0))
    corte(m, H, nz((0, -0.35, 1)), (0, 0, -1.0))
    for s in (-1, 1):
        corte(m, H, nz((0.7 * s, 0.72, 0)), (0.5 * s, 0.52, 0))
    m.gravar(H)
    m.cone(H, (0, 0.36, -2.9), (0, 0.7, -1.1), 0.04, 0.1, k=0.02)
    m.elipsoide(H, (0, -0.33, -2.42), (0.5, 0.2, 0.62), rot=rot_euler(x=-8), k=0.04, op=SUBTRAIR)
    # viseira: fendas dos olhos enviesadas (cara de fúria)
    olhos, n_olhos = projetar(m, H, [(1.0 * s, 0.14, -2.0) for s in (-1, 1)])
    for s, p, n in zip((-1, 1), olhos, n_olhos):
        R = base_y(n, (0, 0, -1)) @ rot_euler(y=-14 * s)
        m.elipsoide(H, p, (0.26, 0.1, 0.085), rot=R, k=0.03, op=SUBTRAIR)
        m.elipsoide(O, p - n * 0.03, (0.22, 0.07, 0.065), rot=R)
    # costuras acesas do elmo
    for c in ([(0, 0.34, -2.85), (0, 0.6, -2.2), (0, 0.78, -1.5), (0, 0.85, -1.05)],
              [(0.08, 0.84, -1.3), (0.55, 0.62, -1.3), (0.82, 0.12, -1.35), (0.72, -0.08, -1.4)],
              [(-0.08, 0.84, -1.3), (-0.55, 0.62, -1.3), (-0.82, 0.12, -1.35), (-0.72, -0.08, -1.4)],
              [(0.4, 0.3, -2.6), (0.7, 0.32, -2.1), (0.8, 0.4, -1.6)],
              [(-0.4, 0.3, -2.6), (-0.7, 0.32, -2.1), (-0.8, 0.4, -1.6)]):
        costura(m, H, L, c, r_sulco=0.028, r_luz=0.014, n=10)
    # mandíbula couraçada
    m.elipsoide(H, (0, -0.58, -2.1), (0.64, 0.17, 0.66), rot=rot_euler(x=-16), op=TEMP_INICIO)
    corte(m, H, (0, 1, 0), (0, -0.6, 0))
    m.gravar(H, 0.02)
    # placas do flanco conformes à pele, com frestas acesas
    flanco = []
    for s in (-1, 1):
        for j, zc in enumerate((-0.42, 0.28, 0.98)):
            inflado(m, H, FORMAS_TUBARAO[:2], 0.04)
            m.caixa(H, (0.9 * s, 0.14, zc), (0.4, 0.3 - 0.04 * j, 0.31 - 0.03 * j), arred=0.025, op=TEMP_INTERSECTAR)
            m.gravar(H)
            q, nq = projetar(m, H, [(1.3 * s, 0.14, zc + dz) for dz in (-0.12, 0.0, 0.12)])
            flanco += list(zip(q, nq))
            r_, _ = projetar(m, H, [(1.3 * s, 0.14 + dy, zc + dz) for dy in (-0.2, 0.2) for dz in (-0.2, 0.2)])
            for p in r_:
                m.esfera(H, p, 0.026, k=0.01)
    # serra dorsal: lâminas ao longo da espinha
    for z in (-1.05, -0.72, 1.0, 1.32, 1.64, 1.98, 2.3):
        pts, ns = projetar(m, P, [(0, 1.6, z)])
        p, n = pts[0], ns[0]
        lamina(m, H, p - n * 0.04, p + n * 0.22 + np.array([0, 0, 0.14]), 0.11, 0.05, (0, 0, 1), k=0.02)
    # lâmina de aço no bordo de ataque da dorsal e das peitorais
    m.tubo(H, [(0, 0.95, -0.12), (0, 1.5, 0.22), (0, 2.08, 0.7)], [0.075, 0.05, 0.025], k=0.04)
    for s in (-1, 1):
        m.tubo(H, [(0.75 * s, -0.48, -0.98), (1.4 * s, -0.76, -0.45), (2.0 * s, -1.0, 0.18)], [0.06, 0.045, 0.02], k=0.04)

    # ---- dentes serrilhados e goela acesa
    for p, dy, n in dentes:
        lamina(m, D, p, p + np.array([0, dy, 0]) - n * 0.03, 0.055, 0.026, nz(np.cross(n, (0, 1, 0))))
    m.elipsoide(L, (0, -0.36, -2.15), (0.4, 0.12, 0.42))
    # brasas nas guelras e nas placas do flanco
    for p, n, R, i in fendas:
        m.elipsoide(L, p - n * 0.025, (0.022, 0.27 - i * 0.02, 0.02), rot=R)
    for p, n in flanco:
        R = base_y(n, (0, 1, 0))
        m.elipsoide(L, p, (0.13, 0.018, 0.022), rot=R)
    return m, (-2.25, -1.3, -3.4), (2.25, 2.35, 2.95), 0.018, {
        P: 12000, H: 11000, D: 2200, O: 500, L: 2400}, {H: 36, D: 30}, {P: 1}


def tubarao_cauda():
    m = Modelo(["pele", "placa", "propulsor"])
    P, H, J = "pele", "placa", "propulsor"
    m.cone(P, (0, 0.15, -0.4), (0, 0.18, 0.35), 0.34, 0.16, k=0.0)
    aleta(m, P, (0, 0.25, 0.05), (0, 1.72, 1.15), 0.3, 0.05, (1, 0, 0), 0.09, k=0.12, cortes=[((0, 0.92, 1.38), 0.55)])
    aleta(m, P, (0, 0.05, 0.12), (0, -0.98, 0.85), 0.26, 0.05, (1, 0, 0), 0.08, k=0.12, cortes=[((0, -0.62, 1.12), 0.42)])
    # quilhas laterais de aço
    for s in (-1, 1):
        lamina(m, H, (0.12 * s, 0.17, -0.3), (0.36 * s, 0.17, 0.2), 0.12, 0.04, (0, 0, 1), k=0.03)
    # propulsores gêmeos (bocal, anel e chama interna)
    for s in (-1, 1):
        c = np.array([0.3 * s, -0.02, -0.12])
        m.cilindro(H, c, 0.2, 0.12, arred=0.03, rot=rot_euler(x=90), k=0.05)
        m.toro(H, c + np.array([0, 0, 0.2]), 0.11, 0.03, rot=rot_euler(x=90))
        m.cilindro(H, c + np.array([0, 0, 0.24]), 0.12, 0.075, rot=rot_euler(x=90), op=SUBTRAIR, k=0.01)
        m.cone(H, c - np.array([0.12 * s, -0.05, 0.12]), c, 0.06, 0.08, k=0.05)
        m.cilindro(J, c + np.array([0, 0, 0.1]), 0.07, 0.07, rot=rot_euler(x=90))
    m.toro(H, (0, 0.15, -0.15), 0.31, 0.04, rot=rot_euler(x=90))
    return m, (-0.6, -1.25, -0.6), (0.6, 1.95, 1.5), 0.014, {P: 3200, H: 2200, J: 300}, {H: 36}, {P: 1}


# =============================================================================
#  TORRE DE CORAL — torreta viva. Base: rocha coralina com galhadas de coral
#  de pontas acesas e um colar de anêmonas. Cabeça: vagem de casca coralina
#  sulcada, um olho de ciclope e um sifão anelado que cospe energia.
#  Pivôs: base (raiz) e cabeca (0, 1.4, 0) — a cabeça mira o jogador.
# =============================================================================
def torre_coral_base():
    m = Modelo(["rocha", "coral", "pele", "luz"])
    R_, C, P, L = "rocha", "coral", "pele", "luz"
    m.elipsoide(R_, (0, -0.42, 0), (2.05, 0.9, 2.05))
    rng = np.random.default_rng(3)
    for i in range(9):
        a = i / 9 * math.tau + rng.uniform(-0.2, 0.2)
        rr = rng.uniform(1.1, 1.8)
        m.esfera(R_, (rr * math.cos(a), rng.uniform(-0.35, 0.0), rr * math.sin(a)), rng.uniform(0.42, 0.62), k=0.4)
    m.elipsoide(R_, (0, 0.05, 0), (1.0, 0.45, 1.0), k=0.5)
    m.ruido(R_, (0, 0, 0), 0.12, 2.1, oitavas=4, semente=5, cristas=0.45, raio_bbox=3.5)
    m.plano(R_, (0, -1, 0), (0, -0.98, 0), k=0.1)
    # colar de carne onde a cabeça se apoia + anêmonas
    m.toro(P, (0, 0.32, 0), 0.62, 0.2, k=0.0)
    m.elipsoide(P, (0, 0.22, 0), (0.75, 0.22, 0.75), k=0.15)
    for i in range(22):
        a = i / 22 * math.tau
        d = np.array([math.cos(a), 0, math.sin(a)])
        b = d * 0.76 + np.array([0, 0.36, 0])
        f = 0.85 + 0.3 * ((i * 7) % 5) / 4
        pts = [b, b + d * 0.12 * f + np.array([0, 0.2 * f, 0]), b + d * 0.32 * f + np.array([0, 0.3 * f, 0]), b + d * 0.5 * f + np.array([0, 0.25 * f, 0])]
        tubo_sup(m, P, pts, [0.06, 0.05, 0.035, 0.018], k=0.03)
        m.esfera(L, pts[-1], 0.03)
    # galhadas de coral com pólipos acesos nas pontas
    for i in range(5):
        a = math.tau * i / 5 + 0.3
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.array([-math.sin(a), 0, math.cos(a)])
        base, _ = projetar(m, R_, [d * 1.5 + np.array([0, 1.0, 0])])
        b0 = base[0] - np.array([0, 0.1, 0])
        tronco = [b0, b0 + d * 0.12 + np.array([0, 0.6, 0]), b0 + d * 0.38 + np.array([0, 1.15, 0]), b0 + d * 0.42 + np.array([0, 1.7, 0])]
        tubo_sup(m, C, tronco, [0.2, 0.15, 0.11, 0.07], k=0.08)
        pontas = [tronco[-1]]
        galhos = [
            (tronco[1], [d * 0.35 + t * 0.2 + np.array([0, 0.3, 0]), d * 0.55 + t * 0.3 + np.array([0, 0.75, 0])], [0.12, 0.08, 0.055]),
            (tronco[2], [-t * 0.3 + np.array([0, 0.25, 0]), -t * 0.42 + d * 0.1 + np.array([0, 0.62, 0])], [0.09, 0.065, 0.045]),
            (tronco[2], [t * 0.25 + d * 0.12 + np.array([0, 0.15, 0]), t * 0.38 + d * 0.3 + np.array([0, 0.42, 0])], [0.08, 0.06, 0.04]),
        ]
        for p0, rel, rs in galhos:
            pts = [p0] + [p0 + r for r in rel]
            tubo_sup(m, C, pts, rs, k=0.05)
            pontas.append(pts[-1])
        # rugosidade de pólipos ao longo dos galhos
        for p in pontas:
            m.esfera(C, p, 0.075, k=0.03)
            m.esfera(L, p + np.array([0, 0.05, 0]), 0.085)
    # corais-cérebro e esponjas-tubo sobre a rocha
    for i in range(5):
        a = math.tau * (i + 0.5) / 5 + 0.3
        d = np.array([math.cos(a), 0, math.sin(a)])
        p, n = projetar(m, R_, [d * 1.6 + np.array([0, 0.6, 0])])
        if i % 2 == 0:
            m.esfera(C, p[0], 0.32, k=0.1)
            for j in range(4):
                m.toro(C, p[0] + n[0] * 0.1, 0.08 + j * 0.06, 0.025, rot=base_y(n[0]), k=0.0, op=SUBTRAIR)
        else:
            for j in range(3):
                q = p[0] + np.array([math.cos(j * 2.1), 0, math.sin(j * 2.1)]) * 0.14
                h = 0.35 + 0.12 * j
                m.cone(C, q - n[0] * 0.1, q + n[0] * h, 0.09, 0.075, k=0.05)
                m.cilindro(C, q + n[0] * h, 0.1, 0.05, rot=base_y(n[0]), op=SUBTRAIR, k=0.02)
                m.toro(L, q + n[0] * (h - 0.02), 0.065, 0.018, rot=base_y(n[0]))
    return m, (-2.6, -1.1, -2.6), (2.6, 2.4, 2.6), 0.02, {R_: 7000, C: 7000, P: 3400, L: 1100}, {C: 40}, {R_: 1}


def torre_coral_cabeca():
    m = Modelo(["casca", "pele", "olho", "luz", "pupila"])
    C, P, O, L, K = "casca", "pele", "olho", "luz", "pupila"
    centro = np.array([0, 0.08, 0.15])
    m.elipsoide(C, centro, (0.9, 0.84, 0.95))
    m.ruido(C, (0, 0, 0), 0.03, 6.0, oitavas=2, semente=9, cristas=0.9, raio_bbox=1.6)
    # escudos hexagonais de coral sobre o domo (menos na face do olho/sifão)
    escudos = [d for d in fibonacci(34, 0.4) if d[2] > -0.55 or d[1] > 0.75]
    pts, ns = projetar(m, C, [centro + d * 1.4 for d in escudos])
    for p, n in zip(pts, ns):
        m.prisma_hex(C, p - n * 0.07, 0.19, 0.1, rot=base_y(n) @ rot_euler(x=90), k=0.03)
    # crista de espinhos de coral no dorso
    cr, ncr = projetar(m, C, [(0, 1.3, z) for z in (-0.15, 0.15, 0.45)] + [(0.7 * s, 1.0, 0.25) for s in (-1, 1)])
    for j, (p, n) in enumerate(zip(cr, ncr)):
        d = nz(n + np.array([0, 0.2, 0.9]))
        m.cone(C, p - n * 0.06, p + d * (0.42 if j < 3 else 0.32), 0.1, 0.014, k=0.06)
    # órbita do olho de ciclope, bem na frente, acima do sifão
    po, no = projetar(m, C, [(0, 0.5, -1.4)])
    po, no = po[0], no[0]
    m.esfera(C, po, 0.36, k=0.06, op=SUBTRAIR)
    # sifão-canhão anelado
    m.cone(P, (0, -0.2, -0.45), (0, -0.2, -1.75), 0.42, 0.29, k=0.0)
    for j in range(5):
        z = -0.78 - j * 0.21
        r = 0.42 - (0.13 * (j + 1.5) / 5.5)
        m.toro(P, (0, -0.2, z), r, 0.055, rot=rot_euler(x=90), k=0.04)
    m.toro(P, (0, -0.2, -1.78), 0.28, 0.1, rot=rot_euler(x=90), k=0.05)
    m.cilindro(P, (0, -0.2, -1.78), 0.4, 0.17, rot=rot_euler(x=90), op=SUBTRAIR, k=0.03)
    # franja de tentáculos na boca do sifão
    for i in range(8):
        a = math.tau * (i + 0.5) / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        b = np.array([0, -0.2, -1.8]) + d * 0.3
        pts = [b, b + d * 0.14 + np.array([0, 0, -0.12]), b + d * 0.3 + np.array([0, 0, -0.16]), b + d * 0.42 + np.array([0, 0, -0.08])]
        tubo_sup(m, P, pts, [0.055, 0.045, 0.03, 0.014], k=0.03)
    # pálpebras grossas e olho aceso com pupila em fenda
    R = base_y(no)
    m.toro(P, po - no * 0.02, 0.32, 0.08, rot=R, k=0.04)
    m.elipsoide(P, po + no * 0.04 + np.array([0, 0.16, 0.0]), (0.36, 0.09, 0.2), rot=base_y(no, (1, 0, 0)), k=0.06)
    m.elipsoide(O, po - no * 0.07, (0.29, 0.28, 0.25), rot=R)
    pupila(m, K, po - no * 0.07, no, 0.25, alto=0.19, largo=0.05)
    # núcleo aceso do sifão, anel de luz e manchas bioluminescentes
    m.esfera(L, (0, -0.2, -1.55), 0.17)
    m.cone(L, (0, -0.2, -1.25), (0, -0.2, -1.55), 0.12, 0.16)
    m.toro(L, (0, -0.2, -1.66), 0.19, 0.03, rot=rot_euler(x=90))
    for s in (-1, 1):
        pts, _ = projetar(m, C, [(1.2 * s, y, z) for y, z in ((0.05, -0.55), (-0.12, -0.25), (-0.25, 0.1), (-0.3, 0.45))])
        for i, p in enumerate(pts):
            m.esfera(L, p, 0.05 - i * 0.006)
    return m, (-1.25, -1.15, -2.25), (1.25, 1.45, 1.3), 0.014, {C: 8500, P: 5500, O: 500, L: 700, K: 80}, {C: 36}, {}


# =============================================================================
#  VESPA — vespa alienígena de quitina listrada, em placas de arestas vivas:
#  cápsula da cabeça lapidada com rosto amarelo e âncora preta, olhos
#  compostos facetados, mandíbulas serrilhadas, antenas articuladas; tórax de
#  placas (pronoto, mesoscuto, escutelo, pleuras) pontuado; abdômen
#  telescópico com faixas amarelas e triângulos pretos; ferrão aceso.
#  Pivôs: corpo, asa_d/asa_e (0.4*lado, 0.5, -0.1).
# =============================================================================
VESPA_CAB = (np.array([0, 0.04, -1.02]), (0.44, 0.42, 0.36))
VESPA_PLANOS = [(nz((0, 0.15, -1)), (0, 0.04, -1.33)), (nz((0.75, -0.6, -0.1)), (0.2, -0.17, -1.05)),
                (nz((-0.75, -0.6, -0.1)), (-0.2, -0.17, -1.05)), (nz((0, 1, 0.2)), (0, 0.42, -1.02)),
                (np.array([0, 0, 1.0]), (0, 0, -0.74))]
VESPA_OLHO = ((0.34, 0.1, -1.04), (0.12, 0.27, 0.19))
FORMA_VESPA = [((0, 0.05, 0.0), (0.54, 0.52, 0.64), 0.0, None), ((0, 0.03, -0.52), (0.32, 0.3, 0.24), 0.1, None)]


def vespa_corpo():
    m = Modelo(["preto", "amarelo", "olho", "luz"])
    K, Y, O, L = "preto", "amarelo", "olho", "luz"
    cc, cr = VESPA_CAB
    P = VESPA_PLANOS
    capsula(m, K, cc, cr, P)
    # rosto amarelo com a "âncora" preta, clípeo de dois dentes
    capsula(m, Y, cc, cr, P, 0.02, [((0, 0, 1), (0, 0, -1.2)), ((0, 1, 0), (0, 0.24, 0)),
                                    ((1, -0.25, 0), (0.27, 0, 0)), ((-1, -0.25, 0), (-0.27, 0, 0))],
            furos=[((0, 0.16, -1.34), (0.045, 0.13, 0.2), None), ((0, 0.3, -1.34), (0.12, 0.05, 0.2), None)])
    for campo, t in ((Y, 0.06), (K, 0.05)):
        m.caixa(campo, (0, -0.33, -1.33), (t, t, 0.15), rot=rot_euler(z=45), op=SUBTRAIR)
    costura(m, Y, None, [(-0.22, -0.06, -1.31), (0, -0.08, -1.35), (0.22, -0.06, -1.31)], r_sulco=0.012, n=12)
    # genas amarelas atrás dos olhos, carena occipital, ocelos
    ini = m.tamanho()
    capsula(m, Y, cc, cr, P, 0.02, [((0, 0, -1), (0, 0, -1.0)), ((0, 0, 1), (0, 0, -0.84)), ((-1, 0, 0), (0.3, 0, 0)),
                                    ((0, 1, 0), (0, 0.3, 0)), ((0, -1, 0), (0, -0.12, 0))])
    m.espelhar(ini)
    capsula(m, K, cc, cr, P, 0.022, [((0, 0, -1), (0, 0, -0.8))])
    for p in [(0, 0.43, -1.13), (0.07, 0.44, -1.04), (-0.07, 0.44, -1.04)]:
        m.octaedro(L, p, 0.03, rot=rot_euler(y=45))
    # olhos compostos facetados, em órbitas de borda viva
    (oc, orr) = VESPA_OLHO
    for s in (-1, 1):
        c = np.array([oc[0] * s, oc[1], oc[2]])
        R = rot_euler(y=-38 * s, z=-10 * s)
        for campo in (K, Y):
            m.elipsoide(campo, c, tuple(r + 0.012 for r in orr), rot=R, op=SUBTRAIR)
        m.elipsoide(O, c, orr, rot=R)
        facetas(m, O, c, orr, R, 520, 0.017, 0.3, filtro=lambda d, s=s: d[0] * s > -0.2 or True, semente=0.4)
    # bases das antenas (anéis) e pontuação da cápsula
    for s in (-1, 1):
        sc = np.array([0.1 * s, 0.13, -1.317])
        m.esfera(K, sc + np.array([0, 0, -0.015]), 0.035, op=SUBTRAIR)
        m.esfera(Y, sc + np.array([0, 0, -0.015]), 0.035, op=SUBTRAIR)
        m.cilindro(K, sc, 0.012, 0.048, rot=base_y((0, 0.15, -1)))
        m.cilindro(K, sc + np.array([0, 0.002, -0.014]), 0.02, 0.03, op=SUBTRAIR, rot=base_y((0, 0.15, -1)))
    pts, ns = pontos_superficie(m, K, cc, cr, None, 700, lambda p: p[1] > 0.26 and p[2] > -1.25, semente=0.2)
    pontuar(m, K, pts, ns, 0.013)
    # mandíbulas serrilhadas
    ini = m.tamanho()
    pm = [np.array(p) for p in [(0.15, -0.24, -1.24), (0.24, -0.33, -1.36), (0.22, -0.39, -1.5), (0.12, -0.42, -1.6), (0.02, -0.43, -1.64)]]
    wm = [0.08, 0.072, 0.06, 0.04, 0.014]
    em_ = [0.065, 0.058, 0.048, 0.036, 0.022]
    nm = nz((0.2, 1, 0.1))
    for i in range(4):
        aleta(m, Y, pm[i], pm[i + 1], wm[i], wm[i + 1], nm, em_[i], k=0.0, suave=0.0)
    curva = catmull(pm, 30)
    for t in (0.4, 0.58, 0.74, 0.87):
        i = int(t * 29)
        p = curva[i]
        tg = nz(curva[i + 1] - curva[i - 1])
        dentro = nz(np.cross(nm, tg))
        if dentro.dot(np.array([0, -0.42, -1.4]) - p) < 0:
            dentro = -dentro
        w = np.interp(t, np.linspace(0, 1, 5), wm)
        b = p + dentro * w * 0.55
        espinho(m, K, b, b + dentro * 0.06 - tg * 0.025, 0.034, 0.024, eixo=tg)
    m.espelhar(ini)
    # antenas: escapo amarelo, pedicelo e nove flagelômeros
    ini = m.tamanho()
    sc = np.array([0.1, 0.13, -1.317])
    esc_ = np.array([0.16, 0.43, -1.47])
    segmento(m, Y, sc + np.array([0, 0, 0.02]), esc_, 0.026, 0.032, aro=1.15)
    ped = esc_ + np.array([0.025, 0.05, -0.045])
    segmento(m, K, esc_, ped, 0.022, 0.027, aro=1.12)
    fl = catmull([ped, (0.3, 0.68, -1.63), (0.45, 0.82, -1.82), (0.58, 0.86, -2.04), (0.64, 0.82, -2.16)], 10)
    for i in range(9):
        r1 = 0.026 - 0.0012 * i
        segmento(m, K, fl[i], fl[i + 1], r1 * 0.85, r1, aro=1.12)
    m.espelhar(ini)
    # tórax de placas
    F = FORMA_VESPA
    G = 0.011
    for c, r, k, rot in F:
        m.elipsoide(K, c, tuple(x - 0.01 for x in r), k=k, rot=rot)
    placa(m, Y, F, 0.035, [((0, 0, 1), (0, 0, -0.34 - G)), ((0, 0, -1), (0, 0, -0.76)), ((0, -1, 0), (0, -0.24, 0))])
    placa(m, Y, F, 0.052, [((0, 0, 1), (0, 0, -0.72)), ((0, 0, -1), (0, 0, -0.76)), ((0, -1, 0), (0, -0.2, 0))])
    placa(m, K, F, 0.035, [((0, 0, -1), (0, 0, -0.34 + G)), ((0, 0, 1), (0, 0, 0.27 - G)), ((0, -1, 0), (0, 0.16, 0))])
    costura(m, K, None, [(0, 0.6, -0.32), (0, 0.62, -0.03), (0, 0.58, 0.25)], r_sulco=0.014, n=12)
    ini = m.tamanho()
    placa(m, Y, F, 0.043, [((0, -1, 0), (0, 0.3, 0)), ((0, 0, -1), (0, 0, -0.3)), ((0, 0, 1), (0, 0, -0.06)),
                           ((-1, 0, 0), (0.12, 0, 0)), ((1, 0, 0), (0.2, 0, 0))])
    m.espelhar(ini)
    placa(m, Y, F, 0.045, [((0, 0, -1), (0, 0, 0.27 + G)), ((0, 0, 1), (0, 0, 0.45 - G)), ((0, -1, 0), (0, 0.22, 0)),
                           ((1, 0, 0.25), (0.3, 0, 0.27)), ((-1, 0, 0.25), (-0.3, 0, 0.27))])
    placa(m, Y, F, 0.03, [((0, 0, -1), (0, 0, 0.45 + G)), ((0, 0, 1), (0, 0, 0.52 - G)), ((0, -1, 0), (0, 0.14, 0))])
    placa(m, K, F, 0.03, [((0, 0, -1), (0, 0, 0.52 + G)), ((0, -1, 0), (0, -0.3, 0))])
    ini = m.tamanho()
    placa(m, K, F, 0.03, [((0, 1, 0), (0, 0.16 - G, 0)), ((0, -1, 0), (0, -0.32 + G, 0)), ((0, 0, -1), (0, 0, -0.34 + G)),
                          ((0, 0, 1), (0, 0, 0.27 - G)), ((-1, 0, 0), (0.1, 0, 0))])
    placa(m, Y, F, 0.04, [((0, 1, 0), (0, 0.1, 0)), ((0, -1, 0), (0, -0.08, 0)), ((0, 0, -1), (0, 0, -0.24)),
                          ((0, 0, 1), (0, 0, -0.04)), ((-1, 0, 0), (0.25, 0, 0))])
    placa(m, Y, F, 0.04, [((0, 1, 0), (0, 0.2, 0)), ((0, -1, 0), (0, 0.0, 0)), ((0, 0, -1), (0, 0, 0.56)),
                          ((-1, 0, 0), (0.12, 0, 0))])
    m.espelhar(ini)
    placa(m, K, F, 0.025, [((0, 1, 0), (0, -0.32 - G, 0))])
    pts, ns = pontos_superficie(m, K, (0, 0.05, 0), (0.57, 0.55, 0.67), None, 900,
                                lambda p: (p[1] > 0.22 and -0.3 < p[2] < 0.22 and abs(p[0]) > 0.04 and not (0.1 < abs(p[0]) < 0.22 and p[2] < -0.04)) or
                                          (abs(p[0]) > 0.35 and -0.3 < p[2] < 0.22 and -0.26 < p[1] < 0.1), semente=0.6)
    pontuar(m, K, pts, ns, 0.013)
    # pedestais das asas e tégulas
    ini = m.tamanho()
    segmento(m, K, (0.3, 0.3, -0.1), (0.39, 0.48, -0.1), 0.085, 0.055, aro=1.25, achatar=((0, 0, 1), 0.8))
    m.elipsoide(Y, (0.4, 0.43, -0.17), (0.09, 0.055, 0.12), op=TEMP_INICIO)
    corte(m, Y, (0, -1, 0), (0, 0.43, 0))
    m.gravar(Y)
    m.espelhar(ini)
    # pecíolo e abdômen telescópico
    segmento(m, K, (0, -0.02, 0.58), (0, -0.07, 0.92), 0.075, 0.085, aro=1.35)
    em, total = gaster_telescopico(m, K, Y, [(0, -0.07, 0.86), (0, -0.12, 1.4), (0, -0.25, 1.95), (0, -0.48, 2.45)],
                                   [(0.0, 0.38, 0.42, 0.38, 0.32, 0.36), (0.3, 0.75, 0.56, 0.5, 0.62, 0.4),
                                    (0.68, 1.08, 0.52, 0.46, 0.95, 0.36), (1.0, 1.35, 0.42, 0.37, 1.24, 0.32),
                                    (1.27, 1.58, 0.28, 0.25, 1.5, 0.26)], esc=0.62, pontos=300, semente=0.1, faces=10)
    # ferrão: bainhas e lanceta acesa
    e, de = em(total - 0.02)
    ds = nz(np.array([0, -0.3, 1.0]))
    p = e - ds * 0.04
    for ln, r1, r2, campo in ((0.1, 0.12, 0.1, K), (0.09, 0.09, 0.07, Y)):
        segmento(m, campo, p, p + ds * ln, r1, r2, aro=1.16)
        p = p + ds * ln
    lamina(m, K, p - ds * 0.03, p + ds * 0.36, 0.05, 0.034, (1, 0, 0))
    lamina(m, L, p + ds * 0.16, p + ds * 0.365, 0.032, 0.024, (1, 0, 0))
    # seis patas recolhidas (tíbias e tarsos amarelos)
    ini = m.tamanho()
    for j, z in enumerate((-0.32, 0.0, 0.3)):
        q0 = np.array([0.26, -0.3, z])
        q1 = np.array([0.38, -0.46, z + 0.02])
        q2 = np.array([0.45, -0.52, z + 0.03])
        q3 = np.array([0.68, -0.6 - 0.04 * j, z - 0.12 + 0.12 * j])
        q4 = np.array([0.6, -0.98, z + 0.22 + 0.15 * j])
        perna_inseto(m, K, Y, K, [q0, q1, q2, q3, q4], (0.085, 0.055, 0.058, 0.04), (-0.2, -0.5, 0.75 + 0.1 * j),
                     n_tarsos=4, ln_tarso=0.07, esc=0.6, espinhos=3)
    m.espelhar(ini)
    return m, (-1.0, -1.35, -2.3), (1.0, 0.98, 3.05), 0.0095, {K: 13800, Y: 9000, O: 3000, L: 200}, {K: 30, Y: 30}, {}


def _asa_inseto(m, Mm, V, comprimento, corda, z0, varredura, esp, n_long, n_cruz, raio_veia, ptero=None, semente=1):
    """Asa membranosa ao longo de +X: contorno elíptico, nervuras longitudinais
    afinando para a ponta, células irregulares (transversais desencontradas)
    e, se pedido, pterostigma aceso perto da ponta."""
    rng = np.random.default_rng(semente)
    cx = comprimento * 0.5

    def eixo_z(x):
        return z0 + varredura * (x / comprimento) ** 2

    def meia_corda(x):
        u = (x - cx) / cx
        return corda * 0.5 * math.sqrt(max(0.0, 1 - u * u))

    def ponto(x, f):
        return np.array([x, 0, eixo_z(x) + meia_corda(x) * f])

    # membrana: elipses finas encadeadas (seguem a varredura)
    n_seg = 4
    for i in range(n_seg):
        x0 = comprimento * i / n_seg
        x1 = comprimento * (i + 1) / n_seg
        xm = (x0 + x1) * 0.5
        h = max(meia_corda(xm), 0.02)
        ang = math.degrees(math.atan2(eixo_z(x1) - eixo_z(x0), x1 - x0))
        m.elipsoide(Mm, (xm, 0, eixo_z(xm)), ((x1 - x0) * 0.62, esp, h * 1.02), rot=rot_euler(y=-ang), k=0.06 if i else 0.0)
    m.elipsoide(Mm, (0.02, 0, z0), (0.08, esp * 2.5, corda * 0.18), k=0.05)
    # nervuras longitudinais: costa grossa no bordo de ataque (-Z); as de
    # trás terminam antes da ponta, como nas asas de verdade
    fs = list(np.linspace(-0.93, 0.55, n_long))
    xs = np.linspace(0.02, comprimento * 0.985, 14)
    for j, f in enumerate(fs):
        fim = 1.0 if j < 2 else 0.97 - 0.06 * j
        xx = [x for x in xs if x <= comprimento * fim]
        pts = [ponto(x, f + 0.04 * math.sin(x * 3.0 + j)) for x in xx]
        r = raio_veia * (1.7 if j == 0 else 1.0)
        tubo_sup(m, V, pts, [r * (1.0 - 0.45 * i / max(len(pts) - 1, 1)) for i in range(len(pts))], k=0.0)
    borda = [ponto(x, 0.97) for x in xs]
    tubo_sup(m, V, borda, [raio_veia * 0.75] * len(borda), k=0.0)
    # nervuras transversais desencontradas (células irregulares)
    linhas = fs + [0.97]
    for j in range(len(linhas) - 1):
        n = max(2, int(n_cruz * (1.0 - 0.12 * j)))
        for c in range(n):
            t = (c + 0.5 + rng.uniform(-0.3, 0.3)) / n
            x = 0.08 + t * comprimento * 0.88
            a = ponto(x, linhas[j])
            b = ponto(x + rng.uniform(-0.05, 0.05), linhas[j + 1])
            m.cone(V, a, b, raio_veia * 0.6, raio_veia * 0.6)
    if ptero is not None:
        campo, x_p = ptero
        x = comprimento * x_p
        a = eixo_z(x) + meia_corda(x) * fs[0]
        b = eixo_z(x) + meia_corda(x) * fs[1]
        m.caixa(campo, (x, 0, (a + b) * 0.5), (0.11, esp * 2.2, abs(b - a) * 0.5 + 0.01), arred=esp * 1.5, rot=rot_euler(y=-8))


def vespa_asa():
    m = Modelo(["membrana", "veia"])
    _asa_inseto(m, "membrana", "veia", 2.15, 0.62, 0.12, 0.28, 0.018, 5, 6, 0.014, semente=3)
    # asa posterior menor, um pouco atrás e abaixo
    m.entrar((0.08, -0.03, 0.34), rot_euler(y=-6))
    _asa_inseto(m, "membrana", "veia", 1.35, 0.34, 0.0, 0.12, 0.016, 3, 4, 0.012, semente=4)
    m.sair()
    segmento(m, "veia", (-0.05, 0, 0.12), (0.12, 0, 0.12), 0.05, 0.035, aro=1.2, achatar=((0, 1, 0), 0.55))
    return m, (-0.12, -0.12, -0.35), (2.35, 0.12, 1.05), 0.0075, {"membrana": 1500, "veia": 3000}, {"veia": 40}, {}


# =============================================================================
#  LIBÉLULA — caçadora de olhos-cúpula esmeralda, tórax oblíquo listrado,
#  abdômen de dez anéis com juntas acesas e cauda luminosa; quatro asas
#  longas de nervuras finas com pterostigma aceso.
#  Pivôs: corpo, asa1_d/asa1_e (frente, z = -0.35), asa2_d/asa2_e (z = +0.35).
# =============================================================================
def libelula_corpo():
    m = Modelo(["casca", "escuro", "olho", "luz"])
    C, K, O, L = "casca", "escuro", "olho", "luz"
    # cabeça lapidada: olhos-cúpula facetados que se encontram no alto
    cc, cr = np.array([0, 0.02, -1.02]), (0.32, 0.3, 0.28)
    P = [(nz((0, 0.1, -1)), (0, 0.0, -1.27)), (nz((0.8, -0.6, -0.2)), (0.16, -0.16, -1.08)),
         (nz((-0.8, -0.6, -0.2)), (-0.16, -0.16, -1.08)), (np.array([0, 0, 1.0]), (0, 0, -0.8))]
    capsula(m, C, cc, cr, P)
    capsula(m, C, cc, cr, P, 0.022, [((0, 0, 1), (0, 0, -1.18)), ((0, 1, 0), (0, 0.0, 0)), ((0, -1, 0), (0, -0.2, 0))])
    m.caixa(K, (0, -0.3, -1.3), (0.15, 0.06, 0.06), rot=rot_euler(x=-25))
    for s in (-1, 1):
        aleta(m, K, (0.1 * s, -0.32, -1.3), (0.03 * s, -0.42, -1.44), 0.045, 0.012, (0, 1, 0.3), 0.03, k=0.0, suave=0.0)
    for s in (-1, 1):
        c = np.array([0.22 * s, 0.17, -1.1])
        R = rot_euler(z=-15 * s)
        m.elipsoide(O, c, (0.23, 0.27, 0.27), rot=R)
        facetas(m, O, c, (0.23, 0.27, 0.27), R, 1100, 0.016, 0.3, filtro=lambda d, s=s: d[0] * s > -0.35, semente=0.9)
    m.caixa(K, (0, 0.36, -1.08), (0.03, 0.12, 0.2), rot=rot_euler(x=10))
    segmento(m, K, (0, 0.0, -0.84), (0, 0.02, -0.52), 0.13, 0.16, aro=1.15)
    # tórax oblíquo em caixa: flancos planos, quilhas vivas, listras escuras
    Rt = rot_euler(x=-22)
    eixo_t = Rt @ np.array([0, 0, 1.0])
    m.elipsoide(C, (0, 0.05, 0.0), (0.44, 0.54, 0.6), rot=Rt, op=TEMP_INICIO)
    m.elipsoide(C, (0, 0.38, 0.1), (0.3, 0.2, 0.42), op=TEMP_UNIR)
    corte(m, C, (1, 0, 0), (0.39, 0, 0))
    corte(m, C, (-1, 0, 0), (-0.39, 0, 0))
    corte(m, C, nz((0.6, 1, 0)), (0.2, 0.48, 0))
    corte(m, C, nz((-0.6, 1, 0)), (-0.2, 0.48, 0))
    corte(m, C, nz((0.7, -1, 0)), (0.26, -0.42, 0))
    corte(m, C, nz((-0.7, -1, 0)), (-0.26, -0.42, 0))
    m.gravar(C)
    for z in (-0.32, 0.02, 0.34):
        c = np.array([0, 0.05, 0]) + eixo_t * z
        m.elipsoide(K, (0, 0.05, 0.0), (0.47, 0.57, 0.63), rot=Rt, op=TEMP_INICIO)
        corte(m, K, eixo_t, c + eixo_t * 0.04)
        corte(m, K, -eixo_t, c - eixo_t * 0.04)
        for sx in (-1, 1):
            corte(m, K, (sx, 0, 0), (0.405 * sx, 0, 0))
        m.gravar(K)
    costura(m, C, L, [(0, 0.62, -0.28), (0, 0.64, 0.05), (0, 0.6, 0.36)], r_sulco=0.016, r_luz=0.008, n=12)
    pts, ns = pontos_superficie(m, C, (0, 0.05, 0), (0.5, 0.6, 0.66), Rt, 900, lambda p: abs(p[0]) > 0.3 or p[1] > 0.4, semente=0.3)
    pontuar(m, C, pts, ns, 0.012)
    # abdômen: dez anéis encaixados, flancos quilhados, carena dorsal e
    # juntas acesas
    eixo = catmull([(0, 0.0, 0.55), (0, 0.02, 1.4), (0, 0.04, 2.6), (0, 0.02, 3.8), (0, -0.04, 4.6)], 11)
    raios = [0.22, 0.2, 0.15, 0.13, 0.125, 0.125, 0.125, 0.13, 0.14, 0.13, 0.1]
    for i in range(10):
        a, b = eixo[i], eixo[i + 1]
        d = nz(b - a)
        segmento(m, C, a, b, raios[i] * 0.92, raios[i + 1] * 0.98, aro=1.12, achatar=((1, 0, 0), 0.84))
        cima = perpendicular(d, (0, 1, 0))
        m.caixa(K, (a + b) * 0.5 + cima * raios[i] * 0.95, (0.012, np.linalg.norm(b - a) * 0.42, 0.03), rot=base_y(d, (1, 0, 0)))
        if i < 9:
            m.cilindro(L, b + d * 0.012, 0.01, raios[i + 1] * 0.96, rot=base_y(d))
        for s in (-1, 1):
            costura(m, C, None, [a + d * 0.05 + np.array([raios[i] * 0.8 * s, -0.04, 0]), (a + b) * 0.5 + np.array([raios[i] * 0.8 * s, -0.05, 0]),
                                 b - d * 0.08 + np.array([raios[i + 1] * 0.8 * s, -0.04, 0])], r_sulco=0.01, n=6)
    for s in (-1, 1):
        espinho(m, K, eixo[-1], eixo[-1] + np.array([0.1 * s, 0.03, 0.38]), 0.045, 0.03)
    espinho(m, K, eixo[-1], eixo[-1] + np.array([0, -0.06, 0.3]), 0.05, 0.035)
    m.octaedro(L, eixo[-1] + np.array([0, 0, 0.06]), 0.13)
    # patas em cesto, espinhosas, voltadas para a frente
    ini = m.tamanho()
    for j, z in enumerate((-0.3, -0.08, 0.15)):
        q0 = np.array([0.15, -0.36, z])
        q1 = q0 + np.array([0.1, -0.08, -0.03])
        q2 = q1 + np.array([0.06, -0.03, -0.02])
        q3 = q0 + np.array([0.3, -0.12, -0.12 - 0.05 * j])
        q4 = q3 + np.array([0.05, -0.4, -0.3 + 0.05 * j])
        perna_inseto(m, K, K, K, [q0, q1, q2, q3, q4], (0.06, 0.04, 0.042, 0.03), (-0.08, -0.08, -0.32),
                     n_tarsos=3, ln_tarso=0.1, esc=0.5, espinhos=5)
    m.espelhar(ini)
    return m, (-0.75, -1.15, -1.6), (0.75, 0.85, 5.05), 0.0095, {C: 11000, K: 6000, O: 4400, L: 1200}, {C: 36, K: 36}, {}

def libelula_asa(frente):
    m = Modelo(["membrana", "veia", "luz"])
    if frente:
        _asa_inseto(m, "membrana", "veia", 3.35, 0.52, 0.0, 0.1, 0.015, 6, 14, 0.011, ptero=("luz", 0.86), semente=5)
    else:
        _asa_inseto(m, "membrana", "veia", 3.25, 0.68, 0.06, 0.05, 0.015, 6, 13, 0.011, ptero=("luz", 0.86), semente=6)
    segmento(m, "veia", (-0.05, 0, 0.0), (0.12, 0, 0.0), 0.045, 0.03, aro=1.2, achatar=((0, 1, 0), 0.55))
    return m, (-0.12, -0.1, -0.45), (3.45, 0.1, 0.55), 0.007, {"membrana": 800, "veia": 2200, "luz": 100}, {"veia": 40, "luz": 30}, {}

# =============================================================================
#  BESOURO — besouro-rinoceronte couraçado: élitros sulcados com sutura
#  acesa, pronoto de escudo com chifre curvo e esporões, chifre principal
#  serrilhado, olhos âmbar, seis patas de tíbias denteadas.
#  Pivô único (corpo): investe contra a nave em linha reta.
# =============================================================================
def besouro_corpo():
    m = Modelo(["casca", "escuro", "olho", "luz"])
    C, K, O, L = "casca", "escuro", "olho", "luz"
    # ventre: esternitos em placas separadas por juntas
    V = [((0, -0.25, 0.3), (1.15, 0.5, 1.65), 0.0, None)]
    m.elipsoide(K, (0, -0.25, 0.3), (1.1, 0.46, 1.6))
    for i in range(5):
        z = -0.55 + i * 0.36
        placa(m, K, V, 0.03, [((0, 1, 0), (0, -0.4, 0)), ((0, 0, -1), (0, 0, z + 0.012)), ((0, 0, 1), (0, 0, z + 0.348))])
    m.elipsoide(K, (0, 0.3, -0.38), (0.9, 0.7, 0.3))
    # élitros: concha cortada seco, rebordo epipleural, estrias pontuadas
    m.elipsoide(C, (0, 0.24, 0.42), (1.38, 1.0, 1.72), op=TEMP_INICIO)
    m.elipsoide(C, (0, 0.05, 1.6), (0.9, 0.62, 0.7), k=0.4, op=TEMP_UNIR)
    corte(m, C, (0, -1, 0), (0, -0.28, 0))
    corte(m, C, (0, 0, -1), (0, 0, -0.36))
    m.gravar(C)
    E = [((0, 0.24, 0.42), (1.38, 1.0, 1.72), 0.0, None), ((0, 0.05, 1.6), (0.9, 0.62, 0.7), 0.4, None)]
    placa(m, C, E, 0.035, [((0, -1, 0), (0, -0.28, 0)), ((0, 1, 0), (0, -0.14, 0)), ((0, 0, -1), (0, 0, -0.36))])
    placa(m, C, E, 0.03, [((0, 0, -1), (0, 0, -0.36)), ((0, 0, 1), (0, 0, -0.26)), ((0, -1, 0), (0, -0.1, 0))])
    for s in (-1, 1):
        for j in range(4):
            x = (0.22 + j * 0.27) * s
            c = [(x * (1.0 - 0.15 * abs(t) ** 2), 1.6, z) for t, z in zip(np.linspace(-1, 1, 10), np.linspace(-0.25, 1.75, 10))]
            pts, ns = projetar(m, C, c)
            fino = catmull(list(pts), 22)
            pts, ns = projetar(m, C, fino)
            tubo_sup(m, C, list(pts), [0.026] * len(pts), k=0.0, op=SUBTRAIR)
            for p, n in zip(pts[1:-1:2], ns[1:-1:2]):
                m.esfera(C, p - n * 0.01, 0.04, op=SUBTRAIR)
    c = [(0, 1.6, z) for z in np.linspace(-0.33, 2.05, 12)]
    sut, nsut = projetar(m, C, c)
    tubo_sup(m, C, list(sut), [0.05] * len(sut), k=0.0, op=SUBTRAIR)
    tubo_sup(m, L, list(sut - nsut * 0.032), [0.036] * len(sut), k=0.0)
    # escutelo triangular entre os élitros
    m.elipsoide(C, (0, 0.95, -0.36), (0.3, 0.2, 0.22), op=TEMP_INICIO)
    corte(m, C, nz((1, 0, 0.8)), (0, 0, 0.0))
    corte(m, C, nz((-1, 0, 0.8)), (0, 0, 0.0))
    corte(m, C, (0, 0, -1), (0, 0, -0.42))
    m.gravar(C)
    # pronoto: escudo cortado a prumo, rebordo lateral, covas e esporões
    m.elipsoide(C, (0, 0.34, -0.95), (1.05, 0.64, 0.62), op=TEMP_INICIO)
    m.elipsoide(C, (0, 0.47, -0.95), (0.98, 0.52, 0.55), k=0.2, op=TEMP_UNIR)
    corte(m, C, nz((0, 0.25, -1)), (0, 0, -1.62))
    corte(m, C, (0, 0, 1), (0, 0, -0.42))
    corte(m, C, (0, -1, 0), (0, -0.12, 0))
    m.gravar(C)
    P = [((0, 0.34, -0.95), (1.05, 0.64, 0.62), 0.0, None)]
    placa(m, C, P, 0.03, [((0, -1, 0), (0, -0.12, 0)), ((0, 1, 0), (0, 0.06, 0)), ((0, 0, 1), (0, 0, -0.42))])
    for s in (-1, 1):
        haste(m, C, [(0.75 * s, 0.4, -1.05), (1.05 * s, 0.44, -1.34), (1.18 * s, 0.42, -1.68)], [0.15, 0.09, 0.02], eixo=(0, 1, 0), achat=0.55)
        m.elipsoide(C, (0.45 * s, 0.82, -0.85), (0.22, 0.1, 0.25), op=SUBTRAIR)
    pts, ns = pontos_superficie(m, C, (0, 0.4, -0.95), (1.05, 0.7, 0.62), None, 500, lambda p: p[1] > 0.4 and p[2] > -1.4, semente=0.8)
    pontuar(m, C, pts, ns, 0.022)
    # chifre do pronoto: arco losangular que avança sobre a cabeça (pinça)
    ch2 = catmull([(0, 0.7, -0.75), (0, 1.15, -1.2), (0, 1.38, -1.85), (0, 1.32, -2.5), (0, 1.05, -2.95)], 9)
    haste(m, C, ch2, [0.3, 0.26, 0.21, 0.17, 0.14, 0.11, 0.08, 0.05, 0.015], eixo=(1, 0, 0), achat=0.8)
    for s in (-1, 1):
        espinho(m, C, ch2[5], ch2[5] + np.array([0.2 * s, -0.1, -0.12]), 0.06, 0.04)
    # cabeça lapidada e chifre principal serrilhado (curva para cima)
    hc, hr = np.array([0, 0.0, -1.78]), (0.6, 0.42, 0.55)
    HP = [(nz((0, 0.3, -1)), (0, 0, -2.2)), (nz((0.8, -0.6, 0)), (0.4, -0.2, -1.8)), (nz((-0.8, -0.6, 0)), (-0.4, -0.2, -1.8)),
          (np.array([0, 1.0, 0]), (0, 0.3, 0))]
    capsula(m, K, hc, hr, HP)
    capsula(m, K, hc, hr, HP, 0.025, [((0, 0, 1), (0, 0, -1.95)), ((0, 1, 0), (0, 0.05, 0))])
    chifre = catmull([(0, 0.0, -1.95), (0, 0.08, -2.5), (0, 0.32, -3.05), (0, 0.78, -3.38), (0, 1.25, -3.32)], 9)
    rc = [0.36, 0.31, 0.26, 0.22, 0.18, 0.14, 0.1, 0.06, 0.015]
    haste(m, C, chifre, rc, eixo=(1, 0, 0), achat=0.85)
    for i in (2, 3, 4, 5):
        p = chifre[i]
        d = nz(chifre[i + 1] - chifre[i - 1])
        cima = nz(np.cross(d, (1, 0, 0)))
        if cima[1] < 0:
            cima = -cima
        lamina(m, C, p + cima * rc[i] * 0.5, p + cima * (rc[i] + 0.2) + d * 0.08, 0.08, 0.045, d)
    for s in (-1, 1):
        espinho(m, C, chifre[-2], chifre[-2] + np.array([0.18 * s, 0.1, 0.12]), 0.06, 0.04)
    # mandíbulas, antenas lameladas e olhos âmbar facetados
    for s in (-1, 1):
        aleta(m, K, (0.22 * s, -0.22, -2.1), (0.36 * s, -0.3, -2.3), 0.09, 0.065, (0, 1, 0), 0.07, k=0.0, suave=0.0)
        aleta(m, K, (0.36 * s, -0.3, -2.3), (0.18 * s, -0.34, -2.48), 0.065, 0.012, (0, 1, 0), 0.06, k=0.0, suave=0.0)
        segmento(m, K, (0.35 * s, 0.05, -2.1), (0.6 * s, 0.1, -2.35), 0.035, 0.032, aro=1.15)
        segmento(m, K, (0.6 * s, 0.1, -2.35), (0.78 * s, 0.2, -2.45), 0.028, 0.026, aro=1.15)
        for j in range(3):
            m.caixa(K, (0.82 * s + 0.03 * j * s, 0.22 + j * 0.05, -2.5 - j * 0.03), (0.045, 0.016, 0.085), rot=rot_euler(y=20 * s))
        c = np.array([0.47 * s, 0.1, -2.0])
        m.elipsoide(K, c, (0.145, 0.145, 0.155), op=SUBTRAIR)
        m.elipsoide(O, c, (0.13, 0.13, 0.14))
        facetas(m, O, c, (0.13, 0.13, 0.14), None, 360, 0.014, 0.3, filtro=lambda d, s=s: d[0] * s > -0.3, semente=0.5)
        m.caixa(K, (0.4 * s, 0.25, -2.0), (0.17, 0.035, 0.11), rot=rot_euler(z=-20 * s))
    # seis patas: fêmur quilhado, tíbia denteada, tarso articulado
    ini = m.tamanho()
    for j, z in enumerate((-1.15, -0.15, 0.85)):
        q = np.array([0.72, -0.35, z])
        j1 = np.array([1.55, -0.22 + 0.04 * j, z + (-0.35 + 0.35 * j)])
        j2 = np.array([2.0, -1.0, z + (-0.65 + 0.55 * j)])
        j3 = np.array([2.15, -1.25, z + (-0.95 + 0.85 * j)])
        perna_inseto(m, K, K, K, [q, q + (j1 - q) * 0.2, q + (j1 - q) * 0.3, j1, j2], (0.2, 0.15, 0.16, 0.095), j3 - j2,
                     n_tarsos=3, ln_tarso=np.linalg.norm(j3 - j2) / 3, esc=1.0, espinhos=4)
    m.espelhar(ini)
    return m, (-2.45, -1.5, -3.6), (2.45, 1.85, 2.45), 0.0135, {C: 19000, K: 12000, O: 1200, L: 900}, {C: 36, K: 36}, {}

# =============================================================================
#  PLANTA — carnívora-torreta: raízes grossas e folhas serrilhadas na base,
#  caule nodoso com espinhos e gavinha, cabeça-vagem nervurada com boca de
#  quatro lóbulos dentados, sépalas recurvadas e garganta ácida acesa.
#  Pivôs: base (raiz) e cabeca (0, 4.4, 0) — a cabeça mira o jogador.
# =============================================================================
def planta_base():
    m = Modelo(["caule", "folha", "espinho", "luz"])
    C, F, E, L = "caule", "folha", "espinho", "luz"
    m.elipsoide(C, (0, 0.12, 0), (0.7, 0.42, 0.7))
    for i in range(7):
        a = math.tau * i / 7 + 0.2
        d = np.array([math.cos(a), 0, math.sin(a)])
        pts = [d * 0.3 + np.array([0, 0.15, 0]), d * 0.85 + np.array([0, 0.0, 0]), d * 1.35 + np.array([0, -0.18, 0]), d * 1.75 + np.array([0, -0.3, 0])]
        tubo_sup(m, C, pts, [0.2, 0.15, 0.09, 0.03], k=0.12)
    # caule em S, nós anelados e gavinha espiral
    eixo = catmull([(0, 0.2, 0), (0.14, 1.2, 0.05), (-0.06, 2.3, 0.12), (0.02, 3.3, 0.0), (0, 4.0, 0)], 14)
    raios = list(np.interp(np.linspace(0, 1, 14), [0, 0.3, 0.7, 1], [0.42, 0.33, 0.29, 0.32]))
    tubo_sup(m, C, eixo, raios, k=0.1)
    for i in (3, 6, 9, 12):
        d = nz(eixo[i + 1] - eixo[i - 1])
        m.cilindro(C, eixo[i], 0.045, raios[i] * 1.12, arred=0.006, rot=base_y(d))
        m.cilindro(C, eixo[i] + d * 0.07, 0.02, raios[i] * 1.02, rot=base_y(d))
    for j in range(8):
        ang = math.tau * j / 8
        sulco = [eixo[i] + np.array([math.cos(ang), 0, math.sin(ang)]) * raios[i] * 1.0 for i in range(1, 13)]
        tubo_sup(m, C, sulco, [0.035] * len(sulco), k=0.0, op=SUBTRAIR)
    gav = []
    for i in range(40):
        t = i / 39
        y = 0.5 + t * 3.1
        k_ = min(int(t * 13), 12)
        c = eixo[k_] + (eixo[k_ + 1] - eixo[k_]) * (t * 13 - k_)
        a = t * math.tau * 2.3
        r = np.interp(t, [0, 1], [0.42, 0.34])
        gav.append(np.array([c[0] + math.cos(a) * r, y, c[2] + math.sin(a) * r]))
    tubo_sup(m, C, gav[::2], [0.07] * 20, k=0.04)
    m.elipsoide(C, (0, 3.95, 0), (0.48, 0.36, 0.48), k=0.15)
    # espinhos ao longo do caule
    for i in range(10):
        t = 0.12 + 0.8 * i / 9
        j = int(t * 12)
        a = i * 2.4
        d = np.array([math.cos(a), 0.0, math.sin(a)])
        p = eixo[j] + d * raios[j] * 0.8
        lamina(m, E, p, p + d * 0.34 + np.array([0, 0.18, 0]), 0.07, 0.05, (0, 1, 0), k=0.03)
    # folhas serrilhadas em roseta (lâmina macia, nervura central, dentes)
    for i in range(5):
        a = math.tau * i / 5 + 0.6
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.array([-math.sin(a), 0, math.cos(a)])
        pts = [d * 0.35 + np.array([0, 0.35, 0]), d * 0.95 + np.array([0, 0.58, 0]), d * 1.5 + np.array([0, 0.5, 0]), d * 1.95 + np.array([0, 0.24, 0]), d * 2.25 + np.array([0, -0.06, 0])]
        larg = [0.08, 0.34, 0.36, 0.22, 0.03]
        folha_viva(m, F, pts, larg, 0.04, t)
        haste(m, F, pts, [0.055, 0.05, 0.04, 0.03, 0.01], eixo=t, achat=0.7)
        for j in range(1, 4):
            for u in (0.15, 0.6):
                q = pts[j] + (pts[j + 1] - pts[j]) * u
                w = larg[j] + (larg[j + 1] - larg[j]) * u
                for s in (-1, 1):
                    b = q + t * s * w * 0.85
                    lamina(m, E, b - t * s * 0.04, b + t * s * 0.13 + (pts[j + 1] - pts[j]) * 0.15, 0.035, 0.02, (0, 1, 0), k=0.0)
    # bolsas de seiva acesas nas raízes
    for i in range(7):
        a = math.tau * i / 7 + 0.2
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.octaedro(L, d * 0.62 + np.array([0, 0.18, 0]), 0.1)
    return m, (-2.5, -0.55, -2.5), (2.5, 4.45, 2.5), 0.018, {C: 9000, F: 5000, E: 2000, L: 300}, {E: 30}, {C: 1}


def planta_cabeca():
    m = Modelo(["bulbo", "garganta", "dente", "folha", "luz"])
    B, G, D, F, L = "bulbo", "garganta", "dente", "folha", "luz"
    # vagem com gomos (nervuras meridianas) e pescoço
    m.elipsoide(B, (0, 0, 0.35), (1.0, 0.94, 0.95))
    m.cone(B, (0, -0.2, 0.5), (0, -0.82, 0.15), 0.5, 0.42, k=0.25)
    for i in range(10):
        a = math.tau * i / 10
        pts = []
        for t in np.linspace(0.0, 1.0, 8):
            ang = 0.75 + t * 1.75
            pts.append(np.array([math.cos(a) * math.sin(ang) * 1.05, math.sin(a) * math.sin(ang) * 0.98, 0.35 + math.cos(ang) * 1.0]))
        pts, _ = projetar(m, B, pts)
        haste(m, B, list(pts), [0.07] * 8, eixo=nz(np.cross(pts[4], (0, 0, 1)) + 1e-6), achat=0.8)
    # garganta escavada, forro carnudo e núcleo ácido aceso
    m.esfera(B, (0, 0, -0.55), 0.68, k=0.12, op=SUBTRAIR)
    m.esfera(G, (0, 0, -0.32), 0.66, op=TEMP_INICIO)
    m.esfera(G, (0, 0, -0.62), 0.6, op=TEMP_SUBTRAIR)
    m.gravar(G)
    for i in range(8):
        a = math.tau * i / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        m.cone(G, d * 0.55 + np.array([0, 0, -0.35]), d * 0.2 + np.array([0, 0, -0.05]), 0.07, 0.03, k=0.04)
    m.esfera(L, (0, 0, -0.22), 0.3)
    for i in range(8):
        a = math.tau * (i + 0.5) / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        m.octaedro(L, d * 0.34 + np.array([0, 0, -0.3]), 0.09)
    # quatro lóbulos em concha (casca roxa por fora, carne por dentro), abertos
    # em X; cada um gira na sua dobradiça e leva os dentes junto
    O = np.array([0, 0, -0.25])
    Rr = 0.9
    for i in range(4):
        a = math.tau * i / 4 + math.pi / 4
        d = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-math.sin(a), math.cos(a), 0])
        h = O + d * 0.78
        m.entrar(h, rot_eixo(t, -50))
        o = O - h
        lim = math.radians(43)
        p1 = np.array([-math.sin(a + lim), math.cos(a + lim), 0])
        p2 = np.array([math.sin(a - lim), -math.cos(a - lim), 0])
        for campo, r_ext, r_int in ((B, Rr, Rr - 0.13), (G, Rr - 0.115, Rr - 0.15)):
            m.esfera(campo, o, r_ext, op=TEMP_INICIO)
            m.esfera(campo, o, r_int, op=TEMP_SUBTRAIR)
            corte(m, campo, p1, o)
            corte(m, campo, p2, o)
            corte(m, campo, (0, 0, 1), o + np.array([0, 0, 0.08]))
            m.gravar(campo, 0.0)
        # dentes nas bordas laterais e na ponta do lóbulo, apontando para dentro
        for lado in (-1, 1):
            ang = a + lado * math.radians(39)
            for phi in np.radians([18, 32, 46, 60, 74]):
                p = o + Rr * 0.94 * np.array([math.sin(phi) * math.cos(ang), math.sin(phi) * math.sin(ang), -math.cos(phi)])
                dentro = nz(np.array([-math.cos(ang), -math.sin(ang), 0]) * math.cos(phi) + np.array([0, 0, -0.4]))
                lamina(m, D, p - dentro * 0.02, p + dentro * (0.2 - 0.02 * (phi > 1.0)), 0.05, 0.035, (0, 0, 1), k=0.02)
        ponta = o + Rr * 0.95 * np.array([math.sin(0.12) * math.cos(a), math.sin(0.12) * math.sin(a), -math.cos(0.12)])
        lamina(m, D, ponta, ponta + np.array([0, 0, -0.26]) - d * 0.06, 0.07, 0.045, t, k=0.03)
        m.sair()
    # sépalas recurvadas na nuca da vagem
    for i in range(6):
        a = math.tau * i / 6 + 0.3
        d = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-math.sin(a), math.cos(a), 0])
        pts = [d * 0.75 + np.array([0, 0, 0.75]), d * 1.05 + np.array([0, 0, 1.05]), d * 1.38 + np.array([0, 0, 1.0]), d * 1.58 + np.array([0, 0, 0.7])]
        folha_viva(m, F, pts, [0.16, 0.24, 0.16, 0.02], 0.04, t)
        haste(m, F, pts, [0.05, 0.045, 0.035, 0.01], eixo=t, achat=0.7)
    return m, (-1.95, -1.95, -1.95), (1.95, 1.95, 1.8), 0.014, {B: 9000, G: 2200, D: 2600, F: 2600, L: 500}, {D: 30}, {B: 1}


# =============================================================================
#  ESPORO — vagem de esporos à deriva: casca rugosa de gomos com poros
#  crateriformes acesos (pulsa) e uma coroa de espinhos curvos (gira).
#  Pivôs: corpo (pulso) e espinhos (raiz, que gira).
# =============================================================================
def esporo_corpo():
    m = Modelo(["placa", "junta", "luz"])
    P, J, L = "placa", "junta", "luz"
    # miolo escuro e couraça de 42 placas (células de Voronoi na esfera),
    # separadas por juntas fundas de borda viva
    m.esfera(J, (0, 0, 0), 1.0)
    dirs = fibonacci(42, 0.7)
    poros = set(range(1, 42, 3))
    for i, d in enumerate(dirs):
        viz = sorted(range(len(dirs)), key=lambda j: np.linalg.norm(dirs[j] - d))[1:8]
        m.esfera(P, (0, 0, 0), 1.09, op=TEMP_INICIO)
        for j in viz:
            # plano bissetor recuado: junta de 0.06 entre placas vizinhas
            n = nz(dirs[j] - d)
            corte(m, P, n, -n * 0.03)
        # mesa plana no topo de cada placa (placa lapidada, quina viva); por
        # dentro a placa é só uma telha sobre o miolo (sem cunhas até o centro)
        corte(m, P, d, d * 1.066)
        m.esfera(P, (0, 0, 0), 0.95, op=TEMP_SUBTRAIR)
        if i in poros:
            m.cilindro(P, d * 1.05, 0.12, 0.13, rot=base_y(d), op=TEMP_SUBTRAIR)
        m.gravar(P)
        R = base_y(d)
        m.toro(P, d * 1.066, 0.17, 0.011, rot=R, op=SUBTRAIR)
        if i in poros:
            m.toro(P, d * 1.08, 0.155, 0.03, rot=R)
            m.octaedro(L, d * 0.98, 0.14, rot=R @ rot_euler(y=45))
        else:
            for k_ in range(5):
                a = 2 * math.pi * k_ / 5 + i
                t1 = nz(np.cross(d, (0.3, 1, 0.2)))
                t2 = np.cross(d, t1)
                q = d * 1.066 + (t1 * math.cos(a) + t2 * math.sin(a)) * 0.1
                m.esfera(P, q + d * 0.006, 0.026, op=SUBTRAIR)
    return m, (-1.25, -1.25, -1.25), (1.25, 1.25, 1.25), 0.0085, {P: 16000, J: 1500, L: 1200}, {P: 36, L: 30}, {}

def esporo_espinhos():
    m = Modelo(["espinho", "oclusor"])
    E = "espinho"
    m.esfera("oclusor", (0, 0, 0), 1.05)
    for i, d in enumerate(fibonacci(14, 0.3)):
        t = nz(np.cross(d, (0.3, 1, 0.2)))
        pts = [d * 0.85, d * 1.15 + t * 0.02, d * 1.45 + t * 0.1, d * 1.75 + t * 0.24, d * 1.95 + t * 0.42]
        haste(m, E, pts, [0.14, 0.11, 0.075, 0.045, 0.01], eixo=t, achat=0.7)
        m.cilindro(E, d * 1.12, 0.03, 0.17, rot=base_y(d))
        for s in (-1, 1):
            b = pts[2] + np.cross(d, t) * 0.05 * s
            espinho(m, E, b, b + np.cross(d, t) * 0.14 * s + nz(pts[3] - pts[2]) * 0.1, 0.035, 0.025)
    return m, (-2.3, -2.3, -2.3), (2.3, 2.3, 2.3), 0.014, {E: 6500}, {E: 36}, {}

# =============================================================================
#  ÁGUA-VIVA — medusa bioluminescente: sino translúcido de canais radiais e
#  borda franjada em lapelas, quatro gônadas em ferradura acesas, bulbos na
#  margem, braços orais rendados e longos filamentos que arrastam.
#  Pivôs: sino (pulso) e tentaculos (gira devagar).
# =============================================================================
def agua_viva_sino():
    m = Modelo(["sino", "nucleo", "luz"])
    S, N, L = "sino", "nucleo", "luz"
    # sino oco de 16 gomos: caneluras côncavas entre costelas de quina viva
    m.elipsoide(S, (0, 0, 0), (1.7, 1.52, 1.7), op=TEMP_INICIO)
    m.elipsoide(S, (0, -0.12, 0), (1.56, 1.28, 1.56), op=TEMP_SUBTRAIR)
    corte(m, S, (0, -1, 0), (0, -0.06, 0))
    # bordo em 16 lapelas pontudas (entalhes em V)
    for i in range(16):
        a = math.tau * (i + 0.5) / 16
        u = np.array([math.cos(a), 0, math.sin(a)])
        tg = np.array([-u[2], 0, u[0]])
        Rv = np.stack([nz(tg + np.array([0, 1.0, 0])), nz(np.array([0, 1.0, 0]) - tg), u], axis=1)
        m.caixa(S, u * 1.66 + np.array([0, -0.1, 0]), (0.16, 0.16, 0.4), rot=Rv, op=TEMP_SUBTRAIR)
    m.gravar(S)
    for i in range(16):
        a = math.tau * (i + 0.5) / 16
        pts = []
        for t in np.linspace(0.1, 0.97, 9):
            ang = t * math.pi * 0.5
            pts.append(np.array([math.cos(a) * math.sin(ang) * 1.82, math.cos(ang) * 1.62 - 0.04, math.sin(a) * math.sin(ang) * 1.82]))
        tubo_sup(m, S, pts, [0.06 + 0.11 * t for t in np.linspace(0, 1, 9)], k=0.0, op=SUBTRAIR)
    # canais radiais acesos no fundo das caneluras e bulbos na margem
    for i in range(16):
        a = math.tau * (i + 0.5) / 16
        pts = []
        for t in np.linspace(0.1, 0.97, 9):
            ang = t * math.pi * 0.5
            pts.append(np.array([math.cos(a) * math.sin(ang) * 1.66, math.cos(ang) * 1.48 - 0.04, math.sin(a) * math.sin(ang) * 1.66]))
        tubo_sup(m, L, pts, [0.022] * 9, k=0.0)
        b = np.array([math.cos(a - math.tau / 32) * 1.62, -0.12, math.sin(a - math.tau / 32) * 1.62])
        m.octaedro(L, b, 0.07)
    # coroa do ápice: placa lapidada
    gema(m, S, (0, 1.5, 0), 0.32, altura_mesa=0.5)
    # gônadas: quatro lâminas em ferradura (trevo visto de cima) e estômago lapidado
    for i in range(4):
        a = math.tau * i / 4 + math.pi / 4
        c = np.array([0.5 * math.cos(a), 0.86, 0.5 * math.sin(a)])
        arco = []
        for u in np.linspace(-1, 1, 9):
            b = a + math.pi + u * math.radians(125)
            arco.append(c + np.array([math.cos(b) * 0.25, 0.0, math.sin(b) * 0.25]))
        ws = [0.04, 0.07, 0.085, 0.09, 0.09, 0.09, 0.085, 0.07, 0.04]
        for j in range(8):
            aleta(m, N, arco[j], arco[j + 1], ws[j], ws[j + 1], (0, 1, 0), 0.09, k=0.0, suave=0.0)
    gema(m, N, (0, 0.6, 0), 0.32, altura_mesa=0.45)
    return m, (-2.0, -0.4, -2.0), (2.0, 1.95, 2.0), 0.0125, {S: 14800, N: 2200, L: 2500}, {S: 32, N: 25, L: 25}, {}

def agua_viva_tentaculos():
    m = Modelo(["braco", "tentaculo", "oclusor"])
    B, T = "braco", "tentaculo"
    m.elipsoide("oclusor", (0, 0.6, 0), (1.7, 0.9, 1.7))
    # quatro braços orais: haste losangular com babados em lâmina serrilhada
    rng = np.random.default_rng(4)
    for i in range(4):
        a = math.tau * i / 4
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.array([-math.sin(a), 0, math.cos(a)])
        eixo = catmull([(0, 0.35, 0), d * 0.3 + np.array([0, -0.6, 0]), d * 0.5 + t * 0.15 + np.array([0, -1.5, 0]), d * 0.42 - t * 0.12 + np.array([0, -2.4, 0]), d * 0.62 + np.array([0, -3.0, 0])], 12)
        haste(m, B, eixo, list(np.linspace(0.14, 0.03, 12)), eixo=t, achat=0.7)
        for j in range(2, 11):
            p = eixo[j]
            f = 1.0 - j / 14
            dd = nz(eixo[j + 1] - eixo[j - 1])
            for lado in (-1, 1):
                fora = nz(t * lado + d * 0.3 * math.sin(j * 2.3))
                ponta = p + fora * (0.3 * f + 0.08) + dd * 0.06
                aleta(m, B, p, ponta, 0.11 * f + 0.03, 0.02, np.cross(fora, dd), 0.026, k=0.0, suave=0.0)
                espinho(m, B, ponta - fora * 0.03, ponta + fora * 0.06 + dd * 0.04, 0.03, 0.018)
    # filamentos longos de anéis (nematocistos), que arrastam ondulando
    for i in range(16):
        a = math.tau * (i + 0.5) / 16
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.array([-math.sin(a), 0, math.cos(a)])
        fase = rng.uniform(0, 6.28)
        L_ = 4.2 + rng.uniform(-0.5, 0.6)
        pts = []
        for j in range(12):
            u = j / 11
            pts.append(d * (1.52 - 0.35 * u) + t * 0.18 * math.sin(u * 7 + fase) + d * 0.12 * math.sin(u * 5 + fase * 1.3) + np.array([0, -0.08 - L_ * u, 0]))
        rr = np.linspace(0.055, 0.022, 12)
        for j in range(11):
            m.cone(T, pts[j], pts[j + 1], rr[j] * 0.78, rr[j + 1] * 0.9)
            m.cilindro(T, pts[j + 1], rr[j + 1] * 0.35, rr[j + 1] * 1.25, rot=base_y(pts[j + 1] - pts[j]))
    return m, (-2.1, -5.1, -2.1), (2.1, 0.5, 2.1), 0.016, {B: 9000, T: 6500}, {B: 30, T: 30}, {}

# =============================================================================
#  Quitina de arestas vivas — utilidades do "alto definido": placas com bordas
#  cortadas a prumo, segmentos com juntas encaixadas, covinhas e nervuras.
# =============================================================================
def placa(m, campo, formas, o, planos, k=0.0, furos=()):
    """Placa de quitina: casca 'o' acima das formas-base [(c, raios, k, rot)]
    recortada por semiespaços [(normal_para_fora, ponto)] — bordas a prumo,
    sem arredondar. 'furos' = [(c, raios, rot)] escavados na própria placa."""
    inflado(m, campo, formas, o)
    for n, p in planos:
        corte(m, campo, nz(n), p)
    for c, r, rot in furos:
        m.elipsoide(campo, c, r, rot=rot, op=TEMP_SUBTRAIR)
    return m.gravar(campo, k)


def segmento(m, campo, a, b, r1, r2, aro=1.16, achatar=None, k=0.0, lados=0):
    """Segmento articulado de arestas vivas: tronco afunilado cortado reto nas
    duas pontas, terminando num aro saliente (a peça seguinte encaixa por
    dentro e a junta fica à vista). achatar=(eixo, fração): duas faces planas
    ao longo do segmento, que viram quilhas de quina viva. lados>=5: o tronco
    vira um prisma afunilado de tantas faces (seção poligonal, quilhas em
    todo o comprimento); o aro da ponta continua inteiro."""
    a = np.array(a, float)
    b = np.array(b, float)
    d = nz(b - a)
    L = np.linalg.norm(b - a)
    ext = L + max(r1, r2) * aro * 1.5
    b9 = b - d * L * 0.1
    m.cone(campo, a, b9, r1, r2, op=TEMP_INICIO)
    if lados >= 5:
        X = perpendicular(d)
        Y = np.cross(d, X)
        c = math.cos(math.pi / lados)
        for i in range(lados):
            th = 2 * math.pi * (i + 0.5) / lados
            u = math.cos(th) * X + math.sin(th) * Y
            p0 = a + u * r1 * c
            nn = nz(np.cross(np.cross(d, u), b9 + u * r2 * c - p0))
            if nn.dot(u) < 0:
                nn = -nn
            corte(m, campo, nn, p0, ext=ext)
    m.cone(campo, b - d * min(L * 0.2, r2 * 1.4), b, r2, r2 * aro, op=TEMP_UNIR)
    corte(m, campo, d, b, ext=ext)
    corte(m, campo, -d, a, ext=ext)
    if achatar is not None:
        e, f = achatar
        e = np.array(e, float)
        e = nz(e - d * e.dot(d))
        rr = max(r1, r2) * f
        corte(m, campo, e, a + e * rr, ext=ext)
        corte(m, campo, -e, a - e * rr, ext=ext)
    return m.gravar(campo, k)


def perpendicular(d, pref=(0, 1, 0)):
    """Um eixo perpendicular a d (o mais próximo possível de 'pref')."""
    d = nz(d)
    u = np.array(pref, float)
    u = u - d * u.dot(d)
    if np.linalg.norm(u) < 1e-4:
        u = np.array([1.0, 0, 0]) - d * d[0]
    return nz(u)


def espinho(m, campo, base, ponta, largura, esp=None, eixo=None, k=0.0):
    """Espinho de seção losangular (lâmina afiada nas quatro quinas)."""
    base = np.array(base, float)
    ponta = np.array(ponta, float)
    eixo = perpendicular(ponta - base) if eixo is None else perpendicular(ponta - base, eixo)
    return lamina(m, campo, base, ponta, largura, esp or largura * 0.6, eixo, k=k)


def pontos_superficie(m, campo, c, raios, rot, n, filtro, semente=0.0):
    """Pontos bem espalhados (Fibonacci) sobre uma elipsoide de referência,
    filtrados e levados até a superfície atual do campo."""
    R = np.eye(3) if rot is None else np.array(rot, float)
    c = np.array(c, float)
    pts = [c + R @ (d * np.array(raios, float)) for d in fibonacci(n, semente)]
    pts = [p for p in pts if filtro(p)]
    if not pts:
        return np.zeros((0, 3)), np.zeros((0, 3))
    return projetar(m, campo, pts)


def pontuar(m, campo, pts, nrm, raio, fora=0.3):
    """Pontuação da carapaça: covinhas de borda viva."""
    for p, n in zip(pts, nrm):
        m.esfera(campo, p + n * raio * fora, raio, op=SUBTRAIR)


def nervura(m, campo, ctrl, r, n=12, afundar=0.35):
    """Nervura saliente que acompanha a superfície do campo."""
    c, _ = projetar(m, campo, ctrl)
    pts, ns = projetar(m, campo, catmull(list(c), n))
    tubo_sup(m, campo, list(pts - ns * r * afundar), [r] * len(pts), k=0.0)
    return pts, ns


def facetas(m, campo, c, raios, rot, n, raio, fora, filtro=None, semente=0.0):
    """Superfície facetada (olho composto, célula de favo): covinhas
    sobrepostas numa elipsoide conhecida — sobram cristas vivas entre elas."""
    R = np.eye(3) if rot is None else np.array(rot, float)
    c = np.array(c, float)
    rr = np.array(raios, float)
    for d in fibonacci(n, semente):
        if filtro is not None and not filtro(d):
            continue
        p = c + R @ (d * rr)
        nn = nz(R @ (d / rr))
        m.esfera(campo, p + nn * raio * fora, raio, op=SUBTRAIR)


def gema(m, campo, c, raio, altura_mesa=0.72, coroa=35.0, pavilhao=48.0, lados=8, op_k=0.0):
    """Gema lapidada (bipirâmide de 'lados' faces com mesa): só quinas vivas."""
    c = np.array(c, float)
    m.esfera(campo, c, raio * 2.2, op=TEMP_INICIO)
    for i in range(lados):
        a = 2 * math.pi * i / lados
        b = a + math.pi / lados
        for ang, fase in ((coroa, a), (-pavilhao, b)):
            f = math.radians(ang)
            n = np.array([math.cos(fase) * math.cos(f), math.sin(f), math.sin(fase) * math.cos(f)])
            corte(m, campo, n, c + n * raio * 0.82, ext=raio * 2.5)
        n = np.array([math.cos(a), 0, math.sin(a)])
        corte(m, campo, n, c + n * raio, ext=raio * 2.5)
    corte(m, campo, (0, 1, 0), c + np.array([0, raio * altura_mesa, 0]), ext=raio * 2.5)
    return m.gravar(campo, op_k)


def capsula(m, campo, c, raios, planos, o=0.0, extra=(), furos=(), k=0.0):
    """Cápsula lapidada: elipsoide (inchada de 'o') cortada pelas faces
    [(normal unitária, ponto)] — também afastadas de 'o', para as placas
    acompanharem as faces — e pelos semiespaços extras."""
    m.elipsoide(campo, c, tuple(r + o for r in raios), op=TEMP_INICIO)
    for n, p in planos:
        corte(m, campo, n, np.array(p, float) + n * o)
    for n, p in extra:
        corte(m, campo, nz(n), p)
    for c2, r2, rot in furos:
        m.elipsoide(campo, c2, r2, rot=rot, op=TEMP_SUBTRAIR)
    return m.gravar(campo, k)


def haste(m, campo, pts, raios, eixo=(1, 0, 0), achat=0.62, k=0.0):
    """Chifre/haste de seção losangular ao longo de uma curva: cada trecho é
    um cone preso num losango (quatro quilhas vivas que correm pela peça)."""
    for i in range(len(pts) - 1):
        a = np.array(pts[i], float)
        b = np.array(pts[i + 1], float)
        d = nz(b - a)
        u = perpendicular(d, eixo)
        v = np.cross(d, u)
        r = raios[i]
        m.cone(campo, a, b, raios[i], raios[i + 1], op=TEMP_INICIO)
        for su in (-1, 1):
            for sv in (-1, 1):
                n = su * u / r + sv * v / (r * achat)
                nn = np.linalg.norm(n)
                corte(m, campo, n / nn, a + n / (nn * nn), ext=np.linalg.norm(b - a) + r * 1.5)
        m.gravar(campo, k)


def anel_facetado(m, campo, secoes, n, o=0.0):
    """Casca de quitina de faces planas: tronco de pirâmide de n faces entre
    seções elípticas consecutivas [(centro, rx, ry)] (cada seção perpendicular
    ao eixo que a liga à próxima). Quinas vivas entre as faces, crista viva
    entre os trechos e quilha no dorso e no ventre. 'o' afasta todas as faces
    (placa que veste a de baixo). Abre um grupo TEMP_INICIO: quem chama corta
    as bordas e grava."""
    cs = [np.array(sc[0], float) for sc in secoes]
    rmax = max(max(sc[1], sc[2]) for sc in secoes) + o
    folga = rmax * 1.3 / math.cos(math.pi / n)
    d_tot = nz(cs[-1] - cs[0])
    mar = rmax * 0.3
    m.cone(campo, cs[0] - d_tot * mar, cs[-1] + d_tot * mar, folga, folga, op=TEMP_INICIO)
    ext = float(np.linalg.norm(cs[-1] - cs[0])) + mar + rmax * 0.4
    for (c0, rx0, ry0), (c1, rx1, ry1) in zip(secoes[:-1], secoes[1:]):
        c0 = np.array(c0, float)
        c1 = np.array(c1, float)
        d = nz(c1 - c0)
        X = nz(np.array([1.0, 0, 0]) - d * d[0])
        Y = np.cross(d, X)
        for k in range(n):
            th = math.pi / 2 + 2 * math.pi * (k + 0.5) / n
            u = math.cos(th) * X + math.sin(th) * Y
            p0 = c0 + u * (math.hypot(rx0 * math.cos(th), ry0 * math.sin(th)) + o)
            p1 = c1 + u * (math.hypot(rx1 * math.cos(th), ry1 * math.sin(th)) + o)
            nn = nz(np.cross(np.cross(d, u), p1 - p0))
            if nn.dot(u) < 0:
                nn = -nn
            corte(m, campo, nn, p0, ext=ext)


def gaster_telescopico(m, Q, O, ctrl, tergitos, esc=1.0, faixa=0.42, pontos=520, losango=True, espiraculos=True, semente=0.0,
                       eixo=None, faces=12):
    """Abdômen de tergitos telescópicos: cada anel é uma casca poligonal de
    faces planas (anel_facetado) com crista na frente da faixa, cortada a
    prumo nas bordas; a borda de trás (mais larga) cobre a frente do seguinte.
    Faixa de ouro (campo O) no terço de trás com entalhe em losango, rebordo
    de quina viva na borda, linha pleural, espiráculos e pontuação.
    eixo = (em, comprimento) pronto, no lugar da curva 'ctrl'.
    Devolve (em, comprimento)."""
    if eixo is not None:
        em, total = eixo
    else:
        pts = np.array(catmull(ctrl, 400))
        s_ac = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
        total = s_ac[-1]

        def em(si):
            i = int(np.clip(np.searchsorted(s_ac, si), 1, len(s_ac) - 2))
            return pts[i], nz(pts[i + 1] - pts[i - 1])
    for i, (s0, s1, rx, ry, sc, ly) in enumerate(tergitos):
        a, da = em(s0)
        b, db = em(s1)
        c, dc = em(sc)
        R = base_y(dc, (1, 0, 0))
        sb = s1 - (s1 - s0) * faixa
        pb, dbb = em(sb)

        def f(si, sc=sc, ly=ly):
            return math.sqrt(max(1 - ((si - sc) / ly) ** 2, 0.05))
        sm = (s0 + sb) * 0.5
        secoes = [(a, rx * f(s0), ry * f(s0)), (em(sm)[0], rx * f(sm), ry * f(sm)), (pb, rx * f(sb), ry * f(sb)),
                  (b, rx * f(s1), ry * f(s1))]
        anel_facetado(m, Q, secoes, faces)
        corte(m, Q, -da, a)
        corte(m, Q, db, b)
        m.gravar(Q)
        cima = nz(np.cross(dbb, (1, 0, 0)))
        if cima[1] < 0:
            cima = -cima
        e = 0.009 * esc
        if O is not None:
            anel_facetado(m, O, secoes[2:], faces, o=e)
            corte(m, O, -dbb, pb)
            corte(m, O, db, b + db * 0.004 * esc)
            if losango:
                lo = (0.11 + 0.06 * rx / esc) * esc
                m.caixa(O, pb + cima * ry * 1.2, (lo, lo, 0.5 * esc), rot=base_y(cima, (1, 0, 0)) @ rot_euler(y=45), op=TEMP_SUBTRAIR)
                for s in (-1, 1):
                    m.octaedro(O, pb + np.array([rx * 0.98 * s, 0, 0]) - cima * ry * 0.15, (0.09 * rx + 0.03 * esc) * 1.35,
                               rot=base_y(dbb, (1, 0, 0)), op=TEMP_SUBTRAIR)
            m.gravar(O)
            # rebordo: degrau de quina viva acompanhando a borda de trás
            sr = s1 - 0.05 * esc
            pr, dr = em(sr)
            anel_facetado(m, O, [(pr, rx * f(sr), ry * f(sr)), (b, rx * f(s1), ry * f(s1))], faces, o=e + 0.007 * esc)
            corte(m, O, -dr, pr)
            corte(m, O, db, b + db * 0.004 * esc)
            m.gravar(O)
        for s in (-1, 1):
            ctrl_l = []
            for t in np.linspace(0.08, 0.92, 4):
                p, d = em(s0 + (s1 - s0) * t)
                ctrl_l.append(p + np.array([rx * s, 0, 0]) - cima * ry * 0.45)
            costura(m, Q, None, ctrl_l, r_sulco=0.016 * esc, n=10)
            if espiraculos and 0 < i < len(tergitos) - 1:
                p, d = em(s0 + (s1 - s0) * 0.3)
                ps, ns = projetar(m, Q, [p + np.array([rx * s, 0, 0]) + cima * ry * 0.1])
                m.elipsoide(Q, ps[0] - ns[0] * 0.004 * esc, (0.03 * esc, 0.046 * esc, 0.028 * esc), rot=base_y(d, ns[0]), op=SUBTRAIR)
                m.toro(O or Q, ps[0], 0.04 * esc, 0.01 * esc, rot=base_y(ns[0]))
        if pontos:
            def filtro(p, c=c, dc=dc, sc=sc, s0=s0, sb=sb, cima=cima, ry=ry):
                t = (p - c).dot(dc) + sc
                return s0 + 0.05 * esc < t < sb - 0.03 * esc and (p - c).dot(cima) > -0.4 * ry
            pp, ns = pontos_superficie(m, Q, c, (rx, ly, ry), R, int(pontos * rx / esc), filtro, semente=semente + i * 0.37)
            pontuar(m, Q, pp, ns, 0.019 * esc)
    return em, total


def perna_inseto(m, Q, O, J, q, raios, tarso_dir, n_tarsos=5, ln_tarso=0.1, esc=1.0, espinhos=4, garra=True):
    """Pata articulada de arestas vivas: coxa, trocânter (junta escura), fêmur
    quilhado, tíbia (campo O) com espinhos e esporões, tarsômeros encaixados
    e garras. q = [q0..q4] (raiz, coxa, trocânter, joelho, tornozelo)."""
    q0, q1, q2, q3, q4 = [np.array(p, float) for p in q]
    rc, rt, rf, rti = raios
    segmento(m, Q, q0, q1, rc, rc * 0.78, aro=1.12, lados=6)
    segmento(m, J, q1, q2, rt, rt * 0.95, aro=1.1)
    dfe = nz(q3 - q2)
    lado = perpendicular(dfe, (0, 1, 0))
    segmento(m, Q, q2, q3, rf, rf * 0.8, aro=1.18, achatar=(np.cross(dfe, lado), 0.72), lados=6)
    tubo_sup(m, Q, [q2 + (q3 - q2) * t + lado * rf * 0.78 for t in (0.12, 0.5, 0.88)], [0.15 * rf] * 3)
    dt = nz(q4 - q3)
    segmento(m, O, q3, q4, rti, rti * 0.9, aro=1.2, achatar=(np.cross(dt, perpendicular(dt, (0, 1, 0))), 0.75), lados=6)
    fora = perpendicular(dt, (q3 - q0) * np.array([1.0, 0, 0]) + np.array([0, 0, 0.001]))
    for t in np.linspace(0.3, 0.86, espinhos):
        b = q3 + (q4 - q3) * t + fora * rti * 0.8
        espinho(m, Q, b, b + fora * rti * 1.2 + dt * rti * 0.8, rti * 0.45, rti * 0.32, eixo=dt)
    for s2 in (-1, 1):
        b = q4 + perpendicular(dt, (0, 0, 1)) * rti * 0.5 * s2
        espinho(m, Q, b, b + dt * rti * 2.0 + perpendicular(dt, (0, 0, 1)) * rti * 0.6 * s2, rti * 0.42, rti * 0.3)
    p = q4
    td = nz(tarso_dir)
    r = rti * 0.72
    for i in range(n_tarsos):
        ln = ln_tarso * (1 - 0.08 * i)
        segmento(m, O, p, p + td * ln, r * 0.8, r, aro=1.16)
        p = p + td * ln
        r *= 0.93
    if garra:
        lat = perpendicular(td, (0, 0, 1))
        for s2 in (-1, 1):
            g1 = p + lat * r * 0.6 * s2
            g2 = g1 + td * r * 1.8 + lat * r * 0.8 * s2
            espinho(m, Q, g1, g2 - perpendicular(td, (1, 0, 0)) * r * 0.9, r * 0.55, r * 0.4)
    return p


# =============================================================================
#  VESPA-RAINHA — chefe de Verdânia. Esculpida em escala 1:5 (o jogo aumenta
#  5x): mesmas medidas, pivôs e pontos fracos de Modelos.chefe_vespa().
#  Cápsula da cabeça facetada com clípeo dentado, mandíbulas serrilhadas,
#  antenas cotoveladas de 12 artículos, olhos compostos de ~400 facetas,
#  tórax de placas sobrepostas (pronoto, mesoscuto, escutelo, pleuras),
#  gáster telescópico de seis tergitos com faixas de ouro e manchas em
#  losango, ferrão de três bainhas e lanceta farpada, asas venadas, coroa de
#  espinhos com gema lapidada, glândulas de veneno engaioladas.
#  Peças: cabeca, torax, gaster (raiz); olho_d/e, saco_d/e, coroa, asa1_d/e,
#  asa2_d/e (pivôs).
# =============================================================================
R_OLHO = np.array([0.54, 0.32, -1.84])
R_SACO = np.array([1.12, -0.24, 0.90])
R_COROA = np.array([0.0, 0.92, -1.30])
N_OLHO = nz((0.82, 0.12, -0.56))
RAIOS_OLHO = (0.22, 0.36, 0.26)
FORMA_TORAX = [((0, 0.06, 0.0), (0.72, 0.66, 0.86), 0.0, None),
               ((0, 0.04, -0.74), (0.44, 0.42, 0.33), 0.14, None)]
CAB_C = np.array([0.0, 0.1, -1.55])
CAB_R = (0.64, 0.56, 0.46)
PLANOS_CABECA = [(nz((0, 0.15, -1)), np.array([0, 0.1, -1.95])),
                 (nz((0.75, -0.6, -0.1)), np.array([0.3, -0.25, -1.6])),
                 (nz((-0.75, -0.6, -0.1)), np.array([-0.3, -0.25, -1.6])),
                 (nz((0, 1, 0.2)), np.array([0, 0.62, -1.55])),
                 (np.array([0, 0, 1.0]), np.array([0, 0, -1.16]))]


def _r_olho():
    return base_y((0, 1, 0), N_OLHO)


def _capsula(m, campo, o, planos_extra=(), furos=(), k=0.0):
    """Cápsula facetada da cabeça inchada de 'o' (as faces acompanham as da
    cabeça) e recortada pelos semiespaços extras."""
    m.elipsoide(campo, CAB_C, tuple(r + o for r in CAB_R), op=TEMP_INICIO)
    for n, p in PLANOS_CABECA:
        corte(m, campo, n, p + n * o)
    for n, p in planos_extra:
        corte(m, campo, nz(n), p)
    for c, r, rot in furos:
        m.elipsoide(campo, c, r, rot=rot, op=TEMP_SUBTRAIR)
    return m.gravar(campo, k)


def rainha_cabeca():
    m = Modelo(["quitina", "ouro", "junta", "luz"])
    Q, O, J, L = "quitina", "ouro", "junta", "luz"
    Ro = _r_olho()
    # cápsula da cabeça: elipsoide lapidada em cinco faces (rosto plano,
    # bochechas em cunha, vértice e nuca planos)
    _capsula(m, Q, 0.0)
    # clípeo de ouro em escudo, com dois dentes no bordo
    _capsula(m, O, 0.03, [((0, 1, 0), np.array([0, -0.03, 0])), ((0, -1, 0), np.array([0, -0.46, 0])),
                          ((1, -0.3, 0), np.array([0.3, -0.03, 0])), ((-1, -0.3, 0), np.array([-0.3, -0.03, 0])),
                          ((0, 0, 1), np.array([0, 0, -1.8]))])
    m.caixa(O, (0, -0.47, -1.96), (0.075, 0.075, 0.2), rot=rot_euler(z=45), op=SUBTRAIR)
    m.caixa(Q, (0, -0.47, -1.96), (0.06, 0.06, 0.2), rot=rot_euler(z=45), op=SUBTRAIR)
    # sulco que separa o clípeo da fronte, com filete aceso
    costura(m, O, L, [(-0.3, -0.02, -1.93), (0, -0.04, -1.98), (0.3, -0.02, -1.93)], r_sulco=0.016, r_luz=0.008, n=14)
    # carena da fronte e bases das antenas (anéis vivos em covas)
    m.caixa(Q, (0, 0.17, -1.985), (0.014, 0.2, 0.03), rot=rot_euler(x=-8))
    for s in (-1, 1):
        sc = np.array([0.15 * s, 0.15, -1.975])
        m.esfera(Q, sc + np.array([0, 0, -0.02]), 0.05, op=SUBTRAIR)
        m.cilindro(O, sc, 0.018, 0.068, arred=0.004, rot=base_y((0, 0.15, -1)))
        m.cilindro(O, sc + np.array([0, 0.003, -0.02]), 0.03, 0.045, op=SUBTRAIR, rot=base_y((0, 0.15, -1)))
    # vértice: três ocelos lapidados com aro
    for p in [(0, 0.6, -1.74), (0.1, 0.63, -1.6), (-0.1, 0.63, -1.6)]:
        p = np.array(p)
        m.octaedro(L, p + np.array([0, 0.015, 0]), 0.045, rot=rot_euler(y=45))
        m.cilindro(Q, p, 0.02, 0.055, arred=0.004, rot=base_y((0, 1, 0.2)))
        m.cilindro(Q, p + np.array([0, 0.02, 0]), 0.03, 0.04, op=SUBTRAIR, rot=base_y((0, 1, 0.2)))
    # genas de ouro atrás dos olhos e carena occipital
    ini = m.tamanho()
    _capsula(m, O, 0.03, [((0, 0, -1), np.array([0, 0, -1.74])), ((0, 0, 1), np.array([0, 0, -1.4])),
                          ((-1, 0, 0), np.array([0.4, 0, 0])), ((0, 1, 0), np.array([0, 0.42, 0])),
                          ((0, -1, 0), np.array([0, -0.2, 0]))])
    m.espelhar(ini)
    _capsula(m, Q, 0.032, [((0, 0, -1), np.array([0, 0, -1.25]))])
    # órbitas: o olho (pivô próprio) encaixa numa cova de borda viva
    for s in (-1, 1):
        S = np.diag([s, 1.0, 1.0])
        c = S @ (R_OLHO - N_OLHO * 0.1)
        rot = S @ Ro @ S
        for campo in (Q, O):
            m.elipsoide(campo, c, (0.235, 0.375, 0.275), rot=rot, op=SUBTRAIR)
    # nuca: membrana cervical (junta) com anéis
    m.cone(J, (0, 0.06, -1.24), (0, 0.04, -0.98), 0.2, 0.22)
    # pontuação da cápsula (vértice e bochechas)
    pts, ns = pontos_superficie(m, Q, CAB_C, CAB_R, None, 900,
                                lambda p: (p[1] > 0.3 and abs(p[0]) < 0.5 and p[2] > -1.85) or
                                          (abs(p[0]) > 0.35 and p[2] > -1.72 and p[1] < 0.2 and p[1] > -0.3),
                                semente=0.7)
    pontuar(m, Q, pts, ns, 0.017)
    # labro sob o clípeo
    m.caixa(O, (0, -0.5, -1.9), (0.13, 0.022, 0.08), arred=0.004, rot=rot_euler(x=-22))
    # mandíbulas serrilhadas (lâminas de seção hexagonal, fio vivo, dentes
    # no bordo interno)
    ini = m.tamanho()
    pm = [np.array(p) for p in [(0.22, -0.37, -1.84), (0.34, -0.47, -1.99), (0.32, -0.55, -2.18), (0.19, -0.6, -2.34), (0.03, -0.61, -2.43)]]
    wm = [0.12, 0.11, 0.09, 0.06, 0.018]
    em = [0.1, 0.085, 0.07, 0.05, 0.03]
    nm = nz((0.2, 1, 0.1))
    segmento(m, J, (0.17, -0.3, -1.78), pm[0], 0.09, 0.08, aro=1.1)
    for i in range(4):
        gume(m, O, pm[i], pm[i + 1], wm[i], wm[i + 1], nm, em[i])
    curva = catmull(pm, 30)
    for t in (0.34, 0.5, 0.64, 0.77, 0.88):
        i = int(t * 29)
        p = curva[i]
        tg = nz(curva[i + 1] - curva[i - 1])
        dentro = nz(np.cross(nm, tg))
        if dentro.dot(np.array([0, -0.56, -2.05]) - p) < 0:
            dentro = -dentro
        w = np.interp(t, np.linspace(0, 1, 5), wm)
        base = p + dentro * w * 0.55
        espinho(m, O, base, base + dentro * 0.09 - tg * 0.035, 0.05, 0.035, eixo=tg)
    # quilha da mandíbula (aresta superior viva)
    tubo_sup(m, Q, [p + nm * 0.035 for p in curva[2:24:3]], [0.014] * 8)
    m.espelhar(ini)
    # antenas cotoveladas: escapo de ouro, pedicelo e 10 flagelômeros
    ini = m.tamanho()
    sc = np.array([0.15, 0.15, -1.975])
    esc = np.array([0.24, 0.57, -2.16])
    segmento(m, O, sc + np.array([0, 0, 0.03]), esc, 0.034, 0.044, aro=1.15, achatar=((1, 0, 0), 0.82))
    ped = esc + np.array([0.035, 0.07, -0.06])
    segmento(m, Q, esc, ped, 0.03, 0.036, aro=1.12)
    fl = catmull([ped, (0.4, 0.8, -2.33), (0.6, 0.97, -2.4), (0.8, 1.04, -2.32), (0.97, 1.0, -2.16)], 11)
    for i in range(10):
        r1 = 0.033 - 0.0012 * i
        segmento(m, Q, fl[i], fl[i + 1], r1 * 0.85, r1, aro=1.12)
    espinho(m, Q, fl[-1], fl[-1] + nz(fl[-1] - fl[-2]) * 0.06, 0.028, 0.028)
    m.espelhar(ini)
    return m, (-1.1, -0.78, -2.58), (1.1, 1.14, -0.95), 0.007, {Q: 15000, O: 7000, J: 800, L: 600}, {Q: 38, O: 38}, {}


def rainha_torax():
    m = Modelo(["quitina", "ouro", "junta", "luz"])
    Q, O, J, L = "quitina", "ouro", "junta", "luz"
    G = 0.014
    F = FORMA_TORAX
    # miolo (membranas escuras que aparecem nas juntas)
    for c, r, k, rot in F:
        m.elipsoide(J, c, r, k=k, rot=rot)
    # pronoto em colar de ouro com carena viva na frente
    placa(m, O, F, 0.045, [((0, 0, 1), (0, 0, -0.47 - G)), ((0, 0, -1), (0, 0, -1.04)), ((0, -1, 0), (0, -0.34, 0))])
    placa(m, O, F, 0.07, [((0, 0, 1), (0, 0, -0.97)), ((0, 0, -1), (0, 0, -1.04)), ((0, -1, 0), (0, -0.3, 0))])
    # mesoscuto (escudo dorsal) com sulco mediano aceso e notaulos
    placa(m, Q, F, 0.045, [((0, 0, -1), (0, 0, -0.47 + G)), ((0, 0, 1), (0, 0, 0.36 - G)), ((0, -1, 0), (0, 0.22, 0))])
    costura(m, Q, L, [(0, 0.8, -0.44), (0, 0.8, -0.05), (0, 0.76, 0.33)], r_sulco=0.02, r_luz=0.01, n=16)
    for s in (-1, 1):
        costura(m, Q, None, [(0.3 * s, 0.7, -0.44), (0.18 * s, 0.78, -0.1), (0.08 * s, 0.78, 0.2)], r_sulco=0.013, n=12)
    # escutelo e metanoto de ouro
    placa(m, O, F, 0.058, [((0, 0, -1), (0, 0, 0.36 + G)), ((0, 0, 1), (0, 0, 0.6 - G)), ((0, -1, 0), (0, 0.3, 0)),
                           ((1, 0, 0.25), (0.4, 0, 0.36)), ((-1, 0, 0.25), (-0.4, 0, 0.36))])
    placa(m, O, F, 0.04, [((0, 0, -1), (0, 0, 0.6 + G)), ((0, 0, 1), (0, 0, 0.7 - G)), ((0, -1, 0), (0, 0.18, 0))])
    # propódeo (tampa traseira) com estrias transversais
    placa(m, Q, F, 0.04, [((0, 0, -1), (0, 0, 0.7 + G)), ((0, -1, 0), (0, -0.4, 0))])
    for z in (0.76, 0.82, 0.875):
        h = math.sqrt(max(1 - (z / 0.9) ** 2, 0.02))
        nervura(m, Q, [(-0.7 * h, 0.06 + 0.25 * h, z), (0, 0.06 + 0.7 * h, z), (0.7 * h, 0.06 + 0.25 * h, z)], 0.012, n=14)
    # pleuras (laterais) e esterno
    ini = m.tamanho()
    placa(m, Q, F, 0.04, [((0, 1, 0), (0, 0.22 - G, 0)), ((0, -1, 0), (0, -0.42 + G, 0)), ((0, 0, -1), (0, 0, -0.47 + G)),
                          ((0, 0, 1), (0, 0, 0.36 - G)), ((-1, 0, 0), (0.12, 0, 0))])
    placa(m, Q, F, 0.04, [((0, 1, 0), (0, 0.18 - G, 0)), ((0, -1, 0), (0, -0.42 + G, 0)), ((0, 0, -1), (0, 0, 0.36 + G)),
                          ((0, 0, 1), (0, 0, 0.7 - G)), ((-1, 0, 0), (0.12, 0, 0))])
    m.espelhar(ini)
    placa(m, Q, F, 0.03, [((0, 1, 0), (0, -0.42 - G, 0))])
    for s in (-1, 1):
        costura(m, Q, None, [(0.66 * s, 0.1, -0.4), (0.7 * s, -0.08, -0.08), (0.6 * s, -0.36, 0.28)], r_sulco=0.014, n=12)
    # pontuação do mesoscuto e das pleuras
    pts, ns = pontos_superficie(m, Q, (0, 0.06, 0), (0.76, 0.7, 0.9), None, 1400,
                                lambda p: (p[1] > 0.3 and -0.42 < p[2] < 0.3 and abs(p[0]) > 0.05) or
                                          (abs(p[0]) > 0.45 and -0.4 < p[2] < 0.3 and -0.36 < p[1] < 0.16),
                                semente=0.3)
    pontuar(m, Q, pts, ns, 0.018)
    # pedestais das asas (escleritos axilares) e tégulas de ouro
    ini = m.tamanho()
    for zp in (-0.3, 0.3):
        segmento(m, Q, (0.44, 0.38, zp), (0.58, 0.69, zp), 0.13, 0.085, aro=1.22, achatar=((0, 0, 1), 0.8))
    m.elipsoide(O, (0.6, 0.6, -0.4), (0.13, 0.08, 0.18), op=TEMP_INICIO)
    corte(m, O, (0, -1, 0), (0, 0.585, 0))
    m.gravar(O)
    # suportes das glândulas de veneno (pivôs saco_d/e)
    segmento(m, Q, (0.5, -0.2, 0.62), R_SACO + np.array([-0.24, 0, -0.02]), 0.1, 0.075, aro=1.25, achatar=((0, 1, 0), 0.7))
    # seis patas que pendem para trás: coxa, trocânter, fêmur quilhado, tíbia
    # de ouro com espinhos e esporões, cinco tarsômeros e garras
    for j, z0 in enumerate((-0.36, 0.04, 0.42)):
        dz = (-0.1, 0.08, 0.26)[j]
        q0 = np.array([0.36, -0.42, z0])
        q1 = np.array([0.55, -0.72, z0 + 0.03])
        q2 = np.array([0.66, -0.82, z0 + 0.05])
        q3 = np.array([1.05, -0.9, z0 + 0.12 + dz * 0.5])
        q4 = q3 + np.array([0.08, -0.4, 0.24 + dz * 0.4])
        perna_inseto(m, Q, O, J, [q0, q1, q2, q3, q4], (0.15, 0.09, 0.09, 0.062), (0.04, -0.55, 0.85),
                     n_tarsos=5, ln_tarso=0.09, esc=1.0, espinhos=4)
    m.espelhar(ini)
    return m, (-1.4, -1.78, -1.2), (1.4, 0.86, 1.62), 0.0085, {Q: 21000, O: 8000, J: 1500, L: 500}, {Q: 38, O: 38}, {}


def _gaster_eixo():
    pts = catmull([(0, -0.08, 0.98), (0, -0.2, 1.68), (0, -0.46, 2.52), (0, -0.84, 3.33), (0, -1.2, 3.92)], 400)
    pts = np.array(pts)
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])

    def em(si):
        i = int(np.clip(np.searchsorted(s, si), 1, len(s) - 2))
        return pts[i], nz(pts[i + 1] - pts[i - 1])
    return em, s[-1]


# tergitos: (início, fim, raio_x, raio_vertical, centro, meio-comprimento)
TERGITOS = [(0.0, 0.62, 0.74, 0.66, 0.5, 0.56), (0.52, 1.25, 0.86, 0.76, 1.0, 0.62), (1.15, 1.8, 0.8, 0.7, 1.55, 0.85),
            (1.7, 2.3, 0.72, 0.63, 2.07, 0.75), (2.2, 2.72, 0.62, 0.55, 2.52, 0.65), (2.62, 3.05, 0.48, 0.42, 2.75, 0.42)]


def rainha_gaster():
    m = Modelo(["quitina", "ouro", "junta", "luz", "veneno"])
    Q, O, J, L, V = "quitina", "ouro", "junta", "luz", "veneno"
    em, total = _gaster_eixo()
    # pecíolo (cintura) articulado
    segmento(m, J, (0, -0.02, 0.8), (0, -0.07, 1.04), 0.11, 0.12, aro=1.1)
    segmento(m, Q, (0, -0.05, 0.92), (0, -0.1, 1.1), 0.13, 0.15, aro=1.25)
    # tergitos facetados (casca poligonal de 14 faces, crista na faixa de
    # ouro, rebordo na borda), linha pleural e espiráculos; faces lisas (a
    # pontuação viraria manchas depois da decimação nesta escala)
    gaster_telescopico(m, Q, O, None, TERGITOS, esc=1.0, faixa=0.42, pontos=0, eixo=(em, total), faces=14)
    # ferrão: três bainhas telescópicas e lanceta farpada com veneno aceso
    e, de = em(total - 0.02)
    ds = nz(np.array([0, -0.55, 1.0]))
    p = e - ds * 0.06
    for j, (ln, r1, r2, campo) in enumerate(((0.17, 0.2, 0.165, Q), (0.15, 0.15, 0.12, O), (0.13, 0.11, 0.085, Q))):
        segmento(m, campo, p, p + ds * ln, r1, r2, aro=1.16, achatar=((1, 0, 0), 0.86))
        p = p + ds * ln
    ponta = p + ds * 0.62
    lado = np.array([1.0, 0, 0])
    lamina(m, Q, p - ds * 0.04, ponta, 0.075, 0.05, lado)
    lamina(m, V, p + ds * 0.3, ponta + ds * 0.004, 0.044, 0.032, lado)
    for t in (0.12, 0.27, 0.42, 0.56):
        w = 0.075 * (1 - t) * 0.92
        for s in (-1, 1):
            b = p + ds * (0.62 * t) + lado * s * w
            espinho(m, Q, b - ds * 0.03, b - ds * 0.09 + lado * s * 0.035, 0.026, 0.018, eixo=ds)
    # fendas de veneno acesas nos dois últimos tergitos
    for s in (-1, 1):
        for (s0, s1, rx, ry, sc, ly) in TERGITOS[4:]:
            p, d = em((s0 + s1) * 0.5)
            q = p + np.array([rx * 0.92 * s, -0.05, 0])
            m.caixa(Q, q, (0.05, 0.016, 0.12), rot=base_y(d, (0, 1, 0)) @ rot_euler(), op=SUBTRAIR)
            m.caixa(V, q - np.array([0.03 * s, 0, 0]), (0.035, 0.012, 0.1), rot=base_y(d, (0, 1, 0)))
    return m, (-0.98, -2.02, 0.72), (0.98, 0.72, 4.92), 0.0085, {Q: 13000, O: 8000, J: 600, L: 200, V: 800}, {Q: 22, O: 22}, {}


def rainha_coroa():
    m = Modelo(["ouro", "quitina", "nucleo", "luz"])
    O, Q, N, L = "ouro", "quitina", "nucleo", "luz"
    # gema lapidada no centro (o núcleo do chefe)
    gema(m, N, (0, 0.0, 0), 0.235)
    # diadema octogonal de ouro assentado no alto da cabeça
    rx, rz = 0.34, 0.27
    m.caixa(O, (0, -0.36, 0), (0.5, 0.15, 0.5), op=TEMP_INICIO)
    for i in range(8):
        a = 2 * math.pi * i / 8
        n = np.array([math.cos(a), 0, math.sin(a)])
        d = math.hypot(rx * n[0], rz * n[2])
        corte(m, O, n, n * d)
    m.elipsoide(O, (0, -0.36, 0), (rx - 0.07, 0.4, rz - 0.07), op=TEMP_SUBTRAIR)
    m.gravar(O)
    m.cilindro(Q, (0, -0.42, 0), 0.06, 0.29, rot=None)
    # friso superior e inferior (degraus vivos) + joias acesas nas faces
    for y, o in ((-0.235, 0.02), (-0.49, 0.025)):
        m.caixa(O, (0, y, 0), (0.5, 0.022, 0.5), op=TEMP_INICIO)
        for i in range(8):
            a = 2 * math.pi * i / 8
            n = np.array([math.cos(a), 0, math.sin(a)])
            d = math.hypot(rx * n[0], rz * n[2]) + o
            corte(m, O, n, n * d)
        m.elipsoide(O, (0, y, 0), (rx - 0.07, 0.4, rz - 0.07), op=TEMP_SUBTRAIR)
        m.gravar(O)
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        n = np.array([math.cos(a), 0, math.sin(a)])
        d = math.hypot(rx * n[0], rz * n[2]) * math.cos(math.pi / 8)
        m.octaedro(L, n * d + np.array([0, -0.36, 0]), 0.04, rot=base_y((0, 1, 0), n) @ rot_euler(y=45))
    # espinhos da coroa: o da frente é o maior, com farpas laterais
    for i in range(7):
        a = -math.pi / 2 + 2 * math.pi * i / 7
        u = np.array([math.cos(a), 0, math.sin(a)])
        tg = np.array([-u[2], 0, u[0]])
        base = np.array([rx * 0.93 * u[0], -0.26, rz * 0.93 * u[2]])
        L_ = 0.5 if i == 0 else (0.4 if i in (1, 6) else 0.32)
        d = nz(u * 0.36 + np.array([0, 1, 0]))
        ponta = base + d * L_
        espinho(m, O, base - d * 0.08, ponta, 0.08, 0.05, eixo=tg)
        if L_ > 0.35:
            for s in (-1, 1):
                b = base + d * L_ * 0.42 + tg * s * 0.025
                espinho(m, O, b, b + tg * s * 0.08 + d * 0.08, 0.032, 0.024, eixo=d)
        # nervura escura no espinho
        m.caixa(Q, base + d * L_ * 0.3, (0.012, L_ * 0.3, 0.03), rot=base_y(d, tg))
    # garras que prendem a gema
    for i in range(4):
        a = math.pi / 4 + math.pi / 2 * i
        u = np.array([math.cos(a), 0, math.sin(a)])
        espinho(m, Q, np.array([0.22 * u[0], -0.27, 0.17 * u[2]]), np.array([0.2 * u[0], 0.07, 0.2 * u[2]]), 0.045, 0.03,
                eixo=np.array([-u[2], 0, u[0]]))
    return m, (-0.52, -0.6, -0.52), (0.52, 0.56, 0.52), 0.005, {O: 6500, Q: 1500, N: 1200, L: 600}, {O: 35, Q: 35, N: 20, L: 20}, {}


def rainha_olho():
    m = Modelo(["olho", "quitina"])
    Ro = _r_olho()
    X = Ro[:, 0]
    c = -X * 0.09
    m.elipsoide("olho", c, RAIOS_OLHO, rot=Ro, op=TEMP_INICIO)
    corte(m, "olho", -X, c - X * 0.03)
    m.gravar("olho")
    # ~400 omatídios: covinhas sobrepostas, cristas hexagonais vivas
    facetas(m, "olho", c, RAIOS_OLHO, Ro, 760, 0.025, 0.3, filtro=lambda d: d[0] > -0.25, semente=0.21)
    # aro de quitina em volta da base do olho
    f = math.sqrt(1 - (0.03 / RAIOS_OLHO[0]) ** 2)
    m.toro_eli("quitina", c - X * 0.03, RAIOS_OLHO[1] * f + 0.01, RAIOS_OLHO[2] * f + 0.01, 0.022, rot=Ro @ rot_euler(z=90))
    return m, (-0.36, -0.44, -0.38), (0.3, 0.44, 0.38), 0.0042, {"olho": 7000, "quitina": 1000}, {"quitina": 35}, {}


def rainha_saco():
    m = Modelo(["veneno", "quitina", "ouro"])
    V, Q, O = "veneno", "quitina", "ouro"
    c = np.array([0.05, 0, 0])
    rr = (0.26, 0.23, 0.29)
    m.elipsoide(V, c, rr)
    facetas(m, V, c, rr, None, 120, 0.05, 0.4, semente=0.5)
    # gaiola: seis costelas de lâmina sobre a bexiga
    for j in range(6):
        b = 2 * math.pi * (j + 0.5) / 6
        nrm = np.array([0, -math.sin(b), math.cos(b)])
        pts = []
        for u in np.linspace(-0.62, 0.97, 9):
            rho = math.sqrt(max(1 - u * u, 0.0))
            d = np.array([u, rho * math.cos(b), rho * math.sin(b)])
            p = c + d * np.array(rr)
            pts.append(p + nz(d / np.array(rr)) * 0.012)
        ws = np.linspace(0.05, 0.03, 9)
        for i in range(8):
            aleta(m, Q, pts[i], pts[i + 1], ws[i], ws[i + 1], nrm, 0.032, k=0.0, suave=0.0)
    # espinho no polo de fora e colar dentado na base
    espinho(m, Q, c + np.array([0.2, 0, 0]), c + np.array([0.5, 0, 0]), 0.075, 0.075)
    Rx = base_y((1, 0, 0))
    m.cilindro(O, (-0.17, 0, 0), 0.05, 0.25, arred=0.004, rot=Rx)
    m.cilindro(O, (-0.12, 0, 0), 0.012, 0.27, arred=0.0, rot=Rx)
    for j in range(10):
        b = 2 * math.pi * j / 10
        u = np.array([0, math.cos(b), math.sin(b)])
        espinho(m, O, np.array([-0.17, 0, 0]) + u * 0.22, np.array([-0.27, 0, 0]) + u * 0.34, 0.04, 0.03, eixo=np.array([1.0, 0, 0]))
    return m, (-0.42, -0.42, -0.42), (0.56, 0.42, 0.42), 0.005, {V: 4200, Q: 4200, O: 2600}, {Q: 35, O: 35}, {}


def rainha_asa(frente):
    m = Modelo(["membrana", "veia", "luz"])
    m.entrar((0, 0, 0), rot_euler(y=10 if frente else -10))
    if frente:
        _asa_inseto(m, "membrana", "veia", 3.0, 0.84, 0.0, 0.2, 0.022, 6, 11, 0.017, ptero=("veia", 0.8), semente=11)
    else:
        _asa_inseto(m, "membrana", "veia", 2.5, 0.66, 0.02, 0.1, 0.022, 5, 9, 0.016, semente=12)
    # esclerito da raiz (encaixe no pedestal)
    segmento(m, "veia", (-0.06, 0, 0), (0.16, 0, 0), 0.06, 0.04, aro=1.2, achatar=((0, 1, 0), 0.55))
    m.sair()
    return m, (-0.12, -0.1, -1.1), (3.1, 0.1, 1.1), 0.0085, {"membrana": 1400, "veia": 3800}, {"veia": 40}, {}


# =============================================================================
#  Tabela: modelo -> {pivô: função | ("espelho", pivô)}
# =============================================================================
MODELOS = {
    "peixe": {"corpo": peixe_corpo, "cauda": peixe_cauda},
    "agua_viva": {"sino": agua_viva_sino, "tentaculos": agua_viva_tentaculos},
    "tubarao": {"corpo": tubarao_corpo, "cauda": tubarao_cauda},
    "torre_coral": {"base": torre_coral_base, "cabeca": torre_coral_cabeca},
    "vespa": {"corpo": vespa_corpo, "asa_d": vespa_asa, "asa_e": ("espelho", "asa_d")},
    "libelula": {"corpo": libelula_corpo, "asa1_d": lambda: libelula_asa(True), "asa1_e": ("espelho", "asa1_d"),
                 "asa2_d": lambda: libelula_asa(False), "asa2_e": ("espelho", "asa2_d")},
    "besouro": {"corpo": besouro_corpo},
    "planta": {"base": planta_base, "cabeca": planta_cabeca},
    "esporo": {"corpo": esporo_corpo, "espinhos": esporo_espinhos},
    # chefe: vespa-rainha (escala 1:5)
    "rainha": {"cabeca": rainha_cabeca, "torax": rainha_torax, "gaster": rainha_gaster, "coroa": rainha_coroa,
               "olho_d": rainha_olho, "olho_e": ("espelho", "olho_d"), "saco_d": rainha_saco, "saco_e": ("espelho", "saco_d"),
               "asa1_d": lambda: rainha_asa(True), "asa1_e": ("espelho", "asa1_d"),
               "asa2_d": lambda: rainha_asa(False), "asa2_e": ("espelho", "asa2_d")},
}


def espelhar_malha(mm):
    """Cópia espelhada em X (asa esquerda a partir da direita)."""
    import trimesh
    v = np.array(mm.vertices) * np.array([-1.0, 1.0, 1.0])
    f = np.array(mm.faces)[:, ::-1]
    n = np.array(mm.vertex_normals) * np.array([-1.0, 1.0, 1.0])
    out = trimesh.Trimesh(v, f, process=False)
    out.vertex_normals = n
    out.visual.vertex_colors = np.array(mm.visual.vertex_colors)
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


def _redecimar(modelo, mm, campo, alvo, duro, passo):
    """Segunda passada do decimador quando a primeira (feita sobre a malha
    densa do DC) para antes do alvo por limite de iterações: junta as quinas
    separadas, decima de novo e refaz normais (quinas vivas ou gradiente do
    SDF) e as cores de oclusão/convexidade, como em sdf.malhar."""
    import pyfqmr
    import trimesh
    base = trimesh.Trimesh(np.asarray(mm.vertices), np.asarray(mm.faces), process=True)
    s = pyfqmr.Simplify()
    s.setMesh(base.vertices, base.faces)
    s.simplify_mesh(target_count=int(alvo), aggressiveness=5, preserve_border=False, verbose=False)
    vv, ff, _ = s.getMesh()
    novo = trimesh.Trimesh(vv, ff, process=True)
    if novo.volume < 0:
        novo.invert()
    fi = modelo.campos.index(campo)
    if duro:
        novo = trimesh.graph.smooth_shade(novo, angle=math.radians(duro))
    else:
        novo.vertex_normals = sdf._normais_sdf(modelo, novo.vertices, fi, passo * 0.5)
    sdf._cores(modelo, novo, fi)
    return novo


def construir(nome):
    malhas = {}
    pecas = MODELOS[nome]
    for pivo, fn in pecas.items():
        if isinstance(fn, tuple):
            continue
        t0 = time.time()
        print("%s_%s" % (nome, pivo))
        r = fn()
        m, bmin, bmax, passo, alvos, duros = r[:6]
        suav = r[6] if len(r) > 6 else None
        res = sdf.malhar(m, bmin, bmax, passo, alvos, suavizar=suav, angulo_duro=duros, verbose=False)
        for campo, mm in list(res.items()):
            if len(mm.faces) > alvos[campo] * 1.1:
                res[campo] = _redecimar(m, mm, campo, alvos[campo], (duros or {}).get(campo), passo)
        for campo, mm in res.items():
            # NaN no .glb faz o importador do Godot recusar o arquivo inteiro
            ok = np.isfinite(mm.vertices).all() and np.isfinite(mm.vertex_normals).all()
            assert ok, "NaN em %s_%s__%s" % (nome, pivo, campo)
            malhas["%s_%s__%s" % (nome, pivo, campo)] = mm
        print("  %.1fs" % (time.time() - t0))
    for pivo, fn in pecas.items():
        if isinstance(fn, tuple) and fn[0] == "espelho":
            pref = "%s_%s__" % (nome, fn[1])
            for no in list(malhas):
                if no.startswith(pref):
                    malhas["%s_%s__%s" % (nome, pivo, no[len(pref):])] = espelhar_malha(malhas[no])
    return malhas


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
    for nome in MODELOS:
        malhas = None
        if so and nome not in so:
            malhas = _ler_cache(nome)
        if malhas is None:
            malhas = construir(nome)
            _salvar_cache(nome, malhas)
        tot = 0
        for no in sorted(malhas):
            print("    %-34s %6d tri" % (no, len(malhas[no].faces)))
            tot += len(malhas[no].faces)
        print("  == %s: %d triângulos" % (nome, tot))
        todas.update(malhas)
    # grava num temporário (pasta ignorada pelo Godot) e troca de uma vez: um
    # import do editor rodando em paralelo nunca vê o .glb pela metade
    os.makedirs(CACHE, exist_ok=True)
    tmp = os.path.join(CACHE, "_saida_tmp.glb")
    sdf.exportar(todas, tmp)
    os.replace(tmp, saida)
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

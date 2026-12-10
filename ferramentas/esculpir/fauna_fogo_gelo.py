"""
GALÁXIA X — FAUNA DE ÍGNEA E DE GLACIALIS: os bichos das fases do vulcão e
do gelo, esculpidos em alta resolução e com ESQUELETO de verdade (pele com
pesos de osso), no mesmo formato da fauna de Verdânia (fauna_selva.py, que é
importado aqui como biblioteca e NÃO é alterado).

Gera res://modelos3d/fauna_fogo_gelo.glb, lido por ModelosFaunaFogoGelo
(scripts/modelos_fauna_fogo_gelo.gd). Cada espécie vira, no .glb:
  - uma árvore de juntas "<espécie>_<osso>" (o Godot importa como Skeleton3D);
  - uma malha com pele "<espécie>_malha" (uma superfície por material), presa
    às juntas por JOINTS_0/WEIGHTS_0 (até 4 ossos por vértice).

Espécies (todas originais; frente = -Z, cima = +Y, pés em y = 0, metros):
  ÍGNEA
  crostudo   pastador de manada que atravessa os rios de lava: couraça de
             placas hexagonais de basalto rachadas (o magma brilha nas
             juntas), focinho de pá com raspador de queratina, narinas de
             snorkel no alto da cabeça, guelras térmicas acesas nos flancos,
             patas de pilar e cauda com clava de escória
  ticao      predador baixo e esguio de pele de obsidiana: mandíbula em
             TRÊS partes (as duas laterais se abrem para os lados), fileira
             de chaminés no dorso com a ponta em brasa, cauda-chicote
  brasinha   saltador pequeno de bando: bolsa térmica translúcida nas
             costas (acende e pulsa), leque de espinhos atrás da cabeça
  velabrasa  planador de asas de COSTELAS (membrana esticada entre costelas
             compridas, com veios em brasa), pescoço longo e crista-lâmina
  cratero    COLOSSO: um vulcão que anda — cone de rocha com cratera acesa
             e chaminés no dorso, veios de magma escorrendo pelos flancos
  GLACIALIS
  geadeiro   hexápode de manada: pelagem desgrenhada nos flancos, escudos de
             gelo translúcido no dorso, presas de cristal bifurcadas
  nevasco    predador de quatro olhos, pelagem clara com faixas acesas,
             juba de agulhas de gelo que se arrepia no alerta
  floco      saltador pequeno e felpudo de chifres de cristal e orelhas-leque
  asavidro   ave de bando: asas de palhetas de cristal (membrana iridescente)
             e cauda de fitas
  glaciaro   COLOSSO de ombros altos que carrega uma geleira nas costas
             (crista de seracs, neve, pingentes) e empurra a neve com uma pá

Campos extras (além dos de Verdânia): "pelo" (pele, marca 4: tufos de
pelagem), "cristal" (duro, marca 2: gelo/cristal translúcido), "veio" e
"neve" (rocha, marca 1: magma escorrendo / neve) e "geleira" (rocha, marca 2).

Uso:  python fauna_fogo_gelo.py [--so=crostudo,ticao] [--saida=arquivo.glb]
Com --so, as outras espécies vêm do cache (_cache_fauna_fg/<espécie>.npz).
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_fauna_fg", "numba"))
os.environ.setdefault("NUMBA_NUM_THREADS", "3")

import numpy as np  # noqa: E402

sys.path.insert(0, AQUI)
import fauna_selva as fs  # noqa: E402  (biblioteca: Bicho, olhos, pernas, pesos, exportação)
from fauna_selva import (V, nz, girar, catmull, interp, quadro, Bicho, projetar, na_pele, lamina,  # noqa: E402
                         garra_curva, sulco_anel, escama_quilha, lamina_membrana, olho_completo, pe_colunar,
                         perna_digitigrada, braco_curto, dentes, sulcos_tubo, tubo_cadeia, osso_na_cadeia,
                         CIMA)
from sdf import base_y, SUBTRAIR  # noqa: E402

SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "fauna_fogo_gelo.glb")
CACHE = os.path.join(AQUI, "_cache_fauna_fg")

# campos novos -> (superfície, marca); o dicionário é o do fauna_selva (construir() lê dele)
fs.SUPERFICIE.update({
    "pelo": ("pele", 4), "cristal": ("duro", 2), "veio": ("rocha", 1), "neve": ("rocha", 1),
    "geleira": ("rocha", 2),
})


# =============================================================================
#  Ferramentas novas
# =============================================================================
def base_z(n, ref=(1.0, 0.0, 0.0)):
    """Base local->mundo cujo eixo Z aponta para n (prisma hexagonal "em pé")."""
    z = nz(n)
    x = np.asarray(ref, float)
    x = x - z * x.dot(z)
    if np.linalg.norm(x) < 1e-6:
        x = np.array([0.0, 1.0, 0.0]) - z * z[1]
    x = nz(x)
    y = np.cross(z, x)
    return np.stack([x, y, z], axis=1)


def placa_hex(b, osso, campo, q, n, tam, esp, giro, rng, racha=0.5, k=0.0):
    """Placa hexagonal de basalto/gelo assentada na pele (q, n): um prisma
    baixo de quinas vivas, às vezes rachado por um sulco fundo."""
    if not np.all(np.isfinite(q)) or not np.all(np.isfinite(n)) or np.linalg.norm(n) < 0.5:
        return
    n = nz(n)
    u = nz(girar(nz(np.cross(n, V(0.3, 1.0, 0.2))), n, giro))
    m = b.em(osso)
    m.prisma_hex(campo, q + n * esp * 0.3, tam, esp, rot=base_z(n, u), k=k)
    # topo levemente abaulado (a quina continua viva)
    m.elipsoide(campo, q + n * esp * 0.95, (tam * 0.78, tam * 0.78, esp * 0.55), rot=base_z(n, u), k=esp * 0.35)
    if rng.random() < racha:
        a = rng.uniform(0, math.pi)
        t = nz(girar(u, n, a))
        m.caixa(campo, q + n * esp * 1.45, (tam * 1.08, esp * 0.95, max(tam * 0.045, 0.008)),
                rot=base_y(n, t), op=SUBTRAIR, k=tam * 0.02)


def pele_no_raio(b, campo, origem, dirr, smax=4.0, n=90):
    """Primeiro ponto da pele saindo de 'origem' (dentro do corpo) na direção
    dirr: marcha pelo raio até o campo trocar de sinal e então projeta.
    Devolve (q, normal) ou None. (Projetar de longe falha: fora da caixa das
    peças o campo não é avaliado.)"""
    import sdf as _sdf
    fi = b.m.campos.index(campo)
    dirr = nz(dirr)
    ss = np.linspace(0.0, smax, n)
    pts = np.asarray(origem, float)[None, :] + ss[:, None] * dirr[None, :]
    v = _sdf.avaliar_pontos(b.m, pts)[:, fi]
    dentro = v < 0
    for i in range(1, n):
        if dentro[i - 1] and not dentro[i] and v[i] < 1e8:
            q, nn = projetar(b.m, campo, [pts[i]])
            if na_pele(b.m, campo, q[0]):
                return q[0], nn[0]
            return None
    return None


def mosaico(b, campo_base, campo, pts_curva, cad, tam_t, ang_max, esp_t, rng, racha=0.5, raio_busca=3.0, gap=0.07,
            pula=None):
    """Couraça de placas hexagonais em fileiras alternadas ao longo do dorso
    (empacotamento de colmeia: o passo segue o tamanho da placa e o raio do
    corpo em cada fileira). pts_curva: pontos da coluna (frente -> trás);
    tam_t(t), esp_t(t): apótema e meia espessura das placas; ang_max(t): até
    quantos graus da vertical a couraça desce pelos flancos."""
    cab = [b.p(x) for x in cad]
    curva = catmull(pts_curva, 240)
    seg = [np.linalg.norm(curva[i + 1] - curva[i]) for i in range(len(curva) - 1)]
    S = np.concatenate([[0.0], np.cumsum(seg)])
    total = S[-1]
    s_pos = tam_t(0.0) + gap
    fila = 0
    while s_pos < total - tam_t(1.0) * 0.5:
        t = s_pos / total
        i = int(np.searchsorted(S, s_pos))
        i = min(max(i, 1), len(curva) - 2)
        p = curva[i]
        d = nz(curva[i + 1] - curva[i - 1])
        cima = nz(CIMA - d * CIMA.dot(d))
        lado = nz(np.cross(d, cima))
        tam = tam_t(t)
        esp = esp_t(t)
        passo = 2.0 * tam + gap
        r0 = pele_no_raio(b, campo_base, p, cima, raio_busca)
        if r0 is None:
            s_pos += (2.0 * tam + gap) * 0.87
            fila += 1
            continue
        r_loc = max(float(np.linalg.norm(r0[0] - p)), 0.05)
        da = passo / r_loc
        amax = math.radians(ang_max(t))
        off = 0.5 if fila % 2 else 0.0
        k = -int(amax / da) - 2
        while True:
            a = (k + off) * da
            k += 1
            if a > amax:
                break
            if a < -amax:
                continue
            if pula is not None and pula(t, a):
                continue
            dirr = cima * math.cos(a) + lado * math.sin(a)
            r1 = pele_no_raio(b, campo_base, p, dirr, raio_busca)
            if r1 is None:
                continue
            o = cad[osso_na_cadeia(r1[0], cab)]
            placa_hex(b, o, campo, r1[0], r1[1], tam * rng.uniform(0.9, 1.04), esp * rng.uniform(0.85, 1.15),
                      rng.uniform(0, 1.0), rng, racha)
        s_pos += passo * 0.87
        fila += 1


def tufos(b, campo_base, campo, pts, cad, comp, raio, rng, desce=1.0, para_tras=0.25, k=0.03, frente=V(0, 0, -1)):
    """Pelagem desgrenhada: mechas (cones que afinam) saindo da pele e caindo
    com o peso, em camadas desencontradas."""
    cab = [b.p(x) for x in cad]
    q, nn = projetar(b.m, campo_base, pts, it=40)
    for j in range(len(q)):
        if not na_pele(b.m, campo_base, q[j], tol=0.05):
            continue
        n = nn[j]
        L = comp * rng.uniform(0.7, 1.25)
        r = raio * rng.uniform(0.75, 1.2)
        dirr = nz(n * 0.55 + V(0, -1, 0) * desce + nz(-frente) * para_tras + rng.normal(0, 0.12, 3))
        a = q[j] - n * r * 0.4
        m1 = a + dirr * L * 0.55 + n * r * 0.3
        p2 = a + nz(dirr + V(0, -0.35, 0)) * L
        o = cad[osso_na_cadeia(q[j], cab)]
        mm = b.em(o)
        mm.cone(campo, a, m1, r, r * 0.7, k=k)
        mm.cone(campo, m1, p2, r * 0.7, r * 0.12, k=k * 0.5)


def pontos_flanco(centro, raios, n, rng, y_min=-0.7, y_max=0.5, z_ext=1.0):
    """Pontos espalhados num elipsoide (para projetar na pele)."""
    pts = []
    for _ in range(n):
        a = rng.uniform(0, 2 * math.pi)
        y = rng.uniform(y_min, y_max)
        z = rng.uniform(-z_ext, z_ext)
        r = math.sqrt(max(0.0, 1 - y * y))
        pts.append(np.asarray(centro) + V(math.cos(a) * r * raios[0] * 1.4, y * raios[1] * 1.4, z * raios[2]))
    return pts


def espinho_cristal(m, campo, base, dirr, L, r, lados=6, k=0.0):
    """Cristal prismático de ponta facetada (gelo, quartzo)."""
    dirr = nz(dirr)
    R = base_z(dirr)
    m.prisma_hex(campo, base + dirr * L * 0.38, r, L * 0.4, rot=R, k=k)
    # ponta piramidal: prisma afinando por cortes
    m.cone(campo, base + dirr * L * 0.75, base + dirr * L * 1.08, r * 0.92, r * 0.06, k=r * 0.1)


def cauda_padrao(b, P, pts, raios, cad_cauda, k=0.2, kj=0.04, n=18, sulco=(0.01, 0.04)):
    cc = catmull(pts, n)
    rc = [interp(t, *raios) for t in np.linspace(0, 1, n)]
    tubo_cadeia(b, P, cc, rc, cad_cauda, k=k, k_junta=kj)
    sulcos_tubo(b, P, cc, rc, cad_cauda, passo=1, r_sulco=sulco)
    return cc, rc


# =============================================================================
#  ÍGNEA 1. CROSTUDO — pastador de couraça de basalto que atravessa a lava
# =============================================================================
def crostudo():
    b = Bicho("crostudo", ["pele", "placa", "garra", "luz", "rocha"], suave=0.2)
    P, PL, G, L, R = "pele", "placa", "garra", "luz", "rocha"
    rng = np.random.default_rng(11)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 2.3, 1.35))
    b.osso("tronco", "quadril", (0, 2.45, -0.2))
    b.osso("ombro", "tronco", (0, 2.5, -1.65))
    b.osso("barriga", "tronco", (0, 1.55, -0.2))
    b.cadeia("pescoco", "ombro", [V(0, 2.45, -2.55), V(0, 2.25, -3.15)])
    b.osso("cabeca", "pescoco1", (0, 2.05, -3.65))
    b.osso("mandibula", "cabeca", (0, 1.72, -3.8))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 2.25, 2.55), V(0, 1.95, 3.5), V(0, 1.6, 4.4), V(0, 1.28, 5.2)])

    # ---- tronco largo e baixo (barril), peito fundo
    m = b.em("quadril")
    m.elipsoide(P, (0, 2.2, 1.35), (1.3, 1.08, 1.25))
    m = b.em("tronco")
    m.elipsoide(P, (0, 2.25, -0.2), (1.55, 1.2, 1.8), k=0.6)
    m = b.em("barriga")
    m.elipsoide(P, (0, 1.6, -0.2), (1.3, 0.82, 1.6), k=0.5)
    m = b.em("ombro")
    m.elipsoide(P, (0, 2.35, -1.6), (1.38, 1.18, 1.1), k=0.6)
    m.elipsoide(P, (0, 1.85, -2.15), (0.95, 0.85, 0.75), k=0.4)       # peito
    # dobras de couro atrás do ombro e na frente da coxa, rugas no ventre
    for s in (-1, 1):
        for i in range(3):
            q, nn = projetar(b.m, P, [V(s * 1.6, 1.9 + i * 0.22, -1.2 - i * 0.1)])
            b.em("ombro").elipsoide(P, q[0], (0.05, 0.5 - 0.08 * i, 0.05), rot=base_y(V(0, 1, -0.25)), k=0.05, op=SUBTRAIR)
            q, nn = projetar(b.m, P, [V(s * 1.5, 1.8 + i * 0.22, 0.85 + i * 0.1)])
            b.em("quadril").elipsoide(P, q[0], (0.05, 0.45 - 0.07 * i, 0.05), rot=base_y(V(0, 1, 0.25)), k=0.05, op=SUBTRAIR)
    for i in range(7):
        z = -1.3 + i * 0.38
        b.em("barriga").elipsoide(P, (0, 0.86, z), (0.9, 0.05, 0.05), k=0.05, op=SUBTRAIR)
    # guelras térmicas: três fendas acesas em cada flanco (o calor do corpo sai por elas)
    for s in (-1, 1):
        for i in range(3):
            q, nn = projetar(b.m, P, [V(s * 2.2, 2.0 - i * 0.05, -0.9 + i * 0.42)])
            R0 = base_y(V(0, 1, 0.35), nn[0])
            b.em("tronco").elipsoide(P, q[0], (0.08, 0.42, 0.11), rot=R0, k=0.04, op=SUBTRAIR)
            b.em("tronco").elipsoide(L, q[0] - nn[0] * 0.05, (0.05, 0.36, 0.06), rot=R0)
            b.em("tronco").elipsoide(P, q[0] + nn[0] * 0.02 + V(0, 0, -0.07), (0.035, 0.44, 0.05), rot=R0, k=0.03)

    # ---- pescoço curto e grosso, cabeça baixa de focinho em pá
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 2.45, -2.05), V(0, 2.45, -2.55), V(0, 2.25, -3.15), V(0, 2.05, -3.65)], 10)
    raios = [interp(t, [0, 1.0], [0.92, 0.6]) for t in np.linspace(0, 1, 10)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=0.35, k_junta=0.1)
    sulcos_tubo(b, P, curva, raios, cad_p, passo=1, r_sulco=(0.02, 0.04))
    m = b.em("cabeca")
    m.elipsoide(P, (0, 2.1, -3.85), (0.56, 0.42, 0.55), k=0.2)
    m.elipsoide(P, (0, 1.98, -4.3), (0.5, 0.27, 0.5), k=0.2)
    m.elipsoide(P, (0, 1.95, -4.65), (0.44, 0.2, 0.25), k=0.12)
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.4, 2.3, -4.0), (0.22, 0.1, 0.3), rot=base_y(V(0, 1, 0), V(1, 0, 0.3 * s)), k=0.08)   # arco da sobrancelha
        m.elipsoide(P, (s * 0.46, 1.92, -3.95), (0.2, 0.22, 0.32), k=0.1)                                         # bochecha
        # narinas de snorkel no alto do focinho (respira com a cabeça na lava)
        m.cone(P, (s * 0.14, 2.1, -4.45), (s * 0.16, 2.3, -4.42), 0.085, 0.06, k=0.06)
        m.esfera(P, (s * 0.16, 2.33, -4.42), 0.045, op=SUBTRAIR, k=0.02)
        b.em("cabeca").esfera(L, (s * 0.16, 2.26, -4.42), 0.04)
        for i in range(3):     # rugas da bochecha
            m.elipsoide(P, (s * 0.55, 1.95 + i * 0.06, -3.75 - i * 0.12), (0.015, 0.12, 0.02),
                        rot=base_y(V(0, 1, 0.6)), k=0.015, op=SUBTRAIR)
    # capacete: três placas hexagonais sobre o crânio
    for c, s0 in (((0, 2.5, -3.85), 0.26), ((0.27, 2.42, -3.6), 0.2), ((-0.27, 2.42, -3.6), 0.2), ((0, 2.38, -4.25), 0.2)):
        q, nn = projetar(b.m, P, [V(*c) + V(0, 0.4, 0)])
        placa_hex(b, "cabeca", PL, q[0], nn[0], s0, 0.07, rng.uniform(0, 1), rng, racha=0.6)
    # mandíbula: pá larga que passa da frente do focinho, com raspador de queratina
    m = b.em("mandibula")
    m.elipsoide(P, (0, 1.62, -4.2), (0.48, 0.14, 0.55), k=0.12)
    m.elipsoide(P, (0, 1.58, -3.85), (0.42, 0.22, 0.35), k=0.15)
    m.elipsoide(G, (0, 1.68, -4.72), (0.5, 0.06, 0.2), k=0.02)
    lamina(m, G, V(-0.46, 1.7, -4.8), V(0.46, 1.7, -4.8), 0.05, 0.035, V(0, 1, 0), k=0.02)
    for x in np.linspace(-0.38, 0.38, 6):
        m.cone(G, (x, 1.68, -4.78), (x, 1.84, -4.86), 0.04, 0.01, k=0.01)   # dentes-raspadores
    Rb = base_y(V(0, 1, 0.05), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 1.785, -4.4), (0.52, 0.018, 0.55), rot=Rb, op=SUBTRAIR, k=0.012)
    b.boca.append((V(0, 1.785, -4.35), (0.55, 0.05, 0.55), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.43, 2.18, -4.08), 0.105, V(s * 0.78, 0.12, -0.62), abertura=56, recuo=24, esp_palp=0.22)

    # ---- cauda grossa com clava de escória
    cc, rc = cauda_padrao(b, P, [V(0, 2.3, 2.0), V(0, 2.25, 2.55), V(0, 1.95, 3.5), V(0, 1.6, 4.4), V(0, 1.28, 5.2),
                                 V(0, 1.18, 5.5)], ([0, 0.5, 1.0], [0.85, 0.48, 0.25]), ["quadril"] + cad_cauda, k=0.3, kj=0.08)
    m = b.em("cauda3")
    m.elipsoide(R, (0, 1.22, 5.55), (0.48, 0.4, 0.62), k=0.05)
    m.ruido(R, (0, 1.22, 5.55), 0.06, 4.5, oitavas=3, semente=4, cristas=0.6, raio_bbox=1.2)
    for a in range(6):
        ang = math.radians(-80 + a * 32)
        d = V(math.sin(ang), math.cos(ang) * 0.9, 0.3 * (a % 2))
        lamina(m, R, V(0, 1.22, 5.55) + d * 0.32, V(0, 1.22, 5.55) + d * 0.72 + V(0, 0, 0.1), 0.11, 0.09, V(0, 0, 1))
        b.em("cauda3").esfera(L, V(0, 1.22, 5.55) + d * 0.44, 0.035)

    # ---- couraça de placas hexagonais de basalto (juntas acesas pelo magma),
    #      do cangote até a clava: fileiras alternadas seguindo o eixo do corpo
    dorso = [V(0, 2.4, -2.6), V(0, 2.45, -1.6), V(0, 2.35, -0.2), V(0, 2.25, 1.2), V(0, 2.2, 2.4), V(0, 1.92, 3.5),
             V(0, 1.58, 4.45), V(0, 1.32, 5.1)]
    cad_d = ["pescoco0", "ombro", "tronco", "quadril", "cauda0", "cauda1", "cauda2", "cauda3"]
    mosaico(b, P, PL, dorso, cad_d, lambda t: interp(t, [0, 0.2, 0.6, 1.0], [0.19, 0.27, 0.25, 0.135]),
            lambda t: interp(t, [0, 0.12, 0.3, 0.62, 0.8, 1.0], [38, 62, 72, 64, 55, 50]),
            lambda t: interp(t, [0, 0.3, 1.0], [0.07, 0.11, 0.06]), rng, racha=0.45, raio_busca=2.6, gap=0.06)

    # ---- patas de pilar
    for s, ln in ((1, "d"), (-1, "e")):
        b.osso("coxa_t" + ln, "quadril", (s * 1.0, 2.0, 1.45))
        b.osso("canela_t" + ln, "coxa_t" + ln, (s * 1.08, 1.1, 1.15))
        b.osso("pe_t" + ln, "canela_t" + ln, (s * 1.08, 0.42, 1.45))
        m = b.em("coxa_t" + ln)
        m.elipsoide(P, (s * 1.03, 1.7, 1.42), (0.62, 0.82, 0.78), k=0.35)
        m.cone(P, (s * 1.03, 1.75, 1.42), (s * 1.08, 1.1, 1.18), 0.56, 0.44, k=0.2)
        m = b.em("canela_t" + ln)
        m.esfera(P, (s * 1.08, 1.1, 1.12), 0.44, k=0.1)
        m.cone(P, (s * 1.08, 1.08, 1.18), (s * 1.08, 0.42, 1.45), 0.42, 0.38, k=0.1)
        for i in range(3):
            sulco_anel(m, P, V(s * 1.08, 0.95 - i * 0.14, 1.25 + i * 0.05), nz(V(0, -1.6, 0.4)), 0.42 - i * 0.01, 0.025)
        pe_colunar(b, "pe_t" + ln, V(s * 1.08, 0.0, 1.42), 0.47, V(0, 0, -1), n_dedos=3, alt=0.34, unha=0.24)
        b.osso("coxa_f" + ln, "ombro", (s * 1.0, 2.05, -1.7))
        b.osso("canela_f" + ln, "coxa_f" + ln, (s * 1.08, 1.15, -1.45))
        b.osso("pe_f" + ln, "canela_f" + ln, (s * 1.08, 0.42, -1.75))
        m = b.em("coxa_f" + ln)
        m.elipsoide(P, (s * 1.03, 1.75, -1.68), (0.58, 0.78, 0.68), k=0.35)
        m.cone(P, (s * 1.03, 1.75, -1.68), (s * 1.08, 1.15, -1.45), 0.5, 0.4, k=0.15)
        m = b.em("canela_f" + ln)
        m.esfera(P, (s * 1.08, 1.15, -1.4), 0.39, k=0.08)
        m.cone(P, (s * 1.08, 1.13, -1.45), (s * 1.08, 0.42, -1.75), 0.38, 0.35, k=0.1)
        for i in range(3):
            sulco_anel(m, P, V(s * 1.08, 0.95 - i * 0.14, -1.52 - i * 0.05), nz(V(0, -1.7, -0.35)), 0.38 - i * 0.01, 0.022)
        pe_colunar(b, "pe_f" + ln, V(s * 1.08, 0.0, -1.78), 0.44, V(0, 0, -1), n_dedos=3, alt=0.32, unha=0.24)
        # placas nos cotovelos e joelhos
        for nm, c in (("canela_t" + ln, V(s * 1.5, 1.15, 1.15)), ("canela_f" + ln, V(s * 1.45, 1.2, -1.4))):
            q, nn = projetar(b.m, P, [c])
            placa_hex(b, nm, PL, q[0], nn[0], 0.2, 0.06, rng.uniform(0, 1), rng, racha=0.7)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_")):
            b.rigidez[o["nome"]] = 0.45
    b.caixa = ((-2.1, -0.1, -5.15), (2.1, 3.65, 6.35))
    b.passo = 0.042
    b.alvos = {P: 12500, PL: 7500, G: 1600, L: 500, R: 1800}
    b.duros = {PL: 32, G: 34, R: 40}
    return b


# =============================================================================
#  ÍGNEA 2. TIÇÃO — predador de obsidiana de mandíbula tripla
# =============================================================================
def ticao():
    b = Bicho("ticao", ["pele", "placa", "garra", "luz"], suave=0.08)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    rng = np.random.default_rng(23)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 1.32, 0.6))
    b.osso("tronco", "quadril", (0, 1.36, -0.15))
    b.osso("ombro", "tronco", (0, 1.4, -0.85))
    b.osso("barriga", "tronco", (0, 1.12, -0.2))
    b.cadeia("pescoco", "ombro", [V(0, 1.52, -1.22), V(0, 1.66, -1.55)])
    b.osso("cabeca", "pescoco1", (0, 1.76, -1.88))
    b.osso("mandibula", "cabeca", (0, 1.64, -1.98))
    b.osso("mand_d", "cabeca", (0.13, 1.7, -1.98))
    b.osso("mand_e", "cabeca", (-0.13, 1.7, -1.98))
    b.osso("crista", "ombro", (0, 1.62, -0.85))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 1.34, 1.05), V(0, 1.28, 1.55), V(0, 1.18, 2.05), V(0, 1.06, 2.55),
                                               V(0, 0.95, 3.05), V(0, 0.86, 3.5)])
    # ---- corpo esguio, costelas marcadas, cintura fina
    m = b.em("quadril")
    m.elipsoide(P, (0, 1.3, 0.6), (0.36, 0.34, 0.5))
    m = b.em("tronco")
    m.elipsoide(P, (0, 1.36, -0.2), (0.38, 0.36, 0.62), k=0.25)
    m = b.em("barriga")
    m.elipsoide(P, (0, 1.2, -0.35), (0.3, 0.24, 0.42), k=0.2)
    m = b.em("ombro")
    m.elipsoide(P, (0, 1.4, -0.88), (0.37, 0.38, 0.4), k=0.25)
    m.elipsoide(P, (0, 1.24, -1.05), (0.26, 0.28, 0.28), k=0.15)
    for i in range(6):
        z = -0.72 + i * 0.16
        for s in (-1, 1):
            q, nn = projetar(b.m, P, [V(s * 0.6, 1.28, z)])
            b.em("tronco").elipsoide(P, q[0] - nn[0] * 0.012, (0.022, 0.2, 0.035), rot=base_y(V(0, 1, 0.3), V(1, 0, 0)), k=0.03)
    # ---- pescoço
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 1.42, -0.9), V(0, 1.52, -1.22), V(0, 1.66, -1.55), V(0, 1.76, -1.88)], 12)
    raios = [interp(t, [0, 0.4, 1.0], [0.3, 0.2, 0.17]) for t in np.linspace(0, 1, 12)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=0.15, k_junta=0.04)
    sulcos_tubo(b, P, curva, raios, cad_p, passo=1, r_sulco=(0.01, 0.03))
    # ---- cabeça comprida em cunha, olhos para a frente, mandíbula em três partes
    m = b.em("cabeca")
    m.elipsoide(P, (0, 1.82, -1.98), (0.19, 0.15, 0.27), k=0.08)
    m.elipsoide(P, (0, 1.78, -2.3), (0.13, 0.09, 0.32), k=0.08)
    m.elipsoide(P, (0, 1.76, -2.56), (0.08, 0.06, 0.12), k=0.05)
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.12, 1.9, -2.12), (0.08, 0.035, 0.16), rot=base_y(V(0, 1, 0), V(1, 0, 0.35 * s)), k=0.04)
        m.elipsoide(P, (s * 0.05, 1.8, -2.63), (0.025, 0.02, 0.03), k=0.015)
        m.esfera(P, (s * 0.05, 1.805, -2.66), 0.013, op=SUBTRAIR, k=0.006)
        for i in range(4):     # escamas-quilha no alto do focinho
            m.elipsoide(P, (s * 0.06, 1.85 - i * 0.008, -2.2 - i * 0.08), (0.012, 0.02, 0.035), k=0.012)
    # chifres de obsidiana para trás
    for s in (-1, 1):
        lamina(b.em("cabeca"), PL, V(s * 0.1, 1.92, -1.9), V(s * 0.2, 2.02, -1.55), 0.05, 0.035, V(0, 1, 0), k=0.01)
        lamina(b.em("cabeca"), PL, V(s * 0.15, 1.86, -1.92), V(s * 0.3, 1.86, -1.65), 0.035, 0.025, V(0, 1, 0), k=0.01)
    # mandíbula central (curta) e laterais (abrem para os lados)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 1.66, -2.25), (0.07, 0.045, 0.28), k=0.04)
    for s, nm in ((1, "mand_d"), (-1, "mand_e")):
        mm = b.em(nm)
        mm.elipsoide(P, (s * 0.12, 1.7, -2.22), (0.06, 0.07, 0.3), rot=base_y(V(0, 1, 0), V(1, 0, -0.25 * s)), k=0.04)
        mm.elipsoide(P, (s * 0.1, 1.7, -2.02), (0.075, 0.09, 0.12), k=0.04)
        dentes(mm, G, [(s * (0.09 + 0.025 * i / 6), 1.72, -2.12 - i * 0.065) for i in range(7)],
               V(-s * 0.8, 0.2, -0.15), 0.05, 0.014)
    Rb = base_y(V(0, 1, 0.03), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 1.725, -2.32), (0.2, 0.012, 0.32), rot=Rb, op=SUBTRAIR, k=0.008)
    b.boca.append((V(0, 1.725, -2.32), (0.24, 0.05, 0.34), Rb))
    dentes(b.em("cabeca"), G, [(s * x, 1.735, z) for s in (-1, 1) for x, z in ((0.07, -2.45), (0.06, -2.55))],
           V(0, -1, -0.15), 0.06, 0.014)
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.135, 1.87, -2.18), 0.068, V(s * 0.42, 0.12, -0.9), abertura=58, recuo=26, esp_palp=0.22)
    # ---- chaminés no dorso (placas finas em fileira, ponta acesa) e fendas acesas
    dorso = catmull([V(0, 1.75, -1.1), V(0, 1.78, -0.6), V(0, 1.72, 0.0), V(0, 1.66, 0.6), V(0, 1.55, 1.2), V(0, 1.35, 2.0)], 20)
    cad_d = ["crista", "crista", "tronco", "quadril", "cauda0", "cauda1"]
    cabd = [b.p("pescoco0"), b.p("crista"), b.p("tronco"), b.p("quadril"), b.p("cauda0"), b.p("cauda1")]
    for i, q0 in enumerate(dorso[1:-1]):
        t = i / 18
        q, nn = projetar(b.m, P, [q0 + V(0, 0.3, 0)])
        if not na_pele(b.m, P, q[0]):
            continue
        j = osso_na_cadeia(q[0], cabd)
        o = cad_d[j]
        h = interp(t, [0, 0.3, 0.7, 1.0], [0.2, 0.32, 0.22, 0.08])
        fr = nz(dorso[i + 2] - dorso[i])
        for s in (-1, 1):
            base = q[0] + V(s * 0.05, -0.01, 0)
            ponta = base + nz(nn[0] + V(s * 0.25, 0, 0) + fr * 0.6) * h
            lamina(b.em(o), PL, base, ponta, 0.03 + h * 0.08, 0.018, fr)
            b.em(o).esfera(L, base + (ponta - base) * 0.82, 0.016 + h * 0.03)
        if i % 2 == 0:
            b.em(o).elipsoide(L, q[0] - nn[0] * 0.01, (0.025, 0.012, 0.06), rot=base_y(nn[0], V(1, 0, 0)))
    # ---- cauda-chicote com anéis acesos
    cc, rc = cauda_padrao(b, P, [V(0, 1.32, 0.85), V(0, 1.34, 1.05), V(0, 1.28, 1.55), V(0, 1.18, 2.05), V(0, 1.06, 2.55),
                                 V(0, 0.95, 3.05), V(0, 0.86, 3.5), V(0, 0.8, 3.8)],
                          ([0, 0.3, 0.7, 1.0], [0.3, 0.17, 0.08, 0.025]), ["quadril"] + cad_cauda, k=0.12, kj=0.03, n=20,
                          sulco=(0.006, 0.05))
    for i in range(6, 19, 3):
        d = nz(cc[i + 1] - cc[i - 1])
        o = (["quadril"] + cad_cauda)[osso_na_cadeia(cc[i], [b.p(x) for x in ["quadril"] + cad_cauda])]
        b.em(o).toro(L, cc[i], rc[i] * 0.98, rc[i] * 0.09, rot=base_y(d))
    lamina(b.em("cauda5"), PL, V(0, 0.82, 3.62), V(0, 0.78, 4.05), 0.06, 0.02, V(0, 1, 0))
    # ---- pernas digitígradas compridas
    for s, ln in ((1, "d"), (-1, "e")):
        perna_digitigrada(b, "t" + ln, "quadril", V(s * 0.3, 1.24, 0.65), V(s * 0.36, 0.8, 0.3), V(s * 0.36, 0.38, 0.68),
                          V(s * 0.36, 0.05, 0.46), 0.26, 0.13, 0.065, n_dedos=3, comp_dedo=0.26, unha=0.45)
        perna_digitigrada(b, "f" + ln, "ombro", V(s * 0.3, 1.26, -0.88), V(s * 0.35, 0.76, -0.72), V(s * 0.36, 0.34, -1.0),
                          V(s * 0.36, 0.05, -1.18), 0.22, 0.11, 0.06, n_dedos=4, comp_dedo=0.22, unha=0.5, esporao=False)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_", "dedos")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-0.75, -0.06, -2.85), (0.75, 2.22, 4.2))
    b.passo = 0.02
    b.alvos = {P: 10500, PL: 3400, G: 1800, L: 900}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  ÍGNEA 3. BRASINHA — saltador pequeno de bolsa térmica
# =============================================================================
def brasinha():
    b = Bicho("brasinha", ["pele", "placa", "garra", "luz"], suave=0.035)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    rng = np.random.default_rng(31)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 0.46, 0.12))
    b.osso("tronco", "quadril", (0, 0.58, -0.02))
    b.osso("ombro", "tronco", (0, 0.7, -0.12))
    b.osso("barriga", "tronco", (0, 0.48, -0.06))
    b.osso("bolsa", "tronco", (0, 0.76, 0.06))
    b.osso("pescoco0", "ombro", (0, 0.8, -0.2))
    b.osso("cabeca", "pescoco0", (0, 0.9, -0.25))
    b.osso("mandibula", "cabeca", (0, 0.85, -0.31))
    b.osso("crista", "cabeca", (0, 0.98, -0.2))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 0.44, 0.32), V(0, 0.4, 0.56), V(0, 0.39, 0.8), V(0, 0.42, 1.02), V(0, 0.48, 1.2)])
    m = b.em("quadril")
    m.elipsoide(P, (0, 0.45, 0.12), (0.13, 0.15, 0.19))
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.1, 0.4, 0.1), (0.06, 0.1, 0.12), rot=base_y(V(0, 1, -0.5)), k=0.05)   # coxa musculosa
    m = b.em("tronco")
    m.elipsoide(P, (0, 0.56, -0.03), (0.15, 0.18, 0.16), rot=base_y(V(0, 1, -0.4)), k=0.07)
    m = b.em("barriga")
    m.elipsoide(P, (0, 0.48, -0.08), (0.13, 0.14, 0.12), k=0.05)
    m = b.em("ombro")
    m.elipsoide(P, (0, 0.7, -0.13), (0.12, 0.12, 0.11), k=0.05)
    for i in range(5):     # dobras do ventre
        b.em("barriga").elipsoide(P, (0, 0.4 + i * 0.045, -0.2 + i * 0.01), (0.1, 0.006, 0.05), k=0.006, op=SUBTRAIR)
    # bolsa térmica: bulbo aceso entre as costelas de couro
    m = b.em("bolsa")
    m.elipsoide(L, (0, 0.73, 0.07), (0.115, 0.095, 0.15), rot=base_y(V(0, 1, 0.35)))
    for i in range(5):
        a = math.radians(-60 + i * 30)
        d = V(math.sin(a), math.cos(a), 0)
        m.toro(P, V(0, 0.71, 0.07) + d * 0.005, 0.105 + 0.003 * abs(i - 2), 0.012, rot=base_y(nz(V(math.cos(a), -math.sin(a), 0))), k=0.01)
    b.em("tronco").elipsoide(P, (0, 0.66, 0.07), (0.13, 0.08, 0.17), k=0.04)
    # ---- pescoço e cabeça: olhos grandes, bico curto, leque de espinhos
    b.em("pescoco0").cone(P, (0, 0.72, -0.14), (0, 0.88, -0.23), 0.1, 0.085, k=0.04)
    m = b.em("cabeca")
    m.elipsoide(P, (0, 0.96, -0.27), (0.12, 0.105, 0.13), k=0.04)
    m.elipsoide(P, (0, 0.92, -0.37), (0.075, 0.06, 0.08), k=0.03)
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.075, 0.9, -0.3), (0.06, 0.06, 0.07), k=0.03)
        m.elipsoide(P, (s * 0.07, 1.015, -0.325), (0.055, 0.026, 0.06), rot=base_y(V(0, 1, 0), V(1, 0, 0.3 * s)), k=0.015)
        lamina(m, PL, V(s * 0.08, 1.02, -0.29), V(s * 0.12, 1.04, -0.2), 0.022, 0.01, V(0, 1, 0), k=0.004)
    m.cone(G, (0, 0.925, -0.41), (0, 0.9, -0.47), 0.04, 0.008, k=0.012)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 0.865, -0.36), (0.055, 0.022, 0.065), k=0.02)
    m.cone(G, (0, 0.87, -0.41), (0, 0.875, -0.45), 0.03, 0.006, k=0.01)
    Rb = base_y(V(0, 1, 0.2), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 0.887, -0.39), (0.05, 0.004, 0.07), rot=Rb, op=SUBTRAIR, k=0.004)
    b.boca.append((V(0, 0.887, -0.39), (0.055, 0.012, 0.08), Rb))
    for i in range(7):
        a = math.radians(-75 + i * 25)
        base = V(math.sin(a) * 0.08, 1.0 + math.cos(a) * 0.04, -0.19)
        ponta = base + nz(V(math.sin(a) * 0.9, 0.55 + math.cos(a) * 0.45, 0.8)) * (0.09 + 0.05 * math.cos(a))
        lamina(b.em("crista"), PL, base, ponta, 0.018, 0.008, V(0, 0, 1))
    bases = [V(math.sin(math.radians(-70 + i * 140 / 8)) * 0.075, 1.0 + math.cos(math.radians(-70 + i * 140 / 8)) * 0.035, -0.19)
             for i in range(9)]
    topos = [q + nz(V(q[0] * 9.0, 0.55 + 0.3, 0.8)) * 0.085 for q in bases]
    b.direta("membrana", lamina_membrana(bases, topos, n_v=3, raio_uv=7.0, ao_base=0.6), osso="crista")
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.082, 0.97, -0.33), 0.036, V(s * 0.62, 0.12, -0.78), abertura=54, recuo=22, esp_palp=0.26)
    # pintas em relevo no dorso
    for i in range(14):
        a = rng.uniform(-1.3, 1.3)
        q, nn = projetar(b.m, P, [V(math.sin(a) * 0.3, 0.55 + rng.uniform(-0.1, 0.12), rng.uniform(-0.15, 0.22))])
        if not na_pele(b.m, P, q[0]):
            continue
        o = ["ombro", "tronco", "quadril"][osso_na_cadeia(q[0], [b.p("ombro"), b.p("tronco"), b.p("quadril")])]
        b.em(o).esfera(PL, q[0] - nn[0] * 0.006, 0.012 + rng.uniform(0, 0.006), k=0.004)
    # ---- cauda comprida (balanço do pulo), ponta em leque
    cc, rc = cauda_padrao(b, P, [V(0, 0.42, 0.22), V(0, 0.44, 0.32), V(0, 0.4, 0.56), V(0, 0.39, 0.8), V(0, 0.42, 1.02),
                                 V(0, 0.48, 1.2), V(0, 0.51, 1.28)], ([0, 0.2, 1.0], [0.08, 0.045, 0.012]),
                          ["quadril"] + cad_cauda, k=0.03, kj=0.005, n=16, sulco=(0.002, 0.08))
    for sv in (1, -1):
        bt, tt = [], []
        for i in range(10, 16):
            t = (i - 10) / 5
            bt.append(cc[i] + V(0, sv * rc[i] * 0.5, 0))
            tt.append(cc[i] + V(0, sv * (0.03 + 0.07 * math.sin(math.pi * min(t * 0.8 + 0.2, 1.0))), 0.03 * t))
        b.direta("membrana", lamina_membrana(bt, tt, n_v=3, raio_uv=5.0), pesos_de=P)
    # ---- bracinhos e pernas de salto
    for s, ln in ((1, "d"), (-1, "e")):
        braco_curto(b, ln, "ombro", V(s * 0.09, 0.7, -0.2), V(s * 0.12, 0.6, -0.24), V(s * 0.11, 0.54, -0.31), 0.03, 0.018, unha=0.022)
        perna_digitigrada(b, ln, "quadril", V(s * 0.13, 0.42, 0.15), V(s * 0.16, 0.27, -0.05), V(s * 0.16, 0.17, 0.25),
                          V(s * 0.16, 0.025, 0.05), 0.105, 0.05, 0.028, n_dedos=3, comp_dedo=0.1, unha=0.35, esporao=False)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_", "dedos")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-0.4, -0.02, -0.55), (0.4, 1.2, 1.36))
    b.passo = 0.0085
    b.alvos = {P: 6800, PL: 900, G: 500, L: 600}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  ÍGNEA 4. VELABRASA — planador de asas de costelas com veios em brasa
# =============================================================================
def velabrasa():
    b = Bicho("velabrasa", ["pele", "placa", "garra", "luz"], suave=0.06)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 0.0, 0.5))
    b.osso("tronco", "quadril", (0, 0.02, 0.0))
    b.osso("ombro", "tronco", (0, 0.05, -0.45))
    b.osso("barriga", "tronco", (0, -0.1, 0.0))
    b.cadeia("pescoco", "ombro", [V(0, 0.1, -0.8), V(0, 0.18, -1.15)])
    b.osso("cabeca", "pescoco1", (0, 0.24, -1.48))
    b.osso("mandibula", "cabeca", (0, 0.17, -1.58))
    b.osso("crista", "cabeca", (0, 0.32, -1.42))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 0, 0.95), V(0, -0.01, 1.4), V(0, -0.02, 1.85), V(0, -0.03, 2.3), V(0, -0.03, 2.75)])
    m = b.em("quadril")
    m.elipsoide(P, (0, -0.02, 0.48), (0.19, 0.16, 0.42))
    m = b.em("tronco")
    m.elipsoide(P, (0, 0.0, 0.0), (0.26, 0.2, 0.5), k=0.12)
    m = b.em("barriga")
    m.elipsoide(P, (0, -0.1, 0.05), (0.19, 0.13, 0.4), k=0.1)
    m = b.em("ombro")
    m.elipsoide(P, (0, 0.05, -0.45), (0.27, 0.19, 0.3), k=0.12)
    m.elipsoide(P, (0, -0.12, -0.42), (0.05, 0.1, 0.3), k=0.08)       # quilha do peito
    # ---- pescoço comprido e fino com anéis
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 0.06, -0.6), V(0, 0.1, -0.8), V(0, 0.18, -1.15), V(0, 0.24, -1.48)], 12)
    raios = [interp(t, [0, 1.0], [0.15, 0.085]) for t in np.linspace(0, 1, 12)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=0.06, k_junta=0.02)
    sulcos_tubo(b, P, curva, raios, cad_p, passo=1, r_sulco=(0.004, 0.06))
    # ---- cabeça de focinho longo (bico), crista-lâmina para trás
    m = b.em("cabeca")
    m.elipsoide(P, (0, 0.27, -1.52), (0.11, 0.1, 0.15), k=0.04)
    m.elipsoide(P, (0, 0.23, -1.72), (0.065, 0.055, 0.16), k=0.04)
    m.cone(G, (0, 0.215, -1.82), (0, 0.18, -2.12), 0.05, 0.006, k=0.02)
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.07, 0.32, -1.58), (0.05, 0.022, 0.08), rot=base_y(V(0, 1, 0), V(1, 0, 0.3 * s)), k=0.015)
    lamina(b.em("crista"), PL, V(0, 0.33, -1.6), V(0, 0.42, -1.05), 0.07, 0.012, V(0, 1, 0), k=0.01)
    b.em("crista").elipsoide(L, (0, 0.36, -1.3), (0.006, 0.03, 0.18), rot=base_y(V(0, 1, 0.3)))
    m = b.em("mandibula")
    m.elipsoide(P, (0, 0.17, -1.7), (0.05, 0.025, 0.14), k=0.02)
    m.cone(G, (0, 0.17, -1.8), (0, 0.165, -2.05), 0.035, 0.005, k=0.01)
    Rb = base_y(V(0, 1, 0.12), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 0.2, -1.78), (0.07, 0.006, 0.14), rot=Rb, op=SUBTRAIR, k=0.005)
    b.boca.append((V(0, 0.2, -1.78), (0.08, 0.02, 0.15), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.085, 0.29, -1.6), 0.048, V(s * 0.65, 0.1, -0.75), abertura=60, recuo=22, esp_palp=0.22)
    # ---- asas de costelas: longarina do bordo de ataque (3 ossos) + costelas abertas em leque
    for s, ln in ((1, "d"), (-1, "e")):
        S = np.diag([s, 1.0, 1.0])
        pts = [S @ V(0.22, 0.06, -0.35), S @ V(1.25, 0.2, -0.42), S @ V(2.45, 0.24, -0.3), S @ V(3.55, 0.12, 0.05)]
        nomes = []
        for i in range(3):
            nm = "asa_%s%d" % (ln, i)
            b.osso(nm, "ombro" if i == 0 else nomes[-1], pts[i])
            nomes.append(nm)
        cv = catmull(pts, 18)
        rv = [interp(t, [0, 0.4, 1.0], [0.08, 0.05, 0.012]) for t in np.linspace(0, 1, 18)]
        tubo_cadeia(b, P, cv, rv, nomes, k=0.05, k_junta=0.01)
        for i in range(2, 17, 2):
            sulco_anel(b.em(nomes[osso_na_cadeia(cv[i], [b.p(x) for x in nomes])]), P, cv[i], nz(cv[i + 1] - cv[i - 1]), rv[i] * 0.95, 0.005)
        # costelas: da longarina para trás, cada uma no osso mais perto
        borda = [S @ V(3.55, 0.12, 0.05), S @ V(3.0, 0.06, 0.62), S @ V(2.2, 0.0, 0.95), S @ V(1.4, -0.02, 1.08),
                 S @ V(0.7, -0.02, 1.0), S @ V(0.2, -0.02, 0.85)]
        bd = catmull(borda, 24)
        for j, (a_t, p_b) in enumerate(((0.92, 3.0), (0.72, 2.2), (0.5, 1.4), (0.3, 0.7))):
            a = cv[int(a_t * 17)]
            fim = S @ V(p_b, -0.01 if p_b < 2 else 0.04, interp(p_b, [0.7, 1.4, 2.2, 3.0], [1.0, 1.08, 0.95, 0.62]))
            o = nomes[osso_na_cadeia(a, [b.p(x) for x in nomes])]
            b.em(o).cone(P, a, fim, 0.03, 0.008, k=0.02)
            b.em(o).cone(L, a + (fim - a) * 0.15, fim - (fim - a) * 0.05, 0.006, 0.004)
        # garras do "pulso" (onde a longarina dobra)
        garra_curva(b.em(nomes[2]), G, pts[2] + V(0, 0, -0.03), V(0, -0.3, -1), CIMA, 0.1, 0.022, curva=1.0, n=3)
        garra_curva(b.em(nomes[2]), G, pts[2] + S @ V(0.08, 0, -0.02), S @ V(0.4, -0.3, -1), CIMA, 0.08, 0.018, curva=1.0, n=3)
        ba = catmull(pts, 24)
        bases = [ba[i] + V(0, -0.01, rv[min(17, int(i / 23 * 17))] * 0.3) for i in range(24)]
        curv = [V(0, -0.05, 0) for _ in range(24)]
        b.direta("membrana", lamina_membrana(bases, list(reversed(bd)), n_v=8, raio_uv=8.0, ao_base=0.6, curvar=curv), pesos_de=P)
    # ---- pernas recolhidas
    for s, ln in ((1, "d"), (-1, "e")):
        b.osso("coxa_" + ln, "quadril", (s * 0.12, -0.1, 0.55))
        b.osso("canela_" + ln, "coxa_" + ln, (s * 0.17, -0.22, 0.7))
        b.osso("pe_" + ln, "canela_" + ln, (s * 0.17, -0.26, 0.92))
        b.em("coxa_" + ln).elipsoide(P, (s * 0.14, -0.15, 0.6), (0.055, 0.08, 0.065), k=0.03)
        b.em("canela_" + ln).cone(P, (s * 0.17, -0.22, 0.7), (s * 0.17, -0.26, 0.92), 0.036, 0.028, k=0.02)
        for i in range(3):
            d = nz(V(s * (-0.3 + 0.3 * i), -0.2, 1))
            p1 = V(s * 0.17, -0.26, 0.92) + d * 0.07
            b.em("pe_" + ln).cone(P, V(s * 0.17, -0.26, 0.92), p1, 0.02, 0.014, k=0.01)
            garra_curva(b.em("pe_" + ln), G, p1, d, V(0, -1, 0), 0.05, 0.011, curva=1.2, n=3)
    # ---- cauda com leque de membrana na ponta
    cc, rc = cauda_padrao(b, P, [V(0, 0, 0.75), V(0, 0, 0.95), V(0, -0.01, 1.4), V(0, -0.02, 1.85), V(0, -0.03, 2.3),
                                 V(0, -0.03, 2.75), V(0, -0.03, 2.95)], ([0, 0.2, 1.0], [0.12, 0.06, 0.015]),
                          ["quadril"] + cad_cauda, k=0.05, kj=0.008, n=18, sulco=(0.003, 0.06))
    for sx in (-1, 1):
        bt, tt = [], []
        for i in range(11, 18):
            t = (i - 11) / 6
            bt.append(cc[i] + V(sx * rc[i] * 0.5, 0, 0))
            tt.append(cc[i] + V(sx * (0.05 + 0.32 * math.sin(math.pi * min(t * 0.75 + 0.25, 1.0))), 0, 0.15 * t))
        b.direta("membrana", lamina_membrana(bt, tt, n_v=3, raio_uv=6.0), pesos_de=P)
    for o in b.ossos:
        if o["nome"].startswith("asa"):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-3.7, -0.45, -2.25), (3.7, 0.6, 3.1))
    b.passo = 0.02
    b.alvos = {P: 7200, PL: 500, G: 400, L: 600}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  ÍGNEA 5. CRATERO — o colosso: um vulcão que anda
# =============================================================================
def cratero():
    b = Bicho("cratero", ["pele", "placa", "garra", "rocha", "veio", "luz"], suave=0.8)
    P, PL, G, R, VE, L = "pele", "placa", "garra", "rocha", "veio", "luz"
    rng = np.random.default_rng(7)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 9.4, 6.2))
    b.osso("tronco", "quadril", (0, 10.0, 0.0))
    b.osso("ombro", "tronco", (0, 9.7, -6.2))
    b.osso("barriga", "tronco", (0, 6.6, 0.0))
    b.cadeia("pescoco", "ombro", [V(0, 9.2, -9.6), V(0, 8.4, -11.9)])
    b.osso("cabeca", "pescoco1", (0, 7.6, -13.9))
    b.osso("mandibula", "cabeca", (0, 6.5, -14.6))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 8.8, 10.2), V(0, 7.3, 12.6), V(0, 5.6, 14.6)])
    # ---- corpo maciço
    m = b.em("quadril")
    m.elipsoide(P, (0, 8.8, 6.2), (5.2, 4.2, 4.8))
    m = b.em("tronco")
    m.elipsoide(P, (0, 9.1, 0.0), (6.0, 4.5, 7.0), k=2.0)
    m = b.em("barriga")
    m.elipsoide(P, (0, 6.8, 0.0), (4.8, 2.8, 7.6), k=1.6)
    m = b.em("ombro")
    m.elipsoide(P, (0, 9.0, -6.3), (5.4, 4.3, 4.6), k=2.0)
    m.elipsoide(P, (0, 7.9, -8.6), (3.6, 3.2, 2.5), k=1.4)
    for i in range(8):      # dobras de couro nos flancos
        z = -7.0 + i * 2.0
        for s in (-1, 1):
            q, nn = projetar(b.m, P, [V(s * 7.0, 7.2, z)])
            if not na_pele(b.m, P, q[0]):
                continue
            o = ["ombro", "tronco", "quadril"][osso_na_cadeia(q[0], [b.p("ombro"), b.p("tronco"), b.p("quadril")])]
            b.em(o).elipsoide(P, q[0] + nn[0] * 0.25 + V(0, 0, 1.0), (0.18, 1.9, 0.2), rot=base_y(V(0, 1, 0)), k=0.25, op=SUBTRAIR)
    # ---- o vulcão nas costas: cone de rocha com cratera acesa e chaminés
    m = b.em("tronco")
    m.elipsoide(R, (0, 12.6, 0.0), (5.6, 2.6, 7.2), k=0.8)
    m.cone(R, (0, 12.5, 0.3), (0, 19.0, 0.0), 5.0, 2.3, k=1.4)
    m.cone(R, (2.0, 13.0, -3.6), (2.6, 16.2, -4.4), 2.0, 0.9, k=0.9)       # chaminé da frente
    m.cone(R, (-2.2, 12.6, 4.2), (-2.9, 15.4, 5.2), 2.1, 0.95, k=0.9)      # chaminé de trás
    m.elipsoide(R, (0, 12.2, -5.8), (4.2, 2.0, 3.0), k=0.9)
    m.elipsoide(R, (0, 11.8, 6.0), (4.4, 2.0, 3.2), k=0.9)
    for c, rr in (((3.3, 13.4, 1.6), (2.0, 1.5, 2.4)), ((-3.0, 13.6, -1.2), (2.2, 1.6, 2.6)), ((0.6, 13.2, 5.0), (1.9, 1.4, 2.0)),
                  ((-0.8, 13.4, -4.2), (1.8, 1.4, 2.0))):
        m.elipsoide(R, c, rr, rot=fs.rot_eixo((0, 1, 0), 23 * c[0]), k=0.7)
    m.ruido(R, (0, 14, 0), 0.5, 0.36, oitavas=4, semente=11, cristas=0.6, estratos=0.3, freq_estratos=1.2, raio_bbox=14.0)
    # crateras (subtrações) e lava acesa dentro
    m.esfera(R, (0, 19.6, 0.0), 1.9, op=SUBTRAIR, k=0.5)
    m.esfera(R, (2.65, 16.7, -4.5), 0.75, op=SUBTRAIR, k=0.3)
    m.esfera(R, (-2.95, 15.9, 5.3), 0.8, op=SUBTRAIR, k=0.3)
    m.esfera(L, (0, 18.3, 0.0), 1.55)
    m.esfera(L, (2.55, 15.95, -4.4), 0.55)
    m.esfera(L, (-2.85, 15.2, 5.2), 0.6)
    # veios de magma escorrendo pelo cone (campo próprio, aceso no shader)
    for i in range(11):
        a = i * 2 * math.pi / 11 + rng.uniform(-0.2, 0.2)
        pts = []
        for j in range(6):
            t = j / 5
            raio = 2.1 + t * 3.6
            yy = 18.6 - t * 6.3
            aa = a + math.sin(t * 3.0 + i) * 0.25
            pts.append(V(math.cos(aa) * raio, yy, math.sin(aa) * raio * 1.2))
        q, nn = projetar(b.m, R, pts)
        for j in range(len(q) - 1):
            if not (na_pele(b.m, R, q[j], tol=0.2) and na_pele(b.m, R, q[j + 1], tol=0.2)):
                continue
            r0 = 0.28 * (1 - j / 6) + 0.08
            b.em("tronco").cone(VE, q[j] - nn[j] * 0.08, q[j + 1] - nn[j + 1] * 0.08, r0, r0 * 0.85, k=0.1)
    # ---- pescoço curto e grosso, cabeça baixa blindada
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 9.5, -7.8), V(0, 9.2, -9.6), V(0, 8.4, -11.9), V(0, 7.6, -13.9)], 10)
    raios = [interp(t, [0, 1.0], [3.4, 2.2]) for t in np.linspace(0, 1, 10)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=1.1, k_junta=0.3)
    sulcos_tubo(b, P, curva, raios, cad_p, passo=1, r_sulco=(0.1, 0.04))
    m = b.em("cabeca")
    m.elipsoide(P, (0, 8.2, -14.4), (2.4, 1.9, 2.5), k=0.6)
    m.elipsoide(P, (0, 7.5, -16.3), (1.9, 1.0, 1.9), k=0.6)
    for s in (-1, 1):
        m.elipsoide(P, (s * 1.4, 8.9, -15.2), (1.0, 0.48, 1.3), rot=base_y(V(0, 1, 0), V(1, 0, 0.25 * s)), k=0.4)
        m.elipsoide(P, (s * 1.6, 7.3, -14.9), (0.8, 0.85, 1.1), k=0.5)
        m.elipsoide(P, (s * 0.55, 7.7, -18.0), (0.42, 0.34, 0.3), k=0.2)
        m.esfera(P, (s * 0.55, 7.68, -18.26), 0.2, op=SUBTRAIR, k=0.1)
        b.em("cabeca").esfera(L, (s * 0.55, 7.6, -18.22), 0.14)
    # placas de basalto na testa e no focinho
    for c, s0 in (((0, 10.1, -14.6), 0.95), ((1.1, 9.8, -15.6), 0.7), ((-1.1, 9.8, -15.6), 0.7), ((0, 9.5, -16.4), 0.75),
                  ((0.7, 9.0, -17.2), 0.5), ((-0.7, 9.0, -17.2), 0.5)):
        q, nn = projetar(b.m, P, [V(*c) + V(0, 1.2, 0)])
        placa_hex(b, "cabeca", PL, q[0], nn[0], s0, 0.22, rng.uniform(0, 1), rng, racha=0.6)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 5.9, -16.0), (1.7, 0.78, 1.8), k=0.4)
    m.elipsoide(P, (0, 5.7, -14.9), (1.35, 0.9, 1.3), k=0.5)
    for s in (-1, 1):   # presas de obsidiana nos cantos da boca
        garra_curva(b.em("mandibula"), G, V(s * 1.45, 6.4, -17.0), V(s * 0.3, 0.65, -0.7), V(0, 1, 0.3), 1.6, 0.3, curva=-1.0, n=5, k=0.12)
    Rb = base_y(V(0, 1, 0.08), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 6.62, -16.8), (1.55, 0.06, 1.3), rot=Rb, op=SUBTRAIR, k=0.08)
    b.boca.append((V(0, 6.62, -16.8), (1.65, 0.18, 1.4), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 1.95, 8.35, -15.6), 0.46, V(s * 0.8, 0.0, -0.6), abertura=48, recuo=30, esp_palp=0.18)
    # ---- cauda curta e pesada
    cc, rc = cauda_padrao(b, P, [V(0, 9.0, 9.0), V(0, 8.8, 10.2), V(0, 7.3, 12.6), V(0, 5.6, 14.6), V(0, 4.9, 15.5)],
                          ([0, 1.0], [2.9, 0.8]), ["quadril"] + cad_cauda, k=1.0, kj=0.25, n=10, sulco=(0.08, 0.03))
    b.em("cauda2").elipsoide(R, (0, 5.2, 15.1), (1.3, 1.1, 1.5), k=0.3)
    # placas de basalto nos flancos (fileira baixa)
    flanco = [V(0, 9.5, -7.6), V(0, 10.0, 0.0), V(0, 9.4, 7.6)]
    mosaico(b, P, PL, flanco, ["ombro", "tronco", "quadril"], lambda t: 0.72, lambda t: 96.0, lambda t: 0.26, rng,
            racha=0.5, raio_busca=9.0, gap=0.22, pula=lambda t, a: abs(math.degrees(a)) < 60)
    # ---- quatro patas de pilar
    for s, ln in ((1, "d"), (-1, "e")):
        for par, pai, z in (("f", "ombro", -6.2), ("t", "quadril", 6.3)):
            H = V(s * 4.4, 7.6, z)
            K = V(s * 5.3, 4.3, z + (0.5 if par == "f" else -0.5))
            A = V(s * 5.4, 1.35, z)
            b.osso("coxa_" + par + ln, pai, H)
            b.osso("canela_" + par + ln, "coxa_" + par + ln, K)
            b.osso("pe_" + par + ln, "canela_" + par + ln, A)
            m = b.em("coxa_" + par + ln)
            m.elipsoide(P, H * 0.5 + K * 0.5 + V(0, 0.5, 0), (2.1, 1.9, 2.1), rot=base_y(nz(K - H)), k=1.0)
            m.cone(P, H, K, 1.9, 1.65, k=0.6)
            m = b.em("canela_" + par + ln)
            m.esfera(P, K, 1.75, k=0.4)
            m.cone(P, K, A, 1.65, 1.45, k=0.4)
            for i in range(4):
                t = 0.35 + i * 0.12
                sulco_anel(m, P, K * (1 - t) + A * t, nz(A - K), 1.55 - 0.04 * i, 0.09)
            q, nn = projetar(b.m, P, [K + V(s * 2.0, 0.3, 0)])
            placa_hex(b, "canela_" + par + ln, PL, q[0], nn[0], 0.85, 0.24, rng.uniform(0, 1), rng, racha=0.7)
            pe_colunar(b, "pe_" + par + ln, V(s * 5.4, 0.0, z), 1.7, V(0, 0, -1), n_dedos=4, abre=95, alt=1.15, unha=0.2)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-8.2, -0.3, -18.8), (8.2, 20.2, 16.8))
    b.passo = 0.15
    b.alvos = {P: 15000, PL: 4500, G: 900, R: 11000, VE: 2500, L: 900}
    b.duros = {PL: 32, G: 34, R: 44}
    return b


# =============================================================================
#  Pelagem (Glacialis): mechas em anéis em volta de um eixo do corpo
# =============================================================================
def tufo(b, osso, campo, q, n, comp, raio, rng, desce=1.0, para_tras=0.25, k=0.03, frente=V(0, 0, -1)):
    """Uma mecha: dois cones que afinam, saindo da pele e caindo com o peso."""
    L = comp * rng.uniform(0.7, 1.25)
    r = raio * rng.uniform(0.75, 1.2)
    dirr = nz(n * 0.55 + V(0, -1, 0) * desce + nz(-frente) * para_tras + rng.normal(0, 0.14, 3))
    a = q - n * r * 0.4
    m1 = a + dirr * L * 0.55 + n * r * 0.3
    p2 = a + nz(dirr + V(0, -0.35 * desce, 0)) * L
    mm = b.em(osso)
    mm.cone(campo, a, m1, r, r * 0.7, k=k)
    mm.cone(campo, m1, p2, r * 0.7, r * 0.12, k=k * 0.5)


def pelagem(b, campo_base, campo, eixo, cad, angs, n_z, comp_t, raio_t, rng, raio_busca=3.0, desce=1.0,
            para_tras=0.25, k=0.03, t0=0.0, t1=1.0, jitter=1.0):
    """Mechas em anéis em volta do eixo (frente -> trás): angs = ângulos (graus,
    0 = dorso, 90 = flanco, 180 = ventre), dos dois lados."""
    cab = [b.p(x) for x in cad]
    curva = catmull(eixo, 200)
    for iz in range(n_z):
        t = t0 + (t1 - t0) * (iz + rng.uniform(-0.3, 0.3) * jitter) / max(n_z - 1, 1)
        t = min(max(t, 0.0), 1.0)
        i = min(max(int(t * (len(curva) - 1)), 1), len(curva) - 2)
        p = curva[i]
        d = nz(curva[i + 1] - curva[i - 1])
        cima = nz(CIMA - d * CIMA.dot(d))
        lado = nz(np.cross(d, cima))
        for a_g in angs:
            for s in ((-1, 1) if a_g > 1 else (1,)):
                a = math.radians(a_g + rng.uniform(-6, 6) * jitter) * s
                dirr = cima * math.cos(a) + lado * math.sin(a)
                r = pele_no_raio(b, campo_base, p, dirr, raio_busca)
                if r is None:
                    continue
                o = cad[osso_na_cadeia(r[0], cab)]
                tufo(b, o, campo, r[0], r[1], comp_t(t), raio_t(t), rng, desce=desce, para_tras=para_tras, k=k, frente=-d)


def mecha(b, osso, campo, q, n, fluxo, L, w, t, rng, ergue=0.22, cacho=0.25, k=0.02, torce=0.12, fios=1, abre=0.22):
    """Mecha de pelo de verdade: achatada (largura x espessura), sai da pele
    DEITADA no sentido do fluxo, com volume na raiz, dobra no meio com o peso
    e afina até uma ponta fina (lâmina de seção em losango) que se abre um
    pouco para fora. Várias fileiras sobrepostas viram camadas (telhado)."""
    n = nz(n)
    fl = np.asarray(fluxo, float)
    f = fl - n * float(np.dot(fl, n))
    if np.linalg.norm(f) < 1e-4:
        f = V(0, -1, 0) - n * float(-n[1])
    f = nz(f)
    u = nz(np.cross(n, f))
    L = L * rng.uniform(0.8, 1.22)
    w = w * rng.uniform(0.8, 1.15)
    tw = rng.normal(0, torce)
    a = q - n * t * 0.55
    d1 = nz(f * math.cos(ergue) + n * math.sin(ergue) + u * tw)
    m1 = a + d1 * L * 0.5
    d2 = nz(f + V(0, -0.3, 0) + n * (cacho * rng.uniform(0.2, 1.2)) + u * tw * 1.6)
    p2 = m1 + d2 * L * 0.58
    mm = b.em(osso)
    mm.elipsoide(campo, a * 0.45 + m1 * 0.55, (w * 0.5, L * 0.33, t * 0.5), rot=base_y(d1, u), k=k)
    if fios <= 1:
        lamina(mm, campo, m1 - d1 * L * 0.16, p2, w * 0.42, t * 0.42, u, k=k)
        return
    # corpo da mecha até um terço, depois ela se desfia em fios finos de
    # comprimentos desiguais, levemente abertos em leque (ponta fibrosa)
    m2 = m1 + d2 * L * 0.2
    lamina(mm, campo, m1 - d1 * L * 0.16, m2 + d2 * L * 0.08, w * 0.42, t * 0.42, u, k=k)
    for j in range(fios):
        off = (j - (fios - 1) * 0.5) / max(fios - 1, 1)
        base = m2 + u * off * w * 0.45
        dj = nz(d2 + u * (off * abre + rng.normal(0, 0.05)) + n * rng.uniform(-0.03, 0.07) + V(0, -0.12, 0))
        Lj = L * rng.uniform(0.3, 0.48)
        lamina(mm, campo, base - d2 * L * 0.05, base + dj * Lj, w * 0.22, t * 0.34, u, k=k * 0.5)


def pelagem_mechas(b, campo_base, campo, eixo, cad, angs, n_z, comp, larg, esp, fluxo, rng, raio_busca=3.0,
                   t0=0.0, t1=1.0, jitter=1.0, ergue=0.22, cacho=0.25, k=0.02, fios=1):
    """Fileiras de mechas em anéis em volta do eixo do corpo. comp/larg/esp/fluxo
    são funções (t, ângulo em graus) -> valor; ângulo 0 = dorso, 90 = flanco,
    180 = ventre. As fileiras se sobrepõem como telhas (camadas de pelo)."""
    cab = [b.p(x) for x in cad]
    curva = catmull(eixo, 200)
    for iz in range(n_z):
        t = t0 + (t1 - t0) * (iz + rng.uniform(-0.3, 0.3) * jitter) / max(n_z - 1, 1)
        t = min(max(t, 0.0), 1.0)
        i = min(max(int(t * (len(curva) - 1)), 1), len(curva) - 2)
        p = curva[i]
        d = nz(curva[i + 1] - curva[i - 1])
        cima = nz(CIMA - d * CIMA.dot(d))
        lado = nz(np.cross(d, cima))
        for a_g in angs:
            for s in ((-1, 1) if a_g > 1 else (1,)):
                ag = a_g + rng.uniform(-5, 5) * jitter + (iz % 2) * 4.0     # fileiras desencontradas
                a = math.radians(ag) * s
                dirr = cima * math.cos(a) + lado * math.sin(a)
                r = pele_no_raio(b, campo_base, p, dirr, raio_busca)
                if r is None:
                    continue
                o = cad[osso_na_cadeia(r[0], cab)]
                fx = np.asarray(fluxo(t, ag), float)
                fx = V(fx[0] * s, fx[1], fx[2])
                mecha(b, o, campo, r[0], r[1], fx, comp(t, ag), larg(t, ag), esp(t, ag), rng, ergue=ergue, cacho=cacho, k=k,
                      fios=fios)


def casco(b, osso, c, r, frente, rng, alt, n_dedos=2, P="pele", G="garra", PE=None, punho=None, esporao=True):
    """Pé de casco esculpido: quartela de pele, n dedos de queratina (sola
    chata, parede curva e bico na frente, fenda entre eles), esporões atrás
    e, se PE, um punho de pelo caindo por cima da coroa do casco."""
    m = b.em(osso)
    f = nz(frente)
    ld = nz(np.cross(CIMA, f))
    topo = c + V(0, alt * 2.6, 0) - f * r * 0.12
    m.cone(P, topo, c + V(0, alt * 1.05, 0) + f * r * 0.12, r * 0.52, r * 0.6, k=r * 0.18)
    m.elipsoide(P, c + V(0, alt * 1.25, 0) + f * r * 0.1, (r * 0.62, alt * 0.45, r * 0.62), k=r * 0.15)    # coroa
    abre = 0.0 if n_dedos == 1 else (0.5 if n_dedos == 2 else 0.75)
    for i in range(n_dedos):
        tt = 0.0 if n_dedos == 1 else (i / (n_dedos - 1)) * 2.0 - 1.0
        dd = nz(f + ld * tt * abre * 0.55)
        lado_d = nz(np.cross(CIMA, dd))
        cc = c + ld * tt * r * (0.42 if n_dedos == 2 else 0.5) + dd * r * 0.3 + V(0, alt * 0.55, 0)
        rr = r * (0.36 if n_dedos == 2 else 0.3)
        mg = b.em(osso)
        mg.elipsoide(G, cc, (rr, r * 0.58, alt * 0.66), rot=base_y(dd, lado_d), k=r * 0.05)
        lamina(mg, G, cc - dd * r * 0.1 + V(0, alt * 0.05, 0), cc + dd * r * 0.62 - V(0, alt * 0.42, 0), rr * 0.8, alt * 0.48,
               lado_d, k=r * 0.06)
    mg = b.em(osso)
    mg.caixa(G, c - V(0, r * 1.5, 0), (r * 2.5, r * 1.5, r * 2.5), op=SUBTRAIR)        # sola chata no chão
    if n_dedos >= 2:
        for i in range(n_dedos - 1):
            tt = ((i + 0.5) / (n_dedos - 1)) * 2.0 - 1.0
            mg.caixa(G, c + ld * tt * r * 0.5 + f * r * 0.45 + V(0, alt * 0.6, 0), (r * 0.035, alt * 0.9, r * 0.55),
                     rot=base_y(V(0, 1, 0), ld), op=SUBTRAIR, k=0.0)
    if esporao:
        for s in (-1, 1):
            garra_curva(b.em(osso), G, c - f * r * 0.5 + ld * s * r * 0.28 + V(0, alt * 1.35, 0), nz(-f + V(0, -0.8, 0)), CIMA,
                        r * 0.32, r * 0.1, curva=0.5, n=3)
    if PE is not None:
        L, w, t, n_m = punho
        for i in range(n_m):
            a = 2 * math.pi * i / n_m + rng.uniform(-0.15, 0.15)
            dirr = V(math.cos(a), 0.0, math.sin(a))
            rr = pele_no_raio(b, P, c + V(0, alt * 2.3, 0), dirr, r * 2.0)
            if rr is not None:
                mecha(b, osso, PE, rr[0], rr[1], V(0, -1, 0) + dirr * 0.15, L, w, t, rng, ergue=0.35, cacho=0.4, k=0.01)


# =============================================================================
#  GLACIALIS 1. GEADEIRO — hexápode de manada: pelagem e escudos de gelo
# =============================================================================
def geadeiro():
    b = Bicho("geadeiro", ["pele", "pelo", "cristal", "garra"], suave=0.22)
    P, PE, CR, G = "pele", "pelo", "cristal", "garra"
    rng = np.random.default_rng(41)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 2.0, 1.7))
    b.osso("tronco", "quadril", (0, 2.15, 0.0))
    b.osso("ombro", "tronco", (0, 2.2, -1.6))
    b.osso("barriga", "tronco", (0, 1.45, 0.0))
    b.cadeia("pescoco", "ombro", [V(0, 2.3, -2.45), V(0, 2.1, -3.0)])
    b.osso("cabeca", "pescoco1", (0, 1.85, -3.45))
    b.osso("mandibula", "cabeca", (0, 1.58, -3.6))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 2.05, 2.75), V(0, 1.85, 3.35), V(0, 1.6, 3.85)])
    # ---- tronco comprido (seis patas), corcova de gordura, ventre recolhido
    m = b.em("quadril")
    m.elipsoide(P, (0, 1.98, 1.7), (1.0, 0.95, 1.15))
    m = b.em("tronco")
    m.elipsoide(P, (0, 2.08, 0.0), (1.12, 1.02, 1.5), k=0.5)
    m = b.em("barriga")
    m.elipsoide(P, (0, 1.52, 0.0), (0.9, 0.6, 1.9), k=0.45)
    m = b.em("ombro")
    m.elipsoide(P, (0, 2.15, -1.6), (1.08, 1.05, 1.0), k=0.5)
    m.elipsoide(P, (0, 1.75, -2.1), (0.72, 0.7, 0.6), k=0.35)
    m.elipsoide(P, (0, 2.85, -1.35), (0.72, 0.48, 0.95), k=0.45)        # corcova
    # ---- pescoço baixo e grosso
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 2.45, -1.95), V(0, 2.3, -2.45), V(0, 2.1, -3.0), V(0, 1.88, -3.45)], 10)
    raios = [interp(t, [0, 1.0], [0.8, 0.5]) for t in np.linspace(0, 1, 10)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=0.3, k_junta=0.08)
    sulcos_tubo(b, P, curva, raios, cad_p, passo=1, r_sulco=(0.02, 0.04))
    # ---- cabeça comprida de fuça larga (fuça a neve atrás de líquen)
    m = b.em("cabeca")
    m.elipsoide(P, (0, 1.96, -3.58), (0.46, 0.42, 0.5), k=0.2)
    m.elipsoide(P, (0, 1.77, -4.05), (0.36, 0.3, 0.52), k=0.2)
    m.elipsoide(P, (0, 1.7, -4.5), (0.31, 0.25, 0.2), k=0.12)
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.33, 2.17, -3.78), (0.2, 0.09, 0.3), rot=base_y(V(0, 1, 0), V(1, 0, 0.3 * s)), k=0.07)
        m.elipsoide(P, (s * 0.36, 1.78, -3.75), (0.18, 0.2, 0.3), k=0.1)
        m.elipsoide(P, (s * 0.13, 1.76, -4.68), (0.06, 0.04, 0.05), k=0.02, op=SUBTRAIR)       # narinas
        for i in range(3):
            m.elipsoide(P, (s * 0.3, 1.8 + i * 0.05, -4.2 + i * 0.1), (0.012, 0.1, 0.015), rot=base_y(V(0, 1, 0.7)), k=0.012, op=SUBTRAIR)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 1.52, -4.05), (0.3, 0.13, 0.5), k=0.12)
    m.elipsoide(P, (0, 1.5, -3.7), (0.32, 0.2, 0.3), k=0.12)
    Rb = base_y(V(0, 1, 0.04), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 1.635, -4.2), (0.33, 0.014, 0.48), rot=Rb, op=SUBTRAIR, k=0.01)
    b.boca.append((V(0, 1.635, -4.2), (0.36, 0.05, 0.5), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.4, 2.0, -3.8), 0.085, V(s * 0.8, 0.1, -0.6), abertura=52, recuo=24, esp_palp=0.24)
    # presas de cristal bifurcadas (raspam o gelo) e coroa de cristais na testa
    for s in (-1, 1):
        base = V(s * 0.27, 1.6, -3.95)
        d1 = nz(V(s * 0.35, -0.42, -1))
        espinho_cristal(b.em("cabeca"), CR, base, d1, 0.9, 0.075, k=0.01)
        espinho_cristal(b.em("cabeca"), CR, base + d1 * 0.32, nz(V(s * 0.95, 0.2, -0.75)), 0.45, 0.05, k=0.008)
        espinho_cristal(b.em("cabeca"), CR, base + d1 * 0.55, nz(V(s * 0.2, 0.35, -1)), 0.3, 0.035, k=0.006)
    for i in range(5):
        a = math.radians(-50 + i * 25)
        c = V(math.sin(a) * 0.3, 2.3 + math.cos(a) * 0.05, -3.55 + abs(math.sin(a)) * 0.1)
        espinho_cristal(b.em("cabeca"), CR, c, nz(V(math.sin(a) * 0.8, 1.0, 0.55)), 0.28 + 0.12 * math.cos(a), 0.045, k=0.008)
    # ---- escudos de gelo translúcido no dorso (crescem do couro)
    dorso = [V(0, 2.3, -2.5), V(0, 2.45, -1.6), V(0, 2.2, 0.0), V(0, 2.08, 1.7), V(0, 1.95, 2.75), V(0, 1.7, 3.5)]
    cad_d = ["pescoco0", "ombro", "tronco", "quadril", "cauda0", "cauda1"]
    # ---- cauda curta
    cc, rc = cauda_padrao(b, P, [V(0, 2.1, 2.3), V(0, 2.05, 2.75), V(0, 1.85, 3.35), V(0, 1.6, 3.85), V(0, 1.45, 4.1)],
                          ([0, 1.0], [0.6, 0.2]), ["quadril"] + cad_cauda, k=0.2, kj=0.05, n=10, sulco=(0.015, 0.04))
    mosaico(b, P, CR, dorso, cad_d, lambda t: interp(t, [0, 0.3, 0.7, 1.0], [0.2, 0.28, 0.25, 0.14]),
            lambda t: interp(t, [0, 0.2, 0.7, 1.0], [30, 42, 40, 30]),
            lambda t: interp(t, [0, 0.3, 1.0], [0.08, 0.13, 0.06]), rng, racha=0.55, raio_busca=2.4, gap=0.05)
    # ---- pelagem em camadas: mechas deitadas para trás no alto do flanco,
    #      cada vez mais compridas e caídas até a saia que cobre as coxas
    def fl_flanco(t, ag):
        k = min(max((ag - 48.0) / 90.0, 0.0), 1.0)
        return V(0.12 * k, -0.35 - 1.2 * k, 1.0 - 0.45 * k)
    pelagem_mechas(b, P, PE, [V(0, 2.2, -2.1), V(0, 2.15, -1.0), V(0, 2.05, 0.4), V(0, 1.95, 1.8), V(0, 1.9, 2.6)],
                   ["ombro", "ombro", "tronco", "quadril", "quadril"], [30, 38, 46, 53, 60, 67, 74, 81, 88, 95, 102, 109, 116, 123, 131, 140], 34,
                   lambda t, ag: interp(ag, [30, 46, 90, 140], [0.3, 0.42, 0.66, 1.0]) * interp(t, [0, 0.2, 0.8, 1.0], [0.85, 1.0, 1.0, 0.8]),
                   lambda t, ag: interp(ag, [46, 140], [0.17, 0.22]), lambda t, ag: 0.075, fl_flanco, rng,
                   raio_busca=2.4, ergue=0.1, cacho=0.18, k=0.02, fios=3)
    # capa do pescoço e barba do peito (mais comprida, caindo para a frente e para baixo)
    pelagem_mechas(b, P, PE, [V(0, 2.25, -2.2), V(0, 2.05, -2.85), V(0, 1.85, -3.3)], ["ombro", "pescoco0", "pescoco1"],
                   [55, 75, 95, 120, 150, 178], 7, lambda t, ag: interp(ag, [55, 178], [0.5, 0.8]),
                   lambda t, ag: 0.2, lambda t, ag: 0.08, lambda t, ag: V(0, -1.0, 0.45 if ag < 120 else -0.1), rng,
                   raio_busca=1.6, ergue=0.15, cacho=0.22, fios=3)
    # tufo da cauda
    pelagem_mechas(b, P, PE, [V(0, 1.95, 2.3), V(0, 1.85, 3.0), V(0, 1.62, 3.6), V(0, 1.45, 4.1)], ["quadril", "cauda0", "cauda1", "cauda2"],
                   [0, 30, 60, 90, 120, 150, 180], 9, lambda t, ag: 0.5, lambda t, ag: 0.17, lambda t, ag: 0.07,
                   lambda t, ag: V(0, -0.7, 1.0), rng, raio_busca=1.2, ergue=0.12, cacho=0.2, fios=3)
    # ---- seis patas: coxa musculosa escondida na saia, canela seca com
    #      tendão, casco fendido de queratina e punho de pelo sobre a coroa
    for s, ln in ((1, "d"), (-1, "e")):
        for par, pai, z, dk in (("f", "ombro", -1.75, 0.22), ("m", "tronco", 0.05, 0.2), ("t", "quadril", 1.75, -0.26)):
            H = V(s * 0.82, 1.85, z)
            K = V(s * 0.92, 1.0, z + dk)
            A = V(s * 0.92, 0.36, z)
            b.osso("coxa_" + par + ln, pai, H)
            b.osso("canela_" + par + ln, "coxa_" + par + ln, K)
            b.osso("pe_" + par + ln, "canela_" + par + ln, A)
            m = b.em("coxa_" + par + ln)
            m.elipsoide(P, H * 0.55 + K * 0.45, (0.38, 0.66, 0.46), rot=base_y(nz(H - K)), k=0.3)
            m.cone(P, H, K, 0.34, 0.22, k=0.15)
            # calça de pelo na coxa (mechas caindo até o joelho)
            for hh in (0.35, 0.6, 0.82):
                for i in range(8):
                    a = math.radians(i * 45 + hh * 40)
                    dd = V(math.cos(a), 0.0, math.sin(a))
                    rr = pele_no_raio(b, P, H * (1 - hh) + K * hh, dd, 0.9)
                    if rr is not None:
                        mecha(b, "coxa_" + par + ln, PE, rr[0], rr[1], V(0, -1, 0.15), 0.5 - hh * 0.15, 0.15, 0.065, rng,
                              ergue=0.1, cacho=0.18, fios=3)
            m = b.em("canela_" + par + ln)
            m.esfera(P, K, 0.21, k=0.06)
            m.cone(P, K, A + V(0, 0.08, 0), 0.19, 0.15, k=0.06)
            atras = 1.0 if par != "t" else -1.0
            m.cone(P, K + V(0, -0.05, 0.13 * atras), A + V(0, 0.16, 0.1 * atras), 0.07, 0.05, k=0.05)    # tendão
            casco(b, "pe_" + par + ln, V(s * 0.92, 0.0, z - 0.04), 0.3, V(0, 0, -1), rng, 0.15, n_dedos=2,
                  P=P, G=G, PE=PE, punho=(0.3, 0.12, 0.05, 11))
            # pelo curto na canela, caindo
            for i in range(7):
                a = math.radians(-90 + i * 30)
                dd = V(s * math.cos(a), 0.0, math.sin(a))
                r = pele_no_raio(b, P, K * 0.55 + A * 0.45, dd, 0.6)
                if r is not None:
                    mecha(b, "canela_" + par + ln, PE, r[0], r[1], V(0, -1, 0.2), 0.3, 0.12, 0.05, rng, ergue=0.12, fios=2)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_")):
            b.rigidez[o["nome"]] = 0.45
    b.caixa = ((-2.0, -0.12, -5.0), (2.0, 3.8, 4.8))
    b.passo = 0.03
    b.alvos = {P: 9000, PE: 30000, CR: 5200, G: 1600}
    b.duros = {CR: 30, G: 34}
    return b


# =============================================================================
#  GLACIALIS 2. NEVASCO — predador de quatro olhos e juba de agulhas de gelo
# =============================================================================
def nevasco():
    b = Bicho("nevasco", ["pele", "pelo", "cristal", "garra"], suave=0.08)
    P, PE, CR, G = "pele", "pelo", "cristal", "garra"
    rng = np.random.default_rng(53)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 1.5, 0.7))
    b.osso("tronco", "quadril", (0, 1.55, -0.15))
    b.osso("ombro", "tronco", (0, 1.62, -0.98))
    b.osso("barriga", "tronco", (0, 1.25, -0.2))
    b.cadeia("pescoco", "ombro", [V(0, 1.76, -1.38), V(0, 1.9, -1.72)])
    b.osso("cabeca", "pescoco1", (0, 1.98, -2.04))
    b.osso("mandibula", "cabeca", (0, 1.82, -2.14))
    b.osso("juba", "pescoco0", (0, 1.95, -1.3))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 1.52, 1.2), V(0, 1.45, 1.75), V(0, 1.33, 2.3), V(0, 1.2, 2.85),
                                               V(0, 1.1, 3.35), V(0, 1.05, 3.8)])
    m = b.em("quadril")
    m.elipsoide(P, (0, 1.48, 0.7), (0.4, 0.39, 0.55))
    m = b.em("tronco")
    m.elipsoide(P, (0, 1.53, -0.2), (0.43, 0.43, 0.68), k=0.25)
    m = b.em("barriga")
    m.elipsoide(P, (0, 1.32, -0.35), (0.32, 0.26, 0.45), k=0.2)
    m = b.em("ombro")
    m.elipsoide(P, (0, 1.6, -0.98), (0.44, 0.46, 0.44), k=0.25)
    m.elipsoide(P, (0, 1.42, -1.16), (0.3, 0.32, 0.3), k=0.15)
    for s in (-1, 1):       # escápulas marcadas
        m.elipsoide(P, (s * 0.26, 1.92, -0.92), (0.14, 0.1, 0.3), rot=base_y(V(0, 1, 0.2)), k=0.1)
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 1.66, -1.02), V(0, 1.76, -1.38), V(0, 1.9, -1.72), V(0, 1.98, -2.04)], 12)
    raios = [interp(t, [0, 0.5, 1.0], [0.36, 0.25, 0.2]) for t in np.linspace(0, 1, 12)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=0.15, k_junta=0.04)
    sulcos_tubo(b, P, curva, raios, cad_p, passo=1, r_sulco=(0.01, 0.03))
    # ---- cabeça larga, focinho curto e forte
    m = b.em("cabeca")
    m.elipsoide(P, (0, 2.04, -2.12), (0.23, 0.19, 0.26), k=0.08)
    m.elipsoide(P, (0, 1.96, -2.42), (0.15, 0.12, 0.25), k=0.08)
    m.elipsoide(P, (0, 1.95, -2.64), (0.09, 0.075, 0.08), k=0.05)
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.13, 2.13, -2.26), (0.1, 0.035, 0.15), rot=base_y(V(0, 1, 0), V(1, 0, 0.35 * s)), k=0.04)
        m.elipsoide(P, (s * 0.17, 1.95, -2.2), (0.09, 0.1, 0.14), k=0.05)
        m.elipsoide(P, (s * 0.045, 1.98, -2.71), (0.022, 0.016, 0.02), k=0.01, op=SUBTRAIR)
        for i in range(3):
            m.elipsoide(P, (s * 0.1, 2.02 + i * 0.02, -2.5 + i * 0.06), (0.008, 0.05, 0.01), rot=base_y(V(0, 1, 0.8)), k=0.008, op=SUBTRAIR)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 1.82, -2.4), (0.12, 0.06, 0.27), k=0.04)
    m.elipsoide(P, (0, 1.84, -2.18), (0.15, 0.09, 0.14), k=0.05)
    Rb = base_y(V(0, 1, 0.03), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 1.88, -2.42), (0.15, 0.01, 0.3), rot=Rb, op=SUBTRAIR, k=0.008)
    b.boca.append((V(0, 1.88, -2.42), (0.17, 0.04, 0.32), Rb))
    dentes(b.em("cabeca"), G, [(s * 0.075, 1.89, -2.6) for s in (-1, 1)], V(0, -1, -0.1), 0.12, 0.022)
    dentes(b.em("cabeca"), G, [(s * (0.1 - i * 0.008), 1.89, -2.5 + i * 0.06) for s in (-1, 1) for i in range(4)], V(0, -1, 0), 0.04, 0.012)
    dentes(b.em("mandibula"), G, [(s * 0.065, 1.87, -2.56) for s in (-1, 1)], V(0, 1, -0.15), 0.08, 0.018)
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.14, 2.06, -2.3), 0.05, V(s * 0.42, 0.08, -0.9), abertura=55, recuo=24, esp_palp=0.24)
        olho_completo(b, ln + "2", "cabeca", V(s * 0.19, 2.11, -2.14), 0.034, V(s * 0.85, 0.25, -0.45), abertura=50, recuo=20, esp_palp=0.24)
    # ---- juba de agulhas de gelo (osso próprio: arrepia no alerta)
    for i in range(18):
        t = i / 17
        a = math.radians(interp(t, [0, 1], [-80, 80]) + rng.uniform(-8, 8))
        zc = -1.25 - 0.3 * math.cos(math.radians(interp(t, [0, 1], [-80, 80])) * 0.8) + rng.uniform(-0.12, 0.12)
        dd = V(math.sin(a), math.cos(a), 0)
        r = pele_no_raio(b, P, V(0, 1.78, zc), dd, 1.0)
        if r is None:
            continue
        L = 0.42 + 0.25 * math.cos(a) + rng.uniform(-0.05, 0.08)
        espinho_cristal(b.em("juba"), CR, r[0] - r[1] * 0.03, nz(r[1] * 0.55 + V(0, 0.25, 1.0)), L, 0.03 + 0.012 * math.cos(a), k=0.006)
    # ---- pelagem: colar no pescoço, franja no ventre e no antebraço
    pelagem_mechas(b, P, PE, [V(0, 1.6, -0.95), V(0, 1.75, -1.4), V(0, 1.9, -1.8)], ["ombro", "pescoco0", "pescoco1"],
                   [90, 105, 120, 135, 150, 165, 178], 8, lambda t, ag: 0.3, lambda t, ag: 0.075, lambda t, ag: 0.032,
                   lambda t, ag: V(0, -1.0, 0.6), rng, raio_busca=1.0, ergue=0.25, cacho=0.3, k=0.01)
    pelagem_mechas(b, P, PE, [V(0, 1.4, -0.7), V(0, 1.4, 0.0), V(0, 1.42, 0.6)], ["ombro", "tronco", "quadril"],
                   [140, 152, 164, 176], 11, lambda t, ag: 0.26, lambda t, ag: 0.07, lambda t, ag: 0.03,
                   lambda t, ag: V(0, -1.0, 0.5), rng, raio_busca=1.0, ergue=0.2, cacho=0.25, k=0.01)
    # crina curta e deitada ao longo da espinha (quebra o liso do dorso)
    pelagem_mechas(b, P, PE, [V(0, 1.6, -1.05), V(0, 1.6, -0.4), V(0, 1.55, 0.3), V(0, 1.5, 0.9)],
                   ["ombro", "tronco", "tronco", "quadril"], [0, 14, 28], 16, lambda t, ag: interp(t, [0, 1], [0.24, 0.14]),
                   lambda t, ag: 0.06, lambda t, ag: 0.028, lambda t, ag: V(0, -0.2, 1.0), rng, raio_busca=0.8,
                   ergue=0.12, cacho=0.15, k=0.008)
    for s in (-1, 1):   # bochechas de pelo
        for i in range(5):
            r = pele_no_raio(b, P, V(0, 1.98, -2.15 + i * 0.04), V(s, -0.3 + i * 0.12, 0.2), 0.6)
            if r is not None:
                tufo(b, "cabeca", PE, r[0], r[1], 0.16, 0.03, rng, desce=0.4, para_tras=1.0, k=0.01)
    # ---- cauda comprida com ponta de cristal
    cc, rc = cauda_padrao(b, P, [V(0, 1.5, 0.95), V(0, 1.52, 1.2), V(0, 1.45, 1.75), V(0, 1.33, 2.3), V(0, 1.2, 2.85),
                                 V(0, 1.1, 3.35), V(0, 1.05, 3.8), V(0, 1.02, 4.0)],
                          ([0, 0.3, 1.0], [0.3, 0.17, 0.05]), ["quadril"] + cad_cauda, k=0.1, kj=0.03, n=20, sulco=(0.006, 0.05))
    pelagem(b, P, PE, [cc[13], cc[16], cc[19]], ["cauda3", "cauda4", "cauda5"], [0, 45, 90, 135, 180], 4,
            lambda t: 0.22, lambda t: 0.035, rng, raio_busca=0.5, desce=0.3, para_tras=1.0, k=0.01)
    espinho_cristal(b.em("cauda5"), CR, cc[-1] - V(0, 0, 0.04), V(0, -0.05, 1), 0.38, 0.045, k=0.006)
    # ---- pernas digitígradas, patas largas de neve
    for s, ln in ((1, "d"), (-1, "e")):
        perna_digitigrada(b, "t" + ln, "quadril", V(s * 0.32, 1.42, 0.75), V(s * 0.39, 0.9, 0.35), V(s * 0.39, 0.42, 0.75),
                          V(s * 0.39, 0.05, 0.52), 0.29, 0.14, 0.07, n_dedos=4, comp_dedo=0.26, unha=0.4)
        perna_digitigrada(b, "f" + ln, "ombro", V(s * 0.32, 1.45, -0.98), V(s * 0.38, 0.86, -0.8), V(s * 0.39, 0.38, -1.1),
                          V(s * 0.39, 0.05, -1.3), 0.25, 0.12, 0.065, n_dedos=4, comp_dedo=0.24, unha=0.45, esporao=False)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_", "dedos")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-0.85, -0.06, -2.95), (0.85, 2.75, 4.55))
    b.passo = 0.02
    b.alvos = {P: 10500, PE: 6500, CR: 3200, G: 1500}
    b.duros = {CR: 30, G: 34}
    return b


# =============================================================================
#  GLACIALIS 3. FLOCO — saltador pequeno e felpudo de chifres de cristal
# =============================================================================
def floco():
    b = Bicho("floco", ["pele", "pelo", "cristal", "garra"], suave=0.035)
    P, PE, CR, G = "pele", "pelo", "cristal", "garra"
    rng = np.random.default_rng(61)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 0.44, 0.12))
    b.osso("tronco", "quadril", (0, 0.56, -0.02))
    b.osso("ombro", "tronco", (0, 0.68, -0.12))
    b.osso("barriga", "tronco", (0, 0.47, -0.06))
    b.osso("pescoco0", "ombro", (0, 0.78, -0.2))
    b.osso("cabeca", "pescoco0", (0, 0.88, -0.25))
    b.osso("mandibula", "cabeca", (0, 0.83, -0.31))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 0.46, 0.3), V(0, 0.5, 0.45), V(0, 0.56, 0.58), V(0, 0.6, 0.68)])
    m = b.em("quadril")
    m.elipsoide(P, (0, 0.44, 0.12), (0.13, 0.15, 0.17))
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.1, 0.4, 0.1), (0.06, 0.1, 0.12), rot=base_y(V(0, 1, -0.5)), k=0.05)
    m = b.em("tronco")
    m.elipsoide(P, (0, 0.55, -0.03), (0.13, 0.16, 0.14), rot=base_y(V(0, 1, -0.4)), k=0.06)
    m = b.em("barriga")
    m.elipsoide(P, (0, 0.47, -0.07), (0.11, 0.12, 0.11), k=0.05)
    m = b.em("ombro")
    m.elipsoide(P, (0, 0.68, -0.13), (0.1, 0.11, 0.1), k=0.05)
    b.em("pescoco0").cone(P, (0, 0.7, -0.14), (0, 0.86, -0.23), 0.085, 0.075, k=0.04)
    m = b.em("cabeca")
    m.elipsoide(P, (0, 0.93, -0.27), (0.1, 0.09, 0.11), k=0.04)
    m.elipsoide(P, (0, 0.89, -0.36), (0.06, 0.05, 0.07), k=0.03)
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.065, 0.88, -0.29), (0.05, 0.05, 0.06), k=0.03)
        m.elipsoide(P, (s * 0.06, 0.985, -0.32), (0.048, 0.02, 0.05), rot=base_y(V(0, 1, 0), V(1, 0, 0.3 * s)), k=0.015)
        m.elipsoide(P, (s * 0.018, 0.895, -0.425), (0.008, 0.006, 0.008), op=SUBTRAIR, k=0.003)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 0.845, -0.35), (0.045, 0.02, 0.06), k=0.02)
    Rb = base_y(V(0, 1, 0.2), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 0.862, -0.37), (0.04, 0.004, 0.06), rot=Rb, op=SUBTRAIR, k=0.004)
    b.boca.append((V(0, 0.862, -0.37), (0.045, 0.012, 0.07), Rb))
    dentes(b.em("cabeca"), G, [(s * 0.012, 0.864, -0.415) for s in (-1, 1)], V(0, -1, -0.1), 0.022, 0.006)
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.072, 0.945, -0.33), 0.03, V(s * 0.66, 0.12, -0.74), abertura=54, recuo=22, esp_palp=0.26)
        # chifres de cristal curvos para trás
        c0 = V(s * 0.05, 1.0, -0.26)
        pts = [c0, c0 + V(s * 0.03, 0.07, 0.03), c0 + V(s * 0.06, 0.11, 0.1), c0 + V(s * 0.07, 0.11, 0.18)]
        cv = catmull(pts, 8)
        for i in range(len(cv) - 1):
            r0 = 0.02 * (1 - i / 8) + 0.003
            b.em("cabeca").cone(CR, cv[i], cv[i + 1], r0, r0 * 0.85, k=0.004)
        espinho_cristal(b.em("cabeca"), CR, c0 + V(s * 0.02, 0.04, 0.0), nz(V(s * 0.8, 0.6, -0.2)), 0.06, 0.009, k=0.002)
        # orelhas em leque (membrana fina, translúcida)
        b.osso("orelha_" + ln, "cabeca", (s * 0.09, 0.96, -0.22))
        bases, topos = [], []
        for i in range(9):
            t = i / 8
            ang = math.radians(-60 + 120 * t)
            bq = V(s * 0.09, 0.96, -0.22) + V(0, math.sin(ang) * 0.03, math.cos(ang) * 0.02)
            L2 = 0.15 * (0.6 + 0.4 * math.sin(math.pi * t))
            bases.append(bq)
            topos.append(bq + nz(V(s * 1.0, math.sin(ang) * 0.8 + 0.45, 0.45 + math.cos(ang) * 0.2)) * L2)
        b.em("orelha_" + ln).esfera(P, V(s * 0.09, 0.96, -0.22), 0.022, k=0.01)
        b.direta("membrana", lamina_membrana(bases, topos, n_v=4, raio_uv=8.0, ao_base=0.55), osso="orelha_" + ln)
    # ---- cauda curta e felpuda (pluma)
    cc, rc = cauda_padrao(b, P, [V(0, 0.44, 0.22), V(0, 0.46, 0.3), V(0, 0.5, 0.45), V(0, 0.56, 0.58), V(0, 0.6, 0.68),
                                 V(0, 0.62, 0.72)], ([0, 1.0], [0.06, 0.02]), ["quadril"] + cad_cauda, k=0.02, kj=0.005, n=12,
                          sulco=(0.002, 0.08))
    pelagem(b, P, PE, [cc[2], cc[6], cc[11]], ["cauda0", "cauda1", "cauda3"], [0, 40, 80, 120, 160], 5,
            lambda t: interp(t, [0, 1], [0.08, 0.14]), lambda t: 0.022, rng, raio_busca=0.2, desce=0.15, para_tras=1.0, k=0.006)
    # ---- pelagem no dorso, no peito e nas bochechas
    pelagem(b, P, PE, [V(0, 0.8, -0.2), V(0, 0.68, -0.12), V(0, 0.56, -0.02), V(0, 0.46, 0.12), V(0, 0.44, 0.26)],
            ["pescoco0", "ombro", "tronco", "quadril", "quadril"], [0, 30, 60, 90, 120], 9,
            lambda t: 0.075, lambda t: 0.018, rng, raio_busca=0.4, desce=0.45, para_tras=0.7, k=0.006)
    for s in (-1, 1):
        for i in range(4):
            r = pele_no_raio(b, P, V(0, 0.9, -0.28 + i * 0.02), V(s, -0.4 + i * 0.15, 0.2), 0.2)
            if r is not None:
                tufo(b, "cabeca", PE, r[0], r[1], 0.05, 0.012, rng, desce=0.4, para_tras=1.0, k=0.004)
    # ---- bracinhos e pernas de salto
    for s, ln in ((1, "d"), (-1, "e")):
        braco_curto(b, ln, "ombro", V(s * 0.08, 0.66, -0.18), V(s * 0.1, 0.57, -0.22), V(s * 0.1, 0.5, -0.28), 0.026, 0.016, unha=0.02)
        perna_digitigrada(b, ln, "quadril", V(s * 0.12, 0.4, 0.15), V(s * 0.15, 0.26, -0.04), V(s * 0.15, 0.16, 0.24),
                          V(s * 0.15, 0.024, 0.04), 0.1, 0.048, 0.026, n_dedos=3, comp_dedo=0.1, unha=0.3, esporao=False)
        for i in range(6):
            a = math.radians(-60 + i * 24)
            r = pele_no_raio(b, P, V(s * 0.13, 0.33, 0.08), V(s * math.cos(a), 0.2, math.sin(a)), 0.2)
            if r is not None:
                tufo(b, "coxa_" + ln, PE, r[0], r[1], 0.06, 0.014, rng, desce=0.9, k=0.004)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_", "dedos")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-0.36, -0.02, -0.5), (0.36, 1.18, 0.95))
    b.passo = 0.008
    b.alvos = {P: 5600, PE: 5200, CR: 900, G: 300}
    b.duros = {CR: 30, G: 34}
    return b


# =============================================================================
#  GLACIALIS 4. ASAVIDRO — ave de bando de asas de palhetas de cristal
# =============================================================================
def asavidro():
    b = Bicho("asavidro", ["pele", "pelo", "cristal", "garra"], suave=0.03)
    P, PE, CR, G = "pele", "pelo", "cristal", "garra"
    rng = np.random.default_rng(71)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 0.0, 0.22))
    b.osso("tronco", "quadril", (0, 0.01, 0.0))
    b.osso("ombro", "tronco", (0, 0.03, -0.2))
    b.osso("barriga", "tronco", (0, -0.05, 0.0))
    b.cadeia("pescoco", "ombro", [V(0, 0.06, -0.36), V(0, 0.1, -0.5)])
    b.osso("cabeca", "pescoco1", (0, 0.13, -0.63))
    b.osso("mandibula", "cabeca", (0, 0.1, -0.68))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 0, 0.42), V(0, -0.005, 0.62), V(0, -0.01, 0.82), V(0, -0.015, 1.02), V(0, -0.02, 1.22)])
    m = b.em("quadril")
    m.elipsoide(P, (0, -0.01, 0.2), (0.08, 0.07, 0.18))
    m = b.em("tronco")
    m.elipsoide(P, (0, 0.0, 0.0), (0.11, 0.09, 0.22), k=0.05)
    m = b.em("barriga")
    m.elipsoide(P, (0, -0.045, 0.02), (0.08, 0.06, 0.17), k=0.04)
    m = b.em("ombro")
    m.elipsoide(P, (0, 0.025, -0.2), (0.115, 0.085, 0.13), k=0.05)
    m.elipsoide(P, (0, -0.055, -0.19), (0.02, 0.05, 0.12), k=0.03)
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 0.03, -0.27), V(0, 0.06, -0.36), V(0, 0.1, -0.5), V(0, 0.13, -0.63)], 10)
    raios = [interp(t, [0, 1.0], [0.065, 0.04]) for t in np.linspace(0, 1, 10)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=0.025, k_junta=0.008)
    m = b.em("cabeca")
    m.elipsoide(P, (0, 0.14, -0.65), (0.05, 0.045, 0.065), k=0.02)
    m.elipsoide(P, (0, 0.12, -0.73), (0.03, 0.025, 0.06), k=0.015)
    m.cone(CR, (0, 0.115, -0.77), (0, 0.1, -0.9), 0.022, 0.003, k=0.006)           # bico de cristal
    for i in range(5):     # crista de agulhas de gelo
        a = i / 4
        espinho_cristal(b.em("cabeca"), CR, V(0, 0.18 - a * 0.02, -0.66 + a * 0.06), nz(V(0, 0.6 - a * 0.3, 1.0)),
                        0.07 + 0.05 * math.sin(math.pi * a), 0.01, k=0.002)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 0.1, -0.72), (0.022, 0.012, 0.05), k=0.01)
    m.cone(CR, (0, 0.1, -0.76), (0, 0.095, -0.86), 0.016, 0.002, k=0.004)
    Rb = base_y(V(0, 1, 0.12), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 0.108, -0.74), (0.03, 0.003, 0.06), rot=Rb, op=SUBTRAIR, k=0.002)
    b.boca.append((V(0, 0.108, -0.74), (0.035, 0.01, 0.07), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.038, 0.15, -0.69), 0.02, V(s * 0.7, 0.1, -0.7), abertura=58, recuo=20, esp_palp=0.22)
    # plumagem curta no peito e na nuca
    pelagem(b, P, PE, [V(0, 0.02, -0.3), V(0, 0.0, -0.12), V(0, 0.0, 0.1)], ["ombro", "tronco", "tronco"],
            [120, 150, 180], 5, lambda t: 0.06, lambda t: 0.012, rng, raio_busca=0.2, desce=0.3, para_tras=0.9, k=0.004)
    # ---- asas: longarina + palhetas de cristal + membrana iridescente
    for s, ln in ((1, "d"), (-1, "e")):
        S = np.diag([s, 1.0, 1.0])
        pts = [S @ V(0.09, 0.03, -0.18), S @ V(0.45, 0.08, -0.22), S @ V(0.85, 0.1, -0.16), S @ V(1.25, 0.06, -0.02)]
        nomes = []
        for i in range(3):
            nm = "asa_%s%d" % (ln, i)
            b.osso(nm, "ombro" if i == 0 else nomes[-1], pts[i])
            nomes.append(nm)
        cv = catmull(pts, 16)
        rv = [interp(t, [0, 0.4, 1.0], [0.035, 0.022, 0.006]) for t in np.linspace(0, 1, 16)]
        tubo_cadeia(b, P, cv, rv, nomes, k=0.02, k_junta=0.005)
        cab = [b.p(x) for x in nomes]
        borda = []
        for j in range(9):
            t = j / 8
            a = cv[min(15, int(t * 15))]
            comp = interp(t, [0, 0.3, 0.7, 1.0], [0.3, 0.42, 0.36, 0.16])
            d = nz(S @ V(0.15 + 0.6 * t, -0.02, 1.0))
            fim = a + d * comp
            borda.append(fim)
            o = nomes[osso_na_cadeia(a, cab)]
            lamina(b.em(o), CR, a + d * 0.02, fim, 0.03 * (1 - 0.4 * t) + 0.01, 0.006, S @ V(1, 0, 0), k=0.003)
        bases = [cv[i] + V(0, -0.004, rv[i] * 0.3) for i in range(16)]
        bd = catmull(borda, 16)
        b.direta("membrana", lamina_membrana(bases, bd, n_v=5, raio_uv=9.0, ao_base=0.6), pesos_de=P)
    # ---- pés recolhidos
    for s, ln in ((1, "d"), (-1, "e")):
        b.osso("coxa_" + ln, "quadril", (s * 0.05, -0.05, 0.22))
        b.osso("canela_" + ln, "coxa_" + ln, (s * 0.07, -0.1, 0.3))
        b.osso("pe_" + ln, "canela_" + ln, (s * 0.07, -0.12, 0.4))
        b.em("coxa_" + ln).elipsoide(P, (s * 0.06, -0.07, 0.25), (0.025, 0.035, 0.03), k=0.012)
        b.em("canela_" + ln).cone(P, (s * 0.07, -0.1, 0.3), (s * 0.07, -0.12, 0.4), 0.015, 0.011, k=0.008)
        for i in range(3):
            d = nz(V(s * (-0.3 + 0.3 * i), -0.2, 1))
            p1 = V(s * 0.07, -0.12, 0.4) + d * 0.03
            b.em("pe_" + ln).cone(P, V(s * 0.07, -0.12, 0.4), p1, 0.008, 0.006, k=0.004)
            garra_curva(b.em("pe_" + ln), G, p1, d, V(0, -1, 0), 0.022, 0.005, curva=1.2, n=3)
    # ---- cauda: duas fitas compridas que ondulam
    cc, rc = cauda_padrao(b, P, [V(0, 0, 0.32), V(0, 0, 0.42), V(0, -0.005, 0.62), V(0, -0.01, 0.82), V(0, -0.015, 1.02),
                                 V(0, -0.02, 1.22), V(0, -0.02, 1.32)], ([0, 0.15, 1.0], [0.05, 0.02, 0.006]),
                          ["quadril"] + cad_cauda, k=0.015, kj=0.003, n=16, sulco=(0.0015, 0.08))
    for sx in (-1, 1):
        bt, tt = [], []
        for i in range(2, 16):
            t = (i - 2) / 13
            larg = 0.012 + 0.05 * math.sin(math.pi * min(t * 1.1, 1.0)) + 0.02 * t
            bt.append(cc[i] + V(sx * rc[i] * 0.4, 0, 0))
            tt.append(cc[i] + V(sx * (larg + 0.03 * t), -0.004, 0.02 * t))
        b.direta("membrana", lamina_membrana(bt, tt, n_v=2, raio_uv=12.0), pesos_de=P)
    for o in b.ossos:
        if o["nome"].startswith("asa"):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-1.32, -0.2, -0.95), (1.32, 0.3, 1.4))
    b.passo = 0.007
    b.alvos = {P: 5200, PE: 1600, CR: 2600, G: 200}
    b.duros = {CR: 30, G: 34}
    return b


# =============================================================================
#  GLACIALIS 5. GLACIARO — COLOSSO: titã de ombros altos que carrega uma
#  geleira viva (crista de seracs) e empurra a neve com uma pá de queratina
# =============================================================================
def glaciaro():
    b = Bicho("glaciaro", ["pele", "pelo", "cristal", "garra", "geleira", "neve"], suave=0.7)
    P, PE, CR, G, GL, NV = "pele", "pelo", "cristal", "garra", "geleira", "neve"
    rng = np.random.default_rng(83)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 10.4, 6.8))
    b.osso("tronco", "quadril", (0, 12.6, 0.4))
    b.osso("ombro", "tronco", (0, 14.6, -6.4))
    b.osso("barriga", "tronco", (0, 9.4, 0.0))
    pesc = [V(0, 15.6, -11.2), V(0, 16.2, -13.8), V(0, 16.2, -16.2), V(0, 15.7, -18.3)]
    b.cadeia("pescoco", "ombro", pesc)
    b.osso("cabeca", "pescoco3", (0, 15.1, -20.2))
    b.osso("mandibula", "cabeca", (0, 14.0, -20.9))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 10.2, 10.4), V(0, 9.3, 11.9), V(0, 8.4, 13.1), V(0, 7.5, 14.0)])
    # ---- corpo em cunha: ombros altíssimos e corcova, ancas baixas
    m = b.em("ombro")
    m.elipsoide(P, (0, 15.0, -6.4), (5.9, 5.5, 5.3))
    m.elipsoide(P, (0, 18.2, -5.2), (4.3, 3.2, 4.8), k=2.0)          # corcova
    m.elipsoide(P, (0, 12.0, -9.6), (4.0, 4.3, 3.2), k=1.6)          # peito fundo
    m = b.em("tronco")
    m.elipsoide(P, (0, 12.9, 0.4), (5.1, 4.8, 6.6), k=2.0)
    m = b.em("barriga")
    m.elipsoide(P, (0, 9.8, -0.6), (4.3, 3.0, 6.2), k=1.6)
    m = b.em("quadril")
    m.elipsoide(P, (0, 10.5, 6.8), (4.1, 3.8, 4.2), k=1.6)
    for s in (-1, 1):
        m.elipsoide(P, (s * 2.9, 10.4, 7.4), (1.6, 2.6, 2.6), k=1.0)       # ancas marcadas
        b.em("ombro").elipsoide(P, (s * 4.3, 14.0, -7.2), (2.0, 3.4, 3.0), k=1.2)   # escápulas
    # dobras de couro na barriga e nas ancas
    for i in range(5):
        z = -4.0 + i * 2.2
        sulco_anel(b.em("barriga"), P, V(0, 9.8, z), (0, 0, 1), 4.6, 0.08)
    # ---- pescoço curto e grosso, para a frente (cabeça baixa, de aríete)
    cad_p = ["ombro", "pescoco0", "pescoco1", "pescoco2", "pescoco3", "cabeca"]
    curva = catmull([V(0, 15.0, -8.6), V(0, 15.6, -11.2), V(0, 16.2, -13.8), V(0, 16.2, -16.2), V(0, 15.7, -18.3),
                     V(0, 15.2, -20.0)], 20)
    raios = [interp(t, [0, 0.35, 1.0], [3.7, 2.7, 2.0]) for t in np.linspace(0, 1, 20)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=1.0, k_junta=0.3)
    sulcos_tubo(b, P, curva, raios, cad_p, passo=2, r_sulco=(0.07, 0.04))
    # ---- cabeça larga e pesada: sobrancelhas de rocha, pá de queratina
    m = b.em("cabeca")
    m.elipsoide(P, (0, 15.6, -20.4), (2.1, 1.9, 2.2), k=0.5)
    m.elipsoide(P, (0, 14.9, -22.6), (1.6, 1.3, 1.9), k=0.6)
    m.elipsoide(P, (0, 14.6, -24.1), (1.25, 1.0, 0.9), k=0.4)
    for s in (-1, 1):
        m.elipsoide(P, (s * 1.35, 16.75, -21.0), (1.0, 0.55, 1.3), rot=base_y(V(0, 1, 0), V(1, 0, 0.25 * s)), k=0.35)   # sobrancelha
        m.elipsoide(P, (s * 1.5, 14.9, -21.2), (0.8, 1.0, 1.2), k=0.4)                                           # bochecha
        m.elipsoide(P, (s * 0.5, 14.7, -24.9), (0.26, 0.2, 0.22), op=SUBTRAIR, k=0.1)                            # narinas
        for i in range(4):
            m.elipsoide(P, (s * 1.25, 15.4 + i * 0.2, -22.4 + i * 0.35), (0.05, 0.45, 0.06), rot=base_y(V(0, 1, 0.6)),
                        op=SUBTRAIR, k=0.04)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 13.75, -22.3), (1.35, 0.7, 2.1), k=0.4)
    # a pá: lâmina larga de queratina azulada que empurra a neve
    lamina(m, G, V(0, 13.5, -23.2), V(0, 12.2, -26.4), 1.55, 0.32, V(1, 0, 0), k=0.25)
    for s in (-1, 1):
        espinho_cristal(m, CR, V(s * 1.2, 13.7, -23.0), nz(V(s * 0.9, 0.45, -0.6)), 2.0, 0.3, k=0.08)    # presas
    Rb = base_y(V(0, 1, 0.08), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 14.3, -22.9), (1.3, 0.06, 1.6), rot=Rb, op=SUBTRAIR, k=0.05)
    b.boca.append((V(0, 14.3, -22.9), (1.35, 0.18, 1.7), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 1.62, 15.95, -21.45), 0.26, V(s * 0.85, 0.0, -0.55), abertura=44, recuo=30, esp_palp=0.22)
    # ---- galhada de cristal: tronco que varre para trás e para fora, com pontas
    for s_ in (-1, 1):
        base = V(s_ * 1.2, 17.0, -19.9)
        d1 = nz(V(s_ * 0.85, 1.0, 0.45))
        espinho_cristal(b.em("cabeca"), CR, base, d1, 7.4, 0.62, k=0.14)
        espinho_cristal(b.em("cabeca"), CR, base + d1 * 1.8, nz(V(s_ * 0.25, 1.0, -0.75)), 3.4, 0.36, k=0.09)
        espinho_cristal(b.em("cabeca"), CR, base + d1 * 3.8, nz(V(s_ * 1.0, 0.55, -0.2)), 3.0, 0.32, k=0.08)
        espinho_cristal(b.em("cabeca"), CR, base + d1 * 5.8, nz(V(s_ * 0.3, 1.0, 0.1)), 2.4, 0.26, k=0.07)
        espinho_cristal(b.em("cabeca"), CR, base + d1 * 5.8, nz(V(s_ * 0.95, 0.25, 0.6)), 2.1, 0.24, k=0.07)
    # ---- o ICEBERG: um bloco de geleira tombado sobre os ombros (paredões
    #      de gelo, topo plano com neve, seracs largos quebrando na frente)
    #      que escorre como rampa até a anca e acaba num paredão sobre o rabo
    m = b.em("ombro")
    Rice = fs.rot_eixo((0, 1, 0), 8) @ fs.rot_eixo((1, 0, 0), -9) @ fs.rot_eixo((0, 0, 1), 4)
    m.caixa(GL, (0.2, 21.5, -5.6), (5.4, 3.6, 4.6), arred=0.9, rot=Rice, k=1.0)            # o bloco principal
    m.caixa(GL, (-2.2, 24.4, -6.4), (2.8, 2.6, 3.0), arred=0.6, rot=fs.rot_eixo((0, 1, 0), -14) @ Rice, k=0.5)   # degrau alto
    m.caixa(GL, (2.6, 23.4, -3.4), (2.4, 2.2, 2.6), arred=0.6, rot=fs.rot_eixo((0, 1, 0), 22) @ Rice, k=0.5)
    m = b.em("tronco")
    m.caixa(GL, (0, 18.6, 1.2), (5.0, 2.2, 5.6), arred=1.0, rot=fs.rot_eixo((1, 0, 0), -14), k=1.2)        # rampa
    mq = b.em("quadril")
    mq.caixa(GL, (0, 14.8, 7.6), (4.0, 1.9, 3.2), arred=0.8, rot=fs.rot_eixo((1, 0, 0), -24), k=1.0)       # paredão da anca
    # seracs largos e quebrados na borda da frente e nos cantos (lâminas grossas)
    for i in range(9):
        a = math.radians(-70 + i * 17.5)
        base = V(math.sin(a) * 4.2, 23.0 + rng.uniform(-0.6, 0.8), -8.6 + (1.0 - math.cos(a)) * 2.6)
        alt = rng.uniform(3.0, 6.5) * (1.25 if abs(i - 4) <= 1 else 1.0)
        ang = rng.uniform(0, math.pi)
        topo = base + nz(V(math.sin(a) * 0.35, 1.0, -0.35)) * alt
        lamina(b.em("ombro"), GL, base, topo, rng.uniform(1.6, 2.4), rng.uniform(1.2, 1.7), V(math.cos(ang), 0, math.sin(ang)), k=0.3)
    for i in range(5):      # alguns seracs no alto do bloco
        base = V(rng.uniform(-3.0, 3.0), 26.0, rng.uniform(-7.0, -3.0))
        ang = rng.uniform(0, math.pi)
        lamina(b.em("ombro"), GL, base, base + nz(V(rng.uniform(-0.3, 0.3), 1.0, rng.uniform(-0.3, 0.2))) * rng.uniform(2.2, 4.0),
               rng.uniform(1.3, 1.9), rng.uniform(1.0, 1.4), V(math.cos(ang), 0, math.sin(ang)), k=0.25)
    for i in range(10):     # blocos partidos rolando pela rampa
        c = V(rng.uniform(-3.6, 3.6), 0.0, rng.uniform(-1.0, 9.0))
        c[1] = interp(c[2], [-1.0, 4.0, 9.0], [21.2, 19.0, 16.2])
        R0 = fs.rot_eixo((0, 1, 0), rng.uniform(0, 180)) @ fs.rot_eixo((1, 0, 0), rng.uniform(-20, 20))
        (mq if c[2] > 5.0 else m).prisma_hex(GL, c, rng.uniform(0.9, 1.6), rng.uniform(0.8, 1.5), rot=R0 @ fs.rot_eixo((1, 0, 0), 90), k=0.2)
    for i in range(7):      # fendas atravessando o gelo
        c = V(rng.uniform(-2.5, 2.5), 20.5, rng.uniform(-9.0, 7.0))
        (b.em("ombro") if c[2] < -2.0 else m).caixa(GL, c, (6.5, 3.4, 0.22), rot=fs.rot_eixo((0, 1, 0), rng.uniform(-20, 20)),
                                                     op=SUBTRAIR, k=0.08)
    for mm_, cc_ in ((b.em("ombro"), (0, 22.0, -5.5)), (m, (0, 18.5, 1.5)), (mq, (0, 14.8, 7.6))):
        mm_.ruido(GL, cc_, 0.3, 0.5, oitavas=3, semente=19, cristas=0.7, raio_bbox=11.0)
    # neve: assentada sobre o gelo (raio de dentro para fora, de baixo para cima)
    for i in range(16):
        c = V(rng.uniform(-3.8, 3.8), 17.0, rng.uniform(-9.0, 8.0))
        r = pele_no_raio(b, GL, c, V(0, 1, 0), 14.0)
        if r is not None and r[1][1] > 0.5:
            o = "ombro" if c[2] < -2.0 else ("quadril" if c[2] > 5.5 else "tronco")
            b.em(o).elipsoide(NV, r[0] + V(0, 0.15, 0), (rng.uniform(1.0, 1.9), 0.5, rng.uniform(1.0, 1.9)), k=0.4)
    # pingentes grossos pendurados na borda do gelo
    for i in range(24):
        a = i * 2 * math.pi / 24 + rng.uniform(-0.08, 0.08)
        z = -1.5 + math.sin(a) * 8.5
        y0 = interp(z, [-10.0, -2.0, 4.0, 10.0], [18.0, 17.2, 15.8, 13.0])
        top = V(math.cos(a) * interp(z, [-10.0, 10.0], [5.6, 4.0]), y0, z)
        L = rng.uniform(1.6, 3.6)
        r = rng.uniform(0.25, 0.42)
        osso = "ombro" if z < -4.0 else ("quadril" if z > 5.0 else "tronco")
        b.em(osso).cone(CR, top + V(0, 0.6, 0), top - V(0, L, 0), r, 0.03, k=0.1)
    # ---- juba castanha desgrenhada nos ombros, no peito e no pescoço
    def fl_juba(t, ag):
        k = min(max((ag - 70.0) / 90.0, 0.0), 1.0)
        return V(0.05 + 0.1 * k, -0.6 - 1.0 * k, 0.9 - 0.5 * k)
    pelagem_mechas(b, P, PE, [V(0, 15.0, -9.4), V(0, 15.0, -6.2), V(0, 13.8, -2.4), V(0, 12.6, 1.6)],
                   ["ombro", "ombro", "tronco", "tronco"], [72, 82, 92, 102, 112, 122, 132, 144, 156, 168], 15,
                   lambda t, ag: interp(ag, [72, 168], [3.0, 4.8]) * interp(t, [0, 0.7, 1.0], [1.0, 0.9, 0.55]),
                   lambda t, ag: 1.3, lambda t, ag: 0.36, fl_juba, rng, raio_busca=9.0, ergue=0.1, cacho=0.12, k=0.12, fios=2)
    pelagem_mechas(b, P, PE, [V(0, 15.0, -9.0), V(0, 16.0, -13.0), V(0, 16.0, -16.6)], ["ombro", "pescoco0", "pescoco2"],
                   [95, 120, 145, 170, 180], 6, lambda t, ag: 3.2, lambda t, ag: 0.95, lambda t, ag: 0.42,
                   lambda t, ag: V(0, -1.0, 0.25), rng, raio_busca=6.0, ergue=0.15, cacho=0.2, k=0.12, fios=2)
    # ---- cauda curta e grossa, coberta pela língua da geleira
    cc, rc = cauda_padrao(b, P, [V(0, 10.6, 9.2), V(0, 10.2, 10.4), V(0, 9.3, 11.9), V(0, 8.4, 13.1), V(0, 7.5, 14.0),
                                 V(0, 7.0, 14.6)], ([0, 1.0], [2.5, 1.0]), ["quadril"] + cad_cauda, k=1.0, kj=0.25, n=10,
                          sulco=(0.05, 0.03))
    # ---- patas: dianteiras longas como pilares (ombro alto), traseiras
    #      curtas e dobradas; pés de três cascos com punho de pelo
    for s, ln in ((1, "d"), (-1, "e")):
        for par, pai, H, K, A, rr in (("f", "ombro", V(s * 4.6, 11.6, -7.0), V(s * 5.0, 6.0, -6.4), V(s * 5.0, 1.8, -7.0), 2.15),
                                       ("t", "quadril", V(s * 4.2, 9.6, 7.0), V(s * 4.6, 5.2, 6.0), V(s * 4.6, 1.6, 7.0), 1.85)):
            z = A[2]
            b.osso("coxa_" + par + ln, pai, H)
            b.osso("canela_" + par + ln, "coxa_" + par + ln, K)
            b.osso("pe_" + par + ln, "canela_" + par + ln, A)
            m = b.em("coxa_" + par + ln)
            m.elipsoide(P, H * 0.55 + K * 0.45 + V(0, 0.4, 0), (rr * 1.05, rr * 1.4, rr * 1.15), rot=base_y(nz(H - K)), k=1.0)
            m.cone(P, H, K, rr, rr * 0.75, k=0.6)
            m = b.em("canela_" + par + ln)
            m.esfera(P, K, rr * 0.8, k=0.4)
            m.cone(P, K, A + V(0, 0.4, 0), rr * 0.74, rr * 0.62, k=0.4)
            for i in range(5):
                t = 0.25 + i * 0.13
                sulco_anel(m, P, K * (1 - t) + A * t, nz(A - K), rr * 0.7 - 0.05 * i, 0.09)
            casco(b, "pe_" + par + ln, V(s * 5.0 if par == "f" else s * 4.6, 0.0, z - 0.2), rr * 0.95, V(0, 0, -1), rng, 0.8,
                  n_dedos=3, P=P, G=G, PE=PE, punho=(2.0, 0.8, 0.34, 12), esporao=False)
            # pelo comprido na coxa (frente mais peluda)
            n_t = 12 if par == "f" else 7
            for i in range(n_t):
                a = math.radians(-85 + i * (170.0 / (n_t - 1)))
                dd = V(s * math.cos(a), 0.05, math.sin(a))
                for hh in ((0.2, 0.55) if par == "f" else (0.3,)):
                    r = pele_no_raio(b, P, H * (1 - hh) + K * hh, dd, 5.0)
                    if r is not None:
                        mecha(b, "coxa_" + par + ln, PE, r[0], r[1], V(0, -1, 0.15), 2.4 if par == "f" else 1.8, 0.85, 0.4, rng,
                              ergue=0.12, cacho=0.2, k=0.1, fios=2)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-10.5, -0.3, -27.8), (10.5, 33.5, 17.0))
    b.passo = 0.16
    b.alvos = {P: 15000, PE: 14000, CR: 4500, G: 1200, GL: 12000, NV: 2200}
    b.duros = {CR: 30, G: 34, GL: 40}
    return b


# =============================================================================
#  Tabela e exportação
# =============================================================================
ESPECIES = {
    "crostudo": crostudo,
    "ticao": ticao,
    "brasinha": brasinha,
    "velabrasa": velabrasa,
    "cratero": cratero,
    "geadeiro": geadeiro,
    "nevasco": nevasco,
    "floco": floco,
    "asavidro": asavidro,
    "glaciaro": glaciaro,
}


def main():
    so = None
    saida = SAIDA
    for a in sys.argv[1:]:
        if a.startswith("--so="):
            so = a[5:].split(",")
        elif a.startswith("--saida="):
            saida = a[8:]
    fs.CACHE = CACHE           # o cache do fauna_selva vira o nosso
    todas = {}
    t0 = time.time()
    for nome, fn in ESPECIES.items():
        dado = None
        if so and nome not in so:
            dado = fs._ler_cache(nome)
        if dado is None:
            print("== " + nome)
            fs.FALHAS_PROJ.clear()
            b = fn()
            if fs.FALHAS_PROJ:
                print("  nota: %d projeções não chegaram à pele (linhas %s)" % (
                    sum(f[0] for f in fs.FALHAS_PROJ), sorted({f[1] for f in fs.FALHAS_PROJ})))
            sup = fs.construir(b)
            fs._salvar_cache(nome, b, sup)
            dado = fs._ler_cache(nome)
        todas[nome] = dado
        print("  %-10s %6d tri  %d ossos" % (nome, sum(len(s["f"]) for s in dado[1].values()), len(dado[0])))
    os.makedirs(CACHE, exist_ok=True)
    tmp = os.path.join(CACHE, "_saida_tmp.glb")
    fs.exportar_glb(todas, tmp)
    os.replace(tmp, saida)
    print("TOTAL %d triângulos, %.0fs -> %s" % (sum(sum(len(s["f"]) for s in d[1].values()) for d in todas.values()),
                                                time.time() - t0, saida))


if __name__ == "__main__":
    main()

"""
GALÁXIA X — FAUNA DE ARENÁRIA E DE CRISTALIS: os bichos das fases do deserto
e do cristal, esculpidos em alta resolução e com ESQUELETO de verdade.

Gera res://modelos3d/fauna_areia_cristal.glb, lido por
ModelosFaunaAreiaCristal (scripts/modelos_fauna_areia_cristal.gd). Usa o
mesmo escultor da fauna de Verdânia (fauna_selva.py: Bicho, pesos de osso,
olhos com pálpebra, membranas, exportação com pele) e acrescenta peças
MINERAIS feitas como malhas diretas de facetas planas e arestas vivas:
  - cristais (prisma de lados irregulares + ponta piramidal);
  - escudos de espelho (placas hexagonais biseladas);
  - tubos de órgão (prismas ocos com a boca cortada em bisel);
  - vitrais (asas de lâminas cristalinas) e bolha (sino translúcido).
Nessas malhas COLOR.rgb = coordenada baricêntrica com as arestas internas
desligadas (o shader desenha só as arestas de verdade) e COLOR.a = oclusão.

Espécies (todas originais, frente = -Z, cima = +Y, pés em y = 0, metros):
 ARENÁRIA
  andejo     andarilho de pernas de palafita: corpo pequeno lá no alto, giba
             de gordura, focinho tubular e ORELHAS-VELA enormes (membranas
             com veias que irradiam o calor; o sol atravessa em vermelho)
  broquel    rebanho de casco abobadado coberto de ESCUDOS DE ESPELHO
             hexagonais (refletem o sol em mosaico), cabeça de bico sob um
             escudo frontal e cauda de clava espelhada
  sulcador   predador que NADA NA AREIA: corpo achatado, cabeça em pá com os
             olhos em torres no alto, vela dorsal que corta a duna e quatro
             remos de garras; salta em arco e mergulha de novo
  girandola  planador de TRÊS asas em volta de um bulbo (gira como semente
             de bordo nas térmicas), três olhos e um tentáculo com leque
  duneiro    COLOSSO: um morro que anda, de pernas de coluna bem abertas;
             o lombo é uma duna com rochedos estratificados e agulhas de
             arenito, franjas de couro e a cabeça erguida lá no alto
 CRISTALIS
  drusa      hexápode de manada com GEODOS abertos no lombo (ametistas por
             dentro) e uma COROA DE PRISMAS que espalha arco-íris
  talhador   predador de lâminas de obsidiana nos antebraços, quatro olhos,
             couraça de vidro negro e cauda de leque cristalino
  prismela   mariposa de asas de VITRAL (lâminas cristalinas), antenas de
             pluma e olhos compostos
  opalina    flutuante de SINO TRANSLÚCIDO iridescente com coração de cristal,
             aba ondulante na borda e tentáculos com contas de cristal
  carrilhao  COLOSSO que canta: tubos de órgão de cristal no lombo, pernas de
             coluna, papo luminoso que ressoa

Atributos gravados (lidos pelos shaders de ModelosFaunaAreiaCristal):
  pele/duro/olho/membrana/rocha: como em fauna_selva.py
  rocha    marca 0 rocha, 1 areia (ou crosta de geodo)
  cristal  UV = (x, y) de repouso, UV2 = (z, marca): 0 cor principal,
           1 cor secundária, 2 obsidiana
  espelho  idem (marca 0 escudo, 1 escudo grande/frontal)
  vitral   UV = (u ao longo da asa, v da raiz à borda), UV2 = (células, 0)
  bolha    UV = (ângulo 0..1, altura 0..1), UV2 = (0, 0)

Uso:  python fauna_areia_cristal.py [--so=andejo,broquel] [--saida=arquivo.glb]
Com --so, as outras espécies vêm do cache (_cache_fauna_ac/<espécie>.npz).
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_fauna_ac", "numba"))
os.environ.setdefault("NUMBA_NUM_THREADS", "3")

import numpy as np  # noqa: E402

sys.path.insert(0, AQUI)
import fauna_selva as fs  # noqa: E402
from fauna_selva import (Bicho, V, nz, girar, rot_eixo, catmull, interp, quadro, osso_na_cadeia,  # noqa: E402,F401
                         tubo_cadeia, projetar, na_pele, corte, lamina, garra_curva, sulco_anel, escama_quilha,
                         juntar, grade_direta, esfera_olho, palpebra, lamina_membrana, olho_completo,
                         pe_colunar, perna_digitigrada, braco_curto, dentes, sulcos_tubo, CIMA)
from sdf import base_y, SUBTRAIR, TEMP_INICIO, TEMP_SUBTRAIR, TEMP_INTERSECTAR  # noqa: E402,F401

SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "fauna_areia_cristal.glb")
fs.CACHE = os.path.join(AQUI, "_cache_fauna_ac")
# campos novos do SDF -> (superfície, marca)
fs.SUPERFICIE.update({"areia": ("rocha", 1), "crosta": ("rocha", 1), "bolha": ("bolha", 0)})


# =============================================================================
#  Malhas de facetas planas (cristal, espelho, tubos)
# =============================================================================
def _newell(pts):
    n = np.zeros(3)
    k = len(pts)
    for i in range(k):
        a, b = pts[i], pts[(i + 1) % k]
        n += np.array([(a[1] - b[1]) * (a[2] + b[2]), (a[2] - b[2]) * (a[0] + b[0]), (a[0] - b[0]) * (a[1] + b[1])])
    return nz(n)


class Facetas:
    """Acumula polígonos planos (cada um com a direção para onde a face deve
    olhar) e gera a malha com normais planas e baricêntricas nas cores."""

    def __init__(self):
        self.polis = []     # (pontos, ao por vértice)

    def poli(self, pts, quer, ao=None):
        pts = [np.asarray(p, float) for p in pts]
        if np.dot(_newell(pts), quer) < 0:
            pts = pts[::-1]
            if ao is not None:
                ao = list(ao)[::-1]
        if ao is None:
            ao = [1.0] * len(pts)
        self.polis.append((pts, list(ao)))

    def malha(self, marca=0.0):
        V_, N_, C_, A_ = [], [], [], []
        for pts, ao in self.polis:
            k = len(pts)
            n = _newell(pts)
            for i in range(1, k - 1):
                cols = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
                if i != 1:           # aresta p0-pi é interna (leque)
                    for c in cols:
                        c[2] = 1
                if i + 1 != k - 1:   # aresta pi+1-p0 é interna
                    for c in cols:
                        c[1] = 1
                for j, idx in enumerate((0, i, i + 1)):
                    V_.append(pts[idx])
                    N_.append(n)
                    C_.append(cols[j])
                    A_.append(ao[idx])
        v = np.array(V_, np.float32)
        nv = len(v)
        c = np.zeros((nv, 4), np.uint8)
        c[:, :3] = (np.array(C_) * 255).astype(np.uint8)
        c[:, 3] = (np.clip(np.array(A_), 0, 1) * 255).astype(np.uint8)
        f = np.arange(nv, dtype=np.uint32).reshape(-1, 3)
        uv = v[:, :2].copy()
        uv2 = np.stack([v[:, 2], np.full(nv, float(marca))], 1).astype(np.float32)
        return dict(v=v, n=np.array(N_, np.float32), c=c, f=f, uv=uv, uv2=uv2)


def _base_eixo(eixo, ref=None):
    e = nz(eixo)
    r = np.array([0.0, 0.0, 1.0]) if ref is None else np.asarray(ref, float)
    if abs(np.dot(nz(r), e)) > 0.95:
        r = np.array([1.0, 0.0, 0.0]) if abs(e[0]) < 0.9 else np.array([0.0, 1.0, 0.0])
    u = nz(r - e * np.dot(r, e))
    w = np.cross(e, u)
    return e, u, w


def cristal(fc, base, eixo, comp, raio, rng, lados=6, ponta=1.6, irreg=0.2, enterrar=0.25, achatar=1.0, ref=None,
            ao_base=0.45):
    """Cristal natural: prisma de lados irregulares (um pouco torto) e ponta
    piramidal fora do centro. ponta = altura da pirâmide / raio."""
    e, u, w = _base_eixo(eixo, ref)
    b0 = np.asarray(base, float) - e * comp * enterrar
    ang0 = rng.uniform(0, 2 * math.pi)
    angs = ang0 + 2 * math.pi * np.arange(lados) / lados + rng.uniform(-0.13, 0.13, lados)
    rr = raio * (1.0 + rng.uniform(-irreg, irreg, lados))
    hp = min(raio * ponta * rng.uniform(0.85, 1.15), comp * 0.6)
    hc = comp * (1.0 + enterrar) - hp
    torto = (u * rng.uniform(-0.08, 0.08) + w * rng.uniform(-0.08, 0.08)) * raio
    bot, top = [], []
    for i in range(lados):
        d = u * math.cos(angs[i]) + w * math.sin(angs[i]) * achatar
        bot.append(b0 + d * rr[i] * 0.9)
        top.append(b0 + e * hc + d * rr[i] + torto)
    tip = b0 + e * (hc + hp) + torto + (u * rng.uniform(-0.25, 0.25) + w * rng.uniform(-0.25, 0.25)) * raio
    centro = b0 + e * (hc * 0.5)
    for i in range(lados):
        j = (i + 1) % lados
        dm = nz((bot[i] + bot[j]) * 0.5 - (b0 + e * np.dot(bot[i] - b0, e)))
        fc.poli([bot[i], bot[j], top[j], top[i]], dm, [ao_base, ao_base, 0.95, 0.95])
        fc.poli([top[i], top[j], tip], nz(dm + e * 0.6), [0.95, 0.95, 1.0])
    fc.poli(bot, -e, [ao_base * 0.6] * lados)
    return tip, centro


def placa_hex(fc, c, n, ref, r, esp, bisel=0.3, lados=6, ang0=0.0, ao=(0.55, 1.0)):
    """Escudo hexagonal: face de cima plana, bisel em volta e lados."""
    n = nz(n)
    _, u, w = _base_eixo(n, ref)
    c = np.asarray(c, float)
    ext, intr, fundo = [], [], []
    for i in range(lados):
        a = ang0 + 2 * math.pi * i / lados
        d = u * math.cos(a) + w * math.sin(a)
        ext.append(c + d * r)
        intr.append(c + n * esp * bisel + d * r * (1.0 - bisel * 0.55))
        fundo.append(c - n * esp + d * r * 0.9)
    fc.poli(intr, n, [ao[1]] * lados)
    for i in range(lados):
        j = (i + 1) % lados
        dm = nz((ext[i] + ext[j]) * 0.5 - c)
        fc.poli([ext[i], ext[j], intr[j], intr[i]], nz(dm + n), [ao[1] * 0.9] * 4)
        fc.poli([fundo[i], fundo[j], ext[j], ext[i]], dm, [ao[0], ao[0], ao[1] * 0.8, ao[1] * 0.8])


def tubo_hex(fc, base, eixo, comp, r, parede, rng, bisel=0.5, ref=None, lados=6, enterrar=0.3):
    """Tubo de órgão: prisma oco de lados retos, boca cortada em bisel
    (plano inclinado), borda da boca e parede de dentro."""
    e, u, w = _base_eixo(eixo, ref)
    b0 = np.asarray(base, float) - e * comp * enterrar
    ang0 = rng.uniform(0, 2 * math.pi)
    corte_d = u * math.cos(ang0) + w * math.sin(ang0)       # para onde a boca se inclina
    altura = comp * (1.0 + enterrar)
    ob, ot, it, ib = [], [], [], []
    for i in range(lados):
        a = ang0 + 2 * math.pi * i / lados
        d = u * math.cos(a) + w * math.sin(a)
        h = altura - np.dot(d, corte_d) * r * bisel
        ob.append(b0 + d * r)
        ot.append(b0 + d * r + e * h)
        it.append(b0 + d * (r - parede) + e * (h - parede * 0.3))
        ib.append(b0 + d * (r - parede) + e * (altura * 0.55))
    for i in range(lados):
        j = (i + 1) % lados
        dm = nz((ob[i] + ob[j]) * 0.5 - b0 - e * np.dot(ob[i] - b0, e))
        fc.poli([ob[i], ob[j], ot[j], ot[i]], dm, [0.45, 0.45, 1.0, 1.0])
        fc.poli([ot[i], ot[j], it[j], it[i]], e, [1.0, 1.0, 0.9, 0.9])
        fc.poli([it[i], it[j], ib[j], ib[i]], -dm, [0.75, 0.75, 0.2, 0.2])
    fc.poli(ib, e, [0.12] * lados)
    return b0 + e * altura


def aglomerado(fc, base, normal, rng, n, comp, raio, abre=35.0, lados=6):
    """Cacho de cristais saindo de um ponto (eixo médio = normal)."""
    nn = nz(normal)
    _, u, w = _base_eixo(nn)
    for i in range(n):
        a = rng.uniform(0, 2 * math.pi)
        inc = math.radians(rng.uniform(0, abre)) * (0.3 if i == 0 else 1.0)
        d = nz(nn * math.cos(inc) + (u * math.cos(a) + w * math.sin(a)) * math.sin(inc))
        L = comp * (1.0 if i == 0 else rng.uniform(0.4, 0.85))
        rr = raio * (1.0 if i == 0 else rng.uniform(0.45, 0.8))
        off = (u * math.cos(a) + w * math.sin(a)) * raio * rng.uniform(0.0, 1.2) * (0 if i == 0 else 1)
        cristal(fc, np.asarray(base, float) + off, d, L, rr, rng, lados=lados)


def raio_pele(b, campo, origem, direcao, alcance=8.0, passo=0.02):
    """Primeiro ponto da superfície do campo ao longo de um raio (mais robusto
    que a descida pelo gradiente perto de recortes e uniões suaves).
    Devolve (ponto, normal) ou (None, None)."""
    o = np.asarray(origem, float)
    d = nz(direcao)
    ts = np.arange(0.0, alcance, passo)
    pts = o[None, :] + ts[:, None] * d[None, :]
    fi = b.m.campos.index(campo)
    v = fs.sdf.avaliar_pontos(b.m, pts)[:, fi]
    dentro = np.nonzero(v <= 0.0)[0]
    if len(dentro) == 0:
        return None, None
    i = int(dentro[0])
    if i > 0:       # interpola entre a última amostra fora e a primeira dentro
        t = ts[i - 1] + passo * v[i - 1] / max(v[i - 1] - v[i], 1e-9)
    else:
        t = 0.0
    p = o + d * t
    _, g = fs._dist_grad(b.m, fi, np.atleast_2d(p))
    return p, g[0]


def malha_rigida(b, superficie, fc, osso, marca=0.0):
    if fc.polis:
        b.direta(superficie, fc.malha(marca), osso=osso)


def malha_pele(b, superficie, fc, marca=0.0, campo="pele"):
    """Facetas que acompanham a pele por baixo (pesos pela distância)."""
    if fc.polis:
        b.direta(superficie, fc.malha(marca), pesos_de=campo)


def olho_sem_palpebra(b, lado_nome, pai, c, r, frente, cima=(0, 1, 0), n_lat=16, n_lon=24):
    """Olho composto (mariposa): globo sem pálpebra."""
    R, U, F = quadro(frente, cima)
    base = np.stack([R, U, -F], axis=1)
    b.osso("olho_" + lado_nome, pai, c, base)
    b.direta("olho", esfera_olho(c, r, frente, cima, n_lat=n_lat, n_lon=n_lon), osso="olho_" + lado_nome)


def faixa_hex(b, campo, c0, raios, n_aneis, n_por_anel, y_ini, y_fim, rng, cad, r_placa, esp, superficie="espelho",
              marca=0.0, pular=None):
    """Escudos hexagonais sobre um elipsoide (centro c0, raios): anéis de
    latitude de y_ini a y_fim (frações -1..1 da altura), desencontrados.
    Cada escudo fica rígido no osso da cadeia mais perto."""
    c0 = np.asarray(c0, float)
    rx, ry, rz = raios
    porosso = {}
    cab = [b.p(x) for x in cad]
    for k in range(n_aneis):
        t = k / max(n_aneis - 1, 1)
        yf = y_ini + (y_fim - y_ini) * t
        lat = math.asin(max(-1.0, min(1.0, yf)))
        n_anel = max(3, int(round(n_por_anel * math.cos(lat))))
        for j in range(n_anel):
            ph = 2 * math.pi * (j + 0.5 * (k % 2)) / n_anel
            p = c0 + np.array([rx * math.cos(lat) * math.sin(ph), ry * math.sin(lat), rz * math.cos(lat) * math.cos(ph)])
            if pular is not None and pular(p):
                continue
            g = nz(np.array([(p[0] - c0[0]) / rx ** 2, (p[1] - c0[1]) / ry ** 2, (p[2] - c0[2]) / rz ** 2]))
            esc = r_placa * (0.9 + 0.2 * math.cos(lat)) * rng.uniform(0.94, 1.04)
            o = cad[osso_na_cadeia(p, cab)]
            fc = porosso.setdefault(o, Facetas())
            tang = nz(np.cross(g, CIMA)) if abs(g[1]) < 0.97 else V(1, 0, 0)
            placa_hex(fc, p + g * esp * 0.4, g, tang, esc, esp, ang0=rng.uniform(-0.12, 0.12))
    for o, fc in porosso.items():
        malha_rigida(b, superficie, fc, o, marca)


# =============================================================================
#  1. ANDEJO — andarilho de pernas de palafita e orelhas-vela
# =============================================================================
def orelha_vela(b, s, ln, raiz, eixo, larg, L, W, n=20, cor_veias=5.0):
    """Orelha em leque: membrana em meia-elipse (L ao longo do eixo, W de
    largura), em concha, com aro ósseo e três nervuras."""
    a = nz(eixo)
    w = nz(larg - a * np.dot(larg, a))
    nrm = nz(np.cross(a, w)) * s
    bases, topos, curv = [], [], []
    for i in range(n):
        u = i / (n - 1)
        ph = math.pi * (u - 0.5)
        bases.append(raiz + w * (u - 0.5) * W * 0.28)
        topos.append(raiz + a * L * (0.18 + 0.82 * math.cos(ph)) + w * W * math.sin(ph))
        curv.append(-nrm * 0.12 * L * math.cos(ph))
    b.direta("membrana", lamina_membrana(bases, topos, n_v=7, raio_uv=cor_veias, ao_base=0.5, curvar=curv), osso="orelha_" + ln)
    m = b.em("orelha_" + ln)
    # aro ósseo em volta e nervuras
    for i in range(n - 1):
        r0 = 0.02 * (0.5 + 0.5 * math.cos(math.pi * (i / (n - 1) - 0.5))) + 0.008
        m.cone("pele", topos[i], topos[i + 1], r0, r0, k=0.006)
    for f in (-0.55, 0.0, 0.55):
        ph = f * math.pi * 0.5
        fim = raiz + a * L * (0.18 + 0.82 * math.cos(ph)) * 0.96 + w * W * math.sin(ph) * 0.96
        meio = (raiz + fim) * 0.5 - nrm * 0.1 * L
        m.cone("pele", raiz, meio, 0.045, 0.024, k=0.03)
        m.cone("pele", meio, fim, 0.024, 0.01, k=0.01)
    m.esfera("pele", raiz, 0.13, k=0.06)


def andejo():
    b = Bicho("andejo", ["pele", "placa", "garra", "luz"], suave=0.1)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 6.55, 0.85))
    b.osso("tronco", "quadril", (0, 6.75, 0.0))
    b.osso("ombro", "tronco", (0, 6.9, -0.95))
    b.osso("barriga", "tronco", (0, 6.3, -0.05))
    b.cadeia("pescoco", "ombro", [V(0, 7.45, -1.45), V(0, 8.1, -1.85)])
    b.osso("cabeca", "pescoco1", (0, 8.62, -2.2))
    b.osso("mandibula", "cabeca", (0, 8.48, -2.42))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 6.55, 1.55), V(0, 6.0, 2.2), V(0, 5.2, 2.65), V(0, 4.35, 2.85), V(0, 3.5, 2.9)])
    # ---- corpo compacto lá no alto, com giba de gordura
    m = b.em("quadril")
    m.elipsoide(P, (0, 6.6, 0.85), (0.66, 0.66, 0.82))
    m = b.em("tronco")
    m.elipsoide(P, (0, 6.75, 0.0), (0.74, 0.76, 1.2), k=0.35)
    m.elipsoide(P, (0, 7.5, 0.1), (0.48, 0.55, 0.85), k=0.4)            # giba
    m = b.em("barriga")
    m.elipsoide(P, (0, 6.42, -0.05), (0.62, 0.5, 0.95), k=0.3)
    m = b.em("ombro")
    m.elipsoide(P, (0, 6.95, -0.92), (0.68, 0.74, 0.7), k=0.3)
    m.elipsoide(P, (0, 6.62, -1.25), (0.46, 0.55, 0.42), k=0.25)        # peito
    for i in range(5):
        z = -0.75 + i * 0.36
        for s in (-1, 1):
            q, nn = projetar(b.m, P, [V(s * 1.0, 6.6, z)])
            b.em("tronco").elipsoide(P, q[0] - nn[0] * 0.03, (0.05, 0.42, 0.09), rot=base_y(V(0, 1, 0.25), V(1, 0, 0)), k=0.07)
    for i in range(4):         # dobras da giba
        z = -0.4 + i * 0.3
        q, nn = projetar(b.m, P, [V(0.2, 8.3, z)])
        b.em("tronco").elipsoide(P, q[0], (0.32, 0.03, 0.04), rot=base_y(V(0, 0, 1), V(1, 0, 0)), k=0.04, op=SUBTRAIR)
    # ---- pescoço arqueado: crina de lâminas córneas e pregas na garganta
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 7.0, -1.05), V(0, 7.45, -1.45), V(0, 8.1, -1.85), V(0, 8.62, -2.2)], 12)
    raios = [interp(t, [0, 0.35, 1.0], [0.48, 0.3, 0.24]) for t in np.linspace(0, 1, 12)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=0.25, k_junta=0.06)
    cab_p = [b.p(x) for x in cad_p]
    for i in range(1, 11):
        d = nz(curva[i + 1] - curva[i - 1])
        lado = V(1, 0, 0)
        cima_p = nz(np.cross(d, lado)) * -1.0
        if cima_p[1] < 0:
            cima_p = -cima_p
        o = cad_p[osso_na_cadeia(curva[i], cab_p)]
        topo = curva[i] + cima_p * raios[i] * 0.9
        lamina(b.em(o), PL, topo - d * 0.04, topo + cima_p * (0.1 + 0.06 * math.sin(i * 0.9)) + d * 0.1, 0.05, 0.02, d)
        # pregas da garganta (só na frente/baixo)
        garg = curva[i] - cima_p * raios[i] * 0.95
        b.em(o).elipsoide(P, garg, (raios[i] * 0.7, 0.018, 0.022), rot=base_y(d, lado), k=0.012, op=SUBTRAIR)
        for s in (-1, 1):       # músculo lateral alongado
            b.em(o).elipsoide(P, curva[i] + lado * s * raios[i] * 0.55 - cima_p * raios[i] * 0.1,
                              (0.05, 0.09, raios[i] * 0.42), rot=base_y(cima_p, lado), k=0.05)
    # ---- cabeça comprida: crânio estreito, focinho fino curvo para baixo
    m = b.em("cabeca")
    m.elipsoide(P, (0, 8.82, -2.3), (0.23, 0.24, 0.34), k=0.1)
    curva_f = catmull([V(0, 8.78, -2.45), V(0, 8.74, -2.75), V(0, 8.62, -3.05), V(0, 8.44, -3.28)], 9)
    raios_f = [interp(t, [0, 0.5, 1.0], [0.18, 0.115, 0.08]) for t in np.linspace(0, 1, 9)]
    for i in range(8):
        d = nz(curva_f[i + 1] - curva_f[i])
        meio = (curva_f[i] + curva_f[i + 1]) * 0.5
        m.elipsoide(P, meio, (raios_f[i] * 0.78, raios_f[i], np.linalg.norm(curva_f[i + 1] - curva_f[i]) * 0.75),
                    rot=base_y(nz(np.cross(d, V(1, 0, 0))) * -1.0, V(1, 0, 0)), k=0.07)
    for i in range(3):          # anéis rasos de cartilagem perto da ponta
        q = curva_f[5 + i]
        sulco_anel(m, P, q, nz(curva_f[6 + i] - curva_f[4 + i]), raios_f[5 + i] * 0.92, 0.008)
    m.elipsoide(P, (0, 8.4, -3.32), (0.07, 0.05, 0.05), k=0.03)                                   # lábio preênsil
    m.elipsoide(P, (0, 8.38, -3.36), (0.012, 0.05, 0.04), op=SUBTRAIR, k=0.01)                    # fenda
    lamina(m, PL, V(0, 8.98, -2.4), V(0, 8.66, -3.12), 0.035, 0.03, V(1, 0, 0))                    # quilha nasal córnea
    for s in (-1, 1):
        # arco da sobrancelha (córneo) indo para a base da orelha
        lamina(m, PL, V(s * 0.12, 9.0, -2.62), V(s * 0.26, 9.05, -2.2), 0.05, 0.03, V(0, 1, 0.2))
        m.elipsoide(P, (s * 0.17, 8.97, -2.42), (0.1, 0.06, 0.17), rot=base_y(V(0, 1, 0), V(1, 0, 0.25 * s)), k=0.05)
        m.elipsoide(P, (s * 0.06, 8.75, -2.85), (0.025, 0.01, 0.05), op=SUBTRAIR, k=0.008)       # narina em fenda
        m.elipsoide(P, (s * 0.2, 8.64, -2.42), (0.1, 0.11, 0.15), k=0.05)                         # bochecha
    m = b.em("mandibula")
    m.elipsoide(P, (0, 8.5, -2.62), (0.13, 0.07, 0.3), k=0.05)
    m.elipsoide(P, (0, 8.44, -2.95), (0.075, 0.045, 0.25), k=0.05)
    Rb = base_y(V(0, 1, 0.25), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 8.55, -2.75), (0.11, 0.01, 0.34), rot=Rb, op=SUBTRAIR, k=0.01)
    b.boca.append((V(0, 8.55, -2.75), (0.13, 0.035, 0.36), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.215, 8.87, -2.46), 0.092, V(s * 0.86, 0.06, -0.5), abertura=56, recuo=24, esp_palp=0.22)
        # faixa luminosa turquesa sob o olho (sinal da manada)
        for i in range(5):
            b.em("cabeca").esfera(L, V(s * (0.235 - i * 0.012), 8.76 - i * 0.03, -2.4 - i * 0.07), 0.022 - 0.002 * i)
    # ---- orelhas-vela
    for s, ln in ((1, "d"), (-1, "e")):
        raiz_o = V(s * 0.24, 9.0, -2.12)
        b.osso("orelha_" + ln, "cabeca", raiz_o)
        orelha_vela(b, s, ln, raiz_o, V(s * 0.75, 0.62, 0.22), V(0, 0.15, -1), 1.55, 0.78)
    # ---- cauda-chicote com leque de espinhos na ponta
    cc = catmull([V(0, 6.6, 1.3), V(0, 6.55, 1.55), V(0, 6.0, 2.2), V(0, 5.2, 2.65), V(0, 4.35, 2.85), V(0, 3.5, 2.9), V(0, 3.05, 2.88)], 18)
    rc = [interp(t, [0, 0.2, 1.0], [0.34, 0.16, 0.05]) for t in np.linspace(0, 1, 18)]
    cad_c = ["quadril"] + cad_cauda
    tubo_cadeia(b, P, cc, rc, cad_c, k=0.12, k_junta=0.02)
    sulcos_tubo(b, P, cc, rc, cad_c, passo=2, frac=0.99, r_sulco=(0.004, 0.03))
    bases, topos = [], []
    for i in range(7):
        a = math.radians(-50 + i * 100 / 6)
        bq = V(0, 3.15, 2.9) + V(0, 0, 0)
        tip = bq + V(math.sin(a) * 0.55, -0.15 - math.cos(a) * 0.55, 0.12)
        lamina(b.em("cauda4"), PL, bq + (tip - bq) * 0.1, tip, 0.03, 0.015, V(0, 0, 1))
        bases.append(bq + (tip - bq) * 0.12)
        topos.append(bq + (tip - bq) * 0.92)
    b.direta("membrana", lamina_membrana(bases, topos, n_v=4, raio_uv=6.0, ao_base=0.6), osso="cauda4")
    # ---- pernas de palafita: dianteiras retas, traseiras digitígradas de jarrete alto
    for s, ln in ((1, "d"), (-1, "e")):
        H, K, A = V(s * 0.5, 6.5, -1.0), V(s * 0.6, 3.6, -0.78), V(s * 0.58, 0.42, -1.02)
        b.osso("coxa_f" + ln, "ombro", H)
        b.osso("canela_f" + ln, "coxa_f" + ln, K)
        b.osso("pe_f" + ln, "canela_f" + ln, A)
        m = b.em("coxa_f" + ln)
        m.elipsoide(P, H * 0.6 + K * 0.4 + V(0, 0, 0.05), (0.22, 0.95, 0.27), rot=base_y(nz(K - H)), k=0.18)
        m.elipsoide(P, H * 0.75 + K * 0.25 + V(s * 0.06, 0, -0.08), (0.1, 0.6, 0.12), rot=base_y(nz(K - H)), k=0.08)
        m.cone(P, H, K, 0.24, 0.14, k=0.1)
        m = b.em("canela_f" + ln)
        m.esfera(P, K, 0.17, k=0.05)
        m.cone(P, K, A, 0.13, 0.1, k=0.04)
        m.cone(P, K + V(0, -0.2, 0.08), A + V(0, 0.6, 0.06), 0.05, 0.035, k=0.05)      # tendão
        for i in range(5):
            t = 0.15 + i * 0.16
            sulco_anel(m, P, K * (1 - t) + A * t, nz(A - K), 0.115 - 0.01 * t, 0.008)
        pe_colunar(b, "pe_f" + ln, V(s * 0.58, 0.0, -1.06), 0.2, V(0, 0, -1), n_dedos=2, abre=40, alt=0.34, unha=0.32)
        perna_digitigrada(b, "t" + ln, "quadril", V(s * 0.48, 6.35, 0.95), V(s * 0.6, 4.25, 0.5), V(s * 0.58, 1.55, 1.38),
                          V(s * 0.58, 0.06, 1.12), 0.33, 0.16, 0.105, n_dedos=2, comp_dedo=0.3, unha=0.42, esporao=False)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_", "dedos")):
            b.rigidez[o["nome"]] = 0.45
    b.caixa = ((-2.1, -0.06, -3.6), (2.1, 10.9, 3.4))
    b.passo = 0.024
    b.alvos = {P: 13000, PL: 600, G: 700, L: 200}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  2. BROQUEL — rebanho de casco de espelhos
# =============================================================================
def broquel():
    b = Bicho("broquel", ["pele", "placa", "garra"], suave=0.06)
    P, PL, G = "pele", "placa", "garra"
    rng = np.random.default_rng(21)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 0.98, 0.72))
    b.osso("tronco", "quadril", (0, 1.08, 0.0))
    b.osso("ombro", "tronco", (0, 1.0, -0.72))
    b.osso("barriga", "tronco", (0, 0.72, 0.0))
    b.osso("pescoco0", "ombro", (0, 0.86, -1.22))
    b.osso("cabeca", "pescoco0", (0, 0.84, -1.55))
    b.osso("mandibula", "cabeca", (0, 0.72, -1.68))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 0.85, 1.5), V(0, 0.72, 1.9), V(0, 0.6, 2.25)])
    # ---- corpo por baixo do casco
    m = b.em("tronco")
    m.elipsoide(P, (0, 0.9, 0.0), (0.92, 0.55, 1.3))
    m = b.em("barriga")
    m.elipsoide(P, (0, 0.7, 0.0), (0.78, 0.38, 1.12), k=0.2)
    m = b.em("ombro")
    m.elipsoide(P, (0, 0.86, -0.8), (0.72, 0.5, 0.6), k=0.2)
    m = b.em("quadril")
    m.elipsoide(P, (0, 0.86, 0.8), (0.74, 0.5, 0.62), k=0.2)
    # ---- casco: cúpula cortada embaixo, borda dobrada serrilhada
    C0 = V(0, 0.74, 0.02)
    RX, RY, RZ = 1.12, 0.96, 1.62
    for o, z0, z1 in (("ombro", -2.0, -0.55), ("tronco", -0.55, 0.55), ("quadril", 0.55, 2.0)):
        mm = b.em(o)
        mm.elipsoide(PL, C0, (RX, RY, RZ), op=TEMP_INICIO)
        mm.plano(PL, V(0, -1, 0), V(0, 0.76, 0), op=TEMP_INTERSECTAR)
        mm.plano(PL, V(0, 0, -1), V(0, 0, z0), op=TEMP_INTERSECTAR)
        mm.plano(PL, V(0, 0, 1), V(0, 0, z1), op=TEMP_INTERSECTAR)
        mm.gravar(PL, 0.0)
    for i in range(28):
        a = 2 * math.pi * i / 28
        p = V(RX * 1.0 * math.sin(a), 0.78, RZ * 1.0 * math.cos(a)) + V(0, 0, 0.02)
        o = "ombro" if p[2] < -0.55 else ("quadril" if p[2] > 0.55 else "tronco")
        d = nz(V(math.sin(a) / RX, 0, math.cos(a) / RZ))
        lamina(b.em(o), PL, p - d * 0.06 + V(0, 0.02, 0), p + d * 0.16 + V(0, -0.05, 0), 0.09, 0.03, V(0, 1, 0))
    # escudos de espelho em fileiras sobre a cúpula
    faixa_hex(b, PL, C0, (RX, RY, RZ), 7, 26, 0.12, 0.93, rng, ["ombro", "tronco", "quadril"], 0.155, 0.05)
    tampa = Facetas()
    placa_hex(tampa, C0 + V(0, RY + 0.03, 0), V(0, 1, 0), V(0, 0, 1), 0.2, 0.06)
    malha_rigida(b, "espelho", tampa, "tronco", 1.0)
    # ---- cabeça de bico sob um escudo frontal
    m = b.em("pescoco0")
    m.cone(P, (0, 0.88, -0.95), (0, 0.85, -1.4), 0.32, 0.24, k=0.1)
    sulco_anel(m, P, V(0, 0.87, -1.15), V(0, 0, -1), 0.3, 0.02)
    sulco_anel(m, P, V(0, 0.86, -1.3), V(0, 0, -1), 0.27, 0.018)
    m = b.em("cabeca")
    m.elipsoide(P, (0, 0.86, -1.6), (0.26, 0.22, 0.26), k=0.06)
    m.elipsoide(P, (0, 0.8, -1.82), (0.17, 0.14, 0.18), k=0.06)
    m.cone(G, (0, 0.82, -1.86), (0, 0.66, -2.05), 0.1, 0.012, k=0.03)                       # bico de cima
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.09, 0.86, -1.98), (0.02, 0.012, 0.03), op=SUBTRAIR, k=0.008)
        for i in range(3):      # barbilhões
            p0 = V(s * 0.1, 0.72, -1.82 - i * 0.04)
            b.em("mandibula").cone(P, p0, p0 + V(s * (0.08 + 0.03 * i), -0.18 - 0.05 * i, -0.05), 0.022, 0.008, k=0.01)
    frontal = Facetas()
    placa_hex(frontal, V(0, 1.06, -1.55), nz(V(0, 1, -0.55)), V(1, 0, 0), 0.24, 0.06, lados=6, ang0=math.pi / 6)
    for s in (-1, 1):
        placa_hex(frontal, V(s * 0.21, 0.98, -1.42), nz(V(s * 0.8, 1, -0.2)), V(0, 0, -1), 0.13, 0.04)
    malha_rigida(b, "espelho", frontal, "cabeca", 1.0)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 0.71, -1.78), (0.13, 0.07, 0.17), k=0.04)
    m.cone(G, (0, 0.7, -1.88), (0, 0.66, -2.0), 0.07, 0.01, k=0.02)
    Rb = base_y(V(0, 1, 0.1), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 0.745, -1.84), (0.12, 0.01, 0.15), rot=Rb, op=SUBTRAIR, k=0.01)
    b.boca.append((V(0, 0.745, -1.84), (0.14, 0.03, 0.17), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.185, 0.91, -1.74), 0.058, V(s * 0.75, 0.1, -0.65), abertura=46, recuo=24, esp_palp=0.24)
    # ---- cauda com clava espelhada
    cc = catmull([V(0, 0.85, 1.2), V(0, 0.85, 1.5), V(0, 0.72, 1.9), V(0, 0.6, 2.25), V(0, 0.56, 2.45)], 10)
    rc = [interp(t, [0, 1.0], [0.26, 0.11]) for t in np.linspace(0, 1, 10)]
    cad_c = ["quadril"] + cad_cauda
    tubo_cadeia(b, P, cc, rc, cad_c, k=0.08, k_junta=0.02)
    sulcos_tubo(b, P, cc, rc, cad_c, passo=2, frac=0.99, r_sulco=(0.006, 0.03))
    b.em("cauda2").elipsoide(PL, (0, 0.58, 2.38), (0.22, 0.17, 0.24), k=0.05)
    clava = Facetas()
    for i in range(7):
        a = 2 * math.pi * i / 7
        d = nz(V(math.sin(a), math.cos(a) * 0.8, 0.15))
        placa_hex(clava, V(0, 0.58, 2.38) + d * 0.2, d, V(0, 0, 1), 0.08, 0.035)
        cristal(clava, V(0, 0.58, 2.38) + d * 0.16, d + V(0, 0, 0.4), 0.22, 0.035, rng, lados=4, ponta=3.0)
    malha_rigida(b, "espelho", clava, "cauda2", 1.0)
    # ---- patas curtas de coluna, garras de cavar
    for s, ln in ((1, "d"), (-1, "e")):
        for par, pai, z in (("f", "ombro", -0.78), ("t", "quadril", 0.8)):
            H, K, A = V(s * 0.6, 0.82, z), V(s * 0.72, 0.5, z + (-0.06 if par == "f" else 0.06)), V(s * 0.72, 0.2, z)
            b.osso("coxa_" + par + ln, pai, H)
            b.osso("canela_" + par + ln, "coxa_" + par + ln, K)
            b.osso("pe_" + par + ln, "canela_" + par + ln, A)
            m = b.em("coxa_" + par + ln)
            m.elipsoide(P, H * 0.5 + K * 0.5, (0.22, 0.24, 0.24), k=0.08)
            m = b.em("canela_" + par + ln)
            m.cone(P, K, A, 0.19, 0.16, k=0.05)
            for i in range(3):
                sulco_anel(m, P, K * (1 - 0.25 * (i + 1)) + A * 0.25 * (i + 1), nz(A - K), 0.17, 0.012)
            escama_quilha(b.em("canela_" + par + ln), PL, K + V(s * 0.16, -0.05, 0), V(s, 0.2, 0), V(0, 1, 0), 0.12, 0.1, 0.06)
            pe_colunar(b, "pe_" + par + ln, V(s * 0.72, 0.0, z), 0.2, V(0, 0, -1), n_dedos=3, abre=70, alt=0.22, unha=0.32)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-1.35, -0.04, -2.2), (1.35, 1.85, 2.7))
    b.passo = 0.013
    b.alvos = {P: 9000, PL: 4500, G: 800}
    b.duros = {PL: 30, G: 34}
    return b


# =============================================================================
#  3. SULCADOR — predador que nada na areia
# =============================================================================
def remo(b, ln, pai, S, E, W, rs, rw, nomes, P="pele", G="garra"):
    """Remo de cavar: braço curto, antebraço e mão em pá com três unhas chatas."""
    S, E, W = (np.asarray(x, float) for x in (S, E, W))
    b.osso(nomes[0] + ln, pai, S)
    b.osso(nomes[1] + ln, nomes[0] + ln, E)
    b.osso(nomes[2] + ln, nomes[1] + ln, W)
    m = b.em(nomes[0] + ln)
    m.elipsoide(P, (S + E) * 0.5, (rs * 1.1, np.linalg.norm(E - S) * 0.6, rs * 0.8), rot=base_y(nz(E - S)), k=rs * 0.5)
    m = b.em(nomes[1] + ln)
    m.esfera(P, E, rs * 0.85, k=rs * 0.3)
    m.cone(P, E, W, rs * 0.75, rw, k=rs * 0.2)
    m = b.em(nomes[2] + ln)
    d0 = nz(W - E)
    lado = nz(np.cross(CIMA, d0))
    m.elipsoide(P, W + d0 * rw * 1.4, (rw * 2.4, rw * 0.45, rw * 1.6), rot=base_y(CIMA, d0), k=rw * 0.4)
    for i in range(3):
        a = -0.5 + 0.5 * i
        d = nz(d0 + lado * a * 0.7 + V(0, -0.08, 0))
        p1 = W + d * rw * 2.6
        lamina(m, G, p1 - d * rw * 0.4, p1 + d * rw * 1.4 + V(0, -rw * 0.2, 0), rw * 0.5, rw * 0.16, lado)


def sulcador():
    b = Bicho("sulcador", ["pele", "placa", "garra", "luz"], suave=0.07)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 0.45, 0.95))
    b.osso("tronco", "quadril", (0, 0.5, 0.0))
    b.osso("ombro", "tronco", (0, 0.5, -0.9))
    b.osso("barriga", "tronco", (0, 0.34, 0.0))
    b.osso("pescoco0", "ombro", (0, 0.48, -1.45))
    b.osso("cabeca", "pescoco0", (0, 0.47, -1.95))
    b.osso("mandibula", "cabeca", (0, 0.36, -2.0))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 0.44, 1.6), V(0, 0.42, 2.2), V(0, 0.4, 2.8), V(0, 0.38, 3.35), V(0, 0.36, 3.85)])
    cad_corpo = ["cabeca", "pescoco0", "ombro", "tronco", "quadril"] + cad_cauda
    cab_corpo = [b.p(x) for x in cad_corpo]
    # ---- corpo fusiforme achatado: perfil por seções elípticas ao longo do eixo
    eixo = catmull([V(0, 0.5, -2.35), V(0, 0.5, -1.9), V(0, 0.52, -1.2), V(0, 0.52, -0.2), V(0, 0.48, 0.9), V(0, 0.44, 1.8),
                    V(0, 0.4, 2.7), V(0, 0.37, 3.5), V(0, 0.35, 4.2), V(0, 0.34, 4.55)], 40)
    zs = np.array([p[2] for p in eixo])
    larg = np.interp(zs, [-2.35, -2.0, -1.5, -0.6, 0.4, 1.4, 2.4, 3.4, 4.55], [0.12, 0.5, 0.6, 0.74, 0.7, 0.5, 0.3, 0.17, 0.04])
    alt = np.interp(zs, [-2.35, -2.0, -1.5, -0.6, 0.4, 1.4, 2.4, 3.4, 4.55], [0.05, 0.17, 0.27, 0.36, 0.34, 0.27, 0.19, 0.12, 0.03])
    for i in range(len(eixo) - 1):
        c = (eixo[i] + eixo[i + 1]) * 0.5
        if c[2] < -1.75:
            continue            # a cabeça é feita à parte
        o = cad_corpo[osso_na_cadeia(c, cab_corpo)]
        if i % 2:
            continue
        b.em(o).elipsoide(P, c, (larg[i], alt[i], 0.36), k=0.22)
        b.em(o).elipsoide(P, c + V(0, -alt[i] * 0.25, 0), (larg[i] * 1.08, alt[i] * 0.42, 0.34), k=0.16)     # saia lateral
    # bandas de armadura transversais sobrepostas (tipo telhas) do pescoço à cauda
    for i in range(3, 35):
        c = eixo[i]
        if c[2] < -1.55:
            continue
        fr = nz(eixo[i + 1] - eixo[i - 1])
        q, nn = projetar(b.m, P, [c + V(0, 1.0, 0)])
        if not na_pele(b.m, P, q[0]):
            continue
        o = cad_corpo[osso_na_cadeia(q[0], cab_corpo)]
        lb = larg[i] * 0.82
        b.em(o).elipsoide(PL, q[0] + V(0, -0.025, 0) + fr * 0.04, (lb, 0.035, 0.125), rot=base_y(nn[0], V(1, 0, 0)), k=0.02)
        b.em(o).caixa(PL, q[0] + fr * 0.15 + V(0, 0.01, 0), (lb * 1.1, 0.03, 0.03), rot=base_y(nn[0], V(1, 0, 0)), op=SUBTRAIR, k=0.01)
    # ---- cabeça em pá: escudo córneo de fio vivo que avança sobre a boca
    # (corta a areia), olhos pequenos recolhidos sob a borda do escudo e uma
    # fileira de fossetas que sentem o tremor da duna; boca fechada por baixo
    m = b.em("cabeca")
    m.elipsoide(P, (0, 0.47, -1.95), (0.52, 0.2, 0.55), op=TEMP_INICIO)
    m.plano(P, nz(V(0, 1, -0.5)), V(0, 0.56, -2.05), op=TEMP_INTERSECTAR)
    m.plano(P, nz(V(0, -1, -0.3)), V(0, 0.34, -2.1), op=TEMP_INTERSECTAR)
    for s in (-1, 1):
        m.plano(P, nz(V(s * 0.85, 0, -0.55)), V(0, 0, -2.78), op=TEMP_INTERSECTAR)
    m.gravar(P, 0.08)
    m.elipsoide(PL, (0, 0.53, -2.0), (0.58, 0.11, 0.6), op=TEMP_INICIO)                # escudo da pá
    m.plano(PL, nz(V(0, 1, -0.5)), V(0, 0.585, -2.05), op=TEMP_INTERSECTAR)
    m.plano(PL, nz(V(0, -1, 0.25)), V(0, 0.47, -2.0), op=TEMP_INTERSECTAR)
    for s in (-1, 1):
        m.plano(PL, nz(V(s * 0.85, 0, -0.55)), V(0, 0, -2.85), op=TEMP_INTERSECTAR)
    m.gravar(PL, 0.02)
    for k in range(4):     # sulcos do escudo (linhas de crescimento)
        m.elipsoide(PL, (0, 0.6, -1.9 - k * 0.1), (0.4 - k * 0.07, 0.012, 0.012), op=SUBTRAIR, k=0.006)
    for i in range(9):     # fossetas sensoriais rente ao fio do escudo
        a = (i - 4) / 4.0
        q, nn = projetar(b.m, PL, [V(a * 0.42, 0.62, -2.6 + abs(a) * 0.55)])
        if na_pele(b.m, PL, q[0], tol=0.02):
            m.esfera(PL, q[0], 0.022, op=SUBTRAIR, k=0.006)
    for s in (-1, 1):
        m.elipsoide(PL, (s * 0.28, 0.58, -1.7), (0.18, 0.06, 0.2), rot=base_y(V(s * 0.3, 1, 0), V(0, 0, 1)), k=0.03)
        m.elipsoide(P, (s * 0.09, 0.6, -2.08), (0.025, 0.012, 0.045), op=SUBTRAIR, k=0.006)     # narina no alto
    m = b.em("mandibula")
    m.elipsoide(P, (0, 0.36, -2.0), (0.46, 0.1, 0.5), op=TEMP_INICIO)
    m.plano(P, nz(V(0, -1, -0.5)), V(0, 0.29, -2.1), op=TEMP_INTERSECTAR)
    for s in (-1, 1):
        m.plano(P, nz(V(s * 0.85, 0, -0.55)), V(0, 0, -2.74), op=TEMP_INTERSECTAR)
    m.gravar(P, 0.05)
    for s in (-1, 1):      # pregas da garganta
        for k in range(3):
            m.elipsoide(P, (s * 0.15, 0.3, -1.75 + k * 0.08), (0.12, 0.01, 0.012), rot=base_y(V(0, 1, 0), V(1, 0, 0)), op=SUBTRAIR, k=0.008)
    # a boca é só uma costura fechada sob o fio do escudo (abre no bote)
    Rb = base_y(V(0, 1, 0.12), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 0.395, -2.1), (0.4, 0.004, 0.3), rot=Rb, op=SUBTRAIR, k=0.004)
    b.boca.append((V(0, 0.395, -2.06), (0.42, 0.03, 0.34), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        c_o = V(s * 0.465, 0.44, -1.76)
        f_o = V(s * 0.85, 0.2, -0.48)
        b.em("cabeca").esfera(P, c_o + nz(f_o) * 0.02, 0.07, k=0.015, op=SUBTRAIR)          # órbita sob o escudo
        olho_completo(b, ln, "cabeca", c_o, 0.042, f_o, abertura=40, recuo=24, esp_palp=0.26)
    # ---- barbatana dorsal em foice (o que aparece cortando a duna)
    bases, topos = [], []
    cad_v = ["tronco", "quadril"]
    for i in range(9):
        t = i / 8
        z = -0.35 + t * 1.25
        q, nn = projetar(b.m, P, [V(0, 1.2, z)])
        h = 0.95 * math.sin(math.pi * (0.1 + 0.62 * t)) ** 0.7 * (1.0 - 0.75 * t)
        tip = q[0] + V(0, h, 0.0) + V(0, 0, 0.75 * h + 0.1)
        o = cad_v[osso_na_cadeia(q[0], [b.p(x) for x in cad_v])]
        lamina(b.em(o), PL, q[0] - V(0, 0.03, 0), tip, 0.03 + 0.012 * (1 - t), 0.016, V(0, 0, 1))
        bases.append(q[0] + V(0, 0.02, 0))
        topos.append(q[0] + (tip - q[0]) * 0.96)
    b.direta("membrana", lamina_membrana(bases, topos, n_v=6, raio_uv=9.0, ao_base=0.5), pesos_de=P)
    # pintas de luz ao longo da saia (atraem presas na penumbra)
    for i in range(10):
        z = -1.1 + i * 0.3
        zi = int(np.argmin(np.abs(zs - z)))
        for s in (-1, 1):
            p = V(s * larg[zi] * 1.02, eixo[zi][1] - alt[zi] * 0.25, z)
            q, nn = projetar(b.m, P, [p])
            if na_pele(b.m, P, q[0], tol=0.05):
                o = cad_corpo[osso_na_cadeia(q[0], cab_corpo)]
                b.em(o).esfera(L, q[0] - nn[0] * 0.012, 0.03)
    # ---- nadadeiras da cauda (laterais e leque final)
    for sx in (-1, 1):
        base_t, topo_t = [], []
        for i in range(26, 40):
            t = (i - 26) / 13
            base_t.append(eixo[i] + V(sx * larg[i] * 0.9, 0, 0))
            topo_t.append(eixo[i] + V(sx * (larg[i] + 0.06 + 0.3 * math.sin(math.pi * min(t * 1.15, 1.0))), 0, 0.12 * t))
        b.direta("membrana", lamina_membrana(base_t, topo_t, n_v=3, raio_uv=7.0, ao_base=0.6), pesos_de=P)
    # ---- quatro remos de cavar
    for s, ln in ((1, "d"), (-1, "e")):
        remo(b, ln, "ombro", V(s * 0.6, 0.4, -0.95), V(s * 1.05, 0.3, -0.8), V(s * 1.42, 0.18, -0.5), 0.17, 0.1,
             ["braco_", "antebraco_", "mao_"])
        remo(b, ln, "quadril", V(s * 0.5, 0.38, 1.0), V(s * 0.88, 0.3, 1.2), V(s * 1.18, 0.2, 1.5), 0.15, 0.085,
             ["coxa_", "canela_", "pe_"])
    b.caixa = ((-1.95, -0.06, -2.7), (1.95, 1.75, 4.95))
    b.passo = 0.014
    b.alvos = {P: 11000, PL: 5000, G: 1400, L: 300}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  4. GIRÂNDOLA — três asas em volta de um bulbo (gira nas térmicas)
# =============================================================================
GIR_ASAS = (-90.0, 30.0, 150.0)       # ângulo (graus, no plano XZ: 0 = +X, -90 = frente -Z)


def girandola():
    b = Bicho("girandola", ["pele", "placa", "garra", "luz"], suave=0.06)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    rng = np.random.default_rng(4)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, -0.25, 0))
    b.osso("tronco", "quadril", (0, 0.0, 0))
    b.osso("barriga", "tronco", (0, -0.3, 0))
    b.osso("cabeca", "tronco", (0, 0.4, 0))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, -0.65, 0), V(0, -1.15, 0.02), V(0, -1.65, 0.05), V(0, -2.15, 0.08), V(0, -2.6, 0.1)])
    # ---- bulbo: corpo em gota, casca em gomos no alto
    m = b.em("tronco")
    m.elipsoide(P, (0, 0.0, 0), (0.55, 0.5, 0.55))
    m = b.em("barriga")
    m.elipsoide(P, (0, -0.35, 0), (0.45, 0.42, 0.45), k=0.15)
    m.cone(P, (0, -0.55, 0), (0, -0.9, 0.0), 0.22, 0.12, k=0.12)
    for i in range(12):
        a = 2 * math.pi * i / 12
        q, nn = projetar(b.m, P, [V(math.cos(a) * 0.7, -0.35, math.sin(a) * 0.7)])
        b.em("barriga").elipsoide(P, q[0], (0.02, 0.22, 0.03), rot=base_y(V(0, 1, 0), V(math.cos(a), 0, math.sin(a))), k=0.02, op=SUBTRAIR)
    m = b.em("cabeca")
    m.elipsoide(P, (0, 0.32, 0), (0.42, 0.3, 0.42), k=0.1)
    for i in range(6):
        a = 2 * math.pi * (i + 0.5) / 6
        d = V(math.cos(a), 0, math.sin(a))
        m.elipsoide(PL, V(0, 0.48, 0) + d * 0.2, (0.09, 0.32, 0.2), rot=base_y(nz(d * 0.6 + V(0, 1, 0)), V(0, 1, 0)), k=0.04)
        m.esfera(L, V(0, 0.3, 0) + d * 0.43 + V(0, 0.02, 0), 0.035)
    m.cone(PL, (0, 0.6, 0), (0, 0.86, 0), 0.08, 0.02, k=0.04)          # botão do topo
    # ---- três asas: aro ósseo no bordo + membrana larga por fora (sâmara)
    for i, ang in enumerate(GIR_ASAS):
        a = math.radians(ang)
        d = V(math.cos(a), 0, math.sin(a))
        lado = V(-math.sin(a), 0, math.cos(a))        # sentido do giro (anti-horário visto de cima)
        nome = "asa%d_" % i
        pts = [V(0, 0.08, 0) + d * 0.48, V(0, 0.2, 0) + d * 1.5 + lado * 0.1, V(0, 0.26, 0) + d * 2.55 + lado * 0.15]
        nomes = b.cadeia(nome, "tronco", pts)
        ponta = V(0, 0.22, 0) + d * 3.45 + lado * 0.05
        cv = catmull(pts + [ponta], 16)
        rv = [interp(t, [0, 0.3, 1.0], [0.13, 0.07, 0.015]) for t in np.linspace(0, 1, 16)]
        tubo_cadeia(b, P, cv, rv, nomes, k=0.05, k_junta=0.01)
        sulcos_tubo(b, P, cv, rv, nomes, passo=2, r_sulco=(0.004, 0.06))
        bd = []
        for k in range(16):
            t = k / 15
            corda = interp(t, [0, 0.25, 0.65, 0.92, 1.0], [0.25, 0.55, 1.3, 0.9, 0.05])
            bd.append(cv[k] - lado * corda + V(0, -0.04 * corda, 0))
        bases = [cv[k] - lado * rv[k] * 0.4 for k in range(16)]
        b.direta("membrana", lamina_membrana(bases, bd, n_v=7, raio_uv=7.0, ao_base=0.6,
                                             curvar=[V(0, -0.05, 0)] * 16), pesos_de=P)
        for k in (4, 8, 12):
            b.em(nomes[osso_na_cadeia(cv[k], [b.p(x) for x in nomes])]).esfera(L, cv[k] + V(0, rv[k] * 0.75, 0), 0.03)
        # olho entre esta asa e a próxima
        ao = math.radians(ang + 60.0)
        dd = V(math.cos(ao), 0, math.sin(ao))
        c = V(0, 0.12, 0) + dd * 0.5
        b.em("tronco").elipsoide(P, c - dd * 0.05, (0.15, 0.13, 0.15), k=0.06)
        olho_completo(b, "abc"[i], "tronco", c + dd * 0.03, 0.105, dd + V(0, -0.05, 0), abertura=60, recuo=18, esp_palp=0.22)
    # ---- tentáculo de lastro com leque
    cc = catmull([V(0, -0.6, 0), V(0, -0.65, 0), V(0, -1.15, 0.02), V(0, -1.65, 0.05), V(0, -2.15, 0.08), V(0, -2.6, 0.1), V(0, -2.85, 0.1)], 18)
    rc = [interp(t, [0, 0.15, 1.0], [0.14, 0.07, 0.025]) for t in np.linspace(0, 1, 18)]
    cad_c = ["quadril"] + cad_cauda
    tubo_cadeia(b, P, cc, rc, cad_c, k=0.05, k_junta=0.01)
    sulcos_tubo(b, P, cc, rc, cad_c, passo=1, r_sulco=(0.003, 0.07))
    for sx in (-1, 1):
        base_t, topo_t = [], []
        for k in range(11, 18):
            t = (k - 11) / 6
            base_t.append(cc[k] + V(sx * rc[k] * 0.5, 0, 0))
            topo_t.append(cc[k] + V(sx * (0.05 + 0.28 * math.sin(math.pi * t * 0.9)), -0.05 * t, 0))
        b.direta("membrana", lamina_membrana(base_t, topo_t, n_v=3, raio_uv=4.0), pesos_de=P)
    for k in range(6):        # ganchinhos em volta da boca de baixo
        a = 2 * math.pi * k / 6
        d = V(math.cos(a), 0, math.sin(a))
        garra_curva(b.em("barriga"), G, V(0, -0.72, 0) + d * 0.14, nz(d + V(0, -1.2, 0)), V(0, 1, 0), 0.16, 0.02, curva=-1.0, n=3)
    for o in b.ossos:
        if o["nome"].startswith("asa"):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-3.7, -3.05, -3.7), (3.7, 1.05, 3.7))
    b.passo = 0.02
    b.alvos = {P: 7500, PL: 600, G: 200, L: 200}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  5. DUNEIRO — colosso: o morro que anda
# =============================================================================
def duneiro():
    b = Bicho("duneiro", ["pele", "placa", "garra", "rocha", "areia", "luz"], suave=0.9)
    P, PL, G, R, A_, L = "pele", "placa", "garra", "rocha", "areia", "luz"
    rng = np.random.default_rng(9)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 21.6, 7.5))
    b.osso("tronco", "quadril", (0, 23.0, 0.0))
    b.osso("ombro", "tronco", (0, 24.2, -7.0))
    b.osso("barriga", "tronco", (0, 20.8, 0.0))
    b.cadeia("pescoco", "ombro", [V(0, 25.2, -10.2), V(0, 25.6, -13.2)])
    b.osso("cabeca", "pescoco1", (0, 25.3, -16.2))
    b.osso("mandibula", "cabeca", (0, 24.2, -17.2))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 22.4, 12.2), V(0, 23.2, 15.0)])
    cad_c3 = ["ombro", "tronco", "quadril"]
    cab3 = [b.p(x) for x in cad_c3]
    # ---- corpo maciço (barriga a 18 m: a nave passa por baixo)
    b.em("quadril").elipsoide(P, (0, 22.3, 7.4), (5.8, 4.2, 5.2))
    b.em("tronco").elipsoide(P, (0, 23.1, 0.0), (6.9, 5.0, 9.0), k=2.0)
    b.em("barriga").elipsoide(P, (0, 20.9, 0.0), (5.5, 2.6, 7.8), k=1.6)
    b.em("ombro").elipsoide(P, (0, 24.6, -6.8), (6.3, 5.6, 5.2), k=2.0)
    b.em("ombro").elipsoide(P, (0, 22.9, -10.0), (4.3, 4.1, 3.0), k=1.6)                 # peito
    # dobra comprida entre o flanco e a barriga, pregas verticais no flanco
    for s in (-1, 1):
        for i in range(9):
            z = -8.0 + i * 2.0
            q, nn = projetar(b.m, P, [V(s * 8.0, 20.4, z)])
            if na_pele(b.m, P, q[0], tol=0.08):
                o = cad_c3[osso_na_cadeia(q[0], cab3)]
                b.em(o).elipsoide(P, q[0], (0.35, 0.22, 1.5), rot=base_y(nn[0], V(0, 0, 1)), k=0.2, op=SUBTRAIR)
        for i in range(8):
            z = -7.0 + i * 2.0 + rng.uniform(-0.4, 0.4)
            q, nn = projetar(b.m, P, [V(s * 8.5, 22.6, z)])
            if not na_pele(b.m, P, q[0], tol=0.08):
                continue
            o = cad_c3[osso_na_cadeia(q[0], cab3)]
            b.em(o).elipsoide(P, q[0] - nn[0] * 0.05, (0.22, 2.2, 0.22), rot=base_y(V(0, 1, 0.1 * s), V(1, 0, 0)), k=0.3, op=SUBTRAIR)
    for i in range(46):         # verrugas e calos
        y, z = rng.uniform(19.8, 26.0), rng.uniform(-10.0, 10.0)
        q, nn = projetar(b.m, P, [V(math.copysign(9.0, rng.uniform(-1, 1)), y, z)])
        if na_pele(b.m, P, q[0], tol=0.08):
            o = cad_c3[osso_na_cadeia(q[0], cab3)]
            b.em(o).esfera(P, q[0] - nn[0] * 0.12, rng.uniform(0.25, 0.45), k=0.2)
    # franjas de couro chatas penduradas da borda da barriga (balançam ao andar)
    for s in (-1, 1):
        for i in range(14):
            z = -8.6 + i * 1.3 + rng.uniform(-0.2, 0.2)
            q, nn = projetar(b.m, P, [V(s * 7.6, 19.6, z)])
            if not na_pele(b.m, P, q[0], tol=0.08):
                continue
            o = cad_c3[osso_na_cadeia(q[0], cab3)]
            L0 = 1.6 + 1.4 * abs(math.sin(i * 1.9)) + 0.8 * math.sin(math.pi * (i / 13))
            fora = nz(V(nn[0][0], 0, nn[0][2]))
            c = q[0] + V(0, -L0 * 0.45, 0) + fora * 0.1
            b.em(o).elipsoide(P, c, (0.55, L0 * 0.6, 0.12), rot=base_y(V(0, 1, 0), np.cross(V(0, 1, 0), fora)), k=0.35)
    # ---- lombo de duna: um morro de areia com crista viva (barlavento suave, sotavento íngreme)
    b.em("tronco").elipsoide(A_, (0, 27.4, -0.6), (7.9, 4.8, 13.0), k=1.8)
    b.em("tronco").elipsoide(A_, (0.4, 29.6, -1.0), (7.4, 7.0, 11.6), op=TEMP_INICIO)
    b.em("tronco").plano(A_, nz(V(0.42, 1, 0.1)), V(-1.6, 35.6, -1.5), op=TEMP_INTERSECTAR)
    b.em("tronco").plano(A_, nz(V(-1.3, 1, -0.06)), V(-1.6, 35.6, -1.5), op=TEMP_INTERSECTAR)
    b.em("tronco").gravar(A_, 1.1)
    b.em("tronco").elipsoide(A_, (2.0, 29.6, 7.4), (5.0, 3.2, 5.0), k=1.6)                # duna menor na garupa
    for s in (-1, 1):            # a areia escorre pelos flancos (saia de areia)
        b.em("tronco").elipsoide(A_, (s * 6.6, 25.4, 0.0), (2.2, 3.4, 10.5), rot=rot_eixo((0, 0, 1), s * 18), k=1.4)
    b.em("tronco").ruido(A_, (0, 30, 0), 0.2, 0.5, oitavas=3, semente=4, cristas=0.0, raio_bbox=16.0)
    # rochedos de arenito em estratos furando a areia
    blocos = [((4.2, 29.8, -7.2), (2.0, 2.0, 2.6), 14), ((-4.4, 28.6, -3.0), (1.7, 1.8, 2.3), -22), ((4.4, 28.4, 3.8), (1.8, 1.6, 2.3), 31),
              ((-3.4, 27.6, 8.8), (1.5, 1.3, 1.7), -8), ((1.0, 31.4, -9.6), (1.6, 1.4, 1.7), 40)]
    for c, meia, ang in blocos:
        o = cad_c3[osso_na_cadeia(np.asarray(c, float), cab3)]
        b.em(o).caixa(R, c, meia, arred=0.5, rot=rot_eixo((0, 1, 0), ang), k=0.6)
    # agulhas de arenito (chaminés afinando, levemente tortas, com ombros de estrato)
    for c, alt, rr, inc in (((3.4, 30.0, -7.6), 7.5, 1.35, 0.12), ((-1.6, 32.6, -5.8), 9.5, 1.45, -0.08), ((1.5, 33.4, -3.0), 5.6, 1.05, 0.2),
                            ((-4.4, 28.8, -8.8), 4.6, 0.95, -0.25)):
        c = np.asarray(c, float) - V(0, 1.2, 0)
        meio = c + V(inc * alt * 0.4, alt * 0.55, 0.2)
        tip = c + V(inc * alt, alt, 0.5)
        b.em("ombro").cone(R, c - V(0, 0.8, 0), meio, rr * 1.7, rr * 0.95, k=0.8)
        b.em("ombro").cone(R, meio, tip, rr * 0.95, rr * 0.6, k=0.4)
        # rocha-chapéu: laje dura e torta no topo
        b.em("ombro").caixa(R, tip + V(0, rr * 0.15, 0), (rr * 0.9, rr * 0.38, rr * 0.8), arred=rr * 0.25,
                            rot=rot_eixo((0, 1, 0), 25 + 40 * inc) @ rot_eixo((1, 0, 0), inc * 40), k=0.25)
    b.em("tronco").ruido(R, (0, 31, -2), 0.3, 0.42, oitavas=4, semente=11, cristas=0.45, estratos=0.35, freq_estratos=1.7, raio_bbox=18.0)
    # ---- pescoço grosso e cabeça larga de pá, com escudo de pedra na testa
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 24.4, -8.4), V(0, 25.2, -10.2), V(0, 25.6, -13.2), V(0, 25.3, -16.2)], 12)
    raios = [interp(t, [0, 1.0], [3.9, 2.5]) for t in np.linspace(0, 1, 12)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=1.2, k_junta=0.3)
    cab_p = [b.p(x) for x in cad_p]
    for i in range(2, 10):            # pregas grossas só por cima e na garganta
        d = nz(curva[i + 1] - curva[i - 1])
        o = cad_p[osso_na_cadeia(curva[i], cab_p)]
        for ang in (-50, -25, 0, 25, 50, 160, 180, 200):
            a = math.radians(ang)
            n = nz(V(math.sin(a), math.cos(a), 0) - d * np.dot(V(math.sin(a), math.cos(a), 0), d))
            p = curva[i] + n * raios[i] * 0.98
            b.em(o).elipsoide(P, p, (0.45, 0.1, 0.14), rot=base_y(n, nz(np.cross(n, d))), k=0.08, op=SUBTRAIR)
    # cabeça em proa (arado de cavar): as faces do crânio convergem numa
    # quilha vertical em vez de uma frente chata (de frente lê como lâmina, não
    # como focinho), topo coberto por lajes de arenito em camadas, olhos
    # pequenos e fundos sob a borda das lajes, duas fileiras de fossetas
    # sensoriais nos flancos; a mandíbula fica recolhida atrás da proa
    # (boca fechada, sem dentes)
    n_topo, p_topo = nz(V(0, 1, -0.28)), V(0, 26.1, -18.0)
    n_base, p_base = nz(V(0, -1, 0.15)), V(0, 23.4, -18.0)
    planos = [(n_topo, p_topo, 0.0), (n_base, p_base, 0.0)]
    for s in (-1, 1):
        planos.append((nz(V(s * 0.9, 0, -0.6)), V(0, 0, -22.9), 0.3))      # faces da proa
        planos.append((nz(V(s * 0.75, 0.8, -0.15)), V(s * 1.75, 25.95, -18.2), 0.0))   # chanfros do topo
    m = b.em("cabeca")
    C_cr, R_cr = V(0, 24.65, -18.5), V(2.5, 2.0, 4.1)
    m.elipsoide(P, C_cr, R_cr, op=TEMP_INICIO)
    for n_, p_, k_ in planos:
        m.plano(P, n_, p_, k=k_, op=TEMP_INTERSECTAR)
    m.gravar(P, 0.35)
    # couraça de placas de arenito que acompanha o crânio (casca 0.28 m) e
    # cobre o topo, os chanfros e a parte alta das faces: a borda de baixo
    # faz a aba sobre os olhos; sulcos transversais e na linha do meio
    # separam as placas, e a coroa de trás é uma segunda camada
    def couraca(d, banda, z_ini, z_fim, k):
        m.elipsoide(R, C_cr, R_cr + d, op=TEMP_INICIO)
        for n_, p_, k_ in planos:
            if n_ is n_base:
                continue
            m.plano(R, n_, p_ + n_ * d, k=k_, op=TEMP_INTERSECTAR)
        m.plano(R, -n_topo, p_topo - n_topo * banda, op=TEMP_INTERSECTAR)
        m.plano(R, V(0, 0, -1), V(0, 0, z_ini), op=TEMP_INTERSECTAR)
        m.plano(R, V(0, 0, 1), V(0, 0, z_fim), op=TEMP_INTERSECTAR)
        m.gravar(R, k)
    couraca(0.28, 0.62, -22.6, -14.6, 0.12)
    couraca(0.5, 0.3, -18.6, -14.9, 0.1)                                          # coroa
    # lâmina da proa: a couraça desce inteira pela quilha (uma peça só com o
    # topo, lisa: nada de "lábio" nem fendas que leiam como focinho)
    m.elipsoide(R, C_cr, R_cr + 0.26, op=TEMP_INICIO)
    for n_, p_, k_ in planos:
        if n_ is n_base:
            continue
        m.plano(R, n_, p_ + n_ * 0.26, k=k_, op=TEMP_INTERSECTAR)
    m.plano(R, V(0, 0, 1), V(0, 0, -21.3), op=TEMP_INTERSECTAR)
    m.plano(R, V(0, -1, 0), V(0, 23.25, 0), op=TEMP_INTERSECTAR)
    m.gravar(R, 0.12)
    for z_ in (-19.8, -17.0):
        m.caixa(R, (0, 25.5 + 0.28 * (z_ + 18.0), z_), (3.2, 1.0, 0.045), rot=rot_eixo((1, 0, 0), -16), op=SUBTRAIR, k=0.03)
    m.caixa(R, (0, 26.3, -18.5), (0.04, 0.6, 4.5), rot=rot_eixo((1, 0, 0), -16), op=SUBTRAIR, k=0.03)
    b.em("cabeca").ruido(R, (0, 26.2, -17.0), 0.05, 1.1, oitavas=3, semente=23, cristas=0.3, estratos=0.06,
                         freq_estratos=3.0, raio_bbox=6.5)
    # fossetas sensoriais: duas fileiras nos flancos da cunha (sentem tremor e calor)
    for s in (-1, 1):
        for fila, y_f in enumerate((24.55, 24.0)):
            for i in range(5 - fila):
                z = -18.4 - i * 0.75 - fila * 0.37
                q, nn = raio_pele(b, P, V(s * 5.0, y_f, z), V(-s, 0, 0))
                if q is None:
                    continue
                r_f = 0.2 - 0.015 * i
                m.esfera(P, q, r_f, k=0.04, op=SUBTRAIR)
                m.esfera(L, q - nn * (r_f * 0.75), r_f * 0.42)
    # mandíbula recolhida por baixo da cunha (não aparece de frente)
    mj = b.em("mandibula")
    mj.elipsoide(P, (0, 22.75, -18.3), (1.6, 0.65, 2.6), op=TEMP_INICIO)
    mj.plano(P, nz(V(0, 1, -0.15)), V(0, 23.38, -18.0), op=TEMP_INTERSECTAR)
    for s in (-1, 1):
        mj.plano(P, nz(V(s * 0.9, 0, -0.42)), V(0, 0, -23.6), op=TEMP_INTERSECTAR)
    mj.plano(P, V(0, 0, -1), V(0, 0, -20.2), op=TEMP_INTERSECTAR)
    mj.gravar(P, 0.15)
    mj.elipsoide(P, (0, 22.85, -16.9), (1.05, 0.85, 1.3), k=0.6)                         # garganta
    for i in range(5):                # rugas fundas na garganta (couro pesado)
        z = -16.0 - i * 0.6
        mj.elipsoide(P, (0, 22.1 + i * 0.13, z), (0.95 - i * 0.08, 0.09, 0.14), k=0.08, op=SUBTRAIR)
    # boca: costura fechada por baixo, entre a cunha e a mandíbula (abre no urro)
    Rb = base_y(nz(V(0, 1, -0.15)), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 23.12, -19.3), (1.0, 0.03, 0.6), rot=Rb, op=SUBTRAIR, k=0.03)
    b.boca.append((V(0, 23.12, -19.3), (1.1, 0.07, 0.65), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        q_o, n_o = raio_pele(b, P, V(s * 5.0, 25.15, -18.6), V(-s, 0, 0))
        n_o = nz(n_o)
        c_olho = q_o - n_o * 0.08
        frente_o = nz(n_o * 0.8 + V(0, -0.05, -0.6))
        m.esfera(P, c_olho + n_o * 0.1, 0.4, k=0.08, op=SUBTRAIR)                         # órbita funda
        olho_completo(b, ln, "cabeca", c_olho, 0.21, frente_o, abertura=34, recuo=30, esp_palp=0.22)
    # ---- cauda curta e erguida com clava de pedra
    cc = catmull([V(0, 22.0, 10.0), V(0, 22.4, 12.2), V(0, 23.2, 15.0), V(0, 23.8, 16.6)], 8)
    rc = [interp(t, [0, 1.0], [2.9, 1.0]) for t in np.linspace(0, 1, 8)]
    cad_c = ["quadril"] + cad_cauda
    tubo_cadeia(b, P, cc, rc, cad_c, k=1.0, k_junta=0.25)
    b.em("cauda1").caixa(R, (0, 23.8, 16.4), (1.5, 1.3, 1.6), arred=0.5, rot=rot_eixo((0, 1, 0), 30), k=0.4)
    # ---- quatro pernas de coluna bem abertas (a nave passa por baixo)
    for s, ln in ((1, "d"), (-1, "e")):
        for par, pai, H, K, A in (("f", "ombro", V(s * 5.8, 21.6, -6.6), V(s * 9.4, 11.8, -6.0), V(s * 11.0, 1.9, -6.8)),
                                  ("t", "quadril", V(s * 5.6, 21.0, 7.2), V(s * 9.4, 11.4, 8.0), V(s * 11.0, 1.9, 7.4))):
            b.osso("coxa_" + par + ln, pai, H)
            b.osso("canela_" + par + ln, "coxa_" + par + ln, K)
            b.osso("pe_" + par + ln, "canela_" + par + ln, A)
            ek = nz(K - H)
            ea = nz(A - K)
            m = b.em("coxa_" + par + ln)
            m.elipsoide(P, H * 0.6 + K * 0.4 + V(0, 0.6, 0), (3.1, 4.6, 3.2), rot=base_y(ek), k=1.0)
            m.cone(P, H, K, 2.8, 2.2, k=0.6)
            m = b.em("canela_" + par + ln)
            m.esfera(P, K, 2.35, k=0.4)
            m.cone(P, K, A, 2.15, 1.75, k=0.4)
            m.elipsoide(P, K * 0.7 + A * 0.3 + V(0, 0, 0.5 if par == "t" else -0.5), (1.7, 2.6, 1.5), rot=base_y(ea), k=0.6)
            lado = nz(np.cross(ea, V(0, 0, 1)))
            for k in range(6):       # pregas verticais de couro
                a = 2 * math.pi * k / 6 + 0.3
                n = nz(lado * math.cos(a) + V(0, 0, 1) * math.sin(a))
                p = K * 0.45 + A * 0.55 + n * 1.62
                m.elipsoide(P, p, (0.12, 3.2, 0.12), rot=base_y(ea), k=0.15, op=SUBTRAIR)
            escama_quilha(b.em("canela_" + par + ln), PL, K + V(s * 1.8, 0.4, -0.4 if par == "f" else 0.4), V(s, 0.3, 0), V(0, 1, 0), 1.1, 0.9, 0.5)
            for k in range(4):     # franjas de couro do "joelho"
                a = -0.8 + k * 0.5
                p0 = K + V(s * 1.7 * math.cos(a), -0.7, 1.7 * math.sin(a))
                fora = nz(V(s * math.cos(a), 0, math.sin(a)))
                b.em("canela_" + par + ln).elipsoide(P, p0 + V(0, -1.2, 0), (0.45, 1.5 + 0.4 * (k % 2), 0.1),
                                                     rot=base_y(V(0, 1, 0), np.cross(V(0, 1, 0), fora)), k=0.3)
            pe_colunar(b, "pe_" + par + ln, V(s * 11.0, 0.0, A[2]), 1.95, V(0, 0, -1), n_dedos=4, abre=95, alt=1.2, unha=0.2)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-13.8, -0.3, -23.5), (13.8, 44.5, 18.6))
    b.passo = 0.17
    b.alvos = {P: 22000, PL: 1200, G: 1100, R: 10000, A_: 4500, L: 200}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  6. DRUSA — hexápode de manada com geodos abertos no lombo
# =============================================================================
def geodo(b, osso, c, r, abre_n, rng, n_cristais=9, marca=0.0, P="pele", CR="crosta"):
    """Geodo: casca de rocha oca, aberta em cima (plano inclinado), com um
    aglomerado de cristais crescendo de dentro para fora."""
    c = np.asarray(c, float)
    n = nz(abre_n)
    m = b.em(osso)
    m.elipsoide(CR, c, (r, r * 0.85, r), op=TEMP_INICIO)
    m.elipsoide(CR, c + n * r * 0.08, (r * 0.8, r * 0.68, r * 0.8), op=TEMP_SUBTRAIR)
    m.plano(CR, n, c + n * r * 0.42, op=TEMP_INTERSECTAR)
    m.gravar(CR, 0.06)
    m.elipsoide(P, c - n * r * 0.35, (r * 0.95, r * 0.6, r * 0.95), k=r * 0.4)     # pele subindo pela casca
    fc = Facetas()
    _, u, w = _base_eixo(n)
    for i in range(n_cristais):
        a = 2 * math.pi * i / n_cristais + rng.uniform(-0.3, 0.3)
        rad = r * (0.15 if i == 0 else rng.uniform(0.3, 0.62))
        base = c - n * r * 0.45 + (u * math.cos(a) + w * math.sin(a)) * rad
        d = nz(n * 1.0 + (u * math.cos(a) + w * math.sin(a)) * (0.0 if i == 0 else rng.uniform(0.15, 0.5)))
        L = r * (1.75 if i == 0 else rng.uniform(0.95, 1.45))
        cristal(fc, base, d, L, r * (0.2 if i == 0 else rng.uniform(0.1, 0.15)), rng, lados=6, ponta=rng.uniform(1.4, 2.2))
    # drusa miúda forrando a parede de dentro
    for i in range(14):
        a = rng.uniform(0, 2 * math.pi)
        el = rng.uniform(-0.6, 0.25)
        dd = nz(u * math.cos(a) * math.cos(el) + w * math.sin(a) * math.cos(el) + n * math.sin(el))
        base = c + dd * r * 0.74
        cristal(fc, base, nz(-dd + n * 0.6), r * rng.uniform(0.2, 0.35), r * rng.uniform(0.04, 0.07), rng, lados=5, ponta=2.0)
    malha_rigida(b, "cristal", fc, osso, marca)


def drusa():
    b = Bicho("drusa", ["pele", "placa", "garra", "crosta", "luz"], suave=0.08)
    P, PL, G, CR, L = "pele", "placa", "garra", "crosta", "luz"
    rng = np.random.default_rng(31)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 1.42, 1.15))
    b.osso("tronco", "quadril", (0, 1.55, 0.0))
    b.osso("ombro", "tronco", (0, 1.5, -1.15))
    b.osso("barriga", "tronco", (0, 1.15, 0.0))
    b.osso("pescoco0", "ombro", (0, 1.45, -1.85))
    b.osso("cabeca", "pescoco0", (0, 1.32, -2.3))
    b.osso("mandibula", "cabeca", (0, 1.12, -2.45))
    b.osso("crista", "cabeca", (0, 1.62, -2.25))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 1.38, 1.95), V(0, 1.2, 2.45), V(0, 1.0, 2.85)])
    cad3 = ["ombro", "tronco", "quadril"]
    cab3 = [b.p(x) for x in cad3]
    # ---- corpo largo e baixo
    b.em("tronco").elipsoide(P, (0, 1.5, 0.0), (0.95, 0.62, 1.35))
    b.em("ombro").elipsoide(P, (0, 1.45, -1.15), (0.85, 0.58, 0.7), k=0.3)
    b.em("quadril").elipsoide(P, (0, 1.4, 1.15), (0.82, 0.55, 0.72), k=0.3)
    b.em("barriga").elipsoide(P, (0, 1.12, 0.0), (0.8, 0.42, 1.2), k=0.25)
    for i in range(7):          # dobras transversais no flanco
        z = -1.2 + i * 0.4
        for sx in (-1, 1):
            q, nn = projetar(b.m, P, [V(sx * 1.2, 1.3, z)])
            if na_pele(b.m, P, q[0]):
                o = cad3[osso_na_cadeia(q[0], cab3)]
                b.em(o).elipsoide(P, q[0], (0.03, 0.3, 0.05), rot=base_y(V(0, 1, 0), V(1, 0, 0)), k=0.03, op=SUBTRAIR)
    # ---- geodos no lombo
    geodo(b, "ombro", (0.0, 2.2, -0.9), 0.5, V(0.0, 1, -0.25), rng, marca=0.0)
    geodo(b, "tronco", (0.18, 2.28, 0.12), 0.58, V(0.2, 1, 0.05), rng, marca=0.0)
    geodo(b, "quadril", (-0.12, 2.08, 1.1), 0.46, V(-0.15, 1, 0.3), rng, marca=0.0)
    for i in range(10):         # calombos de crosta menores pelo lombo
        p = V(rng.uniform(-0.75, 0.75), 2.0, rng.uniform(-1.4, 1.5))
        q, nn = projetar(b.m, P, [p])
        if na_pele(b.m, P, q[0]):
            o = cad3[osso_na_cadeia(q[0], cab3)]
            b.em(o).elipsoide(CR, q[0], (0.12, 0.07, 0.12), rot=base_y(nn[0]), k=0.04)
    # ---- cabeça larga de raspar líquen, coroa de prismas
    b.em("pescoco0").elipsoide(P, (0, 1.42, -1.85), (0.5, 0.42, 0.5), k=0.2)
    # cabeça de pastador de líquen em proa: crânio liso que afina numa quilha
    # vertical (é com ela que raspa a rocha), topo inclinado para a frente sob
    # um elmo de crosta mineral só no alto; olhos pequenos e fundos sob a aba
    # do elmo, fossetas sensoriais em fila nas faces, boca por baixo
    n_t, p_t = nz(V(0, 1, -0.45)), V(0, 1.58, -2.3)
    planos = [(n_t, p_t, 0.05), (nz(V(0, -1, 0.14)), V(0, 1.04, -2.5), 0.05)]
    for sx in (-1, 1):
        planos.append((nz(V(sx * 0.9, 0, -0.45)), V(0, 0, -3.02), 0.07))
    C_cr, R_cr = V(0, 1.3, -2.42), V(0.37, 0.3, 0.54)
    m = b.em("cabeca")
    m.elipsoide(P, C_cr, R_cr, op=TEMP_INICIO)
    for n_, p_, k_ in planos:
        m.plano(P, n_, p_, k=k_, op=TEMP_INTERSECTAR)
    m.gravar(P, 0.05)
    # elmo: casca de crosta só no alto, da testa para trás, bordas arredondadas
    m.elipsoide(CR, C_cr, R_cr + 0.02, op=TEMP_INICIO)
    for n_, p_, k_ in planos:
        if n_[1] > -0.5:
            m.plano(CR, n_, p_ + n_ * 0.02, k=k_, op=TEMP_INTERSECTAR)
    m.plano(CR, -n_t, p_t - n_t * 0.07, k=0.03, op=TEMP_INTERSECTAR)
    m.plano(CR, V(0, 0, 1), V(0, 0, -2.08), k=0.03, op=TEMP_INTERSECTAR)
    m.plano(CR, V(0, 0, -1), V(0, 0, -2.7), k=0.04, op=TEMP_INTERSECTAR)
    m.gravar(CR, 0.03)
    for z_ in (-2.5, -2.3):                                                                  # juntas das placas do elmo
        m.caixa(CR, (0, 1.58 + 0.45 * (z_ + 2.3), z_), (0.6, 0.15, 0.007), rot=rot_eixo((1, 0, 0), -24), op=SUBTRAIR, k=0.005)
    # quilha de crosta na proa: a lâmina com que raspa, vertical, não boca
    pts_q = []
    for z_ in (-2.66, -2.76, -2.85):
        q, _ = raio_pele(b, P, V(0, 2.0, z_), V(0, -1, 0), alcance=1.2, passo=0.004)
        if q is not None:
            pts_q.append(q)
    for y_ in (1.3, 1.24, 1.19):
        q, _ = raio_pele(b, P, V(0, y_, -3.6), V(0, 0, 1), alcance=1.2, passo=0.004)
        if q is not None:
            pts_q.append(q)
    if len(pts_q) >= 4:
        m.tubo(CR, pts_q, list(np.linspace(0.028, 0.016, len(pts_q))), k=0.025)
    for sx in (-1, 1):
        for j in range(4):      # fossetas sensoriais na face, em fila
            q, nn = raio_pele(b, P, V(sx * 1.0, 1.24 - j * 0.012, -2.74 + j * 0.09), V(-sx, 0, 0), alcance=1.2, passo=0.004)
            if q is not None:
                m.esfera(P, q, 0.024, op=SUBTRAIR, k=0.006)
                m.esfera(L, q - nn * 0.02, 0.01)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 1.06, -2.4), (0.25, 0.1, 0.3), op=TEMP_INICIO)
    m.plano(P, nz(V(0, 1, -0.12)), V(0, 1.105, -2.5), op=TEMP_INTERSECTAR)
    m.plano(P, V(0, 0, -1), V(0, 0, -2.66), op=TEMP_INTERSECTAR)
    m.gravar(P, 0.03)
    Rb = base_y(nz(V(0, 1, -0.12)), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 1.105, -2.5), (0.13, 0.008, 0.09), rot=Rb, op=SUBTRAIR, k=0.008)
    b.boca.append((V(0, 1.105, -2.5), (0.14, 0.025, 0.1), Rb))
    for sx, ln in ((1, "d"), (-1, "e")):
        q_o, n_o = raio_pele(b, P, V(sx * 1.0, 1.39, -2.44), V(-sx, 0, 0), alcance=1.2, passo=0.004)
        n_o = nz(n_o)
        c_o = q_o - n_o * 0.012
        f_o = nz(n_o * 0.8 + V(0, -0.05, -0.6))
        b.em("cabeca").esfera(P, c_o + n_o * 0.02, 0.06, k=0.015, op=SUBTRAIR)              # órbita funda
        olho_completo(b, ln, "cabeca", c_o, 0.038, f_o, abertura=36, recuo=28, esp_palp=0.24)
    coroa = Facetas()
    for k in range(9):
        a = math.radians(-64 + k * 16)
        d = nz(V(math.sin(a) * 0.9, 1.0, 0.55 + 0.25 * abs(math.sin(a))))
        L = 0.55 + 0.35 * math.cos(a * 1.1)
        cristal(coroa, V(math.sin(a) * 0.14, 1.6, -2.22 + abs(math.sin(a)) * 0.05), d, L, 0.045 + 0.015 * math.cos(a), rng, lados=6, ponta=2.4, irreg=0.1)
    b.em("crista").elipsoide(P, (0, 1.62, -2.24), (0.2, 0.1, 0.12), k=0.05)
    malha_rigida(b, "cristal", coroa, "crista", 1.0)
    # ---- cauda curta com espinhos de cristal
    cc = catmull([V(0, 1.4, 1.6), V(0, 1.38, 1.95), V(0, 1.2, 2.45), V(0, 1.0, 2.85), V(0, 0.9, 3.05)], 10)
    rc = [interp(t, [0, 1.0], [0.42, 0.08]) for t in np.linspace(0, 1, 10)]
    tubo_cadeia(b, P, cc, rc, ["quadril"] + cad_cauda, k=0.1, k_junta=0.03)
    pont = Facetas()
    for k in range(4):
        cristal(pont, cc[5 + k] + V(0, rc[5 + k] * 0.6, 0), V(0, 1, 0.5), 0.3 - 0.05 * k, 0.04, rng, lados=5, ponta=2.5)
    malha_rigida(b, "cristal", pont, "cauda2", 0.0)
    # ---- seis patas de réptil, pé de pilar
    for sx, ln in ((1, "d"), (-1, "e")):
        for par, pai, z in (("f", "ombro", -1.15), ("m", "tronco", 0.0), ("t", "quadril", 1.15)):
            H, K, A = V(sx * 0.72, 1.3, z), V(sx * 1.22, 0.82, z + (-0.1 if par == "f" else 0.08)), V(sx * 1.32, 0.24, z)
            b.osso("coxa_" + par + ln, pai, H)
            b.osso("canela_" + par + ln, "coxa_" + par + ln, K)
            b.osso("pe_" + par + ln, "canela_" + par + ln, A)
            m = b.em("coxa_" + par + ln)
            m.elipsoide(P, H * 0.5 + K * 0.5, (0.24, 0.36, 0.22), rot=base_y(nz(K - H)), k=0.1)
            m = b.em("canela_" + par + ln)
            m.esfera(P, K, 0.17, k=0.05)
            m.cone(P, K, A, 0.15, 0.12, k=0.05)
            escama_quilha(m, CR, K + V(sx * 0.14, 0.05, 0), V(sx, 0.4, 0), V(0, 0, -1), 0.1, 0.08, 0.06)
            pe_colunar(b, "pe_" + par + ln, V(sx * 1.32, 0.0, z), 0.16, V(0, 0, -1), n_dedos=3, abre=70, alt=0.24, unha=0.28)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-1.7, -0.05, -3.2), (1.7, 3.35, 3.3))
    b.passo = 0.014
    b.alvos = {P: 11000, PL: 400, G: 700, CR: 4500, L: 150}
    b.duros = {PL: 34, G: 34, CR: 40}
    return b


# =============================================================================
#  7. TALHADOR — predador de lâminas de obsidiana
# =============================================================================
def talhador():
    b = Bicho("talhador", ["pele", "placa", "garra", "luz"], suave=0.06)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    rng = np.random.default_rng(77)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 1.4, 0.95))
    b.osso("tronco", "quadril", (0, 1.5, 0.0))
    b.osso("ombro", "tronco", (0, 1.62, -0.85))
    b.osso("barriga", "tronco", (0, 1.22, -0.1))
    b.cadeia("pescoco", "ombro", [V(0, 1.78, -1.35), V(0, 1.86, -1.75)])
    b.osso("cabeca", "pescoco1", (0, 1.86, -2.1))
    b.osso("mandibula", "cabeca", (0, 1.74, -2.2))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 1.45, 1.55), V(0, 1.42, 2.15), V(0, 1.35, 2.75), V(0, 1.25, 3.3), V(0, 1.15, 3.8)])
    cad_corpo = ["pescoco1", "pescoco0", "ombro", "tronco", "quadril"]
    cab_corpo = [b.p(x) for x in cad_corpo]
    # ---- corpo esguio, peito fundo, cintura fina
    b.em("ombro").elipsoide(P, (0, 1.6, -0.85), (0.42, 0.5, 0.55))
    b.em("ombro").elipsoide(P, (0, 1.38, -0.95), (0.33, 0.42, 0.4), k=0.15)          # quilha do peito
    b.em("tronco").elipsoide(P, (0, 1.52, -0.05), (0.33, 0.36, 0.7), k=0.25)
    b.em("quadril").elipsoide(P, (0, 1.45, 0.95), (0.4, 0.4, 0.5), k=0.25)
    b.em("barriga").elipsoide(P, (0, 1.28, -0.1), (0.24, 0.2, 0.6), k=0.2)
    for i in range(6):          # costelas
        z = -0.9 + i * 0.2
        for sx in (-1, 1):
            q, nn = projetar(b.m, P, [V(sx * 0.6, 1.42, z)])
            if na_pele(b.m, P, q[0]):
                o = cad_corpo[osso_na_cadeia(q[0], cab_corpo)]
                b.em(o).elipsoide(P, q[0] - nn[0] * 0.015, (0.03, 0.22, 0.04), rot=base_y(V(0, 1, 0.3), V(1, 0, 0)), k=0.03)
    # listras de luz ciano pelos flancos (desenho em V)
    for i in range(7):
        z = -0.95 + i * 0.3
        for sx in (-1, 1):
            pts = [V(sx * 0.6, 1.75, z), V(sx * 0.6, 1.5, z + 0.1), V(sx * 0.6, 1.3, z + 0.2)]
            q, nn = projetar(b.m, P, pts)
            if all(na_pele(b.m, P, x) for x in q):
                o = cad_corpo[osso_na_cadeia(q[1], cab_corpo)]
                b.em(o).cone(L, q[0] - nn[0] * 0.008, q[1] - nn[1] * 0.008, 0.016, 0.016)
                b.em(o).cone(L, q[1] - nn[1] * 0.008, q[2] - nn[2] * 0.008, 0.016, 0.01)
    # ---- pescoço e cabeça angulosa, quatro olhos
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 1.68, -1.1), V(0, 1.78, -1.35), V(0, 1.86, -1.75), V(0, 1.86, -2.1)], 10)
    raios = [interp(t, [0, 1.0], [0.3, 0.17]) for t in np.linspace(0, 1, 10)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=0.12, k_junta=0.03)
    m = b.em("cabeca")
    m.elipsoide(P, (0, 1.92, -2.13), (0.17, 0.15, 0.25), k=0.06)
    m.elipsoide(P, (0, 1.84, -2.5), (0.12, 0.1, 0.34), op=TEMP_INICIO)
    for sx in (-1, 1):
        m.plano(P, nz(V(sx, 0.55, 0)), V(sx * 0.075, 1.9, 0), op=TEMP_INTERSECTAR)
    m.plano(P, nz(V(0, 1, -0.35)), V(0, 1.9, -2.5), op=TEMP_INTERSECTAR)
    m.gravar(P, 0.03)
    for sx, ln, ln2 in ((1, "d", "d2"), (-1, "e", "e2")):
        olho_completo(b, ln, "cabeca", V(sx * 0.15, 1.97, -2.28), 0.05, V(sx * 0.75, 0.15, -0.65), abertura=52, recuo=22, esp_palp=0.25)
        olho_completo(b, ln2, "cabeca", V(sx * 0.16, 1.9, -2.12), 0.036, V(sx * 0.95, 0.1, -0.3), abertura=52, recuo=22, esp_palp=0.25)
        m = b.em("cabeca")
        lamina(m, PL, V(sx * 0.08, 2.05, -2.3), V(sx * 0.2, 2.22, -1.9), 0.04, 0.02, V(0, 1, 0))       # sobrancelha em lâmina
        m.elipsoide(P, (sx * 0.05, 1.9, -2.66), (0.02, 0.01, 0.035), op=SUBTRAIR, k=0.006)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 1.73, -2.42), (0.1, 0.05, 0.3), k=0.04)
    Rb = base_y(V(0, 1, 0.1), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 1.775, -2.5), (0.09, 0.008, 0.3), rot=Rb, op=SUBTRAIR, k=0.008)
    b.boca.append((V(0, 1.775, -2.5), (0.1, 0.018, 0.32), Rb))
    pts_d = [V(sx * (0.07 - 0.004 * i), 1.78, -2.7 + i * 0.06) for sx in (-1, 1) for i in range(6)]
    dentes(b.em("cabeca"), G, pts_d, V(0, -1, 0), 0.05, 0.012)
    dentes(b.em("mandibula"), G, [p + V(0, -0.01, 0.025) for p in pts_d], V(0, 1, 0), 0.04, 0.01)
    # ---- cacos de obsidiana no dorso e na cabeça
    obs = {}
    for i in range(14):
        z = -1.9 + i * 0.32
        q, nn = projetar(b.m, P, [V(0, 2.6, z)])
        if not na_pele(b.m, P, q[0]):
            continue
        o = cad_corpo[osso_na_cadeia(q[0], cab_corpo)] if z < 1.3 else "quadril"
        fc = obs.setdefault(o, Facetas())
        L0 = 0.18 + 0.3 * math.sin(math.pi * min(1.0, (z + 1.9) / 3.6))
        cristal(fc, q[0], nz(nn[0] + V(0, 0, 0.7)), L0, 0.045, rng, lados=4, ponta=3.5, achatar=0.4, ref=V(1, 0, 0))
        for sx in (-1, 1):
            if i % 2 == 0:
                cristal(fc, q[0] + V(sx * 0.09, -0.02, 0.05), nz(nn[0] + V(sx * 0.6, 0, 0.6)), L0 * 0.55, 0.03, rng, lados=4, ponta=3.0, achatar=0.5)
    for o, fc in obs.items():
        malha_rigida(b, "cristal", fc, o, 2.0)
    # ---- braços de bote dobrados sob o peito (foices de obsidiana)
    for sx, ln in ((1, "d"), (-1, "e")):
        S, E, W = V(sx * 0.3, 1.35, -1.15), V(sx * 0.36, 1.0, -1.38), V(sx * 0.3, 1.35, -1.62)
        b.osso("braco_" + ln, "ombro", S)
        b.osso("antebraco_" + ln, "braco_" + ln, E)
        b.osso("mao_" + ln, "antebraco_" + ln, W)
        m = b.em("braco_" + ln)
        m.cone(P, S, E, 0.1, 0.07, k=0.04)
        m = b.em("antebraco_" + ln)
        m.esfera(P, E, 0.07, k=0.02)
        m.cone(P, E, W, 0.065, 0.045, k=0.02)
        fc = Facetas()
        cristal(fc, E + V(0, 0.02, 0.03), nz(W - E + V(0, 0.25, 0)), 1.0, 0.09, rng, lados=4, ponta=7.0, achatar=0.2, ref=V(1, 0, 0), enterrar=0.1)
        malha_rigida(b, "cristal", fc, "antebraco_" + ln, 2.0)
        fc = Facetas()
        cristal(fc, W, nz(V(0, 0.2, -1)), 0.42, 0.045, rng, lados=4, ponta=5.0, achatar=0.3, ref=V(1, 0, 0))
        malha_rigida(b, "cristal", fc, "mao_" + ln, 2.0)
    # ---- cauda comprida com leque de lâminas
    cc = catmull([V(0, 1.45, 1.3), V(0, 1.45, 1.55), V(0, 1.42, 2.15), V(0, 1.35, 2.75), V(0, 1.25, 3.3), V(0, 1.15, 3.8), V(0, 1.1, 4.05)], 18)
    rc = [interp(t, [0, 0.2, 1.0], [0.26, 0.14, 0.035]) for t in np.linspace(0, 1, 18)]
    cad_c = ["quadril"] + cad_cauda
    tubo_cadeia(b, P, cc, rc, cad_c, k=0.08, k_junta=0.02)
    fc = Facetas()
    for k in range(5):
        a = math.radians(-40 + k * 20)
        cristal(fc, V(0, 1.12, 3.92), nz(V(math.sin(a), 0.15, math.cos(a))), 0.55 - 0.08 * abs(k - 2), 0.05, rng, lados=4, ponta=5.0,
                achatar=0.25, ref=V(0, 1, 0), enterrar=0.15)
    malha_rigida(b, "cristal", fc, "cauda4", 0.0)
    # ---- patas longas (dianteiras retas, traseiras digitígradas)
    for sx, ln in ((1, "d"), (-1, "e")):
        H, K, A = V(sx * 0.36, 1.45, -0.8), V(sx * 0.42, 0.82, -0.72), V(sx * 0.4, 0.18, -0.85)
        b.osso("coxa_f" + ln, "ombro", H)
        b.osso("canela_f" + ln, "coxa_f" + ln, K)
        b.osso("pe_f" + ln, "canela_f" + ln, A)
        m = b.em("coxa_f" + ln)
        m.elipsoide(P, H * 0.55 + K * 0.45, (0.16, 0.38, 0.19), rot=base_y(nz(K - H)), k=0.08)
        m = b.em("canela_f" + ln)
        m.esfera(P, K, 0.09, k=0.03)
        m.cone(P, K, A, 0.08, 0.055, k=0.03)
        pe_colunar(b, "pe_f" + ln, V(sx * 0.4, 0.0, -0.9), 0.09, V(0, 0, -1), n_dedos=3, abre=45, alt=0.16, unha=0.5)
        perna_digitigrada(b, "t" + ln, "quadril", V(sx * 0.34, 1.38, 1.0), V(sx * 0.42, 0.85, 0.7), V(sx * 0.4, 0.42, 1.25),
                          V(sx * 0.4, 0.04, 1.05), 0.22, 0.09, 0.06, n_dedos=3, comp_dedo=0.2, unha=0.5, esporao=True)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_", "dedos")):
            b.rigidez[o["nome"]] = 0.45
    b.caixa = ((-0.9, -0.05, -2.9), (0.9, 2.7, 4.55))
    b.passo = 0.011
    b.alvos = {P: 12000, PL: 300, G: 900, L: 600}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  8. PRISMELA — mariposa de asas de vitral
# =============================================================================
def asa_vitral(b, nome, pai, raiz, pts_bordo, corda, lado, n_u=14, n_v=6, celulas=6.0, campo_v="placa", queda=0.0):
    """Asa: bordo de ataque (cadeia de 3 ossos, nervura escura) e lâmina de
    vitral até o bordo de fuga. pts_bordo: 3 cabeças de osso + ponta."""
    nomes = b.cadeia(nome, pai, pts_bordo[:3])
    cv = catmull([np.asarray(raiz, float)] + list(pts_bordo), n_u)
    rv = [interp(t, [0, 0.3, 1.0], [0.035, 0.02, 0.006]) for t in np.linspace(0, 1, n_u)]
    tubo_cadeia(b, campo_v, cv, rv, nomes, k=0.01, k_junta=0.004)
    bordo_fuga = []
    for k in range(n_u):
        t = k / (n_u - 1)
        cc = corda(t)
        bordo_fuga.append(cv[k] + lado * cc + V(0, -queda * cc, 0))
    # nervuras transversais (da ponta à raiz) na mesma cor do bordo
    for k in (3, 6, 9, 12):
        if k < n_u:
            p0, p1 = cv[k], cv[k] * 0.15 + bordo_fuga[k] * 0.85
            o = nomes[osso_na_cadeia(p0, [b.p(x) for x in nomes])]
            b.em(o).cone(campo_v, p0, p1, 0.008, 0.004)
    b.direta("vitral", lamina_membrana(cv, bordo_fuga, n_v=n_v, raio_uv=celulas, ao_base=0.7), pesos_de=campo_v)
    return nomes


def prismela():
    b = Bicho("prismela", ["pele", "placa", "garra", "luz"], suave=0.035)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 0.0, 0.25))
    b.osso("tronco", "quadril", (0, 0.02, 0.0))
    b.osso("ombro", "tronco", (0, 0.03, -0.12))
    b.osso("barriga", "quadril", (0, -0.02, 0.45))
    b.osso("cabeca", "ombro", (0, 0.03, -0.26))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, -0.01, 0.55), V(0, -0.03, 0.78)])
    # ---- tórax peludo, abdome em anéis
    b.em("tronco").elipsoide(P, (0, 0.02, -0.02), (0.15, 0.14, 0.2))
    b.em("ombro").elipsoide(P, (0, 0.05, -0.14), (0.14, 0.13, 0.12), k=0.06)
    for i in range(7):
        z = 0.22 + i * 0.1
        r = 0.12 * math.sin(math.pi * (0.25 + 0.7 * i / 6)) + 0.03
        o = "quadril" if z < 0.5 else ("cauda0" if z < 0.7 else "cauda1")
        b.em(o).elipsoide(P, (0, -0.01 - i * 0.006, z), (r, r * 0.92, 0.075), k=0.03)
    for i in range(36):          # pelagem: tufos cônicos no tórax
        a = 2 * math.pi * i / 12
        y = [-0.05, 0.05, 0.13][i // 12]
        d = nz(V(math.cos(a), (y - 0.02) * 4, math.sin(a)))
        p0 = V(0, 0.02, -0.05) + d * 0.14
        o = "ombro" if p0[2] < -0.08 else "tronco"
        b.em(o).cone(P, p0, p0 + d * 0.06 + V(0, -0.015, 0.03), 0.018, 0.003, k=0.01)
    # ---- cabeça, olhos compostos, antenas de pluma
    m = b.em("cabeca")
    m.elipsoide(P, (0, 0.03, -0.27), (0.085, 0.08, 0.07), k=0.03)
    m.cone(G, (0, -0.02, -0.31), (0, -0.12, -0.36), 0.012, 0.004)                       # tromba enrolada (início)
    for sx, ln in ((1, "d"), (-1, "e")):
        olho_sem_palpebra(b, ln, "cabeca", V(sx * 0.065, 0.04, -0.29), 0.05, V(sx * 0.8, 0.1, -0.6))
        pts = [V(sx * 0.03, 0.1, -0.3), V(sx * 0.1, 0.22, -0.38), V(sx * 0.18, 0.32, -0.42)]
        nomes = b.cadeia("antena_" + ln, "cabeca", pts)
        ponta = V(sx * 0.27, 0.38, -0.42)
        cv = catmull(pts + [ponta], 10)
        for k in range(9):
            o = nomes[osso_na_cadeia(cv[k], [b.p(x) for x in nomes])]
            b.em(o).cone(PL, cv[k], cv[k + 1], 0.008, 0.007)
            if k >= 1:
                d = nz(cv[k + 1] - cv[k])
                lado = nz(np.cross(d, V(0, 0, 1)))
                Lp = 0.06 * math.sin(math.pi * k / 9) + 0.02
                for s2 in (-1, 1):
                    b.em(o).cone(PL, cv[k], cv[k] + lado * s2 * Lp + d * 0.02 + V(0, 0, 0.02), 0.0065, 0.003)
    # ---- quatro asas de vitral (dianteiras maiores)
    for sx, ln in ((1, "d"), (-1, "e")):
        lado = V(0, 0, 1)
        asa_vitral(b, "asaf_" + ln, "ombro", V(sx * 0.12, 0.08, -0.12),
                   [V(sx * 0.3, 0.1, -0.16), V(sx * 0.65, 0.12, -0.2), V(sx * 0.95, 0.12, -0.18), V(sx * 1.2, 0.11, -0.1)],
                   lambda t: interp(t, [0, 0.4, 0.85, 1.0], [0.28, 0.48, 0.42, 0.06]), lado, celulas=6.0)
        asa_vitral(b, "asat_" + ln, "tronco", V(sx * 0.12, 0.05, 0.02),
                   [V(sx * 0.28, 0.05, 0.08), V(sx * 0.52, 0.04, 0.16), V(sx * 0.72, 0.03, 0.26), V(sx * 0.84, 0.02, 0.38)],
                   lambda t: interp(t, [0, 0.5, 1.0], [0.3, 0.42, 0.05]), lado, celulas=4.0)
    # pintas de luz no abdome
    for i in range(5):
        for sx in (-1, 1):
            b.em("quadril" if i < 3 else "cauda0").esfera(L, V(sx * 0.07, 0.06, 0.28 + i * 0.1), 0.014)
    # ---- patas finas recolhidas
    for sx, ln in ((1, "d"), (-1, "e")):
        H, K, A = V(sx * 0.08, -0.08, -0.05), V(sx * 0.2, -0.16, -0.08), V(sx * 0.18, -0.3, 0.02)
        b.osso("coxa_" + ln, "tronco", H)
        b.osso("canela_" + ln, "coxa_" + ln, K)
        b.osso("pe_" + ln, "canela_" + ln, A)
        b.em("coxa_" + ln).cone(PL, H, K, 0.014, 0.011)
        b.em("canela_" + ln).cone(PL, K, A, 0.011, 0.007)
        b.em("pe_" + ln).cone(G, A, A + V(0, -0.05, -0.03), 0.007, 0.002)
    b.caixa = ((-1.4, -0.45, -0.75), (1.4, 0.5, 1.0))
    b.passo = 0.0045
    b.alvos = {P: 5200, PL: 2400, G: 150, L: 150}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  9. OPALINA — sino flutuante translúcido com coração de cristal
# =============================================================================
N_ABA = 12
N_TENT = 6


def opalina():
    b = Bicho("opalina", ["pele", "bolha", "placa", "garra", "luz"], suave=0.12)
    P, BO, PL, G, L = "pele", "bolha", "placa", "garra", "luz"
    rng = np.random.default_rng(55)
    R0, Y0, Y1 = 1.55, 1.7, 3.55          # raio da borda, altura da borda e do topo
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 2.2, 0))
    b.osso("tronco", "quadril", (0, 2.5, 0))
    b.osso("barriga", "tronco", (0, 2.9, 0))
    b.osso("cabeca", "tronco", (0, 1.9, -1.3))
    abas = []
    for i in range(N_ABA):
        a = 2 * math.pi * i / N_ABA
        abas.append(b.osso("aba%d" % i, "tronco", (math.sin(a) * R0, Y0, -math.cos(a) * R0)))
    # ---- sino: casca fina (elipsoide oca, aberta embaixo) com gomos
    m = b.em("barriga")
    m.elipsoide(BO, (0, Y0, 0), (R0 * 1.02, Y1 - Y0, R0 * 1.02), op=TEMP_INICIO)
    m.elipsoide(BO, (0, Y0 - 0.02, 0), (R0 * 0.95, Y1 - Y0 - 0.09, R0 * 0.95), op=TEMP_SUBTRAIR)
    m.plano(BO, V(0, -1, 0), V(0, Y0, 0), op=TEMP_INTERSECTAR)
    m.gravar(BO, 0.02)
    for i in range(16):       # nervuras meridianas em relevo (gomos)
        a = 2 * math.pi * (i + 0.5) / 16
        d = V(math.sin(a), 0, -math.cos(a))
        pts = []
        for k in range(8):
            el = math.radians(4 + k * 11.5)
            pts.append(V(0, Y0, 0) + d * R0 * 1.02 * math.cos(el) + V(0, (Y1 - Y0) * 1.0 * math.sin(el), 0))
        for k in range(7):
            o = "barriga" if k >= 2 else "aba%d" % int(round((i + 0.5) * N_ABA / 16) % N_ABA)
            b.em(o).cone(BO, pts[k], pts[k + 1], 0.035, 0.03 if k < 6 else 0.015, k=0.02)
    fc = Facetas()
    cristal(fc, V(0, Y1 - 0.05, 0), V(0, 1, 0), 0.7, 0.12, rng, lados=6, ponta=2.6, enterrar=0.2)
    malha_rigida(b, "cristal", fc, "barriga", 1.0)
    # canais luminosos por dentro (raios do topo até a borda)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = V(math.sin(a), 0, -math.cos(a))
        pts = []
        for k in range(7):
            el = math.radians(85 - k * 13)
            pts.append(V(0, Y0, 0) + d * R0 * 0.9 * math.cos(el) + V(0, (Y1 - Y0 - 0.12) * math.sin(el), 0))
        for k in range(6):
            o = "barriga" if k < 3 else "aba%d" % int(round(i * N_ABA / 8) % N_ABA)
            b.em(o).cone(L, pts[k], pts[k + 1], 0.02, 0.02)
    # ---- borda: anel carnudo (um pedaço por osso da aba) e saia ondulante
    for i in range(N_ABA):
        a0 = 2 * math.pi * (i - 0.5) / N_ABA
        a1 = 2 * math.pi * (i + 0.5) / N_ABA
        for k in range(3):
            t0, t1 = a0 + (a1 - a0) * k / 3, a0 + (a1 - a0) * (k + 1) / 3
            p0 = V(math.sin(t0) * R0, Y0 + 0.02, -math.cos(t0) * R0)
            p1 = V(math.sin(t1) * R0, Y0 + 0.02, -math.cos(t1) * R0)
            b.em("aba%d" % i).cone(P, p0, p1, 0.07, 0.07, k=0.02)
        b.em("aba%d" % i).esfera(L, V(math.sin(a0) * R0 * 1.035, Y0 - 0.03, -math.cos(a0) * R0 * 1.035), 0.03)
    nb = N_ABA * 6
    bases, topos = [], []
    for j in range(nb + 1):
        a = 2 * math.pi * j / nb
        d = V(math.sin(a), 0, -math.cos(a))
        ond = math.sin(a * 6) * 0.08
        bases.append(V(0, Y0 + 0.0, 0) + d * (R0 + 0.04))
        topos.append(V(0, Y0 - 0.12 + ond, 0) + d * (R0 + 0.55))
    b.direta("membrana", lamina_membrana(bases, topos, n_v=4, raio_uv=float(N_ABA * 2), ao_base=0.7), pesos_de=P)
    # ---- coração de cristal pendurado no meio do sino
    fc = Facetas()
    tip, _ = cristal(fc, V(0, 3.3, 0), V(0, -1, 0), 1.25, 0.22, rng, lados=6, ponta=2.2, irreg=0.12, enterrar=0.05)
    for k in range(6):
        a = 2 * math.pi * k / 6 + 0.3
        cristal(fc, V(0, 2.55, 0) + V(math.sin(a), 0, math.cos(a)) * 0.12, nz(V(math.sin(a), -0.9, math.cos(a))), 0.45, 0.07, rng, lados=6, ponta=2.0)
    malha_rigida(b, "cristal", fc, "tronco", 0.0)
    b.em("tronco").elipsoide(P, (0, 3.34, 0), (0.42, 0.14, 0.42), k=0.05)                 # base do coração (presa no topo)
    b.em("tronco").cone(P, (0, 3.2, 0), (0, 1.55, 0), 0.1, 0.04, k=0.05)                 # manúbrio
    # ---- tentáculos com contas de cristal
    tents = []
    for i in range(N_TENT):
        a = 2 * math.pi * (i + 0.5) / N_TENT
        d = V(math.sin(a), 0, -math.cos(a))
        r0 = R0 * 0.72
        pts = [V(0, Y0 + 0.05, 0) + d * r0 - V(0, 0.35 * k, 0) * 2.0 + d * 0.06 * k for k in range(4)]
        nomes = b.cadeia("tent%d_" % i, "tronco", pts)
        ponta = pts[-1] + V(0, -0.8, 0) + d * 0.05
        cv = catmull(pts + [ponta], 16)
        rv = [interp(t, [0, 1.0], [0.06, 0.012]) for t in np.linspace(0, 1, 16)]
        tubo_cadeia(b, P, cv, rv, nomes, k=0.02, k_junta=0.005)
        for k in range(4):
            fc = Facetas()
            q = cv[3 + k * 3]
            cristal(fc, q + d * 0.02, nz(d + V(0, -0.4, 0)), 0.16 - 0.02 * k, 0.04 - 0.005 * k, rng, lados=5, ponta=1.6, enterrar=0.4)
            cristal(fc, q - d * 0.02, nz(-d + V(0, -0.4, 0)), 0.12 - 0.02 * k, 0.03 - 0.004 * k, rng, lados=5, ponta=1.6, enterrar=0.4)
            o = nomes[osso_na_cadeia(q, [b.p(x) for x in nomes])]
            malha_rigida(b, "cristal", fc, o, 1.0)
        tents.append(nomes)
    # ---- dois olhos em pedúnculos na frente da borda
    for sx, ln in ((1, "d"), (-1, "e")):
        base = V(sx * 0.45, Y0 + 0.02, -R0 * 0.93)
        olho_p = base + V(sx * 0.12, -0.25, -0.18)
        b.osso("ped_" + ln, "tronco", base)
        b.em("ped_" + ln).cone(P, base, olho_p, 0.06, 0.04, k=0.02)
        b.em("ped_" + ln).esfera(P, olho_p, 0.085, k=0.03)
        olho_completo(b, ln, "ped_" + ln, olho_p + V(0, -0.01, -0.02), 0.075, V(sx * 0.3, -0.4, -0.85), abertura=58, recuo=20,
                      esp_palp=0.2, osso_pai="ped_" + ln)
    b.rigidez.update({"aba%d" % i: 0.7 for i in range(N_ABA)})
    b.caixa = ((-2.3, -2.3, -2.3), (2.3, 4.45, 2.3))
    b.passo = 0.014
    b.alvos = {P: 6000, BO: 6500, PL: 100, G: 100, L: 500}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  10. CARRILHÃO — colosso que canta (tubos de órgão de cristal no lombo)
# =============================================================================
def carrilhao():
    b = Bicho("carrilhao", ["pele", "placa", "garra", "crosta", "luz"], suave=0.8)
    P, PL, G, CR, L = "pele", "placa", "garra", "crosta", "luz"
    rng = np.random.default_rng(101)
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 18.5, 5.5))
    b.osso("tronco", "quadril", (0, 19.5, 0.0))
    b.osso("ombro", "tronco", (0, 20.5, -5.5))
    b.osso("barriga", "tronco", (0, 17.6, 0.0))
    cad_p = b.cadeia("pescoco", "ombro", [V(0, 23.5, -8.5), V(0, 28.0, -11.6), V(0, 32.3, -12.4), V(0, 35.6, -12.0)])
    b.osso("cabeca", "pescoco3", (0, 38.2, -13.8))
    b.osso("mandibula", "cabeca", (0, 37.6, -15.0))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 18.5, 10.0), V(0, 17.5, 14.0), V(0, 16.0, 17.5)])
    cad3 = ["ombro", "tronco", "quadril"]
    cab3 = [b.p(x) for x in cad3]
    # ---- corpo curto e fundo (barriga a 15 m), pele de crosta mineral nas costas
    b.em("tronco").elipsoide(P, (0, 19.8, 0.0), (5.2, 4.4, 7.4))
    b.em("ombro").elipsoide(P, (0, 21.0, -5.2), (4.6, 4.6, 4.2), k=1.6)
    b.em("quadril").elipsoide(P, (0, 19.4, 5.6), (4.4, 4.0, 4.0), k=1.6)
    b.em("barriga").elipsoide(P, (0, 17.4, 0.0), (4.2, 2.3, 6.2), k=1.4)
    b.em("tronco").elipsoide(CR, (0, 23.0, 0.0), (4.6, 2.2, 8.0), k=1.0)
    b.em("tronco").ruido(CR, (0, 23, 0), 0.25, 0.6, oitavas=4, semente=3, cristas=0.5, raio_bbox=14.0)
    for i in range(10):       # pregas do flanco
        z = -7.0 + i * 1.5
        for sx in (-1, 1):
            q, nn = projetar(b.m, P, [V(sx * 7.0, 19.0, z)])
            if na_pele(b.m, P, q[0], tol=0.08):
                o = cad3[osso_na_cadeia(q[0], cab3)]
                b.em(o).elipsoide(P, q[0], (0.2, 2.4, 0.25), rot=base_y(V(0, 1, 0.15), V(1, 0, 0)), k=0.2, op=SUBTRAIR)
    # ---- tubos de órgão de cristal em leque no lombo (canta pelas bocas)
    por_osso = {}
    fila = [(-6.0, 5), (-3.6, 6), (-1.2, 7), (1.2, 7), (3.6, 6), (6.0, 4)]
    for z, n_t in fila:
        for k in range(n_t):
            x = (k - (n_t - 1) / 2) * 1.05
            q, nn = projetar(b.m, CR, [V(x, 26.0, z)])
            alt = (3.0 + 6.5 * math.exp(-((z + 1.0) / 5.0) ** 2)) * (1.0 - 0.35 * abs(x) / 4.0) * rng.uniform(0.85, 1.1)
            d = nz(V(x * 0.06, 1.0, 0.12))
            o = cad3[osso_na_cadeia(q[0], cab3)]
            fc = por_osso.setdefault(o, Facetas())
            tubo_hex(fc, q[0], d, alt, 0.42 + 0.08 * rng.uniform(), 0.07, rng, bisel=0.9, enterrar=0.25)
    for o, fc in por_osso.items():
        malha_rigida(b, "cristal", fc, o, 1.0)
    drusas = Facetas()
    for i in range(18):          # drusas soltas entre os tubos e nos ombros
        p = V(rng.uniform(-4.0, 4.0), 26.0, rng.uniform(-8.0, 7.5))
        q, nn = projetar(b.m, CR, [p])
        aglomerado(drusas, q[0] - nn[0] * 0.1, nn[0], rng, 4, rng.uniform(0.8, 1.6), 0.14, abre=40)
    malha_rigida(b, "cristal", drusas, "tronco", 0.0)
    # ---- pescoço longo em arco (cisne), papo luminoso que ressoa
    curva = catmull([V(0, 21.5, -6.8), V(0, 23.5, -8.5), V(0, 28.0, -11.6), V(0, 32.3, -12.4), V(0, 35.6, -12.0), V(0, 38.2, -13.8)], 18)
    raios = [interp(t, [0, 0.3, 1.0], [3.5, 2.1, 1.35]) for t in np.linspace(0, 1, 18)]
    cad_pc = ["ombro"] + cad_p + ["cabeca"]
    tubo_cadeia(b, P, curva, raios, cad_pc, k=0.8, k_junta=0.2)
    for i in range(2, 16):           # pregas só na garganta e músculos ao longo
        d = nz(curva[i + 1] - curva[i - 1])
        frente_n = nz(np.cross(V(1, 0, 0), d))
        if frente_n[2] > 0:
            frente_n = -frente_n
        o = cad_pc[osso_na_cadeia(curva[i], [b.p(x) for x in cad_pc])]
        b.em(o).elipsoide(P, curva[i] + frente_n * raios[i] * 0.97, (raios[i] * 0.55, 0.06, 0.08), rot=base_y(d, V(1, 0, 0)), k=0.05, op=SUBTRAIR)
        for sx in (-1, 1):
            b.em(o).elipsoide(P, curva[i] + V(sx * raios[i] * 0.55, 0, 0) - frente_n * raios[i] * 0.2, (0.3, 0.6, 0.3), rot=base_y(d), k=0.4)
    b.em("pescoco0").elipsoide(L, (0, 23.0, -10.4), (1.6, 2.2, 1.4), k=0.5)            # papo (saco vocal)
    for k in range(6):            # cristas de cristal pela nuca
        t = 0.2 + k * 0.13
        i = int(t * 17)
        d = nz(curva[i + 1] - curva[i - 1])
        cima_n = nz(np.cross(d, V(1, 0, 0))) * -1.0
        if cima_n[1] < 0:
            cima_n = -cima_n
        q = curva[i] + cima_n * raios[i] * 0.85
        o = cad_pc[osso_na_cadeia(q, [b.p(x) for x in cad_pc])]
        fc = Facetas()
        cristal(fc, q, nz(cima_n + d * 0.8), 1.6 - 0.15 * k, 0.32 - 0.03 * k, rng, lados=4, ponta=2.5, achatar=0.4, ref=V(1, 0, 0))
        malha_rigida(b, "cristal", fc, o, 1.0)
    # ---- cabeça comprida de bico rombudo
    m = b.em("cabeca")
    m.elipsoide(P, (0, 38.5, -14.3), (1.55, 1.35, 1.9), k=0.3)
    m.elipsoide(P, (0, 38.0, -16.6), (1.0, 0.75, 2.0), k=0.5)
    m.cone(PL, (0, 38.15, -17.6), (0, 37.5, -19.6), 0.62, 0.14, k=0.35)
    for sx in (-1, 1):
        m.elipsoide(P, (sx * 0.95, 39.15, -15.0), (0.55, 0.32, 0.9), k=0.2)
        m.esfera(L, (sx * 1.2, 38.1, -14.3), 0.15)
        m.esfera(L, (sx * 1.1, 37.8, -13.85), 0.11)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 37.35, -16.6), (0.75, 0.42, 1.8), k=0.2)
    m.cone(PL, (0, 37.4, -18.2), (0, 37.45, -19.3), 0.4, 0.1, k=0.2)
    Rb = base_y(V(0, 1, 0.2), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 37.72, -16.9), (0.75, 0.05, 1.9), rot=Rb, op=SUBTRAIR, k=0.05)
    b.boca.append((V(0, 37.72, -16.9), (0.8, 0.1, 2.0), Rb))
    for sx, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(sx * 1.12, 38.8, -15.3), 0.32, V(sx * 0.8, 0.05, -0.6), abertura=52, recuo=26, esp_palp=0.2)
    coroa = Facetas()
    for k in range(5):
        a = math.radians(-36 + k * 18)
        cristal(coroa, V(math.sin(a) * 0.5, 39.3, -13.8), nz(V(math.sin(a) * 0.6, 1.0, 0.9)), 2.2 - 0.3 * abs(k - 2), 0.22, rng, lados=6, ponta=2.4)
    malha_rigida(b, "cristal", coroa, "cabeca", 1.0)
    # ---- cauda caída
    cc = catmull([V(0, 19.0, 8.0), V(0, 18.5, 10.0), V(0, 17.5, 14.0), V(0, 16.0, 17.5), V(0, 15.0, 19.5)], 12)
    rc = [interp(t, [0, 1.0], [2.6, 0.4]) for t in np.linspace(0, 1, 12)]
    tubo_cadeia(b, P, cc, rc, ["quadril"] + cad_cauda, k=0.8, k_junta=0.2)
    fc = Facetas()
    for k in range(5):
        q = cc[4 + k]
        cristal(fc, q + V(0, rc[4 + k] * 0.8, 0), V(0, 1, 0.4), 1.5 - 0.2 * k, 0.22 - 0.03 * k, rng, lados=5, ponta=2.5)
    malha_rigida(b, "cristal", fc, "cauda1", 0.0)
    # ---- quatro pernas altas de pernalta (a nave passa por baixo)
    for sx, ln in ((1, "d"), (-1, "e")):
        for par, pai, H, K, A in (("f", "ombro", V(sx * 4.4, 18.5, -5.4), V(sx * 8.6, 9.6, -6.4), V(sx * 10.6, 1.4, -6.0)),
                                  ("t", "quadril", V(sx * 4.2, 17.6, 5.6), V(sx * 8.4, 9.8, 4.0), V(sx * 10.6, 1.4, 6.0))):
            b.osso("coxa_" + par + ln, pai, H)
            b.osso("canela_" + par + ln, "coxa_" + par + ln, K)
            b.osso("pe_" + par + ln, "canela_" + par + ln, A)
            m = b.em("coxa_" + par + ln)
            m.elipsoide(P, H * 0.6 + K * 0.4, (2.0, 3.6, 2.1), rot=base_y(nz(K - H)), k=0.8)
            m.cone(P, H, K, 1.7, 1.2, k=0.5)
            m = b.em("canela_" + par + ln)
            m.esfera(P, K, 1.4, k=0.3)
            m.cone(P, K, A, 1.15, 0.95, k=0.3)
            for k in range(5):
                t = 0.2 + k * 0.14
                sulco_anel(m, P, K * (1 - t) + A * t, nz(A - K), 1.07 - 0.03 * k, 0.05)
            fc = Facetas()
            aglomerado(fc, K + V(sx * 1.0, 0.3, -0.5 if par == "f" else 0.5), V(sx, 0.6, 0), rng, 5, 1.8, 0.22, abre=45)
            malha_rigida(b, "cristal", fc, "canela_" + par + ln, 0.0)
            b.em("canela_" + par + ln).elipsoide(CR, K + V(sx * 0.9, 0.3, 0), (1.0, 0.9, 1.0), k=0.4)
            pe_colunar(b, "pe_" + par + ln, V(sx * 10.6, 0.0, A[2]), 1.4, V(0, 0, -1), n_dedos=3, abre=80, alt=0.9, unha=0.25)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-12.6, -0.3, -20.6), (12.6, 45.5, 20.5))
    b.passo = 0.15
    b.alvos = {P: 20000, PL: 600, G: 800, CR: 6000, L: 600}
    b.duros = {PL: 34, G: 34, CR: 40}
    return b


# =============================================================================
#  Tabela e exportação
# =============================================================================
ESPECIES = {
    "andejo": andejo,
    "broquel": broquel,
    "sulcador": sulcador,
    "girandola": girandola,
    "duneiro": duneiro,
    "drusa": drusa,
    "talhador": talhador,
    "prismela": prismela,
    "opalina": opalina,
    "carrilhao": carrilhao,
}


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
    if so and "--sem_glb" in sys.argv:
        return
    os.makedirs(fs.CACHE, exist_ok=True)
    tmp = os.path.join(fs.CACHE, "_saida_tmp.glb")
    fs.exportar_glb(todas, tmp)
    os.replace(tmp, saida)
    print("TOTAL %d triângulos, %.0fs -> %s" % (sum(sum(len(s["f"]) for s in d[1].values()) for d in todas.values()),
                                                time.time() - t0, saida))


if __name__ == "__main__":
    main()

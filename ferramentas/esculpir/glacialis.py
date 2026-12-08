"""
GALÁXIA X — GLACIALIS: o Planeta de Gelo e o Corredor Gelado.

Gera res://modelos3d/glacialis.glb, lido por ModelosGlacialis
(scripts/modelos_glacialis.gd). Cada nó do .glb se chama "<peça>__<campo>"
e já está nas coordenadas locais do pivô da peça (frente = -Z, cima = +Y).

  Cenário (MultiMesh, raio ~1 salvo indicação)
    bloco0..2     seracs / blocos de gelo partido (facetas, conchas)
    cristal0..1   drusas de cristais de gelo hexagonais
    pingente0..1  cachos de estalactites de gelo (pendem de y=0 até y=-1)
    cachoeira     cachoeira congelada gigante (40 m)
    coluna        coluna de gelo do chão ao teto da caverna (36 m)
    arco          ponte natural de gelo atravessando o cânion (90 m)
    ruina         torre de perfuração da Legião presa no gelo (24 m)
    prisao        bloco de gelo com três Glaciais congelados + garras
    corrente      corrente da prisão (20 m para cima)
  Inimigos
    morcego_*     morcego de cristal (corpo + asas)
    serpe_*       serpente de gelo kamikaze (cabeça + 3 gomos)
    golem_*       andador de gelo e rocha (quadril, torso, coxa, canela)
    torre_*       agulha de cristal que dispara (base + cabeça)
    estilhaco     mina de estilhaços de gelo
    cometa0..2    núcleos de cometa (sujos de rocha)
  Chefes
    borea_*       BÓREA, A SERPENTE DO INVERNO (cabeça, mandíbula, gomos 0..3,
                  cauda, asas, cristais-ponto-fraco e núcleo da Legião)
    fortaleza_*   COMETA-FORTALEZA (núcleo escavado, torre de canhão, reator)
  Guerra
    destroco_*    destroços congelados de naves abatidas (casco, caça)

Tudo é de faces planas e arestas vivas: cortes e uniões secas, poliedros,
prismas e lâminas; a malha sai por DUAL CONTOURING (dc.py), que põe o
vértice sobre a quina real em vez de chanfrá-la como o marching cubes.

Uso:  python glacialis.py [--rapido] [--so=bloco0,cachoeira,...] [--saida=x.glb]
Sem --so refaz o que não estiver no cache (_cache_glacialis/<peça>.npz);
--so=... força refazer as peças indicadas; --tudo refaz tudo.
No fim cada peça é reduzida ao ORÇAMENTO de triângulos (--sem_orcamento desliga).
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
RAPIDO = "--rapido" in sys.argv
CACHE = os.path.join(AQUI, "_cache_glacialis", "rapido" if RAPIDO else "final")
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_glacialis", "numba"))
os.environ.setdefault("NUMBA_NUM_THREADS", "2")

import numpy as np  # noqa: E402
from numba import njit, prange  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import (Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, UNIR, TEMP_INICIO,  # noqa: E402,F401
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR)
import mar  # noqa: E402  (ruídos, relevo de rocha e malhador estendido)
from mar import perlin, fbm, cristas, voronoi, voronoi_c, _suave, _hf, _hash, relevo_rocha  # noqa: E402,F401
from mar import poliedro, nuvem, lascar, gradiente, girar_aleatorio, unit, catmull  # noqa: E402,F401

FATOR = 1.6 if RAPIDO else 1.0
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "glacialis.glb")


def tri(n):
    return int(n / (FATOR * FATOR)) if RAPIDO else int(n)


def nz(v):
    return unit(v)


def perp(a, b):
    """Direção perpendicular a 'a' (preferindo cross(a, b))."""
    c = np.cross(nz(a), np.asarray(b, float))
    if np.linalg.norm(c) < 1e-3:
        c = np.cross(nz(a), (1.0, 0.0, 0.0))
        if np.linalg.norm(c) < 1e-3:
            c = np.cross(nz(a), (0.0, 0.0, 1.0))
    return nz(c)


# =============================================================================
#  Relevo de gelo (numba): conchas de degelo (as "covinhas" das cavernas de
#  gelo), facetas de fratura, estrias de escorrimento e ondulação fina.
# =============================================================================
PAR_GELO = ["cx", "cy", "cz", "amp", "freq", "oit", "sem", "conchas", "conchas_freq", "conchas_esticar",
            "faceta", "faceta_freq", "escorrer", "escorrer_freq", "fendas", "fendas_freq", "fendas_larg",
            "aneis", "aneis_freq", "eixo_aneis"]


# =============================================================================
#  Avaliador do SDF com descarte de grupos: quando o ponto está longe da
#  esfera que abre um grupo temporário (TEMP_INICIO), os planos que recortam
#  esse grupo (TEMP_INTERSECTAR/TEMP_SUBTRAIR) nem são avaliados — o grupo só
#  pode ficar mais longe, então a distância da esfera já basta. Peças feitas
#  de centenas de prismas e pingentes (cachoeira, colunas) ficam muitas vezes
#  mais rápidas. Mesmo resultado perto da superfície que o sdf._avaliar.
# =============================================================================
@njit(cache=True, fastmath=True)
def _avaliar_r(x, y, z, tipo, op, campo, k, c, rot, par, raio, nf, saida):
    for f in range(nf):
        saida[f] = 1e9
    temp = 1e9
    pular = False
    for i in range(tipo.shape[0]):
        o = op[i]
        if pular and (o == sdf.TEMP_INTERSECTAR or o == sdf.TEMP_SUBTRAIR):
            continue
        dx = x - c[i, 0]
        dy = y - c[i, 1]
        dz = z - c[i, 2]
        rb = raio[i]
        if rb < 1e8:
            dist2 = dx * dx + dy * dy + dz * dz
            lim = rb + 0.5
            if dist2 > lim * lim:
                if o == sdf.UNIR or o == sdf.TEMP_UNIR or o == sdf.SUBTRAIR or o == sdf.TEMP_SUBTRAIR or o == sdf.DESLOCAR:
                    continue
                if o == sdf.TEMP_INICIO:
                    temp = math.sqrt(dist2) - rb
                    pular = True
                    continue
        qx = rot[i, 0, 0] * dx + rot[i, 0, 1] * dy + rot[i, 0, 2] * dz
        qy = rot[i, 1, 0] * dx + rot[i, 1, 1] * dy + rot[i, 1, 2] * dz
        qz = rot[i, 2, 0] * dx + rot[i, 2, 1] * dy + rot[i, 2, 2] * dz
        d = sdf._prim(tipo[i], qx, qy, qz, par[i])
        f = campo[i]
        if o == sdf.UNIR:
            saida[f] = sdf._smin(saida[f], d, k[i])
        elif o == sdf.SUBTRAIR:
            saida[f] = sdf._smax(saida[f], -d, k[i])
        elif o == sdf.INTERSECTAR:
            saida[f] = sdf._smax(saida[f], d, k[i])
        elif o == sdf.TEMP_INICIO:
            temp = d
            pular = False
        elif o == sdf.TEMP_INTERSECTAR:
            temp = sdf._smax(temp, d, k[i])
        elif o == sdf.TEMP_SUBTRAIR:
            temp = sdf._smax(temp, -d, k[i])
        elif o == sdf.TEMP_UNIR:
            temp = sdf._smin(temp, d, k[i])
        elif o == sdf.DESLOCAR:
            lim2 = par[i, 11] if par[i, 11] > 0.0 else 0.6
            if abs(saida[f]) < lim2:
                saida[f] = saida[f] + d
        elif o == sdf.TEMP_GRAVAR:
            saida[f] = sdf._smin(saida[f], temp, k[i])
            temp = 1e9
            pular = False


@njit(parallel=True, cache=True)
def _grade_r(origem, passo, nx, ny, nz, bloco, banda, tipo, op, campo, k, c, rot, par, raio, nf):
    vol = np.empty((nf, nx, ny, nz), np.float32)
    cx = (nx - 1) // bloco + 2
    cy = (ny - 1) // bloco + 2
    cz = (nz - 1) // bloco + 2
    grosso = np.empty((nf, cx, cy, cz), np.float64)
    tot = cx * cy * cz
    for idx in prange(tot):
        i = idx // (cy * cz)
        j = (idx // cz) % cy
        l = idx % cz
        tmp = np.empty(nf)
        _avaliar_r(origem[0] + i * bloco * passo, origem[1] + j * bloco * passo, origem[2] + l * bloco * passo,
                   tipo, op, campo, k, c, rot, par, raio, nf, tmp)
        for f in range(nf):
            grosso[f, i, j, l] = tmp[f]
    diag = bloco * passo * 1.7320508 * banda
    ncel = (cx - 1) * (cy - 1) * (cz - 1)
    for idx in prange(ncel):
        i = idx // ((cy - 1) * (cz - 1))
        j = (idx // (cz - 1)) % (cy - 1)
        l = idx % (cz - 1)
        precisa = False
        for f in range(nf):
            for a in range(2):
                for b in range(2):
                    for e in range(2):
                        if abs(grosso[f, i + a, j + b, l + e]) < diag:
                            precisa = True
        tmp = np.empty(nf)
        for a in range(bloco):
            gx = i * bloco + a
            if gx >= nx:
                break
            for b in range(bloco):
                gy = j * bloco + b
                if gy >= ny:
                    break
                for e in range(bloco):
                    gz = l * bloco + e
                    if gz >= nz:
                        break
                    if precisa:
                        _avaliar_r(origem[0] + gx * passo, origem[1] + gy * passo, origem[2] + gz * passo,
                                   tipo, op, campo, k, c, rot, par, raio, nf, tmp)
                        for f in range(nf):
                            vol[f, gx, gy, gz] = tmp[f]
                    else:
                        u = a / bloco
                        v = b / bloco
                        w = e / bloco
                        for f in range(nf):
                            c00 = grosso[f, i, j, l] * (1 - u) + grosso[f, i + 1, j, l] * u
                            c01 = grosso[f, i, j, l + 1] * (1 - u) + grosso[f, i + 1, j, l + 1] * u
                            c10 = grosso[f, i, j + 1, l] * (1 - u) + grosso[f, i + 1, j + 1, l] * u
                            c11 = grosso[f, i, j + 1, l + 1] * (1 - u) + grosso[f, i + 1, j + 1, l + 1] * u
                            c0 = c00 * (1 - v) + c10 * v
                            c1 = c01 * (1 - v) + c11 * v
                            vol[f, gx, gy, gz] = c0 * (1 - w) + c1 * w
    return vol


@njit(parallel=True, cache=True)
def _pontos_r(pts, tipo, op, campo, k, c, rot, par, raio, nf):
    n = pts.shape[0]
    out = np.empty((n, nf), np.float64)
    for i in prange(n):
        tmp = np.empty(nf)
        _avaliar_r(pts[i, 0], pts[i, 1], pts[i, 2], tipo, op, campo, k, c, rot, par, raio, nf, tmp)
        for f in range(nf):
            out[i, f] = tmp[f]
    return out


def avaliar_pontos(modelo, pts):
    return _pontos_r(np.ascontiguousarray(pts, np.float64), *modelo.arrays(), len(modelo.campos))


def campo_total(modelo, extra):
    """Avalia todos os campos (com os relevos) em pontos (N, 3)."""
    arr = modelo.arrays()
    nf = len(modelo.campos)

    def f(pts):
        pts = np.ascontiguousarray(pts, np.float64)
        d = _pontos_r(pts, *arr, nf)
        for fi, nome in enumerate(modelo.campos):
            if nome in extra:
                fn, lim = extra[nome]
                col = d[:, fi]
                sel = np.ones(len(col), bool) if lim is None else np.abs(col) < lim
                if sel.any():
                    col[sel] = fn(np.ascontiguousarray(pts[sel]), np.ascontiguousarray(col[sel]))
                d[:, fi] = col
        return d
    return f


# lascar/alcance/gradiente de mar.py usam o avaliador antigo: aqui usam o rápido
sdf_avaliar_antigo = sdf.avaliar_pontos


def alcance(modelo, campo, origem, direcao, tmax=3.0, n=600):
    """Distância da origem até a superfície do campo ao longo de uma direção."""
    fi = modelo.campos.index(campo)
    t = np.linspace(0, tmax, n)
    pts = np.asarray(origem, float)[None] + t[:, None] * unit(direcao)[None]
    d = avaliar_pontos(modelo, pts)[:, fi]
    fora = np.nonzero(d > 0)[0]
    return t[fora[0]] if len(fora) else tmax


def par_gelo(**kw):
    p = np.zeros(len(PAR_GELO))
    pad = dict(amp=0.02, freq=3.0, oit=3, sem=1, conchas=0.0, conchas_freq=2.0, conchas_esticar=1.0,
               faceta=0.0, faceta_freq=2.0, escorrer=0.0, escorrer_freq=2.0, fendas=0.0, fendas_freq=1.0,
               fendas_larg=0.02, aneis=0.0, aneis_freq=6.0, eixo_aneis=1.0)
    pad.update(kw)
    for i, k in enumerate(PAR_GELO):
        if k in pad:
            p[i] = pad[k]
    return p


@njit(parallel=True, fastmath=True, cache=True)
def _k_gelo(pts, d, p):
    n = pts.shape[0]
    out = np.empty(n)
    amp, fr, oit, sem = p[3], p[4], int(p[5]), int(p[6])
    for i in prange(n):
        x = pts[i, 0] - p[0]
        y = pts[i, 1] - p[1]
        z = pts[i, 2] - p[2]
        disp = -fbm(x * fr, y * fr, z * fr, oit, sem) * amp
        # conchas: cada célula de Voronoi vira uma covinha côncava com crista
        # viva na borda (gelo derretido por correntes de ar)
        if p[7] > 0.0:
            cf = p[8]
            es = p[9]
            f1, f2, hc = voronoi(x * cf, y * cf / es, z * cf, sem + 5)
            e = 2.0 * f1 / (f1 + f2 + 1e-9)
            disp += p[7] * (1.0 - e * e) * (0.7 + 0.3 * _hf(hc, 2))
        # facetas planas (gelo partido)
        if p[10] > 0.0:
            ff = p[11]
            g1, g2, hf_, ccx, ccy, ccz = voronoi_c(x * ff, y * ff, z * ff, sem + 41)
            tx = _hf(hf_, 4) - 0.5
            ty = _hf(hf_, 5) - 0.5
            tz = _hf(hf_, 6) - 0.5
            tn = math.sqrt(tx * tx + ty * ty + tz * tz) + 1e-9
            rampa = ((x * ff - ccx) * tx + (y * ff - ccy) * ty + (z * ff - ccz) * tz) / tn
            disp += p[10] * (rampa + 0.5 * _hf(hf_, 7))
        # estrias verticais de escorrimento (gelo que escorreu e congelou)
        if p[12] > 0.0:
            ef = p[13]
            s = perlin(x * ef, y * ef * 0.12, z * ef, sem + 61)
            s2 = perlin(x * ef * 2.3, y * ef * 0.25, z * ef * 2.3, sem + 62)
            disp += p[12] * (s + 0.4 * s2)
        # fendas finas (rachaduras)
        if p[14] > 0.0:
            ff = p[15]
            f1, f2, hc = voronoi(x * ff, y * ff, z * ff, sem + 71)
            borda = (f2 - f1) * 0.5 / ff
            k = 1.0 - _suave(0.0, p[16], borda)
            vis = _suave(-0.2, 0.3, perlin(x * ff * 0.6, y * ff * 0.6, z * ff * 0.6, sem + 73))
            disp += p[14] * k * k * vis
        # anéis de crescimento (estalactites onduladas)
        if p[17] > 0.0:
            eixo = y if p[19] > 0.5 else z
            disp += p[17] * (0.5 + 0.5 * math.sin(eixo * p[18] + perlin(x * 2.0, y * 0.5, z * 2.0, sem + 81) * 1.5))
        out[i] = d[i] + disp
    return out


def relevo_gelo(**kw):
    p = par_gelo(**kw)
    return lambda pts, d: _k_gelo(pts, d, p)


# =============================================================================
#  Formas auxiliares — tudo de faces planas e arestas vivas: o gelo daqui é
#  partido, lascado e cristalino; nada de bolhas infladas.
# =============================================================================
def base_ortonormal(e):
    e = nz(e)
    a = np.array([1.0, 0, 0]) if abs(e[0]) < 0.9 else np.array([0, 0, 1.0])
    u = nz(np.cross(e, a))
    v = np.cross(e, u)
    return u, v


def lanca(m, campo, base, eixo, r, comp, lados=6, ponta=None, gira=0.0, bisel=0.004, irreg=0.12,
          enterrar=0.3, k=0.0, torto=0.0, sem=0):
    """Prisma de N faces com ponta piramidal (cristal, pingente, espinho):
    interseção de planos, faces planas e arestas vivas. ponta=0 deixa a
    ponta reta (prisma de topo plano)."""
    e = nz(eixo)
    u, v = base_ortonormal(e)
    base = np.asarray(base, float)
    rng = np.random.default_rng(sem)
    ponta = r * 1.6 if ponta is None else ponta
    topo = base + e * comp + (u * rng.uniform(-1, 1) + v * rng.uniform(-1, 1)) * torto * r
    c = base + e * (comp * 0.5)
    m.esfera(campo, c, comp * 0.5 + r * 2.0 + enterrar, op=TEMP_INICIO)
    for j in range(lados):
        a = gira + (j + rng.uniform(-0.12, 0.12)) * math.tau / lados
        n = u * math.cos(a) + v * math.sin(a)
        rr = r * (1.0 + rng.uniform(-irreg, irreg))
        m.plano(campo, n, base + n * rr, k=bisel, op=TEMP_INTERSECTAR)
        phi = math.atan2(ponta * rng.uniform(0.85, 1.15), r)
        nt = nz(n * math.sin(phi) + e * math.cos(phi))
        m.plano(campo, nt, topo, k=bisel, op=TEMP_INTERSECTAR)
    m.plano(campo, -e, base - e * enterrar, op=TEMP_INTERSECTAR)
    return m.gravar(campo, k)


def cristal_hex(m, campo, base, eixo, r, comp, ponta=None, k=0.0, gira=0.0, bisel=0.006, op_unir=True, enterrar=0.3):
    """Cristal hexagonal de gelo (prisma + pirâmide)."""
    return lanca(m, campo, base, eixo, r, comp, lados=6, ponta=ponta, gira=gira, bisel=bisel, irreg=0.1,
                 enterrar=enterrar, k=k, sem=int(abs(gira) * 1000) + int(comp * 977))


def prisma_conico(m, campo, a, b, r0, r1, lados=8, gira=0.0, bisel=0.0, k=0.0, eixo_ref=None):
    """Tronco de prisma de N faces de 'a' (raio r0) até 'b' (raio r1), com
    tampas planas. Casco blindado, gomo de serpente, bocal de motor."""
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    e = b - a
    L = np.linalg.norm(e)
    e = e / L
    if eixo_ref is None:
        u, v = base_ortonormal(e)
    else:
        u = nz(np.asarray(eixo_ref, float) - e * np.dot(eixo_ref, e))
        v = np.cross(e, u)
    m.esfera(campo, (a + b) * 0.5, L * 0.5 + max(r0, r1) * 1.6, op=TEMP_INICIO)
    for j in range(lados):
        ang = gira + j * math.tau / lados
        n = u * math.cos(ang) + v * math.sin(ang)
        nn = nz(n * L - e * (r1 - r0))
        m.plano(campo, nn, a + n * r0, k=bisel, op=TEMP_INTERSECTAR)
    m.plano(campo, -e, a, k=bisel, op=TEMP_INTERSECTAR)
    m.plano(campo, e, b, k=bisel, op=TEMP_INTERSECTAR)
    return m.gravar(campo, k)


def placa(m, campo, c, meia, normal, eixo_x, k=0.0, arred=0.0, op=UNIR):
    """Placa (caixa) com a face larga virada para 'normal'."""
    R = base_y(normal, eixo_x)
    # base_y põe Y na normal: a espessura (meia[2]) vai para Y
    return m.caixa(campo, c, (meia[0], meia[2], meia[1]), arred=arred, k=k, rot=R, op=op)


def pingente(m, campo, topo, comp, r0, rng, lados=None, bisel=None, ramos=0.35, k=0.0):
    """Estalactite facetada: prisma curto de 5–7 faces que afina numa ponta
    longa de pirâmide, às vezes com um espinho secundário colado (degrau de
    crescimento). Pende de 'topo' para baixo."""
    lados = lados or int(rng.integers(5, 8))
    topo = np.asarray(topo, float)
    e = nz(np.array([rng.uniform(-0.07, 0.07), -1.0, rng.uniform(-0.07, 0.07)]))
    b = bisel if bisel is not None else r0 * 0.02
    lanca(m, campo, topo - e * r0 * 0.6, e, r0, comp, lados=lados, ponta=comp * rng.uniform(0.72, 0.95),
          gira=rng.uniform(0, 6.3), bisel=b, irreg=0.22, enterrar=r0 * 0.8, k=k, torto=0.35,
          sem=int(rng.integers(1 << 30)))
    if rng.uniform() < ramos:
        lado = nz(np.cross(e, rng.normal(size=3)))
        t = rng.uniform(0.12, 0.3)
        p = topo + e * comp * t + lado * r0 * 0.5
        c2 = comp * rng.uniform(0.28, 0.5)
        lanca(m, campo, p - e * r0 * 0.3, nz(e + lado * 0.15), r0 * 0.55, c2, lados=lados, ponta=c2 * 0.85,
              gira=rng.uniform(0, 6.3), bisel=b, irreg=0.22, enterrar=r0 * 0.4, k=k, sem=int(rng.integers(1 << 30)))
    return m


def lasca(m, campo, centro, raios, rng, n=18, k=0.006, k_unir=0.0):
    """Bloco de gelo partido: poliedro convexo de faces planas."""
    return poliedro(m, campo, nuvem(n, raios, rng, centro), k=k, k_unir=k_unir)


def degraus(m, campo, centro, raio, n, rng, prof=0.18, y_min=-0.2):
    """Fraturas em degrau: cubos girados que arrancam quinas do bloco,
    deixando cortes retos com arestas vivas."""
    for j in range(n):
        d = rng.normal(size=3)
        d[1] = max(d[1], y_min)
        d = nz(d)
        R = rot_euler(rng.uniform(0, 360), rng.uniform(0, 360), rng.uniform(0, 360))
        s = raio * rng.uniform(0.35, 0.6)
        c = np.asarray(centro, float) + d * (raio * (1.0 - prof * rng.uniform(0.6, 1.3)) + s)
        m.caixa(campo, c, (s, s, s), rot=R, op=SUBTRAIR)


def construir_modelo(r):
    m = r["modelo"]
    a = dict(r)
    a.pop("modelo")
    bmin, bmax, passo, alvos = a.pop("bmin"), a.pop("bmax"), a.pop("passo"), a.pop("alvos")
    return malhar(m, bmin, bmax, passo, alvos, **a)


def malhar(modelo, bmin, bmax, passo, alvos, extra=None, suavizar=None, angulo_duro=None,
           banda=1.25, cores="ao_conv", verbose=True, sombra=None, eps_normal=None):
    """Malhador de arestas vivas: grade SDF (com os relevos extra[campo]) ->
    DUAL CONTOURING (um vértice por célula, sobre a quina real, com o
    gradiente exato do campo) -> redução por erro quadrático -> normais
    separadas por ângulo nas superfícies duras -> oclusão/convexidade nas
    cores. Sem Taubin (no máximo 1 passada na pele)."""
    import trimesh
    import pyfqmr
    from dc import dual_contouring
    extra = extra or {}
    suavizar = suavizar or {}
    angulo_duro = angulo_duro or {}
    bmin = np.array(bmin, float)
    bmax = np.array(bmax, float)
    n = np.ceil((bmax - bmin) / passo).astype(int) + 1
    arr = modelo.arrays()
    t0 = time.time()
    vol = _grade_r(bmin, passo, int(n[0]), int(n[1]), int(n[2]), 4, float(banda), *arr, len(modelo.campos))
    for fi, nome in enumerate(modelo.campos):
        if nome in extra and nome in alvos:
            fn, lim = extra[nome]
            v = vol[fi]
            idx = np.nonzero(np.ones(v.shape, bool) if lim is None else (np.abs(v) < lim))
            pts = bmin + np.stack(idx, 1) * passo
            v[idx] = fn(np.ascontiguousarray(pts), v[idx].astype(np.float64)).astype(np.float32)
    if verbose:
        print(f"  grade {n[0]}x{n[1]}x{n[2]} ({len(modelo.prims)} prims) em {time.time() - t0:.1f}s", flush=True)
    campo = campo_total(modelo, extra)
    malhas = {}
    for fi, nome in enumerate(modelo.campos):
        if nome not in alvos:
            continue
        v = vol[fi]
        if v.min() > 0 or v.max() < 0:
            continue
        v = np.pad(v, 1, constant_values=1.0)
        verts, faces = dual_contouring(v, bmin - passo, passo,
                                       lambda p, _fi=fi: mar._normais(campo, p, _fi, passo * 0.1))
        if len(faces) == 0:
            continue
        m = trimesh.Trimesh(verts, faces, process=True)
        if m.volume < 0:
            m.invert()
        it = min(int(suavizar.get(nome, 1 if nome == "pele" else 0)), 1)
        if it > 0:
            trimesh.smoothing.filter_taubin(m, lamb=0.5, nu=-0.53, iterations=it)
        alvo = alvos[nome]
        if len(m.faces) > alvo:
            s = pyfqmr.Simplify()
            s.setMesh(m.vertices, m.faces)
            s.simplify_mesh(target_count=alvo, aggressiveness=5, preserve_border=False, verbose=False)
            vv, ff, _ = s.getMesh()
            m = trimesh.Trimesh(vv, ff, process=True)
        partes = m.split(only_watertight=False)
        if len(partes) > 1:
            maior = max(len(p.faces) for p in partes)
            m = trimesh.util.concatenate([p for p in partes if len(p.faces) >= max(min(24, maior), maior * 0.004)])
        if len(m.faces) == 0:
            continue
        if nome in angulo_duro:
            m = trimesh.graph.smooth_shade(m, angle=math.radians(angulo_duro[nome]))
        else:
            m.vertex_normals = mar._normais(campo, m.vertices, fi, eps_normal or passo * 0.5)
        mar._cores(campo, m, fi, cores, sombra)
        malhas[nome] = m
        if verbose:
            print(f"  {nome}: {len(m.faces)} tri", flush=True)
    return malhas


def _suav(alvos, n=1):
    """Pouca suavização de Taubin: mantém as arestas vivas."""
    return {c: n for c in alvos}


# =============================================================================
#  CENÁRIO
# =============================================================================
def bloco(i):
    """Serac / bloco de gelo partido. Raio ~1, base em y=-0.75."""
    m = Modelo(["gelo"])
    G = "gelo"
    rng = np.random.default_rng(300 + i)
    if i == 0:
        lasca(m, G, (0, 0.05, 0), (0.9, 1.05, 0.8), rng, n=26)
        lasca(m, G, (0.45, -0.3, 0.25), (0.55, 0.5, 0.5), rng, n=16, k_unir=0.004)
        rel = relevo_gelo(amp=0.006, freq=2.5, conchas=0.025, conchas_freq=2.6, faceta=0.05, faceta_freq=1.9,
                          fendas=0.03, fendas_freq=1.4, fendas_larg=0.01, sem=3)
    elif i == 1:
        # laje com estratos de neve antiga
        lasca(m, G, (0, -0.25, 0), (1.1, 0.55, 0.85), rng, n=20)
        lasca(m, G, (-0.45, 0.05, 0.1), (0.55, 0.42, 0.45), rng, n=14, k_unir=0.004)
        rel = relevo_gelo(amp=0.006, freq=2.8, conchas=0.02, conchas_freq=3.0, faceta=0.04, faceta_freq=2.2,
                          aneis=0.018, aneis_freq=26.0, eixo_aneis=1.0, fendas=0.025, fendas_freq=1.6, fendas_larg=0.01, sem=7)
    else:
        # agulha de serac, alta e inclinada
        lasca(m, G, (0.05, 0.25, 0), (0.55, 1.25, 0.5), rng, n=22)
        lasca(m, G, (0.1, -0.45, 0.05), (0.75, 0.42, 0.62), rng, n=16, k_unir=0.004)
        rel = relevo_gelo(amp=0.006, freq=2.6, conchas=0.025, conchas_freq=2.4, faceta=0.05, faceta_freq=1.7,
                          escorrer=0.012, escorrer_freq=3.0, fendas=0.03, fendas_freq=1.2, fendas_larg=0.01, sem=11)
    degraus(m, G, (0, 0.1, 0), 1.0, 4, rng, prof=0.14, y_min=0.0)
    lascar(m, G, (0, 0.1, 0), 5, 0.1, 0.32, rng, k=0.0, y_min=-0.2, inclinar=25)
    m.plano(G, (0, -1, 0), (0, -0.75, 0), k=0.0, op=INTERSECTAR)
    return dict(modelo=m, bmin=(-1.4, -0.85, -1.4), bmax=(1.4, 1.55, 1.4), passo=0.011 * FATOR,
                alvos={G: tri(6500)}, extra={G: (rel, 0.3)}, angulo_duro={G: 24}, suavizar={G: 1}, banda=3.0)


def drusa(i):
    """Drusa de cristais de gelo saindo de uma base de gelo partido. Altura ~1."""
    m = Modelo(["cristal", "gelo"])
    C, G = "cristal", "gelo"
    rng = np.random.default_rng(400 + i)
    lasca(m, G, (0, -0.14, 0), (0.62, 0.3, 0.55), rng, n=18)
    lasca(m, G, (0.25, -0.1, 0.2), (0.35, 0.25, 0.35), rng, n=12, k_unir=0.003)
    n = 9 if i == 0 else 13
    for j in range(n):
        if j == 0:
            e = np.array([0.05, 1.0, 0.02])
            comp, r = 0.95, 0.13
        else:
            a = rng.uniform(0, math.tau)
            inc = rng.uniform(0.25, 0.95) if i == 0 else rng.uniform(0.4, 1.2)
            e = np.array([math.cos(a) * math.sin(inc), math.cos(inc), math.sin(a) * math.sin(inc)])
            comp = rng.uniform(0.3, 0.75) * (1.0 - inc * 0.25)
            r = comp * rng.uniform(0.12, 0.18)
        base = np.array([rng.uniform(-0.25, 0.25), -0.05, rng.uniform(-0.2, 0.2)])
        lanca(m, C, base, e, r, comp, lados=6, ponta=r * rng.uniform(1.6, 2.6), gira=rng.uniform(0, 1), bisel=0.003,
              irreg=0.14, enterrar=0.3, sem=int(rng.integers(1 << 30)))
    m.plano(G, (0, -1, 0), (0, -0.3, 0), k=0.0, op=INTERSECTAR)
    m.plano(C, (0, -1, 0), (0, -0.3, 0), k=0.0, op=INTERSECTAR)
    relg = relevo_gelo(amp=0.004, freq=4.0, faceta=0.02, faceta_freq=4.0, sem=17 + i)
    return dict(modelo=m, bmin=(-1.2, -0.4, -1.2), bmax=(1.2, 1.15, 1.2), passo=0.007 * FATOR,
                alvos={C: tri(4800), G: tri(2000)}, extra={G: (relg, 0.1)}, angulo_duro={C: 28, G: 24},
                suavizar={C: 0, G: 1}, banda=2.0)


def cacho_pingentes(i):
    """Cacho de estalactites facetadas: massa partida no topo (y~0) e pontas
    até y=-1."""
    m = Modelo(["gelo"])
    G = "gelo"
    rng = np.random.default_rng(500 + i)
    lasca(m, G, (0, 0.02, 0), (0.44, 0.12, 0.38), rng, n=16)
    lasca(m, G, (0.12, -0.03, 0.08), (0.25, 0.13, 0.22), rng, n=12, k_unir=0.003)
    n = 8 if i == 0 else 12
    for j in range(n):
        a = rng.uniform(0, math.tau)
        rr = rng.uniform(0.0, 0.3) if j else 0.0
        topo = (math.cos(a) * rr, 0.0, math.sin(a) * rr * 0.85)
        comp = (0.95 if j == 0 else rng.uniform(0.25, 0.8)) * (1.0 if i == 0 else 0.85)
        r0 = comp * rng.uniform(0.08, 0.12)
        pingente(m, G, topo, comp, r0, rng, bisel=0.002)
    rel = relevo_gelo(amp=0.002, freq=12.0, faceta=0.006, faceta_freq=10.0, sem=21 + i)
    return dict(modelo=m, bmin=(-0.6, -1.05, -0.6), bmax=(0.6, 0.2, 0.6), passo=0.0045 * FATOR,
                alvos={G: tri(3600)}, extra={G: (rel, 0.02)}, angulo_duro={G: 24}, suavizar={G: 0}, banda=2.0)


def cachoeira():
    """Cachoeira congelada gigante: órgão de colunas prismáticas de gelo
    pendendo de um lábio partido, degraus de blocos e franjas de pingentes.
    Costas planas em z=0, frente para -Z, pé em y=0, topo em y~40."""
    m = Modelo(["gelo"])
    G = "gelo"
    rng = np.random.default_rng(611)
    # lábio superior: blocos partidos alinhados
    for j in range(9):
        x = -16 + j * 4.0 + rng.uniform(-0.8, 0.8)
        lasca(m, G, (x, 39.0 + rng.uniform(-0.8, 0.8), 0.2), (3.4, 2.4, 4.2), rng, n=16, k_unir=0.075)
    # colunas da cortina: prismas de 5–7 faces que pendem do lábio
    for j in range(26):
        x = -15.5 + j * 1.25 + rng.uniform(-0.4, 0.4)
        borda = 1.0 - abs(x) / 21.0
        r = rng.uniform(0.9, 1.9) * (0.6 + 0.5 * borda)
        comp = rng.uniform(26.0, 40.0) if rng.uniform() < 0.65 else rng.uniform(10.0, 24.0)
        z = -rng.uniform(0.5, 3.0) * borda - 0.5
        e = nz(np.array([rng.uniform(-0.04, 0.04), -1.0, -0.06 * borda]))
        lanca(m, G, (x, 39.5, z), e, r, comp, lados=int(rng.integers(5, 8)),
              ponta=comp * rng.uniform(0.15, 0.5), gira=rng.uniform(0, 6.3), bisel=0.02, irreg=0.25,
              enterrar=1.5, torto=0.4, sem=int(rng.integers(1 << 30)))
    # massa de fundo (o gelo preenche os vãos entre as colunas)
    m.caixa(G, (0, 20, 1.0), (14.5, 19.0, 1.6), k=0.08)
    # degraus da queda: blocos partidos de meia altura
    for (x, y, z, rx, ry, rz) in ((-4, 26, -3.8, 5, 2.4, 2.8), (5, 18, -4.6, 6, 2.6, 3.0), (-7, 11, -5.2, 5, 2.2, 3.0),
                                  (2, 8, -6.0, 6.5, 2.4, 3.2), (9, 28, -3.0, 4, 2.0, 2.4)):
        lasca(m, G, (x, y, z), (rx, ry, rz), rng, n=18, k_unir=0.12)
    # monte de blocos caídos no pé
    for j in range(14):
        x = rng.uniform(-15, 15)
        s = rng.uniform(1.6, 3.6)
        lasca(m, G, (x, s * 0.4, -rng.uniform(3.0, 9.0)), (s * 1.3, s, s * 1.1), rng, n=14, k_unir=0.09)
    # franjas de pingentes sob os degraus e o lábio
    for (x0, x1, y, z) in ((-15, 15, 37.0, -3.2), (-8, 0, 23.8, -6.0), (1, 10, 15.6, -7.2), (-11, -2, 9.0, -7.6),
                           (-4, 8, 5.8, -8.6), (6, 12, 26.2, -5.0)):
        for j in range(int((x1 - x0) / 0.9)):
            x = x0 + j * 0.9 + rng.uniform(-0.3, 0.3)
            comp = rng.uniform(1.2, 5.0)
            pingente(m, G, (x, y + 0.6, z + rng.uniform(-0.6, 0.6)), comp, comp * 0.11, rng, bisel=0.01)
    # costas planas (encostam no paredão) e base
    m.plano(G, (0, 0, 1), (0, 0, 1.5), k=0.0, op=INTERSECTAR)
    m.plano(G, (0, -1, 0), (0, -0.5, 0), k=0.0, op=INTERSECTAR)
    rel = relevo_gelo(amp=0.05, freq=0.5, oit=3, escorrer=0.14, escorrer_freq=0.9, faceta=0.18, faceta_freq=0.45,
                      fendas=0.12, fendas_freq=0.35, fendas_larg=0.05, sem=31)
    return dict(modelo=m, bmin=(-19, -1, -13), bmax=(19, 43.5, 2.2), passo=0.11 * FATOR,
                alvos={G: tri(90000)}, extra={G: (rel, 0.8)}, angulo_duro={G: 26}, suavizar={G: 1},
                banda=2.0, eps_normal=0.15)


def coluna():
    """Coluna de gelo do chão ao teto (y de 0 a 36): feixe de prismas
    fundidos, cachos de pontas em cima e embaixo, pingentes nos degraus."""
    m = Modelo(["gelo"])
    G = "gelo"
    rng = np.random.default_rng(712)
    for j in range(7):
        a = j * math.tau / 7 + rng.uniform(-0.3, 0.3)
        rr = 0.0 if j == 0 else rng.uniform(1.6, 2.6)
        b = np.array([math.cos(a) * rr, -0.5, math.sin(a) * rr])
        t = np.array([math.cos(a) * rr * 0.6, 36.5, math.sin(a) * rr * 0.6]) + rng.normal(size=3) * np.array([0.5, 0, 0.5])
        lanca(m, G, b, t - b, rng.uniform(1.3, 2.1) if j else 2.4, np.linalg.norm(t - b), lados=int(rng.integers(5, 8)),
              ponta=0.0, gira=rng.uniform(0, 6.3), bisel=0.03, irreg=0.2, enterrar=0.5, sem=int(rng.integers(1 << 30)))
    # pés e cabeça alargados: blocos e pontas
    for y0, sy in ((0.0, 1), (36.0, -1)):
        for j in range(9):
            a = rng.uniform(0, math.tau)
            d = np.array([math.cos(a), 0, math.sin(a)])
            lasca(m, G, d * rng.uniform(2.5, 5.0) + np.array([0, y0 + sy * rng.uniform(0.5, 2.0), 0]),
                  (rng.uniform(1.4, 2.6), rng.uniform(1.0, 2.2), rng.uniform(1.4, 2.6)), rng, n=12, k_unir=0.12)
        for j in range(10):
            a = rng.uniform(0, math.tau)
            d = np.array([math.cos(a), 0, math.sin(a)])
            e = nz(d * rng.uniform(0.2, 0.6) + np.array([0, sy, 0]))
            comp = rng.uniform(2.5, 7.0)
            lanca(m, G, d * rng.uniform(2.0, 4.5) + np.array([0, y0, 0]), e, comp * 0.16, comp, lados=6,
                  ponta=comp * 0.7, gira=rng.uniform(0, 6.3), bisel=0.02, irreg=0.2, enterrar=1.0,
                  sem=int(rng.integers(1 << 30)))
    # pingentes nos degraus
    for j in range(30):
        a = rng.uniform(0, math.tau)
        y = float(rng.choice([22.0, 13.0, 30.0]))
        rr = 2.6 + (36 - y) * 0.03
        comp = rng.uniform(1.4, 4.0)
        pingente(m, G, (math.cos(a) * rr, y, math.sin(a) * rr), comp, comp * 0.12, rng, bisel=0.01)
    m.plano(G, (0, -1, 0), (0, -0.4, 0), k=0.0, op=INTERSECTAR)
    m.plano(G, (0, 1, 0), (0, 36.4, 0), k=0.0, op=INTERSECTAR)
    rel = relevo_gelo(amp=0.04, freq=0.6, escorrer=0.1, escorrer_freq=1.0, faceta=0.14, faceta_freq=0.55,
                      fendas=0.1, fendas_freq=0.4, fendas_larg=0.04, sem=41)
    return dict(modelo=m, bmin=(-8.5, -1, -8.5), bmax=(8.5, 37.5, 8.5), passo=0.085 * FATOR,
                alvos={G: tri(46000)}, extra={G: (rel, 0.7)}, angulo_duro={G: 26}, suavizar={G: 1},
                banda=2.0, eps_normal=0.12)


def arco():
    """Ponte natural de gelo: tabuleiro em y~0 no meio, pés descendo até
    y=-34 nas pontas (|x| ~ 50); blocos partidos encadeados e pingentes."""
    m = Modelo(["gelo"])
    G = "gelo"
    rng = np.random.default_rng(813)
    for i in range(23):
        t = i / 22
        x = -51 + 102 * t
        y = -34 * (abs(x) / 50.0) ** 2.4 + 0.6
        r = 3.0 + 2.8 * (abs(x) / 50.0) ** 2
        lasca(m, G, (x, y, rng.uniform(-0.6, 0.6)), (r * 1.45, r * 1.05, r * 1.1), rng, n=16, k_unir=0.15)
    # lajes de topo (neve antiga em camadas, cortadas a prumo)
    for j in range(7):
        x = -24 + j * 8 + rng.uniform(-1.5, 1.5)
        lasca(m, G, (x, 2.2, rng.uniform(-1, 1)), (5.2, 1.0, 4.6), rng, n=14, k_unir=0.12)
    m.plano(G, (0, 0, 1), (0, 0, 5.8), k=0.0, op=INTERSECTAR)
    m.plano(G, (0, 0, -1), (0, 0, -5.8), k=0.0, op=INTERSECTAR)
    m.plano(G, (0, 1, 0), (0, 3.6, 0), k=0.0, op=INTERSECTAR)
    # pingentes sob o vão
    for j in range(60):
        x = rng.uniform(-32, 32)
        y = -34 * (abs(x) / 50.0) ** 2.4 + 0.6 - 2.5
        z = rng.uniform(-3.8, 3.8)
        comp = rng.uniform(1.2, 6.5) * (1.0 - abs(x) / 45.0)
        pingente(m, G, (x, y, z), comp, 0.12 * comp + 0.12, rng, bisel=0.01)
    rel = relevo_gelo(amp=0.05, freq=0.5, faceta=0.16, faceta_freq=0.4, fendas=0.12, fendas_freq=0.3,
                      fendas_larg=0.05, escorrer=0.05, escorrer_freq=0.8, sem=51)
    return dict(modelo=m, bmin=(-57, -37, -8), bmax=(57, 6.5, 8), passo=0.11 * FATOR,
                alvos={G: tri(64000)}, extra={G: (rel, 0.8)}, angulo_duro={G: 26}, suavizar={G: 1},
                banda=2.0, eps_normal=0.15)


def ruina():
    """Torre de perfuração da Legião congelada (altura ~24)."""
    m = Modelo(["metal", "escuro", "luz", "gelo"])
    M, E, L, G = "metal", "escuro", "luz", "gelo"
    rng = np.random.default_rng(914)
    # pernas em treliça
    for sx in (-1, 1):
        for sz in (-1, 1):
            a = np.array([4.6 * sx, -1.0, 4.6 * sz])
            b = np.array([2.3 * sx, 19.5, 2.3 * sz])
            d = b - a
            L_ = np.linalg.norm(d)
            R = base_y(d, (sx, 0, -sz))
            m.caixa(M, (a + b) / 2, (0.42, L_ / 2, 0.42), arred=0.02, rot=R)
            m.caixa(E, (a + b) / 2, (0.48, L_ / 2 - 0.4, 0.12), arred=0.01, rot=R @ rot_euler(y=45))
            m.caixa(E, a + np.array([0, 0.5, 0]), (1.0, 0.5, 1.0), arred=0.03)
    # contraventamento em X entre as pernas
    for nivel in (3.0, 9.5, 15.5):
        for face in range(4):
            ang = face * math.pi / 2
            for s in (-1, 1):
                def pt(y):
                    return 4.6 - (y + 1.0) / 20.5 * 2.3
                y0, y1 = nivel, nivel + 5.5
                w0, w1 = pt(y0), pt(y1)
                p0 = np.array([s * w0, y0, w0])
                p1 = np.array([-s * w1, y1, w1])
                Ry = rot_euler(y=math.degrees(ang))
                p0, p1 = Ry @ p0, Ry @ p1
                d = p1 - p0
                m.caixa(E, (p0 + p1) / 2, (0.16, np.linalg.norm(d) / 2, 0.16), arred=0.01, rot=base_y(d, (0, 1, 0)))
        w = 4.6 - (nivel + 1.0) / 20.5 * 2.3
        m.caixa(M, (0, nivel, 0), (w + 0.2, 0.22, w + 0.2), arred=0.02)
        m.caixa(M, (0, nivel, 0), (w - 0.25, 0.4, w - 0.25), arred=0.02, op=SUBTRAIR)
    # plataforma hexagonal
    m.prisma_hex(M, (0, 20.2, 0), 5.2, 0.55, rot=rot_euler(x=90))
    m.prisma_hex(E, (0, 19.5, 0), 4.6, 0.35, rot=rot_euler(x=90))
    for j in range(6):
        a = j * math.pi / 3 + math.pi / 6
        p = np.array([math.cos(a) * 4.9, 21.4, math.sin(a) * 4.9])
        m.caixa(E, p, (0.09, 0.7, 0.09))
        m.prisma_hex(L, p + np.array([0, 0.85, 0]), 0.14, 0.12, rot=rot_euler(x=90))
        q = np.array([math.cos(a + math.pi / 3) * 4.9, 21.4, math.sin(a + math.pi / 3) * 4.9])
        d = q - p
        m.caixa(E, (p + q) / 2 + np.array([0, 0.55, 0]), (0.06, np.linalg.norm(d) / 2, 0.06), rot=base_y(d))
    # casa de máquinas e motor da broca
    m.caixa(M, (0, 23.0, 0.8), (2.6, 2.2, 2.2), arred=0.08)
    m.plano(M, nz((0, 1, -0.7)), (0, 24.6, -1.0), op=INTERSECTAR)
    m.caixa(E, (0, 23.0, -1.45), (2.0, 1.2, 0.08), arred=0.02)
    for j in range(4):
        m.caixa(L, (-1.2 + j * 0.8, 23.3, -1.5), (0.25, 0.08, 0.04))
    for s in (-1, 1):
        prisma_conico(m, E, (2.0 * s, 23.2, 0.8), (4.3 * s, 23.2, 0.8), 0.95, 0.8, lados=8)
        for j in range(5):
            prisma_conico(m, M, (2.5 * s + 0.36 * s * j, 23.2, 0.8), (2.62 * s + 0.36 * s * j, 23.2, 0.8), 1.05, 1.05, lados=8)
    # mastro, antena e farol
    m.caixa(E, (-1.6, 27.0, 2.0), (0.12, 3.2, 0.12))
    m.octaedro(L, (-1.6, 30.4, 2.0), 0.35)
    prisma_conico(m, M, (1.8, 26.4, 1.6), (1.8, 27.6, 0.9), 0.3, 2.0, lados=10)
    prisma_conico(m, M, (1.8, 26.9, 1.3), (1.8, 27.9, 0.75), 0.2, 1.85, lados=10)
    m.caixa(E, (1.8, 26.0, 1.9), (0.1, 1.0, 0.1), rot=rot_euler(x=20))
    # eixo da broca até o chão, com anéis e ponta helicoidal
    prisma_conico(m, E, (0, 0.0, 0), (0, 20.0, 0), 0.6, 0.6, lados=8)
    for y in np.arange(2.0, 19.0, 2.2):
        prisma_conico(m, M, (0, y - 0.18, 0), (0, y + 0.18, 0), 0.85, 0.85, lados=8)
    for j in range(8):
        y = 1.6 - j * 0.42
        m.caixa(M, (0, y, 0), (1.1 - j * 0.12, 0.12, 0.3), rot=rot_euler(y=j * 25.0, x=12))
    lanca(m, M, (0, -1.0, 0), (0, -1, 0), 0.5, 2.5, lados=6, ponta=2.2, enterrar=0.3)
    # ---- gelo: blocos partidos em volta da base, crosta e pingentes
    for (x, y, z, rx, ry, rz) in ((0, 1.0, 0, 7.5, 4.0, 7.0), (4.5, 2.0, 3.0, 4.0, 3.5, 3.6), (-4.0, 2.6, -3.5, 4.2, 4.0, 3.8),
                                  (-5.0, 1.2, 4.0, 4.0, 2.5, 3.2), (3.5, 3.8, -4.0, 3.0, 3.4, 3.0)):
        lasca(m, G, (x, y, z), (rx, ry, rz), rng, n=16, k_unir=0.12)
    m.plano(G, (0, -1, 0), (0, -1.2, 0), k=0.0, op=INTERSECTAR)
    lasca(m, G, (0, 19.0, 0), (5.7, 0.8, 5.7), rng, n=18)
    for j in range(32):
        a = rng.uniform(0, math.tau)
        rr = rng.uniform(3.0, 5.4)
        comp = rng.uniform(0.8, 3.8)
        pingente(m, G, (math.cos(a) * rr, 18.6, math.sin(a) * rr), comp, comp * 0.12, rng, bisel=0.01)
    lasca(m, G, (0, 25.4, 0.8), (2.9, 0.55, 2.5), rng, n=14)
    relg = relevo_gelo(amp=0.02, freq=0.9, faceta=0.08, faceta_freq=0.8, fendas=0.05, fendas_freq=0.7, fendas_larg=0.02, sem=61)
    return dict(modelo=m, bmin=(-8.5, -4.0, -8.0), bmax=(8.5, 31.0, 8.0), passo=0.05 * FATOR,
                alvos={M: tri(30000), E: tri(24000), L: tri(1500), G: tri(36000)}, extra={G: (relg, 0.4)},
                angulo_duro={M: 38, E: 38, G: 26, L: 30}, suavizar={M: 1, E: 1, G: 1, L: 0}, banda=2.0, eps_normal=0.06)


# =============================================================================
#  GLACIAIS (povo de Glacialis): humanoides adultos, altos e esguios (2 m),
#  anatomia marcada, pele cristalina, cabelos-lâmina de cristal, túnica de
#  pregas vivas, couraça e ombreiras de placas de cristal, colarinho de
#  lâminas e capa. Corpo (por pose) e cabeça (masculina/feminina) são peças
#  separadas em alta resolução; a prisão monta três deles no bloco.
#  Corpo: pés em y=0, frente -Z. Cabeça: pivô na base do pescoço (y=1.70).
# =============================================================================
def _base_mao(dh, n):
    dh = nz(dh)
    n = nz(np.asarray(n, float) - dh * np.dot(n, dh))
    lado = nz(np.cross(dh, n))
    return dh, n, lado


def mao(m, P, W, dh, n, t_lado, curl=0.22, abrir=0.1, k=0.004):
    """Mão adulta de dedos longos e nós marcados. W = punho, dh = direção
    dos dedos, n = normal da PALMA, t_lado = +1/-1 lado do polegar."""
    W = np.asarray(W, float)
    dh, n, lado = _base_mao(dh, n)
    R = np.stack([lado, dh, -n], axis=1)
    # punho, palma e dorso (tendões extensores em relevo)
    m.elipsoide(P, W, (0.026, 0.019, 0.016), rot=R, k=k)
    m.caixa(P, W + dh * 0.047, (0.034, 0.044, 0.0095), arred=0.006, rot=R, k=0.008)
    m.elipsoide(P, W + dh * 0.03 + lado * t_lado * 0.022 + n * 0.004, (0.017, 0.025, 0.012), rot=R, k=0.008)
    comp = [0.088, 0.1, 0.095, 0.078]
    for i, o in enumerate((-1.5, -0.5, 0.5, 1.5)):
        oo = o * t_lado * -1.0
        base = W + dh * 0.086 + lado * (oo * 0.0185)
        m.cone(P, W + dh * 0.02 + lado * (oo * 0.012) - n * 0.008, base - n * 0.006, 0.0042, 0.0048, k=0.004)
        d = nz(dh + lado * oo * abrir)
        L = comp[i if t_lado > 0 else 3 - i] * 1.05
        raios = [0.0094, 0.0079, 0.0066, 0.005]
        p = base
        m.cone(P, p - d * 0.008, p + d * 0.006, 0.0102, 0.0098, k=0.004)
        for j, f in enumerate((0.46, 0.31, 0.23)):
            q = p + d * L * f
            m.cone(P, p, q, raios[j], raios[j + 1], k=k * 0.5)
            if j < 2:
                # nó do dedo: cilindro curto atravessado (marca a articulação)
                m.cone(P, q - lado * raios[j + 1] * 0.95, q + lado * raios[j + 1] * 0.95, raios[j + 1] * 0.92,
                       raios[j + 1] * 0.92, k=0.0025)
            p = q
            d = nz(d * math.cos(curl) - n * math.sin(curl))
        # unha de cristal (placa) na ponta
        m.caixa(P, p - d * 0.008 - n * 0.0035, (0.0045, 0.008, 0.0012), rot=np.stack([lado, d, -n], axis=1), k=0.002)
    b = W + dh * 0.022 + lado * t_lado * 0.03 + n * 0.006
    d = nz(dh * 0.75 + lado * t_lado * 0.6 + n * 0.3)
    p = b
    for j, (L, r0, r1) in enumerate(((0.045, 0.0125, 0.0105), (0.036, 0.0105, 0.0085), (0.028, 0.0085, 0.006))):
        q = p + d * L
        m.cone(P, p, q, r0, r1, k=k)
        p = q
        d = nz(d * math.cos(0.25) - n * math.sin(0.25) - lado * t_lado * 0.15)


def braco(m, P, V, A, S, E, W, dh, n, t_lado, rel_manga=0.3):
    """Braço: manga até logo abaixo do cotovelo, braçadeira hexagonal de
    cristal no antebraço, punho e mão à mostra."""
    S, E, W = (np.asarray(x, float) for x in (S, E, W))
    m.elipsoide(V, S + np.array([0, -0.01, 0]), (0.07, 0.08, 0.07), k=0.025)
    m.cone(V, S, E, 0.056, 0.047, k=0.02)
    m.cone(V, E - nz(E - S) * 0.02, E + nz(W - E) * 0.02, 0.05, 0.05, k=0.01)
    d = nz(W - E)
    C = E + (W - E) * rel_manga
    m.cone(V, E, C, 0.047, 0.05, k=0.01)
    # pregas da manga (arestas)
    u, v = base_ortonormal(nz(E - S))
    for j in range(4):
        a = j * math.tau / 4 + 0.4
        o = u * math.cos(a) + v * math.sin(a)
        m.lamina(V, E + o * 0.045, S + o * 0.05 + nz(E - S) * 0.05, 0.014, 0.008, nz(np.cross(nz(E - S), o)), k=0.002)
    # antebraço (pele)
    F = E + (W - E) * max(rel_manga - 0.15, 0.05)
    m.cone(P, F, W, 0.031, 0.022, k=0.0)
    m.elipsoide(P, F + (W - F) * 0.25, (0.032, 0.055, 0.027), rot=base_y(d, n), k=0.012)
    m.elipsoide(P, W - d * 0.012, (0.025, 0.019, 0.016), rot=base_y(d, n), k=0.008)
    # braçadeira de cristal: prisma hexagonal de topo plano com friso
    L = np.linalg.norm(W - E)
    b0 = E + d * L * 0.4
    lanca(m, A, b0, d, 0.036, L * 0.44, lados=6, ponta=0.0, gira=0.3, bisel=0.0015, irreg=0.04, enterrar=0.0, sem=7)
    lanca(m, A, b0 + d * L * 0.02, d, 0.039, L * 0.05, lados=6, ponta=0.0, gira=0.3 + math.pi / 6, bisel=0.001,
          irreg=0.0, enterrar=0.0, sem=8)
    mao(m, P, W, dh, n, t_lado)


def glacial_corpo(pose):
    m = Modelo(["pele", "veste", "manto", "adorno", "luz"])
    P, V, M, A, L = "pele", "veste", "manto", "adorno", "luz"
    # ---- pescoço (tendões e trapézio marcados) e peito do decote
    m.cone(P, (0, 1.56, 0.012), (0, 1.77, -0.002), 0.049, 0.042)
    for sx in (-1, 1):
        m.cone(P, (0.012 * sx, 1.6, -0.04), (0.036 * sx, 1.745, 0.004), 0.0125, 0.0095, k=0.006)
        m.cone(P, (0.045 * sx, 1.67, 0.03), (0.13 * sx, 1.61, 0.03), 0.02, 0.014, k=0.015)
    m.elipsoide(P, (0, 1.45, 0.0), (0.146, 0.19, 0.106), op=TEMP_INICIO)
    for sx in (-1, 1):
        m.elipsoide(P, (0.064 * sx, 1.49, -0.068), (0.07, 0.044, 0.04), k=0.015, op=TEMP_UNIR)
    m.plano(P, (0, -1, 0), (0, 1.36, 0), k=0.01, op=TEMP_INTERSECTAR)
    m.plano(P, (0, 0, 1), (0, 0, 0.01), k=0.01, op=TEMP_INTERSECTAR)
    m.gravar(P, 0.015)
    for sx in (-1, 1):
        m.cone(P, (0.018 * sx, 1.6, -0.075), (0.15 * sx, 1.628, -0.028), 0.0098, 0.0088, k=0.005)
    m.elipsoide(P, (0, 1.592, -0.086), (0.015, 0.011, 0.012), k=0.005, op=SUBTRAIR)
    m.caixa(P, (0, 1.47, -0.108), (0.004, 0.06, 0.006), k=0.006, op=SUBTRAIR)
    # ---- túnica: tronco, quadril e saia longa de pregas faca
    m.elipsoide(V, (0, 1.44, 0.006), (0.16, 0.2, 0.118))
    for sx in (-1, 1):
        m.elipsoide(V, (0.068 * sx, 1.49, -0.072), (0.076, 0.048, 0.044), k=0.025)
        m.elipsoide(V, (0.18 * sx, 1.56, 0.004), (0.07, 0.06, 0.07), k=0.035)
    m.elipsoide(V, (0, 1.24, 0.0), (0.13, 0.14, 0.096), k=0.04)
    m.elipsoide(V, (0, 1.05, 0.004), (0.166, 0.12, 0.116), k=0.04)
    m.cone(V, (0, 1.0, 0.004), (0, 0.11, 0.02), 0.166, 0.29, k=0.05)
    for sx in (-1, 1):
        m.elipsoide(V, (0.085 * sx, 0.56, -0.07), (0.074, 0.11, 0.068), k=0.08)
        m.elipsoide(V, (0.09 * sx, 0.85, -0.04), (0.088, 0.14, 0.088), k=0.07)
    for j in range(20):
        a = j * math.tau / 20 + 0.08
        dx, dz = math.sin(a), -math.cos(a)
        bainha = np.array([dx * 0.292, 0.115, 0.02 + dz * 0.285])
        cint = np.array([dx * 0.162, 1.0, 0.004 + dz * 0.115])
        m.lamina(V, bainha, cint, 0.05, 0.026, (math.cos(a), 0, math.sin(a)), k=0.003)
    m.plano(V, (0, -1, 0), (0, 0.105, 0), k=0.0, op=INTERSECTAR)
    # decote em V e gola
    m.elipsoide(V, (0, 1.52, -0.115), (0.05, 0.15, 0.075), k=0.006, op=SUBTRAIR)
    m.cone(V, (0, 1.55, 0.008), (0, 1.8, 0.0), 0.057, 0.059, k=0.006, op=SUBTRAIR)
    # ---- braços por pose
    S_d = np.array([0.2, 1.565, 0.004])
    S_e = np.array([-0.2, 1.565, 0.004])
    if pose == 0:
        # mãos espalmadas contra o gelo à frente (na altura do rosto)
        braco(m, P, V, A, S_d, (0.25, 1.36, -0.17), (0.17, 1.56, -0.34), (-0.12, 1.0, -0.15), (0, -0.1, -1), -1)
        braco(m, P, V, A, S_e, (-0.26, 1.38, -0.15), (-0.19, 1.6, -0.33), (0.1, 1.0, -0.2), (0, -0.1, -1), 1)
    elif pose == 1:
        # braço direito erguido, esquerdo junto ao peito
        braco(m, P, V, A, S_d, (0.29, 1.8, -0.04), (0.26, 2.04, -0.13), (0.0, 1.0, -0.2), (-0.3, 0, -1), -1)
        braco(m, P, V, A, S_e, (-0.23, 1.33, -0.08), (-0.07, 1.44, -0.16), (1.0, 0.45, -0.1), (0.15, 0, 1), -1)
    else:
        # encolhido, abraçando o próprio corpo
        braco(m, P, V, A, S_d, (0.22, 1.3, -0.14), (-0.06, 1.44, -0.16), (-1.0, 0.25, 0.25), (0.0, 0.1, 1), 1)
        braco(m, P, V, A, S_e, (-0.22, 1.33, -0.12), (0.07, 1.48, -0.14), (1.0, 0.2, 0.3), (0.0, 0.1, 1), -1)
    # ---- couraça: duas placas peitorais em ângulo, cortadas no decote
    for sx in (-1, 1):
        R = rot_euler(y=-20 * sx, x=-9, z=5 * sx)
        m.caixa(A, (0.094 * sx, 1.44, -0.124), (0.062, 0.088, 0.0055), rot=R, op=TEMP_INICIO)
        m.caixa(A, (0.094 * sx, 1.37, -0.128), (0.07, 0.03, 0.03), rot=R @ rot_euler(z=-28 * sx), op=TEMP_SUBTRAIR)
        m.elipsoide(A, (0, 1.53, -0.115), (0.058, 0.16, 0.09), op=TEMP_SUBTRAIR)
        m.gravar(A)
        # friso de topo da placa
        m.caixa(A, (0.104 * sx, 1.523, -0.112), (0.05, 0.005, 0.009), rot=R, k=0.0)
    m.octaedro(L, (0, 1.4, -0.122), 0.017, rot=rot_euler(y=45))
    # ---- ombreiras: três lâminas sobrepostas e crista de cristal
    for sx in (-1, 1):
        S = S_d if sx > 0 else S_e
        for j in range(3):
            ang = 16 + j * 15
            c = S + np.array([(0.03 + j * 0.014) * sx, 0.05 - j * 0.04, 0.0])
            m.caixa(A, c, (0.07 - j * 0.004, 0.0055, 0.085 - j * 0.006), rot=rot_euler(z=-ang * sx), k=0.0)
        lanca(m, A, S + np.array([0.02 * sx, 0.06, 0.0]), (0.55 * sx, 1.0, 0.1), 0.011, 0.075, lados=4, ponta=0.06,
              enterrar=0.02, bisel=0.001, sem=31 + sx)
    # ---- colarinho de lâminas de cristal em volta da nuca
    for j in range(9):
        a = math.radians(-96 + j * 24)
        d = np.array([math.sin(a), 0, math.cos(a)])
        base = np.array([0, 1.585, 0.012]) + d * 0.083
        h = 0.1 + 0.07 * math.cos(a)
        topo = base + d * 0.05 + np.array([0, h, 0])
        m.lamina(A, base, topo, 0.028, 0.0055, (math.cos(a), 0, -math.sin(a)), k=0.0)
    # ---- capa de pregas vivas (costas), presa nas ombreiras
    m.cone(M, (0, 1.6, 0.07), (0, 0.13, 0.2), 0.2, 0.39, op=TEMP_INICIO)
    m.cone(M, (0, 1.62, 0.06), (0, 0.1, 0.186), 0.186, 0.376, op=TEMP_SUBTRAIR)
    m.plano(M, (0, 0, -1), (0, 0, 0.05), k=0.0, op=TEMP_INTERSECTAR)
    m.plano(M, (0, -1, 0), (0, 0.12, 0), op=TEMP_INTERSECTAR)
    m.gravar(M, 0.004)
    for j in range(11):
        a = math.radians(-72 + j * 14.4)
        dx, dz = math.sin(a), math.cos(a)
        m.lamina(M, (dx * 0.385, 0.13, 0.2 + dz * 0.35), (dx * 0.19, 1.55, 0.07 + dz * 0.12), 0.05, 0.02,
                 (math.cos(a), 0, -math.sin(a)), k=0.002)
    m.plano(M, (0, -1, 0), (0, 0.12, 0), k=0.0, op=INTERSECTAR)
    # ---- botas de cano alto com biqueira em quilha
    for sx in (-1, 1):
        m.caixa(M, (0.1 * sx, 0.14, -0.005), (0.046, 0.1, 0.05), arred=0.006)
        poliedro(m, M, np.array([(0.1 * sx + 0.05, 0.0, 0.04), (0.1 * sx - 0.05, 0.0, 0.04), (0.1 * sx + 0.05, 0.0, -0.1),
                                 (0.1 * sx - 0.05, 0.0, -0.1), (0.1 * sx, 0.0, -0.2), (0.1 * sx, 0.05, -0.17),
                                 (0.1 * sx + 0.045, 0.085, -0.02), (0.1 * sx - 0.045, 0.085, -0.02),
                                 (0.1 * sx + 0.04, 0.07, 0.05), (0.1 * sx - 0.04, 0.07, 0.05)]), k=0.002, k_unir=0.001)
    # ---- cinto de placas, fivela de cristal e faldas
    for j in range(14):
        a = j * math.tau / 14
        p = np.array([math.sin(a) * 0.14, 1.165, 0.004 - math.cos(a) * 0.106])
        nrm = nz(np.array([math.sin(a) / 0.14, 0, -math.cos(a) / 0.106]))
        tg = np.cross((0, 1, 0), nrm)
        m.caixa(A, p, (0.029, 0.021, 0.0055), rot=np.stack([tg, np.array([0, 1.0, 0]), nrm], axis=1))
    m.octaedro(L, (0, 1.165, -0.118), 0.027, rot=rot_euler(z=45))
    for sx in (-1, 1):
        m.caixa(A, (0.055 * sx, 1.06, -0.125), (0.038, 0.075, 0.0045), rot=rot_euler(x=-7, z=4 * sx))
        m.caixa(A, (0.055 * sx, 0.955, -0.132), (0.034, 0.03, 0.0045), rot=rot_euler(x=-9, z=4 * sx))
    # barra da túnica (placas) e faixa frontal
    for j in range(24):
        a = j * math.tau / 24
        p = np.array([math.sin(a) * 0.3, 0.128, 0.02 - math.cos(a) * 0.293])
        nrm = nz(np.array([math.sin(a), 0.0, -math.cos(a)]))
        tg = np.cross((0, 1, 0), nrm)
        m.caixa(A, p, (0.04, 0.012, 0.005), rot=np.stack([tg, np.array([0, 1.0, 0]), nrm], axis=1))
    dob = relevo_gelo(amp=0.0015, freq=9.0, faceta=0.0025, faceta_freq=14.0, sem=1501 + pose)
    pel = relevo_gelo(amp=0.0006, freq=40.0, faceta=0.0011, faceta_freq=48.0, sem=1503)
    yt = 2.2 if pose == 1 else 1.85
    return dict(modelo=m, bmin=(-0.48, -0.02, -0.46), bmax=(0.48, yt, 0.29), passo=0.0036 * FATOR,
                alvos={P: tri(26000), V: tri(24000), M: tri(13000), A: tri(9000), L: tri(300)},
                extra={V: (dob, 0.015), M: (dob, 0.015), P: (pel, 0.005)},
                angulo_duro={A: 30, L: 30}, suavizar={P: 3, V: 1, M: 1, A: 0, L: 0}, banda=2.0, eps_normal=0.004)


def glacial_cabeca(variante):
    """Cabeça adulta realista e bem marcada: crânio alongado, mandíbula
    angulosa, maçãs altas com faces cavadas, arco das sobrancelhas, nariz de
    dorso reto, lábios definidos, olhos luminosos, orelhas pontudas e cabelos
    de lâminas de cristal (curtos penteados para trás ou longos).
    Pivô na base do pescoço; o queixo fica em y~0.06, o topo em y~0.31."""
    m = Modelo(["pele", "cabelo", "luz", "adorno"])
    P, H, L, A = "pele", "cabelo", "luz", "adorno"
    fem = variante == 1
    j = 0.92 if fem else 1.0
    m.cone(P, (0, -0.07, 0.012), (0, 0.09, 0.004), 0.048 if not fem else 0.043, 0.042 if not fem else 0.038)
    for sx in (-1, 1):
        m.cone(P, (0.012 * sx, -0.03, -0.035), (0.04 * sx, 0.085, 0.008), 0.011, 0.009, k=0.006)
    # crânio
    m.elipsoide(P, (0, 0.2, 0.022), (0.079, 0.1, 0.1), k=0.0)
    # massa facial angulosa: elipsoide recortado por planos (mandíbula,
    # queixo e faces cavadas) — arestas suaves mas definidas
    m.elipsoide(P, (0, 0.14, -0.035), (0.07 * j, 0.1, 0.074), op=TEMP_INICIO)
    for sx in (-1, 1):
        # linha da mandíbula (do ângulo ao queixo)
        m.plano(P, nz((0.78 * sx, -0.55, -0.3)), (0.05 * j * sx, 0.075, -0.02), k=0.006, op=TEMP_INTERSECTAR)
        # face cavada sob a maçã
        m.plano(P, nz((0.62 * sx, -0.12, -0.78)), (0.041 * j * sx, 0.122, -0.074), k=0.01, op=TEMP_INTERSECTAR)
    m.plano(P, nz((0, -0.85, -0.53)), (0, 0.06, -0.083), k=0.005, op=TEMP_INTERSECTAR)
    m.gravar(P, 0.012)
    m.caixa(P, (0, 0.066, -0.084), (0.019 * j, 0.012, 0.008), arred=0.006, k=0.012, rot=rot_euler(x=-25))
    for sx in (-1, 1):
        m.elipsoide(P, (0.05 * j * sx, 0.096, -0.005), (0.014, 0.026, 0.026), k=0.012)
    # maçãs do rosto (arestas), arco das sobrancelhas, têmporas
    for sx in (-1, 1):
        m.cone(P, (0.026 * sx, 0.151, -0.086), (0.068 * sx, 0.162, -0.035), 0.0105, 0.009, k=0.008)
        m.cone(P, (0.008 * sx, 0.188, -0.093), (0.056 * sx, 0.195, -0.07), 0.0095, 0.0075, k=0.007)
        m.elipsoide(P, (0.072 * sx, 0.19, -0.03), (0.018, 0.028, 0.028), k=0.012, op=SUBTRAIR)
    m.elipsoide(P, (0, 0.188, -0.092), (0.018, 0.009, 0.01), k=0.008)
    # órbitas e olhos luminosos, pálpebras de aresta viva
    for sx in (-1, 1):
        c = np.array([0.031 * sx, 0.168, -0.086])
        m.elipsoide(P, c + np.array([0, 0.002, -0.004]), (0.019, 0.011, 0.016), k=0.006, op=SUBTRAIR)
        m.esfera(L, c + np.array([0, 0, 0.004]), 0.0115)
        m.elipsoide(P, c + np.array([0, 0.0072, -0.0045]), (0.0155, 0.0052, 0.0115), k=0.002, rot=rot_euler(x=-12))
        m.elipsoide(P, c + np.array([0, -0.0072, -0.003]), (0.014, 0.0042, 0.0105), k=0.002)
        m.elipsoide(P, c + np.array([0.0, -0.016, -0.002]), (0.013, 0.004, 0.008), k=0.004)
    # nariz: dorso reto em quilha, ponta, asas e narinas
    m.lamina(P, (0, 0.137, -0.113), (0, 0.19, -0.093), 0.012, 0.0085, (1, 0, 0), k=0.006)
    m.elipsoide(P, (0, 0.136, -0.112), (0.0095, 0.009, 0.0095), k=0.005)
    for sx in (-1, 1):
        m.elipsoide(P, (0.011 * sx, 0.131, -0.103), (0.008, 0.0068, 0.0082), k=0.004)
        m.esfera(P, (0.0068 * sx, 0.127, -0.108), 0.0033, k=0.0015, op=SUBTRAIR)
    # boca: filtro, arco do cupido, lábios e comissuras
    m.caixa(P, (0, 0.118, -0.102), (0.0045, 0.008, 0.003), k=0.003, op=SUBTRAIR)
    for sx in (-1, 1):
        m.cone(P, (0.0035 * sx, 0.1095, -0.1045), (0.021 * sx, 0.105, -0.097), 0.0032, 0.0022, k=0.003)
    m.elipsoide(P, (0, 0.1075, -0.1), (0.021, 0.0052, 0.009), k=0.003)
    m.elipsoide(P, (0, 0.0975, -0.097), (0.0182, 0.0066 if fem else 0.0058, 0.0092), k=0.003)
    m.caixa(P, (0, 0.1025, -0.106), (0.022, 0.0008, 0.01), k=0.0008, op=SUBTRAIR)
    for sx in (-1, 1):
        m.esfera(P, (0.022 * sx, 0.102, -0.092), 0.0032, k=0.003, op=SUBTRAIR)
    m.caixa(P, (0, 0.086, -0.096), (0.012, 0.0035, 0.004), k=0.004, op=SUBTRAIR)
    # orelhas longas e pontudas, de borda viva
    for sx in (-1, 1):
        R = rot_euler(y=-18 * sx, z=20 * sx, x=-25)
        m.elipsoide(P, (0.077 * sx, 0.16, 0.012), (0.0065, 0.034, 0.018), rot=R, k=0.006)
        m.lamina(P, (0.079 * sx, 0.17, 0.016), (0.104 * sx, 0.236, 0.052), 0.012, 0.004, (0, 0, 1), k=0.004)
        m.elipsoide(P, (0.081 * sx, 0.162, 0.008), (0.004, 0.022, 0.01), rot=R, k=0.002, op=SUBTRAIR)
    # diadema de placas de cristal
    for jj in range(11):
        a = math.radians(-100 + jj * 20)
        p = np.array([math.sin(a) * 0.083, 0.232 + 0.02 * (1 - math.cos(a)), 0.012 - math.cos(a) * 0.106])
        nrm = nz(np.array([math.sin(a) / 0.083, 0.15, -math.cos(a) / 0.106]))
        tg = nz(np.cross((0, 1, 0), nrm))
        m.caixa(A, p, (0.0125, 0.006, 0.003), rot=np.stack([tg, nz(np.cross(nrm, tg)), nrm], axis=1))
    lanca(m, A, (0, 0.226, -0.094), (0, 1, -0.25), 0.008, 0.045, lados=4, ponta=0.03, enterrar=0.005, bisel=0.0005, sem=5)
    m.octaedro(L, (0, 0.226, -0.1), 0.0085)
    # cabelos de cristal: mechas-lâmina nascendo do couro cabeludo
    rng = np.random.default_rng(1601 + variante)
    C0 = np.array([0, 0.2, 0.022])
    raios = np.array([0.079, 0.1, 0.1])
    n_m = 58 if fem else 44
    for i in range(n_m):
        th = rng.uniform(0.05, 1.05) if not fem else rng.uniform(0.05, 1.45)
        ph = rng.uniform(-math.pi * 0.95, math.pi * 0.95) if fem else rng.uniform(-math.pi * 0.85, math.pi * 0.85)
        dirn = np.array([math.sin(th) * math.sin(ph), math.cos(th), math.sin(th) * math.cos(ph)])
        raiz = C0 + dirn * raios * 0.97
        if raiz[2] < -0.07 and raiz[1] < 0.27:
            continue
        tras = np.array([0.0, 0.0, 1.0])
        if fem:
            comp = rng.uniform(0.18, 0.32)
            p1 = raiz + nz(dirn * 0.5 + tras * 0.8) * 0.06
            p2 = p1 + nz(np.array([dirn[0] * 0.4, -0.6, 0.7])) * comp * 0.5
            p3 = p2 + nz(np.array([dirn[0] * 0.3, -1.0, 0.15])) * comp * 0.6
            pts = [raiz, p1, p2, p3]
            larg = [0.015, 0.013, 0.0095]
        else:
            comp = rng.uniform(0.07, 0.13)
            p1 = raiz + nz(dirn * 0.6 + tras * 0.7) * comp * 0.6
            p2 = p1 + nz(dirn * 0.2 + tras + np.array([0, -0.25, 0])) * comp * 0.6
            pts = [raiz, p1, p2]
            larg = [0.015, 0.0105]
        for a, b, w in zip(pts[:-1], pts[1:], larg):
            m.lamina(H, a, b, w, w * 0.34, perp(b - a, dirn), k=0.002)
    pel = relevo_gelo(amp=0.0004, freq=60.0, faceta=0.0006, faceta_freq=75.0, sem=1611)
    y0 = -0.24 if fem else -0.09
    return dict(modelo=m, bmin=(-0.15, y0, -0.135), bmax=(0.15, 0.36, 0.3 if fem else 0.22), passo=0.0021 * FATOR,
                alvos={P: tri(20000), H: tri(11000 if fem else 8000), L: tri(500), A: tri(2400)},
                extra={P: (pel, 0.003)}, angulo_duro={H: 26, A: 30}, suavizar={P: 3, H: 0, A: 0, L: 1},
                banda=2.0, eps_normal=0.0025)


def prisao():
    """Bloco de gelo partido (raio ~2.8) que guarda três Glaciais (montados no
    jogo), garras da Legião em cima e embaixo e emissores vermelhos."""
    m = Modelo(["gelo", "metal", "escuro", "alerta"])
    G, M, E, A = "gelo", "metal", "escuro", "alerta"
    rng = np.random.default_rng(1001)
    poliedro(m, G, nuvem(30, (2.6, 2.85, 2.25), rng, (0, 0.0, 0)), k=0.02)
    degraus(m, G, (0, 0, 0), 2.6, 5, rng, prof=0.1)
    lascar(m, G, (0, 0, 0), 6, 0.16, 0.9, rng, k=0.0, inclinar=20, tmax=4.0)
    for sy, y in ((1, 2.7), (-1, -2.75)):
        prisma_conico(m, M, (0, y - 0.32, 0), (0, y + 0.32, 0), 1.4, 1.25, lados=8, gira=math.pi / 8)
        prisma_conico(m, E, (0, y + 0.3 * sy - 0.18, 0), (0, y + 0.3 * sy + 0.18, 0), 0.95, 0.9, lados=8)
        prisma_conico(m, E, (0, y - 0.12, 0), (0, y + 0.12, 0), 1.5, 1.5, lados=8, gira=math.pi / 8)
        for jj in range(4):
            a = jj * math.pi / 2 + math.pi / 4
            d = np.array([math.cos(a), 0, math.sin(a)])
            raiz = np.array([0, y, 0]) + d * 1.1
            meio = raiz + d * 0.9 - np.array([0, 0.75 * sy, 0])
            ponta = meio - d * 0.45 - np.array([0, 0.55 * sy, 0])
            prisma_conico(m, M, raiz, meio, 0.22, 0.17, lados=6)
            lanca(m, M, meio, ponta - meio, 0.17, np.linalg.norm(ponta - meio), lados=6, ponta=0.4, enterrar=0.1, bisel=0.005)
            m.octaedro(E, meio, 0.27)
            m.caixa(A, raiz + d * 0.25 + np.array([0, 0.2 * sy, 0]), (0.09, 0.05, 0.09), rot=rot_euler(y=-math.degrees(a)))
        prisma_conico(m, A, (0, y + 0.3 * sy, 0), (0, y + 0.72 * sy, 0), 0.06, 0.04, lados=6)
    # olhal do topo (prende a corrente)
    m.toro(M, (0, 3.45, 0), 0.32, 0.09, rot=rot_euler(z=90))
    relg = relevo_gelo(amp=0.012, freq=1.5, faceta=0.07, faceta_freq=0.9, fendas=0.05, fendas_freq=0.8, fendas_larg=0.02, sem=101)
    return dict(modelo=m, bmin=(-3.4, -3.5, -3.1), bmax=(3.4, 3.7, 3.1), passo=0.022 * FATOR,
                alvos={G: tri(10000), M: tri(9000), E: tri(5000), A: tri(800)},
                extra={G: (relg, 0.2)}, angulo_duro={M: 38, E: 38, G: 26, A: 30}, suavizar={G: 1, M: 1, E: 1, A: 0},
                banda=2.0, eps_normal=0.03)


def corrente():
    """Corrente da prisão: elos de y=0 até y=20."""
    m = Modelo(["metal"])
    M = "metal"
    for jj in range(34):
        y = 0.3 + jj * 0.58
        m.toro_eli(M, (0, y, 0), 0.16, 0.34, 0.07, rot=rot_euler(x=90, y=90 * (jj % 2)))
    return dict(modelo=m, bmin=(-0.4, -0.2, -0.4), bmax=(0.4, 20.4, 0.4), passo=0.018 * FATOR,
                alvos={M: tri(9000)}, banda=2.0)


# =============================================================================
#  INIMIGOS
# =============================================================================
def morcego_corpo():
    """Morcego de cristal: corpo de gelo lapidado (poliedros), orelhas-lâmina,
    olhos de gema e espinhos de cristal no dorso. Frente -Z, ~1.3 m."""
    m = Modelo(["gelo", "cristal", "olho", "luz"])
    G, C, O, L = "gelo", "cristal", "olho", "luz"
    rng = np.random.default_rng(201)
    lasca(m, G, (0, 0, 0.1), (0.3, 0.27, 0.5), rng, n=20, k=0.004)
    lasca(m, G, (0, 0.05, -0.3), (0.32, 0.29, 0.3), rng, n=16, k=0.004, k_unir=0.012)
    lasca(m, G, (0, 0.12, -0.62), (0.21, 0.19, 0.21), rng, n=16, k=0.004, k_unir=0.012)
    lasca(m, G, (0, 0.04, -0.82), (0.12, 0.09, 0.15), rng, n=12, k=0.003, k_unir=0.009)
    m.caixa(G, (0, -0.07, -0.8), (0.085, 0.035, 0.12), rot=rot_euler(x=8), op=SUBTRAIR)
    for sx in (-1, 1):
        lanca(m, C, (0.05 * sx, -0.0, -0.86), (0.02 * sx, -1, -0.1), 0.025, 0.16, lados=4, ponta=0.13, enterrar=0.03, bisel=0.001, sem=3 + sx)
        m.lamina(C, (0.12 * sx, 0.22, -0.6), (0.34 * sx, 0.7, -0.48), 0.11, 0.03, (0, 0, 1), k=0.0)
        m.lamina(C, (0.09 * sx, 0.24, -0.52), (0.19 * sx, 0.57, -0.3), 0.06, 0.022, (0, 0, 1), k=0.0)
        m.octaedro(O, (0.1 * sx, 0.17, -0.8), 0.045, rot=rot_euler(y=-25 * sx, z=45))
    for j in range(5):
        z = -0.3 + j * 0.16
        m.lamina(C, (0, 0.24 - j * 0.02, z), (0, 0.5 - j * 0.04, z + 0.13), 0.06, 0.025, (0, 0, 1), k=0.0)
    for sx in (-1, 1):
        prisma_conico(m, G, (0.12 * sx, -0.16, 0.38), (0.16 * sx, -0.32, 0.62), 0.06, 0.035, lados=5)
        for f in (-1, 0, 1):
            lanca(m, C, (0.16 * sx, -0.32, 0.62), (0.04 * f, -0.08, 0.08), 0.018, 0.12, lados=4, ponta=0.1, enterrar=0.02,
                  bisel=0.001, sem=11 + f)
    m.lamina(C, (0, 0.02, 0.5), (0, -0.05, 0.98), 0.08, 0.026, (1, 0, 0), k=0.0)
    m.lamina(L, (0, -0.17, -0.42), (0, -0.15, 0.05), 0.06, 0.02, (1, 0, 0), k=0.0)
    relg = relevo_gelo(amp=0.003, freq=8.0, faceta=0.014, faceta_freq=8.0, sem=201)
    return dict(modelo=m, bmin=(-0.6, -0.55, -1.05), bmax=(0.6, 0.85, 1.1), passo=0.008 * FATOR,
                alvos={G: tri(9000), C: tri(5000), O: tri(300), L: tri(300)}, extra={G: (relg, 0.04)},
                angulo_duro={C: 28, G: 26, O: 30, L: 30}, suavizar={G: 1, C: 0, O: 0, L: 0}, banda=2.0)


def morcego_asa():
    """Asa direita (x > 0) em coordenadas do pivô (raiz da asa): ossos de
    cristal facetados e membrana de gelo de bordo serrilhado."""
    m = Modelo(["membrana", "cristal"])
    W, C = "membrana", "cristal"
    ombro = np.array([0.0, 0.0, 0.0])
    punho = np.array([0.95, 0.18, -0.12])
    dedos = [np.array([2.2, 0.32, -0.05]), np.array([1.9, 0.1, 0.55]), np.array([1.25, -0.02, 0.8])]
    prisma_conico(m, C, ombro, punho, 0.07, 0.045, lados=5)
    for i, dd in enumerate(dedos):
        lanca(m, C, punho, dd - punho, 0.035, np.linalg.norm(dd - punho), lados=4, ponta=np.linalg.norm(dd - punho) * 0.8,
              enterrar=0.03, bisel=0.001, sem=21 + i)
    lanca(m, C, punho, (0.12, 0.25, -0.12), 0.04, 0.32, lados=4, ponta=0.26, enterrar=0.03, bisel=0.001, sem=29)
    pts = [ombro, punho, dedos[0], dedos[1], dedos[2], np.array([0.25, -0.05, 0.6])]
    c = sum(pts) / len(pts)
    m.esfera(W, c, 2.0, op=TEMP_INICIO)
    n = nz(np.cross(punho - ombro, dedos[1] - ombro))
    if n[1] < 0:
        n = -n
    m.plano(W, n, c + n * 0.012, op=TEMP_INTERSECTAR)
    m.plano(W, -n, c - n * 0.012, op=TEMP_INTERSECTAR)
    for a, b in zip(pts, pts[1:] + pts[:1]):
        e = b - a
        fora = nz(np.cross(e, n))
        if np.dot(fora, a - c) < 0:
            fora = -fora
        m.plano(W, fora, a, op=TEMP_INTERSECTAR)
    # bordo de fuga serrilhado: entalhes em V entre os dedos
    for a, b in ((dedos[0], dedos[1]), (dedos[1], dedos[2]), (dedos[2], pts[5])):
        for t in (0.3, 0.7):
            p = a + (b - a) * t
            fora = nz(p - c)
            m.octaedro(W, p + fora * 0.05, 0.2, rot=base_y(n, fora) @ rot_euler(y=45), op=TEMP_SUBTRAIR)
    m.gravar(W, 0.0)
    return dict(modelo=m, bmin=(-0.15, -0.3, -0.4), bmax=(2.4, 0.6, 1.05), passo=0.006 * FATOR,
                alvos={W: tri(3500), C: tri(3000)}, angulo_duro={C: 28, W: 45}, suavizar={W: 0, C: 0}, banda=2.0)


def serpe_cabeca():
    """Serpe de gelo: cabeça de dragão lapidada, placas de cristal nas
    sobrancelhas e no focinho, chifres facetados e boca aberta com presas.
    Pivô na nuca (0,0,0); focinho em z ~ -2.1."""
    m = Modelo(["escamas", "cristal", "olho", "luz", "dente"])
    S, C, O, L, D = "escamas", "cristal", "olho", "luz", "dente"
    rng = np.random.default_rng(301)
    lasca(m, S, (0, 0.12, -0.55), (0.48, 0.42, 0.7), rng, n=24, k=0.006)
    lasca(m, S, (0, 0.08, -1.3), (0.34, 0.26, 0.72), rng, n=18, k=0.006, k_unir=0.024)
    lasca(m, S, (0, 0.05, -1.85), (0.22, 0.17, 0.32), rng, n=14, k=0.005, k_unir=0.018)
    m.plano(S, (0, -1, 0), (0, -0.08, 0), k=0.02, op=INTERSECTAR)
    # mandíbula inferior aberta (cunha)
    m.caixa(S, (0, -0.33, -1.1), (0.27, 0.09, 0.78), rot=rot_euler(x=-14), op=TEMP_INICIO)
    for sx in (-1, 1):
        m.plano(S, nz((0.9 * sx, 0, -0.35)), (0.08 * sx, -0.3, -1.85), op=TEMP_INTERSECTAR)
    m.gravar(S, 0.04)
    m.caixa(L, (0, -0.2, -1.05), (0.18, 0.03, 0.5), rot=rot_euler(x=-8))
    for sx in (-1, 1):
        # placas da sobrancelha e da bochecha
        m.lamina(C, (0.2 * sx, 0.36, -1.15), (0.36 * sx, 0.5, -0.2), 0.16, 0.05, (0, 1, 0), k=0.0)
        m.lamina(C, (0.28 * sx, 0.0, -1.2), (0.52 * sx, 0.05, -0.1), 0.12, 0.04, (0, 1, 0), k=0.0)
        m.octaedro(O, (0.27 * sx, 0.22, -1.02), 0.075, rot=rot_euler(y=-20 * sx, z=45) @ rot_euler(x=30))
        lanca(m, C, (0.22 * sx, 0.35, -0.6), (0.33 * sx, 0.4, 1.0), 0.11, 1.25, lados=5, ponta=0.9, enterrar=0.15, bisel=0.002, sem=40 + sx)
        lanca(m, C, (0.3 * sx, 0.2, -0.35), (0.45 * sx, -0.05, 0.6), 0.07, 0.85, lados=5, ponta=0.6, enterrar=0.1, bisel=0.002, sem=43 + sx)
        for jj in range(5):
            z = -1.7 + jj * 0.17
            lanca(m, D, (0.17 * sx * (1 - jj * 0.05), -0.02, z), (0, -1, 0.1), 0.03, 0.2, lados=4, ponta=0.17, enterrar=0.03, bisel=0.001, sem=50 + jj)
            lanca(m, D, (0.17 * sx, -0.28, z + 0.06), (0, 1, 0), 0.026, 0.15, lados=4, ponta=0.13, enterrar=0.03, bisel=0.001, sem=60 + jj)
    for jj in range(4):
        z = -1.75 + jj * 0.3
        m.lamina(C, (0, 0.2 + jj * 0.04, z), (0, 0.33 + jj * 0.05, z + 0.32), 0.07, 0.03, (0, 0, 1), k=0.0)
    for jj in range(4):
        z = -0.55 + jj * 0.25
        m.lamina(C, (0, 0.45 - jj * 0.03, z), (0, 0.88 - jj * 0.06, z + 0.32), 0.1, 0.04, (0, 0, 1), k=0.0)
    prisma_conico(m, S, (0, 0.05, -0.4), (0, 0, 0.35), 0.44, 0.38, lados=8, gira=math.pi / 8)
    m.escamas(S, (0, 0, 0.35), 18, 0.12, 0.036, -0.2, 0.8, 1.6, rot=rot_euler(x=-90))
    relg = relevo_gelo(amp=0.004, freq=6.0, faceta=0.022, faceta_freq=6.5, sem=301)
    return dict(modelo=m, bmin=(-1.0, -0.6, -2.3), bmax=(1.0, 1.3, 1.1), passo=0.011 * FATOR,
                alvos={S: tri(15000), C: tri(6000), O: tri(200), L: tri(300), D: tri(2000)},
                extra={S: (relg, 0.05)}, angulo_duro={S: 30, C: 28, O: 30, D: 30, L: 30},
                suavizar={S: 1, C: 0, O: 0, L: 0, D: 0}, banda=2.0)


def serpe_gomo(i):
    """Gomo do corpo da serpe: prisma octogonal de escamas com quilha de
    lâminas; pivô na junta da frente, corpo até z = +L."""
    m = Modelo(["escamas", "cristal"])
    S, C = "escamas", "cristal"
    R = [0.38, 0.32, 0.25][i]
    R2 = [0.32, 0.25, 0.12][i]
    L = 1.15
    prisma_conico(m, S, (0, 0, -R * 0.6), (0, 0, L), R, R2, lados=8, gira=math.pi / 8)
    # aba de sobreposição na traseira (esconde a junta com o próximo gomo)
    prisma_conico(m, S, (0, 0, L - 0.25), (0, 0, L - 0.02), R2 * 1.18, R2 * 1.05, lados=8, gira=math.pi / 8)
    m.escamas(S, (0, 0, 0), 16, L / 6, 0.16 * math.tau * R / 16, -R, L + R2, R + L + 0.5, rot=rot_euler(x=-90))
    for jj in range(3):
        z = 0.15 + jj * 0.37
        rr = R + (R2 - R) * z / L
        m.lamina(C, (0, rr * 0.8, z), (0, rr + 0.34 - i * 0.06, z + 0.3), 0.08 - i * 0.012, 0.035, (0, 0, 1), k=0.0)
        for sx in (-1, 1):
            m.lamina(C, (rr * 0.85 * sx, 0, z + 0.1), ((rr + 0.14) * sx, -0.02, z + 0.32), 0.04, 0.02, (0, 1, 0), k=0.0)
    if i == 2:
        for a in (-35, -15, 0, 15, 35):
            d = rot_euler(y=a) @ np.array([0, 0, 1.0])
            m.lamina(C, (0, 0, L - 0.05), np.array([0, 0, L]) + d * 0.7 + np.array([0, 0.05, 0]), 0.07, 0.022, (0, 1, 0), k=0.0)
    return dict(modelo=m, bmin=(-0.7, -0.6, -0.6), bmax=(0.7, 0.9, L + 0.95), passo=0.009 * FATOR,
                alvos={S: tri(6000), C: tri(2000)}, angulo_duro={S: 32, C: 28}, suavizar={S: 1, C: 0}, banda=2.0)


def golem_torso():
    """Golem: tronco de rocha partida com cristais de gelo nos ombros e
    costas, braços maciços (punhos de gelo) e olho aceso. Pivô na cintura."""
    m = Modelo(["rocha", "gelo", "olho", "luz"])
    R_, G, O, L = "rocha", "gelo", "olho", "luz"
    rng = np.random.default_rng(1201)
    poliedro(m, R_, nuvem(24, (1.5, 1.25, 1.1), rng, (0, 1.3, 0)), k=0.03)
    poliedro(m, R_, nuvem(16, (1.0, 0.7, 0.8), rng, (0, 0.4, 0.1)), k=0.03, k_unir=0.024)
    poliedro(m, R_, nuvem(16, (0.55, 0.45, 0.5), rng, (0, 2.55, -0.35)), k=0.02, k_unir=0.015)
    m.caixa(R_, (0, 2.55, -0.85), (0.38, 0.08, 0.3), op=SUBTRAIR)
    m.caixa(O, (0, 2.55, -0.74), (0.3, 0.05, 0.08))
    for sx in (-1, 1):
        sh = np.array([1.6 * sx, 1.9, 0])
        poliedro(m, R_, nuvem(14, (0.65, 0.6, 0.6), rng, sh), k=0.02, k_unir=0.024)
        cot = np.array([2.05 * sx, 0.6, -0.35])
        prisma_conico(m, R_, sh, cot, 0.5, 0.42, lados=6, gira=rng.uniform(0, 1))
        poliedro(m, R_, nuvem(10, (0.5, 0.45, 0.5), rng, cot), k=0.02, k_unir=0.018)
        punho_ = np.array([2.1 * sx, -0.75, -0.55])
        prisma_conico(m, R_, cot, punho_, 0.42, 0.5, lados=6, gira=rng.uniform(0, 1))
        poliedro(m, G, nuvem(16, (0.62, 0.6, 0.62), rng, punho_ + np.array([0, -0.25, 0])), k=0.008)
        for jj in range(4):
            e = nz(np.array([0.5 * sx, 1.0, 0.0]) + rng.normal(size=3) * 0.35)
            lanca(m, G, sh + np.array([0, 0.3, 0.1]) + rng.normal(size=3) * 0.15, e, rng.uniform(0.12, 0.22),
                  rng.uniform(0.6, 1.2), lados=6, gira=rng.uniform(0, 1), bisel=0.004, sem=int(rng.integers(1 << 30)))
    for jj in range(7):
        e = nz(np.array([0, 0.7, 1.0]) + rng.normal(size=3) * 0.35)
        lanca(m, G, np.array([0, 1.7, 0.6]) + rng.normal(size=3) * 0.25, e, rng.uniform(0.14, 0.26),
              rng.uniform(0.8, 1.6), lados=6, gira=rng.uniform(0, 1), bisel=0.004, sem=int(rng.integers(1 << 30)))
    # fenda de energia no peito
    m.caixa(R_, (0, 1.3, -1.1), (0.35, 0.5, 0.25), rot=rot_euler(z=8), op=SUBTRAIR)
    m.octaedro(L, (0, 1.3, -0.92), 0.32, rot=rot_euler(z=8))
    relr = mar.relevo_rocha(amp=0.02, freq=1.6, oit=3, sem=1205, torcer=0.5, crista=0.03, crista_freq=1.5,
                            fenda=0.05, fenda_larg=0.02, fenda_freq=0.9, fenda_sumir=0.2, faceta=0.05, faceta_freq=1.4)
    relg = relevo_gelo(amp=0.005, freq=4.0, faceta=0.02, faceta_freq=4.0, sem=1207)
    return dict(modelo=m, bmin=(-3.0, -1.7, -1.6), bmax=(3.0, 3.6, 2.4), passo=0.02 * FATOR,
                alvos={R_: tri(18000), G: tri(10000), O: tri(200), L: tri(200)},
                extra={R_: (relr, 0.2), G: (relg, 0.05)}, angulo_duro={G: 26, R_: 32, O: 30, L: 30},
                suavizar={R_: 1, G: 0, O: 0, L: 0}, banda=2.5, eps_normal=0.03)


def golem_quadril():
    m = Modelo(["rocha", "gelo"])
    R_, G = "rocha", "gelo"
    rng = np.random.default_rng(1211)
    poliedro(m, R_, nuvem(16, (1.2, 0.55, 0.8), rng, (0, 0, 0)), k=0.02)
    for sx in (-1, 1):
        poliedro(m, R_, nuvem(12, (0.5, 0.5, 0.5), rng, (0.9 * sx, -0.1, 0)), k=0.02, k_unir=0.018)
    for jj in range(3):
        e = nz(np.array([rng.uniform(-0.5, 0.5), 0.3, 1.0]))
        lanca(m, G, np.array([rng.uniform(-0.5, 0.5), 0.1, 0.5]), e, 0.13, rng.uniform(0.4, 0.7), lados=6,
              gira=rng.uniform(0, 1), bisel=0.004, sem=int(rng.integers(1 << 30)))
    relr = mar.relevo_rocha(amp=0.02, freq=1.8, oit=3, sem=1213, torcer=0.5, crista=0.02, fenda=0.04, fenda_freq=1.0, faceta=0.04)
    return dict(modelo=m, bmin=(-1.7, -1.0, -1.2), bmax=(1.7, 0.9, 1.5), passo=0.018 * FATOR,
                alvos={R_: tri(6000), G: tri(1500)}, extra={R_: (relr, 0.2)}, angulo_duro={G: 26, R_: 32},
                suavizar={R_: 1, G: 0}, banda=2.5, eps_normal=0.03)


def golem_coxa():
    """Coxa direita: pivô no quadril, desce até o joelho em (0,-2.0,-0.3)."""
    m = Modelo(["rocha", "gelo"])
    R_, G = "rocha", "gelo"
    rng = np.random.default_rng(1221)
    poliedro(m, R_, nuvem(16, (0.62, 1.1, 0.62), rng, (0, -0.95, -0.12)), k=0.02)
    poliedro(m, R_, nuvem(12, (0.5, 0.5, 0.5), rng, (0, -2.0, -0.3)), k=0.02, k_unir=0.018)
    poliedro(m, R_, nuvem(12, (0.52, 0.5, 0.52), rng, (0, 0, 0)), k=0.02, k_unir=0.018)
    poliedro(m, G, nuvem(12, (0.4, 0.3, 0.4), rng, (0.15, -1.1, -0.55)), k=0.006)
    relr = mar.relevo_rocha(amp=0.02, freq=1.8, oit=3, sem=1223, torcer=0.5, crista=0.02, fenda=0.04, fenda_freq=1.0, faceta=0.04)
    return dict(modelo=m, bmin=(-1.0, -2.7, -1.1), bmax=(1.0, 0.7, 0.9), passo=0.016 * FATOR,
                alvos={R_: tri(5000), G: tri(1000)}, extra={R_: (relr, 0.2)}, angulo_duro={G: 26, R_: 32},
                suavizar={R_: 1, G: 0}, banda=2.5, eps_normal=0.03)


def golem_canela():
    """Canela + pé: pivô no joelho; o pé assenta em y=-2.05 (com a coxa: 4.3)."""
    m = Modelo(["rocha", "gelo"])
    R_, G = "rocha", "gelo"
    rng = np.random.default_rng(1231)
    poliedro(m, R_, nuvem(16, (0.5, 1.0, 0.5), rng, (0, -0.95, 0.15)), k=0.02)
    poliedro(m, R_, nuvem(12, (0.46, 0.46, 0.46), rng, (0, 0, 0)), k=0.02, k_unir=0.018)
    poliedro(m, R_, nuvem(16, (0.7, 0.32, 1.0), rng, (0, -1.85, -0.1)), k=0.02, k_unir=0.024)
    for f in (-1, 0, 1):
        lanca(m, G, np.array([0.3 * f, -1.95, -0.8]), nz((0.2 * f, -0.15, -1)), 0.12, 0.45, lados=5, ponta=0.3,
              gira=0.3 * f, bisel=0.003, sem=70 + f)
    m.plano(R_, (0, -1, 0), (0, -2.05, 0), k=0.0, op=INTERSECTAR)
    m.plano(G, (0, -1, 0), (0, -2.05, 0), k=0.0, op=INTERSECTAR)
    relr = mar.relevo_rocha(amp=0.02, freq=1.8, oit=3, sem=1233, torcer=0.5, crista=0.02, fenda=0.04, fenda_freq=1.0, faceta=0.04)
    return dict(modelo=m, bmin=(-1.0, -2.2, -1.5), bmax=(1.0, 0.6, 1.0), passo=0.016 * FATOR,
                alvos={R_: tri(5500), G: tri(1200)}, extra={R_: (relr, 0.2)}, angulo_duro={G: 26, R_: 32},
                suavizar={R_: 1, G: 0}, banda=2.5, eps_normal=0.03)


def torre_base():
    """Base da torre de gelo: monte de gelo partido com anel de ancoragem
    da Legião. Pivô no chão; a cabeça gira em (0, 2.6, 0)."""
    m = Modelo(["gelo", "metal", "escuro", "luz"])
    G, M, E, L = "gelo", "metal", "escuro", "luz"
    rng = np.random.default_rng(1301)
    lasca(m, G, (0, 0.2, 0), (2.2, 1.4, 2.0), rng, n=24)
    lasca(m, G, (0, 1.3, 0), (1.2, 1.4, 1.2), rng, n=16, k_unir=0.03)
    for jj in range(6):
        a = jj * math.tau / 6 + 0.3
        e = nz((math.cos(a), 0.9, math.sin(a)))
        lanca(m, G, np.array([math.cos(a) * 1.3, 0.5, math.sin(a) * 1.3]), e, 0.2, rng.uniform(0.8, 1.5), lados=6,
              gira=a, bisel=0.004, sem=int(rng.integers(1 << 30)))
    m.plano(G, (0, -1, 0), (0, -0.4, 0), k=0.0, op=INTERSECTAR)
    prisma_conico(m, M, (0, 1.92, 0), (0, 2.48, 0), 1.1, 1.0, lados=8, gira=math.pi / 8)
    prisma_conico(m, E, (0, 1.85, 0), (0, 2.55, 0), 0.72, 0.68, lados=8)
    for jj in range(6):
        a = jj * math.tau / 6
        d = np.array([math.cos(a), 0, math.sin(a)])
        lanca(m, M, np.array([0, 2.1, 0]) + d * 0.95, d * 0.5 - np.array([0, 0.8, 0]), 0.12, 0.95, lados=4, ponta=0.4,
              enterrar=0.05, bisel=0.002, sem=80 + jj)
        m.caixa(L, np.array([0, 2.35, 0]) + d * 1.08, (0.06, 0.05, 0.06), rot=rot_euler(y=-math.degrees(a)))
    relg = relevo_gelo(amp=0.012, freq=1.6, faceta=0.05, faceta_freq=1.3, fendas=0.03, fendas_freq=1.0, fendas_larg=0.015, sem=1303)
    return dict(modelo=m, bmin=(-2.8, -0.5, -2.7), bmax=(2.8, 2.8, 2.7), passo=0.018 * FATOR,
                alvos={G: tri(10000), M: tri(3500), E: tri(1500), L: tri(200)}, extra={G: (relg, 0.15)},
                angulo_duro={M: 38, E: 38, G: 26, L: 30}, suavizar={G: 1, M: 1, E: 1, L: 0}, banda=2.0)


def torre_cabeca():
    """Cabeça da torre: agulha de cristal (canhão, aponta para -Z) cercada de
    cristais menores, núcleo lapidado e colar metálico."""
    m = Modelo(["cristal", "metal", "nucleo"])
    C, M, N = "cristal", "metal", "nucleo"
    rng = np.random.default_rng(1311)
    m.octaedro(N, (0, 0.2, 0), 0.5, rot=rot_euler(y=45))
    lanca(m, C, (0, 0.2, 0.9), (0, 0.05, -1), 0.3, 3.1, lados=6, ponta=0.7, gira=0.0, bisel=0.004, enterrar=0.2, sem=91)
    for jj in range(7):
        a = jj * math.tau / 7
        e = nz(np.array([math.cos(a) * 0.55, math.sin(a) * 0.55 + 0.2, -0.6]))
        lanca(m, C, np.array([math.cos(a) * 0.35, 0.2 + math.sin(a) * 0.35, 0.3]), e, 0.14, rng.uniform(0.7, 1.3),
              lados=6, gira=a, bisel=0.003, enterrar=0.2, sem=int(rng.integers(1 << 30)))
    for jj in range(4):
        a = jj * math.tau / 4 + 0.4
        e = nz(np.array([math.cos(a), 0.6, math.sin(a) * 0.4 + 0.5]))
        lanca(m, C, np.array([0, 0.2, 0.3]), e, 0.12, rng.uniform(0.6, 1.0), lados=6, gira=a, bisel=0.003,
              enterrar=0.2, sem=int(rng.integers(1 << 30)))
    prisma_conico(m, M, (0, 0.2, 0.08), (0, 0.2, 0.32), 0.66, 0.62, lados=8, gira=math.pi / 8)
    m.caixa(M, (0, 0.2, 0.2), (0.44, 0.44, 0.3), op=SUBTRAIR)
    prisma_conico(m, M, (0, -0.6, 0.25), (0, 0.1, 0.25), 0.38, 0.32, lados=8)
    return dict(modelo=m, bmin=(-1.6, -0.7, -2.6), bmax=(1.6, 1.8, 1.8), passo=0.012 * FATOR,
                alvos={C: tri(7500), M: tri(2000), N: tri(200)}, angulo_duro={C: 28, M: 38, N: 30},
                suavizar={C: 0, M: 1, N: 0}, banda=2.0)


def estilhaco():
    """Mina de estilhaços: núcleo lapidado cercado de lâminas de gelo."""
    m = Modelo(["cristal", "nucleo"])
    C, N = "cristal", "nucleo"
    m.octaedro(N, (0, 0, 0), 0.6, rot=rot_euler(x=20, y=35))
    for jj, d in enumerate(_fib(14)):
        comp = 1.0 + 0.5 * ((jj * 7) % 3) / 2.0
        lanca(m, C, d * 0.2, d, 0.14, comp, lados=6, ponta=0.4, gira=jj * 0.7, bisel=0.003, enterrar=0.1, sem=100 + jj)
    return dict(modelo=m, bmin=(-1.8, -1.8, -1.8), bmax=(1.8, 1.8, 1.8), passo=0.011 * FATOR,
                alvos={C: tri(6500), N: tri(200)}, angulo_duro={C: 28, N: 30}, suavizar={C: 0, N: 0}, banda=2.0)


def _fib(n, semente=0.0):
    out = []
    ga = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        y = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(1 - y * y)
        a = ga * i + semente
        out.append(np.array([math.cos(a) * r, y, math.sin(a) * r]))
    return out


def cometa(i):
    """Núcleo de cometa (raio ~1): crosta de rocha partida com placas de gelo
    exposto e crateras de borda viva."""
    m = Modelo(["rocha", "gelo"])
    R_, G = "rocha", "gelo"
    rng = np.random.default_rng(1401 + i)
    raios = [(1.0, 0.85, 1.1), (1.1, 0.75, 0.9), (0.9, 0.95, 1.0)][i]
    poliedro(m, R_, nuvem(28, raios, rng), k=0.01)
    for jj in range(5):
        d = nz(rng.normal(size=3))
        poliedro(m, R_, nuvem(12, (0.45, 0.4, 0.45), rng, d * 0.6), k=0.01, k_unir=0.012)
    for jj in range(4):
        d = nz(rng.normal(size=3))
        t = alcance(m, R_, (0, 0, 0), d, 2.5)
        m.esfera(R_, d * (t + 0.14), rng.uniform(0.22, 0.38), k=0.01, op=SUBTRAIR)
    for jj in range(6):
        d = nz(rng.normal(size=3))
        t = alcance(m, R_, (0, 0, 0), d, 2.5)
        poliedro(m, G, nuvem(10, (0.4, 0.4, 0.4), rng, d * (t - 0.12)), k=0.005)
        m.caixa(R_, d * (t + 0.2), (0.35, 0.35, 0.35), rot=rot_euler(*rng.uniform(0, 360, 3)), op=SUBTRAIR)
    poliedro(m, G, nuvem(20, (0.8, 0.8, 0.8), rng), k=0.005)
    relr = mar.relevo_rocha(amp=0.03, freq=2.2, oit=3, sem=1411 + i, torcer=0.6, crista=0.03, crista_freq=2.0,
                            poro=0.03, poro_freq=3.0, fenda=0.04, fenda_freq=1.2, faceta=0.05, faceta_freq=1.8)
    relg = relevo_gelo(amp=0.006, freq=3.0, faceta=0.035, faceta_freq=2.5, sem=1413 + i)
    return dict(modelo=m, bmin=(-1.6, -1.5, -1.7), bmax=(1.6, 1.5, 1.7), passo=0.013 * FATOR,
                alvos={R_: tri(6000), G: tri(3000)}, extra={R_: (relr, 0.25), G: (relg, 0.1)},
                angulo_duro={R_: 30, G: 26}, suavizar={R_: 1, G: 0}, banda=2.5)


# =============================================================================
#  CHEFE: BÓREA, A SERPENTE DO INVERNO — serpente-dragão colossal coroada
#  pela Legião. Peças em escala do modelo (o jogo multiplica pela escala do
#  chefe). Cabeça: pivô na nuca, focinho em z ~ -6.5. Mandíbula: pivô na
#  dobradiça, encaixa em (0,-0.5,-0.9) da cabeça. Gomos: pivô na junta da
#  frente, corpo para +Z. Asa: raiz na origem, abre para +X e varre para +Z.
# =============================================================================
def borea_cabeca():
    m = Modelo(["escamas", "placa", "cristal", "olho", "dente", "metal", "alerta", "luz"])
    S, P, C, O, D, M, A, L = "escamas", "placa", "cristal", "olho", "dente", "metal", "alerta", "luz"
    rng = np.random.default_rng(3001)
    lasca(m, S, (0, 0.55, -1.6), (1.55, 1.25, 1.9), rng, n=32, k=0.02)
    lasca(m, S, (0, 0.25, -3.9), (1.05, 0.75, 1.7), rng, n=24, k=0.02, k_unir=0.09)
    lasca(m, S, (0, 0.08, -5.7), (0.62, 0.48, 0.85), rng, n=16, k=0.015, k_unir=0.066)
    lasca(m, S, (0, 0.2, 0.25), (1.5, 1.4, 1.2), rng, n=22, k=0.02, k_unir=0.105)
    m.plano(S, (0, -1, 0), (0, -0.45, 0), k=0.04, op=INTERSECTAR)
    # narinas e órbitas recortadas a prumo
    for sx in (-1, 1):
        m.octaedro(S, (0.32 * sx, 0.42, -6.15), 0.17, rot=rot_euler(y=30 * sx, x=20), op=SUBTRAIR)
        m.caixa(S, (1.05 * sx, 0.84, -2.75), (0.42, 0.2, 0.55), rot=rot_euler(y=22 * sx, z=-12 * sx), op=SUBTRAIR)
        c = np.array([1.0 * sx, 0.82, -2.75])
        m.elipsoide(O, c, (0.34, 0.19, 0.5), rot=rot_euler(y=22 * sx), op=TEMP_INICIO)
        m.plano(O, nz((0, 1, 0.25)), c + np.array([0, 0.09, 0]), op=TEMP_INTERSECTAR)
        m.plano(O, nz((0, -1, 0.15)), c - np.array([0, 0.1, 0]), op=TEMP_INTERSECTAR)
        m.gravar(O)
    # placas de cristal: sobrancelhas, bochechas, quilha do focinho
    for sx in (-1, 1):
        m.lamina(P, (0.75 * sx, 1.32, -3.5), (1.45 * sx, 1.95, 0.3), 0.52, 0.18, (1, 0.25 * sx, 0), k=0.0)
        m.lamina(P, (1.1 * sx, 0.15, -3.7), (2.05 * sx, 0.3, 0.6), 0.44, 0.14, (0, 1, 0), k=0.0)
        m.lamina(P, (0.75 * sx, -0.1, -5.6), (1.15 * sx, 0.0, -3.2), 0.26, 0.1, (0, 1, 0), k=0.0)
        for jj in range(3):
            lanca(m, C, (1.35 * sx, -0.15 + jj * 0.3, -1.2 + jj * 0.4), (0.65 * sx, -0.25 + jj * 0.2, 1.0), 0.15 - jj * 0.02,
                  1.5 - jj * 0.25, lados=5, ponta=1.0, enterrar=0.3, bisel=0.005, sem=3010 + jj * 2 + sx)
    for z in np.linspace(-6.0, -2.4, 6):
        t = alcance(m, S, (0, -0.3, z), (0, 1, 0), 3.5)
        y = -0.3 + t
        m.lamina(P, (0, y - 0.12, z), (0, y + 0.38, z + 0.75), 0.22, 0.08, (0, 0, 1), k=0.0)
    # chifres de cristal varrendo para trás
    for sx in (-1, 1):
        lanca(m, C, (0.85 * sx, 1.5, -1.2), (0.45 * sx, 0.5, 1.0), 0.32, 4.4, lados=6, ponta=1.7, enterrar=0.5, bisel=0.008, sem=3030 + sx)
        lanca(m, C, (1.25 * sx, 0.9, -0.8), (0.8 * sx, 0.1, 1.0), 0.22, 2.9, lados=6, ponta=1.1, enterrar=0.4, bisel=0.006, sem=3033 + sx)
        lanca(m, C, (1.0 * sx, 0.2, -0.3), (0.7 * sx, -0.4, 1.0), 0.16, 1.9, lados=5, ponta=0.8, enterrar=0.3, bisel=0.005, sem=3036 + sx)
    # coroa da Legião: anel de placas de metal, pingentes-coroa de cristal,
    # luzes vermelhas e o brasão na testa
    for jj in range(14):
        a = jj * math.tau / 14
        p = np.array([math.sin(a) * 1.14, 1.47, -1.6 - math.cos(a) * 1.42])
        nrm = nz(np.array([math.sin(a) / 1.14, 0.25, -math.cos(a) / 1.42]))
        tg = nz(np.cross((0, 1, 0), nrm))
        R = np.stack([tg, nz(np.cross(nrm, tg)), nrm], axis=1)
        m.caixa(M, p, (0.29, 0.17, 0.07), rot=R)
        m.caixa(A, p + nrm * 0.07, (0.06, 0.04, 0.02), rot=R)
        alto = 0.9 + 1.5 * (0.5 - 0.5 * math.cos(a))
        lanca(m, C, p + np.array([0, 0.12, 0]), nz(nrm * 0.25 + np.array([0, 1.0, 0]) + np.array([0, 0, 0.25])),
              0.12 + 0.05 * (alto / 2.4), alto, lados=5, ponta=alto * 0.75, enterrar=0.2, bisel=0.004, sem=3050 + jj)
    m.octaedro(M, (0, 1.42, -3.02), 0.36, rot=rot_euler(x=-20))
    m.octaedro(A, (0, 1.42, -3.3), 0.14, rot=rot_euler(x=-20))
    for sx in (-1, 1):
        lanca(m, M, (0.55 * sx, 1.95, -0.9), (0.25 * sx, 1.0, 0.4), 0.09, 0.8, lados=6, ponta=0.0, enterrar=0.5, bisel=0.003, sem=3070 + sx)
        m.caixa(A, (0.55 * sx + 0.25 * sx * 0.62, 1.95 + 0.62, -0.9 + 0.4 * 0.62), (0.07, 0.07, 0.07), rot=rot_euler(y=45))
    # dentes superiores (presas grandes na frente)
    for sx in (-1, 1):
        for jj, z in enumerate(np.linspace(-6.05, -2.2, 10)):
            x = np.interp(z, [-6.1, -3.9, -2.2], [0.42, 0.85, 1.15]) * sx
            comp = 0.85 if jj == 1 else 0.45 + 0.1 * (jj % 2)
            lanca(m, D, (x, -0.3, z), (0.05 * sx, -1, 0.05), 0.085 if jj != 1 else 0.13, comp, lados=4, ponta=comp * 0.8,
                  enterrar=0.2, bisel=0.002, sem=3100 + jj * 2 + sx)
    m.caixa(L, (0, -0.47, -3.8), (0.55, 0.03, 2.0))
    relg = relevo_gelo(amp=0.01, freq=1.8, faceta=0.06, faceta_freq=2.2, fendas=0.025, fendas_freq=1.5, fendas_larg=0.01, sem=3001)
    return dict(modelo=m, bmin=(-3.2, -1.7, -7.0), bmax=(3.2, 4.6, 4.2), passo=0.03 * FATOR,
                alvos={S: tri(26000), P: tri(8000), C: tri(12000), O: tri(300), D: tri(3000), M: tri(5000), A: tri(800), L: tri(100)},
                extra={S: (relg, 0.12)}, angulo_duro={S: 28, P: 28, C: 28, O: 30, D: 30, M: 36, A: 30, L: 30},
                suavizar={S: 1, P: 0, C: 0, O: 0, D: 0, M: 1, A: 0, L: 0}, banda=2.0, eps_normal=0.04)


def borea_mandibula():
    m = Modelo(["escamas", "placa", "dente", "luz"])
    S, P, D, L = "escamas", "placa", "dente", "luz"
    rng = np.random.default_rng(3201)
    for sx in (-1, 1):
        prisma_conico(m, S, (1.05 * sx, -0.32, 0.25), (0.42 * sx, -0.42, -4.85), 0.42, 0.25, lados=6, gira=0.3)
    lasca(m, S, (0, -0.48, -4.85), (0.62, 0.4, 0.7), rng, n=16, k=0.015, k_unir=0.054)
    m.caixa(S, (0, -0.5, -2.3), (0.95, 0.14, 2.6), op=TEMP_INICIO)
    for sx in (-1, 1):
        m.plano(S, nz((0.994 * sx, 0, -0.107)), (1.0 * sx, 0, 0.2), op=TEMP_INTERSECTAR)
    m.gravar(S, 0.03)
    m.plano(S, (0, 1, 0), (0, -0.02, 0), k=0.02, op=INTERSECTAR)
    m.caixa(L, (0, -0.34, -2.5), (0.5, 0.04, 1.9))
    for jj in range(7):
        z = -0.4 - jj * 0.68
        w = np.interp(z, [-4.8, 0.0], [0.45, 0.95])
        placa(m, P, (0, -0.82 + jj * 0.02, z), (w, 0.38, 0.06), nz((0, -1, -0.3)), (1, 0, 0))
    for sx in (-1, 1):
        for jj, z in enumerate(np.linspace(-4.75, -1.0, 9)):
            x = np.interp(z, [-4.8, -1.0], [0.36, 0.86]) * sx
            comp = 0.7 if jj == 1 else 0.38 + 0.08 * (jj % 2)
            lanca(m, D, (x, -0.2, z), (0, 1, -0.05), 0.08 if jj != 1 else 0.12, comp, lados=4, ponta=comp * 0.8,
                  enterrar=0.2, bisel=0.002, sem=3220 + jj * 2 + sx)
        lanca(m, D, (0.5 * sx, -0.75, -4.7), (0.4 * sx, -0.6, -0.5), 0.12, 0.9, lados=5, ponta=0.7, enterrar=0.2, bisel=0.003, sem=3240 + sx)
    relg = relevo_gelo(amp=0.008, freq=1.8, faceta=0.05, faceta_freq=2.2, sem=3203)
    return dict(modelo=m, bmin=(-1.8, -1.5, -5.8), bmax=(1.8, 0.8, 0.9), passo=0.026 * FATOR,
                alvos={S: tri(9000), P: tri(3000), D: tri(2500), L: tri(100)}, extra={S: (relg, 0.1)},
                angulo_duro={S: 28, P: 28, D: 30, L: 30}, suavizar={S: 1, P: 0, D: 0, L: 0}, banda=2.0)


BOREA_R0 = [2.0, 1.72, 1.4, 1.05]
BOREA_R1 = [1.78, 1.45, 1.1, 0.72]
BOREA_L = [4.4, 4.2, 3.8, 3.4]


def borea_seg(i):
    """Gomo do corpo: prisma de 10 faces de escamas imbricadas, escudos
    ventrais, crista de lâminas de cristal e espinhos laterais."""
    m = Modelo(["escamas", "placa", "cristal"])
    S, P, C = "escamas", "placa", "cristal"
    R0, R1, Lg = BOREA_R0[i], BOREA_R1[i], BOREA_L[i]
    prisma_conico(m, S, (0, 0, -0.3 * R0), (0, 0, Lg), R0, R1, lados=10, gira=math.pi / 10)
    prisma_conico(m, S, (0, 0, Lg - 0.9), (0, 0, Lg - 0.05), R1 * 1.17, R1 * 1.07, lados=10, gira=math.pi / 10)
    m.escamas(S, (0, 0, 0), 22, Lg / 7, 0.17 * math.tau * R0 / 22, -R0, Lg + R1, R0 + Lg + 1.2, rot=rot_euler(x=-90))
    n = int(Lg / 0.62)
    for jj in range(n):
        z = 0.15 + jj * 0.62
        rr = R0 + (R1 - R0) * z / Lg
        placa(m, P, (0, -rr * 0.93, z + 0.25), (rr * 0.6, 0.36, 0.07), nz((0, -1, 0.28)), (1, 0, 0))
    for jj in range(3):
        z = 0.45 + jj * Lg / 3
        rr = R0 + (R1 - R0) * z / Lg
        m.lamina(C, (0, rr * 0.85, z), (0, rr + 0.55 * R0, z + 1.0 * R0 / 2), 0.36 * R0 / 2, 0.11 * R0 / 2, (0, 0, 1), k=0.0)
        for sx in (-1, 1):
            lanca(m, C, (rr * 0.9 * sx, rr * 0.3, z + 0.4), (sx, 0.25, 0.9), 0.1 * R0 / 2, 0.75 * R0 / 2, lados=4,
                  ponta=0.55 * R0 / 2, enterrar=0.2, bisel=0.003, sem=3300 + i * 20 + jj * 2 + sx)
    relg = relevo_gelo(amp=0.006, freq=2.0, faceta=0.03, faceta_freq=2.6, sem=3301 + i)
    rb = R0 * 1.3 + 0.2
    return dict(modelo=m, bmin=(-rb - 0.4, -rb - 0.3, -0.4 * R0 - 0.3), bmax=(rb + 0.4, rb + R0 * 0.7, Lg + 1.1),
                passo=0.024 * FATOR * (R0 / 2.0) ** 0.5,
                alvos={S: tri(12000), P: tri(3000), C: tri(3000)}, extra={S: (relg, 0.08)},
                angulo_duro={S: 30, P: 28, C: 28}, suavizar={S: 1, P: 0, C: 0}, banda=2.0)


def borea_cauda():
    """Ponta da cauda: cone de escamas e barbatana em leque de lâminas."""
    m = Modelo(["escamas", "cristal"])
    S, C = "escamas", "cristal"
    prisma_conico(m, S, (0, 0, -0.3), (0, 0, 3.6), 0.75, 0.16, lados=10, gira=math.pi / 10)
    m.escamas(S, (0, 0, 0), 18, 0.45, 0.06, -0.7, 3.7, 5.0, rot=rot_euler(x=-90))
    for a in (-48, -30, -14, 0, 14, 30, 48):
        d = rot_euler(y=a) @ np.array([0, 0, 1.0])
        comp = 2.8 - abs(a) * 0.02
        m.lamina(C, (0, 0, 2.6), np.array([0, 0, 3.0]) + d * comp, 0.32, 0.07, (0, 1, 0), k=0.0)
    for sy in (-1, 1):
        m.lamina(C, (0, 0.2 * sy, 2.4), (0, 1.6 * sy, 4.4), 0.26, 0.06, (0, 0, 1), k=0.0)
    for jj in range(3):
        z = 0.3 + jj * 0.8
        m.lamina(C, (0, 0.6 - jj * 0.12, z), (0, 1.2 - jj * 0.15, z + 0.6), 0.18, 0.05, (0, 0, 1), k=0.0)
    return dict(modelo=m, bmin=(-3.0, -1.9, -1.0), bmax=(3.0, 1.9, 6.4), passo=0.02 * FATOR,
                alvos={S: tri(5000), C: tri(4000)}, angulo_duro={S: 30, C: 28}, suavizar={S: 1, C: 0}, banda=2.0)


def borea_asa():
    """Asa-barbatana direita: longarinas de cristal e membrana de gelo de
    bordo serrilhado. Raiz na origem, abre para +X, varre para +Z."""
    m = Modelo(["membrana", "cristal"])
    W, C = "membrana", "cristal"
    raiz = np.array([0.0, 0.0, 0.0])
    pontas = [np.array([7.6, 2.0, 0.8]), np.array([6.8, 1.0, 3.4]), np.array([5.2, 0.3, 5.4]), np.array([3.0, -0.2, 6.6])]
    prisma_conico(m, C, raiz, pontas[0] * 0.55, 0.38, 0.24, lados=5)
    lanca(m, C, pontas[0] * 0.55, pontas[0] - pontas[0] * 0.55, 0.24, np.linalg.norm(pontas[0] * 0.45), lados=5,
          ponta=np.linalg.norm(pontas[0] * 0.45) * 0.7, enterrar=0.2, bisel=0.004, sem=3401)
    for i, pt in enumerate(pontas[1:]):
        lanca(m, C, raiz + np.array([0.4, 0, 0.4]), pt - raiz, 0.16, np.linalg.norm(pt) * 0.98, lados=4,
              ponta=np.linalg.norm(pt) * 0.75, enterrar=0.3, bisel=0.003, sem=3410 + i)
    for jj in range(6):
        t = 0.25 + jj * 0.12
        p = pontas[0] * t
        lanca(m, C, p, (0.15, 1.0, -0.5), 0.07, 0.55 - jj * 0.05, lados=4, ponta=0.45, enterrar=0.1, bisel=0.002, sem=3420 + jj)
    pts = [raiz, pontas[0], pontas[1], pontas[2], pontas[3], np.array([0.6, -0.2, 3.2])]
    c = sum(pts) / len(pts)
    n = nz(np.cross(pontas[0] - raiz, pontas[2] - raiz))
    if n[1] < 0:
        n = -n
    m.esfera(W, c, 8.0, op=TEMP_INICIO)
    m.plano(W, n, c + n * 0.05, op=TEMP_INTERSECTAR)
    m.plano(W, -n, c - n * 0.05, op=TEMP_INTERSECTAR)
    for a, b in zip(pts, pts[1:] + pts[:1]):
        e = b - a
        fora = nz(np.cross(e, n))
        if np.dot(fora, a - c) < 0:
            fora = -fora
        m.plano(W, fora, a, op=TEMP_INTERSECTAR)
    for a, b in ((pontas[0], pontas[1]), (pontas[1], pontas[2]), (pontas[2], pontas[3]), (pontas[3], pts[5])):
        for t in (0.33, 0.67):
            p = a + (b - a) * t
            fora = nz(p - c)
            m.octaedro(W, p + fora * 0.25, 0.75, rot=base_y(n, fora) @ rot_euler(y=45), op=TEMP_SUBTRAIR)
    m.gravar(W, 0.0)
    relw = relevo_gelo(amp=0.004, freq=2.0, fendas=0.02, fendas_freq=1.2, fendas_larg=0.015, faceta=0.012, faceta_freq=1.5, sem=3431)
    return dict(modelo=m, bmin=(-0.6, -1.0, -0.8), bmax=(8.2, 3.0, 7.2), passo=0.026 * FATOR,
                alvos={W: tri(6000), C: tri(6000)}, extra={W: (relw, 0.05)}, angulo_duro={C: 28, W: 40},
                suavizar={W: 0, C: 0}, banda=2.0)


def borea_cristal():
    """Ponto fraco: drusa de cristais presa por um grampo da Legião, com
    núcleo aceso na base. Pivô na base (y=0), cresce para +Y (~2.4 m)."""
    m = Modelo(["cristal", "nucleo", "metal", "alerta"])
    C, N, M, A = "cristal", "nucleo", "metal", "alerta"
    rng = np.random.default_rng(3501)
    lanca(m, C, (0, -0.2, 0), (0.05, 1, 0.02), 0.34, 2.4, lados=6, ponta=0.75, enterrar=0.3, bisel=0.006, sem=3502)
    for jj in range(7):
        a = jj * math.tau / 7 + 0.2
        e = nz(np.array([math.cos(a) * 0.6, 1.0, math.sin(a) * 0.6]))
        comp = rng.uniform(1.0, 1.7)
        lanca(m, C, np.array([math.cos(a) * 0.3, -0.1, math.sin(a) * 0.3]), e, 0.17, comp, lados=6, ponta=0.4,
              gira=a, enterrar=0.3, bisel=0.004, sem=3510 + jj)
    m.octaedro(N, (0, 0.25, 0), 0.42, rot=rot_euler(y=30))
    prisma_conico(m, M, (0, -0.15, 0), (0, 0.35, 0), 0.82, 0.74, lados=8, gira=math.pi / 8)
    m.caixa(M, (0, 0.1, 0), (0.58, 0.4, 0.58), rot=rot_euler(y=22.5), op=SUBTRAIR)
    for jj in range(4):
        a = jj * math.tau / 4 + math.pi / 4
        d = np.array([math.cos(a), 0, math.sin(a)])
        lanca(m, M, d * 0.7 + np.array([0, 0.2, 0]), nz(-d * 0.5 + np.array([0, 1, 0])), 0.09, 0.8, lados=4, ponta=0.3,
              enterrar=0.1, bisel=0.002, sem=3520 + jj)
        m.caixa(A, d * 0.84 + np.array([0, 0.12, 0]), (0.07, 0.07, 0.07), rot=rot_euler(y=-math.degrees(a)))
    return dict(modelo=m, bmin=(-1.4, -0.6, -1.4), bmax=(1.4, 2.6, 1.4), passo=0.012 * FATOR,
                alvos={C: tri(7000), N: tri(200), M: tri(3000), A: tri(300)},
                angulo_duro={C: 28, N: 30, M: 36, A: 30}, suavizar={C: 0, N: 0, M: 1, A: 0}, banda=2.0)


def borea_nucleo():
    """Núcleo de controle da Legião cravado no peito de Bórea: gema lapidada
    num engaste de placas de metal com grampos e luzes. Pivô na base
    (encostada no corpo), face para +Y (~1.8 m de raio)."""
    m = Modelo(["nucleo", "metal", "escuro", "alerta"])
    N, M, E, A = "nucleo", "metal", "escuro", "alerta"
    lanca(m, N, (0, 0.0, 0), (0, 1, 0), 0.75, 1.6, lados=6, ponta=0.8, enterrar=0.2, bisel=0.004, sem=3601)
    lanca(m, N, (0, 0.2, 0), (0, -1, 0), 0.75, 0.2, lados=6, ponta=0.0, enterrar=0.0, bisel=0.004, sem=3601)
    prisma_conico(m, M, (0, -0.4, 0), (0, 0.45, 0), 1.6, 1.35, lados=6)
    m.caixa(M, (0, 0.3, 0), (0.95, 0.5, 0.95), op=SUBTRAIR)
    prisma_conico(m, E, (0, -0.6, 0), (0, -0.2, 0), 1.85, 1.7, lados=6, gira=math.pi / 6)
    for jj in range(6):
        a = jj * math.tau / 6
        d = np.array([math.cos(a), 0, math.sin(a)])
        lanca(m, M, d * 1.35 + np.array([0, 0.2, 0]), nz(-d * 0.6 + np.array([0, 1, 0])), 0.13, 1.1, lados=4, ponta=0.45,
              enterrar=0.15, bisel=0.003, sem=3610 + jj)
        m.caixa(A, d * 1.55 + np.array([0, 0.1, 0]), (0.09, 0.09, 0.09), rot=rot_euler(y=-math.degrees(a) + 45))
        prisma_conico(m, E, d * 1.2 + np.array([0, -0.3, 0]), d * 2.6 + np.array([0, -0.7, 0]), 0.14, 0.12, lados=6)
    return dict(modelo=m, bmin=(-2.9, -1.0, -2.9), bmax=(2.9, 1.9, 2.9), passo=0.016 * FATOR,
                alvos={N: tri(600), M: tri(6000), E: tri(3000), A: tri(400)},
                angulo_duro={N: 30, M: 36, E: 36, A: 30}, suavizar={N: 0, M: 1, E: 1, A: 0}, banda=2.0)


# =============================================================================
#  CHEFE: COMETA-FORTALEZA — fortaleza da Legião escavada num cometa.
#  Núcleo com raio ~9, frente para -Z (hangar). Canhões e reator montados no
#  jogo (posições impressas no fim do esculpir).
# =============================================================================
FORTALEZA_CANHOES = []


def fortaleza_nucleo():
    m = Modelo(["rocha", "gelo", "metal", "escuro", "luz", "alerta"])
    R_, G, M, E, L, A = "rocha", "gelo", "metal", "escuro", "luz", "alerta"
    rng = np.random.default_rng(3701)
    poliedro(m, R_, nuvem(44, (8.5, 7.0, 9.5), rng), k=0.05)
    for jj in range(8):
        d = nz(rng.normal(size=3))
        s = rng.uniform(0.7, 1.1)
        poliedro(m, R_, nuvem(16, (4.0 * s, 3.5 * s, 4.0 * s), rng, d * 6.6), k=0.05, k_unir=0.18)
    # crateras de borda viva
    for jj in range(7):
        d = nz(rng.normal(size=3))
        t = alcance(m, R_, (0, 0, 0), d, 16)
        m.esfera(R_, d * (t + 0.6), rng.uniform(1.2, 2.4), k=0.1, op=SUBTRAIR)
    # gelo exposto: blocos e drusas que afloram
    for jj in range(12):
        d = nz(rng.normal(size=3))
        t = alcance(m, R_, (0, 0, 0), d, 16)
        lasca(m, G, d * (t - 0.4), (1.8, 1.6, 1.8), rng, n=14, k=0.02)
        for q in range(3):
            e = nz(d + rng.normal(size=3) * 0.4)
            lanca(m, G, d * (t - 0.2), e, rng.uniform(0.25, 0.45), rng.uniform(1.4, 2.8), lados=6, ponta=0.8,
                  enterrar=0.6, bisel=0.01, sem=int(rng.integers(1 << 30)))
    # ---- Legião: hangar escavado na frente
    m.caixa(R_, (0, -1.0, -9.0), (3.2, 1.8, 4.0), op=SUBTRAIR)
    m.caixa(G, (0, -1.0, -9.0), (3.2, 1.8, 4.0), op=SUBTRAIR)
    for sx in (-1, 1):
        m.caixa(M, (3.45 * sx, -1.0, -8.0), (0.35, 2.3, 2.6))
        m.caixa(M, (3.6 * sx, -1.0, -10.4), (0.5, 2.5, 0.35))
    m.caixa(M, (0, 1.15, -8.0), (3.8, 0.38, 2.6))
    m.caixa(M, (0, 1.3, -10.4), (4.1, 0.5, 0.35))
    m.caixa(M, (0, -3.15, -8.0), (3.8, 0.38, 2.6))
    m.caixa(L, (0, -1.0, -5.4), (3.0, 1.6, 0.1))
    for jj in range(5):
        m.caixa(L, (-2.4 + jj * 1.2, 0.72, -9.6), (0.35, 0.05, 0.05))
        m.caixa(A, (-2.4 + jj * 1.2, -2.72, -9.6), (0.3, 0.05, 0.05))
    # cinturões de placas de blindagem em volta do cometa
    for y0, raio_extra in ((-3.6, 0.15), (2.6, 0.15)):
        for jj in range(26):
            a = jj * math.tau / 26
            d = np.array([math.sin(a), 0, -math.cos(a)])
            if abs(a - 0) < 0.45 or abs(a - math.tau) < 0.45:
                continue
            t = alcance(m, R_, (0, y0, 0), d, 16)
            p = np.array([0, y0, 0]) + d * (t + raio_extra)
            tg = np.cross((0, 1, 0), d)
            R = np.stack([tg, np.array([0, 1.0, 0]), d], axis=1)
            m.caixa(M, p, (0.95, 0.55, 0.3), rot=R)
            m.caixa(E, p - np.array([0, 0.75, 0]) - d * 0.1, (1.05, 0.2, 0.35), rot=R)
            if jj % 3 == 0:
                m.caixa(A, p + d * 0.3 + np.array([0, 0.2, 0]), (0.15, 0.08, 0.04), rot=R)
    # torre de comando no topo
    t = alcance(m, R_, (0, 0, -1.0), (0, 1, 0), 16)
    top = np.array([0, t - 0.6, -1.0])
    prisma_conico(m, M, top, top + np.array([0, 3.0, 0]), 2.6, 1.9, lados=6)
    prisma_conico(m, E, top + np.array([0, 3.0, 0]), top + np.array([0, 4.4, 0.0]), 1.9, 1.3, lados=6, gira=math.pi / 6)
    m.caixa(L, top + np.array([0, 3.6, -1.35]), (1.0, 0.18, 0.1), rot=rot_euler(x=-12))
    prisma_conico(m, M, top + np.array([0, 4.4, 0]), top + np.array([0, 5.2, 0]), 1.0, 0.7, lados=6)
    for jj, (dx, h) in enumerate(((-0.6, 3.2), (0.5, 2.4), (0.0, 4.0))):
        lanca(m, E, top + np.array([dx, 5.0, 0.3]), (0, 1, 0), 0.1, h, lados=4, ponta=0.0, enterrar=0.3, sem=3720 + jj)
        m.octaedro(A, top + np.array([dx, 5.0 + h + 0.15, 0.3]), 0.18)
    # bocais de motor na traseira (+Z)
    for jj, (x, y) in enumerate(((0, 0.5), (-3.6, -1.8), (3.6, -1.8))):
        t = alcance(m, R_, (x, y, 0), (0, 0, 1), 16)
        a = np.array([x, y, t - 1.0])
        b = a + np.array([0, 0, 3.4 if jj == 0 else 2.6])
        rr = 2.0 if jj == 0 else 1.4
        prisma_conico(m, M, a, b, rr * 0.7, rr, lados=10)
        prisma_conico(m, E, b - np.array([0, 0, 1.6]), b + np.array([0, 0, 0.05]), rr * 0.62, rr * 0.88, lados=10)
        m.caixa(L, b - np.array([0, 0, 1.5]), (rr * 0.6, rr * 0.6, 0.05))
        for q in range(4):
            ang = q * math.pi / 2 + math.pi / 4
            d = np.array([math.cos(ang), math.sin(ang), 0])
            m.caixa(E, a + d * rr * 0.85 + np.array([0, 0, 1.2]), (0.18, 0.18, 1.6), rot=base_y((0, 0, 1), d))
    # bases dos canhões (o jogo monta as torres aqui)
    global FORTALEZA_CANHOES
    FORTALEZA_CANHOES = []
    for (dx, dy) in ((-0.62, 0.45), (0.62, 0.45), (-0.8, -0.25), (0.8, -0.25), (-0.35, 0.8), (0.35, 0.8)):
        d = nz(np.array([dx, dy, -1.0]))
        t = alcance(m, R_, (0, 0, 0), d, 16)
        p = d * (t - 0.3)
        prisma_conico(m, M, p - d * 0.6, p + d * 0.4, 1.5, 1.3, lados=8)
        prisma_conico(m, E, p + d * 0.3, p + d * 0.5, 1.25, 1.25, lados=8, gira=math.pi / 8)
        FORTALEZA_CANHOES.append((p + d * 0.5, d))
    import json
    os.makedirs(CACHE, exist_ok=True)
    with open(os.path.join(CACHE, "fortaleza_canhoes.json"), "w") as fh:
        json.dump([[list(map(float, a)), list(map(float, b))] for a, b in FORTALEZA_CANHOES], fh)
    # alojamento do reator (cavidade na frente, acima do hangar)
    rc = np.array([0, 3.2, -7.4])
    m.caixa(R_, rc, (1.9, 1.9, 2.0), rot=rot_euler(z=45), op=SUBTRAIR)
    m.caixa(G, rc, (1.9, 1.9, 2.0), rot=rot_euler(z=45), op=SUBTRAIR)
    prisma_conico(m, M, rc + np.array([0, 0, -0.6]), rc + np.array([0, 0, 0.6]), 2.9, 2.9, lados=8, gira=math.pi / 8)
    m.caixa(M, rc, (2.25, 2.25, 1.0), rot=rot_euler(z=45), op=SUBTRAIR)
    relr = mar.relevo_rocha(amp=0.12, freq=0.35, oit=3, sem=3703, torcer=0.6, crista=0.1, crista_freq=0.4,
                            fenda=0.18, fenda_freq=0.25, fenda_larg=0.08, faceta=0.25, faceta_freq=0.3)
    relg = relevo_gelo(amp=0.02, freq=0.8, faceta=0.12, faceta_freq=0.7, sem=3705)
    return dict(modelo=m, bmin=(-12.5, -11, -14), bmax=(12.5, 15, 14.5), passo=0.075 * FATOR,
                alvos={R_: tri(70000), G: tri(26000), M: tri(30000), E: tri(14000), L: tri(800), A: tri(1200)},
                extra={R_: (relr, 0.9), G: (relg, 0.3)},
                angulo_duro={R_: 30, G: 26, M: 36, E: 36, L: 30, A: 30}, suavizar={R_: 1, G: 0, M: 1, E: 1, L: 0, A: 0},
                banda=2.0, eps_normal=0.1)


def fortaleza_canhao():
    """Torre de canhão duplo da Legião: base octogonal, casamata de faces
    inclinadas, dois canos para -Z. Pivô no centro da base (eixo +Y)."""
    m = Modelo(["metal", "escuro", "luz", "alerta"])
    M, E, L, A = "metal", "escuro", "luz", "alerta"
    prisma_conico(m, E, (0, 0, 0), (0, 0.5, 0), 1.3, 1.2, lados=8, gira=math.pi / 8)
    m.caixa(M, (0, 1.2, 0.2), (1.1, 0.75, 1.3), op=TEMP_INICIO)
    m.plano(M, nz((0, 1, -0.9)), (0, 1.75, -0.6), op=TEMP_INTERSECTAR)
    m.plano(M, nz((0, 1, 0.6)), (0, 1.9, 0.9), op=TEMP_INTERSECTAR)
    for sx in (-1, 1):
        m.plano(M, nz((sx, 0.5, 0)), (0.85 * sx, 1.6, 0), op=TEMP_INTERSECTAR)
    m.gravar(M)
    for sx in (-1, 1):
        prisma_conico(m, E, (0.42 * sx, 1.15, -0.6), (0.42 * sx, 1.15, -4.2), 0.2, 0.17, lados=8)
        prisma_conico(m, M, (0.42 * sx, 1.15, -3.6), (0.42 * sx, 1.15, -4.3), 0.26, 0.26, lados=8, gira=math.pi / 8)
        prisma_conico(m, M, (0.42 * sx, 1.15, -1.0), (0.42 * sx, 1.15, -1.6), 0.28, 0.25, lados=8, gira=math.pi / 8)
        m.caixa(L, (0.42 * sx, 1.15, -4.31), (0.12, 0.12, 0.02))
    m.caixa(A, (0, 1.78, -0.62), (0.3, 0.06, 0.06), rot=rot_euler(x=42))
    m.caixa(E, (0, 1.95, 0.6), (0.5, 0.18, 0.4))
    return dict(modelo=m, bmin=(-1.6, -0.2, -4.6), bmax=(1.6, 2.4, 1.8), passo=0.012 * FATOR,
                alvos={M: tri(5000), E: tri(4000), L: tri(100), A: tri(100)},
                angulo_duro={M: 36, E: 36, L: 30, A: 30}, suavizar={M: 1, E: 1, L: 0, A: 0}, banda=2.0)


def fortaleza_reator():
    """Reator exposto: gema lapidada (núcleo) numa gaiola de costelas de
    metal. Centro na origem (~2.6 m de raio), face para -Z."""
    m = Modelo(["nucleo", "metal", "escuro"])
    N, M, E = "nucleo", "metal", "escuro"
    lanca(m, N, (0, 0, 0.0), (0, 0, -1), 1.15, 1.3, lados=8, ponta=1.2, enterrar=0.0, bisel=0.006, sem=3801)
    lanca(m, N, (0, 0, 0.0), (0, 0, 1), 1.15, 1.0, lados=8, ponta=1.0, enterrar=0.0, bisel=0.006, sem=3801)
    for jj in range(8):
        a = jj * math.tau / 8 + math.pi / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        p0 = d * 1.6 + np.array([0, 0, 1.4])
        p1 = d * 2.1 + np.array([0, 0, -0.2])
        p2 = d * 1.2 + np.array([0, 0, -1.9])
        prisma_conico(m, M, p0, p1, 0.17, 0.15, lados=4, eixo_ref=d)
        prisma_conico(m, M, p1, p2, 0.15, 0.1, lados=4, eixo_ref=d)
    prisma_conico(m, E, (0, 0, 1.2), (0, 0, 2.0), 2.3, 2.5, lados=8, gira=math.pi / 8)
    prisma_conico(m, M, (0, 0, 1.0), (0, 0, 1.35), 2.5, 2.5, lados=8)
    return dict(modelo=m, bmin=(-2.9, -2.9, -2.4), bmax=(2.9, 2.9, 2.3), passo=0.016 * FATOR,
                alvos={N: tri(400), M: tri(5000), E: tri(2000)}, angulo_duro={N: 30, M: 36, E: 36},
                suavizar={N: 0, M: 1, E: 1}, banda=2.0)


# =============================================================================
#  DESTROÇOS DA GUERRA: naves abatidas, congeladas no cenário
# =============================================================================
def destroco_casco():
    """Seção partida de casco de nave grande (~18 m), tombada e meio
    enterrada no gelo: chapas, cavernas expostas, crosta e pingentes."""
    m = Modelo(["metal", "escuro", "gelo", "luz"])
    M, E, G, L = "metal", "escuro", "gelo", "luz"
    rng = np.random.default_rng(3901)
    R = rot_euler(z=-14, y=8, x=6)
    m.entrar((0, 1.0, 0), R)
    prisma_conico(m, M, (0, 0, -8.5), (0, 0, 8.5), 3.6, 3.2, lados=8, gira=math.pi / 8)
    m.caixa(M, (0, 0, 0), (2.5, 2.5, 9.5), rot=rot_euler(z=22.5), op=SUBTRAIR)
    # pontas partidas em dentes
    for sz in (-1, 1):
        for jj in range(5):
            a = rng.uniform(0, math.tau)
            d = np.array([math.cos(a), math.sin(a), 0])
            m.caixa(M, d * 2.0 + np.array([0, 0, sz * rng.uniform(7.6, 9.0)]), (1.8, 1.8, 1.6),
                    rot=rot_euler(*rng.uniform(0, 360, 3)), op=SUBTRAIR)
        # rombo lateral
    m.caixa(M, (3.2, 1.2, 1.5), (1.5, 1.4, 2.2), rot=rot_euler(y=20, z=30), op=SUBTRAIR)
    # cavernas (anéis estruturais) e longarinas
    for z in np.arange(-7.0, 7.5, 1.75):
        for q in range(8):
            ang = q * math.pi / 4 + math.pi / 8
            d = np.array([math.cos(ang), math.sin(ang), 0])
            tg = np.array([-math.sin(ang), math.cos(ang), 0])
            m.caixa(E, d * 3.0 + np.array([0, 0, z]), (1.25, 0.22, 0.14), rot=np.stack([tg, d, np.array([0, 0, 1.0])], axis=1))
    for q in range(4):
        ang = q * math.pi / 2
        d = np.array([math.cos(ang), math.sin(ang), 0])
        m.caixa(E, d * 2.85 + np.array([0, 0, 0]), (0.2, 0.2, 7.8), rot=rot_euler(z=math.degrees(ang)))
    # chapas soltas e arrancadas
    for jj in range(7):
        a = rng.uniform(0, math.tau)
        d = np.array([math.cos(a), math.sin(a), 0])
        z = rng.uniform(-6, 6)
        m.caixa(M, d * 3.5 + np.array([0, 0, z]), (1.0, 0.05, 1.3), rot=base_y(d, (0, 0, 1)) @ rot_euler(x=rng.uniform(-30, 30), z=rng.uniform(-25, 25)))
    for jj in range(4):
        m.caixa(L, np.array([rng.uniform(-1, 1), -2.2, rng.uniform(-5, 5)]), (0.3, 0.05, 0.08))
    m.sair()
    # gelo: monte em volta, crosta no topo e pingentes
    for jj in range(12):
        x = rng.uniform(-5, 5)
        z = rng.uniform(-10, 10)
        s = rng.uniform(1.8, 3.2)
        lasca(m, G, (x, rng.uniform(-0.8, 0.4), z), (s * 1.3, s * 0.8, s * 1.2), rng, n=12, k_unir=0.06)
    for jj in range(6):
        z = -7 + jj * 2.8
        lasca(m, G, (-0.8 + rng.uniform(-0.5, 0.5), 4.4, z), (2.0, 0.5, 1.7), rng, n=12, k_unir=0.06)
    for jj in range(26):
        x = rng.uniform(-3.5, 3.5)
        z = rng.uniform(-7.5, 7.5)
        t = alcance(m, M, (x, 8.0, z), (0, -1, 0), 10.0)
        comp = rng.uniform(0.6, 2.2)
        pingente(m, G, (x, 8.0 - t - 0.1, z), comp, comp * 0.12, rng, bisel=0.005)
    m.plano(G, (0, -1, 0), (0, -1.6, 0), k=0.0, op=INTERSECTAR)
    m.plano(M, (0, -1, 0), (0, -1.6, 0), k=0.0, op=INTERSECTAR)
    m.plano(E, (0, -1, 0), (0, -1.6, 0), k=0.0, op=INTERSECTAR)
    relg = relevo_gelo(amp=0.015, freq=1.0, faceta=0.07, faceta_freq=0.9, fendas=0.04, fendas_freq=0.8, fendas_larg=0.02, sem=3903)
    return dict(modelo=m, bmin=(-8, -1.8, -12.5), bmax=(8, 7.5, 12.5), passo=0.045 * FATOR,
                alvos={M: tri(22000), E: tri(14000), G: tri(22000), L: tri(200)}, extra={G: (relg, 0.3)},
                angulo_duro={M: 36, E: 36, G: 26, L: 30}, suavizar={M: 1, E: 1, G: 1, L: 0}, banda=2.0)


def destroco_asa():
    """Caça abatido cravado de bico no gelo (~9 m): asa enflechada partida,
    nacele de motor e cauda, coberto de geada."""
    m = Modelo(["metal", "escuro", "gelo", "luz"])
    M, E, G, L = "metal", "escuro", "gelo", "luz"
    rng = np.random.default_rng(3951)
    R = rot_euler(x=-38, y=15, z=10)
    m.entrar((0, 1.6, 0), R)
    # fuselagem facetada
    prisma_conico(m, M, (0, 0, -4.2), (0, 0, 3.2), 0.5, 0.9, lados=6, gira=math.pi / 6)
    lanca(m, M, (0, 0, -4.0), (0, 0, -1), 0.5, 1.6, lados=6, ponta=1.4, enterrar=0.1, sem=3952)
    m.caixa(E, (0, 0.55, -1.8), (0.35, 0.18, 1.1), rot=rot_euler(x=4))
    # asa enflechada (direita inteira, esquerda partida)
    for sx, span in ((1, 4.6), (-1, 2.4)):
        pts = np.array([(0.4 * sx, -0.05, -1.0), (0.4 * sx, -0.05, 2.4), (span * sx, -0.25, 2.8), (span * sx, -0.25, 1.9),
                        (0.4 * sx, 0.12, -1.0), (0.4 * sx, 0.12, 2.4), (span * sx, -0.12, 2.8), (span * sx, -0.12, 1.9)])
        poliedro(m, M, pts, k=0.0)
    m.caixa(M, (-2.4, -0.2, 2.2), (0.35, 0.3, 0.8), rot=rot_euler(y=30, x=20), op=SUBTRAIR)
    # nacele e bocal
    prisma_conico(m, E, (1.3, -0.3, 0.6), (1.3, -0.3, 3.6), 0.45, 0.4, lados=8)
    prisma_conico(m, M, (1.3, -0.3, 3.3), (1.3, -0.3, 3.9), 0.42, 0.52, lados=8, gira=math.pi / 8)
    # deriva
    pts = np.array([(0, 0.6, 1.6), (0, 0.6, 3.2), (0, 2.2, 3.6), (0, 2.2, 3.0)])
    poliedro(m, M, np.concatenate([pts + (0.07, 0, 0), pts - (0.07, 0, 0)]), k=0.0)
    m.caixa(L, (1.3, -0.3, 3.92), (0.3, 0.3, 0.02))
    m.sair()
    # gelo: cratera de impacto (blocos levantados) e geada
    for jj in range(10):
        a = rng.uniform(0, math.tau)
        rr = rng.uniform(1.0, 3.6)
        s = rng.uniform(0.8, 1.6)
        lasca(m, G, (math.cos(a) * rr, 0.0, math.sin(a) * rr - 1.0), (s * 1.2, s, s * 1.1), rng, n=12, k_unir=0.045)
    for jj in range(14):
        x = rng.uniform(-2.0, 4.0)
        z = rng.uniform(-1.0, 3.0)
        t = alcance(m, M, (x, 7.0, z), (0, -1, 0), 8.0)
        if t < 7.9:
            comp = rng.uniform(0.3, 1.1)
            pingente(m, G, (x, 7.0 - t - 0.05, z), comp, comp * 0.12, rng, bisel=0.004)
    m.plano(G, (0, -1, 0), (0, -0.9, 0), op=INTERSECTAR)
    m.plano(M, (0, -1, 0), (0, -0.9, 0), op=INTERSECTAR)
    m.plano(E, (0, -1, 0), (0, -0.9, 0), op=INTERSECTAR)
    relg = relevo_gelo(amp=0.01, freq=1.6, faceta=0.05, faceta_freq=1.4, sem=3953)
    return dict(modelo=m, bmin=(-5.5, -1.0, -6.5), bmax=(6.0, 6.5, 5.5), passo=0.03 * FATOR,
                alvos={M: tri(10000), E: tri(3000), G: tri(9000), L: tri(100)}, extra={G: (relg, 0.2)},
                angulo_duro={M: 36, E: 36, G: 26, L: 30}, suavizar={M: 1, E: 1, G: 1, L: 0}, banda=2.0)


# =============================================================================
#  Tabela de peças
# =============================================================================
PECAS = {
    "bloco0": lambda: bloco(0), "bloco1": lambda: bloco(1), "bloco2": lambda: bloco(2),
    "cristal0": lambda: drusa(0), "cristal1": lambda: drusa(1),
    "pingente0": lambda: cacho_pingentes(0), "pingente1": lambda: cacho_pingentes(1),
    "cachoeira": cachoeira, "coluna": coluna, "arco": arco, "ruina": ruina,
    "prisao": prisao, "corrente": corrente,
    "glacial_corpo0": lambda: glacial_corpo(0), "glacial_corpo1": lambda: glacial_corpo(1),
    "glacial_corpo2": lambda: glacial_corpo(2),
    "glacial_cabeca0": lambda: glacial_cabeca(0), "glacial_cabeca1": lambda: glacial_cabeca(1),
    "morcego_corpo": morcego_corpo, "morcego_asa_d": morcego_asa, "morcego_asa_e": ("espelho", "morcego_asa_d"),
    "serpe_cabeca": serpe_cabeca, "serpe_gomo0": lambda: serpe_gomo(0), "serpe_gomo1": lambda: serpe_gomo(1),
    "serpe_gomo2": lambda: serpe_gomo(2),
    "golem_torso": golem_torso, "golem_quadril": golem_quadril, "golem_coxa_d": golem_coxa,
    "golem_coxa_e": ("espelho", "golem_coxa_d"), "golem_canela_d": golem_canela, "golem_canela_e": ("espelho", "golem_canela_d"),
    "torre_base": torre_base, "torre_cabeca": torre_cabeca, "estilhaco": estilhaco,
    "cometa0": lambda: cometa(0), "cometa1": lambda: cometa(1), "cometa2": lambda: cometa(2),
    "borea_cabeca": borea_cabeca, "borea_mandibula": borea_mandibula,
    "borea_seg0": lambda: borea_seg(0), "borea_seg1": lambda: borea_seg(1), "borea_seg2": lambda: borea_seg(2),
    "borea_seg3": lambda: borea_seg(3), "borea_cauda": borea_cauda,
    "borea_asa_d": borea_asa, "borea_asa_e": ("espelho", "borea_asa_d"),
    "borea_cristal": borea_cristal, "borea_nucleo": borea_nucleo,
    "fortaleza_nucleo": fortaleza_nucleo, "fortaleza_canhao": fortaleza_canhao, "fortaleza_reator": fortaleza_reator,
    "destroco_casco": destroco_casco, "destroco_asa": destroco_asa,
}


# =============================================================================
#  ORÇAMENTO DE TRIÂNGULOS (desempenho em placa de vídeo comum)
#  As peças são esculpidas em alta resolução (cache) e reduzidas aqui para o
#  total de triângulos da peça (somando os materiais). Faces de gelo, cristal
#  e metal voltam com as quinas vivas (smooth_shade por ângulo); pele, roupa
#  e cabelo herdam as normais suaves da malha original.
# =============================================================================
ORCAMENTO = {
    "bloco": 1000, "cristal": 1600, "pingente": 500,
    "cachoeira": 26000, "coluna": 7000, "arco": 16000, "ruina": 26000,
    "prisao": 7000, "corrente": 2400,
    "glacial_corpo": 11000, "glacial_cabeca": 6000,
    "morcego_corpo": 6000, "morcego_asa": 5000,
    "serpe_cabeca": 9000, "serpe_gomo": 2600,
    "golem_torso": 10000, "golem_quadril": 2600, "golem_coxa": 2200, "golem_canela": 2400,
    "torre_base": 5000, "torre_cabeca": 6000, "estilhaco": 3500, "cometa": 1800,
    "borea_cabeca": 28000, "borea_mandibula": 6000, "borea_seg": 5000, "borea_cauda": 4000,
    "borea_asa": 5000, "borea_cristal": 5000, "borea_nucleo": 8000,
    "fortaleza_nucleo": 56000, "fortaleza_canhao": 5000, "fortaleza_reator": 12000,
    "destroco_casco": 26000, "destroco_asa": 9000,
}
ANG_FACETA = {"gelo": 26, "cristal": 28, "rocha": 32, "escamas": 30, "placa": 28, "dente": 30,
              "membrana": 42, "metal": 36, "escuro": 36, "nucleo": 30, "adorno": 30}
SUAVES = {"pele", "veste", "manto", "cabelo"}
CAMPO_MINIMO = 400   # materiais pequenos (olhos, luzes) ficam como estão


def _orcamento(peca):
    melhor = None
    for pref, n in ORCAMENTO.items():
        if peca.startswith(pref) and (melhor is None or len(pref) > len(melhor[0])):
            melhor = (pref, n)
    return None if melhor is None else melhor[1]


def reduzir(m, alvo, campo):
    """Decima uma malha para ~alvo triângulos, refaz as normais e copia as
    cores de vértice (AO/convexidade) do vértice original mais próximo."""
    import trimesh
    import pyfqmr
    from scipy.spatial import cKDTree
    if len(m.faces) <= alvo * 1.08:
        return m
    base = trimesh.Trimesh(np.asarray(m.vertices, np.float64), np.asarray(m.faces), process=True)
    # em passos de metade: lâminas finas (membranas) travam o fqmr num passo só
    novo = base
    for _ in range(10):
        if len(novo.faces) <= alvo * 1.05:
            break
        s = pyfqmr.Simplify()
        s.setMesh(np.asarray(novo.vertices, np.float64), np.asarray(novo.faces, np.int32))
        s.simplify_mesh(target_count=int(max(alvo, len(novo.faces) // 2)), aggressiveness=5, preserve_border=True, verbose=False)
        vv, ff, _ = s.getMesh()
        menor = trimesh.Trimesh(vv, ff, process=True)
        parou = len(menor.faces) >= len(novo.faces) * 0.97
        novo = menor
        if parou:
            break
    arv = cKDTree(np.asarray(m.vertices))
    if campo in SUAVES:
        _, idx = arv.query(novo.vertices)
        n_orig = np.asarray(m.vertex_normals)[idx]
        n_novo = np.asarray(novo.vertex_normals)
        n = np.where(((n_orig * n_novo).sum(axis=1) > 0.5)[:, None], n_orig, n_novo)
    else:
        novo = trimesh.graph.smooth_shade(novo, angle=math.radians(ANG_FACETA.get(campo, 30)))
        n = np.asarray(novo.vertex_normals).copy()
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    _, idx = arv.query(novo.vertices)
    novo.visual.vertex_colors = np.asarray(m.visual.vertex_colors)[idx]
    novo.vertex_normals = n
    return novo


def aplicar_orcamento(nome, malhas):
    alvo = _orcamento(nome)
    if alvo is None:
        return malhas
    grandes = {no: len(mm.faces) for no, mm in malhas.items() if len(mm.faces) > CAMPO_MINIMO}
    pequenos = sum(len(mm.faces) for no, mm in malhas.items() if no not in grandes)
    soma = max(sum(grandes.values()), 1)
    if soma + pequenos <= alvo * 1.08:
        return malhas
    out = dict(malhas)
    for no, n in grandes.items():
        parte = max(CAMPO_MINIMO, int((alvo - pequenos) * n / soma))
        out[no] = reduzir(malhas[no], parte, no.split("__")[-1])
    return out


def espelhar_malha(mm):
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


def construir(nome):
    fn = PECAS[nome]
    r = fn()
    if isinstance(r, dict) and "modelo" in r:
        return {"%s__%s" % (nome, c): mm for c, mm in construir_modelo(r).items()}
    return r


def main():
    so = None
    saida = SAIDA
    tudo = "--tudo" in sys.argv
    for a in sys.argv[1:]:
        if a.startswith("--so="):
            so = a[5:].split(",")
        elif a.startswith("--saida="):
            saida = a[8:]
    todas = {}
    t0 = time.time()
    espelhos = []
    for nome, fn in PECAS.items():
        if isinstance(fn, tuple):
            espelhos.append((nome, fn[1]))
            continue
        malhas = None
        refazer = tudo or (so is not None and nome in so)
        if not refazer:
            malhas = _ler_cache(nome)
        if malhas is None:
            t1 = time.time()
            print(nome, flush=True)
            malhas = construir(nome)
            _salvar_cache(nome, malhas)
            print("  %.1fs" % (time.time() - t1), flush=True)
        if "--sem_orcamento" not in sys.argv:
            malhas = aplicar_orcamento(nome, malhas)
        for no in sorted(malhas):
            b = malhas[no].bounds
            print("    %-30s %7d tri  [%.2f %.2f %.2f]..[%.2f %.2f %.2f]" % (no, len(malhas[no].faces), *b[0], *b[1]), flush=True)
        todas.update(malhas)
    for nome, origem in espelhos:
        pref = origem + "__"
        for no in list(todas):
            if no.startswith(pref):
                todas["%s__%s" % (nome, no[len(pref):])] = espelhar_malha(todas[no])
    sdf.exportar(todas, saida)
    tot = sum(len(x.faces) for x in todas.values())
    cj = os.path.join(CACHE, "fortaleza_canhoes.json")
    if os.path.exists(cj):
        import json
        for a, b in json.load(open(cj)):
            print("CANHAO pos=Vector3(%.2f, %.2f, %.2f) dir=Vector3(%.3f, %.3f, %.3f)" % (*a, *b))
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida), flush=True)


if __name__ == "__main__":
    main()

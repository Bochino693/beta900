"""
GALÁXIA X — ÍGNEA, o Planeta Vulcânico, e o Corredor das Cinzas.

Gera res://modelos3d/ignea.glb (inimigos, prisão, cenário, destroços da
guerra e os chefes Ignar e Encouraçado Fornalha), lido por ModelosIgnea
(scripts/modelos_ignea.gd). Cada nó se chama
"<modelo>_<pivô>__<campo>" e já está nas coordenadas locais do pivô
correspondente (frente = -Z, cima = +Y), em metros.

Rocha viva: a casca ("crosta") é a forma do corpo rachada por uma rede de
fendas de Voronoi que atravessa a casca inteira; por baixo dela fica o campo
"magma" (a mesma forma, encolhida), que só aparece no fundo das fendas — as
rachaduras incandescentes do golem, da salamandra, do meteoro e de Ignar.

Pipeline: escultor SDF (sdf.py) + relevos próprios em numba (fendas,
facetas, estratos, ravinas de vulcão) avaliados só perto da superfície ->
marching cubes -> Taubin -> redução de polígonos -> oclusão (R) e
convexidade (G) gravadas nas cores dos vértices -> .glb

Uso:  python ignea.py [--rapido] [--so=golem_magma,prisao,...] [--chefes] [--sem-orcamento]
      --chefes refaz os chefes (o resto vem do cache).
Sem --so refaz tudo; com --so as demais peças vêm do cache (--so=- só
regrava o .glb a partir do cache, em segundos). O cache guarda a escultura em
alta resolução; o .glb sai reduzido pelo ORCAMENTO de triângulos de cada
modelo (desempenho em placa de vídeo comum), com quinas duras preservadas.

Estilo (diretriz do jogo): NADA arredondado. Volumes de rocha são blocos
talhados (caixa ∩ octaedro, 14 faces), a casca ganha facetas salientes e
fendas finas, e os campos de pedra/metal saem com normais duras.
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
RAPIDO = "--rapido" in sys.argv
CACHE = os.path.join(AQUI, "_cache_ignea", "rapido" if RAPIDO else "final")
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_ignea", "numba"))

import numpy as np  # noqa: E402
import trimesh  # noqa: E402
from numba import njit, prange  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import (Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, UNIR, TEMP_INICIO,  # noqa: E402,F401
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR)

FATOR = 1.7 if RAPIDO else 1.0
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "ignea.glb")


def tri(n):
    return int(n / (FATOR * FATOR)) if RAPIDO else int(n)


def ps(p):
    return p * FATOR


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-12)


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


def base_xy(x, y):
    """Rotação local->mundo com eixo X ao longo de x e Y o mais perto de y."""
    x = unit(x)
    y = np.array(y, float)
    y = unit(y - x * x.dot(y))
    z = np.cross(x, y)
    return np.stack([x, y, z], axis=1)


def tubo(m, campo, pts, raios, k=0.02, op=UNIR):
    """Tubo por uma lista de pontos (cones arredondados encadeados)."""
    for i in range(len(pts) - 1):
        m.cone(campo, pts[i], pts[i + 1], raios[i], raios[i + 1], k=k if i == 0 else k * 0.5, op=op)
    return m


def membro(m, campo, pts, raios, k=0.03, junta=1.1, k_junta=0.03):
    """Membro articulado: segmentos afunilados com juntas salientes."""
    for i in range(len(pts) - 1):
        m.cone(campo, pts[i], pts[i + 1], raios[i], raios[i + 1] * 0.85, k=k if i == 0 else 0.0)
        if i + 1 < len(pts) - 1:
            m.esfera(campo, pts[i + 1], raios[i + 1] * junta, k=k_junta)
    return m


def espinho(m, campo, base, ponta, largura, espessura=None, eixo_largura=(1, 0, 0), k=0.02):
    """Espinho/lâmina facetada (seção de losango)."""
    esp = espessura if espessura is not None else largura * 0.7
    eixo = unit(np.subtract(ponta, base))
    u = np.array(eixo_largura, float)
    if abs(u.dot(eixo)) > 0.95:
        u = np.array([0, 0, 1.0]) if abs(eixo[2]) < 0.9 else np.array([0, 1.0, 0])
    return m.lamina(campo, base, ponta, largura, esp, u, k=k)


# =============================================================================
#  Ruídos (numba): gradiente, fbm, cristas, Voronoi
# =============================================================================
@njit(cache=True, fastmath=True)
def _hash(ix, iy, iz, s):
    h = (ix * 374761393 + iy * 668265263 + iz * 1274126177 + s * 1442695041) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return h ^ (h >> 16)


@njit(cache=True, fastmath=True)
def _hf(h, k):
    g = ((h + k * 2654435769) & 0xFFFFFFFF) * 2246822519
    g = (g ^ (g >> 15)) & 0xFFFFFFFF
    g = (g * 3266489917) & 0xFFFFFFFF
    g = g ^ (g >> 13)
    return (g & 0xFFFFFF) / 16777216.0


@njit(cache=True, fastmath=True)
def _gr(h, x, y, z):
    hh = h & 15
    u = x if hh < 8 else y
    if hh < 4:
        v = y
    elif hh == 12 or hh == 14:
        v = x
    else:
        v = z
    r = u if (hh & 1) == 0 else -u
    return r + (v if (hh & 2) == 0 else -v)


@njit(cache=True, fastmath=True)
def perlin(x, y, z, s):
    x0 = math.floor(x)
    y0 = math.floor(y)
    z0 = math.floor(z)
    fx = x - x0
    fy = y - y0
    fz = z - z0
    ix = int(x0)
    iy = int(y0)
    iz = int(z0)
    u = fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
    v = fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0)
    w = fz * fz * fz * (fz * (fz * 6.0 - 15.0) + 10.0)
    a = _gr(_hash(ix, iy, iz, s), fx, fy, fz)
    b = _gr(_hash(ix + 1, iy, iz, s), fx - 1, fy, fz)
    c = _gr(_hash(ix, iy + 1, iz, s), fx, fy - 1, fz)
    d = _gr(_hash(ix + 1, iy + 1, iz, s), fx - 1, fy - 1, fz)
    e = _gr(_hash(ix, iy, iz + 1, s), fx, fy, fz - 1)
    f = _gr(_hash(ix + 1, iy, iz + 1, s), fx - 1, fy, fz - 1)
    g = _gr(_hash(ix, iy + 1, iz + 1, s), fx, fy - 1, fz - 1)
    h = _gr(_hash(ix + 1, iy + 1, iz + 1, s), fx - 1, fy - 1, fz - 1)
    x1 = a + (b - a) * u
    x2 = c + (d - c) * u
    x3 = e + (f - e) * u
    x4 = g + (h - g) * u
    y1 = x1 + (x2 - x1) * v
    y2 = x3 + (x4 - x3) * v
    return (y1 + (y2 - y1) * w) * 0.9


@njit(cache=True, fastmath=True)
def fbm(x, y, z, oit, s):
    soma = 0.0
    a = 1.0
    norm = 0.0
    for o in range(oit):
        soma += perlin(x, y, z, s + o * 31) * a
        norm += a
        a *= 0.5
        nx = 1.62 * x + 1.18 * y - 0.06 * z
        ny = -1.10 * x + 1.55 * y + 0.71 * z
        nz = 0.46 * x - 0.55 * y + 1.88 * z
        x, y, z = nx + 5.3, ny + 1.7, nz + 9.1
    return soma / norm


@njit(cache=True, fastmath=True)
def cristas(x, y, z, oit, s):
    soma = 0.0
    a = 1.0
    norm = 0.0
    for o in range(oit):
        r = 1.0 - abs(perlin(x, y, z, s + o * 57))
        soma += r * r * a
        norm += a
        a *= 0.5
        nx = 1.62 * x + 1.18 * y - 0.06 * z
        ny = -1.10 * x + 1.55 * y + 0.71 * z
        nz = 0.46 * x - 0.55 * y + 1.88 * z
        x, y, z = nx + 2.1, ny + 7.7, nz + 3.3
    return soma / norm


@njit(cache=True, fastmath=True)
def voronoi_c(x, y, z, s):
    """Voronoi 3D: (F1, F2, hash, centro da célula mais próxima)."""
    ix = int(math.floor(x))
    iy = int(math.floor(y))
    iz = int(math.floor(z))
    f1 = 1e9
    f2 = 1e9
    h1 = 0
    bx = 0.0
    by = 0.0
    bz = 0.0
    for k in range(27):
        cx = ix + (k % 3) - 1
        cy = iy + ((k // 3) % 3) - 1
        cz = iz + (k // 9) - 1
        h = _hash(cx, cy, cz, s)
        px = cx + 0.1 + 0.8 * _hf(h, 1)
        py = cy + 0.1 + 0.8 * _hf(h, 2)
        pz = cz + 0.1 + 0.8 * _hf(h, 3)
        dd = (px - x) ** 2 + (py - y) ** 2 + (pz - z) ** 2
        if dd < f1:
            f2 = f1
            f1 = dd
            h1 = h
            bx, by, bz = px, py, pz
        elif dd < f2:
            f2 = dd
    return math.sqrt(f1), math.sqrt(f2), h1, bx, by, bz


@njit(cache=True, fastmath=True)
def _suave(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


# =============================================================================
#  Relevos (aplicados na grade, só perto da superfície)
# =============================================================================
PAR = ["cx", "cy", "cz", "amp", "freq", "oit", "sem", "torcer",
       "fenda", "fenda_larg", "fenda_freq", "fenda_sumir", "fenda_esticar",
       "faceta", "faceta_freq", "crista", "crista_freq",
       "estr", "estr_freq", "estr_ondular", "frente_z", "frente_larg"]


def par(**kw):
    p = np.zeros(len(PAR))
    pad = dict(amp=0.02, freq=3.0, oit=3, sem=1, torcer=0.5,
               fenda=0.0, fenda_larg=0.03, fenda_freq=2.0, fenda_sumir=0.3, fenda_esticar=1.0,
               faceta=0.0, faceta_freq=2.0, crista=0.0, crista_freq=2.0,
               estr=0.0, estr_freq=6.0, estr_ondular=0.3, frente_z=0.0, frente_larg=0.0)
    pad.update(kw)
    for i, k in enumerate(PAR):
        if k in pad:
            p[i] = pad[k]
    return p


@njit(parallel=True, fastmath=True, cache=True)
def _k_crosta(pts, d, p):
    """Casca de rocha: fbm distorcido + placas facetadas + estratos +
    FENDAS de Voronoi que atravessam a casca (o magma aparece no fundo).
    frente_larg > 0 alarga as fendas no lado -Z (face aquecida do meteoro)."""
    n = pts.shape[0]
    out = np.empty(n)
    amp, fr, oit, sem, torcer = p[3], p[4], int(p[5]), int(p[6]), p[7]
    for i in prange(n):
        x = pts[i, 0] - p[0]
        y = pts[i, 1] - p[1]
        z = pts[i, 2] - p[2]
        wx = perlin(x * fr * 0.5, y * fr * 0.5, z * fr * 0.5, sem + 101) * torcer
        wy = perlin(x * fr * 0.5 + 7.1, y * fr * 0.5, z * fr * 0.5, sem + 102) * torcer
        wz = perlin(x * fr * 0.5, y * fr * 0.5 + 3.7, z * fr * 0.5, sem + 103) * torcer
        qx = x + wx / fr
        qy = y + wy / fr
        qz = z + wz / fr
        dd = d[i] - fbm(qx * fr, qy * fr, qz * fr, oit, sem) * amp
        if p[15] > 0.0:
            cf = p[16]
            dd -= (cristas(qx * cf, qy * cf, qz * cf, 3, sem + 7) - 0.45) * p[15]
        if p[17] > 0.0:
            s = (y + perlin(x * 0.5, y * 0.2, z * 0.5, sem + 17) * p[19]) * p[18]
            cam = math.floor(s)
            f = s - cam
            dur = _hf(_hash(int(cam), 3, 7, sem), 1)
            jt = min(f, 1.0 - f)
            dd += p[17] * (dur * 0.6 + 0.8 * (1.0 - _suave(0.0, 0.18, jt)))
        if p[13] > 0.0 or p[8] > 0.0:
            ff = p[14] if p[13] > 0.0 else p[10]
            if p[8] > 0.0:
                ff = p[10]
            es = p[12]
            g1, g2, hc, ccx, ccy, ccz = voronoi_c(qx * ff, qy * ff / es, qz * ff, sem + 41)
            if p[13] > 0.0:
                tx = _hf(hc, 4) - 0.5
                ty = _hf(hc, 5) - 0.5
                tz = _hf(hc, 6) - 0.5
                tn = math.sqrt(tx * tx + ty * ty + tz * tz) + 1e-9
                rampa = ((qx * ff - ccx) * tx + (qy * ff / es - ccy) * ty + (qz * ff - ccz) * tz) / tn
                # facetas sempre para FORA (lascas salientes): o magma só aparece nas fendas
                dd += p[13] * (rampa - 0.55 - 0.6 * _hf(hc, 7)) / ff
            if p[8] > 0.0:
                borda = (g2 - g1) * 0.5 / ff
                larg = p[9] * (0.55 + 0.9 * _hf(hc, 8))
                if p[21] > 0.0:
                    larg += p[21] * _suave(p[20] + 0.6, p[20] - 0.6, z)
                vis = _suave(-p[11], 0.5 - p[11], perlin(qx * ff * 0.6, qy * ff * 0.6, qz * ff * 0.6, sem + 13))
                larg *= vis
                if larg > 1e-4:
                    # fenda = laje fina ao longo da borda da célula (subtração)
                    corte = larg - borda
                    h = max(0.012 - abs(dd + corte), 0.0) / 0.012
                    dd = max(dd, corte) + h * h * 0.003
        out[i] = dd
    return out


def crosta(**kw):
    p = par(**kw)
    return lambda pts, d: _k_crosta(pts, d, p)


@njit(parallel=True, fastmath=True, cache=True)
def _k_basalto(pts, d, p):
    """Relevo fino de coluna basáltica: rugosidade, estrias horizontais de
    resfriamento e lascas nas quinas."""
    n = pts.shape[0]
    out = np.empty(n)
    amp, fr, sem = p[3], p[4], int(p[6])
    for i in prange(n):
        x = pts[i, 0]
        y = pts[i, 1]
        z = pts[i, 2]
        dd = d[i] - fbm(x * fr, y * fr, z * fr, 3, sem) * amp
        # estrias de resfriamento (chisel marks)
        s = y * p[18] + perlin(x * 2.0, y * 0.5, z * 2.0, sem + 5) * 1.5
        dd += p[17] * (0.5 + 0.5 * math.sin(s * 6.2831)) ** 4
        if p[15] > 0.0:
            cf = p[16]
            dd -= (cristas(x * cf, y * cf, z * cf, 3, sem + 7) - 0.5) * p[15]
        out[i] = dd
    return out


def basalto(**kw):
    p = par(**kw)
    return lambda pts, d: _k_basalto(pts, d, p)


@njit(parallel=True, fastmath=True, cache=True)
def _k_vulcao(pts, d, p):
    """Ravinas radiais de erosão na encosta do vulcão + derrames antigos."""
    n = pts.shape[0]
    out = np.empty(n)
    amp, fr, sem = p[3], p[4], int(p[6])
    for i in prange(n):
        x = pts[i, 0]
        y = pts[i, 1]
        z = pts[i, 2]
        r = math.sqrt(x * x + z * z) + 1e-6
        a = math.atan2(z, x)
        aw = a + perlin(r * 3.0, y * 3.0, 0.5, sem + 3) * 0.35
        rav = 0.0
        for o in range(3):
            nn = 18.0 * (o + 1) * 1.7
            sv = 0.5 + 0.5 * math.sin(aw * nn + perlin(r * 4.0 * (o + 1), 0.0, a, sem + o) * 2.0)
            rav += (sv ** 6) / (o + 1.0)
        enc = _suave(0.04, 0.25, r) * _suave(1.05, 0.55, r)
        dd = d[i] + rav * p[17] * enc
        dd -= fbm(x * fr, y * fr, z * fr, 4, sem) * amp
        dd -= (cristas(x * fr * 1.5, y * fr * 1.5, z * fr * 1.5, 3, sem + 9) - 0.45) * p[15]
        out[i] = dd
    return out


def vulcao_rel(**kw):
    p = par(**kw)
    return lambda pts, d: _k_vulcao(pts, d, p)


# =============================================================================
#  Malhador estendido: relevos + campos derivados ("magma" = casca encolhida)
# =============================================================================

@njit(parallel=True, fastmath=True, cache=True)
def _k_escamas(pts, d, p):
    """Escamas marcadas (pele dos Ígneos): cada célula de Voronoi é uma placa
    levemente abaulada e inclinada para trás (sobreposição), com borda seca."""
    n = pts.shape[0]
    out = np.empty(n)
    amp, ff, sem = p[3], p[4], int(p[6])
    larg, es, tilt = p[9], p[12], p[13]
    for i in prange(n):
        x = pts[i, 0]
        y = pts[i, 1]
        z = pts[i, 2]
        g1, g2, hc, ccx, ccy, ccz = voronoi_c(x * ff, y * ff / es, z * ff, sem)
        borda = (g2 - g1) * 0.5
        alto = _suave(0.0, larg, borda)
        # inclinação: a borda de baixo (y menor) da escama fica mais alta
        rampa = (ccy - y * ff / es) * tilt
        out[i] = d[i] - amp * (alto * (0.75 + 0.25 * _hf(hc, 3)) + rampa * alto)
    return out


def escamas(**kw):
    p = par(**kw)
    return lambda pts, d: _k_escamas(pts, d, p)


def _campo_total(modelo, extra, deriv):
    def f(pts):
        pts = np.ascontiguousarray(pts, np.float64)
        d = sdf.avaliar_pontos(modelo, pts)
        base = d.copy()
        for fi, nome in enumerate(modelo.campos):
            if nome in extra:
                fn, lim = extra[nome]
                col = d[:, fi]
                sel = np.abs(col) < lim
                if sel.any():
                    col[sel] = fn(np.ascontiguousarray(pts[sel]), np.ascontiguousarray(col[sel]))
                d[:, fi] = col
        for nome, (fonte, desl) in deriv.items():
            fi = modelo.campos.index(nome)
            fo = modelo.campos.index(fonte)
            d[:, fi] = np.minimum(d[:, fi], base[:, fo] + desl)
        return d
    return f


# campos de pedra saem com normais duras (facetas e fraturas nítidas)
DUROS_PADRAO = {"crosta": 32, "rocha": 34, "basalto": 32, "obsidiana": 26, "chifre": 30, "casco": 36,
                "armadura": 30, "metal": 38, "escuro": 38}


def malhar(modelo, bmin, bmax, passo, alvos, extra=None, deriv=None, suavizar=None, duros=None,
           banda=1.5, cores="ao_conv", sombra_ext=None, eps_normal=None, verbose=False, min_parte=0.004,
           suaves=()):
    """sdf.malhar + relevos extra[campo] = (fn, lim) + campos derivados
    deriv[campo] = (fonte, deslocamento): campo = fonte (sem relevo) + desl."""
    import trimesh
    from dc import dual_contouring
    import pyfqmr
    extra = extra or {}
    deriv = deriv or {}
    bmin = np.array(bmin, float)
    bmax = np.array(bmax, float)
    n = np.ceil((bmax - bmin) / passo).astype(int) + 1
    arr = modelo.arrays()
    t0 = time.time()
    bnd = float(banda)
    for fonte, desl in deriv.values():
        # a superfície derivada (magma) precisa cair na banda avaliada exata
        bnd = max(bnd, (abs(desl) + 2 * passo) / (4 * passo * 1.73) + 0.3)
    vol = sdf._grade(bmin, passo, int(n[0]), int(n[1]), int(n[2]), 4, bnd, *arr, len(modelo.campos))
    base = {}
    for nome, (fonte, desl) in deriv.items():
        base[nome] = vol[modelo.campos.index(fonte)].copy()
    for fi, nome in enumerate(modelo.campos):
        if nome in extra:
            fn, lim = extra[nome]
            v = vol[fi]
            idx = np.nonzero(np.abs(v) < lim)
            if len(idx[0]):
                pts = bmin + np.stack(idx, 1) * passo
                v[idx] = fn(np.ascontiguousarray(pts), v[idx].astype(np.float64)).astype(np.float32)
    for nome, (fonte, desl) in deriv.items():
        fi = modelo.campos.index(nome)
        vol[fi] = np.minimum(vol[fi], base[nome] + desl)
    if verbose:
        print(f"  grade {n[0]}x{n[1]}x{n[2]} ({len(modelo.prims)} prims) em {time.time() - t0:.1f}s")
    campo = _campo_total(modelo, extra, deriv)
    suavizar = suavizar or {}
    duros = duros or {}
    malhas = {}
    for fi, nome in enumerate(modelo.campos):
        if nome not in alvos:
            continue
        v = vol[fi]
        if v.min() > 0 or v.max() < 0:
            continue
        v = np.pad(v, 1, constant_values=1.0)
        # DUAL CONTOURING: um vértice por célula, no ponto da QEF dos planos
        # tangentes (gradiente exato do campo com relevo) -> quinas e vincos
        # ficam sobre a aresta real, sem o bisel do marching cubes
        verts, faces = dual_contouring(v, bmin - passo, passo,
                                       lambda p_, _fi=fi: _normais(campo, p_, _fi, passo * 0.1))
        m = trimesh.Trimesh(verts, faces, process=True)
        if m.volume < 0:
            m.invert()
        # pouca suavização: arestas vivas (diretriz "nada arredondado")
        it = suavizar.get(nome, 0)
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
        if len(partes) > 1 and min_parte > 0:
            maior = max(len(p_.faces) for p_ in partes)
            m = trimesh.util.concatenate([p_ for p_ in partes if len(p_.faces) >= max(16, maior * min_parte)])
        if nome in duros or (nome in DUROS_PADRAO and nome not in suaves):
            m = trimesh.graph.smooth_shade(m, angle=math.radians(duros.get(nome, DUROS_PADRAO.get(nome, 30))))
        else:
            m.vertex_normals = _normais(campo, m.vertices, fi, eps_normal or passo * 0.6)
        _cores(campo, m, fi, cores, sombra_ext)
        malhas[nome] = m
        if verbose:
            print(f"  {nome}: {len(m.faces)} tri")
    return malhas


def _normais(campo, v, fi, eps):
    g = np.zeros_like(v)
    for eixo in range(3):
        dv = np.zeros(3)
        dv[eixo] = eps
        g[:, eixo] = campo(v + dv)[:, fi] - campo(v - dv)[:, fi]
    nn = np.linalg.norm(g, axis=1, keepdims=True)
    return g / np.maximum(nn, 1e-12)


def _cores(campo, m, fi, modo="ao_conv", sombra=None, escala_ao=1.0):
    import trimesh
    nrm = m.vertex_normals
    v = m.vertices
    ao = np.zeros(len(v))
    esc = 0.0
    for i, h in enumerate([0.04, 0.12, 0.3, 0.6]):
        h = h * escala_ao
        p_ = v + nrm * h
        dm = campo(p_).min(axis=1)
        if sombra is not None:
            dm = np.minimum(dm, sombra(p_))
        w = 1.0 / (1.6 ** i)
        ao += w * np.clip(h - dm, 0.0, h) / h
        esc += w
    ao = np.clip(1.0 - ao / esc * 1.5, 0.0, 1.0)
    L = trimesh.smoothing.laplacian_calculation(m, equal_weight=True)
    lap = L.dot(v) - v
    arestas = m.edges_unique_length.mean()
    conv = np.clip(0.5 - (lap * nrm).sum(axis=1) / max(arestas, 1e-6) * 2.0, 0.0, 1.0)
    cores = np.zeros((len(v), 4), np.uint8)
    if modo == "cinza":
        for e in range(3):
            cores[:, e] = (ao * 255).astype(np.uint8)
        cores[:, 3] = (conv * 255).astype(np.uint8)
    else:
        cores[:, 0] = (ao * 255).astype(np.uint8)
        cores[:, 1] = (conv * 255).astype(np.uint8)
        cores[:, 2] = 0
        cores[:, 3] = 255
    m.visual.vertex_colors = cores


def _dist_grad(m, fi, p, eps=0.004):
    d = np.eye(3) * eps
    todos = np.concatenate([p, p + d[0], p - d[0], p + d[1], p - d[1], p + d[2], p - d[2]])
    v = sdf.avaliar_pontos(m, todos)[:, fi].reshape(7, -1)
    g = np.stack([v[1] - v[2], v[3] - v[4], v[5] - v[6]], axis=1)
    g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-12)
    return v[0], g


def projetar(m, campo, pts, desloc=0.0, it=12):
    """Leva pontos até a superfície do campo e afasta 'desloc' pela normal."""
    fi = m.campos.index(campo)
    p_ = np.atleast_2d(np.array(pts, float)).copy()
    for _ in range(it):
        d, g = _dist_grad(m, fi, p_)
        p_ -= g * d[:, None]
    _, g = _dist_grad(m, fi, p_)
    return p_ + g * desloc, g


def fibonacci(n, semente=0.0):
    out = []
    ga = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        y = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(1 - y * y)
        a = ga * i + semente
        out.append(np.array([math.cos(a) * r, y, math.sin(a) * r]))
    return out


def peca(m, bmin, bmax, passo, alvos, **kw):
    d = dict(modelo=m, bmin=bmin, bmax=bmax, passo=passo, alvos=alvos)
    d.update(kw)
    return d


def placa(m, campo, pts, y0, y1, kb=0.02, k=0.0, op_unir=True):
    """Placa de polígono CONVEXO (pts = [(x, z)]) entre y0 e y1 (asa, lâmina)."""
    pts = [np.array(p_, float) for p_ in pts]
    xs = [p_[0] for p_ in pts]
    zs = [p_[1] for p_ in pts]
    cx, cz = (min(xs) + max(xs)) * 0.5, (min(zs) + max(zs)) * 0.5
    hx, hz = (max(xs) - min(xs)) * 0.5 + 0.05, (max(zs) - min(zs)) * 0.5 + 0.05
    m.caixa(campo, (cx, (y0 + y1) * 0.5, cz), (hx, (y1 - y0) * 0.5 + 0.05, hz), op=TEMP_INICIO)
    area = 0.0
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        area += a[0] * b[1] - b[0] * a[1]
    sg = 1.0 if area > 0 else -1.0
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        dd = b - a
        n = np.array([dd[1], 0.0, -dd[0]]) * sg
        m.plano(campo, n, (a[0], 0, a[1]), k=kb, op=TEMP_INTERSECTAR)
    m.plano(campo, (0, 1, 0), (0, y1, 0), k=kb * 0.5, op=TEMP_INTERSECTAR)
    m.plano(campo, (0, -1, 0), (0, y0, 0), k=kb * 0.5, op=TEMP_INTERSECTAR)
    return m.gravar(campo, k)



# -----------------------------------------------------------------------------
#  Formas TALHADAS (nada inflado): bloco = caixa com as quinas chanfradas por
#  um octaedro (14 faces planas, arestas vivas). E()/S() substituem elipsoides
#  e esferas nas criaturas de rocha; a junção usa k pequeno (junta marcada).
# -----------------------------------------------------------------------------
def _sem_de(c, r):
    c = np.asarray(c, float)
    return int(abs(c[0] * 1000.3 + c[1] * 7919.7 + c[2] * 104729.1 + float(np.sum(r)) * 31337.0)) % (2 ** 31)


def bloco(m, campo, c, meia, rot=None, chanfro=0.8, k=0.0, giro=10.0):
    meia = np.asarray(meia, float)
    rng = np.random.default_rng(_sem_de(c, meia))
    R = np.eye(3) if rot is None else np.asarray(rot, float)
    if giro > 0:
        R = R @ rot_euler(x=rng.uniform(-giro, giro), y=rng.uniform(-giro, giro), z=rng.uniform(-giro, giro))
    s = float(meia.sum()) * chanfro * rng.uniform(0.94, 1.06)
    m.caixa(campo, c, meia, rot=R, op=TEMP_INICIO)
    m.octaedro(campo, c, s, rot=R @ rot_euler(y=rng.uniform(-25, 25)), op=TEMP_INTERSECTAR)
    return m.gravar(campo, k)


def E(m, campo, c, raios, k=0.0, rot=None, op=UNIR):
    """Elipsoide -> bloco talhado (só para união; recortes seguem elipsoides)."""
    if op != UNIR:
        return m.elipsoide(campo, c, raios, k=k, rot=rot, op=op)
    return bloco(m, campo, c, np.asarray(raios, float) * 0.9, rot=rot, k=k * 0.35)


def S(m, campo, c, r, k=0.0, op=UNIR):
    if op != UNIR:
        return m.esfera(campo, c, r, k=k, op=op)
    return bloco(m, campo, c, (r * 0.86, r * 0.86, r * 0.86), k=k * 0.35, giro=40.0)


def estilhaco(m, campo, base, ponta, raio, rng, n_faces=7, k=0.015, torcao=0.0):
    """Estilhaço de obsidiana: cone cortado por planos inclinados ao acaso
    (faces de fratura conchoidal, quinas vivas)."""
    base = np.array(base, float)
    ponta = np.array(ponta, float)
    eixo = unit(ponta - base)
    L = np.linalg.norm(ponta - base)
    u = unit(np.cross(eixo, [0.31, 0.77, 0.55]))
    v = np.cross(eixo, u)
    m.cone(campo, base - eixo * raio * 0.3, ponta, raio * 1.25, raio * 0.04, op=TEMP_INICIO)
    for j in range(n_faces):
        a = 2 * math.pi * j / n_faces + rng.uniform(-0.3, 0.3) + torcao
        # inclinação axial proporcional ao afunilamento (raio/L): o corte acompanha
        # o cone e não decepa estilhaços longos
        nrm = unit(math.cos(a) * u + math.sin(a) * v + eixo * rng.uniform(0.4, 1.1) * min(raio / max(L, 1e-3), 0.35))
        dist = raio * rng.uniform(0.7, 0.95)
        m.plano(campo, nrm, base + nrm * dist, k=k * 0.5, op=TEMP_INTERSECTAR)
    # bisel da ponta
    nrm = unit(eixo + u * rng.uniform(-0.6, 0.6) + v * rng.uniform(-0.6, 0.6))
    m.plano(campo, nrm, ponta - eixo * L * rng.uniform(0.02, 0.1), k=k * 0.5, op=TEMP_INTERSECTAR)
    return m.gravar(campo, k)


# =============================================================================
#  GOLEM DE MAGMA — andador de rocha (origem nos pés, altura ~6.6 m).
#  Pivôs: corpo (bacia), coxa_d/e, joelho_d/e, torso (mira o jogador).
# =============================================================================
REL_GOLEM = dict(amp=0.025, freq=1.6, oit=3, sem=11, torcer=0.7, fenda=1.0, fenda_larg=0.04, fenda_freq=1.6,
                 fenda_sumir=0.15, faceta=0.2, crista=0.045, crista_freq=1.8)


def golem_corpo():
    m = Modelo(["crosta", "magma"])
    C = "crosta"
    E(m, C, (0, 2.95, 0.05), (0.95, 0.5, 0.62), rot=rot_euler(x=8))
    E(m, C, (0, 2.62, 0.0), (0.62, 0.36, 0.5), k=0.25)
    for s in (-1, 1):
        S(m, C, (0.72 * s, 2.86, 0.02), 0.42, k=0.2)
    # pedras da cintura (cinturão de lajes)
    for j in range(7):
        a = -1.2 + j * 0.4
        E(m, C, (math.sin(a) * 0.95, 3.28, -math.cos(a) * 0.62 + 0.1), (0.26, 0.2, 0.18),
                    rot=rot_euler(y=math.degrees(a), x=-15), k=0.08)
    return peca(m, (-1.4, 2.0, -1.0), (1.4, 3.7, 1.1), ps(0.02), {C: tri(5000), "magma": tri(900)},
                extra={C: (crosta(**REL_GOLEM), 0.3)}, deriv={"magma": (C, 0.075)})


def golem_coxa():
    m = Modelo(["crosta", "magma"])
    C = "crosta"
    m.cone(C, (0, 0.05, 0), (0.04, -1.3, -0.16), 0.44, 0.33)
    E(m, C, (0.06, -0.55, -0.12), (0.4, 0.55, 0.36), rot=rot_euler(x=-8), k=0.18)
    E(m, C, (0.18, -0.25, 0.05), (0.26, 0.4, 0.28), k=0.15)
    S(m, C, (0.04, -1.38, -0.2), 0.34, k=0.12)
    E(m, C, (0.04, -1.3, -0.48), (0.24, 0.26, 0.16), k=0.08)
    return peca(m, (-0.7, -1.85, -0.85), (0.75, 0.55, 0.65), ps(0.016), {C: tri(2600), "magma": tri(400)},
                extra={C: (crosta(**dict(REL_GOLEM, sem=13)), 0.3)}, deriv={"magma": (C, 0.07)})


def golem_joelho():
    m = Modelo(["crosta", "magma"])
    C = "crosta"
    m.cone(C, (0, 0, 0), (0, -1.12, 0.12), 0.34, 0.3)
    E(m, C, (0, -0.4, 0.08), (0.34, 0.5, 0.32), k=0.15)
    # pé: laje larga com três dedos de pedra
    E(m, C, (0, -1.27, -0.05), (0.48, 0.22, 0.62), k=0.14)
    for s in (-1, 0, 1):
        E(m, C, (0.25 * s, -1.33, -0.62 + abs(s) * 0.08), (0.17, 0.14, 0.22), rot=rot_euler(y=-14 * s), k=0.06)
    E(m, C, (0, -1.3, 0.42), (0.26, 0.16, 0.2), k=0.08)
    m.plano(C, (0, -1, 0), (0, -1.45, 0), k=0.05, op=INTERSECTAR)
    return peca(m, (-0.75, -1.55, -1.0), (0.75, 0.45, 0.75), ps(0.016), {C: tri(2600), "magma": tri(400)},
                extra={C: (crosta(**dict(REL_GOLEM, sem=17)), 0.3)}, deriv={"magma": (C, 0.07)})


def golem_torso():
    m = Modelo(["crosta", "magma", "obsidiana", "olho"])
    C, M, O, Ol = "crosta", "magma", "obsidiana", "olho"
    rng = np.random.default_rng(5)
    # peito corcunda inclinado para a frente
    E(m, C, (0, 0.95, 0.15), (1.2, 0.9, 0.82), rot=rot_euler(x=-18))
    E(m, C, (0, 0.25, 0.05), (0.85, 0.55, 0.6), k=0.35)
    E(m, C, (0, 1.45, 0.45), (0.95, 0.55, 0.6), rot=rot_euler(x=-25), k=0.3)
    # ombros de pedrona
    for s in (-1, 1):
        E(m, C, (1.28 * s, 1.42, 0.12), (0.66, 0.6, 0.62), rot=rot_euler(z=-20 * s), k=0.25)
        E(m, C, (1.0 * s, 1.75, 0.3), (0.45, 0.32, 0.45), k=0.2)
    # cabeça enterrada entre os ombros, testa pesada
    E(m, C, (0, 1.72, -0.62), (0.4, 0.36, 0.42), k=0.22)
    E(m, C, (0, 1.92, -0.82), (0.42, 0.12, 0.2), rot=rot_euler(x=-12), k=0.08)
    E(m, C, (0, 1.5, -0.92), (0.3, 0.16, 0.18), k=0.1)
    # boca (fresta incandescente) e olhos
    m.caixa(C, (0, 1.55, -1.05), (0.22, 0.035, 0.2), arred=0.02, k=0.03, op=SUBTRAIR)
    E(m, M, (0, 1.55, -0.95), (0.2, 0.06, 0.12))
    for s in (-1, 1):
        S(m, C, (0.16 * s, 1.78, -1.0), 0.085, k=0.02, op=SUBTRAIR)
        m.esfera(Ol, (0.16 * s, 1.78, -0.98), 0.07)
    # braços de gorila: braço, antebraço grosso e punho
    for s in (-1, 1):
        o = np.array([1.45 * s, 1.28, 0.05])
        cot = np.array([1.68 * s, 0.15, -0.22])
        pul = np.array([1.62 * s, -0.85, -0.58])
        m.cone(C, o, cot, 0.42, 0.34, k=0.2)
        S(m, C, cot, 0.38, k=0.12)
        m.cone(C, cot, pul, 0.38, 0.44, k=0.1)
        E(m, C, (1.72 * s, -0.35, -0.38), (0.36, 0.48, 0.38), rot=rot_euler(x=-20), k=0.15)
        E(m, C, (1.62 * s, -1.18, -0.68), (0.46, 0.4, 0.48), k=0.12)
        for j in range(4):
            S(m, C, (1.62 * s + (j - 1.5) * 0.2 * s, -1.4, -0.98 + abs(j - 1.5) * 0.05), 0.16, k=0.05)
        # estilhaços de obsidiana nas costas dos punhos
        for j in range(2):
            b = np.array([1.75 * s + 0.12 * j * s, -0.6 - j * 0.3, -0.35])
            estilhaco(m, O, b, b + np.array([0.45 * s, 0.25, 0.4]), 0.11, rng)
    # cristais de obsidiana brotando das costas e ombros
    for j, (x, y, z, dx, dy, dz, r) in enumerate([
            (0.0, 1.8, 0.75, 0.0, 1.0, 0.7, 0.2), (0.45, 1.65, 0.85, 0.5, 0.9, 0.6, 0.16),
            (-0.5, 1.7, 0.8, -0.5, 1.0, 0.5, 0.17), (1.3, 1.95, 0.2, 0.6, 1.0, 0.2, 0.15),
            (-1.25, 1.95, 0.25, -0.7, 1.0, 0.25, 0.16), (0.25, 1.2, 1.0, 0.2, 0.3, 1.0, 0.13),
            (-0.3, 1.25, 1.0, -0.3, 0.4, 1.0, 0.12)]):
        b = np.array([x, y, z])
        L = 0.75 + rng.uniform(0, 0.4)
        estilhaco(m, O, b - unit((dx, dy, dz)) * 0.25, b + unit((dx, dy, dz)) * L, r, rng)
    # fissura aberta no peito (núcleo exposto)
    E(m, C, (0.1, 0.95, -0.72), (0.14, 0.5, 0.25), rot=rot_euler(z=12), k=0.05, op=SUBTRAIR)
    return peca(m, (-2.3, -1.75, -1.4), (2.3, 2.75, 1.85), ps(0.02),
                {C: tri(16000), M: tri(3000), O: tri(1600), Ol: tri(200)},
                extra={C: (crosta(**dict(REL_GOLEM, sem=19)), 0.3)}, deriv={M: (C, 0.08)},
                duros={O: 25})


# =============================================================================
#  SALAMANDRA — lagarto de magma kamikaze, planando com membranas (patágio).
#  Pivôs: corpo (cabeça, tronco, patas), cauda (balança em Y a partir da raiz).
# =============================================================================
REL_SAL = dict(amp=0.01, freq=3.4, oit=3, sem=21, torcer=0.6, fenda=1.0, fenda_larg=0.02, fenda_freq=4.2,
               fenda_sumir=0.2, faceta=0.22, crista=0.014, crista_freq=4.0)


def salamandra_corpo():
    m = Modelo(["crosta", "magma", "olho", "membrana"])
    C, M, Ol, P = "crosta", "magma", "olho", "membrana"
    rng = np.random.default_rng(7)
    # cabeça larga e achatada, focinho rombudo, mandíbula aberta
    E(m, C, (0, 0.06, -2.15), (0.42, 0.22, 0.5))
    E(m, C, (0, 0.02, -2.58), (0.3, 0.15, 0.32), k=0.15)
    for s in (-1, 1):
        E(m, C, (0.25 * s, 0.17, -2.2), (0.16, 0.12, 0.2), k=0.08)
        m.esfera(Ol, (0.27 * s, 0.2, -2.26), 0.085)
    E(m, C, (0, -0.2, -2.25), (0.36, 0.09, 0.48), rot=rot_euler(x=14), k=0.06)
    # boca aberta: corte entre as mandíbulas, garganta de magma e dentes
    E(m, C, (0, -0.07, -2.45), (0.3, 0.07, 0.42), rot=rot_euler(x=7), k=0.03, op=SUBTRAIR)
    E(m, M, (0, -0.08, -2.25), (0.25, 0.06, 0.32), rot=rot_euler(x=7))
    for s in (-1, 1):
        for j in range(4):
            z = -2.75 + j * 0.13
            x = (0.2 - j * 0.0) * s * (0.55 + 0.15 * j)
            m.cone(C, (x, -0.01, z), (x * 0.95, -0.09, z + 0.01), 0.025, 0.004)
            m.cone(C, (x * 0.95, -0.16, z + 0.05), (x * 0.92, -0.08, z + 0.05), 0.022, 0.004)
    # chifres para trás
    for s in (-1, 1):
        for j, (dy, dz, L) in enumerate([(0.05, 0.5, 0.55), (-0.08, 0.45, 0.42), (0.18, 0.35, 0.32)]):
            b = np.array([0.33 * s, 0.1 + dy * 0.5, -1.92])
            espinho(m, C, b, b + np.array([0.28 * s, dy, dz]) * L / 0.5, 0.07, eixo_largura=(0, 1, 0))
    # pescoço e tronco (ligeiro S)
    eixo = catmull([(0, 0.02, -1.8), (0, 0.08, -1.25), (0, 0.1, -0.55), (0, 0.05, 0.25), (0, 0.0, 0.85)], 7)
    raios = [0.26, 0.4, 0.5, 0.52, 0.47, 0.4, 0.3]
    for i in range(len(eixo) - 1):
        a, b = eixo[i], eixo[i + 1]
        c = (a + b) * 0.5
        r = (raios[i] + raios[i + 1]) * 0.5
        E(m, C, c, (r, r * 0.58, np.linalg.norm(b - a) * 0.75), rot=base_y(unit(b - a), (1, 0, 0)) @ rot_euler(x=90),
                    k=0.18)
    # crista dorsal de lascas de rocha
    for j in range(9):
        t = 0.08 + j * 0.105
        q = eixo[0] + (eixo[-1] - eixo[0]) * t
        b = q + np.array([0, 0.22 - abs(t - 0.5) * 0.1, 0])
        espinho(m, C, b - np.array([0, 0.12, 0]), b + np.array([0, 0.22, 0.12]), 0.06, eixo_largura=(0, 0, 1))
    # patas abertas em voo (dianteiras e traseiras), dedos espalmados
    for s in (-1, 1):
        for (o, j1, j2, mao) in [
                ((0.38, -0.05, -1.25), (0.95, -0.12, -1.45), (1.18, -0.22, -1.85), (1.25, -0.24, -2.05)),
                ((0.36, -0.06, 0.55), (0.98, -0.12, 0.72), (1.28, -0.2, 0.4), (1.45, -0.22, 0.32))]:
            o, j1, j2, mao = (np.array(v) * np.array([s, 1, 1]) for v in (o, j1, j2, mao))
            membro(m, C, [o, j1, j2], [0.17, 0.14, 0.1], k=0.1)
            E(m, C, j2 + (mao - j2) * 0.4, (0.11, 0.05, 0.12), k=0.05)
            dmao = unit(mao - j2)
            lado = unit(np.cross(dmao, [0, 1, 0]))
            for f in range(4):
                ang = (f - 1.5) * 0.42
                d = unit(dmao * math.cos(ang) + lado * math.sin(ang))
                tubo(m, C, [j2 + dmao * 0.12, j2 + dmao * 0.12 + d * 0.26, j2 + dmao * 0.12 + d * 0.38 + np.array([0, -0.04, 0])],
                     [0.035, 0.03, 0.012], k=0.03)
        # patágio: membrana entre as patas (planador incandescente)
        for j in range(5):
            u = j / 4.0
            zc = -1.25 + u * 1.75
            larg = 0.55 + 0.25 * math.sin(u * math.pi)
            m.elipsoide(P, (s * (0.42 + larg * 0.55), -0.08 - 0.03 * math.sin(u * math.pi), zc),
                        (larg * 0.62, 0.022, 0.34), rot=rot_euler(z=-6 * s), k=0.12)
        for j in range(5):
            u = j / 4.0
            zc = -1.2 + u * 1.65
            tubo(m, C, [(s * 0.4, -0.04, zc), (s * (0.85 + 0.25 * math.sin(u * math.pi)), -0.1, zc + 0.05)], [0.035, 0.02], k=0.04)
    return peca(m, (-1.75, -0.6, -3.0), (1.75, 0.7, 1.25), ps(0.012),
                {C: tri(14000), M: tri(2200), Ol: tri(300), P: tri(2400)},
                extra={C: (crosta(**REL_SAL), 0.22)}, deriv={M: (C, 0.05)}, suavizar={P: 2})


def salamandra_cauda():
    m = Modelo(["crosta", "magma"])
    C = "crosta"
    eixo = catmull([(0, 0, -0.15), (0, -0.02, 0.6), (0.06, -0.05, 1.4), (-0.05, -0.04, 2.2), (0, 0, 2.9)], 10)
    raios = np.linspace(0.32, 0.03, 10)
    for i in range(9):
        a, b = eixo[i], eixo[i + 1]
        m.cone(C, a, b, raios[i], raios[i + 1], k=0.12)
    for j in range(8):
        q = eixo[j]
        b = q + np.array([0, raios[j] * 0.5, 0])
        espinho(m, C, b, b + np.array([0, 0.18 * (1 - j / 9), 0.12]), 0.05 * (1 - j / 10), eixo_largura=(0, 0, 1))
    return peca(m, (-0.5, -0.45, -0.5), (0.5, 0.5, 3.05), ps(0.012), {C: tri(4200), "magma": tri(700)},
                extra={C: (crosta(**dict(REL_SAL, sem=23)), 0.22)}, deriv={"magma": (C, 0.045)})


# =============================================================================
#  MARIPOSA DE BRASA — corpo peludo carbonizado com anéis de brasa e asas
#  membranosas de veios incandescentes. Pivôs: corpo, asa_d, asa_e (espelho).
# =============================================================================
def mariposa_corpo():
    m = Modelo(["pelo", "brasa", "olho"])
    F, B, Ol = "pelo", "brasa", "olho"
    # cabeça, olhos compostos e colar de pelos
    m.elipsoide(F, (0, 0.0, -0.95), (0.22, 0.2, 0.2))
    for s in (-1, 1):
        m.esfera(Ol, (0.16 * s, 0.03, -1.03), 0.13)
    m.elipsoide(F, (0, 0.04, -0.76), (0.3, 0.26, 0.14), k=0.1)
    # antenas plumosas (bipectinadas)
    for s in (-1, 1):
        haste = catmull([(0.07 * s, 0.12, -1.08), (0.22 * s, 0.38, -1.36), (0.42 * s, 0.55, -1.62), (0.6 * s, 0.62, -1.82)], 14)
        tubo(m, F, haste, list(np.linspace(0.028, 0.012, 14)), k=0.02)
        for j in range(2, 13):
            p_ = haste[j]
            d = unit(haste[j + 1] - haste[j - 1])
            lado = unit(np.cross(d, [0, 1, 0]))
            Lb = 0.13 * math.sin(math.pi * j / 13) + 0.03
            for sd in (-1, 1):
                q = p_ + (lado * sd * 0.8 + d * 0.5 + np.array([0, -0.15, 0])) * Lb
                m.cone(F, p_, q, 0.011, 0.004)
    # tórax felpudo
    m.elipsoide(F, (0, 0.02, -0.42), (0.34, 0.32, 0.42), k=0.12)
    m.elipsoide(F, (0, 0.16, -0.32), (0.26, 0.2, 0.3), k=0.1)
    # abdômen: segmentos com anéis de brasa entre eles
    eixo = catmull([(0, 0.0, -0.05), (0, -0.04, 0.45), (0, -0.1, 0.95), (0, -0.2, 1.35)], 7)
    raios = [0.3, 0.31, 0.29, 0.25, 0.2, 0.14, 0.07]
    for i in range(6):
        a, b = eixo[i], eixo[i + 1]
        c = (a + b) * 0.5
        r = (raios[i] + raios[i + 1]) * 0.5
        R = base_y(unit(b - a), (1, 0, 0))
        m.elipsoide(F, c - unit(b - a) * 0.02, (r, np.linalg.norm(b - a) * 0.5, r * 0.95), rot=R, k=0.03)
    tubo(m, B, eixo, [r * 0.86 for r in raios], k=0.0)
    m.cone(B, eixo[-1], eixo[-1] + np.array([0, -0.05, 0.15]), 0.06, 0.015)
    # patas finas recolhidas
    for s in (-1, 1):
        for j, z in enumerate((-0.6, -0.42, -0.24)):
            q = np.array([0.18 * s, -0.22, z])
            j1 = np.array([0.42 * s, -0.36, z - 0.12 + 0.1 * j])
            j2 = np.array([0.38 * s, -0.62, z + 0.1 + 0.1 * j])
            membro(m, F, [q, j1, j2], [0.04, 0.032, 0.018], k=0.02)
    return peca(m, (-0.8, -0.8, -2.0), (0.8, 0.8, 1.6), ps(0.009),
                {F: tri(9000), B: tri(1200), Ol: tri(500)},
                extra={F: (crosta(amp=0.03, freq=11.0, oit=2, sem=31, torcer=0.9, crista=0.035, crista_freq=9.0), 0.08)})


def mariposa_asa():
    m = Modelo(["membrana", "veia"])
    Mb, V = "membrana", "veia"
    esp0, esp1 = -0.016, 0.016
    # asa anterior (triangular, ponta falcada) e posterior (arredondada)
    placa(m, Mb, [(0.0, -0.16), (0.7, -0.3), (1.55, -0.42), (2.05, -0.38), (2.1, -0.2), (1.6, 0.25), (0.9, 0.42), (0.1, 0.22)],
          esp0, esp1, kb=0.05)
    placa(m, Mb, [(0.02, 0.15), (0.6, 0.35), (1.15, 0.55), (1.38, 0.85), (1.1, 1.1), (0.55, 1.0), (0.12, 0.6)],
          esp0 - 0.01, esp1 - 0.01, kb=0.08, k=0.04)
    # bordos ondulados (recortes) na margem de fuga
    for (x, z, r) in [(1.95, 0.0, 0.11), (1.75, 0.18, 0.1), (1.45, 0.34, 0.1), (1.32, 0.98, 0.09), (1.0, 1.12, 0.1), (0.68, 1.1, 0.09)]:
        m.esfera(Mb, (x + 0.04, 0, z + 0.06), r, k=0.03, op=SUBTRAIR)
    # nervuras incandescentes saindo da raiz
    for (fx, fz, L) in [(1.0, -0.17, 2.0), (1.0, -0.02, 1.9), (1.0, 0.13, 1.6), (1.0, 0.33, 1.2),
                        (1.0, 0.62, 1.05), (1.0, 0.95, 0.95), (0.6, 1.0, 0.95)]:
        d = unit((fx, 0, fz))
        pts = [np.array([0.05, 0.0, 0.05]) + d * L * t + np.array([0, 0.012 * math.sin(t * 3), 0.04 * math.sin(t * 2.5)]) for t in np.linspace(0, 0.95, 8)]
        tubo(m, V, pts, list(np.linspace(0.03, 0.01, 8)), k=0.0)
    # anel transversal (célula discal)
    for t in np.linspace(0, 1, 9)[:-1]:
        a = -0.9 + t * 1.9
        q1 = np.array([math.cos(a) * 0.85, 0, math.sin(a) * 0.5 + 0.05])
        q2 = np.array([math.cos(a + 0.24) * 0.85, 0, math.sin(a + 0.24) * 0.5 + 0.05])
        m.cone(V, q1, q2, 0.014, 0.014)
    return peca(m, (-0.1, -0.08, -0.6), (2.2, 0.08, 1.25), ps(0.008),
                {Mb: tri(3600), V: tri(1800)}, suavizar={Mb: 2, V: 2})


# =============================================================================
#  GÊISER — chaminé vulcânica armada pela Legião (torre). Pivôs: base, cabeca.
# =============================================================================
REL_GEI = dict(amp=0.018, freq=2.2, oit=3, sem=41, torcer=0.5, fenda=1.0, fenda_larg=0.028, fenda_freq=2.2,
               fenda_sumir=0.3, faceta=0.25, estr=0.035, estr_freq=4.5, estr_ondular=0.5)


def geiser_base():
    m = Modelo(["crosta", "magma", "metal"])
    C, M, A = "crosta", "magma", "metal"
    E(m, C, (0, 0.2, 0), (1.75, 0.75, 1.65))
    m.cone(C, (0, 0.2, 0), (0, 2.55, 0), 1.25, 0.62, k=0.45)
    for j in range(6):
        a = j * 1.05 + 0.3
        E(m, C, (math.cos(a) * 1.35, 0.15, math.sin(a) * 1.25), (0.55, 0.42, 0.5), k=0.25)
    # escorridos de magma solidificado
    for j in range(5):
        a = j * 1.26 + 0.6
        pts = [np.array([math.cos(a) * (0.7 + t * 0.95), 2.3 - t * 2.1, math.sin(a) * (0.7 + t * 0.95)]) for t in np.linspace(0, 1, 6)]
        tubo(m, C, pts, list(np.linspace(0.2, 0.32, 6)), k=0.12)
    m.plano(C, (0, -1, 0), (0, -0.25, 0), k=0.05, op=INTERSECTAR)
    # colar de ferro da Legião com grampos aparafusados
    m.cilindro(A, (0, 2.38, 0), 0.16, 0.74, arred=0.03)
    m.cilindro(A, (0, 2.38, 0), 0.25, 0.6, arred=0.02, op=SUBTRAIR)
    for j in range(8):
        a = j * math.pi / 4
        m.caixa(A, (math.cos(a) * 0.8, 2.2, math.sin(a) * 0.8), (0.07, 0.38, 0.08), arred=0.02, rot=rot_euler(y=-math.degrees(a)))
        m.esfera(A, (math.cos(a) * 0.86, 2.42, math.sin(a) * 0.86), 0.05)
    m.cilindro(A, (0, 0.06, 0), 0.08, 1.95, arred=0.03, op=TEMP_INICIO)
    m.cilindro(A, (0, 0.06, 0), 0.2, 1.82, op=TEMP_SUBTRAIR)
    m.gravar(A)
    return peca(m, (-2.2, -0.35, -2.1), (2.2, 2.75, 2.1), ps(0.018),
                {C: tri(9000), M: tri(1600), A: tri(3000)},
                extra={C: (crosta(**REL_GEI), 0.3)}, deriv={M: (C, 0.07)}, duros={A: 35})


def geiser_cabeca():
    m = Modelo(["crosta", "magma", "metal"])
    C, M, A = "crosta", "magma", "metal"
    E(m, C, (0, 0.22, 0.05), (0.72, 0.58, 0.72))
    pts = catmull([(0, 0.25, -0.1), (0, 0.38, -0.6), (0, 0.42, -1.05), (0, 0.4, -1.4)], 5)
    tubo(m, C, pts, [0.6, 0.55, 0.5, 0.5, 0.56], k=0.3)
    m.toro(C, (0, 0.4, -1.42), 0.47, 0.12, k=0.1, rot=rot_euler(x=90))
    m.cone(C, (0, 0.4, -1.65), (0, 0.38, -0.55), 0.44, 0.12, k=0.06, op=SUBTRAIR)
    E(m, M, (0, 0.38, -0.85), (0.4, 0.38, 0.55))
    for j in range(5):
        a = j * 1.26
        b = np.array([math.cos(a) * 0.5, 0.45 + math.sin(a) * 0.45, -1.25])
        espinho(m, C, b, b + np.array([math.cos(a) * 0.25, math.sin(a) * 0.25, -0.15]), 0.07)
    # anel de mira da Legião
    m.toro(A, (0, 0.4, -0.55), 0.62, 0.06, rot=rot_euler(x=90))
    for j in range(4):
        a = j * math.pi / 2 + 0.4
        m.caixa(A, (math.cos(a) * 0.6, 0.4 + math.sin(a) * 0.6, -0.4), (0.06, 0.06, 0.22), arred=0.02)
    return peca(m, (-0.95, -0.5, -1.85), (0.95, 1.05, 0.95), ps(0.012),
                {C: tri(6000), M: tri(1200), A: tri(1200)},
                extra={C: (crosta(**dict(REL_GEI, sem=43, estr=0.0)), 0.25)}, deriv={M: (C, 0.06)}, duros={A: 35})


# =============================================================================
#  BOLHA DE LAVA — mina: bolha de magma com placas de crosta boiando.
# =============================================================================
def bolha_corpo():
    m = Modelo(["magma", "crosta", "obsidiana"])
    M, C, O = "magma", "crosta", "obsidiana"
    rng = np.random.default_rng(9)
    E(m, M, (0, 0, 0), (1.12, 1.0, 1.1))
    for d in fibonacci(9, 0.7):
        S(m, M, d * 0.8, 0.42 + 0.1 * rng.uniform(), k=0.35)
    for j in range(4):
        a = j * 1.57 + 0.4
        p0 = np.array([math.cos(a) * 0.6, -0.75, math.sin(a) * 0.6])
        tubo(m, M, [p0, p0 + np.array([0.05, -0.45, 0]), p0 + np.array([0.08, -0.75, 0.03])], [0.22, 0.12, 0.06], k=0.15)
        S(m, M, p0 + np.array([0.08, -0.82, 0.03]), 0.09, k=0.08)
    # casca: placas soltas por cima do magma (fendas largas)
    E(m, C, (0, 0.05, 0), (1.2, 1.08, 1.18))
    for d in fibonacci(9, 0.7):
        S(m, C, d * 0.84, 0.44, k=0.35)
    m.plano(C, (0, -1, 0), (0, -0.55, 0), k=0.25, op=INTERSECTAR)
    for j in range(5):
        dd = unit((rng.uniform(-1, 1), rng.uniform(0.3, 1.0), rng.uniform(-1, 1)))
        estilhaco(m, O, dd * 0.9, dd * 1.75, 0.13, rng)
    rel = crosta(amp=0.02, freq=2.5, oit=3, sem=51, torcer=0.6, fenda=1.0, fenda_larg=0.1, fenda_freq=1.7,
                 fenda_sumir=-0.2, faceta=0.22, crista=0.03, crista_freq=2.5)
    relm = crosta(amp=0.06, freq=2.0, oit=3, sem=53, torcer=0.4)
    return peca(m, (-1.8, -1.8, -1.8), (1.8, 2.0, 1.8), ps(0.014), {M: tri(3500), C: tri(6000), O: tri(900)},
                extra={C: (rel, 0.3), M: (relm, 0.2)}, duros={O: 25})


# =============================================================================
#  METEORO — pedra em chamas (kamikaze do Corredor das Cinzas). A face da
#  frente (-Z, a que entra na atmosfera de cinzas) está derretida.
# =============================================================================
def meteoro_corpo():
    m = Modelo(["crosta", "magma"])
    C = "crosta"
    E(m, C, (0, 0, 0.1), (1.75, 1.5, 1.95), rot=rot_euler(y=20, z=10))
    E(m, C, (0.5, 0.45, 0.4), (1.1, 0.9, 1.1), k=0.6)
    E(m, C, (-0.6, -0.3, 0.6), (1.0, 0.95, 1.1), k=0.6)
    E(m, C, (0, -0.1, -0.9), (1.3, 1.15, 1.0), k=0.7)
    m.ruido(C, (0, 0, 0), 0.22, 0.75, oitavas=3, semente=4, cristas=0.4, raio_bbox=5)
    rel = crosta(amp=0.03, freq=1.3, oit=3, sem=61, torcer=0.7, fenda=1.0, fenda_larg=0.032, fenda_freq=1.3,
                 fenda_sumir=0.1, faceta=0.22, crista=0.05, crista_freq=1.2, frente_z=-1.0, frente_larg=0.14)
    return peca(m, (-2.4, -2.2, -2.5), (2.4, 2.3, 2.6), ps(0.02), {C: tri(9000), "magma": tri(2500)},
                extra={C: (rel, 0.35)}, deriv={"magma": (C, 0.09)})


# =============================================================================
#  PRISÃO — jaula de obsidiana da Legião com os Ígneos acorrentados.
#  Os Ígneos são um povo-salamandra humanoide, adulto, de anatomia realista:
#  rosto definido (arcada, maçãs, focinho curto, lábios, olhos em órbitas),
#  brânquias externas em leque atrás da mandíbula, crista na nuca, cauda,
#  pés digitígrados com garras; tanga e faixa de tecido, cinto, grilhões
#  nos pulsos e tornozelos, coleira de ferro com elos de corrente.
# =============================================================================
def _musc(m, campo, a, b, t, raios, desl=(0, 0, 0), k=0.02):
    """Músculo: elipsoide ao longo do osso a->b (t = posição relativa)."""
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    c = a + (b - a) * t + np.asarray(desl, float)
    R = base_y(unit(b - a), (1, 0, 0))
    return m.elipsoide(campo, c, raios, rot=R, k=k)


def _mao(m, campo, punho, dir_mao, palma, s, fechada, garra=None):
    """Mão de quatro dedos e polegar, com garras (campo garra)."""
    dir_mao = unit(dir_mao)
    palma = unit(palma)
    lado = unit(np.cross(dir_mao, palma)) * s
    c = punho + dir_mao * 0.045
    m.elipsoide(campo, c, (0.036, 0.048, 0.016), rot=base_xy(lado, dir_mao) @ rot_euler(), k=0.015)
    for f in range(4):
        raiz = c + dir_mao * 0.04 + lado * (f - 1.5) * 0.017
        L = [0.03, 0.026, 0.02][0] * (1.0 - abs(f - 1.3) * 0.12)
        if fechada:
            j1 = raiz + dir_mao * L
            j2 = j1 + palma * 0.022 + dir_mao * 0.012
            j3 = j2 + palma * 0.012 - dir_mao * 0.012
        else:
            j1 = raiz + dir_mao * L
            j2 = j1 + dir_mao * L * 0.85 + palma * 0.008
            j3 = j2 + dir_mao * L * 0.7 + palma * 0.01
        tubo(m, campo, [raiz, j1, j2, j3], [0.0085, 0.0078, 0.0068, 0.005], k=0.008)
        if garra:
            m.cone(garra, j3 - unit(j3 - j2) * 0.004, j3 + unit(j3 - j2) * 0.012 + palma * 0.004, 0.004, 0.0008)
    pol0 = c - lado * 0.03 + dir_mao * 0.0
    pol1 = pol0 - lado * 0.018 + dir_mao * 0.02 + palma * 0.012
    pol2 = pol1 + dir_mao * 0.018 + palma * (0.014 if fechada else 0.004)
    tubo(m, campo, [pol0, pol1, pol2], [0.011, 0.009, 0.006], k=0.01)


def _pe(m, campo, tornozelo, frente, garra=None):
    """Pé digitígrado: metatarso longo e três dedos com garras."""
    frente = unit(frente)
    lado = unit(np.cross([0, 1, 0], frente))
    bola = np.array([tornozelo[0], 0.03, tornozelo[2]]) + frente * 0.1
    tubo(m, campo, [tornozelo, bola], [0.032, 0.028], k=0.02)
    m.elipsoide(campo, bola + frente * 0.01, (0.038, 0.022, 0.04), rot=base_xy(lado, [0, 1, 0]), k=0.02)
    for f in (-1, 0, 1):
        d = unit(frente + lado * f * 0.35)
        p1 = bola + d * 0.045 + np.array([0, -0.006, 0])
        p2 = p1 + d * 0.035 + np.array([0, -0.01, 0])
        tubo(m, campo, [bola + d * 0.01, p1, p2], [0.014, 0.012, 0.008], k=0.01)
        if garra:
            m.cone(garra, p2, p2 + d * 0.016 + np.array([0, -0.008, 0]), 0.006, 0.001)
    # esporão de trás
    m.cone(campo, tornozelo + np.array([0, -0.02, 0.0]), bola - frente * 0.12 + np.array([0, -0.01, 0]), 0.016, 0.008, k=0.015)


def _cabeca_igneo(m, P, E, B, G, H, olhar=(0, 0, -1), femea=False):
    """Cabeça do Ígneo centrada em H (rosto para -Z, podendo inclinar)."""
    fz = unit(olhar)
    fx = unit(np.cross([0, 1, 0], fz)) * -1  # direita do personagem: +X quando olha para -Z
    fy = np.cross(fz, fx) * -1

    def L(x, y, z):
        # coordenadas locais da cabeça (x direita, y cima, z PARA TRÁS) -> mundo
        return H + fx * x + fy * y - fz * z

    Rh = np.stack([fx, fy, -fz], axis=1)
    # crânio e rosto
    m.elipsoide(P, L(0, 0.032, 0.02), (0.084, 0.098, 0.104), rot=Rh)
    m.elipsoide(P, L(0, -0.022, -0.052), (0.072, 0.07, 0.08), rot=Rh, k=0.035)
    m.elipsoide(P, L(0, -0.072, -0.045), (0.064, 0.034, 0.07), rot=Rh @ rot_euler(x=8), k=0.03)
    m.elipsoide(P, L(0, -0.088, -0.098), (0.03, 0.022, 0.024), rot=Rh, k=0.02)
    for s in (-1, 1):
        m.elipsoide(P, L(0.057 * s, -0.002, -0.07), (0.028, 0.02, 0.034), rot=Rh @ rot_euler(y=-20 * s), k=0.02)
        m.elipsoide(P, L(0.06 * s, -0.06, -0.015), (0.022, 0.034, 0.04), rot=Rh, k=0.025)
    # arcada das sobrancelhas, órbitas e olhos
    m.elipsoide(P, L(0, 0.046, -0.094), (0.072, 0.017, 0.028), rot=Rh @ rot_euler(x=-12), k=0.02)
    for s in (-1, 1):
        m.esfera(P, L(0.037 * s, 0.018, -0.1), 0.023, k=0.012, op=SUBTRAIR)
        m.esfera(E, L(0.037 * s, 0.018, -0.093), 0.0185)
        # pálpebras
        m.elipsoide(P, L(0.037 * s, 0.032, -0.098), (0.022, 0.008, 0.016), rot=Rh @ rot_euler(x=-25), k=0.006)
        m.elipsoide(P, L(0.037 * s, 0.003, -0.1), (0.02, 0.006, 0.013), rot=Rh @ rot_euler(x=20), k=0.006)
    # nariz curto e narinas em fenda
    m.elipsoide(P, L(0, -0.008, -0.124), (0.013, 0.03, 0.016), rot=Rh @ rot_euler(x=22), k=0.015)
    m.elipsoide(P, L(0, -0.034, -0.13), (0.022, 0.012, 0.014), rot=Rh, k=0.012)
    for s in (-1, 1):
        m.elipsoide(P, L(0.011 * s, -0.036, -0.142), (0.005, 0.0035, 0.008), rot=Rh @ rot_euler(y=-30 * s), k=0.003, op=SUBTRAIR)
    # lábios e boca
    m.elipsoide(P, L(0, -0.053, -0.12), (0.033, 0.009, 0.012), rot=Rh, k=0.008)
    m.elipsoide(P, L(0, -0.07, -0.113), (0.03, 0.009, 0.012), rot=Rh, k=0.008)
    m.caixa(P, L(0, -0.061, -0.128), (0.034, 0.0022, 0.02), arred=0.002, rot=Rh, k=0.003, op=SUBTRAIR)
    for s in (-1, 1):
        m.esfera(P, L(0.034 * s, -0.061, -0.11), 0.005, k=0.004, op=SUBTRAIR)
    # crista óssea baixa da testa à nuca
    for j in range(7):
        t = j / 6.0
        q = L(0, 0.115 - 0.06 * t * t, -0.05 + 0.17 * t)
        m.elipsoide(P, q, (0.006, 0.02 - 0.008 * t, 0.018), rot=Rh @ rot_euler(x=-20 + 70 * t), k=0.012)
    # brânquias externas em leque (três hastes por lado com filamentos)
    for s in (-1, 1):
        for j, (ay, az, Lh) in enumerate([(0.55, 0.35, 0.09), (0.05, 0.6, 0.1), (-0.45, 0.5, 0.085)]):
            r0 = L(0.068 * s, -0.025 + 0.02 * j * 0.0, 0.03)
            d = unit(fx * s * 0.55 + fy * ay - fz * az)
            pts = [r0 + d * Lh * t + fy * 0.006 * math.sin(t * 3) for t in np.linspace(0, 1, 5)]
            tubo(m, P, pts, [0.009, 0.008, 0.006, 0.005, 0.003], k=0.008)
            for t in np.linspace(0.25, 0.95, 6):
                q = r0 + d * Lh * t
                for sd in (-1, 1):
                    side = unit(np.cross(d, fx * s)) * sd
                    m.cone(B, q, q + side * 0.016 * (1.1 - t * 0.5) + d * 0.006, 0.0032, 0.0012)
    if femea:
        for s in (-1, 1):
            m.elipsoide(P, L(0.05 * s, 0.075, 0.04), (0.01, 0.03, 0.05), rot=Rh @ rot_euler(x=30), k=0.02)


def igneo(pose):
    m = Modelo(["pele", "olho", "brasa", "garra", "tecido", "metal"])
    P, E, B, G, T, A = "pele", "olho", "brasa", "garra", "tecido", "metal"
    femea = pose == 1
    # ---- esqueleto da pose (pés em y = 0, rosto para -Z)
    if pose == 0:
        # em pé, segurando as barras da jaula, rosto erguido
        quad = np.array([0, 1.0, 0.0])
        peito = np.array([0, 1.42, 0.01])
        pesc = np.array([0, 1.64, 0.0])
        H = np.array([0, 1.79, -0.02])
        olhar = (0, 0.12, -1)
        ombros = [np.array([0.205 * s, 1.535, 0.01]) for s in (-1, 1)]
        cotov = [np.array([0.3 * s, 1.36, -0.18]) for s in (-1, 1)]
        pulsos = [np.array([0.22 * s, 1.6, -0.36]) for s in (-1, 1)]
        dmao = [np.array([0.0, 0.85, -0.5]) for s in (-1, 1)]
        palma = [np.array([-0.2 * s, -0.1, -1.0]) for s in (-1, 1)]
        quadris = [np.array([0.095 * s, 0.98, 0.0]) for s in (-1, 1)]
        joelhos = [np.array([0.11 * s, 0.55, -0.06]) for s in (-1, 1)]
        tornoz = [np.array([0.12 * s, 0.13, 0.06]) for s in (-1, 1)]
        frentes = [np.array([0.12 * s, 0, -1.0]) for s in (-1, 1)]
        fechada = True
    else:
        # ajoelhado sobre um joelho, cabeça baixa, mãos agrilhoadas à frente
        quad = np.array([0, 0.62, 0.05])
        peito = np.array([0, 1.03, -0.02])
        pesc = np.array([0, 1.24, -0.06])
        H = np.array([0, 1.36, -0.13])
        olhar = (0, -0.45, -1)
        ombros = [np.array([0.195 * s, 1.13, -0.02]) for s in (-1, 1)]
        cotov = [np.array([0.24 * s, 0.86, -0.12]) for s in (-1, 1)]
        pulsos = [np.array([0.06 * s, 0.72, -0.3]) for s in (-1, 1)]
        dmao = [np.array([-0.3 * s, -0.4, -0.6]) for s in (-1, 1)]
        palma = [np.array([-1.0 * s, 0.0, 0.1]) for s in (-1, 1)]
        quadris = [np.array([0.092 * s, 0.6, 0.05]) for s in (-1, 1)]
        joelhos = [np.array([-0.13, 0.05, 0.12]), np.array([0.16, 0.5, -0.38])]
        tornoz = [np.array([-0.12, 0.13, 0.55]), np.array([0.15, 0.12, -0.3])]
        frentes = [np.array([0, -0.2, 1.0]) * -1, np.array([0.1, 0, -1.0])]
        fechada = False
    # ---- tronco
    m.elipsoide(P, peito, (0.155, 0.19, 0.105), rot=base_y(unit(pesc - quad), (1, 0, 0)))
    for s in (-1, 1):
        m.elipsoide(P, peito + np.array([0.075 * s, 0.04, -0.06]), (0.07, 0.055, 0.04), k=0.03)
    meio = quad + (peito - quad) * 0.48
    m.elipsoide(P, meio, (0.12, 0.14, 0.088), rot=base_y(unit(peito - quad), (1, 0, 0)), k=0.06)
    # abdômen marcado
    for j in range(3):
        for s in (-1, 1):
            m.elipsoide(P, meio + np.array([0.028 * s, 0.07 - j * 0.055, -0.075]), (0.026, 0.024, 0.018), k=0.012)
    m.elipsoide(P, quad, (0.16, 0.1, 0.105), k=0.06)
    m.cone(P, pesc - np.array([0, 0.06, 0]), H + np.array([0, -0.08, 0.04]), 0.06, 0.05, k=0.04)
    for s in (-1, 1):
        # trapézio, deltoide e dorsal
        m.cone(P, pesc + np.array([0.02 * s, -0.02, 0.02]), ombros[(s + 1) // 2] + np.array([0, 0.02, 0.01]), 0.04, 0.035, k=0.04)
        m.esfera(P, ombros[(s + 1) // 2], 0.06, k=0.04)
        m.elipsoide(P, peito + np.array([0.12 * s, -0.06, 0.03]), (0.05, 0.13, 0.06), k=0.04)
        # esternocleido
        m.cone(P, H + np.array([0.04 * s, -0.08, 0.02]), pesc + np.array([0.015 * s, -0.07, -0.04]), 0.016, 0.014, k=0.015)
    # ---- braços
    for i, s in enumerate((-1, 1)):
        o, c, p_ = ombros[i], cotov[i], pulsos[i]
        tubo(m, P, [o, c, p_], [0.045, 0.034, 0.026], k=0.03)
        _musc(m, P, o, c, 0.45, (0.042, 0.09, 0.044), k=0.025)
        _musc(m, P, o, c, 0.55, (0.034, 0.08, 0.036), desl=unit(np.cross(c - o, [s, 0, 0])) * 0.01, k=0.02)
        _musc(m, P, c, p_, 0.3, (0.038, 0.08, 0.032), k=0.02)
        _mao(m, P, p_, dmao[i], palma[i], s, fechada, garra=G)
        # grilhão do pulso
        d = unit(p_ - c)
        m.cilindro(A, p_ - d * 0.02, 0.028, 0.04, arred=0.006, rot=base_y(d, (1, 0, 0)))
        m.cilindro(A, p_ - d * 0.02, 0.04, 0.029, op=SUBTRAIR, rot=base_y(d, (1, 0, 0)))
        m.toro(A, p_ - d * 0.02 + np.array([0, -0.045, 0]), 0.018, 0.0055, rot=base_y(d, (1, 0, 0)) @ rot_euler(z=90))
    # ---- pernas digitígradas
    for i, s in enumerate((-1, 1)):
        q, j, t = quadris[i], joelhos[i], tornoz[i]
        tubo(m, P, [q, j, t], [0.075, 0.05, 0.032], k=0.04)
        _musc(m, P, q, j, 0.4, (0.075, 0.2, 0.072), k=0.035)
        _musc(m, P, j, t, 0.28, (0.05, 0.13, 0.048), desl=np.array([0, 0, 0.02]), k=0.025)
        m.esfera(P, j, 0.05, k=0.025)
        _pe(m, P, t, frentes[i], garra=G)
        dd = unit(j - t)
        m.cilindro(A, t + dd * 0.05, 0.022, 0.041, arred=0.006, rot=base_y(dd, (1, 0, 0)))
        m.cilindro(A, t + dd * 0.05, 0.03, 0.03, op=SUBTRAIR, rot=base_y(dd, (1, 0, 0)))
    # ---- cauda grossa na base, afinando até o chão
    if pose == 0:
        cauda = catmull([quad + np.array([0, -0.02, 0.08]), quad + np.array([0.0, -0.25, 0.32]), (0.12, 0.2, 0.5), (0.34, 0.05, 0.5), (0.52, 0.03, 0.32)], 9)
    else:
        cauda = catmull([quad + np.array([0, -0.02, 0.08]), quad + np.array([0.0, -0.3, 0.3]), (-0.15, 0.06, 0.55), (-0.45, 0.03, 0.5), (-0.6, 0.03, 0.25)], 9)
    tubo(m, P, cauda, list(np.linspace(0.085, 0.015, 9)), k=0.05)
    for j in range(1, 7):
        q = cauda[j]
        dd = unit(cauda[j + 1] - cauda[j - 1])
        up = unit(np.cross(dd, np.cross([0, 1, 0], dd)))
        m.elipsoide(P, q + up * 0.03 * (1 - j / 8), (0.006, 0.02 * (1 - j / 9), 0.03), rot=base_xy(np.cross(up, dd), up), k=0.012)
    # ---- cabeça
    _cabeca_igneo(m, P, E, B, G, H, olhar, femea)
    # coleira de ferro
    dn = unit(H - pesc)
    m.cilindro(A, pesc + dn * 0.07, 0.024, 0.07, arred=0.008, rot=base_y(dn, (1, 0, 0)))
    m.cilindro(A, pesc + dn * 0.07, 0.04, 0.056, op=SUBTRAIR, rot=base_y(dn, (1, 0, 0)))
    m.toro(A, pesc + dn * 0.07 + np.array([0, 0, -0.075]), 0.016, 0.005)
    # ---- roupas: cinto, tanga com pregas e faixa transversal
    dq = unit(peito - quad)
    Rq = base_y(dq, (1, 0, 0))
    m.cilindro(T, quad + dq * 0.06, 0.03, 0.172, arred=0.012, rot=Rq)
    m.caixa(A, quad + dq * 0.06 + np.array([0, 0, -0.17]), (0.024, 0.022, 0.008), arred=0.004, rot=Rq)
    saia_topo = quad + dq * 0.04
    saia_baixo = quad - dq * 0.2
    m.cone(T, saia_topo, saia_baixo, 0.172, 0.185, op=TEMP_INICIO)
    m.cone(T, saia_topo + dq * 0.05, saia_baixo - dq * 0.05, 0.15, 0.162, op=TEMP_SUBTRAIR)
    # fendas laterais (pernas livres)
    for s in (-1, 1):
        m.caixa(T, saia_baixo + np.array([0.18 * s, 0, 0]), (0.04, 0.12, 0.2), rot=Rq, op=TEMP_SUBTRAIR)
    m.gravar(T, 0.01)
    for j in range(14):
        a = j * 2 * math.pi / 14
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.cilindro(T, quad - dq * 0.08 + d * 0.183, 0.11, 0.009, rot=Rq, k=0.006)
    # faixa de tecido do ombro direito ao quadril esquerdo
    fa = [ombros[1] + np.array([-0.02, 0.05, 0.0]), peito + np.array([0.02, 0.06, -0.115]),
          peito + np.array([-0.08, -0.12, -0.105]), quad + np.array([-0.16, 0.08, -0.04])]
    fb = [ombros[1] + np.array([-0.02, 0.05, 0.0]), peito + np.array([0.02, 0.06, 0.115]),
          peito + np.array([-0.08, -0.12, 0.105]), quad + np.array([-0.16, 0.08, 0.06])]
    for pts in (fa, fb):
        pts = catmull(pts, 7)
        for k_ in range(6):
            a, b = pts[k_], pts[k_ + 1]
            dd = unit(b - a)
            nrm = unit(np.cross(dd, [1, 0, 0])) if abs(dd[0]) < 0.9 else np.array([0, 0, 1.0])
            m.caixa(T, (a + b) * 0.5, (0.035, np.linalg.norm(b - a) * 0.55, 0.006), arred=0.004,
                    rot=base_y(dd, np.cross(nrm, dd)), k=0.012)
    # manchas de brasa (escamas acesas) ao longo das costas
    for j in range(6):
        t = j / 5.0
        q = quad + (pesc - quad) * (0.1 + t * 0.85) + np.array([0, 0, 0.1 - 0.02 * math.sin(t * 3)])
        for s in (-1, 1):
            m.elipsoide(B, q + np.array([0.04 * s, 0, 0]), (0.012, 0.014, 0.008), k=0.0)
    if pose == 0:
        bmin, bmax = (-0.42, -0.04, -0.55), (0.68, 2.0, 0.66)
    else:
        bmin, bmax = (-0.75, -0.04, -0.62), (0.36, 1.56, 0.72)
    rel = escamas(amp=0.0035, freq=24.0, sem=91 + pose, fenda_larg=0.22, fenda_esticar=1.35, faceta=0.35)
    return peca(m, bmin, bmax, ps(0.006), {P: tri(26000), E: tri(300), B: tri(2200), G: tri(800), T: tri(3500), A: tri(2600)},
                extra={P: (rel, 0.012)}, duros={A: 40, G: 30}, suavizar={P: 0, B: 0, G: 0}, min_parte=0.0)


def jaula():
    m = Modelo(["obsidiana", "metal", "magma"])
    O, A, M = "obsidiana", "metal", "magma"
    rng = np.random.default_rng(77)
    # piso de obsidiana (prisma hexagonal lascado) com aro de ferro
    m.prisma_hex(O, (0, -2.35, 0), 2.15, 0.18, rot=rot_euler(x=90))
    m.toro(A, (0, -2.2, 0), 2.18, 0.08)
    m.toro(A, (0, 2.22, 0), 2.05, 0.11)
    m.toro(A, (0, 2.5, 0), 1.6, 0.08)
    # cúpula de placas rebitadas
    for j in range(8):
        a = j * math.pi / 4
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.caixa(A, d * 1.25 + np.array([0, 2.55, 0]), (0.55, 0.04, 0.32), arred=0.02,
                rot=base_xy(d, [0, 1, 0]) @ rot_euler(z=24), k=0.01)
        m.esfera(A, d * 1.95 + np.array([0, 2.26, 0]), 0.06)
    m.cilindro(A, (0, 2.85, 0), 0.18, 0.42, arred=0.05)
    m.toro(A, (0, 3.25, 0), 0.22, 0.06, rot=rot_euler(x=90))
    # barras: estilhaços de obsidiana amarrados por anéis incandescentes
    n = 10
    for j in range(n):
        a = j * 2 * math.pi / n + 0.15
        d = np.array([math.cos(a), 0, math.sin(a)])
        pts = [d * 2.05 + np.array([0, -2.2, 0]), d * 2.3 + np.array([0, -0.6, 0]), d * 2.28 + np.array([0, 0.9, 0]), d * 2.0 + np.array([0, 2.25, 0])]
        for k_ in range(3):
            estilhaco(m, O, pts[k_], pts[k_ + 1] + unit(pts[k_ + 1] - pts[k_]) * 0.12, 0.1 + 0.02 * rng.uniform(), rng, n_faces=5, torcao=a)
        # pontas para fora no topo e na base
        b = d * 2.05 + np.array([0, 2.2, 0])
        estilhaco(m, O, b, b + d * 0.55 + np.array([0, 0.45, 0]), 0.08, rng, n_faces=5)
        b = d * 2.05 + np.array([0, -2.3, 0])
        estilhaco(m, O, b, b + d * 0.5 + np.array([0, -0.25, 0]), 0.09, rng, n_faces=5)
    for y in (-1.25, 1.05):
        rr = 2.3 if y < 0 else 2.28
        m.toro(M, (0, y, 0), rr, 0.045)
        for j in range(n):
            a = j * 2 * math.pi / n + 0.15
            m.esfera(M, (math.cos(a) * rr, y, math.sin(a) * rr), 0.085)
    return peca(m, (-2.75, -2.75, -2.75), (2.75, 3.4, 2.75), ps(0.02), {O: tri(9000), A: tri(5000), M: tri(1200)},
                duros={O: 28, A: 40})


def elo():
    m = Modelo(["metal"])
    m.toro_eli("metal", (0, 0, 0), 0.075, 0.13, 0.028, rot=rot_euler(x=90))
    return peca(m, (-0.13, -0.2, -0.06), (0.13, 0.2, 0.06), ps(0.006), {"metal": tri(320)})


# =============================================================================
#  CENÁRIO
# =============================================================================
def viga(m, campo, a, b, w, h=None, arred=0.03, k=0.0, op=UNIR, cima=(0, 1, 0)):
    """Viga de seção retangular de a até b."""
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    d = b - a
    L = np.linalg.norm(d)
    ref = np.cross(unit(d), cima)
    if np.linalg.norm(ref) < 1e-3:
        ref = np.array([1.0, 0, 0])
    R = base_y(unit(d), ref)
    return m.caixa(campo, (a + b) * 0.5, (w, L * 0.5, h if h is not None else w), arred=arred, k=k, rot=R, op=op)


def colunas(i):
    """Aglomerado de colunas basálticas hexagonais (disjunção colunar)."""
    m = Modelo(["basalto"])
    Bs = "basalto"
    rng = np.random.default_rng(300 + i)
    a = 0.46
    celulas = []
    for q in range(-4, 5):
        for r in range(-4, 5):
            x = math.sqrt(3) * a * q
            z = 2 * a * r + a * (q % 2)
            dist = math.hypot(x, z)
            if dist < 2.3 + rng.uniform(-0.4, 0.4):
                celulas.append((x, z, dist))
    for (x, z, dist) in celulas:
        if i == 0:
            h = 6.5 - dist * 1.6 + rng.uniform(-0.8, 0.8)  # domo: altas no meio
        elif i == 1:
            h = 2.0 + (x + 2.5) * 1.1 + rng.uniform(-0.6, 0.6)  # escadaria
        else:
            h = 4.5 + rng.uniform(-2.0, 2.0) - dist * 0.6  # irregulares
        h = max(h, 0.6)
        m.prisma_hex(Bs, (x, h * 0.5 - 0.3, z), a * 0.965, h * 0.5 + 0.3, rot=rot_euler(x=90), op=TEMP_INICIO)
        nt = unit((rng.uniform(-0.35, 0.35), 1.0, rng.uniform(-0.35, 0.35)))
        m.plano(Bs, nt, (x, h, z), k=0.02, op=TEMP_INTERSECTAR)
        m.gravar(Bs, 0.0)
        # lasca numa quina do topo
        if rng.uniform() < 0.5:
            ang = rng.integers(0, 6) * math.pi / 3 + math.pi / 6
            c = np.array([x + math.cos(ang) * a * 1.15, h, z + math.sin(ang) * a * 1.15])
            m.esfera(Bs, c, a * rng.uniform(0.35, 0.6), k=0.02, op=SUBTRAIR)
        # juntas transversais (anel escavado)
        for _ in range(int(h / 1.6)):
            yj = rng.uniform(0.5, h - 0.4)
            m.prisma_hex(Bs, (x, yj, z), a * 1.0, 0.022, rot=rot_euler(x=90, z=rng.uniform(-6, 6)), op=SUBTRAIR)
            m.prisma_hex(Bs, (x, yj, z), a * 0.83, 0.05, rot=rot_euler(x=90))
    # entulho: pedaços de coluna tombados na base
    for j in range(5):
        ang = rng.uniform(0, 2 * math.pi)
        rr = 2.4 + rng.uniform(0, 0.8)
        L = rng.uniform(0.5, 1.3)
        m.prisma_hex(Bs, (math.cos(ang) * rr, a * 0.75, math.sin(ang) * rr), a * 0.9, L,
                     rot=rot_euler(y=rng.uniform(0, 360), z=rng.uniform(-15, 15), x=rng.uniform(-10, 10)), k=0.05)
    m.plano(Bs, (0, -1, 0), (0, -0.25, 0), op=INTERSECTAR)
    rel = basalto(amp=0.025, freq=2.2, sem=300 + i, estr=0.012, estr_freq=3.5, crista=0.02, crista_freq=1.6)
    return peca(m, (-3.6, -0.35, -3.6), (3.6, 8.2, 3.6), ps(0.04), {Bs: tri(7500)},
                extra={Bs: (rel, 0.15)}, duros={Bs: 35}, min_parte=0.0)


def agulha(i):
    """Agulhas de obsidiana: estilhaços altos de vidro vulcânico."""
    m = Modelo(["obsidiana"])
    O = "obsidiana"
    rng = np.random.default_rng(400 + i)
    estilhaco(m, O, (0, -0.4, 0), (0.25 * i, 7.5 - i * 1.5, 0.1), 0.95, rng, n_faces=7)
    for j in range(4 + i):
        ang = j * 2.4 + rng.uniform(-0.3, 0.3)
        d = np.array([math.cos(ang), 0, math.sin(ang)])
        b = d * rng.uniform(0.5, 1.1) + np.array([0, -0.3, 0])
        L = rng.uniform(1.8, 4.2)
        top = b + unit(d * rng.uniform(0.25, 0.6) + np.array([0, 1, 0])) * L
        estilhaco(m, O, b, top, rng.uniform(0.3, 0.55), rng, n_faces=6)
    for j in range(5):
        ang = rng.uniform(0, 2 * math.pi)
        c = np.array([math.cos(ang) * 1.6, 0.0, math.sin(ang) * 1.6])
        estilhaco(m, O, c - np.array([0.3, 0.2, 0]), c + np.array([0.4, 0.35, 0.2]), 0.3, rng, n_faces=5)
    m.plano(O, (0, -1, 0), (0, -0.2, 0), op=INTERSECTAR)
    return peca(m, (-2.8, -0.3, -2.8), (2.8, 7.8, 2.8), ps(0.032), {O: tri(3600)}, duros={O: 24}, min_parte=0.0)


def pedra(i):
    """Matacões de basalto; o 0 e o 2 têm rachaduras incandescentes."""
    m = Modelo(["crosta", "magma"])
    C = "crosta"
    rng = np.random.default_rng(500 + i)
    m.esfera(C, (0, 0.1, 0), 1.0)
    dirs = fibonacci(11, i * 0.7)
    for d in dirs:
        n = unit(d + rng.normal(size=3) * 0.25)
        m.plano(C, n, n * rng.uniform(0.66, 0.85), k=0.012, op=INTERSECTAR)
    m.plano(C, (0, -1, 0), (0, -0.45, 0), k=0.012, op=INTERSECTAR)
    quente = i != 1
    rel = crosta(amp=0.03, freq=2.2, oit=3, sem=510 + i, torcer=0.6, fenda=1.0 if quente else 0.0,
                 fenda_larg=0.03, fenda_freq=2.0, fenda_sumir=0.2, faceta=0.22, crista=0.025, crista_freq=2.2)
    alvos = {C: tri(2600)}
    deriv = None
    if quente:
        alvos["magma"] = tri(500)
        deriv = {"magma": (C, 0.07)}
    return peca(m, (-1.3, -0.55, -1.3), (1.3, 1.25, 1.3), ps(0.02), alvos, extra={C: (rel, 0.25)}, deriv=deriv)


def vulcao():
    """Estratovulcão em escala unitária (raio da base 1, altura ~0.47): ravinas
    radiais, cratera com borda quebrada e um cone parasita na encosta.
    Esculpido com Y esticado 3x (o cone arredondado degenera quando é mais
    largo que alto) e achatado no fim (escala_pos)."""
    m = Modelo(["rocha"])
    R = "rocha"
    E = 3.0

    def P(x, y, z):
        return (x, y * E, z)
    m.elipsoide(R, P(0, -0.02, 0), (1.02, 0.07 * E, 0.98))
    m.cone(R, P(0, -0.02, 0), P(0, 0.3, 0), 0.95, 0.3, k=0.3)
    m.cone(R, P(0, 0.1, 0), P(0, 0.46, 0), 0.5, 0.15, k=0.25)
    m.cone(R, P(0, 0.3, 0), P(0, 0.5, 0), 0.24, 0.13, k=0.12)
    m.elipsoide(R, P(0.42, 0.08, 0.25), (0.2, 0.12 * E, 0.2), k=0.12)
    m.cone(R, P(0.42, 0.1, 0.25), P(0.42, 0.21, 0.25), 0.11, 0.04, k=0.06)
    m.cone(R, P(0.42, 0.24, 0.25), P(0.42, 0.18, 0.25), 0.045, 0.015, k=0.02, op=SUBTRAIR)
    # cratera e entalhe na borda por onde a lava transborda
    m.cone(R, P(0, 0.62, 0), P(0, 0.4, 0), 0.19, 0.06, k=0.03, op=SUBTRAIR)
    m.elipsoide(R, P(0.12, 0.52, -0.08), (0.07, 0.05 * E, 0.07), k=0.02, op=SUBTRAIR)
    m.plano(R, (0, -1, 0), P(0, -0.03, 0), op=INTERSECTAR)
    rel = vulcao_rel(amp=0.01, freq=6.0, sem=7, estr=0.035, crista=0.006)
    return peca(m, (-1.08, -0.04 * E, -1.05), (1.08, 0.56 * E, 1.05), ps(0.0055), {R: tri(30000)},
                extra={R: (rel, 0.05)}, min_parte=0.0, escala_pos=(1.0, 1.0 / E, 1.0))


def perfuratriz():
    """Perfuratriz da Legião sobre o rio de lava (origem no nível da lava)."""
    m = Modelo(["metal", "escuro", "luz", "magma"])
    A, K, L_, M = "metal", "escuro", "luz", "magma"
    # pernas inclinadas com contraventamento em X
    cant = [np.array([sx, 0, sz]) for sx in (-1, 1) for sz in (-1, 1)]
    for c in cant:
        pe = np.array([c[0] * 5.2, -1.5, c[2] * 5.2])
        topo = np.array([c[0] * 3.8, 12.0, c[2] * 3.8])
        viga(m, A, pe, topo, 0.32)
        m.caixa(K, pe + np.array([0, 0.6, 0]), (0.6, 0.35, 0.6), arred=0.06)
    for (c1, c2) in [(0, 1), (1, 3), (3, 2), (2, 0)]:
        for y0, y1 in ((0.5, 6.0), (6.0, 11.5)):
            def ponto(c, y):
                f = (y + 1.5) / 13.5
                return np.array([c[0] * (5.2 - 1.4 * f), y, c[2] * (5.2 - 1.4 * f)])
            viga(m, K, ponto(cant[c1], y0), ponto(cant[c2], y1), 0.12)
            viga(m, K, ponto(cant[c2], y0), ponto(cant[c1], y1), 0.12)
            viga(m, K, ponto(cant[c1], y1), ponto(cant[c2], y1), 0.14)
    # plataforma com guarda-corpo
    m.caixa(A, (0, 12.3, 0), (4.6, 0.32, 4.6), arred=0.08)
    m.caixa(K, (0, 11.9, 0), (4.3, 0.12, 4.3), arred=0.04)
    for j in range(16):
        t = j / 16.0
        lado = int(t * 4)
        u = (t * 4 - lado) * 2 - 1
        p_ = [np.array([u * 4.4, 0, -4.4]), np.array([4.4, 0, u * 4.4]), np.array([-u * 4.4, 0, 4.4]), np.array([-4.4, 0, -u * 4.4])][lado]
        viga(m, K, p_ + np.array([0, 12.6, 0]), p_ + np.array([0, 13.7, 0]), 0.05)
    for y in (13.2, 13.7):
        for (a_, b_) in [((-4.4, -4.4), (4.4, -4.4)), ((4.4, -4.4), (4.4, 4.4)), ((4.4, 4.4), (-4.4, 4.4)), ((-4.4, 4.4), (-4.4, -4.4))]:
            viga(m, K, (a_[0], y, a_[1]), (b_[0], y, b_[1]), 0.045)
    # casa de máquinas com grelhas
    m.caixa(A, (2.2, 14.3, 1.6), (1.8, 1.7, 2.2), arred=0.1)
    m.caixa(K, (2.2, 16.1, 1.6), (1.95, 0.14, 2.35), arred=0.05)
    for j in range(7):
        m.caixa(A, (4.02, 14.0 + j * 0.0, 0.2 + j * 0.42), (0.06, 0.8, 0.13), arred=0.02, op=SUBTRAIR)
    for j in range(3):
        m.cilindro(K, (1.4 + j * 0.8, 16.9, 2.6), 0.7, 0.24, arred=0.04)
        m.cilindro(K, (1.4 + j * 0.8, 17.65, 2.6), 0.08, 0.32, arred=0.03)
    # torre (derrick) afunilando até a polia do topo
    for c in cant:
        viga(m, A, np.array([c[0] * 2.4, 12.6, c[2] * 2.4]), np.array([c[0] * 0.7, 27.0, c[2] * 0.7]), 0.2)
    for j in range(6):
        y0 = 12.6 + j * 2.4
        y1 = y0 + 2.4
        def lar(y):
            return 2.4 - 1.7 * (y - 12.6) / 14.4
        for (c1, c2) in [(0, 1), (1, 3), (3, 2), (2, 0)]:
            p0a = np.array([cant[c1][0] * lar(y0), y0, cant[c1][2] * lar(y0)])
            p0b = np.array([cant[c2][0] * lar(y0), y0, cant[c2][2] * lar(y0)])
            p1a = np.array([cant[c1][0] * lar(y1), y1, cant[c1][2] * lar(y1)])
            p1b = np.array([cant[c2][0] * lar(y1), y1, cant[c2][2] * lar(y1)])
            viga(m, K, p0a, p0b, 0.08)
            viga(m, K, p0a, p1b, 0.06)
            viga(m, K, p0b, p1a, 0.06)
    m.caixa(A, (0, 27.3, 0), (1.1, 0.4, 1.1), arred=0.08)
    m.cilindro(K, (0, 27.9, 0), 0.25, 0.85, arred=0.05, rot=rot_euler(z=90))
    # coluna de perfuração e colares
    m.cilindro(K, (0, 12.0, 0), 15.0, 0.5, arred=0.05)
    for y in np.linspace(-1.0, 25.0, 12):
        m.cilindro(A, (0, y, 0), 0.16, 0.66, arred=0.04)
    m.cilindro(M, (0, 1.0, 0), 2.6, 0.53, arred=0.05)
    m.cilindro(A, (0, 12.9, 0), 0.6, 1.2, arred=0.1)
    # mangueira/tubo descendo da plataforma ao chão da margem
    tubo_pts = catmull([(3.6, 12.6, -3.0), (5.6, 11.5, -3.6), (7.5, 7.0, -4.5), (8.5, 2.5, -5.0), (9.0, -1.0, -5.5)], 10)
    tubo(m, K, tubo_pts, [0.42] * 10, k=0.0)
    for j in range(1, 9):
        dd = unit(tubo_pts[j + 1] - tubo_pts[j - 1])
        m.cilindro(A, tubo_pts[j], 0.08, 0.55, arred=0.03, rot=base_y(dd, (1, 0, 0)))
    # luzes de alerta
    for p_ in [(0, 28.6, 0), (4.4, 13.9, -4.4), (-4.4, 13.9, 4.4), (4.4, 13.9, 4.4), (-4.4, 13.9, -4.4)]:
        m.esfera(L_, p_, 0.22)
    return peca(m, (-6.2, -2.0, -6.2), (10.0, 29.0, 6.2), ps(0.07),
                {A: tri(15000), K: tri(12000), L_: tri(300), M: tri(600)}, duros={A: 40, K: 40}, min_parte=0.0)


# =============================================================================
#  Tabela: modelo -> {pivô: função | ("espelho", pivô)}
# =============================================================================

# =============================================================================
#  IGNAR, O SENHOR DAS BRASAS — colosso de magma (torso emergindo da lava).
#  Unidades do modelo: cintura em y=0 (nível da lava), cabeça ~8.5 de altura;
#  no jogo o chefe usa escala ~4.2. Frente = -Z. Tudo talhado: blocos de
#  rocha chanfrados, lajes de obsidiana, chifres de colunas de basalto.
#  Pivôs (coordenadas do modelo):
#    torso (0,0,0) · cabeca (0,6.15,-0.3) · braco_d/e (±3.0,5.15,0.15)
#    antebraco = braço + (0.55,-2.7,-0.45) · mao = antebraço + (-0.25,-0.7,-2.1)
#    nucleo/grade (0,3.95,-1.55) · gema = braço + (0.45,0.62,-0.95)
# =============================================================================
REL_IGNAR = dict(amp=0.02, freq=0.9, oit=3, sem=71, torcer=0.7, fenda=1.0, fenda_larg=0.044, fenda_freq=1.4,
                 fenda_sumir=0.22, faceta=0.2, crista=0.05, crista_freq=1.6)
IG_CAB = np.array([0.0, 6.15, -0.3])
IG_OMB = np.array([3.0, 5.15, 0.15])
IG_COT = np.array([0.55, -2.7, -0.45])
IG_PUL = np.array([-0.25, -0.7, -2.1])
IG_NUC = np.array([0.0, 3.95, -1.55])
IG_GEMA = np.array([0.45, 0.62, -0.95])


def base_z(d, ref=(0, 1, 0)):
    """Base local->mundo cujo eixo Z aponta para d."""
    z = unit(np.asarray(d, float))
    x = np.cross(np.asarray(ref, float), z)
    if np.linalg.norm(x) < 1e-6:
        x = np.cross(np.array([1.0, 0, 0]), z)
    x = unit(x)
    y = np.cross(z, x)
    return np.stack([x, y, z], axis=1)


def laje_sobre(m, alvo, campo, p_aprox, meia, giro=0.0, emb=0.3, k=0.0, chanfro=0.7):
    """Laje de armadura assentada na superfície do campo 'alvo' perto de
    p_aprox (eixo Z local = normal; meia = (largura, altura, espessura))."""
    p, g = projetar(m, alvo, [p_aprox])
    p, n = p[0], g[0]
    R = base_z(n) @ rot_euler(z=giro)
    c = p + n * meia[2] * (1.0 - 2.0 * emb)
    return bloco(m, campo, c, meia, rot=R, chanfro=chanfro, k=k, giro=4.0)


def segmento(m, campo, a, b, larg, alt=None, k=0.0, giro=0.0, chanfro=0.84):
    """Bloco talhado esticado de a até b (falange, viga de rocha)."""
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    L = np.linalg.norm(b - a)
    R = base_z(b - a) @ rot_euler(z=giro)
    return bloco(m, campo, (a + b) * 0.5, (larg, alt if alt else larg, L * 0.5 + larg * 0.3), rot=R,
                 chanfro=chanfro, k=k, giro=3.0)


def chifre_hex(m, campo, pts, r0, r1, rng, torcao=11.0, k=0.015):
    """Chifre de colunas basálticas: prismas hexagonais encadeados ao longo da
    curva, afinando, com ponta lascada."""
    n = len(pts)
    for i in range(n - 1):
        a, b = np.asarray(pts[i], float), np.asarray(pts[i + 1], float)
        t = i / max(n - 2, 1)
        r = r0 + (r1 - r0) * t
        L = np.linalg.norm(b - a)
        R = base_z(b - a) @ rot_euler(z=i * torcao)
        m.prisma_hex(campo, (a + b) * 0.5, r, L * 0.5 + r * 0.18, rot=R, k=k)
    a, b = np.asarray(pts[-2], float), np.asarray(pts[-1], float)
    estilhaco(m, campo, a, b + unit(b - a) * r1 * 4.0, r1 * 1.25, rng, n_faces=6)


def ignar_torso():
    m = Modelo(["crosta", "magma", "obsidiana", "chifre"])
    C, M, O, H = "crosta", "magma", "obsidiana", "chifre"
    rng = np.random.default_rng(71)
    # cintura afundando na lava
    bloco(m, C, (0, -0.7, 0.15), (2.1, 1.05, 1.45), k=0.08)
    bloco(m, C, (0, 0.85, 0.1), (1.85, 0.85, 1.35), rot=rot_euler(y=8), k=0.12)
    bloco(m, C, (0, 2.05, 0.05), (1.75, 0.95, 1.25), k=0.15)
    # caixa torácica larga, inclinada para a frente
    bloco(m, C, (0, 3.7, 0.15), (2.45, 1.5, 1.5), rot=rot_euler(x=-10), k=0.18)
    for s in (-1, 1):
        bloco(m, C, (1.12 * s, 4.28, -0.95), (1.12, 0.74, 0.58), rot=rot_euler(x=-14, y=-14 * s, z=-10 * s), k=0.1)
        bloco(m, C, (1.95 * s, 3.3, 0.4), (0.78, 1.42, 1.02), rot=rot_euler(z=16 * s), k=0.12)
        bloco(m, C, (2.55 * s, 4.95, 0.15), (0.92, 0.82, 0.92), rot=rot_euler(z=-20 * s), k=0.12)
        bloco(m, C, (1.4 * s, 1.8, -0.35), (0.62, 0.92, 0.78), rot=rot_euler(z=-10 * s), k=0.08)
        bloco(m, C, (1.1 * s, 0.4, -0.75), (0.7, 0.7, 0.6), rot=rot_euler(z=8 * s), k=0.08)
    # abdômen em lajes (gomos de rocha)
    for row in range(3):
        for s in (-1, 1):
            bloco(m, C, (0.52 * s, 1.15 + row * 0.62, -1.08 - row * 0.04), (0.46, 0.27, 0.3),
                  rot=rot_euler(x=-8, z=6 * s), k=0.04)
    # trapézio corcunda e pescoço
    bloco(m, C, (0, 5.2, 0.6), (1.95, 0.82, 1.15), rot=rot_euler(x=18), k=0.15)
    segmento(m, C, (0, 5.0, 0.15), (0, 6.6, -0.25), 0.95, 0.85, k=0.12)
    # cavidade do coração (o núcleo fica dentro, atrás da grade de presas)
    m.elipsoide(C, IG_NUC + np.array([0, 0, -0.05]), (0.85, 1.05, 0.95), k=0.06, op=SUBTRAIR)
    # veios de magma irradiando da cavidade: sulcos na casca revelam o magma
    for j in range(10):
        a = j * 2 * math.pi / 10 + 0.17
        d = np.array([math.cos(a) * 1.0, math.sin(a) * 1.15, 0])
        pts = [IG_NUC + d * (0.9 + 0.45 * i) + np.array([rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), -1.2])
               for i in range(4)]
        sp, nn = projetar(m, C, pts)
        for i in range(3):
            m.cone(C, sp[i], sp[i + 1], 0.3 - i * 0.06, 0.24 - i * 0.06, k=0.0, op=SUBTRAIR)
            m.cone(M, sp[i] - nn[i] * 0.06, sp[i + 1] - nn[i + 1] * 0.06, 0.15 - i * 0.03, 0.12 - i * 0.03, k=0.03)
    # armadura de obsidiana: peitoral em lajes, cinturão e gorjal
    for s in (-1, 1):
        laje_sobre(m, C, O, (1.25 * s, 5.0, -1.9), (0.95, 0.34, 0.1), giro=-14 * s)
        laje_sobre(m, C, O, (1.05 * s, 4.68, -2.0), (0.8, 0.26, 0.09), giro=-20 * s)
        laje_sobre(m, C, O, (1.8 * s, 4.3, -1.6), (0.42, 0.62, 0.09), giro=-35 * s)
        laje_sobre(m, C, O, (0.6 * s, 5.55, -1.2), (0.55, 0.28, 0.09), giro=10 * s)
        laje_sobre(m, C, O, (2.05 * s, 2.5, -0.9), (0.36, 0.8, 0.09), giro=12 * s)
        laje_sobre(m, C, O, (1.55 * s, 1.55, -1.25), (0.3, 0.55, 0.08), giro=-8 * s)
    # lascas de obsidiana brotando dos quadris (meio afundadas na lava)
    for j in range(7):
        a = -1.0 + j * 0.33
        b = np.array([math.sin(a) * 2.1, 0.9 + abs(a) * 0.2, -math.cos(a) * 1.5 + 0.1])
        d = unit((math.sin(a) * 0.6, 0.55 + rng.uniform(0, 0.3), -math.cos(a) * 0.7))
        estilhaco(m, O, b - d * 0.3, b + d * rng.uniform(0.8, 1.3), 0.16, rng)
    # colunas de basalto rompendo as costas (para cima e para trás)
    for j, (x, y, z, dx, dy, dz, r, L) in enumerate([
            (0.0, 5.4, 1.4, 0.0, 0.75, 0.65, 0.3, 2.3), (0.75, 5.2, 1.3, 0.35, 0.8, 0.5, 0.26, 2.0),
            (-0.8, 5.25, 1.3, -0.4, 0.8, 0.5, 0.27, 2.1), (1.5, 4.7, 1.1, 0.55, 0.7, 0.45, 0.22, 1.6),
            (-1.55, 4.75, 1.1, -0.6, 0.7, 0.45, 0.23, 1.7), (0.4, 4.2, 1.55, 0.2, 0.45, 0.9, 0.2, 1.3),
            (-0.45, 4.1, 1.55, -0.2, 0.5, 0.9, 0.2, 1.4), (0.0, 3.3, 1.65, 0.0, 0.3, 1.0, 0.18, 1.1)]):
        b = np.array([x, y, z])
        d = unit((dx, dy, dz))
        pts = [b - d * 0.4, b + d * L * 0.4, b + d * L * 0.75 + np.array([0, 0.08, 0]), b + d * L]
        chifre_hex(m, H, pts, r, r * 0.55, rng)
    # estilhaços de obsidiana nos ombros
    for s in (-1, 1):
        for j in range(3):
            b = np.array([(1.6 + j * 0.35) * s, 5.6 - j * 0.15, 0.55 + j * 0.1])
            estilhaco(m, O, b, b + np.array([0.25 * s, 0.85 - j * 0.15, 0.45]), 0.14, rng)
    # escorrimentos de magma na linha da lava
    for j in range(9):
        a = j * 2 * math.pi / 9
        p0 = np.array([math.cos(a) * 1.9, 0.3, math.sin(a) * 1.35 + 0.1])
        sp, n = projetar(m, C, [p0])
        tubo(m, M, [sp[0] - n[0] * 0.05, sp[0] + np.array([0, -0.7, 0]) + n[0] * 0.08, sp[0] + np.array([0, -1.5, 0]) + n[0] * 0.15],
             [0.16, 0.13, 0.1], k=0.05)
    return peca(m, (-3.8, -1.8, -2.6), (3.8, 7.8, 3.3), ps(0.024),
                {C: tri(46000), M: tri(9000), O: tri(9000), H: tri(7000)},
                extra={C: (crosta(**REL_IGNAR), 0.35)}, deriv={M: (C, 0.09)})


def ignar_grade():
    """Grade de presas de obsidiana sobre o coração (é o 'escudo' do chefe)."""
    m = Modelo(["obsidiana"])
    O = "obsidiana"
    rng = np.random.default_rng(72)
    for i in range(4):
        y = -0.62 + i * 0.41
        estilhaco(m, O, (-0.98, y, 0.12), (0.28, y + 0.1, -0.36), 0.12, rng, n_faces=6)
        estilhaco(m, O, (0.98, y + 0.2, 0.12), (-0.28, y + 0.12, -0.36), 0.12, rng, n_faces=6)
    for s in (-1, 1):
        segmento(m, O, (0.92 * s, -0.95, 0.05), (0.85 * s, 0.95, 0.05), 0.14, 0.12)
    segmento(m, O, (-0.9, 1.0, 0.05), (0.9, 1.0, 0.05), 0.13, 0.12)
    segmento(m, O, (-0.9, -1.0, 0.05), (0.9, -1.0, 0.05), 0.13, 0.12)
    return peca(m, (-1.2, -1.25, -0.7), (1.2, 1.25, 0.45), ps(0.01), {O: tri(4000)})


def ignar_nucleo():
    m = Modelo(["nucleo", "crosta"])
    N, C = "nucleo", "crosta"
    for i, d in enumerate(fibonacci(8, 0.4)):
        bloco(m, N, d * 0.2, (0.36, 0.34, 0.36), giro=45.0)
    for d in fibonacci(7, 1.9):
        bloco(m, C, d * 0.55, (0.2, 0.17, 0.06), rot=base_z(d), giro=8.0)
    return peca(m, (-0.85, -0.85, -0.85), (0.85, 0.85, 0.85), ps(0.008), {N: tri(3000), C: tri(1500)})


def ignar_gema():
    """Geodo de magma cristalizado encaixado na ombreira (ponto fraco)."""
    m = Modelo(["fraco", "magma"])
    F, M = "fraco", "magma"
    rng = np.random.default_rng(74)
    bloco(m, M, (0, 0, 0.1), (0.24, 0.22, 0.2), giro=30.0)
    for j, d in enumerate([(0, 0.2, -1), (0.5, 0.5, -0.8), (-0.55, 0.35, -0.8), (0.2, 0.95, -0.45),
                           (-0.25, -0.35, -0.9), (0.6, -0.2, -0.7)]):
        d = unit(d)
        estilhaco(m, F, -d * 0.08, d * (0.42 + 0.12 * rng.uniform()), 0.11, rng, n_faces=6)
    return peca(m, (-0.65, -0.6, -0.65), (0.65, 0.65, 0.4), ps(0.007), {F: tri(2200), M: tri(500)})


def ignar_cabeca():
    m = Modelo(["crosta", "magma", "obsidiana", "chifre", "coroa", "olho"])
    C, M, O, H, K, Ol = "crosta", "magma", "obsidiana", "chifre", "coroa", "olho"
    rng = np.random.default_rng(73)
    segmento(m, C, (0, -0.75, 0.2), (0, 0.45, 0.0), 0.8, 0.75, k=0.08)
    bloco(m, C, (0, 0.88, -0.12), (0.84, 0.78, 0.92), k=0.08)
    bloco(m, C, (0, 0.22, -0.5), (0.76, 0.4, 0.76), rot=rot_euler(x=8), k=0.08)
    bloco(m, C, (0, 0.05, -1.02), (0.5, 0.27, 0.32), rot=rot_euler(x=12), k=0.06)
    for s in (-1, 1):
        bloco(m, C, (0.6 * s, 0.58, -0.86), (0.28, 0.24, 0.3), rot=rot_euler(y=20 * s), k=0.05)
        bloco(m, C, (0.7 * s, 0.15, -0.35), (0.22, 0.4, 0.45), k=0.06)
    bloco(m, C, (0, 1.12, -1.0), (0.8, 0.19, 0.27), rot=rot_euler(x=-10), k=0.05)
    # boca: fenda larga com magma e presas de obsidiana
    m.caixa(C, (0, 0.28, -1.22), (0.5, 0.11, 0.45), arred=0.01, rot=rot_euler(x=6), op=SUBTRAIR)
    bloco(m, M, (0, 0.28, -0.98), (0.44, 0.08, 0.3), giro=0.0)
    for j in range(6):
        x = -0.4 + j * 0.16
        z = -1.24 + abs(x) * 0.3
        estilhaco(m, O, (x, 0.44, z), (x * 0.95, 0.19, z - 0.02), 0.05, rng, n_faces=5)
        if j < 5:
            x2 = x + 0.08
            estilhaco(m, O, (x2, 0.12, z + 0.02), (x2, 0.31, z - 0.01), 0.04, rng, n_faces=5)
    # olhos fundos e oblíquos
    for s in (-1, 1):
        m.caixa(C, (0.36 * s, 0.87, -1.15), (0.21, 0.08, 0.22), rot=rot_euler(z=-18 * s), op=SUBTRAIR)
        bloco(m, Ol, (0.36 * s, 0.87, -1.06), (0.16, 0.05, 0.08), rot=rot_euler(z=-18 * s), giro=0.0)
    # máscara de obsidiana (testa, malares e nasal)
    laje_sobre(m, C, O, (0, 1.42, -1.25), (0.6, 0.25, 0.09))
    for s in (-1, 1):
        laje_sobre(m, C, O, (0.42 * s, 1.3, -1.2), (0.32, 0.18, 0.08), giro=-22 * s)
        laje_sobre(m, C, O, (0.66 * s, 0.6, -1.05), (0.2, 0.26, 0.07), giro=15 * s)
    estilhaco(m, O, (0, 1.2, -1.22), (0, 0.6, -1.36), 0.11, rng, n_faces=5)
    # chifres de colunas de basalto
    for s in (-1, 1):
        pts = catmull([(0.62 * s, 1.3, -0.35), (1.15 * s, 1.55, -0.2), (1.6 * s, 2.0, -0.3),
                       (1.75 * s, 2.55, -0.6), (1.62 * s, 2.95, -0.98)], 9)
        chifre_hex(m, H, pts, 0.3, 0.07, rng)
        pts = catmull([(0.72 * s, 0.45, -0.2), (1.0 * s, 0.5, 0.2), (1.15 * s, 0.68, 0.62)], 4)
        chifre_hex(m, H, pts, 0.14, 0.05, rng)
    # coroa de pedra derretida: cinta de blocos + anel de estilhaços
    for j in range(12):
        a = j * 2 * math.pi / 12
        c = np.array([math.cos(a) * 0.72, 1.52, math.sin(a) * 0.72 - 0.15])
        bloco(m, K, c, (0.17, 0.13, 0.09), rot=base_z((math.cos(a), 0, math.sin(a))), giro=10.0)
    for j in range(9):
        a = j * 2 * math.pi / 9 + 0.35
        d = np.array([math.cos(a), 0, math.sin(a)])
        b = np.array([0, 1.58, -0.15]) + d * 0.68
        h = 0.55 + 0.35 * (0.5 + 0.5 * math.cos(a + math.pi / 2)) + rng.uniform(0, 0.15)
        estilhaco(m, K, b, b + d * 0.22 + np.array([0, h, 0]), 0.13, rng, n_faces=6)
    return peca(m, (-2.2, -0.9, -1.7), (2.2, 3.4, 1.15), ps(0.012),
                {C: tri(20000), M: tri(1200), O: tri(4500), H: tri(6000), K: tri(4000), Ol: tri(160)},
                extra={C: (crosta(**dict(REL_IGNAR, sem=75, fenda_freq=1.9, fenda_larg=0.035)), 0.25)},
                deriv={M: (C, 0.07)})


def ignar_braco():
    m = Modelo(["crosta", "magma", "obsidiana", "chifre"])
    C, M, O, H = "crosta", "magma", "obsidiana", "chifre"
    rng = np.random.default_rng(76)
    bloco(m, C, (0.05, 0, 0), (0.9, 0.85, 0.9), k=0.06, giro=25.0)
    segmento(m, C, (0.1, -0.3, 0), IG_COT, 0.62, 0.66, k=0.06)
    bloco(m, C, (0.3, -0.75, -0.1), (0.75, 0.68, 0.7), rot=rot_euler(z=12), k=0.08)
    bloco(m, C, (0.28, -1.55, -0.55), (0.5, 0.75, 0.45), rot=rot_euler(z=10, x=8), k=0.07)
    bloco(m, C, (0.52, -1.6, 0.28), (0.5, 0.85, 0.46), rot=rot_euler(z=10, x=-6), k=0.07)
    bloco(m, C, IG_COT, (0.6, 0.58, 0.6), k=0.06, giro=30.0)
    # ombreira de obsidiana em camadas
    bloco(m, O, (0.35, 0.74, 0.0), (1.18, 0.17, 1.12), rot=rot_euler(z=-22), k=0.0, giro=3.0)
    bloco(m, O, (1.02, 0.1, 0.0), (0.16, 0.62, 1.08), rot=rot_euler(z=-12), giro=3.0)
    bloco(m, O, (1.08, -0.62, 0.0), (0.14, 0.36, 0.95), rot=rot_euler(z=-5), giro=3.0)
    bloco(m, O, (0.42, 0.42, -1.02), (0.92, 0.36, 0.13), rot=rot_euler(x=18, z=-15), giro=3.0)
    bloco(m, O, (0.42, 0.42, 1.0), (0.9, 0.34, 0.13), rot=rot_euler(x=-18, z=-15), giro=3.0)
    # nicho do geodo (ponto fraco)
    m.esfera(O, IG_GEMA, 0.34, op=SUBTRAIR)
    m.esfera(C, IG_GEMA, 0.3, op=SUBTRAIR)
    # espetos de basalto na ombreira
    for (a, b, r) in [((0.3, 0.8, 0.35), (0.6, 1.75, 0.6), 0.17), ((0.8, 0.62, -0.2), (1.45, 1.4, -0.4), 0.15),
                      ((-0.15, 0.85, 0.1), (-0.12, 1.5, 0.5), 0.13), ((0.95, 0.4, 0.55), (1.6, 1.0, 0.95), 0.12)]:
        a, b = np.array(a), np.array(b)
        chifre_hex(m, H, [a, a + (b - a) * 0.45, b], r, r * 0.6, rng)
    # cotoveleira: espora de obsidiana para trás
    estilhaco(m, O, IG_COT + np.array([0.1, 0.1, 0.35]), IG_COT + np.array([0.3, 0.4, 1.35]), 0.17, rng)
    return peca(m, (-1.3, -3.6, -1.7), (2.0, 2.0, 1.7), ps(0.018),
                {C: tri(15000), M: tri(2500), O: tri(5000), H: tri(3000)},
                extra={C: (crosta(**dict(REL_IGNAR, sem=77)), 0.3)}, deriv={M: (C, 0.09)})


def ignar_antebraco():
    m = Modelo(["crosta", "magma", "obsidiana"])
    C, M, O = "crosta", "magma", "obsidiana"
    rng = np.random.default_rng(78)
    eixo = unit(IG_PUL)
    segmento(m, C, (0, 0, 0), IG_PUL, 0.55, 0.52, k=0.05)
    bloco(m, C, IG_PUL * 0.35 + np.array([0, 0.05, 0]), (0.66, 0.6, 0.85), rot=base_z(IG_PUL), k=0.08)
    bloco(m, C, IG_PUL * 0.9, (0.5, 0.44, 0.38), rot=base_z(IG_PUL), k=0.06)
    # bracelete de lajes de obsidiana em volta do antebraço
    for j in range(5):
        R = base_z(IG_PUL) @ rot_euler(z=20 + j * 72)
        c = IG_PUL * 0.62 + R @ np.array([0, 0.5, 0])
        bloco(m, O, c, (0.3, 0.07, 0.55), rot=R, giro=3.0)
    # esporas para trás
    for j, ang in enumerate((60, 0, -60)):
        R = base_z(IG_PUL) @ rot_euler(z=ang)
        fora = R @ np.array([0, 1.0, 0])
        b = IG_PUL * 0.3 + fora * 0.5
        estilhaco(m, O, b, b - eixo * (0.9 - 0.2 * abs(j - 1)) + fora * 0.45, 0.13, rng)
    return peca(m, (-1.2, -1.5, -2.8), (1.0, 1.0, 0.9), ps(0.016),
                {C: tri(9000), M: tri(1500), O: tri(3000)},
                extra={C: (crosta(**dict(REL_IGNAR, sem=79)), 0.3)}, deriv={M: (C, 0.09)})


def ignar_mao():
    m = Modelo(["crosta", "magma", "obsidiana"])
    C, M, O = "crosta", "magma", "obsidiana"
    rng = np.random.default_rng(80)
    bloco(m, C, (0, 0.05, -0.1), (0.45, 0.4, 0.38), k=0.05)
    bloco(m, C, (0, -0.05, -0.62), (0.6, 0.27, 0.6), k=0.05)
    # dedos curvados em garra (falanges talhadas) com garras de obsidiana
    for j, (x, L) in enumerate([(-0.4, 0.55), (-0.13, 0.62), (0.14, 0.58), (0.4, 0.47)]):
        p0 = np.array([x, 0.0, -1.12])
        p1 = p0 + np.array([x * 0.05, -0.1, -L * 0.85])
        p2 = p1 + np.array([x * 0.04, -0.38, -L * 0.42])
        p3 = p2 + np.array([0, -0.4, -0.05])
        segmento(m, C, p0 + np.array([0, 0, 0.2]), p1, 0.15, 0.14, k=0.03)
        segmento(m, C, p1, p2, 0.13, 0.12, k=0.03)
        segmento(m, C, p2, p3, 0.11, 0.1, k=0.02)
        estilhaco(m, O, p3 + np.array([0, 0.05, 0]), p3 + np.array([0, -0.5, 0.12]), 0.1, rng, n_faces=5)
        estilhaco(m, O, p0 + np.array([0, 0.15, 0.1]), p0 + np.array([0, 0.42, -0.25]), 0.08, rng, n_faces=5)
    t0 = np.array([-0.52, -0.1, -0.45])
    t1 = np.array([-0.85, -0.3, -0.9])
    t2 = np.array([-0.82, -0.62, -1.22])
    segmento(m, C, t0, t1, 0.17, 0.16, k=0.03)
    segmento(m, C, t1, t2, 0.13, 0.12, k=0.03)
    estilhaco(m, O, t2, t2 + np.array([0.12, -0.45, -0.1]), 0.1, rng, n_faces=5)
    # lajes de obsidiana nas costas da mão
    laje_sobre(m, C, O, (0, 0.4, -0.7), (0.45, 0.4, 0.07))
    return peca(m, (-1.3, -1.6, -2.4), (0.9, 0.8, 0.6), ps(0.012),
                {C: tri(9000), M: tri(1200), O: tri(2600)},
                extra={C: (crosta(**dict(REL_IGNAR, sem=81, fenda_freq=2.0, fenda_larg=0.035)), 0.25)},
                deriv={M: (C, 0.07)})



# =============================================================================
#  ENCOURAÇADO FORNALHA — nau-forja da Armada no Corredor das Cinzas.
#  Unidades: casco de z -8.5 (proa, boca da forja) a z 8 (motores); escala
#  ~3 no jogo. Pivôs: casco (0,0,0) · torre (4 instâncias da mesma peça:
#  (±2.95,1.25,-3.4) e (±3.15,1.55,1.6)) · portas/forja (0,-0.1,-8.3).
#  Superfície dura: chapas chanfradas, frisos de painel, rebites.
# =============================================================================
def chapa(m, campo, c, meia, rot=None, chanfro=0.9, k=0.0, op=UNIR):
    if op != UNIR:
        return m.caixa(campo, c, meia, rot=rot, op=op)
    return bloco(m, campo, c, meia, rot=rot, chanfro=chanfro, k=k, giro=0.0)


def frisos(m, campo, c, meia, rot, nu, nv, prof=0.025, larg=0.018):
    """Frisos de painel numa face plana (grade nu x nv) — linhas de chapa."""
    R = np.eye(3) if rot is None else np.asarray(rot, float)
    c = np.asarray(c, float)
    for i in range(1, nu):
        u = -meia[0] + 2 * meia[0] * i / nu
        m.caixa(campo, c + R @ np.array([u, 0, 0]), (larg, meia[1], prof), rot=R, op=SUBTRAIR)
    for j in range(1, nv):
        v = -meia[1] + 2 * meia[1] * j / nv
        m.caixa(campo, c + R @ np.array([0, v, 0]), (meia[0], larg, prof), rot=R, op=SUBTRAIR)


def encouracado_casco():
    m = Modelo(["casco", "escuro", "metal", "fornalha", "luz"])
    K, D, A, F, L = "casco", "escuro", "metal", "fornalha", "luz"
    # quilha principal: caixa longa com proa em cunha e popa chanfrada
    m.caixa(K, (0, 0, 0), (2.5, 1.55, 8.3), op=TEMP_INICIO)
    for s in (-1, 1):
        m.plano(K, unit((0.8 * s, 0, -0.55)), (1.05 * s, 0, -7.6), op=TEMP_INTERSECTAR)
        m.plano(K, unit((0.7 * s, 0.7, 0)), (2.2 * s, 1.15, 0), op=TEMP_INTERSECTAR)
        m.plano(K, unit((0.7 * s, -0.7, 0)), (2.25 * s, -1.05, 0), op=TEMP_INTERSECTAR)
        m.plano(K, unit((0.6 * s, 0, 0.8)), (2.0 * s, 0, 7.6), op=TEMP_INTERSECTAR)
    m.plano(K, unit((0, 0.75, -0.66)), (0, 1.1, -6.6), op=TEMP_INTERSECTAR)
    m.plano(K, unit((0, -0.6, -0.8)), (0, -1.2, -6.8), op=TEMP_INTERSECTAR)
    m.gravar(K)
    # convés superior escalonado
    chapa(m, K, (0, 1.75, 1.0), (1.7, 0.3, 5.6), chanfro=0.92)
    chapa(m, K, (0, 2.15, 2.4), (1.2, 0.25, 3.6), chanfro=0.92)
    # quilha inferior e barbatanas
    chapa(m, D, (0, -1.85, 0.5), (0.7, 0.4, 6.4), chanfro=0.9)
    for s in (-1, 1):
        chapa(m, K, (2.0 * s, -1.6, 3.5), (0.12, 0.7, 2.2), rot=rot_euler(z=-35 * s), chanfro=0.8)
    # patolas laterais (bases das torres)
    for s in (-1, 1):
        for z, y, r in ((-3.4, 0.9, 0.95), (1.6, 1.2, 1.0)):
            chapa(m, K, (2.55 * s, y - 0.25, z), (0.75, 0.55, r * 1.05), chanfro=0.86)
            m.cilindro(A, (2.95 * s, y + 0.32, z), 0.08, r * 0.8, arred=0.02)
    # boca da forja na proa: abertura funda com mandíbulas blindadas
    m.caixa(K, (0, -0.1, -8.0), (1.25, 0.85, 1.4), op=SUBTRAIR)
    chapa(m, D, (0, -0.1, -7.2), (1.15, 0.78, 0.3))
    for s in (-1, 1):
        chapa(m, K, (1.45 * s, -0.1, -8.05), (0.32, 1.1, 0.9), rot=rot_euler(y=-12 * s), chanfro=0.8)
        estilhaco(m, A, (1.5 * s, 0.9, -8.2), (1.7 * s, 0.25, -9.6), 0.22, np.random.default_rng(3 + s), n_faces=4)
        estilhaco(m, A, (1.5 * s, -1.1, -8.2), (1.7 * s, -0.5, -9.6), 0.22, np.random.default_rng(5 + s), n_faces=4)
    chapa(m, K, (0, 1.1, -8.1), (1.6, 0.3, 0.8), rot=rot_euler(x=10), chanfro=0.82)
    chapa(m, K, (0, -1.3, -8.0), (1.4, 0.28, 0.75), rot=rot_euler(x=-10), chanfro=0.82)
    # aríete
    estilhaco(m, A, (0, -1.4, -7.6), (0, -1.6, -10.2), 0.35, np.random.default_rng(9), n_faces=4)
    # fornalhas laterais: fileiras de grelhas incandescentes
    for s in (-1, 1):
        for j in range(6):
            z = -5.2 + j * 1.55
            c = np.array([2.42 * s, -0.05, z])
            m.caixa(K, c, (0.25, 0.32, 0.5), op=SUBTRAIR)
            chapa(m, F, c - np.array([0.12 * s, 0, 0]), (0.15, 0.3, 0.46))
            for g in range(3):
                m.caixa(A, c + np.array([0.06 * s, -0.2 + g * 0.2, 0]), (0.05, 0.035, 0.5))
    # superestrutura: ponte de comando escalonada
    chapa(m, K, (0, 2.9, 3.2), (1.0, 0.55, 1.6), chanfro=0.88)
    chapa(m, K, (0, 3.6, 3.5), (0.75, 0.38, 1.1), chanfro=0.86)
    chapa(m, D, (0, 3.55, 2.5), (0.7, 0.12, 0.08))
    chapa(m, L, (0, 3.55, 2.43), (0.62, 0.05, 0.03))
    chapa(m, L, (0, 2.95, 1.62), (0.85, 0.05, 0.03))
    for s in (-1, 1):
        m.cone(A, (0.45 * s, 3.95, 3.9), (0.5 * s, 5.4, 4.2), 0.05, 0.02)
        m.cone(A, (0.65 * s, 3.9, 3.3), (0.9 * s, 4.6, 3.3), 0.035, 0.015)
    # chaminés: três pilhas hexagonais inclinadas para trás, cintas e bocas acesas
    for j, (x, z, h) in enumerate(((0.0, 5.3, 2.6), (-0.95, 6.1, 2.1), (0.95, 6.1, 2.1))):
        b = np.array([x, 1.9, z])
        t = b + np.array([0, h, 0.7])
        R = base_z(t - b)
        L_ = np.linalg.norm(t - b)
        m.prisma_hex(K, (b + t) * 0.5, 0.42, L_ * 0.5, rot=R)
        for q in range(3):
            c = b + (t - b) * (0.25 + 0.25 * q)
            m.prisma_hex(A, c, 0.46, 0.05, rot=R)
        m.prisma_hex(K, t, 0.5, 0.1, rot=R)
        m.prisma_hex(K, t + unit(t - b) * 0.05, 0.33, 0.3, rot=R, op=SUBTRAIR)
        m.prisma_hex(F, t - unit(t - b) * 0.18, 0.34, 0.08, rot=R)
    # motores: três bocais na popa
    for x, y in ((0, 0.1), (-1.25, -0.35), (1.25, -0.35)):
        c = np.array([x, y, 7.85])
        m.cilindro(D, c, 0.5, 0.62, rot=rot_euler(x=90))
        m.cilindro(D, c + np.array([0, 0, 0.45]), 0.12, 0.5, rot=rot_euler(x=90), op=SUBTRAIR)
        m.cilindro(L, c + np.array([0, 0, 0.3]), 0.05, 0.47, rot=rot_euler(x=90))
    # frisos de painel e rebites nos costados
    for s in (-1, 1):
        R = rot_euler(y=90 * s)
        frisos(m, K, (2.5 * s, 0.55, 0.0), (7.2, 0.5, 0.0), R, 9, 2)
        for j in range(18):
            m.esfera(A, (2.47 * s, 0.98, -6.8 + j * 0.8), 0.045)
    frisos(m, K, (0, 2.05, 1.0), (1.6, 5.4, 0.0), rot_euler(x=90), 4, 7)
    # cinta blindada: lajes sobrepostas ao longo dos costados (escamas de aço)
    for s in (-1, 1):
        for j in range(8):
            z = -6.2 + j * 1.75
            chapa(m, K, (2.43 * s, -0.75, z), (0.1, 0.42, 0.92), rot=rot_euler(y=-4 * s, z=8 * s), chanfro=0.9)
            chapa(m, K, (2.2 * s, 1.25, z + 0.6), (0.08, 0.3, 0.85), rot=rot_euler(z=-40 * s), chanfro=0.9)
    # dutos de metal quente das chaminés até a forja (por cima do convés)
    for s in (-1, 1):
        pts = [(0.9 * s, 2.0, 5.2), (1.35 * s, 2.05, 3.0), (1.4 * s, 1.95, -1.0), (1.2 * s, 1.55, -4.5), (0.9 * s, 1.2, -6.4)]
        tubo(m, A, catmull(pts, 14), [0.17] * 14, k=0.0)
        for q in range(6):
            c = np.array(catmull(pts, 7)[q])
            m.cilindro(D, c, 0.05, 0.21, rot=base_z(np.array(catmull(pts, 7)[q + 1]) - c) @ rot_euler(x=0) @ rot_euler(x=90))
    # respiros e escotilhas no convés
    for j in range(6):
        for s in (-1, 1):
            c = np.array([0.95 * s, 2.06, -3.0 + j * 0.75])
            for g in range(4):
                m.caixa(D, c + np.array([0, 0, -0.18 + g * 0.12]), (0.28, 0.03, 0.035))
    for z in (-1.6, 0.2):
        m.cilindro(A, (0, 2.42, z), 0.05, 0.32, arred=0.015)
        m.cilindro(D, (0, 2.46, z), 0.03, 0.22, op=SUBTRAIR)
    # guindaste-martelo da forja sobre a proa
    viga(m, A, (0, 2.0, -2.6), (0, 3.0, -4.8), 0.16, 0.2, arred=0.02)
    viga(m, A, (0, 3.0, -4.8), (0, 2.1, -6.6), 0.13, 0.17, arred=0.02)
    chapa(m, D, (0, 1.85, -6.75), (0.55, 0.32, 0.3), chanfro=0.85)
    m.cilindro(A, (0, 3.0, -4.8), 0.3, 0.28, rot=rot_euler(z=90))
    # luzes de navegação
    for s in (-1, 1):
        m.esfera(L, (2.2 * s, 1.35, -6.4), 0.07)
        m.esfera(L, (1.9 * s, 1.3, 7.2), 0.07)
    return peca(m, (-3.9, -2.7, -10.6), (3.9, 5.7, 8.9), ps(0.03),
                {K: tri(30000), D: tri(5000), A: tri(9000), F: tri(2500), L: tri(800)}, min_parte=0.0)


def encouracado_torre():
    """Torre de canhões dupla (gira em Y). Frente -Z."""
    m = Modelo(["casco", "metal", "escuro", "fornalha"])
    K, A, D, F = "casco", "metal", "escuro", "fornalha"
    m.cilindro(D, (0, 0.1, 0), 0.12, 0.78, arred=0.02)
    m.caixa(K, (0, 0.5, 0.05), (0.62, 0.32, 0.72), op=TEMP_INICIO)
    m.plano(K, unit((0, 0.55, -0.83)), (0, 0.65, -0.45), op=TEMP_INTERSECTAR)
    for s in (-1, 1):
        m.plano(K, unit((0.85 * s, 0.5, 0)), (0.5 * s, 0.7, 0), op=TEMP_INTERSECTAR)
    m.gravar(K)
    chapa(m, K, (0, 0.88, 0.2), (0.3, 0.1, 0.35), chanfro=0.85)
    for s in (-1, 1):
        x = 0.24 * s
        m.cilindro(A, (x, 0.5, -0.75), 0.42, 0.11, rot=rot_euler(x=90))
        m.cilindro(A, (x, 0.5, -1.5), 0.42, 0.075, rot=rot_euler(x=90))
        m.prisma_hex(A, (x, 0.5, -1.95), 0.11, 0.1)
        m.cilindro(D, (x, 0.5, -2.05), 0.12, 0.045, rot=rot_euler(x=90), op=SUBTRAIR)
        m.cilindro(F, (x, 0.5, -1.98), 0.02, 0.05, rot=rot_euler(x=90))
    frisos(m, K, (0, 0.5, 0.77), (0.6, 0.3, 0.0), None, 3, 2)
    return peca(m, (-0.9, -0.1, -2.3), (0.9, 1.1, 0.95), ps(0.01), {K: tri(3500), A: tri(2500), D: tri(600), F: tri(120)},
                min_parte=0.0)


def encouracado_portas():
    """Comportas blindadas que fecham a boca da forja (escudo do chefe)."""
    m = Modelo(["casco", "metal"])
    K, A = "casco", "metal"
    for s in (-1, 1):
        chapa(m, K, (0.6 * s, 0, 0), (0.58, 0.78, 0.12), chanfro=0.92)
        for j in range(4):
            chapa(m, A, (0.6 * s, -0.55 + j * 0.37, -0.13), (0.5, 0.05, 0.03))
    return peca(m, (-1.3, -0.95, -0.35), (1.3, 0.95, 0.3), ps(0.01), {K: tri(1500), A: tri(800)}, min_parte=0.0)


def encouracado_forja():
    """Coração da forja: cadinho de metal fundido (núcleo do chefe)."""
    m = Modelo(["fornalha", "escuro"])
    F, D = "fornalha", "escuro"
    for d in fibonacci(7, 0.9):
        bloco(m, F, d * 0.22, (0.4, 0.36, 0.3), giro=40.0)
    for j in range(6):
        a = j * math.pi / 3
        m.caixa(D, (math.cos(a) * 0.7, math.sin(a) * 0.7, 0.15), (0.08, 0.3, 0.3), rot=rot_euler(z=math.degrees(a)))
    return peca(m, (-1.0, -1.0, -0.8), (1.0, 1.0, 0.8), ps(0.01), {F: tri(2500), D: tri(800)}, min_parte=0.0)


# =============================================================================
#  DESTROÇOS — estaleiro abandonado da Legião e naves abatidas na guerra.
# =============================================================================
def trelica(i):
    """Segmento de treliça de estaleiro, partido numa ponta (comprimento ~8)."""
    m = Modelo(["metal", "escuro"])
    A, D = "metal", "escuro"
    rng = np.random.default_rng(700 + i)
    L = 8.0 if i == 0 else 6.0
    cantos = [(-0.6, -0.6), (0.6, -0.6), (0.6, 0.6), (-0.6, 0.6)]
    fim = [L * rng.uniform(0.75, 1.0) for _ in cantos]
    for (x, y), f in zip(cantos, fim):
        viga(m, A, (x, y, 0), (x, y, f), 0.07, 0.07, arred=0.01)
    n = int(L / 1.0)
    for j in range(n + 1):
        z = j * 1.0
        for q in range(4):
            a, b = cantos[q], cantos[(q + 1) % 4]
            if z <= min(fim[q], fim[(q + 1) % 4]):
                viga(m, A, (a[0], a[1], z), (b[0], b[1], z), 0.045, 0.045, arred=0.008)
                if j < n and z + 1.0 <= min(fim[q], fim[(q + 1) % 4]):
                    zz = z + 1.0
                    if j % 2 == 0:
                        viga(m, A, (a[0], a[1], z), (b[0], b[1], zz), 0.03, 0.03, arred=0.006)
                    else:
                        viga(m, A, (b[0], b[1], z), (a[0], a[1], zz), 0.03, 0.03, arred=0.006)
    # chapas penduradas e pontas retorcidas
    chapa(m, D, (0, 0.66, 1.5), (0.7, 0.03, 1.2), rot=rot_euler(z=4), chanfro=0.95)
    chapa(m, D, (0.66, 0.1, 3.2), (0.03, 0.55, 0.9), rot=rot_euler(y=6), chanfro=0.95)
    for (x, y), f in zip(cantos, fim):
        d = unit((x * rng.uniform(0.3, 1.0), y * rng.uniform(0.3, 1.0), 1.0))
        viga(m, A, (x, y, f - 0.05), np.array([x, y, f]) + d * rng.uniform(0.4, 0.9), 0.06, 0.05, arred=0.01)
    return peca(m, (-1.6, -1.6, -0.5), (1.6, 1.6, L + 1.3), ps(0.02), {A: tri(9000), D: tri(1200)}, min_parte=0.0)


def casco_frag(i):
    """Pedaço de casco de nave arrancado: chapas, cavernas expostas, bordas rasgadas."""
    m = Modelo(["casco", "escuro", "metal", "brasa"])
    K, D, A, B = "casco", "escuro", "metal", "brasa"
    rng = np.random.default_rng(800 + i)
    R0 = 3.2
    # casca cilíndrica (segmento de fuselagem) recortada
    m.cilindro(K, (0, 0, 0), 2.6, R0, rot=rot_euler(x=90), op=TEMP_INICIO)
    m.cilindro(K, (0, 0, 0), 2.8, R0 - 0.12, rot=rot_euler(x=90), op=TEMP_SUBTRAIR)
    m.plano(K, (0, -1, 0), (0, -0.4, 0), op=TEMP_INTERSECTAR)
    # bordas rasgadas: cortes em ângulos aleatórios
    for j in range(7):
        n = unit((rng.uniform(-1, 1), rng.uniform(-0.6, 0.3), rng.uniform(-1, 1)))
        m.plano(K, n, n * rng.uniform(1.8, 2.6) + np.array([0, 1.2, 0]), op=TEMP_INTERSECTAR)
    m.gravar(K)
    # cavernas (anéis estruturais) e longarinas expostas
    for j in range(5):
        z = -2.0 + j * 1.0
        m.toro(D, (0, 0, z), R0 - 0.22, 0.09, rot=rot_euler(x=90), op=TEMP_INICIO)
        m.plano(D, (0, -1, 0), (0, -0.2 + rng.uniform(-0.3, 0.5), 0), op=TEMP_INTERSECTAR)
        m.plano(D, unit((rng.uniform(-1, 1), 0, 0.2)), (rng.uniform(-1.5, 1.5), 0, z), op=TEMP_INTERSECTAR)
        m.gravar(D)
    for a in (40, 75, 110, 140):
        ar = math.radians(a)
        p0 = np.array([math.cos(ar) * (R0 - 0.25), math.sin(ar) * (R0 - 0.25), -2.4])
        viga(m, A, p0, p0 + np.array([0, 0, rng.uniform(3.0, 4.6)]), 0.06, 0.06, arred=0.01)
    frisos(m, K, (0, R0, 0), (2.4, 2.4, 0.0), rot_euler(x=90), 4, 4, prof=0.03)
    return peca(m, (-3.6, -0.6, -3.0), (3.6, 3.6, 3.0), ps(0.025), {K: tri(7000), D: tri(3000), A: tri(1500)},
                min_parte=0.0)


MODELOS = {
    "golem_magma": {"corpo": golem_corpo, "coxa_d": golem_coxa, "coxa_e": ("espelho", "coxa_d"),
                    "joelho_d": golem_joelho, "joelho_e": ("espelho", "joelho_d"), "torso": golem_torso},
    "salamandra": {"corpo": salamandra_corpo, "cauda": salamandra_cauda},
    "mariposa_brasa": {"corpo": mariposa_corpo, "asa_d": mariposa_asa, "asa_e": ("espelho", "asa_d")},
    "geiser": {"base": geiser_base, "cabeca": geiser_cabeca},
    "bolha_lava": {"corpo": bolha_corpo},
    "meteoro": {"corpo": meteoro_corpo},
    "prisao": {"jaula": jaula, "igneo0": lambda: igneo(0), "igneo1": lambda: igneo(1), "elo": elo},
    "colunas": {"0": lambda: colunas(0), "1": lambda: colunas(1), "2": lambda: colunas(2)},
    "agulha": {"0": lambda: agulha(0), "1": lambda: agulha(1)},
    "pedra": {"0": lambda: pedra(0), "1": lambda: pedra(1), "2": lambda: pedra(2)},
    "vulcao": {"0": vulcao},
    "perfuratriz": {"0": perfuratriz},
    "trelica": {"0": lambda: trelica(0), "1": lambda: trelica(1)},
    "casco_frag": {"0": lambda: casco_frag(0), "1": lambda: casco_frag(1)},
}
CHEFES = {
    "ignar": {"torso": ignar_torso, "grade": ignar_grade, "nucleo": ignar_nucleo, "cabeca": ignar_cabeca,
              "braco_d": ignar_braco, "braco_e": ("espelho", "braco_d"), "gema": ignar_gema,
              "antebraco_d": ignar_antebraco, "antebraco_e": ("espelho", "antebraco_d"),
              "mao_d": ignar_mao, "mao_e": ("espelho", "mao_d")},
    "encouracado": {"casco": encouracado_casco, "torre": encouracado_torre, "portas": encouracado_portas,
                    "forja": encouracado_forja},
}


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


def construir(nome, pecas):
    malhas = {}
    for pivo, fn in pecas.items():
        if isinstance(fn, tuple):
            continue
        t0 = time.time()
        r = fn()
        res = malhar(r["modelo"], r["bmin"], r["bmax"], r["passo"], r["alvos"], extra=r.get("extra"),
                     deriv=r.get("deriv"), suavizar=r.get("suavizar"), duros=r.get("duros"),
                     banda=r.get("banda", 1.5), cores=r.get("cores", "ao_conv"), min_parte=r.get("min_parte", 0.004),
                     suaves=r.get("suaves", ()))
        esc = r.get("escala_pos")
        for campo, mm in res.items():
            if esc is not None:
                # esculpido esticado (ex.: vulcão alto) e achatado depois: corrige normais
                e = np.asarray(esc, float)
                nrm = np.asarray(mm.vertex_normals) / e
                nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-12
                cores_v = np.asarray(mm.visual.vertex_colors).copy()
                mm = trimesh.Trimesh(np.asarray(mm.vertices) * e, np.asarray(mm.faces), process=False)
                mm.vertex_normals = nrm
                mm.visual.vertex_colors = cores_v
            malhas["%s_%s__%s" % (nome, pivo, campo)] = mm
        print("  %s_%s  %.1fs  (%d prims)" % (nome, pivo, time.time() - t0, r["modelo"].tamanho()), flush=True)
    for pivo, fn in pecas.items():
        if isinstance(fn, tuple) and fn[0] == "espelho":
            pref = "%s_%s__" % (nome, fn[1])
            for no in list(malhas):
                if no.startswith(pref):
                    malhas["%s_%s__%s" % (nome, pivo, no[len(pref):])] = espelhar_malha(malhas[no])
    return malhas


# -----------------------------------------------------------------------------
#  Orçamento de triângulos (desempenho em placa de vídeo comum)
# -----------------------------------------------------------------------------
# A escultura sai em alta resolução (fica no cache); o .glb do jogo recebe uma
# versão reduzida. Props espalhados por MultiMesh (colunas, pedras, agulhas)
# aparecem dezenas de vezes na tela, então ficam bem leves; chefes ~60 mil.
ORCAMENTO = {
    "golem_magma": 12000, "salamandra": 7000, "mariposa_brasa": 6500, "geiser": 7000,
    "bolha_lava": 4000, "meteoro": 3000, "prisao": 34000,
    "colunas": 4800, "agulha": 2400, "pedra": 3000, "vulcao": 12000, "perfuratriz": 10000,
    "trelica": 8000, "casco_frag": 7000,
    "ignar": 60000, "encouracado": 52000,
}


def reduzir_malha(m, alvo, recuo=0.0):
    """Reduz uma malha a ~alvo triângulos sem perder a leitura dura das formas.

    Solda os vértices (as quinas duras vêm duplicadas), simplifica com
    pyfqmr e depois devolve a cada canto de triângulo a normal ORIGINAL mais
    parecida com a face nova entre as vizinhas (quina dura continua dura,
    superfície lisa continua lisa, e o detalhe fino do escultor sobrevive como
    sombreado). Cores (oclusão/convexidade) seguem a normal escolhida.
    """
    import pyfqmr
    from scipy.spatial import cKDTree
    v0 = np.asarray(m.vertices, np.float64)
    n0 = np.asarray(m.vertex_normals, np.float64)
    c0 = np.asarray(m.visual.vertex_colors, np.float64)
    w = trimesh.Trimesh(v0, np.asarray(m.faces), process=False)
    w.merge_vertices(merge_tex=True, merge_norm=True)
    vv, ff = np.asarray(w.vertices, np.float64), np.asarray(w.faces, np.int32)
    for _ in range(4):  # o pyfqmr às vezes empaca numa passada; outra destrava
        s = pyfqmr.Simplify()
        s.setMesh(vv, ff)
        s.simplify_mesh(target_count=int(alvo), aggressiveness=7, max_iterations=200, preserve_border=True, verbose=False)
        vv, ff, _ = s.getMesh()
        if len(ff) <= alvo * 1.1:
            break
    novo = trimesh.Trimesh(vv, ff, process=False)
    novo.remove_unreferenced_vertices()
    # devolve cada vértice à superfície esculpida (a simplificação estufa as
    # concavidades, e o magma estufado vazaria pela casca)
    wv = np.asarray(w.vertices)
    wn = np.asarray(w.vertex_normals)
    _, iw = cKDTree(wv).query(novo.vertices)
    pv = np.asarray(novo.vertices)
    desvio = np.einsum("vd,vd->v", pv - wv[iw], wn[iw])
    novo.vertices = pv - desvio[:, None] * wn[iw]
    if recuo > 0.0:
        # camada de baixo (magma): recua um pouco para não vazar pela casca
        novo.vertices = np.asarray(novo.vertices) - np.asarray(novo.vertex_normals) * recuo
    vv = np.asarray(novo.vertices)
    ff = np.asarray(novo.faces)
    fn = np.asarray(novo.face_normals)
    # candidatos: os vizinhos originais de cada canto
    arvore = cKDTree(v0)
    k = 10
    cantos = vv[ff].reshape(-1, 3)
    dist, idx = arvore.query(cantos, k=k)
    fn3 = np.repeat(fn, 3, axis=0)
    cand = n0[idx]  # (C, k, 3)
    escala = np.maximum(dist[:, :1], 1e-6)
    nota = np.einsum("ckd,cd->ck", cand, fn3) - 0.15 * (dist / (escala * 4.0 + np.mean(dist) + 1e-9))
    melhor = np.argmax(nota, axis=1)
    escolha = idx[np.arange(len(idx)), melhor]
    n_canto = n0[escolha]
    ruim = np.einsum("cd,cd->c", n_canto, fn3) < 0.2
    n_canto[ruim] = fn3[ruim]
    c_canto = c0[escolha]
    # agrupa os cantos de cada vértice por normal parecida (divide só nas quinas)
    vert_canto = ff.reshape(-1)
    ordem = np.argsort(vert_canto, kind="stable")
    novos_v, novos_n, novos_c = [], [], []
    mapa = np.zeros(len(vert_canto), np.int64)
    ini = 0
    vc_ord = vert_canto[ordem]
    lim = np.r_[np.nonzero(np.diff(vc_ord))[0] + 1, len(vc_ord)]
    for fim in lim:
        grupo = ordem[ini:fim]
        vi = vert_canto[grupo[0]]
        grupos = []  # [soma_n, soma_c, contagem, [cantos]]
        for cc in grupo:
            nn = n_canto[cc]
            for g in grupos:
                ref = g[0] / max(np.linalg.norm(g[0]), 1e-9)
                if float(ref @ nn) > 0.82:
                    g[0] = g[0] + nn
                    g[1] = g[1] + c_canto[cc]
                    g[2] += 1
                    g[3].append(cc)
                    break
            else:
                grupos.append([nn.copy(), c_canto[cc].copy(), 1, [cc]])
        for g in grupos:
            nid = len(novos_v)
            novos_v.append(vv[vi])
            novos_n.append(g[0] / max(np.linalg.norm(g[0]), 1e-9))
            novos_c.append(g[1] / g[2])
            for cc in g[3]:
                mapa[cc] = nid
        ini = fim
    out = trimesh.Trimesh(np.array(novos_v), mapa.reshape(-1, 3), process=False)
    out.vertex_normals = np.array(novos_n)
    out.visual.vertex_colors = np.clip(np.array(novos_c), 0, 255).astype(np.uint8)
    return out


def orcar(nome, malhas):
    """Reparte o orçamento do modelo entre as malhas, proporcional ao tamanho."""
    # o magma por baixo da casca é liso: recebe um pouco mais de triângulos e
    # recua levemente (a simplificação aplaina as cinturas e ele vazaria)
    peso = {no: (1.25 if no.endswith("__magma") else 1.0) for no in malhas}
    total = sum(len(mm.faces) * peso[no] for no, mm in malhas.items())
    orc = ORCAMENTO.get(nome)
    if orc is None or sum(len(mm.faces) for mm in malhas.values()) <= orc * 1.05:
        return malhas
    f = orc / total
    out = {}
    for no, mm in malhas.items():
        n = len(mm.faces)
        alvo = max(int(n * f * peso[no]), min(n, 160))
        recuo = 0.0
        if no.endswith("__magma"):
            ext = np.asarray(mm.bounds[1] - mm.bounds[0])
            recuo = float(np.max(ext)) * 0.009
        out[no] = reduzir_malha(mm, alvo, recuo) if alvo < n * 0.9 else mm
    return out


def main():
    so = None
    chefes = "--chefes" in sys.argv
    for a in sys.argv[1:]:
        if a.startswith("--so="):
            so = a[5:].split(",")
    # um só .glb com cenário, criaturas e chefes (o carregador pré-lê ignea.glb)
    tabela = dict(MODELOS)
    tabela.update(CHEFES)
    if chefes:
        so = (so or []) + list(CHEFES)
    saida = SAIDA
    if RAPIDO:
        saida = saida.replace(".glb", "_rapido.glb")
    todas = {}
    t0 = time.time()
    for nome in tabela:
        malhas = None
        if so and nome not in so:
            malhas = _ler_cache(nome)
            if malhas is None:
                print("  (sem cache: %s)" % nome)
                continue
        if malhas is None:
            malhas = construir(nome, tabela[nome])
            _salvar_cache(nome, malhas)
        alta = sum(len(x.faces) for x in malhas.values())
        if "--sem-orcamento" not in sys.argv:
            malhas = orcar(nome, malhas)
        tot = sum(len(x.faces) for x in malhas.values())
        print("  == %-16s %7d tri em %d malhas (escultura: %d)" % (nome, tot, len(malhas), alta), flush=True)
        todas.update(malhas)
    sdf.exportar(todas, saida)
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

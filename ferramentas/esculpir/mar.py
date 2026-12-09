"""
GALÁXIA X — pacote de cenário submarino esculpido (rochas, pilares, arco,
corais, anêmona, alga gigante, leviatã e naufrágio).

Gera res://modelos3d/mar.glb. Cada nó se chama "<peça>__<campo>", em metros,
frente = -Z, cima = +Y. As peças são instanciadas muitas vezes no jogo, então
os orçamentos de triângulos são baixos e o detalhe vem da forma (silhueta,
fendas, estratos) e da oclusão gravada nas cores dos vértices.

Pipeline: as formas grandes saem do escultor SDF (sdf.py); por cima delas este
script aplica "relevos" próprios (ruído gradiente, fendas de Voronoi,
estratos em degraus, sulcos do coral-cérebro, rede do leque...), avaliados em
numba só perto da superfície. Coisas finas (alga) são malhas diretas.
A malha sai por dual contouring (dc.py: quinas e vincos vivos, sem Taubin),
é reduzida com pyfqmr e, nas peças duras, as normais são separadas por
ângulo. O casco do naufrágio é um SDF próprio em numba (_k_nave).

No jogo: scripts/modelos_mar.gd (ModelosMar) monta peças, materiais e
MultiMesh a partir deste .glb.

Uso:  python mar.py [--rapido] [--so=rocha0,baleia,...] [--saida=arquivo.glb]
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
RAPIDO = "--rapido" in sys.argv
CACHE = os.path.join(AQUI, "_cache_mar", "rapido" if RAPIDO else "final")
# o cache de compilação do numba também fica na pasta de cache deste script
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_mar", "numba"))

import numpy as np  # noqa: E402
from numba import njit, prange  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, UNIR, TEMP_INICIO, TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR  # noqa: E402,F401

FATOR = 1.6 if RAPIDO else 1.0  # voxel maior e menos triângulos no modo rápido
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "mar.glb")


def tri(n):
    return int(n / (FATOR * FATOR)) if RAPIDO else int(n)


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


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-12)


# =============================================================================
#  Ruídos (numba): gradiente (Perlin), fbm, Voronoi
# =============================================================================
@njit(cache=True, fastmath=True)
def _hash(ix, iy, iz, s):
    h = (ix * 374761393 + iy * 668265263 + iz * 1274126177 + s * 1442695041) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return h ^ (h >> 16)


@njit(cache=True, fastmath=True)
def _hf(h, k):
    """Número em [0, 1) tirado do hash h (canal k)."""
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
    """Ruído gradiente 3D, saída ~[-1, 1]."""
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
    """Soma fractal de Perlin (domínio girado a cada oitava, sem eixo marcado)."""
    soma = 0.0
    a = 1.0
    norm = 0.0
    for o in range(oit):
        soma += perlin(x, y, z, s + o * 31) * a
        norm += a
        a *= 0.5
        # rotação fixa + escala 2.02 entre oitavas
        nx = 1.62 * x + 1.18 * y - 0.06 * z
        ny = -1.10 * x + 1.55 * y + 0.71 * z
        nz = 0.46 * x - 0.55 * y + 1.88 * z
        x, y, z = nx + 5.3, ny + 1.7, nz + 9.1
    return soma / norm


@njit(cache=True, fastmath=True)
def cristas(x, y, z, oit, s):
    """Ruído de cristas (1 - |perlin|)^2 somado: quinas vivas de rocha. [0, 1]"""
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
def voronoi(x, y, z, s):
    """Células de Voronoi 3D: (F1, F2, hash da célula mais próxima)."""
    x0 = math.floor(x)
    y0 = math.floor(y)
    z0 = math.floor(z)
    ix = int(x0)
    iy = int(y0)
    iz = int(z0)
    f1 = 1e9
    f2 = 1e9
    h1 = 0
    for k in range(27):
        cx = ix + (k % 3) - 1
        cy = iy + ((k // 3) % 3) - 1
        cz = iz + (k // 9) - 1
        h = _hash(cx, cy, cz, s)
        px = cx + 0.1 + 0.8 * _hf(h, 1) - x
        py = cy + 0.1 + 0.8 * _hf(h, 2) - y
        pz = cz + 0.1 + 0.8 * _hf(h, 3) - z
        dd = px * px + py * py + pz * pz
        if dd < f1:
            f2 = f1
            f1 = dd
            h1 = h
        elif dd < f2:
            f2 = dd
    return math.sqrt(f1), math.sqrt(f2), h1


@njit(cache=True, fastmath=True)
def voronoi_c(x, y, z, s):
    """Voronoi 3D devolvendo também o centro da célula mais próxima."""
    x0 = math.floor(x)
    y0 = math.floor(y)
    z0 = math.floor(z)
    ix = int(x0)
    iy = int(y0)
    iz = int(z0)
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
def voronoi2(x, y, s):
    """Voronoi 2D: (F1, F2, hash)."""
    x0 = math.floor(x)
    y0 = math.floor(y)
    ix = int(x0)
    iy = int(y0)
    f1 = 1e9
    f2 = 1e9
    h1 = 0
    for k in range(25):
        cx = ix + (k % 5) - 2
        cy = iy + (k // 5) - 2
        h = _hash(cx, cy, 0, s)
        px = cx + 0.1 + 0.8 * _hf(h, 1) - x
        py = cy + 0.1 + 0.8 * _hf(h, 2) - y
        dd = px * px + py * py
        if dd < f1:
            f2 = f1
            f1 = dd
            h1 = h
        elif dd < f2:
            f2 = dd
    return math.sqrt(f1), math.sqrt(f2), h1


@njit(cache=True, fastmath=True)
def _suave(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


# =============================================================================
#  Relevo de rocha: fbm com distorção + cristas + fendas + estratos em degrau
# =============================================================================
PAR_ROCHA = ["cx", "cy", "cz", "amp", "freq", "oit", "sem", "torcer", "crista", "crista_freq",
             "fenda", "fenda_larg", "fenda_freq", "fenda_esticar", "fenda_sumir",
             "estr", "estr_freq", "estr_ix", "estr_iz", "estr_ondular",
             "poro", "poro_freq", "erosao_base", "base_y", "estr_radial", "faceta", "faceta_freq", "estr_junta"]


def par_rocha(**kw):
    p = np.zeros(len(PAR_ROCHA))
    pad = dict(amp=0.05, freq=3.0, oit=4, sem=1, torcer=0.3, crista=0.0, crista_freq=2.0,
               fenda=0.0, fenda_larg=0.03, fenda_freq=1.5, fenda_esticar=1.0, fenda_sumir=0.4,
               estr=0.0, estr_freq=4.0, estr_ix=0.0, estr_iz=0.0, estr_ondular=0.3,
               poro=0.0, poro_freq=8.0, erosao_base=0.0, base_y=-1e9, estr_radial=0.0,
               faceta=0.0, faceta_freq=3.0, estr_junta=0.3)
    pad.update(kw)
    for i, k in enumerate(PAR_ROCHA):
        if k in pad:
            p[i] = pad[k]
    return p


@njit(parallel=True, fastmath=True, cache=True)
def _k_rocha(pts, d, p):
    # índices: ver PAR_ROCHA
    n = pts.shape[0]
    out = np.empty(n)
    amp, fr, oit, sem, torcer = p[3], p[4], int(p[5]), int(p[6]), p[7]
    for i in prange(n):
        x = pts[i, 0] - p[0]
        y = pts[i, 1] - p[1]
        z = pts[i, 2] - p[2]
        # distorção de domínio: as formas deixam de ser "bolhas" de ruído
        wx = perlin(x * fr * 0.5, y * fr * 0.5, z * fr * 0.5, sem + 101) * torcer
        wy = perlin(x * fr * 0.5 + 7.1, y * fr * 0.5, z * fr * 0.5, sem + 102) * torcer
        wz = perlin(x * fr * 0.5, y * fr * 0.5 + 3.7, z * fr * 0.5, sem + 103) * torcer
        qx = x + wx / fr
        qy = y + wy / fr
        qz = z + wz / fr
        disp = -fbm(qx * fr, qy * fr, qz * fr, oit, sem) * amp
        # cristas: arestas vivas salientes
        if p[8] > 0.0:
            cf = p[9]
            disp -= (cristas(qx * cf, qy * cf, qz * cf, 3, sem + 7) - 0.45) * p[8]
        # facetas: cada célula inclina a superfície num plano próprio, com
        # degrau na borda (rocha quebrada em placas, não "massinha")
        if p[25] > 0.0:
            ff = p[26]
            g1, g2, hf_, ccx, ccy, ccz = voronoi_c(x * ff, y * ff, z * ff, sem + 41)
            tx = _hf(hf_, 4) - 0.5
            ty = _hf(hf_, 5) - 0.5
            tz = _hf(hf_, 6) - 0.5
            tn = math.sqrt(tx * tx + ty * ty + tz * tz) + 1e-9
            rampa = ((x * ff - ccx) * tx + (y * ff - ccy) * ty + (z * ff - ccz) * tz) / tn
            disp += p[25] * (rampa + 0.5 * _hf(hf_, 7))
        # fendas: bordas de células de Voronoi (esticadas = fendas verticais)
        if p[10] > 0.0:
            ff = p[12]
            es = p[13]
            f1, f2, hc = voronoi(qx * ff, qy * ff / es, qz * ff, sem + 11)
            borda = (f2 - f1) * 0.5 / ff
            k = 1.0 - _suave(0.0, p[11], borda)
            # algumas fendas somem (nem toda borda de célula vira rachadura)
            vis = _suave(-p[14], 0.5 - p[14], perlin(qx * ff * 0.7, qy * ff * 0.7, qz * ff * 0.7, sem + 13))
            disp += p[10] * k * k * vis
        # estratos: camadas de dureza diferente; cada camada recua por igual
        # (degrau na junta) e a junta entre camadas é um vinco estreito
        if p[15] > 0.0:
            if p[24] > 0.0:
                # cascas concêntricas (esfoliação de matacão: "pele de cebola")
                s = math.sqrt(x * x + y * y * 1.3 + z * z) * p[16]
            else:
                s = (y + p[17] * x + p[18] * z) * p[16]
            s += perlin(x * 0.6, y * 0.3, z * 0.6, sem + 17) * p[19] * p[16]
            camada = math.floor(s)
            f = s - camada
            dur = _hf(_hash(int(camada), 3, 7, sem), 1)
            jt = min(f, 1.0 - f)
            disp += p[15] * (dur - 0.5 + 0.8 * (1.0 - _suave(0.0, p[27], jt)))
        # poros / alvéolos de erosão
        if p[20] > 0.0:
            pf = p[21]
            g1, g2, hp = voronoi(qx * pf, qy * pf, qz * pf, sem + 23)
            r = 0.32 + 0.2 * _hf(hp, 4)
            if g1 < r and _hf(hp, 5) < 0.45:
                t = 1.0 - g1 / r
                disp += p[20] * t * t
        # erosão perto da base (pé escavado)
        if p[22] > 0.0:
            disp += p[22] * (1.0 - _suave(0.0, 0.25, pts[i, 1] - p[23]))
        out[i] = d[i] + disp
    return out


def relevo_rocha(**kw):
    p = par_rocha(**kw)
    return lambda pts, d: _k_rocha(pts, d, p)


# =============================================================================
#  Relevos orgânicos: pólipos, sulcos de coral-cérebro, rede do leque, rugas
# =============================================================================
@njit(parallel=True, fastmath=True, cache=True)
def _k_polipos(pts, d, p):
    """Coralitos: calombos de Voronoi com um furinho no meio.
    p: amp, freq, semente, furo, ruido_amp, ruido_freq"""
    n = pts.shape[0]
    out = np.empty(n)
    amp, fr, sem = p[0], p[1], int(p[2])
    for i in prange(n):
        x = pts[i, 0] * fr
        y = pts[i, 1] * fr
        z = pts[i, 2] * fr
        f1, f2, h = voronoi(x, y, z, sem)
        r = 0.42 + 0.12 * _hf(h, 4)
        t = 1.0 - _suave(0.0, r, f1)
        disp = -amp * t * (0.6 + 0.4 * _hf(h, 5))
        disp += amp * p[3] * (1.0 - _suave(0.0, 0.14, f1))
        disp -= p[4] * perlin(pts[i, 0] * p[5], pts[i, 1] * p[5], pts[i, 2] * p[5], sem + 9)
        out[i] = d[i] + disp
    return out


def relevo_polipos(amp, freq, semente=1, furo=0.8, ruido_amp=0.0, ruido_freq=4.0):
    p = np.array([amp, freq, semente, furo, ruido_amp, ruido_freq], float)
    return lambda pts, d: _k_polipos(pts, d, p)


@njit(parallel=True, fastmath=True, cache=True)
def _k_cerebro(pts, d, p):
    """Coral-cérebro: as curvas de nível de um ruído de banda estreita formam
    um labirinto de meandros com espaçamento quase constante (como as
    colinas e vales do Diploria). Paredes de crista viva com um vinco no
    alto, vales estreitos e fundos.
    p: cx, cy, cz, freq_lobo, amp_lobo, faixas_geo, prof, semente, y_sumir0, y_sumir1"""
    n = pts.shape[0]
    out = np.empty(n)
    sem = int(p[7])
    for i in prange(n):
        x = pts[i, 0] - p[0]
        y = pts[i, 1] - p[1]
        z = pts[i, 2] - p[2]
        f = p[3]
        wx = perlin(x * f * 0.4, y * f * 0.4, z * f * 0.4, sem + 21) * 0.35
        wz = perlin(x * f * 0.4 + 5.0, y * f * 0.4, z * f * 0.4, sem + 22) * 0.35
        qx = x + wx / f
        qz = z + wz / f
        nn = perlin(qx * f, y * f, qz * f, sem) + 0.22 * perlin(qx * f * 1.9, y * f * 1.9, qz * f * 1.9, sem + 3)
        geo = math.atan2(math.sqrt(x * x + z * z), max(y, 0.0) + 0.3) * 1.3
        u = nn * p[4] + geo * p[5]
        h = 0.5 + 0.5 * math.cos(u * 6.283185307)
        carve = (1.0 - h) ** 1.6 + 0.35 * _suave(0.9, 0.995, h)
        sumir = _suave(p[8], p[9], pts[i, 1])
        out[i] = d[i] + p[6] * (carve - 0.35) * sumir
    return out


def relevo_cerebro(c, freq_lobo, amp_lobo, faixas_geo, prof, semente=3, y_sumir=(0.05, 0.25)):
    p = np.array([c[0], c[1], c[2], freq_lobo, amp_lobo, faixas_geo, prof, semente, y_sumir[0], y_sumir[1]], float)
    return lambda pts, d: _k_cerebro(pts, d, p)


@njit(parallel=True, fastmath=True, cache=True)
def _k_leque(pts, d, p):
    """Rede da gorgônia: tubos finos ao longo das bordas de células de
    Voronoi 2D (alongadas na direção radial), num plano ondulado e recortado
    no contorno do leque. Une com o campo (galhos).
    p: bx, by, R, freq, esticar, r_fio, semente, onda_amp, onda_freq, k, ang_max"""
    n = pts.shape[0]
    out = np.empty(n)
    bx, by, Rm, fr, es, rf, sem = p[0], p[1], p[2], p[3], p[4], p[5], int(p[6])
    for i in prange(n):
        x = pts[i, 0]
        y = pts[i, 1]
        z = pts[i, 2]
        # plano do leque levemente ondulado
        zc = p[7] * math.sin(x * p[8] + 0.7) * (0.4 + 0.6 * (y / (by + Rm))) + p[7] * 0.6 * math.sin(y * p[8] * 0.7)
        dz = z - zc
        if abs(dz) > 0.25:
            out[i] = d[i]
            continue
        # contorno: setor lobado em volta da base
        rx = x - bx
        ry = y - by
        r = math.sqrt(rx * rx + ry * ry)
        ang = math.atan2(rx, ry)
        lob = Rm * (0.86 + 0.1 * math.cos(ang * 5.0 + 0.4) + 0.06 * perlin(ang * 2.0, 0.3, 0.0, sem + 3))
        fora = max(r - lob, abs(ang) - p[10] * (0.98 if r > 0 else 1.0), 0.32 - r)
        # coordenadas radiais: células alongadas ao longo dos raios
        cu = ang * r * fr
        cv = r * fr / es
        f1, f2, h = voronoi2(cu, cv, sem)
        e = (f2 - f1) * 0.5 / fr
        rr = rf * (1.0 - 0.35 * min(max(r / Rm, 0.0), 1.0))
        dn = math.sqrt(e * e + dz * dz) - rr
        # aro na borda
        dr = math.sqrt((r - lob) ** 2 + dz * dz) - rr * 1.25
        if abs(ang) > p[10]:
            dr = 1e3
        dn = max(dn, fora)
        dn = min(dn, dr)
        k = p[9]
        a = d[i]
        hh = max(k - abs(a - dn), 0.0) / k
        out[i] = min(a, dn) - hh * hh * k * 0.25
    return out


def relevo_leque(base, R, freq, esticar, r_fio, semente, onda_amp, onda_freq, k=0.012, ang_max=1.35):
    p = np.array([base[0], base[1], R, freq, esticar, r_fio, semente, onda_amp, onda_freq, k, ang_max], float)
    return lambda pts, d: _k_leque(pts, d, p)


@njit(parallel=True, fastmath=True, cache=True)
def _k_rugas(pts, d, p):
    """Rugas verticais (coluna de anêmona, tronco).
    p: cx, cz, n_rugas, amp, y0, y1, semente, poro_amp, poro_freq"""
    n = pts.shape[0]
    out = np.empty(n)
    for i in prange(n):
        x = pts[i, 0] - p[0]
        z = pts[i, 2] - p[1]
        y = pts[i, 1]
        a = math.atan2(z, x)
        w = perlin(x * 6.0, y * 3.0, z * 6.0, int(p[6])) * 1.2
        rug = abs(math.sin(a * p[2] * 0.5 + w + y * 2.0))
        m = _suave(p[4], p[4] + 0.06, y) * (1.0 - _suave(p[5] - 0.06, p[5], y))
        # vales em V estreitos entre dobras largas
        disp = p[3] * (1.0 - 2.0 * rug ** 0.35) * m
        if p[7] > 0.0:
            f1, f2, h = voronoi(pts[i, 0] * p[8], y * p[8], pts[i, 2] * p[8], int(p[6]) + 3)
            disp -= p[7] * (1.0 - _suave(0.0, 0.35, f1)) * m
        out[i] = d[i] + disp
    return out


def relevo_rugas(c, n, amp, y0, y1, semente=1, poro_amp=0.0, poro_freq=40.0):
    p = np.array([c[0], c[1], n, amp, y0, y1, semente, poro_amp, poro_freq], float)
    return lambda pts, d: _k_rugas(pts, d, p)


# =============================================================================
#  Malhador estendido: SDF do sdf.py + relevos próprios (numba)
# =============================================================================
def _campo_total(modelo, extra):
    """Função que avalia todos os campos (com relevos) em pontos (N, 3)."""
    def f(pts):
        pts = np.ascontiguousarray(pts, np.float64)
        d = sdf.avaliar_pontos(modelo, pts)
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


def malhar(modelo, bmin, bmax, passo, alvos, extra=None, suavizar=None, angulo_duro=None,
           banda=1.25, cores="ao_conv", verbose=True, sombra=None, eps_normal=None, metodo="dc", manter=()):
    """Como sdf.malhar, mas aplica relevos extra[campo] = (fn(pts, d) -> d, lim)
    na grade (só onde |d| < lim; lim None = em todo lugar). sombra: função
    extra de distância (N,3)->(N,) que também faz sombra na oclusão.
    metodo "dc": dual contouring (um vértice por célula, no ponto que melhor
    encaixa os planos tangentes: quinas e vincos ficam vivos); "mc": marching
    cubes (bisela toda aresta no tamanho da célula)."""
    import trimesh
    from skimage.measure import marching_cubes
    import pyfqmr
    extra = extra or {}
    bmin = np.array(bmin, float)
    bmax = np.array(bmax, float)
    n = np.ceil((bmax - bmin) / passo).astype(int) + 1
    arr = modelo.arrays()
    t0 = time.time()
    vol = sdf._grade(bmin, passo, int(n[0]), int(n[1]), int(n[2]), 4, float(banda), *arr, len(modelo.campos))
    for fi, nome in enumerate(modelo.campos):
        if nome in extra and nome in alvos:
            fn, lim = extra[nome]
            v = vol[fi]
            # em fatias de x: lim None (campo inteiro) numa grade grande
            # estouraria a memória com os índices de todos os voxels
            for x0 in range(0, v.shape[0], 16):
                fatia = v[x0:x0 + 16]
                idx = np.nonzero(np.ones(fatia.shape, bool) if lim is None else (np.abs(fatia) < lim))
                if len(idx[0]) == 0:
                    continue
                pts = bmin + (np.stack(idx, 1) + np.array([x0, 0, 0])) * passo
                fatia[idx] = fn(np.ascontiguousarray(pts), fatia[idx].astype(np.float64)).astype(np.float32)
    if verbose:
        print(f"  grade {n[0]}x{n[1]}x{n[2]} ({len(modelo.prims)} prims) em {time.time() - t0:.1f}s")
    campo = _campo_total(modelo, extra)
    suavizar = suavizar or {}
    angulo_duro = angulo_duro or {}
    malhas = {}
    for fi, nome in enumerate(modelo.campos):
        if nome not in alvos:
            continue
        v = vol[fi]
        if v.min() > 0 or v.max() < 0:
            continue
        v = np.pad(v, 1, constant_values=1.0)
        if metodo == "dc":
            from dc import dual_contouring
            eg = passo * 0.1

            def grad(pts, fi=fi):
                # gradiente exato do próprio campo (com relevos) nos cruzamentos
                g = np.zeros_like(pts)
                for e in range(3):
                    o = np.zeros(3)
                    o[e] = eg
                    g[:, e] = campo(pts + o)[:, fi] - campo(pts - o)[:, fi]
                return g
            verts, faces = dual_contouring(v, bmin - passo, passo, grad)
        else:
            verts, faces, _, _ = marching_cubes(v, 0.0, spacing=(passo, passo, passo), allow_degenerate=False)
            verts += bmin - passo
        m = trimesh.Trimesh(verts, faces, process=True)
        if m.volume < 0:
            m.invert()
        # o dual contouring já fica sobre a superfície real: suavizar arredondaria
        it = suavizar.get(nome, 0 if metodo == "dc" else 4)
        if it > 0:
            trimesh.smoothing.filter_taubin(m, lamb=0.5, nu=-0.53, iterations=it)
        alvo = alvos[nome]
        if len(m.faces) > alvo:
            s = pyfqmr.Simplify()
            s.setMesh(m.vertices, m.faces)
            s.simplify_mesh(target_count=alvo, aggressiveness=5, preserve_border=False, verbose=False)
            vv, ff, _ = s.getMesh()
            m = trimesh.Trimesh(vv, ff, process=True)
        # descarta lascas soltas minúsculas (sobras do relevo)
        partes = m.split(only_watertight=False) if nome not in manter else []
        if len(partes) > 1:
            maior = max(len(p.faces) for p in partes)
            m = trimesh.util.concatenate([p for p in partes if len(p.faces) >= max(24, maior * 0.004)])
        if len(m.faces) == 0:
            continue
        if nome in angulo_duro:
            m = trimesh.graph.smooth_shade(m, angle=math.radians(angulo_duro[nome]))
        else:
            # normais do gradiente do SDF, na escala da malha final (detalhe
            # menor que o triângulo só viraria manchas interpoladas)
            m.vertex_normals = _normais(campo, m.vertices, fi, eps_normal or passo * 0.6)
        _cores(campo, m, fi, cores, sombra)
        malhas[nome] = m
        if verbose:
            print(f"  {nome}: {len(m.faces)} tri")
    return malhas


def _normais(campo, v, fi, eps):
    g = np.zeros_like(v)
    for eixo in range(3):
        d = np.zeros(3)
        d[eixo] = eps
        g[:, eixo] = campo(v + d)[:, fi] - campo(v - d)[:, fi]
    n = np.linalg.norm(g, axis=1, keepdims=True)
    return g / np.maximum(n, 1e-12)


def _cores(campo, m, fi, modo="ao_conv", sombra=None, escala_ao=1.0):
    """Oclusão (amostrando o SDF ao longo da normal) e convexidade — mesma
    receita do sdf.py, mas com os relevos deste script."""
    import trimesh
    nrm = m.vertex_normals
    v = m.vertices
    ao = np.zeros(len(v))
    escala = 0.0
    # elipsoides e uniões suaves dão um campo com |grad| < 1 (distância
    # subestimada): normaliza pela inclinação local para não escurecer à toa
    eg = 0.02
    g = np.zeros_like(v)
    for e in range(3):
        o = np.zeros(3)
        o[e] = eg
        g[:, e] = campo(v + o)[:, fi] - campo(v - o)[:, fi]
    incl = np.clip(np.linalg.norm(g, axis=1) / (2 * eg), 0.35, 1.5)
    for i, h in enumerate([0.04, 0.12, 0.3, 0.6]):
        h = h * escala_ao
        p = v + nrm * h
        dm = campo(p).min(axis=1) / incl
        if sombra is not None:
            dm = np.minimum(dm, sombra(p))
        w = 1.0 / (1.6 ** i)
        ao += w * np.clip(h - dm, 0.0, h) / h
        escala += w
    ao = np.clip(1.0 - ao / escala * 1.5, 0.0, 1.0)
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


def alcance(modelo, campo, origem, direcao, tmax=3.0, n=600, ultimo=False):
    """Distância da origem até a superfície do campo ao longo de uma direção
    (origem dentro da forma). ultimo=True: última saída do raio (a casca
    mais externa, mesmo com vãos no caminho)."""
    fi = modelo.campos.index(campo)
    t = np.linspace(0, tmax, n)
    pts = np.asarray(origem, float)[None] + t[:, None] * unit(direcao)[None]
    d = sdf.avaliar_pontos(modelo, pts)[:, fi]
    if ultimo:
        dentro = np.nonzero(d <= 0)[0]
        return t[min(dentro[-1] + 1, n - 1)] if len(dentro) else 0.0
    fora = np.nonzero(d > 0)[0]
    return t[fora[0]] if len(fora) else tmax


def _planos_casca(pontos, juntar_graus):
    """Planos da casca convexa; faces quase paralelas viram uma só (muitas
    faces coplanares somariam encolhimento na interseção suave)."""
    from scipy.spatial import ConvexHull
    h = ConvexHull(pontos)
    eqs = sorted(h.equations, key=lambda e: e[3])  # as mais distantes primeiro
    lim = math.cos(math.radians(juntar_graus))
    planos = []
    for eq in eqs:
        n = eq[:3]
        if any(np.dot(n, q[0]) > lim for q in planos):
            continue
        planos.append((n, -eq[3]))
    return planos


def _poliedro_cru(m, campo, planos, c, raio, k, k_unir):
    m.esfera(campo, c, raio, op=TEMP_INICIO)
    for n, t in planos:
        m.plano(campo, n, n * t, k=k, op=TEMP_INTERSECTAR)
    m.gravar(campo, k_unir)


def poliedro(m, campo, pontos, k=0.05, k_unir=0.0, juntar_graus=14):
    """Poliedro convexo (casca convexa dos pontos) como interseção suave de
    planos: a base angulosa de uma pedra de verdade. A interseção suave
    encolhe a forma; o tamanho é corrigido medindo raios com e sem k."""
    pontos = np.asarray(pontos, float)
    c = pontos.mean(axis=0)
    raio = np.linalg.norm(pontos - c, axis=1).max()
    escala = 1.0
    if k > 0:
        dirs = [unit(d) for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1),
                                  (1, 1, 1), (-1, 1, 1), (1, -1, 1), (1, 1, -1), (-1, -1, 1), (-1, 1, -1), (1, -1, -1), (-1, -1, -1))]
        for _ in range(2):
            p2 = c + (pontos - c) * escala
            pl = _planos_casca(p2, juntar_graus)
            a = Modelo([campo])
            _poliedro_cru(a, campo, pl, c, raio * escala * 1.05, k, 0.0)
            b = Modelo([campo])
            _poliedro_cru(b, campo, _planos_casca(pontos, juntar_graus), c, raio * 1.05, 0.0, 0.0)
            ra = np.mean([alcance(a, campo, c, d, raio * 2.5) for d in dirs])
            rb = np.mean([alcance(b, campo, c, d, raio * 2.5) for d in dirs])
            escala *= rb / max(ra, 1e-6)
    p2 = c + (pontos - c) * escala
    _poliedro_cru(m, campo, _planos_casca(p2, juntar_graus), c, raio * escala * 1.05, k, k_unir)
    return m


def nuvem(n, raios, rng, centro=(0, 0, 0), achatar_base=None):
    """Pontos aleatórios na superfície de um elipsoide (para o poliedro)."""
    v = rng.normal(size=(n, 3))
    v /= np.linalg.norm(v, axis=1, keepdims=True)
    v *= np.asarray(raios) * rng.uniform(0.85, 1.05, size=(n, 1))
    if achatar_base is not None:
        v[:, 1] = np.maximum(v[:, 1], achatar_base)
    return v + np.asarray(centro)


def gradiente(modelo, campo, p, eps=0.01):
    fi = modelo.campos.index(campo)
    p = np.asarray(p, float)
    off = np.eye(3) * eps
    pts = np.concatenate([p[None] + off, p[None] - off])
    d = sdf.avaliar_pontos(modelo, pts)[:, fi]
    return unit(d[:3] - d[3:])


def girar_aleatorio(v, graus, rng):
    """Inclina o vetor v por até 'graus' numa direção aleatória."""
    v = unit(v)
    t = unit(np.cross(v, rng.normal(size=3)))
    a = math.radians(graus) * rng.uniform(0.3, 1.0)
    return unit(v * math.cos(a) + t * math.sin(a))


def lascar(m, campo, centro, n, prof, larg, rng, k=0.02, y_min=-0.3, inclinar=30, tmax=3.0, dirs=None):
    """Lascas locais: blocos finos orientados pela normal arrancam lâminas da
    superfície, deixando faces planas com degrau na borda (cicatriz de lasca)."""
    for i in range(n):
        if dirs is not None:
            d = unit(dirs[i % len(dirs)])
        else:
            d = rng.normal(size=3)
            d[1] = max(d[1], y_min)
            d = unit(d)
        t = alcance(m, campo, centro, d, tmax)
        s = np.asarray(centro, float) + d * t
        nrm = girar_aleatorio(gradiente(m, campo, s), inclinar, rng)
        w = larg * rng.uniform(0.6, 1.4)
        h = max(larg, 0.2)
        rot = base_y(nrm, rng.normal(size=3))
        pr = prof * rng.uniform(0.6, 1.4)
        m.caixa(campo, s + nrm * (h - pr), (w, h, w * rng.uniform(0.45, 1.0)), arred=min(0.02, w * 0.05), k=k, rot=rot, op=SUBTRAIR)


def lascar_plano(m, campo, centro, n, prof, rng, y_min=-0.3, inclinar=25, tmax=1.3, res=36):
    """Lascas por plano: cada lasca corta uma calota da superfície com um
    plano seco (k=0), deixando uma face nova e quinas vivas — como pedra
    partida a martelo, sem os buracos quadrados das lascas por caixa.
    O plano é posto pelo ponto mais saliente da forma na direção da normal
    (amostrado numa grade grossa), então a calota tem ~prof de espessura."""
    fi = m.campos.index(campo)
    g = np.linspace(-tmax, tmax, res)
    gx, gy, gz = np.meshgrid(g, g, g, indexing="ij")
    pts = np.stack([gx.ravel(), gy.ravel(), gz.ravel()], 1) + np.asarray(centro, float)
    for i in range(n):
        d = rng.normal(size=3)
        d[1] = max(d[1], y_min)
        nrm = girar_aleatorio(unit(d), inclinar, rng)
        dentro = pts[sdf.avaliar_pontos(m, pts)[:, fi] < 0]
        if len(dentro) == 0:
            return
        h = float((dentro @ nrm).max()) + (tmax * 2 / (res - 1)) * 0.5
        pr = prof * rng.uniform(0.5, 1.5)
        m.plano(campo, nrm, nrm * (h - pr), k=0.0, op=INTERSECTAR)


# =============================================================================
#  ROCHAS (raio ~1, y de -0.75 a ~0.85)
# =============================================================================
def rocha(i):
    m = Modelo(["rocha"])
    R = "rocha"
    rng = np.random.default_rng(100 + i)
    if i == 0:
        # matacão de granito: bloco poliédrico de quinas gastas mas ainda
        # vivas, um bloco menor colado, calotas lascadas e cascas de
        # esfoliação (estratos radiais) com degrau seco
        poliedro(m, R, nuvem(24, (0.95, 0.76, 0.86), rng, (0, -0.02, 0)), k=0.04)
        poliedro(m, R, nuvem(12, (0.42, 0.36, 0.4), np.random.default_rng(7), (0.42, 0.3, -0.3)), k=0.02, k_unir=0.02)
        m.ruido(R, (0, 0, 0), 0.05, 1.2, oitavas=2, semente=4, cristas=0.3, raio_bbox=3)
        lascar_plano(m, R, (0, 0.0, 0), 7, 0.07, rng, y_min=0.0, inclinar=20)
        rel = relevo_rocha(amp=0.016, freq=2.4, oit=3, sem=5, torcer=0.6, crista=0.012, crista_freq=1.8,
                           faceta=0.022, faceta_freq=2.4,
                           fenda=0.12, fenda_larg=0.026, fenda_freq=0.85, fenda_sumir=0.2,
                           estr=0.026, estr_freq=3.2, estr_ix=0.35, estr_iz=0.2, estr_ondular=0.6, estr_junta=0.04)
    elif i == 1:
        # laje sedimentar chata e inclinada, camadas finas bem marcadas
        m.caixa(R, (0, -0.38, 0), (0.98, 0.3, 0.8), arred=0.04, rot=rot_euler(x=6, z=-8, y=15))
        m.caixa(R, (-0.3, -0.2, 0.1), (0.7, 0.24, 0.52), arred=0.03, k=0.0, rot=rot_euler(z=-8, y=-10))
        m.caixa(R, (0.42, -0.06, -0.22), (0.45, 0.2, 0.4), arred=0.03, k=0.0, rot=rot_euler(y=-25, z=10))
        m.ruido(R, (0, 0, 0), 0.05, 1.2, oitavas=3, semente=9, cristas=0.2, raio_bbox=3)
        lascar_plano(m, R, (0, -0.3, 0), 9, 0.08, rng, y_min=-0.1, inclinar=30)
        rel = relevo_rocha(amp=0.014, freq=2.8, oit=3, sem=12, torcer=0.5, faceta=0.018, faceta_freq=3.0,
                           fenda=0.07, fenda_larg=0.026, fenda_freq=1.2, fenda_sumir=0.0,
                           estr=0.035, estr_freq=9.0, estr_ix=0.12, estr_iz=-0.08, estr_ondular=0.12, estr_junta=0.05)
    elif i == 2:
        # bloco anguloso (basalto partido): poucas faces grandes, quinas
        # lascadas, placas inclinadas e fendas
        poliedro(m, R, nuvem(13, (1.1, 1.02, 1.05), rng, (0, 0.04, 0)), k=0.008)
        m.ruido(R, (0, 0, 0), 0.03, 1.0, oitavas=2, semente=21, raio_bbox=3)
        lascar_plano(m, R, (0, 0.0, 0), 7, 0.08, rng, inclinar=25)
        rel = relevo_rocha(amp=0.014, freq=2.6, oit=3, sem=22, torcer=0.4,
                           faceta=0.035, faceta_freq=2.2,
                           fenda=0.07, fenda_larg=0.03, fenda_freq=0.9, fenda_sumir=0.25)
    else:
        # rocha alta e inclinada (coluna partida): faces de junta verticais,
        # bloco de topo deslocado, fendas verticais e camadas
        poliedro(m, R, nuvem(16, (0.58, 0.72, 0.52), rng, (0.04, -0.1, 0)), k=0.02)
        poliedro(m, R, nuvem(12, (0.42, 0.42, 0.38), rng, (-0.06, 0.42, -0.04)), k=0.015, k_unir=0.03)
        m.ruido(R, (0, 0, 0), 0.05, 1.4, oitavas=3, semente=31, cristas=0.4, erosao=-0.5, raio_bbox=3)
        lascar_plano(m, R, (0, 0, 0), 7, 0.06, rng, inclinar=20)
        rel = relevo_rocha(amp=0.014, freq=2.6, oit=3, sem=32, torcer=0.5, faceta=0.022, faceta_freq=2.8,
                           fenda=0.1, fenda_larg=0.03, fenda_freq=1.3, fenda_esticar=3.5, fenda_sumir=0.0,
                           estr=0.022, estr_freq=3.4, estr_ix=0.15, estr_ondular=0.5, estr_junta=0.04)
    # base plana (assenta no chão)
    m.plano(R, (0, -1, 0), (0, -0.75, 0), k=0.0, op=INTERSECTAR)
    passo = 0.011 * FATOR
    return dict(modelo=m, bmin=(-1.15, -0.85, -1.15), bmax=(1.15, 1.1, 1.15), passo=passo,
                alvos={"rocha": tri(4950)}, extra={"rocha": (rel, 0.35)}, banda=3.0, angulo_duro={"rocha": 40})


# =============================================================================
#  PILARES (agulhas de rocha: base em y=0, altura 60)
# =============================================================================
AFIAR_K = 0.25   # fração do k original dos planos de cada bloco
AFIAR_U = 0.35   # fração do k original da fusão entre blocos


def bloco(m, campo, centro, raios, rng, giro=None, n=13, k=0.3, k_unir=1.0, camadas=True):
    """Bloco de rocha anguloso (casca convexa de pontos num elipsoide).
    camadas: pontos extras no topo e na base = faces de acamamento planas."""
    R = rot_euler(y=rng.uniform(0, 360) if giro is None else giro)
    pts = nuvem(n, raios, rng)
    if camadas:
        a = rng.uniform(0, math.tau, 8)
        rr = rng.uniform(0.35, 0.75, 8)
        hz = np.stack([np.cos(a) * rr * raios[0], np.r_[np.full(4, raios[1]), np.full(4, -raios[1])] * rng.uniform(0.93, 1.0, 8),
                       np.sin(a) * rr * raios[2]], 1)
        pts = np.concatenate([pts, hz])
    pts = pts @ R.T + np.asarray(centro, float)
    # arestas secas: o k dos planos e o da fusão entre blocos são reduzidos
    # (juntas entre blocos ficam marcadas, sem o aspecto de massa inflada)
    poliedro(m, campo, pts, k=k * AFIAR_K, k_unir=k_unir * AFIAR_U)


def pilha(m, campo, espinha, raio_y, rng, passo_y=4.5, y0=0.0, y1=60.0, achatar=1.0, larg_z=1.0, k=0.35, k_unir=1.1, extra_r=None):
    """Torre de blocos empilhados ao longo de uma espinha (y -> (x, z)), sobre
    um núcleo contínuo (a torre nunca se parte em pedaços soltos)."""
    ys = np.linspace(y0, y1, 9)
    nucleo = [(espinha(yy)[0], yy, espinha(yy)[1]) for yy in ys]
    m.tubo(campo, nucleo, [raio_y(yy) * 0.72 for yy in ys], k=k_unir * AFIAR_U)
    y = y0
    j = 0
    while y <= y1:
        x, z = espinha(y)
        r = raio_y(y)
        if extra_r is not None:
            r *= extra_r(j)
        r *= rng.uniform(0.88, 1.12)
        off = rng.normal(size=2) * r * 0.08
        hy = passo_y * rng.uniform(0.6, 0.72) * achatar
        bloco(m, campo, (x + off[0], y, z + off[1]), (r, hy, r * larg_z * rng.uniform(0.85, 1.1)), rng, k=k, k_unir=k_unir)
        y += passo_y * rng.uniform(0.85, 1.15)
        j += 1


def pilar(i):
    m = Modelo(["rocha"])
    R = "rocha"
    rng = np.random.default_rng(200 + i)
    if i == 0:
        ctrl = [(0, 0, 0), (0.6, 15, 0.3), (1.6, 30, -0.4), (1.2, 45, -1.4), (0.2, 60, -1.8)]
    else:
        ctrl = [(0, 0, 0), (-0.8, 15, 0.5), (-0.6, 30, 1.6), (0.7, 45, 2.3), (2.0, 60, 2.0)]
    curva = np.array(catmull(ctrl, 200))

    def espinha(y):
        return np.interp(y, curva[:, 1], curva[:, 0]), np.interp(y, curva[:, 1], curva[:, 2])

    def raio_y(y):
        return 6.0 - 3.0 * (min(max(y, 0), 60) / 60.0) ** 0.85

    # alternância de blocos largos e estreitos: saliências e beirais
    padrao = [1.2, 1.0, 0.82, 1.18, 0.86, 1.08, 1.25, 0.8, 1.0, 1.15, 0.84, 1.1, 1.0, 0.9, 1.0]
    pilha(m, R, espinha, raio_y, rng, passo_y=4.6, y0=2.0, y1=55.5, extra_r=lambda j: padrao[j % len(padrao)])
    # topo: bloco menor e duas pontas
    x, z = espinha(58)
    bloco(m, R, (x, 57.2, z), (2.8, 2.6, 2.5), rng, k=0.3, k_unir=0.9)
    if i == 0:
        bloco(m, R, (x + 0.8, 59.6, z - 0.4), (1.4, 1.6, 1.2), rng, k=0.2, k_unir=0.6)
    else:
        bloco(m, R, (x - 1.0, 59.4, z + 0.6), (1.3, 1.8, 1.1), rng, k=0.2, k_unir=0.6)
        bloco(m, R, (x + 1.4, 58.6, z - 0.5), (1.0, 1.4, 0.9), rng, k=0.2, k_unir=0.5)
    # pé alargado e cascalho em volta
    bloco(m, R, (0, 0.6, 0), (7.4, 2.2, 7.0), rng, k=0.4, k_unir=1.6)
    for a in rng.uniform(0, 360, 6):
        rr = rng.uniform(1.0, 2.0)
        d = 6.6 + rng.uniform(0, 1.5)
        bloco(m, R, (d * math.cos(math.radians(a)), rr * 0.3, d * math.sin(math.radians(a))), (rr, rr * 0.75, rr * 0.9), rng, k=0.15, k_unir=0.5)
    # beirais: camadas duras que avançam para um lado
    for yy in ((15.5, 28.5, 42.0) if i == 0 else (11.0, 24.0, 37.5, 49.0)):
        x, z = espinha(yy)
        a = rng.uniform(0, math.tau)
        r = raio_y(yy)
        c = (x + math.cos(a) * r * 0.45, yy, z + math.sin(a) * r * 0.45)
        bloco(m, R, c, (r * 1.05, 1.4, r * 0.85), rng, giro=-math.degrees(a), n=12, k=0.2, k_unir=0.3)
    # entalhes de erosão (recuos que deixam o bloco de cima em balanço)
    for yy in ((7.0, 22.0, 36.0) if i == 0 else (5.5, 19.0, 31.5, 46.0)):
        x, z = espinha(yy)
        r = raio_y(yy)
        for a in rng.uniform(0, math.tau, 3):
            m.elipsoide(R, (x + math.cos(a) * r * 0.95, yy, z + math.sin(a) * r * 0.95), (r * 0.6, 1.1, r * 0.6), k=0.12, op=SUBTRAIR)
    # buracos: túnel atravessando e cavernas
    if i == 0:
        pts = [(-9, 8.0, 1.0), (-3, 9.0, 0.3), (2, 8.4, -0.4), (9, 9.4, -0.8)]
        m.tubo(R, pts, [2.6, 2.1, 2.3, 2.8], k=0.25, op=SUBTRAIR)
        m.elipsoide(R, (0.5, 8.6, 0), (2.4, 3.2, 2.2), k=0.2, op=SUBTRAIR)
        cav = [(33, 0.0, 1.6), (47, 2.2, 1.1)]
    else:
        x, z = espinha(34)
        pts = [(x - 0.5, 33.0, z - 7), (x, 34.0, z - 2), (x + 0.3, 33.6, z + 2), (x + 0.8, 34.6, z + 7)]
        m.tubo(R, pts, [1.8, 1.4, 1.5, 1.9], k=0.2, op=SUBTRAIR)
        cav = [(9, 1.0, 2.0), (22, 3.6, 1.4), (44, 5.0, 1.0)]
    for yy, a, rr in cav:
        x, z = espinha(yy)
        r = raio_y(yy)
        m.elipsoide(R, (x + math.cos(a) * r, yy, z + math.sin(a) * r), (rr * 1.3, rr, rr * 1.2), k=0.15, op=SUBTRAIR)
    # o ruído grande vem depois dos cortes: túneis e entalhes também ficam ásperos
    m.ruido(R, (0, 0, 0), 0.4, 0.11, oitavas=3, semente=210 + i, cristas=0.4, raio_bbox=200)
    m.plano(R, (0, -1, 0), (0, 0, 0), op=INTERSECTAR)
    rel = relevo_rocha(amp=0.3, freq=0.28, oit=4, sem=220 + i, torcer=0.7, crista=0.22, crista_freq=0.18,
                       faceta=0.4, faceta_freq=0.17,
                       fenda=0.55, fenda_larg=0.35, fenda_freq=0.13, fenda_esticar=4.5, fenda_sumir=0.15,
                       estr=0.36, estr_freq=0.5, estr_ix=0.06, estr_iz=0.03, estr_ondular=0.3, estr_junta=0.035,
                       poro=0.35, poro_freq=0.45)
    passo = 0.2 * FATOR
    return dict(modelo=m, bmin=(-11, -0.3, -11), bmax=(11, 62.5, 11), passo=passo,
                alvos={"rocha": tri(29500)}, extra={"rocha": (rel, 2.6)}, banda=2.8, angulo_duro={"rocha": 40})


# =============================================================================
#  ARCO natural (pernas em x=±20, pés em y=0, vão até y≈30, topo ≈36)
# =============================================================================
def arco():
    m = Modelo(["rocha"])
    R = "rocha"
    rng = np.random.default_rng(300)
    for s_ in (-1, 1):
        def esp(y, s_=s_):
            t = min(max(y / 30.0, 0), 1)
            return s_ * (20.5 - 3.2 * t * t), 0.6 * math.sin(t * 2.0 + s_)

        def ry(y):
            t = min(max(y / 30.0, 0), 1)
            return 6.6 - 1.6 * t

        pilha(m, R, esp, ry, rng, passo_y=5.6, y0=2.0, y1=27.0, larg_z=0.86, k=0.4, k_unir=1.3,
              extra_r=lambda j: (1.12, 0.9, 1.06, 0.86, 1.1, 1.0, 0.92)[j % 7])
        # pé largo e cascalho
        bloco(m, R, (s_ * 20.5, 0.8, 0), (8.0, 2.4, 6.6), rng, k=0.4, k_unir=1.6)
        for a in rng.uniform(0, 360, 4):
            rr = rng.uniform(1.0, 1.9)
            d = 7.2 + rng.uniform(0, 1.4)
            bloco(m, R, (s_ * 20.5 + d * math.cos(math.radians(a)), rr * 0.3, d * math.sin(math.radians(a)) * 0.9), (rr, rr * 0.7, rr), rng, k=0.15, k_unir=0.5)
    # vão: blocos ao longo de um arco abatido
    arc = catmull([(-18.5, 27.5, 0.4), (-12, 31.5, -0.3), (-5, 33.2, 0.2), (2, 33.4, -0.2), (9, 32.8, 0.4), (14, 31.0, 0.0), (18.5, 27.8, -0.4)], 13)
    for j, c in enumerate(arc):
        t = abs(j / (len(arc) - 1) - 0.5) * 2
        hy = 3.0 + 1.8 * t * t
        bloco(m, R, c, (3.6, hy, 5.7 * rng.uniform(0.92, 1.05)), rng, giro=rng.uniform(-12, 12), k=0.35, k_unir=1.2)
    # blocos soltos por cima (crista irregular)
    for x in (-13, -6, 1, 7.5, 13.5):
        bloco(m, R, (x + rng.uniform(-1, 1), 35.0, rng.uniform(-2.5, 2.5)), (rng.uniform(2.0, 3.2), 1.3, rng.uniform(2.0, 3.5)), rng, k=0.25, k_unir=0.8)
    # beiral numa das pernas e camadas salientes no vão
    bloco(m, R, (-23.0, 14.0, -1.0), (6.6, 1.4, 5.6), rng, k=0.2, k_unir=0.4)
    bloco(m, R, (22.0, 19.5, 1.5), (5.6, 1.3, 5.0), rng, k=0.2, k_unir=0.4)
    # abertura do arco: o mar escavou um elipsoide entre as pernas
    m.elipsoide(R, (0, 0, 0), (14.6, 30.2, 40.0), k=0.6, op=SUBTRAIR)
    # janelas e entalhes
    m.tubo(R, [(-21, 9.0, -9), (-20.4, 10.0, 0), (-21.4, 9.5, 9)], [1.9, 1.3, 1.8], k=0.2, op=SUBTRAIR)
    for x, y, z, r in ((22.8, 5.5, -5.5, 1.8), (-17.5, 22.0, 5.5, 1.5), (4.0, 31.0, -5.8, 1.6), (-8.0, 33.0, 5.8, 1.4)):
        m.elipsoide(R, (x, y, z), (r * 1.4, r, r * 1.2), k=0.2, op=SUBTRAIR)
    m.ruido(R, (0, 0, 0), 0.45, 0.09, oitavas=3, semente=303, cristas=0.4, raio_bbox=200)
    m.plano(R, (0, -1, 0), (0, 0, 0), op=INTERSECTAR)
    rel = relevo_rocha(amp=0.3, freq=0.26, oit=4, sem=310, torcer=0.7, crista=0.22, crista_freq=0.17,
                       faceta=0.4, faceta_freq=0.16,
                       fenda=0.55, fenda_larg=0.38, fenda_freq=0.12, fenda_esticar=3.5, fenda_sumir=0.15,
                       estr=0.36, estr_freq=0.48, estr_ix=0.03, estr_iz=0.05, estr_ondular=0.3, estr_junta=0.035,
                       poro=0.35, poro_freq=0.45)
    passo = 0.25 * FATOR
    return dict(modelo=m, bmin=(-30, -0.3, -9.5), bmax=(30, 39, 9.5), passo=passo,
                alvos={"rocha": tri(39500)}, extra={"rocha": (rel, 2.6)}, banda=2.4, angulo_duro={"rocha": 40})


# =============================================================================
#  CORAIS RAMIFICADOS (base em y=0, altura ~3)
# =============================================================================
CIMA = np.array([0, 1.0, 0])


def girar_em(v, eixo, graus):
    """Rotação de Rodrigues de v em volta de eixo."""
    v = np.asarray(v, float)
    k = unit(eixo)
    a = math.radians(graus)
    return v * math.cos(a) + np.cross(k, v) * math.sin(a) + k * np.dot(k, v) * (1 - math.cos(a))


def perpendicular(d, rng):
    return unit(np.cross(d, rng.normal(size=3)))


class Arvore:
    """Coleta galhos (cadeias de pontos + raios; achatados ou redondos) antes
    de esculpir, para poder escalar o coral inteiro até a altura desejada."""

    def __init__(self):
        self.galhos = []

    def add(self, pts, raios, largura=None):
        self.galhos.append((np.array(pts, float), np.array(raios, float), None if largura is None else np.array(largura, float)))

    def limites(self):
        lo = np.min([g[0].min(axis=0) - g[1].max() for g in self.galhos], axis=0)
        hi = np.max([g[0].max(axis=0) + max(g[1].max(), 0 if g[2] is None else g[2].max()) for g in self.galhos], axis=0)
        return lo, hi

    def esculpir(self, m, campo, escala=1.0, k=0.03, k_ramo=0.04):
        for pts, raios, larg in self.galhos:
            pts = pts * escala
            raios = raios * escala
            if larg is None:
                m.tubo(campo, [tuple(p) for p in pts], list(raios), k=k_ramo * escala, k_interno=k * escala)
            else:
                # galho achatado (chifre-de-alce): elipsoides orientados em cadeia
                larg = larg * escala
                for a, b, r0, r1, w0, w1 in zip(pts[:-1], pts[1:], raios[:-1], raios[1:], larg[:-1], larg[1:]):
                    ax = unit(b - a)
                    wd = np.cross(ax, CIMA)
                    wd = unit(wd) if np.linalg.norm(wd) > 1e-3 else unit(np.cross(ax, (1, 0, 0)))
                    td = np.cross(ax, wd)
                    rot = np.stack([wd, td, ax], axis=1)
                    L = np.linalg.norm(b - a)
                    w = (w0 + w1) * 0.5
                    t = (r0 + r1) * 0.5
                    m.caixa(campo, (a + b) * 0.5, (w, t, L * 0.5 + w * 0.35), arred=t * 0.85, rot=rot, k=k_ramo * escala)


def _galho(arv, p, d, L, r, nivel, rng, cfg, achatado=None):
    n = cfg.get("seg", 4)
    pts = [np.array(p, float)]
    raios = [r]
    larg = None if achatado is None else [achatado]
    dd = unit(d)
    for k in range(n):
        dd = unit(dd + rng.normal(size=3) * cfg["curva"] + CIMA * cfg["subir"])
        pts.append(pts[-1] + dd * L / n)
        raios.append(r * (1 - cfg["afinar"] * (k + 1) / n))
        if larg is not None:
            larg.append(achatado * (1 - cfg["afinar_larg"] * (k + 1) / n))
    arv.add(pts, raios, larg)
    if nivel <= 0:
        return
    nf = 3 if rng.random() < cfg.get("p3", 0.2) else 2
    eixo = perpendicular(dd, rng)
    if achatado is not None:
        # leque no plano do galho chato
        eixo = unit(np.cross(dd, unit(np.cross(dd, CIMA)) if abs(dd[1]) < 0.98 else (1, 0, 0)))
    for j in range(nf):
        if nf == 2:
            ang = (1 if j == 0 else -1) * rng.uniform(*cfg["abrir"])
            nd = girar_em(dd, eixo, ang)
        else:
            nd = girar_em(girar_em(dd, eixo, rng.uniform(*cfg["abrir"])), dd, 120 * j + rng.uniform(-20, 20))
        _galho(arv, pts[-1], nd, L * cfg["encurtar"] * rng.uniform(0.85, 1.15), raios[-1] * cfg["afinar_filho"], nivel - 1, rng, cfg,
               None if achatado is None else larg[-1] * cfg["afinar_filho_larg"])
    # galho lateral no meio
    if nivel >= 2 and rng.random() < cfg.get("p_lateral", 0.5):
        idx = rng.integers(1, n - 1)
        nd = girar_em(dd, perpendicular(dd, rng), rng.uniform(40, 65))
        _galho(arv, pts[idx], nd, L * 0.6, raios[idx] * 0.75, nivel - 2, rng, cfg,
               None if achatado is None else larg[idx] * 0.6)


def coral_ramo(i):
    m = Modelo(["coral"])
    C = "coral"
    rng = np.random.default_rng(400 + i)
    arv = Arvore()
    if i == 0:
        # chifre-de-veado (Acropora cervicornis): galhos cilíndricos abertos
        cfg = dict(curva=0.09, subir=0.05, afinar=0.22, afinar_filho=0.84, encurtar=0.74, abrir=(22, 38), p3=0.15, p_lateral=0.7)
        for a in np.linspace(0, 360, 7, endpoint=False) + rng.uniform(-20, 20, 7):
            incl = rng.uniform(18, 42)
            d = girar_em(CIMA, (math.cos(math.radians(a)), 0, math.sin(math.radians(a))), incl)
            _galho(arv, (0, 0.05, 0), d, rng.uniform(0.85, 1.1), 0.085, 3, rng, cfg)
        alvo_h = 3.0
        base_r = 0.32
    elif i == 1:
        # chifre-de-alce (Acropora palmata): tronco grosso e galhos chatos
        # que se abrem em dedos
        # placas largas quase horizontais que sobem nas pontas e se abrem em
        # dedos afinando (galhada de alce)
        cfg = dict(curva=0.04, subir=0.07, afinar=0.18, afinar_filho=0.85, encurtar=0.72, abrir=(16, 26), p3=0.6, p_lateral=0.0,
                   afinar_larg=0.3, afinar_filho_larg=0.62, seg=4)
        arv.add([(0, 0, 0), (0.02, 0.35, 0.0), (0.0, 0.7, 0.03), (0.03, 1.0, 0.0)], [0.2, 0.17, 0.15, 0.13])
        for j, a in enumerate(np.linspace(0, 360, 5, endpoint=False) + rng.uniform(-15, 15, 5)):
            incl = rng.uniform(58, 72)
            d = girar_em(CIMA, (math.cos(math.radians(a)), 0, math.sin(math.radians(a))), incl)
            y0 = (0.55, 0.85, 0.7, 1.0, 0.6)[j]
            _galho(arv, (0, y0, 0), d, rng.uniform(1.0, 1.2), 0.06, 2, rng, cfg, achatado=0.42)
        alvo_h = 2.2
        base_r = 0.4
    else:
        # arbusto em vaso: muitos galhos curtos e densos abrindo para cima
        cfg = dict(curva=0.1, subir=0.12, afinar=0.2, afinar_filho=0.8, encurtar=0.7, abrir=(24, 40), p3=0.45, p_lateral=0.5, seg=3)
        arv.add([(0, 0, 0), (0.0, 0.12, 0.02), (0.02, 0.24, 0.0)], [0.17, 0.15, 0.14])
        for a in np.linspace(0, 360, 7, endpoint=False) + rng.uniform(-20, 20, 7):
            d = girar_em(CIMA, (math.cos(math.radians(a)), 0, math.sin(math.radians(a))), rng.uniform(28, 50))
            _galho(arv, (0, 0.22, 0), d, rng.uniform(0.7, 0.85), 0.075, 3, rng, cfg)
        alvo_h = 3.0
        base_r = 0.35
    lo, hi = arv.limites()
    # altura alvo, mas sem deixar a copa passar de ~1.9 m de raio
    esc = min(alvo_h / hi[1], 1.9 / max(np.abs(lo[[0, 2]]).max(), np.abs(hi[[0, 2]]).max()))
    alvo_h = hi[1] * esc
    arv.esculpir(m, C, esc, k=0.012, k_ramo=0.025)
    # base incrustante achatada
    m.elipsoide(C, (0, 0.04, 0), (base_r, 0.12, base_r * 0.9), k=0.08)
    m.plano(C, (0, -1, 0), (0, 0, 0), op=INTERSECTAR)
    lo, hi = lo * esc, hi * esc
    rel = relevo_polipos(0.013, 24.0, semente=410 + i, furo=1.2, ruido_amp=0.004, ruido_freq=5.0)
    return dict(modelo=m, bmin=(min(lo[0], -base_r) - 0.08, -0.05, min(lo[2], -base_r) - 0.08), bmax=(max(hi[0], base_r) + 0.08, alvo_h + 0.08, max(hi[2], base_r) + 0.08),
                passo=0.0095 * FATOR, alvos={"coral": tri(4950)}, extra={"coral": (rel, 0.04)},
                banda=2.0, cores="cinza", eps_normal=0.007, suavizar={"coral": 1})


# =============================================================================
#  CORAL-CÉREBRO (domo raio ~1.5, base plana em y=0)
# =============================================================================
def coral_cerebro():
    m = Modelo(["coral"])
    C = "coral"
    m.elipsoide(C, (0, -0.12, 0), (1.5, 1.15, 1.42))
    m.elipsoide(C, (0.45, 0.0, -0.35), (1.0, 0.95, 0.95), k=0.45)
    m.elipsoide(C, (-0.55, -0.1, 0.45), (0.85, 0.8, 0.8), k=0.45)
    m.ruido(C, (0, 0, 0), 0.05, 1.1, oitavas=2, semente=51, raio_bbox=4)
    # pé um pouco recolhido (o domo "debruça" sobre a base)
    m.toro(C, (0, 0.02, 0), 1.52, 0.14, k=0.12, op=SUBTRAIR)
    m.plano(C, (0, -1, 0), (0, 0, 0), k=0.04, op=INTERSECTAR)
    rel = relevo_cerebro((0, 0, 0), 1.8, 2.2, 4.3, 0.08, semente=52, y_sumir=(0.04, 0.2))
    return dict(modelo=m, bmin=(-1.75, -0.05, -1.75), bmax=(1.75, 1.25, 1.75), passo=0.0085 * FATOR,
                alvos={"coral": tri(5950)}, extra={"coral": (rel, 0.12)}, banda=2.0, cores="cinza", eps_normal=0.009,
                suavizar={"coral": 1})


# =============================================================================
#  CORAL-LEQUE (gorgônia: treliça plana num tronco curto, altura ~3)
# =============================================================================
def coral_leque():
    """Tronco e galhos-mestre esculpidos (SDF) + treliça fina de fios como
    malha direta: o grafo de Voronoi 2D vira prismas finos que nunca se
    partem na redução de polígonos."""
    import trimesh
    from scipy.spatial import Voronoi
    m = Modelo(["coral"])
    C = "coral"
    rng = np.random.default_rng(460)
    onda_amp, onda_freq = 0.06, 2.2
    base = np.array([0.0, 0.38])
    R = 2.5
    ang_max = 1.3

    def zc(x, y):
        return onda_amp * math.sin(x * onda_freq + 0.7) * (0.4 + 0.6 * (y / (base[1] + R))) + onda_amp * 0.6 * math.sin(y * onda_freq * 0.7)

    def no_plano(x, y):
        return (x, y, zc(x, y))

    def contorno(th):
        return R * (0.86 + 0.1 * math.cos(th * 5.0 + 0.4) + 0.05 * math.sin(th * 3.0 + 1.1))

    def dentro(x, y):
        rx, ry = x - base[0], y - base[1]
        r = math.hypot(rx, ry)
        th = math.atan2(rx, ry)
        return 0.3 < r < contorno(th) and abs(th) < ang_max

    # disco de fixação e tronco
    m.elipsoide(C, (0, 0.03, 0), (0.16, 0.07, 0.12), k=0.02)
    m.tubo(C, [no_plano(0, 0.0), no_plano(0.01, 0.2), no_plano(0.0, base[1])], [0.05, 0.042, 0.036], k=0.03)

    def galho_leque(x, y, ang, L, r, nivel):
        pts = [(x, y)]
        a = ang
        n = 5
        for k in range(n):
            a += rng.normal() * 0.05
            x += math.sin(a) * L / n
            y += math.cos(a) * L / n
            pts.append((x, y))
        rr = [r * (1 - 0.35 * k / n) for k in range(n + 1)]
        m.tubo(C, [no_plano(px, py) for px, py in pts], rr, k=0.02, k_interno=0.01)
        if nivel > 0:
            for sgn in (-1, 1):
                na = a + sgn * rng.uniform(0.25, 0.42)
                th = math.atan2(x - base[0], y - base[1])
                rest = contorno(th) - math.hypot(x - base[0], y - base[1])
                if rest > 0.25:
                    galho_leque(x, y, na, min(L * 0.75, rest * 0.85), rr[-1] * 0.85, nivel - 1)
    for ang in np.linspace(-1.15, 1.15, 7) + rng.normal(size=7) * 0.06:
        galho_leque(base[0], base[1], ang, R * 0.42, 0.03, 2)
    m.plano(C, (0, -1, 0), (0, 0, 0), op=INTERSECTAR)
    galhos = malhar(m, (-2.7, -0.05, -0.3), (2.7, 3.0, 0.3), 0.008 * FATOR, {"coral": tri(2300)}, banda=1.5,
                    cores="cinza", eps_normal=0.008, suavizar={"coral": 3},
                    extra={"coral": (relevo_polipos(0.004, 40.0, semente=462, furo=0.6), 0.02)})["coral"]

    # --- treliça: sementes em anéis (mais espaçadas no raio = células
    # alongadas na direção dos galhos), grafo de Voronoi recortado no leque
    sem = []
    r = 0.42
    while r < R * 1.05:
        n = max(3, int(2 * ang_max * r / 0.165))
        for j in range(n):
            th = -ang_max + (j + 0.5 + rng.uniform(-0.3, 0.3)) * 2 * ang_max / n
            rr = r + rng.uniform(-0.06, 0.06)
            sem.append((base[0] + rr * math.sin(th), base[1] + rr * math.cos(th)))
        r += 0.22
    vor = Voronoi(np.array(sem))
    arestas = []
    for (a, b) in vor.ridge_vertices:
        if a < 0 or b < 0:
            continue
        pa, pb = vor.vertices[a], vor.vertices[b]
        da, db = dentro(*pa), dentro(*pb)
        if not (da or db):
            continue
        if not (da and db):
            # recorta no contorno (bisseção)
            ini_, fim_ = (pa, pb) if da else (pb, pa)
            lo_, hi_ = 0.0, 1.0
            for _ in range(20):
                mid = (lo_ + hi_) * 0.5
                if dentro(*(ini_ + (fim_ - ini_) * mid)):
                    lo_ = mid
                else:
                    hi_ = mid
            pa, pb = ini_, ini_ + (fim_ - ini_) * lo_
        arestas.append((pa, pb))
    # aro: a borda do leque
    ths = np.linspace(-ang_max, ang_max, 60)
    aro = [(base[0] + contorno(t) * 0.995 * math.sin(t), base[1] + contorno(t) * 0.995 * math.cos(t)) for t in ths]
    arestas += [(np.array(aro[j]), np.array(aro[j + 1])) for j in range(len(aro) - 1)]

    V, N, F, Cc = [], [], [], []
    for (pa, pb) in arestas:
        a3 = np.array(no_plano(*pa))
        b3 = np.array(no_plano(*pb))
        ax = b3 - a3
        L = np.linalg.norm(ax)
        if L < 1e-4:
            continue
        ax /= L
        dist = math.hypot(*(0.5 * (pa + pb) - base))
        rf = 0.0105 * (1.0 - 0.3 * min(dist / R, 1.0))
        a3 = a3 - ax * rf
        b3 = b3 + ax * rf
        u = unit(np.cross(ax, (0, 0, 1.0)))
        w = np.cross(ax, u)
        i0 = len(V)
        for k in range(3):
            ang = math.tau * k / 3
            nk = u * math.cos(ang) + w * math.sin(ang)
            V += [a3 + nk * rf, b3 + nk * rf]
            N += [nk, nk]
            ao = 0.62 + 0.3 * min(dist / R, 1.0)
            Cc += [(ao, ao, ao, 0.6), (ao, ao, ao, 0.6)]
        for k in range(3):
            a0, a1 = i0 + 2 * k, i0 + 2 * ((k + 1) % 3)
            F += [(a0, a1, a0 + 1), (a1, a1 + 1, a0 + 1)]
    V = np.array(V)
    F = np.array(F, np.int64)
    trelica = trimesh.Trimesh(V, F, process=False)
    # garante faces para fora (normal da face alinhada à normal do vértice)
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    if (fn * np.array(N)[F[:, 0]]).sum() < 0:
        F = F[:, ::-1]
    nv = len(galhos.vertices)
    Vt = np.concatenate([galhos.vertices, V])
    Ft = np.concatenate([galhos.faces, F + nv])
    Nt = np.concatenate([galhos.vertex_normals, np.array(N)])
    Ct = np.concatenate([np.asarray(galhos.visual.vertex_colors, np.uint8), (np.clip(np.array(Cc), 0, 1) * 255).astype(np.uint8)])
    tudo = trimesh.Trimesh(Vt, Ft, process=False)
    tudo.vertex_normals = Nt
    tudo.visual.vertex_colors = Ct
    print("  leque: %d tri de galhos + %d de treliça (%d fios)" % (len(galhos.faces), len(F), len(arestas)))
    return {"coral_leque__coral": tudo}


# =============================================================================
#  ANÊMONA (coluna + coroa de ~30 tentáculos, base em y=0, altura ~1.2)
# =============================================================================
def anemona():
    m = Modelo(["anemona"])
    A = "anemona"
    rng = np.random.default_rng(500)
    # disco do pé, coluna levemente curvada e colarinho
    m.elipsoide(A, (0, 0.035, 0), (0.27, 0.065, 0.25))
    m.tubo(A, [(0, 0.02, 0), (0.01, 0.18, 0.0), (0.025, 0.36, -0.01), (0.02, 0.5, -0.015)], [0.2, 0.165, 0.18, 0.22], k=0.07, k_interno=0.05)
    m.elipsoide(A, (0.02, 0.57, -0.015), (0.27, 0.075, 0.26), k=0.07)
    # boca: lábios em volta de uma fenda
    topo = np.array([0.02, 0.63, -0.015])
    m.elipsoide(A, topo + (0, 0.005, 0), (0.05, 0.025, 0.035), k=0.02)
    m.elipsoide(A, topo + (0, 0.02, 0), (0.03, 0.03, 0.012), k=0.01, op=SUBTRAIR)
    # tentáculos em três verticilos
    n_tot = 0
    for anel, (n, rb, incl, L, r0) in enumerate(((9, 0.07, 10, 0.6, 0.026), (11, 0.14, 30, 0.62, 0.029), (12, 0.21, 55, 0.56, 0.028))):
        fase = rng.uniform(0, math.tau)
        for j in range(n):
            a = fase + math.tau * j / n + rng.normal() * 0.08
            fora = np.array([math.cos(a), 0, math.sin(a)])
            lado = np.cross(CIMA, fora)
            p = topo + fora * rb - (0, 0.012 * anel, 0)
            d = unit(CIMA * math.cos(math.radians(incl)) + fora * math.sin(math.radians(incl)))
            pts = [p.copy()]
            Lr = L * rng.uniform(0.85, 1.12)
            curva = rng.uniform(0.22, 0.4) * (1 + anel * 0.35)
            onda = rng.uniform(0, math.tau)
            for k in range(7):
                t = (k + 1) / 7
                # abre para fora e a ponta cai (ou enrola), com ondulação lateral
                d = unit(d + fora * curva * 0.45 - CIMA * curva * 0.45 * t * t + lado * 0.16 * math.sin(onda + t * 5))
                p = p + d * Lr / 7
                pts.append(p.copy())
            raios = [r0 * f for f in (1.0, 0.92, 0.82, 0.72, 0.62, 0.54, 0.5, 0.58)]
            m.tubo(A, [tuple(x) for x in pts], raios, k=0.025, k_interno=0.012)
            n_tot += 1
    m.plano(A, (0, -1, 0), (0, 0, 0), op=INTERSECTAR)
    rel = relevo_rugas((0.015, -0.01), 20, 0.008, 0.05, 0.56, semente=501, poro_amp=0.008, poro_freq=30.0)
    return dict(modelo=m, bmin=(-0.85, -0.05, -0.85), bmax=(0.85, 1.35, 0.85), passo=0.0062 * FATOR,
                alvos={"anemona": tri(5950)}, extra={"anemona": (rel, 0.03)}, banda=1.6, cores="cinza", eps_normal=0.005,
                suavizar={"anemona": 2})


# =============================================================================
#  ALGA GIGANTE (malha direta; altura normalizada 0 -> 1, como se tivesse 30 m)
# =============================================================================
class MalhaDireta:
    """Acumula vértices, normais, cores (AO) e faces de geometria fina."""

    def __init__(self):
        self.v, self.n, self.c, self.f = [], [], [], []
        self.nv = 0

    def grade(self, P, N, ao, fechar_u=False):
        """P, N: (nv, nu, 3); ao: (nv, nu). Faces entre linhas consecutivas."""
        nv_, nu = P.shape[:2]
        idx = np.arange(nv_ * nu).reshape(nv_, nu) + self.nv
        self.v.append(P.reshape(-1, 3))
        self.n.append(N.reshape(-1, 3))
        self.c.append(np.asarray(ao).reshape(-1))
        if fechar_u:
            idx = np.concatenate([idx, idx[:, :1]], axis=1)
        a = idx[:-1, :-1].ravel()
        b = idx[:-1, 1:].ravel()
        c = idx[1:, :-1].ravel()
        d = idx[1:, 1:].ravel()
        self.f.append(np.stack([a, c, b], 1))
        self.f.append(np.stack([b, c, d], 1))
        self.nv += nv_ * nu

    def tubo(self, pts, raios, lados, ao, tampa=True):
        """Tubo de seção poligonal ao longo de pts (normais radiais suaves)."""
        pts = np.asarray(pts, float)
        T = np.gradient(pts, axis=0)
        T /= np.linalg.norm(T, axis=1, keepdims=True)
        ref = np.array([0.3, 0.1, 0.95])
        P = np.zeros((len(pts), lados, 3))
        N = np.zeros_like(P)
        u = unit(np.cross(T[0], ref))
        for i in range(len(pts)):
            u = unit(u - T[i] * np.dot(u, T[i]))
            w = np.cross(T[i], u)
            for k in range(lados):
                a = math.tau * k / lados
                nk = u * math.cos(a) + w * math.sin(a)
                P[i, k] = pts[i] + nk * raios[i]
                N[i, k] = nk
        aos = np.broadcast_to(np.asarray(ao, float).reshape(-1, 1) if np.ndim(ao) else np.full((len(pts), 1), ao), (len(pts), lados))
        self.grade(P, N, aos, fechar_u=True)
        if tampa:
            # ponta: um vértice central fechando o anel final
            i0 = self.nv - lados
            self.v.append(pts[-1:] + T[-1:] * raios[-1] * 0.6)
            self.n.append(T[-1:])
            self.c.append(np.array([aos[-1, 0]]))
            self.f.append(np.array([[i0 + k, i0 + (k + 1) % lados, self.nv] for k in range(lados)]))
            self.nv += 1

    def malha(self, a_const=255):
        import trimesh
        V = np.concatenate(self.v)
        N = np.concatenate(self.n)
        F = np.concatenate(self.f)
        ao = np.clip(np.concatenate(self.c), 0, 1)
        m = trimesh.Trimesh(V, F, process=False)
        m.vertex_normals = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        C = np.zeros((len(V), 4), np.uint8)
        C[:, 0] = C[:, 1] = C[:, 2] = (ao * 255).astype(np.uint8)
        C[:, 3] = a_const
        m.visual.vertex_colors = C
        return m


def alga():
    rng = np.random.default_rng(600)
    M = MalhaDireta()

    def estipe(y):
        # caule ondulando e inclinado pela correnteza (+X)
        return np.array([0.05 * y * y + 0.012 * math.sin(y * 9.0 + 0.5) + 0.006 * math.sin(y * 23.0),
                         y,
                         0.01 * math.sin(y * 7.0 + 1.3) + 0.005 * math.sin(y * 19.0 + 2.0)])

    ys = np.linspace(0.0, 0.985, 44)
    pts = np.array([estipe(y) for y in ys])
    M.tubo(pts, np.full(len(ys), 0.002) * np.linspace(1.15, 0.8, len(ys)), 5, 0.35 + 0.55 * ys)
    # apressório: raízes curvas que se espalham no chão
    for a in np.linspace(0, math.tau, 7, endpoint=False) + rng.uniform(-0.3, 0.3, 7):
        fora = np.array([math.cos(a), 0, math.sin(a)])
        L = rng.uniform(0.018, 0.03)
        raiz = [np.array([0, 0.006, 0]) + fora * 0.001 + fora * L * t - np.array([0, 0.0062 * math.sin(t * 1.6), 0]) for t in np.linspace(0, 1, 5)]
        M.tubo(raiz, np.linspace(0.0018, 0.0008, 5), 4, 0.3)

    def lamina(base, d0, L, wmax, fase, lado_sgn, ao_base):
        """Lâmina franzida: pecíolo curto, bordas onduladas, ponta afilada."""
        ns, nw = 12, 5
        sv = np.linspace(0, 1, ns)
        vv = np.linspace(-1, 1, nw)
        # linha central: sai na direção d0 e flutua para cima / correnteza
        C = [np.array(base, float)]
        d = unit(d0)
        for k in range(1, ns):
            d = unit(d + np.array([0.06, 0.09, 0.0]) + rng.normal(size=3) * 0.03)
            C.append(C[-1] + d * L / (ns - 1))
        C = np.array(C)
        T = np.gradient(C, axis=0)
        T /= np.linalg.norm(T, axis=1, keepdims=True)
        W0 = unit(np.cross(T[0], (0, 1, 0)) if abs(T[0][1]) < 0.95 else np.cross(T[0], (1, 0, 0)))
        w_s = np.minimum(1.0, (sv / 0.22)) ** 0.7 * (1 - sv) ** 0.75
        w_s = w_s / w_s.max() * wmax
        P = np.zeros((ns, nw, 3))
        for i in range(ns):
            tor = 0.6 * sv[i] * lado_sgn + 0.25 * math.sin(fase + sv[i] * 3)
            W = unit(W0 - T[i] * np.dot(W0, T[i]))
            Nn = np.cross(T[i], W)
            W = W * math.cos(tor) + Nn * math.sin(tor)
            Nn = np.cross(T[i], W)
            for j, v in enumerate(vv):
                # babado: ondas fortes na borda, quase nada no meio
                bab = 0.34 * wmax * abs(v) ** 1.8 * math.sin(sv[i] * 22.0 + fase + v * 2.0) * min(1.0, sv[i] * 4)
                corr = 0.06 * wmax * math.sin(sv[i] * 11.0 + fase * 1.7) * (1 - v * v)
                P[i, j] = C[i] + W * v * w_s[i] + Nn * (bab + corr)
        du = np.gradient(P, axis=1)
        dv = np.gradient(P, axis=0)
        N = np.cross(dv, du)
        N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-12)
        # oclusão: base da lâmina e vales do babado mais escuros
        lap = np.zeros(P.shape[:2])
        lap[1:-1, :] = ((P[:-2] + P[2:]) * 0.5 - P[1:-1]).__mul__(N[1:-1]).sum(axis=2)
        ao = ao_base * (0.62 + 0.38 * np.minimum(1.0, sv[:, None] / 0.25)) * (1.0 - np.clip(-lap / (0.3 * wmax), 0, 0.35))
        M.grade(P, N, ao)

    # lâminas alternadas, cada uma com sua vesícula de gás na base
    nb = 24
    for j in range(nb):
        y = 0.055 + j * (0.9 / nb) + rng.uniform(-0.008, 0.008)
        c = estipe(y)
        az = (0.0 if j % 2 == 0 else math.pi) + rng.uniform(-0.5, 0.5) + j * 0.15
        fora = np.array([math.cos(az), 0, math.sin(az)])
        incl = rng.uniform(35, 55)
        d0 = unit(np.array([0, 1.0, 0]) * math.cos(math.radians(incl)) + fora * math.sin(math.radians(incl)))
        ao_b = 0.45 + 0.5 * y
        # pecíolo + vesícula (pneumatocisto) em forma de pera
        b0 = c + fora * 0.0015
        bl = 0.011
        eixo = [b0 + d0 * bl * t for t in np.linspace(0, 1, 5)]
        raios = [0.0012, 0.0032, 0.0042, 0.0034, 0.0014]
        M.tubo(eixo, raios, 5, ao_b * 0.9, tampa=False)
        L = 0.12 * rng.uniform(0.82, 1.1) * (0.75 + 0.25 * min(1, y * 3))
        lamina(eixo[-1], d0, L, 0.015 * rng.uniform(0.88, 1.1), rng.uniform(0, 6.28), 1 if j % 2 else -1, ao_b)
    # lâmina apical em cimitarra (ponta de crescimento)
    topo = estipe(0.985)
    lamina(topo, unit((0.5, 1.0, 0.1)), 0.075, 0.011, 1.3, 1, 0.95)
    m = M.malha()
    # altura exatamente 0 -> 1
    m.vertices = m.vertices / m.vertices[:, 1].max()
    print("  alga: %d tri" % len(m.faces))
    return {"alga__alga": m}


# =============================================================================
#  LEVIATÃ (megafauna alienígena tipo baleia, ~40 m; focinho em -Z, cauda em
#  +Z, barriga em -Y). Corpo z < +6; cauda num referencial com origem na
#  junta (0, 0, +6) para o jogo animar.
# =============================================================================
PERFIL_BALEIA = [  # z, meia-largura, meia-altura, y do centro
    (-20.0, 0.5, 0.45, -0.6), (-19.0, 1.5, 1.0, -0.55), (-17.0, 2.5, 1.7, -0.5), (-14.0, 3.3, 2.4, -0.45),
    (-11.0, 3.8, 2.95, -0.4), (-8.0, 4.1, 3.3, -0.3), (-4.0, 4.1, 3.45, -0.15), (0.0, 3.75, 3.3, 0.0),
    (4.0, 3.1, 2.95, 0.1), (8.0, 2.25, 2.4, 0.2), (11.0, 1.5, 1.85, 0.25), (14.0, 0.85, 1.3, 0.2),
    (16.0, 0.6, 0.85, 0.15), (17.5, 0.5, 0.55, 0.1)]
JUNTA_Z = 6.0


def perfil_baleia(z):
    t = np.array(PERFIL_BALEIA)
    return tuple(np.interp(z, t[:, 0], t[:, k]) for k in (1, 2, 3))


def _baleia_modelo():
    import copy
    m = Modelo(["pele", "olho"])
    P = "pele"
    rng = np.random.default_rng(700)

    def sup(o, d, tmax=9.0):
        d = unit(d)
        return np.asarray(o, float) + d * alcance(m, P, o, d, tmax, n=1800)

    def nrm(p):
        return gradiente(m, P, p, 0.02)

    def toque(o, d, tmax=3.0, n=600):
        # de FORA para dentro: primeiro ponto em que o raio entra na pele
        d = unit(d)
        t = np.linspace(0, tmax, n)
        pts = np.asarray(o, float)[None] + t[:, None] * d[None]
        dd = sdf.avaliar_pontos(m, pts)[:, 0]
        dentro = np.nonzero(dd <= 0)[0]
        return pts[dentro[0]] if len(dentro) else None

    # --- corpo: cadeia de elipsoides seguindo o perfil
    for z in np.arange(-19.6, 17.3, 0.8):
        a, b, yc = perfil_baleia(z)
        m.elipsoide(P, (0, yc, z), (a, b, 1.2), k=0.8)
    # queixo largo e mandíbula que passa um pouco da maxila
    m.elipsoide(P, (0, -1.5, -15.5), (2.7, 1.5, 4.6), k=0.8)
    m.elipsoide(P, (0, -1.0, -19.2), (1.2, 0.7, 1.2), k=0.5)
    # rostro achatado em cima
    m.elipsoide(P, (0, 2.4, -16.0), (3.0, 1.2, 5.5), k=0.9, op=SUBTRAIR)

    # --- pregas ventrais: sulcos projetados na superfície do queixo à barriga
    for j, phi in enumerate(np.linspace(-72, 72, 25)):
        z0 = -18.4 + abs(phi) / 72 * 2.5 + rng.uniform(-0.3, 0.3)
        z1 = -1.2 - abs(phi) / 72 * 3.0 + rng.uniform(-0.5, 0.5)
        pts = []
        for z in np.linspace(z0, z1, 11):
            a, b, yc = perfil_baleia(z)
            ph = math.radians(phi) * (1.0 + 0.08 * math.sin(z * 0.4))
            q = sup((0, yc, z), (math.sin(ph) * a, -math.cos(ph) * b, 0))
            pts.append(q + nrm(q) * 0.02)
        rr = list(0.15 * np.sin(np.linspace(0.25, math.pi - 0.25, 11)) ** 0.5)
        m.tubo(P, [tuple(x) for x in pts], rr, k=0.015, op=SUBTRAIR)

    # --- linha da boca (sulco) com lábio vivo por cima
    for sx in (-1, 1):
        linha = [(-19.7, -0.75), (-18.5, -0.95), (-17.0, -1.15), (-15.0, -1.35), (-13.2, -1.35), (-11.8, -1.1), (-10.9, -0.75)]
        pts = [sup((0, y, z), (sx, 0, 0)) for z, y in linha]
        m.tubo(P, [tuple(q + nrm(q) * 0.04) for q in pts], [0.08, 0.13, 0.15, 0.15, 0.15, 0.13, 0.07], k=0.04, op=SUBTRAIR)
        m.tubo(P, [tuple(q + np.array([0, 0.24, 0]) + nrm(q) * -0.04) for q in pts[1:-1]], [0.06, 0.12, 0.12, 0.12, 0.06], k=0.08)

    # --- protuberâncias do rostro e da mandíbula (tubérculos)
    for fila in (-1.1, 0.0, 1.1):
        for z in np.arange(-18.8, -12.4, 0.95) + (0.45 if fila == 0 else 0):
            a, b, yc = perfil_baleia(z)
            q = sup((fila * 0.6, yc, z), (fila * 0.35, 1, 0))
            m.esfera(P, q + nrm(q) * 0.04, rng.uniform(0.18, 0.26), k=0.06)
    for sx in (-1, 1):
        for z in np.arange(-18.6, -12.5, 0.9):
            q = sup((0, -1.9, z), (sx, -0.35, 0))
            m.esfera(P, q + nrm(q) * 0.03, rng.uniform(0.16, 0.23), k=0.05)

    # --- espiráculos (duas fendas) com quebra-mar na frente
    topo_esp = sup((0, 0, -10.8), (0, 1, 0))
    m.elipsoide(P, topo_esp + (0, -0.05, -0.8), (0.75, 0.28, 0.65), k=0.3)
    for sx in (-1, 1):
        m.elipsoide(P, topo_esp + (sx * 0.28, 0.02, 0.1), (0.09, 0.3, 0.55), rot=rot_euler(y=sx * 12), k=0.03, op=SUBTRAIR)

    # --- olhos: órbita funda, pálpebra e o olho aceso
    for sx in (-1, 1):
        q = sup((0, -0.5, -10.4), (sx, 0, 0))
        n = nrm(q)
        m.esfera(P, q - n * 0.05, 0.42, k=0.05, op=SUBTRAIR)
        arco = [q + n * 0.0 + np.array([0, 0.42 * math.cos(t), 0.42 * math.sin(t)]) for t in np.linspace(-1.9, 1.9, 6)]
        m.tubo(P, [tuple(x) for x in arco], [0.07, 0.11, 0.13, 0.13, 0.11, 0.07], k=0.06)
        m.elipsoide("olho", q - n * 0.14, (0.3, 0.26, 0.32))

    # --- vincos de pele atrás do olho e no pescoço (dobras secas)
    for sx in (-1, 1):
        for j in range(4):
            arco_ = [sup((0, y, -9.4 + j * 0.55 + (y + 0.5) * 0.25), (sx, 0.1, 0)) for y in np.linspace(-1.5 + j * 0.1, 0.7 - j * 0.15, 6)]
            m.tubo(P, [tuple(q + nrm(q) * 0.015) for q in arco_], [0.02, 0.05, 0.065, 0.065, 0.05, 0.02], k=0.0, op=SUBTRAIR)

    # --- nadadeiras peitorais longas com bordo de ataque nodoso
    for sx in (-1, 1):
        cam = catmull([(3.0 * sx, -1.9, -7.2), (6.0 * sx, -3.2, -5.6), (9.0 * sx, -4.2, -3.6), (11.8 * sx, -4.85, -1.3), (13.6 * sx, -5.1, 0.6)], 14)
        cam = [np.array(c) for c in cam]
        larg = np.linspace(1.6, 0.4, len(cam)) * (1 - 0.25 * np.linspace(0, 1, len(cam)) ** 3)
        esp = np.linspace(0.36, 0.1, len(cam))
        # referencial fixo da nadadeira (sem torção entre segmentos): eixo
        # geral raiz->ponta e bordo de ataque apontando para a frente (-Z)
        A = unit(cam[-1] - cam[0])
        L0 = unit(np.array([0, 0, -1.0]) - A * A[2] * -1.0)
        for i in range(len(cam) - 1):
            a_, b_ = cam[i], cam[i + 1]
            ax = unit(b_ - a_)
            ld = unit(L0 - ax * np.dot(L0, ax))
            td = np.cross(ax, ld)
            rot = np.stack([ld, td, ax], axis=1)
            c = (a_ + b_) * 0.5
            L = np.linalg.norm(b_ - a_)
            w = (larg[i] + larg[i + 1]) * 0.5
            e = (esp[i] + esp[i + 1]) * 0.5
            # perfil de asa: bordo de ataque grosso, bordo de fuga fino; cada
            # segmento cobre o dobro do passo (sem "contas" entre segmentos)
            m.elipsoide(P, c + ld * w * 0.25, (w * 0.75, e, L * 1.1), rot=rot, k=0.12 if i else 0.5)
            m.elipsoide(P, c - ld * w * 0.35, (w * 0.85, e * 0.42, L * 1.1), rot=rot, k=0.08)
        # tubérculos do bordo de ataque (o "serrilhado" da jubarte)
        for i in range(1, len(cam) - 1):
            ax = unit(cam[i + 1] - cam[i - 1])
            ld = unit(L0 - ax * np.dot(L0, ax))
            m.esfera(P, cam[i] + ld * larg[i] * 0.88, 0.08 + 0.2 * esp[i], k=0.05)
        # vincos na raiz da nadadeira (a pele dobra quando ela abaixa)
        for j in range(3):
            arco_ = [sup((0, -1.2 - j * 0.35, z), (sx, -0.5, 0)) for z in np.linspace(-8.6 + j * 0.3, -5.2 - j * 0.4, 6)]
            m.tubo(P, [tuple(q + nrm(q) * 0.015) for q in arco_], [0.02, 0.05, 0.06, 0.06, 0.05, 0.02], k=0.0, op=SUBTRAIR)

    # --- corcova e barbatana dorsal pequena + crista serrilhada até ela
    topo = sup((0, 0, 3.4), (0, 1, 0))
    m.elipsoide(P, topo + (0, -0.25, 0), (0.95, 0.5, 2.4), k=0.6)
    m.lamina(P, topo + (0, -0.4, -0.6), topo + (0, 1.4, 1.5), 1.2, 0.42, (0, 0, 1), k=0.35)
    for z in np.arange(-3.0, 2.2, 0.9):
        q = sup((0, 0, z), (0, 1, 0))
        m.lamina(P, q + (0, -0.2, -0.1), q + (0, 0.32, 0.3), 0.35, 0.22, (0, 0, 1), k=0.12)
    # nós da cauda (a "serra" no dorso do pedúnculo)
    for z in np.arange(7.5, 15.0, 1.05):
        q = sup((0, 0, z), (0, 1, 0))
        m.lamina(P, q + (0, -0.25, -0.2), q + (0, 0.34 - (z - 7.5) * 0.02, 0.35), 0.42, 0.26, (0, 0, 1), k=0.12)

    # --- caudal horizontal: varredura, entalhe central e bordo serrilhado
    a, b, yc = perfil_baleia(17.5)
    yf = yc
    m.elipsoide(P, (0, yf, 18.3), (7.2, 0.34, 3.4), op=TEMP_INICIO)
    m.esfera(P, (0, yf, 26.2), 10.0, k=0.3, op=TEMP_INTERSECTAR)
    m.esfera(P, (0, yf, 29.2), 10.3, k=0.3, op=TEMP_SUBTRAIR)
    m.esfera(P, (0, yf, 19.15), 0.62, k=0.1, op=TEMP_SUBTRAIR)
    for sx in (-1, 1):
        for xx in np.arange(0.9, 6.6, 0.62):
            zt = 29.2 - math.sqrt(max(10.3 ** 2 - xx * xx, 0))
            m.esfera(P, (sx * xx, yf, zt + 0.02), 0.2, k=0.05, op=TEMP_SUBTRAIR)
    m.gravar(P, 0.45)

    # --- cracas em grupos (cone com cratera), sobre a superfície
    def cracas(centro, direcao, n, raio_grupo, tam):
        base = sup(centro, direcao)
        nb = nrm(base)
        t1 = perpendicular(nb, rng)
        t2 = np.cross(nb, t1)
        for _ in range(n):
            r = raio_grupo * math.sqrt(rng.uniform(0, 1))
            a_ = rng.uniform(0, math.tau)
            o = base + nb * 1.0 + (t1 * math.cos(a_) + t2 * math.sin(a_)) * r
            q = toque(o, -nb, 3.0)
            if q is None:
                continue
            nq = nrm(q)
            sz = tam * rng.uniform(0.6, 1.2)
            h = sz * rng.uniform(0.8, 1.1)
            m.cone(P, q - nq * 0.1, q + nq * h, sz, sz * 0.62, k=0.03)
            m.cone(P, q + nq * h * 0.45, q + nq * (h + 0.2), sz * 0.3, sz * 0.42, k=0.0, op=SUBTRAIR)
    cracas((0, -1.4, -19.5), (0, -0.4, -1), 10, 0.9, 0.24)
    for sx in (-1, 1):
        cracas((0, -1.6, -16.5), (sx, -0.6, 0), 8, 0.9, 0.22)
        cracas((11.0 * sx, -4.7, -1.4), (0.1 * sx, 0.2, -1), 6, 0.5, 0.18)
        cracas((6.6 * sx, yf, 19.7), (0, 1, 0.1), 7, 0.7, 0.16)
    cracas((0, 0, -13.5), (0.5, 1, 0), 6, 0.6, 0.2)

    # --- cicatrizes: riscos paralelos (marcas de garras) e mordidas redondas
    for (z0, y0, z1, y1, sx) in ((-4.5, 1.6, 0.2, -0.4, 1), (-1.5, 2.2, 3.2, 0.6, -1), (-15.5, 1.2, -12.5, 0.6, -1)):
        for k_ in range(4):
            dy = k_ * 0.32
            pts = [sup((0, y0 + (y1 - y0) * t + dy, z0 + (z1 - z0) * t + k_ * 0.15), (sx, 0, 0)) for t in np.linspace(0, 1, 6)]
            pts = [q + nrm(q) * 0.02 for q in pts]
            m.tubo(P, [tuple(x) for x in pts], [0.03, 0.07, 0.085, 0.085, 0.07, 0.03], k=0.0, op=SUBTRAIR)
    for (z, y, sx) in ((-7.0, 0.8, 1), (1.5, -1.2, 1), (-2.5, -0.4, -1), (5.0, 0.9, -1), (-9.0, 1.8, -1), (9.5, 0.2, 1)):
        q = sup((0, y, z), (sx, 0, 0))
        m.esfera(P, q + nrm(q) * 0.12, 0.3, k=0.03, op=SUBTRAIR)
        m.toro(P, q + nrm(q) * 0.0, 0.32, 0.05, rot=base_y(nrm(q)), k=0.04)

    # --- pontos bioluminescentes: contas acesas em poços na pele
    spots = []
    for sx in (-1, 1):
        for z in np.linspace(-7.0, 4.5, 7):
            a, b, yc = perfil_baleia(z)
            spots.append(sup((0, yc - 0.25 * b + 0.3 * math.sin(z), z), (sx, 0, 0)))
        for z, y in ((-12.2, 0.4), (-13.3, 0.6), (-14.4, 0.65)):
            spots.append(sup((0, y, z), (sx, 0, 0)))
    for q in spots:
        n = nrm(q)
        m.esfera(P, q, 0.26, k=0.04, op=SUBTRAIR)
        m.elipsoide("olho", q - n * 0.08, (0.19, 0.19, 0.19))
    return m


def _encolher_antes(z0, z1, quanto):
    """Recolhe a superfície antes da junta (a cauda entra no corpo sem
    coincidir com ele, nada de z-fighting)."""
    def f(pts, d):
        t = np.clip((z1 - pts[:, 2]) / (z1 - z0), 0, 1)
        return d + quanto * t * t * (3 - 2 * t)
    return f


def baleia():
    import copy
    base = _baleia_modelo()
    pele = relevo_rocha(amp=0.03, freq=0.9, oit=3, sem=710, torcer=0.8, crista=0.025, crista_freq=1.4)
    # corpo: corta em z = +6
    corpo = copy.deepcopy(base)
    corpo.plano("pele", (0, 0, 1), (0, 0, JUNTA_Z), op=INTERSECTAR)
    corpo.plano("olho", (0, 0, 1), (0, 0, JUNTA_Z), op=INTERSECTAR)
    mc = malhar(corpo, (-14.8, -7.0, -21.8), (14.8, 5.0, JUNTA_Z + 0.15), 0.07 * FATOR,
                {"pele": tri(40500), "olho": tri(1500)}, extra={"pele": (pele, 0.15)}, banda=1.6,
                eps_normal=0.05, suavizar={"olho": 1})
    # cauda: começa 0.9 m dentro do corpo (recolhida) e vai até a caudal
    cauda = copy.deepcopy(base)
    cauda.plano("pele", (0, 0, -1), (0, 0, JUNTA_Z - 0.9), op=INTERSECTAR)
    rec = _encolher_antes(JUNTA_Z - 0.5, JUNTA_Z, 0.12)
    ext = {"pele": ((lambda pts, d: rec(pts, pele(pts, d))), 0.3)}
    mt = malhar(cauda, (-7.8, -3.0, JUNTA_Z - 1.0), (7.8, 3.8, 22.2), 0.06 * FATOR,
                {"pele": tri(17500)}, extra=ext, banda=1.6, eps_normal=0.045)
    tail = mt["pele"]
    tail.vertices = tail.vertices - np.array([0, 0, JUNTA_Z])
    return {"baleia__pele": mc["pele"], "baleia__olho": mc["olho"], "baleia_cauda__pele": tail}


# =============================================================================
#  NAUFRÁGIO (nave de guerra alienígena antiga, ~45 m, partida em duas)
#  Casco: SDF próprio em numba (seção octogonal de chapas blindadas, juntas
#  com sulco seco e chanfro plano, rebites, janelas, rasgo de quina viva na
#  quebra com costelas, convés e viga expostos, rombo de explosão). Cada
#  pedaço é malhado no próprio referencial e depois posto deitado no fundo.
# =============================================================================
# perfil do casco no referencial da nave: z (proa -27 .. popa +13.5)
_NZ = np.array([-27.0, -25.0, -21.5, -17.0, -11.0, -3.0, 5.0, 10.5, 13.5])
_NW = np.array([0.35, 1.5, 3.0, 4.0, 4.5, 4.6, 4.6, 4.3, 3.8])
_NH = np.array([0.9, 1.6, 2.3, 2.7, 2.8, 2.8, 2.8, 2.7, 2.5])
_NY = np.array([0.9, 0.6, 0.3, 0.1, 0.0, 0.0, 0.0, 0.1, 0.2])


@njit(cache=True, fastmath=True)
def _interp(z, xs, ys):
    if z <= xs[0]:
        return ys[0]
    for j in range(1, xs.shape[0]):
        if z <= xs[j]:
            t = (z - xs[j - 1]) / (xs[j] - xs[j - 1])
            return ys[j - 1] + (ys[j] - ys[j - 1]) * t
    return ys[xs.shape[0] - 1]


@njit(cache=True, fastmath=True)
def _serra(a, n, sem):
    """Zigue-zague periódico em ângulo (-pi..pi): linear por partes entre
    valores aleatórios em n nós -> bordas rasgadas de quinas vivas."""
    u = (a / 6.283185307 + 1.0) * n
    i = int(math.floor(u))
    f = u - i
    v0 = _hf(_hash(i % n, 0, 0, sem), 0) * 2.0 - 1.0
    v1 = _hf(_hash((i + 1) % n, 0, 0, sem), 0) * 2.0 - 1.0
    return v0 + (v1 - v0) * f


@njit(cache=True, fastmath=True)
def _nave_externo(x, y, z, NZ, NW, NH, NY):
    """Casco maciço: seção octogonal (chanfro de cima menor, de baixo maior
    = casco em V), aríete na proa, dois andares de superestrutura com
    pontas inclinadas e uma cinta blindada no costado. Tudo plano seco."""
    W = _interp(z, NZ, NW)
    H = _interp(z, NZ, NH)
    yc = _interp(z, NZ, NY)
    ax = abs(x)
    dy = y - yc
    d = max(ax - W, abs(dy) - H)
    d = max(d, (ax + dy) * 0.70711 - (W + H) * 0.70711 * 0.84)
    d = max(d, (ax - dy) * 0.70711 - (W + H) * 0.70711 * 0.72)
    d = max(d, max(z - 13.5, -27.0 - z))
    # aríete: lâmina vertical que avança na frente da proa
    bl = max(ax - 0.24, max(-(y + 0.9), y - 1.5))
    bl = max(bl, max(z + 22.0, (-29.0 + (y + 0.9) * 0.7) - z))
    bl = max(bl, (ax - 0.24 + 0.1 + y - 1.5) * 0.70711)
    d = min(d, bl)
    # superestrutura em dois andares
    t1 = max(ax - 2.6, max(y - 3.6, 2.5 - y))
    t1 = max(t1, (ax - 2.6 + 0.35 + y - 3.6) * 0.70711)
    t1 = max(t1, ((-18.0 - z) + (y - 2.6)) * 0.70711)
    t1 = max(t1, ((z - 7.0) + (y - 2.6)) * 0.70711)
    t2 = max(ax - 1.5, max(y - 4.4, 3.5 - y))
    t2 = max(t2, (ax - 1.5 + 0.3 + y - 4.4) * 0.70711)
    t2 = max(t2, ((-10.0 - z) + (y - 3.5)) * 0.70711)
    t2 = max(t2, ((z - 2.0) + (y - 3.5) * 1.6) * 0.53)
    d = min(d, min(t1, t2))
    # cinta blindada no costado
    st = max(ax - W - 0.3, abs(dy + 0.5) - 0.32)
    st = max(st, (ax - W - 0.3 + 0.18 + abs(dy + 0.5) - 0.32) * 0.70711)
    st = max(st, max(-22.0 - z, z - 11.5))
    d = min(d, st)
    return d, W, H, yc


@njit(parallel=True, fastmath=True, cache=True)
def _k_nave(pts, d, p, NZ, NW, NH, NY):
    """p: lado(+1 proa/-1 popa), z_quebra, semente, z_cavidade, furo(y, z, r,
    lado_x; lado_x 0 = sem furo), chão (nx, ny, nz, c), modo (0 casco, 1 luz)."""
    n = pts.shape[0]
    out = np.empty(n)
    lado = p[0]
    zq = p[1]
    sem = int(p[2])
    for i in prange(n):
        x = pts[i, 0]
        y = pts[i, 1]
        z = pts[i, 2]
        chao = -(p[8] * x + p[9] * y + p[10] * z + p[11])
        e, W, H, yc = _nave_externo(x, y, z, NZ, NW, NH, NY)
        if e > 1.2:
            r = e
            luz = e
        else:
            dy = y - yc
            ax = abs(x)
            th = math.atan2(dy, x)
            # --- chapas: faixas no costado / no convés / na superestrutura
            if y > 2.45:
                u = y
                B = 0.55
                face = 2
            elif ax * H > abs(dy) * W:
                u = dy
                B = 1.25
                face = 0
            else:
                u = x
                B = 1.6
                face = 1
            fu = u / B + 50.0
            jb = int(math.floor(fu))
            db = abs(fu - math.floor(fu + 0.5)) * B
            zoff = 1.2 if (jb % 2) == 1 else 0.0
            fz = (z + zoff) / 2.4 + 50.0
            iz = int(math.floor(fz))
            dz = abs(fz - math.floor(fz + 0.5)) * 2.4
            sd = min(db, dz)
            # cada chapa com espessura própria (degrau seco entre vizinhas)
            h = 0.022 * math.floor(_hf(_hash(iz, jb, face, sem), 0) * 3.0)
            bev = 0.05 * max(0.0, 1.0 - sd / 0.065)
            r = e - h + bev
            r = max(r, -max(sd - 0.03, -(e + 0.08)))
            # rebites ao lado das juntas transversais
            if face != 1:
                rv = dz - 0.17
                fr = u / 0.42
                ry = (fr - math.floor(fr + 0.5)) * 0.42
                rho = math.sqrt(rv * rv + ry * ry)
                if rho < 0.09:
                    r -= 0.06 * math.sqrt(1.0 - (rho / 0.09) ** 2)
            # --- janelas: pegada no costado e no 1º andar
            fp = 1e9
            if face == 0 and ((z > -19.0 and z < -5.0) or (z > -1.0 and z < 9.0)):
                fw = z / 0.8
                wz = abs(fw - math.floor(fw + 0.5)) * 0.8
                fp = max(abs(dy - 0.95) - 0.1, wz - 0.26)
            if face == 2 and z > -15.0 and z < 5.0:
                fw = z / 0.6
                wz = abs(fw - math.floor(fw + 0.5)) * 0.6
                fp = min(fp, max(abs(y - 3.1) - 0.09, wz - 0.2))
            r = max(r, -max(fp, -(e + 0.07)))
            luz = max(max(fp + 0.015, e + 0.045), -(e + 0.3))
            # --- quebra: chapas rasgadas em zigue-zague
            j1 = _serra(th, 13, sem) * 1.3 + _serra(th, 37, sem + 7) * 0.35
            j2 = _serra(th, 11, sem + 3) * 0.8
            rasgo = lado * (z - zq - j1)
            # cavidade (casco oco perto da quebra e do rombo)
            cav = max(e + 0.3, lado * (p[3] - z))
            furo = 1e9
            if p[7] != 0.0:
                ry_ = y - p[4]
                rz_ = z - p[5]
                rho = math.sqrt(ry_ * ry_ + rz_ * rz_)
                ang = math.atan2(ry_, rz_)
                rj = p[6] * (1.0 + 0.4 * _serra(ang, 9, sem + 11) + 0.15 * _serra(ang, 23, sem + 13))
                furo = max(rho - rj, -(p[7] * x))
                cav = min(cav, max(e + 0.3, rho - p[6] * 2.2))
            casca = max(max(r, -cav), rasgo)
            casca = max(casca, -furo)
            # costelas por dentro do costado, passando do rasgo
            fzr = z / 1.3 + 50.0
            dr = abs(fzr - math.floor(fzr + 0.5)) * 1.3
            cost = max(max(dr - 0.12, -(e + 0.85)), max(e + 0.02, lado * (z - zq - j2 - 1.0)))
            # convés interno e viga da quilha
            conv = max(max(abs(dy - 0.6) - 0.1, e + 0.25), lado * (z - zq - j2 * 0.5 - 0.4))
            viga = max(max(ax - 0.28, abs(dy + 1.6) - 0.3), max(e, lado * (z - zq - 1.8 - j2)))
            r = min(casca, min(cost, min(conv, viga)))
            luz = max(max(luz, rasgo), -furo)
        if p[12] == 0.0:
            res = min(d[i], r)
        else:
            res = min(d[i], luz)
        out[i] = max(res, chao)
    return out


def _nave_kernel(lado, zq, sem, zcav, furo, R, t, modo):
    """Monta o relevo do casco para um pedaço posto no mundo por (R, t)."""
    nch = np.asarray(R, float)[1, :]   # chão (y=0 do mundo) no referencial local
    p = np.array([lado, zq, sem, zcav, *furo, nch[0], nch[1], nch[2], float(t[1]), float(modo)], float)
    return lambda pts, d: _k_nave(pts, d, p, _NZ, _NW, _NH, _NY)


def _por_no_mundo(malhas, R, t):
    """Leva malhas do referencial local para o mundo (vértices e normais)."""
    R = np.asarray(R, float)
    for nome, mm in malhas.items():
        nrm = np.asarray(mm.vertex_normals, float) @ R.T
        cor = np.asarray(mm.visual.vertex_colors).copy()
        v = np.asarray(mm.vertices, float) @ R.T + np.asarray(t, float)
        import trimesh
        novo = trimesh.Trimesh(v, np.asarray(mm.faces), process=False)
        novo.vertex_normals = nrm
        novo.visual.vertex_colors = cor
        malhas[nome] = novo
    return malhas


def _juntar(lista):
    import trimesh
    V, F, N, C = [], [], [], []
    o = 0
    for mm in lista:
        V.append(np.asarray(mm.vertices))
        F.append(np.asarray(mm.faces) + o)
        N.append(np.asarray(mm.vertex_normals))
        C.append(np.asarray(mm.visual.vertex_colors))
        o += len(mm.vertices)
    tudo = trimesh.Trimesh(np.concatenate(V), np.concatenate(F), process=False)
    tudo.vertex_normals = np.concatenate(N)
    tudo.visual.vertex_colors = np.concatenate(C)
    return tudo


def _chao_local(m, R, t, campos):
    """Plano do chão do mundo (y=0) no referencial local de um pedaço."""
    n = np.asarray(R, float)[1, :]
    for c in campos:
        m.plano(c, -n, -float(t[1]) * n, op=INTERSECTAR)


def _caixa_chanfrada(m, campo, c, meia, ch, rot=None, op_k=0.0, topo=True):
    """Caixa de arestas chanfradas a 45° (chanfro plano 'ch' nas quatro
    arestas verticais e, com topo, nas de cima) — peça de casco blindado."""
    R = np.eye(3) if rot is None else np.asarray(rot, float)
    c = np.asarray(c, float)
    hx, hy, hz = meia
    m.caixa(campo, c, meia, rot=R, op=TEMP_INICIO)
    for sx in (-1, 1):
        for sz in (-1, 1):
            n = unit(R @ np.array([sx, 0.0, sz]))
            q = c + R @ np.array([sx * (hx - ch), 0, sz * hz])
            m.plano(campo, n, q, op=TEMP_INTERSECTAR)
    if topo:
        for a in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = unit(R @ np.array([a[0], 1.0, a[1]]))
            q = c + R @ np.array([a[0] * (hx - ch) if a[0] else 0, hy, a[1] * (hz - ch) if a[1] else 0])
            m.plano(campo, n, q, op=TEMP_INTERSECTAR)
    m.gravar(campo, op_k)


def _torre(m):
    """Torre de comando (em pé, base em y=0, frente -Z): tronco chanfrado,
    ponte larga de frente inclinada com faixa de janelas, mastros."""
    C, L = "casco", "luz"
    _caixa_chanfrada(m, C, (0, 2.0, 0), (1.15, 2.1, 1.45), 0.35, topo=False)
    for y in (1.0, 2.2, 3.4):   # anéis de reforço (degraus secos)
        _caixa_chanfrada(m, C, (0, y, 0), (1.25, 0.12, 1.55), 0.38, topo=False)
    # ponte: bloco largo com frente e traseira inclinadas
    m.caixa(C, (0, 4.9, -0.3), (2.1, 0.85, 1.9), op=TEMP_INICIO)
    for n, q in (((0, 0.5, -0.866), (0, 4.9, -2.0)), ((0, 0.6, 0.8), (0, 4.9, 1.4)), ((0.707, 0.707, 0), (1.65, 5.75, 0)),
                 ((-0.707, 0.707, 0), (-1.65, 5.75, 0)), ((0.6, -0.8, 0), (1.9, 4.05, 0)), ((-0.6, -0.8, 0), (-1.9, 4.05, 0))):
        m.plano(C, unit(n), q, op=TEMP_INTERSECTAR)
    m.gravar(C, 0.0)
    # faixa de janelas na frente inclinada
    n = unit(np.array([0, 0.5, -0.866]))
    sobe = unit(np.cross(np.array([1.0, 0, 0]), n))
    rot = np.stack([np.array([1.0, 0, 0]), sobe, n], 1)
    q = np.array([0, 4.9, -2.0]) + sobe * 0.05
    m.caixa(C, q, (1.55, 0.16, 0.14), rot=rot, op=SUBTRAIR)
    m.caixa(L, q - n * 0.1, (1.52, 0.13, 0.06), rot=rot)
    for sx in (-1, 1):   # janelas laterais
        m.caixa(C, (sx * 2.05, 4.95, -0.4), (0.14, 0.12, 0.9), op=SUBTRAIR)
        m.caixa(L, (sx * 1.95, 4.95, -0.4), (0.06, 0.1, 0.87))
    # teto: domo de sensores e mastros (um dobrado)
    m.prisma_hex(C, (0, 5.95, 0.3), 0.7, 0.25, rot=rot_euler(x=90))
    m.tubo(C, [(0.6, 5.8, 0.6), (0.6, 7.6, 0.7), (0.8, 8.6, 1.4)], [0.09, 0.07, 0.05])
    m.tubo(C, [(-0.7, 5.8, 0.5), (-0.7, 7.0, 0.5)], [0.08, 0.06])
    m.caixa(C, (0.6, 7.1, 0.68), (0.55, 0.04, 0.04))
    # base arrancada: lascas secas
    for x, z in ((0.8, -1.2), (-0.9, 0.9), (0.3, 1.3)):
        m.octaedro(C, (x, 0.0, z), 0.9, rot=rot_euler(y=30, x=20), op=SUBTRAIR)


def _canhao(m, c, ang_y, quebrado):
    """Torre de canhão: anel hexagonal, casamata chanfrada, dois tubos com
    anéis de reforço (um partido com ponta rasgada)."""
    C = "casco"
    R = rot_euler(y=ang_y)
    c = np.asarray(c, float)
    m.prisma_hex(C, c + (0, 0.2, 0), 1.6, 0.22, rot=R @ rot_euler(x=90))
    _caixa_chanfrada(m, C, c + R @ np.array([0, 0.85, 0.2]), (1.25, 0.5, 1.5), 0.4, rot=R)
    m.caixa(C, c + R @ np.array([0, 0.8, -1.42]), (0.95, 0.34, 0.22), rot=R)
    for sx, L in ((-0.45, 6.0), (0.45, 2.2 if quebrado else 6.0)):
        a = c + R @ np.array([sx, 0.8, -1.5])
        b = c + R @ np.array([sx, 0.8, -1.5 - L])
        m.tubo(C, [tuple(a), tuple(b)], [0.2, 0.16])
        for t in np.arange(0.4, L - 0.2, 1.1):
            q = a + (b - a) * (t / L)
            m.cilindro(C, q, 0.1, 0.25, rot=R @ rot_euler(x=90))
        if L > 5:
            m.caixa(C, b + R @ np.array([0, 0, 0.25]), (0.28, 0.28, 0.32), rot=R)
            m.caixa(C, b + R @ np.array([0, 0, 0.25]), (0.32, 0.08, 0.12), rot=R, op=SUBTRAIR)
        else:
            m.octaedro(C, b + R @ np.array([0.1, 0.15, -0.1]), 0.42, rot=R @ rot_euler(x=35, z=20), op=SUBTRAIR)


def _motores(m):
    """Três naceles hexagonais na popa, com anéis escalonados e bocais ocos."""
    C, L = "casco", "luz"
    for x, y, r, meia in ((0.0, 1.0, 1.5, 1.9), (-3.0, -0.6, 1.2, 1.6), (3.0, -0.6, 1.2, 1.6)):
        zc = 13.2 + meia * 0.5
        rot = rot_euler(z=30)
        m.prisma_hex(C, (x, y, zc), r, meia, rot=rot)
        for dz in (-meia * 0.6, 0.0, meia * 0.6):
            m.prisma_hex(C, (x, y, zc + dz), r + 0.1, 0.14, rot=rot)
        m.prisma_hex(C, (x, y, zc + meia + 0.15), r * 0.92, 0.3, rot=rot)
        # bocal oco com cone interno e brasa fraca no fundo
        m.cilindro(C, (x, y, zc + meia + 0.4), 0.9, r * 0.72, rot=rot_euler(x=90), op=SUBTRAIR)
        m.cone(C, (x, y, zc + meia - 0.6), (x, y, zc + meia + 0.2), r * 0.35, 0.05)
        m.cilindro(L, (x, y, zc + meia - 0.45), 0.05, r * 0.6, rot=rot_euler(x=90))
    # aleta dorsal (uma inteira, outra partida)
    for sx, alt, corte in ((-1.0, 2.2, False), (1.0, 2.0, True)):
        m.caixa(C, (sx * 1.2, 4.5, 9.5), (0.12, alt, 1.7), rot=rot_euler(z=-sx * 12), op=TEMP_INICIO)
        m.plano(C, unit((0, 0.55, -0.83)), (0, 5.6, 8.6), op=TEMP_INTERSECTAR)
        if corte:
            m.plano(C, unit((0.3, 1.0, 0.4)), (0, 5.0, 9.5), op=TEMP_INTERSECTAR)
        m.gravar(C, 0.0)


def naufragio():
    import copy
    rot = rot_euler
    pecas = []
    passo = 0.08 * FATOR
    # --- proa: ~26 m, deitada de lado, nariz um pouco enterrado
    RA = rot(y=8, x=-3, z=24)
    tA = np.array([-1.0, 1.5, 3.0])
    m = Modelo(["casco", "luz"])
    _canhao(m, (0, 3.6, -14.6), 0, quebrado=True)
    _caixa_chanfrada(m, "casco", (0, 4.6, -6.5), (1.15, 0.3, 1.45), 0.35)   # toco da torre
    for x, z in ((0.5, -7.4), (-0.6, -5.7)):
        m.octaedro("casco", (x, 5.0, z), 0.7, rot=rot_euler(y=25, x=15), op=SUBTRAIR)
    for z in (-17.2, -8.6):   # grelhas de ventilação: rasgos secos no convés
        for k in range(5):
            m.caixa("casco", (1.9, 3.6, z + k * 0.32), (0.45, 0.08, 0.07), op=SUBTRAIR)
    _chao_local(m, RA, tA, ["casco", "luz"])
    ext = {"casco": (_nave_kernel(1, -3.0, 11, -8.5, (0.4, -13.0, 1.5, 1.0), RA, tA, 0), None),
           "luz": (_nave_kernel(1, -3.0, 11, -8.5, (0.4, -13.0, 1.5, 1.0), RA, tA, 1), None)}
    ma = malhar(m, (-5.5, -3.4, -29.4), (5.5, 6.2, 0.6), passo, {"casco": tri(26000), "luz": tri(1800)},
                extra=ext, banda=1.6, angulo_duro={"casco": 35, "luz": 35}, manter=("luz",))
    pecas.append(_por_no_mundo(ma, RA, tA))
    # --- popa: ~17 m, desalinhada e tombada para o outro lado
    RB = rot(y=-24, x=2, z=-13)
    tB = np.array([4.0, 1.7, 7.0])
    m = Modelo(["casco", "luz"])
    _motores(m)
    _chao_local(m, RB, tB, ["casco", "luz"])
    ext = {"casco": (_nave_kernel(-1, -3.4, 23, 2.0, (0.2, 6.5, 1.1, -1.0), RB, tB, 0), None),
           "luz": (_nave_kernel(-1, -3.4, 23, 2.0, (0.2, 6.5, 1.1, -1.0), RB, tB, 1), None)}
    mb = malhar(m, (-5.5, -3.4, -6.6), (5.5, 6.0, 16.9), passo, {"casco": tri(19000), "luz": tri(1400)},
                extra=ext, banda=1.6, angulo_duro={"casco": 35, "luz": 35}, manter=("luz",))
    pecas.append(_por_no_mundo(mb, RB, tB))
    # --- torre de comando arrancada, caída ao lado da proa
    RC = rot(y=35, z=84)
    tC = np.array([-8.8, 1.2, -9.5])
    m = Modelo(["casco", "luz"])
    _torre(m)
    _chao_local(m, RC, tC, ["casco", "luz"])
    mc = malhar(m, (-2.5, -0.5, -2.6), (2.5, 9.0, 2.2), passo * 0.8, {"casco": tri(7000), "luz": tri(400)},
                banda=1.6, angulo_duro={"casco": 35, "luz": 35}, manter=("luz",))
    pecas.append(_por_no_mundo(mc, RC, tC))
    # --- destroços soltos no mundo: tubo de canhão partido, chapas, costela
    m = Modelo(["casco", "luz"])
    R = rot(y=62, z=6)
    a = np.array([7.5, 0.12, -17.0])
    b = a + R @ np.array([0, 0, -3.4])
    m.tubo("casco", [tuple(a), tuple(b)], [0.19, 0.16])
    for t in (0.5, 1.6, 2.7):
        m.cilindro("casco", a + (b - a) * t / 3.4, 0.1, 0.25, rot=R @ rot_euler(x=90))
    m.octaedro("casco", a + R @ np.array([0.1, 0.1, 0.2]), 0.4, rot=rot_euler(x=30, y=10), op=SUBTRAIR)
    rng = np.random.default_rng(900)
    for c in ((-6.5, 0.1, 1.5), (5.8, 0.15, -1.0), (-3.0, 0.1, 6.0), (8.5, 0.1, 9.0), (-7.5, 0.1, -20.0)):
        _caixa_chanfrada(m, "casco", c, (rng.uniform(0.6, 1.1), 0.07, rng.uniform(0.45, 0.8)), 0.12,
                         rot=rot(y=rng.uniform(0, 180), x=rng.uniform(-14, 14), z=rng.uniform(-10, 10)))
    # costela solta: arco de anel retangular
    Rr = rot(y=-30, z=20)
    cr = np.array([-1.0, 0.6, 4.2])
    m.cilindro("casco", cr, 0.12, 3.3, rot=Rr, op=TEMP_INICIO)
    m.cilindro("casco", cr, 0.5, 2.85, rot=Rr, op=TEMP_SUBTRAIR)
    m.plano("casco", Rr @ unit(np.array([1.0, 0, 0.3])), cr + Rr @ np.array([1.2, 0, 0]), op=TEMP_INTERSECTAR)
    m.gravar("casco", 0.0)
    m.plano("casco", (0, -1, 0), (0, 0, 0), op=INTERSECTAR)
    md = malhar(m, (-9.5, -0.2, -22.0), (10.0, 3.6, 11.0), passo, {"casco": tri(4000)},
                banda=1.6, angulo_duro={"casco": 35})
    pecas.append(md)
    casco = _juntar([p_["casco"] for p_ in pecas if "casco" in p_])
    luz = _juntar([p_["luz"] for p_ in pecas if "luz" in p_])
    return {"naufragio__casco": casco, "naufragio__luz": luz}



# =============================================================================
PECAS = {}
for _i in range(4):
    PECAS["rocha%d" % _i] = (lambda i: (lambda: rocha(i)))(_i)
for _i in range(2):
    PECAS["pilar%d" % _i] = (lambda i: (lambda: pilar(i)))(_i)
PECAS["arco"] = arco
for _i in range(3):
    PECAS["coral_ramo%d" % _i] = (lambda i: (lambda: coral_ramo(i)))(_i)
PECAS["coral_cerebro"] = coral_cerebro
PECAS["coral_leque"] = coral_leque
PECAS["anemona"] = anemona
PECAS["alga"] = alga
PECAS["baleia"] = baleia
PECAS["naufragio"] = naufragio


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


def construir(nome, fn):
    r = fn()
    if isinstance(r, dict) and "modelo" in r:
        r = dict(r)
        m = r.pop("modelo")
        args = dict(r)
        bmin, bmax, passo, alvos = args.pop("bmin"), args.pop("bmax"), args.pop("passo"), args.pop("alvos")
        return {"%s__%s" % (nome, c): mm for c, mm in malhar(m, bmin, bmax, passo, alvos, **args).items()}
    return r


def main():
    so = None
    saida = SAIDA
    for a in sys.argv:
        if a.startswith("--so="):
            so = a[5:].split(",")
        if a.startswith("--saida="):
            saida = a[8:]
    todas = {}
    t0 = time.time()
    for nome, fn in PECAS.items():
        if so and nome not in so:
            antigas = _ler_cache(nome)
            if antigas is not None:
                todas.update(antigas)
                continue
        t1 = time.time()
        print(nome)
        malhas = construir(nome, fn)
        for no, mm in malhas.items():
            b = mm.bounds
            print("  %s: %d tri  [%.2f %.2f %.2f] .. [%.2f %.2f %.2f]  (%.1fs)" % (no, len(mm.faces), *b[0], *b[1], time.time() - t1))
        _salvar_cache(nome, malhas)
        todas.update(malhas)
    sdf.exportar(todas, saida)
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

"""
GALÁXIA X — núcleo de escultura para PERSONAGENS (humanos e humanoides).

Estende ferramentas/esculpir/sdf.py (que continua intocado) com o que a
escultura de rostos pede:
  * operações de GRUPO: subtrair/intersectar um grupo temporário inteiro
    (fenda das pálpebras, recorte de roupas, cortes de mechas);
  * margem de descarte proporcional ao voxel (as peças aqui são medidas
    em decímetros — um rosto tem ~2 unidades —, e a margem fixa de 0.5 do
    sdf.py deixaria tudo lento);
  * oclusão de ambiente com escala própria e canais extras nas cores dos
    vértices (máscaras de lábio/mucosa, peso da mandíbula, direção de fio
    de cabelo), calculados por uma função por campo.

Unidade: 1 = 10 cm (decímetro). Frente = -Z, cima = +Y.
"""
import math
import os
import time

import numpy as np
from numba import njit, prange

import sdf
from sdf import (ESFERA, UNIR, SUBTRAIR, INTERSECTAR, TEMP_INICIO, TEMP_INTERSECTAR,  # noqa: F401
                 TEMP_SUBTRAIR, TEMP_UNIR, TEMP_GRAVAR, DESLOCAR, PLANO, Modelo, rot_euler, base_y)

# operações novas (números livres depois das do sdf.py)
GRUPO_SUB = 9     # campo = campo - grupo temporário (suave)
GRUPO_INTER = 10  # campo = campo ∩ grupo temporário (suave)
RADIAL = 20       # tipo de primitiva: superfície radial por tabela (cabeças)

# tabelas radiais (NT, NY, NA): raio da seção horizontal por altura e ângulo
TABELAS = [np.zeros((4, 4))]


def radial(m, campo, tabela, y0, dy, da, centro=(0.0, 0.0), k=0.0, op=UNIR):
    """Superfície radial em volta de um eixo vertical (x = centro[0], z = centro[1]).
    tabela[i, j] = raio na altura y0 + i*dy e no ângulo j*da (0 = frente -Z,
    pi = trás; simétrica em X)."""
    TABELAS.append(np.ascontiguousarray(tabela, np.float64))
    idx = len(TABELAS) - 1
    ny, na = tabela.shape
    # respeita só a TRANSLAÇÃO do referencial atual (cabeças deslocadas no corpo)
    _, t = m._pilha[-1]
    y0 = y0 + t[1]
    centro = (centro[0] + t[0], centro[1] + t[2])
    return m._add(RADIAL, op, campo, k, (centro[0], y0 + dy * (ny - 1) * 0.5, centro[1]), None,
                  [idx, y0, dy, ny, da, na], 1e6)


def _tabelas_np():
    ny = max(t.shape[0] for t in TABELAS)
    na = max(t.shape[1] for t in TABELAS)
    out = np.zeros((len(TABELAS), ny, na))
    for i, t in enumerate(TABELAS):
        out[i, :t.shape[0], :t.shape[1]] = t
    return out


def subtrair_grupo(m, campo, k=0.0):
    """Fecha o grupo TEMP_* atual subtraindo-o do campo."""
    return m._add(ESFERA, GRUPO_SUB, campo, k, (0, 0, 0), None, [0.0], 1e6)


def intersectar_grupo(m, campo, k=0.0):
    return m._add(ESFERA, GRUPO_INTER, campo, k, (0, 0, 0), None, [0.0], 1e6)


def _arrays(modelo):
    tipo, op, campo, k, c, rot, par, raio = modelo.arrays()
    for i in range(len(op)):
        if op[i] in (GRUPO_SUB, GRUPO_INTER):
            raio[i] = 1e9
    return tipo, op, campo, k, c, rot, par, raio


# -----------------------------------------------------------------------------
#  Núcleo numba
# -----------------------------------------------------------------------------
@njit(cache=True, fastmath=True)
def _cr(a, b, c, d, t):
    return b + 0.5 * t * (c - a + t * (2.0 * a - 5.0 * b + 4.0 * c - d + t * (3.0 * (b - c) + d - a)))


@njit(cache=True, fastmath=True)
def _linha(T, ti, yy, ia, na, ta):
    a0 = ia - 1
    a1 = ia
    a2 = ia + 1
    a3 = ia + 2
    if a0 < 0:
        a0 = -a0
    if a2 > na - 1:
        a2 = 2 * (na - 1) - a2
    if a3 > na - 1:
        a3 = 2 * (na - 1) - a3
    return _cr(T[ti, yy, a0], T[ti, yy, a1], T[ti, yy, a2], T[ti, yy, a3], ta)


@njit(cache=True, fastmath=True)
def _tab(T, ti, ny, na, fy, fa):
    """Bicúbica (Catmull-Rom) na tabela; ângulo espelhado nas pontas (simetria)."""
    iy = int(math.floor(fy))
    ia = int(math.floor(fa))
    ty = fy - iy
    ta = fa - ia
    y0 = max(iy - 1, 0)
    y1 = iy
    y2 = min(iy + 1, ny - 1)
    y3 = min(iy + 2, ny - 1)
    return _cr(_linha(T, ti, y0, ia, na, ta), _linha(T, ti, y1, ia, na, ta),
               _linha(T, ti, y2, ia, na, ta), _linha(T, ti, y3, ia, na, ta), ty)


@njit(cache=True, fastmath=True)
def _radial(x, y, z, p, tabs):
    ti = int(p[0])
    y0 = p[1]
    dy = p[2]
    ny = int(p[3])
    da = p[4]
    na = int(p[5])
    rho = math.sqrt(x * x + z * z)
    ang = math.atan2(abs(x), -z)
    fy = min(max((y - y0) / dy, 0.0), ny - 1.0001)
    fa = min(max(ang / da, 0.0), na - 1.0001)
    r = _tab(tabs, ti, ny, na, fy, fa)
    h = 0.35
    gy = (_tab(tabs, ti, ny, na, min(fy + h, ny - 1.0001), fa) - _tab(tabs, ti, ny, na, max(fy - h, 0.0), fa)) / (2 * h * dy)
    ga = (_tab(tabs, ti, ny, na, fy, min(fa + h, na - 1.0001)) - _tab(tabs, ti, ny, na, fy, max(fa - h, 0.0))) / (2 * h * da)
    g = math.sqrt(1.0 + gy * gy + (ga / max(rho, 0.05)) ** 2)
    d = (rho - r) / g
    # fora da faixa de alturas: tampa (fecha em cima e embaixo)
    if y < y0:
        d = max(d, y0 - y)
    ytop = y0 + dy * (ny - 1)
    if y > ytop:
        d = max(d, y - ytop)
    return d


@njit(cache=True, fastmath=True)
def _avaliar(x, y, z, tipo, op, campo, k, c, rot, par, raio, nf, margem, tabs, saida):
    for f in range(nf):
        saida[f] = 1e9
    temp = 1e9
    for i in range(tipo.shape[0]):
        dx = x - c[i, 0]
        dy = y - c[i, 1]
        dz = z - c[i, 2]
        o = op[i]
        rb = raio[i]
        if rb < 1e8:
            dist2 = dx * dx + dy * dy + dz * dz
            lim = rb + margem
            if dist2 > lim * lim:
                if o == UNIR or o == TEMP_UNIR or o == SUBTRAIR or o == TEMP_SUBTRAIR or o == DESLOCAR:
                    continue
                if o == TEMP_INICIO:
                    temp = math.sqrt(dist2) - rb
                    continue
        qx = rot[i, 0, 0] * dx + rot[i, 0, 1] * dy + rot[i, 0, 2] * dz
        qy = rot[i, 1, 0] * dx + rot[i, 1, 1] * dy + rot[i, 1, 2] * dz
        qz = rot[i, 2, 0] * dx + rot[i, 2, 1] * dy + rot[i, 2, 2] * dz
        f = campo[i]
        if o == TEMP_GRAVAR:
            saida[f] = sdf._smin(saida[f], temp, k[i])
            temp = 1e9
            continue
        if o == GRUPO_SUB:
            saida[f] = sdf._smax(saida[f], -temp, k[i])
            temp = 1e9
            continue
        if o == GRUPO_INTER:
            saida[f] = sdf._smax(saida[f], temp, k[i])
            temp = 1e9
            continue
        if tipo[i] == RADIAL:
            d = _radial(dx, dy + c[i, 1], dz, par[i], tabs)
        else:
            d = sdf._prim(tipo[i], qx, qy, qz, par[i])
        if o == UNIR:
            saida[f] = sdf._smin(saida[f], d, k[i])
        elif o == SUBTRAIR:
            saida[f] = sdf._smax(saida[f], -d, k[i])
        elif o == INTERSECTAR:
            saida[f] = sdf._smax(saida[f], d, k[i])
        elif o == TEMP_INICIO:
            temp = d
        elif o == TEMP_INTERSECTAR:
            temp = sdf._smax(temp, d, k[i])
        elif o == TEMP_SUBTRAIR:
            temp = sdf._smax(temp, -d, k[i])
        elif o == TEMP_UNIR:
            temp = sdf._smin(temp, d, k[i])
        elif o == DESLOCAR:
            lim = par[i, 11] if par[i, 11] > 0.0 else 0.6
            if abs(saida[f]) < lim:
                saida[f] = saida[f] + d


@njit(parallel=True, cache=True)
def _grade(origem, passo, nx, ny, nz, bloco, banda, tipo, op, campo, k, c, rot, par, raio, nf, margem, tabs, sel, nsai):
    # sel[f] = índice de saída do campo f (-1: avaliado mas não guardado) — limita a memória
    vol = np.empty((nsai, nx, ny, nz), np.float32)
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
        _avaliar(origem[0] + i * bloco * passo, origem[1] + j * bloco * passo, origem[2] + l * bloco * passo,
                 tipo, op, campo, k, c, rot, par, raio, nf, margem, tabs, tmp)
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
            if sel[f] < 0:
                continue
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
                        _avaliar(origem[0] + gx * passo, origem[1] + gy * passo, origem[2] + gz * passo,
                                 tipo, op, campo, k, c, rot, par, raio, nf, margem, tabs, tmp)
                        for f in range(nf):
                            if sel[f] >= 0:
                                vol[sel[f], gx, gy, gz] = tmp[f]
                    else:
                        u = a / bloco
                        v = b / bloco
                        w = e / bloco
                        for f in range(nf):
                            if sel[f] < 0:
                                continue
                            c00 = grosso[f, i, j, l] * (1 - u) + grosso[f, i + 1, j, l] * u
                            c01 = grosso[f, i, j, l + 1] * (1 - u) + grosso[f, i + 1, j, l + 1] * u
                            c10 = grosso[f, i, j + 1, l] * (1 - u) + grosso[f, i + 1, j + 1, l] * u
                            c11 = grosso[f, i, j + 1, l + 1] * (1 - u) + grosso[f, i + 1, j + 1, l + 1] * u
                            c0 = c00 * (1 - v) + c10 * v
                            c1 = c01 * (1 - v) + c11 * v
                            vol[sel[f], gx, gy, gz] = c0 * (1 - w) + c1 * w
    return vol


@njit(parallel=True, cache=True)
def _pontos(pts, tipo, op, campo, k, c, rot, par, raio, nf, margem, tabs):
    n = pts.shape[0]
    out = np.empty((n, nf), np.float64)
    for i in prange(n):
        tmp = np.empty(nf)
        _avaliar(pts[i, 0], pts[i, 1], pts[i, 2], tipo, op, campo, k, c, rot, par, raio, nf, margem, tabs, tmp)
        for f in range(nf):
            out[i, f] = tmp[f]
    return out


def avaliar(modelo, pts, margem=0.08):
    arr = _arrays(modelo)
    return _pontos(np.ascontiguousarray(pts, np.float64), *arr, len(modelo.campos), float(margem), _tabelas_np())


# -----------------------------------------------------------------------------
#  Malha
# -----------------------------------------------------------------------------
def malhar(modelo, bmin, bmax, passo, alvos, suavizar=None, angulo_duro=None, verbose=True, banda=1.25,
           ao_escala=0.25, extras=None, ao_forca=1.5, margem=None, metodo="dc"):
    """Gera um trimesh por campo listado em 'alvos' ({campo: triângulos}).
    extras: {campo: f(malha, avaliar_fn) -> (B, A)} — canais extras das cores
    (0..1). Sem extra, B = 0 (marca "tem oclusão") e A = 1.
    Cores: R = oclusão, G = convexidade, B/A = extras."""
    import trimesh
    from skimage.measure import marching_cubes
    import pyfqmr
    bmin = np.array(bmin, float)
    bmax = np.array(bmax, float)
    n = np.ceil((bmax - bmin) / passo).astype(int) + 1
    if margem is None:
        margem = max(0.06, passo * 11.0)
    arr = _arrays(modelo)
    nf = len(modelo.campos)
    tabs = _tabelas_np()
    # campos pedidos em lotes, para a grade caber na memória (~0,8 GB por lote)
    pedidos = [fi for fi, nome in enumerate(modelo.campos) if nome in alvos]
    por_lote = max(1, int(0.8e9 // (4.0 * n[0] * n[1] * n[2])))
    malhas = {}
    for l0 in range(0, len(pedidos), por_lote):
        lote = pedidos[l0:l0 + por_lote]
        sel = np.full(nf, -1, np.int64)
        for o, fi in enumerate(lote):
            sel[fi] = o
        t0 = time.time()
        vol = _grade(bmin, passo, int(n[0]), int(n[1]), int(n[2]), 4, float(banda), *arr, nf, float(margem), tabs, sel, len(lote))
        if verbose:
            print(f"  grade {n[0]}x{n[1]}x{n[2]} ({len(modelo.prims)} prims, {len(lote)} campos) em {time.time() - t0:.1f}s")
        malhas.update(_malhar_lote(modelo, vol, sel, alvos, arr, nf, margem, tabs, bmin, passo, suavizar, angulo_duro,
                                   verbose, ao_escala, extras, ao_forca, metodo))
        del vol
    return malhas


def _malhar_lote(modelo, vol, sel, alvos, arr, nf, margem, tabs, bmin, passo, suavizar, angulo_duro, verbose, ao_escala,
                 extras, ao_forca, metodo):
    import trimesh
    from skimage.measure import marching_cubes
    import pyfqmr
    suavizar = suavizar or {}
    angulo_duro = angulo_duro or {}
    extras = extras or {}

    def aval(pts):
        return _pontos(np.ascontiguousarray(pts, np.float64), *arr, nf, float(margem), tabs)

    malhas = {}
    for fi, nome in enumerate(modelo.campos):
        if nome not in alvos or sel[fi] < 0:
            continue
        v = vol[sel[fi]]
        if v.min() > 0 or v.max() < 0:
            continue
        v = np.pad(v, 1, constant_values=1.0)
        if metodo == "dc":
            # dual contouring: vértices sobre as quinas e vincos reais do SDF
            from dc import dual_contouring
            eps = passo * 0.1

            def grad(pts, fi=fi):
                g = np.zeros_like(pts)
                for eixo in range(3):
                    d = np.zeros(3)
                    d[eixo] = eps
                    g[:, eixo] = aval(pts + d)[:, fi] - aval(pts - d)[:, fi]
                return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-12)
            verts, faces = dual_contouring(v, bmin - passo, passo, grad)
        else:
            verts, faces, _, _ = marching_cubes(v, 0.0, spacing=(passo, passo, passo), allow_degenerate=False)
            verts += bmin - passo
        m = trimesh.Trimesh(verts, faces, process=True)
        if m.volume < 0:
            m.invert()
        it = suavizar.get(nome, 0 if metodo == "dc" else 6)
        if it > 0:
            trimesh.smoothing.filter_taubin(m, lamb=0.5, nu=-0.53, iterations=it)
        alvo = alvos[nome]
        if len(m.faces) > alvo:
            s = pyfqmr.Simplify()
            s.setMesh(m.vertices, m.faces)
            s.simplify_mesh(target_count=alvo, aggressiveness=5, preserve_border=False, verbose=False)
            vv, ff, _ = s.getMesh()
            m = trimesh.Trimesh(vv, ff, process=True)
        if nome in angulo_duro:
            m = trimesh.graph.smooth_shade(m, angle=math.radians(angulo_duro[nome]))
        else:
            m.vertex_normals = _normais(aval, m.vertices, fi, passo * 0.5)
        _cores(aval, m, fi, ao_escala, ao_forca, extras.get(nome))
        malhas[nome] = m
        if verbose:
            print(f"  {nome}: {len(m.faces)} tri")
    return malhas


def _normais(aval, v, fi, eps):
    g = np.zeros_like(v)
    for eixo in range(3):
        d = np.zeros(3)
        d[eixo] = eps
        g[:, eixo] = aval(v + d)[:, fi] - aval(v - d)[:, fi]
    n = np.linalg.norm(g, axis=1, keepdims=True)
    return g / np.maximum(n, 1e-12)


def _cores(aval, m, fi, escala, forca, extra):
    import trimesh
    nrm = np.asarray(m.vertex_normals)
    v = np.asarray(m.vertices)
    ao = np.zeros(len(v))
    tot = 0.0
    for i, h in enumerate([0.04, 0.12, 0.3, 0.6]):
        h *= escala
        d = aval(v + nrm * h)
        dm = d.min(axis=1)
        w = 1.0 / (1.6 ** i)
        ao += w * np.clip(h - dm, 0.0, h) / h
        tot += w
    ao = np.clip(1.0 - ao / tot * forca, 0.0, 1.0)
    L = trimesh.smoothing.laplacian_calculation(m, equal_weight=True)
    lap = L.dot(v) - v
    arestas = m.edges_unique_length.mean()
    conv = np.clip(0.5 - (lap * nrm).sum(axis=1) / max(arestas, 1e-6) * 2.0, 0.0, 1.0)
    cores = np.zeros((len(v), 4), np.uint8)
    cores[:, 0] = (ao * 255).astype(np.uint8)
    cores[:, 1] = (conv * 255).astype(np.uint8)
    if extra is not None:
        r = extra(m, aval)
        if len(r) == 3:
            # extras com 3 canais: G substitui a convexidade
            g, b, a = r
            cores[:, 1] = (np.clip(g, 0, 1) * 255).astype(np.uint8)
        else:
            b, a = r
        cores[:, 2] = (np.clip(b, 0, 1) * 255).astype(np.uint8)
        cores[:, 3] = (np.clip(a, 0, 1) * 255).astype(np.uint8)
    else:
        cores[:, 2] = 0
        cores[:, 3] = 255
    m.visual.vertex_colors = cores


# -----------------------------------------------------------------------------
#  Utilidades geométricas
# -----------------------------------------------------------------------------
def nz(v):
    v = np.array(v, float)
    return v / np.linalg.norm(v)


def catmull(pts, n):
    pts = [np.array(p, float) for p in pts]
    pts = [pts[0]] + pts + [pts[-1]]
    out = []
    seg = len(pts) - 3
    for i in range(n):
        t = i / (n - 1) * seg
        kk = min(int(t), seg - 1)
        u = t - kk
        p0, p1, p2, p3 = pts[kk], pts[kk + 1], pts[kk + 2], pts[kk + 3]
        out.append(0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u ** 3))
    return out


def salvar_cache(pasta, nome, malhas):
    os.makedirs(pasta, exist_ok=True)
    d = {}
    for no, mm in malhas.items():
        d[no + "|v"] = np.asarray(mm.vertices, np.float32)
        d[no + "|f"] = np.asarray(mm.faces, np.int32)
        d[no + "|n"] = np.asarray(mm.vertex_normals, np.float32)
        d[no + "|c"] = np.asarray(mm.visual.vertex_colors, np.uint8)
    np.savez_compressed(os.path.join(pasta, nome + ".npz"), **d)


def ler_cache(pasta, nome):
    import trimesh
    caminho = os.path.join(pasta, nome + ".npz")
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


# -----------------------------------------------------------------------------
#  Projeção na superfície (para sulcos, cristas e fios com profundidade exata)
# -----------------------------------------------------------------------------
def gradiente(modelo, pts, ci=0, eps=0.002):
    pts = np.asarray(pts, float)
    g = np.zeros_like(pts)
    for e in range(3):
        d = np.zeros(3)
        d[e] = eps
        g[:, e] = avaliar(modelo, pts + d)[:, ci] - avaliar(modelo, pts - d)[:, ci]
    return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-12)


def projetar(modelo, pts, campo, it=6):
    """Leva pontos até a superfície (nível zero) do campo. Devolve (pontos, normais)."""
    ci = modelo.campos.index(campo)
    p = np.array(pts, float).reshape(-1, 3)
    for _ in range(it):
        d = avaliar(modelo, p)[:, ci]
        n = gradiente(modelo, p, ci)
        p = p - n * d[:, None]
    return p, gradiente(modelo, p, ci)


def sulco(m, campo, pts, raios, prof, k, n_amostras=None):
    """Sulco (ruga, vinco, costura) de profundidade 'prof' ao longo da curva
    projetada na superfície atual do campo."""
    pts = np.array(pts, float)
    if n_amostras:
        pts = np.array(catmull(pts, n_amostras))
        raios = np.interp(np.linspace(0, 1, n_amostras), np.linspace(0, 1, len(raios)), raios)
        if np.ndim(prof):
            prof = np.interp(np.linspace(0, 1, n_amostras), np.linspace(0, 1, len(prof)), prof)
    s, n = projetar(m, pts, campo)
    prof = np.broadcast_to(np.asarray(prof, float), (len(s),))
    raios = np.asarray(raios, float)
    centros = s + n * (raios - prof)[:, None]
    m.tubo(campo, list(centros), list(raios), k=k, op=SUBTRAIR)
    return s, n


def crista(m, campo, pts, raios, altura, k, n_amostras=None, campo_dest=None):
    """Crista (borda, dobra, cordão) de altura 'altura' sobre a superfície."""
    pts = np.array(pts, float)
    if n_amostras:
        pts = np.array(catmull(pts, n_amostras))
        raios = np.interp(np.linspace(0, 1, n_amostras), np.linspace(0, 1, len(raios)), raios)
        if np.ndim(altura):
            altura = np.interp(np.linspace(0, 1, n_amostras), np.linspace(0, 1, len(altura)), altura)
    s, n = projetar(m, pts, campo)
    alt = np.broadcast_to(np.asarray(altura, float), (len(s),))
    raios = np.asarray(raios, float)
    centros = s - n * (raios - alt)[:, None]
    m.tubo(campo_dest or campo, list(centros), list(raios), k=k)
    return s, n

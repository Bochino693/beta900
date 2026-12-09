"""
GALÁXIA X — VERDÂNIA (Cânion das Árvores Gigantes): cenário esculpido.

Gera res://modelos3d/selva.glb, lido por ModelosSelva (scripts/modelos_selva.gd).
Cada nó se chama "<peça>__<campo>" e já está nas coordenadas locais da peça
(cima = +Y, metros, base em y = 0).

  arvore0..4      árvores gigantes alienígenas (5 variantes), cada uma com três
                  níveis de detalhe: "arvoreN" (perto, até ~15 mil tri),
                  "arvoreN_m" (meio, <= 3 mil) e "arvoreN_l" (longe, ~700).
                  Campos: casca (lenho + fungos de prateleira marcados em
                  COLOR.b) e folha (cards de folhas com recorte alfa).
  tronco_caido    tronco tombado de 90 m com casca, musgo e raízes partidas
  cipo0, cipo1    cipós trançados com folhas de verdade
  flor0..2        flores alienígenas (pétalas com dobra, estames acesos)
  samambaia0..1   samambaias (frondes pinadas em arco)
  capim0..1       touceiras de capim de lâminas dobradas
  rocha0..3       rochas partidas com estratos; penhasco0..1 (afloramentos)
  torre_base, torre_seg, torre_topo   torre de mineração treliçada da Legião
  ave             ave planadora (asas de penas separadas; o bater de asas é
                  feito no shader, por instância de MultiMesh)

Lenho, rochas e torre saem do escultor SDF (sdf.py) por DUAL CONTOURING
(dc.py, quinas vivas, sem Taubin). A casca ganha um relevo próprio (numba):
placas de Voronoi alongadas ao longo de cada galho, torcidas em espiral, com
sulcos fundos entre elas. Folhas, frondes, pétalas, capim e cabos finos são
malhas diretas (com UV para o recorte procedural das folhas no shader).

Cores de vértice (lidas pelos shaders de ModelosSelva):
  lenho/rocha/torre   R = oclusão, G = convexidade, B = 1 nos fungos (lenho)
  folhas e plantas    R = oclusão, G = flexão ao vento, B = 0
  UV2 (folhas)        x = semente do card, y = variação de tom

Uso:  python selva.py [--rapido] [--so=arvore0,rocha1,...] [--saida=arquivo.glb]
Sem --so refaz só o que não estiver no cache (_cache_selva/<modo>/<peça>.npz).
"""
import json
import math
import os
import struct
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_selva", "numba"))
os.environ.setdefault("NUMBA_NUM_THREADS", "2")

import numpy as np  # noqa: E402
from numba import njit, prange  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import (Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, UNIR, TEMP_INICIO,  # noqa: E402,F401
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR)
import mar  # noqa: E402  (ruídos numba, malhador com relevos, rochas)
from mar import perlin, voronoi, _suave, _hash, _hf  # noqa: E402

RAPIDO = "--rapido" in sys.argv
FATOR = 1.6 if RAPIDO else 1.0
CACHE = os.path.join(AQUI, "_cache_selva", "rapido" if RAPIDO else "final")
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "selva.glb")
CIMA = np.array([0.0, 1.0, 0.0])


def nz(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-12)


def P(passo):
    return passo * FATOR


def girar(v, eixo, ang):
    """Rodrigues: gira v em torno de eixo por ang (radianos)."""
    v = np.asarray(v, float)
    k = nz(eixo)
    return v * math.cos(ang) + np.cross(k, v) * math.sin(ang) + k * np.dot(k, v) * (1 - math.cos(ang))


def perp(d, ref=(0.0, 1.0, 0.0)):
    d = nz(d)
    t = np.cross(d, ref)
    if np.linalg.norm(t) < 1e-3:
        t = np.cross(d, (1.0, 0.0, 0.0))
    return nz(t)


def catmull(pts, n):
    return [np.asarray(p) for p in mar.catmull(pts, n)]


# =============================================================================
#  Malha final: dicionário de arrays (v, n, c, f, uv, uv2) — o que vai ao .glb
# =============================================================================
def de_trimesh(m):
    c = np.asarray(m.visual.vertex_colors, np.uint8)
    if c.shape[0] != len(m.vertices):
        c = np.full((len(m.vertices), 4), 255, np.uint8)
    return dict(v=np.asarray(m.vertices, np.float32), n=np.asarray(m.vertex_normals, np.float32),
                c=c, f=np.asarray(m.faces, np.uint32))


def juntar(*ds):
    """Concatena malhas-dicionário (mesmos atributos)."""
    ds = [d for d in ds if d is not None and len(d["f"])]
    out = {}
    off = 0
    fs = []
    for d in ds:
        fs.append(d["f"] + off)
        off += len(d["v"])
    out["f"] = np.concatenate(fs).astype(np.uint32)
    for k in ("v", "n", "c", "uv", "uv2"):
        if all(k in d for d in ds):
            out[k] = np.concatenate([d[k] for d in ds])
    return out


def ntri(d):
    return len(d["f"])


def exportar_glb(nos, caminho):
    """Grava um .glb mínimo (um nó/malha por entrada) com POSITION, NORMAL,
    COLOR_0 (RGBA u8), TEXCOORD_0/1 opcionais e índices u32."""
    buf = bytearray()
    views, accs, meshes, nodes = [], [], [], []

    def vista(b, alvo):
        while len(buf) % 4:
            buf.append(0)
        views.append({"buffer": 0, "byteOffset": len(buf), "byteLength": len(b), "target": alvo})
        buf.extend(b)
        return len(views) - 1

    def acessor(arr, ctype, tipo, alvo=34962, norm=False, limites=False):
        v = vista(arr.tobytes(), alvo)
        a = {"bufferView": v, "componentType": ctype, "count": int(arr.shape[0]), "type": tipo}
        if norm:
            a["normalized"] = True
        if limites:
            a["min"] = [float(x) for x in arr.min(axis=0)]
            a["max"] = [float(x) for x in arr.max(axis=0)]
        accs.append(a)
        return len(accs) - 1

    for nome in sorted(nos):
        d = nos[nome]
        at = {"POSITION": acessor(np.ascontiguousarray(d["v"], np.float32), 5126, "VEC3", limites=True)}
        nn = np.asarray(d["n"], np.float32)
        nn = nn / np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
        at["NORMAL"] = acessor(np.ascontiguousarray(nn, np.float32), 5126, "VEC3")
        at["COLOR_0"] = acessor(np.ascontiguousarray(d["c"], np.uint8), 5121, "VEC4", norm=True)
        if "uv" in d:
            at["TEXCOORD_0"] = acessor(np.ascontiguousarray(d["uv"], np.float32), 5126, "VEC2")
        if "uv2" in d:
            at["TEXCOORD_1"] = acessor(np.ascontiguousarray(d["uv2"], np.float32), 5126, "VEC2")
        ind = acessor(np.ascontiguousarray(np.asarray(d["f"], np.uint32).reshape(-1)), 5125, "SCALAR", alvo=34963)
        meshes.append({"name": nome, "primitives": [{"attributes": at, "indices": ind, "mode": 4}]})
        nodes.append({"name": nome, "mesh": len(meshes) - 1})
    gl = {"asset": {"version": "2.0", "generator": "GALAXIA X selva.py"}, "scene": 0,
          "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes,
          "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(buf)}]}
    js = json.dumps(gl, separators=(",", ":")).encode("utf-8")
    while len(js) % 4:
        js += b" "
    while len(buf) % 4:
        buf.append(0)
    total = 12 + 8 + len(js) + 8 + len(buf)
    with open(caminho, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(buf), 0x004E4942))
        f.write(bytes(buf))


# =============================================================================
#  Malhador (SDF + relevos -> dual contouring -> redução -> normais e AO)
# =============================================================================
def malhar(m, bmin, bmax, passo, alvos, extra=None, duro=None, banda=2.0, eps_normal=None, manter=(), sombra=None):
    """Um dicionário de malha por campo. duro={campo: ângulo} separa normais
    nas quinas (superfície dura); o resto usa a normal do gradiente do SDF."""
    r = mar.malhar(m, bmin, bmax, P(passo), alvos, extra=extra, angulo_duro=duro or {}, banda=banda,
                   verbose=False, eps_normal=eps_normal, metodo="dc", manter=manter, sombra=sombra)
    return {c: de_trimesh(mm) for c, mm in r.items()}


def reduzir(d, alvo):
    """Redução extra de uma malha-dicionário (pyfqmr), cores do vértice mais próximo."""
    import pyfqmr
    import trimesh
    from scipy.spatial import cKDTree
    if ntri(d) <= alvo:
        return d
    s = pyfqmr.Simplify()
    s.setMesh(np.asarray(d["v"], np.float64), np.asarray(d["f"], np.int32))
    s.simplify_mesh(target_count=int(alvo), aggressiveness=7, preserve_border=False, verbose=False)
    vv, ff, _ = s.getMesh()
    m = trimesh.Trimesh(vv, ff, process=True)
    _, idx = cKDTree(d["v"]).query(m.vertices)
    n0 = d["n"][idx]
    n1 = np.asarray(m.vertex_normals)
    n = np.where(((n0 * n1).sum(1) > 0.3)[:, None], n0, n1)
    return dict(v=np.asarray(m.vertices, np.float32), n=n.astype(np.float32), c=d["c"][idx], f=np.asarray(m.faces, np.uint32))


# =============================================================================
#  RELEVO DE CASCA (numba): placas de Voronoi alongadas ao longo do galho mais
#  próximo, torcidas em espiral, separadas por sulcos fundos; nós e veios.
#  Cada cadeia (fio do tronco, galho, contraforte) tem eixo médio, origem,
#  torção (rad/m), alongamento, profundidade e tamanho das placas.
# =============================================================================
class Esqueleto:
    def __init__(self):
        self.cad = []

    def add(self, pts, raios, torcao=0.0, along=3.5, prof=0.2, placa=0.9, plano=False, eixo=None, origem=None):
        pts = np.asarray(pts, float)
        ax = nz(pts[-1] - pts[0]) if eixo is None else nz(eixo)
        o = pts[0] if origem is None else np.asarray(origem, float)
        self.cad.append(dict(pts=pts, r=np.asarray(raios, float), tw=torcao, st=along, prof=prof, placa=placa,
                             plano=plano, eixo=ax, org=o))

    def arrays(self):
        sa, sb, sr, sc = [], [], [], []
        org, eix, par = [], [], []
        for ci, c in enumerate(self.cad):
            for i in range(len(c["pts"]) - 1):
                sa.append(c["pts"][i])
                sb.append(c["pts"][i + 1])
                sr.append((c["r"][i], c["r"][i + 1]))
                sc.append(ci)
            org.append(c["org"])
            eix.append(c["eixo"])
            par.append((c["tw"], c["st"], c["prof"], c["placa"], 1.0 if c["plano"] else 0.0, ci * 7 + 3))
        return (np.array(sa, float), np.array(sb, float), np.array(sr, float), np.array(sc, np.int64),
                np.array(org, float), np.array(eix, float), np.array(par, float))


@njit(cache=True, fastmath=True)
def _padrao_casca(x, y, z, o, a, pr):
    tw, st, prof, placa, sem = pr[0], pr[1], pr[2], pr[3], int(pr[5])
    vx = x - o[0]
    vy = y - o[1]
    vz = z - o[2]
    h = vx * a[0] + vy * a[1] + vz * a[2]
    ang = tw * h
    ca = math.cos(ang)
    sa = math.sin(ang)
    # a x v
    cx = a[1] * vz - a[2] * vy
    cy = a[2] * vx - a[0] * vz
    cz = a[0] * vy - a[1] * vx
    qx = vx * ca + cx * sa + a[0] * h * (1 - ca)
    qy = vy * ca + cy * sa + a[1] * h * (1 - ca)
    qz = vz * ca + cz * sa + a[2] * h * (1 - ca)
    # comprime ao longo do eixo: placas compridas no sentido do crescimento
    k = 1.0 / st - 1.0
    qx += a[0] * h * k
    qy += a[1] * h * k
    qz += a[2] * h * k
    f = 1.0 / placa
    # leve ondulação do domínio: sulcos que serpenteiam
    wx = perlin(qx * f * 0.35, qy * f * 0.35, qz * f * 0.35, sem + 5) * 0.45
    wz = perlin(qx * f * 0.35 + 9.1, qy * f * 0.35, qz * f * 0.35, sem + 6) * 0.45
    f1, f2, hc = voronoi(qx * f + wx, qy * f, qz * f + wz, sem)
    borda = (f2 - f1) * 0.5 * placa
    larg = 0.16 * placa
    t = 1.0 - _suave(0.0, larg, borda)
    sulco = t * t * (3.0 - 2.0 * t)
    # topo das placas: cada placa inclinada/recuada de um jeito (degraus)
    topo = (_hf(hc, 2) - 0.5) * 0.35 + perlin(qx * f * 2.3, qy * f * 2.3, qz * f * 2.3, sem + 9) * 0.25
    # fissuras finas dentro das placas (veio fibroso)
    fino = 1.0 - abs(perlin(qx * f * 3.1, qy * f * 0.9, qz * f * 3.1, sem + 11))
    fino = max(fino - 0.86, 0.0) / 0.14
    return prof * (sulco + topo * 0.35 + fino * 0.25)


@njit(parallel=True, fastmath=True, cache=True)
def _k_casca(pts, d, sa, sb, sr, sc, org, eix, par, mistura):
    n = pts.shape[0]
    ns = sa.shape[0]
    out = np.empty(n)
    for i in prange(n):
        x = pts[i, 0]
        y = pts[i, 1]
        z = pts[i, 2]
        b1 = 1e9
        c1 = -1
        b2 = 1e9
        c2 = -1
        for s in range(ns):
            ci = sc[s]
            plano = par[ci, 4] > 0.5
            ax = sb[s, 0] - sa[s, 0]
            ay = sb[s, 1] - sa[s, 1]
            az = sb[s, 2] - sa[s, 2]
            px = x - sa[s, 0]
            py = y - sa[s, 1]
            pz = z - sa[s, 2]
            if plano:
                ay = 0.0
                py = 0.0
            l2 = ax * ax + ay * ay + az * az
            t = 0.0
            if l2 > 1e-12:
                t = (px * ax + py * ay + pz * az) / l2
                t = min(max(t, 0.0), 1.0)
            dx = px - ax * t
            dy = py - ay * t
            dz = pz - az * t
            dd = math.sqrt(dx * dx + dy * dy + dz * dz) - (sr[s, 0] + (sr[s, 1] - sr[s, 0]) * t)
            if dd < b1:
                if ci != c1:
                    b2 = b1
                    c2 = c1
                b1 = dd
                c1 = ci
            elif dd < b2 and ci != c1:
                b2 = dd
                c2 = ci
        disp = _padrao_casca(x, y, z, org[c1], eix[c1], par[c1])
        if c2 >= 0:
            w = 0.5 * (1.0 - _suave(0.0, mistura, b2 - b1))
            if w > 0.001:
                disp = disp * (1.0 - w) + _padrao_casca(x, y, z, org[c2], eix[c2], par[c2]) * w
        out[i] = d[i] + disp
    return out


def relevo_casca(esq, mistura=0.6):
    arr = esq.arrays()
    return lambda pts, d: _k_casca(pts, d, *arr, mistura)


# =============================================================================
#  ÁRVORES GIGANTES — esqueleto de "fios" torcidos: cada fio nasce num
#  contraforte, sobe torcendo em espiral junto com os outros (o tronco é a
#  união deles, com caneluras fundas entre os fios) e, na copa, sai como um
#  galho principal que bifurca. As pontas dos galhos carregam as massas de
#  folhas (cards com recorte alfa, em camadas).
# =============================================================================
ARVORES = [
    # 0 SUMAÚMA: contrafortes enormes, tronco reto pouco torcido, copa em guarda-chuva de dois andares
    dict(nome="sumauma", copa=40.0, raio=2.45, fios=5, torcao=0.035, incl=(0.03, -0.02), afinar=0.3,
         contrafortes=6, cf_comp=(6.0, 8.5), cf_alt=(6.5, 8.5), cf_esp=0.55,
         galho_elev=(28, 42), galho_comp=(10.0, 13.0), niveis=2, abrir=(22, 34), subir=0.10, encurtar=0.62,
         alturas_fio=(0.0, 0.0), pads=(5.0, 2.2), andar2=True, nos=7, fungos=5, semente=11),
    # 1 TORCIDA: quatro fios em espiral forte, tronco inclinado, copa em andares desencontrados
    dict(nome="torcida", copa=39.0, raio=2.35, fios=4, torcao=0.11, incl=(0.10, 0.05), afinar=0.28,
         contrafortes=4, cf_comp=(4.5, 6.0), cf_alt=(4.5, 6.0), cf_esp=0.6,
         galho_elev=(22, 48), galho_comp=(8.0, 12.0), niveis=2, abrir=(24, 38), subir=0.06, encurtar=0.66,
         alturas_fio=(-7.0, 2.0), pads=(3.8, 1.6), andar2=False, nos=9, fungos=7, semente=23),
    # 2 CANDELABRO: o tronco se divide no alto em dois líderes, cada um com a sua copa
    dict(nome="candelabro", copa=34.0, raio=2.5, fios=6, torcao=0.05, incl=(-0.02, 0.03), afinar=0.25,
         contrafortes=5, cf_comp=(5.0, 7.0), cf_alt=(5.5, 7.0), cf_esp=0.55,
         galho_elev=(50, 64), galho_comp=(10.0, 12.0), niveis=2, abrir=(22, 32), subir=0.1, encurtar=0.62,
         alturas_fio=(0.0, 0.0), pads=(3.6, 1.5), andar2=False, nos=6, fungos=6, semente=37, lideres=2),
    # 3 PAGODE: fuste alto e reto, verticilos de galhos horizontais em três andares, flecha no topo
    dict(nome="pagode", copa=31.0, raio=2.3, fios=5, torcao=0.06, incl=(0.0, 0.0), afinar=0.35,
         contrafortes=5, cf_comp=(4.5, 6.5), cf_alt=(5.0, 6.5), cf_esp=0.5,
         galho_elev=(4, 14), galho_comp=(8.0, 10.5), niveis=1, abrir=(26, 36), subir=0.02, encurtar=0.62,
         alturas_fio=(0.0, 0.0), pads=(3.4, 1.25), andar2=False, nos=8, fungos=8, semente=41, andares=3),
    # 4 ESTRANGULADORA: muitos fios finos com vãos entre eles (rede de raízes), copa larga
    dict(nome="estranguladora", copa=36.0, raio=2.6, fios=9, torcao=0.07, incl=(0.04, 0.0), afinar=0.22,
         contrafortes=0, cf_comp=(0, 0), cf_alt=(0, 0), cf_esp=0.5,
         galho_elev=(20, 40), galho_comp=(9.0, 12.5), niveis=2, abrir=(24, 36), subir=0.08, encurtar=0.64,
         alturas_fio=(-3.0, 1.0), pads=(4.0, 1.6), andar2=True, nos=0, fungos=5, semente=53, rede=True),
]


class Arvore:
    """Constrói o SDF do lenho e a lista de massas de folhas de uma variante."""

    def __init__(self, i, simples=False):
        self.cfg = ARVORES[i]
        self.i = i
        self.simples = simples          # LOD: sem nós, fungos, nem galhos finos
        self.rng = np.random.default_rng(self.cfg["semente"])
        self.m = Modelo(["casca"])
        self.esq = Esqueleto()
        self.pads = []                  # (centro, raio, espessura, normal_media, giro, lobos)
        self.fungos = []                # (ponto, normal, tamanho)
        self.tubos = []                 # (pts, raios) para fungos/nós
        self.construir()

    # --- eixo do tronco e raio ------------------------------------------------
    def eixo(self, y):
        c = self.cfg
        H = c["copa"]
        t = max(y, 0.0) / H
        return np.array([c["incl"][0] * t * t * H + 0.35 * math.sin(y * 0.21 + 1.0),
                         y,
                         c["incl"][1] * t * t * H + 0.3 * math.sin(y * 0.17 + 2.3)])

    def raio(self, y):
        c = self.cfg
        t = max(y, 0.0) / c["copa"]
        return c["raio"] * (1.0 - c["afinar"] * t) * (1.0 + 0.28 * math.exp(-max(y, 0.0) / 3.0))

    def tubo(self, pts, raios, k, ki=None, **esq):
        if self.simples and max(raios) < 0.42:
            return
        pts = [np.asarray(p, float) for p in pts]
        self.m.tubo("casca", [tuple(p) for p in pts], list(raios), k=k, k_interno=(k * 0.4 if ki is None else ki))
        self.esq.add(pts, raios, **esq)
        self.tubos.append((np.array(pts), np.array(raios)))

    # --- construção -----------------------------------------------------------
    def construir(self):
        c = self.cfg
        rng = self.rng
        H = c["copa"]
        nf = c["fios"]
        rede = c.get("rede", False)
        lideres = c.get("lideres", 1)
        fase0 = rng.uniform(0, math.tau)
        topos = []
        for j in range(nf):
            phi0 = fase0 + math.tau * j / nf + rng.uniform(-0.2, 0.2)
            # cada fio termina numa altura própria (copa em andares desencontrados)
            hj = H + rng.uniform(*c["alturas_fio"])
            lid = j % lideres
            ys = np.linspace(-1.5, hj, 16)
            pts, rr = [], []
            for y in ys:
                phi = phi0 + c["torcao"] * y
                R = self.raio(y)
                rho = R * (0.62 if rede else 0.58)
                cen = self.eixo(y)
                if lideres > 1 and y > H * 0.72:
                    # candelabro: os fios de cada líder se afastam do eixo
                    s = (y - H * 0.72) / (H * 0.28)
                    ang_l = fase0 + math.pi * lid
                    cen = cen + np.array([math.cos(ang_l), 0, math.sin(ang_l)]) * (s * s * 4.2)
                    rho *= 1.0 - 0.35 * s
                pts.append(cen + rho * np.array([math.cos(phi), 0.0, math.sin(phi)]))
                rr.append(R * (0.3 if rede else 0.56) * (1.0 + (0.25 if rede else 0.0) * math.exp(-max(y, 0) / 2.0)))
            k = c["raio"] * (0.12 if rede else 0.2)
            self.tubo(pts, rr, k, torcao=c["torcao"], along=5.0, prof=0.24 if not rede else 0.12,
                      placa=1.1 if not rede else 0.6, eixo=(0, 1, 0), origem=self.eixo(-1.5))
            d_topo = nz(pts[-1] - pts[-3])
            topos.append((pts[-1], d_topo, rr[-1], phi0 + c["torcao"] * hj, lid))
        if rede:
            # rede da estranguladora: alma central mais fina (os vãos mostram o escuro)
            ys = np.linspace(-1.0, H * 0.9, 10)
            self.tubo([self.eixo(y) for y in ys], [self.raio(y) * 0.62 for y in ys], c["raio"] * 0.1,
                      torcao=0.0, along=3.0, prof=0.12, placa=0.7, eixo=(0, 1, 0))
            # pontes entre fios vizinhos (a malha de raízes abraçando)
            for b in range(int(nf * 2.2)):
                y0 = rng.uniform(2.0, H * 0.85)
                j = rng.integers(nf)
                a0 = self.tubos[j][0]
                a1 = self.tubos[(j + 1) % nf][0]
                ia = int(np.clip(round((y0 + 1.5) / (H + 1.5) * 15), 1, 14))
                ib = int(np.clip(ia + rng.integers(-2, 3), 1, 14))
                p0, p1 = a0[ia], a1[ib]
                meio = (p0 + p1) * 0.5 + nz(np.array([(p0 + p1)[0] * 0.5, 0, (p0 + p1)[2] * 0.5]) - self.eixo(y0) * np.array([1, 0, 1])) * 0.25
                rr = self.raio(y0) * 0.17
                self.tubo([p0, meio, p1], [rr, rr * 0.85, rr], rr * 0.6, torcao=0.0, along=2.0, prof=0.08, placa=0.5)
        # --- contrafortes (lâminas finas que se abrem no chão, em curva sinuosa)
        for j in range(c["contrafortes"]):
            ang = fase0 + math.tau * j / c["contrafortes"] + rng.uniform(-0.25, 0.25)
            self.contraforte(ang, rng.uniform(*c["cf_comp"]), rng.uniform(*c["cf_alt"]), c["cf_esp"])
        if rede:
            # raízes da estranguladora: os fios se abrem em raízes rasteiras
            for j in range(nf):
                ang = fase0 + math.tau * j / nf + rng.uniform(-0.15, 0.15)
                self.raiz_rasteira(ang, rng.uniform(4.0, 7.5))
        # --- copa
        if c.get("andares"):
            self.copa_pagode(topos)
        else:
            for (p, d, r, phi, lid) in topos:
                fora = np.array([math.cos(phi), 0.0, math.sin(phi)])
                if lideres > 1:
                    ang_l = fase0 + math.pi * lid
                    fora = nz(fora * 0.6 + np.array([math.cos(ang_l), 0, math.sin(ang_l)]))
                elev = math.radians(rng.uniform(*c["galho_elev"]))
                dg = nz(fora * math.cos(elev) + CIMA * math.sin(elev))
                self.galho(p, dg, rng.uniform(*c["galho_comp"]), r * 0.95, c["niveis"])
            if c.get("andar2"):
                # segundo andar: galhos mais curtos saindo do tronco abaixo da copa
                for j in range(3):
                    y = H * rng.uniform(0.74, 0.86)
                    phi = fase0 + math.tau * (j + 0.5) / 3 + rng.uniform(-0.3, 0.3)
                    fora = np.array([math.cos(phi), 0.0, math.sin(phi)])
                    p = self.eixo(y) + fora * self.raio(y) * 0.7
                    elev = math.radians(rng.uniform(12, 26))
                    self.galho(p, nz(fora * math.cos(elev) + CIMA * math.sin(elev)), c["galho_comp"][0] * 0.8,
                               self.raio(y) * 0.42, 1)
        if not self.simples:
            self.nos(c["nos"])
            self.marcar_fungos(c["fungos"])
        # pé reto, enterrado no chão
        self.m.plano("casca", (0, -1, 0), (0, -0.9, 0), op=INTERSECTAR)

    def contraforte(self, ang, L, Hc, esp):
        """Raiz em contraforte: lâmina vertical sinuosa que nasce alta no
        tronco e desce em curva côncava até sumir no chão, L metros além da
        casca; mais grossa no pé (cunha) e com o fio de cima arredondado."""
        rng = self.rng
        fora = np.array([math.cos(ang), 0.0, math.sin(ang)])
        lado = np.cross(CIMA, fora)
        Rb = self.raio(0.0) * 1.05
        n = 10
        fase = rng.uniform(0, math.tau)
        topo, planta, esps = [], [], []
        s0 = Rb * 0.55
        for i in range(n + 1):
            u = i / n
            s = s0 + (Rb + L - s0) * u
            t = min(1.0, max(0.0, (s - Rb * 0.9) / (L + Rb * 0.1)))
            p = self.eixo(0.0) * np.array([1, 0, 1]) + fora * s + lado * math.sin(t * 2.8 + fase) * 0.9 * t
            h = Hc * (1.0 - t) ** 1.45 + 0.2
            planta.append(p)
            topo.append(p + CIMA * h)
            esps.append(esp * (1.15 - 0.6 * t))
        for i in range(n):
            a, b = topo[i], topo[i + 1]
            dz = b - a
            Ls = np.linalg.norm(dz)
            z = nz(dz)
            x = nz(np.cross(CIMA, z))
            y = np.cross(z, x)
            th = (esps[i] + esps[i + 1]) * 0.5
            cosr = max(abs(y[1]), 0.3)
            hh = (max(a[1], b[1]) + 1.5) / (2.0 * cosr)
            cen = (a + b) * 0.5 - y * hh
            rot = np.stack([x, y, z], axis=1)
            self.m.caixa("casca", tuple(cen), (th * 0.5, hh, Ls * 0.5 + th * 0.4), arred=th * 0.48, k=0.6 if i == 0 else 0.25,
                         rot=rot)
        # pé da lâmina mais grosso, espalhando no chão
        pe = [p + CIMA * 0.15 for p in planta[2:]]
        self.m.tubo("casca", [tuple(p) for p in pe], [esps[i + 2] * 0.9 for i in range(len(pe))], k=0.35, k_interno=0.15)
        # na casca, as estrias do contraforte correm na vertical
        self.esq.add(planta, [e * 0.5 for e in esps], torcao=0.0, along=4.0, prof=0.14, placa=0.8, plano=True, eixo=(0, 1, 0))

    def raiz_rasteira(self, ang, L):
        rng = self.rng
        fora = np.array([math.cos(ang), 0.0, math.sin(ang)])
        lado = np.cross(CIMA, fora)
        R0 = self.raio(0.0) * 0.6
        pts = []
        rr = []
        for i in range(7):
            t = i / 6
            p = self.eixo(0.0) * np.array([1, 0, 1]) + fora * (R0 + L * t) + lado * math.sin(t * 3.0 + ang) * 0.6
            p[1] = 1.6 * (1 - t) ** 2 - 0.25
            pts.append(p)
            rr.append(0.55 * (1 - 0.6 * t))
        self.tubo(pts, rr, 0.5, torcao=0.0, along=2.5, prof=0.08, placa=0.5)

    def galho(self, p, d, L, r, nivel):
        """Galho em cadeia curva; bifurca em dois (às vezes três) filhos."""
        c = self.cfg
        rng = self.rng
        n = 5
        pts = [np.asarray(p, float)]
        rr = [r]
        dd = nz(d)
        for k in range(n):
            dd = nz(dd + rng.normal(size=3) * 0.12 + CIMA * c["subir"] - CIMA * 0.04 * (1 - dd[1]))
            pts.append(pts[-1] + dd * L / n)
            rr.append(r * (1.0 - 0.34 * (k + 1) / n))
        self.tubo(pts, rr, r * 0.55, ki=r * 0.15, torcao=0.03, along=3.2, prof=min(0.16, r * 0.16), placa=max(0.45, r * 0.7))
        if nivel <= 0:
            self.pad(pts[-1], dd, r)
            return
        filhos = 3 if rng.random() < 0.25 else 2
        eixo_b = perp(dd, rng.normal(size=3))
        for j in range(filhos):
            if filhos == 2:
                nd = girar(dd, eixo_b, math.radians((1 if j == 0 else -1) * rng.uniform(*c["abrir"])))
            else:
                nd = girar(girar(dd, eixo_b, math.radians(rng.uniform(*c["abrir"]))), dd, math.tau * j / 3)
            nd = nz(nd + CIMA * 0.08)
            self.galho(pts[-1], nd, L * c["encurtar"] * rng.uniform(0.85, 1.12), rr[-1] * 0.78, nivel - 1)
        if nivel >= 2 and rng.random() < 0.3:
            # galho lateral curto no meio (mais uma massa de folhas, mais baixa)
            idx = int(rng.integers(2, n))
            nd = nz(girar(dd, perp(dd, rng.normal(size=3)), math.radians(rng.uniform(40, 65))) - CIMA * 0.15)
            self.galho(pts[idx], nd, L * 0.45, rr[idx] * 0.6, 0)

    def copa_pagode(self, topos):
        """Pagode: fios seguem até a flecha; verticilos de galhos horizontais."""
        c = self.cfg
        rng = self.rng
        H = c["copa"]
        # flecha: continua o tronco até o topo, afinando
        ys = np.linspace(H * 0.9, H + 17.0, 7)
        rr = [self.raio(H) * 0.8 * (1.0 - 0.8 * (y - ys[0]) / (ys[-1] - ys[0])) for y in ys]
        self.tubo([self.eixo(y) for y in ys], rr, 0.6, torcao=0.05, along=3.0, prof=0.12, placa=0.7)
        self.pad(self.eixo(ys[-1]) + CIMA * 0.5, CIMA, 0.4, escala=0.62)
        for a in range(c["andares"]):
            y = H + a * 5.5
            esc = 1.0 - 0.24 * a
            nb = 4 if a < 2 else 3
            fase = rng.uniform(0, math.tau)
            for j in range(nb):
                phi = fase + math.tau * j / nb + rng.uniform(-0.3, 0.3)
                fora = np.array([math.cos(phi), 0.0, math.sin(phi)])
                R = self.raio(y) * 0.8
                p = self.eixo(y) + fora * R * 0.5
                elev = math.radians(rng.uniform(*c["galho_elev"]))
                self.galho(p, nz(fora * math.cos(elev) + CIMA * math.sin(elev)), rng.uniform(*c["galho_comp"]) * esc,
                           R * 0.42 * esc, c["niveis"])

    def pad(self, p, d, r, escala=1.0):
        """Massa de folhas na ponta do galho: disco lobado achatado, inclinado
        um pouco para fora (camadas de copa)."""
        c = self.cfg
        rng = self.rng
        R = c["pads"][0] * rng.uniform(0.85, 1.15) * escala
        T = c["pads"][1] * rng.uniform(0.85, 1.2) * escala
        fora = np.array([d[0], 0.0, d[2]])
        fora = nz(fora) if np.linalg.norm(fora) > 1e-3 else np.array([1.0, 0, 0])
        cen = np.asarray(p, float) + CIMA * T * 0.35 + fora * R * 0.25
        nrm = nz(CIMA + fora * rng.uniform(0.1, 0.3))
        lobos = [(rng.uniform(0, math.tau), rng.uniform(0.15, 0.32), int(rng.integers(3, 6))) for _ in range(2)]
        self.pads.append((cen, R, T, nrm, rng.uniform(0, math.tau), lobos))

    def nos(self, n):
        """Nós e cicatrizes de galho no tronco: aro saliente com o miolo fundo."""
        rng = self.rng
        H = self.cfg["copa"]
        for _ in range(n):
            y = rng.uniform(4.0, H * 0.85)
            phi = rng.uniform(0, math.tau)
            fora = np.array([math.cos(phi), 0.0, math.sin(phi)])
            R = self.raio(y) * 1.08
            p = self.eixo(y) + fora * R
            s = rng.uniform(0.35, 0.65)
            rot = base_y(fora, CIMA)
            self.m.toro("casca", tuple(p - fora * s * 0.15), s, s * 0.38, k=0.25, rot=rot)
            self.m.elipsoide("casca", tuple(p + fora * s * 0.05), (s * 0.62, s * 0.5, s * 0.62), k=0.06, rot=rot, op=SUBTRAIR)

    def marcar_fungos(self, n):
        rng = self.rng
        H = self.cfg["copa"]
        for _ in range(n):
            y = rng.uniform(3.0, H * 0.8)
            phi = rng.uniform(0, math.tau)
            fora = np.array([math.cos(phi), 0.0, math.sin(phi)])
            self.fungos.append((y, phi, int(rng.integers(2, 4)), rng.uniform(0.95, 1.45)))

    # --- limites ----------------------------------------------------------------
    def limites(self):
        lo = np.array([1e9, 1e9, 1e9])
        hi = -lo
        for pts, rr in self.tubos:
            lo = np.minimum(lo, pts.min(0) - rr.max())
            hi = np.maximum(hi, pts.max(0) + rr.max())
        for c in self.esq.cad:
            lo = np.minimum(lo, c["pts"].min(0) - 1.0)
            hi = np.maximum(hi, c["pts"].max(0) + 9.0 * np.array([0, 1, 0]) + 1.0)
        lo[1] = -1.6
        return lo - 0.8, hi + 0.8


# -----------------------------------------------------------------------------
#  Fungos de prateleira (campo próprio, grade fina, colados na casca)
# -----------------------------------------------------------------------------
def fungos_arvore(arv, casca_campo):
    """Consoles semicirculares empilhados no tronco: topo com anéis de
    crescimento em degrau, borda viva, face de baixo côncava (lamelas acesas
    no shader). Devolve a malha (COLOR.b = 255 marca fungo)."""
    rng = np.random.default_rng(arv.cfg["semente"] + 500)
    saida = []
    for (y0, phi, nfung, esc) in arv.fungos:
        m = Modelo(["fungo", "casca"])
        # um pedaço do tronco para a oclusão (não é malhado)
        ys = np.linspace(y0 - 4, y0 + 4, 5)
        m.tubo("casca", [tuple(arv.eixo(y)) for y in ys], [arv.raio(y) * 0.98 for y in ys], k=0.2)
        fora = np.array([math.cos(phi), 0.0, math.sin(phi)])
        lado = np.cross(CIMA, fora)
        cen_tr = arv.eixo(y0)
        # raio real da casca nessa direção (a casca tem caneluras)
        dist = mar.alcance_campo(casca_campo, cen_tr + CIMA * 0.0, fora, 8.0)
        for k in range(nfung):
            yy = y0 + k * rng.uniform(0.75, 1.1) * esc
            aa = phi + rng.uniform(-0.35, 0.35)
            fo = np.array([math.cos(aa), 0.0, math.sin(aa)])
            dd = mar.alcance_campo(casca_campo, arv.eixo(yy), fo, 8.0)
            s = esc * rng.uniform(0.75, 1.15) * (1.0 - 0.18 * k)
            base = arv.eixo(yy) + fo * (dd - 0.12)
            rot = base_y(CIMA, fo)
            # corpo: elipsoide achatado, cortado rente à casca
            m.elipsoide("fungo", tuple(base), (s * 0.9, s * 0.3, s * 1.1), rot=rot, op=TEMP_INICIO)
            m.plano("fungo", tuple(-fo), tuple(base - fo * 0.05), op=TEMP_INTERSECTAR)
            # face de baixo côncava, com a borda (lábio) virada para baixo
            m.elipsoide("fungo", tuple(base - CIMA * s * 0.24), (s * 0.74, s * 0.2, s * 0.92), rot=rot,
                        op=TEMP_SUBTRAIR, k=0.03)
            m.gravar("fungo")
            # anéis de crescimento em degrau no topo
            for a in range(3):
                f = 0.84 - a * 0.22
                m.elipsoide("fungo", tuple(base + CIMA * s * (0.1 + 0.06 * a)),
                            (s * 0.9 * f, s * 0.16, s * 1.1 * f), rot=rot, k=0.02)
        cc = cen_tr + fora * dist
        bb0 = np.array([cc[0] - 3.0, y0 - 0.9, cc[2] - 3.0])
        bb1 = np.array([cc[0] + 3.0, y0 + nfung * 1.45 + 0.9, cc[2] + 3.0])
        r = malhar(m, bb0, bb1, 0.05, {"fungo": 95 * nfung}, banda=2.0)
        if "fungo" in r:
            saida.append(r["fungo"])
    if not saida:
        return None
    d = juntar(*saida)
    d["c"] = d["c"].copy()
    d["c"][:, 2] = 255
    return d


def _alcance_campo(campo, origem, direcao, tmax=8.0, n=400):
    t = np.linspace(0, tmax, n)
    pts = np.asarray(origem, float)[None] + t[:, None] * nz(direcao)[None]
    d = campo(pts)[:, 0]
    fora = np.nonzero(d > 0)[0]
    return t[fora[0]] if len(fora) else tmax


mar.alcance_campo = _alcance_campo


# -----------------------------------------------------------------------------
#  Cards de folhas: cada massa vira dezenas de cards dobrados, distribuídos
#  numa casca lobada achatada. A normal é misturada com a normal "da massa"
#  (luz volumétrica, sem cara de plano) e a oclusão escurece o miolo e o
#  andar de baixo. UV para o recorte procedural; UV2 = (semente, tom).
# -----------------------------------------------------------------------------
def cards_copa(pads, rng, densidade, tamanho, y_min, y_max, dobra=0.18, segs_v=1, dobrar=True):
    V, N, C, UV, UV2, F = [], [], [], [], [], []
    nv = 0
    for (cen, R, T, nrm, giro, lobos) in pads:
        area = math.pi * R * R
        ncards = max(3, int(area * densidade))
        tam = tamanho * (R / 4.0) ** 0.5
        for _ in range(ncards):
            # ponto na casca lobada (raio com lobos e recortes)
            phi = rng.uniform(0, math.tau)
            lobo = 1.0
            for (f0, amp, nl) in lobos:
                lobo += amp * math.sin(nl * phi + f0 + giro)
            lobo = max(lobo, 0.45)
            u = rng.uniform(0.15, 1.0) ** 0.6
            rr = R * lobo * u
            hh = (rng.uniform(-1.0, 1.0)) * T * 0.5 * (1.0 - 0.55 * u * u) + T * 0.25 * (1.0 - u * u)
            loc = np.array([math.cos(phi) * rr, hh, math.sin(phi) * rr])
            # inclina a massa inteira pela normal média (camada pendida)
            B = base_y(nrm, (1.0, 0.0, 0.0))
            P0 = cen + B @ loc
            # normal da massa (elipsoide) no ponto
            ne = nz(B @ (loc / np.array([R * lobo, T * 0.6, R * lobo]) ** 2 * np.array([1, 1, 1])))
            fora_h = nz(np.array([P0[0] - cen[0], 0.0, P0[2] - cen[2]]) + rng.normal(size=3) * 0.15)
            # o card sai do miolo para fora (base perto do galho, folhas na ponta)
            t_dir = nz(fora_h * (0.55 + 0.45 * u) + ne * 0.35 + rng.normal(size=3) * 0.35)
            n_card = nz(ne - t_dir * np.dot(ne, t_dir) + rng.normal(size=3) * 0.25)
            n_card = nz(n_card - t_dir * np.dot(n_card, t_dir))
            s_dir = np.cross(n_card, t_dir)
            sz = tam * rng.uniform(0.75, 1.25)
            w = sz * rng.uniform(0.85, 1.1)
            base = P0 - t_dir * sz * 0.35
            semente = rng.uniform(0, 1)
            tom = rng.uniform(0, 1)
            # oclusão: miolo e baixo escuros; andar mais alto da copa mais claro
            alt_rel = (P0[1] - y_min) / max(y_max - y_min, 1e-3)
            ao = (0.35 + 0.65 * u) * (0.55 + 0.45 * (ne[1] * 0.5 + 0.5)) * (0.7 + 0.3 * alt_rel)
            ao = float(np.clip(ao, 0.08, 1.0))
            dob = dobra * sz * rng.uniform(0.6, 1.4)
            nu = 3 if dobrar else 2
            for iv in range(segs_v + 1):
                v = iv / segs_v
                for iu in range(nu):
                    uu = iu / (nu - 1.0)
                    # dobra em V ao longo da nervura + arco para baixo na ponta
                    off_n = dob * (1.0 - abs(uu - 0.5) * 2.0) - sz * 0.22 * v * v
                    pos = base + s_dir * (uu - 0.5) * w + t_dir * v * sz + n_card * off_n
                    nb = nz(n_card + s_dir * (uu - 0.5) * 0.6)
                    nm = nz(pos - cen)
                    nn = nz(nb * 0.35 + (ne * 0.6 + nm * 0.4) * 0.65)
                    V.append(pos)
                    N.append(nn)
                    flex = float(np.clip(v * (0.4 + 0.6 * u), 0, 1))
                    C.append((int(ao * 255), int(flex * 255), 0, 255))
                    UV.append((uu, v))
                    UV2.append((semente, tom))
            for iv in range(segs_v):
                a = nv + iv * nu
                b = a + nu
                for iu in range(nu - 1):
                    F.append((a + iu, b + iu, a + iu + 1))
                    F.append((a + iu + 1, b + iu, b + iu + 1))
            nv += (segs_v + 1) * nu
    return dict(v=np.array(V, np.float32), n=np.array(N, np.float32), c=np.array(C, np.uint8),
                f=np.array(F, np.uint32), uv=np.array(UV, np.float32), uv2=np.array(UV2, np.float32))


DENS_FOLHA = 0.62  # cards por m² de massa (perto)
TAM_CARD = 3.5


def cards_alvo(pads, semente, alvo, y0, y1, dobrar=True):
    """Cards da copa ajustando densidade e tamanho até caber no orçamento
    (cobertura parecida: menos cards, maiores)."""
    por = 4 if dobrar else 2
    dens = DENS_FOLHA
    tam = TAM_CARD
    d = None
    for _ in range(5):
        d = cards_copa(pads, np.random.default_rng(semente), dens, tam, y0, y1, dobrar=dobrar)
        n = ntri(d)
        if alvo * 0.85 <= n <= alvo * 1.04:
            break
        if n < alvo * 0.85 and dens >= DENS_FOLHA * 1.7:
            break
        f = alvo / n
        if n < alvo:
            f = min(f, 1.7 * DENS_FOLHA / dens)
        dens *= f * 0.97
        tam /= f ** 0.5
    return d


def arvore(i):
    """Três níveis de detalhe de uma variante. Devolve {nó: malha}."""
    t0 = time.time()
    arv = Arvore(i)
    lo, hi = arv.limites()
    rel = relevo_casca(arv.esq)
    print("  arvore%d: %d prims, %d cadeias, %d massas, caixa %s" % (i, len(arv.m.prims), len(arv.esq.cad), len(arv.pads),
                                                                np.round(hi - lo, 1)), flush=True)
    r = malhar(arv.m, lo, hi, 0.12, {"casca": 8800}, extra={"casca": (rel, 0.45)}, banda=2.0, eps_normal=0.1)
    casca = r["casca"]
    print("    lenho %d tri (%.0fs)" % (ntri(casca), time.time() - t0), flush=True)
    campo = mar._campo_total(arv.m, {"casca": (rel, 0.45)})
    fung = fungos_arvore(arv, campo)
    if fung is not None:
        print("    fungos %d tri" % ntri(fung), flush=True)
        casca = juntar(casca, fung)
    ys = [p[0][1] for p in arv.pads]
    y0, y1 = min(ys), max(ys)
    rng = np.random.default_rng(900 + i)
    folha = cards_alvo(arv.pads, 900 + i, 4400, y0, y1)
    print("    folhas %d tri" % ntri(folha), flush=True)
    out = {"arvore%d__casca" % i: casca, "arvore%d__folha" % i: folha}
    # --- meio: lenho sem nós/fungos/galhos finos, grade grossa; cards maiores
    arv_m = Arvore(i, simples=True)
    lo, hi = arv_m.limites()
    rm = malhar(arv_m.m, lo, hi, 0.3, {"casca": 1500}, banda=2.0)
    out["arvore%d_m__casca" % i] = rm["casca"]
    out["arvore%d_m__folha" % i] = cards_alvo(arv.pads, 950 + i, 1450, y0, y1)
    # --- longe
    rl = malhar(arv_m.m, lo, hi, 0.55, {"casca": 380}, banda=2.0)
    rl["casca"] = reduzir(rl["casca"], 420)
    out["arvore%d_l__casca" % i] = rl["casca"]
    out["arvore%d_l__folha" % i] = cards_alvo(arv.pads, 980 + i, 300, y0, y1, dobrar=False)
    for k in sorted(out):
        if "_m__" in k or "_l__" in k:
            print("    %s %d tri" % (k, ntri(out[k])), flush=True)
    print("    %.0fs" % (time.time() - t0), flush=True)
    return out


# =============================================================================
#  Cache e saída
# =============================================================================
def _salvar_cache(nome, malhas):
    os.makedirs(CACHE, exist_ok=True)
    d = {}
    for no, mm in malhas.items():
        for k, v in mm.items():
            d[no + "|" + k] = v
    np.savez_compressed(os.path.join(CACHE, nome + ".npz"), **d)


def _ler_cache(nome):
    caminho = os.path.join(CACHE, nome + ".npz")
    if not os.path.exists(caminho):
        return None
    z = np.load(caminho)
    out = {}
    for chave in z.files:
        no, k = chave.split("|")
        out.setdefault(no, {})[k] = z[chave]
    return out


PECAS = {}
for _i in range(len(ARVORES)):
    PECAS["arvore%d" % _i] = (lambda i=_i: arvore(i))


# =============================================================================
#  MALHAS DIRETAS: grade de pontos -> triângulos (folhas, lâminas, pétalas,
#  tubos finos). Atributos no mesmo formato das malhas do escultor.
# =============================================================================
def _unit(a):
    a = np.asarray(a, float)
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)


def grade(P, N=None, C=None, UV=None, UV2=None, fechar=False):
    """Malha de uma grade P[nu, nv, 3] (cada quad vira 2 triângulos).
    N: normais (None = da própria grade); C: cores RGBA u8; UV/UV2 [nu, nv, 2].
    fechar: v dá a volta (tubo). Cada triângulo é virado para concordar com
    a normal dos seus vértices; triângulos degenerados (pontas) saem."""
    P = np.asarray(P, float)
    nu, nv = P.shape[:2]
    if N is None:
        du = np.gradient(P, axis=0)
        dv = (np.roll(P, -1, axis=1) - np.roll(P, 1, axis=1)) * 0.5 if fechar else np.gradient(P, axis=1)
        N = _unit(np.cross(du, dv))
    if C is None:
        C = np.zeros((nu, nv, 4), np.uint8)
        C[..., 0] = 255
        C[..., 3] = 255
    idx = np.arange(nu * nv).reshape(nu, nv)
    jn = nv if fechar else nv - 1
    j1 = (np.arange(jn) + 1) % nv
    a = idx[:-1, :jn]
    b = idx[1:, :jn]
    c = idx[1:, j1]
    d = idx[:-1, j1]
    f = np.concatenate([np.stack([a, b, c], -1).reshape(-1, 3), np.stack([a, c, d], -1).reshape(-1, 3)])
    v = P.reshape(-1, 3)
    n = np.asarray(N, float).reshape(-1, 3)
    fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    vivo = np.linalg.norm(fn, axis=1) > 1e-12
    f = f[vivo]
    fn = fn[vivo]
    virar = (fn * n[f].sum(1)).sum(1) < 0
    f[virar] = f[virar][:, ::-1]
    out = dict(v=v.astype(np.float32), n=_unit(n).astype(np.float32), c=np.asarray(C, np.uint8).reshape(-1, 4),
               f=f.astype(np.uint32))
    if UV is not None:
        out["uv"] = np.asarray(UV, np.float32).reshape(-1, 2)
    if UV2 is not None:
        out["uv2"] = np.asarray(UV2, np.float32).reshape(-1, 2)
    return out


def cor(ao, g=0.0, b=0.0):
    """Cores RGBA u8 a partir de arrays/escalares (0..1)."""
    ao = np.asarray(ao, float)
    g = np.broadcast_to(np.asarray(g, float), ao.shape)
    b = np.broadcast_to(np.asarray(b, float), ao.shape)
    c = np.zeros(ao.shape + (4,), np.uint8)
    c[..., 0] = np.clip(ao * 255, 0, 255).astype(np.uint8)
    c[..., 1] = np.clip(g * 255, 0, 255).astype(np.uint8)
    c[..., 2] = np.clip(b * 255, 0, 255).astype(np.uint8)
    c[..., 3] = 255
    return c


def quadros(pts):
    """Referenciais por transporte paralelo ao longo de uma polilinha."""
    pts = np.asarray(pts, float)
    T = _unit(np.gradient(pts, axis=0))
    U = np.zeros_like(pts)
    U[0] = perp(T[0], (0.0, 0.0, 1.0) if abs(T[0][1]) > 0.9 else (0.0, 1.0, 0.0))
    for i in range(1, len(pts)):
        u = U[i - 1] - T[i] * np.dot(U[i - 1], T[i])
        U[i] = nz(u) if np.linalg.norm(u) > 1e-6 else perp(T[i])
    W = np.cross(T, U)
    return T, U, W


def tubo_direto(pts, raios, lados=6, ao=1.0, g=0.0, b=0.0, uvy=None, uv2=(0.0, 0.0), achatar=1.0):
    """Tubo fino (caule, cipó, estame, cabo) sem tampas. ao/g/b: escalar ou
    um valor por ponto. UV.x = volta, UV.y = uvy (0..1 ao longo)."""
    pts = np.asarray(pts, float)
    n = len(pts)
    raios = np.broadcast_to(np.asarray(raios, float), (n,))
    T, U, W = quadros(pts)
    ang = np.linspace(0, math.tau, lados, endpoint=False)
    dirs = U[:, None, :] * np.cos(ang)[None, :, None] + W[:, None, :] * np.sin(ang)[None, :, None] * achatar
    P_ = pts[:, None, :] + dirs * raios[:, None, None]
    N_ = _unit(U[:, None, :] * np.cos(ang)[None, :, None] + W[:, None, :] * np.sin(ang)[None, :, None] / achatar)
    sh = (n, lados)
    aoa = np.broadcast_to(np.asarray(ao, float).reshape(-1, 1) if np.ndim(ao) else np.asarray(ao, float), sh)
    ga = np.broadcast_to(np.asarray(g, float).reshape(-1, 1) if np.ndim(g) else np.asarray(g, float), sh)
    ba = np.broadcast_to(np.asarray(b, float).reshape(-1, 1) if np.ndim(b) else np.asarray(b, float), sh)
    yy = np.linspace(0, 1, n) if uvy is None else np.asarray(uvy, float)
    UV = np.stack(np.broadcast_arrays(ang[None, :] / math.tau, yy[:, None]), -1)
    UV2 = np.broadcast_to(np.asarray(uv2, float), sh + (2,))
    return grade(P_, N_, cor(aoa, ga, ba), UV, UV2, fechar=True)


def esfera_direta(c, r, n=6, ao=1.0, g=0.0, b=0.0, uv=(0.5, 1.0), uv2=(0.0, 0.0), esticar=(1.0, 1.0, 1.0)):
    th = np.linspace(0, math.pi, n + 1)
    ph = np.linspace(0, math.tau, n * 2, endpoint=False)
    d = np.stack([np.sin(th)[:, None] * np.cos(ph)[None, :], np.cos(th)[:, None] * np.ones_like(ph)[None, :],
                  np.sin(th)[:, None] * np.sin(ph)[None, :]], -1)
    P_ = np.asarray(c, float) + d * r * np.asarray(esticar, float)
    sh = d.shape[:2]
    return grade(P_, _unit(d / np.asarray(esticar, float)), cor(np.full(sh, ao), g, b),
                 np.broadcast_to(np.asarray(uv, float), sh + (2,)), np.broadcast_to(np.asarray(uv2, float), sh + (2,)),
                 fechar=True)


def espinha(base, h, L, elev, curva, n, expo=1.3, lado=None, torcer=0.0):
    """Linha média de fronde/lâmina/folha: sai de base na direção horizontal h
    com elevação elev (rad) e vai pendendo (curva total, rad). Devolve t,
    pontos, tangentes e o eixo lateral (com torção ao longo)."""
    h = nz(h)
    t = np.linspace(0, 1, n)
    ang = elev - curva * t ** expo
    ds = L / (n - 1)
    pts = [np.asarray(base, float)]
    for i in range(1, n):
        a = (ang[i - 1] + ang[i]) * 0.5
        pts.append(pts[-1] + ds * (math.cos(a) * h + math.sin(a) * CIMA))
    pts = np.array(pts)
    T = _unit(np.gradient(pts, axis=0))
    s0 = nz(np.cross(h, CIMA)) if lado is None else nz(lado)
    S = []
    for i in range(n):
        s = girar(s0, T[i], torcer * t[i])
        S.append(nz(s - T[i] * np.dot(s, T[i])))
    return t, pts, T, np.array(S)


def lamina_folha(base, h, L, larg, elev, curva, n=6, nx=3, dobra=0.15, torcer=0.0, perfil="lanca", ao=(0.55, 1.0),
                 flex=1.0, uv2=(0.0, 0.0), centro=None, vol=0.35, expo=1.3, lado=None, ponta_fina=True):
    """Folha/lâmina/pétala/fronde como grade: n linhas ao longo, nx colunas
    através (nx = 3: dobra em V na nervura). perfil: largura ao longo
    ("lanca" lanceolada, "fita" quase constante, "ovada", "capim", "card").
    centro: ponto do miolo da planta (normal volumétrica puxada para fora)."""
    t, pts, T, S = espinha(base, h, L, elev, curva, n, expo, lado, torcer)
    if perfil == "lanca":
        w = np.sin(math.pi * np.clip(t, 0, 1) ** 0.75) ** 0.8 + 0.12 * (1 - t)
    elif perfil == "ovada":
        w = np.sin(math.pi * np.clip(t, 0, 1) ** 0.6) ** 0.7 + 0.2 * (1 - t)
    elif perfil == "capim":
        w = (1.0 - t ** 2.2) ** 0.8
    elif perfil == "fita":
        w = (1.0 - t ** 6) ** 0.5
    else:  # card retangular (o recorte vem do shader)
        w = 1.0 - 0.2 * t
    if ponta_fina and perfil != "card":
        w = w * (1.0 - t ** 8)
    w = w * larg * 0.5
    xs = np.linspace(-1, 1, nx)
    NRM = _unit(np.cross(S, T))
    P_ = np.zeros((n, nx, 3))
    N_ = np.zeros((n, nx, 3))
    for i in range(n):
        for j, x in enumerate(xs):
            caida = dobra * (abs(x) if nx >= 3 else 0.0)
            P_[i, j] = pts[i] + S[i] * x * w[i] - NRM[i] * caida * w[i] * 2.0
            nn = NRM[i] + S[i] * x * dobra * 1.2
            if centro is not None:
                fora = pts[i] - np.asarray(centro, float)
                fora[1] *= 0.3
                nn = nz(nn) * (1 - vol) + nz(fora) * vol + CIMA * 0.15
            N_[i, j] = nz(nn)
    aoa = np.broadcast_to((ao[0] + (ao[1] - ao[0]) * t)[:, None], (n, nx))
    fl = np.broadcast_to((np.clip(t, 0, 1) ** 1.4 * flex)[:, None], (n, nx))
    UV = np.stack(np.broadcast_arrays((xs[None, :] + 1) * 0.5, t[:, None]), -1)
    UV2 = np.broadcast_to(np.asarray(uv2, float), (n, nx, 2))
    return grade(P_, N_, cor(aoa, fl), UV, UV2)


def espelhar_x(d):
    o = {k: np.array(v) for k, v in d.items()}
    o["v"][:, 0] *= -1
    o["n"][:, 0] *= -1
    o["f"] = o["f"][:, ::-1].copy()
    return o


def sem_uv(d):
    return {k: v for k, v in d.items() if k not in ("uv", "uv2")}


# =============================================================================
#  SAMAMBAIAS (cards pinados: o shader "folha" forma 1 desenha os folíolos)
# =============================================================================
def baculo(base, h, alt, r_esp, raio, rng):
    """Báculo: broto de samambaia enrolado em espiral (opaco: UV na ráquis)."""
    pts = [np.asarray(base, float)]
    n1, n2 = 6, 16
    for i in range(1, n1):
        pts.append(np.asarray(base) + CIMA * alt * i / (n1 - 1) + h * 0.03 * (i / n1) ** 2)
    topo = pts[-1]
    for i in range(1, n2):
        a = i / n2 * math.pi * 1.7
        rr = r_esp * math.exp(-a * 0.32)
        cx = topo + h * r_esp
        pts.append(cx - h * math.cos(a) * rr + CIMA * math.sin(a) * rr)
    pts = np.array(pts)
    raios = np.linspace(raio, raio * 0.45, len(pts))
    raios[-3:] = raio * 0.9  # a ponta enrolada é mais grossa (o novelo)
    return tubo_direto(pts, raios, 5, ao=np.linspace(0.45, 0.9, len(pts)), g=np.linspace(0, 0.6, len(pts)),
                       uvy=np.full(len(pts), 0.4), uv2=(rng.uniform(), 0.3))


def samambaia(i):
    """Touceira de samambaia (cerca de 1 m; escala 1,3 a 2,6 no jogo)."""
    rng = np.random.default_rng(300 + i)
    partes = []
    centro = np.array([0.0, 0.0, 0.0])
    if i == 0:
        nf, L, elev, curva = 11, (0.95, 1.3), (0.75, 1.15), (1.5, 2.1)
    else:
        nf, L, elev, curva = 8, (1.1, 1.45), (1.15, 1.35), (0.9, 1.3)
    for k in range(nf):
        az = math.tau * k / nf + rng.uniform(-0.25, 0.25)
        h = np.array([math.cos(az), 0.0, math.sin(az)])
        Lk = rng.uniform(*L)
        partes.append(lamina_folha(h * 0.04, h, Lk, Lk * 0.42, rng.uniform(*elev), rng.uniform(*curva), n=9, nx=3,
                                   dobra=0.12, torcer=rng.uniform(-0.5, 0.5), perfil="card", ao=(0.35, 1.0),
                                   flex=1.0, uv2=(rng.uniform(), rng.uniform()), centro=centro + CIMA * 0.2,
                                   vol=0.4, expo=1.5))
    for k in range(2 if i == 0 else 3):
        az = rng.uniform(0, math.tau)
        h = np.array([math.cos(az), 0.0, math.sin(az)])
        partes.append(baculo(h * 0.05, h, rng.uniform(0.25, 0.4), 0.06, 0.012, rng))
    return {"samambaia%d__folha" % i: juntar(*partes)}


# =============================================================================
#  CAPIM (lâminas geométricas dobradas; shader "planta")
# =============================================================================
def capim(i):
    rng = np.random.default_rng(400 + i)
    partes = []
    if i == 0:
        # touceira de capim fino e alto, lâminas arqueadas
        for k in range(34):
            az = rng.uniform(0, math.tau)
            h = np.array([math.cos(az), 0.0, math.sin(az)])
            r0 = rng.uniform(0.0, 0.12)
            L = rng.uniform(0.55, 1.05)
            partes.append(lamina_folha(h * r0, h, L, rng.uniform(0.035, 0.05), rng.uniform(1.05, 1.45),
                                       rng.uniform(0.5, 1.4), n=5, nx=3, dobra=0.35, torcer=rng.uniform(-0.8, 0.8),
                                       perfil="capim", ao=(0.3, 1.0), uv2=(0.0, rng.uniform()), centro=(0, 0.1, 0),
                                       vol=0.3, expo=1.6))
    else:
        # touceira de folhas largas em fita (tipo junco alienígena)
        for k in range(13):
            az = math.tau * k / 13 + rng.uniform(-0.3, 0.3)
            h = np.array([math.cos(az), 0.0, math.sin(az)])
            L = rng.uniform(0.7, 1.15)
            partes.append(lamina_folha(h * 0.03, h, L, rng.uniform(0.09, 0.13), rng.uniform(1.0, 1.35),
                                       rng.uniform(0.9, 1.6), n=7, nx=3, dobra=0.3, torcer=rng.uniform(-1.2, 1.2),
                                       perfil="fita", ao=(0.3, 1.0), uv2=(0.0, rng.uniform()), centro=(0, 0.1, 0),
                                       vol=0.3, expo=1.4))
    return {"capim%d__folha" % i: juntar(*partes)}


# =============================================================================
#  FLORES ALIENÍGENAS (shader "planta": UV2.x = 1 nas pétalas, que levam a
#  cor da instância; COLOR.b = 1 nos estames, que brilham)
# =============================================================================
def petala(base, eixo, fora, L, W, abre, curl, concha=0.3, n=6, nx=5, uv2=(1.0, 0.0), ao=(0.5, 1.0), perfil="ovada"):
    """Pétala curva: sai de base, inclinada 'abre' rad do eixo da flor para
    'fora', enrolando 'curl' rad para trás ao longo; concha = curvatura
    através (bordas para dentro da flor)."""
    eixo = nz(eixo)
    fora = nz(fora - eixo * np.dot(fora, eixo))
    s = nz(np.cross(eixo, fora))
    t = np.linspace(0, 1, n)
    pts = [np.asarray(base, float)]
    ds = L / (n - 1)
    for k in range(1, n):
        a = abre + curl * ((t[k - 1] + t[k]) * 0.5) ** 1.6
        pts.append(pts[-1] + ds * (math.cos(a) * eixo + math.sin(a) * fora))
    pts = np.array(pts)
    T = _unit(np.gradient(pts, axis=0))
    if perfil == "ovada":
        w = np.sin(math.pi * np.clip(t, 0, 1) ** 0.7) ** 0.75 + 0.25 * (1 - t)
    else:
        w = np.sin(math.pi * np.clip(t, 0, 1) ** 0.85) ** 0.9 + 0.1 * (1 - t)
    w = w * (1 - t ** 10) * W * 0.5
    xs = np.linspace(-1, 1, nx)
    P_ = np.zeros((n, nx, 3))
    N_ = np.zeros((n, nx, 3))
    for i in range(n):
        Ni = nz(np.cross(T[i], s))  # lado de dentro da pétala (virado para o eixo)
        for j, x in enumerate(xs):
            P_[i, j] = pts[i] + s * x * w[i] + Ni * concha * w[i] * x * x
            N_[i, j] = nz(Ni - s * x * concha * 1.5)
    aoa = np.broadcast_to((ao[0] + (ao[1] - ao[0]) * t)[:, None], (n, nx))
    UV = np.stack(np.broadcast_arrays((xs[None, :] + 1) * 0.5, t[:, None]), -1)
    return grade(P_, N_, cor(aoa, np.broadcast_to((t * 0.8)[:, None], (n, nx))), UV,
                 np.broadcast_to(np.asarray(uv2, float), (n, nx, 2)))


def estame(base, ponta, raio, r_bulbo, rng, curva=None):
    a = np.asarray(base, float)
    b = np.asarray(ponta, float)
    m_ = (a + b) * 0.5 + (curva if curva is not None else rng.normal(size=3) * 0.02)
    pts = catmull([a, m_, b], 5)
    pts = np.array([np.asarray(p) for p in pts])
    fil = tubo_direto(pts, np.linspace(raio, raio * 0.6, len(pts)), 4, ao=0.7, g=0.6, b=0.0,
                      uvy=np.full(len(pts), 0.9))
    bulbo = esfera_direta(b, r_bulbo, 4, ao=1.0, g=0.6, b=1.0, uv=(0.5, 1.0), esticar=(1.0, 1.3, 1.0))
    return [fil, bulbo]


def caule(pts, r0, r1, lados=6, n=12):
    pts = catmull([np.asarray(p, float) for p in pts], n)
    pts = np.array([np.asarray(p) for p in pts])
    k = len(pts)
    return tubo_direto(pts, np.linspace(r0, r1, k), lados, ao=np.linspace(0.45, 0.95, k),
                       g=np.linspace(0, 0.8, k) ** 1.3, uvy=np.linspace(0, 1, k)), pts


def folhas_basais(rng, n, L, W, elev=(0.7, 1.0), curva=(0.8, 1.3), perfil="lanca"):
    out = []
    for k in range(n):
        az = math.tau * k / n + rng.uniform(-0.4, 0.4)
        h = np.array([math.cos(az), 0.0, math.sin(az)])
        Lk = rng.uniform(*L)
        out.append(lamina_folha(h * 0.02, h, Lk, Lk * W, rng.uniform(*elev), rng.uniform(*curva), n=6, nx=3, dobra=0.25,
                                torcer=rng.uniform(-0.5, 0.5), perfil=perfil, ao=(0.35, 1.0), centro=(0, 0.05, 0),
                                vol=0.3))
    return out


def flor(i):
    rng = np.random.default_rng(500 + i)
    partes = []
    if i == 0:
        # lanterna: haste alta que se curva e pendura um sino de 5 pétalas
        # de pontas viradas; estames acesos pendurados; um botão fechado
        partes += folhas_basais(rng, 4, (0.45, 0.65), 0.2)
        cm, pts = caule([(0, 0, 0), (0.02, 0.45, 0.01), (0.1, 0.92, 0.02), (0.28, 1.12, 0.0), (0.42, 1.04, -0.01)],
                        0.024, 0.012, n=14)
        partes.append(cm)
        apice = pts[-1]
        baixo = -CIMA
        for k in range(5):
            az = math.tau * k / 5 + 0.3
            fora = np.array([math.cos(az), 0.0, math.sin(az)])
            partes.append(petala(apice + fora * 0.025, baixo, fora, 0.3, 0.17, 0.42, 1.25, concha=0.35))
        for k in range(4):
            az = math.tau * k / 4 + 0.7
            fora = np.array([math.cos(az), 0.0, math.sin(az)])
            partes += estame(apice + fora * 0.01, apice + fora * 0.06 + baixo * rng.uniform(0.3, 0.4), 0.004, 0.022, rng)
        # botão
        cb, pb = caule([(0.0, 0.3, 0.0), (-0.12, 0.55, 0.05), (-0.2, 0.68, 0.08), (-0.25, 0.64, 0.1)], 0.013, 0.008, 5, 8)
        partes.append(cb)
        for k in range(3):
            az = math.tau * k / 3
            fora = np.array([math.cos(az), 0.0, math.sin(az)])
            partes.append(petala(pb[-1] + fora * 0.01, baixo, fora, 0.13, 0.1, 0.2, -0.5, concha=0.4, n=4, nx=3))
    elif i == 1:
        # estrela-de-fogo: pétalas longas recurvadas em volta de uma espádice acesa
        partes += folhas_basais(rng, 5, (0.38, 0.5), 0.34, elev=(0.5, 0.8), curva=(0.6, 1.0), perfil="ovada")
        cm, pts = caule([(0, 0, 0), (0.03, 0.3, 0.0), (0.06, 0.62, 0.02)], 0.022, 0.016, n=9)
        partes.append(cm)
        topo = pts[-1]
        eixo = nz(np.array([0.12, 1.0, 0.05]))
        for k in range(6):
            az = math.tau * k / 6
            fora = np.array([math.cos(az), 0.0, math.sin(az)])
            partes.append(petala(topo + fora * 0.02, eixo, fora, 0.36, 0.085, 0.75, 1.9, concha=0.25, perfil="lanca"))
        for k in range(5):
            az = math.tau * (k + 0.5) / 5
            fora = np.array([math.cos(az), 0.0, math.sin(az)])
            partes.append(petala(topo + fora * 0.015, eixo, fora, 0.16, 0.09, 0.35, 0.8, concha=0.4, n=5, nx=3))
        # espádice: cone grosso, aceso da metade para cima
        pe = [topo + eixo * s for s in np.linspace(0, 0.2, 7)]
        partes.append(tubo_direto(np.array(pe), np.array([0.03, 0.032, 0.03, 0.026, 0.02, 0.012, 0.002]), 7,
                                  ao=np.linspace(0.6, 1.0, 7), g=0.5, b=np.clip(np.linspace(-0.4, 1.3, 7), 0, 1),
                                  uvy=np.full(7, 1.0)))
        for k in range(7):
            az = math.tau * k / 7 + 0.2
            fora = np.array([math.cos(az), 0.0, math.sin(az)])
            partes += estame(topo + eixo * 0.03, topo + eixo * rng.uniform(0.14, 0.2) + fora * rng.uniform(0.08, 0.12),
                             0.003, 0.012, rng)
    else:
        # cacho-lume: três hastes com taças de quatro pétalas e estames acesos
        partes += folhas_basais(rng, 3, (0.4, 0.55), 0.28, perfil="ovada")
        for k, (alt, ang) in enumerate([(0.55, 0.0), (0.8, 2.1), (0.95, 4.2)]):
            fora = np.array([math.cos(ang), 0.0, math.sin(ang)])
            cm, pts = caule([(0, 0, 0), fora * 0.05 + CIMA * alt * 0.5, fora * 0.16 + CIMA * alt * 0.92,
                             fora * 0.22 + CIMA * alt], 0.016, 0.01, 5, 9)
            partes.append(cm)
            topo = pts[-1]
            eixo = nz(CIMA + fora * 0.45)
            for j in range(4):
                az = math.tau * j / 4 + ang * 0.5
                f2 = np.array([math.cos(az), 0.0, math.sin(az)])
                partes.append(petala(topo + f2 * 0.012, eixo, f2, 0.16, 0.13, 0.4, 0.55, concha=0.45, n=5, nx=5))
            for j in range(3):
                az = math.tau * j / 3 + 0.5
                f2 = np.array([math.cos(az), 0.0, math.sin(az)])
                partes += estame(topo, topo + eixo * 0.1 + f2 * 0.035, 0.003, 0.014, rng)
    return {"flor%d__planta" % i: juntar(*partes)}


# =============================================================================
#  CIPÓS (fios trançados + folhas em coração; 16 m pendurados de y = 0)
# =============================================================================
def cipo(i):
    rng = np.random.default_rng(600 + i)
    nfios = 2 if i == 0 else 3
    n = 70
    ys = np.linspace(0.0, -16.0, n)
    fase = rng.uniform(0, math.tau, 3)
    # linha média com balanço suave e uma barriga em S
    cx = 0.22 * np.sin(ys * 0.28 + fase[0]) + 0.08 * np.sin(ys * 0.9 + fase[1])
    cz = 0.18 * np.sin(ys * 0.21 + fase[2])
    eixo = np.stack([cx, ys, cz], 1)
    partes = []
    torcao = 1.6 if i == 0 else 2.1
    r_h = 0.07 if i == 0 else 0.075
    for k in range(nfios):
        th = -ys * torcao + math.tau * k / nfios
        rr = r_h * (1.0 - 0.35 * (-ys / 16.0))
        pts = eixo + np.stack([np.cos(th) * rr, np.zeros(n), np.sin(th) * rr], 1)
        rf = (0.09 if i == 0 else 0.068) * (1.0 - 0.45 * (-ys / 16.0)) * (1.0 + 0.12 * np.sin(ys * 3.1 + k))
        # a ponta afina até sumir
        rf[-6:] *= np.linspace(1.0, 0.25, 6)
        partes.append(tubo_direto(pts, rf, 6 if i == 0 else 5, ao=0.75, g=0.55))
    # gavinhas e raízes aéreas soltas
    for k in range(3 if i == 0 else 5):
        y0 = rng.uniform(-14, -3)
        j = int(-y0 / 16 * (n - 1))
        p0 = eixo[j]
        d = nz(np.array([rng.normal(), -0.4, rng.normal()]))
        pts = [p0 + d * s + CIMA * (-0.3 * s * s) for s in np.linspace(0, rng.uniform(0.5, 1.1), 8)]
        pts = np.array(pts)
        pts[-3:] += np.array([[0.02, 0.03, 0.0], [0.04, 0.06, 0.01], [0.03, 0.09, 0.03]])  # ponta enrolada
        partes.append(tubo_direto(pts, np.linspace(0.02, 0.006, 8), 4, ao=0.8, g=0.5))
    casca = sem_uv(juntar(*partes))
    # folhas em coração em pecíolos alternados, penduradas para fora
    folhas = []
    nfol = 36 if i == 0 else 44
    for k in range(nfol):
        y = -0.5 - 15.0 * (k + rng.uniform(0, 0.8)) / nfol
        j = int(-y / 16 * (n - 1))
        p0 = eixo[j]
        az = k * 2.4 + rng.uniform(-0.4, 0.4)
        radial = np.array([math.cos(az), 0.0, math.sin(az)])
        L = rng.uniform(0.42, 0.62)
        folhas.append(lamina_folha(p0 + radial * 0.09, radial, L, L * rng.uniform(0.62, 0.78), rng.uniform(0.0, 0.5),
                                   rng.uniform(1.5, 2.1), n=6, nx=3, dobra=0.2, torcer=rng.uniform(-0.5, 0.5),
                                   perfil="ovada", ao=(0.55, 1.0), centro=p0, vol=0.25, expo=1.2))
    return {"cipo%d__casca" % i: casca, "cipo%d__folha" % i: juntar(*folhas)}


# =============================================================================
#  TRONCO CAÍDO (90 m ao longo de X; raízes partidas em +X, quebra oca em -X)
# =============================================================================
def _ate_superficie(campo, origem, direcao, tmax=4.0, n=400):
    """Distância de um ponto FORA até a superfície ao longo de direcao."""
    t = np.linspace(0, tmax, n)
    pts = np.asarray(origem, float)[None] + t[:, None] * nz(direcao)[None]
    d = campo(pts)[:, 0]
    dentro = np.nonzero(d <= 0)[0]
    return t[dentro[0]] if len(dentro) else tmax


def tronco_caido():
    t0 = time.time()
    m = Modelo(["casca"])
    esq = Esqueleto()
    rng = np.random.default_rng(77)
    C = "casca"
    xs = np.linspace(-47.0, 41.5, 15)

    def eixo(x):
        u = (x + 45) / 87.0
        return np.array([x, -0.35 * math.sin(u * math.pi) + 0.12 * math.sin(x * 0.13), 0.4 * math.sin(x * 0.045)])

    def raio(x):
        u = min(max((x + 45) / 87.0, 0.0), 1.0)
        return 1.8 + 0.4 * u ** 1.6

    pts = [eixo(x) for x in xs]
    rs = [raio(x) for x in xs]
    # fios do tronco torcidos devagar (sulcos longitudinais fundos)
    nf = 5
    for k in range(nf):
        fio = []
        rf = []
        for x in xs:
            a = math.tau * k / nf + x * 0.018
            R = raio(x)
            fio.append(eixo(x) + np.array([0.0, math.cos(a), math.sin(a)]) * R * 0.36)
            rf.append(R * 0.66)
        m.tubo(C, fio, rf, k=0.5)
        esq.add(fio, rf, torcao=0.018, along=4.5, prof=0.2, placa=0.95, eixo=(1, 0, 0), origem=fio[0])
    m.tubo(C, pts, [r * 0.9 for r in rs], k=0.4)
    # base: alargamento e restos de sapopemas
    xb = 41.5
    m.cone(C, eixo(xb - 5), eixo(xb + 1.2), raio(xb) * 0.95, raio(xb) * 1.45, k=0.8)
    for k in range(6):
        a = math.tau * k / 6 + 0.4
        d = np.array([0.0, math.cos(a), math.sin(a)])
        cps = [eixo(xb - 7) + d * raio(xb) * 0.7, eixo(xb - 2) + d * raio(xb) * 1.15, eixo(xb + 1.0) + d * raio(xb) * 1.65]
        m.tubo(C, cps, [0.45, 0.6, 0.7], k=0.5)
        esq.add(cps, [0.45, 0.6, 0.7], along=3.0, prof=0.14, placa=0.8, eixo=(1, 0, 0), origem=cps[0])
    # prato de raízes arrancado: disco achatado de terra e raízes (face
    # irregular), raízes grossas que saem do pé e se curvam para trás, todas
    # partidas em corte seco, e radicelas finas penduradas
    pr = eixo(xb + 1.3)
    m.elipsoide(C, pr, (0.75, 3.0, 2.9), k=0.8)
    m.ruido(C, pr, 0.32, 0.9, oitavas=3, semente=5, cristas=0.4, raio_bbox=4.2)
    for k in range(16):
        a = math.tau * k / 16 + rng.uniform(-0.15, 0.15)
        d = np.array([0.0, math.cos(a), math.sin(a)])
        L = rng.uniform(2.2, 4.0)
        r0 = rng.uniform(0.38, 0.62)
        volta = rng.uniform(0.6, 2.2)  # quanto a raiz se curva para trás (-X)
        cps = [pr + d * 0.8 + np.array([-0.3, 0, 0]),
               pr + d * (1.6 + L * 0.4) + np.array([0.25, 0, 0]),
               pr + d * (1.6 + L * 0.8) + np.array([-volta * 0.5, 0, 0]),
               pr + d * (1.6 + L) + np.array([-volta, 0, 0]) + rng.normal(size=3) * 0.2]
        rr = [r0, r0 * 0.85, r0 * 0.7, r0 * 0.62]
        m.tubo(C, cps, rr, k=0.35)
        esq.add(cps, rr, along=2.5, prof=0.08, placa=0.5)
        dn = nz(cps[3] - cps[2])
        m.caixa(C, cps[3] + dn * 0.48, (0.5, 0.7, 0.7), rot=_base_eixo(nz(dn + rng.normal(size=3) * 0.35), perp(dn)),
                op=SUBTRAIR)
        if k % 2 == 0:
            q = cps[2]
            m.tubo(C, [q, q + nz(d * 0.4 - CIMA + rng.normal(size=3) * 0.3) * 1.1,
                       q + nz(d * 0.2 - CIMA + rng.normal(size=3) * 0.3) * 1.9], [0.12, 0.07, 0.035], k=0.08)
    # galhos partidos (tocos) ao longo do tronco
    for k, (x, a, L) in enumerate([(-18, 1.9, 3.5), (-3, 0.9, 2.5), (9, 2.4, 4.0), (24, 1.3, 2.8)]):
        d = np.array([0.15, math.cos(a), math.sin(a)])
        base = eixo(x) + d * raio(x) * 0.6
        r0 = rng.uniform(0.45, 0.7)
        cps = [base, base + nz(d + np.array([0.3, 0.2, 0])) * L * 0.6, base + nz(d + np.array([0.5, 0.35, 0])) * L]
        rr = [r0, r0 * 0.8, r0 * 0.65]
        m.tubo(C, cps, rr, k=0.45)
        esq.add(cps, rr, along=3.0, prof=0.12, placa=0.7)
        dn = nz(cps[2] - cps[1])
        m.caixa(C, cps[2] + dn * 0.95, (1.0, 1.2, 1.2), rot=_base_eixo(nz(dn + rng.normal(size=3) * 0.2), perp(dn)),
                op=SUBTRAIR)
        # quebra: lascas em ponta (lâminas) + corte seco
        for j in range(4):
            ang = math.tau * j / 4 + rng.uniform(-0.3, 0.3)
            off = perp(dn) * math.cos(ang) + np.cross(dn, perp(dn)) * math.sin(ang)
            m.lamina(C, cps[2] - dn * 0.3 + off * rr[2] * 0.5, cps[2] + dn * rng.uniform(0.3, 0.9) + off * rr[2] * 0.3,
                     rr[2] * 0.7, rr[2] * 0.35, off, k=0.05)
    # ponta partida e oca (-X): planos secos em serra + miolo podre escavado
    xp = -44.5
    m.plano(C, nz((-1.0, 0.08, 0.05)), eixo(xp), op=INTERSECTAR)
    for j in range(3):
        ang = math.tau * j / 3 + 0.3
        d = np.array([-1.0, 0.22 * math.cos(ang), 0.22 * math.sin(ang)])
        m.plano(C, nz(d), eixo(xp) + np.array([rng.uniform(0.2, 0.9), 0, 0]), op=INTERSECTAR)
    m.cilindro(C, eixo(xp - 1), 4.5, 1.15, k=0.3, rot=rot_euler(z=90), op=SUBTRAIR)
    for j in range(11):
        ang = math.tau * j / 11 + rng.uniform(-0.15, 0.15)
        off = np.array([0.0, math.cos(ang), math.sin(ang)])
        b = eixo(xp + 0.8) + off * raio(xp) * rng.uniform(0.72, 0.85)
        m.lamina(C, b, b + np.array([-rng.uniform(0.9, 2.0), 0, 0]) + off * rng.uniform(-0.1, 0.15),
                 rng.uniform(0.28, 0.42), 0.14, np.cross(off, (1, 0, 0)), k=0.05)
    lo = np.array([-50.0, -7.5, -7.5])
    hi = np.array([50.0, 7.5, 7.5])
    rel = relevo_casca(esq, mistura=0.5)
    r = malhar(m, lo, hi, 0.12, {C: 9500}, extra={C: (rel, 0.45)}, banda=2.0, eps_normal=0.1)
    casca = r[C]
    print("    tronco_caido lenho %d tri (%.0fs)" % (ntri(casca), time.time() - t0), flush=True)
    # samambaias e brotos sobre o tronco (cards pinados)
    campo = mar._campo_total(m, {C: (rel, 0.45)})
    folhas = []
    for k in range(9):
        x = -38 + k * 9.0 + rng.uniform(-2.5, 2.5)
        a = rng.uniform(-0.5, 0.5)
        topo = eixo(x) + np.array([0.0, math.cos(a), math.sin(a)]) * (raio(x) + 1.0)
        t = _ate_superficie(campo, topo, -np.array([0.0, math.cos(a), math.sin(a)]), tmax=3.5)
        base = topo - np.array([0.0, math.cos(a), math.sin(a)]) * (t - 0.08)
        nfr = rng.integers(4, 7)
        for j in range(nfr):
            az = math.tau * j / nfr + rng.uniform(-0.3, 0.3)
            h = np.array([math.cos(az), 0.0, math.sin(az)])
            L = rng.uniform(1.0, 1.6)
            folhas.append(lamina_folha(base + h * 0.05, h, L, L * 0.42, rng.uniform(0.6, 1.0), rng.uniform(1.4, 2.0), n=7,
                                       nx=3, dobra=0.12, torcer=rng.uniform(-0.5, 0.5), perfil="card", ao=(0.3, 1.0),
                                       uv2=(rng.uniform(), rng.uniform()), centro=base + CIMA * 0.2, vol=0.4, expo=1.5))
    print("    tronco_caido folhas %d tri" % ntri(juntar(*folhas)), flush=True)
    return {"tronco_caido__casca": casca, "tronco_caido__folha": juntar(*folhas)}


# =============================================================================
#  ROCHAS E PENHASCOS (campo "pedra"; base em y = 0)
# =============================================================================
def _poliedro_cortado(m, campo, pontos, cortes, k=0.02, k_unir=0.0):
    """Poliedro convexo (casca dos pontos) com planos extras de corte."""
    pontos = np.asarray(pontos, float)
    c = pontos.mean(axis=0)
    raio = np.linalg.norm(pontos - c, axis=1).max()
    m.esfera(campo, c, raio * 1.05, op=TEMP_INICIO)
    for n_, t in mar._planos_casca(pontos, 14):
        m.plano(campo, n_, n_ * t, k=k, op=TEMP_INTERSECTAR)
    for n_, q in cortes:
        m.plano(campo, n_, q, k=0.0, op=TEMP_INTERSECTAR)
    m.gravar(campo, k_unir)


def rocha(i):
    t0 = time.time()
    m = Modelo(["pedra"])
    R = "pedra"
    rng = np.random.default_rng(700 + i)
    if i == 0:
        # matacão de rio: gasto pela água, mas partido em faces de fratura
        mar.poliedro(m, R, mar.nuvem(26, (1.0, 0.72, 0.86), rng, (0, 0.6, 0)), k=0.16)
        mar.lascar_plano(m, R, (0, 0.6, 0), 4, 0.1, rng, y_min=0.1, inclinar=25, tmax=1.4)
        rel = mar.relevo_rocha(amp=0.018, freq=2.2, oit=3, sem=71, torcer=0.6, faceta=0.012, faceta_freq=2.0,
                               fenda=0.09, fenda_larg=0.022, fenda_freq=0.9, fenda_sumir=0.25, poro=0.02, poro_freq=6.0)
    elif i == 1:
        # laje de arenito em camadas: degraus de estratos e bordas quebradas
        y = 0.0
        for j, (rx, rz, hy) in enumerate([(1.05, 0.85, 0.16), (0.92, 0.74, 0.13), (0.8, 0.66, 0.15), (0.55, 0.5, 0.12)]):
            c = (rng.uniform(-0.1, 0.1), y + hy, rng.uniform(-0.1, 0.1))
            mar.bloco(m, R, c, (rx, hy, rz), rng, n=12, k=0.05, k_unir=0.05)
            y += hy * 2 * 0.92
        mar.lascar_plano(m, R, (0, 0.4, 0), 6, 0.08, rng, y_min=-0.2, inclinar=35, tmax=1.3)
        rel = mar.relevo_rocha(amp=0.012, freq=2.8, oit=3, sem=72, torcer=0.4, faceta=0.012, faceta_freq=3.0,
                               fenda=0.06, fenda_larg=0.02, fenda_freq=1.2, fenda_sumir=0.1,
                               estr=0.03, estr_freq=11.0, estr_ix=0.06, estr_ondular=0.15, estr_junta=0.05)
    elif i == 2:
        # bloco de basalto anguloso: poucas faces grandes e quinas lascadas
        mar.poliedro(m, R, mar.nuvem(12, (0.95, 0.8, 0.9), rng, (0, 0.72, 0)), k=0.01)
        mar.lascar_plano(m, R, (0, 0.72, 0), 7, 0.09, rng, inclinar=25, tmax=1.5)
        rel = mar.relevo_rocha(amp=0.012, freq=2.6, oit=3, sem=73, torcer=0.4, faceta=0.03, faceta_freq=2.2,
                               fenda=0.07, fenda_larg=0.025, fenda_freq=0.9, fenda_sumir=0.2)
    else:
        # matacão partido ao meio: duas metades com a fenda aberta, uma tombada
        pts = mar.nuvem(22, (0.95, 0.75, 0.85), rng, (0, 0.68, 0))
        nrm = nz(np.array([1.0, 0.1, 0.35]))
        _poliedro_cortado(m, R, pts, [(nrm, nrm * -0.05 + np.array([0, 0.68, 0]))], k=0.08)
        Rm = rot_euler(z=-9, y=4)
        piv = np.array([0.0, 0.0, 0.0])
        pts2 = (pts - piv) @ Rm.T + piv + np.array([0.1, 0.0, 0.0])
        n2 = Rm @ (-nrm)
        _poliedro_cortado(m, R, pts2, [(n2, (np.array([0, 0.68, 0]) + nrm * 0.05) @ Rm.T + np.array([0.1, 0, 0]))], k=0.08)
        mar.lascar_plano(m, R, (0, 0.6, 0), 4, 0.07, rng, y_min=0.0, inclinar=25, tmax=1.4)
        rel = mar.relevo_rocha(amp=0.016, freq=2.4, oit=3, sem=74, torcer=0.5, faceta=0.015, faceta_freq=2.4,
                               fenda=0.08, fenda_larg=0.02, fenda_freq=1.0, fenda_sumir=0.3,
                               estr=0.018, estr_freq=4.0, estr_radial=1.0, estr_junta=0.04)
    m.plano(R, (0, -1, 0), (0, 0.0, 0), k=0.0, op=INTERSECTAR)
    r = malhar(m, (-1.4, -0.05, -1.4), (1.4, 1.75, 1.4), 0.011, {R: 2400}, extra={R: (rel, 0.3)}, banda=3.0,
               duro={R: 38})
    print("    rocha%d %d tri (%.0fs)" % (i, ntri(r[R]), time.time() - t0), flush=True)
    return {"rocha%d__pedra" % i: r[R]}


def penhasco(i):
    """Afloramento de encosta (frente = +Z; costas cortadas, enterradas)."""
    t0 = time.time()
    m = Modelo(["pedra"])
    R = "pedra"
    rng = np.random.default_rng(800 + i)
    if i == 0:
        # paredão sedimentar: massa contínua com bancos duros salientes
        # (beirais com a borda quebrada), juntas verticais e estratos finos
        mar.poliedro(m, R, mar.nuvem(30, (1.3, 0.78, 0.5), rng, (0, 0.72, -0.18)), k=0.05)
        for j, y in enumerate((0.22, 0.55, 0.9, 1.22)):
            rx = 1.35 - j * 0.12
            pts = mar.nuvem(18, (rx, 0.08 + 0.02 * (j % 2), 0.55), rng, (rng.uniform(-0.1, 0.1), y, 0.02 + 0.04 * (j % 2)))
            cortes = []
            for k in range(3):
                nn = nz(np.array([rng.uniform(-0.6, 0.6), rng.uniform(-0.3, 0.3), 1.0]))
                cortes.append((nn, np.array([rng.uniform(-1, 1), y, 0.5 + rng.uniform(-0.12, 0.05)])))
            _poliedro_cortado(m, R, pts, cortes, k=0.02, k_unir=0.05)
        mar.lascar_plano(m, R, (0, 0.72, 0), 5, 0.09, rng, y_min=-0.1, inclinar=25, tmax=1.6)
        rel = mar.relevo_rocha(amp=0.014, freq=2.2, oit=3, sem=81, torcer=0.4, faceta=0.016, faceta_freq=2.4,
                               fenda=0.12, fenda_larg=0.02, fenda_freq=1.2, fenda_esticar=3.0, fenda_sumir=0.15,
                               estr=0.035, estr_freq=9.0, estr_ix=0.05, estr_ondular=0.12, estr_junta=0.05,
                               erosao_base=0.04, base_y=0.0)
    else:
        # colunas de basalto: prismas hexagonais encostados (juntas vivas),
        # topos partidos em degraus, massa atrás e tambores caídos na frente
        mar.poliedro(m, R, mar.nuvem(24, (1.25, 0.65, 0.4), rng, (0, 0.6, -0.35)), k=0.04)
        inc = rot_euler(x=-6)
        for fila, (z, n, x0, h0, h1) in enumerate([(-0.22, 9, -1.2, 1.1, 1.6), (0.07, 8, -1.05, 0.45, 1.15)]):
            for k in range(n):
                x = x0 + k * 0.3 + rng.uniform(-0.01, 0.01)
                h = rng.uniform(h0, h1) * (1.0 - abs(x) * 0.22)
                c = np.array([x, h * 0.5 - 0.05, z])
                m.prisma_hex(R, c, 0.172, h * 0.5 + 0.05, rot=inc @ rot_euler(y=30 + rng.uniform(-6, 6)) @ rot_euler(x=90),
                             op=TEMP_INICIO)
                nt = nz(np.array([rng.uniform(-0.5, 0.5), 1.0, rng.uniform(-0.3, 0.5)]))
                m.plano(R, nt, (x, h - 0.05, z), op=TEMP_INTERSECTAR)
                m.gravar(R, 0.0)
        for k in range(5):
            x = rng.uniform(-1.0, 1.0)
            ang = rng.uniform(-40, 40)
            m.prisma_hex(R, (x, 0.15, rng.uniform(0.4, 0.62)), 0.15, rng.uniform(0.15, 0.3), rot=rot_euler(y=ang))
        mar.lascar_plano(m, R, (0, 0.8, 0), 4, 0.06, rng, y_min=0.3, inclinar=30, tmax=1.6)
        rel = mar.relevo_rocha(amp=0.01, freq=2.6, oit=3, sem=82, torcer=0.4, faceta=0.012, faceta_freq=3.0,
                               fenda=0.05, fenda_larg=0.014, fenda_freq=1.6, fenda_esticar=0.3, fenda_sumir=0.3,
                               estr=0.012, estr_freq=7.0, estr_junta=0.04)
    # inclina o afloramento para trás (encostado no barranco)
    m.plano(R, (0, -1, 0), (0, 0.0, 0), k=0.0, op=INTERSECTAR)
    m.plano(R, (0, 0, -1), (0, 0, -0.62), k=0.0, op=INTERSECTAR)
    r = malhar(m, (-1.7, -0.05, -0.8), (1.7, 1.85, 1.0), 0.011, {R: 5200}, extra={R: (rel, 0.3)}, banda=3.0,
               duro={R: 38})
    print("    penhasco%d %d tri (%.0fs)" % (i, ntri(r[R]), time.time() - t0), flush=True)
    return {"penhasco%d__pedra" % i: r[R]}


# =============================================================================
#  TORRE DE MINERAÇÃO / ANTENA DA LEGIÃO (superfície dura)
#  Montantes em cantoneira nos cantos (+-TL), módulo de 4 m empilhável.
# =============================================================================
TL = 1.25          # meio vão entre montantes
CAMPOS_TORRE = ["metal", "escuro", "faixa", "luz"]
DURO_TORRE = {"metal": 32, "escuro": 32, "faixa": 32, "luz": 40}


def _torre_modelo():
    from naves import Duro
    return Duro(CAMPOS_TORRE)


def _base_eixo(x, y):
    from naves import base
    return base(x, y)


def cantoneira(m, x, z, y0, y1, aba=0.21, esp=0.05):
    """Montante em L (cantoneira) com o vértice para fora da torre."""
    sx = 1.0 if x > 0 else -1.0
    sz = 1.0 if z > 0 else -1.0
    yc = (y0 + y1) * 0.5
    hy = (y1 - y0) * 0.5
    m.bloco("metal", (x + sx * (aba * 0.5 - esp * 0.5), yc, z), (esp * 0.5, hy, aba * 0.5), ch=0.008)
    m.bloco("metal", (x, yc, z + sz * (aba * 0.5 - esp * 0.5)), (aba * 0.5, hy, esp * 0.5), ch=0.008)


def zebrado(m, c, meia, passo=0.2, rot=None):
    """Faixa de alerta: placa amarela com listras pretas a 45° (campos faixa e
    escuro, lado a lado sem sobreposição)."""
    c = np.asarray(c, float)
    d = nz((1.0, 1.0, 1.0))
    Rl = _base_eixo(d, (0, 1, 0))
    meia = np.asarray(meia, float)
    proj = float(meia.sum()) / math.sqrt(3.0)
    n = int(proj * 2 / passo) + 2
    offs = [(k - (n - 1) * 0.5) * passo for k in range(n)]
    ext = float(np.linalg.norm(meia)) + 0.05
    m.entrar(c, rot)
    m.caixa("faixa", (0, 0, 0), meia, op=TEMP_INICIO)
    for o in offs:
        m.caixa("faixa", d * o, (passo * 0.25, ext, ext), rot=Rl, op=TEMP_SUBTRAIR)
    m.gravar("faixa")
    m.caixa("escuro", d * offs[0], (passo * 0.25, ext, ext), rot=Rl, op=TEMP_INICIO)
    for o in offs[1:]:
        m.caixa("escuro", d * o, (passo * 0.25, ext, ext), rot=Rl, op=TEMP_UNIR)
    m.caixa("escuro", (0, 0, 0), meia, op=TEMP_INTERSECTAR)
    m.gravar("escuro")
    m.sair()


def _faces_torre():
    """Para cada face: (normal, eixo ao longo da face)."""
    return [((1, 0, 0), (0, 0, 1)), ((-1, 0, 0), (0, 0, 1)), ((0, 0, 1), (1, 0, 0)), ((0, 0, -1), (1, 0, 0))]


def torre_seg():
    t0 = time.time()
    m = _torre_modelo()
    H = 4.0
    for sx in (-1, 1):
        for sz in (-1, 1):
            x, z = sx * TL, sz * TL
            cantoneira(m, x, z, 0.0, H)
            # emenda: talas e parafusos no pé do módulo
            m.bloco("escuro", (x - sx * 0.02, 0.2, z - sz * 0.02), (0.15, 0.17, 0.15), ch=0.012)
            for yb in (0.1, 0.3):
                m.parafusos("metal", [(x + sx * 0.14, yb, z - sz * 0.05)], r=0.03, h=0.02, normal=(sx, 0, 0))
                m.parafusos("metal", [(x - sx * 0.05, yb, z + sz * 0.14)], r=0.03, h=0.02, normal=(0, 0, sz))
    for (nrm, ao) in _faces_torre():
        nrm = np.array(nrm, float)
        ao = np.array(ao, float)
        cface = nrm * (TL + 0.03)
        E = TL + 0.07
        # travessa horizontal
        m.viga("metal", cface - ao * E + CIMA * 0.42, cface + ao * E + CIMA * 0.42, 0.15, 0.045, normal=nrm, ch=0.008)
        # contraventamento em X (barras chatas) com chapa de ligação no cruzamento
        for s in (-1, 1):
            a = cface - ao * E * s + CIMA * 0.5 + nrm * 0.012 * s
            b = cface + ao * E * s + CIMA * 3.95 + nrm * 0.012 * s
            m.viga("metal", a, b, 0.11, 0.035, normal=nrm, ch=0.006)
        cx = cface + CIMA * 2.22
        m.bloco("metal", cx, (0.17, 0.03, 0.17), ch=0.008, rot=_base_eixo(ao + CIMA, nrm))
        m.parafusos("escuro", [cx + nrm * 0.03 + ao * 0.08, cx + nrm * 0.03 - ao * 0.08, cx + nrm * 0.03 + CIMA * 0.08,
                               cx + nrm * 0.03 - CIMA * 0.08], r=0.03, h=0.02, normal=tuple(nrm))
    # escada de marinheiro na face +Z, com braçadeiras
    zf = TL + 0.42
    for x in (-0.24, 0.24):
        m.bloco("metal", (x, H * 0.5, zf), (0.028, H * 0.5, 0.045), ch=0.006)
        m.bloco("metal", (x, 0.42, (zf + TL) * 0.5), (0.022, 0.03, (zf - TL) * 0.5), ch=0.004)
    for k in range(13):
        m.bloco("metal", (0, 0.15 + k * 0.3, zf), (0.24, 0.022, 0.022), ch=0.004)
    # aros da gaiola da escada
    for ya in (0.9, 2.9):
        m.toro("metal", (0, ya, zf + 0.05), 0.4, 0.03, op=TEMP_INICIO)
        m.caixa("metal", (0, ya, zf - 0.4), (0.6, 0.1, 0.4), op=TEMP_SUBTRAIR)
        m.gravar("metal")
    for x in (-0.36, 0.0, 0.36):
        zz = zf + 0.05 + math.sqrt(max(0.4 ** 2 - x ** 2, 0.0)) * 0.98
        m.bloco("metal", (x, H * 0.5, zz), (0.025, H * 0.5, 0.025), ch=0.004)
    # eletrodutos subindo por um montante, com abraçadeiras
    for (dx, dz) in ((0.24, 0.06), (0.06, 0.24)):
        p = np.array([-TL + dx, 0.0, -TL + dz])
        m.haste("escuro", p, p + CIMA * H, 0.055)
        for yb in (1.0, 3.0):
            m.bloco("metal", p + CIMA * yb, (0.08, 0.035, 0.08), ch=0.01)
    # caixa de junção com placa de aviso
    cj = np.array([-TL - 0.16, 2.7, 0.55])
    m.bloco("escuro", cj, (0.11, 0.26, 0.2), ch=0.02)
    m.sulco("escuro", cj + np.array([-0.11, 0.2, -0.17]), cj + np.array([-0.11, 0.2, 0.17]), (-1, 0, 0), 0.03, 0.02)
    m.bloco("faixa", cj + np.array([-0.115, -0.06, 0.0]), (0.012, 0.08, 0.12), ch=0.004)
    m.bloco("metal", cj + np.array([0.08, 0.0, 0.0]), (0.08, 0.06, 0.06), ch=0.01)
    lo = np.array([-TL - 0.4, -0.02, -TL - 0.3])
    hi = np.array([TL + 0.3, H + 0.02, zf + 0.55])
    r = malhar(m, lo, hi, 0.02, {"metal": 2200, "escuro": 500, "faixa": 40}, duro=DURO_TORRE, banda=2.5,
               manter=("faixa",))
    print("    torre_seg %s (%.0fs)" % ({k: ntri(v) for k, v in r.items()}, time.time() - t0), flush=True)
    return {"torre_seg__" + k: v for k, v in r.items()}


def torre_base():
    t0 = time.time()
    m = _torre_modelo()
    for sx in (-1, 1):
        for sz in (-1, 1):
            x, z = sx * TL, sz * TL
            # sapata de concreto chanfrada com base alargada
            m.bloco("escuro", (x, 0.15, z), (0.42, 0.55, 0.42), ch=0.06,
                    cortes=[(nz((a, 0.12, b)), (a * 0.42, -0.4, b * 0.42)) for (a, b) in ((1, 0), (-1, 0), (0, 1), (0, -1))])
            # placa de base e chumbadores
            m.bloco("metal", (x, 0.73, z), (0.27, 0.03, 0.27), ch=0.01)
            for (dx, dz) in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
                p = (x + dx * 0.19, 0.78, z + dz * 0.19)
                m.prisma_n("metal", p, 6, 0.036, 0.025, ch=0.006)
                m.haste("metal", (p[0], 0.7, p[2]), (p[0], 0.86, p[2]), 0.018)
            cantoneira(m, x, z, 0.76, 1.62)
    # travessas no pé da torre
    for (nrm, ao) in _faces_torre():
        nrm = np.array(nrm, float)
        ao = np.array(ao, float)
        cface = nrm * TL
        m.viga("metal", cface - ao * TL + CIMA * 1.1, cface + ao * TL + CIMA * 1.1, 0.15, 0.045, normal=nrm, ch=0.008)
    # revestimento da perfuratriz: tubo octogonal com flanges aparafusados
    m.prisma_n("metal", (0, 0.5, 0), 8, 0.3, 1.1, ch=0.02)
    for y in (0.25, 1.3):
        m.prisma_n("metal", (0, y, 0), 8, 0.4, 0.04, ch=0.01)
        m.parafusos("escuro", [(math.cos(a) * 0.35, y + 0.045, math.sin(a) * 0.35) for a in np.linspace(0, math.tau, 8,
                                                                                                         endpoint=False)],
                    r=0.03, h=0.02)
    # cabeçote da perfuratriz com grelhas e mangueiras
    m.bloco("escuro", (0, 0.7, 0), (0.55, 0.28, 0.45), ch=0.05)
    m.grelha("escuro", (0, 0.72, 0.452), (1, 0, 0), (0, 1, 0), 5, 0.08, 0.5, 0.035, 0.02)
    zebrado(m, (0, 0.98, 0), (0.56, 0.04, 0.46), passo=0.22)
    # unidade de força ao lado (fora da treliça)
    cu = np.array([2.05, 0.42, 0.35])
    m.bloco("metal", cu, (0.42, 0.42, 0.62), ch=0.04)
    for k in range(4):
        m.sulco("metal", cu + np.array([0.42, -0.35, -0.5 + k * 0.33]), cu + np.array([0.42, 0.35, -0.5 + k * 0.33]),
                (1, 0, 0), 0.03, 0.02)
    m.grelha("metal", cu + np.array([0.0, 0.2, -0.622]), (1, 0, 0), (0, 1, 0), 4, 0.07, 0.5, 0.03, 0.02)
    zebrado(m, cu + np.array([0.0, 0.47, 0.0]), (0.43, 0.05, 0.63), passo=0.24)
    m.prisma_n("escuro", cu + np.array([0.15, 0.62, 0.3]), 8, 0.08, 0.18, ch=0.01)
    for k, dz in enumerate((-0.25, 0.1)):
        a = cu + np.array([-0.42, 0.25 + k * 0.1, dz])
        b = np.array([0.55, 0.6 + k * 0.1, dz * 0.6])
        mid = (a + b) * 0.5 + np.array([0, -0.25, 0])
        m.tubo("escuro", [a, mid, b], [0.045, 0.045, 0.045], k=0.0)
    lo = np.array([-TL - 0.5, -0.45, -TL - 0.5])
    hi = np.array([2.55, 1.64, TL + 0.5])
    r = malhar(m, lo, hi, 0.022, {"metal": 2200, "escuro": 1400, "faixa": 450}, duro=DURO_TORRE, banda=2.5,
               manter=("faixa", "escuro"))
    print("    torre_base %s (%.0fs)" % ({k: ntri(v) for k, v in r.items()}, time.time() - t0), flush=True)
    return {"torre_base__" + k: v for k, v in r.items()}


def torre_topo():
    t0 = time.time()
    m = _torre_modelo()
    # piso em grade sobre vigas
    m.bloco("metal", (0, 0.09, 0), (1.8, 0.07, 1.8), ch=0.02)
    for k in range(15):
        x = -1.68 + k * 0.24
        m.sulco("metal", (x, 0.16, -1.7), (x, 0.16, 1.7), (0, 1, 0), 0.05, 0.02, arred=0.0)
    for s in (-1, 1):
        m.viga("metal", (-1.8, -0.1, s * TL), (1.8, -0.1, s * TL), 0.18, 0.2, normal=(0, 1, 0), ch=0.01)
        m.viga("metal", (s * TL, -0.1, -1.8), (s * TL, -0.1, 1.8), 0.18, 0.2, normal=(0, 1, 0), ch=0.01)
    # rodapé zebrado
    zebrado(m, (0, 0.27, 1.765), (1.8, 0.11, 0.035), passo=0.24)
    zebrado(m, (0, 0.27, -1.765), (1.8, 0.11, 0.035), passo=0.24)
    m.bloco("faixa", (1.765, 0.27, 0), (0.035, 0.11, 1.73), ch=0.01)
    m.bloco("faixa", (-1.765, 0.27, 0), (0.035, 0.11, 1.73), ch=0.01)
    # guarda-corpo
    cantos = [(-1.74, -1.74), (1.74, -1.74), (1.74, 1.74), (-1.74, 1.74)]
    for i_ in range(4):
        a = np.array([cantos[i_][0], 0.0, cantos[i_][1]])
        b = np.array([cantos[(i_ + 1) % 4][0], 0.0, cantos[(i_ + 1) % 4][1]])
        for t in (0.0, 0.5):
            p = a + (b - a) * t
            m.haste("metal", p + CIMA * 0.16, p + CIMA * 1.15, 0.034)
        m.haste("metal", a + CIMA * 1.12, b + CIMA * 1.12, 0.036)
        m.haste("metal", a + CIMA * 0.66, b + CIMA * 0.66, 0.03)
    # casa de máquinas: painéis com vincos, porta, grelhas, beiral
    ch = np.array([-0.4, 0.96, -0.3])
    m.bloco("metal", ch, (1.0, 0.8, 0.9), ch=0.05)
    m.bloco("metal", ch + CIMA * 0.84, (1.1, 0.05, 1.0), ch=0.02)
    for k in range(4):
        z = ch[2] - 0.9 + (k + 1) * 0.36
        m.sulco("metal", ch + np.array([-1.0, -0.75, z - ch[2]]), ch + np.array([-1.0, 0.75, z - ch[2]]), (-1, 0, 0),
                0.035, 0.02)
    for k in range(3):
        x = -0.5 + k * 0.5
        m.sulco("metal", ch + np.array([x, -0.75, -0.9]), ch + np.array([x, 0.75, -0.9]), (0, 0, -1), 0.035, 0.02)
    # porta (+X) recuada, com dobradiças e maçaneta
    m.caixa("metal", ch + np.array([1.0, -0.12, 0.2]), (0.04, 0.62, 0.36), arred=0.01, op=SUBTRAIR)
    m.bloco("escuro", ch + np.array([0.985, -0.1, 0.42]), (0.03, 0.03, 0.07), ch=0.006)
    for y in (-0.5, 0.3):
        m.bloco("escuro", ch + np.array([0.975, y, -0.15]), (0.025, 0.06, 0.025), ch=0.004)
    m.grelha("metal", ch + np.array([0.0, 0.25, 0.902]), (1, 0, 0), (0, 1, 0), 6, 0.08, 0.9, 0.035, 0.022)
    m.bloco("luz", ch + np.array([1.04, 0.62, 0.2]), (0.03, 0.04, 0.12), ch=0.008)
    # unidade de refrigeração no teto, com ventilador
    cr = ch + np.array([-0.3, 0.98, 0.1])
    m.bloco("escuro", cr, (0.45, 0.14, 0.45), ch=0.02)
    m.cilindro("escuro", cr + CIMA * 0.14, 0.04, 0.32, op=SUBTRAIR)
    for a in np.linspace(0, 180, 4, endpoint=False):
        m.caixa("metal", cr + CIMA * 0.12, (0.32, 0.015, 0.02), rot=rot_euler(y=a))
    m.cilindro("metal", cr + CIMA * 0.12, 0.03, 0.06)
    # chaminé com chapéu
    m.prisma_n("metal", ch + np.array([0.6, 1.15, -0.6]), 8, 0.07, 0.35, ch=0.01)
    m.prisma_n("metal", ch + np.array([0.6, 1.53, -0.6]), 8, 0.13, 0.025, ch=0.008)
    # mastro da antena num canto, com anéis, painéis setoriais e parabólica
    pm = np.array([1.25, 0.0, 1.25])
    m.prisma_n("metal", pm + CIMA * 3.6, 8, 0.085, 3.45, ch=0.012)
    for y in (1.5, 3.0, 4.5, 6.0):
        m.prisma_n("metal", pm + CIMA * y, 8, 0.12, 0.03, ch=0.008)
    for k in range(3):
        a = math.tau * k / 3 + 0.3
        d = np.array([math.cos(a), 0.0, math.sin(a)])
        m.bloco("escuro", pm + CIMA * 5.2 + d * 0.28, (0.04, 0.45, 0.12), ch=0.015, rot=rot_euler(y=-math.degrees(a)))
        m.haste("metal", pm + CIMA * 4.9 + d * 0.08, pm + CIMA * 4.9 + d * 0.25, 0.02)
        m.haste("metal", pm + CIMA * 5.5 + d * 0.08, pm + CIMA * 5.5 + d * 0.25, 0.02)
    ax = nz(np.array([1.0, 0.1, 0.6]))
    c0 = pm + CIMA * 3.3 + ax * 0.2
    Rd = 0.85
    # prato: calota esférica (côncava para fora) de 5 cm de espessura
    m.esfera("metal", c0 + ax * Rd, Rd + 0.05, op=TEMP_INICIO)
    m.esfera("metal", c0 + ax * Rd, Rd, op=TEMP_SUBTRAIR)
    m.plano("metal", ax, c0 + ax * 0.16, op=TEMP_INTERSECTAR)
    m.gravar("metal")
    m.haste("metal", pm + CIMA * 3.3, c0 - ax * 0.04, 0.045)
    for s in (-1, 1):
        bp = c0 + ax * 0.15 + nz(np.cross(ax, CIMA)) * 0.46 * s
        m.haste("metal", bp, c0 + ax * 0.42, 0.016)
    m.cone("escuro", c0 + ax * 0.38, c0 + ax * 0.5, 0.05, 0.035)
    # farol de alerta no topo do mastro (pisca) e lanternas nos cantos
    m.prisma_n("metal", pm + CIMA * 7.12, 8, 0.11, 0.03, ch=0.008)
    m.prisma_n("luz", pm + CIMA * 7.27, 8, 0.075, 0.12, ch=0.02)
    for (x, z) in ((-1.74, -1.74), (1.74, -1.74), (-1.74, 1.74)):
        m.prisma_n("luz", (x, 1.24, z), 6, 0.045, 0.05, ch=0.01)
    lo = np.array([-1.95, -0.35, -1.95])
    hi = np.array([2.15, 7.45, 2.15])
    r = malhar(m, lo, hi, 0.024, {"metal": 4200, "escuro": 1400, "faixa": 700, "luz": 200}, duro=DURO_TORRE, banda=2.5,
               manter=("faixa", "escuro", "luz"))
    print("    torre_topo %s (%.0fs)" % ({k: ntri(v) for k, v in r.items()}, time.time() - t0), flush=True)
    return {"torre_topo__" + k: v for k, v in r.items()}


def torre_ancora():
    m = _torre_modelo()
    # bloco de concreto meio enterrado; olhal e esticador apontando para a torre (-X)
    m.bloco("escuro", (0, 0.0, 0), (0.5, 0.35, 0.4), ch=0.05, cortes=[(nz((-0.4, 1, 0)), (0, 0.33, 0))])
    m.bloco("metal", (-0.25, 0.45, 0), (0.16, 0.14, 0.03), ch=0.01, rot=rot_euler(z=-30))
    m.toro("metal", (-0.38, 0.55, 0), 0.07, 0.025, rot=rot_euler(x=90))
    m.haste("metal", (-0.44, 0.58, 0), (-0.95, 0.88, 0), 0.03)
    m.prisma_n("metal", (-0.7, 0.735, 0), 6, 0.05, 0.14, ch=0.01, rot=_base_eixo(CIMA, nz((-0.86, 0.5, 0))))
    r = malhar(m, (-1.05, -0.4, -0.5), (0.55, 1.0, 0.5), 0.016, {"metal": 260, "escuro": 120}, duro=DURO_TORRE, banda=2.5)
    return {"torre_ancora__" + k: v for k, v in r.items()}


# =============================================================================
#  AVE PLANADORA (corpo esculpido + asas de verdade; frente = -Z)
#  COLOR.r = oclusão, COLOR.g = pontas coloridas (crista, cauda, rêmiges)
# =============================================================================
def _perfil_asa(x):
    """Bordo de ataque e de fuga da asa na envergadura x (m)."""
    xa = [0.1, 0.5, 1.0, 1.4, 1.75, 1.95]
    le = [-0.2, -0.27, -0.32, -0.31, -0.2, -0.1]
    te = [0.32, 0.36, 0.36, 0.3, 0.12, -0.02]
    return float(np.interp(x, xa, le)), float(np.interp(x, xa, te))


def asa():
    nx, nc = 20, 6
    xs = np.linspace(0.1, 1.95, nx)
    cs = np.linspace(0, 1, nc)
    top = np.zeros((nx, nc, 3))
    bot = np.zeros((nx, nc, 3))
    aoa = np.zeros((nx, nc))
    for i, x in enumerate(xs):
        le, te = _perfil_asa(x)
        # bordo de fuga serrilhado pelas secundárias
        if x < 1.5:
            te += 0.035 * (1.0 - abs((x * 9.0) % 1.0 - 0.5) * 2.0)
        T = 0.07 * (1.0 - 0.65 * (x - 0.1) / 1.85)
        for j, c in enumerate(cs):
            z = le + (te - le) * c
            esp = T * math.sqrt(max(c, 0.0)) * (1.0 - c) * 2.2
            y = 0.06 * math.sin(math.pi * c) * (1.0 - 0.4 * x / 2.0) + x * 0.05
            top[i, j] = (x, y + esp * 0.5, z)
            bot[i, j] = (x, y - esp * 0.5, z)
            aoa[i, j] = 0.55 + 0.45 * min(1.0, (x - 0.1) / 0.5)
    g = np.zeros((nx, nc))
    partes = [grade(top, None, cor(aoa, g)), grade(bot[:, ::-1], None, cor(aoa[:, ::-1], g))]
    # orientação: em cima para cima, embaixo para baixo
    for k, sinal in ((0, 1.0), (1, -1.0)):
        d = partes[k]
        if (d["n"][:, 1].mean() * sinal) < 0:
            d["n"] = -d["n"]
            d["f"] = d["f"][:, ::-1].copy()
    # rêmiges primárias: dedos separados em leque saindo da mão
    for k in range(6):
        u = k / 5.0
        x0 = 1.45 + 0.42 * u
        le, te = _perfil_asa(x0)
        z0 = te - 0.05 - 0.15 * u
        ang = math.radians(28 - 40 * u)  # da mais traseira (para trás) à da ponta (para frente)
        d = np.array([math.cos(ang), 0.02 + 0.03 * u, math.sin(ang)])
        L = 0.48 + 0.25 * (1 - abs(u - 0.6))
        nrm_ = nz(np.cross(d, (0, 0, -1)))
        nl = 5
        P_ = np.zeros((nl, 3, 3))
        N_ = np.zeros((nl, 3, 3))
        G = np.zeros((nl, 3))
        A = np.zeros((nl, 3))
        lat = nz(np.cross(CIMA, d))
        for i_ in range(nl):
            t = i_ / (nl - 1)
            w = (0.06 * (1 - t ** 3) + 0.012) * (1.0 - 0.3 * u)
            p = np.array([x0, 0.05 * x0, z0]) + d * L * t + CIMA * (-0.04 * t * t)
            for j, xx in enumerate((-1, 0, 1)):
                P_[i_, j] = p + lat * xx * w + CIMA * (0.008 * (1 - abs(xx)))
                N_[i_, j] = CIMA
                G[i_, j] = min(1.0, max(0.0, (t - 0.45) / 0.4))
                A[i_, j] = 0.8
        partes.append(grade(P_, N_, cor(A, G)))
    return juntar(*partes)


def ave():
    t0 = time.time()
    m = Modelo(["corpo"])
    C = "corpo"
    m.elipsoide(C, (0, 0, 0.05), (0.16, 0.14, 0.46))
    m.elipsoide(C, (0, -0.03, -0.18), (0.15, 0.13, 0.25), k=0.08)
    for s in (-1, 1):
        m.elipsoide(C, (0.12 * s, 0.05, -0.04), (0.1, 0.05, 0.26), k=0.06)
    m.tubo(C, [(0, 0.02, -0.3), (0, 0.07, -0.52), (0, 0.09, -0.64)], [0.095, 0.07, 0.062], k=0.06)
    m.elipsoide(C, (0, 0.1, -0.7), (0.07, 0.068, 0.1), k=0.04)
    m.tubo(C, [(0, 0.09, -0.78), (0, 0.075, -0.93), (0, 0.035, -1.07)], [0.028, 0.014, 0.003], k=0.02)
    for s in (-1, 1):
        m.tubo(C, [(0.02 * s, 0.15, -0.72), (0.035 * s, 0.25, -0.6), (0.05 * s, 0.31, -0.43)], [0.018, 0.012, 0.004],
               k=0.02)
    # cauda: leque achatado + duas fitas longas
    m.elipsoide(C, (0, 0.02, 0.6), (0.2, 0.022, 0.24), k=0.06)
    for s in (-1, 1):
        m.tubo(C, [(0.05 * s, 0.02, 0.7), (0.1 * s, 0.0, 1.1), (0.14 * s, -0.03, 1.48)], [0.03, 0.018, 0.004], k=0.02)
    lo = np.array([-0.3, -0.2, -1.12])
    hi = np.array([0.3, 0.38, 1.55])
    r = malhar(m, lo, hi, 0.011, {C: 520}, banda=2.0)
    corpo = r[C]
    v = corpo["v"]
    ponta = np.clip((v[:, 2] - 1.05) / 0.3, 0, 1) + np.clip((v[:, 1] - 0.2) / 0.08, 0, 1) * (v[:, 2] > -0.75)
    corpo["c"] = cor(corpo["c"][:, 0] / 255.0, np.clip(ponta, 0, 1))
    a = asa()
    asas = juntar(a, espelhar_x(a))
    out = juntar(sem_uv(corpo), sem_uv(asas))
    print("    ave %d tri (corpo %d, asas %d) (%.0fs)" % (ntri(out), ntri(corpo), ntri(asas), time.time() - t0), flush=True)
    return {"ave__corpo": out}


for _i in range(2):
    PECAS["samambaia%d" % _i] = (lambda i=_i: samambaia(i))
    PECAS["capim%d" % _i] = (lambda i=_i: capim(i))
    PECAS["cipo%d" % _i] = (lambda i=_i: cipo(i))
    PECAS["penhasco%d" % _i] = (lambda i=_i: penhasco(i))
for _i in range(3):
    PECAS["flor%d" % _i] = (lambda i=_i: flor(i))
for _i in range(4):
    PECAS["rocha%d" % _i] = (lambda i=_i: rocha(i))
PECAS["tronco_caido"] = tronco_caido
PECAS["torre_seg"] = torre_seg
PECAS["torre_base"] = torre_base
PECAS["torre_topo"] = torre_topo
PECAS["torre_ancora"] = torre_ancora
PECAS["ave"] = ave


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
    for nome, fn in PECAS.items():
        malhas = None
        if not so or nome not in so:
            malhas = _ler_cache(nome)
        if malhas is None:
            if so and nome not in so:
                continue
            print(nome, flush=True)
            malhas = fn()
            _salvar_cache(nome, malhas)
        todas.update(malhas)
    exportar_glb(todas, saida)
    tot = sum(ntri(x) for x in todas.values())
    for no in sorted(todas):
        print("    %-30s %7d tri" % (no, ntri(todas[no])))
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

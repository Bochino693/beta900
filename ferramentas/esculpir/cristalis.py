"""
GALÁXIA X — CRISTALIS (o Planeta de Cristal) e a FENDA PRISMÁTICA.

Gera res://modelos3d/cristalis.glb, lido por ModelosCristalis
(scripts/modelos_cristalis.gd). Cada nó do .glb se chama
"<modelo>_<pivô>__<campo>" e já está nas coordenadas locais do pivô
(frente = -Z, cima = +Y).

Cristal de verdade é facetado: em vez de marching cubes (que arredonda as
quinas), as peças cristalinas e a arquitetura geométrica do Arquiteto são
montadas como uniões de POLIEDROS CONVEXOS (casco convexo de nuvens de
pontos: prismas com terminação piramidal, bipirâmides, lâminas, anéis
varridos em pedaços convexos). Cada triângulo leva nas cores dos vértices:
    RGB = coordenada baricêntrica com as arestas internas (entre triângulos
          coplanares da mesma face) "desligadas" -> o shader desenha só as
          arestas verdadeiras das facetas (brilho de lapidação);
    A   = oclusão de ambiente calculada contra TODOS os poliedros da peça
          (distância com sinal de cada casco = máximo dos planos).
As rochas (geodo da prisão, ilhas flutuantes, pedras do vale, casca da
hidra) são esculpidas por SDF (sdf.py) e usam a codificação padrão
(R = oclusão, G = convexidade, B = 0).

    INIMIGOS  prisma, eco, guardiao, fragmento, lanca, cristal
    PRISÃO    geodo + casulo de cristal escurecido + Cristalinos + grampo
    CENÁRIO   cristais, aglomerados, colossos, pedras, ilhas flutuantes,
              paredes de prisma (Fenda), torres/arco/anéis da Cidadela
    CHEFES    arq (O ARQUITETO) e hidra (HIDRA DE CRISTAL)

Uso:  python cristalis.py [--so=prisma,eco,...] [--saida=arquivo.glb]
Sem --so refaz tudo; com --so os demais vêm do cache (_cache_cristalis).
"""
import math
import os
import sys
import time

import numpy as np
from scipy.spatial import ConvexHull

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import Modelo, rot_euler, base_y, SUBTRAIR, TEMP_INICIO, TEMP_INTERSECTAR  # noqa: E402

SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "cristalis.glb")
CACHE = os.path.join(AQUI, "_cache_cristalis")
TAU = math.pi * 2.0


def nz(v):
    v = np.array(v, float)
    return v / np.linalg.norm(v)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# =============================================================================
#  Poliedros facetados
# =============================================================================
class Facetas:
    """Triângulos de faces planas (vértices não compartilhados)."""

    def __init__(self):
        self.V = []
        self.N = []
        self.B = []
        self.cascos = []  # (normais (P,3), d (P,), centro, raio) para a oclusão

    def poliedro(self, pts, oclui=True):
        pts = np.asarray(pts, float)
        try:
            h = ConvexHull(pts)
        except Exception:
            return self
        eq = h.equations
        nf = eq[:, :3]
        esc = float(np.ptp(pts, axis=0).max()) + 1e-9
        tris_v = []
        tris_n = []
        tris_b = []
        for i, s in enumerate(h.simplices):
            idx = [int(s[0]), int(s[1]), int(s[2])]
            viz = [int(h.neighbors[i][0]), int(h.neighbors[i][1]), int(h.neighbors[i][2])]
            a, b, c = pts[idx[0]], pts[idx[1]], pts[idx[2]]
            if np.cross(b - a, c - a).dot(nf[i]) < 0:
                idx = [idx[0], idx[2], idx[1]]
                viz = [viz[0], viz[2], viz[1]]
            bary = np.eye(3)
            for k in range(3):
                j = viz[k]
                if nf[j].dot(nf[i]) > 0.99995 and abs(eq[j, 3] - eq[i, 3]) < 1e-5 * esc:
                    bary[:, k] = 1.0
            for j in range(3):
                tris_v.append(pts[idx[j]])
                tris_n.append(nf[i])
                tris_b.append(bary[j])
        self.V += tris_v
        self.N += tris_n
        self.B += tris_b
        if oclui:
            # planos únicos do casco
            chave = np.round(eq / np.array([1, 1, 1, esc]) * 1e4).astype(np.int64)
            _, u = np.unique(chave, axis=0, return_index=True)
            c = pts.mean(axis=0)
            self.cascos.append((eq[u, :3].copy(), -eq[u, 3].copy(), c, float(np.linalg.norm(pts - c, axis=1).max())))
        return self

    def juntar(self, outra):
        self.V += outra.V
        self.N += outra.N
        self.B += outra.B
        self.cascos += outra.cascos
        return self

    def vazia(self):
        return len(self.V) == 0


def _dist_cascos(P, cascos):
    dm = np.full(len(P), 1e9)
    for (nn, dd, c, r) in cascos:
        d0 = np.linalg.norm(P - c, axis=1) - r
        perto = d0 < 1.0
        if not perto.any():
            dm = np.minimum(dm, d0)
            continue
        d = d0.copy()
        d[perto] = (P[perto] @ nn.T - dd).max(axis=1)
        dm = np.minimum(dm, d)
    return dm


def oclusao(V, N, cascos, escala=1.0, forca=1.35):
    if not cascos:
        return np.ones(len(V))
    ao = np.zeros(len(V))
    tot = 0.0
    for i, h in enumerate([0.04, 0.12, 0.3, 0.7]):
        hh = h * escala
        dm = _dist_cascos(V + N * hh, cascos)
        w = 1.0 / (1.6 ** i)
        ao += w * np.clip(hh - dm, 0.0, hh) / hh
        tot += w
    return np.clip(1.0 - ao / tot * forca, 0.0, 1.0)


class Montagem:
    """Peça com vários campos (materiais); a oclusão vê todos os campos."""

    def __init__(self, escala_ao=1.0, chao=None):
        self.campos = {}
        self.escala_ao = escala_ao
        self.chao = chao  # (y0, y1, mínimo): escurece perto do chão
        self.sdf = {}     # campo -> trimesh pronto (rocha esculpida)

    def f(self, campo):
        if campo not in self.campos:
            self.campos[campo] = Facetas()
        return self.campos[campo]

    def malhas(self, prefixo, sem_sombra=("luz",)):
        import trimesh
        cascos = []
        for campo, F in self.campos.items():
            if not campo.startswith(sem_sombra):
                cascos += F.cascos
        out = {}
        for campo, F in self.campos.items():
            if F.vazia():
                continue
            V = np.array(F.V, float)
            N = np.array(F.N, float)
            B = np.array(F.B, float)
            if campo.startswith(sem_sombra):
                a = np.ones(len(V))
            else:
                a = oclusao(V, N, cascos, self.escala_ao)
            if self.chao is not None:
                y0, y1, mn = self.chao
                a *= mn + (1.0 - mn) * smooth(y0, y1, V[:, 1])
            cores = np.zeros((len(V), 4), np.uint8)
            cores[:, :3] = np.round(B * 255).astype(np.uint8)
            cores[:, 3] = np.round(np.clip(a, 0, 1) * 255).astype(np.uint8)
            f = np.arange(len(V)).reshape(-1, 3)
            m = trimesh.Trimesh(V, f, process=False)
            m.vertex_normals = N
            m.visual.vertex_colors = cores
            out[prefixo + "__" + campo] = m
        for campo, m in self.sdf.items():
            out[prefixo + "__" + campo] = m
        return out


# -----------------------------------------------------------------------------
#  Geradores de pontos
# -----------------------------------------------------------------------------
def pts_cristal(rng, lados=6, r=0.2, h=1.0, ponta=0.28, irreg=0.12, cinzel=0.0, base=-0.05, afina=0.9, quebrado=False):
    """Cristal prismático com terminação piramidal irregular (eixo +Y, base em y=base)."""
    a0 = rng.uniform(0, TAU)
    angs = a0 + np.arange(lados) * TAU / lados + rng.uniform(-0.1, 0.1, lados)
    rr = r * (1 + rng.uniform(-irreg, irreg, lados))
    yt = h - ponta
    pts = []
    for a, ri in zip(angs, rr):
        pts.append((ri * afina * math.cos(a), base, ri * afina * math.sin(a)))
        pts.append((ri * math.cos(a), yt + rng.uniform(-0.35, 0.3) * ponta, ri * math.sin(a)))
    if quebrado:
        # topo partido: plano inclinado em vez do ápice
        n = nz((rng.uniform(-0.6, 0.6), 1.0, rng.uniform(-0.6, 0.6)))
        out = []
        for p in pts:
            p = np.array(p)
            if p[1] > base + 0.01:
                t = (yt - p.dot(n) + n[1] * 0) if False else 0.0
                p[1] = min(p[1], yt + 0.15 * ponta - (p[0] * n[0] + p[2] * n[2]) / n[1] * 0.6)
            out.append(p)
        return np.array(out)
    off = rng.uniform(-0.22, 0.22, 2) * r
    if cinzel > 0:
        d = np.array([math.cos(a0 + 0.5), 0, math.sin(a0 + 0.5)]) * r * cinzel
        pts += [(off[0] + d[0], h, off[1] + d[2]), (off[0] - d[0], h - 0.06 * ponta, off[1] - d[2])]
    else:
        pts.append((off[0], h, off[1]))
    return np.array(pts, float)


def pts_bipiramide(rng, lados, r, h_cima, h_baixo, cinta=0.0, irreg=0.08, giro=None):
    """Cristal biterminado (duas pontas) com cinta prismática de altura 'cinta'."""
    a0 = rng.uniform(0, TAU) if giro is None else giro
    pts = [(0, h_cima, 0), (0, -h_baixo, 0)]
    for i in range(lados):
        a = a0 + TAU * i / lados
        ri = r * (1 + rng.uniform(-irreg, irreg))
        pts.append((ri * math.cos(a), cinta * 0.5, ri * math.sin(a)))
        if cinta > 0:
            pts.append((ri * math.cos(a), -cinta * 0.5, ri * math.sin(a)))
    return np.array(pts, float)


def pts_lamina(comp, larg, esp, base_larg=None, curva=0.0):
    """Lâmina cristalina (eixo +Y): losango achatado afinando até a ponta."""
    bl = larg if base_larg is None else base_larg
    pts = [(0, comp, 0)]
    for t, w in ((0.0, bl * 0.55), (0.18, bl), (0.6, larg * 0.75)):
        y = comp * t
        cx = curva * t * t * comp
        pts += [(cx - w, y, 0), (cx + w, y, 0), (cx, y, esp), (cx, y, -esp)]
    return np.array(pts, float)


def pts_caixa(meia, chanfro=0.0):
    hx, hy, hz = meia
    pts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                if chanfro > 0:
                    pts += [(sx * (hx - chanfro), sy * hy, sz * hz), (sx * hx, sy * (hy - chanfro), sz * hz), (sx * hx, sy * hy, sz * (hz - chanfro))]
                else:
                    pts.append((sx * hx, sy * hy, sz * hz))
    return np.array(pts, float)


def gema_brilhante(r=1.0, coroa=0.35, pavilhao=0.85, mesa=0.55, lados=8):
    """Lapidação brilhante (mesa + coroa + pavilhão) — frente da mesa = +Y."""
    pts = []
    for i in range(lados):
        a = TAU * i / lados
        a2 = a + math.pi / lados
        pts.append((r * math.cos(a), 0, r * math.sin(a)))
        pts.append((r * math.cos(a2), -0.03 * r, r * math.sin(a2)))
        pts.append((r * mesa * math.cos(a2), coroa * r, r * mesa * math.sin(a2)))
        pts.append((r * 0.82 * math.cos(a), coroa * 0.55 * r, r * 0.82 * math.sin(a)))
        pts.append((r * 0.4 * math.cos(a2), -pavilhao * 0.62 * r, r * 0.4 * math.sin(a2)))
    pts.append((0, -pavilhao * r, 0))
    return np.array(pts, float)


def gema_esferica(r=1.0, achatar=1.0):
    """Gema AGUDA (bipirâmide hexagonal com cinta curta e coroa chanfrada):
    nada de orbe arredondado."""
    pts = []
    for i in range(6):
        a = TAU * i / 6
        a2 = a + math.pi / 6
        for y in (-0.12, 0.12):
            pts.append((r * 0.8 * math.cos(a), y * r * achatar, r * 0.8 * math.sin(a)))
        pts.append((r * 0.42 * math.cos(a2), 0.62 * r * achatar, r * 0.42 * math.sin(a2)))
        pts.append((r * 0.42 * math.cos(a2), -0.62 * r * achatar, r * 0.42 * math.sin(a2)))
    pts += [(0, r * achatar, 0), (0, -r * achatar, 0)]
    return np.array(pts, float)


def estrela_octangula(r=1.0):
    """Dois tetraedros interpenetrados (stella octangula): só arestas vivas."""
    a = np.array([(1, 1, 1), (-1, -1, 1), (-1, 1, -1), (1, -1, -1)], float) * r / math.sqrt(3)
    return [a, -a]


def _gema_triacontaedro(r=1.0, achatar=1.0):
    """(antigo orbe facetado — não usado)"""
    f = (1 + math.sqrt(5)) / 2
    ico = []
    for a in (-1, 1):
        for b in (-f, f):
            ico += [(0, a, b), (a, b, 0), (b, 0, a)]
    dod = []
    for a in (-1, 1):
        for b in (-1, 1):
            for c in (-1, 1):
                dod.append((a, b, c))
    for a in (-1, 1):
        for b in (-1, 1):
            dod += [(0, a / f, b * f), (a / f, b * f, 0), (b * f, 0, a / f)]
    ico = np.array(ico, float)
    ico /= np.linalg.norm(ico, axis=1, keepdims=True)
    dod = np.array(dod, float)
    dod /= np.linalg.norm(dod, axis=1, keepdims=True)
    pts = np.concatenate([ico * r, dod * r * 0.94])
    pts[:, 1] *= achatar
    return pts


def colocar(pts, pos=(0, 0, 0), direcao=(0, 1, 0), giro=0.0, escala=1.0, eixo_x=(1, 0, 0)):
    R = base_y(direcao, eixo_x) @ rot_euler(y=giro)
    return (np.asarray(pts, float) * escala) @ R.T + np.array(pos, float)


def rot(pts, R, t=(0, 0, 0)):
    return np.asarray(pts, float) @ np.asarray(R).T + np.array(t, float)


def varrer(F, perfil, R, a0, a1, n, y=0.0, pedacos_vazios=()):
    """Anel facetado no plano XZ: perfil convexo [(dr, dy)] varrido de a0 a a1."""
    for i in range(n):
        if i in pedacos_vazios:
            continue
        t0 = a0 + (a1 - a0) * i / n
        t1 = a0 + (a1 - a0) * (i + 1) / n
        pts = []
        for t in (t0, t1):
            for (dr, dy) in perfil:
                pts.append(((R + dr) * math.cos(t), y + dy, (R + dr) * math.sin(t)))
        F.poliedro(pts)
    return F


def perfil_losango(larg, alt):
    return [(-larg, 0), (0, alt), (larg, 0), (0, -alt)]


def perfil_ret(larg, alt, chanfro=0.0):
    if chanfro <= 0:
        return [(-larg, -alt), (larg, -alt), (larg, alt), (-larg, alt)]
    c = chanfro
    return [(-larg + c, -alt), (larg - c, -alt), (larg, -alt + c), (larg, alt - c), (larg - c, alt), (-larg + c, alt), (-larg, alt - c), (-larg, -alt + c)]


def aglomerado(F, rng, n=8, raio_base=0.35, h=1.0, abertura=0.55, pos=(0, 0, 0), direcao=(0, 1, 0), esbelto=(0.1, 0.18), lados=6, h_min=0.3):
    """Aglomerado de cristais nascendo de uma base comum."""
    Rb = base_y(direcao)
    for i in range(n):
        if i == 0:
            p = np.zeros(3)
            d = nz((rng.uniform(-0.1, 0.1), 1.0, rng.uniform(-0.1, 0.1)))
            hh = h
        else:
            a = rng.uniform(0, TAU)
            rad = raio_base * math.sqrt(rng.uniform(0.15, 1.0))
            p = np.array([rad * math.cos(a), 0.0, rad * math.sin(a)])
            inc = abertura * (0.4 + rad / raio_base)
            d = nz((math.cos(a) * inc + rng.uniform(-0.15, 0.15), 1.0, math.sin(a) * inc + rng.uniform(-0.15, 0.15)))
            hh = h * rng.uniform(h_min, 0.85)
        r = hh * rng.uniform(*esbelto)
        pts = pts_cristal(rng, lados, r, hh, r * rng.uniform(1.2, 2.2), irreg=0.15, cinzel=rng.choice([0.0, 0.0, 0.6]), base=-0.12 * hh)
        pts = colocar(pts, p, d, rng.uniform(0, 360))
        F.poliedro(rot(pts, Rb, pos))
    return F


def fibonacci(n, semente=0.0):
    out = []
    ga = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        y = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(max(0.0, 1 - y * y))
        a = ga * i + semente
        out.append(np.array([math.cos(a) * r, y, math.sin(a) * r]))
    return out


# =============================================================================
#  SDF (rochas)
# =============================================================================
def malhar_sdf(m, bmin, bmax, passo, alvos, suav=None, duros=None):
    return sdf.malhar(m, bmin, bmax, passo, alvos, suavizar=suav, angulo_duro=duros, verbose=False)


def facetar(tm, alvo, ang_aresta=20.0, ao_min=0.0):
    """Nada arredondado: decima a malha esculpida (erro quádrico) até `alvo`
    triângulos e a refaz com FACETAS PLANAS (normal por face, vértices não
    compartilhados). As arestas com diedro > ang_aresta ficam marcadas na
    codificação de facetas (RGB = baricêntrica, aresta suave desligada) e a
    oclusão (A) vem da escultura original."""
    import fast_simplification
    import trimesh
    from scipy.spatial import cKDTree
    V0 = np.asarray(tm.vertices, np.float64)
    F0 = np.asarray(tm.faces, np.int64)
    ao0 = np.asarray(tm.visual.vertex_colors)[:, 0].astype(float) / 255.0
    red = max(0.0, min(0.97, 1.0 - float(alvo) / len(F0)))
    if red > 0.0:
        V, F = fast_simplification.simplify(V0.astype(np.float32), F0.astype(np.int32), target_reduction=red, agg=6)
    else:
        V, F = V0, F0
    m = trimesh.Trimesh(np.asarray(V, float), np.asarray(F, np.int64), process=True)
    m.remove_unreferenced_vertices()
    V = np.asarray(m.vertices)
    F = np.asarray(m.faces)
    fn = np.asarray(m.face_normals)
    # diedro por aresta
    lim = math.radians(ang_aresta)
    suave = {}
    for (f1, f2), ang, e in zip(m.face_adjacency, m.face_adjacency_angles, m.face_adjacency_edges):
        if ang < lim:
            suave[(min(e[0], e[1]), max(e[0], e[1]))] = True
    _, idx = cKDTree(V0).query(V, k=4)
    ao_v = ao0[idx].mean(axis=1)
    VV = V[F].reshape(-1, 3)
    NN = np.repeat(fn, 3, axis=0)
    BB = np.zeros((len(F), 3, 3))
    for i, (a, b, c) in enumerate(F):
        bary = np.eye(3)
        for k, (u, v) in enumerate(((b, c), (c, a), (a, b))):
            if suave.get((min(u, v), max(u, v))):
                bary[:, k] = 1.0
        BB[i] = bary
    BB = BB.reshape(-1, 3)
    AO = np.clip(ao_v[F].reshape(-1), ao_min, 1.0)
    cores = np.zeros((len(VV), 4), np.uint8)
    cores[:, :3] = np.round(BB * 255).astype(np.uint8)
    cores[:, 3] = np.round(AO * 255).astype(np.uint8)
    out = trimesh.Trimesh(VV, np.arange(len(VV)).reshape(-1, 3), process=False)
    out.vertex_normals = NN
    out.visual.vertex_colors = cores
    return out


# =============================================================================
#  CENÁRIO — cristais soltos, aglomerados, colossos (altura 1, base em y=0)
# =============================================================================
def cenario_cristais():
    out = {}
    cfg = [(6, 0.15, 0.3, 0.0), (6, 0.1, 0.22, 0.6), (6, 0.22, 0.38, 0.0), (4, 0.14, 0.25, 0.8), (8, 0.19, 0.2, 0.0), (6, 0.08, 0.42, 0.0)]
    for v, (lados, r, ponta, cinzel) in enumerate(cfg):
        rng = np.random.default_rng(100 + v)
        M = Montagem(escala_ao=0.25, chao=(-0.05, 0.25, 0.45))
        F = M.f("cristal")
        F.poliedro(pts_cristal(rng, lados, r, 1.0, ponta, irreg=0.16, cinzel=cinzel, base=-0.1))
        for k in range(rng.integers(1, 4)):
            a = rng.uniform(0, TAU)
            hh = rng.uniform(0.25, 0.5)
            p = (math.cos(a) * r * 1.1, 0, math.sin(a) * r * 1.1)
            d = nz((math.cos(a) * 0.8, 1.0, math.sin(a) * 0.8))
            F.poliedro(colocar(pts_cristal(rng, 6, hh * 0.18, hh, hh * 0.35, base=-0.08), p, d, rng.uniform(0, 360)))
        out.update(M.malhas("cristal_v%d" % v))
    for v in range(4):
        rng = np.random.default_rng(200 + v)
        M = Montagem(escala_ao=0.3, chao=(-0.05, 0.3, 0.4))
        F = M.f("cristal")
        aglomerado(F, rng, n=[9, 13, 7, 16][v], raio_base=[0.3, 0.45, 0.22, 0.55][v], h=1.0,
                   abertura=[0.5, 0.75, 0.35, 0.9][v], esbelto=[(0.1, 0.17), (0.08, 0.14), (0.13, 0.2), (0.07, 0.13)][v])
        out.update(M.malhas("aglomerado_v%d" % v))
    for v in range(3):
        rng = np.random.default_rng(300 + v)
        M = Montagem(escala_ao=0.15, chao=(-0.05, 0.12, 0.35))
        F = M.f("cristal")
        r = [0.11, 0.14, 0.09][v]
        F.poliedro(pts_cristal(rng, 6, r, 1.0, r * 2.6, irreg=0.2, cinzel=[0.0, 0.5, 0.0][v], base=-0.06, afina=0.85, quebrado=(v == 1)))
        # cristais secundários crescendo do flanco e da base
        for k in range(5 + v):
            t = rng.uniform(0.02, 0.55 if k < 3 else 0.12)
            a = rng.uniform(0, TAU)
            hh = rng.uniform(0.18, 0.5) * (1.0 - t * 0.6)
            p = (math.cos(a) * r * 0.8, t, math.sin(a) * r * 0.8)
            d = nz((math.cos(a), rng.uniform(0.5, 1.6), math.sin(a)))
            F.poliedro(colocar(pts_cristal(rng, 6, hh * rng.uniform(0.12, 0.2), hh, hh * 0.4, base=-0.05), p, d, rng.uniform(0, 360)))
        out.update(M.malhas("colosso_v%d" % v))
    return out


def cenario_pedras():
    """Pedras de cristal-mãe (SDF) com cristais brotando das fendas. ~2 m."""
    out = {}
    for v in range(3):
        rng = np.random.default_rng(400 + v)
        m = Modelo(["rocha"])
        m.elipsoide("rocha", (0, 0.35, 0), (1.15, 0.75, 0.95), rot=rot_euler(y=rng.uniform(0, 90), z=rng.uniform(-10, 10)))
        for k in range(3):
            c = rng.uniform(-0.7, 0.7, 3) * np.array([1, 0.3, 1]) + np.array([0, 0.35, 0])
            m.elipsoide("rocha", c, rng.uniform(0.4, 0.8, 3), k=0.35)
        m.plano("rocha", (0, -1, 0), (0, -0.25, 0), k=0.1)
        m.ruido("rocha", (0, 0, 0), 0.12, 2.4, oitavas=4, semente=7 + v, cristas=0.55, estratos=0.03, freq_estratos=9.0)
        r = malhar_sdf(m, (-2.0, -0.5, -1.8), (2.0, 1.6, 1.8), 0.035, {"rocha": 3200})
        M = Montagem(escala_ao=0.3, chao=(-0.1, 0.6, 0.5))
        F = M.f("cristal")
        n = [4, 6, 3][v]
        for k in range(n):
            a = rng.uniform(0, TAU)
            p = np.array([math.cos(a) * 0.6, 0.5 + rng.uniform(0, 0.4), math.sin(a) * 0.5])
            d = nz((math.cos(a), rng.uniform(0.6, 1.5), math.sin(a)))
            hh = rng.uniform(0.6, 1.3)
            F.poliedro(colocar(pts_cristal(rng, 6, hh * 0.14, hh, hh * 0.35, base=-0.3), p, d, rng.uniform(0, 360)))
        M.sdf["rocha"] = facetar(r["rocha"], 420, 18.0)
        out.update(M.malhas("pedra_v%d" % v))
    return out


def cenario_ilhas():
    """Ilhas de cristal flutuantes: rocha com estalactites e coroa de cristais.
    ~20 m de largura, topo em y = 0."""
    out = {}
    for v in range(2):
        rng = np.random.default_rng(500 + v)
        m = Modelo(["rocha"])
        R = "rocha"
        m.elipsoide(R, (0, -1.0, 0), (9.5, 3.2, 8.0), rot=rot_euler(y=rng.uniform(0, 60)))
        m.cone(R, (0, -2.0, 0), (0.6, -13.0, 0.3), 6.5, 0.6, k=2.5)
        for k in range(6):
            a = rng.uniform(0, TAU)
            rad = rng.uniform(2.5, 6.5)
            b = np.array([math.cos(a) * rad, -2.5, math.sin(a) * rad])
            m.cone(R, b, b + np.array(rng.uniform(-1, 1), float) * np.array([1.2, 0, 1.2]) + np.array([0, -rng.uniform(4, 8), 0]), rng.uniform(1.4, 2.4), 0.25, k=1.4)
        m.plano(R, (0, 1, 0), (0, 0.4, 0), k=0.6)
        m.ruido(R, (0, 0, 0), 0.75, 0.32, oitavas=5, semente=20 + v, cristas=0.6, estratos=0.35, freq_estratos=1.6, erosao=0.5)
        r = malhar_sdf(m, (-11.5, -15.5, -10.5), (11.5, 2.5, 10.5), 0.14, {R: 9000})
        M = Montagem(escala_ao=2.0)
        F = M.f("cristal")
        aglomerado(F, rng, n=[11, 8][v], raio_base=[4.5, 3.5][v], h=[8.0, 10.5][v], abertura=0.5, pos=(rng.uniform(-1, 1), -0.6, rng.uniform(-1, 1)), esbelto=(0.09, 0.16))
        for k in range(10):
            a = rng.uniform(0, TAU)
            rad = rng.uniform(4.5, 8.0)
            p = np.array([math.cos(a) * rad, -0.3, math.sin(a) * rad * 0.85])
            hh = rng.uniform(1.0, 3.0)
            d = nz((math.cos(a) * 0.6, 1.0, math.sin(a) * 0.6))
            F.poliedro(colocar(pts_cristal(rng, 6, hh * 0.15, hh, hh * 0.35, base=-0.5), p, d, rng.uniform(0, 360)))
        # cristais pendurados (apontando para baixo)
        for k in range(7):
            a = rng.uniform(0, TAU)
            rad = rng.uniform(1.5, 5.0)
            p = np.array([math.cos(a) * rad, -3.0 - rng.uniform(0, 2.5), math.sin(a) * rad])
            hh = rng.uniform(2.5, 5.5)
            d = nz((math.cos(a) * 0.35, -1.0, math.sin(a) * 0.35))
            F.poliedro(colocar(pts_cristal(rng, 6, hh * 0.13, hh, hh * 0.3, base=-1.0), p, d, rng.uniform(0, 360)))
        M.sdf[R] = facetar(r[R], 1500, 18.0)
        out.update(M.malhas("ilha_v%d" % v))
    return out


def cenario_paredes():
    """Prismas colossais da Fenda (seção triangular, eixo +Y, altura 1,
    lado ~0.3): fraturados em blocos e com prismas menores grudados."""
    out = {}
    for v in range(3):
        rng = np.random.default_rng(600 + v)
        M = Montagem(escala_ao=0.06)
        F = M.f("cristal")
        lado = 0.16
        tri = [np.array([math.cos(a), 0, math.sin(a)]) * lado for a in (0.3, 0.3 + TAU / 3, 0.3 + 2 * TAU / 3)]
        cortes = sorted(rng.uniform(0.15, 0.85, [2, 3, 1][v]))
        ys = [-0.5] + list(np.array(cortes) - 0.5) + [0.5]
        for i in range(len(ys) - 1):
            y0, y1 = ys[i] + 0.006, ys[i + 1] - 0.006
            inc0 = rng.uniform(-0.06, 0.06, 2)
            inc1 = rng.uniform(-0.06, 0.06, 2)
            pts = []
            desv = np.array([rng.uniform(-0.01, 0.01), 0, rng.uniform(-0.01, 0.01)])
            for j, p in enumerate(tri):
                pts.append(p + desv + np.array([0, y0 + inc0[0] * p[0] / lado * 0.3 + inc0[1] * p[2] / lado * 0.3, 0]))
                pts.append(p + desv + np.array([0, y1 + inc1[0] * p[0] / lado * 0.3 + inc1[1] * p[2] / lado * 0.3, 0]))
            if i == len(ys) - 2:
                pts.append(np.array([rng.uniform(-0.04, 0.04), 0.5 + rng.uniform(0.05, 0.14), rng.uniform(-0.04, 0.04)]))
            if i == 0:
                pts.append(np.array([rng.uniform(-0.04, 0.04), -0.5 - rng.uniform(0.04, 0.1), rng.uniform(-0.04, 0.04)]))
            F.poliedro(pts)
        for k in range(4 + v * 2):
            y = rng.uniform(-0.4, 0.4)
            a = rng.uniform(0, TAU)
            p = np.array([math.cos(a) * lado * 0.45, y, math.sin(a) * lado * 0.45])
            d = nz((math.cos(a), rng.uniform(-0.6, 0.6), math.sin(a)))
            hh = rng.uniform(0.08, 0.2)
            F.poliedro(colocar(pts_cristal(rng, 3, hh * 0.25, hh, hh * 0.3, base=-0.02, afina=1.0), p, d, rng.uniform(0, 360)))
        out.update(M.malhas("parede_v%d" % v))
    return out


# =============================================================================
#  CIDADELA DO ARQUITETO — arquitetura geométrica de cristal e metal
# =============================================================================
def fort_torre():
    """Obelisco da Cidadela (~64 m): núcleo de cristal entre lâminas de metal
    flutuantes, aletas e coroa de cristal. Base em y = 0."""
    rng = np.random.default_rng(700)
    M = Montagem(escala_ao=3.0)
    G, C, L = M.f("geo"), M.f("cristal"), M.f("luz")
    # embasamento escalonado (hexagonal)
    for i, (r, y0, y1) in enumerate([(9.0, -2, 1.5), (7.6, 1.5, 3.2), (6.4, 3.2, 4.4)]):
        pts = []
        for k in range(6):
            a = TAU * k / 6 + math.pi / 6
            for y, rr in ((y0, r), (y1, r * 0.94)):
                pts.append((rr * math.cos(a), y, rr * math.sin(a)))
        G.poliedro(pts)
    # espinha de cristal
    C.poliedro(colocar(pts_cristal(rng, 6, 2.1, 66.0, 9.0, irreg=0.05, base=2.0, afina=1.0), (0, 0, 0)))
    # quatro lâminas de metal (pilares inclinados) em segmentos com frestas
    for k in range(4):
        a = TAU * k / 4 + math.pi / 4
        ex = np.array([math.cos(a), 0, math.sin(a)])
        tg = np.array([-math.sin(a), 0, math.cos(a)])
        y = 4.4
        seg = 0
        while y < 54:
            h = rng.uniform(6.0, 9.0)
            r0 = 4.8 - y * 0.055
            r1 = 4.8 - (y + h) * 0.055
            pts = []
            for (yy, rr) in ((y, r0), (y + h, r1)):
                for s in (-1, 1):
                    pts.append(ex * rr + tg * s * 1.4 * (rr / 4.8) + np.array([0, yy, 0]))
                    pts.append(ex * (rr + 1.3) + tg * s * 0.7 * (rr / 4.8) + np.array([0, yy, 0]))
            G.poliedro(pts)
            # fresta de luz entre os segmentos
            L.poliedro([ex * (r1 + 0.2) + tg * s * 0.6 + np.array([0, y + h + dy, 0]) for s in (-1, 1) for dy in (0.05, 0.55)] +
                       [ex * (r1 + 1.0) + tg * s * 0.4 + np.array([0, y + h + dy, 0]) for s in (-1, 1) for dy in (0.05, 0.55)])
            y += h + 0.6
            seg += 1
        # aleta externa
        pts = [ex * 5.2 + np.array([0, 6, 0]), ex * 9.5 + np.array([0, 8, 0]), ex * 5.0 + np.array([0, 30, 0]), ex * 7.0 + np.array([0, 14, 0])]
        pts = [p + tg * s * 0.35 for p in pts for s in (-1, 1)]
        G.poliedro(pts)
    # anéis-coleira
    for y, R in ((20.0, 4.6), (38.0, 3.6)):
        varrer(G, perfil_ret(0.55, 0.6, 0.18), R, 0, TAU, 24, y=y, pedacos_vazios=(0, 6, 12, 18))
        varrer(L, perfil_ret(0.12, 0.2), R + 0.55, 0, TAU, 24, y=y, pedacos_vazios=(0, 6, 12, 18))
    # coroa de cristais
    aglomerado(C, rng, n=7, raio_base=2.0, h=9.0, abertura=0.7, pos=(0, 56.0, 0), esbelto=(0.08, 0.13))
    return M.malhas("fort_torre")


def fort_arco():
    """Portal monumental (vão ~64 m x 46 m): pilones de metal, arco
    poligonal e cristais encastoados. Origem no chão, no centro do vão."""
    rng = np.random.default_rng(710)
    M = Montagem(escala_ao=3.0)
    G, C, L = M.f("geo"), M.f("cristal"), M.f("luz")
    for s in (-1, 1):
        x = s * 38.0
        # pilone em 3 blocos que afinam
        for (y0, y1, w0, w1) in ((-3, 16, 6.5, 5.6), (16.6, 32, 5.4, 4.4), (32.6, 44, 4.2, 3.4)):
            pts = []
            for (y, w) in ((y0, w0), (y1, w1)):
                for sx in (-1, 1):
                    for sz in (-1, 1):
                        pts.append((x + sx * w, y, sz * w * 0.8))
                        pts.append((x + sx * (w - 1.0), y, sz * (w * 0.8 + 0.8)))
            G.poliedro(pts)
            L.poliedro([(x - s * (w1 + 0.05), y1 - 2.5 + dy, sz * 1.0) for dy in (0, 2.0) for sz in (-1, 1)] +
                       [(x - s * (w1 + 0.35), y1 - 2.5 + dy, sz * 0.8) for dy in (0, 2.0) for sz in (-1, 1)])
        # cristal encastoado no pilone
        C.poliedro(colocar(pts_bipiramide(rng, 6, 2.6, 5.0, 5.0, cinta=4.0), (x - s * 5.2, 24.0, -3.6), (0, 1, 0)))
        aglomerado(C, rng, n=6, raio_base=3.0, h=12.0, abertura=0.6, pos=(x, 44.0, 0), esbelto=(0.08, 0.13))
    # arco: segmentos poligonais (perfil retangular) de pilone a pilone
    pts_arco = []
    n = 9
    for i in range(n + 1):
        t = i / n
        a = math.pi * t
        pts_arco.append(np.array([-38.0 * math.cos(a), 44.0 + 14.0 * math.sin(a), 0.0]))
    for i in range(n):
        p0, p1 = pts_arco[i], pts_arco[i + 1]
        d = nz(p1 - p0)
        nrm = np.array([-d[1], d[0], 0])
        pts = []
        for p in (p0 + d * 0.3, p1 - d * 0.3):
            for a in (-1.6, 1.6):
                for b in (-3.0, 3.0):
                    pts.append(p + nrm * a + np.array([0, 0, b]))
            pts.append(p + nrm * 2.4)
        G.poliedro(pts)
        if i % 2 == 0:
            L.poliedro([p + nrm * -1.7 + np.array([0, 0, b]) for p in (p0 + d * 0.8, p1 - d * 0.8) for b in (-0.5, 0.5)] +
                       [p + nrm * -2.0 + np.array([0, 0, b]) for p in (p0 + d * 0.8, p1 - d * 0.8) for b in (-0.3, 0.3)])
    # pedra-chave: grande gema
    C.poliedro(colocar(gema_brilhante(5.0, 0.4, 0.9), (0, 58.0, -2.5), (0, 0, -1)))
    return M.malhas("fort_arco")


def fort_anel():
    """Anel orbital da Cidadela (R = 22 m) em segmentos com glifos e luzes."""
    M = Montagem(escala_ao=1.0)
    G, L, C = M.f("geo"), M.f("luz"), M.f("cristal")
    rng = np.random.default_rng(720)
    varrer(G, perfil_ret(1.1, 0.9, 0.3), 22.0, 0, TAU, 60, pedacos_vazios=tuple(range(0, 60, 10)))
    varrer(G, perfil_losango(0.6, 1.6), 23.4, 0, TAU, 60, pedacos_vazios=tuple(range(5, 60, 10)))
    varrer(L, perfil_ret(0.2, 0.25), 20.85, 0, TAU, 60, pedacos_vazios=tuple(range(0, 60, 10)))
    for k in range(6):
        a = TAU * (k + 0.5) / 6
        p = np.array([math.cos(a) * 22.0, 0, math.sin(a) * 22.0])
        C.poliedro(colocar(pts_bipiramide(rng, 6, 1.3, 2.6, 2.6, cinta=1.0), p, (math.cos(a), 0, math.sin(a))))
    return M.malhas("fort_anel")


def fort_bloco():
    """Monólito geométrico (8 x 26 x 8 m) com sulcos de luz. Base em y = 0."""
    rng = np.random.default_rng(730)
    M = Montagem(escala_ao=2.0)
    G, L, C = M.f("geo"), M.f("luz"), M.f("cristal")
    y = -1.0
    for i, h in enumerate((9.0, 8.0, 7.0)):
        w = 4.0 - i * 0.7
        G.poliedro(pts_caixa((w, h * 0.5, w), 0.7) + np.array([0, y + h * 0.5, 0]))
        L.poliedro(pts_caixa((w + 0.05, 0.15, 0.6)) + np.array([0, y + h - 0.6, 0]))
        y += h + 0.5
    aglomerado(C, rng, n=5, raio_base=1.6, h=6.0, abertura=0.6, pos=(0, y - 0.5, 0), esbelto=(0.1, 0.15))
    return M.malhas("fort_bloco")


# =============================================================================
#  INIMIGOS
# =============================================================================
def inimigo_prisma():
    """Orbe facetado (r 1.25) numa cinta de controle da Legião com três
    garras-emissoras; as lentes prismáticas orbitam em volta (outro nó)."""
    rng = np.random.default_rng(800)
    M = Montagem(escala_ao=0.5)
    C, G, L = M.f("cristal"), M.f("geo"), M.f("luz")
    for t in estrela_octangula(2.35):
        C.poliedro(t)
    C.poliedro(np.array([(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)], float) * 1.08)
    # cristais menores brotando das faces da estrela
    for d in fibonacci(10, 0.4):
        hh = rng.uniform(0.45, 0.8)
        C.poliedro(colocar(pts_cristal(rng, 5, hh * 0.16, hh, hh * 0.4, base=-0.1), d * 0.62, d, rng.uniform(0, 360)))
    varrer(G, perfil_ret(0.12, 0.2, 0.05), 1.22, 0, TAU, 30, pedacos_vazios=(0, 10, 20))
    varrer(L, perfil_ret(0.05, 0.07), 1.33, 0, TAU, 30, pedacos_vazios=(0, 5, 10, 15, 20, 25))
    # garras convergindo na frente (-Z)
    for k in range(3):
        a = TAU * k / 3 + math.pi / 2
        u = np.array([math.cos(a), math.sin(a), 0])
        pts = []
        for (t, w) in ((0.0, 0.22), (0.55, 0.15), (1.0, 0.06)):
            ctr = u * (1.15 - 0.55 * t) + np.array([0, 0, -0.2 - 1.2 * t])
            tg = np.cross(u, (0, 0, 1))
            pts += [ctr + tg * w + u * 0.12, ctr - tg * w + u * 0.12, ctr + tg * w - u * 0.08, ctr - tg * w - u * 0.08]
        G.poliedro(pts)
        L.poliedro([u * 0.62 + np.array([0, 0, -1.42]) + d for d in ([0.05, 0, 0], [-0.05, 0, 0], [0, 0.05, 0], [0, -0.05, 0], [0, 0, -0.12])])
    # nós laterais
    for k in range(3):
        a = TAU * k / 3
        p = np.array([math.cos(a) * 1.3, math.sin(a) * 0.0, math.sin(a) * 1.3])
        G.poliedro(pts_caixa((0.22, 0.3, 0.22), 0.07) + p)
    out = M.malhas("prisma_nucleo")
    # lente: prisma triangular (eixo Y, altura 1.1)
    M2 = Montagem(escala_ao=0.3)
    F = M2.f("cristal")
    lado = 0.34
    pts = []
    for a in (0, TAU / 3, 2 * TAU / 3):
        for y in (-0.55, 0.55):
            pts.append((math.cos(a) * lado, y, math.sin(a) * lado))
    pts += [(0, 0.78, 0), (0, -0.78, 0)]
    F.poliedro(pts)
    out.update(M2.malhas("prisma_lente"))
    return out


def inimigo_eco():
    """Espírito de cristal: cabeça-máscara biterminada (ponta para a frente),
    crista de lascas, duas asas de estilhaços e cauda que se desfaz."""
    rng = np.random.default_rng(810)
    out = {}
    M = Montagem(escala_ao=0.4)
    C, L = M.f("cristal"), M.f("luz")
    # corpo: bipirâmide deitada (eixo Z), mais longa para trás
    corpo = pts_bipiramide(rng, 7, 0.5, 1.0, 1.7, cinta=0.25, irreg=0.06, giro=0.0)
    C.poliedro(rot(corpo, rot_euler(x=-90)))
    # rosto: placa frontal facetada
    C.poliedro([(-0.38, 0.12, -0.55), (0.38, 0.12, -0.55), (0, 0.42, -0.4), (0, -0.28, -0.7), (0, 0.05, -0.98), (-0.3, -0.1, -0.35), (0.3, -0.1, -0.35)])
    # crista de lascas para trás
    for k in range(5):
        a = -0.6 + 1.2 * k / 4
        d = nz((math.sin(a) * 0.6, 0.6, 1.0))
        C.poliedro(colocar(pts_lamina(rng.uniform(1.1, 1.6), 0.09, 0.05), (math.sin(a) * 0.25, 0.3, -0.1), d))
    # olhos (fendas)
    for s in (-1, 1):
        L.poliedro([(s * 0.12, 0.14, -0.72), (s * 0.32, 0.18, -0.58), (s * 0.12, 0.08, -0.74), (s * 0.3, 0.1, -0.6), (s * 0.2, 0.13, -0.7)])
    out.update(M.malhas("eco_corpo"))
    for s, nome in ((1, "d"), (-1, "e")):
        M = Montagem(escala_ao=0.3)
        C = M.f("cristal")
        for k in range(5):
            t = k / 4
            p = np.array([s * (0.15 + 0.4 * t), 0.05 * t, 0.15 + 0.35 * t])
            d = nz((s * (1.0 - 0.15 * k), 0.25 - 0.2 * t, 0.5 + 0.35 * k))
            C.poliedro(colocar(pts_lamina(1.6 - 0.18 * k, 0.16 - 0.015 * k, 0.05, curva=-0.08 * s), p, d, eixo_x=(0, 1, 0)))
        out.update(M.malhas("eco_asa_" + nome))
    M = Montagem(escala_ao=0.3)
    C = M.f("cristal")
    for k in range(6):
        z = 0.3 + k * 0.42
        s = 1.0 - k * 0.14
        C.poliedro(colocar(pts_bipiramide(rng, 5, 0.14 * s, 0.32 * s, 0.32 * s, cinta=0.05), (rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), z), nz((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 1.0)), rng.uniform(0, 360)))
    out.update(M.malhas("eco_cauda"))
    return out


def inimigo_guardiao():
    """Guardião de cristal (~6,4 m): golem de blocos facetados com espigões nos
    ombros e nas costas, punhos-maça e um arreio de controle da Legião.
    Origem nos pés. Pivôs: corpo, coxa_d/e (quadril, y = 3.0) e canela_d/e."""
    rng = np.random.default_rng(820)
    out = {}
    M = Montagem(escala_ao=1.0)
    C, G, L = M.f("cristal"), M.f("geo"), M.f("luz")
    # pélvis
    C.poliedro(pts_caixa((1.1, 0.45, 0.65), 0.25) + np.array([0, 3.1, 0]))
    # abdômen
    C.poliedro([(x * w, y, z * d) for (y, w, d) in ((3.3, 0.8, 0.55), (4.1, 1.0, 0.7)) for x in (-1, 1) for z in (-1, 1)])
    # peito largo (faceta heroica): ombros em y 5.4
    peito = []
    for (y, w, d, zf) in ((3.9, 1.2, 0.8, 0.0), (5.0, 1.9, 1.05, -0.15), (5.6, 1.55, 0.9, 0.0), (5.9, 0.7, 0.6, 0.1)):
        for x in (-1, 1):
            peito += [(x * w, y, -d + zf), (x * w, y, d * 0.85 + zf), (x * w * 0.6, y, -d - 0.25 + zf)]
    C.poliedro(peito)
    # cabeça: gema estreita com testa facetada, encaixada à frente
    cab = pts_bipiramide(rng, 6, 0.42, 0.55, 0.38, cinta=0.35, irreg=0.05, giro=math.pi / 6)
    C.poliedro(rot(cab, rot_euler(x=-12), (0, 6.15, -0.45)))
    L.poliedro([(-0.28, 6.2, -0.82), (0.28, 6.2, -0.82), (-0.24, 6.12, -0.86), (0.24, 6.12, -0.86), (0, 6.15, -0.9)])
    # ombros: aglomerados de espigões
    for s in (-1, 1):
        sh = np.array([s * 2.0, 5.35, 0.0])
        C.poliedro(pts_caixa((0.6, 0.55, 0.65), 0.22) + sh)
        for k in range(4):
            d = nz((s * rng.uniform(0.6, 1.2), rng.uniform(0.6, 1.3), rng.uniform(-0.5, 0.6)))
            hh = rng.uniform(1.2, 2.1)
            C.poliedro(colocar(pts_cristal(rng, 6, hh * 0.15, hh, hh * 0.3, base=-0.3), sh + d * 0.3, d, rng.uniform(0, 360)))
        # braço (bloco) e punho-maça de cristais
        ombro = sh + np.array([s * 0.35, -0.4, 0])
        cot = ombro + np.array([s * 0.35, -1.6, -0.25])
        C.poliedro(colocar(pts_bipiramide(rng, 6, 0.42, 0.95, 0.95, cinta=0.7), (ombro + cot) / 2, cot - ombro))
        punho = cot + np.array([s * 0.1, -1.4, -0.45])
        C.poliedro(colocar(pts_bipiramide(rng, 6, 0.36, 0.8, 0.8, cinta=0.6), (cot + punho) / 2, punho - cot))
        C.poliedro(gema_esferica(0.6, 1.0) + punho)
        for k in range(6):
            d = nz(rng.normal(size=3) + np.array([0, -0.6, -0.4]))
            hh = rng.uniform(0.6, 1.0)
            C.poliedro(colocar(pts_cristal(rng, 5, hh * 0.18, hh, hh * 0.4, base=-0.2), punho + d * 0.4, d, rng.uniform(0, 360)))
    # crista nas costas
    for k in range(6):
        a = -0.9 + 1.8 * k / 5
        p = np.array([math.sin(a) * 1.0, 4.6 + 0.9 * math.cos(a), 0.75])
        d = nz((math.sin(a) * 0.5, 0.9, 0.7))
        hh = rng.uniform(1.4, 2.4) * (1.0 - abs(a) * 0.3)
        C.poliedro(colocar(pts_cristal(rng, 6, hh * 0.13, hh, hh * 0.3, base=-0.4), p, d, rng.uniform(0, 360)))
    # arreio de controle da Legião: coleira + placa dorsal com antenas
    varrer(G, perfil_ret(0.14, 0.16, 0.05), 0.95, 0, TAU, 18, y=5.75, pedacos_vazios=(0,))
    G.poliedro(pts_caixa((0.55, 0.7, 0.18), 0.1) + np.array([0, 4.9, 1.05]))
    for s in (-1, 1):
        G.poliedro(pts_caixa((0.05, 0.6, 0.05)) + np.array([s * 0.35, 6.1, 1.05]))
        L.poliedro(pts_caixa((0.08, 0.08, 0.08)) + np.array([s * 0.35, 6.75, 1.05]))
    L.poliedro(pts_caixa((0.3, 0.05, 0.03)) + np.array([0, 5.2, 1.24]))
    L.poliedro(pts_caixa((0.3, 0.05, 0.03)) + np.array([0, 4.8, 1.24]))
    # núcleo do peito (brilho)
    L.poliedro(gema_esferica(0.32) + np.array([0, 4.7, -0.95]))
    out.update(M.malhas("guardiao_corpo"))
    for s, nome in ((1, "d"), (-1, "e")):
        M = Montagem(escala_ao=0.6)
        C = M.f("cristal")
        C.poliedro(colocar(pts_bipiramide(rng, 6, 0.5, 0.85, 0.85, cinta=0.5), (0, -0.75, 0), (0, 1, 0)))
        C.poliedro(gema_esferica(0.38) + np.array([0, -1.5, -0.12]))
        out.update(M.malhas("guardiao_coxa_" + nome))
        M = Montagem(escala_ao=0.6, chao=(-1.65, -1.1, 0.5))
        C = M.f("cristal")
        C.poliedro(colocar(pts_bipiramide(rng, 6, 0.42, 0.8, 0.8, cinta=0.4), (0, -0.7, 0), (0, 1, 0)))
        pe = [(x, y, z) for (y, w) in ((-1.62, 0.55), (-1.2, 0.35)) for x in (-w, w) for z in (-0.9, 0.5)]
        C.poliedro(pe)
        for k in range(3):
            x = (k - 1) * 0.32
            C.poliedro(colocar(pts_cristal(rng, 4, 0.12, 0.6, 0.25, base=-0.1), (x, -1.45, -0.7), nz((x * 0.4, 0.25, -1.0))))
        out.update(M.malhas("guardiao_canela_" + nome))
    return out


def inimigo_fragmento():
    """Mina-fragmento: ouriço de estilhaços em volta de um coração aceso."""
    rng = np.random.default_rng(830)
    M = Montagem(escala_ao=0.4)
    C, L = M.f("cristal"), M.f("luz")
    for d in fibonacci(14, 0.3):
        hh = rng.uniform(1.1, 1.65)
        C.poliedro(colocar(pts_cristal(rng, 4, hh * 0.12, hh, hh * 0.45, base=-0.05, afina=0.6), d * 0.2, d, rng.uniform(0, 360)))
    C.poliedro(gema_esferica(0.62))
    L.poliedro(gema_esferica(0.42) * np.array([1.0, 1.0, 1.0]) + np.array([0, 0, 0]))
    return M.malhas("fragmento_corpo")


def inimigo_lanca():
    """Lança de cristal kamikaze (~5,6 m): ponta à frente (-Z), cintas da
    Legião, aletas cristalinas e propulsor."""
    rng = np.random.default_rng(840)
    M = Montagem(escala_ao=0.5)
    C, G, L = M.f("cristal"), M.f("geo"), M.f("luz")
    haste = pts_bipiramide(rng, 8, 0.55, 3.4, 2.0, cinta=0.6, irreg=0.03, giro=0.0)
    C.poliedro(rot(haste, rot_euler(x=-90), (0, 0, -0.1)))
    for k in range(3):
        a = TAU * k / 3 + math.pi / 2
        u = np.array([math.cos(a), math.sin(a), 0])
        tg = np.cross(u, (0, 0, 1))
        pts = [u * 0.25 + np.array([0, 0, 0.0]), u * 0.25 + np.array([0, 0, 2.0]), u * 1.35 + np.array([0, 0, 1.9]), u * 1.0 + np.array([0, 0, 1.0])]
        pts = [p + tg * s * 0.06 for p in pts for s in (-1, 1)]
        C.poliedro(pts)
    for z, R in ((0.15, 0.62), (1.0, 0.42)):
        prof = [(-0.07, -0.12), (0.1, -0.15), (0.1, 0.15), (-0.07, 0.12)]
        pts_all = []
        for i in range(16):
            t0, t1 = TAU * i / 16, TAU * (i + 1) / 16
            pts = []
            for t in (t0, t1):
                for (dr, dz) in prof:
                    pts.append(((R + dr) * math.cos(t), (R + dr) * math.sin(t), z + dz))
            G.poliedro(pts)
    # propulsor
    pts = []
    for i in range(8):
        a = TAU * i / 8
        pts += [(0.38 * math.cos(a), 0.38 * math.sin(a), 1.6), (0.3 * math.cos(a), 0.3 * math.sin(a), 2.15)]
    G.poliedro(pts)
    L.poliedro([(0.26 * math.cos(TAU * i / 8), 0.26 * math.sin(TAU * i / 8), z) for i in range(8) for z in (2.16, 2.22)])
    for k in range(4):
        a = TAU * k / 4 + 0.3
        L.poliedro(pts_caixa((0.04, 0.04, 0.12)) + np.array([math.cos(a) * 0.72, math.sin(a) * 0.72, 0.15]))
    return M.malhas("lanca_corpo")


def inimigo_cristal():
    """Cristal vivo (HD): quartzo biterminado com cinta lapidada e quatro
    satélites biterminados (outro nó)."""
    rng = np.random.default_rng(850)
    out = {}
    M = Montagem(escala_ao=0.6)
    C = M.f("cristal")
    C.poliedro(pts_bipiramide(rng, 6, 1.05, 2.1, 1.9, cinta=1.2, irreg=0.05, giro=0.2))
    for k in range(3):
        a = TAU * k / 3 + 0.5
        d = nz((math.cos(a), rng.uniform(-0.3, 0.5), math.sin(a)))
        hh = rng.uniform(0.9, 1.3)
        C.poliedro(colocar(pts_cristal(rng, 6, hh * 0.18, hh, hh * 0.35, base=-0.3), d * 0.7, d, rng.uniform(0, 360)))
    out.update(M.malhas("cristal_nucleo"))
    M = Montagem(escala_ao=0.3)
    M.f("cristal").poliedro(pts_bipiramide(rng, 6, 0.32, 0.75, 0.75, cinta=0.35))
    out.update(M.malhas("cristal_satelite"))
    return out


# =============================================================================
#  PRISÃO — geodo com casulo de cristal escurecido, Cristalinos e grampo
# =============================================================================
def prisao():
    out = {}
    rng = np.random.default_rng(900)
    # base: taça de geodo (rocha esculpida)
    m = Modelo(["rocha"])
    R = "rocha"
    m.esfera(R, (0, -0.6, 0), 3.0)
    m.esfera(R, (0, -0.6, 0), 2.45, k=0.2, op=SUBTRAIR)
    m.plano(R, (0, 1, 0), (0, -0.7, 0), k=0.15)
    m.ruido(R, (0, 0, 0), 0.22, 1.6, oitavas=4, semente=31, cristas=0.5, estratos=0.06, freq_estratos=5.0)
    r = malhar_sdf(m, (-3.6, -4.0, -3.6), (3.6, 0.0, 3.6), 0.05, {R: 7000})
    M = Montagem(escala_ao=0.4)
    M.sdf[R] = facetar(r[R], 2600, 24.0)
    C = M.f("cristal")
    # dentes de ametista na borda interna
    for k in range(26):
        a = TAU * k / 26 + rng.uniform(-0.08, 0.08)
        p = np.array([math.cos(a) * 2.5, -0.95 + rng.uniform(-0.15, 0.1), math.sin(a) * 2.5])
        d = nz((-math.cos(a) * 0.8, 1.0, -math.sin(a) * 0.8))
        hh = rng.uniform(0.5, 0.95)
        C.poliedro(colocar(pts_cristal(rng, 6, hh * 0.2, hh, hh * 0.4, base=-0.2), p, d, rng.uniform(0, 360)))
    out.update(M.malhas("prisao_base"))
    # casulo de cristal escurecido: 6 lascas (cada uma num nó: voam ao partir)
    for k in range(6):
        M = Montagem(escala_ao=0.6)
        E = M.f("escuro")
        a = TAU * k / 6 + 0.2
        base_p = np.array([math.cos(a) * 1.55, -1.3, math.sin(a) * 1.55])
        d = nz((-math.cos(a) * 0.32, 1.0, -math.sin(a) * 0.32))
        hh = rng.uniform(4.4, 4.9)
        E.poliedro(colocar(pts_cristal(rng, 6, 0.85, hh, 1.4, irreg=0.12, base=-0.3), base_p, d, rng.uniform(0, 360)))
        for j in range(2):
            d2 = nz(d + rng.normal(size=3) * 0.35 + np.array([math.cos(a), 0, math.sin(a)]) * 0.5)
            h2 = rng.uniform(1.3, 2.2)
            E.poliedro(colocar(pts_cristal(rng, 6, h2 * 0.16, h2, h2 * 0.35, base=-0.2), base_p + d * rng.uniform(0.8, 2.8), d2, rng.uniform(0, 360)))
        out.update(M.malhas("prisao_lasca%d" % k))
    # grampo da Legião em volta do casulo
    M = Montagem(escala_ao=0.3)
    G, L = M.f("geo"), M.f("luz")
    varrer(G, perfil_ret(0.18, 0.22, 0.06), 2.05, 0, TAU, 32, y=0.9, pedacos_vazios=(0, 8, 16, 24))
    for k in range(4):
        a = TAU * (k + 0.5) / 4
        u = np.array([math.cos(a), 0, math.sin(a)])
        tg = np.array([-math.sin(a), 0, math.cos(a)])
        pts = [u * 1.9 + np.array([0, y, 0]) + tg * s * w for (y, w) in ((0.4, 0.32), (1.4, 0.32), (0.9, 0.42)) for s in (-1, 1)]
        pts += [u * 2.4 + np.array([0, y, 0]) + tg * s * 0.25 for y in (0.55, 1.25) for s in (-1, 1)]
        G.poliedro(pts)
        L.poliedro([u * 2.42 + np.array([0, 0.9 + dy, 0]) + tg * s * 0.1 for dy in (-0.12, 0.12) for s in (-1, 1)] +
                   [u * 2.5 + np.array([0, 0.9 + dy, 0]) + tg * s * 0.07 for dy in (-0.08, 0.08) for s in (-1, 1)])
    out.update(M.malhas("prisao_grampo"))
    return out


def _membro(m, campo, a, b, r1, r2, k=0.02):
    m.cone(campo, a, b, r1, r2, k=k)


def _braco(m, P, ombro, cotovelo, pulso, palma_n, dedos_dir, lado, fem=False, mao="aberta"):
    """Braço adulto: deltoide, bíceps/tríceps, antebraço afunilado e mão com
    dedos. palma_n = normal da palma; dedos_dir = direção dos dedos."""
    ombro, cotovelo, pulso = (np.array(v, float) for v in (ombro, cotovelo, pulso))
    f = 0.86 if fem else 1.0
    ua = cotovelo - ombro
    fa = pulso - cotovelo
    # deltoide envolvendo a cabeça do úmero
    m.elipsoide(P, ombro + nz(ua) * 0.03 + np.array([0.012 * lado, 0, 0]), (0.052 * f, 0.064 * f, 0.056 * f), k=0.03, rot=base_y(ua))
    m.cone(P, ombro, cotovelo, 0.043 * f, 0.033 * f, k=0.03)
    # bíceps (frente) e tríceps (trás)
    frente = nz(np.cross(ua, (1, 0, 0)) if abs(nz(ua)[0]) < 0.9 else np.cross(ua, (0, 0, 1)))
    if frente[2] > 0:
        frente = -frente
    m.elipsoide(P, ombro + ua * 0.55 + frente * 0.014, (0.03 * f, 0.075 * f, 0.03 * f), k=0.025, rot=base_y(ua))
    m.elipsoide(P, ombro + ua * 0.45 - frente * 0.016, (0.032 * f, 0.085 * f, 0.03 * f), k=0.025, rot=base_y(ua))
    m.esfera(P, cotovelo, 0.034 * f, k=0.02)
    # antebraço: massa muscular perto do cotovelo, afina no pulso
    m.cone(P, cotovelo, pulso, 0.036 * f, 0.022 * f, k=0.025)
    m.elipsoide(P, cotovelo + fa * 0.3, (0.036 * f, 0.08 * f, 0.03 * f), k=0.025, rot=base_y(fa))
    # mão
    pn = nz(palma_n)
    dd = nz(np.array(dedos_dir, float) - pn * np.dot(dedos_dir, pn))
    lat = nz(np.cross(dd, pn)) * lado
    R = np.stack([lat, dd, -pn], axis=1)  # x = lateral, y = dedos, z = dorso
    centro = pulso + dd * 0.045 * f
    m.caixa(P, centro, (0.038 * f, 0.045 * f, 0.012 * f), arred=0.01, k=0.012, rot=R)
    m.esfera(P, pulso, 0.022 * f, k=0.015)
    curva = 0.0 if mao == "aberta" else 0.9
    for i in range(4):
        x = (-0.027 + i * 0.018) * f
        comp = (0.07, 0.08, 0.076, 0.06)[i] * f
        base = centro + R @ np.array([x, 0.043 * f, 0.0])
        meio = base + R @ np.array([x * 0.08, comp * 0.55, -comp * 0.25 * curva])
        ponta = meio + R @ np.array([x * 0.05, comp * 0.45 * (1 - curva * 0.6), -comp * 0.55 * curva])
        m.cone(P, base, meio, 0.0095 * f, 0.008 * f, k=0.006)
        m.cone(P, meio, ponta, 0.008 * f, 0.0065 * f, k=0.004)
    # polegar
    tb = centro + R @ np.array([-0.036 * f, -0.02 * f, -0.008 * f])
    tm = tb + R @ np.array([-0.022 * f, 0.035 * f, -0.018 * f])
    tp = tm + R @ np.array([-0.004 * f, 0.03 * f, -0.01 * f - 0.02 * curva])
    m.cone(P, tb, tm, 0.012 * f, 0.009 * f, k=0.01)
    m.cone(P, tm, tp, 0.009 * f, 0.007 * f, k=0.005)


def _perna(m, P, quadril, joelho, tornozelo, frente_pe, lado, fem=False):
    quadril, joelho, tornozelo = (np.array(v, float) for v in (quadril, joelho, tornozelo))
    f = 0.93 if fem else 1.0
    th = joelho - quadril
    sh = tornozelo - joelho
    m.cone(P, quadril, joelho, 0.072 * f, 0.046 * f, k=0.04)
    # quadríceps (vasto lateral e medial), adutores
    m.elipsoide(P, quadril + th * 0.45 + np.array([0.022 * lado, 0, -0.025]), (0.05 * f, 0.15 * f, 0.05 * f), k=0.035, rot=base_y(th))
    m.elipsoide(P, quadril + th * 0.78 + np.array([-0.018 * lado, 0, -0.02]), (0.036 * f, 0.07 * f, 0.036 * f), k=0.03, rot=base_y(th))
    m.elipsoide(P, quadril + th * 0.3 + np.array([-0.035 * lado, 0, 0.0]), (0.045 * f, 0.12 * f, 0.05 * f), k=0.035, rot=base_y(th))
    # joelho e patela
    m.esfera(P, joelho, 0.044 * f, k=0.02)
    m.elipsoide(P, joelho + np.array([0, 0.01, -0.035]), (0.024, 0.03, 0.014), k=0.015)
    # panturrilha e canela
    m.cone(P, joelho, tornozelo, 0.043 * f, 0.025 * f, k=0.03)
    m.elipsoide(P, joelho + sh * 0.32 + np.array([0.004 * lado, 0, 0.03]), (0.042 * f, 0.1 * f, 0.04 * f), k=0.03, rot=base_y(sh))
    # pé
    fp = nz(np.array(frente_pe, float))
    m.esfera(P, tornozelo, 0.027 * f, k=0.015)
    m.elipsoide(P, tornozelo + np.array([0, -0.045, 0]) + fp * 0.06, (0.038 * f, 0.026, 0.12 * f), k=0.03, rot=base_y((0, 1, 0), (fp[2], 0, -fp[0])) if False else rot_euler(y=math.degrees(math.atan2(-fp[0], -fp[2]))))
    m.elipsoide(P, tornozelo + np.array([0, -0.055, 0.015]) - fp * 0.01, (0.03, 0.025, 0.04), k=0.02)
    m.plano(P, (0, -1, 0), (0, 0.0, 0), k=0.01)


def _cabeca(m, P, c, R, fem=False):
    """Cabeça adulta com rosto definido (sistema local: frente -Z)."""
    m.entrar(c, R)
    f = 0.94 if fem else 1.0
    m.elipsoide(P, (0, 0.025, 0.012), (0.074 * f, 0.093 * f, 0.1 * f))                      # crânio
    m.elipsoide(P, (0, -0.03, -0.03), (0.064 * f, 0.08 * f, 0.075 * f), k=0.03)              # face
    for s in (-1, 1):
        m.cone(P, (0.064 * s * f, -0.012, 0.0), (0.03 * s * f, -0.098 * f, -0.068 * f), 0.018 * f, 0.014 * f, k=0.03)   # mandíbula
        m.elipsoide(P, (0.046 * s * f, -0.004, -0.072 * f), (0.022, 0.013, 0.017), k=0.02)   # maçãs do rosto
        m.cone(P, (0.012 * s, 0.032, -0.097 * f), (0.058 * s * f, 0.036, -0.078 * f), 0.011 * f, 0.009 * f, k=0.012)  # arcada
        m.elipsoide(P, (0.032 * s * f, 0.011, -0.094 * f), (0.019, 0.012, 0.016), k=0.01, op=SUBTRAIR)  # órbita
        m.esfera(P, (0.032 * s * f, 0.011, -0.083 * f), 0.0118, k=0.004)                     # globo ocular
        m.cone(P, (0.02 * s * f, 0.02, -0.093 * f), (0.045 * s * f, 0.019, -0.088 * f), 0.004, 0.0035, k=0.004)  # pálpebra
        m.elipsoide(P, (0.076 * s * f, 0.0, 0.006), (0.009, 0.027 * f, 0.016), k=0.008)      # orelha
        m.elipsoide(P, (0.011 * s, -0.034, -0.104 * f), (0.0085, 0.0075, 0.008), k=0.006)    # asa do nariz
        m.elipsoide(P, (0.04 * s * f, -0.05, -0.078 * f), (0.016, 0.02, 0.012), k=0.015, op=SUBTRAIR)  # sulco da bochecha
    m.cone(P, (0, 0.03, -0.097 * f), (0, -0.028, -0.117 * f), 0.007, 0.0105, k=0.01)          # dorso do nariz
    m.esfera(P, (0, -0.031, -0.114 * f), 0.0105, k=0.006)
    m.elipsoide(P, (0, -0.056, -0.098 * f), (0.02, 0.0065 if not fem else 0.0075, 0.009), k=0.006)   # lábio superior
    m.elipsoide(P, (0, -0.068, -0.095 * f), (0.0165, 0.0075 if not fem else 0.0088, 0.0095), k=0.006)  # lábio inferior
    m.cone(P, (-0.02, -0.061, -0.104 * f), (0.02, -0.061, -0.104 * f), 0.0016, 0.0016, k=0.003, op=SUBTRAIR)
    m.elipsoide(P, (0, -0.103 * f, -0.07 * f), (0.02 * f, 0.016, 0.017), k=0.015)            # queixo
    m.elipsoide(P, (0, 0.06, -0.075 * f), (0.05 * f, 0.03, 0.03), k=0.03)                    # testa
    m.sair()


def _tronco(m, P, fem=False, inclina=0.0):
    """Tronco adulto de pé (pés em y=0, ~1,82 m). fem: ombros e cintura
    estreitos, quadril largo, seios."""
    sh = 0.86 if fem else 1.0
    y = 0.95 if fem else 1.0
    m.elipsoide(P, (0, 1.335 * y, 0.0), (0.138 * sh, 0.165 * y, 0.1 * sh), rot=rot_euler(x=inclina))       # caixa torácica
    m.elipsoide(P, (0, 1.12 * y, -0.008), (0.112 * sh if not fem else 0.1, 0.13 * y, 0.084), k=0.05)      # abdômen
    m.elipsoide(P, (0, 0.95 * y, 0.0), (0.148 if not fem else 0.162, 0.1 * y, 0.1), k=0.05)               # pelve
    for s in (-1, 1):
        m.elipsoide(P, (0.07 * s, 0.905 * y, 0.06), (0.074 if not fem else 0.08, 0.085 * y, 0.068), k=0.04)  # glúteos
        m.elipsoide(P, (0.108 * s * sh, 1.06 * y, 0.0), (0.042, 0.085 * y, 0.068), k=0.04)                 # oblíquos
        m.elipsoide(P, (0.1 * s * sh, 1.3 * y, 0.055), (0.06 * sh, 0.12 * y, 0.05), k=0.04)                # dorsais
        m.cone(P, (0.04 * s, 1.56 * y, 0.03), (0.165 * s * sh, 1.49 * y, 0.02), 0.03, 0.026, k=0.03)       # trapézio
        m.cone(P, (0.02 * s, 1.505 * y, -0.062), (0.155 * s * sh, 1.515 * y, -0.03), 0.009, 0.009, k=0.012)  # clavícula
        m.cone(P, (0.058 * s, 1.71 * y, 0.02), (0.016 * s, 1.5 * y, -0.05), 0.012, 0.012, k=0.015)          # esternocleidomastoideo
        if fem:
            m.elipsoide(P, (0.064 * s, 1.315 * y, -0.085), (0.052, 0.05, 0.045), k=0.03, rot=rot_euler(x=10))  # seios
        else:
            m.elipsoide(P, (0.068 * s, 1.36 * y, -0.073), (0.074, 0.05, 0.034), k=0.03, rot=rot_euler(z=10 * s))  # peitorais
            for r in range(3):
                m.elipsoide(P, (0.026 * s, 1.19 * y - r * 0.055, -0.084), (0.024, 0.022, 0.012), k=0.016)    # abdominais
    m.cone(P, (0, 1.27 * y, -0.1), (0, 1.0 * y, -0.088), 0.0035, 0.0035, k=0.008, op=SUBTRAIR)             # linha alba
    m.cone(P, (0, 1.5 * y, 0.1), (0, 1.0 * y, 0.085), 0.006, 0.006, k=0.012, op=SUBTRAIR)                  # coluna
    m.esfera(P, (0, 1.505 * y, -0.07), 0.012, k=0.01, op=SUBTRAIR)                                         # fúrcula
    m.cone(P, (0, 1.665 * y, 0.012), (0, 1.48 * y, 0.0), 0.05 * sh, 0.058 * sh, k=0.025)                    # pescoço


# =============================================================================
#  CRISTALINOS — anatomia adulta em PLANOS (como a "cabeça planar" dos
#  ateliês): cada massa muscular é um poliedro convexo facetado. Nada
#  arredondado: o corpo de cristal mostra a anatomia por facetas e quinas.
# =============================================================================
def _frente(u, dica):
    dica = np.array(dica, float)
    f = dica - u * np.dot(dica, u)
    if np.linalg.norm(f) < 1e-4:
        f = np.array([1.0, 0, 0]) - u * u[0]
    return f / np.linalg.norm(f)


def _secao(c, u, f, rs, rf, desloc=0.0, n=8, giro=0.0, rng=None):
    s = np.cross(u, f)
    s /= np.linalg.norm(s)
    pts = []
    for k in range(n):
        a = giro + TAU * k / n
        j = 1.0 if rng is None else rng.uniform(0.97, 1.03)
        pts.append(c + f * desloc + (s * math.cos(a) * rs + f * math.sin(a) * rf) * j)
    return pts


def _membro_p(F, a, b, perfil, dica=(0, 0, -1), n=8, rng=None, giro=0.0):
    """perfil: [(t, raio_lado, raio_frente, desloc_frente)] ao longo do osso."""
    a = np.array(a, float)
    b = np.array(b, float)
    L = np.linalg.norm(b - a)
    u = (b - a) / L
    f = _frente(u, dica)
    secs = [_secao(a + u * L * t, u, f, rs, rf, dz, n, giro, rng) for (t, rs, rf, dz) in perfil]
    for i in range(len(secs) - 1):
        F.poliedro(secs[i] + secs[i + 1])


def _mao_p(F, pulso, fd, pn, lado, curl=0.25, esc=1.0, polegar=0.6):
    """Mão: palma em placa facetada, quatro dedos de duas falanges e polegar.
    fd = direção dos dedos; pn = normal da palma (lado de dentro)."""
    pulso = np.array(pulso, float)
    fd = nz(fd)
    pn = np.array(pn, float)
    pn = nz(pn - fd * np.dot(pn, fd))
    s = np.cross(fd, pn) * lado
    pts = []
    for (t, w, e) in ((0.0, 0.028, 0.013), (0.045, 0.04, 0.016), (0.092, 0.042, 0.011)):
        for sx in (-1, 1):
            for se in (-1, 1):
                pts.append(pulso + (fd * t + s * sx * w + pn * se * e) * esc)
    F.poliedro(pts)
    # eminência tenar (base do polegar)
    F.poliedro([pulso + (fd * t + s * sx + pn * pz) * esc for (t, sx, pz) in
                ((0.01, 0.02, 0.0), (0.05, 0.038, 0.004), (0.03, 0.045, 0.012), (0.015, 0.03, 0.015), (0.05, 0.02, 0.016), (0.02, 0.035, -0.008))])
    for i, (off, comp) in enumerate(((-0.03, 0.072), (-0.01, 0.083), (0.01, 0.079), (0.029, 0.063))):
        base = pulso + (fd * 0.09 + s * off) * esc
        c1 = curl * (1.0 + 0.15 * i)
        d1 = nz(fd * math.cos(c1) + pn * math.sin(c1))
        m1 = base + d1 * comp * 0.55 * esc
        d2 = nz(fd * math.cos(c1 * 2.2) + pn * math.sin(c1 * 2.2))
        m2 = m1 + d2 * comp * 0.45 * esc
        r = 0.0088 * esc * (0.85 if i == 3 else 1.0)
        _membro_p(F, base, m1, [(0.0, r, r * 0.85, 0.0), (1.0, r * 0.9, r * 0.75, 0.0)], dica=pn, n=5)
        _membro_p(F, m1, m2, [(0.0, r * 0.9, r * 0.75, 0.0), (1.0, r * 0.62, r * 0.5, 0.0)], dica=pn, n=5)
    # polegar
    tb = pulso + (fd * 0.035 + s * 0.04 + pn * 0.008) * esc
    dt = nz(fd * 0.55 + s * 0.65 + pn * polegar * 0.6)
    t1 = tb + dt * 0.045 * esc
    dt2 = nz(dt + pn * polegar * 0.8)
    t2 = t1 + dt2 * 0.035 * esc
    _membro_p(F, tb, t1, [(0.0, 0.011 * esc, 0.01 * esc, 0.0), (1.0, 0.0095 * esc, 0.008 * esc, 0.0)], dica=pn, n=5)
    _membro_p(F, t1, t2, [(0.0, 0.0095 * esc, 0.008 * esc, 0.0), (1.0, 0.0065 * esc, 0.0055 * esc, 0.0)], dica=pn, n=5)


def _pe_p(F, tornozelo, frente, lado, esc=1.0):
    t = np.array(tornozelo, float)
    f = nz(np.array([frente[0], 0.0, frente[2]]))
    s = np.cross(f, (0, 1, 0))
    def P(x, y, z):
        return np.array([t[0], 0.0, t[2]]) + (s * x + f * z) * esc + np.array([0, y * esc, 0])
    # calcanhar + tornozelo + peito do pé
    F.poliedro([P(sx * 0.03, y, z) for sx in (-1, 1) for (y, z) in ((0.0, -0.06), (0.05, -0.065), (0.085, -0.02), (0.0, 0.02))] +
               [P(0.0, 0.1, -0.01), P(0.0, 0.075, 0.06)])
    # metatarsos (arco) até a bola do pé
    F.poliedro([P(x, y, z) for (x, y, z) in ((-0.032, 0.0, 0.0), (0.03, 0.0, 0.0), (-0.025, 0.07, 0.01), (0.022, 0.065, 0.02),
                                            (-0.045, 0.0, 0.12), (0.04, 0.0, 0.125), (-0.04, 0.03, 0.115), (0.035, 0.032, 0.12), (0.0, 0.045, 0.1))])
    # dedos (bloco facetado com o hálux destacado)
    F.poliedro([P(x, y, z) for (x, y, z) in ((-0.043, 0.0, 0.118), (0.01, 0.0, 0.122), (-0.04, 0.022, 0.118), (0.008, 0.024, 0.122),
                                            (-0.036, 0.0, 0.16), (0.006, 0.0, 0.17), (-0.034, 0.014, 0.158), (0.005, 0.016, 0.168))])
    F.poliedro([P(x, y, z) for (x, y, z) in ((0.012, 0.0, 0.122), (0.041, 0.0, 0.124), (0.012, 0.026, 0.124), (0.038, 0.03, 0.124),
                                            (0.014, 0.0, 0.19), (0.036, 0.0, 0.188), (0.015, 0.018, 0.186), (0.034, 0.02, 0.184))])


def _cabeca_p(F, L, c, R, fem=False):
    """Cabeça planar (frente -Z): crânio facetado, testa, arcos
    supraorbitais, maçãs, nariz em quilha, focinho/lábios, mandíbula,
    queixo e orelhas. Olhos (L) em lentes acesas sob o cenho."""
    e = 0.94 if fem else 1.0
    def H(pts):
        return [c + R @ (np.array(p, float) * e) for p in pts]
    cran = []
    for lat in (-0.35, 0.05, 0.4, 0.7, 0.92):
        for k in range(10):
            a = TAU * k / 10
            x, z = math.cos(a), math.sin(a)
            y = lat
            r = math.sqrt(max(0.0, 1.0 - lat * lat))
            p = np.array([x * r * 0.074, 0.012 + y * 0.1, 0.01 + z * r * 0.1])
            if p[2] < -0.04 and p[1] < 0.05:
                continue
            cran.append(p)
    cran.append(np.array([0, 0.113, 0.01]))
    cran += [np.array(v) for v in ((0.05, 0.07, -0.082), (-0.05, 0.07, -0.082), (0.0, 0.08, -0.088), (0.06, 0.035, -0.086), (-0.06, 0.035, -0.086), (0.0, 0.04, -0.097))]
    F.poliedro(H(cran))
    pro = 0.004 if fem else 0.0
    # arcos supraorbitais (cenho)
    for s in (-1, 1):
        F.poliedro(H([(s * 0.064, 0.03, -0.084), (s * 0.04, 0.032, -0.099 + pro), (s * 0.012, 0.027, -0.104 + pro), (s * 0.064, 0.014, -0.08),
                      (s * 0.04, 0.012, -0.097 + pro), (s * 0.012, 0.012, -0.1 + pro), (s * 0.05, 0.03, -0.06), (s * 0.012, 0.03, -0.075)]))
    F.poliedro(H([(0.013, 0.027, -0.104 + pro), (-0.013, 0.027, -0.104 + pro), (0.0, 0.03, -0.103 + pro), (0.0, 0.01, -0.1), (0.012, 0.012, -0.099), (-0.012, 0.012, -0.099), (0.0, 0.02, -0.08)]))
    # maçãs do rosto
    for s in (-1, 1):
        F.poliedro(H([(s * 0.058, 0.0, -0.072), (s * 0.044, -0.012, -0.087), (s * 0.062, -0.03, -0.054), (s * 0.04, -0.036, -0.083),
                      (s * 0.068, -0.008, -0.02), (s * 0.05, -0.045, -0.035), (s * 0.03, -0.01, -0.08), (s * 0.05, 0.0, -0.05), (s * 0.066, 0.01, -0.03)]))
    # nariz em quilha
    F.poliedro(H([(0.0, 0.016, -0.1), (0.008, 0.0, -0.104), (-0.008, 0.0, -0.104), (0.0, -0.033, -0.127), (0.017, -0.04, -0.109),
                  (-0.017, -0.04, -0.109), (0.0, -0.046, -0.114), (0.011, -0.046, -0.1), (-0.011, -0.046, -0.1), (0.0, 0.0, -0.09), (0.0, -0.03, -0.095)]))
    # focinho (maxila) e lábios
    lb = 1.15 if fem else 1.0
    F.poliedro(H([(0.031, -0.044, -0.095), (-0.031, -0.044, -0.095), (0.0, -0.049, -0.106), (0.03, -0.072, -0.092), (-0.03, -0.072, -0.092),
                  (0.04, -0.05, -0.06), (-0.04, -0.05, -0.06), (0.036, -0.08, -0.06), (-0.036, -0.08, -0.06)]))
    F.poliedro(H([(0.0, -0.058, -0.1085 - 0.002 * lb), (0.012, -0.06, -0.107), (-0.012, -0.06, -0.107), (0.025, -0.067, -0.098), (-0.025, -0.067, -0.098),
                  (0.0, -0.066, -0.11 - 0.003 * lb), (0.01, -0.067, -0.108), (-0.01, -0.067, -0.108), (0.0, -0.06, -0.095)]))
    F.poliedro(H([(0.0, -0.069, -0.108 - 0.003 * lb), (0.011, -0.069, -0.105), (-0.011, -0.069, -0.105), (0.022, -0.069, -0.097), (-0.022, -0.069, -0.097),
                  (0.0, -0.079, -0.104 - 0.002 * lb), (0.012, -0.077, -0.1), (-0.012, -0.077, -0.1), (0.0, -0.075, -0.09)]))
    # mandíbula e queixo
    qx = 0.85 if fem else 1.0
    F.poliedro(H([(0.0, -0.096, -0.092), (0.022 * qx, -0.097, -0.087), (-0.022 * qx, -0.097, -0.087), (0.0, -0.112, -0.083), (0.02 * qx, -0.111, -0.077),
                  (-0.02 * qx, -0.111, -0.077), (0.056 * qx, -0.088, -0.022), (-0.056 * qx, -0.088, -0.022), (0.066 * qx, -0.062, 0.002),
                  (-0.066 * qx, -0.062, 0.002), (0.069, -0.02, 0.0), (-0.069, -0.02, 0.0), (0.035, -0.08, -0.07), (-0.035, -0.08, -0.07),
                  (0.03, -0.1, -0.02), (-0.03, -0.1, -0.02)]))
    # orelhas
    for s in (-1, 1):
        F.poliedro(H([(s * 0.071, 0.012, 0.008), (s * 0.08, 0.002, 0.02), (s * 0.078, -0.034, 0.016), (s * 0.071, -0.03, 0.004),
                      (s * 0.083, 0.016, 0.028), (s * 0.071, -0.042, 0.022), (s * 0.068, 0.0, 0.03)]))
    # olhos: lentes sob o cenho (acendem quando o Cristalino é libertado)
    for s in (-1, 1):
        L.poliedro(H([(s * 0.021, 0.003, -0.091), (s * 0.046, 0.004, -0.086), (s * 0.033, 0.009, -0.093), (s * 0.033, -0.002, -0.093), (s * 0.033, 0.003, -0.096)]))


def _tronco_p(F, rng, fem, inclina=0.0):
    if fem:
        secs = [(0.84, 0.163, 0.1, 0.004), (0.93, 0.186, 0.112, 0.006), (1.0, 0.172, 0.1, 0.0), (1.08, 0.124, 0.084, -0.004),
                (1.16, 0.134, 0.09, -0.006), (1.25, 0.146, 0.096, -0.004), (1.33, 0.156, 0.094, 0.0), (1.39, 0.15, 0.08, 0.008), (1.44, 0.064, 0.054, 0.015)]
    else:
        secs = [(0.86, 0.145, 0.096, 0.004), (0.95, 0.158, 0.104, 0.004), (1.02, 0.148, 0.098, 0.0), (1.1, 0.134, 0.092, -0.004),
                (1.2, 0.152, 0.104, -0.008), (1.3, 0.176, 0.116, -0.005), (1.4, 0.19, 0.11, 0.002), (1.47, 0.168, 0.086, 0.012), (1.52, 0.07, 0.06, 0.015)]
    anel = []
    for (y, w, d, zc) in secs:
        pts = []
        for k in range(12):
            a = TAU * k / 12 + math.pi / 12
            x = math.cos(a) * w
            z = math.sin(a) * d
            if z < 0:
                z *= 0.92  # frente um pouco mais plana
            pts.append(np.array([x, y, zc + z]))
        anel.append(pts)
    for i in range(len(anel) - 1):
        F.poliedro(anel[i] + anel[i + 1])
    if fem:
        # seios: cones facetados
        for s in (-1, 1):
            c = np.array([s * 0.074, 1.27, -0.075])
            pts = [c + np.array([math.cos(a) * 0.062, math.sin(a) * 0.058, 0.0]) for a in np.linspace(0, TAU, 7, endpoint=False)]
            pts += [c + np.array([s * 0.006 + math.cos(a) * 0.044, -0.012 + math.sin(a) * 0.04, -0.045]) for a in np.linspace(0, TAU, 7, endpoint=False)]
            pts += [c + np.array([s * 0.01, -0.02, -0.075])]
            F.poliedro(pts)
        y_ab = (1.16, 1.1, 1.04)
        ab_z = -0.088
    else:
        # peitorais: placas largas e planas (esterno -> axila)
        for s in (-1, 1):
            F.poliedro([np.array(p) for p in ((s * 0.008, 1.43, -0.11), (s * 0.008, 1.29, -0.125), (s * 0.12, 1.28, -0.112), (s * 0.165, 1.37, -0.08),
                                              (s * 0.14, 1.43, -0.095), (s * 0.06, 1.445, -0.108), (s * 0.008, 1.42, -0.085), (s * 0.12, 1.3, -0.085),
                                              (s * 0.15, 1.4, -0.06), (s * 0.06, 1.3, -0.11))])
        y_ab = (1.235, 1.165, 1.095)
        ab_z = -0.104
    # abdominais: três pares de placas
    for i, y in enumerate(y_ab):
        for s in (-1, 1):
            h = 0.03 if i < 2 else 0.034
            x0 = s * 0.006
            x1 = s * (0.05 - i * 0.003)
            pts = []
            for (x, yy) in ((x0, y + h), (x1, y + h * 0.9), (x0, y - h), (x1, y - h * 0.85)):
                pts.append(np.array([x, yy, ab_z - 0.008 - (0.002 if i == 0 else 0.0)]))
                pts.append(np.array([x, yy, ab_z + 0.02]))
            pts.append(np.array([(x0 + x1) * 0.5, y, ab_z - 0.013]))
            F.poliedro(pts)
    # oblíquos / serrátil
    for s in (-1, 1):
        F.poliedro([np.array(p) for p in ((s * 0.13, 1.25, -0.07), (s * 0.155, 1.18, -0.04), (s * 0.13, 1.05, -0.05), (s * 0.1, 1.08, -0.085),
                                          (s * 0.1, 1.22, -0.09), (s * 0.12, 1.1, 0.0), (s * 0.15, 1.2, 0.0))])
    # trapézio e escápulas
    yo = 1.39 if fem else 1.47
    F.poliedro([np.array(p) for p in ((0.05, yo + 0.09, 0.02), (-0.05, yo + 0.09, 0.02), (0.16, yo + 0.02, 0.012), (-0.16, yo + 0.02, 0.012),
                                      (0.08, yo - 0.06, 0.075), (-0.08, yo - 0.06, 0.075), (0.0, yo - 0.16, 0.085), (0.0, yo + 0.08, 0.045))])
    for s in (-1, 1):
        F.poliedro([np.array(p) for p in ((s * 0.04, yo - 0.05, 0.085), (s * 0.12, yo - 0.03, 0.08), (s * 0.13, yo - 0.12, 0.085), (s * 0.06, yo - 0.17, 0.088),
                                          (s * 0.05, yo - 0.06, 0.06), (s * 0.12, yo - 0.12, 0.06))])
    # glúteos
    for s in (-1, 1):
        c = np.array([s * 0.072, 0.92 if fem else 0.93, 0.07])
        pts = [c + np.array([math.cos(a) * 0.075, math.sin(a) * 0.075, 0.0]) for a in np.linspace(0, TAU, 8, endpoint=False)]
        pts += [c + np.array([math.cos(a) * 0.05, math.sin(a) * 0.05 - 0.01, 0.04 if fem else 0.034]) for a in np.linspace(0, TAU, 8, endpoint=False)]
        F.poliedro(pts)


def _perna_p(F, quadril, joelho, tornozelo, frente_pe, lado, fem=False, rng=None):
    k = 0.92 if fem else 1.0
    _membro_p(F, quadril, joelho, [(0.0, 0.088 * k, 0.088 * k, 0.0), (0.22, 0.082 * k, 0.09 * k, 0.012), (0.55, 0.068 * k, 0.074 * k, 0.012),
                                   (0.85, 0.054 * k, 0.056 * k, 0.006), (1.0, 0.05 * k, 0.05 * k, 0.0)], rng=rng)
    # vasto medial (gota acima do joelho) e patela
    j = np.array(joelho, float)
    q = np.array(quadril, float)
    u = nz(j - q)
    F.poliedro(_secao(q + (j - q) * 0.78, u, _frente((u), (0, 0, -1)), 0.05 * k, 0.05 * k, 0.012, 7, 0.0) +
               [j + np.array([-lado * 0.03, 0.04, -0.045]) * k, j + np.array([-lado * 0.045, 0.06, -0.02]) * k])
    F.poliedro([j + np.array(p) * k for p in ((0.0, 0.025, -0.055), (0.022, 0.0, -0.05), (-0.022, 0.0, -0.05), (0.0, -0.03, -0.05), (0.0, 0.0, -0.035), (0.018, 0.02, -0.035), (-0.018, 0.02, -0.035))])
    _membro_p(F, joelho, tornozelo, [(0.0, 0.05 * k, 0.05 * k, 0.0), (0.22, 0.054 * k, 0.062 * k, -0.016), (0.5, 0.042 * k, 0.046 * k, -0.008),
                                     (0.85, 0.03 * k, 0.032 * k, 0.0), (1.0, 0.03 * k, 0.034 * k, 0.0)], rng=rng)
    # tíbia (quina frontal)
    t = np.array(tornozelo, float)
    F.poliedro([j + (t - j) * a + np.array(p) * k for a in (0.12, 0.85) for p in ((0.0, 0.0, -0.05), (0.02, 0.0, -0.035), (-0.02, 0.0, -0.035))])
    _pe_p(F, tornozelo, frente_pe, lado, k)


def _braco_p(F, ombro, cotovelo, pulso, fd, pn, lado, fem=False, curl=0.25, rng=None, polegar=0.6):
    k = 0.86 if fem else 1.0
    o = np.array(ombro, float)
    c = np.array(cotovelo, float)
    p = np.array(pulso, float)
    # deltoide: capa facetada sobre a cabeça do úmero
    u = nz(c - o)
    fr = _frente(u, (0, 0, -1))
    cap = _secao(o + u * 0.02, u, fr, 0.062 * k, 0.062 * k, 0.0, 8, 0.0)
    cap += _secao(o + u * 0.11, u, fr, 0.05 * k, 0.052 * k, 0.004, 8, 0.0)
    cap += [o + np.array([lado * 0.03, 0.045, 0.0]) * k]
    F.poliedro(cap)
    _membro_p(F, o, c, [(0.08, 0.052 * k, 0.05 * k, 0.0), (0.4, 0.046 * k, 0.052 * k, 0.006), (0.7, 0.042 * k, 0.046 * k, 0.004),
                        (0.95, 0.036 * k, 0.036 * k, 0.0), (1.0, 0.036 * k, 0.034 * k, 0.0)], dica=(0, 0, -1), rng=rng)
    _membro_p(F, c, p, [(0.0, 0.04 * k, 0.036 * k, 0.0), (0.22, 0.044 * k, 0.038 * k, 0.003), (0.6, 0.032 * k, 0.026 * k, 0.0),
                        (1.0, 0.026 * k, 0.017 * k, 0.0)], dica=pn, rng=rng)
    _mao_p(F, p, fd, pn, lado, curl, k, polegar)


def cristalino(variante):
    """Cristalino adulto em anatomia planar (a: homem, mão espalmada contra o
    casulo; b: mulher, braços cruzados, cabeça baixa). Pés em y = 0,
    frente -Z."""
    rng = np.random.default_rng(910 + ord(variante))
    fem = variante == "b"
    M = Montagem(escala_ao=0.06)
    F = M.f("corpo")
    L = M.f("luz")
    C = M.f("cristal")
    _tronco_p(F, rng, fem)
    if not fem:
        _perna_p(F, (0.09, 0.93, 0.0), (0.098, 0.51, -0.012), (0.104, 0.085, 0.02), (0.12, 0, -1), 1, rng=rng)
        _perna_p(F, (-0.09, 0.93, 0.0), (-0.112, 0.515, -0.05), (-0.135, 0.085, 0.02), (-0.25, 0, -1), -1, rng=rng)
        # braço direito erguido, palma espalmada à frente
        _braco_p(F, (0.19, 1.455, 0.0), (0.285, 1.6, -0.17), (0.265, 1.82, -0.26), (0.0, 1.0, -0.25), (0.0, -0.15, -1.0), 1, curl=0.06, rng=rng, polegar=0.15)
        _braco_p(F, (-0.19, 1.455, 0.0), (-0.235, 1.17, 0.03), (-0.25, 0.92, -0.035), (-0.05, -1.0, -0.15), (1.0, 0.0, 0.1), -1, curl=0.4, rng=rng)
        cab_c = np.array([0.0, 1.71, -0.012])
        cab_R = rot_euler(x=6, y=-12)
        F.poliedro(_secao(np.array([0, 1.5, 0.012]), np.array([0, 1.0, 0]), np.array([0, 0, -1.0]), 0.064, 0.058, 0.0, 8) +
                   [cab_c + cab_R @ np.array(p) for p in ((0.045, -0.06, 0.02), (-0.045, -0.06, 0.02), (0.04, -0.07, -0.03), (-0.04, -0.07, -0.03), (0.0, -0.085, -0.045), (0.0, -0.06, 0.05))])
    else:
        _perna_p(F, (0.085, 0.86, 0.0), (0.06, 0.48, -0.03), (0.07, 0.08, 0.02), (0.1, 0, -1), 1, fem=True, rng=rng)
        _perna_p(F, (-0.085, 0.86, 0.0), (-0.072, 0.48, -0.025), (-0.09, 0.08, 0.025), (-0.15, 0, -1), -1, fem=True, rng=rng)
        _braco_p(F, (0.165, 1.385, 0.0), (0.155, 1.16, -0.1), (-0.06, 1.25, -0.17), (-1.0, 0.25, 0.1), (0.1, -0.2, 1.0), 1, fem=True, curl=0.45, rng=rng)
        _braco_p(F, (-0.165, 1.385, 0.0), (-0.16, 1.14, -0.12), (0.07, 1.21, -0.19), (1.0, 0.3, 0.15), (-0.1, -0.2, 1.0), -1, fem=True, curl=0.45, rng=rng)
        cab_c = np.array([0.0, 1.615, -0.04])
        cab_R = rot_euler(x=-20, y=8)
        F.poliedro(_secao(np.array([0, 1.43, 0.012]), np.array([0, 1.0, 0]), np.array([0, 0, -1.0]), 0.056, 0.052, 0.0, 8) +
                   [cab_c + cab_R @ np.array(p) * 0.94 for p in ((0.042, -0.06, 0.02), (-0.042, -0.06, 0.02), (0.036, -0.07, -0.03), (-0.036, -0.07, -0.03), (0.0, -0.085, -0.045), (0.0, -0.06, 0.05))])
    _cabeca_p(F, L, cab_c, cab_R, fem)
    # cabelo: crista de lascas cristalinas
    n = 17 if not fem else 26
    for i in range(n):
        t = i / (n - 1)
        a = (t - 0.5) * (2.6 if not fem else 3.6)
        local = np.array([math.sin(a) * 0.066, 0.1 - abs(math.sin(a)) * 0.035 + rng.uniform(-0.008, 0.008), 0.02 + math.cos(a) * 0.04 + rng.uniform(0, 0.03)])
        if fem:
            d_local = nz((math.sin(a) * 0.5, rng.uniform(-0.9, -0.3), 1.0))
            comp = rng.uniform(0.16, 0.32)
        else:
            d_local = nz((math.sin(a) * 0.5, rng.uniform(0.5, 1.1), 0.9))
            comp = rng.uniform(0.07, 0.15) * (1.2 - abs(t - 0.5))
        p = cab_R @ local + cab_c
        d = cab_R @ d_local
        C.poliedro(colocar(pts_lamina(comp, 0.015, 0.006), p, d, eixo_x=cab_R @ np.array([1.0, 0, 0])))
    # cristais nos ombros (marca do povo), brotando para cima e para trás
    yo = 1.39 if fem else 1.47
    for s in (-1, 1):
        for k in range(3):
            p = np.array([s * (0.1 + k * 0.035), yo + 0.035 - k * 0.012, 0.04 + k * 0.012])
            d = nz((s * (0.35 + 0.2 * k), 1.0, 0.45))
            hh = rng.uniform(0.07, 0.12)
            C.poliedro(colocar(pts_cristal(rng, 5, hh * 0.17, hh, hh * 0.35, base=-0.03), p, d, rng.uniform(0, 360)))
    return M.malhas("prisao_cristalino_" + variante)


# =============================================================================
#  CHEFE — O ARQUITETO (mente ancestral de cristal)
#  Origem = centro do tórax. Cabeça em (0, 8.6, -0.4). Frente = -Z.
# =============================================================================
def arquiteto():
    out = {}
    rng = np.random.default_rng(1000)
    # ---------------- tórax heroico + armação
    M = Montagem(escala_ao=1.2)
    C, G, L = M.f("cristal"), M.f("geo"), M.f("luz")
    peito = []
    for (y, w, d, zf) in ((-2.6, 2.4, 1.7, 0.3), (0.5, 4.6, 2.4, 0.0), (3.4, 6.2, 2.7, -0.1), (5.2, 5.2, 2.2, 0.2), (6.4, 2.4, 1.6, 0.3)):
        for x in (-1, 1):
            peito += [(x * w, y, -d + zf), (x * w * 0.92, y, d + zf), (x * w * 0.5, y, -d - 0.7 + zf)]
    peito += [(0, 2.0, -3.6), (0, 4.2, -3.1)]
    C.poliedro(peito)
    # costas: placas em escada
    for i in range(4):
        y = 0.2 + i * 1.5
        w = 4.8 - abs(i - 1.5) * 0.9
        C.poliedro([(x * w * f, y + dy, 2.5 + dz) for x in (-1, 1) for (dy, dz, f) in ((0, 0, 1), (1.3, 0, 0.95), (0.6, 0.8, 0.7))])
    # abdômen: vértebras flutuantes
    for i in range(4):
        y = -3.4 - i * 1.25
        w = 2.1 - i * 0.35
        C.poliedro([(x * w, y + dy, z * w * 0.7) for x in (-1, 1) for z in (-1, 1) for dy in (0, -0.85)] + [(0, y - 0.4, -w * 0.95)])
    # armação: gola, moldura hexagonal do núcleo, costelas e cinto
    varrer(G, perfil_ret(0.35, 0.45, 0.12), 2.2, 0, TAU, 24, y=6.5, pedacos_vazios=(18,))
    for k in range(6):
        a0 = TAU * k / 6
        a1 = TAU * (k + 1) / 6
        p0 = np.array([math.cos(a0) * 2.35, 2.2 + math.sin(a0) * 2.35, -3.25])
        p1 = np.array([math.cos(a1) * 2.35, 2.2 + math.sin(a1) * 2.35, -3.25])
        d = nz(p1 - p0)
        nrm = nz(np.cross(d, (0, 0, 1)))
        G.poliedro([p + nrm * a + np.array([0, 0, b]) for p in (p0, p1) for a in (-0.28, 0.28) for b in (-0.4, 0.5)])
        L.poliedro([p + nrm * -0.3 + np.array([0, 0, b]) for p in (p0 * 0.98 + p1 * 0.02, p0 * 0.02 + p1 * 0.98) for b in (-0.42, -0.3)] +
                   [p + nrm * -0.38 + np.array([0, 0, b]) for p in (p0 * 0.9 + p1 * 0.1, p0 * 0.1 + p1 * 0.9) for b in (-0.42, -0.3)])
    for s in (-1, 1):
        for i in range(3):
            y = 0.6 + i * 1.5
            G.poliedro([(s * x, y + dy, z) for x in (3.8 - i * 0.1, 5.4 + i * 0.25) for dy in (0, 0.55) for z in (-2.6, 1.8)])
            L.poliedro([(s * x, y + 0.2 + dy, -2.75) for x in (4.0, 5.2 + i * 0.25) for dy in (0, 0.12)] + [(s * x, y + 0.2 + dy, -2.6) for x in (4.0, 5.2 + i * 0.25) for dy in (0, 0.12)])
    varrer(G, perfil_ret(0.3, 0.35, 0.1), 2.6, 0, TAU, 24, y=-2.4)
    out.update(M.malhas("arq_torso"))

    # ---------------- núcleo prismático (frente da mesa = -Z)
    M = Montagem(escala_ao=0.5)
    M.f("cristal").poliedro(rot(gema_brilhante(1.75, 0.42, 1.0, 0.55, 10), rot_euler(x=-90)))
    out.update(M.malhas("arq_nucleo"))

    # ---------------- cabeça: máscara impassível
    M = Montagem(escala_ao=0.5)
    C, G, L = M.f("cristal"), M.f("geo"), M.f("luz")
    rosto = []
    for (y, w, zf, zb) in ((2.0, 1.05, -1.0, 1.2), (1.2, 1.45, -1.25, 1.4), (0.3, 1.5, -1.45, 1.35), (-0.6, 1.25, -1.35, 1.1), (-1.4, 0.8, -1.2, 0.7), (-2.0, 0.32, -1.05, 0.3)):
        for x in (-1, 1):
            rosto += [(x * w, y, zf + 0.35), (x * w * 0.78, y, zb), (x * w * 0.45, y, zf)]
    rosto += [(0, 2.35, -0.6), (0, -2.15, -0.95)]
    C.poliedro(rosto)
    # cenho (arcos supraorbitais), nariz em quilha, maçãs
    for s in (-1, 1):
        C.poliedro([(s * 0.12, 0.62, -1.62), (s * 1.3, 0.7, -1.32), (s * 1.25, 0.95, -1.2), (s * 0.15, 0.92, -1.5), (s * 0.7, 0.82, -1.72), (s * 0.7, 0.55, -1.58)])
        C.poliedro([(s * 0.5, -0.25, -1.62), (s * 1.3, -0.1, -1.35), (s * 1.1, -0.75, -1.3), (s * 0.55, -0.6, -1.55), (s * 0.9, -0.35, -1.66)])
    C.poliedro([(0, 0.6, -1.62), (0, -0.55, -1.98), (0.2, -0.6, -1.7), (-0.2, -0.6, -1.7), (0.1, 0.4, -1.55), (-0.1, 0.4, -1.55)])
    # boca: fenda fina e queixo
    L.poliedro([(x, -1.05 + dy, -1.5 + dz) for x in (-0.4, 0.4) for dy in (-0.02, 0.02) for dz in (0, 0.04)])
    # coroa/tiara de metal e espigões
    varrer(G, perfil_ret(0.12, 0.2, 0.05), 1.5, math.radians(200), math.radians(340), 10, y=1.9)
    for k in range(7):
        a = math.radians(200 + 140 * k / 6)
        p = np.array([math.cos(a) * 1.4, 2.0, math.sin(a) * 1.4])
        hh = 1.4 + (2.4 if k == 3 else 0.9 * (1 - abs(k - 3) / 3))
        d = nz((math.cos(a) * 0.35, 1.0, math.sin(a) * 0.25 + 0.15))
        C.poliedro(colocar(pts_cristal(rng, 6, 0.16, hh, 0.4, base=-0.2), p, d))
    # placas de metal laterais (sobre as têmporas e a nuca)
    for s in (-1, 1):
        G.poliedro([(s * x, y, z) for x in (1.45, 1.7) for (y, z) in ((1.6, -0.8), (1.6, 1.0), (-0.6, 0.9), (-0.2, -0.6))])
    G.poliedro([(x, y, z) for x in (-1.0, 1.0) for (y, z) in ((1.8, 1.25), (-1.0, 1.1), (0.4, 1.6))])
    out.update(M.malhas("arq_cabeca"))
    for s, nome in ((1, "d"), (-1, "e")):
        M = Montagem()
        M.f("luz").poliedro([(s * x, y, z) for (x, y, z) in ((0.0, 0.0, 0.0), (0.62, 0.1, 0.12), (-0.18, -0.06, 0.06), (0.5, -0.04, 0.16), (0.2, 0.08, -0.05), (0.2, -0.08, 0.0))])
        out.update(M.malhas("arq_olho_" + nome))

    # ---------------- halo (mandala) atrás da cabeça — plano XY
    M = Montagem(escala_ao=0.5)
    G, C, L = M.f("geo"), M.f("cristal"), M.f("luz")
    Rxy = rot_euler(x=90)
    F_aux = Facetas()
    varrer(F_aux, perfil_ret(0.18, 0.12, 0.04), 4.2, 0, TAU, 36, pedacos_vazios=tuple(range(0, 36, 6)))
    varrer(F_aux, perfil_losango(0.1, 0.2), 5.0, 0, TAU, 36)
    for (V, N, B) in ((F_aux.V, F_aux.N, F_aux.B),):
        pass
    G.V += [Rxy @ v for v in F_aux.V]
    G.N += [Rxy @ n for n in F_aux.N]
    G.B += F_aux.B
    G.cascos += [((nn @ Rxy.T), dd, Rxy @ c, r) for (nn, dd, c, r) in F_aux.cascos]
    for k in range(12):
        a = TAU * k / 12
        u = np.array([math.cos(a), math.sin(a), 0])
        hh = 2.8 if k % 3 == 0 else 1.7
        C.poliedro(colocar(pts_lamina(hh, 0.22, 0.08), u * 5.1, u, eixo_x=np.cross(u, (0, 0, 1))))
    F_aux = Facetas()
    varrer(F_aux, perfil_ret(0.06, 0.05), 3.9, 0, TAU, 36)
    L.V += [Rxy @ v for v in F_aux.V]
    L.N += [Rxy @ n for n in F_aux.N]
    L.B += F_aux.B
    out.update(M.malhas("arq_halo"))

    # ---------------- ombros, braços e lâminas (lado d = +X; pivô no ombro)
    for s, nome in ((1, "d"), (-1, "e")):
        M = Montagem(escala_ao=0.8)
        C, G, L = M.f("cristal"), M.f("geo"), M.f("luz")
        # ombreira: placas flutuantes em leque
        for i in range(4):
            a = math.radians(-20 + i * 28)
            u = np.array([s * math.cos(a), math.sin(a), 0])
            pts = [u * r + np.array([0, 0, z]) + np.array([0, 0.0, 0]) for r in (0.6, 2.6 - i * 0.25) for z in (-1.7, 1.5)]
            pts += [u * 1.9 + np.array([0, 0.5, 0]) * 0 + nz(np.cross(u, (0, 0, 1))) * 0.35 * s + np.array([0, 0, z]) for z in (-1.4, 1.2)]
            C.poliedro(pts)
        C.poliedro(gema_esferica(1.15) + np.array([0, -0.3, 0]))
        G.poliedro(pts_caixa((0.5, 1.0, 1.0), 0.25) + np.array([s * 0.4, -1.1, 0]))
        # braço superior (prisma flutuante)
        C.poliedro(colocar(pts_bipiramide(rng, 6, 0.8, 1.6, 1.6, cinta=2.4), (s * 0.9, -3.4, 0), (s * 0.3, -1, 0)))
        varrer_l = Facetas()
        out.update(M.malhas("arq_ombro_" + nome))
        # antebraço com leque de lâminas (pivô no cotovelo)
        M = Montagem(escala_ao=0.8)
        C, G, L = M.f("cristal"), M.f("geo"), M.f("luz")
        C.poliedro(gema_esferica(0.75))
        C.poliedro(colocar(pts_bipiramide(rng, 6, 0.7, 1.4, 1.4, cinta=1.8), (s * 0.2, -2.3, -0.3), (s * 0.1, -1, -0.15)))
        varrer_ring = Facetas()
        prof = perfil_ret(0.12, 0.25, 0.05)
        for i in range(16):
            t0, t1 = TAU * i / 16, TAU * (i + 1) / 16
            pts = []
            for t in (t0, t1):
                for (dr, dy) in prof:
                    pts.append(((0.85 + dr) * math.cos(t) + s * 0.25, -3.6 + dy, (0.85 + dr) * math.sin(t) - 0.35))
            G.poliedro(pts)
        for k in range(5):
            a = math.radians(-36 + 18 * k)
            d = nz((s * math.sin(a) * 0.55, -1.0, -0.35 - 0.15 * math.cos(a)))
            comp = 7.5 - abs(k - 2) * 1.1
            C.poliedro(colocar(pts_lamina(comp, 0.42, 0.12, base_larg=0.5, curva=0.05 * s), np.array([s * 0.25, -4.0, -0.35]) + d * 0.2, d, eixo_x=(1, 0, 0)))
        L.poliedro([(s * 0.25 + 0.95 * math.cos(TAU * i / 8), -3.6 + dy, -0.35 + 0.95 * math.sin(TAU * i / 8)) for i in range(8) for dy in (-0.06, 0.06)])
        out.update(M.malhas("arq_antebraco_" + nome))

    # ---------------- anéis orbitais (plano XZ do pivô) e gema dos anéis
    for i, Rr in enumerate((9.0, 11.5, 14.0)):
        M = Montagem(escala_ao=0.6)
        G, L, C = M.f("geo"), M.f("luz"), M.f("cristal")
        n = 48 + i * 12
        vazios = tuple(range(0, n, n // 6))
        varrer(G, perfil_ret(0.45, 0.32, 0.12), Rr, 0, TAU, n, pedacos_vazios=vazios)
        varrer(G, perfil_losango(0.25, 0.6), Rr + 0.75, 0, TAU, n, pedacos_vazios=tuple(range(n // 12, n, n // 6)))
        varrer(L, perfil_ret(0.08, 0.1), Rr - 0.5, 0, TAU, n, pedacos_vazios=vazios)
        for k in range(6):
            a = TAU * (k + 0.5) / 6 + 0.26
            if k == 0:
                continue
            p = np.array([math.cos(a) * Rr, 0, math.sin(a) * Rr])
            C.poliedro(colocar(pts_bipiramide(rng, 6, 0.42, 0.9, 0.9, cinta=0.4), p, (math.cos(a), 0, math.sin(a))))
        out.update(M.malhas("arq_anel%d" % i))
    M = Montagem(escala_ao=0.4)
    M.f("cristal").poliedro(gema_esferica(1.0, 1.0))
    M.f("geo").poliedro([(x, y, z) for (x, y, z) in [(math.cos(TAU * k / 8) * 1.15, dy, math.sin(TAU * k / 8) * 1.15) for k in range(8) for dy in (-0.25, 0.25)]] + [(0, 0, 0)])
    out.update(M.malhas("arq_gema"))

    # ---------------- espigão inferior (fragmentos flutuantes)
    M = Montagem(escala_ao=0.8)
    C = M.f("cristal")
    y = 0.0
    for i in range(6):
        h = 2.6 - i * 0.25
        w = 1.9 - i * 0.28
        C.poliedro(colocar(pts_bipiramide(rng, 6, w, h * 0.5, h * 0.7, cinta=h * 0.3), (rng.uniform(-0.2, 0.2), y - h * 0.5, rng.uniform(-0.2, 0.2)), nz((rng.uniform(-0.1, 0.1), 1, rng.uniform(-0.1, 0.1)))))
        y -= h + 0.4
    out.update(M.malhas("arq_cauda"))
    return out


# =============================================================================
#  CHEFE — HIDRA DE CRISTAL (corpo-geodo, três pescoços, três cabeças)
# =============================================================================
def hidra():
    out = {}
    rng = np.random.default_rng(1100)
    # corpo: casca de geodo (rocha) aberta na frente
    m = Modelo(["rocha"])
    R = "rocha"
    m.elipsoide(R, (0, 0, 0.5), (6.2, 5.4, 6.6))
    m.elipsoide(R, (0, 0, 0.5), (5.1, 4.3, 5.5), k=0.3, op=SUBTRAIR)
    m.esfera(R, (0, -0.3, -6.6), 4.2, k=0.5, op=SUBTRAIR)
    m.ruido(R, (0, 0, 0), 0.45, 0.5, oitavas=5, semente=41, cristas=0.6, estratos=0.15, freq_estratos=2.5)
    r = malhar_sdf(m, (-7.4, -6.6, -7.0), (7.4, 6.6, 8.2), 0.1, {R: 26000})
    M = Montagem(escala_ao=1.0)
    M.sdf[R] = facetar(r[R], 6500, 22.0)
    C = M.f("cristal")
    # forro de ametista: cristais apontando para dentro
    for d in fibonacci(70, 0.7):
        p = d * np.array([4.9, 4.1, 5.3]) + np.array([0, 0, 0.5])
        if d[2] < -0.62 and abs(d[1]) < 0.75:
            continue  # boca do geodo
        hh = rng.uniform(1.0, 2.0)
        dd = nz(-d + rng.normal(size=3) * 0.2)
        C.poliedro(colocar(pts_cristal(rng, 6, hh * 0.18, hh, hh * 0.35, base=-0.4), p, dd, rng.uniform(0, 360)))
    # espigões externos nas costas e no topo
    for k in range(9):
        a = rng.uniform(0, TAU)
        d = nz((math.cos(a) * 0.8, rng.uniform(0.2, 1.0), 0.6 + math.sin(a) * 0.4))
        p = d * np.array([5.8, 5.0, 6.2]) + np.array([0, 0, 0.5])
        hh = rng.uniform(3.0, 6.0)
        C.poliedro(colocar(pts_cristal(rng, 6, hh * 0.14, hh, hh * 0.3, base=-1.0), p - d * 0.6, d, rng.uniform(0, 360)))
    # couraça: placas hexagonais lapidadas (chanfro em ponta de diamante)
    for d in fibonacci(46, 0.31):
        if d[2] < -0.45 and abs(d[1]) < 0.8:
            continue
        p = d * np.array([6.0, 5.2, 6.4]) + np.array([0, 0, 0.5])
        rr = rng.uniform(1.1, 1.7)
        pl = []
        for i in range(6):
            a = TAU * i / 6
            pl += [(rr * math.cos(a), -0.25, rr * math.sin(a)), (rr * 0.82 * math.cos(a), 0.18, rr * 0.82 * math.sin(a))]
        pl += [(0, 0.42, 0)]
        C.poliedro(colocar(np.array(pl), p, d, rng.uniform(0, 60)))
    out.update(M.malhas("hidra_corpo"))
    # coração (núcleo)
    M = Montagem(escala_ao=0.5)
    M.f("cristal").poliedro(rot(gema_brilhante(2.0, 0.45, 1.1, 0.5, 9), rot_euler(x=-90)))
    out.update(M.malhas("hidra_coracao"))
    # vértebra do pescoço (eixo +Y, comprimento 2.2)
    M = Montagem(escala_ao=0.4)
    C, G, L = M.f("cristal"), M.f("geo"), M.f("luz")
    C.poliedro(colocar(pts_bipiramide(rng, 6, 0.95, 0.65, 0.65, cinta=1.0, giro=0.0), (0, 1.1, 0)))
    C.poliedro(colocar(pts_lamina(1.6, 0.35, 0.12), (0, 1.3, 0.55), nz((0, 0.5, 1.0)), eixo_x=(1, 0, 0)))
    for s in (-1, 1):
        C.poliedro(colocar(pts_lamina(0.8, 0.2, 0.08), (s * 0.7, 1.2, 0.2), nz((s, 0.3, 0.4)), eixo_x=(0, 1, 0)))
        C.poliedro(colocar(pts_lamina(0.55, 0.14, 0.06), (s * 0.55, 0.7, 0.55), nz((s, -0.2, 0.8)), eixo_x=(0, 1, 0)))
        C.poliedro(colocar(pts_bipiramide(rng, 4, 0.18, 0.4, 0.3, cinta=0.1), (s * 0.95, 1.1, -0.1)))
    prof = perfil_ret(0.14, 0.16, 0.05)
    varrer(G, prof, 0.98, 0, TAU, 16, y=0.15, pedacos_vazios=(4, 12))
    varrer(L, perfil_ret(0.04, 0.05), 1.12, 0, TAU, 16, y=0.15, pedacos_vazios=(0, 1, 2, 3, 4, 8, 9, 10, 11, 12))
    out.update(M.malhas("hidra_vertebra"))
    # cabeça de dragão cristalino (focinho -Z, nuca em z = +1.6)
    M = Montagem(escala_ao=0.6)
    C, L = M.f("cristal"), M.f("luz")
    cranio = []
    for (z, w, yt, yb) in ((1.4, 1.1, 1.0, -0.4), (0.2, 1.35, 1.15, -0.35), (-1.0, 1.0, 0.8, -0.2), (-2.3, 0.62, 0.45, -0.1), (-3.2, 0.3, 0.25, -0.05)):
        for x in (-1, 1):
            cranio += [(x * w, yt, z), (x * w * 1.05, yb, z), (x * w * 0.55, yt + 0.25, z)]
    cranio += [(0, 0.1, -3.55)]
    C.poliedro(cranio)
    for s in (-1, 1):
        # arcadas e chifres para trás
        C.poliedro([(s * 0.3, 1.25, -0.9), (s * 1.3, 1.1, -0.5), (s * 1.2, 1.55, 0.3), (s * 0.4, 1.45, -0.2), (s * 0.9, 1.4, -1.0)])
        for k in range(3):
            d = nz((s * (0.4 + 0.2 * k), 0.55 - 0.2 * k, 1.0))
            hh = 2.6 - k * 0.6
            C.poliedro(colocar(pts_cristal(rng, 6, hh * 0.12, hh, hh * 0.35, base=-0.2), (s * (0.6 + 0.25 * k), 1.2 - 0.3 * k, 0.6 + 0.2 * k), d))
        L.poliedro([(s * 0.75, 0.95, -1.15), (s * 1.12, 0.92, -0.62), (s * 0.8, 0.78, -1.1), (s * 1.08, 0.8, -0.7), (s * 0.95, 0.88, -0.9)])
        for k in range(4):
            z = -0.9 - k * 0.6
            C.poliedro(colocar(pts_cristal(rng, 4, 0.08, 0.5 - k * 0.06, 0.2, base=0), (s * (0.85 - k * 0.12), -0.3, z), (0, -1, 0)))
    for k in range(4):
        C.poliedro(colocar(pts_lamina(1.2 - k * 0.2, 0.18, 0.06), (0, 1.35, -0.5 + k * 0.6), nz((0, 1.0, 0.5)), eixo_x=(1, 0, 0)))
    # escamas lapidadas sobrepostas no crânio e no focinho (densidade de facetas)
    for k in range(9):
        z = 1.2 - k * 0.48
        t = k / 8.0
        for s in (-1, 1):
            for j in range(2):
                x = s * (0.28 + j * 0.42) * (1.0 - 0.6 * t)
                y = (1.08 - 0.55 * t) - j * 0.22
                d = nz((s * (0.15 + 0.5 * j), 0.35, 1.0))
                C.poliedro(colocar(pts_lamina(0.55 - 0.25 * t, 0.2 - 0.08 * t, 0.05), (x, y, z), d, eixo_x=(s * 0.2, 1.0, 0.0)))
    # coroa de espinhos na nuca
    for k in range(5):
        a = (k - 2) * 0.32
        d = nz((math.sin(a), 0.75, 1.0))
        hh = 1.6 - abs(k - 2) * 0.3
        C.poliedro(colocar(pts_cristal(rng, 5, hh * 0.1, hh, hh * 0.4, base=-0.1), (math.sin(a) * 0.7, 1.3, 1.1), d))
    # dentes superiores
    for s in (-1, 1):
        for k in range(5):
            z = -0.7 - k * 0.55
            C.poliedro(colocar(pts_cristal(rng, 4, 0.07, 0.42 - k * 0.05, 0.22, base=0), (s * (0.8 - k * 0.12), -0.12, z), (0, -1, 0)))
    out.update(M.malhas("hidra_cabeca"))
    # mandíbula (pivô na articulação, z = +0.8, y = -0.3)
    M = Montagem(escala_ao=0.5)
    C = M.f("cristal")
    mand = []
    for (z, w, yt, yb) in ((0.4, 1.0, 0.0, -0.7), (-1.0, 0.85, 0.0, -0.55), (-2.4, 0.5, 0.0, -0.35), (-3.3, 0.25, 0.0, -0.2)):
        for x in (-1, 1):
            mand += [(x * w, yt, z), (x * w * 0.9, yb, z)]
    C.poliedro(mand)
    for s in (-1, 1):
        for k in range(5):
            z = -0.6 - k * 0.58
            C.poliedro(colocar(pts_cristal(rng, 4, 0.08, 0.48 - k * 0.05, 0.2, base=0), (s * (0.75 - k * 0.11), -0.02, z), (0, 1, 0)))
    out.update(M.malhas("hidra_mandibula"))
    return out


# =============================================================================
#  PORTAL ANTIGO PARA A GALÁXIA X (fundo da Cidadela) — plano XY, frente -Z
#  R = 60 (no jogo é ampliado). A luz da borda interna ("luz") nasce apagada.
# =============================================================================
def fort_portal():
    rng = np.random.default_rng(740)
    M = Montagem(escala_ao=4.0)
    G, C, L = M.f("geo"), M.f("cristal"), M.f("luz")
    Rx = rot_euler(x=90)
    A = Facetas()
    n = 48
    varrer(A, perfil_ret(4.2, 3.4, 1.2), 60.0, 0, TAU, n, pedacos_vazios=tuple(range(0, n, 4)))
    varrer(A, perfil_losango(2.0, 5.0), 66.5, 0, TAU, n, pedacos_vazios=tuple(range(2, n, 4)))
    varrer(A, perfil_ret(1.0, 5.2, 0.4), 55.0, 0, TAU, n * 2, pedacos_vazios=tuple(range(0, n * 2, 8)))
    # contrafortes radiais com glifos em degrau
    for k in range(12):
        a = TAU * k / 12
        u = np.array([math.cos(a), 0, math.sin(a)])
        tg = np.array([-math.sin(a), 0, math.cos(a)])
        for j, (r0, r1, w) in enumerate(((62.0, 74.0, 3.2), (74.5, 80.0, 2.2), (80.5, 83.5 + (6 if k % 3 == 0 else 0), 1.2))):
            A.poliedro([u * r + tg * s * w * (1 - 0.25 * (r - r0) / (r1 - r0)) + np.array([0, y, 0]) for r in (r0, r1) for s in (-1, 1) for y in (-2.6 + j * 0.5, 2.6 - j * 0.5)])
    G.V += [Rx @ v for v in A.V]
    G.N += [Rx @ nn for nn in A.N]
    G.B += A.B
    G.cascos += [((nn @ Rx.T), dd, Rx @ c, r) for (nn, dd, c, r) in A.cascos]
    B = Facetas()
    varrer(B, perfil_ret(0.6, 0.8), 54.0, 0, TAU, n * 2)
    L.V += [Rx @ v for v in B.V]
    L.N += [Rx @ nn for nn in B.N]
    L.B += B.B
    # pedras-chave de cristal e espigões de cristal entre os contrafortes
    for k in range(12):
        a = TAU * (k + 0.5) / 12
        u = np.array([math.cos(a), math.sin(a), 0])
        C.poliedro(colocar(pts_bipiramide(rng, 6, 3.2, 6.0, 6.0, cinta=3.0), u * 66.0, u))
        if k % 2 == 0:
            hh = rng.uniform(16, 26)
            C.poliedro(colocar(pts_cristal(rng, 6, hh * 0.1, hh, hh * 0.3, base=-2.0), u * 70.0, u))
    return M.malhas("fort_portal")


# =============================================================================
#  VIGIA — olho-sigilo de cristal dos Imperadores Supremos (Fenda Prismática)
#  Plano XY, olhando para -Z, ~44 m de largura. A íris/pupila é outro nó
#  (gira para seguir o jogador).
# =============================================================================
def vigia():
    rng = np.random.default_rng(750)
    out = {}
    M = Montagem(escala_ao=2.0)
    G, C, L = M.f("geo"), M.f("cristal"), M.f("luz")
    # pálpebras: dois arcos que se encontram em quinas vivas (amêndoa)
    for s in (1, -1):
        cy = -s * 14.0
        R = math.hypot(22.0, cy)
        a0 = math.atan2(-cy, -22.0)
        a1 = math.atan2(-cy, 22.0)
        if s < 0:
            a0, a1 = a0, a1
        n = 18
        for i in range(n):
            t0 = a0 + (a1 - a0) * i / n
            t1 = a0 + (a1 - a0) * (i + 1) / n
            if s > 0:
                t0, t1 = -t0 + math.pi, -t1 + math.pi
            pts = []
            for t in (t0, t1):
                ctr = np.array([R * math.cos(t), cy + R * math.sin(t), 0.0])
                rad = nz(ctr - np.array([0, cy, 0]))
                for (dr, dz) in ((-0.8, -1.2), (1.6, -0.6), (1.6, 0.8), (-0.8, 1.0)):
                    pts.append(ctr + rad * dr + np.array([0, 0, dz]))
            G.poliedro(pts)
            if i % 2 == 1:
                ctr = np.array([R * math.cos((t0 + t1) / 2), cy + R * math.sin((t0 + t1) / 2), 0.0])
                rad = nz(ctr - np.array([0, cy, 0]))
                hh = rng.uniform(6.0, 11.0) * (1.0 - abs(i - n / 2) / n)
                C.poliedro(colocar(pts_cristal(rng, 4, hh * 0.09, hh, hh * 0.3, base=-1.0), ctr + rad * 1.5, rad + np.array([0, 0, 0.35])))
        # filete de luz na borda interna
        for i in range(0, 18, 1):
            t0 = a0 + (a1 - a0) * i / 18
            t1 = a0 + (a1 - a0) * (i + 1) / 18
            if s > 0:
                t0, t1 = -t0 + math.pi, -t1 + math.pi
            pts = []
            for t in (t0, t1):
                ctr = np.array([R * math.cos(t), cy + R * math.sin(t), 0.0])
                rad = nz(ctr - np.array([0, cy, 0]))
                for (dr, dz) in ((-1.0, -1.0), (-0.75, -1.0), (-1.0, -0.6), (-0.75, -0.6)):
                    pts.append(ctr + rad * dr + np.array([0, 0, dz]))
            L.poliedro(pts)
    # quinas: espigões horizontais
    for s in (-1, 1):
        C.poliedro(colocar(pts_cristal(rng, 4, 1.2, 12.0, 4.0, base=-1.0), (s * 21.0, 0, 0), (s, 0, 0)))
    # anéis de sigilo atrás
    Rx = rot_euler(x=90)
    A = Facetas()
    varrer(A, perfil_ret(0.5, 0.4), 15.0, 0, TAU, 40, y=2.5, pedacos_vazios=tuple(range(0, 40, 5)))
    varrer(A, perfil_losango(0.4, 0.8), 18.5, 0, TAU, 40, y=3.0, pedacos_vazios=tuple(range(2, 40, 5)))
    for k in range(8):
        a = TAU * k / 8
        u = np.array([math.cos(a), 0, math.sin(a)])
        A.poliedro([u * r + np.array([-u[2], 0, u[0]]) * w + np.array([0, 2.8 + dy, 0]) for (r, w) in ((19.5, 0.8), (24.0, 0.2)) for dy in (-0.3, 0.3)] +
                   [u * 19.5 - np.array([-u[2], 0, u[0]]) * 0.8 + np.array([0, 2.8 + dy, 0]) for dy in (-0.3, 0.3)])
    G.V += [Rx @ v for v in A.V]
    G.N += [Rx @ nn for nn in A.N]
    G.B += A.B
    G.cascos += [((nn @ Rx.T), dd, Rx @ c, r) for (nn, dd, c, r) in A.cascos]
    out.update(M.malhas("vigia_moldura"))
    # íris: coroa de facetas triangulares + pupila em fenda
    M = Montagem(escala_ao=1.0)
    C, L = M.f("cristal"), M.f("luz")
    for k in range(16):
        a0 = TAU * k / 16
        a1 = TAU * (k + 1) / 16
        am = (a0 + a1) / 2
        pts = [(math.cos(a0) * 4.0, math.sin(a0) * 4.0, -0.6), (math.cos(a1) * 4.0, math.sin(a1) * 4.0, -0.6),
               (math.cos(a0) * 10.5, math.sin(a0) * 10.5, 0.2), (math.cos(a1) * 10.5, math.sin(a1) * 10.5, 0.2),
               (math.cos(am) * 7.5, math.sin(am) * 7.5, -1.6 - (k % 2) * 0.6)]
        C.poliedro(pts)
    L.poliedro([(0, 6.5, -0.8), (0, -6.5, -0.8), (1.5, 0, -1.4), (-1.5, 0, -1.4), (0, 0, -2.2), (0, 0, 0.5)])
    out.update(M.malhas("vigia_iris"))
    return out


# =============================================================================
#  GUERRA INTERGALÁCTICA — silhuetas das naves (reserva, se o módulo das
#  naves da TEG / Armada Suprema não existir) e destroços cristalizados.
#  Frente = -Z. Medidas reais (m).
# =============================================================================
def _casco_secoes(F, secoes, off=(0, 0, 0)):
    """Casco por seções [(z, meia_larg, y_cima, y_baixo, quilha)] em pedaços
    convexos (cada par de seções vira um poliedro de quinas vivas)."""
    off = np.array(off, float)
    for i in range(len(secoes) - 1):
        pts = []
        for (z, w, yc, yb, q) in (secoes[i], secoes[i + 1]):
            pts += [(-w, yc * 0.7, z), (w, yc * 0.7, z), (-w * 0.55, yc, z), (w * 0.55, yc, z), (-w * 0.8, yb, z), (w * 0.8, yb, z), (0, yb - q, z)]
        F.poliedro(np.array(pts, float) + off)


def _placas(F, rng, centro, meia, n, esp=0.12):
    """Painéis chanfrados sobrepostos (greebles) numa caixa: densidade de detalhe."""
    centro = np.array(centro, float)
    meia = np.array(meia, float)
    for k in range(n):
        c = centro + rng.uniform(-1, 1, 3) * meia
        m = np.array([rng.uniform(0.2, 0.6), esp, rng.uniform(0.4, 1.4)]) * meia.max() * 0.25
        F.poliedro(pts_caixa(m, min(m) * 0.35) + c)


def naves_guerra():
    out = {}
    rng = np.random.default_rng(1200)
    # --- TEG: fragata aliada (~70 m), casco claro, motores azuis
    M = Montagem(escala_ao=3.0)
    G, L = M.f("casco"), M.f("luz")
    _casco_secoes(G, [(-36, 0.6, 1.0, -0.5, 0.2), (-24, 4.0, 3.5, -2.5, 1.0), (-4, 6.5, 5.0, -4.0, 1.5), (14, 6.0, 4.6, -3.8, 1.2), (30, 4.6, 3.6, -3.0, 0.6)])
    # ponte de comando
    G.poliedro([(x, y, z) for x in (-2.5, 2.5) for (y, z) in ((5.0, 0.0), (5.0, 16.0), (10.5, 8.0), (10.5, 15.0))])
    L.poliedro([(x, y, z) for x in (-2.0, 2.0) for (y, z) in ((9.6, 7.3), (10.2, 8.3), (9.6, 7.0))] + [(0, 9.9, 7.0)])
    nacele = [(-8, 1.2, 1.4, -1.4, 0.0), (0, 2.4, 2.4, -2.4, 0.0), (30, 2.4, 2.4, -2.4, 0.0), (35, 2.0, 2.0, -2.0, 0.0)]
    for s in (-1, 1):
        _casco_secoes(G, nacele, off=(s * 9.5, -1.0, 0))
        G.poliedro([(s * x, y, z) for x in (5.0, 8.0) for y in (-0.4, 0.4) for z in (2.0, 18.0)])
        L.poliedro([(s * 9.5 + 1.6 * math.cos(a), -1.0 + 1.6 * math.sin(a), z) for a in np.linspace(0, TAU, 8, endpoint=False) for z in (35.1, 35.6)])
        G.poliedro([(s * x, y, z) for (x, y, z) in ((3.0, 3.0, 18.0), (3.0, 3.0, 28.0), (13.0, 9.0, 30.0), (12.0, 9.0, 26.0), (3.0, 2.0, 22.0))])
        # torres de canhão
        for k in range(3):
            z = -16 + k * 9
            G.poliedro(pts_caixa((0.9, 0.5, 1.2), 0.3) + np.array([s * 3.2, 3.9, z]))
            G.poliedro(pts_caixa((0.12, 0.12, 1.8), 0.04) + np.array([s * 3.2, 4.3, z - 2.0]))
    _placas(G, rng, (0, 4.2, 0), (4.0, 0.3, 18.0), 26, 0.4)
    L.poliedro([(0.9 * math.cos(a) * 3, 0.9 * math.sin(a) * 2.2, z) for a in np.linspace(0, TAU, 8, endpoint=False) for z in (30.1, 30.6)])
    out.update(M.malhas("guerra_teg_fragata"))
    # --- TEG: caça (~9 m), asas enflechadas para a frente
    M = Montagem(escala_ao=0.6)
    G, L = M.f("casco"), M.f("luz")
    _casco_secoes(G, [(-4.5, 0.1, 0.2, -0.1, 0.0), (-2.0, 0.6, 0.7, -0.4, 0.1), (1.5, 0.9, 0.8, -0.5, 0.1), (4.0, 0.7, 0.6, -0.4, 0.0)])
    for s in (-1, 1):
        G.poliedro([(s * x, y, z) for (x, y, z) in ((0.6, 0.05, 2.5), (0.6, -0.05, 2.5), (4.4, 0.0, -0.8), (4.6, 0.05, 0.2), (0.6, 0.0, 0.0))])
        L.poliedro([(s * 0.5 + 0.25 * math.cos(a), 0.25 * math.sin(a), z) for a in np.linspace(0, TAU, 6, endpoint=False) for z in (4.0, 4.3)])
    L.poliedro([(x, y, z) for x in (-0.3, 0.3) for (y, z) in ((0.72, -1.6), (0.8, -0.6), (0.6, -2.0))])
    out.update(M.malhas("guerra_teg_caca"))
    # --- ARMADA SUPREMA: cruzador (~140 m), punhal escuro com espinhos de cristal rubro
    M = Montagem(escala_ao=6.0)
    G, C, L = M.f("geo"), M.f("cristal"), M.f("luz")
    _casco_secoes(G, [(-72, 0.5, 0.6, -0.5, 0.0), (-40, 9.0, 4.0, -3.0, 2.0), (0, 18.0, 7.0, -5.0, 4.0), (40, 22.0, 6.0, -5.0, 3.0), (66, 14.0, 4.0, -3.0, 1.0)])
    for s in (-1, 1):
        G.poliedro([(s * x, y, z) for (x, y, z) in ((16.0, 2.0, 10.0), (16.0, -2.0, 10.0), (34.0, 0.0, 48.0), (30.0, 1.5, 60.0), (20.0, -1.5, 60.0))])
        for k in range(4):
            z = -20 + k * 18
            hh = rng.uniform(10, 18)
            C.poliedro(colocar(pts_cristal(rng, 6, hh * 0.12, hh, hh * 0.3, base=-2.0), (s * (6 + k * 3.0), 5.0, z), nz((s * 0.5, 1.0, 0.4))))
        for k in range(6):
            z = -30 + k * 14
            w = 9.0 + (z + 40) * 0.2
            L.poliedro([(s * (w * 0.75 + dx), -1.5 + dy, z + dz) for dx in (0, 0.3) for dy in (0, 0.6) for dz in (0, 6.0)])
    C.poliedro(colocar(pts_cristal(rng, 6, 3.0, 26.0, 8.0, base=-2.0), (0, 6.0, 10.0), nz((0, 1.0, 0.6))))
    L.poliedro([(x, y, z) for x in (-8, 8) for y in (-3, 3) for z in (66.1, 67.0)])
    out.update(M.malhas("guerra_armada_cruzador"))
    # --- ARMADA SUPREMA: caça (~11 m), garra em meia-lua
    M = Montagem(escala_ao=0.6)
    G, C, L = M.f("geo"), M.f("cristal"), M.f("luz")
    _casco_secoes(G, [(-3.0, 0.3, 0.4, -0.3, 0.0), (0.0, 1.2, 0.8, -0.6, 0.2), (2.5, 1.0, 0.6, -0.5, 0.0)])
    for s in (-1, 1):
        G.poliedro([(s * x, y, z) for (x, y, z) in ((1.0, 0.2, -0.5), (1.0, -0.2, 1.5), (5.5, 0.0, 0.5), (5.0, 0.1, -3.5), (3.5, -0.1, -1.0))])
        C.poliedro(colocar(pts_cristal(rng, 4, 0.3, 2.6, 0.8, base=-0.2), (s * 5.0, 0.0, -2.0), nz((s * 0.2, 0, -1.0))))
    L.poliedro([(x, y, z) for x in (-0.6, 0.6) for y in (-0.25, 0.25) for z in (2.5, 2.8)])
    L.poliedro([(x, 0.5, z) for x in (-0.25, 0.25) for z in (-1.8, -0.6)] + [(0, 0.75, -1.2)])
    out.update(M.malhas("guerra_armada_caca"))
    # --- destroços cristalizados (casco partido coberto de cristais), ~14 m
    for v in range(2):
        rng = np.random.default_rng(1300 + v)
        M = Montagem(escala_ao=2.0)
        G, C = M.f("geo"), M.f("cristal")
        for k in range(5):
            c = rng.uniform(-3.5, 3.5, 3) * np.array([1.0, 0.5, 1.6])
            meia = rng.uniform(1.0, 3.2, 3) * np.array([1.0, 0.5, 1.4])
            R = rot_euler(rng.uniform(-30, 30), rng.uniform(0, 360), rng.uniform(-30, 30))
            pts = pts_caixa(meia, min(meia) * 0.3) + rng.uniform(-0.3, 0.3, (24, 3))
            G.poliedro(rot(pts, R, c))
        aglomerado(C, rng, n=8, raio_base=2.5, h=6.0, abertura=0.8, pos=(0, 1.0, 0), esbelto=(0.08, 0.14))
        for k in range(6):
            d = nz(rng.normal(size=3))
            hh = rng.uniform(1.5, 3.5)
            C.poliedro(colocar(pts_cristal(rng, 6, hh * 0.14, hh, hh * 0.3, base=-0.5), d * 2.5, d, rng.uniform(0, 360)))
        out.update(M.malhas("destroco_v%d" % v))
    return out


# =============================================================================
PECAS = {
    "cenario_cristais": cenario_cristais,
    "cenario_pedras": cenario_pedras,
    "cenario_ilhas": cenario_ilhas,
    "cenario_paredes": cenario_paredes,
    "fort_torre": fort_torre,
    "fort_arco": fort_arco,
    "fort_anel": fort_anel,
    "fort_bloco": fort_bloco,
    "fort_portal": fort_portal,
    "vigia": vigia,
    "guerra": naves_guerra,
    "prisma": inimigo_prisma,
    "eco": inimigo_eco,
    "guardiao": inimigo_guardiao,
    "fragmento": inimigo_fragmento,
    "lanca": inimigo_lanca,
    "cristal": inimigo_cristal,
    "prisao": prisao,
    "cristalinos": lambda: {**cristalino("a"), **cristalino("b")},
    "arquiteto": arquiteto,
    "hidra": hidra,
}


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
        if so and nome not in so:
            malhas = _ler_cache(nome)
        if malhas is None:
            t1 = time.time()
            print(nome)
            malhas = fn()
            _salvar_cache(nome, malhas)
            print("  %.1fs" % (time.time() - t1))
        tot = 0
        for no in sorted(malhas):
            tot += len(malhas[no].faces)
        print("  == %s: %d triângulos em %d malhas" % (nome, tot, len(malhas)))
        todas.update(malhas)
    sdf.exportar(todas, saida)
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

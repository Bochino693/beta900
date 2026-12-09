"""
GALÁXIA X — kit de superfície dura por MALHA DIRETA (Ato III, "supremos").

Em vez de esculpir um campo de distância e malhar, as peças mecânicas do
Ato III são construídas face a face:
  * sólidos convexos definidos por PLANOS (blocos com as 12 arestas
    chanfradas a 45°, cunhas, prismas com cortes) — scipy HalfspaceIntersection;
  * cascas convexas de pontos (lâminas, penas, gemas);
  * extrusões de polígonos quaisquer (côncavos inclusive) com bisel plano;
  * revoluções FACETADAS (n lados) de perfis: anéis, flanges, cornetas,
    campânulas com borda recortada e interior escalonado;
  * lofts de anéis poligonais, tubos, hastes, parafusos sextavados;
  * chapas assentadas sobre superfícies (placa sobre placa: o vão entre
    chapas vizinhas mostra o miolo escuro = sulco de painel de verdade) e
    grelhas de ventilação com moldura, fundo rebaixado e aletas.
Toda face é plana e toda quina é viva (normal por face).

Cores de vértice (lidas pelos shaders "casco" e "metal_nobre"):
  R = oclusão ambiente, amostrada no campo de distância exato dos sólidos
      convexos do modelo inteiro (planos; numba, grade de baldes);
  G = "convexidade" por face: 0,5 face lisa, 0,9 bisel/chanfro (pega luz e
      desgaste nas quinas), 0,3 fundo de recesso;
  B = 0 (liga o uso de R e G), A = 255.
Campos de energia ("bary") levam as coordenadas baricêntricas em RGB: o
shader de campo facetado acende as arestas.

O .glb é gravado por um escritor próprio (índices de 16 bits quando cabem,
cores em 8 bits), nós "<modelo>_<peça>__<campo>" com transformação identidade.
"""
import json
import math
import struct

import numpy as np

try:
    import numba
except ImportError:      # pragma: no cover
    numba = None

TAG_CONV = {"b": 0.5, "q": 0.9, "r": 0.3, "l": 0.62}
TAG_AO = {"b": 1.0, "q": 1.0, "r": 0.55, "l": 1.0}
SEM_SOMBRA = ("luz", "nucleo", "campo", "garganta", "vidro")
BRILHO_FACETADO = ("luz", "nucleo", "garganta")


def unit(v):
    v = np.asarray(v, float)
    n = np.linalg.norm(v)
    return v / n if n > 1e-12 else v


def base(x, y):
    """Rotação (colunas = eixos locais) com X ao longo de x e Y o mais perto de y."""
    x = unit(x)
    y = np.asarray(y, float)
    y = y - x * x.dot(y)
    if np.linalg.norm(y) < 1e-9:
        y = np.array([0.0, 1.0, 0.0]) if abs(x[1]) < 0.9 else np.array([1.0, 0.0, 0.0])
        y = y - x * x.dot(y)
    y = unit(y)
    z = np.cross(x, y)
    return np.stack([x, y, z], axis=1)


def base_y(eixo, ref=(1, 0, 0)):
    """Rotação com Y local ao longo de eixo."""
    y = unit(eixo)
    ref = np.asarray(ref, float)
    if abs(y.dot(unit(ref))) > 0.95:
        ref = np.array([0.0, 0.0, 1.0]) if abs(y[2]) < 0.9 else np.array([1.0, 0.0, 0.0])
    x = unit(ref - y * y.dot(ref))
    z = np.cross(x, y)
    return np.stack([x, y, z], axis=1)


def rot(x=0.0, y=0.0, z=0.0):
    """Rotação de Euler em graus (ordem X, depois Y, depois Z, como em sdf.rot_euler)."""
    ax, ay, az = (math.radians(a) for a in (x, y, z))
    Rx = np.array([[1, 0, 0], [0, math.cos(ax), -math.sin(ax)], [0, math.sin(ax), math.cos(ax)]])
    Ry = np.array([[math.cos(ay), 0, math.sin(ay)], [0, 1, 0], [-math.sin(ay), 0, math.cos(ay)]])
    Rz = np.array([[math.cos(az), -math.sin(az), 0], [math.sin(az), math.cos(az), 0], [0, 0, 1]])
    return Rz @ Ry @ Rx


EIXO_Z = rot(x=90)    # Y local -> +Z do mundo (peças de revolução deitadas para a frente/trás)
EIXO_X = rot(z=-90)   # Y local -> +X


# -----------------------------------------------------------------------------
#  Geometria 2D
# -----------------------------------------------------------------------------
def area2d(P):
    P = np.asarray(P, float)
    x, y = P[:, 0], P[:, 1]
    return 0.5 * float(np.sum(x * np.roll(y, -1) - np.roll(x, -1) * y))


def ccw(P):
    P = np.asarray(P, float)
    return P if area2d(P) > 0 else P[::-1].copy()


def recuar(P, d):
    """Desloca para DENTRO um polígono CCW (mitra limitada)."""
    P = np.asarray(P, float)
    n = len(P)
    out = np.zeros_like(P)
    for i in range(n):
        a, b, c = P[i - 1], P[i], P[(i + 1) % n]
        e1 = unit(b - a)
        e2 = unit(c - b)
        n1 = np.array([-e1[1], e1[0]])
        n2 = np.array([-e2[1], e2[0]])
        den = 1.0 + n1.dot(n2)
        if den < 0.15:
            den = 0.15
        off = (n1 + n2) / den * d
        ln = np.linalg.norm(off)
        if ln > 4.0 * abs(d):
            off *= 4.0 * abs(d) / ln
        out[i] = b + off
    return out


def _ponto_no_tri(p, a, b, c):
    d1 = (p[0] - b[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (p[1] - b[1])
    d2 = (p[0] - c[0]) * (b[1] - c[1]) - (b[0] - c[0]) * (p[1] - c[1])
    d3 = (p[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (p[1] - a[1])
    neg = (d1 < -1e-12) or (d2 < -1e-12) or (d3 < -1e-12)
    pos = (d1 > 1e-12) or (d2 > 1e-12) or (d3 > 1e-12)
    return not (neg and pos)


def orelhas(P):
    """Triangulação por recorte de orelhas de um polígono simples CCW. Devolve [(i, j, k)]."""
    P = np.asarray(P, float)
    idx = list(range(len(P)))
    tris = []
    guarda = 0
    while len(idx) > 3 and guarda < 10000:
        guarda += 1
        achou = False
        m = len(idx)
        for t in range(m):
            i0, i1, i2 = idx[t - 1], idx[t], idx[(t + 1) % m]
            a, b, c = P[i0], P[i1], P[i2]
            cr = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
            if cr <= 1e-12:
                continue
            ok = True
            for j in idx:
                if j in (i0, i1, i2):
                    continue
                if _ponto_no_tri(P[j], a, b, c):
                    ok = False
                    break
            if ok:
                tris.append((i0, i1, i2))
                idx.pop(t)
                achou = True
                break
        if not achou:
            # polígono degenerado: leque no que sobrou
            for t in range(1, len(idx) - 1):
                tris.append((idx[0], idx[t], idx[t + 1]))
            return tris
    if len(idx) == 3:
        tris.append(tuple(idx))
    return tris


def convexo2d(P):
    P = np.asarray(P, float)
    n = len(P)
    s = 0
    for i in range(n):
        a, b, c = P[i - 1], P[i], P[(i + 1) % n]
        cr = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
        if abs(cr) < 1e-12:
            continue
        sg = 1 if cr > 0 else -1
        if s == 0:
            s = sg
        elif sg != s:
            return False
    return True


# -----------------------------------------------------------------------------
#  O kit
# -----------------------------------------------------------------------------
class Kit:
    """Acumula blocos de faces por campo (material) e os sólidos convexos
    (planos) que fazem sombra na oclusão."""

    def __init__(self):
        self.blocos = {}
        self.solidos = []          # (planos (k,4) n·x - d, bmin, bmax, campo)
        self._pilha = [np.eye(4)]

    # --- transformações -------------------------------------------------------
    def entrar(self, c=(0, 0, 0), R=None):
        M = np.eye(4)
        if R is not None:
            M[:3, :3] = np.asarray(R, float)
        M[:3, 3] = np.asarray(c, float)
        self._pilha.append(self._pilha[-1] @ M)
        return self

    def sair(self):
        self._pilha.pop()
        return self

    def _xf(self, P):
        M = self._pilha[-1]
        P = np.asarray(P, float).reshape(-1, 3)
        return P @ M[:3, :3].T + M[:3, 3]

    def _xplanos(self, N, D):
        M = self._pilha[-1]
        R = M[:3, :3]
        N2 = N @ R.T
        D2 = D + N2 @ M[:3, 3]
        return N2, D2

    def marca(self):
        return ({k: len(v) for k, v in self.blocos.items()}, len(self.solidos))

    # --- registro --------------------------------------------------------------
    def _bloco(self, campo, V, T, G, tags, bary=False, ja_mundo=False):
        V = np.asarray(V, float)
        if not ja_mundo:
            V = self._xf(V)
        T = np.asarray(T, np.int64).reshape(-1, 3)
        G = np.asarray(G, np.int64)
        self.blocos.setdefault(campo, []).append([V, T, G, list(tags), bary])

    def _solido(self, campo, N, D, pts, ja_mundo=False):
        N = np.asarray(N, float)
        D = np.asarray(D, float)
        pts = np.asarray(pts, float)
        if not ja_mundo:
            N, D = self._xplanos(N, D)
            pts = self._xf(pts)
        self.solidos.append((np.hstack([N, D[:, None]]), pts.min(0), pts.max(0), campo))

    def _solido_pontos(self, campo, P, ja_mundo=False):
        """Sólido de oclusão = casca convexa dos pontos."""
        from scipy.spatial import ConvexHull
        P = np.asarray(P, float)
        if not ja_mundo:
            P = self._xf(P)
        try:
            h = ConvexHull(P)
        except Exception:
            return
        eq = h.equations
        self.solidos.append((np.hstack([eq[:, :3], -eq[:, 3:4]]), P.min(0), P.max(0), campo))

    # --- sólidos convexos -----------------------------------------------------
    def convexo(self, campo, planos, tags=None, sombra=True):
        """Sólido convexo = interseção dos semiespaços n·x <= d (coordenadas
        locais). planos: [(n, d)]. tags: uma por plano ('b' face, 'q' bisel)."""
        from scipy.spatial import HalfspaceIntersection, ConvexHull
        from scipy.optimize import linprog
        N = np.array([unit(n) for n, _ in planos])
        D = np.array([float(d) / np.linalg.norm(n) for n, d in planos])
        if tags is None:
            tags = ["b"] * len(planos)
        # centro de Chebyshev (ponto interior robusto)
        A = np.hstack([N, np.ones((len(N), 1))])
        res = linprog(np.array([0, 0, 0, -1.0]), A_ub=A, b_ub=D, bounds=[(None, None)] * 3 + [(0, None)],
                      method="highs")
        if not res.success or res.x[3] < 1e-6:
            return self
        c = res.x[:3]
        hi = HalfspaceIntersection(np.hstack([N, -D[:, None]]), c)
        P = hi.intersections
        P = np.unique(np.round(P, 7), axis=0)
        if len(P) < 4:
            return self
        h = ConvexHull(P)
        S = h.simplices.copy()
        en = h.equations[:, :3]
        # orientação: normal do triângulo para fora
        tn = np.cross(P[S[:, 1]] - P[S[:, 0]], P[S[:, 2]] - P[S[:, 0]])
        inv = (tn * en).sum(1) < 0
        S[inv] = S[inv][:, ::-1]
        # cada triângulo pertence ao plano de entrada mais parecido
        dist = np.abs(P[S].mean(1) @ N.T - D[None, :])     # (m, k)
        sim = en @ N.T                                      # (m, k)
        custo = dist + (1.0 - sim) * 10.0
        G = np.argmin(custo, axis=1)
        usados, G = np.unique(G, return_inverse=True)
        self._bloco(campo, P, S, G, [tags[u] for u in usados])
        if sombra:
            self._solido(campo, N, D, P)
        return self

    def casca(self, campo, pts, tag="b", sombra=True, tag_fn=None):
        """Casca convexa de pontos (coordenadas locais): lâminas, penas, gemas."""
        from scipy.spatial import ConvexHull
        P = np.asarray(pts, float)
        try:
            h = ConvexHull(P)
        except Exception:
            return self
        S = h.simplices.copy()
        eq = h.equations
        tn = np.cross(P[S[:, 1]] - P[S[:, 0]], P[S[:, 2]] - P[S[:, 0]])
        inv = (tn * eq[:, :3]).sum(1) < 0
        S[inv] = S[inv][:, ::-1]
        esc = max(np.ptp(P, axis=0).max(), 1e-6)
        chave = np.round(np.hstack([eq[:, :3] * 2000.0, eq[:, 3:4] / esc * 2000.0])).astype(np.int64)
        _, G = np.unique(chave, axis=0, return_inverse=True)
        G = G.reshape(-1)
        ng = G.max() + 1
        if tag_fn is not None:
            gn = np.zeros((ng, 3))
            np.add.at(gn, G, eq[:, :3])
            tags = [tag_fn(unit(n)) for n in gn]
        else:
            tags = [tag] * ng
        self._bloco(campo, P, S, G, tags)
        if sombra:
            self._solido(campo, eq[:, :3], -eq[:, 3], P)
        return self

    def bloco(self, campo, c, meia, ch=0.0, R=None, cortes=(), tag_corte="b", ch_sel=(True, True, True), sombra=True):
        """Caixa com as arestas chanfradas a 45° (ch) e cortes planos extras
        [(normal, ponto)] em coordenadas locais. ch_sel: chanfrar as arestas
        paralelas a (Z, Y, X)."""
        h = np.asarray(meia, float)
        pl, tg = [], []
        for e in range(3):
            for s in (1.0, -1.0):
                n = np.zeros(3)
                n[e] = s
                pl.append((n, h[e]))
                tg.append("b")
        if ch > 0:
            for (a, b_), usar in zip(((0, 1), (0, 2), (1, 2)), ch_sel):
                if not usar:
                    continue
                cc = min(ch, h[a] * 0.95, h[b_] * 0.95)
                for sa in (1.0, -1.0):
                    for sb in (1.0, -1.0):
                        n = np.zeros(3)
                        n[a] = sa
                        n[b_] = sb
                        pl.append((n, h[a] + h[b_] - cc))
                        tg.append("q")
        for (n, q) in cortes:
            n = unit(n)
            pl.append((n, float(n.dot(np.asarray(q, float)))))
            tg.append(tag_corte)
        self.entrar(c, R)
        self.convexo(campo, pl, tg, sombra=sombra)
        self.sair()
        return self

    def prisma(self, campo, pts, y0, y1, ch=0.0, c=(0, 0, 0), R=None, cortes=(), ch_v=0.0, tag_corte="b", sombra=True):
        """Prisma de polígono CONVEXO (pts no plano XZ local) entre y0 e y1,
        bordas das tampas chanfradas (ch), arestas verticais chanfradas (ch_v)."""
        P = np.asarray(pts, float)
        # CCW no plano (x, z) visto de cima (+Y): área com sinal em (x, -z)
        if area2d(np.stack([P[:, 0], -P[:, 1]], 1)) < 0:
            P = P[::-1].copy()
        n = len(P)
        pl, tg = [], []
        lados = []
        for i in range(n):
            a, b_ = P[i], P[(i + 1) % n]
            d = b_ - a
            nn = unit(np.array([-d[1], 0.0, d[0]]))   # para fora (regra da mão direita com +Y)
            if nn.dot(np.array([a[0], 0, a[1]]) - np.array([P[:, 0].mean(), 0, P[:, 1].mean()])) < 0:
                nn = -nn
            dd = float(nn.dot([a[0], 0.0, a[1]]))
            lados.append((nn, dd))
            pl.append((nn, dd))
            tg.append("b")
        pl += [((0, 1, 0), y1), ((0, -1, 0), -y0)]
        tg += ["b", "b"]
        if ch > 0:
            for (nn, dd) in lados:
                pl.append(((nn + np.array([0, 1.0, 0])) / math.sqrt(2), (dd + y1 - ch) / math.sqrt(2)))
                pl.append(((nn + np.array([0, -1.0, 0])) / math.sqrt(2), (dd - y0 - ch) / math.sqrt(2)))
                tg += ["q", "q"]
        if ch_v > 0:
            for i in range(n):
                a, b_, c2 = P[i - 1], P[i], P[(i + 1) % n]
                pa = b_ + unit(a - b_) * ch_v
                pc = b_ + unit(c2 - b_) * ch_v
                d = pc - pa
                nn = unit(np.array([-d[1], 0.0, d[0]]))
                if nn.dot(np.array([b_[0] - P[:, 0].mean(), 0, b_[1] - P[:, 1].mean()])) < 0:
                    nn = -nn
                pl.append((nn, float(nn.dot([pa[0], 0, pa[1]]))))
                tg.append("q")
        for (nn, q) in cortes:
            nn = unit(nn)
            pl.append((nn, float(nn.dot(np.asarray(q, float)))))
            tg.append(tag_corte)
        self.entrar(c, R)
        self.convexo(campo, pl, tg, sombra=sombra)
        self.sair()
        return self

    def lamina(self, campo, a, b, larg, esp, eixo_larg, ombro=0.0, chata=0.0, sombra=True):
        """Lâmina facetada de a até a ponta b: seção hexagonal achatada (gume
        nas laterais, cumeeira no meio). ombro: fração do comprimento onde a
        lâmina é mais larga (0 = na base). chata: meia-largura da ponta."""
        a = np.asarray(a, float)
        b = np.asarray(b, float)
        d = unit(b - a)
        u = unit(np.asarray(eixo_larg, float) - d * d.dot(eixo_larg))
        n = np.cross(d, u)
        L = np.linalg.norm(b - a)

        def secao(p, w, e):
            return [p + u * w, p - u * w, p + u * w * 0.45 + n * e, p - u * w * 0.45 + n * e,
                    p + u * w * 0.45 - n * e, p - u * w * 0.45 - n * e]
        pts = secao(a, larg * 0.5 * (0.75 if ombro > 0 else 1.0), esp * 0.5)
        if ombro > 0:
            pts += secao(a + d * L * ombro, larg * 0.5, esp * 0.5)
        if chata > 0:
            pts += [b + u * chata, b - u * chata]
        else:
            pts += [b]
        return self.casca(campo, pts, sombra=sombra)

    def pena(self, campo, contorno, esp, o, u, v, cume=0.55, sombra=True):
        """Pena/placa-lâmina: contorno CONVEXO 2D (coordenadas u, v a partir
        de o) com espessura esp; as bordas afinam em gume e o meio tem uma
        cumeeira ao longo do maior eixo (faces planas em diamante)."""
        o = np.asarray(o, float)
        u = unit(u)
        v = unit(np.asarray(v, float) - u * u.dot(v))
        n = np.cross(u, v)
        C = np.asarray(contorno, float)
        cen = C.mean(0)
        pts = []
        for p in C:
            q = o + u * p[0] + v * p[1]
            pts.append(q + n * esp * 0.12)
            pts.append(q - n * esp * 0.12)
        # cumeeira: o contorno encolhido, mais alto
        for p in C:
            pp = cen + (p - cen) * cume
            q = o + u * pp[0] + v * pp[1]
            pts.append(q + n * esp * 0.5)
            pts.append(q - n * esp * 0.5)
        return self.casca(campo, pts, sombra=sombra, tag_fn=lambda nn: "b")

    def gema(self, campo, c, r, alt, eixo=(0, 0, -1), n=8, fase=0.0, sombra=False):
        """Gema lapidada (mesa, coroa, cintura, pavilhão até a culaça) com a
        mesa virada para eixo."""
        R = base_y(eixo)
        perfil = [(0.0, -alt * 0.62), (r, 0.0), (r, alt * 0.07), (r * 0.62, alt * 0.3), (0.0, alt * 0.3)]
        pts = []
        for k in range(n):
            a = fase + 2 * math.pi * k / n
            a2 = a + math.pi / n
            for (rr, y) in perfil:
                aa = a2 if y > alt * 0.2 else a
                pts.append((rr * math.cos(aa), y, rr * math.sin(aa)))
        self.entrar(c, R)
        self.casca(campo, pts, sombra=sombra)
        self.sair()
        return self

    # --- extrusão de polígono qualquer ----------------------------------------
    def extrusao(self, campo, pts, z0, z1, ch=0.0, c=(0, 0, 0), R=None, ch_base=None, tag_lado="b", sombra=True,
                 tampa_base=True):
        """Polígono (pode ser côncavo) no plano XY local, extrudado em Z de
        z0 a z1, com bisel de 45° (ch) na borda da tampa de cima e ch_base na
        de baixo (padrão = ch)."""
        P = ccw(pts)
        if ch_base is None:
            ch_base = ch
        aneis = []
        tags_aneis = []
        if ch_base > 0:
            aneis += [(recuar(P, ch_base), z0), (P, z0 + ch_base)]
            tags_aneis += ["q"]
        else:
            aneis += [(P, z0)]
        if ch > 0:
            aneis += [(P, z1 - ch), (recuar(P, ch), z1)]
            tags_aneis += [tag_lado, "q"]
        else:
            aneis += [(P, z1)]
            tags_aneis += [tag_lado]
        n = len(P)
        V = []
        for (Q, z) in aneis:
            for p in Q:
                V.append((p[0], p[1], z))
        V = np.array(V)
        T, G, tags = [], [], []
        g = 0
        for r in range(len(aneis) - 1):
            for i in range(n):
                j = (i + 1) % n
                a0, a1 = r * n + i, r * n + j
                b0, b1 = (r + 1) * n + i, (r + 1) * n + j
                T += [(a0, a1, b1), (a0, b1, b0)]
                G += [g, g]
                tags.append(tags_aneis[r])
                g += 1
        topo = (len(aneis) - 1) * n
        Qt = aneis[-1][0]
        for (i, j, k) in orelhas(Qt):
            T.append((topo + i, topo + j, topo + k))
            G.append(g)
        tags.append("b")
        g += 1
        if tampa_base:
            Qb = aneis[0][0]
            for (i, j, k) in orelhas(Qb):
                T.append((k, j, i))
                G.append(g)
            tags.append("b")
            g += 1
        self.entrar(c, R)
        self._bloco(campo, V, T, G, tags)
        if sombra:
            # oclusão: um prisma triangular por triângulo da tampa
            for (i, j, k) in orelhas(P):
                tri_ = [P[i], P[j], P[k]]
                pts3 = [(p[0], p[1], z0) for p in tri_] + [(p[0], p[1], z1) for p in tri_]
                self._solido_pontos(campo, pts3)
        self.sair()
        return self

    # --- revolução facetada ------------------------------------------------------
    def revolver(self, campo, perfil, n, c=(0, 0, 0), R=None, fase=0.0, tags=None, fechado=True, arco=None,
                 mod_raio=None, sombra=True, bary=False, ao_convexo=None):
        """Revolução facetada (n lados) do perfil [(r, y)] em volta do Y local.
        Perfil fechado percorrido no sentido anti-horário do plano (r, y)
        (faces para fora). tags: uma por aresta do perfil. arco=(a0, a1, m):
        só um setor (m subdivisões) com tampas nas pontas. mod_raio(k, j, r):
        altera o raio do vértice j do perfil no ângulo k (bordas recortadas)."""
        perfil = [(float(r), float(y)) for r, y in perfil]
        npf = len(perfil)
        nar = npf if fechado else npf - 1
        if tags is None:
            tags = ["b"] * nar
        if arco is None:
            angs = [fase + 2 * math.pi * k / n for k in range(n)]
            fech_ang = True
        else:
            a0, a1, m = arco
            angs = [a0 + (a1 - a0) * k / m for k in range(m + 1)]
            fech_ang = False
        na = len(angs)
        V = np.zeros((na, npf, 3))
        for k, a in enumerate(angs):
            for j, (r, y) in enumerate(perfil):
                rr = mod_raio(k, j, r) if mod_raio is not None else r
                yy = y
                if isinstance(rr, tuple):
                    rr, yy = rr
                V[k, j] = (rr * math.cos(a), yy, rr * math.sin(a))
        Vf = V.reshape(-1, 3)
        T, G, tg = [], [], []
        g = 0
        nset = na if fech_ang else na - 1
        for k in range(nset):
            k2 = (k + 1) % na
            for j in range(nar):
                j2 = (j + 1) % npf
                q = [k * npf + j, k * npf + j2, k2 * npf + j2, k2 * npf + j]
                # remove vértices repetidos (raio 0)
                qq = []
                for t in q:
                    if not qq or np.linalg.norm(Vf[t] - Vf[qq[-1]]) > 1e-9:
                        qq.append(t)
                if len(qq) > 1 and np.linalg.norm(Vf[qq[0]] - Vf[qq[-1]]) < 1e-9:
                    qq.pop()
                if len(qq) < 3:
                    continue
                for t in range(1, len(qq) - 1):
                    T.append((qq[0], qq[t], qq[t + 1]))
                    G.append(g)
                tg.append(tags[j])
                g += 1
        if not fech_ang and fechado:
            # tampas do setor: o perfil nos ângulos das pontas, virado para fora
            P2 = np.array(perfil)
            ordem = list(range(npf)) if area2d(P2) > 0 else list(range(npf))[::-1]
            tris = [(ordem[i], ordem[j], ordem[k]) for (i, j, k) in orelhas(P2[ordem])]
            for (kk, sg) in ((0, -1.0), (na - 1, 1.0)):
                a = angs[kk]
                fora = np.array([-math.sin(a), 0.0, math.cos(a)]) * sg
                for (i, j, k) in tris:
                    t3 = (kk * npf + i, kk * npf + j, kk * npf + k)
                    nn = np.cross(Vf[t3[1]] - Vf[t3[0]], Vf[t3[2]] - Vf[t3[0]])
                    if nn.dot(fora) < 0:
                        t3 = t3[::-1]
                    T.append(t3)
                    G.append(g)
                tg.append("b")
                g += 1
        self.entrar(c, R)
        self._bloco(campo, Vf, T, G, tg, bary=bary)
        if sombra:
            if ao_convexo is None:
                ao_convexo = fechado and convexo2d(np.array(perfil)) and mod_raio is None
            for k in range(nset):
                k2 = (k + 1) % na
                if ao_convexo:
                    self._solido_pontos(campo, np.vstack([V[k], V[k2]]))
                else:
                    for j in range(nar):
                        j2 = (j + 1) % npf
                        q = np.array([V[k, j], V[k, j2], V[k2, j2], V[k2, j]])
                        nn = np.cross(q[1] - q[0], q[3] - q[0])
                        if np.linalg.norm(nn) < 1e-9:
                            nn = np.cross(q[2] - q[1], q[3] - q[1])
                        if np.linalg.norm(nn) < 1e-9:
                            continue
                        nn = -unit(nn)
                        esp = max(0.02, 0.15 * np.linalg.norm(q[2] - q[0]))
                        self._solido_pontos(campo, np.vstack([q, q - nn * esp]))
        self.sair()
        return self

    def anel(self, campo, c, n, r_ext, r_int, meia, ch=0.0, R=None, fase=0.0, ch_int=0.0, sombra=True):
        """Anel facetado (n lados) de seção retangular chanfrada, eixo Y local."""
        ci = ch_int
        perfil = [(r_int + ci, -meia), (r_ext - ch, -meia), (r_ext, -meia + ch), (r_ext, meia - ch),
                  (r_ext - ch, meia), (r_int + ci, meia), (r_int, meia - ci), (r_int, -meia + ci)]
        tags = ["b", "q", "b", "q", "b", "q", "b", "q"]
        return self.revolver(campo, perfil, n, c=c, R=R, fase=fase, tags=tags, sombra=sombra, ao_convexo=False)

    def disco(self, campo, c, n, r, meia, ch=0.0, R=None, fase=0.0, sombra=True):
        """Prisma regular de n lados (raio do vértice r), tampas chanfradas."""
        perfil = [(0.0, -meia), (r - ch, -meia), (r, -meia + ch), (r, meia - ch), (r - ch, meia), (0.0, meia)]
        tags = ["b", "q", "b", "q", "b", "b"]
        return self.revolver(campo, perfil, n, c=c, R=R, fase=fase, tags=tags, sombra=sombra)

    def haste(self, campo, a, b, r, n=8, ch=0.0, fase=0.0, sombra=True):
        """Prisma de n lados de a até b (tubos, eixos, canos)."""
        a = np.asarray(a, float)
        b = np.asarray(b, float)
        L = np.linalg.norm(b - a)
        R = base_y(b - a)
        perfil = [(0.0, 0.0), (r - ch, 0.0), (r, ch), (r, L - ch), (r - ch, L), (0.0, L)]
        return self.revolver(campo, perfil, n, c=a, R=R, fase=fase, tags=["b", "q", "b", "q", "b", "b"], sombra=sombra)

    def tubo(self, campo, pts, r, n=8, colar=None, campo_colar=None):
        """Tubo facetado por uma poligonal, com colares nas juntas."""
        pts = [np.asarray(p, float) for p in pts]
        for i in range(len(pts) - 1):
            self.haste(campo, pts[i], pts[i + 1], r, n)
        if colar:
            for i in range(1, len(pts) - 1):
                d = unit(pts[i + 1] - pts[i - 1])
                self.haste(campo_colar or campo, pts[i] - d * colar, pts[i] + d * colar, r * 1.3, n, ch=r * 0.15)
        return self

    def loft(self, campo, aneis, tampas=(True, True), tags=None, sombra=True):
        """Faces entre anéis poligonais sucessivos (mesmo número de vértices),
        tampas nas pontas. tags: uma por segmento."""
        A = [np.asarray(a, float) for a in aneis]
        n = len(A[0])
        V = np.vstack(A)
        T, G, tg = [], [], []
        g = 0
        cen = V.mean(0)
        sinal = 1
        # orientação pelo primeiro segmento
        q0 = A[0][0]
        q1 = A[0][1]
        q2 = A[1][1]
        nn = np.cross(q1 - q0, q2 - q0)
        mid = (q0 + q1 + q2) / 3.0
        cs = A[0].mean(0) * 0.5 + A[1].mean(0) * 0.5
        if nn.dot(mid - cs) < 0:
            sinal = -1
        for s in range(len(A) - 1):
            for i in range(n):
                j = (i + 1) % n
                a0, a1, b0, b1 = s * n + i, s * n + j, (s + 1) * n + i, (s + 1) * n + j
                if sinal > 0:
                    T += [(a0, a1, b1), (a0, b1, b0)]
                else:
                    T += [(a0, b1, a1), (a0, b0, b1)]
                G += [g, g]
                tg.append(tags[s] if tags else "b")
                g += 1
        for (e, idx0) in ((0, 0), (1, (len(A) - 1) * n)):
            if not tampas[e]:
                continue
            for t in range(1, n - 1):
                tri_ = (idx0, idx0 + t, idx0 + t + 1)
                if (e == 0) == (sinal > 0):
                    tri_ = tri_[::-1]
                T.append(tri_)
                G.append(g)
            tg.append("b")
            g += 1
        self._bloco(campo, V, T, G, tg)
        if sombra:
            for s in range(len(A) - 1):
                self._solido_pontos(campo, np.vstack([A[s], A[s + 1]]))
        del cen
        return self

    # --- detalhe de superfície ------------------------------------------------
    def chapa(self, campo, o, u, v, pts, esp, ch=0.0, emb=0.0, sombra=True):
        """Chapa assentada na superfície: polígono (coordenadas u, v a partir
        de o), espessura esp para fora (u x v), bisel ch só na borda de cima,
        embutida emb para dentro."""
        u = unit(u)
        v = unit(np.asarray(v, float) - u * u.dot(v))
        nrm = np.cross(u, v)
        R = np.stack([u, v, nrm], axis=1)
        P = np.asarray(pts, float)
        if convexo2d(P):
            P3 = ccw(P)
            pl, tg = [], []
            nP = len(P3)
            for i in range(nP):
                a, b_ = P3[i], P3[(i + 1) % nP]
                d = b_ - a
                nn = np.array([d[1], -d[0], 0.0])
                nn = unit(nn)
                pl.append((nn, float(nn[:2].dot(a))))
                tg.append("b")
                if ch > 0:
                    pl.append(((nn + np.array([0, 0, 1.0])) / math.sqrt(2), (float(nn[:2].dot(a)) + esp - ch) / math.sqrt(2)))
                    tg.append("q")
            pl += [((0, 0, 1.0), esp), ((0, 0, -1.0), emb)]
            tg += ["b", "b"]
            self.entrar(o, R)
            self.convexo(campo, pl, tg, sombra=sombra)
            self.sair()
        else:
            self.extrusao(campo, P, -emb, esp, ch=ch, ch_base=0.0, c=o, R=R, sombra=sombra)
        return self

    def grelha(self, o, u, v, larg, alt, n, prof, moldura="casco", fundo="escuro", aleta="aco", esp_m=None,
               inclina=35.0):
        """Respiro com aletas: moldura chanfrada saliente, fundo escuro e n
        aletas inclinadas (retângulo larg x alt centrado em o, no plano u, v)."""
        o = np.asarray(o, float)
        u = unit(u)
        v = unit(np.asarray(v, float) - u * u.dot(v))
        nrm = np.cross(u, v)
        e = esp_m if esp_m is not None else min(larg, alt) * 0.12
        R = np.stack([u, nrm, np.cross(u, nrm)], axis=1)   # X = u, Y = normal, Z = -v
        hl, ha = larg * 0.5, alt * 0.5
        # moldura: quatro réguas
        for s in (-1, 1):
            self.bloco(moldura, o + v * s * (ha + e * 0.5) + nrm * prof * 0.5, (hl + e, prof * 0.5, e * 0.5),
                       ch=min(e, prof) * 0.45, R=R)
            self.bloco(moldura, o + u * s * (hl + e * 0.5) + nrm * prof * 0.5, (e * 0.5, prof * 0.5, ha),
                       ch=min(e, prof) * 0.45, R=R)
        # fundo
        self.bloco(fundo, o + nrm * prof * 0.05, (hl, prof * 0.08, ha), R=R)
        self.blocos[fundo][-1][3] = ["r"] * len(self.blocos[fundo][-1][3])
        # aletas
        passo = alt / n
        for i in range(n):
            pv = o + v * (-ha + passo * (i + 0.5)) + nrm * prof * 0.5
            Ra = R @ rot(x=inclina)
            self.bloco(aleta, pv, (hl, passo * 0.07, passo * 0.62), R=Ra)
        return self

    def parafusos(self, campo, pts, normal, r, h, n=6):
        """Cabeças sextavadas de parafuso."""
        R = base_y(normal)
        for p in pts:
            perfil = [(0.0, -h * 0.5), (r, -h * 0.5), (r, h * 0.5), (r * 0.72, h), (0.0, h)]
            self.revolver(campo, perfil, n, c=p, R=R, tags=["b", "b", "q", "b", "b"], sombra=False)
        return self

    def filete(self, campo, a, b, normal, w, h, ch=None):
        """Régua de a até b (filete de ouro, friso, veio de luz)."""
        a = np.asarray(a, float)
        b = np.asarray(b, float)
        d = b - a
        L = np.linalg.norm(d)
        R = base(d, normal)
        if ch is None:
            ch = min(w, h) * 0.3
        return self.bloco(campo, (a + b) * 0.5, (L * 0.5, h * 0.5, w * 0.5), ch=ch, R=R)

    def viga(self, campo, a, b, w, h, normal=(0, 1, 0), ch=0.0, cortes=()):
        a = np.asarray(a, float)
        b = np.asarray(b, float)
        d = b - a
        return self.bloco(campo, (a + b) * 0.5, (np.linalg.norm(d) * 0.5, h * 0.5, w * 0.5), ch=ch, R=base(d, normal),
                          cortes=cortes)

    def pistao(self, camisa, haste_c, a, b, r, n=8):
        """Pistão hidráulico: camisa, gaxeta, haste e olhais."""
        a = np.asarray(a, float)
        b = np.asarray(b, float)
        d = b - a
        mid = a + d * 0.55
        self.haste(camisa, a, mid, r, n, ch=r * 0.15)
        self.haste(camisa, mid - d * 0.035, mid + d * 0.02, r * 1.25, n, ch=r * 0.2)
        self.haste(haste_c, mid, b, r * 0.55, n)
        for p in (a, b):
            self.haste(camisa, p - unit(d) * r * 0.9, p + unit(d) * r * 0.9, r * 1.05, n, ch=r * 0.25)
        return self

    # --- simetria ----------------------------------------------------------------
    def espelhar(self, marca=None, eixo=0):
        """Duplica (espelhando o eixo dado) tudo o que foi feito depois da marca."""
        if marca is None:
            marca = ({}, 0)
        cont, ns = marca
        S = np.ones(3)
        S[eixo] = -1.0
        for campo, lista in list(self.blocos.items()):
            ini = cont.get(campo, 0)
            novos = []
            for (V, T, G, tags, bary) in lista[ini:]:
                novos.append([V * S, T[:, ::-1].copy(), G.copy(), list(tags), bary])
            lista += novos
        for (pl, bmin, bmax, campo) in list(self.solidos[ns:]):
            p2 = pl.copy()
            p2[:, eixo] = -p2[:, eixo]
            b0 = bmin * S
            b1 = bmax * S
            self.solidos.append((p2, np.minimum(b0, b1), np.maximum(b0, b1), campo))
        return self

    # --- montagem ------------------------------------------------------------------
    def malha(self, campo):
        """(V, F, N, tagsV, bary) do campo: vértices próprios por face plana."""
        Vs, Fs, Ns, Ts, Bs = [], [], [], [], []
        off = 0
        for (V, T, G, tags, bary) in self.blocos.get(campo, []):
            if len(T) == 0:
                continue
            tn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
            ar = np.linalg.norm(tn, axis=1)
            ok = ar > 1e-12
            T = T[ok]
            G = G[ok]
            tn = tn[ok]
            if len(T) == 0:
                continue
            ng = int(G.max()) + 1
            gn = np.zeros((ng, 3))
            np.add.at(gn, G, tn)
            gn /= np.maximum(np.linalg.norm(gn, axis=1, keepdims=True), 1e-20)
            tg = np.array([TAG_CONV.get(t, 0.5) for t in tags] + [0.5] * max(0, ng - len(tags)))
            if bary:
                v = V[T].reshape(-1, 3)
                nn = np.repeat(gn[G], 3, axis=0)
                f = np.arange(len(v)).reshape(-1, 3)
                b = np.tile(np.eye(3), (len(T), 1))
                Vs.append(v)
                Fs.append(f + off)
                Ns.append(nn)
                Ts.append(np.repeat(tg[G], 3))
                Bs.append(b)
                off += len(v)
                continue
            chave = G[:, None] * len(V) + T
            uniq, inv = np.unique(chave.reshape(-1), return_inverse=True)
            vid = uniq % len(V)
            gid = uniq // len(V)
            Vs.append(V[vid])
            Fs.append(inv.reshape(-1, 3) + off)
            Ns.append(gn[gid])
            Ts.append(tg[gid])
            Bs.append(None)
            off += len(vid)
        if not Vs:
            return None
        V = np.vstack(Vs)
        F = np.vstack(Fs)
        N = np.vstack(Ns)
        TG = np.concatenate(Ts)
        B = None
        if any(b is not None for b in Bs):
            B = np.vstack([b if b is not None else np.zeros((len(v), 3)) for b, v in zip(Bs, Vs)])
        return V, F, N, TG, B


# -----------------------------------------------------------------------------
#  Oclusão: campo de distância exato dos sólidos convexos (planos)
# -----------------------------------------------------------------------------
if numba is not None:
    @numba.njit(parallel=True, cache=True)
    def _sdf_pontos(P, planos, ini, fim, g0, cs, gn, cel_ini, cel_lista):
        m = P.shape[0]
        out = np.full(m, 1e9)
        for i in numba.prange(m):
            ix = int((P[i, 0] - g0[0]) / cs)
            iy = int((P[i, 1] - g0[1]) / cs)
            iz = int((P[i, 2] - g0[2]) / cs)
            if ix < 0 or iy < 0 or iz < 0 or ix >= gn[0] or iy >= gn[1] or iz >= gn[2]:
                continue
            c = (ix * gn[1] + iy) * gn[2] + iz
            best = 1e9
            for k in range(cel_ini[c], cel_ini[c + 1]):
                s = cel_lista[k]
                d = -1e9
                for j in range(ini[s], fim[s]):
                    v = planos[j, 0] * P[i, 0] + planos[j, 1] * P[i, 1] + planos[j, 2] * P[i, 2] - planos[j, 3]
                    if v > d:
                        d = v
                        if d > best:
                            break
                if d < best:
                    best = d
            out[i] = best
        return out


class CampoOclusao:
    def __init__(self, solidos, hmax):
        sol = [s for s in solidos if not s[3].startswith(SEM_SOMBRA)]
        if not sol:
            self.vazio = True
            return
        self.vazio = False
        planos = np.vstack([s[0] for s in sol])
        tam = np.array([len(s[0]) for s in sol])
        self.fim = np.cumsum(tam).astype(np.int64)
        self.ini = (self.fim - tam).astype(np.int64)
        self.planos = planos.astype(np.float64)
        bmin = np.array([s[1] for s in sol]) - hmax
        bmax = np.array([s[2] for s in sol]) + hmax
        g0 = bmin.min(0)
        g1 = bmax.max(0)
        ext = (g1 - g0).max()
        cs = max(ext / 72.0, hmax * 0.5, 1e-3)
        gn = np.maximum(np.ceil((g1 - g0) / cs).astype(np.int64), 1)
        pares_c = []
        pares_s = []
        for s in range(len(sol)):
            i0 = np.clip(np.floor((bmin[s] - g0) / cs).astype(np.int64), 0, gn - 1)
            i1 = np.clip(np.floor((bmax[s] - g0) / cs).astype(np.int64), 0, gn - 1)
            xs = np.arange(i0[0], i1[0] + 1)
            ys = np.arange(i0[1], i1[1] + 1)
            zs = np.arange(i0[2], i1[2] + 1)
            X, Y, Z = np.meshgrid(xs, ys, zs, indexing="ij")
            cel = ((X * gn[1] + Y) * gn[2] + Z).reshape(-1)
            pares_c.append(cel)
            pares_s.append(np.full(len(cel), s, np.int64))
        pc = np.concatenate(pares_c)
        psl = np.concatenate(pares_s)
        ordem = np.argsort(pc, kind="stable")
        pc = pc[ordem]
        psl = psl[ordem]
        ncel = int(gn.prod())
        cont = np.bincount(pc, minlength=ncel)
        self.cel_ini = np.concatenate([[0], np.cumsum(cont)]).astype(np.int64)
        self.cel_lista = psl.astype(np.int64)
        self.g0 = g0.astype(np.float64)
        self.cs = float(cs)
        self.gn = gn.astype(np.int64)

    def sdf(self, P):
        if self.vazio:
            return np.full(len(P), 1e9)
        return _sdf_pontos(np.ascontiguousarray(P, np.float64), self.planos, self.ini, self.fim, self.g0, self.cs,
                           self.gn, self.cel_ini, self.cel_lista)


def oclusao(campo, V, N, esc):
    hs = [0.04 * esc, 0.12 * esc, 0.3 * esc, 0.7 * esc]
    ao = np.zeros(len(V))
    soma = 0.0
    for i, h in enumerate(hs):
        d = campo.sdf(V + N * h)
        w = 1.0 / (1.6 ** i)
        ao += w * np.clip(h - d, 0.0, h) / h
        soma += w
    return np.clip(1.0 - ao / soma * 1.35, 0.0, 1.0)


# -----------------------------------------------------------------------------
#  Peças, modelos e o .glb
# -----------------------------------------------------------------------------
class PecaK:
    def __init__(self, nome, kit, origem=(0, 0, 0), espelho=None, isolada=False, esc_ao=1.0):
        self.nome = nome
        self.kit = kit
        self.origem = np.asarray(origem, float)
        self.espelho = espelho
        self.isolada = isolada
        self.esc_ao = esc_ao


def _solidos_mundo(pc, espelhar=False):
    out = []
    o = pc.origem * (np.array([-1.0, 1, 1]) if espelhar else 1.0)
    for (pl, bmin, bmax, campo) in pc.kit.solidos:
        p2 = pl.copy()
        b0, b1 = bmin.copy(), bmax.copy()
        if espelhar:
            p2[:, 0] = -p2[:, 0]
            b0, b1 = np.minimum(bmin * [-1, 1, 1], bmax * [-1, 1, 1]), np.maximum(bmin * [-1, 1, 1], bmax * [-1, 1, 1])
        p2[:, 3] = p2[:, 3] + p2[:, :3] @ o
        out.append((p2, b0 + o, b1 + o, campo))
    return out


def construir(nome, pecas, verbose=True):
    """{nó: (V, F, N, C)} de todas as peças de um modelo, com a oclusão."""
    import time
    t0 = time.time()
    comuns = []
    for pc in pecas:
        if pc.isolada:
            continue
        comuns += _solidos_mundo(pc)
        if pc.espelho:
            comuns += _solidos_mundo(pc, True)
    esc_max = max(pc.esc_ao for pc in pecas)
    campo_comum = CampoOclusao(comuns, 0.75 * esc_max) if comuns else None
    saida = {}
    for pc in pecas:
        campo = CampoOclusao(_solidos_mundo(pc), 0.75 * pc.esc_ao) if pc.isolada else campo_comum
        for nome_c in sorted(pc.kit.blocos.keys()):
            r = pc.kit.malha(nome_c)
            if r is None:
                continue
            V, F, N, TG, B = r
            C = np.zeros((len(V), 4), np.uint8)
            C[:, 3] = 255
            if B is not None and nome_c.startswith("campo"):
                C[:, :3] = (B * 255).astype(np.uint8)
            elif nome_c.startswith(BRILHO_FACETADO):
                # luzes e gemas: cada faceta com um brilho próprio (o material
                # usa a cor do vértice como albedo) -> lapidação visível
                q = np.round(N * 7.0)
                h = np.sin(q @ np.array([12.9898, 78.233, 37.719])) * 43758.5453
                h = h - np.floor(h)
                frente = np.clip(-N[:, 2] * 0.5 + N[:, 1] * 0.25 + 0.5, 0, 1)
                b_ = 0.42 + 0.38 * h + 0.2 * frente
                C[:, 0] = C[:, 1] = C[:, 2] = (np.clip(b_, 0, 1) * 255).astype(np.uint8)
            else:
                if campo is not None and not nome_c.startswith(SEM_SOMBRA):
                    ao = oclusao(campo, V + pc.origem, N, pc.esc_ao)
                else:
                    ao = np.ones(len(V))
                mult = np.where(TG < 0.4, 0.55, 1.0)
                C[:, 0] = (np.clip(ao * mult, 0, 1) * 255).astype(np.uint8)
                C[:, 1] = (np.clip(TG, 0, 1) * 255).astype(np.uint8)
            no = "%s_%s__%s" % (nome, pc.nome, nome_c)
            saida[no] = (V.astype(np.float32), F.astype(np.int64), N.astype(np.float32), C)
            if pc.espelho:
                no2 = "%s_%s__%s" % (nome, pc.espelho, nome_c)
                S = np.array([-1.0, 1, 1], np.float32)
                saida[no2] = ((V * S).astype(np.float32), F[:, ::-1].copy(), (N * S).astype(np.float32), C.copy())
    if verbose:
        tot = 0
        for k, (V, F, N, C) in saida.items():
            tot += len(F)
        print("  %s: %d tri, %d vért., %.1fs" % (nome, tot, sum(len(x[0]) for x in saida.values()), time.time() - t0))
    return saida


def gravar_glb(malhas, caminho):
    """Escritor glTF binário mínimo: um nó por malha (nome = chave), atributos
    POSITION, NORMAL, COLOR_0 (u8 normalizado), índices u16/u32."""
    bin_ = bytearray()
    views, acess, meshes, nodes = [], [], [], []

    def add_view(dados, alvo=None):
        while len(bin_) % 4:
            bin_.append(0)
        off = len(bin_)
        bin_.extend(dados)
        v = {"buffer": 0, "byteOffset": off, "byteLength": len(dados)}
        if alvo:
            v["target"] = alvo
        views.append(v)
        return len(views) - 1

    for nome in sorted(malhas.keys()):
        V, F, N, C = malhas[nome]
        V = np.ascontiguousarray(V, np.float32)
        N = np.ascontiguousarray(N, np.float32)
        C = np.ascontiguousarray(C, np.uint8)
        nv = len(V)
        vp = add_view(V.tobytes(), 34962)
        acess.append({"bufferView": vp, "componentType": 5126, "count": nv, "type": "VEC3",
                      "min": V.min(0).tolist(), "max": V.max(0).tolist()})
        ip = len(acess) - 1
        vn = add_view(N.tobytes(), 34962)
        acess.append({"bufferView": vn, "componentType": 5126, "count": nv, "type": "VEC3"})
        inn = len(acess) - 1
        vc = add_view(C.tobytes(), 34962)
        acess.append({"bufferView": vc, "componentType": 5121, "normalized": True, "count": nv, "type": "VEC4"})
        ic = len(acess) - 1
        if nv < 65536:
            idx = np.ascontiguousarray(F.reshape(-1), np.uint16)
            ct = 5123
        else:
            idx = np.ascontiguousarray(F.reshape(-1), np.uint32)
            ct = 5125
        vi = add_view(idx.tobytes(), 34963)
        acess.append({"bufferView": vi, "componentType": ct, "count": int(idx.size), "type": "SCALAR"})
        ii = len(acess) - 1
        meshes.append({"name": nome, "primitives": [{"attributes": {"POSITION": ip, "NORMAL": inn, "COLOR_0": ic},
                                                     "indices": ii, "mode": 4}]})
        nodes.append({"name": nome, "mesh": len(meshes) - 1})
    while len(bin_) % 4:
        bin_.append(0)
    gltf = {"asset": {"version": "2.0", "generator": "galaxia_x supremos_kit"},
            "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes,
            "accessors": acess, "bufferViews": views, "buffers": [{"byteLength": len(bin_)}]}
    js = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(js) % 4:
        js += b" "
    total = 12 + 8 + len(js) + 8 + len(bin_)
    with open(caminho, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(bin_), 0x004E4942))
        f.write(bytes(bin_))
    return total

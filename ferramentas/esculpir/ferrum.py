"""
GALÁXIA X — FERRUM, o mundo-fábrica: kit industrial de superfície dura.

Gera res://modelos3d/ferrum.glb com o cenário da fase "Cidade do Grande
Soldador" (scripts/fase_cidade.gd + scripts/modelos_ferrum.gd):

  predio_0..5 (+ _lod)   prédios e blocos industriais (fachadas com pilares
                         salientes, faixas de peitoril, janelas rebaixadas,
                         dutos externos, passarelas, escadas; telhados com
                         exaustores, caixas d'água e antenas)
  torre_resfr (+ _lod)   torre de resfriamento hiperbólica com nervuras,
                         anel de apoio sobre pilares em X e bocal com borda
  chamine                chaminé segmentada com anéis, escada de marinheiro
                         com gaiola, plataformas e luzes de aviso
  cacamba, cacamba_portico, jorro, respingo, calha
  guindaste_torre, guindaste_giro, grua_mastro, grua_lanca
  tubo_obst, tubo_perna, rack_tubos, tanque_esferico
  container, spreader, viga_containers, pilone, portao, feixe, gerador
  telao, viaduto, poste, muro_lago, alto_forno, arco_imperial

Construção DIRETA por código (peças mecânicas simples, como diz o padrão do
projeto): caixas com chanfro plano de 45°, prismas extrudados com bisel,
sólidos de revolução facetados (8–16 lados) com bordas chanfradas, varreduras
de seção ao longo de caminhos (aros, corrimãos, nervuras curvas). Nada é
suavizado: cada face plana tem a própria normal; só superfícies de revolução
com 16+ lados (casca da torre, tanque) ficam lisas ao redor, com as quinas do
perfil vivas.

Cores dos vértices (mesmo esquema do shader "casco" do projeto):
  R = oclusão de ambiente (calculada com TODAS as peças do modelo como
      oclusores: poliedros convexos e sólidos de revolução, mais o chão)
  G = convexidade (1 = bisel/quina viva, 0,5 = face plana)
  B = 0 (tem oclusão gravada)
  A = tinta da paleta: índice = (255 - A) / 16  (ver SLOTS)
UV.x = número aleatório por peça (janela acesa ou não, tom de cada placa);
UV.y = segundo aleatório (cor da janela).

Uso:  python ferrum.py [--so=predio_0,torre_resfr,...] [--previa]
"""
import json
import math
import os
import struct
import sys
import time
from contextlib import contextmanager

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "ferrum.glb")
TAU = math.pi * 2.0

# Paleta (a ordem precisa bater com ModelosFerrum.PALETA)
SLOTS = {
    "concreto": 0, "aco_escuro": 1, "aco": 2, "amarelo": 3, "oxido": 4, "painel": 5,
    "janela": 6, "luz_vermelha": 7, "luz_quente": 8, "brasa": 9, "faixa": 10,
    "telhado": 11, "concreto_claro": 12, "tinta": 13, "emblema": 14, "luz_ciano": 15,
}
SEM_AO = ("janela", "luz_vermelha", "luz_quente", "brasa", "emblema", "luz_ciano")


# =============================================================================
#  Álgebra
# =============================================================================
def nz(v):
    v = np.asarray(v, float)
    n = np.linalg.norm(v)
    return v / n if n > 1e-12 else v


def rot_x(g):
    a = math.radians(g)
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]], float)


def rot_y(g):
    a = math.radians(g)
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]], float)


def rot_z(g):
    a = math.radians(g)
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]], float)


def base_y(y, x_dica=(1, 0, 0)):
    """Matriz cujas colunas são (x, y, z) locais no mundo, com Y ao longo de y."""
    y = nz(y)
    x = np.asarray(x_dica, float)
    x = x - y * x.dot(y)
    if np.linalg.norm(x) < 1e-6:
        x = np.array([0, 0, 1.0]) if abs(y[2]) < 0.9 else np.array([1.0, 0, 0])
        x = x - y * x.dot(y)
    x = nz(x)
    z = np.cross(x, y)
    return np.stack([x, y, z], axis=1)


def base_x(x, y_dica=(0, 1, 0)):
    """Colunas (x, y, z) com X ao longo de x e Y o mais perto de y_dica."""
    x = nz(x)
    y = np.asarray(y_dica, float)
    y = y - x * x.dot(y)
    if np.linalg.norm(y) < 1e-6:
        y = np.array([0, 0, 1.0]) if abs(x[2]) < 0.9 else np.array([0, 1.0, 0])
        y = y - x * x.dot(y)
    y = nz(y)
    z = np.cross(x, y)
    return np.stack([x, y, z], axis=1)


def hash01(*a):
    """Aleatório estável a partir de inteiros/floats (janelas iguais no HI e no LOD)."""
    h = 2166136261
    for v in a:
        for b in struct.pack("<d", float(v)):
            h = ((h ^ b) * 16777619) & 0xFFFFFFFF
    h ^= h >> 13
    h = (h * 0x5bd1e995) & 0xFFFFFFFF
    h ^= h >> 15
    return (h & 0xFFFFFF) / float(0x1000000)


# =============================================================================
#  Malha em construção
# =============================================================================
class Malha:
    def __init__(self):
        self.V, self.N, self.CV, self.SL, self.UV, self.F = [], [], [], [], [], []
        self.n = 0

    def add(self, V, N, F, slot, conv, uv):
        V = np.asarray(V, float)
        N = np.asarray(N, float)
        F = np.asarray(F, np.int64).reshape(-1, 3)
        if len(F) == 0:
            return
        # corrige o sentido dos triângulos pela normal pedida (frente = anti-horário)
        a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
        gn = np.cross(b - a, c - a)
        pn = N[F[:, 0]] + N[F[:, 1]] + N[F[:, 2]]
        inv = (gn * pn).sum(axis=1) < 0
        F = F.copy()
        F[inv] = F[inv][:, ::-1]
        self.V.append(V)
        self.N.append(N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12))
        self.F.append(F + self.n)
        k = len(V)
        self.SL.append(np.full(k, SLOTS[slot], np.int32))
        cv = np.asarray(conv, float)
        self.CV.append(np.broadcast_to(cv, (k,)).astype(float) if cv.ndim == 0 else cv)
        uv = np.asarray(uv, float)
        self.UV.append(np.broadcast_to(uv, (k, 2)).astype(float) if uv.ndim == 1 else uv)
        self.n += k

    def tris(self):
        return sum(len(f) for f in self.F)

    def arrays(self):
        if self.n == 0:
            return None
        return (np.concatenate(self.V), np.concatenate(self.N), np.concatenate(self.F),
                np.concatenate(self.SL), np.concatenate(self.CV), np.concatenate(self.UV))


# =============================================================================
#  Oclusores (para a oclusão de ambiente gravada nos vértices)
# =============================================================================
def _dist_poligono2d(P, poli):
    """Distância com sinal (negativa dentro) de pontos 2D a um polígono fechado."""
    A = poli
    B = np.roll(poli, -1, axis=0)
    d = np.full(len(P), 1e9)
    dentro = np.zeros(len(P), bool)
    for a, b in zip(A, B):
        ab = b - a
        L2 = max(ab.dot(ab), 1e-12)
        t = np.clip(((P - a) @ ab) / L2, 0.0, 1.0)
        q = a + t[:, None] * ab
        d = np.minimum(d, np.linalg.norm(P - q, axis=1))
        cruza = ((a[1] > P[:, 1]) != (b[1] > P[:, 1]))
        xint = a[0] + (P[:, 1] - a[1]) * (b[0] - a[0]) / (b[1] - a[1] + 1e-30)
        dentro ^= cruza & (P[:, 0] < xint)
    return np.where(dentro, -d, d)


class Oclusor:
    def __init__(self, tipo, **kw):
        self.tipo = tipo
        self.__dict__.update(kw)

    def dist(self, P):
        if self.tipo == "conv":
            return (P @ self.N.T - self.d).max(axis=1)
        q = (P - self.c) @ self.R
        rr = np.sqrt(q[:, 0] ** 2 + q[:, 2] ** 2)
        return _dist_poligono2d(np.stack([rr, q[:, 1]], axis=1), self.perfil)


# =============================================================================
#  Kit: primitivas de superfície dura
# =============================================================================
class Kit:
    """Um modelo: vários nós (malhas) que fazem sombra uns nos outros."""

    def __init__(self, escala_ao=1.0, chao=None, semente=1):
        self.nos = {}
        self.atual = None
        self.ocl = []
        self.escala_ao = escala_ao
        self.chao = chao
        self.R = np.eye(3)
        self.t = np.zeros(3)
        self.rng = np.random.default_rng(semente)
        self.ocluir = True
        self.div = 7.0 * escala_ao

    # ---- nós e transformações
    def no(self, nome):
        if nome not in self.nos:
            self.nos[nome] = Malha()
        self.atual = self.nos[nome]
        return self

    @contextmanager
    def em(self, pos=(0, 0, 0), R=None):
        R0, t0 = self.R, self.t
        R = np.eye(3) if R is None else np.asarray(R, float)
        self.t = R0 @ np.asarray(pos, float) + t0
        self.R = R0 @ R
        try:
            yield self
        finally:
            self.R, self.t = R0, t0

    @contextmanager
    def sem_sombra(self):
        o = self.ocluir
        self.ocluir = False
        try:
            yield self
        finally:
            self.ocluir = o

    def _w(self, V):
        return np.asarray(V, float) @ self.R.T + self.t

    def _wn(self, N):
        return np.asarray(N, float) @ self.R.T

    def _uv(self, rnd):
        if rnd is None:
            return np.array([self.rng.random(), self.rng.random()])
        if np.ndim(rnd) == 0:
            return np.array([float(rnd), self.rng.random()])
        return np.asarray(rnd, float)

    def _add(self, V, N, F, slot, conv, rnd):
        self.atual.add(self._w(V), self._wn(N), F, slot, conv, self._uv(rnd))

    def _ocl_conv(self, Nl, dl, cl, r):
        """Oclusor convexo em coordenadas locais da primitiva (n·p <= d)."""
        if not self.ocluir:
            return
        Nw = self._wn(Nl)
        cw = self._w(cl[None])[0] if np.ndim(cl) == 1 else self._w(cl)
        # d no mundo: n·(R p + t) = n_l·p + n_w·t
        dw = np.asarray(dl, float) + Nw @ self.t
        self.ocl.append(Oclusor("conv", N=Nw, d=dw, c=cw, r=r))

    # ---- polígono convexo plano
    def poli(self, pts, slot, conv=0.5, rnd=None, normal=None):
        pts = np.asarray(pts, float)
        n = len(pts)
        if normal is None:
            normal = nz(np.cross(pts[1] - pts[0], pts[2] - pts[0]))
        F = [(0, i, i + 1) for i in range(1, n - 1)]
        self._add(pts, np.tile(normal, (n, 1)), F, slot, conv, rnd)

    # ---- caixa com chanfro de 45° em todas as arestas
    def caixa(self, c, meia, slot, b=0.0, R=None, rnd=None, sem=(), ocl=True, div=None):
        """Caixa centrada em c (meias medidas), girada por R. b = chanfro (perna)
        das 12 arestas. sem: faces omitidas ("-y", "+x"...). div: lado máximo
        das subdivisões das faces grandes (para a oclusão variar ao longo delas)."""
        c = np.asarray(c, float)
        h = np.asarray(meia, float)
        b = min(b, float(h.min()) * 0.45)
        R = np.eye(3) if R is None else np.asarray(R, float)
        div = self.div if div is None else div
        V, N, F, CV = [], [], [], []

        def quad(pts, n, cv):
            k = len(V)
            V.extend(pts)
            N.extend([n] * len(pts))
            CV.extend([cv] * len(pts))
            if len(pts) == 4:
                F.extend([(k, k + 1, k + 2), (k, k + 2, k + 3)])
            else:
                F.append((k, k + 1, k + 2))

        eixos = np.eye(3)
        for a in range(3):
            u, v = (a + 1) % 3, (a + 2) % 3
            for s in (-1, 1):
                if ("%s%s" % ("+" if s > 0 else "-", "xyz"[a])) in sem:
                    continue
                nu = max(1, int(math.ceil(2 * (h[u] - b) / div))) if div else 1
                nv = max(1, int(math.ceil(2 * (h[v] - b) / div))) if div else 1
                for iu in range(nu):
                    for iv in range(nv):
                        pts = []
                        for (su, sv) in ((0, 0), (1, 0), (1, 1), (0, 1)):
                            p = np.zeros(3)
                            p[a] = s * h[a]
                            p[u] = -(h[u] - b) + 2 * (h[u] - b) * (iu + su) / nu
                            p[v] = -(h[v] - b) + 2 * (h[v] - b) * (iv + sv) / nv
                            pts.append(p)
                        quad(pts, eixos[a] * s, 0.5)
        if b > 1e-6:
            for a in range(3):
                bb = (a + 1) % 3
                cc = (a + 2) % 3
                for sa in (-1, 1):
                    for sb in (-1, 1):
                        p1 = np.zeros(3); p1[a] = sa * h[a]; p1[bb] = sb * (h[bb] - b)
                        p2 = np.zeros(3); p2[a] = sa * (h[a] - b); p2[bb] = sb * h[bb]
                        pts = []
                        for sc in (-1, 1):
                            q1 = p1.copy(); q1[cc] = sc * (h[cc] - b)
                            q2 = p2.copy(); q2[cc] = sc * (h[cc] - b)
                            pts.append(q1)
                            pts.append(q2)
                        pts = [pts[0], pts[1], pts[3], pts[2]]
                        quad(pts, nz(eixos[a] * sa + eixos[bb] * sb), 0.88)
            for sx in (-1, 1):
                for sy in (-1, 1):
                    for sz in (-1, 1):
                        s = np.array([sx, sy, sz], float)
                        pts = []
                        for a in range(3):
                            p = s * (h - b)
                            p[a] = s[a] * h[a]
                            pts.append(p)
                        quad(pts, nz(s), 0.92)
        V = np.array(V) @ R.T + c
        N = np.array(N) @ R.T
        self._add(V, N, F, slot, np.array(CV), rnd)
        if ocl and slot not in SEM_AO:
            Nl = np.concatenate([R.T, -R.T], axis=0)  # 6 normais (linhas)
            dl = np.concatenate([R.T @ c + h, -(R.T @ c) + h])
            self._ocl_conv(Nl, dl, c, float(np.linalg.norm(h)))

    def viga(self, a, b, larg, alt, slot, up=(0, 1, 0), chanfro=0.0, rnd=None, sem=(), ocl=True, ext=0.0):
        """Barra retangular de a até b: largura no eixo z local, altura ao longo de up."""
        a = np.asarray(a, float)
        b = np.asarray(b, float)
        d = b - a
        L = np.linalg.norm(d)
        if L < 1e-6:
            return
        R = base_x(d, up)
        self.caixa((a + b) * 0.5, (L * 0.5 + ext, alt * 0.5, larg * 0.5), slot, chanfro, R, rnd, sem, ocl)

    # ---- prisma de polígono convexo extrudado em Y local, com bisel em cima e embaixo
    def prisma(self, pts2, y0, y1, slot, b=0.0, c=(0, 0, 0), R=None, rnd=None, sem_base=False, ocl=True, conv_lado=0.5):
        P = np.asarray(pts2, float)
        area = 0.5 * np.sum(P[:, 0] * np.roll(P[:, 1], -1) - np.roll(P[:, 0], -1) * P[:, 1])
        if area < 0:
            P = P[::-1]
        n = len(P)
        # normais das arestas (no plano XZ: ponto (x, z)); polígono anti-horário em (x, z)
        E = np.roll(P, -1, axis=0) - P
        En = np.stack([E[:, 1], -E[:, 0]], axis=1)
        En /= np.linalg.norm(En, axis=1, keepdims=True)
        b = min(b, (y1 - y0) * 0.45)
        if b > 1e-6:
            # polígono recuado: interseção das arestas deslocadas para dentro
            Q = []
            for i in range(n):
                n0, n1 = En[i - 1], En[i]
                p0 = P[i] - n0 * b
                p1 = P[i] - n1 * b
                d0 = E[i - 1]
                d1 = E[i]
                M = np.array([d0, -d1]).T
                try:
                    t = np.linalg.solve(M, p1 - p0)
                    Q.append(p0 + d0 * t[0])
                except np.linalg.LinAlgError:
                    Q.append(P[i] - (n0 + n1) * 0.5 * b)
            Q = np.array(Q)
        else:
            Q = P
        V, N, F, CV = [], [], [], []

        def add(pts, nn, cv):
            k = len(V)
            V.extend(pts)
            N.extend(nn if isinstance(nn, list) else [nn] * len(pts))
            CV.extend([cv] * len(pts))
            for j in range(1, len(pts) - 1):
                F.append((k, k + j, k + j + 1))

        def p3(q, y):
            return np.array([q[0], y, q[1]])

        ya, yb = y0 + b, y1 - b
        add([p3(q, y1) for q in Q], np.array([0, 1.0, 0]), 0.5)
        if not sem_base:
            add([p3(q, y0) for q in Q[::-1]], np.array([0, -1.0, 0]), 0.5)
        for i in range(n):
            j = (i + 1) % n
            nn = np.array([En[i][0], 0, En[i][1]])
            add([p3(P[i], ya), p3(P[j], ya), p3(P[j], yb), p3(P[i], yb)], nn, conv_lado)
            if b > 1e-6:
                add([p3(P[i], yb), p3(P[j], yb), p3(Q[j], y1), p3(Q[i], y1)], nz(nn + np.array([0, 1.0, 0])), 0.88)
                if not sem_base:
                    add([p3(Q[i], y0), p3(Q[j], y0), p3(P[j], ya), p3(P[i], ya)], nz(nn - np.array([0, 1.0, 0])), 0.88)
        R = np.eye(3) if R is None else np.asarray(R, float)
        c = np.asarray(c, float)
        V = np.array(V) @ R.T + c
        N = np.array(N) @ R.T
        self._add(V, N, F, slot, np.array(CV), rnd)
        if ocl and slot not in SEM_AO:
            Nl = np.concatenate([np.stack([En[:, 0], np.zeros(n), En[:, 1]], axis=1),
                                 [[0, 1.0, 0], [0, -1.0, 0]]])
            dl = np.concatenate([(P * En).sum(axis=1), [y1, -y0]])
            # para o referencial da primitiva (R, c)
            Nw = Nl @ R.T
            dw = dl + Nw @ c
            r = float(np.linalg.norm(P, axis=1).max() + abs(y1 - y0))
            self._ocl_conv(Nw, dw, R @ np.array([P[:, 0].mean(), (y0 + y1) * 0.5, P[:, 1].mean()]) + c, r)

    # ---- sólido de revolução (eixo Y local)
    def revolucao(self, perfil, seg, slot, c=(0, 0, 0), R=None, suave=None, a0=None, rnd=None,
                  quina=0.0, fechar=False, ocl=True, arco=None, quinas_suaves=30.0):
        """perfil: lista (r, y) — de baixo para cima pelo lado de fora (a normal
        fica à direita de quem anda). seg lados; suave = normais lisas ao redor
        (padrão: seg >= 16). quina: faixas do perfil mais curtas que isso
        contam como bisel (convexidade alta). arco: (a_ini, a_fim) em graus
        para revolução parcial."""
        Pf = np.asarray(perfil, float)
        if fechar:
            Pf = np.concatenate([Pf, Pf[:1]])
        if suave is None:
            suave = seg >= 16
        if a0 is None:
            a0 = math.pi / seg
        if arco is None:
            angs = a0 + np.arange(seg + 1) * TAU / seg
            completo = True
        else:
            angs = np.radians(np.linspace(arco[0], arco[1], seg + 1))
            completo = False
        m = len(Pf) - 1
        D = Pf[1:] - Pf[:-1]
        L = np.linalg.norm(D, axis=1)
        N2 = np.stack([D[:, 1], -D[:, 0]], axis=1) / np.maximum(L, 1e-12)[:, None]
        V, N, F, CV = [], [], [], []
        ca, sa = np.cos(angs), np.sin(angs)
        lim = math.cos(math.radians(quinas_suaves))
        for j in range(m):
            if L[j] < 1e-9:
                continue
            # normais do perfil nas duas pontas (lisas se o ângulo com o vizinho é pequeno)
            nA = N2[j].copy()
            nB = N2[j].copy()
            if j > 0 and L[j - 1] > 1e-9 and N2[j - 1].dot(N2[j]) > lim:
                nA = nz(N2[j - 1] + N2[j])
            if j < m - 1 and L[j + 1] > 1e-9 and N2[j + 1].dot(N2[j]) > lim:
                nB = nz(N2[j + 1] + N2[j])
            if fechar and j == 0 and N2[-1].dot(N2[0]) > lim:
                nA = nz(N2[-1] + N2[0])
            if fechar and j == m - 1 and N2[0].dot(N2[j]) > lim:
                nB = nz(N2[0] + N2[j])
            (r0, y0), (r1, y1) = Pf[j], Pf[j + 1]
            cv = 0.88 if L[j] < quina else 0.5
            if suave:
                k0 = len(V)
                for i in range(seg + 1):
                    V.append((r0 * ca[i], y0, r0 * sa[i]))
                    N.append((nA[0] * ca[i], nA[1], nA[0] * sa[i]))
                    V.append((r1 * ca[i], y1, r1 * sa[i]))
                    N.append((nB[0] * ca[i], nB[1], nB[0] * sa[i]))
                    CV.extend([cv, cv])
                for i in range(seg):
                    a, b2 = k0 + 2 * i, k0 + 2 * (i + 1)
                    if r0 > 1e-9:
                        F.append((a, b2, a + 1))
                    if r1 > 1e-9:
                        F.append((b2, b2 + 1, a + 1))
            else:
                for i in range(seg):
                    am = (angs[i] + angs[i + 1]) * 0.5
                    # normal plana da faceta
                    pA0 = np.array([r0 * ca[i], y0, r0 * sa[i]])
                    pA1 = np.array([r0 * ca[i + 1], y0, r0 * sa[i + 1]])
                    pB0 = np.array([r1 * ca[i], y1, r1 * sa[i]])
                    pB1 = np.array([r1 * ca[i + 1], y1, r1 * sa[i + 1]])
                    # normal da faceta plana: (n_r * cos(meio do ângulo) ajustada pelo cosseno da meia-abertura)
                    ch = math.cos(math.pi / seg) if completo else math.cos((angs[1] - angs[0]) * 0.5)
                    nr, ny = N2[j][0], N2[j][1] * ch
                    nn = nz((nr * math.cos(am), ny, nr * math.sin(am)))
                    k0 = len(V)
                    if r0 > 1e-9 and r1 > 1e-9:
                        V.extend([pA0, pA1, pB1, pB0])
                        N.extend([nn] * 4)
                        CV.extend([cv] * 4)
                        F.extend([(k0, k0 + 1, k0 + 2), (k0, k0 + 2, k0 + 3)])
                    elif r0 > 1e-9:
                        V.extend([pA0, pA1, pB0])
                        N.extend([nn] * 3)
                        CV.extend([cv] * 3)
                        F.append((k0, k0 + 1, k0 + 2))
                    elif r1 > 1e-9:
                        V.extend([pB0, pB1, pA0])
                        N.extend([nn] * 3)
                        CV.extend([cv] * 3)
                        F.append((k0, k0 + 1, k0 + 2))
        R = np.eye(3) if R is None else np.asarray(R, float)
        c = np.asarray(c, float)
        V = np.array(V) @ R.T + c
        N = np.array(N) @ R.T
        self._add(V, N, F, slot, np.array(CV), rnd)
        if ocl and self.ocluir and slot not in SEM_AO and completo:
            pf = Pf if fechar else np.concatenate([[[0.0, Pf[0][1]]], Pf, [[0.0, Pf[-1][1]]]])
            Rw = self.R @ R
            cw = self.R @ c + self.t
            r = float(np.abs(Pf[:, 0]).max() + np.ptp(Pf[:, 1]))
            self.ocl.append(Oclusor("rev", R=Rw, c=cw, perfil=pf, r=r))

    # ---- varredura de uma seção ao longo de um caminho
    def varrer(self, caminho, secao, slot, up=(0, 1, 0), fechado=False, tampas=True, suave=False, rnd=None, conv=0.5):
        """secao: polígono 2D (u, v) no plano normal ao caminho (u = lado, v = 'up')."""
        C = np.asarray(caminho, float)
        S = np.asarray(secao, float)
        n = len(C)
        T = np.zeros_like(C)
        for i in range(n):
            if fechado:
                T[i] = nz(C[(i + 1) % n] - C[i - 1])
            elif i == 0:
                T[i] = nz(C[1] - C[0])
            elif i == n - 1:
                T[i] = nz(C[-1] - C[-2])
            else:
                T[i] = nz(nz(C[i + 1] - C[i]) + nz(C[i] - C[i - 1]))
        U = np.zeros_like(C)
        W = np.zeros_like(C)
        up = nz(up)
        for i in range(n):
            w = up - T[i] * up.dot(T[i])
            if np.linalg.norm(w) < 1e-6:
                w = np.array([1.0, 0, 0]) - T[i] * T[i][0]
            W[i] = nz(w)
            U[i] = np.cross(W[i], T[i])
        k = len(S)
        anel = np.zeros((n, k, 3))
        for i in range(n):
            anel[i] = C[i] + S[:, 0:1] * U[i] + S[:, 1:2] * W[i]
        V, N, F, CV = [], [], [], []
        segs = n if fechado else n - 1
        cen = S.mean(axis=0)
        for i in range(segs):
            i2 = (i + 1) % n
            for j in range(k):
                j2 = (j + 1) % k
                q = [anel[i][j], anel[i][j2], anel[i2][j2], anel[i2][j]]
                if suave:
                    nn = []
                    for (ii, jj) in ((i, j), (i, j2), (i2, j2), (i2, j)):
                        o = S[jj] - cen
                        nn.append(nz(o[0] * U[ii] + o[1] * W[ii]))
                else:
                    e = S[j2] - S[j]
                    o = np.array([e[1], -e[0]])
                    if o.dot((S[j] + S[j2]) * 0.5 - cen) < 0:
                        o = -o
                    t = [nz(o[0] * U[ii] + o[1] * W[ii]) for ii in (i, i2)]
                    nn = [t[0], t[0], t[1], t[1]]
                b = len(V)
                V.extend(q)
                N.extend(nn)
                CV.extend([conv] * 4)
                F.extend([(b, b + 1, b + 2), (b, b + 2, b + 3)])
        if tampas and not fechado:
            for (i, sg) in ((0, -1.0), (n - 1, 1.0)):
                b = len(V)
                V.extend(anel[i])
                N.extend([T[i] * sg] * k)
                CV.extend([conv] * k)
                for j in range(1, k - 1):
                    F.append((b, b + j, b + j + 1))
        self._add(np.array(V), np.array(N), F, slot, np.array(CV), rnd)

    # ------------------------------------------------------------------
    #  Finalização: oclusão de ambiente e arrays de exportação
    # ------------------------------------------------------------------
    def finalizar(self, prefixo, alturas=(0.08, 0.25, 0.6, 1.4), forca=1.5):
        out = {}
        esc = self.escala_ao
        hs = [h * esc for h in alturas]
        hmax = max(hs)
        for nome, m in self.nos.items():
            arr = m.arrays()
            if arr is None:
                continue
            V, N, F, SL, CV, UV = arr
            ao = np.zeros(len(V))
            tot = 0.0
            calc = ~np.isin(SL, [SLOTS[s] for s in SEM_AO])
            # amostra puxada para o centro das faces vizinhas: um vértice de canto
            # (encostado no chão ou em outra peça) não escurece a face inteira
            ct = V[F].mean(axis=1)
            soma = np.zeros_like(V)
            cont = np.zeros(len(V))
            for j in range(3):
                np.add.at(soma, F[:, j], ct)
                np.add.at(cont, F[:, j], 1.0)
            puxa = soma / np.maximum(cont, 1.0)[:, None] - V
            dp = np.linalg.norm(puxa, axis=1, keepdims=True)
            puxa = puxa / np.maximum(dp, 1e-9) * np.minimum(dp * 0.85, 0.7 * esc)
            Vc, Nc = (V + puxa)[calc], N[calc]
            aoc = np.zeros(len(Vc))
            for i, h in enumerate(hs):
                P = Vc + Nc * h
                dm = np.full(len(P), 1e9)
                for o in self.ocl:
                    perto = np.linalg.norm(P - o.c, axis=1) < o.r + hmax
                    if perto.any():
                        dm[perto] = np.minimum(dm[perto], o.dist(P[perto]))
                if self.chao is not None:
                    dm = np.minimum(dm, P[:, 1] - self.chao)
                w = 1.0 / (1.6 ** i)
                aoc += w * np.clip(h - dm, 0.0, h) / h
                tot += w
            ao[:] = 1.0
            ao[calc] = np.clip(1.0 - aoc / tot * forca, 0.0, 1.0)
            cores = np.zeros((len(V), 4), np.uint8)
            cores[:, 0] = np.round(ao * 255)
            cores[:, 1] = np.round(np.clip(CV, 0, 1) * 255)
            cores[:, 2] = 0
            cores[:, 3] = 255 - SL * 16
            out[(prefixo if not nome else prefixo + "_" + nome) + "__pal"] = (
                V.astype(np.float32), N.astype(np.float32), cores, UV.astype(np.float32), F.astype(np.uint32))
        return out


# =============================================================================
#  Exportação GLB (escrita direta: POSITION, NORMAL, COLOR_0, TEXCOORD_0)
# =============================================================================
def exportar_glb(nos, caminho):
    binario = bytearray()
    views, accs, meshes, nodes = [], [], [], []

    def view(dados, alvo):
        while len(binario) % 4:
            binario.append(0)
        off = len(binario)
        binario.extend(dados)
        views.append({"buffer": 0, "byteOffset": off, "byteLength": len(dados), "target": alvo})
        return len(views) - 1

    def acc(v, tipo_c, cont, tipo, norm=False, mn=None, mx=None):
        a = {"bufferView": v, "componentType": tipo_c, "count": int(cont), "type": tipo}
        if norm:
            a["normalized"] = True
        if mn is not None:
            a["min"] = [float(x) for x in mn]
            a["max"] = [float(x) for x in mx]
        accs.append(a)
        return len(accs) - 1

    for nome in sorted(nos):
        V, N, C, UV, F = nos[nome]
        av = acc(view(V.tobytes(), 34962), 5126, len(V), "VEC3", mn=V.min(axis=0), mx=V.max(axis=0))
        an = acc(view(N.tobytes(), 34962), 5126, len(N), "VEC3")
        ac = acc(view(C.tobytes(), 34962), 5121, len(C), "VEC4", norm=True)
        au = acc(view(UV.tobytes(), 34962), 5126, len(UV), "VEC2")
        ai = acc(view(F.astype(np.uint32).tobytes(), 34963), 5125, F.size, "SCALAR")
        meshes.append({"name": nome, "primitives": [{"attributes": {"POSITION": av, "NORMAL": an, "COLOR_0": ac, "TEXCOORD_0": au},
                                                     "indices": ai, "mode": 4}]})
        nodes.append({"name": nome, "mesh": len(meshes) - 1})
    while len(binario) % 4:
        binario.append(0)
    gltf = {"asset": {"version": "2.0", "generator": "GALAXIA X ferrum.py"}, "scene": 0,
            "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes,
            "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(binario)}]}
    js = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(js) % 4:
        js += b" "
    total = 12 + 8 + len(js) + 8 + len(binario)
    with open(caminho, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(binario), 0x004E4942))
        f.write(bytes(binario))


# =============================================================================
#  Componentes do kit industrial
# =============================================================================
def tubo(k, a, b, r, slot, seg=12, tampas=True, rnd=None, ocl=True, suave=True):
    """Tubo reto de a até b (lado liso ao redor se seg >= 12; quinas das tampas vivas)."""
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    L = np.linalg.norm(b - a)
    if L < 1e-6:
        return
    perfil = [(0, 0), (r, 0), (r, L), (0, L)] if tampas else [(r, 0), (r, L)]
    k.revolucao(perfil, seg, slot, c=a, R=base_y(b - a), suave=suave, rnd=rnd, ocl=ocl)


def flange(k, c, eixo, r_tubo, r_ext, esp, slot="aco_escuro", seg=12, rnd=None):
    """Flange: anel com as duas bordas chanfradas."""
    ch = min(esp * 0.3, (r_ext - r_tubo) * 0.4)
    h = esp * 0.5
    perfil = [(r_tubo, -h), (r_ext - ch, -h), (r_ext, -h + ch), (r_ext, h - ch), (r_ext - ch, h), (r_tubo, h)]
    k.revolucao(perfil, seg, slot, c=c, R=base_y(eixo), quina=ch * 1.6, rnd=rnd)


def anel_chanfrado(k, c, r_int, r_ext, y0, y1, slot, seg=16, R=None, suave=None, rnd=None, quina=None):
    ch = min((y1 - y0) * 0.3, (r_ext - r_int) * 0.45)
    perfil = [(r_int, y0), (r_ext - ch, y0), (r_ext, y0 + ch), (r_ext, y1 - ch), (r_ext - ch, y1), (r_int, y1)]
    k.revolucao(perfil, seg, slot, c=c, R=R, suave=suave, quina=ch * 1.6 if quina is None else quina, rnd=rnd)


def valvula(k, c, eixo, r, slot="oxido", slot_volante="amarelo"):
    """Válvula gaveta: corpo chanfrado, castelo octogonal, haste e volante."""
    c = np.asarray(c, float)
    R = base_y(eixo)          # Y local ao longo do tubo
    up = np.array([0, 1.0, 0])
    lado = nz(np.cross(R[:, 1], up)) if abs(R[:, 1].dot(up)) < 0.9 else R[:, 0]
    cima = nz(np.cross(lado, R[:, 1]))
    if cima.dot(up) < 0:
        cima = -cima
    Rv = np.stack([lado, cima, np.cross(lado, cima)], axis=1)
    with k.em(c, Rv):
        k.caixa((0, 0, 0), (r * 1.25, r * 1.25, r * 1.1), slot, b=r * 0.25)
        oct8 = [(math.cos(a) * r * 0.7, math.sin(a) * r * 0.7) for a in np.arange(8) * TAU / 8 + TAU / 16]
        k.prisma(oct8, r * 1.2, r * 2.6, slot, b=r * 0.12)
        k.caixa((0, r * 3.1, 0), (r * 0.09, r * 0.6, r * 0.09), "aco")
        anel = [(math.cos(a) * r * 1.3, r * 3.6, math.sin(a) * r * 1.3) for a in np.arange(12) * TAU / 12]
        sec = [(-r * 0.09, -r * 0.09), (r * 0.09, -r * 0.09), (r * 0.09, r * 0.09), (-r * 0.09, r * 0.09)]
        k.varrer(anel, sec, slot_volante, up=(0, 1, 0), fechado=True)
        for a in (0.0, TAU / 3, 2 * TAU / 3):
            k.viga((0, r * 3.6, 0), (math.cos(a) * r * 1.25, r * 3.6, math.sin(a) * r * 1.25), r * 0.1, r * 0.1, slot_volante, ocl=False)


def membros(k, pares, larg, slot, b=0.0, up=(0, 1, 0), ocl=False):
    for a, c in pares:
        a = np.asarray(a, float)
        c = np.asarray(c, float)
        d = c - a
        u = np.asarray(up, float)
        if abs(nz(d).dot(nz(u))) > 0.95:
            u = (1, 0, 0) if abs(nz(d)[0]) < 0.9 else (0, 0, 1)
        k.viga(a, c, larg, larg, slot, up=u, chanfro=b, ocl=ocl)


def trelica_caixa(k, p0, p1, larg, n, slot, corda=0.22, barra=0.12, lado=(1, 0, 0), x_diag=False, ocl_cordas=True, faces=(0, 1, 2, 3), larg1=None):
    """Treliça de seção quadrada de p0 a p1: 4 cordas, montantes e diagonais
    em zigue-zague (ou X). larg1: largura no topo (afunilada)."""
    p0 = np.asarray(p0, float)
    p1 = np.asarray(p1, float)
    ax = nz(p1 - p0)
    u = np.asarray(lado, float)
    u = nz(u - ax * u.dot(ax))
    v = np.cross(ax, u)
    larg1 = larg if larg1 is None else larg1
    cantos = [(-1, -1), (1, -1), (1, 1), (-1, 1)]

    def P(t, ci):
        w = (larg + (larg1 - larg) * t) * 0.5
        su, sv = cantos[ci]
        return p0 + (p1 - p0) * t + u * su * w + v * sv * w

    for ci in range(4):
        a, b = P(0, ci), P(1, ci)
        k.viga(a, b, corda, corda, slot, up=u if abs(ax.dot(u)) < 0.9 else v, chanfro=corda * 0.2, ocl=ocl_cordas, ext=corda * 0.5)
    for i in range(n + 1):
        t = i / n
        for f in faces:
            a, b = P(t, f), P(t, (f + 1) % 4)
            k.viga(a, b, barra, barra, slot, up=ax, ocl=False)
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        for f in faces:
            f2 = (f + 1) % 4
            if x_diag:
                k.viga(P(t0, f), P(t1, f2), barra, barra, slot, up=ax, ocl=False)
                k.viga(P(t0, f2), P(t1, f), barra, barra, slot, up=ax, ocl=False)
            elif (i + f) % 2 == 0:
                k.viga(P(t0, f), P(t1, f2), barra, barra, slot, up=ax, ocl=False)
            else:
                k.viga(P(t0, f2), P(t1, f), barra, barra, slot, up=ax, ocl=False)


def trelica_tri(k, p0, p1, larg, alt, n, slot, corda=0.2, barra=0.11, up=(0, 1, 0), ponta=1.0):
    """Treliça triangular (lança de guindaste): 2 cordas embaixo, 1 em cima.
    ponta: fator da seção no fim (afunila)."""
    p0 = np.asarray(p0, float)
    p1 = np.asarray(p1, float)
    ax = nz(p1 - p0)
    w = np.asarray(up, float)
    w = nz(w - ax * w.dot(ax))
    u = np.cross(w, ax)

    def P(t, ci):
        e = 1.0 + (ponta - 1.0) * t
        base = p0 + (p1 - p0) * t
        if ci == 0:
            return base + u * larg * 0.5 * e
        if ci == 1:
            return base - u * larg * 0.5 * e
        return base + w * alt * e

    for ci in range(3):
        k.viga(P(0, ci), P(1, ci), corda, corda, slot, up=w, chanfro=corda * 0.2, ext=corda * 0.5)
    for i in range(n + 1):
        t = i / n
        k.viga(P(t, 0), P(t, 1), barra, barra, slot, up=w, ocl=False)
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        a, b = (t0, t1) if i % 2 == 0 else (t1, t0)
        k.viga(P(a, 0), P(b, 2), barra, barra, slot, up=u, ocl=False)
        k.viga(P(a, 1), P(b, 2), barra, barra, slot, up=u, ocl=False)
        k.viga(P(a, 0), P(b, 1), barra, barra, slot, up=w, ocl=False)


def escada_marinheiro(k, base, altura, normal, larg=0.5, passo=0.4, slot="amarelo", gaiola=True, passo_aro=1.4, desde=2.4):
    """Escada de marinheiro encostada numa parede (normal = para fora da parede)."""
    base = np.asarray(base, float)
    n = nz(normal)
    up = np.array([0, 1.0, 0])
    lado = nz(np.cross(up, n))
    for s in (-1, 1):
        a = base + lado * s * larg * 0.5 + n * 0.2
        k.viga(a, a + up * altura, 0.07, 0.07, slot, up=n, ocl=False)
        k.viga(a - n * 0.18, a - n * 0.18 + up * 0.08, 0.05, 0.05, slot, up=n, ocl=False)
    y = passo * 0.5
    while y < altura:
        c = base + n * 0.2 + up * y
        k.viga(c - lado * larg * 0.5, c + lado * larg * 0.5, 0.045, 0.045, slot, up=n, ocl=False)
        y += passo
    if gaiola and altura > desde + 1.0:
        r = 0.38
        cen = base + n * (0.2 + r)
        y = desde
        aros = []
        while y < altura:
            aros.append(y)
            y += passo_aro
        sec = [(-0.03, -0.025), (0.03, -0.025), (0.03, 0.025), (-0.03, 0.025)]
        for y in aros:
            pts = [cen + up * y + lado * math.cos(a) * (larg * 0.5 + 0.02) * 1.0 + n * math.sin(a) * r
                   for a in np.linspace(math.pi, 0.0, 7)]
            pts = [cen + up * y + lado * (math.cos(a) * (r + 0.05)) + n * (math.sin(a) * r) for a in np.linspace(math.pi, 0.0, 7)]
            k.varrer(pts, sec, slot, up=(0, 1, 0), tampas=False)
        for a in np.linspace(math.pi * 0.9, math.pi * 0.1, 4):
            p = cen + lado * math.cos(a) * (r + 0.05) + n * math.sin(a) * r
            k.viga(p + up * desde, p + up * aros[-1], 0.05, 0.05, slot, up=n, ocl=False)


def guarda_corpo(k, pts, alt=1.1, slot="amarelo", passo=1.8, rodape=True, fechado=False):
    """Guarda-corpo: postes, corrimão, travessa intermediária e rodapé."""
    pts = [np.asarray(p, float) for p in pts]
    up = np.array([0, 1.0, 0])
    m = len(pts) if fechado else len(pts) - 1
    for i in range(m):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        L = np.linalg.norm(b - a)
        if L < 1e-3:
            continue
        d = nz(b - a)
        lat = nz(np.cross(up, d))
        k.viga(a + up * alt, b + up * alt, 0.07, 0.07, slot, up=up, ocl=False, ext=0.035)
        k.viga(a + up * alt * 0.5, b + up * alt * 0.5, 0.05, 0.05, slot, up=up, ocl=False)
        if rodape:
            k.viga(a + up * 0.08, b + up * 0.08, 0.025, 0.15, slot, up=up, ocl=False)
        np_ = max(1, int(round(L / passo)))
        for j in range(np_ + (0 if (fechado or i < m - 1) else 1)):
            p = a + (b - a) * (j / np_)
            k.viga(p, p + up * alt, 0.06, 0.06, slot, up=lat, ocl=False)


def luz_aviso(k, pos, up=(0, 1, 0), esc=1.0, slot="luz_vermelha", gaiola=True, rnd_fase=None, fixa=False):
    """Luz de aviso: base octogonal, lente facetada (emissiva) e gaiola de 3 hastes.
    A lente leva UV = (fase, < 0,5 pisca / > 0,5 acesa fixa)."""
    R = base_y(up)
    fase = hash01(*pos, 3) if rnd_fase is None else (rnd_fase * 0.37) % 1.0
    with k.em(pos, R):
        hex6 = [(math.cos(a) * 0.2 * esc, math.sin(a) * 0.2 * esc) for a in np.arange(6) * TAU / 6]
        k.prisma(hex6, 0.0, 0.12 * esc, "aco_escuro", b=0.025 * esc, ocl=False)
        perfil = [(0.15 * esc, 0.12 * esc), (0.15 * esc, 0.26 * esc), (0.11 * esc, 0.35 * esc), (0.0, 0.38 * esc)]
        k.revolucao(perfil, 6, slot, suave=False, ocl=False, rnd=(fase, 0.9 if fixa else 0.2))
        if gaiola:
            for a in (0.0, TAU / 3, 2 * TAU / 3):
                p = np.array([math.cos(a) * 0.19 * esc, 0.12 * esc, math.sin(a) * 0.19 * esc])
                k.viga(p, p + np.array([0, 0.3 * esc, 0]), 0.025 * esc, 0.025 * esc, "aco_escuro", ocl=False)
            k.caixa((0, 0.43 * esc, 0), (0.07 * esc, 0.02 * esc, 0.07 * esc), "aco_escuro", ocl=False)


def exaustor(k, pos, esc=1.0, slot="aco"):
    """Exaustor de telhado: base octogonal chanfrada, aletas e chapéu facetado."""
    with k.em(pos):
        oct8 = [(math.cos(a) * 0.7 * esc, math.sin(a) * 0.7 * esc) for a in np.arange(8) * TAU / 8 + TAU / 16]
        k.prisma(oct8, 0.0, 0.5 * esc, "aco_escuro", b=0.06 * esc)
        k.revolucao([(0.5 * esc, 0.5 * esc), (0.5 * esc, 0.95 * esc)], 8, slot, suave=False)
        for a in np.arange(6) * TAU / 6:
            p = np.array([math.cos(a), 0, math.sin(a)]) * 0.62 * esc
            k.viga(p + np.array([0, 0.55 * esc, 0]), p + np.array([0, 0.92 * esc, 0]), 0.03 * esc, 0.18 * esc, slot, up=(math.cos(a), 0, math.sin(a)), ocl=False)
        k.revolucao([(0.0, 0.92 * esc), (0.88 * esc, 0.92 * esc), (0.86 * esc, 1.0 * esc), (0.3 * esc, 1.22 * esc), (0.0, 1.25 * esc)], 8, slot, suave=False, quina=0.1 * esc)


def caixa_dagua(k, pos, esc=1.0, slot="oxido"):
    """Caixa d'água elevada: 4 pernas com contraventamento em X, plataforma,
    tanque de 12 lados com cintas, tampo cônico facetado e escada."""
    with k.em(pos):
        h = 4.0 * esc
        w = 1.5 * esc
        for sx in (-1, 1):
            for sz in (-1, 1):
                k.viga((sx * w, 0, sz * w), (sx * w * 0.85, h, sz * w * 0.85), 0.22 * esc, 0.22 * esc, "aco_escuro", chanfro=0.03 * esc)
        for (a, b) in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
            for (y0, y1) in ((0.3, h - 0.2),):
                f0, f1 = 1.0 - 0.15 * y0 / h, 1.0 - 0.15 * y1 / h
                k.viga((a[0] * w * f0, y0, a[1] * w * f0), (b[0] * w * f1, y1, b[1] * w * f1), 0.08 * esc, 0.08 * esc, "aco_escuro", ocl=False)
                k.viga((b[0] * w * f0, y0, b[1] * w * f0), (a[0] * w * f1, y1, a[1] * w * f1), 0.08 * esc, 0.08 * esc, "aco_escuro", ocl=False)
        oct8 = [(math.cos(a) * 2.0 * esc, math.sin(a) * 2.0 * esc) for a in np.arange(8) * TAU / 8 + TAU / 16]
        k.prisma(oct8, h, h + 0.2 * esc, "aco_escuro", b=0.04 * esc)
        r = 1.6 * esc
        perfil = [(r, h + 0.2 * esc), (r, h + 3.4 * esc)]
        k.revolucao(perfil, 12, slot, suave=False)
        for yy in (1.2, 2.6):
            anel_chanfrado(k, (0, h + yy * esc, 0), r, r + 0.07 * esc, 0, 0.16 * esc, "aco_escuro", seg=12, suave=False)
        k.revolucao([(r + 0.1 * esc, h + 3.4 * esc), (r + 0.1 * esc, h + 3.5 * esc), (0.25 * esc, h + 4.3 * esc), (0.0, h + 4.35 * esc)], 12, slot, suave=False, quina=0.15 * esc)
        guarda_corpo(k, [(math.cos(a) * 1.95 * esc, h + 0.2 * esc, math.sin(a) * 1.95 * esc) for a in np.arange(8) * TAU / 8 + TAU / 16], alt=0.9 * esc, slot="amarelo", passo=9, rodape=False, fechado=True)
        escada_marinheiro(k, (r + 0.05 * esc, h + 0.2 * esc, 0), 3.3 * esc, (1, 0, 0), larg=0.45 * esc, passo=0.5 * esc, gaiola=False)


def antena(k, base, altura, esc=1.0, luz=True, prato=False):
    """Mastro treliçado triangular afunilado com braços, prato e luz de aviso no topo."""
    base = np.asarray(base, float)
    larg = 0.9 * esc
    n = max(3, int(altura / (2.2 * esc)))
    topo = base + np.array([0, altura, 0])
    cantos = [np.array([math.cos(a), 0, math.sin(a)]) for a in (math.pi / 2, math.pi / 2 + TAU / 3, math.pi / 2 + 2 * TAU / 3)]

    def P(t, ci):
        w = larg * (1.0 - 0.6 * t)
        return base + (topo - base) * t + cantos[ci] * w * 0.5

    for ci in range(3):
        k.viga(P(0, ci), P(1, ci), 0.09 * esc, 0.09 * esc, "aco_escuro", up=(1, 0, 0), ocl=False)
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        for ci in range(3):
            c2 = (ci + 1) % 3
            k.viga(P(t0, ci), P(t1, c2) if i % 2 == 0 else P(t0, c2), 0.05 * esc, 0.05 * esc, "aco_escuro", ocl=False)
            if i % 2 == 1:
                k.viga(P(t0, c2), P(t1, ci), 0.05 * esc, 0.05 * esc, "aco_escuro", ocl=False)
    for t in (0.55, 0.8):
        c = base + (topo - base) * t
        k.viga(c - np.array([1.2 * esc, 0, 0]), c + np.array([1.2 * esc, 0, 0]), 0.08 * esc, 0.08 * esc, "aco_escuro", ocl=False)
        for s in (-1, 1):
            k.caixa(c + np.array([s * 1.2 * esc, -0.5 * esc, 0]), (0.06 * esc, 0.6 * esc, 0.12 * esc), "aco", ocl=False)
    if prato:
        c = base + (topo - base) * 0.42 + np.array([0, 0, 0.6 * esc])
        k.revolucao([(0.0, -0.05 * esc), (0.7 * esc, 0.12 * esc), (0.72 * esc, 0.2 * esc), (0.62 * esc, 0.18 * esc), (0.0, 0.05 * esc)], 10, "aco", c=c, R=rot_x(80), suave=False, quina=0.15 * esc)
        k.viga(c, c + np.array([0, 0, -0.6 * esc]), 0.06 * esc, 0.06 * esc, "aco_escuro", ocl=False)
    k.viga(topo, topo + np.array([0, 1.4 * esc, 0]), 0.06 * esc, 0.06 * esc, "aco", ocl=False)
    if luz:
        luz_aviso(k, topo + np.array([0, 1.4 * esc, 0]), esc=esc * 1.3)
        luz_aviso(k, base + (topo - base) * 0.55 + np.array([1.2 * esc, 0.1, 0]), esc=esc * 0.9, gaiola=False)
        luz_aviso(k, base + (topo - base) * 0.55 + np.array([-1.2 * esc, 0.1, 0]), esc=esc * 0.9, gaiola=False)


def hvac(k, pos, esc=1.0, giro=0.0):
    """Unidade de ar-condicionado de telhado: gabinete chanfrado, venezianas e dois ventiladores."""
    with k.em(pos, rot_y(giro)):
        k.caixa((0, 0.75 * esc, 0), (1.6 * esc, 0.75 * esc, 1.0 * esc), "painel", b=0.08 * esc)
        k.caixa((0, 0.1 * esc, 0), (1.7 * esc, 0.1 * esc, 1.1 * esc), "aco_escuro", b=0.03 * esc)
        for sx in (-0.8, 0.8):
            anel_chanfrado(k, (sx * esc, 1.5 * esc, 0), 0.5 * esc, 0.68 * esc, 0, 0.3 * esc, "aco_escuro", seg=8, suave=False)
            k.revolucao([(0.0, 1.38 * esc), (0.5 * esc, 1.38 * esc)], 8, "aco_escuro", c=(sx * esc, 0, 0), suave=False, ocl=False)
            for a in (0.0, 90.0):
                k.caixa((sx * esc, 1.62 * esc, 0), (0.55 * esc, 0.025 * esc, 0.03 * esc), "aco", R=rot_y(a + 45), ocl=False)
        for i in range(5):
            z = -0.8 + i * 0.4
            k.caixa((1.62 * esc, 0.75 * esc, z * esc), (0.06 * esc, 0.5 * esc, 0.03 * esc), "aco_escuro", R=rot_y(35), ocl=False)


def venezianas(k, x0, x1, y0, y1, z, n, slot="aco_escuro", fundo="painel"):
    """Painel de ventilação no plano da fachada (z para fora): fundo e aletas inclinadas."""
    k.poli([(x0, y0, z - 0.05), (x1, y0, z - 0.05), (x1, y1, z - 0.05), (x0, y1, z - 0.05)], fundo, normal=(0, 0, 1.0))
    p = (y1 - y0) / n
    for i in range(n):
        y = y0 + p * (i + 0.5)
        k.caixa(((x0 + x1) * 0.5, y, z + 0.05), ((x1 - x0) * 0.5, p * 0.42, 0.025), slot, R=rot_x(-40), ocl=False, sem=("-x", "+x"))


# =============================================================================
#  Prédios e blocos industriais (frente = +X, voltada para o viaduto;
#  +Z = lado que a câmera vê chegando; -X e -Z quase nunca aparecem)
# =============================================================================
QUADROS = {
    "+x": (np.column_stack([(0, 0, -1), (0, 1, 0), (1, 0, 0)]).astype(float), lambda hx, hz: (hx, 0, hz), 0),
    "+z": (np.column_stack([(1, 0, 0), (0, 1, 0), (0, 0, 1)]).astype(float), lambda hx, hz: (-hx, 0, hz), 1),
    "-x": (np.column_stack([(0, 0, 1), (0, 1, 0), (-1, 0, 0)]).astype(float), lambda hx, hz: (-hx, 0, -hz), 2),
    "-z": (np.column_stack([(-1, 0, 0), (0, 1, 0), (0, 0, -1)]).astype(float), lambda hx, hz: (hx, 0, -hz), 3),
}


def quadro(face, hx, hz, y0=0.0, c=(0, 0, 0)):
    R, org, fid = QUADROS[face]
    o = np.asarray(org(hx, hz), float) + np.array([c[0], y0 + c[1], c[2]])
    L = 2 * hz if face in ("+x", "-x") else 2 * hx
    return R, o, L, fid


def nucleo(k, hx, hz, H, recuo, frente=("+x", "+z"), c=(0, 0, 0), y0=0.0, slot="concreto", parapeito=1.2):
    """Miolo do bloco (atrás dos vidros) + laje de cobertura + platibanda dos lados de trás."""
    x1 = hx - (recuo + 0.03 if "+x" in frente else 0.0)
    z1 = hz - (recuo + 0.03 if "+z" in frente else 0.0)
    x0, z0 = -hx, -hz
    c = np.asarray(c, float)
    k.caixa(c + ((x0 + x1) * 0.5, y0 + H * 0.5, (z0 + z1) * 0.5), ((x1 - x0) * 0.5, H * 0.5, (z1 - z0) * 0.5), slot, sem=("-y",))
    k.poli([c + (x0 + 0.3, y0 + H + 0.03, z0 + 0.3), c + (x0 + 0.3, y0 + H + 0.03, z1 - 0.1), c + (x1 - 0.1, y0 + H + 0.03, z1 - 0.1),
            c + (x1 - 0.1, y0 + H + 0.03, z0 + 0.3)], "telhado", normal=(0, 1.0, 0))
    if parapeito > 0:
        if "-x" not in frente:
            k.caixa(c + (x0 + 0.2, y0 + H + parapeito * 0.5, (z0 + z1) * 0.5), (0.2, parapeito * 0.5, (z1 - z0) * 0.5), slot, b=0.05, sem=("-y",))
        if "-z" not in frente:
            k.caixa(c + ((x0 + x1) * 0.5, y0 + H + parapeito * 0.5, z0 + 0.2), ((x1 - x0) * 0.5, parapeito * 0.5, 0.2), slot, b=0.05, sem=("-y",))


def fachada(k, face, hx, hz, H, *, y0=0.0, c=(0, 0, 0), andar=3.6, baia=4.0, lod=0, chave=0, recuo=0.4,
            pilar=(0.8, 0.45), faixa=(1.0, 0.25), sp="concreto", sf="concreto", cego=0.0, mainel=True,
            parapeito=1.2, terreo=None, sem_pilar_canto=False, faixa_alt=None, travessa=False):
    """Fachada modular: pilares salientes, faixas de peitoril por andar, vidros
    rebaixados (recuo) com mainel, baias cegas com venezianas e térreo."""
    R, o, L, fid = quadro(face, hx, hz, y0, c)
    pw, pp = pilar
    fb, fp = faixa
    bch = 0.07 if lod == 0 else 0.0
    nb = max(1, int(round(L / baia)))
    bw = L / nb
    nf = max(1, int(round(H / andar)))
    fh = H / nf
    with k.em(o, R):
        # pilares
        for i in range(nb + 1):
            if sem_pilar_canto and i in (0, nb):
                continue
            w = pw * 1.35 if i in (0, nb) else pw
            xc = min(max(i * bw, w * 0.5), L - w * 0.5)
            k.caixa((xc, (H + parapeito) * 0.5, (pp - recuo) * 0.5), (w * 0.5, (H + parapeito) * 0.5, (pp + recuo) * 0.5), sp,
                    b=bch, sem=("-z", "-y"), rnd=hash01(chave, fid, i, 11))
        # faixas de peitoril (uma por andar) e platibanda
        for j in range(nf):
            if j == 0 and terreo:
                continue
            fbj = fb if faixa_alt is None else faixa_alt[j % len(faixa_alt)]
            k.caixa((L * 0.5, j * fh + fbj * 0.5, (fp - recuo) * 0.5), (L * 0.5, fbj * 0.5, (fp + recuo) * 0.5), sf,
                    b=bch * 0.8, sem=("-z", "+x", "-x") if lod else ("-z",), rnd=hash01(chave, fid, j, 12))
        if parapeito > 0:
            k.caixa((L * 0.5, H + parapeito * 0.5, (fp - recuo) * 0.5), (L * 0.5, parapeito * 0.5, (fp + recuo) * 0.5), sf, b=bch, sem=("-z", "-y"))
            if lod == 0:
                k.caixa((L * 0.5, H + parapeito + 0.06, (fp - recuo) * 0.5), (L * 0.5 + 0.05, 0.06, (fp + recuo) * 0.5 + 0.08), "aco_escuro", b=0.02, ocl=False)
        # vãos
        for i in range(nb):
            wl = pw * (1.35 if i == 0 else 1.0)
            wr = pw * (1.35 if i == nb - 1 else 1.0)
            xa = i * bw + wl * 0.5
            xb = (i + 1) * bw - wr * 0.5
            if i == 0:
                xa = wl
            if i == nb - 1:
                xb = L - wr
            for j in range(nf):
                fbj = fb if faixa_alt is None else faixa_alt[j % len(faixa_alt)]
                ya = j * fh + fbj
                yb = (j + 1) * fh
                zv = -recuo + 0.02
                if j == 0 and terreo:
                    terreo_baia(k, terreo, xa, xb, 0.0, fh, zv, lod, hash01(chave, fid, i, 5))
                    continue
                h1 = hash01(chave, fid, i, j)
                h2 = hash01(chave, fid, i, j, 7)
                if hash01(chave, fid, i, j, 3) < cego:
                    if lod == 0:
                        venezianas(k, xa, xb, ya, yb, zv, max(3, int((yb - ya) / 0.45)))
                    else:
                        k.poli([(xa, ya, zv), (xb, ya, zv), (xb, yb, zv), (xa, yb, zv)], "painel", normal=(0, 0, 1.0))
                    continue
                k.poli([(xa, ya, zv), (xb, ya, zv), (xb, yb, zv), (xa, yb, zv)], "janela", rnd=(h1, h2), normal=(0, 0, 1.0))
                if lod == 0 and mainel:
                    k.caixa(((xa + xb) * 0.5, (ya + yb) * 0.5, zv + 0.06), (0.05, (yb - ya) * 0.5, 0.06), "aco_escuro", sem=("-z",), ocl=False)
                    if travessa:
                        k.caixa(((xa + xb) * 0.5, ya + (yb - ya) * 0.72, zv + 0.05), ((xb - xa) * 0.5, 0.04, 0.05), "aco_escuro", sem=("-z", "-x", "+x"), ocl=False)
    return nb, nf, bw, fh


def terreo_baia(k, tipo, xa, xb, ya, yb, zv, lod, h):
    """Térreo: portão de enrolar com moldura zebrada, ou entrada iluminada."""
    if tipo == "portas" and h < 0.7:
        top = ya + (yb - ya) * 0.86
        k.poli([(xa + 0.1, ya, zv - 0.15), (xb - 0.1, ya, zv - 0.15), (xb - 0.1, top, zv - 0.15), (xa + 0.1, top, zv - 0.15)], "painel", normal=(0, 0, 1.0))
        if lod == 0:
            n = int((top - ya) / 0.62)
            for i in range(n):
                y = ya + (i + 0.5) * (top - ya) / n
                k.caixa(((xa + xb) * 0.5, y, zv - 0.12), ((xb - xa) * 0.5 - 0.1, 0.04, 0.04), "aco_escuro", sem=("-z", "-x", "+x"), ocl=False)
            for x in (xa + 0.05, xb - 0.05):
                k.caixa((x, (ya + top) * 0.5, zv + 0.05), (0.12, (top - ya) * 0.5, 0.1), "faixa", b=0.02)
            k.caixa(((xa + xb) * 0.5, top + 0.12, zv + 0.05), ((xb - xa) * 0.5, 0.12, 0.1), "faixa", b=0.02)
        k.caixa(((xa + xb) * 0.5, yb - 0.25, zv + 0.25), (0.35, 0.08, 0.22), "luz_quente", ocl=False)
    else:
        k.poli([(xa, ya + 0.6, zv), (xb, ya + 0.6, zv), (xb, yb, zv), (xa, yb, zv)], "janela", rnd=(h, 0.9), normal=(0, 0, 1.0))
        k.caixa(((xa + xb) * 0.5, ya + 0.3, zv + 0.1), ((xb - xa) * 0.5, 0.3, 0.12), "aco_escuro", b=0.03 if lod == 0 else 0.0)


def escada_incendio(k, face, hx, hz, x0, x1, H, andar, pp, c=(0, 0, 0)):
    """Escada de incêndio externa: patamares em grade, lances alternados,
    mãos-francesas e guarda-corpos."""
    R, o, L, fid = quadro(face, hx, hz, 0.0, c)
    nf = max(1, int(round(H / andar)))
    fh = H / nf
    zb = pp + 0.05
    with k.em(o, R):
        for j in range(1, nf):
            y = j * fh
            k.caixa(((x0 + x1) * 0.5, y - 0.06, zb + 0.65), ((x1 - x0) * 0.5, 0.06, 0.65), "aco_escuro", ocl=False)
            guarda_corpo(k, [(x0, y, zb + 1.3), (x1, y, zb + 1.3)], alt=1.0, slot="aco_escuro", passo=2.2, rodape=False)
            for x in (x0 + 0.25, x1 - 0.25):
                k.viga((x, y - 0.1, zb + 1.25), (x, y - 1.1, zb + 0.02), 0.09, 0.09, "aco_escuro", ocl=False)
            ya = (j - 1) * fh
            xa, xb = (x0 + 0.4, x1 - 0.4) if j % 2 else (x1 - 0.4, x0 + 0.4)
            k.viga((xa, ya, zb + 0.65), (xb, y - 0.1, zb + 0.65), 1.0, 0.1, "aco_escuro", ocl=False)
            k.viga((xa, ya + 0.15, zb + 1.18), (xb, y + 0.05, zb + 1.18), 0.06, 0.25, "aco_escuro", ocl=False)
            k.viga((xa, ya + 1.0, zb + 1.18), (xb, y + 1.0, zb + 1.18), 0.05, 0.05, "amarelo", ocl=False)


def duto_vertical(k, face, hx, hz, xc, y0, y1, w, d, pp, c=(0, 0, 0), slot="aco", lod=0):
    """Duto retangular externo correndo pela fachada, com cintas e suportes."""
    R, o, L, fid = quadro(face, hx, hz, 0.0, c)
    with k.em(o, R):
        zc = pp + 0.15 + d * 0.5
        k.caixa((xc, (y0 + y1) * 0.5, zc), (w * 0.5, (y1 - y0) * 0.5, d * 0.5), slot, b=0.06 if lod == 0 else 0.0)
        if lod == 0:
            y = y0 + 1.5
            while y < y1 - 0.5:
                k.caixa((xc, y, zc), (w * 0.5 + 0.06, 0.08, d * 0.5 + 0.06), "aco_escuro", b=0.02, ocl=False)
                k.caixa((xc, y - 0.4, (pp + 0.15) * 0.5), (w * 0.35, 0.06, (pp + 0.15) * 0.5), "aco_escuro", ocl=False)
                y += 3.0
            # curva no topo entrando na fachada
            k.caixa((xc, y1 + d * 0.5, zc * 0.5), (w * 0.5, d * 0.5, zc * 0.5 + d * 0.25), slot, b=0.06)


def passarela(k, face, hx, hz, x0, x1, y, pp, c=(0, 0, 0)):
    """Passarela de grade em balanço ao longo da fachada, com mãos-francesas e guarda-corpo."""
    R, o, L, fid = quadro(face, hx, hz, 0.0, c)
    with k.em(o, R):
        zb = pp + 0.02
        k.caixa(((x0 + x1) * 0.5, y - 0.07, zb + 0.6), ((x1 - x0) * 0.5, 0.07, 0.6), "aco_escuro", ocl=False)
        k.caixa(((x0 + x1) * 0.5, y - 0.22, zb + 1.18), ((x1 - x0) * 0.5, 0.1, 0.03), "amarelo", ocl=False)
        guarda_corpo(k, [(x0, y, zb + 1.18), (x1, y, zb + 1.18)], alt=1.05, slot="amarelo", passo=1.8)
        n = max(2, int((x1 - x0) / 3.0))
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            k.viga((x, y - 0.12, zb + 1.1), (x, y - 1.0, zb), 0.1, 0.1, "aco_escuro", ocl=False)


def telhado_lod(k, itens):
    """Itens de telhado simplificados para o LOD (caixas chanfradas sem detalhe)."""
    for (c, meia, slot) in itens:
        k.caixa(c, meia, slot)


def predio_0(k, lod):
    """Bloco operário: 8 andares, térreo com portões, escada de incêndio,
    caixa d'água, exaustores e antena."""
    hx, hz, H = 9.0, 13.0, 28.0
    rec = 0.42
    nucleo(k, hx, hz, H, rec)
    fachada(k, "+x", hx, hz, H, andar=3.5, baia=3.7, lod=lod, chave=0, terreo="portas", cego=0.1, recuo=rec)
    fachada(k, "+z", hx, hz, H, andar=3.5, baia=3.6, lod=lod, chave=1, cego=0.25, recuo=rec, terreo="loja")
    if lod == 0:
        escada_incendio(k, "+x", hx, hz, 15.2, 21.8, H, 3.5, 0.45)
        caixa_dagua(k, (-4.5, H, -7.5), 1.0)
        for p in ((2.0, H, -8.5), (5.0, H, -8.5)):
            exaustor(k, p, 1.0)
        k.caixa((-3.0, H + 1.6, 3.5), (2.2, 1.6, 2.6), "concreto", b=0.08)
        k.caixa((-0.75, H + 1.1, 3.5), (0.05, 1.0, 0.6), "aco_escuro", ocl=False)
        hvac(k, (4.5, H, 1.5), 1.0, 90)
        antena(k, (-5.5, H + 3.2, 4.5), 12.0, prato=True)
        k.caixa((-5.5, H + 3.25, 4.5), (0.9, 0.05, 0.9), "aco_escuro", ocl=False)
    else:
        telhado_lod(k, [((-4.5, H + 2.5, -7.5), (1.6, 2.5, 1.6), "oxido"), ((-3.0, H + 1.6, 3.5), (2.2, 1.6, 2.6), "concreto"),
                        ((4.5, H + 0.8, 1.5), (1.0, 0.8, 1.6), "painel"), ((-5.5, H + 9.0, 4.5), (0.15, 6.0, 0.15), "aco_escuro")])
        luz_aviso(k, (-5.5, H + 15.0, 4.5), esc=1.3, gaiola=False)


def predio_1(k, lod):
    """Torre administrativa escalonada: três corpos recuados, nervuras nos
    cantos, coroa com antena e luzes."""
    rec = 0.4
    blocos = [(11.0, 11.0, 0.0, 21.6, 3.6, 4.4), (8.0, 8.0, 21.6, 18.0, 3.6, 4.0), (5.5, 5.5, 39.6, 10.8, 3.6, 3.7)]
    for bi, (hx, hz, y0, H, an, ba) in enumerate(blocos):
        nucleo(k, hx, hz, H, rec, y0=y0, slot="concreto", parapeito=1.0 if lod == 0 else 0.0)
        for face in ("+x", "+z"):
            fachada(k, face, hx, hz, H, y0=y0, andar=an, baia=ba, lod=lod, chave=10 + bi * 3 + (face == "+z"),
                    recuo=rec, pilar=(0.9, 0.6), faixa=(1.1, 0.3), sp="concreto", sf="painel" if bi == 1 else "concreto",
                    cego=0.08, parapeito=1.0, terreo="loja" if bi == 0 else None)
        if lod == 0 and bi < 2:
            # nervuras (lâminas verticais) nos cantos da frente
            for (sx, sz) in ((1, 1), (1, -1), (-1, 1)):
                k.caixa((sx * (hx + 0.35), y0 + H * 0.5 + 0.5, sz * (hz + 0.35)), (0.18, H * 0.5 + 0.5, 0.75), "aco_escuro", b=0.05,
                        R=rot_y(45 if sx * sz > 0 else -45))
    yt = 39.6 + 10.8
    if lod == 0:
        k.caixa((0, yt + 1.5, 0), (3.0, 1.5, 3.0), "concreto", b=0.1)
        hvac(k, (-5.0, 21.6, 5.5), 1.0, 90)
        for p in ((5.5, 21.6, 5.5), (-6.0, 21.6, -5.5), (3.0, 39.6, 6.0)):
            exaustor(k, p, 1.0)
        antena(k, (0, yt + 3.0, 0), 16.0, esc=1.3, prato=True)
        for (sx, sz) in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
            luz_aviso(k, (sx * 5.2, yt + 1.05, sz * 5.2), esc=1.2, gaiola=False)
    else:
        telhado_lod(k, [((0, yt + 1.5, 0), (3.0, 1.5, 3.0), "concreto"), ((0, yt + 11.0, 0), (0.25, 8.0, 0.25), "aco_escuro")])
        luz_aviso(k, (0, yt + 19.0, 0), esc=1.6, gaiola=False)


def predio_2(k, lod):
    """Galpão fabril de cobertura em dente de serra (vidro virado para +Z),
    fachada de chapa nervurada, portões zebrados, duto e chaminé curta."""
    hx, hz, H = 12.0, 20.0, 12.0
    # paredes (miolo) e base de concreto
    k.caixa((0, H * 0.5, 0), (hx - 0.15, H * 0.5, hz - 0.15), "painel", sem=("-y",))
    k.caixa((0, 0.6, 0), (hx, 0.6, hz), "concreto", b=0.06 if lod == 0 else 0.0, sem=("-y",))
    # dentes de serra: cumeeiras ao longo de X
    nd = 5
    pz = 2 * hz / nd
    hd = 4.5
    Rd = np.column_stack([(0, 0, 1.0), (1.0, 0, 0), (0, 1.0, 0)])
    for i in range(nd):
        z0 = -hz + i * pz
        k.prisma([(z0, H), (z0 + pz, H), (z0 + pz, H + hd)], -hx, hx, "telhado", R=Rd, b=0.0)
        # vidraça vertical (voltada para +Z)
        zg = z0 + pz + 0.03
        nv = 8 if lod == 0 else 4
        for j in range(nv):
            xa = -hx + 0.6 + j * (2 * hx - 1.2) / nv
            xb = xa + (2 * hx - 1.2) / nv
            k.poli([(xa, H + 0.4, zg), (xb, H + 0.4, zg), (xb, H + hd - 0.35, zg), (xa, H + hd - 0.35, zg)], "janela",
                   rnd=(hash01(20, i, j), hash01(20, i, j, 1)), normal=(0, 0, 1.0))
            if lod == 0:
                k.caixa((xb, H + hd * 0.5, zg + 0.05), (0.06, hd * 0.5 - 0.2, 0.06), "aco_escuro", sem=("-z",), ocl=False)
        if lod == 0:
            k.caixa((0, H + 0.2, zg + 0.05), (hx, 0.2, 0.1), "aco_escuro", b=0.03, ocl=False)
            k.caixa((0, H + hd - 0.15, zg + 0.08), (hx + 0.1, 0.15, 0.15), "aco_escuro", b=0.04, ocl=False)
            # costuras da telha ao longo do caimento
            for j in range(11):
                x = -hx + 1.0 + j * (2 * hx - 2.0) / 10
                k.viga((x, H + 0.06, z0 + 0.2), (x, H + hd - 0.06, z0 + pz - 0.05), 0.08, 0.1, "aco_escuro", ocl=False)
            # calha no vale
            k.caixa((0, H + 0.15, z0 + 0.1), (hx + 0.2, 0.18, 0.28), "aco", b=0.04, ocl=False)
            exaustor(k, (hx * 0.45, H + hd * 0.4, z0 + pz * 0.4), 0.8)
    # fachada da frente (+X): chapa nervurada, faixa de janelas, dois portões
    with k.em((hx - 0.15, 0, 0), np.column_stack([(0, 0, -1.0), (0, 1.0, 0), (1.0, 0, 0)])):
        L = 2 * hz
        portas = [(-12.0, 6.5), (6.0, 6.5)]
        if lod == 0:
            z = -hz + 0.5
            while z < hz:
                livre = all(not (abs((z) - (p + w * 0.5)) < w * 0.5 + 0.4) for p, w in portas)
                if livre:
                    k.caixa((z + hz, 1.2 + (H - 1.2 - 3.0) * 0.5, 0.06), (0.07, (H - 1.2 - 3.0) * 0.5, 0.07), "painel", sem=("-z", "-y"), ocl=False)
                z += 0.9
            for zc in np.linspace(0.2, L - 0.2, 6):
                k.caixa((zc, H * 0.5, 0.2), (0.3, H * 0.5 + 0.2, 0.2), "aco_escuro", b=0.05, sem=("-z",))
        # faixa de janelas alta
        nj = 14 if lod == 0 else 7
        for j in range(nj):
            xa = 0.4 + j * (L - 0.8) / nj
            xb = xa + (L - 0.8) / nj
            k.poli([(xa, H - 2.8, 0.03), (xb, H - 2.8, 0.03), (xb, H - 0.8, 0.03), (xa, H - 0.8, 0.03)], "janela",
                   rnd=(hash01(21, j), hash01(21, j, 2)), normal=(0, 0, 1.0))
            if lod == 0:
                k.caixa((xb, H - 1.8, 0.08), (0.05, 1.0, 0.05), "aco_escuro", sem=("-z",), ocl=False)
        k.caixa((L * 0.5, H - 2.95, 0.12), (L * 0.5, 0.15, 0.14), "aco_escuro", b=0.03 if lod == 0 else 0.0, sem=("-z",))
        k.caixa((L * 0.5, H - 0.6, 0.12), (L * 0.5, 0.2, 0.14), "aco_escuro", b=0.03 if lod == 0 else 0.0, sem=("-z",))
        for (p, w) in portas:
            x0, x1 = p + hz, p + hz + w
            terreo_baia(k, "portas", x0, x1, 1.2, 7.8, 0.0, lod, 0.1)
            if lod == 0:
                # marquise inclinada sobre o portão
                k.caixa(((x0 + x1) * 0.5, 7.9, 0.9), (w * 0.5 + 0.4, 0.08, 0.9), "aco_escuro", b=0.03, R=rot_x(-8))
                for x in (x0 - 0.2, x1 + 0.2):
                    k.viga((x, 7.4, 0.05), (x, 7.95, 1.7), 0.08, 0.08, "aco_escuro", ocl=False)
        if lod == 0:
            # duto horizontal ao longo da fachada
            k.caixa((L * 0.5, 9.4 - 3.0, 0.9), (L * 0.5 - 1.5, 0.55, 0.55), "aco", b=0.07)
            for zc in np.linspace(2.0, L - 2.0, 9):
                k.caixa((zc, 9.4 - 3.0, 0.9), (0.08, 0.62, 0.62), "aco_escuro", b=0.02, ocl=False)
                k.viga((zc, 9.4 - 3.0 - 0.55, 0.05), (zc, 9.4 - 3.0 - 0.55, 1.5), 0.1, 0.1, "aco_escuro", ocl=False)
    # lateral +Z (a que a câmera vê chegando): chapa e janelas
    with k.em((-hx, 0, hz - 0.15), np.column_stack([(1.0, 0, 0), (0, 1.0, 0), (0, 0, 1.0)])):
        L = 2 * hx
        nj = 8 if lod == 0 else 4
        for j in range(nj):
            xa = 0.6 + j * (L - 1.2) / nj
            xb = xa + (L - 1.2) / nj
            k.poli([(xa, 4.0, 0.03), (xb, 4.0, 0.03), (xb, 7.0, 0.03), (xa, 7.0, 0.03)], "janela",
                   rnd=(hash01(22, j), hash01(22, j, 2)), normal=(0, 0, 1.0))
            if lod == 0:
                k.caixa((xb, 5.5, 0.08), (0.05, 1.5, 0.05), "aco_escuro", sem=("-z",), ocl=False)
        k.caixa((L * 0.5, 3.85, 0.12), (L * 0.5, 0.15, 0.14), "aco_escuro", sem=("-z",))
        k.caixa((L * 0.5, 7.15, 0.12), (L * 0.5, 0.15, 0.14), "aco_escuro", sem=("-z",))
        if lod == 0:
            for x in np.arange(0.5, L, 0.9):
                if not (3.6 < 0 < 7.2):
                    k.caixa((x, 9.6, 0.06), (0.07, 2.4, 0.07), "painel", sem=("-z",), ocl=False)
                    k.caixa((x, 2.35, 0.06), (0.07, 1.15, 0.07), "painel", sem=("-z",), ocl=False)
    # chaminé curta de exaustão com cintas
    cx, cz = -hx + 2.5, -hz + 3.0
    perfil = [(1.3, 0.0), (1.3, 1.0), (1.05, 1.3), (1.05, 24.0), (1.25, 24.2), (1.25, 25.0), (0.9, 25.0)]
    k.revolucao(perfil, 12, "concreto", c=(cx, 0, cz), suave=False, quina=0.4)
    k.revolucao([(0.9, 25.0), (0.9, 24.0)], 12, "brasa", c=(cx, 0, cz), suave=False, ocl=False)
    if lod == 0:
        for y in (8.0, 14.0, 20.0):
            anel_chanfrado(k, (cx, y, cz), 1.05, 1.18, 0, 0.35, "oxido", seg=12, suave=False)
        luz_aviso(k, (cx + 1.0, 25.0, cz), esc=1.1)
        escada_marinheiro(k, (cx, 1.3, cz + 1.05), 22.6, (0, 0, 1), passo=0.6, passo_aro=2.0)


def predio_3(k, lod):
    """Bloco de utilidades: dutos verticais externos, faixas de venezianas,
    passarelas em dois níveis e ventiladores de resfriamento no telhado."""
    hx, hz, H = 8.0, 9.0, 26.0
    rec = 0.35
    nucleo(k, hx, hz, H, rec)
    fachada(k, "+x", hx, hz, H, andar=4.33, baia=3.0, lod=lod, chave=30, recuo=rec, cego=0.45, sf="aco_escuro",
            faixa=(1.3, 0.3), pilar=(0.7, 0.5))
    fachada(k, "+z", hx, hz, H, andar=4.33, baia=3.2, lod=lod, chave=31, recuo=rec, cego=0.3, sf="aco_escuro",
            faixa=(1.3, 0.3), pilar=(0.7, 0.5), terreo="portas")
    duto_vertical(k, "+x", hx, hz, 4.0, 0.0, H - 0.5, 2.0, 1.2, 0.5, lod=lod)
    duto_vertical(k, "+x", hx, hz, 13.0, 4.0, H - 0.5, 1.6, 1.0, 0.5, slot="oxido", lod=lod)
    if lod == 0:
        passarela(k, "+z", hx, hz, 0.6, 2 * hx - 0.6, 8.66, 0.5)
        passarela(k, "+z", hx, hz, 0.6, 2 * hx - 0.6, 17.33, 0.5)
        escada_marinheiro(k, (hx + 0.5, H - 8.0, -hz + 2.0), 9.2, (1, 0, 0), passo=0.45)
        for (x, z) in ((-3.5, -4.0), (-3.5, 3.5), (3.0, -4.0), (3.0, 3.5)):
            anel_chanfrado(k, (x, H, z), 1.25, 1.55, 0.0, 1.3, "aco_escuro", seg=8, suave=False)
            k.revolucao([(0.0, H + 0.9), (1.25, H + 0.9)], 8, "aco_escuro", suave=False, c=(x, 0, z), ocl=False)
            for a in (0.0, 60.0, 120.0):
                k.caixa((x, H + 1.15, z), (1.3, 0.03, 0.05), "aco", R=rot_y(a), ocl=False)
            k.caixa((x, H + 1.0, z), (0.3, 0.12, 0.3), "aco", b=0.03, ocl=False)
        # feixe de tubos saindo pela platibanda
        for i, r in enumerate((0.35, 0.28, 0.22)):
            zt = -6.0 + i * 0.9
            tubo(k, (hx + 0.6, H - 6.0, zt), (hx + 0.6, H + 2.0, zt), r, "oxido" if i == 1 else "aco")
            tubo(k, (hx + 0.6, H + 2.0, zt), (hx - 3.0, H + 2.0, zt), r, "oxido" if i == 1 else "aco")
            flange(k, (hx + 0.6, H - 2.0, zt), (0, 1, 0), r, r + 0.12, 0.12)
        k.caixa((hx - 1.0, H + 1.0, -5.1), (0.15, 1.0, 1.6), "aco_escuro", ocl=False)
    else:
        telhado_lod(k, [((x, H + 0.65, z), (1.4, 0.65, 1.4), "aco_escuro") for (x, z) in ((-3.5, -4.0), (-3.5, 3.5), (3.0, -4.0), (3.0, 3.5))])


def predio_4(k, lod):
    """Torre de controle esbelta: fuste com pilares de canto e janelas em
    fenda, cabine em balanço com vidro inclinado, antena com prato."""
    hx = hz = 5.0
    H = 42.0
    rec = 0.35
    nucleo(k, hx, hz, H, rec, parapeito=0.0)
    for face, ch in (("+x", 40), ("+z", 41)):
        fachada(k, face, hx, hz, H, andar=3.5, baia=2.5, lod=lod, chave=ch, recuo=rec, pilar=(0.9, 0.5), faixa=(1.6, 0.25),
                cego=0.05, parapeito=0.0, mainel=False)
    # cabine de controle em balanço (vidro inclinado para fora)
    yb = H
    hb = 6.0
    k.caixa((0, yb + 0.5, 0), (7.2, 0.5, 7.2), "concreto", b=0.12 if lod == 0 else 0.0)
    k.caixa((0, yb + hb + 0.4, 0), (7.6, 0.4, 7.6), "aco_escuro", b=0.1 if lod == 0 else 0.0)
    k.caixa((0, yb + hb * 0.5 + 0.5, 0), (6.4, hb * 0.5 - 0.1, 6.4), "aco_escuro")
    nseg = 5 if lod == 0 else 2
    for fi in range(4):
        R = rot_y(90 * fi)
        with k.em((0, 0, 0), R):
            for j in range(nseg):
                xa = -6.6 + j * 13.2 / nseg
                xb = xa + 13.2 / nseg
                p = [(xa * 1.0, yb + 1.0, 6.45), (xb, yb + 1.0, 6.45), (xb * 1.06, yb + hb, 7.15), (xa * 1.06, yb + hb, 7.15)]
                k.poli(p, "janela", rnd=(hash01(42, fi, j), 0.2), normal=nz((0, -0.1, 1.0)))
                if lod == 0:
                    k.viga((xb, yb + 1.0, 6.5), (xb * 1.06, yb + hb, 7.2), 0.12, 0.12, "aco_escuro", up=(0, 0, 1), ocl=False)
            if lod == 0:
                k.caixa((0, yb + 1.0, 6.55), (6.8, 0.12, 0.15), "aco_escuro", ocl=False)
    # mãos-francesas da cabine
    if lod == 0:
        for (sx, sz) in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
            k.viga((sx * hx * 0.9, H - 6.0, sz * hz * 0.9), (sx * 6.8, yb, sz * 6.8), 0.5, 0.5, "concreto", chanfro=0.08)
        antena(k, (2.0, yb + hb + 0.8, -2.0), 14.0, esc=1.2, prato=True)
        hvac(k, (-3.0, yb + hb + 0.8, 3.0), 0.9, 0)
        for (sx, sz) in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
            luz_aviso(k, (sx * 7.3, yb + hb + 0.8, sz * 7.3), esc=1.2)
    else:
        telhado_lod(k, [((2.0, yb + hb + 8.0, -2.0), (0.25, 7.2, 0.25), "aco_escuro")])
        luz_aviso(k, (2.0, yb + hb + 15.4, -2.0), esc=1.6, gaiola=False)


def predio_5(k, lod):
    """Oficina em L: bloco baixo com escada de incêndio e letreiro, torre de
    escada com fenda de vidro, unidades de ar no telhado."""
    hx, hz, H = 8.0, 12.0, 17.5
    rec = 0.4
    nucleo(k, hx, hz, H, rec)
    fachada(k, "+x", hx, hz, H, andar=3.5, baia=4.0, lod=lod, chave=50, recuo=rec, terreo="portas", sf="painel", cego=0.15)
    fachada(k, "+z", hx, hz, H, andar=3.5, baia=4.0, lod=lod, chave=51, recuo=rec, sf="painel", cego=0.2)
    # torre de escada (fundo, canto -X -Z): fenda vertical de vidro
    tc = (-hx + 0.5, 0, -hz - 3.5)
    thx, thz, tH = 4.5, 4.0, 30.0
    k.caixa((tc[0], tH * 0.5, tc[2]), (thx, tH * 0.5, thz), "concreto", b=0.1 if lod == 0 else 0.0, sem=("-y",))
    with k.em((tc[0] + thx, 0, tc[2]), np.column_stack([(0, 0, -1.0), (0, 1.0, 0), (1.0, 0, 0)])):
        for j in range(8):
            ya = 2.0 + j * 3.5
            k.poli([(-1.0, ya, 0.02), (1.0, ya, 0.02), (1.0, ya + 2.6, 0.02), (-1.0, ya + 2.6, 0.02)], "janela",
                   rnd=(hash01(55, j), 0.1), normal=(0, 0, 1.0))
        k.caixa((-1.4, tH * 0.5, 0.25), (0.35, tH * 0.5, 0.3), "concreto", b=0.06 if lod == 0 else 0.0, sem=("-z",))
        k.caixa((1.4, tH * 0.5, 0.25), (0.35, tH * 0.5, 0.3), "concreto", b=0.06 if lod == 0 else 0.0, sem=("-z",))
    k.caixa((tc[0], tH + 0.4, tc[2]), (thx + 0.2, 0.4, thz + 0.2), "aco_escuro", b=0.08 if lod == 0 else 0.0)
    # letreiro (moldura com faixa emissiva) no alto da frente
    with k.em((hx + 0.6, H + 1.2, 0)):
        k.caixa((0, 1.6, 0), (0.25, 1.6, 7.0), "aco_escuro", b=0.06 if lod == 0 else 0.0)
        k.caixa((0.3, 1.6, 0), (0.05, 1.15, 6.5), "emblema", ocl=False)
        if lod == 0:
            for z in (-5.0, 0.0, 5.0):
                k.viga((-0.2, -1.2, z), (-0.2, 1.6, z), 0.18, 0.18, "aco_escuro", ocl=False)
                k.viga((-0.2, 0.3, z), (-2.5, -1.2, z), 0.12, 0.12, "aco_escuro", ocl=False)
    if lod == 0:
        escada_incendio(k, "+z", hx, hz, 1.0, 7.5, H, 3.5, 0.45)
        hvac(k, (-2.0, H, -5.0), 1.0, 0)
        hvac(k, (-2.0, H, 2.0), 1.0, 0)
        exaustor(k, (3.5, H, -8.0), 1.0)
        exaustor(k, (3.5, H, 7.0), 1.0)
        luz_aviso(k, (tc[0] + 3.5, tH + 0.8, tc[2] + 3.0), esc=1.2)
        antena(k, (tc[0] - 2.0, tH + 0.8, tc[2] - 1.5), 8.0, esc=0.9)
    else:
        telhado_lod(k, [((-2.0, H + 0.8, -5.0), (1.6, 0.8, 1.0), "painel"), ((-2.0, H + 0.8, 2.0), (1.6, 0.8, 1.0), "painel")])

# =============================================================================
#  Torre de resfriamento hiperbólica
# =============================================================================
def torre_resfr(k, lod):
    """Casca hiperbólica (40 lados, lisa ao redor), nervuras externas
    chanfradas, anéis de enrijecimento, bocal com borda, anel de apoio sobre
    pilares em X, bacia e tubo de entrada."""
    H, yb = 68.0, 7.0
    rt, yt, cc = 12.0, 52.0, 42.36
    esp = 0.6

    def ro(y):
        return rt * math.sqrt(1.0 + ((y - yt) / cc) ** 2)

    seg = 40 if lod == 0 else 20
    ys = list(np.linspace(yb + 1.4, H - 1.2, 12 if lod == 0 else 6))
    ext = [(ro(y), y) for y in ys]
    inn = [(ro(y) - esp, y) for y in ys[::-1]]
    rH = ro(H)
    perfil = ([(ro(yb) - esp - 0.2, yb), (ro(yb) + 0.45, yb), (ro(yb) + 0.45, yb + 1.0), (ro(yb + 1.4), yb + 1.4)] + ext[1:] +
              [(rH + 0.5, H - 0.7), (rH + 0.5, H + 0.2), (rH + 0.2, H + 0.5), (rH - esp - 0.15, H + 0.5), (rH - esp - 0.15, H - 0.5)] +
              inn[1:-1] + [(ro(yb + 1.4) - esp, yb + 1.4), (ro(yb) - esp - 0.2, yb + 0.6)])
    k.revolucao(perfil, seg, "concreto_claro", suave=True, fechar=True, quinas_suaves=25.0, quina=0.45)
    # nervuras externas (seguem a hipérbole)
    nn = 20 if lod == 0 else 10
    npts = 9 if lod == 0 else 4
    sec = [(-0.28, -0.15), (0.28, -0.15), (0.28, 0.18), (0.14, 0.34), (-0.14, 0.34), (-0.28, 0.18)] if lod == 0 else \
          [(-0.28, -0.15), (0.28, -0.15), (0.28, 0.3), (-0.28, 0.3)]
    for i in range(nn):
        a = (i + 0.5) * TAU / nn
        d = np.array([math.cos(a), 0, math.sin(a)])
        pts = [d * (ro(y) + 0.12) + np.array([0, y, 0]) for y in np.linspace(yb + 1.6, H - 1.0, npts)]
        k.varrer(pts, sec, "concreto_claro", up=d, rnd=hash01(70, i))
    if lod == 0:
        for y in (H - 9.0, H - 20.0):
            r = ro(y)
            anel_chanfrado(k, (0, y, 0), r - 0.1, r + 0.42, 0.0, 0.7, "concreto_claro", seg=seg, suave=True)
    # pilares em X sob o anel de apoio
    npar = 20 if lod == 0 else 10
    rb = ro(yb) - 0.25
    rg = 19.6
    for i in range(npar):
        a0 = i * TAU / npar
        a1 = (i + 1) * TAU / npar
        pa = np.array([math.cos(a0) * rg, 0.8, math.sin(a0) * rg])
        pb = np.array([math.cos(a1) * rg, 0.8, math.sin(a1) * rg])
        ta = np.array([math.cos(a0) * rb, yb + 0.1, math.sin(a0) * rb])
        tb = np.array([math.cos(a1) * rb, yb + 0.1, math.sin(a1) * rb])
        k.viga(pa, tb, 0.75, 0.75, "concreto_claro", up=(math.cos(a0), 0, math.sin(a0)), chanfro=0.12 if lod == 0 else 0.0)
        k.viga(pb, ta, 0.75, 0.75, "concreto_claro", up=(math.cos(a1), 0, math.sin(a1)), chanfro=0.12 if lod == 0 else 0.0)
    # sapata anelar, bacia e espelho quente
    anel_chanfrado(k, (0, 0, 0), rg - 1.0, rg + 1.0, -0.6, 0.8, "concreto", seg=seg, suave=True)
    k.revolucao([(rg + 2.6, -0.8), (rg + 2.6, 1.3), (rg + 2.3, 1.6), (rg + 1.4, 1.6), (rg + 1.4, -0.5)], seg, "concreto", suave=True, quina=0.45)
    k.revolucao([(0.0, 0.35), (rg + 1.4, 0.35)], seg // 2, "brasa", suave=False, ocl=False)
    if lod == 0:
        # tubo de entrada com flanges e sela
        tubo(k, (rg + 12.0, 2.6, 3.0), (rg + 1.0, 2.6, 3.0), 1.3, "oxido", seg=14)
        for x in (rg + 3.5, rg + 8.0):
            flange(k, (x, 2.6, 3.0), (1, 0, 0), 1.3, 1.6, 0.4, seg=14)
            k.caixa((x + 1.2, 0.6, 3.0), (0.35, 1.0, 1.4), "concreto", b=0.08)
        valvula(k, (rg + 10.5, 2.6, 3.0), (1, 0, 0), 0.9)
        for i in range(4):
            a = (i + 0.25) * TAU / 4
            luz_aviso(k, (math.cos(a) * (rH + 0.05), H + 0.5, math.sin(a) * (rH + 0.05)), esc=3.0, rnd_fase=i)
        # escada de marinheiro até o anel de apoio
        escada_marinheiro(k, (rg + 0.2, 0.8, -2.0), yb - 0.2, (1, 0, 0), passo=0.5, gaiola=False)
    else:
        for i in range(4):
            a = (i + 0.25) * TAU / 4
            luz_aviso(k, (math.cos(a) * (rH + 0.05), H + 0.5, math.sin(a) * (rH + 0.05)), esc=3.0, gaiola=False, rnd_fase=i)


# =============================================================================
#  Chaminé segmentada
# =============================================================================
def chamine(k, lod=0):
    """Chaminé de 80 m em 6 tambores facetados (16 lados), anéis de junta,
    faixas de sinalização no topo, boca incandescente, escada de marinheiro
    com gaiola, duas plataformas com guarda-corpo e luzes de aviso."""
    H = 80.0
    r0, r1 = 3.6, 2.6
    seg = 16 if lod == 0 else 10

    def rr(y):
        return r0 + (r1 - r0) * (y / H)

    oct8 = [(math.cos(a) * 5.0, math.sin(a) * 5.0) for a in np.arange(8) * TAU / 8 + TAU / 16]
    k.prisma(oct8, 0.0, 3.2, "concreto", b=0.25)
    k.prisma([(x * 0.86, z * 0.86) for x, z in oct8], 3.2, 4.0, "concreto", b=0.15)
    nd = 6
    ys = np.linspace(4.0, H - 1.0, nd + 1)
    for i in range(nd):
        ya, yb = ys[i], ys[i + 1]
        slot = "concreto" if i < nd - 2 else ("oxido" if i == nd - 2 else "concreto_claro")
        k.revolucao([(rr(ya), ya), (rr(yb) + 0.03, yb)], seg, slot, suave=False, rnd=hash01(80, i))
        anel_chanfrado(k, (0, ya, 0), rr(ya) - 0.05, rr(ya) + 0.24, 0.0, 0.55, "concreto_claro" if i < nd - 2 else "aco_escuro",
                       seg=seg, suave=False)
    # faixas de sinalização vermelho/branco no último tambor e fuligem no topo
    for j, y in enumerate((H - 11.0, H - 7.0)):
        k.revolucao([(rr(y) + 0.06, y), (rr(y + 2.0) + 0.06, y + 2.0)], seg, "oxido", suave=False, ocl=False)
    k.revolucao([(rr(H - 3.0) + 0.05, H - 3.0), (rr(H - 1.0) + 0.05, H - 1.0)], seg, "telhado", suave=False, ocl=False)
    k.revolucao([(r1 - 0.05, H - 1.0), (r1 + 0.35, H - 0.6), (r1 + 0.35, H + 0.3), (r1 + 0.1, H + 0.5), (r1 - 0.45, H + 0.5), (r1 - 0.45, H - 2.0)],
                seg, "aco_escuro", suave=False, quina=0.35)
    k.revolucao([(0.0, H - 1.2), (r1 - 0.45, H - 1.2)], seg, "brasa", suave=False, ocl=False)
    # escada de marinheiro em cada tambor (acompanha o afunilamento)
    for i in (range(nd) if lod == 0 else ()):
        ya, yb = ys[i] + 0.6, ys[i + 1]
        r = rr((ya + yb) * 0.5)
        escada_marinheiro(k, (r + 0.05, ya, 0.0), yb - ya, (1, 0, 0), passo=0.9 if lod == 0 else 3.0, passo_aro=2.6,
                          gaiola=lod == 0, desde=0.4 if i > 0 else 2.4)
    # plataformas
    for yp in (H * 0.55, H - 4.5):
        r = rr(yp)
        anel_chanfrado(k, (0, yp - 0.2, 0), r - 0.05, r + 1.45, 0.0, 0.2, "aco_escuro", seg=seg, suave=False)
        if lod == 0:
            pts = [(math.cos(a) * (r + 1.38), yp, math.sin(a) * (r + 1.38)) for a in np.arange(12) * TAU / 12]
            guarda_corpo(k, pts, alt=1.05, slot="amarelo", passo=9, rodape=False, fechado=True)
            for a in np.arange(8) * TAU / 8 + TAU / 16:
                d = np.array([math.cos(a), 0, math.sin(a)])
                k.viga(d * (r + 1.3) + np.array([0, yp - 0.2, 0]), d * (rr(yp - 1.6) + 0.05) + np.array([0, yp - 1.6, 0]), 0.12, 0.12, "aco_escuro", ocl=False)
        for j, a in enumerate((0.6, 2.7, 4.8)):
            luz_aviso(k, (math.cos(a) * (r + 0.9), yp, math.sin(a) * (r + 0.9)), esc=1.8, rnd_fase=j, gaiola=lod == 0)


# =============================================================================
#  Fundição: caçamba de aço líquido, pórtico, jorro, respingo e calha
# =============================================================================
CACAMBA_BICO = (-5.2, 3.15, 0.0)


def cacamba(k):
    """Caçamba (panela de aço): corpo facetado com nervuras e cintas,
    munhões no eixo Z (pivô), bico de vazamento, aço líquido na boca."""
    def r(y):
        return 3.0 + (3.55 - 3.0) * (y + 3.0) / 5.8

    k.revolucao([(0.0, -3.3), (2.6, -3.3), (2.95, -3.0), (r(2.8), 2.8), (r(2.8) + 0.35, 2.95), (r(2.8) + 0.35, 3.35),
                 (r(2.8) - 0.35, 3.35), (r(2.8) - 0.35, 2.3), (0.0, 2.3)], 16, "aco_escuro", suave=False, quina=0.5)
    k.revolucao([(0.0, 2.45), (r(2.8) - 0.36, 2.45)], 16, "brasa", suave=False, ocl=False)
    anel_chanfrado(k, (0, -3.6, 0), 2.0, 2.6, 0.0, 0.35, "aco_escuro", seg=16, suave=False)
    for y in (-1.6, 1.2):
        anel_chanfrado(k, (0, y, 0), r(y) - 0.05, r(y) + 0.22, 0.0, 0.5, "aco", seg=16, suave=False)
    for i in range(10):
        a = (i + 0.5) * TAU / 10
        if abs(math.sin(a)) > 0.93:
            continue
        d = np.array([math.cos(a), 0, math.sin(a)])
        k.viga(d * (r(-2.8) + 0.12) + np.array([0, -2.8, 0]), d * (r(2.6) + 0.12) + np.array([0, 2.6, 0]), 0.22, 0.32, "aco_escuro",
               up=d, chanfro=0.06)
    # munhões
    for s in (-1, 1):
        z0 = s * (r(0.0) - 0.1)
        k.caixa((0, 0.0, z0 + s * 0.15), (1.3, 1.5, 0.25), "aco", b=0.1)
        tubo(k, (0, 0, z0 + s * 0.3), (0, 0, z0 + s * 1.3), 0.55, "aco", seg=12)
        anel_chanfrado(k, (0, 0, z0 + s * 1.3), 0.0, 0.78, -0.12, 0.12, "aco_escuro", seg=12, R=base_y((0, 0, s)))
    # bico de vazamento (calha em V) do lado -X
    with k.em((-(r(2.8) + 0.2), 2.95, 0), rot_z(-8)):
        k.caixa((-0.9, -0.05, 0), (1.1, 0.12, 0.75), "aco_escuro", b=0.04)
        for s in (-1, 1):
            k.caixa((-0.9, 0.25, s * 0.7), (1.1, 0.3, 0.08), "aco_escuro", b=0.03, R=rot_x(-s * 25))
        k.caixa((-0.9, 0.08, 0), (1.05, 0.03, 0.5), "brasa", ocl=False)


def cacamba_portico(k):
    """Pórtico treliçado da caçamba (origem no pivô dos munhões): duas pernas
    descendo até o lago, vigas-caixão, carro, moitão, cabos e alça."""
    yb = -35.0
    for s in (-1, 1):
        trelica_caixa(k, (0, yb, s * 12.0), (0, 7.6, s * 12.0), 2.2, 14, "amarelo", corda=0.3, barra=0.14, lado=(1, 0, 0), larg1=1.6)
        k.caixa((0, yb - 0.6, s * 12.0), (2.2, 1.2, 2.2), "concreto", b=0.2)
        luz_aviso(k, (0.9, 9.4, s * 13.0), esc=1.6, rnd_fase=0 if s < 0 else 1)
    for x in (-0.95, 0.95):
        k.caixa((x, 8.3, 0), (0.35, 0.8, 13.6), "amarelo", b=0.08)
        k.caixa((x, 7.45, 0), (0.55, 0.08, 13.6), "aco_escuro", b=0.02, ocl=False)
        for z in np.arange(-12.0, 12.5, 2.0):
            k.caixa((x + (0.36 if x > 0 else -0.36), 8.3, z), (0.04, 0.7, 0.08), "aco_escuro", ocl=False)
    for s in (-1, 1):
        k.caixa((0, 8.3, s * 13.2), (1.4, 0.82, 0.5), "faixa", b=0.06)
    # carro (trolley) e moinho do guincho
    k.caixa((0, 9.6, 0), (1.6, 0.55, 2.0), "aco_escuro", b=0.1)
    k.caixa((0, 10.4, 0.5), (1.0, 0.3, 0.8), "amarelo", b=0.06)
    tubo(k, (-1.2, 10.5, -0.8), (1.2, 10.5, -0.8), 0.45, "aco", seg=10)
    # cabos até o moitão
    for x in (-0.5, 0.5):
        for z in (-0.4, 0.4):
            k.viga((x, 9.1, z), (x * 0.6, 4.6, z * 0.6), 0.07, 0.07, "telhado", ocl=False)
    k.caixa((0, 4.1, 0), (0.9, 0.55, 0.7), "amarelo", b=0.1)
    for s in (-1, 1):
        k.caixa((0, 4.1, s * 0.75), (0.75, 0.45, 0.06), "aco_escuro", ocl=False)
    # alça (vertical: a caçamba gira nos munhões por dentro dela)
    zr = 3.55 + 1.05
    k.caixa((0, 3.35, 0), (0.45, 0.3, zr + 0.3), "aco_escuro", b=0.08)
    for s in (-1, 1):
        k.caixa((0, 1.6, s * (zr + 0.15)), (0.45, 1.85, 0.16), "aco_escuro", b=0.05)
        k.caixa((0, 0.0, s * (zr + 0.15)), (0.85, 0.85, 0.2), "aco_escuro", b=0.12)


def jorro(k):
    """Jorro de aço líquido: coluna irregular (sobe 0 → desce -1, escalada no Godot)."""
    rng = np.random.default_rng(5)
    n = 16
    lados = 7
    for i in range(n):
        y0, y1 = -i / n, -(i + 1) / n
        r0 = 0.55 + 0.12 * math.sin(i * 1.7) + rng.uniform(-0.05, 0.05)
        r1 = 0.55 + 0.12 * math.sin((i + 1) * 1.7) + rng.uniform(-0.05, 0.05)
        k.revolucao([(r0, y0), (r1, y1)][::-1], lados, "brasa", suave=True, a0=i * 0.4, ocl=False)


def respingo(k):
    """Coroa de respingos de aço sobre o lago: monte facetado e pontas."""
    k.revolucao([(3.2, 0.0), (2.2, 0.55), (1.0, 0.9), (0.0, 1.0)], 9, "brasa", suave=False, ocl=False)
    anel_chanfrado(k, (0, -0.05, 0), 3.3, 4.2, 0.0, 0.18, "brasa", seg=12, suave=False)
    rng = np.random.default_rng(7)
    for i in range(11):
        a = i * TAU / 11 + rng.uniform(-0.15, 0.15)
        d = np.array([math.cos(a), 0, math.sin(a)])
        b = d * 1.4 + np.array([0, 0.5, 0])
        t = d * (2.6 + rng.uniform(0, 1.0)) + np.array([0, 2.0 + rng.uniform(0, 1.6), 0])
        R = base_y(t - b, x_dica=np.cross(d, (0, 1, 0)))
        L = np.linalg.norm(t - b)
        k.prisma([(-0.16, -0.1), (0.16, -0.1), (0.0, 0.18)], 0.0, L, "brasa", c=b, R=R, ocl=False)
        k.revolucao([(0.16, L), (0.0, L + 0.35)], 4, "brasa", c=b, R=R, suave=False, ocl=False)


def calha(k):
    """Calha de vazamento: canal refratário inclinado (12 m) com casca de aço,
    suportes e o veio de metal incandescente."""
    with k.em((0, 0, 0), rot_z(-6)):
        k.caixa((0, -0.35, 0), (6.0, 0.35, 1.3), "concreto", b=0.08)
        for s in (-1, 1):
            k.caixa((0, 0.35, s * 1.05), (6.0, 0.45, 0.25), "concreto", b=0.08)
            k.caixa((0, 0.1, s * 1.36), (6.0, 0.65, 0.06), "aco_escuro", b=0.02)
            for x in np.arange(-5.5, 6.0, 1.5):
                k.caixa((x, 0.1, s * 1.45), (0.07, 0.7, 0.06), "aco_escuro", ocl=False)
        k.caixa((0, 0.06, 0), (6.0, 0.04, 0.78), "brasa", ocl=False)
        for x in (-4.0, 3.5):
            k.caixa((x, -2.2, 0), (0.4, 1.6, 1.1), "concreto", b=0.1)


# =============================================================================
#  Guindastes e grua
# =============================================================================
def guindaste_torre(k):
    """Mastro de guindaste de doca: sapata, treliça quadrada e coroa de giro."""
    oct8 = [(math.cos(a) * 3.6, math.sin(a) * 3.6) for a in np.arange(8) * TAU / 8 + TAU / 16]
    k.prisma(oct8, -1.0, 3.0, "concreto", b=0.25)
    k.caixa((0, 3.25, 0), (2.0, 0.25, 2.0), "aco_escuro", b=0.06)
    trelica_caixa(k, (0, 3.4, 0), (0, 49.6, 0), 3.0, 16, "amarelo", corda=0.32, barra=0.15, x_diag=False)
    k.caixa((0, 50.0, 0), (2.0, 0.4, 2.0), "aco_escuro", b=0.08)
    anel_chanfrado(k, (0, 50.4, 0), 0.0, 2.3, 0.0, 1.2, "aco_escuro", seg=12, suave=False)
    # plataforma intermediária e escada
    k.caixa((0, 26.0, 0), (2.4, 0.1, 2.4), "aco_escuro", ocl=False)
    guarda_corpo(k, [(-2.4, 26.1, 2.4), (2.4, 26.1, 2.4), (2.4, 26.1, -2.4)], alt=1.0, slot="amarelo", passo=2.4, rodape=False)
    escada_marinheiro(k, (0, 3.5, -1.5), 46.0, (0, 0, 1), passo=0.8, gaiola=False)


def guindaste_giro(k):
    """Parte giratória do guindaste de doca (origem no centro de giro, no topo
    do mastro): mesa, casa de máquinas, cabine, torre em A, lança treliçada
    de 50 m para -X, contralança com contrapesos e tirantes."""
    y0 = 52.0 - 52.0
    oct8 = [(math.cos(a) * 2.6, math.sin(a) * 2.6) for a in np.arange(8) * TAU / 8 + TAU / 16]
    k.prisma(oct8, y0, y0 + 0.8, "aco_escuro", b=0.1)
    # lança
    trelica_tri(k, (-2.0, 0.8, 0), (-50.0, 0.8, 0), 2.0, 2.2, 16, "amarelo", corda=0.26, barra=0.13, ponta=0.55)
    luz_aviso(k, (-50.2, 2.1, 0), esc=1.5, rnd_fase=0)
    # contralança (estrado) e contrapesos
    for z in (-0.95, 0.95):
        k.viga((1.5, 0.95, z), (14.0, 0.95, z), 0.3, 0.6, "amarelo", chanfro=0.06)
    for x in np.arange(3.0, 14.0, 2.2):
        k.viga((x, 1.0, -0.95), (x, 1.0, 0.95), 0.18, 0.3, "amarelo", ocl=False)
    for j in range(3):
        k.caixa((12.0, -0.6 + j * 1.15, 0), (1.4, 0.55, 1.4), "concreto", b=0.1)
    k.caixa((12.0, 0.75, 0), (1.5, 0.08, 1.5), "faixa", ocl=False)
    # casa de máquinas e cabine
    k.caixa((5.5, 2.3, 0), (3.0, 1.2, 1.6), "amarelo", b=0.12)
    for i in range(5):
        k.caixa((3.5 + i * 0.9, 2.3, 1.65), (0.25, 0.75, 0.04), "aco_escuro", R=rot_y(0), ocl=False)
    k.caixa((-2.6, 0.2, 2.4), (1.3, 1.2, 1.0), "amarelo", b=0.1)
    k.poli([(-3.92, -0.4, 1.6), (-3.92, -0.4, 3.2), (-3.92, 1.1, 3.2), (-3.92, 1.1, 1.6)], "janela", rnd=(0.9, 0.1), normal=(-1.0, 0, 0))
    k.poli([(-3.7, -0.4, 3.42), (-1.5, -0.4, 3.42), (-1.5, 1.1, 3.42), (-3.7, 1.1, 3.42)], "janela", rnd=(0.9, 0.1), normal=(0, 0, 1.0))
    # torre em A e tirantes
    apice = np.array([0.5, 9.0, 0])
    for (x, z) in ((-1.6, -1.2), (-1.6, 1.2), (2.4, -1.2), (2.4, 1.2)):
        k.viga((x, 0.8, z), apice + np.array([0, 0, z * 0.2]), 0.35, 0.35, "amarelo", chanfro=0.06)
    k.viga(apice + np.array([0, 0, -0.5]), apice + np.array([0, 0, 0.5]), 0.4, 0.4, "aco_escuro")
    for alvo in ((-24.0, 3.0, 0), (-47.0, 2.0, 0), (14.0, 1.4, 0)):
        k.viga(apice, alvo, 0.12, 0.12, "aco_escuro", ocl=False)
    luz_aviso(k, apice + np.array([0, 0.2, 0]), esc=1.4, rnd_fase=1)
    luz_aviso(k, (14.0, 1.3, 0), esc=1.2, rnd_fase=2)


def guindaste_carga(k):
    """Carro, cabo, moitão e carga (feixe de perfis) do guindaste de doca;
    origem no banzo inferior da lança."""
    k.caixa((0, 0.55, 0), (0.9, 0.35, 1.25), "aco_escuro", b=0.08)
    for x in (-0.25, 0.25):
        k.viga((x, 0.3, 0), (x, -10.4, 0), 0.06, 0.06, "telhado", ocl=False)
    k.caixa((0, -10.8, 0), (0.55, 0.45, 0.4), "amarelo", b=0.08)
    for s in (-1, 1):
        k.viga((0, -11.2, 0), (s * 2.6, -12.2, 0), 0.05, 0.05, "telhado", ocl=False)
    for i in range(3):
        for j in range(2 if i < 2 else 1):
            z = (j - 0.5) * 0.9 if i < 2 else 0.0
            y = -12.6 - i * 0.62
            k.caixa((0, y, z), (3.6, 0.04, 0.32), "oxido", b=0.0)
            k.caixa((0, y - 0.28, z), (3.6, 0.04, 0.32), "oxido")
            k.caixa((0, y - 0.14, z), (3.6, 0.12, 0.03), "oxido")
    for x in (-2.3, 2.3):
        k.caixa((x, -13.2, 0), (0.08, 0.95, 0.85), "amarelo", ocl=False)


def grua_mastro(k):
    """Mastro da grua giratória (34 m, escalado em Y no jogo)."""
    k.caixa((0, 0.0, 0), (2.4, 1.0, 2.4), "concreto", b=0.2)
    trelica_caixa(k, (0, 1.0, 0), (0, 33.2, 0), 2.4, 11, "amarelo", corda=0.28, barra=0.13)
    anel_chanfrado(k, (0, 33.2, 0), 0.0, 1.8, 0.0, 0.8, "aco_escuro", seg=10, suave=False)


def grua_lanca(k):
    """Lança da grua giratória (obstáculo): treliça de 64 m em -X que cabe na
    caixa de colisão (1,8 m), cabine e contrapeso em +X."""
    oct8 = [(math.cos(a) * 1.9, math.sin(a) * 1.9) for a in np.arange(8) * TAU / 8 + TAU / 16]
    k.prisma(oct8, -1.0, -0.3, "aco_escuro", b=0.08)
    trelica_tri(k, (-1.5, -0.8, 0), (-63.6, -0.8, 0), 1.55, 1.6, 20, "amarelo", corda=0.22, barra=0.11, ponta=0.75)
    k.caixa((-63.8, -0.2, 0), (0.25, 0.65, 0.65), "faixa", b=0.05)
    luz_aviso(k, (-63.8, 0.45, 0), esc=1.1, rnd_fase=0)
    # casa de máquinas / cabine
    k.caixa((5.0, 0.0, 0), (3.5, 1.4, 1.5), "amarelo", b=0.14)
    k.caixa((9.2, -0.2, 0), (1.0, 1.2, 1.4), "concreto", b=0.12)
    k.caixa((1.0, 0.1, 1.2), (1.1, 1.0, 0.45), "aco_escuro", b=0.08)
    k.poli([(-0.12, -0.5, 0.8), (-0.12, -0.5, 1.6), (-0.12, 0.8, 1.6), (-0.12, 0.8, 0.8)], "janela", rnd=(0.95, 0.1), normal=(-1.0, 0, 0))
    for i in range(5):
        k.caixa((3.0 + i * 0.9, 0.0, 1.52), (0.25, 0.8, 0.04), "aco_escuro", ocl=False)
    k.caixa((5.0, 1.45, 0), (3.5, 0.06, 1.55), "faixa", ocl=False)
    apice = np.array([0.5, 3.2, 0])
    for z in (-0.8, 0.8):
        k.viga((-1.0, -0.3, z), apice, 0.25, 0.25, "amarelo")
        k.viga((2.0, -0.3, z), apice, 0.25, 0.25, "amarelo")
    for alvo in ((-30.0, 0.8, 0), (-58.0, 0.55, 0), (9.0, 1.0, 0)):
        k.viga(apice, alvo, 0.09, 0.09, "aco_escuro", ocl=False)
    luz_aviso(k, apice + np.array([0, 0.1, 0]), esc=1.0, rnd_fase=1)


# =============================================================================
#  Tubulação, tanque esférico
# =============================================================================
def tubo_obst(k):
    """Tubulação que atravessa a pista (130 m em X, raio 1 — o jogo escala YZ):
    flanges a cada 13 m, cintas de isolamento, selas dos apoios, válvula e
    luz de aviso."""
    tubo(k, (-65.0, 0, 0), (65.0, 0, 0), 1.0, "oxido", seg=16, tampas=True)
    for x in np.arange(-58.5, 60.0, 13.0):
        flange(k, (x, 0, 0), (1, 0, 0), 0.98, 1.22, 0.34, seg=16)
    for x in np.arange(-58.5 + 4.33, 60.0, 13.0):
        for dx in (0.0, 4.33):
            if x + dx > 63.0:
                continue
            k.revolucao([(1.0, x + dx - 0.09), (1.045, x + dx - 0.06), (1.045, x + dx + 0.06), (1.0, x + dx + 0.09)], 12, "aco",
                        R=base_y((1, 0, 0)), ocl=False)
    for sx in (-24.0, 24.0):
        k.caixa((sx, -1.05, 0), (0.6, 0.12, 1.25), "aco_escuro", b=0.04)
        k.revolucao([(1.02, -0.32), (1.12, -0.25), (1.12, 0.25), (1.02, 0.32)], 16, "aco_escuro", c=(sx, 0, 0), R=base_y((1, 0, 0)),
                    arco=(180, 360), suave=True, ocl=False)
    tubo(k, (8.0, 0.9, 0), (8.0, 2.4, 0), 0.32, "oxido", seg=10)
    flange(k, (8.0, 1.6, 0), (0, 1, 0), 0.32, 0.48, 0.16, seg=10)
    valvula(k, (8.0, 2.6, 0), (0, 1, 0), 0.32)
    k.caixa((-14.0, 1.15, 0.0), (0.35, 0.3, 0.3), "aco_escuro", b=0.05)
    k.revolucao([(0.0, 1.45), (0.22, 1.45), (0.22, 1.6), (0.0, 1.6)], 8, "aco", c=(-14.0, 0, 0), suave=False, ocl=False)
    luz_aviso(k, (-6.0, 1.0, 0), esc=1.1, rnd_fase=0)


def tubo_perna(k):
    """Coluna em I do apoio da tubulação (de y=0 a y=-1; o jogo escala em Y)."""
    k.caixa((0, -0.5, 0), (0.06, 0.5, 0.45), "aco_escuro")
    for s in (-1, 1):
        k.caixa((s * 0.32, -0.5, 0), (0.05, 0.5, 0.5), "aco_escuro")


def tubo_base(k):
    """Placa de base chumbada no viaduto, com nervuras e parafusos."""
    k.caixa((0, 0.06, 0), (0.75, 0.06, 0.8), "aco_escuro", b=0.03)
    for s in (-1, 1):
        k.prisma([(-0.45, 0.0), (0.45, 0.0), (0.0, 0.8)], -0.04, 0.04, "aco_escuro", c=(0, 0.12, s * 0.28),
                 R=np.column_stack([(1.0, 0, 0), (0, 0, 1.0), (0, -1.0, 0)]))
    for (x, z) in ((-0.6, -0.65), (0.6, -0.65), (-0.6, 0.65), (0.6, 0.65)):
        k.revolucao([(0.0, 0.12), (0.07, 0.12), (0.07, 0.2), (0.0, 0.2)], 6, "aco", c=(x, 0, z), suave=False, ocl=False)


def tanque_esferico(k):
    """Esfera de armazenamento (Horton): chapas em gomos com cordões de solda
    salientes, 8 colunas com contraventamento, viga equatorial, plataforma
    no topo, escada curva e tubo de saída com válvula."""
    R, yc = 7.0, 11.0
    n = 14
    perfil = [(R * math.sin(t), yc - R * math.cos(t)) for t in np.linspace(0, math.pi, n)]
    perfil[0] = (0.0, perfil[0][1])
    perfil[-1] = (0.0, perfil[-1][1])
    k.revolucao(perfil, 24, "concreto_claro", suave=True)
    # cordões de solda: paralelos e meridianos
    for lat in (-55.0, -22.0, 22.0, 55.0):
        t = math.radians(lat)
        rr = R * math.cos(t)
        y = yc + R * math.sin(t)
        k.revolucao([(rr + 0.02, y - 0.09), (rr + 0.07, y - 0.04), (rr + 0.07, y + 0.04), (rr + 0.02, y + 0.09)], 24, "aco", suave=True, ocl=False)
    sec = [(-0.06, -0.02), (0.06, -0.02), (0.04, 0.05), (-0.04, 0.05)]
    for i in range(10):
        a = i * TAU / 10
        d = np.array([math.cos(a), 0, math.sin(a)])
        pts = [d * (R + 0.02) * math.cos(t) + np.array([0, yc + (R + 0.02) * math.sin(t), 0]) for t in np.radians(np.linspace(-62, 62, 7))]
        k.varrer(pts, sec, "aco", up=d, tampas=False)
    # viga equatorial e colunas
    anel_chanfrado(k, (0, yc - 0.4, 0), R - 0.05, R + 0.35, 0.0, 0.8, "aco_escuro", seg=28, suave=True)
    cols = 8
    for i in range(cols):
        a = (i + 0.5) * TAU / cols
        d = np.array([math.cos(a), 0, math.sin(a)])
        p = d * (R + 0.5)
        tubo(k, p + np.array([0, 0.6, 0]), p + np.array([0, yc + 0.4, 0]), 0.42, "aco_escuro", seg=10)
        k.caixa(p + np.array([0, 0.3, 0]), (0.8, 0.6, 0.8), "concreto", b=0.1, R=rot_y(-math.degrees(a)))
        k.caixa(p + np.array([0, yc - 0.6, 0]) - d * 0.35, (0.4, 0.8, 0.08), "aco_escuro", R=base_x(d, (0, 1, 0)), ocl=False)
        a2 = (i + 1.5) * TAU / cols
        q = np.array([math.cos(a2), 0, math.sin(a2)]) * (R + 0.5)
        k.viga(p + np.array([0, 1.2, 0]), q + np.array([0, 6.5, 0]), 0.09, 0.09, "aco_escuro", ocl=False)
        k.viga(q + np.array([0, 1.2, 0]), p + np.array([0, 6.5, 0]), 0.09, 0.09, "aco_escuro", ocl=False)
        k.viga(p + np.array([0, 6.5, 0]), q + np.array([0, 6.5, 0]), 0.14, 0.14, "aco_escuro", ocl=False)
    # topo: plataforma, boca de visita e válvulas de alívio
    yt = yc + R
    oct8 = [(math.cos(a) * 2.2, math.sin(a) * 2.2) for a in np.arange(8) * TAU / 8 + TAU / 16]
    k.prisma(oct8, yt - 0.15, yt + 0.1, "aco_escuro", b=0.04)
    guarda_corpo(k, [(math.cos(a) * 2.15, yt + 0.1, math.sin(a) * 2.15) for a in np.arange(8) * TAU / 8 + TAU / 16][1:],
                 alt=1.0, slot="amarelo", passo=9, rodape=False)
    tubo(k, (0.6, yt, 0.4), (0.6, yt + 0.9, 0.4), 0.45, "aco", seg=10)
    flange(k, (0.6, yt + 0.9, 0.4), (0, 1, 0), 0.45, 0.62, 0.14, seg=10)
    for (x, z) in ((-1.0, -0.6), (-0.6, 0.9)):
        tubo(k, (x, yt, z), (x, yt + 1.6, z), 0.13, "oxido", seg=8)
        k.revolucao([(0.0, yt + 1.6), (0.22, yt + 1.6), (0.22, yt + 1.85), (0.0, yt + 1.9)], 8, "oxido", c=(x, 0, z), suave=False, ocl=False)
    luz_aviso(k, (-1.6, yt + 0.1, -1.0), esc=1.3, rnd_fase=0)
    # escada curva pelo meridiano (+X), da viga equatorial ao topo, e lance reto até o chão
    deg = []
    for t in np.radians(np.linspace(2, 72, 18)):
        deg.append(np.array([(R + 0.55) * math.cos(t), yc + (R + 0.55) * math.sin(t), 0.0]))
    for s in (-0.55, 0.55):
        pts = [p + np.array([0, 0, s]) for p in deg]
        k.varrer(pts, [(-0.04, -0.12), (0.04, -0.12), (0.04, 0.12), (-0.04, 0.12)], "aco_escuro", up=(0, 0, 1), tampas=True)
        k.varrer([p + np.array([0, 1.0, 0]) for p in pts], [(-0.035, -0.035), (0.035, -0.035), (0.035, 0.035), (-0.035, 0.035)], "amarelo",
                 up=(0, 0, 1), tampas=True)
    for p in deg[1:-1:2]:
        k.caixa(p, (0.12, 0.03, 0.5), "aco_escuro", R=base_y(nz(p - np.array([0, yc, 0]))), ocl=False)
    base = np.array([R + 5.5, 0.0, 0.0])
    topo = deg[0] + np.array([0, -0.1, 0])
    for s in (-0.55, 0.55):
        k.viga(base + np.array([0, 0, s]), topo + np.array([0, 0, s]), 0.08, 0.25, "aco_escuro", ocl=False)
        k.viga(base + np.array([0, 1.0, s]), topo + np.array([0, 1.0, s]), 0.07, 0.07, "amarelo", ocl=False)
    k.viga(base, topo, 1.0, 0.08, "aco_escuro", up=(0, 1, 0), ocl=False)
    # saída inferior com válvula
    tubo(k, (0, yc - R + 0.3, 0), (0, 1.8, 0), 0.4, "oxido", seg=10)
    tubo(k, (0, 1.8, 0), (-9.5, 1.8, 0), 0.4, "oxido", seg=10)
    flange(k, (0, 3.2, 0), (0, 1, 0), 0.4, 0.58, 0.16, seg=10)
    flange(k, (-4.0, 1.8, 0), (1, 0, 0), 0.4, 0.58, 0.16, seg=10)
    valvula(k, (-6.0, 1.8, 0), (1, 0, 0), 0.45)
    k.caixa((-8.5, 0.8, 0), (0.25, 0.85, 0.6), "concreto", b=0.06)


# =============================================================================
#  Contêineres
# =============================================================================
def container(k):
    """Contêiner de 20 pés (3,2 x 3,0 x 6,5): chapa corrugada nas laterais e
    no fundo, teto nervurado, portas com 4 barras de travamento, colunas,
    longarinas e cantoneiras. Tinta vem do shader (slot 'tinta')."""
    hx, hy, hz = 1.6, 1.5, 3.25
    k.caixa((0, 0, 0), (hx - 0.08, hy - 0.08, hz - 0.08), "tinta")
    # colunas e longarinas
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.caixa((sx * (hx - 0.1), 0, sz * (hz - 0.1)), (0.1, hy, 0.1), "tinta", b=0.03)
            for sy in (-1, 1):
                k.caixa((sx * (hx - 0.1), sy * (hy - 0.1), sz * (hz - 0.1)), (0.12, 0.11, 0.12), "aco_escuro", b=0.02, ocl=False)
        for sy in (-1, 1):
            k.caixa((sx * (hx - 0.09), sy * (hy - 0.1), 0), (0.09, 0.1, hz - 0.2), "tinta", b=0.025)
    for sz in (-1, 1):
        for sy in (-1, 1):
            k.caixa((0, sy * (hy - 0.12), sz * (hz - 0.09)), (hx - 0.2, 0.12, 0.09), "tinta", b=0.025)
    # corrugado das laterais (±X) e do fundo (-Z)
    for sx in (-1, 1):
        for z in np.arange(-hz + 0.35, hz - 0.2, 0.3):
            k.caixa((sx * (hx - 0.06), 0, z), (0.035, hy - 0.22, 0.075), "tinta", sem=("-y", "+y"), ocl=False)
    for x in np.arange(-hx + 0.35, hx - 0.2, 0.3):
        k.caixa((x, 0, -(hz - 0.06)), (0.075, hy - 0.22, 0.035), "tinta", sem=("-y", "+y"), ocl=False)
    for z in np.arange(-hz + 0.5, hz - 0.3, 0.6):
        k.caixa((0, hy - 0.06, z), (hx - 0.2, 0.03, 0.12), "tinta", sem=("-x", "+x"), ocl=False)
    # portas (+Z)
    zf = hz - 0.06
    k.caixa((0, 0, zf), (0.02, hy - 0.22, 0.02), "aco_escuro", ocl=False)
    for x in (-1.15, -0.45, 0.45, 1.15):
        k.caixa((x, 0, zf + 0.06), (0.035, hy - 0.2, 0.035), "aco", ocl=False)
        for y in (-0.9, 0.9):
            k.caixa((x, y, zf + 0.07), (0.06, 0.06, 0.05), "aco", ocl=False)
        k.caixa((x + 0.12, -0.2, zf + 0.09), (0.12, 0.025, 0.025), "aco", ocl=False)
    for sx in (-1, 1):
        for y in (-0.95, 0.0, 0.95):
            k.caixa((sx * (hx - 0.24), y, zf + 0.04), (0.08, 0.1, 0.04), "aco_escuro", ocl=False)
    for y in (-0.4, 0.4):
        k.caixa((0, y, zf + 0.005), (hx - 0.25, 0.03, 0.02), "tinta", ocl=False)


def spreader(k):
    """Balancim sobre o contêiner (origem no teto) com 4 lingas e anel do cabo."""
    for sx in (-1, 1):
        k.caixa((sx * 1.4, 0.25, 0), (0.12, 0.18, 3.35), "amarelo", b=0.04)
    for sz in (-1, 0, 1):
        k.caixa((0, 0.25, sz * 3.2), (1.5, 0.15, 0.12), "amarelo", b=0.04)
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.caixa((sx * 1.45, 0.05, sz * 3.15), (0.1, 0.08, 0.1), "aco_escuro", ocl=False)
            k.viga((sx * 1.4, 0.42, sz * 3.1), (0, 3.2, 0), 0.05, 0.05, "telhado", ocl=False)
    k.revolucao([(0.12, 3.1), (0.3, 3.15), (0.3, 3.45), (0.12, 3.5)], 8, "aco", suave=False, ocl=False)


def cabo(k):
    """Cabo de aço (de y=0 a y=1; escalado em Y)."""
    k.revolucao([(0.09, 0.0), (0.09, 1.0)], 6, "telhado", suave=True, ocl=False)


def viga_containers(k):
    """Pórtico dos contêineres: viga-caixão de 70 m com enrijecedores e duas
    torres treliçadas até o viaduto (34 m abaixo)."""
    for z in (-0.75, 0.75):
        k.caixa((0, 0, z), (35.0, 0.9, 0.18), "amarelo", b=0.05)
        k.caixa((0, 0.86, z), (35.0, 0.06, 0.4), "amarelo", b=0.02, ocl=False)
        k.caixa((0, -0.86, z), (35.0, 0.06, 0.4), "amarelo", b=0.02, ocl=False)
    k.caixa((0, 0.92, 0), (35.0, 0.04, 1.05), "aco_escuro", ocl=False)
    for x in np.arange(-33.0, 33.5, 3.0):
        for z in (-0.98, 0.98):
            k.caixa((x, 0, z), (0.05, 0.8, 0.06), "aco_escuro", ocl=False)
    for s in (-1, 1):
        k.caixa((s * 35.2, 0, 0), (0.3, 1.0, 1.0), "faixa", b=0.05)
        trelica_caixa(k, (s * 34.0, -34.0, 0), (s * 34.0, -0.95, 0), 1.8, 11, "aco_escuro", corda=0.26, barra=0.12)
        k.caixa((s * 34.0, -33.85, 0), (1.3, 0.15, 1.3), "aco_escuro", b=0.04)
        luz_aviso(k, (s * 34.6, 0.95, 0), esc=1.2, rnd_fase=0 if s < 0 else 1)


# =============================================================================
#  Pilone, portão de solda, gerador
# =============================================================================
def pilone(k):
    """Pilone treliçado plantado no viaduto (35 m; escalado em Y): sapata
    zebrada, quatro cordas, contraventamento, plataforma e luz no topo."""
    k.caixa((0, 1.0, 0), (1.3, 1.0, 1.3), "faixa", b=0.12)
    k.caixa((0, 2.1, 0), (1.15, 0.1, 1.15), "aco_escuro", b=0.03)
    trelica_caixa(k, (0, 2.2, 0), (0, 34.2, 0), 2.0, 12, "aco", corda=0.22, barra=0.11, x_diag=True, larg1=1.5)
    k.caixa((0, 34.3, 0), (1.1, 0.1, 1.1), "aco_escuro", b=0.03)
    k.caixa((0, 34.6, 0), (0.35, 0.3, 0.35), "aco_escuro", b=0.05)
    luz_aviso(k, (0, 34.9, 0), esc=1.5, rnd_fase=0)
    for s in (-1, 1):
        k.caixa((s * 0.9, 30.0, 0), (0.06, 0.5, 0.25), "aco", ocl=False)


PORTAO_FENDAS = (6.0, 9.0, 12.0, 15.0, 18.0)


def portao(k):
    """Portão de solda (origem no tabuleiro, centro da pista): pilares
    blindados com emissores nas cinco alturas, viga superior treliçada,
    faixas zebradas e luzes."""
    for s in (-1, 1):
        x = s * 19.0
        k.caixa((x, 13.0, 0), (1.3, 13.0, 1.3), "aco_escuro", b=0.12)
        for sz in (-1, 1):
            for sx2 in (-1, 1):
                k.caixa((x + sx2 * 1.2, 13.0, sz * 1.2), (0.18, 12.8, 0.18), "aco", b=0.04)
        k.caixa((x - s * 1.32, 13.0, 0), (0.05, 12.8, 0.95), "faixa", ocl=False)
        k.caixa((x, 0.6, 0), (1.7, 0.6, 1.7), "concreto", b=0.1)
        for y in PORTAO_FENDAS:
            with k.em((x - s * 1.3, y, 0), base_y((-s, 0, 0))):
                oct8 = [(math.cos(a) * 0.55, math.sin(a) * 0.55) for a in np.arange(8) * TAU / 8 + TAU / 16]
                k.prisma(oct8, 0.0, 0.5, "aco_escuro", b=0.06)
                anel_chanfrado(k, (0, 0.5, 0), 0.32, 0.5, 0.0, 0.25, "aco", seg=8, suave=False)
                k.revolucao([(0.32, 0.55), (0.2, 0.7), (0.0, 0.75)], 8, "luz_ciano", suave=False, ocl=False)
        # bandeja de cabos
        k.caixa((x + s * 1.45, 13.0, 0.6), (0.12, 12.0, 0.25), "aco_escuro", ocl=False)
    # viga superior treliçada
    for y in (26.2, 27.8):
        for z in (-1.0, 1.0):
            k.viga((-20.3, y, z), (20.3, y, z), 0.3, 0.35, "amarelo", chanfro=0.06)
    n = 16
    for i in range(n):
        x0 = -20.0 + 40.0 * i / n
        x1 = -20.0 + 40.0 * (i + 1) / n
        for z in (-1.0, 1.0):
            a, b = ((x0, 26.2, z), (x1, 27.8, z)) if i % 2 == 0 else ((x0, 27.8, z), (x1, 26.2, z))
            k.viga(a, b, 0.14, 0.14, "amarelo", up=(0, 0, 1), ocl=False)
        k.viga((x0, 27.8, -1.0), (x0, 27.8, 1.0), 0.12, 0.12, "amarelo", ocl=False)
    k.caixa((0, 28.05, 0), (20.5, 0.06, 1.15), "aco_escuro", ocl=False)
    for s in (-1, 1):
        k.caixa((s * 19.0, 27.0, 0), (1.5, 1.2, 1.5), "aco_escuro", b=0.12)
        luz_aviso(k, (s * 19.0, 28.2, 0), esc=1.4, rnd_fase=0 if s < 0 else 1)
    k.caixa((0, 25.8, 0), (1.2, 0.35, 1.2), "aco_escuro", b=0.08)


def feixe(k):
    """Feixe de energia: prisma hexagonal ao longo de X (raio 0,5, 1 m)."""
    k.revolucao([(0.5, -0.5), (0.5, 0.5)], 6, "luz_ciano", R=base_y((1, 0, 0)), suave=False, ocl=False)


def gerador(k):
    """Gerador do portão (destrutível): caixa blindada com aletas, núcleo
    facetado, bobinas e a haste até a viga."""
    k.caixa((0, 0, 0), (2.0, 1.2, 1.2), "aco_escuro", b=0.18)
    for x in np.arange(-1.6, 1.7, 0.4):
        k.caixa((x, 0, -1.25), (0.05, 0.95, 0.12), "aco", ocl=False)
        k.caixa((x, 1.25, 0), (0.05, 0.12, 0.95), "aco", ocl=False)
    for s in (-1, 1):
        k.caixa((s * 2.05, 0, 0), (0.12, 0.9, 0.9), "faixa", b=0.04)
    with k.em((0, 0, 1.15), base_y((0, 0, 1))):
        anel_chanfrado(k, (0, 0, 0), 0.75, 1.0, 0.0, 0.25, "aco", seg=8, suave=False)
        k.revolucao([(0.75, 0.05), (0.75, 0.25), (0.45, 0.6), (0.0, 0.7)], 8, "luz_ciano", suave=False, ocl=False)
        for r in (1.15,):
            for a in np.arange(4) * TAU / 4 + TAU / 8:
                k.caixa((math.cos(a) * r, math.sin(a) * r, 0.2), (0.15, 0.15, 0.2), "oxido", b=0.04, ocl=False)
    k.caixa((0, 1.2 + 2.7, 0), (0.25, 2.7, 0.25), "aco_escuro", b=0.05)
    k.caixa((0, 6.5, 0), (0.6, 0.2, 0.6), "aco_escuro", b=0.05)


# =============================================================================
#  Telão de propaganda
# =============================================================================
def telao(k):
    """Telão (origem no centro da tela, 28 x 15): caixa com moldura
    chanfrada, treliça traseira, passarela com refletores, coluna treliçada
    até o chão e o brasão do imperador (máscara de solda com coroa)."""
    k.caixa((0, 0, -0.5), (14.0, 7.5, 0.4), "aco_escuro", b=0.1)
    for (c, h) in (((0, 7.75, 0), (14.4, 0.35, 0.35)), ((0, -7.75, 0), (14.4, 0.35, 0.35)),
                   ((14.15, 0, 0), (0.35, 7.6, 0.35)), ((-14.15, 0, 0), (0.35, 7.6, 0.35))):
        k.caixa(c, h, "aco_escuro", b=0.1)
    k.caixa((0, 7.75, 0.36), (14.0, 0.12, 0.02), "faixa", ocl=False)
    k.caixa((0, -7.75, 0.36), (14.0, 0.12, 0.02), "faixa", ocl=False)
    # treliça traseira
    for y in (-5.0, 0.0, 5.0):
        k.viga((-13.5, y, -1.2), (13.5, y, -1.2), 0.3, 0.3, "aco_escuro", chanfro=0.05)
    for x in np.arange(-13.0, 13.5, 3.25):
        k.viga((x, -5.0, -1.2), (x + 3.25 if x < 12 else x, 0.0, -1.2), 0.15, 0.15, "aco_escuro", ocl=False)
        k.viga((x, 5.0, -1.2), (x + 3.25 if x < 12 else x, 0.0, -1.2), 0.15, 0.15, "aco_escuro", ocl=False)
    # coluna treliçada até o chão
    trelica_caixa(k, (0, -38.0, -2.0), (0, -7.4, -2.0), 2.4, 9, "aco", corda=0.26, barra=0.13)
    k.caixa((0, -38.0, -2.0), (2.0, 0.6, 2.0), "concreto", b=0.15)
    # passarela de manutenção com refletores
    k.caixa((0, -8.4, 1.2), (13.5, 0.08, 0.9), "aco_escuro", ocl=False)
    guarda_corpo(k, [(-13.5, -8.32, 2.05), (13.5, -8.32, 2.05)], alt=1.0, slot="amarelo", passo=2.7)
    for x in (-9.0, -3.0, 3.0, 9.0):
        k.viga((x, -8.3, 1.9), (x, -7.0, 3.2), 0.1, 0.1, "aco_escuro", ocl=False)
        with k.em((x, -6.9, 3.3), rot_x(35)):
            k.caixa((0, 0, 0), (0.45, 0.3, 0.25), "aco_escuro", b=0.05, ocl=False)
            k.caixa((0, 0, -0.26), (0.38, 0.24, 0.02), "luz_quente", ocl=False)
    # brasão: placa octogonal, viseira e coroa
    with k.em((-9.5, 0, -0.1)):
        oct8 = [(math.cos(a) * 4.2, math.sin(a) * 4.2) for a in np.arange(8) * TAU / 8 + TAU / 16]
        R = np.column_stack([(1.0, 0, 0), (0, 0, -1.0), (0, 1.0, 0)])
        k.prisma(oct8, -0.25, 0.0, "aco_escuro", b=0.06, R=R)
        k.prisma([(x * 0.86, z * 0.86) for x, z in oct8], -0.4, -0.25, "emblema", b=0.05, R=R, ocl=False)
        k.caixa((0, 0.4, 0.45), (2.9, 0.7, 0.08), "aco_escuro", b=0.05)
        k.caixa((0, 0.4, 0.55), (2.6, 0.45, 0.03), "luz_vermelha", ocl=False, rnd=(0.0, 0.95))
        for i, (x, h) in enumerate(((-2.2, 1.6), (0.0, 2.4), (2.2, 1.6))):
            k.prisma([(-0.7, 0.0), (0.7, 0.0), (0.0, h)], -0.6, -0.35, "emblema", c=(x, 3.4, 0), R=R, b=0.03, ocl=False)


# =============================================================================
#  Viaduto, poste e muro do lago
# =============================================================================
def viaduto(k):
    """Trecho de 50 m do viaduto (origem no topo do tabuleiro, z de -25 a 25):
    laje com bordas chanfradas, asfalto, faixas, junta de dilatação,
    barreiras New Jersey com faixa zebrada e guarda-corpo, cornija com
    pingadeira, bandeja de cabos, vigas-caixão e pilar-martelo."""
    W = 30.0
    k.caixa((0, -1.25, 0), (W - 0.3, 1.2, 25.0), "concreto", b=0.0, sem=("+z", "-z"))
    k.poli([(-27.0, 0.02, -25.0), (-27.0, 0.02, 25.0), (27.0, 0.02, 25.0), (27.0, 0.02, -25.0)], "telhado", normal=(0, 1.0, 0))
    for x in (-10.0, 10.0):
        for z in np.arange(-22.0, 25.0, 7.0):
            k.poli([(x - 0.18, 0.04, z - 1.5), (x - 0.18, 0.04, z + 1.5), (x + 0.18, 0.04, z + 1.5), (x + 0.18, 0.04, z - 1.5)], "amarelo", normal=(0, 1.0, 0))
    for x in (-26.2, 26.2):
        k.poli([(x - 0.13, 0.04, -25.0), (x - 0.13, 0.04, 25.0), (x + 0.13, 0.04, 25.0), (x + 0.13, 0.04, -25.0)], "amarelo", normal=(0, 1.0, 0))
    k.caixa((0, 0.0, 24.85), (27.0, 0.04, 0.15), "aco", ocl=False)
    for x in np.arange(-26.0, 26.5, 1.3):
        k.caixa((x, 0.05, 24.85), (0.25, 0.02, 0.05), "aco_escuro", ocl=False)
    Rb = np.column_stack([(1.0, 0, 0), (0, 0, -1.0), (0, 1.0, 0)])
    for s in (-1, 1):
        # barreira New Jersey (prisma extrudado ao longo de Z)
        pts = [(27.2, 0.0), (28.1, 0.0), (28.1, 1.1), (27.85, 1.1), (27.2, 0.25)]
        if s < 0:
            pts = [(-x, y) for (x, y) in pts]
        k.prisma(pts, -25.0, 25.0, "concreto", R=Rb, b=0.0)
        k.caixa((s * 27.97, 1.12, 0), (0.13, 0.03, 25.0), "faixa", ocl=False)
        # guarda-corpo sobre a barreira
        xg = s * 28.0
        for z in np.arange(-23.75, 25.0, 2.5):
            k.caixa((xg, 1.65, z), (0.05, 0.55, 0.05), "aco", ocl=False)
        k.caixa((xg, 2.15, 0), (0.06, 0.05, 25.0), "aco", ocl=False)
        k.caixa((xg, 1.7, 0), (0.04, 0.04, 25.0), "aco", ocl=False)
        # cornija com pingadeira e bandeja de cabos
        k.caixa((s * 29.45, -0.6, 0), (0.55, 1.0, 25.0), "concreto", b=0.12, sem=("+z", "-z"))
        k.caixa((s * 29.55, -1.85, 0), (0.45, 0.22, 25.0), "concreto", b=0.06, sem=("+z", "-z"))
        k.caixa((s * 30.15, -1.0, 0), (0.12, 0.25, 25.0), "aco_escuro", ocl=False, sem=("+z", "-z"))
        for z in np.arange(-22.5, 25.0, 5.0):
            k.caixa((s * 30.1, -1.25, z), (0.08, 0.08, 0.06), "aco", ocl=False)
        # ralos
        for z in (-15.0, 0.0, 15.0):
            k.poli([(s * 26.9 - 0.3, 0.035, z - 0.6), (s * 26.9 - 0.3, 0.035, z + 0.6), (s * 26.9 + 0.3, 0.035, z + 0.6),
                    (s * 26.9 + 0.3, 0.035, z - 0.6)], "aco_escuro", normal=(0, 1.0, 0))
    # vigas-caixão sob a laje
    for x in (-20.0, -7.0, 7.0, 20.0):
        k.caixa((x, -3.4, 0), (2.4, 1.0, 25.0), "concreto", b=0.15, sem=("+z", "-z"))
    k.caixa((0, -3.4, 0), (22.0, 0.9, 0.6), "concreto", b=0.08)
    # pilar-martelo
    k.caixa((0, -5.6, 0), (22.0, 1.2, 2.4), "concreto", b=0.25)
    for x in (-17.0, 17.0):
        k.caixa((x, -12.4, 0), (2.0, 5.8, 2.0), "concreto", b=0.3)
        k.caixa((x, -18.0, 0), (2.8, 0.5, 2.8), "concreto", b=0.15)
        for z in (-0.9, 0.9):
            k.caixa((x, -4.35, z), (0.5, 0.07, 0.4), "aco_escuro", ocl=False)


def poste(k):
    """Poste do viaduto: base com parafusos, fuste octogonal afunilado, braço
    curvo e luminária chanfrada (luz para baixo). Braço aponta para -X."""
    k.caixa((0, 0.1, 0), (0.35, 0.1, 0.35), "aco_escuro", b=0.04)
    for (x, z) in ((-0.25, -0.25), (0.25, -0.25), (-0.25, 0.25), (0.25, 0.25)):
        k.revolucao([(0.0, 0.2), (0.05, 0.2), (0.05, 0.28), (0.0, 0.28)], 6, "aco", c=(x, 0, z), suave=False, ocl=False)
    k.revolucao([(0.2, 0.2), (0.2, 0.9), (0.16, 1.0), (0.11, 7.6), (0.0, 7.7)], 8, "aco_escuro", suave=False)
    caminho = [np.array([0, 7.2, 0]) + np.array([-math.sin(t) * 1.4, (1 - math.cos(t)) * 0.0 + math.sin(t) * 0.6, 0]) for t in np.linspace(0, math.pi / 2, 5)]
    caminho += [np.array([-2.6, 7.8, 0])]
    k.varrer(caminho, [(-0.06, -0.06), (0.06, -0.06), (0.06, 0.06), (-0.06, 0.06)], "aco_escuro", up=(0, 0, 1))
    with k.em((-3.1, 7.75, 0)):
        k.prisma([(-0.7, -0.28), (0.7, -0.28), (0.55, 0.28), (-0.55, 0.28)], -0.12, 0.1, "aco_escuro", b=0.04,
                 R=np.column_stack([(1.0, 0, 0), (0, 1.0, 0), (0, 0, 1.0)]))
        k.caixa((0, -0.13, 0), (0.6, 0.02, 0.22), "luz_quente", ocl=False)


def muro_lago(k):
    """Muro de contenção do lago (50 m em Z, topo em y=0): contrafortes do
    lado do metal, capeamento de aço com faixa zebrada e cabeços."""
    k.caixa((0, -3.75, 0), (1.5, 3.75, 25.0), "concreto", b=0.0, sem=("+z", "-z", "-y"))
    k.caixa((0, 0.08, 0), (1.6, 0.08, 25.0), "aco_escuro", ocl=False, sem=("+z", "-z"))
    k.caixa((1.55, 0.0, 0), (0.06, 0.12, 25.0), "faixa", ocl=False, sem=("+z", "-z"))
    Rb = np.column_stack([(0, 0, 1.0), (1.0, 0, 0), (0, 1.0, 0)])
    for z in np.arange(-21.0, 25.0, 8.0):
        k.prisma([(1.4, -7.5), (4.0, -7.5), (1.4, -1.0)], z - 0.6, z + 0.6, "concreto", R=np.column_stack([(1.0, 0, 0), (0, 0, -1.0), (0, 1.0, 0)]))
    for z in np.arange(-18.0, 25.0, 12.0):
        k.revolucao([(0.35, 0.16), (0.35, 0.6), (0.5, 0.7), (0.5, 0.85), (0.0, 0.9)], 8, "aco_escuro", c=(0.6, 0, z), suave=False)


# =============================================================================
#  Grande Forja: alto-forno e arco imperial
# =============================================================================
def alto_forno(k):
    """Alto-forno da Grande Forja (origem no chão; eixo do forno em x=-14):
    cadinho, rampa e cuba facetados com cintas de resfriamento, anel de vento
    (tubo circular) com ventaneiras, regenerador (Cowper), tomadas de gás e
    tubo descendente até o coletor de pó, plataformas, torre de escadas,
    ponte do skip e casa de corrida com a calha incandescente."""
    cx = -14.0
    seg = 16
    perfil = [(0.0, 0.0), (9.5, 0.0), (9.5, 2.0), (8.6, 2.6), (8.0, 2.6), (8.0, 12.0), (9.6, 18.0), (7.2, 46.0), (6.4, 50.0),
              (6.4, 52.0), (3.6, 56.0), (0.0, 56.5)]
    k.revolucao(perfil, seg, "aco_escuro", c=(cx, 0, 0), suave=False, quina=1.0)
    for y in (6.0, 10.0, 24.0, 36.0):
        r = 8.0 if y < 12 else (9.6 + (7.2 - 9.6) * (y - 18.0) / 28.0 if y > 18 else 8.0 + 1.6 * (y - 12) / 6)
        anel_chanfrado(k, (cx, y, 0), r - 0.05, r + 0.3, 0.0, 0.7, "oxido", seg=seg, suave=False)
    # anel de vento e ventaneiras
    pts = [np.array([cx + math.cos(a) * 12.5, 16.0, math.sin(a) * 12.5]) for a in np.arange(20) * TAU / 20]
    sec10 = [(math.cos(a) * 1.05, math.sin(a) * 1.05) for a in np.arange(10) * TAU / 10]
    k.varrer(pts, sec10, "oxido", up=(0, 1, 0), fechado=True, suave=True)
    for i in range(10):
        a = (i + 0.5) * TAU / 10
        d = np.array([math.cos(a), 0, math.sin(a)])
        p0 = np.array([cx, 15.2, 0]) + d * 12.4
        p1 = np.array([cx, 11.0, 0]) + d * 8.1
        tubo(k, p0, p1, 0.32, "aco", seg=8, suave=False)
        anel_chanfrado(k, p1 + d * 0.6 + np.array([0, 0.3, 0]), 0.3, 0.48, -0.15, 0.15, "aco_escuro", seg=8, R=base_y(p0 - p1), suave=False)
    # plataformas com guarda-corpo
    for (yp, rp) in ((12.6, 11.0), (30.0, 10.4)):
        anel_chanfrado(k, (cx, yp - 0.25, 0), rp - 2.6, rp, 0.0, 0.25, "aco_escuro", seg=seg, suave=False)
        guarda_corpo(k, [(cx + math.cos(a) * (rp - 0.1), yp, math.sin(a) * (rp - 0.1)) for a in np.arange(12) * TAU / 12],
                     alt=1.1, slot="amarelo", passo=9, rodape=False, fechado=True)
        for a in np.arange(8) * TAU / 8:
            d = np.array([math.cos(a), 0, math.sin(a)])
            k.viga(np.array([cx, yp - 0.3, 0]) + d * (rp - 0.2), np.array([cx, yp - 4.0, 0]) + d * (rp - 2.6), 0.3, 0.3, "aco_escuro", ocl=False)
    # tomadas de gás, tubo descendente e coletor de pó
    for a in (0.6, 2.2, 3.8, 5.4):
        d = np.array([math.cos(a), 0, math.sin(a)])
        tubo(k, np.array([cx, 53.0, 0]) + d * 4.6, np.array([cx, 66.0, 0]) + d * 4.0, 0.9, "aco", seg=10)
    k.caixa((cx, 66.5, 0), (5.2, 0.9, 5.2), "aco_escuro", b=0.2)
    caminho = [np.array([cx, 67.0, 0]) + np.array([0, 0, 0]),
               np.array([cx - 3.0, 70.0, -3.0]), np.array([cx - 10.0, 70.5, -9.0]),
               np.array([cx - 16.0, 66.0, -14.0]), np.array([cx - 18.0, 50.0, -16.0]), np.array([cx - 18.0, 34.0, -16.0])]
    k.varrer(caminho, [(math.cos(a) * 1.5, math.sin(a) * 1.5) for a in np.arange(12) * TAU / 12], "aco", up=(1, 0, 0), suave=True)
    with k.em((cx - 18.0, 0, -16.0)):
        k.revolucao([(0.0, 14.0), (2.2, 18.0), (5.5, 22.0), (5.5, 30.0), (4.0, 33.0), (1.6, 34.0), (0.0, 34.2)], 12, "oxido", suave=False, quina=1.0)
        for (x, z) in ((-3.8, -3.8), (3.8, -3.8), (-3.8, 3.8), (3.8, 3.8)):
            k.caixa((x, 11.0, z), (0.45, 11.0, 0.45), "aco_escuro", b=0.08)
        for y in (6.0, 14.0):
            for (a, b) in (((-3.8, -3.8), (3.8, -3.8)), ((3.8, -3.8), (3.8, 3.8)), ((3.8, 3.8), (-3.8, 3.8)), ((-3.8, 3.8), (-3.8, -3.8))):
                k.viga((a[0], y, a[1]), (b[0], y + 6.0, b[1]), 0.2, 0.2, "aco_escuro", ocl=False)
    # regenerador (Cowper) e tubo de ar quente
    with k.em((cx - 4.0, 0, 19.0)):
        k.revolucao([(0.0, 0.0), (6.4, 0.0), (6.4, 1.2), (5.6, 1.6), (5.6, 34.0), (4.9, 37.0), (3.2, 39.8), (1.2, 41.0), (0.0, 41.2)],
                    seg, "concreto_claro", suave=False, quina=1.0)
        for y in (12.0, 26.0):
            anel_chanfrado(k, (0, y, 0), 5.55, 5.85, 0.0, 0.6, "aco_escuro", seg=seg, suave=False)
        escada_marinheiro(k, (5.65, 1.6, 0), 32.0, (1, 0, 0), passo=1.3, passo_aro=3.2, desde=3.0)
        luz_aviso(k, (0, 41.2, 0), esc=2.0, rnd_fase=2)
    tubo(k, (cx - 4.0, 24.0, 13.5), (cx - 4.0, 24.0, 2.0), 1.1, "oxido", seg=12)
    k.varrer([np.array([cx - 4.0, 24.0, 13.6]), np.array([cx - 4.0, 24.0, 12.0]), np.array([cx + 3.0, 20.0, 11.6]), np.array([cx + 4.6, 16.0, 11.2])],
             [(math.cos(a) * 1.05, math.sin(a) * 1.05) for a in np.arange(12) * TAU / 12], "oxido", up=(0, 1, 0), suave=True)
    for z in (17.5, 15.0):
        flange(k, (cx - 4.0, 24.0, z), (0, 0, 1), 1.05, 1.4, 0.35, seg=12)
    valvula(k, (cx - 4.0, 24.0, 15.8), (0, 0, 1), 1.0)
    # torre de escadas treliçada
    trelica_caixa(k, (cx + 7.5, 0.0, 9.0), (cx + 7.5, 52.0, 9.0), 4.0, 9, "aco_escuro", corda=0.3, barra=0.14)
    for j in range(13):
        y0, y1 = j * 4.0, (j + 1) * 4.0
        za, zb = (7.4, 10.6) if j % 2 == 0 else (10.6, 7.4)
        k.viga((cx + 7.5, y0, za), (cx + 7.5, y1, zb), 1.0, 0.1, "amarelo", up=(0, 1, 0), ocl=False)
    k.viga((cx + 7.5, 52.0, 9.0), (cx + 3.0, 52.0, 4.0), 1.2, 0.12, "aco_escuro", up=(0, 1, 0), ocl=False)
    # ponte do skip (inclinada até o topo)
    trelica_caixa(k, (cx + 34.0, 0.0, -6.0), (cx + 4.0, 57.0, -3.0), 3.2, 12, "aco_escuro", corda=0.34, barra=0.16, lado=(0, 0, 1))
    k.caixa((cx + 34.0, 0.6, -6.0), (2.6, 0.6, 2.6), "concreto", b=0.15)
    trelica_caixa(k, (cx + 19.0, 0.0, -4.5), (cx + 19.0, 28.0, -4.5), 2.4, 5, "aco_escuro", corda=0.3, barra=0.14)
    # casa de corrida: galpão com a boca incandescente virada para +X
    hx0, hx1 = cx + 8.0, cx + 22.0
    k.caixa(((hx0 + hx1) * 0.5, 8.0, -1.0), ((hx1 - hx0) * 0.5, 8.0, 9.0), "painel", sem=("-y",))
    k.prisma([(-9.0, 16.0), (9.0, 16.0), (0.0, 20.5)], hx0, hx1, "telhado", c=(0, 0, -1.0),
             R=np.column_stack([(0, 0, 1.0), (1.0, 0, 0), (0, 1.0, 0)]))
    k.caixa(((hx0 + hx1) * 0.5, 20.9, -1.0), ((hx1 - hx0) * 0.5 - 1.0, 0.6, 1.4), "aco_escuro", b=0.1)
    for z in np.arange(-9.6, 8.5, 0.9):
        if abs(z + 1.0) > 4.3:
            k.caixa((hx1 + 0.06, 8.0, z), (0.07, 7.8, 0.08), "painel", sem=("-x",), ocl=False)
    k.poli([(hx1 + 0.02, 0.0, -5.0), (hx1 + 0.02, 0.0, 3.0), (hx1 + 0.02, 9.5, 3.0), (hx1 + 0.02, 9.5, -5.0)], "brasa", normal=(1.0, 0, 0))
    for z in (-5.3, 3.3):
        k.caixa((hx1 + 0.3, 5.0, z), (0.3, 5.0, 0.3), "faixa", b=0.05)
    k.caixa((hx1 + 0.3, 10.1, -1.0), (0.3, 0.6, 4.6), "faixa", b=0.05)
    k.caixa((hx1 + 1.0, 12.5, -1.0), (1.2, 0.12, 5.5), "aco_escuro", b=0.04, R=rot_z(-10))
    with k.em((hx1 + 5.5, 1.6, -1.0)):
        calha(k)
    k.poli([(hx1 + 10.5, 0.15, -3.5), (hx1 + 10.5, 0.15, 1.5), (hx1 + 15.5, 0.15, 1.5), (hx1 + 15.5, 0.15, -3.5)], "brasa", normal=(0, 1.0, 0))
    anel_chanfrado(k, (hx1 + 13.0, 0.0, -1.0), 2.4, 3.2, 0.0, 0.8, "concreto", seg=8, suave=False)
    # luzes de aviso no topo
    for (x, y, z) in ((cx + 5.0, 67.6, 5.0), (cx - 5.0, 67.6, -5.0), (cx + 7.5, 52.4, 11.0)):
        luz_aviso(k, (x, y, z), esc=2.0)


def arco_imperial(k):
    """Arco imperial sobre o viaduto (origem no chão do viaduto, PISO;
    topo da viga em y=52+5): pilares escalonados com nervuras e faixas,
    viga com painéis rebaixados e chevrons, brasão facetado com coroa."""
    topo = 52.0
    for s in (-1, 1):
        x = s * 36.0
        k.caixa((x, 2.0, 0), (5.0, 2.0, 5.0), "concreto", b=0.3)
        k.caixa((x, 5.5, 0), (4.0, 1.5, 4.0), "concreto", b=0.25)
        k.caixa((x, 7.0 + (topo - 7.0) * 0.5, 0), (2.6, (topo - 7.0) * 0.5, 2.6), "aco_escuro", b=0.25)
        for (sx, sz) in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
            k.caixa((x + sx * 2.55, 7.0 + (topo - 7.0) * 0.5, sz * 2.55), (0.45, (topo - 7.0) * 0.5, 0.45), "aco", b=0.1)
        for zf in (1, -1):
            k.caixa((x, 7.0 + (topo - 7.0) * 0.5, zf * 2.7), (1.0, (topo - 7.0) * 0.5 - 1.0, 0.18), "emblema" if zf > 0 else "aco", b=0.05, ocl=False)
        for y in (12.0, 30.0):
            k.caixa((x, y, 0), (2.9, 0.6, 2.9), "faixa", b=0.1)
        k.caixa((x, topo - 1.0, 0), (3.4, 1.0, 3.4), "concreto", b=0.2)
    # viga
    k.caixa((0, topo + 2.5, 0), (40.0, 2.5, 2.6), "aco_escuro", b=0.3)
    k.caixa((0, topo + 5.2, 0), (40.5, 0.2, 2.9), "aco", b=0.06)
    k.caixa((0, topo - 0.2, 0), (40.5, 0.2, 2.9), "aco", b=0.06)
    for i in range(10):
        x = -33.0 + i * 7.33
        k.caixa((x, topo + 2.5, 2.55), (3.0, 1.6, 0.12), "concreto", b=0.05)
        k.caixa((x, topo + 2.5, 2.7), (2.2, 0.18, 0.05), "emblema", ocl=False)
    # brasão no topo
    with k.em((0, topo + 11.0, 0)):
        R = np.column_stack([(1.0, 0, 0), (0, 0, -1.0), (0, 1.0, 0)])
        oct8 = [(math.cos(a) * 5.5, math.sin(a) * 5.5) for a in np.arange(8) * TAU / 8 + TAU / 16]
        k.prisma(oct8, -0.6, 0.6, "aco_escuro", b=0.2, R=R)
        k.prisma([(x * 0.82, z * 0.82) for x, z in oct8], -0.9, -0.6, "emblema", b=0.1, R=R, ocl=False)
        k.caixa((0, 0.5, 1.05), (3.8, 1.0, 0.2), "aco_escuro", b=0.1)
        k.caixa((0, 0.5, 1.28), (3.4, 0.55, 0.05), "luz_vermelha", ocl=False, rnd=(0.0, 0.95))
        for (x, h) in ((-3.2, 2.2), (-1.6, 3.0), (0.0, 3.8), (1.6, 3.0), (3.2, 2.2)):
            k.prisma([(-0.75, 0.0), (0.75, 0.0), (0.0, h)], -0.25, 0.25, "emblema", c=(x, 4.6, 0), R=R, b=0.05)
        for s in (-1, 1):
            k.prisma([(0.0, 0.0), (6.0, 1.5), (6.0, -0.5), (0.0, -3.0)] if s > 0 else [(0.0, 0.0), (0.0, -3.0), (-6.0, -0.5), (-6.0, 1.5)],
                     -0.3, 0.3, "aco_escuro", c=(s * 5.0, 0.5, -0.2), R=R, b=0.08)
        k.caixa((0, -6.2, 0), (0.8, 1.2, 0.8), "aco_escuro", b=0.1)
    for s in (-1, 1):
        luz_aviso(k, (s * 39.0, topo + 5.4, 0), esc=2.2, rnd_fase=0 if s < 0 else 1)


# =============================================================================
#  Registro e programa principal
# =============================================================================
MODELOS = {}
for _i, _f in enumerate((predio_0, predio_1, predio_2, predio_3, predio_4, predio_5)):
    MODELOS["predio_%d" % _i] = ((lambda k, f=_f: f(k, 0)), 2.0, 0.0)
    MODELOS["predio_%d_lod" % _i] = ((lambda k, f=_f: f(k, 1)), 2.0, 0.0)
MODELOS.update({
    "torre_resfr": ((lambda k: torre_resfr(k, 0)), 3.0, -0.5),
    "torre_resfr_lod": ((lambda k: torre_resfr(k, 1)), 3.0, -0.5),
    "chamine": ((lambda k: chamine(k, 0)), 1.5, 0.0),
    "chamine_lod": ((lambda k: chamine(k, 1)), 1.5, 0.0),
    "cacamba": (cacamba, 1.0, None),
    "cacamba_portico": (cacamba_portico, 1.0, -36.0),
    "jorro": (jorro, 1.0, None),
    "respingo": (respingo, 1.0, None),
    "guindaste_torre": (guindaste_torre, 1.0, -1.0),
    "guindaste_giro": (guindaste_giro, 1.0, None),
    "guindaste_carga": (guindaste_carga, 0.6, None),
    "grua_mastro": (grua_mastro, 1.0, -1.0),
    "grua_lanca": (grua_lanca, 0.8, None),
    "tubo_obst": (tubo_obst, 0.8, None),
    "tubo_perna": (tubo_perna, 0.5, None),
    "tubo_base": (tubo_base, 0.3, 0.0),
    "tanque_esferico": (tanque_esferico, 1.2, 0.0),
    "container": (container, 0.5, None),
    "spreader": (spreader, 0.5, None),
    "cabo": (cabo, 0.5, None),
    "viga_containers": (viga_containers, 1.0, -34.0),
    "pilone": (pilone, 0.8, 0.0),
    "portao": (portao, 1.0, 0.0),
    "feixe": (feixe, 1.0, None),
    "gerador": (gerador, 0.6, None),
    "telao": (telao, 1.0, -38.5),
    "viaduto": (viaduto, 1.2, -18.5),
    "poste": (poste, 0.5, 0.0),
    "muro_lago": (muro_lago, 1.0, None),
    "alto_forno": (alto_forno, 2.0, 0.0),
    "arco_imperial": (arco_imperial, 2.0, 0.0),
    "calha": (calha, 0.6, None),
})


def construir(nomes):
    nos = {}
    for nome in nomes:
        f, esc, chao = MODELOS[nome]
        t0 = time.time()
        k = Kit(escala_ao=esc, chao=chao, semente=sum(ord(c) * (i + 1) for i, c in enumerate(nome)))
        k.no("")
        f(k)
        out = k.finalizar(nome)
        tri = sum(len(v[4]) for v in out.values())
        print("  %-20s %6d tri  %4d oclusores  %.1fs" % (nome, tri, len(k.ocl), time.time() - t0))
        nos.update(out)
    return nos


if __name__ == "__main__":
    so = None
    saida = SAIDA
    for a in sys.argv[1:]:
        if a.startswith("--so="):
            so = a[5:].split(",")
        if a.startswith("--saida="):
            saida = a[8:]
    nomes = [n for n in MODELOS if so is None or any(n == s or (s.endswith("*") and n.startswith(s[:-1])) for s in so)]
    t0 = time.time()
    nos = construir(nomes)
    exportar_glb(nos, saida)
    print("ferrum.glb: %d nós, %d tri no total, %.1fs -> %s" % (len(nos), sum(len(v[4]) for v in nos.values()), time.time() - t0,
                                                              os.path.normpath(saida)))

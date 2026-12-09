"""
GALÁXIA X — FAUNA DE VERDÂNIA: os bichos da fase da selva, esculpidos em
alta resolução e com ESQUELETO de verdade (pele com pesos de osso).

Gera res://modelos3d/fauna_selva.glb, lido por ModelosFauna
(scripts/modelos_fauna.gd). Cada espécie vira, no .glb:
  - uma árvore de juntas "<espécie>_<osso>" (o Godot importa como Skeleton3D);
  - uma malha com pele "<espécie>_malha" (uma superfície por material:
    pele, duro, olho, membrana e, no colosso, rocha), presa às juntas por
    JOINTS_0/WEIGHTS_0 (até 4 ossos por vértice).

Espécies (todas originais, frente = -Z, cima = +Y, pés em y = 0, metros):
  gargalao   pescoçudo gigante de manada: pescoço de 7 m com franja de
             velas membranosas, placas dérmicas em losango no dorso, pernas
             colunares de dedos com unhas, cauda que termina num leque
  corisco    predador bípede veloz, listrado: olhos em PEDÚNCULOS que giram
             sozinhos, mandíbula serrilhada, crista de espinhos, garra em foice
  bicudo     herbívoro quadrúpede de bico curvo e CAPACETE ósseo (crista em
             lâmina com janelas e serrilha), armadura de escudos no dorso
  saltim     saltador pequeno de bando: pernas de mola, pés compridos, OLHOS
             NA PONTA DAS ANTENAS, cauda com folha
  pandorga   planador de quatro asas de membrana esticadas em dedos longos
  morrao     COLOSSO de seis patas: carapaça de rocha com musgo no dorso,
             pele de elefante em dobras fundas, cabeçorra de pálpebras pesadas

Pele e placas saem do escultor SDF (sdf.py/mar.py) por DUAL CONTOURING
(quinas vivas). Olhos, pálpebras e membranas são malhas diretas (esferas e
lâminas com a resolução certa). Os pesos de osso são calculados aqui: cada
primitiva do SDF é marcada com o osso dono (Bicho.em); a distância de cada
vértice ao "pedaço" de cada osso dá os pesos (mínimo suave, até 4 ossos) —
a pele dobra contínua nas juntas, sem emendas.

Atributos gravados (lidos pelos shaders de ModelosFauna):
  COLOR    R = oclusão, G = convexidade, B = normal.y de repouso (0..1)
  UV       (x, y) do vértice NA POSE DE REPOUSO; UV2 = (z, marca)
           marca na pele: 0 pele, 1 pálpebra, 2 luz, 3 boca
           marca no duro: 0 placa/osso, 1 garra/dente/bico/chifre
           marca na rocha: 0 rocha, 1 musgo
  olho     UV = (x, y) e UV2.x = z da direção no referencial do olho
           (z = para onde ele olha): a íris e a pupila saem no shader
  membrana UV = (u ao longo, v da base à borda), UV2 = (raio, 0)

Uso:  python fauna_selva.py [--so=gargalao,corisco] [--saida=arquivo.glb]
Com --so, as outras espécies vêm do cache (_cache_fauna/<espécie>.npz).
"""
import inspect
import json
import math
import os
import struct
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_fauna", "numba"))
os.environ.setdefault("NUMBA_NUM_THREADS", "3")

import numpy as np  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import (Modelo, base_y, SUBTRAIR, TEMP_INICIO, TEMP_SUBTRAIR, TEMP_UNIR,  # noqa: E402,F401
                 TEMP_INTERSECTAR, DESLOCAR)
import mar  # noqa: E402

SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "fauna_selva.glb")
CACHE = os.path.join(AQUI, "_cache_fauna")
CIMA = np.array([0.0, 1.0, 0.0])

# material (superfície) e marca de cada campo do SDF
SUPERFICIE = {"pele": ("pele", 0), "luz": ("pele", 2), "placa": ("duro", 0), "garra": ("duro", 1),
              "rocha": ("rocha", 0), "musgo": ("rocha", 1)}


# =============================================================================
#  Utilidades de vetor
# =============================================================================
def nz(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-12)


def V(*a):
    return np.array(a, float)


def girar(v, eixo, ang):
    """Rodrigues: gira v em torno de eixo por ang (radianos)."""
    v = np.asarray(v, float)
    k = nz(eixo)
    return v * math.cos(ang) + np.cross(k, v) * math.sin(ang) + k * np.dot(k, v) * (1 - math.cos(ang))


def rot_eixo(eixo, graus):
    k = nz(eixo)
    a = math.radians(graus)
    K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + math.sin(a) * K + (1 - math.cos(a)) * (K @ K)


def catmull(pts, n):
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


def interp(t, xs, ys):
    return float(np.interp(t, xs, ys))


def espelho(p):
    return np.array([-p[0], p[1], p[2]], float)


def quadro(frente, cima=(0, 1, 0)):
    """Base (R, U, F) ortonormal: F = frente, U ~ cima, R = U x F... no
    referencial do Godot (frente = -Z local): colunas X = R, Y = U, Z = -F."""
    F = nz(frente)
    U = np.asarray(cima, float)
    U = nz(U - F * U.dot(F))
    R = np.cross(U, -F)
    return R, U, F


# =============================================================================
#  O BICHO: SDF + esqueleto + malhas diretas
# =============================================================================
class Bicho:
    def __init__(self, nome, campos, suave=0.2):
        self.nome = nome
        self.m = Modelo(list(campos))
        self.ossos = []          # dict(nome, pai, pos, R)
        self.ix = {}
        self.tags = []
        self.atual = -1
        self.suave = suave       # largura (m) da mistura de pesos entre ossos
        self.rigidez = {}        # osso -> fator na largura (pernas mais secas)
        self.diretas = []        # (superficie, malha, pesos) malhas diretas
        self.boca = []           # caixas (centro, meia, R) que marcam a boca
        self.passo = 0.05
        self.caixa = None
        self.alvos = {}
        self.duros = {}

    # --- esqueleto ----------------------------------------------------------
    def osso(self, nome, pai, pos, R=None):
        assert nome not in self.ix, nome
        self.ix[nome] = len(self.ossos)
        self.ossos.append(dict(nome=nome, pai=-1 if pai is None else self.ix[pai],
                               pos=np.array(pos, float), R=np.eye(3) if R is None else np.array(R, float)))
        return np.array(pos, float)

    def p(self, nome):
        return self.ossos[self.ix[nome]]["pos"].copy()

    def cadeia(self, prefixo, pai, pts):
        nomes = []
        for i, q in enumerate(pts):
            nome = "%s%d" % (prefixo, i)
            self.osso(nome, pai if i == 0 else nomes[-1], q)
            nomes.append(nome)
        return nomes

    # --- marcação das primitivas -----------------------------------------
    def _sync(self):
        while len(self.tags) < len(self.m.prims):
            self.tags.append(self.atual)

    def em(self, nome):
        self._sync()
        self.atual = self.ix[nome]
        return self.m

    # --- malhas diretas ----------------------------------------------------
    def direta(self, superficie, malha, osso=None, pesos_de=None, marca=None):
        """osso: preso rígido nesse osso; pesos_de: pesos pela distância aos
        pedaços desse campo do SDF (membranas seguem o corpo por baixo)."""
        if marca is not None:
            malha["uv2"][:, 1] = marca
        self.diretas.append((superficie, malha, osso, pesos_de))


def osso_na_cadeia(p, cabecas):
    """Índice do osso da cadeia (pontos das cabeças em ordem) dono do ponto:
    o do trecho de polilinha mais próximo."""
    melhor, idx = 1e9, 0
    for i in range(len(cabecas)):
        a = cabecas[i]
        b = cabecas[i + 1] if i + 1 < len(cabecas) else a + (a - cabecas[i - 1]) * 0.8
        ab = b - a
        t = np.clip((p - a).dot(ab) / max(ab.dot(ab), 1e-9), 0.0, 1.0)
        d = np.linalg.norm(p - (a + ab * t))
        if d < melhor - 1e-9:
            melhor, idx = d, i
    return idx


def tubo_cadeia(b, campo, pts, raios, ossos, k=0.0, k_junta=None, op=sdf.UNIR):
    """Tubo por uma curva; cada trecho fica com o osso da cadeia mais perto."""
    cab = [b.p(o) for o in ossos]
    for i in range(len(pts) - 1):
        meio = (np.asarray(pts[i]) + np.asarray(pts[i + 1])) * 0.5
        o = ossos[osso_na_cadeia(meio, cab)]
        b.em(o).cone(campo, pts[i], pts[i + 1], raios[i], raios[i + 1],
                     k=k if i == 0 else (k * 0.5 if k_junta is None else k_junta), op=op)


# =============================================================================
#  Ferramentas de escultura (SDF)
# =============================================================================
def _dist_grad(m, fi, p, eps=0.004):
    d = np.eye(3) * eps
    todos = np.concatenate([p, p + d[0], p - d[0], p + d[1], p - d[1], p + d[2], p - d[2]])
    v = sdf.avaliar_pontos(m, todos)[:, fi].reshape(7, -1)
    g = np.stack([v[1] - v[2], v[3] - v[4], v[5] - v[6]], axis=1)
    g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-12)
    return v[0], g


FALHAS_PROJ = []


def projetar(m, campo, pts, desloc=0.0, it=12):
    """Leva pontos até a superfície do campo (descida pelo gradiente) e os
    afasta 'desloc' ao longo da normal. Devolve (pontos, normais)."""
    fi = m.campos.index(campo)
    p = np.atleast_2d(np.array(pts, float)).copy()
    for _ in range(it):
        d, g = _dist_grad(m, fi, p)
        ok = np.abs(d) < 1e8
        p[ok] -= g[ok] * d[ok, None]
    d, g = _dist_grad(m, fi, p)
    ruim = ~(np.abs(d) < 0.03)
    if ruim.any():
        FALHAS_PROJ.append((int(ruim.sum()), inspect.stack()[1].lineno))
    return p + g * desloc, g


def na_pele(m, campo, p, tol=0.03):
    """True se o ponto (já projetado) está mesmo na superfície do campo:
    a descida pelo gradiente falha longe de peças finas (ponta da cauda)."""
    d, _ = _dist_grad(m, m.campos.index(campo), np.atleast_2d(np.asarray(p, float)))
    return bool(abs(d[0]) < tol)


def corte(m, campo, normal, ponto, k=0.0, ext=3.0):
    """Corte seco por semiespaço (grupo temporário): some o lado da normal."""
    n = nz(normal)
    m.caixa(campo, np.asarray(ponto, float) + n * ext, (ext, ext, ext), rot=base_y(n), k=k, op=TEMP_SUBTRAIR)


def lamina(m, campo, base, ponta, largura, espessura, eixo_largura, k=0.0):
    """Espinho/garra de quatro quinas vivas (seção em losango)."""
    base = np.asarray(base, float)
    ponta = np.asarray(ponta, float)
    eixo = nz(ponta - base)
    L = np.linalg.norm(ponta - base)
    u = np.asarray(eixo_largura, float)
    u = nz(u - eixo * u.dot(eixo))
    v = np.cross(eixo, u)
    m.cone(campo, base, ponta, largura, max(largura * 0.03, 0.004), op=TEMP_INICIO)
    for su in (-1, 1):
        for sv in (-1, 1):
            n = su * u / largura + sv * v / espessura
            nn = np.linalg.norm(n)
            corte(m, campo, n / nn, base + n / (nn * nn), ext=L + largura)
    return m.gravar(campo, k)


def garra_curva(m, campo, base, dir_, cima, L, larg, curva=0.5, n=4, k=0.01):
    """Garra/unha curva em foice: cones afinando ao longo de um arco."""
    d = nz(dir_)
    c = nz(cima)
    pts = []
    for i in range(n + 1):
        t = i / n
        ang = curva * t * t
        q = d * math.cos(ang) - c * math.sin(ang)
        pts.append(np.asarray(base, float) + q * L * t)
    for i in range(n):
        r0 = larg * (1 - i / n) + 0.004
        r1 = larg * (1 - (i + 1) / n) + 0.003
        m.cone(campo, pts[i], pts[i + 1], r0, r1, k=k if i == 0 else 0.0)
    return pts[-1]


def sulco_anel(m, campo, c, eixo, R, r, k=0.0):
    """Dobra de pele: anel (toro) subtraído em volta de um membro/pescoço."""
    m.toro(campo, c, R, r, rot=base_y(eixo), k=k, op=SUBTRAIR)


def escama_quilha(m, campo, p, n, frente, comp, larg, alto, k=0.02):
    """Escudo dérmico em losango com quilha: base achatada + crista viva."""
    if not np.all(np.isfinite(p)) or not np.all(np.isfinite(n)) or np.linalg.norm(n) < 0.5:
        return      # ponto fora do alcance da projeção: sem escudo
    R = base_y(n, frente)
    m.elipsoide(campo, p, (comp, alto * 0.55, larg), rot=R, k=k)
    f = nz(frente - n * np.dot(frente, n))
    lamina(m, campo, p - f * comp * 0.9 + n * alto * 0.15, p + f * comp * 0.9 + n * alto * 0.15, alto * 0.75, larg * 0.35, n, k=0.0)


# =============================================================================
#  Malhas diretas (olhos, pálpebras, membranas)
# =============================================================================
def malha_vazia():
    return dict(v=np.zeros((0, 3), np.float32), n=np.zeros((0, 3), np.float32), c=np.zeros((0, 4), np.uint8),
                f=np.zeros((0, 3), np.uint32), uv=np.zeros((0, 2), np.float32), uv2=np.zeros((0, 2), np.float32))


def juntar(*ds):
    ds = [d for d in ds if d is not None and len(d["f"])]
    if not ds:
        return malha_vazia()
    out = {}
    off = 0
    fs = []
    for d in ds:
        fs.append(np.asarray(d["f"], np.int64) + off)
        off += len(d["v"])
    out["f"] = np.concatenate(fs).astype(np.uint32)
    for k in ("v", "n", "c", "uv", "uv2"):
        out[k] = np.concatenate([d[k] for d in ds])
    for k in ("j", "w"):
        if all(k in d for d in ds):
            out[k] = np.concatenate([d[k] for d in ds])
    return out


def grade_direta(P, N, UV, UV2, AO=None, fechar_u=False):
    """Malha de uma grade (nv x nu) de pontos. Faces na ordem certa para a
    normal dada."""
    nv, nu = P.shape[:2]
    idx = np.arange(nv * nu).reshape(nv, nu)
    fs = []
    cols = nu if fechar_u else nu - 1
    for i in range(nv - 1):
        for j in range(cols):
            j2 = (j + 1) % nu
            a, b, c, d = idx[i, j], idx[i, j2], idx[i + 1, j2], idx[i + 1, j]
            fs.append((a, b, c))
            fs.append((a, c, d))
    f = np.array(fs, np.int64)
    v = P.reshape(-1, 3)
    n = N.reshape(-1, 3)
    # confere a orientação com a normal pedida
    t = f[: min(len(f), 50)]
    fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    if (fn * n[t[:, 0]]).sum() < 0:
        f = f[:, ::-1]
    c = np.full((len(v), 4), 255, np.uint8)
    if AO is not None:
        c[:, 0] = (np.clip(AO.reshape(-1), 0, 1) * 255).astype(np.uint8)
    c[:, 1] = 128
    c[:, 2] = ((n[:, 1] * 0.5 + 0.5) * 255).astype(np.uint8)
    return dict(v=v.astype(np.float32), n=n.astype(np.float32), c=c, f=f.astype(np.uint32),
                uv=UV.reshape(-1, 2).astype(np.float32), uv2=UV2.reshape(-1, 2).astype(np.float32))


def esfera_olho(c, r, frente, cima=(0, 1, 0), n_lat=14, n_lon=20):
    """Globo ocular: UV = (x, y), UV2.x = z da direção local (z = olhar)."""
    R, U, F = quadro(frente, cima)
    P = np.zeros((n_lat + 1, n_lon, 3))
    N = np.zeros_like(P)
    UV = np.zeros((n_lat + 1, n_lon, 2))
    UV2 = np.zeros((n_lat + 1, n_lon, 2))
    for i in range(n_lat + 1):
        # mais anéis perto da frente (íris e pupila)
        a = math.pi * (i / n_lat) ** 1.25
        for j in range(n_lon):
            ph = 2 * math.pi * j / n_lon
            lx, ly, lz = math.sin(a) * math.cos(ph), math.sin(a) * math.sin(ph), math.cos(a)
            d = R * lx + U * ly + F * lz
            P[i, j] = np.asarray(c) + d * r
            N[i, j] = d
            UV[i, j] = (lx, ly)
            UV2[i, j] = (lz, 0.0)
    # o polo da frente vira um anel minúsculo (sem buraco visível)
    m = grade_direta(P, N, UV, UV2, fechar_u=True)
    m["c"][:, 0] = 255
    return m


def palpebra(c, r, frente, cima=(0, 1, 0), abertura=62.0, espessura=0.16, recuo=18.0, n_a=8, n_u=18):
    """Pálpebra de cima: casca esférica (raio r*1.06 .. r*(1.06+esp)) centrada
    num eixo inclinado para trás do "cima"; cobre até 'abertura' graus do
    centro. Girar o osso em torno de R fecha o olho. Com borda grossa."""
    R, U, F = quadro(frente, cima)
    eixo = nz(girar(U, R, math.radians(recuo)))      # inclina para trás
    # base local do cap: Z = eixo
    a1 = nz(np.cross(eixo, R))
    a2 = np.cross(eixo, a1)
    ri = r * 1.05
    ro = r * (1.05 + espessura)
    lim = math.radians(abertura)
    partes = []
    for raio, sinal in ((ro, 1.0), (ri, -1.0)):
        P = np.zeros((n_a + 1, n_u, 3))
        N = np.zeros_like(P)
        for i in range(n_a + 1):
            a = lim * i / n_a
            for j in range(n_u):
                ph = 2 * math.pi * j / n_u
                d = eixo * math.cos(a) + (a1 * math.cos(ph) + a2 * math.sin(ph)) * math.sin(a)
                P[i, j] = np.asarray(c) + d * raio
                N[i, j] = d * sinal
        AO = np.full((n_a + 1, n_u), 0.95 if sinal > 0 else 0.3)
        AO[-1] = 0.6
        uv = np.zeros((n_a + 1, n_u, 2))
        uv2 = np.zeros((n_a + 1, n_u, 2))
        partes.append(grade_direta(P, N, uv, uv2, AO, fechar_u=True))
    # borda: anel entre as duas cascas (pálpebra grossa, "cílio")
    P = np.zeros((3, n_u, 3))
    N = np.zeros_like(P)
    for j in range(n_u):
        ph = 2 * math.pi * j / n_u
        d = eixo * math.cos(lim) + (a1 * math.cos(ph) + a2 * math.sin(ph)) * math.sin(lim)
        t = nz(-eixo * math.sin(lim) + (a1 * math.cos(ph) + a2 * math.sin(ph)) * math.cos(lim))
        P[0, j] = np.asarray(c) + d * ri
        P[1, j] = np.asarray(c) + d * (ri + ro) * 0.5 + t * (ro - ri) * 0.6
        P[2, j] = np.asarray(c) + d * ro
        N[:, j] = t
    AO = np.full((3, n_u), 0.55)
    partes.append(grade_direta(P, N, np.zeros((3, n_u, 2)), np.zeros((3, n_u, 2)), AO, fechar_u=True))
    return juntar(*partes)


def lamina_membrana(base, topo, n_u=None, n_v=6, raio_uv=1.0, ao_base=0.55, curvar=None):
    """Membrana: lâmina entre uma linha de base e uma borda (listas de pontos
    de mesmo tamanho). UV = (u ao longo 0..1, v base->borda 0..1)."""
    base = [np.asarray(p, float) for p in base]
    topo = [np.asarray(p, float) for p in topo]
    nu = len(base)
    P = np.zeros((n_v + 1, nu, 3))
    for i in range(n_v + 1):
        t = i / n_v
        for j in range(nu):
            q = base[j] * (1 - t) + topo[j] * t
            if curvar is not None:
                q = q + curvar[j] * math.sin(math.pi * t) * 1.0
            P[i, j] = q
    # normais pela grade
    N = np.zeros_like(P)
    for i in range(n_v + 1):
        for j in range(nu):
            du = P[i, min(j + 1, nu - 1)] - P[i, max(j - 1, 0)]
            dv = P[min(i + 1, n_v), j] - P[max(i - 1, 0), j]
            N[i, j] = nz(np.cross(du, dv))
    UV = np.zeros((n_v + 1, nu, 2))
    UV2 = np.zeros((n_v + 1, nu, 2))
    for i in range(n_v + 1):
        for j in range(nu):
            UV[i, j] = (j / max(nu - 1, 1), i / n_v)
            UV2[i, j] = (raio_uv, 0)
    AO = np.zeros((n_v + 1, nu))
    for i in range(n_v + 1):
        AO[i] = ao_base + (1 - ao_base) * min(1.0, i / n_v * 2.5)
    return grade_direta(P, N, UV, UV2, AO)


# =============================================================================
#  Pesos dos ossos
# =============================================================================
def _submodelo(b, fi, osso):
    sub = Modelo(["x"])
    for i, pr in enumerate(b.m.prims):
        if b.tags[i] != osso or pr[2] != fi or pr[1] == DESLOCAR:
            continue
        t, op, ci, k, c, rot, par, rb = pr
        sub.prims.append((t, op, 0, k, c, rot, par, rb))
    return sub


def distancias_ossos(b, campo, pts):
    """(n_pts, n_ossos) distâncias até o pedaço de cada osso naquele campo."""
    b._sync()
    fi = b.m.campos.index(campo)
    D = np.full((len(pts), len(b.ossos)), 1e9)
    donos = sorted(set(b.tags[i] for i, pr in enumerate(b.m.prims) if pr[2] == fi and b.tags[i] >= 0))
    for o in donos:
        sub = _submodelo(b, fi, o)
        if not sub.prims:
            continue
        d = sdf.avaliar_pontos(sub, np.ascontiguousarray(pts, np.float64))[:, 0]
        D[:, o] = np.maximum(d, 0.0)
    return D


def pesos_por_distancia(b, D, nmax=4, pts=None):
    # pontos longe de todos os pedaços (o SDF devolve 1e9 fora das caixas):
    # ficam com o osso de origem mais perto (sem isso o vértice iria à origem)
    sem = (D > 1e8).all(axis=1)
    if sem.any() and pts is not None:
        P = np.array([o["pos"] for o in b.ossos])
        validos = np.array([not o["nome"].startswith(("olho_", "palp_", "raiz")) for o in b.ossos])
        E = np.linalg.norm(np.asarray(pts, float)[sem][:, None, :] - P[None, :, :], axis=2)
        E[:, ~validos] = 1e9
        D = D.copy()
        D[sem] = E
    s = np.array([b.suave * b.rigidez.get(o["nome"], 1.0) for o in b.ossos])
    dmin = D.min(axis=1, keepdims=True)
    W = np.exp(-(D - dmin) / s[None, :])
    W[D > 1e8] = 0.0
    idx = np.argsort(-W, axis=1)[:, :nmax]
    w = np.take_along_axis(W, idx, 1)
    w[w < 0.03 * w[:, :1]] = 0.0
    w /= np.maximum(w.sum(axis=1, keepdims=True), 1e-9)
    idx[w == 0.0] = 0
    return idx.astype(np.uint16), w.astype(np.float32)


def pesos_rigidos(b, n, osso):
    j = np.zeros((n, 4), np.uint16)
    j[:, 0] = b.ix[osso]
    w = np.zeros((n, 4), np.float32)
    w[:, 0] = 1.0
    return j, w


# =============================================================================
#  Malhar o bicho inteiro
# =============================================================================
def de_trimesh(mm):
    c = np.asarray(mm.visual.vertex_colors, np.uint8)
    if c.shape[0] != len(mm.vertices):
        c = np.full((len(mm.vertices), 4), 255, np.uint8)
    return dict(v=np.asarray(mm.vertices, np.float32), n=np.asarray(mm.vertex_normals, np.float32),
                c=c.copy(), f=np.asarray(mm.faces, np.uint32))


def reduzir(d, alvo):
    """Segunda passada de redução (pyfqmr), cores/normais do vértice mais próximo."""
    import pyfqmr
    import trimesh
    from scipy.spatial import cKDTree
    if len(d["f"]) <= alvo:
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
    return dict(v=np.asarray(m.vertices, np.float32), n=n.astype(np.float32), c=d["c"][idx].copy(),
                f=np.asarray(m.faces, np.uint32))


def construir(b):
    """SDF -> malhas por campo -> pesos -> superfícies por material."""
    b._sync()
    t0 = time.time()
    bmin, bmax = b.caixa
    res = mar.malhar(b.m, bmin, bmax, b.passo, b.alvos, angulo_duro=b.duros, banda=1.5, verbose=False, metodo="dc")
    print("  malhas SDF em %.1fs (%d prims)" % (time.time() - t0, len(b.m.prims)))
    sup = {}
    for campo, mm in res.items():
        d = de_trimesh(mm)
        if len(d["f"]) > b.alvos[campo] * 1.12:
            d = reduzir(d, b.alvos[campo])
        assert np.isfinite(d["v"]).all() and np.isfinite(d["n"]).all(), "NaN em " + campo
        nome_sup, marca = SUPERFICIE[campo]
        v = d["v"].astype(np.float64)
        d["uv"] = v[:, :2].astype(np.float32)
        d["uv2"] = np.stack([v[:, 2], np.full(len(v), float(marca))], 1).astype(np.float32)
        d["c"][:, 2] = ((np.clip(d["n"][:, 1], -1, 1) * 0.5 + 0.5) * 255).astype(np.uint8)
        d["c"][:, 3] = 255
        if campo == "pele":
            for (cc, meia, R) in b.boca:
                q = (v - cc) @ R
                dentro = (np.abs(q) <= np.asarray(meia)).all(axis=1)
                d["uv2"][dentro, 1] = 3.0
        D = distancias_ossos(b, campo, v)
        d["j"], d["w"] = pesos_por_distancia(b, D, pts=v)
        print("    %-8s %6d tri" % (campo, len(d["f"])))
        sup.setdefault(nome_sup, []).append(d)
    for (nome_sup, malha, osso, pesos_de) in b.diretas:
        n = len(malha["v"])
        if osso is not None:
            malha["j"], malha["w"] = pesos_rigidos(b, n, osso)
        else:
            D = distancias_ossos(b, pesos_de or "pele", malha["v"].astype(np.float64))
            malha["j"], malha["w"] = pesos_por_distancia(b, D, pts=malha["v"])
        sup.setdefault(nome_sup, []).append(malha)
    out = {k: juntar(*v) for k, v in sup.items()}
    for k, d in out.items():
        print("  [%s] %d tri" % (k, len(d["f"])))
    print("  total %d tri, %d ossos, %.1fs" % (sum(len(d["f"]) for d in out.values()), len(b.ossos), time.time() - t0))
    return out


# =============================================================================
#  Peças reaproveitáveis
# =============================================================================
def olho_completo(b, lado_nome, cabeca, c, r, frente, cima=(0, 1, 0), abertura=62.0, recuo=18.0,
                  esp_palp=0.16, cavar=True, osso_pai=None):
    """Globo ocular + pálpebra de cima, cada um com seu osso (com a rotação
    de repouso do referencial do olho: -Z local = olhar, X = eixo da pálpebra)."""
    R, U, F = quadro(frente, cima)
    base = np.stack([R, U, -F], axis=1)
    pai = osso_pai or cabeca
    b.osso("olho_" + lado_nome, pai, c, base)
    b.osso("palp_" + lado_nome, pai, c, base)
    if cavar:
        b.em(cabeca).esfera("pele", c, r * 1.07, k=r * 0.25, op=SUBTRAIR)
    b.direta("olho", esfera_olho(c, r, frente, cima), osso="olho_" + lado_nome)
    b.direta("pele", palpebra(c, r, frente, cima, abertura=abertura, espessura=esp_palp, recuo=recuo),
             osso="palp_" + lado_nome, marca=1.0)


def pe_colunar(b, osso, c, r, frente, n_dedos=3, abre=70.0, alt=0.3, unha=0.22):
    """Pé de pilar: sola larga com borda viva, dedos grossos e unhas curvas."""
    m = b.em(osso)
    f = nz(frente)
    m.cilindro("pele", c + V(0, alt * 0.5, 0), alt * 0.5, r, arred=r * 0.18, k=r * 0.25)
    m.elipsoide("pele", c + V(0, alt * 0.9, 0) + f * r * 0.05, (r * 0.92, alt * 0.9, r * 0.92), k=r * 0.3)
    # rugas em volta do tornozelo
    for i in range(3):
        sulco_anel(m, "pele", c + V(0, alt * (1.15 + 0.32 * i), 0), (0, 1, 0), r * (0.86 - 0.05 * i), r * 0.035)
    for i in range(n_dedos):
        a = math.radians(-abre * 0.5 + abre * i / max(n_dedos - 1, 1))
        d = girar(f, CIMA, a)
        p = c + d * r * 0.78 + V(0, alt * 0.38, 0)
        m.elipsoide("pele", p, (r * 0.26, alt * 0.42, r * 0.3), rot=base_y(CIMA, np.cross(CIMA, d)), k=r * 0.12)
        garra_curva(b.em(osso), "garra", p + d * r * 0.16 + V(0, alt * 0.05, 0), d, CIMA, unha * r * 2.2, unha * r * 0.55, curva=0.9, n=3)


# =============================================================================
#  1. GARGALÃO — pescoçudo gigante de manada
# =============================================================================
def gargalao():
    b = Bicho("gargalao", ["pele", "placa", "garra", "luz"], suave=0.32)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    # ---- coluna: cauda <- quadril -> tronco -> ombro -> pescoço -> cabeça
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 4.55, 1.5))
    b.osso("tronco", "quadril", (0, 4.75, -0.6))
    b.osso("ombro", "tronco", (0, 4.95, -2.7))
    b.osso("barriga", "tronco", (0, 3.5, -0.5))
    pesc = [V(0, 5.85, -3.95), V(0, 7.45, -5.35), V(0, 9.2, -6.45), V(0, 10.75, -7.2)]
    b.cadeia("pescoco", "ombro", pesc)
    b.osso("cabeca", "pescoco3", (0, 11.75, -7.85))
    b.osso("mandibula", "cabeca", (0, 11.55, -8.2))
    cauda = [V(0, 4.25, 3.3), V(0, 3.45, 5.5), V(0, 2.6, 7.65), V(0, 1.85, 9.75), V(0, 1.3, 11.6)]
    b.cadeia("cauda", "quadril", cauda)

    # ---- tronco: barril com quadril, costelas e peito
    m = b.em("quadril")
    m.elipsoide(P, (0, 4.35, 1.55), (1.62, 1.5, 1.7))
    m.elipsoide(P, (0, 4.85, 1.2), (1.1, 0.75, 1.2), k=0.6)        # crista ilíaca
    m = b.em("tronco")
    m.elipsoide(P, (0, 4.5, -0.55), (1.95, 1.75, 2.5), k=0.9)
    m = b.em("barriga")
    m.elipsoide(P, (0, 3.55, -0.5), (1.72, 1.2, 2.35), k=0.8)
    m = b.em("ombro")
    m.elipsoide(P, (0, 4.55, -2.65), (1.72, 1.72, 1.55), k=0.8)
    m.elipsoide(P, (0, 4.05, -3.35), (1.15, 1.25, 0.9), k=0.6)       # peito
    # costelas: dobras na lateral do barril
    for i in range(6):
        z = -2.0 + i * 0.55
        for s in (-1, 1):
            q, nn = projetar(m, P, [V(s * 2.2, 4.1, z)])
            b.em("tronco").elipsoide(P, q[0] - nn[0] * 0.05, (0.09, 0.85, 0.16), rot=base_y(V(0, 1, 0.25), V(1, 0, 0)), k=0.12)
    # dobras de pele atrás do ombro e na frente da coxa
    for s in (-1, 1):
        for i in range(3):
            q, nn = projetar(b.m, P, [V(s * 2.0, 4.0 + i * 0.3, -1.55 - i * 0.12)])
            b.em("ombro").elipsoide(P, q[0], (0.08, 0.7 - 0.12 * i, 0.08), rot=base_y(V(0, 1, -0.2)), k=0.08, op=SUBTRAIR)
            q, nn = projetar(b.m, P, [V(s * 1.9, 3.8 + i * 0.3, 0.75 + i * 0.12)])
            b.em("quadril").elipsoide(P, q[0], (0.08, 0.6 - 0.1 * i, 0.08), rot=base_y(V(0, 1, 0.2)), k=0.08, op=SUBTRAIR)

    # ---- pescoço: curva com seção oval, dobras em anel e papada
    curva = catmull([V(0, 4.9, -2.9), V(0, 5.85, -3.95), V(0, 7.45, -5.35), V(0, 9.2, -6.45), V(0, 10.75, -7.2), V(0, 11.75, -7.85)], 16)
    raios = [interp(t, [0, 0.12, 0.45, 0.8, 1.0], [1.45, 1.1, 0.72, 0.55, 0.5]) for t in np.linspace(0, 1, 16)]
    tubo_cadeia(b, P, curva, raios, ["ombro", "pescoco0", "pescoco1", "pescoco2", "pescoco3", "cabeca"], k=0.6, k_junta=0.15)
    for i in range(2, 15, 1):
        d = nz(curva[i + 1] - curva[i - 1])
        o = ["ombro", "pescoco0", "pescoco1", "pescoco2", "pescoco3", "cabeca"][osso_na_cadeia(curva[i], [b.p(x) for x in ["ombro", "pescoco0", "pescoco1", "pescoco2", "pescoco3", "cabeca"]])]
        if i % 2 == 0:
            sulco_anel(b.em(o), P, curva[i], d, raios[i] * 0.98, 0.045 + 0.03 * raios[i], k=0.05)
        # papada: pregas sob a garganta
        lado = nz(np.cross(d, V(1, 0, 0)))
        b.em(o).elipsoide(P, curva[i] + lado * raios[i] * 0.78, (raios[i] * 0.22, 0.09, 0.2), rot=base_y(lado, d), k=0.1)

    # ---- cabeça: crânio, focinho de colher, mandíbula, narinas, chifrinhos
    m = b.em("cabeca")
    m.elipsoide(P, (0, 11.95, -8.35), (0.58, 0.52, 0.66), k=0.3)
    m.elipsoide(P, (0, 11.84, -9.3), (0.47, 0.27, 0.78), k=0.25)
    m.elipsoide(P, (0, 11.8, -9.92), (0.56, 0.22, 0.36), k=0.15)      # colher
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.36, 12.24, -8.55), (0.22, 0.13, 0.42), rot=base_y(V(0, 1, 0), V(1, 0, 0.2 * s)), k=0.12)  # sobrancelha
        m.elipsoide(P, (s * 0.2, 11.98, -10.0), (0.09, 0.07, 0.12), k=0.06)                                     # narina
        m.esfera(P, (s * 0.2, 12.02, -10.07), 0.045, op=SUBTRAIR, k=0.02)
        m.cone(P, (s * 0.26, 12.3, -8.05), (s * 0.4, 12.85, -7.85), 0.12, 0.07, k=0.1)                     # ossicone
        b.em("cabeca").esfera(L, (s * 0.41, 12.9, -7.84), 0.1)
        for i in range(3):
            b.em("cabeca").toro(P, (s * (0.29 + i * 0.04), 12.42 + i * 0.13, -7.98 + i * 0.04), 0.1 - i * 0.01, 0.018,
                                rot=base_y(V(s * 0.25, 1, 0.07)), op=SUBTRAIR)
    # bochechas e lábio superior com borda
    m.toro_eli(P, (0, 11.645, -9.55), 0.5, 0.8, 0.045, k=0.08)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 11.39, -9.2), (0.45, 0.17, 0.86), k=0.15)
    m.elipsoide(P, (0, 11.3, -8.85), (0.38, 0.2, 0.45), k=0.2)
    m.toro_eli(P, (0, 11.52, -9.5), 0.42, 0.74, 0.04, k=0.06)
    # boca: fenda entre focinho e mandíbula
    Rb = base_y(V(0, 1, 0.06), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 11.585, -9.55), (0.75, 0.022, 0.72), rot=Rb, op=SUBTRAIR, k=0.02)
    b.boca.append((V(0, 11.585, -9.55), (0.8, 0.06, 0.8), Rb))
    # olhos grandes de lado, um pouco para a frente
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.47, 12.06, -8.72), 0.21, V(s * 0.78, 0.1, -0.62), abertura=58, recuo=24)

    # ---- cauda com leque na ponta
    cc = catmull([V(0, 4.3, 2.6), V(0, 4.25, 3.3), V(0, 3.45, 5.5), V(0, 2.6, 7.65), V(0, 1.85, 9.75), V(0, 1.3, 11.6), V(0, 1.05, 12.6)], 18)
    rc = [interp(t, [0, 0.25, 0.6, 1.0], [1.15, 0.78, 0.42, 0.14]) for t in np.linspace(0, 1, 18)]
    tubo_cadeia(b, P, cc, rc, ["quadril", "cauda0", "cauda1", "cauda2", "cauda3", "cauda4"], k=0.5, k_junta=0.1)
    for i in range(2, 17, 2):
        d = nz(cc[i + 1] - cc[i - 1])
        o = ["quadril", "cauda0", "cauda1", "cauda2", "cauda3", "cauda4"][osso_na_cadeia(cc[i], [b.p(x) for x in ["quadril", "cauda0", "cauda1", "cauda2", "cauda3", "cauda4"]])]
        sulco_anel(b.em(o), P, cc[i], d, rc[i] * 0.97, 0.03 + 0.03 * rc[i])

    # ---- placas dérmicas em duas fileiras no dorso (ombro -> meio da cauda)
    dorso = catmull([V(0, 6.4, -2.9), V(0, 6.35, -1.0), V(0, 6.1, 1.2), V(0, 5.5, 3.4), V(0, 4.3, 6.0), V(0, 3.2, 8.2)], 22)
    cad_dorso = ["ombro", "tronco", "quadril", "cauda0", "cauda1", "cauda2"]
    cab = [b.p(x) for x in cad_dorso]
    for i, q0 in enumerate(dorso[1:-1]):
        t = i / 20
        tam = interp(t, [0, 0.35, 0.7, 1.0], [0.3, 0.42, 0.32, 0.16])
        for s in (-1, 1):
            alvo = q0 + V(s * (0.32 + 0.25 * tam), 0.0, 0)
            q, nn = projetar(b.m, P, [alvo])
            o = cad_dorso[osso_na_cadeia(q[0], cab)]
            fr = nz(dorso[i + 2] - dorso[i])
            escama_quilha(b.em(o), PL, q[0] + nn[0] * tam * 0.12, nn[0], -fr, tam, tam * 0.62, tam * 0.55)

    # ---- pintas luminosas nos flancos (duas fileiras)
    for i in range(11):
        z = -2.6 + i * 0.62
        for s in (-1, 1):
            q, nn = projetar(b.m, P, [V(s * 2.4, 4.45 + 0.35 * math.sin(i * 0.9), z)])
            if not na_pele(b.m, P, q[0]):
                continue     # fora do corpo (pontas da fileira): nada de pinta solta no ar
            o = ["ombro", "tronco", "quadril"][osso_na_cadeia(q[0], [b.p("ombro"), b.p("tronco"), b.p("quadril")])]
            b.em(o).esfera(L, q[0] - nn[0] * 0.03, 0.11 + 0.03 * (i % 3 == 0))

    # ---- pernas colunares
    for s, ln in ((1, "d"), (-1, "e")):
        # traseira: coxa grossa, joelho para a frente
        b.osso("coxa_t" + ln, "quadril", (s * 1.25, 4.15, 1.6))
        b.osso("canela_t" + ln, "coxa_t" + ln, (s * 1.32, 2.25, 1.22))
        b.osso("pe_t" + ln, "canela_t" + ln, (s * 1.32, 0.62, 1.55))
        m = b.em("coxa_t" + ln)
        m.elipsoide(P, (s * 1.28, 3.55, 1.55), (0.82, 1.35, 1.0), k=0.5)
        m.cone(P, (s * 1.28, 3.6, 1.55), (s * 1.32, 2.25, 1.25), 0.78, 0.6, k=0.25)
        m = b.em("canela_t" + ln)
        m.esfera(P, (s * 1.33, 2.25, 1.15), 0.58, k=0.15)                 # joelho
        m.cone(P, (s * 1.32, 2.2, 1.25), (s * 1.32, 0.62, 1.55), 0.54, 0.47, k=0.15)
        sulco_anel(m, P, V(s * 1.32, 2.0, 1.3), nz(V(0, -1.6, 0.3)), 0.56, 0.04)
        sulco_anel(m, P, V(s * 1.32, 1.75, 1.36), nz(V(0, -1.6, 0.3)), 0.53, 0.035)
        pe_colunar(b, "pe_t" + ln, V(s * 1.32, 0.0, 1.5), 0.6, V(0, 0, -1), n_dedos=3, alt=0.46)
        # dianteira: cotovelo para trás
        b.osso("coxa_f" + ln, "ombro", (s * 1.2, 4.3, -2.75))
        b.osso("canela_f" + ln, "coxa_f" + ln, (s * 1.28, 2.5, -2.35))
        b.osso("pe_f" + ln, "canela_f" + ln, (s * 1.28, 0.62, -2.7))
        m = b.em("coxa_f" + ln)
        m.elipsoide(P, (s * 1.25, 3.7, -2.65), (0.7, 1.2, 0.85), k=0.5)
        m.cone(P, (s * 1.25, 3.7, -2.65), (s * 1.28, 2.5, -2.35), 0.66, 0.52, k=0.2)
        m = b.em("canela_f" + ln)
        m.esfera(P, (s * 1.28, 2.48, -2.28), 0.5, k=0.12)
        m.cone(P, (s * 1.28, 2.45, -2.35), (s * 1.28, 0.62, -2.7), 0.48, 0.44, k=0.12)
        sulco_anel(m, P, V(s * 1.28, 2.15, -2.42), nz(V(0, -1.8, -0.35)), 0.48, 0.035)
        pe_colunar(b, "pe_f" + ln, V(s * 1.28, 0.0, -2.72), 0.56, V(0, 0, -1), n_dedos=3, alt=0.44)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_")):
            b.rigidez[o["nome"]] = 0.45

    # ---- franja de velas no alto do pescoço (membrana)
    crista = catmull([V(0, 6.5, -3.2), V(0, 7.15, -4.4), V(0, 8.75, -5.65), V(0, 10.35, -6.6), V(0, 11.75, -7.4), V(0, 12.4, -7.75)], 34)
    base_c, topo_c = [], []
    pq, nq = projetar(b.m, P, crista)
    for i in range(len(pq)):
        t = i / (len(pq) - 1)
        d = nz(crista[min(i + 1, len(crista) - 1)] - crista[max(i - 1, 0)])
        cima = nz(nq[i] - d * np.dot(nq[i], d))
        h = 0.12 + 0.95 * math.sin(math.pi * min(1.0, t * 1.08)) ** 0.8
        # borda em leque: picos nos raios
        pico = 0.75 + 0.25 * abs(math.cos(t * math.pi * 11))
        base_c.append(pq[i] - cima * 0.08)
        topo_c.append(pq[i] + cima * h * pico - d * 0.18 * h)
    b.direta("membrana", lamina_membrana(base_c, topo_c, n_v=5, raio_uv=11.0), pesos_de=P)
    # leque vertical na ponta da cauda
    eixo = [cc[i] for i in range(12, 18)]
    base_l, topo_l, base_l2, topo_l2 = [], [], [], []
    for i, q in enumerate(eixo):
        t = i / (len(eixo) - 1)
        h = 0.25 + 1.0 * t ** 0.8
        base_l.append(q + V(0, rc[12 + i] * 0.6, 0))
        topo_l.append(q + V(0, rc[12 + i] * 0.6 + h, 0.25 * h))
        base_l2.append(q - V(0, rc[12 + i] * 0.6, 0))
        topo_l2.append(q - V(0, rc[12 + i] * 0.6 + h * 0.75, -0.2 * h))
    b.direta("membrana", lamina_membrana(base_l, topo_l, n_v=5, raio_uv=5.0), pesos_de=P)
    b.direta("membrana", lamina_membrana(base_l2, topo_l2, n_v=5, raio_uv=5.0), pesos_de=P)

    b.caixa = ((-2.75, -0.1, -10.7), (2.75, 13.2, 13.0))
    b.passo = 0.062
    b.alvos = {P: 14500, PL: 4000, G: 900, L: 1100}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  Peças: perna digitígrada, braço curto, dentes, bicho em pé
# =============================================================================
def perna_digitigrada(b, ln, pai, H, K, A, T, rc, rk, ra, n_dedos=3, comp_dedo=0.3, unha=0.35, esporao=True,
                      P="pele", G="garra"):
    """Perna de corredor/saltador: coxa musculosa, canela, metatarso com o
    calcanhar alto e dedos no chão com garras. Ossos coxa_, canela_, pe_, dedos_."""
    H, K, A, T = (np.asarray(x, float) for x in (H, K, A, T))
    b.osso("coxa_" + ln, pai, H)
    b.osso("canela_" + ln, "coxa_" + ln, K)
    b.osso("pe_" + ln, "canela_" + ln, A)
    b.osso("dedos_" + ln, "pe_" + ln, T)
    m = b.em("coxa_" + ln)
    lc = np.linalg.norm(K - H)
    m.elipsoide(P, H * 0.55 + K * 0.45 + V(0, 0, rc * 0.2), (rc * 0.92, lc * 0.6, rc * 1.12), rot=base_y(nz(K - H)), k=rc * 0.5)
    m.cone(P, H, K, rc * 0.62, rk, k=rc * 0.3)
    m = b.em("canela_" + ln)
    m.esfera(P, K, rk * 1.1, k=rk * 0.3)
    lk = np.linalg.norm(A - K)
    m.elipsoide(P, K * 0.68 + A * 0.32 + V(0, rk * 0.1, rk * 0.45), (rk * 0.8, lk * 0.36, rk * 0.92), rot=base_y(nz(A - K)), k=rk * 0.45)
    m.cone(P, K, A, rk * 0.8, ra, k=rk * 0.25)
    m = b.em("pe_" + ln)
    m.esfera(P, A, ra * 1.18, k=ra * 0.35)
    m.cone(P, A, T + V(0, ra * 0.2, 0), ra * 0.95, ra * 0.85, k=ra * 0.25)
    for i in range(4):
        t = 0.22 + i * 0.17
        sulco_anel(m, P, A * (1 - t) + T * t, nz(T - A), ra * (0.92 - 0.1 * t), ra * 0.075)
    m = b.em("dedos_" + ln)
    s = 1.0 if H[0] >= 0 else -1.0
    for i in range(n_dedos):
        a = math.radians(-30 + 60 * i / max(n_dedos - 1, 1))
        d = girar(V(0, 0, -1), CIMA, a * s)
        L = comp_dedo * (1.0 if i == n_dedos // 2 else 0.78)
        r0 = ra * 0.5
        p0 = T + V(0, r0 * 0.9, 0) + d * ra * 0.3
        p1 = T + d * L * 0.5 + V(0, r0 * 0.75, 0)
        p2 = T + d * L + V(0, r0 * 0.6, 0)
        m.cone(P, p0, p1, r0 * 1.05, r0 * 0.82, k=ra * 0.25)
        m.esfera(P, p1, r0 * 0.9, k=r0 * 0.3)
        m.cone(P, p1, p2, r0 * 0.82, r0 * 0.62, k=r0 * 0.2)
        garra_curva(m, G, p2 + d * r0 * 0.3 + V(0, r0 * 0.15, 0), d + V(0, -0.15, 0), CIMA, unha * L, r0 * 0.6, curva=1.1, n=4)
    if esporao:
        pe = T + V(0, ra * 1.6, 0) + V(0, 0, ra * 0.9)
        m = b.em("pe_" + ln)
        m.cone(P, pe - V(0, 0, ra * 0.6), pe, ra * 0.45, ra * 0.32, k=ra * 0.2)
        garra_curva(m, G, pe, V(0, -0.5, 1), CIMA, ra * 1.4, ra * 0.3, curva=0.9, n=3)


def braco_curto(b, ln, pai, S, E, W, rs, rw, n_dedos=3, unha=0.1, P="pele", G="garra"):
    """Bracinho dobrado com mão de garras: ossos braco_, antebraco_, mao_."""
    S, E, W = (np.asarray(x, float) for x in (S, E, W))
    b.osso("braco_" + ln, pai, S)
    b.osso("antebraco_" + ln, "braco_" + ln, E)
    b.osso("mao_" + ln, "antebraco_" + ln, W)
    m = b.em("braco_" + ln)
    m.elipsoide(P, (S + E) * 0.5, (rs * 1.05, np.linalg.norm(E - S) * 0.62, rs * 1.1), rot=base_y(nz(E - S)), k=rs * 0.6)
    m = b.em("antebraco_" + ln)
    m.esfera(P, E, rs * 0.82, k=rs * 0.3)
    m.cone(P, E, W, rs * 0.75, rw, k=rs * 0.25)
    m = b.em("mao_" + ln)
    d0 = nz(W - E)
    lado = nz(np.cross(d0, CIMA))
    m.elipsoide(P, W + d0 * rw * 0.6, (rw * 1.2, rw * 0.7, rw * 1.3), rot=base_y(np.cross(lado, d0), lado), k=rw * 0.4)
    for i in range(n_dedos):
        a = -0.45 + 0.9 * i / max(n_dedos - 1, 1)
        d = nz(d0 + lado * a * 0.8)
        p1 = W + d * rw * 2.4
        m.cone(P, W + d * rw * 0.6, p1, rw * 0.45, rw * 0.32, k=rw * 0.3)
        garra_curva(m, G, p1, d, nz(np.cross(lado, d)) * -1.0, unha, rw * 0.3, curva=1.2, n=3)


def dentes(m, campo, pts, direcao, comp, raio):
    """Fileira de dentes cônicos (direção = para onde as pontas apontam)."""
    d = nz(direcao)
    for p in pts:
        p = np.asarray(p, float)
        m.cone(campo, p - d * raio * 0.5, p + d * comp, raio, raio * 0.12)


def sulcos_tubo(b, campo, curva, raios, cad, passo=2, frac=0.97, r_sulco=(0.03, 0.03)):
    cab = [b.p(x) for x in cad]
    for i in range(1, len(curva) - 1, passo):
        d = nz(curva[i + 1] - curva[i - 1])
        o = cad[osso_na_cadeia(curva[i], cab)]
        sulco_anel(b.em(o), campo, curva[i], d, raios[i] * frac, r_sulco[0] + r_sulco[1] * raios[i])


# =============================================================================
#  2. CORISCO — predador bípede listrado, de crista em leque
# =============================================================================
def corisco():
    b = Bicho("corisco", ["pele", "placa", "garra", "luz"], suave=0.09)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 1.58, 0.25))
    b.osso("tronco", "quadril", (0, 1.66, -0.45))
    b.osso("ombro", "tronco", (0, 1.76, -1.05))
    b.osso("barriga", "tronco", (0, 1.34, -0.5))
    b.cadeia("pescoco", "ombro", [V(0, 1.98, -1.42), V(0, 2.22, -1.72)])
    b.osso("cabeca", "pescoco1", (0, 2.42, -1.98))
    b.osso("mandibula", "cabeca", (0, 2.33, -2.06))
    b.osso("crista", "cabeca", (0, 2.62, -1.96))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 1.62, 0.75), V(0, 1.55, 1.3), V(0, 1.44, 1.85), V(0, 1.32, 2.4), V(0, 1.2, 2.95)])

    # ---- tronco
    m = b.em("quadril")
    m.elipsoide(P, (0, 1.55, 0.28), (0.4, 0.42, 0.55))
    m.elipsoide(P, (0, 1.72, 0.2), (0.26, 0.2, 0.42), k=0.2)
    m = b.em("tronco")
    m.elipsoide(P, (0, 1.6, -0.45), (0.44, 0.45, 0.72), k=0.3)
    m = b.em("barriga")
    m.elipsoide(P, (0, 1.38, -0.5), (0.36, 0.3, 0.6), k=0.25)
    m = b.em("ombro")
    m.elipsoide(P, (0, 1.74, -1.05), (0.38, 0.42, 0.42), k=0.3)
    m.elipsoide(P, (0, 1.58, -1.25), (0.28, 0.32, 0.3), k=0.2)
    for i in range(5):
        z = -0.95 + i * 0.2
        for s in (-1, 1):
            q, nn = projetar(b.m, P, [V(s * 0.6, 1.52, z)])
            b.em("tronco").elipsoide(P, q[0] - nn[0] * 0.012, (0.025, 0.2, 0.045), rot=base_y(V(0, 1, 0.3), V(1, 0, 0)), k=0.035)
    for s in (-1, 1):
        for i in range(3):
            q, nn = projetar(b.m, P, [V(s * 0.5, 1.55 + i * 0.08, -1.0 - i * 0.03)])
            b.em("ombro").elipsoide(P, q[0], (0.02, 0.17 - 0.03 * i, 0.02), rot=base_y(V(0, 1, -0.3)), k=0.02, op=SUBTRAIR)

    # ---- pescoço
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 1.7, -1.05), V(0, 1.98, -1.42), V(0, 2.22, -1.72), V(0, 2.42, -1.98)], 12)
    raios = [interp(t, [0, 0.4, 1.0], [0.36, 0.25, 0.21]) for t in np.linspace(0, 1, 12)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=0.18, k_junta=0.05)
    sulcos_tubo(b, P, curva, raios, cad_p, passo=1, r_sulco=(0.012, 0.03))
    for i in range(2, 11):
        d = nz(curva[i + 1] - curva[i - 1])
        lado = nz(np.cross(d, V(1, 0, 0)))
        o = cad_p[osso_na_cadeia(curva[i], [b.p(x) for x in cad_p])]
        b.em(o).elipsoide(P, curva[i] + lado * raios[i] * 0.75, (raios[i] * 0.24, 0.022, 0.06), rot=base_y(lado, d), k=0.03)

    # ---- cabeça comprida, sobrancelha pesada e focinho
    m = b.em("cabeca")
    m.elipsoide(P, (0, 2.54, -2.04), (0.24, 0.19, 0.3), k=0.1)
    m.elipsoide(P, (0, 2.47, -2.42), (0.165, 0.1, 0.32), k=0.1)
    m.elipsoide(P, (0, 2.45, -2.67), (0.11, 0.075, 0.12), k=0.06)
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.15, 2.62, -2.17), (0.1, 0.045, 0.16), rot=base_y(V(0, 1, 0), V(1, 0, 0.3 * s)), k=0.05)
        m.elipsoide(P, (s * 0.17, 2.46, -2.05), (0.09, 0.09, 0.13), k=0.06)
        m.elipsoide(P, (s * 0.06, 2.5, -2.74), (0.03, 0.025, 0.035), k=0.02)
        m.esfera(P, (s * 0.06, 2.505, -2.77), 0.016, op=SUBTRAIR, k=0.008)
        for i in range(3):   # rugas no focinho
            m.elipsoide(P, (s * 0.12, 2.5 + i * 0.015, -2.32 - i * 0.07), (0.01, 0.035, 0.012),
                        rot=base_y(V(0, 1, 0.5)), k=0.012, op=SUBTRAIR)
    m.toro_eli(P, (0, 2.392, -2.42), 0.15, 0.31, 0.016, k=0.03)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 2.31, -2.4), (0.14, 0.055, 0.32), k=0.05)
    m.elipsoide(P, (0, 2.28, -2.14), (0.17, 0.09, 0.17), k=0.08)
    m.elipsoide(P, (0, 2.27, -2.0), (0.1, 0.09, 0.12), k=0.08)     # papo
    Rb = base_y(V(0, 1, 0.03), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 2.372, -2.45), (0.22, 0.011, 0.32), rot=Rb, op=SUBTRAIR, k=0.01)
    b.boca.append((V(0, 2.372, -2.45), (0.24, 0.03, 0.34), Rb))
    # presas
    dentes(b.em("cabeca"), G, [(s * x, 2.374, z) for s in (-1, 1) for x, z in ((0.125, -2.48), (0.105, -2.6), (0.07, -2.7))],
           V(0, -1, -0.15), 0.055, 0.017)
    dentes(b.em("mandibula"), G, [(s * x, 2.368, z) for s in (-1, 1) for x, z in ((0.1, -2.42), (0.075, -2.58))],
           V(0, 1, -0.1), 0.045, 0.015)
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.175, 2.56, -2.24), 0.1, V(s * 0.6, 0.12, -0.8), abertura=60, recuo=26, esp_palp=0.2)

    # ---- crista em leque (ossos finos + membrana) e espinhos no dorso
    bases, pontas = [], []
    for i in range(7):
        t = i / 6
        bz = -2.22 + t * 0.34
        q, nn = projetar(b.m, P, [V(0, 2.75, bz)])
        bq = q[0] - nn[0] * 0.02
        ang = math.radians(15 + 70 * t)
        Lq = 0.3 + 0.28 * math.sin(math.pi * (0.25 + 0.6 * t))
        tip = bq + (V(0, math.sin(ang), math.cos(ang))) * Lq
        lamina(b.em("crista"), PL, bq, tip, 0.028, 0.02, V(1, 0, 0))
        bases.append(bq + V(0, 0.02, 0))
        pontas.append(bq + (tip - bq) * 0.94)
    b.direta("membrana", lamina_membrana(bases, pontas, n_v=4, raio_uv=6.0, ao_base=0.6), osso="crista")
    dorso = catmull([V(0, 2.3, -1.68), V(0, 1.98, -1.25), V(0, 2.0, -0.6), V(0, 1.95, 0.25), V(0, 1.85, 0.9), V(0, 1.6, 1.9), V(0, 1.38, 2.8)], 26)
    cad_d = ["pescoco1", "pescoco0", "ombro", "tronco", "quadril", "cauda0", "cauda1", "cauda2", "cauda3"]
    cabd = [b.p(x) for x in cad_d]
    for i, q0 in enumerate(dorso[1:-1]):
        t = i / 24
        q, nn = projetar(b.m, P, [q0 + V(0, 0.3, 0)])
        if not na_pele(b.m, P, q[0]):
            q, nn = projetar(b.m, P, [q0])       # cauda fina: começa mais perto
            if not na_pele(b.m, P, q[0]):
                continue
        o = cad_d[osso_na_cadeia(q[0], cabd)]
        fr = nz(dorso[i + 2] - dorso[i])
        h = interp(t, [0, 0.25, 0.6, 1.0], [0.13, 0.09, 0.07, 0.03])
        lamina(b.em(o), PL, q[0] - nn[0] * 0.01, q[0] + nn[0] * h + fr * h * 0.9, 0.022 + h * 0.08, 0.014, fr)

    # ---- cauda comprida com pintas luminosas
    cc = catmull([V(0, 1.6, 0.5), V(0, 1.62, 0.75), V(0, 1.55, 1.3), V(0, 1.44, 1.85), V(0, 1.32, 2.4), V(0, 1.2, 2.95), V(0, 1.12, 3.3)], 18)
    rc = [interp(t, [0, 0.3, 0.7, 1.0], [0.34, 0.2, 0.1, 0.03]) for t in np.linspace(0, 1, 18)]
    cad_c = ["quadril"] + cad_cauda
    tubo_cadeia(b, P, cc, rc, cad_c, k=0.15, k_junta=0.03)
    sulcos_tubo(b, P, cc, rc, cad_c, passo=1, r_sulco=(0.01, 0.05))
    for i in range(3, 15, 2):
        for s in (-1, 1):
            q, nn = projetar(b.m, P, [cc[i] + V(s * 0.4, 0.05, 0)])
            o = cad_c[osso_na_cadeia(q[0], [b.p(x) for x in cad_c])]
            b.em(o).esfera(L, q[0] - nn[0] * 0.008, 0.028 + 0.01 * rc[i])

    # ---- braços e pernas
    for s, ln in ((1, "d"), (-1, "e")):
        braco_curto(b, ln, "ombro", V(s * 0.3, 1.62, -1.22), V(s * 0.36, 1.38, -1.32), V(s * 0.31, 1.26, -1.56), 0.085, 0.05, unha=0.08)
        perna_digitigrada(b, ln, "quadril", V(s * 0.36, 1.48, 0.32), V(s * 0.42, 0.98, -0.08), V(s * 0.42, 0.42, 0.42),
                          V(s * 0.42, 0.06, 0.12), 0.3, 0.15, 0.075, n_dedos=3, comp_dedo=0.3, unha=0.45)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_", "dedos")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-0.95, -0.06, -2.95), (0.95, 3.38, 3.45))
    b.passo = 0.024
    b.alvos = {P: 10500, PL: 2600, G: 1600, L: 400}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  3. BICUDO — quadrúpede de bico curvo e capacete ósseo
# =============================================================================
def bicudo():
    b = Bicho("bicudo", ["pele", "placa", "garra", "luz"], suave=0.2)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 2.4, 1.4))
    b.osso("tronco", "quadril", (0, 2.55, -0.2))
    b.osso("ombro", "tronco", (0, 2.6, -1.7))
    b.osso("barriga", "tronco", (0, 1.75, -0.2))
    b.cadeia("pescoco", "ombro", [V(0, 2.8, -2.6), V(0, 2.92, -3.2)])
    b.osso("cabeca", "pescoco1", (0, 3.02, -3.7))
    b.osso("mandibula", "cabeca", (0, 2.72, -3.95))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 2.4, 2.6), V(0, 2.12, 3.7), V(0, 1.78, 4.8), V(0, 1.45, 5.8)])

    m = b.em("quadril")
    m.elipsoide(P, (0, 2.3, 1.4), (1.12, 1.05, 1.2))
    m.elipsoide(P, (0, 2.85, 1.3), (0.75, 0.45, 0.8), k=0.4)
    m = b.em("tronco")
    m.elipsoide(P, (0, 2.38, -0.2), (1.32, 1.2, 1.7), k=0.6)
    m = b.em("barriga")
    m.elipsoide(P, (0, 1.78, -0.2), (1.12, 0.82, 1.5), k=0.5)
    m = b.em("ombro")
    m.elipsoide(P, (0, 2.72, -1.6), (1.18, 1.15, 1.1), k=0.6)
    m.elipsoide(P, (0, 2.12, -2.15), (0.85, 0.85, 0.7), k=0.4)
    for i in range(6):
        z = -1.3 + i * 0.42
        for s in (-1, 1):
            q, nn = projetar(b.m, P, [V(s * 1.6, 2.1, z)])
            b.em("tronco").elipsoide(P, q[0] - nn[0] * 0.03, (0.06, 0.55, 0.1), rot=base_y(V(0, 1, 0.25), V(1, 0, 0)), k=0.08)
    for s in (-1, 1):
        for i in range(3):
            q, nn = projetar(b.m, P, [V(s * 1.4, 2.0 + i * 0.22, -1.25 - i * 0.1)])
            b.em("ombro").elipsoide(P, q[0], (0.05, 0.5 - 0.08 * i, 0.05), rot=base_y(V(0, 1, -0.25)), k=0.05, op=SUBTRAIR)
            q, nn = projetar(b.m, P, [V(s * 1.3, 1.9 + i * 0.22, 0.75 + i * 0.1)])
            b.em("quadril").elipsoide(P, q[0], (0.05, 0.45 - 0.07 * i, 0.05), rot=base_y(V(0, 1, 0.25)), k=0.05, op=SUBTRAIR)

    # ---- pescoço curto e grosso com colar de placas
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 2.75, -2.05), V(0, 2.8, -2.6), V(0, 2.92, -3.2), V(0, 3.02, -3.7)], 10)
    raios = [interp(t, [0, 1.0], [0.95, 0.62]) for t in np.linspace(0, 1, 10)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=0.35, k_junta=0.1)
    sulcos_tubo(b, P, curva, raios, cad_p, passo=1, r_sulco=(0.02, 0.04))

    # ---- cabeça: capacete, bico em gancho, bochechas de placa
    m = b.em("cabeca")
    m.elipsoide(P, (0, 3.1, -3.85), (0.55, 0.5, 0.6), k=0.2)
    m.elipsoide(P, (0, 3.0, -4.3), (0.44, 0.3, 0.5), k=0.2)
    m.elipsoide(P, (0, 2.93, -4.55), (0.36, 0.22, 0.28), k=0.12)
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.38, 3.35, -4.1), (0.2, 0.09, 0.3), rot=base_y(V(0, 1, 0), V(1, 0, 0.3 * s)), k=0.08)
        m.elipsoide(P, (s * 0.42, 2.92, -3.9), (0.2, 0.2, 0.28), k=0.1)
    bm = b.em("cabeca")
    bm.elipsoide(G, (0, 2.92, -4.72), (0.34, 0.22, 0.38), k=0.0)
    bm.elipsoide(G, (0, 2.9, -4.98), (0.22, 0.2, 0.28), k=0.12)
    garra_curva(bm, G, V(0, 2.92, -5.05), V(0, -0.08, -1), CIMA, 0.42, 0.17, curva=1.2, n=6, k=0.06)
    lamina(bm, G, V(0, 3.06, -4.5), V(0, 2.98, -5.12), 0.07, 0.06, V(0, 1, 0), k=0.04)
    for s in (-1, 1):
        bm.esfera(G, (s * 0.13, 2.99, -4.88), 0.035, op=SUBTRAIR, k=0.015)
        bm.elipsoide(G, (s * 0.25, 2.8, -4.7), (0.02, 0.06, 0.25), rot=base_y(V(0, 1, 0), V(1, 0, 0.2 * s)), op=SUBTRAIR, k=0.02)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 2.55, -4.15), (0.38, 0.13, 0.42), k=0.12)
    m.elipsoide(P, (0, 2.5, -3.85), (0.36, 0.2, 0.32), k=0.15)
    m.elipsoide(G, (0, 2.58, -4.62), (0.28, 0.1, 0.36), k=0.02)
    m.cone(G, (0, 2.6, -4.85), (0, 2.68, -5.02), 0.12, 0.02, k=0.05)
    Rb = base_y(V(0, 1, 0.06), V(1, 0, 0))
    for campo in (P, G):
        b.em("cabeca").caixa(campo, (0, 2.69, -4.55), (0.5, 0.016, 0.62), rot=Rb, op=SUBTRAIR, k=0.012)
    b.boca.append((V(0, 2.69, -4.4), (0.52, 0.05, 0.5), Rb))
    # capacete: lâmina óssea alta, curvando para trás, com sulcos e veios acesos
    arco = catmull([V(0, 3.38, -4.42), V(0, 3.72, -4.15), V(0, 4.0, -3.75), V(0, 4.08, -3.25), V(0, 3.9, -2.85)], 12)
    for i, q in enumerate(arco):
        t = i / (len(arco) - 1)
        lar = interp(t, [0, 0.4, 1.0], [0.22, 0.17, 0.08])
        alt = interp(t, [0, 0.5, 1.0], [0.26, 0.32, 0.16])
        b.em("cabeca").elipsoide(PL, q - V(0, alt * 0.55, 0), (lar, alt, 0.2), k=0.08)
    for i in range(1, 11, 2):
        q = arco[i]
        for s in (-1, 1):
            b.em("cabeca").elipsoide(PL, q + V(s * 0.16, -0.18, 0), (0.025, 0.2, 0.05), rot=base_y(V(0, 1, 0.3)), op=SUBTRAIR, k=0.02)
            b.em("cabeca").elipsoide(L, q + V(s * 0.12, -0.12, 0.05), (0.035, 0.14, 0.035), rot=base_y(V(0, 1, 0.3)))
    for s in (-1, 1):
        escama_quilha(b.em("cabeca"), PL, V(s * 0.55, 2.95, -3.75), V(s, -0.1, 0.2), V(0, 0.3, -1), 0.28, 0.18, 0.14)
        escama_quilha(b.em("cabeca"), PL, V(s * 0.5, 3.18, -3.45), V(s, 0.4, 0.3), V(0, 0.3, -1), 0.22, 0.15, 0.12)
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.44, 3.14, -4.2), 0.16, V(s * 0.78, 0.08, -0.62), abertura=58, recuo=20)

    # ---- couraça: três fileiras de escudos do pescoço à cauda
    dorso = catmull([V(0, 3.5, -2.6), V(0, 3.85, -1.7), V(0, 3.6, -0.2), V(0, 3.4, 1.2), V(0, 3.0, 2.5), V(0, 2.5, 3.9), V(0, 2.0, 5.2)], 24)
    cad_d = ["pescoco0", "ombro", "tronco", "quadril", "cauda0", "cauda1", "cauda2"]
    cabd = [b.p(x) for x in cad_d]
    for i, q0 in enumerate(dorso[1:-1]):
        t = i / 22
        tam = interp(t, [0, 0.3, 0.7, 1.0], [0.25, 0.36, 0.3, 0.14])
        fr = nz(dorso[i + 2] - dorso[i])
        for lado, esc in ((0.0, 1.0), (-1.0, 0.8), (1.0, 0.8)):
            alvo = q0 + V(lado * (0.55 + 0.4 * tam), -0.1 * abs(lado), 0)
            q, nn = projetar(b.m, P, [alvo])
            o = cad_d[osso_na_cadeia(q[0], cabd)]
            escama_quilha(b.em(o), PL, q[0] + nn[0] * tam * 0.1, nn[0], -fr, tam * esc, tam * 0.6 * esc, tam * 0.5 * esc)

    # ---- cauda grossa com clava de espinhos
    cc = catmull([V(0, 2.4, 2.1), V(0, 2.4, 2.6), V(0, 2.12, 3.7), V(0, 1.78, 4.8), V(0, 1.45, 5.8), V(0, 1.3, 6.3)], 14)
    rc = [interp(t, [0, 0.5, 1.0], [0.85, 0.45, 0.22]) for t in np.linspace(0, 1, 14)]
    cad_c = ["quadril"] + cad_cauda
    tubo_cadeia(b, P, cc, rc, cad_c, k=0.3, k_junta=0.08)
    sulcos_tubo(b, P, cc, rc, cad_c, passo=1, r_sulco=(0.02, 0.04))
    m = b.em("cauda3")
    m.elipsoide(PL, (0, 1.4, 6.05), (0.42, 0.34, 0.5), k=0.05)
    for a in range(5):
        ang = math.radians(-70 + a * 35)
        d = V(math.sin(ang), math.cos(ang), 0.15)
        lamina(m, PL, V(0, 1.4, 6.05) + d * 0.25, V(0, 1.4, 6.05) + d * 0.75 + V(0, 0, 0.15), 0.09, 0.08, V(0, 0, 1))

    # ---- pernas colunares
    for s, ln in ((1, "d"), (-1, "e")):
        b.osso("coxa_t" + ln, "quadril", (s * 0.95, 2.1, 1.5))
        b.osso("canela_t" + ln, "coxa_t" + ln, (s * 1.0, 1.15, 1.18))
        b.osso("pe_t" + ln, "canela_t" + ln, (s * 1.0, 0.42, 1.5))
        m = b.em("coxa_t" + ln)
        m.elipsoide(P, (s * 0.98, 1.75, 1.45), (0.62, 0.85, 0.78), k=0.35)
        m.cone(P, (s * 0.98, 1.8, 1.45), (s * 1.0, 1.15, 1.2), 0.55, 0.42, k=0.2)
        m = b.em("canela_t" + ln)
        m.esfera(P, (s * 1.0, 1.15, 1.13), 0.42, k=0.1)
        m.cone(P, (s * 1.0, 1.12, 1.2), (s * 1.0, 0.42, 1.5), 0.4, 0.36, k=0.1)
        sulco_anel(m, P, V(s * 1.0, 0.95, 1.27), nz(V(0, -1.6, 0.4)), 0.4, 0.03)
        pe_colunar(b, "pe_t" + ln, V(s * 1.0, 0.0, 1.46), 0.44, V(0, 0, -1), n_dedos=3, alt=0.34, unha=0.26)
        b.osso("coxa_f" + ln, "ombro", (s * 0.95, 2.15, -1.75))
        b.osso("canela_f" + ln, "coxa_f" + ln, (s * 1.0, 1.2, -1.5))
        b.osso("pe_f" + ln, "canela_f" + ln, (s * 1.0, 0.42, -1.78))
        m = b.em("coxa_f" + ln)
        m.elipsoide(P, (s * 0.98, 1.8, -1.72), (0.55, 0.78, 0.66), k=0.35)
        m.cone(P, (s * 0.98, 1.8, -1.72), (s * 1.0, 1.2, -1.5), 0.48, 0.38, k=0.15)
        m = b.em("canela_f" + ln)
        m.esfera(P, (s * 1.0, 1.2, -1.45), 0.37, k=0.08)
        m.cone(P, (s * 1.0, 1.18, -1.5), (s * 1.0, 0.42, -1.78), 0.36, 0.33, k=0.1)
        sulco_anel(m, P, V(s * 1.0, 0.98, -1.57), nz(V(0, -1.7, -0.35)), 0.36, 0.028)
        pe_colunar(b, "pe_f" + ln, V(s * 1.0, 0.0, -1.8), 0.4, V(0, 0, -1), n_dedos=3, alt=0.32, unha=0.26)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_")):
            b.rigidez[o["nome"]] = 0.45
    b.caixa = ((-1.85, -0.1, -5.45), (1.85, 4.35, 6.75))
    b.passo = 0.044
    b.alvos = {P: 12500, PL: 5200, G: 1700, L: 500}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  4. SALTIM — saltador pequeno, olhos na ponta das antenas
# =============================================================================
def saltim():
    b = Bicho("saltim", ["pele", "placa", "garra", "luz"], suave=0.035)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 0.42, 0.12))
    b.osso("tronco", "quadril", (0, 0.55, -0.02))
    b.osso("ombro", "tronco", (0, 0.68, -0.12))
    b.osso("barriga", "tronco", (0, 0.46, -0.08))
    b.osso("pescoco0", "ombro", (0, 0.8, -0.18))
    b.osso("cabeca", "pescoco0", (0, 0.92, -0.22))
    b.osso("mandibula", "cabeca", (0, 0.86, -0.3))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 0.4, 0.3), V(0, 0.33, 0.5), V(0, 0.3, 0.72), V(0, 0.31, 0.94), V(0, 0.36, 1.14)])

    m = b.em("quadril")
    m.elipsoide(P, (0, 0.4, 0.1), (0.19, 0.2, 0.21))
    m = b.em("tronco")
    m.elipsoide(P, (0, 0.55, -0.04), (0.165, 0.2, 0.165), rot=base_y(V(0, 1, -0.45)), k=0.08)
    m = b.em("barriga")
    m.elipsoide(P, (0, 0.47, -0.1), (0.14, 0.15, 0.12), k=0.06)
    m = b.em("ombro")
    m.elipsoide(P, (0, 0.7, -0.14), (0.13, 0.13, 0.12), k=0.06)
    # colar de pelo/pele em franja
    for i in range(14):
        a = math.radians(-100 + i * 200 / 13)
        p0 = V(math.sin(a) * 0.12, 0.78, -0.15 + math.cos(a) * 0.1)
        b.em("ombro").elipsoide(P, p0 + V(0, -0.02, 0), (0.03, 0.05, 0.022), rot=base_y(nz(V(math.sin(a), -0.6, math.cos(a)))), k=0.015)
    m = b.em("pescoco0")
    m.cone(P, (0, 0.72, -0.14), (0, 0.9, -0.22), 0.11, 0.1, k=0.04)
    # ---- cabeça grande, bochechas, focinho curto
    m = b.em("cabeca")
    m.elipsoide(P, (0, 0.99, -0.25), (0.15, 0.13, 0.14), k=0.04)
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.085, 0.9, -0.33), (0.075, 0.07, 0.075), k=0.03)
        m.elipsoide(P, (s * 0.06, 1.03, -0.35), (0.06, 0.025, 0.05), rot=base_y(V(0, 1, 0), V(1, 0, 0.3 * s)), k=0.02)
        m.esfera(P, (s * 0.022, 0.935, -0.432), 0.008, op=SUBTRAIR, k=0.004)
        for i in range(3):     # bigodes
            m.cone(P, (s * 0.07, 0.905 - i * 0.012, -0.39), (s * 0.12, 0.9 - i * 0.022, -0.4), 0.005, 0.0045, k=0.006)
    m.elipsoide(P, (0, 0.935, -0.39), (0.07, 0.045, 0.06), k=0.03)
    m.elipsoide(P, (0, 0.94, -0.43), (0.03, 0.022, 0.018), k=0.01)          # nariz
    m = b.em("mandibula")
    m.elipsoide(P, (0, 0.86, -0.37), (0.06, 0.024, 0.06), k=0.02)
    Rb = base_y(V(0, 1, 0.2), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 0.886, -0.39), (0.05, 0.004, 0.06), rot=Rb, op=SUBTRAIR, k=0.004)
    b.boca.append((V(0, 0.886, -0.39), (0.055, 0.012, 0.07), Rb))
    dentes(b.em("cabeca"), G, [(s * 0.012, 0.889, -0.43) for s in (-1, 1)], V(0, -1, -0.1), 0.016, 0.008)
    # chifrinhos e pintas acesas
    for s in (-1, 1):
        b.em("cabeca").cone(PL, (s * 0.05, 1.07, -0.2), (s * 0.075, 1.12, -0.14), 0.02, 0.006, k=0.01)
    for i in range(8):
        a = i * 2.4
        q, nn = projetar(b.m, P, [V(math.sin(a) * 0.3, 0.45 + 0.04 * (i % 3), 0.15 * math.cos(a) - 0.02)])
        o = ["ombro", "tronco", "quadril"][osso_na_cadeia(q[0], [b.p("ombro"), b.p("tronco"), b.p("quadril")])]
        if q[0][2] > -0.1:
            b.em(o).esfera(L, q[0] - nn[0] * 0.004, 0.012)
    # ---- antenas com olhos na ponta
    for s, ln in ((1, "d"), (-1, "e")):
        pts = [V(s * 0.06, 1.06, -0.25), V(s * 0.12, 1.25, -0.26), V(s * 0.17, 1.4, -0.28)]
        nomes = b.cadeia("antena_" + ln, "cabeca", pts)
        ponta = V(s * 0.2, 1.47, -0.3)
        cv = catmull([V(s * 0.04, 1.0, -0.25)] + pts + [ponta], 10)
        rr = [interp(t, [0, 0.3, 1.0], [0.035, 0.018, 0.015]) for t in np.linspace(0, 1, 10)]
        tubo_cadeia(b, P, cv, rr, nomes, k=0.02, k_junta=0.004)
        for i in range(1, 9):
            sulco_anel(b.em(nomes[osso_na_cadeia(cv[i], [b.p(x) for x in nomes])]), P, cv[i], nz(cv[i + 1] - cv[i - 1]), rr[i] * 0.95, 0.003)
        fr = V(s * 0.35, -0.05, -1)
        c = ponta + nz(fr) * 0.01 + V(0, 0.035, 0)
        Rr, Ur, Fr = quadro(fr)
        b.em(nomes[-1]).esfera(P, c - Fr * 0.035, 0.06, k=0.02)            # copa do olho
        b.em(nomes[-1]).toro(P, c - Fr * 0.005, 0.05, 0.012, rot=base_y(Fr), k=0.01)
        olho_completo(b, ln, nomes[-1], c, 0.058, fr, abertura=62, recuo=16, esp_palp=0.22, cavar=True)
        # orelhas em folha (membrana)
        b.osso("orelha_" + ln, "cabeca", (s * 0.12, 1.02, -0.2))
        bases, topos = [], []
        for i in range(9):
            t = i / 8
            ang = math.radians(-60 + 120 * t)
            bq = V(s * 0.12, 1.02, -0.2) + V(0, math.sin(ang) * 0.04, math.cos(ang) * 0.025)
            L2 = 0.2 * (0.6 + 0.4 * math.sin(math.pi * t))
            bases.append(bq)
            topos.append(bq + nz(V(s * 1.0, math.sin(ang) * 0.9 + 0.3, 0.35 + math.cos(ang) * 0.2)) * L2)
        b.em("orelha_" + ln).esfera(P, V(s * 0.12, 1.02, -0.2), 0.03, k=0.015)
        b.direta("membrana", lamina_membrana(bases, topos, n_v=4, raio_uv=8.0, ao_base=0.55), osso="orelha_" + ln)
    # ---- cauda fina com pincel de membrana
    cc = catmull([V(0, 0.38, 0.2), V(0, 0.4, 0.3), V(0, 0.33, 0.5), V(0, 0.3, 0.72), V(0, 0.31, 0.94), V(0, 0.36, 1.14), V(0, 0.4, 1.22)], 16)
    rc = [interp(t, [0, 0.2, 1.0], [0.08, 0.04, 0.012]) for t in np.linspace(0, 1, 16)]
    cad_c = ["quadril"] + cad_cauda
    tubo_cadeia(b, P, cc, rc, cad_c, k=0.03, k_junta=0.005)
    sulcos_tubo(b, P, cc, rc, cad_c, passo=1, r_sulco=(0.002, 0.08))
    b.em("cauda4").esfera(L, (0, 0.4, 1.22), 0.02)
    for sv in (1, -1):
        base_t, topo_t = [], []
        for i in range(10, 16):
            t = (i - 10) / 5
            base_t.append(cc[i] + V(0, sv * rc[i] * 0.5, 0))
            topo_t.append(cc[i] + V(0, sv * (0.04 + 0.09 * t), 0.03 * t))
        b.direta("membrana", lamina_membrana(base_t, topo_t, n_v=3, raio_uv=4.0), pesos_de=P)
    # ---- bracinhos e pernas de salto
    for s, ln in ((1, "d"), (-1, "e")):
        braco_curto(b, ln, "ombro", V(s * 0.1, 0.7, -0.2), V(s * 0.13, 0.6, -0.25), V(s * 0.12, 0.53, -0.32), 0.032, 0.02, unha=0.025)
        perna_digitigrada(b, ln, "quadril", V(s * 0.14, 0.4, 0.14), V(s * 0.17, 0.25, -0.06), V(s * 0.17, 0.16, 0.24),
                          V(s * 0.17, 0.025, 0.04), 0.11, 0.05, 0.03, n_dedos=3, comp_dedo=0.11, unha=0.35, esporao=False)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_", "dedos", "antena")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-0.42, -0.02, -0.52), (0.42, 1.6, 1.32))
    b.passo = 0.0085
    b.alvos = {P: 6200, PL: 300, G: 500, L: 300}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  5. PANDORGA — planador de quatro asas de membrana
# =============================================================================
def pandorga():
    b = Bicho("pandorga", ["pele", "placa", "garra", "luz"], suave=0.07)
    P, PL, G, L = "pele", "placa", "garra", "luz"
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 0.0, 0.45))
    b.osso("tronco", "quadril", (0, 0.02, 0.0))
    b.osso("ombro", "tronco", (0, 0.05, -0.42))
    b.osso("barriga", "tronco", (0, -0.1, 0.0))
    b.osso("pescoco0", "ombro", (0, 0.1, -0.75))
    b.osso("cabeca", "pescoco0", (0, 0.15, -1.0))
    b.osso("mandibula", "cabeca", (0, 0.07, -1.1))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 0, 0.95), V(0, 0, 1.4), V(0, -0.02, 1.85), V(0, -0.04, 2.3), V(0, -0.05, 2.75), V(0, -0.05, 3.2)])
    m = b.em("quadril")
    m.elipsoide(P, (0, -0.02, 0.48), (0.2, 0.17, 0.42))
    m = b.em("tronco")
    m.elipsoide(P, (0, 0.0, 0.0), (0.27, 0.22, 0.5), k=0.12)
    m = b.em("barriga")
    m.elipsoide(P, (0, -0.1, 0.05), (0.2, 0.14, 0.4), k=0.1)
    m = b.em("ombro")
    m.elipsoide(P, (0, 0.06, -0.45), (0.3, 0.2, 0.3), k=0.12)
    m.elipsoide(P, (0, -0.06, -0.55), (0.2, 0.16, 0.22), k=0.1)
    # quilha do peito e anéis do corpo
    m.elipsoide(P, (0, -0.16, -0.4), (0.05, 0.1, 0.32), k=0.08)
    for i in range(7):
        z = -0.25 + i * 0.16
        b.em("tronco" if z < 0.25 else "quadril").toro(P, (0, 0, z), 0.24 - 0.02 * abs(i - 2), 0.012, rot=base_y(V(0, 0, 1)), op=SUBTRAIR, k=0.01)
    m = b.em("pescoco0")
    m.cone(P, (0, 0.06, -0.62), (0, 0.13, -0.95), 0.18, 0.15, k=0.06)
    sulco_anel(m, P, V(0, 0.1, -0.8), V(0, 0.2, -1), 0.16, 0.01)
    # ---- cabeça redonda, focinho em bico curto
    m = b.em("cabeca")
    m.elipsoide(P, (0, 0.2, -1.05), (0.18, 0.14, 0.18), k=0.05)
    m.elipsoide(P, (0, 0.135, -1.25), (0.1, 0.048, 0.12), k=0.05)
    m.cone(G, (0, 0.11, -1.3), (0, 0.06, -1.42), 0.05, 0.008, k=0.02)
    for s in (-1, 1):
        m.elipsoide(P, (s * 0.1, 0.27, -1.12), (0.07, 0.03, 0.09), rot=base_y(V(0, 1, 0), V(1, 0, 0.3 * s)), k=0.02)
        # penachos sensores (placas finas) atrás da cabeça
        for i in range(3):
            a = math.radians(20 + i * 18)
            base = V(s * (0.08 + 0.03 * i), 0.27, -0.98 + 0.05 * i)
            lamina(b.em("cabeca"), PL, base, base + V(s * math.sin(a) * 0.3, 0.12 + 0.05 * i, 0.3 + 0.05 * i), 0.03, 0.012, V(0, 1, 0))
    m = b.em("mandibula")
    m.elipsoide(P, (0, 0.05, -1.22), (0.08, 0.032, 0.12), k=0.03)
    Rb = base_y(V(0, 1, 0.15), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 0.085, -1.27), (0.08, 0.008, 0.1), rot=Rb, op=SUBTRAIR, k=0.006)
    b.boca.append((V(0, 0.085, -1.27), (0.09, 0.025, 0.11), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 0.13, 0.2, -1.14), 0.085, V(s * 0.62, 0.05, -0.78), abertura=62, recuo=22, esp_palp=0.2)
    # ---- quatro asas: braço ósseo no bordo de ataque + membrana
    asas = {
        "f": ("ombro", [V(0.2, 0.1, -0.45), V(1.05, 0.22, -0.58), V(2.0, 0.3, -0.5), V(2.95, 0.24, -0.2)], [0.085, 0.06, 0.04, 0.012],
              [V(0.2, 0.0, 0.0), V(0.9, 0.05, 0.25), V(1.75, 0.1, 0.35), V(2.6, 0.12, 0.25), V(2.95, 0.22, -0.15)]),
        "t": ("quadril", [V(0.18, 0.02, 0.5), V(0.8, 0.07, 0.65), V(1.45, 0.1, 0.85), V(2.05, 0.06, 1.12)], [0.07, 0.05, 0.035, 0.01],
              [V(0.16, -0.02, 1.05), V(0.65, 0.0, 1.35), V(1.2, 0.03, 1.45), V(1.75, 0.04, 1.4), V(2.05, 0.06, 1.14)]),
    }
    for par, (pai, pts, rr, borda) in asas.items():
        for s, ln in ((1, "d"), (-1, "e")):
            S = np.diag([s, 1.0, 1.0])
            P_ = [S @ p for p in pts]
            nomes = []
            for i in range(3):
                nm = "asa%s_%s%d" % (par, ln, i)
                b.osso(nm, pai if i == 0 else nomes[-1], P_[i])
                nomes.append(nm)
            cv = catmull(P_, 16)
            rv = [interp(t, [0, 0.33, 0.66, 1.0], rr) for t in np.linspace(0, 1, 16)]
            tubo_cadeia(b, P, cv, rv, nomes, k=0.05 if par == "f" else 0.04, k_junta=0.01)
            for i in range(2, 15, 2):
                sulco_anel(b.em(nomes[osso_na_cadeia(cv[i], [b.p(x) for x in nomes])]), P, cv[i], nz(cv[i + 1] - cv[i - 1]), rv[i] * 0.95, 0.006)
            for i in (3, 6, 9, 12):
                q = cv[i] + V(0, rv[i] * 0.7, 0)
                b.em(nomes[osso_na_cadeia(cv[i], [b.p(x) for x in nomes])]).esfera(L, q, 0.018 + 0.01 * rv[i] / 0.08)
            # garrinha no "pulso"
            garra_curva(b.em(nomes[2]), G, P_[2] + V(0, 0, -0.03), V(0, -0.3, -1), CIMA, 0.09, 0.02, curva=1.0, n=3)
            bd = catmull([S @ p for p in borda], 22)
            ba = catmull(P_, 22)
            bases = [ba[i] + V(0, -0.01, rv[min(15, int(i / 21 * 15))] * 0.3) for i in range(22)]
            curv = [V(0, -0.06, 0) for _ in range(22)]
            b.direta("membrana", lamina_membrana(bases, bd, n_v=7, raio_uv=7.0 if par == "f" else 5.0, ao_base=0.6, curvar=curv),
                     pesos_de=P)
    # ---- pernas recolhidas com garras
    for s, ln in ((1, "d"), (-1, "e")):
        b.osso("coxa_" + ln, "quadril", (s * 0.13, -0.1, 0.55))
        b.osso("canela_" + ln, "coxa_" + ln, (s * 0.18, -0.24, 0.68))
        b.osso("pe_" + ln, "canela_" + ln, (s * 0.18, -0.28, 0.9))
        m = b.em("coxa_" + ln)
        m.elipsoide(P, (s * 0.15, -0.16, 0.6), (0.06, 0.09, 0.07), k=0.03)
        m = b.em("canela_" + ln)
        m.cone(P, (s * 0.18, -0.24, 0.68), (s * 0.18, -0.28, 0.9), 0.04, 0.03, k=0.02)
        m = b.em("pe_" + ln)
        for i in range(3):
            d = nz(V(s * (-0.3 + 0.3 * i), -0.2, 1))
            p1 = V(s * 0.18, -0.28, 0.9) + d * 0.07
            m.cone(P, V(s * 0.18, -0.28, 0.9), p1, 0.022, 0.016, k=0.01)
            garra_curva(m, G, p1, d, V(0, -1, 0), 0.05, 0.012, curva=1.2, n=3)
    # ---- cauda longa com flâmulas
    cc = catmull([V(0, 0, 0.75), V(0, 0, 0.95), V(0, 0, 1.4), V(0, -0.02, 1.85), V(0, -0.04, 2.3), V(0, -0.05, 2.75), V(0, -0.05, 3.2), V(0, -0.05, 3.4)], 20)
    rc = [interp(t, [0, 0.2, 1.0], [0.13, 0.07, 0.015]) for t in np.linspace(0, 1, 20)]
    cad_c = ["quadril"] + cad_cauda
    tubo_cadeia(b, P, cc, rc, cad_c, k=0.05, k_junta=0.008)
    sulcos_tubo(b, P, cc, rc, cad_c, passo=1, r_sulco=(0.003, 0.06))
    for sx in (-1, 1):
        base_t, topo_t = [], []
        for i in range(12, 20):
            t = (i - 12) / 7
            base_t.append(cc[i] + V(sx * rc[i] * 0.5, 0, 0))
            topo_t.append(cc[i] + V(sx * (0.06 + 0.2 * math.sin(math.pi * t * 0.9)), 0, 0.12 * t))
        b.direta("membrana", lamina_membrana(base_t, topo_t, n_v=3, raio_uv=5.0), pesos_de=P)
    for o in b.ossos:
        if o["nome"].startswith("asa"):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-3.1, -0.45, -1.5), (3.1, 0.55, 3.5))
    b.passo = 0.02
    b.alvos = {P: 6800, PL: 500, G: 300, L: 500}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  6. MORRÃO — colosso de seis patas, um morro que anda
# =============================================================================
def morrao():
    b = Bicho("morrao", ["pele", "placa", "garra", "rocha", "musgo", "luz"], suave=0.9)
    P, PL, G, R, M, L = "pele", "placa", "garra", "rocha", "musgo", "luz"
    b.osso("raiz", None, (0, 0, 0))
    b.osso("quadril", "raiz", (0, 10.5, 7.0))
    b.osso("tronco", "quadril", (0, 11.2, 0.0))
    b.osso("ombro", "tronco", (0, 10.8, -7.0))
    b.osso("barriga", "tronco", (0, 7.2, 0.0))
    b.cadeia("pescoco", "ombro", [V(0, 10.2, -10.8), V(0, 9.5, -13.2)])
    b.osso("cabeca", "pescoco1", (0, 8.9, -15.3))
    b.osso("mandibula", "cabeca", (0, 7.7, -16.0))
    cad_cauda = b.cadeia("cauda", "quadril", [V(0, 9.6, 11.5), V(0, 8.1, 13.8), V(0, 6.6, 15.6)])
    # ---- corpo enorme
    m = b.em("quadril")
    m.elipsoide(P, (0, 9.6, 7.0), (5.6, 4.4, 5.2))
    m = b.em("tronco")
    m.elipsoide(P, (0, 9.9, 0.0), (6.3, 4.6, 7.5), k=2.0)
    m = b.em("barriga")
    m.elipsoide(P, (0, 7.4, 0.0), (5.0, 2.9, 8.2), k=1.6)
    m = b.em("ombro")
    m.elipsoide(P, (0, 9.8, -7.0), (5.5, 4.4, 4.8), k=2.0)
    m.elipsoide(P, (0, 8.6, -9.4), (3.8, 3.4, 2.6), k=1.4)
    # dobras grossas de couro nos flancos
    for i in range(9):
        z = -8.0 + i * 2.0
        for s in (-1, 1):
            q, nn = projetar(b.m, P, [V(s * 7.0, 7.6, z)])
            if not na_pele(b.m, P, q[0]):
                continue
            o = ["ombro", "tronco", "quadril"][osso_na_cadeia(q[0], [b.p("ombro"), b.p("tronco"), b.p("quadril")])]
            b.em(o).elipsoide(P, q[0] + nn[0] * 0.05, (0.35, 2.1, 0.55), rot=base_y(V(0, 1, 0.1 * s), V(1, 0, 0)), k=0.4)
            b.em(o).elipsoide(P, q[0] + nn[0] * 0.25 + V(0, 0, 1.0), (0.18, 1.9, 0.18), rot=base_y(V(0, 1, 0)), k=0.25, op=SUBTRAIR)
            q2, n2 = projetar(b.m, P, [V(s * 7.0, 9.6, z + 1.0)])
            b.em(o).esfera(L, q2[0] - n2[0] * 0.08, 0.34 if i % 2 else 0.26)
    # ---- carapaça de rocha com musgo
    pedras = [((0, 13.2, 0.0), (5.6, 2.6, 7.2)), ((0, 13.0, -6.2), (4.6, 2.4, 3.6)), ((0, 12.6, 6.2), (4.8, 2.4, 3.8)),
              ((2.8, 14.6, -1.5), (2.4, 2.0, 3.0)), ((-2.6, 14.9, 1.8), (2.6, 2.1, 3.2)), ((0.4, 15.8, 0.3), (2.0, 1.8, 2.6)),
              ((-3.2, 13.8, -4.4), (2.1, 1.7, 2.3)), ((3.4, 13.6, 4.6), (2.2, 1.6, 2.4)), ((0, 14.4, -4.8), (1.8, 1.6, 2.0)),
              ((-1.0, 14.0, 5.6), (1.8, 1.5, 2.0))]
    for c, rr in pedras:
        o = ["ombro", "tronco", "quadril"][osso_na_cadeia(np.asarray(c, float), [b.p("ombro"), b.p("tronco"), b.p("quadril")])]
        b.em(o).elipsoide(R, c, rr, rot=rot_eixo((0, 1, 0), 17 * c[0]), k=0.9)
    b.em("tronco").ruido(R, (0, 13, 0), 0.55, 0.32, oitavas=4, semente=7, cristas=0.5, estratos=0.25, freq_estratos=1.4, raio_bbox=14.0)
    # musgo: almofadas no alto das pedras
    rng = np.random.default_rng(5)
    for i in range(26):
        x, z = rng.uniform(-5.0, 5.0), rng.uniform(-8.5, 8.5)
        q, nn = projetar(b.m, R, [V(x, 18.0, z)])
        if nn[0][1] < 0.55:
            continue
        o = ["ombro", "tronco", "quadril"][osso_na_cadeia(q[0], [b.p("ombro"), b.p("tronco"), b.p("quadril")])]
        r0 = rng.uniform(0.9, 1.8)
        b.em(o).elipsoide(M, q[0] + nn[0] * 0.05, (r0, 0.35, r0 * rng.uniform(0.8, 1.3)), rot=base_y(nn[0]), k=0.5)
    b.em("tronco").ruido(M, (0, 15, 0), 0.18, 1.4, oitavas=3, semente=3, cristas=0.0, raio_bbox=14.0)
    # ---- pescoço curto e cabeça baixa, olhar manso
    cad_p = ["ombro", "pescoco0", "pescoco1", "cabeca"]
    curva = catmull([V(0, 10.2, -8.5), V(0, 10.2, -10.8), V(0, 9.5, -13.2), V(0, 8.9, -15.3)], 10)
    raios = [interp(t, [0, 1.0], [3.6, 2.3]) for t in np.linspace(0, 1, 10)]
    tubo_cadeia(b, P, curva, raios, cad_p, k=1.2, k_junta=0.3)
    sulcos_tubo(b, P, curva, raios, cad_p, passo=1, r_sulco=(0.1, 0.04))
    m = b.em("cabeca")
    m.elipsoide(P, (0, 9.7, -15.9), (2.5, 2.0, 2.6), k=0.6)
    m.elipsoide(P, (0, 9.0, -17.8), (2.0, 1.0, 1.9), k=0.6)
    for s in (-1, 1):
        m.elipsoide(P, (s * 1.45, 10.45, -16.7), (1.05, 0.5, 1.3), rot=base_y(V(0, 1, 0), V(1, 0, 0.25 * s)), k=0.4)    # sobrancelha
        m.elipsoide(P, (s * 1.7, 8.75, -16.4), (0.8, 0.85, 1.1), k=0.5)                                                  # bochecha caída
        m.elipsoide(P, (s * 0.55, 9.15, -19.45), (0.45, 0.35, 0.3), k=0.2)
        m.esfera(P, (s * 0.55, 9.12, -19.72), 0.2, op=SUBTRAIR, k=0.1)
        for i in range(4):
            m.elipsoide(P, (s * (1.0 + 0.1 * i), 8.9 + 0.12 * i, -18.3 + 0.55 * i), (0.06, 0.6, 0.08),
                        rot=base_y(V(0, 1, 0.6)), k=0.06, op=SUBTRAIR)
        escama_quilha(b.em("cabeca"), PL, V(s * 1.35, 10.85, -16.6), V(s * 0.3, 1, -0.2), V(0, 0, -1), 0.9, 0.55, 0.35)
        b.em("cabeca").esfera(L, (s * 1.95, 8.95, -17.6), 0.3)
        b.em("cabeca").esfera(L, (s * 2.25, 9.25, -16.4), 0.24)
        b.em("cabeca").esfera(L, (s * 2.35, 9.85, -15.5), 0.2)
    b.em("cabeca").elipsoide(R, (0, 11.3, -15.4), (1.6, 0.9, 1.8), k=0.4)
    m = b.em("mandibula")
    m.elipsoide(P, (0, 7.1, -17.5), (1.75, 0.8, 1.8), k=0.4)
    m.elipsoide(P, (0, 6.9, -16.3), (1.4, 0.9, 1.3), k=0.5)
    for s in (-1, 1):   # presas que saem dos cantos da boca
        garra_curva(b.em("mandibula"), G, V(s * 1.5, 7.7, -18.6), V(s * 0.35, 0.6, -0.75), V(0, 1, 0.3), 1.9, 0.32, curva=-1.0, n=5, k=0.15)
    for i in range(12):   # barba de musgo
        a = -1.2 + i * 0.22
        p0 = V(math.sin(a) * 1.5, 6.6, -17.0 - math.cos(a) * 0.9)
        b.em("mandibula").cone(M, p0, p0 + V(0, -1.0 - 0.6 * (i % 3), 0.15), 0.22, 0.05, k=0.15)
    Rb = base_y(V(0, 1, 0.08), V(1, 0, 0))
    b.em("cabeca").caixa(P, (0, 7.95, -18.3), (1.6, 0.06, 1.3), rot=Rb, op=SUBTRAIR, k=0.08)
    b.boca.append((V(0, 7.95, -18.3), (1.7, 0.18, 1.4), Rb))
    for s, ln in ((1, "d"), (-1, "e")):
        olho_completo(b, ln, "cabeca", V(s * 2.0, 9.55, -17.0), 0.52, V(s * 0.8, 0.0, -0.6), abertura=50, recuo=30, esp_palp=0.18)
    # ---- cauda curta com pedra na ponta
    cc = catmull([V(0, 9.8, 10.0), V(0, 9.6, 11.5), V(0, 8.1, 13.8), V(0, 6.6, 15.6), V(0, 5.8, 16.6)], 10)
    rc = [interp(t, [0, 1.0], [3.0, 0.8]) for t in np.linspace(0, 1, 10)]
    cad_c = ["quadril"] + cad_cauda
    tubo_cadeia(b, P, cc, rc, cad_c, k=1.0, k_junta=0.25)
    sulcos_tubo(b, P, cc, rc, cad_c, passo=1, r_sulco=(0.08, 0.03))
    b.em("cauda2").elipsoide(R, (0, 6.3, 16.2), (1.3, 1.2, 1.5), k=0.3)
    # ---- seis patas de pilar, joelhos para fora
    for s, ln in ((1, "d"), (-1, "e")):
        for par, pai, z in (("f", "ombro", -6.5), ("m", "tronco", 0.0), ("t", "quadril", 6.5)):
            H = V(s * 4.8, 8.2, z)
            K = V(s * 7.6, 6.0, z + (0.6 if par == "f" else (-0.6 if par == "t" else 0.0)))
            A = V(s * 7.7, 1.4, z)
            b.osso("coxa_" + par + ln, pai, H)
            b.osso("canela_" + par + ln, "coxa_" + par + ln, K)
            b.osso("pe_" + par + ln, "canela_" + par + ln, A)
            m = b.em("coxa_" + par + ln)
            m.elipsoide(P, H * 0.5 + K * 0.5 + V(0, 0.6, 0), (1.9, 1.5, 1.8), rot=base_y(nz(K - H)), k=1.0)
            m.cone(P, H, K, 1.7, 1.5, k=0.6)
            m = b.em("canela_" + par + ln)
            m.esfera(P, K, 1.65, k=0.4)
            m.cone(P, K, A, 1.55, 1.35, k=0.4)
            for i in range(4):
                t = 0.35 + i * 0.12
                sulco_anel(m, P, K * (1 - t) + A * t, nz(A - K), 1.45 - 0.04 * i, 0.09)
            escama_quilha(b.em("canela_" + par + ln), PL, K + V(s * 1.4, 0.2, 0), V(s, 0.35, 0), V(0, 1, 0), 0.9, 0.7, 0.4)
            pe_colunar(b, "pe_" + par + ln, V(s * 7.7, 0.0, z), 1.6, V(0, 0, -1), n_dedos=4, abre=95, alt=1.1, unha=0.2)
    for o in b.ossos:
        if o["nome"].startswith(("coxa", "canela", "pe_")):
            b.rigidez[o["nome"]] = 0.5
    b.caixa = ((-10.2, -0.3, -20.2), (10.2, 19.0, 18.4))
    b.passo = 0.16
    b.alvos = {P: 16000, PL: 2600, G: 1200, R: 9500, M: 4000, L: 1500}
    b.duros = {PL: 34, G: 34}
    return b


# =============================================================================
#  Tabela e exportação
# =============================================================================
ESPECIES = {
    "gargalao": gargalao,
    "corisco": corisco,
    "bicudo": bicudo,
    "saltim": saltim,
    "pandorga": pandorga,
    "morrao": morrao,
}


def _salvar_cache(nome, b, sup):
    os.makedirs(CACHE, exist_ok=True)
    d = {"__ossos": json.dumps([dict(nome=o["nome"], pai=o["pai"], pos=list(map(float, o["pos"])),
                                     R=[list(map(float, r)) for r in o["R"]]) for o in b.ossos])}
    for k, s in sup.items():
        for a in ("v", "n", "c", "f", "uv", "uv2", "j", "w"):
            d[k + "|" + a] = s[a]
    np.savez_compressed(os.path.join(CACHE, nome + ".npz"), **d)


def _ler_cache(nome):
    cam = os.path.join(CACHE, nome + ".npz")
    if not os.path.exists(cam):
        return None
    z = np.load(cam, allow_pickle=False)
    ossos = json.loads(str(z["__ossos"]))
    for o in ossos:
        o["pos"] = np.array(o["pos"])
        o["R"] = np.array(o["R"])
    sup = {}
    for chave in z.files:
        if chave.startswith("__"):
            continue
        k, a = chave.split("|")
        sup.setdefault(k, {})[a] = z[chave]
    return ossos, sup


def exportar_glb(especies, caminho):
    """especies: {nome: (ossos, {superficie: malha})}. Grava um .glb com uma
    pele (skin) por espécie."""
    buf = bytearray()
    views, accs, meshes, nodes, skins, mats = [], [], [], [], [], []
    raizes = []

    def vista(bts, alvo=None):
        while len(buf) % 4:
            buf.append(0)
        v = {"buffer": 0, "byteOffset": len(buf), "byteLength": len(bts)}
        if alvo:
            v["target"] = alvo
        views.append(v)
        buf.extend(bts)
        return len(views) - 1

    def acessor(arr, ctype, tipo, alvo=34962, norm=False, limites=False):
        v = vista(np.ascontiguousarray(arr).tobytes(), alvo)
        a = {"bufferView": v, "componentType": ctype, "count": int(arr.shape[0]), "type": tipo}
        if norm:
            a["normalized"] = True
        if limites:
            a["min"] = [float(x) for x in arr.min(axis=0)]
            a["max"] = [float(x) for x in arr.max(axis=0)]
        accs.append(a)
        return len(accs) - 1

    for nome in sorted(especies):
        ossos, sup = especies[nome]
        # juntas: translação/rotação relativas ao pai
        base_no = len(nodes)
        glob = []
        for o in ossos:
            T = np.eye(4)
            T[:3, :3] = o["R"]
            T[:3, 3] = o["pos"]
            glob.append(T)
        for i, o in enumerate(ossos):
            loc = glob[i] if o["pai"] < 0 else np.linalg.inv(glob[o["pai"]]) @ glob[i]
            no = {"name": "%s_%s" % (nome, o["nome"]), "translation": [float(x) for x in loc[:3, 3]]}
            R = loc[:3, :3]
            if not np.allclose(R, np.eye(3), atol=1e-6):
                no["rotation"] = _quat(R)
            nodes.append(no)
        for i, o in enumerate(ossos):
            if o["pai"] >= 0:
                nodes[base_no + o["pai"]].setdefault("children", []).append(base_no + i)
            else:
                raizes.append(base_no + i)
        ibm = np.stack([np.linalg.inv(T).T.reshape(-1) for T in glob]).astype(np.float32)  # coluna-major
        ia = acessor(ibm, 5126, "MAT4", alvo=None)
        skins.append({"name": nome, "joints": [base_no + i for i in range(len(ossos))], "inverseBindMatrices": ia,
                      "skeleton": base_no})
        prims = []
        for sn in sorted(sup):
            d = sup[sn]
            if len(d["f"]) == 0:
                continue
            at = {"POSITION": acessor(np.asarray(d["v"], np.float32), 5126, "VEC3", limites=True)}
            nn = np.asarray(d["n"], np.float32)
            nn = nn / np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
            at["NORMAL"] = acessor(nn.astype(np.float32), 5126, "VEC3")
            at["COLOR_0"] = acessor(np.asarray(d["c"], np.uint8), 5121, "VEC4", norm=True)
            at["TEXCOORD_0"] = acessor(np.asarray(d["uv"], np.float32), 5126, "VEC2")
            at["TEXCOORD_1"] = acessor(np.asarray(d["uv2"], np.float32), 5126, "VEC2")
            at["JOINTS_0"] = acessor(np.asarray(d["j"], np.uint16), 5123, "VEC4")
            w = np.asarray(d["w"], np.float32)
            w = w / np.maximum(w.sum(axis=1, keepdims=True), 1e-9)
            at["WEIGHTS_0"] = acessor(w.astype(np.float32), 5126, "VEC4")
            ind = acessor(np.asarray(d["f"], np.uint32).reshape(-1), 5125, "SCALAR", alvo=34963)
            mats.append({"name": "%s__%s" % (nome, sn)})
            prims.append({"attributes": at, "indices": ind, "mode": 4, "material": len(mats) - 1})
        meshes.append({"name": nome + "_malha", "primitives": prims})
        nodes.append({"name": nome + "_malha", "mesh": len(meshes) - 1, "skin": len(skins) - 1})
        raizes.append(len(nodes) - 1)
    gl = {"asset": {"version": "2.0", "generator": "GALAXIA X fauna_selva.py"}, "scene": 0,
          "scenes": [{"nodes": raizes}], "nodes": nodes, "meshes": meshes, "skins": skins, "materials": mats,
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


def _quat(R):
    """Matriz de rotação -> quaternion [x, y, z, w]."""
    t = np.trace(R)
    if t > 0:
        s = math.sqrt(t + 1.0) * 2
        w = 0.25 * s
        x = (R[2, 1] - R[1, 2]) / s
        y = (R[0, 2] - R[2, 0]) / s
        z = (R[1, 0] - R[0, 1]) / s
    elif R[0, 0] > R[1, 1] and R[0, 0] > R[2, 2]:
        s = math.sqrt(1.0 + R[0, 0] - R[1, 1] - R[2, 2]) * 2
        w = (R[2, 1] - R[1, 2]) / s
        x = 0.25 * s
        y = (R[0, 1] + R[1, 0]) / s
        z = (R[0, 2] + R[2, 0]) / s
    elif R[1, 1] > R[2, 2]:
        s = math.sqrt(1.0 + R[1, 1] - R[0, 0] - R[2, 2]) * 2
        w = (R[0, 2] - R[2, 0]) / s
        x = (R[0, 1] + R[1, 0]) / s
        y = 0.25 * s
        z = (R[1, 2] + R[2, 1]) / s
    else:
        s = math.sqrt(1.0 + R[2, 2] - R[0, 0] - R[1, 1]) * 2
        w = (R[1, 0] - R[0, 1]) / s
        x = (R[0, 2] + R[2, 0]) / s
        y = (R[1, 2] + R[2, 1]) / s
        z = 0.25 * s
    q = np.array([x, y, z, w])
    return [float(a) for a in q / np.linalg.norm(q)]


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
            dado = _ler_cache(nome)
        if dado is None:
            print("== " + nome)
            FALHAS_PROJ.clear()
            b = fn()
            if FALHAS_PROJ:
                # (os detalhes conferidos com na_pele() são pulados; os outros
                # usam a normal nula e escama_quilha descarta sozinha)
                print("  nota: %d projeções não chegaram à pele (linhas %s)" % (
                    sum(f[0] for f in FALHAS_PROJ), sorted({f[1] for f in FALHAS_PROJ})))
            sup = construir(b)
            _salvar_cache(nome, b, sup)
            dado = _ler_cache(nome)
        todas[nome] = dado
        print("  %-10s %6d tri  %d ossos" % (nome, sum(len(s["f"]) for s in dado[1].values()), len(dado[0])))
    os.makedirs(CACHE, exist_ok=True)
    tmp = os.path.join(CACHE, "_saida_tmp.glb")
    exportar_glb(todas, tmp)
    os.replace(tmp, saida)
    print("TOTAL %d triângulos, %.0fs -> %s" % (sum(sum(len(s["f"]) for s in d[1].values()) for d in todas.values()),
                                                time.time() - t0, saida))


if __name__ == "__main__":
    main()

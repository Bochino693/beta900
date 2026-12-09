"""
GALÁXIA X — naves e robôs em alta resolução (superfície dura).

Gera res://modelos3d/naves.glb com a nave do jogador (X-1) e os inimigos
mecânicos (caça, drone, mina, robô, sentinela, torreta, soldadinho e
cristal). Cada nó do .glb se chama "<modelo>_<pivô>__<campo>" e já está nas
coordenadas locais do pivô correspondente em ModelosNaves (frente = -Z,
cima = +Y); o Godot só encaixa as malhas e aplica os materiais.

Superfície dura: cortes secos e chanfros planos (Duro.bloco, prisma_n),
sulcos de painel, placas de blindagem sobrepostas, frisos, grelhas,
pistões, cabos e parafusos. A malha sai por DUAL CONTOURING (dc.py: o
vértice cai sobre a quina real do SDF, sem Taubin), é reduzida com pyfqmr
e as normais são separadas por ângulo (quinas vivas) e as cores dos vértices guardam R = oclusão (de TODAS as peças do
modelo) e G = convexidade (desgaste das quinas), lidas pelo shader "casco".

Uso:  python naves.py [--rapido] [--so=nave,caca,...]
"""
import math
import os
import sys
import time

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sdf  # noqa: E402
from sdf import (Modelo, rot_euler, UNIR, SUBTRAIR, INTERSECTAR, TEMP_INICIO,  # noqa: E402
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR, PLANO, CONE_R)

RAPIDO = "--rapido" in sys.argv
VERBOSO = "-v" in sys.argv
MC = "--mc" in sys.argv       # marching cubes antigo (só para comparar)
FATOR = 1.7 if RAPIDO else 1.0
AQUI = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "naves.glb")
CACHE = os.path.join(AQUI, "_cache_naves_rapido" if RAPIDO else "_cache_naves")

# campos que não fazem sombra nos outros (vidro transparente, luzes)
SEM_SOMBRA = ("vidro", "luz", "cristal")


def tri(n):
    return int(n / (FATOR * FATOR))


def ps(p):
    return p * FATOR


def unit(v):
    v = np.array(v, float)
    return v / np.linalg.norm(v)


def base(x, y):
    """Rotação local->mundo com eixo X ao longo de x e Y o mais perto de y."""
    x = unit(x)
    y = np.array(y, float)
    y = unit(y - x * x.dot(y))
    z = np.cross(x, y)
    return np.stack([x, y, z], axis=1)


# =============================================================================
#  Escultor de superfície dura
# =============================================================================
NITIDEZ = 0.3   # fator dos arredondamentos e uniões suaves: superfície dura de quinas vivas


class Duro(Modelo):
    """Modelo com atalhos de superfície dura. Arredondamentos (arred) e
    uniões/cortes suaves (k) são reduzidos por NITIDEZ: quinas vivas, com
    bisel só onde há chanfro plano de verdade."""

    def caixa(self, campo, c, meia, arred=0.0, k=0.0, rot=None, op=UNIR):
        return super().caixa(campo, c, meia, arred * NITIDEZ, k * NITIDEZ, rot, op)

    def cilindro(self, campo, c, meia_altura, r, arred=0.0, k=0.0, rot=None, op=UNIR):
        return super().cilindro(campo, c, meia_altura, r, arred * NITIDEZ, k * NITIDEZ, rot, op)

    def plano(self, campo, normal, ponto, k=0.0, op=INTERSECTAR):
        return super().plano(campo, normal, ponto, k * NITIDEZ, op)

    def gravar(self, campo, k=0.0):
        return super().gravar(campo, k * NITIDEZ)

    def esfera(self, campo, c, r, k=0.0, op=UNIR):
        return super().esfera(campo, c, r, k * NITIDEZ, op)

    def cone(self, campo, a, b, r1, r2, k=0.0, op=UNIR):
        return super().cone(campo, a, b, r1, r2, k * NITIDEZ, op)

    def prisma(self, campo, pts, y0, y1, k=0.0, kb=0.03, rot=None, c=(0, 0, 0), cortes=(), op_gravar=True):
        """Prisma de polígono CONVEXO (pts no plano XZ local) entre y0 e y1,
        com quinas chanfradas (kb). cortes: planos extras (normal, ponto) em
        coordenadas locais (chanfros de bordo de ataque, afinamento...)."""
        self.entrar(c, rot)
        pts = [np.array(p, float) for p in pts]
        xs = [p[0] for p in pts]
        zs = [p[1] for p in pts]
        cx, cz = (min(xs) + max(xs)) * 0.5, (min(zs) + max(zs)) * 0.5
        hx, hz = (max(xs) - min(xs)) * 0.5 + 0.05, (max(zs) - min(zs)) * 0.5 + 0.05
        self.caixa(campo, (cx, (y0 + y1) * 0.5, cz), (hx, (y1 - y0) * 0.5 + 0.05, hz), op=TEMP_INICIO)
        # sentido do polígono
        area = 0.0
        for i in range(len(pts)):
            a, b = pts[i], pts[(i + 1) % len(pts)]
            area += a[0] * b[1] - b[0] * a[1]
        sg = 1.0 if area > 0 else -1.0
        for i in range(len(pts)):
            a, b = pts[i], pts[(i + 1) % len(pts)]
            d = b - a
            n = np.array([d[1], 0.0, -d[0]]) * sg
            self.plano(campo, n, (a[0], 0, a[1]), k=kb, op=TEMP_INTERSECTAR)
        self.plano(campo, (0, 1, 0), (0, y1, 0), k=kb, op=TEMP_INTERSECTAR)
        self.plano(campo, (0, -1, 0), (0, y0, 0), k=kb, op=TEMP_INTERSECTAR)
        for (n, q) in cortes:
            self.plano(campo, n, q, k=kb, op=TEMP_INTERSECTAR)
        self.sair()
        if op_gravar:
            self.gravar(campo, k)
        return self

    def sulco(self, campo, a, b, normal, largura=0.025, prof=0.02, arred=0.006):
        """Vinco de painel (subtrai uma régua fina de a até b)."""
        a = np.array(a, float)
        b = np.array(b, float)
        d = b - a
        L = np.linalg.norm(d)
        R = base(d, normal)
        return self.caixa(campo, (a + b) * 0.5, (L * 0.5, prof, largura * 0.5), arred=arred, rot=R, op=SUBTRAIR)

    def regua(self, campo, a, b, normal, largura, altura, arred=0.01, k=0.0, op=None):
        """Barra/placa retangular de a até b (largura no plano, altura ao longo da normal)."""
        a = np.array(a, float)
        b = np.array(b, float)
        d = b - a
        L = np.linalg.norm(d)
        R = base(d, normal)
        if op is None:
            return self.caixa(campo, (a + b) * 0.5, (L * 0.5, altura * 0.5, largura * 0.5), arred=arred, k=k, rot=R)
        return self.caixa(campo, (a + b) * 0.5, (L * 0.5, altura * 0.5, largura * 0.5), arred=arred, k=k, rot=R, op=op)

    def grelha(self, campo, c, u, v, n, passo, comp, larg, prof, arred=0.004):
        """Fileira de n fendas (ventilação) centrada em c: fendas ao longo de
        u, empilhadas ao longo de v, cavadas contra a normal u x v."""
        c = np.array(c, float)
        u = unit(u)
        v = unit(v)
        nrm = np.cross(u, v)
        R = np.stack([u, nrm, np.cross(u, nrm)], axis=1)
        for i in range(n):
            p = c + v * (i - (n - 1) * 0.5) * passo
            self.caixa(campo, p, (comp * 0.5, prof, larg * 0.5), arred=arred, rot=R, op=SUBTRAIR)
        return self

    def parafusos(self, campo, pts, r=0.018, h=0.008, normal=(0, 1, 0)):
        R = base(np.cross(normal, (1, 0, 0)) if abs(normal[0]) < 0.9 else np.cross(normal, (0, 0, 1)), normal)
        for p in pts:
            self.cilindro(campo, p, h, r, arred=h * 0.6, rot=R)
        return self

    def bloco(self, campo, c, meia, ch=0.0, rot=None, k=0.0, cortes=(), op_gravar=True):
        """Caixa de quinas CHANFRADAS a 45° (ch): superfície dura sem
        arredondar. Os 12 chanfros saem de 3 caixas giradas 45° (bem mais
        barato que 12 planos). cortes: planos extras (normal, ponto) locais."""
        self.entrar(c, rot)
        hx, hy, hz = (float(x) for x in meia)
        self.caixa(campo, (0, 0, 0), (hx, hy, hz), op=TEMP_INICIO)
        if ch > 0:
            r2 = math.sqrt(2.0)
            a = (hx + hy - ch) / r2
            self.caixa(campo, (0, 0, 0), (a, a, hz + 1.0), rot=rot_euler(z=45), op=TEMP_INTERSECTAR)
            a = (hx + hz - ch) / r2
            self.caixa(campo, (0, 0, 0), (a, hy + 1.0, a), rot=rot_euler(y=45), op=TEMP_INTERSECTAR)
            a = (hy + hz - ch) / r2
            self.caixa(campo, (0, 0, 0), (hx + 1.0, a, a), rot=rot_euler(x=45), op=TEMP_INTERSECTAR)
        for (n, q) in cortes:
            self.plano(campo, n, q, op=TEMP_INTERSECTAR)
        self.sair()
        if op_gravar:
            self.gravar(campo, k)
        return self

    def prisma_n(self, campo, c, n, r, meia, ch=0.0, rot=None, fase=0.0, k=0.0, cortes=(), op_gravar=True):
        """Prisma regular de n lados PAR (apótema r, eixo Y local, meia
        altura), com as bordas das tampas chanfradas (ch). Substitui
        cilindros. Cada par de faces opostas sai de uma caixa girada."""
        self.entrar(c, rot)
        R = r / math.cos(math.pi / n)
        self.cilindro(campo, (0, 0, 0), meia, R * 1.02, op=TEMP_INICIO)
        y = np.array([0.0, 1.0, 0.0])
        quatro = n % 4 == 0
        for i in range(n // 4 if quatro else n // 2):
            a = fase + 2 * math.pi * i / n
            self.caixa(campo, (0, 0, 0), (r, meia + 1.0, r if quatro else R + 1.0), rot=rot_euler(y=-math.degrees(a)),
                       op=TEMP_INTERSECTAR)
        if ch > 0:
            e = (r + meia - ch) / math.sqrt(2.0)
            for i in range(n // 2):
                a = fase + 2 * math.pi * i / n
                d = np.array([math.cos(a), 0.0, math.sin(a)])
                u = (d + y) / math.sqrt(2.0)
                v = (d - y) / math.sqrt(2.0)
                Rr = np.stack([u, v, np.cross(u, v)], axis=1)
                self.caixa(campo, (0, 0, 0), (e, e, R + 1.0), rot=Rr, op=TEMP_INTERSECTAR)
        for (nn, q) in cortes:
            self.plano(campo, nn, q, op=TEMP_INTERSECTAR)
        self.sair()
        if op_gravar:
            self.gravar(campo, k)
        return self

    def greebles(self, campos, c, u, v, larg, alt, n, tam, rng, alto=(0.25, 0.9), grelhas=True):
        """Espalha n blocos de equipamento (caixas, tampas, dutos curtos,
        grelhas) sobre o retângulo c +- u*larg +- v*alt, saindo pela normal u x v."""
        u = unit(u)
        v = unit(v)
        nrm = np.cross(u, v)
        R = np.stack([u, nrm, np.cross(u, nrm)], axis=1)
        c = np.array(c, float)
        for i in range(n):
            campo = campos[i % len(campos)]
            su, sv = tam * rng.uniform(0.3, 1.0), tam * rng.uniform(0.25, 0.8)
            sh = tam * rng.uniform(*alto) * 0.5
            p = c + u * rng.uniform(-larg + su, larg - su) + v * rng.uniform(-alt + sv, alt - sv)
            self.caixa(campo, p + nrm * (sh - tam * 0.05), (su, sh, sv), arred=tam * 0.02, rot=R)
            if grelhas and i % 3 == 0 and su > tam * 0.5:
                m_ = max(2, int(su / (tam * 0.18)))
                self.grelha(campo, p + nrm * (2 * sh - tam * 0.05), tuple(v), tuple(u), m_, su * 1.6 / m_,
                            sv * 1.4, su * 0.35 / m_, tam * 0.06)
            elif i % 4 == 1:
                self.caixa(campo, p + nrm * (2 * sh - tam * 0.03), (su * 0.6, tam * 0.06, sv * 0.6), arred=tam * 0.01,
                           rot=R)
        return self

    def haste(self, campo, a, b, r, arred=0.0, k=0.0, op=None):
        """Cilindro de a até b (tubos, cabos grossos, canos)."""
        a = np.array(a, float)
        b = np.array(b, float)
        d = b - a
        kw = {} if op is None else {"op": op}
        return self.cilindro(campo, (a + b) * 0.5, np.linalg.norm(d) * 0.5, r, arred=arred, k=k,
                             rot=sdf.base_y(d), **kw)

    def viga(self, campo, a, b, w, h, normal=(0, 1, 0), ch=0.0):
        """Viga de seção retangular chanfrada de a até b."""
        a = np.array(a, float)
        b = np.array(b, float)
        d = b - a
        return self.bloco(campo, (a + b) * 0.5, (np.linalg.norm(d) * 0.5, h * 0.5, w * 0.5), ch=ch,
                          rot=base(d, normal))

    def pistao(self, camisa, haste, a, b, r):
        """Pistão hidráulico: camisa de a até 55%, gaxeta, haste polida até b
        e olhais nas pontas."""
        a = np.array(a, float)
        b = np.array(b, float)
        d = b - a
        mid = a + d * 0.55
        self.haste(camisa, a, mid, r)
        self.haste(camisa, mid - d * 0.03, mid + d * 0.025, r * 1.22)
        self.haste(haste, mid, b, r * 0.55)
        lado = np.cross(unit(d), (0, 1, 0) if abs(unit(d)[1]) < 0.9 else (1, 0, 0))
        for p in (a, b):
            self.haste(camisa, p - lado * r * 0.9, p + lado * r * 0.9, r * 0.85)
        return self

    def cabo(self, campo, pts, r):
        """Cabo/mangueira passando pelos pontos (segmentos retos soldados)."""
        for i in range(len(pts) - 1):
            self.cone(campo, pts[i], pts[i + 1], r, r)
        return self


# =============================================================================
#  Peças e montagem
# =============================================================================
class Peca:
    def __init__(self, nome, modelo, bmin, bmax, passo, alvos, origem=(0, 0, 0), espelho=None,
                 suav=1, angulo=34.0, h_conv=0.02, isolada=False):
        self.nome = nome
        self.m = modelo
        self.bmin = bmin
        self.bmax = bmax
        self.passo = ps(passo)
        self.alvos = {c: tri(n) for c, n in alvos.items()}
        self.origem = np.array(origem, float)
        self.espelho = espelho      # nome do pivô espelhado (lado -X), se houver
        self.suav = suav
        self.angulo = angulo
        self.h_conv = h_conv
        self.isolada = isolada      # oclusão só da própria peça (peças instanciadas várias vezes)


def _prims_mundo(peca, espelhar, desloc_campo):
    S = np.diag([-1.0, 1.0, 1.0])
    out = []
    o = peca.origem * (np.array([-1, 1, 1.0]) if espelhar else 1.0)
    for (tipo, op, ci, k, c, rot_t, p, rb) in peca.m.prims:
        c2 = np.array(c, float)
        p2 = p.copy()
        r2 = rot_t
        if espelhar:
            c2 = c2 * np.array([-1, 1, 1.0])
            if tipo == CONE_R:
                p2[0] = -p2[0]
                p2[3] = -p2[3]
            elif tipo == PLANO:
                p2[0] = -p2[0]
            else:
                R = rot_t.T
                r2 = (S @ R @ S).T.copy()
        if tipo == PLANO:
            p2[3] = p2[3] + p2[0] * o[0] + p2[1] * o[1] + p2[2] * o[2]
        else:
            c2 = c2 + o
        out.append((tipo, op, ci + desloc_campo, k, c2, r2, p2, rb))
    return out


def modelo_oclusao(pecas):
    """Junta todas as peças (e cópias espelhadas) em um só campo, no
    referencial do modelo: a oclusão de uma peça vê as outras."""
    campos = []
    prims = []
    sombra = []
    for pc in pecas:
        for esp in ([False, True] if pc.espelho else [False]):
            d = len(campos)
            campos += ["%s%s:%s" % (pc.nome, "~" if esp else "", c) for c in pc.m.campos]
            sombra += [not c.startswith(SEM_SOMBRA) for c in pc.m.campos]
            prims += _prims_mundo(pc, esp, d)
    m = Modelo(campos)
    m.prims = prims
    return m, np.array(sombra)


def _submodelo(m, fi):
    """Só as primitivas de um campo (os grupos TEMP_* são sempre de um campo
    só): a grade e o gradiente do dual contouring ficam bem mais baratos."""
    sub = Modelo([m.campos[fi]])
    sub.prims = [(t, op, 0, k, c, r, p, rb) for (t, op, ci, k, c, r, p, rb) in m.prims if ci == fi]
    return sub


def _caixa_campo(sub, bmin, bmax, folga):
    """Caixa envolvente do campo (primitivas que somam material)."""
    from sdf import UNIR
    lo, hi = np.full(3, np.inf), np.full(3, -np.inf)
    for (t, op, ci, k, c, r, p, rb) in sub.prims:
        if t == PLANO or op not in (UNIR, TEMP_INICIO, TEMP_UNIR):
            continue
        lo = np.minimum(lo, np.array(c) - rb - k)
        hi = np.maximum(hi, np.array(c) + rb + k)
    lo = np.maximum(lo - folga, bmin)
    hi = np.minimum(hi + folga, bmax)
    return lo, hi


def _malha_bruta(pc):
    """Por campo: grade SDF -> dual contouring -> redução (pyfqmr)."""
    import trimesh
    from skimage.measure import marching_cubes
    from dc import dual_contouring
    import pyfqmr
    m = pc.m
    passo = pc.passo
    t0 = time.time()
    out = {}
    tg = 0.0
    for fi, nome in enumerate(m.campos):
        if nome not in pc.alvos:
            continue
        sub = _submodelo(m, fi)
        lo, hi = _caixa_campo(sub, np.array(pc.bmin, float), np.array(pc.bmax, float), passo * 3)
        if (hi <= lo).any():
            print("    (campo vazio: %s)" % nome)
            continue
        # grade alinhada à da peça inteira
        bmin = np.array(pc.bmin, float) + np.floor((lo - np.array(pc.bmin, float)) / passo) * passo
        n = np.ceil((hi - bmin) / passo).astype(int) + 1
        t1 = time.time()
        v = sdf._grade(bmin, passo, int(n[0]), int(n[1]), int(n[2]), 4, 1.25, *sub.arrays(), 1)[0]
        tg += time.time() - t1
        if v.min() > 0 or v.max() < 0:
            print("    (campo vazio: %s)" % nome)
            continue
        v = np.pad(v, 1, constant_values=1.0)
        if MC:
            verts, faces, _, _ = marching_cubes(v, 0.0, spacing=(passo, passo, passo), allow_degenerate=False)
            verts += bmin - passo
        else:
            # dual contouring: um vértice por célula, no ponto da QEF dos
            # planos tangentes (gradiente exato do SDF) -> quinas e vincos vivos
            verts, faces = dual_contouring(v, bmin - passo, passo,
                                           lambda p, _s=sub: sdf._normais_sdf(_s, p, 0, passo * 0.1))
        mm = trimesh.Trimesh(verts, faces, process=True)
        if VERBOSO:
            print("    %s: %d tri brutos em %.1fs" % (nome, len(mm.faces), time.time() - t0))
        if mm.volume < 0:
            mm.invert()
        if MC and pc.suav > 0:
            trimesh.smoothing.filter_taubin(mm, lamb=0.5, nu=-0.53, iterations=pc.suav)
        alvo = pc.alvos[nome]
        if len(mm.faces) > alvo:
            # ruído ínfimo: faces exatamente coplanares (planos do SDF) travam o redutor
            vj = mm.vertices + np.random.default_rng(fi + 1).normal(scale=passo * 0.006, size=mm.vertices.shape)
            s = pyfqmr.Simplify()
            s.setMesh(vj, mm.faces)
            s.simplify_mesh(target_count=alvo, aggressiveness=5, preserve_border=False, verbose=False)
            vv, ff, _ = s.getMesh()
            mm = trimesh.Trimesh(vv, ff, process=True)
        out[nome] = (fi, mm)
    print("  %s: %d prims, grades %.1fs, total %.1fs" % (pc.nome, len(m.prims), tg, time.time() - t0))
    return out


def _normais_duras(v, f, angulo):
    """Normais por canto de face (suavização por ângulo, como o "auto
    smooth"): quinas vivas ficam com normais separadas. Devolve
    (vértices, faces, normais, índice do vértice original)."""
    v0 = v[f[:, 1]] - v[f[:, 0]]
    v1 = v[f[:, 2]] - v[f[:, 0]]
    fn = np.cross(v0, v1)
    fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-20)
    # ângulo de cada canto (peso)
    P = v[f]
    ang = np.zeros(f.shape)
    for j in range(3):
        a = P[:, (j + 1) % 3] - P[:, j]
        b = P[:, (j + 2) % 3] - P[:, j]
        cs = (a * b).sum(1) / np.maximum(np.linalg.norm(a, axis=1) * np.linalg.norm(b, axis=1), 1e-20)
        ang[:, j] = np.arccos(np.clip(cs, -1, 1))
    cv = f.reshape(-1)
    cang = ang.reshape(-1)
    nc = len(cv)
    cface = np.arange(nc) // 3
    ordem = np.argsort(cv, kind="stable")
    nv = len(v)
    cont = np.bincount(cv, minlength=nv)
    ini = np.concatenate([[0], np.cumsum(cont)[:-1]])
    cnt = cont[cv]
    par_c = np.repeat(np.arange(nc), cnt)
    desl = np.arange(len(par_c)) - np.repeat(np.cumsum(cnt) - cnt, cnt)
    par_c2 = ordem[np.repeat(ini[cv], cnt) + desl]
    dots = (fn[cface[par_c]] * fn[cface[par_c2]]).sum(1)
    ok = dots > math.cos(math.radians(angulo))
    w = cang[par_c2] * ok
    nrm = np.zeros((nc, 3))
    for e in range(3):
        nrm[:, e] = np.bincount(par_c, weights=w * fn[cface[par_c2], e], minlength=nc)
    nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-20)
    q = np.round(nrm * 200).astype(np.int64)
    chave = np.stack([cv, q[:, 0], q[:, 1], q[:, 2]], axis=1)
    _, idx, inv = np.unique(chave, axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    vn = nrm[idx]
    vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-20)
    return v[cv[idx]], inv.reshape(-1, 3), vn, cv[idx]


def _cores(pc, fi, mm, occ, sombra, espelho=False):
    """R = oclusão (todas as peças), G = convexidade (quinas)."""
    v = np.asarray(mm.vertices)
    nrm = np.asarray(mm.vertex_normals)
    o = pc.origem * (np.array([-1, 1, 1.0]) if espelho else 1.0)
    vw = v + o
    ao = np.zeros(len(v))
    esc = 0.0
    for i, h in enumerate([0.035, 0.1, 0.25, 0.55]):
        d = sdf.avaliar_pontos(occ, vw + nrm * h)[:, sombra]
        dm = d.min(axis=1)
        w = 1.0 / (1.6 ** i)
        ao += w * np.clip(h - dm, 0.0, h) / h
        esc += w
    ao = np.clip(1.0 - ao / esc * 1.45, 0.0, 1.0)
    # convexidade: quão "perto da borda" o ponto logo abaixo da superfície está
    h = pc.h_conv
    sub = _submodelo(pc.m, fi)
    dent = sdf.avaliar_pontos(sub, v - nrm * h)[:, 0]
    fora = sdf.avaliar_pontos(sub, v + nrm * h)[:, 0]
    cvx = np.clip((dent + h) / h, 0.0, 1.0)
    ccv = np.clip((h - fora) / h, 0.0, 1.0)
    conv = np.clip(0.5 + 0.75 * cvx - 0.5 * ccv, 0.0, 1.0)
    cores = np.zeros((len(v), 4), np.uint8)
    cores[:, 0] = (ao * 255).astype(np.uint8)
    cores[:, 1] = (conv * 255).astype(np.uint8)
    cores[:, 3] = 255
    return cores


def _final(v, f, n, c):
    import trimesh
    mm = trimesh.Trimesh(v, f, process=False)
    mm.vertex_normals = n
    mm.visual.vertex_colors = c
    return mm


# Orçamento de triângulos por modelo (o jogo tem de rodar liso em PCs comuns):
# inimigos comuns <= 15k, chefes <= 250k. Os alvos de redução das peças são
# escalados para caber (as cópias espelhadas contam em dobro).
ORCAMENTO = {"nave": 90000, "caca": 14000, "drone": 14000, "mina": 13000, "robo": 15000, "sentinela": 14000,
             "torreta": 14000, "soldadinho": 13000, "cristal": 12000, "teg_caca": 14800, "armada_caca": 15000,
             "alvo": 12000, "alvo_blindado": 15000, "portal": 24000, "soldador": 200000,
             "teg_fragata": 40000, "armada_cruzador": 40000, "estacao": 140000}
# peças repetidas no jogo (o orçamento conta o modelo montado)
INSTANCIAS = {"portal": {"segmento": 8, "propulsor": 4},
              "estacao": {"raio": 4, "anel": 8, "anel_dan": 3, "painel": 4}}


def _aplicar_orcamento(nome, pecas):
    orc = ORCAMENTO.get(nome)
    if not orc:
        return
    rep = INSTANCIAS.get(nome, {})
    soma = sum(sum(pc.alvos.values()) * (2 if pc.espelho else 1) * rep.get(pc.nome, 1) for pc in pecas)
    if soma <= orc:
        return
    f = orc / soma
    for pc in pecas:
        pc.alvos = {c: max(int(n * f), min(n, 40)) for c, n in pc.alvos.items()}
    print("  orçamento %d tri: alvos x%.2f" % (orc, f))


def construir(nome, pecas):
    import trimesh
    t0 = time.time()
    _aplicar_orcamento(nome, pecas)
    occ, sombra = modelo_oclusao([pc for pc in pecas if not pc.isolada])
    saida = {}
    for pc in pecas:
        brutas = _malha_bruta(pc)
        if pc.isolada:
            o_pc, s_pc = modelo_oclusao([pc])
        for campo, (fi, mm) in brutas.items():
            cores = _cores(pc, fi, mm, o_pc, s_pc) if pc.isolada else _cores(pc, fi, mm, occ, sombra)
            v, f, n, idx = _normais_duras(np.asarray(mm.vertices), np.asarray(mm.faces), pc.angulo)
            saida["%s_%s__%s" % (nome, pc.nome, campo)] = _final(v, f, n, cores[idx])
            if pc.espelho:
                ve = v * np.array([-1, 1, 1.0])
                ne = n * np.array([-1, 1, 1.0])
                saida["%s_%s__%s" % (nome, pc.espelho, campo)] = _final(ve, f[:, ::-1].copy(), ne, cores[idx])
    for k, mm in saida.items():
        print("    %s: %d tri" % (k, len(mm.faces)))
    print("  %s pronto em %.1fs" % (nome, time.time() - t0))
    return saida


# =============================================================================
#  X-1 — a nave do jogador (caça multimissão)
#  ~6,2 m de comprimento, ~5,9 m de envergadura; nariz em -Z.
# =============================================================================
MOTOR_X = 0.64
MOTOR_Y = -0.07
BOCAL_Z = 2.45      # início do bocal
SAIDA_Z = 2.78      # plano de saída das chamas


def _plano_d(m, campo, n, q, d, k, op=TEMP_INTERSECTAR):
    """Plano deslocado d para fora (inflar uma forma para fazer placas)."""
    n = unit(n)
    m.plano(campo, n, np.array(q, float) + n * d, k=k, op=op)


def _forma_nariz(m, campo, k_final=0.0, extra=(), d=0.0):
    """Fuselagem dianteira: seção de diamante com quilha lateral (chine).
    d > 0 infla a forma (placas de blindagem por cima do casco)."""
    m.caixa(campo, (0, 0.05, -1.15), (0.75 + d, 0.6 + d, 2.35 + d), op=TEMP_INICIO)
    for s in (-1, 1):
        _plano_d(m, campo, (s, 0.62, -0.243), (s * 0.62, -0.02, -0.8), d, 0.05)
        _plano_d(m, campo, (s, -0.95, -0.243), (s * 0.62, -0.02, -0.8), d, 0.05)
        _plano_d(m, campo, (s, 0, 0), (s * 0.6, 0, 0), d, 0.12)
    _plano_d(m, campo, (0, 1, -0.22), (0, 0.30, -1.6), d, 0.06)
    _plano_d(m, campo, (0, 1, 0), (0, 0.46, 0), d, 0.12)
    _plano_d(m, campo, (0, -1, -0.14), (0, -0.36, -1.6), d, 0.06)
    _plano_d(m, campo, (0, -1, 0), (0, -0.38, 0), d, 0.1)
    _plano_d(m, campo, (0, 0, -1), (0, 0, -3.36), d, 0.08)
    for (n, q, kk) in extra:
        m.plano(campo, n, q, k=kk, op=TEMP_INTERSECTAR)
    m.gravar(campo, k_final)


def _forma_nacele(m, campo, k_final=0.05, extra=(), d=0.0):
    mx, my = MOTOR_X, MOTOR_Y
    m.caixa(campo, (mx, my, 1.1), (0.35 + d, 0.31 + d, 1.38 + d), arred=0.12 + d, op=TEMP_INICIO)
    _plano_d(m, campo, (1, 1.1, 0), (mx + 0.26, my + 0.25, 0), d, 0.06)
    _plano_d(m, campo, (1, -0.9, 0), (mx + 0.27, my - 0.24, 0), d, 0.06)
    _plano_d(m, campo, (1, 0, 0.18), (mx + 0.33, 0, 1.9), d, 0.06)
    _plano_d(m, campo, (0, 1, 0.16), (0, my + 0.3, 1.9), d, 0.06)
    _plano_d(m, campo, (0, 0, 1), (0, 0, BOCAL_Z + 0.02), d, 0.03)
    for (n, q, kk) in extra:
        m.plano(campo, n, q, k=kk, op=TEMP_INTERSECTAR)
    m.gravar(campo, k_final)


def _forma_dorso(m, campo, k_final=0.06, extra=(), d=0.0):
    m.caixa(campo, (0, 0.06, 1.2), (0.44 + d, 0.44 + d, 1.5 + d), arred=0.05, op=TEMP_INICIO)
    _plano_d(m, campo, (0, 1, 0.07), (0, 0.46, 0.0), d, 0.08)
    for s in (-1, 1):
        _plano_d(m, campo, (s, 0.9, 0), (s * 0.44, 0.26, 0), d, 0.06)
    _plano_d(m, campo, (0, 0, 1), (0, 0, 2.62), d, 0.06)
    for (n, q, kk) in extra:
        m.plano(campo, n, q, k=kk, op=TEMP_INTERSECTAR)
    m.gravar(campo, k_final)


def _caixa_regiao(x0, x1, y0, y1, z0, z1, k=0.014):
    """Planos que limitam uma placa a uma caixa alinhada aos eixos."""
    out = []
    for (n, q, lim) in (((-1, 0, 0), (x0, 0, 0), x0), ((1, 0, 0), (x1, 0, 0), x1),
                        ((0, -1, 0), (0, y0, 0), y0), ((0, 1, 0), (0, y1, 0), y1),
                        ((0, 0, -1), (0, 0, z0), z0), ((0, 0, 1), (0, 0, z1), z1)):
        if lim is not None:
            out.append((n, q, k))
    return out


def _capota(m, E, vidro="vidro"):
    """Capota em bolha (vidro com espessura, malha própria) + moldura escura."""
    cap_c, cap_r = (0, 0.3, -0.95), (0.405, 0.49, 1.02)
    m.elipsoide(vidro, cap_c, cap_r, op=TEMP_INICIO)
    m.elipsoide(vidro, cap_c, (cap_r[0] - 0.03, cap_r[1] - 0.03, cap_r[2] - 0.03), op=TEMP_SUBTRAIR)
    m.plano(vidro, (0, -1, 0), (0, 0.3, 0), op=TEMP_INTERSECTAR)
    m.gravar(vidro)
    # moldura: soleira, arco do para-brisa e arco traseiro
    m.elipsoide(E, cap_c, (cap_r[0] + 0.022, cap_r[1] + 0.022, cap_r[2] + 0.022), op=TEMP_INICIO)
    m.elipsoide(E, cap_c, (cap_r[0] - 0.015, cap_r[1] - 0.015, cap_r[2] - 0.015), op=TEMP_SUBTRAIR)
    m.plano(E, (0, 1, 0), (0, 0.39, 0), k=0.02, op=TEMP_INTERSECTAR)
    m.plano(E, (0, -1, 0), (0, 0.24, 0), op=TEMP_INTERSECTAR)
    m.gravar(E)
    for zc, w in ((-1.38, 0.026), (-0.22, 0.04)):
        m.elipsoide(E, cap_c, (cap_r[0] + 0.022, cap_r[1] + 0.022, cap_r[2] + 0.022), op=TEMP_INICIO)
        m.elipsoide(E, cap_c, (cap_r[0] - 0.015, cap_r[1] - 0.015, cap_r[2] - 0.015), op=TEMP_SUBTRAIR)
        m.plano(E, (0, 0, 1), (0, 0, zc + w), k=0.01, op=TEMP_INTERSECTAR)
        m.plano(E, (0, 0, -1), (0, 0, zc - w), k=0.01, op=TEMP_INTERSECTAR)
        m.plano(E, (0, -1, 0), (0, 0.3, 0), op=TEMP_INTERSECTAR)
        m.gravar(E)


def nave_corpo():
    m = Duro(["casco", "escuro", "acento", "metal", "vidro", "luz_branca", "luz_painel"])
    C, E, A, M = "casco", "escuro", "acento", "metal"
    # ---------------- nariz e fuselagem dianteira
    _forma_nariz(m, C)
    # chevrons laranja: faixas pintadas que atravessam o nariz (com fresta)
    for zc in (-2.62, -2.36):
        for s in (-1, 1):
            a = np.array([0.0, 0.0, zc])
            b = np.array([s * 0.7, 0.0, zc + 0.5])
            R = base(b - a, (0, 1, 0))
            L = np.linalg.norm(b - a)
            meio = (a + b) * 0.5
            m.caixa(C, meio, (L * 0.5 + 0.06, 0.8, 0.052), rot=R, op=SUBTRAIR)
    for zc in (-2.62, -2.36):
        for s in (-1, 1):
            a = np.array([0.0, 0.0, zc])
            b = np.array([s * 0.7, 0.0, zc + 0.5])
            d = unit(b - a)
            nrm = np.cross(d, (0, 1, 0))
            meio = (a + b) * 0.5
            _forma_nariz(m, A, extra=[(nrm, meio + nrm * 0.043, 0.01), (-nrm, meio - nrm * 0.043, 0.01),
                                      ((-s, 0, 0), (0, 0, 0), 0.0), ((0, -1, 0), (0, -0.03, 0), 0.01)])
    # ---------------- dorso entre os motores (desce até a cauda)
    _forma_dorso(m, C)
    # placa dorsal em relevo (aerofreio) com faixa escura
    _forma_dorso(m, C, k_final=0.0, d=0.016, extra=_caixa_regiao(-0.3, 0.3, 0.2, 0.7, 0.3, 1.32, 0.02))
    _forma_dorso(m, E, k_final=0.0, d=0.02, extra=_caixa_regiao(-0.07, 0.07, 0.2, 0.7, 0.45, 1.2, 0.015))
    m.sulco(C, (-0.25, 0.5, 0.82), (0.25, 0.5, 0.82), (0, 1, 0), 0.016, 0.03)
    # ---------------- cockpit: tina escura sob o vidro
    m.caixa(C, (0, 0.26, -0.95), (0.3, 0.26, 0.74), arred=0.08, op=SUBTRAIR)
    m.caixa(E, (0, 0.26, -0.95), (0.31, 0.26, 0.75), arred=0.08, op=TEMP_INICIO)
    m.caixa(E, (0, 0.30, -0.95), (0.28, 0.28, 0.72), arred=0.07, op=TEMP_SUBTRAIR)
    m.plano(E, (0, 1, 0), (0, 0.4, 0), op=TEMP_INTERSECTAR)
    m.gravar(E)
    # assento, encosto, apoio de cabeça, manche e painel com telas
    m.caixa(E, (0, 0.12, -0.62), (0.17, 0.06, 0.2), arred=0.03)
    m.caixa(E, (0, 0.33, -0.42), (0.16, 0.24, 0.05), arred=0.03, rot=rot_euler(x=-14))
    m.caixa(E, (0, 0.56, -0.38), (0.1, 0.06, 0.05), arred=0.025, rot=rot_euler(x=-14))
    m.cone(M, (0, 0.1, -0.88), (0, 0.27, -0.95), 0.018, 0.014)
    m.caixa(E, (0, 0.3, -1.5), (0.26, 0.06, 0.12), arred=0.03, rot=rot_euler(x=25))
    m.caixa("luz_painel", (0, 0.335, -1.47), (0.18, 0.012, 0.07), arred=0.008, rot=rot_euler(x=25))
    _capota(m, E)
    # ---------------- detalhes do nariz
    # sonda (pitot) com anel
    m.cone(M, (0, -0.055, -2.98), (0, -0.055, -3.5), 0.026, 0.009)
    m.cilindro(E, (0, -0.055, -3.06), 0.035, 0.036, arred=0.012, rot=rot_euler(x=90))
    # janela do sensor sob o nariz
    m.caixa(C, (0, -0.25, -2.25), (0.12, 0.06, 0.22), arred=0.03, rot=rot_euler(x=8), op=SUBTRAIR)
    m.caixa(E, (0, -0.25, -2.25), (0.115, 0.04, 0.215), arred=0.03, rot=rot_euler(x=8))
    # vincos de painel do nariz
    for zc in (-1.95, -2.85):
        for s in (-1, 1):
            m.sulco(C, (0, 0.5, zc), (s * 0.8, -0.0, zc + 0.12), (0, 1, 0.2), 0.02, 0.03)
    # ---------------- espelhar o que é lateral
    ini = m.tamanho()
    # placas laterais escuras sob a cabine e placa inferior do nariz
    _forma_nariz(m, E, d=0.016, extra=_caixa_regiao(0.33, 2.0, 0.0, 0.31, -1.78, -0.42, 0.016))
    _forma_nariz(m, C, d=0.014, extra=_caixa_regiao(0.05, 2.0, -1.0, -0.06, -2.95, -0.9, 0.016))
    m.sulco(C, (0.1, -0.35, -2.0), (0.6, -0.05, -2.0), (0.3, -1, 0), 0.016, 0.03)
    # entrada de ar (caret) com divisor de camada-limite
    mx = MOTOR_X
    m.caixa(C, (mx + 0.24, -0.08, -0.25), (0.22, 0.25, 0.58), arred=0.04, op=TEMP_INICIO)
    m.plano(C, unit((0.32, 0.12, -1)), (mx + 0.22, -0.08, -0.72), k=0.03, op=TEMP_INTERSECTAR)
    m.plano(C, unit((1, 0.8, 0)), (mx + 0.36, 0.17, 0), k=0.04, op=TEMP_INTERSECTAR)
    m.plano(C, unit((1, -0.8, 0)), (mx + 0.38, -0.33, 0), k=0.04, op=TEMP_INTERSECTAR)
    m.gravar(C, 0.0)
    # boca da entrada, lábio escuro e duto com o rotor do compressor
    m.caixa(C, (mx + 0.25, -0.08, -0.68), (0.165, 0.18, 0.4), arred=0.03, op=SUBTRAIR)
    m.caixa(E, (mx + 0.25, -0.08, -0.31), (0.175, 0.19, 0.05), arred=0.03)
    m.cone(M, (mx + 0.25, -0.08, -0.27), (mx + 0.25, -0.08, -0.42), 0.07, 0.015)
    for i in range(9):
        a = i * 2 * math.pi / 9
        d = np.array([math.cos(a), math.sin(a), 0])
        R = base(d, (0, 0, 1))
        m.caixa(M, np.array([mx + 0.25, -0.08, -0.33]) + d * 0.1, (0.06, 0.016, 0.01), rot=R @ rot_euler(x=25))
    # divisor de camada-limite (placa escura entre a entrada e a fuselagem)
    m.caixa(E, (mx - 0.01, -0.08, -0.52), (0.014, 0.2, 0.28), arred=0.008)
    # extensão do bordo de ataque (LERX) sobre a entrada
    m.prisma(C, [(0.18, -1.95), (1.02, -0.66), (1.02, -0.2), (0.4, -0.2)], 0.15, 0.19,
             kb=0.012, cortes=[(unit((0.84, 5.0, -1.29)), (0.18, 0.17, -1.95)), (unit((0.84, -3.0, -1.29)), (0.18, 0.17, -1.95))])
    # nacele do motor + placas: topo escuro (escudo térmico), ventre escuro, lateral branca
    _forma_nacele(m, C)
    _forma_nacele(m, E, k_final=0.0, d=0.015, extra=_caixa_regiao(-1, mx + 0.27, MOTOR_Y + 0.16, 1, 1.12, 2.4))
    _forma_nacele(m, E, k_final=0.0, d=0.012, extra=_caixa_regiao(-1, 2, -2, MOTOR_Y - 0.17, 0.35, 2.36))
    _forma_nacele(m, C, k_final=0.0, d=0.016, extra=_caixa_regiao(mx + 0.2, 2, MOTOR_Y - 0.14, MOTOR_Y + 0.13, 0.4, 1.75))
    m.caixa(A, (mx + 0.37, MOTOR_Y - 0.0, 1.85), (0.03, 0.11, 0.14), arred=0.015)
    # anel escuro onde o bocal encaixa
    m.cilindro(E, (mx, MOTOR_Y, BOCAL_Z - 0.06), 0.07, 0.3, arred=0.02, rot=rot_euler(x=90))
    # grelha de exaustão de calor sobre a nacele (aletas metálicas)
    m.caixa(E, (mx + 0.03, MOTOR_Y + 0.27, 1.62), (0.14, 0.06, 0.3), arred=0.02, op=SUBTRAIR)
    for i in range(7):
        m.caixa(M, (mx + 0.03, MOTOR_Y + 0.265, 1.38 + i * 0.08), (0.12, 0.03, 0.012), arred=0.006, rot=rot_euler(x=-30))
    m.caixa(C, (mx + 0.03, MOTOR_Y + 0.22, 1.62), (0.15, 0.05, 0.31), arred=0.02)
    # vincos de painel
    m.sulco(C, (mx + 0.2, 0.3, 0.32), (mx + 0.5, -0.4, 0.32), (1, 0.3, 0), 0.02, 0.03)
    m.sulco(C, (mx + 0.2, 0.3, 2.05), (mx + 0.5, -0.4, 2.05), (1, 0.3, 0), 0.02, 0.03)
    # quilhas ventrais
    m.prisma(C, [(-0.04, 1.3), (-0.04, 2.38), (0.24, 2.48), (0.24, 2.02)], -0.018, 0.018,
             rot=rot_euler(z=-60), c=(mx + 0.12, MOTOR_Y - 0.27, 0), kb=0.014, k=0.03)
    # luz de formação branca na lateral do nariz
    m.caixa("luz_branca", (0.43, 0.02, -1.95), (0.008, 0.015, 0.16), arred=0.006, rot=rot_euler(y=-13.5))
    m.espelhar(ini)
    # ---------------- dorso: antena-lâmina, sensor, antena de fio
    m.prisma(C, [(-0.04, 0.0), (0.17, 0.2), (0.17, 0.32), (-0.04, 0.3)], -0.014, 0.014,
             rot=rot_euler(z=90), c=(0, 0.43, 0.42), kb=0.012)
    m.cilindro(E, (0, 0.375, 1.7), 0.03, 0.12, arred=0.015)
    m.elipsoide(M, (0, 0.4, 1.7), (0.08, 0.03, 0.08))
    m.cone(M, (0.18, 0.36, 2.25), (0.18, 0.8, 2.5), 0.016, 0.011)
    # cauda central (ferrão) com luz branca
    m.caixa(C, (0, 0.0, 2.5), (0.17, 0.14, 0.2), arred=0.05, op=TEMP_INICIO)
    m.plano(C, unit((0, 1, 0.35)), (0, 0.12, 2.5), k=0.03, op=TEMP_INTERSECTAR)
    m.gravar(C, 0.03)
    m.cone(C, (0, 0.0, 2.55), (0, 0.0, 2.88), 0.13, 0.065, k=0.02)
    m.cilindro(E, (0, 0.0, 2.84), 0.04, 0.085, arred=0.015, rot=rot_euler(x=90))
    m.esfera("luz_branca", (0, 0.0, 2.9), 0.05)
    # faixa laranja no dorso, atrás da cabine
    m.caixa(A, (0, 0.445, -0.08), (0.33, 0.035, 0.06), arred=0.015, rot=rot_euler(x=4))
    return Peca("corpo", m, (-1.12, -0.55, -3.6), (1.12, 1.0, 3.05), 0.0108,
                {"casco": 31000, "escuro": 11000, "acento": 1200, "metal": 3000, "vidro": 2400, "luz_branca": 300, "luz_painel": 100},
                suav=1, angulo=33)


# --- asa direita (a esquerda é o espelho da malha) ---------------------------
ASA = [(0.75, -0.42), (2.62, 0.92), (2.84, 1.02), (2.84, 1.86), (0.75, 2.28)]
ASA_Y = -0.1
DIEDRO = -3.0       # graus (anedro leve)


def _asa_planos(m, campo, extra=(), subtrair=(), k=0.0, ini=None):
    """Grupo temporário com o perfil da asa (planta, espessura afinando e
    chanfros de bordo de ataque/fuga) + planos extras; grava no campo."""
    R = rot_euler(z=DIEDRO)
    m.entrar((0.75, ASA_Y, 0), R)
    loc = [(x - 0.75, z) for (x, z) in ASA]
    if ini is None:
        m.caixa(campo, (1.1, 0, 0.9), (1.25, 0.2, 1.45), op=TEMP_INICIO)
    else:
        ini(m, campo)
    n = len(loc)
    for i in range(n):
        a, b = np.array(loc[i]), np.array(loc[(i + 1) % n])
        d = b - a
        nn = np.array([d[1], 0.0, -d[0]])   # normal para fora (polígono anti-horário em XZ)
        m.plano(campo, nn, (a[0], 0, a[1]), k=0.025, op=TEMP_INTERSECTAR)
    # espessura: 0,06 na raiz -> 0,028 na ponta (meia)
    m.plano(campo, (0.016, 1, 0), (0, 0.06, 0), k=0.02, op=TEMP_INTERSECTAR)
    m.plano(campo, (0.011, -1, 0), (0, -0.045, 0), k=0.02, op=TEMP_INTERSECTAR)
    # chanfros do bordo de ataque (cima longo, baixo curto) e de fuga
    le = unit(np.array(loc[1]) - np.array(loc[0]))
    nle = np.array([le[1], 0, -le[0]])
    m.plano(campo, unit(nle + np.array([0, 3.2, 0])), (loc[0][0], 0.0, loc[0][1]), k=0.03, op=TEMP_INTERSECTAR)
    m.plano(campo, unit(nle + np.array([0, -2.2, 0])), (loc[0][0], 0.0, loc[0][1]), k=0.03, op=TEMP_INTERSECTAR)
    te = unit(np.array(loc[4]) - np.array(loc[3]))
    nte = np.array([-te[1], 0, te[0]])
    if nte[2] < 0:
        nte = -nte
    m.plano(campo, unit(nte + np.array([0, 2.6, 0])), (loc[3][0], 0.0, loc[3][1]), k=0.02, op=TEMP_INTERSECTAR)
    m.plano(campo, unit(nte + np.array([0, -2.6, 0])), (loc[3][0], 0.0, loc[3][1]), k=0.02, op=TEMP_INTERSECTAR)
    for (nn, q, kk) in extra:
        m.plano(campo, nn, q, k=kk, op=TEMP_INTERSECTAR)
    for (c, meia, rot) in subtrair:
        m.caixa(campo, c, meia, arred=0.006, rot=rot, op=TEMP_SUBTRAIR)
    m.sair()
    m.gravar(campo, k)


def _superficie_controle(x0, x1, prof, folga=0.0):
    """Caixa (centro, meia, rot) em coordenadas locais da asa para um flap/aileron
    ao longo do bordo de fuga, entre as envergaduras x0 e x1 (locais)."""
    p4 = np.array(ASA[3]) - np.array([0.75, 0])
    p5 = np.array(ASA[4]) - np.array([0.75, 0])
    u = unit(p5 - p4)                         # ao longo do bordo de fuga (para dentro)
    v = np.array([u[1], -u[0]])               # para a frente
    if v[1] > 0:
        v = -v
    def ponto(x):
        t = (x - p4[0]) / (p5[0] - p4[0])
        return p4 + (p5 - p4) * t
    a, b = ponto(x0), ponto(x1)
    meio = (a + b) * 0.5 + v * (prof * 0.5 - 0.05)
    L = np.linalg.norm(b - a)
    R = base((u[0], 0, u[1]), (0, 1, 0))
    return ((meio[0], 0, meio[1]), (L * 0.5 + folga, 0.3, prof * 0.5 + 0.05 + folga), R)


def nave_asa():
    m = Duro(["casco", "escuro", "acento", "metal", "luz_nav", "luz_branca", "luz_canhao"])
    C, E, A, M = "casco", "escuro", "acento", "metal"
    # superfícies de controle (locais): flap e aileron
    flap = _superficie_controle(1.25, 0.25, 0.34)
    ail = _superficie_controle(2.02, 1.32, 0.3)
    folga = 0.011
    flap_f = _superficie_controle(1.25 + folga, 0.25 - folga, 0.34, folga)
    ail_f = _superficie_controle(2.02 + folga, 1.32 - folga, 0.3, folga)
    # asa interna branca (até a faixa laranja)
    _asa_planos(m, C, extra=[((1, 0, 0), (1.5, 0, 0), 0.0)], subtrair=[flap_f, ail_f])
    # faixa laranja e ponta branca
    _asa_planos(m, A, extra=[((-1, 0, 0), (1.52, 0, 0), 0.0), ((1, 0, 0), (1.72, 0, 0), 0.0)], subtrair=[ail_f])
    _asa_planos(m, C, extra=[((-1, 0, 0), (1.74, 0, 0), 0.0)], subtrair=[ail_f])
    # flap e aileron escuros
    for (c, meia, rot) in (flap, ail):
        _asa_planos(m, E, ini=lambda mm, cc, c=c, meia=meia, rot=rot: mm.caixa(cc, c, meia, rot=rot, op=TEMP_INICIO))
    # placas de blindagem em relevo sobre a asa (e vincos)
    m.entrar((0.75, ASA_Y, 0), rot_euler(z=DIEDRO))
    for (pts, h) in (([(0.12, -0.08), (0.95, 0.52), (0.95, 1.55), (0.12, 1.75)], 0.072),
                     ([(1.02, 0.58), (1.45, 0.88), (1.45, 1.5), (1.02, 1.56)], 0.066)):
        m.prisma(C, pts, 0.0, h, kb=0.012, cortes=[((0.016, 1, 0), (0, h, 0))])
    m.sulco(C, (0.2, 0.065, 0.95), (1.4, 0.06, 0.95), (0, 1, 0), 0.018, 0.02)
    m.sulco(C, (0.6, 0.07, 0.2), (0.6, 0.07, 1.6), (0, 1, 0), 0.018, 0.02)
    m.grelha(C, (0.55, 0.075, 1.35), (1, 0, 0), (0, 0, 1), 5, 0.06, 0.32, 0.022, 0.02)
    # trilhos dos atuadores do flap (carenagens sob a asa)
    for xs in (0.45, 1.0, 1.6):
        z_te = 2.28 + (xs + 0.75 - 0.75) * ((1.86 - 2.28) / 2.09)
        m.caixa(E, (xs, -0.06, z_te - 0.12), (0.035, 0.04, 0.3), arred=0.03)
    # pilone e míssil sob a asa
    m.caixa(E, (1.15, -0.1, 0.75), (0.03, 0.07, 0.45), arred=0.02)
    m.cone(C, (1.15, -0.22, -0.15), (1.15, -0.22, 1.25), 0.062, 0.062)
    m.cone(A, (1.15, -0.22, -0.15), (1.15, -0.22, -0.42), 0.06, 0.012)
    m.cilindro(E, (1.15, -0.22, -0.12), 0.012, 0.066, arred=0.004, rot=rot_euler(x=90))
    for i in range(4):
        a = math.radians(45 + i * 90)
        d = np.array([math.cos(a), math.sin(a), 0])
        m.regua(E, np.array([1.15, -0.22, 1.0]) + d * 0.06, np.array([1.15, -0.22, 1.25]) + d * 0.06, (0, 0, -1),
                0.02, 0.1, arred=0.006)
        m.regua(E, np.array([1.15, -0.22, 0.05]) + d * 0.06, np.array([1.15, -0.22, 0.2]) + d * 0.06, (0, 0, -1),
                0.014, 0.06, arred=0.005)
    m.sair()
    # ---------------- casulo da ponta com canhão de pulso
    px, py = 2.8, -0.24
    m.caixa(C, (px, py, 1.25), (0.1, 0.1, 0.85), arred=0.07, op=TEMP_INICIO)
    m.plano(C, unit((0, 1, 0.12)), (0, py + 0.1, 0.62), k=0.03, op=TEMP_INTERSECTAR)
    m.plano(C, unit((1, 0.6, 0)), (px + 0.07, py + 0.08, 0), k=0.03, op=TEMP_INTERSECTAR)
    m.plano(C, (0, 0, 1), (0, 0, 2.08), k=0.04, op=TEMP_INTERSECTAR)
    m.gravar(C, 0.03)
    m.sulco(C, (px - 0.2, py + 0.2, 1.4), (px + 0.2, py - 0.2, 1.4), (0, 0, 1), 0.018, 0.04)
    # anéis escuros e cano
    m.cilindro(E, (px, py - 0.03, 0.45), 0.05, 0.09, arred=0.02, rot=rot_euler(x=90))
    m.cone(E, (px, py - 0.03, 0.45), (px, py - 0.03, -0.55), 0.075, 0.06)
    for i in range(6):
        m.toro(M, (px, py - 0.03, 0.25 - i * 0.12), 0.07, 0.014, rot=rot_euler(x=90))
    m.cilindro(M, (px, py - 0.03, -0.75), 0.25, 0.042, arred=0.01, rot=rot_euler(x=90))
    # freio de boca com fendas
    m.cilindro(E, (px, py - 0.03, -1.0), 0.07, 0.062, arred=0.015, rot=rot_euler(x=90))
    m.cilindro(E, (px, py - 0.03, -1.0), 0.2, 0.034, rot=rot_euler(x=90), op=SUBTRAIR)
    for s in (-1, 1):
        m.caixa(E, (px + s * 0.06, py - 0.03, -1.0), (0.03, 0.02, 0.035), arred=0.006, op=SUBTRAIR)
    m.cilindro("luz_canhao", (px, py - 0.03, -0.94), 0.025, 0.036, rot=rot_euler(x=90))
    # luzes de navegação e estroboscópica
    m.elipsoide("luz_nav", (px + 0.075, py + 0.03, 0.78), (0.035, 0.035, 0.08))
    m.caixa("luz_branca", (px, py + 0.02, 2.085), (0.03, 0.03, 0.012), arred=0.01)
    # aleta inferior da ponta
    m.prisma(A, [(0.0, 1.45), (0.0, 2.05), (0.24, 2.12), (0.24, 1.86)], -0.016, 0.016,
             rot=rot_euler(z=-75), c=(px + 0.02, py - 0.06, 0), kb=0.012, k=0.02)
    return Peca("asa_d", m, (0.55, -0.55, -1.25), (3.05, 0.2, 2.45), 0.0085,
                {"casco": 14000, "escuro": 4500, "acento": 1600, "metal": 2000, "luz_nav": 120, "luz_branca": 80,
                 "luz_canhao": 80}, espelho="asa_e", suav=1, angulo=33)


# --- bocal do motor (direito; o esquerdo é o espelho) ------------------------
def nave_bocal():
    m = Duro(["metal", "escuro", "luz_motor"])
    M, E = "metal", "escuro"
    mx, my = MOTOR_X, MOTOR_Y
    eixo = rot_euler(x=90)       # cilindros ao longo de Z
    # colar de transição com parafusos
    m.cilindro(E, (mx, my, BOCAL_Z - 0.02), 0.07, 0.325, arred=0.025, rot=eixo)
    for i in range(16):
        a = 2 * math.pi * (i + 0.5) / 16
        m.cilindro(M, (mx + math.cos(a) * 0.3, my + math.sin(a) * 0.3, BOCAL_Z + 0.055), 0.012, 0.014,
                   arred=0.006, rot=eixo)
    # pétalas sobrepostas (escamas de duas camadas) formando o cone convergente
    n = 16
    z0, z1 = BOCAL_Z + 0.04, SAIDA_Z
    for i in range(n):
        for camada in range(2):
            a = 2 * math.pi * (i + 0.5 * camada) / n
            r0 = 0.305 - camada * 0.016
            r1 = 0.268 - camada * 0.016
            d0 = np.array([math.cos(a), math.sin(a), 0])
            pa = np.array([mx, my, z0]) + d0 * r0
            pb = np.array([mx, my, z1]) + d0 * r1
            larg = 0.125 if camada == 0 else 0.11
            m.regua(M if camada == 0 else E, pa, pb, d0, larg, 0.022, arred=0.008)
    # forro interno com nervuras (anéis)
    m.cilindro(E, (mx, my, BOCAL_Z + 0.2), 0.22, 0.262, op=TEMP_INICIO, rot=eixo)
    m.cilindro(E, (mx, my, BOCAL_Z + 0.26), 0.3, 0.236, op=TEMP_SUBTRAIR, rot=eixo)
    m.gravar(E)
    for zz in (BOCAL_Z + 0.08, BOCAL_Z + 0.16, BOCAL_Z + 0.24):
        m.toro(M, (mx, my, zz), 0.238, 0.011, rot=eixo)
    # corpo central (cone) e palhetas do estator
    m.cone(M, (mx, my, BOCAL_Z - 0.05), (mx, my, BOCAL_Z + 0.24), 0.105, 0.025)
    m.esfera(M, (mx, my, BOCAL_Z - 0.05), 0.105)
    for i in range(10):
        a = 2 * math.pi * i / 10
        d = np.array([math.cos(a), math.sin(a), 0])
        R = base(d, np.cross((0, 0, 1), d))
        m.caixa(E, np.array([mx, my, BOCAL_Z + 0.03]) + d * 0.17, (0.08, 0.008, 0.035), arred=0.004,
                rot=R @ rot_euler(y=18))
    # face quente da turbina (brilho)
    m.cilindro("luz_motor", (mx, my, BOCAL_Z - 0.04), 0.02, 0.245, rot=eixo)
    m.toro("luz_motor", (mx, my, BOCAL_Z + 0.02), 0.13, 0.012, rot=eixo)
    return Peca("bocal_d", m, (mx - 0.37, my - 0.37, BOCAL_Z - 0.2), (mx + 0.37, my + 0.37, SAIDA_Z + 0.06), 0.0055,
                {"metal": 5600, "escuro": 3400, "luz_motor": 400}, espelho="bocal_e", suav=1, angulo=35, h_conv=0.012)


# --- deriva (estabilizador vertical inclinado) --------------------------------
def nave_deriva():
    m = Duro(["casco", "escuro", "acento", "luz_branca"])
    C, E, A = "casco", "escuro", "acento"
    R = rot_euler(z=70)          # eixo X local = altura da deriva (inclinada 20° para fora)
    c = (MOTOR_X + 0.06, MOTOR_Y + 0.22, 0)
    pts = [(0.0, 1.3), (0.88, 2.02), (0.88, 2.4), (0.0, 2.62)]
    corte_esp = [((-0.018, 1, 0), (0, 0.032, 0)), ((-0.018, -1, 0), (0, -0.032, 0)),
                 (unit((0.633, 2.8, -0.774)), (0, 0, 1.3)), (unit((0.633, -2.8, -0.774)), (0, 0, 1.3))]
    leme = [((0.0, 0, 1), (0, 0, 2.12), 0.0)]
    # parte fixa branca, ponta laranja, leme escuro
    def corpo(campo, cortes, sub=()):
        m.entrar(c, R)
        m.caixa(campo, (0.45, 0, 1.95), (0.55, 0.1, 0.75), op=TEMP_INICIO)
        n = len(pts)
        for i in range(n):
            a, b = np.array(pts[i]), np.array(pts[(i + 1) % n])
            d = b - a
            nn = np.array([d[1], 0.0, -d[0]])
            m.plano(campo, nn, (a[0], 0, a[1]), k=0.02, op=TEMP_INTERSECTAR)
        for (nn, q) in corte_esp:
            m.plano(campo, nn, q, k=0.015, op=TEMP_INTERSECTAR)
        for (nn, q, kk) in cortes:
            m.plano(campo, nn, q, k=kk, op=TEMP_INTERSECTAR)
        for (cc, meia) in sub:
            m.caixa(campo, cc, meia, arred=0.005, op=TEMP_SUBTRAIR)
        m.sair()
        m.gravar(campo)
    corpo(C, [((1, 0, 0), (0.7, 0, 0), 0.0)], sub=[((0.36, 0, 2.5), (0.3, 0.2, 0.38))])
    corpo(A, [((-1, 0, 0), (0.715, 0, 0), 0.0)])
    corpo(E, [((1, 0, 0), (0.7, 0, 0), 0.0), ((0, 0, -1), (0, 0, 2.135), 0.0), ((-1, 0, 0), (0.07, 0, 0), 0.0),
              ((1, 0, 0), (0.65, 0, 0), 0.0)])
    m.entrar(c, R)
    m.sulco(C, (0.1, 0.035, 1.5), (0.62, 0.035, 1.9), (0, 1, 0), 0.016, 0.018)
    m.sulco(C, (0.1, -0.035, 1.5), (0.62, -0.035, 1.9), (0, -1, 0), 0.016, 0.018)
    m.caixa("luz_branca", (0.905, 0, 2.3), (0.012, 0.014, 0.05), arred=0.008)
    # raiz: carenagem que assenta na nacele
    m.caixa(E, (0.0, 0, 1.95), (0.05, 0.055, 0.68), arred=0.03)
    m.sair()
    return Peca("deriva_d", m, (0.3, 0.0, 1.15), (1.65, 1.15, 2.75), 0.0062,
                {"casco": 2600, "escuro": 1500, "acento": 600, "luz_branca": 50}, espelho="deriva_e",
                suav=1, angulo=33, h_conv=0.015)


# =============================================================================
#  CAÇA DA LEGIÃO — interceptador inimigo (dardo carmesim, asas em anedro,
#  derivas nas pontas, viseira em V acesa e canhões sob as asas)
# =============================================================================
def caca_corpo():
    m = Duro(["casco", "escuro", "metal", "luz", "luz_motor"])
    C, E, M = "casco", "escuro", "metal"
    # fuselagem em dardo (seção de losango achatado)
    m.caixa(C, (0, 0, -0.15), (0.62, 0.42, 2.45), op=TEMP_INICIO)
    for s in (-1, 1):
        m.plano(C, unit((s, 0.95, -0.2)), (s * 0.55, 0.0, 0.3), k=0.04, op=TEMP_INTERSECTAR)
        m.plano(C, unit((s, -1.4, -0.2)), (s * 0.55, 0.0, 0.3), k=0.04, op=TEMP_INTERSECTAR)
    m.plano(C, unit((0, 1, -0.11)), (0, 0.36, -0.2), k=0.05, op=TEMP_INTERSECTAR)
    m.plano(C, unit((0, -1, -0.09)), (0, -0.3, 0.0), k=0.05, op=TEMP_INTERSECTAR)
    m.plano(C, (0, 0, 1), (0, 0, 2.12), k=0.05, op=TEMP_INTERSECTAR)
    m.gravar(C)
    # placa escura sobre o dorso e lâmina dorsal
    m.caixa(E, (0, 0.33, 0.9), (0.2, 0.1, 0.95), arred=0.04, rot=rot_euler(x=-6))
    m.prisma(C, [(-0.05, 0.25), (0.36, 1.15), (0.36, 1.62), (-0.05, 1.95)], -0.026, 0.026,
             rot=rot_euler(z=90), c=(0, 0.36, 0), kb=0.016, k=0.02)
    # sulcos
    for zc in (-1.6, -0.35, 0.55):
        m.sulco(C, (-0.7, 0.45, zc), (0.7, 0.45, zc + 0.15), (0, 1, 0), 0.02, 0.035)
    m.cone(M, (0, -0.02, -2.25), (0, -0.02, -2.75), 0.035, 0.012)
    ini = m.tamanho()
    # viseira em V (duas fendas acesas nas faces superiores do nariz)
    nf = unit((1, 0.95, -0.2))
    R = base((0, 0.15, 1), nf)
    for (zc, L) in ((-0.95, 0.42),):
        c = np.array([0.16, 0.13, zc])
        m.caixa(C, c, (L, 0.07, 0.055), arred=0.02, rot=R @ rot_euler(y=-12), op=SUBTRAIR)
        m.caixa("luz", c - nf * 0.03, (L - 0.02, 0.05, 0.042), arred=0.02, rot=R @ rot_euler(y=-12))
    # nacele e bocal do motor
    m.caixa(C, (0.5, -0.02, 1.35), (0.3, 0.26, 0.9), arred=0.1, op=TEMP_INICIO)
    m.plano(C, unit((1, 1, 0)), (0.72, 0.17, 0), k=0.04, op=TEMP_INTERSECTAR)
    m.gravar(C, 0.05)
    eixo = rot_euler(x=90)
    m.cilindro(E, (0.5, -0.02, 2.2), 0.1, 0.27, arred=0.03, rot=eixo)
    m.cilindro(E, (0.5, -0.02, 2.31), 0.06, 0.2, rot=eixo, op=SUBTRAIR)
    for i in range(10):
        a = 2 * math.pi * i / 10
        d = np.array([math.cos(a), math.sin(a), 0])
        m.regua(M, np.array([0.5, -0.02, 2.16]) + d * 0.255, np.array([0.5, -0.02, 2.33]) + d * 0.235, d, 0.07, 0.02, arred=0.006)
    m.cilindro("luz_motor", (0.5, -0.02, 2.24), 0.02, 0.21, rot=eixo)
    # entradas de ar laterais
    m.caixa(C, (0.58, -0.02, 0.2), (0.1, 0.15, 0.3), arred=0.03, op=SUBTRAIR)
    m.caixa(E, (0.55, -0.02, 0.32), (0.08, 0.13, 0.12), arred=0.03)
    m.espelhar(ini)
    return Peca("corpo", m, (-0.95, -0.6, -2.85), (0.95, 0.85, 2.45), 0.0115,
                {"casco": 9000, "escuro": 3200, "metal": 1600, "luz": 300, "luz_motor": 300}, suav=1, angulo=33)


def caca_asa():
    m = Duro(["casco", "escuro", "metal", "luz"])
    C, E, M = "casco", "escuro", "metal"
    m.entrar((0.35, -0.05, 0), rot_euler(z=-7))
    pts = [(0.0, -0.55), (2.25, 1.05), (2.42, 1.75), (0.0, 2.0)]
    m.prisma(C, pts, -0.045, 0.05, kb=0.02, op_gravar=False,
             cortes=[(unit((0.02, 1, 0)), (0, 0.05, 0)), (unit((0.015, -1, 0)), (0, -0.045, 0)),
                     (unit((0.58, 3.0, -0.81)), (0.0, 0.0, -0.55))])
    for (x, z) in ((0.85, 2.02), (1.65, 1.84)):
        m.caixa(C, (x, 0, z), (0.14, 0.2, 0.14), rot=rot_euler(y=45), op=TEMP_SUBTRAIR)
    m.gravar(C)
    # painel escuro interno em relevo e filete aceso ao longo do bordo de ataque
    m.prisma(E, [(0.05, 0.15), (1.25, 0.95), (1.25, 1.72), (0.05, 1.88)], 0.0, 0.07, kb=0.014,
             cortes=[(unit((0.02, 1, 0)), (0, 0.07, 0))])
    m.regua("luz", (0.25, 0.048, -0.27), (1.95, 0.025, 0.95), (0, 1, 0), 0.035, 0.03, arred=0.01)
    # deriva da ponta (inclinada para dentro), com luz no topo
    m.prisma(C, [(-0.5, 1.0), (1.05, 1.3), (1.05, 1.66), (-0.5, 1.95)], -0.032, 0.032,
             rot=rot_euler(z=98), c=(2.3, 0.0, 0), kb=0.016, k=0.02)
    m.entrar((2.3, 0.0, 0), rot_euler(z=98))
    m.prisma(E, [(0.55, 1.2), (1.07, 1.31), (1.07, 1.67), (0.55, 1.78)], -0.038, 0.038, kb=0.012)
    m.esfera("luz", (1.08, 0.0, 1.36), 0.05)
    m.esfera("luz", (-0.52, 0.0, 1.06), 0.045)
    m.sair()
    m.sair()
    # casulo do canhão sob a asa
    m.caixa(C, (1.25, -0.27, 0.25), (0.13, 0.12, 0.72), arred=0.06, op=TEMP_INICIO)
    m.plano(C, unit((0, 0.35, -1)), (0, -0.27, -0.42), k=0.03, op=TEMP_INTERSECTAR)
    m.gravar(C, 0.03)
    m.cone(E, (1.25, -0.29, -0.4), (1.25, -0.29, -1.75), 0.07, 0.055)
    for i in range(4):
        m.cilindro(M, (1.25, -0.29, -0.62 - i * 0.14), 0.025, 0.085, arred=0.01, rot=rot_euler(x=90))
    m.cilindro(E, (1.25, -0.29, -1.82), 0.08, 0.085, arred=0.02, rot=rot_euler(x=90))
    m.cilindro(E, (1.25, -0.29, -1.9), 0.06, 0.05, rot=rot_euler(x=90), op=SUBTRAIR)
    m.cilindro("luz", (1.25, -0.29, -1.86), 0.02, 0.052, rot=rot_euler(x=90))
    return Peca("asa_d", m, (0.3, -0.75, -2.05), (3.0, 1.2, 2.3), 0.012,
                {"casco": 6500, "escuro": 2600, "metal": 600, "luz": 300}, espelho="asa_e", suav=1, angulo=33)


# =============================================================================
#  DRONE — núcleo blindado com olho vermelho e anel-rotor de três braços
# =============================================================================
def _anel_n(m, campo, c, n, r_ext, r_int, meia, ch=0.0, rot=None, fase=0.0):
    """Anel facetado: prisma de n lados com furo cilíndrico (no lugar de toro)."""
    m.prisma_n(campo, c, n, r_ext, meia, ch=ch, rot=rot, fase=fase, op_gravar=False)
    m.entrar(c, rot)
    m.cilindro(campo, (0, 0, 0), meia + 0.1, r_int, op=TEMP_SUBTRAIR)
    m.sair()
    m.gravar(campo)


def drone_corpo():
    m = Duro(["casco", "escuro", "metal", "luz"])
    C, E, M = "casco", "escuro", "metal"
    eixo = rot_euler(x=90)
    f8 = math.pi / 8
    # casco octogonal facetado (eixo Z), tampas em ponta de diamante
    m.prisma_n(C, (0, 0, 0), 8, 0.66, 0.62, ch=0.26, rot=eixo, fase=f8)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        m.sulco(C, d * 0.68 + np.array([0, 0, -0.42]), d * 0.68 + np.array([0, 0, 0.42]), d, 0.018, 0.02)
        m.parafusos(M, [d * 0.665 + np.array([0, 0, z]) for z in (-0.3, 0.3)], r=0.016, h=0.01, normal=tuple(d))
    # cinta do rolamento do rotor
    _anel_n(m, E, (0, 0, 0), 16, 0.76, 0.5, 0.11, ch=0.02, rot=eixo)
    for z in (-0.13, 0.13):
        _anel_n(m, M, (0, 0, z), 16, 0.745, 0.5, 0.018, rot=eixo)
    # olho: soquete, íris em lâminas, lente vermelha e sobrancelha blindada
    m.cilindro(C, (0, 0, -0.68), 0.16, 0.4, rot=eixo, op=SUBTRAIR)
    _anel_n(m, E, (0, 0, -0.6), 8, 0.42, 0.29, 0.12, ch=0.03, rot=eixo, fase=f8)
    _anel_n(m, M, (0, 0, -0.71), 8, 0.33, 0.27, 0.02, rot=eixo, fase=f8)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        m.regua(E, np.array([0, 0, -0.62]) + d * 0.18, np.array([0, 0, -0.62]) + d * 0.29, (0, 0, -1), 0.06, 0.025,
                arred=0.004)
    m.prisma_n("luz", (0, 0, -0.56), 6, 0.2, 0.06, ch=0.03, rot=eixo)
    m.bloco(C, (0, 0.44, -0.58), (0.36, 0.06, 0.13), ch=0.03, rot=rot_euler(x=-30))
    # traseira: grelha e antena
    m.prisma_n(E, (0, 0, 0.66), 8, 0.3, 0.08, ch=0.02, rot=eixo, fase=f8)
    m.grelha(E, (0, 0, 0.75), (1, 0, 0), (0, 1, 0), 5, 0.09, 0.4, 0.035, 0.03)
    m.haste(M, (0.2, 0.55, 0.3), (0.32, 1.0, 0.55), 0.018)
    m.octaedro("luz", (0.32, 1.02, 0.55), 0.04)
    return Peca("corpo", m, (-0.95, -0.95, -0.95), (0.95, 1.1, 0.95), 0.008,
                {"casco": 7000, "escuro": 4500, "metal": 1800, "luz": 200}, suav=0, angulo=32, h_conv=0.015)


def drone_rotor():
    m = Duro(["casco", "escuro", "metal", "luz_motor"])
    C, E, M = "casco", "escuro", "metal"
    eixo = rot_euler(x=90)
    # aro externo segmentado (24 faces) com janelas
    m.prisma_n(C, (0, 0, 0), 24, 1.44, 0.1, ch=0.03, rot=eixo, op_gravar=False)
    m.entrar((0, 0, 0), eixo)
    m.cilindro(C, (0, 0, 0), 0.2, 1.27, op=TEMP_SUBTRAIR)
    m.sair()
    for i in range(6):
        a = 2 * math.pi * (i + 0.5) / 6
        d = np.array([math.cos(a), math.sin(a), 0])
        m.caixa(C, d * 1.35, (0.15, 0.018, 0.2), rot=base(d, (0, 0, 1)) @ rot_euler(x=90), op=TEMP_SUBTRAIR)
    m.gravar(C)
    _anel_n(m, E, (0, 0, 0), 24, 1.4, 1.31, 0.05, rot=eixo)
    _anel_n(m, E, (0, 0, 0), 16, 0.84, 0.76, 0.07, ch=0.015, rot=eixo)
    # três braços com bocal aceso na ponta
    for i in range(3):
        a = 2 * math.pi * i / 3 + math.pi / 2
        d = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-d[1], d[0], 0])
        R = base(d, (0, 0, 1))
        m.bloco(C, d * 1.05, (0.3, 0.07, 0.075), ch=0.025, rot=R, cortes=[(unit(t + np.array([0, 0, -1.4])), t * 0.03)])
        m.sulco(C, d * 0.85 + np.array([0, 0, -0.08]), d * 1.25 + np.array([0, 0, -0.08]), (0, 0, -1), 0.018, 0.02)
        p = d * 1.5
        m.prisma_n(E, p, 8, 0.15, 0.13, ch=0.03, rot=eixo, fase=math.pi / 8)
        m.cilindro(E, p + np.array([0, 0, -0.14]), 0.04, 0.1, rot=eixo, op=SUBTRAIR)
        m.cilindro(E, p + np.array([0, 0, 0.14]), 0.04, 0.1, rot=eixo, op=SUBTRAIR)
        _anel_n(m, M, p, 8, 0.17, 0.14, 0.02, rot=eixo, fase=math.pi / 8)
        m.prisma_n("luz_motor", p, 8, 0.1, 0.11, rot=eixo, fase=math.pi / 8)
        m.prisma(E, [(0.0, -0.06), (0.22, 0.02), (0.22, 0.1), (0.0, 0.1)], -0.016, 0.016,
                 rot=base(d, t), c=p + d * 0.12, kb=0.006)
    return Peca("rotor", m, (-1.8, -1.8, -0.3), (1.8, 1.8, 0.3), 0.008,
                {"casco": 6000, "escuro": 4000, "metal": 1000, "luz_motor": 300}, suav=0, angulo=32, h_conv=0.015)


# =============================================================================
#  MINA — esfera blindada em gomos, cinta equatorial e 13 detonadores de
#  contato com ponta acesa; lâmpada frontal que pisca
# =============================================================================
def mina_corpo():
    """Mina: poliedro de placas (cubo de quinas e vértices truncados) com
    espinhos-detonador em losango, cinta e lâmpada que pisca na frente."""
    m = Duro(["casco", "escuro", "metal", "luz", "luz_pisca"])
    C, E, M = "casco", "escuro", "metal"
    cantos = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                cantos.append((unit((sx, sy, sz)), unit((sx, sy, sz)) * 1.22))
    m.bloco(C, (0, 0, 0), (0.95, 0.95, 0.95), ch=0.42, cortes=cantos)
    # sulcos nas arestas das placas e rebites
    for e in range(3):
        for sa in (-1, 1):
            n = np.zeros(3)
            n[e] = 1.0
            for sb in (-1, 1):
                u = np.zeros(3)
                u[(e + 1) % 3] = sa
                w = np.zeros(3)
                w[(e + 2) % 3] = sb
                m.sulco(C, n * 0.0 + u * 0.95 + w * 0.5, u * 0.95 - w * 0.5 + w * 0.0, unit(u), 0.02, 0.02)
    for d in [np.array(v, float) for v in [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1)]]:
        u = np.cross(d, (0.1, 0.2, 0.97))
        u = unit(u)
        w = np.cross(d, u)
        m.parafusos(M, [d * 0.955 + u * a + w * b for a in (-0.38, 0.38) for b in (-0.38, 0.38)], r=0.03, h=0.012,
                    normal=tuple(d))
    # cinta equatorial (16 faces)
    _anel_n(m, E, (0, 0, 0), 16, 1.1, 0.9, 0.11, ch=0.03)
    for y in (-0.12, 0.12):
        _anel_n(m, M, (0, y, 0), 16, 1.08, 0.9, 0.015)
    dirs = [np.array(v, float) for v in [(0, 1, 0), (0, -1, 0), (1, 0, 0), (-1, 0, 0), (0, 0, 1)]]
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                dirs.append(unit((sx, sy, sz)))
    for d in dirs:
        R = sdf.base_y(d, (0.3, 0.2, 0.9) if abs(d[2]) < 0.9 else (1, 0, 0))
        b0 = 0.93 if max(abs(d)) > 0.99 else 1.2
        m.prisma_n(E, d * (b0 + 0.04), 6, 0.17, 0.07, ch=0.03, rot=R)
        _anel_n(m, M, d * (b0 + 0.12), 6, 0.15, 0.1, 0.02, rot=R)
        u = np.cross(d, (0.3, 0.2, 0.9) if abs(d[2]) < 0.9 else (1, 0, 0))
        m.lamina(C, d * (b0 + 0.08), d * (b0 + 0.46), 0.12, 0.12, u)
        m.octaedro("luz", d * (b0 + 0.5), 0.055)
    # lâmpada frontal (pisca) com grade
    eixo = rot_euler(x=90)
    m.prisma_n(E, (0, 0, -0.98), 8, 0.27, 0.1, ch=0.03, rot=eixo, fase=math.pi / 8)
    m.cilindro(E, (0, 0, -1.08), 0.04, 0.2, rot=eixo, op=SUBTRAIR)
    m.prisma_n("luz_pisca", (0, 0, -1.0), 8, 0.19, 0.07, ch=0.03, rot=eixo, fase=math.pi / 8)
    for s in (-1, 1):
        m.caixa(M, (0.08 * s, 0, -1.1), (0.012, 0.2, 0.015))
    m.caixa(M, (0, 0, -1.1), (0.2, 0.012, 0.015))
    return Peca("corpo", m, (-1.7, -1.7, -1.7), (1.7, 1.7, 1.7), 0.0105,
                {"casco": 8000, "escuro": 6000, "metal": 3500, "luz": 400, "luz_pisca": 150}, suav=0, angulo=32,
                h_conv=0.02)


# =============================================================================
#  ROBÔ — andador bípede de combate (pivôs: quadril, coxas, canelas, torso)
# =============================================================================
ROBO_QUADRIL = (0.0, 4.3, 0.0)
ROBO_COXA = (1.25, 4.3, 0.0)
ROBO_JOELHO = (1.25, 2.1, -0.45)
ROBO_TORSO = (0.0, 5.2, 0.0)


def robo_quadril():
    m = Duro(["casco", "escuro", "metal", "acento"])
    C, E, M, A = "casco", "escuro", "metal", "acento"
    y0 = ROBO_QUADRIL[1]
    m.caixa(E, (0, y0, 0), (0.95, 0.36, 0.62), arred=0.08)
    # placa frontal (proteção) e traseira
    m.caixa(C, (0, y0 - 0.1, -0.62), (0.5, 0.45, 0.1), arred=0.04, op=TEMP_INICIO)
    m.plano(C, unit((0, -1, -0.5)), (0, y0 - 0.4, -0.66), k=0.03, op=TEMP_INTERSECTAR)
    for s in (-1, 1):
        m.plano(C, unit((s, -0.5, 0)), (s * 0.38, y0 - 0.45, 0), k=0.03, op=TEMP_INTERSECTAR)
    m.gravar(C)
    m.caixa(A, (0, y0 + 0.12, -0.725), (0.28, 0.05, 0.02), arred=0.01)
    m.caixa(C, (0, y0, 0.6), (0.7, 0.3, 0.1), arred=0.04)
    # atuadores do quadril (eixo X)
    for s in (-1, 1):
        m.cilindro(E, (s * 0.95, y0, 0), 0.2, 0.44, arred=0.05, rot=rot_euler(z=90))
        m.toro(M, (s * 1.0, y0, 0), 0.42, 0.025, rot=rot_euler(z=90))
    # anel giratório da cintura (o torso gira por cima)
    m.cilindro(E, (0, y0 + 0.6, 0), 0.25, 0.72, arred=0.05)
    m.toro(M, (0, y0 + 0.8, 0), 0.7, 0.04)
    for i in range(12):
        a = 2 * math.pi * i / 12
        m.caixa(M, (math.cos(a) * 0.73, y0 + 0.55, math.sin(a) * 0.73), (0.03, 0.1, 0.05), arred=0.01,
                rot=rot_euler(y=-math.degrees(a)))
    # mangueiras hidráulicas
    for s in (-1, 1):
        m.tubo(M, [(s * 0.55, y0 + 0.3, 0.55), (s * 0.85, y0 + 0.1, 0.65), (s * 1.0, y0 - 0.25, 0.4)], [0.04, 0.04, 0.04], k=0.0)
    return Peca("quadril", m, (-1.45, y0 - 0.7, -1.0), (1.45, y0 + 1.0, 1.0), 0.012,
                {"casco": 2200, "escuro": 2500, "metal": 1500, "acento": 200}, suav=1, angulo=34, h_conv=0.025)


def robo_coxa():
    """Coxa direita no referencial do pivô do quadril (a esquerda é o espelho)."""
    m = Duro(["casco", "escuro", "metal", "acento"])
    C, E, M, A = "casco", "escuro", "metal", "acento"
    R = rot_euler(x=-12)
    # articulação
    m.cilindro(E, (0, 0, 0), 0.3, 0.38, arred=0.06, rot=rot_euler(z=90))
    m.cilindro(M, (0, 0, 0), 0.36, 0.16, arred=0.03, rot=rot_euler(z=90))
    # estrutura interna e blindagem da coxa
    m.entrar((0, -1.1, -0.22), R)
    m.caixa(E, (0, 0, 0.05), (0.3, 1.0, 0.38), arred=0.06)
    m.caixa(C, (0, 0.05, -0.12), (0.42, 0.95, 0.36), arred=0.05, op=TEMP_INICIO)
    for s in (-1, 1):
        m.plano(C, unit((s, 0, -0.9)), (s * 0.3, 0, -0.42), k=0.04, op=TEMP_INTERSECTAR)
    m.plano(C, unit((0, -1, -0.35)), (0, -0.85, -0.35), k=0.04, op=TEMP_INTERSECTAR)
    m.plano(C, unit((0, 1, -0.5)), (0, 0.9, -0.3), k=0.04, op=TEMP_INTERSECTAR)
    m.gravar(C)
    m.sulco(C, (-0.5, 0.15, -0.46), (0.5, 0.15, -0.46), (0, 0, -1), 0.02, 0.03)
    m.sulco(C, (-0.5, -0.45, -0.42), (0.5, -0.45, -0.42), (0, 0, -1), 0.02, 0.03)
    # faixa lateral externa (laranja) e parafusos
    m.caixa(A, (0.44, 0.35, -0.12), (0.03, 0.45, 0.22), arred=0.02)
    for y in (-0.7, 0.75):
        m.parafusos(M, [(0.43, y, -0.25), (0.43, y, 0.05)], r=0.035, h=0.015, normal=(1, 0, 0))
    m.sair()
    # pistão hidráulico traseiro
    m.cone(E, (0, -0.25, 0.42), (0, -1.15, 0.36), 0.09, 0.09)
    m.cone(M, (0, -1.1, 0.36), (0, -1.85, 0.18), 0.05, 0.05)
    return Peca("coxa_d", m, (-0.65, -2.6, -1.0), (0.65, 0.55, 0.75), 0.011,
                {"casco": 2400, "escuro": 1500, "metal": 800, "acento": 200}, origem=ROBO_COXA, espelho="coxa_e",
                suav=1, angulo=34, h_conv=0.025)


def robo_canela():
    """Canela + pé direito no referencial do joelho (a esquerda é o espelho)."""
    m = Duro(["casco", "escuro", "metal", "acento"])
    C, E, M, A = "casco", "escuro", "metal", "acento"
    m.cilindro(E, (0, 0, 0), 0.32, 0.34, arred=0.06, rot=rot_euler(z=90))
    m.cilindro(M, (0, 0, 0), 0.38, 0.14, arred=0.03, rot=rot_euler(z=90))
    # joelheira
    m.caixa(C, (0, 0.05, -0.3), (0.36, 0.34, 0.14), arred=0.05, op=TEMP_INICIO)
    m.plano(C, unit((0, 1, -0.8)), (0, 0.25, -0.35), k=0.03, op=TEMP_INTERSECTAR)
    m.plano(C, unit((0, -1, -0.6)), (0, -0.2, -0.38), k=0.03, op=TEMP_INTERSECTAR)
    m.gravar(C)
    # canela
    m.entrar((0, -1.0, 0.2), rot_euler(x=14))
    m.caixa(E, (0, 0, 0.1), (0.24, 0.95, 0.28), arred=0.05)
    m.caixa(C, (0, 0.05, -0.1), (0.34, 0.85, 0.3), arred=0.05, op=TEMP_INICIO)
    for s in (-1, 1):
        m.plano(C, unit((s, 0, -1.1)), (s * 0.24, 0, -0.36), k=0.03, op=TEMP_INTERSECTAR)
    m.plano(C, unit((0, -1, -0.25)), (0, -0.75, -0.3), k=0.03, op=TEMP_INTERSECTAR)
    m.gravar(C)
    m.sulco(C, (-0.4, -0.2, -0.4), (0.4, -0.2, -0.4), (0, 0, -1), 0.02, 0.03)
    m.grelha(C, (0.0, 0.35, -0.385), (1, 0, 0), (0, 1, 0), 4, 0.08, 0.3, 0.026, 0.025)
    m.caixa(A, (0.355, -0.35, -0.05), (0.025, 0.3, 0.18), arred=0.02)
    m.sair()
    # tornozelo, pistão e pé com três dedos e esporão
    m.cilindro(E, (0, -1.8, 0.25), 0.3, 0.2, arred=0.05, rot=rot_euler(z=90))
    m.cone(M, (0, -0.4, 0.5), (0, -1.6, 0.45), 0.05, 0.05)
    m.caixa(E, (0, -1.97, 0.1), (0.45, 0.13, 0.55), arred=0.05)
    for x in (-0.3, 0.0, 0.3):
        m.caixa(C, (x, -1.98, -0.62), (0.12, 0.12, 0.3), arred=0.04, op=TEMP_INICIO)
        m.plano(C, unit((0, 1, -0.9)), (x, -1.9, -0.75), k=0.03, op=TEMP_INTERSECTAR)
        m.gravar(C)
    m.caixa(C, (0, -1.93, 0.7), (0.18, 0.15, 0.22), arred=0.04, op=TEMP_INICIO)
    m.plano(C, unit((0, 1, 0.9)), (0, -1.85, 0.8), k=0.03, op=TEMP_INTERSECTAR)
    m.gravar(C)
    m.caixa(C, (0, -1.82, 0.0), (0.4, 0.08, 0.42), arred=0.04)
    return Peca("canela_d", m, (-0.6, -2.2, -1.1), (0.6, 0.5, 1.05), 0.011,
                {"casco": 3000, "escuro": 1800, "metal": 500, "acento": 200}, origem=ROBO_JOELHO, espelho="canela_e",
                suav=1, angulo=34, h_conv=0.025)


def robo_torso():
    m = Duro(["casco", "escuro", "metal", "acento", "luz", "luz_pisca"])
    C, E, M, A = "casco", "escuro", "metal", "acento"
    # casco principal com placa frontal inclinada (glacis) e traseira chanfrada
    m.caixa(C, (0, 0.95, 0), (1.45, 0.95, 1.15), arred=0.06, op=TEMP_INICIO)
    m.plano(C, unit((0, 0.55, -1)), (0, 1.2, -1.15), k=0.05, op=TEMP_INTERSECTAR)
    m.plano(C, unit((0, -0.8, -1)), (0, 0.6, -1.15), k=0.05, op=TEMP_INTERSECTAR)
    m.plano(C, unit((0, 0.6, 1)), (0, 1.5, 1.15), k=0.05, op=TEMP_INTERSECTAR)
    for s in (-1, 1):
        m.plano(C, unit((s, 0.7, 0)), (s * 1.45, 1.4, 0), k=0.05, op=TEMP_INTERSECTAR)
        m.plano(C, unit((s, 0, -0.6)), (s * 1.45, 0, -0.8), k=0.05, op=TEMP_INTERSECTAR)
    m.gravar(C)
    # viseira (fenda vermelha) e moldura escura
    m.caixa(C, (0, 1.12, -1.12), (0.75, 0.11, 0.2), arred=0.03, rot=rot_euler(x=-29), op=SUBTRAIR)
    m.caixa(E, (0, 1.12, -1.06), (0.76, 0.12, 0.12), arred=0.03, rot=rot_euler(x=-29))
    m.caixa("luz", (0, 1.12, -1.13), (0.66, 0.065, 0.06), arred=0.02, rot=rot_euler(x=-29))
    # escotilha superior, faixa laranja e sulcos
    m.caixa(E, (0, 1.9, 0.15), (0.55, 0.06, 0.5), arred=0.04)
    m.caixa(A, (0, 1.88, -0.62), (0.8, 0.04, 0.08), arred=0.02, rot=rot_euler(x=-29))
    m.sulco(C, (-1.0, 1.3, -1.3), (1.0, 1.3, -1.3), (0, 0.55, -1), 0.02, 0.03)
    m.sulco(C, (-1.6, 0.35, 0.0), (1.6, 0.35, 0.0), (0, -1, 0), 0.02, 0.03)
    ini = m.tamanho()
    # ombreiras com canhões
    m.caixa(C, (1.85, 1.2, 0), (0.42, 0.72, 0.92), arred=0.06, rot=rot_euler(z=-10), op=TEMP_INICIO)
    m.plano(C, unit((0, 0.4, -1)), (1.85, 1.2, -0.92), k=0.04, op=TEMP_INTERSECTAR)
    m.plano(C, unit((1, 0.8, 0)), (2.1, 1.75, 0), k=0.04, op=TEMP_INTERSECTAR)
    m.gravar(C)
    m.caixa(A, (2.2, 1.45, 0.1), (0.05, 0.12, 0.6), arred=0.02, rot=rot_euler(z=-10))
    m.grelha(C, (2.25, 0.9, 0.2), (0, 0, 1), (0, 1, 0), 4, 0.1, 0.6, 0.03, 0.03)
    eixo = rot_euler(x=90)
    m.cilindro(E, (1.85, 0.9, -0.95), 0.18, 0.3, arred=0.05, rot=eixo)
    m.cone(E, (1.85, 0.9, -1.0), (1.85, 0.9, -2.0), 0.24, 0.2)
    m.grelha(E, (1.85, 1.12, -1.5), (0, 0, 1), (1, 0, 0), 3, 0.09, 0.6, 0.035, 0.05)
    m.cone(M, (1.85, 0.9, -1.9), (1.85, 0.9, -2.75), 0.12, 0.11)
    m.cilindro(E, (1.85, 0.9, -2.82), 0.11, 0.17, arred=0.03, rot=eixo)
    m.cilindro(E, (1.85, 0.9, -2.92), 0.05, 0.08, rot=eixo, op=SUBTRAIR)
    for s in (-1, 1):
        m.caixa(E, (1.85 + 0.13 * s, 0.9, -2.82), (0.06, 0.05, 0.05), arred=0.01, op=SUBTRAIR)
    m.cilindro("luz", (1.85, 0.9, -2.88), 0.03, 0.08, rot=eixo)
    # chaminés de exaustão nas costas
    m.cilindro(E, (0.7, 1.6, 1.0), 0.45, 0.14, arred=0.04, rot=rot_euler(x=-20))
    m.cilindro(E, (0.7, 1.95, 1.13), 0.12, 0.09, rot=rot_euler(x=-20), op=SUBTRAIR)
    m.espelhar(ini)
    # antena (pisca)
    m.cilindro(E, (-0.9, 1.95, 0.6), 0.06, 0.12, arred=0.03)
    m.cone(M, (-0.9, 1.95, 0.6), (-0.9, 3.35, 0.6), 0.035, 0.02)
    m.esfera("luz_pisca", (-0.9, 3.45, 0.6), 0.12)
    # sensor no topo
    m.cilindro(E, (0.65, 1.95, -0.2), 0.08, 0.16, arred=0.03)
    m.esfera("luz", (0.65, 2.05, -0.25), 0.06)
    return Peca("torso", m, (-2.5, -0.35, -3.15), (2.5, 3.65, 1.6), 0.0135,
                {"casco": 7000, "escuro": 3500, "metal": 1300, "acento": 400, "luz": 300, "luz_pisca": 150},
                origem=ROBO_TORSO, suav=1, angulo=34, h_conv=0.025)


# =============================================================================
#  SENTINELA — robô voador de vigilância com olho verde de varredura
# =============================================================================
def sentinela_corpo():
    m = Duro(["casco", "escuro", "metal", "luz", "luz_motor"])
    C, E, M = "casco", "escuro", "metal"
    eixo = rot_euler(x=90)
    f8 = math.pi / 8
    # casco facetado em losango (sem formas infladas)
    cortes = []
    for s in (-1, 1):
        cortes += [(unit((s, 0.9, 0)), (s * 0.85, 0.35, 0)), (unit((s, -0.9, 0)), (s * 0.85, -0.35, 0)),
                   (unit((s, 0, -0.55)), (s * 0.9, 0, -0.6)), (unit((s, 0, 0.6)), (s * 0.9, 0, 0.7))]
    cortes += [(unit((0, 1, -0.8)), (0, 0.45, -0.9)), (unit((0, -1, -0.8)), (0, -0.45, -0.9)),
               (unit((0, 1, 0.6)), (0, 0.45, 1.0))]
    m.bloco(C, (0, 0, 0), (1.1, 0.56, 1.3), ch=0.12, cortes=cortes)
    # placas dorsais em relevo e sulcos
    m.bloco(C, (0, 0.6, 0.2), (0.5, 0.05, 0.55), ch=0.04)
    m.parafusos(M, [(x, 0.655, z) for x in (-0.42, 0.42) for z in (-0.25, 0.2, 0.65)], r=0.018, h=0.01)
    m.sulco(C, (-1.2, 0.3, 0.3), (1.2, 0.3, 0.3), (0, 1, 0), 0.02, 0.03)
    m.grelha(E, (0, 0.62, 0.95), (1, 0, 0), (0, 0, 1), 4, 0.07, 0.5, 0.025, 0.03)
    # cinta escura equatorial
    _anel_n(m, E, (0, 0, -0.1), 16, 1.0, 0.85, 0.09, ch=0.02)
    # olho: soquete escuro, anéis e diafragma, lente verde
    m.cilindro(C, (0, 0.05, -1.2), 0.3, 0.46, rot=eixo, op=SUBTRAIR)
    _anel_n(m, E, (0, 0.05, -1.0), 8, 0.48, 0.36, 0.22, ch=0.04, rot=eixo, fase=f8)
    _anel_n(m, M, (0, 0.05, -1.18), 8, 0.42, 0.36, 0.025, rot=eixo, fase=f8)
    for i in range(7):
        a = 2 * math.pi * i / 7
        d = np.array([math.cos(a), math.sin(a), 0])
        m.regua(E, np.array([0, 0.05, -1.05]) + d * 0.22, np.array([0, 0.05, -1.05]) + d * 0.34, (0, 0, -1), 0.12, 0.03,
                arred=0.004)
    m.prisma_n("luz", (0, 0.05, -0.98), 6, 0.22, 0.06, ch=0.03, rot=eixo)
    m.bloco(C, (0, 0.52, -0.95), (0.55, 0.07, 0.25), ch=0.04, rot=rot_euler(x=-18))
    # antena dorsal
    m.prisma(C, [(-0.05, 0.1), (0.42, 0.6), (0.42, 0.78), (-0.05, 0.85)], -0.025, 0.025,
             rot=rot_euler(z=90), c=(0, 0.55, 0), kb=0.008)
    ini = m.tamanho()
    # asas-lâmina e propulsores nas pontas
    m.entrar((0.85, -0.05, 0.2), rot_euler(z=20))
    m.prisma(C, [(0.0, -0.35), (1.25, 0.05), (1.25, 0.45), (0.0, 0.55)], -0.07, 0.08, kb=0.01,
             cortes=[(unit((0.06, 1, 0)), (0, 0.08, 0)), (unit((0.06, -1, 0)), (0, -0.07, 0))])
    m.prisma(E, [(0.15, -0.15), (0.95, 0.1), (0.95, 0.4), (0.15, 0.45)], 0.0, 0.11, kb=0.008,
             cortes=[(unit((0.06, 1, 0)), (0, 0.1, 0))])
    m.grelha(E, (0.55, 0.11, 0.15), (0, 0, 1), (1, 0, 0), 4, 0.1, 0.35, 0.025, 0.02)
    m.sair()
    px, py, pz = 2.2, -0.3, 0.3
    m.prisma_n(C, (px, py + 0.05, pz), 8, 0.25, 0.42, ch=0.06, fase=f8)
    m.prisma_n(E, (px, py - 0.4, pz), 8, 0.2, 0.12, ch=0.03, fase=f8)
    m.cilindro(E, (px, py - 0.5, pz), 0.08, 0.14, op=SUBTRAIR)
    m.prisma_n("luz_motor", (px, py - 0.43, pz), 8, 0.14, 0.02, fase=f8)
    _anel_n(m, M, (px, py - 0.25, pz), 8, 0.28, 0.2, 0.025, fase=f8)
    m.grelha(C, (px + 0.25, py + 0.1, pz), (0, 0, 1), (0, 1, 0), 3, 0.1, 0.25, 0.026, 0.04)
    m.octaedro("luz", (px, py + 0.5, pz - 0.05), 0.05)
    m.espelhar(ini)
    return Peca("corpo", m, (-2.6, -0.95, -1.45), (2.6, 1.2, 1.45), 0.0105,
                {"casco": 9000, "escuro": 5500, "metal": 1600, "luz": 300, "luz_motor": 120}, suav=0, angulo=32,
                h_conv=0.02)


# =============================================================================
#  TORRETA — antiaérea da Legião (base octogonal com faixa de perigo,
#  coluna giratória e cabeça com canhão duplo)
# =============================================================================
def _octogono(m, campo, y0, y1, r0, r1, k=0.03, op_ini=TEMP_INICIO):
    m.cilindro(campo, (0, (y0 + y1) * 0.5, 0), (y1 - y0) * 0.5 + 0.05, max(r0, r1) + 0.1, op=op_ini)
    incl = (r0 - r1) / (y1 - y0)
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        n = unit((math.cos(a), incl, math.sin(a)))
        m.plano(campo, n, (math.cos(a) * r0, y0, math.sin(a) * r0), k=k, op=TEMP_INTERSECTAR)
    m.plano(campo, (0, 1, 0), (0, y1, 0), k=k, op=TEMP_INTERSECTAR)
    m.plano(campo, (0, -1, 0), (0, y0, 0), k=k, op=TEMP_INTERSECTAR)
    m.gravar(campo)


def torreta_base():
    m = Duro(["casco", "escuro", "metal", "acento"])
    C, E, M, A = "casco", "escuro", "metal", "acento"
    _octogono(m, C, 0.0, 1.15, 1.72, 1.1)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.sulco(C, d * 1.75 + np.array([0, -0.1, 0]), d * 1.05 + np.array([0, 1.25, 0]), d, 0.024, 0.035)
        p = d * 1.62 + np.array([0, 0.12, 0])
        m.parafusos(M, [p + np.array([-d[2], 0, d[0]]) * 0.35, p - np.array([-d[2], 0, d[0]]) * 0.35], r=0.05, h=0.02,
                    normal=tuple(d))
    # escotilha de acesso
    m.caixa(E, (0, 0.55, -1.43), (0.35, 0.28, 0.05), arred=0.03, rot=rot_euler(x=-27))
    # anel de perigo: faixas amarelas e pretas inclinadas
    _octogono(m, E, 1.12, 1.36, 1.32, 1.32, k=0.02)
    m.cilindro(A, (0, 1.24, 0), 0.12, 1.35, op=TEMP_INICIO)
    m.cilindro(A, (0, 1.24, 0), 0.3, 1.2, op=TEMP_SUBTRAIR)
    for i in range(16):
        a = 2 * math.pi * i / 16
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.caixa(A, d * 1.34 + np.array([0, 1.24, 0]), (0.075, 0.4, 0.3),
                rot=base(np.array([-d[2], 0, d[0]]), (0, 1, 0)) @ rot_euler(z=35), op=TEMP_SUBTRAIR)
    m.gravar(A)
    # coluna giratória
    _octogono(m, C, 1.3, 2.55, 0.72, 0.6, k=0.025)
    m.toro(M, (0, 2.55, 0), 0.62, 0.05)
    for i in range(4):
        a = 2 * math.pi * (i + 0.5) / 4
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.tubo(M, [d * 0.62 + np.array([0, 1.4, 0]), d * 0.72 + np.array([0, 1.9, 0]), d * 0.62 + np.array([0, 2.4, 0])],
               [0.035, 0.035, 0.035])
    return Peca("base", m, (-1.9, -0.15, -1.9), (1.9, 2.75, 1.9), 0.012,
                {"casco": 7000, "escuro": 2500, "metal": 3000, "acento": 2500}, suav=1, angulo=34, h_conv=0.025)


def torreta_cabeca():
    m = Duro(["casco", "escuro", "metal", "acento", "luz", "luz_pisca"])
    C, E, M, A = "casco", "escuro", "metal", "acento"
    m.caixa(C, (0, 0.0, 0.15), (1.15, 0.72, 1.3), arred=0.06, op=TEMP_INICIO)
    m.plano(C, unit((0, 1, -0.9)), (0, 0.45, -0.75), k=0.05, op=TEMP_INTERSECTAR)
    m.plano(C, unit((0, -1, -0.7)), (0, -0.4, -0.85), k=0.05, op=TEMP_INTERSECTAR)
    m.plano(C, unit((0, 1, 0.5)), (0, 0.55, 1.0), k=0.05, op=TEMP_INTERSECTAR)
    for s in (-1, 1):
        m.plano(C, unit((s, 0.6, 0)), (s * 1.1, 0.35, 0), k=0.04, op=TEMP_INTERSECTAR)
        m.plano(C, unit((s, 0, -0.45)), (s * 1.15, 0, -0.6), k=0.04, op=TEMP_INTERSECTAR)
    m.gravar(C)
    # viseira vermelha
    m.caixa(C, (0, 0.28, -1.05), (0.55, 0.07, 0.2), arred=0.02, rot=rot_euler(x=-42), op=SUBTRAIR)
    m.caixa("luz", (0, 0.27, -1.02), (0.5, 0.05, 0.14), arred=0.02, rot=rot_euler(x=-42))
    m.sulco(C, (-1.2, 0.5, 0.2), (1.2, 0.5, 0.2), (0, 1, 0), 0.022, 0.03)
    m.sulco(C, (-1.2, 0.45, 0.85), (1.2, 0.45, 0.85), (0, 1, 0), 0.022, 0.03)
    ini = m.tamanho()
    # mantelete, camisas de refrigeração, canos e freios de boca
    eixo = rot_euler(x=90)
    x = 0.55
    m.caixa(E, (x, -0.1, -1.0), (0.27, 0.27, 0.3), arred=0.05)
    m.cilindro(E, (x, -0.1, -1.6), 0.55, 0.2, arred=0.04, rot=eixo)
    m.grelha(E, (x, 0.1, -1.6), (0, 0, 1), (1, 0, 0), 3, 0.08, 0.7, 0.03, 0.05)
    m.cone(M, (x, -0.1, -2.1), (x, -0.1, -3.1), 0.13, 0.12)
    m.cilindro(E, (x, -0.1, -3.2), 0.13, 0.2, arred=0.04, rot=eixo)
    m.cilindro(E, (x, -0.1, -3.32), 0.04, 0.1, rot=eixo, op=SUBTRAIR)
    for s in (-1, 1):
        m.caixa(E, (x + 0.16 * s, -0.1, -3.2), (0.08, 0.06, 0.06), arred=0.01, op=SUBTRAIR)
    # caixas de munição laterais com faixa amarela
    m.caixa(E, (1.12, -0.15, 0.2), (0.15, 0.32, 0.55), arred=0.05)
    m.caixa(A, (1.27, -0.15, 0.2), (0.02, 0.1, 0.45), arred=0.01)
    m.espelhar(ini)
    # antena com luz que pisca e domo de sensor
    m.cilindro(E, (0.7, 0.6, 0.5), 0.08, 0.1, arred=0.03)
    m.cone(M, (0.7, 0.6, 0.5), (0.7, 1.05, 0.5), 0.03, 0.02)
    m.esfera("luz_pisca", (0.7, 1.1, 0.5), 0.1)
    m.cilindro(E, (-0.5, 0.62, 0.45), 0.06, 0.22, arred=0.03)
    m.esfera(M, (-0.5, 0.68, 0.45), 0.16)
    return Peca("cabeca", m, (-1.45, -0.85, -3.45), (1.45, 1.3, 1.5), 0.0115,
                {"casco": 8000, "escuro": 5000, "metal": 1500, "acento": 300, "luz": 200, "luz_pisca": 150},
                origem=(0, 2.8, 0), suav=1, angulo=34, h_conv=0.025)


# =============================================================================
#  SOLDADINHO — robô operário voador com maçarico
# =============================================================================
def soldadinho_corpo():
    """Operário voador da Legião: cabine facetada amarela, faixa de perigo
    embutida, viseira, propulsores hexagonais, braço-maçarico e garra."""
    m = Duro(["casco", "escuro", "metal", "acento", "luz", "luz_motor"])
    C, E, M = "casco", "escuro", "metal"
    eixo = rot_euler(x=90)
    m.bloco(C, (0, 0, 0), (0.82, 0.62, 0.9), ch=0.16,
            cortes=[(unit((0, 1, -0.7)), (0, 0.42, -0.62)), (unit((0, -1, -0.6)), (0, -0.4, -0.7)),
                    (unit((0, 1, 0.5)), (0, 0.5, 0.75))])
    # faixa de perigo EMBUTIDA no teto (rebaixo escuro com barras amarelas)
    m.caixa(C, (0, 0.62, 0.12), (0.5, 0.035, 0.3), op=SUBTRAIR)
    m.caixa(E, (0, 0.595, 0.12), (0.5, 0.012, 0.3))
    for i in range(-3, 4):
        m.caixa(C, (i * 0.16, 0.6, 0.12), (0.045, 0.02, 0.4), rot=rot_euler(y=30), op=TEMP_INICIO)
        m.caixa(C, (0, 0.6, 0.12), (0.49, 0.05, 0.29), op=TEMP_INTERSECTAR)
        m.gravar(C)
    m.sulco(C, (-1, 0.2, 0.35), (1, 0.2, 0.35), (0, 1, 0), 0.02, 0.025)
    m.sulco(C, (-1, -0.3, -0.2), (1, -0.3, -0.2), (0, -1, 0), 0.02, 0.025)
    m.parafusos(M, [(x, 0.625, z) for x in (-0.68, 0.68) for z in (-0.3, 0.2, 0.6)], r=0.016, h=0.008)
    # viseira escura com fenda ciano
    m.bloco(E, (0, 0.18, -0.78), (0.55, 0.2, 0.14), ch=0.05, rot=rot_euler(x=-12))
    m.caixa(E, (0, 0.18, -0.93), (0.42, 0.06, 0.06), op=SUBTRAIR)
    m.caixa("luz", (0, 0.18, -0.9), (0.4, 0.045, 0.03))
    m.bloco(M, (0, 0.43, -0.84), (0.45, 0.025, 0.1), ch=0.01)
    # farol no topo
    m.prisma_n(E, (0.3, 0.66, 0.4), 6, 0.1, 0.05, ch=0.02)
    m.octaedro("luz_motor", (0.3, 0.75, 0.4), 0.07)
    ini = m.tamanho()
    # propulsores laterais hexagonais
    m.prisma_n(E, (1.0, -0.2, 0.4), 6, 0.23, 0.42, ch=0.06, rot=eixo)
    m.bloco(C, (0.86, -0.2, 0.25), (0.08, 0.18, 0.22), ch=0.04)
    _anel_n(m, M, (1.0, -0.2, 0.7), 6, 0.26, 0.17, 0.03, rot=eixo)
    m.cilindro(E, (1.0, -0.2, 0.86), 0.05, 0.16, rot=eixo, op=SUBTRAIR)
    m.prisma_n("luz_motor", (1.0, -0.2, 0.8), 6, 0.15, 0.02, rot=eixo)
    m.grelha(E, (1.0, 0.04, 0.3), (0, 0, 1), (1, 0, 0), 3, 0.06, 0.4, 0.025, 0.03)
    m.espelhar(ini)
    # braço do maçarico (direito): juntas octogonais, vigas e bico escalonado
    ombro = np.array([0.45, -0.55, -0.45])
    cotovelo = np.array([0.58, -0.85, -0.85])
    bico = np.array([0.62, -0.98, -1.25])
    ex = rot_euler(z=90)
    m.prisma_n(E, ombro, 8, 0.15, 0.1, ch=0.03, rot=ex, fase=math.pi / 8)
    m.viga(M, ombro, cotovelo, 0.12, 0.1, ch=0.025)
    m.prisma_n(E, cotovelo, 8, 0.1, 0.09, ch=0.025, rot=ex, fase=math.pi / 8)
    m.viga(E, cotovelo, bico, 0.13, 0.12, ch=0.03)
    db = unit(bico - cotovelo)
    m.prisma_n(M, bico + db * 0.05, 8, 0.06, 0.05, ch=0.015, rot=sdf.base_y(db), fase=math.pi / 8)
    m.prisma_n(E, bico + db * 0.11, 8, 0.04, 0.03, ch=0.01, rot=sdf.base_y(db), fase=math.pi / 8)
    m.cabo(E, [(0.3, -0.5, 0.0), (0.55, -0.75, -0.4), cotovelo + (0.06, 0.06, 0)], 0.025)
    # garra (esquerdo)
    o2 = np.array([-0.45, -0.55, -0.4])
    c2 = np.array([-0.55, -0.82, -0.72])
    m.prisma_n(E, o2, 8, 0.13, 0.09, ch=0.03, rot=ex, fase=math.pi / 8)
    m.viga(M, o2, c2, 0.11, 0.09, ch=0.02)
    m.prisma_n(E, c2, 8, 0.09, 0.08, ch=0.02, rot=ex, fase=math.pi / 8)
    for s in (-1, 1):
        m.lamina(M, c2, c2 + np.array([0.08 * s, -0.08, -0.24]), 0.04, 0.03, (1, 0, 0))
    return Peca("corpo", m, (-1.35, -1.2, -1.45), (1.35, 0.9, 1.15), 0.0085,
                {"casco": 7000, "escuro": 6000, "metal": 2500, "luz": 150, "luz_motor": 200}, suav=0, angulo=32,
                h_conv=0.018)


# =============================================================================
#  CRISTAL — cristal vivo facetado com núcleo aceso e lascas em órbita
# =============================================================================
def _cristal(m, campo, base_p, eixo, raio, comp, ponta_b, semente, n_lados=6):
    """Prisma facetado com pontas piramidais (bipirâmide alongada)."""
    rng = np.random.default_rng(semente)
    e = unit(eixo)
    u = unit(np.cross(e, (0.3, 0.1, 0.95)) if abs(e[2]) < 0.9 else np.cross(e, (1, 0, 0)))
    v = np.cross(e, u)
    base_p = np.array(base_p, float)
    centro = base_p + e * comp * 0.5
    m.esfera(campo, centro, comp * 0.5 + raio, op=TEMP_INICIO)
    fase = rng.uniform(0, 1)
    for i in range(n_lados):
        a = 2 * math.pi * (i + fase) / n_lados
        n = u * math.cos(a) + v * math.sin(a)
        r = raio * rng.uniform(0.88, 1.08)
        m.plano(campo, n, centro + n * r, op=TEMP_INTERSECTAR)
        # pirâmides das pontas
        for (sinal, alt) in ((1, comp * 0.5), (-1, ponta_b)):
            nn = unit(n * 1.0 + e * sinal * rng.uniform(0.45, 0.7) * raio / max(alt, 1e-3) * 2.2)
            m.plano(campo, nn, centro + e * sinal * alt * 0.62 + n * r * 0.55, op=TEMP_INTERSECTAR)
    # cortes extras (faces irregulares)
    for j in range(3):
        n = unit(rng.normal(size=3))
        m.plano(campo, n, centro + n * raio * rng.uniform(0.85, 1.0) + e * rng.uniform(-0.3, 0.3) * comp,
                op=TEMP_INTERSECTAR)
    m.gravar(campo)


def cristal_corpo():
    m = Duro(["cristal", "lasca", "nucleo", "escuro"])
    # cristal-mãe (o "núcleo" pulsa) com núcleo aceso dentro
    _cristal(m, "cristal", (0, -1.6, 0), (0, 1, 0), 0.95, 3.2, 1.6, 3, n_lados=6)
    m.octaedro("nucleo", (0, 0, 0), 0.6)
    m.esfera("nucleo", (0, 0, 0), 0.38, k=0.1)
    # aglomerado de cristais menores na cintura
    rng = np.random.default_rng(5)
    for i in range(7):
        a = 2 * math.pi * i / 7 + 0.3
        d = unit((math.cos(a), rng.uniform(-0.6, 0.5), math.sin(a)))
        p0 = np.array([math.cos(a) * 0.45, rng.uniform(-0.6, 0.3), math.sin(a) * 0.45])
        _cristal(m, "lasca", p0, d, rng.uniform(0.16, 0.24), rng.uniform(0.9, 1.3), 0.25, 10 + i, n_lados=6)
    # lascas em órbita (inclinadas)
    for i in range(4):
        a = 2 * math.pi * i / 4 + 0.4
        c = np.array([math.cos(a) * 1.8, 0.0, math.sin(a) * 1.8])
        R = rot_euler(y=-math.degrees(a)) @ rot_euler(z=30)
        e = R @ np.array([0, 1, 0])
        _cristal(m, "lasca", c - e * 0.75, e, 0.3, 1.5, 0.75, 20 + i, n_lados=5)
    return Peca("corpo", m, (-2.4, -2.2, -2.4), (2.4, 2.2, 2.4), 0.0125,
                {"cristal": 2500, "lasca": 8000, "nucleo": 1200}, suav=0, angulo=22, h_conv=0.03)



# =============================================================================
#  TEG — Tropa de Exploração Galáctica (aliados): cinza-claro com azul TEG
# =============================================================================
TEG_BOCAL_Z = 2.72      # plano de saída do motor do caça TEG
TEG_LUZ_NAV = (2.3, -0.16, 1.3)


def teg_caca_corpo():
    """Caça de escolta da TEG: mesma família da X-1 (nariz facetado com
    quilha e capota em bolha), motor único, canards e derivas inclinadas."""
    m = Duro(["casco", "escuro", "acento", "metal", "vidro", "luz_motor", "luz_branca"])
    C, E, A, M = "casco", "escuro", "acento", "metal"
    eixo = rot_euler(x=90)
    _forma_nariz(m, C)
    # faixa azul transversal no nariz (com fresta)
    m.caixa(C, (0, 0, -2.45), (1.0, 0.8, 0.075), op=SUBTRAIR)
    _forma_nariz(m, A, extra=[((0, 0, 1), (0, 0, -2.385), 0.0), ((0, 0, -1), (0, 0, -2.515), 0.0)])
    # dorso e nacele única: prisma facetado
    def dorso(campo, d=0.0, extra=()):
        m.caixa(campo, (0, 0.0, 1.05), (0.56 + d, 0.4 + d, 1.42 + d), op=TEMP_INICIO)
        _plano_d(m, campo, (0, 1, 0.1), (0, 0.42, 0.3), d, 0.0)
        for s in (-1, 1):
            _plano_d(m, campo, (s, 0.9, 0), (s * 0.5, 0.2, 0), d, 0.0)
            _plano_d(m, campo, (s, -0.9, 0), (s * 0.5, -0.2, 0), d, 0.0)
            _plano_d(m, campo, (s, 0, 0.25), (s * 0.5, 0, 1.6), d, 0.0)
        _plano_d(m, campo, (0, 0, 1), (0, 0, 2.38), d, 0.0)
        for (n, q) in extra:
            m.plano(campo, n, q, op=TEMP_INTERSECTAR)
        m.gravar(campo)
    dorso(C)
    # placa dorsal de blindagem (relevo) e faixa azul
    dorso(C, 0.018, [((0, 0, -1), (0, 0, 0.15)), ((0, 0, 1), (0, 0, 1.25)), ((0, -1, 0), (0, 0.3, 0))])
    dorso(A, 0.02, [((0, 0, -1), (0, 0, 1.33)), ((0, 0, 1), (0, 0, 1.5)), ((0, -1, 0), (0, 0.1, 0))])
    for z in (0.5, 1.5, 2.0):
        m.sulco(C, (-0.6, 0.45, z), (0.6, 0.45, z), (0, 1, 0), 0.016, 0.025)
    m.grelha(E, (0, 0.47, 1.85), (1, 0, 0), (0, 0, 1), 5, 0.06, 0.32, 0.025, 0.03)
    m.parafusos(M, [(x, 0.452, z) for x in (-0.3, 0.3) for z in (0.25, 0.75, 1.2)], r=0.014, h=0.008)
    # bocal com pétalas
    m.prisma_n(E, (0, 0, 2.42), 16, 0.37, 0.08, ch=0.02, rot=eixo)
    for i in range(14):
        a = 2 * math.pi * (i + 0.5) / 14
        d = np.array([math.cos(a), math.sin(a), 0])
        m.regua(M, np.array([0, 0, 2.46]) + d * 0.35, np.array([0, 0, 2.7]) + d * 0.31, d, 0.15, 0.025, arred=0.004)
    m.cilindro(E, (0, 0, 2.58), 0.14, 0.31, rot=eixo, op=TEMP_INICIO)
    m.cilindro(E, (0, 0, 2.62), 0.2, 0.285, rot=eixo, op=TEMP_SUBTRAIR)
    m.gravar(E)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        m.regua(E, np.array([0, 0, 2.46]) + d * 0.08, np.array([0, 0, 2.46]) + d * 0.27, (0, 0, 1), 0.02, 0.06,
                arred=0.003)
    m.prisma_n(M, (0, 0, 2.44), 8, 0.1, 0.1, ch=0.03, rot=eixo)
    m.cilindro("luz_motor", (0, 0, 2.42), 0.02, 0.28, rot=eixo)
    # cabine
    m.caixa(C, (0, 0.26, -0.95), (0.3, 0.26, 0.74), arred=0.02, op=SUBTRAIR)
    m.bloco(E, (0, 0.26, -0.95), (0.31, 0.26, 0.75), ch=0.03, op_gravar=False)
    m.caixa(E, (0, 0.30, -0.95), (0.28, 0.28, 0.72), arred=0.02, op=TEMP_SUBTRAIR)
    m.plano(E, (0, 1, 0), (0, 0.4, 0), op=TEMP_INTERSECTAR)
    m.gravar(E)
    m.bloco(E, (0, 0.12, -0.62), (0.17, 0.06, 0.2), ch=0.02)
    m.bloco(E, (0, 0.33, -0.42), (0.16, 0.24, 0.05), ch=0.015, rot=rot_euler(x=-14))
    _capota(m, E)
    m.haste(M, (0, -0.055, -2.98), (0, -0.055, -3.4), 0.012)
    m.bloco(A, (0, 0.445, -0.08), (0.3, 0.035, 0.06), ch=0.012, rot=rot_euler(x=4))
    m.bloco(M, (0, 0.5, 0.35), (0.012, 0.1, 0.12), ch=0.004, cortes=[(unit((0, 1, -0.7)), (0, 0.58, 0.3))])
    m.octaedro("luz_branca", (0, -0.39, 0.4), 0.03)
    ini = m.tamanho()
    # entradas de ar laterais
    m.caixa(C, (0.72, -0.1, -0.3), (0.18, 0.21, 0.5), op=TEMP_INICIO)
    m.plano(C, unit((0.3, 0.1, -1)), (0.72, -0.1, -0.72), op=TEMP_INTERSECTAR)
    m.plano(C, unit((1, 0.8, 0)), (0.84, 0.08, 0), op=TEMP_INTERSECTAR)
    m.plano(C, unit((1, -0.8, 0)), (0.84, -0.26, 0), op=TEMP_INTERSECTAR)
    m.gravar(C)
    m.caixa(C, (0.73, -0.1, -0.7), (0.12, 0.15, 0.35), arred=0.01, op=SUBTRAIR)
    m.bloco(E, (0.73, -0.1, -0.38), (0.13, 0.16, 0.04), ch=0.015)
    for i in range(4):
        m.bloco(M, (0.73, -0.1, -0.44 - i * 0.07), (0.12, 0.006, 0.02), ch=0.003, rot=rot_euler(z=12))
    m.grelha(E, (0.84, -0.1, 0.1), (0, 0, 1), (0, 1, 0), 4, 0.05, 0.25, 0.02, 0.02)
    # canards
    m.prisma(C, [(0.4, -1.6), (0.98, -1.18), (0.98, -1.0), (0.45, -1.05)], -0.02, 0.02, kb=0.006, c=(0, 0.02, 0))
    m.prisma(A, [(0.82, -1.3), (0.99, -1.17), (0.99, -0.99), (0.82, -1.02)], -0.024, 0.024, kb=0.005, c=(0, 0.02, 0))
    # derivas inclinadas
    m.prisma(C, [(0.0, 1.0), (0.75, 1.72), (0.75, 2.02), (0.0, 2.32)], -0.03, 0.03, rot=rot_euler(z=68),
             c=(0.3, 0.28, 0), kb=0.008)
    m.prisma(A, [(0.6, 1.55), (0.76, 1.71), (0.76, 2.03), (0.6, 2.07)], -0.034, 0.034, rot=rot_euler(z=68),
             c=(0.3, 0.28, 0), kb=0.006)
    # blocos de RCS e pistão do trem
    m.bloco(E, (0.5, 0.26, -1.95), (0.05, 0.03, 0.08), ch=0.012)
    m.bloco(E, (0.56, 0.0, 2.1), (0.04, 0.08, 0.1), ch=0.012)
    m.espelhar(ini)
    return Peca("corpo", m, (-1.2, -0.6, -3.55), (1.2, 1.25, 2.85), 0.011,
                {"casco": 18000, "escuro": 7000, "acento": 1800, "metal": 4000, "vidro": 2000, "luz_motor": 200,
                 "luz_branca": 60}, suav=1, angulo=32)


def teg_caca_asa():
    m = Duro(["casco", "escuro", "acento", "metal", "luz_nav"])
    C, E, A, M = "casco", "escuro", "acento", "metal"
    pts = [(0.45, -0.3), (2.25, 1.3), (2.25, 1.8), (0.45, 2.2)]
    cortes = [(unit((0.02, 1, 0)), (0, 0.05, 0)), (unit((0.015, -1, 0)), (0, -0.045, 0)),
              (unit((0.664, 3.0, -0.747)), (0.45, 0.0, -0.3)), (unit((0.664, -3.0, -0.747)), (0.45, 0.0, -0.3))]
    m.entrar((0, -0.08, 0), rot_euler(z=-2))
    m.prisma(C, pts, -0.045, 0.05, kb=0.006, cortes=cortes + [((1, 0, 0), (1.84, 0, 0))])
    m.prisma(A, pts, -0.045, 0.05, kb=0.006, cortes=cortes + [((-1, 0, 0), (1.86, 0, 0)), ((1, 0, 0), (2.08, 0, 0))])
    m.prisma(C, pts, -0.045, 0.05, kb=0.006, cortes=cortes + [((-1, 0, 0), (2.1, 0, 0))])
    m.prisma(E, [(0.6, 0.45), (1.45, 1.05), (1.45, 1.85), (0.6, 2.02)], 0.0, 0.066, kb=0.006,
             cortes=[(unit((0.02, 1, 0)), (0, 0.066, 0))])
    m.grelha(E, (1.0, 0.07, 1.4), (0, 0, 1), (1, 0, 0), 5, 0.1, 0.5, 0.03, 0.02)
    m.sulco(C, (0.5, 0.06, 1.0), (1.8, 0.05, 1.0), (0, 1, 0), 0.014, 0.02)
    m.sulco(C, (1.2, 0.055, 0.4), (1.2, 0.055, 2.0), (0, 1, 0), 0.014, 0.02)
    # flap com atuador
    m.caixa(C, (1.3, 0.0, 2.14), (0.55, 0.08, 0.012), op=SUBTRAIR)
    m.pistao(E, M, (1.0, -0.07, 1.75), (1.0, -0.07, 2.08), 0.018)
    m.parafusos(M, [(x, 0.052, z) for x in (0.8, 1.6) for z in (0.7, 1.9)], r=0.012, h=0.007)
    # trilho de míssil na ponta (prismas)
    m.prisma_n(M, (2.28, -0.06, 0.85), 8, 0.045, 0.9, ch=0.01, rot=rot_euler(x=90))
    m.cone(A, (2.28, -0.06, -0.05), (2.28, -0.06, -0.32), 0.045, 0.006)
    for i in range(4):
        a = math.radians(45 + i * 90)
        d = np.array([math.cos(a), math.sin(a), 0])
        m.regua(E, np.array([2.28, -0.06, 1.5]) + d * 0.05, np.array([2.28, -0.06, 1.75]) + d * 0.05, (0, 0, -1),
                0.014, 0.08, arred=0.003)
    m.octaedro("luz_nav", (2.3, 0.0, 1.3), 0.05)
    m.sair()
    return Peca("asa_d", m, (0.35, -0.4, -0.55), (2.5, 0.35, 2.4), 0.009,
                {"casco": 6000, "escuro": 2200, "acento": 1200, "metal": 1500, "luz_nav": 60}, espelho="asa_e",
                suav=1, angulo=32)


TEG_FRAG_MOTORES = ((0.95, 0.55), (-0.95, 0.55), (0.95, -0.55), (-0.95, -0.55))
TEG_FRAG_SAIDA = 7.66


def teg_fragata():
    """Fragata da TEG (~160 m; unidades de 10 m): casco hexagonal facetado
    com proa em cunha, ponte de comando, hangares laterais acesos, torres de
    canhão duplo (uma em superfogo), bloco de motores 2x2, radiadores com
    luzes de navegação, janelas, grelhas e dutos."""
    m = Duro(["casco", "escuro", "acento", "metal", "luz_motor", "luz_janela", "luz_verde", "luz_vermelha", "luz_branca"])
    C, E, A, M = "casco", "escuro", "acento", "metal"
    J = "luz_janela"
    eixo = rot_euler(x=90)

    def forma(campo, extra=(), d=0.0):
        m.caixa(campo, (0, 0, -0.5), (1.7 + d, 1.05 + d, 6.9 + d), op=TEMP_INICIO)
        for s in (-1, 1):
            _plano_d(m, campo, (s, 1.3, 0), (s * 1.6, 0.35, 0), d, 0.0)
            _plano_d(m, campo, (s, -1.3, 0), (s * 1.6, -0.35, 0), d, 0.0)
            _plano_d(m, campo, (s, 0, -0.32), (s * 1.6, 0, -2.5), d, 0.0)
            _plano_d(m, campo, (s, 0.9, -0.3), (s * 1.2, 0.5, -4.0), d, 0.0)
        _plano_d(m, campo, (0, 1, -0.12), (0, 0.95, -3.0), d, 0.0)
        _plano_d(m, campo, (0, -1, -0.08), (0, -0.95, -3.0), d, 0.0)
        _plano_d(m, campo, (0, 0, -1), (0, 0, -7.2), d, 0.0)
        for (n, q, kk) in extra:
            m.plano(campo, n, q, k=kk, op=TEMP_INTERSECTAR)
        m.gravar(campo)

    forma(C)
    # faixa azul TEG ao longo da proa (região do casco com fresta)
    m.caixa(C, (0, 0.21, -4.1), (2.0, 0.105, 2.6), op=SUBTRAIR)
    forma(A, extra=[((0, 1, 0), (0, 0.3, 0), 0.0), ((0, -1, 0), (0, 0.12, 0), 0.0),
                    ((0, 0, 1), (0, 0, -1.55), 0.0), ((0, 0, -1), (0, 0, -6.65), 0.0)])
    # placas de blindagem em relevo (dorso e costados) e vincos
    for (x0, x1, y0, y1, z0, z1) in ((-0.9, 0.9, 0.6, 2.0, -2.4, -0.2), (-0.9, 0.9, 0.6, 2.0, 0.0, 2.0),
                                     (-0.75, 0.75, 0.6, 2.0, -5.2, -2.6), (0.9, 2.0, -0.2, 0.9, -1.4, 1.5),
                                     (-2.0, -0.9, -0.2, 0.9, -1.4, 1.5), (0.9, 2.0, -0.2, 0.9, 1.7, 4.4),
                                     (-2.0, -0.9, -0.2, 0.9, 1.7, 4.4), (-0.8, 0.8, -2.0, -0.6, -4.0, 3.5)):
        forma(C, d=0.025, extra=_caixa_regiao(x0, x1, y0, y1, z0, z1, 0.0))
    for z in (-5.0, -3.0, -1.0, 1.0, 3.0, 4.6):
        m.sulco(C, (-2, 1.06, z), (2, 1.06, z), (0, 1, 0), 0.04, 0.05)
        m.sulco(C, (-2, -1.06, z), (2, -1.06, z), (0, -1, 0), 0.04, 0.05)
    # dutos e conduítes ao longo da espinha
    for x in (-0.55, 0.55):
        m.haste(M, (x, 1.0, -2.3), (x, 1.0, 2.3), 0.045)
        for z in (-1.8, -0.6, 0.6, 1.8):
            m.bloco(E, (x, 1.0, z), (0.08, 0.06, 0.05), ch=0.015)
    for z in (-4.6, -4.2, 4.0):
        m.bloco(E, (0, 0.98, z), (0.45, 0.05, 0.12), ch=0.02)
        m.grelha(E, (0, 1.03, z), (1, 0, 0), (0, 0, 1), 3, 0.07, 0.8, 0.025, 0.02)
    # bloco de motores
    m.bloco(C, (0, 0, 6.3), (2.0, 1.25, 1.1), ch=0.2, cortes=[(unit((1, 1, 0)), (1.7, 0.95, 0)),
                                                              (unit((-1, 1, 0)), (-1.7, 0.95, 0)),
                                                              (unit((1, -1, 0)), (1.7, -0.95, 0)),
                                                              (unit((-1, -1, 0)), (-1.7, -0.95, 0))])
    m.bloco(E, (0, 0, 5.2), (2.05, 1.3, 0.1), ch=0.06, cortes=[(unit((1, 1, 0)), (1.75, 1.0, 0)),
                                                               (unit((-1, 1, 0)), (-1.75, 1.0, 0)),
                                                               (unit((1, -1, 0)), (1.75, -1.0, 0)),
                                                               (unit((-1, -1, 0)), (-1.75, -1.0, 0))])
    for s in (-1, 1):
        m.grelha(E, (s * 2.0, 0, 6.3), (0, 1, 0), (0, 0, 1), 6, 0.14, 0.9, 0.05, 0.04)
        m.grelha(E, (0, s * 1.25, 6.3), (1, 0, 0), (0, 0, 1), 5, 0.14, 1.6, 0.05, 0.04)
    for (x, y) in TEG_FRAG_MOTORES:
        m.prisma_n(E, (x, y, 7.45), 12, 0.5, 0.22, ch=0.05, rot=eixo)
        m.cilindro(E, (x, y, 7.66), 0.14, 0.41, rot=eixo, op=SUBTRAIR)
        m.prisma_n(M, (x, y, 7.25), 12, 0.53, 0.04, rot=eixo)
        m.prisma_n(M, (x, y, 7.42), 6, 0.17, 0.12, ch=0.04, rot=eixo)
        for i in range(6):
            a = 2 * math.pi * i / 6
            d = np.array([math.cos(a), math.sin(a), 0])
            m.regua(E, np.array([x, y, 7.42]) + d * 0.12, np.array([x, y, 7.42]) + d * 0.4, (0, 0, 1), 0.03, 0.12,
                    arred=0.004)
        m.cilindro("luz_motor", (x, y, 7.52), 0.02, 0.41, rot=eixo)
    # ponte de comando
    m.bloco(C, (0, 1.55, 2.9), (0.6, 0.55, 1.05), ch=0.06, cortes=[(unit((0, 1, -0.9)), (0, 1.9, 2.2)),
                                                                    (unit((1, 0.35, 0)), (0.55, 1.5, 0)),
                                                                    (unit((-1, 0.35, 0)), (-0.55, 1.5, 0))])
    m.bloco(E, (0, 1.12, 2.9), (0.68, 0.1, 1.12), ch=0.04)
    m.caixa(C, (0, 1.79, 2.05), (0.46, 0.06, 0.05), rot=rot_euler(x=-42), op=SUBTRAIR)
    m.caixa(J, (0, 1.78, 2.07), (0.44, 0.05, 0.03), rot=rot_euler(x=-42), op=TEMP_INICIO)
    for i in range(-4, 5):
        m.caixa(J, (i * 0.1, 1.78, 2.07), (0.008, 0.08, 0.06), rot=rot_euler(x=-42), op=TEMP_SUBTRAIR)
    m.gravar(J)
    for s in (-1, 1):
        m.caixa(J, (s * 0.58, 1.6, 2.9), (0.03, 0.03, 0.6))
    m.haste(M, (0.15, 2.05, 3.4), (0.15, 3.0, 3.5), 0.03)
    for y in (2.4, 2.7):
        m.viga(M, (0.0, y, 3.45), (0.3, y, 3.45), 0.02, 0.02)
    m.octaedro("luz_branca", (0.15, 3.07, 3.5), 0.07)
    m.bloco(M, (-0.25, 2.2, 3.3), (0.22, 0.14, 0.04), ch=0.015, rot=rot_euler(x=-25))
    m.grelha(M, (-0.25, 2.2, 3.27), (1, 0, 0), (0, 1, 0), 4, 0.06, 0.36, 0.015, 0.01)
    m.haste(E, (-0.25, 2.05, 3.38), (-0.25, 2.1, 3.38), 0.03)
    # torres de canhão (duas no dorso em superfogo, uma ventral)
    for (z, y, sy) in ((-4.7, 0.74, 1), (-3.3, 0.91, 1), (-3.8, -0.84, -1)):
        m.prisma_n(E, (0, y, z), 8, 0.36, 0.08, ch=0.02)
        m.bloco(C, (0, y + 0.2 * sy, z), (0.3, 0.14, 0.34), ch=0.06,
                cortes=[(unit((0, sy, -0.8)), (0, y + 0.28 * sy, z - 0.15))])
        m.bloco(E, (0, y + 0.2 * sy, z + 0.33), (0.24, 0.1, 0.03), ch=0.01)
        for s in (-1, 1):
            m.haste(M, (0.11 * s, y + 0.2 * sy, z - 0.3), (0.11 * s, y + 0.2 * sy, z - 1.2), 0.042)
            m.prisma_n(E, (0.11 * s, y + 0.2 * sy, z - 1.12), 6, 0.06, 0.08, ch=0.015, rot=eixo)
            m.prisma_n(E, (0.11 * s, y + 0.2 * sy, z - 0.42), 8, 0.065, 0.08, ch=0.015, rot=eixo)
    # proa: faixa de sensores escura e luzes
    m.bloco(E, (0, -0.1, -6.95), (0.35, 0.2, 0.2), ch=0.05, rot=rot_euler(x=-4))
    m.grelha(M, (0, -0.1, -7.15), (1, 0, 0), (0, 1, 0), 4, 0.08, 0.5, 0.02, 0.02)
    m.octaedro("luz_branca", (0, 0.55, -6.9), 0.06)
    rng = np.random.default_rng(160)
    # equipamento no convés (entre a ponte e os motores) e aletas de radiador
    m.greebles([C, E, M], (0, 1.07, 4.55), (1, 0, 0), (0, 0, -1), 0.62, 0.5, 14, 0.22, rng)
    m.greebles([E, C], (0, 1.07, -0.9), (1, 0, 0), (0, 0, -1), 0.38, 0.9, 8, 0.16, rng)
    for i in range(9):
        m.bloco(E, (-1.2 + i * 0.3, 1.36, 6.3), (0.025, 0.12, 0.85), ch=0.01)
    m.bloco(M, (0, 1.27, 6.3), (1.35, 0.03, 0.9), ch=0.01)
    ini = m.tamanho()
    # flancos: placas de equipamento nas águas superior e inferior
    for (z0, z1) in ((-1.3, 1.4), (1.8, 4.3)):
        m.greebles([C, E, M], (1.17, 0.72, (z0 + z1) * 0.5), (0, 0, 1), (1.3, -1.0, 0), (z1 - z0) * 0.5, 0.3, 10, 0.18,
                   rng, alto=(0.15, 0.5))
    m.greebles([E, M], (1.17, -0.68, 3.0), (0, 0, 1), (-1.3, -1.0, 0), 1.2, 0.25, 8, 0.16, rng, alto=(0.15, 0.5))
    m.greebles([E, C, M], (0.45, -1.07, 1.0), (0, 0, 1), (-1, 0, 0), 2.5, 0.18, 10, 0.16, rng, alto=(0.2, 0.6))
    # motores: dutos laterais
    for y in (-0.5, 0.5):
        m.haste(M, (2.03, y, 5.3), (2.03, y, 7.3), 0.04)
    # hangar lateral aceso
    m.caixa(C, (1.75, -0.1, 0.1), (0.38, 0.42, 1.3), op=SUBTRAIR)
    m.bloco(E, (1.33, -0.1, 0.1), (0.08, 0.46, 1.36), ch=0.02)
    for z in (-0.8, -0.3, 0.2, 0.7):
        m.bloco(E, (1.42, -0.1, z + 0.1), (0.05, 0.42, 0.02), ch=0.01)
    m.caixa(J, (1.45, -0.5, 0.1), (0.12, 0.02, 1.22))
    m.caixa(J, (1.43, 0.25, 0.1), (0.08, 0.02, 1.0))
    m.bloco(M, (1.62, 0.34, 0.1), (0.05, 0.03, 1.33), ch=0.01)
    for z in (-1.25, 1.45):
        m.bloco(E, (1.62, -0.1, z), (0.06, 0.48, 0.05), ch=0.015)
    # janelas no costado
    for zz in list(np.arange(-5.4, -1.6, 0.32)) + list(np.arange(1.7, 4.6, 0.32)):
        m.caixa(J, (1.6, -0.2, zz), (0.025, 0.035, 0.08))
    # RCS na proa e na popa
    for z in (5.0,):
        m.bloco(E, (1.4, 0.55, z), (0.1, 0.1, 0.14), ch=0.03)
        m.grelha(E, (1.5, 0.55, z), (0, 1, 0), (0, 0, 1), 2, 0.08, 0.14, 0.02, 0.02)
    # radiadores (asas traseiras) com luz de navegação na ponta
    m.prisma(C, [(1.9, 4.5), (3.3, 5.3), (3.3, 6.2), (1.9, 6.6)], -0.07, 0.07, kb=0.015)
    m.prisma(E, [(2.1, 4.85), (3.05, 5.4), (3.05, 6.05), (2.1, 6.3)], -0.085, 0.085, kb=0.01)
    for i in range(6):
        m.sulco(E, (2.15 + i * 0.16, 0.09, 4.9), (2.15 + i * 0.16, 0.09, 6.3), (0, 1, 0), 0.035, 0.03)
        m.sulco(E, (2.15 + i * 0.16, -0.09, 4.9), (2.15 + i * 0.16, -0.09, 6.3), (0, -1, 0), 0.035, 0.03)
    m.pistao(E, M, (1.85, 0.12, 5.0), (2.6, 0.12, 5.4), 0.035)
    m.espelhar(ini)
    m.octaedro("luz_verde", (3.32, 0.0, 5.4), 0.09)
    m.octaedro("luz_vermelha", (-3.32, 0.0, 5.4), 0.09)
    # quilha ventral
    m.prisma(C, [(-0.05, 2.0), (0.7, 3.6), (0.7, 4.6), (-0.05, 5.0)], -0.07, 0.07, rot=rot_euler(z=-90),
             c=(0, -1.0, 0), kb=0.015)
    return Peca("casco", m, (-3.6, -2.0, -7.6), (3.6, 3.3, 7.95), 0.03,
                {"casco": 30000, "escuro": 14000, "acento": 1500, "metal": 9000, "luz_motor": 400, "luz_janela": 2500,
                 "luz_verde": 40, "luz_vermelha": 40, "luz_branca": 100}, suav=1, angulo=32, h_conv=0.05)


# =============================================================================
#  ARMADA SUPREMA (Galáxia X) — obsidiana facetada, filetes de ouro e luz violeta
# =============================================================================
ARMADA_BOCAL_Z = 2.35


def _asa_lamina(m, campo, pts, y0, y1, zc, inclina=None, kb=0.004, c=(0, 0, 0), rot=None, extra=()):
    """Asa-lâmina facetada: prisma convexo com dorso em cumeeira (duas águas)
    ao longo do eixo X local em z = zc: arestas vivas como vidro vulcânico.
    inclina=None: as águas afinam até um fio nos bordos (ataque e fuga)."""
    if inclina is None:
        dz = max(abs(p[1] - zc) for p in pts)
        inclina = (y1 - y0) * 0.5 / dz * 0.88
    cortes = [(unit((0, 1, inclina)), (0, y1, zc)), (unit((0, 1, -inclina)), (0, y1, zc)),
              (unit((0, -1, inclina)), (0, y0, zc)), (unit((0, -1, -inclina)), (0, y0, zc))] + list(extra)
    m.prisma(campo, pts, y0 - 0.2, y1 + 0.2, kb=kb, c=c, rot=rot, cortes=cortes)


def armada_caca_corpo():
    m = Duro(["casco", "ouro", "luz", "luz_motor"])
    C, O, L = "casco", "ouro", "luz"
    eixo = rot_euler(x=90)
    # lança central em losango, crista e quilha
    m.lamina(C, (0, 0, 2.3), (0, 0, -3.6), 0.62, 0.38, (1, 0, 0))
    m.lamina(C, (0, 0.05, 1.2), (0, 0.85, 2.65), 0.55, 0.06, (0, 0, 1))
    m.lamina(C, (0, -0.05, 1.3), (0, -0.6, 2.4), 0.42, 0.05, (0, 0, 1))
    # escamas dorsais e ventrais sobrepostas
    for i, z in enumerate((-1.6, -0.6, 0.4)):
        m.lamina(C, (0, 0.12, z + 1.0), (0, 0.06, z - 0.6), 0.32 - i * 0.02, 0.2, (1, 0, 0))
        m.lamina(C, (0, -0.1, z + 1.0), (0, -0.05, z - 0.5), 0.28 - i * 0.02, 0.16, (1, 0, 0))
    # núcleo violeta: gema octaédrica num engaste facetado, garras de ouro
    m.octaedro(C, (0, 0.24, 0.95), 0.34, op=SUBTRAIR)
    m.octaedro(L, (0, 0.2, 0.95), 0.27, rot=rot_euler(y=45))
    for i in range(4):
        a = math.radians(45 + 90 * i)
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.lamina(O, np.array([0, 0.1, 0.95]) + d * 0.36, np.array([0, 0.42, 0.95]) + d * 0.2, 0.05, 0.025, np.cross(d, (0, 1, 0)))
    # olho em fenda na proa
    m.caixa(C, (0, 0.13, -1.7), (0.03, 0.05, 0.55), rot=rot_euler(x=-5), op=SUBTRAIR)
    m.caixa(L, (0, 0.11, -1.7), (0.022, 0.04, 0.52), rot=rot_euler(x=-5))
    # motor: casulo hexagonal com tubeira de luz e colar de ouro
    m.prisma_n(C, (0, 0, 2.1), 6, 0.36, 0.25, ch=0.08, rot=eixo, fase=math.pi / 6)
    m.cilindro(C, (0, 0, 2.38), 0.12, 0.25, rot=eixo, op=SUBTRAIR)
    m.prisma_n(L.replace("luz", "luz_motor"), (0, 0, 2.27), 6, 0.24, 0.02, rot=eixo, fase=math.pi / 6)
    m.prisma_n(O, (0, 0, 2.3), 6, 0.385, 0.035, ch=0.01, rot=eixo, fase=math.pi / 6)
    # filetes: ouro em relevo nas arestas da lança, luz violeta embutida
    for s in (-1, 1):
        for (a, b, w) in (((0.6 * s, 0, 2.0), (0.06 * s, 0, -3.3), 0.03),):
            m.regua(O, a, b, (s, 0, 0), w, 0.035, arred=0.002)
        m.sulco(C, (0.28 * s, 0.2, 0.0), (0.06 * s, 0.33, -2.4), unit((s * 0.5, 1, 0)), 0.03, 0.02, arred=0.002)
        m.regua(L, (0.28 * s, 0.195, 0.0), (0.06 * s, 0.325, -2.4), unit((s * 0.5, 1, 0)), 0.016, 0.03, arred=0.002)
    return Peca("corpo", m, (-0.8, -0.75, -3.8), (0.8, 1.0, 2.7), 0.0095,
                {"casco": 14000, "ouro": 3500, "luz": 800, "luz_motor": 100}, suav=1, angulo=28)


def armada_caca_asa():
    """Asa em garra: lâmina facetada varrida para a frente, garra na ponta,
    esporão traseiro; ouro no bordo de ataque e veio violeta aceso."""
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    _asa_lamina(m, C, [(0.25, 0.3), (1.55, -0.55), (1.8, 0.35), (0.25, 1.5)], -0.06, 0.07, 0.4)
    _asa_lamina(m, C, [(1.45, -0.5), (2.55, -2.35), (2.3, -0.45), (1.75, 0.38)], -0.05, 0.06, -0.6)
    _asa_lamina(m, C, [(0.85, 1.05), (2.25, 2.25), (2.0, 2.38), (0.6, 1.55)], -0.04, 0.05, 1.6)
    m.lamina(C, (1.75, -0.03, -0.2), (2.62, -0.03, -2.5), 0.1, 0.06, (1, 0, 0.3))
    m.lamina(C, (1.5, 0.0, 0.5), (2.45, 0.0, 1.2), 0.08, 0.05, (0, 0, 1))
    # ouro no bordo de ataque (filete em relevo) e garras
    m.regua(O, (0.3, 0.05, 0.25), (1.52, 0.03, -0.52), (0, 1, 0), 0.05, 0.03, arred=0.002)
    m.regua(O, (1.52, 0.03, -0.52), (2.5, 0.0, -2.25), (0, 1, 0), 0.04, 0.03, arred=0.002)
    m.regua(O, (0.9, 0.035, 1.1), (2.2, 0.02, 2.22), (0, 1, 0), 0.035, 0.025, arred=0.002)
    # veio violeta embutido ao longo da asa
    for (a, b) in (((0.4, 0.07, 0.9), (1.75, 0.035, 0.0)), ((1.75, 0.035, 0.0), (2.3, 0.02, -1.6))):
        m.sulco(C, a, b, (0, 1, 0), 0.035, 0.02, arred=0.002)
        m.regua(L, np.array(a) - (0, 0.012, 0), np.array(b) - (0, 0.012, 0), (0, 1, 0), 0.018, 0.02, arred=0.002)
    m.octaedro(L, (2.38, 0.0, -1.7), 0.06)
    return Peca("asa_d", m, (0.15, -0.4, -2.65), (2.9, 0.4, 2.55), 0.0095,
                {"casco": 9000, "ouro": 1800, "luz": 500}, espelho="asa_e", suav=1, angulo=28)


ARMADA_CRUZ_MOTORES = ((1.25, 0.0, 8.62, 0.36), (-1.25, 0.0, 8.62, 0.36), (0.0, 0.0, 9.12, 0.5))


def armada_cruzador():
    """Nave capital da Armada Suprema (~560 m; unidades de 25 m): casco-adaga
    de obsidiana com escamas, penas laterais, dois esporões-canhão de feixe,
    gema-núcleo violeta exposta no dorso, espinhos-torreta e leque de motores."""
    m = Duro(["casco", "ouro", "luz", "luz_motor"])
    C, O, L = "casco", "ouro", "luz"
    eixo = rot_euler(x=90)
    m.lamina(C, (0, 0, 8.5), (0, 0, -10.5), 3.0, 1.3, (1, 0, 0))
    # escamas dorsais e ventrais sobrepostas
    for i, z in enumerate((-6.0, -3.0, 0.0, 3.0)):
        w = 1.9 - i * 0.05
        m.lamina(C, (0, 0.5, z + 3.0), (0, 0.32, z - 2.4), w, 0.5, (1, 0, 0))
        m.lamina(C, (0, -0.45, z + 3.0), (0, -0.28, z - 2.2), w * 0.85, 0.4, (1, 0, 0))
    # vela dorsal e quilha
    m.lamina(C, (0, 0.6, 4.5), (0, 2.6, 8.2), 1.5, 0.14, (0, 0, 1))
    m.lamina(C, (0, -0.6, 5.0), (0, -1.8, 7.8), 1.1, 0.12, (0, 0, 1))
    m.regua(O, (0, 0.75, 4.6), (0, 2.5, 8.05), (1, 0, 0), 0.04, 0.1, arred=0.005)
    # gema-núcleo exposta num engaste facetado com seis costelas
    m.octaedro(C, (0, 1.1, 2.0), 1.7, op=SUBTRAIR)
    m.octaedro(L, (0, 0.85, 2.0), 1.2, rot=rot_euler(y=45))
    m.prisma_n(O, (0, 0.62, 2.0), 6, 1.6, 0.08, ch=0.03)
    for i in range(6):
        a = 2 * math.pi * i / 6
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.lamina(C, np.array([0, 0.7, 2.0]) + d * 1.6, np.array([0, 1.9, 2.0]) + d * 1.0, 0.22, 0.1, np.cross(d, (0, 1, 0)))
        m.regua(O, np.array([0, 0.75, 2.0]) + d * 1.6, np.array([0, 1.75, 2.0]) + d * 1.08, np.cross(d, (0, 1, 0)),
                0.04, 0.06, arred=0.004)
    ini = m.tamanho()
    # penas laterais varridas para trás, com veios violeta
    for i, z in enumerate((-2.0, 1.0, 4.0)):
        a = np.array([1.3 - i * 0.1, 0.0, z])
        b = np.array([4.6 - i * 0.6, -0.25 - i * 0.1, z + 3.4])
        m.lamina(C, a, b, 0.75, 0.18, (0, 0, 1))
        m.regua(O, a + (0.3, 0.08, -0.4), b + (-0.2, 0.05, -0.25), (0, 1, 0), 0.07, 0.05, arred=0.005)
        m.sulco(C, a + (0.3, 0.12, 0.1), b + (-0.4, 0.06, -0.3), (0, 1, 0), 0.06, 0.05, arred=0.004)
        m.regua(L, a + (0.3, 0.1, 0.1), b + (-0.4, 0.04, -0.3), (0, 1, 0), 0.03, 0.05, arred=0.004)
    # esporão-canhão de feixe (frente): colares hexagonais de ouro e emissor
    m.lamina(C, (2.0, 0.0, 1.5), (1.3, 0.0, -12.2), 0.85, 0.55, (1, 0, 0))
    for z in (-3.5, -6.5, -9.5):
        t = (1.5 - z) / 13.7
        r = 0.62 * (1 - t) + 0.12
        m.prisma_n(O, (2.0 + (1.3 - 2.0) * t, 0, z), 6, r * 0.95, 0.12, ch=0.04, rot=eixo, fase=math.pi / 6)
    m.octaedro(C, (1.38, 0.0, -11.0), 0.42, op=SUBTRAIR)
    m.octaedro(L, (1.38, 0.0, -11.0), 0.3)
    # espinhos-torreta no flanco
    for z in (-6.5, -4.0, 5.0):
        m.lamina(C, (1.05, 0.35, z + 0.6), (1.05, 0.95, z - 0.4), 0.2, 0.12, (1, 0, 0))
        m.octaedro(L, (1.05, 0.48, z + 0.2), 0.07)
    # fendas de luz ao longo do costado
    for z in np.arange(-7.5, 6.0, 0.9):
        w = 3.0 * (8.5 - z) / 19.0
        x = w * 0.62
        m.caixa(C, (x, 0.0, z), (0.05, 0.05, 0.28), rot=rot_euler(y=-8), op=SUBTRAIR)
        m.caixa(L, (x - 0.03, 0.0, z), (0.04, 0.035, 0.25), rot=rot_euler(y=-8))
    # filete dourado na aresta lateral do casco
    m.regua(O, (2.9, 0, 8.2), (0.15, 0, -10.2), (0, 1, 0), 0.12, 0.08, arred=0.006)
    # motores laterais em casulo hexagonal
    x, y, z, r = ARMADA_CRUZ_MOTORES[0]
    m.prisma_n(C, (x, y, z - 0.3), 6, r + 0.12, 0.45, ch=0.1, rot=eixo, fase=math.pi / 6)
    m.cilindro(C, (x, y, z + 0.1), 0.2, r, rot=eixo, op=SUBTRAIR)
    m.prisma_n("luz_motor", (x, y, z), 6, r * 0.95, 0.04, rot=eixo, fase=math.pi / 6)
    m.prisma_n(O, (x, y, z + 0.05), 6, r + 0.16, 0.06, ch=0.02, rot=eixo, fase=math.pi / 6)
    m.espelhar(ini)
    x, y, z, r = ARMADA_CRUZ_MOTORES[2]
    m.prisma_n(C, (x, y, z - 0.35), 6, r + 0.12, 0.5, ch=0.1, rot=eixo, fase=math.pi / 6)
    m.cilindro(C, (x, y, z + 0.1), 0.2, r, rot=eixo, op=SUBTRAIR)
    m.prisma_n("luz_motor", (x, y, z), 6, r * 0.95, 0.04, rot=eixo, fase=math.pi / 6)
    m.prisma_n(O, (x, y, z + 0.05), 6, r + 0.16, 0.06, ch=0.02, rot=eixo, fase=math.pi / 6)
    return Peca("casco", m, (-5.4, -2.3, -12.7), (5.4, 3.1, 9.7), 0.04,
                {"casco": 45000, "ouro": 12000, "luz": 3500, "luz_motor": 200}, suav=1, angulo=28, h_conv=0.06)


# =============================================================================
#  ESTAÇÃO AURORA — base orbital da TEG (~360 m; unidades de 20 m).
#  Anel OCTOGONAL de módulos retos (8 instâncias do segmento), 4 raios de
#  treliça, 4 asas solares e o núcleo vertical (docas em cima, hangar embaixo).
# =============================================================================
ANEL_R = 8.0            # apótema do octógono (eixo do tubo habitacional)
ANEL_W, ANEL_H = 0.62, 0.5


def _cunha(m, campo):
    """Limita ao setor de 45° do segmento (planos de esquadria das juntas)."""
    a = math.radians(22.5)
    m.plano(campo, (-math.sin(a), 0, math.cos(a)), (0, 0, 0), op=TEMP_INTERSECTAR)
    m.plano(campo, (-math.sin(a), 0, -math.cos(a)), (0, 0, 0), op=TEMP_INTERSECTAR)


def estacao_anel(danificado=False):
    campos = ["casco", "escuro", "acento", "metal", "luz_janela", "luz_branca"] + (["fogo"] if danificado else [])
    m = Duro(campos)
    C, E, A, M = "casco", "escuro", "acento", "metal"
    J = "luz_janela"
    R, W, H = ANEL_R, ANEL_W, ANEL_H
    rng = np.random.default_rng(42)
    # tubo habitacional: seção octogonal (caixa chanfrada), cortado em esquadria
    m.bloco(C, (R, 0, 0), (W, H, 4.0), ch=0.17, op_gravar=False)
    _cunha(m, C)
    m.gravar(C)
    # cavernas estruturais salientes (frisos) a cada módulo
    for z in (-2.45, -1.25, 1.25, 2.45):
        m.bloco(E, (R, 0, z), (W + 0.04, H + 0.04, 0.05), ch=0.19)
        for s in (-1, 1):
            m.parafusos(M, [(R + x, s * (H + 0.045), z) for x in (-0.4, -0.2, 0.0, 0.2, 0.4)], r=0.018, h=0.012,
                        normal=(0, s, 0))
    # janelas: duas fileiras na face externa, uma na interna
    for (x, y, sx) in ((R + W, 0.2, 1), (R + W, -0.2, 1), (R - W, 0.05, -1)):
        m.caixa(C, (x, y, 0), (0.035, 0.07, 3.8), op=SUBTRAIR)
        m.caixa(J, (x - sx * 0.03, y, 0), (0.02, 0.055, 3.8), op=TEMP_INICIO)
        _cunha(m, J)
        for i in range(-9, 10):
            m.caixa(J, (x, y, i * 0.36), (0.06, 0.08, 0.035), op=TEMP_SUBTRAIR)
        m.gravar(J)
        m.caixa(E, (x - sx * 0.005, y, 0), (0.03, 0.082, 3.8), op=TEMP_INICIO)
        m.caixa(E, (x, y, 0), (0.06, 0.068, 3.9), op=TEMP_SUBTRAIR)
        _cunha(m, E)
        m.gravar(E)
    # faixas azuis TEG nos chanfros superiores externos
    for s in (-1, 1):
        nrm = unit((1, s, 0))
        p = np.array([R + W - 0.085, s * (H - 0.085), 0])
        m.bloco(A, p + nrm * 0.005, (0.045, 0.045, 3.0), rot=rot_euler(z=45 * s), op_gravar=False)
        m.plano(A, (0, 0, 1), (0, 0, 0.6), op=TEMP_INTERSECTAR)
        m.gravar(A)
    # teto e piso: radiadores, módulos de equipamento, dutos e antenas
    for s in (-1, 1):
        y = s * H
        for z0 in (-1.9, 1.9):
            m.bloco(E, (R - 0.05, y + s * 0.04, z0), (0.36, 0.04, 0.5), ch=0.02)
            m.grelha(E, (R - 0.05, y + s * 0.085, z0), (1, 0, 0), (0, 0, 1), 6, 0.15, 0.6, 0.06, 0.03)
        for z0 in (-0.6, 0.6):
            m.bloco(C, (R + 0.25, y + s * 0.07, z0), (0.16, 0.07, 0.28), ch=0.03)
            m.bloco(M, (R + 0.25, y + s * 0.15, z0), (0.1, 0.012, 0.2), ch=0.005)
        for x in (R - 0.42, R - 0.34):
            m.haste(M, (x, y + s * 0.035, -3.2), (x, y + s * 0.035, 3.2), 0.028)
        for z0 in (-2.9, -0.95, 0.95, 2.9):
            m.bloco(M, (R - 0.38, y + s * 0.04, z0), (0.08, 0.035, 0.035), ch=0.01)
    m.haste(M, (R + 0.3, H + 0.1, 0.0), (R + 0.3, H + 0.75, 0.0), 0.014)
    m.haste(M, (R + 0.3, H + 0.62, -0.12), (R + 0.3, H + 0.62, 0.12), 0.01)
    m.octaedro("luz_branca", (R + 0.3, H + 0.79, 0.0), 0.05)
    # comportas de atracação na face externa
    for z0 in (-0.6, 0.6):
        m.bloco(C, (R + W + 0.08, 0, z0), (0.08, 0.17, 0.17), ch=0.04)
        m.caixa(E, (R + W + 0.165, 0, z0), (0.01, 0.12, 0.12), op=SUBTRAIR)
        m.bloco(E, (R + W + 0.145, 0, z0), (0.012, 0.11, 0.11), ch=0.01)
        m.caixa("luz_branca", (R + W + 0.165, 0.15, z0), (0.012, 0.012, 0.08))
    # colar de junção na esquadria +22,5° (todas as 8 juntas ficam com um)
    a = math.radians(22.5)
    d = np.array([math.cos(a), 0, math.sin(a)])
    t = np.array([-math.sin(a), 0, math.cos(a)])
    Rj = np.stack([d, (0, 1, 0), t], axis=1)
    m.bloco(E, d * R / math.cos(a), (W + 0.07, H + 0.07, 0.1), ch=0.2, rot=Rj)
    m.bloco(M, d * R / math.cos(a), (W + 0.1, 0.08, 0.06), ch=0.02, rot=Rj)
    for s in (-1, 1):
        m.parafusos(M, [d * (R / math.cos(a) + x) + np.array([0, s * (H + 0.075), 0]) for x in (-0.45, -0.15, 0.15, 0.45)],
                    r=0.022, h=0.014, normal=(0, s, 0))
    # porto do raio (lado interno, centro do segmento)
    m.bloco(E, (R - W - 0.08, 0, 0), (0.1, 0.34, 0.34), ch=0.06)
    m.prisma_n(M, (R - W - 0.12, 0, 0), 8, 0.22, 0.05, ch=0.015, rot=rot_euler(z=90), fase=math.pi / 8)
    if danificado:
        # casco por dentro oco: vê-se convés, cavernas e fogo pelos rombos
        m.caixa(C, (R, 0, 0), (W - 0.05, H - 0.05, 3.9), op=SUBTRAIR)
        m.bloco(E, (R, -0.12, 0), (W - 0.06, 0.025, 3.5), op_gravar=False)
        _cunha(m, E)
        m.gravar(E)
        for z in np.arange(-2.7, 2.8, 0.45):
            m.bloco(E, (R, 0, z), (W - 0.04, H - 0.04, 0.025), op_gravar=False)
            m.caixa(E, (R, 0, z), (W - 0.12, H - 0.12, 0.1), op=TEMP_SUBTRAIR)
            m.gravar(E)
        rombos = (((R + W, 0.05, 0.7), 0.7), ((R + 0.2, H, -1.5), 0.42), ((R + W, -0.15, -2.4), 0.36))
        for (c, r) in rombos:
            c = np.array(c)
            # rombo serrilhado: vários cortes angulosos
            for j in range(9):
                dr = rng.normal(size=3) * np.array([0.2, 1, 1])
                m.caixa(C, c + dr * r * 0.35, (r * rng.uniform(0.35, 0.6), r * rng.uniform(0.3, 0.55), r * rng.uniform(0.35, 0.6)),
                        rot=rot_euler(*rng.uniform(0, 360, 3)), op=SUBTRAIR)
            for campo in (J, E, A, "luz_branca"):
                m.esfera(campo, c, r * 1.05, op=SUBTRAIR)
            # chapas retorcidas para fora na borda
            for j in range(5):
                ang = rng.uniform(0, 2 * math.pi)
                off = np.array([0, math.cos(ang), math.sin(ang)]) * r * 0.9
                if c[1] == H:
                    off = np.array([math.cos(ang), 0, math.sin(ang)]) * r * 0.9
                m.bloco(C, c + off, (rng.uniform(0.06, 0.12), 0.012, rng.uniform(0.04, 0.09)),
                        rot=rot_euler(*rng.uniform(0, 360, 3)))
            # fogo lá dentro (línguas angulosas)
            cc = np.array([R + (c[0] - R) * 0.4, c[1] * 0.4, c[2]])
            for j in range(6):
                m.octaedro("fogo", cc + rng.normal(scale=0.1, size=3), rng.uniform(0.07, 0.15),
                           rot=rot_euler(*rng.uniform(0, 360, 3)))
        # placas arrancadas no costado
        for j in range(6):
            zz = rng.uniform(-3.0, 3.0)
            m.caixa(C, (R + W, rng.uniform(-0.35, 0.35), zz), (0.025, rng.uniform(0.08, 0.18), rng.uniform(0.15, 0.35)),
                    op=SUBTRAIR)
        # destroços à deriva: chapas, vigas e cabos
        for j in range(12):
            p = np.array([rng.uniform(8.9, 11.2), rng.uniform(-1.3, 1.3), rng.uniform(-2.6, 2.6)])
            rr = rot_euler(*rng.uniform(0, 360, 3))
            if j % 3 == 0:
                m.viga(E, p, p + unit(rng.normal(size=3)) * rng.uniform(0.4, 0.9), 0.05, 0.05, ch=0.012)
            else:
                m.bloco(C, p, (rng.uniform(0.12, 0.35), 0.022, rng.uniform(0.08, 0.25)), ch=0.008, rot=rr)
            if j % 4 == 1:
                m.octaedro("fogo", p + np.array([0.0, 0.05, 0.0]), 0.07)
        bmin, bmax = (6.6, -1.6, -3.7), (11.8, 1.6, 3.7)
    else:
        bmin, bmax = (6.6, -1.4, -3.7), (9.05, 1.4, 3.7)
    alvos = {"casco": 8000, "escuro": 5000, "acento": 300, "metal": 2500, "luz_janela": 1500, "luz_branca": 200}
    if danificado:
        alvos.update({"casco": 11000, "escuro": 7000, "fogo": 800})
    return Peca("anel_dan" if danificado else "anel", m, bmin, bmax, 0.02, alvos, suav=1, angulo=32,
                h_conv=0.035, isolada=True)


def estacao_raio():
    """Raio de treliça: tubo pressurizado octogonal dentro de quatro
    longarinas com travamento em X, colares e dutos."""
    m = Duro(["casco", "escuro", "metal", "luz_branca"])
    C, E, M = "casco", "escuro", "metal"
    ex = rot_euler(z=90)
    x0, x1 = 2.05, 7.3
    m.prisma_n(C, ((x0 + x1) * 0.5, 0, 0), 8, 0.16, (x1 - x0) * 0.5, rot=ex, fase=math.pi / 8)
    for x in np.arange(x0 + 0.3, x1 - 0.2, 0.6):
        m.prisma_n(E, (x, 0, 0), 8, 0.19, 0.035, ch=0.01, rot=ex, fase=math.pi / 8)
    for sy in (-1, 1):
        for sz in (-1, 1):
            m.viga(M, (x0 + 0.1, sy * 0.3, sz * 0.3), (x1 - 0.05, sy * 0.3, sz * 0.3), 0.06, 0.06, ch=0.012)
    xs = np.arange(x0 + 0.3, x1 - 0.2, 0.6)
    for i in range(len(xs) - 1):
        for (sy, sz) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if sy:
                a, b = (xs[i], sy * 0.3, -0.3), (xs[i + 1], sy * 0.3, 0.3)
            else:
                a, b = (xs[i], -0.3, sz * 0.3), (xs[i + 1], 0.3, sz * 0.3)
            m.viga(M, a, b, 0.03, 0.03)
        for (sy, sz) in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
            m.bloco(E, (xs[i], sy * 0.3, sz * 0.3), (0.05, 0.05, 0.05), ch=0.012)
    m.haste(E, (x0, 0.22, 0.0), (x1, 0.22, 0.0), 0.035)
    m.haste(E, (x0, -0.22, 0.05), (x1, -0.22, 0.05), 0.028)
    for x in (x0 + 0.02, x1 - 0.02):
        m.bloco(E, (x, 0, 0), (0.12, 0.38, 0.38), ch=0.08)
        m.prisma_n(C, (x, 0, 0), 8, 0.27, 0.16, ch=0.03, rot=ex, fase=math.pi / 8)
    for x in (x0 + 0.6, x1 - 0.6):
        m.octaedro("luz_branca", (x, 0.37, 0.3), 0.035)
    return Peca("raio", m, (1.75, -0.5, -0.5), (7.55, 0.5, 0.5), 0.016,
                {"casco": 2500, "escuro": 3500, "metal": 4500, "luz_branca": 60}, suav=1, angulo=32,
                h_conv=0.03, isolada=True)


def estacao_nucleo():
    m = Duro(["casco", "escuro", "acento", "metal", "luz_janela", "luz_branca", "luz_vermelha"])
    C, E, A, M = "casco", "escuro", "acento", "metal"
    J = "luz_janela"
    f8 = math.pi / 8
    # coluna central octogonal com módulos empilhados
    m.prisma_n(C, (0, 0, 0), 8, 0.9, 4.45, ch=0.1, fase=f8)
    for (y, campo, r, h) in ((1.35, E, 1.04, 0.2), (-1.35, E, 1.04, 0.2), (2.45, C, 1.12, 0.38), (-2.45, C, 1.12, 0.38),
                             (3.55, E, 1.0, 0.18), (-3.55, E, 1.0, 0.18), (3.15, A, 1.13, 0.05), (-3.15, A, 1.13, 0.05)):
        m.prisma_n(campo, (0, y, 0), 8, r, h, ch=min(0.06, h * 0.4), fase=f8)
    for y in (2.45, -2.45):
        for i in range(8):
            a = 2 * math.pi * i / 8
            d = np.array([math.cos(a), 0, math.sin(a)])
            Rf = np.stack([np.cross((0, 1, 0), d), (0, 1, 0), d], axis=1)
            m.caixa(C, d * 1.12 + np.array([0, y, 0]), (0.28, 0.045, 0.03), rot=Rf, op=SUBTRAIR)
            m.caixa(J, d * 1.1 + np.array([0, y, 0]), (0.27, 0.035, 0.02), rot=Rf)
    # cubo habitacional (onde chegam os raios), duas fileiras de janelas
    m.prisma_n(C, (0, 0, 0), 8, 1.95, 0.62, ch=0.16, fase=f8)
    m.prisma_n(E, (0, 0, 0), 8, 2.0, 0.05, fase=f8)
    for y in (-0.34, 0.34):
        for i in range(8):
            a = 2 * math.pi * i / 8
            d = np.array([math.cos(a), 0, math.sin(a)])
            Rf = np.stack([np.cross((0, 1, 0), d), (0, 1, 0), d], axis=1)
            p = d * 1.95 + np.array([0, y, 0])
            m.caixa(C, p, (0.62, 0.06, 0.04), rot=Rf, op=SUBTRAIR)
            m.caixa(J, p - d * 0.02, (0.6, 0.045, 0.02), rot=Rf, op=TEMP_INICIO)
            for j in range(-4, 5):
                m.caixa(J, p + Rf[:, 0] * j * 0.14, (0.012, 0.08, 0.06), rot=Rf, op=TEMP_SUBTRAIR)
            m.gravar(J)
    for i in range(4):
        a = 2 * math.pi * i / 4
        d = np.array([math.cos(a), 0, -math.sin(a)])
        Rf = np.stack([d, (0, 1, 0), np.cross(d, (0, 1, 0))], axis=1)
        m.bloco(E, d * 1.98, (0.12, 0.4, 0.4), ch=0.08, rot=Rf)
        m.parafusos(M, [d * 2.1 + np.array([0, y, z]) for y in (-0.3, 0.3) for z in (-0.3, 0.3)], r=0.025, h=0.015,
                    normal=tuple(d))
    for s in (-1, 1):
        for i in range(8):
            a = 2 * math.pi * (i + 0.5) / 8
            d = np.array([math.cos(a), 0, math.sin(a)])
            m.bloco(E, d * 1.3 + np.array([0, s * 0.68, 0]), (0.3, 0.06, 0.18), ch=0.02,
                    rot=np.stack([d, (0, 1, 0), np.cross(d, (0, 1, 0))], axis=1))
            m.grelha(E, d * 1.3 + np.array([0, s * 0.745, 0]), tuple(np.cross(d, (0, 1, 0))), tuple(d), 4, 0.1, 0.28, 0.035,
                     0.02)
    # anel de docas no topo: cubo octogonal com 4 braços de atracação
    m.prisma_n(C, (0, 4.6, 0), 8, 1.85, 0.26, ch=0.09, fase=f8)
    m.prisma_n(E, (0, 4.95, 0), 8, 1.25, 0.1, ch=0.04, fase=f8)
    m.prisma_n(A, (0, 4.6, 0), 8, 1.865, 0.04, fase=f8)
    for i in range(4):
        a = 2 * math.pi * (i + 0.5) / 4
        d = np.array([math.cos(a), 0, math.sin(a)])
        Rf = np.stack([d, (0, 1, 0), np.cross(d, (0, 1, 0))], axis=1)
        m.bloco(C, np.array([0, 4.6, 0]) + d * 2.25, (0.45, 0.16, 0.2), ch=0.05, rot=Rf)
        for s in (-1, 1):
            m.bloco(E, np.array([0, 4.6, 0]) + d * 2.72 + Rf[:, 2] * s * 0.2, (0.1, 0.2, 0.04), ch=0.02, rot=Rf)
        m.bloco(M, np.array([0, 4.6, 0]) + d * 2.72, (0.05, 0.12, 0.14), ch=0.02, rot=Rf)
        m.octaedro("luz_branca", np.array([0, 4.8, 0]) + d * 2.65, 0.05)
    # torre de comunicação: mastros treliçados e painéis de antena
    m.prisma_n(C, (0, 5.5, 0), 6, 0.45, 0.5, ch=0.08)
    for (x, z, h) in ((0.0, 0.0, 8.6), (0.35, 0.2, 7.2), (-0.3, -0.25, 6.8)):
        m.haste(M, (x, 5.9, z), (x, h, z), 0.04 if h > 8 else 0.025)
        for y in np.arange(6.4, h - 0.2, 0.5):
            m.viga(M, (x - 0.15, y, z), (x + 0.15, y, z), 0.02, 0.02)
        m.octaedro("luz_vermelha", (x, h + 0.06, z), 0.08)
    for (a_, y) in ((0.3, 6.2), (2.4, 6.6), (4.4, 6.0)):
        d = np.array([math.cos(a_), 0, math.sin(a_)])
        Rf = np.stack([np.cross((0, 1, 0), d), (0, 1, 0), d], axis=1)
        m.bloco(M, d * 0.62 + np.array([0, y, 0]), (0.16, 0.24, 0.02), ch=0.01, rot=Rf)
        m.grelha(M, d * 0.64 + np.array([0, y, 0]), (0, 1, 0), tuple(Rf[:, 0]), 4, 0.07, 0.4, 0.02, 0.008)
    # módulo-hangar embaixo, com bocas acesas
    m.bloco(C, (0, -5.0, 0), (1.65, 0.72, 1.65), ch=0.18)
    for s in (-1, 1):
        m.caixa(C, (0, -5.05, s * 1.65), (1.1, 0.45, 0.3), op=SUBTRAIR)
        m.bloco(E, (0, -5.05, s * 1.38), (1.12, 0.47, 0.05), ch=0.02)
        for x in (-0.75, -0.25, 0.25, 0.75):
            m.bloco(E, (x, -5.05, s * 1.55), (0.025, 0.45, 0.12), ch=0.01)
        m.caixa(J, (0, -5.47, s * 1.52), (1.0, 0.015, 0.1))
        m.caixa(J, (0, -4.63, s * 1.52), (1.0, 0.015, 0.1))
        for x in (-1.25, 1.25):
            m.bloco(E, (x, -5.05, s * 1.66), (0.12, 0.5, 0.03), ch=0.015)
            m.octaedro("luz_branca", (x, -4.5, s * 1.7), 0.04)
        m.bloco(A, (0, -4.45, s * 1.655), (1.2, 0.05, 0.012), ch=0.004)
        m.grelha(C, (s * 1.65, -5.0, 0), (0, 0, 1), (0, 1, 0), 6, 0.16, 1.6, 0.06, 0.03)
    m.prisma_n(E, (0, -4.15, 0), 8, 1.25, 0.14, ch=0.04, fase=f8)
    m.prisma_n(E, (0, -5.85, 0), 8, 1.1, 0.14, ch=0.04, fase=f8)
    m.haste(M, (0, -5.95, 0), (0, -8.3, 0), 0.05)
    for y in np.arange(-6.4, -8.0, -0.5):
        m.viga(M, (-0.18, y, 0), (0.18, y, 0), 0.02, 0.02)
    m.octaedro("luz_vermelha", (0, -8.38, 0), 0.08)
    # suportes das asas solares
    for (y, a) in ((3.2, 0), (3.2, 180), (-3.2, 90), (-3.2, 270)):
        d = np.array([math.cos(math.radians(a)), 0, -math.sin(math.radians(a))])
        Rf = np.stack([d, (0, 1, 0), np.cross(d, (0, 1, 0))], axis=1)
        m.bloco(E, np.array([0, y, 0]) + d * 1.05, (0.25, 0.22, 0.22), ch=0.05, rot=Rf)
        m.prisma_n(M, np.array([0, y, 0]) + d * 1.32, 8, 0.15, 0.06, ch=0.02,
                   rot=np.stack([(0, 1, 0), d, np.cross((0, 1, 0), d)], axis=1), fase=f8)
    return Peca("nucleo", m, (-3.1, -8.6, -3.1), (3.1, 8.85, 3.1), 0.026,
                {"casco": 18000, "escuro": 11000, "acento": 1200, "metal": 7000, "luz_janela": 2500, "luz_branca": 300,
                 "luz_vermelha": 150}, suav=1, angulo=32, h_conv=0.04, isolada=True)


def estacao_painel(danificado=False):
    """Asa solar: lança treliçada com duas folhas de células (cada uma
    em moldura chanfrada) e articulação na raiz."""
    m = Duro(["casco", "escuro", "celula", "metal"])
    C, E, M = "casco", "escuro", "metal"
    ex = rot_euler(z=90)
    rng = np.random.default_rng(7)
    m.viga(E, (1.4, 0, 0), (7.1, 0, 0), 0.1, 0.1, ch=0.025)
    for x in np.arange(1.8, 7.0, 0.52):
        m.bloco(M, (x, 0, 0), (0.03, 0.08, 0.08), ch=0.015)
    m.prisma_n(M, (1.4, 0, 0), 8, 0.15, 0.12, ch=0.03, rot=ex, fase=math.pi / 8)
    for s in (-1, 1):
        x0, x1 = 1.8, 7.0
        cx, hx = (x0 + x1) * 0.5, (x1 - x0) * 0.5
        cz = s * 0.85
        m.bloco(C, (cx, 0, cz), (hx, 0.03, 0.66), ch=0.012, op_gravar=False)
        m.caixa(C, (cx, 0, cz), (hx - 0.06, 0.1, 0.6), op=TEMP_SUBTRAIR)
        if danificado and s > 0:
            m.plano(C, unit((1, 0, -0.3)), (4.4, 0, 0), op=TEMP_INTERSECTAR)
        m.gravar(C)
        m.caixa("celula", (cx, 0, cz), (hx - 0.055, 0.016, 0.6), op=TEMP_INICIO)
        if danificado and s > 0:
            m.plano("celula", unit((1, 0, -0.3)), (4.3, 0, 0), op=TEMP_INTERSECTAR)
        m.gravar("celula")
        for i in range(1, 14):
            x = x0 + (x1 - x0) * i / 14
            m.caixa("celula", (x, 0, cz), (0.01, 0.05, 0.62), op=SUBTRAIR)
            m.caixa(C, (x, 0, cz), (0.012, 0.022, 0.6), op=TEMP_INICIO)
            if danificado and s > 0:
                m.plano(C, unit((1, 0, -0.3)), (4.3, 0, 0), op=TEMP_INTERSECTAR)
            m.gravar(C)
        for zz in (-0.3, 0.0, 0.3):
            m.caixa("celula", (cx, 0, cz + zz), (hx, 0.05, 0.008), op=SUBTRAIR)
        m.viga(E, (x0, 0, s * 0.14), (x1, 0, s * 0.14), 0.06, 0.05, ch=0.012)
        if danificado and s > 0:
            for j in range(7):
                p = (4.3 + rng.uniform(-0.3, 0.25), 0, cz + rng.uniform(-0.6, 0.6))
                m.caixa("celula", p, (0.12, 0.1, 0.08), rot=rot_euler(y=rng.uniform(0, 90)), op=SUBTRAIR)
            for j in range(4):
                p = np.array([4.9 + j * 0.45, rng.uniform(-0.4, 0.4), cz + rng.uniform(-0.5, 0.5)])
                m.bloco("celula", p, (rng.uniform(0.12, 0.25), 0.012, rng.uniform(0.1, 0.22)),
                        rot=rot_euler(*rng.uniform(0, 360, 3)))
    return Peca("painel_dan" if danificado else "painel", m, (1.1, -0.65, -1.65), (7.25, 0.65, 1.65), 0.014,
                {"casco": 3500, "escuro": 1500, "celula": 3000, "metal": 1200}, suav=1, angulo=30, h_conv=0.02,
                isolada=True)


# =============================================================================
#  O GRANDE SOLDADOR — imperador de Ferrum (chefe). Metros; frente = -Z.
#  Mesmos pivôs de Modelos.chefe_soldador(): cabeça, visor (núcleo),
#  chaminés-reator e maçaricos (pontos fracos), ombros e cotovelos (braços).
# =============================================================================
SOLD_CABECA = (0.0, 9.4, 0.0)
SOLD_VISOR = (0.0, 9.8, -3.1)           # cabeça + (0, 0,4, -3,1)
SOLD_CHAMINE = (8.8, 7.6, 1.2)
SOLD_OMBRO = (9.2, 1.5, -0.5)
SOLD_COTOVELO = (10.6, -5.1, -2.9)      # ombro + (1,4, -6,6, -2,4)
SOLD_MACARICO = (10.6, -6.3, -10.3)     # cotovelo + (0, -1,2, -7,4)
SOLD_PROPULSOR = (3.5, -9.0, 0.5)
SOLD_CAMPOS = ["casco", "escuro", "amarelo", "metal", "ouro", "brasa", "luz", "luz_azul", "luz_joia"]


def _faixa_perigo(m, Y, E, c, meia, rot=None, passo_f=0.9, ang=35):
    """Placa amarela com listras diagonais escuras (fendas secas)."""
    m.bloco(E, c, (meia[0] + 0.02, meia[1] + 0.02, meia[2] * 0.6), rot=rot)
    m.bloco(Y, c, meia, ch=min(meia[1], meia[2]) * 0.5, rot=rot)
    m.entrar(c, rot)
    n = int(meia[0] * 2 / passo_f) + 2
    for i in range(-n // 2, n // 2 + 1):
        m.caixa(Y, (i * passo_f, 0, 0), (passo_f * 0.25, meia[1] * 2.2, meia[2] * 2), rot=rot_euler(z=ang), op=SUBTRAIR)
    m.sair()


def soldador_tronco():
    m = Duro(SOLD_CAMPOS)
    C, E, Y, M, B = "casco", "escuro", "amarelo", "metal", "brasa"
    # peito colossal: bloco chanfrado afunilando para a cintura
    cortes = [(unit((1, -0.45, 0)), (6.2, -3.0, 0)), (unit((-1, -0.45, 0)), (-6.2, -3.0, 0)),
              (unit((0, 0.6, -1)), (0, 4.0, -4.0)), (unit((0, -0.55, -1)), (0, -3.5, -4.2)),
              (unit((0, 0.6, 1)), (0, 4.0, 4.0))]
    m.bloco(C, (0, 0.5, 0), (7.0, 5.0, 4.5), ch=0.7, cortes=cortes)
    # placas de blindagem em relevo no peito (dos dois lados da fornalha)
    for s in (-1, 1):
        m.bloco(C, (s * 5.1, 1.0, -4.45), (1.5, 2.6, 0.2), ch=0.14,
                cortes=[(unit((s, -0.45, 0)), (s * 6.2, -3.0, 0))])
        m.parafusos(M, [(s * 5.1 + x, y, -4.66) for x in (-1.25, 1.25) for y in (-1.2, 0.0, 1.2, 2.4)], r=0.09, h=0.05,
                    normal=(0, 0, -1))
        m.sulco(C, (s * 5.1, -1.6, -4.66), (s * 5.1, 3.6, -4.66), (0, 0, -1), 0.06, 0.05)
        # placas laterais com rebites
        m.bloco(C, (s * 6.95, 1.4, 0.2), (0.22, 2.4, 3.2), ch=0.14)
        m.parafusos(M, [(s * 7.18, y, z) for y in (-0.7, 3.5) for z in (-2.6, -1.3, 0.0, 1.3, 2.6)], r=0.08, h=0.05,
                    normal=(s, 0, 0))
        m.grelha(E, (s * 7.18, 1.4, 0.2), (0, 0, 1), (0, 1, 0), 6, 0.45, 2.6, 0.14, 0.1)
    # fornalha: boca recortada, moldura com rebites, grelha e brasa ao fundo
    m.caixa(C, (0, 0.3, -4.6), (3.4, 2.4, 0.75), op=SUBTRAIR)
    m.bloco(E, (0, 0.3, -4.55), (3.75, 2.75, 0.18), ch=0.1)
    m.caixa(E, (0, 0.3, -4.6), (3.4, 2.4, 0.4), op=SUBTRAIR)
    m.parafusos(M, [(x, y, -4.74) for x in np.linspace(-3.4, 3.4, 9) for y in (-2.55, 3.15)], r=0.08, h=0.05,
                normal=(0, 0, -1))
    for i in range(6):
        m.bloco(E, (0, -1.6 + i * 0.75, -4.3), (3.4, 0.13, 0.16), ch=0.05)
    for x in (-2.3, 0.0, 2.3):
        m.bloco(E, (x, 0.3, -4.2), (0.15, 2.4, 0.12), ch=0.05)
    m.bloco(B, (0, 0.3, -3.95), (3.4, 2.4, 0.12))
    for i in range(5):
        m.bloco(B, (-2.8 + i * 1.4, -1.9, -4.05), (0.45, 0.25, 0.2), ch=0.1, rot=rot_euler(y=20 * i, z=13 * i))
    # frisos amarelos e faixa de perigo
    m.bloco(Y, (0, 3.35, -4.56), (6.2, 0.2, 0.08), ch=0.05)
    _faixa_perigo(m, Y, E, (0, -2.85, -4.54), (5.0, 0.42, 0.1))
    # dorso: sulcos de painel e escotilhas
    for x in (-4.5, -1.5, 1.5, 4.5):
        m.sulco(C, (x, 5.52, -3.0), (x, 5.52, 3.0), (0, 1, 0), 0.07, 0.05)
    for s in (-1, 1):
        m.bloco(E, (s * 3.0, 5.55, 0.8), (1.1, 0.12, 1.4), ch=0.06)
        m.grelha(E, (s * 3.0, 5.67, 0.8), (1, 0, 0), (0, 0, 1), 5, 0.45, 1.8, 0.14, 0.08)
    # pescoço: coluna octogonal, colar amarelo, cabos para a cabeça
    m.prisma_n(E, (0, 6.3, 0.4), 8, 1.55, 0.95, ch=0.15, fase=math.pi / 8)
    m.prisma_n(Y, (0, 5.65, 0.4), 8, 1.95, 0.16, ch=0.06, fase=math.pi / 8)
    for x in np.linspace(-1.1, 1.1, 5):
        m.bloco(M, (x, 6.4, -1.15), (0.12, 0.7, 0.08), ch=0.03)
    for s in (-1, 1):
        m.cabo(M, [(s * 1.4, 5.6, 2.3), (s * 1.6, 6.6, 2.0), (s * 1.3, 7.6, 1.3)], 0.2)
        m.cabo(E, [(s * 0.7, 5.6, 2.5), (s * 0.8, 6.8, 2.2), (s * 0.6, 7.7, 1.6)], 0.16)
    # mochila-reator nas costas: blocos, grelhas e escapes
    m.bloco(C, (0, 1.2, 4.9), (4.6, 3.6, 0.85), ch=0.3)
    m.bloco(E, (0, 1.2, 5.78), (3.6, 2.8, 0.1), ch=0.05)
    for s in (-1, 1):
        m.grelha(E, (s * 2.2, 0.5, 5.9), (0, 1, 0), (1, 0, 0), 5, 0.3, 2.4, 0.12, 0.08)
        for x in (1.2, 2.6):
            m.prisma_n(E, (s * x, 5.0, 5.0), 8, 0.42, 0.9, ch=0.06, rot=rot_euler(x=-25), fase=math.pi / 8)
            m.prisma_n(M, (s * x, 5.55, 4.75), 8, 0.47, 0.12, ch=0.03, rot=rot_euler(x=-25), fase=math.pi / 8)
            m.cilindro(E, (s * x, 5.75, 4.66), 0.4, 0.28, rot=rot_euler(x=-25), op=SUBTRAIR)
            m.prisma_n(B, (s * x, 5.4, 4.83), 8, 0.3, 0.04, rot=rot_euler(x=-25), fase=math.pi / 8)
    # cintura segmentada e pistões
    for i, y in enumerate((-4.6, -5.3, -6.0)):
        m.bloco(E if i % 2 == 0 else C, (0, y, 0.3), (5.0 - 0.35 * i, 0.34, 3.6 - 0.2 * i), ch=0.12)
    for s in (-1, 1):
        for z in (-2.0, 2.4):
            m.pistao(E, M, (s * 5.0, -3.3, z), (s * 4.3, -6.9, z), 0.3)
    # pélvis/saia blindada e engates dos propulsores
    m.bloco(C, (0, -7.3, 0.5), (5.0, 0.9, 3.7), ch=0.35)
    m.bloco(E, (0, -7.3, -3.25), (4.2, 0.6, 0.1), ch=0.05)
    m.grelha(E, (0, -7.3, -3.36), (1, 0, 0), (0, 1, 0), 3, 0.3, 7.0, 0.08, 0.06)
    for s in (-1, 1):
        m.bloco(C, (s * 4.6, -7.6, -2.6), (0.7, 0.8, 1.0), ch=0.2, rot=rot_euler(z=-10 * s))
        m.bloco(Y, (s * 4.6, -6.85, -2.6), (0.72, 0.08, 1.02), ch=0.04, rot=rot_euler(z=-10 * s))
    return Peca("tronco", m, (-7.7, -8.4, -5.8), (7.7, 8.3, 6.4), 0.055,
                {"casco": 17000, "escuro": 13000, "amarelo": 3500, "metal": 4500, "brasa": 1200},
                suav=0, angulo=30, h_conv=0.12)


def soldador_ombreira():
    """Ombreira em lâminas sobrepostas (raiz; espelhada) com o berço da chaminé."""
    m = Duro(SOLD_CAMPOS)
    C, E, Y, M = "casco", "escuro", "amarelo", "metal"
    m.entrar((8.6, 3.7, 0.0), rot_euler(z=-12))
    m.bloco(C, (0, 0, 0), (2.4, 1.5, 3.3), ch=0.4, cortes=[(unit((1, 0.4, 0)), (2.1, 0.8, 0))])
    m.bloco(Y, (0, 1.52, 0), (2.3, 0.1, 3.25), ch=0.06)
    for z in (-2.2, -0.9, 0.4, 1.7):
        m.caixa(Y, (0.6, 1.6, z), (0.25, 0.3, 2.0), rot=rot_euler(y=45), op=SUBTRAIR)
    for i in range(3):
        m.bloco(C if i % 2 == 0 else E, (0.35 + 0.18 * i, -1.65 - 0.5 * i, 0.0), (2.25 - 0.12 * i, 0.24, 3.15 - 0.2 * i),
                ch=0.1, rot=rot_euler(z=-6 - 4 * i))
    m.parafusos(M, [(2.45, y, z) for y in (-0.6, 0.6) for z in np.linspace(-2.6, 2.6, 6)], r=0.08, h=0.05,
                normal=(1, 0, 0))
    m.sulco(C, (-2.4, 0.4, -3.32), (2.4, 0.4, -3.32), (0, 0, -1), 0.06, 0.05)
    m.sair()
    # berço da chaminé-reator
    x, y, z = SOLD_CHAMINE
    m.prisma_n(E, (x, 5.35, z), 8, 1.4, 0.45, ch=0.12, fase=math.pi / 8)
    m.prisma_n(M, (x, 5.85, z), 8, 1.25, 0.08, ch=0.03, fase=math.pi / 8)
    # mancal do ombro
    m.bloco(E, (7.4, 1.5, -0.5), (0.6, 1.5, 1.5), ch=0.3)
    return Peca("ombreira_d", m, (5.4, -0.6, -4.2), (11.6, 6.6, 4.2), 0.045,
                {"casco": 6000, "escuro": 3000, "amarelo": 1800, "metal": 1500}, espelho="ombreira_e",
                suav=0, angulo=30, h_conv=0.1)


def soldador_propulsor():
    m = Duro(SOLD_CAMPOS)
    E, M, B = "escuro", "metal", "brasa"
    x, y, z = SOLD_PROPULSOR
    m.prisma_n(E, (x, -8.5, z), 8, 1.2, 0.9, ch=0.18, fase=math.pi / 8)
    for yy in (-8.0, -8.6, -9.2):
        m.prisma_n(M, (x, yy, z), 8, 1.27, 0.07, ch=0.02, fase=math.pi / 8)
    m.prisma_n(M, (x, -9.95, z), 12, 1.05, 0.55, ch=0.04)
    m.cilindro(M, (x, -10.5, z), 0.7, 0.86, op=SUBTRAIR)
    for i in range(12):
        a = 2 * math.pi * (i + 0.5) / 12
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.regua(E, np.array([x, -10.15, z]) + d * 1.08, np.array([x, -10.75, z]) + d * 1.2, d, 0.42, 0.06, arred=0.01)
    m.prisma_n(B, (x, -9.75, z), 12, 0.86, 0.05)
    m.prisma_n(E, (x, -9.6, z), 6, 0.3, 0.12, ch=0.05)
    m.grelha(E, (x + 1.2, -8.5, z), (0, 0, 1), (0, 1, 0), 3, 0.35, 1.0, 0.1, 0.06)
    return Peca("propulsor_d", m, (x - 1.6, -11.0, z - 1.6), (x + 1.6, -7.3, z + 1.6), 0.035,
                {"escuro": 4000, "metal": 3000, "brasa": 200}, espelho="propulsor_e", suav=0, angulo=30, h_conv=0.08)


def soldador_cabeca():
    """Máscara de solda imperial: casco facetado em V, recesso do visor,
    respirador, dobradiças laterais e coroa de ouro com gema."""
    m = Duro(SOLD_CAMPOS)
    C, E, Y, M, O = "casco", "escuro", "amarelo", "metal", "ouro"
    cortes = [(unit((0.38, 0, -1)), (0, 0, -2.75)), (unit((-0.38, 0, -1)), (0, 0, -2.75)),
              (unit((0, -1, -0.75)), (0, -1.9, -2.3)), (unit((0, 1, -0.45)), (0, 2.1, -2.2))]
    m.bloco(C, (0, 0, 0.3), (3.2, 2.5, 2.9), ch=0.55, cortes=cortes)
    # recesso do visor (o visor é o núcleo, em pivô próprio)
    m.caixa(C, (0, 0.4, -3.0), (2.55, 0.78, 0.75), op=SUBTRAIR)
    m.bloco(E, (0, 0.4, -2.45), (2.6, 0.85, 0.12), ch=0.05)
    m.parafusos(M, [(x, y, -2.95) for x in np.linspace(-2.3, 2.3, 6) for y in (1.32, -0.52)], r=0.07, h=0.05,
                normal=(0, 0, -1))
    # respirador: placa com fendas e dois filtros octogonais
    m.bloco(E, (0, -1.25, -2.65), (1.35, 0.55, 0.3), ch=0.12)
    m.grelha(E, (0, -1.25, -2.96), (1, 0, 0), (0, 1, 0), 5, 0.19, 2.2, 0.08, 0.08)
    for s in (-1, 1):
        m.prisma_n(E, (s * 1.85, -1.35, -2.2), 8, 0.42, 0.28, ch=0.08, rot=rot_euler(x=90, y=-22 * s), fase=math.pi / 8)
        m.prisma_n(M, (s * 1.95, -1.35, -2.42), 8, 0.3, 0.08, ch=0.02, rot=rot_euler(x=90, y=-22 * s), fase=math.pi / 8)
    # dobradiças laterais da máscara
    for s in (-1, 1):
        m.prisma_n(E, (s * 3.25, 0.2, 0.3), 8, 0.95, 0.22, ch=0.08, rot=rot_euler(z=90), fase=math.pi / 8)
        m.prisma_n(M, (s * 3.5, 0.2, 0.3), 6, 0.38, 0.1, ch=0.04, rot=rot_euler(z=90))
        m.bloco(C, (s * 3.0, -0.9, 1.6), (0.35, 1.1, 1.0), ch=0.15)
        m.sulco(C, (s * 3.2, 1.6, -2.0), (s * 3.2, 1.6, 2.8), (s, 0, 0), 0.06, 0.05)
    # crista dorsal e sulcos
    m.bloco(C, (0, 2.55, 0.9), (0.35, 0.3, 2.0), ch=0.15)
    for z in (-0.6, 0.8, 2.2):
        m.sulco(C, (-3.0, 2.52, z), (3.0, 2.52, z), (0, 1, 0), 0.06, 0.05)
    # coroa imperial: aro facetado com 7 pontas em losango e gema vermelha
    m.prisma_n(O, (0, 2.65, 0.3), 8, 2.75, 0.32, ch=0.1, fase=math.pi / 8)
    m.prisma_n(E, (0, 2.68, 0.3), 8, 2.45, 0.36, fase=math.pi / 8)
    for i in range(7):
        a = math.radians(-66 + i * 22)
        h = 2.5 if i == 3 else (1.8 if i in (2, 4) else 1.35)
        b = np.array([math.sin(a) * 2.6, 2.8, -math.cos(a) * 2.3 + 0.3])
        m.lamina(O, b, b + np.array([math.sin(a) * 0.25, h, -math.cos(a) * 0.25]), 0.36, 0.2, (math.cos(a), 0, math.sin(a)))
    m.octaedro("luz_joia", (0, 2.75, -2.15), 0.34, rot=rot_euler(x=90))
    m.bloco(O, (0, 2.75, -2.0), (0.5, 0.5, 0.1), ch=0.12, rot=rot_euler(z=45))
    return Peca("cabeca", m, (-3.9, -2.4, -3.5), (3.9, 5.8, 3.6), 0.032,
                {"casco": 11000, "escuro": 6500, "metal": 2500, "ouro": 5000, "luz_joia": 100},
                origem=SOLD_CABECA, suav=0, angulo=30, h_conv=0.08)


def soldador_visor():
    m = Duro(SOLD_CAMPOS)
    E, L = "escuro", "luz"
    m.bloco(L, (0, 0, 0.35), (2.45, 0.7, 0.06))
    for y in (-0.36, 0.0, 0.36):
        m.bloco(E, (0, y, 0.18), (2.45, 0.06, 0.1), ch=0.03)
    for x in (-1.25, 1.25):
        m.bloco(E, (x, 0, 0.2), (0.07, 0.7, 0.1), ch=0.03)
    return Peca("visor", m, (-2.7, -0.9, -0.1), (2.7, 0.9, 0.6), 0.02, {"escuro": 2500, "luz": 200},
                origem=SOLD_VISOR, suav=0, angulo=30, h_conv=0.04)


def soldador_chamine():
    """Chaminé-reator (ponto fraco): pilha octogonal com faixa de perigo,
    nervuras, fendas acesas e grelha incandescente no topo."""
    m = Duro(SOLD_CAMPOS)
    C, E, Y, M, B = "casco", "escuro", "amarelo", "metal", "brasa"
    f8 = math.pi / 8
    m.prisma_n(E, (0, -0.1, 0), 8, 1.0, 1.9, ch=0.08, fase=f8)
    m.prisma_n(E, (0, 0.6, 0), 8, 1.04, 0.36, fase=f8)
    m.prisma_n(Y, (0, 0.6, 0), 8, 1.1, 0.33, ch=0.04, fase=f8)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = np.array([math.cos(a), 0, math.sin(a)])
        Rf = np.stack([np.cross((0, 1, 0), d), (0, 1, 0), d], axis=1)
        m.caixa(Y, d * 1.1 + np.array([0, 0.6, 0]), (0.1, 0.6, 0.12), rot=Rf @ rot_euler(z=40), op=SUBTRAIR)
        a2 = a + math.pi / 8
        d2 = np.array([math.cos(a2), 0, math.sin(a2)])
        m.bloco(M, d2 * 1.02 + np.array([0, -0.6, 0]), (0.07, 1.1, 0.07), ch=0.025)
        # fendas acesas no alto
        Rf2 = np.stack([np.cross((0, 1, 0), d), (0, 1, 0), d], axis=1)
        m.caixa(E, d * 1.0 + np.array([0, 1.35, 0]), (0.22, 0.28, 0.08), rot=Rf2, op=SUBTRAIR)
        m.caixa(B, d * 0.93 + np.array([0, 1.35, 0]), (0.2, 0.26, 0.03), rot=Rf2)
    m.prisma_n(C, (0, 1.95, 0), 8, 1.25, 0.2, ch=0.08, fase=f8)
    m.cilindro(C, (0, 2.1, 0), 0.2, 0.92, op=SUBTRAIR)
    m.prisma_n(B, (0, 1.95, 0), 8, 0.9, 0.05, fase=f8)
    for x in (-0.45, 0.0, 0.45):
        m.bloco(M, (x, 2.05, 0), (0.06, 0.08, 0.92), ch=0.02)
    m.bloco(M, (0, 2.05, 0), (0.92, 0.08, 0.06), ch=0.02)
    m.prisma_n(M, (0, -1.95, 0), 8, 1.15, 0.12, ch=0.04, fase=f8)
    m.parafusos(M, [(math.cos(a) * 1.2, -1.82, math.sin(a) * 1.2) for a in np.linspace(0, 2 * math.pi, 12, endpoint=False)],
                r=0.06, h=0.04)
    return Peca("chamine_d", m, (-1.5, -2.3, -1.5), (1.5, 2.4, 1.5), 0.025,
                {"casco": 2000, "escuro": 3000, "amarelo": 1000, "metal": 2500, "brasa": 300},
                origem=SOLD_CHAMINE, espelho="chamine_e", suav=0, angulo=30, h_conv=0.06)


def soldador_ombro():
    """Ombro (mancal octogonal) e braço blindado com pistões até o cotovelo."""
    m = Duro(SOLD_CAMPOS)
    C, E, Y, M = "casco", "escuro", "amarelo", "metal"
    ex = rot_euler(z=90)
    m.prisma_n(E, (0, 0, 0), 8, 1.45, 0.95, ch=0.14, rot=ex, fase=math.pi / 8)
    m.prisma_n(M, (1.0, 0, 0), 8, 0.95, 0.12, ch=0.04, rot=ex, fase=math.pi / 8)
    m.parafusos(M, [(1.12, math.cos(a) * 0.7, math.sin(a) * 0.7) for a in np.linspace(0, 2 * math.pi, 8, endpoint=False)],
                r=0.07, h=0.04, normal=(1, 0, 0))
    cot = np.array([1.4, -6.6, -2.4])
    d = unit(cot)
    Rb = sdf.base_y(-d, (1, 0, 0))
    mid = cot * 0.5
    m.bloco(C, mid, (1.2, 2.45, 1.2), ch=0.25, rot=Rb)
    m.entrar(mid, Rb)
    m.bloco(Y, (1.22, 0.9, 0), (0.07, 0.95, 0.95), ch=0.04)
    m.bloco(C, (0, -0.3, -1.25), (0.9, 1.6, 0.12), ch=0.06)
    m.parafusos(M, [(1.27, y, z) for y in (-1.8, -0.4) for z in (-0.8, 0.8)], r=0.07, h=0.04, normal=(1, 0, 0))
    m.sulco(C, (-1.3, -0.3, 1.2), (1.3, -0.3, 1.2), (0, 0, 1), 0.06, 0.05)
    m.sair()
    lado = np.cross(d, (0, 0, 1))
    for s in (-1, 1):
        a = np.array([0.0, -1.0, 0.0]) + lado * 1.25 * s + np.array([0, 0, 0.9])
        b = cot * 0.85 + lado * 1.05 * s + np.array([0, 0, 0.9])
        m.pistao(E, M, a, b, 0.26)
    m.cabo(M, [(-0.6, -0.8, 1.0), (-0.3, -3.5, 0.9), (0.7, -6.0, -1.2)], 0.14)
    return Peca("ombro_d", m, (-1.9, -7.4, -3.4), (2.6, 1.7, 1.8), 0.035,
                {"casco": 4500, "escuro": 3000, "amarelo": 600, "metal": 2500},
                origem=SOLD_OMBRO, espelho="ombro_e", suav=0, angulo=30, h_conv=0.08)


def soldador_cotovelo():
    """Cotovelo e antebraço com cilindros de gás e mangueiras para o maçarico."""
    m = Duro(SOLD_CAMPOS)
    C, E, Y, M = "casco", "escuro", "amarelo", "metal"
    ex = rot_euler(z=90)
    m.prisma_n(E, (0, 0, 0), 8, 1.15, 0.85, ch=0.12, rot=ex, fase=math.pi / 8)
    m.prisma_n(M, (0.9, 0, 0), 8, 0.7, 0.1, ch=0.03, rot=ex, fase=math.pi / 8)
    m.prisma_n(M, (-0.9, 0, 0), 8, 0.7, 0.1, ch=0.03, rot=ex, fase=math.pi / 8)
    mac = np.array([0.0, -1.2, -7.4])
    d = unit(mac)
    Rb = sdf.base_y(d, (1, 0, 0))
    mid = mac * 0.49
    m.bloco(C, mid, (1.1, 2.9, 1.1), ch=0.22, rot=Rb)
    m.entrar(mid, Rb)
    _faixa_perigo(m, Y, E, (0, 0.2, 1.12), (0.85, 2.2, 0.06), rot=rot_euler(x=90, y=90), passo_f=0.7)
    m.bloco(E, (0, 2.6, 0), (1.18, 0.25, 1.18), ch=0.08)
    m.bloco(E, (0, -2.3, 0), (1.18, 0.2, 1.18), ch=0.08)
    for s in (-1, 1):
        # cilindros de gás octogonais com cintas
        m.prisma_n(M, (s * 1.45, 0.2, -0.4), 8, 0.42, 1.8, ch=0.2, fase=math.pi / 8)
        for yy in (-1.0, 1.2):
            m.prisma_n(E, (s * 1.45, yy, -0.4), 8, 0.47, 0.08, fase=math.pi / 8)
        m.parafusos(M, [(s * 1.18, y, z) for y in (-1.8, 1.8) for z in (-0.7, 0.7)], r=0.07, h=0.04, normal=(s, 0, 0))
    m.sair()
    for s in (-1, 1):
        p0 = np.array([s * 1.45, 0, 0])
        m.cabo(E, [mid + Rb @ (np.array([s * 1.45, 2.05, -0.4])), mid + Rb @ np.array([s * 0.9, 3.2, -0.9]),
                   mac + np.array([s * 0.5, 0.6, 1.4])], 0.13)
    m.pistao(E, M, (0, -1.0, 0.6), mid + Rb @ np.array([0, 0.5, -1.25]), 0.24)
    return Peca("cotovelo_d", m, (-2.3, -2.6, -7.3), (2.3, 1.6, 1.5), 0.035,
                {"casco": 4000, "escuro": 3000, "amarelo": 1000, "metal": 3000},
                origem=SOLD_COTOVELO, espelho="cotovelo_e", suav=0, angulo=30, h_conv=0.08)


def soldador_macarico():
    """Maçarico (ponto fraco): corpo octogonal com aletas, bico escalonado
    e anel de plasma aceso na ponta (frente = -Z)."""
    m = Duro(SOLD_CAMPOS)
    C, E, M, Y = "casco", "escuro", "metal", "amarelo"
    ez = rot_euler(x=90)
    f8 = math.pi / 8
    m.prisma_n(E, (0, 0, 0.3), 8, 0.8, 0.95, ch=0.12, rot=ez, fase=f8)
    for z in np.arange(-0.45, 0.9, 0.22):
        m.prisma_n(M, (0, 0, z), 8, 0.95, 0.04, ch=0.015, rot=ez, fase=f8)
    m.prisma_n(Y, (0, 0, 1.05), 8, 0.86, 0.12, ch=0.04, rot=ez, fase=f8)
    m.prisma_n(M, (0, 0, -0.95), 8, 0.62, 0.3, ch=0.08, rot=ez, fase=f8)
    m.prisma_n(M, (0, 0, -1.45), 8, 0.47, 0.25, ch=0.06, rot=ez, fase=f8)
    m.prisma_n(E, (0, 0, -1.8), 8, 0.38, 0.12, ch=0.04, rot=ez, fase=f8)
    m.cilindro(M, (0, 0, -1.8), 0.4, 0.22, rot=ez, op=SUBTRAIR)
    m.cilindro(E, (0, 0, -1.8), 0.4, 0.22, rot=ez, op=SUBTRAIR)
    m.prisma_n("luz_azul", (0, 0, -1.55), 8, 0.22, 0.03, rot=ez, fase=f8)
    for i in range(4):
        a = math.radians(45 + 90 * i)
        d = np.array([math.cos(a), math.sin(a), 0])
        m.regua(E, d * 0.62 + np.array([0, 0, -0.65]), d * 0.4 + np.array([0, 0, -1.65]), d, 0.1, 0.12, arred=0.01)
    m.bloco(C, (0, 0.85, 0.5), (0.35, 0.2, 0.6), ch=0.08)
    return Peca("macarico_d", m, (-1.2, -1.2, -2.2), (1.2, 1.3, 1.4), 0.022,
                {"casco": 1200, "escuro": 2800, "metal": 3500, "amarelo": 600, "luz_azul": 120},
                origem=SOLD_MACARICO, espelho="macarico_e", suav=0, angulo=30, h_conv=0.05)


# =============================================================================
#  CABINE DA X-1 — cabine panorâmica de caça moderno (vista em primeira
#  pessoa). Metros; origem nos olhos do piloto, olhando para -Z, +X à direita.
#  Canopi em bolha facetada: colunas dianteiras bem abertas para os lados,
#  arco alto (só uma moldura fina no alto da tela) e o centro da vista limpo.
#  Painel baixo e largo (borda da viseira ~19° abaixo do centro da vista), em
#  facetas que abraçam o piloto: radar no centro com a placa do emblema da TEG
#  em cima, duas telas multifunção, duas telas externas e as asas com chaves;
#  consoles laterais com o manche lateral (direita) e a manete (esquerda).
#  Telas, vidro do canopi e emblema entram no jogo (ModelosNaves.cabine_interior
#  e Cabine) nos referenciais que cabine_referenciais() imprime (copie para
#  ModelosNaves.TELAS se mudar a geometria).
# =============================================================================
CAB_TAU = 28.0          # inclinação das faces do painel (topo afastado do piloto)
CAB_ALFA = 26.0         # caimento do tampo da viseira para a frente (some atrás da borda)
CAB_LABIO_Y = -0.245    # altura da borda da viseira
CAB_VIS_E = 0.03        # espessura da viseira na borda
CAB_RECUO = 0.018       # faces do painel recuadas sob a viseira
CAB_FUNDO_Y = -0.68     # base do painel (fora da vista)
CAB_X_LADO = 0.88       # parede lateral da cabine
_CAB_LABIO_D = [(0.165, -0.735), (0.425, -0.685), (0.625, -0.585), (0.735, -0.455)]
CAB_LABIO = [(-x, z) for (x, z) in reversed(_CAB_LABIO_D)] + _CAB_LABIO_D
CAB_FACE = {"asa_e": 0, "ext_e": 1, "mfd_e": 2, "centro": 3, "mfd_d": 4, "ext_d": 5, "asa_d": 6}
# telas: faceta, centro (u, v) no plano da faceta, tamanho (l, a). O vidro da
# tela fica CAB_TELA_W à frente da face (moldura saliente CAB_MOLDURA_W, com rebaixo).
CAB_TELA_W = 0.006
CAB_MOLDURA_W = 0.01
CAB_TELAS = {"tela_cen": ("centro", (0.0, -0.188), (0.155, 0.155)),
             "tela_esq": ("mfd_e", (0.0, -0.096), (0.21, 0.15)),
             "tela_dir": ("mfd_d", (0.0, -0.096), (0.21, 0.15)),
             "tela_sis": ("ext_e", (0.0, -0.088), (0.165, 0.125)),
             "tela_nav": ("ext_d", (0.0, -0.088), (0.165, 0.125))}
CAB_EMBLEMA = ("centro", (0.0, -0.05), 0.078)   # placa octogonal; o emblema vai CAB_PLACA_W à frente
CAB_PLACA_W = 0.0092
CAB_MANCHE = (0.5, -0.43, -0.4)      # pivô do manche lateral (direita)
CAB_MANETE = (-0.5, -0.42, -0.385)   # pivô da manete (esquerda)
CAB_CONSOLE_Y = -0.43                # tampo dos consoles laterais
# canopi (lado direito; o esquerdo é o espelho). O vidro (no jogo) passa por fora.
CAB_COLUNA = [(0.80, -0.30, -0.715), (0.79, -0.03, -0.675), (0.745, 0.19, -0.595), (0.655, 0.36, -0.495)]
CAB_ARCO = [(0.655, 0.36, -0.495), (0.43, 0.40, -0.505), (0.0, 0.41, -0.51)]
CAB_SOLEIRA = [(0.80, -0.30, -0.715), (0.845, -0.285, -0.35), (0.85, -0.27, 0.15)]
CAB_TRILHO = [(0.655, 0.36, -0.495), (0.6, 0.45, -0.15), (0.5, 0.47, 0.2)]
CAB_BASE_VIDRO = [(0.80, -0.30, -0.715), (0.55, -0.40, -0.95), (0.0, -0.42, -1.05)]
CAB_CAMPOS = ["estrutura", "painel", "painel_claro", "acento", "metal", "borracha", "branco", "luz_verde",
              "luz_ambar", "luz_vermelha", "luz_azul", "luz_branca"]
_CAB_UP = np.array([0.0, 1.0, 0.0])
_CAB_RX90 = rot_euler(x=90)          # eixo Y local -> Z (para prismas deitados na face)


def _cab_seg(i):
    """Segmento i da borda da viseira (planta), na altura da borda.
    Devolve a, b, X (ao longo) e nh (horizontal, para o piloto)."""
    a = np.array([CAB_LABIO[i][0], CAB_LABIO_Y, CAB_LABIO[i][1]])
    b = np.array([CAB_LABIO[i + 1][0], CAB_LABIO_Y, CAB_LABIO[i + 1][1]])
    X = unit(b - a)
    return a, b, X, np.array([-X[2], 0.0, X[0]])


def _cab_pontas(i):
    """Planos das pontas do segmento i: meia-esquadria vertical nas juntas
    (as faces vizinhas se encontram nela sem degrau); nas asas, a parede."""
    a, b, X, nh = _cab_seg(i)
    n = len(CAB_LABIO) - 1
    ini = (-unit(_cab_seg(i - 1)[2] + X), a) if i > 0 else ((-1.0, 0.0, 0.0), (-CAB_X_LADO, 0.0, 0.0))
    fim = (unit(_cab_seg(i + 1)[2] + X), b) if i < n - 1 else ((1.0, 0.0, 0.0), (CAB_X_LADO, 0.0, 0.0))
    return [ini, fim]


def _cab_tampo(i):
    """Tampo da viseira: contém a borda e cai para a frente (CAB_ALFA, mais
    que o raio de visão), então some atrás da borda."""
    a, b, X, nh = _cab_seg(i)
    al = math.radians(CAB_ALFA)
    return (_CAB_UP * math.cos(al) - nh * math.sin(al), a)


def _cab_chanfro(p1, p2, d):
    """Plano de chanfro plano (45° entre as duas faces) na aresta comum de
    dois semiespaços (normal para fora, ponto), cortando d para dentro."""
    n1 = unit(p1[0])
    n2 = unit(p2[0])
    h = n1.dot(np.array(p1[1], float)) + n2.dot(np.array(p2[1], float))
    s = n1 + n2
    L = np.linalg.norm(s)
    u = s / L
    return (u, u * (h / L - d))


def _cab_convexo(m, campo, planos, c, meia, rot=None, k=0.0):
    """Sólido convexo: caixa envolvente cortada pelos semiespaços."""
    m.caixa(campo, c, meia, rot=rot, op=TEMP_INICIO)
    for n, q in planos:
        m.plano(campo, n, q, op=TEMP_INTERSECTAR)
    m.gravar(campo, k)


def cabine_faceta(face):
    """Referencial da faceta do painel: origem no meio da aresta de cima da
    face (sob a viseira), X ao longo da borda, Y subindo pela face (que se
    inclina para longe do piloto), Z saindo da face para o piloto."""
    i = CAB_FACE[face] if isinstance(face, str) else face
    a, b, X, nh = _cab_seg(i)
    t = math.radians(CAB_TAU)
    Z = nh * math.cos(t) + _CAB_UP * math.sin(t)
    Y = np.cross(Z, X)
    O = (a + b) * 0.5 - nh * CAB_RECUO
    O[1] = CAB_LABIO_Y - CAB_VIS_E
    return O, np.stack([X, Y, Z], axis=1), float(np.linalg.norm(b - a))


def _cab_euler(R):
    """Ângulos (graus, ordem YXZ do Godot) de uma base sem rolagem."""
    Z = R[:, 2]
    return (-math.degrees(math.asin(np.clip(Z[1], -1, 1))), math.degrees(math.atan2(Z[0], Z[2])), 0.0)


def cabine_referenciais(imprimir=False):
    """Pivôs das telas (no plano do vidro, +Z para o piloto), da placa do
    emblema e da faixa de alerta, para o jogo."""
    out = {}
    for nome, (face, (u, v), tam) in CAB_TELAS.items():
        O, R, _ = cabine_faceta(face)
        out[nome] = (O + R @ np.array([u, v, CAB_TELA_W]), _cab_euler(R), tam)
    face, (u, v), tam = CAB_EMBLEMA
    O, R, _ = cabine_faceta(face)
    out["emblema"] = (O + R @ np.array([u, v, CAB_PLACA_W]), _cab_euler(R), (tam, tam))
    a, b, X, nh = _cab_seg(CAB_FACE["centro"])
    out["alerta"] = ((a + b) * 0.5 - nh * 0.0025 - _CAB_UP * (CAB_VIS_E * 0.5), (0.0, 0.0, 0.0), (0.25, 0.008))
    if imprimir:
        for k, (p, r, t) in out.items():
            print('    "%s": [Vector3(%.4f, %.4f, %.4f), Vector3(%.2f, %.2f, 0), Vector2(%.3f, %.3f)],'
                  % (k, p[0], p[1], p[2], r[0], r[1], t[0], t[1]))
    return out


def _cab_moldura_tela(m, u, v, w_, h_, teclas_lado, teclas_baixo):
    """Moldura saliente de tela (no referencial da faceta): rebaixo do vidro,
    teclas de função em volta, parafusos e filete de identificação."""
    P2, M, B = "painel_claro", "metal", "branco"
    bw, bh = w_ * 0.5 + 0.02, h_ * 0.5 + 0.018
    W = CAB_MOLDURA_W
    m.bloco(P2, (u, v, W * 0.5 - 0.003), (bw, bh, W * 0.5 + 0.003), ch=0.003)
    m.caixa(P2, (u, v, CAB_TELA_W + 0.01), (w_ * 0.5 + 0.0015, h_ * 0.5 + 0.0015, 0.01), op=SUBTRAIR)
    for j in range(teclas_baixo):
        x = u + (j - (teclas_baixo - 1) * 0.5) * (w_ / teclas_baixo)
        m.bloco(M, (x, v - h_ * 0.5 - 0.009, W + 0.001), (0.0068, 0.0042, 0.0025), ch=0.0012)
    for s in (-1, 1):
        for j in range(teclas_lado):
            y = v + (j - (teclas_lado - 1) * 0.5) * (h_ / (teclas_lado + 0.6))
            m.bloco(M, (u + s * (w_ * 0.5 + 0.01), y, W + 0.001), (0.0042, 0.0062, 0.0025), ch=0.0012)
        for y in (v - bh + 0.0055, v + bh - 0.0055):
            m.prisma_n(M, (u + s * (bw - 0.0055), y, W + 0.0004), 6, 0.0032, 0.0014, ch=0.0006, rot=_CAB_RX90)
    m.bloco(B, (u - w_ * 0.5 + 0.022, v + h_ * 0.5 + 0.009, W + 0.0003), (0.02, 0.0016, 0.0008))


def _cab_botao(m, campo, p, r, alto, luz=None):
    """Botão giratório octogonal na face (eixo Z local), com marca acesa."""
    m.prisma_n("painel_claro", (p[0], p[1], 0.003), 8, r * 1.35, 0.003, ch=0.0012, rot=_CAB_RX90)
    m.prisma_n(campo, (p[0], p[1], 0.006 + alto * 0.5), 8, r, alto * 0.5, ch=r * 0.25, rot=_CAB_RX90)
    if luz:
        m.caixa(luz, (p[0], p[1] + r * 0.55, 0.006 + alto + 0.0004), (r * 0.12, r * 0.32, 0.0006))


def _cab_chave(m, p, cor):
    """Chave de alavanca com guarda e lâmpada de estado (na face)."""
    P2, M = "painel_claro", "metal"
    m.bloco(P2, (p[0], p[1], 0.003), (0.011, 0.016, 0.004), ch=0.0015)
    m.viga(M, (p[0], p[1], 0.006), (p[0], p[1] + 0.008, 0.02), 0.0042, 0.0042, normal=(1, 0, 0), ch=0.0009)
    for s in (-1, 1):
        m.bloco(P2, (p[0] + s * 0.0085, p[1] + 0.002, 0.012), (0.0016, 0.012, 0.007), ch=0.0008)
    m.caixa(cor, (p[0], p[1] - 0.024, 0.0045), (0.006, 0.0028, 0.0012))
    m.caixa("branco", (p[0], p[1] + 0.024, 0.0042), (0.007, 0.0012, 0.0006))


def cabine_painel():
    """Painel principal: facetas inclinadas em meia-esquadria sob a viseira
    (borda com chanfros, faixa laranja e a fenda da luz de alerta), molduras
    das cinco telas com teclas de função, placa octogonal do emblema da TEG
    com filetes laranja e brancos, lâmpadas, botões, chaves e grelhas."""
    m = Duro(CAB_CAMPOS)
    P, P2, A, M, B = "painel", "painel_claro", "acento", "metal", "branco"
    n = len(CAB_LABIO) - 1
    for i in range(n):
        a, b, X, nh = _cab_seg(i)
        O, R, L = cabine_faceta(i)
        Rs = np.stack([X, _CAB_UP, nh], axis=1)
        mid = (a + b) * 0.5
        ext = 0.26 if i in (0, n - 1) else 0.04
        pontas = _cab_pontas(i)
        tampo = _cab_tampo(i)
        # corpo: face inclinada recuada, tampo caído, fundo e costas
        face = (R[:, 2], O)
        _cab_convexo(m, P, [face, tampo, ((0, -1.0, 0), (0, CAB_FUNDO_Y, 0)), (-nh, O - nh * 0.2)] + pontas,
                     mid + _CAB_UP * ((CAB_FUNDO_Y - CAB_LABIO_Y) * 0.5), (L * 0.5 + ext, 0.25, 0.3), rot=Rs)
        # viseira: borda saliente com as duas quinas chanfradas
        frente = (nh, a)
        baixo = ((0, -1.0, 0), a - _CAB_UP * CAB_VIS_E)
        _cab_convexo(m, P, [frente, tampo, baixo, (-nh, a - nh * 0.1)] + pontas +
                     [_cab_chanfro(frente, tampo, 0.0045), _cab_chanfro(frente, baixo, 0.003)],
                     mid - nh * 0.05, (L * 0.5 + ext, 0.06, 0.08), rot=Rs)
        # frente da borda: faixa laranja (no centro, a fenda da luz de alerta)
        m.entrar(mid, Rs)
        if i == CAB_FACE["centro"]:
            m.caixa(P, (0, -CAB_VIS_E * 0.5, 0.0), (0.126, 0.0047, 0.0045), op=SUBTRAIR)
            for s in (-1, 1):
                m.bloco(A, (s * 0.148, -CAB_VIS_E * 0.5, 0.0006), (0.012, 0.003, 0.0015), ch=0.0008)
        else:
            ue = 0.0 if ext < 0.1 else (ext - 0.04) * 0.5 * (1 if i == n - 1 else -1)
            m.bloco(A, (ue, -CAB_VIS_E * 0.5, 0.0006), (L * 0.5 - 0.012 + abs(ue), 0.003, 0.0015), ch=0.0008)
        m.sair()
        # detalhes no plano da face (u ao longo, v subindo, w para o piloto)
        m.entrar(O, R)
        for s in (-1, 1):   # parafusos nas pontas da face, logo abaixo da viseira
            m.prisma_n(M, (s * (L * 0.5 - 0.016), -0.012, 0.0008), 6, 0.0032, 0.0014, ch=0.0007, rot=_CAB_RX90)
        m.sulco(P, (-L * 0.5, -0.29, 0.0), (L * 0.5, -0.29, 0.0), (0, 0, 1), largura=0.005, prof=0.004)
        if i == CAB_FACE["centro"]:
            (_, (u, ve), tam) = CAB_EMBLEMA
            # placa do emblema: octógono claro sobre aro laranja, filetes de libré
            m.prisma_n(A, (u, ve, 0.0025), 8, tam * 0.5 + 0.0075, 0.0035, ch=0.0015, rot=_CAB_RX90)
            m.prisma_n(P2, (u, ve, 0.0045), 8, tam * 0.5 + 0.0025, 0.004, ch=0.002, rot=_CAB_RX90)
            for s in (-1, 1):
                x0 = tam * 0.5 + 0.016
                m.bloco(A, (s * (x0 + 0.03), ve + 0.006, 0.0012), (0.03, 0.0034, 0.0022), ch=0.0009,
                        cortes=[((s * 0.7071, -0.7071, 0), (s * 0.024, 0.0034, 0.0))])
                m.bloco(B, (s * (x0 + 0.024), ve - 0.0035, 0.0012), (0.024, 0.0016, 0.0022), ch=0.0006)
                m.prisma_n(M, (s * (x0 - 0.007), ve + 0.0013, 0.0012), 6, 0.0032, 0.0016, ch=0.0007, rot=_CAB_RX90)
            # radar: moldura, botões de alcance e teclas
            (_, (u, v), (w_, h_)) = CAB_TELAS["tela_cen"]
            _cab_moldura_tela(m, u, v, w_, h_, 3, 0)
            for s in (-1, 1):
                _cab_botao(m, M, (s * 0.128, v - h_ * 0.5 + 0.004), 0.0085, 0.01, "luz_azul" if s < 0 else "luz_verde")
                _cab_botao(m, M, (s * 0.128, v + h_ * 0.5 - 0.016), 0.0065, 0.008)
            m.grelha(P, (0.0, -0.33, 0.0), (1, 0, 0), (0, 1, 0), 4, 0.011, 0.17, 0.0045, 0.006)
        for nome, (face, (u, v), (w_, h_)) in CAB_TELAS.items():
            if CAB_FACE[face] != i or nome == "tela_cen":
                continue
            mfd = face.startswith("mfd")
            _cab_moldura_tela(m, u, v, w_, h_, 4 if mfd else 3, 5 if mfd else 4)
            yb = v - h_ * 0.5 - 0.018 - 0.016
            if mfd:   # fileira de lâmpadas de estado sob a tela
                cores = ["luz_verde", P2, "luz_ambar", "luz_azul", P2, "luz_verde"]
                for j, c in enumerate(cores):
                    x = u + (j - 2.5) * 0.031
                    m.bloco(P2, (x, yb, 0.0025), (0.012, 0.0055, 0.0035), ch=0.0012)
                    m.caixa(c, (x, yb, 0.0062), (0.0095, 0.0034, 0.0008))
                m.grelha(P, (u, yb - 0.04, 0.0), (1, 0, 0), (0, 1, 0), 3, 0.011, w_ * 0.8, 0.0045, 0.006)
            else:     # botões e chave protegida sob a tela externa
                _cab_botao(m, M, (u - 0.05, yb - 0.004), 0.0085, 0.011, "luz_ambar")
                _cab_botao(m, M, (u - 0.015, yb - 0.004), 0.0085, 0.011, "luz_verde")
                _cab_chave(m, (u + 0.04, yb - 0.006), "luz_vermelha")
        if i in (0, n - 1):   # asas: bateria de chaves e grelha
            for j in range(3):
                _cab_chave(m, (-0.05 + j * 0.03, -0.06, 0.0), ["luz_verde", "luz_verde", "luz_ambar"][j])
            m.bloco(P2, (0.0, -0.13, 0.002), (0.07, 0.022, 0.004), ch=0.0015)
            m.grelha(P2, (0.0, -0.13, 0.006), (1, 0, 0), (0, 1, 0), 3, 0.01, 0.12, 0.0045, 0.005)
        m.sair()
    cabine_referenciais(imprimir=True)
    return Peca("painel", m, (-0.92, -0.72, -0.98), (0.92, -0.2, -0.15), 0.003,
                {"painel": 14000, "painel_claro": 6500, "acento": 900, "metal": 2800, "branco": 300,
                 "luz_verde": 160, "luz_ambar": 120, "luz_azul": 100, "luz_vermelha": 60},
                suav=0, angulo=30, h_conv=0.004)


def _cab_viga(m, campo, a, b, larg, prof, ch, ext=0.0, frisos=True, parafusos=0.075):
    """Viga de a até b com a face larga voltada para os olhos (a origem).
    frisos: canaleta cortada ao longo da face com filete laranja embutido e
    fileiras de parafusos dos dois lados."""
    a = np.array(a, float)
    b = np.array(b, float)
    d = unit(b - a)
    a2, b2 = a - d * ext, b + d * ext
    mid = (a2 + b2) * 0.5
    e = -mid
    nrm = unit(e - d * e.dot(d))
    R = base(d, nrm)
    L = float(np.linalg.norm(b2 - a2))
    m.bloco(campo, mid, (L * 0.5, prof * 0.5, larg * 0.5), ch=ch, rot=R)
    if frisos:
        m.entrar(mid, R)
        Lc = L * 0.5 - ext - 0.022
        if Lc > 0.02:
            m.caixa(campo, (0, prof * 0.5, 0), (Lc, 0.0045, larg * 0.16), op=SUBTRAIR)
            m.caixa("acento", (0, prof * 0.5 - 0.0035, 0), (Lc - 0.004, 0.0025, larg * 0.16 - 0.0028))
            if parafusos:
                k = max(1, int(Lc * 2 / parafusos))
                for j in range(k + 1):
                    x = -Lc + 2 * Lc * j / k
                    for s in (-1, 1):
                        m.prisma_n("metal", (x, prof * 0.5 + 0.0008, s * larg * 0.34), 6, 0.0038, 0.0016,
                                   ch=0.0007)
        m.sair()
    return mid, R, L


def _cab_polilinha(m, campo, pts, larg, prof, ch, s=1, **kw):
    pts = [np.array(p, float) * np.array([s, 1, 1]) for p in pts]
    for i in range(len(pts) - 1):
        _cab_viga(m, campo, pts[i], pts[i + 1], larg, prof, ch, ext=min(larg, prof) * 0.5, **kw)


def _cab_ancora(p, d):
    """Base com Y para os olhos e X ao longo de d, no ponto p."""
    e = -np.array(p, float)
    return base(d, unit(e - d * e.dot(d)))


def cabine_coluna():
    """Coluna dianteira direita do canopi (a esquerda é o espelho): perfil
    chanfrado em três lances com canaleta, filete laranja e parafusos;
    cantoneira com o arco, pé robusto com lâmpada e alça emborrachada."""
    m = Duro(CAB_CAMPOS)
    S, A, M, Bo = "estrutura", "acento", "metal", "borracha"
    _cab_polilinha(m, S, CAB_COLUNA, 0.064, 0.085, 0.013)
    # cantoneira coluna/arco
    p3 = np.array(CAB_COLUNA[-1])
    bis = unit(unit(p3 - np.array(CAB_COLUNA[-2])) + unit(np.array(CAB_ARCO[1]) - p3))
    Rg = _cab_ancora(p3, bis)
    m.bloco(S, p3 - Rg[:, 1] * 0.004, (0.07, 0.05, 0.045), ch=0.012, rot=Rg)
    m.entrar(p3 - Rg[:, 1] * 0.004, Rg)
    for x in (-0.048, 0.048):
        m.prisma_n(M, (x, 0.0505, 0.0), 6, 0.0045, 0.0018, ch=0.0008)
    m.caixa(S, (0.0, 0.05, 0.0), (0.03, 0.004, 0.009), op=SUBTRAIR)
    m.caixa("luz_branca", (0.0, 0.0475, 0.0), (0.027, 0.0015, 0.0062))
    m.sair()
    # pé da coluna: bloco chanfrado que nasce da parede lateral
    p0 = np.array(CAB_COLUNA[0])
    dpil = unit(np.array(CAB_COLUNA[1]) - p0)
    Rp = _cab_ancora(p0, dpil)
    c = p0 - dpil * 0.05 - Rp[:, 1] * 0.012
    m.bloco(S, c, (0.1, 0.062, 0.052), ch=0.016, rot=Rp)
    m.entrar(c, Rp)
    for x in (-0.075, 0.0):
        for z in (-0.03, 0.03):
            m.prisma_n(M, (x, 0.0625, z), 6, 0.0045, 0.0018, ch=0.0008)
    m.caixa(S, (-0.037, 0.062, 0.0), (0.026, 0.004, 0.012), op=SUBTRAIR)
    m.caixa("luz_ambar", (-0.037, 0.0595, 0.0), (0.023, 0.0015, 0.0085))
    m.sair()
    # alça (lado de dentro do lance de baixo): dois apoios e a barra emborrachada
    q0 = np.array(CAB_COLUNA[1])
    q1 = np.array(CAB_COLUNA[2])
    d = unit(q1 - q0)
    nrm = _cab_ancora((q0 + q1) * 0.5, d)[:, 1]
    pa = q0 + d * 0.06 + nrm * 0.0425
    pb = q0 + d * 0.17 + nrm * 0.0425
    for p in (pa, pb):
        m.viga(M, p, p + nrm * 0.032, 0.014, 0.012, normal=tuple(d), ch=0.003)
    m.viga(Bo, pa + nrm * 0.032 - d * 0.008, pb + nrm * 0.032 + d * 0.008, 0.018, 0.016, normal=tuple(nrm), ch=0.004)
    return Peca("coluna_d", m, (0.5, -0.5, -0.86), (0.96, 0.47, -0.38), 0.003,
                {"estrutura": 3600, "acento": 400, "metal": 900, "borracha": 150, "luz_branca": 30, "luz_ambar": 30},
                espelho="coluna_e", suav=0, angulo=30, h_conv=0.005)


def cabine_arco():
    """Arco do canopi: atravessa alto, logo acima da vista (só a borda de
    baixo aparece no alto da tela), com canaleta, filete laranja e parafusos."""
    m = Duro(CAB_CAMPOS)
    for s in (-1, 1):
        _cab_polilinha(m, "estrutura", CAB_ARCO[:2], 0.06, 0.075, 0.012, s=s)
    p1 = np.array(CAB_ARCO[1])
    _cab_viga(m, "estrutura", p1 * np.array([-1, 1, 1.0]), p1, 0.06, 0.075, 0.012, ext=0.03)
    return Peca("arco", m, (-0.74, 0.27, -0.6), (0.74, 0.5, -0.4), 0.003,
                {"estrutura": 1600, "acento": 260, "metal": 400}, suav=0, angulo=30, h_conv=0.005)


def cabine_banheira():
    """Lado direito da banheira (o esquerdo é o espelho): soleira com filete,
    trilho de cima, base do para-brisa e parede lateral com nervuras."""
    m = Duro(CAB_CAMPOS)
    S, P = "estrutura", "painel"
    _cab_polilinha(m, S, CAB_SOLEIRA, 0.06, 0.07, 0.012, parafusos=0)
    _cab_polilinha(m, S, CAB_TRILHO, 0.05, 0.065, 0.01, frisos=False)
    _cab_polilinha(m, S, CAB_BASE_VIDRO, 0.05, 0.06, 0.01, frisos=False)
    x = CAB_X_LADO
    m.bloco(P, (x + 0.02, -0.45, -0.22), (0.02, 0.17, 0.52), ch=0.008)
    for y in (-0.33, -0.5):
        m.viga(S, (x, y, -0.7), (x, y, 0.28), 0.025, 0.02, normal=(-1, 0, 0), ch=0.005)
    for z in (-0.55, -0.25, 0.05):
        m.viga(S, (x, -0.29, z), (x, -0.6, z), 0.03, 0.018, normal=(-1, 0, 0), ch=0.005)
    return Peca("banheira_d", m, (-0.01, -0.66, -1.12), (0.95, 0.52, 0.3), 0.005,
                {"estrutura": 1600, "painel": 400, "acento": 100}, espelho="banheira_e", suav=0, angulo=30,
                h_conv=0.006)


def cabine_console(s):
    """Console lateral (s = 1 direita, com a base do manche; s = -1 esquerda,
    com a fenda da manete): tampo chanfrado, teclado, botões e filete laranja."""
    m = Duro(CAB_CAMPOS)
    P, P2, A, M, Bo = "painel", "painel_claro", "acento", "metal", "borracha"
    y0 = CAB_CONSOLE_Y
    xi, xo = 0.44 * s, (CAB_X_LADO + 0.01) * s
    cx = (xi + xo) * 0.5
    hw = abs(xo - xi) * 0.5
    m.bloco(P, (cx, y0 - 0.12, -0.14), (hw, 0.12, 0.5), ch=0.012,
            cortes=[((-s * 0.7071, 0.7071, 0.0), (-s * hw + s * 0.02, 0.12, 0.0))])
    m.bloco(A, (xi + s * 0.008, y0 - 0.03, -0.14), (0.0025, 0.004, 0.48), ch=0.001)
    m.sulco(P, (cx, y0, -0.62), (cx, y0, 0.34), (0, 1, 0), largura=0.004, prof=0.003)
    piv = np.array(CAB_MANCHE if s > 0 else CAB_MANETE) * np.array([1, 0, 1.0]) + np.array([0, y0, 0])
    if s > 0:
        # base do manche: placa com coifa de borracha em degraus
        m.bloco(P2, piv + np.array([0, 0.002, 0]), (0.05, 0.006, 0.055), ch=0.003)
        for j in range(3):
            m.prisma_n(Bo, piv + np.array([0, 0.008 + j * 0.006, 0]), 8, 0.034 - j * 0.007, 0.003, ch=0.0015)
    else:
        # fenda da manete com trilhos
        m.bloco(P2, piv + np.array([0, 0.003, 0]), (0.035, 0.006, 0.1), ch=0.003)
        m.caixa(P2, piv + np.array([0, 0.006, 0]), (0.008, 0.01, 0.085), op=SUBTRAIR)
        for x in (-0.018, 0.018):
            m.bloco(M, piv + np.array([x, 0.0095, 0]), (0.003, 0.0015, 0.09), ch=0.0008)
    # teclado e botões à frente/atrás da mão
    kz = piv[2] + 0.13
    for i in range(3):
        for j in range(3):
            p = np.array([piv[0] + (j - 1) * 0.024 * s, y0 + 0.003, kz + i * 0.024])
            m.bloco(P2, p, (0.009, 0.004, 0.009), ch=0.0015)
            m.caixa(M if (i + j) % 3 else "luz_verde", p + np.array([0, 0.0042, 0]), (0.0065, 0.0008, 0.0065))
    for j, cor in enumerate(["luz_ambar", "luz_verde", "luz_azul"]):
        p = np.array([piv[0] + 0.06 * s, y0 + 0.004, piv[2] - 0.06 + j * 0.03])
        m.prisma_n(M, p, 8, 0.008, 0.005, ch=0.0015)
        m.caixa(cor, p + np.array([0, 0.0052, 0.004]), (0.0012, 0.0006, 0.003))
    m.grelha(P, (cx, y0, piv[2] - 0.13), (1, 0, 0), (0, 0, 1), 4, 0.012, 0.2, 0.0045, 0.006)
    nome = "console_d" if s > 0 else "console_e"
    lo = (min(xi, xo) - 0.03, y0 - 0.26, -0.68)
    hi = (max(xi, xo) + 0.03, y0 + 0.04, 0.4)
    return Peca(nome, m, lo, hi, 0.0035,
                {"painel": 2200, "painel_claro": 1000, "acento": 120, "metal": 700, "borracha": 450,
                 "luz_verde": 80, "luz_ambar": 30, "luz_azul": 30},
                suav=0, angulo=30, h_conv=0.004)


def cabine_manche():
    """Manche lateral (no pivô): haste octogonal, colar, empunhadura
    ergonômica facetada com sulcos dos dedos, apoio do polegar, cabeça com
    faixa laranja, chapéu de 4 vias, botão vermelho e gatilho."""
    m = Duro(CAB_CAMPOS)
    P, P2, A, M, Bo = "painel", "painel_claro", "acento", "metal", "borracha"
    inc = rot_euler(x=-12)
    m.prisma_n(M, (0, 0.03, 0), 8, 0.0105, 0.03, ch=0.002)
    m.prisma_n(P2, (0, 0.058, 0), 8, 0.017, 0.006, ch=0.002)
    m.entrar((0, 0.06, 0), inc)
    m.bloco(Bo, (0, 0.045, 0.0), (0.019, 0.045, 0.024), ch=0.007,
            cortes=[(unit((0, 0.25, -1)), (0, 0.045, -0.016)), (unit((0, -0.3, 1)), (0, -0.045, 0.02))])
    for y in (0.018, 0.036, 0.054):
        m.caixa(Bo, (0, y, -0.024), (0.022, 0.0032, 0.004), op=SUBTRAIR)
    m.bloco(P2, (-0.02, 0.07, -0.004), (0.006, 0.004, 0.016), ch=0.0015)
    m.bloco(P, (0, 0.1, -0.004), (0.021, 0.013, 0.028), ch=0.006)
    m.bloco(A, (0, 0.086, -0.003), (0.0195, 0.003, 0.0255), ch=0.001)
    m.prisma_n(M, (-0.008, 0.1135, -0.012), 6, 0.0048, 0.0032, ch=0.001)
    m.prisma_n("luz_vermelha", (0.009, 0.1135, -0.002), 8, 0.0042, 0.0026, ch=0.0008)
    m.bloco(M, (0, 0.062, -0.03), (0.0075, 0.012, 0.0042), ch=0.0015, rot=rot_euler(x=15))
    m.sair()
    return Peca("manche", m, (-0.06, -0.01, -0.07), (0.06, 0.2, 0.06), 0.0016,
                {"painel": 900, "painel_claro": 500, "metal": 900, "borracha": 1600, "acento": 150,
                 "luz_vermelha": 40}, origem=CAB_MANCHE, suav=0, angulo=30, h_conv=0.003)


def cabine_manete():
    """Manete (no pivô; gira em X com a velocidade): eixo octogonal, braço
    chanfrado e punho facetado com botões e faixa laranja."""
    m = Duro(CAB_CAMPOS)
    P, P2, A, M = "painel", "painel_claro", "acento", "metal"
    m.prisma_n(M, (0, 0, 0), 8, 0.012, 0.02, ch=0.002, rot=rot_euler(z=90))
    m.bloco(M, (0, 0.05, 0), (0.0065, 0.05, 0.009), ch=0.002)
    m.bloco(P, (0.008, 0.112, 0.0), (0.024, 0.017, 0.024), ch=0.006,
            cortes=[(unit((0, 1, 0.5)), (0, 0.012, 0.0))])
    m.bloco(A, (0.008, 0.098, 0.0), (0.0235, 0.0028, 0.0235), ch=0.001)
    m.bloco(P2, (0.034, 0.11, 0.0), (0.004, 0.012, 0.016), ch=0.0015)
    m.prisma_n("luz_verde", (-0.002, 0.127, -0.012), 8, 0.004, 0.0025, ch=0.0008)
    m.prisma_n(M, (0.016, 0.126, -0.012), 6, 0.0045, 0.003, ch=0.001)
    return Peca("manete", m, (-0.05, -0.03, -0.05), (0.06, 0.15, 0.05), 0.0016,
                {"painel": 700, "painel_claro": 300, "metal": 700, "acento": 120, "luz_verde": 30},
                origem=CAB_MANETE, suav=0, angulo=30, h_conv=0.003)


# =============================================================================
#  MODO ARCADE — alvos e portais (superfície dura, sem toros nem esferas)
# =============================================================================
def _alvo_corpo(r, prof, campos_extra=()):
    """Núcleo hexagonal blindado (eixo Z, frente = -Z) com aro em faixas de
    perigo, três aletas varridas e bocal traseiro."""
    m = Duro(["casco", "acento", "escuro", "metal", "luz_motor"] + list(campos_extra))
    C, A, E, M = "casco", "acento", "escuro", "metal"
    eixo = rot_euler(x=90)
    m.prisma_n(C, (0, 0, 0), 6, r, prof, ch=r * 0.16, rot=eixo, fase=math.pi / 6)
    # frente: rebaixo do emissor e moldura escura
    m.cilindro(C, (0, 0, -prof), 0.12, r * 0.8, rot=eixo, op=SUBTRAIR)
    _anel_n(m, E, (0, 0, -prof + 0.06), 24, r * 0.82, r * 0.78, 0.07, rot=eixo)
    m.prisma_n(E, (0, 0, -prof + 0.1), 24, r * 0.79, 0.03, rot=eixo)
    # faixas de perigo laranja no aro (fendas secas na tinta)
    for i in range(6):
        a = math.pi / 6 + 2 * math.pi * i / 6
        d = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-d[1], d[0], 0])
        R = np.stack([t, d, (0, 0, 1)], axis=1)
        m.caixa(C, d * r, (r * 0.62, 0.025, prof * 0.62), rot=R, op=SUBTRAIR)
        m.caixa(A, d * (r - 0.02), (r * 0.6, 0.02, prof * 0.6), rot=R, op=TEMP_INICIO)
        for j in range(-3, 4):
            m.caixa(A, d * r + t * j * r * 0.2, (r * 0.05, 0.08, prof * 2), rot=R @ rot_euler(y=35), op=TEMP_SUBTRAIR)
        m.gravar(A)
        m.parafusos(M, [d * r * 0.95 + t * s * r * 0.45 + np.array([0, 0, -prof - 0.005]) for s in (-1, 1)],
                    r=r * 0.035, h=0.012, normal=(0, 0, -1))
    # aletas varridas (3, a 120°)
    for i in range(3):
        a = math.pi / 2 + 2 * math.pi * i / 3
        d = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-d[1], d[0], 0])
        R = np.stack([d, t, np.cross(d, t)], axis=1)
        m.prisma(C, [(r * 0.7, -prof * 0.6), (r * 1.6, prof * 0.9), (r * 1.6, prof * 1.5), (r * 0.7, prof * 1.1)],
                 -0.05, 0.05, rot=R, kb=0.012,
                 cortes=[(unit((0, 1, -0.35)), (0, 0.05, -prof * 0.6)), (unit((0, -1, -0.35)), (0, -0.05, -prof * 0.6))])
        m.prisma(A, [(r * 1.38, prof * 0.55), (r * 1.62, prof * 0.88), (r * 1.62, prof * 1.52), (r * 1.38, prof * 1.36)],
                 -0.058, 0.058, rot=R, kb=0.01)
    # traseira: bocal e grelha
    m.prisma_n(E, (0, 0, prof + 0.12), 6, r * 0.45, 0.14, ch=0.04, rot=eixo, fase=math.pi / 6)
    m.cilindro(E, (0, 0, prof + 0.26), 0.08, r * 0.3, rot=eixo, op=SUBTRAIR)
    m.prisma_n("luz_motor", (0, 0, prof + 0.2), 6, r * 0.3, 0.02, rot=eixo, fase=math.pi / 6)
    m.grelha(E, (0, 0, prof + 0.005), (1, 0, 0), (0, 1, 0), 4, r * 0.12, r * 0.9, 0.025, 0.02)
    return m


def _alvo_emissor(r, prof):
    """Mira do alvo: três anéis concêntricos chanfrados (malhas separadas)."""
    m = Duro(["anel_1", "anel_2", "anel_3"])
    eixo = rot_euler(x=90)
    z = -prof + 0.04
    _anel_n(m, "anel_1", (0, 0, z), 24, r * 0.74, r * 0.56, 0.05, ch=0.025, rot=eixo)
    _anel_n(m, "anel_2", (0, 0, z), 24, r * 0.46, r * 0.3, 0.05, ch=0.025, rot=eixo)
    m.prisma_n("anel_3", (0, 0, z), 24, r * 0.2, 0.05, ch=0.025, rot=eixo)
    return m


def alvo_corpo():
    m = _alvo_corpo(0.95, 0.35)
    return Peca("corpo", m, (-1.8, -1.8, -0.7), (1.8, 1.8, 1.0), 0.01,
                {"casco": 7000, "acento": 3000, "escuro": 2500, "metal": 800, "luz_motor": 60},
                suav=0, angulo=30, h_conv=0.02)


def alvo_emissor():
    return Peca("emissor", _alvo_emissor(0.95, 0.35), (-0.8, -0.8, -0.45), (0.8, 0.8, -0.15), 0.008,
                {"anel_1": 800, "anel_2": 600, "anel_3": 300}, suav=0, angulo=30, h_conv=0.01)


def alvo_blindado_corpo():
    m = _alvo_corpo(1.25, 0.48)
    return Peca("corpo", m, (-2.3, -2.3, -0.85), (2.3, 2.3, 1.2), 0.012,
                {"casco": 7000, "acento": 3000, "escuro": 2500, "metal": 800, "luz_motor": 60},
                suav=0, angulo=30, h_conv=0.02)


def alvo_blindado_emissor():
    return Peca("emissor", _alvo_emissor(0.62, 0.48), (-0.6, -0.6, -0.62), (0.6, 0.6, -0.3), 0.007,
                {"anel_1": 700, "anel_2": 500, "anel_3": 250}, suav=0, angulo=30, h_conv=0.01)


def alvo_blindado_placas():
    """Seis placas de blindagem aparafusadas sobre a face (uma malha cada)."""
    campos = ["placa_%d" % (i + 1) for i in range(6)]
    m = Duro(campos)
    r, prof = 1.25, 0.48
    for i in range(6):
        a = 2 * math.pi * i / 6
        d = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-d[1], d[0], 0])
        # trapézio entre o raio 0,42 e a borda, com chanfros
        c = d * r * 0.7 + np.array([0, 0, -prof - 0.045])
        w0, w1 = r * 0.42 * math.tan(math.pi / 6), r * 1.02 * math.tan(math.pi / 6)
        pts = [(-w0 + 0.03, -r * 0.28), (w0 - 0.03, -r * 0.28), (w1 - 0.04, r * 0.3), (-w1 + 0.04, r * 0.3)]
        m.prisma(campos[i], pts, -0.04, 0.04, rot=np.stack([-t, np.array([0, 0, -1.0]), d], axis=1), c=c, kb=0.015)
        for (u, v) in ((-0.55, -0.2), (0.55, -0.2), (-0.7, 0.22), (0.7, 0.22)):
            p = c + t * u * w1 * 0.8 + d * v * r + np.array([0, 0, -0.045])
            m.prisma_n(campos[i], p, 6, 0.028, 0.015, ch=0.006, rot=rot_euler(x=90))
        m.sulco(campos[i], c - t * w1 + np.array([0, 0, -0.04]), c + t * w1 + np.array([0, 0, -0.04]), (0, 0, -1), 0.02, 0.015)
    return Peca("placas", m, (-1.5, -1.5, -0.7), (1.5, 1.5, -0.35), 0.008,
                {c: 900 for c in campos}, suav=0, angulo=30, h_conv=0.012)


PORTAL_R = 4.5      # apótema interno do octógono (abertura ~9 m)


def portal_segmento():
    """Bloco blindado do portal octogonal (centrado em +X; o Godot gira 8
    cópias em Z). Faixa de luz embutida na face interna (slot "luz")."""
    m = Duro(["casco", "escuro", "acento", "metal", "luz"])
    C, E, A, M = "casco", "escuro", "acento", "metal"
    R0, R1, H = PORTAL_R, PORTAL_R + 1.0, 0.6
    a = math.radians(22.5)
    meio = (R0 + R1) * 0.5
    L = R0 * math.tan(a) - 0.12      # folga entre blocos
    cortes = [(unit((-math.sin(a), math.cos(a), 0)), (0, 0, 0)), (unit((-math.sin(a), -math.cos(a), 0)), (0, 0, 0))]
    m.bloco(C, (meio, 0, 0), (0.5, R1 * math.tan(a), H), ch=0.14, op_gravar=False)
    for (n, q) in cortes:
        m.plano(C, n, q, op=TEMP_INTERSECTAR)
    m.gravar(C)
    # fresta entre blocos vizinhos (segmentos separados)
    for s in (-1, 1):
        n = np.array([-math.sin(a), s * math.cos(a), 0])
        m.caixa(C, (0, 0, 0), (R1 + 1, 0.06, H + 1), rot=base(np.cross((0, 0, 1), n), n), op=SUBTRAIR)
    # faixa de luz embutida na face interna
    m.caixa(C, (R0, 0, 0), (0.08, L * 0.9, 0.16), op=SUBTRAIR)
    m.caixa(E, (R0 + 0.06, 0, 0), (0.04, L * 0.92, 0.2))
    m.bloco("luz", (R0 + 0.03, 0, 0), (0.03, L * 0.86, 0.11), ch=0.015)
    # faixas laranja nas faces frontal e traseira, grelhas e rebites
    for sz in (-1, 1):
        m.bloco(A, (meio + 0.25, 0, sz * H), (0.12, L * 0.7, 0.02), ch=0.01)
        m.grelha(E, (meio - 0.15, 0, sz * H), (0, 1, 0), (1, 0, 0), 4, 0.1, L * 1.0, 0.03, 0.04)
        m.parafusos(M, [(meio + x, y, sz * (H + 0.003)) for x in (-0.38, 0.38) for y in (-L * 0.85, L * 0.85)],
                    r=0.04, h=0.02, normal=(0, 0, sz))
    # face externa: placa em relevo e conduíte
    m.bloco(E, (R1, 0, 0), (0.04, L * 0.8, H * 0.7), ch=0.02)
    m.haste(M, (R1 + 0.05, -L * 0.8, H * 0.45), (R1 + 0.05, L * 0.8, H * 0.45), 0.035)
    return Peca("segmento", m, (R0 - 0.3, -2.4, -0.8), (R1 + 0.3, 2.4, 0.8), 0.014,
                {"casco": 5000, "escuro": 2500, "acento": 600, "metal": 1200, "luz": 300}, suav=0, angulo=30,
                h_conv=0.02)


def portal_propulsor():
    """Casulo de propulsor de manobra (vai em 4 dos 8 blocos, na face externa)."""
    m = Duro(["casco", "escuro", "metal", "luz_motor"])
    C, E, M = "casco", "escuro", "metal"
    R1 = PORTAL_R + 1.0
    eixo = rot_euler(x=90)
    m.bloco(E, (R1 + 0.15, 0, 0), (0.15, 0.3, 0.3), ch=0.05)
    m.prisma_n(C, (R1 + 0.5, 0, 0.05), 8, 0.26, 0.5, ch=0.08, rot=eixo, fase=math.pi / 8)
    m.prisma_n(M, (R1 + 0.5, 0, 0.6), 8, 0.22, 0.08, ch=0.02, rot=eixo, fase=math.pi / 8)
    m.cilindro(M, (R1 + 0.5, 0, 0.7), 0.1, 0.16, rot=eixo, op=SUBTRAIR)
    m.prisma_n("luz_motor", (R1 + 0.5, 0, 0.6), 8, 0.15, 0.02, rot=eixo, fase=math.pi / 8)
    m.grelha(E, (R1 + 0.76, 0, 0.0), (0, 0, 1), (0, 1, 0), 3, 0.1, 0.5, 0.03, 0.03)
    return Peca("propulsor", m, (R1 - 0.1, -0.5, -0.6), (R1 + 0.95, 0.5, 0.9), 0.012,
                {"casco": 1500, "escuro": 1000, "metal": 600, "luz_motor": 60}, suav=0, angulo=30, h_conv=0.02)


PECAS = {
    "nave": lambda: [nave_corpo(), nave_asa(), nave_bocal(), nave_deriva()],
    "caca": lambda: [caca_corpo(), caca_asa()],
    "drone": lambda: [drone_corpo(), drone_rotor()],
    "mina": lambda: [mina_corpo()],
    "robo": lambda: [robo_quadril(), robo_coxa(), robo_canela(), robo_torso()],
    "sentinela": lambda: [sentinela_corpo()],
    "torreta": lambda: [torreta_base(), torreta_cabeca()],
    "soldadinho": lambda: [soldadinho_corpo()],
    "cristal": lambda: [cristal_corpo()],
    "teg_caca": lambda: [teg_caca_corpo(), teg_caca_asa()],
    "teg_fragata": lambda: [teg_fragata()],
    "armada_caca": lambda: [armada_caca_corpo(), armada_caca_asa()],
    "armada_cruzador": lambda: [armada_cruzador()],
    "estacao": lambda: [estacao_nucleo(), estacao_raio(), estacao_anel(), estacao_anel(True), estacao_painel(),
                        estacao_painel(True)],
    "cabine": lambda: [cabine_coluna(), cabine_arco(), cabine_banheira(), cabine_painel(), cabine_console(1),
                       cabine_console(-1), cabine_manche(), cabine_manete()],
    "alvo": lambda: [alvo_corpo(), alvo_emissor()],
    "alvo_blindado": lambda: [alvo_blindado_corpo(), alvo_blindado_emissor(), alvo_blindado_placas()],
    "portal": lambda: [portal_segmento(), portal_propulsor()],
    "soldador": lambda: [soldador_tronco(), soldador_ombreira(), soldador_propulsor(), soldador_cabeca(),
                         soldador_visor(), soldador_chamine(), soldador_ombro(), soldador_cotovelo(),
                         soldador_macarico()],
}


# =============================================================================
#  Fusão por paleta: cada pivô vira UMA malha (uma chamada de desenho). Os
#  campos opacos de um modelo formam a paleta dele, na ordem de aparição; o
#  índice da tinta vai no alfa da cor do vértice (alfa = 255 - 16 * índice) e
#  o nó se chama "<modelo>_<pivô>__pal-<campo0>-<campo1>-...", para o jogo
#  montar o material de paleta (shader "casco", paleta = true) com os
#  materiais de cada campo. Transparentes e peças que o jogo anima ou troca à
#  parte continuam em nós "<modelo>_<pivô>__<campo>".
# =============================================================================
SEPARADOS = {"vidro"}
SEPARADOS_MODELO = {
    "cristal": {"cristal", "lasca"},
    "alvo": {"anel_1", "anel_2", "anel_3"},
    "alvo_blindado": {"anel_1", "anel_2", "anel_3"} | {"placa_%d" % i for i in range(1, 7)},
    "portal": {"luz"},
    "teg_fragata": {"luz_branca"},
}
POR_LADO = {"luz_nav"}          # cor diferente em cada lado: vira luz_nav_d / luz_nav_e
# peças presas ao mesmo pivô (nenhuma é animada à parte) viram uma malha só
FUSAO = {
    "nave": {"corpo": ["corpo", "asa_d", "asa_e", "bocal_d", "bocal_e", "deriva_d", "deriva_e"]},
    "caca": {"corpo": ["corpo", "asa_d", "asa_e"]},
    "teg_caca": {"corpo": ["corpo", "asa_d", "asa_e"]},
    "armada_caca": {"corpo": ["corpo", "asa_d", "asa_e"]},
    "soldador": {"tronco": ["tronco", "ombreira_d", "ombreira_e", "propulsor_d", "propulsor_e", "cabeca"]},
    "cabine": {"cockpit": ["coluna_d", "coluna_e", "arco", "banheira_d", "banheira_e", "painel", "console_d",
                           "console_e"]},
}


def _paletizar(nome, malhas):
    sep = SEPARADOS | SEPARADOS_MODELO.get(nome, set())
    grupos = FUSAO.get(nome, {})
    destino = {p: g for g, lista in grupos.items() for p in lista}
    origens = {}
    if grupos:
        for pc in PECAS[nome]():
            origens[pc.nome] = pc.origem
            if pc.espelho:
                origens[pc.espelho] = pc.origem * np.array([-1, 1, 1.0])
    pal = []
    blocos = {}
    out = {}
    for no, mm in malhas.items():
        peca, campo = no[len(nome) + 1:].split("__")
        if campo in sep:
            out[no] = mm
            continue
        if campo in POR_LADO and peca[-2:] in ("_d", "_e"):
            campo += peca[-2:]
        g = destino.get(peca, peca)
        desloc = (origens[peca] - origens.get(g, np.zeros(3))) if g != peca else np.zeros(3)
        if campo not in pal:
            pal.append(campo)
        blocos.setdefault(g, []).append((mm, campo, desloc))
    assert len(pal) <= 16, (nome, pal)
    sufixo = "pal-" + "-".join(pal)
    for g, itens in blocos.items():
        vs, fs, ns, cs = [], [], [], []
        base = 0
        for mm, campo, desloc in itens:
            v = np.asarray(mm.vertices, float) + desloc
            c = np.asarray(mm.visual.vertex_colors, np.uint8).copy()
            c[:, 3] = 255 - 16 * pal.index(campo)
            vs.append(v)
            fs.append(np.asarray(mm.faces) + base)
            ns.append(np.asarray(mm.vertex_normals, float))
            cs.append(c)
            base += len(v)
        out["%s_%s__%s" % (nome, g, sufixo)] = _final(np.vstack(vs), np.vstack(fs), np.vstack(ns), np.vstack(cs))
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
    caminho = os.path.join(CACHE, nome + ".npz")
    if not os.path.exists(caminho):
        return None
    z = np.load(caminho)
    out = {}
    for chave in z.files:
        no, tipo = chave.split("|")
        out.setdefault(no, {})[tipo] = z[chave]
    return {no: _final(d["v"], d["f"], d["n"], d["c"]) for no, d in out.items()}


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
                todas.update(_paletizar(nome, antigas))
                continue
        print(nome)
        malhas = construir(nome, fn())
        _salvar_cache(nome, malhas)
        todas.update(_paletizar(nome, malhas))
    for no in todas:
        if "__pal-" in no:
            print("    %s: %d tri" % (no.split("__")[0] + "__pal", len(todas[no].faces)))
    sdf.exportar(todas, saida)
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

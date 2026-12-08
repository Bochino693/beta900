"""
GALÁXIA X — Ato III: os Supremos (superfície dura).

Gera res://modelos3d/supremos.glb com tudo o que é da Galáxia X:
  * inimigos da Guarda Imperial (guarda, sentinela, torreta, lança);
  * o ARAUTO SUPREMO (couraçado-guardião dourado do Portal Antigo);
  * o TRONO SUPREMO (estrado flutuante, três tronos, a Coroa e as figuras
    sentadas dos Imperadores, usadas se não houver os bustos esculpidos);
  * peças da Cidadela de Zênite (torres, obeliscos, blocos, pontes,
    muralhas) para MultiMesh, a cela-prisão, os prisioneiros e o berço de
    estase da ala;
  * destroços e o anel antigo do túnel do portal.
Ônix quase preto, placas e filetes de ouro, luzes rubi e âmbar (a mesma
família visual da Armada Suprema de naves.py). Cada nó do .glb se chama
"<modelo>_<peça>__<campo>" e já está nas coordenadas do pivô usado em
scripts/modelos_supremos.gd (frente = -Z, cima = +Y).

Infraestrutura (Duro, Peca, construir, cache) copiada de naves.py para o
arquivo ficar independente. Malha por dual contouring (dc.py), redução com
pyfqmr, cores de vértice R = oclusão e G = convexidade (shader "casco").

Uso:  NUMBA_NUM_THREADS=2 python supremos.py [--rapido] [--so=guarda,arauto,...]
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
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "supremos.glb")
CACHE = os.path.join(AQUI, "_cache_supremos_rapido" if RAPIDO else "_cache_supremos")

# campos que não fazem sombra nos outros (vidro transparente, luzes)
SEM_SOMBRA = ("vidro", "luz", "cristal", "nucleo", "campo")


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


def construir(nome, pecas):
    import trimesh
    t0 = time.time()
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
#  Utilidades de estilo (ônix, ouro, rubi)
# =============================================================================
EIXO_Z = rot_euler(x=90)                     # Y local -> +Z do mundo
R_YZ = np.array([[0, 1, 0], [0, 0, 1], [1, 0, 0]], float)   # Y local -> +X; (x, z) locais -> (z, y) do mundo


def _anel_n(m, campo, c, n, r_ext, r_int, meia, ch=0.0, rot=None, fase=0.0):
    """Anel facetado: prisma de n lados com furo."""
    m.prisma_n(campo, c, n, r_ext, meia, ch=ch, rot=rot, fase=fase, op_gravar=False)
    m.entrar(c, rot)
    m.cilindro(campo, (0, 0, 0), meia + 0.1, r_int, op=TEMP_SUBTRAIR)
    m.sair()
    m.gravar(campo)


def _octogono(m, campo, y0, y1, r0, r1, k=0.03, c=(0, 0, 0), rot=None, n=8):
    """Tronco de pirâmide de n lados (eixo Y local), apótemas r0 (base) e r1 (topo)."""
    m.entrar(c, rot)
    m.cilindro(campo, (0, (y0 + y1) * 0.5, 0), (y1 - y0) * 0.5 + 0.05, (max(r0, r1) + 0.1) / math.cos(math.pi / n),
               op=TEMP_INICIO)
    incl = (r0 - r1) / (y1 - y0)
    for i in range(n):
        a = 2 * math.pi * (i + 0.5) / n
        nn = unit((math.cos(a), incl, math.sin(a)))
        m.plano(campo, nn, (math.cos(a) * r0, y0, math.sin(a) * r0), k=k, op=TEMP_INTERSECTAR)
    m.plano(campo, (0, 1, 0), (0, y1, 0), k=k, op=TEMP_INTERSECTAR)
    m.plano(campo, (0, -1, 0), (0, y0, 0), k=k, op=TEMP_INTERSECTAR)
    m.sair()
    m.gravar(campo)


def _asa_lamina(m, campo, pts, y0, y1, zc, inclina=None, kb=0.004, c=(0, 0, 0), rot=None, extra=()):
    """Asa-lâmina facetada (como as da Armada): cumeeira ao longo de X em z = zc."""
    if inclina is None:
        dz = max(abs(p[1] - zc) for p in pts)
        inclina = (y1 - y0) * 0.5 / dz * 0.88
    cortes = [(unit((0, 1, inclina)), (0, y1, zc)), (unit((0, 1, -inclina)), (0, y1, zc)),
              (unit((0, -1, inclina)), (0, y0, zc)), (unit((0, -1, -inclina)), (0, y0, zc))] + list(extra)
    m.prisma(campo, pts, y0 - 0.2, y1 + 0.2, kb=kb, c=c, rot=rot, cortes=cortes)


def _placa(m, campo, pts, a0, a1, R, kb=0.02, cortes=(), c=(0, 0, 0), op_gravar=True):
    """Prisma convexo com polígono e cortes dados no referencial do MUNDO
    (relativos a c), girado por R (R_XY: polígono (x, y), extrusão em z;
    R_YZ: polígono (z, y), extrusão em x)."""
    c = np.array(c, float)
    if R is EIXO_Z:
        loc = [(x, -y) for (x, y) in pts]
    else:
        loc = [(p0, p1) for (p0, p1) in pts]
    cl = [(R.T @ np.array(n, float), R.T @ np.array(q, float)) for (n, q) in cortes]
    m.prisma(campo, loc, a0, a1, kb=kb, rot=R, c=c, cortes=cl, op_gravar=op_gravar)


def placa_xy(m, campo, pts, z0, z1, kb=0.02, cortes=(), c=(0, 0, 0)):
    _placa(m, campo, pts, z0, z1, EIXO_Z, kb, cortes, c)


def placa_zy(m, campo, pts, x0, x1, kb=0.02, cortes=(), c=(0, 0, 0)):
    _placa(m, campo, pts, x0, x1, R_YZ, kb, cortes, c)


def _escalar(pts, s, centro):
    cx, cy = centro
    return [(cx + (x - cx) * s, cy + (y - cy) * s) for (x, y) in pts]


def filete(m, campo, a, b, normal, w=0.04, h=0.04):
    m.regua(campo, a, b, normal, w, h, arred=0.002)


def fenda(m, C, L, a, b, normal, w, prof=None):
    """Fenda de luz embutida: vinco no casco e régua acesa no fundo."""
    prof = w * 0.8 if prof is None else prof
    n = unit(normal)
    a = np.array(a, float)
    b = np.array(b, float)
    m.sulco(C, a, b, n, w, prof, arred=0.002)
    m.regua(L, a - n * prof * 0.55, b - n * prof * 0.55, n, w * 0.55, prof * 0.8, arred=0.002)


def gema(m, C, L, O, c, s, normal=(0, 0, -1), garras=4):
    """Gema octaédrica rubi num engaste de ouro com garras."""
    n = unit(normal)
    c = np.array(c, float)
    m.octaedro(C, c, s * 1.25, op=SUBTRAIR)
    m.octaedro(L, c - n * s * 0.1, s, rot=base(np.cross(n, (0, 1, 0)) if abs(n[1]) < 0.9 else (1, 0, 0), n))
    t = unit(np.cross(n, (0, 1, 0)) if abs(n[1]) < 0.9 else np.cross(n, (1, 0, 0)))
    b2 = np.cross(n, t)
    for i in range(garras):
        a = 2 * math.pi * (i + 0.5) / garras
        d = t * math.cos(a) + b2 * math.sin(a)
        m.lamina(O, c + d * s * 1.25 + n * s * 0.15, c + d * s * 0.55 - n * s * 0.55, s * 0.18, s * 0.09,
                 np.cross(d, n))


# =============================================================================
#  GUARDA IMPERIAL — caça pesado de escolta (~6,5 m): lança de ônix,
#  corcova blindada, casulos de motor, asas-escudo com broquel na ponta.
# =============================================================================
def guarda_corpo():
    m = Duro(["casco", "ouro", "luz", "luz_motor"])
    C, O, L = "casco", "ouro", "luz"
    m.lamina(C, (0, 0, 2.5), (0, -0.05, -3.9), 0.78, 0.5, (1, 0, 0))
    m.bloco(C, (0, 0.25, 0.2), (0.48, 0.25, 1.4), ch=0.12,
            cortes=[(unit((0, 1, -0.6)), (0, 0.1, -0.9)), (unit((0, 1, 0.8)), (0, 0.1, 1.0)),
                    (unit((1, 1.2, 0)), (0.4, 0.1, 0)), (unit((-1, 1.2, 0)), (-0.4, 0.1, 0))])
    # crista de ônix com fio de ouro e quilha ventral
    m.lamina(C, (0, 0.42, 0.7), (0, 1.05, 2.55), 0.62, 0.09, (0, 0, 1))
    filete(m, O, (0, 0.6, 0.6), (0, 1.08, 2.5), (0, 0.5, -1), 0.05, 0.06)
    m.lamina(C, (0, -0.1, 1.6), (0, -0.75, 2.7), 0.45, 0.06, (0, 0, 1))
    # visor rubi em fenda na rampa frontal da corcova
    m.caixa(C, (0, 0.36, -0.82), (0.34, 0.035, 0.14), rot=rot_euler(x=-31), op=SUBTRAIR)
    m.caixa(L, (0, 0.345, -0.8), (0.31, 0.026, 0.11), rot=rot_euler(x=-31))
    # placa dorsal de ouro e vincos
    m.bloco(O, (0, 0.52, 0.45), (0.22, 0.03, 0.55), ch=0.02, rot=rot_euler(x=-4))
    for z in (-0.35, 1.05):
        m.sulco(C, (-0.5, 0.42, z), (0.5, 0.42, z), (0, 1, 0), 0.03, 0.03)
    ini = m.tamanho()
    # casulos de motor hexagonais, colar de ouro e tubeira âmbar
    x, y = 0.8, -0.05
    m.prisma_n(C, (x, y, 1.3), 6, 0.32, 0.95, ch=0.1, rot=EIXO_Z, fase=math.pi / 6)
    m.lamina(C, (x, y, 0.5), (x, y, -1.0), 0.34, 0.3, (1, 0, 0))
    m.bloco(C, (0.42, -0.05, 1.15), (0.4, 0.13, 0.75), ch=0.05)
    for z in (0.72, 2.16):
        m.prisma_n(O, (x, y, z), 6, 0.345, 0.04, ch=0.012, rot=EIXO_Z, fase=math.pi / 6)
    m.cilindro(C, (x, y, 2.3), 0.12, 0.21, rot=EIXO_Z, op=SUBTRAIR)
    m.prisma_n("luz_motor", (x, y, 2.19), 6, 0.22, 0.02, rot=EIXO_Z, fase=math.pi / 6)
    m.bloco(O, (x, 0.3, 0.95), (0.3, 0.04, 0.6), ch=0.02, rot=rot_euler(z=-16))
    m.sulco(C, (x + 0.27, -0.25, 0.9), (x + 0.27, -0.25, 2.0), (1, -0.6, 0), 0.03, 0.025)
    # canhão-espinho sob a lança
    m.lamina(C, (0.32, -0.22, -0.6), (0.32, -0.22, -3.1), 0.12, 0.1, (1, 0, 0))
    m.prisma_n(O, (0.32, -0.22, -1.55), 6, 0.11, 0.05, ch=0.012, rot=EIXO_Z, fase=math.pi / 6)
    m.octaedro(L, (0.32, -0.22, -2.55), 0.05)
    # filetes de ouro nas arestas da lança e veios rubi no dorso
    filete(m, O, (0.74, 0, 2.2), (0.08, 0, -3.55), (1, 0, 0), 0.035, 0.035)
    fenda(m, C, L, (0.3, 0.2, -0.7), (0.07, 0.3, -2.9), unit((0.55, 1, 0)), 0.03)
    m.espelhar(ini)
    return Peca("corpo", m, (-1.25, -0.9, -4.05), (1.25, 1.3, 2.85), 0.0105,
                {"casco": 14000, "ouro": 4500, "luz": 900, "luz_motor": 150}, suav=1, angulo=28)


def guarda_asa():
    """Asa varrida com garra frontal e broquel (escudo de torre) na ponta."""
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    _asa_lamina(m, C, [(0.9, -0.2), (2.6, 0.6), (2.8, 1.5), (0.9, 1.7)], -0.07, 0.08, 0.75)
    _asa_lamina(m, C, [(2.2, 0.4), (3.0, -1.6), (3.05, -0.2), (2.75, 0.9)], -0.05, 0.06, -0.2)
    filete(m, O, (0.95, 0.06, -0.17), (2.58, 0.04, 0.6), (0, 1, 0), 0.05, 0.03)
    filete(m, O, (2.25, 0.04, 0.35), (2.98, 0.02, -1.5), (0, 1, 0), 0.04, 0.03)
    fenda(m, C, L, (1.1, 0.075, 0.95), (2.55, 0.05, 1.1), (0, 1, 0), 0.035)
    # broquel: ouro por trás (borda) e ônix na frente, gema rubi no centro
    escudo = [(-0.3, 0.9), (0.9, 0.9), (1.0, 0.0), (0.3, -0.7), (-0.4, 0.0)]
    placa_zy(m, O, _escalar(escudo, 1.0, (0.3, 0.15)), 2.9, 2.97, kb=0.015)
    placa_zy(m, C, _escalar(escudo, 0.82, (0.3, 0.15)), 2.84, 3.03, kb=0.025)
    m.octaedro(L, (3.03, 0.15, 0.3), 0.1, rot=rot_euler(z=90))
    m.octaedro(L, (2.84, 0.15, 0.3), 0.1, rot=rot_euler(z=90))
    return Peca("asa_d", m, (0.75, -0.85, -1.8), (3.2, 1.05, 1.95), 0.0095,
                {"casco": 7000, "ouro": 2200, "luz": 400}, espelho="asa_e", suav=1, angulo=28)


# =============================================================================
#  SENTINELA IMPERIAL — olho octogonal com lente rubi e coroa giratória
# =============================================================================
def sentinela_corpo():
    m = Duro(["casco", "ouro", "luz", "luz_motor"])
    C, O, L = "casco", "ouro", "luz"
    f8 = math.pi / 8
    m.prisma_n(C, (0, 0, 0), 8, 0.95, 0.5, ch=0.3, rot=EIXO_Z, fase=f8)
    for i in range(8):
        a = 2 * math.pi * i / 8 + f8
        d = np.array([math.cos(a), math.sin(a), 0])
        m.sulco(C, d * 0.97 + np.array([0, 0, -0.18]), d * 0.97 + np.array([0, 0, 0.18]), d, 0.03, 0.03)
    # lente: soquete, aro de ouro, íris rubi e pupila em ponta
    m.prisma_n(C, (0, 0, -0.52), 8, 0.52, 0.16, rot=EIXO_Z, fase=f8, op_gravar=True)
    m.cilindro(C, (0, 0, -0.62), 0.12, 0.47, rot=EIXO_Z, op=SUBTRAIR)
    _anel_n(m, O, (0, 0, -0.5), 8, 0.64, 0.5, 0.07, ch=0.02, rot=EIXO_Z, fase=f8)
    m.prisma_n(L, (0, 0, -0.5), 8, 0.44, 0.05, ch=0.03, rot=EIXO_Z, fase=f8)
    m.octaedro(L, (0, 0, -0.56), 0.18)
    # espinhos de ouro (cima e baixo) e de ônix (lados)
    m.lamina(O, (0, 0.8, 0.1), (0, 1.75, 0.35), 0.22, 0.12, (1, 0, 0))
    m.lamina(O, (0, -0.8, 0.1), (0, -1.6, 0.3), 0.2, 0.11, (1, 0, 0))
    for s in (-1, 1):
        m.lamina(C, (0.8 * s, 0, 0.1), (1.5 * s, 0, 0.4), 0.16, 0.1, (0, 1, 0))
        filete(m, O, (0.85 * s, 0.1, 0.05), (1.45 * s, 0.01, 0.38), (0, 1, 0), 0.03, 0.03)
    # motor traseiro âmbar
    m.prisma_n(C, (0, 0, 0.56), 8, 0.46, 0.12, ch=0.04, rot=EIXO_Z, fase=f8)
    m.prisma_n(O, (0, 0, 0.48), 8, 0.5, 0.03, rot=EIXO_Z, fase=f8)
    m.prisma_n("luz_motor", (0, 0, 0.67), 8, 0.3, 0.02, rot=EIXO_Z, fase=f8)
    return Peca("corpo", m, (-1.65, -1.75, -0.95), (1.65, 1.9, 0.9), 0.0082,
                {"casco": 7000, "ouro": 3500, "luz": 600, "luz_motor": 150}, suav=0, angulo=30, h_conv=0.016)


def sentinela_anel():
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    _anel_n(m, O, (0, 0, 0), 16, 1.42, 1.27, 0.07, ch=0.02, rot=EIXO_Z)
    for i in range(4):
        a = 2 * math.pi * i / 4 + math.pi / 4
        d = np.array([math.cos(a), math.sin(a), 0])
        R = base(np.cross(d, (0, 0, 1)), (0, 0, 1))
        m.bloco(C, d * 1.36, (0.2, 0.13, 0.13), ch=0.04, rot=base(np.cross((0, 0, 1), d), d))
        m.lamina(O, d * 1.45, d * 1.85, 0.12, 0.06, (0, 0, 1))
        m.octaedro(L, d * 1.36 - np.array([0, 0, 0.12]), 0.07, rot=R)
    return Peca("anel", m, (-1.95, -1.95, -0.3), (1.95, 1.95, 0.3), 0.0082,
                {"ouro": 3500, "casco": 1600, "luz": 300}, suav=0, angulo=30, h_conv=0.016)


# =============================================================================
#  TORRETA IMPERIAL — bateria antiaérea de canos gêmeos (cidadela de Zênite)
# =============================================================================
def torreta_base():
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    _octogono(m, C, 0.0, 0.7, 1.9, 1.7)
    _octogono(m, O, 0.68, 0.82, 1.64, 1.6, k=0.01)
    _octogono(m, C, 0.8, 1.7, 1.3, 1.05)
    _octogono(m, O, 1.68, 1.8, 1.02, 1.0, k=0.01)
    _octogono(m, C, 1.78, 2.45, 0.86, 0.8, k=0.02)
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.array([-d[2], 0, d[0]])
        nn = unit(d + np.array([0, (1.9 - 1.7) / 0.7, 0]))
        fenda(m, C, L, d * 1.86 + np.array([0, 0.15, 0]), d * 1.73 + np.array([0, 0.58, 0]), nn, 0.07)
        a2 = 2 * math.pi * i / 8
        dv = np.array([math.cos(a2), 0, math.sin(a2)])
        m.lamina(C, dv * 1.9 + np.array([0, 0.05, 0]), dv * 1.12 + np.array([0, 1.55, 0]), 0.1, 0.12,
                 np.array([-dv[2], 0, dv[0]]))
        m.parafusos(O, [d * 1.2 + np.array([0, 1.25, 0]) + t * 0.25, d * 1.2 + np.array([0, 1.25, 0]) - t * 0.25],
                    r=0.05, h=0.03, normal=tuple(unit(d + np.array([0, 0.28, 0]))))
    return Peca("base", m, (-2.05, -0.1, -2.05), (2.05, 2.55, 2.05), 0.011,
                {"casco": 7000, "ouro": 3000, "luz": 500}, suav=1, angulo=30, h_conv=0.025)


def torreta_cabeca():
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    m.bloco(C, (0, 0.1, 0.2), (1.0, 0.55, 1.15), ch=0.16,
            cortes=[(unit((0, 1, -1.1)), (0, 0.2, -0.7)), (unit((1, 0.8, 0)), (0.8, 0.25, 0)),
                    (unit((-1, 0.8, 0)), (-0.8, 0.25, 0)), (unit((0, 0.6, 1)), (0, 0.15, 0.95))])
    filete(m, O, (0, 0.66, -0.15), (0, 0.66, 1.0), (0, 1, 0), 0.12, 0.05)
    m.bloco(O, (0, 0.0, -0.98), (0.78, 0.32, 0.16), ch=0.06)
    m.caixa(C, (0, 0.36, -0.6), (0.4, 0.05, 0.14), rot=rot_euler(x=-42), op=SUBTRAIR)
    m.caixa(L, (0, 0.35, -0.58), (0.36, 0.035, 0.1), rot=rot_euler(x=-42))
    m.sulco(C, (-1.1, 0.4, 0.55), (1.1, 0.4, 0.55), (0, 1, 0), 0.03, 0.03)
    ini = m.tamanho()
    x = 0.38
    m.prisma_n(C, (x, 0.0, -2.0), 6, 0.13, 1.0, ch=0.02, rot=EIXO_Z, fase=math.pi / 6)
    for z in (-1.55, -2.35):
        m.prisma_n(O, (x, 0.0, z), 6, 0.155, 0.05, ch=0.012, rot=EIXO_Z, fase=math.pi / 6)
    m.prisma_n(O, (x, 0.0, -3.02), 6, 0.18, 0.09, ch=0.02, rot=EIXO_Z, fase=math.pi / 6)
    m.cilindro(O, (x, 0.0, -3.1), 0.08, 0.07, rot=EIXO_Z, op=SUBTRAIR)
    m.cilindro(L, (x, 0.0, -3.0), 0.04, 0.06, rot=EIXO_Z)
    m.lamina(C, (1.0, 0.0, 0.8), (1.45, 0.25, -0.6), 0.36, 0.08, (0, 1, 0))
    filete(m, O, (1.05, 0.17, 0.75), (1.42, 0.3, -0.5), (0, 1, 0), 0.04, 0.03)
    m.parafusos(O, [(0.95, -0.25, z) for z in (-0.3, 0.3, 0.9)], r=0.05, h=0.02, normal=(1, 0, 0))
    m.espelhar(ini)
    return Peca("cabeca", m, (-1.6, -0.7, -3.35), (1.6, 1.0, 1.6), 0.0095,
                {"casco": 9000, "ouro": 3500, "luz": 400}, origem=(0, 2.6, 0), suav=1, angulo=30, h_conv=0.02)


# =============================================================================
#  LANÇA IMPERIAL — míssil-drone kamikaze: ponta de ouro e quatro aletas
# =============================================================================
def lanca_corpo():
    m = Duro(["casco", "ouro", "luz", "luz_motor"])
    C, O, L = "casco", "ouro", "luz"
    m.lamina(C, (0, 0, 1.9), (0, 0, -2.3), 0.4, 0.4, unit((1, 1, 0)))
    m.lamina(O, (0, 0, -1.45), (0, 0, -3.65), 0.44, 0.15, (1, 0, 0))
    m.lamina(O, (0, 0, -1.45), (0, 0, -3.2), 0.3, 0.12, (0, 1, 0))
    m.bloco(O, (0, 0, -1.4), (0.62, 0.06, 0.08), ch=0.02)
    m.bloco(O, (0, 0, -1.4), (0.06, 0.5, 0.08), ch=0.02)
    for i in range(4):
        a = math.radians(45 + 90 * i)
        d = np.array([math.cos(a), math.sin(a), 0])
        m.lamina(C, d * 0.22 + np.array([0, 0, 1.0]), d * 1.05 + np.array([0, 0, 2.15]), 0.38, 0.05, (0, 0, 1))
        filete(m, O, d * 0.3 + np.array([0, 0, 0.85]), d * 1.02 + np.array([0, 0, 2.05]), (0, 0, -1), 0.035, 0.05)
        a2 = math.radians(90 * i)
        d2 = np.array([math.cos(a2), math.sin(a2), 0])
        nn = unit(d2)
        fenda(m, C, L, d2 * 0.27 + np.array([0, 0, -1.1]), d2 * 0.17 + np.array([0, 0, 0.9]), nn, 0.035)
    m.prisma_n(C, (0, 0, 1.78), 8, 0.3, 0.2, ch=0.05, rot=EIXO_Z, fase=math.pi / 8)
    m.prisma_n(O, (0, 0, 1.52), 8, 0.32, 0.04, rot=EIXO_Z, fase=math.pi / 8)
    m.cilindro(C, (0, 0, 2.0), 0.08, 0.2, rot=EIXO_Z, op=SUBTRAIR)
    m.prisma_n("luz_motor", (0, 0, 1.94), 8, 0.2, 0.02, rot=EIXO_Z, fase=math.pi / 8)
    return Peca("corpo", m, (-1.15, -1.15, -3.8), (1.15, 1.15, 2.35), 0.009,
                {"casco": 5000, "ouro": 3000, "luz": 400, "luz_motor": 100}, suav=1, angulo=28)


# =============================================================================
#  O ARAUTO SUPREMO — couraçado-guardião do Portal Antigo (~32 m de
#  envergadura, ~28 m de altura). Ereto como um arauto: peito-brasão,
#  ombreiras, saia de placas em divisa, quilha-espigão, cabeça coroada com a
#  MÁSCARA de ouro (duas metades que se abrem e revelam o núcleo), asas de
#  lâminas segurando as TROMBETAS-canhão, gemas nas asas e auréola de raios.
# =============================================================================
ARAUTO_OMBRO = (5.9, 5.6, 0.6)
ARAUTO_ROSTO = (0.0, 9.0, -1.9)
ARAUTO_NUCLEO = (0.0, 9.0, -1.2)
ARAUTO_TROMBETA = (14.9, 7.6, 0.2)      # ombro + (9,0, 2,0, -0,4)
ARAUTO_GEMA = (10.1, 5.8, -0.55)        # ombro + (4,2, 0,2, -1,15)


def arauto_casco():
    m = Duro(["casco", "ouro", "luz", "luz_motor"])
    C, O, L = "casco", "ouro", "luz"
    rng = np.random.default_rng(7)
    # peito-brasão: prisma hexagonal vertical, afinando embaixo e na gola
    m.prisma(C, [(-3.6, -1.0), (-2.2, -3.4), (2.2, -3.4), (3.6, -1.0), (3.0, 3.2), (-3.0, 3.2)], -3.5, 6.6, kb=0.12,
             cortes=[(unit((1, -0.218, 0)), (2.4, -3.5, 0)), (unit((-1, -0.218, 0)), (-2.4, -3.5, 0)),
                     (unit((0, -0.267, -1)), (0, -3.5, -2.2)), (unit((0, 0.4, -1)), (0, 6.6, -2.0))])
    # brasão do peito: estrela de oito pontas de ouro, raios e gema rubi
    for ang in (0, 45):
        m.prisma_n(O, (0, 2.0, -3.42), 4, 1.05, 0.1, ch=0.05, rot=EIXO_Z @ rot_euler(y=ang))
    m.prisma_n(C, (0, 2.0, -3.52), 8, 0.62, 0.08, ch=0.04, rot=EIXO_Z, fase=math.pi / 8)
    m.octaedro(L, (0, 2.0, -3.62), 0.42)
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        filete(m, O, np.array([0, 2.0, -3.42]) + d * 1.2, np.array([0, 2.0, -3.42]) + d * (2.0 if i % 2 else 1.6),
               (0, 0, -1), 0.07, 0.06)
    for y in (-1.6, 4.6):
        m.sulco(C, (-3.0, y, -3.4), (3.0, y, -3.4), (0, 0, -1), 0.06, 0.06)
    # quilha-espigão e saia de placas em divisa (ônix sobre ouro)
    m.lamina(C, (0, -3.0, 0.2), (0, -15.0, 1.5), 3.0, 2.2, (1, 0, 0))
    m.lamina(C, (0, -2.5, 1.8), (0, -9.5, 3.4), 1.4, 0.7, (1, 0, 0))
    for i, (yt, yb, w, z0) in enumerate(((-1.0, -5.0, 2.6, -2.75), (-3.5, -8.0, 2.0, -2.0), (-6.0, -11.0, 1.4, -1.1))):
        tri_ = [(-w, yt), (w, yt), (0, yb)]
        placa_xy(m, O, _escalar(tri_, 1.1, (0, (yt * 2 + yb) / 3)), z0 + 0.12, z0 + 0.45, kb=0.05)
        placa_xy(m, C, tri_, z0, z0 + 0.4, kb=0.07)
        fenda(m, C, L, (0, yt - 0.4, z0), (0, yb + 1.0, z0), (0, 0, -1), 0.09)
    # ombros blindados com ombreiras de ouro em camadas
    ini = m.tamanho()
    m.bloco(C, (4.4, 5.2, 0.4), (1.7, 1.1, 2.4), ch=0.35, rot=rot_euler(z=-12))
    for j in range(3):
        m.bloco(O if j == 0 else C, (4.6 + j * 0.35, 6.3 - j * 0.55, 0.3), (1.6 - j * 0.15, 0.12, 2.3 - j * 0.2),
                ch=0.06, rot=rot_euler(z=-14 - j * 9))
    filete(m, O, (3.2, 5.6, -2.05), (5.9, 5.0, -2.05), (0, 0, -1), 0.08, 0.07)
    for k in range(4):
        y = 0.6 + k * 1.1
        fenda(m, C, L, (2.6, y, -2.71), (3.2, y, -1.69), unit((2.4, 0, -1.4)), 0.08)
    # motores traseiros e grelhas
    m.prisma_n(C, (2.2, 1.5, 3.7), 8, 0.9, 0.8, ch=0.2, rot=EIXO_Z, fase=math.pi / 8)
    m.prisma_n(O, (2.2, 1.5, 4.45), 8, 0.97, 0.08, ch=0.02, rot=EIXO_Z, fase=math.pi / 8)
    m.cilindro(C, (2.2, 1.5, 4.7), 0.3, 0.62, rot=EIXO_Z, op=SUBTRAIR)
    m.prisma_n("luz_motor", (2.2, 1.5, 4.42), 8, 0.62, 0.03, rot=EIXO_Z, fase=math.pi / 8)
    m.grelha(C, (3.25, 3.0, 1.2), (0, 0, 1), (0, 1, 0), 5, 0.3, 1.6, 0.1, 0.08)
    m.espelhar(ini)
    m.greebles([C, O], (0, 1.5, 3.2), (1, 0, 0), (0, 1, 0), 1.6, 3.4, 16, 0.55, rng)
    m.lamina(C, (0, 6.5, 2.6), (0, -3.0, 4.6), 1.1, 0.65, (1, 0, 0))
    filete(m, O, (0, 6.2, 3.3), (0, -2.0, 5.15), (0, 0.2, 1), 0.08, 0.08)
    # gola de ouro e cabeça (a máscara e o núcleo são peças à parte)
    _octogono(m, O, 6.3, 7.2, 2.25, 1.95)
    m.bloco(C, (0, 9.3, 0.35), (2.0, 2.4, 1.9), ch=0.45,
            cortes=[(unit((1, -0.35, 0)), (1.7, -1.5, 0)), (unit((-1, -0.35, 0)), (-1.7, -1.5, 0))])
    m.cilindro(C, (0, 9.0, -1.3), 0.7, 1.2, rot=EIXO_Z, op=SUBTRAIR)
    _anel_n(m, O, (0, 9.0, -1.55), 8, 1.45, 1.2, 0.08, ch=0.02, rot=EIXO_Z, fase=math.pi / 8)
    # coroa de espinhos sobre a cabeça
    for i in range(-2, 3):
        m.lamina(O, (0.75 * i, 11.2, 0.3), (1.55 * i, 13.9 - 0.45 * abs(i), 0.75), 0.34, 0.12, (1, 0, 0))
    m.prisma(O, [(-1.9, -0.3), (1.9, -0.3), (1.9, 1.1), (-1.9, 1.1)], 11.05, 11.4, kb=0.05)
    return Peca("casco", m, (-6.6, -15.3, -4.0), (6.6, 14.2, 5.6), 0.062,
                {"casco": 90000, "ouro": 30000, "luz": 4000, "luz_motor": 500}, suav=1, angulo=28, h_conv=0.08)


def arauto_mascara():
    """Meia máscara de ouro facetada (a outra metade é o espelho)."""
    m = Duro(["ouro", "casco", "luz"])
    C, O, L = "casco", "ouro", "luz"
    m.bloco(O, (1.15, 0.0, 0.0), (1.15, 2.4, 0.45), ch=0.06,
            cortes=[(unit((1, 0, -0.9)), (0.15, 0, -0.45)), (unit((0, 1, -0.6)), (-1.15, 1.4, -0.45)),
                    (unit((1, -0.625, 0)), (0.05, -1.6, 0)), (unit((0, -1, -0.8)), (-1.15, -2.0, -0.45))])
    # sobrancelha severa, órbita e olho rubi
    m.bloco(O, (0.85, 0.88, -0.55), (0.72, 0.12, 0.17), ch=0.06, rot=rot_euler(z=12))
    m.caixa(O, (0.85, 0.52, -0.5), (0.52, 0.15, 0.3), rot=rot_euler(z=12), op=SUBTRAIR)
    m.caixa(L, (0.85, 0.52, -0.33), (0.47, 0.09, 0.12), rot=rot_euler(z=12))
    # nariz (metade) e boca
    m.caixa(O, (0.0, 0.1, -0.5), (0.28, 0.75, 0.28), rot=rot_euler(y=45), op=TEMP_INICIO)
    m.plano(O, (-1, 0, 0), (0, 0, 0), op=TEMP_INTERSECTAR)
    m.plano(O, unit((0, -1, -0.4)), (0, -0.62, -0.7), op=TEMP_INTERSECTAR)
    m.plano(O, unit((0, 1, -0.25)), (0, 0.85, -0.6), op=TEMP_INTERSECTAR)
    m.gravar(O)
    m.sulco(O, (0.0, -1.3, -0.47), (0.62, -1.25, -0.42), (0, 0, -1), 0.07, 0.06)
    # lágrimas de ônix sob os olhos e faixa na testa
    m.regua(C, (0.95, 0.3, -0.43), (0.82, -1.05, -0.36), unit((0.3, 0, -1)), 0.12, 0.06, arred=0.005)
    m.regua(C, (0.0, 1.85, -0.2), (1.05, 1.85, -0.2), unit((0, 0.6, -1)), 0.22, 0.08, arred=0.005)
    m.octaedro(L, (0.0, 1.88, -0.27), 0.14)
    m.sulco(O, (1.35, 1.2, -0.25), (1.55, -0.9, -0.25), unit((1, 0, -0.9)), 0.04, 0.04)
    return Peca("mascara_d", m, (-0.1, -2.6, -1.0), (2.5, 2.6, 0.6), 0.009,
                {"ouro": 12000, "casco": 2500, "luz": 500}, origem=ARAUTO_ROSTO, espelho="mascara_e",
                suav=1, angulo=30, h_conv=0.02)


def arauto_nucleo():
    m = Duro(["nucleo", "ouro"])
    O = "ouro"
    m.octaedro("nucleo", (0, 0, 0), 1.05)
    m.octaedro("nucleo", (0, 0, 0), 0.75, rot=rot_euler(y=45, x=35))
    for i in range(4):
        a = 2 * math.pi * (i + 0.5) / 4
        d = np.array([math.cos(a), math.sin(a), 0])
        m.lamina(O, d * 1.15 + np.array([0, 0, 0.55]), d * 0.45 + np.array([0, 0, -0.95]), 0.18, 0.08,
                 np.cross(d, (0, 0, 1)))
    _anel_n(m, O, (0, 0, 0.55), 8, 1.3, 1.08, 0.08, ch=0.02, rot=EIXO_Z, fase=math.pi / 8)
    return Peca("nucleo", m, (-1.45, -1.45, -1.3), (1.45, 1.45, 0.8), 0.01,
                {"nucleo": 3000, "ouro": 3500}, origem=ARAUTO_NUCLEO, suav=0, angulo=28, h_conv=0.02)


def arauto_asa():
    """Asa de lâminas: úmero de ônix com filete de ouro, sete penas-lâmina
    com veio rubi, engaste da gema e o encaixe da trombeta na ponta."""
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    a0, a1 = np.array([0.0, 0.0, 0.0]), np.array([9.0, 2.2, 0.8])
    m.viga(C, a0, a1, 1.1, 1.0, normal=(0, 1, 0), ch=0.25)
    d = unit(a1 - a0)
    nt = unit(np.array([0, 1, 0]) - d * d[1])
    filete(m, O, a0 + nt * 0.52 + d * 0.4, a1 + nt * 0.52 - d * 0.6, nt, 0.3, 0.08)
    m.prisma_n(O, (0, 0, -0.35), 8, 1.05, 0.55, ch=0.2, rot=EIXO_Z, fase=math.pi / 8)
    m.prisma_n(C, (0, 0, -0.92), 8, 0.6, 0.1, ch=0.04, rot=EIXO_Z, fase=math.pi / 8)
    m.octaedro(L, (0, 0, -1.0), 0.3)
    for i in range(7):
        t = 0.06 + 0.135 * i
        p = a0 + (a1 - a0) * t + np.array([0, -0.3, 0.05])
        dr = unit((0.22 + 0.1 * i, -1, 0.12))
        comp = 4.4 + 0.8 * i
        larg = 0.62 + 0.03 * i
        m.lamina(C, p, p + dr * comp, larg, 0.17, (1, 0, 0))
        u = unit(np.array([1.0, 0, 0]) - dr * dr[0])
        filete(m, O, p + u * larg * 0.92 + dr * 0.25, p + dr * comp * 0.9 + u * larg * 0.1, (0, 0, -1), 0.09, 0.12)
        m.regua(L, p + dr * comp * 0.08 - np.array([0, 0, 0.155]), p + dr * comp * 0.72 - np.array([0, 0, 0.05]),
                (0, 0, -1), 0.05, 0.06, arred=0.002)
    # engaste da gema (a gema é peça à parte, ponto fraco)
    g = np.array(ARAUTO_GEMA) - np.array(ARAUTO_OMBRO)
    m.bloco(O, g + np.array([0, 0, 0.35]), (0.78, 0.78, 0.32), ch=0.26)
    m.bloco(C, g + np.array([0, 0, 0.55]), (0.95, 0.95, 0.3), ch=0.3, rot=rot_euler(z=45))
    m.cilindro(O, g + np.array([0, 0, 0.1]), 0.2, 0.52, rot=EIXO_Z, op=SUBTRAIR)
    # encaixe da trombeta
    m.bloco(C, a1 + np.array([0, 0, 0.1]), (0.8, 0.9, 1.0), ch=0.25)
    m.prisma_n(O, a1 + np.array([0, 0, -0.6]), 8, 0.95, 0.12, ch=0.03, rot=EIXO_Z, fase=math.pi / 8)
    return Peca("asa_d", m, (-1.3, -7.6, -1.7), (14.6, 3.6, 2.3), 0.03,
                {"casco": 30000, "ouro": 10000, "luz": 1500}, origem=ARAUTO_OMBRO, espelho="asa_e",
                suav=1, angulo=28, h_conv=0.04)


def arauto_trombeta():
    """Trombeta-canhão: bainha de ônix, tubo e campânula de ouro facetados,
    garganta acesa (o disparo sai dali)."""
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    f8 = math.pi / 8
    m.prisma_n(C, (0, 0, -1.0), 8, 0.75, 3.0, ch=0.15, rot=EIXO_Z, fase=f8)
    for z in (-3.6, 1.6):
        m.prisma_n(O, (0, 0, z), 8, 0.82, 0.12, ch=0.03, rot=EIXO_Z, fase=f8)
    for i in range(8):
        a = 2 * math.pi * i / 8 + f8
        dd = np.array([math.cos(a), math.sin(a), 0])
        fenda(m, C, L, dd * 0.75 + np.array([0, 0, -3.0]), dd * 0.75 + np.array([0, 0, 1.0]), dd, 0.08)
    m.prisma_n(O, (0, 0, -6.4), 8, 0.42, 2.7, ch=0.04, rot=EIXO_Z, fase=f8)
    for z in (-5.0, -7.2):
        m.prisma_n(O, (0, 0, z), 8, 0.5, 0.1, ch=0.03, rot=EIXO_Z, fase=f8)
    _octogono(m, O, 0.0, 2.2, 0.45, 1.75, c=(0, 0, -8.5), rot=rot_euler(x=-90))
    m.cone(O, (0, 0, -8.7), (0, 0, -10.9), 0.28, 1.55, op=SUBTRAIR)
    m.prisma_n(L, (0, 0, -8.85), 8, 0.36, 0.05, rot=EIXO_Z, fase=f8)
    _anel_n(m, C, (0, 0, -10.62), 8, 1.86, 1.62, 0.09, ch=0.02, rot=EIXO_Z, fase=f8)
    return Peca("trombeta_d", m, (-2.1, -2.1, -11.0), (2.1, 2.1, 2.2), 0.018,
                {"casco": 9000, "ouro": 9000, "luz": 900}, origem=ARAUTO_TROMBETA, espelho="trombeta_e",
                suav=1, angulo=28, h_conv=0.03)


def arauto_gema():
    m = Duro(["nucleo", "ouro"])
    O = "ouro"
    m.octaedro("nucleo", (0, 0, 0), 0.62)
    for i in range(4):
        a = 2 * math.pi * (i + 0.5) / 4
        d = np.array([math.cos(a), math.sin(a), 0])
        m.lamina(O, d * 0.72 + np.array([0, 0, 0.3]), d * 0.25 + np.array([0, 0, -0.55]), 0.13, 0.06,
                 np.cross(d, (0, 0, 1)))
    return Peca("gema", m, (-0.9, -0.9, -0.8), (0.9, 0.9, 0.6), 0.008, {"nucleo": 1500, "ouro": 1800},
                suav=0, angulo=28, h_conv=0.015, isolada=True)


def arauto_halo():
    """Um dos 12 segmentos da auréola (anel de raio 7,5 em torno de Z)."""
    m = Duro(["ouro", "casco", "luz"])
    C, O, L = "casco", "ouro", "luz"
    m.bloco(O, (7.5, 0, 0), (0.5, 1.7, 0.3), ch=0.12)
    m.bloco(C, (7.0, 0, 0.12), (0.3, 1.5, 0.35), ch=0.08)
    m.lamina(O, (7.9, 0, 0), (11.4, 0, 0), 0.55, 0.12, (0, 1, 0))
    m.lamina(C, (7.7, 0, 0.18), (9.6, 0, 0.18), 0.34, 0.1, (0, 1, 0))
    m.octaedro(L, (7.5, 0, -0.34), 0.26)
    for y in (-1.15, 1.15):
        m.sulco(O, (7.0, y, -0.3), (8.0, y, -0.3), (0, 0, -1), 0.05, 0.04)
    return Peca("halo", m, (6.4, -2.0, -0.75), (11.7, 2.0, 0.75), 0.012,
                {"ouro": 4500, "casco": 1000, "luz": 150}, suav=0, angulo=28, h_conv=0.02, isolada=True)


# =============================================================================
#  O TRONO SUPREMO — estrado flutuante de Zênite (~27 m de diâmetro): três
#  degraus octogonais, escadaria frontal, obeliscos, anéis antigravidade e o
#  espigão invertido. Em cima: o trono central (Xerion, ouro), os laterais
#  (Kravos e Nyxara, rubi), a Coroa Suprema flutuando e as figuras sentadas.
# =============================================================================
TRONO_C = (0.0, 2.4, 1.5)
TRONO_L = (7.8, 1.2, 3.0)
TRONO_COROA = (0.0, 12.5, -0.5)


def trono_base():
    m = Duro(["casco", "ouro", "luz", "luz_motor"])
    C, O, L = "casco", "ouro", "luz"
    _octogono(m, C, -2.4, 0.0, 12.0, 13.0, k=0.06)
    _octogono(m, O, -0.32, 0.1, 13.12, 13.12, k=0.02)
    _octogono(m, C, -6.0, -2.4, 7.5, 12.0, k=0.06)
    _octogono(m, O, -6.15, -5.85, 7.65, 7.65, k=0.02)
    _octogono(m, C, -9.0, -6.0, 4.0, 7.5, k=0.05)
    _octogono(m, O, -9.12, -8.85, 4.1, 4.1, k=0.02)
    m.lamina(C, (0, -8.5, 0), (0, -20.0, 0), 3.6, 3.6, (1, 0, 0))
    m.lamina(O, (0, -16.0, 0), (0, -20.4, 0), 1.25, 1.25, (1, 0, 0))
    _octogono(m, C, 0.0, 1.2, 10.5, 10.0, k=0.05)
    _octogono(m, O, 1.08, 1.3, 10.02, 10.02, k=0.02)
    _octogono(m, C, 1.2, 2.4, 6.5, 6.0, k=0.05)
    _octogono(m, O, 2.28, 2.5, 6.02, 6.02, k=0.02)
    # escadaria frontal (-Z) com focinhos de ouro
    for k in range(1, 7):
        zf = -12.4 + 1.1 * (k - 1)
        m.bloco(C, (0, 0.2 * k, (zf - 4.8) * 0.5), (2.3, 0.2 * k, (-4.8 - zf) * 0.5), ch=0.04)
        filete(m, O, (-2.3, 0.4 * k, zf), (2.3, 0.4 * k, zf), (0, 1, 0), 0.1, 0.06)
    for s in (-1, 1):
        m.bloco(C, (2.7 * s, 1.5, -8.6), (0.4, 1.5, 3.9), ch=0.12, cortes=[(unit((0, 1, -0.38)), (0, 0.9, 0))])
        m.lamina(O, (2.7 * s, 2.4, -12.0), (2.7 * s, 5.2, -12.0), 0.32, 0.32, unit((1, 0, 1)))
    # fendas rubi nos flancos, obeliscos nos vértices e anéis antigravidade
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.array([-d[2], 0, d[0]])
        nn = unit(d + np.array([0, -1.0 / 2.4, 0]))
        for off in (-3.0, 0.0, 3.0):
            p = d * 12.45 + t * off
            fenda(m, C, L, p + np.array([0, -2.05, 0]) - d * 0.35, p + np.array([0, -0.45, 0]) + d * 0.3, nn, 0.16)
        nn2 = unit(d + np.array([0, (7.5 - 12.0) / 3.6, 0]))
        p2 = d * 9.75 + np.array([0, -4.2, 0])
        fenda(m, C, L, p2 - t * 2.4, p2 + t * 2.4, nn2, 0.18)
        a2 = 2 * math.pi * i / 8
        dv = np.array([math.cos(a2), 0, math.sin(a2)])
        if i != 6:
            pv = dv * 12.0
            m.bloco(C, pv + np.array([0, 0.35, 0]), (0.75, 0.35, 0.75), ch=0.12, rot=rot_euler(y=-math.degrees(a2)))
            m.lamina(C, pv + np.array([0, 0.6, 0]), pv + np.array([0, 7.4, 0]), 0.62, 0.62, unit((1, 0, 1)))
            m.lamina(O, pv + np.array([0, 6.1, 0]), pv + np.array([0, 7.9, 0]), 0.2, 0.2, unit((1, 0, 1)))
            for j in range(3):
                m.caixa(C, pv + np.array([0, 1.6 + j * 1.3, 0]), (0.5, 0.06, 0.5), rot=rot_euler(y=45), op=SUBTRAIR)
                m.caixa(L, pv + np.array([0, 1.6 + j * 1.3, 0]), (0.46, 0.045, 0.46), rot=rot_euler(y=45))
        if i % 2 == 0:
            pa = dv * 9.2 + np.array([0, -2.45, 0])
            _anel_n(m, O, pa, 8, 1.6, 1.25, 0.1, ch=0.03, fase=math.pi / 8)
            m.prisma_n("luz_motor", pa + np.array([0, -0.02, 0]), 8, 1.25, 0.05, fase=math.pi / 8)
    return Peca("base", m, (-14.4, -20.8, -14.4), (14.4, 8.3, 14.4), 0.06,
                {"casco": 80000, "ouro": 30000, "luz": 5000, "luz_motor": 600}, suav=1, angulo=28, h_conv=0.08)


def _cadeira(m, C, O, L, A, alto, larg, assento, aur_r, raios):
    """Trono genérico: plinto, assento, braços com garras, espaldar ogival
    com moldura de ouro, pináculos e auréola de raios atrás."""
    m.bloco(C, (0, 0.4, 0.3), (larg + 0.7, 0.4, 2.2), ch=0.15)
    m.bloco(C, (0, assento * 0.5 + 0.4, 0.4), (larg, assento * 0.5 - 0.1, 1.4), ch=0.18)
    m.bloco(O, (0, assento + 0.06, 0.3), (larg - 0.1, 0.06, 1.3), ch=0.03)
    esp = [(-larg - 0.1, assento - 0.2), (larg + 0.1, assento - 0.2), (larg + 0.3, alto * 0.66), (0, alto),
           (-larg - 0.3, alto * 0.66)]
    placa_xy(m, O, _escalar(esp, 1.1, (0, alto * 0.55)), 1.55, 2.0, kb=0.06)
    placa_xy(m, C, esp, 1.4, 2.2, kb=0.1)
    placa_xy(m, A, _escalar(esp, 0.55, (0, alto * 0.6)), 1.3, 1.5, kb=0.05)
    m.octaedro(L, (0, alto * 0.8, 1.28), 0.42)
    for s in (-1, 1):
        m.bloco(C, (s * (larg + 0.3), assento + 0.45, 0.2), (0.35, 0.3, 1.45), ch=0.1)
        m.lamina(O, (s * (larg + 0.3), assento + 0.45, -1.15), (s * (larg + 0.3), assento + 0.05, -2.0), 0.32, 0.26,
                 (1, 0, 0))
        m.bloco(C, (s * (larg + 0.3), assento * 0.5 + 0.4, 0.3), (0.3, assento * 0.5, 1.3), ch=0.1)
        filete(m, O, (s * (larg + 0.62), 0.8, -1.0), (s * (larg + 0.62), assento + 0.15, -1.0), (s, 0, 0), 0.1, 0.06)
        m.lamina(O, (s * (larg + 0.2), alto * 0.62, 1.8), (s * (larg + 0.75), alto * 1.12, 1.8), 0.35, 0.2, (1, 0, 0))
    m.lamina(O, (0, alto * 0.95, 1.8), (0, alto * 1.28, 1.8), 0.4, 0.22, (1, 0, 0))
    filete(m, L, (0, assento + 0.6, 1.27), (0, alto * 0.72, 1.27), (0, 0, -1), 0.06, 0.05)
    # auréola: disco de ouro, miolo de ônix e raios alternados
    cz = 2.6
    m.prisma_n(O, (0, alto * 0.66, cz), 16, aur_r, 0.12, ch=0.04, rot=EIXO_Z)
    m.prisma_n(C, (0, alto * 0.66, cz - 0.08), 16, aur_r * 0.82, 0.16, ch=0.04, rot=EIXO_Z)
    for i in range(raios):
        a = 2 * math.pi * i / raios
        d = np.array([math.cos(a), math.sin(a), 0])
        c0 = np.array([0, alto * 0.66, cz])
        comp = aur_r * (1.55 if i % 2 == 0 else 1.3)
        m.lamina(O, c0 + d * aur_r * 0.95, c0 + d * comp, 0.3, 0.09, np.cross((0, 0, 1), d))


def trono_cadeira_c():
    m = Duro(["casco", "ouro", "luz", "acento"])
    _cadeira(m, "casco", "ouro", "luz", "acento", 13.5, 1.6, 2.2, 4.6, 16)
    return Peca("cadeira_c", m, (-7.4, -0.1, -2.3), (7.4, 17.9, 3.0), 0.03,
                {"casco": 25000, "ouro": 25000, "luz": 1200, "acento": 2500}, origem=TRONO_C, suav=1, angulo=28,
                h_conv=0.04)


def trono_cadeira_l():
    m = Duro(["casco", "ouro", "luz", "acento"])
    _cadeira(m, "casco", "ouro", "luz", "acento", 9.2, 1.3, 1.9, 3.0, 12)
    return Peca("cadeira_l", m, (-4.9, -0.1, -2.3), (4.9, 12.2, 3.0), 0.024,
                {"casco": 15000, "ouro": 14000, "luz": 800, "acento": 2000}, suav=1, angulo=28, h_conv=0.035,
                isolada=True)


def trono_coroa():
    """A Coroa Suprema (núcleo do chefe): aro de ouro com doze pontas,
    rubis no aro e o grande cristal flutuando no meio."""
    m = Duro(["ouro", "casco", "luz", "nucleo"])
    C, O, L = "casco", "ouro", "luz"
    _anel_n(m, O, (0, 0, 0), 12, 2.0, 1.72, 0.45, ch=0.08, fase=math.pi / 12)
    _anel_n(m, C, (0, -0.52, 0), 12, 1.95, 1.7, 0.1, ch=0.02, fase=math.pi / 12)
    for i in range(12):
        a = 2 * math.pi * i / 12
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.array([-d[2], 0, d[0]])
        alto = 2.4 if i % 2 == 0 else 1.5
        m.lamina(O, d * 1.88 + np.array([0, 0.3, 0]), d * 2.25 + np.array([0, alto, 0]), 0.36, 0.1, t)
        m.octaedro(L, d * 2.03 + np.array([0, -0.02, 0]), 0.17, rot=base(t, (0, 1, 0)))
        if i % 2 == 0:
            m.octaedro(L, d * 2.2 + np.array([0, alto + 0.12, 0]), 0.12)
    m.octaedro("nucleo", (0, 0.55, 0), 1.15)
    m.octaedro("nucleo", (0, 0.55, 0), 0.8, rot=rot_euler(y=45))
    return Peca("coroa", m, (-2.7, -0.8, -2.7), (2.7, 2.85, 2.7), 0.009,
                {"ouro": 15000, "casco": 2000, "luz": 1500, "nucleo": 1500}, origem=TRONO_COROA, suav=0,
                angulo=28, h_conv=0.02)


def trono_figura():
    """Imperador sentado (silhueta estatuária, usada se não houver busto):
    manto facetado, gola alta de ouro, ombreiras, braços nos braços do trono."""
    m = Duro(["manto", "ouro", "pele", "luz"])
    M, O, P = "manto", "ouro", "pele"
    m.bloco(M, (0, 0.35, -0.3), (0.75, 0.35, 0.85), ch=0.14)
    m.prisma(M, [(-0.78, -1.62), (0.78, -1.62), (0.72, -0.85), (-0.72, -0.85)], -2.2, 0.35, kb=0.05,
             cortes=[(unit((0, 0.18, -1)), (0, -2.2, -1.62)), (unit((1, 0.08, 0)), (0.78, -2.2, 0)),
                     (unit((-1, 0.08, 0)), (-0.78, -2.2, 0))])
    m.prisma(M, [(-0.7, -0.35), (0.7, -0.35), (0.85, 0.2), (0.6, 0.45), (-0.6, 0.45), (-0.85, 0.2)], 0.4, 2.65,
             kb=0.06, cortes=[(unit((1, -0.15, 0)), (0.85, 2.65, 0)), (unit((-1, -0.15, 0)), (-0.85, 2.65, 0)),
                              (unit((0, 0.1, -1)), (0, 2.65, -0.35))])
    placa_xy(m, O, [(-0.9, 2.35), (0.9, 2.35), (1.25, 4.2), (0.75, 4.65), (-0.75, 4.65), (-1.25, 4.2)], 0.33, 0.52,
             kb=0.04)
    placa_xy(m, M, [(-0.75, 2.5), (0.75, 2.5), (1.05, 4.05), (0.62, 4.45), (-0.62, 4.45), (-1.05, 4.05)], 0.3, 0.36,
             kb=0.03)
    m.bloco(O, (0, 0.56, -0.05), (0.73, 0.1, 0.43), ch=0.04)
    m.octaedro("luz", (0, 0.56, -0.5), 0.13)
    for s in (-1, 1):
        m.bloco(O, (s * 0.95, 2.45, 0.0), (0.45, 0.17, 0.55), ch=0.07, rot=rot_euler(z=-20 * s))
        m.bloco(O, (s * 1.25, 2.2, 0.0), (0.2, 0.12, 0.5), ch=0.05, rot=rot_euler(z=-48 * s))
        m.viga(M, (s * 0.98, 2.3, 0.0), (s * 1.15, 1.25, -0.22), 0.44, 0.44, ch=0.1)
        m.viga(M, (s * 1.15, 1.2, -0.25), (s * 1.2, 1.08, -1.25), 0.38, 0.38, ch=0.08)
        m.bloco(O, (s * 1.18, 1.15, -0.85), (0.22, 0.22, 0.25), ch=0.06)
        m.bloco(P, (s * 1.2, 1.05, -1.48), (0.15, 0.12, 0.22), ch=0.05)
        filete(m, O, (s * 0.3, 2.3, -0.37), (s * 0.3, 0.7, -0.37), (0, 0, -1), 0.07, 0.04)
        filete(m, O, (s * 0.3, 0.25, -1.66), (s * 0.34, -2.15, -2.05), unit((0, 0.18, -1)), 0.07, 0.04)
    m.prisma_n(P, (0, 2.82, 0.05), 8, 0.17, 0.2, fase=math.pi / 8)
    return Peca("figura", m, (-1.7, -2.35, -2.2), (1.7, 4.8, 0.75), 0.0105,
                {"manto": 12000, "ouro": 7000, "pele": 600, "luz": 100}, suav=1, angulo=30, h_conv=0.02,
                isolada=True)


def trono_cabeca():
    """Cabeça estatuária com meia-máscara de ouro e diadema de pontas."""
    m = Duro(["pele", "ouro", "luz"])
    P, O, L = "pele", "ouro", "luz"
    m.bloco(P, (0, 0.42, 0.0), (0.24, 0.31, 0.27), ch=0.09,
            cortes=[(unit((1, -0.7, 0)), (0.24, -0.05, 0)), (unit((-1, -0.7, 0)), (-0.24, -0.05, 0)),
                    (unit((0, -0.5, -1)), (0, -0.12, -0.27))])
    m.lamina(P, (0, 0.47, -0.25), (0, 0.32, -0.34), 0.07, 0.05, (1, 0, 0))
    m.bloco(O, (0, 0.53, -0.22), (0.27, 0.085, 0.09), ch=0.03,
            cortes=[(unit((1, 0, -1)), (0.17, 0, -0.05)), (unit((-1, 0, -1)), (-0.17, 0, -0.05))])
    for s in (-1, 1):
        m.caixa(O, (s * 0.1, 0.53, -0.3), (0.06, 0.02, 0.06), rot=rot_euler(z=-10 * s), op=SUBTRAIR)
        m.caixa(L, (s * 0.1, 0.53, -0.28), (0.055, 0.014, 0.04), rot=rot_euler(z=-10 * s))
    _anel_n(m, O, (0, 0.74, 0.0), 8, 0.28, 0.2, 0.06, ch=0.015, fase=math.pi / 8)
    for i in range(8):
        a = 2 * math.pi * i / 8 - math.pi / 2
        d = np.array([math.cos(a), 0, math.sin(a)])
        alto = 0.55 if i == 0 else (0.35 if i % 2 == 0 else 0.24)
        m.lamina(O, d * 0.27 + np.array([0, 0.76, 0]), d * 0.33 + np.array([0, 0.76 + alto, 0]), 0.06, 0.025,
                 np.array([-d[2], 0, d[0]]))
    m.octaedro(L, (0, 0.78, -0.3), 0.05)
    return Peca("cabeca", m, (-0.45, -0.1, -0.5), (0.45, 1.45, 0.45), 0.0045,
                {"pele": 4500, "ouro": 4500, "luz": 150}, suav=1, angulo=30, h_conv=0.01, isolada=True)


# =============================================================================
#  CIDADELA DE ZÊNITE — peças para MultiMesh (unidades: o jogo escala ~x8)
# =============================================================================
def _faces_oct(i, n=8):
    a = 2 * math.pi * (i + 0.5) / n
    return np.array([math.cos(a), 0, math.sin(a)]), np.array([-math.sin(a), 0, math.cos(a)])


def cid_torre_a():
    """Torre octogonal em três recuos, nervuras de ouro, janelas rubi,
    coroa de pontas e agulha central."""
    m = Duro(["casco", "ouro", "luz", "luz_ambar"])
    C, O, L = "casco", "ouro", "luz"
    _octogono(m, C, 0.0, 0.8, 1.6, 1.45)
    _octogono(m, O, 0.78, 0.95, 1.43, 1.43, k=0.01)
    _octogono(m, C, 0.9, 6.0, 1.25, 1.1)
    _octogono(m, O, 5.95, 6.12, 1.14, 1.14, k=0.01)
    _octogono(m, C, 6.05, 9.0, 0.95, 0.85)
    _octogono(m, O, 8.95, 9.12, 0.88, 0.88, k=0.01)
    _octogono(m, C, 9.05, 10.6, 0.7, 0.6)
    _octogono(m, "luz_ambar", 10.55, 10.75, 0.55, 0.55, k=0.01)
    _octogono(m, O, 10.7, 10.95, 0.66, 0.6, k=0.01)
    for i in range(8):
        d, t = _faces_oct(i)
        incl = 0.15 / 5.1
        nn = unit(d + np.array([0, incl, 0]))
        r = lambda y: 1.25 - 0.15 * (y - 0.9) / 5.1
        fenda(m, C, L, d * r(1.3) + np.array([0, 1.3, 0]), d * r(5.6) + np.array([0, 5.6, 0]), nn, 0.1)
        r2 = lambda y: 0.95 - 0.1 * (y - 6.05) / 2.95
        fenda(m, C, L, d * r2(6.5) + np.array([0, 6.5, 0]), d * r2(8.6) + np.array([0, 8.6, 0]), nn, 0.08)
        a2 = 2 * math.pi * i / 8
        dv = np.array([math.cos(a2), 0, math.sin(a2)])
        filete(m, O, dv * 1.33 + np.array([0, 1.0, 0]), dv * 1.2 + np.array([0, 5.9, 0]), dv, 0.06, 0.12)
        m.lamina(O, dv * 0.6 + np.array([0, 10.9, 0]), dv * 0.85 + np.array([0, 11.9 if i % 2 == 0 else 11.4, 0]),
                 0.09, 0.04, np.array([-dv[2], 0, dv[0]]))
    m.lamina(C, (0, 10.6, 0), (0, 14.2, 0), 0.38, 0.38, unit((1, 0, 1)))
    m.lamina(O, (0, 13.2, 0), (0, 15.0, 0), 0.14, 0.14, unit((1, 0, 1)))
    return Peca("torre_a", m, (-1.75, -0.1, -1.75), (1.75, 15.2, 1.75), 0.025,
                {"casco": 5000, "ouro": 3000, "luz": 1200, "luz_ambar": 150}, suav=1, angulo=30, h_conv=0.04,
                isolada=True)


def cid_torre_b():
    """Zigurate-agulha: degraus quadrados chanfrados, arcobotantes, grade
    de janelas e agulha de ouro com farol rubi."""
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    niveis = [(0.0, 2.0, 1.8), (2.0, 4.8, 1.45), (4.8, 8.4, 1.1), (8.4, 10.8, 0.8)]
    for (y0, y1, h) in niveis:
        m.bloco(C, (0, (y0 + y1) * 0.5, 0), (h, (y1 - y0) * 0.5, h), ch=0.12)
        m.bloco(O, (0, y1 - 0.04, 0), (h + 0.06, 0.07, h + 0.06), ch=0.04)
        for k in range(4):
            R = rot_euler(y=90 * k)
            for xx in (-h * 0.5, 0.0, h * 0.5):
                a = R @ np.array([xx, y0 + 0.4, -h])
                b = R @ np.array([xx, y1 - 0.4, -h])
                fenda(m, C, L, a, b, R @ np.array([0, 0, -1.0]), 0.09)
    for k in range(4):
        R = rot_euler(y=90 * k)
        m.lamina(C, R @ np.array([0, 8.2, -1.05]), R @ np.array([0, 0.3, -2.25]), 0.5, 0.12, R @ np.array([0, 1.0, -1.0]))
        filete(m, O, R @ np.array([0, 7.8, -1.25]), R @ np.array([0, 0.6, -2.2]), R @ np.array([0, 0.15, -1.0]),
               0.06, 0.06)
    m.lamina(C, (0, 10.7, 0), (0, 17.0, 0), 0.75, 0.75, unit((1, 0, 1)))
    m.lamina(O, (0, 14.5, 0), (0, 17.4, 0), 0.32, 0.32, unit((1, 0, 1)))
    m.octaedro(L, (0, 12.0, 0), 0.62, rot=rot_euler(y=45))
    return Peca("torre_b", m, (-2.4, -0.1, -2.4), (2.4, 17.5, 2.4), 0.028,
                {"casco": 6000, "ouro": 3000, "luz": 1500}, suav=1, angulo=30, h_conv=0.04, isolada=True)


def cid_obelisco():
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    m.bloco(C, (0, 0.3, 0), (0.9, 0.3, 0.9), ch=0.08)
    m.bloco(O, (0, 0.7, 0), (0.7, 0.1, 0.7), ch=0.03)
    tp = (0.5 - 0.32) / 7.2
    m.prisma(C, [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)], 0.8, 8.0, kb=0.03,
             cortes=[(unit((1, tp, 0)), (0.5, 0.8, 0)), (unit((-1, tp, 0)), (-0.5, 0.8, 0)),
                     (unit((0, tp, 1)), (0, 0.8, 0.5)), (unit((0, tp, -1)), (0, 0.8, -0.5))])
    m.lamina(O, (0, 7.95, 0), (0, 9.2, 0), 0.46, 0.46, unit((1, 0, 1)))
    for k in range(4):
        R = rot_euler(y=90 * k)
        r = lambda y: 0.5 - tp * (y - 0.8)
        fenda(m, C, L, R @ np.array([0, 1.4, -r(1.4)]), R @ np.array([0, 7.2, -r(7.2)]), R @ np.array([0, tp, -1.0]),
              0.06)
        for j in range(6):
            y = 1.8 + j * 0.95
            fenda(m, C, L, R @ np.array([-0.24, y, -r(y)]), R @ np.array([-0.1, y, -r(y)]), R @ np.array([0, tp, -1.0]),
                  0.05)
            fenda(m, C, L, R @ np.array([0.1, y + 0.3, -r(y)]), R @ np.array([0.24, y + 0.3, -r(y)]),
                  R @ np.array([0, tp, -1.0]), 0.05)
    return Peca("obelisco", m, (-1.0, -0.1, -1.0), (1.0, 9.3, 1.0), 0.016,
                {"casco": 2500, "ouro": 1500, "luz": 900}, suav=1, angulo=30, h_conv=0.03, isolada=True)


def cid_bloco():
    """Bloco-palácio: colunata com fachada rubi recuada, cornija de ouro,
    terraço e pináculos."""
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    m.bloco(C, (0, 1.75, 0), (3.0, 1.75, 3.0), ch=0.15)
    m.bloco(O, (0, 3.52, 0), (3.12, 0.08, 3.12), ch=0.03)
    m.bloco(C, (0, 3.85, 0), (2.4, 0.3, 2.4), ch=0.1)
    m.bloco(C, (0, 4.4, 0.6), (1.2, 0.3, 1.0), ch=0.08)
    for k in range(4):
        R = rot_euler(y=90 * k)
        m.caixa(C, R @ np.array([0, 1.6, -3.0]), (2.65, 1.3, 0.35) if k % 2 == 0 else (0.35, 1.3, 2.65), op=SUBTRAIR)
        for xx in np.linspace(-2.3, 2.3, 7):
            m.prisma_n(C, R @ np.array([xx, 1.6, -3.12]), 6, 0.13, 1.32, ch=0.03)
            m.bloco(O, R @ np.array([xx, 2.92, -3.12]), (0.17, 0.05, 0.17), ch=0.02)
        for xx in np.linspace(-1.95, 1.95, 6):
            for y in (1.0, 2.2):
                p = R @ np.array([xx, y, -2.65])
                m.caixa(L, p, (0.14, 0.32, 0.03) if k % 2 == 0 else (0.03, 0.32, 0.14))
        a2 = math.radians(45 + 90 * k)
        d = np.array([math.cos(a2), 0, math.sin(a2)])
        m.lamina(O, d * 3.1 + np.array([0, 3.5, 0]), d * 3.1 + np.array([0, 5.3, 0]), 0.16, 0.16, unit((1, 0, 1)))
    return Peca("bloco", m, (-3.4, -0.1, -3.4), (3.4, 5.5, 3.4), 0.014,
                {"casco": 6000, "ouro": 2500, "luz": 1500}, suav=1, angulo=30, h_conv=0.03, isolada=True)


def cid_ponte():
    """Ponte suspensa (ao longo de X): tabuleiro, arco inferior, guardas de
    ouro, luzes rubi e o portal-pilone no meio."""
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    m.bloco(C, (0, 0, 0), (12.0, 0.35, 1.4), ch=0.1)
    m.bloco(C, (0, -1.25, 0), (12.0, 0.95, 1.15), ch=0.1)
    m.cilindro(C, (0, -9.6, 0), 1.3, 9.4, rot=EIXO_Z, op=SUBTRAIR)
    for s in (-1, 1):
        filete(m, O, (-12, 0.6, 1.3 * s), (12, 0.6, 1.3 * s), (0, 1, 0), 0.1, 0.5)
        for x in np.arange(-11, 12, 2.0):
            m.bloco(O, (x, 0.75, 1.3 * s), (0.1, 0.42, 0.1), ch=0.03)
        filete(m, L, (-11.5, -0.45, 1.42 * s), (11.5, -0.45, 1.42 * s), (0, 0, s), 0.08, 0.04)
        m.lamina(C, (0, 0.3, 1.55 * s), (0, 4.6, 1.55 * s), 0.6, 0.22, (1, 0, 0))
        m.lamina(O, (0, 3.6, 1.55 * s), (0, 5.0, 1.55 * s), 0.2, 0.1, (1, 0, 0))
        for x in (-12.0, 12.0):
            m.bloco(C, (x, -0.8, 0), (0.6, 1.6, 1.6), ch=0.12)
    return Peca("ponte", m, (-12.8, -2.6, -2.0), (12.8, 5.2, 2.0), 0.035,
                {"casco": 6000, "ouro": 3500, "luz": 600}, suav=1, angulo=30, h_conv=0.05, isolada=True)


def cid_muralha():
    """Muralha-fachada do cânion (ao longo de Z; a fachada olha para +X):
    pilastras afiladas, faixas de janelas rubi, cornija e ameias."""
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    m.bloco(C, (-1.5, 15.0, 0), (1.5, 15.0, 10.0), ch=0.2)
    for z in (-7.5, -2.5, 2.5, 7.5):
        m.prisma(C, [(0, -0.6), (1.2, -0.42), (1.2, 0.42), (0, 0.6)], 0.0, 28.5, kb=0.06, c=(0, 0, z),
                 cortes=[(unit((1, 0.025, 0)), (1.2, 0, 0))])
        m.bloco(O, (0.5, 28.6, z), (0.75, 0.25, 0.7), ch=0.06)
        m.lamina(O, (0.45, 28.8, z), (0.45, 31.2, z), 0.32, 0.32, unit((1, 0, 1)))
    for y in np.arange(2.5, 27.0, 3.0):
        for z0 in (-5.0, 0.0, 5.0):
            m.sulco(C, (0, y, z0 - 1.8), (0, y, z0 + 1.8), (1, 0, 0), 0.35, 0.12)
            m.caixa(L, (-0.06, y, z0), (0.04, 0.12, 1.75))
    m.bloco(O, (-1.2, 29.9, 0), (1.9, 0.15, 10.0), ch=0.05)
    for z in np.arange(-9.0, 9.5, 2.0):
        m.bloco(C, (-0.6, 30.5, z), (0.5, 0.5, 0.55), ch=0.08)
    return Peca("muralha", m, (-3.2, -0.1, -10.3), (1.6, 31.4, 10.3), 0.05,
                {"casco": 7000, "ouro": 2500, "luz": 1800}, suav=1, angulo=30, h_conv=0.06, isolada=True)


# =============================================================================
#  PRISÕES DE ZÊNITE — cela hexagonal suspensa, prisioneiros (silhuetas dos
#  povos de Ártemis) e o berço de estase onde a ala está presa.
# =============================================================================
def prisao_cela():
    m = Duro(["casco", "ouro", "luz", "campo"])
    C, O, L = "casco", "ouro", "luz"
    f6 = math.pi / 6
    for s in (-1, 1):
        m.prisma_n(C, (0, 1.9 * s, 0), 6, 1.3, 0.25, ch=0.1, fase=f6)
        m.prisma_n(O, (0, 1.62 * s, 0), 6, 1.36, 0.06, ch=0.015, fase=f6)
        for i in range(6):
            a = 2 * math.pi * i / 6 + f6
            d = np.array([math.cos(a), 0, math.sin(a)])
            m.sulco(C, d * 1.32 + np.array([0, 1.9 * s - 0.15, 0]), d * 1.32 + np.array([0, 1.9 * s + 0.15, 0]), d,
                    0.05, 0.04)
    m.lamina(C, (0, -2.1, 0), (0, -3.6, 0), 0.62, 0.62, unit((1, 0, 1)))
    m.lamina(O, (0, -3.0, 0), (0, -3.75, 0), 0.22, 0.22, unit((1, 0, 1)))
    m.lamina(C, (0, 2.1, 0), (0, 3.0, 0), 0.4, 0.4, unit((1, 0, 1)))
    _anel_n(m, O, (0, 2.75, 0), 6, 0.3, 0.18, 0.05, fase=f6)
    for i in range(6):
        a = 2 * math.pi * i / 6
        d = np.array([math.cos(a), 0, math.sin(a)])
        t = np.array([-d[2], 0, d[0]])
        m.bloco(O, d * 1.22, (0.07, 1.68, 0.07), ch=0.025, rot=base(t, (0, 1, 0)))
        m.octaedro(L, d * 1.05 + np.array([0, 1.6, 0]), 0.08)
        m.octaedro(L, d * 1.05 + np.array([0, -1.6, 0]), 0.08)
    m.prisma_n("campo", (0, 0, 0), 6, 1.14, 1.62, fase=f6)
    return Peca("cela", m, (-1.6, -3.85, -1.6), (1.6, 3.1, 1.6), 0.0105,
                {"casco": 5000, "ouro": 3500, "luz": 400, "campo": 200}, suav=1, angulo=30, h_conv=0.02,
                isolada=True)


def _boneco(m, P, pose):
    """Silhueta humanoide facetada (~1,75 m). pose: "pe" ou "joelhos"."""
    if pose == "pe":
        quadril = np.array([0, 0.95, 0])
        joelhos = [np.array([s * 0.11, 0.5, -0.03]) for s in (-1, 1)]
        tornoz = [np.array([s * 0.12, 0.07, 0.0]) for s in (-1, 1)]
        incl = 0.0
    else:
        quadril = np.array([0, 0.55, 0.1])
        joelhos = [np.array([s * 0.13, 0.12, -0.38]) for s in (-1, 1)]
        tornoz = [np.array([s * 0.12, 0.07, 0.12]) for s in (-1, 1)]
        incl = -14.0
    m.entrar(quadril, rot_euler(x=incl))
    m.bloco(P, (0, 0.03, 0), (0.16, 0.1, 0.11), ch=0.04)
    m.prisma(P, [(-0.15, -0.09), (0.15, -0.09), (0.19, 0.05), (0.12, 0.11), (-0.12, 0.11), (-0.19, 0.05)], 0.1, 0.62,
             kb=0.02, cortes=[(unit((1, -0.18, 0)), (0.19, 0.62, 0)), (unit((-1, -0.18, 0)), (-0.19, 0.62, 0))])
    m.prisma_n(P, (0, 0.68, 0.0), 6, 0.05, 0.05)
    m.bloco(P, (0, 0.82, -0.01), (0.085, 0.11, 0.1), ch=0.035,
            cortes=[(unit((1, -0.7, 0)), (0.085, -0.03, 0)), (unit((-1, -0.7, 0)), (-0.085, -0.03, 0))])
    for s in (-1, 1):
        m.octaedro("luz", (s * 0.035, 0.84, -0.1), 0.014)
        ombro = np.array([s * 0.2, 0.56, 0])
        cot = np.array([s * 0.27, 0.32, -0.08])
        mao = np.array([s * 0.1, 0.48 if pose == "pe" else 0.2, -0.22])
        m.viga(P, ombro, cot, 0.085, 0.085, ch=0.02)
        m.viga(P, cot, mao, 0.07, 0.07, ch=0.018)
        m.bloco(P, mao, (0.035, 0.05, 0.035), ch=0.012)
    m.sair()
    for j, k, t in zip((0, 1), joelhos, tornoz):
        s = -1 if j == 0 else 1
        h = quadril + np.array([s * 0.1, -0.02, 0])
        m.viga(P, h, k, 0.12, 0.12, ch=0.03)
        m.viga(P, k, t, 0.095, 0.095, ch=0.025)
        m.bloco(P, t + np.array([0, -0.03, -0.07]), (0.05, 0.035, 0.11), ch=0.015)


def prisao_prisioneiro_a():
    m = Duro(["corpo", "luz"])
    _boneco(m, "corpo", "pe")
    return Peca("prisioneiro_a", m, (-0.45, -0.05, -0.45), (0.45, 1.85, 0.4), 0.0045,
                {"corpo": 5000, "luz": 60}, suav=1, angulo=30, h_conv=0.01, isolada=True)


def prisao_prisioneiro_b():
    m = Duro(["corpo", "luz"])
    _boneco(m, "corpo", "joelhos")
    return Peca("prisioneiro_b", m, (-0.45, -0.05, -0.6), (0.45, 1.6, 0.45), 0.0045,
                {"corpo": 5000, "luz": 60}, suav=1, angulo=30, h_conv=0.01, isolada=True)


def prisao_berco():
    """Berço de estase (~14 m): anel-base, pedestal, quatro braços-garra
    curvados sobre a nave presa, emissores rubi."""
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    _anel_n(m, C, (0, -5.5, 0), 12, 6.0, 4.6, 0.5, ch=0.15, fase=math.pi / 12)
    _anel_n(m, O, (0, -4.96, 0), 12, 5.7, 4.9, 0.06, fase=math.pi / 12)
    _octogono(m, C, -9.5, -6.0, 2.6, 4.6, k=0.05)
    _octogono(m, O, -6.1, -5.9, 4.65, 4.65, k=0.02)
    m.lamina(C, (0, -9.0, 0), (0, -13.0, 0), 1.8, 1.8, unit((1, 0, 1)))
    for i in range(12):
        a = 2 * math.pi * (i + 0.5) / 12
        d = np.array([math.cos(a), 0, math.sin(a)])
        fenda(m, C, L, d * 6.05 + np.array([0, -5.85, 0]) - np.array([-d[2], 0, d[0]]) * 1.0,
              d * 6.05 + np.array([0, -5.85, 0]) + np.array([-d[2], 0, d[0]]) * 1.0, d, 0.14)
    for k in range(4):
        a = math.radians(45 + 90 * k)
        d = np.array([math.cos(a), 0, math.sin(a)])
        pts = [d * 5.3 + np.array([0, -5.0, 0]), d * 6.4 + np.array([0, -0.5, 0]), d * 5.4 + np.array([0, 3.4, 0]),
               d * 3.0 + np.array([0, 5.4, 0])]
        lado = np.array([-d[2], 0, d[0]])
        for j in range(3):
            m.viga(C, pts[j], pts[j + 1], 0.75 - 0.1 * j, 0.6 - 0.08 * j, normal=lado, ch=0.14)
            nrm = unit(np.cross(pts[j + 1] - pts[j], lado))
            if nrm.dot(d) > 0:
                nrm = -nrm
            m.regua(L, pts[j] + nrm * 0.3, pts[j + 1] + nrm * 0.27, nrm, 0.09, 0.06, arred=0.003)
            m.prisma_n(O, pts[j + 1], 8, 0.42 - 0.05 * j, 0.42, ch=0.1, rot=base(d, lado), fase=math.pi / 8)
            m.octaedro(L, pts[j + 1] - d * 0.45, 0.18)
        m.lamina(O, pts[3], pts[3] - d * 1.8 + np.array([0, -1.4, 0]), 0.36, 0.2, lado)
    return Peca("berco", m, (-7.2, -13.3, -7.2), (7.2, 6.6, 7.2), 0.026,
                {"casco": 15000, "ouro": 8000, "luz": 1500}, suav=1, angulo=30, h_conv=0.04, isolada=True)


# =============================================================================
#  PORTAL ANTIGO — anel dos Antigos (segmento de 22,5°) e destroços do túnel
# =============================================================================
def portal_anel():
    m = Duro(["casco", "ouro", "luz", "luz_ambar"])
    C, O, L = "casco", "ouro", "luz"
    h = math.radians(10.2)
    ri, re = 9.2, 11.0
    pts = [(ri * math.cos(h), -ri * math.sin(h)), (re * math.cos(h), -re * math.sin(h)),
           (re * math.cos(h), re * math.sin(h)), (ri * math.cos(h), ri * math.sin(h))]
    placa_xy(m, C, pts, -1.2, 1.2, kb=0.12)
    placa_xy(m, O, _escalar(pts, 1.04, (10.1, 0)), -0.5, 0.5, kb=0.04)
    for z in (-1.2, 1.2):
        for (y0, y1) in ((-1.2, -0.45), (0.45, 1.2)):
            m.bloco(O, (10.1, (y0 + y1) * 0.5, z), (0.35, (y1 - y0) * 0.5, 0.05), ch=0.03)
        m.octaedro(L, (10.1, 0, z), 0.22)
        for y in (-1.45, 1.45):
            fenda(m, C, L, (9.55, y, z), (10.65, y, z), (0, 0, -1 if z < 0 else 1), 0.07)
    m.regua("luz_ambar", (ri * math.cos(h) - 0.02, -1.4, 0), (ri * math.cos(h) - 0.02, 1.4, 0), (-1, 0, 0), 0.5, 0.08,
            arred=0.005)
    m.grelha(C, (re + 0.0, 0, 0), (0, 0, 1), (0, 1, 0), 5, 0.35, 1.6, 0.12, 0.06)
    return Peca("anel", m, (8.8, -2.3, -1.45), (11.4, 2.3, 1.45), 0.012,
                {"casco": 3500, "ouro": 2000, "luz": 300, "luz_ambar": 150}, suav=1, angulo=30, h_conv=0.02,
                isolada=True)


def portal_destroco_a():
    """Pedaço de casco da Armada partido: lâmina cortada, costelas expostas."""
    m = Duro(["casco", "ouro", "luz"])
    C, O, L = "casco", "ouro", "luz"
    m.lamina(C, (0, 0, 4.0), (0, 0, -5.0), 2.0, 1.0, (1, 0, 0), op_temp=TEMP_INICIO)
    m.lamina(C, (0.9, 0.3, 2.0), (2.8, -0.2, 4.4), 0.9, 0.25, (0, 0, 1))
    m.plano(C, unit((0.3, 0.25, 1)), (0, 0, 1.8), op=INTERSECTAR)
    m.plano(C, unit((-0.5, 0.2, 1)), (0, 0, 2.4), op=INTERSECTAR)
    for z in (-0.4, 0.6, 1.4):
        m.caixa(C, (0, 0.55, z), (1.4, 0.35, 0.18), op=SUBTRAIR)
    filete(m, O, (1.9, 0, 1.5), (0.1, 0, -4.8), (1, 0, 0), 0.08, 0.08)
    filete(m, O, (-1.9, 0, 1.5), (-0.1, 0, -4.8), (-1, 0, 0), 0.08, 0.08)
    fenda(m, C, L, (0.6, 0.36, 0.2), (0.15, 0.5, -3.5), unit((0.5, 1, 0)), 0.07)
    m.octaedro(L, (0, 0.2, 1.3), 0.3)
    return Peca("destroco_a", m, (-3.2, -1.3, -5.3), (3.2, 1.4, 4.6), 0.018,
                {"casco": 6000, "ouro": 1500, "luz": 300}, suav=1, angulo=28, h_conv=0.03, isolada=True)


def portal_destroco_b():
    """Fragmento de monólito antigo com glifos de ouro e fissura âmbar."""
    m = Duro(["casco", "ouro", "luz_ambar"])
    C, O = "casco", "ouro"
    m.prisma(C, [(-0.8, -0.5), (0.8, -0.5), (0.95, 0.4), (-0.95, 0.4)], -3.0, 3.0, kb=0.06,
             cortes=[(unit((0.5, 1, 0.1)), (0, 2.4, 0)), (unit((-0.6, 1, -0.2)), (0, 2.1, 0))])
    for j in range(5):
        y = -2.3 + j * 0.9
        m.bloco(O, (-0.3 + 0.15 * (j % 2), y, -0.52), (0.28, 0.06, 0.03), ch=0.015)
        m.bloco(O, (0.35, y + 0.3, -0.52), (0.06, 0.25, 0.03), ch=0.015)
    m.sulco(C, (0.5, -2.8, -0.45), (0.15, 1.8, -0.45), (0, 0, -1), 0.08, 0.12)
    m.regua("luz_ambar", (0.5, -2.8, -0.5), (0.15, 1.8, -0.5), (0, 0, -1), 0.04, 0.06, arred=0.003)
    return Peca("destroco_b", m, (-1.25, -3.25, -0.85), (1.25, 3.25, 0.75), 0.012,
                {"casco": 3500, "ouro": 1500, "luz_ambar": 300}, suav=1, angulo=28, h_conv=0.025, isolada=True)


PECAS = {
    "guarda": lambda: [guarda_corpo(), guarda_asa()],
    "sentinela": lambda: [sentinela_corpo(), sentinela_anel()],
    "torreta": lambda: [torreta_base(), torreta_cabeca()],
    "lanca": lambda: [lanca_corpo()],
    "arauto": lambda: [arauto_casco(), arauto_mascara(), arauto_nucleo(), arauto_asa(), arauto_trombeta(),
                       arauto_gema(), arauto_halo()],
    "trono": lambda: [trono_base(), trono_cadeira_c(), trono_cadeira_l(), trono_coroa(), trono_figura(),
                      trono_cabeca()],
    "cid": lambda: [cid_torre_a(), cid_torre_b(), cid_obelisco(), cid_bloco(), cid_ponte(), cid_muralha()],
    "prisao": lambda: [prisao_cela(), prisao_prisioneiro_a(), prisao_prisioneiro_b(), prisao_berco()],
    "portal": lambda: [portal_anel(), portal_destroco_a(), portal_destroco_b()],
}


# =============================================================================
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
                todas.update(antigas)
                continue
        print(nome)
        malhas = construir(nome, fn())
        _salvar_cache(nome, malhas)
        todas.update(malhas)
    sdf.exportar(todas, saida)
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

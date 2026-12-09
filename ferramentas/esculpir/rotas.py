"""
GALÁXIA X — rotas espaciais antigas (Cinturão de Ferro e Nebulosa Carmesim)
e rochas novas do fundo do mar de Nerídia, em alta definição.

Gera res://modelos3d/rotas.glb com:
  fragata_*      FRAGATA CORSÁRIA (chefe do Cinturão de Ferro e chefe padrão):
                 casco longo em camadas com placas remendadas, proa em cunha
                 com aríete, ponte de comando com janelas rebaixadas, antenas,
                 tanques, naceles com bocais de pétalas e aletas, hangar
                 ventral, torres de canhão duplo (pontos fracos) e o reator de
                 proa numa carcaça facetada (núcleo).
  olho_*         OLHO DA NEBULOSA (chefe da Nebulosa Carmesim): carapaça de
                 placas de quitina e cristal em camadas, pálpebras em lâminas,
                 íris facetada com anéis de lâminas e pupila em fenda, coroa de
                 cristais e 5 fragmentos-satélite lapidados com engaste.
  asteroide_N    asteroides com faces de fratura planas, crateras e arestas
                 vivas (versão cheia para os obstáculos e "_longe" para o campo
                 de fundo em MultiMesh).
  cristal_*      aglomerado de cristais da nebulosa e lascas flutuantes.
  estacao_*      estação corsária abandonada (ruína de superfície dura).
  mar_*          rochas, agulhas e arco do fundo do mar com estratos e
                 arestas de fratura (no lugar das de mar.glb).

Cada nó do .glb se chama "<modelo>_<pivô>__<campo>" ou, nas peças de
superfície dura, "<modelo>_<pivô>__pal-<campo0>-<campo1>-..." (paleta: o
índice da tinta vai no alfa da cor do vértice, R = oclusão, G = convexidade).
Tudo sai por DUAL CONTOURING (dc.py), sem Taubin, com normais separadas por
ângulo (quinas vivas).

Uso:  NUMBA_NUM_THREADS=2 python3 rotas.py [--rapido] [--so=fragata,olho,...]
"""
import math
import os
import sys
import time

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import (Modelo, rot_euler, SUBTRAIR, INTERSECTAR, UNIR, TEMP_INICIO,  # noqa: E402
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR)
import naves as NV  # noqa: E402  (kit de superfície dura: Duro, Peca, construir)
from naves import Duro, Peca, construir, unit, base, _final, _cristal  # noqa: E402

RAPIDO = NV.RAPIDO
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "rotas.glb")
CACHE = os.path.join(AQUI, "_cache_rotas_rapido" if RAPIDO else "_cache_rotas")


# =============================================================================
#  Utilidades
# =============================================================================
def _pd(m, campo, n, q, d, k=0.0, op=TEMP_INTERSECTAR):
    """Plano deslocado d para fora (inflar uma forma para fazer placas)."""
    n = unit(n)
    m.plano(campo, n, np.array(q, float) + n * d, k=k, op=op)


def eixos(x, y):
    """Base local->mundo com X ao longo de x e Y o mais perto de y (colunas)."""
    return base(x, y)


def frusto(m, campo, c, rot, n, r0, r1, z0, z1, fase=0.0, k=0.0, op_gravar=True, extra=()):
    """Tronco de pirâmide de n lados ao longo do Z local (apótema r0 em z0,
    r1 em z1): bocais, colares e carcaças facetadas sem cilindro."""
    m.entrar(c, rot)
    rr = max(r0, r1) / math.cos(math.pi / n) + 0.2
    m.cilindro(campo, (0, 0, (z0 + z1) * 0.5), abs(z1 - z0) * 0.5 + 0.1, rr, rot=rot_euler(x=90), op=TEMP_INICIO)
    s = (r1 - r0) / (z1 - z0)
    for i in range(n):
        a = fase + 2 * math.pi * i / n
        nn = unit((math.cos(a), math.sin(a), -s))
        m.plano(campo, nn, (math.cos(a) * r0, math.sin(a) * r0, z0), op=TEMP_INTERSECTAR)
    m.plano(campo, (0, 0, -1 if z1 > z0 else 1), (0, 0, z0), op=TEMP_INTERSECTAR)
    m.plano(campo, (0, 0, 1 if z1 > z0 else -1), (0, 0, z1), op=TEMP_INTERSECTAR)
    for (nn, q) in extra:
        m.plano(campo, nn, q, op=TEMP_INTERSECTAR)
    m.sair()
    if op_gravar:
        m.gravar(campo, k)


def _quadro(normal, u, giro=0.0):
    """Base local->mundo (colunas u, normal, w) destra, com giro em torno da normal."""
    nrm = unit(normal)
    uu = unit(np.array(u, float) - nrm * np.dot(u, nrm))
    if giro:
        w0 = np.cross(uu, nrm)
        g = math.radians(giro)
        uu = uu * math.cos(g) + w0 * math.sin(g)
    ww = np.cross(uu, nrm)
    return uu, nrm, ww


def placa(m, campo, c, normal, u, meia_u, meia_v, esp, ch=0.0, giro=0.0):
    """Chapa retangular apoiada na superfície (c sobre a face, normal da
    face): meia_u ao longo de u, meia_v no outro eixo do plano, espessura esp."""
    uu, nrm, ww = _quadro(normal, u, giro)
    R = np.stack([uu, nrm, ww], axis=1)
    m.bloco(campo, np.array(c, float) + nrm * esp * 0.5, (meia_u, esp * 0.5, meia_v), ch=ch, rot=R)


def rebites(m, campo, c, normal, u, meia_u, meia_v, esp, r=0.05, n_u=2, n_v=2, giro=0.0):
    """Rebites nas bordas de uma chapa feita por placa()."""
    uu, nrm, ww = _quadro(normal, u, giro)
    pts = []
    for i in range(n_u):
        for j in range(n_v):
            fu = -1 + 2 * i / max(n_u - 1, 1)
            fv = -1 + 2 * j / max(n_v - 1, 1)
            pts.append(np.array(c, float) + nrm * esp + uu * fu * (meia_u - r * 2.2) + ww * fv * (meia_v - r * 2.2))
    m.parafusos(campo, pts, r=r, h=r * 0.45, normal=tuple(nrm))


def rasgo(m, campo, luz, c, normal, u, meia_u, meia_v, prof, montantes=0, campo_m=None, fundo=None):
    """Janela/vigia rebaixada: rasgo seco na face, fundo aceso e montantes."""
    uu, nrm, ww = _quadro(normal, u)
    R = np.stack([uu, nrm, ww], axis=1)
    c = np.array(c, float)
    m.caixa(campo, c, (meia_u, prof, meia_v), rot=R, op=SUBTRAIR)
    fu = prof * 0.15 if fundo is None else fundo
    pf = prof * 0.8 if fundo is None else prof - fu
    m.bloco(luz, c - nrm * pf, (meia_u, fu, meia_v), rot=R)
    if montantes and campo_m:
        for x in np.linspace(-meia_u, meia_u, montantes + 2)[1:-1]:
            m.bloco(campo_m, c + uu * x - nrm * prof * 0.35, (0.045, prof * 0.45, meia_v), rot=R)


def local(c, planos):
    """Converte planos (normal, ponto no mundo) para o referencial de c."""
    c = np.array(c, float)
    return [(unit(n), tuple(np.array(q, float) - c)) for (n, q) in planos]


def contar(malhas):
    return sum(len(x.faces) for x in malhas.values())


# =============================================================================
#  Paleta: junta os campos de cada pivô numa malha (uma chamada de desenho)
# =============================================================================
def paletizar(nome, malhas, fusao=None, separados=(), origens=None):
    """malhas: {"<nome>_<peça>__<campo>": trimesh}. fusao: {grupo: [peças]}
    (peças do mesmo pivô viram uma malha só; origens dá o deslocamento de
    cada peça em relação ao grupo). Campos em 'separados' ficam à parte."""
    fusao = fusao or {}
    origens = origens or {}
    destino = {p: g for g, lista in fusao.items() for p in lista}
    pal = {}
    blocos = {}
    out = {}
    for no, mm in malhas.items():
        peca, campo = no[len(nome) + 1:].split("__")
        g = destino.get(peca, peca)
        desloc = np.asarray(origens.get(peca, (0, 0, 0)), float) - np.asarray(origens.get(g, (0, 0, 0)), float)
        if campo in separados:
            chave = "%s_%s__%s" % (nome, g, campo)
            if chave in out:
                out[chave] = _juntar([(out[chave], np.zeros(3)), (mm, desloc)])
            else:
                out[chave] = _juntar([(mm, desloc)])
            continue
        lista = pal.setdefault(g, [])
        if campo not in lista:
            lista.append(campo)
        blocos.setdefault(g, []).append((mm, campo, desloc))
    for g, itens in blocos.items():
        lista = pal[g]
        assert len(lista) <= 16, (nome, g, lista)
        vs, fs, ns, cs = [], [], [], []
        b = 0
        for mm, campo, desloc in itens:
            v = np.asarray(mm.vertices, float) + desloc
            c = np.asarray(mm.visual.vertex_colors, np.uint8).copy()
            c[:, 2] = 0
            c[:, 3] = 255 - 16 * lista.index(campo)
            vs.append(v)
            fs.append(np.asarray(mm.faces) + b)
            ns.append(np.asarray(mm.vertex_normals, float))
            cs.append(c)
            b += len(v)
        out["%s_%s__pal-%s" % (nome, g, "-".join(lista))] = _final(np.vstack(vs), np.vstack(fs), np.vstack(ns), np.vstack(cs))
    return out


def _juntar(itens):
    vs, fs, ns, cs = [], [], [], []
    b = 0
    for mm, desloc in itens:
        v = np.asarray(mm.vertices, float) + desloc
        vs.append(v)
        fs.append(np.asarray(mm.faces) + b)
        ns.append(np.asarray(mm.vertex_normals, float))
        cs.append(np.asarray(mm.visual.vertex_colors, np.uint8))
        b += len(v)
    return _final(np.vstack(vs), np.vstack(fs), np.vstack(ns), np.vstack(cs))


def decimar(mm, alvo, angulo=40.0):
    """Versão leve (LOD) de uma malha final: pyfqmr + cores do vértice mais
    próximo da original + normais separadas por ângulo."""
    import pyfqmr
    from scipy.spatial import cKDTree
    v = np.asarray(mm.vertices, float)
    f = np.asarray(mm.faces)
    # solda os vértices duplicados pelas normais separadas
    vu, inv = np.unique(np.round(v, 5), axis=0, return_inverse=True)
    fu = inv.reshape(-1)[f]
    s = pyfqmr.Simplify()
    s.setMesh(vu, fu)
    s.simplify_mesh(target_count=alvo, aggressiveness=6, preserve_border=True, verbose=False)
    vv, ff, _ = s.getMesh()
    _, idx = cKDTree(v).query(vv)
    cores = np.asarray(mm.visual.vertex_colors, np.uint8)[idx]
    v2, f2, n2, i2 = NV._normais_duras(vv, ff, angulo)
    return _final(v2, f2, n2, cores[i2])


# =============================================================================
#  FRAGATA CORSÁRIA (~45 m, proa em -Z). Pivôs (coordenadas do modelo):
#    torres de canhão em (±6.8, 3.0, -7) e (±6.8, -2.8, -1) (as de baixo
#    viradas 180° em Z), reator de proa em REATOR.
# =============================================================================
F_CAMPOS = ["casco", "escuro", "remendo", "metal", "amarelo", "luz", "luz_motor", "luz_vermelha"]
REATOR = np.array([0.0, 0.1, -20.4])
TORRES = [(-6.8, 3.0, -7.0), (6.8, 3.0, -7.0), (-6.8, -2.8, -1.0), (6.8, -2.8, -1.0)]
NACELE = np.array([8.3, -0.3, 0.0])


def _forma_casco(m, campo, d=0.0, extra=(), k_final=0.0):
    """Casco principal: seção hexagonal (quinas chanfradas), proa em cunha
    afinando para o colar do reator e popa estreitando."""
    m.caixa(campo, (0, -0.1, -0.5), (5.0 + d, 2.5 + d, 16.5 + d), op=TEMP_INICIO)
    for s in (-1, 1):
        _pd(m, campo, (s, 0, -0.38), (s * 4.8, 0, -7.0), d)          # proa em cunha (planta)
        _pd(m, campo, (s, 0.9, 0), (s * 4.1, 2.4, 0), d)             # quina superior
        _pd(m, campo, (s, -1.0, 0), (s * 3.9, -2.6, 0), d)           # quina inferior
        _pd(m, campo, (s, 0.55, -0.45), (s * 2.4, 2.4, -12.0), d)    # chanfro superior da proa
        _pd(m, campo, (s, -0.6, -0.45), (s * 2.2, -2.6, -11.0), d)   # chanfro inferior da proa
        _pd(m, campo, (s, 0, 0.3), (s * 5.0, 0, 12.0), d)            # popa estreitando
    _pd(m, campo, (0, -1, -0.17), (0, -2.6, -10.0), d)   # quilha sobe na proa
    _pd(m, campo, (0, 1, -0.13), (0, 2.4, -11.0), d)     # convés desce na proa
    for (n, q) in extra:
        m.plano(campo, unit(n), q, op=TEMP_INTERSECTAR)
    m.gravar(campo, k_final)


def _regiao(x0=None, x1=None, y0=None, y1=None, z0=None, z1=None):
    out = []
    for (n, q, lim) in (((-1, 0, 0), (x0, 0, 0), x0), ((1, 0, 0), (x1, 0, 0), x1),
                        ((0, -1, 0), (0, y0, 0), y0), ((0, 1, 0), (0, y1, 0), y1),
                        ((0, 0, -1), (0, 0, z0), z0), ((0, 0, 1), (0, 0, z1), z1)):
        if lim is not None:
            out.append((n, tuple(0 if v is None else v for v in q)))
    return out


def fragata_casco():
    m = Duro(F_CAMPOS)
    C, E, P, M, Y, L = "casco", "escuro", "remendo", "metal", "amarelo", "luz"
    rng = np.random.default_rng(41)
    _forma_casco(m, C)
    # --- convés superior (superestrutura baixa) com quinas chanfradas
    cd = (0, 2.75, 1.6)
    m.bloco(C, cd, (3.2, 0.6, 12.2), ch=0.3,
            cortes=local(cd, [((1, 0, -0.5), (3.0, 0, -6.0)), ((-1, 0, -0.5), (-3.0, 0, -6.0))]))
    # chapeamento escuro do convés, com costuras secas e escotilhas
    cp = (0, 3.38, 2.0)
    m.bloco(E, cp, (2.5, 0.08, 11.0), ch=0.05,
            cortes=local(cp, [((1, 0, -0.5), (2.3, 0, -6.0)), ((-1, 0, -0.5), (-2.3, 0, -6.0))]))
    for x in (-1.25, 1.25):
        m.sulco(E, (x, 3.46, -8.0), (x, 3.46, 13.0), (0, 1, 0), 0.06, 0.05)
    for z in np.arange(-7.5, 13.0, 2.3):
        m.sulco(E, (-2.6, 3.46, z), (2.6, 3.46, z), (0, 1, 0), 0.05, 0.05)
    for z in (-4.0, 0.6):
        m.bloco(M, (0, 3.5, z), (0.9, 0.06, 0.9), ch=0.05)
        m.grelha(M, (0, 3.56, z), (1, 0, 0), (0, 0, 1), 5, 0.3, 1.4, 0.1, 0.05)
    # --- cinta de blindagem: placas sobre o casco, em duas camadas, com folgas
    for s in (-1, 1):
        lado = [((-1, 0, 0), (3.2, 0, 0))] if s > 0 else [((1, 0, 0), (-3.2, 0, 0))]
        for (z0, z1) in [(-12.5, -7.2), (-7.0, -1.6), (-1.4, 4.2), (4.4, 10.0), (10.2, 14.2)]:
            _forma_casco(m, C, d=0.2, extra=lado + _regiao(y0=-1.5, y1=1.25, z0=z0, z1=z1))
        lado2 = [((-1, 0, 0), (2.6, 0, 0))] if s > 0 else [((1, 0, 0), (-2.6, 0, 0))]
        for (z0, z1) in [(-10.0, -4.6), (-4.4, 1.4), (1.6, 7.0), (7.2, 12.6)]:
            _forma_casco(m, E, d=0.12, extra=lado2 + _regiao(y0=-2.35, y1=-1.62, z0=z0, z1=z1))
        # costura na quina e grelhas de ventilação no chanfro superior
        nq = unit((s, 0.9, 0))
        up = unit(np.cross((0, 0, 1), nq)) * s
        for z in (-3.2, 2.8, 8.4):
            c = np.array([s * (4.1 - 0.9 * (2.0 - 2.4)), 2.0, z])
            m.grelha(C, c, (0, 0, 1), up, 4, 0.16, 1.6, 0.07, 0.07)
        # vigias acesas no chanfro superior
        for z in np.arange(-6.5, 12.5, 1.6):
            if any(abs(z - zz) < 1.0 for zz in (-3.2, 2.8, 8.4)):
                continue
            c = np.array([s * (4.1 - 0.9 * (1.75 - 2.4)), 1.75, z])
            rasgo(m, C, L, c, nq, (0, 0, 1), 0.3, 0.12, 0.1)
        # remendos: chapas desencontradas rebitadas sobre a cinta
        for j in range(7):
            z = rng.uniform(-11.0, 13.0)
            y = rng.uniform(-0.9, 0.8)
            mu, mv = rng.uniform(0.4, 0.85), rng.uniform(0.25, 0.5)
            g = rng.uniform(-9, 9)
            c = (s * 5.2, y, z)
            placa(m, P, c, (s, 0, 0), (0, 0, 1), mu, mv, 0.07, ch=0.03, giro=g)
            rebites(m, M, c, (s, 0, 0), (0, 0, 1), mu, mv, 0.07, r=0.045, n_u=3, n_v=2, giro=g)
    # --- remendos no convés
    for j in range(10):
        x = rng.uniform(-2.2, 2.2)
        z = rng.uniform(-8.0, 12.5)
        if abs(z + 4.0) < 1.3 or abs(z - 0.6) < 1.3 or (2.5 < z < 11.2 and abs(x) < 2.7):
            continue
        mu, mv = rng.uniform(0.35, 0.7), rng.uniform(0.3, 0.55)
        g = rng.uniform(-12, 12)
        c = (x, 3.46, z)
        placa(m, P, c, (0, 1, 0), (1, 0, 0), mu, mv, 0.06, ch=0.025, giro=g)
        rebites(m, M, c, (0, 1, 0), (1, 0, 0), mu, mv, 0.06, r=0.04, n_u=2, n_v=2, giro=g)
    # --- colar do reator na proa (octogonal, com reforços)
    frusto(m, E, (0, REATOR[1], 0), None, 8, 2.15, 1.85, -15.8, -18.1)
    frusto(m, M, (0, REATOR[1], 0), None, 8, 2.28, 2.28, -16.2, -16.6)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        d = np.array([math.cos(a), math.sin(a), 0.0])
        m.viga(C, d * 1.5 + (0, REATOR[1], -12.5), d * 2.15 + (0, REATOR[1], -17.6), 0.5, 0.42, normal=tuple(d), ch=0.1)
    # --- espinhos da proa (silhueta angular)
    for s in (-1, 1):
        for i, (z, y) in enumerate(((-14.5, 1.55), (-12.0, 1.8), (-9.5, 2.05))):
            xs = min(2.4 - 0.55 * (y - 2.4) + 0.45 * (z + 12.0), 4.8 + 0.38 * (z + 7.0))
            b0 = np.array([s * (xs - 0.05), y, z])
            m.lamina(M, b0, b0 + np.array([s * 1.2, 0.55, -1.6]), 0.32, 0.14, (0, 1, 0))
    # --- aríete sob a proa: lâmina pesada com dentes
    rr = [((0, 12.5, -1.3), (0, -0.6, -13.0)), ((0, -12.5, -0.6), (0, -2.8, -13.0)),
          ((1, 0, -0.068), (0.9, 0, -13.0)), ((-1, 0, -0.068), (-0.9, 0, -13.0))]
    ca = (0, -1.7, -19.0)
    m.bloco(E, ca, (1.0, 1.3, 6.6), cortes=local(ca, rr))
    cm = (0, -2.35, -19.0)
    m.bloco(M, cm, (1.05, 0.4, 6.7), cortes=local(cm, rr + [((0, 1, 0), (0, -2.15, 0))]))
    for i in range(5):
        z = -15.0 - i * 2.0
        y = -2.8 - 0.048 * (z + 13.0)
        m.lamina(M, (0, y + 0.25, z), (0, y - 0.55, z - 0.9), 0.38, 0.16, (1, 0, 0))
    for s in (-1, 1):
        n_lado = (s, 0, -0.068)
        placa(m, C, (s * 0.95, -1.45, -15.0), n_lado, (0, 0, 1), 1.5, 0.5, 0.1, ch=0.04)
        rebites(m, M, (s * 0.95, -1.45, -15.0), n_lado, (0, 0, 1), 1.5, 0.5, 0.1, r=0.05, n_u=4, n_v=2)
    # --- reforço chanfrado sobre o chanfro superior da proa
    for s in (-1, 1):
        y, z = 1.95, -12.0
        xs = 2.4 - 0.55 * (y - 2.4) + 0.45 * (z + 12.0)
        placa(m, C, (s * xs, y, z), (s, 0.55, -0.45), (0, 0, 1), 1.5, 0.7, 0.12, ch=0.05)
        rebites(m, M, (s * xs, y, z), (s, 0.55, -0.45), (0, 0, 1), 1.5, 0.7, 0.12, r=0.05, n_u=4, n_v=2)
    # --- consoles das torres (angulosos, presos ao casco)
    for (x, y, z) in TORRES:
        s = 1.0 if x > 0 else -1.0
        cima = y > 0
        sg = 1.0 if cima else -1.0
        yc = 2.0 if cima else -1.85
        cs = (s * 5.9, yc, z)
        m.bloco(C, cs, (1.75, 0.5, 2.0), ch=0.22,
                cortes=local(cs, [((s, -sg * 1.2, 0), (s * 7.3, yc - sg * 0.3, 0)), ((0, 0, -1), (0, 0, z - 1.7)),
                                  ((s * 0.4, 0, -1), (s * 6.0, 0, z - 1.5))]))
        yt = yc + 0.5 * sg
        m.prisma_n(M, (x, yt + sg * 0.03, z), 12, 1.45, 0.05, ch=0.02)
        # escora diagonal
        m.viga(E, (s * 4.5, yc - 1.3 * sg, z + 0.6), (s * 6.7, yc - 0.3 * sg, z + 0.6), 0.32, 0.28, normal=(0, 0, 1),
               ch=0.06)
        # faixa de perigo na borda externa do console
        _faixa_perigo(m, Y, E, (s * 7.68, yc + 0.22 * sg, z), (1.2, 0.17, 0.04), rot=eixos((0, 0, s), (0, 1, 0)),
                      passo_f=0.6)
    # --- hangar ventral: baía rebaixada, moldura com faixa de perigo e luzes
    m.caixa(C, (0, -2.75, 4.5), (2.1, 0.75, 3.3), op=SUBTRAIR)
    m.caixa(E, (0, -2.9, 4.5), (2.2, 0.75, 3.4), op=SUBTRAIR)
    m.bloco(E, (0, -2.0, 4.5), (2.05, 0.06, 3.25))
    for z in (2.0, 4.5, 7.0):
        m.bloco(E, (0, -2.12, z), (2.05, 0.1, 0.12), ch=0.03)
        m.bloco(L, (0, -2.24, z), (1.6, 0.03, 0.05))
    for x in (-1.0, 1.0):
        m.bloco(M, (x, -2.12, 4.5), (0.08, 0.08, 3.2), ch=0.02)
    for s in (-1, 1):
        _faixa_perigo(m, Y, E, (s * 2.36, -2.64, 4.5), (3.4, 0.2, 0.05), rot=eixos((0, 0, 1), (-1, 0, 0)), passo_f=0.7)
    for zz in (1.0, 8.0):
        _faixa_perigo(m, Y, E, (0, -2.64, zz), (2.2, 0.2, 0.05), rot=eixos((1, 0, 0), (0, 0, 1)), passo_f=0.7)
    # quilha: placas e grelhas
    for z0, z1 in ((-9.5, -4.5), (-4.3, 0.6), (8.6, 13.5)):
        m.bloco(E, (0, -2.66, (z0 + z1) * 0.5), (1.6, 0.1, (z1 - z0) * 0.5), ch=0.06)
    m.grelha(E, (0, -2.76, 11.0), (1, 0, 0), (0, 0, 1), 6, 0.35, 2.2, 0.12, 0.06)
    # --- popa: espelho escuro e motores principais com bocais de pétalas
    m.bloco(E, (0, 0.2, 15.4), (3.6, 2.0, 0.9), ch=0.25)
    for (bx, by, br) in ((0.0, 0.6, 1.25), (-2.45, -0.9, 0.85), (2.45, -0.9, 0.85)):
        _bocal(m, (bx, by, 16.2), br, 1.6, 10 if br > 1 else 8)
    for s in (-1, 1):
        m.bloco("luz_vermelha", (s * 3.55, 1.7, 16.32), (0.12, 0.12, 0.05))
    return Peca("casco", m, (-8.6, -4.2, -26.2), (8.6, 4.3, 18.6), 0.075,
                {"casco": 32000, "escuro": 15000, "remendo": 4500, "metal": 8500, "amarelo": 2500, "luz": 1400,
                 "luz_motor": 300, "luz_vermelha": 60},
                suav=0, angulo=32, h_conv=0.14)


def _faixa_perigo(m, Y, E, c, meia, rot=None, passo_f=0.9, ang=35):
    """Faixa amarela com listras escuras (X local = comprimento, Y = largura
    no plano, Z = normal da face)."""
    NV._faixa_perigo(m, Y, E, c, meia, rot=rot, passo_f=passo_f, ang=ang)


def _bocal(m, c, r, comp, n_petalas=10, rot=None):
    """Bocal de pétalas sobrepostas (abre para +Z local), garganta facetada
    e disco de plasma aceso lá dentro."""
    m.entrar(c, rot)
    frusto(m, "escuro", (0, 0, 0), None, 8, r * 0.95, r * 0.95, -0.45, 0.15, fase=math.pi / 8)
    frusto(m, "metal", (0, 0, 0), None, 8, r * 1.02, r * 1.02, -0.2, -0.05, fase=math.pi / 8)
    m.prisma_n("luz_motor", (0, 0, 0.1), 8, r * 0.82, 0.04, rot=rot_euler(x=90), fase=math.pi / 8)
    ab = math.radians(11)
    for i in range(n_petalas):
        a = 2 * math.pi * (i + 0.5) / n_petalas
        rd = np.array([math.cos(a), math.sin(a), 0.0])
        tg = np.array([-math.sin(a), math.cos(a), 0.0])
        zax = np.array([0, 0, 1.0]) * math.cos(ab) + rd * math.sin(ab)
        yax = rd * math.cos(ab) - np.array([0, 0, 1.0]) * math.sin(ab)
        R = np.stack([tg, yax, np.cross(tg, yax)], axis=1)
        w = r * math.tan(math.pi / n_petalas) * 1.12
        cc = rd * (r * 1.0 + comp * 0.5 * math.sin(ab)) + np.array([0, 0, 0.15 + comp * 0.5 * math.cos(ab)])
        m.bloco("metal" if i % 2 else "escuro", cc + yax * (0.03 if i % 2 else 0.0), (w, 0.06, comp * 0.5), ch=0.025,
                rot=R)
    m.sair()


def fragata_ponte():
    m = Duro(F_CAMPOS)
    C, E, P, M, L = "casco", "escuro", "remendo", "metal", "luz"
    # torre de comando: bloco afunilado com frente inclinada
    ct = (0, 5.3, 7.2)
    m.bloco(C, ct, (2.6, 1.95, 3.4), ch=0.3,
            cortes=local(ct, [((0, 0.55, -1), (0, 6.3, 4.1)), ((1, 0.22, 0), (2.35, 5.0, 0)),
                              ((-1, 0.22, 0), (-2.35, 5.0, 0)), ((0, 0.4, 1), (0, 6.5, 10.0))]))
    # janelas rebaixadas na frente inclinada (rasgo, fundo aceso, montantes)
    yj = 6.05
    rasgo(m, C, L, (0, yj, 4.1 + 0.55 * (yj - 6.3)), (0, 0.55, -1), (1, 0, 0), 1.95, 0.3, 0.26, montantes=7, campo_m=E)
    yj2 = 4.55
    rasgo(m, C, L, (0, yj2, 3.8), (0, 0, -1), (1, 0, 0), 1.6, 0.16, 0.18, montantes=5, campo_m=E)
    # pala (viseira) sobre as janelas
    m.bloco(E, (0, 6.58, 4.15), (2.15, 0.07, 0.38), ch=0.03, rot=rot_euler(x=-12))
    # janelas laterais
    for s in (-1, 1):
        for z in (6.0, 7.2, 8.4):
            yl = 6.0
            rasgo(m, C, L, (s * (2.35 - 0.22 * (yl - 5.0)), yl, z), (s, 0.22, 0), (0, 0, 1), 0.38, 0.16, 0.14)
        # chapa lateral rebitada (remendo) e grelha
        yp = 4.6
        cp = (s * (2.35 - 0.22 * (yp - 5.0)), yp, 7.6)
        placa(m, P, cp, (s, 0.22, 0), (0, 0, 1), 1.4, 0.5, 0.07, ch=0.03, giro=4 * s)
        rebites(m, M, cp, (s, 0.22, 0), (0, 0, 1), 1.4, 0.5, 0.07, r=0.045, n_u=4, n_v=2, giro=4 * s)
        yg = 4.0
        m.grelha(E, (s * (2.35 - 0.22 * (yg - 5.0)), yg, 9.6), (0, 0, 1), (0, 1, 0), 4, 0.16, 0.8, 0.07, 0.08)
    # andar de cima: passadiço com janelas e teto
    cu = (0, 7.55, 7.9)
    m.bloco(C, cu, (1.7, 0.45, 2.1), ch=0.14, cortes=local(cu, [((0, 0.6, -1), (0, 7.8, 6.0))]))
    yu = 7.55
    rasgo(m, C, L, (0, yu, 6.0 + 0.6 * (yu - 7.8)), (0, 0.6, -1), (1, 0, 0), 1.3, 0.16, 0.18, montantes=4, campo_m=E)
    m.bloco(E, (0, 8.06, 8.0), (1.9, 0.08, 2.3), ch=0.05)
    # mastro de antenas, vergas e antenas de chicote
    m.haste(M, (0, 8.1, 8.6), (0, 11.8, 9.0), 0.1)
    for y, w in ((9.4, 1.1), (10.5, 0.75), (11.3, 0.45)):
        zz = 8.6 + 0.108 * (y - 8.1)
        m.viga(M, (-w, y, zz), (w, y, zz), 0.09, 0.09, normal=(0, 1, 0))
        for s in (-1, 1):
            m.bloco("luz_vermelha", (s * w, y, zz), (0.07, 0.07, 0.07))
    for s in (-1, 1):
        m.haste(M, (s * 1.3, 8.1, 9.4), (s * 1.6, 10.6, 11.4), 0.045)
    # radar: prato octogonal côncavo num pedestal
    m.haste(E, (-1.2, 8.1, 7.2), (-1.2, 8.75, 7.2), 0.14)
    Rr = rot_euler(x=-35, y=25)
    m.entrar((-1.2, 8.75, 7.2), Rr)
    frusto(m, M, (0, 0, 0), rot_euler(x=-90), 8, 0.3, 0.95, 0.0, 0.38)
    m.esfera(M, (0, 1.4, 0), 1.24, op=SUBTRAIR)
    m.haste(M, (0, 0.2, 0), (0, 0.85, 0), 0.035)
    m.sair()
    # tanques no convés de popa: octogonais com cintas e berços
    for s in (-1, 1):
        zc = 12.4
        m.prisma_n(M, (s * 1.95, 4.1, zc), 8, 0.62, 1.15, ch=0.18, rot=rot_euler(x=90), fase=math.pi / 8)
        for dz in (-0.7, 0.0, 0.7):
            m.prisma_n(E, (s * 1.95, 4.1, zc + dz), 8, 0.68, 0.07, ch=0.02, rot=rot_euler(x=90), fase=math.pi / 8)
        for dz in (-0.75, 0.75):
            m.bloco(E, (s * 1.95, 3.62, zc + dz), (0.55, 0.16, 0.14), ch=0.04)
        m.cabo(M, [(s * 1.95, 4.75, 11.4), (s * 1.7, 5.0, 11.0), (s * 1.5, 4.9, 10.7)], 0.08)
    # duto/escada pela traseira da torre
    m.bloco(E, (0, 4.6, 10.55), (0.9, 1.0, 0.2), ch=0.06)
    m.grelha(E, (0, 4.6, 10.75), (1, 0, 0), (0, 1, 0), 6, 0.28, 1.5, 0.1, 0.06)
    return Peca("ponte", m, (-2.9, 3.2, 3.2), (2.9, 12.2, 14.4), 0.04,
                {"casco": 8000, "escuro": 4500, "remendo": 1000, "metal": 5000, "luz": 700, "luz_vermelha": 120},
                suav=0, angulo=32, h_conv=0.08)


def fragata_motor():
    """Nacele direita (+X) com pilone, aletas e bocal de pétalas (espelhada)."""
    m = Duro(F_CAMPOS)
    C, E, P, M, Y = "casco", "escuro", "remendo", "metal", "amarelo"
    cx, cy = NACELE[0], NACELE[1]
    R = rot_euler(x=90)
    # corpo octogonal (topo chato) com tomada de ar na frente
    m.prisma_n(C, (cx, cy, 7.4), 8, 1.55, 5.4, ch=0.28, rot=R)
    frusto(m, C, (cx, cy, 0), None, 8, 1.2, 1.55, 1.2, 2.1)
    m.cilindro(C, (cx, cy, 1.6), 0.9, 1.0, rot=R, op=SUBTRAIR)
    m.prisma_n(E, (cx, cy, 2.35), 12, 1.0, 0.06, rot=R)
    m.prisma_n(M, (cx, cy, 2.25), 8, 0.32, 0.1, rot=R)
    for i in range(6):
        a = i * math.pi / 6
        d = np.array([math.cos(a), math.sin(a), 0.0])
        m.viga(M, np.array([cx, cy, 1.55]) - d * 0.95, np.array([cx, cy, 1.55]) + d * 0.95, 0.07, 0.07,
               normal=(0, 0, 1))
    # placas de blindagem em camadas (metade de cima) e cintas escuras
    for z0, z1 in ((3.0, 6.4), (6.6, 10.2)):
        frusto(m, C, (cx, cy, 0), None, 8, 1.67, 1.67, z0, z1, extra=[((0, -1, 0), (0, -0.55, 0))])
    for z in (4.7, 8.4, 11.6):
        m.prisma_n(E, (cx, cy, z), 8, 1.6, 0.05, rot=R)
    # remendo rebitado e faixa de perigo
    placa(m, P, (cx + 1.55, cy + 0.2, 11.0), (1, 0, 0), (0, 0, 1), 0.7, 0.45, 0.06, ch=0.025, giro=-7)
    rebites(m, M, (cx + 1.55, cy + 0.2, 11.0), (1, 0, 0), (0, 0, 1), 0.7, 0.45, 0.06, r=0.04, n_u=3, n_v=2, giro=-7)
    _faixa_perigo(m, Y, E, (cx, cy + 1.6, 2.6), (0.55, 0.28, 0.05), rot=eixos((1, 0, 0), (0, 0, -1)), passo_f=0.35)
    # aletas (3 lâminas) na traseira
    for ang in (90.0, 0.0, -90.0):
        a = math.radians(ang)
        rd = np.array([math.cos(a), math.sin(a), 0.0])
        tg = np.array([-math.sin(a), math.cos(a), 0.0])
        Rf = np.stack([rd, tg, np.array([0, 0, 1.0])], axis=1)
        m.prisma(C, [(1.4, 8.0), (3.2, 10.6), (3.2, 12.9), (1.4, 13.2)], -0.1, 0.1, kb=0.02, rot=Rf, c=(cx, cy, 0))
        m.prisma(E, [(3.05, 10.5), (3.35, 10.9), (3.35, 12.9), (3.05, 12.9)], -0.13, 0.13, kb=0.02, rot=Rf,
                 c=(cx, cy, 0))
    # pilone ligando ao casco
    cpl = (6.2, -0.45, 7.4)
    m.bloco(C, cpl, (1.7, 0.45, 3.2), ch=0.15,
            cortes=local(cpl, [((0.4, 0, -1), (6.2, 0, 4.5)), ((0.5, 0, 1), (6.2, 0, 10.4))]))
    m.grelha(E, (6.2, 0.0, 7.4), (0, 0, 1), (1, 0, 0), 4, 0.3, 3.0, 0.1, 0.06)
    m.cabo(M, [(5.1, -0.95, 5.6), (6.5, -1.15, 6.0), (7.4, -1.45, 6.4)], 0.12)
    m.cabo(M, [(5.1, -0.95, 9.0), (6.5, -1.15, 8.6), (7.4, -1.45, 8.4)], 0.12)
    # bocal de pétalas e atuadores
    _bocal(m, (cx, cy, 12.9), 1.3, 1.9, 10)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        d = np.array([math.cos(a), math.sin(a), 0.0])
        m.pistao(E, M, np.array([cx, cy, 11.4]) + d * 1.62, np.array([cx, cy, 13.9]) + d * 1.58, 0.09)
    return Peca("motor_d", m, (4.3, -3.9, 0.5), (11.9, 3.3, 15.8), 0.035,
                {"casco": 7000, "escuro": 3200, "remendo": 400, "metal": 4000, "amarelo": 400, "luz_motor": 100},
                espelho="motor_e", suav=0, angulo=32, h_conv=0.08)


def fragata_torre():
    """Torre de canhão (ponto fraco): base giratória, casamata angulosa e
    canos duplos com luva de refrigeração e freio de boca vazado
    (respiros). Pivô no centro da torre; canos para -Z."""
    m = Duro(F_CAMPOS)
    C, E, M, Y, L = "casco", "escuro", "metal", "amarelo", "luz_vermelha"
    # anel giratório e rolamento
    m.prisma_n(E, (0, -0.32, 0), 12, 1.38, 0.13, ch=0.05)
    m.prisma_n(M, (0, -0.15, 0), 12, 1.25, 0.06, ch=0.02)
    m.parafusos(M, [(math.cos(a) * 1.2, -0.09, math.sin(a) * 1.2) for a in np.linspace(0, 2 * math.pi, 12, endpoint=False)],
                r=0.05, h=0.03, normal=(0, 1, 0))
    # casamata: bloco chanfrado com frente inclinada e laterais afuniladas
    cc = (0, 0.28, 0.1)
    m.bloco(C, cc, (1.15, 0.5, 1.25), ch=0.12,
            cortes=local(cc, [((0, 0.75, -1), (0, 0.55, -0.9)), ((1, 0.35, 0), (1.05, 0.2, 0)),
                              ((-1, 0.35, 0), (-1.05, 0.2, 0)), ((0, 0.5, 1), (0, 0.5, 1.1))]))
    # blindagem lateral sobreposta (placas com folga) e rebites
    for s in (-1, 1):
        y = 0.22
        cp = (s * (1.05 - 0.35 * (y - 0.2)), y, 0.25)
        placa(m, C, cp, (s, 0.35, 0), (0, 0, 1), 0.95, 0.3, 0.08, ch=0.03)
        rebites(m, M, cp, (s, 0.35, 0), (0, 0, 1), 0.95, 0.3, 0.08, r=0.035, n_u=3, n_v=2)
    # escotilha, periscópio e antena no teto
    m.prisma_n(E, (0.35, 0.8, 0.45), 8, 0.28, 0.05, ch=0.02, fase=math.pi / 8)
    m.bloco(M, (-0.45, 0.88, 0.35), (0.14, 0.12, 0.2), ch=0.03)
    m.bloco(L, (-0.45, 0.9, 0.14), (0.1, 0.05, 0.02))
    m.haste(M, (-0.7, 0.78, 0.9), (-0.85, 1.6, 1.25), 0.025)
    # mantelete (frente) com sensor aceso
    m.bloco(E, (0, 0.25, -1.05), (0.85, 0.32, 0.18), ch=0.06)
    m.bloco(L, (0, 0.47, -1.24), (0.16, 0.04, 0.02))
    # canos duplos
    for s in (-1, 1):
        x = s * 0.42
        m.prisma_n(E, (x, 0.25, -1.55), 8, 0.24, 0.35, ch=0.04, rot=rot_euler(x=90), fase=math.pi / 8)
        m.prisma_n(M, (x, 0.25, -2.75), 8, 0.15, 1.2, ch=0.02, rot=rot_euler(x=90), fase=math.pi / 8)
        m.prisma_n(E, (x, 0.25, -2.4), 8, 0.2, 0.45, ch=0.03, rot=rot_euler(x=90), fase=math.pi / 8)
        for z in (-2.15, -2.4, -2.65):
            m.caixa(E, (x, 0.25, z), (0.3, 0.3, 0.025), op=SUBTRAIR)
        m.bloco(E, (x, 0.25, -4.05), (0.2, 0.2, 0.3), ch=0.04)
        m.cilindro(E, (x, 0.25, -4.1), 0.45, 0.1, rot=rot_euler(x=90), op=SUBTRAIR)
        for z in (-3.92, -4.12):
            m.caixa(E, (x, 0.25, z), (0.3, 0.06, 0.045), op=SUBTRAIR)
    # faixa de perigo na traseira
    _faixa_perigo(m, Y, E, (0, 0.05, 1.26), (0.75, 0.1, 0.04), rot=eixos((1, 0, 0), (0, 1, 0)), passo_f=0.3)
    return Peca("torre", m, (-1.7, -0.6, -4.6), (1.7, 1.75, 1.7), 0.018,
                {"casco": 2800, "escuro": 3000, "metal": 1400, "amarelo": 250, "luz_vermelha": 40},
                suav=0, angulo=32, h_conv=0.04, isolada=True)


def fragata_reator():
    """Reator de proa (núcleo): carcaça de oito pétalas blindadas afunilando
    para a frente, frestas por onde o núcleo facetado brilha, anel de
    abertura e colar traseiro. Coordenadas locais do pivô REATOR."""
    m = Duro(F_CAMPOS + ["nucleo"])
    C, E, M, Y, L = "casco", "escuro", "metal", "amarelo", "luz"
    # núcleo: gema facetada (casca convexa de pontos)
    rng = np.random.default_rng(7)
    pts = []
    for i in range(26):
        v = rng.normal(size=3)
        v /= np.linalg.norm(v)
        pts.append(v * np.array([1.25, 1.25, 1.5]))
    _poliedro(m, "nucleo", np.array(pts))
    # pétalas blindadas: da traseira (r 2.35, z +2.2) à frente (r 1.72, z -2.3)
    n = 8
    for i in range(n):
        a = 2 * math.pi * i / n
        rd = np.array([math.cos(a), math.sin(a), 0.0])
        tg = np.array([-math.sin(a), math.cos(a), 0.0])
        p_tras = rd * 2.35 + np.array([0, 0, 2.2])
        p_frente = rd * 1.72 + np.array([0, 0, -2.3])
        eixo = unit(p_frente - p_tras)
        nrm = unit(np.cross(tg, eixo))
        if np.dot(nrm, rd) < 0:
            nrm = -nrm
        R = np.stack([tg, nrm, np.cross(tg, nrm)], axis=1)
        L_ = np.linalg.norm(p_frente - p_tras)
        cc = (p_tras + p_frente) * 0.5
        frente_z = 1.0 if np.dot(np.cross(tg, nrm), eixo) > 0 else -1.0
        m.bloco(C, cc, (0.85, 0.16, L_ * 0.5), ch=0.07, rot=R,
                cortes=[(unit((1, 0, 0.048 * frente_z)), (0.69, 0, 0)), (unit((-1, 0, 0.048 * frente_z)), (-0.69, 0, 0))])
        # aba externa (segunda camada) com rebites
        m.bloco(E, cc + nrm * 0.2 - eixo * 0.35, (0.42, 0.08, L_ * 0.3), ch=0.04, rot=R)
        m.parafusos(M, [cc + nrm * 0.29 - eixo * (0.35 + d) + tg * 0.3 * sx for d in (-0.9, 0.9) for sx in (-1, 1)],
                    r=0.045, h=0.025, normal=tuple(nrm))
        # nervura escura entre as pétalas
        a2 = a + math.pi / n
        rd2 = np.array([math.cos(a2), math.sin(a2), 0.0])
        m.viga(E, rd2 * 2.15 + np.array([0, 0, 2.3]), rd2 * 1.6 + np.array([0, 0, -2.2]), 0.18, 0.3, normal=tuple(rd2),
               ch=0.04)
    # anel de abertura (frente) e colar traseiro
    frusto(m, M, (0, 0, 0), None, 8, 1.95, 1.75, -2.2, -2.75)
    m.cilindro(M, (0, 0, -2.5), 0.45, 1.3, rot=rot_euler(x=90), op=SUBTRAIR)
    frusto(m, E, (0, 0, 0), None, 8, 2.55, 2.55, 2.0, 2.7)
    for i in range(8):
        a = 2 * math.pi * i / 8
        Ra = np.stack([[-math.sin(a), math.cos(a), 0], [math.cos(a), math.sin(a), 0], [0, 0, -1.0]], axis=1)
        m.bloco(Y, (math.cos(a) * 2.6, math.sin(a) * 2.6, 2.35), (0.42, 0.06, 0.3), ch=0.03, rot=Ra)
    # filetes acesos no anel de abertura
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        Ra = np.stack([[-math.sin(a), math.cos(a), 0], [math.cos(a), math.sin(a), 0], [0, 0, -1.0]], axis=1)
        m.bloco(L, (math.cos(a) * 1.52, math.sin(a) * 1.52, -2.77), (0.2, 0.05, 0.03), rot=Ra)
    return Peca("reator", m, (-3.0, -3.0, -3.2), (3.0, 3.0, 3.0), 0.022,
                {"casco": 6000, "escuro": 4000, "metal": 2200, "amarelo": 400, "luz": 80, "nucleo": 1000},
                origem=tuple(REATOR), suav=0, angulo=28, h_conv=0.05)


def _poliedro(m, campo, pts, k=0.0):
    """Poliedro convexo (casca convexa dos pontos) por planos secos."""
    from scipy.spatial import ConvexHull
    pts = np.asarray(pts, float)
    h = ConvexHull(pts)
    c = pts.mean(axis=0)
    raio = np.linalg.norm(pts - c, axis=1).max()
    m.esfera(campo, c, raio * 1.05, op=TEMP_INICIO)
    vistos = []
    for eq in h.equations:
        n = eq[:3]
        if any(np.dot(n, q) > 0.9995 for q in vistos):
            continue
        vistos.append(n)
        m.plano(campo, n, n * -eq[3], op=TEMP_INTERSECTAR)
    m.gravar(campo, k)


def modelo_fragata():
    pecas = [fragata_casco(), fragata_ponte(), fragata_motor(), fragata_torre(), fragata_reator()]
    malhas = construir("fragata", pecas)
    fus = {"corpo": ["casco", "ponte", "motor_d", "motor_e"]}
    return paletizar("fragata", malhas, fus, separados=("nucleo",))


# =============================================================================
#  OLHO DA NEBULOSA (~18 m de carapaça, olho em -Z). Pivôs:
#    corpo na origem; íris e anel de lâminas em OLHO_IRIS; os 5 fragmentos
#    são a mesma malha (eixo longo = Y local, centro no pivô).
# =============================================================================
OLHO_IRIS = np.array([0.0, 0.0, -8.4])


def sph(th, ph):
    """Direção a th graus do eixo -Z (frente) e azimute ph (0 = +X, 90 = +Y)."""
    t, p = math.radians(th), math.radians(ph)
    return np.array([math.sin(t) * math.cos(p), math.sin(t) * math.sin(p), -math.cos(t)])


def _placa_casca(m, campo, R, t, th0, th1, ph, dph, tau=8.0, folga=0.93, cristal=False, sulcos=2, espinho=0.0):
    """Placa de quitina facetada sobre a esfera de raio R (borda da frente
    erguida, como escamas abrindo para o olho). Trapézio entre th0 e th1,
    topo em pirâmide baixa (4 facetas), vincos de crescimento e, se
    espinho > 0, um espinho na borda da frente."""
    thc = (th0 + th1) * 0.5
    tc, pc = math.radians(thc), math.radians(ph)
    er = sph(thc, ph)
    eth = np.array([math.cos(tc) * math.cos(pc), math.cos(tc) * math.sin(pc), math.sin(tc)])
    eph = np.array([-math.sin(pc), math.cos(pc), 0.0])
    ct, st = math.cos(math.radians(tau)), math.sin(math.radians(tau))
    Y = eth * ct - er * st
    Z = er * ct + eth * st
    Rm = np.stack([eph, Y, Z], axis=1)
    wth = R * math.radians(th1 - th0) * 0.5
    w0 = max(R * math.sin(math.radians(th0)) * math.radians(dph) * 0.5 * folga, 0.25)
    w1 = max(R * math.sin(math.radians(th1)) * math.radians(dph) * 0.5 * folga, 0.25)
    hx = max(w0, w1)
    tt = t * (1.5 if cristal else 1.0)
    c = er * (R - t * 0.5)
    cortes = [((2 * wth, -(w1 - w0), 0.0), (w0, -wth, 0.0)),
              ((-2 * wth, -(w1 - w0), 0.0), (-w0, -wth, 0.0))]
    if cristal:
        cortes += [((0.5, 0, 1), (0, 0, tt * 0.75)), ((-0.5, 0, 1), (0, 0, tt * 0.75)),
                   ((0, 0.3, 1), (0, 0, tt * 0.75)), ((0, -0.55, 1), (0, 0, tt * 0.75))]
    else:
        cortes += [((0.3, 0, 1), (0, 0, tt * 0.5)), ((-0.3, 0, 1), (0, 0, tt * 0.5)),
                   ((0, 0.16, 1), (0, 0, tt * 0.5)), ((0, -0.75, 1), (0, -wth, tt * 0.5 - 0.2))]
    m.bloco(campo, c, (hx, wth, tt * 0.5), ch=0.08, rot=Rm, cortes=cortes)
    if not cristal:
        for j in range(sulcos):
            y = wth * (-0.05 + 0.45 * j)
            w = w0 + (w1 - w0) * (y / wth + 1) * 0.5
            a = c + Rm @ np.array([-w, y, tt * 0.42])
            b = c + Rm @ np.array([w, y, tt * 0.42])
            m.sulco(campo, a, b, Z, largura=0.06, prof=0.05)
    if espinho > 0:
        base_e = c + Rm @ np.array([0.0, -wth * 0.45, tt * 0.35])
        ponta = base_e + unit(Z * 1.0 - Y * 0.75) * espinho
        m.lamina(campo, base_e, ponta, min(hx * 0.35, 0.42), 0.2, eph)
    return c, er


def _palpebra(m, campo, s, rng):
    """Pálpebra (s=+1 de cima, -1 de baixo): 3 lâminas de quitina facetadas
    em camadas, a de fora mais recuada; abertura em amêndoa."""
    rho, cc = 7.33, 2.73
    for i in range(3):
        Ro = 9.3 + 0.45 * i
        t = 0.45
        rhoi = rho + 0.55 * i
        zcut = -Ro * math.cos(math.radians(60 - 7 * i))
        m.esfera(campo, (0, 0, 0), Ro + 0.3, op=TEMP_INICIO)
        for th in (20, 36, 52):
            for ph in np.linspace(14, 166, 6 if th > 30 else 4):
                n = sph(th, s * (ph + rng.uniform(-6, 6)))
                m.plano(campo, n, n * (Ro + rng.uniform(-0.05, 0.05)), op=TEMP_INTERSECTAR)
        m.esfera(campo, (0, 0, 0), Ro - t, op=TEMP_SUBTRAIR)
        m.cilindro(campo, (0, -s * cc, -8.0), 6.0, rhoi, rot=rot_euler(x=90), op=TEMP_SUBTRAIR)
        m.plano(campo, (0, 0, 1), (0, 0, zcut), op=TEMP_INTERSECTAR)
        m.plano(campo, (0, -s, 0), (0, -s * 0.3, 0), op=TEMP_INTERSECTAR)
        # borda de trás serrilhada (lâminas em camadas)
        for ph in (40, 90, 140):
            n = unit(sph(60 - 7 * i + 8, s * ph) * -1.0 + np.array([0, 0, 1.0]) * 0.0)
            d = sph(64 - 7 * i, s * ph)
            m.plano(campo, unit(np.array([0, 0, 1.0]) + d * 0.6), d * Ro * 0.97, op=TEMP_INTERSECTAR)
        m.gravar(campo)
    return rho, cc


def _gema(m, campo, n, r, h, hp, rng, mesa=None):
    """Cristal lapidado: corpo de n faces, ombros e pontas em dois níveis de
    facetas (desencontradas), mesa opcional numa ponta."""
    m.esfera(campo, (0, 0, 0), hp + r, op=TEMP_INICIO)
    for i in range(n):
        a = 2 * math.pi * i / n
        ri = r * rng.uniform(0.97, 1.03)
        m.plano(campo, (math.cos(a), 0, math.sin(a)), (ri * math.cos(a), 0, ri * math.sin(a)), op=TEMP_INTERSECTAR)
        for sy in (-1, 1):
            m.plano(campo, unit((math.cos(a), sy * 0.6, math.sin(a))), (ri * math.cos(a), sy * h, ri * math.sin(a)),
                    op=TEMP_INTERSECTAR)
            b = a + math.pi / n
            m.plano(campo, unit((math.cos(b), sy * 1.7, math.sin(b))), (0, sy * hp, 0), op=TEMP_INTERSECTAR)
    if mesa is not None:
        m.plano(campo, (0, 1, 0), (0, mesa, 0), op=TEMP_INTERSECTAR)
    m.gravar(campo)


def olho_corpo():
    m = Duro(["quitina", "cristal", "carne"])
    rng = np.random.default_rng(31)
    # miolo facetado (brilha entre as placas)
    pts = []
    N = 90
    for i in range(N):
        y = 1 - 2 * (i + 0.5) / N
        r = math.sqrt(1 - y * y)
        a = i * math.pi * (3 - math.sqrt(5))
        pts.append(np.array([math.cos(a) * r, y, math.sin(a) * r]) * 8.0 * rng.uniform(0.98, 1.02))
    _poliedro(m, "carne", pts)
    # carapaça: faixas de placas em camadas (da frente para trás)
    faixas = [(48, 67, 12, 9.05, 0.0), (63, 83, 14, 8.95, 0.5), (79, 99, 15, 8.85, 0.0), (95, 115, 15, 8.72, 0.5),
              (111, 131, 14, 8.58, 0.0), (127, 147, 12, 8.42, 0.5), (143, 163, 9, 8.24, 0.0), (159, 179, 5, 8.0, 0.5)]
    for fi, (th0, th1, n, R, fase) in enumerate(faixas):
        dph = 360.0 / n
        for j in range(n):
            ph = (j + fase) * dph + rng.uniform(-3, 3) + 90.0
            cristal = 2 <= fi <= 5 and (j * 3 + fi) % 5 == 0
            esp = rng.uniform(0.8, 1.3) if (fi <= 3 and not cristal and (j + fi) % 3 == 0) else 0.0
            _placa_casca(m, "cristal" if cristal else "quitina", R, 0.6, th0 + rng.uniform(-1.2, 1.2),
                         th1 + rng.uniform(-1.2, 1.2), ph, dph, tau=13.0 + rng.uniform(-2, 2), cristal=cristal,
                         espinho=esp)
    # pálpebras
    rho, cc = _palpebra(m, "quitina", 1, rng)
    _palpebra(m, "quitina", -1, rng)
    # cílios de cristal na borda das pálpebras
    for s, nb, esc in ((1, 7, 1.0), (-1, 5, 0.7)):
        for k, beta in enumerate(np.linspace(-48, 48, nb)):
            b = math.radians(beta)
            x = rho * math.sin(b)
            y = s * (-cc + rho * math.cos(b))
            z = -math.sqrt(max(9.5 ** 2 - x * x - y * y, 1.0))
            radial = unit((math.sin(b), s * math.cos(b), 0.0))
            eixo = unit(radial * 0.75 + np.array([0, 0, -1.0]) * 0.55)
            comp = (1.3 + 0.7 * math.cos(b) ** 2) * esc
            _cristal(m, "cristal", np.array([x, y, z]) - eixo * 0.35, eixo, 0.2 * esc + 0.05, comp, 0.25,
                     100 + k + (0 if s > 0 else 50), n_lados=5)
    # coroa de cristais (alto e costas), com cristais menores na base
    for i in range(11):
        ph = 90 + (i - 5) * 15.5 + rng.uniform(-4, 4)
        th = 84 + abs(i - 5) * 5 + rng.uniform(-5, 5) + (9 if i % 2 else 0)
        d = sph(th, ph)
        eixo = unit(d + np.array([0, 0, 0.3]))
        L = 12.0 - abs(i - 5) * 1.1 + rng.uniform(-0.8, 0.8) - (2.0 if i % 2 else 0.0)
        R = 1.45 - abs(i - 5) * 0.07
        _cristal(m, "cristal", d * 6.2, eixo, R, L, 0.8, 200 + i, n_lados=int(rng.integers(5, 8)))
        for j in range(2):
            e2 = unit(eixo + rng.normal(size=3) * 0.35)
            _cristal(m, "cristal", d * 7.6 + rng.normal(size=3) * 0.6, e2, R * 0.45, L * rng.uniform(0.3, 0.45), 0.3,
                     300 + i * 3 + j, n_lados=5)
    # espinhos de cristal na nuca e embaixo (silhueta)
    for i, (th, ph, L, R) in enumerate([(168, 90, 6.5, 1.0), (165, 210, 5.0, 0.8), (165, 330, 5.0, 0.8),
                                        (118, 270, 4.5, 0.75), (112, 240, 3.6, 0.6), (112, 300, 3.6, 0.6)]):
        d = sph(th, ph)
        _cristal(m, "cristal", d * 7.0, unit(d + np.array([0, 0, 0.3])), R, L, 0.6, 400 + i, n_lados=6)
    return Peca("corpo", m, (-16.5, -13.5, -12.0), (16.5, 20.5, 17.0), 0.07,
                {"quitina": 70000, "cristal": 32000, "carne": 5000}, angulo=30, h_conv=0.12)


def olho_iris():
    m = Duro(["iris", "lamina", "pupila"])
    rng = np.random.default_rng(7)
    # domo facetado em degraus (frente = -Z)
    frusto(m, "iris", (0, 0, 0), None, 20, 4.1, 2.75, 0.6, -0.42)
    frusto(m, "iris", (0, 0, 0), None, 20, 2.8, 1.3, -0.38, -0.98, fase=math.pi / 20)
    frusto(m, "iris", (0, 0, 0), None, 10, 1.35, 0.35, -0.94, -1.22)
    s1 = (2.75 - 4.1) / (-0.42 - 0.6)
    for i in range(20):
        a = 2 * math.pi * i / 20
        rad = np.array([math.cos(a), math.sin(a), 0.0])
        nrm = unit((math.cos(a), math.sin(a), -s1))
        p0 = rad * 4.0 + np.array([0, 0, 0.6 - (4.1 - 4.0) / s1])
        p1 = rad * 2.95 + np.array([0, 0, 0.6 - (4.1 - 2.95) / s1])
        m.sulco("iris", p0, p1, nrm, largura=0.07, prof=0.06)
    # pupila em fenda: rasgo vertical e lâmina negra recuada
    m.elipsoide("iris", (0, 0, -0.7), (0.62, 2.95, 1.6), op=SUBTRAIR)
    pts = []
    for t in np.linspace(-1, 1, 11):
        w = 0.5 * math.sqrt(max(1 - t * t, 0.0)) + 0.02
        pts += [(w, 2.75 * t, 0.3), (-w, 2.75 * t, 0.3), (0.0, 2.6 * t, -0.62)]
    _poliedro(m, "pupila", pts)
    # anel interno de lâminas (íris em leque)
    s2 = (1.3 - 2.8) / (-0.98 + 0.38)
    for i in range(9):
        a = 2 * math.pi * i / 9 + 0.2
        rad = np.array([math.cos(a), math.sin(a), 0.0])
        tg = np.array([-math.sin(a), math.cos(a), 0.0])
        nrm = unit(rad * 1.0 + np.array([0, 0, -1.0]) * abs(s2))
        r = 2.05
        z = -0.38 - (2.8 - r) / abs(s2) * 1.0
        c = rad * r + np.array([0, 0, z]) + nrm * 0.06
        Y = unit(tg * math.cos(0.7) - rad * math.sin(0.7))
        X = np.cross(Y, nrm)
        Rm = np.stack([X, Y, nrm], axis=1)
        m.bloco("lamina", c, (0.2, 0.72, 0.06), ch=0.03, rot=Rm,
                cortes=[((1, 0.55, 0), (0.2, 0.45, 0)), ((-1, -0.55, 0), (-0.2, -0.45, 0)), ((0, 0, 1), (0, 0.0, 0.03))])
    return Peca("iris", m, (-4.6, -4.6, -1.6), (4.6, 4.6, 1.0), 0.022,
                {"iris": 9000, "lamina": 3000, "pupila": 500}, origem=OLHO_IRIS, angulo=28, h_conv=0.05)


def olho_anel():
    """Anel externo de lâminas (gira com o rotor)."""
    m = Duro(["lamina"])
    # aro facetado de 28 lados
    Z0 = 0.95
    frusto(m, "lamina", (0, 0, Z0), None, 28, 4.95, 4.7, 0.6, -0.2, fase=0.05)
    m.cilindro("lamina", (0, 0, Z0 + 0.2), 1.0, 4.25, rot=rot_euler(x=90), op=SUBTRAIR)
    for i in range(28):
        a = 2 * math.pi * (i + 0.5) / 28 + 0.05
        rad = np.array([math.cos(a), math.sin(a), 0.0])
        m.sulco("lamina", rad * 4.45 + np.array([0, 0, Z0 - 0.19]), rad * 4.95 + np.array([0, 0, Z0 - 0.19]), (0, 0, -1),
                largura=0.06, prof=0.05)
    # 16 lâminas em diafragma (sobrepostas, inclinadas)
    for i in range(16):
        a = 2 * math.pi * i / 16
        rad = np.array([math.cos(a), math.sin(a), 0.0])
        tg = np.array([-math.sin(a), math.cos(a), 0.0])
        nrm = unit(np.array([0, 0, -1.0]) + rad * 0.3)
        Y = unit(tg * math.cos(0.65) - rad * math.sin(0.65))
        Y = unit(Y - nrm * Y.dot(nrm))
        X = np.cross(Y, nrm)
        # arfagem (sobreposição em escada)
        p = math.radians(14)
        nrm2 = nrm * math.cos(p) + X * math.sin(p)
        X2 = np.cross(Y, nrm2)
        Rm = np.stack([X2, Y, nrm2], axis=1)
        c = rad * 4.05 + np.array([0, 0, Z0 - 0.45])
        m.bloco("lamina", c, (0.44, 1.3, 0.075), ch=0.035, rot=Rm,
                cortes=[((1, 0.6, 0), (0.46, 0.75, 0)), ((-1, -0.6, 0), (-0.46, -0.75, 0)),
                        ((0, 0, 1), (0, 0, 0.04)), ((0.35, 0, 1), (0.1, 0, 0.06))])
    return Peca("anel", m, (-5.6, -5.6, -0.6), (5.6, 5.6, 2.0), 0.025, {"lamina": 12000},
                origem=OLHO_IRIS, angulo=28, h_conv=0.05)


def olho_fragmento():
    """Fragmento-satélite: cristal lapidado (eixo longo Y) num engaste de
    quitina com garras."""
    m = Duro(["gema", "engaste"])
    rng = np.random.default_rng(55)
    _gema(m, "gema", 8, 1.2, 1.35, 3.25, rng, mesa=2.9)
    m.prisma_n("engaste", (0, 0, 0), 8, 1.36, 0.36, ch=0.09)
    m.prisma_n("engaste", (0, 0, 0), 8, 1.5, 0.1, ch=0.04, fase=math.pi / 8)
    for i in range(8):
        a = 2 * math.pi * i / 8 + math.pi / 8
        rad = np.array([math.cos(a), 0.0, math.sin(a)])
        tg = np.array([-math.sin(a), 0.0, math.cos(a)])
        m.sulco("engaste", rad * 1.4 + np.array([0, -0.36, 0]), rad * 1.4 + np.array([0, 0.36, 0]), rad, 0.05, 0.04)
    for i in range(4):
        a = 2 * math.pi * i / 4
        rad = np.array([math.cos(a), 0.0, math.sin(a)])
        tg = np.array([-math.sin(a), 0.0, math.cos(a)])
        for sy in (-1, 1):
            m.lamina("engaste", rad * 1.3 + np.array([0, sy * 0.2, 0]), rad * 0.98 + np.array([0, sy * 2.15, 0]),
                     0.34, 0.16, tg)
    return Peca("fragmento", m, (-1.9, -3.6, -1.9), (1.9, 3.6, 1.9), 0.018,
                {"gema": 1500, "engaste": 3200}, angulo=26, h_conv=0.03, isolada=True)


def modelo_olho():
    pecas = [olho_corpo(), olho_iris(), olho_anel(), olho_fragmento()]
    return construir("olho", pecas)


# =============================================================================
#  ASTEROIDES (raio ~1, centrados; o jogo escala por instância)
# =============================================================================
def _mar():
    import mar as MR   # poliedro / nuvem / lascar_plano / alcance (kit de rocha)
    return MR


def _crateras(m, campo, n, rng, r0, r1, tmax=2.0):
    MR = _mar()
    for _ in range(n):
        d = unit(rng.normal(size=3))
        t = MR.alcance(m, campo, np.zeros(3), d, tmax)
        rc = rng.uniform(r0, r1)
        s = d * t
        m.esfera(campo, s + d * rc * 0.62, rc, k=rc * 0.18, op=SUBTRAIR)


def _asteroide(i):
    MR = _mar()
    m = Modelo(["rocha"])
    R = "rocha"
    rng = np.random.default_rng(700 + i)
    if i == 0:      # bloco irregular com faces de fratura e crateras
        MR.poliedro(m, R, MR.nuvem(22, (1.0, 0.8, 0.9), rng), k=0.03)
        m.ruido(R, (0, 0, 0), 0.06, 1.6, oitavas=3, semente=11, cristas=0.4, raio_bbox=3)
        MR.lascar_plano(m, R, (0, 0, 0), 6, 0.12, rng, y_min=-1, inclinar=35, tmax=1.5)
        _crateras(m, R, 4, rng, 0.14, 0.3)
    elif i == 1:    # lasca alongada (estilhaço de colisão)
        MR.poliedro(m, R, MR.nuvem(16, (1.25, 0.58, 0.7), rng), k=0.01)
        m.ruido(R, (0, 0, 0), 0.04, 1.8, oitavas=3, semente=12, cristas=0.5, raio_bbox=3)
        MR.lascar_plano(m, R, (0, 0, 0), 8, 0.14, rng, y_min=-1, inclinar=40, tmax=1.6)
        _crateras(m, R, 2, rng, 0.12, 0.2)
    elif i == 2:    # corpo arredondado e muito craterado
        MR.poliedro(m, R, MR.nuvem(30, (0.95, 0.88, 0.92), rng), k=0.06)
        m.ruido(R, (0, 0, 0), 0.05, 1.5, oitavas=3, semente=13, cristas=0.2, raio_bbox=3)
        MR.lascar_plano(m, R, (0, 0, 0), 3, 0.1, rng, y_min=-1, inclinar=30, tmax=1.5)
        _crateras(m, R, 9, rng, 0.1, 0.38)
    elif i == 3:    # binário de contato (dois lobos colados)
        MR.poliedro(m, R, MR.nuvem(18, (0.72, 0.64, 0.68), rng, (-0.35, 0, 0)), k=0.03)
        MR.poliedro(m, R, MR.nuvem(14, (0.58, 0.52, 0.56), rng, (0.34, 0.06, 0.04)), k=0.02, k_unir=0.18)
        m.ruido(R, (0, 0, 0), 0.05, 1.7, oitavas=3, semente=14, cristas=0.35, raio_bbox=3)
        MR.lascar_plano(m, R, (0, 0, 0), 5, 0.1, rng, y_min=-1, inclinar=30, tmax=1.6)
        _crateras(m, R, 3, rng, 0.1, 0.24)
    elif i == 4:    # laje de ferro em camadas (estratos) com fraturas
        MR.poliedro(m, R, MR.nuvem(18, (1.05, 0.55, 0.9), rng), k=0.02)
        m.ruido(R, (0, 0, 0), 0.03, 1.4, oitavas=3, semente=15, cristas=0.3, estratos=0.035, freq_estratos=7.0,
                raio_bbox=3)
        MR.lascar_plano(m, R, (0, 0, 0), 6, 0.12, rng, y_min=-1, inclinar=30, tmax=1.5)
        _crateras(m, R, 2, rng, 0.12, 0.22)
    else:           # matacão anguloso (poucas faces grandes, quinas vivas)
        MR.poliedro(m, R, MR.nuvem(11, (1.0, 0.95, 0.95), rng), k=0.005)
        m.ruido(R, (0, 0, 0), 0.025, 2.0, oitavas=3, semente=16, cristas=0.5, raio_bbox=3)
        MR.lascar_plano(m, R, (0, 0, 0), 5, 0.1, rng, y_min=-1, inclinar=35, tmax=1.5)
        _crateras(m, R, 3, rng, 0.1, 0.22)
    # grão fino da superfície
    m.ruido(R, (0, 0, 0), 0.012, 7.0, oitavas=2, semente=40 + i, cristas=0.5, raio_bbox=3)
    return Peca("a%d" % i, m, (-1.45, -1.3, -1.35), (1.45, 1.3, 1.35), 0.011, {"rocha": 4200},
                suav=0, angulo=38, h_conv=0.05, isolada=True)


def _normalizar(mm, raio=1.0):
    v = np.asarray(mm.vertices, float)
    c = (v.max(0) + v.min(0)) * 0.5
    r = np.percentile(np.linalg.norm(v - c, axis=1), 90)
    v = (v - c) * (raio / r)
    return _final(v, np.asarray(mm.faces), np.asarray(mm.vertex_normals, float), np.asarray(mm.visual.vertex_colors, np.uint8))


def modelo_asteroides():
    malhas = construir("asteroide", [_asteroide(i) for i in range(6)])
    out = {}
    for no, mm in malhas.items():
        mm = _normalizar(mm, 1.0)
        out[no] = mm
        out[no.replace("__rocha", "__longe")] = decimar(mm, 760, angulo=38)
    return out


# =============================================================================
#  CRISTAIS DA NEBULOSA: aglomerado vivo (obstáculo) e lascas flutuantes
# =============================================================================
def cristal_aglomerado():
    MR = _mar()
    m = Modelo(["gema", "matriz", "nucleo"])
    rng = np.random.default_rng(901)
    # coração aceso (facetado) meio exposto entre blocos de rocha-mãe
    _poliedro(m, "nucleo", MR.nuvem(16, (1.55, 1.45, 1.5), rng))
    for k, d in enumerate([(1, 1, 1), (-1, -1, 1), (-1, 1, -1), (1, -1, -1)]):
        d = unit(d)
        MR.poliedro(m, "matriz", MR.nuvem(14, (1.35, 1.1, 1.25), rng, d * 1.35), k=0.03)
    m.ruido("matriz", (0, 0, 0), 0.07, 1.2, oitavas=3, semente=5, cristas=0.4, raio_bbox=5)
    MR.lascar_plano(m, "matriz", (0, 0, 0), 6, 0.15, rng, y_min=-1, inclinar=35, tmax=3.2)
    # cristais grandes irradiando (prismas com pontas e cortes irregulares)
    dirs = []
    N = 11
    for i in range(N):
        y = 1 - 2 * (i + 0.5) / N
        r = math.sqrt(1 - y * y)
        a = i * math.pi * (3 - math.sqrt(5)) + 0.4
        dirs.append(unit(np.array([math.cos(a) * r, y, math.sin(a) * r]) + rng.normal(size=3) * 0.15))
    for i, d in enumerate(dirs):
        L = rng.uniform(3.4, 6.2)
        rr = rng.uniform(0.45, 0.78)
        _cristal(m, "gema", d * 1.0, d, rr, L, 0.6, 910 + i, n_lados=int(rng.integers(5, 8)))
        for j in range(2):
            e2 = unit(d + rng.normal(size=3) * 0.45)
            _cristal(m, "gema", d * 1.5 + rng.normal(size=3) * 0.3, e2, rr * 0.45, L * rng.uniform(0.3, 0.5), 0.25,
                     940 + i * 2 + j, n_lados=5)
    return Peca("aglomerado", m, (-7.6, -7.6, -7.6), (7.6, 7.6, 7.6), 0.045,
                {"gema": 7500, "matriz": 2600, "nucleo": 500}, suav=0, angulo=26, h_conv=0.08, isolada=True)


def cristal_lasca(i):
    m = Modelo(["gema"])
    rng = np.random.default_rng(960 + i)
    if i == 0:      # lasca simples (comprimento 3 no eixo Y)
        _cristal(m, "gema", (0, -1.5, 0), (0, 1, 0), 0.46, 3.0, 0.9, 961, n_lados=6)
    elif i == 1:    # cristal geminado (dois prismas em V)
        _cristal(m, "gema", (0, -1.4, 0), unit((0.25, 1, 0)), 0.42, 2.8, 0.7, 962, n_lados=6)
        _cristal(m, "gema", (0, -1.2, 0.05), unit((-0.45, 1, 0.1)), 0.32, 2.1, 0.6, 963, n_lados=5)
    else:           # trio atarracado
        _cristal(m, "gema", (0, -1.3, 0), (0, 1, 0), 0.5, 2.4, 0.6, 964, n_lados=7)
        _cristal(m, "gema", (0.1, -0.9, 0.2), unit((0.6, 1, 0.3)), 0.3, 1.6, 0.4, 965, n_lados=5)
        _cristal(m, "gema", (-0.1, -0.9, -0.2), unit((-0.5, 0.9, -0.4)), 0.28, 1.4, 0.4, 966, n_lados=5)
    return Peca("lasca%d" % i, m, (-1.9, -2.6, -1.9), (1.9, 2.6, 1.9), 0.016, {"gema": 420},
                suav=0, angulo=24, h_conv=0.02, isolada=True)


def modelo_cristais():
    return construir("cristal", [cristal_aglomerado()] + [cristal_lasca(i) for i in range(3)])


# =============================================================================
#  ESTAÇÃO CORSÁRIA ABANDONADA (anel de módulos, raios em treliça e cubo).
#  Anel no plano XY girando em Z. Módulo: X = tangente, Y = para fora.
# =============================================================================
E_CAMPOS = ["casco", "escuro", "remendo", "metal", "amarelo", "luz", "luz_azul"]
EST_R = 34.0


def _modulo_base(m, rng, quebrado=False):
    rot = rot_euler(z=90)
    m.prisma_n("casco", (0, 0, 0), 8, 2.3, 6.45, ch=0.3, rot=rot)
    if quebrado:
        # oco por dentro (rombo mostra cavernas e anteparas)
        m.caixa("casco", (0, 0, 0), (6.0, 1.85, 1.85), op=SUBTRAIR)
    # cintas e flanges
    for x in ((-6.2, 6.2) if not quebrado else (-6.2,)):
        m.prisma_n("metal", (x, 0, 0), 8, 2.62, 0.28, ch=0.09, rot=rot)
        for k in range(8):
            a = 2 * math.pi * (k + 0.5) / 8
            d = np.array([0, math.cos(a), math.sin(a)]) * 2.72
            m.bloco("escuro", (x, d[1], d[2]), (0.36, 0.14, 0.14), ch=0.04)
    m.prisma_n("escuro", (0, 0, 0), 8, 2.42, 0.18, ch=0.05, rot=rot)
    # vincos de painel nas faces
    for k in range(8):
        a = 2 * math.pi * k / 8
        n = np.array([0, math.cos(a), math.sin(a)])
        t = np.array([0, -math.sin(a), math.cos(a)])
        for x in (-4.1, -2.0, 2.0, 4.1):
            m.sulco("casco", (x, 0, 0) + n * 2.3 - t * 0.85, (x, 0, 0) + n * 2.3 + t * 0.85, n, 0.05, 0.04)
    # janelas nas faces laterais (±Z): poucas acesas (estação abandonada)
    for sz in (-1, 1):
        for j, x in enumerate(np.arange(-5.0, 5.01, 1.25)):
            if abs(x) < 0.5:
                continue
            aceso = rng.uniform() < 0.18
            rasgo(m, "casco", "luz" if aceso else "escuro", (x, 0.25, sz * 2.3), (0, 0, sz), (1, 0, 0), 0.3, 0.42, 0.16,
                  fundo=0.05)
    # aletas de radiador na face de dentro (-Y)
    for x in (-3.0, 0.0 if not quebrado else -1.5, 3.0):
        m.bloco("metal", (x, -2.65, 0), (0.9, 0.42, 0.06), ch=0.02)
        m.bloco("metal", (x, -2.65, 0.6), (0.9, 0.42, 0.06), ch=0.02)
        m.bloco("metal", (x, -2.65, -0.6), (0.9, 0.42, 0.06), ch=0.02)
        m.bloco("escuro", (x, -2.32, 0), (1.0, 0.1, 0.8), ch=0.03)
    # canos nas quinas de baixo
    for sz in (-1, 1):
        m.haste("metal", (-6.0, -1.55, sz * 1.55), (6.0 if not quebrado else 3.5, -1.55, sz * 1.55), 0.16)
    # chapas remendadas com rebites
    for _ in range(3):
        a = 2 * math.pi * int(rng.integers(0, 8)) / 8
        n = np.array([0, math.cos(a), math.sin(a)])
        t = np.array([0, -math.sin(a), math.cos(a)])
        x = rng.uniform(-4.5, 4.5) if not quebrado else rng.uniform(-5.5, -2.0)
        c = (x, 0, 0) + n * 2.3
        placa(m, "remendo", c, n, (1, 0, 0), rng.uniform(0.5, 0.9), 0.62, 0.07, ch=0.02)
        rebites(m, "metal", c, n, (1, 0, 0), 0.6, 0.6, 0.07, r=0.05, n_u=3, n_v=2)
    # faixa de perigo junto a uma flange
    _faixa_perigo(m, "amarelo", "escuro", (-5.5, 2.31, 0), (0.35, 0.8, 0.03), rot=eixos((1, 0, 0), (0, 0, 1)))


def estacao_modulo():
    m = Duro(E_CAMPOS)
    _modulo_base(m, np.random.default_rng(1201))
    return Peca("modulo", m, (-7.0, -3.4, -3.0), (7.0, 3.0, 3.0), 0.035,
                {"casco": 900, "escuro": 380, "remendo": 110, "metal": 360, "amarelo": 60, "luz": 30},
                angulo=32, h_conv=0.08, isolada=True)


def estacao_modulo_q():
    m = Duro(E_CAMPOS)
    rng = np.random.default_rng(1301)
    _modulo_base(m, rng, quebrado=True)
    # ponta arrancada (+X): cortes secos em ângulos diferentes
    for n, q in [((1, 0.45, 0.3), (4.4, 0, 0)), ((1, -0.6, 0.15), (4.9, 0, 0)), ((1, 0.1, -0.7), (4.2, 0, 0))]:
        m.plano("casco", n, q, op=INTERSECTAR)
    # rombos (amassado irregular) na face +Z e em cima
    for _ in range(4):
        c = np.array([rng.uniform(-2.5, 2.5), rng.uniform(-0.6, 1.4), 2.3])
        m.caixa("casco", c, (rng.uniform(0.5, 1.1), rng.uniform(0.4, 0.8), 0.9),
                rot=rot_euler(x=rng.uniform(-30, 30), y=rng.uniform(-20, 20), z=rng.uniform(0, 90)), op=SUBTRAIR)
    # anteparas e cavernas internas à mostra
    for x in np.arange(-5.0, 4.01, 1.5):
        m.bloco("escuro", (x, 0, 0), (0.08, 1.9, 1.9), ch=0.02,
                cortes=[((0, 0, 1), (0, 0, 1.2 + 0.5 * math.sin(x * 2.1)))])
        m.bloco("metal", (x + 0.3, 0, 0), (0.06, 1.8, 0.12), ch=0.0)
    m.viga("metal", (-5.0, 1.6, 1.4), (5.6, 1.4, 1.9), 0.16, 0.16)
    m.viga("metal", (-5.0, -1.6, 1.4), (5.2, -1.9, 1.2), 0.16, 0.16)
    # chapas tortas saindo do rasgo
    for k in range(4):
        c = np.array([rng.uniform(-2, 3), rng.uniform(-1.2, 1.6), 2.4])
        R = rot_euler(x=rng.uniform(-40, 40), y=rng.uniform(-50, 50), z=rng.uniform(0, 180))
        m.bloco("remendo" if k % 2 else "casco", c, (rng.uniform(0.4, 0.8), 0.05, rng.uniform(0.3, 0.6)), ch=0.0, rot=R)
    return Peca("modulo_q", m, (-7.0, -3.4, -3.2), (7.0, 3.2, 3.4), 0.035,
                {"casco": 1100, "escuro": 700, "remendo": 160, "metal": 520, "amarelo": 60, "luz": 30},
                angulo=32, h_conv=0.08, isolada=True)


def estacao_raio():
    """Treliça do cubo até o anel (eixo +Y de 5.5 a 32)."""
    m = Duro(E_CAMPOS)
    y0, y1 = 5.6, 31.9
    w = 0.95
    cs = [(-w, -w), (w, -w), (w, w), (-w, w)]
    for (x, z) in cs:
        m.viga("metal", (x, y0, z), (x, y1, z), 0.26, 0.26, normal=(1, 0, 0), ch=0.04)
    ys = np.linspace(y0 + 0.5, y1 - 0.5, 8)
    for i in range(len(ys) - 1):
        for k in range(4):
            a, b = cs[k], cs[(k + 1) % 4]
            if i % 2:
                a, b = b, a
            m.viga("escuro", (a[0], ys[i], a[1]), (b[0], ys[i + 1], b[1]), 0.12, 0.12, normal=(0, 1, 0))
            m.viga("escuro", (a[0], ys[i], a[1]), (b[0], ys[i], b[1]), 0.14, 0.14, normal=(0, 1, 0))
    m.prisma_n("casco", (0, (y0 + y1) * 0.5, 0), 8, 0.5, (y1 - y0) * 0.5, ch=0.06)
    for y in (y0 + 0.4, y1 - 0.4):
        m.bloco("metal", (0, y, 0), (1.3, 0.35, 1.3), ch=0.1)
    m.bloco("amarelo", (0, y1 - 1.2, 0), (0.62, 0.3, 0.62), ch=0.05)
    return Peca("raio", m, (-1.6, 5.0, -1.6), (1.6, 32.5, 1.6), 0.03,
                {"casco": 400, "escuro": 900, "metal": 700, "amarelo": 40}, angulo=32, h_conv=0.05, isolada=True)


def estacao_nucleo():
    """Cubo central (eixo Z, doca em -Z)."""
    m = Duro(E_CAMPOS)
    rng = np.random.default_rng(1401)
    rx = rot_euler(x=90)
    m.prisma_n("casco", (0, 0, 0), 8, 4.4, 11.0, ch=0.45, rot=rx, fase=math.pi / 8)
    for z in (-6.0, 0.0, 6.0):
        m.prisma_n("metal", (0, 0, z), 8, 4.72, 0.45, ch=0.12, rot=rx, fase=math.pi / 8)
    for z in np.arange(-9.5, 9.6, 2.0):
        if min(abs(z - q) for q in (-6.0, 0.0, 6.0)) < 0.8:
            continue
        for k in range(8):
            a = 2 * math.pi * (k + 0.5) / 8 + math.pi / 8
            n = np.array([math.cos(a), math.sin(a), 0.0])
            t = np.array([-math.sin(a), math.cos(a), 0.0])
            m.sulco("casco", n * 4.4 - t * 1.6 + (0, 0, z), n * 4.4 + t * 1.6 + (0, 0, z), n, 0.06, 0.05)
    # soquetes dos raios
    for k in range(4):
        a = math.pi / 2 * k
        d = np.array([math.cos(a), math.sin(a), 0.0])
        m.bloco("escuro", d * 5.0, (1.5, 1.5, 1.5), ch=0.2, rot=eixos(d, (0, 0, 1)))
        m.bloco("metal", d * 5.8, (0.35, 1.25, 1.25), ch=0.1, rot=eixos(d, (0, 0, 1)))
    # janelas (poucas acesas) nas faces entre os soquetes
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8 + math.pi / 8
        n = np.array([math.cos(a), math.sin(a), 0.0])
        for z in (-8.1, -3.9, 3.9):
            rasgo(m, "casco", "luz" if rng.uniform() < 0.25 else "escuro", n * 4.4 + (0, 0, z), n, (0, 0, 1), 0.85, 0.75, 0.22,
                  fundo=0.07)
    # doca (frente -Z): carenagem, anel de acoplamento e porto aceso rebaixado
    frusto(m, "escuro", (0, 0, 0), None, 8, 4.4, 3.3, -11.0, -12.6, fase=math.pi / 8)
    frusto(m, "metal", (0, 0, 0), None, 16, 3.35, 3.2, -12.5, -13.4)
    m.cilindro("metal", (0, 0, -13.4), 0.6, 2.3, rot=rx, op=SUBTRAIR)
    frusto(m, "luz_azul", (0, 0, 0), None, 16, 2.25, 2.25, -12.7, -12.85)
    for k in range(8):
        a = 2 * math.pi * k / 8
        d = np.array([math.cos(a), math.sin(a), 0.0])
        m.bloco("amarelo", d * 3.05 + (0, 0, -13.42), (0.18, 0.4, 0.05), ch=0.02, rot=eixos(np.cross(d, (0, 0, 1)), d))
    # popa: reator e painéis radiadores (um arrancado)
    frusto(m, "escuro", (0, 0, 0), None, 8, 4.4, 3.0, 11.0, 12.8, fase=math.pi / 8)
    frusto(m, "metal", (0, 0, 0), None, 8, 2.9, 2.4, 12.8, 14.2, fase=math.pi / 8)
    for k in range(4):
        if k == 2:
            continue
        a = math.pi / 2 * k + math.pi / 4
        d = np.array([math.cos(a), math.sin(a), 0.0])
        t = np.array([-math.sin(a), math.cos(a), 0.0])
        R = np.stack([d, t, np.cross(d, t)], axis=1)
        c = d * 9.5 + (0, 0, 8.5)
        m.bloco("metal", c, (4.6, 0.08, 2.3), ch=0.03, rot=R)
        for x in np.linspace(-3.6, 3.6, 4):
            m.bloco("escuro", c + d * x + t * 0.12, (0.1, 0.08, 2.2), rot=R)
        m.viga("escuro", d * 4.4 + (0, 0, 8.5), d * 5.2 + (0, 0, 8.5), 0.6, 0.6, normal=(0, 0, 1))
    # toco do radiador arrancado
    a = math.pi + math.pi / 4
    d = np.array([math.cos(a), math.sin(a), 0.0])
    m.viga("escuro", d * 4.4 + (0, 0, 8.5), d * 5.6 + (0, 0, 8.5), 0.6, 0.6, normal=(0, 0, 1))
    m.bloco("metal", d * 6.4 + (0, 0, 8.0), (0.9, 0.08, 1.4), rot=rot_euler(x=20, y=35, z=math.degrees(a)))
    # mastro com antena parabólica e antenas de chicote (topo, +Y)
    m.prisma_n("metal", (0, 5.6, -5.0), 6, 0.3, 1.3, ch=0.05)
    frusto(m, "casco", (0, 7.4, -5.0), rot_euler(x=-60), 12, 1.6, 0.4, 0.0, -0.7)
    m.esfera("casco", np.array([0, 7.4, -5.0]) + rot_euler(x=-60) @ np.array([0, 0, -1.8]), 1.75, op=SUBTRAIR)
    m.haste("metal", (0, 7.4, -5.0), np.array([0, 7.4, -5.0]) + rot_euler(x=-60) @ np.array([0, 0, -1.4]), 0.06)
    for x, h in ((1.4, 4.5), (-1.2, 3.2)):
        m.haste("metal", (x, 4.3, 2.5), (x, 4.3 + h, 2.5), 0.05)
    # remendos
    for _ in range(6):
        a = 2 * math.pi * (int(rng.integers(0, 8)) + 0.5) / 8 + math.pi / 8
        n = np.array([math.cos(a), math.sin(a), 0.0])
        c = n * 4.4 + (0, 0, rng.uniform(-9, 9))
        placa(m, "remendo", c, n, (0, 0, 1), rng.uniform(0.8, 1.3), rng.uniform(0.6, 1.0), 0.08, ch=0.02)
    _faixa_perigo(m, "amarelo", "escuro", (0, -4.42, -10.0), (1.6, 0.35, 0.03), rot=eixos((1, 0, 0), (0, 0, 1)) @ rot_euler(x=180))
    return Peca("nucleo", m, (-14.8, -5.6, -14.2), (14.8, 12.8, 15.0), 0.05,
                {"casco": 4600, "escuro": 2600, "remendo": 450, "metal": 2400, "amarelo": 300, "luz": 200, "luz_azul": 120},
                angulo=32, h_conv=0.12, isolada=True)


def modelo_estacao():
    malhas = construir("estacao", [estacao_nucleo(), estacao_raio(), estacao_modulo(), estacao_modulo_q()])
    return paletizar("estacao", malhas)


# =============================================================================
#  ROCHAS DO FUNDO DO MAR (Nerídia): mesma convenção de mar.glb (raio ~1,
#  base plana em y = -0.75) com estratos, faces de fratura e quinas vivas.
# =============================================================================
def _rocha_mar(i):
    MR = _mar()
    m = Modelo(["rocha"])
    R = "rocha"
    rng = np.random.default_rng(1500 + i)
    if i == 0:      # matacão estratificado
        MR.poliedro(m, R, MR.nuvem(20, (0.98, 0.78, 0.9), rng, (0, 0.02, 0)), k=0.02)
        m.ruido(R, (0, 0, 0), 0.035, 1.4, oitavas=3, semente=51, cristas=0.35, estratos=0.04, freq_estratos=6.5,
                raio_bbox=3)
        MR.lascar_plano(m, R, (0, 0, 0), 7, 0.1, rng, y_min=-0.1, inclinar=22)
    elif i == 1:    # laje sedimentar em degraus (camadas deslocadas)
        for k, (y, hx, hz, rz) in enumerate([(-0.5, 1.0, 0.82, -6), (-0.15, 0.82, 0.66, 4), (0.14, 0.6, 0.5, -3)]):
            m.caixa(R, (0.08 * k, y, -0.05 * k), (hx, 0.17, hz), rot=rot_euler(y=15 + 14 * k, z=rz))
        m.ruido(R, (0, 0, 0), 0.03, 1.5, oitavas=3, semente=52, cristas=0.3, estratos=0.025, freq_estratos=12.0,
                raio_bbox=3)
        MR.lascar_plano(m, R, (0, -0.2, 0), 9, 0.09, rng, y_min=-0.1, inclinar=30)
    elif i == 2:    # basalto partido (poucas faces grandes)
        MR.poliedro(m, R, MR.nuvem(12, (1.08, 1.0, 1.02), rng, (0, 0.04, 0)), k=0.005)
        m.ruido(R, (0, 0, 0), 0.022, 1.6, oitavas=3, semente=53, cristas=0.4, raio_bbox=3)
        MR.lascar_plano(m, R, (0, 0, 0), 6, 0.09, rng, inclinar=25)
    else:           # bloco de penhasco alto (juntas verticais e camadas)
        MR.poliedro(m, R, MR.nuvem(16, (0.6, 0.75, 0.52), rng, (0.04, -0.1, 0)), k=0.01)
        MR.poliedro(m, R, MR.nuvem(12, (0.44, 0.42, 0.4), rng, (-0.08, 0.45, -0.04)), k=0.01, k_unir=0.0)
        m.ruido(R, (0, 0, 0), 0.03, 1.5, oitavas=3, semente=54, cristas=0.4, estratos=0.035, freq_estratos=7.0,
                raio_bbox=3)
        MR.lascar_plano(m, R, (0, 0, 0), 7, 0.08, rng, inclinar=18)
    m.ruido(R, (0, 0, 0), 0.01, 7.5, oitavas=2, semente=60 + i, cristas=0.5, raio_bbox=3)
    m.plano(R, (0, -1, 0), (0, -0.75, 0), k=0.0, op=INTERSECTAR)
    return Peca("rocha%d" % i, m, (-1.25, -0.8, -1.25), (1.25, 1.15, 1.25), 0.011, {"rocha": 4600},
                suav=0, angulo=40, h_conv=0.05, isolada=True)


def modelo_mar():
    return construir("mar", [_rocha_mar(i) for i in range(4)])


# =============================================================================
#  Programa
# =============================================================================
MODELOS = {
    "fragata": modelo_fragata,
    "olho": modelo_olho,
    "asteroides": modelo_asteroides,
    "cristais": modelo_cristais,
    "estacao": modelo_estacao,
    "mar": modelo_mar,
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
    for nome, fn in MODELOS.items():
        if so and nome not in so:
            antigas = _ler_cache(nome)
            if antigas is not None:
                todas.update(antigas)
                continue
        print(nome)
        malhas = fn()
        _salvar_cache(nome, malhas)
        todas.update(malhas)
        print("  %s: %d tri" % (nome, contar(malhas)))
    for no in sorted(todas):
        print("    %s: %d tri" % (no, len(todas[no].faces)))
    if "--sem-glb" not in sys.argv:
        sdf.exportar(todas, saida)
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (contar(todas), len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

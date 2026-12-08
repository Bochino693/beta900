"""
GALÁXIA X — ARENÁRIA (Planeta Deserto) e a TEMPESTADE SOLAR: esculturas.

Gera res://modelos3d/arenaria.glb, lido por ModelosArenaria
(scripts/modelos_arenaria.gd). Cada nó se chama "<peça>__<campo>" e já está
nas coordenadas locais do pivô da peça (frente = -Z, cima = +Y, metros).

  Inimigos de Arenária
    escaravelho   escaravelho de bronze com incrustações de ouro e turquesa
    abutre        abutre mecânico de penas-lâmina
    verme         verme da areia: bocarra de três pétalas e anéis blindados
    obelisco      obelisco-canhão: fuste com pirâmide flutuante e Olho de Hórus
    mina_areia    orbe de areia compactada cintada de bronze, núcleo aceso
  Prisão
    sarcofago     sarcófago de bronze gradeado (caixa + tampa com máscara)
    arenita       habitante de Arenária (alto, pele dourada, toucado de linho)
    elo           elo de corrente (MultiMesh)
  Cenário
    coluna, coluna_quebrada, bloco0, bloco1, cabeca_colossal, portal,
    rocha0..2 (arenito estratificado), guindaste, perfuratriz
  Chefe: KHEPRAX, O ESCARAVELHO-REI (corpo, élitros, asas, patas)
  Rota solar: chama_solar, satelite, arraia (corpo, arreio, implante)

Uso:  python arenaria.py [--rapido] [--so=peca1,peca2] [--saida=arquivo.glb]
Sem --so refaz o que não estiver no cache (_cache_arenaria/<modo>/<peça>.npz);
com --so refaz só as peças pedidas.
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_arenaria", "numba"))
os.environ.setdefault("NUMBA_NUM_THREADS", "2")

import numpy as np  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import (Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, UNIR, TEMP_INICIO,  # noqa: E402,F401
                 TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR)
import mar  # noqa: E402  (relevos de rocha, malhador estendido, lascas)
from criaturas import nz, catmull, projetar, membro, tubo_sup, aleta, _asa_inseto, espelhar_malha  # noqa: E402

RAPIDO = "--rapido" in sys.argv
METODO = "mc" if "--mc" in sys.argv else "dc"
FATOR = 1.7 if RAPIDO else 1.0
CACHE = os.path.join(AQUI, "_cache_arenaria", "rapido" if RAPIDO else "final")
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "arenaria.glb")


def tri(n):
    # orçamento fixo de triângulos (o modo --rapido só muda a resolução da
    # grade; o final esculpe mais fino mas entrega o mesmo número de faces)
    return max(80, int(n / 2.89))


def P(passo):
    return passo * FATOR


DUROS = {"bronze": 32, "ouro": 32, "metal": 32, "escuro": 32, "pedra": 36, "placa": 32, "ferro": 32, "faixa": 32,
         "casco": 32, "interno": 32, "painel": 32, "lapis": 30, "gema": 22, "olho": 22, "dente": 30, "luz": 30,
         "rocha": 36}


def peca(m, bmin, bmax, passo, alvos, **kw):
    d = dict(modelo=m, bmin=bmin, bmax=bmax, passo=P(passo), alvos={c: tri(n) for c, n in alvos.items()})
    d.update(kw)
    # superfície dura: normais separadas nas quinas (a aresta aparece na luz)
    ad = dict(DUROS)
    ad = {c: a for c, a in ad.items() if c in alvos}
    ad.update(d.get("angulo_duro") or {})
    d["angulo_duro"] = ad
    # uniões secas no que é duro (bronze, pedra, metal): k reduzido a 30%
    duros = {m.campos.index(c) for c in DUROS if c in m.campos}
    fk = d.pop("fator_k", 0.3)
    for i, pr in enumerate(m.prims):
        if pr[2] in duros and pr[3] > 0.0:
            m.prims[i] = (pr[0], pr[1], pr[2], pr[3] * fk) + tuple(pr[4:])
    return d


def tangente(eixo):
    """Um vetor qualquer perpendicular ao eixo."""
    e = nz(eixo)
    t = np.cross(e, (0, 1, 0)) if abs(e[1]) < 0.9 else np.cross(e, (1, 0, 0))
    return nz(t)


def relevo_pedra(sem, amp=0.012, freq=3.0, fenda=0.03, fenda_freq=1.2, estr=0.0, estr_freq=6.0, crista=0.0):
    """Desgaste de arenito/pedra esculpida: grão, fendas finas, camadas."""
    return mar.relevo_rocha(amp=amp, freq=freq, oit=3, sem=sem, torcer=0.4, crista=crista, crista_freq=2.0,
                            fenda=fenda, fenda_larg=0.02, fenda_freq=fenda_freq, fenda_esticar=1.6, fenda_sumir=0.15,
                            estr=estr, estr_freq=estr_freq, estr_ondular=0.25)


def facetado(m, campo, c, raios, nu=10, nv=5, rot=None, k=0.0, inflar=1.08, op_temp=TEMP_INICIO, cortes=()):
    """Volume elipsoidal LAPIDADO: o elipsoide cortado por planos tangentes
    numa grade de latitude/longitude -> facetas planas de arestas vivas
    (armadura, gemas, placas). Grava no campo com o raio de fusão k."""
    c = np.array(c, float)
    R = np.eye(3) if rot is None else np.array(rot, float)
    a = np.array(raios, float)
    m.elipsoide(campo, c, tuple(a * inflar), rot=R, op=op_temp)
    lats = [-math.pi / 2, math.pi / 2] + [(-0.5 + (j + 0.5) / nv) * math.pi * 0.86 for j in range(nv)]
    for j, lat in enumerate(lats):
        n_lon = 1 if j < 2 else nu
        for i in range(n_lon):
            lon = (i + 0.5 * (j % 2)) * 2 * math.pi / nu
            ps = np.array([math.cos(lat) * math.cos(lon), math.sin(lat), math.cos(lat) * math.sin(lon)])
            q = a * ps
            n = q / (a * a)
            n /= np.linalg.norm(n)
            m.plano(campo, R @ n, c + R @ q, op=TEMP_INTERSECTAR)
    for (nc, pc) in cortes:
        m.plano(campo, nc, pc, op=TEMP_INTERSECTAR)
    return m.gravar(campo, k)


def segmento(m, campo, a, b, larg, alt, chanfro=0.0, k=0.0, eixo_x=None, op=UNIR):
    """Barra de seção retangular chanfrada de a até b (patas, vigas, hastes)."""
    a = np.array(a, float)
    b = np.array(b, float)
    d = b - a
    L = float(np.linalg.norm(d))
    ex = tangente(d) if eixo_x is None else eixo_x
    m.caixa(campo, (a + b) * 0.5, (larg, L * 0.5 + min(larg, alt) * 0.5, alt), arred=chanfro, k=k, rot=base_y(d, ex), op=op)


def sulco(m, campo, a, b, n, larg, op=SUBTRAIR, k=0.0):
    """Sulco em V (op=SUBTRAIR) ou friso em V (op=UNIR) de a até b sobre uma
    superfície de normal n: caixa girada 45° com a aresta apontando a normal."""
    a = np.array(a, float)
    b = np.array(b, float)
    d = b - a
    L = float(np.linalg.norm(d))
    if L < 1e-6:
        return
    n = nz(n)
    t = np.cross(nz(d), n)
    if np.linalg.norm(t) < 1e-6:
        return
    x = nz(n + nz(t))
    m.caixa(campo, (a + b) * 0.5, (larg * 0.7071, L * 0.5 + larg * 0.4, larg * 0.7071), rot=base_y(d, x), op=op, k=k)


def gravar_traco(m, campo, pts, larg, op=SUBTRAIR, campo_proj=None, desloc=0.0, k=0.0):
    """Grava (ou levanta) um traço que segue a superfície do campo."""
    pp, nn = projetar(m, campo_proj or campo, pts)
    pp = pp + nn * desloc
    for i in range(len(pp) - 1):
        sulco(m, campo, pp[i], pp[i + 1], nn[i] + nn[i + 1], larg, op=op, k=k)
    return pp, nn


# =============================================================================
#  ESCARAVELHO — escaravelho de bronze (escolta). Élitros polidos com sutura
#  de ouro, pronoto com turquesa engastada, escudo da cabeça em ancinho de
#  seis dentes, olhos acesos, patas dianteiras de cavar.
#  Pivôs: corpo; asa_d/asa_e em (±0.78, 0.22, -0.42) — asas ao longo de ±X.
# =============================================================================
def escaravelho_corpo():
    m = Modelo(["bronze", "escuro", "ouro", "gema", "olho"])
    B, K, G, J, O = "bronze", "escuro", "ouro", "gema", "olho"
    # ventre: placas lapidadas com degraus entre os segmentos
    for i in range(4):
        z = -0.05 + i * 0.4
        facetado(m, K, (0, -0.3 + i * 0.02, z), (0.86 - abs(i - 1.2) * 0.1, 0.36, 0.34), nu=10, nv=4, k=0.0)
    facetado(m, K, (0, -0.22, 1.5), (0.6, 0.32, 0.42), nu=10, nv=4)
    # élitros: duas cascas lapidadas que se encontram na sutura (aresta viva)
    ini = m.tamanho()
    m.entrar((0.5, 0.18, 0.55))
    facetado(m, B, (0, 0, 0), (0.62, 0.8, 1.36), nu=12, nv=6, inflar=1.06, rot=rot_euler(z=-8))
    m.sair()
    m.espelhar(ini)
    m.plano(B, (0, -1, 0), (0, -0.2, 0))
    # sulcos longitudinais e orla elevada, com friso de ouro na sutura
    for sx in (-1, 1):
        for j, x in enumerate((0.22, 0.46, 0.7)):
            cc = [(x * sx * (1.0 - 0.25 * t * t), 1.6, z) for t, z in zip(np.linspace(-1, 1, 10), np.linspace(-0.55, 1.75, 10))]
            gravar_traco(m, B, cc, 0.028)
        cc = [(0.9 * sx * (1.0 - 0.18 * t * t), 0.0, z) for t, z in zip(np.linspace(-1, 1, 12), np.linspace(-0.55, 1.85, 12))]
        gravar_traco(m, G, cc, 0.04, op=UNIR, campo_proj=B, desloc=0.01)
    cc = [(0.0, 1.6, z) for z in np.linspace(-0.6, 1.92, 12)]
    gravar_traco(m, G, cc, 0.05, op=UNIR, campo_proj=B)
    # cartuchos de turquesa engastados em molduras de ouro
    for sx in (-1, 1):
        for z, r in ((0.3, 0.15), (1.05, 0.12)):
            p, n = projetar(m, B, [(0.5 * sx, 1.6, z)])
            p, n = p[0], n[0]
            m.cilindro(G, p, 0.035, r + 0.05, rot=base_y(n))
            facetado(m, J, p + n * 0.035, (r, 0.05, r), nu=8, nv=2, rot=base_y(n))
    # pronoto lapidado com chifre duplo e o sol de turquesa
    facetado(m, B, (0, 0.24, -0.7), (0.98, 0.48, 0.56), nu=14, nv=5, inflar=1.05)
    m.plano(B, (0, -1, 0), (0, -0.2, 0))
    gravar_traco(m, G, [(x, 1.5, -0.42 + abs(x) * 0.1) for x in np.linspace(-0.9, 0.9, 11)], 0.035, op=UNIR, campo_proj=B)
    for sx in (-1, 1):
        m.lamina(B, (0.22 * sx, 0.55, -0.86), (0.3 * sx, 1.05, -1.28), 0.13, 0.06, (1, 0, 0), k=0.02)
    p, n = projetar(m, B, [(0, 1.5, -0.66)])
    m.cilindro(G, p[0], 0.04, 0.27, rot=base_y(n[0]))
    for i in range(12):
        a = i * math.pi / 6
        d = np.array([math.cos(a), 0, math.sin(a)])
        q = base_y(n[0]) @ d
        m.lamina(G, p[0] + q * 0.24, p[0] + q * 0.4 + n[0] * 0.02, 0.05, 0.02, n[0], k=0.0)
    facetado(m, J, p[0] + n[0] * 0.05, (0.2, 0.08, 0.2), nu=8, nv=2, rot=base_y(n[0]))
    # cabeça: escudo em ancinho de seis dentes (placa chanfrada)
    facetado(m, K, (0, 0.0, -1.22), (0.55, 0.3, 0.4), nu=10, nv=4)
    m.entrar((0, 0.1, -1.45))
    m.caixa(B, (0, 0, 0), (0.72, 0.07, 0.36), op=TEMP_INICIO)
    for sx in (-1, 1):
        m.plano(B, nz((0.8 * sx, 0, -0.6)), (0.5 * sx, 0, -0.2), op=TEMP_INTERSECTAR)
        m.plano(B, nz((0.4 * sx, 1.0, 0)), (0.3 * sx, 0.05, 0), op=TEMP_INTERSECTAR)
    m.gravar(B)
    m.sair()
    for i in range(6):
        x = -0.6 + i * 0.24
        m.lamina(G, (x * 0.9, 0.1, -1.66 + abs(x) * 0.3), (x * 1.1, 0.06, -2.0 + abs(x) * 0.45), 0.08, 0.035, (1, 0, 0))
    for sx in (-1, 1):
        m.cilindro(B, (0.5 * sx, 0.03, -1.2), 0.07, 0.16, rot=rot_euler(z=90))
        facetado(m, O, (0.52 * sx, 0.03, -1.2), (0.12, 0.11, 0.13), nu=8, nv=3)
        m.lamina(B, (0.42 * sx, 0.14, -1.12), (0.7 * sx, 0.2, -1.36), 0.1, 0.03, (0, 0, 1))
    # seis patas segmentadas, de seção angulosa, com espinhos e garras
    for s in (-1, 1):
        for j, z in enumerate((-0.95, -0.2, 0.55)):
            q = np.array([0.6 * s, -0.36, z])
            j1 = np.array([1.22 * s, -0.4, z + (-0.38, 0.0, 0.28)[j]])
            j2 = np.array([1.45 * s, -0.92, z + (-0.78, 0.12, 0.72)[j]])
            j3 = np.array([1.38 * s, -1.15, z + (-1.05, 0.3, 1.02)[j]])
            segmento(m, K, q, j1, 0.12, 0.09, chanfro=0.04)
            segmento(m, B, j1, j2, 0.1, 0.07, chanfro=0.03)
            segmento(m, K, j2, j3, 0.06, 0.045, chanfro=0.02)
            m.cilindro(G, j1, 0.08, 0.1, rot=base_y(j2 - q))
            for t in (0.25, 0.5, 0.75):
                pp = j1 + (j2 - j1) * t
                fora = nz(np.cross(j2 - j1, (0, 0, 1)) * s + np.array([0, 0.3, 0]))
                m.lamina(G if j == 0 else K, pp + fora * 0.05, pp + fora * (0.26 if j == 0 else 0.14) + nz(j2 - j1) * 0.07,
                         0.05 if j == 0 else 0.03, 0.022, nz(j2 - j1))
            for g in (-1, 1):
                m.lamina(K, j3, j3 + nz(j3 - j2) * 0.14 + np.array([0, 0, g * 0.07]), 0.035, 0.02, (0, 1, 0))
    # bocal de propulsão sob o abdômen
    m.cilindro(K, (0, -0.48, 1.55), 0.06, 0.26, rot=rot_euler(x=0))
    facetado(m, J, (0, -0.56, 1.55), (0.2, 0.05, 0.2), nu=8, nv=2)
    return peca(m, (-1.9, -1.45, -2.25), (1.9, 1.2, 2.2), 0.012,
                {B: 9500, K: 6000, G: 4200, J: 700, O: 300}, angulo_duro={B: 32, K: 32, G: 30, J: 20, O: 20},
                suavizar={B: 0, K: 0, G: 0, J: 0, O: 0})


def escaravelho_asa():
    m = Modelo(["membrana", "veia"])
    _asa_inseto(m, "membrana", "veia", 2.35, 0.95, 0.18, 0.45, 0.012, 5, 10, 0.017)
    return peca(m, (-0.2, -0.12, -0.45), (2.55, 0.12, 1.25), 0.009, {"membrana": 1400, "veia": 2600},
                suavizar={"membrana": 2, "veia": 1})


# =============================================================================
#  ABUTRE — abutre mecânico: tronco de placas, gola de penas-lâmina, pescoço
#  articulado, cabeça pelada com bico de ouro em gancho, leque de cauda.
#  Pivôs: corpo; asa_d/asa_e em (±0.42, 0.18, -0.3).
# =============================================================================
def abutre_corpo():
    m = Modelo(["metal", "escuro", "ouro", "olho", "luz"])
    M, K, G, O, L = "metal", "escuro", "ouro", "olho", "luz"
    m.elipsoide(M, (0, 0.0, 0.15), (0.55, 0.48, 1.05))
    m.elipsoide(M, (0, -0.1, -0.35), (0.5, 0.5, 0.6), k=0.3)
    m.elipsoide(M, (0, -0.38, -0.2), (0.12, 0.26, 0.55), k=0.15)
    for z in (-0.42, 0.05, 0.5):
        m.toro(M, (0, -0.02, z), 0.5 - abs(z) * 0.12, 0.028, rot=rot_euler(x=90), op=SUBTRAIR, k=0.01)
    # gola de penas-lâmina
    for i in range(16):
        a = 2 * math.pi * i / 16
        rad = np.array([math.cos(a), math.sin(a) * 0.9, 0])
        base = np.array([0, 0.12, -0.62]) + rad * 0.32
        ponta = base + rad * 0.32 + np.array([0, -0.08, 0.45])
        m.lamina(K, base, ponta, 0.1, 0.022, (-math.sin(a), math.cos(a), 0), k=0.02)
    # pescoço articulado e cabeça
    pesc = catmull([(0, 0.12, -0.62), (0, 0.36, -0.95), (0, 0.3, -1.25), (0, 0.2, -1.45)], 7)
    tubo_sup(m, K, pesc, [0.2, 0.17, 0.14, 0.13, 0.12, 0.12, 0.12], k=0.06)
    for i in (1, 3, 5):
        d = nz(pesc[i + 1] - pesc[i - 1])
        m.toro(M, pesc[i], 0.135, 0.03, rot=base_y(d))
    m.elipsoide(M, (0, 0.2, -1.6), (0.17, 0.18, 0.3), k=0.06)
    for s in (-1, 1):
        m.elipsoide(M, (0.1 * s, 0.3, -1.66), (0.08, 0.05, 0.16), k=0.04)
        m.elipsoide(O, (0.12 * s, 0.25, -1.7), (0.05, 0.045, 0.055))
    bico = catmull([(0, 0.21, -1.8), (0, 0.19, -2.0), (0, 0.13, -2.15), (0, 0.01, -2.2), (0, -0.07, -2.13)], 7)
    tubo_sup(m, G, bico, [0.1, 0.085, 0.07, 0.055, 0.04, 0.022, 0.01], k=0.04)
    m.cone(G, (0, 0.1, -1.84), (0, 0.06, -2.05), 0.065, 0.02, k=0.03)
    # leque da cauda
    for i in range(7):
        a = math.radians(-36 + 12 * i)
        base = np.array([math.sin(a) * 0.15, 0.04, 1.0])
        ponta = base + np.array([math.sin(a) * 0.55, -0.06, math.cos(a) * 0.95])
        m.lamina(M, base, ponta, 0.13, 0.03, (math.cos(a), 0, -math.sin(a)), k=0.03)
    # patas com garras recolhidas
    for s in (-1, 1):
        membro(m, K, [(0.25 * s, -0.32, 0.25), (0.32 * s, -0.7, 0.4), (0.28 * s, -0.95, 0.25)], [0.09, 0.07, 0.06], k=0.04)
        for g in range(3):
            a = math.radians(-30 + g * 30)
            p0 = np.array([0.28 * s, -0.97, 0.22])
            garra = catmull([p0, p0 + np.array([math.sin(a) * 0.12, -0.05, -0.12]), p0 + np.array([math.sin(a) * 0.2, -0.16, -0.16])], 4)
            tubo_sup(m, G, garra, [0.04, 0.03, 0.018, 0.006], k=0.02)
    # propulsor
    m.elipsoide(L, (0, -0.18, 1.02), (0.16, 0.1, 0.06))
    m.toro(K, (0, -0.18, 1.0), 0.17, 0.04, rot=rot_euler(x=90))
    return peca(m, (-1.15, -1.25, -2.35), (1.15, 0.8, 2.15), 0.012,
                {M: 6000, K: 4500, G: 1400, O: 200, L: 200}, suavizar={M: 2, K: 2, G: 1})


def abutre_asa():
    m = Modelo(["metal", "escuro", "luz"])
    M, K, L = "metal", "escuro", "luz"
    braco = catmull([(0, 0, 0), (0.9, 0.12, 0.05), (1.9, 0.08, 0.15), (2.9, -0.04, 0.38)], 10)
    tubo_sup(m, K, braco, list(np.linspace(0.13, 0.05, len(braco))), k=0.04)
    for i in (2, 5, 8):
        m.esfera(M, braco[i], 0.1, k=0.03)
    # coberteiras (placas largas junto ao bordo de ataque)
    for i in range(8):
        x = 0.15 + i * 0.34
        base = np.array([x, 0.06 - x * 0.02, 0.08 + x * 0.06])
        m.lamina(M, base, base + np.array([0.12, -0.02, 0.48]), 0.2, 0.03, (1, 0, 0), k=0.03)
    # secundárias
    for i in range(10):
        x = 0.1 + i * 0.2
        base = np.array([x, 0.0 - x * 0.02, 0.2 + x * 0.06])
        comp = 1.0 - i * 0.02
        m.lamina(M, base, base + np.array([0.08, -0.03, comp]), 0.14, 0.024, (1, 0, 0), k=0.02)
    # primárias ("dedos") abertas na ponta
    for i in range(6):
        a = math.radians(10 + i * 14)
        base = np.array([2.1 + i * 0.13, -0.02, 0.32 + i * 0.03])
        ponta = base + np.array([math.cos(a) * 1.25, -0.05, math.sin(a) * 1.0])
        m.lamina(M, base, ponta, 0.13, 0.024, nz(np.cross(ponta - base, (0, 1, 0))), k=0.02)
    # filete aceso no bordo de ataque
    tubo_sup(m, L, [p + np.array([0, 0.02, -0.1]) for p in braco[1:8]], [0.025] * 7, k=0.0)
    return peca(m, (-0.25, -0.3, -0.3), (4.3, 0.35, 2.2), 0.012, {M: 3800, K: 1200, L: 120}, suavizar={M: 1, K: 2})


# =============================================================================
#  VERME DA AREIA — bocarra de três pétalas dentadas e garganta acesa,
#  anéis de placas blindadas. Pivôs: cabeca (raiz) e anel (cadeia em +Z).
# =============================================================================
def verme_cabeca():
    m = Modelo(["placa", "pele", "dente", "luz"])
    A, Pp, D, L = "placa", "pele", "dente", "luz"
    m.cone(Pp, (0, 0, 0.75), (0, 0, -1.55), 1.38, 1.5, k=0.0)
    m.cone(Pp, (0, 0, -2.7), (0, 0, -0.35), 1.22, 0.32, k=0.2, op=SUBTRAIR)
    # pétalas da boca
    for i in range(3):
        a = math.radians(90 + 120 * i)
        r = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-math.sin(a), math.cos(a), 0])
        raiz = r * 1.18 + np.array([0, 0, -1.25])
        ponta = r * 2.45 + np.array([0, 0, -2.95])
        d = nz(ponta - raiz)
        nrm = nz(np.cross(d, t))
        if np.dot(nrm, r) < 0:
            nrm = -nrm
        aleta(m, A, raiz, ponta, 1.05, 0.32, nrm, 0.34, k=0.15, suave=0.05)
        # sulcos da couraça da pétala
        for f in (0.3, 0.55, 0.78):
            c = raiz + (ponta - raiz) * f
            m.caixa(A, c + nrm * 0.17, (0.95 - f * 0.6, 0.03, 0.05), arred=0.01, rot=base_y(t, d), op=SUBTRAIR)
        # dentes na face interna, apontando para o eixo
        for j in range(7):
            f = 0.15 + j * 0.12
            lat = ((j % 3) - 1) * (0.45 - f * 0.25)
            base = raiz + (ponta - raiz) * f - nrm * 0.12 + t * lat
            alvo = base - nrm * (0.55 - f * 0.25) + np.array([0, 0, 0.15])
            m.cone(D, base, alvo, 0.11 - f * 0.04, 0.012, k=0.03)
    # coroas de dentes na garganta
    for k_, (z, raio) in enumerate([(-1.45, 1.12), (-1.0, 0.86), (-0.6, 0.62)]):
        n = 14 - k_ * 3
        for j in range(n):
            a = 2 * math.pi * (j + 0.5 * k_) / n
            r = np.array([math.cos(a), math.sin(a), 0])
            base = r * raio + np.array([0, 0, z])
            m.cone(D, base, base - r * (0.42 - k_ * 0.08) + np.array([0, 0, 0.22]), 0.085, 0.01, k=0.02)
    m.esfera(L, (0, 0, -0.05), 0.42)
    m.elipsoide(L, (0, 0, 0.05), (0.55, 0.55, 0.25), k=0.1)
    # placas blindadas em volta da cabeça
    for b, (z0, z1, rr) in enumerate([(-1.55, -0.85, 1.56), (-0.8, -0.1, 1.5), (-0.05, 0.7, 1.45)]):
        zc = (z0 + z1) * 0.5
        n = 9
        for j in range(n):
            a = 2 * math.pi * (j + 0.5 * (b % 2)) / n
            r = np.array([math.cos(a), math.sin(a), 0])
            t = np.array([-math.sin(a), math.cos(a), 0])
            rot = np.stack([t, r, np.array([0, 0, 1.0])], axis=1)
            m.caixa(A, r * rr + np.array([0, 0, zc]), (rr * math.sin(math.pi / n) * 1.05, 0.12, (z1 - z0) * 0.5),
                    arred=0.08, k=0.04, rot=rot @ rot_euler(x=-6))
            if r[1] > 0.3 and b == 1:
                m.cone(A, r * (rr + 0.1) + np.array([0, 0, zc]), r * (rr + 0.55) + np.array([0, 0, zc + 0.35]), 0.12, 0.02, k=0.05)
    return peca(m, (-2.9, -2.9, -3.3), (2.9, 2.9, 0.95), 0.018,
                {A: 9000, Pp: 3500, D: 4500, L: 300}, suavizar={A: 2, Pp: 3, D: 1})


def verme_anel():
    m = Modelo(["placa", "pele"])
    A, Pp = "placa", "pele"
    m.cone(Pp, (0, 0, -0.72), (0, 0, 0.72), 1.32, 1.32, k=0.0)
    n = 9
    for j in range(n):
        a = 2 * math.pi * j / n
        r = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-math.sin(a), math.cos(a), 0])
        rot = np.stack([t, r, np.array([0, 0, 1.0])], axis=1)
        m.caixa(A, r * 1.42, (1.42 * math.sin(math.pi / n) * 1.05, 0.12, 0.55), arred=0.08, k=0.04, rot=rot @ rot_euler(x=-7))
        m.caixa(A, r * 1.52 + np.array([0, 0, 0]), (0.18, 0.04, 0.4), arred=0.03, k=0.02, rot=rot)
        if r[1] > 0.5:
            m.cone(A, r * 1.5, r * 1.95 + np.array([0, 0, 0.45]), 0.12, 0.02, k=0.05)
    return peca(m, (-2.0, -2.1, -0.85), (2.0, 2.1, 0.95), 0.018, {A: 2800, Pp: 700}, suavizar={A: 2, Pp: 3})


# =============================================================================
#  OBELISCO-CANHÃO — pedestal escalonado, fuste afunilado com faixas de ouro e
#  colunas de glifos acesas; no topo, garras que sustentam a pirâmide
#  flutuante com o Olho de Hórus (pivô "topo" em (0, 10.4, 0), mira).
# =============================================================================
def obelisco_base():
    m = Modelo(["pedra", "ouro", "luz"])
    Pd, G, L = "pedra", "ouro", "luz"
    m.caixa(Pd, (0, 0.32, 0), (1.85, 0.32, 1.85), arred=0.05)
    m.caixa(Pd, (0, 0.9, 0), (1.42, 0.27, 1.42), arred=0.05, k=0.02)
    m.caixa(Pd, (0, 1.28, 0), (1.18, 0.12, 1.18), arred=0.03, k=0.02)
    # fuste: tronco de pirâmide
    w0, w1, y0, y1 = 0.98, 0.64, 1.35, 9.0
    inc = (w0 - w1) / (y1 - y0)
    m.caixa(Pd, (0, (y0 + y1) * 0.5, 0), (1.1, (y1 - y0) * 0.5, 1.1), op=TEMP_INICIO)
    for ax in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        n = nz((ax[0], inc, ax[1]))
        m.plano(Pd, n, (ax[0] * w0, y0, ax[1] * w0), k=0.02, op=TEMP_INTERSECTAR)
    m.gravar(Pd, 0.02)
    # painéis rebaixados com colunas de glifos acesas
    for ax in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        for y in np.linspace(2.0, 8.2, 12):
            w = w0 - (y - y0) * inc
            c = np.array([ax[0] * w, y, ax[1] * w])
            rot = base_y((ax[0], inc, ax[1]), (ax[1], 0, -ax[0]))
            m.caixa(Pd, c, (0.16, 0.035, 0.16), arred=0.01, rot=rot, op=SUBTRAIR, k=0.005)
            m.caixa(L, c - np.array([ax[0], 0, ax[1]]) * 0.02, (0.12, 0.025, 0.12), rot=rot)
        for lado in (-1, 1):
            # molduras laterais do painel
            y = 5.1
            w = w0 - (y - y0) * inc
            t = np.array([ax[1], 0, -ax[0]]) * lado * (w * 0.62)
            c = np.array([ax[0] * w, y, ax[1] * w]) + t
            m.caixa(Pd, c, (0.03, 3.4, 0.03), rot=base_y((ax[0] * inc, 1, ax[1] * inc)), op=SUBTRAIR, k=0.005)
    for y in (1.55, 8.75):
        w = w0 - (y - y0) * inc
        m.caixa(G, (0, y, 0), (w + 0.03, 0.09, w + 0.03), arred=0.02)
    # garras de sustentação do topo
    for i in range(4):
        a = math.radians(45 + 90 * i)
        r = np.array([math.cos(a), 0, math.sin(a)])
        base = r * 0.58 + np.array([0, 8.95, 0])
        garra = catmull([base, base + r * 0.25 + np.array([0, 0.35, 0]), base + r * 0.1 + np.array([0, 0.8, 0])], 6)
        tubo_sup(m, G, garra, [0.12, 0.1, 0.08, 0.06, 0.045, 0.03], k=0.03)
        m.esfera(L, garra[-1] + np.array([0, 0.05, 0]), 0.07)
    m.caixa(G, (0, 9.05, 0), (0.6, 0.06, 0.6), arred=0.02)
    return peca(m, (-1.95, -0.05, -1.95), (1.95, 9.9, 1.95), 0.016, {Pd: 7000, G: 2600, L: 1400},
                extra={Pd: (relevo_pedra(5, amp=0.01, fenda=0.025), 0.15)}, angulo_duro={G: 35, L: 30},
                suavizar={Pd: 1})


def obelisco_topo():
    m = Modelo(["ouro", "pedra", "olho", "luz"])
    G, Pd, O, L = "ouro", "pedra", "olho", "luz"
    # pirâmide dupla (ponta para cima, base invertida curta)
    m.esfera(G, (0, 0.0, 0), 1.8, op=TEMP_INICIO)
    for ax in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        m.plano(G, nz((ax[0], 0.45, ax[1])), (ax[0] * 0.66, 0, ax[1] * 0.66), k=0.015, op=TEMP_INTERSECTAR)
        m.plano(G, nz((ax[0], -1.1, ax[1])), (ax[0] * 0.66, 0, ax[1] * 0.66), k=0.015, op=TEMP_INTERSECTAR)
    m.gravar(G)
    # cinta de pedra escura com o olho
    m.caixa(Pd, (0, 0.0, 0), (0.7, 0.14, 0.7), arred=0.03, k=0.01)
    # Olho de Hórus na face da frente (-Z)
    fr = nz((0, 0.45, -1))
    c = np.array([0, 0.42, -0.66 + 0.42 / 0.45 * 0.45 * 0.0]) + np.array([0, 0, 0.16])
    c, n = projetar(m, G, [(0, 0.45, -0.8)])
    c, n = c[0], n[0]
    rot = base_y(n, (1, 0, 0))
    m.elipsoide(G, c - n * 0.04, (0.32, 0.06, 0.15), rot=rot, op=SUBTRAIR, k=0.01)
    m.elipsoide(O, c - n * 0.04, (0.24, 0.05, 0.12), rot=rot)
    m.esfera(L, c - n * 0.01, 0.07)
    # traços do olho (sobrancelha, lágrima, espiral)
    t = nz(np.cross(n, (0, 1, 0)))
    up = nz(np.cross(t, n))
    m.cone(Pd, c + up * 0.22 - t * 0.3 + n * 0.01, c + up * 0.24 + t * 0.32 + n * 0.01, 0.035, 0.03, k=0.01)
    m.cone(Pd, c - up * 0.13, c - up * 0.38 - t * 0.04, 0.03, 0.025, k=0.01)
    esp = [c - up * 0.13 + t * 0.12, c - up * 0.3 + t * 0.2, c - up * 0.36 + t * 0.32, c - up * 0.3 + t * 0.4, c - up * 0.22 + t * 0.36]
    tubo_sup(m, Pd, [p + n * 0.01 for p in esp], [0.028] * 5, k=0.01)
    return peca(m, (-0.9, -0.75, -0.9), (0.9, 1.7, 0.9), 0.01, {G: 3200, Pd: 1600, O: 300, L: 100},
                angulo_duro={G: 30, Pd: 35}, suavizar={O: 2})


# =============================================================================
#  MINA DE AREIA — orbe de areia compactada com rachaduras acesas, cintas de
#  bronze e espinhos.
# =============================================================================
def mina_areia():
    m = Modelo(["areia", "bronze", "luz"])
    A, B, L = "areia", "bronze", "luz"
    m.esfera(A, (0, 0, 0), 0.95)
    m.ruido(A, (0, 0, 0), 0.08, 1.8, oitavas=3, semente=8, cristas=0.4, raio_bbox=3)
    m.esfera(L, (0, 0, 0), 0.8)
    m.toro(B, (0, 0, 0), 1.0, 0.07, k=0.02)
    m.toro(B, (0, 0, 0), 1.0, 0.07, rot=rot_euler(z=90), k=0.02)
    m.toro(B, (0, 0, 0), 1.0, 0.07, rot=rot_euler(x=90), k=0.02)
    for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)):
        d = np.array(d, float)
        m.cone(B, d * 0.95, d * 1.65, 0.16, 0.02, k=0.04)
        m.toro(B, d * 1.03, 0.17, 0.04, rot=base_y(d))
    for d in mar.nuvem(8, (1, 1, 1), np.random.default_rng(3)):
        d = nz(d)
        m.elipsoide(B, d * 0.98, (0.12, 0.05, 0.12), rot=base_y(d), k=0.02)
    rel = mar.relevo_rocha(amp=0.04, freq=2.0, oit=3, sem=9, torcer=0.6, fenda=0.22, fenda_larg=0.045,
                           fenda_freq=1.4, fenda_sumir=0.0, poro=0.04, poro_freq=5.0)
    return peca(m, (-1.8, -1.8, -1.8), (1.8, 1.8, 1.8), 0.013, {A: 4200, B: 2600, L: 700},
                extra={A: (rel, 0.4)}, suavizar={A: 1, B: 2}, banda=2.5)


# =============================================================================
#  PRISÃO — sarcófago de bronze antropoide em pé, frente gradeada, tampa com
#  máscara dourada aberta de lado; dentro, os Arenitas.
#  Pivôs: caixa (raiz), tampa (dobradiça em (-0.86, 0, -0.05)), arenita.
# =============================================================================
def _contorno_sarcofago(m, campo, enc=0.0, op=UNIR, k=0.25):
    m.elipsoide(campo, (0, 1.78, 0.05), (0.66 - enc, 0.72 - enc, 0.62 - enc), k=0.0 if op == UNIR else 0.0, op=op)
    sub = TEMP_UNIR if op in (TEMP_INICIO, TEMP_UNIR) else op
    m.elipsoide(campo, (0, 0.55, 0.05), (0.9 - enc, 1.25 - enc, 0.62 - enc), k=k, op=sub)
    m.cone(campo, (0, -0.4, 0.05), (0, -2.25, 0.12), 0.8 - enc, 0.55 - enc, k=k, op=sub)


def sarcofago_caixa():
    m = Modelo(["bronze", "ouro", "lapis", "escuro"])
    B, G, Lp, K = "bronze", "ouro", "lapis", "escuro"
    _contorno_sarcofago(m, B)
    m.caixa(B, (0, -2.38, 0.08), (0.66, 0.14, 0.6), arred=0.05, k=0.08)
    # oco + frente aberta
    _contorno_sarcofago(m, B, enc=0.12, op=SUBTRAIR, k=0.25)
    m.caixa(B, (0, 0, -1.0), (2.0, 3.2, 1.02), op=SUBTRAIR, k=0.02)
    # faixas de lápis e ouro em volta do casco (asas de Ísis estilizadas)
    for y in np.linspace(-1.9, 0.9, 8):
        campo = Lp if int(round((y + 1.9) / 0.4)) % 2 == 0 else G
        m.toro_eli(campo, (0, y, 0.06), 0.86 - max(0, -y) * 0.07, 0.6, 0.035, k=0.01, op=UNIR)
    for campo in (Lp, G):
        m.caixa(campo, (0, 0, -1.25), (2.0, 3.2, 1.0), op=SUBTRAIR)  # faixas só nos lados e atrás
    # moldura de ouro em volta da abertura
    borda = []
    for t in np.linspace(0, 1, 26):
        a = math.pi * t
        y = 1.78 + 0.62 * math.sin(a) if t < 0.5 or True else 0
        borda.append(None)
    for s in (-1, 1):
        pts = [(0.0, 2.45, 0.0), (0.42 * s, 2.32, 0.0), (0.6 * s, 1.9, 0.0), (0.58 * s, 1.35, 0.0), (0.82 * s, 0.9, 0.0),
               (0.84 * s, 0.0, 0.0), (0.7 * s, -1.2, 0.0), (0.58 * s, -2.2, 0.0)]
        tubo_sup(m, G, catmull(pts, 18), [0.06] * 18, k=0.02)
    # grade: barras com remates de flor de lótus
    for x in np.linspace(-0.6, 0.6, 7):
        topo = 1.15 if abs(x) > 0.4 else 2.0
        m.cone(K, (x, -2.25, -0.04), (x, topo, -0.04), 0.045, 0.045, k=0.0)
        m.elipsoide(G, (x, topo + 0.06, -0.04), (0.06, 0.1, 0.06), k=0.02)
    # travessas acima da cabeça e na altura dos joelhos (o rosto fica livre)
    for y, meia in ((-1.25, 0.66), (1.62, 0.5)):
        m.caixa(K, (0, y, -0.04), (meia, 0.04, 0.035), arred=0.015, k=0.01)
    # pedestal escalonado de bronze onde o prisioneiro fica de pé
    m.caixa(B, (0, -2.02, 0.12), (0.36, 0.24, 0.34), k=0.0)
    m.caixa(B, (0, -2.14, -0.18), (0.34, 0.12, 0.1), k=0.0)
    m.caixa(G, (0, -1.77, 0.12), (0.38, 0.022, 0.36), k=0.0)
    for x in np.linspace(-0.27, 0.27, 7):
        m.caixa(B, (x, -2.0, -0.23), (0.012, 0.15, 0.02), op=SUBTRAIR)
    sulco(m, B, (-0.31, -2.14, -0.28), (0.31, -2.14, -0.28), (0, 0, -1), 0.02)
    # garra da Legião segurando o sarcófago (ligada à corrente)
    m.caixa(K, (0, 2.62, 0.05), (0.32, 0.14, 0.32), arred=0.05)
    for s in (-1, 1):
        garra = catmull([(0.22 * s, 2.6, 0.05), (0.62 * s, 2.45, 0.05), (0.72 * s, 1.95, 0.05), (0.6 * s, 1.55, 0.05)], 7)
        tubo_sup(m, K, garra, [0.1, 0.09, 0.08, 0.075, 0.07, 0.06, 0.045], k=0.03)
    m.toro(K, (0, 2.92, 0.05), 0.16, 0.06, rot=rot_euler(x=90))
    return peca(m, (-1.05, -2.6, -0.5), (1.05, 3.15, 0.8), 0.012, {B: 7000, G: 3500, Lp: 1500, K: 3000},
                angulo_duro={K: 40}, suavizar={B: 2, G: 1, Lp: 1})


def sarcofago_tampa():
    """Tampa em coordenadas da dobradiça: a tampa fechada ocupa x de 0 a 1.72."""
    m = Modelo(["ouro", "lapis", "bronze", "pele"])
    G, Lp, B, Pe = "ouro", "lapis", "bronze", "pele"
    m.entrar((0.86, 0, 0.0))
    # casca da tampa: metade da frente do contorno
    _contorno_sarcofago(m, B)
    m.caixa(B, (0, 0, 1.0), (2.0, 3.2, 1.05), op=SUBTRAIR, k=0.02)
    m.plano(B, (0, 0, 1), (0, 0, -0.02), k=0.02)
    # rosto dourado (máscara)
    m.elipsoide(G, (0, 1.78, -0.42), (0.36, 0.46, 0.25), k=0.06)
    m.elipsoide(G, (0, 1.6, -0.55), (0.2, 0.22, 0.14), k=0.08)
    m.cone(G, (0, 1.86, -0.62), (0, 1.66, -0.71), 0.04, 0.065, k=0.03)
    for s in (-1, 1):
        m.elipsoide(Lp, (0.13 * s, 1.9, -0.6), (0.09, 0.035, 0.03), rot=rot_euler(z=-6 * s), k=0.0)
        m.cone(Lp, (0.2 * s, 1.9, -0.58), (0.32 * s, 1.88, -0.5), 0.02, 0.012)
        m.elipsoide(G, (0.14 * s, 1.99, -0.6), (0.11, 0.02, 0.03), rot=rot_euler(z=-8 * s), k=0.01)
    m.elipsoide(G, (0, 1.53, -0.66), (0.1, 0.03, 0.04), k=0.02)
    m.cone(Lp, (0, 1.42, -0.62), (0, 1.12, -0.58), 0.06, 0.05, k=0.02)
    # nemes listrado
    m.elipsoide(Lp, (0, 2.05, -0.3), (0.5, 0.42, 0.32), k=0.05)
    for s in (-1, 1):
        m.caixa(Lp, (0.48 * s, 1.35, -0.38), (0.13, 0.42, 0.08), arred=0.05, k=0.08, rot=rot_euler(z=8 * s))
    for y in np.linspace(1.0, 2.4, 9):
        m.toro_eli(G, (0, y, -0.32), 0.52, 0.34, 0.022, k=0.0)
    m.caixa(G, (0, 1.78, -0.36), (0.6, 0.6, 0.4), op=INTERSECTAR, k=0.0)
    # colar largo (wesekh) e braços cruzados com cajado e mangual
    for i, r in enumerate((0.55, 0.65, 0.75)):
        m.toro_eli(G if i % 2 == 0 else Lp, (0, 1.02 - i * 0.08, -0.34), r, 0.3, 0.035, k=0.01)
    for s in (-1, 1):
        braco = [(0.62 * s, 0.9, -0.38), (0.5 * s, 0.25, -0.5), (-0.15 * s, 0.45, -0.62)]
        tubo_sup(m, Pe, braco, [0.13, 0.11, 0.09], k=0.04)
        m.elipsoide(Pe, (-0.2 * s, 0.47, -0.66), (0.1, 0.08, 0.06), k=0.03)
    m.cone(G, (-0.35, 0.2, -0.7), (0.3, 1.05, -0.7), 0.035, 0.035)
    m.tubo(G, [(0.3, 1.05, -0.7), (0.42, 1.18, -0.7), (0.48, 1.1, -0.7)], [0.035, 0.035, 0.03], k=0.02)
    m.cone(Lp, (0.35, 0.2, -0.72), (-0.32, 1.0, -0.72), 0.03, 0.03)
    for j in range(3):
        m.cone(G, (-0.32, 1.0, -0.72), (-0.4 + j * 0.06, 0.72, -0.74), 0.022, 0.018)
    # faixas de hieróglifos nas pernas
    for y in (-0.5, -1.0, -1.5):
        m.caixa(G, (0, y, -0.45), (0.7, 0.04, 0.3), op=UNIR, k=0.0)
    m.caixa(G, (0, -1.0, -0.2), (0.05, 0.95, 0.5), arred=0.01)
    m.caixa(G, (0, 0, -0.55), (1.2, 3.0, 0.53), op=INTERSECTAR)
    m.sair()
    return peca(m, (-0.2, -2.45, -0.95), (1.95, 2.6, 0.1), 0.011, {G: 6500, Lp: 2500, B: 3000, Pe: 1200},
                suavizar={G: 2, Lp: 1, B: 2, Pe: 2})


# -----------------------------------------------------------------------------
#  HUMANOIDES (Arenitas e a Dra. Lira Soren): anatomia adulta realista em
#  unidades de "cabeça" (u = altura / 8). Pés em y = 0, rosto para -Z.
#  Pose: de pé, segurando as barras da grade com as duas mãos.
# -----------------------------------------------------------------------------
def _cabeca(m, Pe, O, c, s, fem=False):
    """Cabeça realista com centro c e altura s (do queixo ao alto)."""
    c = np.array(c, float)

    def p(x, y, z):
        return c + np.array([x, y, z]) * s

    def r3(a, b, cc):
        return (a * s, b * s, cc * s)
    lado = (-1, 1)
    m.elipsoide(Pe, p(0, 0.07, 0.07), r3(0.36, 0.44, 0.46))
    m.elipsoide(Pe, p(0, -0.08, -0.13), r3(0.29 if not fem else 0.27, 0.37, 0.3), k=0.1 * s)
    m.elipsoide(Pe, p(0, 0.19, -0.2), r3(0.29, 0.17, 0.22), k=0.08 * s)
    for sx in lado:
        m.elipsoide(Pe, p(0.12 * sx, 0.085, -0.355), r3(0.1, 0.03 if fem else 0.036, 0.06), rot=rot_euler(z=-10 * sx), k=0.04 * s)
        m.elipsoide(Pe, p(0.115 * sx, 0.02, -0.375), r3(0.085, 0.05, 0.07), op=SUBTRAIR, k=0.03 * s)
        m.esfera(O, p(0.112 * sx, 0.016, -0.328), 0.05 * s)
        m.elipsoide(Pe, p(0.112 * sx, 0.04, -0.352), r3(0.066, 0.024, 0.042), rot=rot_euler(x=-12), k=0.012 * s)
        m.elipsoide(Pe, p(0.112 * sx, -0.012, -0.35), r3(0.06, 0.016, 0.038), rot=rot_euler(x=10), k=0.012 * s)
        m.elipsoide(Pe, p(0.2 * sx, -0.05, -0.27), r3(0.09, 0.06, 0.08), k=0.06 * s)
        m.cone(Pe, p(0.25 * sx, -0.08, -0.02), p(0.1 * sx, -0.35, -0.29), 0.07 * s, 0.055 * s, k=0.09 * s)
        m.elipsoide(Pe, p(0.36 * sx, -0.01, 0.04), r3(0.035, 0.11, 0.07), rot=rot_euler(y=-12 * sx), k=0.02 * s)
        m.elipsoide(Pe, p(0.385 * sx, 0.0, 0.03), r3(0.02, 0.07, 0.045), op=SUBTRAIR, k=0.01 * s)
        m.elipsoide(Pe, p(0.042 * sx, -0.158, -0.43), r3(0.034, 0.028, 0.034), k=0.02 * s)
        m.elipsoide(Pe, p(0.026 * sx, -0.18, -0.44), r3(0.014, 0.008, 0.016), op=SUBTRAIR, k=0.006 * s)
    m.cone(Pe, p(0, 0.03, -0.385), p(0, -0.135, -0.462), 0.028 * s, 0.042 * s, k=0.03 * s)
    m.esfera(Pe, p(0, -0.148, -0.462), 0.042 * s, k=0.025 * s)
    m.elipsoide(Pe, p(0, -0.243, -0.398), r3(0.082, 0.024, 0.034), k=0.02 * s)
    m.elipsoide(Pe, p(0, -0.283, -0.388), r3(0.072, 0.027 if fem else 0.022, 0.034), k=0.02 * s)
    m.elipsoide(Pe, p(0, -0.264, -0.423), r3(0.078, 0.005, 0.03), op=SUBTRAIR, k=0.004 * s)
    m.elipsoide(Pe, p(0, -0.205, -0.42), r3(0.012, 0.025, 0.01), op=SUBTRAIR, k=0.006 * s)
    m.elipsoide(Pe, p(0, -0.375, -0.32), r3(0.085 if fem else 0.1, 0.07, 0.08), k=0.06 * s)


def _mao_na_barra(m, Pe, pulso, barra_x, barra_z, y, r_barra, s, lado):
    """Mão fechada em volta de uma barra vertical (dedos dão a volta)."""
    pulso = np.array(pulso, float)
    cb = np.array([barra_x, y, barra_z])
    palma = cb + np.array([-0.06 * lado * s, -0.02 * s, 0.18 * s])
    m.cone(Pe, pulso, palma, 0.085 * s, 0.1 * s, k=0.05 * s)
    m.elipsoide(Pe, palma, (0.05 * s, 0.15 * s, 0.1 * s), rot=rot_euler(y=-25 * lado), k=0.04 * s)
    rd = 0.036 * s
    R = r_barra + rd * 0.9
    for i in range(4):
        yy = y + (0.09 - i * 0.06) * s
        pts = []
        for a in np.linspace(-0.45 * lado, (-0.45 - 3.2) * lado, 5):
            pts.append(np.array([barra_x + math.sin(a) * R, yy, barra_z + math.cos(a) * R]))
        tubo_sup(m, Pe, [palma + np.array([0.0, yy - y, 0.0]) * 0.6] + pts, [rd * 1.25, rd * 1.1, rd, rd, rd * 0.95, rd * 0.85], k=0.02 * s)
    pol = [palma + np.array([0.04 * lado * s, 0.12 * s, -0.02 * s]),
           cb + np.array([math.sin(1.4 * lado) * R, 0.16 * s, math.cos(1.4 * lado) * R]),
           cb + np.array([math.sin(0.6 * lado) * R, 0.12 * s, math.cos(0.6 * lado) * R])]
    tubo_sup(m, Pe, pol, [rd * 1.35, rd * 1.1, rd * 0.95], k=0.02 * s)


def humanoide(m, u, fem=False, campos=None, barras=None, esbelto=1.0, antes_bracos=None):
    """Corpo adulto completo. u = altura da cabeça (altura total ~ 8u).
    barras = [(x, z, raio_barra)] das duas barras que as mãos seguram."""
    Pe = campos["pele"]
    O = campos["olho"]
    lado = (-1, 1)
    ombro_x = (0.86 if fem else 0.98) * esbelto
    q_x = 0.85 if fem else 0.74
    reg = {}
    i0 = m.tamanho()
    # cabeça e pescoço
    _cabeca(m, Pe, O, (0, 7.5 * u, 0.0), u, fem)
    reg["cabeca"] = (i0, m.tamanho())
    i0 = m.tamanho()
    m.cone(Pe, (0, 6.5 * u, 0.04 * u), (0, 7.15 * u, 0.02 * u), (0.22 if fem else 0.26) * u, (0.2 if fem else 0.23) * u, k=0.1 * u)
    reg["pescoco"] = (i0, m.tamanho())
    i0 = m.tamanho()
    for sx in lado:
        m.cone(Pe, (0.24 * sx * u, 7.08 * u, 0.06 * u), (0.06 * sx * u, 6.55 * u, -0.3 * u), 0.065 * u, 0.06 * u, k=0.06 * u)
        m.cone(Pe, (0.14 * sx * u, 6.95 * u, 0.14 * u), (ombro_x * 0.88 * sx * u, 6.48 * u, 0.05 * u), 0.17 * u, 0.12 * u, k=0.15 * u)
        m.cone(Pe, (0.07 * sx * u, 6.55 * u, -0.36 * u), (ombro_x * 0.86 * sx * u, 6.6 * u, -0.1 * u), 0.05 * u, 0.045 * u, k=0.05 * u)
    # tronco
    m.elipsoide(Pe, (0, 5.85 * u, 0.02 * u), ((0.62 if fem else 0.74) * esbelto * u, 0.95 * u, (0.44 if fem else 0.5) * u), k=0.2 * u)
    for sx in lado:
        if fem:
            m.elipsoide(Pe, (0.3 * sx * u, 5.92 * u, -0.38 * u), (0.21 * u, 0.2 * u, 0.17 * u), k=0.12 * u)
        else:
            m.elipsoide(Pe, (0.33 * sx * u, 6.05 * u, -0.32 * u), (0.34 * u, 0.22 * u, 0.16 * u), rot=rot_euler(z=15 * sx), k=0.12 * u)
        m.elipsoide(Pe, (0.38 * sx * u, 6.05 * u, 0.36 * u), (0.3 * u, 0.36 * u, 0.12 * u), k=0.15 * u)
        m.elipsoide(Pe, (0.48 * sx * u, 5.05 * u, -0.05 * u), (0.16 * u, 0.45 * u, 0.3 * u), k=0.2 * u)
    m.elipsoide(Pe, (0, 5.0 * u, -0.08 * u), ((0.5 if fem else 0.55) * u, 0.62 * u, 0.36 * u), k=0.25 * u)
    if not fem:
        # reto abdominal em seis blocos, oblíquos e serrátil marcados
        for j, y in enumerate((5.5, 5.2, 4.9)):
            for sx in lado:
                m.elipsoide(Pe, (0.115 * sx * u, y * u, (-0.4 + j * 0.01) * u), (0.11 * u, 0.13 * u, 0.06 * u), rot=rot_euler(x=-4), k=0.025 * u)
        for sx in lado:
            m.elipsoide(Pe, (0.38 * sx * u, 5.0 * u, -0.25 * u), (0.12 * u, 0.42 * u, 0.12 * u), rot=rot_euler(z=-12 * sx), k=0.05 * u)
            for j in range(3):
                m.elipsoide(Pe, ((0.5 - j * 0.02) * sx * u, (5.75 - j * 0.17) * u, (-0.24 + j * 0.02) * u), (0.06 * u, 0.04 * u, 0.1 * u),
                            rot=rot_euler(z=-30 * sx), k=0.025 * u)
    m.elipsoide(Pe, (0, 4.72 * u, -0.38 * u), (0.03 * u, 0.04 * u, 0.04 * u), op=SUBTRAIR, k=0.02 * u)
    # quadril e glúteos
    m.elipsoide(Pe, (0, 4.25 * u, 0.0), (q_x * u, 0.48 * u, 0.42 * u), k=0.25 * u)
    for sx in lado:
        m.elipsoide(Pe, (0.3 * sx * u, 4.12 * u, 0.28 * u), (0.3 * u, 0.36 * u, 0.24 * u), k=0.15 * u)
    reg["tronco"] = (i0, m.tamanho())
    i0 = m.tamanho()
    # pernas
    for sx in lado:
        ql = np.array([0.4 * sx * u, 4.05 * u, 0.0])
        jo = np.array([0.36 * sx * u, 2.15 * u, -0.06 * u])
        tn = np.array([0.33 * sx * u, 0.36 * u, 0.04 * u])
        m.cone(Pe, ql, jo, 0.42 * u, 0.24 * u, k=0.15 * u)
        m.elipsoide(Pe, (0.45 * sx * u, 3.3 * u, -0.12 * u), (0.26 * u, 0.62 * u, 0.28 * u), k=0.2 * u)
        m.elipsoide(Pe, (0.28 * sx * u, 2.55 * u, -0.18 * u), (0.12 * u, 0.22 * u, 0.12 * u), k=0.1 * u)
        m.elipsoide(Pe, jo + np.array([0, 0, -0.16 * u]), (0.12 * u, 0.15 * u, 0.08 * u), k=0.06 * u)
        m.cone(Pe, jo, tn, 0.22 * u, 0.1 * u, k=0.1 * u)
        m.elipsoide(Pe, (0.37 * sx * u, 1.6 * u, 0.1 * u), (0.17 * u, 0.46 * u, 0.17 * u), k=0.14 * u)
        m.elipsoide(Pe, (0.3 * sx * u, 1.65 * u, 0.12 * u), (0.12 * u, 0.4 * u, 0.13 * u), k=0.12 * u)
        for d in (-1, 1):
            m.esfera(Pe, tn + np.array([0.07 * d * u, -0.02 * u, 0.0]), 0.06 * u, k=0.05 * u)
    reg["pernas"] = (i0, m.tamanho())
    i0 = m.tamanho()
    for sx in lado:
        m.esfera(Pe, (0.33 * sx * u, 0.13 * u, 0.15 * u), 0.12 * u, k=0.08 * u)
        m.elipsoide(Pe, (0.36 * sx * u, 0.1 * u, -0.22 * u), (0.15 * u, 0.09 * u, 0.4 * u), rot=rot_euler(y=-6 * sx), k=0.1 * u)
        for t in range(5):
            m.esfera(Pe, (((0.25 + t * 0.055) * sx) * u, 0.05 * u, (-0.6 + t * 0.045) * u), (0.055 - t * 0.006) * u, k=0.03 * u)
    reg["pes"] = (i0, m.tamanho())
    if antes_bracos is not None:
        antes_bracos(m)
    # braços: ombro -> cotovelo (para baixo e à frente) -> pulso na barra
    maos = []
    reg["braco"] = []
    reg["mao"] = []
    for i, sx in enumerate(lado):
        om = np.array([ombro_x * sx * u, 6.45 * u, 0.02 * u])
        bx, bz, rb = barras[i]
        i0 = m.tamanho()
        y_mao = 5.9 * u
        pulso = np.array([bx - 0.05 * sx * u, y_mao - 0.12 * u, bz + 0.48 * u])
        co = np.array([(ombro_x + 0.12) * sx * u, 4.95 * u, 0.12 * u])
        # deltoide: lágrima ao longo do braço (não uma bola no ombro)
        eixo_b = (co - om) / np.linalg.norm(co - om)
        m.elipsoide(Pe, om + eixo_b * 0.2 * u + np.array([0.05 * sx * u, 0.0, 0.0]), (0.2 * u, 0.38 * u, 0.23 * u),
                    rot=base_y(om - co), k=0.08 * u)
        m.cone(Pe, om, co, 0.2 * u, 0.14 * u, k=0.1 * u)
        mid = (om + co) * 0.5
        m.elipsoide(Pe, mid + np.array([0, 0, -0.08 * u]), (0.15 * u, 0.42 * u, 0.15 * u), rot=base_y(om - co), k=0.12 * u)
        m.elipsoide(Pe, mid + np.array([0.02 * sx * u, 0, 0.09 * u]), (0.14 * u, 0.4 * u, 0.13 * u), rot=base_y(om - co), k=0.12 * u)
        m.esfera(Pe, co, 0.14 * u, k=0.08 * u)
        m.cone(Pe, co, pulso, 0.16 * u, 0.09 * u, k=0.08 * u)
        m.elipsoide(Pe, co + (pulso - co) * 0.28, (0.15 * u, 0.32 * u, 0.13 * u), rot=base_y(pulso - co), k=0.12 * u)
        reg["braco"].append((i0, m.tamanho()))
        i0 = m.tamanho()
        _mao_na_barra(m, Pe, pulso, bx, bz, y_mao, rb, u, sx)
        reg["mao"].append((i0, m.tamanho()))
        maos.append((om, co, pulso))
    # anatomia marcada: fusões mais curtas no corpo (a cabeça já é fina)
    pi = m.campos.index(Pe)
    a0 = reg["pescoco"][0]
    for i in range(a0, m.tamanho()):
        pr = m.prims[i]
        if pr[2] == pi and pr[1] == UNIR:
            m.prims[i] = (pr[0], pr[1], pr[2], pr[3] * 0.6) + tuple(pr[4:])
    m.regioes = reg
    return maos


def vestir(m, pele, roupa, faixas, d, k_mult=1.0, filtro=None):
    """Roupa justa: cópia das primitivas da pele (nas faixas de índices),
    inflada d — acompanha a anatomia sem a pele atravessar o tecido."""
    pi = m.campos.index(pele)
    ri = m.campos.index(roupa)
    novos = []
    for (a, b) in faixas:
        for (tipo, op, campo, k, c, rot, par, rb) in m.prims[a:b]:
            if campo != pi or op != UNIR:
                continue
            if filtro is not None and not filtro(c):
                continue
            p2 = par.copy()
            if tipo == sdf.ELIPSOIDE:
                p2[:3] = p2[:3] + d
            elif tipo == sdf.ESFERA:
                p2[0] += d
            elif tipo == sdf.CONE_R:
                p2[6] += d
                p2[7] += d
            elif tipo == sdf.CAIXA:
                p2[:3] = p2[:3] + d
            else:
                continue
            novos.append((tipo, UNIR, ri, k * k_mult, c, rot, p2, rb + d))
    m.prims.extend(novos)


def _esconder_pele(m, roupa, pele, ini, enc):
    """Remove da pele o volume coberto pela roupa (menos triângulos ocultos)."""
    ci = m.campos.index(roupa)
    novos = []
    for (tipo, op, campo, k, c, rot, par, rb) in m.prims[ini:]:
        if campo != ci or op != UNIR:
            continue
        p2 = par.copy()
        if tipo == sdf.ELIPSOIDE:
            p2[:3] = np.maximum(p2[:3] - enc, 1e-3)
        elif tipo == sdf.CONE_R:
            p2[6] = max(p2[6] - enc, 1e-3)
            p2[7] = max(p2[7] - enc, 1e-3)
        else:
            continue
        novos.append((tipo, SUBTRAIR, m.campos.index(pele), 0.0, c, rot, p2, rb))
    m.prims.extend(novos)


def _colar(m, G, Pe, u, n_fios=4, y0=6.55, abertura=0.95):
    """Colar largo de contas (wesekh) assentado sobre o peito."""
    for j in range(n_fios):
        rr = 0.38 + j * 0.13
        pts = []
        for a in np.linspace(-abertura, abertura, 15):
            pts.append((math.sin(a) * rr * 1.25 * u, (y0 - rr * math.cos(a) * 0.55) * u, -1.5 * u))
        pp, nn = projetar(m, Pe, pts)
        tubo_sup(m, G, list(pp + nn * 0.02 * u), [0.045 * u] * len(pp), k=0.01 * u)
        for q, n_ in zip(pp[::2], nn[::2]):
            m.esfera(G, q + n_ * 0.04 * u, 0.05 * u, k=0.01 * u)


def _arenita_comum(fem):
    m = Modelo(["pele", "tecido", "ouro", "cabelo", "olho"])
    Pe, T, G, C, O = "pele", "tecido", "ouro", "cabelo", "olho"
    u = 2.45 / 8.0
    barras = [(-0.2, -0.34, 0.045), (0.2, -0.34, 0.045)]
    humanoide(m, u, fem=fem, campos={"pele": Pe, "olho": O}, barras=barras, esbelto=0.96,
              antes_bracos=lambda mm: _colar(mm, G, Pe, u))
    lado = (-1, 1)
    if fem:
        # vestido de linho justo (kalasiris): segue o corpo até sob o busto e cai
        # em coluna até os tornozelos, com pregas vincadas
        vestir(m, Pe, T, [m.regioes["tronco"]], 0.04 * u, k_mult=0.8, filtro=lambda c: c[1] < 6.1 * u)
        m.cone(T, (0, 4.5 * u, 0.0), (0, 0.55 * u, 0.06 * u), 0.8 * u, 0.62 * u, k=0.12 * u)
        m.plano(T, (0, 1, 0), (0, 5.95 * u, 0))
        for a in np.linspace(-150, 150, 21):
            r = math.radians(a)
            gravar_traco(m, T, [(math.sin(r) * 1.2 * u, y * u, -math.cos(r) * 1.2 * u) for y in np.linspace(4.2, 0.7, 7)], 0.022 * u)
        for sx in lado:
            m.cone(T, (0.3 * sx * u, 5.9 * u, -0.38 * u), (0.38 * sx * u, 6.6 * u, 0.0), 0.04 * u, 0.04 * u, k=0.02 * u)
        m.toro_eli(G, (0, 5.15 * u, -0.07 * u), 0.56 * u, 0.4 * u, 0.04 * u, k=0.01 * u)
        # peruca de tranças até os ombros e diadema
        m.elipsoide(C, (0, 7.6 * u, 0.1 * u), (0.42 * u, 0.5 * u, 0.5 * u), k=0.05 * u)
        m.caixa(C, (0, 7.2 * u, -0.6 * u), (0.6 * u, 0.6 * u, 0.36 * u), op=SUBTRAIR, k=0.15 * u)
        for i in range(22):
            a = math.radians(-120 + i * (240 / 21))
            topo = np.array([math.sin(a) * 0.4 * u, 7.5 * u, math.cos(a) * 0.42 * u + 0.08 * u])
            fim = topo + np.array([math.sin(a) * 0.12 * u, -1.15 * u, math.cos(a) * 0.05 * u])
            tr = catmull([topo, (topo + fim) * 0.5 + np.array([math.sin(a) * 0.06 * u, 0, 0]), fim], 6)
            tubo_sup(m, C, tr, [0.06 * u] * 5 + [0.045 * u], k=0.02 * u)
        m.toro_eli(G, (0, 7.7 * u, 0.04 * u), 0.4 * u, 0.46 * u, 0.03 * u, k=0.005 * u)
        m.elipsoide(G, (0, 7.88 * u, -0.43 * u), (0.07 * u, 0.09 * u, 0.03 * u), k=0.01 * u)
    else:
        # saiote plissado (shendyt), cinto e avental de ouro
        m.cone(T, (0, 4.85 * u, 0.0), (0, 3.15 * u, -0.04 * u), 0.62 * u, 0.86 * u, k=0.12 * u)
        m.plano(T, nz((0, -1, -0.25)), (0, 3.25 * u, -0.6 * u))
        for a in np.linspace(-80, 80, 15):
            r = math.radians(a)
            gravar_traco(m, T, [(math.sin(r) * (1.0 + 0.3 * t) * u, y * u, -math.cos(r) * (1.0 + 0.3 * t) * u)
                                for t, y in zip(np.linspace(0, 1, 6), np.linspace(4.7, 3.2, 6))], 0.024 * u)
        m.toro_eli(G, (0, 4.85 * u, 0.0), 0.62 * u, 0.44 * u, 0.05 * u, k=0.01 * u)
        m.caixa(G, (0, 4.25 * u, -0.6 * u), (0.16 * u, 0.55 * u, 0.03 * u), arred=0.02 * u, rot=rot_euler(x=8))
        # toucado listrado de linho com faixa de ouro e abas sobre o peito
        m.elipsoide(T, (0, 7.62 * u, 0.08 * u), (0.42 * u, 0.48 * u, 0.5 * u), k=0.04 * u)
        m.caixa(T, (0, 7.25 * u, -0.62 * u), (0.6 * u, 0.62 * u, 0.36 * u), op=SUBTRAIR, k=0.1 * u)
        for sx in lado:
            m.caixa(T, (0.4 * sx * u, 6.85 * u, -0.12 * u), (0.1 * u, 0.55 * u, 0.2 * u), arred=0.06 * u, k=0.1 * u,
                    rot=rot_euler(z=6 * sx))
        m.cone(T, (0, 7.4 * u, 0.45 * u), (0, 6.7 * u, 0.55 * u), 0.22 * u, 0.12 * u, k=0.08 * u)
        for y in np.linspace(6.5, 8.0, 10):
            m.toro_eli(T, (0, y * u, 0.0), 0.47 * u, 0.56 * u, 0.012 * u, op=SUBTRAIR, k=0.01 * u)
        m.toro_eli(G, (0, 7.72 * u, 0.04 * u), 0.41 * u, 0.48 * u, 0.035 * u, k=0.005 * u)
    # braceletes e tornozeleiras
    for sx in lado:
        m.toro(G, (0.98 * sx * u, 5.95 * u, -0.1 * u), 0.17 * u, 0.03 * u, rot=base_y((0.05 * sx, 1, -0.2)), k=0.01 * u)
        m.toro(G, (0.34 * sx * u, 0.42 * u, 0.04 * u), 0.13 * u, 0.025 * u, k=0.01 * u)
    alvos = {Pe: 9000, T: 2600, G: 2600, O: 200}
    if fem:
        alvos[C] = 2600
    return peca(m, (-0.55, -0.05, -0.6), (0.55, 2.5, 0.4), 0.0055, alvos, suavizar={Pe: 3, T: 2, G: 1, C: 2, O: 2})


def arenita():
    return _arenita_comum(False)


def arenita_f():
    return _arenita_comum(True)


def lira():
    """Dra. Lira Soren, cientista humana da TEG (1,72 m): macacão de voo,
    placas de proteção, cinto de ferramentas, botas e cabelo curto."""
    m = Modelo(["pele", "tecido", "metal", "cabelo", "olho", "luz"])
    Pe, T, M, C, O, L = "pele", "tecido", "metal", "cabelo", "olho", "luz"
    u = 1.72 / 7.6
    barras = [(-0.2, -0.34, 0.045), (0.2, -0.34, 0.045)]
    maos = humanoide(m, u, fem=True, campos={"pele": Pe, "olho": O}, barras=barras)
    lado = (-1, 1)
    reg = m.regioes
    # macacão de voo da TEG: cópia inflada do corpo (tronco, pernas, braços)
    vestir(m, Pe, T, [reg["tronco"], reg["pernas"]] + reg["braco"], 0.045 * u, k_mult=0.7)
    # costuras e painéis do macacão (sulcos) e reforços nos ombros
    for sx in lado:
        gravar_traco(m, T, [(0.42 * sx * u, y * u, -1.0 * u) for y in np.linspace(6.4, 4.4, 8)], 0.02 * u)
        gravar_traco(m, T, [(0.7 * sx * u, y * u, 0.0) for y in np.linspace(6.2, 4.4, 7)], 0.02 * u, campo_proj=T)
        gravar_traco(m, T, [(0.62 * sx * u, y * u, -0.5 * u) for y in np.linspace(3.7, 2.5, 5)], 0.018 * u)
    for sx in lado:
        # botas
        m.cone(M, (0.33 * sx * u, 1.15 * u, 0.04 * u), (0.33 * sx * u, 0.15 * u, 0.04 * u), 0.2 * u, 0.17 * u, k=0.02 * u)
        m.elipsoide(M, (0.36 * sx * u, 0.12 * u, -0.22 * u), (0.18 * u, 0.13 * u, 0.46 * u), k=0.03 * u)
        m.caixa(M, (0.35 * sx * u, 0.03 * u, -0.15 * u), (0.18 * u, 0.04 * u, 0.5 * u), arred=0.01 * u, k=0.01 * u)
        m.toro(M, (0.33 * sx * u, 1.1 * u, 0.04 * u), 0.2 * u, 0.03 * u)
        # joelheiras e caneleiras de placa
        facetado(m, M, (0.36 * sx * u, 2.15 * u, -0.28 * u), (0.16 * u, 0.22 * u, 0.08 * u), nu=8, nv=3)
        facetado(m, M, (0.35 * sx * u, 1.55 * u, -0.17 * u), (0.12 * u, 0.36 * u, 0.06 * u), nu=8, nv=3)
    for i, sx in enumerate(lado):
        om, co, pulso = maos[i]
        m.cilindro(M, co + (pulso - co) * 0.82, 0.07 * u, 0.15 * u, rot=base_y(pulso - co))
        # ombreiras de placas sobrepostas
        for j in range(3):
            facetado(m, M, om + np.array([(0.08 + j * 0.03) * sx * u, (0.08 - j * 0.14) * u, 0.0]),
                     (0.3 * u - j * 0.03 * u, 0.12 * u, 0.32 * u - j * 0.03 * u), nu=10, nv=3, rot=rot_euler(z=-(22 + j * 14) * sx))
    # placa peitoral com o emblema da Aliança e cinto de ferramentas
    facetado(m, M, (0, 6.15 * u, -0.3 * u), (0.56 * u, 0.42 * u, 0.3 * u), nu=12, nv=4, k=0.01 * u,
             cortes=[((0, -1, 0), (0, 5.7 * u, 0))])
    m.elipsoide(L, (0.25 * u, 6.2 * u, -0.56 * u), (0.07 * u, 0.07 * u, 0.02 * u))
    m.toro_eli(M, (0, 4.85 * u, 0.0), 0.67 * u, 0.46 * u, 0.06 * u, k=0.01 * u)
    for x in (-0.45, -0.15, 0.2, 0.5):
        m.caixa(M, (x * u, 4.75 * u, -0.48 * u + abs(x) * 0.2 * u), (0.09 * u, 0.14 * u, 0.06 * u), arred=0.02 * u)
    m.caixa(L, (0.2 * u, 4.78 * u, -0.55 * u), (0.04 * u, 0.04 * u, 0.01 * u))
    # zíper da gola e gola alta
    m.cone(T, (0, 6.5 * u, 0.04 * u), (0, 6.85 * u, 0.04 * u), 0.29 * u, 0.26 * u, k=0.06 * u)
    # cabelo curto repicado e fone com microfone
    m.elipsoide(C, (0, 7.62 * u, 0.1 * u), (0.39 * u, 0.44 * u, 0.48 * u), k=0.03 * u)
    m.caixa(C, (0, 7.2 * u, -0.62 * u), (0.6 * u, 0.55 * u, 0.36 * u), op=SUBTRAIR, k=0.12 * u)
    for i in range(9):
        a = math.radians(-40 + i * 10)
        m.cone(C, (math.sin(a) * 0.3 * u, 8.0 * u, -0.2 * u), (math.sin(a) * 0.34 * u, 7.72 * u, -0.38 * u), 0.08 * u, 0.02 * u, k=0.04 * u)
    for sx in lado:
        m.cone(C, (0.36 * sx * u, 7.6 * u, 0.05 * u), (0.38 * sx * u, 7.15 * u, -0.02 * u), 0.08 * u, 0.03 * u, k=0.04 * u)
    m.elipsoide(M, (0.38 * u, 7.48 * u, 0.03 * u), (0.05 * u, 0.12 * u, 0.1 * u), k=0.01 * u)
    m.tubo(M, [(0.4 * u, 7.42 * u, -0.02 * u), (0.32 * u, 7.25 * u, -0.3 * u), (0.12 * u, 7.24 * u, -0.42 * u)], [0.018 * u, 0.016 * u, 0.014 * u])
    m.esfera(L, (0.1 * u, 7.24 * u, -0.43 * u), 0.03 * u)
    return peca(m, (-0.45, -0.05, -0.5), (0.45, 1.85, 0.32), 0.0045,
                {Pe: 6500, T: 6000, M: 3500, C: 2200, O: 200, L: 80}, suavizar={Pe: 3, T: 2, M: 1, C: 2, O: 2})


# =============================================================================
#  MURAL ESTELAR — laje com o mapa do céu antigo: no centro, a espiral da
#  GALÁXIA X em relevo com incrustações acesas, constelações e anéis de
#  órbitas; em volta, faixas de glifos e figuras de Arenitas apontando.
#  Unidade: disco de raio ~2.4 numa laje de 6 x 6.4 (frente para -Z).
# =============================================================================
def mural_galaxia():
    m = Modelo(["pedra", "luz", "ouro"])
    Pd, L, G = "pedra", "luz", "ouro"
    rng = np.random.default_rng(1234)
    m.caixa(Pd, (0, 3.2, 0.25), (3.0, 3.2, 0.45), arred=0.08)
    m.caixa(Pd, (0, 6.55, 0.15), (3.25, 0.2, 0.6), arred=0.05, k=0.02)
    m.cone(Pd, (0, 6.7, 0.15), (0, 7.05, 0.15), 0.4, 0.15, k=0.02)
    # disco rebaixado e anéis de órbita em relevo
    cz = -0.2
    m.cilindro(Pd, (0, 3.4, cz), 0.25, 2.55, rot=rot_euler(x=90), op=SUBTRAIR, k=0.03)
    for i, rr in enumerate((2.45, 2.25, 1.6)):
        m.toro(G if i == 0 else Pd, (0, 3.4, -0.02), rr, 0.045 if i else 0.06, rot=rot_euler(x=90), k=0.01)
    # galáxia espiral: núcleo + quatro braços logarítmicos
    m.elipsoide(L, (0, 3.4, -0.02), (0.36, 0.36, 0.1))
    m.elipsoide(Pd, (0, 3.4, 0.0), (0.55, 0.55, 0.12), k=0.08)
    for braco in range(4):
        a0 = braco * math.pi / 2
        pts = []
        raios = []
        for t in np.linspace(0, 1, 26):
            th = a0 + t * 3.4
            rr = 0.35 * math.exp(t * 1.5)
            pts.append(np.array([math.cos(th) * rr, 3.4 + math.sin(th) * rr * 0.92, -0.03 - 0.04 * (1 - t)]))
            raios.append(0.1 * (1 - t) + 0.02)
        tubo_sup(m, Pd, pts, raios, k=0.03)
        tubo_sup(m, L, [p + np.array([0, 0, -0.045]) for p in pts], [r * 0.45 for r in raios], k=0.0)
        for j in range(10):
            t = rng.uniform(0.1, 1.0)
            th = a0 + t * 3.4 + rng.uniform(-0.25, 0.25)
            rr = 0.35 * math.exp(t * 1.5) * rng.uniform(0.85, 1.15)
            m.esfera(L, (math.cos(th) * rr, 3.4 + math.sin(th) * rr * 0.92, -0.04), rng.uniform(0.025, 0.05))
    # estrelas de referência e constelações ligadas por traços
    for j in range(5):
        a = rng.uniform(0, 2 * math.pi)
        r0 = rng.uniform(1.7, 2.15)
        prev = None
        for k_ in range(4):
            q = np.array([math.cos(a) * r0, 3.4 + math.sin(a) * r0, -0.05])
            m.esfera(G, q, 0.06, k=0.01)
            if prev is not None:
                m.cone(Pd, prev, q, 0.018, 0.018, k=0.005)
            prev = q
            a += rng.uniform(0.1, 0.22)
            r0 += rng.uniform(-0.12, 0.12)
    # trilha do portal: linha pontilhada de Arenária até a espiral (ouro)
    for t in np.linspace(0, 1, 9):
        q = np.array([-2.0 + t * 1.6, 1.4 + t * 1.6, -0.05])
        m.esfera(G, q, 0.045)
    m.esfera(L, (-2.05, 1.35, -0.05), 0.09)
    # faixas de glifos (cartuchos) nas laterais e embaixo
    for s in (-1, 1):
        for y in np.linspace(0.8, 5.8, 6):
            m.caixa(Pd, (2.72 * s, y, -0.2), (0.17, 0.32, 0.05), arred=0.08, op=SUBTRAIR, k=0.01)
            m.caixa(Pd, (2.72 * s, y, -0.17), (0.09, 0.22, 0.04), arred=0.04, k=0.01)
    for x in np.linspace(-2.0, 2.0, 7):
        m.caixa(Pd, (x, 0.42, -0.2), (0.24, 0.16, 0.05), arred=0.06, op=SUBTRAIR, k=0.01)
    mar.lascar(m, Pd, (0, 3.2, 0.25), 7, 0.08, 0.45, rng, k=0.02, y_min=-0.5, inclinar=30, tmax=5.0)
    m.caixa(Pd, (3.2, 6.6, 0.2), (0.8, 0.9, 0.9), rot=rot_euler(z=35), op=SUBTRAIR, k=0.08)
    rel = relevo_pedra(66, amp=0.015, freq=2.2, fenda=0.04, fenda_freq=0.8, crista=0.01)
    return peca(m, (-3.4, -0.05, -0.45), (3.4, 7.2, 0.8), 0.016, {Pd: 12000, L: 3000, G: 1500},
                extra={Pd: (rel, 0.2)}, suavizar={Pd: 1, L: 1, G: 1}, banda=2.0)


def elo():
    m = Modelo(["ferro"])
    m.toro_eli("ferro", (0, 0, 0), 0.16, 0.3, 0.055, rot=rot_euler(z=90))
    return peca(m, (-0.15, -0.45, -0.45), (0.15, 0.45, 0.45), 0.012, {"ferro": 300}, suavizar={"ferro": 2})


# =============================================================================
#  CENÁRIO — ruínas (arenito esculpido), rochas do cânion, escavação
# =============================================================================
def _fuste_papiro(m, campo, y0, y1, r):
    """Fuste em feixe de oito hastes de papiro com amarras."""
    for i in range(8):
        a = 2 * math.pi * i / 8
        c = np.array([math.cos(a), 0, math.sin(a)]) * r * 0.55
        m.cone(campo, c + np.array([0, y0, 0]), c * 0.92 + np.array([0, y1, 0]), r * 0.5, r * 0.44, k=0.04)
    m.cone(campo, (0, y0, 0), (0, y1, 0), r * 0.62, r * 0.55, k=0.05)


def coluna(quebrada=False):
    m = Modelo(["pedra"])
    Pd = "pedra"
    r = 1.0
    m.cilindro(Pd, (0, 0.2, 0), 0.2, 1.42, arred=0.06)
    m.cilindro(Pd, (0, 0.52, 0), 0.14, 1.22, arred=0.05, k=0.03)
    # bulbo da base do feixe
    m.elipsoide(Pd, (0, 1.05, 0), (1.05, 0.55, 1.05), k=0.2)
    _fuste_papiro(m, Pd, 0.8, 8.0, r)
    # amarras sob o capitel
    for i in range(4):
        m.toro(Pd, (0, 7.35 + i * 0.16, 0), r * 0.86, 0.075, k=0.03)
    # capitel de botão de papiro e ábaco
    m.cone(Pd, (0, 7.9, 0), (0, 8.75, 0), r * 0.9, r * 1.28, k=0.15)
    m.elipsoide(Pd, (0, 9.0, 0), (1.35, 0.42, 1.35), k=0.15)
    m.cone(Pd, (0, 9.1, 0), (0, 9.45, 0), 1.3, 0.92, k=0.08)
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        c = np.array([math.cos(a), 0, math.sin(a)])
        m.elipsoide(Pd, c * 1.02 + np.array([0, 8.9, 0]), (0.18, 0.5, 0.18), rot=base_y(c * 0.5 + np.array([0, 1, 0])), op=SUBTRAIR, k=0.04)
    m.caixa(Pd, (0, 9.72, 0), (1.05, 0.26, 1.05), arred=0.04, k=0.02)
    # faixa de glifos em relevo no fuste (cartuchos)
    for i in range(4):
        a = 2 * math.pi * i / 4 + 0.4
        c = np.array([math.cos(a), 0, math.sin(a)])
        m.caixa(Pd, c * 0.95 + np.array([0, 5.6, 0]), (0.22, 0.55, 0.08), arred=0.08,
                rot=np.stack([np.array([-math.sin(a), 0, math.cos(a)]), np.array([0, 1.0, 0]), c], axis=1), k=0.03)
    if quebrada:
        rng = np.random.default_rng(7)
        m.caixa(Pd, (0, 9.6, 0), (3, 3.2, 3), rot=rot_euler(z=14, x=-8), op=SUBTRAIR, k=0.05)
        mar.lascar(m, Pd, (0, 5.4, 0), 6, 0.15, 0.5, rng, k=0.03, y_min=0.2, inclinar=35, tmax=4.0)
        rel = relevo_pedra(11, amp=0.03, freq=1.6, fenda=0.06, fenda_freq=0.7, crista=0.03)
        topo = 7.2
    else:
        rel = relevo_pedra(12, amp=0.025, freq=1.6, fenda=0.05, fenda_freq=0.7, crista=0.02)
        topo = 10.1
    return peca(m, (-1.55, -0.05, -1.55), (1.55, topo, 1.55), 0.028, {Pd: 3800 if quebrada else 4600},
                extra={Pd: (rel, 0.3)}, suavizar={Pd: 1}, banda=2.0)


def bloco(i):
    m = Modelo(["pedra"])
    Pd = "pedra"
    rng = np.random.default_rng(40 + i)
    if i == 0:
        # bloco cúbico com cartucho em relevo e quina quebrada
        m.caixa(Pd, (0, 0, 0), (1.0, 0.8, 0.9), arred=0.06)
        m.caixa(Pd, (0, 0.05, -0.9), (0.4, 0.62, 0.05), arred=0.25, k=0.02)
        m.caixa(Pd, (0, 0.05, -0.93), (0.32, 0.54, 0.05), arred=0.2, op=SUBTRAIR, k=0.01)
        m.caixa(Pd, (1.1, 0.9, -0.9), (0.6, 0.5, 0.6), rot=rot_euler(y=35, z=25), op=SUBTRAIR, k=0.04)
        mar.lascar(m, Pd, (0, 0, 0), 5, 0.07, 0.35, rng, k=0.02, inclinar=25)
        bb = ((-1.1, -0.9, -1.05), (1.1, 0.9, 1.0))
    else:
        # verga longa caída, com friso de cornija e rachadura
        m.caixa(Pd, (0, 0, 0), (2.4, 0.42, 0.55), arred=0.05)
        m.caixa(Pd, (0, 0.42, -0.1), (2.4, 0.12, 0.62), arred=0.04, k=0.03)
        for x in np.linspace(-2.1, 2.1, 15):
            m.caixa(Pd, (x, 0.42, -0.72), (0.05, 0.1, 0.06), op=SUBTRAIR)
        m.caixa(Pd, (0.6, 0, 0), (0.04, 1.0, 1.0), rot=rot_euler(z=12, y=8), op=SUBTRAIR, k=0.02)
        m.caixa(Pd, (2.6, 0.2, 0), (0.6, 0.8, 0.9), rot=rot_euler(z=30, y=-20), op=SUBTRAIR, k=0.05)
        mar.lascar(m, Pd, (0, 0, 0), 6, 0.06, 0.3, rng, k=0.02, inclinar=25, tmax=3.0)
        bb = ((-2.5, -0.5, -0.8), (2.5, 0.62, 0.65))
    rel = relevo_pedra(20 + i, amp=0.02, freq=2.0, fenda=0.04, fenda_freq=1.0, crista=0.015)
    return peca(m, bb[0], bb[1], 0.016, {Pd: 2200}, extra={Pd: (rel, 0.25)}, suavizar={Pd: 1}, banda=2.0)


def cabeca_colossal():
    """Cabeça de faraó (nemes, uraeus, barba). Queixo em y ~ 1.2; topo ~ 10."""
    m = Modelo(["pedra"])
    Pd = "pedra"
    rng = np.random.default_rng(77)
    # nemes: volume do toucado
    m.elipsoide(Pd, (0, 6.6, 0.5), (3.0, 3.2, 3.0))
    m.elipsoide(Pd, (0, 8.2, 0.7), (2.6, 1.6, 2.6), k=0.6)
    for s in (-1, 1):
        # abas que descem sobre os ombros
        m.caixa(Pd, (2.6 * s, 3.4, -0.3), (0.75, 2.6, 0.9), arred=0.4, k=0.6, rot=rot_euler(z=8 * s, x=-4))
        m.caixa(Pd, (2.95 * s, 1.0, -0.3), (0.85, 0.6, 1.0), arred=0.35, k=0.5)
    m.elipsoide(Pd, (0, 1.8, 1.6), (3.6, 2.4, 2.6), k=0.8)
    # listras do nemes (sulcos)
    for y in np.linspace(2.0, 9.4, 17):
        m.toro_eli(Pd, (0, y, 0.6), 3.25 - max(0, y - 7.0) * 0.28, 3.2 - max(0, y - 7.0) * 0.25, 0.07, op=SUBTRAIR, k=0.04)
    # rosto (recortado na frente do nemes)
    m.caixa(Pd, (0, 5.0, -3.9), (2.2, 3.7, 1.4), arred=1.0, op=SUBTRAIR, k=0.3)
    m.elipsoide(Pd, (0, 5.0, -1.9), (2.0, 2.9, 1.7), k=0.4)
    m.elipsoide(Pd, (0, 3.3, -2.1), (1.45, 1.4, 1.4), k=0.5)
    m.elipsoide(Pd, (0, 2.6, -2.55), (0.9, 0.7, 0.8), k=0.4)
    # testa com faixa e uraeus
    m.caixa(Pd, (0, 7.25, -2.4), (2.25, 0.18, 0.5), arred=0.12, k=0.2, rot=rot_euler(x=-12))
    naja = catmull([(0, 7.0, -2.95), (0, 7.5, -3.35), (0, 8.1, -3.3), (0, 8.35, -3.1)], 7)
    tubo_sup(m, Pd, naja, [0.2, 0.22, 0.24, 0.26, 0.28, 0.25, 0.18], k=0.1)
    m.elipsoide(Pd, (0, 8.05, -3.25), (0.5, 0.42, 0.16), k=0.15)
    # sobrancelhas, olhos amendoados com traço de kohl, nariz quebrado, lábios
    for s in (-1, 1):
        m.elipsoide(Pd, (0.82 * s, 6.25, -3.2), (0.7, 0.13, 0.3), rot=rot_euler(z=-6 * s), k=0.15)
        m.elipsoide(Pd, (0.8 * s, 5.65, -3.42), (0.55, 0.26, 0.3), op=SUBTRAIR, k=0.12)
        m.elipsoide(Pd, (0.8 * s, 5.62, -3.25), (0.42, 0.17, 0.25), k=0.06)
        m.cone(Pd, (1.25 * s, 5.68, -3.25), (1.85 * s, 5.78, -2.95), 0.07, 0.05, k=0.05)
        m.elipsoide(Pd, (1.75 * s, 4.6, -2.55), (0.4, 0.8, 0.6), k=0.5)
        m.elipsoide(Pd, (2.35 * s, 5.4, -1.4), (0.3, 0.8, 0.5), k=0.3)
    m.cone(Pd, (0, 5.9, -3.35), (0, 4.65, -3.75), 0.28, 0.42, k=0.3)
    m.caixa(Pd, (0.1, 4.75, -3.95), (0.6, 0.35, 0.3), rot=rot_euler(z=20, x=-25), op=SUBTRAIR, k=0.08)
    m.elipsoide(Pd, (0, 4.05, -3.38), (0.62, 0.14, 0.22), k=0.12)
    m.elipsoide(Pd, (0, 3.82, -3.34), (0.55, 0.13, 0.2), k=0.12)
    m.elipsoide(Pd, (0, 3.94, -3.52), (0.55, 0.025, 0.08), op=SUBTRAIR, k=0.02)
    # barba postiça trançada
    barba = [(0, 3.0, -2.95), (0, 2.1, -3.05), (0, 1.1, -2.85)]
    tubo_sup(m, Pd, barba, [0.42, 0.38, 0.32], k=0.2)
    for y in np.linspace(1.3, 2.8, 6):
        m.toro(Pd, (0, y, -2.98 + (2.8 - y) * 0.05), 0.4, 0.045, rot=rot_euler(x=-6), op=SUBTRAIR, k=0.02)
    # erosão: rachaduras grandes e uma lasca na orelha do nemes
    m.caixa(Pd, (-2.6, 8.6, -0.6), (1.2, 0.9, 1.4), rot=rot_euler(z=-30, y=20), op=SUBTRAIR, k=0.2)
    mar.lascar(m, Pd, (0, 6.0, 0), 7, 0.15, 0.9, rng, k=0.05, y_min=-0.2, inclinar=25, tmax=6.0)
    rel = mar.relevo_rocha(amp=0.06, freq=0.8, oit=3, sem=33, torcer=0.5, crista=0.03, crista_freq=1.0,
                           fenda=0.12, fenda_larg=0.04, fenda_freq=0.35, fenda_esticar=2.0, fenda_sumir=0.25,
                           estr=0.04, estr_freq=1.4, estr_ondular=0.3)
    return peca(m, (-4.2, 0.0, -4.4), (4.2, 10.3, 4.0), 0.05, {Pd: 26000}, extra={Pd: (rel, 0.5)},
                suavizar={Pd: 1}, banda=2.0, eps_normal=0.06)


def portal():
    """Pórtico (pilono) de templo: duas torres em talude, verga com disco
    solar alado. Abertura x de -1.8 a 1.8, altura 3.8. Total 10 x 5.5."""
    m = Modelo(["pedra"])
    Pd = "pedra"
    rng = np.random.default_rng(88)
    for s in (-1, 1):
        xc = 3.45 * s
        m.caixa(Pd, (xc, 2.75, 0), (1.7, 2.8, 1.0), op=TEMP_INICIO)
        for n, pt in [((0.22 * s, 0.08, 0), (xc + 1.62 * s, 0, 0)), ((-0.22 * s, 0.08, 0), (xc - 1.62 * s, 0, 0)),
                      ((0, 0.08, 1), (xc, 0, 0.95)), ((0, 0.08, -1), (xc, 0, -0.95))]:
            m.plano(Pd, nz(n), pt, k=0.03, op=TEMP_INTERSECTAR)
        m.gravar(Pd, 0.0)
        # toro nas quinas e cornija de gola
        for dx in (-1, 1):
            for dz in (-1, 1):
                m.cone(Pd, (xc + dx * 1.58, 0.1, dz * 0.93), (xc + dx * 1.2, 5.0, dz * 0.62), 0.07, 0.07, k=0.02)
        m.caixa(Pd, (xc, 5.15, 0), (1.32, 0.12, 0.72), arred=0.03, k=0.02)
        m.cone(Pd, (xc, 5.25, 0), (xc, 5.55, 0), 1.2, 1.4, k=0.02)
        m.caixa(Pd, (xc, 5.55, 0), (1.45, 0.06, 0.85), op=INTERSECTAR if False else UNIR, k=0.02)
        # nichos dos mastros
        for dx in (-0.55, 0.55):
            m.caixa(Pd, (xc + dx, 2.6, -0.95), (0.12, 2.3, 0.12), op=SUBTRAIR, k=0.02)
        # painel rebaixado grande
        m.caixa(Pd, (xc, 2.7, -0.98), (0.9, 1.4, 0.06), arred=0.03, op=SUBTRAIR, k=0.02)
    # verga e disco solar alado
    m.caixa(Pd, (0, 4.25, 0), (1.95, 0.45, 0.62), arred=0.03, k=0.02)
    m.caixa(Pd, (0, 4.78, 0), (2.05, 0.1, 0.7), arred=0.02, k=0.02)
    m.cilindro(Pd, (0, 4.25, -0.64), 0.05, 0.26, arred=0.02, rot=rot_euler(x=90), k=0.01)
    for s in (-1, 1):
        for j in range(5):
            y = 4.38 - j * 0.07
            m.caixa(Pd, (0.95 * s, y, -0.64), (0.62 - j * 0.08, 0.025, 0.035), arred=0.01,
                    rot=rot_euler(z=-6 * s * (j - 1)), k=0.005)
    # ombreiras da porta
    for s in (-1, 1):
        m.caixa(Pd, (1.85 * s, 1.95, 0), (0.12, 1.95, 0.7), arred=0.02, k=0.02)
    # torre esquerda com o topo desmoronado
    m.caixa(Pd, (-4.3, 5.6, -0.2), (1.4, 0.9, 1.4), rot=rot_euler(z=-24, y=10), op=SUBTRAIR, k=0.1)
    mar.lascar(m, Pd, (-3.4, 4.5, 0), 6, 0.1, 0.4, rng, k=0.02, y_min=0.0, inclinar=30, tmax=3.0)
    mar.lascar(m, Pd, (3.4, 3.0, 0), 5, 0.08, 0.35, rng, k=0.02, y_min=-0.3, inclinar=30, tmax=3.0)
    rel = relevo_pedra(55, amp=0.018, freq=2.0, fenda=0.05, fenda_freq=0.8, estr=0.012, estr_freq=4.0, crista=0.01)
    return peca(m, (-5.4, -0.05, -1.2), (5.4, 5.75, 1.2), 0.022, {Pd: 14000}, extra={Pd: (rel, 0.25)},
                suavizar={Pd: 1}, banda=2.0)


def rocha_arenito(i):
    """Formações de arenito estratificado (unidade ~1, base em y = 0)."""
    m = Modelo(["rocha"])
    R = "rocha"
    rng = np.random.default_rng(300 + i)
    if i == 0:
        # mesa: topo plano, paredes íngremes em degraus
        m.elipsoide(R, (0, 0.45, 0), (1.0, 0.75, 0.82))
        m.elipsoide(R, (0.35, 0.3, 0.3), (0.7, 0.55, 0.6), k=0.2)
        m.plano(R, (0, 1, 0), (0, 0.95, 0), k=0.04)
        m.ruido(R, (0, 0, 0), 0.08, 1.4, oitavas=3, semente=41, cristas=0.4, raio_bbox=3)
        mar.lascar(m, R, (0, 0.5, 0), 5, 0.08, 0.35, rng, k=0.02, y_min=-0.2, inclinar=15)
        rel = mar.relevo_rocha(amp=0.025, freq=2.0, oit=3, sem=42, torcer=0.4, crista=0.02, fenda=0.07, fenda_larg=0.025,
                               fenda_freq=1.2, fenda_esticar=3.0, fenda_sumir=0.1, estr=0.045, estr_freq=9.0,
                               estr_ondular=0.2, estr_junta=0.2, erosao_base=0.08, base_y=0.0)
        bb = ((-1.2, -0.05, -1.05), (1.2, 1.05, 1.05))
    elif i == 1:
        # chaminé de fada: coluna erodida com rocha-chapéu
        m.cone(R, (0, 0.0, 0), (0, 1.5, 0), 0.5, 0.26, k=0.0)
        m.elipsoide(R, (0, 0.2, 0), (0.68, 0.32, 0.62), k=0.3)
        m.elipsoide(R, (0.06, 1.62, 0.0), (0.5, 0.2, 0.45), k=0.08)
        m.ruido(R, (0, 0, 0), 0.06, 1.8, oitavas=3, semente=45, cristas=0.3, raio_bbox=3)
        rel = mar.relevo_rocha(amp=0.02, freq=2.4, oit=3, sem=46, torcer=0.4, crista=0.015, fenda=0.05, fenda_larg=0.02,
                               fenda_freq=1.5, fenda_esticar=3.0, fenda_sumir=0.15, estr=0.035, estr_freq=12.0,
                               estr_ondular=0.15, estr_junta=0.2)
        bb = ((-0.85, -0.05, -0.8), (0.85, 1.9, 0.8))
    else:
        # bloco erodido com alcovas (paredão do cânion)
        m.caixa(R, (0, 0.5, 0), (1.0, 0.52, 0.7), arred=0.25)
        m.elipsoide(R, (-0.4, 0.75, 0.1), (0.6, 0.45, 0.55), k=0.3)
        for k_ in range(3):
            c = np.array([rng.uniform(-0.7, 0.7), rng.uniform(0.25, 0.75), -0.72])
            m.elipsoide(R, c, (0.28, 0.2, 0.25), op=SUBTRAIR, k=0.08)
        m.ruido(R, (0, 0, 0), 0.07, 1.6, oitavas=3, semente=48, cristas=0.4, raio_bbox=3)
        mar.lascar(m, R, (0, 0.5, 0), 5, 0.07, 0.3, rng, k=0.02, y_min=-0.2, inclinar=15)
        rel = mar.relevo_rocha(amp=0.025, freq=2.2, oit=3, sem=49, torcer=0.5, crista=0.02, fenda=0.06, fenda_larg=0.025,
                               fenda_freq=1.3, fenda_esticar=2.5, fenda_sumir=0.15, estr=0.05, estr_freq=10.0,
                               estr_ix=0.05, estr_ondular=0.2, estr_junta=0.25, poro=0.03, poro_freq=6.0)
        bb = ((-1.25, -0.05, -0.95), (1.25, 1.25, 0.95))
    m.plano(R, (0, -1, 0), (0, 0.0, 0), k=0.03, op=INTERSECTAR)
    return peca(m, bb[0], bb[1], 0.011, {R: 4800}, extra={R: (rel, 0.3)}, suavizar={R: 1}, banda=3.0, eps_normal=0.02)


def _trelica(m, campo, a, b, larg, esp, n, rot_extra=None):
    """Treliça quadrada de a até b (quatro banzos + diagonais)."""
    a = np.array(a, float)
    b = np.array(b, float)
    d = nz(b - a)
    u = tangente(d)
    v = np.cross(d, u)
    cantos = [(u + v), (u - v), (-u - v), (-u + v)]
    for c in cantos:
        m.cone(campo, a + c * larg, b + c * larg, esp, esp)
    L = np.linalg.norm(b - a)
    for i in range(n):
        t0 = i / n
        t1 = (i + 1) / n
        p0 = a + (b - a) * t0
        p1 = a + (b - a) * t1
        for j in range(4):
            c0 = cantos[j] * larg
            c1 = cantos[(j + 1) % 4] * larg
            if i % 2 == 0:
                m.cone(campo, p0 + c0, p1 + c1, esp * 0.7, esp * 0.7)
            else:
                m.cone(campo, p0 + c1, p1 + c0, esp * 0.7, esp * 0.7)
            m.cone(campo, p1 + c0, p1 + c1, esp * 0.6, esp * 0.6)


def guindaste():
    """Guindaste de escavação da Legião (base em y = 0, altura ~9)."""
    m = Modelo(["metal", "escuro", "faixa", "luz"])
    M, K, F, L = "metal", "escuro", "faixa", "luz"
    m.caixa(K, (0, 0.25, 0), (1.3, 0.25, 1.3), arred=0.05)
    for s in (-1, 1):
        m.caixa(K, (1.1 * s, 0.35, 0), (0.25, 0.35, 1.6), arred=0.08)
    _trelica(m, M, (0, 0.5, 0), (0, 7.5, 0), 0.42, 0.06, 9)
    m.caixa(K, (0, 7.75, 0.2), (0.7, 0.3, 0.9), arred=0.05)
    m.caixa(M, (0.0, 8.2, -0.5), (0.45, 0.35, 0.4), arred=0.05)
    m.caixa(L, (0.0, 8.25, -0.91), (0.35, 0.12, 0.02))
    _trelica(m, M, (0, 8.0, -0.4), (0, 8.4, -7.5), 0.3, 0.05, 10)
    _trelica(m, M, (0, 8.0, 0.6), (0, 8.0, 3.2), 0.3, 0.05, 3)
    m.caixa(K, (0, 7.6, 3.3), (0.6, 0.6, 0.45), arred=0.05)
    for z in (3.0, 3.6):
        m.caixa(F, (0, 7.6, z), (0.62, 0.62, 0.06))
    m.cone(K, (0, 8.4, 0.2), (0, 9.4, 0.2), 0.06, 0.04)
    m.cone(K, (0, 9.4, 0.2), (0, 8.5, -7.4), 0.03, 0.03)
    m.cone(K, (0, 9.4, 0.2), (0, 7.9, 3.2), 0.03, 0.03)
    m.esfera(L, (0, 9.5, 0.2), 0.12)
    # cabo e gancho
    m.cone(K, (0, 8.3, -7.3), (0, 3.2, -7.3), 0.025, 0.025)
    m.caixa(K, (0, 3.1, -7.3), (0.25, 0.18, 0.12), arred=0.04)
    gancho = catmull([(0, 2.95, -7.3), (0, 2.5, -7.3), (0.0, 2.25, -7.15), (0, 2.3, -6.95), (0, 2.5, -6.95)], 7)
    tubo_sup(m, K, gancho, [0.07, 0.07, 0.065, 0.06, 0.05, 0.04, 0.03], k=0.02)
    for y in (1.5, 3.5, 5.5):
        m.caixa(F, (0, y, 0), (0.5, 0.06, 0.5))
    return peca(m, (-1.7, -0.05, -8.0), (1.7, 9.7, 4.0), 0.026, {M: 7000, K: 2600, F: 300, L: 120},
                angulo_duro={M: 40, K: 40, F: 30, L: 30}, suavizar={M: 0, K: 0, F: 0, L: 0})


def perfuratriz():
    """Torre de perfuração da Legião (base em y = 0, altura ~7)."""
    m = Modelo(["metal", "escuro", "faixa", "luz"])
    M, K, F, L = "metal", "escuro", "faixa", "luz"
    m.caixa(K, (0, 0.2, 0), (2.1, 0.2, 1.6), arred=0.05)
    # torre piramidal de treliça
    cantos = [(1.5, 1.2), (-1.5, 1.2), (-1.5, -1.2), (1.5, -1.2)]
    for cx, cz in cantos:
        m.cone(M, (cx, 0.4, cz), (cx * 0.2, 6.6, cz * 0.2), 0.08, 0.06)
    for i in range(5):
        y0 = 0.4 + i * 1.24
        y1 = y0 + 1.24
        f0 = 1 - (y0 - 0.4) / 6.2 * 0.8
        f1 = 1 - (y1 - 0.4) / 6.2 * 0.8
        for j in range(4):
            a = np.array([cantos[j][0] * f0, y0, cantos[j][1] * f0])
            b = np.array([cantos[(j + 1) % 4][0] * f1, y1, cantos[(j + 1) % 4][1] * f1])
            c = np.array([cantos[(j + 1) % 4][0] * f1, y1, cantos[(j + 1) % 4][1] * f1])
            d_ = np.array([cantos[j][0] * f1, y1, cantos[j][1] * f1])
            m.cone(M, a, b, 0.045, 0.045)
            m.cone(M, d_, c, 0.05, 0.05)
    m.caixa(K, (0, 6.7, 0), (0.45, 0.2, 0.45), arred=0.04)
    m.esfera(L, (0, 7.0, 0), 0.12)
    # broca em espiral
    m.cone(K, (0, 6.5, 0), (0, 0.0, 0), 0.22, 0.22)
    for i in range(40):
        t = i / 39
        a = t * 10 * math.pi
        y = 0.1 + t * 3.0
        c = np.array([math.cos(a) * 0.32, y, math.sin(a) * 0.32])
        m.esfera(M, c, 0.08, k=0.05)
    # casa de máquinas com fornalha acesa
    m.caixa(K, (1.6, 1.1, 1.2), (0.8, 0.7, 0.55), arred=0.06)
    m.caixa(F, (1.6, 1.1, 0.64), (0.82, 0.12, 0.03))
    m.caixa(L, (1.6, 0.8, 0.64), (0.3, 0.18, 0.03))
    m.cone(K, (2.1, 1.7, 1.3), (2.1, 2.9, 1.3), 0.12, 0.1)
    m.cone(K, (1.0, 1.5, 1.2), (0.3, 4.5, 0.2), 0.08, 0.08)
    return peca(m, (-2.3, -0.05, -1.8), (2.6, 7.3, 1.9), 0.022, {M: 5000, K: 2400, F: 200, L: 150},
                angulo_duro={M: 40, K: 40, F: 30, L: 30}, suavizar={M: 1, K: 0, F: 0, L: 0})


# =============================================================================
#  Lista de peças
# =============================================================================
# =============================================================================
#  GLIFOS — hieróglifos gravados em V, em faixas com molduras, sobre qualquer
#  superfície (bronze, arenito). Cada célula sorteia um signo.
# =============================================================================
_GLIFOS = [
    [((0, -0.42), (0, 0.42)), ((-0.2, 0.42), (0.2, 0.42))],
    [((0, -0.45), (0, 0.08)), ((-0.25, 0.08), (0.25, 0.08)), ((0, 0.08), (-0.16, 0.27)), ((-0.16, 0.27), (0, 0.45)),
     ((0, 0.45), (0.16, 0.27)), ((0.16, 0.27), (0, 0.08))],
    [((-0.42, 0), (0, 0.17)), ((0, 0.17), (0.42, 0)), ((0.42, 0), (0, -0.13)), ((0, -0.13), (-0.42, 0)),
     ((0, 0.06), (0, -0.04)), ((-0.08, -0.12), (-0.2, -0.42)), ((0.1, -0.12), (0.3, -0.3))],
    [((-0.42, -0.1), (-0.21, 0.12)), ((-0.21, 0.12), (0, -0.1)), ((0, -0.1), (0.21, 0.12)), ((0.21, 0.12), (0.42, -0.1))],
    [((0, 0.36), (0.36, 0)), ((0.36, 0), (0, -0.36)), ((0, -0.36), (-0.36, 0)), ((-0.36, 0), (0, 0.36)), ((0, 0.05), (0, -0.05))],
    [((-0.3, -0.42), (-0.08, 0.1)), ((-0.08, 0.1), (0.32, 0.2)), ((0.32, 0.2), (0.1, -0.12)), ((-0.08, 0.1), (-0.24, 0.38)),
     ((0.1, -0.12), (0.05, -0.42))],
    [((-0.36, -0.36), (0, 0.38)), ((0, 0.38), (0.36, -0.36)), ((0.36, -0.36), (-0.36, -0.36))],
    [((0, -0.42), (0, 0.42)), ((-0.3, -0.22), (0.3, 0.22)), ((-0.3, 0.22), (0.3, -0.22))],
    [((-0.4, 0.3), (0.4, 0.3)), ((-0.4, -0.3), (0.4, -0.3)), ((-0.2, 0.3), (-0.2, -0.3)), ((0.2, 0.3), (0.2, -0.3))],
    [((-0.1, -0.42), (-0.1, 0.3)), ((-0.1, 0.3), (0.3, 0.3)), ((0.3, 0.3), (0.3, 0.0)), ((0.3, 0.0), (-0.1, 0.0))],
]


def glifos(m, campo, origem, eu, ev, cel, n_col, n_lin, rng, larg, campo_proj=None, op=SUBTRAIR, molduras=True, desloc=0.0):
    """Faixa de n_col x n_lin hieróglifos (células de lado 'cel') no plano
    (origem, eu, ev), projetados na superfície e gravados em V."""
    origem = np.array(origem, float)
    eu = nz(eu)
    ev = nz(ev)
    segs = []
    for i in range(n_col):
        for j in range(n_lin):
            g = _GLIFOS[int(rng.integers(len(_GLIFOS)))]
            sx = -1.0 if rng.random() < 0.35 else 1.0
            c = origem + eu * (i + 0.5) * cel + ev * (j + 0.5) * cel
            for (a, b) in g:
                segs.append((c + (eu * a[0] * sx + ev * a[1]) * cel * 0.78, c + (eu * b[0] * sx + ev * b[1]) * cel * 0.78))
    if molduras:
        for i in range(n_col + 1):
            for j in range(n_lin):
                a = origem + eu * i * cel + ev * j * cel
                segs.append((a, a + ev * cel))
        for j in (0, n_lin):
            for i in range(n_col):
                a = origem + ev * j * cel + eu * i * cel
                segs.append((a, a + eu * cel))
    pts = np.array([p for s_ in segs for p in s_])
    pp, nn = projetar(m, campo_proj or campo, pts)
    pp = pp + nn * desloc
    for i in range(len(segs)):
        a, b = pp[2 * i], pp[2 * i + 1]
        L = np.linalg.norm(b - a)
        if L > cel * 1.6 or L < 1e-5:
            continue
        sulco(m, campo, a, b, nn[2 * i] + nn[2 * i + 1], larg, op=op)


def sol_alado(m, G, p, n, r, raios=14):
    """Disco solar de ouro com raios em lâmina (moldura de engaste)."""
    Rb = base_y(n)
    m.cilindro(G, p, r * 0.16, r, rot=Rb)
    m.cilindro(G, p + n * r * 0.1, r * 0.2, r * 0.78, rot=Rb, op=SUBTRAIR)
    for i in range(raios):
        a = i * 2 * math.pi / raios
        q = Rb @ np.array([math.cos(a), 0, math.sin(a)])
        m.lamina(G, p + q * r * 0.95, p + q * r * (1.45 if i % 2 == 0 else 1.25), r * 0.13, r * 0.05, n)


# =============================================================================
#  KHEPRAX, O ESCARAVELHO-REI — colosso de bronze e ouro (~17 m).
#  Peças: corpo (pronoto, cabeça, coroa de chifres, ventre), élitro e asa
#  (direitos; o esquerdo é espelho), fêmur e tíbia de cada pata (0 frente,
#  1 meio, 2 trás). Cada peça sai nas coordenadas do SEU pivô; as posições
#  dos pivôs no corpo estão em KH_PIVOS (copiadas em modelos_arenaria.gd).
# =============================================================================
KH_PIVOS = {
    "elitro": (0.25, 1.9, -1.5),
    "asa": (1.6, 1.0, -0.9),
    "coxa0": (2.5, -0.9, -4.3), "coxa1": (2.9, -1.1, -1.2), "coxa2": (2.9, -1.1, 2.0),
    "joelho0": (5.4, 0.5, -6.0), "joelho1": (6.1, 0.6, -1.0), "joelho2": (5.9, 0.4, 3.9),
    "pe0": (6.4, -4.6, -7.6), "pe1": (7.6, -4.6, -0.4), "pe2": (7.0, -4.6, 6.2),
}


def kheprax_corpo():
    m = Modelo(["bronze", "ouro", "escuro", "lapis", "olho"])
    B, G, K, L, O = "bronze", "ouro", "escuro", "lapis", "olho"
    rng = np.random.default_rng(31)
    lado = (-1, 1)
    # ventre: seis placas lapidadas em degrau (abdômen sob os élitros)
    for i in range(6):
        z = -0.6 + i * 1.3
        facetado(m, K, (0, -0.8 + 0.1 * i, z), (3.5 - abs(i - 2) * 0.3, 1.4, 0.85), nu=14, nv=4)
    facetado(m, K, (0, 0.3, -1.6), (2.6, 1.7, 1.8), nu=12, nv=4)
    # pronoto: escudo lapidado, cortado reto atrás e embaixo
    facetado(m, B, (0, 0.9, -3.7), (4.4, 2.3, 2.7), nu=18, nv=6, inflar=1.05,
             cortes=[((0, -1, 0), (0, -0.9, 0)), ((0, 0, 1), (0, 0, -1.25))])
    # degrau de reforço na borda do pronoto e friso de ouro
    gravar_traco(m, G, [(x, 5.0, -1.3) for x in np.linspace(-4.3, 4.3, 22)], 0.16, op=UNIR, campo_proj=B)
    for sx in lado:
        gravar_traco(m, G, [(sx * 6.0, -0.4 + 0.2 * t, z) for t, z in zip(range(10), np.linspace(-1.4, -6.0, 10))], 0.14,
                     op=UNIR, campo_proj=B)
    # sulcos radiais do pronoto e faixas de hieróglifos
    for a in np.linspace(-60, 60, 7):
        r = math.radians(a)
        gravar_traco(m, B, [(math.sin(r) * d, 5.0, -3.4 - math.cos(r) * d) for d in np.linspace(1.4, 3.4, 6)], 0.07)
    glifos(m, B, (-3.3, 5.0, -3.0), (1, 0, 0), (0, 0, 1), 0.6, 11, 2, rng, 0.055)
    for sx in lado:
        glifos(m, B, (sx * 2.2, 5.0, -6.1), (sx, 0, 0), (0, 0, 1), 0.5, 3, 4, rng, 0.05)
    # núcleo: o SOL do faraó engastado na frente do pronoto (a gema é um nó)
    p, n = projetar(m, B, [(0, 2.2, -7.5)])
    KH_PIVOS["nucleo"] = tuple(np.round(p[0] + n[0] * 0.25, 3))
    KH_PIVOS["nucleo_n"] = tuple(np.round(n[0], 3))
    sol_alado(m, G, p[0], n[0], 1.15, raios=16)
    m.esfera(B, p[0], 0.72, op=SUBTRAIR)
    # cabeça, escudo em ancinho e mandíbulas
    facetado(m, K, (0, 0.1, -6.6), (2.1, 1.3, 1.5), nu=12, nv=4)
    facetado(m, B, (0, 0.55, -7.3), (2.3, 0.75, 1.5), nu=14, nv=4, cortes=[((0, -1, 0), (0, 0.15, 0))])
    m.entrar((0, 0.25, -8.6))
    m.caixa(B, (0, 0, 0), (2.4, 0.22, 1.0), op=TEMP_INICIO)
    for sx in lado:
        m.plano(B, nz((0.7 * sx, 0, -0.7)), (1.7 * sx, 0, -0.2), op=TEMP_INTERSECTAR)
        m.plano(B, nz((0.25 * sx, 1.0, 0)), (1.2 * sx, 0.12, 0), op=TEMP_INTERSECTAR)
    m.plano(B, nz((0, 1.0, -0.35)), (0, 0.15, -0.3), op=TEMP_INTERSECTAR)
    m.gravar(B)
    m.sair()
    for i in range(8):
        x = -2.1 + i * 0.6
        m.lamina(G, (x * 0.85, 0.25, -9.0 + abs(x) * 0.4), (x * 1.05, 0.15, -10.2 + abs(x) * 0.55), 0.24, 0.1, (1, 0, 0))
    for sx in lado:
        pts = [np.array([1.1 * sx, -0.3, -8.4]), np.array([1.9 * sx, -0.5, -9.4]), np.array([1.4 * sx, -0.6, -10.5]),
               np.array([0.5 * sx, -0.6, -10.9])]
        for a, b, w in zip(pts[:-1], pts[1:], (0.34, 0.26, 0.18)):
            m.lamina(B, a, b + (b - a) * 0.15, w, 0.14, (0, 1, 0), k=0.03)
        for t in (0.3, 0.6):
            q = pts[1] + (pts[2] - pts[1]) * t
            m.lamina(G, q, q + np.array([-0.45 * sx, 0.0, -0.1]), 0.1, 0.06, (0, 1, 0))
        # olhos de rubi em engastes de bronze
        m.cilindro(B, (1.95 * sx, 0.45, -6.95), 0.25, 0.62, rot=rot_euler(z=90))
        facetado(m, O, (2.05 * sx, 0.45, -6.95), (0.42, 0.5, 0.55), nu=10, nv=4)
        # antenas lameladas (três folhas)
        a0 = np.array([1.5 * sx, 0.2, -8.0])
        a1 = np.array([2.6 * sx, 0.4, -9.0])
        segmento(m, K, a0, a1, 0.1, 0.1, chanfro=0.03)
        for j in range(3):
            facetado(m, G, a1 + np.array([0.25 * sx, -0.25 + j * 0.25, -0.2]), (0.4, 0.07, 0.25), nu=8, nv=2,
                     rot=rot_euler(y=-30 * sx, z=10 * (j - 1)))
        # toucado nemes: placas listradas caindo dos lados da cabeça
        for j in range(4):
            a = np.array([(1.6 + j * 0.25) * sx, 1.0 - j * 0.65, -6.4 + j * 0.15])
            m.caixa(G if j % 2 == 0 else L, a, (0.16, 0.36, 0.95 - j * 0.1), arred=0.02, rot=rot_euler(z=-18 * sx, y=8 * sx))
    # coroa de chifres: dois chifres em lira de lâminas encadeadas + uraeus
    for sx in lado:
        cc = catmull([np.array([1.0 * sx, 1.2, -7.0]), np.array([1.9 * sx, 3.0, -7.4]), np.array([2.8 * sx, 5.0, -7.0]),
                      np.array([2.7 * sx, 6.8, -6.2]), np.array([1.9 * sx, 7.8, -5.6])], 12)
        for i in range(len(cc) - 1):
            w = 0.55 * (1.0 - i / len(cc)) + 0.08
            m.lamina(B, cc[i], cc[i + 1] + (cc[i + 1] - cc[i]) * 0.25, w, w * 0.45, (0, 0, 1), k=0.04)
        for t in range(3, len(cc) - 2, 2):
            m.toro(G, cc[t], 0.42 * (1.0 - t / len(cc)) + 0.12, 0.07, rot=base_y(cc[t + 1] - cc[t]))
        m.lamina(G, cc[3], cc[3] + np.array([1.0 * sx, 0.1, 0.2]), 0.22, 0.08, (0, 1, 0))
    m.lamina(G, (0, 1.2, -7.9), (0, 2.6, -8.3), 0.35, 0.16, (1, 0, 0))
    facetado(m, G, (0, 2.0, -8.15), (0.5, 0.5, 0.15), nu=8, nv=3, rot=rot_euler(x=-15))
    facetado(m, L, (0, 2.0, -8.26), (0.24, 0.24, 0.08), nu=8, nv=2, rot=rot_euler(x=-15))
    # cavidades das coxas (as patas são peças)
    for nome in ("coxa0", "coxa1", "coxa2"):
        c = np.array(KH_PIVOS[nome])
        for sx in lado:
            m.esfera(K, c * np.array([sx, 1, 1]), 0.8, k=0.2)
            m.toro(G, c * np.array([sx, 1, 1]) + np.array([0.15 * sx, 0, 0]), 0.75, 0.1, rot=rot_euler(z=90))
    # ponta do abdômen (pigídio) com espinhos
    facetado(m, B, (0, 0.2, 7.0), (2.0, 1.1, 1.0), nu=12, nv=4)
    for sx in lado:
        m.lamina(B, (1.2 * sx, 0.2, 7.4), (2.0 * sx, 0.6, 8.7), 0.32, 0.12, (0, 1, 0))
    return peca(m, (-6.5, -2.8, -11.6), (6.5, 8.4, 9.2), 0.05,
                {B: 22000, G: 13000, K: 6500, L: 1600, O: 600},
                angulo_duro={B: 30, G: 30, K: 30, L: 25, O: 20}, suavizar={B: 0, G: 0, K: 0, L: 0, O: 0})


def kheprax_elitro():
    m = Modelo(["bronze", "ouro", "lapis"])
    B, G, L = "bronze", "ouro", "lapis"
    rng = np.random.default_rng(32)
    facetado(m, B, (2.3, 1.0, 2.6), (2.7, 2.3, 5.4), nu=18, nv=7, inflar=1.05,
             cortes=[((-1, 0, 0), (0.15, 0, 0)), ((0, -1, 0), (0, -0.6, 0))])
    m.elipsoide(B, (2.45, 0.8, 2.6), (2.35, 2.0, 5.05), op=SUBTRAIR)
    # posições das gemas (na casca ainda lisa)
    gem = []
    for (x, z) in ((2.3, 0.2), (2.6, 4.6)):
        p, n = projetar(m, B, [(x, 6.0, z)])
        gem.append((p[0], n[0]))
    # costelas longitudinais e sulcos
    for x in (0.9, 1.8, 2.7, 3.6):
        gravar_traco(m, B, [(x * (1.0 - 0.08 * ((z - 2.6) / 5.0) ** 2), 6.0, z) for z in np.linspace(-1.8, 7.0, 14)], 0.09)
    # orla de ouro na sutura e na borda externa
    gravar_traco(m, G, [(0.2, 4.0, z) for z in np.linspace(-2.4, 7.6, 16)], 0.17, op=UNIR, campo_proj=B)
    gravar_traco(m, G, [(5.6, -0.4, z) for z in np.linspace(-2.0, 7.2, 16)], 0.17, op=UNIR, campo_proj=B)
    # faixa de hieróglifos ao longo do élitro
    glifos(m, B, (0.75, 6.0, -1.4), (1, 0, 0), (0, 0, 1), 0.62, 1, 12, rng, 0.06)
    glifos(m, B, (3.3, 6.0, -0.6), (1, 0, 0), (0, 0, 1), 0.6, 1, 11, rng, 0.055)
    # engastes das gemas (pontos fracos) e faixas de lápis-lazúli
    for (p, n) in gem:
        sol_alado(m, G, p, n, 0.95, raios=12)
        m.esfera(B, p, 0.6, op=SUBTRAIR)
    KH_PIVOS["gemas_elitro"] = [(tuple(np.round(p + n * 0.2, 3)), tuple(np.round(n, 3))) for (p, n) in gem]
    for z in (2.35, 6.6):
        gravar_traco(m, L, [(x, 6.0, z) for x in np.linspace(0.5, 4.8, 9)], 0.13, op=UNIR, campo_proj=B, desloc=0.02)
    piv = np.array(KH_PIVOS["elitro"])
    return peca(m, (-0.3, -1.0, -3.2), (5.8, 4.0, 8.4), 0.04, {B: 11500, G: 6500, L: 1200},
                angulo_duro={B: 30, G: 30, L: 25}, suavizar={B: 0, G: 0, L: 0}, origem=piv)


def kheprax_asa():
    m = Modelo(["membrana", "veia"])
    _asa_inseto(m, "membrana", "veia", 10.5, 3.8, 0.0, 1.6, 0.03, 6, 12, 0.07, semente=5)
    return peca(m, (-0.4, -0.3, -2.4), (10.9, 0.3, 4.2), 0.03, {"membrana": 2000, "veia": 3800},
                suavizar={"membrana": 1, "veia": 1})


def _kh_perna(i, parte):
    m = Modelo(["bronze", "ouro", "escuro"])
    B, G, K = "bronze", "ouro", "escuro"
    C = np.array(KH_PIVOS["coxa%d" % i])
    J = np.array(KH_PIVOS["joelho%d" % i])
    F = np.array(KH_PIVOS["pe%d" % i])
    if parte == "femur":
        a, b, w = C, J, 0.55
        origem = C
    else:
        a, b, w = J, F, 0.42
        origem = J
    d = nz(b - a)
    ex = nz(np.cross(d, (0, 0, 1)))
    segmento(m, K, a, b, w * 0.8, w * 0.7, chanfro=0.08)
    # placas de armadura lapidadas sobre o segmento, com degrau entre elas
    n_pl = 3 if parte == "femur" else 2
    L_ = np.linalg.norm(b - a)
    for j in range(n_pl):
        c = a + (b - a) * (j + 0.5) / n_pl
        facetado(m, B, c + np.cross(d, ex) * 0.12, (w * 1.05, L_ / n_pl * 0.55, w * 0.95), nu=8, nv=4, rot=base_y(d, ex))
        m.toro(G, a + (b - a) * (j + 1.0) / n_pl - d * 0.1, w * 0.95, 0.09, rot=base_y(d, ex))
    # espinhos e dentes (a tíbia da frente é um ancinho de cavar)
    n_es = 4 if parte == "tibia" else 3
    for j in range(n_es):
        c = a + (b - a) * (0.2 + 0.7 * j / max(1, n_es - 1))
        fora = nz(ex + np.array([0, 0.2, 0.0]))
        grande = (i == 0 and parte == "tibia")
        m.lamina(G if grande else B, c + fora * w * 0.6, c + fora * w * (2.6 if grande else 1.6) + d * 0.35,
                 0.26 if grande else 0.16, 0.08, d)
    m.esfera(G, a, w * 0.75)
    if parte == "tibia":
        # tarso com garras
        t1 = F + np.array([0.6, -0.3, 0.0]) * 0.8
        segmento(m, K, F, t1, 0.2, 0.18, chanfro=0.04)
        for g in (-1, 1):
            m.lamina(B, t1, t1 + np.array([0.5, -0.5, 0.35 * g]), 0.16, 0.08, (0, 0, 1))
    lo = np.minimum(a, b) - 2.6
    hi = np.maximum(a, b) + 2.6
    return peca(m, tuple(lo), tuple(hi), 0.035, {B: 2800, G: 1300, K: 1000},
                angulo_duro={B: 30, G: 30, K: 30}, suavizar={B: 0, G: 0, K: 0}, origem=origem)


# =============================================================================
#  ROTA SOLAR — CHAMA SOLAR (criatura de plasma), SATÉLITE queimado da TEG,
#  ARRAIA DE PLASMA (chefe: corpo de plasma + arreio da Armada + implantes).
# =============================================================================
def chama_solar():
    m = Modelo(["plasma", "nucleo"])
    Pl, N = "plasma", "nucleo"
    facetado(m, N, (0, 0, 0), (0.55, 0.55, 0.55), nu=10, nv=4)
    facetado(m, Pl, (0, 0, 0.1), (0.95, 0.85, 1.05), nu=12, nv=5, inflar=1.04)
    rng = np.random.default_rng(7)
    # línguas de fogo varridas para trás, torcidas, de arestas vivas
    for i in range(13):
        a = i * 2 * math.pi / 13 + rng.random() * 0.2
        r0 = np.array([math.cos(a) * 0.6, math.sin(a) * 0.6, 0.2])
        comp = 1.8 + rng.random() * 1.6
        pts = [r0, r0 * 1.5 + np.array([0, 0, comp * 0.4]), r0 * 1.7 + np.array([math.sin(a * 3) * 0.3, 0.2, comp])]
        w = 0.34
        for j in range(2):
            m.lamina(Pl, pts[j], pts[j + 1] + (pts[j + 1] - pts[j]) * 0.2, w * (1 - j * 0.45), 0.09, (math.sin(a), -math.cos(a), 0), k=0.05)
    # coroa de espinhos curtos na frente
    for i in range(8):
        a = i * 2 * math.pi / 8
        d = np.array([math.cos(a) * 0.8, math.sin(a) * 0.8, -0.6])
        m.lamina(Pl, d * 0.9, d * 1.7, 0.16, 0.06, (0, 0, 1))
    return peca(m, (-3.0, -3.0, -2.0), (3.0, 3.0, 4.4), 0.02, {Pl: 5000, N: 600},
                angulo_duro={Pl: 30, N: 20}, suavizar={Pl: 0, N: 0})


def satelite():
    m = Modelo(["metal", "painel", "ouro", "escuro"])
    M, Pn, G, K = "metal", "painel", "ouro", "escuro"
    rng = np.random.default_rng(11)
    m.caixa(M, (0, 0, 0), (0.9, 0.8, 1.2), arred=0.04)
    for z in np.linspace(-0.9, 0.9, 4):
        m.caixa(M, (0, 0, z), (0.95, 0.85, 0.02), op=SUBTRAIR)
    m.caixa(G, (0.92, 0, 0), (0.06, 0.72, 1.1), arred=0.03)
    m.ruido(G, (0.98, 0, 0), 0.03, 6.0, oitavas=3, semente=4, raio_bbox=1.5)
    # antena parabólica no topo (casca cônica) com alimentador
    m.cone(M, (0, 0.85, 0), (0, 1.5, 0), 0.15, 1.2)
    m.cone(M, (0, 0.95, 0), (0, 1.6, 0), 0.05, 1.12, op=SUBTRAIR)
    segmento(m, M, (0, 1.0, 0), (0, 2.0, 0), 0.04, 0.04)
    m.cilindro(M, (0, 2.05, 0), 0.08, 0.12)
    # bocais de manobra
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.cone(K, (0.7 * sx, -0.8, 1.0 * sz), (0.85 * sx, -1.05, 1.15 * sz), 0.1, 0.16)
    # braços e painéis solares (o esquerdo partido e torto)
    for sx in (-1, 1):
        segmento(m, M, (0.9 * sx, 0, 0), (1.7 * sx, 0, 0), 0.07, 0.07, eixo_x=(0, 0, 1))
        R = rot_euler(z=0 if sx > 0 else -18, x=0 if sx > 0 else 25)
        c = np.array([4.6 * sx, 0, 0]) if sx > 0 else np.array([-4.2, -0.6, 0.4])
        m.caixa(Pn, c, (2.9 if sx > 0 else 2.5, 0.035, 1.15), rot=R, op=TEMP_INICIO)
        if sx < 0:
            m.plano(Pn, R @ nz((-1, 0, 0.45)), c + R @ np.array([-1.6, 0, 0]), op=TEMP_INTERSECTAR)
        m.gravar(Pn)
        for t in np.linspace(-2.6, 2.6, 9):
            m.caixa(Pn, c + R @ np.array([t, 0, 0]), (0.015, 0.06, 1.2), rot=R, op=SUBTRAIR)
        for t in (-0.38, 0.38):
            m.caixa(Pn, c + R @ np.array([0, 0, t]), (3.0, 0.06, 0.015), rot=R, op=SUBTRAIR)
        segmento(m, M, (1.7 * sx, 0, 0), c + R @ np.array([-2.7 * sx if sx > 0 else 2.3, 0, 0]), 0.05, 0.05, eixo_x=(0, 0, 1))
    # buracos de queimadura e lascas arrancadas
    for _ in range(7):
        q = np.array([rng.uniform(1.8, 7.0), 0.0, rng.uniform(-1.0, 1.0)])
        m.esfera(Pn, q, rng.uniform(0.15, 0.4), op=SUBTRAIR)
        m.esfera(K, q + np.array([0, -0.02, 0]), rng.uniform(0.2, 0.45), op=TEMP_INICIO)
        m.plano(K, (0, 1, 0), (0, 0.045, 0), op=TEMP_INTERSECTAR)
        m.plano(K, (0, -1, 0), (0, -0.045, 0), op=TEMP_INTERSECTAR)
        m.gravar(K)
    return peca(m, (-7.2, -1.4, -1.6), (7.8, 2.4, 1.6), 0.025, {M: 5000, Pn: 3500, G: 1500, K: 1200},
                angulo_duro={M: 30, Pn: 30, K: 30, G: 40}, suavizar={M: 0, Pn: 0, K: 0, G: 1})


def arraia_corpo():
    m = Modelo(["plasma", "veio", "metal", "luz"])
    Pl, V, M, Lz = "plasma", "veio", "metal", "luz"
    lado = (-1, 1)
    # disco de plasma: elipsoide achatado recortado em losango de bordas vivas
    m.elipsoide(Pl, (0, 0, 0.5), (13.5, 1.5, 7.2), op=TEMP_INICIO)
    for sx in lado:
        m.plano(Pl, nz((0.44 * sx, 0, -1)), (0, 0, -5.4), op=TEMP_INTERSECTAR)
        m.plano(Pl, nz((0.58 * sx, 0, 1)), (0, 0, 6.6), op=TEMP_INTERSECTAR)
    m.gravar(Pl)
    m.elipsoide(Pl, (0, 0.35, -1.2), (2.6, 1.3, 4.8), k=0.6)
    # quilha dorsal e cristas radiais das asas (filamentos acesos)
    m.lamina(Pl, (0, 1.2, -2.5), (0, 1.9, 4.5), 0.45, 0.25, (1, 0, 0), k=0.3)
    for sx in lado:
        for a in (14, 30, 46):
            r = math.radians(a)
            cc = [(sx * math.cos(r) * d, 3.0, -0.5 + math.sin(r) * d * 0.5) for d in np.linspace(2.0, 11.0, 12)]
            gravar_traco(m, V, cc, 0.09, op=UNIR, campo_proj=Pl)
        # nadadeiras cefálicas enroladas para a frente
        pts = [np.array([1.4 * sx, 0.1, -4.6]), np.array([2.0 * sx, -0.1, -6.6]), np.array([1.6 * sx, -0.5, -8.0]),
               np.array([1.0 * sx, -0.7, -8.4])]
        for a, b, w in zip(pts[:-1], pts[1:], (0.7, 0.5, 0.3)):
            m.lamina(Pl, a, b + (b - a) * 0.2, w, 0.16, (1, 0, 0), k=0.1)
        m.elipsoide(V, (2.0 * sx, 0.45, -4.4), (0.2, 0.16, 0.3))
        # fendas branquiais no ventre
        for j in range(5):
            gravar_traco(m, Pl, [(sx * (1.6 + j * 0.25), -3.0, -2.6 + j * 0.55), (sx * (2.4 + j * 0.25), -3.0, -2.3 + j * 0.55)], 0.09)
    # cauda-chicote com ferrão
    m.cone(Pl, (0, 0.2, 5.0), (0, 0.6, 17.5), 0.55, 0.06, k=0.3)
    m.lamina(V, (0, 0.6, 15.5), (0, 0.7, 18.6), 0.3, 0.1, (1, 0, 0))
    # ARREIO DA ARMADA: gola de placas, espinha blindada, correias e cabos
    for x in np.linspace(-3.6, 3.6, 7):
        p, n = projetar(m, Pl, [(x, 4.0, -2.2 - abs(x) * 0.15)])
        facetado(m, M, p[0] + n[0] * 0.15, (0.62, 0.2, 0.5), nu=8, nv=3, rot=base_y(n[0]))
        m.caixa(Lz, p[0] + n[0] * 0.38, (0.12, 0.04, 0.05), rot=base_y(n[0]))
    for j in range(7):
        z = -0.8 + j * 1.0
        p, n = projetar(m, Pl, [(0, 4.0, z)])
        facetado(m, M, p[0] + n[0] * 0.1, (0.65 - j * 0.04, 0.24, 0.42), nu=8, nv=3, rot=base_y(n[0]))
        m.lamina(M, p[0] + n[0] * 0.2, p[0] + n[0] * 0.85 + np.array([0, 0, 0.35]), 0.22, 0.08, (1, 0, 0))
    soquetes = []
    for sx in lado:
        for (x, z) in ((6.0, 0.4), (9.2, 1.4)):
            p, n = projetar(m, Pl, [(x * sx, 4.0, z)])
            m.prisma_hex(M, p[0], 0.85, 0.12, rot=base_y(n[0]))
            m.prisma_hex(M, p[0] + n[0] * 0.1, 0.6, 0.12, rot=base_y(n[0]), op=SUBTRAIR)
            soquetes.append((tuple(np.round(p[0], 3)), tuple(np.round(n[0], 3))))
        cc = [(sx * x, 4.0, -2.0 + (x / 9.2) * 3.4) for x in np.linspace(3.0, 9.2, 9)]
        gravar_traco(m, M, cc, 0.18, op=UNIR, campo_proj=Pl, desloc=0.05)
        tubo_sup(m, M, [np.array([1.0 * sx, 0.6, -5.2]), np.array([2.2 * sx, 1.6, -4.0]), np.array([2.6 * sx, 1.6, -2.4])],
                 [0.09, 0.09, 0.09])
    KH_PIVOS["arraia_soquetes"] = soquetes
    m.toro(M, (0, 0.45, 9.0), 0.48, 0.12, rot=rot_euler(x=90))
    for i in range(6):
        a = i * math.pi / 3
        m.lamina(M, (math.cos(a) * 0.5, 0.45 + math.sin(a) * 0.5, 9.0), (math.cos(a) * 1.0, 0.45 + math.sin(a) * 1.0, 9.3), 0.12, 0.05, (0, 0, 1))
    return peca(m, (-14.2, -2.2, -9.2), (14.2, 3.6, 19.2), 0.06, {Pl: 16000, V: 5000, M: 12000, Lz: 600},
                angulo_duro={Pl: 35, V: 30, M: 30, Lz: 20}, suavizar={Pl: 1, V: 0, M: 0, Lz: 0})


def arraia_nucleo():
    m = Modelo(["nucleo"])
    facetado(m, "nucleo", (0, 0, 0), (1.3, 0.75, 1.5), nu=12, nv=4)
    for sx in (-1, 1):
        m.lamina("nucleo", (0.8 * sx, 0, 0), (1.9 * sx, 0, 0.3), 0.3, 0.12, (0, 0, 1))
    return peca(m, (-2.2, -1.0, -1.8), (2.2, 1.0, 1.8), 0.02, {"nucleo": 1500}, angulo_duro={"nucleo": 20}, suavizar={"nucleo": 0})


def arraia_implante():
    m = Modelo(["metal", "escuro", "luz"])
    M, K, Lz = "metal", "escuro", "luz"
    m.prisma_hex(M, (0, 0.15, 0), 0.62, 0.15)
    m.prisma_hex(K, (0, 0.38, 0), 0.5, 0.12)
    facetado(m, Lz, (0, 0.55, 0), (0.36, 0.3, 0.36), nu=8, nv=3)
    for i in range(6):
        a = i * math.pi / 3 + math.pi / 6
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.lamina(M, d * 0.5 + np.array([0, 0.2, 0]), d * 0.95 + np.array([0, 0.75, 0]), 0.14, 0.05, (0, 1, 0))
        segmento(m, K, d * 0.55, d * 0.78 + np.array([0, -0.25, 0]), 0.05, 0.05)
    return peca(m, (-1.2, -0.5, -1.2), (1.2, 1.3, 1.2), 0.012, {M: 1600, K: 900, Lz: 400},
                angulo_duro={M: 30, K: 30, Lz: 20}, suavizar={M: 0, K: 0, Lz: 0})


# =============================================================================
#  DESTROÇOS DA GUERRA — naves abatidas meio enterradas nas dunas.
#  destroco0: seção de fuselagem rasgada, com cavernas expostas e deriva.
#  destroco1: asa arrancada com nacele de motor. (faixa = cor da facção)
# =============================================================================
def destroco0():
    m = Modelo(["casco", "escuro", "interno", "faixa"])
    C, K, I, F = "casco", "escuro", "interno", "faixa"
    rng = np.random.default_rng(21)
    facetado(m, C, (0, 0, 0), (2.8, 2.2, 9.0), nu=12, nv=7, inflar=1.04)
    m.elipsoide(C, (0, 0, 0.6), (2.5, 1.9, 8.9), op=SUBTRAIR)
    # borda rasgada: cortes inclinados em serra
    for i in range(9):
        a = i * 2 * math.pi / 9
        n = nz((math.cos(a) * 0.4, math.sin(a) * 0.4, 1.0 + rng.random() * 0.5))
        m.caixa(C, (math.cos(a) * 2.2, math.sin(a) * 2.0, 6.4 + rng.random() * 1.6), (1.6, 1.6, 1.6),
                rot=base_y(n, (math.cos(a), math.sin(a), 0)), op=SUBTRAIR)
    m.plano(C, (0, 0, 1), (0, 0, 6.8))
    # painéis, rebites e faixa da facção
    for z in np.linspace(-7, 5, 9):
        gravar_traco(m, C, [(math.cos(a) * 4, math.sin(a) * 4, z) for a in np.linspace(-0.3, math.pi + 0.3, 12)], 0.05)
    for a in np.linspace(0.2, math.pi - 0.2, 5):
        gravar_traco(m, C, [(math.cos(a) * 4, math.sin(a) * 4, z) for z in np.linspace(-7.5, 6.0, 12)], 0.05)
    gravar_traco(m, F, [(x, 4, -2.0) for x in np.linspace(-2.6, 2.6, 12)], 0.38, op=UNIR, campo_proj=C)
    gravar_traco(m, F, [(x, 4, -1.0) for x in np.linspace(-2.6, 2.6, 12)], 0.2, op=UNIR, campo_proj=C)
    # cavernas (anéis estruturais) expostas na ponta rasgada
    for z in (4.6, 5.6, 6.6):
        m.toro_eli(I, (0, 0, z), 2.45, 1.85, 0.12, rot=rot_euler(x=90))
    for a in np.linspace(0, 2 * math.pi, 9)[:-1]:
        segmento(m, I, (math.cos(a) * 2.3, math.sin(a) * 1.75, 3.8), (math.cos(a) * 2.3, math.sin(a) * 1.75, 7.6), 0.07, 0.07)
    # cabine estilhaçada e deriva
    m.elipsoide(K, (0, 1.6, -6.5), (1.0, 0.7, 1.8))
    m.lamina(C, (0, 2.0, 1.5), (0, 5.4, 4.8), 1.8, 0.22, (0, 0, 1), k=0.1)
    m.plano(C, nz((0, 1, 0.6)), (0, 4.6, 4.0))
    # bocal de motor arrancado
    m.cone(K, (0, -0.6, -8.4), (0, -0.6, -9.6), 0.9, 1.1)
    m.cone(K, (0, -0.6, -8.6), (0, -0.6, -9.8), 0.7, 0.95, op=SUBTRAIR)
    return peca(m, (-3.4, -2.8, -10.4), (3.4, 5.8, 8.0), 0.05, {C: 14000, K: 2000, I: 3000, F: 1500},
                angulo_duro={C: 30, K: 30, I: 30, F: 30}, suavizar={C: 0, K: 0, I: 0, F: 0})


def destroco1():
    m = Modelo(["casco", "escuro", "interno", "faixa"])
    C, K, I, F = "casco", "escuro", "interno", "faixa"
    # asa em trapézio, perfil afinado, ponta arrancada em serra
    m.caixa(C, (5.0, 0, 0), (5.4, 0.32, 3.2), op=TEMP_INICIO)
    m.plano(C, nz((0.35, 0, -1)), (0, 0, -2.6), op=TEMP_INTERSECTAR)
    m.plano(C, nz((0.1, 0, 1)), (0, 0, 2.8), op=TEMP_INTERSECTAR)
    m.plano(C, nz((0, 1, 0.25)), (0, 0.25, 0), op=TEMP_INTERSECTAR)
    m.plano(C, nz((0, -1, 0.25)), (0, -0.25, 0), op=TEMP_INTERSECTAR)
    m.gravar(C)
    for i, z in enumerate(np.linspace(-1.5, 2.2, 6)):
        m.caixa(C, (9.8 + (i % 2) * 0.6, 0, z), (0.9, 0.6, 0.45), rot=rot_euler(y=35 + 20 * (i % 2)), op=SUBTRAIR)
    for x in np.linspace(1, 9, 7):
        m.caixa(C, (x, 0.32, 0), (0.02, 0.06, 3.4), op=SUBTRAIR)
    for z in (-1.0, 0.6):
        m.caixa(C, (5, 0.32, z), (5.6, 0.06, 0.02), op=SUBTRAIR)
    m.caixa(F, (4.0, 0.25, 0.4), (1.4, 0.12, 2.0), rot=rot_euler(y=20))
    # longarinas expostas na raiz arrancada
    for z in (-1.4, 0.2, 1.6):
        segmento(m, I, (-0.8, 0, z), (0.6, 0, z), 0.09, 0.09)
    # nacele de motor sob a asa
    m.cilindro(C, (4.2, -1.0, 0.4), 3.2, 0.95, rot=rot_euler(x=90))
    m.cone(K, (4.2, -1.0, 3.6), (4.2, -1.0, 4.6), 0.85, 1.05)
    m.cone(K, (4.2, -1.0, 3.8), (4.2, -1.0, 4.8), 0.6, 0.85, op=SUBTRAIR)
    m.cilindro(K, (4.2, -1.0, -2.8), 0.15, 0.8, rot=rot_euler(x=90), op=SUBTRAIR)
    for a in np.linspace(0, 2 * math.pi, 10)[:-1]:
        m.lamina(I, (4.2 + math.cos(a) * 0.2, -1.0 + math.sin(a) * 0.2, -2.6), (4.2 + math.cos(a) * 0.75, -1.0 + math.sin(a) * 0.75, -2.5), 0.12, 0.03, (0, 0, 1))
    segmento(m, C, (4.2, -0.2, -0.6), (4.2, -0.2, 1.8), 0.25, 0.35)
    return peca(m, (-1.4, -2.4, -3.8), (11.2, 1.0, 5.2), 0.04, {C: 9000, K: 2000, I: 1200, F: 600},
                angulo_duro={C: 30, K: 30, I: 30, F: 30}, suavizar={C: 0, K: 0, I: 0, F: 0})


PECAS = {
    "escaravelho_corpo": escaravelho_corpo,
    "escaravelho_asa_d": escaravelho_asa,
    "escaravelho_asa_e": ("espelho", "escaravelho_asa_d"),
    "abutre_corpo": abutre_corpo,
    "abutre_asa_d": abutre_asa,
    "abutre_asa_e": ("espelho", "abutre_asa_d"),
    "verme_cabeca": verme_cabeca,
    "verme_anel": verme_anel,
    "obelisco_base": obelisco_base,
    "obelisco_topo": obelisco_topo,
    "mina_areia": mina_areia,
    "sarcofago_caixa": sarcofago_caixa,
    "sarcofago_tampa": sarcofago_tampa,
    "arenita": arenita,
    "arenita_f": arenita_f,
    "lira": lira,
    "mural_galaxia": mural_galaxia,
    "elo": elo,
    "coluna": lambda: coluna(False),
    "coluna_quebrada": lambda: coluna(True),
    "bloco0": lambda: bloco(0),
    "bloco1": lambda: bloco(1),
    "cabeca_colossal": cabeca_colossal,
    "portal": portal,
    "rocha0": lambda: rocha_arenito(0),
    "rocha1": lambda: rocha_arenito(1),
    "rocha2": lambda: rocha_arenito(2),
    "guindaste": guindaste,
    "perfuratriz": perfuratriz,
    "kheprax_corpo": kheprax_corpo,
    "kheprax_elitro_d": kheprax_elitro,
    "kheprax_elitro_e": ("espelho", "kheprax_elitro_d"),
    "kheprax_asa_d": kheprax_asa,
    "kheprax_asa_e": ("espelho", "kheprax_asa_d"),
    "kheprax_femur0_d": lambda: _kh_perna(0, "femur"),
    "kheprax_femur1_d": lambda: _kh_perna(1, "femur"),
    "kheprax_femur2_d": lambda: _kh_perna(2, "femur"),
    "kheprax_tibia0_d": lambda: _kh_perna(0, "tibia"),
    "kheprax_tibia1_d": lambda: _kh_perna(1, "tibia"),
    "kheprax_tibia2_d": lambda: _kh_perna(2, "tibia"),
    "kheprax_femur0_e": ("espelho", "kheprax_femur0_d"),
    "kheprax_femur1_e": ("espelho", "kheprax_femur1_d"),
    "kheprax_femur2_e": ("espelho", "kheprax_femur2_d"),
    "kheprax_tibia0_e": ("espelho", "kheprax_tibia0_d"),
    "kheprax_tibia1_e": ("espelho", "kheprax_tibia1_d"),
    "kheprax_tibia2_e": ("espelho", "kheprax_tibia2_d"),
    "chama_solar": chama_solar,
    "satelite": satelite,
    "arraia_corpo": arraia_corpo,
    "arraia_nucleo": arraia_nucleo,
    "arraia_implante": arraia_implante,
    "destroco0": destroco0,
    "destroco1": destroco1,
}


# =============================================================================
#  Cache e exportação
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


def malhar(modelo, bmin, bmax, passo, alvos, extra=None, suavizar=None, angulo_duro=None,
           banda=1.25, cores="ao_conv", verbose=True, sombra=None, eps_normal=None):
    """Igual a mar.malhar, mas não descarta campos feitos de muitas peças
    pequenas (glifos acesos, contas, rebites)."""
    import trimesh
    from skimage.measure import marching_cubes
    import pyfqmr
    from dc import dual_contouring
    extra = extra or {}
    bmin = np.array(bmin, float)
    bmax = np.array(bmax, float)
    n = np.ceil((bmax - bmin) / passo).astype(int) + 1
    arr = modelo.arrays()
    vol = sdf._grade(bmin, passo, int(n[0]), int(n[1]), int(n[2]), 4, float(banda), *arr, len(modelo.campos))
    for fi, nome in enumerate(modelo.campos):
        if nome in extra and nome in alvos:
            fn_, lim = extra[nome]
            v = vol[fi]
            idx = np.nonzero(np.ones(v.shape, bool) if lim is None else (np.abs(v) < lim))
            pts = bmin + np.stack(idx, 1) * passo
            v[idx] = fn_(np.ascontiguousarray(pts), v[idx].astype(np.float64)).astype(np.float32)
    campo = mar._campo_total(modelo, extra)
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
        if METODO == "dc":
            # dual contouring: um vértice por célula, sobre a quina real do SDF
            verts, faces = dual_contouring(v, bmin - passo, passo,
                                           lambda p, _fi=fi: mar._normais(campo, p, _fi, passo * 0.1))
        else:
            verts, faces, _, _ = marching_cubes(v, 0.0, spacing=(passo, passo, passo), allow_degenerate=False)
            verts += bmin - passo
        m = trimesh.Trimesh(verts, faces, process=True)
        if m.volume < 0:
            m.invert()
        # DC já fica sobre a superfície: no máximo 1 passada leve (pele/membrana)
        it = min(suavizar.get(nome, 0), 1) if METODO == "dc" else suavizar.get(nome, 4)
        if it > 0:
            trimesh.smoothing.filter_taubin(m, lamb=0.5, nu=-0.53, iterations=it)
        alvo = alvos[nome]
        agress = 5
        while len(m.faces) > alvo * 1.15 and agress <= 9:
            # orçamento de triângulos é lei (desempenho): insiste mais forte
            s_ = pyfqmr.Simplify()
            s_.setMesh(m.vertices, m.faces)
            s_.simplify_mesh(target_count=alvo, aggressiveness=agress, preserve_border=False, verbose=False)
            vv, ff, _ = s_.getMesh()
            m = trimesh.Trimesh(vv, ff, process=True)
            agress += 2
        partes = m.split(only_watertight=False)
        if len(partes) > 1:
            maior = max(len(p.faces) for p in partes)
            boas = [p for p in partes if len(p.faces) >= max(4, maior * 0.002)]
            if boas:
                m = trimesh.util.concatenate(boas)
        if len(m.faces) < 4:
            continue
        if nome in angulo_duro:
            m = trimesh.graph.smooth_shade(m, angle=math.radians(angulo_duro[nome]))
        else:
            m.vertex_normals = mar._normais(campo, m.vertices, fi, eps_normal or passo * 0.6)
        mar._cores(campo, m, fi, cores, sombra)
        malhas[nome] = m
        if verbose:
            print(f"  {nome}: {len(m.faces)} tri")
    return malhas


def construir(nome, fn):
    r = fn()
    r = dict(r)
    m = r.pop("modelo")
    bmin, bmax, passo, alvos = r.pop("bmin"), r.pop("bmax"), r.pop("passo"), r.pop("alvos")
    origem = r.pop("origem", None)
    res = malhar(m, bmin, bmax, passo, alvos, verbose=False, **r)
    if origem is not None:
        for mm in res.values():
            mm.apply_translation(-np.array(origem, float))
    return {"%s__%s" % (nome, c): mm for c, mm in res.items()}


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
        if isinstance(fn, tuple):
            continue
        malhas = None
        if not so or nome not in so:
            malhas = _ler_cache(nome)
        if malhas is None:
            t1 = time.time()
            print(nome, flush=True)
            malhas = construir(nome, fn)
            _salvar_cache(nome, malhas)
            print("  %.1fs" % (time.time() - t1), flush=True)
        for no in sorted(malhas):
            print("    %-36s %7d tri" % (no, len(malhas[no].faces)), flush=True)
        todas.update(malhas)
    for nome, fn in PECAS.items():
        if isinstance(fn, tuple) and fn[0] == "espelho":
            pref = fn[1] + "__"
            for no in list(todas):
                if no.startswith(pref):
                    todas[nome + "__" + no[len(pref):]] = espelhar_malha(todas[no])
    sdf.exportar(todas, saida)
    print("KH_PIVOS =", {k: v for k, v in KH_PIVOS.items()})
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

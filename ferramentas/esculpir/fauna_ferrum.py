"""
GALÁXIA X — FAUNA DE FERRUM: a ecologia de máquinas que vive solta na
Cidade do Grande Soldador (scripts/fase_cidade.gd).

Gera res://modelos3d/fauna_ferrum.glb, lido por ModelosFaunaFerrum
(scripts/modelos_fauna_ferrum.gd) e animado por FaunaFerrum
(scripts/fauna_ferrum.gd). Cada espécie vira, no .glb, uma árvore de juntas
"<espécie>_<osso>" e UMA malha com pele "<espécie>_malha" de UMA superfície
(uma chamada de desenho por bicho): máquina não dobra, então cada peça fica
presa RÍGIDA ao seu osso (peso 1) e as juntas giram de verdade em pinos.

Espécies (todas originais, frente = -Z, cima = +Y, metros):
  chispim     pássaro de sucata: casco de lanterna de caldeira com a brasa
              acesa por dentro (fendas), bico-alicate, olho de farol, asas de
              lâminas de chapa sobrepostas (veneziana) e cauda de três
              lâminas. Vive em bando e faz ninho nos postes e chaminés.
  ferrolho    catador de seis patas de sapata magnética: casco de placas
              arqueadas rebitadas (fecha-se como um ferrolho quando a nave
              passa baixo), viseira zebrada, olho de lente com diafragma,
              dois braços de pinça e o cesto de sucata nas costas. Anda no
              viaduto e escala as fachadas.
  escumeiro   patinador do lago de metal derretido: casco de cadinho com as
              costuras em brasa, quatro olhos de vigia, ancinho de escumar a
              escória e seis pernas finas com esquis de cerâmica refratária.
  vigia       drone de propaganda do império: cápsula blindada, holofote de
              tambor no cardã, dois rotores em dutos, alto-falante de corneta
              e o estandarte luminoso pendurado.
  guindarrao  COLOSSO: um pórtico de estiva que ficou selvagem. Vigas-caixão
              sobre seis pernas de treliça com sapatas de truque, casa de
              máquinas com chaminés, lança de treliça como pescoço, a garra
              de mandíbulas (com dois faróis) pendurada nos cabos como
              cabeça, contrapeso zebrado como cauda e três contêineres
              pendurados embaixo. Passa por cima do viaduto.

Pipeline: SDF por osso (sdf.py) -> dual contouring (quinas vivas) -> redução
pyfqmr -> normais separadas por ângulo -> oclusão de ambiente (amostrando o
SDF de TODAS as peças do bicho, não só a do osso) e convexidade -> .glb.

Atributos gravados (lidos pelo shader MAQUINA de ModelosFaunaFerrum):
  COLOR    R = oclusão, G = convexidade (quina viva = 1), B = parte
           (chispim: 0 corpo/cabeça, 85 asa direita, 170 asa esquerda,
           255 cauda — o bando é MultiMesh e bate as asas no shader)
  UV       (x, y) do vértice na pose de repouso
  UV2      (z de repouso, marca do material (ver MARCAS) + 20 x parte)

Uso:  python fauna_ferrum.py [--so=chispim,ferrolho] [--saida=arquivo.glb]
Com --so, as outras espécies vêm do cache (_cache_fauna_fe/<espécie>.npz).
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_fauna_fe", "numba"))
os.environ.setdefault("NUMBA_NUM_THREADS", "2")

import numpy as np  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import Modelo, base_y, SUBTRAIR, TEMP_INICIO, TEMP_SUBTRAIR, TEMP_INTERSECTAR  # noqa: E402
import mar  # noqa: E402
import fauna_selva as fs  # noqa: E402

SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "fauna_ferrum.glb")
CACHE = os.path.join(AQUI, "_cache_fauna_fe")

# marca do material (UV2.y) — a ordem bate com ModelosFaunaFerrum
MARCAS = {
    "tinta": 0,      # chapa pintada (cor da espécie), ferrugem e desgaste nas quinas
    "aco": 1,        # aço grafite estrutural
    "cromo": 2,      # hastes de pistão, pinos polidos
    "luz": 3,        # lâmpadas e olhos (cor da espécie)
    "brasa": 4,      # metal em brasa (núcleo, costuras quentes)
    "zebra": 5,      # faixa zebrada amarela e preta
    "borracha": 6,   # mangueiras, cabos, foles
    "cobre": 7,      # cobre/latão (cintas, bobinas, tubos)
    "ceramica": 8,   # refratário claro (esquis do escumeiro)
    "vidro": 9,      # vidro escuro com luz fraca por trás
    "tinta2": 10,    # segunda tinta da espécie
    "tinta3": 11,    # terceira tinta da espécie
    "pisca": 12,     # luz de aviso que pisca
}
CAMPOS = list(MARCAS)


# =============================================================================
#  Vetores
# =============================================================================
def V(*a):
    return np.array(a, float)


def nz(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-12)


def base_x(x, y_dica=(0, 1, 0)):
    """Colunas (x, y, z) com X ao longo de x e Y o mais perto de y_dica."""
    x = nz(x)
    y = np.asarray(y_dica, float)
    y = y - x * x.dot(y)
    if np.linalg.norm(y) < 1e-6:
        y = np.array([0, 0, 1.0]) if abs(x[2]) < 0.9 else np.array([0, 1.0, 0])
        y = y - x * x.dot(y)
    y = nz(y)
    return np.stack([x, y, np.cross(x, y)], axis=1)


def girar(v, eixo, graus):
    k = nz(eixo)
    a = math.radians(graus)
    v = np.asarray(v, float)
    return v * math.cos(a) + np.cross(k, v) * math.sin(a) + k * np.dot(k, v) * (1 - math.cos(a))


def perp(d):
    d = nz(d)
    a = V(1, 0, 0) if abs(d[0]) < 0.8 else V(0, 0, 1)
    return nz(np.cross(d, a))


# =============================================================================
#  Peças mecânicas (SDF)
# =============================================================================
def viga(m, campo, a, b, larg, alt, cima=(0, 1, 0), arred=0.02, k=0.0, op=sdf.UNIR):
    """Barra de seção retangular de a até b (alt ao longo de 'cima')."""
    a, b = V(*a), V(*b)
    L = np.linalg.norm(b - a)
    m.caixa(campo, (a + b) * 0.5, (L * 0.5, alt * 0.5, larg * 0.5), arred=arred, k=k, rot=base_x(b - a, cima), op=op)


def cil(m, campo, a, b, r, arred=0.0, k=0.0, op=sdf.UNIR):
    """Cilindro de a até b."""
    a, b = V(*a), V(*b)
    L = np.linalg.norm(b - a)
    m.cilindro(campo, (a + b) * 0.5, L * 0.5, r, arred=min(arred, r * 0.9, L * 0.45), k=k, rot=base_y(b - a, perp(b - a)), op=op)


def anel(m, campo, c, eixo, R, r, k=0.0, op=sdf.UNIR):
    m.toro(campo, c, R, r, rot=base_y(eixo, perp(eixo)), k=k, op=op)


def pistao(m, a, b, r, frac=0.55, cil_campo="aco", pino=None):
    """Cilindro hidráulico: camisa de a até frac, haste cromada até b, olhais."""
    a, b = V(*a), V(*b)
    d = nz(b - a)
    p = a + (b - a) * frac
    cil(m, cil_campo, a - d * r * 0.4, p, r, arred=r * 0.25)
    anel(m, "aco", p - d * r * 0.2, d, r * 1.02, r * 0.16)
    cil(m, "cromo", p - d * r, b, r * 0.5, arred=r * 0.1)
    pn = nz(pino) if pino is not None else perp(d)
    for q in (a, b):
        cil(m, "aco", q - pn * r * 1.1, q + pn * r * 1.1, r * 0.75, arred=r * 0.2)


def trelica(m, a, b, la, ha, lb=None, hb=None, n=6, rb=0.1, rd=0.06, cima=(0, 1, 0), banzo="aco", diag="aco",
            travessas=True):
    """Treliça de quatro banzos de a até b (seção la x ha em a, lb x hb em b)
    com diagonais em zigue-zague nas quatro faces e travessas nos nós."""
    a, b = V(*a), V(*b)
    lb = la if lb is None else lb
    hb = ha if hb is None else hb
    R = base_x(b - a, cima)
    X, Y, Z = R[:, 0], R[:, 1], R[:, 2]

    def canto(t, sy, sz):
        h = (ha + (hb - ha) * t) * 0.5
        w = (la + (lb - la) * t) * 0.5
        return a + (b - a) * t + Y * sy * h + Z * sz * w
    cantos = ((1, 1), (1, -1), (-1, -1), (-1, 1))
    for (sy, sz) in cantos:
        m.cone(banzo, canto(0, sy, sz), canto(1, sy, sz), rb, rb)
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        alt = 1 if i % 2 == 0 else -1
        for f in range(4):
            c0 = cantos[f]
            c1 = cantos[(f + 1) % 4]
            if alt > 0:
                m.cone(diag, canto(t0, *c0), canto(t1, *c1), rd, rd)
            else:
                m.cone(diag, canto(t0, *c1), canto(t1, *c0), rd, rd)
        if travessas:
            for f in range(4):
                m.cone(diag, canto(t1, *cantos[f]), canto(t1, *cantos[(f + 1) % 4]), rd * 0.85, rd * 0.85)
    if travessas:
        for f in range(4):
            m.cone(diag, canto(0, *cantos[f]), canto(0, *cantos[(f + 1) % 4]), rd * 0.85, rd * 0.85)


def lampada(m, c, frente, r, prof=None, casco="aco", lente="luz", aro="cromo", viseira=True, cima=(0, 1, 0)):
    """Farol: caneca, lente abaulada, aro e pala."""
    c, f = V(*c), nz(frente)
    prof = r * 0.9 if prof is None else prof
    cil(m, casco, c - f * prof, c + f * r * 0.05, r * 1.18, arred=r * 0.2)
    m.elipsoide(lente, c + f * r * 0.06, (r, r * 0.32, r), rot=base_y(f, perp(f)))
    anel(m, aro, c + f * r * 0.08, f, r * 1.1, r * 0.11)
    if viseira:
        up = V(*cima)
        up = nz(up - f * f.dot(up))
        # pala: meia casca por cima da lente
        m.cilindro(casco, c + f * r * 0.25 + up * r * 0.25, r * 0.32, r * 1.28, arred=r * 0.05, rot=base_y(f, up), op=TEMP_INICIO)
        m.cilindro(casco, c + f * r * 0.25 + up * r * 0.25, r * 0.5, r * 1.16, rot=base_y(f, up), op=TEMP_SUBTRAIR)
        m.plano(casco, -up, c + up * r * 0.35, op=TEMP_INTERSECTAR)
        m.gravar(casco)


def rebites(m, campo, pts, r):
    for p in pts:
        m.esfera(campo, p, r)


def arco_pts(c, eixo_u, eixo_v, Ru, Rv, a0, a1, n):
    c, u, v = V(*c), nz(eixo_u), nz(eixo_v)
    return [c + u * Ru * math.cos(a) + v * Rv * math.sin(a) for a in np.linspace(a0, a1, n)]


def engrenagem(m, campo, c, eixo, R, n, esp, h_dente, furos=5):
    c, e = V(*c), nz(eixo)
    Rb = base_y(e, perp(e))
    m.cilindro(campo, c, esp * 0.5, R, arred=esp * 0.15, rot=Rb, op=TEMP_INICIO)
    m.cilindro(campo, c, esp, R * 0.22, rot=Rb, op=TEMP_SUBTRAIR)
    u, w = Rb[:, 0], Rb[:, 2]
    for i in range(furos):
        a = 2 * math.pi * i / furos
        m.cilindro(campo, c + (u * math.cos(a) + w * math.sin(a)) * R * 0.58, esp, R * 0.2, rot=Rb, op=TEMP_SUBTRAIR)
    m.gravar(campo)
    for i in range(n):
        a = 2 * math.pi * (i + 0.5) / n
        d = u * math.cos(a) + w * math.sin(a)
        m.caixa(campo, c + d * (R + h_dente * 0.4), (h_dente * 0.6, esp * 0.5, R * math.pi / n * 0.45), arred=esp * 0.1,
                rot=np.stack([d, e, np.cross(d, e)], 1))


def cabo(m, campo, pts, r, r2=None):
    r2 = r if r2 is None else r2
    n = len(pts)
    for i in range(n - 1):
        m.cone(campo, pts[i], pts[i + 1], r + (r2 - r) * i / max(n - 1, 1), r + (r2 - r) * (i + 1) / max(n - 1, 1))


def lamina(m, campo, base, ponta, larg, esp, eixo_larg, k=0.0):
    fs.lamina(m, campo, V(*base), V(*ponta), larg, esp, V(*eixo_larg), k=k)


def placa(m, campo, c, meia, normal, frente, arred=0.01, k=0.0, op=sdf.UNIR):
    """Chapa (caixa fina) com Y = normal e X ~ frente."""
    n = nz(normal)
    f = V(*frente)
    f = nz(f - n * n.dot(f))
    m.caixa(campo, c, meia, arred=arred, k=k, rot=np.stack([f, n, np.cross(f, n)], 1), op=op)


# =============================================================================
#  A máquina: ossos + um SDF por osso
# =============================================================================
class Maquina:
    def __init__(self, nome, passo, duro=32.0, escala_ao=1.0):
        self.nome = nome
        self.ossos = []
        self.ix = {}
        self.pecas = {}
        self.passo = passo
        self.duro = duro
        self.escala_ao = escala_ao
        self.alvo = {}          # osso -> teto de triângulos por campo
        self.alvo_padrao = 3000
        self.partes = {}        # osso -> código de parte (COLOR.b)
        self.passo_osso = {}    # osso -> passo próprio (peças finas/grandes)

    def osso(self, nome, pai, pos, R=None):
        assert nome not in self.ix, nome
        self.ix[nome] = len(self.ossos)
        self.ossos.append(dict(nome=nome, pai=-1 if pai is None else self.ix[pai], pos=V(*pos),
                               R=np.eye(3) if R is None else np.array(R, float)))
        return V(*pos)

    def p(self, nome):
        return self.ossos[self.ix[nome]]["pos"].copy()

    def em(self, nome, peca=""):
        """SDF da peça do osso (um osso pode ter várias peças, malhadas em
        separado: caixas menores para os pedaços grandes do colosso)."""
        assert nome in self.ix, nome
        chave = nome + "|" + peca
        if chave not in self.pecas:
            self.pecas[chave] = Modelo(CAMPOS)
        return self.pecas[chave]


def _caixa_modelo(m, margem):
    lo = np.full(3, 1e9)
    hi = np.full(3, -1e9)
    for (t, op, ci, k, c, rot, par, rb) in m.prims:
        if op in (sdf.SUBTRAIR, sdf.TEMP_SUBTRAIR, sdf.INTERSECTAR, sdf.TEMP_INTERSECTAR, sdf.TEMP_GRAVAR, sdf.DESLOCAR):
            continue
        if rb > 1e4:
            continue
        lo = np.minimum(lo, c - rb - k)
        hi = np.maximum(hi, c + rb + k)
    return lo - margem, hi + margem


def construir(q):
    """SDF por osso -> malhas -> uma superfície com pesos rígidos."""
    t0 = time.time()
    nomes = [o for o in q.pecas if q.pecas[o].prims]
    compactos = {o: compactar(q.pecas[o]) for o in nomes}
    funcs = {o: mar._campo_total(compactos[o], {}) for o in nomes}
    partes = []
    total = 0
    por_osso = {}
    for chave in nomes:
        o = chave.split("|")[0]
        m = compactos[chave]
        passo = q.passo_osso.get(o, q.passo)
        lo, hi = _caixa_modelo(m, passo * 3)
        outros = [funcs[x] for x in nomes if x != chave]

        def sombra(p, outros=outros):
            d = np.full(len(p), 1e9)
            for f in outros:
                d = np.minimum(d, f(p).min(axis=1))
            return d
        presentes = list(m.campos)
        alvo = int(q.alvo.get(chave, q.alvo.get(o, q.alvo_padrao)))
        alvos = {c: alvo for c in presentes}
        duros = {c: q.duro for c in presentes}
        res = mar.malhar(m, lo, hi, passo, alvos, angulo_duro=duros, banda=1.5,
                         verbose=False, metodo="dc", manter=tuple(presentes))
        tot = sum(len(mm.faces) for mm in res.values())
        if tot > alvo * 1.15:
            # o teto vale para o osso inteiro: reparte entre os campos pela
            # proporção que cada um deu e malha de novo
            alvos = {c: max(60, int(alvo * len(mm.faces) / tot)) for c, mm in res.items()}
            res = mar.malhar(m, lo, hi, passo, alvos, angulo_duro=duros, banda=1.5,
                             verbose=False, metodo="dc", manter=tuple(presentes))
        campo_f = funcs[chave]
        n_osso = 0
        for c, mm in res.items():
            if len(mm.faces) == 0:
                continue
            mar._cores(campo_f, mm, m.campos.index(c), "ao_conv", sombra, q.escala_ao)
            d = fs.de_trimesh(mm)
            v = d["v"].astype(np.float64)
            d["uv"] = v[:, :2].astype(np.float32)
            parte = {0: 0, 85: 1, 170: 2, 255: 3}[q.partes.get(o, 0)]
            d["uv2"] = np.stack([v[:, 2], np.full(len(v), float(MARCAS[c] + 20 * parte))], 1).astype(np.float32)
            d["c"][:, 2] = q.partes.get(o, 0)
            d["c"][:, 3] = 255
            d["j"], d["w"] = rigidos(q, len(v), o)
            partes.append(d)
            n_osso += len(d["f"])
        total += n_osso
        print("    %-18s %6d tri" % (chave.rstrip("|"), n_osso))
    sup = {"maquina": fs.juntar(*partes)}
    print("  total %d tri, %d ossos, %.1fs" % (total, len(q.ossos), time.time() - t0))
    return sup


def compactar(m):
    """Mesmo SDF só com os campos usados (a grade aloca um volume por campo)."""
    usados = sorted({pr[2] for pr in m.prims if pr[1] != sdf.TEMP_GRAVAR} | {pr[2] for pr in m.prims if pr[1] == sdf.TEMP_GRAVAR})
    novo = Modelo([m.campos[i] for i in usados])
    mapa = {ci: k for k, ci in enumerate(usados)}
    novo.prims = [(t, op, mapa[ci], k, c, rot, par, rb) for (t, op, ci, k, c, rot, par, rb) in m.prims]
    return novo


def rigidos(q, n, osso):
    j = np.zeros((n, 4), np.uint16)
    j[:, 0] = q.ix[osso]
    w = np.zeros((n, 4), np.float32)
    w[:, 0] = 1.0
    return j, w


# =============================================================================
#  1. CHISPIM — pássaro de sucata (bando)
# =============================================================================
def asa_chispim(m, s, H):
    """Asa de lâminas de chapa sobrepostas penduradas numa longarina de cobre."""
    bordo = [H + V(s * 0.04, 0, 0), V(s * 0.62, 0.16, -0.13), V(s * 1.12, 0.21, -0.06), V(s * 1.62, 0.2, 0.1),
             V(s * 1.86, 0.18, 0.22)]
    cabo(m, "cobre", bordo, 0.045, 0.02)
    for p in bordo[1:-1]:
        m.esfera("aco", p, 0.05)
    # lâminas (penas de chapa): da raiz para a ponta, cada vez mais varridas
    n = 7
    for i in range(n):
        u = (i + 0.5) / n
        k = u * (len(bordo) - 1)
        i0 = min(int(k), len(bordo) - 2)
        f = k - i0
        P = bordo[i0] * (1 - f) + bordo[i0 + 1] * f
        span = nz(bordo[i0 + 1] - bordo[i0])
        varre = 10 + 38 * u
        tras = girar(V(0, 0, 1), V(0, 1, 0), -s * varre)
        corda = 0.62 - 0.22 * u + (0.12 if i == n - 1 else 0.0)
        larg = 0.15 + 0.04 * (1 - u)
        nrm = nz(np.cross(tras, span) * (-s) + V(0, 0.25, 0))
        if nrm[1] < 0:
            nrm = -nrm
        c = P + tras * corda * 0.5 - nrm * (0.01 + 0.012 * i)
        campo = "tinta" if i % 2 == 0 else "tinta2"
        placa(m, campo, c, (corda * 0.5, 0.018, larg), nrm, tras, arred=0.012)
        # nervura de reforço no meio da lâmina
        placa(m, "aco", c + nrm * 0.02, (corda * 0.42, 0.012, 0.018), nrm, tras, arred=0.008)
    # cobertura da raiz (escama grande sobre as primeiras lâminas)
    m.elipsoide("tinta", H + V(s * 0.25, 0.05, 0.12), (0.26, 0.06, 0.28), rot=base_y(V(0, 1, 0.15), V(1, 0, 0)))


def chispim():
    q = Maquina("chispim", passo=0.011, duro=30.0, escala_ao=0.6)
    q.osso("corpo", None, (0, 0, 0))
    q.osso("cabeca", "corpo", (0, 0.06, -0.48))
    Hd = q.osso("asa_d", "corpo", (0.24, 0.1, -0.1))
    He = q.osso("asa_e", "corpo", (-0.24, 0.1, -0.1))
    q.osso("cauda", "corpo", (0, 0.02, 0.5))
    q.partes = {"asa_d": 85, "asa_e": 170, "cauda": 255}
    # ---- corpo: lanterna de caldeira com fendas e brasa por dentro
    m = q.em("corpo")
    m.elipsoide("tinta3", (0, 0, 0), (0.3, 0.27, 0.56), op=TEMP_INICIO)
    m.elipsoide("tinta3", (0, 0, 0), (0.25, 0.22, 0.5), op=TEMP_SUBTRAIR)
    for s in (-1, 1):
        for z in (-0.24, -0.02, 0.2):
            m.caixa("tinta3", (s * 0.28, 0.0, z), (0.1, 0.15, 0.032), arred=0.02, op=TEMP_SUBTRAIR)
    m.caixa("tinta3", (0, 0.3, 0.0), (0.06, 0.1, 0.2), arred=0.03, op=TEMP_SUBTRAIR)
    m.gravar("tinta3")
    m.elipsoide("brasa", (0, 0, 0), (0.22, 0.19, 0.46))
    for z in (-0.4, 0.09, 0.38):
        f = math.sqrt(max(1 - (z / 0.56) ** 2, 0.05))
        m.toro_eli("cobre", (0, 0, z), 0.3 * f + 0.004, 0.27 * f + 0.004, 0.022, rot=base_y(V(0, 0, 1), V(1, 0, 0)))
    # grade de cima (por onde a brasa respira)
    for i in range(5):
        x = -0.04 + i * 0.02
        cil(m, "aco", (x, 0.27, -0.14), (x, 0.27, 0.14), 0.008)
    # quilha, perninhas recolhidas com garra em gancho
    m.caixa("aco", (0, -0.25, 0.05), (0.03, 0.05, 0.3), arred=0.015)
    for s in (-1, 1):
        m.cone("aco", (s * 0.1, -0.2, 0.08), (s * 0.13, -0.33, 0.2), 0.035, 0.024)
        cabo(m, "aco", [V(s * 0.13, -0.33, 0.2), V(s * 0.13, -0.38, 0.12), V(s * 0.13, -0.35, 0.03)], 0.02, 0.006)
        cabo(m, "aco", [V(s * 0.13, -0.33, 0.2), V(s * 0.13, -0.39, 0.27), V(s * 0.13, -0.36, 0.33)], 0.016, 0.005)
        # ombros
        cil(m, "aco", (s * 0.16, 0.1, -0.1), (s * 0.3, 0.1, -0.1), 0.07, arred=0.02)
    # chaminé nas costas, com brasa na boca
    cil(m, "aco", (0, 0.18, 0.2), (0, 0.38, 0.36), 0.05, arred=0.01)
    cil(m, "brasa", (0, 0.36, 0.34), (0, 0.395, 0.375), 0.036)
    anel(m, "cobre", V(0, 0.37, 0.355), V(0, 0.8, 0.6), 0.052, 0.012)
    # ---- cabeça: crânio de lanterna, olho de farol, bico-alicate, crista
    m = q.em("cabeca")
    m.cone("borracha", (0, 0.03, -0.36), (0, 0.07, -0.6), 0.1, 0.09)
    for i in range(3):
        anel(m, "borracha", V(0, 0.04 + 0.012 * i, -0.42 - 0.06 * i), V(0, 0.15, -1), 0.098, 0.018)
    cil(m, "tinta", (0, 0.08, -0.55), (0, 0.1, -0.83), 0.15, arred=0.045)
    lampada(m, (0, 0.105, -0.84), (0, 0, -1), 0.105, prof=0.06, casco="aco", viseira=True)
    lamina(m, "aco", (0, 0.01, -0.74), (0, -0.05, -1.14), 0.075, 0.032, (1, 0, 0))
    lamina(m, "aco", (0, -0.06, -0.72), (0, -0.11, -1.02), 0.055, 0.028, (1, 0, 0))
    cil(m, "cromo", (-0.065, -0.025, -0.73), (0.065, -0.025, -0.73), 0.032)
    for s in (-1, 1):
        lamina(m, "tinta2", (s * 0.05, 0.2, -0.66), (s * 0.1, 0.4, -0.36), 0.05, 0.016, (0, 0, 1))
        lamina(m, "tinta2", (s * 0.03, 0.22, -0.58), (s * 0.05, 0.34, -0.3), 0.035, 0.014, (0, 0, 1))
    # ---- asas
    asa_chispim(q.em("asa_d"), 1, Hd)
    asa_chispim(q.em("asa_e"), -1, He)
    # ---- cauda de três lâminas
    m = q.em("cauda")
    cil(m, "aco", (0, 0.02, 0.42), (0, 0.02, 0.58), 0.06, arred=0.02)
    for a in (-28, 0, 28):
        d = girar(V(0, 0.12, 1), V(0, 1, 0), a)
        lamina(m, "tinta2" if a == 0 else "tinta", (0, 0.03, 0.5), V(0, 0.03, 0.5) + nz(d) * (0.72 if a == 0 else 0.6),
               0.1, 0.026, (0, 1, 0))
    q.alvo = {"corpo": 2200, "cabeca": 900, "asa_d": 800, "asa_e": 800, "cauda": 400}
    return q


# =============================================================================
#  2. FERROLHO — catador de sucata de seis patas magnéticas
# =============================================================================
FER_PERNAS = (("f", -0.78), ("m", 0.06), ("t", 0.88))


def ferrolho():
    q = Maquina("ferrolho", passo=0.022, duro=32.0, escala_ao=1.0)
    q.osso("raiz", None, (0, 0, 0))
    q.osso("corpo", "raiz", (0, 1.25, 0))
    q.osso("casco", "corpo", (0, 1.5, 0.2))
    q.osso("viseira", "corpo", (0, 1.55, -1.05))
    q.osso("cabeca", "corpo", (0, 1.1, -1.3))
    q.osso("cesto", "casco", (0, 2.05, 0.55))
    # ---- chassi (barriga) e núcleo
    m = q.em("corpo")
    m.caixa("aco", (0, 1.02, 0.05), (0.62, 0.2, 1.15), arred=0.1)
    m.caixa("tinta", (0, 1.22, 0.05), (0.7, 0.12, 1.22), arred=0.06)
    # radiadores dos lados (aletas sobre a luz do núcleo)
    for s in (-1, 1):
        m.caixa("luz", (s * 0.64, 1.0, 0.1), (0.04, 0.1, 0.55), arred=0.02)
        for i in range(9):
            z = -0.38 + i * 0.12
            m.caixa("aco", (s * 0.68, 1.0, z), (0.04, 0.14, 0.018), arred=0.008)
        # quadris das patas
        for _, z in FER_PERNAS:
            cil(m, "aco", (s * 0.6, 1.13, z), (s * 0.82, 1.13, z), 0.16, arred=0.04)
            anel(m, "cobre", V(s * 0.8, 1.13, z), V(1, 0, 0), 0.16, 0.025)
    # pescoço sanfonado até a cabeça
    m.cone("borracha", (0, 1.1, -0.9), (0, 1.1, -1.25), 0.24, 0.2)
    for i in range(4):
        anel(m, "borracha", V(0, 1.1, -0.95 - i * 0.08), V(0, 0, -1), 0.235 - 0.01 * i, 0.03)
    # ombros dos braços
    for s in (-1, 1):
        cil(m, "aco", (s * 0.3, 0.92, -1.0), (s * 0.55, 0.92, -1.05), 0.12, arred=0.03)
    # ---- casco: quatro placas arqueadas que se sobrepõem, bordas rebitadas
    m = q.em("casco")
    placas = [(-0.62, 0.92, 0.9, 0.5), (-0.08, 1.0, 0.98, 0.48), (0.46, 1.02, 1.0, 0.48), (0.98, 0.95, 0.9, 0.44)]
    for i, (zc, rx, ry, rz) in enumerate(placas):
        yc = 1.18 + 0.02 * i
        m.elipsoide("tinta", (0, yc, zc), (rx, ry, rz), op=TEMP_INICIO)
        m.elipsoide("tinta", (0, yc - 0.02, zc + 0.02), (rx - 0.07, ry - 0.07, rz + 0.1), op=TEMP_SUBTRAIR)
        m.plano("tinta", V(0, -1, 0), V(0, 1.2, 0), op=TEMP_INTERSECTAR)
        m.gravar("tinta")
        # borda dianteira dobrada e rebitada
        pts = arco_pts(V(0, yc, zc - rz * 0.86), V(1, 0, 0), V(0, 1, 0), rx * 0.5, ry * 0.5, 0.0, math.pi, 13)
        m.toro_eli("aco", V(0, yc, zc - rz * 0.86), rx * 0.505, ry * 0.505, 0.03, rot=base_y(V(0, 0, 1), V(1, 0, 0)))
        rebites(m, "cobre", [p + V(0, 0, -0.03) for p in pts[1:-1]], 0.028)
    # placa de trás: lanterna vermelha
    for s in (-1, 1):
        lampada(m, (s * 0.38, 1.35, 1.38), (0, 0, 1), 0.07, prof=0.06, casco="aco", lente="pisca", viseira=False)
    # ---- viseira zebrada (fecha sobre a cabeça)
    m = q.em("viseira")
    m.elipsoide("zebra", (0, 1.15, -1.02), (0.66, 0.62, 0.52), op=TEMP_INICIO)
    m.elipsoide("zebra", (0, 1.13, -0.98), (0.59, 0.55, 0.5), op=TEMP_SUBTRAIR)
    m.plano("zebra", V(0, -1, 0), V(0, 1.3, 0), op=TEMP_INTERSECTAR)
    m.plano("zebra", V(0, 0, 1), V(0, 0, -0.9), op=TEMP_INTERSECTAR)
    m.gravar("zebra")
    for s in (-1, 1):
        cil(m, "aco", (s * 0.6, 1.4, -1.05), (s * 0.7, 1.4, -1.05), 0.07, arred=0.02)
    rebites(m, "cobre", arco_pts(V(0, 1.3, -1.44), V(1, 0, 0), V(0, 1, 0), 0.5, 0.42, 0.25, math.pi - 0.25, 9), 0.026)
    # ---- cabeça: lente grande com diafragma, antenas de chicote
    m = q.em("cabeca")
    cil(m, "tinta2", (0, 1.1, -1.2), (0, 1.1, -1.62), 0.3, arred=0.06)
    anel(m, "aco", V(0, 1.1, -1.64), V(0, 0, -1), 0.27, 0.045)
    m.elipsoide("luz", (0, 1.1, -1.62), (0.2, 0.2, 0.08))
    for i in range(6):
        a = 2 * math.pi * i / 6
        d = V(math.cos(a), math.sin(a), 0)
        placa(m, "aco", V(0, 1.1, -1.66) + d * 0.2, (0.06, 0.01, 0.045), V(0, 0, -1), girar(d, V(0, 0, 1), 60), arred=0.006)
    for s in (-1, 1):
        cil(m, "aco", (s * 0.18, 1.36, -1.3), (s * 0.18, 1.46, -1.3), 0.04)
        cabo(m, "aco", [V(s * 0.18, 1.46, -1.3), V(s * 0.24, 1.85, -1.1), V(s * 0.32, 2.3, -0.7)], 0.02, 0.008)
        m.esfera("pisca", (s * 0.32, 2.3, -0.7), 0.035)
        # olhos de apoio (pequenos)
        lampada(m, (s * 0.22, 0.92, -1.56), (s * 0.3, -0.2, -1), 0.045, prof=0.04, viseira=False)
    # ---- cesto de sucata nas costas
    m = q.em("cesto")
    for (x, z) in ((-0.45, 0.2), (0.45, 0.2), (-0.45, 0.95), (0.45, 0.95)):
        cil(m, "aco", (x, 1.92, z), (x, 2.55, z), 0.028)
    for y in (2.0, 2.55):
        for (a, b) in (((-0.45, 0.2), (0.45, 0.2)), ((0.45, 0.2), (0.45, 0.95)), ((0.45, 0.95), (-0.45, 0.95)),
                       ((-0.45, 0.95), (-0.45, 0.2))):
            cil(m, "aco", (a[0], y, a[1]), (b[0], y, b[1]), 0.026)
    for x in (-0.22, 0.0, 0.22):
        cil(m, "aco", (x, 2.0, 0.2), (x, 2.55, 0.2), 0.016)
        cil(m, "aco", (x, 2.0, 0.95), (x, 2.55, 0.95), 0.016)
    for z in (0.45, 0.7):
        cil(m, "aco", (-0.45, 2.0, z), (-0.45, 2.55, z), 0.016)
        cil(m, "aco", (0.45, 2.0, z), (0.45, 2.55, z), 0.016)
    # sucata dentro: engrenagem, canos, chapa torta, volante de registro
    engrenagem(m, "tinta3", V(-0.12, 2.38, 0.55), V(0.3, 0.2, 1), 0.3, 11, 0.07, 0.08)
    cil(m, "cobre", (0.05, 2.1, 0.3), (0.32, 2.62, 0.82), 0.07, arred=0.01)
    cil(m, "tinta2", (-0.3, 2.15, 0.85), (0.2, 2.35, 0.32), 0.06)
    placa(m, "tinta3", V(0.18, 2.45, 0.6), (0.22, 0.015, 0.16), V(0.5, 1, 0.3), V(1, 0, 0.2), arred=0.01)
    c = V(-0.2, 2.6, 0.38)
    anel(m, "pisca", c, V(0.2, 1, 0.1), 0.15, 0.022)
    for i in range(3):
        a = 2 * math.pi * i / 3
        cil(m, "aco", c, c + girar(V(0.14, 0, 0), V(0, 1, 0), math.degrees(a)), 0.016)
    # ---- braços de pinça
    for s, ln in ((1, "d"), (-1, "e")):
        S, E, W = V(s * 0.5, 0.92, -1.05), V(s * 0.78, 0.72, -1.72), V(s * 0.6, 0.5, -2.3)
        q.osso("braco_" + ln, "corpo", S)
        q.osso("antebraco_" + ln, "braco_" + ln, E)
        q.osso("garra_" + ln, "antebraco_" + ln, W)
        q.osso("dedo_" + ln + "a", "garra_" + ln, W + V(s * 0.08, 0.05, -0.12))
        q.osso("dedo_" + ln + "b", "garra_" + ln, W + V(-s * 0.08, -0.05, -0.12))
        m = q.em("braco_" + ln)
        viga(m, "tinta", S, E, 0.18, 0.22, cima=(0, 1, 0), arred=0.05)
        pistao(m, S + V(0, 0.16, 0.05), E + V(0, 0.16, 0.12), 0.05)
        cil(m, "aco", E - V(s * 0.14, 0, 0), E + V(s * 0.14, 0, 0), 0.11, arred=0.03)
        m = q.em("antebraco_" + ln)
        viga(m, "aco", E, W, 0.13, 0.15, arred=0.04)
        cil(m, "borracha", E + V(0, -0.12, -0.05), W + V(0, -0.1, 0.05), 0.03)
        m = q.em("garra_" + ln)
        cil(m, "tinta2", W - V(s * 0.1, 0, 0), W + V(s * 0.1, 0, 0), 0.1, arred=0.03)
        m.caixa("aco", W + V(0, 0, -0.1), (0.12, 0.08, 0.1), arred=0.03)
        for dd, sy in (("a", 1), ("b", -1)):
            m = q.em("dedo_" + ln + dd)
            base = W + V(s * 0.08 * sy, 0.05 * sy, -0.12)
            cabo(m, "cromo", [base, base + V(s * 0.06 * sy, 0.1 * sy, -0.22), base + V(0, 0.07 * sy, -0.42)], 0.04, 0.012)
    # ---- seis patas: fêmur que sobe, tíbia até a sapata magnética
    for s, ln in ((1, "d"), (-1, "e")):
        for par, z in FER_PERNAS:
            ab = 0.18 if par == "f" else (-0.18 if par == "t" else 0.0)
            H, K, A = V(s * 0.82, 1.13, z), V(s * 1.55, 1.55, z + ab * 0.6), V(s * 1.8, 0.24, z + ab)
            nm = par + ln
            q.osso("coxa_" + nm, "corpo", H)
            q.osso("canela_" + nm, "coxa_" + nm, K)
            q.osso("pe_" + nm, "canela_" + nm, A)
            m = q.em("coxa_" + nm)
            viga(m, "tinta", H, K, 0.2, 0.24, cima=(0, 1, 0), arred=0.06)
            pistao(m, H + V(0, -0.15, 0.08 * s), K + V(-s * 0.12, -0.14, 0), 0.05, pino=V(0, 0, 1))
            cil(m, "aco", K - V(0, 0, 0.17), K + V(0, 0, 0.17), 0.14, arred=0.04)
            anel(m, "zebra", K, V(0, 0, 1), 0.145, 0.03)
            m = q.em("canela_" + nm)
            d = nz(A - K)
            m.cone("aco", K, A + d * 0.05, 0.12, 0.075)
            placa(m, "tinta2", K + (A - K) * 0.3 + V(s * 0.08, 0, 0), (0.28, 0.02, 0.1), V(s, 0.2, 0), d, arred=0.02)
            cil(m, "borracha", K + V(0, -0.05, -0.1), A + V(0, 0.1, -0.08), 0.025)
            m = q.em("pe_" + nm)
            cil(m, "aco", A, A + V(0, -0.14, 0), 0.08)
            m.cilindro("aco", A + V(0, -0.18, 0), 0.06, 0.26, arred=0.03)
            anel(m, "cobre", A + V(0, -0.1, 0), V(0, 1, 0), 0.2, 0.045)
            anel(m, "luz", A + V(0, -0.215, 0), V(0, 1, 0), 0.24, 0.02)
    q.alvo = {"corpo": 4500, "casco": 5000, "viseira": 1400, "cabeca": 2600, "cesto": 2200}
    q.alvo_padrao = 450
    return q


# =============================================================================
#  3. ESCUMEIRO — patinador do lago de metal derretido
# =============================================================================
ESC_PERNAS = (("f", (0.75, 1.15, -1.0), (1.9, 2.0, -2.3), (2.4, 0.16, -3.3)),
              ("m", (0.95, 1.25, -0.15), (3.6, 3.3, -0.7), (7.6, 0.16, 0.2)),
              ("t", (0.85, 1.2, 0.85), (3.0, 2.8, 2.7), (5.4, 0.16, 5.9)))


def escumeiro():
    q = Maquina("escumeiro", passo=0.04, duro=32.0, escala_ao=1.4)
    q.osso("raiz", None, (0, 0, 0))
    q.osso("corpo", "raiz", (0, 1.2, 0))
    q.osso("cabeca", "corpo", (0, 1.95, -0.55))
    q.osso("ancinho", "corpo", (0, 1.05, -1.3))
    m = q.em("corpo")
    # cadinho: panela larga, fundo que afina, costuras em brasa
    m.cone("tinta", (0, 0.5, 0), (0, 1.15, 0), 1.0, 1.36)
    m.cilindro("tinta", (0, 1.38, 0), 0.26, 1.38, arred=0.12)
    m.cilindro("tinta", (0, 1.72, 0), 0.1, 1.3, arred=0.05, op=SUBTRAIR)
    anel(m, "cobre", V(0, 1.62, 0), V(0, 1, 0), 1.36, 0.1)
    for y, R in ((0.86, 1.19), (1.18, 1.37)):
        anel(m, "brasa", V(0, y, 0), V(0, 1, 0), R, 0.05)
    m.elipsoide("brasa", (0, 0.52, 0), (0.92, 0.2, 0.92))
    # chapas de reforço rebitadas em volta
    for i in range(10):
        a = 2 * math.pi * (i + 0.5) / 10
        d = V(math.sin(a), 0, math.cos(a))
        placa(m, "tinta2", V(0, 1.05, 0) + d * 1.3, (0.28, 0.03, 0.16), d + V(0, -0.25, 0), V(0, 1, 0), arred=0.02)
        rebites(m, "aco", [V(0, 0.86, 0) + d * 1.24 + V(0, dy, 0) for dy in (0.06, 0.32)], 0.035)
    # convés: grade e quatro escapes atrás
    m.cilindro("aco", (0, 1.6, 0.2), 0.04, 0.9, arred=0.02)
    for i in range(7):
        z = -0.4 + i * 0.16 + 0.2
        viga(m, "aco", (-0.75, 1.66, z), (0.75, 1.66, z), 0.04, 0.05)
    for s in (-1, 1):
        for x in (0.35, 0.7):
            cil(m, "aco", (s * x, 1.4, 0.95), (s * x * 1.05, 2.55, 1.2), 0.09, arred=0.02)
            cil(m, "brasa", (s * x * 1.05, 2.5, 1.19), (s * x * 1.06, 2.6, 1.22), 0.065)
            anel(m, "cobre", V(s * x * 1.05, 2.45, 1.19), V(0, 1, 0.2), 0.095, 0.02)
        # quadris
        for _, H, _, _ in ESC_PERNAS:
            P = V(s * H[0], H[1], H[2])
            cil(m, "aco", P - V(s * 0.3, 0, 0), P + V(s * 0.12, 0, 0), 0.2, arred=0.05)
    # ---- cabeça: torre baixa com quatro olhos e antenas
    m = q.em("cabeca")
    m.elipsoide("tinta", (0, 1.95, -0.5), (0.55, 0.34, 0.6))
    m.caixa("aco", (0, 1.82, -0.5), (0.58, 0.06, 0.62), arred=0.03)
    for i, x in enumerate((-0.33, -0.12, 0.12, 0.33)):
        lampada(m, (x, 1.98 + 0.05 * (1 - abs(x) * 2), -1.02 + abs(x) * 0.25), (x * 0.6, -0.1, -1), 0.075, prof=0.08,
                casco="aco", viseira=True)
    for s in (-1, 1):
        cabo(m, "aco", [V(s * 0.3, 2.2, -0.6), V(s * 0.45, 2.75, -0.9), V(s * 0.5, 3.1, -1.4)], 0.03, 0.01)
        m.esfera("pisca", (s * 0.5, 3.1, -1.4), 0.045)
    # ---- ancinho de escumar (lábio + dentes que mergulham no metal)
    m = q.em("ancinho")
    viga(m, "aco", (-0.95, 1.05, -1.35), (0.95, 1.05, -1.35), 0.16, 0.2, arred=0.04)
    placa(m, "tinta2", V(0, 1.0, -1.6), (0.9, 0.03, 0.3), V(0, 1, -0.4), V(1, 0, 0), arred=0.02)
    for i in range(11):
        x = -0.85 + i * 0.17
        m.cone("aco", (x, 0.95, -1.45), (x, 0.3, -1.9), 0.04, 0.015)
    for s in (-1, 1):
        cil(m, "aco", (s * 0.95, 1.05, -1.35), (s * 0.95, 1.05, -1.0), 0.07)
    # ---- seis pernas finas com esquis refratários
    for s, ln in ((1, "d"), (-1, "e")):
        for par, H, K, A in ESC_PERNAS:
            H, K, A = V(s * H[0], H[1], H[2]), V(s * K[0], K[1], K[2]), V(s * A[0], A[1], A[2])
            nm = par + ln
            q.osso("coxa_" + nm, "corpo", H)
            q.osso("canela_" + nm, "coxa_" + nm, K)
            q.osso("pe_" + nm, "canela_" + nm, A)
            m = q.em("coxa_" + nm)
            m.cone("tinta", H, K, 0.15, 0.11)
            pistao(m, H + nz(K - H) * 0.25 + V(0, 0.18, 0), K + V(0, 0.15, 0) - nz(K - H) * 0.15, 0.06)
            m.esfera("aco", K, 0.17)
            cil(m, "cromo", K - V(0, 0, 0.22), K + V(0, 0, 0.22), 0.08)
            m = q.em("canela_" + nm)
            L = np.linalg.norm(A - K)
            n = max(3, int(L / 0.9))
            pts = [K + (A - K) * (i / n) for i in range(n + 1)]
            m.cone("aco", K, A + V(0, 0.15, 0), 0.1, 0.055)
            for i in range(1, n):
                anel(m, "cobre" if i % 2 else "tinta2", pts[i], A - K, 0.1 - 0.045 * i / n, 0.022)
            m = q.em("pe_" + nm)
            d = nz(V(A[0], 0, A[2]) - V(H[0], 0, H[2]))
            cil(m, "aco", A + V(0, 0.18, 0), A + V(0, 0.02, 0), 0.06)
            m.elipsoide("ceramica", A + V(0, -0.02, 0) + d * 0.15, (0.22, 0.1, 0.7), rot=base_y(V(0, 1, 0), np.cross(V(0, 1, 0), d)))
            m.elipsoide("brasa", A + V(0, -0.11, 0) + d * 0.15, (0.17, 0.05, 0.6), rot=base_y(V(0, 1, 0), np.cross(V(0, 1, 0), d)))
    q.alvo = {"corpo": 8000, "cabeca": 2600, "ancinho": 1400}
    q.alvo_padrao = 500
    return q


# =============================================================================
#  4. VIGIA — drone de propaganda do império
# =============================================================================
def vigia():
    q = Maquina("vigia", passo=0.022, duro=32.0, escala_ao=1.0)
    q.osso("corpo", None, (0, 0, 0))
    q.osso("holofote", "corpo", (0, -0.05, -0.95))
    q.osso("helice_d", "corpo", (1.25, 0.12, 0.15))
    q.osso("helice_e", "corpo", (-1.25, 0.12, 0.15))
    q.osso("estandarte", "corpo", (0, -0.62, 0.45))
    m = q.em("corpo")
    # cápsula blindada com placas em quilha e frisos de latão
    m.elipsoide("tinta", (0, 0, 0.1), (0.62, 0.5, 1.05))
    for s in (-1, 1):
        placa(m, "tinta2", V(s * 0.45, 0.22, 0.15), (0.75, 0.04, 0.26), V(s, 0.9, 0), V(0, 0, 1), arred=0.03)
        placa(m, "tinta2", V(s * 0.52, -0.18, 0.2), (0.7, 0.04, 0.22), V(s, -0.5, 0), V(0, 0, 1), arred=0.03)
        # braços dos dutos
        viga(m, "aco", (s * 0.5, 0.1, 0.15), (s * 0.82, 0.12, 0.15), 0.18, 0.12, arred=0.03)
        # duto do rotor
        anel(m, "tinta", V(s * 1.25, 0.12, 0.15), V(0, 1, 0), 0.62, 0.1)
        m.cilindro("tinta", (s * 1.25, 0.12, 0.15), 0.16, 0.72, arred=0.06, op=TEMP_INICIO)
        m.cilindro("tinta", (s * 1.25, 0.12, 0.15), 0.3, 0.6, op=TEMP_SUBTRAIR)
        m.gravar("tinta")
        anel(m, "cobre", V(s * 1.25, 0.28, 0.15), V(0, 1, 0), 0.72, 0.025)
        for k in range(3):
            a = 2 * math.pi * k / 3 + 0.5
            d = V(math.cos(a), 0, math.sin(a))
            viga(m, "aco", V(s * 1.25, 0.1, 0.15), V(s * 1.25, 0.1, 0.15) + d * 0.62, 0.04, 0.03)
        m.cilindro("aco", (s * 1.25, 0.08, 0.15), 0.08, 0.1, arred=0.02)
        # lanternas laterais
        lampada(m, (s * 0.6, -0.05, -0.45), (s * 0.4, 0, -1), 0.06, prof=0.06, viseira=False, lente="pisca")
    for z in (-0.5, 0.3, 0.8):
        f = math.sqrt(max(1 - ((z - 0.1) / 1.05) ** 2, 0.05))
        m.toro_eli("cobre", (0, 0, z), 0.62 * f + 0.01, 0.5 * f + 0.01, 0.03, rot=base_y(V(0, 0, 1), V(1, 0, 0)))
    # cardã do holofote
    for s in (-1, 1):
        viga(m, "aco", (s * 0.42, 0.0, -0.75), (s * 0.62, -0.05, -1.0), 0.08, 0.14, arred=0.03)
    # alto-falante de corneta (boca para a frente, embaixo)
    m.cone("cobre", (0, -0.42, -0.2), (0, -0.5, -0.85), 0.08, 0.3)
    m.cone("cobre", (0, -0.42, -0.2), (0, -0.5, -0.9), 0.05, 0.26, op=SUBTRAIR)
    # antena com luz que pisca, aletas de cauda
    cil(m, "aco", (0, 0.45, 0.6), (0, 1.15, 0.75), 0.025)
    m.esfera("pisca", (0, 1.17, 0.755), 0.06)
    for s in (-1, 1):
        lamina(m, "tinta2", (s * 0.2, 0.2, 0.95), (s * 0.45, 0.55, 1.45), 0.18, 0.04, (0, 0, 1))
    placa(m, "tinta2", V(0, 0.35, 1.05), (0.4, 0.03, 0.04), V(0, 0, 1), V(0, 1, 0))
    # emblema do império na testa (chapa luminosa)
    placa(m, "vidro", V(0, 0.38, -0.55), (0.2, 0.02, 0.16), V(0, 1, -0.6), V(1, 0, 0), arred=0.02)
    anel(m, "brasa", V(0, 0.41, -0.58), V(0, 1, -0.6), 0.1, 0.02)
    # ---- holofote: tambor com aletas, lente grande, aro
    m = q.em("holofote")
    C = V(0, -0.05, -0.95)
    cil(m, "aco", C + V(0, 0, 0.35), C + V(0, 0, -0.45), 0.48, arred=0.06)
    for i in range(5):
        anel(m, "tinta2", C + V(0, 0, 0.25 - i * 0.12), V(0, 0, 1), 0.5, 0.028)
    m.elipsoide("luz", C + V(0, 0, -0.46), (0.4, 0.4, 0.1))
    anel(m, "cromo", C + V(0, 0, -0.47), V(0, 0, 1), 0.44, 0.05)
    for s in (-1, 1):
        cil(m, "cromo", C + V(s * 0.45, 0, 0), C + V(s * 0.66, 0, 0), 0.07)
    # ---- rotores
    for s, ln in ((1, "d"), (-1, "e")):
        m = q.em("helice_" + ln)
        P = V(s * 1.25, 0.12, 0.15)
        m.cilindro("cromo", P, 0.07, 0.09, arred=0.02)
        for k in range(5):
            a = 2 * math.pi * k / 5
            d = V(math.cos(a), 0, math.sin(a))
            t = np.cross(V(0, 1, 0), d)
            placa(m, "aco", P + d * 0.33, (0.26, 0.012, 0.075), girar(V(0, 1, 0), d, 22 * s), d, arred=0.01)
    # ---- estandarte pendurado (placa com o emblema aceso)
    m = q.em("estandarte")
    T = V(0, -0.62, 0.45)
    cil(m, "aco", T + V(-0.55, 0, 0), T + V(0.55, 0, 0), 0.035)
    for s in (-1, 1):
        cil(m, "aco", T + V(s * 0.5, 0, 0), T + V(s * 0.5, -1.55, 0), 0.025)
    m.caixa("vidro", T + V(0, -0.8, 0), (0.5, 0.72, 0.025), arred=0.01)
    anel(m, "brasa", T + V(0, -0.72, -0.03), V(0, 0, 1), 0.28, 0.035)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = V(math.cos(a), math.sin(a), 0)
        placa(m, "brasa", T + V(0, -0.72, -0.03) + d * 0.35, (0.045, 0.02, 0.06), V(0, 0, -1), d, arred=0.008)
    m.caixa("brasa", T + V(0, -0.72, -0.035), (0.035, 0.18, 0.02))
    m.caixa("brasa", T + V(0, -0.72, -0.035), (0.18, 0.035, 0.02))
    m.caixa("brasa", T + V(0, -1.38, -0.035), (0.4, 0.03, 0.02))
    q.alvo = {"corpo": 9000, "holofote": 2500, "helice_d": 700, "helice_e": 700, "estandarte": 1500}
    return q


# =============================================================================
#  5. GUINDARRÃO — o pórtico de estiva que ficou selvagem (colosso)
# =============================================================================
GUI_PERNAS = (("f", -16.0), ("m", 0.0), ("t", 16.0))
GUI_X_QUADRIL = 34.0
GUI_Y_QUADRIL = 49.0


def guindarrao():
    q = Maquina("guindarrao", passo=0.11, duro=32.0, escala_ao=6.0)
    q.osso("raiz", None, (0, 0, 0))
    q.osso("corpo", "raiz", (0, 50, 0))
    q.osso("casa", "corpo", (0, 54, 1))
    q.osso("pescoco0", "casa", (0, 60, -7.5))
    q.osso("pescoco1", "pescoco0", (0, 62.5, -24))
    q.osso("cabeca", "pescoco1", (0, 60, -38))
    q.osso("mandibula_a", "cabeca", (0, 46.6, -38.3))
    q.osso("mandibula_b", "cabeca", (0, 46.6, -37.7))
    q.osso("cauda", "casa", (0, 57, 9))
    for i, x in enumerate((-17.0, 0.5, 17.0)):
        q.osso("carga%d" % i, "corpo", (x, 47.0, 0))
    # ---- corpo: duas vigas-caixão transversais e as cabeceiras dos lados
    for zg in (-8.5, 8.5):
        m = q.em("corpo", "viga%d" % (zg > 0))
        m.caixa("tinta", (0, 50.5, zg), (GUI_X_QUADRIL + 1.0, 3.0, 1.5), arred=0.25)
        # nervuras de alma e mesa de cima
        for i in range(-10, 11):
            x = i * 3.2
            for sz in (-1, 1):
                m.caixa("tinta", (x, 50.5, zg + sz * 1.55), (0.12, 2.7, 0.12), arred=0.04)
        m.caixa("aco", (0, 53.6, zg), (GUI_X_QUADRIL + 1.3, 0.2, 1.9), arred=0.06)
        m.caixa("aco", (0, 47.4, zg), (GUI_X_QUADRIL + 1.1, 0.18, 1.7), arred=0.06)
        # trilhos do carro em cima
        for sz in (-1, 1):
            m.caixa("cromo", (0, 53.88, zg + sz * 1.2), (GUI_X_QUADRIL, 0.1, 0.12))
        # faixas zebradas nas pontas
        for sx in (-1, 1):
            m.caixa("zebra", (sx * (GUI_X_QUADRIL - 2.0), 50.5, zg), (2.0, 3.05, 1.55), arred=0.2)
    for sx in (-1, 1):
        # cabeceira (viga ao longo de Z que segura as três pernas)
        m = q.em("corpo", "cab%d" % (sx > 0))
        m.caixa("tinta", (sx * GUI_X_QUADRIL, 50.0, 0), (2.0, 3.4, 20.5), arred=0.3)
        m.caixa("aco", (sx * GUI_X_QUADRIL, 53.6, 0), (2.3, 0.25, 20.8), arred=0.08)
        for z in np.arange(-19.0, 19.5, 2.8):
            m.caixa("tinta", (sx * (GUI_X_QUADRIL + 2.05), 50.0, z), (0.12, 3.0, 0.12), arred=0.04)
        # escada e guarda-corpo em cima da cabeceira
        for z in np.arange(-19.0, 19.5, 2.5):
            cil(m, "zebra", (sx * (GUI_X_QUADRIL + 1.8), 53.8, z), (sx * (GUI_X_QUADRIL + 1.8), 55.0, z), 0.06)
        cil(m, "zebra", (sx * (GUI_X_QUADRIL + 1.8), 55.0, -19.5), (sx * (GUI_X_QUADRIL + 1.8), 55.0, 19.5), 0.07)
        # quadris das pernas (rótulas)
        for _, z in GUI_PERNAS:
            cil(m, "aco", (sx * (GUI_X_QUADRIL - 1.2), GUI_Y_QUADRIL, z), (sx * (GUI_X_QUADRIL + 2.9), GUI_Y_QUADRIL, z), 1.25, arred=0.25)
            anel(m, "cobre", V(sx * (GUI_X_QUADRIL + 2.6), GUI_Y_QUADRIL, z), V(1, 0, 0), 1.25, 0.18)
            lampada(m, (sx * (GUI_X_QUADRIL + 2.4), 52.4, z + 2.5), (sx, 0, 0), 0.35, prof=0.5, lente="pisca", viseira=False)
        # mangueiras grossas descendo da cabeceira para as pernas
        for _, z in GUI_PERNAS:
            cabo(m, "borracha", [V(sx * (GUI_X_QUADRIL + 1.5), 52.0, z + 3.0), V(sx * (GUI_X_QUADRIL + 3.4), 50.5, z + 2.6),
                                 V(sx * (GUI_X_QUADRIL + 4.0), 47.0, z + 1.8)], 0.22)
    # carros de içamento correndo nas vigas (de onde pendem os cabos)
    m = q.em("corpo", "carros")
    for x in (-17.0, 0.5, 17.0):
        m.caixa("tinta2", (x, 54.6, 0), (2.2, 0.9, 10.2), arred=0.2)
        for zg in (-8.5, 8.5):
            for sx in (-1, 1):
                cil(m, "aco", (x + sx * 1.6, 54.2, zg - 1.45), (x + sx * 1.6, 54.2, zg + 1.45), 0.45)
        for sz in (-1, 1):
            cil(m, "aco", (x - 1.3, 54.0, sz * 0.9), (x + 1.3, 54.0, sz * 0.9), 0.55, arred=0.1)
    # ---- casa de máquinas (tórax) com chaminés, venezianas e janelas acesas
    m = q.em("casa")
    m.caixa("tinta", (0, 57.5, 1.0), (8.5, 3.6, 7.8), arred=0.35)
    m.caixa("tinta2", (0, 61.4, 1.0), (8.9, 0.35, 8.2), arred=0.15)
    m.caixa("tinta", (0, 62.1, 1.0), (7.6, 0.6, 7.0), arred=0.3)
    for sx in (-1, 1):
        for i in range(5):
            z = -4.5 + i * 2.3
            m.caixa("vidro", (sx * 8.45, 58.4, z), (0.15, 1.2, 0.75), arred=0.08)
            m.caixa("aco", (sx * 8.6, 59.75, z), (0.25, 0.12, 0.95), arred=0.04)
        for j in range(6):
            m.caixa("aco", (sx * 8.55, 55.0 + j * 0.32, 5.6), (0.12, 0.05, 1.6), arred=0.02,
                    rot=base_y(V(sx * 0.6, 1, 0), V(0, 0, 1)))
    for x in np.arange(-7.0, 7.5, 1.4):
        m.caixa("aco", (x, 57.0, -6.85), (0.5, 2.5, 0.12), arred=0.04)
    m.caixa("vidro", (0, 58.6, -6.9), (5.5, 0.9, 0.2), arred=0.1)
    for sx in (-1, 1):
        cil(m, "aco", (sx * 4.5, 62.5, 6.2), (sx * 4.5, 69.0, 6.6), 0.9, arred=0.15)
        for y in (64.0, 66.5):
            anel(m, "cobre", V(sx * 4.5, y, 6.4), V(0, 1, 0.06), 0.92, 0.12)
        cil(m, "brasa", (sx * 4.5, 68.9, 6.6), (sx * 4.5, 69.2, 6.62), 0.7)
    # cavalete (A) da lança e polias
    for sx in (-1, 1):
        cil(m, "tinta2", (sx * 3.2, 62.5, -2.5), (sx * 1.0, 70.5, -4.5), 0.42, arred=0.1)
        cil(m, "tinta2", (sx * 3.2, 62.5, -6.8), (sx * 1.0, 70.5, -4.5), 0.42, arred=0.1)
    cil(m, "aco", (-1.4, 70.5, -4.5), (1.4, 70.5, -4.5), 0.9, arred=0.15)
    lampada(m, (0, 71.6, -4.5), (0, 1, 0), 0.3, prof=0.3, lente="pisca", viseira=False, cima=(0, 0, 1))
    # dobradiça da lança
    cil(m, "aco", (-2.6, 60.0, -7.5), (2.6, 60.0, -7.5), 0.85, arred=0.15)
    # ---- lança (pescoço) em dois lances de treliça
    m = q.em("pescoco0")
    a, b = V(0, 60.0, -7.5), V(0, 62.5, -24.0)
    trelica(m, a + V(0, 0, -0.5), b, 3.6, 3.0, 2.8, 2.4, n=7, rb=0.26, rd=0.13, banzo="tinta", diag="tinta")
    cabo(m, "aco", [V(-0.9, 70.4, -4.8), V(-0.9, 64.0, -23.8)], 0.11)
    cabo(m, "aco", [V(0.9, 70.4, -4.8), V(0.9, 64.0, -23.8)], 0.11)
    cil(m, "aco", (-1.8, 62.5, -24.0), (1.8, 62.5, -24.0), 0.6, arred=0.1)
    m = q.em("pescoco1")
    a, b = V(0, 62.5, -24.0), V(0, 60.0, -38.0)
    trelica(m, a, b, 2.8, 2.4, 2.0, 1.8, n=6, rb=0.22, rd=0.11, banzo="tinta", diag="tinta")
    m.caixa("tinta2", (0, 60.0, -38.6), (1.6, 1.3, 1.4), arred=0.2)
    for sx in (-1, 1):
        cil(m, "aco", (sx * 0.9, 59.0, -39.6), (sx * 0.9, 59.0, -37.6), 0.75, arred=0.1)
    lampada(m, (0, 61.4, -39.5), (0, 0.3, -1), 0.28, prof=0.3, lente="pisca", viseira=False)
    # ---- cabeça: cabos, moitão e a garra de mandíbulas com dois faróis
    m = q.em("cabeca")
    for sx in (-1, 1):
        for sz in (-1, 1):
            cil(m, "aco", (sx * 0.9, 58.6, -38 + sz * 0.6), (sx * 1.3, 49.8, -38 + sz * 1.0), 0.09)
    m.caixa("tinta2", (0, 49.2, -38.0), (1.9, 0.75, 1.5), arred=0.2)
    for sx in (-1, 1):
        cil(m, "aco", (sx * 0.95, 49.9, -38.9), (sx * 0.95, 49.9, -37.1), 0.55, arred=0.1)
    m.caixa("tinta", (0, 47.6, -38.0), (2.6, 0.95, 2.3), arred=0.3)
    m.caixa("zebra", (0, 47.0, -38.0), (2.75, 0.3, 2.45), arred=0.1)
    for sx in (-1, 1):
        lampada(m, (sx * 1.35, 47.8, -40.35), (sx * 0.12, -0.05, -1), 0.55, prof=0.55, casco="aco")
        pistao(m, V(sx * 2.2, 48.4, -39.2), V(sx * 2.4, 46.0, -40.8), 0.16, pino=V(1, 0, 0))
        pistao(m, V(sx * 2.2, 48.4, -36.8), V(sx * 2.4, 46.0, -35.2), 0.16, pino=V(1, 0, 0))
    cil(m, "aco", (-2.7, 46.6, -38.0), (2.7, 46.6, -38.0), 0.32)
    # câmera-focinho
    lampada(m, (0, 47.2, -40.4), (0, -0.2, -1), 0.22, prof=0.3, casco="tinta2", viseira=False)
    # ---- mandíbulas (meias caçambas de mandíbula)
    for nm, sz in (("mandibula_a", -1), ("mandibula_b", 1)):
        m = q.em(nm)
        P = V(0, 46.6, -38.0 + sz * 0.3)
        C = V(0, 46.2, -38.0)
        m.cilindro("tinta", C + V(0, 0, 0), 2.45, 2.45, rot=base_y(V(1, 0, 0), V(0, 1, 0)), op=TEMP_INICIO)
        m.cilindro("tinta", C + V(0, 0, 0), 2.3, 2.25, rot=base_y(V(1, 0, 0), V(0, 1, 0)), op=TEMP_SUBTRAIR)
        m.plano("tinta", V(0, 1, 0), C + V(0, -0.2, 0), op=TEMP_INTERSECTAR)
        m.plano("tinta", V(0, 0, -sz), C, op=TEMP_INTERSECTAR)
        m.gravar("tinta")
        for sx in (-1, 1):
            placa(m, "aco", C + V(sx * 2.42, -1.2, sz * 1.1), (1.3, 0.1, 1.2), V(1, 0, 0), V(0, 0, 1), arred=0.05)
        for i in range(7):
            x = -2.1 + i * 0.7
            m.cone("cromo", (x, 43.9, -38.0 + sz * 0.35), (x, 43.6, -38.0 + sz * 0.02), 0.2, 0.06)
        rebites(m, "aco", [C + V(x, -1.2, sz * 2.42) for x in np.arange(-2.0, 2.1, 0.8)], 0.11)
        cil(m, "aco", P + V(-2.6, 0, 0), P + V(2.6, 0, 0), 0.38)
    # ---- cauda: contrapeso zebrado pendurado no quadro de trás
    m = q.em("cauda")
    for sx in (-1, 1):
        cil(m, "tinta2", (sx * 3.0, 60.0, 8.0), (sx * 2.6, 55.0, 19.0), 0.4, arred=0.1)
        cil(m, "tinta2", (sx * 3.0, 55.0, 8.5), (sx * 2.6, 55.0, 19.0), 0.4, arred=0.1)
    for i in range(4):
        m.caixa("zebra", (0, 53.0 - i * 1.55, 19.5), (3.6, 0.7, 1.8), arred=0.25)
        m.caixa("aco", (0, 53.0 - i * 1.55 - 0.72, 19.5), (3.7, 0.06, 1.85), arred=0.02)
    cil(m, "aco", (-3.2, 55.0, 19.0), (3.2, 55.0, 19.0), 0.45)
    # ---- três contêineres pendurados pelos cabos
    cores = ("tinta3", "tinta2", "tinta3")
    for i, x in enumerate((-17.0, 0.5, 17.0)):
        m = q.em("carga%d" % i)
        topo = 47.0
        for sx in (-1, 1):
            for sz in (-1, 1):
                cil(m, "aco", (x + sx * 0.4, topo, sz * 0.4), (x + sx * 5.2, topo - 3.6, sz * 1.0), 0.07)
        m.caixa("aco", (x, topo - 3.85, 0), (5.9, 0.25, 1.25), arred=0.08)
        cy = topo - 4.1 - 1.3
        cor = cores[i]
        m.caixa(cor, (x, cy, 0), (6.05, 1.3, 1.22), arred=0.05)
        # ondulado das paredes
        for k in range(-14, 15):
            for sz in (-1, 1):
                m.caixa(cor, (x + k * 0.4, cy, sz * 1.24), (0.1, 1.15, 0.05), arred=0.03)
        for sx in (-1, 1):
            m.caixa("aco", (x + sx * 6.02, cy, 0), (0.12, 1.32, 1.27), arred=0.03)
            for sz in (-1, 1):
                m.caixa("aco", (x + sx * 5.95, cy - 1.15, sz * 1.1), (0.22, 0.22, 0.22), arred=0.03)
                m.caixa("aco", (x + sx * 5.95, cy + 1.15, sz * 1.1), (0.22, 0.22, 0.22), arred=0.03)
        for sz in (-1, 1):
            m.caixa("aco", (x, cy - 1.28, sz * 1.18), (6.0, 0.1, 0.08))
            m.caixa("aco", (x, cy + 1.28, sz * 1.18), (6.0, 0.1, 0.08))
        # portas com trancas no fundo (+X)
        for sz in (-1, 1):
            for dz in (-0.35, 0.35):
                cil(m, "cromo", (x + 6.15, cy - 1.1, sz * 0.6 + dz * 0.5), (x + 6.15, cy + 1.1, sz * 0.6 + dz * 0.5), 0.05)
    # ---- seis pernas: coxa-caixão com pistão, joelho de pino, canela de treliça, truque
    for s, ln in ((1, "d"), (-1, "e")):
        for par, z in GUI_PERNAS:
            nm = par + ln
            H = V(s * (GUI_X_QUADRIL + 1.6), GUI_Y_QUADRIL, z)
            K = V(s * (GUI_X_QUADRIL + 6.5), 29.0, z * 1.08)
            A = V(s * (GUI_X_QUADRIL + 4.0), 3.2, z * 1.12)
            q.osso("coxa_" + nm, "corpo", H)
            q.osso("canela_" + nm, "coxa_" + nm, K)
            q.osso("pe_" + nm, "canela_" + nm, A)
            m = q.em("coxa_" + nm)
            d = nz(K - H)
            viga(m, "tinta", H + d * 0.8, K - d * 0.6, 2.0, 2.4, cima=(0, 0, 1), arred=0.25)
            for t in np.linspace(0.12, 0.88, 6):
                P = H + (K - H) * t
                viga(m, "tinta", P - d * 0.1 + V(-s * 0.0, 0, 0), P + d * 0.1, 2.3, 2.7, cima=(0, 0, 1), arred=0.06)
            viga(m, "zebra", H + d * 1.6, H + d * 3.6, 2.15, 2.55, cima=(0, 0, 1), arred=0.2)
            pistao(m, H + V(-s * 0.4, -2.2, 0), K + V(-s * 1.9, 1.6, 0), 0.55, pino=V(0, 0, 1))
            cil(m, "aco", K - V(0, 0, 1.6), K + V(0, 0, 1.6), 1.15, arred=0.2)
            anel(m, "cobre", K + V(0, 0, 1.45), V(0, 0, 1), 1.15, 0.16)
            anel(m, "cobre", K - V(0, 0, 1.45), V(0, 0, 1), 1.15, 0.16)
            cabo(m, "borracha", [H + V(s * 2.0, -1.0, 1.8), (H + K) * 0.5 + V(s * 1.5, 0, 1.6), K + V(s * 0.6, 1.4, 1.4)], 0.2)
            m = q.em("canela_" + nm)
            d = nz(A - K)
            trelica(m, K + d * 0.6, A - d * 3.8, 2.3, 2.3, 1.6, 1.6, n=7, rb=0.22, rd=0.12, cima=(0, 0, 1),
                    banzo="tinta", diag="aco")
            # amortecedor: camisa, fole e haste até o truque
            cil(m, "aco", A - d * 4.4, A - d * 2.4, 0.75, arred=0.15)
            anel(m, "zebra", A - d * 3.8, d, 0.78, 0.12)
            m = q.em("pe_" + nm)
            cil(m, "cromo", A - V(0, 2.6, 0) * -1.0, A, 0.42)
            for i in range(5):
                anel(m, "borracha", A + V(0, 1.6 - i * 0.32, 0), V(0, 1, 0), 0.55, 0.14)
            # truque: viga, duas rodas e sapata
            m.caixa("tinta2", A + V(0, -0.6, 0), (1.3, 0.55, 2.6), arred=0.2)
            for sz in (-1, 1):
                cil(m, "aco", A + V(-0.9, -1.75, sz * 1.6), A + V(0.9, -1.75, sz * 1.6), 1.2, arred=0.2)
                anel(m, "cromo", A + V(0, -1.75, sz * 1.6), V(1, 0, 0), 1.0, 0.12)
                cil(m, "tinta", A + V(-1.0, -1.75, sz * 1.6), A + V(1.0, -1.75, sz * 1.6), 0.4, arred=0.1)
            m.caixa("aco", A + V(0, -2.95, 0), (1.5, 0.25, 3.0), arred=0.1)
            m.caixa("zebra", A + V(0, -0.6, 0), (1.35, 0.25, 2.65), arred=0.1)
    q.alvo = {"corpo|viga0": 5000, "corpo|viga1": 5000, "corpo|cab0": 4800, "corpo|cab1": 4800, "corpo|carros": 4000,
              "casa": 10000, "pescoco0": 6500, "pescoco1": 5000, "cabeca": 6500,
              "mandibula_a": 2000, "mandibula_b": 2000, "cauda": 2800,
              "carga0": 2400, "carga1": 2400, "carga2": 2400}
    q.alvo_padrao = 2300
    q.passo_osso = {"cabeca": 0.07, "mandibula_a": 0.07, "mandibula_b": 0.07, "carga0": 0.08, "carga1": 0.08, "carga2": 0.08}
    return q


ESPECIES = {
    "chispim": chispim,
    "ferrolho": ferrolho,
    "escumeiro": escumeiro,
    "vigia": vigia,
    "guindarrao": guindarrao,
}


def _salvar_cache(nome, q, sup):
    os.makedirs(CACHE, exist_ok=True)
    import json
    d = {"__ossos": json.dumps([dict(nome=o["nome"], pai=o["pai"], pos=list(map(float, o["pos"])),
                                     R=[list(map(float, r)) for r in o["R"]]) for o in q.ossos])}
    for k, s in sup.items():
        for a in ("v", "n", "c", "f", "uv", "uv2", "j", "w"):
            d[k + "|" + a] = s[a]
    np.savez_compressed(os.path.join(CACHE, nome + ".npz"), **d)


def main():
    so = None
    saida = SAIDA
    for a in sys.argv[1:]:
        if a.startswith("--so="):
            so = a[5:].split(",")
        elif a.startswith("--saida="):
            saida = a[8:]
    fs.CACHE = CACHE
    todas = {}
    t0 = time.time()
    for nome, fn in ESPECIES.items():
        dado = None
        if so and nome not in so:
            dado = fs._ler_cache(nome)
        if dado is None:
            print("== " + nome)
            q = fn()
            sup = construir(q)
            _salvar_cache(nome, q, sup)
            dado = fs._ler_cache(nome)
        todas[nome] = dado
        print("  %-10s %6d tri  %d ossos" % (nome, sum(len(s["f"]) for s in dado[1].values()), len(dado[0])))
    os.makedirs(CACHE, exist_ok=True)
    tmp = os.path.join(CACHE, "_saida_tmp.glb")
    fs.exportar_glb(todas, tmp)
    os.replace(tmp, saida)
    print("TOTAL %d triângulos, %.0fs -> %s" % (sum(sum(len(s["f"]) for s in d[1].values()) for d in todas.values()),
                                                time.time() - t0, saida))


if __name__ == "__main__":
    main()

"""
GALÁXIA X — fauna de fundo de Nerídia (o exército vivo do Talassor).

Gera res://modelos3d/mar_fauna.glb. As criaturas passam AO FUNDO da fase do
mar (nunca por cima da nave): baleias ciborgues, tubarões (orgânicos e
ciborgues), arraias-manta gigantes, águas-vivas colossais, lulas gigantes, a
serpente-leviatã do abismo e os peixes dos cardumes (MultiMesh).

Cada criatura sai numa malha só ("<peça>__pal"): os campos (pele, placa,
metal, ouro, luz, olho...) são fundidos e o índice da tinta vai no alfa da cor
do vértice (alfa = 255 - 16 * índice), lido pelo shader FAUNA de
scripts/modelos_mar.gd (uma chamada de desenho por criatura). R = oclusão
gravada, G = convexidade. "<peça>_lod__pal" é a versão leve (de longe).

Superfície dura conforme o corpo: as placas de blindagem são CASCAS do próprio
corpo (offset da pele) recortadas por regiões em z/ângulo, com espessura,
chanfro plano de 45° nas bordas e sulcos cortados a seco. Malha por dual
contouring (dc.py), sem Taubin; normais por ângulo nas peças duras.

Convenções: metros, frente = -Z, cima = +Y, origem no centro do corpo.
Uso:  python mar_fauna.py [--rapido] [--so=baleia_ciborgue,lula...]
"""
import math
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
RAPIDO = "--rapido" in sys.argv
CACHE = os.path.join(AQUI, "_cache_fauna", "rapido" if RAPIDO else "final")
os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(AQUI, "_cache_mar", "numba"))

import numpy as np  # noqa: E402

sys.path.insert(0, AQUI)
import sdf  # noqa: E402
from sdf import Modelo, rot_euler, base_y, SUBTRAIR, INTERSECTAR, UNIR, TEMP_INICIO, TEMP_INTERSECTAR, TEMP_SUBTRAIR  # noqa: E402,F401
import mar  # noqa: E402
from mar import malhar, alcance, gradiente, catmull, unit, perpendicular, MalhaDireta, relevo_rocha  # noqa: E402

FATOR = 1.6 if RAPIDO else 1.0
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "mar_fauna.glb")

# tintas da paleta (o shader FAUNA conhece esta ordem)
SLOTS = {"pele": 0, "placa": 1, "metal": 2, "ouro": 3, "luz": 4, "olho": 5, "pele2": 6, "osso": 7}
# campos que viram cada tinta (cascas e peças auxiliares caem na tinta certa)
TINTA = {"pele": "pele", "pele2": "pele2", "placa": "placa", "orla": "ouro", "ouro": "ouro",
         "cinta": "metal", "metal": "metal", "luz": "luz", "luzc": "luz", "olho": "olho", "osso": "osso"}
DUROS = {"placa": 32, "orla": 30, "cinta": 32, "metal": 32, "ouro": 30, "luz": 35, "luzc": 35, "osso": 40}


def tri(n):
    return int(n / (FATOR * FATOR)) if RAPIDO else int(n)


# =============================================================================
#  Ferramentas
# =============================================================================
def sup(m, campo, o, d, tmax=9.0):
    """Ponto da superfície saindo de o (dentro) na direção d."""
    d = unit(d)
    return np.asarray(o, float) + d * alcance(m, campo, o, d, tmax, n=1200)


def nrm(m, campo, p):
    return gradiente(m, campo, p, 0.02)


def nadadeira(m, campo, pts, n, t, w, k=0.0, op_temp=TEMP_INICIO):
    """Barbatana/lâmina poligonal CONVEXA (pts coplanares, normal n) com
    espessura 2t no miolo e bordas em cunha viva (largura do bisel w): faces
    planas e quinas secas, sem nada de bolha."""
    pts = [np.asarray(p, float) for p in pts]
    n = unit(n)
    c = sum(pts) / len(pts)
    R = max(np.linalg.norm(p - c) for p in pts)
    m.esfera(campo, c, R + t * 2 + 0.05, op=op_temp)
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        e = unit(b - a)
        o = unit(np.cross(e, n))
        if np.dot(o, (a + b) * 0.5 - c) < 0:
            o = -o
        for sg in (1, -1):
            m.plano(campo, unit(o * t + sg * n * w), a, op=TEMP_INTERSECTAR)
    m.plano(campo, n, c + n * t, op=TEMP_INTERSECTAR)
    m.plano(campo, -n, c - n * t, op=TEMP_INTERSECTAR)
    return m.gravar(campo, k)


def normal_poligono(pts):
    a, b, c = (np.asarray(p, float) for p in pts[:3])
    return unit(np.cross(b - a, c - a))


class Perfil:
    """Seção elíptica do corpo ao longo de z: meia-largura a, meia-altura b,
    centro yc. Dá ângulo em volta do eixo (0 = dorso, 90 = lado +X, 180 =
    ventre) e pontos da pele."""

    def __init__(self, tabela):
        t = np.array(tabela, float)
        self.z, self.a, self.b, self.yc = t[:, 0], t[:, 1], t[:, 2], t[:, 3]

    def __call__(self, z):
        return (np.interp(z, self.z, self.a), np.interp(z, self.z, self.b), np.interp(z, self.z, self.yc))

    def ponto(self, z, phi_graus, extra=0.0):
        a, b, yc = self(z)
        f = math.radians(phi_graus)
        return np.array([math.sin(f) * (a + extra), yc + math.cos(f) * (b + extra), z])

    def corpo(self, m, campo, passo=0.7, k=0.8, z0=None, z1=None):
        z0 = self.z[0] + 0.15 if z0 is None else z0
        z1 = self.z[-1] - 0.1 if z1 is None else z1
        for z in np.arange(z0, z1 + 1e-6, passo):
            a, b, yc = self(z)
            m.elipsoide(campo, (0, yc, z), (a, b, passo * 1.6), k=k)


def casca(perfil, feitos, lim=1.0):
    """Relevo que transforma a cópia do corpo (d = distância à pele) em
    peças de superfície dura conformes: placas com espessura, chanfro de 45°
    nas bordas e sulcos secos. feitos: lista de dicts
      z0, z1, f0, f1 (graus; 0 = dorso), t0, t1 (offset da face interna e
      externa a partir da pele), ch (chanfro), sz [(z, larg, prof)],
      sf [(phi, larg, prof)] (sulcos), esp (False: sem espelho em X)."""
    itens = []
    for f in feitos:
        g = dict(ch=0.06, sz=(), sf=(), t0=-0.06)
        g.update(f)
        itens.append(g)

    def fn(pts, d):
        out = np.abs(d) + 0.35
        perto = np.abs(d) < lim
        if not perto.any():
            return out
        P = pts[perto]
        D = d[perto]
        x, y, z = P[:, 0], P[:, 1], P[:, 2]
        _, _, yc = perfil(z)
        ry = y - yc
        phi = np.degrees(np.arctan2(x, ry))
        r = np.hypot(x, ry)
        res = np.full(len(P), 9.0)
        for g in itens:
            sel = (z > g["z0"] - 0.4) & (z < g["z1"] + 0.4)
            if not sel.any():
                continue
            zs, ps, rs, ds = z[sel], phi[sel], r[sel], D[sel]
            a = ds - g["t1"]                      # face externa
            b = -(ds - g["t0"])                   # face interna
            v = np.maximum(a, b)
            dz0 = g["z0"] - zs
            dz1 = zs - g["z1"]
            v = np.maximum(v, np.maximum(dz0, dz1))
            ch = g["ch"]
            v = np.maximum(v, (a + dz0) * 0.7071 + ch)
            v = np.maximum(v, (a + dz1) * 0.7071 + ch)
            if g["f1"] - g["f0"] < 359.0:
                fm = (g["f0"] + g["f1"]) * 0.5
                meia = (g["f1"] - g["f0"]) * 0.5
                lados = [fm] if not g.get("esp", True) or abs(fm) < 1e-6 or g["f0"] < 0 < g["f1"] else [fm, -fm]
                df = None
                for c in lados:
                    dd = (np.abs((ps - c + 180.0) % 360.0 - 180.0) - meia) * np.radians(1.0) * rs
                    df = dd if df is None else np.minimum(df, dd)
                v = np.maximum(v, df)
                v = np.maximum(v, (a + df) * 0.7071 + ch)
            for (zg, w, pr) in g["sz"]:
                gz = np.maximum(np.abs(zs - zg) - w * 0.5, -(a + pr))
                v = np.maximum(v, -gz)
            for (fg, w, pr) in g["sf"]:
                for c in ([fg, -fg] if g.get("esp", True) and fg != 0 else [fg]):
                    gf = np.maximum((np.abs((ps - c + 180.0) % 360.0 - 180.0)) * np.radians(1.0) * rs - w * 0.5, -(a + pr))
                    v = np.maximum(v, -gf)
            res[sel] = np.minimum(res[sel], v)
        out[perto] = res
        return out
    return fn


def paletizar(malhas, nome):
    """{campo: trimesh} -> uma malha (alfa = índice da tinta)."""
    import trimesh
    vs, fs, ns, cs = [], [], [], []
    base = 0
    for campo, mm in malhas.items():
        tinta = TINTA.get(campo, campo)
        c = np.asarray(mm.visual.vertex_colors, np.uint8).copy()
        c[:, 3] = 255 - 16 * SLOTS[tinta]
        vs.append(np.asarray(mm.vertices, float))
        fs.append(np.asarray(mm.faces) + base)
        ns.append(np.asarray(mm.vertex_normals, float))
        cs.append(c)
        base += len(mm.vertices)
    out = trimesh.Trimesh(np.vstack(vs), np.vstack(fs), process=False)
    out.vertex_normals = np.vstack(ns)
    out.visual.vertex_colors = np.vstack(cs)
    return out


def reduzir(mm, alvo, angulo=None):
    """Versão leve (LOD): reduz e transfere cores pelo vértice mais próximo."""
    import trimesh
    import pyfqmr
    from scipy.spatial import cKDTree
    if len(mm.faces) <= alvo:
        return mm
    s = pyfqmr.Simplify()
    s.setMesh(np.asarray(mm.vertices), np.asarray(mm.faces))
    s.simplify_mesh(target_count=alvo, aggressiveness=6, preserve_border=False, verbose=False)
    v, f, _ = s.getMesh()
    out = trimesh.Trimesh(v, f, process=True)
    _, idx = cKDTree(np.asarray(mm.vertices)).query(out.vertices)
    cor = np.asarray(mm.visual.vertex_colors)[idx]
    if angulo:
        out = trimesh.graph.smooth_shade(out, angle=math.radians(angulo))
        _, idx = cKDTree(np.asarray(mm.vertices)).query(out.vertices)
        cor = np.asarray(mm.visual.vertex_colors)[idx]
    out.visual.vertex_colors = cor
    return out


def lod_por_campo(malhas, fator, minimo=40):
    out = {}
    for campo, mm in malhas.items():
        alvo = max(int(len(mm.faces) * fator), minimo)
        out[campo] = reduzir(mm, alvo, DUROS.get(campo, 45))
    return out


def montar(nome, malhas, fator_lod=0.16, lod=True):
    r = {"%s__pal" % nome: paletizar(malhas, nome)}
    if lod:
        r["%s_lod__pal" % nome] = paletizar(lod_por_campo(malhas, fator_lod), nome)
    return r


# Duro (kit de superfície dura de naves.py) sem importar o módulo inteiro
NITIDEZ = 0.3


class Duro(Modelo):
    """Atalhos de superfície dura (mesmas receitas de naves.Duro)."""

    def bloco(self, campo, c, meia, ch=0.0, rot=None, k=0.0):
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
        self.sair()
        return self.gravar(campo, k)

    def prisma_n(self, campo, c, n, r, meia, ch=0.0, rot=None, fase=0.0, k=0.0):
        """Prisma regular de n lados (apótema r, eixo Y local) com as bordas
        das tampas chanfradas. Substitui cilindros."""
        self.entrar(c, rot)
        R = r / math.cos(math.pi / n)
        self.cilindro(campo, (0, 0, 0), meia, R * 1.02, op=TEMP_INICIO)
        y = np.array([0.0, 1.0, 0.0])
        quatro = n % 4 == 0
        for i in range(n // 4 if quatro else n // 2):
            a = fase + 2 * math.pi * i / n
            self.caixa(campo, (0, 0, 0), (r, meia + 1.0, r if quatro else R + 1.0), rot=rot_euler(y=-math.degrees(a)), op=TEMP_INTERSECTAR)
        if ch > 0:
            e = (r + meia - ch) / math.sqrt(2.0)
            for i in range(n // 2):
                a = fase + 2 * math.pi * i / n
                d = np.array([math.cos(a), 0.0, math.sin(a)])
                u = (d + y) / math.sqrt(2.0)
                v = (d - y) / math.sqrt(2.0)
                Rr = np.stack([u, v, np.cross(u, v)], axis=1)
                self.caixa(campo, (0, 0, 0), (e, e, R + 1.0), rot=Rr, op=TEMP_INTERSECTAR)
        self.sair()
        return self.gravar(campo, k)

    def haste(self, campo, a, b, r, lados=8, ch=0.0, op=UNIR, k=0.0):
        """Tubo facetado (prisma de n lados) de a até b."""
        a = np.array(a, float)
        b = np.array(b, float)
        d = b - a
        L = np.linalg.norm(d)
        if op == SUBTRAIR:
            return self.cilindro(campo, (a + b) * 0.5, L * 0.5, r, rot=base_y(d), op=SUBTRAIR)
        return self.prisma_n(campo, (a + b) * 0.5, lados, r, L * 0.5, ch=ch, rot=base_y(d), k=k)

    def cabo(self, campo, pts, r, lados=6):
        for i in range(len(pts) - 1):
            self.haste(campo, pts[i], pts[i + 1], r, lados)
        return self

    def parafuso(self, campo, p, n, r=0.07, h=0.05):
        """Parafuso sextavado saindo da superfície (p, normal n)."""
        n = unit(n)
        return self.prisma_n(campo, np.asarray(p) + n * h * 0.5, 6, r, h, ch=r * 0.25, rot=base_y(n))

    def grelha(self, campo, c, u, v, n, passo, comp, larg, prof):
        """Fileira de n fendas cavadas (ventilação) em volta de c."""
        c = np.array(c, float)
        u = unit(u)
        v = unit(v)
        w = np.cross(u, v)
        R = np.stack([u, w, np.cross(u, w)], axis=1)
        for i in range(n):
            p = c + v * (i - (n - 1) * 0.5) * passo
            self.caixa(campo, p, (comp * 0.5, prof, larg * 0.5), rot=R, op=SUBTRAIR)
        return self


def quadro(n, frente=(0, 0, -1)):
    """Base (x, y=n, z) com z o mais perto de 'frente' — para orientar peças
    na superfície (y para fora)."""
    n = unit(n)
    f = np.asarray(frente, float)
    f = unit(f - n * np.dot(f, n))
    x = np.cross(n, f)
    return np.stack([x, n, f], axis=1)


# =============================================================================
#  BALEIA CIBORGUE (exército do Talassor) — ~34 m, rorqual blindado
# =============================================================================
PERFIL_BALEIA = Perfil([
    (-16.4, 0.3, 0.32, -0.6), (-15.6, 1.05, 0.8, -0.5), (-14.2, 1.8, 1.25, -0.38), (-12.0, 2.4, 1.72, -0.26),
    (-9.5, 2.8, 2.08, -0.16), (-6.5, 3.02, 2.32, -0.1), (-3.0, 3.08, 2.42, -0.05), (0.5, 2.95, 2.38, 0.0),
    (4.0, 2.55, 2.18, 0.05), (7.0, 1.95, 1.84, 0.1), (9.5, 1.3, 1.44, 0.12), (11.5, 0.86, 1.04, 0.1),
    (13.0, 0.6, 0.72, 0.05), (14.3, 0.48, 0.5, 0.0)])


def baleia_ciborgue():
    PB = PERFIL_BALEIA
    campos = ["pele", "placa", "orla", "cinta", "luzc", "metal", "ouro", "luz", "olho"]
    m = Duro(campos)
    P = "pele"
    rng = np.random.default_rng(910)
    # --- corpo orgânico
    PB.corpo(m, P, passo=0.7, k=0.85)
    # garganta cheia (pregas) e mandíbula um pouco à frente
    m.elipsoide(P, (0, -0.95, -8.5), (2.5, 1.45, 6.8), k=1.0)
    m.elipsoide(P, (0, -0.75, -15.6), (0.95, 0.5, 1.2), k=0.5)
    # rostro achatado em cima (cabeça de rorqual) com crista central
    m.elipsoide(P, (0, 1.95, -14.0), (3.2, 1.1, 4.8), k=0.8, op=SUBTRAIR)
    # --- pregas ventrais: sulcos secos do queixo ao umbigo
    for j, phi in enumerate(np.linspace(-62, 62, 17)):
        z0 = -15.6 + abs(phi) / 62 * 2.2 + rng.uniform(-0.2, 0.2)
        z1 = -1.5 - abs(phi) / 62 * 2.5 + rng.uniform(-0.4, 0.4)
        pts = []
        for z in np.linspace(z0, z1, 10):
            a, b, yc = PB(z)
            o = np.array([0, yc - 0.3, z])
            q = sup(m, P, o, (math.sin(math.radians(phi)) * a, -math.cos(math.radians(phi)) * b, 0))
            pts.append(q + nrm(m, P, q) * 0.03)
        rr = list(0.13 * np.sin(np.linspace(0.3, math.pi - 0.3, 10)) ** 0.5)
        m.tubo(P, [tuple(x) for x in pts], rr, k=0.0, op=SUBTRAIR)
    # --- linha da boca: sulco fundo com lábio vivo
    for sx in (-1, 1):
        linha = [(-16.2, -0.75), (-15.0, -0.88), (-13.2, -1.0), (-11.5, -0.98), (-10.2, -0.82), (-9.4, -0.62)]
        pts = [sup(m, P, (0, y, z), (sx, 0, 0)) for z, y in linha]
        m.tubo(P, [tuple(q + nrm(m, P, q) * 0.03) for q in pts], [0.07, 0.12, 0.13, 0.13, 0.11, 0.06], k=0.0, op=SUBTRAIR)
    # --- nadadeiras peitorais (curtas, de rorqual) com perfil de asa
    for sx in (-1, 1):
        cam = [np.array(c) for c in catmull([(2.4 * sx, -1.6, -6.6), (4.6 * sx, -2.6, -5.4), (6.4 * sx, -3.2, -3.8), (7.6 * sx, -3.5, -2.2)], 9)]
        larg = np.linspace(1.25, 0.35, len(cam))
        esp = np.linspace(0.3, 0.08, len(cam))
        A = unit(cam[-1] - cam[0])
        L0 = unit(np.array([0, 0, -1.0]) - A * A[2] * -1.0)
        for i in range(len(cam) - 1):
            a_, b_ = cam[i], cam[i + 1]
            ax = unit(b_ - a_)
            ld = unit(L0 - ax * np.dot(L0, ax))
            td = np.cross(ax, ld)
            rot = np.stack([ld, td, ax], axis=1)
            c = (a_ + b_) * 0.5
            L = np.linalg.norm(b_ - a_)
            w = (larg[i] + larg[i + 1]) * 0.5
            e = (esp[i] + esp[i + 1]) * 0.5
            m.elipsoide(P, c + ld * w * 0.25, (w * 0.75, e, L * 1.1), rot=rot, k=0.1 if i else 0.45)
            m.elipsoide(P, c - ld * w * 0.35, (w * 0.85, e * 0.42, L * 1.1), rot=rot, k=0.06)
        # guarda de metal no bordo de ataque (segmentos chanfrados)
        for i in range(1, len(cam) - 2):
            ax = unit(cam[i + 1] - cam[i - 1])
            ld = unit(L0 - ax * np.dot(L0, ax))
            R = np.stack([ld, np.cross(ax, ld), ax], axis=1)
            seg = np.linalg.norm(cam[i + 1] - cam[i])
            m.bloco("metal", cam[i] + ld * larg[i] * 0.7, (0.2, esp[i] * 0.8 + 0.05, seg * 0.62), ch=0.06, rot=R)
    # --- barbatana dorsal falcada (orgânica) + nós da cauda
    topo = PB.ponto(7.4, 0)
    m.lamina(P, topo + (0, -0.5, -0.9), topo + (0, 1.25, 1.3), 1.05, 0.34, (0, 0, 1), k=0.35)
    for z in np.arange(9.0, 13.2, 0.9):
        q = PB.ponto(z, 0)
        m.lamina(P, q + (0, -0.2, -0.15), q + (0, 0.28, 0.3), 0.34, 0.2, (0, 0, 1), k=0.1)
    # --- caudal (varredura com entalhe e bordo serrilhado)
    yf = PB(14.0)[2]
    m.elipsoide(P, (0, yf, 14.8), (6.0, 0.3, 2.9), op=TEMP_INICIO)
    m.esfera(P, (0, yf, 21.6), 8.6, k=0.25, op=TEMP_INTERSECTAR)
    m.esfera(P, (0, yf, 24.2), 8.9, k=0.25, op=TEMP_SUBTRAIR)
    m.esfera(P, (0, yf, 15.6), 0.5, k=0.08, op=TEMP_SUBTRAIR)
    for sx in (-1, 1):
        for xx in np.arange(0.8, 5.6, 0.55):
            zt = 24.2 - math.sqrt(max(8.9 ** 2 - xx * xx, 0))
            m.esfera(P, (sx * xx, yf, zt + 0.02), 0.17, k=0.04, op=TEMP_SUBTRAIR)
    m.gravar(P, 0.4)
    # --- cicatrizes de garra (riscos paralelos) e vincos onde a carne encontra o metal
    for (z0, y0, z1, y1, sx) in ((-4.8, 1.0, -1.2, -0.6, 1), (5.2, 0.9, 8.4, -0.4, -1), (-12.4, 0.4, -10.6, -0.2, -1)):
        for k_ in range(3):
            pts = [sup(m, P, (0, y0 + (y1 - y0) * t + k_ * 0.3, z0 + (z1 - z0) * t + k_ * 0.12), (sx, 0, 0)) for t in np.linspace(0, 1, 6)]
            m.tubo(P, [tuple(q + nrm(m, P, q) * 0.02) for q in pts], [0.03, 0.06, 0.075, 0.075, 0.06, 0.03], k=0.0, op=SUBTRAIR)

    # ===================== CIBORGUE =====================
    # cópias do corpo nos campos de casca (placas, orlas, cintas, luzes)
    for c in ("placa", "orla", "cinta", "luzc"):
        PB.corpo(m, c, passo=0.7, k=0.85)
        m.elipsoide(c, (0, -0.95, -8.5), (2.5, 1.45, 6.8), k=1.0)
        m.elipsoide(c, (0, 1.95, -14.0), (3.2, 1.1, 4.8), k=0.8, op=SUBTRAIR)
    placas, orlas, cintas, luzes = [], [], [], []
    # elmo: placa central + duas laterais no rostro, sulcos transversais
    placas.append(dict(z0=-15.4, z1=-8.6, f0=-16, f1=16, t0=-0.05, t1=0.24, ch=0.07,
                       sz=[(-13.6, 0.1, 0.07), (-11.6, 0.1, 0.07)], sf=[(0, 0.1, 0.06)]))
    placas.append(dict(z0=-14.8, z1=-8.9, f0=19, f1=58, t0=-0.05, t1=0.19, ch=0.06,
                       sz=[(-13.0, 0.09, 0.06), (-11.2, 0.09, 0.06)]))
    orlas.append(dict(z0=-15.5, z1=-15.25, f0=-17, f1=17, t0=0.0, t1=0.3, ch=0.05))
    luzes.append(dict(z0=-10.2, z1=-9.2, f0=38, f1=52, t0=0.08, t1=0.17, ch=0.02))
    # mandíbula blindada: placas laterais do queixo com sulcos
    placas.append(dict(z0=-15.6, z1=-10.6, f0=112, f1=146, t0=-0.05, t1=0.18, ch=0.06,
                       sz=[(-14.2, 0.09, 0.06), (-12.8, 0.09, 0.06), (-11.6, 0.09, 0.06)]))
    luzes.append(dict(z0=-15.2, z1=-10.9, f0=114, f1=118, t0=0.05, t1=0.2, ch=0.015))
    # armadura dorsal segmentada (telhas sobrepostas)
    segs = np.arange(-7.6, 8.0, 1.85)
    for i, z0 in enumerate(segs):
        z1 = z0 + 2.05
        alto = 0.27 if i % 2 == 0 else 0.21
        abert = 58 if z0 < 4 else 50 - (z0 - 4) * 4
        placas.append(dict(z0=z0, z1=z1, f0=-abert, f1=abert, t0=-0.06, t1=alto, ch=0.07,
                           sz=[(z1 - 0.32, 0.09, 0.07)], sf=[(abert * 0.45, 0.1, 0.07), (abert * 0.8, 0.1, 0.06)]))
        orlas.append(dict(z0=z0 - 0.03, z1=z0 + 0.17, f0=-abert + 2, f1=abert - 2, t0=alto - 0.08, t1=alto + 0.07, ch=0.04))
        # filete de luz embutido na traseira de cada telha (dos dois lados)
        luzes.append(dict(z0=z1 - 0.5, z1=z1 - 0.14, f0=abert * 0.52, f1=abert * 0.76, t0=alto - 0.12, t1=alto - 0.015, ch=0.015))
    # cintas do arreio (anéis completos) e tiras laterais ligando as duas
    for zc in (-5.3, 2.3):
        cintas.append(dict(z0=zc - 0.38, z1=zc + 0.38, f0=-180, f1=180, t0=-0.05, t1=0.15, ch=0.05,
                           sz=[(zc, 0.1, 0.05)]))
    cintas.append(dict(z0=-5.3, z1=2.3, f0=92, f1=104, t0=-0.05, t1=0.12, ch=0.04))
    cintas.append(dict(z0=-5.0, z1=2.0, f0=150, f1=166, t0=-0.05, t1=0.11, ch=0.04))
    # braçadeira do pedúnculo com dois anéis de luz
    cintas.append(dict(z0=10.0, z1=11.3, f0=-180, f1=180, t0=-0.05, t1=0.17, ch=0.06, sz=[(10.65, 0.18, 0.07)]))
    luzes.append(dict(z0=10.58, z1=10.72, f0=-180, f1=180, t0=0.06, t1=0.15, ch=0.0))
    orlas.append(dict(z0=9.92, z1=10.08, f0=-180, f1=180, t0=0.1, t1=0.2, ch=0.03))
    orlas.append(dict(z0=11.22, z1=11.38, f0=-180, f1=180, t0=0.1, t1=0.2, ch=0.03))
    # --- quilha dorsal: lâminas angulares sobre cada telha (silhueta serrilhada)
    for i, z0 in enumerate(segs):
        q = PB.ponto(z0 + 1.0, 0, 0.2)
        h = 0.55 if z0 < 4 else 0.4
        m.lamina("metal", q + (0, -0.1, -0.7), q + (0, h, 0.55), 0.5, 0.13, (0, 0, 1), k=0.0)
    # crista do elmo
    for z in np.arange(-15.0, -9.2, 1.15):
        q = PB.ponto(z, 0, 0.18)
        m.lamina("metal", q + (0, -0.06, -0.5), q + (0, 0.26, 0.4), 0.3, 0.09, (0, 0, 1), k=0.0)
    # --- olho ciborgue: carcaça octogonal saliente, lente acesa, aro de ouro
    for sx in (-1, 1):
        q = sup(m, P, (0, -0.45, -9.0), (sx, 0.15, 0))
        n = nrm(m, P, q)
        n = unit(n + np.array([0, 0.05, -0.12]))
        R = base_y(n)
        m.prisma_n("metal", q + n * 0.16, 8, 0.72, 0.34, ch=0.12, rot=R)
        m.prisma_n("ouro", q + n * 0.42, 8, 0.6, 0.07, ch=0.03, rot=R)
        m.prisma_n("metal", q + n * 0.5, 8, 0.46, 0.08, ch=0.04, rot=R)
        m.cone("metal", q + n * 0.28, q + n * 0.7, 0.38, 0.33, op=SUBTRAIR)
        m.prisma_n("olho", q + n * 0.44, 12, 0.34, 0.06, ch=0.04, rot=R)
        # pálpebra de placa por cima do olho
        t = unit(np.cross(n, (0, 0, 1)))
        m.bloco("metal", q + n * 0.36 + np.array([0, 0.68, 0.05]), (0.8, 0.1, 0.42), ch=0.04, rot=quadro(unit(n + np.array([0, 0.9, 0])), (0, 0, -1)))
        for a in np.linspace(0, math.tau, 8, endpoint=False) + 0.39:
            p = q + n * 0.52 + R @ np.array([math.cos(a) * 0.56, 0, math.sin(a) * 0.56])
            m.parafuso("ouro", p, n, 0.04, 0.03)
        # cabos do olho até o elmo (três, presos na pele)
        for j, dy in enumerate((0.25, 0.0, -0.25)):
            pts = []
            for k_, z in enumerate(np.linspace(-8.6, -5.8, 5)):
                a, b, yc = PB(z)
                ang = sx * (72 - k_ * 6 - j * 5)
                pts.append(PB.ponto(z, ang, 0.09) + np.array([0, dy * 0.4, 0]))
            pts = [q + n * 0.12 + R @ np.array([0, 0, 0.45]) + np.array([0, dy, 0])] + pts
            m.cabo("metal", pts, 0.075 - j * 0.008, 6)
    # --- módulo-reator nos flancos: carcaça octogonal, grelhas e bocal aceso
    for sx in (-1, 1):
        zc = 3.6
        q = PB.ponto(zc, sx * 104, 0.0)
        n = unit(np.array([sx * 1.0, -0.15, 0.0]))
        R = base_y((0, 0, 1))
        c = q + n * 0.25
        m.prisma_n("metal", c, 8, 0.62, 1.7, ch=0.12, rot=R)
        m.prisma_n("ouro", c + np.array([0, 0, -1.55]), 8, 0.66, 0.08, ch=0.03, rot=R)
        m.prisma_n("ouro", c + np.array([0, 0, 1.0]), 8, 0.66, 0.08, ch=0.03, rot=R)
        m.prisma_n("metal", c + np.array([0, 0, 1.85]), 8, 0.5, 0.25, ch=0.06, rot=R)
        m.haste("metal", c + np.array([0, 0, 1.6]), c + np.array([0, 0, 2.3]), 0.34, 8, op=SUBTRAIR)
        m.prisma_n("luz", c + np.array([0, 0, 1.75]), 8, 0.32, 0.05, rot=R)
        m.grelha("metal", c + n * 0.6 + np.array([0, 0, -0.3]), (0, 0, 1), unit(np.cross(n, (0, 0, 1))), 5, 0.16, 1.4, 0.07, 0.05)
        # tubos do reator até a armadura dorsal
        for j, zz in enumerate((2.6, 3.6, 4.6)):
            a0 = c + np.array([0, 0, zz - zc]) + np.array([0, 0.45, 0])
            pts = [a0] + [PB.ponto(zz + 0.1 * j, sx * ang, 0.12) for ang in (84, 66, 52)]
            m.cabo("metal", pts, 0.08, 6)
    # fivelas do arreio nos cruzamentos, com cápsula de luz
    for zc in (-5.3, 2.3):
        for sx in (-1, 1):
            q = PB.ponto(zc, sx * 98, 0.05)
            n = unit(np.array([sx, 0.05, 0]))
            Rq = quadro(n, (0, 0, -1))
            m.bloco("metal", q + n * 0.12, (0.36, 0.16, 0.55), ch=0.07, rot=Rq)
            m.bloco("luz", q + n * 0.25, (0.13, 0.05, 0.3), ch=0.02, rot=Rq)
            for dz in (-0.42, 0.42):
                m.parafuso("ouro", q + n * 0.24 + Rq @ np.array([0.24, 0, dz]), n, 0.045, 0.03)
                m.parafuso("ouro", q + n * 0.24 + Rq @ np.array([-0.24, 0, dz]), n, 0.045, 0.03)
    # parafusos nas quinas das telhas e do elmo
    for z0 in segs:
        for ang in (40, -40):
            p = PB.ponto(z0 + 0.32, ang, 0.24)
            m.parafuso("ouro", p, unit(p - np.array([0, PB(z0)[2], z0 + 0.32])), 0.05, 0.035)
    for z in (-14.6, -12.6, -10.6, -9.2):
        for ang in (8, -8):
            p = PB.ponto(z, ang, 0.24)
            m.parafuso("ouro", p, unit(p - np.array([0, PB(z)[2], z])), 0.05, 0.035)

    extra = {"placa": (casca(PB, placas), None), "orla": (casca(PB, orlas), None),
             "cinta": (casca(PB, cintas), None), "luzc": (casca(PB, luzes), None)}
    pele_rel = mar.relevo_rocha(amp=0.014, freq=0.7, oit=3, sem=911, torcer=0.8, crista=0.012, crista_freq=1.2)
    extra["pele"] = (pele_rel, 0.15)
    passo = 0.075 * FATOR
    alvos = {"pele": tri(15500), "placa": tri(8200), "orla": tri(1800), "cinta": tri(2800), "luzc": tri(900),
             "metal": tri(7000), "ouro": tri(1900), "luz": tri(300), "olho": tri(250)}
    ms = malhar(m, (-8.2, -3.9, -16.8), (8.2, 4.4, 18.0), passo, alvos, extra=extra, banda=1.7,
                eps_normal=0.06, angulo_duro=DUROS, manter=("luz", "olho", "ouro", "luzc", "orla"))
    return montar("baleia_ciborgue", ms, 0.15)


# =============================================================================
#  TUBARÃO (~7 m) — orgânico e ciborgue (variante do exército do Talassor)
# =============================================================================
PERFIL_TUBARAO = Perfil([
    (-3.55, 0.04, 0.04, -0.02), (-3.35, 0.2, 0.17, -0.05), (-3.0, 0.36, 0.33, -0.05), (-2.4, 0.5, 0.53, -0.02),
    (-1.6, 0.58, 0.67, 0.0), (-0.8, 0.59, 0.69, 0.02), (0.0, 0.54, 0.64, 0.03), (0.8, 0.43, 0.54, 0.04),
    (1.6, 0.29, 0.39, 0.05), (2.3, 0.16, 0.24, 0.06), (2.7, 0.11, 0.16, 0.07), (2.95, 0.09, 0.12, 0.08)])


def tubarao(ciborgue=False):
    PT = PERFIL_TUBARAO
    campos = ["pele", "osso", "olho"] + (["placa", "orla", "luzc", "metal", "ouro", "luz"] if ciborgue else [])
    m = Duro(campos)
    P = "pele"
    rng = np.random.default_rng(930 + int(ciborgue))
    PT.corpo(m, P, passo=0.18, k=0.22)
    # focinho achatado em cima e queixo recuado
    m.elipsoide(P, (0, 0.42, -3.1), (0.6, 0.18, 0.7), k=0.15, op=SUBTRAIR)
    # boca em crescente por baixo, com dentes serrilhados
    boca = [(-2.95, -0.24), (-2.75, -0.33), (-2.55, -0.37), (-2.35, -0.36)]
    for sx in (-1, 1):
        pts = [np.array([sx * x, y, z]) for x, (z, y) in zip((0.0, 0.2, 0.33, 0.42), boca)]
        m.tubo(P, [tuple(p) for p in pts], [0.05, 0.07, 0.07, 0.04], k=0.0, op=SUBTRAIR)
    dente = "metal" if ciborgue else "osso"
    for i, (x, z) in enumerate(((0.0, -2.95), (0.1, -2.9), (0.2, -2.82), (0.28, -2.72), (0.35, -2.6), (0.4, -2.47))):
        for sx in ((1,) if x == 0 else (-1, 1)):
            q = np.array([sx * x, PT(z)[2] - PT(z)[1] * 0.58, z])
            m.lamina(dente, q + (0, 0.06, 0), q + (sx * 0.01, -0.11, -0.02), 0.045, 0.02, (1, 0, 0), k=0.0)
    # fendas branquiais (5 de cada lado)
    for sx in (-1, 1):
        for j, z in enumerate(np.linspace(-2.15, -1.55, 5)):
            a, b, yc = PT(z)
            pts = [np.array([sx * a * math.cos(t) * 1.02, yc + b * math.sin(t) * 1.02, z + 0.04 * t]) for t in np.linspace(-0.75, 0.35, 5)]
            m.tubo(P, [tuple(p) for p in pts], [0.012, 0.028, 0.03, 0.026, 0.01], k=0.0, op=SUBTRAIR)
    # linha lateral (vinco raso) e quilha caudal
    for sx in (-1, 1):
        pts = [PT.ponto(z, sx * 72, 0.01) for z in np.linspace(-1.9, 2.4, 9)]
        m.tubo(P, [tuple(p) for p in pts], [0.01] + [0.022] * 7 + [0.01], k=0.0, op=SUBTRAIR)
        m.elipsoide(P, PT.ponto(2.45, sx * 90, -0.03), (0.06, 0.04, 0.34), k=0.06)
    # olhos (lente escura com brilho fraco no fundo do mar)
    for sx in (-1, 1):
        q = sup(m, P, (0, 0.05, -2.75), (sx, 0.25, 0))
        nn = nrm(m, P, q)
        m.esfera(P, q - nn * 0.01, 0.075, k=0.02, op=SUBTRAIR)
        if not (ciborgue and sx < 0):
            m.elipsoide("olho", q - nn * 0.04, (0.06, 0.055, 0.065))
    # barbatanas: dorsal falcada, peitorais, pélvicas, segunda dorsal, anal e caudal
    dorsal = [(0, PT(-1.25)[2] + PT(-1.25)[1] - 0.12, -1.25), (0, 1.5, 0.05), (0, 1.42, 0.28), (0, PT(-0.05)[2] + PT(-0.05)[1] - 0.1, -0.05)]
    nadadeira(m, P, dorsal, (1, 0, 0), 0.07, 0.16, k=0.12)
    m.elipsoide(P, (0, 1.12, 0.55), (0.3, 0.38, 0.42), k=0.0, op=SUBTRAIR)
    for sx in (-1, 1):
        pe = [(sx * 0.45, -0.32, -1.7), (sx * 1.75, -0.82, -0.25), (sx * 1.62, -0.84, -0.05), (sx * 0.42, -0.36, -0.95)]
        nadadeira(m, P, pe, normal_poligono(pe), 0.055, 0.14, k=0.1)
        pv = [(sx * 0.2, -0.42, 0.85), (sx * 0.62, -0.62, 1.35), (sx * 0.5, -0.6, 1.45), (sx * 0.16, -0.36, 1.25)]
        nadadeira(m, P, pv, normal_poligono(pv), 0.03, 0.07, k=0.06)
    nadadeira(m, P, [(0, 0.28, 1.55), (0, 0.66, 1.86), (0, 0.6, 1.98), (0, 0.22, 1.88)], (1, 0, 0), 0.03, 0.06, k=0.05)
    nadadeira(m, P, [(0, -0.2, 1.75), (0, -0.56, 2.02), (0, -0.5, 2.12), (0, -0.16, 2.05)], (1, 0, 0), 0.03, 0.06, k=0.05)
    nadadeira(m, P, [(0, 0.02, 2.6), (0, 1.32, 3.55), (0, 1.22, 3.68), (0, 0.06, 2.98)], (1, 0, 0), 0.045, 0.1, k=0.06)
    nadadeira(m, P, [(0, -0.02, 2.68), (0, -0.82, 3.3), (0, -0.74, 3.4), (0, -0.02, 2.98)], (1, 0, 0), 0.04, 0.09, k=0.06)
    # cicatrizes
    for (z0, y0, z1, y1, sx) in ((-1.3, 0.45, -0.4, 0.05, 1), (0.2, 0.4, 0.9, 0.0, -1)):
        for k_ in range(3):
            pts = [sup(m, P, (0, y0 + (y1 - y0) * t + k_ * 0.07, z0 + (z1 - z0) * t), (sx, 0, 0)) for t in np.linspace(0, 1, 5)]
            m.tubo(P, [tuple(q + nrm(m, P, q) * 0.006) for q in pts], [0.008, 0.016, 0.018, 0.016, 0.008], k=0.0, op=SUBTRAIR)
    extra = {}
    alvos = {"pele": tri(5200), "osso": tri(500), "olho": tri(120)}
    if ciborgue:
        for c in ("placa", "orla", "luzc"):
            PT.corpo(m, c, passo=0.18, k=0.22)
            m.elipsoide(c, (0, 0.42, -3.1), (0.6, 0.18, 0.7), k=0.15, op=SUBTRAIR)
        placas = [dict(z0=-3.25, z1=-1.95, f0=-48, f1=48, t0=-0.02, t1=0.07, ch=0.025, sz=[(-2.6, 0.035, 0.025)], sf=[(0, 0.035, 0.02), (26, 0.03, 0.02)]),
                  dict(z0=-2.25, z1=-1.45, f0=58, f1=118, t0=-0.02, t1=0.06, ch=0.02, sz=[(-1.85, 0.03, 0.02)]),
                  dict(z0=-0.95, z1=-0.55, f0=-180, f1=180, t0=-0.02, t1=0.055, ch=0.02, sz=[(-0.75, 0.035, 0.02)]),
                  dict(z0=1.05, z1=2.1, f0=-36, f1=36, t0=-0.02, t1=0.05, ch=0.018, sz=[(1.4, 0.03, 0.02), (1.75, 0.03, 0.02)])]
        orlas = [dict(z0=-1.98, z1=-1.92, f0=-46, f1=46, t0=0.02, t1=0.09, ch=0.015)]
        luzes = [dict(z0=-2.15, z1=-1.6, f0=84, f1=92, t0=0.02, t1=0.075, ch=0.01),
                 dict(z0=-0.78, z1=-0.72, f0=-180, f1=180, t0=0.01, t1=0.07, ch=0.0)]
        extra = {"placa": (casca(PT, placas, 0.4), None), "orla": (casca(PT, orlas, 0.4), None), "luzc": (casca(PT, luzes, 0.4), None)}
        # olho ciborgue (lado esquerdo) e lâmina de metal no bordo da dorsal
        q = sup(m, P, (0, 0.05, -2.75), (-1, 0.25, 0))
        nn = unit(nrm(m, P, q) + np.array([0, 0, -0.1]))
        R = base_y(nn)
        m.prisma_n("metal", q + nn * 0.03, 8, 0.12, 0.06, ch=0.025, rot=R)
        m.prisma_n("ouro", q + nn * 0.08, 8, 0.1, 0.015, ch=0.008, rot=R)
        m.prisma_n("luz", q + nn * 0.09, 8, 0.065, 0.015, rot=R)
        for i in range(5):
            t = i / 4
            a = np.array(dorsal[0]) * (1 - t) + np.array(dorsal[1]) * t
            m.bloco("metal", a + np.array([0, 0.02, -0.06]), (0.05, 0.13, 0.08), ch=0.02, rot=quadro((0, 0.47, -1), (0, 1, 0)))
        # cabo espinhal e respiros com luz nas guelras
        pts = [PT.ponto(z, 0, 0.06) for z in np.linspace(-1.9, -1.2, 3)] + [PT.ponto(z, 0, 0.06) for z in np.linspace(0.1, 1.1, 3)]
        m.cabo("metal", pts[:3], 0.035, 6)
        m.cabo("metal", pts[3:], 0.035, 6)
        for sx in (-1, 1):
            q = PT.ponto(-1.85, sx * 88, 0.05)
            m.grelha("placa", q, (0, 0, 1), (0, 1, 0), 3, 0.08, 0.32, 0.03, 0.03)
            # módulo-propulsor junto da pélvica
            c = PT.ponto(0.9, sx * 120, 0.05)
            Rz = base_y((0, 0, 1))
            m.prisma_n("metal", c, 8, 0.11, 0.3, ch=0.03, rot=Rz)
            m.prisma_n("luz", c + np.array([0, 0, 0.31]), 8, 0.07, 0.02, rot=Rz)
        alvos.update({"placa": tri(1500), "orla": tri(200), "luzc": tri(260), "metal": tri(1700), "ouro": tri(120), "luz": tri(160)})
    passo = 0.026 * FATOR
    ms = malhar(m, (-2.0, -1.1, -3.7), (2.0, 1.75, 3.8), passo, alvos, extra=extra, banda=1.8, eps_normal=0.02,
                angulo_duro=DUROS, manter=("olho", "luz", "ouro", "orla", "luzc", "osso", "metal"))
    return montar("tubarao_ciborgue" if ciborgue else "tubarao", ms, 0.22)


# =============================================================================
#  ARRAIA-MANTA GIGANTE (~15 m de envergadura) — asas ao longo de ±X
# =============================================================================
def manta():
    m = Duro(["pele", "pele2", "luz", "olho"])
    P = "pele"
    # corpo central chato
    m.elipsoide(P, (0, 0.05, -0.2), (1.55, 0.62, 3.1), k=0.0)
    m.elipsoide(P, (0, 0.0, -2.4), (1.45, 0.45, 1.2), k=0.4)
    # asas: segmentos de perfil de asa ao longo da envergadura (enflechadas)
    xs = np.linspace(0.9, 7.55, 44)
    for sx in (-1, 1):
        for i in range(len(xs) - 1):
            x = (xs[i] + xs[i + 1]) * 0.5
            u = (x - 0.9) / 6.7
            zle = -2.7 + 3.6 * u ** 1.15
            zte = 3.0 - 1.2 * u - 0.6 * u ** 3
            c = zte - zle
            e = 0.48 * (1 - u) ** 1.2 + 0.035
            y = 0.1 - 0.55 * u ** 2.2
            dx = (xs[i + 1] - xs[i]) * 1.6
            m.elipsoide(P, (sx * x, y, zle + c * 0.3), (dx, e, c * 0.32), k=0.3)
            m.elipsoide(P, (sx * x, y - 0.02, zle + c * 0.62), (dx, e * 0.4, c * 0.4), k=0.25)
        # vincos musculares no dorso das asas
        for xg in (1.5, 2.2, 2.9):
            u = (xg - 0.9) / 6.7
            pts = [(sx * xg, 0.12 - 0.55 * u ** 2.2 + 0.4 * (1 - u), z) for z in np.linspace(-2.2 + 3.6 * u, 2.2 - 1.2 * u, 6)]
            pts = [sup(m, P, (p[0], -0.5, p[2]), (0, 1, 0), 3) for p in pts]
            m.tubo(P, [tuple(p) for p in pts], [0.01, 0.04, 0.05, 0.05, 0.04, 0.01], k=0.0, op=SUBTRAIR)
        # barbatanas cefálicas (chifres enrolados) e olhos nos lados da cabeça
        cf = [(sx * 0.95, 0.05, -2.7), (sx * 1.45, 0.0, -2.9), (sx * 1.35, -0.25, -4.3), (sx * 1.0, -0.3, -4.1)]
        nadadeira(m, P, cf, normal_poligono(cf), 0.07, 0.12, k=0.1)
        q = sup(m, P, (0, 0.05, -2.5), (sx, 0.1, 0))
        m.esfera(P, q, 0.11, op=SUBTRAIR)
        m.elipsoide("olho", q - unit(q - (0, 0, -2.5)) * 0.02, (0.08, 0.08, 0.09))
        # fendas branquiais na barriga
        for j, z in enumerate(np.linspace(-1.6, -0.2, 5)):
            m.caixa(P, (sx * (0.95 + j * 0.05), -0.42, z), (0.28, 0.08, 0.025), rot=rot_euler(y=sx * 12), op=SUBTRAIR)
        # pintas bioluminescentes ao longo do bordo de ataque
        for u in np.linspace(0.1, 0.85, 8):
            x = 0.9 + 6.7 * u
            zle = -2.7 + 3.6 * u ** 1.15
            q = sup(m, P, (sx * x, 0.1 - 0.55 * u ** 2.2, zle + 0.6), (0, 1, -0.4), 2)
            m.prisma_n("luz", q, 6, 0.06, 0.03, rot=base_y((0, 1, -0.3)))
    # boca larga entre as cefálicas
    m.caixa(P, (0, -0.05, -3.55), (0.95, 0.12, 0.5), op=SUBTRAIR)
    # cauda em chicote, com espinho
    pts = [(0, 0.05, 2.6), (0, 0.06, 5.0), (0, 0.05, 7.5), (0, 0.04, 10.0), (0, 0.03, 11.8)]
    m.tubo(P, pts, [0.2, 0.1, 0.06, 0.035, 0.015], k=0.2)
    m.lamina(P, (0, 0.1, 2.9), (0, 0.42, 3.6), 0.12, 0.05, (0, 0, 1), k=0.04)
    # ventre claro (casca fina por baixo): campo pele2 = mesma forma, só embaixo
    passo = 0.045 * FATOR
    ms = malhar(m, (-8.0, -1.4, -4.6), (8.0, 1.0, 12.2), passo,
                {"pele": tri(6800), "luz": tri(220), "olho": tri(60)}, banda=1.8, eps_normal=0.03,
                angulo_duro=DUROS, manter=("luz", "olho"))
    return montar("manta", ms, 0.2)



# =============================================================================
#  ÁGUA-VIVA COLOSSAL (sino lobado de ~8 m, braços orais e filamentos)
# =============================================================================
def agua_viva_g():
    m = Duro(["pele", "pele2", "luz"])
    P = "pele"
    n_lobos = 12
    # sino em gomos: costelas radiais (lanterna), não uma cúpula lisa
    m.elipsoide(P, (0, -0.4, 0), (3.7, 2.45, 3.7), op=TEMP_INICIO)
    for i in range(n_lobos):
        a = math.tau * i / n_lobos
        d = np.array([math.sin(a), 0, math.cos(a)])
        m.elipsoide(P, d * 1.5 + np.array([0, 0.25, 0]), (1.15, 2.35, 2.6), rot=base_y((0, 1, 0), (d[2], 0, -d[0])), k=0.35, op=sdf.TEMP_UNIR)
    m.elipsoide(P, (0, -0.85, 0), (3.45, 2.15, 3.45), k=0.1, op=TEMP_SUBTRAIR)
    m.plano(P, (0, -1, 0), (0, -0.95, 0), k=0.05, op=TEMP_INTERSECTAR)
    m.gravar(P, 0.0)
    # vincos entre os gomos e recortes da margem (lapelas)
    for i in range(n_lobos):
        a = math.tau * (i + 0.5) / n_lobos
        d = np.array([math.sin(a), 0, math.cos(a)])
        pts = []
        for t in np.linspace(0.12, 1.0, 7):
            o = np.array([0, -0.2, 0])
            dd = unit(d * math.sin(t * 1.45) + np.array([0, math.cos(t * 1.45), 0]))
            pts.append(sup(m, P, o, dd, 6) + dd * 0.03)
        m.tubo(P, [tuple(p) for p in pts], [0.02, 0.07, 0.1, 0.11, 0.1, 0.09, 0.08], k=0.0, op=SUBTRAIR)
        q = sup(m, P, (0, -0.9, 0), d, 6)
        m.elipsoide(P, q + np.array([0, -0.05, 0]), (0.28, 0.4, 0.28), k=0.05, op=SUBTRAIR)
        # bulbos marginais acesos (onde nascem os filamentos)
        a2 = math.tau * i / n_lobos
        d2 = np.array([math.sin(a2), 0, math.cos(a2)])
        q2 = sup(m, P, (0, -0.85, 0), d2, 6)
        m.prisma_n("luz", q2 + np.array([0, -0.08, 0]) - d2 * 0.12, 6, 0.14, 0.12, ch=0.04)
    # gônadas em ferradura sob o topo (acesas através do sino)
    for i in range(4):
        a = math.tau * i / 4 + 0.4
        pts = [(math.sin(a + t) * 0.95, 1.2 - 0.12 * abs(t), math.cos(a + t) * 0.95) for t in np.linspace(-0.6, 0.6, 6)]
        m.tubo("luz", pts, [0.08, 0.15, 0.18, 0.18, 0.15, 0.08], k=0.05)
    # manúbrio e braços orais franjados (fitas cruzadas que torcem)
    m.tubo("pele2", [(0, 1.3, 0), (0, 0.2, 0), (0, -1.2, 0)], [0.55, 0.5, 0.32], k=0.2)
    rng = np.random.default_rng(951)
    for i in range(4):
        a0 = math.tau * i / 4 + 0.78
        pts = []
        for j, y in enumerate(np.linspace(-1.0, -9.0, 14)):
            r = 0.4 + 0.25 * j / 13
            ang = a0 + 0.35 * math.sin(j * 0.6 + i)
            pts.append((math.sin(ang) * r + 0.15 * math.sin(j * 0.9 + i * 2), y, math.cos(ang) * r))
        larg = list(np.linspace(0.9, 0.3, 14))
        for tor in (0.0, math.pi / 2):
            eixo = (math.cos(a0 + tor), 0, -math.sin(a0 + tor))
            m.fita("pele2", pts, larg, 0.05, eixo_largura=eixo, k=0.04)
        # franjas: lâminas curtas saindo das bordas
        for j in range(1, 13, 2):
            p = np.array(pts[j])
            for sg in (-1, 1):
                d = np.array([math.cos(a0) * sg, -0.3, -math.sin(a0) * sg])
                m.lamina("pele2", p, p + d * larg[j] * 0.8, larg[j] * 0.22, 0.03, (0, 1, 0), k=0.03)
    passo = 0.045 * FATOR
    ms = malhar(m, (-4.2, -9.6, -4.2), (4.2, 2.4, 4.2), passo,
                {"pele": tri(5200), "pele2": tri(3600), "luz": tri(700)}, banda=1.8, eps_normal=0.03,
                angulo_duro=DUROS, manter=("luz", "pele2"))
    # filamentos: malha direta (tubos de 5 lados), 36 da margem, 14-24 m
    M = MalhaDireta()
    for i in range(36):
        a = math.tau * (i + 0.3 * rng.uniform()) / 36
        r0 = 3.15 + rng.uniform(-0.15, 0.1)
        L = rng.uniform(14.0, 24.0)
        n = 26
        ys = np.linspace(-0.85, -0.85 - L, n)
        fase = rng.uniform(0, math.tau)
        pts = np.array([(math.sin(a) * (r0 + 0.6 * t) + 0.5 * math.sin(t * 5 + fase) * t,
                         y, math.cos(a) * (r0 + 0.6 * t) + 0.5 * math.cos(t * 4 + fase) * t)
                        for t, y in zip(np.linspace(0, 1, n), ys)])
        raios = np.linspace(0.07, 0.018, n)
        M.tubo(pts, raios, 5, np.linspace(0.9, 0.5, n), tampa=True)
    fios = M.malha()
    c = np.asarray(fios.visual.vertex_colors).copy()
    c[:, 1] = 128
    c[:, 2] = 0
    c[:, 3] = 255 - 16 * SLOTS["luz"]
    fios.visual.vertex_colors = c
    r = montar("agua_viva_g", ms, 0.22)
    r["agua_viva_g__fios"] = fios
    return r


# =============================================================================
#  LULA GIGANTE (colossal: manto de ~14 m) — corpo + braço + tentáculo
#  O corpo tem o manto em -Z (nada de costas) e a coroa de braços em +Z; os
#  braços são malhas separadas ao longo de +Z (cada um ganha seu esqueleto).
# =============================================================================
PERFIL_LULA = Perfil([
    (-15.2, 0.06, 0.06, 0.0), (-14.6, 0.55, 0.5, 0.0), (-13.2, 1.1, 1.0, 0.0), (-10.6, 1.58, 1.5, 0.0),
    (-7.6, 1.86, 1.78, 0.0), (-4.6, 1.92, 1.86, 0.0), (-2.4, 1.82, 1.78, 0.0), (-1.0, 1.7, 1.66, 0.0)])
# coroa: 8 braços em volta de z = 1.9 (ângulo a partir do dorso) e 2 tentáculos ventrais
LULA_BRACOS = [22.5 + 45 * i for i in range(8)]
LULA_TENTACULOS = [160.0, -160.0]
LULA_COROA_Z = 1.85
LULA_COROA_R = 0.62


def lula():
    PL = PERFIL_LULA
    m = Duro(["pele", "pele2", "luz", "olho", "osso"])
    P = "pele"
    rng = np.random.default_rng(970)
    PL.corpo(m, P, passo=0.5, k=0.5)
    # lábio do manto (gola) e cabeça mais estreita
    gola = [PL.ponto(-1.0, a, -0.02) for a in np.linspace(-180, 180, 25)]
    m.tubo(P, [tuple(p) for p in gola], [0.13] * 25, k=0.08)
    m.elipsoide(P, (0, 0.05, 0.35), (1.42, 1.32, 1.55), k=0.3)
    m.elipsoide(P, (0, 0.0, 1.45), (1.05, 1.0, 0.75), k=0.4)
    # crista do gládio no dorso
    pts = [PL.ponto(z, 0, 0.0) for z in np.linspace(-14.4, -1.4, 12)]
    m.tubo(P, [tuple(p) for p in pts], [0.03] + [0.1] * 10 + [0.03], k=0.12)
    # barbatanas rômbicas na ponta do manto (sulcos musculares radiais)
    for sx in (-1, 1):
        fin = [(sx * 0.2, 0.1, -15.3), (sx * 5.3, 0.16, -11.6), (sx * 1.4, 0.1, -6.4), (sx * 0.6, 0.1, -8.4)]
        nadadeira(m, P, fin, (0, 1, 0), 0.15, 0.55, k=0.25)
        for j in range(5):
            t = (j + 1) / 6
            a = np.array([sx * 0.9, 0.26, -12.6 + 2.6 * t])
            b = np.array([sx * (4.3 - 2.2 * t), 0.2, -11.8 + 3.2 * t])
            m.tubo(P, [tuple(a), tuple((a + b) / 2 + np.array([0, 0.02, 0])), tuple(b)], [0.02, 0.05, 0.02], k=0.0, op=SUBTRAIR)
    # olhos enormes: órbita funda, pálpebras em dobra, lente acesa
    for sx in (-1, 1):
        q = sup(m, P, (0, 0.15, 0.4), (sx, 0.05, 0), 4)
        n = nrm(m, P, q)
        m.esfera(P, q + n * 0.12, 0.8, k=0.08, op=SUBTRAIR)
        m.elipsoide("olho", q - n * 0.12, (0.6, 0.6, 0.6))
        for sy in (-1, 1):
            arco = [q + n * 0.05 + np.array([0, sy * 0.72 * math.cos(t) * 1.0, 0.72 * math.sin(t)]) for t in np.linspace(-1.35, 1.35, 7)]
            m.tubo(P, [tuple(p) for p in arco], [0.06, 0.12, 0.15, 0.16, 0.15, 0.12, 0.06], k=0.08)
        # fotóforos em volta do olho
        for t in np.linspace(0, math.tau, 7, endpoint=False):
            p = q + n * 0.06 + np.array([0, math.cos(t) * 1.02, math.sin(t) * 1.02])
            p = sup(m, P, (0, p[1] * 0.6, p[2]), (sx, p[1] * 0.2, 0), 4)
            m.prisma_n("luz", p, 6, 0.07, 0.05, rot=base_y(nrm(m, P, p)))
    # funil (sifão) sob a cabeça, apontando para a coroa
    m.tubo("pele2", [(0, -1.45, -1.1), (0, -1.3, 0.0), (0, -1.12, 0.9)], [0.45, 0.36, 0.28], k=0.3)
    m.cone("pele2", (0, -1.12, 0.6), (0, -1.1, 1.2), 0.17, 0.17, op=SUBTRAIR)
    # tocos dos braços (a malha do braço encaixa por dentro) e bico
    for ang in LULA_BRACOS + LULA_TENTACULOS:
        f = math.radians(ang)
        r = LULA_COROA_R if abs(ang) < 150 else LULA_COROA_R * 0.7
        base = np.array([math.sin(f) * r, math.cos(f) * r, LULA_COROA_Z])
        d = unit(np.array([math.sin(f) * 0.32, math.cos(f) * 0.32, 1.0]))
        m.tubo(P, [tuple(base - d * 1.1), tuple(base + d * 0.25)], [0.5, 0.42], k=0.35)
    for sy in (-1, 1):
        m.lamina("osso", (0, sy * 0.05, 1.5), (0, -sy * 0.08, 2.35), 0.22, 0.12, (1, 0, 0), k=0.0)
    # pele do manto: tubérculos em fileiras no dorso e fotóforos no ventre
    for z in np.arange(-13.0, -2.0, 0.85):
        for ang in (-35, 35, -62, 62):
            if rng.uniform() < 0.35:
                continue
            q = PL.ponto(z + rng.uniform(-0.2, 0.2), ang + rng.uniform(-5, 5), -0.02)
            nn = unit(q - np.array([0, 0, q[2]]))
            m.lamina(P, q - nn * 0.05, q + nn * 0.16, 0.09, 0.07, (0, 0, 1), k=0.03)
        for ang in (150, -150, 120, -120):
            q = PL.ponto(z + 0.4, ang, -0.01)
            nn = unit(q - np.array([0, 0, q[2]]))
            m.prisma_n("luz", q, 6, 0.06, 0.04, rot=base_y(nn))
    rel = mar.relevo_rocha(amp=0.02, freq=0.9, oit=3, sem=971, torcer=0.9, crista=0.015, crista_freq=1.5)
    passo = 0.07 * FATOR
    ms = malhar(m, (-5.6, -2.2, -15.9), (5.6, 2.2, 3.0), passo,
                {"pele": tri(15000), "pele2": tri(1500), "luz": tri(900), "olho": tri(400), "osso": tri(200)},
                extra={"pele": (rel, 0.15)}, banda=1.7, eps_normal=0.05, angulo_duro=DUROS,
                manter=("luz", "olho", "osso", "pele2"))
    return montar("lula", ms, 0.18)


def _braco_lula(nome, tabela, ventosas, ganchos, clava=None):
    PB = Perfil(tabela)
    m = Duro(["pele", "pele2", "osso", "luz"])
    P = "pele"
    rng = np.random.default_rng(len(nome) * 31)
    PB.corpo(m, P, passo=0.22, k=0.2, z0=0.0)
    L = PB.z[-1]
    # quilha aboral (membrana-guia no dorso do braço)
    for z in np.arange(0.4, L * 0.85, 0.35):
        a, b, yc = PB(z)
        m.elipsoide(P, (0, yc + b * 0.92, z), (0.028, b * 0.38, 0.34), k=0.06)
    # ventosas em fileiras no lado oral (-Y), com aro, copa funda e gancho
    zi, zf, fileiras = ventosas
    z = zi
    i = 0
    while z < zf:
        a, b, yc = PB(z)
        rs = 0.05 + 0.13 * min(a, 0.42) / 0.42
        for k_, ang in enumerate(fileiras):
            zz = z + (rs * 0.9 if k_ % 2 else 0.0)
            q = PB.ponto(zz, ang, -0.02)
            nn = unit(np.array([q[0], q[1] - PB(zz)[2], 0]) + np.array([0, -0.6, 0]))
            R = base_y(nn)
            m.tubo("pele2", [tuple(q - nn * 0.02), tuple(q + nn * rs * 0.55)], [rs * 0.7, rs * 0.55], k=0.03)
            m.prisma_n("pele2", q + nn * rs * 0.7, 10, rs, rs * 0.22, ch=rs * 0.08, rot=R)
            m.cone("pele2", q + nn * rs * 0.45, q + nn * rs * 1.2, rs * 0.4, rs * 0.75, op=SUBTRAIR)
            if ganchos[0] <= zz <= ganchos[1] and (i + k_) % 2 == 0:
                base = q + nn * rs * 0.55
                m.lamina("osso", base, base + nn * rs * 1.25 - np.array([0, 0, rs * 0.9]), rs * 0.32, rs * 0.16, (1, 0, 0), k=0.0)
        z += rs * 2.0
        i += 1
    # fotóforos na ponta
    for zz in np.linspace(L * 0.7, L * 0.95, 4):
        q = PB.ponto(zz, 0, -0.005)
        m.prisma_n("luz", q, 6, max(PB(zz)[0] * 0.25, 0.02), 0.025, rot=base_y((0, 1, 0)))
    rel = mar.relevo_rocha(amp=0.008, freq=3.0, oit=3, sem=len(nome), torcer=0.8, crista=0.006, crista_freq=4.0)
    passo = 0.026 * FATOR
    amax = PB.a.max() + 0.35
    ms = malhar(m, (-amax, -amax, -0.25), (amax, amax, L + 0.15), passo,
                {"pele": tri(2600), "pele2": tri(2400), "osso": tri(500), "luz": tri(100)},
                extra={"pele": (rel, 0.08)}, banda=1.8, eps_normal=0.02, angulo_duro=DUROS,
                manter=("luz", "osso", "pele2"))
    return montar(nome, ms, 0.2)


def lula_braco():
    return _braco_lula("lula_braco", [(0.0, 0.44, 0.4, 0), (1.5, 0.37, 0.33, 0), (4.0, 0.26, 0.23, 0),
                                       (6.5, 0.15, 0.14, 0), (8.6, 0.07, 0.07, 0), (9.4, 0.02, 0.02, 0)],
                       (0.3, 8.6, [150, -150]), (1.2, 6.8))


def lula_tentaculo():
    return _braco_lula("lula_tentaculo", [(0.0, 0.3, 0.27, 0), (2.0, 0.22, 0.2, 0), (10.5, 0.17, 0.16, 0),
                                           (12.6, 0.33, 0.27, 0), (14.6, 0.29, 0.23, 0), (16.2, 0.07, 0.07, 0),
                                           (16.7, 0.02, 0.02, 0)],
                       (11.2, 16.0, [132, 166, -166, -132]), (11.5, 15.6))


# =============================================================================
#  SERPENTE-LEVIATÃ DO ABISMO (~74 m) — silhueta colossal ao longe
# =============================================================================
PERFIL_SERPENTE = Perfil([
    (-31.5, 1.15, 1.25, -0.1), (-29.0, 1.65, 1.8, 0.0), (-24.0, 1.95, 2.15, 0.0), (-14.0, 2.1, 2.3, 0.0),
    (0.0, 2.0, 2.2, 0.0), (12.0, 1.72, 1.88, 0.0), (24.0, 1.22, 1.32, 0.0), (32.0, 0.62, 0.7, 0.0),
    (36.5, 0.18, 0.24, 0.0)])


def serpente():
    PS = PERFIL_SERPENTE
    m = Duro(["pele", "placa", "osso", "luz", "olho"])
    P = "pele"
    rng = np.random.default_rng(990)
    PS.corpo(m, P, passo=0.9, k=0.8)
    # crânio anguloso: cunha de planos com focinho baixo e mandíbula
    m.elipsoide(P, (0, 0.1, -34.0), (1.5, 1.2, 3.6), op=TEMP_INICIO)
    m.plano(P, unit((0, 1, -0.25)), (0, 1.05, -34.0), op=TEMP_INTERSECTAR)
    for sx in (-1, 1):
        m.plano(P, unit((sx, 0.35, -0.35)), (sx * 1.15, 0.4, -34.5), op=TEMP_INTERSECTAR)
    m.gravar(P, 0.35)
    m.elipsoide(P, (0, -0.95, -34.3), (1.25, 0.55, 3.4), k=0.4)
    m.caixa(P, (0, -0.5, -36.5), (1.4, 0.12, 2.2), rot=rot_euler(x=-8), op=SUBTRAIR)
    for sx in (-1, 1):
        # dentes nas duas arcadas
        for z in np.arange(-37.2, -33.6, 0.42):
            for (y, sy) in ((-0.38, -1), (-0.62, 1)):
                q = np.array([sx * (0.95 - (-33.6 - z) * 0.12), y, z])
                m.lamina("osso", q, q + np.array([0, sy * 0.32, 0.02]), 0.08, 0.05, (0, 0, 1), k=0.0)
        # arcada da sobrancelha, olho aceso e chifres varridos para trás
        m.lamina(P, (sx * 0.7, 0.9, -35.6), (sx * 1.25, 1.05, -32.6), 0.32, 0.18, (0, 1, 0), k=0.15)
        q = np.array([sx * 1.1, 0.55, -34.5])
        m.esfera(P, q, 0.28, op=SUBTRAIR)
        m.elipsoide("olho", q - np.array([sx * 0.06, 0, 0]), (0.18, 0.16, 0.28))
        m.lamina("osso", (sx * 0.85, 1.0, -33.0), (sx * 2.4, 2.6, -27.5), 0.42, 0.28, (0, 1, 0), k=0.1)
        m.lamina("osso", (sx * 1.1, 0.5, -32.4), (sx * 3.0, 0.9, -28.8), 0.3, 0.2, (0, 1, 0), k=0.1)
        # leque de guelras atrás da cabeça
        m.leque(P, (sx * 1.6, 0.2, -30.5), (sx * 0.6, 0.0, 1.0), (sx * 0.3, 1, 0.0), 2.6, 95, 0.12, n_raios=6, raio_raio=0.09, k=0.08)
        # barbatanas peitorais pequenas
        pe = [(sx * 1.6, -1.1, -26.0), (sx * 3.6, -1.6, -24.6), (sx * 3.4, -1.7, -23.9), (sx * 1.5, -1.3, -24.2)]
        nadadeira(m, P, pe, normal_poligono(pe), 0.08, 0.2, k=0.15)
        # linha lateral bioluminescente
        for z in np.arange(-29.0, 33.0, 1.3):
            q = PS.ponto(z, sx * 98, -0.01)
            m.prisma_n("luz", q, 6, max(0.05, PS(z)[0] * 0.05), 0.05, rot=base_y((sx, 0, 0)))
    # espinhos dorsais (silhueta serrilhada)
    for z in np.arange(-29.0, 34.0, 1.45):
        a, b, yc = PS(z)
        h = 0.5 + 1.6 * max(0.0, 1.0 - abs(z + 18) / 40.0)
        q = PS.ponto(z, 0, -0.1)
        m.lamina("osso", q, q + np.array([0, h, 0.7 * h]), 0.22 + 0.12 * b, 0.1 + 0.03 * b, (0, 0, 1), k=0.0)
    # barbatana caudal em leque vertical
    nadadeira(m, P, [(0, 0.1, 31.5), (0, 2.6, 37.5), (0, 0.4, 38.6), (0, -2.0, 37.4), (0, -0.1, 31.8)], (1, 0, 0), 0.07, 0.25, k=0.2)
    # escamas dorsais em telhas e placas ventrais (cascas da pele)
    PS.corpo(m, "placa", passo=0.9, k=0.8)
    placas = []
    for z0 in np.arange(-29.0, 30.0, 2.1):
        placas.append(dict(z0=z0, z1=z0 + 2.35, f0=12, f1=78, t0=-0.05, t1=0.16, ch=0.06,
                           sz=[(z0 + 1.2, 0.09, 0.06)], sf=[(45, 0.08, 0.05)]))
        placas.append(dict(z0=z0 + 0.1, z1=z0 + 2.0, f0=150, f1=180, t0=-0.05, t1=0.1, ch=0.04, esp=False))
        placas.append(dict(z0=z0 + 0.1, z1=z0 + 2.0, f0=-180, f1=-150, t0=-0.05, t1=0.1, ch=0.04, esp=False))
    rel = mar.relevo_rocha(amp=0.03, freq=0.6, oit=3, sem=991, torcer=0.9, crista=0.025, crista_freq=1.2)
    passo = 0.11 * FATOR
    ms = malhar(m, (-4.6, -3.2, -38.6), (4.6, 4.6, 39.0), passo,
                {"pele": tri(7000), "placa": tri(5200), "osso": tri(2600), "luz": tri(500), "olho": tri(80)},
                extra={"pele": (rel, 0.2), "placa": (casca(PS, placas), None)}, banda=1.7, eps_normal=0.08,
                angulo_duro=DUROS, manter=("luz", "olho", "osso"))
    return montar("serpente", ms, 0.18)


# =============================================================================
#  PEIXE DE CARDUME (malha direta facetada, ~1 m: o jogo escala) e ELO
# =============================================================================
def peixe_cardume():
    import trimesh
    zs = np.array([-0.5, -0.42, -0.25, 0.0, 0.2, 0.32, 0.38])
    aa = np.array([0.0, 0.05, 0.085, 0.09, 0.06, 0.025, 0.012])
    bb = np.array([0.0, 0.07, 0.13, 0.15, 0.1, 0.045, 0.02])
    lados = 6
    V, F = [], []
    for z, a, b in zip(zs, aa, bb):
        for k in range(lados):
            t = math.tau * k / lados
            V.append((math.sin(t) * a, math.cos(t) * b, z))
    for i in range(len(zs) - 1):
        for k in range(lados):
            a0 = i * lados + k
            a1 = i * lados + (k + 1) % lados
            b0 = a0 + lados
            b1 = a1 + lados
            F += [(a0, b0, a1), (a1, b0, b1)]
    base = len(V)
    # cauda em forquilha e dorsal (lâminas finas de dupla face)
    for tri_ in (((0, 0.01, 0.36), (0, 0.17, 0.56), (0, 0.04, 0.47)), ((0, -0.01, 0.36), (0, -0.15, 0.55), (0, -0.04, 0.47)),
                 ((0, 0.13, -0.05), (0, 0.22, 0.1), (0, 0.11, 0.15))):
        i0 = len(V)
        V += list(tri_)
        F += [(i0, i0 + 1, i0 + 2), (i0, i0 + 2, i0 + 1)]
    mm = trimesh.Trimesh(np.array(V, float), np.array(F), process=True)
    mm = trimesh.graph.smooth_shade(mm, angle=math.radians(25))
    c = np.zeros((len(mm.vertices), 4), np.uint8)
    c[:, 0] = 255
    c[:, 1] = 128
    c[:, 3] = 255
    mm.visual.vertex_colors = c
    return {"peixe_cardume__pal": mm}


def elo():
    """Elo de corrente (estádio de seção octogonal): 0.56 x 0.34 m, eixo Y."""
    import trimesh
    M = MalhaDireta()
    pts = []
    r, h = 0.11, 0.11
    for t in np.linspace(0, math.pi, 7):
        pts.append((math.cos(t) * r, h + math.sin(t) * r, 0))
    for t in np.linspace(math.pi, math.tau, 7):
        pts.append((math.cos(t) * r, -h + math.sin(t) * r, 0))
    pts.append(pts[0])
    M.tubo(np.array(pts), np.full(len(pts), 0.05), 6, 0.8, tampa=False)
    mm = M.malha()
    mm = trimesh.Trimesh(mm.vertices, mm.faces, process=True)
    mm = trimesh.graph.smooth_shade(mm, angle=math.radians(35))
    c = np.zeros((len(mm.vertices), 4), np.uint8)
    c[:, 0] = 210
    c[:, 1] = 140
    c[:, 3] = 255 - 16 * SLOTS["metal"]
    mm.visual.vertex_colors = c
    return {"elo__pal": mm}


# =============================================================================
#  RUÍNAS DO TALASSOR: pilone partido, arco-portal segmentado e cabo pesado
# =============================================================================
def pilone():
    m = Duro(["placa", "metal", "ouro", "luz"])
    rng = np.random.default_rng(1001)
    A = "placa"
    m.prisma_n(A, (0, 20.0, 0), 8, 3.0, 20.0, ch=0.3, fase=math.pi / 8)
    # sapata em degraus e contrafortes
    m.prisma_n(A, (0, 1.2, 0), 8, 4.4, 1.2, ch=0.35, fase=math.pi / 8)
    m.prisma_n("metal", (0, 3.0, 0), 8, 3.7, 0.6, ch=0.2, fase=math.pi / 8)
    for i in range(4):
        a = math.tau * i / 4 + math.pi / 4
        d = np.array([math.sin(a), 0, math.cos(a)])
        pts = [d * 2.6 + np.array([0, 0.0, 0]), d * 7.4 + np.array([0, 0.0, 0]), d * 2.9 + np.array([0, 12.5, 0])]
        nadadeira(m, A, pts, unit(np.cross(d, (0, 1, 0))), 0.45, 0.25, k=0.0)
    # faces: canal vertical cavado com filete de luz ou grelhas de respiro
    for i in range(8):
        a = math.tau * i / 8
        d = np.array([math.sin(a), 0, math.cos(a)])
        t = np.array([math.cos(a), 0, -math.sin(a)])
        Rf = np.stack([t, np.array([0.0, 1.0, 0.0]), d], axis=1)
        for (y0, y1) in ((7.5, 16.5), (19.5, 28.5)):
            m.caixa(A, d * 3.0 + np.array([0, (y0 + y1) / 2, 0]), (0.42, (y1 - y0) / 2, 0.22), rot=Rf, op=SUBTRAIR)
            if i % 2 == 0:
                m.caixa("luz", d * 2.86 + np.array([0, (y0 + y1) / 2, 0]), (0.16, (y1 - y0) / 2 - 0.3, 0.08), rot=Rf)
            else:
                for yy in np.arange(y0 + 0.6, y1 - 0.4, 0.55):
                    m.caixa("metal", d * 2.88 + np.array([0, yy, 0]), (0.4, 0.07, 0.14), rot=Rf @ rot_euler(x=30))
        m.caixa(A, d * 3.05 + np.array([0, 33.0, 0]), (0.9, 1.2, 0.1), rot=Rf, op=SUBTRAIR)
    # colares com orlas de ouro e parafusos
    for y in (6.0, 18.0, 30.0):
        m.prisma_n("metal", (0, y, 0), 8, 3.5, 0.75, ch=0.22, fase=math.pi / 8)
        m.prisma_n("ouro", (0, y + 0.82, 0), 8, 3.38, 0.08, ch=0.03, fase=math.pi / 8)
        m.prisma_n("ouro", (0, y - 0.82, 0), 8, 3.38, 0.08, ch=0.03, fase=math.pi / 8)
        for i in range(16):
            a = math.tau * (i + 0.5) / 16
            d = np.array([math.sin(a), 0, math.cos(a)])
            m.parafuso("ouro", d * 3.52 + np.array([0, y + 0.35, 0]), d, 0.1, 0.07)
            m.parafuso("ouro", d * 3.52 + np.array([0, y - 0.35, 0]), d, 0.1, 0.07)
    # topo partido: corte inclinado, oco por dentro, lascas e vigas expostas
    corte_n = unit((0.42, 1.0, 0.25))
    corte_p = np.array([0, 36.0, 0])
    for c in (A, "metal", "luz", "ouro"):
        m.plano(c, corte_n, corte_p, op=INTERSECTAR)
    m.cilindro(A, (0, 37.0, 0), 7.0, 2.4, op=SUBTRAIR)
    for i in range(9):
        a = rng.uniform(0, math.tau)
        d = np.array([math.sin(a), 0, math.cos(a)])
        y = 36.0 - (d @ np.array([0.42, 0, 0.25])) * 3.0 + rng.uniform(-0.8, 0.4)
        m.caixa(A, d * 3.0 + np.array([0, y, 0]), (rng.uniform(0.5, 1.1), rng.uniform(0.5, 1.4), 0.8),
                rot=rot_euler(rng.uniform(-40, 40), math.degrees(a), rng.uniform(-30, 30)), op=SUBTRAIR)
    for y in (32.0, 34.5):
        m.prisma_n("metal", (0, y, 0), 8, 2.45, 0.14, ch=0.04, fase=math.pi / 8)
    for (a, inc, L) in ((0.3, 18, 6.5), (2.4, -25, 5.0), (4.2, 10, 7.5)):
        d = np.array([math.sin(a), 0, math.cos(a)])
        base = d * 1.6 + np.array([0, 31.5, 0])
        ponta = base + unit(np.array([0, 1, 0]) + d * math.tan(math.radians(inc)) + np.array([0.1, 0, 0])) * L
        R = quadro(unit(np.cross(ponta - base, (1, 0, 0))), ponta - base)
        m.bloco("metal", (base + ponta) / 2, (0.22, 0.22, L / 2), ch=0.06, rot=R)
        m.bloco("metal", (base + ponta) / 2, (0.08, 0.32, L / 2 - 0.2), ch=0.02, rot=R)
    # cabos pendurados do topo
    for (a, L) in ((1.0, 9.0), (3.3, 13.0), (5.2, 7.0)):
        d = np.array([math.sin(a), 0, math.cos(a)])
        p0 = d * 2.9 + np.array([0, 35.0 - (d @ np.array([0.42, 0, 0.25])) * 3.0, 0])
        pts = [p0, p0 + d * 0.9 + np.array([0, -1.2, 0]), p0 + d * 1.1 + np.array([0, -L * 0.6, 0]), p0 + d * 0.8 + np.array([0, -L, 0])]
        m.cabo("metal", [np.array(p) for p in catmull(pts, 8)], 0.13, 6)
    passo = 0.11 * FATOR
    ms = malhar(m, (-7.8, -0.3, -7.8), (7.8, 42.0, 7.8), passo,
                {"placa": tri(9000), "metal": tri(5500), "ouro": tri(1600), "luz": tri(400)},
                banda=1.6, eps_normal=0.06, angulo_duro=DUROS, manter=("luz", "ouro", "metal"))
    return montar("pilone", ms, 0.18)


def arco_talassor():
    """Arco-portal segmentado (anel octogonal partido), raio médio 20 m, no
    plano XY (passa-se por ele ao longo de Z). Pés em y = -20."""
    m = Duro(["placa", "metal", "ouro", "luz"])
    rng = np.random.default_rng(1011)
    A = "placa"
    R0 = 20.0
    n = 30
    a_ini, a_fim = -118.0, 112.0
    for i in range(n):
        a0 = a_ini + (a_fim - a_ini) * i / n
        a1 = a_ini + (a_fim - a_ini) * (i + 1) / n
        am = math.radians((a0 + a1) / 2)
        d = np.array([math.sin(am), math.cos(am), 0])
        t = np.array([math.cos(am), -math.sin(am), 0])
        Rs = np.stack([t, d, np.array([0, 0, 1.0])], axis=1)
        L = math.radians(a1 - a0) * R0
        alto = 1.55 if i % 2 == 0 else 1.35
        c = d * R0
        m.bloco(A, c, (L * 0.5 - 0.04, alto, 1.5), ch=0.17, rot=Rs)
        m.bloco("metal", c - d * 0.2, (L * 0.5 + 0.05, alto * 0.8, 1.15), ch=0.2, rot=Rs)
        if i % 2 == 0:
            m.caixa(A, c + d * alto, (L * 0.32, 0.16, 0.95), rot=Rs, op=SUBTRAIR)
            m.caixa("luz", c + d * (alto - 0.12), (L * 0.26, 0.06, 0.6), rot=Rs)
            m.caixa("luz", c - d * (alto - 0.05), (L * 0.3, 0.06, 0.35), rot=Rs)
        else:
            m.caixa(A, c + np.array([0, 0, 1.5]), (L * 0.32, 0.8, 0.12), rot=Rs, op=SUBTRAIR)
            m.caixa(A, c + np.array([0, 0, -1.5]), (L * 0.32, 0.8, 0.12), rot=Rs, op=SUBTRAIR)
        if i % 3 == 1:
            m.bloco("ouro", c + t * (L * 0.5), (0.12, alto + 0.12, 1.62), ch=0.05, rot=Rs)
            for sz in (-1, 1):
                m.parafuso("ouro", c + d * alto + np.array([0, 0, sz * 1.1]), d, 0.12, 0.08)
    # pontas partidas (lascas) e ferragens penduradas
    for a in (a_ini, a_fim):
        am = math.radians(a)
        d = np.array([math.sin(am), math.cos(am), 0])
        for k in range(5):
            p = d * (R0 + rng.uniform(-1.2, 1.2)) + np.array([0, 0, rng.uniform(-1.2, 1.2)])
            m.caixa(A, p, (rng.uniform(0.5, 1.0), rng.uniform(0.4, 0.9), rng.uniform(0.4, 0.9)),
                    rot=rot_euler(*rng.uniform(-50, 50, 3)), op=SUBTRAIR)
        p0 = d * (R0 - 1.4)
        pts = [p0, p0 + np.array([0.3, -2.5, 0.2]), p0 + np.array([0.5, -6.0, 0.3])]
        m.cabo("metal", [np.array(p) for p in catmull(pts, 6)], 0.14, 6)
    passo = 0.12 * FATOR
    ms = malhar(m, (-22.5, -12.0, -2.2), (22.5, 22.5, 2.2), passo,
                {"placa": tri(9000), "metal": tri(4000), "ouro": tri(1400), "luz": tri(500)},
                banda=1.6, eps_normal=0.06, angulo_duro=DUROS, manter=("luz", "ouro"))
    return montar("arco_talassor", ms, 0.2)


def cabo_pesado():
    """Trecho de 10 m de cabo de ancoragem (eixo Y, de 0 a 10)."""
    m = Duro(["metal", "ouro"])
    m.prisma_n("metal", (0, 5.0, 0), 8, 0.3, 5.0, ch=0.06)
    for y in (1.25, 3.75, 6.25, 8.75):
        m.prisma_n("metal", (0, y, 0), 8, 0.44, 0.2, ch=0.06)
        m.prisma_n("ouro", (0, y, 0), 8, 0.47, 0.05, ch=0.02)
    for y in np.arange(0.3, 10.0, 0.62):
        m.caixa("metal", (0, y, 0), (0.33, 0.035, 0.33), rot=rot_euler(y=45), op=SUBTRAIR)
    ms = malhar(m, (-0.6, -0.1, -0.6), (0.6, 10.1, 0.6), 0.03 * FATOR, {"metal": tri(1400), "ouro": tri(300)},
                banda=1.6, angulo_duro=DUROS, manter=("ouro",))
    return montar("cabo_pesado", ms, 0.3, lod=False)


PECAS = {
    "baleia_ciborgue": baleia_ciborgue,
    "tubarao": lambda: tubarao(False),
    "tubarao_ciborgue": lambda: tubarao(True),
    "manta": manta,
    "agua_viva_g": agua_viva_g,
    "lula": lula,
    "lula_braco": lula_braco,
    "lula_tentaculo": lula_tentaculo,
    "serpente": serpente,
    "peixe_cardume": peixe_cardume,
    "elo": elo,
    "pilone": pilone,
    "arco_talassor": arco_talassor,
    "cabo_pesado": cabo_pesado,
}


# =============================================================================
#  Cache e saída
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
        t1 = time.time()
        print(nome, flush=True)
        malhas = fn()
        for no, mm in malhas.items():
            b = mm.bounds
            print("  %s: %d tri  [%.2f %.2f %.2f] .. [%.2f %.2f %.2f]  (%.1fs)" % (no, len(mm.faces), *b[0], *b[1], time.time() - t1), flush=True)
        _salvar_cache(nome, malhas)
        todas.update(malhas)
    sdf.exportar(todas, saida)
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

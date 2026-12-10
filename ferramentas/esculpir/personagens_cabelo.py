"""
GALÁXIA X — cabelo esculpido (mechas) para os bustos e corpos.

O cabelo não é uma touca lisa: é uma base fina (o couro cabeludo coberto)
mais MECHAS (tubos afinando nas pontas) que nascem na linha do cabelo e
seguem um campo de penteado — como um escultor faz o cabelo em argila.
Entre as mechas ficam vincos secos (uniões com k pequeno) que o dual
contouring preserva.

Cores dos vértices do cabelo (lidas pelo shader):
    R = oclusão   G = posição ao longo da mecha (0 raiz .. 1 ponta)
    B = ângulo do fio no plano tangente (brilho anisotrópico Kajiya-Kay)
    A = sorteio por mecha (mechas claras / luzes)
"""
import math

import numpy as np

import humano_sdf as H
from sdf import Modelo, TEMP_INICIO, TEMP_UNIR, TEMP_SUBTRAIR

C_CRANIO = np.array([0.0, 0.35, 0.1])


def nzv(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-12)


def linha_cabelo(theta_graus, estilo):
    """Altura (y, unidades da cabeça) da linha do cabelo por azimute
    (0 = testa, 90 = orelha, 180 = nuca)."""
    a = np.array([0, 25, 45, 62, 75, 88, 100, 120, 140, 160, 180.0])
    y = np.array([0.86, 0.84, 0.74, 0.62, 0.42, 0.30, 0.42, 0.40, -0.10, -0.45, -0.55]) - estilo.get("baixa", 0.0) * np.array([1, 1, 0.8, 0.5, 0.2, 0, 0, 0, 0, 0, 0])
    if estilo.get("entradas", 0):
        y = y + estilo["entradas"] * np.exp(-((a - 38) / 16) ** 2) * 0.12
    return np.interp(np.abs(theta_graus), a, y)


class Escalpo:
    """Consulta a superfície da pele (SDF) — e de colisores — para apoiar as mechas."""

    def __init__(self, pele_m, e, colisor=None):
        self.m = pele_m
        self.e = e
        self.C = C_CRANIO * e
        self.colisor = colisor

    def dist(self, p):
        return H.avaliar(self.m, p)[:, 0]

    def normal(self, p):
        return H.gradiente(self.m, p, 0, eps=0.004 * self.e)

    def superficie(self, dirs):
        dirs = dirs / np.linalg.norm(dirs, axis=1, keepdims=True)
        lo = np.full(len(dirs), 0.2 * self.e)
        hi = np.full(len(dirs), 1.8 * self.e)
        for _ in range(26):
            mid = (lo + hi) * 0.5
            d = self.dist(self.C + dirs * mid[:, None])
            dentro = d < 0
            lo = np.where(dentro, mid, lo)
            hi = np.where(dentro, hi, mid)
        return self.C + dirs * ((lo + hi) * 0.5)[:, None]

    def assentar(self, p, h, so_empurrar=None):
        """Leva p para a distância h da pele (onde so_empurrar: só afasta)."""
        for _ in range(3):
            d = self.dist(p)
            n = self.normal(p)
            delta = d - h
            if so_empurrar is not None:
                delta = np.where(so_empurrar, np.minimum(delta, 0.0), delta)
            p = p - n * delta[:, None]
        return self.afastar(p, h)

    def afastar(self, p, folga):
        """Empurra para fora do colisor (corpo/roupa), se houver."""
        if self.colisor is None:
            return p
        cm, ci = self.colisor
        for _ in range(3):
            d = H.avaliar(cm, p)[:, ci]
            dentro = d < folga
            if not dentro.any():
                break
            n = H.gradiente(cm, p, ci, eps=0.01)
            p = p + n * np.where(dentro, folga - d, 0.0)[:, None]
        return p


def _raizes(esc, n, estilo, camada, rng):
    """Raízes das mechas espalhadas no couro cabeludo (Fibonacci + jitter)."""
    i = np.arange(n * 4) + 0.5
    phi = np.arccos(1 - 2 * i / (n * 4))
    th = math.pi * (1 + 5 ** 0.5) * i
    d = np.stack([np.sin(phi) * np.sin(th), np.cos(phi), -np.sin(phi) * np.cos(th)], 1)
    d += rng.normal(0, 0.03, d.shape)
    s = esc.superficie(d)
    e = esc.e
    theta = np.degrees(np.arctan2(s[:, 0], -s[:, 2]))
    yl = linha_cabelo(theta, estilo) * e
    ok = s[:, 1] > yl
    orelha = (np.abs(s[:, 0]) > 0.55 * e) & (s[:, 1] < 0.48 * e) & (s[:, 1] > -0.4 * e) & (np.abs(s[:, 2]) < 0.32 * e)
    ok &= ~orelha
    if "y_min" in camada:
        ok &= s[:, 1] > camada["y_min"] * e
    if "y_max" in camada:
        ok &= s[:, 1] < camada["y_max"] * e
    s = s[ok]
    theta = theta[ok]
    if len(s) > n:
        idx = rng.choice(len(s), n, replace=False)
        s, theta = s[idx], theta[idx]
    borda = (s[:, 1] - linha_cabelo(theta, estilo) * e) / e
    return s, borda


def raizes_linha(esc, estilo, passo_graus=3.2, th_max=105, rng=None):
    """Raízes exatamente sobre a linha do cabelo (define a borda com nitidez)."""
    th = np.arange(-th_max, th_max + 1e-6, passo_graus)
    if rng is not None:
        th = th + rng.uniform(-0.8, 0.8, len(th))
    yl = linha_cabelo(th, estilo) * esc.e + 0.012 * esc.e
    t = np.radians(th)
    lo = np.full(len(th), -1.2)
    hi = np.full(len(th), 1.4)
    for _ in range(22):
        mid = (lo + hi) * 0.5
        d = np.stack([np.sin(t) * np.cos(mid), np.sin(mid), -np.cos(t) * np.cos(mid)], 1)
        y = esc.superficie(d)[:, 1]
        acima = y > yl
        hi = np.where(acima, mid, hi)
        lo = np.where(acima, lo, mid)
    d = np.stack([np.sin(t) * np.cos(lo), np.sin(lo), -np.cos(t) * np.cos(lo)], 1)
    s = esc.superficie(d)
    orelha = (np.abs(s[:, 0]) > 0.55 * esc.e) & (s[:, 1] < 0.48 * esc.e) & (s[:, 1] > -0.4 * esc.e) & (np.abs(s[:, 2]) < 0.32 * esc.e)
    return s[~orelha]


def _campo(p, estilo, e):
    """Direção do penteado no ponto p (antes de projetar no plano tangente)."""
    tipo = estilo["tipo"]
    x, y, z = p[:, 0] / e, p[:, 1] / e, p[:, 2] / e
    F = np.zeros_like(p)
    if tipo in ("para_tras", "longo", "lateral"):
        F[:, 2] = 1.0
        F[:, 1] = -0.35 - 0.6 * np.clip(-y + 0.4, 0, 1)
        lado = estilo.get("risca", None)
        if lado is not None:
            if tipo == "lateral":
                # tudo penteado para +X, exceto o lado de lá da risca
                s = np.where(x < lado, -1.0, 1.0)
                topo = np.clip((y - 0.6) / 0.5, 0, 1)
                F[:, 0] += s * (0.25 + 0.9 * topo) * np.where(s > 0, 1.0, 0.6)
                F[:, 2] *= 0.8
            else:
                w = np.exp(-((x - lado) / 0.35) ** 2) * np.clip((z + 0.3) / -0.8 + 0.6, 0.0, 1.0)
                F[:, 0] += np.sign(x - lado + 1e-6) * (0.9 * w + 0.15)
                F[:, 2] *= 1.0 - 0.4 * w
        if tipo == "longo":
            atras = np.clip((z - 0.1) / 0.4, 0, 1)
            F[:, 1] -= 1.6 * atras
    elif tipo in ("coque", "rabo"):
        B = np.array(estilo["alvo"]) * e
        F = B[None, :] - p
        F[:, 1] += 0.05 * e
    return F / np.maximum(np.linalg.norm(F, axis=1, keepdims=True), 1e-9)


def _touca(m, p, e, estilo, tabela_fn, esc=None):
    """Base fina do cabelo: a pele inflada, recortada pela linha do cabelo
    com transição suave (não fica "peruca")."""
    esp = estilo.get("touca", 0.015) * e
    tab, y0, dy, da = tabela_fn(p)
    H.radial(m, "cabelo", tab + esp, y0, dy, da, op=TEMP_INICIO)
    ca = p["cranio_alt"]
    m.elipsoide("cabelo", (0, (0.62 + 0.1 * ca) * e, 0.3 * e), (0.66 * e + esp, (0.64 + 0.1 * ca) * e + esp, 0.62 * e + esp), k=0.2 * e,
                op=TEMP_UNIR)
    # rosto (abaixo da linha do cabelo), orelhas e nuca
    yf = 0.86 - estilo.get("entradas", 0) * 0.02
    m.elipsoide("cabelo", (0, -0.3 * e, -0.72 * e), (0.68 * e, (yf + 0.3 + 0.09) * e, 0.8 * e), k=0.05 * e, op=TEMP_SUBTRAIR)
    for sx in (-1, 1):
        m.elipsoide("cabelo", (sx * 0.72 * e, 0.1 * e, 0.05 * e), (0.3 * e, 0.42 * e, 0.38 * e), k=0.05 * e, op=TEMP_SUBTRAIR)
        m.caixa("cabelo", (sx * 0.75 * e, -0.1 * e, -0.45 * e), (0.3 * e, 0.45 * e, 0.45 * e), k=0.05 * e, op=TEMP_SUBTRAIR)
    m.caixa("cabelo", (0, -1.4 * e, 0.4 * e), (1.2 * e, 0.85 * e, 1.0 * e), k=0.08 * e, op=TEMP_SUBTRAIR)
    if esc is not None:
        # borda da base seguindo a linha do cabelo (um pouco acima dela, escondida
        # sob a primeira fileira de mechas): elipsoides recortando por baixo
        th = np.arange(-150.0, 150.1, 3.0)
        yl = linha_cabelo(th, estilo) * e + 0.035 * e
        t = np.radians(th)
        lo = np.full(len(th), -1.2)
        hi = np.full(len(th), 1.4)
        for _ in range(20):
            mid = (lo + hi) * 0.5
            d = np.stack([np.sin(t) * np.cos(mid), np.sin(mid), -np.cos(t) * np.cos(mid)], 1)
            acima = esc.superficie(d)[:, 1] > yl
            hi = np.where(acima, mid, hi)
            lo = np.where(acima, lo, mid)
        d = np.stack([np.sin(t) * np.cos(lo), np.sin(lo), -np.cos(t) * np.cos(lo)], 1)
        S = esc.superficie(d)
        up = np.array([0, 1.0, 0])
        for i in range(len(th) - 1):
            a_, b_ = S[i], S[i + 1]
            xa = b_ - a_
            L = float(np.linalg.norm(xa))
            if L < 1e-6:
                continue
            xa /= L
            rad = nzv(np.array([(a_ + b_)[0], 0.0, (a_ + b_)[2]]))
            ya = up - xa * xa.dot(up) - rad * rad.dot(up)
            ya = nzv(ya)
            za = np.cross(xa, ya)
            R = np.stack([xa, ya, za], axis=1)
            m.caixa("cabelo", (a_ + b_) * 0.5 - ya * 0.5 * e, (L * 0.5 + 0.05 * e, 0.5 * e, 0.6 * e), rot=R, k=0.012 * e,
                    op=TEMP_SUBTRAIR)
    m.gravar("cabelo", k=0.004 * e)


def mechas(pele_m, p, estilo, tabela_fn, semente=1, colisor=None):
    """Modelo do cabelo (campos "cabelo" e, se houver rabo, "rabo"/"elastico")."""
    e = p["esc"]
    rng = np.random.default_rng(semente)
    esc = Escalpo(pele_m, e, colisor)
    campos = ["cabelo"]
    if estilo["tipo"] == "rabo":
        campos += ["rabo", "elastico"]
    m = Modelo(campos)
    fios = []
    if estilo.get("touca", 0) > 0:
        _touca(m, p, e, estilo, tabela_fn, esc)
    luzes = estilo.get("luzes", 0.0)
    for ci, camada in enumerate(estilo["camadas"]):
        n = camada["n"]
        raiz, borda = _raizes(esc, n, estilo, camada, rng)
        if camada.get("linha", False):
            rl = raizes_linha(esc, estilo, camada.get("passo_linha", 3.2), rng=rng)
            raiz = np.concatenate([rl, raiz])
            borda = np.concatenate([np.zeros(len(rl)), borda])
        L = camada["comp"] * e * rng.uniform(0.9, 1.1, len(raiz))
        if "comp_borda" in camada:
            L *= np.clip(0.45 + borda / camada["comp_borda"], 0.45, 1.0)
        if "comp_lado" in camada:
            lado = np.clip((raiz[:, 1] / e - 0.45) / 0.5, 0, 1)
            L *= camada["comp_lado"] + (1 - camada["comp_lado"]) * lado
        r0 = camada["raio"] * e * rng.uniform(0.85, 1.15, len(raiz))
        h0 = camada["altura"] * e
        ns = camada.get("passos", 9)
        # tufos: cada mecha segue a guia mais próxima e converge para ela na ponta
        ng = max(4, int(len(raiz) * camada.get("tufos", 0.12)))
        gi = rng.choice(len(raiz), ng, replace=False)
        from scipy.spatial import cKDTree
        _, dono = cKDTree(raiz[gi]).query(raiz)
        ruido_g = rng.normal(0, camada.get("caos", 0.08), (ns, ng, 3))
        L = L * 0.5 + L[gi][dono] * 0.5
        P = esc.assentar(raiz.copy(), estilo.get("touca", 0.015) * e * 0.5)
        trilha = [P.copy()]
        conv = camada.get("converge", 0.1)
        solto = np.zeros(len(P), bool)
        for i in range(1, ns):
            t = i / (ns - 1)
            F = _campo(P, estilo, e)
            F += ruido_g[i][dono] + rng.normal(0, camada.get("ruido", 0.02), F.shape)
            n_ = esc.normal(P)
            T = F - n_ * (F * n_).sum(1, keepdims=True)
            T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
            if estilo["tipo"] == "longo":
                # abaixo da nuca e atrás das orelhas o cabelo cai livre
                solto |= (P[:, 1] < -0.3 * e) & (P[:, 2] > -0.25 * e)
                cai = np.array([0.0, -1.0, 0.1])
                T = np.where(solto[:, None], cai[None, :] + 0.15 * T, T)
                T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
            P = P + T * (L / (ns - 1))[:, None]
            P = P + (P[gi][dono] - P) * conv * t
            vol = camada.get("volume", 0.0) * e * math.sin(t * math.pi) * np.clip((P[:, 1] / e - 0.7) / 0.4, 0, 1)
            h = h0 * (0.3 + 0.7 * math.sin(min(t * 1.6, 1.0) * math.pi * 0.5)) + vol
            P = esc.assentar(P, h, so_empurrar=solto if solto.any() else None)
            trilha.append(P.copy())
        trilha = np.array(trilha)
        perfil_pad = [0.3, 0.8, 1.0, 1.0, 0.92, 0.8, 0.65, 0.45, 0.25] if camada.get("fita", estilo.get("fita", False)) else \
            [0.6, 0.95, 1.0, 0.95, 0.85, 0.7, 0.55, 0.4, 0.28]
        perfil = camada.get("perfil", perfil_pad)
        perfil = np.interp(np.linspace(0, 1, ns), np.linspace(0, 1, len(perfil)), perfil)
        kk = camada.get("k", 0.006) * e
        luz_tufo = np.where(rng.uniform(0, 1, ng) < luzes, 1.0, rng.uniform(0, 0.5, ng))
        fita = camada.get("fita", estilo.get("fita", False))
        if fita:
            nrm = esc.normal(trilha.reshape(-1, 3)).reshape(trilha.shape)
        for j in range(trilha.shape[1]):
            pts = list(trilha[:, j])
            rr = list(r0[j] * perfil)
            if fita:
                # mecha em fita: faixa achatada deitada sobre a cabeça, bordas nítidas
                _fita_mecha(m, "cabelo", trilha[:, j], r0[j] * perfil * fita, camada.get("esp", 0.03) * e, nrm[:, j], k=camada.get("k_fita", 0.009) * e)
            else:
                m.tubo("cabelo", pts, rr, k=kk, k_interno=kk * 0.6)
            luz = luz_tufo[dono[j]]
            for i, (a, b) in enumerate(zip(pts[:-1], pts[1:])):
                fios.append((a, b, (i + 0.5) / (ns - 1), luz))
    if estilo["tipo"] == "rabo":
        _rabo(m, estilo, e, rng, fios, esc, luzes)
    if estilo["tipo"] == "coque":
        _coque(m, estilo, e, rng, fios)
    if "soltas" in estilo:
        _soltas(m, estilo, e, rng, fios, esc, luzes)
    m.fios = fios
    return m


def _fita_mecha(m, campo, pts, larguras, esp, normais, k=0.0):
    """Mecha achatada: caixas finas encadeadas, largura afinando até a ponta;
    o eixo da largura é perpendicular ao fio e à normal da pele."""
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        d = b - a
        L = float(np.linalg.norm(d))
        if L < 1e-6:
            continue
        d = d / L
        n = normais[i] + normais[i + 1]
        lat = np.cross(d, n)
        if np.linalg.norm(lat) < 1e-6:
            continue
        from sdf import base_y
        w = (larguras[i] + larguras[i + 1]) * 0.25
        m.caixa(campo, (a + b) * 0.5, (w, L * 0.5 + esp * 0.6, esp * 0.5), arred=esp * 0.35, k=k, rot=base_y(d, lat))


def _rabo(m, estilo, e, rng, fios, esc, luzes):
    """Rabo de cavalo alto: elástico + ~50 mechas que sobem, fazem a curva e caem."""
    R = np.array(estilo["alvo"]) * e
    eixo = nzv(estilo.get("eixo_rabo", (0, 0.45, 1.0)))
    u = nzv(np.cross(eixo, [1.0, 0, 0]))
    v = np.cross(eixo, u)
    # elástico
    m.toro("elastico", R + eixo * 0.03 * e, 0.085 * e, 0.028 * e, rot=_base_z(eixo))
    m.elipsoide("rabo", R + eixo * 0.06 * e, (0.1 * e, 0.1 * e, 0.12 * e), k=0.01 * e, rot=_base_z(eixo))
    ctrl = np.array(estilo["linha_rabo"]) * e
    n = estilo.get("n_rabo", 95)
    for j in range(n):
        ang = rng.uniform(0, 2 * math.pi)
        rad = math.sqrt(rng.uniform(0.05, 1.0))
        comp = rng.uniform(0.72, 1.0)
        npt = 16
        ts = np.linspace(0, comp, npt)
        cl = np.array(H.catmull(ctrl, 80))
        idx = np.clip((ts * 79).astype(int), 0, 79)
        base = cl[idx]
        # abertura: estreito no elástico, abre no meio, fecha de leve na ponta
        abre = (0.09 + 0.3 * np.sin(np.clip(ts * 1.6, 0, 1) * math.pi * 0.5) - 0.08 * ts) * e * rad
        onda = 0.025 * e * np.sin(ts * 9 + ang * 3)
        dirs = np.gradient(base, axis=0)
        pts = []
        for i in range(npt):
            d = nzv(dirs[i])
            uu = nzv(np.cross(d, [1.0, 0, 0]))
            vv = np.cross(d, uu)
            pts.append(base[i] + (uu * math.cos(ang) + vv * math.sin(ang)) * abre[i] + vv * onda[i])
        pts = esc.afastar(np.array(pts), 0.06 * e)
        r0 = 0.062 * e * rng.uniform(0.8, 1.2)
        rr = r0 * np.interp(ts / comp, [0, 0.1, 0.5, 0.85, 1.0], [0.55, 1.0, 0.95, 0.55, 0.12])
        m.tubo("rabo", list(pts), list(rr), k=0.008 * e, k_interno=0.005 * e)
        setor = int((ang / (2 * math.pi)) * 7) % 7
        luz = 1.0 if setor in estilo.get("setores_luz", (1, 4)) and rad > 0.45 else rng.uniform(0, 0.5)
        for i, (a, b) in enumerate(zip(pts[:-1], pts[1:])):
            fios.append((a, b, (i + 0.5) / (npt - 1) * comp, luz))


def _coque(m, estilo, e, rng, fios):
    """Coque: base elipsoidal + mechas enroladas em espiral (vincos secos)."""
    B = np.array(estilo["alvo"]) * e
    rc = estilo.get("raio_coque", 0.22) * e
    ax = nzv(estilo.get("eixo_coque", (0, 0.4, 1.0)))
    u = nzv(np.cross(ax, [1.0, 0, 0]))
    v = np.cross(ax, u)
    m.elipsoide("cabelo", B, (rc * 0.85, rc * 0.85, rc * 0.7), k=0.01 * e, rot=base_y_(ax))
    for j in range(16):
        f0 = j / 16 * 2 * math.pi
        pts = []
        for i in range(12):
            t = i / 11
            ang = f0 + t * 2.8
            rr = rc * (0.95 - 0.4 * t)
            pts.append(B + (u * math.cos(ang) + v * math.sin(ang)) * rr + ax * (rc * (0.5 * t - 0.05)))
        m.tubo("cabelo", pts, [0.045 * e * (1 - 0.55 * t) for t in np.linspace(0, 1, 12)], k=0.004 * e)
        for i, (a, b) in enumerate(zip(pts[:-1], pts[1:])):
            fios.append((a, b, 0.5 + 0.5 * i / 11, rng.uniform(0, 0.5)))


def base_y_(eixo):
    from sdf import base_y
    return base_y(eixo)


def _soltas(m, estilo, e, rng, fios, esc, luzes):
    """Mechas soltas emoldurando o rosto: fitas largas e finas, coladas na
    têmpora e soltando-se de leve até a altura da mandíbula."""
    for item in estilo["soltas"]:
        pts0, r = item[0], item[1]
        luz_fixa = item[2] if len(item) > 2 else None
        base = np.array(H.catmull(np.array(pts0) * e, 14))
        tt = np.linspace(0, 1, len(base))
        base = esc.assentar(base, (0.02 + 0.05 * tt) * e)
        n_ = esc.normal(base)
        larg = r * e * 2.7 * np.interp(tt, [0, 0.15, 0.6, 1], [0.5, 1.0, 0.75, 0.1])
        _fita_mecha(m, "cabelo", base, larg, 0.026 * e, n_, k=0.006 * e)
        luz = luz_fixa if luz_fixa is not None else (1.0 if rng.uniform() < luzes * 1.5 else 0.3)
        for i, (a_, b_) in enumerate(zip(base[:-1], base[1:])):
            fios.append((a_, b_, 0.45 + 0.55 * (i + 0.5) / (len(base) - 1), luz))


def _base_z(eixo):
    """Rotação local->mundo cujo eixo Y local aponta para 'eixo' (toro deitado no plano XZ local)."""
    from sdf import base_y
    return base_y(eixo)


def angulo_tangente(n, d):
    up = np.tile(np.array([0, 1.0, 0]), (len(n), 1))
    b1 = np.cross(up, n)
    fraco = np.linalg.norm(b1, axis=1) < 0.15
    b1[fraco] = np.cross(np.array([1.0, 0, 0]), n[fraco])
    b1 /= np.maximum(np.linalg.norm(b1, axis=1, keepdims=True), 1e-9)
    b2 = np.cross(n, b1)
    ang = np.arctan2((d * b2).sum(1), (d * b1).sum(1))
    return np.mod(ang, math.pi)


def normais_suaves(malha, it=8):
    """Média das normais dos vizinhos, 'it' vezes (grafo das arestas)."""
    import scipy.sparse as sp
    n = np.asarray(malha.vertex_normals, float).copy()
    ar = np.asarray(malha.edges_unique)
    nv = len(n)
    W = sp.coo_matrix((np.ones(len(ar) * 2), (np.concatenate([ar[:, 0], ar[:, 1]]), np.concatenate([ar[:, 1], ar[:, 0]]))),
                      shape=(nv, nv)).tocsr()
    for _ in range(it):
        n = n + W.dot(n) * 0.5
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    return n


def aparar_pescoco(malha, e, estilo):
    """Tira os tufos que descem atrás do lóbulo da orelha até a altura da
    mandíbula (de frente viravam uma mancha escura ao lado do rosto).
    Cabelos longos ficam como estão. Mantém normais e cores dos vértices."""
    import trimesh
    if estilo.get("tipo") == "longo" or len(malha.faces) == 0:
        return malha
    v = np.asarray(malha.vertices)
    f = np.asarray(malha.faces)
    c = v[f].mean(1)
    tira = (c[:, 1] < -0.36 * e) & (c[:, 2] < 0.32 * e) & (np.abs(c[:, 0]) > 0.3 * e)
    if not tira.any():
        return malha
    f2 = f[~tira]
    usados = np.unique(f2)
    novo = -np.ones(len(v), int)
    novo[usados] = np.arange(len(usados))
    r = trimesh.Trimesh(v[usados], novo[f2], process=False)
    r.vertex_normals = np.asarray(malha.vertex_normals)[usados]
    if malha.visual.kind == "vertex":
        r.visual.vertex_colors = np.asarray(malha.visual.vertex_colors)[usados]
    return r


def extra_cabelo(fios):
    """G = posição na mecha, B = ângulo do fio, A = sorteio/luzes."""
    a = np.array([f[0] for f in fios])
    b = np.array([f[1] for f in fios])
    tt = np.array([f[2] for f in fios])
    lz = np.array([f[3] for f in fios])
    meio = (a + b) * 0.5
    dirs = b - a
    dirs /= np.maximum(np.linalg.norm(dirs, axis=1, keepdims=True), 1e-9)

    def f(malha, aval):
        from scipy.spatial import cKDTree
        v = np.asarray(malha.vertices)
        # normais suavizadas na própria malha: o volume do cabelo lê como uma
        # massa penteada (as estrias e o brilho por fio vêm do shader), sem o
        # amassado de papel das quinas entre as mechas
        # normal de "volume": elipsoide do crânio em cima, cilindro vertical
        # abaixo (rabo, mechas longas); misturada com a normal da mecha
        # levemente suavizada (a média longa cruzava as duas faces das fitas)
        c = np.zeros_like(v)
        c[:, 1] = np.minimum(v[:, 1], 0.3)
        nv_ = (v - c) / np.array([0.75, 1.0, 0.92]) ** 2
        nv_ /= np.maximum(np.linalg.norm(nv_, axis=1, keepdims=True), 1e-9)
        ng = normais_suaves(malha, 2)
        d_ = (ng * nv_).sum(1)
        ng = np.where((d_ < 0)[:, None], -ng, ng)
        # peso contínuo: onde a fita fica de lado (normal ~ perpendicular ao
        # volume) vale só a normal de volume, sem salto na troca de face
        n = 0.5 * ng * np.abs(d_)[:, None] + 0.55 * nv_
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        malha.vertex_normals = n
        dist, idx = cKDTree(meio).query(v)
        ang = angulo_tangente(n, dirs[idx])
        return np.clip(tt[idx], 0, 1), ang / math.pi, lz[idx]
    return f


# estilos (unidades da cabeça)
ESTILOS = {
    # Vega: curto, grisalho, penteado para trás com risca lateral
    "vega": {"tipo": "para_tras", "risca": 0.22, "entradas": 0.4, "touca": 0.02, "camadas": [
        {"n": 420, "comp": 0.5, "raio": 0.055, "altura": -0.01, "comp_borda": 0.3, "caos": 0.04, "k": 0.004, "linha": True, "tufos": 0.14, "converge": 0.15},
        {"n": 300, "comp": 0.62, "raio": 0.045, "altura": 0.04, "volume": 0.04, "y_min": 0.6, "caos": 0.05, "k": 0.0035, "tufos": 0.1, "converge": 0.25}]},
    # piloto homem: loiro, curto-médio, texturizado, jogado para o lado, volume no topo
    # (mechas em tubo fundidas com k largo: massa penteada com sulcos, sem as
    #  fitas lascadas de antes)
    "piloto_homem": {"tipo": "lateral", "risca": -0.3, "entradas": 0.15, "baixa": 0.06, "touca": 0.028, "luzes": 0.0, "fita": False, "camadas": [
        {"n": 250, "comp": 0.38, "raio": 0.064, "altura": -0.004, "comp_borda": 0.5, "comp_lado": 0.3, "caos": 0.008, "ruido": 0.003, "k": 0.032,
         "linha": True, "passo_linha": 3.0, "tufos": 0.1, "converge": 0.3},
        {"n": 140, "comp": 0.74, "raio": 0.074, "altura": 0.04, "volume": 0.06, "y_min": 0.72, "caos": 0.008, "ruido": 0.003, "k": 0.032,
         "passos": 10, "tufos": 0.08, "converge": 0.4},
        {"n": 60, "comp": 0.64, "raio": 0.06, "altura": 0.085, "volume": 0.05, "y_min": 0.92, "caos": 0.008, "ruido": 0.003, "k": 0.032,
         "passos": 9, "tufos": 0.12, "converge": 0.42}]},
    # piloto mulher: castanho escuro com mechas loiras, rabo de cavalo alto
    "piloto_mulher": {"tipo": "rabo", "baixa": 0.05, "alvo": (0.0, 1.1, 0.46), "eixo_rabo": (0, 0.75, 1.0), "touca": 0.026, "luzes": 0.3, "fita": False,
                      "n_rabo": 110, "setores_luz": (1, 3, 5),
                      "linha_rabo": [(0, 1.12, 0.5), (0, 1.34, 0.78), (0, 1.24, 1.16), (0, 0.72, 1.42), (0, -0.2, 1.46),
                                     (0, -1.1, 1.4), (0, -2.0, 1.44), (0, -2.8, 1.5)],
                      # mechas da frente (loiras) que escapam do rabo e emolduram o rosto até a mandíbula
                      "soltas": [([(-0.32, 0.9, -0.78), (-0.52, 0.65, -0.66), (-0.64, 0.3, -0.5), (-0.68, 0.0, -0.42), (-0.64, -0.25, -0.4)], 0.026, 1.0),
                                 ([(0.3, 0.91, -0.78), (0.5, 0.67, -0.66), (0.62, 0.33, -0.5), (0.66, 0.04, -0.42), (0.62, -0.18, -0.4)], 0.024, 1.0)],
                      "camadas": [
                          {"n": 380, "comp": 1.1, "raio": 0.058, "altura": -0.004, "caos": 0.01, "k": 0.026, "passos": 11, "linha": True,
                           "passo_linha": 2.6, "tufos": 0.1, "converge": 0.1},
                          {"n": 200, "comp": 1.1, "raio": 0.045, "altura": 0.03, "caos": 0.01, "k": 0.026, "passos": 11, "tufos": 0.1,
                           "converge": 0.12}]},
    # Lira: coque alto
    "lira": {"tipo": "coque", "alvo": (0.0, 0.7, 0.78), "raio_coque": 0.24, "eixo_coque": (0, 0.5, 1.0), "touca": 0.0, "baixa": 0.03,
             "soltas": [([(-0.5, 0.82, -0.62), (-0.64, 0.5, -0.5), (-0.7, 0.15, -0.42), (-0.68, -0.2, -0.4)], 0.022)],
             "camadas": [
        {"n": 420, "comp": 0.95, "raio": 0.05, "altura": -0.01, "caos": 0.03, "k": 0.004, "passos": 11, "linha": True, "tufos": 0.12, "converge": 0.08},
        {"n": 280, "comp": 1.0, "raio": 0.034, "altura": 0.03, "caos": 0.04, "k": 0.003, "passos": 11, "tufos": 0.1, "converge": 0.1}]},
    "imperador_3": {"tipo": "coque", "alvo": (0.0, 1.05, 0.55), "raio_coque": 0.2, "eixo_coque": (0, 1.0, 0.6), "touca": 0.0, "camadas": [
        {"n": 420, "comp": 1.0, "raio": 0.045, "altura": -0.01, "caos": 0.02, "k": 0.004, "passos": 11, "linha": True, "tufos": 0.12, "converge": 0.05}]},
    # imperador: cabelo longo, liso, caindo atrás dos ombros
    "imperador_1": {"tipo": "longo", "risca": 0.0, "touca": 0.02, "camadas": [
        {"n": 380, "comp": 2.6, "raio": 0.06, "altura": -0.01, "caos": 0.03, "k": 0.005, "passos": 16, "linha": True, "tufos": 0.1, "converge": 0.12},
        {"n": 260, "comp": 2.7, "raio": 0.042, "altura": 0.04, "caos": 0.04, "k": 0.004, "passos": 16, "tufos": 0.1, "converge": 0.15}]},
}

"""
GALÁXIA X — escultor de alta resolução por campos de distância (SDF).

Cada peça do personagem é descrita como uma lista de primitivas (esferas,
elipsoides, cones arredondados, caixas chanfradas, toros...) combinadas com
uniões/subtrações SUAVES — o mesmo princípio da escultura digital: os
volumes se fundem em músculos contínuos, sem emendas de "bolhas".

Pipeline: avaliação em banda estreita (numba, paralela) -> marching cubes ->
suavização Taubin -> redução de polígonos por erro quadrático -> oclusão de
ambiente e convexidade gravadas nas cores dos vértices -> .glb
"""
import math
import numpy as np
from numba import njit, prange

# tipos de primitiva
ESFERA, ELIPSOIDE, CONE_R, CAIXA, TORO, CILINDRO, PLANO, OCTAEDRO, PRISMA_HEX, TORO_ELI, ESCAMAS, RUIDO = range(12)
# operações
UNIR, SUBTRAIR, INTERSECTAR, TEMP_INICIO, TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR, TEMP_GRAVAR, DESLOCAR = range(9)

NPAR = 12


def rot_euler(x=0.0, y=0.0, z=0.0):
    """Matriz de rotação (graus, ordem YXZ como no Godot) local->mundo."""
    x, y, z = math.radians(x), math.radians(y), math.radians(z)
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return ry @ rx @ rz


def base_y(eixo_y, eixo_x=(1, 0, 0)):
    """Base local->mundo cujo eixo Y aponta para eixo_y."""
    y = np.array(eixo_y, float)
    y /= np.linalg.norm(y)
    x = np.array(eixo_x, float)
    x = x - y * x.dot(y)
    if np.linalg.norm(x) < 1e-6:
        x = np.array([0, 0, 1.0]) - y * y[2]
    x /= np.linalg.norm(x)
    z = np.cross(x, y)
    return np.stack([x, y, z], axis=1)


class Modelo:
    """Lista de primitivas de uma peça, com vários campos (materiais)."""

    def __init__(self, campos):
        self.campos = list(campos)
        self.prims = []
        self._pilha = [(np.eye(3), np.zeros(3))]

    # --- referenciais (para modelar peças em coordenadas de um pivô) -------
    def entrar(self, pos, rot=None):
        """Empilha um referencial local (posição + rotação local->pai)."""
        R0, t0 = self._pilha[-1]
        R = np.eye(3) if rot is None else np.array(rot, float)
        self._pilha.append((R0 @ R, R0 @ np.array(pos, float) + t0))
        return self

    def sair(self):
        self._pilha.pop()
        return self

    def _p(self, p):
        R, t = self._pilha[-1]
        return R @ np.array(p, float) + t

    def _r(self, rot):
        R, _ = self._pilha[-1]
        return R if rot is None else R @ np.array(rot, float)

    def _add(self, tipo, op, campo, k, c, rot, par, raio_bbox):
        ci = self.campos.index(campo)
        c = np.array(c, float)
        rot = np.eye(3) if rot is None else np.array(rot, float)
        p = np.zeros(NPAR)
        p[:len(par)] = par
        self.prims.append((tipo, op, ci, float(k), c, rot.T.copy(), p, raio_bbox))
        return self

    # --- primitivas ------------------------------------------------------
    def esfera(self, campo, c, r, k=0.0, op=UNIR):
        return self._add(ESFERA, op, campo, k, self._p(c), None, [r], r)

    def elipsoide(self, campo, c, raios, k=0.0, rot=None, op=UNIR):
        return self._add(ELIPSOIDE, op, campo, k, self._p(c), self._r(rot), list(raios), max(raios))

    def cone(self, campo, a, b, r1, r2, k=0.0, op=UNIR):
        a = self._p(a)
        b = self._p(b)
        c = (a + b) * 0.5
        raio = np.linalg.norm(b - a) * 0.5 + max(r1, r2)
        return self._add(CONE_R, op, campo, k, c, None, list(a - c) + list(b - c) + [r1, r2], raio)

    def tubo(self, campo, pontos, raios, k=0.0, op=UNIR, k_interno=None):
        """Sequência de cones arredondados (mecha, cauda, dedo)."""
        ki = k * 0.5 if k_interno is None else k_interno
        for i in range(len(pontos) - 1):
            self.cone(campo, pontos[i], pontos[i + 1], raios[i], raios[i + 1], k if i == 0 else ki, op)
        return self

    def caixa(self, campo, c, meia, arred=0.0, k=0.0, rot=None, op=UNIR):
        return self._add(CAIXA, op, campo, k, self._p(c), self._r(rot), list(meia) + [arred], float(np.linalg.norm(meia)))

    def toro(self, campo, c, R, r, k=0.0, rot=None, op=UNIR):
        return self._add(TORO, op, campo, k, self._p(c), self._r(rot), [R, r], R + r)

    def toro_eli(self, campo, c, Rx, Rz, r, k=0.0, rot=None, op=UNIR):
        return self._add(TORO_ELI, op, campo, k, self._p(c), self._r(rot), [Rx, Rz, r], max(Rx, Rz) + r)

    def cilindro(self, campo, c, meia_altura, r, arred=0.0, k=0.0, rot=None, op=UNIR):
        return self._add(CILINDRO, op, campo, k, self._p(c), self._r(rot), [meia_altura, r, arred], math.hypot(meia_altura, r))

    def plano(self, campo, normal, ponto, k=0.0, op=INTERSECTAR):
        R, _ = self._pilha[-1]
        n = R @ np.array(normal, float)
        n /= np.linalg.norm(n)
        q = self._p(ponto)
        return self._add(PLANO, op, campo, k, (0, 0, 0), None, list(n) + [float(n.dot(q))], 1e6)

    def octaedro(self, campo, c, s, k=0.0, rot=None, op=UNIR):
        return self._add(OCTAEDRO, op, campo, k, self._p(c), self._r(rot), [s], s)

    def prisma_hex(self, campo, c, r, meia, k=0.0, rot=None, op=UNIR):
        return self._add(PRISMA_HEX, op, campo, k, self._p(c), self._r(rot), [r, meia], math.hypot(r, meia))

    def gravar(self, campo, k=0.0):
        """Funde o grupo temporário (TEMP_*) no campo."""
        return self._add(ESFERA, TEMP_GRAVAR, campo, k, (0, 0, 0), None, [0.0], 1e6)

    def lamina(self, campo, base, ponta, largura, espessura, eixo_largura, k=0.0, op_temp=TEMP_INICIO):
        """Lâmina/espinho de arestas vivas: cone afinando até a ponta,
        cortado em seção de losango (largura x espessura). Grava no campo."""
        base = np.array(base, float)
        ponta = np.array(ponta, float)
        eixo = ponta - base
        eixo /= np.linalg.norm(eixo)
        u = np.array(eixo_largura, float)
        u = u - eixo * u.dot(eixo)
        u /= np.linalg.norm(u)
        v = np.cross(eixo, u)
        self.cone(campo, base, ponta, largura, max(largura * 0.02, 0.01), 0.0, op_temp)
        for su in (-1, 1):
            for sv in (-1, 1):
                n = su * u / largura + sv * v / espessura
                nn = np.linalg.norm(n)
                # plano: n.(p - base) <= 1  ->  normal n/|n|, ponto base + n/|n|^2
                self.plano(campo, n / nn, base + n / (nn * nn), 0.0, TEMP_INTERSECTAR)
        return self.gravar(campo, k)

    def escamas(self, campo, base, n_ao_redor, passo_linha, altura, y_ini, y_fim, raio_bbox, raio_disco=0.78, fase=0.0, rot=None):
        """Relevo de escamas sobre o que já existe no campo (eixo Y local)."""
        return self._add(ESCAMAS, DESLOCAR, campo, 0.0, self._p(base), self._r(rot),
                         [n_ao_redor, passo_linha, altura, y_ini, y_fim, raio_disco, fase], float(raio_bbox))

    def ruido(self, campo, c, amp, freq, oitavas=4, semente=1, cristas=0.3, estratos=0.0, freq_estratos=2.0, erosao=0.0, raio_bbox=1e3):
        """Deslocamento de rocha (fbm + cristas + estratos) sobre o campo."""
        # a janela de deslocamento (p11) precisa cobrir o relevo inteiro
        # (fbm + estratos); se for menor, pontos internos logo além dela
        # ficam sem relevo e aparecem "cascas" fantasmas dentro da rocha
        return self._add(RUIDO, DESLOCAR, campo, 0.0, self._p(c), self._r(None),
                         [amp, freq, oitavas, semente, cristas, estratos, freq_estratos, erosao, 0, 0, 0, (amp + abs(estratos)) * 1.6 + 0.3], float(raio_bbox))

    def leque(self, campo, raiz, eixo, normal, comprimento, abertura, espessura, n_raios=5, raio_raio=0.08, k=0.05):
        """Barbatana em leque: membrana fina em setor circular, borda
        recortada entre os raios e raios ósseos salientes."""
        raiz = np.array(raiz, float)
        e = np.array(eixo, float)
        e /= np.linalg.norm(e)
        n = np.array(normal, float)
        n = n - e * n.dot(e)
        n /= np.linalg.norm(n)
        b = np.cross(n, e)
        h = math.radians(abertura) * 0.5
        self.esfera(campo, raiz, comprimento, op=TEMP_INICIO)
        self.plano(campo, n, raiz + n * espessura * 0.5, op=TEMP_INTERSECTAR)
        self.plano(campo, -n, raiz - n * espessura * 0.5, op=TEMP_INTERSECTAR)
        self.plano(campo, -e * math.sin(h) + b * math.cos(h), raiz, op=TEMP_INTERSECTAR)
        self.plano(campo, -e * math.sin(h) - b * math.cos(h), raiz, op=TEMP_INTERSECTAR)
        for j in range(n_raios - 1):
            a = -h + 2 * h * (j + 0.5) / (n_raios - 1)
            c = raiz + (e * math.cos(a) + b * math.sin(a)) * comprimento * 1.03
            self.esfera(campo, c, comprimento * 0.16, k=0.04, op=TEMP_SUBTRAIR)
        self.gravar(campo, k)
        for j in range(n_raios):
            a = -h + 2 * h * j / (n_raios - 1)
            fim = raiz + (e * math.cos(a) + b * math.sin(a)) * comprimento * 0.98
            self.cone(campo, raiz, fim, raio_raio, raio_raio * 0.35, k=0.04)
        return self

    def fita(self, campo, pontos, larguras, espessura, eixo_largura=(1, 0, 0), k=0.1):
        """Fita ondulada (folha de alga, capa): caixas finas encadeadas."""
        for i in range(len(pontos) - 1):
            a = self._p(pontos[i])
            b = self._p(pontos[i + 1])
            d = b - a
            L = np.linalg.norm(d)
            R, _ = self._pilha[-1]
            rot = base_y(d, R @ np.array(eixo_largura, float))
            w = (larguras[i] + larguras[i + 1]) * 0.25
            self._add(CAIXA, UNIR, campo, k, (a + b) * 0.5, rot, [w, L * 0.5 + espessura, espessura * 0.5, espessura * 0.45], float(math.hypot(w, L * 0.5)) + espessura)
        return self

    def espelhar(self, ini=0):
        """Duplica (espelhando em X) as primitivas a partir do índice ini."""
        S = np.diag([-1.0, 1.0, 1.0])
        novos = []
        for (tipo, op, ci, k, c, rot_t, p, rb) in self.prims[ini:]:
            c2 = c * np.array([-1, 1, 1.0])
            p2 = p.copy()
            if tipo == CONE_R:
                p2[0] = -p2[0]
                p2[3] = -p2[3]
                rot2 = rot_t
            elif tipo == PLANO:
                p2[0] = -p2[0]
                rot2 = rot_t
            else:
                # rot_t = R^T (mundo->local); espelho: R' = S R S
                R = rot_t.T
                rot2 = (S @ R @ S).T.copy()
            novos.append((tipo, op, ci, k, c2, rot2, p2, rb))
        self.prims.extend(novos)
        return self

    def tamanho(self):
        return len(self.prims)

    def arrays(self):
        n = len(self.prims)
        tipo = np.zeros(n, np.int32)
        op = np.zeros(n, np.int32)
        campo = np.zeros(n, np.int32)
        k = np.zeros(n)
        c = np.zeros((n, 3))
        rot = np.zeros((n, 3, 3))
        par = np.zeros((n, NPAR))
        raio = np.zeros(n)
        for i, (t, o, ci, kk, cc, rr, pp, rb) in enumerate(self.prims):
            tipo[i], op[i], campo[i], k[i], c[i], rot[i], par[i] = t, o, ci, kk, cc, rr, pp
            # intersecções e operações de grupo não podem ser descartadas pela caixa
            raio[i] = 1e9 if o in (INTERSECTAR, TEMP_INTERSECTAR, TEMP_GRAVAR) or t == PLANO else rb + kk
        return tipo, op, campo, k, c, rot, par, raio


# -----------------------------------------------------------------------------
#  Núcleo numba
# -----------------------------------------------------------------------------
@njit(cache=True, fastmath=True)
def _smin(a, b, k):
    if k <= 0.0:
        return min(a, b)
    h = max(k - abs(a - b), 0.0) / k
    return min(a, b) - h * h * k * 0.25


@njit(cache=True, fastmath=True)
def _smax(a, b, k):
    return -_smin(-a, -b, k)


@njit(cache=True, fastmath=True)
def _prim(t, qx, qy, qz, p):
    if t == ESFERA:
        return math.sqrt(qx * qx + qy * qy + qz * qz) - p[0]
    if t == ELIPSOIDE:
        ax = qx / p[0]
        ay = qy / p[1]
        az = qz / p[2]
        k0 = math.sqrt(ax * ax + ay * ay + az * az)
        bx = qx / (p[0] * p[0])
        by = qy / (p[1] * p[1])
        bz = qz / (p[2] * p[2])
        k1 = math.sqrt(bx * bx + by * by + bz * bz)
        if k1 < 1e-9:
            return -min(p[0], min(p[1], p[2]))
        return k0 * (k0 - 1.0) / k1
    if t == CONE_R:
        # cone arredondado de a (raio r1) a b (raio r2) — Inigo Quilez
        ax, ay, az = p[0], p[1], p[2]
        bax, bay, baz = p[3] - ax, p[4] - ay, p[5] - az
        r1, r2 = p[6], p[7]
        l2 = bax * bax + bay * bay + baz * baz
        pax, pay, paz = qx - ax, qy - ay, qz - az
        if l2 < 1e-12:
            return math.sqrt(pax * pax + pay * pay + paz * paz) - max(r1, r2)
        rr = r1 - r2
        a2 = l2 - rr * rr
        il2 = 1.0 / l2
        y = pax * bax + pay * bay + paz * baz
        z = y - l2
        xx = (pax * l2 - bax * y)
        xy = (pay * l2 - bay * y)
        xz = (paz * l2 - baz * y)
        x2 = xx * xx + xy * xy + xz * xz
        y2 = y * y * l2
        z2 = z * z * l2
        k = math.copysign(1.0, rr) * rr * rr * x2
        if math.copysign(1.0, z) * a2 * z2 > k:
            return math.sqrt(x2 + z2) * il2 - r2
        if math.copysign(1.0, y) * a2 * y2 < k:
            return math.sqrt(x2 + y2) * il2 - r1
        return (math.sqrt(x2 * a2 * il2) + y * rr) * il2 - r1
    if t == CAIXA:
        r = p[3]
        dx = abs(qx) - p[0] + r
        dy = abs(qy) - p[1] + r
        dz = abs(qz) - p[2] + r
        ox, oy, oz = max(dx, 0.0), max(dy, 0.0), max(dz, 0.0)
        return math.sqrt(ox * ox + oy * oy + oz * oz) + min(max(dx, max(dy, dz)), 0.0) - r
    if t == TORO:
        a = math.sqrt(qx * qx + qz * qz) - p[0]
        return math.sqrt(a * a + qy * qy) - p[1]
    if t == TORO_ELI:
        # anel elíptico (Rx, Rz) de seção circular r (aproximado)
        ang = math.atan2(qz / p[1], qx / p[0])
        cx = p[0] * math.cos(ang)
        cz = p[1] * math.sin(ang)
        dx = qx - cx
        dz = qz - cz
        rad = math.sqrt(dx * dx + dz * dz)
        sgn = 1.0 if (qx * qx) / (p[0] * p[0]) + (qz * qz) / (p[1] * p[1]) > 1.0 else -1.0
        a = sgn * rad
        return math.sqrt(a * a + qy * qy) - p[2]
    if t == CILINDRO:
        r = p[2]
        dx = math.sqrt(qx * qx + qz * qz) - p[1] + r
        dy = abs(qy) - p[0] + r
        return min(max(dx, dy), 0.0) + math.sqrt(max(dx, 0.0) ** 2 + max(dy, 0.0) ** 2) - r
    if t == PLANO:
        return qx * p[0] + qy * p[1] + qz * p[2] - p[3]
    if t == OCTAEDRO:
        return (abs(qx) + abs(qy) + abs(qz) - p[0]) * 0.57735027
    if t == PRISMA_HEX:
        kx, ky, kz = -0.8660254, 0.5, 0.57735
        px, py, pz = abs(qx), abs(qy), abs(qz)
        d = 2.0 * min(kx * px + ky * py, 0.0)
        px -= d * kx
        py -= d * ky
        cxx = min(max(px, -kz * p[0]), kz * p[0])
        ddx = math.sqrt((px - cxx) ** 2 + (py - p[0]) ** 2) * (1.0 if py - p[0] > 0 else -1.0)
        ddy = pz - p[1]
        return min(max(ddx, ddy), 0.0) + math.sqrt(max(ddx, 0.0) ** 2 + max(ddy, 0.0) ** 2)
    if t == ESCAMAS:
        return -_escamas(qx, qy, qz, p)
    if t == RUIDO:
        return _ruido_desloc(qx, qy, qz, p)
    return 1e9


@njit(cache=True, fastmath=True)
def _hash3(ix, iy, iz, semente):
    h = (ix * 374761393 + iy * 668265263 + iz * 1274126177 + semente * 1442695041) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h = h ^ (h >> 16)
    return (h & 0xFFFFFF) / 16777215.0


@njit(cache=True, fastmath=True)
def _ruido(x, y, z, semente):
    ix = math.floor(x)
    iy = math.floor(y)
    iz = math.floor(z)
    fx = x - ix
    fy = y - iy
    fz = z - iz
    ux = fx * fx * (3 - 2 * fx)
    uy = fy * fy * (3 - 2 * fy)
    uz = fz * fz * (3 - 2 * fz)
    ix = int(ix)
    iy = int(iy)
    iz = int(iz)
    a = _hash3(ix, iy, iz, semente)
    b = _hash3(ix + 1, iy, iz, semente)
    c = _hash3(ix, iy + 1, iz, semente)
    d = _hash3(ix + 1, iy + 1, iz, semente)
    e = _hash3(ix, iy, iz + 1, semente)
    f = _hash3(ix + 1, iy, iz + 1, semente)
    g = _hash3(ix, iy + 1, iz + 1, semente)
    h = _hash3(ix + 1, iy + 1, iz + 1, semente)
    x0 = a + (b - a) * ux
    x1 = c + (d - c) * ux
    x2 = e + (f - e) * ux
    x3 = g + (h - g) * ux
    y0 = x0 + (x1 - x0) * uy
    y1 = x2 + (x3 - x2) * uy
    return y0 + (y1 - y0) * uz


@njit(cache=True, fastmath=True)
def _ruido_desloc(x, y, z, p):
    """Deslocamento de rocha: fbm (p0 amp, p1 freq, p2 oitavas, p3 semente),
    cristas (p4 0..1), estratos (p5 amp, p6 freq), erosão vertical (p7)."""
    amp = p[0]
    fr = p[1]
    soma = 0.0
    norm = 0.0
    a = 1.0
    sem = int(p[3])
    for o in range(int(p[2])):
        n = _ruido(x * fr + o * 17.3, y * fr * (1.0 + p[7]) + o * 3.1, z * fr + o * 9.7, sem + o)
        n = n * (1.0 - p[4]) + (1.0 - abs(2.0 * n - 1.0)) * p[4]
        soma += n * a
        norm += a
        a *= 0.5
        fr *= 2.03
    v = (soma / norm - 0.5) * 2.0 * amp
    if p[5] > 0.0:
        v += math.sin(y * p[6] + _ruido(x * 0.3, y * 0.3, z * 0.3, sem) * 3.0) * p[5]
    return v


@njit(cache=True, fastmath=True)
def _escamas(qx, qy, qz, p):
    """Relevo de escamas imbricadas em coordenadas cilíndricas (eixo Y local,
    a cauda cresce para -Y). p: [n_ao_redor, passo_linha, altura, y_ini,
    y_fim, raio_disco, fase]. Cada escama nasce embaixo da anterior e sobe
    até a borda livre (lado da ponta): o perfil serrilhado de um peixe."""
    n = p[0]
    u = (math.atan2(qx, qz) / 6.283185307 + 0.5) * n
    v = (-qy - p[3]) / p[1] + p[6]
    linha = math.floor(v)
    melhor = 1e9
    hv = 0.0
    for dr in range(-2, 2):
        r = linha + dr
        desl = 0.5 if (int(r) % 2) != 0 else 0.0
        col = math.floor(u - desl + 0.5) + desl
        for dc in range(-1, 2):
            cu = col + dc
            du = u - cu
            if du > n * 0.5:
                du -= n
            if du < -n * 0.5:
                du += n
            dv = v - (r + 0.5)
            dist = math.sqrt(du * du + dv * dv * 0.85)
            if dist < p[5] and r < melhor:
                melhor = r
                # sobe da base (escondida) até a borda livre, borda arredondada
                s = min(max((dv / p[5]) * 0.5 + 0.5, 0.0), 1.0)
                e = min(max((p[5] - dist) / (p[5] * 0.22), 0.0), 1.0)
                hv = (0.25 + 0.75 * s * s) * (e * e * (3.0 - 2.0 * e))
    # some nas pontas da região
    y = -qy
    fade = min(max((y - p[3]) / 0.35, 0.0), 1.0) * min(max((p[4] - y) / 0.35, 0.0), 1.0)
    return hv * p[2] * fade


@njit(cache=True, fastmath=True)
def _avaliar(x, y, z, tipo, op, campo, k, c, rot, par, raio, nf, saida):
    for f in range(nf):
        saida[f] = 1e9
    temp = 1e9
    for i in range(tipo.shape[0]):
        dx = x - c[i, 0]
        dy = y - c[i, 1]
        dz = z - c[i, 2]
        o = op[i]
        rb = raio[i]
        if rb < 1e8:
            # descarte rápido: longe demais para influenciar o campo
            dist2 = dx * dx + dy * dy + dz * dz
            lim = rb + 0.5
            if dist2 > lim * lim:
                f = campo[i]
                if o == UNIR or o == TEMP_UNIR:
                    continue
                if o == SUBTRAIR or o == TEMP_SUBTRAIR:
                    continue
                if o == TEMP_INICIO:
                    temp = math.sqrt(dist2) - rb
                    continue
                if o == DESLOCAR:
                    continue
        qx = rot[i, 0, 0] * dx + rot[i, 0, 1] * dy + rot[i, 0, 2] * dz
        qy = rot[i, 1, 0] * dx + rot[i, 1, 1] * dy + rot[i, 1, 2] * dz
        qz = rot[i, 2, 0] * dx + rot[i, 2, 1] * dy + rot[i, 2, 2] * dz
        d = _prim(tipo[i], qx, qy, qz, par[i])
        f = campo[i]
        if o == UNIR:
            saida[f] = _smin(saida[f], d, k[i])
        elif o == SUBTRAIR:
            saida[f] = _smax(saida[f], -d, k[i])
        elif o == INTERSECTAR:
            saida[f] = _smax(saida[f], d, k[i])
        elif o == TEMP_INICIO:
            temp = d
        elif o == TEMP_INTERSECTAR:
            temp = _smax(temp, d, k[i])
        elif o == TEMP_SUBTRAIR:
            temp = _smax(temp, -d, k[i])
        elif o == TEMP_UNIR:
            temp = _smin(temp, d, k[i])
        elif o == DESLOCAR:
            # relevo: só perto da superfície (d < 0 => eleva)
            lim = par[i, 11] if par[i, 11] > 0.0 else 0.6
            if abs(saida[f]) < lim:
                saida[f] = saida[f] + d
        elif o == TEMP_GRAVAR:
            saida[f] = _smin(saida[f], temp, k[i])
            temp = 1e9


@njit(parallel=True, cache=True)
def _grade(origem, passo, nx, ny, nz, bloco, banda, tipo, op, campo, k, c, rot, par, raio, nf):
    vol = np.empty((nf, nx, ny, nz), np.float32)
    cx = (nx - 1) // bloco + 2
    cy = (ny - 1) // bloco + 2
    cz = (nz - 1) // bloco + 2
    grosso = np.empty((nf, cx, cy, cz), np.float64)
    tot = cx * cy * cz
    for idx in prange(tot):
        i = idx // (cy * cz)
        j = (idx // cz) % cy
        l = idx % cz
        tmp = np.empty(nf)
        _avaliar(origem[0] + i * bloco * passo, origem[1] + j * bloco * passo, origem[2] + l * bloco * passo,
                 tipo, op, campo, k, c, rot, par, raio, nf, tmp)
        for f in range(nf):
            grosso[f, i, j, l] = tmp[f]
    diag = bloco * passo * 1.7320508 * banda
    ncel = (cx - 1) * (cy - 1) * (cz - 1)
    for idx in prange(ncel):
        i = idx // ((cy - 1) * (cz - 1))
        j = (idx // (cz - 1)) % (cy - 1)
        l = idx % (cz - 1)
        precisa = False
        for f in range(nf):
            for a in range(2):
                for b in range(2):
                    for e in range(2):
                        if abs(grosso[f, i + a, j + b, l + e]) < diag:
                            precisa = True
        tmp = np.empty(nf)
        for a in range(bloco):
            gx = i * bloco + a
            if gx >= nx:
                break
            for b in range(bloco):
                gy = j * bloco + b
                if gy >= ny:
                    break
                for e in range(bloco):
                    gz = l * bloco + e
                    if gz >= nz:
                        break
                    if precisa:
                        _avaliar(origem[0] + gx * passo, origem[1] + gy * passo, origem[2] + gz * passo,
                                 tipo, op, campo, k, c, rot, par, raio, nf, tmp)
                        for f in range(nf):
                            vol[f, gx, gy, gz] = tmp[f]
                    else:
                        u = a / bloco
                        v = b / bloco
                        w = e / bloco
                        for f in range(nf):
                            c00 = grosso[f, i, j, l] * (1 - u) + grosso[f, i + 1, j, l] * u
                            c01 = grosso[f, i, j, l + 1] * (1 - u) + grosso[f, i + 1, j, l + 1] * u
                            c10 = grosso[f, i, j + 1, l] * (1 - u) + grosso[f, i + 1, j + 1, l] * u
                            c11 = grosso[f, i, j + 1, l + 1] * (1 - u) + grosso[f, i + 1, j + 1, l + 1] * u
                            c0 = c00 * (1 - v) + c10 * v
                            c1 = c01 * (1 - v) + c11 * v
                            vol[f, gx, gy, gz] = c0 * (1 - w) + c1 * w
    return vol


@njit(parallel=True, cache=True)
def _pontos(pts, tipo, op, campo, k, c, rot, par, raio, nf):
    n = pts.shape[0]
    out = np.empty((n, nf), np.float64)
    for i in prange(n):
        tmp = np.empty(nf)
        _avaliar(pts[i, 0], pts[i, 1], pts[i, 2], tipo, op, campo, k, c, rot, par, raio, nf, tmp)
        for f in range(nf):
            out[i, f] = tmp[f]
    return out


def avaliar_pontos(modelo, pts):
    arr = modelo.arrays()
    return _pontos(np.ascontiguousarray(pts, np.float64), *arr, len(modelo.campos))


# -----------------------------------------------------------------------------
#  Malha
# -----------------------------------------------------------------------------
def malhar(modelo, bmin, bmax, passo, alvos, suavizar=None, angulo_duro=None, verbose=True, banda=1.25, cores="ao_conv", metodo="dc"):
    """Gera um trimesh por campo. alvos: {campo: nº de triângulos}.
    metodo="dc": dual contouring (arestas vivas, padrão); "mc": marching cubes antigo."""
    import time
    import trimesh
    from skimage.measure import marching_cubes
    import pyfqmr
    bmin = np.array(bmin, float)
    bmax = np.array(bmax, float)
    n = np.ceil((bmax - bmin) / passo).astype(int) + 1
    arr = modelo.arrays()
    t0 = time.time()
    vol = _grade(bmin, passo, int(n[0]), int(n[1]), int(n[2]), 4, float(banda), *arr, len(modelo.campos))
    if verbose:
        print(f"  grade {n[0]}x{n[1]}x{n[2]} ({len(modelo.prims)} prims) em {time.time() - t0:.1f}s")
    suavizar = suavizar or {}
    angulo_duro = angulo_duro or {}
    malhas = {}
    for fi, nome in enumerate(modelo.campos):
        if nome not in alvos:
            continue
        v = vol[fi]
        if v.min() > 0 or v.max() < 0:
            continue
        # borda da grade sempre "fora" (fecha a malha)
        v = np.pad(v, 1, constant_values=1.0)
        if metodo == "dc":
            from dc import dual_contouring
            verts, faces = dual_contouring(v, bmin - passo, passo,
                                           lambda p, _fi=fi: _normais_sdf(modelo, p, _fi, passo * 0.1))
        else:
            verts, faces, _, _ = marching_cubes(v, 0.0, spacing=(passo, passo, passo), allow_degenerate=False)
            verts += bmin - passo
        m = trimesh.Trimesh(verts, faces, process=True)
        if m.volume < 0:
            m.invert()
        # dual contouring já fica sobre a superfície real: suavizar arredondaria as quinas
        it = suavizar.get(nome, 0 if metodo == "dc" else 6)
        if it > 0:
            trimesh.smoothing.filter_taubin(m, lamb=0.5, nu=-0.53, iterations=it)
        alvo = alvos[nome]
        if len(m.faces) > alvo:
            s = pyfqmr.Simplify()
            s.setMesh(m.vertices, m.faces)
            s.simplify_mesh(target_count=alvo, aggressiveness=5, preserve_border=False, verbose=False)
            vv, ff, _ = s.getMesh()
            m = trimesh.Trimesh(vv, ff, process=True)
        if nome in angulo_duro:
            # superfície dura: arestas vivas (normais separadas nas quinas)
            m = trimesh.graph.smooth_shade(m, angle=math.radians(angulo_duro[nome]))
        else:
            # orgânico: normais exatas tiradas do gradiente do próprio SDF
            m.vertex_normals = _normais_sdf(modelo, m.vertices, fi, passo * 0.5)
        _cores(modelo, m, fi, cores)
        malhas[nome] = m
        if verbose:
            print(f"  {nome}: {len(m.faces)} tri")
    return malhas


def _normais_sdf(modelo, v, fi, eps):
    g = np.zeros_like(v)
    for eixo in range(3):
        d = np.zeros(3)
        d[eixo] = eps
        g[:, eixo] = avaliar_pontos(modelo, v + d)[:, fi] - avaliar_pontos(modelo, v - d)[:, fi]
    n = np.linalg.norm(g, axis=1, keepdims=True)
    return g / np.maximum(n, 1e-12)


def _cores(modelo, m, fi, modo="ao_conv"):
    """Oclusão de ambiente (R) e convexidade (G) amostrando o próprio SDF ao
    longo da normal — vincos ficam escuros, quinas ganham brilho de desgaste."""
    nrm = m.vertex_normals
    v = m.vertices
    ao = np.zeros(len(v))
    escala = 0.0
    for i, h in enumerate([0.04, 0.12, 0.3, 0.6]):
        d = avaliar_pontos(modelo, v + nrm * h)
        # usa o mínimo entre todos os campos (outras peças também fazem sombra)
        dm = d.min(axis=1)
        w = 1.0 / (1.6 ** i)
        ao += w * np.clip(h - dm, 0.0, h) / h
        escala += w
    ao = np.clip(1.0 - ao / escala * 1.5, 0.0, 1.0)
    # convexidade pela curvatura média discreta (laplaciano da malha)
    import trimesh
    L = trimesh.smoothing.laplacian_calculation(m, equal_weight=True)
    lap = L.dot(v) - v
    arestas = m.edges_unique_length.mean()
    conv = np.clip(0.5 - (lap * nrm).sum(axis=1) / max(arestas, 1e-6) * 2.0, 0.0, 1.0)
    cores = np.zeros((len(v), 4), np.uint8)
    if modo == "cinza":
        # para MultiMesh com cor por instância: RGB = oclusão, A = convexidade
        for e in range(3):
            cores[:, e] = (ao * 255).astype(np.uint8)
        cores[:, 3] = (conv * 255).astype(np.uint8)
        m.visual.vertex_colors = cores
        return
    cores[:, 0] = (ao * 255).astype(np.uint8)
    cores[:, 1] = (conv * 255).astype(np.uint8)
    cores[:, 2] = 0  # B = 0 marca "tem oclusão gravada" (malhas sem cor vêm brancas)
    cores[:, 3] = 255
    m.visual.vertex_colors = cores


def exportar(malhas_por_no, caminho):
    """malhas_por_no: {nome_do_no: trimesh}. Grava um .glb."""
    import trimesh
    cena = trimesh.Scene()
    for nome, m in malhas_por_no.items():
        cena.add_geometry(m, node_name=nome, geom_name=nome)
    cena.export(caminho)

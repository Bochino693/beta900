"""
TALASSOR, O REI DOS MARES — escultura em alta resolução.

Gera res://modelos3d/talassor.glb. Cada nó do .glb se chama
"<pivô>__<material>[__extra]" e já está nas coordenadas locais do pivô
correspondente de Modelos.chefe_rei_mar() (frente = -Z, cima = +Y), de modo
que o Godot só encaixa as malhas na mesma hierarquia animada.

Uso:  python talassor.py [--rapido] [--so=cabeca,tronco,...]
"""
import math
import os
import sys
import time

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sdf  # noqa: E402
from sdf import Modelo, rot_euler, base_y, SUBTRAIR, TEMP_INICIO, TEMP_INTERSECTAR, TEMP_SUBTRAIR, TEMP_UNIR  # noqa: E402

RAPIDO = "--rapido" in sys.argv
FATOR = 1.8 if RAPIDO else 1.0  # voxel maior e menos triângulos no modo rápido
SAIDA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modelos3d", "talassor.glb")


def tri(n):
    return int(n / (FATOR * FATOR))


def catmull(pts, n):
    """Curva suave passando pelos pontos de controle (n amostras)."""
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


# =============================================================================
#  CABEÇA (pivô em (0, 8.8, 0.2) do corpo)
# =============================================================================
def cabeca():
    m = Modelo(["pele", "espuma", "ouro", "coral", "olho", "barbatana"])
    P = "pele"
    # crânio, face e testa
    m.elipsoide(P, (0, 2.7, 0.45), (2.2, 2.35, 2.6))
    m.elipsoide(P, (0, 1.45, -0.85), (1.78, 2.15, 1.85), k=1.0)
    m.elipsoide(P, (0, 2.85, -1.3), (1.75, 1.2, 1.25), k=0.8)
    # nuca / base que entra no pescoço
    m.cone(P, (0, 1.0, 0.75), (0, -1.6, 0.55), 1.8, 1.75, k=0.8)
    # mandíbula larga e queixo quadrado
    for s in (-1, 1):
        m.cone(P, (1.8 * s, 1.25, -0.3), (0.72 * s, -0.25, -2.1), 0.45, 0.42, k=0.55)
    m.elipsoide(P, (0, -0.2, -2.4), (0.74, 0.55, 0.5), k=0.35)
    # maçãs do rosto altas e bochechas fundas
    for s in (-1, 1):
        m.elipsoide(P, (1.18 * s, 1.55, -1.95), (0.72, 0.4, 0.58), k=0.45, rot=rot_euler(z=-18 * s))
    for s in (-1, 1):
        m.elipsoide(P, (1.25 * s, 0.85, -2.05), (0.45, 0.5, 0.35), k=0.45, op=SUBTRAIR)
    # focinho / boca
    m.elipsoide(P, (0, 0.55, -2.3), (1.0, 0.72, 0.7), k=0.5)
    m.cone(P, (-0.45, 0.46, -2.86), (0.45, 0.46, -2.86), 0.1, 0.1, k=0.1)
    m.cone(P, (-0.4, 0.27, -2.84), (0.4, 0.27, -2.84), 0.12, 0.12, k=0.1)
    m.esfera(P, (0, 0.25, -2.9), 0.15, k=0.1)
    m.cone(P, (-0.52, 0.365, -2.99), (0.52, 0.365, -2.99), 0.035, 0.035, k=0.04, op=SUBTRAIR)
    for s in (-1, 1):
        m.esfera(P, (0.5 * s, 0.36, -2.82), 0.06, k=0.05, op=SUBTRAIR)
    # arcadas franzidas (o centro desce: cenho de fúria) e glabela
    for s in (-1, 1):
        m.cone(P, (0.25 * s, 2.12, -2.6), (1.5 * s, 2.42, -2.18), 0.36, 0.3, k=0.45)
    m.elipsoide(P, (0, 2.2, -2.62), (0.42, 0.32, 0.3), k=0.3)
    for s in (-1, 1):
        m.cone(P, (0.13 * s, 2.05, -2.92), (0.16 * s, 2.45, -2.82), 0.05, 0.05, k=0.08, op=SUBTRAIR)
    # órbitas fundas
    for s in (-1, 1):
        m.elipsoide(P, (0.8 * s, 1.86, -2.5), (0.6, 0.4, 0.55), k=0.3, op=SUBTRAIR)
    # pálpebras pesadas
    for s in (-1, 1):
        m.cone(P, (0.36 * s, 1.98, -2.6), (1.2 * s, 2.07, -2.38), 0.13, 0.11, k=0.12)
        m.cone(P, (0.42 * s, 1.68, -2.6), (1.15 * s, 1.74, -2.42), 0.1, 0.09, k=0.1)
    # nariz reto de estátua grega
    m.cone(P, (0, 2.1, -2.72), (0, 1.12, -3.08), 0.25, 0.29, k=0.25)
    m.esfera(P, (0, 1.02, -3.1), 0.3, k=0.2)
    for s in (-1, 1):
        m.esfera(P, (0.3 * s, 0.97, -2.86), 0.22, k=0.15)
        m.elipsoide(P, (0.16 * s, 0.86, -2.98), (0.09, 0.055, 0.13), k=0.05, op=SUBTRAIR)
        m.cone(P, (0.48 * s, 1.05, -2.75), (0.78 * s, 0.3, -2.55), 0.07, 0.07, k=0.12, op=SUBTRAIR)

    # olhos acesos (amêndoas enviesadas)
    for s in (-1, 1):
        m.elipsoide("olho", (0.8 * s, 1.84, -2.36), (0.4, 0.2, 0.28), rot=rot_euler(z=12 * s))

    E = "espuma"
    # sobrancelhas grossas
    for s in (-1, 1):
        m.tubo(E, [(0.22 * s, 2.3, -2.78), (0.75 * s, 2.47, -2.72), (1.3 * s, 2.64, -2.48), (1.75 * s, 2.9, -2.1)], [0.16, 0.22, 0.17, 0.05], k=0.08)
        m.tubo(E, [(0.6 * s, 2.55, -2.62), (1.15 * s, 2.75, -2.42), (1.6 * s, 3.05, -2.05)], [0.12, 0.13, 0.04], k=0.08)
    # bigode em duas camadas
    for s in (-1, 1):
        m.tubo(E, [(0.08 * s, 0.78, -3.0), (0.5 * s, 0.66, -2.99), (0.9 * s, 0.36, -2.82), (1.08 * s, -0.12, -2.6), (1.05 * s, -0.8, -2.47)], [0.17, 0.25, 0.24, 0.17, 0.06], k=0.1)
        m.tubo(E, [(0.35 * s, 0.6, -2.95), (0.62 * s, 0.35, -2.92), (0.72 * s, -0.1, -2.8), (0.66 * s, -0.6, -2.72)], [0.14, 0.17, 0.13, 0.05], k=0.1)
        m.tubo(E, [(0.12 * s, 0.86, -2.92), (0.6 * s, 0.78, -2.88), (1.05 * s, 0.55, -2.62), (1.3 * s, 0.05, -2.35)], [0.12, 0.17, 0.14, 0.05], k=0.1)
    # barba: mechas que nascem na linha do maxilar e descem sobre o peito
    linha = [(0, -0.35, -2.55), (0.6, -0.15, -2.45), (1.15, 0.25, -2.15), (1.6, 0.9, -1.55), (1.95, 1.65, -0.7), (2.05, 2.25, -0.2)]
    raizes = catmull(linha, 40)
    centro = np.array([0, 1.2, -0.6])
    m.elipsoide(E, (0, -1.5, -1.85), (1.6, 1.9, 0.95), k=0.3, rot=rot_euler(x=20))
    rng = np.random.default_rng(7)
    for camada in range(2):
        n = 9 if camada == 0 else 7
        for j in range(n):
            s_lin = j / (n - 1) * (1.0 if camada == 0 else 0.85) + (0.0 if camada == 0 else 0.06)
            for lado in ((1,) if (s_lin < 0.01 and camada == 0) else (-1, 1)):
                base = raizes[min(int(s_lin * 39), 39)].copy()
                base[0] *= lado
                dentro = centro - base
                dentro /= np.linalg.norm(dentro)
                base = base + dentro * (0.15 if camada == 0 else 0.4) + np.array([0, 0, 0.35 * camada])
                L = (4.0 - 1.8 * s_lin) * (1.0 if camada == 0 else 0.85)
                d0 = np.array([lado * 0.25 * s_lin, -1.0, -0.35 + 0.25 * s_lin])
                d0 /= np.linalg.norm(d0)
                fase = rng.uniform(0, 6.28)
                pts = []
                for i in range(6):
                    t = i / 5
                    p = base + d0 * L * t
                    p = p + np.array([lado * 0.25 * math.sin(t * math.pi) * s_lin + 0.12 * math.sin(t * 5 + fase),
                                      0.0,
                                      -0.3 * math.sin(t * math.pi)])
                    p[0] *= (1.0 - 0.3 * t * t)
                    pts.append(p)
                rmax = (0.5 - 0.12 * s_lin) * (1.0 if camada == 0 else 1.1)
                raios = [rmax * f for f in (0.75, 1.0, 0.95, 0.8, 0.55, 0.12)]
                m.tubo(E, pts, raios, k=0.12, k_interno=0.05)
    # cabelos: calota cortada na linha da testa + mechas penteadas para trás
    m.elipsoide(E, (0, 2.85, 0.5), (2.4, 2.45, 2.85), op=TEMP_INICIO)
    m.plano(E, (0, -0.45, -1.0), (0, 3.4, -1.0), k=0.3, op=TEMP_INTERSECTAR)
    m.gravar(E, k=0.15)
    for x in np.linspace(-1.7, 1.7, 9):
        pts = [(x * 0.9, 4.15, -1.3), (x, 4.95, -0.2), (x * 1.08, 4.85, 1.2), (x * 1.15, 4.05, 2.55), (x * 1.2, 2.85, 3.25), (x * 1.22, 1.6, 3.35)]
        m.tubo(E, pts, [0.3, 0.42, 0.45, 0.42, 0.36, 0.18], k=0.12, k_interno=0.05)
    # laterais: mechas longas da têmpora até a nuca, sobrepostas
    for s in (-1, 1):
        for j, h in enumerate((2.2, 2.75, 3.3, 3.8)):
            pts = [(2.02 * s, h, -0.75 + j * 0.15), (2.32 * s, h - 0.25, 0.45), (2.42 * s, h - 0.85, 1.7), (2.25 * s, h - 1.9, 2.75), (1.9 * s, h - 3.3, 3.3), (1.55 * s, h - 4.6, 3.45)]
            m.tubo(E, pts, [0.2, 0.3, 0.33, 0.3, 0.22, 0.06], k=0.14, k_interno=0.05)
    # cabeleira longa caindo atrás do pescoço
    rng2 = np.random.default_rng(11)
    for j in range(11):
        x = -2.0 + j * 0.4
        f = rng2.uniform(0, 6.28)
        L = 5.6 + rng2.uniform(-0.6, 0.6) - abs(x) * 0.5
        pts = []
        for i in range(7):
            t = i / 6
            pts.append((x * (1.0 + 0.25 * t) + 0.18 * math.sin(t * 4.5 + f), 2.6 - L * t, 3.15 + 1.1 * math.sin(t * 2.2) - 0.2 * t))
        m.tubo(E, pts, [0.36, 0.42, 0.42, 0.38, 0.3, 0.2, 0.05], k=0.14, k_interno=0.05)

    # coroa de ouro: aro, frisos, cravos, placa frontal e pontas em lâmina
    O = "ouro"
    m.elipsoide(O, (0, 4.05, 0.42), (2.62, 1.6, 2.98), op=TEMP_INICIO)
    m.plano(O, (0, 1, 0), (0, 4.6, 0), op=TEMP_INTERSECTAR)
    m.plano(O, (0, -1, 0), (0, 3.75, 0), op=TEMP_INTERSECTAR)
    m.elipsoide(O, (0, 4.05, 0.42), (2.32, 1.9, 2.68), op=TEMP_SUBTRAIR)
    m.gravar(O)
    m.toro_eli(O, (0, 3.75, 0.42), 2.62, 2.98, 0.13)
    m.toro_eli(O, (0, 4.6, 0.42), 2.6, 2.96, 0.11)
    for i in range(18):
        a = math.radians(-120 + i * (240 / 17))
        m.octaedro(O, (2.66 * math.sin(a), 4.18, 0.42 - 3.02 * math.cos(a)), 0.13, rot=rot_euler(y=-math.degrees(a)))
    # medalhão frontal (a joia é encaixada pelo jogo no centro)
    m.cilindro(O, (0, 4.18, -2.72), 0.13, 0.62, arred=0.06, rot=rot_euler(x=90), k=0.06)
    m.toro(O, (0, 4.18, -2.84), 0.6, 0.08, rot=rot_euler(x=90))
    m.toro(O, (0, 4.18, -2.86), 0.42, 0.05, rot=rot_euler(x=90))
    for i in range(11):
        a = math.radians(-110 + i * 22)
        f = 1.0 - abs(math.degrees(a)) / 110.0
        h = 1.4 + 2.3 * f ** 1.5
        base = np.array([2.47 * math.sin(a), 4.45, 0.42 - 2.83 * math.cos(a)])
        ponta = base + np.array([0.35 * math.sin(a), h, -0.35 * math.cos(a)])
        m.lamina(O, base, ponta, 0.44 + 0.12 * f, 0.18, (math.cos(a), 0, math.sin(a)))
    C = "coral"
    for a_g in (-80, 80, -132, 132):
        a = math.radians(a_g)
        base = np.array([2.5 * math.sin(a), 4.5, 0.42 - 2.85 * math.cos(a)])
        fora = np.array([math.sin(a), 0, -math.cos(a)])
        topo = base + np.array([0, 2.2, 0]) + fora * 0.5
        m.cone(C, base, topo, 0.2, 0.06, k=0.05)
        m.cone(C, base + (topo - base) * 0.45, base + np.array([0, 1.5, 0]) + fora * 1.1 + np.array([0, 0, 0.3]), 0.12, 0.04, k=0.06)
        m.cone(C, base + (topo - base) * 0.6, base + np.array([0, 2.0, 0]) - fora * 0.5, 0.1, 0.035, k=0.06)

    # barbatanas-orelha (membrana + raios)
    B = "barbatana"
    for s in (-1, 1):
        raiz = np.array([2.05 * s, 1.7, -0.15])
        m.leque(B, raiz, (0.25 * s, 0.75, 0.85), (1.0 * s, -0.15, 0.1), 2.7, 95, 0.07, n_raios=6, raio_raio=0.07)
    return m, (-3.4, -5.0, -4.6), (3.4, 7.4, 5.4), 0.022 * FATOR, {
        "pele": tri(110000), "espuma": tri(220000), "ouro": tri(70000), "coral": tri(8000), "olho": tri(2000), "barbatana": tri(12000)}, {"ouro": 38}


# =============================================================================
#  TRONCO (pivô na origem do corpo)
# =============================================================================
def tronco():
    m = Modelo(["pele", "ouro"])
    P = "pele"
    m.elipsoide(P, (0, 2.6, 0.75), (5.2, 5.4, 3.85))
    m.elipsoide(P, (0, 5.2, 0.9), (6.2, 2.6, 3.4), k=1.4)
    for s in (-1, 1):
        m.elipsoide(P, (2.5 * s, 3.35, -2.25), (2.85, 1.95, 1.5), k=0.6, rot=rot_euler(z=10 * s))
    m.elipsoide(P, (0, 1.0, -2.85), (1.6, 2.0, 0.9), k=0.6)
    m.elipsoide(P, (0, -2.6, 0.45), (4.1, 4.7, 3.25), k=1.3)
    for r in range(3):
        for s in (-1, 1):
            m.elipsoide(P, (0.92 * s, -0.65 - r * 1.72, -2.72 + r * 0.1), (0.88, 0.76, 0.5), k=0.3)
    m.cone(P, (0, 0.4, -3.4), (0, -5.4, -3.1), 0.1, 0.1, k=0.25, op=SUBTRAIR)
    for s in (-1, 1):
        m.elipsoide(P, (3.35 * s, -2.6, -0.5), (1.4, 2.7, 2.2), k=0.9)
        for i in range(3):
            m.elipsoide(P, (4.25 * s, 1.4 - i * 0.95, -1.4 + i * 0.2), (0.55, 0.4, 0.85), k=0.35, rot=rot_euler(z=25 * s))
        m.elipsoide(P, (4.5 * s, 1.8, 1.3), (1.6, 3.7, 2.3), k=1.0, rot=rot_euler(z=8 * s))
        m.elipsoide(P, (2.3 * s, 6.5, 1.1), (2.7, 1.4, 1.9), k=0.9, rot=rot_euler(z=-22 * s))
        m.elipsoide(P, (2.7 * s, 3.9, 3.85), (1.9, 2.1, 0.85), k=0.7, rot=rot_euler(z=10 * s))
        m.cone(P, (0.9 * s, 6.05, -1.45), (5.4 * s, 6.3, -0.3), 0.32, 0.38, k=0.5)
        m.elipsoide(P, (5.6 * s, 4.6, 0.5), (1.9, 2.0, 2.1), k=0.9)
        m.cone(P, (0.55 * s, 6.3, -1.05), (1.45 * s, 9.4, 0.55), 0.42, 0.38, k=0.45)
    m.cone(P, (0, 6.2, 4.35), (0, -4.8, 3.4), 0.22, 0.22, k=0.45, op=SUBTRAIR)
    m.esfera(P, (0, -5.35, -3.05), 0.22, k=0.15, op=SUBTRAIR)
    # cinturão de Adônis (linhas do quadril)
    for s in (-1, 1):
        m.cone(P, (2.6 * s, -4.2, -2.2), (1.0 * s, -6.6, -2.75), 0.12, 0.1, k=0.3, op=SUBTRAIR)
    m.esfera(P, (0, 6.55, -1.55), 0.55, k=0.4, op=SUBTRAIR)
    m.cone(P, (0, 5.6, 0.75), (0, 10.0, 0.45), 2.05, 1.75, k=1.0)
    m.cone(P, (0, -4.5, 0.45), (0, -7.8, 0.45), 3.85, 4.2, k=0.9)

    O = "ouro"
    # colar (torque)
    m.toro_eli(O, (0, 6.45, 0.55), 2.75, 2.6, 0.3, rot=rot_euler(x=-14))
    for i in range(7):
        a = math.radians(-60 + i * 20)
        c = np.array([2.75 * math.sin(a), 0, -2.6 * math.cos(a)])
        R = rot_euler(x=-14)
        p = R @ c + np.array([0, 6.45, 0.55])
        m.octaedro(O, p + np.array([0, -0.32, 0]), 0.3, k=0.04)
    # cinturão: rolo, frisos e fivela gravada
    m.toro_eli(O, (0, -6.9, 0.25), 4.6, 3.4, 0.78)
    m.toro_eli(O, (0, -6.15, 0.25), 4.85, 3.65, 0.2)
    m.toro_eli(O, (0, -7.65, 0.25), 4.85, 3.65, 0.2)
    for i in range(28):
        a = math.tau * i / 28
        p = np.array([4.6 * math.sin(a), -6.9, 0.25 - 3.4 * math.cos(a)])
        fora = np.array([math.sin(a) / 4.6, 0, -math.cos(a) / 3.4])
        fora /= np.linalg.norm(fora)
        m.esfera(O, p + fora * 0.74, 0.16, k=0.06)
    m.caixa(O, (0, -6.9, -3.62), (1.5, 1.05, 0.38), arred=0.18, k=0.1)
    m.toro(O, (0, -6.9, -4.0), 0.55, 0.1, k=0.04, rot=rot_euler(x=90), op=SUBTRAIR)
    # engaste-sol da Pérola dos Abismos (pérola em (0, 0.9, -4.9))
    cp = np.array([0, 0.9, -3.75])
    m.cilindro(O, cp, 0.28, 2.2, arred=0.12, rot=rot_euler(x=90))
    for i in range(12):
        a = math.tau * i / 12
        d = np.array([math.cos(a), math.sin(a), 0])
        comp = 3.3 if i % 2 == 0 else 2.75
        m.lamina(O, cp + d * 1.9 + np.array([0, 0, -0.1]), cp + d * comp + np.array([0, 0, 0.2]), 0.36, 0.2, (-math.sin(a), math.cos(a), 0), k=0.06)
    perola = np.array([0, 0.9, -4.9])
    for i in range(6):
        a = math.tau * i / 6 + math.pi / 6
        d = np.array([math.cos(a), math.sin(a), 0])
        m.cone(O, cp + d * 2.0 + np.array([0, 0, -0.35]), perola + d * 1.25 + np.array([0, 0, -0.55]), 0.28, 0.08, k=0.08)
    # ombreiras de armadura: cúpula com crista, friso gravado, rebites e
    # três lâminas articuladas sobre o braço (pivôs em (±7, 5.2, 0.3))
    for s in (-1, 1):
        m.entrar((7.0 * s, 5.2, 0.3), rot_euler(z=math.degrees(-0.32 * s)))
        cy, rx, ry, rz = 0.35, 3.2, 1.95, 3.3
        m.elipsoide(O, (0, cy, 0), (rx, ry, rz), op=TEMP_INICIO)
        m.plano(O, (0, -1, 0), (0, -0.15, 0), op=TEMP_INTERSECTAR)
        m.gravar(O)
        m.elipsoide(O, (0.15 * s, 2.0, 0), (0.34, 0.5, 2.85), k=0.4)
        for (y, r, op, kk) in ((0.95, 0.07, SUBTRAIR, 0.03), (0.55, 0.11, sdf.UNIR, 0.05)):
            f = math.sqrt(1 - ((y - cy) / ry) ** 2)
            m.toro_eli(O, (0, y, 0), rx * f, rz * f, r, k=kk, op=op)
        f = math.sqrt(1 - ((0.75 - cy) / ry) ** 2)
        for j in range(22):
            a = math.tau * j / 22
            m.esfera(O, (rx * f * math.sin(a) * 1.01, 0.75, rz * f * math.cos(a) * 1.01), 0.12, k=0.03)
        m.toro_eli(O, (0, -0.12, 0), rx * 0.995, rz * 0.995, 0.17, k=0.05)
        for j in range(3):
            lc = cy - 0.7 * (j + 1)
            lx = 0.25 * s * (j + 1)
            erx, erz = rx + 0.12 * (j + 1), rz + 0.08 * (j + 1)
            yt = 0.05 - 0.7 * j
            yb = yt - 0.85
            ponta_ = (3.6 * s, (yt + yb) * 0.5, 0)
            m.elipsoide(O, (lx, lc, 0), (erx, ry, erz), op=TEMP_INICIO)
            m.elipsoide(O, (lx, lc, 0), (erx - 0.3, ry - 0.3, erz - 0.3), op=TEMP_SUBTRAIR)
            m.plano(O, (0, 1, 0), (0, yt, 0), op=TEMP_INTERSECTAR)
            m.plano(O, (0, -1, 0), (0, yb, 0), op=TEMP_INTERSECTAR)
            m.esfera(O, ponta_, 3.1 - 0.15 * j, k=0.2, op=TEMP_INTERSECTAR)
            m.gravar(O, 0.03)
            f = math.sqrt(max(1 - ((yb - lc) / ry) ** 2, 0.05))
            m.toro_eli(O, (lx, yb, 0), erx * f - 0.12, erz * f - 0.12, 0.12, op=TEMP_INICIO)
            m.esfera(O, ponta_, 3.02 - 0.15 * j, op=TEMP_INTERSECTAR)
            m.gravar(O, 0.04)
            for q in range(-2, 3):
                a = q * 0.3
                x0 = lx + (erx * f - 0.1) * math.sin(math.pi / 2 * s + a * s) * 1.0
                z0 = (erz * f - 0.1) * math.cos(math.pi / 2 * s + a * s) * s
                m.esfera(O, (x0, yt - 0.22, z0), 0.09, k=0.02)
        m.sair()
        # engaste das gemas (pontos fracos em (±7.7, 5.5, -3.0))
        m.toro(O, (7.7 * s, 5.5, -2.85), 0.95, 0.17, rot=rot_euler(x=90))
        m.cilindro(O, (7.7 * s, 5.5, -2.55), 0.22, 1.0, arred=0.06, rot=rot_euler(x=90), k=0.05)
    return m, (-11.2, -9.0, -6.6), (11.2, 11.0, 7.4), 0.04 * FATOR, {"pele": tri(150000), "ouro": tri(170000)}, {"ouro": 38}


def _colisores_corpo():
    """SDFs do tronco, quadril e começo da cauda no referencial do tronco."""
    tr = tronco()[0]
    q = quadril()[0]
    c0 = cauda(0)[0]
    c1 = cauda(1)[0]
    Rq = np.eye(3)
    tq = np.array([0, -8.0, 0.4])
    R0 = rot_euler(x=math.degrees(-0.12))
    t0 = tq + np.array([0, -2.2, 0])
    R1 = R0 @ rot_euler(x=math.degrees(-0.15))
    t1 = t0 + R0 @ np.array([0, -3.6, 0])
    return [(tr, np.zeros(3), np.eye(3)), (q, tq, Rq), (c0, t0, R0), (c1, t1, R1)]


def capa():
    """Capa imperial (costas) e saiote bordado (frente), em tecido real."""
    import tecido
    col = _colisores_corpo()
    topo = catmull([(-6.1, 6.3, 3.6), (-4.6, 7.0, 3.9), (-2.4, 7.6, 4.0), (0, 7.8, 4.0),
                    (2.4, 7.6, 4.0), (4.6, 7.0, 3.9), (6.1, 6.3, 3.6)], 400)
    topo = np.array(topo)
    # reamostra por comprimento de arco
    seg = np.r_[0, np.cumsum(np.linalg.norm(np.diff(topo, axis=0), axis=1))]
    nu, nv = int(170 / FATOR), int(220 / FATOR)

    def base(U, V):
        t = np.interp(U[0], np.linspace(0, 1, len(topo)) * 0 + seg / seg[-1], np.arange(len(topo)))
        T = np.stack([np.interp(t, np.arange(len(topo)), topo[:, e]) for e in range(3)], 1)
        T = np.broadcast_to(T, U.shape + (3,))
        sx = np.sin(np.pi * U)
        Bx = (U - 0.5) * 2 * 10.4
        By = -16.0 - 1.6 * sx + 0.7 * np.sin(U * 6 * np.pi + 0.8)
        Bz = 11.0 + 1.8 * sx
        x = T[..., 0] + (Bx - T[..., 0]) * V ** 0.9
        y = T[..., 1] + (By - T[..., 1]) * V
        z = T[..., 2] + (Bz - T[..., 2]) * (0.55 * V ** 1.6 + 0.45 * (1 - (1 - V) ** 2))
        return np.stack([x, y, z], -1)

    dobras = [(6, 0.1, 0.95, 0.0), (11, -0.22, 0.38, 1.7), (17, 0.35, 0.14, 0.4), (2.5, 0.08, 0.6, 2.0)]
    capa_m = tecido.pano(base, nu, nv, dobras, 0.09, col, folga=0.4, semente=3)

    def base_f(U, V):
        x0 = (0.5 - U) * 2 * 2.5
        z0 = 0.25 - 3.65 * np.sqrt(np.clip(1 - (x0 / 4.85) ** 2, 0, 1)) - 0.42
        xb = (0.5 - U) * 2 * 2.0
        x = x0 + (xb - x0) * V
        y = -7.55 + (-18.2 - 0.5 * np.sin(np.pi * U) + 7.55) * V
        z = z0 + (-4.9 - z0) * V ** 1.3 - 0.35 * np.sin(np.pi * V)
        return np.stack([x, y, z], -1)

    faixa = tecido.pano(base_f, int(70 / FATOR), int(150 / FATOR), [(3, 0.08, 0.16, 0.3), (6, -0.1, 0.06, 1.1)], 0.08, col, folga=0.3, semente=9)
    return {"tronco__capa": capa_m, "tronco__faixa": faixa}


# =============================================================================
#  BRAÇOS
# =============================================================================
def ombro(lado):
    m = Modelo(["pele"])
    P = "pele"
    l = lado
    m.esfera(P, (0, -0.2, 0), 1.9)
    m.elipsoide(P, (0.25 * l, -1.1, -0.95), (1.55, 2.3, 1.3), k=0.5, rot=rot_euler(x=-12))
    m.elipsoide(P, (0.95 * l, -0.9, 0.0), (1.45, 2.5, 1.7), k=0.5, rot=rot_euler(z=8 * l))
    m.elipsoide(P, (0.25 * l, -1.1, 1.0), (1.5, 2.3, 1.3), k=0.5, rot=rot_euler(x=12))
    m.cone(P, (0.75 * l, -2.2, 0), (0.55 * l, -3.9, 0), 1.2, 0.35, k=0.6)
    m.cone(P, (0, -1.0, 0), (0, -6.3, 0.1), 1.45, 1.05, k=0.7)
    m.elipsoide(P, (0, -4.0, -0.6), (1.3, 2.4, 1.15), k=0.55)
    m.elipsoide(P, (-0.2 * l, -3.4, 0.75), (1.25, 2.6, 1.15), k=0.55)
    m.elipsoide(P, (0.55 * l, -3.0, 0.55), (0.85, 2.0, 0.95), k=0.45)
    m.elipsoide(P, (0.75 * l, -5.0, -0.1), (0.6, 1.3, 0.8), k=0.4)
    m.esfera(P, (0, -6.5, 0.3), 1.0, k=0.5)
    # veia cefálica sobre o bíceps
    m.tubo(P, [(0.55 * l, -2.6, -1.45), (0.4 * l, -3.8, -1.62), (0.6 * l, -5.0, -1.45), (0.75 * l, -6.2, -1.05)], [0.07, 0.08, 0.08, 0.06], k=0.08)
    m.tubo(P, [(0.4 * l, -3.8, -1.62), (0.1 * l, -4.6, -1.6), (-0.1 * l, -5.6, -1.35)], [0.06, 0.06, 0.05], k=0.08)
    return m, (-3.2, -8.0, -3.0), (3.2, 2.4, 3.0), 0.025 * FATOR, {"pele": tri(50000)}, {}


def cotovelo(lado):
    m = Modelo(["pele", "ouro", "barbatana"])
    P = "pele"
    l = lado
    m.esfera(P, (0, 0.15, 0.45), 0.95)
    m.cone(P, (0, 0.0, 0), (0, -6.2, 0), 1.25, 0.78, k=0.8)
    m.elipsoide(P, (-0.35 * l, -1.7, -0.35), (1.3, 2.5, 1.2), k=0.5)
    m.elipsoide(P, (0.55 * l, -1.3, -0.45), (1.0, 2.2, 1.0), k=0.5)
    m.elipsoide(P, (0.1 * l, -1.9, 0.5), (1.2, 2.4, 1.05), k=0.5)
    m.esfera(P, (0, -6.4, 0), 0.85, k=0.4)
    # veias do antebraço
    m.tubo(P, [(0.2 * l, -0.6, -1.32), (0.45 * l, -1.6, -1.42), (0.35 * l, -2.7, -1.3), (0.5 * l, -3.5, -1.1)], [0.07, 0.08, 0.07, 0.06], k=0.08)
    m.tubo(P, [(0.45 * l, -1.6, -1.42), (0.9 * l, -2.3, -1.05), (1.05 * l, -3.3, -0.6)], [0.06, 0.06, 0.05], k=0.08)
    m.tubo(P, [(-0.5 * l, -0.8, -1.15), (-0.65 * l, -2.0, -1.2), (-0.55 * l, -3.4, -1.0)], [0.06, 0.07, 0.05], k=0.08)
    O = "ouro"
    m.cilindro(O, (0, -4.9, 0), 1.3, 1.58, arred=0.1, op=TEMP_INICIO)
    m.cilindro(O, (0, -4.9, 0), 1.6, 1.3, op=TEMP_SUBTRAIR)
    m.gravar(O)
    m.toro(O, (0, -3.6, 0), 1.55, 0.14)
    m.toro(O, (0, -6.2, 0), 1.52, 0.14)
    for y in (-4.35, -5.45):
        m.toro(O, (0, y, 0), 1.6, 0.06)
    for i in range(16):
        a = math.tau * i / 16
        m.octaedro(O, (1.6 * math.sin(a), -4.9, 1.6 * math.cos(a)), 0.16, rot=rot_euler(y=math.degrees(a)), k=0.03)
    m.cilindro(O, (0, -4.9, -1.5), 0.2, 0.5, arred=0.05, rot=rot_euler(x=90), k=0.05)
    B = "barbatana"
    m.leque(B, (0.35 * l, -0.8, 0.95), (0.1 * l, -0.55, 1.0), (1, 0, 0), 3.0, 75, 0.08, n_raios=5, raio_raio=0.08)
    return m, (-2.6, -7.6, -2.6), (2.6, 1.6, 4.6), 0.025 * FATOR, {"pele": tri(45000), "ouro": tri(30000), "barbatana": tri(6000)}, {"ouro": 38}


def _dir_cotovelo(rot_o, rot_c, extra=None):
    """Direção (no referencial da mão) que aponta do punho para o cotovelo."""
    B = rot_euler(math.degrees(rot_o[0]), math.degrees(rot_o[1]), math.degrees(rot_o[2])) @ rot_euler(x=math.degrees(rot_c))
    antebraco = B @ np.array([0, -1.0, 0])
    w = -antebraco
    if extra is not None:
        w = extra.T @ w
    return w / np.linalg.norm(w)


def punho():
    # referencial do tridente: haste ao longo de Z
    m = Modelo(["pele"])
    P = "pele"
    E = rot_euler(math.degrees(0.12), math.degrees(0.18), 0)
    w = _dir_cotovelo((0.3, 0, 0.25), 1.3, E)
    m.caixa(P, (0.78, 0.08, 0), (0.5, 0.95, 1.45), arred=0.42)
    for f in range(4):
        z = -1.15 + f * 0.77
        rr = 0.42 if f < 3 else 0.35
        m.tubo(P, [(1.0, 0.85, z), (-0.28, 1.0, z), (-0.85, 0.05, z), (-0.38, -0.62, z)], [rr * 1.12, rr, rr * 0.92, rr * 0.85], k=0.18, k_interno=0.1)
    m.tubo(P, [(0.75, -0.75, -0.95), (0.2, -0.95, -1.55), (-0.3, -0.75, -1.85)], [0.5, 0.44, 0.36], k=0.2)
    m.elipsoide(P, (-0.42, -0.72, -2.08), (0.22, 0.12, 0.22), k=0.05)
    for f in range(4):
        z = -1.15 + f * 0.77
        # sulcos entre as falanges
        m.cone(P, (-0.5, 0.75, z - 0.5), (-0.5, 0.75, z + 0.5), 0.04, 0.04, k=0.06, op=SUBTRAIR)
    c = np.array([0.7, 0.05, 0.0])
    m.cone(P, c + w * 0.6, c + w * 2.2, 0.95, 0.85, k=0.4)
    return m, (-2.2, -2.2, -3.2), (3.4, 2.4, 3.2), 0.018 * FATOR, {"pele": tri(35000)}, {}


def palma():
    m = Modelo(["pele"])
    P = "pele"
    w = _dir_cotovelo((0.95, 0, -0.08), 0.6)
    m.caixa(P, (0, 0.0, -0.5), (1.3, 0.42, 1.35), arred=0.38)
    m.elipsoide(P, (0.75, 0.35, 0.3), (0.6, 0.35, 0.7), k=0.25)
    for f in range(4):
        x = -1.05 + f * 0.7
        rr = 0.3 if f == 0 else 0.36
        m.tubo(P, [(x, 0.15, -1.6), (x * 1.03, 0.78, -2.25), (x * 1.06, 1.6, -2.42), (x * 1.08, 2.25, -2.2)], [rr * 1.1, rr, rr * 0.92, rr * 0.82], k=0.18, k_interno=0.1)
    m.tubo(P, [(1.25, 0.05, -0.35), (1.95, 0.65, -0.95), (2.1, 1.5, -1.3), (1.95, 2.1, -1.45)], [0.48, 0.44, 0.39, 0.33], k=0.2)
    for f in range(4):
        x = -1.05 + f * 0.7
        m.elipsoide(P, (x * 1.08, 2.3, -2.42), (0.22, 0.24, 0.1), k=0.05, rot=rot_euler(x=-25))
        m.cone(P, (x - 0.4, 1.2, -2.7), (x + 0.4, 1.2, -2.7), 0.035, 0.035, k=0.05, op=SUBTRAIR)
    m.elipsoide(P, (1.95, 2.18, -1.68), (0.24, 0.24, 0.1), k=0.05, rot=rot_euler(x=-35))
    m.cone(P, (0, 0, 0.3) + w * 0.4, (0, 0, 0.3) + w * 2.0, 0.95, 0.85, k=0.4)
    return m, (-2.6, -2.6, -3.4), (3.0, 3.2, 3.0), 0.018 * FATOR, {"pele": tri(35000)}, {}


# =============================================================================
#  TRIDENTE
# =============================================================================
def tridente():
    m = Modelo(["bronze", "ouro"])
    r90 = rot_euler(x=90)
    m.cilindro("bronze", (0, 0, -3.0), 15.0, 0.4, arred=0.05, rot=r90)
    O = "ouro"
    for z in (-1.9, 1.9):
        m.toro(O, (0, 0, z), 0.5, 0.14, rot=r90)
    m.cilindro(O, (0, 0, -16.5), 0.8, 0.62, arred=0.08, rot=r90)
    for z in (-15.6, -17.4):
        m.toro(O, (0, 0, z), 0.66, 0.1, rot=r90)
    for k in range(5):
        m.toro(O, (0, 0, -6.0 - k * 2.0), 0.45, 0.13, rot=r90)
    m.cilindro(O, (0, 0, 12.0), 0.35, 0.6, arred=0.08, rot=r90)
    m.lamina(O, (0, 0, 12.2), (0, 0, 14.6), 0.55, 0.55, (1, 0, 0), k=0.05)
    return m, (-1.2, -1.2, -19.0), (1.2, 1.2, 15.2), 0.02 * FATOR, {"bronze": tri(30000), "ouro": tri(40000)}, {"ouro": 38, "bronze": 50}


def ponta():
    m = Modelo(["ouro"])
    O = "ouro"
    r90 = rot_euler(x=90)
    m.tubo(O, [(-3.75, 0, -1.4), (-3.35, 0, 0.0), (-2.0, 0, 0.7), (0, 0, 0.85), (2.0, 0, 0.7), (3.35, 0, 0.0), (3.75, 0, -1.4)],
           [0.42, 0.5, 0.58, 0.62, 0.58, 0.5, 0.42], k=0.0, k_interno=0.05)
    m.elipsoide(O, (0, 0, 0.75), (1.25, 0.9, 1.1), k=0.2)
    m.cilindro(O, (0, 0, 1.8), 0.6, 0.55, arred=0.06, rot=r90, k=0.15)
    m.cilindro(O, (0, 0, -2.8), 2.6, 0.36, arred=0.05, rot=r90, k=0.15)
    m.lamina(O, (0, 0, -5.0), (0, 0, -10.4), 0.95, 0.42, (1, 0, 0), k=0.08)
    for s in (-1, 1):
        m.lamina(O, (0.35 * s, 0, -6.4), (1.0 * s, 0, -5.1), 0.28, 0.15, (1, 0, 0), k=0.06)
        m.cilindro(O, (3.75 * s, 0, -3.3), 1.9, 0.34, arred=0.05, rot=r90, k=0.15)
        m.lamina(O, (3.75 * s, 0, -4.8), (3.45 * s, 0, -9.0), 0.8, 0.38, (1, 0, 0), k=0.08)
        m.lamina(O, (4.05 * s, 0, -6.0), (4.75 * s, 0, -4.8), 0.26, 0.14, (1, 0, 0), k=0.06)
        for z in (-1.75, -4.7):
            m.toro(O, (3.75 * s, 0, z), 0.4, 0.1, rot=r90)
    m.toro(O, (0, 0, -4.9), 0.42, 0.1, rot=r90)
    return m, (-5.2, -1.4, -11.0), (5.2, 1.4, 2.6), 0.016 * FATOR, {"ouro": tri(70000)}, {"ouro": 38}


# =============================================================================
#  QUADRIL E CAUDA
# =============================================================================
N_ESC = 32  # escamas em volta da cauda (constante: as colunas casam nas juntas)


def _escamar(m, R_medio, comp, y_ini, y_fim, alinhar=0.0):
    """Relevo de escamas no campo 'escamas'; linhas alinhadas em y=alinhar."""
    w = math.tau * R_medio / N_ESC
    n = max(2, 2 * round(comp / (0.62 * w) / 2))
    passo = comp / n
    m.escamas("escamas", (0, 0, 0), N_ESC, passo, 0.13 * w, y_ini, y_fim, R_medio + 3.0 + abs(y_ini) + y_fim,
              fase=(y_ini - alinhar) / passo)
    return w


def quadril():
    m = Modelo(["escamas", "barbatana"])
    m.elipsoide("escamas", (0, 0.2, 0), (4.9, 3.5, 3.85))
    m.cone("escamas", (0, -0.8, 0), (0, -3.6, 0), 4.2, 3.75, k=0.8)
    # escamas começam sob o cinturão; linhas casam com as da cauda em y = -2.2
    m.escamas("escamas", (0, 0, 0), N_ESC, 0.45, 0.085, -1.2, 3.3, 9.0, fase=(-1.2 - 2.2) / 0.45)
    # barbatanas pélvicas
    for s in (-1, 1):
        m.leque("barbatana", (3.7 * s, -1.4, 1.0), (0.7 * s, -0.6, 0.45), (0.25 * s, 0.35, -0.9), 3.3, 65, 0.08, n_raios=7, raio_raio=0.07)
    return m, (-8.0, -4.8, -5.4), (8.0, 4.2, 5.4), 0.03 * FATOR, {"escamas": tri(90000), "barbatana": tri(16000)}, {}, {"escamas": 2}


def _altura_dorsal(g):
    return 1.7 * max(1.0 - g / 8.0, 0.0) ** 0.7 + 0.35


def cauda(i):
    R = 3.8 * 0.86 ** i
    R2 = R * 0.86
    L = 3.6
    m = Modelo(["escamas", "barbatana"])
    m.esfera("escamas", (0, 0, 0), R * 0.97)
    m.cone("escamas", (0, 0, 0), (0, -L, 0), R * 0.97, R2 * 0.97, k=0.3)
    Rm = (R + R2) * 0.5 * 0.97
    w = math.tau * Rm / N_ESC
    n = max(2, 2 * round(L / (0.62 * w) / 2))
    m.escamas("escamas", (0, 0, 0), N_ESC, L / n, 0.13 * w, -R, L + R2, R + L + 1.0, fase=-R / (L / n))
    # barbatana dorsal contínua: envelope cônico fatiado num plano fino
    B = "barbatana"
    h0, h1 = _altura_dorsal(i), _altura_dorsal(i + 1)
    e = 0.09
    m.cone(B, (0, 0, 0), (0, -L, 0), R * 0.97 + h0, R2 * 0.97 + h1, op=TEMP_INICIO)
    m.plano(B, (1, 0, 0), (e / 2, 0, 0), op=TEMP_INTERSECTAR)
    m.plano(B, (-1, 0, 0), (-e / 2, 0, 0), op=TEMP_INTERSECTAR)
    m.plano(B, (0, 0, -1), (0, 0, R * 0.55), op=TEMP_INTERSECTAR)
    nr = 7
    for k in range(nr):
        y = (k + 0.5) / nr * L
        r_y = R * 0.97 + (R2 - R) * 0.97 * y / L
        h_y = h0 + (h1 - h0) * y / L
        m.esfera(B, (0, -y - 0.25, r_y + h_y + 0.22), 0.3, k=0.05, op=TEMP_SUBTRAIR)
    m.gravar(B, 0.03)
    for k in range(nr):
        y = k / nr * L
        r_y = R * 0.97 + (R2 - R) * 0.97 * y / L
        h_y = h0 + (h1 - h0) * y / L
        m.cone(B, (0, -y + 0.3, r_y * 0.9), (0, -y - 0.45, r_y + h_y - 0.06), 0.075, 0.025, k=0.04)
    passo = min(0.03, w / 9.0) * FATOR
    pad = R + 0.4
    return (m, (-pad, -L - R2 - 0.3, -pad), (pad, R + 0.3, R + h0 + 0.4), passo,
            {"escamas": tri(N_ESC * n * 95), "barbatana": tri(9000)}, {}, {"escamas": 2})


def cauda_fim():
    R = 3.8 * 0.86 ** 8
    m = Modelo(["escamas", "barbatana"])
    m.esfera("escamas", (0, 0, 0), R)
    m.elipsoide("escamas", (0, -0.9, 0), (1.05, 1.0, 0.62), k=0.5)
    m.elipsoide("escamas", (0, -1.5, 0), (0.95, 0.6, 0.38), k=0.4)
    m.escamas("escamas", (0, 0, 0), N_ESC, 0.13, 0.025, -R, 1.6, 4.0, fase=-R / 0.13)
    B = "barbatana"
    # caudal em meia-lua: disco A (bordo de ataque) menos disco B (bordo de fuga)
    cA, rA = np.array([0, -5.6, 0]), 6.0
    cB, rB = np.array([0, -10.5, 0]), 7.5
    m.elipsoide(B, (0, -3.2, 0), (7.6, 7.6, 0.24), op=TEMP_INICIO)
    m.esfera(B, cA, rA, k=0.15, op=TEMP_INTERSECTAR)
    m.esfera(B, cB, rB, k=0.25, op=TEMP_SUBTRAIR)
    # festões no bordo de fuga, entre os raios
    for s in (-1, 1):
        for k in range(11):
            psi = math.radians((k + 0.5) / 10 * 52) * s
            p = cB + np.array([math.sin(psi), math.cos(psi), 0]) * (rB - 0.12)
            m.esfera(B, p, 0.26, k=0.06, op=TEMP_SUBTRAIR)
    m.gravar(B, 0.08)
    for s in (-1, 1):
        # bordo de ataque espessado
        pts = [cA + np.array([math.sin(math.radians(a)) * s, math.cos(math.radians(a)), 0]) * (rA - 0.1) for a in np.linspace(2, 90, 12)]
        m.tubo(B, pts, list(np.linspace(0.16, 0.05, 12)), k=0.06)
        for k in range(11):
            psi = math.radians(k / 10 * 52) * s
            fim_ = cB + np.array([math.sin(psi), math.cos(psi), 0]) * (rB + 0.05)
            raiz = np.array([0.25 * s, -0.7, 0])
            fim_ = raiz + (fim_ - raiz) * 0.97
            m.cone(B, raiz, fim_, 0.11, 0.03, k=0.05)
    return m, (-7.8, -8.2, -1.4), (7.8, 1.6, 1.4), 0.024 * FATOR, {"escamas": tri(30000), "barbatana": tri(70000)}, {}, {"escamas": 2, "barbatana": 3}


# =============================================================================
PECAS = {
    "cabeca": cabeca,
    "tronco": tronco,
    "ombro_d": lambda: ombro(1.0),
    "ombro_e": lambda: ombro(-1.0),
    "cotovelo_d": lambda: cotovelo(1.0),
    "cotovelo_e": lambda: cotovelo(-1.0),
    "punho": punho,
    "palma": palma,
    "tridente": tridente,
    "ponta": ponta,
    "quadril": quadril,
    "capa": capa,
    "cauda_fim": cauda_fim,
}
for _i in range(8):
    PECAS["cauda%d" % _i] = (lambda i: (lambda: cauda(i)))(_i)


CACHE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "_cache_rapido" if RAPIDO else "_cache")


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
    for a in sys.argv:
        if a.startswith("--so="):
            so = a[5:].split(",")
    saida = SAIDA
    for a in sys.argv:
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
        r = fn()
        if isinstance(r, dict):
            malhas = r
        else:
            m, bmin, bmax, passo, alvos, duros = r[:6]
            suav = r[6] if len(r) > 6 else None
            malhas = {"%s__%s" % (nome, c): mm for c, mm in sdf.malhar(m, bmin, bmax, passo, alvos, suavizar=suav, angulo_duro=duros).items()}
        for no, mm in malhas.items():
            print("  %s: %d tri" % (no, len(mm.faces)))
        _salvar_cache(nome, malhas)
        todas.update(malhas)
    sdf.exportar(todas, saida)
    tot = sum(len(x.faces) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.0fs -> %s" % (tot, len(todas), time.time() - t0, saida))


if __name__ == "__main__":
    main()

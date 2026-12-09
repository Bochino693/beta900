"""
GALÁXIA X — Ato III: os Supremos (superfície dura de alta definição).

Gera res://modelos3d/supremos.glb com tudo o que é da Galáxia X:
  * inimigos da Guarda Imperial (guarda, sentinela, torreta, lança);
  * o ARAUTO SUPREMO (couraçado-guardião dourado do Portal Antigo);
  * o TRONO SUPREMO (estrado flutuante, três tronos, a Coroa, a gaiola de
    energia e as figuras sentadas dos Imperadores);
  * peças da Cidadela de Zênite (torres em variantes, obelisco, bloco-palácio,
    ponte, muralha, parede do abismo) para MultiMesh, a cela-prisão, os
    prisioneiros e o berço de estase da ala;
  * destroços e o anel antigo do túnel do portal.

Tudo é construído por MALHA DIRETA (supremos_kit.py): sólidos convexos por
planos com arestas chanfradas a 45°, extrusões com bisel, revoluções
facetadas de 6 a 16 lados, chapas em camadas (o vão entre elas é o sulco de
painel), grelhas com aletas, parafusos, pistões. Nenhuma forma primitiva lisa.

Campos (materiais) dos nós "<modelo>_<peça>__<campo>":
  casco (ônix polido), escuro (miolo/recesso), aco (mecânica), ouro,
  acento (laca rubi), luz (rubi), luz_motor / luz_ambar, nucleo, garganta,
  campo (campo de energia facetado), manto, pele, corpo.
Coordenadas já no pivô usado em scripts/modelos_supremos.gd (frente = -Z,
cima = +Y).

Uso:  NUMBA_NUM_THREADS=2 python supremos.py [--so=arauto,trono,...] [--saida=arquivo.glb]
      (--so= refaz só esses modelos; os outros vêm do cache _cache_supremos_kit/)
"""
import math
import os
import sys
import time

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from supremos_kit import (Kit, PecaK, construir, gravar_glb, unit, base, base_y, rot, EIXO_Z,  # noqa: E402
                          recuar, ccw)

AQUI = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(AQUI, "..", "..", "modelos3d", "supremos.glb")
CACHE = os.path.join(AQUI, "_cache_supremos_kit")

EIXO_MZ = rot(x=-90)        # Y local -> -Z do mundo (peças que apontam para a frente)
R_ZY = np.array([[0, 0, 1.0], [0, 1.0, 0], [-1.0, 0, 0]])   # X local -> -Z, Y -> Y, Z -> +X (placas de lado)
S2 = math.sqrt(2.0)


# =============================================================================
#  Atalhos de desenho
# =============================================================================
def placa_xy(k, campo, pts, z0, z1, ch=0.0, c=(0, 0, 0), R=None, cortes=(), ch_v=0.0, sombra=True):
    """Placa de polígono CONVEXO no plano XY, espessura de z0 a z1 (Z local).
    cortes: (normal, ponto) no referencial da placa."""
    Rt = (np.eye(3) if R is None else np.asarray(R, float)) @ EIXO_Z
    loc = [(x, -y) for (x, y) in pts]
    # EIXO_Z leva (x, y, z) local -> (x, -z, y): ponto (x, y, z) da placa = local (x, z, -y)
    cl = [((n[0], n[2], -n[1]), (q[0], q[2], -q[1])) for (n, q) in cortes]
    k.prisma(campo, loc, z0, z1, ch=ch, c=c, R=Rt, cortes=cl, ch_v=ch_v, sombra=sombra)


def placa_zy(k, campo, pts, x0, x1, ch=0.0, c=(0, 0, 0), R=None):
    """Placa de lado: polígono (z, y) qualquer, espessura de x0 a x1."""
    Rt = (np.eye(3) if R is None else np.asarray(R, float)) @ R_ZY
    loc = [(-z, y) for (z, y) in pts]
    k.extrusao(campo, loc, x0, x1, ch=ch, c=c, R=Rt)


def pentagono(w, h, bico=0.62):
    """Placa pontuda para baixo (tassete), topo em y = 0."""
    return [(-w, 0.0), (w, 0.0), (w * 0.88, -h * bico), (0.0, -h), (-w * 0.88, -h * bico)]


def gema_engaste(k, ouro, luz, c, r, eixo, garras=4, n=8, campo_gema=None):
    """Gema lapidada num engaste de ouro com garras."""
    c = np.asarray(c, float)
    e = unit(eixo)
    k.gema(campo_gema or luz, c, r, r * 1.2, eixo=e, n=n)
    t = unit(np.cross(e, (0, 1, 0)) if abs(e[1]) < 0.9 else np.cross(e, (1, 0, 0)))
    b2 = np.cross(e, t)
    for i in range(garras):
        a = 2 * math.pi * (i + 0.5) / garras
        d = t * math.cos(a) + b2 * math.sin(a)
        k.lamina(ouro, c + d * r * 1.15 - e * r * 0.25, c + d * r * 0.72 + e * r * 0.55, r * 0.32, r * 0.16, np.cross(d, e))
    k.anel(ouro, c - e * r * 0.3, n, r * 1.18, r * 0.8, r * 0.1, ch=r * 0.04, R=base_y(-e))


def faixa_parafusos(k, campo, a, b, normal, n, r, h):
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    pts = [a + (b - a) * (i + 0.5) / n for i in range(n)]
    k.parafusos(campo, pts, normal, r, h)


# =============================================================================
#  O ARAUTO SUPREMO — couraçado-guardião do Portal Antigo (~32 m de
#  envergadura, ~28 m de altura). Peito em placas, ombreiras em camadas,
#  saia de tassetes, quilha-espigão, elmo de lâminas com máscara facetada
#  (abre na fúria e revela o núcleo), asas de penas-lâmina com longarina
#  mecânica segurando as TROMBETAS-canhão e a auréola de lâminas.
# =============================================================================
ARAUTO_OMBRO = (5.9, 5.6, 0.6)
ARAUTO_ROSTO = (0.0, 9.0, -1.9)
ARAUTO_NUCLEO = (0.0, 9.0, -1.2)
ARAUTO_TROMBETA = (14.9, 7.6, 0.2)      # ombro + (9,0, 2,0, -0,4)
ARAUTO_GEMA = (10.1, 5.8, -0.55)        # ombro + (4,2, 0,2, -1,15)


def _anel_hex(y, w, f, b):
    return np.array([(w * 0.6, y, -f), (w, y, -f * 0.3), (w * 0.82, y, b), (-w * 0.82, y, b), (-w, y, -f * 0.3),
                     (-w * 0.6, y, -f)])


def arauto_casco():
    k = Kit()
    C, E, A, O, L = "casco", "escuro", "aco", "ouro", "luz"
    # =========== CENTRO (sem espelho) ===========
    # --- miolo do tronco (aparece nos vãos entre as placas)
    k.loft(E, [_anel_hex(-3.8, 1.3, 1.4, 1.5), _anel_hex(-1.2, 2.2, 2.05, 2.0), _anel_hex(1.6, 2.75, 2.45, 2.35),
               _anel_hex(5.2, 2.85, 2.4, 2.45), _anel_hex(6.7, 2.1, 1.8, 1.9)])
    # --- esterno de ouro com o brasão (carcaça facetada, raios, gema rubi)
    placa_xy(k, O, [(-0.42, 0.2), (0.42, 0.2), (0.48, 5.3), (0.0, 5.95), (-0.48, 5.3)], -0.42, 0.05, ch=0.12,
             c=(0, 0, -2.85))
    bz = -3.32
    k.revolver(C, [(0.0, 0.0), (1.12, 0.0), (1.2, 0.12), (1.12, 0.3), (0.86, 0.36), (0.86, 0.5), (0.62, 0.56),
                   (0.62, 0.62), (0.0, 0.62)], 8, c=(0, 3.55, bz + 0.6), R=EIXO_MZ, fase=math.pi / 8,
               tags=["b", "q", "q", "b", "q", "b", "q", "b", "b"])
    k.anel(O, (0, 3.55, -2.92), 8, 1.34, 1.1, 0.1, ch=0.04, R=EIXO_MZ, fase=math.pi / 8)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = np.array([math.cos(a), math.sin(a), 0.0])
        comp = 2.2 if i % 2 == 0 else 1.7
        k.lamina(O, np.array([0, 3.55, bz + 0.38]) + d * 1.2, np.array([0, 3.55, bz + 0.82]) + d * comp, 0.44, 0.16,
                 np.cross((0, 0, 1), d), ombro=0.2)
    gema_engaste(k, O, L, (0, 3.55, bz - 0.1), 0.42, (0, 0, -1), garras=4)
    # --- abdômen: placas centrais em faixas sobrepostas
    faixas = [(1.75, 0.45, 2.42, 1.15), (0.6, -0.75, 2.32, 1.05), (-0.6, -1.95, 2.12, 0.95), (-1.8, -3.1, 1.9, 0.82)]
    for i, (yt, yb, f, w) in enumerate(faixas):
        zc = -f - 0.1 + i * 0.06
        placa_xy(k, C, [(-w, yb), (w, yb), (w * 1.08, yt), (-w * 1.08, yt)], -0.42, 0.1, ch=0.11, c=(0, 0, zc), ch_v=0.08)
        k.filete(O, (-w * 0.95, yt - 0.08, zc - 0.43), (w * 0.95, yt - 0.08, zc - 0.43), (0, 0.3, -1), 0.09, 0.08)
    # --- quilha-espigão com costelas de ouro
    k.lamina(C, (0, -2.6, 0.35), (0, -15.4, 1.6), 2.9, 2.1, (1, 0, 0), ombro=0.12)
    k.lamina(E, (0, -2.8, 1.4), (0, -9.8, 3.1), 1.3, 0.7, (1, 0, 0))
    for y in (-9.2, -10.8, -12.2):
        t = (y + 2.6) / (-15.4 + 2.6)
        k.bloco(O, (0, y, 0.35 + 1.25 * t), (2.9 * (1 - t) * 0.5 + 0.1, 0.16, 2.1 * (1 - t) * 0.5 + 0.1), ch=0.07)
    # --- tassetes centrais (frente e trás) e espinha dorsal
    for (topo, h, w, rad) in ((-2.55, 4.6, 1.38, 2.45), (-5.0, 4.8, 1.12, 2.0), (-8.1, 4.4, 0.85, 1.5)):
        R = rot(x=9)
        c_ = np.array([0.0, topo, -rad])
        placa_xy(k, O, pentagono(w * 1.1, h * 1.04), 0.12, 0.38, ch=0.06, c=c_, R=R)
        placa_xy(k, C, pentagono(w, h), -0.22, 0.14, ch=0.12, c=c_, R=R, ch_v=0.08)
        # nervura central em degrau e dois parafusos
        k.filete(O, c_ + R @ np.array([0, -0.35, -0.22]), c_ + R @ np.array([0, -h * 0.78, -0.22]),
                 R @ np.array([0, 0, -1.0]), 0.16, 0.1)
        k.parafusos(A, [c_ + R @ np.array([sx * w * 0.62, -0.32, -0.22]) for sx in (-1, 1)], R @ np.array([0, 0, -1.0]),
                    0.06, 0.04)
    for (topo, h, w, rad) in ((-2.7, 4.2, 1.5, 2.3), (-5.3, 4.4, 1.1, 1.9)):
        R = rot(y=180) @ rot(x=9)
        c_ = np.array([0, topo, rad])
        placa_xy(k, O, pentagono(w * 1.1, h * 1.04), 0.12, 0.38, ch=0.06, c=c_, R=R)
        placa_xy(k, C, pentagono(w, h), -0.22, 0.14, ch=0.12, c=c_, R=R, ch_v=0.08)
    k.lamina(C, (0, 6.8, 2.55), (0, -3.2, 4.4), 1.2, 0.62, (1, 0, 0), ombro=0.1)
    k.filete(O, (0, 6.35, 3.2), (0, -2.0, 4.88), (0, 0.2, 1), 0.12, 0.12)
    for y in (5.2, 3.6, 2.0, 0.4):
        k.bloco(A, (0, y, 3.05 + (5.2 - y) * 0.17), (0.55, 0.22, 0.45), ch=0.08)
    # --- gola em degraus facetados
    k.revolver(C, [(0.0, 0.0), (2.35, 0.0), (2.5, 0.15), (2.5, 0.42), (2.15, 0.52), (2.15, 0.82), (1.9, 0.9),
                   (1.9, 1.25), (1.55, 1.35), (0.0, 1.35)], 8, c=(0, 6.15, 0.15), fase=math.pi / 8,
               tags=["b", "q", "b", "q", "b", "q", "b", "q", "b", "b"])
    k.anel(O, (0, 6.95, 0.15), 8, 2.25, 1.95, 0.11, ch=0.04, fase=math.pi / 8)
    for i in range(8):
        a = 2 * math.pi * i / 8 + math.pi / 8
        d = np.array([math.cos(a), 0, math.sin(a)])
        if d[2] < -0.5:
            continue
        k.lamina(O, np.array([0, 6.75, 0.15]) + d * 2.25, np.array([0, 8.0, 0.15]) + d * 2.7, 0.5, 0.14,
                 np.array([-d[2], 0, d[0]]))
    # --- elmo: cavidade do núcleo, moldura octogonal, crânio facetado, coroa
    k.bloco(E, (0, 9.0, 0.25), (1.5, 1.8, 0.55), ch=0.12)
    k.revolver(O, [(1.42, 0.0), (2.0, 0.0), (2.12, 0.12), (2.12, 0.3), (1.85, 0.42), (1.6, 0.42), (1.42, 0.3)], 8,
               c=(0, 9.0, -1.0), R=EIXO_MZ, fase=math.pi / 8, tags=["b", "q", "b", "q", "b", "q", "b"],
               ao_convexo=False)
    k.bloco(C, (0, 10.05, 0.55), (1.75, 1.65, 1.65), ch=0.22,
            cortes=[((0, 0.85, -1), (0, 1.05, -1.3)), ((1, 0.8, 0), (1.25, 1.05, 0)), ((-1, 0.8, 0), (-1.25, 1.05, 0)),
                    ((0, 0.75, 1), (0, 0.95, 1.15)), ((0, 0, -1), (0, 0, -1.5))])
    k.lamina(C, (0, 11.4, -0.6), (0, 12.2, 3.6), 0.9, 0.5, (0, 1, 0), ombro=0.3)
    k.bloco(O, (0, 11.35, 0.2), (1.6, 0.22, 0.42), ch=0.08, cortes=[(unit((0, 0.3, -1)), (0, 0, -0.5))])
    gema_engaste(k, O, L, (0, 11.38, -0.32), 0.2, (0, 0.2, -1), garras=4, n=6)
    for i in range(-3, 4):
        a = math.radians(i * 19.0)
        d = unit((math.sin(a), math.cos(a), 0.32))
        comp = 3.6 - abs(i) * 0.6
        p0 = np.array([math.sin(a) * 0.95, 11.45 - abs(i) * 0.12, 0.25])
        k.lamina(O, p0, p0 + d * comp, 0.55 - abs(i) * 0.05, 0.17, (math.cos(a), -math.sin(a), 0), ombro=0.22)
        if i < 3:
            a2 = math.radians((i + 0.5) * 19.0)
            d2 = unit((math.sin(a2), math.cos(a2), 0.5))
            p2 = np.array([math.sin(a2) * 0.9, 11.4, 0.55])
            k.lamina(C, p2, p2 + d2 * comp * 0.62, 0.42, 0.14, (math.cos(a2), -math.sin(a2), 0))
    # =========== UM LADO (espelhado no fim) ===========
    ini = k.marca()
    # --- peitorais em V: duas placas (o vão entre elas guarda um veio rubi)
    cp = np.array([0.0, 0.0, -2.62])
    Rp = rot(y=-21) @ rot(x=-6)
    pt = lambda x, y, z: cp + Rp @ np.array([x, y, z])
    sup = [(0.42, 3.25), (2.75, 3.05), (3.05, 4.1), (2.45, 5.35), (0.42, 5.65)]
    inf = [(0.42, 1.8), (2.55, 2.25), (2.7, 2.85), (0.42, 3.05)]
    for pol in (sup, inf):
        cen = (np.mean([p[0] for p in pol]), np.mean([p[1] for p in pol]))
        placa_xy(k, O, [(cen[0] + (x - cen[0]) * 1.06, cen[1] + (y - cen[1]) * 1.08) for (x, y) in pol], 0.12, 0.34,
                 ch=0.06, c=cp, R=Rp)
        placa_xy(k, C, pol, -0.55, 0.15, ch=0.16, c=cp, R=Rp, ch_v=0.12)
    k.filete(L, pt(0.55, 3.15, -0.2), pt(2.65, 2.95, -0.2), Rp @ np.array([0, 0, -1.0]), 0.08, 0.06)
    k.filete(O, pt(0.6, 5.5, -0.62), pt(2.4, 5.22, -0.62), Rp @ np.array([0, 0.3, -1.0]), 0.14, 0.12)
    k.parafusos(A, [pt(x, y, -0.56) for (x, y) in ((0.75, 4.95), (2.3, 4.75), (0.75, 2.2), (2.2, 2.5))],
                Rp @ np.array([0, 0, -1.0]), 0.07, 0.05)
    # clavícula de ouro em degraus
    placa_xy(k, O, [(0.3, 5.75), (2.6, 5.55), (2.9, 6.05), (0.3, 6.35)], -0.35, 0.1, ch=0.1, c=(0, 0, -2.35),
             R=rot(y=-18))
    # --- placas laterais das faixas do abdômen, viradas 34°
    for i, (yt, yb, f, w) in enumerate(faixas):
        zc = -f - 0.1 + i * 0.06
        pl = [(w * 1.15, yb + 0.05), (w * 1.15 + 1.35 - i * 0.12, yb + 0.15), (w * 1.15 + 1.45 - i * 0.12, yt - 0.05),
              (w * 1.15, yt)]
        placa_xy(k, C, pl, -0.4, 0.1, ch=0.1, c=(0, 0, zc + 0.1), R=rot(y=-34), ch_v=0.06)
    # --- flancos: respiros com aletas sobre a placa lateral
    placa_zy(k, C, [(-1.3, -0.3), (1.6, -0.1), (1.9, 4.6), (-0.9, 4.8)], 2.72, 2.95, ch=0.08)
    for y in (0.9, 3.3):
        k.grelha((2.96, y, 0.35), (0, 0, -1), (0, 1, 0), 1.6, 1.0, 5, 0.24, moldura=C, fundo=E, aleta=A)
    for y in (-0.05, 2.1, 4.5):
        k.filete(O, (3.0, y, -1.0), (3.0, y + 0.05, 1.5), (1, 0, 0), 0.12, 0.12)
    # --- costas: placa dorsal, motor, respiro
    placa_xy(k, C, [(0.35, -2.4), (2.4, -1.6), (2.7, 4.6), (2.1, 6.4), (0.35, 6.6)], -0.12, 0.42, ch=0.15,
             c=(0, 0, 2.3), R=rot(y=20), ch_v=0.1)
    nac = [(0.0, 0.0), (0.82, 0.0), (0.98, 0.16), (0.98, 1.35), (1.08, 1.42), (1.08, 1.68), (0.96, 1.78), (0.8, 2.02),
           (0.72, 1.74), (0.5, 1.68), (0.5, 1.45), (0.0, 1.45)]
    k.revolver(C, nac, 8, c=(2.15, 1.5, 2.45), R=EIXO_Z, fase=math.pi / 8,
               tags=["b", "q", "b", "q", "b", "q", "q", "b", "q", "b", "b", "b"], ao_convexo=False)
    k.anel(O, (2.15, 1.5, 3.05), 8, 1.07, 0.9, 0.12, ch=0.04, R=EIXO_Z, fase=math.pi / 8)
    k.disco("luz_motor", (2.15, 1.5, 3.92), 8, 0.5, 0.03, R=EIXO_Z, fase=math.pi / 8)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        d = np.array([math.cos(a), math.sin(a), 0])
        k.bloco(A, np.array([2.15, 1.5, 3.3]) + d * 1.1, (0.3, 0.55, 0.06), ch=0.02, R=base(d, (0, 0, 1)))
    k.grelha((2.75, 4.6, 2.75), (0, 1, 0), (0.35, 0, 1), 1.4, 1.2, 6, 0.2, moldura=C, fundo=E, aleta=A)
    # --- ombro: deltoide mecânico e ombreira em quatro lâminas sobrepostas
    k.bloco(A, (4.3, 5.25, 0.5), (1.45, 1.15, 1.75), ch=0.3, R=rot(z=-10))
    for j in range(4):
        c_ = np.array([4.55 + 0.4 * j, 6.55 - 0.66 * j, 0.45])
        meia = (1.78 - 0.1 * j, 0.17, 2.35 - 0.2 * j)
        R = rot(z=-15 - 12 * j)
        k.bloco(C, c_, meia, ch=0.12, R=R, cortes=[(unit((0.6, 0, -1)), (meia[0] * 0.55, 0, -meia[2]))])
        k.bloco(O, c_ - R @ np.array([0, 0.12, 0]), (meia[0] + 0.12, 0.08, meia[2] + 0.1), ch=0.05, R=R)
    k.lamina(O, (4.3, 6.75, 0.5), (5.4, 8.9, 1.5), 1.9, 0.26, (0, 0, 1), ombro=0.25)
    k.lamina(C, (4.9, 6.6, 0.4), (6.1, 7.9, 1.2), 1.4, 0.22, (0, 0, 1), ombro=0.2)
    faixa_parafusos(k, A, (3.55, 6.72, -1.88), (5.55, 6.15, -1.7), (0, 0.3, -1), 5, 0.07, 0.05)
    # --- saia: tassetes laterais (ônix sobre ouro) em três camadas
    for (topo, h, w, rad, angs) in ((-2.55, 4.6, 1.38, 2.45, (38, 76)), (-5.0, 4.8, 1.12, 2.0, (40, 80)),
                                     (-8.1, 4.4, 0.85, 1.5, (45,))):
        for ang in angs:
            R = rot(y=-ang) @ rot(x=9)
            c_ = np.array([math.sin(math.radians(ang)) * rad, topo, -math.cos(math.radians(ang)) * rad])
            placa_xy(k, O, pentagono(w * 1.1, h * 1.04), 0.12, 0.38, ch=0.06, c=c_, R=R)
            placa_xy(k, C, pentagono(w, h), -0.22, 0.14, ch=0.12, c=c_, R=R, ch_v=0.08)
    # --- guardas do elmo (bochechas), respiro, chifre de ouro
    placa_zy(k, C, [(-2.25, 7.0), (0.95, 6.85), (1.55, 8.6), (0.95, 11.05), (-1.25, 11.5), (-2.3, 9.7)], 1.6, 2.12,
             ch=0.1)
    placa_zy(k, O, [(-2.35, 6.85), (-0.5, 6.75), (-0.6, 7.6), (-2.25, 9.6)], 2.0, 2.22, ch=0.06)
    k.grelha((2.13, 9.0, -0.35), (0, 0, -1), (0, 1, 0), 1.2, 1.2, 4, 0.16, moldura=O, fundo=E, aleta=A)
    k.lamina(O, (1.85, 10.3, 0.4), (2.75, 12.6, 3.1), 0.9, 0.22, (0, 0.6, -1), ombro=0.15)
    k.lamina(C, (1.75, 9.6, 0.8), (2.55, 10.8, 3.4), 0.8, 0.2, (0, 1, -0.3), ombro=0.15)
    k.espelhar(ini)
    return PecaK("casco", k, esc_ao=2.2)


def arauto_mascara():
    """Meia máscara facetada (a outra metade é o espelho): testa, sobrancelha,
    fenda dos olhos com luz rubi, crista nasal, maçã, queixo com grade."""
    k = Kit()
    O, C, E, L = "ouro", "casco", "escuro", "luz"
    # fundo escuro (por trás das fendas)
    k.bloco(E, (0.8, 0.0, 0.32), (0.8, 2.1, 0.12))
    # testa e sobrancelha
    placa_xy(k, O, [(0.0, 1.08), (1.48, 1.3), (1.58, 2.02), (0.92, 2.42), (0.0, 2.52)], -0.52, 0.32, ch=0.1,
             cortes=[((0.55, 0, -1), (0.9, 0, -0.52))], ch_v=0.06)
    placa_xy(k, O, [(0.12, 0.86), (1.46, 1.08), (1.52, 1.34), (0.12, 1.2)], -0.8, 0.2, ch=0.08,
             cortes=[((0.4, 0, -1), (0.9, 0, -0.8))])
    k.gema(L, (0.62, 1.8, -0.5), 0.14, 0.16, eixo=(0, 0.25, -1), n=6)
    # olho: fenda inclinada com a luz rubi recuada
    k.bloco(L, (0.86, 0.7, 0.08), (0.55, 0.075, 0.1), R=rot(z=9))
    # crista nasal (meia cunha)
    placa_xy(k, O, [(0.0, -0.95), (0.3, -0.62), (0.3, 1.0), (0.0, 1.25)], -1.0, 0.3, ch=0.0,
             cortes=[((1, 0, -0.9), (0.0, 0, -1.0)), ((0, -1, -0.5), (0, -0.95, -1.0))])
    # maçã do rosto (chanfrada para o lado)
    placa_xy(k, O, [(0.32, -0.78), (1.42, -0.6), (1.6, 0.52), (0.32, 0.52)], -0.6, 0.3, ch=0.09,
             cortes=[((0.64, 0, -1), (0.9, 0, -0.6))], ch_v=0.06)
    # lágrima de ônix
    k.filete(C, (1.02, 0.42, -0.5), (0.92, -0.82, -0.36), (0.3, 0, -1), 0.13, 0.1)
    # queixo com grade de voz
    placa_xy(k, O, [(0.0, -2.3), (0.92, -2.02), (1.36, -1.2), (1.3, -0.86), (0.0, -0.9)], -0.55, 0.3, ch=0.09,
             cortes=[((0.5, 0, -1), (0.8, 0, -0.55)), ((0, -0.6, -1), (0, -2.0, -0.55))])
    k.bloco(E, (0.42, -1.48, -0.6), (0.44, 0.34, 0.06))
    for j in range(3):
        y = -1.25 - j * 0.22
        k.filete(O, (0.0, y, -0.66), (0.82, y + 0.04, -0.66), (0, 0, -1), 0.08, 0.08)
    # flange da mandíbula
    placa_xy(k, C, [(1.3, -1.9), (1.74, -1.2), (1.8, 0.7), (1.52, 1.5), (1.34, 0.5)], -0.35, 0.45, ch=0.08)
    k.parafusos("aco", [(1.62, -1.0, -0.36), (1.65, 0.2, -0.36)], (0, 0, -1), 0.07, 0.05)
    return PecaK("mascara_d", k, origem=ARAUTO_ROSTO, espelho="mascara_e", esc_ao=1.0)


def arauto_nucleo():
    """Núcleo: cristal principal e quatro menores numa carcaça de garras."""
    k = Kit()
    O, N, C = "ouro", "nucleo", "casco"
    pts = [(0, 0, -1.1), (0, 0, 0.6)]
    for i in range(8):
        a = 2 * math.pi * i / 8
        pts.append((math.cos(a) * 0.72, math.sin(a) * 0.72, -0.12))
        pts.append((math.cos(a + math.pi / 8) * 0.55, math.sin(a + math.pi / 8) * 0.55, 0.22))
    k.casca(N, pts, sombra=False)
    for i in range(4):
        a = 2 * math.pi * i / 4
        d = np.array([math.cos(a), math.sin(a), 0])
        k.lamina(N, d * 0.45 + np.array([0, 0, 0.1]), d * 1.0 + np.array([0, 0, -0.65]), 0.3, 0.24,
                 np.cross(d, (0, 0, 1)), sombra=False)
        a2 = a + math.pi / 4
        d2 = np.array([math.cos(a2), math.sin(a2), 0])
        k.lamina(O, d2 * 1.25 + np.array([0, 0, 0.5]), d2 * 0.62 + np.array([0, 0, -0.95]), 0.3, 0.14,
                 np.cross(d2, (0, 0, 1)), ombro=0.3)
    k.anel(O, (0, 0, 0.45), 8, 1.32, 1.02, 0.1, ch=0.04, R=EIXO_Z, fase=math.pi / 8)
    k.disco(C, (0, 0, 0.62), 8, 1.1, 0.08, ch=0.03, R=EIXO_Z, fase=math.pi / 8)
    return PecaK("nucleo", k, origem=ARAUTO_NUCLEO, esc_ao=0.8)


def arauto_escudo():
    """Campo facetado JUSTO na frente do rosto (meia casca icosaédrica)."""
    k = Kit()
    t = (1 + 5 ** 0.5) / 2
    V = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
         (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    V = [unit(v) for v in V]
    F = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6),
         (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7),
         (9, 8, 1)]
    # subdivide uma vez
    Vl = list(V)
    meio = {}

    def m(a, b):
        ch_ = (min(a, b), max(a, b))
        if ch_ not in meio:
            Vl.append(unit((np.asarray(Vl[a]) + np.asarray(Vl[b])) * 0.5))
            meio[ch_] = len(Vl) - 1
        return meio[ch_]
    F2 = []
    for (a, b, c) in F:
        ab, bc, ca = m(a, b), m(b, c), m(c, a)
        F2 += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
    # vértices no pivô ARAUTO_ESCUDO = (0, 9, -1,75): o Chefe encolhe o nó até sumir
    P = np.array(Vl) * np.array([2.25, 2.55, 1.5])
    T = [f for f in F2 if P[list(f)].mean(0)[2] < 0.3]
    k._bloco("campo", P, T, list(range(len(T))), ["b"] * len(T), bary=True)
    return PecaK("escudo", k, origem=(0.0, 9.0, -1.75), isolada=True)


def _pena_asa(k, p, dr, comp, larg, i, C, O, L, A):
    """Pena-lâmina da asa: lâmina principal, rebordo de ouro atrás, cobertura
    menor por cima, veio de luz e o nó mecânico na raiz."""
    dr = unit(dr)
    u = dr
    v = unit(np.cross((0, 0, 1), u))
    cont = [(0.0, -0.42 * larg), (comp * 0.16, -0.5 * larg), (comp * 0.84, -0.22 * larg), (comp, 0.0),
            (comp * 0.78, 0.36 * larg), (comp * 0.1, 0.5 * larg), (0.0, 0.42 * larg)]
    k.pena(C, cont, 0.34, p, u, v, cume=0.5)
    cont_o = [(x * 1.03 - 0.05, y * 1.14) for (x, y) in cont]
    k.pena(O, cont_o, 0.14, p + np.array([0, 0, 0.17]), u, v, cume=0.6)
    cob = [(0.0, -0.46 * larg), (comp * 0.4, -0.3 * larg), (comp * 0.52, 0.0), (comp * 0.36, 0.3 * larg), (0.0, 0.46 * larg)]
    k.pena(C, cob, 0.26, p + u * 0.15 + np.array([0, 0, -0.24]), u, v, cume=0.55)
    k.filete(O, p + u * comp * 0.06 + v * 0.42 * larg + np.array([0, 0, -0.3]),
             p + u * comp * 0.45 + v * 0.26 * larg + np.array([0, 0, -0.28]), (0, 0, -1), 0.09, 0.08)
    if i % 2 == 0:
        k.filete("acento", p + u * comp * 0.55 + np.array([0, 0, -0.16]), p + u * comp * 0.86 + np.array([0, 0, -0.13]),
                 (0, 0, -1), 0.07, 0.05)
    k.bloco(A, p - u * 0.05 + np.array([0, 0, 0.0]), (0.32, 0.24, 0.4), ch=0.08, R=base(u, v))


def arauto_asa():
    """Asa: longarina mecânica em dois segmentos (úmero e antebraço) com
    blindagem em camadas, cotovelo de ouro, pistões, oito penas-lâmina,
    engaste da gema e berço da trombeta na ponta."""
    k = Kit()
    C, E, A, O, L = "casco", "escuro", "aco", "ouro", "luz"
    p0 = np.array([0.4, 0.1, 0.45])
    p1 = np.array([4.7, 1.15, 0.55])
    p2 = np.array([8.6, 2.0, 0.55])
    # cubo do ombro
    k.disco(A, (0.1, 0.05, 0.4), 10, 1.25, 0.75, ch=0.18, R=EIXO_Z, fase=math.pi / 10)
    k.anel(O, (0.1, 0.05, -0.38), 10, 1.32, 0.95, 0.1, ch=0.04, R=EIXO_Z, fase=math.pi / 10)
    k.disco(C, (0.1, 0.05, -0.48), 10, 0.85, 0.1, ch=0.04, R=EIXO_Z, fase=math.pi / 10)
    k.parafusos(O, [(0.1 + 1.08 * math.cos(a), 0.05 + 1.08 * math.sin(a), -0.5) for a in np.linspace(0, 2 * math.pi, 8, endpoint=False)],
                (0, 0, -1), 0.08, 0.06)
    for (a, b, w, h) in ((p0, p1, 1.05, 0.95), (p1, p2, 0.85, 0.75)):
        d = unit(b - a)
        nt = unit(np.array([0, 1.0, 0]) - d * d[1])
        k.viga(E, a, b, w, h, normal=nt, ch=0.18)
        # blindagem de cima em duas lâminas e de frente
        L_ = np.linalg.norm(b - a)
        for j in range(2):
            c0 = a + d * L_ * (0.27 + 0.47 * j) + nt * (h * 0.5 + 0.05)
            k.bloco(C, c0, (L_ * 0.25, 0.14, w * 0.62), ch=0.08, R=base(d, nt),
                    cortes=[((1, 0.6, 0), (L_ * 0.25 * 0.8, 0, 0))])
            k.filete(O, c0 + nt * 0.15 - d * L_ * 0.22 + np.array([0, 0, -w * 0.45]),
                     c0 + nt * 0.15 + d * L_ * 0.2 + np.array([0, 0, -w * 0.45]), nt, 0.1, 0.08)
        fr = np.cross(d, nt)
        if fr[2] > 0:
            fr = -fr
        k.chapa(C, (a + b) * 0.5 + fr * w * 0.5 - nt * h * 0.1, nt, d,
                [(-h * 0.35, -L_ * 0.44), (-h * 0.3, L_ * 0.44), (h * 0.32, L_ * 0.4), (h * 0.36, -L_ * 0.4)], 0.12, ch=0.05)
        k.pistao(A, O, a + d * 0.6 - nt * h * 0.55, b - d * 0.8 - nt * h * 0.5, 0.13)
    # cotovelo
    k.disco(O, p1 + np.array([0, 0, -0.1]), 8, 0.78, 0.72, ch=0.16, R=EIXO_Z, fase=math.pi / 8)
    k.disco(A, p1 + np.array([0, 0, -0.86]), 8, 0.42, 0.06, ch=0.03, R=EIXO_Z, fase=math.pi / 8)
    k.parafusos(C, [p1 + np.array([0.5 * math.cos(a), 0.5 * math.sin(a), -0.83]) for a in np.linspace(0, 2 * math.pi, 6, endpoint=False)],
                (0, 0, -1), 0.06, 0.05)
    # penas
    for i in range(8):
        t = 0.05 + 0.13 * i
        if t < 0.5:
            p = p0 + (p1 - p0) * (t / 0.5)
        else:
            p = p1 + (p2 - p1) * ((t - 0.5) / 0.5)
        p = p + np.array([0, -0.35, 0.05 + 0.03 * i])
        dr = (0.2 + 0.12 * i, -1.0, 0.0)
        _pena_asa(k, p, dr, 4.6 + 0.62 * i, 0.95 + 0.04 * i, i, C, O, L, A)
    # engaste da gema (a gema é peça à parte, ponto fraco)
    g = np.array(ARAUTO_GEMA) - np.array(ARAUTO_OMBRO)
    k.revolver(C, [(0.0, 0.0), (1.15, 0.0), (1.22, 0.1), (1.05, 0.38), (0.82, 0.42), (0.82, 0.18), (0.0, 0.18)], 8,
               c=g + np.array([0, 0, 0.7]), R=EIXO_MZ, fase=math.pi / 8, tags=["b", "q", "q", "b", "q", "b", "b"],
               ao_convexo=False)
    k.anel(O, g + np.array([0, 0, 0.22]), 8, 0.95, 0.74, 0.1, ch=0.04, R=EIXO_Z, fase=math.pi / 8)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        d = np.array([math.cos(a), math.sin(a), 0])
        k.lamina(O, g + d * 1.05 + np.array([0, 0, 0.3]), g + d * 1.75 + np.array([0, 0, 0.45]), 0.4, 0.14,
                 np.cross(d, (0, 0, 1)))
    # berço da trombeta: anel facetado e garfo
    tp = np.array([9.0, 2.0, -0.4])
    k.anel(O, tp + np.array([0, 0, 0.75]), 10, 1.5, 1.2, 0.2, ch=0.06, R=EIXO_Z, fase=math.pi / 10)
    for s in (-1, 1):
        k.bloco(C, tp + np.array([-0.35, 1.35 * s, 0.9]), (0.55, 0.22, 0.5), ch=0.08)
    k.viga(A, p2 - np.array([0.3, 0, 0]), tp + np.array([-1.3, 0, 0.9]), 0.7, 0.6, ch=0.12)
    return PecaK("asa_d", k, origem=ARAUTO_OMBRO, espelho="asa_e", esc_ao=1.6)


def arauto_trombeta():
    """Trombeta-canhão de 12 faces: culatra com aletas e respiros, flanges
    aparafusadas, nervuras, pistões de válvula, campânula escalonada com a
    borda recortada em dentes e a garganta acesa (o disparo sai dali)."""
    k = Kit()
    C, E, A, O, L = "casco", "escuro", "aco", "ouro", "luz"
    n = 12
    f12 = math.pi / 12
    # culatra (z +0,4 .. +2,7)
    k.revolver(C, [(0.0, -2.7), (0.86, -2.7), (1.06, -2.5), (1.06, -0.75), (0.95, -0.6), (0.0, -0.6)], 8,
               R=EIXO_MZ, fase=math.pi / 8, tags=["b", "q", "b", "q", "b", "b"])
    for z in (2.3, 0.95):
        k.anel(O, (0, 0, z), 8, 1.14, 0.98, 0.12, ch=0.04, R=EIXO_Z, fase=math.pi / 8)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        k.bloco(A, d * 1.12 + np.array([0, 0, 1.62]), (0.3, 0.5, 0.06), ch=0.02, R=base(d, (0, 0, 1)))
    k.revolver(A, [(0.0, -3.2), (0.6, -3.2), (0.7, -3.08), (0.7, -2.7), (0.0, -2.7)], 8, R=EIXO_MZ, fase=math.pi / 8)
    # colar do pivô
    k.revolver(O, [(0.0, -0.62), (1.12, -0.62), (1.2, -0.5), (1.2, 0.2), (1.08, 0.32), (0.0, 0.32)], n, R=EIXO_MZ,
               fase=f12, tags=["b", "q", "b", "q", "b", "b"])
    # tubo em segmentos com flanges, nervuras e parafusos
    zs = [0.3, 2.0, 3.8, 5.6, 7.55]
    raios = [0.66, 0.62, 0.58, 0.55, 0.53]
    for s in range(len(zs) - 1):
        z0, z1 = zs[s], zs[s + 1]
        r0, r1 = raios[s], raios[s + 1]
        k.revolver(O if s % 2 else C, [(0.0, z0), (r0, z0), (r1, z1), (0.0, z1)], n, R=EIXO_MZ, fase=f12)
        k.anel(C if s % 2 else O, (0, 0, -z1), n, r1 + 0.24, r1 - 0.05, 0.13, ch=0.05, R=EIXO_Z, fase=f12)
        for j in range(6):
            a = f12 + 2 * math.pi * j / 6 + math.pi / 12
            d = np.array([math.cos(a), math.sin(a), 0])
            k.parafusos(A, [d * (r1 + 0.15) - np.array([0, 0, z1 + 0.13])], (0, 0, -1), 0.045, 0.04)
        for j in range(4):
            a = math.pi / 4 + j * math.pi / 2
            d = np.array([math.cos(a), math.sin(a), 0])
            k.filete(O if s % 2 == 0 else C, d * (r0 * 0.97) - np.array([0, 0, z0 + 0.2]),
                     d * (r1 * 0.97) - np.array([0, 0, z1 - 0.2]), d, 0.12, 0.14)
    # pistões de válvula (três, em cima do tubo)
    for j, z in enumerate((2.5, 3.1, 3.7)):
        p = np.array([0, 0.62, -z])
        k.haste(A, p, p + np.array([0, 0.75, 0]), 0.17, 8, ch=0.03)
        k.disco(O, p + np.array([0, 0.85, 0]), 8, 0.24, 0.08, ch=0.03, fase=math.pi / 8)
    k.bloco(C, (0, 0.62, -3.1), (0.18, 0.1, 0.95), ch=0.04)
    # campânula: perfil fechado (casca externa, lábio, interior em degraus)
    perfil = [(0.53, 7.5), (0.6, 8.2), (0.78, 8.85), (1.05, 9.45), (1.42, 10.0), (1.82, 10.45), (2.08, 10.78),
              (2.12, 10.95), (1.96, 11.0), (1.84, 10.86), (1.84, 10.66), (1.52, 10.6), (1.52, 10.28), (1.18, 10.22),
              (1.18, 9.86), (0.86, 9.8), (0.86, 9.45), (0.52, 9.4)]
    perfil = [(r, -y) for (r, y) in perfil][::-1]  # eixo Y local -> -Z: y = -z; inverte para manter anti-horário

    def dentes(kk, j, r):
        # lábio (vértices 0..3 da lista invertida = borda) recortado em dentes
        y = perfil[j][1]
        if j in (len(perfil) - 9, len(perfil) - 8, len(perfil) - 10) and kk % 2 == 1:
            return (r * 0.96, y + 0.3)
        return r
    k.revolver(O, perfil, n * 2, R=EIXO_Z, fase=f12, mod_raio=dentes, ao_convexo=False)
    # garganta acesa e anel interno
    k.disco("garganta", (0, 0, -9.42), n, 0.6, 0.04, R=EIXO_Z, fase=f12)
    k.anel(A, (0, 0, -9.5), n, 0.62, 0.42, 0.06, R=EIXO_Z, fase=f12)
    # nervuras externas da campânula e cinta de ouro
    for j in range(6):
        a = f12 + 2 * math.pi * j / 6
        d = np.array([math.cos(a), math.sin(a), 0])
        k.lamina(C, d * 0.66 - np.array([0, 0, 8.2]), d * 2.0 - np.array([0, 0, 10.72]), 0.2, 0.2, np.cross(d, (0, 0, 1)))
    k.anel(C, (0, 0, -8.55), n, 0.95, 0.66, 0.14, ch=0.05, R=EIXO_Z, fase=f12)
    # filetes de luz em fendas da culatra
    for i in range(4):
        a = 2 * math.pi * i / 4 + math.pi / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        k.filete(L, d * 1.07 + np.array([0, 0, 2.15]), d * 1.07 + np.array([0, 0, 1.12]), d, 0.07, 0.05)
    return PecaK("trombeta_d", k, origem=ARAUTO_TROMBETA, espelho="trombeta_e", esc_ao=1.0)


def arauto_gema():
    k = Kit()
    O = "ouro"
    k.gema("nucleo", (0, 0, -0.05), 0.62, 0.75, eixo=(0, 0, -1), n=8)
    for i in range(4):
        a = 2 * math.pi * (i + 0.5) / 4
        d = np.array([math.cos(a), math.sin(a), 0])
        k.lamina(O, d * 0.74 + np.array([0, 0, 0.32]), d * 0.42 + np.array([0, 0, -0.42]), 0.22, 0.1,
                 np.cross(d, (0, 0, 1)), ombro=0.3)
    k.anel(O, (0, 0, 0.3), 8, 0.78, 0.5, 0.08, ch=0.03, R=EIXO_Z, fase=math.pi / 8)
    return PecaK("gema", k, isolada=True, esc_ao=0.6)


def arauto_halo():
    """Um dos 12 segmentos da auréola (anel de raio ~7,5 em torno de Z):
    arco de ouro escalonado, contra-arco de ônix, lâmina radial com
    cumeeira, espinhos menores e gema rubi engastada."""
    k = Kit()
    C, O, L, A = "casco", "ouro", "luz", "aco"
    arco = (math.radians(-12.5), math.radians(12.5), 3)
    k.revolver(O, [(6.95, -0.28), (7.95, -0.28), (8.12, -0.12), (8.12, 0.12), (7.95, 0.28), (6.95, 0.28), (6.8, 0.12),
                   (6.8, -0.12)], 0, R=EIXO_Z, arco=arco, tags=["b", "q", "b", "q", "b", "q", "b", "q"])
    k.revolver(C, [(7.05, -0.48), (7.7, -0.48), (7.78, -0.4), (7.78, -0.26), (7.05, -0.26)], 0, R=EIXO_Z,
               arco=(math.radians(-10.5), math.radians(10.5), 3), tags=["b", "q", "b", "b", "b"])
    k.revolver(A, [(7.1, 0.26), (7.85, 0.26), (7.85, 0.52), (7.1, 0.52)], 0, R=EIXO_Z,
               arco=(math.radians(-8), math.radians(8), 2))
    k.pena(O, [(8.0, -0.5), (9.1, -0.56), (11.7, 0.0), (9.1, 0.56), (8.0, 0.5)], 0.32, (0, 0, -0.05), (1, 0, 0),
           (0, 1, 0), cume=0.45)
    k.pena(C, [(7.9, -0.78), (9.9, 0.0), (7.9, 0.78)], 0.26, (0, 0, 0.2), (1, 0, 0), (0, 1, 0), cume=0.5)
    for s in (-1, 1):
        a = math.radians(8.5 * s)
        d = np.array([math.cos(a), -math.sin(a), 0])
        k.lamina(O, d * 8.05, d * 9.35, 0.3, 0.14, np.cross(d, (0, 0, 1)), ombro=0.2)
    gema_engaste(k, O, L, (7.45, 0.0, -0.52), 0.24, (0, 0, -1), garras=4, n=6)
    for s in (-1, 1):
        a = math.radians(6 * s)
        k.parafusos(A, [(7.45 * math.cos(a), -7.45 * math.sin(a), -0.5)], (0, 0, -1), 0.06, 0.05)
    return PecaK("halo", k, isolada=True, esc_ao=1.0)


# =============================================================================
#  O TRONO SUPREMO — estrado flutuante de Zênite (~27 m de diâmetro): três
#  camadas octogonais com cornija, friso de painéis e fendas rubi,
#  contrafortes, colunas facetadas com capitel, escadaria com balaustrada,
#  emissores antigravidade e o espigão invertido com costelas. Em cima, o
#  trono central (Xerion) e os laterais (Kravos e Nyxara), a Coroa Suprema
#  dentro da gaiola facetada e as figuras sentadas de manto de placas.
# =============================================================================
TRONO_C = (0.0, 2.4, 1.5)
TRONO_L = (7.8, 1.2, 3.0)
TRONO_COROA = (0.0, 12.5, -0.5)
F8 = math.pi / 8


def _dir(a):
    return np.array([math.cos(a), 0.0, math.sin(a)])


def _tang(a):
    return np.array([-math.sin(a), 0.0, math.cos(a)])


def _r_radial(a):
    """Referencial X = radial, Y = cima, Z = tangente (destro)."""
    d = _dir(a)
    return np.stack([d, np.array([0, 1.0, 0]), np.cross(d, (0, 1.0, 0))], axis=1)


def _coluna(k, p, alto, r, C, O, L, E):
    """Coluna octogonal facetada: plinto em degraus, fuste com caneluras e
    anéis de luz, capitel alargado, ábaco e agulha de ouro."""
    p = np.asarray(p, float)
    k.revolver(C, [(0.0, 0.0), (r * 1.75, 0.0), (r * 1.75, 0.32), (r * 1.6, 0.42), (r * 1.4, 0.42), (r * 1.4, 0.62),
                   (r * 1.2, 0.72), (r * 1.05, 0.72), (r, 0.85), (r * 0.9, alto * 0.86), (r * 1.25, alto * 0.93),
                   (r * 1.42, alto * 0.93), (r * 1.42, alto), (0.0, alto)], 8, c=p, fase=F8,
               tags=["b", "b", "q", "b", "b", "q", "b", "q", "b", "q", "b", "b", "b", "b"])
    k.anel(O, p + np.array([0, 0.36, 0]), 8, r * 1.8, r * 1.3, 0.05, ch=0.02, fase=F8)
    k.anel(O, p + np.array([0, alto * 0.93, 0]), 8, r * 1.48, r * 1.0, 0.05, ch=0.02, fase=F8)
    for t in (0.36, 0.55, 0.74):
        y = alto * t
        k.anel(O, p + np.array([0, y + 0.13, 0]), 8, r * 1.13, r * 0.7, 0.04, fase=F8)
        k.anel(L, p + np.array([0, y, 0]), 8, r * 1.0, r * 0.7, 0.07, fase=F8)
        k.anel(O, p + np.array([0, y - 0.13, 0]), 8, r * 1.13, r * 0.7, 0.04, fase=F8)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = _dir(a)
        rr = r * 0.95 * math.cos(F8)
        k.filete(E, p + d * rr + np.array([0, 0.95, 0]), p + d * rr * 0.97 + np.array([0, alto * 0.3, 0]), d, 0.07, 0.03)
    k.lamina(O, p + np.array([0, alto, 0]), p + np.array([0, alto + r * 3.6, 0]), r * 1.3, r * 1.3, (1, 0, 1), ombro=0.15)


def trono_base():
    k = Kit()
    C, O, L, E, A = "casco", "ouro", "luz", "escuro", "aco"
    # --- corpo em três camadas (revoluções octogonais com chanfros e cornija)
    k.revolver(C, [(0.0, -9.0), (3.75, -9.0), (4.0, -8.75), (7.35, -6.3), (7.5, -6.15), (7.5, -6.0), (0.0, -6.0)], 8,
               fase=F8, tags=["b", "q", "b", "q", "b", "b", "b"])
    k.anel(O, (0, -5.9, 0), 8, 7.78, 7.0, 0.11, ch=0.04, fase=F8)
    k.revolver(C, [(0.0, -5.8), (7.55, -5.8), (7.7, -5.65), (11.85, -2.75), (12.0, -2.6), (12.0, -2.45), (0.0, -2.45)],
               8, fase=F8, tags=["b", "q", "b", "q", "b", "b", "b"])
    k.anel(O, (0, -2.38, 0), 8, 12.28, 11.4, 0.09, ch=0.03, fase=F8)
    k.revolver(C, [(0.0, -2.3), (12.2, -2.3), (12.35, -2.15), (12.35, -0.6), (12.62, -0.45), (12.98, -0.45),
                   (13.08, -0.35), (13.08, -0.06), (12.98, 0.0), (0.0, 0.0)], 8, fase=F8,
               tags=["b", "q", "b", "q", "b", "q", "b", "q", "b", "b"])
    k.anel(O, (0, -0.25, 0), 8, 13.14, 12.6, 0.07, ch=0.02, fase=F8)
    # --- degraus superiores com focinho de ouro
    for (r0, y0, y1) in ((10.5, 0.0, 1.2), (6.5, 1.2, 2.4)):
        k.revolver(C, [(0.0, y0), (r0, y0), (r0, y1 - 0.18), (r0 - 0.18, y1), (0.0, y1)], 8, fase=F8,
                   tags=["b", "b", "q", "b", "b"])
        k.anel(O, (0, y1 - 0.24, 0), 8, r0 + 0.06, r0 - 0.4, 0.05, fase=F8)
        k.anel(E, (0, y0 + 0.45, 0), 8, r0 + 0.02, r0 - 0.3, 0.12, fase=F8)
    # --- friso: painéis em relevo e fendas rubi em cada face da camada de cima
    rf = 12.35 * math.cos(F8)
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        d = _dir(a)
        t = _tang(a)
        for j in range(-1, 2):
            o = d * rf + t * (j * 3.0) + np.array([0, -1.38, 0])
            k.chapa(C, o, t, (0, 1, 0), [(-1.2, -0.62), (1.2, -0.62), (1.2, 0.62), (-1.2, 0.62)], 0.14, ch=0.06)
            k.chapa(A, o + d * 0.14, t, (0, 1, 0), [(-0.75, -0.3), (0.75, -0.3), (0.75, 0.3), (-0.75, 0.3)], 0.07, ch=0.03)
            k.parafusos(O, [o + d * 0.15 + t * sx * 1.0 + np.array([0, sy * 0.45, 0]) for sx in (-1, 1) for sy in (-1, 1)],
                        d, 0.05, 0.04)
        for j in (-1.5, 1.5):
            o = d * (rf + 0.02) + t * (j * 3.0) + np.array([0, -1.38, 0])
            k.bloco(L, o, (0.03, 0.55, 0.06), R=_r_radial(a))
            for s in (-1, 1):
                k.bloco(O, o + t * s * 0.14, (0.08, 0.6, 0.05), ch=0.02, R=_r_radial(a))
        # fendas rubi na camada inclinada
        nn = unit(d * 2.9 + np.array([0, -4.15, 0]))
        for j in (-1, 1):
            p = d * 9.9 * math.cos(F8) + np.array([0, -4.25, 0]) + t * j * 1.6
            k.chapa(C, p, t, np.cross(nn, t), [(-1.1, -0.5), (1.1, -0.5), (1.1, 0.5), (-1.1, 0.5)], 0.12, ch=0.05)
            k.chapa(L, p + nn * 0.12, t, np.cross(nn, t), [(-0.8, -0.06), (0.8, -0.06), (0.8, 0.06), (-0.8, 0.06)], 0.03)
    # --- contrafortes nos vértices da camada inclinada, com nervura de ouro
    for i in range(8):
        a = 2 * math.pi * i / 8 + F8
        R = _r_radial(a)
        k.extrusao(C, [(7.3, -6.5), (8.1, -6.5), (12.75, -3.2), (12.75, -2.2), (11.95, -2.2), (7.3, -5.6)], -0.45, 0.45,
                   ch=0.1, R=R)
        k.filete(O, R @ np.array([8.2, -6.42, 0]), R @ np.array([12.7, -3.22, 0]), R @ unit(np.array([0.58, -0.82, 0])),
                 0.32, 0.08)
        gema_engaste(k, O, L, R @ np.array([12.85, -2.75, 0]), 0.17, R @ np.array([1.0, 0, 0]), garras=4, n=6)
        # emissores antigravidade (um vértice sim, outro não)
        if i % 2 == 1:
            nn = unit(R @ np.array([2.9, -4.15, 0]))
            pa = R @ np.array([9.6, -4.75, 2.6])
            Rn = base_y(nn)
            k.disco(C, pa, 8, 1.35, 0.35, ch=0.12, R=Rn, fase=F8)
            k.anel(O, pa + nn * 0.4, 8, 1.28, 0.95, 0.08, ch=0.03, R=Rn, fase=F8)
            k.disco("luz_motor", pa + nn * 0.38, 8, 0.92, 0.04, R=Rn, fase=F8)
            for j in range(4):
                b_ = a + math.pi / 4 + j * math.pi / 2
                e1 = unit(np.cross(nn, (0, 0, 1)) if abs(nn[2]) < 0.9 else np.cross(nn, (1, 0, 0)))
                e2 = np.cross(nn, e1)
                dd = e1 * math.cos(b_) + e2 * math.sin(b_)
                k.bloco(A, pa + nn * 0.45 + dd * 0.55, (0.36, 0.04, 0.05), R=base(dd, nn))
    # --- colunas facetadas nos vértices do convés
    for i in range(8):
        a = 2 * math.pi * i / 8 + F8
        _coluna(k, _dir(a) * 11.35, 7.0, 0.42, C, O, L, E)
    # --- escadaria frontal (-Z) com focinhos de ouro e balaustrada
    for s in range(1, 7):
        zf = -11.85 + 0.95 * (s - 1)
        k.bloco(C, (0, 0.2 * s, (zf - 4.8) * 0.5), (2.3, 0.2 * s, (-4.8 - zf) * 0.5), ch=0.04,
                ch_sel=(False, True, True))
        k.filete(O, (-2.3, 0.4 * s - 0.04, zf + 0.04), (2.3, 0.4 * s - 0.04, zf + 0.04), (0, 1, 0), 0.12, 0.09)
    for s in (-1, 1):
        x0, x1 = (2.32, 3.0) if s > 0 else (-3.0, -2.32)
        placa_zy(k, C, [(-12.3, 0.0), (-12.3, 1.35), (-11.75, 1.35), (-6.3, 3.75), (-4.8, 3.75), (-4.8, 0.0)], x0, x1,
                 ch=0.1)
        xm = (x0 + x1) * 0.5
        k.filete(O, (xm, 1.47, -11.75), (xm, 3.87, -6.3), (0, 1, 0), 0.82, 0.14)
        k.filete(L, (xm + s * 0.36, 1.0, -11.2), (xm + s * 0.36, 2.9, -6.85), (s, 0, 0), 0.12, 0.04)
        # pilar de entrada com agulha
        k.bloco(C, (xm, 0.95, -12.0), (0.5, 0.95, 0.5), ch=0.12)
        k.bloco(O, (xm, 1.95, -12.0), (0.56, 0.08, 0.56), ch=0.03)
        k.lamina(O, (xm, 2.0, -12.0), (xm, 4.6, -12.0), 0.42, 0.42, (1, 0, 1), ombro=0.2)
        gema_engaste(k, O, L, (xm, 1.15, -12.52), 0.16, (0, 0, -1), garras=4, n=6)
    # --- espigão invertido com costelas de ouro e anéis
    k.revolver(C, [(0.0, -21.0), (0.45, -19.6), (1.15, -16.6), (1.35, -16.4), (1.35, -16.0), (1.95, -13.6),
                   (2.12, -13.4), (2.12, -13.0), (2.85, -10.3), (3.35, -9.0), (0.0, -9.0)], 8, fase=F8,
               tags=["q", "b", "q", "b", "b", "q", "b", "b", "b", "b", "b"])
    for (y, r) in ((-16.2, 1.42), (-13.2, 2.2)):
        k.anel(O, (0, y, 0), 8, r, r - 0.4, 0.12, ch=0.04, fase=F8)
    for i in range(8):
        a = 2 * math.pi * i / 8 + F8
        d = _dir(a)
        k.lamina(O, d * 3.1 + np.array([0, -9.6, 0]), d * 0.55 + np.array([0, -19.3, 0]), 0.36, 0.3, _tang(a), ombro=0.1)
    gema_engaste(k, O, L, (0, -21.2, 0), 0.4, (0, -1, 0), garras=4, n=8)
    return PecaK("base", k, esc_ao=2.5)


def _cadeira(k, alto, larg, assento, aur_r, raios):
    """Trono: estrado, assento com painel entalhado, braços com garras,
    espaldar ogival em camadas (moldura, painel rebaixado de laca, nervuras,
    gema), pináculos facetados e auréola de raios atrás."""
    C, O, L, E, A, AC = "casco", "ouro", "luz", "escuro", "aco", "laca"
    W = larg + 0.1
    # estrado baixo
    k.bloco(C, (0, 0.06, 0.15), (larg + 1.1, 0.06, 2.55), ch=0.03)
    k.filete(O, (-larg - 1.1, 0.13, -2.38), (larg + 1.1, 0.13, -2.38), (0, 1, 0), 0.1, 0.04)
    # assento
    k.bloco(C, (0, (assento + 0.12) * 0.5, 0.25), (larg, (assento - 0.12) * 0.5, 1.2), ch=0.14)
    k.bloco(O, (0, assento + 0.06, 0.2), (larg + 0.04, 0.06, 1.24), ch=0.03)
    k.chapa(AC, (0, assento * 0.52, -0.95), (1, 0, 0), (0, 1, 0),
            [(-larg * 0.72, -assento * 0.3), (larg * 0.72, -assento * 0.3), (larg * 0.72, assento * 0.3),
             (-larg * 0.72, assento * 0.3)], 0.06)
    for s in (-1, 1):
        k.filete(O, (s * larg * 0.78, assento * 0.2, -1.0), (s * larg * 0.78, assento * 0.84, -1.0), (0, 0, -1), 0.1, 0.1)
    k.filete(O, (-larg * 0.78, assento * 0.84, -1.0), (larg * 0.78, assento * 0.84, -1.0), (0, 0, -1), 0.1, 0.1)
    k.filete(O, (-larg * 0.78, assento * 0.2, -1.0), (larg * 0.78, assento * 0.2, -1.0), (0, 0, -1), 0.1, 0.1)
    gema_engaste(k, O, L, (0, assento * 0.52, -1.06), 0.14, (0, 0, -1), garras=4, n=6)
    # braços
    for s in (-1, 1):
        x = s * (larg + 0.28)
        k.bloco(C, (x, (assento + 0.95) * 0.5 + 0.06, 0.25), (0.28, (assento + 0.95) * 0.5, 1.15), ch=0.1)
        k.bloco(O, (x, assento + 1.02, 0.12), (0.34, 0.08, 1.32), ch=0.04)
        k.lamina(O, (x, assento + 0.98, -1.15), (x, assento + 0.4, -1.95), 0.5, 0.3, (1, 0, 0), ombro=0.25)
        k.chapa(E, (x + s * 0.28, assento * 0.55, 0.25), (0, 0, s), (0, 1, 0),
                [(-0.85, -assento * 0.32), (0.85, -assento * 0.32), (0.85, assento * 0.32), (-0.85, assento * 0.32)],
                0.04)
        for j in range(3):
            z = -0.6 + j * 0.55
            k.filete(O, (x + s * 0.31, assento * 0.25, z), (x + s * 0.31, assento * 0.85, z), (s, 0, 0), 0.12, 0.07)
    # espaldar ogival: fundo de laca, moldura de ônix em relevo, filete de ouro
    esp = [(-W, assento + 0.12), (W, assento + 0.12), (W + 0.25, alto * 0.62), (W * 0.62, alto * 0.86), (0.0, alto),
           (-W * 0.62, alto * 0.86), (-W - 0.25, alto * 0.62)]
    k.extrusao(AC, esp, -2.3, -1.45, ch=0.06, R=rot(y=180))
    k.extrusao(O, [(x * 1.06, assento + 0.12 + (y - assento - 0.12) * 1.04) for (x, y) in esp], -2.15, -1.95, ch=0.05,
               R=rot(y=180))
    n = len(esp)
    for i in range(n):
        a, b_ = np.array(esp[i]), np.array(esp[(i + 1) % n])
        if i == 0:
            continue
        cen = np.array([0.0, alto * 0.62])
        d = unit(b_ - a)
        nrm = np.array([-d[1], d[0]])
        if nrm.dot((a + b_) * 0.5 - cen) > 0:
            nrm = -nrm
        a2 = a + nrm * 0.2
        b2 = b_ + nrm * 0.2
        k.viga(C, (a2[0], a2[1], 1.3), (b2[0], b2[1], 1.3), 0.32, 0.42, normal=(0, 0, -1), ch=0.1)
        a3 = a + nrm * 0.42
        b3 = b_ + nrm * 0.42
        k.filete(O, (a3[0], a3[1], 1.12), (b3[0], b3[1], 1.12), (0, 0, -1), 0.07, 0.06)
    # entalhe do painel: nervura central, raios da gema e costelas
    yc = alto * 0.62
    k.filete(O, (0, assento + 0.5, 1.4), (0, alto * 0.88, 1.4), (0, 0, -1), 0.16, 0.12)
    gema_engaste(k, O, L, (0, yc, 1.28), 0.36, (0, 0, -1), garras=6, n=8)
    for i in range(8):
        a = 2 * math.pi * i / 8 + F8
        d = np.array([math.cos(a), math.sin(a), 0])
        comp = 1.4 if i % 2 == 0 else 0.95
        k.lamina(O, np.array([0, yc, 1.38]) + d * 0.5, np.array([0, yc, 1.38]) + d * (0.5 + comp), 0.22, 0.1,
                 np.cross((0, 0, 1), d), ombro=0.2)
    for j in range(4):
        y = assento + 0.7 + j * (yc - 1.0 - assento - 0.7) / 3.0
        k.filete(C, (-W * 0.8, y, 1.42), (W * 0.8, y, 1.42), (0, 1, -0.4), 0.18, 0.1)
    # pináculos laterais
    for s in (-1, 1):
        p = np.array([s * (W + 0.55), 0.12, 1.75])
        h = alto * 0.78
        k.revolver(C, [(0.0, 0.0), (0.5, 0.0), (0.5, 0.5), (0.4, 0.62), (0.34, h * 0.7), (0.46, h * 0.74),
                       (0.46, h * 0.8), (0.3, h * 0.83), (0.0, h * 0.83)], 6, c=p, fase=math.pi / 6,
                   tags=["b", "b", "q", "b", "q", "b", "q", "b", "b"])
        k.anel(O, p + np.array([0, h * 0.77, 0]), 6, 0.5, 0.36, 0.05, fase=math.pi / 6)
        k.lamina(O, p + np.array([0, h * 0.83, 0]), p + np.array([0, h * 1.18, 0]), 0.42, 0.42, (1, 0, 1), ombro=0.12)
        for j in range(3):
            y = h * (0.88 + j * 0.08)
            for t in (-1, 1):
                d = np.array([t * 0.7, 0.7, 0])
                k.lamina(O, p + np.array([0, y, 0]), p + np.array([0, y, 0]) + unit(d) * 0.4, 0.14, 0.07, (0, 0, 1))
        k.filete(L, p + np.array([s * 0.0, 1.0, -0.38]), p + np.array([0, h * 0.62, -0.31]), (0, 0, -1), 0.08, 0.04)
    # auréola de raios atrás do espaldar
    c0 = np.array([0, alto * 0.66, 2.55])
    k.anel(O, c0, 16, aur_r, aur_r * 0.86, 0.14, ch=0.05, R=EIXO_Z, fase=math.pi / 16)
    k.anel(E, c0 + np.array([0, 0, 0.12]), 16, aur_r * 0.88, aur_r * 0.5, 0.08, R=EIXO_Z, fase=math.pi / 16)
    k.anel(C, c0 + np.array([0, 0, -0.1]), 16, aur_r * 0.7, aur_r * 0.62, 0.1, ch=0.03, R=EIXO_Z, fase=math.pi / 16)
    for i in range(raios):
        a = 2 * math.pi * i / raios
        d = np.array([math.cos(a), math.sin(a), 0])
        comp = aur_r * (1.6 if i % 2 == 0 else 1.32)
        k.lamina(O, c0 + d * aur_r * 0.92, c0 + d * comp, 0.34 if i % 2 == 0 else 0.24, 0.12, np.cross((0, 0, 1), d),
                 ombro=0.2)
        if i % 2 == 0:
            k.gema(L, c0 + d * aur_r * 0.93 + np.array([0, 0, -0.16]), 0.12, 0.14, eixo=(0, 0, -1), n=6)


def trono_cadeira_c():
    k = Kit()
    _cadeira(k, 13.5, 1.6, 2.2, 4.6, 16)
    return PecaK("cadeira_c", k, origem=TRONO_C, esc_ao=1.2)


def trono_cadeira_l():
    k = Kit()
    _cadeira(k, 9.2, 1.3, 1.9, 3.0, 12)
    return PecaK("cadeira_l", k, isolada=True, esc_ao=1.0)


def trono_coroa():
    """A Coroa Suprema (núcleo do chefe): aro escalonado de ouro, doze pontas
    com folhas, gemas engastadas no aro e o cristal-núcleo lapidado."""
    k = Kit()
    C, O, L, N = "casco", "ouro", "luz", "nucleo"
    k.revolver(O, [(1.72, -0.48), (2.0, -0.48), (2.1, -0.38), (2.1, -0.2), (1.98, -0.12), (1.98, 0.12), (2.12, 0.2),
                   (2.12, 0.4), (2.0, 0.5), (1.72, 0.5)], 12, fase=math.pi / 12, ao_convexo=False,
               tags=["b", "q", "b", "q", "b", "q", "b", "q", "b", "b"])
    k.anel(C, (0, -0.58, 0), 12, 1.98, 1.66, 0.1, ch=0.03, fase=math.pi / 12)
    k.anel(C, (0, 0.0, 0), 12, 1.8, 1.55, 0.36, fase=math.pi / 12)
    for i in range(12):
        a = 2 * math.pi * i / 12
        d = _dir(a)
        t = _tang(a)
        alto = 2.5 if i % 2 == 0 else 1.55
        base_p = d * 1.95 + np.array([0, 0.45, 0])
        topo = d * 2.3 + np.array([0, alto, 0])
        k.lamina(O, base_p, topo, 0.42, 0.14, t, ombro=0.18)
        if i % 2 == 0:
            for s in (-1, 1):
                k.lamina(O, base_p + np.array([0, 0.3, 0]) + t * s * 0.1,
                         base_p + np.array([0, 1.2, 0]) + t * s * 0.55 + d * 0.15, 0.2, 0.09, d)
            k.gema(L, topo + np.array([0, 0.12, 0]) - d * 0.03, 0.13, 0.16, eixo=(0, 1, 0), n=6)
        a2 = a + math.pi / 12
        gema_engaste(k, O, L, _dir(a2) * 2.14, 0.15, _dir(a2), garras=4, n=6)
    # cristal-núcleo (bipirâmide lapidada) e quatro satélites
    pts = [(0, 2.25, 0), (0, -0.95, 0)]
    for i in range(8):
        a = 2 * math.pi * i / 8
        pts.append((math.cos(a) * 0.82, 0.55, math.sin(a) * 0.82))
        pts.append((math.cos(a + F8) * 0.62, 1.3, math.sin(a + F8) * 0.62))
        pts.append((math.cos(a + F8) * 0.55, -0.15, math.sin(a + F8) * 0.55))
    k.casca(N, pts, sombra=False)
    for i in range(4):
        a = 2 * math.pi * i / 4 + math.pi / 4
        d = _dir(a)
        c_ = d * 1.15 + np.array([0, 0.35, 0])
        sp = [c_ + np.array([0, 0.75, 0]) + d * 0.2, c_ - np.array([0, 0.35, 0])]
        for j in range(5):
            b_ = 2 * math.pi * j / 5
            sp.append(c_ + (d * math.cos(b_) + np.array([0, 0, 0]) + _tang(a) * math.sin(b_)) * 0.2)
        k.casca(N, sp, sombra=False)
    return PecaK("coroa", k, origem=TRONO_COROA, esc_ao=0.8)


def trono_gaiola():
    """Gaiola facetada da Coroa (escudo): antiprismas empilhados, arestas
    acesas pelo shader (coordenadas baricêntricas)."""
    from scipy.spatial import ConvexHull
    k = Kit()
    pts = [(0, 4.0, 0), (0, -3.1, 0)]
    for (y, r, ff) in ((2.6, 2.1, 0.0), (1.3, 3.25, 0.5), (-0.1, 3.45, 0.0), (-1.4, 2.9, 0.5), (-2.4, 1.7, 0.0)):
        for i in range(8):
            a = 2 * math.pi * (i + ff) / 8
            pts.append((math.cos(a) * r, y, math.sin(a) * r))
    P = np.array(pts, float)
    h = ConvexHull(P)
    T = []
    cen = P.mean(0)
    for f in h.simplices:
        a, b_, c_ = P[f[0]], P[f[1]], P[f[2]]
        if np.cross(b_ - a, c_ - a).dot(a - cen) < 0:
            f = f[::-1]
        T.append(tuple(f))
    k._bloco("campo", P, T, list(range(len(T))), ["b"] * len(T), bary=True)
    return PecaK("gaiola", k, origem=(TRONO_COROA[0], TRONO_COROA[1] + 0.6, TRONO_COROA[2]), isolada=True)


def trono_figura():
    """Imperador sentado (o busto do personagem entra no lugar da cabeça):
    couraça em placas, manto de placas sobrepostas caindo pelos lados até o
    chão, gola alta de lâminas, ombreiras em camadas, braços nos braços do
    trono com manoplas, cinto com gema e tabardo de placas entre os joelhos."""
    k = Kit()
    M, O, P, C, L = "manto", "ouro", "pele", "casco", "luz"
    # quadril e coxas
    k.bloco(C, (0, 0.24, 0.05), (0.6, 0.24, 0.5), ch=0.12)
    for s in (-1, 1):
        k.viga(C, (s * 0.32, 0.26, 0.15), (s * 0.36, 0.24, -1.3), 0.5, 0.44, ch=0.12)
        k.bloco(O, (s * 0.36, 0.3, -1.33), (0.22, 0.22, 0.12), ch=0.07, cortes=[(unit((0, 0.3, -1)), (0, 0, -0.08))])
        k.viga(C, (s * 0.36, 0.2, -1.35), (s * 0.37, -1.72, -1.5), 0.38, 0.4, normal=(0, 0, -1), ch=0.1)
        k.chapa(M, (s * 0.37, -0.75, -1.64), (1, 0, 0), (0, 1, 0.08),
                [(-0.2, -0.85), (0.2, -0.85), (0.24, 0.7), (0.0, 0.85), (-0.24, 0.7)], 0.07, ch=0.03)
        k.bloco(O, (s * 0.37, -1.82, -1.75), (0.19, 0.09, 0.34), ch=0.05,
                cortes=[(unit((0, 0.6, -1)), (0, 0.0, -0.22))])
    # tronco: couraça em placas
    k.loft(C, [np.array([(x * 0.55, 0.45, z * 0.4) for (x, z) in _oct2()]),
               np.array([(x * 0.7, 1.4, z * 0.44) for (x, z) in _oct2()]),
               np.array([(x * 0.74, 2.05, z * 0.44) for (x, z) in _oct2()]),
               np.array([(x * 0.62, 2.5, z * 0.36) for (x, z) in _oct2()])])
    for j, (y0, y1, w) in enumerate(((0.5, 0.92, 0.5), (0.95, 1.38, 0.6), (1.42, 2.25, 0.66))):
        k.chapa(M if j < 2 else O, (0, (y0 + y1) * 0.5, -0.43), (1, 0, 0), (0, 1, -0.05),
                [(-w, -(y1 - y0) * 0.5), (w, -(y1 - y0) * 0.5), (w * 1.05, (y1 - y0) * 0.5), (-w * 1.05, (y1 - y0) * 0.5)],
                0.08, ch=0.04)
    k.bloco(O, (0, 0.5, -0.3), (0.62, 0.08, 0.32), ch=0.03)
    gema_engaste(k, O, L, (0, 0.5, -0.66), 0.11, (0, 0, -1), garras=4, n=6)
    # tabardo entre os joelhos
    for j in range(3):
        y = 0.42 - j * 0.55
        k.chapa(M, (0, y, -0.55 - j * 0.42), (1, 0, 0), (0, 1, -0.35 + j * 0.25),
                [(-0.26, -0.5), (0.26, -0.5), (0.3, 0.12), (0.0, 0.3), (-0.3, 0.12)], 0.06, ch=0.03)
        k.filete(O, (-0.24, y - 0.42, -0.62 - j * 0.42), (0.24, y - 0.42, -0.62 - j * 0.42), (0, 0.3, -1), 0.06, 0.04)
    # ombreiras em camadas e braços
    for s in (-1, 1):
        for j in range(3):
            k.bloco(O if j == 0 else M, (s * (0.82 + j * 0.1), 2.42 - j * 0.2, 0.02), (0.36 - j * 0.03, 0.07, 0.42 - j * 0.03),
                    ch=0.04, R=rot(z=-s * (22 + j * 14)))
        k.viga(M, (s * 0.88, 2.2, 0.02), (s * 1.38, 1.2, -0.08), 0.36, 0.36, ch=0.1)
        k.viga(C, (s * 1.4, 1.12, -0.05), (s * 1.45, 1.02, -1.22), 0.32, 0.3, ch=0.08)
        k.bloco(O, (s * 1.43, 1.12, -0.75), (0.2, 0.18, 0.4), ch=0.06, cortes=[(unit((0, 1, -0.3)), (0, 0.12, 0))])
        k.bloco(P, (s * 1.46, 1.0, -1.42), (0.14, 0.1, 0.2), ch=0.05)
        k.bloco(O, (s * 1.46, 1.06, -1.2), (0.18, 0.13, 0.08), ch=0.03)
    # manto de placas: fileiras sobrepostas pelos lados e atrás, até o chão
    fileiras = 6
    for j in range(fileiras):
        y = 2.35 - j * 0.74
        raio = 0.72 + j * 0.12
        n = 9
        for i in range(n):
            ang = math.radians(-150 + 300 * i / (n - 1))   # 0 = atrás (+Z), ±150 = lados, frente aberta
            if abs(ang) > math.radians(105) and j < 2:
                continue
            d = np.array([math.sin(ang), 0, math.cos(ang)])
            if d[2] > 0:
                d = d * np.array([1.0, 1.0, 0.75])
            t = np.array([d[2], 0, -d[0]])
            cpos = d * raio * np.array([1.35, 1, 1]) + np.array([0, y, 0.05])
            larg_p = 0.5 + j * 0.04
            k.chapa(M, cpos, t, unit(np.array([0, 1.0, 0]) - unit(d) * 0.28), [(-larg_p, -0.55), (larg_p, -0.55),
                    (larg_p * 1.05, 0.38), (-larg_p * 1.05, 0.38)], 0.07, ch=0.025)
            if j == fileiras - 1:
                k.filete(O, cpos - t * larg_p + np.array([0, -0.5, 0]) + d * 0.18, cpos + t * larg_p + np.array([0, -0.5, 0]) + d * 0.18,
                         unit(d), 0.07, 0.05)
    # gola alta de lâminas atrás da cabeça
    for i in range(-3, 4):
        a = math.radians(i * 20)
        d = np.array([math.sin(a), math.cos(a) * 0.95, 0.25])
        p0 = np.array([math.sin(a) * 0.55, 2.45, 0.42])
        comp = 1.55 - abs(i) * 0.22
        k.lamina(O, p0, p0 + unit(d) * comp, 0.3, 0.07, (math.cos(a), -math.sin(a), 0), ombro=0.25)
    k.bloco(O, (0, 2.48, 0.32), (0.66, 0.1, 0.2), ch=0.04)
    return PecaK("figura", k, isolada=True, esc_ao=0.5)


def _oct2():
    return [(math.cos(2 * math.pi * i / 8 + F8), math.sin(2 * math.pi * i / 8 + F8)) for i in range(8)]


def trono_cabeca():
    """Cabeça estatuária de reserva (sem busto): rosto facetado, meia-máscara
    de ouro com fenda acesa e diadema de pontas."""
    k = Kit()
    P, O, L = "pele", "ouro", "luz"
    k.bloco(P, (0, 0.42, 0.0), (0.24, 0.31, 0.27), ch=0.09,
            cortes=[(unit((1, -0.7, 0)), (0.24, -0.05, 0)), (unit((-1, -0.7, 0)), (-0.24, -0.05, 0)),
                    (unit((0, -0.5, -1)), (0, -0.12, -0.27))])
    k.lamina(P, (0, 0.47, -0.25), (0, 0.32, -0.34), 0.07, 0.05, (1, 0, 0))
    k.bloco(O, (0, 0.53, -0.22), (0.27, 0.085, 0.09), ch=0.03,
            cortes=[(unit((1, 0, -1)), (0.17, 0, -0.05)), (unit((-1, 0, -1)), (-0.17, 0, -0.05))])
    k.bloco(L, (0, 0.53, -0.31), (0.16, 0.014, 0.02))
    k.anel(O, (0, 0.74, 0.0), 8, 0.28, 0.2, 0.06, ch=0.015, fase=F8)
    for i in range(8):
        a = 2 * math.pi * i / 8 - math.pi / 2
        d = _dir(a)
        alto = 0.55 if i == 0 else (0.35 if i % 2 == 0 else 0.24)
        k.lamina(O, d * 0.26 + np.array([0, 0.76, 0]), d * 0.3 + np.array([0, 0.76 + alto, 0]), 0.09, 0.04, _tang(a))
    k.prisma(P, [(math.cos(a) * 0.15, math.sin(a) * 0.15) for a in np.linspace(0, 2 * math.pi, 8, endpoint=False)],
             -0.15, 0.15, ch=0.03)
    return PecaK("cabeca", k, isolada=True, esc_ao=0.3)


# =============================================================================
#  CIDADELA DE ZÊNITE — peças de cenário para MultiMesh (escala ~1:4 a 1:26
#  no jogo, por isso os detalhes têm 0,04 a 0,15 de espessura no modelo).
#  Fachadas geométricas: montantes (aletas), faixas de peitoril, vidro
#  escuro rebaixado, janelas acesas esparsas, contrafortes nos cantos,
#  recuos com cornija de ouro, pináculos e agulhas.
# =============================================================================
UP = np.array([0, 1.0, 0])


def _planta(w, c, d=None):
    """Quadrado (meia-largura w, ou w x d) com os cantos cortados c, no plano (x, z)."""
    d = w if d is None else d
    return [(w, -d + c), (w, d - c), (w - c, d), (-w + c, d), (-w, d - c), (-w, -d + c), (-w + c, -d), (w - c, -d)]


def _R_face(n):
    n = unit(n)
    return np.stack([np.cross(UP, n), UP, n], axis=1)


def _fachada_plana(k, rng, o, n, meia_l, y0, y1, colunas, andares, prof=0.07, aceso=0.11, C="casco", E="escuro",
                   J="janela", faixa_ouro=False):
    """Uma face: vidro escuro em faixas, montantes salientes, peitoris e
    janelas acesas esparsas. o = centro da base da face; n = normal."""
    o = np.asarray(o, float)
    R = _R_face(n)
    n = R[:, 2]
    x = R[:, 0]
    h = y1 - y0
    cw = 2 * meia_l / colunas
    ah = h / andares
    for i in range(colunas):
        xc = -meia_l + cw * (i + 0.5)
        k.bloco(E, o + x * xc + UP * (y0 + h * 0.5) + n * 0.012, (cw * 0.47, h * 0.5 - 0.01, 0.014), R=R, sombra=False)
        for j in range(andares):
            if rng.random() < aceso:
                k.bloco(J, o + x * xc + UP * (y0 + ah * (j + 0.55)) + n * 0.02, (cw * 0.36, ah * 0.3, 0.012), R=R,
                        sombra=False)
    for i in range(colunas + 1):
        xc = -meia_l + cw * i
        k.bloco(C, o + x * xc + UP * (y0 + h * 0.5) + n * prof * 0.5, (0.028, h * 0.5, prof * 0.5), R=R)
    for j in range(andares + 1):
        y = y0 + ah * j
        k.bloco("ouro" if (faixa_ouro and j in (0, andares)) else C, o + UP * y + n * prof * 0.35,
                (meia_l + 0.02, 0.035, prof * 0.35), R=R)


def _secao(k, rng, w, c, y0, y1, colunas, andares, aceso=0.11, cornija=True, contraforte=True, d=None,
           faixa_ouro=False):
    """Seção de torre: núcleo de planta octogonal, fachadas nas quatro faces,
    contrafortes nos cantos e cornija com friso de ouro."""
    C, O, E, A = "casco", "ouro", "escuro", "aco"
    d = w if d is None else d
    k.prisma(C, _planta(w, c, d), y0, y1, ch=0.0)
    for f in range(4):
        ang = f * math.pi / 2
        n = np.array([math.cos(ang), 0, math.sin(ang)])
        meio = (w if f % 2 == 0 else d)
        lado = (d if f % 2 == 0 else w)
        _fachada_plana(k, rng, n * meio, n, lado - c - 0.04, y0 + 0.08, y1 - 0.1, colunas, andares, aceso=aceso,
                       faixa_ouro=faixa_ouro)
    if contraforte:
        for f in range(4):
            sx = 1 if f in (0, 3) else -1
            sz = 1 if f in (0, 1) else -1
            dg = unit(np.array([sx, 0, sz]))
            pc = np.array([sx * (w - c * 0.5), 0, sz * (d - c * 0.5)])
            R = _R_face(dg)
            hh = (y1 - y0)
            k.bloco(C, pc + UP * (y0 + hh * 0.5) + dg * 0.06, (c * 0.42, hh * 0.5, c * 0.45), ch=0.03, R=R,
                    cortes=[(unit((0, 1, 0.8)), (0, hh * 0.5 - c * 0.3, 0))])
            k.bloco(O, pc + UP * (y0 + hh * 0.5) + dg * (0.06 + c * 0.45), (0.025, hh * 0.47, 0.02), R=R, sombra=False)
    if cornija:
        k.prisma(C, _planta(w + 0.09, c + 0.04, d + 0.09), y1, y1 + 0.13, ch=0.035)
        k.prisma(O, _planta(w + 0.11, c + 0.05, d + 0.11), y1 + 0.02, y1 + 0.07, ch=0.0)


def _pinaculo(k, p, alto, r, C="casco", O="ouro", L="luz"):
    p = np.asarray(p, float)
    k.revolver(C, [(0.0, 0.0), (r, 0.0), (r, alto * 0.55), (r * 1.25, alto * 0.6), (r * 1.25, alto * 0.66),
                   (r * 0.8, alto * 0.7), (0.0, alto * 0.7)], 4, c=p, fase=math.pi / 4,
               tags=["b", "b", "b", "b", "q", "b", "b"], sombra=False)
    k.lamina(O, p + UP * alto * 0.7, p + UP * alto, r * 1.4, r * 1.4, (1, 0, 1), ombro=0.1)


def _agulha(k, p, alto, r, C="casco", O="ouro", L="luz"):
    """Agulha central em degraus com anéis de luz."""
    p = np.asarray(p, float)
    k.revolver(C, [(0.0, 0.0), (r, 0.0), (r, alto * 0.18), (r * 0.78, alto * 0.22), (r * 0.78, alto * 0.42),
                   (r * 0.55, alto * 0.46), (r * 0.55, alto * 0.62), (r * 0.36, alto * 0.65), (0.0, alto * 0.65)], 8,
               c=p, fase=F8, tags=["b", "b", "q", "b", "q", "b", "q", "b", "b"])
    for t in (0.2, 0.44, 0.635):
        k.anel(L, p + UP * alto * t, 8, r * (1.0 - t * 0.75) + 0.02, r * 0.3, 0.025, fase=F8, sombra=False)
    k.lamina(O, p + UP * alto * 0.65, p + UP * alto, r * 0.6, r * 0.6, (1, 0, 1), ombro=0.08)


def cid_torre_a():
    """Torre escalonada: três recuos, contrafortes, coroa de pináculos e agulha."""
    k = Kit()
    rng = np.random.default_rng(11)
    k.prisma("casco", _planta(1.78, 0.4), 0.0, 0.45, ch=0.06)
    k.prisma("ouro", _planta(1.8, 0.41), 0.4, 0.46)
    _secao(k, rng, 1.6, 0.36, 0.46, 6.2, 5, 14, faixa_ouro=True)
    _secao(k, rng, 1.28, 0.3, 6.35, 10.9, 4, 11)
    _secao(k, rng, 0.96, 0.24, 11.05, 13.7, 3, 6, aceso=0.3)
    for (sx, sz) in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        _pinaculo(k, (sx * 1.18, 6.35, sz * 1.18), 1.6, 0.13)
        _pinaculo(k, (sx * 0.86, 11.05, sz * 0.86), 1.3, 0.11)
    k.prisma("casco", _planta(0.62, 0.16), 13.83, 14.3, ch=0.05)
    _agulha(k, (0, 14.3, 0), 3.2, 0.42)
    return PecaK("torre_a", k, isolada=True, esc_ao=1.2)


def cid_torre_b():
    """Torre-coroa: base larga, fuste com nervuras de ouro, anel de luz e
    coroa de lâminas em volta da agulha (é a torre central da Cidadela)."""
    k = Kit()
    rng = np.random.default_rng(23)
    C, O, L = "casco", "ouro", "luz"
    k.prisma(C, _planta(2.42, 0.6), 0.0, 0.6, ch=0.08)
    k.prisma(O, _planta(2.44, 0.61), 0.52, 0.6)
    _secao(k, rng, 2.25, 0.55, 0.6, 5.4, 6, 11, faixa_ouro=True)
    _secao(k, rng, 1.8, 0.45, 5.55, 11.6, 5, 14)
    _secao(k, rng, 1.42, 0.38, 11.75, 14.6, 4, 6, aceso=0.3)
    # anel de luz e coroa de lâminas
    k.anel(C, (0, 14.95, 0), 8, 1.7, 1.1, 0.22, ch=0.05, fase=F8)
    k.anel(L, (0, 14.95, 0), 8, 1.73, 1.5, 0.06, fase=F8, sombra=False)
    for i in range(16):
        a = 2 * math.pi * i / 16
        d = _dir(a)
        alto = 2.6 if i % 2 == 0 else 1.6
        k.lamina(O, d * 1.55 + UP * 15.1, d * 1.95 + UP * (15.1 + alto), 0.3, 0.1, _tang(a), ombro=0.15)
    _agulha(k, (0, 14.85, 0), 3.4, 0.7)
    # nervuras verticais de ouro nos cantos do fuste
    for (sx, sz) in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        dg = unit(np.array([sx, 0, sz]))
        p = np.array([sx * (1.8 - 0.22), 0, sz * (1.8 - 0.22)]) + dg * 0.36
        k.filete(O, p + UP * 5.6, p + UP * 11.5, dg, 0.08, 0.06)
    return PecaK("torre_b", k, isolada=True, esc_ao=1.4)


def cid_torre_c():
    """Torres gêmeas em lâmina ligadas por passarelas, com aletas e antenas."""
    k = Kit()
    rng = np.random.default_rng(37)
    C, O, L, A = "casco", "ouro", "luz", "aco"
    for s in (-1, 1):
        k.entrar((s * 0.98, 0, 0))
        k.prisma(C, _planta(0.72, 0.18, 1.45), 0.0, 0.4, ch=0.05)
        _secao(k, rng, 0.62, 0.16, 0.4, 13.5 if s < 0 else 11.2, 2, 22 if s < 0 else 18, d=1.3, contraforte=False)
        top = 13.5 if s < 0 else 11.2
        k.prisma(C, _planta(0.5, 0.12, 1.1), top + 0.13, top + 0.7, ch=0.04)
        k.haste(A, (0, top + 0.7, 0.5), (0, top + 2.6, 0.5), 0.05, 6)
        k.haste(A, (0, top + 0.7, -0.5), (0, top + 1.8, -0.5), 0.05, 6)
        k.lamina(O, (0, top + 0.7, 0), (0, top + 1.9, 0), 0.4, 0.3, (1, 0, 0), ombro=0.1)
        k.sair()
    for y in (3.2, 7.0, 10.4):
        k.bloco(C, (0, y, 0), (0.42, 0.28, 0.55), ch=0.05)
        k.bloco("escuro", (0, y, 0), (0.43, 0.12, 0.5), sombra=False)
        k.bloco("janela", (0, y, -0.56), (0.3, 0.06, 0.01), sombra=False)
        k.bloco("janela", (0, y, 0.56), (0.3, 0.06, 0.01), sombra=False)
    return PecaK("torre_c", k, isolada=True, esc_ao=1.2)


def cid_torre_d():
    """Zigurate-palácio: quatro terraços com parapeito, colunatas e santuário."""
    k = Kit()
    rng = np.random.default_rng(41)
    C, O, L = "casco", "ouro", "luz"
    alt = 0.0
    for j, (w, h) in enumerate(((2.3, 1.6), (1.85, 1.5), (1.4, 1.4), (0.98, 1.3))):
        _secao(k, rng, w, 0.3, alt, alt + h, 6 - j, 3, aceso=0.22, contraforte=(j % 2 == 0))
        alt += h + 0.13
        # parapeito do terraço
        for f in range(4):
            ang = f * math.pi / 2
            n = np.array([math.cos(ang), 0, math.sin(ang)])
            R = _R_face(n)
            k.bloco(C, n * (w - 0.05) + UP * (alt + 0.1), (w - 0.3, 0.1, 0.05), R=R, ch=0.02)
    # santuário com colunata e cúpula facetada
    k.prisma(C, _planta(0.75, 0.2), alt, alt + 0.15, ch=0.04)
    for i in range(8):
        a = 2 * math.pi * i / 8 + F8
        k.revolver(C, [(0.0, 0.0), (0.07, 0.0), (0.07, 0.9), (0.1, 0.95), (0.0, 0.95)], 6, c=_dir(a) * 0.58 + UP * (alt + 0.15),
                   sombra=False)
    k.revolver(O, [(0.0, 0.0), (0.75, 0.0), (0.72, 0.1), (0.55, 0.45), (0.3, 0.7), (0.0, 0.8)], 8,
               c=UP * (alt + 1.1), fase=F8)
    k.disco(L, UP * (alt + 0.6), 8, 0.4, 0.4, fase=F8, sombra=False)
    _agulha(k, UP * (alt + 1.88), 1.6, 0.16)
    return PecaK("torre_d", k, isolada=True, esc_ao=1.0)


def cid_torre_e():
    """Agulha em feixe: um prisma alto e três satélites mais baixos."""
    k = Kit()
    rng = np.random.default_rng(53)
    _secao(k, rng, 0.82, 0.22, 0.0, 15.6, 3, 30, aceso=0.14)
    k.prisma("casco", _planta(0.62, 0.17), 15.73, 16.3, ch=0.05)
    _agulha(k, (0, 16.3, 0), 2.6, 0.36)
    for i in range(3):
        a = 2 * math.pi * i / 3 + 0.4
        c_ = _dir(a) * 1.25
        k.entrar(c_)
        h = (7.0, 9.6, 5.4)[i]
        _secao(k, rng, 0.52, 0.14, 0.0, h, 2, int(h * 1.8), aceso=0.15)
        _pinaculo(k, (0, h + 0.13, 0), 1.3, 0.14)
        k.sair()
    return PecaK("torre_e", k, isolada=True, esc_ao=1.0)


def _longe(k, rng, andares, w0, h_tot, agulha=True):
    """Silhueta de horizonte (poucos triângulos): núcleos escalonados,
    contrafortes simples, faixas de janelas acesas e agulha."""
    C, O, L, J = "casco", "ouro", "luz", "janela"
    y = 0.0
    w = w0
    for j in range(andares):
        h = h_tot / andares * (1.25 - j * 0.18)
        k.prisma(C, _planta(w, w * 0.24), y, y + h)
        k.prisma(O, _planta(w + 0.05, w * 0.25), y + h - 0.06, y + h)
        for f in range(4):
            ang = f * math.pi / 2
            n = np.array([math.cos(ang), 0, math.sin(ang)])
            R = _R_face(n)
            for i in range(int(h * 1.2)):
                if rng.random() < 0.45:
                    k.bloco(J, n * (w + 0.01) + UP * (y + 0.5 + i * 0.8), (w * 0.55, 0.06, 0.01), R=R, sombra=False)
        y += h
        w *= 0.78
    if agulha:
        k.revolver(C, [(0.0, 0.0), (w * 0.8, 0.0), (0.0, h_tot * 0.22)], 4, c=UP * y, fase=math.pi / 4, sombra=False)
        k.anel(L, UP * (y + 0.3), 4, w * 0.78, w * 0.5, 0.05, fase=math.pi / 4, sombra=False)


def cid_longe_a():
    k = Kit()
    _longe(k, np.random.default_rng(5), 3, 1.6, 14.0)
    return PecaK("longe_a", k, isolada=True)


def cid_longe_b():
    k = Kit()
    rng = np.random.default_rng(6)
    _longe(k, rng, 3, 2.25, 15.0, agulha=False)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = _dir(a)
        k.lamina("ouro", d * 1.0 + UP * 15.0, d * 1.25 + UP * 17.2, 0.3, 0.1, _tang(a), sombra=False)
    k.revolver("casco", [(0.0, 0.0), (0.5, 0.0), (0.0, 3.2)], 4, c=UP * 15.0, fase=math.pi / 4, sombra=False)
    return PecaK("longe_b", k, isolada=True)


def cid_obelisco():
    """Obelisco da avenida: pedestal em degraus, fuste chanfrado com fendas
    rubi, anéis de ouro e piramídion de ouro."""
    k = Kit()
    C, O, L, E = "casco", "ouro", "luz", "escuro"
    k.prisma(C, _planta(1.0, 0.22), 0.0, 0.4, ch=0.06)
    k.prisma(C, _planta(0.82, 0.18), 0.4, 0.75, ch=0.05)
    k.prisma(O, _planta(0.84, 0.19), 0.7, 0.78)
    k.prisma(C, _planta(0.66, 0.14), 0.78, 1.05, ch=0.04)
    # fuste afinando: loft de quadrados chanfrados
    an = []
    for (y, w) in ((1.05, 0.5), (7.9, 0.36)):
        an.append(np.array([(x, y, z) for (x, z) in _planta(w, w * 0.22)]))
    k.loft(C, an)
    for f in range(4):
        ang = f * math.pi / 2
        n = np.array([math.cos(ang), 0, math.sin(ang)])
        R = _R_face(n)
        for (y0, y1) in ((1.4, 4.1), (4.6, 7.2)):
            wy0 = 0.5 - (y0 - 1.05) / 6.85 * 0.14
            wy1 = 0.5 - (y1 - 1.05) / 6.85 * 0.14
            k.filete(L, n * (wy0 + 0.005) + UP * y0, n * (wy1 + 0.005) + UP * y1, n, 0.06, 0.02)
            for s in (-1, 1):
                xx = np.cross(UP, n)
                k.filete(C, n * wy0 + xx * s * 0.1 + UP * y0, n * wy1 + xx * s * 0.08 + UP * y1, n, 0.05, 0.06)
    for y, w in ((4.35, 0.43), (7.6, 0.38)):
        k.prisma(O, _planta(w + 0.05, w * 0.24), y - 0.08, y + 0.08, ch=0.03)
    k.prisma(O, _planta(0.4, 0.09), 7.9, 8.05, ch=0.02)
    k.revolver(O, [(0.0, 0.0), (0.36, 0.0), (0.0, 1.25)], 4, c=UP * 8.05, fase=math.pi / 4)
    gema_engaste(k, O, L, (0, 3.0, -0.52), 0.1, (0, 0, -1), garras=4, n=6)
    return PecaK("obelisco", k, isolada=True, esc_ao=0.8)


def cid_bloco():
    """Bloco-palácio: embasamento, pilastras, fachadas, cornija, parapeito
    com pináculos e casa de máquinas no telhado."""
    k = Kit()
    rng = np.random.default_rng(71)
    C, O, L, A = "casco", "ouro", "luz", "aco"
    k.prisma(C, _planta(3.42, 0.5), 0.0, 0.5, ch=0.08)
    k.prisma(O, _planta(3.44, 0.51), 0.44, 0.5)
    _secao(k, rng, 3.25, 0.5, 0.5, 4.8, 8, 6, faixa_ouro=True)
    for (sx, sz) in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        _pinaculo(k, (sx * 2.85, 4.93, sz * 2.85), 1.1, 0.16)
    k.prisma(C, _planta(1.6, 0.3, 1.2), 4.93, 5.5, ch=0.06)
    for i in range(3):
        k.grelha((0.9 - i * 0.9, 5.22, -1.21), (1, 0, 0), (0, 1, 0), 0.6, 0.4, 4, 0.06, moldura=C, fundo="escuro",
                 aleta=A)
    k.disco(A, (1.0, 5.62, 0.5), 8, 0.4, 0.12, ch=0.03, fase=F8)
    gema_engaste(k, O, L, (0, 3.0, -3.32), 0.2, (0, 0, -1), garras=4, n=6)
    return PecaK("bloco", k, isolada=True, esc_ao=1.0)


def cid_ponte():
    """Ponte alta: tabuleiro em caixão, arco segmentado por baixo, montantes,
    parapeitos com postes, medalhão de ouro e luzes de borda."""
    k = Kit()
    C, O, L, A, E = "casco", "ouro", "luz", "aco", "escuro"
    k.bloco(C, (0, 0.0, 0), (12.8, 0.42, 1.9), ch=0.1)
    k.bloco(E, (0, -0.48, 0), (12.6, 0.08, 1.6), sombra=False)
    for s in (-1, 1):
        k.bloco(C, (0, 0.72, s * 1.78), (12.6, 0.3, 0.12), ch=0.04)
        k.filete(O, (-12.6, 1.05, s * 1.78), (12.6, 1.05, s * 1.78), (0, 1, 0), 0.28, 0.05)
        for i in range(13):
            x = -12.0 + i * 2.0
            k.bloco(C, (x, 1.2, s * 1.78), (0.14, 0.2, 0.16), ch=0.03)
            if i % 2 == 0:
                k.bloco(L, (x, 0.0, s * 1.92), (0.25, 0.05, 0.01), sombra=False)
    # arco por baixo (segmentos) e montantes
    seg = 12
    pts = []
    for i in range(seg + 1):
        t = i / seg
        x = -12.2 + 24.4 * t
        y = -0.5 - 2.0 * math.sin(math.pi * t)
        pts.append((x, y))
    for s in (-1, 1):
        for i in range(seg):
            a, b_ = pts[i], pts[i + 1]
            k.viga(C, (a[0], a[1], s * 1.2), (b_[0], b_[1], s * 1.2), 0.42, 0.45, normal=(0, 0, 1), ch=0.08)
        for i in range(1, seg):
            x, y = pts[i]
            if abs(y + 0.5) > 0.3:
                k.bloco(A, (x, (y - 0.5) * 0.5, s * 1.2), (0.09, abs(y + 0.5) * 0.5, 0.14))
    k.anel(O, (0, 0.0, -1.95), 8, 1.1, 0.75, 0.1, ch=0.03, R=EIXO_Z, fase=F8)
    gema_engaste(k, O, L, (0, 0.0, -2.0), 0.4, (0, 0, -1), garras=6, n=8)
    k.anel(O, (0, 0.0, 1.95), 8, 1.1, 0.75, 0.1, ch=0.03, R=EIXO_Z, fase=F8)
    return PecaK("ponte", k, isolada=True, esc_ao=1.0)


def cid_muralha():
    """Muralha da avenida: contrafortes em degraus, seteiras rubi, galeria
    de arcos, ameias e torreões nas pontas."""
    k = Kit()
    rng = np.random.default_rng(83)
    C, O, L, E, A = "casco", "ouro", "luz", "escuro", "aco"
    # corpo (face interna voltada para +X: a avenida)
    k.bloco(C, (-0.8, 14.0, 0), (2.2, 14.0, 10.2), ch=0.1)
    k.bloco(C, (-0.2, 1.0, 0), (2.9, 1.0, 10.3), ch=0.12)
    k.filete(O, (2.72, 2.02, -10.3), (2.72, 2.02, 10.3), (1, 0, 0), 0.14, 0.12)
    for i in range(6):
        z = -8.5 + i * 3.4
        # contraforte em três degraus
        for j, (x1, y1) in enumerate(((2.6, 9.0), (2.0, 18.0), (1.6, 26.0))):
            k.bloco(C, (x1 * 0.5 + 0.7, y1 * 0.5, z), (x1 * 0.5, y1 * 0.5, 0.55 - j * 0.08), ch=0.08,
                    cortes=[(unit((1, 0.9, 0)), (x1 * 0.5, y1 * 0.5 - 0.4, 0))])
        k.filete(O, (2.0, 2.0, z), (2.0, 8.4, z), (1, 0, 0), 0.16, 0.06)
        if i < 5:
            zc = z + 1.7
            # seteiras de luz e janelas da galeria
            for y in (5.0, 11.0, 17.0):
                k.bloco(E, (1.42, y, zc), (0.05, 1.2, 0.32), sombra=False)
                k.bloco(L, (1.45, y, zc), (0.02, 1.0, 0.08), sombra=False)
            # galeria de arcos no alto
            k.bloco(E, (1.42, 23.5, zc), (0.05, 1.8, 0.9), sombra=False)
            k.bloco(C, (1.6, 25.4, zc), (0.22, 0.15, 1.05), ch=0.04)
            if rng.random() < 0.6:
                k.bloco("janela", (1.46, 23.0, zc), (0.02, 0.8, 0.5), sombra=False)
    # ameias e cornija
    k.bloco(C, (-0.6, 28.2, 0), (2.5, 0.25, 10.3), ch=0.06)
    k.bloco(O, (-0.6, 28.0, 0), (2.52, 0.05, 10.32))
    for i in range(14):
        z = -9.6 + i * 1.48
        k.bloco(C, (1.6, 28.95, z), (0.25, 0.5, 0.45), ch=0.05, cortes=[(unit((0.5, 1, 0)), (0, 0.4, 0))])
    for s in (-1, 1):
        k.prisma(C, _planta(2.6, 0.6), 0.0, 30.2, ch=0.0, c=(-0.6, 0, s * 9.6))
        _fachada_plana(k, rng, (2.0, 0, s * 9.6), (1, 0, 0), 1.9, 3.0, 29.0, 3, 16, aceso=0.15)
        k.prisma(C, _planta(2.7, 0.65), 30.2, 30.6, ch=0.06, c=(-0.6, 0, s * 9.6))
        _pinaculo(k, (-0.6, 30.6, s * 9.6), 1.6, 0.3)
    return PecaK("muralha", k, isolada=True, esc_ao=1.6)


def cid_parede():
    """Parede do Abismo do Trono (módulo de 50 x 105 m, face voltada para +X):
    painéis em relevo, nervuras de ouro descendo, faixas e fendas rubi."""
    k = Kit()
    C, O, L, E, A = "casco", "ouro", "luz", "escuro", "aco"
    k.bloco(C, (-2.0, -52.5, 0), (2.0, 52.5, 25.0))
    for i in range(4):
        z = -18.75 + i * 12.5
        k.bloco(O, (0.5, -52.5, z), (0.5, 52.5, 0.8), ch=0.25)
        k.bloco(C, (0.25, -52.5, z), (0.4, 52.5, 1.25), ch=0.15)
        for j in range(5):
            y = -10.5 - j * 21.0
            zc = z + 6.25
            k.chapa(C, (0.0, y, zc), (0, 0, 1), (0, 1, 0), [(-5.2, -9.4), (5.2, -9.4), (5.2, 9.4), (-5.2, 9.4)], 0.32, ch=0.12)
            k.chapa(E, (0.32, y, zc), (0, 0, 1), (0, 1, 0), [(-3.6, -7.6), (3.6, -7.6), (3.6, 7.6), (-3.6, 7.6)], 0.04)
            if (i + j) % 2 == 0:
                k.bloco(L, (0.38, y, zc), (0.03, 6.8, 0.16), sombra=False)
            for s in (-1, 1):
                k.bloco(A, (0.4, y, zc + s * 2.6), (0.08, 7.2, 0.5), ch=0.04)
    for j in range(6):
        y = -j * 21.0
        k.bloco(C, (0.45, y, 0), (0.45, 0.6, 25.0), ch=0.15)
        k.bloco(O, (0.92, y, 0), (0.05, 0.16, 25.0))
    return PecaK("parede", k, isolada=True, esc_ao=4.0)


def cid_arco():
    """Arco que atravessa o Abismo (vão de 148 m): viga-caixão com treliça,
    arco segmentado por baixo e faixa de luz."""
    k = Kit()
    C, O, L, A, E = "casco", "ouro", "luz", "aco", "escuro"
    k.bloco(C, (0, 0, 0), (74.0, 1.6, 2.5), ch=0.3)
    k.bloco(L, (0, 1.65, -2.4), (72.0, 0.12, 0.1), sombra=False)
    for s in (-1, 1):
        k.filete(O, (-74.0, 1.6, s * 2.5), (74.0, 1.6, s * 2.5), (0, 1, 0), 0.5, 0.25)
    seg = 16
    pts = [(-74 + 148 * i / seg, -1.6 - 16.0 * math.sin(math.pi * i / seg)) for i in range(seg + 1)]
    for i in range(seg):
        a, b_ = pts[i], pts[i + 1]
        k.viga(C, (a[0], a[1], 0), (b_[0], b_[1], 0), 3.0, 2.2, normal=(0, 0, 1), ch=0.3)
    for i in range(1, seg):
        x, y = pts[i]
        k.bloco(A, (x, (y - 1.6) * 0.5, 0), (0.45, abs(y + 1.6) * 0.5 + 0.1, 1.2), ch=0.1)
        k.bloco(O, (x, y - 1.2, -1.52), (0.7, 0.35, 0.05), sombra=False)
    for i in range(15):
        x = -70 + i * 10.0
        k.bloco(E, (x, 0, -2.52), (3.6, 0.9, 0.03), sombra=False)
    return PecaK("arco", k, isolada=True, esc_ao=4.0)


# =============================================================================
#  GUARDA IMPERIAL — inimigos (8 a 30 mil triângulos cada)
#  Superfície dura vista de perto: chanfros duplos (facetas a 30° e 60° em
#  cada aresta e faceta de canto), placas em camadas, frisos, grelhas de
#  refrigeração, parafusos, sensores com lente, bocais com pétalas, canos com
#  aletas e freio de boca, atuadores hidráulicos.
# =============================================================================
def bloco2(k, campo, c, meia, r, R=None, cortes=(), sombra=True):
    """Caixa com CHANFRO DUPLO: cada aresta vira duas facetas (30° e 60°)
    tangentes a um raio r e cada canto ganha uma faceta triangular.
    cortes: [(normal, ponto)] extras no referencial local."""
    h = np.asarray(meia, float)
    r = min(float(r), float(h.min()) * 0.95)
    cc = h - r
    pl, tg = [], []
    for e in range(3):
        for s in (1.0, -1.0):
            n = np.zeros(3)
            n[e] = s
            pl.append((n, h[e]))
            tg.append("b")
    for (a, b_) in ((0, 1), (0, 2), (1, 2)):
        for sa in (1.0, -1.0):
            for sb in (1.0, -1.0):
                for th in (math.pi / 6, math.pi / 3):
                    n = np.zeros(3)
                    n[a] = sa * math.cos(th)
                    n[b_] = sb * math.sin(th)
                    pl.append((n, cc[a] * math.cos(th) + cc[b_] * math.sin(th) + r))
                    tg.append("q")
    for sx in (1.0, -1.0):
        for sy in (1.0, -1.0):
            for sz in (1.0, -1.0):
                n = np.array([sx, sy, sz]) / math.sqrt(3.0)
                pl.append((n, float((cc * np.abs(n)).sum()) + r))
                tg.append("q")
    for (n, q) in cortes:
        n = unit(n)
        pl.append((n, float(n.dot(np.asarray(q, float)))))
        tg.append("b")
    k.entrar(c, R)
    k.convexo(campo, pl, tg, sombra=sombra)
    k.sair()


def _secao_rr(z, w, h, b, m=2, cx=0.0, cy=0.0, wt=None, b_inf=None):
    """Seção com os cantos em chanfro múltiplo (m facetas por canto) no plano
    XY em z. wt: meia-largura do topo (trapézio); b_inf: chanfro de baixo."""
    wt = w if wt is None else wt
    b_inf = b if b_inf is None else b_inf
    pts = []
    for (x, y, a0, bb) in ((w, -h, -90.0, b_inf), (wt, h, 0.0, b), (-wt, h, 90.0, b), (-w, -h, 180.0, b_inf)):
        bb = min(bb, abs(x) * 0.95, h * 0.95)
        ox = x - math.copysign(bb, x)
        oy = y - math.copysign(bb, y)
        for j in range(m + 1):
            a = math.radians(a0 + 90.0 * j / m)
            pts.append((cx + ox + bb * math.cos(a), cy + oy + bb * math.sin(a), z))
    return np.array(pts)


def _u_fora(u, v, fora):
    """Devolve u ou -u para que u x v aponte para fora."""
    u = np.asarray(u, float)
    return u if np.cross(u, v).dot(fora) >= 0 else -u


def bocal(k, c, eixo, r, comp, n=16, petalas=12, C="casco", A="aco", O="ouro", M="luz_motor"):
    """Bocal de propulsor (a saída aponta para +eixo): carenagem com flange
    de ouro, parede interna, pétalas de exaustão, cone central e brasa."""
    R = base_y(eixo)
    c = np.asarray(c, float)
    ax = R @ np.array([0, 1.0, 0])
    f = math.pi / n
    k.revolver(C, [(0.0, 0.0), (r, 0.0), (r * 1.04, comp * 0.28), (r * 1.13, comp * 0.32), (r * 1.13, comp * 0.44),
                   (r * 1.03, comp * 0.48), (r * 0.97, comp), (r * 0.86, comp), (r * 0.8, comp * 0.62),
                   (0.0, comp * 0.62)], n, c=c, R=R, fase=f,
               tags=["b", "b", "q", "b", "q", "b", "q", "b", "b", "b"], ao_convexo=False)
    k.anel(O, c + ax * comp * 0.38, n, r * 1.19, r * 1.0, comp * 0.04, R=R, fase=f)
    k.disco(M, c + ax * comp * 0.63, n, r * 0.8, comp * 0.01, R=R, fase=f, sombra=False)
    k.revolver(A, [(0.0, comp * 0.62), (r * 0.34, comp * 0.62), (r * 0.2, comp * 0.8), (0.0, comp * 0.92)], 8, c=c, R=R,
               fase=F8)
    for i in range(petalas):
        a = 2 * math.pi * (i + 0.5) / petalas
        d = R @ np.array([math.cos(a), 0, math.sin(a)])
        t = R @ np.array([-math.sin(a), 0, math.cos(a)])
        k.bloco(A, c + d * r * 1.0 + ax * comp * 0.76, (r * math.pi / petalas * 0.8, comp * 0.2, r * 0.035),
                ch=r * 0.02, R=base(t, unit(ax + d * 0.12)))


def cano(k, a, b, r, n=16, aletas=6, C="casco", A="aco", O="ouro", E="escuro"):
    """Cano de arma de a (culatra) até b (boca): luva de recuo, flange de
    ouro, aletas de refrigeração e freio de boca com quatro fendas."""
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    d = unit(b - a)
    L = np.linalg.norm(b - a)
    f = math.pi / n
    R = base_y(d)
    k.haste(A, a, b - d * L * 0.08, r, n, fase=f)
    k.haste(C, a, a + d * L * 0.32, r * 1.65, n, ch=r * 0.25, fase=f)
    k.haste(O, a + d * L * 0.32, a + d * L * 0.36, r * 1.85, n, ch=r * 0.15, fase=f)
    for i in range(aletas):
        p = a + d * L * (0.44 + 0.3 * i / max(aletas - 1, 1))
        k.disco(A, p, n, r * 1.45, L * 0.009, ch=r * 0.08, R=R, fase=f)
    q = b - d * L * 0.12
    k.revolver(C, [(r * 0.55, 0.0), (r * 1.4, 0.0), (r * 1.55, L * 0.02), (r * 1.55, L * 0.1), (r * 1.4, L * 0.12),
                   (r * 0.55, L * 0.12)], n, c=q, R=R, fase=f, tags=["b", "q", "b", "q", "b", "b"], ao_convexo=False)
    for j in range(4):
        aa = 2 * math.pi * j / 4 + math.pi / 4
        rd = R @ np.array([math.cos(aa), 0, math.sin(aa)])
        k.bloco(E, q + d * L * 0.06 + rd * r * 1.5, (r * 0.3, L * 0.032, r * 0.12), R=base(np.cross(d, rd), d),
                sombra=False)


def sensor(k, c, eixo, r, L="luz", O="ouro", E="escuro", A="aco", n=12):
    """Sensor: capuz de aço chanfrado, fundo escuro, aro de ouro e lente."""
    c = np.asarray(c, float)
    e = unit(eixo)
    R = base_y(e)
    k.revolver(A, [(r * 0.9, -r * 0.5), (r * 1.25, -r * 0.5), (r * 1.32, r * 0.05), (r * 1.16, r * 0.26),
                   (r * 0.92, r * 0.12)], n, c=c, R=R, fase=math.pi / n, tags=["b", "q", "b", "q", "b"],
               ao_convexo=False)
    k.disco(E, c - e * r * 0.22, n, r * 0.95, r * 0.25, R=R, fase=math.pi / n)
    k.anel(O, c + e * r * 0.02, n, r * 1.0, r * 0.78, r * 0.07, R=R, fase=math.pi / n)
    k.gema(L, c + e * r * 0.02, r * 0.62, r * 0.55, eixo=e, n=8)


def guarda_corpo():
    """Caça da Guarda: fuselagem de seção em chanfro duplo, carapaça em
    placas, visor-fenda rubi, queixo com três lentes, mandíbulas serrilhadas,
    tomadas de ar com grelha e defletor, nacelas com aletas e bocal de
    pétalas, canhões de nariz, casulos de mísseis, respiros dorsais,
    derivas com luz de posição e grelha de exaustão na popa."""
    k = Kit()
    C, O, L, E, A, Q = "casco", "ouro", "luz", "escuro", "aco", "laca"
    secs = [(-3.35, .16, .12, .06, .05), (-2.9, .36, .26, .11, .08), (-2.4, .55, .38, .16, .1),
            (-1.7, .78, .52, .22, .13), (-1.0, .92, .62, .26, .15), (-0.2, 1.0, .68, .28, .14),
            (0.6, 1.02, .7, .28, .1), (1.3, .95, .62, .26, .06), (1.9, .85, .55, .24, .02),
            (2.3, .7, .48, .2, .0), (2.55, .6, .42, .18, .0)]
    k.loft(C, [_secao_rr(z, w, h, b, m=2, cy=cy, wt=w * 0.8) for (z, w, h, b, cy) in secs])
    # carapaça dorsal em duas placas (o vão entre elas é o sulco) e couraças
    k.chapa(C, (0, 0.72, -1.15), (1, 0, 0), (0, -0.13, -1), [(-.66, -.6), (.66, -.6), (.5, .6), (-.5, .6)], 0.1, ch=0.04)
    k.chapa(C, (0, 0.76, 0.72), (1, 0, 0), (0, 0.1, -1), [(-.78, -1.18), (.78, -1.18), (.56, 1.12), (-.56, 1.12)], 0.1,
            ch=0.04)
    for s in (-1, 1):
        bloco2(k, C, (s * 0.36, 0.86, -1.1), (0.2, 0.05, 0.42), 0.03, R=rot(x=-7.4))
        bloco2(k, C, (s * 0.38, 0.93, 0.25), (0.22, 0.05, 0.5), 0.03, R=rot(x=5.7))
        faixa_parafusos(k, A, (s * 0.62, 0.85, 0.85), (s * 0.68, 0.78, 1.65), (0, 1, 0.1), 4, 0.03, 0.025)
    k.lamina(O, (0, 0.97, 1.6), (0, 0.86, -1.7), 0.16, 0.2, (1, 0, 0))
    k.lamina(C, (0, -0.55, 1.6), (0, -0.95, -1.4), 0.24, 0.5, (1, 0, 0), ombro=0.3)
    # visor-fenda no dorso do nariz
    bloco2(k, E, (0, 0.52, -2.2), (0.34, 0.08, 0.42), 0.04, R=rot(x=-14))
    k.entrar((0, 0.52, -2.2), rot(x=-14))
    for (dz, w) in ((-0.17, 0.24), (0.06, 0.2)):
        k.bloco(L, (0, 0.075, dz), (w, 0.02, 0.035), ch=0.008, sombra=False)
    k.sair()
    for s in (-1, 1):
        k.filete(O, (s * 0.37, 0.5, -2.6), (s * 0.37, 0.7, -1.8), (s * 0.3, 1, 0), 0.06, 0.07)
    # queixo com o trio de lentes
    bloco2(k, C, (0, -0.2, -2.5), (0.2, 0.09, 0.36), 0.035)
    for x in (-0.11, 0.0, 0.11):
        sensor(k, (x, -0.2, -2.88), (0, -0.1, -1), 0.048)
    # mandíbulas de ouro com dentes
    for s in (-1, 1):
        k.lamina(O, (s * 0.5, -0.05, -1.6), (s * 0.32, -0.12, -4.0), 0.36, 0.2, (0, 1, 0), ombro=0.2)
        k.lamina(C, (s * 0.62, 0.1, -1.2), (s * 0.48, 0.02, -3.1), 0.28, 0.16, (0, 1, 0), ombro=0.25)
        for t in (0.22, 0.36, 0.5, 0.64):
            z = -1.6 - 2.4 * t
            x = 0.5 - 0.18 * t - 0.07
            y = -0.05 - 0.07 * t - 0.04
            k.lamina(O, (s * x, y, z), (s * (x - 0.13), y, z - 0.07), 0.09, 0.05, (0, 1, 0))
    # tomadas de ar laterais: carenagem, grelha, defletor e parafusos
    for s in (-1, 1):
        bloco2(k, C, (s * 0.98, -0.12, -0.35), (0.24, 0.34, 0.6), 0.06)
        k.grelha((s * 0.98, -0.12, -0.96), (-1, 0, 0), (0, 1, 0), 0.34, 0.5, 7, 0.07, moldura=O, fundo=E, aleta=A)
        k.parafusos(A, [(s * 1.23, y, z) for y in (-0.36, -0.12, 0.12) for z in (-0.7, -0.1)], (s, 0, 0), 0.035, 0.03)
        k.filete(Q, (s * 1.23, 0.2, -0.85), (s * 1.23, 0.2, 0.15), (s, 0, 0), 0.06, 0.02)
    # nacelas: casco com cintas, aletas, linha de combustível e bocal
    for s in (-1, 1):
        cx = s * 0.8
        k.revolver(C, [(0.0, 0.0), (0.3, 0.0), (0.38, 0.05), (0.42, 0.14), (0.42, 0.42), (0.47, 0.46), (0.47, 0.56),
                       (0.42, 0.6), (0.42, 0.82), (0.45, 0.86), (0.45, 0.92), (0.0, 0.92)], 16, c=(cx, -0.05, 1.1),
                   R=EIXO_Z, fase=math.pi / 16, tags=["b", "q", "q", "b", "q", "b", "q", "b", "q", "b", "b", "b"],
                   ao_convexo=False)
        k.anel(O, (cx, -0.05, 1.08), 16, 0.34, 0.24, 0.025, R=EIXO_Z, fase=math.pi / 16)
        k.revolver(A, [(0.0, 0.0), (0.22, 0.0), (0.0, 0.14)], 8, c=(cx, -0.05, 1.08), R=EIXO_MZ, fase=F8)
        bocal(k, (cx, -0.05, 2.0), (0, 0, 1), 0.4, 0.42, n=16, petalas=12)
        for i in range(12):
            a = 2 * math.pi * (i + 0.5) / 12
            d = np.array([math.cos(a), math.sin(a), 0])
            if d[0] * s < -0.35:
                continue
            k.bloco(A, np.array([cx, -0.05, 1.82]) + d * 0.47, (0.06, 0.012, 0.14), ch=0.008,
                    R=base(d, (0, 0, 1)) @ rot(x=90))
        k.haste(A, (cx + s * 0.1, 0.4, 1.2), (cx + s * 0.1, 0.4, 1.95), 0.035, 6)
        for z in (1.3, 1.62, 1.9):
            k.bloco(O, (cx + s * 0.1, 0.4, z), (0.06, 0.05, 0.03), ch=0.01)
        k.chapa(C, (cx + s * 0.41, -0.05, 1.5), (0, 0, -s), (0, 1, 0), [(-.22, -.16), (.22, -.16), (.18, .16), (-.18, .16)],
                0.04, ch=0.015)
        k.parafusos(A, [(cx + s * 0.465, y, z) for y in (-0.17, 0.07) for z in (1.32, 1.68)], (s, 0, 0), 0.025, 0.02)
    # placas laterais sobrepostas com rebites e veio de laca
    for s in (-1, 1):
        for j, (z0, z1, w) in enumerate(((-2.1, -1.15, 0.62), (-1.05, 0.45, 0.95), (0.55, 1.75, 0.98))):
            zc = (z0 + z1) * 0.5
            k.chapa(C, (s * (w + 0.01), 0.18, zc), (0, 0, -s), (0, 1, 0),
                    [(-(z1 - z0) * 0.5, -0.22), ((z1 - z0) * 0.5, -0.22), ((z1 - z0) * 0.45, 0.2), (-(z1 - z0) * 0.5, 0.2)],
                    0.05, ch=0.02)
            faixa_parafusos(k, A, (s * (w + 0.06), 0.33, z0 + 0.1), (s * (w + 0.06), 0.33, z1 - 0.1), (s, 0, 0), 5, 0.03,
                            0.025)
            faixa_parafusos(k, A, (s * (w + 0.06), 0.02, z0 + 0.1), (s * (w + 0.06), 0.02, z1 - 0.1), (s, 0, 0), 5, 0.03,
                            0.025)
        # canhões de nariz
        cano(k, (s * 0.26, -0.32, -1.1), (s * 0.26, -0.32, -3.15), 0.06, n=12, aletas=5)
        # deriva inclinada com friso de ouro e luz de posição
        k.pena(C, [(0.0, -0.5), (0.85, 0.15), (0.9, 0.55), (0.0, 0.42)], 0.06, (s * 0.4, 0.62, 1.4),
               unit((s * 0.55, 1, 0)), (0, 0, 1), cume=0.5)
        k.filete(O, (s * 0.42, 0.66, 1.0), (s * 0.85, 1.4, 1.55), (s, 0, 0), 0.05, 0.04)
        k.gema(L, (s * 0.86, 1.43, 1.62), 0.05, 0.06, eixo=(s * 0.4, 1, 0.3), n=6)
        k.parafusos(A, [(s * 0.42, 0.68, z) for z in (1.15, 1.45, 1.75)], (s * 0.3, 1, 0), 0.025, 0.02)
        # casulo de mísseis no ventre
        bloco2(k, A, (s * 0.42, -0.62, 0.3), (0.08, 0.08, 0.42), 0.025)
        for dx in (-0.1, 0.1):
            mx = s * 0.42 + dx
            k.haste(C, (mx, -0.78, -0.25), (mx, -0.78, 0.82), 0.075, 8, ch=0.01, fase=F8)
            k.revolver(O, [(0.0, 0.0), (0.075, 0.0), (0.06, 0.08), (0.0, 0.26)], 8, c=(mx, -0.78, -0.25), R=EIXO_MZ,
                       fase=F8)
            k.anel(O, (mx, -0.78, 0.1), 8, 0.085, 0.07, 0.02, R=EIXO_Z, fase=F8)
            for i in range(4):
                a = i * math.pi / 2 + math.pi / 4
                d = np.array([math.cos(a), math.sin(a), 0])
                k.bloco(C, np.array([mx, -0.78, 0.72]) + d * 0.1, (0.05, 0.008, 0.08), R=base(d, (0, 0, 1)))
    # respiros dorsais
    for s in (-1, 1):
        bloco2(k, C, (s * 0.36, 0.87, 1.08), (0.17, 0.06, 0.32), 0.03)
        k.grelha((s * 0.36, 0.93, 1.08), (1, 0, 0), (0, 0, -1), 0.24, 0.5, 6, 0.05, moldura=O, fundo=E, aleta=A)
        sensor(k, (s * 0.3, 0.97, -0.35), (s * 0.2, 0.8, -0.6), 0.07)
    # antena, friso e rebites do dorso
    k.haste(A, (-0.5, 0.78, 1.55), (-0.56, 1.3, 1.95), 0.02, 6)
    k.disco(O, (-0.5, 0.79, 1.55), 8, 0.06, 0.02, fase=F8)
    k.filete(O, (-0.9, 0.55, 0.0), (0.9, 0.55, 0.0), (0, 1, 0), 0.07, 0.05)
    # popa: placa com grelha de exaustão
    bloco2(k, C, (0, 0.0, 2.6), (0.46, 0.3, 0.08), 0.04)
    k.grelha((0, 0.0, 2.68), (1, 0, 0), (0, 1, 0), 0.62, 0.36, 5, 0.05, moldura=O, fundo=E, aleta=A)
    gema_engaste(k, O, L, (0, 0.62, -2.62), 0.06, (0, 0.5, -1), garras=4, n=6)
    return PecaK("corpo", k, esc_ao=0.5)


def guarda_asa():
    """Asa em lâmina varrida (no referencial da asa, 6° de anédrico): placa em
    três camadas com chanfro, couraças, bordo de ataque de ouro, cerca,
    grelha, dois flapes de laca com dobradiças e atuadores, casulo de ponta
    com esporão e luz, canhão sob a asa e carenagem da raiz."""
    k = Kit()
    C, O, L, E, A, Q = "casco", "ouro", "luz", "escuro", "aco", "laca"
    k.entrar((0, 0, 0), rot(z=-6))
    asa = [(0.7, -0.9), (2.2, -1.7), (3.15, -1.55), (3.0, 0.2), (2.3, 1.2), (0.7, 1.6)]
    k.prisma(C, asa, -0.1, 0.1, ch=0.04, ch_v=0.05)
    k.prisma(C, [(0.8, -0.6), (2.0, -1.2), (2.6, -1.05), (2.5, 0.3), (0.8, 1.2)], 0.1, 0.2, ch=0.04, ch_v=0.04)
    k.prisma(E, [(0.75, -0.8), (2.1, -1.55), (3.05, -1.45), (2.95, 0.1), (0.75, 1.5)], -0.17, -0.1)
    # bordo de ataque e friso da couraça
    k.lamina(O, (0.75, 0.0, -0.95), (3.35, 0.02, -1.85), 0.3, 0.14, (0, 0, 1), ombro=0.1)
    k.filete(O, (0.85, 0.2, -0.64), (1.97, 0.2, -1.2), (0, 1, 0), 0.05, 0.035)
    k.filete(L, (0.85, 0.12, -0.8), (2.05, 0.12, -1.4), (0, 1, 0), 0.05, 0.04)
    # couraças sobre a camada de cima
    k.chapa(C, (1.2, 0.2, 0.2), (1, 0, 0), (0, 0, -1), [(-.3, -.42), (.3, -.42), (.26, .42), (-.3, .42)], 0.04, ch=0.015)
    k.chapa(C, (2.25, 0.2, -0.72), (1, 0, 0), (0, 0, -1), [(-.2, -.25), (.18, -.25), (.2, .25), (-.2, .2)], 0.04, ch=0.015)
    faixa_parafusos(k, A, (0.95, 0.245, -0.12), (0.95, 0.245, 0.55), (0, 1, 0), 4, 0.028, 0.022)
    faixa_parafusos(k, A, (1.45, 0.245, -0.12), (1.45, 0.245, 0.55), (0, 1, 0), 4, 0.028, 0.022)
    faixa_parafusos(k, A, (2.08, 0.245, -0.92), (2.42, 0.245, -0.92), (0, 1, 0), 3, 0.028, 0.022)
    # grelha de refrigeração e cerca
    k.grelha((1.88, 0.2, -0.28), (1, 0, 0), (0, 0, -1), 0.36, 0.5, 6, 0.05, moldura=C, fundo=E, aleta=A)
    bloco2(k, C, (2.42, 0.32, -0.3), (0.04, 0.13, 0.6), 0.02)
    # flapes de laca no bordo de fuga, com dobradiças e atuadores
    p0, p1 = np.array([2.3, 1.2]), np.array([0.7, 1.6])
    ed = unit(p1 - p0)
    fora = np.array([-ed[1], ed[0]])
    if fora[1] < 0:
        fora = -fora
    ed3 = np.array([ed[0], 0, ed[1]])
    fo3 = np.array([fora[0], 0, fora[1]])
    for t in (0.27, 0.71):
        pe = p0 + (p1 - p0) * t
        pe3 = np.array([pe[0], 0, pe[1]])
        bloco2(k, Q, pe3 + fo3 * 0.14, (0.33, 0.045, 0.11), 0.03, R=base(ed3, (0, 1, 0)))
        for u in (-0.22, 0.22):
            k.bloco(A, pe3 + ed3 * u + fo3 * 0.03 + np.array([0, -0.1, 0]), (0.035, 0.035, 0.09), ch=0.01,
                    R=base(fo3, (0, 1, 0)))
        k.pistao(A, O, pe3 - fo3 * 0.55 + np.array([0, -0.17, 0]), pe3 + fo3 * 0.12 + np.array([0, -0.11, 0]), 0.03, 8)
    # casulo da ponta: esporão de ouro, cintas e luz de posição
    k.revolver(C, [(0.0, 0.0), (0.1, 0.0), (0.13, 0.08), (0.13, 0.6), (0.155, 0.64), (0.155, 0.8), (0.13, 0.84),
                   (0.13, 1.32), (0.1, 1.42), (0.0, 1.42)], 12, c=(3.18, 0.0, -1.42), R=EIXO_Z, fase=math.pi / 12,
               tags=["b", "q", "b", "q", "b", "q", "b", "q", "b", "b"], ao_convexo=False)
    k.anel(O, (3.18, 0.0, -0.7), 12, 0.165, 0.12, 0.03, R=EIXO_Z, fase=math.pi / 12)
    k.lamina(O, (3.18, 0.0, -1.38), (3.22, 0.0, -2.35), 0.17, 0.14, (0, 1, 0), ombro=0.15)
    k.gema(L, (3.18, 0.0, 0.0), 0.07, 0.08, eixo=(0, 0, 1), n=6)
    k.parafusos(A, [(3.18, 0.14, z) for z in (-1.15, -0.95, -0.4, -0.2)], (0, 1, 0), 0.025, 0.02)
    # canhão sob a asa com pilone
    bloco2(k, C, (1.7, -0.22, 0.0), (0.05, 0.06, 0.5), 0.02)
    cano(k, (1.7, -0.36, 0.55), (1.7, -0.36, -2.0), 0.085, n=12, aletas=5)
    # carenagem da raiz
    bloco2(k, C, (0.85, 0.0, 0.3), (0.2, 0.16, 1.0), 0.05)
    faixa_parafusos(k, A, (1.06, 0.1, -0.5), (1.06, 0.1, 1.1), (1, 0, 0), 5, 0.028, 0.022)
    faixa_parafusos(k, A, (0.9, -0.175, -0.5), (2.5, -0.175, -1.25), (0, -1, 0), 6, 0.028, 0.022)
    k.sair()
    return PecaK("asa_d", k, espelho="asa_e", esc_ao=0.5)


def sentinela_corpo():
    """Sentinela: núcleo facetado, olho rubi em íris de ouro com coroa de
    lâminas e pálpebras, quatro pétalas de couraça em camadas, respiros
    laterais, espinhos com colar, dutos, escotilha, sensores e propulsores."""
    k = Kit()
    C, O, L, E, A, Q = "casco", "ouro", "luz", "escuro", "aco", "laca"
    pts = []
    for (y, r, f) in ((1.0, 0.55, 0.0), (0.75, 0.8, 0.5), (0.42, 0.95, 0.0), (0.0, 1.0, 0.5), (-0.42, 0.95, 0.0),
                      (-0.75, 0.8, 0.5), (-1.0, 0.55, 0.0)):
        for i in range(16):
            a = 2 * math.pi * (i + f) / 16
            pts.append((math.cos(a) * r, y, math.sin(a) * r * 0.75))
    pts += [(0, 1.3, 0), (0, -1.3, 0)]
    k.casca(E, pts)
    # íris, anéis da lente e olho
    k.revolver(O, [(0.32, 0.0), (0.62, 0.0), (0.7, 0.06), (0.7, 0.1), (0.62, 0.2), (0.44, 0.24), (0.32, 0.14)], 16,
               c=(0, 0, -0.62), R=EIXO_MZ, fase=math.pi / 16, ao_convexo=False,
               tags=["b", "q", "b", "q", "b", "q", "b"])
    k.anel(E, (0, 0, -0.7), 16, 0.36, 0.3, 0.04, R=EIXO_Z, fase=math.pi / 16)
    k.anel(A, (0, 0, -0.74), 16, 0.33, 0.29, 0.02, R=EIXO_Z, fase=0.0)
    k.gema(L, (0, 0, -0.74), 0.3, 0.3, eixo=(0, 0, -1), n=12)
    for s in (-1, 1):
        k.lamina(C, (s * 0.72, s * 0.05, -0.7), (-s * 0.06, s * 0.05, -0.8), 0.22, 0.07, (0, 1, 0), chata=0.05)
    for i in range(16):
        a = 2 * math.pi * i / 16
        d = np.array([math.cos(a), math.sin(a), 0])
        k.lamina(C, d * 0.68 + np.array([0, 0, -0.62]), d * 0.95 + np.array([0, 0, -0.5]), 0.14, 0.05,
                 np.array([-d[1], d[0], 0]))
        k.parafusos(A, [d * 0.56 + np.array([0, 0, -0.85])], (0, 0, -1), 0.028, 0.022)
    # pétalas de couraça em três camadas
    for i in range(4):
        a = 2 * math.pi * i / 4 + math.pi / 4
        d = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-math.sin(a), math.cos(a), 0])
        o = d * 1.08 + np.array([0, 0, -0.05])
        u = _u_fora(t, (0, 0, -1), d)
        k.chapa(C, o, u, (0, 0, -1), [(-.55, -.7), (.55, -.7), (.4, .55), (0, .75), (-.4, .55)], 0.12, ch=0.05)
        k.chapa(C, o + d * 0.12, u, (0, 0, -1), [(-.42, -.55), (.42, -.55), (.3, .42), (0, .58), (-.3, .42)], 0.05,
                ch=0.025)
        k.chapa(O, o + d * 0.17, u, (0, 0, -1), [(-.26, -.42), (.26, -.42), (.15, .3), (-.15, .3)], 0.025)
        k.chapa(Q, o + d * 0.195, u, (0, 0, -1), [(-.13, -.32), (.13, -.32), (.07, .18), (-.07, .18)], 0.02)
        k.lamina(O, d * 1.15, d * 1.75 + np.array([0, 0, 0.25]), 0.26, 0.14, t)
        faixa_parafusos(k, A, o + d * 0.12 + t * 0.45 + np.array([0, 0, 0.62]), o + d * 0.12 - t * 0.45 + np.array([0, 0, 0.62]),
                        d, 5, 0.03, 0.025)
        for sg in (-1, 1):
            q0 = o + d * 0.12 + t * sg * 0.5 + np.array([0, 0, 0.45])
            q1 = o + d * 0.12 + t * sg * 0.36 + np.array([0, 0, -0.42])
            faixa_parafusos(k, A, q0, q1, d, 3, 0.026, 0.02)
    # respiros laterais
    for s in (-1, 1):
        bloco2(k, C, (s * 0.96, 0.0, 0.08), (0.1, 0.3, 0.26), 0.03)
        k.grelha((s * 1.06, 0.0, 0.08), (0, 0, -s), (0, 1, 0), 0.4, 0.46, 5, 0.05, moldura=O, fundo=E, aleta=A)
    # espinhos de cima e de baixo com colar
    for s in (-1, 1):
        R_ = np.eye(3) if s > 0 else rot(x=180)
        k.lamina(O, (0, s * 1.2, 0), (0, s * 1.95, 0.1), 0.32, 0.3, (1, 0, 0), ombro=0.15)
        k.revolver(C, [(0.0, 0.0), (0.46, 0.0), (0.46, 0.07), (0.36, 0.07), (0.36, 0.16), (0.3, 0.22), (0.24, 0.22),
                       (0.0, 0.3)], 12, c=(0, s * 1.02, 0), R=R_, fase=math.pi / 12,
                   tags=["b", "b", "q", "b", "q", "b", "b", "b"])
        k.anel(O, (0, s * 1.2, 0), 12, 0.34, 0.24, 0.02, R=R_, fase=math.pi / 12)
        k.parafusos(A, [np.array([math.cos(2 * math.pi * (j + 0.5) / 8) * 0.41, s * 1.1,
                                  math.sin(2 * math.pi * (j + 0.5) / 8) * 0.41]) for j in range(8)], (0, s, 0), 0.026, 0.02)
    # dutos traseiros, escotilha e propulsores
    for s in (-1, 1):
        k.tubo(A, [(s * 0.45, 0.66, 0.48), (s * 0.72, 0.25, 0.5), (s * 0.72, -0.1, 0.5), (s * 0.62, -0.55, 0.42)],
               0.035, n=6, colar=0.05, campo_colar=O)
        bocal(k, (s * 0.45, -0.3, 0.55), (0, 0, 1), 0.17, 0.3, n=12, petalas=8)
    k.chapa(C, (0, 0.2, 0.7), (1, 0, 0), (0, 1, 0), [(-.28, -.22), (.28, -.22), (.28, .2), (0, .28), (-.28, .2)], 0.06,
            ch=0.02)
    k.parafusos(A, [(x, y, 0.77) for x in (-0.22, 0.22) for y in (0.03, 0.37)], (0, 0, 1), 0.028, 0.022)
    k.filete(O, (-0.18, 0.2, 0.77), (0.18, 0.2, 0.77), (0, 0, 1), 0.04, 0.025)
    for x in (-0.16, 0.0, 0.16):
        k.haste(A, (x, 0.55, 0.55), (x * 1.4, 0.95 + abs(x), 1.05), 0.018, 6)
        k.disco(O, (x * 1.4, 0.95 + abs(x), 1.05), 6, 0.04, 0.015)
    # sensores laterais
    for s in (-1, 1):
        sensor(k, (s * 0.6, 0.55, -0.45), (s * 0.4, 0.3, -1), 0.07)
    return PecaK("corpo", k, esc_ao=0.5)


def sentinela_anel():
    """Anel giratório: aro de 32 faces em chanfro duplo, frisos de ouro,
    trilho dentado por dentro, couraças, lâminas, gemas e rebites."""
    k = Kit()
    C, O, L, A = "casco", "ouro", "luz", "aco"
    f = math.pi / 32
    k.revolver(C, [(1.5, -0.22), (1.74, -0.22), (1.8, -0.2), (1.84, -0.16), (1.86, -0.1), (1.86, 0.1), (1.84, 0.16),
                   (1.8, 0.2), (1.74, 0.22), (1.5, 0.22), (1.46, 0.18), (1.44, 0.1), (1.44, -0.1), (1.46, -0.18)], 32,
               R=EIXO_Z, fase=f, ao_convexo=False,
               tags=["b", "q", "q", "q", "b", "q", "q", "q", "b", "q", "q", "b", "q", "q"])
    for z in (-0.24, 0.24):
        k.anel(O, (0, 0, z), 32, 1.8, 1.6, 0.035, ch=0.01, R=EIXO_Z, fase=f)
    for i in range(32):
        a = 2 * math.pi * (i + 0.5) / 32
        d = np.array([math.cos(a), math.sin(a), 0])
        k.bloco(A, d * 1.42, (0.04, 0.07, 0.08), ch=0.01, R=base(d, (0, 0, 1)))
        for sz in (-1, 1):
            k.parafusos(A, [d * 1.53 + np.array([0, 0, sz * 0.23])], (0, 0, sz), 0.026, 0.02)
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        bloco2(k, C, d * 1.9, (0.06, 0.3, 0.17), 0.025, R=base(d, (0, 0, 1)) @ rot(x=90))
        k.filete(L, d * 1.97 + np.array([0, 0, -0.1]), d * 1.97 + np.array([0, 0, 0.1]), d, 0.05, 0.02)
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-d[1], d[0], 0])
        if i % 2 == 0:
            k.lamina(O, d * 1.8, d * 2.35 + t * 0.25, 0.3, 0.14, (0, 0, 1), ombro=0.2)
            bloco2(k, C, d * 1.86, (0.08, 0.2, 0.26), 0.03, R=base(d, (0, 0, 1)) @ rot(x=90))
        else:
            gema_engaste(k, O, L, d * 1.65 + np.array([0, 0, -0.27]), 0.1, (0, 0, -1), garras=4, n=8)
            gema_engaste(k, O, L, d * 1.65 + np.array([0, 0, 0.27]), 0.08, (0, 0, 1), garras=4, n=6)
    return PecaK("anel", k, isolada=True, esc_ao=0.4)


def torreta_base():
    """Pedestal da torreta: base de 16 faces em degraus, saias de couraça
    em duas camadas com grelhas e veios de luz, contrafortes em chanfro
    duplo, grampos de ancoragem, dutos e rolamento dentado."""
    k = Kit()
    C, O, L, E, A = "casco", "ouro", "luz", "escuro", "aco"
    f16 = math.pi / 16
    k.revolver(C, [(0.0, 0.0), (2.0, 0.0), (2.05, 0.06), (2.05, 0.26), (1.98, 0.33), (1.86, 0.36), (1.86, 0.42),
                   (1.6, 0.42), (1.6, 0.58), (1.54, 0.64), (1.3, 1.88), (1.24, 1.94), (1.15, 1.98), (1.15, 2.3),
                   (0.0, 2.3)], 16, fase=f16,
               tags=["b", "q", "b", "q", "q", "b", "b", "b", "q", "b", "q", "q", "b", "b", "b"])
    k.anel(O, (0, 0.42, 0), 16, 1.9, 1.55, 0.035, ch=0.01, fase=f16)
    k.anel(O, (0, 1.96, 0), 16, 1.3, 1.1, 0.03, fase=f16)
    k.disco(A, (0, 2.42, 0), 32, 1.05, 0.12, ch=0.03, fase=math.pi / 32)
    k.anel(O, (0, 2.3, 0), 32, 1.2, 1.0, 0.05, ch=0.01, fase=math.pi / 32)
    for i in range(32):
        a = 2 * math.pi * (i + 0.5) / 32
        k.bloco(A, _dir(a) * 1.07 + np.array([0, 2.42, 0]), (0.045, 0.08, 0.05), ch=0.01, R=_r_radial(a))
    for i in range(16):
        a = 2 * math.pi * i / 16
        k.parafusos(A, [_dir(a) * 1.13 + np.array([0, 2.36, 0])], (0, 1, 0), 0.035, 0.03)
        k.bloco(A, _dir(a) * 1.55 + np.array([0, 0.46, 0]), (0.1, 0.05, 0.05), ch=0.01, R=_r_radial(a))
    # saias de couraça (8), em duas camadas
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = _dir(a)
        t = _tang(a)
        nn = unit(d * 1.24 + np.array([0, 0.3, 0]))
        v = unit(np.cross(nn, t))
        if v[1] < 0:
            v = -v
        u = _u_fora(t, v, nn)
        o = d * 1.44 + np.array([0, 1.15, 0])
        k.chapa(C, o, u, v, [(-0.42, -0.55), (0.42, -0.55), (0.34, 0.55), (-0.34, 0.55)], 0.1, ch=0.04)
        k.chapa(C, o + nn * 0.1, u, v, [(-0.3, -0.42), (0.3, -0.42), (0.24, 0.36), (-0.24, 0.36)], 0.04, ch=0.015)
        if i % 2 == 0:
            k.filete(L, o + nn * 0.15 - v * 0.3, o + nn * 0.15 + v * 0.24, nn, 0.06, 0.03)
        else:
            k.grelha(o + nn * 0.14 - v * 0.04, u, v, 0.32, 0.5, 5, 0.04, moldura=O, fundo=E, aleta=A)
        k.parafusos(A, [o + nn * 0.1 + u * su * 0.3 + v * sv * 0.48 for su in (-1, 1) for sv in (-1, 1)], nn, 0.03, 0.025)
    # contrafortes e grampos de ancoragem
    for i in range(8):
        a = 2 * math.pi * i / 8 + F8
        bloco2(k, C, _dir(a) * 1.75 + np.array([0, 0.56, 0]), (0.25, 0.25, 0.14), 0.05, R=_r_radial(a),
               cortes=[(unit((0.8, 1, 0)), (0.0, 0.1, 0))])
        k.filete(O, _dir(a) * 1.85 + np.array([0, 0.585, 0]), _dir(a) * 1.58 + np.array([0, 0.8, 0]),
                 unit(_dir(a) * 0.8 + np.array([0, 1.0, 0])), 0.08, 0.03)
        bloco2(k, A, _dir(a) * 2.12 + np.array([0, 0.08, 0]), (0.1, 0.08, 0.12), 0.025, R=_r_radial(a))
        k.parafusos(A, [_dir(a) * 2.14 + np.array([0, 0.17, 0])], (0, 1, 0), 0.045, 0.035)
    # dutos subindo pelo tronco
    for i in range(4):
        a = F8 + i * math.pi / 2
        k.tubo(A, [_dir(a) * 1.62 + np.array([0, 0.84, 0]), _dir(a) * 1.53 + np.array([0, 1.0, 0]),
                   _dir(a) * 1.32 + np.array([0, 1.9, 0]), _dir(a) * 1.2 + np.array([0, 2.08, 0])], 0.045, n=8,
               colar=0.06, campo_colar=O)
    return PecaK("base", k, isolada=True, esc_ao=0.6)


def torreta_cabeca():
    """Cabeça da torreta (pivô em y = 2,6): casa facetada com couraças de
    teto, mantelete aparafusado, canos gêmeos com luva, aletas e freio de
    boca, cilindros de recuo, visor rubi com trio de lentes, casulos de
    mísseis com grelha, bochechas, tambores de munição, crista e antena."""
    k = Kit()
    C, O, L, E, A, Q = "casco", "ouro", "luz", "escuro", "aco", "laca"
    k.extrusao(C, [(-1.2, -0.6), (1.2, -0.6), (1.45, -0.2), (1.2, 0.55), (0.5, 0.85), (-0.5, 0.85), (-1.2, 0.55),
                   (-1.45, -0.2)], -1.1, 1.4, ch=0.1, R=EIXO_MZ @ rot(x=180) @ rot(x=-90) @ rot(x=90))
    bloco2(k, C, (0, 0.1, 1.45), (1.0, 0.5, 0.25), 0.07)
    k.grelha((0, 0.1, 1.71), (1, 0, 0), (0, 1, 0), 1.4, 0.62, 7, 0.08, moldura=O, fundo=E, aleta=A)
    # couraças do teto e crista
    for s in (-1, 1):
        bloco2(k, C, (s * 0.52, 0.9, 0.2), (0.34, 0.06, 0.82), 0.03)
        faixa_parafusos(k, A, (s * 0.84, 0.97, -0.5), (s * 0.84, 0.97, 0.9), (0, 1, 0), 5, 0.03, 0.025)
    k.lamina(O, (0, 0.85, 1.0), (0, 1.02, -1.0), 0.3, 0.3, (1, 0, 0), ombro=0.3)
    # visor e trio de lentes
    bloco2(k, E, (0, 0.38, -1.1), (0.5, 0.15, 0.08), 0.04)
    k.bloco(L, (0, 0.38, -1.18), (0.38, 0.05, 0.03), ch=0.01, sombra=False)
    k.filete(O, (-0.56, 0.56, -1.16), (0.56, 0.56, -1.16), (0, 0, -1), 0.06, 0.05)
    for x in (-0.3, 0.0, 0.3):
        sensor(k, (x, 0.7, -1.13), (0, 0.15, -1), 0.07)
    # mantelete
    bloco2(k, C, (0, -0.17, -1.18), (1.0, 0.38, 0.1), 0.05)
    k.parafusos(A, [(x, y, -1.29) for x in (-0.9, -0.2, 0.2, 0.9) for y in (-0.42, 0.08)], (0, 0, -1), 0.035, 0.03)
    # canos gêmeos com luva, cilindros de recuo
    for s in (-1, 1):
        x = s * 0.55
        k.haste(C, (x, -0.15, -1.2), (x, -0.15, -1.65), 0.3, 16, ch=0.05, fase=math.pi / 16)
        k.disco(O, (x, -0.15, -1.67), 16, 0.34, 0.04, ch=0.015, R=EIXO_Z, fase=math.pi / 16)
        cano(k, (x, -0.15, -1.68), (x, -0.15, -3.35), 0.13, n=16, aletas=6)
        k.pistao(A, O, (x, 0.2, -1.25), (x, 0.08, -2.0), 0.05, 8)
    # bochechas
    for s in (-1, 1):
        placa_zy(k, C, [(-1.0, -0.55), (1.0, -0.5), (1.2, 0.4), (-0.6, 0.6), (-1.2, 0.1)], s * 1.46 if s > 0 else -1.62,
                 1.62 if s > 0 else -1.46, ch=0.05)
        k.filete(O, (s * 1.63, -0.45, -1.0), (s * 1.63, -0.42, 1.0), (s, 0, 0), 0.08, 0.04)
        faixa_parafusos(k, A, (s * 1.64, 0.3, -0.7), (s * 1.64, 0.4, 0.9), (s, 0, 0), 5, 0.03, 0.025)
    # casulos de mísseis nos flancos
    for s in (-1, 1):
        x = s * 1.9
        bloco2(k, C, (x, 0.15, 0.1), (0.3, 0.42, 0.75), 0.05)
        for i in range(3):
            for j in range(2):
                p = np.array([x + s * (-0.1 + j * 0.2), -0.07 + i * 0.22, -0.66])
                k.anel(O, p, 12, 0.095, 0.075, 0.02, R=EIXO_Z, fase=math.pi / 12)
                k.disco(E, p + np.array([0, 0, 0.01]), 12, 0.08, 0.02, R=EIXO_Z, fase=math.pi / 12)
                k.revolver(L, [(0.0, 0.0), (0.05, 0.0), (0.0, 0.08)], 6, c=p + np.array([0, 0, 0.01]), R=EIXO_MZ)
        k.grelha((x, 0.57, 0.25), (1, 0, 0), (0, 0, -1), 0.4, 0.75, 6, 0.04, moldura=O, fundo=E, aleta=A)
        bloco2(k, A, (s * 1.6, 0.15, 0.1), (0.06, 0.16, 0.32), 0.02)
        faixa_parafusos(k, A, (x + s * 0.31, 0.45, -0.5), (x + s * 0.31, 0.45, 0.7), (s, 0, 0), 5, 0.03, 0.025)
        faixa_parafusos(k, A, (x + s * 0.31, -0.15, -0.5), (x + s * 0.31, -0.15, 0.7), (s, 0, 0), 5, 0.03, 0.025)
        k.filete(Q, (x + s * 0.31, 0.15, -0.55), (x + s * 0.31, 0.15, 0.75), (s, 0, 0), 0.1, 0.02)
    # tambores de munição atrás das bochechas
    for s in (-1, 1):
        R_ = base_y((s, 0, 0))
        k.revolver(C, [(0.0, 0.0), (0.3, 0.0), (0.34, 0.04), (0.34, 0.36), (0.3, 0.4), (0.0, 0.4)], 16,
                   c=(s * 1.2, 0.0, 1.62), R=R_, fase=math.pi / 16, tags=["b", "q", "b", "q", "b", "b"])
        for yy in (0.12, 0.28):
            k.anel(O, np.array([s * 1.2, 0.0, 1.62]) + np.array([s * yy, 0, 0]), 16, 0.36, 0.3, 0.02, R=R_,
                   fase=math.pi / 16)
    # antena e sensor de teto
    k.haste(A, (-0.6, 0.8, 1.2), (-0.65, 1.55, 1.35), 0.025, 6)
    for yy in (1.05, 1.3):
        k.disco(O, (-0.6 - 0.05 * (yy - 0.8) / 0.75, yy, 1.2 + 0.15 * (yy - 0.8) / 0.75), 6, 0.06, 0.015)
    sensor(k, (0.6, 0.86, 1.15), (0, 1, 0.2), 0.09)
    return PecaK("cabeca", k, isolada=True, esc_ao=0.6)


def lanca_corpo():
    """Lança: corpo de seção em chanfro múltiplo, ponta de ouro com
    lâminas em cruz, anel de sensores, cintas aparafusadas, couraças com
    veio de laca, grelhas, aletas com raiz, dobradiça e atuador, bocal."""
    k = Kit()
    C, O, L, E, A, Q = "casco", "ouro", "luz", "escuro", "aco", "laca"
    secs = [(-2.3, 0.25, 0.1), (-1.8, 0.42, 0.16), (-1.2, 0.5, 0.2), (0.0, 0.55, 0.22), (0.8, 0.55, 0.22),
            (1.4, 0.5, 0.2), (1.9, 0.42, 0.17)]
    k.loft(C, [_secao_rr(z, w, w, b, m=3) for (z, w, b) in secs])
    k.revolver(O, [(0.0, 0.0), (0.36, 0.0), (0.38, 0.05), (0.32, 0.3), (0.26, 0.36), (0.12, 1.1), (0.0, 1.6)], 8,
               c=(0, 0, -2.2), R=EIXO_MZ, fase=math.pi / 8)
    for s in (-1, 1):
        k.lamina(O, (s * 0.2, 0, -2.0), (s * 0.12, 0, -3.8), 0.45, 0.1, (0, 1, 0), ombro=0.15)
        k.lamina(O, (0, s * 0.2, -2.0), (0, s * 0.12, -3.3), 0.32, 0.1, (1, 0, 0), ombro=0.15)
    # anel de sensores atrás da ponta
    k.anel(A, (0, 0, -2.05), 16, 0.44, 0.3, 0.05, ch=0.012, R=EIXO_Z, fase=math.pi / 16)
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        d = np.array([math.cos(a), math.sin(a), 0])
        k.gema(L, d * 0.44 + np.array([0, 0, -2.05]), 0.035, 0.04, eixo=d, n=6)
    # cintas aparafusadas
    for z in (-1.4, -0.3, 0.9):
        k.revolver(O if z < 0 else C, [(0.5, -0.08), (0.66, -0.08), (0.7, -0.05), (0.72, -0.02), (0.72, 0.02),
                                       (0.7, 0.05), (0.66, 0.08), (0.5, 0.08)], 16, c=(0, 0, z), R=EIXO_Z,
                   fase=math.pi / 16, ao_convexo=False, tags=["b", "q", "q", "b", "q", "q", "b", "b"])
        for i in range(16):
            a = 2 * math.pi * i / 16 + math.pi / 16
            d = np.array([math.cos(a), math.sin(a), 0])
            k.parafusos(A, [d * 0.68 + np.array([0, 0, z + 0.09])], (0, 0, 1), 0.026, 0.02)
    # couraças laterais com veio de laca
    for i in range(4):
        a = i * math.pi / 2 + math.pi / 4
        d = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-d[1], d[0], 0])
        u = _u_fora(t, (0, 0, 1), d)
        p = d * 0.63 + np.array([0, 0, -0.8])
        k.chapa(C, p, u, (0, 0, 1), [(-0.15, -0.36), (0.15, -0.36), (0.11, 0.3), (-0.11, 0.3)], 0.05, ch=0.02)
        k.chapa(Q, p + d * 0.05, u, (0, 0, 1), [(-0.04, -0.28), (0.04, -0.28), (0.03, 0.22), (-0.03, 0.22)], 0.015)
        k.parafusos(A, [p + d * 0.05 + t * su * 0.09 + np.array([0, 0, sv * 0.28]) for su in (-1, 1) for sv in (-1, 1)],
                    d, 0.022, 0.018)
    for i in range(4):
        a = i * math.pi / 2
        d = np.array([math.cos(a), math.sin(a), 0])
        k.filete(L if i % 2 == 0 else O, d * 0.52 + np.array([0, 0, -1.2]), d * 0.545 + np.array([0, 0, -0.42]), d, 0.07,
                 0.04)
        k.filete(L if i % 2 == 0 else O, d * 0.565 + np.array([0, 0, -0.18]), d * 0.565 + np.array([0, 0, 0.75]), d, 0.07,
                 0.04)
        u = _u_fora(np.array([d[1], -d[0], 0]), (0, 0, -1), d)
        k.grelha(d * 0.53 + np.array([0, 0, 1.2]), u, (0, 0, -1), 0.3, 0.36, 4, 0.04, moldura=C, fundo=E, aleta=A)
    # aletas com raiz, dobradiça e atuador
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        d = np.array([math.cos(a), math.sin(a), 0])
        t = np.array([-d[1], d[0], 0])
        k.pena(C, [(0.0, -0.4), (0.9, 0.1), (0.95, 0.7), (0.0, 0.6)], 0.08, d * 0.45 + np.array([0, 0, 1.2]), d, (0, 0, 1),
               cume=0.5)
        k.filete(O, d * 0.5 + np.array([0, 0, 0.85]), d * 1.35 + np.array([0, 0, 1.3]), t, 0.06, 0.06)
        bloco2(k, C, d * 0.66 + np.array([0, 0, 1.35]), (0.08, 0.07, 0.45), 0.025, R=base(d, (0, 0, 1)) @ rot(x=90))
        k.bloco(A, d * 0.72 + np.array([0, 0, 0.95]), (0.05, 0.04, 0.06), ch=0.012, R=base(d, t))
        k.pistao(A, O, d * 0.5 + t * 0.1 + np.array([0, 0, 0.6]), d * 0.75 + t * 0.08 + np.array([0, 0, 1.05]), 0.025, 6)
        k.gema(L, d * 1.32 + np.array([0, 0, 1.92]), 0.04, 0.05, eixo=d, n=6)
    bocal(k, (0, 0, 1.9), (0, 0, 1), 0.42, 0.5, n=16, petalas=12)
    faixa_parafusos(k, A, (-0.3, 0.57, 0.2), (0.3, 0.57, 0.2), (0, 1, 0), 4, 0.035, 0.03)
    return PecaK("corpo", k, isolada=True, esc_ao=0.5)


# =============================================================================
#  PRISÃO — cela hexagonal com campo facetado, prisioneiros e o berço de
#  estase da ala (garras em volta do campo).
# =============================================================================
def _casca_bary(k, campo, P, T):
    k._bloco(campo, np.asarray(P, float), T, list(range(len(T))), ["b"] * len(T), bary=True)


def _prisma_bary(r, y0, y1, n, linhas, fase=0.0):
    """Paredes de um prisma regular em losangos (para campos facetados)."""
    P, T = [], []
    for j in range(linhas + 1):
        y = y0 + (y1 - y0) * j / linhas
        for i in range(n):
            a = fase + 2 * math.pi * (i + 0.5 * (j % 2)) / n
            P.append((math.cos(a) * r, y, math.sin(a) * r))
    for j in range(linhas):
        for i in range(n):
            a0, a1 = j * n + i, j * n + (i + 1) % n
            b0, b1 = (j + 1) * n + i, (j + 1) * n + (i + 1) % n
            if j % 2 == 0:
                T += [(a0, b0, a1), (a1, b0, b1)]
            else:
                T += [(a0, b0, b1), (a0, b1, a1)]
    return P, T


def prisao_cela():
    """Cela hexagonal: piso com aro de ouro e espigão, seis pilares
    facetados com faixas de luz, teto em pirâmide, emissores e o campo."""
    k = Kit()
    C, O, L, E, A = "casco", "ouro", "luz", "escuro", "aco"
    f6 = math.pi / 6
    k.revolver(C, [(0.0, -1.95), (1.55, -1.95), (1.62, -1.85), (1.62, -1.7), (1.55, -1.62), (0.0, -1.62)], 6, fase=f6,
               tags=["b", "q", "b", "q", "b", "b"])
    k.anel(O, (0, -1.78, 0), 6, 1.66, 1.4, 0.05, fase=f6)
    k.revolver(C, [(0.0, -3.85), (0.25, -3.3), (0.9, -2.5), (1.3, -1.95), (0.0, -1.95)], 6, fase=f6)
    for i in range(6):
        a = 2 * math.pi * i / 6 + f6
        d = _dir(a)
        k.lamina(O, d * 1.25 + np.array([0, -2.0, 0]), d * 0.3 + np.array([0, -3.5, 0]), 0.16, 0.12, _tang(a))
    k.gema(L, (0, -3.9, 0), 0.14, 0.2, eixo=(0, -1, 0), n=6)
    # teto
    k.revolver(C, [(0.0, 2.4), (1.6, 2.4), (1.6, 2.55), (1.0, 2.85), (0.3, 2.95), (0.0, 2.95)], 6, fase=f6,
               tags=["b", "b", "q", "b", "b", "b"])
    k.anel(O, (0, 2.42, 0), 6, 1.66, 1.35, 0.05, fase=f6)
    k.lamina(O, (0, 2.9, 0), (0, 3.4, 0), 0.2, 0.2, (1, 0, 1))
    # pilares nos vértices
    for i in range(6):
        a = 2 * math.pi * i / 6
        d = _dir(a)
        p = d * 1.5
        k.haste(C, p + np.array([0, -1.62, 0]), p + np.array([0, 2.4, 0]), 0.13, 6, fase=math.pi / 6)
        for y in (-1.3, 2.1):
            k.disco(O, p + np.array([0, y, 0]), 6, 0.17, 0.05, fase=math.pi / 6)
        k.filete(L, p + d * 0.11 + np.array([0, -0.9, 0]), p + d * 0.11 + np.array([0, 1.6, 0]), d, 0.05, 0.02)
        # emissores no meio de cada parede
        a2 = a + math.pi / 6
        d2 = _dir(a2)
        for y in (-1.5, 2.28):
            k.bloco(A, d2 * 1.35 + np.array([0, y, 0]), (0.08, 0.08, 0.22), ch=0.02, R=_r_radial(a2))
    P, T = _prisma_bary(1.42, -1.6, 2.38, 6, 3, fase=f6)
    _casca_bary(k, "campo", P, T)
    return PecaK("cela", k, isolada=True, esc_ao=0.6)


def _humano(k, campo, luz, ajoelhado=False):
    """Silhueta facetada de prisioneiro (cabeça, tronco, braços, pernas)."""
    c_ = "corpo"
    if not ajoelhado:
        for s in (-1, 1):
            k.viga(c_, (s * 0.12, 0.92, 0.0), (s * 0.13, 0.08, 0.02), 0.16, 0.18, normal=(0, 0, -1), ch=0.04)
            k.bloco(c_, (s * 0.13, 0.04, -0.05), (0.07, 0.04, 0.13), ch=0.02)
        quadril = 0.95
    else:
        for s in (-1, 1):
            k.viga(c_, (s * 0.13, 0.55, 0.0), (s * 0.14, 0.18, -0.38), 0.16, 0.18, normal=(0, 1, 0), ch=0.04)
            k.viga(c_, (s * 0.14, 0.12, -0.4), (s * 0.14, 0.08, 0.05), 0.15, 0.14, normal=(0, 1, 0), ch=0.04)
        quadril = 0.6
    y = quadril
    k.loft(c_, [np.array([(x * 0.19, y, z * 0.12) for (x, z) in _oct2()]),
                np.array([(x * 0.22, y + 0.42, z * 0.13) for (x, z) in _oct2()]),
                np.array([(x * 0.24, y + 0.6, z * 0.12) for (x, z) in _oct2()])])
    for s in (-1, 1):
        k.viga(c_, (s * 0.27, y + 0.55, 0.0), (s * 0.3, y + 0.05, -0.08 if ajoelhado else 0.04), 0.1, 0.11, ch=0.03)
    hp = [(0, y + 0.93, 0)]
    for i in range(6):
        a = 2 * math.pi * i / 6
        hp.append((math.cos(a) * 0.12, y + 0.78, math.sin(a) * 0.13))
        hp.append((math.cos(a + 0.5) * 0.1, y + 0.67, math.sin(a + 0.5) * 0.11))
    hp.append((0, y + 0.62, 0))
    k.casca(c_, hp)
    for s in (-1, 1):
        k.bloco(luz, (s * 0.045, y + 0.78, -0.125), (0.025, 0.012, 0.01), sombra=False)


def prisao_prisioneiro_a():
    k = Kit()
    _humano(k, "corpo", "luz")
    return PecaK("prisioneiro_a", k, isolada=True, esc_ao=0.2)


def prisao_prisioneiro_b():
    k = Kit()
    _humano(k, "corpo", "luz", ajoelhado=True)
    return PecaK("prisioneiro_b", k, isolada=True, esc_ao=0.2)


def prisao_berco():
    """Berço de estase: anel de base com garras curvas em volta do campo,
    pistões, conduítes de luz, coluna e espigão em degraus."""
    k = Kit()
    C, O, L, E, A = "casco", "ouro", "luz", "escuro", "aco"
    k.anel(C, (0, -5.4, 0), 8, 5.6, 4.3, 0.45, ch=0.12, fase=F8)
    k.anel(O, (0, -4.9, 0), 8, 5.5, 4.6, 0.06, fase=F8)
    k.anel(E, (0, -5.9, 0), 8, 5.2, 4.4, 0.1, fase=F8)
    k.revolver(C, [(0.0, -13.3), (0.5, -12.2), (1.1, -9.8), (1.5, -9.6), (1.5, -9.2), (2.3, -7.4), (2.6, -7.2),
                   (2.6, -6.6), (4.4, -5.8), (0.0, -5.8)], 8, fase=F8,
               tags=["b", "b", "q", "b", "b", "q", "b", "b", "b", "b"])
    k.anel(O, (0, -9.4, 0), 8, 1.6, 1.2, 0.1, fase=F8)
    k.anel(L, (0, -7.0, 0), 8, 2.62, 2.2, 0.06, fase=F8)
    for i in range(8):
        a = 2 * math.pi * i / 8 + F8
        d = _dir(a)
        k.lamina(O, d * 2.4 + np.array([0, -7.3, 0]), d * 0.4 + np.array([0, -12.8, 0]), 0.3, 0.2, _tang(a))
    gema_engaste(k, O, L, (0, -13.4, 0), 0.3, (0, -1, 0), garras=4, n=8)
    # quatro garras curvas
    for i in range(4):
        a = 2 * math.pi * i / 4 + math.pi / 4
        d = _dir(a)
        t = _tang(a)
        pts = []
        for j in range(6):
            th = math.radians(-70 + 125 * j / 5)
            pts.append(d * (5.9 * math.cos(th) + 0.2) + np.array([0, 5.9 * math.sin(th) + 0.4, 0]))
        for j in range(5):
            k.viga(C, pts[j], pts[j + 1], 0.75 - j * 0.07, 0.6 - j * 0.05, normal=t, ch=0.12)
            mid = (pts[j] + pts[j + 1]) * 0.5
            nrm = unit(mid - np.array([0, 0.4, 0]))
            k.filete(O if j % 2 == 0 else L, pts[j] + nrm * 0.33, pts[j + 1] + nrm * 0.3, nrm, 0.16 if j % 2 == 0 else 0.07,
                     0.06)
            k.disco(A, pts[j + 1], 8, 0.42 - j * 0.03, 0.42, ch=0.08, R=base_y(t), fase=F8)
        k.lamina(O, pts[-1], pts[-1] - d * 1.6 + np.array([0, -0.9, 0]), 0.4, 0.3, t, ombro=0.2)
        k.pistao(A, O, d * 4.6 + np.array([0, -5.0, 0]), pts[2] - d * 0.4, 0.14)
    return PecaK("berco", k, isolada=True, esc_ao=1.5)


def prisao_campo():
    """Campo de estase facetado do berço (icosaedro subdividido, raio 4,6)."""
    k = Kit()
    t = (1 + 5 ** 0.5) / 2
    V = [unit(v) for v in [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
                           (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]]
    F = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6),
         (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7),
         (9, 8, 1)]
    Vl = list(V)
    meio = {}

    def m(a, b):
        ch_ = (min(a, b), max(a, b))
        if ch_ not in meio:
            Vl.append(unit((np.asarray(Vl[a]) + np.asarray(Vl[b])) * 0.5))
            meio[ch_] = len(Vl) - 1
        return meio[ch_]
    F2 = []
    for (a, b, c) in F:
        ab, bc, ca = m(a, b), m(b, c), m(c, a)
        F2 += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
    _casca_bary(k, "campo", np.array(Vl) * 4.6, F2)
    return PecaK("campo", k, isolada=True)


# =============================================================================
#  PORTAL ANTIGO — segmento do anel (16 por volta, em torno de Z) e destroços
# =============================================================================
def portal_anel():
    """Segmento do anel: arco escalonado de ônix, flanges de ouro nas
    juntas, aduela saliente com runa acesa e gema, filete de luz por
    dentro e dentes voltados para o centro."""
    k = Kit()
    C, O, L, E, A = "casco", "ouro", "luz", "escuro", "aco"
    m = math.radians(11.25)
    arco = (-m * 0.94, m * 0.94, 4)
    k.revolver(C, [(8.85, -1.15), (9.1, -1.42), (10.85, -1.42), (11.38, -0.92), (11.38, 0.92), (10.85, 1.42),
                   (9.1, 1.42), (8.85, 1.15)], 0, R=EIXO_Z, arco=arco, tags=["q", "b", "q", "b", "q", "b", "q", "b"])
    k.revolver(E, [(8.7, -0.55), (8.86, -0.55), (8.86, 0.55), (8.7, 0.55)], 0, R=EIXO_Z, arco=arco)
    k.revolver(L, [(8.66, -0.14), (8.72, -0.14), (8.72, 0.14), (8.66, 0.14)], 0, R=EIXO_Z,
               arco=(-m * 0.85, m * 0.85, 4), sombra=False)
    for s in (-1, 1):
        k.revolver(O, [(8.8, -1.5), (11.45, -1.5), (11.45, 1.5), (8.8, 1.5)], 0, R=EIXO_Z,
                   arco=(s * m * 0.94 - 0.012, s * m * 0.94 + 0.012, 1) if s > 0 else (-m * 0.94 - 0.012, -m * 0.94 + 0.012, 1))
        k.revolver(O, [(10.9, s * 1.42 - 0.04), (11.3, s * 1.42 - 0.04), (11.3, s * 1.42 + 0.04), (10.9, s * 1.42 + 0.04)][::s],
                   0, R=EIXO_Z, arco=arco)
    # aduela (pedra-chave) saliente com runa e gema
    k.bloco(C, (11.55, 0, 0), (0.3, 0.75, 1.1), ch=0.1, cortes=[(unit((1, 0.6, 0)), (0.1, 0.45, 0)),
                                                                 (unit((1, -0.6, 0)), (0.1, -0.45, 0))])
    k.bloco(L, (11.8, 0, -1.11), (0.06, 0.4, 0.01), sombra=False)
    gema_engaste(k, O, L, (11.88, 0, 0), 0.18, (1, 0, 0), garras=4, n=6)
    for s in (-1, 1):
        k.bloco(A, (11.5, s * 1.25, 0), (0.12, 0.2, 0.9), ch=0.03)
        k.parafusos(A, [(11.38 * math.cos(s * 0.1), 11.38 * math.sin(s * 0.1), z) for z in (-0.6, 0.6)], (1, 0, 0), 0.06,
                    0.05)
        # dentes para o centro
        a = s * m * 0.5
        d = np.array([math.cos(a), math.sin(a), 0])
        k.lamina(O, d * 8.8, d * 8.15, 0.42, 0.3, (0, 0, 1), ombro=0.2)
        for z in (-1.43, 1.43):
            k.parafusos(A, [d * 10.0 + np.array([0, 0, z])], (0, 0, np.sign(z)), 0.06, 0.05)
    return PecaK("anel", k, isolada=True, esc_ao=0.8)


def portal_destroco_a():
    """Lasca grande do anel: bloco de ônix partido, aduela de ouro, vigas
    internas expostas e um conduíte de luz rompido."""
    k = Kit()
    C, O, L, E, A = "casco", "ouro", "luz", "escuro", "aco"
    k.bloco(C, (0, 0, 0), (2.9, 1.15, 4.3), ch=0.14,
            cortes=[(unit((0.4, 0.2, -1)), (0, 0, -3.6)), (unit((-0.3, -0.5, 1)), (0, 0, 3.8)),
                    (unit((0.7, 1, 0.2)), (1.8, 0.7, 0)), (unit((-1, 0.3, -0.4)), (-2.4, 0, -2.0))])
    k.bloco(O, (0, 1.12, 0.6), (2.4, 0.12, 2.0), ch=0.05, cortes=[(unit((0.5, 0, -1)), (0, 0, -1.6))])
    k.bloco(E, (0.4, -0.1, -3.9), (1.6, 0.7, 0.3), cortes=[(unit((0.4, 0.2, -1)), (0, 0, 0.1))])
    for (x, y) in ((-0.8, 0.3), (0.6, -0.4), (1.4, 0.4)):
        k.viga(A, (x, y, -3.0), (x + 0.3, y - 0.2, -5.1), 0.22, 0.22, ch=0.04)
    k.filete(L, (-1.5, -0.4, 4.0), (-1.2, -0.5, -3.5), (-1, 0, 0), 0.1, 0.06)
    k.chapa(C, (2.92, 0.0, 0.0), (0, 0, -1), (0, 1, 0), [(-2.5, -0.8), (2.2, -0.8), (2.0, 0.7), (-2.3, 0.6)], 0.12, ch=0.04)
    gema_engaste(k, O, L, (3.05, 0.0, 0.6), 0.2, (1, 0, 0), garras=4, n=6)
    faixa_parafusos(k, A, (3.04, 0.6, -1.6), (3.04, 0.6, 1.8), (1, 0, 0), 5, 0.06, 0.05)
    return PecaK("destroco_a", k, isolada=True, esc_ao=0.8)


def portal_destroco_b():
    """Fragmento de pilar: fuste octogonal partido em ângulo, faixa de ouro
    e ferragens expostas."""
    k = Kit()
    C, O, L, E, A = "casco", "ouro", "luz", "escuro", "aco"
    k.revolver(C, [(0.0, -3.2), (1.05, -3.2), (1.15, -3.05), (1.15, -2.7), (0.95, -2.55), (0.85, 3.0), (0.0, 3.0)], 8,
               fase=F8, tags=["b", "q", "b", "q", "b", "b", "b"])
    k.anel(O, (0, 0.4, 0), 8, 0.98, 0.7, 0.14, ch=0.04, fase=F8)
    k.anel(O, (0, -2.6, 0), 8, 1.18, 0.9, 0.06, fase=F8)
    for i in range(8):
        a = 2 * math.pi * i / 8 + F8
        d = _dir(a)
        if i % 2 == 0:
            k.filete(L, d * 0.86 + np.array([0, -2.2, 0]), d * 0.84 + np.array([0, -0.1, 0]), d, 0.06, 0.02)
    for (x, z) in ((0.3, 0.2), (-0.35, -0.1), (0.0, -0.4)):
        k.viga(A, (x, 2.6, z), (x * 1.4, 3.3, z * 1.3), 0.14, 0.14, ch=0.03)
    return PecaK("destroco_b", k, isolada=True, esc_ao=0.6)


# =============================================================================
#  Registro e saída
# =============================================================================
PECAS = {
    "guarda": lambda: [guarda_corpo(), guarda_asa()],
    "sentinela": lambda: [sentinela_corpo(), sentinela_anel()],
    "torreta": lambda: [torreta_base(), torreta_cabeca()],
    "lanca": lambda: [lanca_corpo()],
    "portal": lambda: [portal_anel(), portal_destroco_a(), portal_destroco_b()],
    "prisao": lambda: [prisao_cela(), prisao_prisioneiro_a(), prisao_prisioneiro_b(), prisao_berco(), prisao_campo()],
    "arauto": lambda: [arauto_casco(), arauto_mascara(), arauto_nucleo(), arauto_asa(), arauto_trombeta(),
                       arauto_gema(), arauto_halo(), arauto_escudo()],
    "trono": lambda: [trono_base(), trono_cadeira_c(), trono_cadeira_l(), trono_coroa(), trono_gaiola(),
                      trono_figura(), trono_cabeca()],
    "cid": lambda: [cid_torre_a(), cid_torre_b(), cid_torre_c(), cid_torre_d(), cid_torre_e(), cid_obelisco(),
                    cid_bloco(), cid_ponte(), cid_muralha(), cid_parede(), cid_arco(), cid_longe_a(), cid_longe_b()],
}


def _salvar_cache(nome, malhas):
    os.makedirs(CACHE, exist_ok=True)
    d = {}
    for no, (V, F, N, C) in malhas.items():
        d[no + "|v"] = V
        d[no + "|f"] = F
        d[no + "|n"] = N
        d[no + "|c"] = C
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
    return {no: (d["v"], d["f"], d["n"], d["c"]) for no, d in out.items()}


def main():
    so = None
    saida = SAIDA
    for a in sys.argv:
        if a.startswith("--so="):
            so = a[5:].split(",")
        if a.startswith("--saida="):
            saida = a[8:]
    t0 = time.time()
    todas = {}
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
    tam = gravar_glb(todas, saida)
    tot = sum(len(x[1]) for x in todas.values())
    print("TOTAL %d triângulos em %d malhas, %.1f MB, %.0fs -> %s" % (tot, len(todas), tam / 1e6, time.time() - t0, saida))


if __name__ == "__main__":
    main()

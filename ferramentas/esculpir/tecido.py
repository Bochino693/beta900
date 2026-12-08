"""
GALÁXIA X — gerador de tecido (capas, saiotes, estandartes).

Tecido não se esculpe bem com volumes: é uma folha fina. Aqui ele é uma
superfície paramétrica (u = largura, v = queda) com dobras que se abrem de
cima para baixo, afastada do corpo por colisão contra o SDF da escultura,
e depois "solidificada" (frente, forro e bainha) — como a capa de um
personagem de cinema.

Cores dos vértices (lidas pelo shader "tecido"):
    R = u   G = v   B = 255 fora / 0 forro   A = oclusão
"""
import math

import numpy as np

import sdf


def _normais_grade(P):
    """Normais de uma grade (nv, nu, 3) por diferenças centrais."""
    du = np.gradient(P, axis=1)
    dv = np.gradient(P, axis=0)
    n = np.cross(dv, du)
    return n / np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-9)


def _suavizar(P, it=2):
    for _ in range(it):
        Q = P.copy()
        Q[1:-1, 1:-1] = (P[1:-1, 1:-1] * 4 + P[:-2, 1:-1] + P[2:, 1:-1] + P[1:-1, :-2] + P[1:-1, 2:]) / 8
        P = Q
    return P


def pano(base, nu, nv, dobras, espessura, colisores=(), folga=0.35, semente=1, fixo_topo=0.06):
    """base(u, v) -> pontos (nv, nu, 3) da superfície sem dobras.
    dobras: lista de (frequência em u, inclinação em v, amplitude, fase)
    colisores: lista de (Modelo, deslocamento, matriz) — o pano é empurrado
    para fora de cada um até a distância 'folga'. Devolve um trimesh."""
    import trimesh
    rng = np.random.default_rng(semente)
    u = np.linspace(0, 1, nu)
    v = np.linspace(0, 1, nv)
    U, V = np.meshgrid(u, v)
    P = base(U, V)
    N = _normais_grade(P)
    # dobras: cristas arredondadas e vales mais fechados, crescendo com a queda
    f = np.zeros_like(U)
    for (fu, inc, amp, fase) in dobras:
        x = 2 * math.pi * (fu * U + inc * V) + fase + rng.uniform(0, 0.3)
        f += amp * np.sign(np.sin(x)) * np.abs(np.sin(x)) ** 0.75
    cresc = np.clip((V - fixo_topo * 0.3) / (1 - fixo_topo * 0.3), 0, 1) ** 0.9
    P = P + N * (f * (0.12 + 0.88 * cresc))[..., None]
    # colisão: empurra para fora do corpo (algumas passadas, com suavização)
    for _ in range(4):
        pts = P.reshape(-1, 3)
        empurro = np.zeros_like(pts)
        for (modelo, desloc, R) in colisores:
            q = (pts - desloc) @ R  # para o referencial do colisor
            d = sdf.avaliar_pontos(modelo, q).min(axis=1)
            falta = folga - d
            sel = falta > 0
            if not sel.any():
                continue
            eps = 0.05
            g = np.zeros((sel.sum(), 3))
            for e in range(3):
                dd = np.zeros(3)
                dd[e] = eps
                g[:, e] = sdf.avaliar_pontos(modelo, q[sel] + dd).min(axis=1) - sdf.avaliar_pontos(modelo, q[sel] - dd).min(axis=1)
            g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
            g = g @ R.T
            empurro[sel] = np.maximum(empurro[sel], 0) + g * falta[sel, None]
        P = P + empurro.reshape(P.shape)
        P = _suavizar(P, 1)
    N = _normais_grade(P)
    # oclusão: vales das dobras e proximidade do corpo escurecem
    lap = np.zeros_like(P)
    lap[1:-1, 1:-1] = (P[:-2, 1:-1] + P[2:, 1:-1] + P[1:-1, :-2] + P[1:-1, 2:]) / 4 - P[1:-1, 1:-1]
    curv = (lap * N).sum(axis=2)
    escala = np.percentile(np.abs(curv), 95) + 1e-9
    ao_fora = np.clip(1.0 - np.clip(curv / escala, 0, 1) * 0.55, 0, 1)
    ao_dentro = np.clip(1.0 - np.clip(-curv / escala, 0, 1) * 0.5, 0, 1)
    perto = np.ones_like(U)
    pts = P.reshape(-1, 3)
    for (modelo, desloc, R) in colisores:
        d = sdf.avaliar_pontos(modelo, (pts - desloc) @ R).min(axis=1).reshape(U.shape)
        perto = np.minimum(perto, np.clip(d / 2.5, 0.25, 1.0))
    ao_dentro = ao_dentro * perto
    ao_fora = ao_fora * (0.75 + 0.25 * np.clip(V * 4, 0, 1))

    # --- montagem: frente (P), forro (P - N*e) e bainha ao redor
    Pi = P - N * espessura
    verts = []
    norms = []
    cores = []
    faces = []

    def grade(Pg, Ng, lado, ao, inverter):
        base_i = sum(len(x) for x in verts)
        verts.append(Pg.reshape(-1, 3))
        norms.append(Ng.reshape(-1, 3))
        c = np.zeros((nv * nu, 4))
        c[:, 0] = U.ravel()
        c[:, 1] = V.ravel()
        c[:, 2] = lado
        c[:, 3] = ao.ravel()
        cores.append(c)
        idx = np.arange(nv * nu).reshape(nv, nu) + base_i
        a = idx[:-1, :-1].ravel()
        b = idx[:-1, 1:].ravel()
        c_ = idx[1:, :-1].ravel()
        d = idx[1:, 1:].ravel()
        if inverter:
            faces.append(np.stack([a, b, c_], 1))
            faces.append(np.stack([b, d, c_], 1))
        else:
            faces.append(np.stack([a, c_, b], 1))
            faces.append(np.stack([b, c_, d], 1))

    grade(P, N, 1.0, ao_fora, False)
    grade(Pi, -N, 0.0, ao_dentro, True)
    # bainha: contorno da grade (topo, direita, base, esquerda)
    contorno = ([(0, i) for i in range(nu)] + [(j, nu - 1) for j in range(1, nv)] +
                [(nv - 1, i) for i in range(nu - 2, -1, -1)] + [(j, 0) for j in range(nv - 2, 0, -1)])
    contorno.append(contorno[0])
    base_i = sum(len(x) for x in verts)
    vb, nb, cb = [], [], []
    for k, (j, i) in enumerate(contorno):
        # normal da bainha: para fora da folha, no plano dela
        if k + 1 < len(contorno):
            j2, i2 = contorno[k + 1]
        else:
            j2, i2 = contorno[1]
        t = P[j2, i2] - P[j, i]
        nb_ = np.cross(t, N[j, i])
        nb_ /= max(np.linalg.norm(nb_), 1e-9)
        for (pp, lado) in ((P[j, i], 1.0), (Pi[j, i], 0.0)):
            vb.append(pp)
            nb.append(nb_)
            cb.append((U[j, i], V[j, i], 1.0, 0.85))
    vb = np.array(vb)
    verts.append(vb)
    norms.append(np.array(nb))
    cores.append(np.array(cb))
    fb = []
    for k in range(len(contorno) - 1):
        a = base_i + 2 * k
        fb.append((a, a + 2, a + 1))
        fb.append((a + 1, a + 2, a + 3))
    faces.append(np.array(fb))
    V_ = np.concatenate(verts)
    F_ = np.concatenate(faces)
    N_ = np.concatenate(norms)
    C_ = (np.clip(np.concatenate(cores), 0, 1) * 255).astype(np.uint8)
    m = trimesh.Trimesh(V_, F_, process=False)
    # garante faces para fora (o volume do pano tem que ser positivo)
    if m.volume < 0:
        m.invert()
    m.vertex_normals = N_
    m.visual.vertex_colors = C_
    return m

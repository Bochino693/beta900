"""
GALÁXIA X — extração de malha por DUAL CONTOURING (arestas vivas).

O marching cubes + suavização Taubin arredonda toda quina: nenhum vértice
fica sobre a aresta real do SDF, então chanfros, placas, frisos e cortes viram
"sabonete". O dual contouring põe UM vértice por célula da grade, no ponto que
minimiza a distância aos planos tangentes (QEF) tirados dos cruzamentos das
arestas da grade com a superfície — o vértice cai exatamente na quina/vinco.

Uso (mesmo volume que já vai para o marching cubes):

    from dc import dual_contouring
    verts, faces = dual_contouring(vol, origem, passo, gradiente)

  vol       : array (nx, ny, nz) com o SDF (negativo = dentro). Feche as bordas
              com np.pad(vol, 1, constant_values=1.0) como já se faz no MC.
  origem    : posição no mundo do índice (0, 0, 0) do vol (já descontado o pad).
  passo     : tamanho da célula.
  gradiente : f(pts (n,3)) -> normais (n,3) exatas do SDF (diferença central no
              próprio campo). Se None, usa a diferença na grade (pior nas quinas).
  reg       : puxa o vértice para o centro de massa nas direções sem informação
              (faces planas) — evita vértices "fugindo" pela superfície.

Depois: trimesh.Trimesh(verts, faces), SEM Taubin (ou 1 iteração no máximo),
redução com pyfqmr normalmente, e normais separadas por ângulo
(trimesh.graph.smooth_shade(m, angle=radians(30..40))) para a quina aparecer
na luz. Em pele/orgânico a superfície continua lisa onde o SDF é liso.
"""
import numpy as np


def _grad_grade(vol, origem, passo, pts):
    """Gradiente por diferença central na grade (trilinear) — reserva."""
    p = (pts - origem) / passo
    i = np.clip(np.floor(p).astype(int), 1, np.array(vol.shape) - 3)
    g = np.zeros_like(pts)
    for e in range(3):
        d = np.zeros(3, int)
        d[e] = 1
        a = vol[i[:, 0] + d[0], i[:, 1] + d[1], i[:, 2] + d[2]]
        b = vol[i[:, 0] - d[0], i[:, 1] - d[1], i[:, 2] - d[2]]
        g[:, e] = a - b
    n = np.linalg.norm(g, axis=1, keepdims=True)
    return g / np.maximum(n, 1e-12)


def dual_contouring(vol, origem, passo, gradiente=None, reg=0.06, margem=0.0):
    vol = np.asarray(vol)
    origem = np.asarray(origem, float)
    nx, ny, nz = vol.shape
    cy, cz = ny - 1, nz - 1
    dentro = vol < 0.0

    # --- 1. cruzamentos nas arestas da grade, por eixo --------------------------
    eixos = []
    for eixo in range(3):
        if eixo == 0:
            troca = dentro[:-1, :, :] != dentro[1:, :, :]
        elif eixo == 1:
            troca = dentro[:, :-1, :] != dentro[:, 1:, :]
        else:
            troca = dentro[:, :, :-1] != dentro[:, :, 1:]
        i, j, k = np.nonzero(troca)
        a = vol[i, j, k]
        d = [0, 0, 0]
        d[eixo] = 1
        b = vol[i + d[0], j + d[1], k + d[2]]
        t = np.clip(a / (a - b), 0.0, 1.0)
        idx = np.stack([i, j, k], 1).astype(float)
        idx[:, eixo] += t
        p = origem + idx * passo
        sinal = dentro[i, j, k]  # True: dentro no lado de baixo -> normal para +eixo
        eixos.append((i, j, k, p, sinal))
    todos = np.concatenate([e[3] for e in eixos]) if eixos else np.zeros((0, 3))
    if len(todos) == 0:
        return np.zeros((0, 3)), np.zeros((0, 3), int)
    if gradiente is None:
        nrm_todos = _grad_grade(vol, origem, passo, todos)
    else:
        nrm_todos = np.asarray(gradiente(todos), float)
        bad = ~np.isfinite(nrm_todos).all(axis=1) | (np.linalg.norm(nrm_todos, axis=1) < 1e-6)
        if bad.any():
            nrm_todos[bad] = _grad_grade(vol, origem, passo, todos[bad])
        nrm_todos /= np.maximum(np.linalg.norm(nrm_todos, axis=1, keepdims=True), 1e-12)
    ofs = 0
    dados = []
    for (i, j, k, p, sinal), eixo in zip(eixos, range(3)):
        n = nrm_todos[ofs:ofs + len(p)]
        ofs += len(p)
        dados.append((i, j, k, p, n, sinal, eixo))

    # --- 2. células vizinhas de cada aresta ------------------------------------
    # aresta no eixo X em (i,j,k) toca as células (i, j-1+a, k-1+b), a,b em {0,1}
    def vizinhas(i, j, k, eixo):
        out = []
        for a in (0, 1):
            for b in (0, 1):
                ci, cj, ck = i.copy(), j.copy(), k.copy()
                if eixo == 0:
                    cj = j - 1 + a
                    ck = k - 1 + b
                elif eixo == 1:
                    ck = k - 1 + a
                    ci = i - 1 + b
                else:
                    ci = i - 1 + a
                    cj = j - 1 + b
                ok = (ci >= 0) & (ci < nx - 1) & (cj >= 0) & (cj < cy) & (ck >= 0) & (ck < cz)
                out.append(((ci * cy + cj) * cz + ck, ok, a, b))
        return out

    ids = []
    for (i, j, k, p, n, sinal, eixo) in dados:
        for cid, ok, a, b in vizinhas(i, j, k, eixo):
            ids.append(cid[ok])
    ativas = np.unique(np.concatenate(ids))
    na = len(ativas)

    # --- 3. acumula a QEF por célula (AtA, Atb, centro de massa) ------------------
    acc = np.zeros((na, 13))  # 6 AtA (sup.), 3 Atb, 3 massa, 1 contagem
    for (i, j, k, p, n, sinal, eixo) in dados:
        d = (n * p).sum(axis=1)
        comps = [n[:, 0] * n[:, 0], n[:, 0] * n[:, 1], n[:, 0] * n[:, 2], n[:, 1] * n[:, 1], n[:, 1] * n[:, 2], n[:, 2] * n[:, 2],
                 n[:, 0] * d, n[:, 1] * d, n[:, 2] * d, p[:, 0], p[:, 1], p[:, 2], np.ones(len(p))]
        for cid, ok, a, b in vizinhas(i, j, k, eixo):
            inv = np.searchsorted(ativas, cid[ok])
            for c in range(13):
                acc[:, c] += np.bincount(inv, weights=comps[c][ok], minlength=na)
    cont = acc[:, 12:13]
    massa = acc[:, 9:12] / np.maximum(cont, 1.0)
    A = np.empty((na, 3, 3))
    A[:, 0, 0] = acc[:, 0]; A[:, 0, 1] = acc[:, 1]; A[:, 0, 2] = acc[:, 2]
    A[:, 1, 0] = acc[:, 1]; A[:, 1, 1] = acc[:, 3]; A[:, 1, 2] = acc[:, 4]
    A[:, 2, 0] = acc[:, 2]; A[:, 2, 1] = acc[:, 4]; A[:, 2, 2] = acc[:, 5]
    lam = reg * cont[:, 0]
    # resolve em torno do centro de massa (numericamente estável)
    rhs = acc[:, 6:9] - np.einsum("nij,nj->ni", A, massa)
    A[:, 0, 0] += lam; A[:, 1, 1] += lam; A[:, 2, 2] += lam
    x = massa + np.linalg.solve(A, rhs[:, :, None])[:, :, 0]
    # prende o vértice dentro da própria célula (com margem opcional)
    ci = ativas // (cy * cz)
    cj = (ativas // cz) % cy
    ck = ativas % cz
    cmin = origem + np.stack([ci, cj, ck], 1) * passo - margem * passo
    x = np.clip(x, cmin, cmin + passo * (1.0 + 2.0 * margem))

    # --- 4. um quad por aresta com troca de sinal -------------------------------
    faces = []
    for (i, j, k, p, n, sinal, eixo) in dados:
        viz = vizinhas(i, j, k, eixo)
        ok = viz[0][1] & viz[1][1] & viz[2][1] & viz[3][1]
        # ordem (a,b): (0,0) (1,0) (1,1) (0,1) -> normal para +eixo
        q = np.stack([np.searchsorted(ativas, viz[0][0][ok]), np.searchsorted(ativas, viz[2][0][ok]),
                      np.searchsorted(ativas, viz[3][0][ok]), np.searchsorted(ativas, viz[1][0][ok])], 1)
        s = sinal[ok]
        q[~s] = q[~s][:, ::-1]
        # divide pela diagonal mais curta
        d02 = np.linalg.norm(x[q[:, 0]] - x[q[:, 2]], axis=1)
        d13 = np.linalg.norm(x[q[:, 1]] - x[q[:, 3]], axis=1)
        curta = d02 <= d13
        t1 = np.where(curta[:, None], q[:, [0, 1, 2]], q[:, [0, 1, 3]])
        t2 = np.where(curta[:, None], q[:, [0, 2, 3]], q[:, [1, 2, 3]])
        faces.append(t1)
        faces.append(t2)
    faces = np.concatenate(faces).astype(np.int64)
    return x, faces

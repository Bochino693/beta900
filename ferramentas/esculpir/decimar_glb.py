"""Reduz os triângulos de um .glb esculpido, mantendo nomes dos nós,
oclusão gravada nas cores de vértice e as normais originais.

uso: python3 decimar_glb.py entrada.glb saida.glb FATOR [MINIMO] [peca=fator ...]
  FATOR  fração de triângulos que fica (ex.: 0.25)
  MINIMO nenhuma malha fica abaixo disso (padrão 1500)
  peca=fator  fator próprio para nós que começam com "peca"
"""
import sys

import numpy as np
import pyfqmr
import trimesh
from scipy.spatial import cKDTree


def decimar(m, alvo):
    s = pyfqmr.Simplify()
    s.setMesh(np.asarray(m.vertices, np.float64), np.asarray(m.faces, np.int32))
    s.simplify_mesh(target_count=int(alvo), aggressiveness=5, preserve_border=True, verbose=False)
    vv, ff, _ = s.getMesh()
    novo = trimesh.Trimesh(vv, ff, process=True)
    # cores e normais vêm do vértice original mais próximo
    arvore = cKDTree(np.asarray(m.vertices))
    _, idx = arvore.query(novo.vertices)
    cores = np.asarray(m.visual.vertex_colors)
    if len(cores) == len(m.vertices):
        novo.visual.vertex_colors = cores[idx]
    n_orig = np.asarray(m.vertex_normals)[idx]
    n_novo = np.asarray(novo.vertex_normals)
    concorda = (n_orig * n_novo).sum(axis=1) > 0.5
    n = np.where(concorda[:, None], n_orig, n_novo)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    novo.vertex_normals = n
    return novo


def main():
    entrada, saida, fator = sys.argv[1], sys.argv[2], float(sys.argv[3])
    minimo = 1500
    especiais = {}
    for a in sys.argv[4:]:
        if "=" in a:
            k, v = a.split("=", 1)
            especiais[k] = float(v)
        else:
            minimo = int(a)
    cena = trimesh.load(entrada, force="scene", process=False)
    saida_malhas = {}
    antes = depois = 0
    for no in cena.graph.nodes_geometry:
        tf, geom = cena.graph[no]
        m = cena.geometry[geom]
        if not isinstance(m, trimesh.Trimesh):
            continue
        f = fator
        for k, v in especiais.items():
            if no.startswith(k):
                f = v
        n = len(m.faces)
        alvo = max(minimo, int(n * f))
        novo = decimar(m, alvo) if alvo < n * 0.95 else m
        if not np.allclose(tf, np.eye(4)):
            novo.apply_transform(tf)
        saida_malhas[no] = novo
        antes += n
        depois += len(novo.faces)
        print("  %-40s %7d -> %7d" % (no, n, len(novo.faces)))
    cena2 = trimesh.Scene()
    for no, m in saida_malhas.items():
        cena2.add_geometry(m, node_name=no, geom_name=no)
    cena2.export(saida)
    print("TOTAL %d -> %d triângulos -> %s" % (antes, depois, saida))


if __name__ == "__main__":
    main()

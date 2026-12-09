"""
GALÁXIA X — medição do áudio gerado (já que não dá para ouvir, medimos):
pico de amostra e true peak, DC, loudness (LUFS), costura do loop, correlação
estéreo e uma imagem com espectrograma + forma de onda.
"""
from __future__ import annotations

import math

import numpy as np
from PIL import Image, ImageDraw

import dsp
from dsp import SR


def costura(x: np.ndarray, inicio_loop: int) -> float:
    """Salto na emenda fim -> início do loop dividido pelo percentil 99 dos saltos
    naturais entre amostras vizinhas ali perto (<1 = imperceptível; >>2 = clique)."""
    # compara o salto da emenda com os saltos naturais do próprio trecho
    trecho = np.concatenate([x[:, -SR // 2:], x[:, inicio_loop:inicio_loop + SR // 2]], axis=1)
    d = np.abs(np.diff(trecho, axis=1))
    ref = np.percentile(d, 99) + 1e-9
    salto = np.abs(x[:, inicio_loop] - x[:, -1])
    return float(np.max(salto) / ref)


def relatorio(x: np.ndarray, inicio_loop: int | None = None) -> dict:
    r = {
        "dur": x.shape[1] / SR,
        "pico": dsp.para_db(float(np.max(np.abs(x)))),
        "true_peak": dsp.pico_verdadeiro(x) if x.shape[1] < SR * 400 else 0.0,
        "dc": float(np.max(np.abs(x.mean(axis=1)))),
        "lufs": dsp.loudness(x),
        "corr": float(np.corrcoef(x[0], x[1])[0, 1]) if np.std(x[1]) > 0 else 1.0,
    }
    if inicio_loop is not None:
        r["costura"] = costura(x, inicio_loop)
    return r


def _cor(v: np.ndarray) -> np.ndarray:
    """Mapa de cores (preto -> roxo -> laranja -> amarelo -> branco)."""
    pts = np.array([[0, 0, 0], [40, 10, 90], [150, 30, 120], [240, 110, 40], [255, 220, 80], [255, 255, 255]], float)
    pos = np.clip(v, 0, 1) * (len(pts) - 1)
    i = np.minimum(pos.astype(int), len(pts) - 2)
    fr = (pos - i)[..., None]
    return (pts[i] * (1 - fr) + pts[i + 1] * fr).astype(np.uint8)


def imagem(x: np.ndarray, caminho: str, titulo: str = "", largura: int = 1400, altura_esp: int = 360) -> None:
    mono = (x[0] + x[1]) * 0.5
    n = mono.shape[0]
    jan = 4096
    hop = max(256, (n - jan) // largura)
    idx = np.arange(0, max(1, n - jan), hop)[:largura]
    w = np.hanning(jan)
    quadros = np.stack([mono[i:i + jan] * w for i in idx])
    S = np.abs(np.fft.rfft(quadros, axis=1)) + 1e-9
    Sdb = 20 * np.log10(S / (jan / 4))
    freqs = np.fft.rfftfreq(jan, 1 / SR)
    fl = np.geomspace(25, 20000, altura_esp)
    linhas = np.searchsorted(freqs, fl).clip(0, len(freqs) - 1)
    img = Sdb[:, linhas].T[::-1]
    v = (img + 100) / 100
    esp = _cor(v)
    # forma de onda
    alt_onda = 120
    onda = np.zeros((alt_onda, len(idx), 3), np.uint8) + 12
    for c, i in enumerate(idx):
        seg = mono[i:i + hop]
        if seg.size == 0:
            continue
        lo, hi = max(-1.0, seg.min()), min(1.0, seg.max())
        a = int((1 - (hi + 1) / 2) * (alt_onda - 1))
        b = int((1 - (lo + 1) / 2) * (alt_onda - 1))
        onda[a:b + 1, c] = (120, 200, 255)
    onda[alt_onda // 2, :] = (60, 60, 60)
    lim = int((1 - (dsp.db(-1.0) + 1) / 2) * (alt_onda - 1))
    onda[lim, :] = (200, 40, 40)
    tudo = np.concatenate([esp, onda], axis=0)
    im = Image.fromarray(tudo)
    d = ImageDraw.Draw(im)
    d.text((6, 4), titulo, fill=(255, 255, 255))
    for f in (50, 100, 200, 500, 1000, 2000, 5000, 10000):
        y = altura_esp - 1 - int(np.searchsorted(fl, f))
        d.line([(0, y), (12, y)], fill=(200, 200, 200))
        d.text((14, y - 6), f"{f if f < 1000 else str(f // 1000) + 'k'}", fill=(200, 200, 200))
    seg_total = n / SR
    for s in range(0, int(seg_total) + 1, 10):
        xpix = int(s * SR / hop)
        if xpix < im.width:
            d.line([(xpix, altura_esp), (xpix, altura_esp + 8)], fill=(255, 255, 255))
    im.save(caminho)


def espectro_medio(x: np.ndarray) -> dict:
    """Energia por banda (dB relativos) — para ver o equilíbrio tonal."""
    mono = (x[0] + x[1]) * 0.5
    bandas = [(20, 60), (60, 150), (150, 400), (400, 1000), (1000, 2500), (2500, 6000), (6000, 12000), (12000, 20000)]
    S = np.abs(np.fft.rfft(mono[: min(len(mono), SR * 60)])) ** 2
    fr = np.fft.rfftfreq(min(len(mono), SR * 60), 1 / SR)
    tot = S.sum()
    return {f"{a}-{b}": round(10 * math.log10(S[(fr >= a) & (fr < b)].sum() / tot + 1e-12), 1) for a, b in bandas}

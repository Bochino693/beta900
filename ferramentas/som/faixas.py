"""
GALÁXIA X — as músicas. Cada função monta uma Faixa (partitura + mixagem).

O tema da TEG (TEMA_A "chamado" e TEMA_B "resposta", em composicao.py) volta
em quase todas: heroico no título, maravilhado no mapa, aquático em Nerídia,
na flauta da selva, distorcido em Ferrum, frígio no deserto, cristalino em
Cristalis e, no fim, em maior, triunfal.
"""
from __future__ import annotations

import instrumentos as I
from composicao import Escala, Faixa, TEMA_A, TEMA_B, TEMA_CHAMADO, nm, tema

FAIXAS = {}


def faixa(fn):
    FAIXAS[fn.__name__] = fn
    return fn


# -----------------------------------------------------------------------------
#  Partes comuns da orquestra híbrida
# -----------------------------------------------------------------------------
def orquestra(f: Faixa, n=1.0):
    """Cria o naipe padrão (o 'n' desloca todos os níveis)."""
    d = 0.0 if n == 1.0 else n
    f.parte("cordas", I.Cordas(ataque=0.45, soltura=1.2), nivel=-22 + d, sala=0.35, hp=90)
    f.parte("violinos", I.Cordas(ataque=0.18, soltura=0.8, brilho=0.75, camadas=2), nivel=-21 + d, sala=0.4, hp=220)
    f.parte("spiccato", I.Cordas(ataque=0.006, soltura=0.15, decaimento=0.12, sustain=0.2, brilho=0.6),
            nivel=-23 + d, sala=0.25, camara=0.25, hp=80)
    f.parte("contrabaixo", I.Cordas(ataque=0.2, soltura=1.0, brilho=0.25), nivel=-24 + d, sala=0.2, hp=35)
    f.parte("trompas", I.Metais("trompa"), nivel=-19 + d, sala=0.4, hp=70)
    f.parte("trompetes", I.Metais("trompete", brilho=0.7), nivel=-20 + d, sala=0.35, hp=150)
    f.parte("trombones", I.Metais("trombone"), nivel=-23 + d, sala=0.3, hp=50)
    f.parte("coro", I.Coro("soprano", "a"), nivel=-24 + d, sala=0.5, hp=180)
    f.parte("coro_grave", I.Coro("baixo", "o", vozes=3), nivel=-25 + d, sala=0.45, hp=70)
    f.parte("sub", I.Baixo("sub", soltura=0.4), nivel=-28 + d, sala=0.0)
    f.parte("taiko", I.Percussao("taiko", f=58), nivel=-21 + d, sala=0.25, camara=0.35, chave=True)
    f.parte("taiko_alto", I.Percussao("taiko", f=96), nivel=-25 + d, sala=0.25, camara=0.35, pan=0.3)
    f.parte("caixa", I.Percussao("caixa", decai=0.12), nivel=-29 + d, camara=0.35, sala=0.15, pan=-0.15)
    f.parte("timpano", I.Percussao("timpano"), nivel=-21 + d, sala=0.35)
    f.parte("prato", I.Percussao("prato"), nivel=-27 + d, sala=0.3)
    f.parte("braam", I.Percussao("braam"), nivel=-20 + d, sala=0.3)
    f.parte("riser", I.Percussao("riser"), nivel=-27 + d, sala=0.3)
    f.parte("reverso", I.Percussao("reverso"), nivel=-27 + d, sala=0.2)


def ostinato(f: Faixa, parte, compasso, prog, sub=0.5, centro=53, vel=0.7, padrao=(0, 0, 2, 0, 1, 0, 2, 0)):
    f.arpejo(parte, compasso, prog, padrao=padrao, sub=sub, centro=centro, vel=vel, n=3, legato=0.8,
             acentos=(1.0, 0.7, 0.85, 0.7))


def raizes(f: Faixa, compasso, prog, vel=0.8, sub=True, contrabaixo=True, oitava=2):
    if contrabaixo:
        f.baixo("contrabaixo", compasso, prog, "x...............", oitava=oitava, vel=vel, legato=1.0)
    if sub:
        f.baixo("sub", compasso, prog, "x...............", oitava=oitava - 1, vel=vel, legato=1.0)


def timpanos_nas_trocas(f: Faixa, compasso, prog, vel=0.8):
    from composicao import Acorde, expandir
    for pos, nome, d in expandir(prog):
        if nome:
            ac = Acorde(nome)
            alt = ac.baixo(2)
            if alt > nm("A2"):
                alt -= 12
            f.nota("timpano", compasso + pos, 0, 1, alt, vel)


# =============================================================================
#  TÍTULO — "O Tema da TEG" (Ré menor, 96 bpm)
# =============================================================================
@faixa
def titulo():
    f = Faixa("titulo", bpm=96, compassos=40, intro=4, reverb=(3.2, 0.03, 0.5), semente=11)
    E = Escala("D4", "eolio")
    orquestra(f)
    f.parte("celesta", I.FM("celesta"), nivel=-27, sala=0.5, eco=0.3)
    f.parte("piano", I.Piano(), nivel=-24, sala=0.35)

    # --- introdução: pedal de Ré, coro grave crescendo, rufar e subida
    f.nota("sub", -4, 0, 16, "D1", 0.7)
    f.nota("contrabaixo", -4, 0, 16, "D2", 0.6)
    f.acordes("coro_grave", -4, ["D5", "D5"], dur_comp=2, n=2, centro=50, vel=0.55)
    f.acordes("cordas", -3, ["Dm", "Bb/D", "Dm"], n=4, centro=60, vel=0.45, aberto=True)
    f.frase("celesta", -3, tema(E, TEMA_CHAMADO, oitava=1), vel=0.6)
    f.frase("celesta", -2, tema(E, TEMA_CHAMADO, oitava=1), vel=0.5, transp=0, tempo0=0)
    f.rufo("timpano", -2, 0, 8, "D2", 0.15, 0.9, densidade=6)
    f.nota("riser", -2, 0, 8, None, 0.8)
    f.nota("reverso", -1, 2, 2, None, 0.8)

    A = ["Dm", "Bb", "C", "Dm"]
    B1 = ["Dm", "Bb", "F", "C"]
    B2 = ["Dm", "Bb", ("Gm", 0.5), ("C", 0.5), "Dm"]
    C = ["Bb", "F", "C", "Dm", "Bb", "F", "Gm", "A"]
    E1 = ["Dm", "Bb", "C", "Dm", "Gm", "Bb", "C", "A"]

    # --- A (0-7): ostinato, trompas com o tema
    f.nota("braam", 0, 0, 6, "D1", 0.9)
    f.nota("prato", 0, 0, 4, None, 0.8)
    for c0 in (0, 4):
        ostinato(f, "spiccato", c0, A, vel=0.65 if c0 == 0 else 0.75)
        raizes(f, c0, A, 0.75)
        timpanos_nas_trocas(f, c0, A, 0.75)
        f.acordes("cordas", c0, A, n=4, centro=62, vel=0.45 if c0 == 0 else 0.55, aberto=True)
        f.acordes("coro_grave", c0, A, n=3, centro=52, vel=0.5)
    f.frase("trompas", 0, tema(E, TEMA_A), vel=0.75)
    f.frase("trompas", 4, tema(E, TEMA_A), vel=0.85)
    f.frase("trombones", 4, tema(E, TEMA_A, oitava=-1), vel=0.7)
    f.ritmo("taiko", 4, "X.......x..x....", 4, vel=0.85)
    f.ritmo("taiko_alto", 4, "....x.......x.xx", 4, vel=0.6)

    # --- B (8-15): trompetes com a resposta, coro e percussão cheia
    f.nota("prato", 8, 0, 4, None, 0.9)
    f.nota("braam", 8, 0, 4, "D1", 0.6)
    for c0, prog in ((8, B1), (12, B2)):
        ostinato(f, "spiccato", c0, prog, sub=0.25, vel=0.62, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        raizes(f, c0, prog, 0.85)
        timpanos_nas_trocas(f, c0, prog, 0.85)
        f.acordes("cordas", c0, prog, n=4, centro=64, vel=0.65, aberto=True)
        f.acordes("coro", c0, prog, n=3, centro=69, vel=0.7)
        f.acordes("trombones", c0, prog, n=3, centro=52, vel=0.6, ritmo="X.....x.x.......")
        f.ritmo("taiko", c0, "X.......x..x..x.", 4, vel=0.95)
        f.ritmo("taiko_alto", c0, "....X..x....X.xx", 4, vel=0.7)
        f.ritmo("caixa", c0, "--x-----x---x-x-", 4, vel=0.6)
    f.frase("trompetes", 8, tema(E, TEMA_B, oitava=0), vel=0.85)
    f.frase("trompas", 8, tema(E, TEMA_B, oitava=-1), vel=0.8)
    f.frase("trompetes", 12, tema(E, TEMA_B, oitava=0), vel=0.9)
    f.frase("violinos", 12, tema(E, TEMA_B, oitava=1), vel=0.7)
    f.nota("prato", 12, 0, 4, None, 0.8)
    f.nota("reverso", 15, 2, 2, None, 0.6)

    # --- C (16-23): ponte, piano e trompa solo — esperança
    ponte = [("D5", 2), ("C5", 1), ("Bb4", 1), ("A4", 3), ("F4", 1), ("G4", 1.5), ("A4", 0.5), ("Bb4", 1), ("C5", 1),
             ("A4", 4), ("D5", 1.5), ("F5", 0.5), ("F5", 2), ("E5", 0.5), ("F5", 0.5), ("G5", 1), ("F5", 1), ("C5", 1),
             ("D5", 1.5), ("Bb4", 0.5), ("A4", 1), ("G4", 1), ("A4", 2), ("C#5", 2)]
    f.frase("trompas", 16, ponte, vel=0.7, transp=-12)
    f.frase("celesta", 20, ponte[12:], vel=0.5, transp=0)
    f.arpejo("piano", 16, C, padrao=(0, 1, 2, 3, 4, 3, 2, 1), sub=0.5, centro=60, vel=0.55, n=4, legato=1.6)
    f.acordes("cordas", 16, C, n=4, centro=62, vel=0.45, aberto=True)
    f.baixo("contrabaixo", 16, C, "x.......x.......", oitava=2, vel=0.6, legato=1.0)
    f.baixo("sub", 16, C, "x...............", oitava=1, vel=0.55, legato=1.0)
    f.ritmo("taiko", 16, "X...............", 6, vel=0.6)
    f.acordes("coro_grave", 20, C[4:], n=3, centro=52, vel=0.45)
    f.rufo("timpano", 22, 0, 8, "A1", 0.2, 1.0, densidade=6)
    f.nota("riser", 22, 0, 8, None, 0.9)
    f.ritmo("taiko", 22, "X...x...X.x.x.xx", 1, vel=0.7)
    f.ritmo("taiko", 23, "X.x.X.x.XxXxXXXX", 1, vel=0.85)
    f.nota("reverso", 23, 2, 2, None, 0.8)

    # --- D (24-31): clímax — tema nos violinos e trompas, coro cheio
    f.nota("braam", 24, 0, 6, "D1", 1.0)
    f.nota("prato", 24, 0, 4, None, 1.0)
    D2 = B1
    for c0, prog in ((24, A), (28, D2)):
        ostinato(f, "spiccato", c0, prog, sub=0.25, vel=0.7, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 2))
        raizes(f, c0, prog, 0.9)
        timpanos_nas_trocas(f, c0, prog, 0.95)
        f.acordes("cordas", c0, prog, n=4, centro=60, vel=0.7, aberto=True)
        f.acordes("coro", c0, prog, n=4, centro=67, vel=0.8)
        f.acordes("coro_grave", c0, prog, n=3, centro=52, vel=0.65)
        f.acordes("trombones", c0, prog, n=3, centro=52, vel=0.7, ritmo="X.....x.x...x...")
        f.ritmo("taiko", c0, "X.....x.X..x..x.", 4, vel=1.0)
        f.ritmo("taiko_alto", c0, "..x.X..x..x.X.xx", 4, vel=0.75)
        f.ritmo("caixa", c0, "--x-x---x-x-x-xx", 4, vel=0.65)
    f.frase("violinos", 24, tema(E, TEMA_A, oitava=1), vel=0.85)
    f.frase("trompas", 24, tema(E, TEMA_A), vel=0.95)
    f.frase("trompetes", 24, [("A4", 4), ("Bb4", 4), ("C5", 4), ("D5", 4)], vel=0.7)
    f.frase("trompetes", 28, tema(E, TEMA_B), vel=1.0)
    f.frase("violinos", 28, tema(E, TEMA_B, oitava=1), vel=0.85)
    f.frase("trompas", 28, tema(E, TEMA_B, oitava=-1), vel=0.85)
    f.nota("prato", 28, 0, 4, None, 0.9)

    # --- E (32-39): respiro e volta — chamados distantes, rufar para o loop
    ostinato(f, "spiccato", 32, E1, vel=0.6)
    raizes(f, 32, E1, 0.7)
    f.acordes("cordas", 32, E1, n=4, centro=62, vel=0.5, aberto=True)
    f.acordes("coro_grave", 32, E1, n=3, centro=52, vel=0.5)
    f.frase("trompas", 32, tema(E, TEMA_CHAMADO), vel=0.6)
    f.frase("trompas", 34, tema(E, TEMA_CHAMADO, transp=0), vel=0.65)
    f.frase("celesta", 33, tema(E, TEMA_CHAMADO, oitava=1), vel=0.45)
    f.ritmo("taiko", 32, "X.......x.......", 6, vel=0.7)
    timpanos_nas_trocas(f, 32, E1[:6], 0.6)
    f.rufo("timpano", 38, 0, 8, "A1", 0.2, 1.0, densidade=6)
    f.nota("riser", 38, 0, 8, None, 0.8)
    f.ritmo("taiko", 39, "X.x.X.x.XxXxXXXX", 1, vel=0.8)
    f.nota("reverso", 39, 2, 2, None, 0.8)
    f.frase("trompetes", 39, [("A4", 1), ("C#5", 1), ("E5", 2)], vel=0.75)
    return f


def bateria_eletronica(f: Faixa, n=0.0, grave=50.0):
    f.parte("bumbo", I.Percussao("bumbo", grave=grave, ini=170.0, decai=0.3, drive=2.0, clique=0.6),
            nivel=-19 + n, sala=0.0, camara=0.1, chave=True)
    f.parte("caixa_el", I.Percussao("caixa", decai=0.15, corpo=0.7, ruido=1.0), nivel=-22 + n, sala=0.2, camara=0.25)
    f.parte("palma", I.Percussao("palma"), nivel=-27 + n, sala=0.25, camara=0.2)
    f.parte("chimbal", I.Percussao("chimbal", decai=0.04), nivel=-29 + n, sala=0.05, pan=0.2)
    f.parte("chimbal_ab", I.Percussao("chimbal_aberto"), nivel=-30 + n, sala=0.1, pan=0.25)
    f.parte("tons", I.Percussao("taiko", f=120), nivel=-25 + n, sala=0.2, camara=0.3)


# =============================================================================
#  MAPA DA GALÁXIA — "Mar de Estrelas" (Mi lídio, 76 bpm): calmo e maravilhado
# =============================================================================
@faixa
def mapa():
    f = Faixa("mapa", bpm=76, compassos=36, intro=0, reverb=(4.5, 0.04, 0.65), semente=21, eco_tempos=(0.75, 1.0),
              eco_fb=0.42)
    E = Escala("E4", "lidio")
    f.parte("vidro", I.PadVidro(ataque=2.0, soltura=3.0, brilho=0.7), nivel=-24, sala=0.5, chorus=(0.2, 3.0, 0.4))
    f.parte("pad", I.PadAnalogico(ataque=2.5, soltura=3.0, corte=1100.0, movimento=0.35), nivel=-25, sala=0.4, hp=120)
    f.parte("celesta", I.FM("celesta", brilho=0.9), nivel=-25, sala=0.45, eco=0.45)
    f.parte("sinos", I.FM("vidro", brilho=0.8), nivel=-28, sala=0.6, eco=0.35)
    f.parte("piano", I.Piano(brilho=0.55, soltura=0.8), nivel=-25, sala=0.5, eco=0.15)
    f.parte("coro", I.Coro("soprano", "o", ataque=1.2, soltura=2.0), nivel=-26, sala=0.6, hp=200)
    f.parte("violinos", I.Cordas(ataque=0.6, soltura=1.5, brilho=0.6), nivel=-23, sala=0.55, hp=220)
    f.parte("cordas", I.Cordas(ataque=0.9, soltura=1.6, brilho=0.35), nivel=-25, sala=0.5, hp=90)
    f.parte("trompa", I.Metais("trompa", ataque=0.12, soltura=0.6, brilho=0.4), nivel=-22, sala=0.55)
    f.parte("sub", I.Baixo("sub", ataque=0.3, soltura=1.0), nivel=-32, sala=0.0)
    f.parte("harpa", I.Dedilhado("harpa", 0.998, 0.5), nivel=-26, sala=0.5, eco=0.2)
    f.parte("pulso", I.FM("sino_grave", brilho=0.6), nivel=-30, sala=0.6)

    A = ["E", "F#/E", "E", "F#/E", "C#m7", "G#m7", ("F#sus4", 0.5), ("F#", 0.5), "B"]
    B1 = ["E", "F#", "G#m7", "E"]
    B2 = ["E", "C#m", "B", "E"]
    C = ["C#m7", "B", "F#/A#", "E/G#", "G#m7", "F#", "Bsus4", "B"]
    D1 = ["E", "F#", "G#m7", "E"]
    D2 = ["E", "C#m", "B", ("F#/E", 0.5), ("E", 0.5)]
    E1 = ["E", "F#/E", "E", "F#/E"]

    def base(c0, prog, vel=0.55, arp=True):
        f.acordes("vidro", c0, prog, n=4, centro=66, vel=vel)
        f.acordes("pad", c0, prog, n=3, centro=57, vel=vel * 0.9)
        f.baixo("sub", c0, prog, "x...............", oitava=1, vel=0.6, legato=1.0)
        if arp:
            f.arpejo("celesta", c0, prog, padrao=(0, 2, 4, 3, 5, 4, 2, 1), sub=0.5, centro=74, vel=0.5, n=4, legato=1.5)

    # A (0-7): pads, celesta, harpa; o sino grave marca o tempo
    base(0, A, 0.5)
    f.arpejo("harpa", 4, A[4:], padrao=(0, 1, 2, 3, 4, 5, 6, 7), sub=0.25, centro=60, vel=0.45, n=4, legato=2.0)
    for c in range(0, 8, 2):
        f.nota("pulso", c, 0, 4, "E2" if c % 4 == 0 else "B1", 0.5)
    f.frase("sinos", 0, [("B5", 1.5), ("F#6", 0.5), ("F#6", 2)], vel=0.4)
    f.frase("sinos", 2, [("A#5", 1.5), ("C#6", 0.5), ("B5", 2)], vel=0.35)
    # B (8-15): a trompa canta o tema em lídio; depois os violinos respondem
    f.nota("pulso", 8, 0, 4, "E2", 0.5)
    base(8, B1, 0.55)
    base(12, B2, 0.6)
    f.acordes("cordas", 8, B1 + B2, n=4, centro=55, vel=0.45, aberto=True)
    f.frase("trompa", 8, tema(E, TEMA_A, oitava=-1), vel=0.7)
    f.frase("violinos", 12, tema(E, TEMA_B), vel=0.6)
    f.frase("piano", 12, tema(E, TEMA_B, oitava=1), vel=0.35, legato=0.8)
    # C (16-23): ponte — piano e coro, a nave flutua
    f.acordes("vidro", 16, C, n=4, centro=64, vel=0.5)
    f.acordes("coro", 16, C, n=3, centro=67, vel=0.5)
    f.baixo("sub", 16, C, "x...............", oitava=1, vel=0.55, legato=1.0)
    f.arpejo("piano", 16, C, padrao=(0, 1, 2, 3, 4, 3, 2, 1), sub=0.5, centro=62, vel=0.45, n=4, legato=1.8)
    f.arpejo("harpa", 20, C[4:], padrao=(0, 2, 1, 3, 2, 4, 3, 5), sub=0.25, centro=64, vel=0.4, n=4, legato=2.0)
    f.frase("celesta", 18, [("G#5", 1), ("B5", 1), ("D#6", 2), ("C#6", 1), ("B5", 1), ("A#5", 2)], vel=0.45)
    f.frase("celesta", 22, [("F#5", 1.5), ("G#5", 0.5), ("B5", 2), ("D#6", 4)], vel=0.4)
    # D (24-31): o tema completo — coro, cordas em oitavas, trompa
    base(24, D1, 0.65)
    base(28, D2, 0.65)
    f.acordes("coro", 24, D1 + D2, n=4, centro=66, vel=0.6)
    f.acordes("cordas", 24, D1 + D2, n=4, centro=55, vel=0.55, aberto=True)
    f.frase("violinos", 24, tema(E, TEMA_A), vel=0.7)
    f.frase("trompa", 24, tema(E, TEMA_A, oitava=-1), vel=0.65)
    f.frase("violinos", 28, tema(E, TEMA_B), vel=0.75)
    f.frase("trompa", 28, tema(E, TEMA_B, oitava=-1), vel=0.7)
    for c in (24, 26, 28, 30):
        f.nota("pulso", c, 0, 4, "E2", 0.55)
    # E (32-35): volta ao começo
    base(32, E1, 0.5)
    f.frase("sinos", 32, [("B5", 1.5), ("F#6", 0.5), ("F#6", 2)], vel=0.35)
    f.nota("pulso", 32, 0, 4, "E2", 0.5)
    f.nota("pulso", 34, 0, 4, "B1", 0.45)
    return f


# =============================================================================
#  NERÍDIA — "Abismo Azul" (Fá# menor, 88 bpm): oceano profundo e misterioso
# =============================================================================
@faixa
def neridia():
    f = Faixa("neridia", bpm=88, compassos=40, intro=2, reverb=(4.0, 0.035, 0.45), semente=31, eco_tempos=(0.75, 0.5),
              eco_fb=0.45)
    E = Escala("F#4", "eolio")
    f.parte("vidro", I.PadVidro(ataque=1.8, soltura=2.5, brilho=0.5, morph_hz=0.08), nivel=-24, sala=0.5,
            chorus=(0.15, 4.0, 0.5), lp=6000)
    f.parte("pad", I.PadAnalogico(ataque=2.0, soltura=2.5, corte=700.0, movimento=0.6), nivel=-24, sala=0.4, hp=90)
    f.parte("baleia", I.Baleia(metal=0.3), nivel=-24, sala=0.8, eco=0.3, hp=80)
    f.parte("harpa", I.Dedilhado("harpa", 0.998, 0.5), nivel=-25, sala=0.45, eco=0.3, lp=5000)
    f.parte("gotas", I.FM("vidro", brilho=0.7), nivel=-27, sala=0.5, eco=0.5)
    f.parte("arp", I.Pluck("tri", decai=0.25, brilho=0.35, q=2.0), nivel=-25, sala=0.3, eco=0.55, hp=150)
    f.parte("coro", I.Coro("alto", "o", ataque=1.0, soltura=1.8), nivel=-26, sala=0.6, hp=180)
    f.parte("trompa", I.Metais("trompa", ataque=0.1, soltura=0.5, brilho=0.4), nivel=-21, sala=0.5)
    f.parte("violinos", I.Cordas(ataque=0.4, soltura=1.2, brilho=0.55), nivel=-22, sala=0.5, hp=220)
    f.parte("cordas", I.Cordas(ataque=0.6, soltura=1.3, brilho=0.35), nivel=-24, sala=0.45, hp=80)
    f.parte("sub", I.Baixo("sub", soltura=0.25), nivel=-28, sala=0.0)
    f.parte("bumbo", I.Percussao("bumbo", grave=45.0, ini=110.0, decai=0.4, clique=0.15, drive=1.3),
            nivel=-22, sala=0.15, camara=0.2, chave=True, lp=2500)
    f.parte("tambor", I.Percussao("mao", tapa=0.15, decai=0.25), nivel=-26, sala=0.35, camara=0.3)
    f.parte("chocalho", I.Percussao("chocalho"), nivel=-31, sala=0.25, pan=0.3)
    f.parte("taiko", I.Percussao("taiko", f=55), nivel=-23, sala=0.4, camara=0.2)
    f.parte("prato", I.Percussao("reverso"), nivel=-29, sala=0.4)

    A = ["F#m9", "Dmaj7", "Bm9", ("C#sus4", 0.5), ("C#", 0.5)]
    B1 = ["F#m", "D", "E", "F#m"]
    B2 = ["F#m", "D", "Bm", "C#"]
    C = ["Bm9", "F#m", "Dmaj7", "C#sus4", "Bm", "A", "G", "C#"]
    D1 = ["F#m", "D", "A", "F#m"]
    D2 = ["F#m", "D", "E", "F#m"]

    # introdução: o canto da baleia no escuro
    f.acordes("pad", -2, ["F#m9"], dur_comp=2, n=3, centro=54, vel=0.5)
    f.nota("baleia", -2, 1, 5, "C#3", 0.8)
    f.nota("sub", -2, 0, 8, "F#1", 0.5)

    def pulso(c0, n, cheio=True):
        f.ritmo("bumbo", c0, "X.......x.x....." if cheio else "X...............", n, vel=0.85)
        if cheio:
            f.ritmo("tambor", c0, "........X......-", n, altura="F#3", vel=0.7)
            f.ritmo("chocalho", c0, "-.x.-.x.-.x.-.xx", n, vel=0.6)

    for c0 in (0, 4):
        f.acordes("vidro", c0, A, n=4, centro=64, vel=0.55)
        f.acordes("pad", c0, A, n=3, centro=54, vel=0.5)
        f.baixo("sub", c0, A, "x.......x.......", oitava=1, vel=0.6, legato=1.0)
        f.arpejo("harpa", c0, A, padrao=(0, 1, 2, 3, 4, 3, 2, 1), sub=0.5, centro=60, vel=0.5, n=4, legato=2.0)
    f.nota("baleia", 1, 0, 6, "F#3", 0.75)
    f.nota("baleia", 5, 2, 5, "C#3", 0.7)
    f.frase("gotas", 2, [("C#6", 1.5), ("F#6", 0.5), ("E6", 2)], vel=0.35)
    pulso(4, 4, cheio=False)

    # B (8-15): o mergulho — tambores, arpejo-bolha e o tema na trompa
    for c0, prog in ((8, B1), (12, B2)):
        f.acordes("vidro", c0, prog, n=4, centro=64, vel=0.55)
        f.acordes("cordas", c0, prog, n=4, centro=55, vel=0.45, aberto=True)
        f.baixo("sub", c0, prog, "x.....x.x.......", oitava=1, vel=0.7, legato=1.0)
        f.arpejo("arp", c0, prog, padrao=(0, 2, 1, 3, 2, 4, 3, 1), sub=0.25, centro=66, vel=0.55, n=4, legato=0.7)
        pulso(c0, 4)
    f.nota("prato", 7, 2, 2, None, 0.6)
    f.frase("trompa", 8, tema(E, TEMA_A, oitava=-1), vel=0.75)
    var = [("C#5", 1.5), ("E5", 0.5), ("F#5", 2), ("E5", 0.5), ("D5", 0.5), ("C#5", 1), ("D5", 1), ("F#5", 1),
           ("D5", 1.5), ("C#5", 0.5), ("B4", 1), ("A4", 1), ("G#4", 2), ("C#5", 2)]
    f.frase("gotas", 12, var, vel=0.55)
    f.frase("violinos", 12, var, vel=0.5, transp=-12)

    # C (16-23): fossa abissal — coro, baleias, só o taiko
    f.acordes("vidro", 16, C, n=4, centro=62, vel=0.5)
    f.acordes("coro", 16, C, n=3, centro=64, vel=0.55)
    f.acordes("cordas", 16, C, n=4, centro=52, vel=0.45, aberto=True)
    f.baixo("sub", 16, C, "x...............", oitava=1, vel=0.6, legato=1.0)
    f.ritmo("taiko", 16, "X...........x...", 8, vel=0.7)
    f.nota("baleia", 16, 1, 7, "B2", 0.8)
    f.nota("baleia", 19, 0, 6, "F#3", 0.7)
    f.nota("baleia", 22, 0, 6, "G3", 0.7)
    f.arpejo("harpa", 20, C[4:], padrao=(0, 1, 2, 3, 4, 5, 6, 7), sub=0.25, centro=60, vel=0.4, n=4, legato=2.0)
    f.nota("prato", 23, 2, 2, None, 0.7)

    # D (24-31): o tema inteiro, cordas e trompa — o abismo se ilumina
    for c0, prog in ((24, D1), (28, D2)):
        f.acordes("vidro", c0, prog, n=4, centro=66, vel=0.6)
        f.acordes("cordas", c0, prog, n=4, centro=55, vel=0.55, aberto=True)
        f.acordes("coro", c0, prog, n=3, centro=66, vel=0.5)
        f.baixo("sub", c0, prog, "x.....x.x.......", oitava=1, vel=0.75, legato=1.0)
        f.arpejo("arp", c0, prog, padrao=(0, 2, 1, 3, 2, 4, 3, 1), sub=0.25, centro=68, vel=0.6, n=4, legato=0.7)
        pulso(c0, 4)
    f.frase("violinos", 24, tema(E, TEMA_B), vel=0.75)
    f.frase("trompa", 24, tema(E, TEMA_B, oitava=-1), vel=0.7)
    f.frase("violinos", 28, tema(E, TEMA_A, oitava=1), vel=0.7)
    f.frase("trompa", 28, tema(E, TEMA_A, oitava=-1), vel=0.75)

    # E (32-39): de volta ao fundo
    for c0 in (32, 36):
        f.acordes("vidro", c0, A, n=4, centro=64, vel=0.5)
        f.acordes("pad", c0, A, n=3, centro=54, vel=0.5)
        f.baixo("sub", c0, A, "x.......x.......", oitava=1, vel=0.6, legato=1.0)
        f.arpejo("harpa", c0, A, padrao=(0, 1, 2, 3, 4, 3, 2, 1), sub=0.5, centro=60, vel=0.45, n=4, legato=2.0)
    pulso(32, 4)
    pulso(36, 4, cheio=False)
    f.nota("baleia", 33, 0, 6, "F#3", 0.7)
    f.frase("gotas", 36, [("C#6", 1.5), ("F#6", 0.5), ("E6", 2)], vel=0.35)
    f.nota("baleia", 37, 2, 5, "C#3", 0.65)
    return f


# =============================================================================
#  VERDÂNIA — "Coração da Floresta" (Lá dórico, 104 bpm): percussão orgânica
# =============================================================================
@faixa
def verdania():
    f = Faixa("verdania", bpm=104, compassos=44, intro=0, reverb=(2.2, 0.02, 0.6), semente=41, swing=0.12,
              humano=0.005, eco_tempos=(0.75, 0.5))
    E = Escala("A4", "dorico")
    f.parte("flauta", I.Sopro(sopro=0.12, ataque=0.05), nivel=-19, sala=0.35, eco=0.15)
    f.parte("marimba", I.FM("marimba"), nivel=-23, sala=0.25, camara=0.2)
    f.parte("kalimba", I.FM("kalimba"), nivel=-25, sala=0.3, eco=0.25, pan=0.25)
    f.parte("cordas", I.Cordas(ataque=0.35, soltura=1.0, brilho=0.5), nivel=-24, sala=0.4, hp=100)
    f.parte("violinos", I.Cordas(ataque=0.2, soltura=0.8, brilho=0.7), nivel=-22, sala=0.4, hp=220)
    f.parte("coro", I.Coro("tenor", "a", ataque=0.15, soltura=0.4), nivel=-25, sala=0.45, hp=120)
    f.parte("trompas", I.Metais("trompa"), nivel=-22, sala=0.4)
    f.parte("baixo", I.Baixo("sub", soltura=0.15, drive=2.0), nivel=-23, sala=0.0)
    f.parte("conga", I.Percussao("mao", tapa=0.5, decai=0.18), nivel=-23, sala=0.2, camara=0.3, pan=-0.25)
    f.parte("bongo", I.Percussao("mao", tapa=0.7, decai=0.1), nivel=-26, sala=0.2, camara=0.3, pan=0.35)
    f.parte("djembe", I.Percussao("mao", tapa=0.3, decai=0.25), nivel=-22, sala=0.2, camara=0.3, chave=True)
    f.parte("chocalho", I.Percussao("chocalho"), nivel=-28, sala=0.2, pan=-0.4)
    f.parte("taiko", I.Percussao("taiko", f=60), nivel=-21, sala=0.35, camara=0.3)
    f.parte("palma", I.Percussao("palma", pan=0.1), nivel=-29, sala=0.3, camara=0.3)

    A = ["Am7", "D", "Am7", "G"]
    B1 = ["Am", "D7", "G", "Am"]
    B2 = ["Am", "G", "Cmaj7", "Am"]
    C = ["Em7", "D", "Cmaj7", "D", "Em7", "D", "Cmaj7", "Dsus4"]

    def grove(c0, n, cheio=True):
        f.ritmo("djembe", c0, "X.....x...x.x..." if cheio else "X.......X.......", n, altura="A2", vel=0.9)
        f.ritmo("conga", c0, "..x.-x..x.-.x-x." if cheio else "........x.......", n, altura="E3", vel=0.75)
        if cheio:
            f.ritmo("bongo", c0, "x-.x-.x.-x.x-.xx", n, altura="A4", vel=0.6)
            f.ritmo("chocalho", c0, "x-x-x-x-x-x-x-x-", n, vel=0.7)

    def base(c0, prog, vel=0.55):
        f.baixo("baixo", c0, prog, "x.....x...x.....", oitava=1, vel=0.8, legato=0.8)
        f.arpejo("marimba", c0, prog, padrao=(0, 2, 1, 3, 2, 1, 3, 2), sub=0.5, centro=60, vel=vel, n=4, legato=0.6)

    # A (0-7): só a floresta — tambores, marimba e kalimba
    for c0 in (0, 4):
        base(c0, A, 0.55)
        grove(c0, 4, cheio=(c0 == 4))
        f.arpejo("kalimba", c0, A, padrao=(4, 2, 3, 1, 4, 2, 5, 3), sub=0.25, centro=69, vel=0.45, n=4, legato=0.5)
    f.ritmo("taiko", 0, "X...............", 8, vel=0.7)

    # B (8-15): a flauta canta o tema (dórico); cordas
    for c0, prog in ((8, B1), (12, B2)):
        base(c0, prog, 0.6)
        grove(c0, 4)
        f.acordes("cordas", c0, prog, n=4, centro=60, vel=0.45, aberto=True)
        f.ritmo("taiko", c0, "X.......x.......", 4, vel=0.75)
    f.frase("flauta", 8, tema(E, TEMA_A, oitava=1), vel=0.8)
    f.frase("flauta", 12, tema(E, TEMA_B, oitava=1), vel=0.85)
    f.frase("kalimba", 12, tema(E, TEMA_B, oitava=0), vel=0.4, legato=0.5)

    # C (16-23): clareira — coro tribal em resposta, taikos
    f.acordes("cordas", 16, C, n=4, centro=60, vel=0.5, aberto=True)
    f.acordes("coro", 16, C, n=3, centro=57, vel=0.65, ritmo="x..x..x.x.......")
    f.baixo("baixo", 16, C, "x.......x.......", oitava=1, vel=0.75, legato=0.9)
    f.ritmo("taiko", 16, "X..x..X.....x...", 8, vel=0.85)
    f.ritmo("djembe", 16, "X.......X...x...", 8, altura="A2", vel=0.8)
    f.ritmo("chocalho", 20, "x-x-x-x-x-x-x-x-", 4, vel=0.6)
    chamada = [("E5", 0.5), ("G5", 0.5), ("A5", 1), (None, 1), ("G5", 0.5), ("E5", 0.5), ("D5", 1), (None, 3)]
    for c in (16, 18, 20, 22):
        f.frase("flauta", c, chamada, vel=0.7)
        f.frase("marimba", c + 1, [("E4", 0.5), ("G4", 0.5), ("A4", 1), ("B4", 0.5), ("A4", 0.5), ("E4", 1)], vel=0.6)

    # D (24-31): tudo junto — violinos e flauta em oitavas, trompas
    for c0, prog in ((24, B1), (28, B2)):
        base(c0, prog, 0.65)
        grove(c0, 4)
        f.acordes("cordas", c0, prog, n=4, centro=60, vel=0.55, aberto=True)
        f.ritmo("taiko", c0, "X.....x.X.......", 4, vel=0.85)
        f.ritmo("palma", c0, "....x.......x...", 4, vel=0.7)
    f.frase("violinos", 24, tema(E, TEMA_A), vel=0.75)
    f.frase("flauta", 24, tema(E, TEMA_A, oitava=1), vel=0.85)
    f.frase("trompas", 28, tema(E, TEMA_B, oitava=-1), vel=0.8)
    f.frase("violinos", 28, tema(E, TEMA_B), vel=0.8)
    f.frase("flauta", 28, tema(E, TEMA_B, oitava=1), vel=0.85)

    # E (32-43): marimba e flauta conversam; a floresta volta a respirar
    for c0 in (32, 36, 40):
        base(c0, A, 0.55)
        grove(c0, 4, cheio=(c0 != 40))
        f.arpejo("kalimba", c0, A, padrao=(4, 2, 3, 1, 4, 2, 5, 3), sub=0.25, centro=69, vel=0.4, n=4, legato=0.5)
    f.acordes("cordas", 32, A + A, n=4, centro=60, vel=0.4, aberto=True)
    solo = [("A5", 0.5), ("G5", 0.5), ("E5", 1), ("D5", 0.5), ("E5", 1.5),
            ("F#5", 0.5), ("G5", 0.5), ("A5", 0.5), ("B5", 1), ("A5", 0.5), ("G5", 0.5), ("E5", 0.5),
            ("C6", 0.5), ("B5", 0.5), ("A5", 1), ("G5", 0.5), ("A5", 1.5),
            ("D5", 0.5), ("E5", 0.5), ("G5", 0.5), ("F#5", 1), ("E5", 0.5), ("D5", 0.5), ("E5", 0.5)]
    f.frase("flauta", 32, solo, vel=0.75)
    f.frase("flauta", 36, tema(E, TEMA_CHAMADO, oitava=1), vel=0.7)
    f.frase("flauta", 38, tema(E, TEMA_CHAMADO, oitava=1, transp=0), vel=0.65)
    f.ritmo("taiko", 32, "X...............", 12, vel=0.7)
    return f


# =============================================================================
#  FERRUM — "A Grande Forja" (Dó menor, 120 bpm): cidade-fábrica, industrial
# =============================================================================
@faixa
def ferrum():
    f = Faixa("ferrum", bpm=120, compassos=48, intro=0, reverb=(1.8, 0.015, 0.45), semente=51, humano=0.002,
              eco_tempos=(0.75, 0.375), eco_fb=0.3)
    E = Escala("C4", "eolio")
    bateria_eletronica(f, 0.0, grave=46.0)
    f.parte("bigorna", I.Percussao("bigorna", f=520.0), nivel=-24, sala=0.2, camara=0.4, pan=0.3)
    f.parte("martelo", I.Percussao("bigorna", f=330.0, decai=0.35), nivel=-24, sala=0.15, camara=0.4, pan=-0.3)
    f.parte("reese", I.Baixo("reese", soltura=0.05, brilho=0.6, drive=2.5), nivel=-20, sala=0.0, duck=("bumbo", 5.0))
    f.parte("arp", I.Pluck("pulso", decai=0.12, brilho=0.55, q=2.5), nivel=-24, sala=0.15, eco=0.3, hp=200,
            duck=("bumbo", 4.0))
    f.parte("metais", I.Metais("trombone", ataque=0.03, brilho=0.8), nivel=-20, sala=0.25, satura=1.6)
    f.parte("trompas", I.Metais("trompa"), nivel=-21, sala=0.3)
    f.parte("lead", I.Lead("quadrada", brilho=0.5), nivel=-21, sala=0.25, eco=0.2, satura=1.4)
    f.parte("spiccato", I.Cordas(ataque=0.006, soltura=0.12, decaimento=0.1, sustain=0.15, brilho=0.6), nivel=-24,
            sala=0.2, hp=120)
    f.parte("pad", I.PadAnalogico(ataque=0.8, soltura=1.5, corte=900.0, movimento=0.3), nivel=-26, sala=0.3, hp=150,
            duck=("bumbo", 6.0))
    f.parte("coro", I.Coro("baixo", "a", ataque=0.3, soltura=0.8), nivel=-25, sala=0.4)
    f.parte("prato", I.Percussao("prato"), nivel=-27, sala=0.3)
    f.parte("braam", I.Percussao("braam"), nivel=-21, sala=0.25)
    f.parte("riser", I.Percussao("riser"), nivel=-27, sala=0.2)

    A1 = ["Cm", "Cm", "Cm", "Cm"]
    A2 = ["Ab", "Bb", "Cm", "G"]
    B1 = ["Cm", "Ab", "Bb", "Cm"]
    C = ["Db", "Db", "Cm", "Cm", "Db", "Bb", "Ab", "G"]
    D1 = ["Cm", "Ab", "Eb", "Cm"]
    D2 = ["Cm", "Ab", ("Fm", 0.5), ("G", 0.5), "Cm"]

    def maquina(c0, n, nivel=2):
        f.ritmo("bumbo", c0, "X..x..X...x.X..." if nivel >= 2 else "X.......X.......", n, vel=0.95)
        if nivel >= 1:
            f.ritmo("caixa_el", c0, "....X.......X..-", n, vel=0.85)
            f.ritmo("chimbal", c0, "xxXxxxXxxxXxxxXx", n, vel=0.55)
        f.ritmo("bigorna", c0, "..x.......x...x." if nivel >= 2 else "..x.......x.....", n, vel=0.6)
        if nivel >= 2:
            f.ritmo("martelo", c0, "x.....x.....x...", n, vel=0.55)
            f.ritmo("palma", c0, "....x.......x...", n, vel=0.6)

    def motor(c0, prog, vel=0.8):
        f.baixo("reese", c0, prog, "x.xx.xx.x.xx.x.x", oitava=1, vel=vel, legato=0.7, padrao=(0, 0, 2, 0, 0, 2, 0, 1, 0, 0))
        f.arpejo("arp", c0, prog, padrao=(0, 1, 2, 3, 2, 1, 4, 3), sub=0.25, centro=67, vel=0.5, n=4, legato=0.5)

    # A (0-7): a fábrica liga
    motor(0, A1 + A2)
    maquina(0, 4, 1)
    maquina(4, 4, 2)
    f.nota("braam", 0, 0, 4, "C1", 0.8)
    f.acordes("pad", 4, A2, n=3, centro=60, vel=0.5)
    # B (8-15): os metais tocam o tema da TEG, rasgado
    for c0 in (8, 12):
        motor(c0, B1)
        maquina(c0, 4, 2)
        f.acordes("pad", c0, B1, n=3, centro=60, vel=0.55)
        f.arpejo("spiccato", c0, B1, padrao=(0, 0, 1, 0, 2, 0, 1, 0), sub=0.5, centro=55, vel=0.6, n=3, legato=0.8)
    f.nota("prato", 8, 0, 4, None, 0.8)
    f.frase("metais", 8, tema(E, TEMA_A, oitava=-1), vel=0.85)
    f.frase("metais", 12, tema(E, TEMA_A, oitava=-1), vel=0.9)
    f.frase("trompas", 12, tema(E, TEMA_A), vel=0.75)
    # C (16-23): a forja — Ré bemol frígio, coro grave e marteladas
    f.acordes("coro", 16, C, n=3, centro=50, vel=0.7)
    f.acordes("pad", 16, C, n=4, centro=60, vel=0.55)
    f.baixo("reese", 16, C, "x.......x.....x.", oitava=1, vel=0.8, legato=0.9)
    f.ritmo("martelo", 16, "x.....x.....x...", 8, vel=0.7)
    f.ritmo("bigorna", 16, "........x.......", 8, vel=0.6)
    f.ritmo("bumbo", 16, "X...............", 4, vel=0.8)
    maquina(20, 4, 1)
    f.arpejo("arp", 20, C[4:], padrao=(0, 1, 2, 3, 2, 1, 4, 3), sub=0.25, centro=67, vel=0.5, n=4, legato=0.5)
    f.nota("riser", 22, 0, 8, None, 0.8)
    # D (24-31): clímax — a resposta do tema no lead e nos metais
    for c0, prog in ((24, D1), (28, D2)):
        motor(c0, prog, 0.85)
        maquina(c0, 4, 2)
        f.acordes("pad", c0, prog, n=3, centro=60, vel=0.6)
        f.arpejo("spiccato", c0, prog, padrao=(0, 0, 2, 0, 1, 0, 2, 0), sub=0.25, centro=55, vel=0.6, n=3, legato=0.8)
        f.acordes("trompas", c0, prog, n=3, centro=60, vel=0.6, ritmo="X.....x...x.....")
    f.nota("braam", 24, 0, 4, "C1", 0.9)
    f.nota("prato", 24, 0, 4, None, 0.9)
    f.frase("lead", 24, tema(E, TEMA_B), vel=0.8)
    f.frase("metais", 24, tema(E, TEMA_B, oitava=-1), vel=0.85)
    f.frase("lead", 28, tema(E, TEMA_B), vel=0.85)
    f.frase("metais", 28, tema(E, TEMA_B, oitava=-1), vel=0.9)
    f.nota("prato", 28, 0, 4, None, 0.8)
    # E (32-39): esteira de montagem
    motor(32, ["Cm", "Cm", "Cm", "Cm", "Ab", "Bb", "Db", "G"], 0.8)
    maquina(32, 4, 1)
    maquina(36, 4, 2)
    f.frase("lead", 36, [("G4", 0.5), ("Ab4", 0.5), ("G4", 1), ("F4", 0.5), ("Eb4", 0.5), ("D4", 1),
                         ("F4", 1.5), ("Eb4", 0.5), ("D4", 2), ("Ab4", 1), ("F4", 1), ("Db4", 2),
                         ("D4", 1), ("F4", 1), ("G4", 0.5), ("B4", 1.5)], vel=0.6)
    # F (40-47): o tema volta, agora em contracanto
    for c0, prog in ((40, B1), (44, A2)):
        motor(c0, prog, 0.85)
        maquina(c0, 4, 2)
        f.acordes("pad", c0, prog, n=3, centro=60, vel=0.55)
        f.arpejo("spiccato", c0, prog, padrao=(0, 0, 1, 0, 2, 0, 1, 0), sub=0.25, centro=55, vel=0.6, n=3, legato=0.8)
    f.frase("lead", 40, tema(E, TEMA_A), vel=0.8)
    f.frase("trompas", 40, [("Eb4", 4), ("Eb4", 4), ("F4", 4), ("Eb4", 4)], vel=0.6)
    f.frase("metais", 44, [("C4", 1.5), ("Eb4", 0.5), ("F4", 2), ("F4", 1.5), ("G4", 0.5), ("Ab4", 2),
                           ("G4", 1.5), ("Eb4", 0.5), ("C4", 2), ("D4", 2), ("B3", 2)], vel=0.85)
    f.nota("riser", 46, 0, 8, None, 0.7)
    return f


# =============================================================================
#  ÍGNEA — "Rios de Fogo" (Mi frígio, 84 bpm): pesado e quente
# =============================================================================
@faixa
def ignea():
    f = Faixa("ignea", bpm=84, compassos=36, intro=2, reverb=(2.8, 0.03, 0.4), semente=61)
    E = Escala("E4", "frigio")
    orquestra(f)
    f.parte("canto", I.Coro("baixo", "a", ataque=0.08, soltura=0.4, vozes=5), nivel=-20, sala=0.4)
    f.parte("canto_t", I.Coro("tenor", "a", ataque=0.08, soltura=0.4, vozes=4), nivel=-23, sala=0.4)
    f.parte("reese", I.Baixo("reese", soltura=0.2, brilho=0.4, drive=2.2), nivel=-23, sala=0.0, duck=("taiko", 3.0))
    f.parte("gongo", I.Percussao("gongo"), nivel=-24, sala=0.5)
    f.parte("taiko2", I.Percussao("taiko", f=74), nivel=-23, sala=0.3, camara=0.35, pan=-0.3)
    f.parte("tremolo", I.Cordas(ataque=0.3, soltura=0.8, brilho=0.6, tremolo=0.6), nivel=-24, sala=0.45, hp=150)

    A1 = ["Em", "Em", "F", "Em"]
    A2 = ["Em", "Em", "F", "G"]
    B1 = ["Em", "Am", "F", "Em"]
    C = ["F", "Em", "F", "Em", "Dm", "C", "B", "B"]
    D1 = ["Em", "C", "G", "Em"]
    D2 = ["Em", "C", "F", "Em"]
    E1 = ["Em", "F", "Em", "B"]

    # introdução: gongo, braam e o chão tremendo
    f.nota("gongo", -2, 0, 8, "E2", 0.8)
    f.nota("braam", -2, 0, 6, "E1", 0.8)
    f.nota("sub", -2, 0, 8, "E1", 0.6)
    f.rufo("taiko", -1, 0, 4, None, 0.2, 1.0, densidade=4)
    f.nota("reverso", -1, 2, 2, None, 0.8)

    def forja(c0, prog, n=4, cheio=True):
        ostinato(f, "spiccato", c0, prog, sub=0.5, centro=47, vel=0.75, padrao=(0, 0, 1, 0, 0, 2, 1, 0))
        f.baixo("reese", c0, prog, "x.......x...x...", oitava=1, vel=0.85, legato=0.95)
        raizes(f, c0, prog, 0.8, sub=False)
        f.ritmo("taiko", c0, "X..x..X.x...X..." if cheio else "X.......X.......", n, vel=0.95)
        if cheio:
            f.ritmo("taiko2", c0, "....x......xx...", n, vel=0.7)
            f.ritmo("taiko_alto", c0, "..x...x...x...xx", n, vel=0.55)

    f.nota("braam", 0, 0, 4, "E1", 0.9)
    forja(0, A1, cheio=False)
    forja(4, A2)
    timpanos_nas_trocas(f, 0, A1 + A2, 0.8)
    f.acordes("coro_grave", 0, A1 + A2, n=3, centro=50, vel=0.5)
    # B (8-15): o canto dos Ígneos (o tema em frígio, vozes graves)
    for c0 in (8, 12):
        forja(c0, B1)
        timpanos_nas_trocas(f, c0, B1, 0.85)
        f.acordes("cordas", c0, B1, n=4, centro=57, vel=0.55, aberto=True)
    f.frase("canto", 8, tema(E, TEMA_A, oitava=-1), vel=0.85, legato=0.85)
    f.frase("canto", 12, tema(E, TEMA_A, oitava=-1), vel=0.9, legato=0.85)
    f.frase("canto_t", 12, tema(E, TEMA_A), vel=0.75, legato=0.85)
    f.frase("trombones", 12, tema(E, TEMA_A, oitava=-1), vel=0.75)
    f.nota("prato", 12, 0, 4, None, 0.8)
    # C (16-23): lava sob a crosta — cordas em trêmulo, coro agudo, gongos
    f.acordes("tremolo", 16, C, n=4, centro=60, vel=0.6)
    f.acordes("coro", 16, C, n=3, centro=67, vel=0.6)
    f.acordes("coro_grave", 16, C, n=3, centro=50, vel=0.55)
    f.baixo("reese", 16, C, "x...............", oitava=1, vel=0.8, legato=1.0)
    raizes(f, 16, C, 0.75, sub=False)
    f.ritmo("taiko", 16, "X...............", 6, vel=0.85)
    for c in (16, 20):
        f.nota("gongo", c, 0, 8, "E2", 0.6)
    f.rufo("timpano", 22, 0, 8, "B1", 0.2, 1.0, densidade=6)
    f.nota("riser", 22, 0, 8, None, 0.8)
    f.frase("trompas", 20, [("F4", 1.5), ("E4", 0.5), ("D4", 2), ("E4", 1.5), ("D4", 0.5), ("C4", 2),
                            ("B3", 4), ("D#4", 2), ("F#4", 2)], vel=0.7)
    f.nota("reverso", 23, 2, 2, None, 0.8)
    # D (24-31): erupção — a resposta do tema nos metais, tudo junto
    f.nota("braam", 24, 0, 5, "E1", 1.0)
    f.nota("prato", 24, 0, 4, None, 1.0)
    for c0, prog in ((24, D1), (28, D2)):
        forja(c0, prog)
        timpanos_nas_trocas(f, c0, prog, 0.95)
        f.acordes("cordas", c0, prog, n=4, centro=60, vel=0.7, aberto=True)
        f.acordes("coro", c0, prog, n=4, centro=66, vel=0.75)
        f.acordes("trombones", c0, prog, n=3, centro=50, vel=0.7, ritmo="X.......x..x....")
    f.frase("trompas", 24, tema(E, TEMA_B), vel=0.95)
    f.frase("trompetes", 28, tema(E, TEMA_B), vel=0.95)
    f.frase("trompas", 28, tema(E, TEMA_B, oitava=-1), vel=0.9)
    f.frase("canto", 24, tema(E, TEMA_B, oitava=-1), vel=0.8, legato=0.85)
    f.nota("prato", 28, 0, 4, None, 0.9)
    # E (32-35): brasas — volta ao começo
    f.nota("gongo", 32, 0, 8, "E2", 0.7)
    forja(32, E1)
    f.acordes("coro_grave", 32, E1, n=3, centro=50, vel=0.55)
    f.rufo("taiko", 35, 0, 4, None, 0.3, 1.0, densidade=4)
    f.nota("reverso", 35, 2, 2, None, 0.8)
    return f


# =============================================================================
#  GLACIALIS — "Gelo Eterno" (Si menor, 112 bpm): cristalino, frio e guerra
# =============================================================================
@faixa
def glacialis():
    f = Faixa("glacialis", bpm=112, compassos=48, intro=0, reverb=(3.4, 0.03, 0.75), semente=71, eco_tempos=(0.75, 0.5))
    E = Escala("B4", "eolio")
    orquestra(f)
    f.parte("celesta", I.FM("celesta", brilho=1.1), nivel=-25, sala=0.4, eco=0.3, hp=300)
    f.parte("gelo", I.FM("vidro", brilho=0.9), nivel=-27, sala=0.55, eco=0.35, hp=400)
    f.parte("piano", I.Piano(brilho=0.8, soltura=0.25), nivel=-24, sala=0.35)
    f.parte("vidro", I.PadVidro(ataque=1.0, soltura=2.0, brilho=0.8), nivel=-27, sala=0.5, hp=300)
    f.parte("tremolo", I.Cordas(ataque=0.2, soltura=0.7, brilho=0.7, tremolo=0.6), nivel=-24, sala=0.45, hp=200)
    f.parte("militar", I.Percussao("caixa", decai=0.09, corpo=0.4, ruido=1.0), nivel=-25, camara=0.3, sala=0.2,
            pan=0.15)

    A = ["Bm", "Gmaj7", "Em", "F#"]
    B1 = ["Bm", "G", "A", "Bm"]
    C = ["Em", "Bm", "Em", "F#", "G", "D", "Em", "F#"]
    D1 = ["Bm", "G", "D", "Bm"]
    D2 = ["Bm", "G", ("Em", 0.5), ("F#", 0.5), "Bm"]
    F2 = ["Em", "G", "F#sus4", "F#"]

    def gelo(c0, prog, vel=0.5):
        f.arpejo("celesta", c0, prog, padrao=(4, 3, 2, 3, 5, 3, 2, 1), sub=0.25, centro=79, vel=vel, n=4, legato=0.8)
        f.arpejo("piano", c0, prog, padrao=(0, 2, 1, 2), sub=0.5, centro=64, vel=vel, n=3, legato=0.9)

    def marcha(c0, n, forte=False):
        f.ritmo("militar", c0, "x..x..x.x.x.x..." if not forte else "x-xxx-x-x-xxx-xx", n, vel=0.75)
        f.ritmo("taiko", c0, "X.......X.......", n, vel=0.8 if forte else 0.65)

    for c0 in (0, 4):
        gelo(c0, A, 0.5)
        f.acordes("vidro", c0, A, n=4, centro=66, vel=0.5)
        f.acordes("cordas", c0, A, n=4, centro=59, vel=0.45, aberto=True)
        raizes(f, c0, A, 0.7)
    marcha(4, 4)
    timpanos_nas_trocas(f, 0, A + A, 0.65)
    f.frase("gelo", 1, [("F#6", 1.5), ("B6", 0.5), ("A6", 2)], vel=0.4)
    # B (8-15): os violinos levam o tema sobre o gelo
    for c0 in (8, 12):
        gelo(c0, B1, 0.5)
        ostinato(f, "spiccato", c0, B1, sub=0.5, centro=54, vel=0.6)
        f.acordes("cordas", c0, B1, n=4, centro=59, vel=0.5, aberto=True)
        raizes(f, c0, B1, 0.75)
        marcha(c0, 4)
    f.frase("violinos", 8, tema(E, TEMA_A), vel=0.75)
    f.frase("violinos", 12, tema(E, TEMA_A), vel=0.8)
    f.frase("trompas", 12, tema(E, TEMA_A, oitava=-1), vel=0.75)
    # C (16-23): a nevasca aperta — trêmulo, coro e rufos de caixa
    f.acordes("tremolo", 16, C, n=4, centro=64, vel=0.6)
    f.acordes("coro", 16, C, n=3, centro=67, vel=0.55)
    f.acordes("coro_grave", 16, C, n=3, centro=50, vel=0.5)
    raizes(f, 16, C, 0.75)
    timpanos_nas_trocas(f, 16, C, 0.7)
    f.arpejo("celesta", 16, C, padrao=(4, 3, 2, 3, 5, 3, 2, 1), sub=0.25, centro=79, vel=0.4, n=4, legato=0.8)
    for c in (17, 19, 21):
        f.rufo("militar", c, 2, 2, None, 0.2, 0.7, densidade=8)
    f.ritmo("taiko", 16, "X...............", 6, vel=0.7)
    f.rufo("militar", 22, 0, 8, None, 0.2, 1.0, densidade=8)
    f.nota("riser", 22, 0, 8, None, 0.8)
    f.nota("reverso", 23, 2, 2, None, 0.8)
    # D (24-31): guerra no gelo — metais com a resposta do tema
    f.nota("braam", 24, 0, 4, "B0", 0.9)
    f.nota("prato", 24, 0, 4, None, 0.9)
    for c0, prog in ((24, D1), (28, D2)):
        ostinato(f, "spiccato", c0, prog, sub=0.25, centro=54, vel=0.65, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.acordes("cordas", c0, prog, n=4, centro=60, vel=0.65, aberto=True)
        f.acordes("coro", c0, prog, n=4, centro=67, vel=0.7)
        f.acordes("trombones", c0, prog, n=3, centro=52, vel=0.7, ritmo="X.....x.x.......")
        raizes(f, c0, prog, 0.85)
        timpanos_nas_trocas(f, c0, prog, 0.9)
        marcha(c0, 4, forte=True)
        f.ritmo("taiko_alto", c0, "....x..x....x.xx", 4, vel=0.6)
        f.arpejo("celesta", c0, prog, padrao=(4, 3, 2, 3, 5, 3, 2, 1), sub=0.25, centro=79, vel=0.4, n=4, legato=0.8)
    f.frase("trompetes", 24, tema(E, TEMA_B), vel=0.9)
    f.frase("trompas", 24, tema(E, TEMA_B, oitava=-1), vel=0.85)
    f.frase("violinos", 28, tema(E, TEMA_B, oitava=1), vel=0.8)
    f.frase("trompetes", 28, tema(E, TEMA_B), vel=0.95)
    f.nota("prato", 28, 0, 4, None, 0.8)
    # E (32-39): calmaria gelada; chamados de trompa ao longe
    for c0 in (32, 36):
        gelo(c0, A, 0.45)
        f.acordes("vidro", c0, A, n=4, centro=66, vel=0.5)
        f.acordes("cordas", c0, A, n=4, centro=59, vel=0.45, aberto=True)
        raizes(f, c0, A, 0.65)
    f.frase("trompas", 32, tema(E, TEMA_CHAMADO, oitava=-1), vel=0.6)
    f.frase("trompas", 34, [("A3", 1.5), ("C#4", 0.5), ("C#4", 2)], vel=0.55)
    marcha(36, 4)
    f.rufo("militar", 39, 0, 4, None, 0.2, 0.9, densidade=8)
    # F (40-47): o tema em guerra, metais e tambores
    f.nota("braam", 40, 0, 4, "B0", 0.8)
    for c0, prog in ((40, B1), (44, F2)):
        ostinato(f, "spiccato", c0, prog, sub=0.25, centro=54, vel=0.65, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.acordes("cordas", c0, prog, n=4, centro=60, vel=0.65, aberto=True)
        raizes(f, c0, prog, 0.85)
        timpanos_nas_trocas(f, c0, prog, 0.85)
        marcha(c0, 4, forte=True)
        f.acordes("coro", c0, prog, n=3, centro=67, vel=0.6)
    f.frase("trompas", 40, tema(E, TEMA_A), vel=0.9)
    f.frase("violinos", 40, tema(E, TEMA_A, oitava=1), vel=0.75)
    f.frase("trompetes", 44, [("E5", 2), ("D5", 2), ("B4", 4), ("C#5", 4), ("A#4", 4)], vel=0.8)
    f.rufo("timpano", 47, 0, 4, "F#2", 0.3, 1.0, densidade=6)
    f.nota("reverso", 47, 2, 2, None, 0.7)
    return f


# =============================================================================
#  ARENÁRIA — "Ruínas da Areia Rubra" (Ré frígio dominante / hijaz, 96 bpm)
# =============================================================================
@faixa
def arenaria():
    f = Faixa("arenaria", bpm=96, compassos=44, intro=1, reverb=(3.0, 0.03, 0.5), semente=81, swing=0.08,
              humano=0.005, eco_tempos=(0.75, 0.5))
    E = Escala("D4", "frigio_dom")
    f.parte("ney", I.Sopro(sopro=0.28, deslize=0.8, ataque=0.08, soltura=0.3, vibrato=1.4), nivel=-19, sala=0.45, eco=0.2)
    f.parte("oud", I.Dedilhado("oud", 0.994, 0.5), nivel=-21, sala=0.3, pan=-0.2)
    f.parte("drone", I.PadAnalogico(ataque=2.0, soltura=2.0, corte=650.0, movimento=0.25), nivel=-25, sala=0.35)
    f.parte("cordas", I.Cordas(ataque=0.5, soltura=1.2, brilho=0.45), nivel=-24, sala=0.45, hp=100)
    f.parte("violinos", I.Cordas(ataque=0.2, soltura=0.8, brilho=0.7), nivel=-22, sala=0.45, hp=220)
    f.parte("coro", I.Coro("alto", "a", ataque=0.5, soltura=1.2), nivel=-25, sala=0.55, hp=180)
    f.parte("trompas", I.Metais("trompa"), nivel=-21, sala=0.4)
    f.parte("sub", I.Baixo("sub", soltura=0.3), nivel=-28, sala=0.0)
    f.parte("doum", I.Percussao("mao", tapa=0.15, decai=0.3), nivel=-21, sala=0.2, camara=0.3, chave=True)
    f.parte("tek", I.Percussao("mao", tapa=0.9, decai=0.05), nivel=-26, sala=0.2, camara=0.3, pan=0.2)
    f.parte("riq", I.Percussao("tamborim", decai=0.1), nivel=-29, sala=0.25, pan=0.35)
    f.parte("tar", I.Percussao("taiko", f=88), nivel=-23, sala=0.3, camara=0.3, pan=-0.2)
    f.parte("taiko", I.Percussao("taiko", f=58), nivel=-22, sala=0.35, camara=0.25)
    f.parte("prato", I.Percussao("reverso"), nivel=-28, sala=0.3)
    f.parte("riser", I.Percussao("riser"), nivel=-28, sala=0.3)

    A = ["D", "D", "Eb", "D"]
    B1 = ["D", "Gm", "Eb", "D"]
    C = ["Eb", "D", "Cm", "D", "Gm", "Eb", "Cm", "D"]
    D1 = ["D", "Cm", "Gm", "D"]
    oud_ost = [("D3", 0.5), ("Eb3", 0.5), ("F#3", 0.5), ("G3", 0.5), ("A3", 0.5), ("G3", 0.5), ("F#3", 0.5), ("Eb3", 0.5)]
    oud_ost_eb = [("Eb3", 0.5), ("G3", 0.5), ("Bb3", 0.5), ("G3", 0.5), ("Eb3", 0.5), ("F#3", 0.5), ("G3", 0.5), ("F#3", 0.5)]

    def maqsum(c0, n, cheio=True):
        f.ritmo("doum", c0, "x.......x......." if cheio else "x...............", n, altura="D2", vel=0.9)
        f.ritmo("tek", c0, "..x.-.x.-.-.x.-x" if cheio else "......x.....x...", n, altura="A4", vel=0.75)
        if cheio:
            f.ritmo("riq", c0, "x.-.x.-xx.-.x.-.", n, vel=0.6)

    def ost(c0, prog):
        for i, ac in enumerate(prog):
            f.frase("oud", c0 + i, oud_ost_eb if ac.startswith("Eb") else oud_ost, vel=0.6, legato=0.8)

    f.nota("drone", -1, 0, 4, "D3", 0.5)
    f.nota("prato", -1, 2, 2, None, 0.7)
    f.nota("tar", -1, 3, 1, None, 0.6)
    # A (0-7): o deserto acorda — drone, oud e darbuka
    for c0 in (0, 4):
        f.acordes("drone", c0, A, n=2, centro=50, vel=0.55)
        f.baixo("sub", c0, A, "x...............", oitava=1, vel=0.55, legato=1.0)
        ost(c0, A)
        maqsum(c0, 4, cheio=(c0 == 4))
    # B (8-15): a ney canta o tema da TEG em hijaz; o oud responde
    for c0 in (8, 12):
        f.acordes("drone", c0, B1, n=2, centro=50, vel=0.55)
        f.acordes("cordas", c0, B1, n=4, centro=60, vel=0.45, aberto=True)
        f.baixo("sub", c0, B1, "x.......x.......", oitava=1, vel=0.6, legato=1.0)
        maqsum(c0, 4)
        f.ritmo("tar", c0, "x.........x.....", 4, vel=0.6)
    f.frase("ney", 8, tema(E, TEMA_A, oitava=1), vel=0.8)
    f.frase("oud", 12, tema(E, TEMA_A), vel=0.8, legato=0.9)
    f.frase("ney", 12, [(None, 4), ("A5", 1.5), ("Bb5", 0.5), ("A5", 2), (None, 4), ("F#5", 1), ("G5", 1), ("A5", 2)],
            vel=0.65)
    f.nota("prato", 15, 2, 2, None, 0.6)
    # C (16-23): o templo — coro, cordas e tar
    f.acordes("coro", 16, C, n=3, centro=64, vel=0.6)
    f.acordes("cordas", 16, C, n=4, centro=58, vel=0.55, aberto=True)
    f.baixo("sub", 16, C, "x...............", oitava=1, vel=0.6, legato=1.0)
    f.ritmo("tar", 16, "x.....x...x.....", 8, vel=0.7)
    f.ritmo("taiko", 16, "X...............", 8, vel=0.6)
    f.frase("violinos", 18, [("G5", 1.5), ("F#5", 0.5), ("Eb5", 2), ("D5", 1.5), ("Eb5", 0.5), ("F#5", 2)], vel=0.6)
    f.frase("violinos", 20, [("Bb5", 1.5), ("A5", 0.5), ("G5", 2), ("G5", 1.5), ("F#5", 0.5), ("Eb5", 2),
                             ("Eb5", 1), ("D5", 1), ("C5", 2), ("D5", 4)], vel=0.65)
    f.nota("riser", 22, 0, 8, None, 0.7)
    f.nota("prato", 23, 2, 2, None, 0.7)
    # D (24-31): a tempestade — resposta do tema na ney e nas cordas, trompas
    for c0 in (24, 28):
        f.acordes("drone", c0, D1, n=2, centro=50, vel=0.55)
        f.acordes("cordas", c0, D1, n=4, centro=60, vel=0.6, aberto=True)
        f.acordes("coro", c0, D1, n=3, centro=64, vel=0.55)
        f.baixo("sub", c0, D1, "x.......x.......", oitava=1, vel=0.65, legato=1.0)
        ost(c0, D1)
        maqsum(c0, 4)
        f.ritmo("taiko", c0, "X.....x.X.......", 4, vel=0.8)
        f.ritmo("tar", c0, "....x.......x.x.", 4, vel=0.6)
    f.frase("ney", 24, tema(E, TEMA_B, oitava=1), vel=0.85)
    f.frase("violinos", 24, tema(E, TEMA_B), vel=0.6)
    f.frase("violinos", 28, tema(E, TEMA_B, oitava=1), vel=0.75)
    f.frase("trompas", 28, tema(E, TEMA_B, oitava=-1), vel=0.8)
    f.frase("ney", 28, tema(E, TEMA_B, oitava=1), vel=0.85)
    # E (32-43): taqsim da ney sobre o pedal, e a caravana volta
    taqsim = [("A4", 2), ("Bb4", 0.5), ("A4", 0.5), ("G4", 1), ("F#4", 1.5), ("G4", 0.5), ("A4", 2),
              ("D5", 1), ("C5", 0.5), ("Bb4", 0.5), ("A4", 1), ("G4", 1), ("F#4", 0.5), ("Eb4", 0.5), ("D4", 3)]
    f.nota("drone", 32, 0, 16, "D3", 0.5)
    f.nota("drone", 32, 0, 16, "A3", 0.4)
    f.nota("sub", 32, 0, 16, "D2", 0.5)
    f.frase("ney", 32, taqsim, vel=0.75)
    f.ritmo("doum", 32, "x...............", 4, altura="D2", vel=0.7)
    for c0 in (36, 40):
        prog = ["D", "Eb", "D", "Eb"]
        f.acordes("drone", c0, prog, n=2, centro=50, vel=0.55)
        f.baixo("sub", c0, prog, "x...............", oitava=1, vel=0.55, legato=1.0)
        ost(c0, prog)
        maqsum(c0, 4)
    f.frase("ney", 40, [("A5", 1.5), ("G5", 0.5), ("F#5", 2), ("G5", 1.5), ("F#5", 0.5), ("Eb5", 2),
                        ("F#5", 1), ("Eb5", 1), ("D5", 2), ("Eb5", 2), ("D5", 2)], vel=0.7)
    f.ritmo("taiko", 42, "X.......X...x.x.", 2, vel=0.75)
    f.nota("riser", 42, 0, 8, None, 0.6)
    f.nota("prato", 43, 2, 2, None, 0.7)
    return f


# =============================================================================
#  CRISTALIS — "O Canto dos Cristais" (Lá♭ lídio ↔ Fá menor, 92 bpm)
# =============================================================================
@faixa
def cristalis():
    f = Faixa("cristalis", bpm=92, compassos=44, intro=0, reverb=(4.2, 0.04, 0.75), semente=91, eco_tempos=(0.75, 1.0),
              eco_fb=0.4)
    L = Escala("Ab4", "lidio")
    M = Escala("F4", "eolio")
    orquestra(f)
    f.parte("cristal", I.FM("cristal", brilho=0.9), nivel=-23, sala=0.55, eco=0.35)
    f.parte("celesta", I.FM("celesta"), nivel=-26, sala=0.5, eco=0.4, hp=300)
    f.parte("vidro", I.PadVidro(ataque=1.6, soltura=2.5, brilho=0.75), nivel=-24, sala=0.55)
    f.parte("coro_o", I.Coro("soprano", "o", ataque=0.9, soltura=1.8), nivel=-24, sala=0.6, hp=200)
    f.parte("harpa", I.Dedilhado("harpa", 0.998, 0.5), nivel=-25, sala=0.5, eco=0.25)
    f.parte("bumbo", I.Percussao("bumbo", grave=48.0, ini=130.0, decai=0.35, clique=0.25, drive=1.4), nivel=-22,
            sala=0.1, camara=0.15, chave=True)
    f.parte("chimbal", I.Percussao("chimbal", decai=0.03), nivel=-31, sala=0.15, pan=0.25)

    A = ["Ab", "Bb/Ab", "Ab", "Bb/Ab", "Fm", "Gm", "Eb", "Bb"]
    B1 = ["Ab", "Bb", "Eb", "Ab"]
    B2 = ["Ab", "Fm", "Bb", "Ab"]
    C1 = ["Fm", "Db", "Eb", "C"]
    C2 = ["Fm", "Db", "Bbm", "C"]
    D1 = ["Fm", "Db", "Eb", "Fm"]
    D2 = ["Fm", "Db", "Ab", "Fm"]
    E1 = ["Fm", "Eb", "Db", "C"]
    E2 = ["Ab", "Bb", "Eb", "Ab"]
    E3 = ["Fm", "Gm", "Eb", "Bb"]

    def cristais(c0, prog, vel=0.55):
        f.acordes("vidro", c0, prog, n=4, centro=68, vel=vel)
        f.arpejo("harpa", c0, prog, padrao=(0, 1, 2, 3, 4, 3, 2, 1), sub=0.5, centro=62, vel=0.45, n=4, legato=2.0)
        f.baixo("sub", c0, prog, "x...............", oitava=1, vel=0.6, legato=1.0)

    def pulso(c0, n, forte=False):
        f.ritmo("bumbo", c0, "X.......X......." if not forte else "X.....x.X..x....", n, vel=0.85)
        f.ritmo("chimbal", c0, "..x...x...x...x." if not forte else "x.xxx.xxx.xxx.xx", n, vel=0.6)

    # A (0-7): os cristais cantam
    cristais(0, A, 0.5)
    f.acordes("coro_o", 0, A, n=3, centro=70, vel=0.45)
    f.frase("cristal", 0, tema(L, TEMA_CHAMADO, oitava=1), vel=0.55)
    f.frase("cristal", 2, tema(L, TEMA_CHAMADO, oitava=1), vel=0.5)
    f.arpejo("celesta", 4, A[4:], padrao=(4, 2, 3, 1, 4, 2, 5, 3), sub=0.25, centro=80, vel=0.4, n=4, legato=1.0)
    # B (8-15): o tema em lídio — violinos, cristais e coro
    for c0, prog in ((8, B1), (12, B2)):
        cristais(c0, prog, 0.55)
        f.acordes("cordas", c0, prog, n=4, centro=60, vel=0.45, aberto=True)
        pulso(c0, 4)
    f.frase("violinos", 8, tema(L, TEMA_A), vel=0.7)
    f.frase("cristal", 8, tema(L, TEMA_A, oitava=1), vel=0.45)
    f.frase("coro", 12, tema(L, TEMA_B), vel=0.7)
    f.frase("violinos", 12, tema(L, TEMA_B), vel=0.7)
    # C (16-23): a batalha se aproxima — Fá menor, ostinato e pulso
    for c0, prog in ((16, C1), (20, C2)):
        ostinato(f, "spiccato", c0, prog, sub=0.25, centro=53, vel=0.6, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.acordes("cordas", c0, prog, n=4, centro=60, vel=0.55, aberto=True)
        f.acordes("vidro", c0, prog, n=4, centro=68, vel=0.45)
        raizes(f, c0, prog, 0.8)
        pulso(c0, 4, forte=(c0 == 20))
    f.frase("trompas", 16, tema(M, TEMA_CHAMADO), vel=0.75)
    f.frase("trompas", 18, [("Eb4", 1.5), ("G4", 0.5), ("G4", 2), ("E4", 4)], vel=0.75)
    f.frase("trompas", 20, tema(M, TEMA_CHAMADO), vel=0.8)
    f.frase("trompas", 22, [("Db4", 1.5), ("F4", 0.5), ("F4", 2), ("E4", 2), ("G4", 2)], vel=0.8)
    f.rufo("timpano", 23, 0, 4, "C2", 0.3, 1.0, densidade=6)
    f.nota("reverso", 23, 2, 2, None, 0.8)
    # D (24-31): a fortaleza do Arquiteto — o tema em Fá menor, tudo junto
    f.nota("braam", 24, 0, 4, "F1", 0.9)
    f.nota("prato", 24, 0, 4, None, 0.9)
    for c0, prog in ((24, D1), (28, D2)):
        ostinato(f, "spiccato", c0, prog, sub=0.25, centro=53, vel=0.65, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 2))
        f.acordes("cordas", c0, prog, n=4, centro=60, vel=0.65, aberto=True)
        f.acordes("coro", c0, prog, n=4, centro=67, vel=0.7)
        f.acordes("trombones", c0, prog, n=3, centro=52, vel=0.65, ritmo="X.....x.x.......")
        raizes(f, c0, prog, 0.85)
        timpanos_nas_trocas(f, c0, prog, 0.9)
        f.ritmo("taiko", c0, "X.....x.X..x..x.", 4, vel=0.9)
        f.ritmo("taiko_alto", c0, "....x..x....x.xx", 4, vel=0.6)
        pulso(c0, 4, forte=True)
    f.frase("trompas", 24, tema(M, TEMA_A), vel=0.9)
    f.frase("violinos", 24, tema(M, TEMA_A, oitava=1), vel=0.8)
    f.frase("trompetes", 28, tema(M, TEMA_B), vel=0.9)
    f.frase("violinos", 28, tema(M, TEMA_B, oitava=1), vel=0.8)
    f.frase("cristal", 28, tema(M, TEMA_B, oitava=1), vel=0.4)
    f.nota("prato", 28, 0, 4, None, 0.8)
    # E (32-43): o Arquiteto cai; os cristais voltam a cantar (lídio)
    f.acordes("cordas", 32, E1, n=4, centro=60, vel=0.5, aberto=True)
    f.acordes("coro_o", 32, E1, n=3, centro=67, vel=0.5)
    raizes(f, 32, E1, 0.65)
    f.frase("trompas", 32, [("C4", 1.5), ("F4", 0.5), ("Ab4", 2), ("G4", 1.5), ("Eb4", 0.5), ("Bb3", 2),
                            ("Ab3", 1.5), ("C4", 0.5), ("F4", 2), ("E4", 4)], vel=0.65)
    cristais(36, E2, 0.55)
    f.acordes("coro_o", 36, E2 + E3, n=3, centro=70, vel=0.5)
    f.frase("cristal", 36, tema(L, TEMA_A, oitava=1), vel=0.5)
    f.frase("violinos", 36, tema(L, TEMA_A), vel=0.55)
    cristais(40, E3, 0.5)
    f.arpejo("celesta", 40, E3, padrao=(4, 2, 3, 1, 4, 2, 5, 3), sub=0.25, centro=80, vel=0.4, n=4, legato=1.0)
    pulso(36, 4)
    return f


# =============================================================================
#  ROTA — "Rota de Voo" (Mi menor, 140 bpm): orquestra + sintetizadores, viagem
# =============================================================================
@faixa
def rota():
    f = Faixa("rota", bpm=140, compassos=64, intro=0, reverb=(2.2, 0.02, 0.55), semente=101, humano=0.003,
              eco_tempos=(0.75, 0.5), eco_fb=0.3)
    E = Escala("E4", "eolio")
    orquestra(f, n=-1.0)
    bateria_eletronica(f, -1.0, grave=48.0)
    f.parte("baixo", I.Baixo("synth", soltura=0.05, brilho=0.55, drive=1.8), nivel=-21, sala=0.0, duck=("bumbo", 4.0))
    f.parte("arp", I.Pluck("serra", decai=0.14, brilho=0.6, q=2.0), nivel=-25, sala=0.15, eco=0.35, hp=250,
            duck=("bumbo", 3.0))
    f.parte("lead", I.Lead("supersaw", brilho=0.6), nivel=-21, sala=0.3, eco=0.25)
    f.parte("pad", I.PadAnalogico(ataque=0.6, soltura=1.2, corte=1400.0, movimento=0.3), nivel=-27, sala=0.35,
            hp=150, duck=("bumbo", 5.0))

    A = ["Em", "C", "D", "Em"]
    B = ["Em", "C", "G", "Em"]
    C = ["Am", "Em", "C", "D", "Am", "Em", "C", "B"]
    F2 = ["C", "D", "Bm", "Em"]

    def motor(c0, prog, vel=0.8, arp=True):
        f.baixo("baixo", c0, prog, "x.x.x.x.x.x.x.x.", oitava=1, vel=vel, legato=0.6, padrao=(0, 0, 2, 0, 0, 2, 0, 1))
        if arp:
            f.arpejo("arp", c0, prog, padrao=(0, 1, 2, 3, 2, 1, 4, 3), sub=0.25, centro=69, vel=0.5, n=4, legato=0.5)

    def bateria(c0, n, nivel=2):
        f.ritmo("bumbo", c0, "X.......X..x...." if nivel >= 2 else "X.......X.......", n, vel=0.95)
        if nivel >= 1:
            f.ritmo("caixa_el", c0, "....X.......X...", n, vel=0.8)
            f.ritmo("chimbal", c0, "x.x.x.x.x.x.x.x." if nivel == 1 else "xxXxxxXxxxXxxxXx", n, vel=0.55)
        if nivel >= 2:
            f.ritmo("chimbal_ab", c0, "..x...x...x...x.", n, vel=0.4)
            f.ritmo("taiko", c0, "X.........x.....", n, vel=0.7)

    # A (0-7): decolagem
    f.nota("braam", 0, 0, 4, "E1", 0.7)
    for c0 in (0, 4):
        motor(c0, A, arp=True)
        f.acordes("pad", c0, A, n=3, centro=62, vel=0.5)
        raizes(f, c0, A, 0.6, sub=False)
    bateria(0, 4, 0)
    bateria(4, 4, 1)
    f.rufo("caixa_el", 7, 2, 2, None, 0.3, 0.9, densidade=4)
    # B (8-15): o lead canta o tema da TEG
    f.nota("prato", 8, 0, 4, None, 0.8)
    for c0 in (8, 12):
        motor(c0, A)
        bateria(c0, 4, 2)
        f.acordes("cordas", c0, A, n=4, centro=62, vel=0.5, aberto=True)
        f.acordes("pad", c0, A, n=3, centro=62, vel=0.5)
    f.frase("lead", 8, tema(E, TEMA_A), vel=0.8)
    f.frase("lead", 12, tema(E, TEMA_A), vel=0.85)
    f.frase("trompas", 12, tema(E, TEMA_A, oitava=-1), vel=0.7)
    # C (16-23): a resposta nos metais, cordas em spiccato
    for c0 in (16, 20):
        motor(c0, B, arp=False)
        bateria(c0, 4, 2)
        ostinato(f, "spiccato", c0, B, sub=0.25, centro=55, vel=0.6, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.acordes("cordas", c0, B, n=4, centro=62, vel=0.55, aberto=True)
        timpanos_nas_trocas(f, c0, B, 0.7)
    f.frase("trompas", 16, tema(E, TEMA_B, oitava=-1), vel=0.85)
    f.frase("trompetes", 20, tema(E, TEMA_B), vel=0.85)
    f.frase("trompas", 20, tema(E, TEMA_B, oitava=-1), vel=0.8)
    f.nota("reverso", 23, 2, 2, None, 0.7)
    # D (24-31): planando — meio tempo, coro e cordas
    f.acordes("coro", 24, C, n=3, centro=67, vel=0.55)
    f.acordes("cordas", 24, C, n=4, centro=60, vel=0.55, aberto=True)
    f.acordes("pad", 24, C, n=3, centro=62, vel=0.5)
    f.baixo("baixo", 24, C, "x.......x.......", oitava=1, vel=0.7, legato=0.9)
    raizes(f, 24, C, 0.6, sub=False)
    f.ritmo("bumbo", 24, "X...............", 6, vel=0.8)
    f.ritmo("caixa_el", 24, "........X.......", 6, vel=0.7)
    f.arpejo("arp", 26, C[2:6], padrao=(0, 2, 1, 3, 2, 4, 3, 5), sub=0.25, centro=69, vel=0.4, n=4, legato=0.5)
    f.frase("violinos", 24, [("B5", 2), ("A5", 1), ("G5", 1), ("G5", 3), ("E5", 1), ("E5", 2), ("D5", 1), ("C5", 1),
                             ("D5", 4), ("C5", 2), ("B4", 1), ("A4", 1), ("B4", 3), ("G4", 1), ("A4", 2), ("C5", 2),
                             ("D5", 4), ("D#5", 4)], vel=0.65)
    f.rufo("caixa_el", 30, 0, 8, None, 0.15, 1.0, densidade=4)
    f.nota("riser", 30, 0, 8, None, 0.85)
    # E (32-39): velocidade de cruzeiro — tudo junto, lead com a resposta
    f.nota("braam", 32, 0, 4, "E1", 0.85)
    f.nota("prato", 32, 0, 4, None, 0.9)
    for c0 in (32, 36):
        motor(c0, B, 0.85)
        bateria(c0, 4, 2)
        ostinato(f, "spiccato", c0, B, sub=0.25, centro=55, vel=0.6, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.acordes("cordas", c0, B, n=4, centro=64, vel=0.6, aberto=True)
        f.acordes("trombones", c0, B, n=3, centro=52, vel=0.6, ritmo="X.....x.x.......")
        timpanos_nas_trocas(f, c0, B, 0.8)
    f.frase("lead", 32, tema(E, TEMA_B, oitava=1), vel=0.8)
    f.frase("trompas", 32, tema(E, TEMA_B, oitava=-1), vel=0.85)
    f.frase("lead", 36, tema(E, TEMA_B, oitava=1), vel=0.85)
    f.frase("trompetes", 36, tema(E, TEMA_B), vel=0.85)
    f.nota("prato", 36, 0, 4, None, 0.8)
    # F (40-47): virada para o desconhecido
    for c0 in (40, 44):
        motor(c0, F2, 0.8)
        bateria(c0, 4, 1 if c0 == 40 else 2)
        f.acordes("pad", c0, F2, n=3, centro=62, vel=0.55)
        f.acordes("cordas", c0, F2, n=4, centro=62, vel=0.5, aberto=True)
    f.frase("lead", 40, [("G5", 1), ("E5", 0.5), ("G5", 0.5), ("A5", 2), ("F#5", 1), ("D5", 0.5), ("F#5", 0.5),
                         ("A5", 2), ("F#5", 1.5), ("D5", 0.5), ("B4", 2), ("E5", 4)], vel=0.7)
    f.frase("lead", 44, [("G5", 1), ("E5", 0.5), ("G5", 0.5), ("C6", 2), ("A5", 1), ("F#5", 0.5), ("A5", 0.5),
                         ("D6", 2), ("B5", 1.5), ("A5", 0.5), ("F#5", 2), ("E5", 4)], vel=0.75)
    f.frase("trompas", 44, [("E4", 4), ("F#4", 4), ("F#4", 4), ("G4", 4)], vel=0.6)
    # G (48-55): o tema em orquestra plena
    f.nota("braam", 48, 0, 4, "E1", 0.8)
    for c0 in (48, 52):
        motor(c0, A, 0.85, arp=(c0 == 52))
        bateria(c0, 4, 2)
        ostinato(f, "spiccato", c0, A, sub=0.25, centro=55, vel=0.6, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.acordes("cordas", c0, A, n=4, centro=62, vel=0.6, aberto=True)
        f.acordes("coro", c0, A, n=3, centro=67, vel=0.6)
        timpanos_nas_trocas(f, c0, A, 0.8)
    f.frase("trompas", 48, tema(E, TEMA_A), vel=0.9)
    f.frase("violinos", 48, tema(E, TEMA_A, oitava=1), vel=0.7)
    f.frase("trompetes", 52, tema(E, TEMA_A), vel=0.9)
    f.frase("lead", 52, tema(E, TEMA_A, oitava=1), vel=0.7)
    # H (56-63): de volta ao começo, subindo
    for c0 in (56, 60):
        motor(c0, A, 0.8)
        bateria(c0, 4, 1)
        f.acordes("pad", c0, A, n=3, centro=62, vel=0.5)
    f.frase("trompas", 56, tema(E, TEMA_CHAMADO, oitava=-1), vel=0.6)
    f.frase("trompas", 58, tema(E, TEMA_CHAMADO, oitava=-1, transp=0), vel=0.65)
    f.rufo("caixa_el", 62, 0, 8, None, 0.2, 1.0, densidade=4)
    f.nota("riser", 62, 0, 8, None, 0.7)
    return f


# =============================================================================
#  ROTA DE GUERRA — "A Armada Escura" (Dó menor harmônico, 146 bpm)
# =============================================================================
ARMADA = [("C4", 0.75), ("C4", 0.25), ("Eb4", 0.5), ("D4", 0.5), ("B3", 1), ("G3", 1),
          ("Ab3", 0.75), ("Ab3", 0.25), ("C4", 0.5), ("B3", 0.5), ("G3", 2)]


@faixa
def rota_guerra():
    f = Faixa("rota_guerra", bpm=146, compassos=64, intro=0, reverb=(2.0, 0.02, 0.45), semente=111, humano=0.003,
              eco_tempos=(0.75, 0.5), eco_fb=0.28)
    E = Escala("C4", "menor_harm")
    orquestra(f, n=-1.0)
    bateria_eletronica(f, -1.0, grave=45.0)
    f.parte("reese", I.Baixo("reese", soltura=0.05, brilho=0.55, drive=2.4), nivel=-21, sala=0.0, duck=("bumbo", 5.0))
    f.parte("arp", I.Pluck("pulso", decai=0.1, brilho=0.55, q=2.5), nivel=-25, sala=0.15, eco=0.3, hp=250,
            duck=("bumbo", 3.0))
    f.parte("lead", I.Lead("supersaw", brilho=0.55), nivel=-21, sala=0.3, eco=0.2)
    f.parte("alarme", I.Lead("quadrada", brilho=0.4), nivel=-27, sala=0.3, eco=0.3, hp=400)

    A = ["Cm", "Cm", "Ab", "G"]
    B = ["Cm", "Ab", "Fm", "G"]
    C = ["Db", "Db", "Cm", "Cm", "Db", "Bb", "Ab", "G"]
    D = ["Cm", "Ab", "Eb", "G"]
    F2 = ["Fm", "Cm", "Db", "G"]

    def motor(c0, prog, vel=0.82):
        f.baixo("reese", c0, prog, "x.xx.xx.x.xx.x.x", oitava=1, vel=vel, legato=0.65, padrao=(0, 0, 2, 0, 0, 2, 0, 1, 0, 0))
        f.arpejo("arp", c0, prog, padrao=(0, 2, 1, 3, 2, 4, 3, 1), sub=0.25, centro=67, vel=0.45, n=4, legato=0.45)

    def bateria(c0, n, nivel=2):
        f.ritmo("bumbo", c0, "X..x..X...X..x.." if nivel >= 2 else "X.......X.......", n, vel=0.95)
        if nivel >= 1:
            f.ritmo("caixa_el", c0, "....X.......X..x", n, vel=0.85)
            f.ritmo("chimbal", c0, "xxXxxxXxxxXxxxXx", n, vel=0.55)
        if nivel >= 2:
            f.ritmo("taiko", c0, "X.....x.X.......", n, vel=0.8)
            f.ritmo("taiko_alto", c0, "....x..x....x.xx", n, vel=0.55)

    def armada(parte, c0, vel=0.85, oit=0):
        f.frase(parte, c0, ARMADA, vel=vel, transp=12 * oit)
        f.frase(parte, c0 + 2, ARMADA, vel=vel, transp=12 * oit)

    # A (0-7): sirenes — o motivo da Armada nos metais graves
    f.nota("braam", 0, 0, 4, "C1", 0.9)
    for c0 in (0, 4):
        motor(c0, A)
        bateria(c0, 4, 1 if c0 == 0 else 2)
        raizes(f, c0, A, 0.7, sub=False)
        timpanos_nas_trocas(f, c0, A, 0.75)
    armada("trombones", 0, 0.8, oit=-1)
    armada("trompas", 4, 0.85, oit=0)
    armada("trombones", 4, 0.8, oit=-1)
    f.frase("alarme", 0, [("G5", 2), ("Ab5", 2)] * 4, vel=0.5)
    # B (8-15): a TEG reage — tema no lead, cordas no ostinato
    f.nota("prato", 8, 0, 4, None, 0.85)
    for c0 in (8, 12):
        motor(c0, B)
        bateria(c0, 4, 2)
        ostinato(f, "spiccato", c0, B, sub=0.25, centro=55, vel=0.62, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.acordes("cordas", c0, B, n=4, centro=62, vel=0.55, aberto=True)
        timpanos_nas_trocas(f, c0, B, 0.8)
    f.frase("lead", 8, tema(E, TEMA_A), vel=0.8)
    f.frase("lead", 12, tema(E, TEMA_A), vel=0.85)
    f.frase("trompas", 12, tema(E, TEMA_A, oitava=-1), vel=0.8)
    # C (16-23): a frota inimiga — Réb (napolitano), coro e marteladas
    f.acordes("coro_grave", 16, C, n=3, centro=50, vel=0.65)
    f.acordes("coro", 16, C, n=3, centro=66, vel=0.55)
    f.acordes("cordas", 16, C, n=4, centro=60, vel=0.6, aberto=True)
    f.baixo("reese", 16, C, "x.......x.....x.", oitava=1, vel=0.8, legato=0.9)
    raizes(f, 16, C, 0.75, sub=False)
    f.ritmo("taiko", 16, "X.......X.......", 8, vel=0.85)
    f.ritmo("bumbo", 16, "X...............", 8, vel=0.8)
    f.frase("trompas", 16, ARMADA, vel=0.8, transp=1)
    f.frase("trompas", 20, ARMADA, vel=0.85, transp=1)
    f.frase("trompetes", 22, [("Ab4", 2), ("G4", 2), ("F4", 2), ("D4", 2)], vel=0.8)
    f.rufo("caixa_el", 22, 0, 8, None, 0.2, 1.0, densidade=4)
    f.nota("riser", 22, 0, 8, None, 0.8)
    # D (24-31): combate — resposta do tema contra o motivo da Armada
    f.nota("braam", 24, 0, 4, "C1", 1.0)
    f.nota("prato", 24, 0, 4, None, 0.95)
    for c0 in (24, 28):
        motor(c0, D, 0.85)
        bateria(c0, 4, 2)
        ostinato(f, "spiccato", c0, D, sub=0.25, centro=55, vel=0.62, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 2))
        f.acordes("cordas", c0, D, n=4, centro=64, vel=0.6, aberto=True)
        f.acordes("coro", c0, D, n=4, centro=67, vel=0.6)
        timpanos_nas_trocas(f, c0, D, 0.85)
    f.frase("lead", 24, tema(E, TEMA_B), vel=0.85)
    f.frase("trompas", 24, tema(E, TEMA_B, oitava=-1), vel=0.85)
    f.frase("trompetes", 28, tema(E, TEMA_B), vel=0.9)
    armada("trombones", 28, 0.75, oit=-1)
    # E (32-39): perseguição — alarme e baixo, quebra rítmica
    for c0 in (32, 36):
        motor(c0, A, 0.8)
        bateria(c0, 4, 1)
        f.ritmo("tons", c0, "..x..x..x..x.xxx", 4, vel=0.55)
    f.frase("alarme", 32, [("C6", 0.5), ("B5", 0.5), ("C6", 0.5), ("G5", 0.5)] * 4, vel=0.45)
    f.frase("lead", 36, [("G5", 0.5), ("Ab5", 0.5), ("G5", 0.5), ("F5", 0.5), ("Eb5", 1), ("D5", 1),
                         ("Eb5", 0.5), ("F5", 0.5), ("Eb5", 0.5), ("D5", 0.5), ("C5", 2),
                         ("Ab4", 1), ("C5", 1), ("Eb5", 1), ("Ab5", 1), ("G5", 2), ("B4", 2)], vel=0.7)
    armada("trompas", 36, 0.8)
    # F (40-47): virada
    for c0 in (40, 44):
        motor(c0, F2, 0.82)
        bateria(c0, 4, 2)
        f.acordes("cordas", c0, F2, n=4, centro=62, vel=0.6, aberto=True)
        f.acordes("trombones", c0, F2, n=3, centro=52, vel=0.65, ritmo="X.....x.x.......")
        timpanos_nas_trocas(f, c0, F2, 0.8)
    f.frase("violinos", 40, [("C6", 1.5), ("Ab5", 0.5), ("F5", 2), ("Eb5", 1.5), ("G5", 0.5), ("C6", 2),
                             ("Db6", 1.5), ("C6", 0.5), ("Ab5", 2), ("B5", 4)], vel=0.75)
    f.frase("lead", 44, [("C6", 1.5), ("Ab5", 0.5), ("F5", 2), ("Eb5", 1.5), ("G5", 0.5), ("C6", 2),
                         ("Db6", 1.5), ("F6", 0.5), ("Eb6", 1), ("Db6", 1), ("D6", 4)], vel=0.75)
    # G (48-55): o tema vence o motivo — metais, coro, tudo
    f.nota("braam", 48, 0, 4, "C1", 0.9)
    f.nota("prato", 48, 0, 4, None, 0.9)
    for c0 in (48, 52):
        motor(c0, B, 0.85)
        bateria(c0, 4, 2)
        ostinato(f, "spiccato", c0, B, sub=0.25, centro=55, vel=0.62, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.acordes("cordas", c0, B, n=4, centro=64, vel=0.65, aberto=True)
        f.acordes("coro", c0, B, n=3, centro=67, vel=0.65)
        timpanos_nas_trocas(f, c0, B, 0.85)
    f.frase("trompas", 48, tema(E, TEMA_A), vel=0.9)
    f.frase("trompetes", 52, tema(E, TEMA_A), vel=0.95)
    f.frase("lead", 52, tema(E, TEMA_A, oitava=1), vel=0.7)
    # H (56-63): a Armada volta — prepara o loop
    for c0 in (56, 60):
        motor(c0, A, 0.8)
        bateria(c0, 4, 1)
        raizes(f, c0, A, 0.7, sub=False)
    armada("trombones", 56, 0.8, oit=-1)
    f.frase("alarme", 60, [("G5", 2), ("Ab5", 2)] * 4, vel=0.4)
    f.rufo("caixa_el", 62, 0, 8, None, 0.2, 1.0, densidade=4)
    f.nota("riser", 62, 0, 8, None, 0.75)
    return f


# =============================================================================
#  CHEFE — "Colosso" (Lá menor, 156 bpm): motivo cromático do vilão
# =============================================================================
VILAO = [("A2", 0.5), ("Bb2", 0.5), ("A2", 0.5), ("G#2", 0.5), ("A2", 1), ("E3", 1),
         ("F3", 0.5), ("E3", 0.5), ("D#3", 0.5), ("E3", 0.5), ("Bb2", 2)]


@faixa
def chefe():
    f = Faixa("chefe", bpm=156, compassos=64, intro=0, reverb=(2.4, 0.02, 0.45), semente=121, humano=0.003,
              eco_tempos=(0.75, 0.5), eco_fb=0.25)
    E = Escala("A4", "eolio")
    orquestra(f, n=-0.5)
    f.parte("bumbo", I.Percussao("bumbo", grave=46.0, ini=160.0, decai=0.28, drive=2.2, clique=0.5), nivel=-20,
            sala=0.0, camara=0.15, chave=True)
    f.parte("reese", I.Baixo("reese", soltura=0.05, brilho=0.6, drive=2.6), nivel=-22, sala=0.0, duck=("bumbo", 5.0))
    f.parte("coro_m", I.Coro("baixo", "a", ataque=0.03, soltura=0.3, vozes=5), nivel=-21, sala=0.4)
    f.parte("coro_s", I.Coro("soprano", "a", ataque=0.05, soltura=0.4, vozes=5), nivel=-23, sala=0.45, hp=200)
    f.parte("bigorna", I.Percussao("bigorna", f=600.0), nivel=-26, sala=0.2, camara=0.4, pan=0.3)

    A = ["Am", "Bb", "Am", "E"]
    B = ["Am", "F", "Dm", "E"]
    C = ["F", "E", "Dm", "E", "F", "G", "Bb", "E"]
    D = ["Am", "F", "G", "Am"]
    D2 = ["Am", "F", ("G", 0.5), ("E", 0.5), "Am"]

    def furia(c0, prog, n_comp=4, vel=0.65):
        ostinato(f, "spiccato", c0, prog, sub=0.25, centro=57, vel=vel,
                 padrao=(0, 0, 1, 0, 2, 0, 1, 0, 0, 0, 1, 0, 2, 1, 2, 1))
        f.baixo("reese", c0, prog, "x.xx.xx.x.xx.xx.", oitava=1, vel=0.8, legato=0.6, padrao=(0, 0, 0, 0, 0, 2, 0, 0, 0, 1))

    def tambores(c0, n, nivel=2):
        f.ritmo("taiko", c0, "X..x..X.X..x..x." if nivel >= 2 else "X.......X.......", n, vel=0.95)
        f.ritmo("bumbo", c0, "X.......X.......", n, vel=0.85)
        if nivel >= 1:
            f.ritmo("taiko_alto", c0, "..x...x...x.x.xx", n, vel=0.6)
            f.ritmo("caixa", c0, "....X.......X...", n, vel=0.75)
        if nivel >= 2:
            f.ritmo("bigorna", c0, "x.....x.....x...", n, vel=0.5)

    def vilao(parte, c0, vel=0.9, oit=0):
        f.frase(parte, c0, VILAO, vel=vel, transp=12 * oit)
        f.frase(parte, c0 + 2, VILAO[:6] + [("C3", 0.5), ("B2", 0.5), ("Bb2", 0.5), ("B2", 0.5), ("E2", 2)], vel=vel,
                transp=12 * oit)

    # A (0-7): o colosso surge
    f.nota("braam", 0, 0, 4, "A0", 1.0)
    f.nota("prato", 0, 0, 4, None, 0.9)
    for c0 in (0, 4):
        furia(c0, A)
        tambores(c0, 4, 1 if c0 == 0 else 2)
        timpanos_nas_trocas(f, c0, A, 0.85)
        raizes(f, c0, A, 0.75, sub=False)
    vilao("trombones", 0, 0.9)
    vilao("coro_m", 0, 0.75, oit=1)
    vilao("trombones", 4, 0.95)
    vilao("trompas", 4, 0.85, oit=1)
    f.acordes("coro_s", 4, A, n=3, centro=69, vel=0.65, ritmo="X.......X.......")
    # B (8-15): o herói resiste — tema nas trompas contra o ostinato
    f.nota("braam", 8, 0, 2, "A0", 0.8)
    for c0 in (8, 12):
        furia(c0, B, vel=0.68)
        tambores(c0, 4, 2)
        timpanos_nas_trocas(f, c0, B, 0.85)
        f.acordes("cordas", c0, B, n=4, centro=62, vel=0.6, aberto=True)
        f.acordes("coro_m", c0, B, n=3, centro=52, vel=0.6)
    f.frase("trompas", 8, tema(E, TEMA_A), vel=0.9)
    f.frase("trompetes", 12, tema(E, TEMA_A), vel=0.9)
    f.frase("trompas", 12, tema(E, TEMA_A, oitava=-1), vel=0.85)
    # C (16-23): o vilão domina — coro, cromatismos, golpes
    f.acordes("coro_s", 16, C, n=4, centro=69, vel=0.7)
    f.acordes("coro_m", 16, C, n=3, centro=52, vel=0.7)
    f.acordes("trombones", 16, C, n=3, centro=50, vel=0.8, ritmo="X.....X.....X...")
    furia(16, C, vel=0.65)
    tambores(16, 8, 2)
    f.frase("violinos", 16, [("A5", 0.5), ("Bb5", 0.5), ("A5", 0.5), ("G#5", 0.5), ("A5", 2)] * 2 +
            [("C6", 0.5), ("B5", 0.5), ("Bb5", 0.5), ("A5", 0.5), ("G#5", 2), ("F5", 2), ("E5", 2)] +
            [("A5", 0.5), ("Bb5", 0.5), ("A5", 0.5), ("G#5", 0.5), ("A5", 2)] * 2 +
            [("D6", 0.5), ("C#6", 0.5), ("D6", 0.5), ("E6", 0.5), ("F6", 2), ("D6", 2), ("G#5", 2)], vel=0.7)
    f.rufo("timpano", 22, 0, 8, "E2", 0.3, 1.0, densidade=6)
    f.nota("riser", 22, 0, 8, None, 0.85)
    f.nota("reverso", 23, 2, 2, None, 0.8)
    # D (24-31): a resposta do herói — tema B pleno
    f.nota("braam", 24, 0, 4, "A0", 1.0)
    f.nota("prato", 24, 0, 4, None, 1.0)
    for c0, prog in ((24, D), (28, D2)):
        furia(c0, prog, vel=0.7)
        tambores(c0, 4, 2)
        timpanos_nas_trocas(f, c0, prog, 0.9)
        f.acordes("cordas", c0, prog, n=4, centro=64, vel=0.7, aberto=True)
        f.acordes("coro_s", c0, prog, n=4, centro=69, vel=0.7)
    f.frase("trompetes", 24, tema(E, TEMA_B), vel=0.95)
    f.frase("trompas", 24, tema(E, TEMA_B, oitava=-1), vel=0.9)
    f.frase("violinos", 28, tema(E, TEMA_B, oitava=1), vel=0.85)
    f.frase("trompetes", 28, tema(E, TEMA_B), vel=1.0)
    # E (32-39): fase dois do chefe — meio tempo pesado
    for c0 in (32, 36):
        f.ritmo("taiko", c0, "X.......X..X....", 4, vel=1.0)
        f.ritmo("bumbo", c0, "X.......X.......", 4, vel=0.9)
        f.ritmo("caixa", c0, "........X.......", 4, vel=0.85)
        f.baixo("reese", c0, A, "x.......x.x.....", oitava=1, vel=0.85, legato=0.9)
        f.acordes("coro_m", c0, A, n=4, centro=50, vel=0.75)
        raizes(f, c0, A, 0.8, sub=False)
    vilao("trombones", 32, 1.0)
    vilao("trompas", 32, 0.9, oit=1)
    vilao("coro_s", 36, 0.75, oit=2)
    vilao("trombones", 36, 1.0)
    f.nota("braam", 32, 0, 4, "A0", 0.9)
    f.nota("braam", 36, 0, 4, "Bb0", 0.9)
    # F (40-47): a máquina acelera
    for c0, prog in ((40, A), (44, ["F", "Dm", "Bb", "E"])):
        furia(c0, prog, vel=0.7)
        tambores(c0, 4, 2)
        timpanos_nas_trocas(f, c0, prog, 0.85)
        f.acordes("trombones", c0, prog, n=3, centro=50, vel=0.75, ritmo="X..X..X.X..X..X.")
    f.frase("violinos", 40, [("E6", 0.5), ("F6", 0.5), ("E6", 0.5), ("D#6", 0.5), ("E6", 2)] * 2 +
            [("F6", 0.5), ("E6", 0.5), ("D6", 0.5), ("C6", 0.5), ("B5", 2), ("G#5", 4)], vel=0.75)
    f.frase("trompas", 44, [("A4", 2), ("F4", 2), ("F4", 2), ("D4", 2), ("F4", 2), ("D4", 2), ("E4", 4)], vel=0.85)
    f.nota("prato", 44, 0, 4, None, 0.8)
    # G (48-55): o tema do herói, em fúria
    f.nota("braam", 48, 0, 4, "A0", 0.9)
    for c0, prog in ((48, B), (52, D2)):
        furia(c0, prog, vel=0.7)
        tambores(c0, 4, 2)
        timpanos_nas_trocas(f, c0, prog, 0.9)
        f.acordes("cordas", c0, prog, n=4, centro=64, vel=0.7, aberto=True)
        f.acordes("coro_s", c0, prog, n=3, centro=69, vel=0.7)
    f.frase("trompas", 48, tema(E, TEMA_A), vel=0.95)
    f.frase("trompetes", 52, tema(E, TEMA_A), vel=0.95)
    f.frase("violinos", 52, tema(E, TEMA_A, oitava=1), vel=0.8)
    # H (56-63): o colosso se ergue de novo (volta ao A)
    for c0 in (56, 60):
        furia(c0, A, vel=0.65)
        tambores(c0, 4, 1)
        raizes(f, c0, A, 0.75, sub=False)
    vilao("coro_m", 56, 0.8, oit=1)
    vilao("trombones", 60, 0.9)
    f.rufo("timpano", 62, 0, 8, "E2", 0.3, 1.0, densidade=6)
    f.nota("riser", 62, 0, 8, None, 0.8)
    f.nota("reverso", 63, 2, 2, None, 0.8)
    return f


# =============================================================================
#  CHEFE FINAL — "O Imperador de Zênite" (Si♭ menor, 140 bpm): órgão e coro
# =============================================================================
IMPERIO = [("Bb3", 1.5), ("Bb3", 0.5), ("F4", 1), ("Gb4", 0.5), ("F4", 0.5),
           ("Db4", 1), ("C4", 1), ("Bb3", 2)]


@faixa
def chefe_final():
    f = Faixa("chefe_final", bpm=140, compassos=64, intro=0, reverb=(3.6, 0.03, 0.5), semente=131, humano=0.003)
    E = Escala("Bb4", "eolio")
    H = Escala("Db4", "jonio")
    orquestra(f, n=-0.5)
    f.parte("orgao", I.Orgao(registros=(0.7, 1.0, 0.8, 0.45, 0.55, 0.35), ataque=0.06, soltura=0.8), nivel=-21,
            sala=0.55, hp=50)
    f.parte("orgao_ped", I.Orgao(registros=(1.0, 0.8, 0.4, 0.1, 0.0, 0.0), ataque=0.08, soltura=1.0), nivel=-25,
            sala=0.45)
    f.parte("coro_m", I.Coro("baixo", "o", ataque=0.06, soltura=0.4, vozes=5), nivel=-21, sala=0.5)
    f.parte("coro_s", I.Coro("soprano", "a", ataque=0.08, soltura=0.5, vozes=5), nivel=-22, sala=0.55, hp=200)
    f.parte("reese", I.Baixo("reese", soltura=0.05, brilho=0.5, drive=2.2), nivel=-24, sala=0.0, duck=("taiko", 4.0))
    f.parte("sino", I.Percussao("sino_tubular"), nivel=-24, sala=0.55)

    A = ["Bbm", "Gb", "Ebm", "F"]
    B = ["Bbm", "Gb", "Db", "F"]
    C = ["Gb", "F", "Ebm", "F", "Gb", "Ab", "Bbm", "F"]
    HA = ["Db", "Gb", "Ab", "Db"]
    HB = ["Db", "Bbm", "Ab", "Db"]

    def trono(c0, prog, vel=0.65, sub=0.25):
        ostinato(f, "spiccato", c0, prog, sub=sub, centro=58, vel=vel,
                 padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.baixo("reese", c0, prog, "x.x.x.x.x.x.x.x.", oitava=1, vel=0.75, legato=0.7, padrao=(0, 0, 2, 0))

    def tambores(c0, n, nivel=2):
        f.ritmo("taiko", c0, "X.....x.X.......", n, vel=0.95)
        if nivel >= 1:
            f.ritmo("caixa", c0, "....X.......X...", n, vel=0.7)
            f.ritmo("taiko_alto", c0, "....x..x....x.xx", n, vel=0.6)
        if nivel >= 2:
            f.ritmo("taiko", c0, "..........x...x.", n, vel=0.7)

    # A (0-7): o trono — órgão e o motivo imperial
    f.nota("sino", 0, 0, 8, "Bb2", 0.8)
    f.nota("braam", 0, 0, 4, "Bb0", 1.0)
    f.acordes("orgao", 0, A + A, n=4, centro=60, vel=0.7)
    f.baixo("orgao_ped", 0, A + A, "x...............", oitava=1, vel=0.8, legato=1.0)
    f.frase("coro_m", 0, IMPERIO, vel=0.8)
    f.frase("coro_m", 2, IMPERIO, vel=0.8, transp=-2)
    f.frase("trombones", 4, IMPERIO, vel=0.9, transp=-12)
    f.frase("trompas", 4, IMPERIO, vel=0.85)
    f.frase("trombones", 6, IMPERIO, vel=0.9, transp=-14)
    f.frase("trompas", 6, IMPERIO, vel=0.85, transp=-2)
    f.ritmo("taiko", 0, "X.......X.......", 4, vel=0.8)
    tambores(4, 4, 1)
    f.nota("sino", 4, 0, 8, "F2", 0.6)
    # B (8-15): a batalha — o tema da TEG em menor contra o império
    f.nota("prato", 8, 0, 4, None, 0.9)
    for c0, prog in ((8, A), (12, B)):
        trono(c0, prog)
        tambores(c0, 4, 2)
        timpanos_nas_trocas(f, c0, prog, 0.85)
        f.acordes("orgao", c0, prog, n=4, centro=62, vel=0.55)
        f.acordes("coro_s", c0, prog, n=3, centro=70, vel=0.6)
        raizes(f, c0, prog, 0.75, sub=False)
    f.frase("trompas", 8, tema(E, TEMA_A, oitava=-1), vel=0.9)
    f.frase("trompetes", 12, tema(E, TEMA_A), vel=0.9)
    f.frase("violinos", 12, tema(E, TEMA_A, oitava=1), vel=0.75)
    # C (16-23): a catedral — coro e órgão sozinhos, depois o crescendo
    f.acordes("orgao", 16, C, n=4, centro=62, vel=0.7)
    f.baixo("orgao_ped", 16, C, "x...............", oitava=1, vel=0.75, legato=1.0)
    f.acordes("coro_m", 16, C, n=4, centro=55, vel=0.7)
    f.acordes("coro_s", 16, C, n=4, centro=70, vel=0.7)
    f.frase("violinos", 20, [("Bb5", 1.5), ("Db6", 0.5), ("C6", 2), ("Ab5", 1.5), ("C6", 0.5), ("Bb5", 2),
                             ("Gb5", 1.5), ("Ab5", 0.5), ("Bb5", 2), ("A5", 4)], vel=0.75)
    f.ritmo("taiko", 20, "X.......X.......", 2, vel=0.85)
    f.rufo("timpano", 22, 0, 8, "F2", 0.3, 1.0, densidade=6)
    f.nota("riser", 22, 0, 8, None, 0.85)
    f.nota("sino", 20, 0, 8, "Bb2", 0.6)
    # D (24-31): o império contra-ataca — tudo
    f.nota("braam", 24, 0, 4, "Bb0", 1.0)
    f.nota("prato", 24, 0, 4, None, 1.0)
    for c0, prog in ((24, A), (28, B)):
        trono(c0, prog, vel=0.7)
        tambores(c0, 4, 2)
        timpanos_nas_trocas(f, c0, prog, 0.9)
        f.acordes("orgao", c0, prog, n=4, centro=62, vel=0.65)
        f.acordes("coro_m", c0, prog, n=3, centro=55, vel=0.7)
        f.acordes("cordas", c0, prog, n=4, centro=64, vel=0.65, aberto=True)
    f.frase("trombones", 24, IMPERIO, vel=1.0, transp=-12)
    f.frase("trombones", 26, IMPERIO, vel=1.0, transp=-14)
    f.frase("trompas", 24, IMPERIO, vel=0.9)
    f.frase("trompas", 26, IMPERIO, vel=0.9, transp=-2)
    f.frase("trompetes", 28, tema(E, TEMA_B), vel=0.95)
    f.frase("coro_s", 28, tema(E, TEMA_B), vel=0.75)
    # E (32-39): a virada — o tema do herói em Ré bemol maior
    f.nota("prato", 32, 0, 4, None, 0.9)
    for c0, prog in ((32, HA), (36, HB)):
        trono(c0, prog, vel=0.65)
        tambores(c0, 4, 2)
        timpanos_nas_trocas(f, c0, prog, 0.85)
        f.acordes("cordas", c0, prog, n=4, centro=65, vel=0.7, aberto=True)
        f.acordes("coro_s", c0, prog, n=4, centro=70, vel=0.7)
        raizes(f, c0, prog, 0.8, sub=False)
    f.frase("trompas", 32, tema(H, TEMA_A), vel=0.95)
    f.frase("trompetes", 36, tema(H, TEMA_B), vel=1.0)
    f.frase("violinos", 36, tema(H, TEMA_B, oitava=1), vel=0.85)
    f.nota("sino", 32, 0, 8, "Db3", 0.6)
    # F (40-47): o império resiste — órgão e motivo, tempos fortes
    for c0 in (40, 44):
        trono(c0, A, vel=0.68)
        tambores(c0, 4, 2)
        f.acordes("orgao", c0, A, n=4, centro=62, vel=0.7, ritmo="X.......X...X...")
        f.baixo("orgao_ped", c0, A, "x...............", oitava=1, vel=0.75, legato=1.0)
        timpanos_nas_trocas(f, c0, A, 0.85)
    f.frase("coro_m", 40, IMPERIO, vel=0.9)
    f.frase("coro_m", 42, IMPERIO, vel=0.9, transp=-2)
    f.frase("trombones", 44, IMPERIO, vel=1.0, transp=-12)
    f.frase("trompas", 44, IMPERIO, vel=0.9)
    f.frase("trombones", 46, IMPERIO, vel=1.0, transp=-14)
    f.frase("coro_s", 44, [("F5", 4), ("Gb5", 4), ("Gb5", 4), ("F5", 4)], vel=0.65)
    f.nota("braam", 44, 0, 4, "Bb0", 0.9)
    # G (48-55): luta final — as duas ideias se cruzam
    for c0, prog in ((48, B), (52, C[4:])):
        trono(c0, prog, vel=0.7)
        tambores(c0, 4, 2)
        timpanos_nas_trocas(f, c0, prog, 0.9)
        f.acordes("cordas", c0, prog, n=4, centro=64, vel=0.7, aberto=True)
        f.acordes("coro_s", c0, prog, n=3, centro=70, vel=0.7)
        f.acordes("orgao", c0, prog, n=4, centro=60, vel=0.55)
    f.frase("trompas", 48, tema(E, TEMA_A), vel=0.95)
    f.frase("trompetes", 52, [("Bb4", 1.5), ("Db5", 0.5), ("Eb5", 2), ("Eb5", 1.5), ("F5", 0.5), ("Gb5", 2),
                              ("F5", 1.5), ("Db5", 0.5), ("Bb4", 2), ("C5", 2), ("A4", 2)], vel=0.95)
    f.nota("prato", 52, 0, 4, None, 0.85)
    # H (56-63): o sino — o trono espera (volta ao A)
    f.nota("sino", 56, 0, 8, "Bb2", 0.7)
    f.acordes("orgao", 56, A + A, n=4, centro=60, vel=0.6)
    f.baixo("orgao_ped", 56, A + A, "x...............", oitava=1, vel=0.75, legato=1.0)
    f.acordes("coro_m", 56, A + A, n=3, centro=55, vel=0.6)
    f.ritmo("taiko", 56, "X.......X.......", 6, vel=0.8)
    f.rufo("timpano", 62, 0, 8, "F2", 0.3, 1.0, densidade=6)
    f.nota("riser", 62, 0, 8, None, 0.8)
    return f


# =============================================================================
#  PORTAL — "Além do Portal" (Fá# menor, 132 bpm): dimensional, vítreo, urgente
# =============================================================================
@faixa
def portal():
    f = Faixa("portal", bpm=132, compassos=56, intro=0, reverb=(4.0, 0.03, 0.7), semente=141, humano=0.003,
              eco_tempos=(0.75, 0.5), eco_fb=0.38)
    E = Escala("F#4", "eolio")
    orquestra(f, n=-1.0)
    bateria_eletronica(f, -1.5, grave=47.0)
    f.parte("vidro", I.PadVidro(ataque=0.8, soltura=2.0, brilho=0.85), nivel=-25, sala=0.5, chorus=(0.3, 3.0, 0.4),
            duck=("bumbo", 4.0))
    f.parte("sinos", I.FM("vidro", brilho=1.0), nivel=-26, sala=0.5, eco=0.4, hp=400)
    f.parte("arp", I.Pluck("tri", decai=0.16, brilho=0.7, q=1.8), nivel=-25, sala=0.2, eco=0.4, hp=300,
            duck=("bumbo", 3.0))
    f.parte("baixo", I.Baixo("pulso", soltura=0.06, brilho=0.5, drive=1.6), nivel=-22, sala=0.0, duck=("bumbo", 4.0))
    f.parte("lead", I.Lead("supersaw", brilho=0.65, vibrato=1.2), nivel=-22, sala=0.35, eco=0.3)

    A = ["F#m", "D", "E", "F#m"]
    B = ["F#m", "D", "A", "F#m"]
    C = ["Bm", "D", "C#sus4", "C#", "Bm", "D", "Esus4", "E"]
    D2 = ["D", "E", "C#m", "F#m"]

    def fenda(c0, prog, vel=0.5):
        f.arpejo("arp", c0, prog, padrao=(0, 2, 4, 2, 1, 3, 5, 3), sub=0.25, centro=69, vel=vel, n=4, legato=0.5)
        f.baixo("baixo", c0, prog, "x..x..x.x..x..x.", oitava=1, vel=0.75, legato=0.6, padrao=(0, 0, 2, 0, 0, 1))
        f.acordes("vidro", c0, prog, n=4, centro=66, vel=0.5)

    def bateria(c0, n, nivel=2):
        f.ritmo("bumbo", c0, "X.......X......." if nivel < 2 else "X.....x.X.......", n, vel=0.9)
        if nivel >= 1:
            f.ritmo("caixa_el", c0, "....X.......X...", n, vel=0.75)
            f.ritmo("chimbal", c0, "x.x.x.x.x.x.x.x." if nivel == 1 else "xxXxxxXxxxXxxxXx", n, vel=0.5)
        if nivel >= 2:
            f.ritmo("taiko", c0, "X.........x.....", n, vel=0.7)

    # A (0-7): a passagem se abre
    f.nota("braam", 0, 0, 4, "F#1", 0.75)
    for c0 in (0, 4):
        fenda(c0, A)
        raizes(f, c0, A, 0.6, sub=False)
    bateria(4, 4, 1)
    f.frase("sinos", 0, tema(E, TEMA_CHAMADO, oitava=1), vel=0.5)
    f.frase("sinos", 2, tema(E, TEMA_CHAMADO, oitava=1), vel=0.45, transp=-2)
    f.acordes("coro", 4, A, n=3, centro=69, vel=0.45)
    # B (8-15): o tema atravessa o portal
    f.nota("prato", 8, 0, 4, None, 0.8)
    for c0 in (8, 12):
        fenda(c0, A)
        bateria(c0, 4, 2)
        ostinato(f, "spiccato", c0, A, sub=0.25, centro=57, vel=0.55, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.acordes("cordas", c0, A, n=4, centro=62, vel=0.5, aberto=True)
        timpanos_nas_trocas(f, c0, A, 0.7)
    f.frase("lead", 8, tema(E, TEMA_A), vel=0.8)
    f.frase("trompas", 12, tema(E, TEMA_A, oitava=-1), vel=0.85)
    f.frase("lead", 12, tema(E, TEMA_A, oitava=1), vel=0.65)
    # C (16-23): entre dimensões — suspensões, coro
    f.acordes("coro", 16, C, n=3, centro=69, vel=0.6)
    f.acordes("coro_grave", 16, C, n=3, centro=52, vel=0.55)
    f.acordes("vidro", 16, C, n=4, centro=66, vel=0.55)
    f.baixo("baixo", 16, C, "x.......x.......", oitava=1, vel=0.7, legato=0.9)
    raizes(f, 16, C, 0.7, sub=False)
    f.arpejo("sinos", 16, C, padrao=(4, 2, 3, 1, None, 2, 4, None), sub=0.5, centro=81, vel=0.35, n=4, legato=1.0)
    f.ritmo("bumbo", 16, "X...............", 6, vel=0.8)
    f.frase("violinos", 18, [("F#5", 2), ("E5", 1), ("D5", 1), ("E#5", 4), ("D5", 2), ("C#5", 1), ("B4", 1),
                             ("C#5", 4)], vel=0.65)
    f.rufo("caixa_el", 22, 0, 8, None, 0.2, 1.0, densidade=4)
    f.nota("riser", 22, 0, 8, None, 0.85)
    # D (24-31): a travessia — resposta do tema, tudo junto
    f.nota("braam", 24, 0, 4, "F#1", 0.9)
    f.nota("prato", 24, 0, 4, None, 0.9)
    for c0 in (24, 28):
        fenda(c0, B, 0.5)
        bateria(c0, 4, 2)
        ostinato(f, "spiccato", c0, B, sub=0.25, centro=57, vel=0.6, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.acordes("cordas", c0, B, n=4, centro=64, vel=0.6, aberto=True)
        f.acordes("coro", c0, B, n=3, centro=69, vel=0.6)
        timpanos_nas_trocas(f, c0, B, 0.85)
    f.frase("lead", 24, tema(E, TEMA_B), vel=0.85)
    f.frase("trompas", 24, tema(E, TEMA_B, oitava=-1), vel=0.85)
    f.frase("trompetes", 28, tema(E, TEMA_B), vel=0.9)
    f.frase("lead", 28, tema(E, TEMA_B, oitava=1), vel=0.7)
    # E (32-39): distorção — meio tempo, sinos invertidos
    for c0 in (32, 36):
        fenda(c0, D2, 0.45)
        bateria(c0, 4, 1)
    f.frase("sinos", 32, [("C#6", 1), ("A5", 1), ("F#5", 1), ("E5", 1), ("G#5", 2), ("B5", 2),
                          ("G#5", 1), ("E5", 1), ("C#5", 2), ("F#5", 4)], vel=0.45)
    f.frase("trompas", 36, [("A4", 2), ("B4", 2), ("G#4", 4), ("E4", 2), ("C#4", 2), ("F#4", 4)], vel=0.7)
    f.nota("reverso", 39, 2, 2, None, 0.7)
    # F (40-47): o tema em orquestra plena
    f.nota("braam", 40, 0, 4, "F#1", 0.85)
    for c0 in (40, 44):
        fenda(c0, A, 0.45)
        bateria(c0, 4, 2)
        ostinato(f, "spiccato", c0, A, sub=0.25, centro=57, vel=0.6, padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.acordes("cordas", c0, A, n=4, centro=64, vel=0.6, aberto=True)
        f.acordes("trombones", c0, A, n=3, centro=52, vel=0.6, ritmo="X.....x.x.......")
        timpanos_nas_trocas(f, c0, A, 0.8)
    f.frase("trompas", 40, tema(E, TEMA_A), vel=0.9)
    f.frase("trompetes", 44, tema(E, TEMA_A), vel=0.9)
    f.frase("violinos", 44, tema(E, TEMA_A, oitava=1), vel=0.75)
    # G (48-55): a passagem se fecha (volta ao A)
    for c0 in (48, 52):
        fenda(c0, A, 0.5)
        bateria(c0, 4, 1)
        raizes(f, c0, A, 0.6, sub=False)
    f.acordes("coro", 48, A + A, n=3, centro=69, vel=0.45)
    f.frase("sinos", 48, tema(E, TEMA_CHAMADO, oitava=1), vel=0.45)
    f.rufo("caixa_el", 54, 0, 8, None, 0.2, 0.9, densidade=4)
    f.nota("riser", 54, 0, 8, None, 0.75)
    return f


# =============================================================================
#  ZÊNITE — "O Zênite" (Ré menor → Ré maior, 124 bpm): a última fronteira
# =============================================================================
@faixa
def zenite():
    f = Faixa("zenite", bpm=124, compassos=56, intro=0, reverb=(3.4, 0.03, 0.55), semente=151, humano=0.003)
    M = Escala("D4", "eolio")
    J = Escala("D4", "jonio")
    orquestra(f, n=-0.5)
    f.parte("piano", I.Piano(brilho=0.75, soltura=0.4), nivel=-24, sala=0.35)
    f.parte("celesta", I.FM("celesta"), nivel=-26, sala=0.45, eco=0.3)
    f.parte("baixo", I.Baixo("synth", soltura=0.06, brilho=0.45, drive=1.5), nivel=-23, sala=0.0, duck=("taiko", 3.0))
    f.parte("pad", I.PadAnalogico(ataque=0.8, soltura=1.5, corte=1200.0, movimento=0.3), nivel=-27, sala=0.4, hp=150)

    A = ["Dm", "Bb", "C", "Dm"]
    B = ["Dm", "Bb", "F", "C"]
    C = ["Gm", "Dm", "Bb", "F", "Gm", "Dm", "Eb", "A"]
    MA = ["D", "G", "A", "D"]
    MB = ["D", "Bm", "G", "D"]
    E2 = ["Bb", "C", "Am", "Dm"]

    def avanço(c0, prog, vel=0.62, sub=0.25):
        ostinato(f, "spiccato", c0, prog, sub=sub, centro=55, vel=vel,
                 padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.baixo("baixo", c0, prog, "x.x.x.x.x.x.x.x.", oitava=1, vel=0.7, legato=0.7, padrao=(0, 0, 2, 0))

    def tambores(c0, n, nivel=2):
        f.ritmo("taiko", c0, "X.....x.X..x....", n, vel=0.9)
        if nivel >= 1:
            f.ritmo("caixa", c0, "....X.......X..x", n, vel=0.7)
            f.ritmo("taiko_alto", c0, "....x..x....x.xx", n, vel=0.55)

    # A (0-7): a subida ao Zênite — piano e ostinato
    f.nota("braam", 0, 0, 4, "D1", 0.8)
    for c0 in (0, 4):
        f.arpejo("piano", c0, A, padrao=(0, 2, 1, 3, 2, 4, 3, 2), sub=0.5, centro=62, vel=0.55, n=4, legato=0.9)
        f.acordes("pad", c0, A, n=3, centro=62, vel=0.5)
        raizes(f, c0, A, 0.65)
    avanço(4, A, vel=0.55)
    tambores(4, 4, 1)
    f.frase("trompas", 4, tema(M, TEMA_A), vel=0.75)
    # B (8-15): a resposta em menor, tudo crescendo
    f.nota("prato", 8, 0, 4, None, 0.85)
    for c0 in (8, 12):
        avanço(c0, B)
        tambores(c0, 4, 2)
        f.acordes("cordas", c0, B, n=4, centro=64, vel=0.6, aberto=True)
        f.acordes("coro", c0, B, n=3, centro=69, vel=0.55)
        timpanos_nas_trocas(f, c0, B, 0.8)
        raizes(f, c0, B, 0.75, sub=False)
    f.frase("trompetes", 8, tema(M, TEMA_B), vel=0.85)
    f.frase("trompas", 8, tema(M, TEMA_B, oitava=-1), vel=0.8)
    f.frase("violinos", 12, tema(M, TEMA_B, oitava=1), vel=0.75)
    f.frase("trompetes", 12, tema(M, TEMA_B), vel=0.9)
    # C (16-23): a última batalha antes do trono — tensão
    f.acordes("cordas", 16, C, n=4, centro=62, vel=0.6, aberto=True)
    f.acordes("coro_grave", 16, C, n=3, centro=52, vel=0.6)
    f.acordes("trombones", 16, C, n=3, centro=50, vel=0.7, ritmo="X.......X.......")
    avanço(16, C, vel=0.58, sub=0.5)
    raizes(f, 16, C, 0.75, sub=False)
    f.ritmo("taiko", 16, "X.......X.......", 6, vel=0.85)
    f.frase("violinos", 16, [("D6", 1.5), ("Bb5", 0.5), ("G5", 2), ("A5", 1.5), ("F5", 0.5), ("D5", 2),
                             ("F5", 1.5), ("D5", 0.5), ("Bb4", 2), ("C5", 1.5), ("A4", 0.5), ("F4", 2),
                             ("Bb4", 1.5), ("D5", 0.5), ("G5", 2), ("A5", 1.5), ("D5", 0.5), ("F5", 2),
                             ("G5", 2), ("Bb5", 2), ("C#6", 4)], vel=0.7)
    f.rufo("timpano", 22, 0, 8, "A1", 0.3, 1.0, densidade=6)
    f.nota("riser", 22, 0, 8, None, 0.9)
    f.nota("reverso", 23, 2, 2, None, 0.8)
    # D (24-31): Ré MAIOR — o tema da TEG enfim triunfante
    f.nota("braam", 24, 0, 4, "D1", 0.9)
    f.nota("prato", 24, 0, 4, None, 1.0)
    for c0, prog in ((24, MA), (28, MB)):
        avanço(c0, prog, vel=0.65)
        tambores(c0, 4, 2)
        f.acordes("cordas", c0, prog, n=4, centro=66, vel=0.7, aberto=True)
        f.acordes("coro", c0, prog, n=4, centro=71, vel=0.7)
        f.acordes("trombones", c0, prog, n=3, centro=54, vel=0.65, ritmo="X.....x.x.......")
        timpanos_nas_trocas(f, c0, prog, 0.9)
        raizes(f, c0, prog, 0.8, sub=False)
        f.arpejo("celesta", c0, prog, padrao=(4, 2, 3, 1, 4, 2, 5, 3), sub=0.25, centro=81, vel=0.35, n=4, legato=0.8)
    f.frase("trompas", 24, tema(J, TEMA_A), vel=0.95)
    f.frase("violinos", 24, tema(J, TEMA_A, oitava=1), vel=0.8)
    f.frase("trompetes", 28, tema(J, TEMA_B), vel=1.0)
    f.frase("trompas", 28, tema(J, TEMA_B, oitava=-1), vel=0.9)
    f.nota("prato", 28, 0, 4, None, 0.85)
    # E (32-39): a sombra volta — menor, piano e cordas
    for c0 in (32, 36):
        f.arpejo("piano", c0, E2, padrao=(0, 2, 1, 3, 2, 4, 3, 2), sub=0.5, centro=62, vel=0.55, n=4, legato=0.9)
        f.acordes("cordas", c0, E2, n=4, centro=62, vel=0.5, aberto=True)
        raizes(f, c0, E2, 0.65)
    avanço(36, E2, vel=0.55)
    tambores(36, 4, 1)
    f.frase("violinos", 32, [("F5", 1.5), ("D5", 0.5), ("Bb4", 2), ("G5", 1.5), ("E5", 0.5), ("C5", 2),
                             ("E5", 1.5), ("C5", 0.5), ("A4", 2), ("A4", 4)], vel=0.6)
    f.frase("trompas", 36, tema(M, TEMA_CHAMADO), vel=0.75)
    f.frase("trompas", 38, [("F4", 1.5), ("A4", 0.5), ("A4", 2), ("D4", 4)], vel=0.75)
    # F (40-47): a escalada final, menor
    f.nota("braam", 40, 0, 4, "D1", 0.85)
    for c0 in (40, 44):
        avanço(c0, A)
        tambores(c0, 4, 2)
        f.acordes("cordas", c0, A, n=4, centro=64, vel=0.65, aberto=True)
        f.acordes("coro", c0, A, n=3, centro=69, vel=0.6)
        timpanos_nas_trocas(f, c0, A, 0.85)
        raizes(f, c0, A, 0.75, sub=False)
    f.frase("trompas", 40, tema(M, TEMA_A), vel=0.9)
    f.frase("trompetes", 44, tema(M, TEMA_A), vel=0.95)
    f.frase("violinos", 44, tema(M, TEMA_A, oitava=1), vel=0.8)
    # G (48-55): maior outra vez, depois prepara a volta
    for c0, prog in ((48, MA), (52, ["Bb", "C", "Bb", "A"])):
        avanço(c0, prog, vel=0.6)
        tambores(c0, 4, 2 if c0 == 48 else 1)
        f.acordes("cordas", c0, prog, n=4, centro=66, vel=0.6, aberto=True)
        f.acordes("pad", c0, prog, n=3, centro=62, vel=0.5)
        raizes(f, c0, prog, 0.75, sub=False)
    f.frase("trompas", 48, tema(J, TEMA_A), vel=0.85)
    f.frase("trompetes", 52, [("D5", 2), ("F5", 2), ("E5", 2), ("C5", 2), ("D5", 2), ("F5", 2), ("E5", 4)], vel=0.75)
    f.rufo("timpano", 54, 0, 8, "A1", 0.3, 0.9, densidade=6)
    f.nota("riser", 54, 0, 8, None, 0.75)
    return f


# =============================================================================
#  VITÓRIA — fanfarra curta (Ré maior), sem loop
# =============================================================================
@faixa
def vitoria():
    f = Faixa("vitoria", bpm=120, compassos=3, intro=0, loop=False, cauda=4.0, reverb=(2.6, 0.02, 0.6), semente=161)
    orquestra(f, n=-0.5)
    f.parte("celesta", I.FM("celesta"), nivel=-24, sala=0.5, eco=0.3)
    f.frase("trompetes", 0, [("A4", 0.33), ("A4", 0.33), ("A4", 0.34), ("D5", 1.5), ("C#5", 0.5), ("D5", 0.5),
                             ("F#5", 0.5), ("E5", 1), ("G5", 1), ("F#5", 1), ("E5", 1), ("F#5", 4)], vel=0.95)
    f.frase("trompas", 0, [(None, 1), ("F#4", 1.5), ("E4", 0.5), ("F#4", 1), ("A4", 1), ("B4", 1), ("A4", 1),
                           ("C#5", 1), ("A4", 4)], vel=0.85)
    f.frase("trombones", 0, [(None, 1), ("D3", 3), ("G2", 2), ("A2", 2), ("D3", 4)], vel=0.85)
    f.acordes("cordas", 0, [("D", 0.25), ("D", 0.75), ("G", 0.5), ("A", 0.5), "D"], n=4, centro=64, vel=0.7, aberto=True)
    f.acordes("coro", 1, [("G", 0.5), ("A", 0.5), "D"], n=3, centro=71, vel=0.6)
    f.arpejo("celesta", 2, ["D"], padrao=(0, 1, 2, 3, 4, 5, 6, 7), sub=0.25, centro=74, vel=0.45, n=4, legato=2.0)
    f.baixo("contrabaixo", 0, [("D", 0.25), ("D", 0.75), ("G", 0.5), ("A", 0.5), "D"], oitava=2, vel=0.8, legato=1.0)
    f.nota("sub", 2, 0, 4, "D1", 0.6)
    f.ritmo("timpano", 0, "x.x.x...........", 1, altura="D2", vel=0.8)
    f.nota("timpano", 1, 0, 1, "G1", 0.85)
    f.nota("timpano", 1, 2, 1, "A1", 0.85)
    f.rufo("timpano", 2, 0, 3, "D2", 0.4, 1.0, densidade=8)
    f.nota("prato", 2, 0, 4, None, 0.9)
    f.nota("taiko", 2, 0, 1, None, 0.9)
    return f


# =============================================================================
#  DERROTA — lamento curto (Ré menor), sem loop
# =============================================================================
@faixa
def derrota():
    f = Faixa("derrota", bpm=66, compassos=2, intro=0, loop=False, cauda=4.5, reverb=(3.2, 0.03, 0.45), semente=171)
    orquestra(f, n=-1.0)
    f.parte("piano", I.Piano(brilho=0.5, soltura=1.2), nivel=-22, sala=0.5)
    f.frase("trompas", 0, [("A4", 1), ("G4", 0.5), ("F4", 0.5), ("E4", 1), ("D4", 1), ("C#4", 2), ("D4", 2)], vel=0.65)
    f.acordes("cordas", 0, [("Dm", 0.5), ("Bb", 0.5), ("Gm6", 0.5), ("A", 0.25), ("Dm", 0.25)], n=4, centro=60,
              vel=0.55, aberto=True)
    f.acordes("coro_grave", 0, [("Dm", 0.5), ("Bb", 0.5), ("Gm", 0.5), ("A", 0.25), ("Dm", 0.25)], n=3, centro=50,
              vel=0.45)
    f.baixo("contrabaixo", 0, [("D", 0.5), ("Bb", 0.5), ("G", 0.5), ("A", 0.25), ("D", 0.25)], oitava=2, vel=0.7,
            legato=1.0)
    f.frase("piano", 0, [("D5", 1), ("F5", 1), ("D5", 1), ("Bb4", 1), ("G4", 1), ("Bb4", 1), ("A4", 1), ("D4", 1)],
            vel=0.45)
    f.nota("timpano", 0, 0, 2, "D2", 0.6)
    f.nota("timpano", 1, 3, 1, "D2", 0.5)
    f.nota("gongo" if "gongo" in f.partes else "braam", 0, 0, 4, "D1", 0.45)
    return f


# =============================================================================
#  PRÓLOGO — "Antes da Tempestade" (Ré menor, 72 bpm): sob a narração
# =============================================================================
@faixa
def prologo():
    f = Faixa("prologo", bpm=72, compassos=32, intro=2, reverb=(4.0, 0.035, 0.55), semente=181, eco_tempos=(0.75, 1.0),
              eco_fb=0.38)
    E = Escala("D4", "eolio")
    orquestra(f, n=-1.0)
    f.parte("piano", I.Piano(brilho=0.6, soltura=0.9), nivel=-22, sala=0.5, eco=0.12)
    f.parte("celesta", I.FM("celesta", brilho=0.85), nivel=-26, sala=0.5, eco=0.35)
    f.parte("harpa", I.Dedilhado("harpa", 0.998, 0.5), nivel=-25, sala=0.5, eco=0.2)
    f.parte("pad", I.PadAnalogico(ataque=2.5, soltura=3.0, corte=900.0, movimento=0.3), nivel=-25, sala=0.45, hp=100)
    f.parte("tremolo", I.Cordas(ataque=0.4, soltura=1.0, brilho=0.4, tremolo=0.6), nivel=-25, sala=0.45, hp=60)

    A = ["Dm", "Bb", "F", "C"]
    A2 = ["Gm", "Bb", "C", "A"]
    B = ["Dm", "Eb", "Dm", "A"]
    C1 = ["Dm", "Bb", "F", "C"]
    C2 = ["Gm", "Bb", ("C", 0.5), ("A", 0.5), "Dm"]
    D = ["Bb", "F", "Gm", "A"]

    # introdução: o espaço em silêncio
    f.acordes("pad", -2, ["Dm", "Dm"], n=3, centro=60, vel=0.5)
    f.nota("sub", -2, 0, 8, "D1", 0.45)
    f.frase("celesta", -2, tema(E, TEMA_CHAMADO, oitava=1), vel=0.45)
    f.frase("celesta", -1, [("F5", 1.5), ("A5", 0.5), ("A5", 2)], vel=0.4)
    # A (0-7): a galáxia em paz — piano e cordas
    for c0, prog in ((0, A), (4, A2)):
        f.arpejo("piano", c0, prog, padrao=(0, 2, 3, 4, 3, 2), sub=2 / 3, centro=60, vel=0.5, n=4, legato=1.4)
        f.acordes("cordas", c0, prog, n=4, centro=60, vel=0.42, aberto=True)
        f.acordes("pad", c0, prog, n=3, centro=60, vel=0.4)
        raizes(f, c0, prog, 0.55)
    f.frase("trompas", 4, tema(E, TEMA_A), vel=0.55)
    # B (8-15): a ameaça — o motivo da Armada, grave
    for c0 in (8, 12):
        f.acordes("tremolo", c0, B, n=3, centro=50, vel=0.55)
        f.acordes("coro_grave", c0, B, n=3, centro=50, vel=0.5)
        f.baixo("contrabaixo", c0, B, "x...............", oitava=2, vel=0.6, legato=1.0)
        f.nota("timpano", c0, 0, 1, "D2", 0.5)
        f.nota("timpano", c0 + 2, 0, 1, "D2", 0.55)
        f.nota("taiko", c0 + 3, 2, 1, None, 0.4)
    f.frase("trombones", 8, ARMADA, vel=0.6, transp=2 - 12)
    f.frase("trombones", 10, ARMADA, vel=0.65, transp=2 - 12)
    f.frase("trompas", 12, ARMADA, vel=0.65, transp=2)
    f.frase("trompas", 14, ARMADA, vel=0.7, transp=2)
    f.nota("braam", 12, 0, 4, "D1", 0.45)
    f.nota("reverso", 15, 2, 2, None, 0.5)
    # C (16-23): a TEG responde — o tema nas cordas, esperança
    for c0, prog in ((16, C1), (20, C2)):
        f.acordes("cordas", c0, prog, n=4, centro=62, vel=0.5, aberto=True)
        f.arpejo("harpa", c0, prog, padrao=(0, 1, 2, 3, 4, 3, 2, 1), sub=0.5, centro=60, vel=0.4, n=4, legato=2.0)
        raizes(f, c0, prog, 0.6)
        timpanos_nas_trocas(f, c0, prog, 0.45)
    f.frase("violinos", 16, tema(E, TEMA_B), vel=0.6)
    f.frase("violinos", 20, tema(E, TEMA_A, oitava=1), vel=0.62)
    f.frase("trompas", 20, tema(E, TEMA_A), vel=0.6)
    f.acordes("coro", 20, C2, n=3, centro=69, vel=0.45)
    # D (24-31): o horizonte — calma, volta ao começo
    for c0 in (24, 28):
        f.arpejo("piano", c0, D, padrao=(0, 2, 3, 4, 3, 2), sub=2 / 3, centro=60, vel=0.45, n=4, legato=1.4)
        f.acordes("pad", c0, D, n=3, centro=60, vel=0.45)
        f.acordes("cordas", c0, D, n=4, centro=60, vel=0.4, aberto=True)
        raizes(f, c0, D, 0.5)
    f.frase("celesta", 24, tema(E, TEMA_A, oitava=1), vel=0.42)
    f.frase("trompas", 28, [("D4", 1.5), ("C4", 0.5), ("A3", 2), ("Bb3", 2), ("C4", 2), ("D4", 2), ("E4", 2),
                            ("C#4", 4)], vel=0.5)
    return f


# =============================================================================
#  CINEMÁTICA — "Ataque à Aurora" (Dó menor, 100 bpm): ação e urgência
# =============================================================================
@faixa
def cinematica():
    f = Faixa("cinematica", bpm=100, compassos=44, intro=0, reverb=(2.8, 0.025, 0.5), semente=191, humano=0.003)
    E = Escala("C4", "eolio")
    orquestra(f, n=-0.5)
    f.parte("alarme", I.Lead("quadrada", brilho=0.35), nivel=-28, sala=0.35, eco=0.3, hp=400)
    f.parte("reese", I.Baixo("reese", soltura=0.06, brilho=0.45, drive=2.0), nivel=-24, sala=0.0, duck=("taiko", 4.0))
    f.parte("tremolo", I.Cordas(ataque=0.15, soltura=0.6, brilho=0.6, tremolo=0.7), nivel=-23, sala=0.4, hp=150)

    A = ["Cm", "Cm", "Ab", "G"]
    B = ["Cm", "Ab", "Fm", "G"]
    C = ["Db", "C", "Db", "C", "Bbm", "C", "Db", "G"]
    D = ["Cm", "Ab", "Bb", "Cm"]
    E2 = ["Cm", "Ab", "Eb", "Cm"]

    def pulso(c0, prog, vel=0.65):
        ostinato(f, "spiccato", c0, prog, sub=0.25, centro=55, vel=vel,
                 padrao=(0, 0, 2, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 2, 1, 0))
        f.baixo("reese", c0, prog, "x..x..x.x..x..x.", oitava=1, vel=0.75, legato=0.7)

    def tambores(c0, n, nivel=2):
        f.ritmo("taiko", c0, "X.....x.X.......", n, vel=0.9)
        if nivel >= 1:
            f.ritmo("caixa", c0, "....X.......X..x", n, vel=0.7)
        if nivel >= 2:
            f.ritmo("taiko_alto", c0, "..x...x...x.x.xx", n, vel=0.6)

    # A (0-7): o alarme na Aurora
    f.nota("braam", 0, 0, 4, "C1", 0.9)
    for c0 in (0, 4):
        pulso(c0, A, 0.6 if c0 == 0 else 0.65)
        tambores(c0, 4, 1 if c0 == 0 else 2)
        raizes(f, c0, A, 0.7, sub=False)
        timpanos_nas_trocas(f, c0, A, 0.75)
    f.frase("alarme", 0, [("G5", 2), ("Ab5", 2)] * 8, vel=0.45)
    f.acordes("tremolo", 4, A, n=3, centro=67, vel=0.55)
    # B (8-15): a Armada chega
    f.nota("prato", 8, 0, 4, None, 0.85)
    for c0 in (8, 12):
        pulso(c0, B)
        tambores(c0, 4, 2)
        f.acordes("cordas", c0, B, n=4, centro=60, vel=0.6, aberto=True)
        timpanos_nas_trocas(f, c0, B, 0.85)
    f.frase("trombones", 8, ARMADA, vel=0.9, transp=-12)
    f.frase("trombones", 10, ARMADA, vel=0.9, transp=-12)
    f.frase("trompas", 12, ARMADA, vel=0.9)
    f.frase("trompas", 14, ARMADA, vel=0.9)
    f.frase("coro_grave", 12, ARMADA, vel=0.7, transp=-12)
    # C (16-23): caos — napolitano, coro, golpes
    f.acordes("coro", 16, C, n=4, centro=68, vel=0.65)
    f.acordes("coro_grave", 16, C, n=3, centro=50, vel=0.6)
    f.acordes("trombones", 16, C, n=3, centro=50, vel=0.75, ritmo="X.....X.....X...")
    f.acordes("tremolo", 16, C, n=4, centro=64, vel=0.6)
    f.baixo("reese", 16, C, "x.....x.....x...", oitava=1, vel=0.8, legato=0.9)
    raizes(f, 16, C, 0.75, sub=False)
    f.ritmo("taiko", 16, "X.....X.....X...", 8, vel=0.9)
    f.rufo("timpano", 22, 0, 8, "G1", 0.3, 1.0, densidade=6)
    f.nota("riser", 22, 0, 8, None, 0.85)
    f.nota("reverso", 23, 2, 2, None, 0.8)
    # D (24-31): a TEG decola — o tema
    f.nota("braam", 24, 0, 4, "C1", 0.9)
    f.nota("prato", 24, 0, 4, None, 0.95)
    for c0 in (24, 28):
        pulso(c0, D, 0.68)
        tambores(c0, 4, 2)
        f.acordes("cordas", c0, D, n=4, centro=62, vel=0.65, aberto=True)
        f.acordes("coro", c0, D, n=3, centro=67, vel=0.6)
        timpanos_nas_trocas(f, c0, D, 0.85)
    f.frase("trompas", 24, tema(E, TEMA_A), vel=0.95)
    f.frase("trompetes", 28, tema(E, TEMA_A), vel=0.95)
    f.frase("violinos", 28, tema(E, TEMA_A, oitava=1), vel=0.8)
    # E (32-39): o combate — resposta e contracanto da Armada
    for c0 in (32, 36):
        pulso(c0, E2, 0.68)
        tambores(c0, 4, 2)
        f.acordes("cordas", c0, E2, n=4, centro=62, vel=0.65, aberto=True)
        timpanos_nas_trocas(f, c0, E2, 0.85)
    f.frase("trompetes", 32, tema(E, TEMA_B), vel=0.95)
    f.frase("violinos", 32, tema(E, TEMA_B, oitava=1), vel=0.8)
    f.frase("trombones", 36, ARMADA, vel=0.85, transp=-12)
    f.frase("trombones", 38, ARMADA, vel=0.85, transp=-12)
    f.frase("trompas", 36, tema(E, TEMA_B), vel=0.9)
    f.nota("prato", 36, 0, 4, None, 0.8)
    # F (40-43): suspensão — o perigo continua
    pulso(40, A, 0.6)
    tambores(40, 4, 1)
    f.acordes("tremolo", 40, A, n=3, centro=67, vel=0.55)
    f.frase("alarme", 40, [("G5", 2), ("Ab5", 2)] * 4, vel=0.4)
    f.rufo("caixa", 43, 0, 4, None, 0.2, 0.9, densidade=8)
    return f


# =============================================================================
#  ARCADE — "Fliperama Estelar" (Lá menor, 150 bpm): synthwave
# =============================================================================
@faixa
def arcade():
    f = Faixa("arcade", bpm=150, compassos=64, intro=0, reverb=(1.8, 0.02, 0.6), semente=201, humano=0.002,
              eco_tempos=(0.75, 0.5), eco_fb=0.35)
    E = Escala("A4", "eolio")
    bateria_eletronica(f, 0.0, grave=50.0)
    f.parte("baixo", I.Baixo("synth", soltura=0.04, brilho=0.6, drive=1.8), nivel=-20, sala=0.0, duck=("bumbo", 4.0))
    f.parte("arp", I.Pluck("pulso", decai=0.11, brilho=0.65, q=2.2), nivel=-24, sala=0.15, eco=0.4, hp=250,
            duck=("bumbo", 3.0))
    f.parte("lead", I.Lead("quadrada", brilho=0.55, vibrato=1.0), nivel=-20, sala=0.25, eco=0.3)
    f.parte("super", I.Lead("supersaw", brilho=0.65), nivel=-21, sala=0.3, eco=0.25)
    f.parte("pad", I.PadAnalogico(ataque=0.3, soltura=0.8, corte=1600.0, movimento=0.35), nivel=-24, sala=0.35,
            hp=150, chorus=(0.4, 3.5, 0.45), duck=("bumbo", 6.0))
    f.parte("sinos", I.FM("piano_el", brilho=0.8), nivel=-25, sala=0.3, eco=0.3)
    f.parte("prato", I.Percussao("prato"), nivel=-27, sala=0.3)
    f.parte("riser", I.Percussao("riser"), nivel=-27, sala=0.2)

    A = ["Am", "F", "G", "Am"]
    B = ["Am", "F", "C", "Am"]
    C = ["F", "G", "Em", "Am", "F", "G", "Bm7b5", "E"]
    D = ["Dm", "Am", "F", "E"]

    def motor(c0, prog, vel=0.8, arp=True):
        f.baixo("baixo", c0, prog, "x.x.x.x.x.x.x.x.", oitava=1, vel=vel, legato=0.6, padrao=(0, 2, 0, 2))
        if arp:
            f.arpejo("arp", c0, prog, padrao=(0, 1, 2, 3, 4, 3, 2, 1), sub=0.25, centro=69, vel=0.5, n=4, legato=0.5)

    def bateria(c0, n, nivel=2):
        f.ritmo("bumbo", c0, "X.......X......." if nivel < 2 else "X.......X.x.....", n, vel=0.95)
        if nivel >= 1:
            f.ritmo("caixa_el", c0, "....X.......X...", n, vel=0.85)
            f.ritmo("chimbal", c0, "x.x.x.x.x.x.x.x." if nivel == 1 else "xxXxxxXxxxXxxxXx", n, vel=0.55)
        if nivel >= 2:
            f.ritmo("chimbal_ab", c0, "..x...x...x...x.", n, vel=0.4)
            f.ritmo("palma", c0, "....x.......x...", n, vel=0.55)

    # A (0-7): ficha inserida
    for c0 in (0, 4):
        motor(c0, A)
        f.acordes("pad", c0, A, n=4, centro=62, vel=0.5, ritmo="x.x.x.x.x.x.x.x.")
    bateria(0, 4, 0)
    bateria(4, 4, 1)
    f.frase("sinos", 0, tema(E, TEMA_CHAMADO, oitava=1), vel=0.5)
    f.frase("sinos", 2, [("C6", 1.5), ("E6", 0.5), ("E6", 2), ("D6", 4)], vel=0.45)
    # B (8-15): o tema em 8 bits
    f.nota("prato", 8, 0, 4, None, 0.8)
    for c0 in (8, 12):
        motor(c0, A)
        bateria(c0, 4, 2)
        f.acordes("pad", c0, A, n=4, centro=62, vel=0.5)
    f.frase("lead", 8, tema(E, TEMA_A), vel=0.8)
    f.frase("lead", 12, tema(E, TEMA_A, oitava=1), vel=0.75)
    # C (16-23): refrão — supersaw com a resposta
    f.nota("prato", 16, 0, 4, None, 0.85)
    for c0 in (16, 20):
        motor(c0, B, 0.85)
        bateria(c0, 4, 2)
        f.acordes("pad", c0, B, n=4, centro=64, vel=0.55)
    f.frase("super", 16, tema(E, TEMA_B), vel=0.8)
    f.frase("super", 20, tema(E, TEMA_B, oitava=1), vel=0.75)
    f.frase("lead", 20, tema(E, TEMA_B), vel=0.6)
    # D (24-31): ponte — meio tempo, sinos
    f.acordes("pad", 24, C, n=4, centro=62, vel=0.55)
    f.baixo("baixo", 24, C, "x.......x.......", oitava=1, vel=0.75, legato=0.9)
    f.ritmo("bumbo", 24, "X...............", 6, vel=0.85)
    f.ritmo("caixa_el", 24, "........X.......", 6, vel=0.75)
    f.arpejo("sinos", 24, C, padrao=(0, 2, 1, 3, 2, 4, 3, 5), sub=0.5, centro=72, vel=0.45, n=4, legato=0.9)
    f.frase("lead", 26, [("A5", 1), ("G5", 1), ("E5", 2), ("C5", 1), ("D5", 1), ("E5", 2), ("F5", 1), ("E5", 1),
                         ("D5", 1), ("C5", 1), ("B4", 2), ("G#4", 2)], vel=0.6)
    f.rufo("caixa_el", 30, 0, 8, None, 0.2, 1.0, densidade=4)
    f.nota("riser", 30, 0, 8, None, 0.85)
    # E (32-39): fase bônus — tudo, tema com supersaw e lead em oitavas
    f.nota("prato", 32, 0, 4, None, 0.9)
    for c0 in (32, 36):
        motor(c0, A, 0.85)
        bateria(c0, 4, 2)
        f.acordes("pad", c0, A, n=4, centro=64, vel=0.55)
    f.frase("super", 32, tema(E, TEMA_A, oitava=1), vel=0.8)
    f.frase("lead", 32, tema(E, TEMA_A), vel=0.65)
    f.frase("super", 36, tema(E, TEMA_B, oitava=1), vel=0.85)
    f.frase("lead", 36, tema(E, TEMA_B), vel=0.65)
    # F (40-47): chefe do fliperama — Ré menor, tensão
    for c0 in (40, 44):
        motor(c0, D, 0.85)
        bateria(c0, 4, 2)
        f.acordes("pad", c0, D, n=4, centro=62, vel=0.55, ritmo="x..x..x.x..x..x.")
    f.frase("lead", 40, [("D5", 0.5), ("E5", 0.5), ("F5", 1), ("E5", 0.5), ("D5", 0.5), ("C5", 1), ("A4", 2),
                         ("C5", 1), ("B4", 1), ("G#4", 2)] * 2, vel=0.7)
    f.frase("super", 44, [("F5", 2), ("E5", 2), ("A5", 2), ("G5", 2), ("F5", 2), ("E5", 2), ("G#5", 4)], vel=0.65)
    # G (48-55): o tema de volta — vitória no placar
    f.nota("prato", 48, 0, 4, None, 0.85)
    for c0 in (48, 52):
        motor(c0, B, 0.85)
        bateria(c0, 4, 2)
        f.acordes("pad", c0, B, n=4, centro=64, vel=0.55)
    f.frase("super", 48, tema(E, TEMA_A, oitava=1), vel=0.8)
    f.frase("super", 52, tema(E, TEMA_B, oitava=1), vel=0.85)
    f.frase("sinos", 52, tema(E, TEMA_B, oitava=1), vel=0.4)
    # H (56-63): continue? — volta ao início
    for c0 in (56, 60):
        motor(c0, A, 0.8)
        bateria(c0, 4, 1)
        f.acordes("pad", c0, A, n=4, centro=62, vel=0.5, ritmo="x.x.x.x.x.x.x.x.")
    f.frase("lead", 56, tema(E, TEMA_CHAMADO), vel=0.6)
    f.frase("lead", 58, tema(E, TEMA_CHAMADO, transp=0), vel=0.55)
    f.rufo("caixa_el", 62, 0, 8, None, 0.2, 1.0, densidade=4)
    f.nota("riser", 62, 0, 8, None, 0.7)
    return f


# =============================================================================
#  AVENTURA — "Pelos Sete Mundos" (Ré mixolídio, 108 bpm): leve e heroico
# =============================================================================
@faixa
def aventura():
    f = Faixa("aventura", bpm=108, compassos=48, intro=0, reverb=(2.6, 0.025, 0.6), semente=211, swing=0.06)
    E = Escala("D4", "mixolidio")
    orquestra(f, n=-0.5)
    f.parte("flauta", I.Sopro(sopro=0.12, deslize=0.0, ataque=0.04, soltura=0.2, vibrato=1.0), nivel=-21, sala=0.4,
            eco=0.15)
    f.parte("pizz", I.Pluck("tri", decai=0.2, brilho=0.55, q=1.2), nivel=-23, sala=0.35, hp=120)
    f.parte("glock", I.FM("celesta", brilho=1.1), nivel=-26, sala=0.4, eco=0.2, hp=400)
    f.parte("pandeiro", I.Percussao("tamborim", decai=0.12), nivel=-29, sala=0.2, pan=0.3)
    f.parte("piano", I.Piano(brilho=0.75, soltura=0.3), nivel=-24, sala=0.35)

    A = ["D", "C", "G", "D"]
    B = ["D", "G", "C", "D"]
    C = ["Em", "C", "G", "D", "Em", "C", "Am", "A"]
    D2 = ["G", "D/F#", "Em", "A", "G", "A", "C", "D"]

    def passos(c0, prog, vel=0.6):
        f.arpejo("pizz", c0, prog, padrao=(0, 2, 1, 2, 0, 2, 1, 3), sub=0.5, centro=60, vel=vel, n=4, legato=0.7)
        f.baixo("contrabaixo", c0, prog, "x.......x.......", oitava=2, vel=0.7, legato=0.8, padrao=(0, 1))

    def marcha(c0, n, nivel=2):
        f.ritmo("caixa", c0, "x..x..x.x.x.x..." if nivel >= 2 else "........x.......", n, vel=0.6)
        f.ritmo("taiko", c0, "X.......X.......", n, vel=0.65)
        if nivel >= 1:
            f.ritmo("pandeiro", c0, "x.x.x.x.x.x.x.x.", n, vel=0.5)

    # A (0-7): pé na estrada
    for c0 in (0, 4):
        passos(c0, A)
        f.acordes("cordas", c0, A, n=4, centro=62, vel=0.45, aberto=True)
    marcha(4, 4, 1)
    f.frase("flauta", 4, tema(E, TEMA_A, oitava=1), vel=0.75)
    f.nota("prato", 4, 0, 4, None, 0.5)
    # B (8-15): as trompas cantam o tema; a orquestra segue
    for c0 in (8, 12):
        passos(c0, B)
        marcha(c0, 4, 2)
        f.acordes("cordas", c0, B, n=4, centro=62, vel=0.55, aberto=True)
        f.arpejo("piano", c0, B, padrao=(0, 2, 1, 3), sub=1.0, centro=67, vel=0.45, n=4, legato=0.9)
        timpanos_nas_trocas(f, c0, B, 0.6)
    f.frase("trompas", 8, tema(E, TEMA_A), vel=0.85)
    f.frase("trompas", 12, tema(E, TEMA_B), vel=0.85)
    f.frase("violinos", 12, tema(E, TEMA_B, oitava=1), vel=0.65)
    f.frase("glock", 14, [("A5", 0.5), ("B5", 0.5), ("D6", 1), ("E6", 0.5), ("D6", 0.5), ("A5", 1)], vel=0.4)
    # C (16-23): o vale desconhecido — Mi menor, flauta e cordas
    f.acordes("cordas", 16, C, n=4, centro=60, vel=0.5, aberto=True)
    f.arpejo("pizz", 16, C, padrao=(0, 2, 1, 2, 0, 2, 1, 3), sub=0.5, centro=60, vel=0.5, n=4, legato=0.7)
    f.baixo("contrabaixo", 16, C, "x...............", oitava=2, vel=0.65, legato=1.0)
    f.frase("flauta", 16, [("B5", 1.5), ("G5", 0.5), ("E5", 2), ("C6", 1.5), ("G5", 0.5), ("E5", 2),
                           ("D5", 1), ("E5", 1), ("G5", 1), ("B5", 1), ("A5", 4),
                           ("B5", 1.5), ("G5", 0.5), ("E5", 2), ("E6", 1.5), ("C6", 0.5), ("G5", 2),
                           ("A5", 1), ("C6", 1), ("E6", 1), ("C6", 1), ("C#6", 4)], vel=0.7)
    f.ritmo("taiko", 16, "X...............", 8, vel=0.55)
    f.rufo("caixa", 23, 0, 4, None, 0.2, 0.8, densidade=6)
    # D (24-31): a jornada — tudo, resposta do tema
    f.nota("prato", 24, 0, 4, None, 0.85)
    for c0, prog in ((24, D2[:4]), (28, D2[4:])):
        passos(c0, prog, 0.62)
        marcha(c0, 4, 2)
        f.acordes("cordas", c0, prog, n=4, centro=64, vel=0.6, aberto=True)
        f.acordes("coro", c0, prog, n=3, centro=69, vel=0.5)
        timpanos_nas_trocas(f, c0, prog, 0.7)
    f.frase("trompetes", 24, [("B4", 1.5), ("A4", 0.5), ("G4", 1), ("A4", 1), ("B4", 2), ("A4", 1), ("F#4", 1),
                              ("G4", 1.5), ("A4", 0.5), ("B4", 1), ("D5", 1), ("C#5", 4)], vel=0.85)
    f.frase("trompas", 28, [("B4", 1.5), ("C5", 0.5), ("D5", 2), ("C#5", 1.5), ("D5", 0.5), ("E5", 2),
                            ("E5", 1.5), ("D5", 0.5), ("C5", 2), ("D5", 4)], vel=0.85)
    f.frase("violinos", 28, [("G5", 2), ("A5", 2), ("E5", 2), ("F#5", 2), ("G5", 2), ("A5", 2), ("F#5", 4)], vel=0.65)
    # E (32-39): descanso na fogueira — piano e flauta
    for c0 in (32, 36):
        f.arpejo("piano", c0, A, padrao=(0, 2, 1, 3, 2, 4, 3, 2), sub=0.5, centro=62, vel=0.45, n=4, legato=1.0)
        f.baixo("contrabaixo", c0, A, "x...............", oitava=2, vel=0.55, legato=1.0)
        f.acordes("cordas", c0, A, n=4, centro=60, vel=0.4, aberto=True)
    f.frase("flauta", 32, tema(E, TEMA_B, oitava=1), vel=0.65)
    f.frase("glock", 36, tema(E, TEMA_A, oitava=1), vel=0.4)
    # F (40-47): o tema em pleno, e de volta à estrada
    f.nota("prato", 40, 0, 4, None, 0.8)
    for c0 in (40, 44):
        passos(c0, A, 0.62)
        marcha(c0, 4, 2)
        f.acordes("cordas", c0, A, n=4, centro=64, vel=0.6, aberto=True)
        f.acordes("trombones", c0, A, n=3, centro=52, vel=0.55, ritmo="X.......x.x.....")
        timpanos_nas_trocas(f, c0, A, 0.7)
    f.frase("trompas", 40, tema(E, TEMA_A), vel=0.9)
    f.frase("violinos", 40, tema(E, TEMA_A, oitava=1), vel=0.7)
    f.frase("trompetes", 44, tema(E, TEMA_A), vel=0.85)
    f.frase("flauta", 44, tema(E, TEMA_A, oitava=1), vel=0.6)
    return f


# =============================================================================
#  CRÉDITOS — "A Galáxia Livre" (Si♭ maior, 84 bpm): o tema, enfim em paz
# =============================================================================
@faixa
def creditos():
    f = Faixa("creditos", bpm=84, compassos=48, intro=0, reverb=(3.6, 0.03, 0.6), semente=221, eco_tempos=(0.75, 1.0),
              eco_fb=0.35)
    E = Escala("Bb4", "jonio")
    orquestra(f, n=-0.5)
    f.parte("piano", I.Piano(brilho=0.65, soltura=0.8), nivel=-22, sala=0.45, eco=0.1)
    f.parte("celesta", I.FM("celesta"), nivel=-26, sala=0.5, eco=0.35)
    f.parte("harpa", I.Dedilhado("harpa", 0.998, 0.5), nivel=-25, sala=0.5, eco=0.2)
    f.parte("flauta", I.Sopro(sopro=0.12, deslize=0.0, ataque=0.06, soltura=0.3, vibrato=1.0), nivel=-22, sala=0.45,
            eco=0.15)

    A = ["Bb", "Eb", "F", "Bb"]
    A2 = ["Gm", "Eb", "F", "Bb"]
    B = ["Bb", "Gm", "Eb", "Bb"]
    C = ["Eb", "F", "Dm", "Gm", "Cm", "F", "Ebmaj7", "F"]
    D1 = ["Bb", "Eb", "F", "Bb"]
    D2 = ["Bb", "Gm", ("Eb", 0.5), ("F", 0.5), "Bb"]
    E1 = ["Eb", "Bb/D", "Cm", "F"]

    # A (0-7): piano solo com o tema, em paz
    for c0, prog in ((0, A), (4, A2)):
        f.arpejo("piano", c0, prog, padrao=(0, 2, 3, 4, 3, 2, 1, 2), sub=0.5, centro=58, vel=0.45, n=4, legato=1.5)
        raizes(f, c0, prog, 0.5, contrabaixo=(c0 == 4))
    f.frase("piano", 0, tema(E, TEMA_A, oitava=1), vel=0.55)
    f.frase("flauta", 4, tema(E, TEMA_A, oitava=1), vel=0.6)
    f.acordes("cordas", 4, A2, n=4, centro=60, vel=0.4, aberto=True)
    # B (8-15): as cordas e as trompas — o tema em maior
    for c0, prog in ((8, A), (12, B)):
        f.acordes("cordas", c0, prog, n=4, centro=62, vel=0.55, aberto=True)
        f.arpejo("harpa", c0, prog, padrao=(0, 1, 2, 3, 4, 3, 2, 1), sub=0.5, centro=60, vel=0.4, n=4, legato=2.0)
        raizes(f, c0, prog, 0.65)
        timpanos_nas_trocas(f, c0, prog, 0.5)
    f.frase("trompas", 8, tema(E, TEMA_A), vel=0.75)
    f.frase("violinos", 12, tema(E, TEMA_B, oitava=1), vel=0.7)
    f.frase("trompas", 12, tema(E, TEMA_B), vel=0.7)
    # C (16-23): lembranças — os mundos que ficaram para trás
    f.acordes("cordas", 16, C, n=4, centro=62, vel=0.5, aberto=True)
    f.acordes("coro", 16, C, n=3, centro=69, vel=0.45)
    raizes(f, 16, C, 0.6)
    f.arpejo("celesta", 16, C, padrao=(4, 2, 3, 1, 4, 2, 5, 3), sub=0.5, centro=79, vel=0.35, n=4, legato=1.0)
    f.frase("flauta", 16, [("G5", 1.5), ("F5", 0.5), ("Eb5", 2), ("A5", 1.5), ("G5", 0.5), ("F5", 2),
                           ("F5", 1.5), ("D5", 0.5), ("A4", 2), ("Bb4", 1), ("D5", 1), ("G5", 2),
                           ("G5", 1.5), ("Eb5", 0.5), ("C5", 2), ("A5", 1), ("G5", 1), ("F5", 2),
                           ("G5", 1.5), ("Bb5", 0.5), ("D6", 2), ("C6", 4)], vel=0.6)
    f.rufo("timpano", 23, 0, 4, "F2", 0.2, 0.8, densidade=6)
    # D (24-31): o grande final — tutti
    f.nota("prato", 24, 0, 4, None, 0.85)
    for c0, prog in ((24, D1), (28, D2)):
        ostinato(f, "spiccato", c0, prog, sub=0.5, centro=58, vel=0.55)
        f.acordes("cordas", c0, prog, n=4, centro=64, vel=0.65, aberto=True)
        f.acordes("coro", c0, prog, n=4, centro=70, vel=0.6)
        f.acordes("trombones", c0, prog, n=3, centro=53, vel=0.55)
        raizes(f, c0, prog, 0.75)
        timpanos_nas_trocas(f, c0, prog, 0.75)
        f.ritmo("taiko", c0, "X.......X.......", 4, vel=0.6)
    f.frase("trompas", 24, tema(E, TEMA_A), vel=0.9)
    f.frase("violinos", 24, tema(E, TEMA_A, oitava=1), vel=0.75)
    f.frase("trompetes", 28, tema(E, TEMA_B), vel=0.9)
    f.frase("violinos", 28, tema(E, TEMA_B, oitava=1), vel=0.8)
    f.nota("prato", 28, 0, 4, None, 0.8)
    # E (32-39): agradecimentos — cordas e piano
    for c0 in (32, 36):
        f.acordes("cordas", c0, E1, n=4, centro=62, vel=0.5, aberto=True)
        f.arpejo("piano", c0, E1, padrao=(0, 2, 3, 4, 3, 2, 1, 2), sub=0.5, centro=58, vel=0.42, n=4, legato=1.5)
        raizes(f, c0, E1, 0.55)
    f.frase("violinos", 32, [("G5", 2), ("F5", 1), ("Eb5", 1), ("F5", 3), ("D5", 1), ("Eb5", 2), ("D5", 1), ("C5", 1),
                             ("C5", 4)], vel=0.6)
    f.frase("trompas", 36, tema(E, TEMA_CHAMADO), vel=0.6)
    f.frase("trompas", 38, [("Eb4", 1.5), ("G4", 0.5), ("G4", 2), ("F4", 4)], vel=0.6)
    # F (40-47): o tema uma última vez, celesta e harpa (volta ao começo)
    for c0, prog in ((40, A), (44, A2)):
        f.arpejo("harpa", c0, prog, padrao=(0, 1, 2, 3, 4, 3, 2, 1), sub=0.5, centro=60, vel=0.4, n=4, legato=2.0)
        f.acordes("cordas", c0, prog, n=4, centro=60, vel=0.45, aberto=True)
        raizes(f, c0, prog, 0.55)
    f.frase("celesta", 40, tema(E, TEMA_A, oitava=1), vel=0.45)
    f.frase("flauta", 44, tema(E, TEMA_B, oitava=1), vel=0.55)
    f.acordes("coro", 44, A2, n=3, centro=69, vel=0.4)
    return f

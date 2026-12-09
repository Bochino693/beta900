#!/usr/bin/env python3
"""Extrator de falas do GALÁXIA X (para gerar as vozes depois).

Varre os scripts .gd, acha todas as falas que um personagem diz em voz alta e
grava ferramentas/voz/falas.json com uma entrada por fala e por voz:

    {"chave", "personagem", "texto_falado", "arquivo", "genero", "titulo", "origem"}

  chave         12 primeiros hex do md5 (UTF-8) do texto falado (= Voz.chave_de)
  personagem    voz que fala (vega, lira, caio_moreno, ayla_moreno, narrador...)
  texto_falado  o texto como Voz.texto_falado() o monta no jogo
  arquivo       onde o jogo procura o áudio (Voz.caminho_audio)
  genero        versão da história: gênero do piloto ("homem"/"mulher") ou
                "ambos" quando as duas versões falam igual
  titulo, origem  de onde veio (título da transmissão e arquivo:linha)

Fontes:
  - chamadas de hud.transmissao(...) e navegacao._mostrar_transmissao(...),
    diretas ou por funções que repassam título e texto (_radio, _fala,
    _radio_ala, _transmitir...), inclusive por .bind(...) e dentro de lambdas;
  - "missao", "revelacao" e as provocações dos chefes ("fala") de
    GameData.FASES, pelas chamadas de fase_base.gd (uma por fase);
  - "falas" das cinemáticas (Prologo.ROTEIROS): sem quem fala = narrador;
  - a fala do módulo abissal (fase_base.gd, TEXTO_MODULO_ABISSAL), que Vega diz
    sozinha (incursões do Modo Aventura) ou junto com a missão das fases
    "oceano" (Nerídia).

Quem fala vem do título pela tabela Retrato.FALANTES (scripts/retrato.gd), como
Retrato.id_do_titulo() faz no jogo. O texto falado segue a mesma regra de
Voz.texto_falado() (scripts/voz.gd), com os nomes do ala de Game.PILOTOS
(scripts/game.gd): "Tenente {NOME}" -> "Tenente"; os outros {NOME} ->
"Tenente"; {ALA} -> nome do ala; {masc|fem} pelo gênero do piloto e
[masc|fem] pelo do ala; rubricas "[...]" sem "|" saem.

uso:
    python3 ferramentas/voz/extrair_falas.py            # grava falas.json
    python3 ferramentas/voz/extrair_falas.py -v         # mostra cada fala
    python3 ferramentas/voz/extrair_falas.py --conferir "texto cru" homem
    python3 ferramentas/voz/extrair_falas.py --scripts OUTRA/scripts --saida x.json

Depois, ferramentas/voz/gerar_vozes.py gera os áudios que faltam.
"""
import argparse
import hashlib
import itertools
import json
import os
import re
import sys
from collections import OrderedDict, Counter

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.normpath(os.path.join(AQUI, "..", ".."))
SCRIPTS = os.path.join(RAIZ, "scripts")

# funções que mostram uma transmissão: (índice do título, índice do texto)
SUMIDOUROS = {"transmissao": (0, 1), "_mostrar_transmissao": (0, 1)}
# variáveis que valem por uma fase inteira de GameData.FASES (cada fase é um
# "mundo": título e texto da mesma chamada vêm da mesma fase)
MUNDOS = {"dados": ("game_data.gd", "FASES")}
# valores possíveis de variáveis que só se sabem em jogo
DICAS = {
    "fase_zenite.gd": {"_caidos": [1, 2]},
}
LIMITE_COMBINACOES = 256


# =============================================================================
#  Léxico do GDScript
# =============================================================================
class Tok:
    __slots__ = ("tipo", "v", "linha", "prof", "ind", "inicio")

    def __init__(self, tipo, v, linha, prof, ind, inicio):
        self.tipo, self.v, self.linha, self.prof, self.ind, self.inicio = tipo, v, linha, prof, ind, inicio

    def __repr__(self):
        return "%s:%r@%d" % (self.tipo, self.v, self.linha)


OPS = ["**=", "<<=", ">>=", "**", "==", "!=", "<=", ">=", ":=", "->", "&&", "||", "+=", "-=", "*=", "/=", "%=",
       "<<", ">>", "&=", "|=", "^="]
ESC = {"n": "\n", "t": "\t", "r": "\r", "\"": "\"", "'": "'", "\\": "\\", "a": "\a", "b": "\b", "f": "\f", "v": "\v",
       "0": "\0"}


def lexar(src):
    toks = []
    i, n, linha, prof = 0, len(src), 1, 0
    ini_linha = True
    ind = 0
    while i < n:
        c = src[i]
        if ini_linha:
            j = i
            while j < n and src[j] in " \t":
                j += 1
            if j < n and src[j] not in "\n#" and prof == 0:
                ind = src[i:j].count("\t") + src[i:j].count(" ") // 4
            ini_linha = False
        if c == "\n":
            linha += 1
            ini_linha = True
            i += 1
            continue
        if c in " \t\r":
            i += 1
            continue
        if c == "\\" and i + 1 < n and src[i + 1] == "\n":
            i += 2
            linha += 1
            continue
        if c == "#":
            while i < n and src[i] != "\n":
                i += 1
            continue
        inicio = (len(toks) == 0 or toks[-1].linha != linha) and prof == 0
        # strings ("...", '...', """...""", r"...", &"...", ^"...")
        pre = ""
        if c in "r&^" and i + 1 < n and src[i + 1] in "\"'":
            pre = c
            i += 1
            c = src[i]
        if c in "\"'":
            tri = src[i:i + 3] in ('"""', "'''")
            q = src[i:i + 3] if tri else c
            i += len(q)
            buf = []
            while i < n and src[i:i + len(q)] != q:
                ch = src[i]
                if ch == "\n":
                    linha += 1
                if ch == "\\" and pre != "r" and i + 1 < n:
                    e = src[i + 1]
                    if e == "u":
                        buf.append(chr(int(src[i + 2:i + 6], 16)))
                        i += 6
                        continue
                    if e == "U":
                        buf.append(chr(int(src[i + 2:i + 8], 16)))
                        i += 8
                        continue
                    if e == "\n":
                        linha += 1
                        i += 2
                        continue
                    buf.append(ESC.get(e, e))
                    i += 2
                    continue
                buf.append(ch)
                i += 1
            i += len(q)
            toks.append(Tok("str", "".join(buf), linha, prof, ind, inicio))
            continue
        if c.isdigit() or (c == "." and i + 1 < n and src[i + 1].isdigit()):
            m = re.match(r"0x[0-9a-fA-F_]+|0b[01_]+|[0-9_]*\.?[0-9_]+(?:[eE][+-]?[0-9]+)?|[0-9_]+\.", src[i:])
            t = m.group(0).replace("_", "")
            try:
                v = int(t, 0) if re.fullmatch(r"0x[0-9a-fA-F]+|0b[01]+|[0-9]+", t) else float(t)
            except ValueError:
                v = 0
            toks.append(Tok("num", v, linha, prof, ind, inicio))
            i += len(m.group(0))
            continue
        if c.isalpha() or c == "_":
            j = i
            while j < n and (src[j].isalnum() or src[j] == "_"):
                j += 1
            toks.append(Tok("id", src[i:j], linha, prof, ind, inicio))
            i = j
            continue
        op = next((o for o in OPS if src.startswith(o, i)), c)
        if op in "([{":
            toks.append(Tok("op", op, linha, prof, ind, inicio))
            prof += 1
        elif op in ")]}":
            prof = max(0, prof - 1)
            toks.append(Tok("op", op, linha, prof, ind, inicio))
        else:
            toks.append(Tok("op", op, linha, prof, ind, inicio))
        i += len(op)
    toks.append(Tok("fim", None, linha + 1, 0, 0, True))
    return toks


# =============================================================================
#  Expressões (Pratt)
# =============================================================================
BIN = {"or": 1, "||": 1, "and": 2, "&&": 2, "in": 4, "==": 4, "!=": 4, "<": 4, ">": 4, "<=": 4, ">=": 4,
       "|": 5, "^": 6, "&": 7, "<<": 8, ">>": 8, "+": 9, "-": 9, "*": 10, "/": 10, "%": 10, "**": 12}


class Parser:
    def __init__(self, toks, i):
        self.t = toks
        self.i = i

    def ver(self, k=0):
        return self.t[min(self.i + k, len(self.t) - 1)]

    def com(self):
        tk = self.t[self.i]
        self.i += 1
        return tk

    def eh(self, v, k=0):
        tk = self.ver(k)
        return tk.tipo in ("op", "id") and tk.v == v

    def esperar(self, v):
        if not self.eh(v):
            raise SyntaxError("esperava %r em %r" % (v, self.ver()))
        return self.com()

    def expr(self, prec=0):
        esq = self.unario()
        while True:
            tk = self.ver()
            if tk.inicio:
                return esq  # a expressão acaba no fim da linha lógica
            if tk.tipo == "id" and tk.v == "if" and prec == 0:
                # a if cond else b
                self.com()
                cond = self.expr(1)
                self.esperar("else")
                outro = self.expr(0)
                esq = ("tern", esq, cond, outro)
                continue
            if tk.tipo == "id" and tk.v == "not" and self.eh("in", 1) and 4 > prec:
                self.com()
                self.com()
                esq = ("bin", "not in", esq, self.expr(4))
                continue
            if tk.tipo == "id" and tk.v in ("as", "is") and 11 > prec:
                self.com()
                self.expr(11)
                continue
            op = tk.v if tk.tipo in ("op", "id") else None
            if op in BIN and BIN[op] > prec:
                self.com()
                dir_ = self.expr(BIN[op] if op != "**" else BIN[op] - 1)
                esq = ("bin", op, esq, dir_)
                continue
            return esq

    def unario(self):
        tk = self.ver()
        if tk.tipo in ("op", "id") and tk.v in ("-", "+", "!", "not", "~"):
            self.com()
            return ("un", tk.v, self.expr(11 if tk.v in "-+~" else 3))
        return self.posfixo(self.primario())

    def primario(self):
        tk = self.com()
        if tk.tipo == "str":
            return ("str", tk.v)
        if tk.tipo == "num":
            return ("num", tk.v)
        if tk.tipo == "id":
            if tk.v in ("true", "false"):
                return ("val", tk.v == "true")
            if tk.v == "null":
                return ("val", None)
            if tk.v == "func":
                # lambda: pula até o fim da expressão em que está
                p = tk.prof
                while self.ver().tipo != "fim" and not (self.ver().prof < p or (self.ver().prof == p and self.ver().v in (",", ")", "]", "}") and self.ver().tipo == "op")):
                    self.com()
                return ("unk", "lambda")
            return ("id", tk.v)
        if tk.tipo == "op":
            if tk.v == "(":
                e = self.expr()
                self.esperar(")")
                return e
            if tk.v == "[":
                itens = []
                while not self.eh("]"):
                    itens.append(self.expr())
                    if self.eh(","):
                        self.com()
                self.esperar("]")
                return ("arr", itens)
            if tk.v == "{":
                pares = []
                while not self.eh("}"):
                    k = self.expr()
                    if self.eh("="):
                        self.com()
                        k = ("str", k[1]) if k[0] == "id" else k
                    else:
                        self.esperar(":")
                    v = self.expr()
                    pares.append((k, v))
                    if self.eh(","):
                        self.com()
                self.esperar("}")
                return ("dict", pares)
            if tk.v in ("$", "%"):
                self.com()
                return ("unk", "no")
        raise SyntaxError("inesperado %r" % tk)

    def posfixo(self, e):
        while True:
            if self.ver().inicio:
                return e
            if self.eh("("):
                self.com()
                args = []
                while not self.eh(")"):
                    args.append(self.expr())
                    if self.eh(","):
                        self.com()
                self.esperar(")")
                e = ("call", e, args)
            elif self.eh("["):
                self.com()
                idx = self.expr()
                self.esperar("]")
                e = ("index", e, idx)
            elif self.eh("."):
                self.com()
                nome = self.com()
                e = ("attr", e, nome.v)
            else:
                return e


def parsear_expr(toks, i):
    p = Parser(toks, i)
    e = p.expr()
    return e, p.i


def parsear_args(toks, i):
    """toks[i] == '(' -> (lista de argumentos, índice depois do ')')."""
    p = Parser(toks, i + 1)
    args = []
    while not p.eh(")"):
        args.append(p.expr())
        if p.eh(","):
            p.com()
    p.esperar(")")
    return args, p.i


# =============================================================================
#  Arquivos, funções e declarações
# =============================================================================
class Arquivo:
    def __init__(self, caminho):
        self.caminho = caminho
        self.nome = os.path.basename(caminho)
        with open(caminho, encoding="utf-8") as f:
            self.src = f.read()
        self.toks = lexar(self.src)
        m = re.search(r"^class_name\s+(\w+)", self.src, re.M)
        self.classe = m.group(1) if m else None
        self.globais = {}   # nome -> [ast]
        self.funcoes = {}   # nome -> Funcao
        self._ler()

    def _ler(self):
        t = self.toks
        i = 0
        while t[i].tipo != "fim":
            tk = t[i]
            if tk.tipo == "id" and tk.inicio and tk.v in ("const", "var") and tk.ind == 0:
                nome = t[i + 1].v
                j = i + 2
                if t[j].v == ":" and t[j].tipo == "op":
                    j += 1
                    while t[j].v not in ("=",) and not (t[j].inicio and t[j].linha != tk.linha) and t[j].tipo != "fim":
                        j += 1
                if t[j].v in ("=", ":=") and t[j].tipo == "op":
                    try:
                        e, j = parsear_expr(t, j + 1)
                        self.globais.setdefault(nome, []).append(e)
                    except (SyntaxError, IndexError):
                        pass
                i = j
                continue
            if tk.tipo == "id" and tk.v == "func" and t[i + 1].tipo == "id" and t[i + 2].v == "(":
                f = Funcao(self, t, i)
                self.funcoes.setdefault(f.nome, f)
                i = f.fim
                continue
            i += 1


class Funcao:
    def __init__(self, arq, t, i):
        self.arq = arq
        self.nome = t[i + 1].v
        self.linha = t[i].linha
        ind = t[i].ind
        # parâmetros: nome [: Tipo] [= / := padrão]
        self.params = []
        self.padroes = {}
        j = i + 3
        while not (t[j].tipo == "op" and t[j].v == ")" and t[j].prof == t[i + 2].prof):
            if t[j].tipo == "id" and (t[j - 1].v in ("(", ",")) and t[j - 1].tipo == "op":
                nome = t[j].v
                self.params.append(nome)
                k = j + 1
                if t[k].v == ":" and t[k].tipo == "op":
                    k += 2
                if t[k].v in ("=", ":=") and t[k].tipo == "op":
                    try:
                        e, k2 = parsear_expr(t, k + 1)
                        self.padroes[nome] = e
                        j = k2
                        continue
                    except SyntaxError:
                        pass
            j += 1
        # corpo: até a próxima linha (fora de parênteses) com recuo <= o do func
        k = j + 1
        while t[k].tipo != "fim" and not (t[k].tipo == "op" and t[k].v == ":" and t[k].prof == t[i].prof):
            k += 1
        self.ini = k + 1
        k = self.ini
        while t[k].tipo != "fim":
            if t[k].inicio and t[k].linha != t[self.ini].linha and t[k].ind <= ind:
                break
            k += 1
        self.fim = k
        self.locais = {}
        tt = t
        for a in range(self.ini, self.fim):
            tk = tt[a]
            if tk.tipo == "id" and tk.v in ("var", "const") and tt[a + 1].tipo == "id":
                nome = tt[a + 1].v
                b = a + 2
                if tt[b].v == ":" and tt[b].tipo == "op":
                    b += 2
                if tt[b].v in ("=", ":=") and tt[b].tipo == "op":
                    try:
                        e, _ = parsear_expr(tt, b + 1)
                        self.locais.setdefault(nome, []).append(e)
                    except SyntaxError:
                        pass
            elif tk.tipo == "id" and tt[a + 1].tipo == "op" and tt[a + 1].v == "=" and tt[a - 1].v not in (".",):
                if tk.inicio or tt[a - 1].linha != tk.linha:
                    try:
                        e, _ = parsear_expr(tt, a + 2)
                        self.locais.setdefault(tk.v, []).append(e)
                    except SyntaxError:
                        pass

    def chamadas(self):
        """[(nome chamado, args, linha)] no corpo (inclusive .bind e lambdas)."""
        t = self.arq.toks
        res = []
        for a in range(self.ini, self.fim):
            tk = t[a]
            if tk.tipo != "id" or t[a - 1].v == "func":
                continue
            j = a + 1
            if t[j].v == "." and t[j + 1].v == "bind" and t[j + 2].v == "(":
                j += 2
            if t[j].tipo == "op" and t[j].v == "(":
                try:
                    args, _ = parsear_args(t, j)
                except (SyntaxError, IndexError):
                    continue
                res.append((tk.v, args, tk.linha))
        return res


# =============================================================================
#  Avaliação (cada expressão vale uma lista de possibilidades)
# =============================================================================
class Desconhecido:
    def __init__(self, motivo):
        self.motivo = motivo

    def __repr__(self):
        return "<?%s>" % self.motivo


class Escopo:
    """Onde uma expressão foi escrita: arquivo e função (para achar as variáveis)."""

    def __init__(self, arq, func=None):
        self.arq, self.func = arq, func


class Avaliador:
    def __init__(self, arquivos):
        self.arqs = {a.nome: a for a in arquivos}
        self.classes = {a.classe: a for a in arquivos if a.classe}
        self._cache = {}

    def lista_mundo(self, nome):
        arq, const = MUNDOS[nome]
        v = self.global_(self.arqs[arq], const)
        return list(v[0].values()) if v and isinstance(v[0], dict) else []

    def global_(self, arq, nome):
        k = (arq.nome, nome)
        if k not in self._cache:
            self._cache[k] = [Desconhecido("recursivo")]
            res = []
            for e in arq.globais.get(nome, []):
                res += self.ev(e, Escopo(arq), {})
            self._cache[k] = res
        return self._cache[k]

    def ev(self, e, esc, mundo, prof=0):
        if prof > 40:
            return [Desconhecido("fundo")]
        tipo = e[0]
        if tipo == "str":
            return [e[1]]
        if tipo in ("num", "val"):
            return [e[1]]
        if tipo == "unk":
            return [Desconhecido(e[1])]
        if tipo == "escopo":
            return self.ev(e[2], e[1], mundo, prof + 1)
        if tipo == "id":
            return self.ident(e[1], esc, mundo, prof)
        if tipo == "arr":
            partes = [self.ev(x, esc, mundo, prof + 1) for x in e[1]]
            return [list(c) for c in self.produto(partes)]
        if tipo == "dict":
            d = OrderedDict()
            for k, v in e[1]:
                kk = self.ev(k, esc, mundo, prof + 1)
                vv = self.ev(v, esc, mundo, prof + 1)
                if kk and not isinstance(kk[0], Desconhecido):
                    d[kk[0]] = vv[0] if len(vv) == 1 else ("varios", vv)
            return [d]
        if tipo == "tern":
            return self.ev(e[1], esc, mundo, prof + 1) + self.ev(e[3], esc, mundo, prof + 1)
        if tipo == "un":
            res = []
            for v in self.ev(e[2], esc, mundo, prof + 1):
                if e[1] == "-" and isinstance(v, (int, float)) and not isinstance(v, bool):
                    res.append(-v)
                elif e[1] in ("not", "!"):
                    res.append(Desconhecido("not"))
                else:
                    res.append(v)
            return res
        if tipo == "bin":
            return self.binario(e, esc, mundo, prof)
        if tipo == "index":
            return self.indice(e, esc, mundo, prof)
        if tipo == "attr":
            base = e[1]
            if base[0] == "id" and base[1] in self.classes and not self.local_existe(base[1], esc):
                return self.global_(self.classes[base[1]], e[2])
            return [Desconhecido("attr " + e[2])]
        if tipo == "call":
            return self.chamada(e, esc, mundo, prof)
        return [Desconhecido(tipo)]

    def local_existe(self, nome, esc):
        return esc.func is not None and (nome in esc.func.locais or nome in esc.func.params)

    def ident(self, nome, esc, mundo, prof):
        if nome in mundo:
            return [mundo[nome]]
        if esc.func is not None and nome in esc.func.locais:
            # atribuições em ordem; uma que usa a própria variável
            # (texto = extra + texto) parte dos valores anteriores
            res = []
            for x in esc.func.locais[nome]:
                if usa(x, {nome}):
                    novos = []
                    for v in res[:LIMITE_COMBINACOES]:
                        novos += self.ev(x, esc, dict(mundo, **{nome: v}), prof + 1)
                    res += novos
                else:
                    res += self.ev(x, esc, mundo, prof + 1)
            return res
        if esc.func is not None and nome in esc.func.params:
            return [Desconhecido("parâmetro " + nome)]
        if nome in MUNDOS:
            return [Desconhecido("mundo " + nome)]
        dica = DICAS.get(esc.arq.nome, {}).get(nome)
        if dica is not None:
            return list(dica)
        if nome in esc.arq.globais:
            return self.global_(esc.arq, nome)
        return [Desconhecido(nome)]

    def produto(self, partes):
        n = 1
        for p in partes:
            n *= max(1, len(p))
        if n > LIMITE_COMBINACOES:
            return [tuple(p[0] if p else Desconhecido("vazio") for p in partes)]
        return itertools.product(*partes)

    def binario(self, e, esc, mundo, prof):
        op = e[1]
        a = self.ev(e[2], esc, mundo, prof + 1)
        b = self.ev(e[3], esc, mundo, prof + 1)
        res = []
        for x, y in self.produto([a, b]):
            if isinstance(x, Desconhecido) or isinstance(y, Desconhecido):
                res.append(x if isinstance(x, Desconhecido) else y)
                continue
            try:
                if op == "%" and isinstance(x, str):
                    args = tuple(y) if isinstance(y, list) else (y,)
                    if any(isinstance(z, Desconhecido) for z in args):
                        res.append(Desconhecido("formato"))
                    else:
                        res.append(x % args)
                elif op == "+":
                    res.append(x + y)
                elif op == "-":
                    res.append(x - y)
                elif op == "*":
                    res.append(x * y)
                elif op == "/":
                    res.append(x / y if isinstance(x, float) or isinstance(y, float) else x // y)
                else:
                    res.append(Desconhecido(op))
            except Exception:  # noqa: BLE001 - valor que não combina vira desconhecido
                res.append(Desconhecido("op " + op))
        return res

    def indice(self, e, esc, mundo, prof):
        res = []
        for base, k in self.produto([self.ev(e[1], esc, mundo, prof + 1), self.ev(e[2], esc, mundo, prof + 1)]):
            if isinstance(base, dict):
                if isinstance(k, Desconhecido):
                    res += [self._val(v) for v in base.values()]
                elif k in base:
                    res += self._vals(base[k])
                else:
                    continue  # a fase não tem essa chave: este mundo não fala
            elif isinstance(base, list) and isinstance(k, int) and -len(base) <= k < len(base):
                res.append(base[k])
            else:
                res.append(Desconhecido("índice"))
        return res

    @staticmethod
    def _vals(v):
        return list(v[1]) if isinstance(v, tuple) and v and v[0] == "varios" else [v]

    def _val(self, v):
        return self._vals(v)[0]

    def chamada(self, e, esc, mundo, prof):
        f = e[1]
        args = e[2]
        nome = f[2] if f[0] == "attr" else (f[1] if f[0] == "id" else None)
        if f[0] == "attr" and f[1] == ("id", "Game") and nome == "txt" and args:
            return self.ev(args[0], esc, mundo, prof + 1)
        if f[0] == "attr" and f[1] == ("id", "Game") and nome == "nome_piloto":
            return ["{NOME}"]
        if f[0] == "attr" and f[1] == ("id", "Game") and nome == "nome_ala":
            return ["{ALA}"]
        if f[0] == "id" and nome in ("str", "tr") and len(args) == 1:
            res = []
            for v in self.ev(args[0], esc, mundo, prof + 1):
                res.append(v if isinstance(v, (str, Desconhecido)) else gd_str(v))
            return res
        if f[0] == "attr" and nome in ("to_upper", "to_lower", "strip_edges"):
            res = []
            for v in self.ev(f[1], esc, mundo, prof + 1):
                if isinstance(v, str):
                    v = v.upper() if nome == "to_upper" else (v.lower() if nome == "to_lower" else v.strip())
                res.append(v)
            return res
        if f[0] == "attr" and nome == "get" and args:
            res = []
            padrao = self.ev(args[1], esc, mundo, prof + 1) if len(args) > 1 else [None]
            for base in self.ev(f[1], esc, mundo, prof + 1):
                if not isinstance(base, dict):
                    res.append(Desconhecido("get"))
                    continue
                for k in self.ev(args[0], esc, mundo, prof + 1):
                    if isinstance(k, Desconhecido):
                        for v in base.values():
                            res += self._vals(v)
                        res += padrao
                    elif k in base:
                        res += self._vals(base[k])
                    else:
                        res += padrao
            return res
        return [Desconhecido("chamada %s" % nome)]


def gd_str(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return ("%.1f" % v) if v == int(v) else repr(v)
    return str(v)


def substituir(e, troca):
    """Troca ('id', param) por troca[param] (que já vem com o escopo de quem chamou)."""
    if isinstance(e, tuple):
        if e and e[0] == "id" and e[1] in troca:
            return troca[e[1]]
        if e and e[0] == "escopo":
            return e  # já resolvido em outro escopo
        return tuple(substituir(x, troca) for x in e)
    if isinstance(e, list):
        return [substituir(x, troca) for x in e]
    return e


def usa(e, nomes):
    if isinstance(e, tuple):
        if e and e[0] == "id" and e[1] in nomes:
            return True
        if e and e[0] == "escopo":
            return False
        return any(usa(x, nomes) for x in e)
    if isinstance(e, list):
        return any(usa(x, nomes) for x in e)
    return False


def ids_alcancaveis(e, esc, vistos=None):
    """Identificadores usados por 'e', seguindo as variáveis locais."""
    if vistos is None:
        vistos = set()
    res = set()
    if isinstance(e, tuple):
        if e and e[0] == "escopo":
            return ids_alcancaveis(e[2], e[1], vistos)
        if e and e[0] == "id":
            res.add(e[1])
            if esc.func is not None and e[1] in esc.func.locais and (id(esc.func), e[1]) not in vistos:
                vistos.add((id(esc.func), e[1]))
                for x in esc.func.locais[e[1]]:
                    res |= ids_alcancaveis(x, esc, vistos)
            return res
        for x in e:
            res |= ids_alcancaveis(x, esc, vistos)
    elif isinstance(e, list):
        for x in e:
            res |= ids_alcancaveis(x, esc, vistos)
    return res


# =============================================================================
#  Regras do jogo (lidas dos scripts)
# =============================================================================
def ler_falantes(arq_retrato):
    m = re.search(r"const FALANTES := \[(.*?)\n\]", arq_retrato.src, re.S)
    if not m:
        sys.exit("não achei Retrato.FALANTES em scripts/retrato.gd")
    return re.findall(r'\["([^"]+)",\s*"([^"]+)"\]', m.group(1))


def ler_pilotos(arq_game):
    m = re.search(r"const PILOTOS := \{(.*?)\n\}", arq_game.src, re.S)
    nomes = dict(re.findall(r'"(homem|mulher)":\s*\{[^}]*"ala_nome":\s*"([^"]+)"', m.group(1)))
    # nome do ala quando o piloto é 'g' = ala_nome do gênero oposto
    return {"homem": nomes["mulher"], "mulher": nomes["homem"]}


class Regras:
    def __init__(self, falantes, ala_de, duplas):
        self.falantes = falantes
        self.ala_de = ala_de
        self.duplas = duplas

    def id_do_titulo(self, titulo, genero):
        """Retrato.id_do_titulo(): o título cru (com {ALA}) ou o exibido."""
        t = titulo.upper()
        if not t.strip():
            return ""
        nome = "{NOME}"  # o extrator não conhece o nome digitado
        ala = self.ala_de[genero].upper()
        for trecho, quem in self.falantes:
            if trecho in t:
                return quem
            if "{" in trecho and trecho.replace("{NOME}", nome).replace("{ALA}", ala) in t:
                return quem
        return ""

    def voz_de(self, quem, genero):
        if quem == "ala":
            return self.ala_de[genero].lower().replace(" ", "_")
        if quem == "piloto":
            return "piloto_" + genero
        return quem

    def caminho(self, quem, chave, genero):
        if quem in self.duplas:
            return "audio/vozes/%s/%s.ogg" % (self.voz_de(quem, genero), chave)
        return "audio/vozes/%s.ogg" % chave

    def texto_falado(self, cru, genero):
        """Voz.texto_falado()."""
        fem = genero == "mulher"
        s = re.sub(r"(?i)\b(tenente)\s+\{NOME\}", r"\1", cru)
        s = s.replace("{NOME}", "Tenente").replace("{ALA}", self.ala_de[genero])
        s = escolher(s, r"\{([^{}|]*)\|([^{}|]*)\}", fem)
        s = escolher(s, r"\[([^\[\]|]*)\|([^\[\]|]*)\]", not fem)
        s = re.sub(r"\[[^\[\]|]*\]", "", s)
        s = re.sub(r"[ \t]+([,.!?;:…])", r"\1", s)
        s = re.sub(r"[ \t]{2,}", " ", s)
        return s.strip(" \t\n\r")


def escolher(s, padrao, fem):
    return re.sub(padrao, lambda m: m.group(2) if fem else m.group(1), s)


def chave_de(falado):
    """Voz.chave_de(): 12 primeiros hex do md5 (UTF-8)."""
    return hashlib.md5(falado.encode("utf-8")).hexdigest()[:12]


# =============================================================================
#  Coleta
# =============================================================================
def coletar(arquivos, av, avisos):
    """[(titulo_cru, texto_cru, origem, fonte)] de todas as transmissões e falas."""
    falas = []
    # 1) funções que repassam título/texto até um sumidouro (ponto fixo por arquivo)
    repassa = {}  # (arquivo, função) -> [(titulo_ast, texto_ast)] em termos dos parâmetros
    for _ in range(6):
        mudou = False
        for arq in arquivos:
            for f in arq.funcoes.values():
                for nome, args, linha in f.chamadas():
                    for tit, txt in emissoes(arq, nome, args, f, repassa):
                        if usa(tit, f.params) or usa(txt, f.params):
                            lst = repassa.setdefault((arq.nome, f.nome), [])
                            if (tit, txt) not in lst:
                                lst.append((tit, txt))
                                mudou = True
        if not mudou:
            break
    # 2) chamadas concretas. Uma função que repassa e é chamada no próprio
    # arquivo fala pelas chamadas; uma que ninguém chama ali (chamada de fora,
    # como ao_cair_imperador(nome)) fala com os parâmetros desconhecidos
    # (um dicionário consultado por eles vale por todos os seus valores).
    chamadas_arq = {arq.nome: {c[0] for f in arq.funcoes.values() for c in f.chamadas()} for arq in arquivos}
    vistas = set()
    for arq in arquivos:
        for f in arq.funcoes.values():
            esc = Escopo(arq, f)
            repassadora = (arq.nome, f.nome) in repassa and f.nome in chamadas_arq[arq.nome]
            for nome, args, linha in f.chamadas():
                for tit, txt in emissoes(arq, nome, args, f, repassa):
                    if repassadora and (usa(tit, f.params) or usa(txt, f.params)):
                        continue
                    origem = "%s:%d" % (arq.nome, linha)
                    chave = (origem, repr(tit), repr(txt))
                    if chave in vistas:
                        continue
                    vistas.add(chave)
                    for t, x in avaliar_par(av, tit, txt, esc, avisos, origem):
                        fonte = "game_data" if "dados" in ids_alcancaveis(("arr", [tit, txt]), esc) else "transmissao"
                        falas.append((t, x, origem, fonte))
    # 3) cinemáticas: Prologo.ROTEIROS -> planos -> falas [segundo, texto, quem?]
    pro = next((a for a in arquivos if a.classe == "Prologo"), None)
    if pro is not None:
        for roteiros in av.global_(pro, "ROTEIROS"):
            if not isinstance(roteiros, dict):
                continue
            for nome_r, rot in roteiros.items():
                for plano in av._vals(rot.get("planos", []))[0] if isinstance(rot, dict) else []:
                    for fala in plano.get("falas", []):
                        titulo = fala[2] if len(fala) > 2 else "NARRADOR"
                        falas.append((titulo, fala[1], "prologo.gd:%s/%s" % (nome_r, plano.get("id")), "cinematica"))
    return falas


def emissoes(arq, nome, args, f, repassa):
    """(titulo_ast, texto_ast) que uma chamada 'nome(args)' dentro de f produz."""
    esc = Escopo(arq, f)
    res = []
    if nome in SUMIDOUROS:
        it, ix = SUMIDOUROS[nome]
        if len(args) > max(it, ix):
            res.append((args[it], args[ix]))
        return res
    alvo = arq.funcoes.get(nome)
    if alvo is None or (arq.nome, nome) not in repassa or alvo is f:
        return res
    troca = {}
    for k, p in enumerate(alvo.params):
        if k < len(args):
            troca[p] = ("escopo", esc, args[k]) if not usa(args[k], f.params) else args[k]
        elif p in alvo.padroes:
            troca[p] = ("escopo", Escopo(arq, alvo), alvo.padroes[p])
        else:
            troca[p] = ("unk", "faltou " + p)
    for tit, txt in repassa[(arq.nome, nome)]:
        res.append((embrulhar(substituir(tit, troca), alvo, arq, f), embrulhar(substituir(txt, troca), alvo, arq, f)))
    return res


def embrulhar(e, alvo, arq, f):
    """Partes da expressão que eram do corpo do 'alvo' continuam no escopo dele
    (as variáveis locais do alvo); os argumentos de f (com parâmetros soltos)
    seguem soltos para a próxima rodada."""
    if usa(e, f.params):
        return e
    return ("escopo", Escopo(arq, alvo), e)


def avaliar_par(av, tit, txt, esc, avisos, origem):
    ids = ids_alcancaveis(("arr", [tit, txt]), esc)
    mundos = [{}]
    for nome in MUNDOS:
        if nome in ids:
            mundos = [dict(m, **{nome: v}) for m in mundos for v in av.lista_mundo(nome)]
    res = []
    for mundo in mundos:
        ts = av.ev(tit, esc, mundo)
        xs = av.ev(txt, esc, mundo)
        for t, x in itertools.product(ts, xs):
            if isinstance(t, Desconhecido) or isinstance(x, Desconhecido) or not isinstance(t, str) or not isinstance(x, str):
                if not (isinstance(t, str) and t.strip() == ""):
                    avisos.append("%s: não deu para saber %r / %r" % (origem, t if not isinstance(t, str) else t[:40], x if not isinstance(x, str) else x[:40]))
                continue
            res.append((t, x))
    return res


## Fala de Vega ao entrar no oceano (fase_base.gd, TEXTO_MODULO_ABISSAL), dita
## junto com a missão das fases "oceano". Se esta cópia dos scripts ainda não
## tem a constante, vale este texto (o mesmo do jogo principal).
ABISSAL_PADRAO = ("Módulo abissal ativo: o gerador de escudo fechou uma redoma de pressão em volta da X-1 "
                  "e os motores viraram hidrojatos. Lá embaixo a pressão esmaga aço — não encoste o campo nas rochas.")


def ajustar_abissal(por_nome, av, brutas):
    """A fala do módulo abissal sai sozinha (Modo Aventura) ou antes da missão
    só nas fases "oceano" (jogador.modo_submarino). O extrator não sabe quando o jogador está no
    modo submarino: fica só com as combinações das fases oceano e, se esta
    cópia dos scripts ainda não monta a fala, acrescenta-a."""
    base = por_nome.get("fase_base.gd")
    abissal = ABISSAL_PADRAO
    if base is not None and "TEXTO_MODULO_ABISSAL" in base.globais:
        v = [x for x in av.global_(base, "TEXTO_MODULO_ABISSAL") if isinstance(x, str)]
        abissal = v[0] if v else abissal
    missoes = []
    for fases in av.global_(por_nome["game_data.gd"], "FASES"):
        if isinstance(fases, dict):
            for _, d in fases.items():
                d = av._val(d)
                if isinstance(d, dict) and d.get("tipo") == "oceano" and isinstance(d.get("missao"), str):
                    missoes.append(d["missao"])
    combinadas = [abissal + "\n\n" + m for m in missoes]
    # sozinha (incursões do Modo Aventura) ou antes da missão de uma fase oceano
    res = [b for b in brutas if abissal not in b[1] or b[1] == abissal or b[1] in combinadas]
    achadas = {b[1] for b in res}
    for x in combinadas:
        if x not in achadas:
            res.append(("TRANSMISSÃO — ALMIRANTE VEGA", x, "fase_base.gd:TEXTO_MODULO_ABISSAL", "game_data"))
    return res


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--saida", default=os.path.join(AQUI, "falas.json"))
    ap.add_argument("-v", "--verboso", action="store_true")
    ap.add_argument("--scripts", default=SCRIPTS, help="pasta dos .gd (padrão: scripts/ do projeto)")
    ap.add_argument("--conferir", nargs=2, metavar=("TEXTO_CRU", "GENERO"),
                    help="só mostra o texto falado e a chave de um texto cru")
    a = ap.parse_args()
    arquivos = []
    for raiz, _, nomes in os.walk(a.scripts):
        for n in sorted(nomes):
            if n.endswith(".gd"):
                arquivos.append(Arquivo(os.path.join(raiz, n)))
    por_nome = {x.nome: x for x in arquivos}
    voz_src = por_nome["voz.gd"].src
    duplas = re.findall(r'"(\w+)"', re.search(r"const VOZES_DUPLAS := \[(.*?)\]", voz_src).group(1))
    regras = Regras(ler_falantes(por_nome["retrato.gd"]), ler_pilotos(por_nome["game.gd"]), duplas)
    if a.conferir:
        f = regras.texto_falado(a.conferir[0], a.conferir[1])
        print(chave_de(f), f)
        return
    av = Avaliador(arquivos)
    avisos = []
    brutas = coletar(arquivos, av, avisos)
    brutas = ajustar_abissal(por_nome, av, brutas)
    saida = OrderedDict()
    sem_voz = Counter()
    fontes = Counter()
    for titulo, cru, origem, fonte in brutas:
        por_genero = {}
        for genero in ("homem", "mulher"):
            quem = regras.id_do_titulo(titulo, genero)
            if quem == "":
                sem_voz[titulo] += 1
                continue
            falado = regras.texto_falado(cru, genero)
            if not falado:
                continue
            voz = regras.voz_de(quem, genero)
            chave = chave_de(falado)
            por_genero[genero] = (voz, chave, falado, quem)
        iguais = len(por_genero) == 2 and por_genero["homem"][:2] == por_genero["mulher"][:2]
        for genero, (voz, chave, falado, quem) in por_genero.items():
            k = (voz, chave)
            if k in saida:
                if genero not in saida[k]["genero"] and saida[k]["genero"] != "ambos":
                    saida[k]["genero"] = "ambos"
                continue
            fontes[fonte] += 1
            saida[k] = OrderedDict([
                ("chave", chave), ("personagem", voz), ("texto_falado", falado),
                ("arquivo", regras.caminho(quem, chave, genero)),
                ("genero", "ambos" if iguais else genero), ("titulo", titulo), ("origem", origem)])
    lista = list(saida.values())
    with open(a.saida, "w", encoding="utf-8") as f:
        json.dump(lista, f, ensure_ascii=False, indent=1)
        f.write("\n")
    if a.verboso:
        for e in lista:
            print("%s  %-22s %-6s %s" % (e["chave"], e["personagem"], e["genero"], e["texto_falado"]))
    cont = Counter(e["personagem"] for e in lista)
    print("%d falas (por voz e texto) em %s" % (len(lista), os.path.relpath(a.saida, RAIZ)))
    for p, n in sorted(cont.items(), key=lambda x: (-x[1], x[0])):
        print("  %-22s %3d" % (p, n))
    print("por fonte: " + ", ".join("%s %d" % kv for kv in sorted(fontes.items())))
    if sem_voz:
        print("transmissões sem personagem (não faladas): " + ", ".join(sorted(sem_voz)))
    for w in sorted(set(avisos)):
        print("aviso: " + w)


if __name__ == "__main__":
    main()

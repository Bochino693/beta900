class_name Escultor
## =============================================================================
##  Escultor de malhas orgânicas. Parte de uma esfera de alta resolução e a
##  deforma como argila: "traços" são calombos e cavidades gaussianas (maçãs
##  do rosto, nariz, órbitas, peitorais, bíceps...) e o "perfil" afina ou
##  alarga a forma ao longo da altura (queixo, cintura, punho), cria sulcos
##  radiais (mechas de barba, nervuras de concha e de barbatana) e concentra
##  vértices na frente da peça, onde fica o detalhe. As normais são suavizadas
##  por vértice: rostos e músculos saem contínuos, sem as emendas de
##  primitivas sobrepostas. Cada malha fica em cache pela chave.
##
##  Também gera peças "duras" com facetas nítidas (gemas lapidadas, lâminas)
##  com normais por face.
## =============================================================================

static var _cache: Dictionary = {}
static var _sentido := 0  # 0 = ainda não testado; 1 = (a,c,b); -1 = invertido


## Traço de escultura: centro na esfera unitária (frente = -Z, cima = +Y),
## raio de influência, altura (positivo = calombo, negativo = cavidade) e
## escala anisotrópica (ex.: Vector3(2, 0.5, 1) = traço alongado na horizontal).
static func traco(c: Vector3, r: float, h: float, s: Vector3 = Vector3.ONE) -> Array:
	return [c.normalized(), r, h, s]


## Traço espelhado nos dois lados (x e -x).
static func par(c: Vector3, r: float, h: float, s: Vector3 = Vector3.ONE) -> Array:
	return [traco(c, r, h, s), traco(Vector3(-c.x, c.y, c.z), r, h, s)]


## Achata uma lista que mistura traços e pares de traços.
static func lista(itens: Array) -> Array:
	var saida: Array = []
	for t in itens:
		if t is Array and (t as Array).size() > 0 and (t as Array)[0] is Array:
			saida.append_array(t)
		else:
			saida.append(t)
	return saida


## Gera (ou devolve do cache) a malha esculpida.
## raios: semi-eixos do elipsoide base (em metros).
## perfil (opcional):
##   "afina_x": [y0, y1, fator0, fator1]  largura multiplicada de fator0 (em y0) a fator1 (em y1)
##   "afina_z": [y0, y1, fator0, fator1]  idem para a profundidade
##   "avanco":  [y0, y1, quanto]          empurra a frente (-Z) na faixa de altura
##   "achata_costas": fator              achata o lado de trás (+Z)
##   "piso": y                           corta (achata) tudo abaixo de y
##   "costelas": [n, amplitude, v0, v1, torcao]  sulcos ao longo dos meridianos
##                (v = 0 no topo, 1 embaixo; torcao ondula os sulcos)
##   "dens_u": a (0..1)  concentra vértices na frente (1 = uniforme)
##   "dens_v": b (0..1)  concentra vértices no equador (1 = uniforme)
##   "cheio": e (0..1)   deixa a forma mais "cheia"/quadrada (superelipsoide)
static func esculpir(chave: String, raios: Vector3, tracos: Array, perfil: Dictionary = {}, seg_u: int = 72, seg_v: int = 54) -> ArrayMesh:
	if _cache.has(chave):
		return _cache[chave]
	var nu := seg_u
	var nv := seg_v
	var largura := nu + 1
	var pos := PackedVector3Array()
	var uvs := PackedVector2Array()
	pos.resize((nv + 1) * largura)
	uvs.resize((nv + 1) * largura)
	var prep := _preparar(tracos)
	var du := float(perfil.get("dens_u", 1.0))
	var dv := float(perfil.get("dens_v", 1.0))
	for j in nv + 1:
		var v := float(j) / nv
		var s := v * 2.0 - 1.0
		var teta := PI * 0.5 + PI * 0.5 * (dv * s + (1.0 - dv) * s * s * s)
		for i in largura:
			var u := float(i) / nu
			var t := u * 2.0 - 1.0
			# u = 0 e u = 1 ficam nas costas (+Z); a frente (-Z) é u = 0.5
			var fi := PI + PI * (du * t + (1.0 - du) * t * t * t)
			var n := Vector3(sin(teta) * sin(fi), cos(teta), sin(teta) * cos(fi))
			pos[j * largura + i] = _ponto(n, teta, fi, raios, prep, perfil)
			uvs[j * largura + i] = Vector2(u, v)
	var idx := PackedInt32Array()
	for j in nv:
		for i in nu:
			var a := j * largura + i
			var b := a + 1
			var c := a + largura
			var e := c + 1
			if j > 0:
				_tri(idx, a, c, b)
			if j < nv - 1:
				_tri(idx, b, c, e)
	if _sentido == 0:
		# Godot desenha a face da frente em giro horário: confere uma vez com
		# uma esfera pura qual ordem de vértices aponta para fora.
		var n0 := Vector3(sin(1.2) * sin(0.3), cos(1.2), sin(1.2) * cos(0.3))
		var nb := Vector3(sin(1.2) * sin(0.35), cos(1.2), sin(1.2) * cos(0.35))
		var nc := Vector3(sin(1.25) * sin(0.3), cos(1.25), sin(1.25) * cos(0.3))
		var cr := (nb - n0).cross(nc - n0)
		_sentido = 1 if cr.dot(n0) > 0.0 else -1
	if _sentido < 0:
		_inverter(idx)
	var malha := _montar(pos, uvs, idx, _normais_suaves(pos, idx, largura, nu, nv))
	_cache[chave] = malha
	return malha


## Posição esculpida de uma direção da esfera unitária (para encaixar olhos,
## coroa, joias e barba exatamente na superfície da malha).
static func superficie(dir: Vector3, raios: Vector3, tracos: Array, perfil: Dictionary = {}) -> Vector3:
	var n := dir.normalized()
	var teta := acos(clampf(n.y, -1.0, 1.0))
	var fi := atan2(n.x, n.z)
	if fi < 0.0:
		fi += TAU
	return _ponto(n, teta, fi, raios, _preparar(tracos), perfil)


## Fuso (peça alongada no eixo Y, afinando para a ponta em +Y): espinhos,
## sobrancelhas, mechas, dentes de coroa, dedos de barbatana.
## curva: a ponta se desloca em X (fração do comprimento), como uma mecha
## de cabelo ou um chifre.
static func fuso(raio: float, comp: float, ponta: float = 0.12, seg: int = 20, curva: float = 0.0) -> ArrayMesh:
	var chave := "fuso%.3f|%.3f|%.3f|%d|%.3f" % [raio, comp, ponta, seg, curva]
	var perfil := {"afina_x": [-0.9, 0.95, 1.0, ponta], "afina_z": [-0.9, 0.95, 1.0, ponta]}
	if curva != 0.0:
		perfil["curva"] = curva * comp / raio
	return esculpir(chave, Vector3(raio, comp * 0.5, raio), [], perfil, seg, int(seg * 0.8))


## Tubo afunilado (raio do topo 0.5, da base 0.5 * razao, altura 1, sem
## tampas): caudas, mechas e tentáculos que dobram nas juntas sem "contas".
static func cilindro_afunilado(razao: float, seg: int = 18) -> CylinderMesh:
	var chave := "tubo%.3f|%d" % [razao, seg]
	if _cache.has(chave):
		return _cache[chave]
	var m := CylinderMesh.new()
	m.top_radius = 0.5
	m.bottom_radius = 0.5 * razao
	m.height = 1.0
	m.radial_segments = seg
	m.rings = 2
	m.cap_top = false
	m.cap_bottom = false
	_cache[chave] = m
	return m


## Cápsula (dedos, juntas) com as medidas exatas, sem distorcer as pontas.
static func capsula(raio: float, altura: float) -> CapsuleMesh:
	var chave := "cap%.3f|%.3f" % [raio, altura]
	if _cache.has(chave):
		return _cache[chave]
	var m := CapsuleMesh.new()
	m.radius = raio
	m.height = maxf(altura, raio * 2.0 + 0.01)
	m.radial_segments = 20
	m.rings = 8
	_cache[chave] = m
	return m


## Gema lapidada (corte brilhante simplificado) com facetas de normais
## próprias: brilha em pontos nítidos em vez de parecer uma bolinha.
static func gema(lados: int = 10) -> ArrayMesh:
	var chave := "gema%d" % lados
	if _cache.has(chave):
		return _cache[chave]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mesa := Vector3(0, 0.32, 0)
	var coroa_r := 0.62
	var cintura_r := 1.0
	var culet := Vector3(0, -0.95, 0)
	for k in lados:
		var a0 := TAU * k / lados
		var a1 := TAU * (k + 1) / lados
		var am := (a0 + a1) * 0.5
		var t0 := Vector3(cos(a0) * coroa_r, 0.32, sin(a0) * coroa_r)
		var t1 := Vector3(cos(a1) * coroa_r, 0.32, sin(a1) * coroa_r)
		var g0 := Vector3(cos(a0) * cintura_r, 0.0, sin(a0) * cintura_r)
		var g1 := Vector3(cos(a1) * cintura_r, 0.0, sin(a1) * cintura_r)
		var gm := Vector3(cos(am) * cintura_r * 1.02, 0.0, sin(am) * cintura_r * 1.02)
		_face(st, [mesa, t1, t0])
		_face(st, [t0, t1, gm])
		_face(st, [t0, gm, g0])
		_face(st, [t1, g1, gm])
		_face(st, [g0, gm, culet])
		_face(st, [gm, g1, culet])
	var m := st.commit()
	_cache[chave] = m
	return m


## Lâmina facetada (dente de tridente, espinho de coroa, barbatana rígida):
## seção em losango afinando até a ponta, arestas vivas.
static func lamina(largura: float, espessura: float, comp: float, curva: float = 0.0) -> ArrayMesh:
	var chave := "lamina%.3f|%.3f|%.3f|%.3f" % [largura, espessura, comp, curva]
	if _cache.has(chave):
		return _cache[chave]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var aneis := 6
	var secoes: Array = []
	for k in aneis + 1:
		var f := float(k) / aneis
		var w := largura * 0.5 * (1.0 - pow(f, 1.6))
		var e := espessura * 0.5 * (1.0 - f * 0.85)
		var y := f * comp
		var dx := curva * f * f * comp
		secoes.append([Vector3(dx + w, y, 0), Vector3(dx, y, -e), Vector3(dx - w, y, 0), Vector3(dx, y, e)])
	var topo := Vector3(curva * comp, comp * 1.08, 0)
	for k in aneis:
		var s0: Array = secoes[k]
		var s1: Array = secoes[k + 1]
		for q in 4:
			var a: Vector3 = s0[q]
			var b: Vector3 = s0[(q + 1) % 4]
			var c: Vector3 = s1[q]
			var d: Vector3 = s1[(q + 1) % 4]
			_face(st, [a, b, c])
			_face(st, [b, d, c])
	var ult: Array = secoes[aneis]
	for q in 4:
		_face(st, [ult[q], ult[(q + 1) % 4], topo])
	var base: Array = secoes[0]
	_face(st, [base[0], base[2], base[1]])
	_face(st, [base[0], base[3], base[2]])
	var m := st.commit()
	_cache[chave] = m
	return m


# -----------------------------------------------------------------------------
#  Internos
# -----------------------------------------------------------------------------
## Pré-calcula os traços em arrays planos (o laço por vértice é o gargalo).
static func _preparar(tracos: Array) -> Array:
	var cs := PackedVector3Array()
	var inv_s := PackedVector3Array()
	var hs := PackedFloat32Array()
	var inv_r2 := PackedFloat32Array()
	for t in tracos:
		cs.append(t[0])
		var s: Vector3 = t[3]
		inv_s.append(Vector3(1.0 / s.x, 1.0 / s.y, 1.0 / s.z))
		hs.append(float(t[2]))
		inv_r2.append(1.0 / (float(t[1]) * float(t[1])))
	return [cs, inv_s, hs, inv_r2]


static func _ponto(n: Vector3, teta: float, fi: float, raios: Vector3, prep: Array, perfil: Dictionary) -> Vector3:
	var cs: PackedVector3Array = prep[0]
	var inv_s: PackedVector3Array = prep[1]
	var hs: PackedFloat32Array = prep[2]
	var inv_r2: PackedFloat32Array = prep[3]
	var d := 0.0
	for k in cs.size():
		var q := (n - cs[k]) * inv_s[k]
		var e := q.length_squared() * inv_r2[k]
		if e < 9.0:
			d += hs[k] * exp(-e)
	if perfil.has("costelas"):
		var c: Array = perfil["costelas"]
		var v := teta / PI
		var v0 := float(c[2])
		var v1 := float(c[3])
		var janela := smoothstep(v0, v0 + 0.08, v) * (1.0 - smoothstep(v1 - 0.08, v1, v))
		var torcao := float(c[4]) if c.size() > 4 else 0.0
		var ang := float(c[0]) * (fi + torcao * sin(teta * 7.0))
		# segunda harmônica fora de fase: mechas de larguras irregulares
		var onda := clampf(cos(ang) * 0.75 + cos(ang * 1.62 + 2.1) * 0.25, -1.0, 1.0)
		# cristas arredondadas e vales mais estreitos (mechas, nervuras)
		d += float(c[1]) * janela * (1.0 - pow(1.0 - (onda * 0.5 + 0.5), 2.0) * 2.0)
	var nn := n
	if perfil.has("cheio"):
		var k := pow(maxf(sin(teta), 0.0001), float(perfil["cheio"]) - 1.0)
		nn.x *= k
		nn.z *= k
	var p := _perfil(nn * (1.0 + d), perfil)
	return p * raios


static func _perfil(p: Vector3, perfil: Dictionary) -> Vector3:
	if perfil.has("afina_x"):
		var a: Array = perfil["afina_x"]
		p.x *= lerpf(float(a[2]), float(a[3]), smoothstep(float(a[0]), float(a[1]), p.y))
	if perfil.has("afina_z"):
		var a: Array = perfil["afina_z"]
		p.z *= lerpf(float(a[2]), float(a[3]), smoothstep(float(a[0]), float(a[1]), p.y))
	if perfil.has("avanco") and p.z < 0.0:
		var a: Array = perfil["avanco"]
		var meio := lerpf(float(a[0]), float(a[1]), 0.5)
		var faixa := smoothstep(float(a[0]), meio, p.y) * (1.0 - smoothstep(meio, float(a[1]), p.y))
		p.z -= float(a[2]) * faixa * (-p.z)
	if perfil.has("achata_costas") and p.z > 0.0:
		p.z *= float(perfil["achata_costas"])
	if perfil.has("curva"):
		var t := (p.y + 1.0) * 0.5
		p.x += float(perfil["curva"]) * t * t
	if perfil.has("piso"):
		var y0 := float(perfil["piso"])
		if p.y < y0:
			p.y = y0 + (p.y - y0) * 0.08
	return p


static func _tri(idx: PackedInt32Array, a: int, b: int, c: int) -> void:
	idx.append(a)
	idx.append(b)
	idx.append(c)


static func _inverter(idx: PackedInt32Array) -> void:
	for k in range(0, idx.size(), 3):
		var tmp := idx[k + 1]
		idx[k + 1] = idx[k + 2]
		idx[k + 2] = tmp


static func _logico(k: int, largura: int, nu: int, nv: int) -> int:
	var j := floori(float(k) / largura)
	var i := k - j * largura
	if j == 0:
		return 0
	if j == nv:
		return 1
	return 2 + (j - 1) * nu + (i % nu)


## Normais suaves somando as faces em índices "lógicos" (emenda e polos
## unificados, para não aparecer costura).
static func _normais_suaves(pos: PackedVector3Array, idx: PackedInt32Array, largura: int, nu: int, nv: int) -> PackedVector3Array:
	var acum := PackedVector3Array()
	acum.resize(2 + (nv - 1) * nu)
	for k in range(0, idx.size(), 3):
		var p0 := pos[idx[k]]
		var fn := (pos[idx[k + 2]] - p0).cross(pos[idx[k + 1]] - p0)
		acum[_logico(idx[k], largura, nu, nv)] += fn
		acum[_logico(idx[k + 1], largura, nu, nv)] += fn
		acum[_logico(idx[k + 2], largura, nu, nv)] += fn
	var normais := PackedVector3Array()
	normais.resize(pos.size())
	for k in pos.size():
		var nn := acum[_logico(k, largura, nu, nv)]
		normais[k] = nn.normalized() if nn.length_squared() > 0.0 else pos[k].normalized()
	return normais


static func _montar(pos: PackedVector3Array, uvs: PackedVector2Array, idx: PackedInt32Array, normais: PackedVector3Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = normais
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return malha


## Face plana (normal própria) para peças facetadas. Os vértices chegam em
## giro anti-horário visto de fora; o Godot quer horário, então inverte.
static func _face(st: SurfaceTool, v: Array) -> void:
	var a: Vector3 = v[0]
	var b: Vector3 = v[1]
	var c: Vector3 = v[2]
	var n := (b - a).cross(c - a).normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(c)
	st.set_normal(n)
	st.add_vertex(b)

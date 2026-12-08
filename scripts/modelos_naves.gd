class_name ModelosNaves
## =============================================================================
##  Modelos em alta resolução (superfície dura) da nave X-1 e dos inimigos
##  mecânicos, esculpidos por ferramentas/esculpir/naves.py em
##  res://modelos3d/naves.glb. Cada malha do .glb se chama
##  "<modelo>_<pivô>__<campo>" e já vem nas coordenadas do pivô.
##  ModelosNaves.criar(tipo) devolve null se o .glb não existir (o jogo cai
##  nos modelos procedurais de Modelos).
##
##  Poucas chamadas de desenho: cada pivô vem numa malha só,
##  "<modelo>_<pivô>__pal-<campo0>-<campo1>-...", com o índice da tinta no
##  alfa da cor do vértice; aqui ela ganha um material de paleta (shader
##  "casco" com paleta = true) montado com os materiais de cada campo.
##  Halos e chamas de um mesmo pivô também viram uma malha aditiva só.
##  Peças fixas repetidas (anel da estação, blocos do portal) são fundidas
##  numa malha na primeira vez (em cache).
## =============================================================================

const GLB := "res://modelos3d/naves.glb"

static var _mats: Dictionary = {}
static var _ind: Dictionary = {}


static func disponivel() -> bool:
	return _tem(Modelos.malhas_glb(GLB), "nave_corpo")


static func criar(tipo: String) -> Node3D:
	var hd := Modelos.malhas_glb(GLB)
	if not _tem(hd, "nave_corpo"):
		return null
	match tipo:
		"nave":
			return nave(hd)
		"caca":
			return caca(hd)
		"drone":
			return drone(hd)
		"mina":
			return mina(hd, Color(0.12, 0.14, 0.16), Color(1.0, 0.15, 0.1))
		"mina_espacial":
			return mina(hd, Color(0.25, 0.25, 0.3), Color(0.2, 0.6, 1.0))
		"robo":
			return robo(hd)
		"sentinela":
			return sentinela(hd)
		"torreta":
			return torreta(hd)
		"soldadinho":
			return soldadinho(hd)
		"cristal":
			return cristal(hd)
		"teg_caca":
			return teg_caca(hd)
		"teg_fragata":
			return teg_fragata(hd)
		"armada_caca":
			return armada_caca(hd)
		"armada_cruzador":
			return armada_cruzador(hd)
		"estacao_aurora":
			return estacao_aurora(hd, false)
		"estacao_aurora_danificada":
			return estacao_aurora(hd, true)
		"alvo":
			return alvo(hd, false)
		"alvo_ouro":
			return alvo(hd, true)
		"alvo_blindado":
			return alvo_blindado(hd)
		"portal_velocidade":
			return portal(hd, 1.0)
		"portal_rota":
			return portal(hd, 40.0 / 9.0)
		"cabine_interior":
			return cabine_interior()
	return null


# -----------------------------------------------------------------------------
#  Montagem
# -----------------------------------------------------------------------------
## Nomes dos nós do .glb de uma peça ("<prefixo>__...").
static func _nos(hd: Dictionary, prefixo: String) -> Array:
	if int(_ind.get("#", -1)) != hd.size():
		_ind = {"#": hd.size()}
		for nome in hd:
			var s := String(nome)
			var k := s.get_slice("__", 0)
			if not _ind.has(k):
				_ind[k] = []
			(_ind[k] as Array).append(s)
	return _ind.get(prefixo, [])


static func _tem(hd: Dictionary, prefixo: String) -> bool:
	return not _nos(hd, prefixo).is_empty()


## Encaixa no pivô as malhas da peça: a de paleta (criados["pal"]) e as
## separadas (vidro, anéis, placas...: criados[campo]).
static func _encaixar(pai: Node3D, hd: Dictionary, prefixo: String, mats: Dictionary) -> Dictionary:
	var criados := {}
	for s in _nos(hd, prefixo):
		var campo := String(s).substr(prefixo.length() + 2)
		var mi := MeshInstance3D.new()
		mi.mesh = hd[s]
		if campo.begins_with("pal-"):
			mi.material_override = _paleta(mats, campo.substr(4).split("-"))
			campo = "pal"
		else:
			mi.material_override = mats.get(campo, mats.get("casco"))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.name = prefixo + "__" + campo
		pai.add_child(mi)
		criados[campo] = mi
	return criados


## Junta peças fixas entre si (mesma paleta) numa malha só, em cache.
## pecas = [[prefixo, Transform3D], ...]; campo = "pal" ou um campo separado.
static func _fundir(pai: Node3D, nome: String, hd: Dictionary, pecas: Array, mats: Dictionary, chave: String,
		campo: String = "pal") -> MeshInstance3D:
	var mat: Material = null
	var malha: ArrayMesh = _mats.get("fundir_" + chave)
	var st: SurfaceTool = SurfaceTool.new() if malha == null else null
	for p in pecas:
		var prefixo := String(p[0])
		for s in _nos(hd, prefixo):
			var c := String(s).substr(prefixo.length() + 2)
			var e_pal := c.begins_with("pal-")
			if (campo == "pal") != e_pal or (not e_pal and c != campo):
				continue
			if mat == null:
				mat = _paleta(mats, c.substr(4).split("-")) if e_pal else mats.get(c, mats.get("casco"))
			if st != null:
				st.append_from(hd[s], 0, p[1])
	if mat == null:
		return null
	if st != null:
		malha = st.commit()
		_mats["fundir_" + chave] = malha
	var mi := MeshInstance3D.new()
	mi.name = nome
	mi.mesh = malha
	mi.material_override = mat
	if campo != "pal":
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	return mi


static func _pivo(pai: Node3D, nome: String, pos: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Modelos.pivo(pai, pos)
	n.name = nome
	return n


static func _casco(cor: Color, params: Dictionary = {}) -> ShaderMaterial:
	var p := {"cor": cor}
	p.merge(params, true)
	return Modelos.shader_mat("casco", p)


# -----------------------------------------------------------------------------
#  Material de paleta
# -----------------------------------------------------------------------------
## Shader "casco" com paleta = true: tinta i = material do campo i. As linhas
## de painel, a fuligem e o pulso vêm do primeiro material de casco da lista.
static func _paleta(mats: Dictionary, campos: PackedStringArray) -> ShaderMaterial:
	var lista: Array = []
	var chave := "pal"
	for c in campos:
		var m: Material = mats.get(c, mats.get("casco"))
		lista.append(m)
		chave += "|%d" % m.get_instance_id()
	if _mats.has(chave):
		return _mats[chave]
	var casco := Shaders.obter("casco")
	var pm: ShaderMaterial = null
	for m in lista:
		if m is ShaderMaterial and (m as ShaderMaterial).shader == casco:
			pm = (m as ShaderMaterial).duplicate() as ShaderMaterial
			break
	if pm == null:
		pm = Shaders.material("casco", {})
	var cor := PackedVector4Array()
	var ven := PackedVector4Array()
	var emi := PackedVector4Array()
	var mt := PackedVector4Array()
	for m in lista:
		var s := _slot(m)
		cor.append(s[0])
		ven.append(s[1])
		emi.append(s[2])
		mt.append(s[3])
	while cor.size() < 16:
		cor.append(Vector4())
		ven.append(Vector4())
		emi.append(Vector4())
		mt.append(Vector4(0.0, 0.5, 0.0, 0.0))
	pm.set_shader_parameter("paleta", true)
	pm.set_shader_parameter("pal_cor", cor)
	pm.set_shader_parameter("pal_ven", ven)
	pm.set_shader_parameter("pal_emi", emi)
	pm.set_shader_parameter("pal_mat", mt)
	_mats[chave] = pm
	return pm


static func _sp(m: ShaderMaterial, nome: String, padrao: Variant) -> Variant:
	var v: Variant = m.get_shader_parameter(nome)
	return padrao if v == null else v


static func _lin(c: Variant) -> Color:
	if c is Vector3:
		var v: Vector3 = c
		return Color(v.x, v.y, v.z).srgb_to_linear()
	return (c as Color).srgb_to_linear()


## [cor (a = borda), ventre (a = variação), emissão (a = linhas), (metal, rugos, painéis, desgaste)]
static func _slot(m: Material) -> Array:
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		if sm.shader == Shaders.obter("casco"):
			var c := _lin(_sp(sm, "cor", Color(0.85, 0.87, 0.9)))
			var v := _lin(_sp(sm, "cor_ventre", _sp(sm, "cor", Color(0.85, 0.87, 0.9))))
			var eb := float(_sp(sm, "emissao_base", 0.0))
			return [Vector4(c.r, c.g, c.b, float(_sp(sm, "borda", 0.0))),
					Vector4(v.r, v.g, v.b, float(_sp(sm, "variacao", 0.05))),
					Vector4(c.r * eb, c.g * eb, c.b * eb, float(_sp(sm, "emissao", 0.0))),
					Vector4(float(_sp(sm, "metal", 0.2)), float(_sp(sm, "rugos", 0.38)), float(_sp(sm, "paineis", 0.6)),
							float(_sp(sm, "desgaste", 0.7)))]
		# metal nobre (ouro) e afins: metal polido na cor do material
		var o := _lin(_sp(sm, "cor", Color(1.0, 0.78, 0.34)))
		var eo := float(_sp(sm, "emissao", 0.12))
		return [Vector4(o.r, o.g, o.b, 0.0), Vector4(o.r, o.g, o.b, 0.02), Vector4(o.r * eo, o.g * eo, o.b * eo, 0.0),
				Vector4(float(_sp(sm, "metal", 1.0)), float(_sp(sm, "rugos", 0.22)), 0.0, 0.0)]
	var st := m as StandardMaterial3D
	var a := st.albedo_color.srgb_to_linear()
	if st.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		# lâmpada (Modelos.brilho): só emissão
		return [Vector4(a.r, a.g, a.b, 0.0), Vector4(a.r, a.g, a.b, 0.0), Vector4(a.r, a.g, a.b, 0.0),
				Vector4(0.0, 0.3, 0.0, -1.0)]
	var e := Color.BLACK
	if st.emission_enabled:
		e = st.emission.srgb_to_linear() * st.emission_energy_multiplier
	return [Vector4(a.r, a.g, a.b, 0.0), Vector4(a.r, a.g, a.b, 0.0), Vector4(e.r, e.g, e.b, 0.0),
			Vector4(st.metallic, st.roughness, 0.0, 0.0)]


# -----------------------------------------------------------------------------
#  Halos e chamas (aditivos, uma malha por nó)
# -----------------------------------------------------------------------------
## Cone de chama: base larga no bocal (y = -0,5) afinando até a ponta
## (y = +0,5); a cor dos vértices apaga a chama em direção à ponta.
## Girado 90° em X, a ponta aponta para trás (+Z).
static func _malha_chama() -> ArrayMesh:
	if _mats.has("malha_chama"):
		return _mats["malha_chama"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 24
	var aneis := 10
	for i in aneis:
		for j in seg:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var t := float(i + q[0]) / aneis
				var a := TAU * float(j + q[1]) / seg
				var raio := 0.66 * pow(1.0 - t, 0.7) * (1.0 + 0.12 * sin(t * PI))
				var alfa := pow(1.0 - t, 1.6)
				st.set_color(Color(1.0, 1.0, 1.0, alfa))
				st.set_normal(Vector3(cos(a), 0.3, sin(a)).normalized())
				st.add_vertex(Vector3(cos(a) * raio, t - 0.5, sin(a) * raio))
	var m := st.commit()
	_mats["malha_chama"] = m
	return m


## Triângulos soltos de uma forma unitária: [posições, alfas]. A chama vem
## com frente e verso (é vista por dentro também).
static func _tris(tipo: String) -> Array:
	var k := "tris_" + tipo
	if _mats.has(k):
		return _mats[k]
	var pos := PackedVector3Array()
	var alf := PackedFloat32Array()
	if tipo == "esfera":
		var arr := Modelos.esfera(12).surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in idx:
			pos.append(v[i])
			alf.append(1.0)
	else:
		var arr := _malha_chama().surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		for t in range(0, v.size(), 3):
			for j in [0, 1, 2, 0, 2, 1]:
				pos.append(v[t + j])
				alf.append(c[t + j].a)
	_mats[k] = [pos, alf]
	return _mats[k]


static func _mat_aditivo(emax: float) -> StandardMaterial3D:
	var chave := "aditivo%.2f" % emax
	if _mats.has(chave):
		return _mats[chave]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_color = Color(emax, emax, emax, 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_receive_shadows = true
	_mats[chave] = m
	return m


## Malha aditiva única com várias partes: [tipo ("esfera" | "chama"),
## Transform3D, cor (a = opacidade), energia]. Uma chamada de desenho.
static func _aditivo(pai: Node3D, partes: Array, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO,
		escala: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var emax := 0.01
	for p in partes:
		emax = maxf(emax, float(p[3]))
	var chave := "adt" + var_to_str(partes)
	var malha: ArrayMesh = _mats.get(chave)
	if malha == null:
		var vs := PackedVector3Array()
		var cs := PackedColorArray()
		for p in partes:
			var base: Array = _tris(String(p[0]))
			var xf: Transform3D = p[1]
			var cor: Color = p[2]
			var k := float(p[3]) / emax
			vs.append_array(xf * (base[0] as PackedVector3Array))
			for a in (base[1] as PackedFloat32Array):
				cs.append(Color(cor.r * k, cor.g * k, cor.b * k, a * cor.a))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vs
		arr[Mesh.ARRAY_COLOR] = cs
		malha = ArrayMesh.new()
		malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_mats[chave] = malha
	var mi := Modelos.parte(pai, malha, _mat_aditivo(emax), pos, rot, escala)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Parte esférica de _aditivo (halo de raio "raio" em "pos").
static func _esf(pos: Vector3, raio: float, cor: Color, energia: float) -> Array:
	return ["esfera", Transform3D(Basis.from_scale(Vector3.ONE * raio * 2.0), pos), cor, energia]


## Halo aditivo em volta de uma luz (ajuda a ler o inimigo de longe).
static func _halo(pai: Node3D, pos: Vector3, raio: float, cor: Color, energia: float = 1.6) -> MeshInstance3D:
	return _aditivo(pai, [_esf(Vector3.ZERO, raio, cor, energia)], pos)


## Chama com núcleo claro, numa malha só (o nó é o cone de fora).
static func _chama(pai: Node3D, pos: Vector3, rot: Vector3, escala: Vector3, cor: Color, energia: float,
		nucleo: Color = Color(0, 0, 0, 0), energia_nucleo: float = 0.0) -> MeshInstance3D:
	var partes: Array = [["chama", Transform3D.IDENTITY, cor, energia]]
	if energia_nucleo > 0.0:
		partes.append(["chama", _xf_nucleo(), nucleo, energia_nucleo])
	return _aditivo(pai, partes, pos, rot, escala)


static func _xf_nucleo() -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(0.55, 0.6, 0.55)), Vector3(0, -0.2, 0))


## Chamas de motor: base no bocal, ponta para +Z (meta "chamas").
## bocais = [[posição do bocal, raio, comprimento], ...]
static func _chamas(pai: Node3D, bocais: Array, cor: Color, nucleo_cor: Color) -> Array:
	var out: Array = []
	for b in bocais:
		var raio: float = b[1]
		var comp: float = b[2]
		out.append(_chama(pai, (b[0] as Vector3) + Vector3(0, 0, comp * 0.5), Vector3(90, 0, 0),
				Vector3(raio / 0.66, comp, raio / 0.66), cor, 1.6, nucleo_cor, 2.2))
	return out


# -----------------------------------------------------------------------------
#  X-1 (nave do jogador)
# -----------------------------------------------------------------------------
const MOTOR := Vector3(0.64, -0.07, 2.78)   # x do motor direito, y, plano de saída
const VERDE_NAV := Color(0.1, 1.0, 0.3)
const VERMELHO_NAV := Color(1.0, 0.15, 0.1)


static func _mats_nave() -> Dictionary:
	if _mats.has("nave"):
		return _mats["nave"]
	var d := {
		"casco": _casco(Color(0.86, 0.88, 0.91), {"cor_ventre": Color(0.64, 0.67, 0.72), "metal": 0.25, "rugos": 0.34,
				"desgaste": 0.8, "sujeira": 0.55, "paineis": 0.5, "escala_painel": 1.9}),
		"escuro": _casco(Color(0.15, 0.16, 0.18), {"cor_ventre": Color(0.12, 0.13, 0.15), "cor_metal": Color(0.5, 0.52, 0.55),
				"metal": 0.55, "rugos": 0.42, "desgaste": 0.7, "sujeira": 0.4, "paineis": 0.3, "escala_painel": 2.6}),
		"acento": _casco(Color(1.0, 0.4, 0.07), {"cor_ventre": Color(0.85, 0.32, 0.05), "metal": 0.15, "rugos": 0.36,
				"desgaste": 0.9, "sujeira": 0.4, "paineis": 0.0}),
		"metal": _casco(Color(0.66, 0.68, 0.72), {"cor_metal": Color(0.85, 0.86, 0.88), "metal": 0.85, "rugos": 0.3,
				"desgaste": 0.5, "sujeira": 0.6, "paineis": 0.0, "variacao": 0.02}),
		"vidro": Modelos.vidro(Color(0.08, 0.2, 0.38), 0.5),
		"luz_branca": Modelos.brilho(Color(1.0, 0.95, 0.85), 2.2),
		"luz_painel": Modelos.brilho(Color(0.3, 0.85, 1.0), 2.0),
		"luz_motor": Modelos.brilho(Color(0.4, 0.85, 1.0), 5.0),
		"luz_canhao": Modelos.brilho(Color(0.4, 1.0, 0.7), 3.5),
		# luzes de navegação: verde a estibordo (+X), vermelha a bombordo (-X)
		"luz_nav_d": Modelos.brilho(VERDE_NAV, 5.0),
		"luz_nav_e": Modelos.brilho(VERMELHO_NAV, 5.0),
	}
	_mats["nave"] = d
	return d


## X-1: casco inteiro numa malha (paleta) + vidro da cabine + halos de
## navegação + 2 chamas = 5 chamadas de desenho.
static func nave(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	r.name = "Nave"
	var corpo := _encaixar(r, hd, "nave_corpo", _mats_nave())
	# halos das luzes de navegação (o brilho aditivo faz o "bloom")
	_aditivo(r, [_esf(Vector3(2.88, -0.21, 0.78), 0.08, VERDE_NAV, 2.0),
			_esf(Vector3(-2.88, -0.21, 0.78), 0.08, VERMELHO_NAV, 2.0)])
	# chamas dos motores: o script da nave ajusta escala e posição z
	var bocais: Array = []
	for s in [-1.0, 1.0]:
		bocais.append([Vector3(MOTOR.x * s, MOTOR.y, MOTOR.z), 0.42 * 0.66, 1.6])
	r.set_meta("chamas", _chamas(r, bocais, Color(0.25, 0.6, 1.0, 0.7), Color(0.7, 0.92, 1.0, 0.9)))
	# pivô da cabine (câmera em primeira pessoa) e vidro separado
	var cab := _pivo(r, "Cabine", Vector3(0, 0.45, -0.9))
	r.set_meta("cabine", cab)
	if corpo.has("vidro"):
		r.set_meta("vidro_cabine", corpo["vidro"])
	return r


# -----------------------------------------------------------------------------
#  INIMIGOS — silhuetas fortes e luzes acesas para ler bem pequenos na tela.
#  Orçamento: <= 15 mil triângulos e <= 4 chamadas de desenho por inimigo
#  (só peças animadas à parte ganham malha própria).
# -----------------------------------------------------------------------------
## Casco de inimigo: linhas de painel acesas na cor da facção e brilho de borda.
static func _casco_inimigo(cor: Color, cor_luz: Color, params: Dictionary = {}) -> ShaderMaterial:
	var p := {"cor_emissao": cor_luz, "emissao": 1.4, "pulso": 2.5, "cor_borda": cor_luz.lerp(Color.WHITE, 0.3),
			"borda": 0.25, "paineis": 0.55, "escala_painel": 2.0, "desgaste": 0.8, "sujeira": 0.55}
	p.merge(params, true)
	return _casco(cor, p)


static func _escuro(cor: Color = Color(0.1, 0.1, 0.12)) -> ShaderMaterial:
	return _casco(cor, {"cor_metal": Color(0.45, 0.46, 0.48), "metal": 0.6, "rugos": 0.45, "desgaste": 0.6,
			"sujeira": 0.4, "paineis": 0.25, "escala_painel": 2.6})


static func _metal(cor: Color = Color(0.6, 0.62, 0.66)) -> ShaderMaterial:
	return _casco(cor, {"cor_metal": Color(0.85, 0.86, 0.88), "metal": 0.85, "rugos": 0.32, "desgaste": 0.5,
			"sujeira": 0.6, "paineis": 0.0, "variacao": 0.02})


static func _mats_caca() -> Dictionary:
	if not _mats.has("caca"):
		var laranja := Color(1.0, 0.45, 0.08)
		_mats["caca"] = {
			"casco": _casco_inimigo(Color(0.42, 0.07, 0.06), laranja, {"cor_ventre": Color(0.2, 0.05, 0.05), "metal": 0.45, "rugos": 0.36}),
			"escuro": _escuro(Color(0.08, 0.08, 0.09)),
			"metal": _metal(),
			"luz": Modelos.brilho(Color(1.0, 0.55, 0.1), 4.5),
			"luz_motor": Modelos.brilho(Color(1.0, 0.45, 0.1), 5.0),
		}
	return _mats["caca"]


## Caça da Legião: escolta que atira; o corpo inteiro gira para o jogador.
## 2 chamadas: casco + halos dos motores.
static func caca(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	_encaixar(r, hd, "caca_corpo", _mats_caca())
	var laranja := Color(1.0, 0.45, 0.1)
	_aditivo(r, [_esf(Vector3(0.5, -0.02, 2.32), 0.3, laranja, 1.2), _esf(Vector3(-0.5, -0.02, 2.32), 0.3, laranja, 1.2)])
	return r


static func _mats_drone() -> Dictionary:
	if not _mats.has("drone"):
		var vermelho := Color(1.0, 0.15, 0.1)
		_mats["drone"] = {
			"casco": _casco_inimigo(Color(0.33, 0.35, 0.4), vermelho, {"metal": 0.7, "rugos": 0.3, "emissao": 1.0}),
			"escuro": _escuro(),
			"metal": _metal(),
			"luz": Modelos.brilho(vermelho, 5.0),
			"luz_motor": Modelos.brilho(Color(1.0, 0.3, 0.1), 3.5),
		}
	return _mats["drone"]


## Drone: núcleo com olho vermelho; o anel-rotor gira em volta do eixo Z.
## 3 chamadas: corpo + rotor + halo do olho.
static func drone(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	var m := _mats_drone()
	_encaixar(r, hd, "drone_corpo", m)
	var rotor := _pivo(r, "Rotor")
	_encaixar(rotor, hd, "drone_rotor", m)
	_halo(r, Vector3(0, 0, -0.62), 0.42, Color(1.0, 0.15, 0.1), 1.3)
	r.set_meta("anim_rotor_z", rotor)
	return r


static func _mats_mina(cor: Color, cor_luz: Color) -> Dictionary:
	var chave := "mina" + cor.to_html()
	if not _mats.has(chave):
		_mats[chave] = {
			"casco": _casco_inimigo(cor, cor_luz, {"metal": 0.75, "rugos": 0.34, "emissao": 1.2}),
			"escuro": _escuro(cor.darkened(0.45)),
			"metal": _metal(cor.lightened(0.45)),
			"luz": Modelos.brilho(cor_luz, 3.0),
			"luz_pisca": Modelos.brilho(cor_luz, 6.0),
		}
	return _mats[chave]


## Mina (oceano: escura/vermelha; espaço: azulada): gira devagar e pisca
## (o halo da lâmpada acende e apaga). 2 chamadas.
static func mina(hd: Dictionary, cor: Color, cor_luz: Color) -> Node3D:
	var r := Node3D.new()
	_encaixar(r, hd, "mina_corpo", _mats_mina(cor, cor_luz))
	r.set_meta("anim_pisca", [_halo(r, Vector3(0, 0, -1.0), 0.42, cor_luz, 1.6)])
	r.set_meta("anim_rotor", r)
	r.set_meta("virar", false)
	return r


static func _mats_robo() -> Dictionary:
	if not _mats.has("robo"):
		var vermelho := Color(1.0, 0.15, 0.08)
		_mats["robo"] = {
			"casco": _casco_inimigo(Color(0.55, 0.5, 0.42), vermelho, {"metal": 0.55, "rugos": 0.42, "emissao": 0.7,
					"cor_ventre": Color(0.42, 0.39, 0.33)}),
			"escuro": _escuro(Color(0.09, 0.09, 0.1)),
			"metal": _metal(),
			"acento": _casco(Color(0.9, 0.55, 0.05), {"metal": 0.3, "rugos": 0.4, "desgaste": 1.0, "paineis": 0.0}),
			"luz": Modelos.brilho(vermelho, 6.0),
			"luz_pisca": Modelos.brilho(Color(1.0, 0.2, 0.1), 5.0),
		}
	return _mats["robo"]


## Mech bípede: anda pelo chão (pernas animadas, pé em y = 0) e o torso
## gira para mirar o canhão duplo. 6 peças articuladas (uma malha cada) +
## halo da antena que pisca = 7 chamadas.
static func robo(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	var m := _mats_robo()
	_encaixar(r, hd, "robo_quadril", m)
	var pernas: Array = []
	for lado in [-1.0, 1.0]:
		var sufixo := "d" if lado > 0.0 else "e"
		var coxa := _pivo(r, "Coxa_" + sufixo, Vector3(1.25 * lado, 4.3, 0))
		_encaixar(coxa, hd, "robo_coxa_" + sufixo, m)
		var joelho := _pivo(coxa, "Joelho_" + sufixo, Vector3(0, -2.2, -0.45))
		_encaixar(joelho, hd, "robo_canela_" + sufixo, m)
		pernas.append([coxa, joelho, lado])
	r.set_meta("anim_pernas", pernas)
	var torso := _pivo(r, "Torso", Vector3(0, 5.2, 0))
	_encaixar(torso, hd, "robo_torso", m)
	r.set_meta("anim_pisca", [_halo(torso, Vector3(-0.9, 3.45, 0.6), 0.3, Color(1.0, 0.2, 0.1), 1.5)])
	r.set_meta("cabeca", torso)
	r.set_meta("virar", false)
	r.set_meta("centro", Vector3(0, 5.0, 0))
	return r


static func _mats_sentinela() -> Dictionary:
	if not _mats.has("sentinela"):
		var verde := Color(0.2, 1.0, 0.5)
		_mats["sentinela"] = {
			"casco": _casco_inimigo(Color(0.74, 0.76, 0.8), verde, {"metal": 0.6, "rugos": 0.26, "emissao": 1.1,
					"cor_ventre": Color(0.5, 0.52, 0.56)}),
			"escuro": _escuro(Color(0.08, 0.09, 0.11)),
			"metal": _metal(),
			"luz": Modelos.brilho(verde, 6.0),
			"luz_motor": Modelos.brilho(Color(0.3, 0.8, 1.0), 4.0),
		}
	return _mats["sentinela"]


## Sentinela: robô voador de escolta com olho de varredura e propulsores.
## 2 chamadas: casco + halos (olho e propulsores).
static func sentinela(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	_encaixar(r, hd, "sentinela_corpo", _mats_sentinela())
	var azul := Color(0.3, 0.8, 1.0)
	_aditivo(r, [_esf(Vector3(0, 0.05, -1.05), 0.45, Color(0.2, 1.0, 0.5), 1.2),
			_esf(Vector3(2.2, -0.78, 0.3), 0.28, azul, 1.3), _esf(Vector3(-2.2, -0.78, 0.3), 0.28, azul, 1.3)])
	return r


static func _mats_torreta() -> Dictionary:
	if not _mats.has("torreta"):
		var vermelho := Color(1.0, 0.15, 0.05)
		_mats["torreta"] = {
			"casco": _casco_inimigo(Color(0.32, 0.31, 0.3), vermelho, {"metal": 0.7, "rugos": 0.4, "emissao": 0.9}),
			"escuro": _escuro(Color(0.07, 0.07, 0.08)),
			"metal": _metal(),
			"acento": _casco(Color(0.95, 0.62, 0.05), {"metal": 0.3, "rugos": 0.45, "desgaste": 1.1, "sujeira": 0.7, "paineis": 0.0}),
			"luz": Modelos.brilho(vermelho, 6.0),
			"luz_pisca": Modelos.brilho(Color(1.0, 0.25, 0.1), 5.0),
		}
	return _mats["torreta"]


## Torreta antiaérea: a cabeça gira para mirar; a antena pisca.
## 4 chamadas: base + cabeça + halo do olho + halo da antena.
static func torreta(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	var m := _mats_torreta()
	_encaixar(r, hd, "torreta_base", m)
	var cabeca := _pivo(r, "Cabeca", Vector3(0, 2.8, 0))
	_encaixar(cabeca, hd, "torreta_cabeca", m)
	_halo(cabeca, Vector3(0, 0.27, -1.05), 0.4, Color(1.0, 0.15, 0.05), 0.8)
	r.set_meta("anim_pisca", [_halo(cabeca, Vector3(0.7, 1.1, 0.5), 0.28, Color(1.0, 0.25, 0.1), 1.5)])
	r.set_meta("cabeca", cabeca)
	r.set_meta("virar", false)
	r.set_meta("centro", Vector3(0, 2.6, 0))
	return r


static func _mats_soldadinho() -> Dictionary:
	if not _mats.has("soldadinho"):
		_mats["soldadinho"] = {
			"casco": _casco(Color(0.95, 0.62, 0.08), {"metal": 0.35, "rugos": 0.38, "desgaste": 1.0, "sujeira": 0.65,
					"paineis": 0.55, "escala_painel": 2.4, "cor_ventre": Color(0.75, 0.47, 0.06), "borda": 0.2,
					"cor_borda": Color(1.0, 0.8, 0.4)}),
			"escuro": _escuro(Color(0.08, 0.08, 0.09)),
			"metal": _metal(),
			"luz": Modelos.brilho(Color(0.3, 0.9, 1.0), 5.0),
			"luz_motor": Modelos.brilho(Color(1.0, 0.5, 0.15), 4.0),
		}
	return _mats["soldadinho"]


## Soldadinho: operário voador da Legião; a chama do maçarico pulsa.
## 3 chamadas: casco + halos dos propulsores + chama do maçarico.
static func soldadinho(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	_encaixar(r, hd, "soldadinho_corpo", _mats_soldadinho())
	var laranja := Color(1.0, 0.5, 0.15)
	_aditivo(r, [_esf(Vector3(1.0, -0.2, 0.86), 0.26, laranja, 1.2), _esf(Vector3(-1.0, -0.2, 0.86), 0.26, laranja, 1.2)])
	var chama := _aditivo(r, [_esf(Vector3.ZERO, 0.15, Color(0.6, 0.85, 1.0), 8.0),
			_esf(Vector3.ZERO, 0.9, Color(0.5, 0.8, 1.0), 1.4)], Vector3(0.65, -1.05, -1.35))
	r.set_meta("anim_pulso", chama)
	return r


static func _mats_cristal() -> Dictionary:
	if not _mats.has("cristal"):
		_mats["cristal"] = {
			"cristal": Modelos.vidro(Color(1.0, 0.3, 0.7), 0.5),
			"lasca": Modelos.vidro(Color(0.85, 0.35, 1.0), 0.6),
			"nucleo": Modelos.brilho(Color(1.0, 0.4, 0.8), 4.0),
			"escuro": _escuro(),
		}
	return _mats["cristal"]


## Cristal vivo: gira devagar; o cristal-mãe pulsa em volta do núcleo aceso.
## 4 chamadas: núcleo + cristal-mãe + lascas + halo.
static func cristal(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	var criados := _encaixar(r, hd, "cristal_corpo", _mats_cristal())
	_halo(r, Vector3.ZERO, 0.8, Color(1.0, 0.4, 0.8), 1.0)
	r.set_meta("anim_rotor", r)
	r.set_meta("anim_pulso", criados.get("cristal", r))
	r.set_meta("virar", false)
	return r


# -----------------------------------------------------------------------------
#  GUERRA INTERGALÁCTICA — TEG (aliados) x ARMADA SUPREMA (Galáxia X)
#  As naves grandes são modeladas em unidades maiores e ganham um nó "Escala"
#  (fragata x10 m, cruzador x25 m, estação x20 m); frente = -Z.
# -----------------------------------------------------------------------------
static func _mats_teg() -> Dictionary:
	if _mats.has("teg"):
		return _mats["teg"]
	var d := {
		"casco": _casco(Color(0.7, 0.72, 0.76), {"cor_ventre": Color(0.52, 0.54, 0.59), "metal": 0.3, "rugos": 0.36,
				"desgaste": 0.75, "sujeira": 0.55, "paineis": 0.55, "escala_painel": 2.0}),
		"escuro": _casco(Color(0.13, 0.14, 0.16), {"cor_ventre": Color(0.11, 0.12, 0.14), "cor_metal": Color(0.5, 0.52, 0.55),
				"metal": 0.55, "rugos": 0.42, "desgaste": 0.7, "sujeira": 0.4, "paineis": 0.3, "escala_painel": 2.6}),
		"acento": _casco(Color(0.08, 0.3, 0.85), {"cor_ventre": Color(0.06, 0.22, 0.65), "metal": 0.25, "rugos": 0.34,
				"desgaste": 0.9, "sujeira": 0.35, "paineis": 0.0}),
		"metal": _metal(Color(0.62, 0.64, 0.68)),
		"vidro": Modelos.vidro(Color(0.08, 0.2, 0.38), 0.5),
		"luz_motor": Modelos.brilho(Color(0.35, 0.7, 1.0), 5.0),
		"luz_branca": Modelos.brilho(Color(1.0, 0.95, 0.85), 3.0),
		"luz_janela": Modelos.brilho(Color(1.0, 0.82, 0.5), 2.2),
		"luz_verde": Modelos.brilho(Color(0.1, 1.0, 0.3), 5.0),
		"luz_vermelha": Modelos.brilho(Color(1.0, 0.15, 0.1), 5.0),
		"luz_nav_d": Modelos.brilho(VERDE_NAV, 5.0),
		"luz_nav_e": Modelos.brilho(VERMELHO_NAV, 5.0),
		"celula": _casco(Color(0.04, 0.07, 0.16), {"cor_metal": Color(0.3, 0.4, 0.7), "metal": 0.7, "rugos": 0.18,
				"desgaste": 0.0, "sujeira": 0.2, "paineis": 0.9, "escala_painel": 6.0, "cor_borda": Color(0.3, 0.5, 1.0),
				"borda": 0.2}),
		"fogo": Modelos.brilho(Color(1.0, 0.45, 0.1), 6.0),
	}
	_mats["teg"] = d
	return d


## Materiais das peças grandes: painéis e rebites na escala certa (a malha
## está em unidades de 10/20 m, e o shader usa coordenadas do objeto).
static func _mats_teg_grande(escala_painel: float) -> Dictionary:
	var chave := "teg_g%.1f" % escala_painel
	if _mats.has(chave):
		return _mats[chave]
	var d: Dictionary = _mats_teg().duplicate()
	d["casco"] = _casco(Color(0.7, 0.72, 0.76), {"cor_ventre": Color(0.52, 0.54, 0.59), "metal": 0.3, "rugos": 0.38,
			"desgaste": 0.6, "sujeira": 0.6, "paineis": 0.65, "escala_painel": escala_painel})
	d["escuro"] = _casco(Color(0.13, 0.14, 0.16), {"cor_metal": Color(0.5, 0.52, 0.55), "metal": 0.55, "rugos": 0.42,
			"desgaste": 0.5, "sujeira": 0.4, "paineis": 0.35, "escala_painel": escala_painel * 1.3})
	d["acento"] = _casco(Color(0.08, 0.3, 0.85), {"metal": 0.25, "rugos": 0.34, "desgaste": 0.6, "paineis": 0.2,
			"escala_painel": escala_painel})
	_mats[chave] = d
	return d


## Caça de escolta da TEG (ala do jogador): mesma família da X-1.
## 4 chamadas: casco + vidro + halos de navegação + chama.
static func teg_caca(hd: Dictionary) -> Node3D:
	if not _tem(hd, "teg_caca_corpo"):
		return null
	var r := Node3D.new()
	r.name = "CacaTEG"
	_encaixar(r, hd, "teg_caca_corpo", _mats_teg())
	_aditivo(r, [_esf(Vector3(2.3, -0.16, 1.3), 0.08, VERDE_NAV, 1.6), _esf(Vector3(-2.3, -0.16, 1.3), 0.08, VERMELHO_NAV, 1.6)])
	r.set_meta("chamas", _chamas(r, [[Vector3(0, 0, 2.72), 0.28, 1.6]], Color(0.25, 0.6, 1.0, 0.7), Color(0.7, 0.92, 1.0, 0.9)))
	return r


## Fragata da TEG (~160 m). Meta "anim_pisca" = luzes brancas de posição.
static func teg_fragata(hd: Dictionary) -> Node3D:
	if not _tem(hd, "teg_fragata_casco"):
		return null
	var r := Node3D.new()
	r.name = "FragataTEG"
	var e := _pivo(r, "Escala")
	e.scale = Vector3.ONE * 10.0
	var criados := _encaixar(e, hd, "teg_fragata_casco", _mats_teg_grande(3.2))
	var bocais: Array = []
	for p in [Vector2(0.95, 0.55), Vector2(-0.95, 0.55), Vector2(0.95, -0.55), Vector2(-0.95, -0.55)]:
		bocais.append([Vector3(p.x, p.y, 7.66), 0.41, 2.2])
	r.set_meta("chamas", _chamas(e, bocais, Color(0.25, 0.6, 1.0, 0.7), Color(0.7, 0.92, 1.0, 0.9)))
	_aditivo(e, [_esf(Vector3(3.32, 0, 5.4), 0.16, VERDE_NAV, 1.4), _esf(Vector3(-3.32, 0, 5.4), 0.16, VERMELHO_NAV, 1.4)])
	var pisca: Array = []
	if criados.has("luz_branca"):
		pisca.append(criados["luz_branca"])
	r.set_meta("anim_pisca", pisca)
	r.set_meta("escala", 10.0)
	return r


static func _mats_armada(escala_painel: float = 2.4) -> Dictionary:
	var chave := "armada%.1f" % escala_painel
	if _mats.has(chave):
		return _mats[chave]
	var violeta := Color(0.65, 0.25, 1.0)
	var d := {
		# obsidiana: quase preta, lisa e espelhada, veios violeta nas juntas
		"casco": _casco(Color(0.07, 0.06, 0.09), {"cor_ventre": Color(0.05, 0.045, 0.065), "cor_metal": Color(0.4, 0.33, 0.52),
				"metal": 0.8, "rugos": 0.2, "desgaste": 0.25, "sujeira": 0.12, "paineis": 0.4,
				"escala_painel": escala_painel, "variacao": 0.03, "cor_emissao": violeta, "emissao": 0.35, "pulso": 1.2,
				"cor_borda": Color(0.75, 0.45, 1.0), "borda": 0.12}),
		"ouro": Modelos.shader_mat("metal_nobre", {"cor": Color(1.0, 0.74, 0.3), "emissao": 0.35, "patina_qtd": 0.0,
				"rugos": 0.2}),
		"luz": Modelos.brilho(Color(0.72, 0.3, 1.0), 3.2),
		"luz_motor": Modelos.brilho(Color(0.85, 0.5, 1.0), 5.0),
	}
	_mats[chave] = d
	return d


## Caça da Armada Suprema: lâminas de obsidiana com filetes de ouro.
## 3 chamadas: casco + halo da gema + chama.
static func armada_caca(hd: Dictionary) -> Node3D:
	if not _tem(hd, "armada_caca_corpo"):
		return null
	var r := Node3D.new()
	r.name = "CacaArmada"
	_encaixar(r, hd, "armada_caca_corpo", _mats_armada())
	_halo(r, Vector3(0, 0.2, 0.95), 0.22, Color(0.7, 0.3, 1.0), 0.5)
	r.set_meta("chamas", _chamas(r, [[Vector3(0, 0, 2.5), 0.24, 1.6]], Color(0.55, 0.25, 1.0, 0.7), Color(0.95, 0.75, 1.0, 0.9)))
	return r


## Cruzador da Armada Suprema (~560 m): canhões de feixe e gema-núcleo.
static func armada_cruzador(hd: Dictionary) -> Node3D:
	if not _tem(hd, "armada_cruzador_casco"):
		return null
	var r := Node3D.new()
	r.name = "CruzadorArmada"
	var e := _pivo(r, "Escala")
	e.scale = Vector3.ONE * 25.0
	_encaixar(e, hd, "armada_cruzador_casco", _mats_armada(4.0))
	var nucleo := _halo(e, Vector3(0, 0.85, 2.0), 1.5, Color(0.7, 0.3, 1.0), 0.7)
	var canhoes: Array = []
	for s in [-1.0, 1.0]:
		canhoes.append(_halo(e, Vector3(1.38 * s, 0, -11.0), 0.45, Color(0.75, 0.35, 1.0), 1.2))
	var bocais: Array = []
	for b in [[Vector3(1.25, 0, 8.82), 0.36], [Vector3(-1.25, 0, 8.82), 0.36], [Vector3(0, 0, 9.32), 0.5]]:
		bocais.append([b[0], b[1], 2.6])
	r.set_meta("chamas", _chamas(e, bocais, Color(0.55, 0.25, 1.0, 0.7), Color(0.95, 0.75, 1.0, 0.9)))
	r.set_meta("nucleo", nucleo)
	r.set_meta("canhoes", canhoes)
	r.set_meta("anim_pulso", nucleo)
	r.set_meta("escala", 25.0)
	return r


## Estação Aurora (base orbital da TEG, ~360 m): núcleo, anel octogonal de
## 8 módulos, 4 raios e 4 asas solares. O anel e os raios ficam no pivô
## "Giro" (meta "giro"; gire devagar em Y, ~0,03 rad/s). Danificada: três
## módulos com rombos, fogo e destroços, uma asa solar arrancada; os halos
## de fogo ficam na meta "fogos" (um nó por módulo, para tremular).
## Peças fixas fundidas: núcleo + asas numa malha, o anel noutra (e os
## módulos quebrados numa terceira).
static func estacao_aurora(hd: Dictionary, danificada: bool) -> Node3D:
	if not _tem(hd, "estacao_nucleo"):
		return null
	var r := Node3D.new()
	r.name = "EstacaoAuroraDanificada" if danificada else "EstacaoAurora"
	var e := _pivo(r, "Escala")
	e.scale = Vector3.ONE * 20.0
	var m := _mats_teg_grande(3.0)
	var md := m.duplicate()
	md["luz_janela"] = Modelos.brilho(Color(1.0, 0.6, 0.3), 1.2)
	var sufixo := "_dan" if danificada else ""
	# núcleo + 4 asas solares
	var fixos: Array = [["estacao_nucleo", Transform3D.IDENTITY]]
	var asas := [[3.2, 0.0], [3.2, 180.0], [-3.2, 90.0], [-3.2, 270.0]]
	for i in asas.size():
		var peca := "estacao_painel_dan" if danificada and i == 1 else "estacao_painel"
		fixos.append([peca, Transform3D(Basis(Vector3.UP, deg_to_rad(asas[i][1])), Vector3(0, asas[i][0], 0))])
	_fundir(e, "Nucleo", hd, fixos, m, "estacao_fixo" + sufixo)
	# anel giratório: 8 módulos + 4 raios
	var giro := _pivo(e, "Giro")
	var quebrados := [1, 2, 5] if danificada else []
	var inteiros: Array = []
	var rombos: Array = []
	var fogos: Array = []
	for i in 8:
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(45.0 * i)), Vector3.ZERO)
		if i in quebrados:
			rombos.append(["estacao_anel_dan", xf])
			var f: Array = []
			for p in [Vector3(8.45, 0.05, 0.7), Vector3(8.1, 0.3, -1.5), Vector3(8.45, -0.1, -2.4)]:
				f.append(_esf(p, 0.32, Color(1.0, 0.42, 0.08), 1.3))
			fogos.append(_aditivo(giro, f, Vector3.ZERO, Vector3(0, 45.0 * i, 0)))
		else:
			inteiros.append(["estacao_anel", xf])
	for i in 4:
		inteiros.append(["estacao_raio", Transform3D(Basis(Vector3.UP, deg_to_rad(90.0 * i)), Vector3.ZERO)])
	_fundir(giro, "Anel", hd, inteiros, m, "estacao_anel" + sufixo)
	if not rombos.is_empty():
		_fundir(giro, "Rombos", hd, rombos, md, "estacao_rombos")
	var farol := _aditivo(e, [_esf(Vector3(0, 8.68, 0), 0.16, Color(1.0, 0.15, 0.1), 1.2),
			_esf(Vector3(0, -8.38, 0), 0.16, Color(1.0, 0.15, 0.1), 1.2)])
	r.set_meta("anim_pisca", [farol])
	r.set_meta("giro", giro)
	r.set_meta("giro_vel", 0.03)
	r.set_meta("fogos", fogos)
	r.set_meta("escala", 20.0)
	return r


# -----------------------------------------------------------------------------
#  CHEFES
# -----------------------------------------------------------------------------
static func chefe(tipo: String) -> Node3D:
	if tipo != "soldador":
		return null
	var hd := Modelos.malhas_glb(GLB)
	if not _tem(hd, "soldador_tronco"):
		return null
	return soldador(hd)


static func _mats_soldador() -> Dictionary:
	if _mats.has("soldador"):
		return _mats["soldador"]
	var d := {
		"casco": _casco(Color(0.33, 0.32, 0.31), {"cor_ventre": Color(0.24, 0.23, 0.22), "cor_metal": Color(0.75, 0.74, 0.72),
				"metal": 0.85, "rugos": 0.36, "desgaste": 1.0, "sujeira": 0.75, "paineis": 0.55, "escala_painel": 0.9,
				"cor_emissao": Color(1.0, 0.45, 0.1), "emissao": 0.18, "pulso": 1.5}),
		"escuro": _casco(Color(0.075, 0.075, 0.08), {"cor_metal": Color(0.5, 0.5, 0.5), "metal": 0.75, "rugos": 0.45,
				"desgaste": 0.8, "sujeira": 0.5, "paineis": 0.3, "escala_painel": 1.2}),
		"amarelo": _casco(Color(0.95, 0.6, 0.06), {"cor_ventre": Color(0.8, 0.5, 0.05), "metal": 0.35, "rugos": 0.42,
				"desgaste": 1.3, "sujeira": 0.75, "paineis": 0.0}),
		"metal": _metal(Color(0.6, 0.6, 0.62)),
		"ouro": Modelos.shader_mat("metal_nobre", {"cor": Color(1.0, 0.75, 0.25), "emissao": 0.2, "patina_qtd": 0.3}),
		"brasa": Modelos.brilho(Color(1.0, 0.4, 0.06), 5.0),
		"luz": Modelos.brilho(Color(1.0, 0.12, 0.05), 6.0),
		"luz_azul": Modelos.brilho(Color(0.55, 0.85, 1.0), 8.0),
		"luz_joia": Modelos.brilho(Color(1.0, 0.1, 0.1), 5.0),
	}
	_mats["soldador"] = d
	return d


## O GRANDE SOLDADOR — mesmos pivôs e metas de Modelos.chefe_soldador():
## "fracos" (2 chaminés-reator + 2 maçaricos), "nucleo" (visor), "escudo",
## "anim_bracos" ([ombro, lado]); frente = -Z (o Chefe gira 180°).
## Tronco, cabeça, ombreiras e propulsores numa malha só; cada parte que
## mexe ou explode à parte tem a sua (16 chamadas no total).
static func soldador(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	r.name = "GrandeSoldador"
	var m := _mats_soldador()
	_encaixar(r, hd, "soldador_tronco", m)
	# propulsores: as duas chamas para baixo numa malha
	var ch: Array = []
	var cor_ch := Color(1.0, 0.5, 0.15, 0.7)
	var cor_nu := Color(1.0, 0.85, 0.5, 0.9)
	for s in [-1.0, 1.0]:
		var xf := Transform3D(Basis.from_euler(Vector3(PI, 0, 0)) * Basis.from_scale(Vector3(1.3, 3.0, 1.3)), Vector3(3.5 * s, -12.1, 0.5))
		ch.append(["chama", xf, cor_ch, 1.8])
		ch.append(["chama", xf * _xf_nucleo(), cor_nu, 2.4])
	_aditivo(r, ch)
	var cabeca := _pivo(r, "Cabeca", Vector3(0, 9.4, 0))
	var visor := _pivo(cabeca, "Visor", Vector3(0, 0.4, -3.1))
	_encaixar(visor, hd, "soldador_visor", m)
	var escudo := Modelos._escudo(visor, Vector3(0, 0, 0.6), 3.3, Color(1.0, 0.55, 0.15))
	var fracos: Array = []
	var bracos: Array = []
	for lado in [-1.0, 1.0]:
		var suf := "d" if lado > 0.0 else "e"
		var chamine := _pivo(r, "Chamine_" + suf, Vector3(8.8 * lado, 7.6, 1.2))
		_encaixar(chamine, hd, "soldador_chamine_" + suf, m)
		_halo(chamine, Vector3(0, 2.15, 0), 0.75, Color(1.0, 0.45, 0.1), 0.6)
		fracos.append({"no": chamine, "raio": 2.0, "hp": 34.0})
		var ombro := _pivo(r, "Ombro_" + suf, Vector3(9.2 * lado, 1.5, -0.5))
		_encaixar(ombro, hd, "soldador_ombro_" + suf, m)
		var cotovelo := _pivo(ombro, "Cotovelo_" + suf, Vector3(1.4 * lado, -6.6, -2.4))
		_encaixar(cotovelo, hd, "soldador_cotovelo_" + suf, m)
		var macarico := _pivo(cotovelo, "Macarico_" + suf, Vector3(0, -1.2, -7.4))
		_encaixar(macarico, hd, "soldador_macarico_" + suf, m)
		# chama do maçarico (azul-branca, para a frente) + ponto quente, numa malha
		var xf_ch := Transform3D(Basis.from_euler(Vector3(-PI / 2.0, 0, 0)) * Basis.from_scale(Vector3(0.45, 2.2, 0.45)), Vector3(0, 0, -2.9))
		_aditivo(macarico, [["chama", xf_ch, Color(0.5, 0.8, 1.0, 0.8), 2.2], _esf(Vector3(0, 0, -2.0), 0.45, Color(0.7, 0.9, 1.0), 2.0)])
		fracos.append({"no": macarico, "raio": 1.9, "hp": 30.0})
		bracos.append([ombro, lado])
	r.set_meta("anim_bracos", bracos)
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": visor, "raio": 2.5, "hp": 110.0})
	r.set_meta("escudo", escudo)
	return r


# -----------------------------------------------------------------------------
#  CABINE DA X-1 (interior em primeira pessoa)
# -----------------------------------------------------------------------------
const TELAS := {
	"tela_esq": [Vector3(-0.4, -0.34, -0.7), Vector3(-30, 10, 0)],
	"tela_dir": [Vector3(0.4, -0.34, -0.7), Vector3(-30, -10, 0)],
	"tela_cen": [Vector3(0.0, -0.33, -0.74), Vector3(-30, 0, 0)],
}


static func _mats_cabine() -> Dictionary:
	if _mats.has("cabine"):
		return _mats["cabine"]
	var tela := StandardMaterial3D.new()
	tela.albedo_color = Color(0.012, 0.02, 0.03)
	tela.roughness = 0.08
	tela.metallic = 0.2
	tela.emission_enabled = true
	tela.emission = Color(0.05, 0.15, 0.25)
	tela.emission_energy_multiplier = 0.25
	var d := {
		"estrutura": _casco(Color(0.5, 0.52, 0.55), {"cor_metal": Color(0.8, 0.8, 0.82), "metal": 0.7, "rugos": 0.35,
				"desgaste": 0.6, "sujeira": 0.5, "paineis": 0.0}),
		"painel": _casco(Color(0.085, 0.09, 0.1), {"cor_metal": Color(0.45, 0.46, 0.48), "metal": 0.3, "rugos": 0.62,
				"desgaste": 0.5, "sujeira": 0.45, "paineis": 0.0}),
		"acento": _casco(Color(1.0, 0.4, 0.07), {"metal": 0.15, "rugos": 0.45, "desgaste": 0.6, "paineis": 0.0}),
		"metal": _metal(Color(0.68, 0.7, 0.73)),
		"tela": tela,
		"borracha": _casco(Color(0.035, 0.035, 0.04), {"metal": 0.0, "rugos": 0.9, "desgaste": 0.2, "sujeira": 0.3,
				"paineis": 0.0}),
		"cinto": _casco(Color(0.75, 0.28, 0.05), {"metal": 0.0, "rugos": 0.85, "desgaste": 0.3, "sujeira": 0.5,
				"paineis": 0.0}),
		"luz_verde": Modelos.brilho(Color(0.2, 1.0, 0.4), 3.0),
		"luz_ambar": Modelos.brilho(Color(1.0, 0.65, 0.1), 3.0),
		"luz_vermelha": Modelos.brilho(Color(1.0, 0.15, 0.1), 3.0),
		"luz_azul": Modelos.brilho(Color(0.25, 0.7, 1.0), 3.0),
	}
	_mats["cabine"] = d
	return d


## Interior da cabine (origem nos olhos do piloto, frente = -Z). Metas:
## "manche" (gira com a entrada) e "tela_esq", "tela_dir", "tela_cen"
## (pivôs no plano das telas, +Z para o piloto: a Cabine põe barras e textos
## como filhos). Devolve null se o .glb não tiver as peças.
## 2 chamadas: cabine inteira + manche.
static func cabine_interior() -> Node3D:
	var hd := Modelos.malhas_glb(GLB)
	if not _tem(hd, "cabine_cockpit"):
		return null
	var r := Node3D.new()
	r.name = "CabineInterior"
	var m := _mats_cabine()
	_encaixar(r, hd, "cabine_cockpit", m)
	var manche := _pivo(r, "Manche", Vector3(0, -0.62, -0.38))
	_encaixar(manche, hd, "cabine_manche", m)
	r.set_meta("manche", manche)
	for nome in TELAS:
		var t := _pivo(r, String(nome).capitalize().replace(" ", ""), TELAS[nome][0])
		t.rotation_degrees = TELAS[nome][1]
		r.set_meta(nome, t)
	return r


# -----------------------------------------------------------------------------
#  MODO ARCADE — alvos e portais de velocidade
# -----------------------------------------------------------------------------
static func _mats_alvo(ouro: bool, cor_mira: Color) -> Dictionary:
	var chave := "alvo%s%s" % [ouro, cor_mira.to_html()]
	if _mats.has(chave):
		return _mats[chave]
	var d := {
		"casco": _casco(Color(0.92, 0.93, 0.95), {"cor_ventre": Color(0.75, 0.76, 0.8), "metal": 0.2, "rugos": 0.34,
				"desgaste": 0.6, "sujeira": 0.35, "paineis": 0.45, "escala_painel": 2.4}),
		"acento": _casco(Color(1.0, 0.42, 0.05), {"metal": 0.15, "rugos": 0.36, "desgaste": 0.7, "paineis": 0.0,
				"cor_emissao": Color(1.0, 0.4, 0.05), "emissao_base": 0.25}),
		"escuro": _escuro(Color(0.06, 0.06, 0.07)),
		"metal": _metal(),
		"luz_motor": Modelos.brilho(Color(1.0, 0.55, 0.15), 4.0),
		"anel_1": Modelos.brilho(cor_mira, 1.8),
		"anel_2": Modelos.brilho(Color(1.0, 0.97, 0.92), 1.3),
		"anel_3": Modelos.brilho(cor_mira, 2.6),
	}
	if ouro:
		var o := Modelos.shader_mat("metal_nobre", {"cor": Color(1.0, 0.78, 0.32), "rugos": 0.1, "patina_qtd": 0.0,
				"emissao": 0.25})
		d["casco"] = o
		d["acento"] = Modelos.shader_mat("metal_nobre", {"cor": Color(1.0, 0.62, 0.2), "rugos": 0.16, "patina_qtd": 0.0,
				"emissao": 0.3})
		d["metal"] = o
	var placa := _casco(Color(0.3, 0.31, 0.33), {"cor_metal": Color(0.7, 0.7, 0.72), "metal": 0.75, "rugos": 0.4,
			"desgaste": 1.0, "sujeira": 0.6, "paineis": 0.0})
	for i in 6:
		d["placa_%d" % (i + 1)] = placa
	_mats[chave] = d
	return d


static func _alvo_montar(hd: Dictionary, prefixo: String, m: Dictionary) -> Node3D:
	var r := Node3D.new()
	_encaixar(r, hd, prefixo + "_corpo", m)
	var emissor := _pivo(r, "Emissor")
	var aneis := _encaixar(emissor, hd, prefixo + "_emissor", m)
	r.set_meta("nucleo", emissor)
	r.set_meta("aneis", [aneis.get("anel_1"), aneis.get("anel_2"), aneis.get("anel_3")])
	return r


## Alvo do arcade (~3 m): núcleo hexagonal com mira de 3 anéis acesos
## (meta "nucleo" = pivô do emissor; "aneis" = as 3 malhas, para piscar).
## ouro = alvo raro de bônus de tempo (dourado polido, mira ciano).
## 4 chamadas: corpo + 3 anéis.
static func alvo(hd: Dictionary, ouro: bool) -> Node3D:
	if not _tem(hd, "alvo_corpo"):
		return null
	var cor := Color(0.2, 0.9, 1.0) if ouro else Color(1.0, 0.5, 0.12)
	var r := _alvo_montar(hd, "alvo", _mats_alvo(ouro, cor))
	r.name = "AlvoOuro" if ouro else "Alvo"
	return r


## Alvo blindado (~4 m, 3 acertos): seis placas aparafusadas (meta "placas",
## Array de MeshInstance3D para arrancar uma a uma) e mira vermelha menor.
static func alvo_blindado(hd: Dictionary) -> Node3D:
	if not _tem(hd, "alvo_blindado_corpo"):
		return null
	var m := _mats_alvo(false, Color(1.0, 0.12, 0.08))
	var r := _alvo_montar(hd, "alvo_blindado", m)
	r.name = "AlvoBlindado"
	var criadas := _encaixar(r, hd, "alvo_blindado_placas", m)
	var placas: Array = []
	for i in 6:
		var c := "placa_%d" % (i + 1)
		if criadas.has(c):
			(criadas[c] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			placas.append(criadas[c])
	r.set_meta("placas", placas)
	return r


## Portal octogonal de 8 blocos blindados (abertura ~9 m x escala), com
## faixas de luz nas faces internas (slot "luz": meta "luz_material" é um
## material só deste portal, para recolorir; meta "luzes" = as malhas) e
## propulsores de manobra em 4 blocos. A nave passa ao longo de Z.
## 2 chamadas: blocos + faixas de luz.
static func portal(hd: Dictionary, escala: float) -> Node3D:
	if not _tem(hd, "portal_segmento"):
		return null
	var r := Node3D.new()
	r.name = "Portal"
	var e := _pivo(r, "Escala")
	e.scale = Vector3.ONE * escala
	var m: Dictionary = _mats_teg().duplicate()
	var luz := StandardMaterial3D.new()
	luz.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	luz.albedo_color = Color(0.3 * 4.0, 0.8 * 4.0, 1.0 * 4.0)
	m["luz"] = luz
	m["luz_motor"] = Modelos.brilho(Color(1.0, 0.55, 0.15), 4.0)
	var pecas: Array = []
	for i in 8:
		var xf := Transform3D(Basis(Vector3.BACK, deg_to_rad(45.0 * i)), Vector3.ZERO)
		pecas.append(["portal_segmento", xf])
		if i % 2 == 1:
			pecas.append(["portal_propulsor", xf])
	_fundir(e, "Blocos", hd, pecas, m, "portal_blocos")
	var luzes := _fundir(e, "Luzes", hd, pecas, m, "portal_luzes", "luz")
	r.set_meta("luz_material", luz)
	r.set_meta("luzes", [luzes] if luzes != null else [])
	return r

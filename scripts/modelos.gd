class_name Modelos
## =============================================================================
##  Modelos 3D procedurais (nave, inimigos, chefes, rochas, plantas, itens).
##  Convenção: a "frente" de todo modelo aponta para -Z (padrão do Godot).
##  Metadados usados pela animação genérica (Inimigo/Chefe):
##    "anim_cauda": Node3D   "anim_asas": Array   "anim_rotor": Node3D
##    "anim_pisca": Array    "anim_pulso": Node3D "cabeca": Node3D
##    "chamas": Array        "virar": bool (false = não gira para o jogador)
## =============================================================================

static var _mats: Dictionary = {}
static var _malhas: Dictionary = {}


# -----------------------------------------------------------------------------
#  Materiais
# -----------------------------------------------------------------------------
static func mat(cor: Color, metal: float = 0.3, rugos: float = 0.5, emissao: Color = Color.BLACK, energia: float = 1.0) -> StandardMaterial3D:
	var chave := "m%s|%.2f|%.2f|%s|%.2f" % [cor.to_html(), metal, rugos, emissao.to_html(), energia]
	if _mats.has(chave):
		return _mats[chave]
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.metallic = metal
	m.roughness = rugos
	m.metallic_specular = 0.6
	if emissao != Color.BLACK:
		m.emission_enabled = true
		m.emission = emissao
		m.emission_energy_multiplier = energia
	_mats[chave] = m
	return m


## Material que brilha (sem sombreamento). energia > 1 ativa o bloom.
static func brilho(cor: Color, energia: float = 3.0, aditivo: bool = false) -> StandardMaterial3D:
	var chave := "b%s|%.2f|%s" % [cor.to_html(), energia, aditivo]
	if _mats.has(chave):
		return _mats[chave]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(cor.r * energia, cor.g * energia, cor.b * energia, cor.a)
	if aditivo:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.disable_receive_shadows = true
	_mats[chave] = m
	return m


## Casca facetada (icosaedro subdividido, faces planas) para campos de energia:
## cada vértice leva a coordenada baricêntrica da face em COLOR, para o shader
## "escudo_facetado" acender só as arestas. Raio 1; escale para o formato.
static func casca_facetada(subdiv: int = 2) -> ArrayMesh:
	var chave := "casca_facetada_%d" % subdiv
	if _mats.has(chave):
		return _mats[chave]
	var t := (1.0 + sqrt(5.0)) / 2.0
	var vs: Array[Vector3] = []
	for p in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
			Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
			Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		vs.append((p as Vector3).normalized())
	var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
		[11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var tris: Array = []
	for f in faces:
		tris.append([vs[f[0]], vs[f[1]], vs[f[2]]])
	for _i in subdiv:
		var novos: Array = []
		for tr in tris:
			var a: Vector3 = tr[0]
			var b: Vector3 = tr[1]
			var c: Vector3 = tr[2]
			var ab := ((a + b) * 0.5).normalized()
			var bc := ((b + c) * 0.5).normalized()
			var ca := ((c + a) * 0.5).normalized()
			novos.append_array([[a, ab, ca], [b, bc, ab], [c, ca, bc], [ab, bc, ca]])
		tris = novos
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var baris := [Color(1, 0, 0), Color(0, 1, 0), Color(0, 0, 1)]
	for tr in tris:
		var n := ((tr[1] as Vector3) - (tr[0] as Vector3)).cross((tr[2] as Vector3) - (tr[0] as Vector3)).normalized()
		if n.dot(tr[0]) < 0.0:
			n = -n
		# ordem dos vértices virada para fora (frente das faces)
		for k in [0, 2, 1]:
			st.set_normal(n)
			st.set_color(baris[k])
			st.add_vertex(tr[k])
	var m := st.commit()
	_mats[chave] = m
	return m


## Emblema da TEG numa placa quadrada (de frente para +Z), lado = tamanho em
## metros. emissao > 0 deixa a placa retroiluminada (painéis da cabine).
static func emblema_teg(tamanho: float = 1.0, emissao: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(tamanho, tamanho)
	mi.mesh = q
	mi.material_override = Shaders.material("emblema_teg", {"emissao": emissao})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "EmblemaTEG"
	return mi


static func vidro(cor: Color, alfa: float = 0.35) -> StandardMaterial3D:
	var chave := "v%s|%.2f" % [cor.to_html(), alfa]
	if _mats.has(chave):
		return _mats[chave]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(cor.r, cor.g, cor.b, alfa)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.15
	m.metallic = 0.3
	m.emission_enabled = true
	m.emission = cor
	m.emission_energy_multiplier = 0.4
	_mats[chave] = m
	return m


static func shader_mat(nome: String, params: Dictionary) -> ShaderMaterial:
	var chave := "s" + nome + str(params)
	if _mats.has(chave):
		return _mats[chave]
	var m := Shaders.material(nome, params)
	_mats[chave] = m
	return m


# -----------------------------------------------------------------------------
#  Malhas primitivas unitárias (em cache)
# -----------------------------------------------------------------------------
static func esfera(seg: int = 24) -> SphereMesh:
	var k := "esf%d" % seg
	if not _malhas.has(k):
		var m := SphereMesh.new()
		m.radius = 0.5
		m.height = 1.0
		m.radial_segments = seg
		m.rings = maxi(seg / 2, 2)
		_malhas[k] = m
	return _malhas[k]


static func cubo() -> BoxMesh:
	if not _malhas.has("cubo"):
		var m := BoxMesh.new()
		m.size = Vector3.ONE
		_malhas["cubo"] = m
	return _malhas["cubo"]


static func cilindro(topo: float = 0.5, seg: int = 16) -> CylinderMesh:
	var k := "cil%.2f|%d" % [topo, seg]
	if not _malhas.has(k):
		var m := CylinderMesh.new()
		m.top_radius = topo
		m.bottom_radius = 0.5
		m.height = 1.0
		m.radial_segments = seg
		m.rings = 1
		_malhas[k] = m
	return _malhas[k]


static func cone(seg: int = 16) -> CylinderMesh:
	return cilindro(0.0, seg)


static func toro(espessura: float = 0.12, seg: int = 48) -> TorusMesh:
	var k := "toro%.2f|%d" % [espessura, seg]
	if not _malhas.has(k):
		var m := TorusMesh.new()
		m.inner_radius = 0.5 - espessura
		m.outer_radius = 0.5
		m.rings = seg
		m.ring_segments = 12
		_malhas[k] = m
	return _malhas[k]


static func quad() -> QuadMesh:
	if not _malhas.has("quad"):
		var m := QuadMesh.new()
		m.size = Vector2.ONE
		_malhas["quad"] = m
	return _malhas["quad"]


# -----------------------------------------------------------------------------
#  Montagem
# -----------------------------------------------------------------------------
static func parte(pai: Node3D, malha: Mesh, material: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, escala: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malha
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = escala
	pai.add_child(mi)
	return mi


## Peça orientada: o eixo Y da malha aponta para "dir".
static func parte_dir(pai: Node3D, malha: Mesh, material: Material, pos: Vector3, dir: Vector3, escala: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malha
	mi.material_override = material
	mi.transform = Transform3D(basis_y(dir) * Basis.from_scale(escala), pos)
	pai.add_child(mi)
	return mi


static func basis_y(d: Vector3) -> Basis:
	var y := d.normalized()
	var ref := Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


static func pivo(pai: Node3D, pos: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	pai.add_child(n)
	return n


static func desligar_sombras(raiz: Node) -> void:
	for c in raiz.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		desligar_sombras(c)


# -----------------------------------------------------------------------------
#  Malhas procedurais
# -----------------------------------------------------------------------------
## Rocha/asteroide: esfera deformada por ruído, com faces chapadas.
static func malha_rocha(variante: int) -> ArrayMesh:
	var k := "rocha%d" % variante
	if _malhas.has(k):
		return _malhas[k]
	var base := SphereMesh.new()
	base.radius = 1.0
	base.height = 2.0
	base.radial_segments = 16
	base.rings = 10
	var arrays := base.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var ruido := FastNoiseLite.new()
	ruido.seed = 77 + variante * 13
	ruido.frequency = 0.8
	ruido.fractal_octaves = 3
	var achatar := Vector3(1.0, 0.7 + 0.1 * (variante % 4), 1.0 + 0.15 * (variante % 3))
	for i in verts.size():
		var v := verts[i]
		var d := 1.0 + ruido.get_noise_3dv(v * 1.3) * 0.45
		verts[i] = v * d * achatar
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0, indices.size(), 3):
		var a := verts[indices[t]]
		var b := verts[indices[t + 1]]
		var c := verts[indices[t + 2]]
		var n := (b - a).cross(c - a).normalized()
		if n.dot(a + b + c) < 0.0:
			n = -n
		st.set_normal(n)
		st.add_vertex(a)
		st.set_normal(n)
		st.add_vertex(b)
		st.set_normal(n)
		st.add_vertex(c)
	var m := st.commit()
	_malhas[k] = m
	return m


## Alga: duas fitas cruzadas de altura 1 (escalar pela instância).
static func malha_alga() -> ArrayMesh:
	if _malhas.has("alga"):
		return _malhas["alga"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 12
	for plano in 2:
		var eixo := Vector3.RIGHT if plano == 0 else Vector3.BACK
		var normal := Vector3.BACK if plano == 0 else Vector3.RIGHT
		for i in segs:
			var y0 := float(i) / segs
			var y1 := float(i + 1) / segs
			var w0 := 0.045 * (1.0 - y0 * 0.55) + 0.015 * sin(y0 * 31.0)
			var w1 := 0.045 * (1.0 - y1 * 0.55) + 0.015 * sin(y1 * 31.0)
			var p00 := -eixo * w0 + Vector3(0, y0, 0)
			var p10 := eixo * w0 + Vector3(0, y0, 0)
			var p01 := -eixo * w1 + Vector3(0, y1, 0)
			var p11 := eixo * w1 + Vector3(0, y1, 0)
			for v in [[p00, 0.0, y0], [p01, 0.0, y1], [p11, 1.0, y1], [p00, 0.0, y0], [p11, 1.0, y1], [p10, 1.0, y0]]:
				st.set_normal(normal)
				st.set_uv(Vector2(v[1], v[2]))
				st.add_vertex(v[0])
	var m := st.commit()
	_malhas["alga"] = m
	return m


# -----------------------------------------------------------------------------
#  NAVE DO JOGADOR
# -----------------------------------------------------------------------------
## id: "x1" ou "harpia" (perfis de Cabine.PERFIS); "" = a nave que o piloto
## escolheu no hangar (Cabine.id_nave()). Cinemáticas de antes do ataque à
## Aurora pedem "x1" de propósito.
static func nave_jogador(id: String = "") -> Node3D:
	if id == "":
		id = Cabine.id_nave()
	if id == "harpia":
		var h: Variant = do_modulo("criar", "nave_harpia")
		if h is Node3D:
			return h
	# X-1 esculpida em alta definição (naves.glb), com o modelo antigo de reserva
	var hd: Variant = do_modulo("criar", "nave")
	if hd is Node3D:
		return hd
	var r := Node3D.new()
	r.name = "Nave"
	var casco := mat(Color(0.86, 0.89, 0.93), 0.55, 0.3)
	var escuro := mat(Color(0.12, 0.13, 0.16), 0.7, 0.35)
	var laranja := mat(Color(1.0, 0.42, 0.08), 0.3, 0.4, Color(1.0, 0.3, 0.05), 0.5)
	var cabine := mat(Color(0.03, 0.12, 0.28), 0.9, 0.06, Color(0.1, 0.45, 0.9), 0.5)
	var motor := brilho(Color(0.4, 0.85, 1.0), 5.0)
	var chama := brilho(Color(0.35, 0.75, 1.0, 0.85), 3.0, true)
	# fuselagem e nariz
	parte(r, esfera(32), casco, Vector3.ZERO, Vector3.ZERO, Vector3(1.3, 0.85, 4.8))
	parte(r, cone(), casco, Vector3(0, -0.02, -2.6), Vector3(-90, 0, 0), Vector3(0.55, 1.6, 0.4))
	parte(r, cubo(), laranja, Vector3(0, 0.36, 0.6), Vector3.ZERO, Vector3(0.18, 0.12, 2.6))
	# cabine
	parte(r, esfera(24), cabine, Vector3(0, 0.32, -0.75), Vector3.ZERO, Vector3(0.62, 0.48, 1.6))
	# asas
	for lado in [-1.0, 1.0]:
		parte(r, cubo(), casco, Vector3(1.55 * lado, -0.1, 0.55), Vector3(0, -14 * lado, 6 * lado), Vector3(2.6, 0.12, 1.4))
		parte(r, cubo(), laranja, Vector3(1.95 * lado, -0.03, 0.78), Vector3(0, -14 * lado, 6 * lado), Vector3(1.1, 0.14, 0.32))
		parte(r, cilindro(0.5, 12), escuro, Vector3(2.75 * lado, -0.28, 0.35), Vector3(90, 0, 0), Vector3(0.2, 1.9, 0.2))
		parte(r, esfera(10), brilho(Color(0.4, 1.0, 0.7), 4.0), Vector3(2.75 * lado, -0.28, -0.62), Vector3.ZERO, Vector3.ONE * 0.16)
		parte(r, cubo(), casco, Vector3(0.45 * lado, 0.55, 1.7), Vector3(0, 0, -22 * lado), Vector3(0.1, 0.9, 1.0))
		parte(r, cilindro(0.5, 16), escuro, Vector3(0.62 * lado, -0.08, 2.0), Vector3(90, 0, 0), Vector3(0.62, 1.5, 0.62))
		parte(r, esfera(16), motor, Vector3(0.62 * lado, -0.08, 2.76), Vector3.ZERO, Vector3(0.5, 0.5, 0.16))
		var luz_cor := Color(1.0, 0.15, 0.1) if lado < 0 else Color(0.1, 1.0, 0.3)
		parte(r, esfera(8), brilho(luz_cor, 6.0), Vector3(2.85 * lado, -0.08, 0.95), Vector3.ZERO, Vector3.ONE * 0.12)
	var chamas: Array = []
	for lado in [-1.0, 1.0]:
		var c := parte(r, cone(16), chama, Vector3(0.62 * lado, -0.08, 3.55), Vector3(90, 0, 0), Vector3(0.42, 1.6, 0.42))
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chamas.append(c)
	r.set_meta("chamas", chamas)
	return r


# -----------------------------------------------------------------------------
#  INIMIGOS
# -----------------------------------------------------------------------------
## Módulos de modelos em alta resolução (malhas esculpidas em .glb).
## Cada um tem "static func criar(tipo) -> Node3D" (null = não conhece o tipo)
## e, opcionalmente, "chefe(tipo)", "prisao(tema)" e a constante CHEFES.
const MODULOS := [
	# Cristalis antes das naves: o tipo "cristal" usa o cristal facetado esculpido
	"res://scripts/modelos_cristalis.gd",
	"res://scripts/modelos_naves.gd", "res://scripts/modelos_criaturas.gd",
	# X-2 Harpia (nave do Ato II): casco e cabine
	"res://scripts/modelos_harpia.gd",
	"res://scripts/modelos_ignea.gd", "res://scripts/modelos_glacialis.gd",
	"res://scripts/modelos_arenaria.gd", "res://scripts/modelos_supremos.gd",
	# módulos das fases antigas refeitas (ignorados enquanto não existirem)
	"res://scripts/modelos_rotas.gd", "res://scripts/modelos_selva.gd", "res://scripts/modelos_ferrum.gd",
	"res://scripts/modelos_povos.gd",
]
static var _mods: Array = []
static var _mods_lidos := false


static func modulos() -> Array:
	if not _mods_lidos:
		_mods_lidos = true
		for c in MODULOS:
			if ResourceLoader.exists(c):
				var sc := load(c) as GDScript
				if sc:
					_mods.append(sc)
	return _mods


## Procura uma função estática nos módulos; devolve o primeiro resultado não nulo.
static func do_modulo(funcao: String, arg: String) -> Variant:
	for m in modulos():
		var sc := m as GDScript
		var tem := false
		for met in sc.get_script_method_list():
			if str(met["name"]) == funcao:
				tem = true
				break
		if not tem:
			continue
		var r: Variant = sc.call(funcao, arg)
		if r != null:
			return r
	return null


## Configuração de chefe vinda de um módulo (constante CHEFES).
static func config_chefe(tipo: String) -> Dictionary:
	for m in modulos():
		var mapa: Dictionary = (m as GDScript).get_script_constant_map()
		if mapa.has("CHEFES") and (mapa["CHEFES"] as Dictionary).has(tipo):
			return mapa["CHEFES"][tipo]
	return {}


static func criar(tipo: String) -> Node3D:
	var hd: Variant = do_modulo("criar", tipo)
	if hd is Node3D:
		return hd
	if tipo.begins_with("alvo"):
		return Arcade.modelo_alvo(tipo)
	match tipo:
		"peixe":
			return peixe()
		"agua_viva":
			return agua_viva()
		"mina":
			return mina(Color(0.12, 0.14, 0.16), Color(1.0, 0.15, 0.1))
		"tubarao":
			return tubarao()
		"torre_coral":
			return torre_coral()
		"vespa":
			return vespa()
		"libelula":
			return libelula()
		"besouro":
			return besouro()
		"planta":
			return planta()
		"esporo":
			return esporo()
		"caca":
			return caca()
		"drone":
			return drone()
		"mina_espacial":
			return mina(Color(0.25, 0.25, 0.3), Color(0.2, 0.6, 1.0))
		"cristal":
			return cristal()
		"robo":
			return robo()
		"sentinela":
			return sentinela()
		"torreta":
			return torreta()
		"soldadinho":
			return soldadinho()
	return peixe()


static func peixe() -> Node3D:
	var r := Node3D.new()
	var corpo := mat(Color(0.16, 0.42, 0.52), 0.85, 0.28)
	var barriga := mat(Color(0.72, 0.78, 0.8), 0.6, 0.35)
	var escuro := mat(Color(0.08, 0.1, 0.13), 0.7, 0.4)
	var olho := brilho(Color(1.0, 0.45, 0.1), 5.0)
	parte(r, esfera(24), corpo, Vector3.ZERO, Vector3.ZERO, Vector3(1.6, 1.9, 3.6))
	parte(r, esfera(20), barriga, Vector3(0, -0.38, -0.2), Vector3.ZERO, Vector3(1.3, 1.2, 3.0))
	parte(r, cubo(), escuro, Vector3(0, -0.5, -1.5), Vector3(20, 0, 0), Vector3(1.0, 0.25, 0.7))
	parte(r, cubo(), escuro, Vector3(0, 1.05, 0.2), Vector3(-20, 0, 0), Vector3(0.1, 0.9, 1.6))
	for lado in [-1.0, 1.0]:
		parte(r, esfera(12), olho, Vector3(0.62 * lado, 0.3, -1.15), Vector3.ZERO, Vector3.ONE * 0.38)
		parte(r, cubo(), corpo, Vector3(1.0 * lado, -0.35, -0.2), Vector3(0, -25 * lado, 25 * lado), Vector3(1.2, 0.08, 0.6))
		parte(r, cubo(), brilho(Color(0.2, 0.9, 1.0), 2.5), Vector3(0.78 * lado, 0.1, 0.4), Vector3.ZERO, Vector3(0.05, 0.12, 1.8))
	var cauda := pivo(r, Vector3(0, 0, 1.6))
	parte(cauda, cubo(), corpo, Vector3(0, 0.5, 0.75), Vector3(-35, 0, 0), Vector3(0.1, 1.5, 1.1))
	parte(cauda, cubo(), corpo, Vector3(0, -0.5, 0.75), Vector3(35, 0, 0), Vector3(0.1, 1.5, 1.1))
	r.set_meta("anim_cauda", cauda)
	return r


static func agua_viva() -> Node3D:
	var r := Node3D.new()
	var sino := shader_mat("bioluminescente", {"cor": Color(0.7, 0.3, 1.0), "cor_brilho": Color(0.4, 0.7, 1.0)})
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 0.5
	sm.is_hemisphere = true
	sm.radial_segments = 32
	sm.rings = 12
	parte(r, sm, sino, Vector3(0, 0, 0), Vector3.ZERO, Vector3(3.4, 3.0, 3.4))
	parte(r, esfera(16), brilho(Color(1.0, 0.4, 0.9), 3.5), Vector3(0, 0.35, 0), Vector3.ZERO, Vector3(1.1, 0.8, 1.1))
	var tent := pivo(r, Vector3.ZERO)
	var mt := brilho(Color(0.5, 0.6, 1.0, 0.8), 1.8, true)
	for i in 10:
		var a := TAU * i / 10.0
		var p := Vector3(cos(a) * 1.15, -2.3, sin(a) * 1.15)
		var c := parte(tent, cilindro(0.5, 6), mt, p, Vector3(randf_range(-12, 12), 0, randf_range(-12, 12)), Vector3(0.09, 4.6, 0.09))
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.set_meta("anim_pulso", r.get_child(0))
	r.set_meta("anim_tentaculos", tent)
	r.set_meta("virar", false)
	return r


static func mina(cor: Color, cor_luz: Color) -> Node3D:
	var r := Node3D.new()
	var m := mat(cor, 0.85, 0.35)
	parte(r, esfera(24), m, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 2.0)
	parte(r, toro(0.1), mat(cor.lightened(0.2), 0.9, 0.3), Vector3.ZERO, Vector3.ZERO, Vector3(2.3, 2.3, 2.3))
	var dirs: Array[Vector3] = [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				dirs.append(Vector3(sx, sy, sz).normalized())
	for d in dirs:
		parte_dir(r, cone(8), m, d * 1.15, d, Vector3(0.28, 0.75, 0.28))
		parte_dir(r, esfera(6), brilho(cor_luz, 3.0), d * 1.5, d, Vector3.ONE * 0.13)
	var luz := parte(r, esfera(10), brilho(cor_luz, 6.0), Vector3(0, 0, -1.0), Vector3.ZERO, Vector3.ONE * 0.45)
	r.set_meta("anim_pisca", [luz])
	r.set_meta("anim_rotor", r)
	r.set_meta("virar", false)
	return r


static func tubarao() -> Node3D:
	var r := Node3D.new()
	var corpo := mat(Color(0.32, 0.36, 0.42), 0.9, 0.3)
	var barriga := mat(Color(0.75, 0.75, 0.78), 0.5, 0.4)
	var vermelho := brilho(Color(1.0, 0.15, 0.08), 5.0)
	parte(r, esfera(28), corpo, Vector3.ZERO, Vector3.ZERO, Vector3(1.9, 2.0, 5.6))
	parte(r, esfera(20), barriga, Vector3(0, -0.45, -0.4), Vector3.ZERO, Vector3(1.5, 1.2, 4.6))
	parte(r, cubo(), corpo, Vector3(0, 1.3, 0.2), Vector3(-30, 0, 0), Vector3(0.14, 1.6, 1.3))
	parte(r, cubo(), vermelho, Vector3(0, -0.55, -2.35), Vector3(15, 0, 0), Vector3(1.0, 0.1, 0.12))
	for lado in [-1.0, 1.0]:
		parte(r, esfera(10), vermelho, Vector3(0.68 * lado, 0.3, -1.9), Vector3.ZERO, Vector3.ONE * 0.28)
		parte(r, cubo(), corpo, Vector3(1.3 * lado, -0.55, -0.3), Vector3(0, -30 * lado, 30 * lado), Vector3(1.9, 0.1, 0.8))
		for g in 3:
			parte(r, cubo(), mat(Color(0.05, 0.05, 0.06), 0.5, 0.6), Vector3(0.9 * lado, 0.0, -1.0 + g * 0.3), Vector3(0, 0, 0), Vector3(0.05, 0.6, 0.06))
	var cauda := pivo(r, Vector3(0, 0, 2.6))
	parte(cauda, cubo(), corpo, Vector3(0, 0.7, 0.9), Vector3(-40, 0, 0), Vector3(0.12, 2.0, 1.0))
	parte(cauda, cubo(), corpo, Vector3(0, -0.45, 0.7), Vector3(40, 0, 0), Vector3(0.12, 1.3, 0.8))
	parte(cauda, cilindro(0.3, 10), brilho(Color(1.0, 0.4, 0.1), 3.0), Vector3(0, 0, 0.2), Vector3(90, 0, 0), Vector3(0.4, 0.6, 0.4))
	r.set_meta("anim_cauda", cauda)
	return r


static func torre_coral() -> Node3D:
	var r := Node3D.new()
	var rocha := shader_mat("rocha", {"cor_a": Color(0.45, 0.38, 0.35), "cor_b": Color(0.2, 0.16, 0.18), "escala": 0.5})
	var coral := mat(Color(0.95, 0.35, 0.5), 0.1, 0.6, Color(1.0, 0.25, 0.5), 0.6)
	parte(r, malha_rocha(2), rocha, Vector3(0, -0.4, 0), Vector3.ZERO, Vector3(2.2, 1.4, 2.2))
	for i in 5:
		var a := TAU * i / 5.0
		parte(r, cilindro(0.3, 8), coral, Vector3(cos(a) * 1.6, 0.9, sin(a) * 1.6), Vector3(cos(a) * 25, 0, sin(a) * 25), Vector3(0.4, 2.0, 0.4))
		parte(r, esfera(8), brilho(Color(1.0, 0.5, 0.8), 3.0), Vector3(cos(a) * 1.8, 1.95, sin(a) * 1.8), Vector3.ZERO, Vector3.ONE * 0.35)
	var cabeca := pivo(r, Vector3(0, 1.4, 0))
	parte(cabeca, esfera(20), coral, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 2.0)
	parte(cabeca, cilindro(0.4, 12), mat(Color(0.2, 0.1, 0.15), 0.6, 0.4), Vector3(0, 0, -1.2), Vector3(90, 0, 0), Vector3(0.5, 1.6, 0.5))
	parte(cabeca, esfera(10), brilho(Color(1.0, 0.85, 0.3), 5.0), Vector3(0, 0, -2.0), Vector3.ZERO, Vector3.ONE * 0.4)
	r.set_meta("cabeca", cabeca)
	r.set_meta("virar", false)
	return r


static func vespa() -> Node3D:
	var r := Node3D.new()
	var amarelo := mat(Color(1.0, 0.72, 0.05), 0.4, 0.35)
	var preto := mat(Color(0.05, 0.04, 0.03), 0.5, 0.3)
	var asa := vidro(Color(0.7, 0.85, 1.0), 0.3)
	parte(r, esfera(16), preto, Vector3(0, 0, 0), Vector3.ZERO, Vector3(1.2, 1.1, 1.4))
	parte(r, esfera(16), preto, Vector3(0, 0.05, -1.0), Vector3.ZERO, Vector3.ONE * 0.95)
	for i in 3:
		parte(r, esfera(16), amarelo if i % 2 == 0 else preto, Vector3(0, -0.15 - i * 0.12, 1.0 + i * 0.55), Vector3.ZERO, Vector3(1.15 - i * 0.18, 1.0 - i * 0.15, 0.9))
	parte(r, cone(8), preto, Vector3(0, -0.5, 2.6), Vector3(100, 0, 0), Vector3(0.2, 0.8, 0.2))
	for lado in [-1.0, 1.0]:
		parte(r, esfera(10), brilho(Color(1.0, 0.2, 0.05), 4.0), Vector3(0.38 * lado, 0.2, -1.35), Vector3.ZERO, Vector3.ONE * 0.35)
	var asas: Array = []
	for lado in [-1.0, 1.0]:
		var p := pivo(r, Vector3(0.4 * lado, 0.5, -0.1))
		parte(p, cubo(), asa, Vector3(1.0 * lado, 0, 0.2), Vector3(0, -15 * lado, 0), Vector3(2.0, 0.03, 0.7))
		asas.append([p, lado])
	r.set_meta("anim_asas", asas)
	r.set_meta("velocidade_asas", 40.0)
	return r


static func libelula() -> Node3D:
	var r := Node3D.new()
	var corpo := mat(Color(0.1, 0.35, 0.45), 0.85, 0.25, Color(0.0, 0.3, 0.35), 0.3)
	var asa := vidro(Color(0.4, 1.0, 0.8), 0.28)
	parte(r, esfera(16), corpo, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.0, 1.4))
	parte(r, esfera(16), corpo, Vector3(0, 0.1, -1.0), Vector3.ZERO, Vector3.ONE * 0.8)
	parte(r, cilindro(0.7, 10), corpo, Vector3(0, 0, 2.6), Vector3(90, 0, 0), Vector3(0.32, 4.2, 0.32))
	parte(r, esfera(8), brilho(Color(0.3, 1.0, 0.8), 3.0), Vector3(0, 0, 4.7), Vector3.ZERO, Vector3.ONE * 0.3)
	for lado in [-1.0, 1.0]:
		parte(r, esfera(12), brilho(Color(0.3, 1.0, 0.3), 3.5), Vector3(0.36 * lado, 0.22, -1.25), Vector3.ZERO, Vector3.ONE * 0.55)
	var asas: Array = []
	for frente in [-0.35, 0.35]:
		for lado in [-1.0, 1.0]:
			var p := pivo(r, Vector3(0.35 * lado, 0.4, frente))
			parte(p, cubo(), asa, Vector3(1.7 * lado, 0, 0), Vector3(0, 8 * lado * signf(frente), 0), Vector3(3.3, 0.03, 0.55))
			asas.append([p, lado])
	r.set_meta("anim_asas", asas)
	r.set_meta("velocidade_asas", 28.0)
	return r


static func besouro() -> Node3D:
	var r := Node3D.new()
	var casca := mat(Color(0.08, 0.45, 0.22), 0.95, 0.18, Color(0.0, 0.2, 0.1), 0.4)
	var escuro := mat(Color(0.05, 0.06, 0.05), 0.6, 0.4)
	parte(r, esfera(28), casca, Vector3(0, 0.2, 0.3), Vector3.ZERO, Vector3(2.8, 1.8, 3.6))
	parte(r, cubo(), escuro, Vector3(0, 0.95, 0.3), Vector3.ZERO, Vector3(0.06, 0.2, 3.2))
	parte(r, esfera(16), escuro, Vector3(0, 0, -1.7), Vector3.ZERO, Vector3(1.5, 1.1, 1.2))
	parte(r, cone(10), casca, Vector3(0, 0.5, -2.7), Vector3(-60, 0, 0), Vector3(0.4, 1.6, 0.4))
	for lado in [-1.0, 1.0]:
		parte(r, esfera(10), brilho(Color(1.0, 0.8, 0.1), 4.0), Vector3(0.45 * lado, 0.15, -2.25), Vector3.ZERO, Vector3.ONE * 0.3)
		for i in 3:
			parte(r, cilindro(0.5, 6), escuro, Vector3(1.4 * lado, -0.6, -0.6 + i * 0.9), Vector3(0, 0, 50 * lado), Vector3(0.15, 1.6, 0.15))
	return r


static func planta() -> Node3D:
	var r := Node3D.new()
	var caule := mat(Color(0.15, 0.4, 0.1), 0.0, 0.7)
	var bulbo := mat(Color(0.55, 0.1, 0.35), 0.2, 0.5, Color(0.4, 0.0, 0.2), 0.3)
	parte(r, cilindro(0.35, 10), caule, Vector3(0, 2.0, 0), Vector3.ZERO, Vector3(0.7, 4.0, 0.7))
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		parte(r, esfera(10), caule, Vector3(cos(a) * 1.2, 0.3, sin(a) * 1.2), Vector3(0, -rad_to_deg(a), 0), Vector3(2.4, 0.2, 0.8))
	var cabeca := pivo(r, Vector3(0, 4.4, 0))
	parte(cabeca, esfera(20), bulbo, Vector3.ZERO, Vector3.ZERO, Vector3(2.4, 2.2, 2.6))
	for i in 6:
		var a := TAU * i / 6.0
		var d := Vector3(cos(a), sin(a), -0.6).normalized()
		parte_dir(cabeca, esfera(10), mat(Color(0.95, 0.3, 0.45), 0.1, 0.6), d * 1.3, d, Vector3(0.6, 1.6, 0.25))
	parte(cabeca, esfera(14), brilho(Color(0.7, 1.0, 0.2), 4.0), Vector3(0, 0, -1.15), Vector3.ZERO, Vector3(0.9, 0.9, 0.4))
	r.set_meta("cabeca", cabeca)
	r.set_meta("virar", false)
	return r


static func esporo() -> Node3D:
	var r := Node3D.new()
	var m := mat(Color(0.35, 0.4, 0.12), 0.0, 0.8)
	var corpo := parte(r, esfera(20), m, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 2.2)
	for i in 14:
		var d := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
		parte_dir(r, cone(6), m, d * 1.2, d, Vector3(0.25, 0.8, 0.25))
		parte(r, esfera(8), brilho(Color(0.6, 1.0, 0.2), 3.0), d * 1.0, Vector3.ZERO, Vector3.ONE * 0.35)
	r.set_meta("anim_pulso", corpo)
	r.set_meta("anim_rotor", r)
	r.set_meta("virar", false)
	return r


static func caca() -> Node3D:
	var r := Node3D.new()
	var casco := mat(Color(0.45, 0.08, 0.06), 0.75, 0.35)
	var escuro := mat(Color(0.1, 0.1, 0.12), 0.8, 0.35)
	parte(r, esfera(24), casco, Vector3.ZERO, Vector3.ZERO, Vector3(1.4, 0.8, 4.4))
	parte(r, esfera(16), brilho(Color(1.0, 0.6, 0.1), 2.5), Vector3(0, 0.35, -0.8), Vector3.ZERO, Vector3(0.6, 0.4, 1.2))
	for lado in [-1.0, 1.0]:
		parte(r, cubo(), escuro, Vector3(1.6 * lado, 0, 0.3), Vector3(0, 25 * lado, -8 * lado), Vector3(2.8, 0.1, 1.1))
		parte(r, cubo(), casco, Vector3(2.9 * lado, 0.4, 0.8), Vector3(0, 0, 0), Vector3(0.12, 1.2, 1.2))
		parte(r, cilindro(0.5, 8), escuro, Vector3(1.3 * lado, -0.2, -1.0), Vector3(90, 0, 0), Vector3(0.18, 1.6, 0.18))
		parte(r, cilindro(0.5, 12), escuro, Vector3(0.5 * lado, 0, 2.0), Vector3(90, 0, 0), Vector3(0.6, 1.0, 0.6))
		parte(r, esfera(10), brilho(Color(1.0, 0.5, 0.1), 5.0), Vector3(0.5 * lado, 0, 2.55), Vector3.ZERO, Vector3(0.45, 0.45, 0.2))
	return r


static func drone() -> Node3D:
	var r := Node3D.new()
	var metal := mat(Color(0.35, 0.37, 0.42), 0.9, 0.25)
	parte(r, esfera(20), metal, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 1.5)
	parte(r, esfera(12), brilho(Color(1.0, 0.15, 0.1), 5.0), Vector3(0, 0, -0.62), Vector3.ZERO, Vector3(0.6, 0.6, 0.3))
	var rotor := pivo(r)
	parte(rotor, toro(0.1), metal, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 3.0)
	for i in 3:
		var a := TAU * i / 3.0
		parte(rotor, cubo(), metal, Vector3(cos(a) * 1.0, sin(a) * 1.0, 0), Vector3(0, 0, rad_to_deg(a)), Vector3(1.2, 0.15, 0.15))
		parte(rotor, esfera(8), brilho(Color(1.0, 0.3, 0.1), 3.0), Vector3(cos(a) * 1.5, sin(a) * 1.5, 0), Vector3.ZERO, Vector3.ONE * 0.25)
	r.set_meta("anim_rotor_z", rotor)
	return r


## Mech bípede de combate: anda pelo chão e atira com o canhão duplo.
static func robo() -> Node3D:
	var r := Node3D.new()
	var blindagem := mat(Color(0.55, 0.5, 0.42), 0.85, 0.32)
	var escuro := mat(Color(0.09, 0.09, 0.1), 0.8, 0.4)
	var faixa := mat(Color(0.9, 0.55, 0.05), 0.5, 0.4)
	var olho := brilho(Color(1.0, 0.15, 0.08), 6.0)
	# quadril + pernas (pivôs animados; o pé fica em y = 0)
	parte(r, cubo(), escuro, Vector3(0, 4.3, 0), Vector3.ZERO, Vector3(2.6, 0.7, 1.4))
	var pernas: Array = []
	for lado in [-1.0, 1.0]:
		var coxa := pivo(r, Vector3(1.25 * lado, 4.3, 0))
		parte(coxa, cubo(), blindagem, Vector3(0, -1.1, -0.2), Vector3(-12, 0, 0), Vector3(0.75, 2.4, 0.9))
		var joelho := pivo(coxa, Vector3(0, -2.2, -0.45))
		parte(joelho, esfera(12), escuro, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 0.7)
		parte(joelho, cubo(), blindagem, Vector3(0, -1.0, 0.25), Vector3(14, 0, 0), Vector3(0.6, 2.2, 0.7))
		parte(joelho, cubo(), escuro, Vector3(0, -2.05, 0.1), Vector3.ZERO, Vector3(0.9, 0.3, 1.8))
		parte(coxa, cubo(), faixa, Vector3(0.4 * lado, -0.7, -0.2), Vector3(-12, 0, 0), Vector3(0.05, 0.9, 0.5))
		pernas.append([coxa, joelho, lado])
	r.set_meta("anim_pernas", pernas)
	# torso (gira para mirar)
	var torso := pivo(r, Vector3(0, 5.2, 0))
	parte(torso, cubo(), blindagem, Vector3(0, 0.9, 0), Vector3.ZERO, Vector3(3.0, 2.0, 2.4))
	parte(torso, cubo(), escuro, Vector3(0, 0.9, -1.25), Vector3.ZERO, Vector3(2.0, 0.6, 0.15))
	parte(torso, cubo(), olho, Vector3(0, 1.0, -1.34), Vector3.ZERO, Vector3(1.4, 0.16, 0.05))
	parte(torso, cubo(), faixa, Vector3(0, 1.95, 0), Vector3.ZERO, Vector3(3.05, 0.15, 2.45))
	for lado in [-1.0, 1.0]:
		parte(torso, cubo(), blindagem, Vector3(1.85 * lado, 1.2, 0), Vector3(0, 0, -10 * lado), Vector3(0.8, 1.4, 1.8))
		parte(torso, cilindro(0.8, 12), escuro, Vector3(1.85 * lado, 0.9, -1.8), Vector3(90, 0, 0), Vector3(0.32, 2.2, 0.32))
		parte(torso, esfera(8), olho, Vector3(1.85 * lado, 0.9, -2.9), Vector3.ZERO, Vector3.ONE * 0.28)
	parte(torso, cilindro(0.3, 6), escuro, Vector3(-0.9, 2.6, 0.6), Vector3.ZERO, Vector3(0.06, 1.6, 0.06))
	var antena := parte(torso, esfera(8), brilho(Color(1.0, 0.2, 0.1), 5.0), Vector3(-0.9, 3.45, 0.6), Vector3.ZERO, Vector3.ONE * 0.18)
	r.set_meta("anim_pisca", [antena])
	r.set_meta("cabeca", torso)
	r.set_meta("virar", false)
	r.set_meta("centro", Vector3(0, 5.0, 0))
	return r


## Sentinela: robô voador com propulsores e "olho" de varredura.
static func sentinela() -> Node3D:
	var r := Node3D.new()
	var metal := mat(Color(0.75, 0.77, 0.8), 0.95, 0.2)
	var escuro := mat(Color(0.08, 0.09, 0.11), 0.7, 0.4)
	parte(r, esfera(24), metal, Vector3.ZERO, Vector3.ZERO, Vector3(2.2, 1.4, 2.6))
	parte(r, toro(0.18), escuro, Vector3(0, 0, -0.1), Vector3(0, 0, 0), Vector3(1.55, 1.2, 1.55))
	parte(r, esfera(16), escuro, Vector3(0, 0.05, -1.05), Vector3.ZERO, Vector3(1.0, 0.7, 0.6))
	parte(r, esfera(12), brilho(Color(0.2, 1.0, 0.5), 6.0), Vector3(0, 0.05, -1.32), Vector3.ZERO, Vector3(0.45, 0.45, 0.2))
	for lado in [-1.0, 1.0]:
		parte(r, cubo(), metal, Vector3(1.5 * lado, -0.1, 0.2), Vector3(0, 0, 20 * lado), Vector3(1.4, 0.18, 1.0))
		parte(r, cilindro(0.75, 12), escuro, Vector3(2.2 * lado, -0.3, 0.3), Vector3(0, 0, 0), Vector3(0.5, 0.9, 0.5))
		parte(r, esfera(10), brilho(Color(0.3, 0.8, 1.0), 4.0), Vector3(2.2 * lado, -0.8, 0.3), Vector3.ZERO, Vector3(0.38, 0.2, 0.38))
	return r


## Torreta antiaérea da Legião, montada sobre o viaduto de Ferrum.
static func torreta() -> Node3D:
	var r := Node3D.new()
	var metal := mat(Color(0.32, 0.31, 0.3), 0.9, 0.35)
	var escuro := mat(Color(0.07, 0.07, 0.08), 0.8, 0.4)
	var faixa := mat(Color(0.95, 0.62, 0.05), 0.4, 0.45)
	parte(r, cilindro(0.38, 8), escuro, Vector3(0, 0.6, 0), Vector3.ZERO, Vector3(3.4, 1.2, 3.4))
	parte(r, cilindro(0.5, 8), faixa, Vector3(0, 1.25, 0), Vector3.ZERO, Vector3(2.7, 0.18, 2.7))
	parte(r, cilindro(0.42, 12), metal, Vector3(0, 1.9, 0), Vector3.ZERO, Vector3(1.4, 1.3, 1.4))
	var cabeca := pivo(r, Vector3(0, 2.8, 0))
	parte(cabeca, esfera(18), metal, Vector3.ZERO, Vector3.ZERO, Vector3(2.4, 1.6, 2.6))
	parte(cabeca, cubo(), escuro, Vector3(0, 0.15, -0.9), Vector3.ZERO, Vector3(1.6, 0.5, 0.8))
	parte(cabeca, cubo(), brilho(Color(1.0, 0.15, 0.05), 6.0), Vector3(0, 0.25, -1.32), Vector3.ZERO, Vector3(1.1, 0.12, 0.05))
	for lado in [-0.55, 0.55]:
		parte(cabeca, cilindro(0.5, 10), escuro, Vector3(lado, -0.1, -1.9), Vector3(90, 0, 0), Vector3(0.36, 2.6, 0.36))
		parte(cabeca, cilindro(0.5, 10), metal, Vector3(lado, -0.1, -3.1), Vector3(90, 0, 0), Vector3(0.5, 0.4, 0.5))
	var antena := parte(cabeca, esfera(8), brilho(Color(1.0, 0.25, 0.1), 5.0), Vector3(0.7, 1.1, 0.5), Vector3.ZERO, Vector3.ONE * 0.2)
	parte(cabeca, cilindro(0.3, 6), escuro, Vector3(0.7, 0.75, 0.5), Vector3.ZERO, Vector3(0.06, 0.7, 0.06))
	r.set_meta("cabeca", cabeca)
	r.set_meta("virar", false)
	r.set_meta("anim_pisca", [antena])
	r.set_meta("centro", Vector3(0, 2.6, 0))
	return r


## Soldadinho: robô operário voador da Legião, armado com o maçarico.
static func soldadinho() -> Node3D:
	var r := Node3D.new()
	var amarelo := mat(Color(0.95, 0.62, 0.08), 0.6, 0.35)
	var escuro := mat(Color(0.08, 0.08, 0.09), 0.8, 0.4)
	parte(r, esfera(18), amarelo, Vector3.ZERO, Vector3.ZERO, Vector3(1.7, 1.5, 1.9))
	parte(r, cubo(), escuro, Vector3(0, 0.2, -0.75), Vector3.ZERO, Vector3(1.1, 0.45, 0.4))
	parte(r, cubo(), brilho(Color(0.3, 0.9, 1.0), 5.0), Vector3(0, 0.22, -0.97), Vector3.ZERO, Vector3(0.8, 0.12, 0.05))
	for lado in [-1.0, 1.0]:
		parte(r, cilindro(0.5, 10), escuro, Vector3(1.0 * lado, -0.2, 0.4), Vector3(90, 0, 0), Vector3(0.45, 0.9, 0.45))
		parte(r, esfera(8), brilho(Color(1.0, 0.5, 0.15), 4.0), Vector3(1.0 * lado, -0.2, 0.9), Vector3.ZERO, Vector3(0.35, 0.35, 0.15))
	# braço com maçarico
	parte_dir(r, cilindro(0.6, 8), escuro, Vector3(0.45, -0.75, -0.7), Vector3(0.2, -0.4, -1.0), Vector3(0.18, 1.3, 0.18))
	var chama := parte(r, esfera(10), brilho(Color(0.6, 0.85, 1.0), 8.0), Vector3(0.65, -1.05, -1.35), Vector3.ZERO, Vector3.ONE * 0.35)
	r.set_meta("anim_pulso", chama)
	return r


## Cápsula-prisão com habitantes do planeta (bolha, jaula ou tubo de controle).
static func capsula(tema: String) -> Node3D:
	var hd: Variant = do_modulo("prisao", tema)
	if hd is Node3D:
		return hd
	var r := Node3D.new()
	var escuro := mat(Color(0.1, 0.1, 0.11), 0.85, 0.35)
	var corrente := mat(Color(0.3, 0.29, 0.27), 0.9, 0.4)
	var farol := brilho(Color(0.3, 1.0, 0.5), 6.0)
	var habitante := brilho(Color(0.45, 0.9, 1.0), 2.0)
	match tema:
		"oceano":
			# bolha-prisão ancorada no fundo
			parte(r, esfera(28), vidro(Color(0.5, 0.85, 1.0), 0.28), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 5.0)
			parte(r, toro(0.06), escuro, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 5.2)
			parte(r, toro(0.06), escuro, Vector3.ZERO, Vector3(0, 0, 90), Vector3.ONE * 5.2)
			parte(r, cilindro(0.5, 6), corrente, Vector3(0, -22.0, 0), Vector3.ZERO, Vector3(0.18, 40.0, 0.18))
			habitante = brilho(Color(0.4, 0.95, 1.0), 2.5)
		"selva":
			# jaula de ferro pendurada
			for i in 8:
				var a := TAU * i / 8.0
				parte(r, cilindro(0.5, 6), escuro, Vector3(cos(a) * 2.2, 0, sin(a) * 2.2), Vector3.ZERO, Vector3(0.16, 4.6, 0.16))
			parte(r, cilindro(0.5, 16), escuro, Vector3(0, 2.4, 0), Vector3.ZERO, Vector3(4.8, 0.3, 4.8))
			parte(r, cilindro(0.5, 16), escuro, Vector3(0, -2.4, 0), Vector3.ZERO, Vector3(4.8, 0.3, 4.8))
			parte(r, cilindro(0.5, 6), corrente, Vector3(0, 22.0, 0), Vector3.ZERO, Vector3(0.18, 39.0, 0.18))
			habitante = brilho(Color(0.5, 1.0, 0.45), 2.0)
		_:
			# tubo de controle (Ferrum): robôs operários reprogramados
			parte(r, cilindro(0.5, 20), vidro(Color(0.4, 1.0, 0.7), 0.3), Vector3.ZERO, Vector3.ZERO, Vector3(4.2, 4.4, 4.2))
			parte(r, cilindro(0.85, 16), escuro, Vector3(0, 2.5, 0), Vector3.ZERO, Vector3(4.8, 0.7, 4.8))
			parte(r, cilindro(0.5, 16), escuro, Vector3(0, -2.5, 0), Vector3.ZERO, Vector3(4.8, 0.7, 4.8))
			for i in 4:
				var a := TAU * i / 4.0 + 0.4
				parte(r, cubo(), brilho(Color(1.0, 0.15, 0.08), 4.0), Vector3(cos(a) * 2.42, -2.5, sin(a) * 2.42), Vector3(0, -rad_to_deg(a), 0), Vector3(0.1, 0.25, 0.5))
			parte(r, cilindro(0.5, 6), corrente, Vector3(0, 22.0, 0), Vector3.ZERO, Vector3(0.22, 39.0, 0.22))
			habitante = brilho(Color(1.0, 0.75, 0.3), 1.6)
	# habitantes presos (silhuetas luminosas)
	for i in 3:
		var a := TAU * i / 3.0
		var p := Vector3(cos(a) * 0.9, -0.6, sin(a) * 0.9)
		parte(r, cilindro(0.7, 8), habitante, p, Vector3.ZERO, Vector3(0.55, 1.2, 0.55))
		parte(r, esfera(10), habitante, p + Vector3(0, 0.95, 0), Vector3.ZERO, Vector3.ONE * 0.5)
	# farol de "socorro" girando
	var giro := pivo(r, Vector3(0, 3.1, 0))
	parte(giro, esfera(10), farol, Vector3(0.45, 0, 0), Vector3.ZERO, Vector3.ONE * 0.45)
	parte(giro, esfera(10), farol, Vector3(-0.45, 0, 0), Vector3.ZERO, Vector3.ONE * 0.3)
	var tw := giro.create_tween().set_loops()
	tw.tween_property(giro, "rotation:y", TAU, 1.2).from(0.0)
	desligar_sombras(r)
	return r


static func cristal() -> Node3D:
	var r := Node3D.new()
	var oct := SphereMesh.new()
	oct.radius = 0.5
	oct.height = 1.0
	oct.radial_segments = 4
	oct.rings = 2
	var m := vidro(Color(1.0, 0.3, 0.7), 0.55)
	var nucleo := parte(r, oct, m, Vector3.ZERO, Vector3.ZERO, Vector3(2.2, 4.0, 2.2))
	parte(r, esfera(12), brilho(Color(1.0, 0.4, 0.8), 4.0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 0.9)
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		parte(r, oct, m, Vector3(cos(a) * 1.8, 0, sin(a) * 1.8), Vector3(0, 0, 30), Vector3(0.7, 1.6, 0.7))
	r.set_meta("anim_rotor", r)
	r.set_meta("anim_pulso", nucleo)
	r.set_meta("virar", false)
	return r


# -----------------------------------------------------------------------------
#  CHEFES — cada um devolve o modelo com metadados:
#    "fracos": Array[{no, raio, hp}]  "nucleo": {no, raio, hp}  "escudo": MeshInstance3D
# -----------------------------------------------------------------------------
static func _escudo(pai: Node3D, pos: Vector3, raio: float, cor: Color) -> MeshInstance3D:
	var e := parte(pai, esfera(32), Shaders.material("escudo", {"cor": cor}), pos, Vector3.ZERO, Vector3.ONE * raio * 2.0)
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return e


static func chefe_leviata() -> Node3D:
	var r := Node3D.new()
	var corpo := mat(Color(0.07, 0.11, 0.2), 0.85, 0.3)
	var placas := mat(Color(0.18, 0.24, 0.32), 0.9, 0.25)
	var dente := brilho(Color(0.7, 0.95, 1.0), 2.5)
	var linha := brilho(Color(0.1, 0.9, 1.0), 3.0)
	parte(r, esfera(40), corpo, Vector3.ZERO, Vector3.ZERO, Vector3(14, 11, 30))
	parte(r, esfera(32), placas, Vector3(0, -2.5, -1), Vector3.ZERO, Vector3(12, 7, 26))
	parte(r, esfera(32), corpo, Vector3(0, 0.6, -13), Vector3.ZERO, Vector3(12.5, 9.5, 13))
	var mandibula := pivo(r, Vector3(0, -3.0, -8))
	parte(mandibula, esfera(28), placas, Vector3(0, -1.5, -6.5), Vector3.ZERO, Vector3(10.5, 3.2, 12))
	for lado in [-1.0, 1.0]:
		for i in 6:
			parte(mandibula, cone(6), dente, Vector3(lado * (4.2 - i * 0.25), 0.4, -11.5 + i * 1.4), Vector3.ZERO, Vector3(0.6, 1.6, 0.6))
			parte(r, cone(6), dente, Vector3(lado * (4.0 - i * 0.25), -3.3, -18.2 + i * 1.4), Vector3(180, 0, 0), Vector3(0.6, 1.5, 0.6))
		parte(r, cubo(), linha, Vector3(6.2 * lado, 1.0, 2), Vector3(0, 6 * lado, 0), Vector3(0.2, 0.4, 18))
		parte(r, cubo(), corpo, Vector3(8.5 * lado, -1.5, 3), Vector3(0, -20 * lado, 35 * lado), Vector3(9, 0.5, 5))
	r.set_meta("anim_mandibula", mandibula)
	var cauda := pivo(r, Vector3(0, 0, 14))
	parte(cauda, cubo(), corpo, Vector3(0, 3.5, 4), Vector3(-40, 0, 0), Vector3(0.6, 9, 4))
	parte(cauda, cubo(), corpo, Vector3(0, -3.5, 4), Vector3(40, 0, 0), Vector3(0.6, 9, 4))
	r.set_meta("anim_cauda", cauda)
	# haste da isca (núcleo)
	var pontos := [Vector3(0, 5.5, -9), Vector3(0, 9.5, -13), Vector3(0, 11.5, -18), Vector3(0, 11.0, -22)]
	for i in 3:
		var a: Vector3 = pontos[i]
		var b: Vector3 = pontos[i + 1]
		parte_dir(r, cilindro(0.8, 8), placas, (a + b) * 0.5, b - a, Vector3(0.9, a.distance_to(b), 0.9))
	var isca := pivo(r, Vector3(0, 10.2, -23.5))
	parte(isca, esfera(24), brilho(Color(1.0, 0.95, 0.5), 5.0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 3.2)
	var escudo := _escudo(isca, Vector3.ZERO, 3.4, Color(0.3, 0.9, 1.0))
	var fracos: Array = []
	for lado in [-1.0, 1.0]:
		var olho := pivo(r, Vector3(5.3 * lado, 2.4, -16.2))
		parte(olho, esfera(20), brilho(Color(1.0, 0.45, 0.05), 5.0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 2.6)
		parte(olho, esfera(12), mat(Color(0.02, 0.02, 0.02), 0.2, 0.3), Vector3(0, 0, -1.1), Vector3.ZERO, Vector3(1.0, 1.6, 0.5))
		fracos.append({"no": olho, "raio": 1.8, "hp": 32.0})
		var canhao := pivo(r, Vector3(8.4 * lado, -1.0, -6.0))
		parte(canhao, esfera(20), placas, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 3.6)
		parte(canhao, cilindro(0.6, 12), corpo, Vector3(0, 0, -2.2), Vector3(90, 0, 0), Vector3(1.4, 2.6, 1.4))
		parte(canhao, esfera(14), brilho(Color(1.0, 0.35, 0.1), 5.0), Vector3(0, 0, -3.5), Vector3.ZERO, Vector3.ONE * 1.3)
		fracos.append({"no": canhao, "raio": 2.3, "hp": 38.0})
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": isca, "raio": 2.4, "hp": 80.0})
	r.set_meta("escudo", escudo)
	return r


static func chefe_vespa() -> Node3D:
	var hd: Variant = do_modulo("chefe", "vespa")
	if hd is Node3D:
		return hd
	var r := Node3D.new()
	var ambar := mat(Color(0.45, 0.25, 0.05), 0.6, 0.35)
	var amarelo := mat(Color(1.0, 0.72, 0.05), 0.5, 0.3)
	var preto := mat(Color(0.04, 0.035, 0.03), 0.6, 0.25)
	var asa := vidro(Color(0.75, 0.9, 1.0), 0.25)
	parte(r, esfera(32), ambar, Vector3.ZERO, Vector3.ZERO, Vector3(8, 7, 9))
	parte(r, esfera(28), preto, Vector3(0, 0.5, -7), Vector3.ZERO, Vector3(6.5, 6.0, 6.0))
	for i in 4:
		var cor := amarelo if i % 2 == 0 else preto
		parte(r, esfera(28), cor, Vector3(0, -1.5 - i * 1.2, 6.5 + i * 3.2), Vector3(-12, 0, 0), Vector3(8.5 - i * 1.2, 7.5 - i * 1.0, 5.0))
	parte(r, cone(10), preto, Vector3(0, -7.0, 20.5), Vector3(110, 0, 0), Vector3(1.2, 5.0, 1.2))
	for lado in [-1.0, 1.0]:
		parte_dir(r, cilindro(0.3, 6), preto, Vector3(1.5 * lado, 4.6, -9.5), Vector3(0.5 * lado, 1.0, -0.8), Vector3(0.3, 5.0, 0.3))
		parte(r, cone(8), preto, Vector3(1.3 * lado, -2.3, -9.8), Vector3(-60, 0, 20 * lado), Vector3(0.9, 2.6, 0.9))
		for perna in 3:
			parte(r, cilindro(0.5, 6), preto, Vector3(4.2 * lado, -4.0, -2.0 + perna * 2.2), Vector3(0, 0, 40 * lado), Vector3(0.5, 6.0, 0.5))
	var asas: Array = []
	for frente in [-1.5, 1.5]:
		for lado in [-1.0, 1.0]:
			var p := pivo(r, Vector3(3.0 * lado, 3.6, frente))
			parte(p, cubo(), asa, Vector3(7.5 * lado, 0, 0), Vector3(0, -10 * lado * signf(frente), 0), Vector3(15, 0.1, 4.2))
			asas.append([p, lado])
	r.set_meta("anim_asas", asas)
	r.set_meta("velocidade_asas", 22.0)
	var fracos: Array = []
	for lado in [-1.0, 1.0]:
		var olho := pivo(r, Vector3(2.7 * lado, 1.6, -9.2))
		parte(olho, esfera(24), brilho(Color(1.0, 0.15, 0.05), 4.5), Vector3.ZERO, Vector3.ZERO, Vector3(3.0, 3.4, 2.4))
		fracos.append({"no": olho, "raio": 1.9, "hp": 30.0})
		var saco := pivo(r, Vector3(5.6 * lado, -1.2, 4.5))
		parte(saco, esfera(20), brilho(Color(0.5, 1.0, 0.15), 4.0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 3.2)
		parte(saco, toro(0.15), preto, Vector3.ZERO, Vector3(0, 0, 90), Vector3.ONE * 3.6)
		fracos.append({"no": saco, "raio": 2.0, "hp": 36.0})
	var coroa := pivo(r, Vector3(0, 4.6, -6.5))
	parte(coroa, esfera(24), brilho(Color(1.0, 0.3, 1.0), 5.0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 2.6)
	for i in 5:
		var a := TAU * i / 5.0
		parte(coroa, cone(6), amarelo, Vector3(cos(a) * 1.6, 0.8, sin(a) * 1.6), Vector3(sin(a) * 25, 0, -cos(a) * 25), Vector3(0.5, 2.0, 0.5))
	var escudo := _escudo(coroa, Vector3.ZERO, 2.9, Color(1.0, 0.5, 1.0))
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": coroa, "raio": 2.0, "hp": 85.0})
	r.set_meta("escudo", escudo)
	return r


static func chefe_fragata() -> Node3D:
	var r := Node3D.new()
	var casco := mat(Color(0.25, 0.22, 0.22), 0.85, 0.35)
	var vermelho := mat(Color(0.5, 0.06, 0.05), 0.7, 0.4)
	var escuro := mat(Color(0.08, 0.08, 0.1), 0.8, 0.35)
	var janela := brilho(Color(1.0, 0.7, 0.3), 3.0)
	parte(r, cubo(), casco, Vector3(0, 0, 2), Vector3.ZERO, Vector3(12, 5, 32))
	parte(r, esfera(32), casco, Vector3(0, 0, -14), Vector3.ZERO, Vector3(12, 5, 14))
	parte(r, cubo(), vermelho, Vector3(0, 2.6, 0), Vector3.ZERO, Vector3(8, 0.4, 26))
	parte(r, cubo(), vermelho, Vector3(0, -2.6, 2), Vector3.ZERO, Vector3(10, 0.4, 28))
	parte(r, cubo(), casco, Vector3(0, 5.0, 9), Vector3.ZERO, Vector3(5, 6, 7))
	parte(r, cubo(), janela, Vector3(0, 6.0, 5.45), Vector3.ZERO, Vector3(4, 0.6, 0.1))
	for i in 8:
		parte(r, cubo(), janela, Vector3(6.02, 0.5, -8 + i * 3.0), Vector3.ZERO, Vector3(0.05, 0.5, 1.2))
		parte(r, cubo(), janela, Vector3(-6.02, 0.5, -8 + i * 3.0), Vector3.ZERO, Vector3(0.05, 0.5, 1.2))
	for lado in [-1.0, 1.0]:
		parte(r, cilindro(0.5, 20), escuro, Vector3(8.5 * lado, -0.5, 10), Vector3(90, 0, 0), Vector3(3.6, 12, 3.6))
		parte(r, esfera(16), brilho(Color(1.0, 0.45, 0.1), 5.0), Vector3(8.5 * lado, -0.5, 16.1), Vector3.ZERO, Vector3(3.0, 3.0, 0.6))
		parte(r, cubo(), casco, Vector3(5.5 * lado, -0.5, 10), Vector3.ZERO, Vector3(3, 1.0, 6))
		parte(r, cubo(), vermelho, Vector3(0.0, 6.5 + 1.0 * lado, 12), Vector3(0, 0, 0), Vector3(0.3, 3, 4))
	var fracos: Array = []
	var posicoes := [Vector3(-6.8, 3.0, -7), Vector3(6.8, 3.0, -7), Vector3(-6.8, -2.8, -1), Vector3(6.8, -2.8, -1)]
	for p in posicoes:
		var torre := pivo(r, p)
		parte(torre, esfera(20), escuro, Vector3.ZERO, Vector3.ZERO, Vector3(3.0, 2.2, 3.0))
		for cano in [-0.5, 0.5]:
			parte(torre, cilindro(0.5, 10), casco, Vector3(cano, 0.2, -2.0), Vector3(90, 0, 0), Vector3(0.45, 3.2, 0.45))
		parte(torre, esfera(12), brilho(Color(1.0, 0.25, 0.1), 5.0), Vector3(0, 0.3, -0.9), Vector3.ZERO, Vector3.ONE * 1.0)
		fracos.append({"no": torre, "raio": 1.9, "hp": 26.0})
	var reator := pivo(r, Vector3(0, 0, -21.5))
	parte(reator, esfera(24), brilho(Color(0.3, 0.8, 1.0), 5.0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 3.8)
	parte(reator, toro(0.12), escuro, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 5.0)
	var escudo := _escudo(reator, Vector3.ZERO, 3.3, Color(0.4, 0.8, 1.0))
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": reator, "raio": 2.6, "hp": 90.0})
	r.set_meta("escudo", escudo)
	return r


static func chefe_olho() -> Node3D:
	var r := Node3D.new()
	var casca := shader_mat("rocha", {"cor_a": Color(0.18, 0.12, 0.25), "cor_b": Color(0.05, 0.03, 0.08), "escala": 0.3, "cor_veios": Color(1.0, 0.2, 0.6), "veios": 3.0, "metalico": 0.6})
	parte(r, esfera(48), casca, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 18.0)
	parte(r, toro(0.08), brilho(Color(1.0, 0.3, 0.7), 3.0), Vector3(0, 0, -6.2), Vector3(90, 0, 0), Vector3.ONE * 15.5)
	var iris := pivo(r, Vector3(0, 0, -8.4))
	parte(iris, esfera(32), brilho(Color(1.0, 0.2, 0.25), 4.0), Vector3.ZERO, Vector3.ZERO, Vector3(8.5, 8.5, 2.2))
	parte(iris, esfera(24), mat(Color(0.0, 0.0, 0.0), 0.0, 0.2), Vector3(0, 0, -0.9), Vector3.ZERO, Vector3(3.6, 5.2, 1.0))
	var escudo := _escudo(iris, Vector3.ZERO, 5.0, Color(1.0, 0.4, 0.8))
	var cristal_mat := vidro(Color(1.0, 0.35, 0.8), 0.6)
	var oct := SphereMesh.new()
	oct.radius = 0.5
	oct.height = 1.0
	oct.radial_segments = 4
	oct.rings = 2
	for i in 10:
		var d := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(0.2, 1.0)).normalized()
		parte_dir(r, oct, cristal_mat, d * 9.0, d, Vector3(2.0, 8.0, 2.0))
	var rotor := pivo(r, Vector3(0, 0, -2))
	var fracos: Array = []
	for i in 5:
		var a := TAU * i / 5.0
		var fragmento := pivo(rotor, Vector3(cos(a) * 15.0, sin(a) * 15.0, -3.0))
		parte(fragmento, oct, cristal_mat, Vector3.ZERO, Vector3(0, 0, rad_to_deg(a) + 90), Vector3(3.2, 6.5, 3.2))
		parte(fragmento, esfera(12), brilho(Color(1.0, 0.5, 0.9), 5.0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 1.6)
		fracos.append({"no": fragmento, "raio": 2.2, "hp": 24.0})
	r.set_meta("anim_rotor_z", rotor)
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": iris, "raio": 4.0, "hp": 95.0})
	r.set_meta("escudo", escudo)
	return r


## Peça com orientação completa: o eixo Y da malha aponta para "eixo_y" e o
## eixo X fica o mais perto possível de "eixo_x" (peças achatadas: lâminas,
## barbatanas, joias).
static func parte_base(pai: Node3D, malha: Mesh, material: Material, pos: Vector3, eixo_y: Vector3, eixo_x: Vector3, escala: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var y := eixo_y.normalized()
	var x := (eixo_x - y * eixo_x.dot(y)).normalized()
	var z := x.cross(y)
	var mi := MeshInstance3D.new()
	mi.mesh = malha
	mi.material_override = material
	mi.transform = Transform3D(Basis(x, y, z) * Basis.from_scale(escala), pos)
	pai.add_child(mi)
	return mi


## Cápsula ligando dois pontos (dedos, falanges, hastes arredondadas).
static func osso(pai: Node3D, a: Vector3, b: Vector3, raio: float, m: Material) -> MeshInstance3D:
	var d := b - a
	return parte_dir(pai, Escultor.capsula(raio, d.length() + raio * 2.0), m, (a + b) * 0.5, d, Vector3.ONE)


## Mecha articulada (cabelo, barba, alga): tubos afunilados com juntas
## arredondadas (sem "contas") e ponta fina. Cada junta é um pivô animável,
## registrado em "lista" como [pivô, fase, amplitude].
static func _mecha(pai: Node3D, pos: Vector3, dir: Vector3, segs: int, comp: float, esp: float, m: Material, lista: Array, fase: float, amp: float, achatado: float = 1.0) -> void:
	var base := pivo(pai, pos)
	base.basis = basis_y(-dir)
	var p := pivo(base)
	var e := esp
	for k in segs:
		parte(p, esfera(16), m, Vector3.ZERO, Vector3.ZERO, Vector3(e, e, e * achatado))
		parte(p, Escultor.cilindro_afunilado(0.8), m, Vector3(0, -comp * 0.5, 0), Vector3.ZERO, Vector3(e, comp, e * achatado))
		lista.append([p, fase + k * 0.55, amp * (1.0 + k * 0.25)])
		p = pivo(p, Vector3(0, -comp, 0))
		e *= 0.8
	parte(p, esfera(16), m, Vector3.ZERO, Vector3.ZERO, Vector3(e, e, e * achatado))
	parte(p, Escultor.fuso(0.5, 1.0, 0.04), m, Vector3(0, -comp * 0.42, 0), Vector3(180, 0, 0), Vector3(e, comp * 0.95, e * achatado))


# -----------------------------------------------------------------------------
#  Talassor: malhas esculpidas (rosto, torso, braços...). Cada entrada é
#  [raios, traços, perfil, seg_u, seg_v]. Frente = -Z, cima = +Y.
# -----------------------------------------------------------------------------
static var _rm_specs: Dictionary = {}


static func _t(c: Vector3, r: float, h: float, s: Vector3 = Vector3.ONE) -> Array:
	return Escultor.traco(c, r, h, s)


static func _par(c: Vector3, r: float, h: float, s: Vector3 = Vector3.ONE) -> Array:
	return Escultor.par(c, r, h, s)


static func _rm_spec(nome: String) -> Array:
	if _rm_specs.is_empty():
		_rm_specs = {
			# Rosto de titã: testa e arcadas fortes (cenho franzido), órbitas
			# fundas, nariz reto de estátua grega, maçãs altas, boca firme.
			"cabeca": [Vector3(2.2, 2.9, 2.5), Escultor.lista([
				_t(Vector3(0, 0.27, -0.96), 0.12, 0.05, Vector3(3.2, 0.7, 1)),
				_par(Vector3(0.3, 0.27, -0.93), 0.13, 0.055, Vector3(1.6, 0.6, 1)),
				_par(Vector3(0.07, 0.21, -0.99), 0.035, -0.03, Vector3(0.5, 2.0, 1)),
				_t(Vector3(0, 0.58, -0.8), 0.3, 0.03, Vector3(1.6, 1, 1)),
				_par(Vector3(0.33, 0.12, -0.93), 0.12, -0.08, Vector3(1.35, 0.75, 1)),
				_par(Vector3(0.33, 0.02, -0.94), 0.07, 0.025, Vector3(1.6, 0.5, 1)),
				_t(Vector3(0, 0.08, -1.0), 0.065, 0.07, Vector3(0.8, 2.4, 1)),
				_t(Vector3(0, -0.08, -1.0), 0.08, 0.1, Vector3(0.85, 1.5, 1)),
				_t(Vector3(0, -0.17, -0.99), 0.07, 0.12),
				_par(Vector3(0.085, -0.2, -0.97), 0.055, 0.06),
				_par(Vector3(0.05, -0.245, -0.98), 0.03, -0.035),
				_par(Vector3(0.55, 0.0, -0.82), 0.15, 0.065, Vector3(1.5, 0.75, 1)),
				_par(Vector3(0.48, -0.3, -0.85), 0.14, -0.05),
				_par(Vector3(0.2, -0.3, -0.96), 0.05, -0.025, Vector3(0.7, 1.8, 1)),
				_t(Vector3(0, -0.38, -0.97), 0.16, 0.035, Vector3(1.6, 1, 1)),
				_t(Vector3(0, -0.37, -0.99), 0.07, 0.03, Vector3(2.2, 0.6, 1)),
				_t(Vector3(0, -0.43, -0.99), 0.03, -0.035, Vector3(6.0, 0.7, 1)),
				_t(Vector3(0, -0.48, -0.98), 0.06, 0.04, Vector3(2.2, 0.7, 1)),
				_t(Vector3(0, -0.56, -0.97), 0.05, -0.02, Vector3(2.0, 1, 1)),
				_t(Vector3(0, -0.72, -0.88), 0.14, 0.07, Vector3(1.5, 1.1, 1)),
				_par(Vector3(0.72, -0.52, -0.35), 0.18, 0.05),
				_par(Vector3(0.85, 0.32, -0.4), 0.18, -0.035),
				_t(Vector3(0, 0.25, 0.95), 0.3, 0.04),
			]), {"afina_x": [-0.95, 0.0, 0.66, 1.0], "afina_z": [-1.0, -0.2, 0.85, 1.0], "avanco": [-0.95, 0.45, 0.06], "achata_costas": 0.95, "dens_u": 0.4, "dens_v": 0.55}, 160, 112],
			# Barba de espuma: massa ondulada em mechas, afinando em ponta.
			"barba": [Vector3(2.05, 2.25, 1.25), [
				_t(Vector3(0, 0.3, -1), 0.4, 0.06),
			], {"afina_x": [-1.0, 0.5, 0.3, 1.0], "afina_z": [-1.0, 0.5, 0.5, 1.0], "costelas": [22, 0.07, 0.1, 1.0, 0.3], "dens_u": 0.6}, 112, 72],
			# Cabelo penteado para trás (some sob a testa, aparece em cima,
			# nas laterais e na nuca).
			"cabelo": [Vector3(2.35, 2.8, 2.65), [], {"costelas": [34, 0.045, 0.0, 1.0, 0.2]}, 112, 72],
			"pescoco": [Vector3(2.2, 2.6, 2.1), Escultor.lista([
				_par(Vector3(0.42, 0.0, -0.85), 0.2, 0.08, Vector3(0.7, 2.2, 1)),
				_t(Vector3(0, 0.1, 0.95), 0.3, 0.05),
			]), {}, 64, 40],
			# Torso: peitorais, esterno, abdômen em gomos, oblíquos, dorsais,
			# trapézios, omoplatas e o sulco da coluna.
			"torso": [Vector3(6.4, 7.8, 4.2), Escultor.lista([
				_par(Vector3(0.36, 0.33, -0.88), 0.25, 0.1, Vector3(1.35, 0.75, 1)),
				_par(Vector3(0.36, 0.13, -0.92), 0.12, -0.04, Vector3(2.4, 0.45, 1)),
				_t(Vector3(0, 0.3, -0.98), 0.07, -0.05, Vector3(0.6, 3.2, 1)),
				_par(Vector3(0.13, -0.08, -0.98), 0.075, 0.045, Vector3(1.2, 0.95, 1)),
				_par(Vector3(0.13, -0.25, -0.96), 0.075, 0.045, Vector3(1.2, 0.95, 1)),
				_par(Vector3(0.13, -0.42, -0.9), 0.075, 0.045, Vector3(1.2, 0.95, 1)),
				_t(Vector3(0, -0.28, -0.99), 0.035, -0.03, Vector3(0.8, 8, 1)),
				_par(Vector3(0.55, -0.32, -0.78), 0.2, 0.05, Vector3(0.8, 1.4, 1)),
				_par(Vector3(0.62, 0.05, -0.7), 0.13, 0.035, Vector3(1, 1.6, 1)),
				_par(Vector3(0.8, 0.12, 0.25), 0.3, 0.07, Vector3(1, 1.6, 1)),
				_par(Vector3(0.3, 0.8, 0.2), 0.25, 0.12, Vector3(1.3, 1, 1.2)),
				_t(Vector3(0, 0.1, 0.99), 0.05, -0.04, Vector3(0.8, 9, 1)),
				_par(Vector3(0.38, 0.38, 0.88), 0.2, 0.05, Vector3(1, 1.2, 1)),
				_par(Vector3(0.28, 0.62, -0.72), 0.06, 0.03, Vector3(3.5, 0.6, 1)),
			]), {"cheio": 0.5, "afina_x": [-0.9, 0.3, 0.82, 1.0], "dens_u": 0.6, "dens_v": 0.75}, 128, 96],
			"deltoide": [Vector3(2.45, 2.5, 2.35), [
				_t(Vector3(0, 0.1, -0.8), 0.35, 0.07),
				_t(Vector3(0, 0.1, 0.8), 0.35, 0.06),
			], {"afina_x": [-1.0, 0.2, 0.55, 1.0], "afina_z": [-1.0, 0.2, 0.6, 1.0]}, 56, 40],
			"braco": [Vector3(1.8, 3.8, 1.85), Escultor.lista([
				_t(Vector3(0, 0.15, -0.85), 0.4, 0.14, Vector3(1, 1.4, 1)),
				_t(Vector3(0, 0.3, 0.85), 0.4, 0.12, Vector3(1, 1.5, 1)),
				_par(Vector3(0.75, -0.3, -0.3), 0.25, 0.04),
			]), {"afina_x": [-1.0, 0.6, 0.78, 1.0]}, 56, 48],
			"antebraco": [Vector3(1.65, 3.5, 1.6), Escultor.lista([
				_par(Vector3(0.55, 0.45, -0.5), 0.3, 0.08),
				_t(Vector3(0, 0.35, 0.8), 0.35, 0.06),
			]), {"afina_x": [-1.0, 0.5, 0.62, 1.05], "afina_z": [-1.0, 0.5, 0.7, 1.0]}, 56, 48],
			# Dorso do punho fechado (os dedos são cápsulas em volta da haste).
			"punho": [Vector3(0.95, 1.25, 1.65), [
				_t(Vector3(-1, 0, 0), 0.5, -0.1),
			], {"cheio": 0.6}, 40, 32],
			"palma": [Vector3(1.6, 0.75, 1.75), [
				_t(Vector3(0.6, 0.5, 0.2), 0.3, 0.08),
				_t(Vector3(-0.6, 0.5, 0.3), 0.3, 0.06),
				_t(Vector3(0, 1, 0), 0.4, -0.08),
			], {"cheio": 0.6}, 40, 32],
			# Concha de vieira (ombreiras): nervuras radiais e base reta.
			"concha": [Vector3(3.5, 1.9, 3.6), [], {"costelas": [16, 0.12, 0.0, 0.75, 0.0], "piso": -0.15}, 128, 40],
			# Escudo-sol de ouro atrás da pérola (eixo Y vira -Z ao montar).
			"engaste": [Vector3(2.7, 0.45, 2.7), [], {"costelas": [12, 0.22, 0.0, 1.0, 0.0]}, 96, 32],
			"quadril": [Vector3(5.1, 3.8, 4.0), [
				_t(Vector3(0, 0.4, -0.9), 0.4, 0.04),
			], {"cheio": 0.6}, 80, 48],
			# Barbatana de raios (fina em X, leque mais largo na ponta +Y).
			"aleta": [Vector3(0.1, 1.0, 0.75), [], {"costelas": [10, 0.35, 0.0, 1.0, 0.0], "afina_z": [-1.0, 1.0, 0.45, 1.0]}, 48, 32],
			# Placa ventral da cauda.
			"placa": [Vector3(1.0, 1.0, 0.35), [], {"cheio": 0.7}, 32, 20],
		}
	return _rm_specs[nome]


static func _rm_malha(nome: String) -> ArrayMesh:
	var s := _rm_spec(nome)
	return Escultor.esculpir("rm_" + nome, s[0], s[1], s[2], s[3], s[4])


## Ponto da superfície esculpida (relativo ao centro da malha) na direção dada.
static func _rm_sup(nome: String, dir: Vector3) -> Vector3:
	var s := _rm_spec(nome)
	return Escultor.superficie(dir, s[0], s[1], s[2])


## Esculpe tudo de antemão (chamado no carregamento da fase, com a tela
## ainda preta), para o chefe aparecer sem engasgo.
static func preparar_rei_mar() -> void:
	# com a escultura em alta resolução, nada a fazer além de carregá-la
	if malhas_glb(TALASSOR_GLB).has("cabeca__pele"):
		return
	for nome in ["cabeca", "barba", "cabelo", "pescoco", "torso", "deltoide", "braco", "antebraco", "punho", "palma", "concha", "engaste", "quadril", "aleta", "placa"]:
		_rm_malha(nome)


## Braço de titã esculpido: ombro → cotovelo → mão. Devolve [ombro, cotovelo, mão].
static func _braco_tita(pai: Node3D, lado: float, pele: Material, ouro: Material, fin: Material, rot_o: Vector3, rot_c: float) -> Array:
	var ombro := pivo(pai, Vector3(7.3 * lado, 3.4, 0.4))
	ombro.rotation = rot_o
	parte(ombro, _rm_malha("deltoide"), pele, Vector3(0, -0.6, 0))
	parte(ombro, _rm_malha("braco"), pele, Vector3(0, -3.7, -0.05))
	var cotovelo := pivo(ombro, Vector3(0, -6.6, 0))
	cotovelo.rotation.x = rot_c
	parte(cotovelo, esfera(32), pele, Vector3(0, 0.1, 0.15), Vector3.ZERO, Vector3.ONE * 2.9)
	parte(cotovelo, _rm_malha("antebraco"), pele, Vector3(0, -2.8, 0))
	# bracelete de ouro com frisos
	parte(cotovelo, cilindro(0.46, 48), ouro, Vector3(0, -4.9, 0), Vector3(180, 0, 0), Vector3(3.15, 2.6, 3.15))
	parte(cotovelo, toro(0.16, 48), ouro, Vector3(0, -3.6, 0), Vector3.ZERO, Vector3.ONE * 3.3)
	parte(cotovelo, toro(0.16, 48), ouro, Vector3(0, -6.2, 0), Vector3.ZERO, Vector3.ONE * 3.0)
	parte_base(cotovelo, Escultor.gema(8), brilho(Color(0.2, 1.0, 0.75), 2.2), Vector3(0, -4.9, -1.55), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3.ONE * 0.55)
	# barbatana do antebraço
	parte_base(cotovelo, _rm_malha("aleta"), fin, Vector3(0.45 * lado, -2.2, 2.4), Vector3(0.25 * lado, 0.3, 1.0), Vector3(lado, 0, 0), Vector3(1, 1.7, 1.3))
	var mao := pivo(cotovelo, Vector3(0, -6.6, 0))
	return [ombro, cotovelo, mao]


## Malhas de um modelo esculpido em alta resolução (.glb gerado pelas
## ferramentas em res://ferramentas/esculpir). Devolve {nome_do_nó: Mesh}.
static var _glb: Dictionary = {}
const TALASSOR_GLB := "res://modelos3d/talassor.glb"


static func malhas_glb(caminho: String) -> Dictionary:
	if _glb.has(caminho):
		return _glb[caminho]
	var res := {}
	if ResourceLoader.exists(caminho):
		var cena := load(caminho) as PackedScene
		if cena != null:
			var raiz := cena.instantiate()
			var pilha: Array = [raiz]
			while pilha.size() > 0:
				var n: Node = pilha.pop_back()
				if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
					res[String(n.name)] = (n as MeshInstance3D).mesh
				pilha.append_array(n.get_children())
			raiz.free()
	_glb[caminho] = res
	return res


## Encaixa no pivô todas as malhas "<peca>__<material>..." do modelo.
static func _encaixar(pai: Node3D, malhas: Dictionary, peca: String, mats: Dictionary) -> void:
	var prefixo := peca + "__"
	for nome in malhas:
		var s := String(nome)
		if s.begins_with(prefixo):
			var campo := s.substr(prefixo.length()).get_slice("__", 0)
			var mi := parte(pai, malhas[nome], mats.get(campo, mats["pele"]))
			mi.name = s


static func _mats_talassor() -> Dictionary:
	if _mats.has("talassor"):
		return _mats["talassor"]
	var d := {
		"pele": shader_mat("pele", {}),
		"espuma": shader_mat("espuma", {}),
		"ouro": shader_mat("metal_nobre", {}),
		"bronze": shader_mat("metal_nobre", {"cor": Color(0.55, 0.38, 0.2), "rugos": 0.3, "emissao": 0.04, "patina_qtd": 1.0}),
		"coral": shader_mat("metal_nobre", {"cor": Color(0.95, 0.32, 0.26), "metal": 0.1, "rugos": 0.5, "emissao": 0.25, "patina_qtd": 0.3, "cor_patina": Color(0.35, 0.06, 0.08)}),
		"escamas": shader_mat("escamas", {"geometrico": true}),
		"olho": brilho(Color(0.65, 1.0, 1.0), 3.6),
		"barbatana": shader_mat("membrana", {}),
		"capa": shader_mat("tecido", {"largura": 0.7, "onda": 0.5}),
		"faixa": shader_mat("tecido", {"largura": 0.46, "onda": 0.3, "emblema": true}),
	}
	_mats["talassor"] = d
	return d


## TALASSOR, O REI DOS MARES — imperador-titã de Nerídia. Usa a escultura em
## alta resolução (modelos3d/talassor.glb); sem o arquivo, cai na versão
## procedural. Pontos fracos: a forquilha do tridente, a esfera d'água da mão
## esquerda e as duas gemas das ombreiras. Núcleo: a Pérola dos Abismos.
static func chefe_rei_mar() -> Node3D:
	var hi := malhas_glb(TALASSOR_GLB)
	if not hi.has("cabeca__pele"):
		return _chefe_rei_mar_procedural()
	var r := Node3D.new()
	var mats := _mats_talassor()
	var energia := brilho(Color(0.3, 0.9, 1.0), 4.2)
	var joia := brilho(Color(0.2, 1.0, 0.75), 1.5)
	var joia_coroa := mat(Color(0.15, 0.9, 0.7), 0.3, 0.05, Color(0.2, 1.0, 0.75), 1.1)
	var mechas: Array = []
	var giros: Array = []
	var arcos: Array = []
	var fracos: Array = []

	# ---------------- tronco (respira) + capa + Pérola dos Abismos + gemas
	var tronco := pivo(r)
	_encaixar(tronco, hi, "tronco", mats)
	var perola := pivo(tronco, Vector3(0, 0.9, -4.9))
	parte(perola, esfera(48), mat(Color(0.85, 0.93, 0.98), 0.15, 0.08, Color(0.55, 0.9, 1.0), 1.3), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 2.8)
	var escudo := _escudo(perola, Vector3.ZERO, 2.9, Color(0.4, 0.95, 1.0))
	for lado in [-1.0, 1.0]:
		var gema := pivo(tronco, Vector3(7.7 * lado, 5.5, -3.0))
		parte_base(gema, Escultor.gema(10), joia, Vector3(0, 0, -0.1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3.ONE * 0.95)
		fracos.append({"no": gema, "raio": 1.8, "hp": 30.0})

	# ---------------- cabeça (segue o jogador com o olhar)
	var cabeca := pivo(r, Vector3(0, 8.8, 0.2))
	_encaixar(cabeca, hi, "cabeca", mats)
	parte_base(cabeca, Escultor.gema(12), joia_coroa, Vector3(0, 4.18, -2.95), Vector3(0, 0.05, -1), Vector3(1, 0, 0), Vector3.ONE * 0.42)

	# ---------------- braço direito com o tridente (postura de lança)
	var bd := _braco_esculpido(r, 1.0, hi, mats, joia, Vector3(0.3, 0, 0.25), 1.3)
	var b_dir: Basis = (bd[0] as Node3D).basis * (bd[1] as Node3D).basis
	var punho := pivo(bd[2])
	punho.basis = b_dir.inverse()
	var tridente := pivo(punho)
	tridente.basis = Basis.from_euler(Vector3(0.12, 0.18, 0))
	_encaixar(tridente, hi, "punho", mats)
	_encaixar(tridente, hi, "tridente", mats)
	var ponta := pivo(tridente, Vector3(0, 0, -19.0))
	_encaixar(ponta, hi, "ponta", mats)
	parte(ponta, esfera(32), energia, Vector3(0, 0, -1.6), Vector3.ZERO, Vector3.ONE * 1.7)
	for s in [-1.0, 1.0]:
		for k in 2:
			var arco := parte_dir(ponta, cilindro(0.5, 6), energia, Vector3(1.9 * s, 0.3 - k * 0.6, -3.2 - k * 1.6), Vector3(1.0 * s, 0.25 - k * 0.5, -0.5), Vector3(0.12, 3.6, 0.12))
			arcos.append(arco)
	fracos.append({"no": ponta, "raio": 2.6, "hp": 40.0})

	# ---------------- braço esquerdo com a esfera d'água
	var be := _braco_esculpido(r, -1.0, hi, mats, joia, Vector3(0.95, 0, -0.08), 0.6)
	var b_esq: Basis = (be[0] as Node3D).basis * (be[1] as Node3D).basis
	var palma := pivo(be[2])
	palma.basis = b_esq.inverse()
	_encaixar(palma, hi, "palma", mats)
	var orbe := pivo(palma, Vector3(0, 3.1, 0))
	parte(orbe, esfera(48), vidro(Color(0.3, 0.8, 1.0), 0.3), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 3.6)
	parte(orbe, esfera(32), brilho(Color(0.4, 0.95, 1.0), 3.0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 1.3)
	var giro_orbe := pivo(orbe)
	parte(giro_orbe, toro(0.06, 64), energia, Vector3.ZERO, Vector3(70, 0, 0), Vector3.ONE * 2.6)
	parte(giro_orbe, toro(0.06, 64), energia, Vector3.ZERO, Vector3(-30, 60, 0), Vector3.ONE * 2.9)
	giros.append([giro_orbe, Vector3(0.3, 1.0, 0.2).normalized(), 2.6])
	fracos.append({"no": orbe, "raio": 2.1, "hp": 34.0})

	# ---------------- quadril e cauda de peixe articulada
	var quadril := pivo(r, Vector3(0, -8.0, 0.4))
	_encaixar(quadril, hi, "quadril", mats)
	var seg_pai: Node3D = quadril
	var segs: Array = []
	for i in 8:
		var sg := pivo(seg_pai, Vector3(0, -2.2 if i == 0 else -3.6, 0))
		var base_x := -0.12 - i * 0.03
		sg.rotation.x = base_x
		_encaixar(sg, hi, "cauda%d" % i, mats)
		segs.append([sg, float(i), base_x])
		seg_pai = sg
	var cauda_fim := pivo(seg_pai, Vector3(0, -3.6, 0))
	_encaixar(cauda_fim, hi, "cauda_fim", mats)
	segs.append([cauda_fim, 8.0, -0.2])

	# ---------------- bolhas e luz própria
	var bolhas := Efeitos.ambiente_particulas(Color(0.75, 0.95, 1.0, 0.6), 160, Vector3(16, 22, 10), 0.22, Vector3(0, 4.0, 0))
	bolhas.position = Vector3(0, -6, 0)
	r.add_child(bolhas)
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.35, 0.85, 1.0)
	luz.light_energy = 3.0
	luz.omni_range = 60.0
	luz.position = Vector3(0, 4.0, -14.0)
	r.add_child(luz)

	r.set_meta("anim_cabelos", mechas)
	r.set_meta("anim_cauda_seg", segs)
	r.set_meta("anim_giros", giros)
	r.set_meta("anim_respira", tronco)
	r.set_meta("anim_cabeca", cabeca)
	r.set_meta("anim_braco_dir", [bd[0], bd[1], (bd[0] as Node3D).rotation, (bd[1] as Node3D).rotation.x])
	r.set_meta("anim_braco_esq", [be[0], be[1], (be[0] as Node3D).rotation, (be[1] as Node3D).rotation.x])
	r.set_meta("anim_pisca", arcos)
	r.set_meta("anim_luz", luz)
	r.set_meta("ponta_tridente", ponta)
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": perola, "raio": 2.4, "hp": 120.0})
	r.set_meta("escudo", escudo)
	return r


static func _braco_esculpido(pai: Node3D, lado: float, hi: Dictionary, mats: Dictionary, joia: Material, rot_o: Vector3, rot_c: float) -> Array:
	var s := "d" if lado > 0.0 else "e"
	var ombro := pivo(pai, Vector3(7.3 * lado, 3.4, 0.4))
	ombro.rotation = rot_o
	_encaixar(ombro, hi, "ombro_" + s, mats)
	var cotovelo := pivo(ombro, Vector3(0, -6.6, 0))
	cotovelo.rotation.x = rot_c
	_encaixar(cotovelo, hi, "cotovelo_" + s, mats)
	parte_base(cotovelo, Escultor.gema(8), joia, Vector3(0, -4.9, -1.75), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3.ONE * 0.42)
	var mao := pivo(cotovelo, Vector3(0, -6.6, 0))
	return [ombro, cotovelo, mao]


## Versão procedural do Talassor (reserva, se o .glb esculpido faltar).
static func _chefe_rei_mar_procedural() -> Node3D:
	var r := Node3D.new()
	var pele := shader_mat("pele", {})
	var escamas := shader_mat("escamas", {"repeticao": Vector2(18.0, 3.0)})
	var escamas_q := shader_mat("escamas", {"repeticao": Vector2(30.0, 10.0)})
	var ouro := mat(Color(1.0, 0.8, 0.36), 1.0, 0.2, Color(1.0, 0.72, 0.28), 0.5)
	var bronze := mat(Color(0.62, 0.45, 0.22), 1.0, 0.3)
	var espuma: StandardMaterial3D = mat(Color(0.78, 0.94, 0.97), 0.0, 0.5, Color(0.3, 0.85, 1.0), 0.3).duplicate()
	espuma.rim_enabled = true
	espuma.rim = 0.7
	espuma.rim_tint = 0.4
	var olho := brilho(Color(0.65, 1.0, 1.0), 6.0)
	var energia := brilho(Color(0.3, 0.9, 1.0), 4.2)
	var barbatana := vidro(Color(0.25, 0.85, 0.9), 0.55)
	var coral := mat(Color(1.0, 0.36, 0.3), 0.1, 0.55, Color(1.0, 0.3, 0.25), 0.6)
	var alga := mat(Color(0.05, 0.24, 0.12), 0.0, 0.7, Color(0.1, 0.5, 0.2), 0.25)
	var joia_verde := brilho(Color(0.2, 1.0, 0.75), 2.8)
	var mechas: Array = []
	var giros: Array = []
	var arcos: Array = []
	var fracos: Array = []

	# ---------------- tronco (respira)
	var tronco := pivo(r)
	parte(tronco, _rm_malha("torso"), pele, Vector3(0, 0.6, 0.6))
	parte(tronco, _rm_malha("pescoco"), pele, Vector3(0, 7.6, 0.6))
	# espinhos dorsais (barbatanas de raios)
	for k in 5:
		parte_base(tronco, _rm_malha("aleta"), barbatana, Vector3(0, 5.2 - k * 2.4, 4.4 - k * 0.15), Vector3(0, 0.45, 1.0), Vector3(1, 0, 0), Vector3(1, 1.5 - k * 0.12, 1.2))
	# colar (torque) de ouro na base do pescoço
	parte(tronco, toro(0.07, 96), ouro, Vector3(0, 6.6, 0.4), Vector3(-14, 0, 0), Vector3(6.2, 6.2, 5.6))
	# cinturão com frisos e joias
	parte(tronco, cilindro(0.5, 96), ouro, Vector3(0, -6.9, 0.2), Vector3.ZERO, Vector3(10.4, 1.5, 7.8))
	parte(tronco, toro(0.03, 96), ouro, Vector3(0, -6.15, 0.2), Vector3.ZERO, Vector3(10.7, 10.7, 8.1))
	parte(tronco, toro(0.03, 96), ouro, Vector3(0, -7.65, 0.2), Vector3.ZERO, Vector3(10.7, 10.7, 8.1))
	for i in 8:
		var a := TAU * i / 8.0
		var fora := Vector3(sin(a), 0, -cos(a))
		var pos := Vector3(sin(a) * 5.3, -6.9, 0.2 - cos(a) * 4.0)
		parte_base(tronco, Escultor.gema(8), coral if i % 2 == 0 else joia_verde, pos, fora, Vector3.UP, Vector3.ONE * 0.75)
	# Pérola dos Abismos (núcleo, protegida pelo escudo na primeira fase)
	var perola := pivo(tronco, Vector3(0, 0.9, -4.9))
	parte(perola, esfera(48), brilho(Color(0.8, 0.95, 1.0), 2.3), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 2.8)
	parte(perola, _rm_malha("engaste"), ouro, Vector3(0, 0, 0.9), Vector3(-90, 0, 0))
	parte(perola, toro(0.12, 64), ouro, Vector3(0, 0, 0.2), Vector3(90, 0, 0), Vector3.ONE * 3.4)
	for i in 6:
		var a := TAU * i / 6.0 + PI / 6.0
		var radial := Vector3(cos(a), sin(a), 0)
		parte_base(perola, Escultor.lamina(0.7, 0.3, 1.2, 0.0), ouro, radial * 1.9 + Vector3(0, 0, 0.1), -radial + Vector3(0, 0, -0.5), Vector3(-sin(a), cos(a), 0), Vector3.ONE)
	var escudo := _escudo(perola, Vector3.ZERO, 2.9, Color(0.4, 0.95, 1.0))
	# ombreiras de concha + gemas (pontos fracos)
	for lado in [-1.0, 1.0]:
		var ombreira := pivo(tronco, Vector3(7.0 * lado, 5.2, 0.3))
		ombreira.rotation.z = -0.32 * lado
		parte(ombreira, _rm_malha("concha"), ouro, Vector3(0, 0.1, 0))
		parte(ombreira, toro(0.05, 96), ouro, Vector3(0, -0.15, 0), Vector3.ZERO, Vector3(7.2, 7.2, 7.4))
		for k in 3:
			var z := -1.6 + k * 1.6
			parte_base(ombreira, Escultor.lamina(0.9, 0.35, 2.8 - absf(z) * 0.4, 0.06 * lado), ouro, Vector3(0.6 * lado, 1.6 - absf(z) * 0.2, z), Vector3(0.55 * lado, 1.0, z * 0.1), Vector3(0, 0, 1))
		parte_dir(ombreira, Escultor.fuso(0.5, 1.0, 0.15), coral, Vector3(-0.9 * lado, 2.0, 1.6), Vector3(-0.3 * lado, 1.0, 0.4), Vector3(0.5, 2.4, 0.5))
		var gema := pivo(tronco, Vector3(7.7 * lado, 5.5, -3.0))
		parte_base(gema, Escultor.gema(10), joia_verde, Vector3.ZERO, Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3.ONE * 1.25)
		parte(gema, toro(0.16, 48), ouro, Vector3(0, 0, 0.25), Vector3(90, 0, 0), Vector3.ONE * 2.6)
		fracos.append({"no": gema, "raio": 1.8, "hp": 30.0})

	# ---------------- cabeça (segue o jogador com o olhar)
	var cabeca := pivo(r, Vector3(0, 8.8, 0.2))
	var c_cab := Vector3(0, 1.6, 0)
	parte(cabeca, _rm_malha("cabeca"), pele, c_cab)
	parte(cabeca, _rm_malha("cabelo"), espuma, Vector3(0, 1.95, 0.45))
	var barba := parte(cabeca, _rm_malha("barba"), espuma, Vector3(0, -1.95, -1.75), Vector3(22, 0, 0))
	barba.name = "Barba"
	for lado in [-1.0, 1.0]:
		# olhos acesos, enviesados (cenho de fúria), no fundo das órbitas
		var p_olho := c_cab + _rm_sup("cabeca", Vector3(0.33 * lado, 0.12, -0.93))
		parte(cabeca, esfera(20), olho, p_olho + Vector3(0, 0, 0.02), Vector3(0, 0, 12 * lado), Vector3(0.66, 0.24, 0.3))
		# sobrancelhas de espuma (grossas, descendo para o centro)
		var p_sob := c_cab + _rm_sup("cabeca", Vector3(0.3 * lado, 0.29, -0.92))
		parte_base(cabeca, Escultor.fuso(0.5, 1.0, 0.1), espuma, p_sob + Vector3(0, 0.04, -0.1), Vector3(lado, 0.42, 0.28), Vector3(0, 0.3, -1), Vector3(0.42, 1.75, 0.3))
		# bigode
		var p_big := c_cab + _rm_sup("cabeca", Vector3(0.14 * lado, -0.33, -0.97))
		parte_base(cabeca, Escultor.fuso(0.5, 1.0, 0.08), espuma, p_big + Vector3(0.25 * lado, -0.35, -0.12), Vector3(0.75 * lado, -1.0, -0.15), Vector3(0, 0, -1), Vector3(0.5, 2.3, 0.42))
		# barbatanas-orelha
		parte_base(cabeca, _rm_malha("aleta"), barbatana, Vector3(2.15 * lado, 2.2, 1.0), Vector3(0.55 * lado, 0.6, 0.65), Vector3(lado, -0.3, 0.2), Vector3(1, 1.5, 1.05))
	# pontas soltas da barba e cabelos longos flutuando na corrente
	for i in 5:
		var k := (i - 2) / 2.0
		_mecha(cabeca, Vector3(k * 0.7, -3.4 + absf(k) * 0.6, -2.4 + absf(k) * 0.3), Vector3(k * 0.25, -1.0, -0.5), 3, 1.5 - absf(k) * 0.3, 0.75, espuma, mechas, i * 0.7, 0.12)
	for i in 11:
		var a := deg_to_rad(-110.0 + i * 22.0)
		var pos := Vector3(sin(a) * 2.0, 2.4 + cos(a) * 1.3, 2.0 + cos(a) * 0.4)
		_mecha(cabeca, pos, Vector3(sin(a) * 0.5, -0.55, 1.0), 4, 2.5, 1.05, espuma, mechas, i * 0.45, 0.16)
	# coroa de ouro e coral
	var coroa := pivo(cabeca, Vector3(0, 3.35, 0.3))
	coroa.rotation_degrees.x = -8.0
	parte(coroa, cilindro(0.55, 96), ouro, Vector3.ZERO, Vector3.ZERO, Vector3(4.5, 1.1, 4.9))
	parte(coroa, toro(0.03, 96), ouro, Vector3(0, -0.55, 0), Vector3.ZERO, Vector3(4.65, 4.65, 5.05))
	parte(coroa, toro(0.03, 96), ouro, Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(5.1, 5.1, 5.5))
	for i in 9:
		var a := deg_to_rad(-100.0 + i * 25.0)
		var h := 1.8 + (1.0 - absf(a) / deg_to_rad(100.0)) * 2.4
		var base := Vector3(sin(a) * 2.45, 0.45, -cos(a) * 2.66)
		parte_base(coroa, Escultor.lamina(0.85, 0.32, h), ouro, base, Vector3(sin(a) * 0.22, 1.0, -cos(a) * 0.22), Vector3(cos(a), 0, sin(a)))
	for i in 4:
		var a := deg_to_rad(-75.0 + i * 50.0)
		var base := Vector3(sin(a) * 2.5, 0.6, -cos(a) * 2.7)
		parte_dir(coroa, Escultor.fuso(0.5, 1.0, 0.12), coral, base + Vector3(0, 0.9, 0), Vector3(sin(a) * 0.8, 1.0, 0.2), Vector3(0.38, 2.0, 0.38))
		parte_dir(coroa, Escultor.fuso(0.5, 1.0, 0.12), coral, base + Vector3(0, 0.7, 0), Vector3(-sin(a) * 0.6, 1.0, -0.3), Vector3(0.3, 1.4, 0.3))
	parte_base(coroa, Escultor.gema(12), joia_verde, Vector3(0, 0.1, -2.75), Vector3(0, 0.15, -1), Vector3(1, 0, 0), Vector3.ONE * 0.75)

	# ---------------- braço direito com o tridente (postura de lança)
	var bd := _braco_tita(r, 1.0, pele, ouro, barbatana, Vector3(0.3, 0, 0.25), 1.3)
	var b_dir: Basis = (bd[0] as Node3D).basis * (bd[1] as Node3D).basis
	var punho := pivo(bd[2])
	punho.basis = b_dir.inverse()
	var tridente := pivo(punho)
	tridente.basis = Basis.from_euler(Vector3(0.12, 0.18, 0))
	# punho fechado em volta da haste (dedos = cápsulas)
	parte(tridente, _rm_malha("punho"), pele, Vector3(0.75, 0.05, 0))
	for f in 4:
		var z := -1.15 + f * 0.77
		var rr := 0.4 if f < 3 else 0.34
		osso(tridente, Vector3(0.95, 0.9, z), Vector3(-0.35, 1.0, z), rr, pele)
		osso(tridente, Vector3(-0.35, 1.0, z), Vector3(-0.85, 0.0, z), rr * 0.95, pele)
		osso(tridente, Vector3(-0.85, 0.0, z), Vector3(-0.3, -0.7, z), rr * 0.9, pele)
	osso(tridente, Vector3(0.6, -0.9, -1.0), Vector3(-0.2, -0.85, -1.7), 0.45, pele)
	parte(tridente, cilindro(0.5, 24), bronze, Vector3(0, 0, -3.0), Vector3(90, 0, 0), Vector3(0.8, 30.0, 0.8))
	for z in [-1.9, 1.9, -16.5]:
		parte(tridente, cilindro(0.5, 32), ouro, Vector3(0, 0, z), Vector3(90, 0, 0), Vector3(1.2, 0.7 if z > -10.0 else 1.6, 1.2))
	for k in 5:
		parte(tridente, toro(0.2, 32), ouro, Vector3(0, 0, -6.0 - k * 2.0), Vector3(90, 0, 0), Vector3.ONE * 1.0)
	parte_base(tridente, Escultor.lamina(1.3, 1.0, 2.2), ouro, Vector3(0, 0, 11.9), Vector3(0, 0, 1), Vector3(1, 0, 0))
	parte(tridente, esfera(16), energia, Vector3(0, 0, 11.6), Vector3.ZERO, Vector3.ONE * 0.9)
	var ponta := pivo(tridente, Vector3(0, 0, -19.0))
	# travessa: dois braços de ouro afinando para fora, com a joia no meio
	for s in [-1.0, 1.0]:
		parte_dir(ponta, Escultor.fuso(0.5, 1.0, 0.55), ouro, Vector3(2.0 * s, 0, 0.4), Vector3(s, 0, 0), Vector3(1.0, 4.4, 1.0))
	parte(ponta, esfera(32), ouro, Vector3(0, 0, 0.7), Vector3.ZERO, Vector3(2.6, 1.9, 2.2))
	parte(ponta, cilindro(0.5, 24), ouro, Vector3(0, 0, -3.6), Vector3(90, 0, 0), Vector3(0.8, 7.5, 0.8))
	parte_base(ponta, Escultor.lamina(1.9, 0.7, 3.6), ouro, Vector3(0, 0, -7.0), Vector3(0, 0, -1), Vector3(1, 0, 0))
	parte(ponta, esfera(24), energia, Vector3(0, 0, -1.6), Vector3.ZERO, Vector3.ONE * 2.0)
	for s in [-1.0, 1.0]:
		parte(ponta, cilindro(0.5, 24), ouro, Vector3(3.75 * s, 0, -3.0), Vector3(90, 0, 0), Vector3(0.75, 6.8, 0.75))
		parte(ponta, esfera(24), ouro, Vector3(3.75 * s, 0, 0.4), Vector3.ZERO, Vector3.ONE * 0.95)
		parte_base(ponta, Escultor.lamina(1.6, 0.6, 3.1, -0.12 * s), ouro, Vector3(3.75 * s, 0, -6.3), Vector3(0, 0, -1), Vector3(1, 0, 0))
		# farpas voltadas para trás
		parte_base(ponta, Escultor.lamina(0.6, 0.3, 1.6), ouro, Vector3(4.1 * s, 0, -6.0), Vector3(0.7 * s, 0, 1.0), Vector3(1, 0, 0))
		parte_base(ponta, Escultor.lamina(0.55, 0.28, 1.4), ouro, Vector3(0.38 * s, 0, -6.9), Vector3(0.7 * s, 0, 1.0), Vector3(1, 0, 0))
		# arcos elétricos entre os dentes
		for k in 2:
			var arco := parte_dir(ponta, cilindro(0.5, 6), energia, Vector3(1.9 * s, 0.3 - k * 0.6, -3.2 - k * 1.6), Vector3(1.0 * s, 0.25 - k * 0.5, -0.5), Vector3(0.14, 3.6, 0.14))
			arcos.append(arco)
	fracos.append({"no": ponta, "raio": 2.6, "hp": 40.0})

	# ---------------- braço esquerdo com a esfera d'água
	var be := _braco_tita(r, -1.0, pele, ouro, barbatana, Vector3(0.95, 0, -0.08), 0.6)
	var b_esq: Basis = (be[0] as Node3D).basis * (be[1] as Node3D).basis
	var palma := pivo(be[2])
	palma.basis = b_esq.inverse()
	parte(palma, _rm_malha("palma"), pele)
	for f in 4:
		var x := -1.05 + f * 0.7
		var rr := 0.3 if f == 0 else 0.36
		var a := Vector3(x, 0.25, -1.45)
		var b := Vector3(x * 1.05, 0.95, -2.15)
		var c := Vector3(x * 1.08, 1.95, -2.25)
		osso(palma, a, b, rr, pele)
		osso(palma, b, c, rr * 0.92, pele)
	osso(palma, Vector3(1.3, 0.2, -0.4), Vector3(2.0, 0.9, -1.0), 0.44, pele)
	osso(palma, Vector3(2.0, 0.9, -1.0), Vector3(2.05, 1.8, -1.35), 0.4, pele)
	var orbe := pivo(palma, Vector3(0, 3.1, 0))
	parte(orbe, esfera(48), vidro(Color(0.3, 0.8, 1.0), 0.35), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 3.6)
	parte(orbe, esfera(32), brilho(Color(0.4, 0.95, 1.0), 3.2), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 1.4)
	var giro_orbe := pivo(orbe)
	parte(giro_orbe, toro(0.08, 64), energia, Vector3.ZERO, Vector3(70, 0, 0), Vector3.ONE * 2.6)
	parte(giro_orbe, toro(0.08, 64), energia, Vector3.ZERO, Vector3(-30, 60, 0), Vector3.ONE * 2.9)
	giros.append([giro_orbe, Vector3(0.3, 1.0, 0.2).normalized(), 2.6])
	fracos.append({"no": orbe, "raio": 2.1, "hp": 34.0})

	# ---------------- quadril, saiote de lâminas e cauda de peixe articulada
	var quadril := pivo(r, Vector3(0, -8.0, 0.4))
	parte(quadril, _rm_malha("quadril"), escamas_q, Vector3(0, -0.2, 0))
	for i in 14:
		var a := TAU * i / 14.0
		var fora := Vector3(sin(a), 0, -cos(a))
		var base := Vector3(sin(a) * 4.7, 1.1, -cos(a) * 3.7)
		parte_base(quadril, Escultor.lamina(1.7, 0.35, 3.0), ouro if i % 2 == 0 else coral, base, Vector3(0, -1, 0) + fora * 0.38, Vector3(cos(a), 0, sin(a)))
	var seg_pai: Node3D = quadril
	var raio := 3.8
	var segs: Array = []
	for i in 8:
		var sg := pivo(seg_pai, Vector3(0, -2.2 if i == 0 else -3.6, 0))
		var base_x := -0.12 - i * 0.03
		sg.rotation.x = base_x
		parte(sg, esfera(32), escamas, Vector3.ZERO, Vector3.ZERO, Vector3(raio * 2.0, raio * 2.0, raio * 1.8))
		parte(sg, Escultor.cilindro_afunilado(0.86, 32), escamas, Vector3(0, -1.8, 0), Vector3.ZERO, Vector3(raio * 2.0, 3.6, raio * 1.8))
		parte(sg, _rm_malha("placa"), ouro, Vector3(0, -1.9, -raio * 0.72), Vector3(-8, 0, 0), Vector3(raio * 0.62, 1.75, raio * 0.42))
		parte_base(sg, _rm_malha("aleta"), barbatana, Vector3(0, -1.4, raio * 0.85 + 0.6), Vector3(0, 0.55, 1.0), Vector3(1, 0, 0), Vector3(1, raio * 0.32, 1.1))
		segs.append([sg, float(i), base_x])
		seg_pai = sg
		raio *= 0.86
	var cauda_fim := pivo(seg_pai, Vector3(0, -3.6, 0))
	parte(cauda_fim, esfera(32), escamas, Vector3.ZERO, Vector3.ZERO, Vector3(raio * 2.0, raio * 2.0, raio * 1.8))
	for lado in [-1.0, 1.0]:
		var d := Vector3(0.85 * lado, -0.75, 0.0)
		parte_base(cauda_fim, _rm_malha("aleta"), barbatana, d.normalized() * 3.6, d, Vector3(0, 0, 1), Vector3(1.2, 3.8, 2.6))
	segs.append([cauda_fim, 8.0, -0.2])

	# ---------------- redemoinho, bolhas e luz própria
	var redemoinho := pivo(r, Vector3(0, -15.0, 2.0))
	for k in 3:
		parte(redemoinho, toro(0.05, 64), vidro(Color(0.5, 0.9, 1.0), 0.22), Vector3(0, -k * 2.6, 0), Vector3(0, k * 40, 0), Vector3.ONE * (14.0 - k * 3.5))
	giros.append([redemoinho, Vector3.UP, 1.4])
	var bolhas := Efeitos.ambiente_particulas(Color(0.75, 0.95, 1.0, 0.6), 160, Vector3(16, 22, 10), 0.22, Vector3(0, 4.0, 0))
	bolhas.position = Vector3(0, -6, 0)
	r.add_child(bolhas)
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.35, 0.85, 1.0)
	luz.light_energy = 4.0
	luz.omni_range = 60.0
	luz.position = Vector3(0, 4.0, -14.0)
	r.add_child(luz)

	r.set_meta("anim_cabelos", mechas)
	r.set_meta("anim_cauda_seg", segs)
	r.set_meta("anim_giros", giros)
	r.set_meta("anim_respira", tronco)
	r.set_meta("anim_cabeca", cabeca)
	r.set_meta("anim_braco_dir", [bd[0], bd[1], (bd[0] as Node3D).rotation, (bd[1] as Node3D).rotation.x])
	r.set_meta("anim_braco_esq", [be[0], be[1], (be[0] as Node3D).rotation, (be[1] as Node3D).rotation.x])
	r.set_meta("anim_pisca", arcos)
	r.set_meta("anim_luz", luz)
	r.set_meta("ponta_tridente", ponta)
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": perola, "raio": 2.4, "hp": 120.0})
	r.set_meta("escudo", escudo)
	return r


## O GRANDE SOLDADOR — imperador de Ferrum. Torso colossal de robô sobre
## propulsores; o núcleo é o visor da máscara de solda (com coroa imperial).
## Pontos fracos: os dois maçaricos e as duas chaminés-reator dos ombros.
static func chefe_soldador() -> Node3D:
	var hd: Variant = do_modulo("chefe", "soldador")
	if hd is Node3D:
		return hd
	var r := Node3D.new()
	var aco := mat(Color(0.3, 0.29, 0.28), 0.92, 0.32)
	var escuro := mat(Color(0.07, 0.07, 0.075), 0.85, 0.4)
	var amarelo := mat(Color(0.95, 0.6, 0.06), 0.55, 0.38)
	var ouro := mat(Color(1.0, 0.75, 0.2), 1.0, 0.2, Color(1.0, 0.55, 0.1), 0.25)
	var brasa := brilho(Color(1.0, 0.4, 0.06), 5.0)
	# tronco
	parte(r, cubo(), aco, Vector3(0, 0, 0), Vector3.ZERO, Vector3(14, 11, 9))
	parte(r, cubo(), escuro, Vector3(0, -6.5, 0.5), Vector3.ZERO, Vector3(10, 3, 7.5))
	parte(r, cubo(), amarelo, Vector3(0, 4.2, -4.55), Vector3.ZERO, Vector3(13, 0.6, 0.15))
	for i in 5:
		parte(r, cubo(), amarelo if i % 2 == 0 else escuro, Vector3(-5.0 + i * 2.5, -4.6, -4.55), Vector3(0, 0, 35), Vector3(1.2, 2.2, 0.12))
	# fornalha no peito (grade incandescente)
	parte(r, cubo(), escuro, Vector3(0, 0.5, -4.55), Vector3.ZERO, Vector3(7.0, 5.0, 0.2))
	for i in 6:
		parte(r, cubo(), brasa, Vector3(0, -1.5 + i * 0.8, -4.62), Vector3.ZERO, Vector3(6.4, 0.32, 0.05))
	# propulsores embaixo
	for x in [-3.5, 3.5]:
		parte(r, cilindro(0.35, 14), escuro, Vector3(x, -9.0, 0.5), Vector3.ZERO, Vector3(3.0, 2.6, 3.0))
		parte(r, cone(12), brilho(Color(1.0, 0.55, 0.15), 6.0), Vector3(x, -11.6, 0.5), Vector3(180, 0, 0), Vector3(2.2, 3.2, 2.2))
	# cabeça (máscara de solda) + coroa imperial
	parte(r, cubo(), escuro, Vector3(0, 6.2, 0.5), Vector3.ZERO, Vector3(3.5, 1.6, 3.5))
	var cabeca := pivo(r, Vector3(0, 9.4, 0))
	parte(cabeca, cubo(), aco, Vector3(0, 0, 0.3), Vector3.ZERO, Vector3(6.4, 5.0, 5.8))
	parte(cabeca, cubo(), escuro, Vector3(0, 0.4, -2.6), Vector3.ZERO, Vector3(5.2, 2.0, 0.8))
	for i in 7:
		var a := deg_to_rad(-60.0 + i * 20.0)
		parte(cabeca, cone(4), ouro, Vector3(sin(a) * 3.0, 3.4 + (0.6 if i == 3 else 0.0), cos(a) * 1.2), Vector3(0, 0, -rad_to_deg(a) * 0.3), Vector3(0.8, 2.2 + (1.0 if i == 3 else 0.0), 0.8))
	parte(cabeca, cubo(), ouro, Vector3(0, 2.6, 0.3), Vector3.ZERO, Vector3(6.6, 0.6, 6.0))
	parte(cabeca, esfera(12), brilho(Color(1.0, 0.1, 0.1), 5.0), Vector3(0, 4.3, -1.0), Vector3.ZERO, Vector3.ONE * 0.7)
	var visor := pivo(cabeca, Vector3(0, 0.4, -3.1))
	parte(visor, cubo(), brilho(Color(1.0, 0.12, 0.05), 6.0), Vector3.ZERO, Vector3.ZERO, Vector3(4.6, 1.3, 0.3))
	var escudo := _escudo(visor, Vector3(0, 0, 0.6), 3.3, Color(1.0, 0.55, 0.15))
	var fracos: Array = []
	var bracos: Array = []
	for lado in [-1.0, 1.0]:
		# ombreira com chaminé-reator (ponto fraco)
		parte(r, cubo(), aco, Vector3(8.5 * lado, 3.5, 0), Vector3(0, 0, -12 * lado), Vector3(4.5, 3.2, 6.5))
		parte(r, cubo(), amarelo, Vector3(8.5 * lado, 5.15, 0), Vector3(0, 0, -12 * lado), Vector3(4.6, 0.3, 6.6))
		var chamine := pivo(r, Vector3(8.8 * lado, 7.6, 1.2))
		parte(chamine, cilindro(0.42, 14), escuro, Vector3.ZERO, Vector3.ZERO, Vector3(2.2, 4.0, 2.2))
		parte(chamine, cilindro(0.5, 14), brasa, Vector3(0, 2.05, 0), Vector3.ZERO, Vector3(1.8, 0.2, 1.8))
		parte(chamine, toro(0.15), amarelo, Vector3(0, 0.6, 0), Vector3.ZERO, Vector3.ONE * 2.6)
		fracos.append({"no": chamine, "raio": 2.0, "hp": 34.0})
		# braço (ombro → antebraço → maçarico)
		var ombro := pivo(r, Vector3(9.2 * lado, 1.5, -0.5))
		parte(ombro, esfera(16), escuro, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 3.0)
		parte(ombro, cubo(), aco, Vector3(0.8 * lado, -3.6, -1.2), Vector3(-20, 0, 8 * lado), Vector3(2.4, 6.0, 2.4))
		var cotovelo := pivo(ombro, Vector3(1.4 * lado, -6.6, -2.4))
		parte(cotovelo, esfera(14), escuro, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 2.2)
		parte(cotovelo, cubo(), aco, Vector3(0, -0.6, -3.4), Vector3(-80, 0, 0), Vector3(2.2, 6.2, 2.2))
		parte(cotovelo, cubo(), amarelo, Vector3(0, 0.55, -3.4), Vector3(-80, 0, 0), Vector3(2.25, 1.0, 0.3))
		var macarico := pivo(cotovelo, Vector3(0, -1.2, -7.4))
		parte(macarico, cilindro(0.55, 12), escuro, Vector3.ZERO, Vector3(90, 0, 0), Vector3(1.6, 2.6, 1.6))
		parte(macarico, cone(12), brilho(Color(0.55, 0.85, 1.0), 9.0), Vector3(0, 0, -2.2), Vector3(-90, 0, 0), Vector3(1.0, 2.0, 1.0))
		parte(macarico, esfera(12), brilho(Color(0.85, 0.95, 1.0), 10.0), Vector3(0, 0, -1.4), Vector3.ZERO, Vector3.ONE * 1.1)
		fracos.append({"no": macarico, "raio": 1.9, "hp": 30.0})
		bracos.append([ombro, lado])
	r.set_meta("anim_bracos", bracos)
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": visor, "raio": 2.5, "hp": 110.0})
	r.set_meta("escudo", escudo)
	return r


# -----------------------------------------------------------------------------
#  ITENS
# -----------------------------------------------------------------------------
static func item(tipo: String) -> Node3D:
	var r := Node3D.new()
	match tipo:
		"escudo":
			parte(r, esfera(16), brilho(Color(0.3, 1.0, 0.45), 4.0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 1.0)
			parte(r, cubo(), brilho(Color(1, 1, 1), 3.0), Vector3(0, 0, -0.5), Vector3.ZERO, Vector3(0.6, 0.18, 0.05))
			parte(r, cubo(), brilho(Color(1, 1, 1), 3.0), Vector3(0, 0, -0.5), Vector3.ZERO, Vector3(0.18, 0.6, 0.05))
			parte(r, toro(0.08), brilho(Color(0.3, 1.0, 0.5), 3.0), Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 2.2)
		"laser":
			var oct := SphereMesh.new()
			oct.radius = 0.5
			oct.height = 1.0
			oct.radial_segments = 4
			oct.rings = 2
			parte(r, oct, brilho(Color(0.3, 0.6, 1.0), 4.0), Vector3.ZERO, Vector3.ZERO, Vector3(1.2, 2.0, 1.2))
			parte(r, toro(0.08), brilho(Color(0.4, 0.8, 1.0), 3.0), Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 2.4)
		"bomba":
			parte(r, esfera(16), brilho(Color(1.0, 0.25, 0.15), 3.5), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 1.2)
			parte(r, toro(0.1), brilho(Color(1.0, 0.7, 0.2), 3.0), Vector3.ZERO, Vector3(0, 0, 0), Vector3.ONE * 2.2)
			parte(r, toro(0.1), brilho(Color(1.0, 0.7, 0.2), 3.0), Vector3.ZERO, Vector3(0, 0, 90), Vector3.ONE * 2.2)
		"anel":
			parte(r, toro(0.08, 64), brilho(Color(1.0, 0.8, 0.25), 3.5), Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 7.0)
			parte(r, toro(0.04, 64), brilho(Color(1.0, 1.0, 0.7), 2.0, true), Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 7.8)
	desligar_sombras(r)
	return r


# -----------------------------------------------------------------------------
#  CENÁRIO
# -----------------------------------------------------------------------------
## Árvore gigante isolada (usada como obstáculo no caminho da Verdânia).
static func arvore_gigante(altura: float, raio: float) -> Node3D:
	var r := Node3D.new()
	var tronco := shader_mat("rocha", {"cor_a": Color(0.32, 0.22, 0.14), "cor_b": Color(0.14, 0.09, 0.06), "escala": 0.25, "musgo": 0.8, "cor_musgo": Color(0.15, 0.3, 0.08)})
	parte(r, cilindro(0.35, 16), tronco, Vector3(0, altura * 0.5, 0), Vector3.ZERO, Vector3(raio * 2.0, altura, raio * 2.0))
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		var d := Vector3(cos(a), -0.7, sin(a)).normalized()
		parte_dir(r, cone(8), tronco, Vector3(cos(a) * raio * 1.1, raio * 1.2, sin(a) * raio * 1.1), -d, Vector3(raio * 0.7, raio * 3.5, raio * 0.7))
	var copa := shader_mat("copa", {"cor_a": Color(0.06, 0.26, 0.05), "cor_b": Color(0.22, 0.48, 0.08)})
	parte(r, esfera(20), copa, Vector3(0, altura + raio * 2.0, 0), Vector3.ZERO, Vector3(raio * 9.0, raio * 4.5, raio * 9.0))
	for i in 4:
		var a := TAU * i / 4.0
		parte(r, esfera(16), copa, Vector3(cos(a) * raio * 3.0, altura + raio * 0.5, sin(a) * raio * 3.0), Vector3.ZERO, Vector3(raio * 5.0, raio * 2.8, raio * 5.0))
	# cipós
	var cipo := mat(Color(0.12, 0.3, 0.08), 0.0, 0.8)
	for i in 6:
		var a := TAU * i / 6.0
		var comprimento := altura * randf_range(0.25, 0.5)
		parte(r, cilindro(0.5, 5), cipo, Vector3(cos(a) * raio * 2.5, altura - comprimento * 0.5 + raio, sin(a) * raio * 2.5), Vector3.ZERO, Vector3(0.25, comprimento, 0.25))
	return r


static func naufragio() -> Node3D:
	var r := Node3D.new()
	var ferro := shader_mat("rocha", {"cor_a": Color(0.4, 0.25, 0.15), "cor_b": Color(0.15, 0.1, 0.08), "escala": 0.4, "musgo": 0.6, "cor_musgo": Color(0.1, 0.35, 0.3), "metalico": 0.5})
	parte(r, cubo(), ferro, Vector3(0, 3, 0), Vector3.ZERO, Vector3(9, 6, 40))
	parte(r, esfera(24), ferro, Vector3(0, 3, -20), Vector3.ZERO, Vector3(9, 6, 14))
	parte(r, cubo(), ferro, Vector3(0, 8, 6), Vector3.ZERO, Vector3(6, 5, 8))
	parte(r, cilindro(0.5, 12), ferro, Vector3(0, 13, 4), Vector3(0, 0, 8), Vector3(2.2, 9, 2.2))
	for i in 6:
		parte(r, cubo(), brilho(Color(0.2, 0.9, 0.8), 1.5), Vector3(4.55, 4.5, -12 + i * 4.5), Vector3.ZERO, Vector3(0.05, 0.9, 0.9))
	return r

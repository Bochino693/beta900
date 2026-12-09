class_name FaseSelva
extends FaseBase
## =============================================================================
##  VERDÂNIA — o Planeta Selvagem. Voo rasante por um cânion de árvores
##  gigantes com rio no fundo, névoa, pólen e muita vida: vespas, libélulas,
##  besouros, plantas carnívoras, bandos de aves... e o exército de robôs
##  mineradores que invadiu o planeta. Missão: abrir as jaulas e libertar os
##  Verdanos. Chefe: VESPA-RAINHA COLOSSAL, a imperatriz da Colmeia.
##
##  Cenário esculpido (ModelosSelva, modelos3d/selva.glb): cinco variantes de
##  árvores gigantes alienígenas (contrafortes, tronco torcido com caneluras e
##  casca em placas, galhos que bifurcam, copa em camadas de folhas recortadas,
##  fungos de prateleira acesos), troncos caídos, cipós com folhas, flores,
##  samambaias, capim, rochas partidas com estratos, penhascos, torres
##  treliçadas de mineração e bandos de aves. A floresta inteira é MultiMesh
##  em três níveis de detalhe (visibility_range); só as árvores do caminho
##  projetam sombra.
##
##  Fauna alienígena (FaunaSelva + ModelosFauna, modelos3d/fauna_selva.glb):
##  manadas pastando nas margens, saltadores, predadores, planadores e o
##  colosso na beira do cânion. Recebem tiros, mas não ferem a nave nem contam
##  como inimigos. Sem o .glb da fauna a fase roda igual, só sem os bichos.
##  --sem_fauna desliga a fauna (para comparar desempenho).
## =============================================================================

const NIVEL_RIO := -5.0
const CORES_FLOR := [
	Color(1.0, 0.25, 0.35), Color(1.0, 0.75, 0.1), Color(0.95, 0.4, 1.0),
	Color(1.0, 1.0, 0.85), Color(0.3, 0.7, 1.0), Color(1.0, 0.5, 0.15),
]
## Distâncias (m) de troca dos níveis de detalhe da floresta.
const LOD_PERTO := 115.0     # árvores perto do rio: detalhe total até aqui
const LOD_MEIO := 330.0      # nível do meio até aqui, depois o de longe
const LOD_ENCOSTA := 125.0   # árvores das encostas (mais longe do rio)
const BANDA_PERTO := 62.0    # |x| abaixo disso = grupo "perto"

var _mat_rocha_velha: ShaderMaterial
var _mat_metal: StandardMaterial3D
var _hd := false
## Vida selvagem (null sem o .glb da fauna).
var fauna: FaunaSelva = null
var _mat_relva: Material = null


func _tipos_para_aquecer() -> Array:
	var t := ["vespa", "libelula", "besouro", "planta", "esporo", "robo", "sentinela"]
	if ModelosSelva.tem_glb():
		t.append_array(["selva_aquecer"])
	return t


func _configurar_ambiente() -> void:
	tema = "selva"
	altura_trilho = 16.0
	# --selva_antiga: cenário antigo de primitivas (só para comparar desempenho)
	_hd = ModelosSelva.tem_glb() and not Game.args.has("selva_antiga")
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_dia", {
		"cor_zenite": Color(0.13, 0.47, 0.92), "cor_horizonte": Color(0.66, 0.88, 0.96),
		"cor_chao": Color(0.14, 0.24, 0.1), "cor_nuvem": Color(1.0, 0.98, 0.93), "cobertura": 0.42,
	})
	ceu.radiance_size = Sky.RADIANCE_SIZE_128
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ambiente.ambient_light_energy = 0.95
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.6, 0.78, 0.82)
	ambiente.fog_density = 0.0014  # neblina leve e azulada: ainda dá profundidade
	ambiente.fog_aerial_perspective = 0.35
	ambiente.fog_sky_affect = 0.2
	ambiente.volumetric_fog_density = 0.0028
	ambiente.volumetric_fog_albedo = Color(0.9, 0.95, 0.85)
	ambiente.volumetric_fog_anisotropy = 0.6
	ambiente.volumetric_fog_length = 160.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.set_meta("quer_ssr", true)
	ambiente.adjustment_enabled = true
	ambiente.adjustment_saturation = 1.22
	ambiente.adjustment_contrast = 1.05
	sol.light_color = Color(1.0, 0.9, 0.72)     # sol quente de manhã
	sol.light_energy = 1.85
	sol.rotation_degrees = Vector3(-38, 205, 0)
	sol.light_volumetric_fog_energy = 1.7  # raios de sol sem deixar a tela leitosa
	# chão: vale do rio entre paredões cobertos de floresta
	terreno = Terreno.new()
	terreno.configurar(
		{"t_base": 0.0, "t_amp": 0.95, "t_canyon_ini": 34.0, "t_canyon_fim": 95.0,
		"t_canyon_alt": 72.0, "t_vale": 11.0, "t_meandro": 26.0},
		{"cor_baixa": Color(0.32, 0.27, 0.16), "cor_media": Color(0.17, 0.32, 0.08),
		"cor_alta": Color(0.12, 0.27, 0.07), "cor_rocha": Color(0.34, 0.3, 0.24), "rugosidade": 0.95})
	add_child(terreno)
	# rio
	var rio := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(110, 1100)
	rio.mesh = pm
	rio.material_override = Shaders.material("rio", {"cor_funda": Color(0.02, 0.09, 0.07), "cor_rasa": Color(0.2, 0.42, 0.35)})
	rio.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rio.position = Vector3(0, NIVEL_RIO, 0)
	add_child(rio)
	seguir_trilho(rio, -420.0)
	# pólen e sementes no ar
	var polen := Efeitos.ambiente_particulas(Color(1.0, 0.95, 0.6, 0.7), 500, Vector3(40, 20, 70), 0.16, Vector3(0.2, -0.05, 0))
	polen.position = Vector3(0, 0, -50)
	trilho.add_child(polen)
	# pétalas coloridas e sementes-pluma flutuando (poucas e leves)
	var petalas := Efeitos.ambiente_particulas(Color(1.0, 0.5, 0.72, 0.9), int(140 * Game.densidade()) + 40,
		Vector3(44, 16, 70), 0.26, Vector3(0.35, -0.18, 0.05), false)
	petalas.position = Vector3(0, -2, -45)
	trilho.add_child(petalas)
	var plumas := Efeitos.ambiente_particulas(Color(0.75, 1.0, 0.95, 0.75), int(90 * Game.densidade()) + 20,
		Vector3(50, 22, 80), 0.12, Vector3(0.1, 0.06, 0.0))
	plumas.position = Vector3(0, 4, -55)
	trilho.add_child(plumas)
	# fauna alienígena (só com o .glb esculpido; sem ele a fase roda igual)
	if FaunaSelva.disponivel() and not Game.args.has("sem_fauna"):
		fauna = FaunaSelva.new()
		fauna.name = "Fauna"
		fauna.fase = self
		add_child(fauna)
	# reserva (sem o .glb esculpido): rochas antigas
	_mat_rocha_velha = Shaders.material("rocha", {"cor_a": Color(0.42, 0.38, 0.32), "cor_b": Color(0.18, 0.16, 0.13), "musgo": 0.9, "cor_musgo": Color(0.16, 0.34, 0.07), "escala": 0.35})
	_mat_metal = Modelos.mat(Color(0.5, 0.48, 0.42), 0.9, 0.35)


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(60.0, "Siga o rio pelo Cânion das Árvores Gigantes", UI.COR_SUCESSO)
	_onda(140.0, "vespa", "v", 5)
	_onda(280.0, "vespa", "linha", 6, {"y": 3.0})
	_aneis_ev(380.0, 5)
	_onda(480.0, "planta", "torres", 4)
	_texto(520.0, "Jaulas da Colmeia! Atire para libertar os Verdanos", UI.COR_SUCESSO)
	_capsula_ev(545.0, -5.0, 3.0)
	_onda(560.0, "vespa", "coluna", 6, {"x": -5.0})
	_texto(680.0, "Robôs mineradores invadiram Verdânia!", UI.COR_PERIGO)
	_onda(720.0, "robo", "andadores", 3)
	_item_ev(800.0, "laser", 0.0, 2.0)
	_onda(860.0, "libelula", "escolta", 3)
	_capsula_ev(960.0, 6.0, 0.0)
	_onda(1000.0, "esporo", "minas", 10)
	_onda(1120.0, "besouro", "kamikaze", 3)
	_onda(1200.0, "vespa", "circulo", 8)
	_onda(1320.0, "sentinela", "escolta", 3, {"y": 2.0})
	_capsula_ev(1380.0, -7.0, 2.0)
	_aneis_ev(1420.0, 6)
	_onda(1520.0, "robo", "andadores", 4)
	_onda(1580.0, "vespa", "cruzar", 5, {"lado": 1.0})
	_item_ev(1660.0, "escudo", 0.0, 0.0)
	_capsula_ev(1690.0, 3.0, 4.0)
	_onda(1720.0, "planta", "torres", 6)
	_onda(1840.0, "libelula", "escolta", 4, {"duracao": 11.0})
	_onda(1980.0, "besouro", "kamikaze", 4)
	_texto(2080.0, "Base de mineração robótica à frente", UI.COR_DESTAQUE)
	_onda(2150.0, "robo", "andadores", 5)
	_capsula_ev(2180.0, -4.0, -2.0)
	_capsula_ev(2210.0, 7.0, 3.0)
	_onda(2200.0, "sentinela", "escolta", 4)
	_item_ev(2300.0, "bomba", -3.0, 2.0)
	_onda(2380.0, "vespa", "v", 9)
	_onda(2500.0, "esporo", "minas", 14)
	_onda(2620.0, "vespa", "cruzar", 6, {"lado": -1.0})
	_capsula_ev(2680.0, 0.0, 5.0)
	_aneis_ev(2720.0, 7)
	_onda(2840.0, "robo", "andadores", 4)
	_onda(2900.0, "libelula", "escolta", 4)
	_item_ev(3000.0, "laser", 2.0, 0.0)
	_onda(3080.0, "besouro", "kamikaze", 5)
	_capsula_ev(3130.0, -6.0, 0.0)
	_onda(3180.0, "planta", "torres", 6)
	_texto(3260.0, "O zumbido fica mais alto...", UI.COR_PERIGO)
	_onda(3320.0, "vespa", "circulo", 10)
	_onda(3440.0, "sentinela", "escolta", 5, {"duracao": 12.0})
	_onda(3600.0, "robo", "andadores", 6)
	_onda(3700.0, "vespa", "linha", 8)
	_item_ev(3780.0, "escudo", 0.0, 2.0)
	_capsula_ev(3820.0, 5.0, -2.0)
	_capsula_ev(3840.0, -5.0, 3.0)
	_onda(3860.0, "besouro", "kamikaze", 4)
	_onda(3960.0, "esporo", "minas", 12)
	_onda(4080.0, "vespa", "v", 9, {"y": 3.0})
	_onda(4200.0, "libelula", "escolta", 4)
	_item_ev(4450.0, "escudo", 0.0, 0.0)
	_item_ev(4480.0, "bomba", 3.0, 2.0)


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "vespa"
	return c


## A bomba também assusta (e fere) os bichos por perto.
func explodir_bomba(pos: Vector3) -> void:
	super(pos)
	if fauna != null:
		fauna.explosao(pos)


# -----------------------------------------------------------------------------
#  MultiMesh com níveis de detalhe
# -----------------------------------------------------------------------------
## MultiMesh de uma malha do .glb visível entre "ini" e "fim" metros
## (medidos até o centro do grupo). custom = cor por instância no
## INSTANCE_CUSTOM (flores), sem material novo por instância.
func _mm(pai: Node3D, no: String, mat: Material, transforms: Array, ini: float, fim: float, sombra: bool = false,
		custom: Array = [], cards: bool = false) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var ms: Mesh = ModelosSelva.malha_cards(no) if cards else ModelosSelva.malha(no)
	if ms == null:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = not custom.is_empty()
	mm.mesh = ms
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, custom[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra and Game.sombras_ativas() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if ini > 0.0:
		mi.visibility_range_begin = ini
		mi.visibility_range_begin_margin = 10.0
	if fim > 0.0:
		mi.visibility_range_end = fim
		mi.visibility_range_end_margin = 10.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	pai.add_child(mi)
	return mi


## Grupo de árvores de uma variante em três níveis (perto / meio / longe).
func _floresta(raiz: Node3D, v: int, transforms: Array, limites: Array) -> void:
	var base := "arvore%d" % v
	var perto: float = limites[0]
	var meio: float = limites[1]
	if perto > 0.0:
		_mm(raiz, base + "__casca", ModelosSelva.material("casca_" + base), transforms, 0.0, perto)
		_mm(raiz, base + "__folha", ModelosSelva.material("folha_" + base), transforms, 0.0, perto, false, [], true)
	_mm(raiz, base + "_m__casca", ModelosSelva.material("casca_" + base + "_lod"), transforms, perto, meio)
	_mm(raiz, base + "_m__folha", ModelosSelva.material("folha_" + base + "_m"), transforms, perto, meio, false, [], true)
	_mm(raiz, base + "_l__casca", ModelosSelva.material("casca_" + base + "_lod"), transforms, meio, 0.0)
	_mm(raiz, base + "_l__folha", ModelosSelva.material("folha_" + base + "_l"), transforms, meio, 0.0, false, [], true)


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	if fauna != null:
		fauna.gerar_trecho(indice, z0, z1)
	if not _hd:
		_gerar_trecho_antigo(raiz, z0, z1, indice)
		return
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var zm := (z0 + z1) * 0.5
	var d := -z0
	# --- floresta: 3 das 5 variantes por trecho, em dois grupos (beira do rio / encostas)
	var vars := [0, 1, 2, 3, 4]
	for i in range(4, 0, -1):
		var j := r.randi() % (i + 1)
		var t: int = vars[i]
		vars[i] = vars[j]
		vars[j] = t
	var perto := [[], [], [], [], []]
	var longe := [[], [], [], [], []]
	for i in int(36 * dens) + 6:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(26.0, 170.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		var v: int = vars[r.randi() % 3]
		var s := r.randf_range(0.36, 0.8)
		var b := Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(s * r.randf_range(0.92, 1.08), s, s * r.randf_range(0.92, 1.08)))
		var tf := Transform3D(b, Vector3(x, chao - 0.6 * s, z))
		if fauna != null and fauna.sem_arvore(x, z):
			continue     # caminho do colosso (os sorteios já foram feitos: o resto não muda)
		if absf(x - terreno.centro_canion(z)) < BANDA_PERTO:
			(perto[v] as Array).append(tf)
		else:
			(longe[v] as Array).append(tf)
	# placa modesta: o detalhe total fica mais perto do rio (bem menos triângulos)
	var f_lod: float = [0.55, 0.7, 1.0, 1.15][Game.qualidade()]
	for v in 5:
		_floresta(raiz, v, perto[v], [LOD_PERTO * f_lod, LOD_MEIO * f_lod])
		_floresta(raiz, v, longe[v], [0.0, LOD_ENCOSTA * f_lod])
	# --- sub-bosque: samambaias, capim e flores
	_sub_bosque(raiz, r, z0, z1, dens)
	# --- relva viva e flores na beira do rio (gerador próprio: não muda o resto)
	_relva_rio(raiz, rng_trecho(indice + 50000), z0, z1, dens)
	# --- pedras partidas à beira do rio e afloramentos nas encostas
	_pedras(raiz, r, z0, z1, dens, indice)
	# --- bando de aves voando no alto (fauna de fundo)
	if indice % 5 == 2 and dens >= 0.7:
		_bando_aves(raiz, r, zm)
	# --- base robótica (marco da história) entre 2050 m e 2500 m
	if d > 2050.0 and d < 2500.0 and indice % 2 == 0:
		_estrutura_robotica(raiz, r, (-1.0 if indice % 4 == 0 else 1.0) * r.randf_range(22.0, 30.0), zm, false)
	# --- obstáculos
	if not trecho_livre_para_obstaculos(z0):
		return
	var sorteio := r.randf()
	if sorteio < 0.2:
		_arvore_no_caminho(raiz, r, r.randf_range(-12.0, 12.0), zm)
	elif sorteio < 0.3:
		_tronco_caido(raiz, r, zm)
	elif sorteio < 0.4:
		_cipos(raiz, r, zm)
	elif sorteio < 0.47 and d > 1500.0:
		_estrutura_robotica(raiz, r, r.randf_range(-10.0, 10.0), zm, true)
	elif sorteio < 0.53:
		_arvore_no_caminho(raiz, r, -8.0, z0 - 10.0)
		_arvore_no_caminho(raiz, r, 8.0, z0 - 36.0)


## Samambaias, capim e flores alienígenas (MultiMesh, sem sombra, somem a 210 m).
func _sub_bosque(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, dens: float) -> void:
	var samambaias := [[], []]
	var capim := [[], []]
	for i in int(70 * dens):
		var x := r.randf_range(-120.0, 120.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		if chao < NIVEL_RIO + 0.3:
			continue
		var b := Basis(Vector3.UP, r.randf() * TAU)
		if r.randf() < 0.45:
			var s := r.randf_range(1.3, 2.6)
			(samambaias[r.randi() % 2] as Array).append(Transform3D(b.scaled(Vector3.ONE * s), Vector3(x, chao - 0.15, z)))
		else:
			var s := r.randf_range(0.9, 1.8)
			(capim[r.randi() % 2] as Array).append(Transform3D(b.scaled(Vector3(s, s * r.randf_range(0.8, 1.3), s)), Vector3(x, chao - 0.1, z)))
	for v in 2:
		_mm(raiz, "samambaia%d__folha" % v, ModelosSelva.material("samambaia"), samambaias[v], 0.0, 210.0, false, [], true)
		_mm(raiz, "capim%d__folha" % v, ModelosSelva.material("capim"), capim[v], 0.0, 170.0)
	var flores := [[], [], []]
	var cores := [[], [], []]
	for i in int(36 * dens):
		var x := r.randf_range(-62.0, 62.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		if chao < NIVEL_RIO + 0.3:
			continue
		var v := r.randi() % 3
		var s := r.randf_range(0.8, 1.6)
		(flores[v] as Array).append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, chao - 0.05, z)))
		(cores[v] as Array).append(CORES_FLOR[r.randi() % CORES_FLOR.size()])
	for v in 3:
		_mm(raiz, "flor%d__planta" % v, ModelosSelva.material("flor"), flores[v], 0.0, 190.0, false, cores[v])


## Faixa de relva verde-viva e canteiros de flores nas margens do rio
## (MultiMesh barato, sem sombra, some a 140/160 m).
func _relva_rio(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, dens: float) -> void:
	if _mat_relva == null:
		var base := ModelosSelva.material("capim")
		_mat_relva = base.duplicate() if base != null else null
		if _mat_relva is ShaderMaterial:
			(_mat_relva as ShaderMaterial).set_shader_parameter("cor_base", Color(0.08, 0.3, 0.05))
			(_mat_relva as ShaderMaterial).set_shader_parameter("cor_ponta", Color(0.5, 0.86, 0.22))
	var relva := [[], []]
	for i in int(64 * dens) + 8:
		var z := r.randf_range(z1, z0)
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := terreno.centro_canion(z) + lado * r.randf_range(10.5, 40.0)
		var chao := terreno.altura(x, z)
		if chao < NIVEL_RIO + 0.25:
			continue
		var s := r.randf_range(1.1, 2.1)
		var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, s * r.randf_range(0.9, 1.4), s))
		(relva[r.randi() % 2] as Array).append(Transform3D(b, Vector3(x, chao - 0.12, z)))
	for v in 2:
		_mm(raiz, "capim%d__folha" % v, _mat_relva, relva[v], 0.0, 140.0)
	var flores := [[], [], []]
	var cores := [[], [], []]
	for i in int(20 * dens) + 4:
		# canteiros: 3 a 5 flores juntas da mesma cor
		var z := r.randf_range(z1, z0)
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := terreno.centro_canion(z) + lado * r.randf_range(11.0, 34.0)
		var cor: Color = CORES_FLOR[r.randi() % CORES_FLOR.size()]
		var v := r.randi() % 3
		for k in r.randi_range(3, 5):
			var px := x + r.randf_range(-1.8, 1.8)
			var pz := z + r.randf_range(-1.8, 1.8)
			var chao := terreno.altura(px, pz)
			if chao < NIVEL_RIO + 0.3:
				continue
			var s := r.randf_range(0.9, 1.7)
			(flores[v] as Array).append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s), Vector3(px, chao - 0.05, pz)))
			(cores[v] as Array).append(cor)
	for v in 3:
		_mm(raiz, "flor%d__planta" % v, ModelosSelva.material("flor"), flores[v], 0.0, 160.0, false, cores[v])


## Pedras partidas com estratos à beira do rio; afloramentos rochosos
## (penhascos) saindo das encostas do cânion.
func _pedras(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, dens: float, indice: int) -> void:
	var pedras := [[], [], [], []]
	for i in int(7 * dens) + 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(14.0, 60.0)
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(1.5, 5.5)
		var b := Basis(Vector3.UP, r.randf() * TAU) * Basis.from_euler(Vector3(r.randf_range(-0.15, 0.15), 0, r.randf_range(-0.15, 0.15)))
		(pedras[r.randi() % 4] as Array).append(Transform3D(b.scaled(Vector3(s, s * r.randf_range(0.75, 1.1), s)), Vector3(x, terreno.altura(x, z) - s * 0.15, z)))
	for v in 4:
		_mm(raiz, "rocha%d__pedra" % v, ModelosSelva.material("pedra"), pedras[v], 0.0, 380.0)
	if indice % 2 == 0:
		var pen := [[], []]
		for i in 2:
			var lado := -1.0 if r.randf() < 0.5 else 1.0
			var x := lado * r.randf_range(48.0, 82.0)
			var z := r.randf_range(z1, z0)
			var s := r.randf_range(9.0, 16.0)
			# de frente para o rio, encaixado na encosta
			var b := Basis(Vector3.UP, (PI * 0.5 if lado < 0.0 else -PI * 0.5) + r.randf_range(-0.4, 0.4))
			(pen[r.randi() % 2] as Array).append(Transform3D(b.scaled(Vector3(s, s * r.randf_range(0.8, 1.2), s)), Vector3(x, terreno.altura(x, z) - s * 0.25, z)))
		for v in 2:
			_mm(raiz, "penhasco%d__pedra" % v, ModelosSelva.material("penhasco"), pen[v], 0.0, 0.0)


## Árvore gigante plantada no meio do caminho (desvie do tronco).
func _arvore_no_caminho(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var chao := terreno.altura(x, z)
	var alt := altura_trilho + limite_y_max + r.randf_range(14.0, 26.0) - chao
	var raio := r.randf_range(2.2, 3.2)
	if not _hd:
		var velha := Modelos.arvore_gigante(alt, raio)
		criar_obstaculo(Vector3(x, chao, z), velha, [Obstaculo.cilindro(raio * 0.9, alt, Vector3(0, alt * 0.5, 0))], raiz)
		return
	var v: int = ModelosSelva.NO_CAMINHO[r.randi() % ModelosSelva.NO_CAMINHO.size()]
	var vis := ModelosSelva.arvore(v, Game.sombras_ativas())
	# altura: a copa começa acima da área de voo; largura: o tronco cobre o colisor
	var sy: float = alt / float(ModelosSelva.COPA_REF[v])
	var sxz: float = maxf(raio * 0.95 / float(ModelosSelva.RAIO_REF[v]), sy * 0.72)
	var pivo := Node3D.new()
	pivo.add_child(vis)
	vis.transform = Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(sxz, sy, sxz)), Vector3(0, -0.6 * sy, 0))
	criar_obstaculo(Vector3(x, chao, z), pivo, [Obstaculo.cilindro(raio * 0.9, alt, Vector3(0, alt * 0.5, 0))], raiz)


## Tronco caído atravessando o cânion: passe por cima ou por baixo.
func _tronco_caido(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var y := altura_trilho + (r.randf_range(-6.0, -2.5) if r.randf() < 0.5 else r.randf_range(2.5, 6.0))
	var raio := r.randf_range(1.8, 2.6)
	var comp := 90.0
	var ang := r.randf_range(-12.0, 12.0)
	var b := Basis(Vector3.UP, deg_to_rad(ang))
	var vis := Node3D.new()
	if _hd and ModelosSelva.malha("tronco_caido__casca") != null:
		# a peça tem 90 m ao longo de X e raio ~2,2 m; a ponta das raízes fica num lado sorteado
		var s := raio / 2.2
		var lado := 1.0 if r.randf() < 0.5 else -1.0
		var no := Node3D.new()
		no.transform = Transform3D(b * Basis(Vector3.UP, 0.0 if lado > 0.0 else PI) * Basis.from_scale(Vector3(1.0, s, s)), Vector3.ZERO)
		vis.add_child(no)
		ModelosSelva.peca(no, "tronco_caido__casca", ModelosSelva.material("casca_tronco"), Game.sombras_ativas())
		ModelosSelva.peca(no, "tronco_caido__folha", ModelosSelva.material("samambaia"), false, true)
	else:
		var mat_tronco := Shaders.material("rocha", {"cor_a": Color(0.33, 0.23, 0.15), "cor_b": Color(0.14, 0.09, 0.06), "escala": 0.25, "musgo": 0.8, "cor_musgo": Color(0.15, 0.3, 0.08)})
		Modelos.parte(vis, Modelos.cilindro(0.45, 14), mat_tronco, Vector3.ZERO, Vector3(0, ang, 90), Vector3(raio * 2.0, comp, raio * 2.0))
	criar_obstaculo(Vector3(0, y, z), vis, [Obstaculo.caixa(Vector3(comp, raio * 1.8, raio * 1.8), Vector3.ZERO, b)], raiz)


## Cortina de cipós pendurados: destrutíveis a tiros.
func _cipos(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var topo := altura_trilho + limite_y_max + 10.0
	var tem := _hd and ModelosSelva.malha("cipo0__casca") != null
	for i in r.randi_range(3, 5):
		var x := r.randf_range(-14.0, 14.0)
		var comp := r.randf_range(10.0, 18.0)
		var vis := Node3D.new()
		if tem:
			# a peça tem 16 m de comprimento, pendurada para baixo a partir de y = 0
			var v := r.randi() % 2
			var no := Node3D.new()
			no.transform = Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(1.0, comp / 16.0, 1.0)), Vector3.ZERO)
			vis.add_child(no)
			ModelosSelva.peca(no, "cipo%d__casca" % v, ModelosSelva.material("cipo"))
			ModelosSelva.peca(no, "cipo%d__folha" % v, ModelosSelva.material("folha_cipo"))
		else:
			var mat_cipo := Modelos.mat(Color(0.12, 0.32, 0.07), 0.0, 0.8)
			Modelos.parte(vis, Modelos.cilindro(0.5, 6), mat_cipo, Vector3(0, -comp * 0.5, 0), Vector3.ZERO, Vector3(0.5, comp, 0.5))
		var o := criar_obstaculo(Vector3(x, topo, z + r.randf_range(-8.0, 8.0)), vis, [Obstaculo.cilindro(0.9, comp, Vector3(0, -comp * 0.5, 0))], raiz, 2.0, 12.0)
		o.pontos = 30


## Torre de mineração dos robôs (destrutível quando está no caminho):
## treliça de quatro montantes em módulos de 4 m, casa de máquinas no topo,
## estais até o chão e luz de alerta piscando.
func _estrutura_robotica(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float, no_caminho: bool) -> void:
	var chao := terreno.altura(x, z)
	var alt := r.randf_range(18.0, 26.0) if not no_caminho else altura_trilho + 4.0 - chao
	var vis := Node3D.new()
	if _hd and ModelosSelva.malha("torre_seg__metal") != null:
		vis = ModelosSelva.torre(alt, r.randf() * TAU)
	else:
		_torre_antiga(vis, alt)
	if no_caminho:
		var o := criar_obstaculo(Vector3(x, chao, z), vis, [Obstaculo.caixa(Vector3(4.2, alt + 2.4, 4.2), Vector3(0, (alt + 2.4) * 0.5, 0))], raiz, 16.0, 24.0)
		o.pontos = 500
	else:
		vis.position = Vector3(x, chao, z)
		raiz.add_child(vis)
		# fumaça da perfuração
		var fumaca := Efeitos.ambiente_particulas(Color(0.35, 0.33, 0.3, 0.45), 40, Vector3(2, 1, 2), 5.0, Vector3(0.6, 3.0, 0), false)
		fumaca.position = Vector3(x, chao + alt + 2.0, z)
		fumaca.lifetime = 4.0
		raiz.add_child(fumaca)


## Bando de aves planando ao longe: um MultiMesh (o bater de asas é do shader).
func _bando_aves(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var bando := Node3D.new()
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	bando.position = Vector3(lado * 120.0, altura_trilho + r.randf_range(25.0, 45.0), z - 80.0)
	raiz.add_child(bando)
	var tfs: Array = []
	var n := r.randi_range(7, 11)
	for i in n:
		var k := float(i) - float(n - 1) * 0.5
		var p := Vector3(absf(k) * 3.2 + r.randf_range(-0.8, 0.8), r.randf_range(-1.2, 1.2), k * 3.6)
		# frente da ave = -Z; o bando voa para -lado em X
		var b := Basis(Vector3.UP, lado * PI * 0.5) * Basis(Vector3.BACK, r.randf_range(-0.12, 0.12))
		tfs.append(Transform3D(b.scaled(Vector3.ONE * r.randf_range(0.85, 1.15)), p))
	if _hd and ModelosSelva.malha("ave__corpo") != null:
		_mm(bando, "ave__corpo", ModelosSelva.material("ave"), tfs, 0.0, 0.0)
	else:
		var mat_ave := Modelos.mat(Color(0.12, 0.1, 0.09), 0.0, 0.8)
		for t in tfs:
			Modelos.parte(bando, Modelos.cubo(), mat_ave, (t as Transform3D).origin, Vector3.ZERO, Vector3(5.0, 0.1, 1.0))
	var tw := bando.create_tween()
	tw.tween_property(bando, "position:x", -lado * 140.0, 16.0)


# -----------------------------------------------------------------------------
#  Reserva: cenário antigo (só se o .glb esculpido não existir)
# -----------------------------------------------------------------------------
func _gerar_trecho_antigo(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var mat_tronco := Shaders.material("rocha", {"cor_a": Color(0.33, 0.23, 0.15), "cor_b": Color(0.14, 0.09, 0.06), "escala": 0.25, "musgo": 0.8, "cor_musgo": Color(0.15, 0.3, 0.08)})
	var mat_copa := Shaders.material("copa", {"cor_a": Color(0.06, 0.26, 0.05), "cor_b": Color(0.24, 0.5, 0.08), "vento": 1.0})
	var troncos: Array = []
	var copas: Array = []
	for i in int(34 * dens) + 6:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(28.0, 170.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		var alt := r.randf_range(16.0, 38.0)
		var raio := r.randf_range(0.9, 2.0)
		troncos.append(Transform3D(Basis.from_scale(Vector3(raio * 2.0, alt, raio * 2.0)), Vector3(x, chao + alt * 0.5 - 1.0, z)))
		var lc := raio * r.randf_range(5.0, 7.5)
		copas.append(Transform3D(Basis.from_scale(Vector3(lc, lc * 0.55, lc)), Vector3(x, chao + alt, z)))
	multimesh(raiz, Modelos.cilindro(0.35, 8), mat_tronco, troncos)
	multimesh(raiz, Modelos.esfera(14), mat_copa, copas)
	var pedras := {}
	for i in int(6 * dens) + 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(14.0, 60.0)
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(1.5, 6.0)
		var v := r.randi() % 4
		if not pedras.has(v):
			pedras[v] = []
		(pedras[v] as Array).append(Transform3D(Basis.from_scale(Vector3(s, s * 0.6, s)), Vector3(x, terreno.altura(x, z), z)))
	for v in pedras:
		multimesh(raiz, Modelos.malha_rocha(v), _mat_rocha_velha, pedras[v])
	if not trecho_livre_para_obstaculos(z0):
		return
	var sorteio := r.randf()
	if sorteio < 0.2:
		_arvore_no_caminho(raiz, r, r.randf_range(-12.0, 12.0), (z0 + z1) * 0.5)
	elif sorteio < 0.3:
		_tronco_caido(raiz, r, (z0 + z1) * 0.5)
	elif sorteio < 0.4:
		_cipos(raiz, r, (z0 + z1) * 0.5)


func _torre_antiga(vis: Node3D, alt: float) -> void:
	for lado in [-1.0, 1.0]:
		for frente in [-1.0, 1.0]:
			Modelos.parte_dir(vis, Modelos.cubo(), _mat_metal, Vector3(lado * 1.6, alt * 0.5, frente * 1.6), Vector3(-lado * 0.08, 1.0, -frente * 0.08), Vector3(0.45, alt, 0.45))
	Modelos.parte(vis, Modelos.cubo(), _mat_metal, Vector3(0, alt + 1.2, 0), Vector3.ZERO, Vector3(5.0, 2.4, 5.0))
	Modelos.desligar_sombras(vis)

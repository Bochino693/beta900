class_name FaseOceano
extends FaseBase
## =============================================================================
##  NERÍDIA — o Planeta do Mar. A fase inteira acontece debaixo d'água:
##  cânion submarino com florestas de algas, corais, raios de luz vindos da
##  superfície, naufrágios, criaturas bioluminescentes e robôs invasores.
##  Missão: estourar as bolhas-prisão e libertar o povo Nerídio.
##  Chefe: TALASSOR, O REI DOS MARES (o imperador-titã do tridente).
## =============================================================================

const SUPERFICIE := 58.0
const CORES_CORAL := [
	Color(1.0, 0.35, 0.45), Color(1.0, 0.55, 0.2), Color(0.75, 0.3, 1.0),
	Color(1.0, 0.85, 0.25), Color(0.25, 0.9, 0.85), Color(1.0, 0.45, 0.75),
]

var _mat_alga: ShaderMaterial
var _mat_coral: ShaderMaterial
var _mat_rocha: ShaderMaterial
var _mat_raio: ShaderMaterial
var _mat_anemona: ShaderMaterial
var _malha_ramo: CylinderMesh


func _tipos_para_aquecer() -> Array:
	return ["peixe", "agua_viva", "mina", "tubarao", "torre_coral", "sentinela"]


func _configurar_ambiente() -> void:
	tema = "oceano"
	altura_trilho = 24.0
	# esculpe o Talassor agora (tela ainda preta) para ele surgir sem engasgo
	Modelos.preparar_rei_mar()
	# céu "submarino" (gradiente da superfície ao abismo)
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_submarino", {
		"cor_topo": Color(0.25, 0.75, 0.85), "cor_meio": Color(0.02, 0.17, 0.28),
		"cor_fundo": Color(0.0, 0.02, 0.06), "dir_luz": Vector3(0.25, 1.0, -0.4),
	})
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ambiente.ambient_light_energy = 0.75
	ambiente.ambient_light_sky_contribution = 0.85
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# água: névoa densa azul-esverdeada
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.03, 0.2, 0.3)
	ambiente.fog_light_energy = 1.0
	ambiente.fog_density = 0.0105
	ambiente.fog_sky_affect = 0.55
	ambiente.fog_height = SUPERFICIE + 20.0
	ambiente.fog_height_density = 0.0
	ambiente.volumetric_fog_density = 0.018
	ambiente.volumetric_fog_albedo = Color(0.35, 0.75, 0.85)
	ambiente.volumetric_fog_emission = Color(0.0, 0.03, 0.05)
	ambiente.volumetric_fog_anisotropy = 0.55
	ambiente.volumetric_fog_length = 140.0
	ambiente.volumetric_fog_detail_spread = 1.5
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.adjustment_enabled = true
	ambiente.adjustment_saturation = 1.12
	ambiente.adjustment_contrast = 1.06
	ambiente.glow_intensity = 1.0
	# luz do sol filtrada pela água
	sol.light_color = Color(0.55, 0.85, 1.0)
	sol.light_energy = 1.25
	sol.rotation_degrees = Vector3(-62, 18, 0)
	sol.light_volumetric_fog_energy = 1.6
	sol.shadow_blur = 1.5
	# chão: cânion submarino
	terreno = Terreno.new()
	terreno.configurar(
		{"t_base": 0.0, "t_amp": 1.15, "t_canyon_ini": 38.0, "t_canyon_fim": 100.0,
		"t_canyon_alt": 62.0, "t_vale": 6.0, "t_meandro": 22.0},
		{"cor_baixa": Color(0.62, 0.58, 0.45), "cor_media": Color(0.42, 0.42, 0.36),
		"cor_alta": Color(0.25, 0.3, 0.3), "cor_rocha": Color(0.2, 0.22, 0.24),
		"caustica": 1.1, "cor_caustica": Color(0.45, 0.85, 1.0), "rugosidade": 0.92})
	terreno.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(terreno)
	# superfície da água vista de baixo
	var superficie := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1400)
	superficie.mesh = pm
	superficie.material_override = Shaders.material("superficie_agua", {"cor": Color(0.35, 0.8, 0.95)})
	superficie.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	superficie.position = Vector3(0, SUPERFICIE, 0)
	add_child(superficie)
	seguir_trilho(superficie, -500.0)
	# neve marinha e bolhas acompanhando a câmera
	var neve := Efeitos.ambiente_particulas(Color(0.7, 0.9, 1.0, 0.55), 900, Vector3(40, 22, 70), 0.22, Vector3(0, -0.15, 0))
	neve.position = Vector3(0, 0, -50)
	trilho.add_child(neve)
	var bolhas := Efeitos.ambiente_particulas(Color(0.8, 0.95, 1.0, 0.5), 120, Vector3(35, 18, 60), 0.35, Vector3(0, 2.2, 0))
	bolhas.position = Vector3(0, -6, -45)
	trilho.add_child(bolhas)
	# materiais do cenário
	_mat_alga = Shaders.material("alga", {"cor_base": Color(0.04, 0.16, 0.06), "cor_ponta": Color(0.35, 0.62, 0.2), "forca": 1.6})
	_mat_coral = Shaders.material("coral", {"brilho": 0.55})
	_mat_rocha = Shaders.material("rocha", {"cor_a": Color(0.38, 0.4, 0.38), "cor_b": Color(0.13, 0.15, 0.16),
		"musgo": 0.75, "cor_musgo": Color(0.12, 0.36, 0.3), "escala": 0.35})
	_mat_raio = Shaders.material("raio_luz", {"cor": Color(0.45, 0.85, 1.0), "intensidade": 0.32})
	_mat_anemona = Shaders.material("bioluminescente", {"cor": Color(0.2, 0.6, 1.0), "cor_brilho": Color(0.3, 1.0, 0.9), "pulso_vel": 1.6})
	_malha_ramo = CylinderMesh.new()
	_malha_ramo.top_radius = 0.18
	_malha_ramo.bottom_radius = 0.5
	_malha_ramo.height = 1.0
	_malha_ramo.radial_segments = 6
	_malha_ramo.rings = 1


# -----------------------------------------------------------------------------
#  Linha do tempo da fase (distâncias em metros)
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(60.0, "Desça o Cânion de Nerídia!", UI.COR_PRIMARIA)
	_onda(140.0, "peixe", "v", 5)
	_onda(300.0, "peixe", "linha", 6, {"y": 2.0})
	_aneis_ev(420.0, 5)
	_texto(470.0, "Bolhas-prisão! Atire para libertar os Nerídios", UI.COR_SUCESSO)
	_capsula_ev(500.0, 5.0, 2.0)
	_onda(520.0, "peixe", "coluna", 5, {"x": -6.0})
	_onda(600.0, "peixe", "coluna", 5, {"x": 6.0})
	_onda(720.0, "mina", "minas", 9)
	_capsula_ev(800.0, -7.0, -2.0)
	_onda(860.0, "agua_viva", "aleatorio", 3)
	_item_ev(900.0, "laser", 0.0, 1.0)
	_onda(1000.0, "torre_coral", "torres", 4)
	_onda(1080.0, "peixe", "circulo", 7)
	_texto(1180.0, "Tubarões-robô à frente!", UI.COR_PERIGO)
	_onda(1240.0, "tubarao", "kamikaze", 3)
	_capsula_ev(1300.0, 0.0, 4.0)
	_onda(1340.0, "peixe", "v", 7, {"y": -2.0})
	_aneis_ev(1440.0, 6)
	_onda(1560.0, "sentinela", "escolta", 3)
	_onda(1700.0, "mina", "minas", 12)
	_item_ev(1780.0, "escudo", -4.0, 0.0)
	_capsula_ev(1810.0, 8.0, 0.0)
	_capsula_ev(1840.0, -8.0, 0.0)
	_onda(1850.0, "agua_viva", "aleatorio", 4)
	_onda(1990.0, "tubarao", "kamikaze", 2)
	_onda(2060.0, "peixe", "cruzar", 5, {"lado": 1.0})
	_onda(2120.0, "peixe", "cruzar", 5, {"lado": -1.0})
	_texto(2230.0, "Naufrágio da frota antiga", UI.COR_PRIMARIA)
	_capsula_ev(2260.0, -3.0, 3.0)
	_onda(2300.0, "torre_coral", "torres", 5)
	_onda(2380.0, "sentinela", "escolta", 4, {"duracao": 11.0})
	_item_ev(2480.0, "bomba", 3.0, 2.0)
	_onda(2560.0, "peixe", "linha", 7)
	_onda(2640.0, "agua_viva", "circulo", 5)
	_capsula_ev(2700.0, 6.0, -3.0)
	_aneis_ev(2760.0, 6)
	_onda(2880.0, "tubarao", "kamikaze", 4)
	_onda(2980.0, "mina", "minas", 14)
	_item_ev(3060.0, "laser", 0.0, 0.0)
	_texto(3120.0, "As águas ficam mais escuras...", Color(0.6, 0.8, 1.0))
	_capsula_ev(3160.0, -6.0, 3.0)
	_onda(3200.0, "peixe", "v", 9)
	_onda(3300.0, "sentinela", "escolta", 4)
	_onda(3420.0, "agua_viva", "aleatorio", 5)
	_onda(3520.0, "torre_coral", "torres", 6)
	_onda(3600.0, "tubarao", "kamikaze", 4)
	_item_ev(3700.0, "escudo", 0.0, 2.0)
	_capsula_ev(3740.0, 4.0, 4.0)
	_capsula_ev(3760.0, -4.0, -3.0)
	_onda(3780.0, "peixe", "circulo", 8)
	_onda(3900.0, "peixe", "cruzar", 6, {"lado": -1.0})
	_onda(3980.0, "mina", "minas", 10)
	_texto(4060.0, "Algo colossal se move no abismo...", Color(0.6, 0.85, 1.0))
	_item_ev(4150.0, "escudo", 0.0, 0.0)
	_item_ev(4180.0, "bomba", 4.0, 2.0)


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "rei_mar"
	# a água clareia para revelar o titã por inteiro
	var tw := create_tween().set_parallel()
	tw.tween_property(ambiente, "fog_density", 0.0058, 5.0)
	tw.tween_property(ambiente, "volumetric_fog_density", 0.011, 5.0)
	return c


# -----------------------------------------------------------------------------
#  Cenário procedural de cada trecho
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var escuridao := clampf((-z0 - 3000.0) / 900.0, 0.0, 1.0)
	# --- florestas de algas
	var algas: Array = []
	for i in int(80 * dens):
		var x := r.randf_range(-130.0, 130.0)
		var z := r.randf_range(z1, z0)
		var alta := r.randf_range(6.0, 24.0) * (1.4 if absf(x) > 30.0 else 0.8)
		var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(r.randf_range(7.0, 12.0), alta, r.randf_range(7.0, 12.0)))
		algas.append(Transform3D(b, Vector3(x, terreno.altura(x, z) - 0.5, z)))
	multimesh(raiz, Modelos.malha_alga(), _mat_alga, algas)
	# --- corais (ramos e cérebros)
	var ramos: Array = []
	var cores_r: Array = []
	var cerebros: Array = []
	var cores_c: Array = []
	for i in int(26 * dens):
		var cx := r.randf_range(-90.0, 90.0)
		var cz := r.randf_range(z1, z0)
		var cor: Color = CORES_CORAL[r.randi() % CORES_CORAL.size()]
		var base := Vector3(cx, terreno.altura(cx, cz) - 0.3, cz)
		for k in r.randi_range(3, 6):
			var inc := Vector3(r.randf_range(-0.6, 0.6), 1.0, r.randf_range(-0.6, 0.6)).normalized()
			var alt := r.randf_range(1.5, 4.5)
			var b := Modelos.basis_y(inc) * Basis.from_scale(Vector3(r.randf_range(0.6, 1.0), alt, r.randf_range(0.6, 1.0)))
			ramos.append(Transform3D(b, base + inc * alt * 0.5 + Vector3(r.randf_range(-0.8, 0.8), 0, r.randf_range(-0.8, 0.8))))
			cores_r.append(cor * r.randf_range(0.8, 1.1))
		if r.randf() < 0.6:
			var s := r.randf_range(1.0, 2.6)
			cerebros.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s * 1.3, s * 0.8, s * 1.3)), base + Vector3(r.randf_range(-2, 2), 0.2, r.randf_range(-2, 2))))
			cores_c.append(CORES_CORAL[r.randi() % CORES_CORAL.size()])
	if not ramos.is_empty():
		multimesh(raiz, _malha_ramo, _mat_coral, ramos, cores_r)
	if not cerebros.is_empty():
		multimesh(raiz, Modelos.esfera(14), _mat_coral, cerebros, cores_c)
	# --- rochas decorativas nas laterais
	var rochas := {}
	for i in int(8 * dens) + 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(24.0, 110.0)
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(3.0, 13.0)
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)).scaled(Vector3(s, s * 0.7, s))
		var v := r.randi() % 4
		if not rochas.has(v):
			rochas[v] = []
		(rochas[v] as Array).append(Transform3D(b, Vector3(x, terreno.altura(x, z) + s * 0.2, z)))
	for v in rochas:
		multimesh(raiz, Modelos.malha_rocha(v), _mat_rocha, rochas[v], [], true)
	# --- anêmonas bioluminescentes (mais na parte escura)
	var anemonas: Array = []
	for i in int((5 + escuridao * 14) * dens):
		var x := r.randf_range(-70.0, 70.0)
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(0.7, 1.8)
		anemonas.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s * 1.8, s)), Vector3(x, terreno.altura(x, z) + s * 0.6, z)))
	if not anemonas.is_empty():
		multimesh(raiz, Modelos.esfera(12), _mat_anemona, anemonas)
	# --- raios de luz vindos da superfície (somem no abismo)
	if escuridao < 0.95:
		for i in 2:
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(r.randf_range(8.0, 16.0), 95.0)
			q.mesh = qm
			q.material_override = _mat_raio
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			q.position = Vector3(r.randf_range(-45.0, 45.0), SUPERFICIE - 46.0, r.randf_range(z1, z0))
			q.rotation = Vector3(0, r.randf() * TAU, deg_to_rad(r.randf_range(-14.0, -6.0)))
			raiz.add_child(q)
	# --- naufrágio (marco visual) a cada ~450 m
	if indice % 9 == 4:
		var lado := -1.0 if indice % 2 == 0 else 1.0
		var nav := Modelos.naufragio()
		var x := lado * 34.0
		var z := (z0 + z1) * 0.5
		nav.position = Vector3(x, terreno.altura(x, z) - 1.5, z)
		nav.rotation = Vector3(deg_to_rad(r.randf_range(-6, 6)), deg_to_rad(r.randf_range(-40, 40)), deg_to_rad(lado * r.randf_range(8, 20)))
		raiz.add_child(nav)
		if Game.qualidade() >= 2:
			var luz := OmniLight3D.new()
			luz.light_color = Color(0.2, 0.9, 0.8)
			luz.light_energy = 2.5
			luz.omni_range = 26.0
			luz.position = nav.position + Vector3(0, 8, 0)
			raiz.add_child(luz)
	# --- obstáculos no caminho
	if not trecho_livre_para_obstaculos(z0):
		return
	var sorteio := r.randf()
	if sorteio < 0.22:
		_pilar(raiz, r, r.randf_range(-13.0, 13.0), (z0 + z1) * 0.5)
	elif sorteio < 0.34:
		_arco(raiz, r, (z0 + z1) * 0.5)
	elif sorteio < 0.46:
		_coral_gigante(raiz, r, r.randf_range(-12.0, 12.0), (z0 + z1) * 0.5)
	elif sorteio < 0.52:
		_pilar(raiz, r, -9.0, z0 - 12.0)
		_pilar(raiz, r, 9.0, z0 - 38.0)


## Coluna de rocha do fundo até acima da área de voo.
func _pilar(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var chao := terreno.altura(x, z)
	var topo := altura_trilho + limite_y_max + r.randf_range(4.0, 20.0)
	var alt := topo - chao
	var raio := r.randf_range(2.6, 4.2)
	var vis := Node3D.new()
	var n := int(ceil(alt / (raio * 1.5)))
	for i in n:
		var s := raio * r.randf_range(1.0, 1.35)
		var mi := MeshInstance3D.new()
		mi.mesh = Modelos.malha_rocha(r.randi() % 4)
		mi.material_override = _mat_rocha
		mi.position = Vector3(r.randf_range(-0.5, 0.5), (i + 0.5) * alt / n, r.randf_range(-0.5, 0.5))
		mi.rotation = Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)
		mi.scale = Vector3(s, alt / n * 0.75, s)
		vis.add_child(mi)
	# algas penduradas no pilar
	var algas: Array = []
	for i in 6:
		var a := r.randf() * TAU
		var y := r.randf_range(0.0, alt * 0.8)
		algas.append(Transform3D(Basis.IDENTITY.scaled(Vector3(8, r.randf_range(4, 9), 8)), Vector3(cos(a) * raio, y, sin(a) * raio)))
	multimesh(vis, Modelos.malha_alga(), _mat_alga, algas)
	criar_obstaculo(Vector3(x, chao, z), vis, [Obstaculo.cilindro(raio * 0.95, alt, Vector3(0, alt * 0.5, 0))], raiz)


## Arco de pedra: passe por baixo (ou por cima, se houver espaço).
func _arco(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var y := altura_trilho + r.randf_range(-1.0, 4.0)
	var vao := r.randf_range(13.0, 18.0)
	_pilar(raiz, r, -vao - 3.0, z)
	_pilar(raiz, r, vao + 3.0, z)
	var vis := Node3D.new()
	for i in 7:
		var mi := MeshInstance3D.new()
		mi.mesh = Modelos.malha_rocha(r.randi() % 4)
		mi.material_override = _mat_rocha
		var t := float(i) / 6.0
		mi.position = Vector3(lerpf(-vao - 2.0, vao + 2.0, t), sin(t * PI) * 2.5, 0)
		mi.rotation = Vector3(r.randf() * TAU, r.randf() * TAU, 0)
		mi.scale = Vector3(4.2, 3.0, 4.0)
		vis.add_child(mi)
	criar_obstaculo(Vector3(0, y + 6.5, z), vis, [Obstaculo.caixa(Vector3(vao * 2.0 + 8.0, 5.0, 6.0), Vector3(0, 1.0, 0))], raiz)


## Coral gigante destrutível que cresce até a área de voo (vale pontos).
func _coral_gigante(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var chao := terreno.altura(x, z)
	var alt := altura_trilho + r.randf_range(-2.0, 5.0) - chao
	var cor: Color = CORES_CORAL[r.randi() % CORES_CORAL.size()]
	var vis := Node3D.new()
	var m := Modelos.mat(cor * 0.8, 0.0, 0.55, cor, 0.6)
	Modelos.parte(vis, _malha_ramo, m, Vector3(0, alt * 0.5, 0), Vector3.ZERO, Vector3(3.5, alt, 3.5))
	for i in 7:
		var d := Vector3(r.randf_range(-1, 1), r.randf_range(0.3, 1.0), r.randf_range(-1, 1)).normalized()
		var y := alt * r.randf_range(0.45, 0.95)
		var l := r.randf_range(4.0, 8.0)
		Modelos.parte_dir(vis, _malha_ramo, m, Vector3(0, y, 0) + d * l * 0.5, d, Vector3(1.6, l, 1.6))
		Modelos.parte(vis, Modelos.esfera(10), Modelos.brilho(cor, 2.5), Vector3(0, y, 0) + d * l, Vector3.ZERO, Vector3.ONE * 1.1)
	var o := criar_obstaculo(Vector3(x, chao, z), vis, [Obstaculo.cilindro(3.0, alt, Vector3(0, alt * 0.5, 0)), Obstaculo.esfera(5.5, Vector3(0, alt * 0.8, 0))], raiz, 9.0, 18.0)
	o.pontos = 150

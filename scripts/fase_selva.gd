class_name FaseSelva
extends FaseBase
## =============================================================================
##  VERDÂNIA — o Planeta Selvagem. Voo rasante por um cânion de árvores
##  gigantes com rio no fundo, névoa, pólen e muita vida: vespas, libélulas,
##  besouros, plantas carnívoras, bandos de aves... e o exército de robôs
##  mineradores que invadiu o planeta. Missão: abrir as jaulas e libertar os
##  Verdanos. Chefe: VESPA-RAINHA COLOSSAL, a imperatriz da Colmeia.
## =============================================================================

const NIVEL_RIO := -5.0
const CORES_FLOR := [
	Color(1.0, 0.25, 0.35), Color(1.0, 0.75, 0.1), Color(0.95, 0.4, 1.0),
	Color(1.0, 1.0, 0.85), Color(0.3, 0.7, 1.0), Color(1.0, 0.5, 0.15),
]

var _mat_tronco: ShaderMaterial
var _mat_copa: ShaderMaterial
var _mat_copa_escura: ShaderMaterial
var _mat_samambaia: ShaderMaterial
var _mat_capim: ShaderMaterial
var _mat_flor: ShaderMaterial
var _mat_rocha: ShaderMaterial
var _mat_metal: StandardMaterial3D
var _mat_ave: StandardMaterial3D


func _tipos_para_aquecer() -> Array:
	return ["vespa", "libelula", "besouro", "planta", "esporo", "robo", "sentinela"]


func _configurar_ambiente() -> void:
	tema = "selva"
	altura_trilho = 16.0
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_dia", {
		"cor_zenite": Color(0.18, 0.42, 0.78), "cor_horizonte": Color(0.78, 0.88, 0.8),
		"cor_chao": Color(0.12, 0.2, 0.1), "cor_nuvem": Color(1.0, 0.97, 0.9), "cobertura": 0.55,
	})
	ceu.radiance_size = Sky.RADIANCE_SIZE_128
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ambiente.ambient_light_energy = 0.85
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.6, 0.72, 0.66)
	ambiente.fog_density = 0.0032
	ambiente.fog_aerial_perspective = 0.35
	ambiente.fog_sky_affect = 0.2
	ambiente.volumetric_fog_density = 0.0085
	ambiente.volumetric_fog_albedo = Color(0.9, 0.95, 0.85)
	ambiente.volumetric_fog_anisotropy = 0.7
	ambiente.volumetric_fog_length = 160.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.set_meta("quer_ssr", true)
	ambiente.adjustment_enabled = true
	ambiente.adjustment_saturation = 1.15
	ambiente.adjustment_contrast = 1.05
	sol.light_color = Color(1.0, 0.93, 0.8)
	sol.light_energy = 1.7
	sol.rotation_degrees = Vector3(-38, 205, 0)
	sol.light_volumetric_fog_energy = 2.2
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
	# materiais
	_mat_tronco = Shaders.material("rocha", {"cor_a": Color(0.33, 0.23, 0.15), "cor_b": Color(0.14, 0.09, 0.06), "escala": 0.25, "musgo": 0.8, "cor_musgo": Color(0.15, 0.3, 0.08)})
	_mat_copa = Shaders.material("copa", {"cor_a": Color(0.06, 0.26, 0.05), "cor_b": Color(0.24, 0.5, 0.08), "vento": 1.0})
	_mat_copa_escura = Shaders.material("copa", {"cor_a": Color(0.03, 0.16, 0.06), "cor_b": Color(0.12, 0.34, 0.1), "vento": 0.6})
	_mat_samambaia = Shaders.material("alga", {"cor_base": Color(0.04, 0.14, 0.03), "cor_ponta": Color(0.3, 0.55, 0.1), "forca": 0.6})
	_mat_capim = Shaders.material("alga", {"cor_base": Color(0.12, 0.2, 0.05), "cor_ponta": Color(0.55, 0.6, 0.2), "forca": 1.0})
	_mat_flor = Shaders.material("coral", {"brilho": 0.35})
	_mat_rocha = Shaders.material("rocha", {"cor_a": Color(0.42, 0.38, 0.32), "cor_b": Color(0.18, 0.16, 0.13), "musgo": 0.9, "cor_musgo": Color(0.16, 0.34, 0.07), "escala": 0.35})
	_mat_metal = Modelos.mat(Color(0.5, 0.48, 0.42), 0.9, 0.35)
	_mat_ave = Modelos.mat(Color(0.12, 0.1, 0.09), 0.0, 0.8)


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


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	# --- floresta nos paredões (troncos + copas em MultiMesh)
	var troncos: Array = []
	var copas: Array = []
	var copas_escuras: Array = []
	for i in int(34 * dens) + 6:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(28.0, 170.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		var alt := r.randf_range(16.0, 38.0)
		var raio := r.randf_range(0.9, 2.0)
		troncos.append(Transform3D(Basis.from_scale(Vector3(raio * 2.0, alt, raio * 2.0)), Vector3(x, chao + alt * 0.5 - 1.0, z)))
		var lc := raio * r.randf_range(5.0, 7.5)
		var copa := Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(lc, lc * 0.55, lc)), Vector3(x, chao + alt, z))
		if r.randf() < 0.5:
			copas.append(copa)
		else:
			copas_escuras.append(copa)
	multimesh(raiz, Modelos.cilindro(0.35, 8), _mat_tronco, troncos, [], true)
	multimesh(raiz, Modelos.esfera(14), _mat_copa, copas, [], true)
	multimesh(raiz, Modelos.esfera(14), _mat_copa_escura, copas_escuras, [], true)
	# --- sub-bosque: samambaias, capim e flores
	var samambaias: Array = []
	var capim: Array = []
	for i in int(90 * dens):
		var x := r.randf_range(-120.0, 120.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		if chao < NIVEL_RIO + 0.3:
			continue
		if r.randf() < 0.45:
			var s := r.randf_range(2.0, 4.5)
			for k in 3:
				var inc := Vector3(r.randf_range(-0.9, 0.9), 1.0, r.randf_range(-0.9, 0.9)).normalized()
				samambaias.append(Transform3D(Modelos.basis_y(inc) * Basis.from_scale(Vector3(20.0, s, 20.0)), Vector3(x, chao - 0.2, z)))
		else:
			capim.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(9.0, r.randf_range(0.8, 2.2), 9.0)), Vector3(x, chao - 0.1, z)))
	if not samambaias.is_empty():
		multimesh(raiz, Modelos.malha_alga(), _mat_samambaia, samambaias)
	if not capim.is_empty():
		multimesh(raiz, Modelos.malha_alga(), _mat_capim, capim)
	var flores: Array = []
	var cores: Array = []
	for i in int(40 * dens):
		var x := r.randf_range(-60.0, 60.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		if chao < NIVEL_RIO + 0.3:
			continue
		var s := r.randf_range(0.35, 0.8)
		flores.append(Transform3D(Basis.from_scale(Vector3(s, s * 0.6, s)), Vector3(x, chao + 0.5, z)))
		cores.append(CORES_FLOR[r.randi() % CORES_FLOR.size()])
	if not flores.is_empty():
		multimesh(raiz, Modelos.esfera(8), _mat_flor, flores, cores)
	# --- pedras cobertas de musgo à beira do rio
	var pedras := {}
	for i in int(6 * dens) + 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(14.0, 60.0)
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(1.5, 6.0)
		var v := r.randi() % 4
		if not pedras.has(v):
			pedras[v] = []
		(pedras[v] as Array).append(Transform3D(Basis.from_euler(Vector3(r.randf(), r.randf() * TAU, r.randf())) * Basis.from_scale(Vector3(s, s * 0.6, s)), Vector3(x, terreno.altura(x, z), z)))
	for v in pedras:
		multimesh(raiz, Modelos.malha_rocha(v), _mat_rocha, pedras[v], [], true)
	# --- bando de aves voando no alto (fauna de fundo)
	if indice % 5 == 2 and dens >= 0.7:
		_bando_aves(raiz, r, (z0 + z1) * 0.5)
	# --- base robótica (marco da história) entre 2050 m e 2500 m
	var d := -z0
	if d > 2050.0 and d < 2500.0 and indice % 2 == 0:
		_estrutura_robotica(raiz, r, (-1.0 if indice % 4 == 0 else 1.0) * r.randf_range(22.0, 30.0), (z0 + z1) * 0.5, false)
	# --- obstáculos
	if not trecho_livre_para_obstaculos(z0):
		return
	var sorteio := r.randf()
	if sorteio < 0.2:
		_arvore_no_caminho(raiz, r, r.randf_range(-12.0, 12.0), (z0 + z1) * 0.5)
	elif sorteio < 0.3:
		_tronco_caido(raiz, r, (z0 + z1) * 0.5)
	elif sorteio < 0.4:
		_cipos(raiz, r, (z0 + z1) * 0.5)
	elif sorteio < 0.47 and d > 1500.0:
		_estrutura_robotica(raiz, r, r.randf_range(-10.0, 10.0), (z0 + z1) * 0.5, true)
	elif sorteio < 0.53:
		_arvore_no_caminho(raiz, r, -8.0, z0 - 10.0)
		_arvore_no_caminho(raiz, r, 8.0, z0 - 36.0)


## Árvore gigante plantada no meio do caminho (desvie do tronco).
func _arvore_no_caminho(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var chao := terreno.altura(x, z)
	var alt := altura_trilho + limite_y_max + r.randf_range(14.0, 26.0) - chao
	var raio := r.randf_range(2.2, 3.2)
	var vis := Modelos.arvore_gigante(alt, raio)
	criar_obstaculo(Vector3(x, chao, z), vis, [Obstaculo.cilindro(raio * 0.9, alt, Vector3(0, alt * 0.5, 0))], raiz)


## Tronco caído atravessando o cânion: passe por cima ou por baixo.
func _tronco_caido(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var y := altura_trilho + (r.randf_range(-6.0, -2.5) if r.randf() < 0.5 else r.randf_range(2.5, 6.0))
	var raio := r.randf_range(1.8, 2.6)
	var comp := 90.0
	var vis := Node3D.new()
	var ang := r.randf_range(-12.0, 12.0)
	Modelos.parte(vis, Modelos.cilindro(0.45, 14), _mat_tronco, Vector3.ZERO, Vector3(0, ang, 90), Vector3(raio * 2.0, comp, raio * 2.0))
	for i in 5:
		var xx := r.randf_range(-30.0, 30.0)
		var p := Vector3(xx * cos(deg_to_rad(ang)), raio * 0.8, -xx * sin(deg_to_rad(ang)))
		Modelos.parte(vis, Modelos.esfera(10), _mat_copa, p, Vector3.ZERO, Vector3(3.5, 2.0, 3.5))
	var b := Basis(Vector3.UP, deg_to_rad(ang))
	criar_obstaculo(Vector3(0, y, z), vis, [Obstaculo.caixa(Vector3(comp, raio * 1.8, raio * 1.8), Vector3.ZERO, b)], raiz)


## Cortina de cipós pendurados: destrutíveis a tiros.
func _cipos(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var mat_cipo := Modelos.mat(Color(0.12, 0.32, 0.07), 0.0, 0.8)
	var folha := Modelos.mat(Color(0.2, 0.5, 0.1), 0.0, 0.7)
	var topo := altura_trilho + limite_y_max + 10.0
	for i in r.randi_range(3, 5):
		var x := r.randf_range(-14.0, 14.0)
		var comp := r.randf_range(10.0, 18.0)
		var vis := Node3D.new()
		Modelos.parte(vis, Modelos.cilindro(0.5, 6), mat_cipo, Vector3(0, -comp * 0.5, 0), Vector3.ZERO, Vector3(0.5, comp, 0.5))
		for k in 5:
			Modelos.parte(vis, Modelos.esfera(6), folha, Vector3(r.randf_range(-0.4, 0.4), -comp * (k + 0.5) / 5.0, 0), Vector3.ZERO, Vector3(1.3, 0.5, 0.9))
		var o := criar_obstaculo(Vector3(x, topo, z + r.randf_range(-8.0, 8.0)), vis, [Obstaculo.cilindro(0.9, comp, Vector3(0, -comp * 0.5, 0))], raiz, 2.0, 12.0)
		o.pontos = 30


## Torre de mineração dos robôs (destrutível quando está no caminho).
func _estrutura_robotica(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float, no_caminho: bool) -> void:
	var chao := terreno.altura(x, z)
	var alt := r.randf_range(18.0, 26.0) if not no_caminho else altura_trilho + 4.0 - chao
	var vis := Node3D.new()
	var escuro := Modelos.mat(Color(0.1, 0.1, 0.11), 0.8, 0.4)
	var faixa := Modelos.mat(Color(0.95, 0.6, 0.05), 0.4, 0.4)
	var luz := Modelos.brilho(Color(1.0, 0.15, 0.08), 6.0)
	for lado in [-1.0, 1.0]:
		for frente in [-1.0, 1.0]:
			Modelos.parte_dir(vis, Modelos.cubo(), _mat_metal, Vector3(lado * 1.6, alt * 0.5, frente * 1.6), Vector3(-lado * 0.08, 1.0, -frente * 0.08), Vector3(0.45, alt, 0.45))
	for i in int(alt / 4.0):
		Modelos.parte(vis, Modelos.cubo(), escuro, Vector3(0, 2.0 + i * 4.0, 0), Vector3(0, 45, 0), Vector3(3.6, 0.25, 0.25))
	Modelos.parte(vis, Modelos.cubo(), _mat_metal, Vector3(0, alt + 1.2, 0), Vector3.ZERO, Vector3(5.0, 2.4, 5.0))
	Modelos.parte(vis, Modelos.cubo(), faixa, Vector3(0, alt + 1.2, 0), Vector3.ZERO, Vector3(5.05, 0.4, 5.05))
	Modelos.parte(vis, Modelos.cilindro(0.2, 10), escuro, Vector3(0, alt * 0.35, 0), Vector3.ZERO, Vector3(1.4, alt * 0.7, 1.4))
	var pisca := Modelos.parte(vis, Modelos.esfera(10), luz, Vector3(0, alt + 3.0, 0), Vector3.ZERO, Vector3.ONE * 0.8)
	var tw := pisca.create_tween().set_loops()
	tw.tween_callback(pisca.set_visible.bind(false)).set_delay(0.45)
	tw.tween_callback(pisca.set_visible.bind(true)).set_delay(0.45)
	Modelos.desligar_sombras(vis)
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


## Bando de aves planando ao longe (animado com tweens, sem scripts extras).
func _bando_aves(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var bando := Node3D.new()
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	bando.position = Vector3(lado * 120.0, altura_trilho + r.randf_range(25.0, 45.0), z - 80.0)
	raiz.add_child(bando)
	for i in 7:
		var ave := Node3D.new()
		var k := float(i) - 3.0
		ave.position = Vector3(absf(k) * 3.0, r.randf_range(-1.0, 1.0), k * 3.5)
		ave.rotation.y = -lado * PI * 0.5
		bando.add_child(ave)
		Modelos.parte(ave, Modelos.esfera(8), _mat_ave, Vector3.ZERO, Vector3.ZERO, Vector3(0.5, 0.45, 1.6))
		for l in [-1.0, 1.0]:
			var asa := Modelos.pivo(ave)
			Modelos.parte(asa, Modelos.cubo(), _mat_ave, Vector3(1.3 * l, 0, 0.1), Vector3(0, 0, 0), Vector3(2.6, 0.06, 0.9))
			var tw := asa.create_tween().set_loops()
			var atraso := r.randf_range(0.0, 0.3)
			tw.tween_interval(atraso)
			tw.tween_property(asa, "rotation:z", 0.5 * l, 0.35).set_trans(Tween.TRANS_SINE)
			tw.tween_property(asa, "rotation:z", -0.35 * l, 0.35).set_trans(Tween.TRANS_SINE)
	Modelos.desligar_sombras(bando)
	var tw2 := bando.create_tween()
	tw2.tween_property(bando, "position:x", -lado * 140.0, 16.0)

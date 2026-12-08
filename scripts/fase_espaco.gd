class_name FaseEspaco
extends FaseBase
## =============================================================================
##  Rotas espaciais entre os planetas.
##    variante "asteroides" — Cinturão de Ferro: campo de asteroides, piratas,
##                            destroços de estação e buracos negros.
##    variante "nebulosa"   — Nebulosa Carmesim: nuvens de gás brilhante,
##                            cristais vivos e um aglomerado de buracos negros.
##  O planeta de destino cresce no horizonte conforme a viagem avança.
## =============================================================================

var variante := "asteroides"
var planeta_destino: Planeta
var _mat_asteroide: ShaderMaterial
var _mat_cristal: StandardMaterial3D
var _mat_metal: StandardMaterial3D
var _mat_velocidade: ShaderMaterial
var _cores_nuvem: Array = []
var _malha_cristal: SphereMesh


func _tipos_para_aquecer() -> Array:
	return ["caca", "drone", "mina_espacial", "cristal", "sentinela"]


func _configurar_ambiente() -> void:
	tema = "espaco"
	variante = str(dados.get("variante", "asteroides"))
	altura_trilho = 0.0
	limite_x = 17.0
	limite_y_min = -9.0
	limite_y_max = 9.0
	camera.far = 9000.0
	var nebulosa := variante == "nebulosa"
	# céu estrelado com nebulosas e a estrela local
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_espaco", {
		"cor_nebula_a": Color(0.85, 0.08, 0.22) if nebulosa else Color(0.12, 0.25, 0.5),
		"cor_nebula_b": Color(1.0, 0.45, 0.15) if nebulosa else Color(0.4, 0.18, 0.5),
		"intensidade_nebula": 2.0 if nebulosa else 0.8,
		"brilho_estrelas": 0.8 if nebulosa else 1.2,
		"eixo_galaxia": Vector3(0.3, 1.0, 0.25),
		"semente": Vector3(4.0, 1.0, 7.0) if nebulosa else Vector3(1.0, 9.0, 3.0),
		"mostrar_sol": 1.0,
	})
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.ambient_light_color = Color(0.5, 0.18, 0.22) if nebulosa else Color(0.22, 0.26, 0.38)
	ambiente.ambient_light_energy = 0.45
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.glow_intensity = 1.1
	ambiente.glow_bloom = 0.12
	if nebulosa:
		ambiente.fog_enabled = true
		ambiente.fog_light_color = Color(0.35, 0.06, 0.1)
		ambiente.fog_density = 0.0016
		ambiente.fog_sky_affect = 0.0
		ambiente.volumetric_fog_density = 0.0045
		ambiente.volumetric_fog_albedo = Color(1.0, 0.45, 0.55)
		ambiente.volumetric_fog_emission = Color(0.06, 0.0, 0.015)
		ambiente.volumetric_fog_length = 180.0
		ambiente.set_meta("quer_volumetrica", true)
	sol.light_color = Color(1.0, 0.9, 0.78)
	sol.light_energy = 1.8
	sol.rotation_degrees = Vector3(-24, 140, 0)
	sol.directional_shadow_max_distance = 160.0
	# planeta de destino no horizonte
	planeta_destino = Planeta.new()
	planeta_destino.id = str(dados.get("destino", "verdania"))
	planeta_destino.raio = 300.0
	planeta_destino.segmentos = 128
	add_child(planeta_destino)
	planeta_destino.definir_sol(sol.global_transform.basis.z)
	_posicionar_planeta()
	# poeira espacial (dá sensação de velocidade)
	var poeira := Efeitos.ambiente_particulas(Color(0.9, 0.9, 1.0, 0.6), 700, Vector3(45, 30, 90), 0.1, Vector3.ZERO)
	poeira.position = Vector3(0, 0, -60)
	trilho.add_child(poeira)
	# linhas de velocidade (turbo / warp)
	var camada := CanvasLayer.new()
	camada.layer = 4
	add_child(camada)
	var linhas := ColorRect.new()
	UI.tela_cheia(linhas)
	linhas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat_velocidade = Shaders.material("velocidade", {"intensidade": 0.0, "cor": Color(1.0, 0.75, 0.8) if nebulosa else Color(0.75, 0.9, 1.0)})
	linhas.material = _mat_velocidade
	camada.add_child(linhas)
	# materiais
	if nebulosa:
		_mat_asteroide = Shaders.material("rocha", {"cor_a": Color(0.3, 0.2, 0.24), "cor_b": Color(0.08, 0.05, 0.07), "escala": 0.45, "cor_veios": Color(1.0, 0.25, 0.4), "veios": 2.2, "metalico": 0.3})
		_cores_nuvem = [Color(0.9, 0.12, 0.25), Color(1.0, 0.4, 0.12), Color(0.7, 0.1, 0.5), Color(0.3, 0.12, 0.6)]
	else:
		_mat_asteroide = Shaders.material("rocha", {"cor_a": Color(0.42, 0.38, 0.35), "cor_b": Color(0.14, 0.12, 0.11), "escala": 0.5, "cor_veios": Color(1.0, 0.6, 0.2), "veios": 0.25, "metalico": 0.85})
		_cores_nuvem = [Color(0.15, 0.3, 0.6), Color(0.3, 0.2, 0.5)]
	_mat_cristal = Modelos.mat(Color(1.0, 0.35, 0.7), 0.2, 0.1, Color(1.0, 0.25, 0.6), 2.2)
	_mat_metal = Modelos.mat(Color(0.32, 0.33, 0.36), 0.92, 0.38)
	_malha_cristal = SphereMesh.new()
	_malha_cristal.radius = 0.5
	_malha_cristal.height = 1.0
	_malha_cristal.radial_segments = 5
	_malha_cristal.rings = 2


func _posicionar_planeta() -> void:
	var p := clampf(distancia / comprimento, 0.0, 1.15)
	var desloc := Vector3(-430, -150, -3300).lerp(Vector3(-320, -120, -1500), p)
	planeta_destino.position = trilho.position + desloc
	planeta_destino.definir_escala_global(lerpf(1.0, 1.9, p))


func _physics_process(delta: float) -> void:
	super(delta)
	_posicionar_planeta()
	var turbo := clampf((velocidade_atual / velocidade_base - 1.0) * 1.6, 0.0, 1.0)
	var alvo := 0.1 + turbo * 0.7
	if estado == "vitoria":
		alvo = 1.0
	var atual := float(_mat_velocidade.get_shader_parameter("intensidade"))
	_mat_velocidade.set_shader_parameter("intensidade", lerpf(atual, alvo, 1.0 - exp(-3.0 * delta)))


func altura_chao(_x: float, _z: float) -> float:
	return -60.0


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	if variante == "nebulosa":
		_eventos_nebulosa()
	else:
		_eventos_cinturao()


func _eventos_cinturao() -> void:
	_texto(60.0, "Atravesse o Cinturão de Ferro rumo a Verdânia", UI.COR_PRIMARIA)
	_onda(150.0, "drone", "v", 5)
	_onda(300.0, "drone", "linha", 6)
	_chuva_ev(420.0, 8)
	_aneis_ev(560.0, 5)
	_onda(660.0, "caca", "escolta", 3)
	_onda(820.0, "mina_espacial", "minas", 10)
	_item_ev(900.0, "laser", 0.0, 0.0)
	_onda(980.0, "drone", "circulo", 8)
	_texto(1080.0, "Anomalia gravitacional detectada!", Color(0.8, 0.55, 1.0))
	_item_ev(1120.0, "gravidade", -3.0, 0.0)
	_buraco_ev(1180.0, 32.0, 2.0, 6.0, 85.0)
	_onda(1350.0, "drone", "coluna", 6, {"x": -6.0})
	_onda(1470.0, "sentinela", "escolta", 3)
	_chuva_ev(1600.0, 12)
	_onda(1760.0, "caca", "escolta", 4, {"duracao": 11.0})
	_item_ev(1860.0, "escudo", 3.0, 0.0)
	_onda(1950.0, "drone", "cruzar", 6, {"lado": 1.0})
	_onda(2010.0, "drone", "cruzar", 6, {"lado": -1.0})
	_texto(2120.0, "Destroços da Estação Corsária", UI.COR_DESTAQUE)
	_onda(2200.0, "mina_espacial", "minas", 14)
	_aneis_ev(2330.0, 6)
	_item_ev(2420.0, "gravidade", 0.0, 3.0)
	_buraco_ev(2460.0, -24.0, -4.0, 7.0, 95.0)
	_onda(2620.0, "caca", "escolta", 4)
	_onda(2740.0, "drone", "v", 9)
	_item_ev(2820.0, "bomba", 0.0, 0.0)
	_chuva_ev(2900.0, 16)
	_onda(3020.0, "sentinela", "escolta", 4)
	_item_ev(3100.0, "laser", 0.0, 0.0)
	_buraco_ev(3150.0, 2.0, 22.0, 6.5, 90.0)
	_onda(3300.0, "drone", "circulo", 10)
	_onda(3420.0, "caca", "escolta", 5, {"duracao": 12.0})
	_item_ev(3600.0, "escudo", 0.0, 0.0)
	_item_ev(3640.0, "bomba", 4.0, 2.0)


func _eventos_nebulosa() -> void:
	_texto(60.0, "Entrando na Nebulosa Carmesim", Color(1.0, 0.5, 0.6))
	_onda(150.0, "drone", "v", 6)
	_onda(290.0, "cristal", "aleatorio", 3)
	_aneis_ev(400.0, 6)
	_item_ev(480.0, "gravidade", 0.0, 0.0)
	_buraco_ev(520.0, -28.0, 4.0, 6.0, 85.0)
	_onda(700.0, "caca", "escolta", 4)
	_onda(860.0, "mina_espacial", "minas", 12)
	_item_ev(950.0, "laser", 0.0, 0.0)
	_onda(1040.0, "cristal", "circulo", 5)
	_chuva_ev(1180.0, 10)
	_texto(1300.0, "Aglomerado de buracos negros à frente!", UI.COR_PERIGO)
	_item_ev(1340.0, "gravidade", 3.0, 0.0)
	_buraco_ev(1380.0, 30.0, -6.0, 6.0, 90.0)
	_buraco_ev(1520.0, -30.0, 8.0, 6.5, 90.0)
	_onda(1600.0, "drone", "circulo", 9)
	_onda(1760.0, "sentinela", "escolta", 4)
	_item_ev(1880.0, "escudo", 0.0, 0.0)
	_onda(1980.0, "cristal", "aleatorio", 5)
	_onda(2100.0, "drone", "cruzar", 7, {"lado": -1.0})
	_aneis_ev(2220.0, 7)
	_item_ev(2340.0, "gravidade", 0.0, 0.0)
	_buraco_ev(2380.0, 0.0, -20.0, 8.0, 110.0)
	_onda(2560.0, "caca", "escolta", 5, {"duracao": 12.0})
	_onda(2700.0, "mina_espacial", "minas", 16)
	_item_ev(2780.0, "bomba", 0.0, 2.0)
	_chuva_ev(2880.0, 14)
	_onda(3000.0, "cristal", "circulo", 7)
	_item_ev(3100.0, "gravidade", 0.0, 0.0)
	_buraco_ev(3150.0, 26.0, 10.0, 7.0, 95.0)
	_buraco_ev(3230.0, -26.0, -10.0, 7.0, 95.0)
	_onda(3380.0, "sentinela", "escolta", 5)
	_onda(3520.0, "drone", "v", 11)
	_onda(3640.0, "caca", "escolta", 5)
	_item_ev(3820.0, "escudo", 0.0, 0.0)
	_item_ev(3850.0, "bomba", 3.0, 2.0)


func _chuva_ev(d: float, n: int) -> void:
	_ev(d, _chuva_asteroides.bind(n))


## Asteroides que cruzam o caminho na diagonal.
func _chuva_asteroides(n: int) -> void:
	hud.aviso("CHUVA DE ASTEROIDES!", UI.COR_DESTAQUE, 2.0)
	Game.sfx.tocar("alerta", -10.0, 0.0)
	var lado := -1.0 if rng.randf() < 0.5 else 1.0
	for i in n:
		var s := rng.randf_range(1.6, 4.0)
		var z := trilho.position.z - rng.randf_range(170.0, 340.0)
		var pos := Vector3(lado * rng.randf_range(40.0, 75.0), rng.randf_range(-12.0, 12.0), z)
		var o := _asteroide(self, pos, s, true)
		o.deriva = Vector3(-lado * rng.randf_range(12.0, 22.0), rng.randf_range(-2.0, 2.0), rng.randf_range(0.0, 10.0))
		o.set_meta("temporario", true)
		get_tree().create_timer(14.0, false).timeout.connect(o.queue_free)


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "olho" if variante == "nebulosa" else "fragata"
	return c


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var nebulosa := variante == "nebulosa"
	# --- campo de asteroides decorativo (longe do caminho)
	var grupos := {}
	var qtd := int((18 if nebulosa else 34) * dens) + 4
	for i in qtd:
		var x := r.randf_range(-380.0, 380.0)
		var y := r.randf_range(-170.0, 170.0)
		if absf(x) < 38.0 and absf(y) < 26.0:
			x += signf(x + 0.01) * 50.0
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(2.0, 9.0) * (1.0 + absf(x) / 140.0)
		var v := r.randi() % 5
		if not grupos.has(v):
			grupos[v] = []
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)) * Basis.from_scale(Vector3(s, s * r.randf_range(0.6, 1.0), s))
		(grupos[v] as Array).append(Transform3D(b, Vector3(x, y, z)))
	for v in grupos:
		multimesh(raiz, Modelos.malha_rocha(v), _mat_asteroide, grupos[v], [], false)
	# --- nebulosa: nuvens de gás e cristais flutuantes
	if nebulosa:
		for i in int(3 * dens) + 1:
			var q := MeshInstance3D.new()
			q.mesh = Modelos.quad()
			var cor: Color = _cores_nuvem[r.randi() % _cores_nuvem.size()]
			q.material_override = Modelos.shader_mat("nuvem_nebulosa", {"cor": cor, "intensidade": 0.55})
			var s := r.randf_range(70.0, 170.0)
			q.scale = Vector3(s, s * r.randf_range(0.6, 1.0), 1.0)
			var x := r.randf_range(-200.0, 200.0)
			q.position = Vector3(x, r.randf_range(-90.0, 90.0), r.randf_range(z1, z0))
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			raiz.add_child(q)
		var cristais: Array = []
		for i in int(12 * dens):
			var x := r.randf_range(-150.0, 150.0)
			var y := r.randf_range(-80.0, 80.0)
			if absf(x) < 30.0 and absf(y) < 20.0:
				continue
			var s := r.randf_range(1.0, 4.0)
			var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)) * Basis.from_scale(Vector3(s, s * 3.0, s))
			cristais.append(Transform3D(b, Vector3(x, y, r.randf_range(z1, z0))))
		if not cristais.is_empty():
			multimesh(raiz, _malha_cristal, _mat_cristal, cristais)
	elif indice % 14 == 7:
		_estacao_abandonada(raiz, r, (z0 + z1) * 0.5)
	# --- obstáculos no caminho
	if not trecho_livre_para_obstaculos(z0):
		return
	var chance := 0.5 if not nebulosa else 0.35
	if r.randf() < chance:
		for i in r.randi_range(1, 3):
			var s := r.randf_range(2.2, 6.5)
			var pos := Vector3(r.randf_range(-limite_x - 2.0, limite_x + 2.0), r.randf_range(limite_y_min - 1.0, limite_y_max + 1.0), r.randf_range(z1, z0))
			_asteroide(raiz, pos, s, false)
	if nebulosa and r.randf() < 0.18:
		_aglomerado_cristal(raiz, r, Vector3(r.randf_range(-12.0, 12.0), r.randf_range(-6.0, 6.0), (z0 + z1) * 0.5))


func _asteroide(pai: Node3D, pos: Vector3, s: float, temporario: bool) -> Obstaculo:
	var vis := MeshInstance3D.new()
	vis.mesh = Modelos.malha_rocha(randi() % 5)
	vis.material_override = _mat_asteroide
	vis.scale = Vector3(s, s * randf_range(0.7, 1.0), s * randf_range(0.8, 1.2))
	var vida := 4.0 if s < 3.8 else 12.0
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(s * 0.85)], pai, vida, 15.0 + s * 3.0)
	o.rotacao = Vector3(randf_range(-0.8, 0.8), randf_range(-0.8, 0.8), randf_range(-0.5, 0.5))
	o.pontos = 40 if s < 3.8 else 150
	if temporario:
		o.rotacao *= 2.0
	return o


## Aglomerado de cristais vivos (destrutível, vale muitos pontos).
func _aglomerado_cristal(raiz: Node3D, r: RandomNumberGenerator, pos: Vector3) -> void:
	var vis := Node3D.new()
	for i in 7:
		var d := Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)).normalized()
		Modelos.parte_dir(vis, _malha_cristal, _mat_cristal, d * 2.2, d, Vector3(1.6, r.randf_range(4.0, 7.0), 1.6))
	Modelos.parte(vis, Modelos.esfera(12), Modelos.brilho(Color(1.0, 0.4, 0.8), 4.0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 2.2)
	Modelos.desligar_sombras(vis)
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(4.2)], raiz, 10.0, 22.0)
	o.rotacao = Vector3(0.3, 0.5, 0.2)
	o.pontos = 300


## Estação espacial abandonada girando ao longe (marco visual).
func _estacao_abandonada(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var est := Node3D.new()
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	est.position = Vector3(lado * r.randf_range(110.0, 160.0), r.randf_range(-30.0, 50.0), z)
	est.rotation = Vector3(deg_to_rad(r.randf_range(-30, 30)), deg_to_rad(r.randf_range(0, 360)), 0)
	raiz.add_child(est)
	var giro := Modelos.pivo(est)
	Modelos.parte(giro, Modelos.toro(0.07, 64), _mat_metal, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 70.0)
	for i in 4:
		var a := TAU * i / 4.0
		Modelos.parte(giro, Modelos.cubo(), _mat_metal, Vector3(cos(a), sin(a), 0) * 17.0, Vector3(0, 0, rad_to_deg(a)), Vector3(34.0, 1.6, 1.6))
		Modelos.parte(giro, Modelos.esfera(8), Modelos.brilho(Color(1.0, 0.3, 0.15), 4.0), Vector3(cos(a), sin(a), 0) * 35.5, Vector3.ZERO, Vector3.ONE * 1.4)
	Modelos.parte(est, Modelos.cilindro(0.5, 16), _mat_metal, Vector3.ZERO, Vector3(90, 0, 0), Vector3(9.0, 26.0, 9.0))
	Modelos.parte(est, Modelos.esfera(16), Modelos.brilho(Color(0.4, 0.8, 1.0), 2.0), Vector3(0, 0, -13.5), Vector3.ZERO, Vector3.ONE * 5.0)
	# um pedaço do anel foi arrancado
	Modelos.parte(est, Modelos.cubo(), _mat_metal, Vector3(30, -40, 10), Vector3(20, 40, 60), Vector3(14, 3, 6))
	Modelos.desligar_sombras(est)
	var tw := giro.create_tween().set_loops()
	tw.tween_property(giro, "rotation:z", TAU, 40.0).from(0.0)

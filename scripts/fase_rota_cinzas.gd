class_name FaseRotaCinzas
extends FaseEspaco
## =============================================================================
##  CORREDOR DAS CINZAS — rota Ferrum → Ígnea (Ato II, a Guerra Intergaláctica).
##  Uma tempestade de cinzas no vácuo: nuvens de fuligem com bordas em brasa e
##  relâmpagos por dentro, meteoros em chamas (kamikazes) e rochas
##  incandescentes à deriva, e os estaleiros da Legião tomados pela Armada
##  Suprema — treliças partidas e cascos queimando no escuro.
##  Ao redor, esquadras da TEG e da Armada travam a batalha pelo corredor.
##  Chefe: ENCOURAÇADO FORNALHA, a nau-forja da Armada (fornalhas, torres,
##  chaminés).  Ígnea, o Planeta Vulcânico, cresce no horizonte.
## =============================================================================

var _mats: Dictionary = {}
var _batalha: ModelosIgnea.Batalha
var _nuvens: Array = []
var _relampago_cd := 3.0
var _avisou_portas := false


func _tipos_para_aquecer() -> Array:
	return ["meteoro", "drone", "caca", "sentinela", "mina_espacial"]


func _configurar_ambiente() -> void:
	super()
	variante = "cinzas"
	# céu: estrelas apagadas pela fuligem, brilho alaranjado da nebulosa de cinza
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_espaco", {
		"cor_nebula_a": Color(0.55, 0.12, 0.04), "cor_nebula_b": Color(1.0, 0.42, 0.1),
		"intensidade_nebula": 1.3, "brilho_estrelas": 0.45,
		"eixo_galaxia": Vector3(0.6, 0.8, 0.1), "semente": Vector3(8.0, 3.0, 5.0), "mostrar_sol": 1.0,
	})
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	ambiente.sky = ceu
	ambiente.ambient_light_color = Color(0.45, 0.22, 0.14)
	ambiente.ambient_light_energy = 0.5
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.17, 0.075, 0.045)
	ambiente.fog_density = 0.0019
	ambiente.fog_sky_affect = 0.15
	ambiente.volumetric_fog_density = 0.005
	ambiente.volumetric_fog_albedo = Color(0.6, 0.45, 0.4)
	ambiente.volumetric_fog_emission = Color(0.035, 0.01, 0.0)
	ambiente.volumetric_fog_length = 180.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.adjustment_enabled = true
	ambiente.adjustment_contrast = 1.06
	ambiente.adjustment_saturation = 1.05
	sol.light_color = Color(1.0, 0.72, 0.5)
	sol.light_energy = 1.5
	# fuligem passando (sensação de velocidade) e brasas soltas
	var fuligem := Efeitos.ambiente_particulas(Color(0.16, 0.13, 0.12, 0.5), int(140 * Game.densidade()), Vector3(50, 30, 90), 3.0, Vector3(0, 0, 6.0), false)
	fuligem.position = Vector3(0, 0, -60)
	trilho.add_child(fuligem)
	var brasas := Efeitos.ambiente_particulas(Color(1.0, 0.42, 0.1, 1.0), int(200 * Game.densidade()), Vector3(45, 30, 90), 0.16, Vector3(0, 0.3, 2.0))
	brasas.position = Vector3(0, 0, -60)
	trilho.add_child(brasas)
	_mats = ModelosIgnea.mats_padrao().duplicate()
	_mats["crosta"] = ModelosIgnea.mat_cache("crosta_espaco", "crosta", {"calor": 1.8, "cinza": 0.15, "escala": 0.4})
	_mats["magma"] = ModelosIgnea.mat_cache("magma_espaco", "magma", {"energia": 3.5, "casca": 0.45, "escala": 0.5})
	# a batalha pelo corredor (no espaço as naves explodem, não caem)
	_batalha = ModelosIgnea.Batalha.new()
	_batalha.fase = self
	_batalha.espaco = true
	_batalha.centro = Vector3(0, 30, -520)
	_batalha.faixa = Vector3(480, 150, 260)
	_batalha.tam_caca = 20.0
	add_child(_batalha)


func _physics_process(delta: float) -> void:
	super(delta)
	_relampago_cd -= delta
	if _relampago_cd <= 0.0:
		_relampago_cd = randf_range(2.0, 5.5)
		_relampago()
	if estado == "chefe" and is_instance_valid(chefe):
		_batalha.intensidade = 0.6
		if chefe.furioso and not _avisou_portas:
			_avisou_portas = true
			_radio("{ALA} — ALA DA TEG", "As comportas da forja abriram! Mire no fogo, {NOME}!", 6.0)


## Relâmpago dentro de uma nuvem de fuligem.
func _relampago() -> void:
	var vivas: Array = []
	for n in _nuvens:
		if is_instance_valid(n) and (n as Node3D).is_inside_tree():
			vivas.append(n)
	_nuvens = vivas
	if vivas.is_empty():
		return
	var nuvem := vivas[randi() % vivas.size()] as MeshInstance3D
	var m := nuvem.material_override as ShaderMaterial
	var tw := nuvem.create_tween()
	tw.tween_method(func(k: float) -> void: m.set_shader_parameter("relampago", k), 1.3, 0.0, 0.4)
	var c := nuvem.global_position
	var r := nuvem.scale.x * 0.35
	var a := c + Vector3(randf_range(-r, r), randf_range(-r, r), randf_range(-r, r) * 0.3)
	var b := c + Vector3(randf_range(-r, r), randf_range(-r, r), randf_range(-r, r) * 0.3)
	var anterior := a
	for i in range(1, 6):
		var p := a.lerp(b, i / 5.0) + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * r * 0.15
		ModelosIgnea.feixe(self, anterior, p, Color(0.75, 0.8, 1.0), 3.5, 0.25, 6.0)
		anterior = p
	Game.sfx.tocar("explosao", -26.0, 0.3)


func _radio(titulo: String, texto: String, dur: float = 8.0) -> void:
	if not is_inside_tree():
		return
	Game.sfx.tocar("alerta", -14.0, 0.0)
	hud.transmissao(Game.txt(titulo), Game.txt(texto), dur)


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(60.0, "Corredor das Cinzas: rumo a Ígnea", Color(1.0, 0.6, 0.25))
	_onda(150.0, "drone", "v", 5)
	_onda(290.0, "meteoro", "kamikaze", 3)
	_chuva_ev(400.0, 8)
	_aneis_ev(520.0, 5)
	_onda(620.0, "caca", "escolta", 3)
	_onda(820.0, "mina_espacial", "minas", 10)
	_ev(860.0, _radio.bind("{ALA} — ALA DA TEG", "Tenente {NOME}, olhe esse céu... a Armada transformou os estaleiros da Legião em forjas de guerra. Fique na minha asa e não pare por nada.", 9.0))
	_item_ev(900.0, "laser", 0.0, 0.0)
	_onda(980.0, "drone", "circulo", 8)
	_texto(1080.0, "Estaleiros da Legião tomados pela Armada", UI.COR_DESTAQUE)
	_onda(1150.0, "meteoro", "kamikaze", 4)
	_onda(1250.0, "sentinela", "escolta", 3)
	_chuva_ev(1380.0, 12)
	_item_ev(1500.0, "escudo", 0.0, 0.0)
	_onda(1560.0, "caca", "escolta", 4)
	_onda(1680.0, "drone", "cruzar", 6, {"lado": 1.0})
	_onda(1740.0, "drone", "cruzar", 6, {"lado": -1.0})
	_ev(1880.0, _radio.bind("ALMIRANTE VEGA — COMANDO DA TEG", "Esquadras Fênix e Aurora, segurem o corredor aberto! {NOME}, a nau-forja está à frente: é ela que abastece a Armada em Ígnea. Afunde-a.", 9.0))
	_onda(2050.0, "mina_espacial", "minas", 14)
	_onda(2200.0, "meteoro", "kamikaze", 5)
	_aneis_ev(2300.0, 6)
	_onda(2400.0, "sentinela", "escolta", 4)
	_chuva_ev(2500.0, 16)
	_onda(2620.0, "caca", "escolta", 4, {"duracao": 11.0})
	_item_ev(2750.0, "bomba", 0.0, 0.0)
	_onda(2800.0, "drone", "v", 9)
	_ev(2950.0, _radio.bind("{ALA} — ALA DA TEG", "Contato pesado à frente! É o Encouraçado Fornalha, {NOME}... está fundindo os destroços das nossas naves!", 7.0))
	_onda(3000.0, "meteoro", "kamikaze", 6)
	_onda(3100.0, "sentinela", "escolta", 5)
	_chuva_ev(3250.0, 14)
	_onda(3400.0, "drone", "circulo", 10)
	_onda(3500.0, "caca", "escolta", 5)
	_item_ev(3650.0, "escudo", 0.0, 0.0)
	_item_ev(3680.0, "bomba", 3.0, 2.0)
	_texto(3800.0, "Assinatura térmica gigantesca à frente!", UI.COR_PERIGO)


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "encouracado"
	return c


func _ao_derrotar_chefe() -> void:
	get_tree().create_timer(1.2).timeout.connect(_radio.bind("{ALA} — ALA DA TEG", "A nau-forja afundou nas cinzas! Corredor aberto, {NOME}. Ígnea está logo ali.", 6.0))
	super()


## Chuva de meteoros em chamas cruzando o corredor na diagonal.
func _chuva_asteroides(n: int) -> void:
	hud.aviso("CHUVA DE METEOROS!", UI.COR_PERIGO, 2.0)
	Game.sfx.tocar("alerta", -10.0, 0.0)
	var lado := -1.0 if rng.randf() < 0.5 else 1.0
	for i in n:
		var s := rng.randf_range(1.6, 3.6)
		var z := trilho.position.z - rng.randf_range(170.0, 340.0)
		var pos := Vector3(lado * rng.randf_range(40.0, 75.0), rng.randf_range(-12.0, 12.0), z)
		var o := _rocha(self, pos, s, true)
		o.deriva = Vector3(-lado * rng.randf_range(12.0, 22.0), rng.randf_range(-2.0, 2.0), rng.randf_range(0.0, 10.0))
		get_tree().create_timer(14.0, false).timeout.connect(o.queue_free)


## Rocha incandescente (esculpida) com rastro de fogo opcional.
func _rocha(pai: Node3D, pos: Vector3, s: float, fogo: bool) -> Obstaculo:
	var vis := Node3D.new()
	var piv := Modelos.pivo(vis)
	var nome := "meteoro_corpo" if randf() < 0.35 else "pedra_%d" % (randi() % 3)
	var base := 2.2 if nome == "meteoro_corpo" else 1.0
	piv.scale = Vector3(s, s * randf_range(0.75, 1.0), s * randf_range(0.85, 1.15)) / base
	piv.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	ModelosIgnea.por(piv, ModelosIgnea.malhas(), nome, _mats, false)
	if fogo:
		ModelosIgnea.rastro_fogo(vis, s * 0.7, 22)
	var vida := 4.0 if s < 3.0 else 10.0
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(s * 0.85)], pai, vida, 15.0 + s * 3.0)
	o.rotacao = Vector3(randf_range(-0.8, 0.8), randf_range(-0.8, 0.8), randf_range(-0.5, 0.5)) * (2.0 if fogo else 1.0)
	o.pontos = 40 if s < 3.0 else 150
	return o


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
func _espalhar(raiz: Node3D, peca: String, transforms: Array) -> void:
	if transforms.is_empty():
		return
	var hi := ModelosIgnea.malhas()
	var prefixo := peca + "__"
	for nome in hi:
		var s := String(nome)
		if s.begins_with(prefixo):
			var campo := s.substr(prefixo.length()).get_slice("__", 0)
			multimesh(raiz, hi[nome], _mats.get(campo, _mats["crosta"]), transforms, [], false)


func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var d := -z0
	# --- campo de rochas incandescentes (longe do caminho)
	var grupos := {}
	for i in int(26 * dens) + 4:
		var x := r.randf_range(-380.0, 380.0)
		var y := r.randf_range(-170.0, 170.0)
		if absf(x) < 40.0 and absf(y) < 28.0:
			x += signf(x + 0.01) * 50.0
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(2.5, 10.0) * (1.0 + absf(x) / 150.0)
		var nome := "pedra_%d" % (r.randi() % 3) if r.randf() < 0.75 else "meteoro_corpo"
		if nome == "meteoro_corpo":
			s *= 0.45
		if not grupos.has(nome):
			grupos[nome] = []
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)) * Basis.from_scale(Vector3(s, s * r.randf_range(0.6, 1.0), s))
		(grupos[nome] as Array).append(Transform3D(b, Vector3(x, y, z)))
	for nome in grupos:
		_espalhar(raiz, nome, grupos[nome])
	# --- nuvens de fuligem
	for i in int(1.2 * dens) + 1:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var nuvem := MeshInstance3D.new()
		nuvem.mesh = Modelos.quad()
		nuvem.material_override = ModelosIgnea.material("fuligem", {"semente": r.randf() * 50.0, "alfa": r.randf_range(0.6, 0.9), "borda": r.randf_range(0.3, 0.9)})
		var s := r.randf_range(90.0, 220.0)
		nuvem.scale = Vector3(s, s * r.randf_range(0.6, 0.9), 1.0)
		nuvem.position = Vector3(lado * r.randf_range(70.0, 260.0), r.randf_range(-120.0, 120.0), r.randf_range(z1, z0))
		nuvem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nuvem.extra_cull_margin = s
		raiz.add_child(nuvem)
		_nuvens.append(nuvem)
	# --- estaleiro da Legião em ruínas (marco ao fundo)
	if indice % 9 == 4 or (d > 1080.0 and d < 1700.0 and indice % 3 == 0):
		_estaleiro(raiz, r, (z0 + z1) * 0.5)
	# --- destroços à deriva (naves abatidas na batalha)
	if r.randf() < 0.35:
		_destroco_fundo(raiz, r, (z0 + z1) * 0.5)
	# --- obstáculos no caminho
	if not trecho_livre_para_obstaculos(z0):
		return
	var sorteio := r.randf()
	var zc := (z0 + z1) * 0.5
	if sorteio < 0.35:
		for i in r.randi_range(1, 3):
			var s := r.randf_range(2.2, 5.5)
			var pos := Vector3(r.randf_range(-limite_x - 2.0, limite_x + 2.0), r.randf_range(limite_y_min - 1.0, limite_y_max + 1.0), r.randf_range(z1, z0))
			_rocha(raiz, pos, s, false)
	elif sorteio < 0.47:
		_viga(raiz, r, zc)
	elif sorteio < 0.6:
		_casco_deriva(raiz, r, Vector3(r.randf_range(-12.0, 12.0), r.randf_range(-6.0, 6.0), zc))


## Viga de treliça de um estaleiro atravessando o corredor: passe por cima
## ou por baixo.
func _viga(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var y := (r.randf_range(-7.0, -3.0) if r.randf() < 0.5 else r.randf_range(3.0, 7.0))
	var vis := Node3D.new()
	var ang := r.randf_range(-0.25, 0.25)
	for k in 2:
		var piv := Modelos.pivo(vis)
		piv.basis = Basis(Vector3.UP, PI * 0.5 + ang) * Basis.from_scale(Vector3(3.2, 3.2, 3.2))
		var meio := Vector3(cos(ang), 0, -sin(ang))
		piv.position = meio * (-27.0 + k * 27.0)
		ModelosIgnea.por(piv, ModelosIgnea.malhas(), "trelica_0", _mats, false)
	# luzes de posição piscando nas pontas
	for ponta in [-1.0, 1.0]:
		var luz := Modelos.parte(vis, Modelos.quad(), ModelosIgnea.material("clarao", {"cor": Color(1.0, 0.2, 0.05), "energia": 3.0}), Vector3(cos(ang), 0, -sin(ang)) * 28.0 * ponta, Vector3.ZERO, Vector3.ONE * 2.0)
		luz.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var b := Basis(Vector3.UP, ang)
	criar_obstaculo(Vector3(0, y, z), vis, [Obstaculo.caixa(Vector3(56.0, 5.2, 5.2), Vector3.ZERO, b)], raiz)


## Pedaço de casco girando devagar no caminho (destrutível).
func _casco_deriva(raiz: Node3D, r: RandomNumberGenerator, pos: Vector3) -> void:
	var vis := Node3D.new()
	var piv := Modelos.pivo(vis)
	var s := r.randf_range(1.3, 1.8)
	piv.scale = Vector3.ONE * s
	piv.position = Vector3(0, -1.4 * s, 0)
	ModelosIgnea.por(piv, ModelosIgnea.malhas(), "casco_frag_%d" % (r.randi() % 2), _mats, false)
	var fogo := Efeitos.ambiente_particulas(Color(1.0, 0.45, 0.1, 1.0), 20, Vector3(1.5, 0.5, 1.5), 0.5, Vector3(0, 1.5, 0))
	fogo.lifetime = 1.2
	fogo.preprocess = 1.2
	fogo.visibility_aabb = AABB(Vector3(-8, -6, -8), Vector3(16, 16, 16))
	vis.add_child(fogo)
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(3.6 * s)], raiz, 10.0, 22.0)
	o.rotacao = Vector3(r.randf_range(-0.5, 0.5), r.randf_range(-0.8, 0.8), r.randf_range(-0.4, 0.4))
	o.pontos = 250


## Estaleiro da Legião em ruínas: doca de treliças partidas, cascos pela
## metade e fogo nas soldas (fundo da cena).
func _estaleiro(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var est := Node3D.new()
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	est.position = Vector3(lado * r.randf_range(90.0, 150.0), r.randf_range(-40.0, 40.0), z)
	est.rotation = Vector3(r.randf_range(-0.3, 0.3), r.randf_range(-0.6, 0.6), r.randf_range(-0.4, 0.4))
	raiz.add_child(est)
	var hi := ModelosIgnea.malhas()
	# a doca: quatro longarinas e anéis transversais (alguns partidos)
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var piv := Modelos.pivo(est, Vector3(cos(a) * 16.0, sin(a) * 16.0, -40.0))
		piv.scale = Vector3.ONE * 5.0
		piv.rotation.z = a
		if r.randf() < 0.8:
			ModelosIgnea.por(piv, hi, "trelica_%d" % (i % 2), _mats, false)
	for k in 3:
		for i in 4:
			if r.randf() < 0.25:
				continue
			var a := TAU * i / 4.0
			var piv := Modelos.pivo(est, Vector3(cos(a + PI * 0.25) * 11.0, sin(a + PI * 0.25) * 11.0, -30.0 + k * 22.0))
			piv.basis = Basis(Vector3.BACK, a + PI * 0.75) * Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3.ONE * 2.8)
			ModelosIgnea.por(piv, hi, "trelica_1", _mats, false)
	# casco pela metade dentro da doca
	var casco := Modelos.pivo(est, Vector3(0, 0, -5.0))
	casco.scale = Vector3.ONE * 4.5
	casco.rotation = Vector3(0.2, r.randf() * TAU, 0.3)
	ModelosIgnea.por(casco, hi, "casco_frag_%d" % (r.randi() % 2), _mats, false)
	# soldas em brasa e faíscas
	for i in 2:
		var f := Efeitos.ambiente_particulas(Color(1.0, 0.55, 0.15, 1.0), 26, Vector3(2, 2, 2), 0.6, Vector3(0, -2.0, 0))
		f.lifetime = 1.6
		f.preprocess = 1.6
		f.position = Vector3(r.randf_range(-14, 14), r.randf_range(-14, 14), r.randf_range(-35, 30))
		f.visibility_aabb = AABB(Vector3(-10, -10, -10), Vector3(20, 20, 20))
		est.add_child(f)
	for i in 4:
		var luz := Modelos.parte(est, Modelos.quad(), ModelosIgnea.material("clarao", {"cor": Color(1.0, 0.18, 0.05) if i % 2 == 0 else Color(1.0, 0.6, 0.2), "energia": 3.5}),
			Vector3(r.randf_range(-18, 18), r.randf_range(-18, 18), r.randf_range(-40, 30)), Vector3.ZERO, Vector3.ONE * 4.0)
		luz.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tw := luz.create_tween().set_loops()
		tw.tween_callback(luz.set_visible.bind(false)).set_delay(r.randf_range(0.4, 0.9))
		tw.tween_callback(luz.set_visible.bind(true)).set_delay(r.randf_range(0.4, 0.9))
	ModelosIgnea.coluna_fumaca(est, est.global_position + Vector3(0, 6, -5), 9.0, 40.0)


## Destroço de nave abatida girando ao longe, ainda queimando.
func _destroco_fundo(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var no := Node3D.new()
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	no.position = Vector3(lado * r.randf_range(45.0, 140.0), r.randf_range(-60.0, 60.0), z)
	raiz.add_child(no)
	var piv := Modelos.pivo(no)
	piv.scale = Vector3.ONE * r.randf_range(2.5, 4.5)
	piv.rotation = Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)
	ModelosIgnea.por(piv, ModelosIgnea.malhas(), ("casco_frag_%d" if r.randf() < 0.65 else "trelica_%d") % (r.randi() % 2), _mats, false)
	var fogo := Efeitos.ambiente_particulas(Color(1.0, 0.45, 0.1, 1.0), 18, Vector3(2, 1, 2), 1.0, Vector3(0, 1.0, 0))
	fogo.lifetime = 1.5
	fogo.preprocess = 1.5
	fogo.visibility_aabb = AABB(Vector3(-10, -10, -10), Vector3(20, 20, 20))
	no.add_child(fogo)
	var tw := piv.create_tween().set_loops()
	var eixo := Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)).normalized()
	tw.tween_method(func(a: float) -> void: piv.basis = Basis(eixo, a) * Basis.from_scale(piv.scale), 0.0, TAU, r.randf_range(30.0, 60.0))

class_name FaseDeserto
extends FaseBase
## =============================================================================
##  ARENÁRIA — Ruínas da Areia Rubra (Planeta Deserto, Ato II).
##
##  Cânion de arenito cor de ferrugem com paredões estratificados, dunas com
##  marcas de vento, ruínas de uma civilização antiga (colunatas, obeliscos,
##  cabeças colossais meio enterradas, pilonos), escavações da Legião e, no
##  céu, a guerra entre a TEG e a Armada Suprema — com destroços de naves
##  abatidas enterrados nas dunas. Uma tempestade de areia vai e vem.
##  Prisioneiros: Arenitas em sarcófagos gradeados (e a Dra. Lira Soren).
##  Chefe: KHEPRAX, O ESCARAVELHO-REI.
##
##  CAPITAL — SERAKHET, a Necrópole das Esferas (ModelosCapitalArenaria,
##  modelos3d/capital_arenaria.glb), só no modo história: depois do mural,
##  uma avenida de escaravelhos de pedra leva ao PORTÃO DAS PATAS (D_PORTAO):
##  duas patas de bronze erguendo a Esfera Solar sobre o cânion. Lá dentro,
##  túmulos-esfera nas encostas, pontes de contas com sarcófagos dourados (a
##  nobreza arenita) e braseiros pendurados, colunas de contas no caminho e,
##  no fim, a arena do Kheprax: colunata de contas dos dois lados e a Esfera
##  do Trono erguida sobre o cânion por seis patas fincadas nas encostas
##  (acompanha o trilho durante a luta). A luz fica mais funda, cor de brasa; a fauna
##  selvagem fica na periferia. Incursão livre e arcade: só a periferia.
##  --sem_capital desliga a capital.
## =============================================================================

const ROCHAS := ["rocha0", "rocha1", "rocha2"]
const D_MURAL := 3470.0
const D_LIRA := 3330.0
const D_PORTAIS := [1230.0, 3060.0]
const D_CABECAS := [640.0, 2620.0]
const D_ESCAVACOES := [900.0, 1960.0, 4010.0]

var guerra: ModelosArenaria.Guerra
var _tempestade := 0.0
var _tempestade_alvo := 0.0
var _rajada := 0.0
var _areia_vento: GPUParticles3D
var _ceu_mat: ShaderMaterial
var _fog_base := 0.0018
var _vol_base := 0.004
## Vida selvagem e cenário vivo (FaunaArenaria). null com --sem_fauna e
## --sem_ambiente_vivo juntos.
var fauna: FaunaArenaria = null

## --- SERAKHET (capital) ---
const D_AVENIDA := 3380.0     # escaravelhos de pedra ladeando o caminho até o portão
const D_PORTAO := 3560.0      # o Portão das Patas (chegada à capital)
const D_PONTES := [3830.0, 4100.0, 4370.0]
const D_TRONO := 5020.0       # a Esfera do Trono, ao fundo da arena
const ESC_PORTAO := 4.0
const ESC_PONTE := 4.5
const Y_PONTE := -2.0
const ESC_TRONO := 3.4
const Y_TRONO := -11.0         # base da peça: a esfera fica no alto, as patas somem nas encostas
var _capital := false
var _kc := -1.0
var _trono: Node3D = null
var _trono_segue := false
## [nó, distância]: marcos fixos da capital, soltos depois de passar
var _capital_nos: Array = []


func _configurar_ambiente() -> void:
	tema = "deserto"
	altura_trilho = 20.0
	var ceu := Sky.new()
	_ceu_mat = ModelosArenaria.material("ceu", {})
	ceu.sky_material = _ceu_mat
	ceu.radiance_size = Sky.RADIANCE_SIZE_128
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ambiente.ambient_light_energy = 0.7
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.92, 0.62, 0.4)
	ambiente.fog_density = _fog_base
	ambiente.fog_aerial_perspective = 0.55
	ambiente.fog_sky_affect = 0.15
	ambiente.volumetric_fog_density = _vol_base
	ambiente.volumetric_fog_albedo = Color(0.95, 0.68, 0.42)
	ambiente.volumetric_fog_anisotropy = 0.55
	ambiente.volumetric_fog_length = 180.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.adjustment_enabled = true
	ambiente.adjustment_saturation = 1.1
	ambiente.adjustment_contrast = 1.08
	sol.light_color = Color(1.0, 0.86, 0.66)
	sol.light_energy = 2.3
	sol.rotation_degrees = Vector3(-34, -24, 0)
	sol.light_volumetric_fog_energy = 1.6
	# chão: cânion fundo de arenito com dunas no leito
	terreno = Terreno.new()
	var p := {"t_base": 0.0, "t_amp": 1.5, "t_canyon_ini": 38.0, "t_canyon_fim": 92.0,
		"t_canyon_alt": 88.0, "t_vale": 4.0, "t_meandro": 30.0}
	terreno.configurar(p, {})
	var m := ModelosArenaria.material("areia", terreno.params)
	terreno.material = m
	terreno.material_override = m
	add_child(terreno)
	# areia soprada pelo vento (fica forte na tempestade)
	_areia_vento = _criar_vento()
	trilho.add_child(_areia_vento)
	# guerra no céu
	guerra = ModelosArenaria.Guerra.new()
	guerra.y_min = 70.0
	guerra.y_max = 240.0
	guerra.chao = -30.0
	trilho.add_child(guerra)
	guerra.iniciar(self)
	# fauna e cenário vivo (os bichos só com modelos3d/fauna_areia_cristal.glb)
	fauna = FaunaArenaria.instalar(self)
	# a capital: só no modo história (incursão livre e arcade ficam na periferia)
	_capital = ModelosCapitalArenaria.tem_glb() and not exploracao and not Game.modo_arcade \
			and not Game.args.has("sem_capital")
	if _capital:
		_montar_capital()


## "deserto" (vento): sem síntese própria no sfx.gd cai no zumbido padrão.
func _som_ambiente() -> String:
	return "deserto"


func _tipos_para_aquecer() -> Array:
	return ["escaravelho", "verme_areia", "abutre", "obelisco", "mina_areia", "drone", "caca"]


## Além dos tipos, compila os materiais da capital (pedra, bronze, brasa).
func _aquecer_shaders() -> void:
	if _capital:
		var n := ModelosCapitalArenaria.aquecer()
		add_child(n)
		n.position = trilho.position + Vector3(6, -2, -32)
		get_tree().create_timer(0.3, false).timeout.connect(n.queue_free)
	super()


func _criar_vento() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = int(1400 * Game.densidade()) + 200
	p.lifetime = 1.6
	p.preprocess = 1.0
	p.visibility_aabb = AABB(Vector3(-70, -40, -120), Vector3(140, 80, 160))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(60, 22, 70)
	pm.direction = Vector3(-1.0, -0.05, 0.6)
	pm.spread = 8.0
	pm.initial_velocity_min = 38.0
	pm.initial_velocity_max = 60.0
	pm.gravity = Vector3(0, -1.0, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	var g := Gradient.new()
	g.set_color(0, Color(0.95, 0.7, 0.45, 0.0))
	g.set_color(1, Color(0.95, 0.7, 0.45, 0.0))
	g.add_point(0.25, Color(0.98, 0.76, 0.5, 0.55))
	g.add_point(0.75, Color(0.9, 0.62, 0.38, 0.45))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.vertex_color_use_as_albedo = true
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mt.billboard_keep_scale = true
	mt.albedo_texture = Efeitos.textura_suave()
	q.material = mt
	p.draw_pass_1 = q
	p.position = Vector3(20, 0, -40)
	p.amount_ratio = 0.15
	return p


## A bomba também assusta (e fere) os bichos por perto.
func explodir_bomba(pos: Vector3) -> void:
	super(pos)
	if fauna != null:
		fauna.explosao(pos)


## Rajada súbita da tempestade (usada pelo Kheprax).
func rajada_tempestade(segundos: float) -> void:
	_rajada = maxf(_rajada, segundos)


func _process(delta: float) -> void:
	var alvo := maxf(_tempestade_alvo, 0.5 if _rajada > 0.0 else 0.0)
	_rajada = maxf(_rajada - delta, 0.0)
	_tempestade = move_toward(_tempestade, alvo, delta * 0.35)
	var k := _tempestade
	# na capital a luz afunda para cor de brasa (a tempestade continua por cima)
	var kc := smoothstep(D_PORTAO - 150.0, D_PORTAO + 250.0, distancia) if _capital else 0.0
	ambiente.fog_density = lerpf(lerpf(_fog_base, 0.0025, kc), 0.016, k)
	ambiente.volumetric_fog_density = lerpf(lerpf(_vol_base, 0.0052, kc), 0.03, k)
	ambiente.fog_light_color = Color(0.92, 0.62, 0.4).lerp(Color(0.97, 0.47, 0.24), kc).lerp(Color(0.85, 0.5, 0.28), k)
	_ceu_mat.set_shader_parameter("poeira", k * 0.85)
	sol.light_energy = lerpf(lerpf(2.3, 2.05, kc), 1.1, k)
	if _capital:
		_atmosfera_capital(kc)
		_processar_capital()
	if _areia_vento:
		_areia_vento.amount_ratio = 0.15 + k * 0.85
	if guerra:
		guerra.intensidade = 1.0 - k * 0.6
		guerra.visible = k < 0.92


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(50.0, "Cânion de Arenária — sobrevoe as ruínas", UI.COR_SUCESSO)
	_ev(110.0, _fala.bind("ALA — {ALA}", "Tenente {NOME}, a frota da TEG segura a Armada lá em cima. O campo de prisioneiros fica no fim deste cânion. Eu cubro o céu, você desce!"))
	_onda(150.0, "escaravelho", "escolta", 3)
	_onda(270.0, "abutre", "v", 5, {"y": 3.0})
	_aneis_ev(360.0, 5)
	_ev(430.0, _vermes.bind(2))
	_capsula_ev(520.0, -6.0, -1.0)
	_capsula_ev(545.0, 7.0, 2.0)
	_onda(600.0, "obelisco", "torres", 3)
	_onda(700.0, "mina_areia", "minas", 8)
	_onda(790.0, "abutre", "cruzar", 4, {"lado": 1.0})
	_onda(860.0, "drone", "linha", 6, {"y": 2.0})
	_texto(900.0, "Escavação da Legião! Eles saqueiam as ruínas", UI.COR_PERIGO)
	_capsula_ev(1000.0, 0.0, 3.0)
	_onda(1080.0, "escaravelho", "escolta", 4)
	_item_ev(1160.0, "escudo", 0.0, 1.0)
	_texto(1200.0, "Pilono antigo à frente: passe pelo vão!", UI.COR_DESTAQUE)
	_ev(1380.0, _vermes.bind(3))
	_ev(1480.0, _tempestade_ev.bind(1.0, "TEMPESTADE DE AREIA SE APROXIMANDO!"))
	_onda(1560.0, "abutre", "linha", 6, {"y": 2.0})
	_onda(1650.0, "mina_areia", "minas", 10)
	_capsula_ev(1760.0, -8.0, 0.0)
	_capsula_ev(1790.0, 8.0, 0.0)
	_ev(1900.0, _tempestade_ev.bind(0.0, "A tempestade está passando"))
	_onda(1980.0, "caca", "escolta", 3)
	_onda(2060.0, "obelisco", "torres", 4)
	_onda(2150.0, "escaravelho", "circulo", 6, {"y": 2.0})
	_aneis_ev(2420.0, 6)
	_onda(2500.0, "caca", "cruzar", 4, {"lado": -1.0})
	_texto(2600.0, "As cabeças dos antigos reis…", UI.COR_DESTAQUE)
	_ev(2700.0, _vermes.bind(3))
	_capsula_ev(2800.0, -5.0, 1.0)
	_capsula_ev(2830.0, 6.0, -1.0)
	_item_ev(2900.0, "vida", 0.0, 0.0)
	_ev(2960.0, _tempestade_ev.bind(1.0, "OUTRA TEMPESTADE! VOE POR INSTRUMENTOS!"))
	_onda(3010.0, "abutre", "v", 6, {"y": 2.0})
	_onda(3150.0, "escaravelho", "escolta", 4)
	if _capital:
		# a tempestade abre um pouco antes: a avenida e o Portão das Patas surgem da poeira
		_ev(3140.0, _tempestade_ev.bind(0.0, "A AREIA ASSENTA... SERAKHET À FRENTE"))
	else:
		_ev(3250.0, _tempestade_ev.bind(0.0, ""))
	_ev(D_LIRA - 160.0, _fala.bind("SINAL DA TEG", "Tenente {NOME}, há um transmissor da TEG dentro de um dos sarcófagos à frente. É um dos nossos! Atire na grade para libertar."))
	_ev(D_LIRA, _criar_lira)
	if _capital:
		_eventos_capital()
		return
	_onda(3600.0, "obelisco", "torres", 3)
	_onda(3650.0, "mina_areia", "minas", 8)
	_ev(3780.0, _vermes.bind(4))
	_onda(3900.0, "drone", "circulo", 8)
	_capsula_ev(3960.0, 0.0, 2.0)
	_onda(4100.0, "escaravelho", "escolta", 5)
	_onda(4250.0, "abutre", "cruzar", 5, {"lado": 1.0})
	_item_ev(4380.0, "escudo", 0.0, 2.0)
	_ev(4450.0, _presagio)


func _fala(titulo: String, texto: String) -> void:
	hud.transmissao(Game.txt(titulo), Game.txt(texto), 8.0)


func _tempestade_ev(alvo: float, msg: String) -> void:
	_tempestade_alvo = alvo
	if msg != "":
		hud.aviso(msg, UI.COR_PERIGO if alvo > 0.5 else UI.COR_SUCESSO, 2.5)
		Game.sfx.tocar("alerta", -8.0, 0.0)


func _presagio() -> void:
	hud.aviso("ALGO ENORME SE MOVE SOB AS DUNAS…", UI.COR_PERIGO, 3.0)
	tremer(0.8)
	Game.sfx.tocar("giro", -4.0, 0.0)


## Vermes da areia: a duna estufa, depois eles saltam do chão contra a nave.
func _vermes(n: int) -> void:
	hud.aviso_curto("VERMES SOB A AREIA!", UI.COR_PERIGO)
	for i in n:
		var x := clampf(jogador.position.x + rng.randf_range(-12.0, 12.0), -limite_x, limite_x)
		var z := trilho.position.z - 120.0 - i * 26.0
		var chao := terreno.altura(x, z)
		var pos := Vector3(x, chao - 4.0, z)
		_poeira(Vector3(x, chao + 1.0, z))
		criar_inimigo("verme_areia", pos, "kamikaze", {})


func _poeira(pos: Vector3) -> void:
	var p := Efeitos.ambiente_particulas(Color(0.86, 0.6, 0.36, 0.7), 60, Vector3(4, 1, 4), 3.5, Vector3(0, 6.0, 0), false)
	p.one_shot = true
	p.explosiveness = 0.8
	p.lifetime = 2.2
	add_child(p)
	p.position = pos
	p.emitting = true
	get_tree().create_timer(3.0, false).timeout.connect(p.queue_free)


## A Dra. Lira Soren está num dos sarcófagos (com o transmissor da TEG aceso).
func _criar_lira() -> void:
	var vis := ModelosArenaria.sarcofago(true, true)
	var pos := Vector3(3.0, altura_trilho + 1.0, trilho.position.z - 170.0)
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(2.8)], null, 4.0, 6.0)
	o.pontos = 1000
	o.explodir = false
	o.ao_destruir = _libertar_lira
	capsulas_criadas += 1
	var farol := OmniLight3D.new()
	farol.light_color = Color(0.3, 0.75, 1.0)
	farol.light_energy = 5.0
	farol.omni_range = 14.0
	farol.position = Vector3(0, 3.6, 0)
	vis.add_child(farol)


func _libertar_lira(pos: Vector3) -> void:
	_libertar(pos)
	hud.transmissao("DRA. LIRA SOREN — CIÊNCIA DA TEG", Game.txt("Tenente {NOME}! Achei que ninguém viria. Estou bem — e decifrei parte destas ruínas. Voe até o grande mural no paredão: você precisa ver o que os antigos gravaram."), 8.0)


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "kheprax"
	# depuração: --matar_chefe=SEGUNDOS derrota o chefe sozinho
	if Game.args.has("matar_chefe"):
		get_tree().create_timer(float(Game.args["matar_chefe"]), false).timeout.connect(_matar_chefe_depuracao)
	return c


## A revelação da história (aos 74% do caminho) cai perto do portão da
## capital: espera o cartão "CAPITAL — ..." sair da tela antes de entrar.
func _revelar() -> void:
	if _capital and distancia < D_PORTAO + 170.0:
		var espera := (D_PORTAO + 210.0 - distancia) / maxf(velocidade_atual, 10.0)
		await get_tree().create_timer(maxf(espera, 0.5), false).timeout
		if not is_inside_tree() or estado != "jogando":
			return
	super()


## Testes (--auto): registra no console a vitória sobre o chefe.
func _ao_derrotar_chefe() -> void:
	if Game.args.has("auto"):
		print("CHEFE DERROTADO: %s aos %.0f m (%.0f s)" % [id_fase, distancia, _tempo])
	super()


## A Esfera do Trono passa a acompanhar o trilho: sempre ao fundo da arena.
func _iniciar_chefe() -> void:
	super()
	if _trono != null and is_instance_valid(_trono):
		seguir_trilho(_trono, _trono.position.z - trilho.position.z)
		_trono_segue = true
	# testes: --relatorio_chefe escreve a vida do chefe a cada 15 s
	if Game.args.has("relatorio_chefe"):
		var rel := Timer.new()
		rel.wait_time = 15.0
		rel.autostart = true
		add_child(rel)
		rel.timeout.connect(func() -> void:
			if chefe != null and is_instance_valid(chefe):
				print("CHEFE vida=%.0f aos %.0f s" % [chefe.hp_atual(), _tempo]))


func _matar_chefe_depuracao() -> void:
	if chefe == null or not is_instance_valid(chefe):
		return
	for p in chefe.partes:
		var parte := p as ParteChefe
		if not parte.destruida:
			parte.receber_dano(9999.0, parte.global_position)
	await get_tree().create_timer(1.0, false).timeout
	if chefe != null and is_instance_valid(chefe) and not chefe.nucleo.destruida:
		chefe.nucleo.receber_dano(9999.0, chefe.nucleo.global_position)


# -----------------------------------------------------------------------------
#  Cenário procedural (trechos de 50 m)
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	# a fauna selvagem fica na periferia (o vento e as miragens continuam)
	var na_capital := _capital and -z0 >= D_AVENIDA - 100.0
	if fauna != null and not na_capital:
		fauna.gerar_trecho(indice, z0, z1)
	if not ModelosArenaria.tem_glb():
		return
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var d0 := -z0
	var d1 := -z1
	# --- rochedos de arenito no alto dos paredões e no leito
	var pedras := {}
	var seixos := {}
	for nome in ROCHAS:
		pedras[nome] = []
		seixos[nome] = []
	for i in int(12 * dens) + 4:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(34.0, 170.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		var s := r.randf_range(4.0, 13.0)
		var b := Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(s * r.randf_range(0.8, 1.3), s * r.randf_range(0.8, 1.6), s))
		(pedras[ROCHAS[r.randi() % 3]] as Array).append(Transform3D(b, Vector3(x, chao - s * 0.25, z)))
	for i in int(8 * dens) + 2:
		var x := r.randf_range(-60.0, 60.0)
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(0.8, 2.6)
		var b := Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3.ONE * s)
		(seixos[ROCHAS[r.randi() % 3]] as Array).append(Transform3D(b, Vector3(x, terreno.altura(x, z) - s * 0.3, z)))
	for nome in ROCHAS:
		_multimesh_peca(raiz, nome, pedras[nome], true)
		_multimesh_peca(raiz, nome, seixos[nome], false, 260.0)
	# --- Serakhet: túmulos-esfera, avenida, pontes e obstáculos da capital
	var periferia := not (na_capital and d0 >= D_AVENIDA + 60.0)
	if na_capital:
		_capital_trecho(raiz, z0, z1, indice)
	# --- ruínas: colunatas ao longo do vale, tambores caídos e blocos
	if indice % 5 == 2 and d0 > 120.0 and periferia:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x0 := terreno.centro_canion(z0) + lado * r.randf_range(24.0, 32.0)
		var colunas: Array = []
		var quebradas: Array = []
		var blocos: Array = []
		for j in 5:
			var z := z0 - 6.0 - j * 9.0
			var x := x0 + r.randf_range(-0.6, 0.6)
			var t := Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3.ONE * 1.6), Vector3(x, terreno.altura(x, z) - 1.0, z))
			if r.randf() < 0.4:
				quebradas.append(t)
				var bz := z + r.randf_range(-3.0, 3.0)
				var bx := x - lado * r.randf_range(4.0, 9.0)
				blocos.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * 1.6), Vector3(bx, terreno.altura(bx, bz) + 0.4, bz)))
			else:
				colunas.append(t)
		_multimesh_peca(raiz, "coluna", colunas, true)
		_multimesh_peca(raiz, "coluna_quebrada", quebradas, true)
		var arq: Array = []
		for i in 4:
			var bx := x0 + r.randf_range(-8.0, 8.0)
			var bz := r.randf_range(z1, z0)
			arq.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3.ONE * r.randf_range(1.2, 2.2)), Vector3(bx, terreno.altura(bx, bz) - 0.3, bz)))
		_multimesh_peca(raiz, "bloco0", arq, false, 300.0)
		_multimesh_peca(raiz, "bloco1", blocos, false, 300.0)
	# --- obeliscos em pares marcando a antiga avenida
	if indice % 9 == 5 and periferia:
		for lado: float in [-1.0, 1.0]:
			var z := (z0 + z1) * 0.5
			var x := terreno.centro_canion(z) + lado * 36.0
			var ob := ModelosArenaria.cenario("obelisco_base")
			raiz.add_child(ob)
			ob.position = Vector3(x, terreno.altura(x, z) - 0.5, z)
			ob.scale = Vector3.ONE * 1.4
	# --- marcos
	for dc: float in D_CABECAS:
		if dc >= d0 and dc < d1:
			_cabeca_colossal(raiz, -dc, r)
	for dp: float in D_PORTAIS:
		if dp >= d0 and dp < d1:
			_portal(raiz, -dp)
	for de: float in D_ESCAVACOES:
		if de >= d0 and de < d1 and not (_capital and de >= D_AVENIDA):
			_escavacao(raiz, -de, r)
	if D_MURAL >= d0 and D_MURAL < d1:
		_mural(raiz, -D_MURAL)
	# --- destroços da guerra meio enterrados nas dunas
	if r.randf() < 0.16 and d0 > 60.0:
		_destroco(raiz, r, z0, z1)
	# --- pilares de arenito no caminho (obstáculos)
	if trecho_livre_para_obstaculos(z0) and indice % 7 == 3 and not na_capital:
		var z := (z0 + z1) * 0.5
		var x := terreno.centro_canion(z) + r.randf_range(-10.0, 10.0)
		var vis := Node3D.new()
		var s := r.randf_range(5.0, 6.5)
		var pil := ModelosArenaria.cenario("rocha1")
		vis.add_child(pil)
		pil.scale = Vector3(s * 1.3, s * 3.6, s * 1.3)
		pil.rotation.y = r.randf() * TAU
		var chao := terreno.altura(x, z)
		criar_obstaculo(Vector3(x, chao, z), vis, [Obstaculo.cilindro(s * 0.85, s * 6.4, Vector3(0, s * 3.2, 0))], raiz)


## MultiMesh por campo de uma peça do glb (mesmas transformações). Com
## alcance > 0 as cópias somem (com esmaecimento) além dessa distância.
func _multimesh_peca(pai: Node3D, peca: String, transforms: Array, sombra: bool = false, alcance: float = 0.0) -> void:
	if transforms.is_empty():
		return
	var m := ModelosArenaria.mats()
	for campo in ModelosArenaria.campos(peca):
		var malha := ModelosArenaria.malha(peca, campo)
		if malha:
			var mi := multimesh(pai, malha, m.get(campo, m["pedra"]), transforms, [], sombra)
			if alcance > 0.0:
				mi.visibility_range_end = alcance
				mi.visibility_range_end_margin = 30.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _cabeca_colossal(raiz: Node3D, z: float, r: RandomNumberGenerator) -> void:
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var x := terreno.centro_canion(z) + lado * 44.0
	var cab := ModelosArenaria.cenario("cabeca_colossal")
	raiz.add_child(cab)
	cab.position = Vector3(x, terreno.altura(x, z) - 7.0, z)
	cab.scale = Vector3.ONE * 3.2
	cab.rotation = Vector3(0.12, -lado * 0.5, lado * 0.15)


func _portal(raiz: Node3D, z: float) -> void:
	var x := terreno.centro_canion(z)
	var chao := terreno.altura(x, z)
	var por := ModelosArenaria.cenario("portal")
	var s := 3.4
	por.scale = Vector3.ONE * s
	var vis := Node3D.new()
	vis.add_child(por)
	var formas: Array = []
	for lado: float in [-1.0, 1.0]:
		formas.append(Obstaculo.caixa(Vector3(3.2 * s, 5.8 * s, 2.4 * s), Vector3(lado * 3.5 * s, 2.9 * s, 0)))
	criar_obstaculo(Vector3(x, chao - 1.5, z), vis, formas, raiz)
	for lado: float in [-1.0, 1.0]:
		var tocha := OmniLight3D.new()
		tocha.light_color = Color(1.0, 0.6, 0.25)
		tocha.light_energy = 3.0
		tocha.omni_range = 22.0
		tocha.position = Vector3(x + lado * 9.0, chao + 6.0, z - 6.0)
		raiz.add_child(tocha)


func _mural(raiz: Node3D, z: float) -> void:
	var lado := 1.0
	var c := terreno.centro_canion(z)
	var x := c + lado * 30.0
	var mural := ModelosArenaria.cenario("mural_galaxia")
	raiz.add_child(mural)
	mural.scale = Vector3.ONE * 3.4
	mural.position = Vector3(x, terreno.altura(x, z) - 1.5, z)
	# a face (-Z) se volta para o trilho e para quem chega
	mural.rotation.y = PI * 0.5 + 0.55
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.45, 0.8, 1.0)
	luz.light_energy = 6.0
	luz.omni_range = 26.0
	luz.position = mural.position + Vector3(-8.0, 12.0, 4.0)
	raiz.add_child(luz)
	for lado2: float in [-1.0, 1.0]:
		var col := ModelosArenaria.cenario("coluna")
		raiz.add_child(col)
		col.scale = Vector3.ONE * 2.2
		var cx := x - 6.0
		var cz := z + lado2 * 13.0
		col.position = Vector3(cx, terreno.altura(cx, cz) - 1.0, cz)


func _escavacao(raiz: Node3D, z: float, r: RandomNumberGenerator) -> void:
	for lado: float in [-1.0, 1.0]:
		var x := terreno.centro_canion(z) + lado * r.randf_range(26.0, 34.0)
		var g := ModelosArenaria.cenario("guindaste")
		raiz.add_child(g)
		g.scale = Vector3.ONE * 2.2
		g.position = Vector3(x, terreno.altura(x, z) - 0.5, z)
		g.rotation.y = PI * 0.5 * lado + r.randf_range(-0.3, 0.3)
		var pf := ModelosArenaria.cenario("perfuratriz")
		raiz.add_child(pf)
		var zp := z - 22.0
		var xp := x + lado * 8.0
		pf.scale = Vector3.ONE * 2.0
		pf.position = Vector3(xp, terreno.altura(xp, zp) - 0.3, zp)
		pf.rotation.y = r.randf() * TAU
		var luz := OmniLight3D.new()
		luz.light_color = Color(1.0, 0.3, 0.12)
		luz.light_energy = 4.0
		luz.omni_range = 18.0
		luz.position = Vector3(xp, terreno.altura(xp, zp) + 10.0, zp)
		raiz.add_child(luz)
		# blocos arrancados das ruínas, empilhados
		var pilha: Array = []
		for i in 6:
			var bx := x + r.randf_range(-6.0, 6.0)
			var bz := z + r.randf_range(-10.0, 10.0)
			pilha.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3.ONE * r.randf_range(1.4, 2.2)), Vector3(bx, terreno.altura(bx, bz) + 0.6 + (i % 3) * 1.2, bz)))
		_multimesh_peca(raiz, "bloco0", pilha, false, 320.0)


func _destroco(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float) -> void:
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var z := r.randf_range(z1, z0)
	var x := terreno.centro_canion(z) + lado * r.randf_range(18.0, 70.0)
	var faccao := "teg" if r.randf() < 0.5 else "armada"
	var peca := "destroco0" if r.randf() < 0.6 else "destroco1"
	var d := ModelosArenaria.cenario(peca, faccao)
	raiz.add_child(d)
	var s := r.randf_range(1.6, 2.4)
	d.scale = Vector3.ONE * s
	d.position = Vector3(x, terreno.altura(x, z) - 2.2 * s, z)
	d.rotation = Vector3(r.randf_range(-0.35, 0.1), r.randf() * TAU, r.randf_range(-0.4, 0.4))
	if r.randf() < 0.6:
		var fumaca := Efeitos.ambiente_particulas(Color(0.2, 0.17, 0.15, 0.55), 40, Vector3(2, 1, 2), 9.0, Vector3(1.5, 4.0, 0), false)
		raiz.add_child(fumaca)
		fumaca.position = d.position + Vector3(0, 3.0 * s, 0)
		var brasa := OmniLight3D.new()
		brasa.light_color = Color(1.0, 0.45, 0.15)
		brasa.light_energy = 2.0
		brasa.omni_range = 10.0
		brasa.position = d.position + Vector3(0, 2.5 * s, 0)
		raiz.add_child(brasa)


# =============================================================================
#  SERAKHET — a Necrópole das Esferas (capital; só no modo história)
# =============================================================================
## Linha do tempo da capital (substitui a reta final da periferia).
func _eventos_capital() -> void:
	_ev(D_PORTAO - 420.0, _guarda_portao)
	_ev(D_PORTAO, _chegar_capital)
	_onda(3600.0, "escaravelho", "escolta", 5, {"duracao": 12.0})
	_texto(3745.0, "Sarcófagos dourados sob as pontes: a nobreza arenita!", UI.COR_SUCESSO)
	_onda(3680.0, "obelisco", "torres", 4)
	_onda(3730.0, "abutre", "v", 9, {"y": 2.0})
	_ev(D_PONTES[0] - 170.0, _sarcofago_elite.bind(4.0, 1.0, 0))
	_onda(3880.0, "mina_areia", "minas", 12)
	_ev(3940.0, _vermes.bind(4))
	_onda(4000.0, "caca", "escolta", 5, {"duracao": 12.0})
	_item_ev(4050.0, "escudo", 0.0, 2.0)
	_onda(D_PONTES[1] - 120.0, "obelisco", "torres", 4)
	_onda(4160.0, "drone", "circulo", 10)
	_onda(4230.0, "escaravelho", "circulo", 8, {"y": 2.0})
	_ev(4290.0, _vermes.bind(3))
	_ev(D_PONTES[2] - 170.0, _sarcofago_elite.bind(-5.0, 2.0, 2))
	_onda(4420.0, "abutre", "cruzar", 6, {"lado": -1.0})
	_onda(4480.0, "caca", "escolta", 4)
	_item_ev(4540.0, "escudo", 0.0, 2.0)
	_ev(4580.0, _presagio)


## Marcos fixos (existem desde o início e aparecem pela névoa): o Portão das
## Patas, as três pontes de contas e a Esfera do Trono.
func _montar_capital() -> void:
	var M := ModelosCapitalArenaria
	# --- o Portão das Patas (centrado entre o trilho e o meio do cânion)
	var zp := -D_PORTAO
	var xc := terreno.centro_canion(zp) * 0.45
	var portao := Node3D.new()
	portao.name = "PortaoDasPatas"
	portao.position = Vector3(xc, 0, zp)
	add_child(portao)
	var yb := minf(terreno.altura(xc - 36.0, zp), terreno.altura(xc + 36.0, zp)) - 1.5
	var p := M.montar("portao", true, 1800.0)
	p.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * ESC_PORTAO), Vector3(0, yb, 0))
	portao.add_child(p)
	# a Esfera Solar acesa por uma luz quente (a única luz dinâmica do portão)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.6, 0.25)
	luz.light_energy = 3.5
	luz.omni_range = 70.0
	luz.position = Vector3(0, yb + 30.6 * ESC_PORTAO, 6.0 * ESC_PORTAO)
	luz.distance_fade_enabled = true
	luz.distance_fade_begin = 500.0
	luz.distance_fade_length = 100.0
	portao.add_child(luz)
	# dois escaravelhos de pedra de guarda, à frente das patas
	var guardas: Array = []
	for lado in [-1.0, 1.0]:
		var gx: float = xc + lado * 30.0
		var gz := zp + 34.0
		guardas.append(Transform3D(Basis(Vector3.UP, PI - lado * 0.35).scaled(Vector3.ONE * 3.4),
				Vector3(gx - xc, terreno.altura(gx, gz) - 0.4, 34.0)))
	M.multimesh(portao, "estatua", guardas, true, 1500.0)
	_capital_nos.append([portao, D_PORTAO])
	# --- pontes de contas atravessando o cânion (o vão fica sobre o trilho)
	for i in D_PONTES.size():
		var dp: float = D_PONTES[i]
		var xp := terreno.centro_canion(-dp) * 0.45
		var ponte := Node3D.new()
		ponte.name = "Ponte%d" % i
		ponte.position = Vector3(xp, 0, -dp)
		add_child(ponte)
		var a := M.montar("ponte", true, 1300.0)
		a.transform = Transform3D(Basis(Vector3.UP, PI * float(i % 2)).scaled(Vector3.ONE * ESC_PONTE), Vector3(0, Y_PONTE, 0))
		ponte.add_child(a)
		# braseiros acesos pendurados nas pernas da ponte (fora do caminho)
		for lado in [-1.0, 1.0]:
			var xl: float = lado * 34.0
			if absf(xp + xl) < 24.0:
				continue
			var br := M.braseiro(4.0)
			br.scale = Vector3.ONE * 2.4
			br.position = Vector3(xl, Y_PONTE + ESC_PONTE * M.vao_ponte(xl / ESC_PONTE) - (2.2 + 4.0) * 2.4, 0)
			ponte.add_child(br)
		_capital_nos.append([ponte, dp])
	# --- a Esfera do Trono, ao fundo (o portão de ouro virado para a nave)
	var zt := -D_TRONO
	var xt := terreno.centro_canion(zt)
	_trono = M.montar("trono", false, 1700.0)
	_trono.name = "EsferaDoTrono"
	_trono.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * ESC_TRONO),
			Vector3(xt, Y_TRONO, zt))
	add_child(_trono)


## Céu e sol cor de brasa na capital (só quando o fator muda).
func _atmosfera_capital(kc: float) -> void:
	if absf(kc - _kc) < 0.01:
		return
	_kc = kc
	sol.light_color = Color(1.0, 0.86, 0.66).lerp(Color(1.0, 0.64, 0.38), kc)
	ambiente.volumetric_fog_albedo = Color(0.95, 0.68, 0.42).lerp(Color(1.0, 0.54, 0.3), kc)
	ambiente.ambient_light_energy = lerpf(0.7, 0.62, kc)
	_ceu_mat.set_shader_parameter("cor_zenite", Color(0.32, 0.36, 0.5).lerp(Color(0.34, 0.23, 0.25), kc))
	_ceu_mat.set_shader_parameter("cor_meio", Color(0.86, 0.6, 0.42).lerp(Color(0.93, 0.47, 0.28), kc))
	_ceu_mat.set_shader_parameter("cor_horizonte", Color(1.0, 0.72, 0.45).lerp(Color(1.0, 0.57, 0.3), kc))


## A Esfera do Trono acompanha as curvas do cânion (no passo de física, como o trilho).
func _physics_process(delta: float) -> void:
	super(delta)
	if _trono_segue and is_instance_valid(_trono):
		_trono.position.x = terreno.centro_canion(_trono.position.z)


func _processar_capital() -> void:
	for i in range(_capital_nos.size() - 1, -1, -1):
		var par: Array = _capital_nos[i]
		if distancia > float(par[1]) + 90.0:
			if is_instance_valid(par[0]):
				(par[0] as Node).queue_free()
			_capital_nos.remove_at(i)


## Cruzou o Portão das Patas.
func _chegar_capital() -> void:
	hud.mostrar_titulo("CAPITAL — SERAKHET", "A Necrópole das Esferas do Escaravelho-Rei", 3.6)
	Game.sfx.tocar("braam", -5.0, 0.0)
	tremer(0.3)


## Obeliscos-canhão de guarda dos dois lados do portão.
func _guarda_portao() -> void:
	var zp := -D_PORTAO + 26.0
	for lado in [-1.0, 1.0]:
		var x: float = lado * 24.0
		criar_inimigo("obelisco", Vector3(x, altura_chao(x, zp), zp), "torre", {})


## Sarcófago dourado com a nobreza arenita, pendurado na ponte "i".
func _sarcofago_elite(x: float, y: float, i: int) -> void:
	var dp: float = D_PONTES[i]
	var xp := terreno.centro_canion(-dp) * 0.45
	var pos := Vector3(x, altura_trilho + y, -dp)
	var topo := Y_PONTE + ESC_PONTE * ModelosCapitalArenaria.vao_ponte((x - xp) / ESC_PONTE)
	var vis := ModelosCapitalArenaria.sarcofago_dourado(maxf(1.0, topo - (pos.y + 3.35) + 1.0))
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(2.9)], null, 8.0, 6.0)
	o.pontos = 500
	o.explodir = false
	o.ao_destruir = _libertar_elite
	capsulas_criadas += 1


func _libertar_elite(pos: Vector3) -> void:
	_libertar(pos)
	resgatados += 6      # a nobreza arenita: escribas e sacerdotes do sol
	hud.aviso("NOBREZA ARENITA LIBERTADA  +6", UI.COR_SUCESSO, 1.8)
	Efeitos.onda_choque(self, pos, 10.0, Color(1.0, 0.8, 0.35))


## Cenário de um trecho da capital (rochas e chão já foram feitos).
func _capital_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var M := ModelosCapitalArenaria
	var r := rng_trecho(indice + 90000)
	var dens := Game.densidade()
	var d := -z0
	var arena := d >= comprimento - 60.0
	var dentro := d >= D_PORTAO - 30.0
	# por onde a Esfera do Trono passa (ela acompanha o trilho na luta): os
	# túmulos ficam baixos nas encostas, longe das patas
	var sob_trono := d >= D_TRONO - 31.5 * ESC_TRONO - 12.0
	# --- avenida: escaravelhos de pedra dos dois lados do rio de areia
	var estatuas: Array = []
	for lado in [-1.0, 1.0]:
		var z := z0 - 12.0 - (25.0 if lado > 0.0 else 0.0)
		var c := terreno.centro_canion(z)
		var x: float = c + lado * 24.0
		x = maxf(x, 25.0) if lado > 0.0 else minf(x, -25.0)
		if not dentro or r.randf() < 0.7:
			var dir := Vector3(-signf(x - c), 0.0, 0.35).normalized()
			estatuas.append(Transform3D(Basis.looking_at(dir, Vector3.UP).scaled(Vector3.ONE * 2.4),
					Vector3(x, terreno.altura(x, z) - 0.3, z)))
	M.multimesh(raiz, "estatua", estatuas, false, 560.0)
	if not dentro:
		return
	# --- túmulos-esfera nas encostas (portas viradas para o caminho)
	var tumbas: Array = []
	for i in int((10.0 if arena else 6.0) * dens) + 2:
		var z := r.randf_range(z1, z0)
		var c := terreno.centro_canion(z)
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := c + lado * (r.randf_range(44.0, 64.0) if sob_trono else r.randf_range(42.0 if not arena else 50.0, 88.0))
		var s := r.randf_range(1.6, 3.2)
		if absf(x) < 40.0:
			continue
		var dir := Vector3(-lado, 0.0, 0.5).normalized()
		tumbas.append(Transform3D(Basis.looking_at(dir, Vector3.UP).scaled(Vector3.ONE * s),
				Vector3(x, terreno.altura(x, z) - 0.9 * s, z)))
	M.multimesh(raiz, "esfera", tumbas, false, 900.0)
	# --- arena do Escaravelho-Rei: colunata de contas dos dois lados do trilho
	if arena:
		var colunas: Array = []
		var zc := (z0 + z1) * 0.5
		for lado in [-1.0, 1.0]:
			var x: float = lado * r.randf_range(33.0, 37.0)
			colunas.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * 2.6),
					Vector3(x, terreno.altura(x, zc) - 0.6, zc)))
		M.multimesh(raiz, "coluna", colunas, false, 700.0)
	# --- obstáculos (sempre com passagem livre)
	if arena or not trecho_livre_para_obstaculos(z0):
		return
	if D_PONTES[1] >= d and D_PONTES[1] < d + TAM_TRECHO:
		var meio := r.randf() < 0.5
		for x in ([0.0] if meio else [-10.0, 10.0]):
			_braseiro_no_caminho(raiz, x, -float(D_PONTES[1]))
		return
	for dp in D_PONTES:
		if absf(d + 25.0 - float(dp)) < 40.0:
			return
	if absf(d - D_PORTAO) < 70.0:
		return
	if r.randf() < 0.36:
		_coluna_no_caminho(raiz, r, (z0 + z1) * 0.5)


## Braseiro-gaiola pendurado na ponte, dentro do vão: atire ou desvie.
func _braseiro_no_caminho(raiz: Node3D, x: float, z: float) -> void:
	var M := ModelosCapitalArenaria
	var s := 2.8
	var xp := terreno.centro_canion(z) * 0.45
	var topo := Y_PONTE + ESC_PONTE * M.vao_ponte((x - xp) / ESC_PONTE)
	var y := altura_trilho + 4.5
	var vis := M.braseiro(maxf(1.0, (topo - y) / s - 2.2))
	vis.scale = Vector3.ONE * s
	var o := criar_obstaculo(Vector3(x, y, z), vis, [Obstaculo.esfera(1.55 * s)], raiz, 4.0, 16.0)
	o.pontos = 90


## Coluna de contas plantada no caminho, cobrindo meio vão (desvie pelo outro lado).
func _coluna_no_caminho(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var x := lado * r.randf_range(7.5, 10.5)
	var chao := terreno.altura(x, z)
	var s := (altura_trilho + limite_y_max + 8.0 - chao) / 12.6
	var vis := ModelosCapitalArenaria.montar("coluna", true, 800.0)
	vis.transform = Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s), Vector3(0, -0.5, 0))
	var pivo := Node3D.new()
	pivo.add_child(vis)
	criar_obstaculo(Vector3(x, chao, z), pivo, [Obstaculo.cilindro(1.45 * s, 12.0 * s, Vector3(0, 6.0 * s, 0))], raiz)

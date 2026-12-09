class_name FasePortal
extends FaseBase
## =============================================================================
##  PORTAL ANTIGO — rota Cristalis → Galáxia X (Ato III).
##
##  1. Ártemis: a frota da TEG (a Esperança e as esquadras que restaram) voa
##     em formação até o Portal Antigo, um anel colossal de ônix e ouro, enquanto
##     um cruzador da Armada Suprema tenta fechar a passagem.
##  2. O túnel de dobra: paredes de luz violeta e dourada correndo, anéis do
##     portal, destroços à deriva e as ondas da Armada no encalço.
##  3. A Galáxia X: a saída para um céu dominado pelo núcleo dourado da galáxia
##     — e o ARAUTO SUPREMO, guardião do portal e voz dos Imperadores Supremos.
##  Vencido o Arauto, a frota segue direto para Zênite (sem voltar ao mapa).
##
##  Modelos, céu, túnel e o chefe: scripts/modelos_supremos.gd
## =============================================================================

const D_ENTRADA := 900.0
const D_SAIDA := 3500.0
const RAIO_TUNEL := 80.0
const COMP_TUNEL := 1800.0
const COR_TEG := Color(0.35, 0.7, 1.0)

var _ceu_artemis: Sky
var _ceu_x: Sky
var _mat_ceu_x: ShaderMaterial
var _tunel: MeshInstance3D
var _mat_tunel: ShaderMaterial
var _fim_tunel: MeshInstance3D
var _mat_velocidade: ShaderMaterial
var _flash: ColorRect
var _boca: Node3D
var _mat_veu: ShaderMaterial
var _cruzador: Node3D
var _cruzador_cd := 2.0
var _esperanca: Node3D
var _fragatas: Array = []     # [nó, deslocamento relativo ao trilho]
var _aliados: Array = []
var _mat_rocha: ShaderMaterial
var _mat_rocha_x: ShaderMaterial
var _no_tunel := false
var _na_galaxia_x := false
var _desloc := 0.0
var _avisou_mascara := false


func _tipos_para_aquecer() -> Array:
	return ["armada_caca", "guarda_imperial", "sentinela_imperial", "lanca_imperial"]


func _som_ambiente() -> String:
	return "nebulosa" if _no_tunel else "espaco"


# -----------------------------------------------------------------------------
#  Ambiente
# -----------------------------------------------------------------------------
func _configurar_ambiente() -> void:
	tema = "espaco"
	altura_trilho = 0.0
	limite_x = 17.0
	limite_y_min = -9.0
	limite_y_max = 9.0
	camera.far = 7000.0
	# céu de Ártemis (perto de Cristalis) e céu da Galáxia X
	_ceu_artemis = Sky.new()
	_ceu_artemis.sky_material = Shaders.material("ceu_espaco", {
		"cor_nebula_a": Color(0.45, 0.2, 0.85), "cor_nebula_b": Color(0.15, 0.55, 0.9),
		"intensidade_nebula": 1.1, "brilho_estrelas": 1.1, "eixo_galaxia": Vector3(0.2, 1.0, 0.35),
		"semente": Vector3(6.0, 2.0, 5.0), "mostrar_sol": 1.0,
	})
	_ceu_artemis.radiance_size = Sky.RADIANCE_SIZE_64
	_ceu_x = ModelosSupremos.ceu_galaxia_x({"dir_nucleo": Vector3(-0.55, 0.32, -1.0), "tam_nucleo": 0.34,
			"normal_disco": Vector3(0.3, 1.0, 0.1), "intensidade": 0.85})
	_mat_ceu_x = _ceu_x.sky_material as ShaderMaterial
	ambiente.background_mode = Environment.BG_SKY
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.glow_intensity = 1.1
	ambiente.glow_bloom = 0.12
	sol.directional_shadow_max_distance = 160.0
	_mat_rocha = Shaders.material("rocha", {"cor_a": Color(0.34, 0.3, 0.42), "cor_b": Color(0.08, 0.07, 0.11), "escala": 0.45,
			"cor_veios": Color(0.7, 0.4, 1.0), "veios": 0.45, "metalico": 0.5})
	_mat_rocha_x = Shaders.material("rocha", {"cor_a": Color(0.2, 0.17, 0.14), "cor_b": Color(0.05, 0.04, 0.04), "escala": 0.5,
			"cor_veios": Color(1.0, 0.55, 0.2), "veios": 0.3, "metalico": 0.8})
	# linhas de velocidade e clarão da dobra
	var camada := CanvasLayer.new()
	camada.layer = 4
	add_child(camada)
	var linhas := ColorRect.new()
	UI.tela_cheia(linhas)
	linhas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat_velocidade = Shaders.material("velocidade", {"intensidade": 0.0, "cor": Color(1.0, 0.85, 0.6)})
	linhas.material = _mat_velocidade
	camada.add_child(linhas)
	_flash = ColorRect.new()
	UI.tela_cheia(_flash)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1.0, 0.9, 0.7, 0.0)
	camada.add_child(_flash)
	# túnel de dobra (segue o trilho; fica escondido fora da dobra)
	_tunel = MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = RAIO_TUNEL
	cil.bottom_radius = RAIO_TUNEL
	cil.height = COMP_TUNEL
	cil.radial_segments = 64
	cil.rings = 6
	cil.cap_top = false
	cil.cap_bottom = false
	_tunel.mesh = cil
	_mat_tunel = ModelosSupremos.material_shader("tunel", {"comprimento": COMP_TUNEL, "intensidade": 1.0})
	_tunel.material_override = _mat_tunel
	_tunel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tunel.rotation_degrees = Vector3(90, 0, 0)
	_tunel.extra_cull_margin = 2000.0
	_tunel.visible = false
	add_child(_tunel)
	seguir_trilho(_tunel, -COMP_TUNEL * 0.5 + 220.0)
	# a luz no fim do túnel
	_fim_tunel = ModelosSupremos.halo(self, Vector3.ZERO, 160.0, Color(1.0, 0.75, 0.45), 0.5)
	_fim_tunel.visible = false
	seguir_trilho(_fim_tunel, -1500.0)
	# a frota da TEG
	_criar_frota()
	# estado inicial (checkpoint e --distancia começam no meio)
	if arcade != null or Game.modo_arcade or (distancia >= D_ENTRADA and distancia < D_SAIDA):
		_entrar_tunel(false)
	elif distancia >= D_SAIDA:
		_sair_tunel(false)
	else:
		_ambiente_artemis()
		_criar_boca()
		_criar_cruzador()


func _ambiente_artemis() -> void:
	ambiente.sky = _ceu_artemis
	ambiente.ambient_light_color = Color(0.28, 0.24, 0.42)
	ambiente.ambient_light_energy = 0.5
	sol.light_color = Color(0.95, 0.88, 1.0)
	sol.light_energy = 1.7
	sol.rotation_degrees = Vector3(-28, 150, 0)


func _ambiente_galaxia_x() -> void:
	ambiente.sky = _ceu_x
	ambiente.ambient_light_color = Color(0.42, 0.3, 0.28)
	ambiente.ambient_light_energy = 0.55
	sol.light_color = Color(1.0, 0.82, 0.55)
	sol.light_energy = 2.0
	# a luz vem do núcleo da galáxia, à frente
	sol.rotation_degrees = Vector3(-18, 28, 0)
	sol.rotate_y(PI)


func _criar_frota() -> void:
	var m: Variant = Modelos.do_modulo("criar", "teg_fragata")
	if m is Node3D:
		_esperanca = m
		_esperanca.name = "Esperanca"
		_esperanca.scale = Vector3.ONE * 0.55
		Modelos.desligar_sombras(_esperanca)
		add_child(_esperanca)
		_fragatas.append([_esperanca, Vector3(-50.0, 24.0, -95.0)])
	if not (Game.modo_arcade or distancia >= D_ENTRADA):
		for par in [[Vector3(95.0, -34.0, -260.0), 0.42], [Vector3(-150.0, 52.0, -420.0), 0.4]]:
			var f: Variant = Modelos.do_modulo("criar", "teg_fragata")
			if f is Node3D:
				var n := f as Node3D
				n.scale = Vector3.ONE * float(par[1])
				Modelos.desligar_sombras(n)
				add_child(n)
				_fragatas.append([n, par[0]])
	for rel in [Vector3(-24.0, 9.0, -34.0), Vector3(26.0, 6.0, -44.0), Vector3(34.0, -7.0, -22.0)]:
		var a := ModelosSupremos.Aliado.new()
		a.fase = self
		a.rel = rel
		a.cadencia = 0.7
		a.dano = 0.5
		a.de = rel + Vector3(0, 10, 60)
		a.chegada = 3.0
		a.atira = not Game.modo_arcade
		add_child(a)
		_aliados.append(a)


## A boca do Portal Antigo: dois anéis de ônix e ouro e o véu de luz.
func _criar_boca() -> void:
	_boca = Node3D.new()
	_boca.name = "PortalAntigo"
	_boca.position = Vector3(0, 0, -D_ENTRADA)
	add_child(_boca)
	var pecas := ModelosSupremos.pecas("portal_anel", "cid")
	for k in 2:
		var anel := ModelosSupremos.pivo(_boca, "Anel%d" % k, Vector3(0, 0, 18.0 * k))
		var esc := 9.2 if k == 0 else 11.8
		var xf: Array = []
		for i in 16:
			xf.append(Transform3D(Basis(Vector3.BACK, TAU * i / 16.0).scaled(Vector3.ONE * esc), Vector3.ZERO))
		for par in pecas:
			multimesh(anel, par[0], par[1], xf)
		anel.set_meta("giro", 0.05 if k == 0 else -0.035)
	# pilares-guia apontando para fora
	var obel := ModelosSupremos.pecas("cid_obelisco", "cid")
	var xo: Array = []
	for i in 6:
		var a := TAU * i / 6.0 + 0.26
		var d := Vector3(cos(a), sin(a), 0.0)
		var b := Modelos.basis_y(d).scaled(Vector3.ONE * 7.0)
		xo.append(Transform3D(b, d * 128.0 + Vector3(0, 0, 10)))
	for par in obel:
		multimesh(_boca, par[0], par[1], xo)
	var veu := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(196, 196)
	veu.mesh = q
	_mat_veu = ModelosSupremos.material_shader("veu", {"intensidade": 0.6})
	veu.material_override = _mat_veu
	veu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veu.position = Vector3(0, 0, 6)
	_boca.add_child(veu)
	ModelosSupremos.halo(_boca, Vector3(0, 0, 10), 70.0, Color(1.0, 0.7, 0.35), 0.25)


## Cruzador da Armada Suprema ao lado do portal, disparando contra a frota.
func _criar_cruzador() -> void:
	var m: Variant = Modelos.do_modulo("criar", "armada_cruzador")
	if not (m is Node3D):
		return
	_cruzador = m
	_cruzador.scale = Vector3.ONE * 0.55
	_cruzador.position = Vector3(330.0, 70.0, -1180.0)
	_cruzador.rotation = Vector3(0.0, deg_to_rad(-70.0), deg_to_rad(6.0))
	Modelos.desligar_sombras(_cruzador)
	add_child(_cruzador)


func _cruzador_atira() -> void:
	if _cruzador == null or not is_instance_valid(_cruzador) or _fragatas.is_empty():
		return
	var canhoes: Array = _cruzador.get_meta("canhoes", [])
	var o: Vector3 = (canhoes[randi() % canhoes.size()] as Node3D).global_position if not canhoes.is_empty() else _cruzador.global_position
	var alvo_f := _fragatas[randi() % _fragatas.size()][0] as Node3D
	var p1 := alvo_f.global_position + Vector3(randf_range(-40, 40), randf_range(-20, 20), randf_range(-30, 30))
	ModelosSupremos.feixe_fixo(self, o, p1, Color(0.85, 0.4, 1.0), 2.6, 0.7)
	Efeitos.faisca(self, p1, Color(0.9, 0.5, 1.0))


## A Esperança abre fogo com o canhão principal e derruba o cruzador.
func _esperanca_dispara() -> void:
	if _cruzador == null or not is_instance_valid(_cruzador) or _esperanca == null:
		return
	var o := _esperanca.global_position + Vector3(0, 0, -50)
	ModelosSupremos.feixe_fixo(self, o, _cruzador.global_position, Color(0.55, 0.85, 1.0), 9.0, 1.6)
	Game.sfx.tocar("plasma", -2.0, 0.0)
	hud.aviso("A ESPERANÇA ABRIU FOGO!", COR_TEG, 2.0)
	var cz := _cruzador
	for i in 9:
		get_tree().create_timer(0.7 + i * 0.22, false).timeout.connect(func() -> void:
			if is_instance_valid(cz):
				Efeitos.explosao(self, cz.global_position + Vector3(randf_range(-110, 110), randf_range(-25, 25), randf_range(-60, 60)), randf_range(8.0, 16.0), tema)
				Game.sfx.tocar("explosao_grande", -14.0, 0.2))
	var tw := cz.create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(cz, "rotation:z", deg_to_rad(28.0), 7.0)
	tw.parallel().tween_property(cz, "position:y", cz.position.y - 160.0, 7.0).set_ease(Tween.EASE_IN)
	get_tree().create_timer(1.6, false).timeout.connect(hud.aviso.bind("CRUZADOR DA ARMADA ABATIDO!", UI.COR_SUCESSO, 2.0))


# -----------------------------------------------------------------------------
#  Dobra: entrar e sair do túnel
# -----------------------------------------------------------------------------
func _entrar_tunel(com_efeito: bool) -> void:
	_no_tunel = true
	_tunel.visible = true
	_fim_tunel.visible = true
	ambiente.sky = _ceu_x
	ambiente.ambient_light_color = Color(0.45, 0.3, 0.6)
	ambiente.ambient_light_energy = 0.7
	sol.light_color = Color(1.0, 0.78, 0.55)
	sol.light_energy = 1.4
	sol.rotation_degrees = Vector3(-35, 180, 0)
	for n in [_boca, _cruzador]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_boca = null
	_cruzador = null
	# só a Esperança entra na dobra junto com os caças
	for i in range(_fragatas.size() - 1, -1, -1):
		if _fragatas[i][0] != _esperanca:
			(_fragatas[i][0] as Node3D).queue_free()
			_fragatas.remove_at(i)
	Game.sfx.tocar_ambiente("nebulosa")
	if com_efeito:
		_clarao(Color(1.0, 0.85, 0.6), 1.1)
		Game.sfx.tocar("warp", -2.0, 0.0)
		tremer(1.0)
		hud.aviso("DOBRA ATIVADA!", Color(1.0, 0.8, 0.45), 2.2)


func _sair_tunel(com_efeito: bool) -> void:
	_no_tunel = false
	_na_galaxia_x = true
	_tunel.visible = false
	_fim_tunel.visible = false
	_ambiente_galaxia_x()
	Game.sfx.tocar_ambiente("espaco")
	if com_efeito:
		_clarao(Color(1.0, 0.95, 0.85), 1.4)
		Game.sfx.tocar("warp", -2.0, 0.0)
		Game.sfx.tocar("braam", -10.0, 0.0)
		tremer(0.8)
		hud.mostrar_titulo("GALÁXIA X", "Do outro lado do Portal Antigo", 3.5)


func _clarao(cor: Color, dur: float) -> void:
	_flash.color = Color(cor.r, cor.g, cor.b, 1.0)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, dur).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _physics_process(delta: float) -> void:
	super(delta)
	if arcade == null:
		if not _no_tunel and not _na_galaxia_x and distancia >= D_ENTRADA:
			_entrar_tunel(true)
		elif _no_tunel and distancia >= D_SAIDA:
			_sair_tunel(true)
	# o túnel corre mais rápido que a nave (sensação de dobra)
	if _no_tunel:
		_desloc -= velocidade_atual * delta * 1.6
		_mat_tunel.set_shader_parameter("desloc", _desloc)
		var perto_saida := clampf((distancia - (D_SAIDA - 500.0)) / 500.0, 0.0, 1.0) if arcade == null else 0.0
		_mat_tunel.set_shader_parameter("mistura", 0.3 + 0.5 * perto_saida + sin(_tempo * 0.3) * 0.1)
		_fim_tunel.scale = Vector3.ONE * (320.0 + perto_saida * 500.0)
	# frota acompanhando o trilho
	for par in _fragatas:
		var n := par[0] as Node3D
		if is_instance_valid(n):
			var rel: Vector3 = par[1]
			n.position = Vector3(rel.x + sin(_tempo * 0.21 + rel.y) * 3.0, altura_trilho + rel.y + sin(_tempo * 0.33 + rel.x) * 1.5, trilho.position.z + rel.z)
			n.rotation.z = sin(_tempo * 0.27 + rel.x) * 0.03
	# a boca do portal se acende conforme a frota se aproxima
	if _boca != null and is_instance_valid(_boca):
		var k := clampf(1.0 - (D_ENTRADA - distancia) / D_ENTRADA, 0.0, 1.0)
		_mat_veu.set_shader_parameter("intensidade", 0.4 + k * k * 1.6)
		for c in _boca.get_children():
			if c.has_meta("giro"):
				(c as Node3D).rotate_z(float(c.get_meta("giro")) * delta * (1.0 + k * 3.0))
	if _cruzador != null and is_instance_valid(_cruzador) and estado == "jogando" and distancia < 600.0:
		_cruzador_cd -= delta
		if _cruzador_cd <= 0.0:
			_cruzador_cd = randf_range(1.2, 2.6)
			_cruzador_atira()
	# linhas de velocidade: fortes na dobra
	var turbo := clampf((velocidade_atual / velocidade_base - 1.0) * 1.6, 0.0, 1.0)
	var alvo := (0.55 if _no_tunel else 0.08) + turbo * 0.4
	if estado == "vitoria":
		alvo = 1.0
	var atual := float(_mat_velocidade.get_shader_parameter("intensidade"))
	_mat_velocidade.set_shader_parameter("intensidade", lerpf(atual, alvo, 1.0 - exp(-3.0 * delta)))
	# chefe: a máscara caiu
	if estado == "chefe" and is_instance_valid(chefe) and chefe.furioso and not _avisou_mascara:
		_avisou_mascara = true
		_radio("ALMIRANTE VEGA — COMANDO DA TEG", "A máscara dele caiu! O núcleo está exposto, {NOME} — mire bem no rosto do Arauto!", 6.0)


func altura_chao(_x: float, _z: float) -> float:
	return -80.0


func _radio(titulo: String, texto: String, dur: float = 8.0) -> void:
	if not is_inside_tree():
		return
	Game.sfx.tocar("alerta", -14.0, 0.0)
	hud.transmissao(Game.txt(titulo), Game.txt(texto), dur)


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	const VEGA := "ALMIRANTE VEGA — COMANDO DA TEG"
	const LIRA := "DRA. LIRA SOREN — CIÊNCIA DA TEG"
	const FENIX := "FÊNIX 2 — ESQUADRA DA TEG"
	_texto(60.0, "Rumo ao Portal Antigo — proteja a Esperança", Color(1.0, 0.8, 0.45))
	_onda(170.0, "armada_caca", "escolta", 3)
	_onda(300.0, "sentinela_imperial", "v", 5)
	_aneis_ev(400.0, 5)
	_onda(480.0, "lanca_imperial", "kamikaze", 4)
	_item_ev(560.0, "laser", 0.0, 0.0)
	_ev(620.0, _esperanca_dispara)
	_onda(680.0, "armada_caca", "escolta", 4)
	_texto(820.0, "O PORTAL ESTÁ ABERTO — ENTRE!", Color(1.0, 0.85, 0.5))
	# --- túnel de dobra
	_onda(1000.0, "sentinela_imperial", "circulo", 8)
	_ev(1120.0, _radio.bind(VEGA, "Toda a frota, aqui é Vega: estamos na dobra! Ninguém sai da formação. {NOME}, você abre o caminho — a Esperança vem logo atrás.", 8.0))
	_ev(1180.0, _destrocos.bind(6))
	_onda(1300.0, "armada_caca", "escolta", 4)
	_item_ev(1380.0, "escudo", 0.0, 0.0)
	_onda(1470.0, "lanca_imperial", "kamikaze", 5)
	_aneis_ev(1560.0, 6)
	_ev(1640.0, _radio.bind(LIRA, "Este túnel é mais velho que Ártemis, {NOME}. Os Imperadores não o construíram: só o tomaram. Esses destroços são de quem tentou atravessar antes de nós.", 9.0))
	_onda(1700.0, "guarda_imperial", "escolta", 3)
	_ev(1820.0, _destrocos.bind(8))
	_onda(1920.0, "sentinela_imperial", "linha", 6)
	_item_ev(2000.0, "bomba", 0.0, 2.0)
	_onda(2100.0, "lanca_imperial", "kamikaze", 5)
	_onda(2260.0, "armada_caca", "escolta", 5)
	_ev(2360.0, _radio.bind(FENIX, "Fênix 2 na escuta! A Armada está entrando na dobra atrás de nós — vamos segurar a retaguarda. Vai, {NOME}!", 7.0))
	_onda(2420.0, "lanca_imperial", "kamikaze", 5)
	_ev(2520.0, _destrocos.bind(8))
	_onda(2600.0, "sentinela_imperial", "v", 7)
	_item_ev(2680.0, "laser", 0.0, 0.0)
	_onda(2740.0, "guarda_imperial", "escolta", 4)
	_aneis_ev(2860.0, 6)
	_onda(2950.0, "armada_caca", "escolta", 4)
	_ev(3040.0, _radio.bind(VEGA, "Luz no fim do túnel! Preparar para sair da dobra — e que as estrelas nos protejam do que estiver do outro lado.", 6.0))
	_onda(3120.0, "lanca_imperial", "kamikaze", 6)
	_item_ev(3220.0, "escudo", 0.0, 0.0)
	_onda(3320.0, "sentinela_imperial", "circulo", 8)
	# --- Galáxia X
	_onda(3620.0, "guarda_imperial", "escolta", 4)
	_onda(3740.0, "armada_caca", "escolta", 4)
	_onda(3840.0, "lanca_imperial", "kamikaze", 6)
	_item_ev(3920.0, "bomba", 0.0, 0.0)
	_onda(4000.0, "sentinela_imperial", "v", 9)
	_texto(4180.0, "Uma fanfarra ecoa pelo espaço...", Color(1.0, 0.75, 0.35))
	_item_ev(4220.0, "escudo", 0.0, 0.0)
	_item_ev(4260.0, "laser", 3.0, 2.0)
	_ev(4300.0, tremer.bind(0.6))


## Chuva de destroços do portal e de naves que não sobreviveram à dobra.
func _destrocos(n: int) -> void:
	if estado != "jogando":
		return
	hud.aviso("DESTROÇOS À FRENTE!", UI.COR_DESTAQUE, 2.0)
	Game.sfx.tocar("alerta", -10.0, 0.0)
	for i in n:
		var pos := Vector3(rng.randf_range(-limite_x - 4.0, limite_x + 4.0), altura_trilho + rng.randf_range(limite_y_min, limite_y_max),
				trilho.position.z - rng.randf_range(200.0, 360.0))
		var o := _destroco(self, pos, rng.randf_range(1.6, 2.8), i % 3 == 0)
		o.deriva = Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(-3.0, 3.0), rng.randf_range(10.0, 26.0))
		o.rotacao *= 2.0
		get_tree().create_timer(16.0, false).timeout.connect(o.queue_free)


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "arauto"
	Game.sfx.tocar("braam", -2.0, 0.0)
	tremer(0.8)
	return c


func _ao_derrotar_chefe() -> void:
	get_tree().create_timer(1.4).timeout.connect(_radio.bind("ALMIRANTE VEGA — COMANDO DA TEG",
			"O Arauto caiu! Toda a frota: rumo a Zênite. Vamos buscar {ALA} em casa — e acabar com essa guerra.", 6.0))
	super()


## Concluída a rota, a frota segue direto para Zênite.
func _voltar_mapa(local: String) -> void:
	if local != "" and arcade == null and Game.concluido(id_fase) and GameData.FASES.has("zenite"):
		Game.progresso["ultimo_local"] = local
		Game.salvar()
		Game.iniciar_fase("zenite", false)
		return
	super(local)


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var d0 := -z0
	if arcade != null or Game.modo_arcade or (d0 >= D_ENTRADA - 50.0 and d0 < D_SAIDA):
		_trecho_tunel(raiz, r, z0, z1, indice)
	elif d0 < D_ENTRADA:
		_trecho_espaco(raiz, r, z0, z1, false)
	else:
		_trecho_espaco(raiz, r, z0, z1, true)


func _trecho_tunel(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, indice: int) -> void:
	# anéis do portal a cada 150 m (dão a noção da velocidade)
	if indice % 3 == 0:
		var xf: Array = []
		var giro := r.randf() * TAU
		for i in 16:
			xf.append(Transform3D(Basis(Vector3.BACK, giro + TAU * i / 16.0).scaled(Vector3.ONE * 6.6), Vector3(0, altura_trilho, z0)))
		for par in ModelosSupremos.pecas("portal_anel", "cid"):
			var mi := multimesh(raiz, par[0], par[1], xf)
			mi.visibility_range_end = 1400.0
	if not trecho_livre_para_obstaculos(z0):
		return
	if r.randf() < 0.42:
		for i in r.randi_range(1, 2):
			var pos := Vector3(r.randf_range(-limite_x - 2.0, limite_x + 2.0), altura_trilho + r.randf_range(limite_y_min, limite_y_max), r.randf_range(z1, z0))
			_destroco(raiz, pos, r.randf_range(1.5, 2.6), r.randf() < 0.3)
	elif r.randf() < 0.15:
		_casco_armada(raiz, r, Vector3(r.randf_range(-12.0, 12.0), altura_trilho + r.randf_range(-5.0, 5.0), (z0 + z1) * 0.5))


func _trecho_espaco(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, galaxia_x: bool) -> void:
	var dens := Game.densidade()
	var grupos := {}
	for i in int((10 if galaxia_x else 20) * dens) + 3:
		var x := r.randf_range(-420.0, 420.0)
		var y := r.randf_range(-200.0, 200.0)
		if absf(x) < 90.0 and absf(y) < 60.0:
			x += signf(x + 0.01) * 100.0
		var s := r.randf_range(2.0, 8.0) * (1.0 + absf(x) / 220.0)
		var v := r.randi() % 5
		if not grupos.has(v):
			grupos[v] = []
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)) * Basis.from_scale(Vector3(s, s * r.randf_range(0.6, 1.0), s))
		(grupos[v] as Array).append(Transform3D(b, Vector3(x, y, r.randf_range(z1, z0))))
	for v in grupos:
		multimesh(raiz, Modelos.malha_rocha(v), _mat_rocha_x if galaxia_x else _mat_rocha, grupos[v])
	# balizas imperiais marcam a rota até Zênite
	if galaxia_x and int(-z0 / TAM_TRECHO) % 4 == 0:
		var xf: Array = []
		for s: float in [-1.0, 1.0]:
			var b := Basis(Vector3.BACK, s * 0.2).scaled(Vector3.ONE * 4.5)
			xf.append(Transform3D(b, Vector3(s * 62.0, altura_trilho - 28.0, z0)))
		for par in ModelosSupremos.pecas("cid_obelisco", "cid"):
			multimesh(raiz, par[0], par[1], xf)
	if not trecho_livre_para_obstaculos(z0):
		return
	if r.randf() < 0.4:
		for i in r.randi_range(1, 3):
			var s := r.randf_range(2.2, 6.0)
			var pos := Vector3(r.randf_range(-limite_x - 2.0, limite_x + 2.0), altura_trilho + r.randf_range(limite_y_min - 1.0, limite_y_max + 1.0), r.randf_range(z1, z0))
			_rocha(raiz, pos, s, galaxia_x)
	if galaxia_x and r.randf() < 0.2:
		_destroco(raiz, Vector3(r.randf_range(-12.0, 12.0), altura_trilho + r.randf_range(-6.0, 6.0), (z0 + z1) * 0.5), 2.4, true)


func _rocha(pai: Node3D, pos: Vector3, s: float, galaxia_x: bool) -> Obstaculo:
	var vis := MeshInstance3D.new()
	vis.mesh = Modelos.malha_rocha(randi() % 5)
	vis.material_override = _mat_rocha_x if galaxia_x else _mat_rocha
	vis.scale = Vector3(s, s * randf_range(0.7, 1.0), s * randf_range(0.8, 1.2))
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(s * 0.85)], pai, 4.0 if s < 3.8 else 12.0, 15.0 + s * 3.0)
	o.rotacao = Vector3(randf_range(-0.8, 0.8), randf_range(-0.8, 0.8), randf_range(-0.5, 0.5))
	o.pontos = 40 if s < 3.8 else 150
	return o


## Lasca de ônix e ouro arrancada do portal (destrutível).
func _destroco(pai: Node3D, pos: Vector3, s: float, grande: bool) -> Obstaculo:
	var vis := Node3D.new()
	ModelosSupremos.encaixar(vis, "portal_destroco_a" if grande else "portal_destroco_b", ModelosSupremos.mats("cid"))
	vis.scale = Vector3.ONE * s
	vis.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	Modelos.desligar_sombras(vis)
	var formas: Array = [Obstaculo.esfera(1.9 * s)] if grande else [Obstaculo.esfera(1.5 * s)]
	if grande:
		formas.append(Obstaculo.esfera(1.4 * s, vis.basis.orthonormalized() * Vector3(0, 0, -3.0 * s)))
	var o := criar_obstaculo(pos, vis, formas, pai, 8.0 if grande else 4.0, 20.0)
	o.rotacao = Vector3(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6), randf_range(-0.9, 0.9))
	o.pontos = 120 if grande else 60
	return o


## Casco de um caça da Armada que não sobreviveu à dobra, girando à deriva.
func _casco_armada(pai: Node3D, r: RandomNumberGenerator, pos: Vector3) -> void:
	var m: Variant = Modelos.do_modulo("criar", "armada_caca")
	if not (m is Node3D):
		return
	var vis := m as Node3D
	vis.scale = Vector3.ONE * 1.8
	vis.rotation = Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)
	Modelos.desligar_sombras(vis)
	for c in vis.get_meta("chamas", []):
		(c as Node3D).visible = false
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(3.2)], pai, 6.0, 22.0)
	o.rotacao = Vector3(r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0), r.randf_range(-1.5, 1.5))
	o.pontos = 250

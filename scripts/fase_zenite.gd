class_name FaseZenite
extends FaseBase
## =============================================================================
##  ZÊNITE — o Mundo-Trono dos Imperadores Supremos (Ato III, a batalha final).
##
##  Voo rasante pela avenida imperial de uma cidade do tamanho de um planeta:
##  piso de ônix polido com veios de ouro, torres negras e douradas, obeliscos,
##  pontes, muralhas e baterias antiaéreas; holofotes riscam a atmosfera âmbar
##  e, no céu, o núcleo da Galáxia X domina tudo. Ao fundo, a Cidadela Suprema.
##  Nas prisões flutuantes estão povos de todos os mundos de Ártemis.
##  No meio da fase, o Berço de Estase onde {ALA} está pres[o|a]: derrube os
##  quatro geradores do campo e a ala volta a voar ao seu lado (e a atirar).
##  No fim, a avenida se abre sobre o Abismo do Trono e de lá sobe o TRONO
##  SUPREMO com Xerion, Kravos e Nyxara — e a Coroa que sustenta tudo.
##
##  Modelos, céu, prisões e o chefe: scripts/modelos_supremos.gd
## =============================================================================

const ALTURA := 16.0
const MEIA_AVENIDA := ModelosSupremos.ZENITE_AVENIDA
const MEIA_ABISMO := ModelosSupremos.ZENITE_ABISMO
const D_ALA := 2450.0
const COR_ALA := "{ALA} — ALA DA TEG"
const VEGA := "ALMIRANTE VEGA — COMANDO DA TEG"
const LIRA := "DRA. LIRA SOREN — CIÊNCIA DA TEG"

## Piso da cidade: lajes de ônix polido, juntas e faixas de ouro, as linhas
## rubi da avenida com pulsos de luz correndo para o Trono e o Abismo do
## Trono recortado no fim. O shader mora em ModelosSupremos (a cinemática
## final também usa).
const SHADER_CHAO := ModelosSupremos.SHADER_CHAO

var _mat_chao: ShaderMaterial
var _chao: MeshInstance3D
var _mat_ceu: ShaderMaterial
var _cidadela: Node3D
var _horizonte: Node3D
var _fundo_abismo: MeshInstance3D
var _mat_parede: StandardMaterial3D
var _berco: Node3D = null
var _berco_z := -320.0
var _berco_t := 0.0
var _geradores_vivos := 0
var _ala: ModelosSupremos.Aliado = null
var _fenix: Array = []
var _avisou_furia := false
var _caidos := 0


func _tipos_para_aquecer() -> Array:
	return ["guarda_imperial", "sentinela_imperial", "torreta_imperial", "lanca_imperial", "armada_caca"]


func _som_ambiente() -> String:
	return "cidade"


# -----------------------------------------------------------------------------
#  Ambiente
# -----------------------------------------------------------------------------
func _configurar_ambiente() -> void:
	tema = "zenite"
	altura_trilho = ALTURA
	limite_x = 15.0
	limite_y_min = -7.0
	limite_y_max = 8.0
	camera.far = 4200.0
	var ceu := ModelosSupremos.ceu_galaxia_x({"dir_nucleo": Vector3(0.12, 0.42, -1.0), "tam_nucleo": 0.5,
			"normal_disco": Vector3(0.25, 1.0, 0.35), "intensidade": 1.0, "horizonte": 1.0,
			"cor_horizonte": Color(0.5, 0.24, 0.1), "cor_chao": Color(0.03, 0.018, 0.012)})
	_mat_ceu = ceu.sky_material as ShaderMaterial
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.ambient_light_color = Color(0.42, 0.32, 0.26)
	ambiente.ambient_light_energy = 0.42
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.glow_intensity = 1.0
	ambiente.glow_bloom = 0.1
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.17, 0.09, 0.045)
	ambiente.fog_light_energy = 1.0
	ambiente.fog_sun_scatter = 0.15
	ambiente.fog_density = 0.0009
	ambiente.fog_sky_affect = 0.0
	ambiente.volumetric_fog_density = 0.0016
	ambiente.volumetric_fog_albedo = Color(0.85, 0.6, 0.42)
	ambiente.volumetric_fog_emission = Color(0.006, 0.0025, 0.001)
	ambiente.volumetric_fog_anisotropy = 0.15
	ambiente.volumetric_fog_length = 220.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.set_meta("quer_ssr", true)
	# a luz dourada do núcleo, à frente e do alto
	sol.light_color = Color(1.0, 0.8, 0.52)
	sol.light_energy = 1.6
	sol.rotation_degrees = Vector3(-30, 150, 0)
	# piso de ônix (segue o trilho)
	_mat_chao = ShaderMaterial.new()
	_mat_chao.shader = Shader.new()
	_mat_chao.shader.code = SHADER_CHAO
	_mat_chao.set_shader_parameter("meia_avenida", MEIA_AVENIDA)
	_mat_chao.set_shader_parameter("meia_abismo", MEIA_ABISMO)
	if not Game.modo_arcade:
		_mat_chao.set_shader_parameter("inicio_abismo", -(comprimento - 150.0))
	_chao = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2600, 2600)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	_chao.mesh = pm
	_chao.material_override = _mat_chao
	_chao.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_chao)
	seguir_trilho(_chao, -800.0)
	# o fundo do Abismo do Trono (o coração de Zênite brilha lá embaixo)
	_fundo_abismo = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(MEIA_ABISMO * 1.6, 2600)
	_fundo_abismo.mesh = q
	_fundo_abismo.material_override = Modelos.brilho(Color(1.0, 0.36, 0.1), 0.45, true)
	_fundo_abismo.rotation_degrees = Vector3(-90, 0, 0)
	_fundo_abismo.position.y = -420.0
	_fundo_abismo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fundo_abismo)
	seguir_trilho(_fundo_abismo, -800.0)
	_mat_parede = StandardMaterial3D.new()
	_mat_parede.albedo_color = Color(0.035, 0.03, 0.035)
	_mat_parede.metallic = 0.85
	_mat_parede.roughness = 0.3
	_criar_horizonte()
	_criar_cidadela()
	# a ala já livre (começando do checkpoint ou mais adiante)
	if not Game.modo_arcade and distancia >= D_ALA + 120.0:
		_juntar_ala(false)


## Silhuetas gigantes ao longe (seguem o trilho: ficam sempre no horizonte).
func _criar_horizonte() -> void:
	_horizonte = Node3D.new()
	_horizonte.name = "Horizonte"
	add_child(_horizonte)
	seguir_trilho(_horizonte, 0.0)
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for pfx in ["cid_torre_a", "cid_torre_b"]:
		var xf: Array = []
		for i in 26:
			var lado := -1.0 if i % 2 == 0 else 1.0
			var x := lado * r.randf_range(520.0, 1300.0)
			var z := r.randf_range(-2600.0, -500.0)
			var s := r.randf_range(9.0, 18.0)
			xf.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, s * r.randf_range(0.9, 1.5), s)), Vector3(x, 0, z)))
		for par in ModelosSupremos.pecas(pfx, "cid"):
			var mi := multimesh(_horizonte, par[0], par[1], xf)
			mi.extra_cull_margin = 3000.0
	# cruzadores da Armada pairando sobre a cidade
	for par in [[Vector3(-700.0, 300.0, -1700.0), 0.8, 0.4], [Vector3(820.0, 380.0, -2300.0), 0.9, -0.5]]:
		var m: Variant = Modelos.do_modulo("criar", "armada_cruzador")
		if m is Node3D:
			var n := m as Node3D
			n.position = par[0]
			n.scale = Vector3.ONE * float(par[1])
			n.rotation.y = float(par[2])
			Modelos.desligar_sombras(n)
			_horizonte.add_child(n)


## A Cidadela Suprema: a torre-coroa no fim da avenida (sempre à frente).
func _criar_cidadela() -> void:
	_cidadela = Node3D.new()
	_cidadela.name = "Cidadela"
	add_child(_cidadela)
	var centro := ModelosSupremos.pivo(_cidadela, "Centro")
	centro.scale = Vector3(26, 24, 26)
	ModelosSupremos.encaixar(centro, "cid_torre_b", ModelosSupremos.mats("cid"))
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		var t := ModelosSupremos.pivo(_cidadela, "Torre%d" % i, Vector3(cos(a), 0, sin(a)) * 150.0)
		var s := 14.0 + (i % 2) * 4.0
		t.scale = Vector3(s, s, s)
		t.rotation.y = a
		ModelosSupremos.encaixar(t, "cid_torre_a" if i % 2 == 0 else "cid_obelisco", ModelosSupremos.mats("cid"))
	ModelosSupremos.halo(_cidadela, Vector3(0, 430, 0), 60.0, Color(1.0, 0.6, 0.25), 0.5)
	Modelos.desligar_sombras(_cidadela)


func _physics_process(delta: float) -> void:
	super(delta)
	# a Cidadela recua até a hora do Trono
	if _cidadela:
		var frente := clampf(comprimento + 700.0 - distancia, 520.0, 2700.0) if not Game.modo_arcade else 2700.0
		_cidadela.position = Vector3(0, -6.0, trilho.position.z - frente)
	# a prisão da ala
	if _berco != null and is_instance_valid(_berco):
		_berco_t += delta
		_berco_z = lerpf(_berco_z, -82.0, 1.0 - exp(-1.2 * delta))
		_berco.position = Vector3(sin(_berco_t * 0.5) * 3.0, altura_trilho + 13.0 + sin(_berco_t * 0.8) * 1.2, trilho.position.z + _berco_z)
		_berco.rotation.y = sin(_berco_t * 0.3) * 0.2
		var nave: Node3D = _berco.get_meta("nave")
		if is_instance_valid(nave):
			nave.rotation.z = 0.18 + sin(_berco_t * 2.7) * 0.05
		if _berco_t > 24.0 and _geradores_vivos > 0:
			_libertar_ala(true)
	if estado == "chefe" and is_instance_valid(chefe) and chefe.furioso and not _avisou_furia:
		_avisou_furia = true
		_mat_ceu.set_shader_parameter("intensidade", 1.35)
		_mat_ceu.set_shader_parameter("cor_horizonte", Color(0.7, 0.15, 0.06))
		ambiente.fog_light_color = Color(0.45, 0.12, 0.06)


func altura_chao(_x: float, _z: float) -> float:
	return 0.0


func _radio(titulo: String, texto: String, dur: float = 8.0) -> void:
	if not is_inside_tree():
		return
	Game.sfx.tocar("alerta", -14.0, 0.0)
	hud.transmissao(Game.txt(titulo), Game.txt(texto), dur)


## Fala da ala, se já estiver livre (senão, de quem estiver no rádio).
func _radio_ala(texto: String, reserva: String = "", dur: float = 7.0) -> void:
	if _ala != null and is_instance_valid(_ala):
		_radio(COR_ALA, texto, dur)
	elif reserva != "":
		_radio(VEGA, reserva, dur)


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(60.0, "Zênite — voe rasante pela Avenida Imperial", Color(1.0, 0.78, 0.4))
	_onda(150.0, "guarda_imperial", "escolta", 3)
	_onda(260.0, "sentinela_imperial", "v", 5)
	_texto(320.0, "Prisões! Atire nas celas para libertar os povos de Ártemis", UI.COR_SUCESSO)
	_capsula_ev(340.0, -6.0, 2.0)
	_ev(400.0, _baterias.bind(3))
	_onda(480.0, "lanca_imperial", "kamikaze", 4)
	_capsula_ev(560.0, 7.0, -1.0)
	_item_ev(620.0, "laser", 0.0, 0.0)
	_onda(700.0, "sentinela_imperial", "circulo", 6)
	_capsula_ev(800.0, 0.0, 4.0)
	_ev(880.0, _radio.bind(VEGA, "Nerídios, Verdanos, Ferrenses, Ígneos... {NOME}, essas prisões têm gente de todos os mundos de Ártemis. Abra todas que puder!", 8.0))
	_onda(960.0, "guarda_imperial", "escolta", 3)
	_ev(1060.0, _barreira)
	_onda(1160.0, "armada_caca", "escolta", 4)
	_capsula_ev(1240.0, -8.0, 0.0)
	_capsula_ev(1270.0, 6.0, 3.0)
	_ev(1330.0, _baterias.bind(4))
	_aneis_ev(1420.0, 5)
	_onda(1500.0, "lanca_imperial", "kamikaze", 5)
	_ev(1560.0, _radio.bind(LIRA, "Captei o transponder de {ALA}! Fica no centro da Cidadela, a menos de mil metros. Os sinais vitais estão fracos... mas [ele|ela] está viv[o|a]!", 8.0))
	_onda(1640.0, "sentinela_imperial", "linha", 6)
	_item_ev(1700.0, "escudo", 0.0, 0.0)
	_capsula_ev(1760.0, 4.0, -2.0)
	_ev(1840.0, _barreira)
	_onda(1920.0, "guarda_imperial", "escolta", 4)
	_ev(2000.0, _baterias.bind(4))
	_capsula_ev(2080.0, -5.0, 3.0)
	_item_ev(2140.0, "bomba", 0.0, 0.0)
	_onda(2200.0, "sentinela_imperial", "v", 7)
	_onda(2300.0, "lanca_imperial", "kamikaze", 4)
	# --- a prisão de {ALA}
	_ev(D_ALA, _iniciar_berco)
	_onda(D_ALA + 60.0, "guarda_imperial", "escolta", 2)
	_onda(D_ALA + 220.0, "sentinela_imperial", "circulo", 6)
	_onda(D_ALA + 380.0, "armada_caca", "escolta", 3)
	_capsula_ev(2960.0, -6.0, 1.0)
	_capsula_ev(2990.0, 6.0, 3.0)
	_ev(3060.0, _baterias.bind(4))
	_onda(3140.0, "lanca_imperial", "kamikaze", 6)
	_ev(3320.0, _barreira)
	_onda(3400.0, "guarda_imperial", "escolta", 4)
	_item_ev(3480.0, "laser", 0.0, 0.0)
	_capsula_ev(3540.0, 0.0, -3.0)
	_onda(3620.0, "sentinela_imperial", "v", 9)
	_ev(3700.0, _baterias.bind(5))
	_aneis_ev(3780.0, 6)
	_onda(3860.0, "lanca_imperial", "kamikaze", 6)
	_ev(3920.0, _chegam_fenix)
	_onda(4000.0, "armada_caca", "escolta", 5)
	_capsula_ev(4080.0, -7.0, 2.0)
	_capsula_ev(4110.0, 7.0, -1.0)
	_ev(4170.0, _barreira)
	_onda(4260.0, "guarda_imperial", "escolta", 5)
	_onda(4360.0, "sentinela_imperial", "circulo", 8)
	_item_ev(4420.0, "escudo", 0.0, 0.0)
	_ev(4480.0, _radio_ala.bind("Lá está o Trono Supremo, {NOME}. Juntos, como sempre: você pela esquerda, eu pela direita.",
			"Lá está o Trono Supremo. A TEG inteira está com você, {NOME}.", 7.0))
	_ev(4560.0, _baterias.bind(5))
	_onda(4660.0, "lanca_imperial", "kamikaze", 6)
	_texto(4800.0, "O ABISMO DO TRONO", Color(1.0, 0.6, 0.25))
	_item_ev(4860.0, "bomba", 0.0, 0.0)
	_item_ev(4900.0, "escudo", 3.0, 2.0)
	_ev(5000.0, tremer.bind(0.6))
	_texto(5150.0, "Algo se ergue do abismo...", UI.COR_PERIGO)
	_ev(5250.0, tremer.bind(1.0))


## Baterias antiaéreas nos pedestais à beira da avenida.
func _baterias(n: int) -> void:
	if estado != "jogando":
		return
	hud.aviso_curto("BATERIAS ANTIAÉREAS!", UI.COR_PERIGO)
	var mats_cid := ModelosSupremos.mats("cid")
	for i in n:
		var lado := -1.0 if i % 2 == 0 else 1.0
		var x := lado * rng.randf_range(17.0, 25.0)
		var z := trilho.position.z - 200.0 - i * 34.0
		var vis := Node3D.new()
		var pedestal := ModelosSupremos.pivo(vis, "Pedestal")
		pedestal.scale = Vector3(1.25, 1.1, 1.25)
		ModelosSupremos.encaixar(pedestal, "cid_bloco", mats_cid)
		var o := criar_obstaculo(Vector3(x, 0, z), vis, [Obstaculo.caixa(Vector3(8.2, 5.9, 8.2), Vector3(0, 2.95, 0))], null, -1.0, 30.0)
		o.set_meta("temporario", true)
		get_tree().create_timer(20.0, false).timeout.connect(o.queue_free)
		criar_inimigo("torreta_imperial", Vector3(x, 5.8, z), "torre", {})


## Barreira de feixes atravessando a avenida: ache a fresta.
func _barreira() -> void:
	if estado != "jogando":
		return
	hud.aviso("BARREIRA DE FEIXES! ACHE A FRESTA!", UI.COR_PERIGO, 2.2)
	Game.sfx.tocar("alerta", -8.0, 0.0)
	var z := trilho.position.z - 230.0
	var xb := limite_x + 6.0
	var raiz := Node3D.new()
	add_child(raiz)
	for s: float in [-1.0, 1.0]:
		var p := ModelosSupremos.pivo(raiz, "Pilar", Vector3(s * xb, 0, z))
		p.scale = Vector3(2.0, 2.6, 2.0)
		ModelosSupremos.encaixar(p, "cid_obelisco", ModelosSupremos.mats("cid"))
	var niveis := [-5.0, 0.0, 5.0]
	var fresta := rng.randi() % niveis.size()
	for i in niveis.size():
		if i == fresta:
			continue
		var y := altura_trilho + float(niveis[i])
		var f := ModelosSupremos.Feixe.new()
		f.fase = self
		f.p0 = Vector3(-xb, y, z)
		f.p1 = Vector3(xb, y, z)
		f.cor = ModelosSupremos.RUBI
		f.largura = 1.6
		f.permanente = true
		f.nocivo = true
		f.dano = 18.0
		raiz.add_child(f)
	# feixe vertical, que obriga a escolher um lado
	if rng.randf() < 0.5:
		var xv := rng.randf_range(-6.0, 6.0)
		var fv := ModelosSupremos.Feixe.new()
		fv.fase = self
		fv.p0 = Vector3(xv, altura_trilho - 10.0, z)
		fv.p1 = Vector3(xv, altura_trilho + 10.0, z)
		fv.cor = ModelosSupremos.RUBI
		fv.largura = 1.4
		fv.permanente = true
		fv.dano = 18.0
		raiz.add_child(fv)
	get_tree().create_timer(14.0, false).timeout.connect(raiz.queue_free)


## A Esquadra Fênix chega para a batalha final.
func _chegam_fenix() -> void:
	_radio(VEGA, "Esquadra Fênix entrando na atmosfera de Zênite! {NOME}, a frota inteira está com você.", 6.0)
	for rel in [Vector3(-30.0, 12.0, -46.0), Vector3(32.0, 14.0, -56.0)]:
		var a := ModelosSupremos.Aliado.new()
		a.fase = self
		a.rel = rel
		a.cadencia = 0.8
		a.dano = 0.5
		a.de = rel + Vector3(0, 20, 90)
		a.chegada = 3.0
		add_child(a)
		_fenix.append(a)


# -----------------------------------------------------------------------------
#  A prisão de {ALA}: o Berço de Estase
# -----------------------------------------------------------------------------
func _iniciar_berco() -> void:
	if _berco != null or _ala != null:
		return
	_berco = ModelosSupremos.berco_ala()
	_berco.scale = Vector3.ONE * 1.5
	_berco_z = -330.0
	_berco_t = 0.0
	add_child(_berco)
	_berco.position = Vector3(0, altura_trilho + 13.0, trilho.position.z + _berco_z)
	var campo: Node3D = _berco.get_meta("campo") if _berco.has_meta("campo") else null
	var geradores: Array = _berco.get_meta("geradores", [])
	_geradores_vivos = 0
	for g in geradores:
		var vis := ModelosSupremos.gerador()
		var o := criar_obstaculo(g, vis, [Obstaculo.esfera(1.8)], _berco, 12.0, 25.0)
		o.pontos = 500
		o.ao_destruir = _gerador_caiu
		o.rotacao = Vector3(0, 1.2, 0)
		_geradores_vivos += 1
		if campo != null:
			var f := ModelosSupremos.Feixe.new()
			f.fase = self
			f.no_a = o
			f.no_b = campo
			f.cor = ModelosSupremos.RUBI
			f.largura = 0.5
			f.permanente = true
			f.nocivo = false
			f.intensidade_base = 0.6
			add_child(f)
	Game.sfx.tocar("alerta", -4.0, 0.0)
	hud.aviso(Game.txt("A PRISÃO DE {ALA}! DESTRUA OS 4 GERADORES!"), UI.COR_DESTAQUE, 3.0)
	_radio(LIRA, "É ali! O Berço de Estase... {ALA} está dentro do campo! Derrube os quatro geradores, {NOME} — sem eles, o campo cai!", 8.0)


func _gerador_caiu(pos: Vector3) -> void:
	_geradores_vivos -= 1
	Efeitos.onda_choque(self, pos, 12.0, ModelosSupremos.RUBI)
	Game.sfx.tocar("explosao_grande", -6.0, 0.0)
	if _geradores_vivos > 0:
		hud.aviso_curto("GERADOR DESTRUÍDO! FALTAM %d" % _geradores_vivos, UI.COR_SUCESSO)
		if _berco != null and is_instance_valid(_berco) and _berco.has_meta("campo"):
			var campo := _berco.get_meta("campo") as MeshInstance3D
			var m := campo.material_override as ShaderMaterial
			m.set_shader_parameter("intensidade", 0.35 + 0.65 * _geradores_vivos / 4.0)
	else:
		_libertar_ala(false)


func _libertar_ala(sozinha: bool) -> void:
	if _berco == null or not is_instance_valid(_berco) or _ala != null:
		return
	_geradores_vivos = 0
	var centro := _berco.global_position
	var campo: Node3D = _berco.get_meta("campo") if _berco.has_meta("campo") else null
	if campo:
		campo.visible = false
	var nave: Node3D = _berco.get_meta("nave") if _berco.has_meta("nave") else null
	if nave:
		nave.visible = false
	for c in _berco.get_children():
		if c is Obstaculo:
			c.queue_free()
	Efeitos.onda_choque(self, centro, 30.0, Color(1.0, 0.7, 0.35))
	Efeitos.explosao(self, centro + Vector3(0, -6, 0), 4.0, tema)
	Game.sfx.tocar("brilho", -2.0, 0.0)
	tremer(0.6)
	_juntar_ala(true, centro)
	# o berço vazio despenca na cidade
	var b := _berco
	_berco = null
	var tw := b.create_tween()
	tw.tween_property(b, "position", b.position + Vector3(0, -60.0, -40.0), 2.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(b, "rotation:z", 0.8, 2.6)
	tw.tween_callback(func() -> void:
		if is_instance_valid(b) and b.is_inside_tree():
			Efeitos.explosao(self, b.global_position, 8.0, tema)
			Game.sfx.tocar("explosao_grande", -4.0, 0.0)
			b.queue_free())
	hud.mostrar_titulo(Game.txt("{ALA} LIBERTAD[O|A]!"), "A ala voltou à luta", 3.0)
	get_tree().create_timer(16.0, false).timeout.connect(_radio_ala.bind("Eles me mantiveram acordad[o|a] no campo o tempo todo... Eu vi o Trono, {NOME}. São três Imperadores — e a Coroa entre eles é o que sustenta tudo.", "", 9.0))
	if sozinha:
		_radio(COR_ALA, "Deixa comigo: sobrecarreguei o campo por dentro! {NOME}... eu sabia que você vinha. Agora vamos derrubar esse Trono — juntos.", 9.0)
	else:
		_radio(COR_ALA, "{NOME}! Eu sabia que você vinha! Me dá cobertura enquanto os motores esquentam... Pronto. Agora vamos derrubar esse Trono — juntos!", 9.0)


## A ala entra em formação (vinda do berço ou já voando, no checkpoint).
func _juntar_ala(do_berco: bool, de_onde: Vector3 = Vector3.ZERO) -> void:
	_ala = ModelosSupremos.Aliado.new()
	_ala.fase = self
	_ala.name = "Ala"
	_ala.rel = Vector3(7.5, 2.5, -13.0)
	_ala.seguir_jogador = 0.7
	_ala.cadencia = 0.32
	_ala.dano = 0.6
	if do_berco:
		_ala.de = de_onde - Vector3(0, altura_trilho, trilho.position.z)
		_ala.chegada = 3.0
	add_child(_ala)


# -----------------------------------------------------------------------------
#  O Trono Supremo
# -----------------------------------------------------------------------------
func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "trono"
	Game.sfx.tocar("braam", 0.0, 0.0)
	tremer(1.4)
	Efeitos.onda_choque(self, Vector3(0, 0, trilho.position.z - 96.0), 60.0, Color(1.0, 0.55, 0.2))
	get_tree().create_timer(9.0, false).timeout.connect(_radio_ala.bind(
			"Três alvos, {NOME}: Kravos à esquerda, Nyxara à direita e Xerion no centro. Cada um tem o seu ataque — derrube um de cada vez!",
			"Três alvos, {NOME}: derrube os Imperadores um de cada vez!", 8.0))
	return c


## Chamado pelo Trono (ModelosSupremos.VisTrono) quando um Imperador cai.
func ao_cair_imperador(nome: String) -> void:
	_caidos += 1
	var falas := {
		"KRAVOS": "Kravos caiu! Chega de decretos!",
		"NYXARA": "Nyxara caiu! O eclipse acabou!",
		"XERION": "Xerion caiu! O Imperador de Ouro não é mais nada!",
	}
	if _caidos < 3:
		_radio_ala(str(falas.get(nome, "Um deles caiu!")) + " Faltam %d, {NOME}!" % (3 - _caidos), str(falas.get(nome, "")), 4.5)


## Chamado pelo Trono quando os três caem e a Coroa desperta.
func ao_despertar_coroa() -> void:
	_radio_ala("A Coroa está viva! É ela que sustenta o Trono — tudo no centro dela, {NOME}! AGORA!",
			"A Coroa despertou! Tudo no centro dela, {NOME}!", 6.0)


func _ao_derrotar_chefe() -> void:
	get_tree().create_timer(1.6).timeout.connect(_radio_ala.bind(
			"Acabou... {NOME}, o Trono caiu. Acabou de verdade. Vamos para casa.",
			"O Trono caiu! Os Imperadores Supremos caíram!", 6.0))
	super()


func _libertar(pos: Vector3) -> void:
	super(pos)
	ModelosSupremos.libertar_prisioneiros(self, pos)


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
const PECAS_FRENTE := ["cid_torre_a", "cid_bloco", "cid_torre_b", "cid_muralha", "cid_torre_a", "cid_torre_b"]


func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var d0 := -z0
	var abismo := not Game.modo_arcade and d0 >= comprimento - 150.0
	var mats_cid := ModelosSupremos.mats("cid")
	# --- fileira da frente (à beira da avenida); some na praça do abismo
	if not abismo:
		var pfx: String = PECAS_FRENTE[posmod(indice, PECAS_FRENTE.size())]
		var xf: Array = []
		for s: float in [-1.0, 1.0]:
			if pfx == "cid_muralha":
				var b := Basis(Vector3.UP, 0.0 if s < 0.0 else PI).scaled(Vector3(2.2, 1.6, 2.4))
				xf.append(Transform3D(b, Vector3(s * 44.0, 0, (z0 + z1) * 0.5)))
				continue
			var n := 2 if pfx == "cid_bloco" else 3
			for i in n:
				var z := lerpf(z0, z1, (i + r.randf_range(0.2, 0.8)) / n)
				var x := s * r.randf_range(38.0, 50.0)
				var esc := r.randf_range(3.6, 4.8) if pfx != "cid_bloco" else r.randf_range(2.6, 3.4)
				var alt := esc * r.randf_range(0.85, 1.25)
				xf.append(Transform3D(Basis(Vector3.UP, r.randi_range(0, 3) * PI * 0.5).scaled(Vector3(esc, alt, esc)), Vector3(x, 0, z)))
		for par in ModelosSupremos.pecas(pfx, "cid"):
			multimesh(raiz, par[0], par[1], xf, [], true)
		# obeliscos marcando a avenida
		var xo: Array = []
		for s: float in [-1.0, 1.0]:
			xo.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.8, 2.2, 1.8)), Vector3(s * (MEIA_AVENIDA + 2.5), 0, z0 - 25.0)))
		for par in ModelosSupremos.pecas("cid_obelisco", "cid"):
			multimesh(raiz, par[0], par[1], xo)
	else:
		_paredes_abismo(raiz, z0, z1)
	# --- quarteirões ao fundo (a silhueta da cidade)
	var pfx2 := "cid_torre_b" if indice % 2 == 0 else "cid_torre_a"
	var xf2: Array = []
	var x_min := 70.0 if not abismo else MEIA_ABISMO + 60.0
	for i in int(7 * dens) + 3:
		var s := -1.0 if i % 2 == 0 else 1.0
		var x := s * r.randf_range(x_min, 420.0)
		var esc := r.randf_range(4.5, 9.0) * (1.0 + absf(x) / 500.0)
		xf2.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(esc, esc * r.randf_range(0.8, 1.6), esc)), Vector3(x, 0, r.randf_range(z1, z0))))
	for par in ModelosSupremos.pecas(pfx2, "cid"):
		var mi := multimesh(raiz, par[0], par[1], xf2)
		mi.visibility_range_end = 1900.0
	# --- holofotes riscando a atmosfera
	if indice % 6 == 3:
		var f := ModelosSupremos.Feixe.new()
		f.fase = self
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(140.0, 320.0)
		f.p0 = Vector3(x, 0, z0)
		f.p1 = Vector3(x * 1.4 + r.randf_range(-80, 80), 700.0, z0 - r.randf_range(100.0, 400.0))
		f.cor = Color(1.0, 0.7, 0.35)
		f.largura = 7.0
		f.permanente = true
		f.nocivo = false
		f.intensidade_base = 0.18
		raiz.add_child(f)
	# --- pontes altas sobre a avenida
	if not abismo and indice % 9 == 5:
		_ponte(raiz, z0 - 25.0)
	if not trecho_livre_para_obstaculos(z0):
		return
	# --- pilares e destroços no caminho
	if r.randf() < 0.16:
		var x := r.randf_range(-12.0, 12.0)
		_pilar(raiz, Vector3(x, 0, r.randf_range(z1, z0)))


func _ponte(raiz: Node3D, z: float) -> void:
	# alta o bastante para a câmera passar por baixo sem atravessá-la
	var p := ModelosSupremos.pivo(raiz, "Ponte", Vector3(0, altura_trilho + limite_y_max + 13.0, z))
	p.scale = Vector3.ONE * 2.6
	ModelosSupremos.encaixar(p, "cid_ponte", ModelosSupremos.mats("cid"))
	for s: float in [-1.0, 1.0]:
		var c := ModelosSupremos.pivo(raiz, "Cabeceira", Vector3(s * 36.0, 0, z))
		c.scale = Vector3(1.6, 5.2, 1.6)
		ModelosSupremos.encaixar(c, "cid_bloco", ModelosSupremos.mats("cid"))


## Obelisco no meio da avenida (indestrutível): desvie.
func _pilar(raiz: Node3D, pos: Vector3) -> void:
	var vis := Node3D.new()
	var p := ModelosSupremos.pivo(vis, "Obelisco")
	p.scale = Vector3(1.4, 3.4, 1.4)
	ModelosSupremos.encaixar(p, "cid_obelisco", ModelosSupremos.mats("cid"))
	criar_obstaculo(pos, vis, [Obstaculo.cilindro(1.35, 31.0, Vector3(0, 15.5, 0))], raiz, -1.0, 30.0)


## Paredes do Abismo do Trono: nervuras de ouro descendo e arcos que
## atravessam o abismo em várias profundidades (dão a noção da queda).
func _paredes_abismo(raiz: Node3D, z0: float, z1: float) -> void:
	var caixa := BoxMesh.new()
	caixa.size = Vector3(1, 1, 1)
	var zc := (z0 + z1) * 0.5
	var paredes: Array = []
	var nervuras: Array = []
	var arcos: Array = []
	var luzes: Array = []
	for s: float in [-1.0, 1.0]:
		paredes.append(Transform3D(Basis.IDENTITY.scaled(Vector3(4.0, 420.0, TAM_TRECHO + 0.5)), Vector3(s * (MEIA_ABISMO + 2.0), -210.0, zc)))
		for k in 4:
			var z := z0 - (k + 0.5) * TAM_TRECHO / 4.0
			nervuras.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 400.0, 1.8)), Vector3(s * (MEIA_ABISMO - 0.6), -200.0, z)))
			luzes.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.5, 2.4, 0.9)), Vector3(s * (MEIA_ABISMO - 1.5), -6.0, z)))
	if int(-z0 / TAM_TRECHO) % 2 == 0:
		for k in 4:
			var y: float = [-48.0, -115.0, -200.0, -300.0][k]
			var z := zc + (k - 1.5) * 9.0
			arcos.append(Transform3D(Basis.IDENTITY.scaled(Vector3(MEIA_ABISMO * 2.0 + 4.0, 3.2, 5.0)), Vector3(0, y, z)))
			luzes.append(Transform3D(Basis.IDENTITY.scaled(Vector3(MEIA_ABISMO * 2.0, 0.5, 0.6)), Vector3(0, y + 1.9, z - 2.6)))
	multimesh(raiz, caixa, _mat_parede, paredes + arcos)
	multimesh(raiz, caixa, ModelosSupremos.mats("cid")["ouro"], nervuras)
	multimesh(raiz, caixa, Modelos.brilho(Color(1.0, 0.5, 0.16), 3.0), luzes)

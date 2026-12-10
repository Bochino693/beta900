class_name SelecaoPiloto
extends Node3D
## =============================================================================
##  Novo jogo do Modo História: escolha do protagonista e nome.
##
##  Plataforma de embarque da Estação Aurora, em órbita de Nerídia. Os dois
##  pilotos do Esquadrão Corvo, da Tropa de Exploração Galáctica (TEG), sobre
##  pedestais holográficos, com a X-1 estacionada atrás.
##    Etapa 1: ◀ ▶ escolhe o protagonista (homem ou mulher). O outro vira o
##             ALA — o personagem secundário da história (duas versões do jogo).
##    Etapa 2: o jogador digita o próprio nome no teclado da tela (joystick:
##             direcional + A; B apaga; START confirma) ou no teclado físico.
##  Os corpos vêm de ModelosPovos.corpo("piloto_homem" / "piloto_mulher").
## =============================================================================

const ALTURA := 1.82
const LADO := 1.45
const MAX_NOME := 16

const FICHAS := {
	"homem": {
		"linha": "PILOTO DE CAÇA  ·  ESQUADRÃO CORVO  ·  212 MISSÕES",
		"bio": "Nasceu nas plataformas flutuantes de Nerídia e entrou para a TEG aos dezenove anos. Resgatou colonos em tempestades, escoltou cargueiros pelo Cinturão de Ferro e nunca deixou um ala para trás. Calmo sob fogo — teimoso fora dele.",
		"ala": "TENENTE AYLA MORENO — sua ala. Atiradora de elite nascida nos recifes de Nerídia: fria, precisa e leal até o fim. Seria capaz de voar para dentro de uma estrela por você.",
	},
	"mulher": {
		"linha": "PILOTO DE CAÇA  ·  ESQUADRÃO CORVO  ·  198 MISSÕES",
		"bio": "Cresceu nos estaleiros orbitais de Verdânia, entre motores desmontados. Maior nota da história da academia de voo da TEG e a única a pousar um cargueiro sem propulsão. Fala pouco. Voa como ninguém.",
		"ala": "TENENTE CAIO MORENO — seu ala. Ex-piloto de corrida das luas de Verdânia: arrisca demais e ri do perigo. Seria capaz de voar para dentro de uma estrela por você.",
	},
}

const TECLAS := [
	["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"],
	["K", "L", "M", "N", "O", "P", "Q", "R", "S", "T"],
	["U", "V", "W", "X", "Y", "Z", "Á", "É", "Í", "Ó"],
	["Ú", "Ã", "Õ", "Ç", "Â", "Ê", "Ô", "À", "-", "'"],
]

var _camera: Camera3D
var _escolha := "homem"
var _etapa := "genero"   # "genero" | "nome"
var _nome := ""
var _t := 0.0
var _pronto := false
var _saindo := false
var _pilotos := {}   # id -> {"no": Node3D, "luz": SpotLight3D, "mesa": ShaderMaterial, "x": float}
var _cam_x := 0.0

# interface
var _titulo: Label
var _posto: Label
var _linha: Label
var _bio: Label
var _ala: Label
var _painel: Control
var _dica: Label
var _flash: ColorRect
var _tags := {}       # id -> Label3D sobre o pedestal
var _teclado: Control
var _campo: Label
var _primeira_tecla: Button


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_montar_cena()
	_montar_interface()
	_escolha = Game.piloto()
	_cam_x = _pilotos[_escolha]["x"]
	_atualizar_ficha(false)
	Game.sfx.tocar_ambiente("espaco")
	await get_tree().create_timer(0.5).timeout
	_pronto = true
	if Game.args.has("etapa"):
		_nome = "Marina"
		_ir_para_nome()


# -----------------------------------------------------------------------------
#  Cena
# -----------------------------------------------------------------------------
func _montar_cena() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_espaco", {
		"cor_nebula_a": Color(0.08, 0.3, 0.6), "cor_nebula_b": Color(0.3, 0.1, 0.45),
		"intensidade_nebula": 0.9, "semente": Vector3(4, 2, 8), "mostrar_sol": 0.0,
	})
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = ceu
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.16, 0.2, 0.3)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.set_meta("quer_ssr", true)
	env.set_meta("quer_ssao", true)
	we.environment = env
	add_child(we)
	Game.ajustar_ambiente(env)

	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.near = 0.05
	_camera.far = 20000.0
	add_child(_camera)
	_camera.make_current()

	# estrela distante e Nerídia lá embaixo, vistas pela boca do hangar
	var pos_sol := Vector3(-5200, 1400, -3800)
	var sol := DirectionalLight3D.new()
	sol.light_color = Color(1.0, 0.93, 0.84)
	sol.light_energy = 0.9
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 30.0
	add_child(sol)
	sol.look_at_from_position(Vector3.ZERO, -pos_sol.normalized(), Vector3.UP)
	var p := Planeta.new()
	p.id = "neridia"
	p.raio = 2600.0
	p.segmentos = 192
	p.velocidade_rotacao = 0.002
	p.position = Vector3(900, -3300, -6200)
	add_child(p)
	p.definir_sol((pos_sol - p.position).normalized())

	# piso espelhado da plataforma, que some no escuro nas bordas
	var piso := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	piso.mesh = pm
	var sh := Shader.new()
	sh.code = SHADER_PISO
	var mp := ShaderMaterial.new()
	mp.shader = sh
	piso.material_override = mp
	add_child(piso)

	# X-1 estacionada atrás dos pilotos
	var nave := Modelos.nave_jogador("x1")
	nave.position = Vector3(0.4, 1.0, -9.5)
	nave.rotation_degrees = Vector3(0, 152, 0)
	nave.scale = Vector3.ONE * 1.15
	add_child(nave)
	for c in nave.get_meta("chamas", []):
		if is_instance_valid(c):
			(c as Node3D).visible = false
	var luz_nave := SpotLight3D.new()
	luz_nave.light_color = Color(0.55, 0.78, 1.0)
	luz_nave.light_energy = 6.0
	luz_nave.spot_range = 16.0
	luz_nave.spot_angle = 32.0
	luz_nave.position = Vector3(-3.0, 7.0, -4.0)
	add_child(luz_nave)
	luz_nave.look_at(nave.position, Vector3.UP)

	# contraluzes frias e quentes (recorte dos corpos)
	var contra := OmniLight3D.new()
	contra.light_color = Color(0.35, 0.7, 1.0)
	contra.light_energy = 2.2
	contra.omni_range = 9.0
	contra.position = Vector3(-2.6, 2.6, -2.8)
	add_child(contra)
	var quente := OmniLight3D.new()
	quente.light_color = Color(1.0, 0.62, 0.35)
	quente.light_energy = 1.4
	quente.omni_range = 9.0
	quente.position = Vector3(3.0, 2.2, -2.4)
	add_child(quente)

	var sh_mesa := Shader.new()
	sh_mesa.code = Prologo.SHADER_MESA
	for id in ["homem", "mulher"]:
		var x := -LADO if id == "homem" else LADO
		var base := Node3D.new()
		base.position = Vector3(x, 0, 0)
		add_child(base)
		var mesa := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.9, 1.9)
		mesa.mesh = q
		var mm := ShaderMaterial.new()
		mm.shader = sh_mesa
		mm.set_shader_parameter("cor", Color(0.3, 0.8, 1.0))
		mesa.material_override = mm
		mesa.rotation_degrees = Vector3(-90, 0, 0)
		mesa.position.y = 0.012
		mesa.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		base.add_child(mesa)
		var giro := Node3D.new()
		base.add_child(giro)
		var corpo := _corpo(id)
		if corpo.has_meta("reserva"):
			giro.add_child(corpo)
		else:
			# os corpos esculpidos olham para -Z: meia-volta para encarar a câmera
			var vira := Node3D.new()
			vira.rotation.y = PI
			giro.add_child(vira)
			vira.add_child(corpo)
		_ajustar_altura(corpo, ALTURA)
		if corpo.has_meta("reserva"):
			# a X-1 em holograma flutua deitada sobre o pedestal
			corpo.scale *= 0.62
			corpo.position = corpo.position * 0.62 + Vector3(0, 0.7, 0)
		var luz := SpotLight3D.new()
		luz.light_color = Color(1.0, 0.96, 0.9)
		luz.light_energy = 6.0
		luz.spot_range = 7.0
		luz.spot_angle = 24.0
		luz.spot_attenuation = 0.8
		luz.shadow_enabled = true
		luz.position = Vector3(x * 0.4, 4.6, 2.4)
		add_child(luz)
		luz.look_at(Vector3(x, 1.0, 0), Vector3.UP)
		_pilotos[id] = {"no": giro, "luz": luz, "mesa": mm, "x": x}


## Corpo do piloto esculpido; se o módulo de personagens ainda não existir,
## mostra a X-1 em holograma no pedestal.
func _corpo(id: String) -> Node3D:
	var c: Variant = Modelos.do_modulo("corpo", str(Game.PILOTOS[id]["corpo"]))
	if c is Node3D:
		return c
	var n := Modelos.nave_jogador("x1")
	n.set_meta("reserva", true)
	var sh := Shader.new()
	sh.code = Prologo.SHADER_HOLO
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("cor", Color(0.3, 0.8, 1.0) if id == "homem" else Color(1.0, 0.6, 0.35))
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = m
	return n


## Escala o modelo para a altura pedida, com os pés no chão e centrado em X/Z.
func _ajustar_altura(no: Node3D, altura: float) -> void:
	var total := AABB()
	var primeiro := true
	var inv := no.global_transform.affine_inverse()
	for n in no.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var a: AABB = (inv * mi.global_transform) * mi.get_aabb()
		total = a if primeiro else total.merge(a)
		primeiro = false
	if primeiro or total.size.y <= 0.001:
		return
	var s := altura / total.size.y
	no.scale = Vector3.ONE * s
	no.position = Vector3(-(total.position.x + total.size.x * 0.5) * s, -total.position.y * s, -(total.position.z + total.size.z * 0.5) * s)


func _process(delta: float) -> void:
	_t += delta
	var alvo_x: float = _pilotos[_escolha]["x"]
	_cam_x = lerpf(_cam_x, alvo_x, 1.0 - exp(-delta * 3.0))
	var entrada := clampf(_t / 2.2, 0.0, 1.0)
	entrada = entrada * entrada * (3.0 - 2.0 * entrada)
	# na etapa do nome a câmera fecha no protagonista
	var perto := 1.0 if _etapa == "nome" else 0.0
	_camera.position = Vector3(_cam_x * lerpf(0.42, 0.95, perto) + sin(_t * 0.21) * 0.08, lerpf(1.9, 1.42, entrada) + sin(_t * 0.17) * 0.03 + perto * 0.12, lerpf(7.6, 5.1, entrada) - perto * 1.6)
	_camera.look_at(Vector3(_cam_x * lerpf(0.62, 1.0, perto) + perto * 0.55, 1.12 + perto * 0.3, 0.0), Vector3.UP)
	for id in _pilotos:
		var d: Dictionary = _pilotos[id]
		var sel: bool = id == _escolha
		var giro: Node3D = d["no"]
		# o protagonista vira levemente para a câmera; o ala olha para o colega
		var alvo_rot := (-0.12 if float(d["x"]) > 0.0 else 0.12) if sel else (0.5 if float(d["x"]) < 0.0 else -0.5)
		giro.rotation.y = lerpf(giro.rotation.y, alvo_rot + sin(_t * 0.6 + float(d["x"])) * 0.03, 1.0 - exp(-delta * 2.5))
		var luz: SpotLight3D = d["luz"]
		luz.light_energy = lerpf(luz.light_energy, 7.0 if sel else 2.0, 1.0 - exp(-delta * 4.0))
		var mesa: ShaderMaterial = d["mesa"]
		var cor: Color = mesa.get_shader_parameter("cor")
		mesa.set_shader_parameter("cor", cor.lerp(Color(0.3, 0.8, 1.0) if sel else Color(1.0, 0.55, 0.2) * 0.35, 1.0 - exp(-delta * 4.0)))
		var tag: Label3D = _tags[id]
		tag.text = "PROTAGONISTA" if sel else ("SUA ALA" if id == "mulher" else "SEU ALA")
		tag.modulate = Color(0.55, 0.9, 1.0, 1.0) if sel else Color(1.0, 0.7, 0.4, 0.8)
		tag.visible = _etapa == "genero"
	if _etapa == "nome":
		var cursor := "_" if fmod(_t, 1.0) < 0.55 and _nome.length() < MAX_NOME else " "
		_campo.text = "TENENTE  " + _nome.to_upper() + cursor


func _input(event: InputEvent) -> void:
	# teclado físico na etapa do nome: digitação direta
	if _etapa != "nome" or not _pronto or _saindo:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_BACKSPACE:
			_apagar()
		elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
			_confirmar()
		elif k.keycode == KEY_ESCAPE:
			_voltar_genero()
		elif k.unicode >= 32:
			var c := String.chr(k.unicode)
			if c == " " or c.to_upper() != c.to_lower() or c == "-" or c == "'":
				_digitar(c)
			else:
				return
		else:
			return
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _pronto or _saindo:
		return
	if _etapa == "nome":
		# joystick: B apaga (ou volta), START confirma; o resto é navegação dos botões
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("bomba"):
			if _nome.is_empty():
				_voltar_genero()
			else:
				_apagar()
		elif event.is_action_pressed("pausar"):
			_confirmar()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("mover_esquerda"):
		_escolher("homem")
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("mover_direita"):
		_escolher("mulher")
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("atirar"):
		_ir_para_nome()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("bomba") or event.is_action_pressed("pausar"):
		_saindo = true
		Game.sfx.tocar("menu", -10.0, 0.0)
		Game.ir_para_titulo()
	else:
		return
	get_viewport().set_input_as_handled()


func _escolher(id: String) -> void:
	if id == _escolha:
		return
	_escolha = id
	Game.sfx.tocar("menu", -12.0, 0.0)
	_atualizar_ficha(true)


func _ir_para_nome() -> void:
	_etapa = "nome"
	Game.sfx.tocar("confirmar", -6.0, 0.0)
	if _nome.is_empty():
		var atual := str(Game.progresso.get("nome", "")).strip_edges()
		_nome = atual
	_painel.visible = false
	_titulo.text = "QUAL É O SEU NOME, PILOTO?"
	_dica.text = "A  DIGITAR      B  APAGAR      START  PRONTO"
	_teclado.visible = true
	_teclado.modulate.a = 0.0
	create_tween().tween_property(_teclado, "modulate:a", 1.0, 0.3)
	_primeira_tecla.grab_focus()


func _voltar_genero() -> void:
	_etapa = "genero"
	Game.sfx.tocar("menu", -10.0, 0.0)
	_teclado.visible = false
	_painel.visible = true
	_titulo.text = "ESCOLHA SEU PROTAGONISTA"
	_dica.text = "◀ ▶  ESCOLHER      A  CONFIRMAR      B  VOLTAR"
	var f := get_viewport().gui_get_focus_owner()
	if f:
		f.release_focus()


func _digitar(c: String) -> void:
	if _nome.length() >= MAX_NOME:
		return
	if c == "␣":
		c = " "
	if c == " " and (_nome.is_empty() or _nome.ends_with(" ")):
		return
	_nome += c
	Game.sfx.tocar("tink", -18.0, 0.1)


func _apagar() -> void:
	if _nome.is_empty():
		return
	_nome = _nome.left(_nome.length() - 1)
	Game.sfx.tocar("menu", -16.0, 0.1)


## "MARINA DE SOUZA" -> "Marina de Souza"
func _formatar(n: String) -> String:
	var partes := n.strip_edges().to_lower().split(" ", false)
	var saida: PackedStringArray = []
	for i in partes.size():
		var p: String = partes[i]
		if i > 0 and p in ["de", "da", "do", "das", "dos", "e"]:
			saida.append(p)
		else:
			saida.append(p.left(1).to_upper() + p.substr(1))
	return " ".join(saida)


func _confirmar() -> void:
	_saindo = true
	Game.sfx.tocar("confirmar", -4.0, 0.0)
	Game.sfx.tocar("brilho", -10.0, 0.0)
	Game.novo_jogo()
	Game.progresso["piloto"] = _escolha
	Game.progresso["nome"] = _formatar(_nome)
	Game.salvar()
	_flash.color.a = 0.5
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, 0.6)
	await get_tree().create_timer(0.7).timeout
	Game.ir_para_prologo()


# -----------------------------------------------------------------------------
#  Interface
# -----------------------------------------------------------------------------
func _montar_interface() -> void:
	var camada := CanvasLayer.new()
	camada.layer = 10
	add_child(camada)
	var raiz := Control.new()
	UI.tela_cheia(raiz)
	raiz.theme = UI.tema()
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camada.add_child(raiz)
	# véu escuro embaixo para a ficha
	var veu := ColorRect.new()
	veu.anchor_left = 0.0
	veu.anchor_right = 1.0
	veu.anchor_top = 0.64
	veu.anchor_bottom = 1.0
	veu.color = Color(0.0, 0.008, 0.02, 0.62)
	veu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(veu)
	var topo := VBoxContainer.new()
	topo.anchor_left = 0.05
	topo.anchor_top = 0.06
	topo.add_theme_constant_override("separation", 4)
	raiz.add_child(topo)
	topo.add_child(UI.rotulo_mono("TROPA DE EXPLORAÇÃO GALÁCTICA  ·  ESTAÇÃO AURORA", 16, UI.COR_PRIMARIA))
	_titulo = UI.rotulo("ESCOLHA SEU PROTAGONISTA", 44, UI.COR_TEXTO, 0)
	topo.add_child(_titulo)
	var traco := ColorRect.new()
	traco.color = UI.COR_PRIMARIA
	traco.custom_minimum_size = Vector2(260, 2)
	topo.add_child(traco)

	_painel = VBoxContainer.new()
	_painel.anchor_left = 0.05
	_painel.anchor_right = 0.64
	_painel.anchor_top = 0.665
	_painel.anchor_bottom = 0.98
	_painel.add_theme_constant_override("separation", 6)
	raiz.add_child(_painel)
	_posto = UI.rotulo("", 36, UI.COR_TEXTO, 0)
	_painel.add_child(_posto)
	_linha = UI.rotulo_mono("", 16, UI.COR_DESTAQUE)
	_painel.add_child(_linha)
	_bio = Label.new()
	_bio.add_theme_font_override("font", UI.fonte_media())
	_bio.add_theme_font_size_override("font_size", 21)
	_bio.add_theme_color_override("font_color", Color(0.84, 0.89, 0.96))
	_bio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bio.custom_minimum_size = Vector2(720, 0)
	_painel.add_child(_bio)
	_ala = Label.new()
	_ala.add_theme_font_override("font", UI.fonte_media())
	_ala.add_theme_font_size_override("font_size", 18)
	_ala.add_theme_color_override("font_color", Color(1.0, 0.72, 0.45))
	_ala.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ala.custom_minimum_size = Vector2(720, 0)
	_painel.add_child(_ala)

	_montar_teclado(raiz)

	_dica = UI.rotulo_mono("◀ ▶  ESCOLHER      A  CONFIRMAR      B  VOLTAR", 16, Color(0.7, 0.76, 0.86))
	_dica.anchor_left = 0.64
	_dica.anchor_top = 0.94
	raiz.add_child(_dica)
	_flash = ColorRect.new()
	_flash.color = Color(0.7, 0.9, 1.0, 0.0)
	UI.tela_cheia(_flash)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(_flash)

	# etiquetas 3D sobre os pedestais
	for id in _pilotos:
		var tag := Label3D.new()
		tag.font = UI.fonte_mono()
		tag.font_size = 40
		tag.pixel_size = 0.0022
		tag.outline_size = 8
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.position = Vector3(float(_pilotos[id]["x"]), 0.12, 0.95)
		add_child(tag)
		_tags[id] = tag


func _montar_teclado(raiz: Control) -> void:
	_teclado = VBoxContainer.new()
	_teclado.anchor_left = 0.05
	_teclado.anchor_top = 0.56
	_teclado.add_theme_constant_override("separation", 10)
	_teclado.visible = false
	raiz.add_child(_teclado)
	_campo = UI.rotulo("", 40, UI.COR_TEXTO, 0)
	_campo.custom_minimum_size = Vector2(760, 0)
	_teclado.add_child(_campo)
	var grade := GridContainer.new()
	grade.columns = 10
	grade.add_theme_constant_override("h_separation", 6)
	grade.add_theme_constant_override("v_separation", 6)
	_teclado.add_child(grade)
	for linha in TECLAS:
		for letra in linha:
			var b := Button.new()
			b.text = letra
			b.custom_minimum_size = Vector2(62, 50)
			b.pressed.connect(_ao_tecla.bind(letra))
			grade.add_child(b)
			if _primeira_tecla == null:
				_primeira_tecla = b
	var acoes := HBoxContainer.new()
	acoes.add_theme_constant_override("separation", 10)
	_teclado.add_child(acoes)
	var espaco := Button.new()
	espaco.text = "ESPAÇO"
	espaco.custom_minimum_size = Vector2(200, 50)
	espaco.pressed.connect(_ao_tecla.bind("␣"))
	acoes.add_child(espaco)
	var apagar := Button.new()
	apagar.text = "APAGAR"
	apagar.custom_minimum_size = Vector2(160, 50)
	apagar.pressed.connect(_apagar)
	acoes.add_child(apagar)
	var pronto := Button.new()
	pronto.text = "PRONTO  ▸"
	pronto.custom_minimum_size = Vector2(240, 50)
	pronto.pressed.connect(_confirmar)
	acoes.add_child(pronto)


func _ao_tecla(letra: String) -> void:
	if _saindo:
		return
	_digitar(letra)


func _atualizar_ficha(animar: bool) -> void:
	var f: Dictionary = FICHAS[_escolha]
	_posto.text = "PROTAGONISTA — " + ("PILOTO" if _escolha == "homem" else "PILOTA")
	_linha.text = str(f["linha"])
	_bio.text = str(f["bio"])
	_ala.text = str(f["ala"])  # ficha do ala: sempre o gênero oposto ao escolhido
	if animar:
		_painel.modulate.a = 0.0
		_bio.visible_ratio = 0.0
		var tw := create_tween()
		tw.tween_property(_painel, "modulate:a", 1.0, 0.25)
		tw.parallel().tween_property(_bio, "visible_ratio", 1.0, 0.9)


const SHADER_PISO := """
shader_type spatial;
uniform vec3 cor : source_color = vec3(0.022, 0.026, 0.034);
varying vec3 pm;
void vertex() {
	pm = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float r = length(pm.xz);
	float borda = smoothstep(6.0, 15.0, r);
	vec2 g = abs(fract(pm.xz * vec2(0.5, 0.25)) - 0.5);
	float junta = 1.0 - smoothstep(0.004, 0.012, 0.5 - max(g.x, g.y));
	float faixa = smoothstep(0.02, 0.0, abs(abs(pm.x) - 3.4)) * step(pm.z, 2.0);
	ALBEDO = cor * (1.0 - junta * 0.6) * (1.0 - borda);
	METALLIC = 0.0;
	SPECULAR = 0.5 * (1.0 - borda);
	ROUGHNESS = mix(0.1, 0.5, junta);
	EMISSION = vec3(0.25, 0.7, 1.0) * faixa * 1.4 * (1.0 - borda);
}
"""

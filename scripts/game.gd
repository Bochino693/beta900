extends Node
## =============================================================================
##  Game  (autoload — registrado no project.godot)
##  - Progresso do jogador e save em JSON
##  - Controles (teclado, mouse e controle) criados por código
##  - Troca de cenas com fade
##  - Configurações de vídeo (qualidade) e áudio
## =============================================================================

signal qualidade_mudou

const TITULO := "GALÁXIA X"
const SUBTITULO := "A Odisseia dos Planetas"
const VERSAO := "0.1"
const CAMINHO_SAVE := "user://galaxia_x_save.json"
const NOMES_QUALIDADE: Array[String] = ["Baixa", "Média", "Alta", "Ultra"]

var host: Node = null
var cena_atual: Node = null
var sfx: Sfx = null
var progresso: Dictionary = {}
var config: Dictionary = {"qualidade": 2, "volume": 0.8, "tela_cheia": false, "inverter_y": false}
## Argumentos de depuração: godot --path . -- --fase=neridia --auto
var args: Dictionary = {}

var _fade_camada: CanvasLayer
var _fade: ColorRect
var _em_transicao := false
var _tempo_cena := 0.0
var _captura_feita := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ler_argumentos()
	_configurar_controles()
	progresso = _progresso_vazio()
	carregar()
	# gabinete: "--tela-cheia" força tela cheia ao abrir
	if args.has("tela-cheia"):
		config["tela_cheia"] = true
	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	_criar_fade()
	aplicar_janela()
	aplicar_volume()
	aplicar_qualidade_viewport()


func _process(delta: float) -> void:
	_tempo_cena += delta
	# Captura de tela automática (usada para testes: --captura=SEGUNDOS --saida=arquivo.png)
	if args.has("captura") and not _captura_feita and not _em_transicao and _tempo_cena >= float(args["captura"]):
		_captura_feita = true
		var img := get_viewport().get_texture().get_image()
		img.save_png(str(args.get("saida", "user://captura.png")))
		print("Captura salva.")
		get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).physical_keycode == KEY_F11:
			alternar_tela_cheia()
		elif (event as InputEventKey).physical_keycode == KEY_F12:
			var img := get_viewport().get_texture().get_image()
			var nome := "user://screenshot_%d.png" % Time.get_unix_time_from_system()
			img.save_png(nome)
			print("Screenshot: ", ProjectSettings.globalize_path(nome))


# -----------------------------------------------------------------------------
#  Cenas
# -----------------------------------------------------------------------------
func registrar_host(no: Node) -> void:
	host = no
	if args.has("fase"):
		iniciar_fase(str(args["fase"]), args.has("checkpoint"))
	elif args.has("navegacao"):
		ir_para_navegacao(str(args["navegacao"]))
	elif args.has("aventura"):
		ir_para_aventura()
	elif args.has("vitrine"):
		_trocar(func() -> Node: return Vitrine.new())
	else:
		ir_para_titulo()


func ir_para_titulo() -> void:
	_trocar(func() -> Node: return TelaTitulo.new())


func ir_para_navegacao(local: String = "") -> void:
	if local != "":
		progresso["ultimo_local"] = local
		salvar()
	_trocar(_criar_navegacao)


func _criar_navegacao() -> Node:
	var n := Navegacao.new()
	n.local_inicial = str(progresso.get("ultimo_local", "neridia"))
	return n


func ir_para_aventura() -> void:
	_trocar(func() -> Node: return ModoAventura.new())


func iniciar_fase(id: String, do_checkpoint: bool = false) -> void:
	if not GameData.FASES.has(id):
		push_error("Fase inexistente: " + id)
		return
	_trocar(func() -> Node: return GameData.criar_fase(id, do_checkpoint))


func _trocar(criador: Callable) -> void:
	if _em_transicao:
		return
	_em_transicao = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.4)
	await tw.finished
	get_tree().paused = false
	Engine.time_scale = 1.0
	if is_instance_valid(cena_atual):
		cena_atual.queue_free()
		await get_tree().process_frame
	cena_atual = criador.call()
	host.add_child(cena_atual)
	# Alguns quadros com a tela preta para compilar shaders/aquecer efeitos.
	for i in 4:
		await get_tree().process_frame
	_tempo_cena = 0.0
	var tw2 := create_tween()
	tw2.tween_property(_fade, "color:a", 0.0, 0.7)
	_em_transicao = false


func em_transicao() -> bool:
	return _em_transicao


func _criar_fade() -> void:
	_fade_camada = CanvasLayer.new()
	_fade_camada.layer = 120
	add_child(_fade_camada)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_camada.add_child(_fade)


# -----------------------------------------------------------------------------
#  Progresso / save
# -----------------------------------------------------------------------------
func _progresso_vazio() -> Dictionary:
	return {"concluidos": [], "recordes": {}, "ultimo_local": "neridia"}


func tem_save() -> bool:
	return (progresso["concluidos"] as Array).size() > 0


func novo_jogo() -> void:
	progresso = _progresso_vazio()
	salvar()


func concluido(id: String) -> bool:
	return (progresso["concluidos"] as Array).has(id)


func desbloqueado(id: String) -> bool:
	var req := GameData.requisito(id)
	return req == "" or concluido(req)


func recorde(id: String) -> int:
	return int((progresso["recordes"] as Dictionary).get(id, 0))


func registrar_conclusao(id: String, pontos: int) -> bool:
	var novo_recorde := pontos > recorde(id)
	if not concluido(id):
		(progresso["concluidos"] as Array).append(id)
	if novo_recorde:
		(progresso["recordes"] as Dictionary)[id] = pontos
	salvar()
	return novo_recorde


## Recorde sem marcar como concluído (Modo Aventura).
func registrar_recorde(id: String, pontos: int) -> bool:
	if pontos <= recorde(id):
		return false
	(progresso["recordes"] as Dictionary)[id] = pontos
	salvar()
	return true


func salvar() -> void:
	var f := FileAccess.open(CAMINHO_SAVE, FileAccess.WRITE)
	if f == null:
		push_warning("Não foi possível salvar o progresso.")
		return
	f.store_string(JSON.stringify({"progresso": progresso, "config": config}, "\t"))


func carregar() -> void:
	if not FileAccess.file_exists(CAMINHO_SAVE):
		return
	var dados: Variant = JSON.parse_string(FileAccess.get_file_as_string(CAMINHO_SAVE))
	if not dados is Dictionary:
		return
	var d := dados as Dictionary
	if d.get("progresso") is Dictionary:
		var p := d["progresso"] as Dictionary
		for chave in p:
			progresso[chave] = p[chave]
	if d.get("config") is Dictionary:
		var c := d["config"] as Dictionary
		for chave in c:
			config[chave] = c[chave]


# -----------------------------------------------------------------------------
#  Vídeo / áudio
# -----------------------------------------------------------------------------
func qualidade() -> int:
	return clampi(int(config["qualidade"]), 0, 3)


func nome_qualidade() -> String:
	return NOMES_QUALIDADE[qualidade()]


func ciclar_qualidade() -> void:
	config["qualidade"] = (qualidade() + 1) % 4
	aplicar_qualidade_viewport()
	salvar()
	qualidade_mudou.emit()


## Multiplicador de densidade para decoração e partículas.
func densidade() -> float:
	return [0.45, 0.7, 1.0, 1.35][qualidade()]


func sombras_ativas() -> bool:
	return qualidade() >= 1


func aplicar_qualidade_viewport() -> void:
	var vp := get_viewport()
	var q := qualidade()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q == 0 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.77 if q == 0 else 1.0
	vp.use_debanding = q >= 2
	RenderingServer.directional_shadow_atlas_set_size(2048 if q <= 1 else 4096, true)


func renderizador_vulkan() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


## Liga/desliga os efeitos caros do Environment de acordo com a qualidade.
## As fases marcam o que querem com metadados ("quer_volumetrica", "quer_ssr").
func ajustar_ambiente(env: Environment) -> void:
	var q := qualidade()
	env.glow_enabled = true
	env.ssao_enabled = q >= 1
	env.ssil_enabled = q >= 3
	env.ssr_enabled = q >= 2 and bool(env.get_meta("quer_ssr", false))
	env.volumetric_fog_enabled = q >= 1 and bool(env.get_meta("quer_volumetrica", false))


func alternar_tela_cheia() -> void:
	config["tela_cheia"] = not bool(config["tela_cheia"])
	aplicar_janela()
	salvar()


func aplicar_janela() -> void:
	if args.has("captura"):
		return
	if bool(config["tela_cheia"]):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func aplicar_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(float(config["volume"]), 0.0001, 1.0)))


func ciclar_volume() -> void:
	var v := float(config["volume"]) + 0.2
	if v > 1.01:
		v = 0.0
	config["volume"] = snappedf(v, 0.1)
	aplicar_volume()
	salvar()


# -----------------------------------------------------------------------------
#  Controles
# -----------------------------------------------------------------------------
func _configurar_controles() -> void:
	_acao("mover_esquerda", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_acao("mover_direita", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_acao("mover_cima", [KEY_W, KEY_UP], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_LEFT_Y, -1.0]])
	_acao("mover_baixo", [KEY_S, KEY_DOWN], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_LEFT_Y, 1.0]])
	_acao("atirar", [KEY_SPACE, KEY_J], [JOY_BUTTON_A], [], [MOUSE_BUTTON_LEFT])
	_acao("bomba", [KEY_B, KEY_K], [JOY_BUTTON_B], [], [MOUSE_BUTTON_RIGHT])
	_acao("girar_esquerda", [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER])
	_acao("girar_direita", [KEY_E], [JOY_BUTTON_RIGHT_SHOULDER])
	_acao("turbo", [KEY_SHIFT], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_acao("freio", [KEY_CTRL, KEY_C], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_acao("interagir", [KEY_F, KEY_ENTER], [JOY_BUTTON_Y])
	_acao("proximo_alvo", [KEY_TAB], [JOY_BUTTON_X])
	_acao("piloto_auto", [KEY_R], [JOY_BUTTON_RIGHT_STICK])
	_acao("pausar", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START])
	_acao("camera", [KEY_V], [JOY_BUTTON_BACK])
	# menus: garante analógico + d-pad + A/B do controle (gabinete só com joystick)
	_acao("ui_left", [], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_acao("ui_right", [], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_acao("ui_up", [], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_LEFT_Y, -1.0]])
	_acao("ui_down", [], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_LEFT_Y, 1.0]])
	_acao("ui_accept", [], [JOY_BUTTON_A])
	_acao("ui_cancel", [], [JOY_BUTTON_B])


func _acao(nome: String, teclas: Array, botoes: Array = [], eixos: Array = [], mouse: Array = []) -> void:
	if not InputMap.has_action(nome):
		InputMap.add_action(nome, 0.3)
	elif nome.begins_with("ui_"):
		InputMap.action_set_deadzone(nome, 0.5)
	for k in teclas:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(nome, e)
	for b in botoes:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		InputMap.action_add_event(nome, e)
	for par in eixos:
		var e := InputEventJoypadMotion.new()
		e.axis = par[0]
		e.axis_value = par[1]
		InputMap.action_add_event(nome, e)
	for m in mouse:
		var e := InputEventMouseButton.new()
		e.button_index = m
		InputMap.action_add_event(nome, e)


func _ler_argumentos() -> void:
	for a in OS.get_cmdline_user_args():
		var s := str(a).trim_prefix("--")
		var partes := s.split("=", true, 1)
		args[partes[0]] = partes[1] if partes.size() > 1 else "1"

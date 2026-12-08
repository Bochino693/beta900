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
var config: Dictionary = {"qualidade": 2, "volume": 0.8, "tela_cheia": true, "inverter_y": false, "res_dinamica": true}
## Argumentos de depuração: godot --path . -- --fase=neridia --auto
var args: Dictionary = {}
## Modo Arcade ativo (a próxima fase criada roda como partida de caça ao alvo).
var modo_arcade := false
## Corrida do Modo Arcade em andamento (mapa + fases com vidas). Enquanto ela
## estiver ativa, concluido()/desbloqueado() respondem pela corrida, não pela história.
var arcade_ativo := false
var arcade: Dictionary = {}
## Fichas inseridas (modo crédito). Ficam na memória, como num fliperama.
var creditos := 0
var _camada_creditos: CanvasLayer
var _lbl_creditos: Label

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
	_criar_creditos()
	aplicar_janela()
	aplicar_volume()
	aplicar_qualidade_viewport()


var _perf_t := 0
var _perf_n := 0
var _perf_soma := 0.0
var _perf_pior: Array = []


func _process(delta: float) -> void:
	_tempo_cena += delta
	_resolucao_dinamica(delta)
	if args.has("perf"):
		_medir_quadro()
	# Captura de tela automática (usada para testes: --captura=SEGUNDOS --saida=arquivo.png)
	if args.has("captura") and not _captura_feita and not _em_transicao and _tempo_cena >= float(args["captura"]):
		_captura_feita = true
		var img := get_viewport().get_texture().get_image()
		img.save_png(str(args.get("saida", "user://captura.png")))
		print("Captura salva.")
		get_tree().quit()


## --perf: registra quadros lentos (tempo de CPU entre quadros) e o resumo ao sair.
func _medir_quadro() -> void:
	var agora := Time.get_ticks_usec()
	if _perf_t > 0 and not _em_transicao:
		var ms := (agora - _perf_t) / 1000.0
		_perf_n += 1
		_perf_soma += ms
		if ms > float(args.get("perf_lim", "12")):
			_perf_pior.append([ms, _tempo_cena, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
			print("PERF %.1f ms  t=%.1f  nos=%d" % [ms, _tempo_cena, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	_perf_t = agora


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if args.has("perf") and _perf_n > 0:
			print("PERF RESUMO: %d quadros, média %.2f ms, %d lentos" % [_perf_n, _perf_soma / _perf_n, _perf_pior.size()])


func _input(event: InputEvent) -> void:
	if modo_credito() and event.is_action_pressed("ficha") and not event.is_echo():
		inserir_ficha()
		get_viewport().set_input_as_handled()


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
	# testes: --modo_credito força o modo fichas nesta execução (não grava)
	if args.has("modo_credito"):
		config["modo_credito"] = true
	if args.has("creditos"):
		creditos = int(args["creditos"])
	_atualizar_creditos()
	if args.has("arcade"):
		if str(args["arcade"]) in ["", "true", "1"]:
			novo_arcade()
			ir_para_mapa_arcade("neridia")
		else:
			iniciar_arcade(str(args["arcade"]))
	elif args.has("fase"):
		iniciar_fase(str(args["fase"]), args.has("checkpoint"))
	elif args.has("navegacao"):
		ir_para_navegacao(str(args["navegacao"]))
	elif args.has("aventura"):
		ir_para_aventura()
	elif args.has("vitrine"):
		_trocar(func() -> Node: return Vitrine.new())
	elif args.has("titulo"):
		ir_para_titulo()
	elif args.has("prologo"):
		ir_para_prologo()
	elif args.has("cinematica"):
		if args.has("piloto"):
			progresso["piloto"] = str(args["piloto"])
		ir_para_cinematica(str(args["cinematica"]))
	elif args.has("selecao"):
		ir_para_selecao()
	else:
		# Abertura do estúdio: carrega e compila tudo enquanto se apresenta.
		cena_atual = Abertura.new()
		host.add_child(cena_atual)
		_fade.color.a = 0.0


func ir_para_titulo() -> void:
	arcade_ativo = false
	_trocar(func() -> Node: return TelaTitulo.new())


func ir_para_prologo() -> void:
	ir_para_cinematica("prologo")


## Cinemáticas do Modo História: "prologo" (Capítulo I) e "ataque" (Capítulo II).
func ir_para_cinematica(roteiro: String) -> void:
	_trocar(func() -> Node:
		var p := Prologo.new()
		p.roteiro = roteiro
		return p)


## Tela de escolha do piloto (Novo jogo).
func ir_para_selecao() -> void:
	arcade_ativo = false
	_trocar(func() -> Node: return SelecaoPiloto.new())


func ir_para_navegacao(local: String = "") -> void:
	arcade_ativo = false
	if local != "":
		progresso["ultimo_local"] = local
		salvar()
	# A virada da história: depois de Ferrum, a Estação Aurora é atacada.
	if concluido("ferrum") and not bool(progresso.get("ataque_visto", false)):
		progresso["ataque_visto"] = true
		salvar()
		ir_para_cinematica("ataque")
		return
	_trocar(_criar_navegacao)


func _criar_navegacao() -> Node:
	var n := Navegacao.new()
	n.local_inicial = str(progresso.get("ultimo_local", "neridia"))
	return n


func ir_para_aventura() -> void:
	arcade_ativo = false
	_trocar(func() -> Node: return ModoAventura.new())


func iniciar_fase(id: String, do_checkpoint: bool = false) -> void:
	if not GameData.FASES.has(id):
		push_error("Fase inexistente: " + id)
		return
	_trocar(func() -> Node:
		modo_arcade = false
		return GameData.criar_fase(id, do_checkpoint))


# -----------------------------------------------------------------------------
#  Modo Arcade: corrida com vidas pelo mapa da galáxia
#  O jogador escolhe no mapa as fases disponíveis (planetas e portais); cada
#  fase é uma partida rápida de caça ao alvo com META de pontos. Bateu a meta:
#  fase concluída. Não bateu, ou a nave foi destruída: perde uma vida. Sem
#  vidas: GAME OVER — em jogo livre a corrida recomeça do começo; no modo
#  crédito volta ao título e espera uma nova ficha.
# -----------------------------------------------------------------------------
func modo_credito() -> bool:
	return bool(config.get("modo_credito", false))


func vidas_iniciais() -> int:
	return clampi(int(config.get("vidas_arcade", 3)), 1, 9)


## Há crédito para começar um jogo? (em jogo livre, sempre)
func tem_credito() -> bool:
	return not modo_credito() or creditos > 0


## Gasta uma ficha (modo crédito). Devolve false se não houver.
func gastar_credito() -> bool:
	if not modo_credito():
		return true
	if creditos <= 0:
		sfx.tocar("alerta", -8.0, 0.0)
		return false
	creditos -= 1
	_atualizar_creditos()
	return true


func inserir_ficha() -> void:
	creditos = mini(creditos + 1, 99)
	sfx.tocar("brilho", -2.0, 0.0)
	_atualizar_creditos()
	if _lbl_creditos:
		_lbl_creditos.scale = Vector2.ONE * 1.3
		var tw := _lbl_creditos.create_tween()
		tw.tween_property(_lbl_creditos, "scale", Vector2.ONE, 0.25)


func novo_arcade() -> void:
	arcade = {"vidas": vidas_iniciais(), "pontos": 0, "concluidas": [], "local": "neridia",
		"proxima_vida": 100000, "arena_pts": {}}
	arcade_ativo = true


## Começa uma corrida nova do Modo Arcade (gasta uma ficha no modo crédito).
func ir_para_arcade() -> void:
	if not gastar_credito():
		return
	novo_arcade()
	ir_para_mapa_arcade("neridia")


## Volta ao mapa da galáxia durante a corrida do arcade.
func ir_para_mapa_arcade(local: String = "") -> void:
	if not arcade_ativo:
		novo_arcade()
	if local != "":
		arcade["local"] = local
	_trocar(func() -> Node:
		modo_arcade = false
		var n := Navegacao.new()
		n.local_inicial = str(arcade["local"])
		return n)


## Partida rápida de caça ao alvo no cenário da fase "id".
func iniciar_arcade(id: String) -> void:
	if not GameData.FASES.has(id):
		push_error("Arena inexistente: " + id)
		return
	if not arcade_ativo:
		novo_arcade()
	_trocar(func() -> Node:
		modo_arcade = true
		return GameData.criar_fase(id, false))


## Pontos que a próxima fase pede (sobe a cada fase concluída).
func meta_arcade() -> int:
	if not arcade_ativo:
		return 15000
	return 10000 + 2500 * (arcade["concluidas"] as Array).size()


## Fases do arcade que existem (planetas + rotas com script jogável).
func arenas_arcade() -> Array:
	var lista: Array = []
	for id in Arcade.ARENAS_PLANETAS + Arcade.ARENAS_ESPACO:
		if Arcade.arena_disponivel(id):
			lista.append(id)
	return lista


## Fim de uma fase do arcade. Devolve "continua", "game_over" ou "completo"
## e quantas vidas extras foram ganhas.
func fim_rodada_arcade(id: String, pontos: int, passou: bool) -> Dictionary:
	if not arcade_ativo:
		novo_arcade()
	arcade["pontos"] = int(arcade["pontos"]) + pontos
	var pts: Dictionary = arcade["arena_pts"]
	pts[id] = maxi(int(pts.get(id, 0)), pontos)
	var extras := 0
	while int(arcade["pontos"]) >= int(arcade["proxima_vida"]):
		arcade["proxima_vida"] = int(arcade["proxima_vida"]) + 150000
		if int(arcade["vidas"]) < 9:
			arcade["vidas"] = int(arcade["vidas"]) + 1
			extras += 1
	var concl: Array = arcade["concluidas"]
	if passou and not concl.has(id):
		concl.append(id)
	if not passou:
		arcade["vidas"] = int(arcade["vidas"]) - 1
	registrar_recorde("arcade_total", int(arcade["pontos"]))
	var estado := "continua"
	if int(arcade["vidas"]) <= 0:
		estado = "game_over"
	else:
		var todas := true
		for a in arenas_arcade():
			if not concl.has(a):
				todas = false
				break
		if todas:
			estado = "completo"
	return {"estado": estado, "extras": extras}


## Fim da corrida (game over ou arcade completo): no modo crédito volta ao
## título e espera a ficha; em jogo livre recomeça do começo.
func encerrar_arcade() -> void:
	arcade_ativo = false
	if modo_credito():
		ir_para_titulo()
	else:
		novo_arcade()
		ir_para_mapa_arcade("neridia")


func _criar_creditos() -> void:
	_camada_creditos = CanvasLayer.new()
	_camada_creditos.layer = 121
	add_child(_camada_creditos)
	_lbl_creditos = UI.rotulo_mono("", 18, UI.COR_DESTAQUE)
	_lbl_creditos.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_lbl_creditos.position = Vector2(-300, -40)
	_lbl_creditos.custom_minimum_size = Vector2(270, 0)
	_lbl_creditos.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_creditos.pivot_offset = Vector2(270, 12)
	_camada_creditos.add_child(_lbl_creditos)
	_atualizar_creditos()


func _atualizar_creditos() -> void:
	if _lbl_creditos == null:
		return
	_lbl_creditos.visible = modo_credito()
	_lbl_creditos.text = "CRÉDITOS  %d" % creditos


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
	return {"concluidos": [], "recordes": {}, "ultimo_local": "neridia", "piloto": "homem", "nome": "", "ataque_visto": false}


# -----------------------------------------------------------------------------
#  Protagonista da Tropa de Exploração Galáctica (TEG)
#  O jogador escolhe homem ou mulher e digita o próprio nome. O outro vira o
#  ala (personagem secundário): o jogo tem duas versões da mesma história.
# -----------------------------------------------------------------------------
const PILOTOS := {
	"homem": {"corpo": "piloto_homem", "busto": "piloto_homem", "ala_nome": "Caio Moreno"},
	"mulher": {"corpo": "piloto_mulher", "busto": "piloto_mulher", "ala_nome": "Ayla Moreno"},
}
const NOME_PADRAO := "Duarte"


func piloto() -> String:
	var p := str(progresso.get("piloto", "homem"))
	return p if PILOTOS.has(p) else "homem"


## Gênero do ala (o personagem secundário): sempre o oposto do protagonista.
func ala() -> String:
	return "mulher" if piloto() == "homem" else "homem"


func nome_piloto() -> String:
	var n := str(progresso.get("nome", "")).strip_edges()
	return n if n != "" else NOME_PADRAO


func nome_ala() -> String:
	return str(PILOTOS[ala()]["ala_nome"])


## Texto da história:
##   {NOME} -> nome digitado pelo jogador      {ALA} -> nome do ala
##   {masc|fem} -> forma do gênero do protagonista
##   [masc|fem] -> forma do gênero do ala
func txt(s: String) -> String:
	s = s.replace("{NOME}", nome_piloto()).replace("{ALA}", nome_ala())
	s = _genero(s, "\\{([^{}|]*)\\|([^{}|]*)\\}", piloto() == "mulher")
	return _genero(s, "\\[([^\\[\\]|]*)\\|([^\\[\\]|]*)\\]", ala() == "mulher")


func _genero(s: String, padrao: String, fem: bool) -> String:
	var re := RegEx.new()
	re.compile(padrao)
	var saida := ""
	var ini := 0
	for m in re.search_all(s):
		saida += s.substr(ini, m.get_start() - ini) + (m.get_string(2) if fem else m.get_string(1))
		ini = m.get_end()
	return saida + s.substr(ini)


func tem_save() -> bool:
	return (progresso["concluidos"] as Array).size() > 0


func novo_jogo() -> void:
	progresso = _progresso_vazio()
	salvar()


func concluido(id: String) -> bool:
	if arcade_ativo:
		return (arcade.get("concluidas", []) as Array).has(id)
	return (progresso["concluidos"] as Array).has(id)


func desbloqueado(id: String) -> bool:
	if arcade_ativo:
		return true  # no arcade todas as fases que existem ficam abertas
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
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q <= 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_debanding = true
	vp.mesh_lod_threshold = [3.0, 2.0, 1.2, 0.8][q]
	vp.positional_shadow_atlas_size = [1024, 2048, 4096, 4096][q]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 2048, 4096][q], true)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	_aplicar_escala()


# -----------------------------------------------------------------------------
#  Resolução dinâmica: mede o tempo de GPU e ajusta a escala 3D (com FSR) para
#  segurar 60 quadros por segundo sem tremer; a interface continua nítida.
# -----------------------------------------------------------------------------
var _escala_din := 1.0
var _gpu_soma := 0.0
var _gpu_n := 0
var _gpu_janela := 0.0


func _aplicar_escala() -> void:
	var vp := get_viewport()
	var base: float = [0.75, 0.88, 1.0, 1.0][qualidade()]
	var e := clampf(base * _escala_din, 0.5, 1.0)
	vp.scaling_3d_scale = e
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if e < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.fsr_sharpness = 0.35


func _resolucao_dinamica(delta: float) -> void:
	if not bool(config.get("res_dinamica", true)) or args.has("captura") or not renderizador_vulkan():
		return
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	if gpu <= 0.0:
		return
	_gpu_soma += gpu
	_gpu_n += 1
	_gpu_janela += delta
	if _gpu_janela < 0.5 or _em_transicao:
		return
	var media := _gpu_soma / _gpu_n
	_gpu_soma = 0.0
	_gpu_n = 0
	_gpu_janela = 0.0
	var antes := _escala_din
	if media > 15.0:
		_escala_din = maxf(0.6, _escala_din - (0.1 if media > 22.0 else 0.05))
	elif media < 10.5 and _escala_din < 1.0:
		_escala_din = minf(1.0, _escala_din + 0.04)
	if absf(antes - _escala_din) > 0.001:
		_aplicar_escala()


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
	# ficha do fliperama (modo crédito): tecla 5 / Insert, ou botão extra do gabinete
	_acao("ficha", [KEY_5, KEY_INSERT], [JOY_BUTTON_MISC1, JOY_BUTTON_GUIDE])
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

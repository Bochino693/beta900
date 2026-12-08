class_name TelaTitulo
extends Node3D
## =============================================================================
##  Tela de título do GALÁXIA X. Fundo 3D (planeta, estrela, nave passando)
##  e menu 100% navegável por controle/joystick (gabinete), teclado ou mouse.
## =============================================================================

var _camera: Camera3D
var _planeta: Planeta
var _nave: Node3D
var _chamas: Array = []
var _t := 0.0
var _ui: Control
var _menu: VBoxContainer
var _painel_info: PanelContainer
var _titulo: Label
var _brilho_titulo: Label
var _rodape: Label
var _botoes: Array[Button] = []
var _pronto := false


func _ready() -> void:
	_montar_cena()
	_montar_interface()
	_menu_principal()
	Game.sfx.tocar_ambiente("espaco")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(0.3).timeout
	_pronto = true


# -----------------------------------------------------------------------------
#  Cena 3D de fundo
# -----------------------------------------------------------------------------
func _montar_cena() -> void:
	var mundo := WorldEnvironment.new()
	var env := Environment.new()
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_espaco", {
		"cor_nebula_a": Color(0.45, 0.12, 0.6), "cor_nebula_b": Color(0.05, 0.35, 0.75),
		"intensidade_nebula": 1.3, "semente": Vector3(2.0, 5.0, 1.0), "mostrar_sol": 0.0,
	})
	env.background_mode = Environment.BG_SKY
	env.sky = ceu
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.25, 0.4)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 1.0
	env.glow_bloom = 0.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	mundo.environment = env
	add_child(mundo)
	Game.ajustar_ambiente(env)
	var sol := DirectionalLight3D.new()
	sol.light_color = Color(1.0, 0.92, 0.8)
	sol.light_energy = 2.0
	sol.rotation_degrees = Vector3(-15, 60, 0)
	add_child(sol)
	_camera = Camera3D.new()
	_camera.fov = 55.0
	_camera.far = 20000.0
	_camera.position = Vector3(0, 0, 30)
	add_child(_camera)
	_camera.make_current()
	# planeta do mar dominando o lado direito da tela
	_planeta = Planeta.new()
	_planeta.id = "neridia"
	_planeta.raio = 600.0
	_planeta.segmentos = 160
	_planeta.velocidade_rotacao = 0.012
	_planeta.position = Vector3(820, -260, -1500)
	add_child(_planeta)
	_planeta.definir_sol(sol.global_transform.basis.z)
	# estrela distante
	var estrela := MeshInstance3D.new()
	estrela.mesh = Modelos.esfera(32)
	estrela.material_override = Shaders.material("estrela", {"energia": 5.0})
	estrela.scale = Vector3.ONE * 60.0
	estrela.position = sol.global_transform.basis.z * 6000.0
	add_child(estrela)
	var corona := MeshInstance3D.new()
	corona.mesh = Modelos.quad()
	corona.material_override = Shaders.material("corona", {"energia": 2.5})
	corona.scale = Vector3.ONE * 900.0
	corona.position = estrela.position
	add_child(corona)
	# nave passando em primeiro plano
	_nave = Modelos.nave_jogador()
	_chamas = _nave.get_meta("chamas", [])
	add_child(_nave)


func _process(delta: float) -> void:
	_t += delta
	var k := fmod(_t, 14.0) / 14.0
	_nave.position = Vector3(lerpf(-34.0, 46.0, k), -5.0 + sin(_t * 0.8) * 1.2, lerpf(-6.0, -40.0, k))
	_nave.rotation = Vector3(0.08, deg_to_rad(-62.0), sin(_t * 0.9) * 0.25 + 0.2)
	for c in _chamas:
		var mi := c as MeshInstance3D
		var f := 1.0 + randf() * 0.35
		mi.scale = Vector3(0.42, 1.8 * f, 0.42)
		mi.position.z = 2.76 + 0.9 * f
	_camera.rotation = Vector3(sin(_t * 0.07) * 0.02, sin(_t * 0.05) * 0.03, 0)
	if _brilho_titulo:
		_brilho_titulo.modulate.a = 0.35 + 0.25 * sin(_t * 2.2)


# -----------------------------------------------------------------------------
#  Interface
# -----------------------------------------------------------------------------
func _montar_interface() -> void:
	var camada := CanvasLayer.new()
	camada.layer = 10
	add_child(camada)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.theme = UI.tema()
	camada.add_child(_ui)
	# degradê escuro à esquerda para destacar o menu
	var sombra := ColorRect.new()
	sombra.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	sombra.offset_right = 760.0
	sombra.color = Color(0.0, 0.01, 0.04, 0.55)
	sombra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(sombra)
	var coluna := VBoxContainer.new()
	coluna.position = Vector2(90, 70)
	coluna.add_theme_constant_override("separation", 6)
	_ui.add_child(coluna)
	var bloco := Control.new()
	bloco.custom_minimum_size = Vector2(640, 130)
	coluna.add_child(bloco)
	_brilho_titulo = UI.rotulo(Game.TITULO, 108, Color(0.4, 0.9, 1.0), 26)
	_brilho_titulo.label_settings.outline_color = Color(0.2, 0.6, 1.0, 0.6)
	bloco.add_child(_brilho_titulo)
	_titulo = UI.rotulo(Game.TITULO, 108, Color(0.95, 0.98, 1.0), 10)
	bloco.add_child(_titulo)
	coluna.add_child(UI.rotulo(Game.SUBTITULO.to_upper(), 26, UI.COR_DESTAQUE, 5))
	var esp := Control.new()
	esp.custom_minimum_size = Vector2(0, 40)
	coluna.add_child(esp)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 10)
	coluna.add_child(_menu)
	_painel_info = PanelContainer.new()
	_painel_info.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_painel_info.position = Vector2(-640, -260)
	_painel_info.custom_minimum_size = Vector2(560, 0)
	_painel_info.visible = false
	_ui.add_child(_painel_info)
	_rodape = UI.rotulo("", 18, UI.COR_APAGADA, 4)
	_rodape.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_rodape.position = Vector2(90, -50)
	_ui.add_child(_rodape)
	_atualizar_rodape()


func _atualizar_rodape() -> void:
	var rend := "Vulkan (Forward+)" if Game.renderizador_vulkan() else "OpenGL (Compatibilidade)"
	_rodape.text = "v%s   •   %s   •   F11 tela cheia   •   Controle: A confirma, B volta" % [Game.VERSAO, rend]


func _limpar_menu() -> void:
	for b in _botoes:
		b.queue_free()
	_botoes.clear()
	for c in _menu.get_children():
		c.queue_free()
	_painel_info.visible = false


func _botao(texto: String, acao: Callable, desc: String = "") -> Button:
	var b := Button.new()
	b.text = texto
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(520, 58)
	b.pressed.connect(_ao_pressionar.bind(acao))
	b.focus_entered.connect(_ao_focar.bind(desc))
	b.mouse_entered.connect(b.grab_focus)
	_menu.add_child(b)
	_botoes.append(b)
	if _botoes.size() == 1:
		b.call_deferred("grab_focus")
	return b


func _ao_pressionar(acao: Callable) -> void:
	if not _pronto or Game.em_transicao():
		return
	Game.sfx.tocar("confirmar", -6.0, 0.0)
	if acao.is_valid():
		acao.call()


func _ao_focar(desc: String) -> void:
	if _pronto:
		Game.sfx.tocar("menu", -14.0, 0.0)
	if desc == "":
		_painel_info.visible = false
		return
	for c in _painel_info.get_children():
		c.queue_free()
	var m := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + lado, 18)
	var l := UI.rotulo(desc, 21, UI.COR_TEXTO, 3)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(520, 0)
	m.add_child(l)
	_painel_info.add_child(m)
	_painel_info.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if not _pronto:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pausar"):
		if not _menu.has_meta("principal"):
			Game.sfx.tocar("menu", -10.0, 0.0)
			_menu_principal()
			get_viewport().set_input_as_handled()


# -----------------------------------------------------------------------------
#  Menus
# -----------------------------------------------------------------------------
func _menu_principal() -> void:
	_limpar_menu()
	_menu.set_meta("principal", true)
	var desc_hist := "MODO HISTÓRIA\n\nA Legião Ferrum, um exército de robôs mineradores, invadiu o Sistema Ártemis. Pilote a X-1 pelo mapa da galáxia, pouse nos planetas e libere cada mundo: o oceano infinito de Nerídia, as selvas de Verdânia e muito mais. Entre um planeta e outro, enfrente as rotas espaciais — cinturões de asteroides, nebulosas e buracos negros."
	if Game.tem_save():
		var feitos := (Game.progresso["concluidos"] as Array).size()
		_botao("MODO HISTÓRIA — Continuar", Game.ir_para_navegacao.bind(""), desc_hist + "\n\nProgresso: %d fases concluídas.\nPróximo objetivo: %s" % [feitos, GameData.nome_de(GameData.proximo_objetivo())])
		_botao("Novo jogo", _confirmar_novo_jogo, "Apaga o progresso do Modo História e começa do zero em Nerídia.")
	else:
		_botao("MODO HISTÓRIA", _iniciar_historia, desc_hist)
	var rec := Game.recorde("aventura")
	var desc_av := "MODO AVENTURA\n\nSó você dentro da cabine da X-1, no espaço infinito. Voe livremente em primeira pessoa, sobreviva a ondas de caças robóticos, campos de asteroides e buracos negros, colete energia e bata o seu recorde."
	if rec > 0:
		desc_av += "\n\nRecorde: %d pontos" % rec
	_botao("MODO AVENTURA", Game.ir_para_aventura, desc_av)
	_botao("Opções", _menu_opcoes, "Qualidade gráfica, tela cheia e volume.")
	_botao("Controles", _menu_controles, "Veja os comandos do controle, do gabinete e do teclado.")
	_botao("Sair", get_tree().quit, "")


func _iniciar_historia() -> void:
	Game.novo_jogo()
	Game.ir_para_navegacao("neridia")


func _confirmar_novo_jogo() -> void:
	_limpar_menu()
	_menu.remove_meta("principal")
	_menu.add_child(UI.rotulo("Apagar todo o progresso?", 28, UI.COR_PERIGO, 5))
	_botao("Não, voltar", _menu_principal)
	_botao("Sim, começar um novo jogo", _iniciar_historia)


func _menu_opcoes() -> void:
	_limpar_menu()
	_menu.remove_meta("principal")
	var q := _botao("Qualidade gráfica: " + Game.nome_qualidade(), Callable(), "Baixa: para placas simples (FSR, sem sombras)\nMédia: sombras, SSAO e névoa volumétrica\nAlta: reflexos SSR, MSAA 4x (padrão)\nUltra: iluminação indireta SSIL e mais detalhes")
	q.pressed.connect(_ciclar_qualidade.bind(q))
	var t := _botao("Tela cheia: " + _sim_nao(bool(Game.config["tela_cheia"])), Callable(), "Também pode usar F11 a qualquer momento.")
	t.pressed.connect(_ciclar_tela.bind(t))
	var v := _botao("Volume: %d%%" % int(float(Game.config["volume"]) * 100.0), Callable(), "")
	v.pressed.connect(_ciclar_volume.bind(v))
	var inv := _botao("Inverter eixo Y (navegação): " + _sim_nao(bool(Game.config["inverter_y"])), Callable(), "Inverte cima/baixo no voo livre (mapa da galáxia e Modo Aventura), como em simuladores de voo.")
	inv.pressed.connect(_ciclar_inverter.bind(inv))
	_botao("Voltar", _menu_principal)


func _sim_nao(v: bool) -> String:
	return "Sim" if v else "Não"


func _ciclar_qualidade(b: Button) -> void:
	Game.ciclar_qualidade()
	b.text = "Qualidade gráfica: " + Game.nome_qualidade()


func _ciclar_tela(b: Button) -> void:
	Game.alternar_tela_cheia()
	b.text = "Tela cheia: " + _sim_nao(bool(Game.config["tela_cheia"]))


func _ciclar_volume(b: Button) -> void:
	Game.ciclar_volume()
	b.text = "Volume: %d%%" % int(float(Game.config["volume"]) * 100.0)


func _ciclar_inverter(b: Button) -> void:
	Game.config["inverter_y"] = not bool(Game.config["inverter_y"])
	Game.salvar()
	b.text = "Inverter eixo Y (navegação): " + _sim_nao(bool(Game.config["inverter_y"]))


func _menu_controles() -> void:
	_limpar_menu()
	_menu.remove_meta("principal")
	var texto := """CONTROLE / GABINETE            TECLADO
Analógico / D-pad .. mover        WASD / setas
A ......................... atirar          Espaço / J
B ......................... bomba          B / K
LB / RB ................. giro (rebate tiros)   Q / E
RT ....................... turbo          Shift
LT ....................... freio          Ctrl / C
Y ......................... pousar / entrar   F / Enter
X ......................... próximo alvo   Tab
Analógico dir. (clique) .. piloto automático   R
Back / Select .......... câmera cabine   V
Start .................... pausa          Esc / P"""
	var l := UI.rotulo(texto, 20, UI.COR_TEXTO, 3)
	_menu.add_child(l)
	_botao("Voltar", _menu_principal)

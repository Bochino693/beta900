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
var _letras: Array = []
var _mats_letras: Array = []
var _t_letreiro := 0.0
var _luz_letreiro: OmniLight3D
var _rodape: Label
var _botoes: Array[Button] = []
var _pronto := false
var _lbl_ficha: Label


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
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
	_montar_letreiro()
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
	Inventario.pintar(_nave)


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
	_animar_letreiro(delta)
	if _lbl_ficha:
		_lbl_ficha.visible = Game.modo_credito()
		if Game.creditos <= 0:
			_lbl_ficha.text = "INSIRA FICHA"
			_lbl_ficha.modulate.a = 1.0 if fmod(_t, 1.0) < 0.6 else 0.0
		else:
			_lbl_ficha.text = "CRÉDITOS %d  —  ESCOLHA O MODO E APERTE A" % Game.creditos
			_lbl_ficha.modulate.a = 0.75 + 0.25 * sin(_t * 4.0)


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
	sombra.offset_top = 250.0
	sombra.color = Color(0.0, 0.01, 0.04, 0.5)
	sombra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(sombra)
	var coluna := VBoxContainer.new()
	coluna.position = Vector2(90, 70)
	coluna.add_theme_constant_override("separation", 6)
	_ui.add_child(coluna)
	# o título é 3D (letras de metal montadas na frente da câmera): aqui só o espaço
	var bloco := Control.new()
	bloco.custom_minimum_size = Vector2(640, 130)
	coluna.add_child(bloco)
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
	# modo crédito (fliperama): "INSIRA FICHA" piscando
	_lbl_ficha = UI.rotulo("", 34, UI.COR_DESTAQUE, 6)
	_lbl_ficha.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_lbl_ficha.position = Vector2(-500, -140)
	_lbl_ficha.custom_minimum_size = Vector2(1000, 0)
	_lbl_ficha.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui.add_child(_lbl_ficha)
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
	var desc_hist := "MODO HISTÓRIA\n\nEscolha seu protagonista — homem ou mulher — e diga seu nome: você é piloto da Tropa de Exploração Galáctica, e o outro será o seu ala. Da Estação Aurora, a TEG resolve as crises dos mundos de Ártemis: tiranos que tomaram planetas, povos aprisionados, máquinas fora de controle. Pilote a X-1 pelo mapa, pouse nos planetas e liberte cada mundo — até descobrir quem está por trás de tudo."
	if Game.tem_save():
		var ids := Game.lista_slots()
		var r := Game.resumo_slot(str(ids[0]))
		_botao("CONTINUAR — %s" % _curto(str(r["nome"]).to_upper(), 16), _com_credito.bind(Game.continuar_ultimo), _texto_slot(r, "ÚLTIMO JOGO"))
		_botao("Jogos salvos (%d)" % ids.size(), _menu_jogos_salvos, "JOGOS SALVOS\n\nVeja os últimos jogos do Modo História — o nome de cada piloto, a fase onde parou e o progresso — e continue qualquer um deles.")
		_botao("Hangar — %s" % _curto(str(r["nome"]).to_upper(), 16), _abrir_hangar.bind(str(ids[0])), "HANGAR DA TEG\n\nEscolha a nave (a X-2 Harpia chega pela história), pinte-a, troque a cor do propulsor e fabrique armas, escudos, motores, cascos e módulos com os estelares ✦ e os fragmentos recolhidos nas fases da campanha. A pintura que você escolhe aqui também voa no Arcade. O Modo Aventura tem o próprio hangar, com tudo liberado.\n\nJogo: %s" % str(r["nome"]))
		_botao("MODO HISTÓRIA — Novo jogo", _iniciar_historia, desc_hist + "\n\nUm jogo novo não apaga os outros: ele aparece na lista de jogos salvos.")
	else:
		_botao("MODO HISTÓRIA", _iniciar_historia, desc_hist)
	var desc_arc := "MODO ARCADE — CAÇA AO ALVO\n\nVoe pelo mapa da galáxia e escolha as fases: planetas e portais de rota. Cada fase é uma partida rápida de 90 segundos — acerte alvos em velocidade crescente e bata a META de pontos. Vidas: %d. Perdeu todas, a corrida recomeça do começo." % Game.vidas_iniciais()
	var abertas := Game.arenas_arcade().size()
	var total := Game.arenas_arcade_total()
	desc_arc += "\n\nFASES LIBERADAS: %d de %d. O mapa do Arcade é o mapa da sua história: cada planeta e rota que você abre no Modo História vira uma fase do Arcade." % [abertas, total]
	desc_arc += "\n\n" + _texto_placar()
	_botao("MODO ARCADE" if abertas >= total else "MODO ARCADE  (%d/%d fases)" % [abertas, total], Game.ir_para_arcade, desc_arc)
	var desc_av := "MODO AVENTURA — SIMULADOR DA TEG\n\nTudo liberado desde o começo: todos os planetas, as rotas e a Galáxia X, e todas as peças, pinturas e propulsores do hangar. Pouse em qualquer planeta ou entre em qualquer portal para uma incursão livre — sem missão e sem chefe, só explorar o cenário, a vida de cada mundo e os inimigos que patrulham. Pela pausa: hangar, voo livre no espaço profundo ou volta à órbita."
	desc_av += "\n\nO simulador não mexe nos seus jogos do Modo História."
	_botao("MODO AVENTURA", _com_credito.bind(Game.ir_para_aventura), desc_av)
	_botao("Opções", _menu_opcoes, "Qualidade gráfica, tela cheia e volume.")
	_botao("Controles", _menu_controles, "Veja os comandos do controle, do gabinete e do teclado.")
	_botao("Sair", get_tree().quit, "")
	_ajustar_lista()


## Abre o hangar do jogo salvo escolhido (o inventário é de cada jogo salvo).
func _abrir_hangar(slot: String) -> void:
	Game.carregar_slot(slot)
	Game.ir_para_hangar("titulo")


func _iniciar_historia() -> void:
	# o progresso só é apagado quando o piloto é confirmado
	_com_credito(Game.ir_para_selecao)


## Modo crédito: cada jogo começa com uma ficha. Em jogo livre, segue direto.
func _com_credito(acao: Callable) -> void:
	if not Game.gastar_credito():
		if _lbl_ficha:
			_lbl_ficha.scale = Vector2.ONE * 1.2
			_lbl_ficha.pivot_offset = Vector2(500, 20)
			_lbl_ficha.create_tween().tween_property(_lbl_ficha, "scale", Vector2.ONE, 0.3)
		return
	acao.call()


# -----------------------------------------------------------------------------
#  Jogos salvos (Modo História) e placar (Modo Arcade)
# -----------------------------------------------------------------------------
static func _curto(t: String, n: int) -> String:
	return t if t.length() <= n else t.left(n - 1) + "…"


func _texto_slot(r: Dictionary, cabecalho: String) -> String:
	var t := "%s\n\nTENENTE %s\n" % [cabecalho, str(r["nome"]).to_upper()]
	t += "Ala de voo: %s\n\n" % r["ala"]
	var ultima := str(r["ultima"])
	if ultima != "" and not bool(r["ultima_concluida"]):
		t += "Parou na fase: %s\n" % GameData.nome_de(ultima)
	elif ultima != "":
		t += "Última fase: %s (concluída)\n" % GameData.nome_de(ultima)
	if str(r["proximo"]) != "":
		t += "Próximo objetivo: %s\n" % GameData.nome_de(str(r["proximo"]))
	t += "Fases concluídas: %d de %d\n" % [int(r["concluidas"]), int(r["total"])]
	if int(r["pontos"]) > 0:
		t += "Pontos somados: %s\n" % Navegacao._milhar(int(r["pontos"]))
	if str(r["data"]) != "":
		t += "\nJogado em %s" % str(r["data"])
	return t


func _menu_jogos_salvos() -> void:
	_limpar_menu()
	_menu.remove_meta("principal")
	var ids := Game.lista_slots()
	for id in ids:
		var r := Game.resumo_slot(str(id))
		var texto := "%s  •  %s  •  %d/%d" % [_curto(str(r["nome"]).to_upper(), 14), _curto(str(r["onde"]), 18), int(r["concluidas"]), int(r["total"])]
		_botao(texto, _com_credito.bind(_continuar_slot.bind(str(id))), _texto_slot(r, "JOGO SALVO"))
	if not ids.is_empty():
		_botao("Apagar um jogo salvo…", _menu_apagar, "Escolha um jogo salvo para apagar.")
	_botao("Voltar", _menu_principal)
	_ajustar_lista()


func _continuar_slot(id: String) -> void:
	Game.carregar_slot(id)
	Game.ir_para_navegacao("")


func _menu_apagar() -> void:
	_limpar_menu()
	_menu.remove_meta("principal")
	_menu.add_child(UI.rotulo("Qual jogo apagar?", 28, UI.COR_PERIGO, 5))
	for id in Game.lista_slots():
		var r := Game.resumo_slot(str(id))
		_botao("%s  •  %s  •  %s" % [_curto(str(r["nome"]).to_upper(), 14), _curto(str(r["onde"]), 18), str(r["data"]).left(10)], _confirmar_apagar.bind(str(id)), _texto_slot(r, "APAGAR ESTE JOGO?"))
	_botao("Voltar", _menu_jogos_salvos)
	_ajustar_lista()


func _confirmar_apagar(id: String) -> void:
	var r := Game.resumo_slot(id)
	_limpar_menu()
	_menu.remove_meta("principal")
	_menu.add_child(UI.rotulo("Apagar o jogo de %s?" % str(r["nome"]).to_upper(), 28, UI.COR_PERIGO, 5))
	_botao("Não, voltar", _menu_apagar)
	_botao("Sim, apagar", func() -> void:
		Game.apagar_slot(id)
		if Game.tem_save():
			_menu_jogos_salvos()
		else:
			_menu_principal())


## Listas longas: botões mais baixos para caber na tela.
## Listas longas ficam mais compactas para nunca invadir o rodapé.
func _ajustar_lista() -> void:
	var longa := _botoes.size() > 7
	_menu.add_theme_constant_override("separation", 6 if longa else 10)
	if longa:
		for b in _botoes:
			b.custom_minimum_size.y = 48.0
			b.add_theme_font_size_override("font_size", 24)


func _texto_placar() -> String:
	var placar := Game.placar_arcade()
	if placar.is_empty():
		return "PLACAR: ainda vazio — seja o primeiro!"
	var t := "PLACAR — MELHORES PONTUAÇÕES\n"
	for i in mini(placar.size(), Game.TAM_PLACAR):
		var e: Dictionary = placar[i]
		t += "%2dº   %s\n" % [i + 1, Navegacao._milhar(int(e["pontos"]))]
	return t.strip_edges()


func _menu_opcoes() -> void:
	_limpar_menu()
	_menu.remove_meta("principal")
	var q := _botao("Qualidade gráfica: " + Game.nome_qualidade(), Callable(), ("Placa de vídeo: %s\n\n" % RenderingServer.get_video_adapter_name()) + "Automática: o jogo escolhe pela sua placa e se ajusta sozinho (padrão)\nBaixa: para placas simples (FSR, sem sombras)\nMédia: sombras e SSAO\nAlta: névoa volumétrica, reflexos SSR e MSAA 2x\nUltra: iluminação indireta SSIL e MSAA 4x\n\nOs modelos têm a mesma forma em todas: muda só o acabamento. Se pesar, o jogo reduz a resolução 3D e corta efeitos caros. F3 mostra os quadros por segundo.")
	q.pressed.connect(_ciclar_qualidade.bind(q))
	var t := _botao("Tela cheia: " + _sim_nao(bool(Game.config["tela_cheia"])), Callable(), "Também pode usar F11 a qualquer momento.")
	t.pressed.connect(_ciclar_tela.bind(t))
	var v := _botao("Volume: %d%%" % int(float(Game.config["volume"]) * 100.0), Callable(), "")
	v.pressed.connect(_ciclar_volume.bind(v))
	var vm := _botao("Música: %d%%" % _pct_volume("volume_musica"), Callable(), "Volume da trilha sonora.")
	vm.pressed.connect(_ciclar_volume_de.bind(vm, "volume_musica", "Música"))
	var ve := _botao("Efeitos: %d%%" % _pct_volume("volume_efeitos"), Callable(), "Volume dos efeitos e dos sons de ambiente.")
	ve.pressed.connect(_ciclar_volume_de.bind(ve, "volume_efeitos", "Efeitos"))
	var vv := _botao("Vozes: %d%%" % roundi(float(Game.config.get("volume_voz", 1.0)) * 100.0), Callable(), "Volume das falas dos personagens nas transmissões e cinemáticas.")
	vv.pressed.connect(_ciclar_volume_voz.bind(vv))
	var inv := _botao("Inverter eixo Y (navegação): " + _sim_nao(bool(Game.config["inverter_y"])), Callable(), "Inverte cima/baixo no voo livre (mapa da galáxia e Modo Aventura), como em simuladores de voo.")
	inv.pressed.connect(_ciclar_inverter.bind(inv))
	var cr := _botao("Modo de jogo: " + ("FICHAS (crédito)" if Game.modo_credito() else "LIVRE"), Callable(), "LIVRE: jogue à vontade.\nFICHAS (fliperama): cada jogo pede um crédito. Insira fichas com a tecla 5 / Insert ou o botão de ficha do gabinete. No Modo Arcade, sem vidas volta ao título e espera a próxima ficha.")
	cr.pressed.connect(_ciclar_credito.bind(cr))
	var vd := _botao("Vidas no Modo Arcade: %d" % Game.vidas_iniciais(), Callable(), "Quantas vidas cada corrida do Modo Arcade começa (1 a 5).")
	vd.pressed.connect(_ciclar_vidas.bind(vd))
	_botao("Voltar", _menu_principal)


func _ciclar_credito(b: Button) -> void:
	Game.config["modo_credito"] = not Game.modo_credito()
	Game.salvar()
	Game._atualizar_creditos()
	b.text = "Modo de jogo: " + ("FICHAS (crédito)" if Game.modo_credito() else "LIVRE")


func _ciclar_vidas(b: Button) -> void:
	Game.config["vidas_arcade"] = Game.vidas_iniciais() % 5 + 1
	Game.salvar()
	b.text = "Vidas no Modo Arcade: %d" % Game.vidas_iniciais()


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


## Volumes da trilha e dos efeitos (0 a 100%, de 10 em 10), salvos em Game.config.
func _ciclar_volume_de(b: Button, chave: String, rotulo: String) -> void:
	var v := float(Game.config.get(chave, Musica.VOLUME_PADRAO[chave])) + 0.1
	Game.config[chave] = 0.0 if v > 1.01 else snappedf(v, 0.1)
	Game.aplicar_volume()
	Game.salvar()
	b.text = "%s: %d%%" % [rotulo, _pct_volume(chave)]


func _pct_volume(chave: String) -> int:
	return roundi(float(Game.config.get(chave, Musica.VOLUME_PADRAO[chave])) * 100.0)


## Volume das vozes (barramento "Voz"), como os outros: 0 a 100%, de 10 em 10.
func _ciclar_volume_voz(b: Button) -> void:
	var v := float(Game.config.get("volume_voz", 1.0)) + 0.1
	Game.config["volume_voz"] = 0.0 if v > 1.01 else snappedf(v, 0.1)
	if Game.voz != null:
		Game.voz.aplicar_volume()
	Game.salvar()
	b.text = "Vozes: %d%%" % roundi(float(Game.config["volume_voz"]) * 100.0)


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


# -----------------------------------------------------------------------------
#  Título 3D: letras de metal que voam e se encaixam, com varredura de luz
# -----------------------------------------------------------------------------
func _montar_letreiro() -> void:
	var raiz := Node3D.new()
	# preso à câmera: fica sempre no canto superior esquerdo da tela
	raiz.position = Vector3(-6.35, 4.7, -14.0)
	_camera.add_child(raiz)
	var fonte := load(UI.FONTE_TITULO) as FontFile
	var sh := Shader.new()
	sh.code = Abertura.SHADER_LETRA
	var texto := Game.TITULO
	var tam := 120
	var px := 0.0098
	var larguras: Array = []
	var total := 0.0
	var extra := 0.1
	for ch in texto:
		var w := fonte.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x * px
		larguras.append(w)
		total += w + extra
	var x := -total * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var i := 0
	for k in texto.length():
		var ch := texto[k]
		var w: float = larguras[k]
		if ch != " ":
			var tm := TextMesh.new()
			tm.text = ch
			tm.font = fonte
			tm.font_size = tam
			tm.pixel_size = px
			tm.depth = 0.32
			tm.curve_step = 0.6
			var mi := MeshInstance3D.new()
			mi.mesh = tm
			var m := ShaderMaterial.new()
			m.shader = sh
			m.set_shader_parameter("cor_borda_a", Color(0.2, 0.75, 1.0))
			m.set_shader_parameter("cor_borda_b", Color(0.55, 0.35, 1.0))
			m.set_shader_parameter("revelar", 0.0)
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			raiz.add_child(mi)
			var fim := Vector3(x + w * 0.5, 0, 0)
			var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(0.2, 1.0)).normalized()
			_letras.append({"no": mi, "fim": fim, "ini": fim + dir * rng.randf_range(6.0, 11.0),
				"giro": Vector3(rng.randf_range(-5, 5), rng.randf_range(-6, 6), rng.randf_range(-4, 4)), "t0": 0.15 + i * 0.09})
			_mats_letras.append(m)
			mi.visible = false
			i += 1
		x += w + extra
	_luz_letreiro = OmniLight3D.new()
	_luz_letreiro.light_color = Color(0.7, 0.9, 1.0)
	_luz_letreiro.light_energy = 0.0
	_luz_letreiro.omni_range = 6.0
	_luz_letreiro.position = Vector3(-8, 0.5, 2.0)
	raiz.add_child(_luz_letreiro)


func _animar_letreiro(delta: float) -> void:
	_t_letreiro += delta
	var t := _t_letreiro
	var completo := 0.0
	for d in _letras:
		var mi: MeshInstance3D = d["no"]
		var k := clampf((t - float(d["t0"])) / 0.75, 0.0, 1.0)
		mi.visible = t >= float(d["t0"])
		var e := 1.0 - pow(1.0 - k, 4.0)
		mi.position = (d["ini"] as Vector3).lerp(d["fim"], e)
		mi.rotation = (d["giro"] as Vector3) * (1.0 - e)
		if k >= 1.0 and not d.has("ok"):
			d["ok"] = true
			Game.sfx.tocar("impacto_metal", -24.0, 0.15)
		completo = float(d["t0"]) + 0.75
	var rev := clampf((t - completo) / 0.6, 0.0, 1.0)
	# varredura de luz a cada 7 s
	var ciclo := fmod(maxf(t - completo - 0.3, 0.0), 7.0)
	var varr := lerpf(-10.0, 10.0, clampf(ciclo / 1.4, 0.0, 1.0))
	for m in _mats_letras:
		(m as ShaderMaterial).set_shader_parameter("revelar", 0.2 + rev * 0.8)
		(m as ShaderMaterial).set_shader_parameter("varredura", varr + _camera.global_position.x - 6.35)
	_luz_letreiro.position.x = varr
	_luz_letreiro.light_energy = 3.0 * sin(clampf(ciclo / 1.4, 0.0, 1.0) * PI) * rev
	if rev > 0.0 and not has_meta("brilhou"):
		set_meta("brilhou", true)
		Game.sfx.tocar("brilho", -14.0, 0.0)

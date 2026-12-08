class_name MenuOverlay
extends CanvasLayer
## =============================================================================
##  Painel de menu genérico (pausa, fim de fase, derrota...). Funciona com
##  o jogo pausado e aceita mouse, teclado e controle.
## =============================================================================

var _caixa: VBoxContainer
var _botoes: Array[Button] = []
var _pronto_para_som := false
## Chamado quando o jogador aperta "voltar" (Esc / Start / B do controle).
var ao_cancelar: Callable = Callable()


func _init(titulo: String = "", subtitulo: String = "", cor_titulo: Color = UI.COR_PRIMARIA) -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.theme = UI.tema()
	add_child(raiz)
	var fundo := ColorRect.new()
	fundo.color = Color(0.0, 0.01, 0.04, 0.68)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.add_child(fundo)
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.add_child(centro)
	var painel := PanelContainer.new()
	centro.add_child(painel)
	var margem := MarginContainer.new()
	for lado in ["left", "right"]:
		margem.add_theme_constant_override("margin_" + lado, 44)
	for lado in ["top", "bottom"]:
		margem.add_theme_constant_override("margin_" + lado, 30)
	painel.add_child(margem)
	_caixa = VBoxContainer.new()
	_caixa.add_theme_constant_override("separation", 12)
	margem.add_child(_caixa)
	if titulo != "":
		var t := UI.rotulo(titulo, 46, cor_titulo, 8)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_caixa.add_child(t)
	if subtitulo != "":
		var s := UI.rotulo(subtitulo, 22, UI.COR_APAGADA, 4)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_caixa.add_child(s)
	espaco(10)


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().process_frame
	_pronto_para_som = true


func linha(texto: String, tamanho: int = 24, cor: Color = UI.COR_TEXTO) -> Label:
	var l := UI.rotulo(texto, tamanho, cor, 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caixa.add_child(l)
	return l


func espaco(altura: float = 12.0) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, altura)
	_caixa.add_child(c)


func botao(texto: String, acao: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(420, 54)
	b.pressed.connect(_ao_pressionar.bind(acao))
	b.focus_entered.connect(_ao_focar)
	b.mouse_entered.connect(b.grab_focus)
	_caixa.add_child(b)
	_botoes.append(b)
	if _botoes.size() == 1:
		b.call_deferred("grab_focus")
	return b


func _ao_pressionar(acao: Callable) -> void:
	Game.sfx.tocar("confirmar", -6.0, 0.0)
	if acao.is_valid():
		acao.call()


func _ao_focar() -> void:
	if _pronto_para_som:
		Game.sfx.tocar("menu", -14.0, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not _pronto_para_som or not ao_cancelar.is_valid():
		return
	if event.is_action_pressed("pausar") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		Game.sfx.tocar("menu", -10.0, 0.0)
		ao_cancelar.call()


func fechar() -> void:
	queue_free()

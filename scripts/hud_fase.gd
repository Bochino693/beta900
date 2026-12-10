class_name HudFase
extends CanvasLayer
## =============================================================================
##  Interface das fases: escudo, turbo, bombas, laser, pontos, progresso,
##  barra do chefe, avisos, alerta gravitacional e vinhetas de dano.
## =============================================================================

var fase: FaseBase

var _escudo: ProgressBar
var _rot_escudo: Label
var _turbo: ProgressBar
var _info: Label
var _estab: Label
var _pontos: Label
var _abates: Label
var _nome_fase: Label
var _progresso: ProgressBar
var _caixa_chefe: VBoxContainer
var _barra_chefe: ProgressBar
var _nome_chefe: Label
var _titulo: Label
var _subtitulo: Label
var _aviso: Label
var _curto: Label
var _gravidade: Label
var _dicas: Label
var _vinheta_dano: ColorRect
var _vinheta_grav: ColorRect
var _mat_dano: ShaderMaterial
var _mat_grav: ShaderMaterial
var _dano := 0.0
var _t := 0.0
var _pontos_exibidos := 0.0
var _painel_msg: PanelContainer
var _lbl_msg: Label
var _msg_t := 0.0
var _msg_dur := 0.0
var _msg_ini := 0      # caracteres do título (aparece de uma vez)
var _msg_voz := false  # a transmissão atual tem voz (o texto segue a fala)
var _retrato: Retrato
var _estelares: Label = null
var _icone_est: Control
var _aviso_saque: Label
var _est_exibidos := -1
var _est_pulso := 0.0
var _tw_saque: Tween
var _info_chave := -1
var _nome_arma := "LASER"


func _ready() -> void:
	layer = 10
	var raiz := Control.new()
	UI.tela_cheia(raiz)
	raiz.theme = UI.tema()
	add_child(raiz)
	# vinhetas
	_mat_dano = Shaders.material("vinheta", {"cor": Color(1.0, 0.08, 0.05), "intensidade": 0.0})
	_vinheta_dano = ColorRect.new()
	UI.tela_cheia(_vinheta_dano)
	_vinheta_dano.material = _mat_dano
	raiz.add_child(_vinheta_dano)
	_mat_grav = Shaders.material("vinheta", {"cor": Color(0.55, 0.2, 1.0), "intensidade": 0.0})
	_vinheta_grav = ColorRect.new()
	UI.tela_cheia(_vinheta_grav)
	_vinheta_grav.material = _mat_grav
	raiz.add_child(_vinheta_grav)
	# canto superior esquerdo
	var esq := VBoxContainer.new()
	esq.position = Vector2(28, 22)
	esq.add_theme_constant_override("separation", 4)
	raiz.add_child(esq)
	_rot_escudo = UI.rotulo("ESCUDO", 16, UI.COR_PRIMARIA, 3)
	esq.add_child(_rot_escudo)
	_escudo = UI.barra(UI.COR_PRIMARIA, 300, 18)
	esq.add_child(_escudo)
	esq.add_child(UI.rotulo("TURBO", 14, UI.COR_DESTAQUE, 3))
	_turbo = UI.barra(UI.COR_DESTAQUE, 220, 8)
	esq.add_child(_turbo)
	_info = UI.rotulo_mono("", 16, UI.COR_TEXTO)
	esq.add_child(_info)
	_estab = UI.rotulo("", 18, Color(0.8, 0.6, 1.0), 4)
	esq.add_child(_estab)
	# canto superior direito
	var dir := VBoxContainer.new()
	dir.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	dir.position = Vector2(-330, 20)
	dir.custom_minimum_size = Vector2(300, 0)
	raiz.add_child(dir)
	_pontos = UI.rotulo_mono("0", 38, Color.WHITE)
	_pontos.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dir.add_child(_pontos)
	_abates = UI.rotulo_mono("", 15, UI.COR_APAGADA)
	_abates.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dir.add_child(_abates)
	# topo central: progresso / chefe
	var topo := VBoxContainer.new()
	topo.set_anchors_preset(Control.PRESET_CENTER_TOP)
	topo.position = Vector2(-260, 18)
	topo.custom_minimum_size = Vector2(520, 0)
	topo.alignment = BoxContainer.ALIGNMENT_BEGIN
	raiz.add_child(topo)
	_nome_fase = UI.rotulo("", 16, UI.COR_APAGADA, 3)
	_nome_fase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	topo.add_child(_nome_fase)
	_progresso = UI.barra(Color(0.4, 0.8, 1.0, 0.8), 520, 6)
	topo.add_child(_progresso)
	_caixa_chefe = VBoxContainer.new()
	_caixa_chefe.visible = false
	topo.add_child(_caixa_chefe)
	_nome_chefe = UI.rotulo("", 22, UI.COR_PERIGO, 5)
	_nome_chefe.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caixa_chefe.add_child(_nome_chefe)
	_barra_chefe = UI.barra(UI.COR_PERIGO, 520, 16)
	_caixa_chefe.add_child(_barra_chefe)
	# centro: títulos e avisos
	var centro := VBoxContainer.new()
	centro.set_anchors_preset(Control.PRESET_CENTER)
	centro.position = Vector2(-500, -190)
	centro.custom_minimum_size = Vector2(1000, 0)
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(centro)
	_titulo = UI.rotulo("", 64, Color.WHITE, 10)
	_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_titulo.modulate.a = 0.0
	centro.add_child(_titulo)
	_subtitulo = UI.rotulo("", 26, UI.COR_PRIMARIA, 5)
	_subtitulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitulo.modulate.a = 0.0
	centro.add_child(_subtitulo)
	_aviso = UI.rotulo("", 34, UI.COR_DESTAQUE, 7)
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.modulate.a = 0.0
	centro.add_child(_aviso)
	_curto = UI.rotulo("", 22, UI.COR_SUCESSO, 5)
	_curto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_curto.modulate.a = 0.0
	centro.add_child(_curto)
	_gravidade = UI.rotulo("!! ANOMALIA GRAVITACIONAL !!", 30, Color(0.85, 0.6, 1.0), 7)
	_gravidade.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_gravidade.position = Vector2(-300, -170)
	_gravidade.custom_minimum_size = Vector2(600, 0)
	_gravidade.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gravidade.visible = false
	raiz.add_child(_gravidade)
	_dicas = UI.rotulo("Mover: WASD / analógico   Atirar: Espaço / A   Bomba: B   Giro: Q / E (LB / RB)   Turbo: Shift (RT)   Freio: Ctrl (LT)   Pausa: Esc / Start", 16, UI.COR_APAGADA, 3)
	_dicas.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_dicas.position = Vector2(-700, -40)
	_dicas.custom_minimum_size = Vector2(1400, 0)
	_dicas.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	raiz.add_child(_dicas)
	_nome_fase.text = "%s — %s" % [str(fase.dados["nome"]).to_upper(), str(fase.dados["subtitulo"])]
	# transmissão (história / missão)
	_painel_msg = PanelContainer.new()
	_painel_msg.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_painel_msg.position = Vector2(28, -330)
	_painel_msg.custom_minimum_size = Vector2(600, 0)
	_painel_msg.visible = false
	_painel_msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(_painel_msg)
	var m := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + lado, 14)
	_painel_msg.add_child(m)
	# retrato ao vivo de quem fala (busto esculpido) ao lado do texto
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 14)
	linha.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(linha)
	_retrato = Retrato.new()
	_retrato.visible = false
	linha.add_child(_retrato)
	_lbl_msg = UI.rotulo("", 18, UI.COR_TEXTO, 3)
	_lbl_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_msg.custom_minimum_size = Vector2(570, 0)
	linha.add_child(_lbl_msg)
	_preaquecer_letras(raiz)


## Desenha uma vez, quase invisível, o alfabeto nos tamanhos grandes do HUD:
## assim o título do chefe não engasga rasterizando as letras na hora.
func _preaquecer_letras(pai: Control) -> void:
	var letras := "ABCDEFGHIJKLMNOPQRSTUVWXYZÁÀÂÃÉÊÍÓÔÕÚÇ0123456789 ,.:;!?—-+%×"
	letras += letras.to_lower()
	var caixa := VBoxContainer.new()
	caixa.modulate.a = 0.004
	caixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caixa.position = Vector2(8, 8)
	pai.add_child(caixa)
	for par in [[64, 10], [34, 7], [26, 5], [22, 5]]:
		var l := UI.rotulo(letras, int(par[0]), Color.WHITE, int(par[1]))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caixa.add_child(l)
	get_tree().create_timer(0.6).timeout.connect(caixa.queue_free)


func atualizar(delta: float) -> void:
	_t += delta
	var j := fase.jogador
	if _estelares == null:
		_montar_saque()
	_atualizar_saque(delta)
	_escudo.value = j.escudo
	var cor_escudo := UI.COR_PRIMARIA if j.escudo > j.escudo_max * 0.35 else UI.COR_PERIGO.lerp(Color.WHITE, 0.5 + 0.5 * sin(_t * 12.0))
	UI.cor_barra(_escudo, cor_escudo)
	_turbo.value = j.energia
	# texto só muda quando bombas/nível mudam (sem formatar string a cada quadro)
	var chave := j.bombas * 10 + j.nivel_laser
	if chave != _info_chave:
		_info_chave = chave
		_info.text = "BOMBAS %d     %s NV %d" % [j.bombas, _nome_arma, j.nivel_laser]
	_pontos_exibidos = move_toward(_pontos_exibidos, float(fase.pontos), maxf(200.0, absf(fase.pontos - _pontos_exibidos) * 6.0) * delta)
	_pontos.text = "%08d" % int(_pontos_exibidos)
	if fase.arcade != null:
		_abates.text = "ALVOS %d / %d" % [fase.arcade.acertos, fase.arcade.alvos_criados]
	elif fase.capsulas_criadas > 0 or fase.dados.has("povo"):
		_abates.text = "ABATES %d   •   RESGATADOS %d" % [fase.abates, fase.resgatados]
	else:
		_abates.text = "ABATES %d" % fase.abates
	if _painel_msg.visible:
		_msg_t += delta
		var falando := _msg_voz and Game.voz != null and Game.voz.falando_agora(self)
		if falando:
			# o texto aparece no ritmo da fala (do áudio ou do ritmo estimado)
			_lbl_msg.visible_characters = _msg_ini + Game.voz.caracteres_visiveis(_lbl_msg.text.length() - _msg_ini)
		else:
			_lbl_msg.visible_characters = maxi(_lbl_msg.visible_characters, _msg_ini + int(_msg_t * 55.0)) if not _msg_voz else -1
		# a caixa não fecha antes de a fala acabar
		if _msg_t > _msg_dur and not falando:
			_painel_msg.visible = false
	_progresso.value = clampf(fase.distancia / fase.comprimento, 0.0, 1.0) * 100.0
	if fase.chefe != null and is_instance_valid(fase.chefe):
		_barra_chefe.value = fase.chefe.hp_atual() / maxf(fase.chefe.hp_max, 1.0) * 100.0
	_dicas.modulate.a = clampf(1.0 - (fase._tempo - 14.0) / 2.0, 0.0, 1.0)
	_dano = maxf(0.0, _dano - delta * 1.8)
	var baixo := 0.25 + 0.15 * sin(_t * 6.0) if j.escudo <= 30.0 and j.vivo else 0.0
	_mat_dano.set_shader_parameter("intensidade", maxf(_dano, baixo))


## ---- Saque (estelares ✦ e fragmentos) ----
func _montar_saque() -> void:
	var j := fase.jogador
	_escudo.max_value = j.escudo_max
	_turbo.max_value = j.energia_max
	_nome_arma = Inventario.nome_arma(j.arma)
	var coluna := _abates.get_parent()
	var linha := HBoxContainer.new()
	linha.alignment = BoxContainer.ALIGNMENT_END
	linha.add_theme_constant_override("separation", 6)
	linha.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coluna.add_child(linha)
	_estelares = UI.rotulo_mono("", 20, Color(1.0, 0.84, 0.45))
	_estelares.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	linha.add_child(_estelares)
	_icone_est = Inventario.Icone.new("estelar", 20.0)
	linha.add_child(_icone_est)
	_aviso_saque = UI.rotulo("", 18, UI.COR_TEXTO, 3)
	_aviso_saque.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_aviso_saque.modulate.a = 0.0
	coluna.add_child(_aviso_saque)
	linha.visible = fase.get("arcade") == null


func _atualizar_saque(delta: float) -> void:
	var n := Inventario.estelares()
	if n != _est_exibidos:
		if _est_exibidos >= 0 and n > _est_exibidos:
			_est_pulso = 1.0
		_est_exibidos = n
		_estelares.text = Inventario.formatar(n)
	if _est_pulso > 0.0:
		_est_pulso = maxf(0.0, _est_pulso - delta * 3.0)
		var k := _est_pulso
		_estelares.modulate = Color(1.0 + k * 0.6, 1.0 + k * 0.5, 1.0 + k * 0.2)
		_icone_est.scale = Vector2.ONE * (1.0 + k * 0.25)
		_icone_est.pivot_offset = _icone_est.size * 0.5


func aviso_saque(msg: String, cor: Color) -> void:
	if _aviso_saque == null:
		_montar_saque()
	_aviso_saque.text = msg
	_aviso_saque.label_settings.font_color = cor
	_aviso_saque.modulate.a = 1.0
	if _tw_saque and _tw_saque.is_valid():
		_tw_saque.kill()
	_tw_saque = _aviso_saque.create_tween()
	_tw_saque.tween_interval(1.6)
	_tw_saque.tween_property(_aviso_saque, "modulate:a", 0.0, 0.6)


## Modo Arcade: sem bombas nem barra de progresso (o relógio é do Arcade).
func configurar_arcade() -> void:
	_info.visible = false
	_nome_fase.visible = false
	_progresso.visible = false
	_dicas.text = "Mover: WASD / analógico   Atirar: Espaço / A   Giro: Q / E (LB / RB)   Turbo: Shift (RT) — mais velocidade, mais pontos   Freio: Ctrl (LT)   Pausa: Esc / Start"


func mostrar_titulo(titulo: String, sub: String, duracao: float = 3.0) -> void:
	_titulo.text = titulo
	_subtitulo.text = sub
	# nomes longos ("CAPITAL — FORTALEZA DO ARQUITETO") diminuem a letra para
	# caber na faixa central em vez de vazar pela borda da tela
	for l: Label in [_titulo, _subtitulo]:
		if not l.has_meta("tam_base"):
			l.set_meta("tam_base", l.label_settings.font_size)
		l.label_settings.font_size = _tamanho_que_cabe(l, int(l.get_meta("tam_base")), 960.0)
	for l in [_titulo, _subtitulo]:
		var tw := (l as Label).create_tween()
		tw.tween_property(l, "modulate:a", 1.0, 0.5)
		tw.tween_interval(duracao)
		tw.tween_property(l, "modulate:a", 0.0, 0.8)


## Maior tamanho de letra (até "tam") com que o texto do rótulo cabe em "largura".
func _tamanho_que_cabe(l: Label, tam: int, largura: float) -> int:
	var ls := l.label_settings
	if ls == null or ls.font == null or l.text.is_empty():
		return tam
	var w := ls.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x + ls.outline_size * 2.0
	if w <= largura:
		return tam
	return maxi(int(floor(tam * largura / w)), 18)


func aviso(msg: String, cor: Color = UI.COR_DESTAQUE, duracao: float = 2.5) -> void:
	_aviso.text = msg
	_aviso.label_settings.font_color = cor
	var tw := _aviso.create_tween()
	_aviso.modulate.a = 0.0
	tw.tween_property(_aviso, "modulate:a", 1.0, 0.25)
	tw.tween_interval(duracao)
	tw.tween_property(_aviso, "modulate:a", 0.0, 0.6)


func aviso_curto(msg: String, cor: Color = UI.COR_SUCESSO) -> void:
	_curto.text = msg
	_curto.label_settings.font_color = cor
	_curto.modulate.a = 1.0
	var tw := _curto.create_tween()
	tw.tween_interval(1.0)
	tw.tween_property(_curto, "modulate:a", 0.0, 0.6)


## Mensagem de rádio no canto (história, missão, falas).
## Com voz (Game.voz), o texto aparece no ritmo da fala e a caixa só fecha
## depois que a fala acaba; o retrato mexe a boca com a amplitude dela.
func transmissao(titulo: String, texto: String, duracao: float = 12.0) -> void:
	_lbl_msg.text = titulo + "\n" + texto
	_msg_ini = titulo.length() + 1
	_lbl_msg.visible_characters = _msg_ini
	var quem := Retrato.id_do_titulo(titulo)
	_retrato.visible = quem != "" and _retrato.mostrar(quem, true)
	_retrato.falar(false)
	var fala := Game.voz.falar(titulo, texto, self) if Game.voz != null else 0.0
	_msg_voz = fala > 0.0
	_msg_t = 0.0
	# tempo para ler depois que a fala termina
	_msg_dur = maxf(duracao, fala + 2.0)
	_painel_msg.visible = true
	Game.sfx.tocar("alerta", -16.0, 0.0)
	Game.sfx.tocar("radio_clique", -8.0, 0.0)


func flash_dano() -> void:
	_dano = 1.0


func mostrar_chefe(nome: String) -> void:
	_nome_chefe.text = nome
	_caixa_chefe.visible = true
	_progresso.visible = false
	_nome_fase.visible = false


func esconder_chefe() -> void:
	_caixa_chefe.visible = false


func definir_gravidade(intensidade: float, estabilizador: float) -> void:
	_mat_grav.set_shader_parameter("intensidade", intensidade * (0.7 + 0.3 * sin(_t * 8.0)))
	_gravidade.visible = intensidade > 0.08
	if _gravidade.visible:
		_gravidade.modulate.a = 0.6 + 0.4 * sin(_t * 10.0)
		var pct := int(intensidade * 100.0)
		_gravidade.text = "!! ANOMALIA GRAVITACIONAL  %d%% !!" % pct
	_estab.text = "ESTABILIZADOR GRAVITACIONAL %.0fs" % estabilizador if estabilizador > 0.0 else ""

class_name Arcade
extends Node
## =============================================================================
##  MODO ARCADE — "CAÇA AO ALVO"
##  Partidas rápidas de 90 segundos: acerte o máximo de alvos em velocidade
##  crescente, no espaço (rotas) ou dentro dos planetas (cenários das fases).
##
##  Usa o cenário, a nave e a câmera da fase (FaseBase) e troca as ondas de
##  inimigos por sequências de alvos esculpidos:
##    alvo           100 pts — fixo, balança de leve
##    alvo_veloz     250 pts — cruza a tela em alta velocidade
##    alvo_blindado  500 pts — 5 tiros; arranca as placas a cada acerto
##    alvo_ouro     1000 pts — raro; +5 s no relógio
##  Combo: acertos seguidos sem deixar alvo escapar nem bater (x1 a x8).
##  Pontos = base × combo × fator de velocidade (o turbo rende mais).
##  Sequência inteira derrubada = "SEQUÊNCIA PERFEITA": +2 s, bônus e escudo.
##  Cada fase tem uma META (Game.meta_arcade). Bateu: fase concluída.
##  Não bateu, ou a nave foi destruída nas batidas: perde uma vida
##  (a corrida com vidas é controlada pelo Game, a partir do mapa).
## =============================================================================

const DURACAO := 90.0
const CONTAGEM := 3.0
const MEDALHAS := [["PLATINA", 90000, Color(0.75, 0.95, 1.0)], ["OURO", 60000, Color(1.0, 0.8, 0.25)],
	["PRATA", 35000, Color(0.8, 0.84, 0.9)], ["BRONZE", 15000, Color(0.85, 0.5, 0.25)]]

## Arenas: planetas (voo dentro do planeta) e rotas (espaço).
const ARENAS_PLANETAS := ["neridia", "verdania", "ferrum", "ignea", "glacialis", "arenaria", "cristalis"]
const ARENAS_ESPACO := ["rota_cinturao", "rota_nebulosa", "rota_cinzas", "rota_glacial", "rota_deserto", "rota_cristal"]
const DESCRICOES := {
	"neridia": "Cânion submarino de Nerídia: alvos entre arcos de coral e colunas de basalto, na luz azul do abismo.",
	"verdania": "Rio entre as árvores gigantes de Verdânia: alvos escondidos na copa e sob as raízes.",
	"ferrum": "Trincheira industrial de Ferrum: chaminés, guindastes e fornalhas a toda velocidade.",
	"ignea": "Cânion de lava de Ígnea: alvos entre gêiseres de fogo e rios de magma.",
	"glacialis": "Fendas de gelo azul de Glacialis: alvos entre paredes de gelo e lâminas cristalinas.",
	"arenaria": "Dunas e arcos de arenito de Arenária, sob um sol que não perdoa.",
	"cristalis": "Cavernas de Cristalis: alvos entre prismas que cantam e refletem cada disparo.",
	"rota_cinturao": "Cinturão de Ferro: alvos entre asteroides metálicos em rota de colisão.",
	"rota_nebulosa": "Nebulosa Carmesim: gás vermelho, relâmpagos e alvos na neblina.",
	"rota_cinzas": "Corredor das Cinzas: rochas incandescentes à deriva no vácuo.",
	"rota_glacial": "Corredor Gelado: um campo de cometas e lascas de gelo.",
	"rota_deserto": "Tempestade Solar: labaredas e alvos contra a luz da estrela.",
	"rota_cristal": "Fenda Prismática: luz partida em mil cores entre muralhas de cristal.",
}

const SHADER_ALVO := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 cor : source_color = vec4(1.0, 0.45, 0.1, 1.0);
uniform float intensidade = 2.6;
uniform float flash = 0.0;
float anel(float r, float c, float w, float aa) {
	return 1.0 - smoothstep(w - aa, w + aa, abs(r - c));
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = fwidth(r) * 1.3;
	float a = atan(p.y, p.x);
	float m = anel(r, 0.9, 0.045, aa);
	// arco externo segmentado que gira
	float seg = step(0.5, fract(a / 6.28318 * 12.0 + TIME * 0.35));
	m += anel(r, 0.78, 0.018, aa) * seg;
	m += anel(r, 0.58, 0.04, aa);
	m += anel(r, 0.34, 0.035, aa);
	m += 1.0 - smoothstep(0.13 - aa, 0.13 + aa, r);
	// quatro marcas de mira
	float cruz = (1.0 - smoothstep(0.02 - aa, 0.02 + aa, min(abs(p.x), abs(p.y))))
		* step(0.62, r) * (1.0 - step(0.74, r));
	m += cruz;
	m = clamp(m, 0.0, 1.0) * (1.0 - smoothstep(0.96, 1.0, r));
	ALBEDO = cor.rgb * intensidade * m * (1.0 + flash * 2.5);
	ALPHA = m;
}
"""

const SHADER_VELOCIDADE := """
shader_type canvas_item;
uniform float intensidade = 0.0;
void fragment() {
	vec2 uv = SCREEN_UV - 0.5;
	uv.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float r = length(uv);
	float ang = atan(uv.y, uv.x) / 6.28318 + 0.5;
	float celula = floor(ang * 140.0);
	float h = fract(sin(celula * 12.9898) * 43758.5453);
	float h2 = fract(sin(celula * 78.233) * 12345.678);
	float fino = 1.0 - smoothstep(0.05, 0.2, abs(fract(ang * 140.0) - 0.5));
	float corre = pow(fract(r * 1.6 - TIME * (1.4 + h * 2.2) + h2), 7.0);
	float v = step(0.62, h) * fino * corre * smoothstep(0.22, 0.62, r);
	COLOR = vec4(0.85, 0.93, 1.0, v * intensidade * 0.55);
}
"""

var fase: FaseBase
var tempo := DURACAO
var decorrido := 0.0
var contagem := CONTAGEM
var acabou := false
var combo := 0
var combo_max := 0
var acertos := 0
var alvos_criados := 0
var perfeitas := 0
var colisoes := 0
var vel_inicial := 45.0
var meta := 15000
var meta_batida := false
var destruida := false

var _proxima := 0.6
var _sequencias: Dictionary = {}  # id -> [restantes, total, quebrada]
var _id_seq := 0
var _ouro_ativo := false
var _rng := RandomNumberGenerator.new()
var _sh_alvo: Shader

# interface
var _camada: CanvasLayer
var _relogio: Label
var _arena: Label
var _combo: Label
var _mult: Label
var _vel: Label
var _vidas: Label
var _meta: Label
var _barra_meta: ProgressBar
var _grande: Label
var _mat_vel: ShaderMaterial
var _ultimo_seg := -1


func _ready() -> void:
	_rng.randomize()
	vel_inicial = fase.velocidade_base
	meta = Game.meta_arcade()
	_montar_interface()


static func arena_disponivel(id: String) -> bool:
	if not GameData.FASES.has(id):
		return false
	var tipo := str(GameData.FASES[id]["tipo"])
	if tipo in ["oceano", "selva", "cidade", "espaco"]:
		return true
	return ResourceLoader.exists("res://scripts/fase_%s.gd" % tipo)


static func medalha(pontos: int) -> Array:
	for m in MEDALHAS:
		if pontos >= int(m[1]):
			return m
	return []


static func chave_recorde(id: String) -> String:
	return "arcade_" + id


# -----------------------------------------------------------------------------
#  Laço
# -----------------------------------------------------------------------------
func multiplicador() -> int:
	return mini(1 + combo / 5, 8)


func fator_velocidade() -> float:
	return maxf(1.0, fase.velocidade_atual / maxf(vel_inicial, 1.0))


## Velocidade de cruzeiro: sobe de 1,45x a 2,1x ao longo da partida.
func velocidade_cruzeiro() -> float:
	var k := clampf(decorrido / DURACAO, 0.0, 1.0)
	return vel_inicial * lerpf(1.45, 2.1, k * k * (3.0 - 2.0 * k))


func _physics_process(delta: float) -> void:
	if acabou:
		return
	if contagem > 0.0:
		var antes := ceili(contagem)
		contagem -= delta
		fase.velocidade_base = vel_inicial * lerpf(0.6, 1.45, 1.0 - clampf(contagem / CONTAGEM, 0.0, 1.0))
		var agora := ceili(contagem)
		if contagem <= 0.0:
			_mostrar_grande("VAI!", UI.COR_SUCESSO, 0.7)
			Game.sfx.tocar("checkpoint", -2.0, 0.0)
		elif agora != antes:
			_mostrar_grande(str(agora), Color.WHITE, 0.6)
			Game.sfx.tocar("tink", -4.0, 0.0)
		return
	decorrido += delta
	tempo -= delta
	fase.velocidade_base = velocidade_cruzeiro()
	_proxima -= delta
	if _proxima <= 0.0:
		_gerar_sequencia()
		var k := clampf(decorrido / DURACAO, 0.0, 1.0)
		_proxima = lerpf(2.6, 1.55, k) * _rng.randf_range(0.85, 1.15)
	var seg := ceili(tempo)
	if seg <= 10 and seg != _ultimo_seg and seg > 0:
		_ultimo_seg = seg
		Game.sfx.tocar("tink", -6.0 + (10 - seg) * 0.5, 0.0)
	if tempo <= 0.0:
		tempo = 0.0
		_encerrar()


func _process(_delta: float) -> void:
	if fase == null or _relogio == null:
		return
	var t := maxf(tempo, 0.0)
	_relogio.text = "%02d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]
	var critico := t <= 10.0 and not acabou and contagem <= 0.0
	_relogio.label_settings.font_color = UI.COR_PERIGO.lerp(Color.WHITE, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)) if critico else Color.WHITE
	_combo.text = "COMBO %d" % combo if combo > 0 else ""
	_mult.text = "x%d" % multiplicador()
	_mult.modulate.a = 1.0 if multiplicador() > 1 else 0.35
	_vel.text = "VELOCIDADE  x%.2f" % fator_velocidade()
	_barra_meta.value = clampf(float(fase.pontos) / maxf(meta, 1.0), 0.0, 1.0) * 100.0
	if not meta_batida and fase.pontos >= meta and not acabou:
		meta_batida = true
		UI.cor_barra(_barra_meta, UI.COR_SUCESSO)
		_meta.text = "META ATINGIDA  ✓"
		_meta.label_settings.font_color = UI.COR_SUCESSO
		fase.hud.aviso("META ATINGIDA!", UI.COR_SUCESSO, 1.4)
		Game.sfx.tocar("vitoria", -6.0, 0.0)
	var alvo_int := clampf((fase.velocidade_atual / maxf(vel_inicial, 1.0) - 1.2) / 1.6, 0.0, 1.0)
	_mat_vel.set_shader_parameter("intensidade", alvo_int if not acabou else 0.0)


# -----------------------------------------------------------------------------
#  Sequências de alvos
# -----------------------------------------------------------------------------
func _gerar_sequencia() -> void:
	var k := clampf(decorrido / DURACAO, 0.0, 1.0)
	var opcoes := ["linha", "arco", "zigue", "circulo", "espiral", "chuva", "veloz", "blindado"]
	var pesos := [1.0, 1.0, 1.0, 0.8 + k, 0.5 + k, 0.7, 0.4 + k, 0.25 + k * 0.6]
	if not _ouro_ativo and decorrido > 12.0 and _rng.randf() < 0.12:
		_padrao("ouro")
		return
	var total := 0.0
	for p in pesos:
		total += p
	var r := _rng.randf() * total
	for i in opcoes.size():
		r -= float(pesos[i])
		if r <= 0.0:
			_padrao(str(opcoes[i]))
			return
	_padrao("linha")


func _padrao(nome: String) -> void:
	_id_seq += 1
	var id := _id_seq
	var z := fase.trilho.position.z - 215.0
	var lx := fase.limite_x - 2.5
	var y_min := fase.limite_y_min + 1.8
	var y_max := fase.limite_y_max - 1.5
	var yc := fase.altura_trilho + (y_min + y_max) * 0.5
	var posicoes: Array = []
	var tipo := "alvo"
	var comp := "alvo"
	match nome:
		"linha":
			var n := _rng.randi_range(4, 6)
			var y := fase.altura_trilho + _rng.randf_range(y_min, y_max)
			for i in n:
				posicoes.append(Vector3(lerpf(-lx, lx, float(i) / (n - 1)), y, z))
		"arco":
			var n := 7
			var raio := minf(lx, 10.0)
			var cx := _rng.randf_range(-lx + raio, lx - raio) * 0.5
			for i in n:
				var a := PI * float(i) / (n - 1)
				posicoes.append(Vector3(cx + cos(a) * raio, yc - 2.0 + sin(a) * minf(raio, (y_max - y_min) * 0.8), z))
		"zigue":
			var n := 6
			var lado := 1.0 if _rng.randf() < 0.5 else -1.0
			for i in n:
				var x := lado * lx * 0.6 * (1.0 if i % 2 == 0 else -1.0)
				posicoes.append(Vector3(x, yc + _rng.randf_range(-2.0, 2.0), z - i * 32.0))
		"circulo":
			var n := 8
			var cx := _rng.randf_range(-lx * 0.4, lx * 0.4)
			for i in n:
				var a := TAU * i / n
				posicoes.append(Vector3(cx + cos(a) * 7.5, yc + sin(a) * minf(5.5, (y_max - y_min) * 0.45), z - i * 4.0))
		"espiral":
			var n := 10
			for i in n:
				var a := i * 0.7
				posicoes.append(Vector3(cos(a) * minf(lx * 0.6, 8.0), yc + sin(a) * minf(5.0, (y_max - y_min) * 0.42), z - i * 22.0))
		"chuva":
			var n := _rng.randi_range(9, 13)
			for i in n:
				posicoes.append(Vector3(_rng.randf_range(-lx, lx), fase.altura_trilho + _rng.randf_range(y_min, y_max), z - _rng.randf_range(0.0, 160.0)))
		"veloz":
			tipo = "alvo_veloz"
			comp = "cruzar"
			var lado := 1.0 if _rng.randf() < 0.5 else -1.0
			for i in 3:
				posicoes.append(Vector3(lado * (lx + 22.0 + i * 9.0), fase.altura_trilho + _rng.randf_range(y_min, y_max), z + 60.0 - i * 18.0))
			for i in posicoes.size():
				_criar_alvo(tipo, posicoes[i], comp, {"lado": lado, "vel_x": 26.0, "vel": 0.0, "fase": float(i)}, id)
			_sequencias[id] = [posicoes.size(), posicoes.size(), false]
			return
		"blindado":
			tipo = "alvo_blindado"
			posicoes.append(Vector3(_rng.randf_range(-lx * 0.5, lx * 0.5), yc, z - 30.0))
		"ouro":
			_ouro_ativo = true
			var lado := 1.0 if _rng.randf() < 0.5 else -1.0
			var p := Vector3(lado * (lx + 30.0), fase.altura_trilho + _rng.randf_range(y_min + 1.0, y_max - 1.0), z + 40.0)
			_criar_alvo("alvo_ouro", p, "cruzar", {"lado": lado, "vel_x": 21.0, "vel": 0.0, "fase": 0.0}, id)
			_sequencias[id] = [1, 1, false]
			fase.hud.aviso_curto("ALVO DE OURO!", Color(1.0, 0.82, 0.3))
			Game.sfx.tocar("brilho", -4.0, 0.0)
			return
	for p in posicoes:
		_criar_alvo(tipo, p, comp, {"amp": _rng.randf_range(0.4, 1.2)}, id)
	_sequencias[id] = [posicoes.size(), posicoes.size(), false]


func _criar_alvo(tipo: String, pos: Vector3, comp: String, params: Dictionary, seq: int) -> void:
	var e := fase.criar_inimigo(tipo, pos, comp, params)
	e.set_meta("seq", seq)
	alvos_criados += 1


## Um alvo foi destruído pelo jogador (FaseBase.inimigo_abatido).
func acerto(e: Inimigo) -> void:
	if acabou:
		return
	acertos += 1
	combo += 1
	combo_max = maxi(combo_max, combo)
	var base := e.pontos
	var ganho := int(round(base * multiplicador() * fator_velocidade() / 10.0)) * 10
	fase.pontos += ganho
	fase.abates += 1
	var extra := 0.15
	var cor := Color(1.0, 0.62, 0.25)
	if e.tipo == "alvo_ouro":
		extra = 5.0
		cor = Color(1.0, 0.85, 0.3)
		_ouro_ativo = false
		fase.jogador.curar(25.0)
		fase.hud.aviso_curto("+5 SEGUNDOS  •  ESCUDO +25", cor)
		Game.sfx.tocar("vitoria", -8.0, 0.0)
	elif e.tipo == "alvo_blindado":
		extra = 1.0
	tempo += extra
	_popup(e.global_position + e.centro, "+%d" % ganho, cor)
	Game.sfx.tocar("tink", -8.0, 0.15)
	if combo % 5 == 0 and multiplicador() > 1:
		Game.sfx.tocar("anel", -6.0, 0.0)
		fase.hud.aviso_curto("COMBO x%d" % multiplicador(), UI.COR_DESTAQUE)
	_baixar_sequencia(e, true)


## Um alvo escapou (passou da nave) ou foi destruído sem ser acertado.
func perdido(e: Inimigo) -> void:
	if acabou:
		return
	if e.tipo == "alvo_ouro":
		_ouro_ativo = false
	if combo >= 5:
		fase.hud.aviso_curto("COMBO PERDIDO", UI.COR_PERIGO)
	combo = 0
	_baixar_sequencia(e, false)


func _baixar_sequencia(e: Inimigo, acertou: bool) -> void:
	var id := int(e.get_meta("seq", -1))
	if not _sequencias.has(id):
		return
	var s: Array = _sequencias[id]
	s[0] = int(s[0]) - 1
	if not acertou:
		s[2] = true
	if int(s[0]) <= 0:
		_sequencias.erase(id)
		if not bool(s[2]) and int(s[1]) >= 4:
			perfeitas += 1
			var bonus := int(s[1]) * 100 * multiplicador()
			fase.pontos += bonus
			tempo += 2.0
			fase.jogador.curar(10.0)
			fase.hud.aviso("SEQUÊNCIA PERFEITA  +%d  +2s" % bonus, UI.COR_SUCESSO, 1.2)
			Game.sfx.tocar("checkpoint", -6.0, 0.0)


## A nave bateu em algo: perde o combo (o escudo já sofreu o dano).
func colisao() -> void:
	if acabou or contagem > 0.0:
		return
	colisoes += 1
	if combo >= 5:
		fase.hud.aviso_curto("COMBO PERDIDO", UI.COR_PERIGO)
	combo = 0


## A nave foi destruída: a fase acaba na hora e custa uma vida.
func nave_destruida() -> void:
	if acabou:
		return
	destruida = true
	acabou = true
	_mostrar_grande("NAVE DESTRUÍDA", UI.COR_PERIGO, 1.6)
	for c in fase.get_children():
		if c is Inimigo:
			(c as Inimigo).morrer(false)
	Engine.time_scale = 0.35
	await get_tree().create_timer(1.2, true, false, true).timeout
	Engine.time_scale = 1.0
	_resultado()


func _popup(pos: Vector3, texto: String, cor: Color) -> void:
	var l := Label3D.new()
	l.text = texto
	l.font = UI.fonte_mono()
	l.font_size = 96
	l.pixel_size = 0.012
	l.outline_size = 18
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.modulate = cor
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.position = pos
	fase.add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position", pos + Vector3(0, 3.5, 0), 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


# -----------------------------------------------------------------------------
#  Fim da partida
# -----------------------------------------------------------------------------
func _encerrar() -> void:
	acabou = true
	_mostrar_grande("TEMPO!", UI.COR_DESTAQUE, 1.4)
	Game.sfx.tocar("vitoria", -2.0, 0.0)
	fase.estado = "vitoria"
	for c in fase.get_children():
		if c is Inimigo:
			(c as Inimigo).morrer(false)
	await get_tree().create_timer(2.6).timeout
	_resultado()


func _resultado() -> void:
	var id := fase.id_fase
	var pts := fase.pontos
	if Game.args.has("auto"):
		print("ARCADE %s: pontos=%d meta=%d alvos=%d/%d combo_max=%d perfeitas=%d colisoes=%d destruida=%s" % [id, pts, meta, acertos, alvos_criados, combo_max, perfeitas, colisoes, destruida])
	var recorde := Game.registrar_recorde(chave_recorde(id), pts)
	var estelares := pts / 100
	if ResourceLoader.exists("res://scripts/inventario.gd"):
		var inv: GDScript = load("res://scripts/inventario.gd")
		if inv and inv.has_method("adicionar_estelares"):
			inv.call("adicionar_estelares", estelares)
	var passou := pts >= meta and not destruida
	var fim := Game.fim_rodada_arcade(id, pts, passou)
	var estado := str(fim["estado"])
	var bonus_final := 0
	if estado == "completo":
		bonus_final = int(Game.arcade["vidas"]) * 50000
		Game.arcade["pontos"] = int(Game.arcade["pontos"]) + bonus_final
		Game.registrar_recorde("arcade_total", int(Game.arcade["pontos"]))
	fase.get_tree().paused = true
	var titulo := "FASE CONCLUÍDA!"
	var cor := UI.COR_SUCESSO
	if destruida:
		titulo = "NAVE DESTRUÍDA"
		cor = UI.COR_PERIGO
	elif not passou:
		titulo = "META NÃO ATINGIDA"
		cor = UI.COR_PERIGO
	if estado == "game_over":
		titulo = "GAME OVER"
		cor = UI.COR_PERIGO
	elif estado == "completo":
		titulo = "ARCADE COMPLETO!"
		cor = UI.COR_DESTAQUE
	var m := MenuOverlay.new(titulo, "ARCADE — " + str(fase.dados["nome"]).to_upper() + " — " + str(fase.dados["subtitulo"]), cor)
	fase._menu = m
	fase.add_child(m)
	m.linha("%s pontos   (meta %s)" % [_milhar(pts), _milhar(meta)], 36, Color.WHITE)
	if recorde:
		m.linha("NOVO RECORDE DA FASE!", 22, UI.COR_DESTAQUE)
	var med := medalha(Game.recorde(chave_recorde(id)))
	if not med.is_empty():
		m.linha("Medalha da fase: %s" % str(med[0]), 20, Color(med[2]))
	var precisao := 100.0 * acertos / maxf(1.0, alvos_criados)
	m.linha("Alvos %d / %d   •   Precisão %d%%   •   Combo máximo %d   •   Sequências perfeitas %d" % [acertos, alvos_criados, int(precisao), combo_max, perfeitas], 19)
	m.espaco(6)
	var vidas := int(Game.arcade["vidas"])
	if not passou and estado != "game_over":
		m.linha("-1 VIDA", 26, UI.COR_PERIGO)
	if int(fim["extras"]) > 0:
		m.linha("VIDA EXTRA! +%d" % int(fim["extras"]), 24, UI.COR_SUCESSO)
	if bonus_final > 0:
		m.linha("Bônus de vidas restantes: +%s" % _milhar(bonus_final), 22, UI.COR_DESTAQUE)
	m.linha("TOTAL DA CORRIDA  %s   •   VIDAS %d   •   FASES %d / %d" % [_milhar(int(Game.arcade["pontos"])), maxi(vidas, 0), (Game.arcade["concluidas"] as Array).size(), Game.arenas_arcade().size()], 22, UI.COR_TEXTO)
	m.linha("Estelares ganhos: +%d ✦" % estelares, 18, UI.COR_DESTAQUE)
	m.espaco(8)
	if estado == "continua":
		m.botao("Voltar ao mapa", Game.ir_para_mapa_arcade.bind(""))
	else:
		var texto := "Inserir ficha para jogar de novo" if Game.modo_credito() else "Recomeçar do começo"
		if estado == "completo":
			texto = "Continuar"
		m.botao(texto, Game.encerrar_arcade)
		m.linha("Recorde de corrida: %s" % _milhar(Game.recorde("arcade_total")), 18, UI.COR_APAGADA)
		# fliperama: o fim de jogo avança sozinho
		get_tree().create_timer(12.0, true, false, true).timeout.connect(func() -> void:
			if is_instance_valid(m) and m.is_inside_tree():
				Game.encerrar_arcade())


static func _milhar(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "." + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# -----------------------------------------------------------------------------
#  Interface própria do arcade (relógio, combo, velocidade, contagem)
# -----------------------------------------------------------------------------
func _montar_interface() -> void:
	_camada = CanvasLayer.new()
	_camada.layer = 9
	add_child(_camada)
	var linhas := ColorRect.new()
	UI.tela_cheia(linhas)
	var sh := Shader.new()
	sh.code = SHADER_VELOCIDADE
	_mat_vel = ShaderMaterial.new()
	_mat_vel.shader = sh
	linhas.material = _mat_vel
	_camada.add_child(linhas)
	var raiz := Control.new()
	UI.tela_cheia(raiz)
	raiz.theme = UI.tema()
	_camada.add_child(raiz)
	var topo := VBoxContainer.new()
	topo.set_anchors_preset(Control.PRESET_CENTER_TOP)
	topo.position = Vector2(-260, 14)
	topo.custom_minimum_size = Vector2(520, 0)
	topo.add_theme_constant_override("separation", 0)
	raiz.add_child(topo)
	_arena = UI.rotulo("ARCADE  •  " + str(fase.dados["nome"]).to_upper(), 15, UI.COR_APAGADA, 3)
	_arena.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	topo.add_child(_arena)
	_relogio = UI.rotulo_mono("01:30.0", 54, Color.WHITE)
	_relogio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	topo.add_child(_relogio)
	_meta = UI.rotulo("META  " + _milhar(meta), 16, UI.COR_DESTAQUE, 3)
	_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	topo.add_child(_meta)
	var centro_barra := CenterContainer.new()
	topo.add_child(centro_barra)
	_barra_meta = UI.barra(UI.COR_DESTAQUE, 360, 7)
	_barra_meta.value = 0.0
	centro_barra.add_child(_barra_meta)
	var vidas := int(Game.arcade.get("vidas", 1)) if Game.arcade_ativo else 1
	_vidas = UI.rotulo_mono("VIDAS  " + "▲ ".repeat(vidas).strip_edges(), 15, UI.COR_PRIMARIA)
	_vidas.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	topo.add_child(_vidas)
	var dir := VBoxContainer.new()
	dir.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	dir.position = Vector2(-330, 92)
	dir.custom_minimum_size = Vector2(300, 0)
	dir.add_theme_constant_override("separation", 0)
	raiz.add_child(dir)
	_mult = UI.rotulo("x1", 52, UI.COR_DESTAQUE, 8)
	_mult.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dir.add_child(_mult)
	_combo = UI.rotulo_mono("", 18, UI.COR_DESTAQUE)
	_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dir.add_child(_combo)
	_vel = UI.rotulo_mono("", 15, UI.COR_PRIMARIA)
	_vel.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dir.add_child(_vel)
	_grande = UI.rotulo("", 120, Color.WHITE, 10)
	_grande.set_anchors_preset(Control.PRESET_CENTER)
	_grande.position = Vector2(-500, -110)
	_grande.custom_minimum_size = Vector2(1000, 0)
	_grande.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_grande.modulate.a = 0.0
	raiz.add_child(_grande)


func _mostrar_grande(texto: String, cor: Color, dur: float) -> void:
	_grande.text = texto
	_grande.label_settings.font_color = cor
	_grande.modulate.a = 1.0
	_grande.scale = Vector2.ONE * 1.25
	_grande.pivot_offset = Vector2(500, 60)
	var tw := _grande.create_tween()
	tw.set_parallel(true)
	tw.tween_property(_grande, "scale", Vector2.ONE, 0.25)
	tw.tween_property(_grande, "modulate:a", 0.0, 0.35).set_delay(dur)


# -----------------------------------------------------------------------------
#  Modelos dos alvos (reserva enquanto o .glb não traz os esculpidos)
# -----------------------------------------------------------------------------
static var _cache_sh: Shader


static func modelo_alvo(tipo: String) -> Node3D:
	var base_tipo := "sentinela" if tipo == "alvo_blindado" else "drone"
	var corpo: Node3D = null
	var hd: Variant = Modelos.do_modulo("criar", base_tipo)
	if hd is Node3D:
		corpo = hd
	else:
		corpo = Modelos.criar(base_tipo)
	var r := Node3D.new()
	r.add_child(corpo)
	var tamanho := 3.6 if tipo == "alvo_blindado" else 3.0
	var cx := _caixa(corpo)
	if cx.size.length() > 0.01:
		var s := tamanho / maxf(cx.size.x, maxf(cx.size.y, cx.size.z))
		corpo.scale = Vector3.ONE * s
		corpo.position = -(cx.position + cx.size * 0.5) * s
	var cor := Color(1.0, 0.45, 0.1)
	match tipo:
		"alvo_ouro":
			cor = Color(0.3, 0.95, 1.0)
			var ouro := StandardMaterial3D.new()
			ouro.albedo_color = Color(1.0, 0.76, 0.32)
			ouro.metallic = 1.0
			ouro.roughness = 0.22
			ouro.emission_enabled = true
			ouro.emission = Color(1.0, 0.6, 0.15)
			ouro.emission_energy_multiplier = 0.25
			for n in corpo.find_children("*", "MeshInstance3D", true, false):
				(n as MeshInstance3D).material_override = ouro
		"alvo_blindado":
			cor = Color(1.0, 0.18, 0.12)
		"alvo_veloz":
			cor = Color(1.0, 0.85, 0.2)
	if _cache_sh == null:
		_cache_sh = Shader.new()
		_cache_sh.code = SHADER_ALVO
	var m := ShaderMaterial.new()
	m.shader = _cache_sh
	m.set_shader_parameter("cor", cor)
	var disco := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * tamanho * 0.95
	disco.mesh = q
	disco.material_override = m
	disco.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disco.position = Vector3(0, 0, -tamanho * 0.42)
	r.add_child(disco)
	r.set_meta("nucleo", disco)
	return r


static func _caixa(no: Node3D) -> AABB:
	var cx := AABB()
	var primeiro := true
	for n in no.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var t := no.global_transform.affine_inverse() * mi.global_transform if mi.is_inside_tree() else _rel(no, mi)
		var b := t * mi.mesh.get_aabb()
		if primeiro:
			cx = b
			primeiro = false
		else:
			cx = cx.merge(b)
	return cx


static func _rel(raiz: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var atual: Node = n
	while atual != null and atual != raiz:
		if atual is Node3D:
			t = (atual as Node3D).transform * t
		atual = atual.get_parent()
	return t

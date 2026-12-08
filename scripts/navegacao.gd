class_name Navegacao
extends Node3D
## =============================================================================
##  MAPA DA GALÁXIA (Modo História) — Sistema Ártemis.
##  Voo livre entre os planetas. Pouse num planeta para jogar a fase dele;
##  atravesse um portal de rota para jogar a fase espacial até o próximo
##  planeta. Buracos negros puxam a nave de longe (a Âncora Gravitacional,
##  ganha no Cinturão de Ferro, reduz bastante a força deles).
## =============================================================================

const VEL_CRUZEIRO := 150.0
const VEL_TURBO := 640.0
const ACEL := 240.0
const RAIO_SOL := 700.0
const DIST_PORTAL := 170.0
const OLHOS := Vector3(0, 0.5, -0.75)

var local_inicial := "neridia"

var nave: Node3D
var modelo: Node3D
var cabine: Cabine
var camera: Camera3D
var sol: DirectionalLight3D
var ambiente: Environment
var velocidade := 0.0
var ancora := false

var _deriva := Vector3.ZERO
var _giro := Vector3.ZERO
var _entrada := Vector2.ZERO
var _alvos: Array = []
var _i_alvo := 0
var _auto := false
var _modo_cabine := false
var _buracos: Array[BuracoNegro] = []
var _portais: Dictionary = {}
var _interacao: Dictionary = {}
var _menu: MenuOverlay = null
var _chamas: Array = []
var _t := 0.0
var _resgatando := false
var _prox_gravidade := 0.0
var _saindo := false

var _lbl_objetivo: Label
var _lbl_alvo: Label
var _lbl_alvo_info: Label
var _lbl_prompt: Label
var _lbl_vel: Label
var _lbl_status: Label
var _lbl_gravidade: Label
var _lbl_marcador: Label
var _marcador: Line2D
var _seta: Polygon2D
var _mat_vel: ShaderMaterial
var _mat_vinheta: ShaderMaterial
var _transmissao: PanelContainer
var _lbl_transmissao: Label
var _transmissao_t := 0.0


func _ready() -> void:
	ancora = Game.concluido("rota_cinturao")
	_criar_ambiente()
	_criar_sistema()
	_criar_nave()
	_criar_hud()
	_montar_alvos()
	_posicionar_inicio()
	Game.sfx.tocar_ambiente("espaco")
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Game.qualidade_mudou.connect(_ao_mudar_qualidade)
	if not Game.tem_save():
		_mostrar_transmissao("TRANSMISSÃO — ALMIRANTE VEGA", "Piloto, a Legião Ferrum — robôs mineradores fora de controle — invadiu o Sistema Ártemis. Comece por Nerídia, o Planeta do Mar: aproxime-se e pouse para libertar o oceano. E cuidado com os buracos negros: eles puxam a nave de muito longe!")
	elif ancora and local_inicial == "verdania" and not Game.concluido("verdania"):
		_mostrar_transmissao("MELHORIA INSTALADA", "ÂNCORA GRAVITACIONAL a bordo! Os buracos negros do mapa agora puxam a nave com 65% menos força. Verdânia, o Planeta Selvagem, espera por você.")


# -----------------------------------------------------------------------------
#  Montagem do sistema solar
# -----------------------------------------------------------------------------
func _criar_ambiente() -> void:
	var mundo := WorldEnvironment.new()
	ambiente = Environment.new()
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_espaco", {
		"cor_nebula_a": Color(0.5, 0.12, 0.55), "cor_nebula_b": Color(0.06, 0.3, 0.7),
		"intensidade_nebula": 1.1, "semente": Vector3(7.0, 3.0, 2.0), "mostrar_sol": 0.0,
	})
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.ambient_light_color = Color(0.22, 0.26, 0.4)
	ambiente.ambient_light_energy = 0.5
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.tonemap_mode = Environment.TONE_MAPPER_AGX
	ambiente.glow_enabled = true
	ambiente.glow_intensity = 1.0
	ambiente.glow_bloom = 0.1
	ambiente.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	mundo.environment = ambiente
	add_child(mundo)
	Game.ajustar_ambiente(ambiente)
	sol = DirectionalLight3D.new()
	sol.light_color = Color(1.0, 0.93, 0.82)
	sol.light_energy = 2.0
	sol.shadow_enabled = Game.sombras_ativas()
	sol.directional_shadow_max_distance = 80.0
	add_child(sol)


func _criar_sistema() -> void:
	# a estrela Ártemis no centro
	var estrela := MeshInstance3D.new()
	estrela.mesh = Modelos.esfera(48)
	estrela.material_override = Shaders.material("estrela", {"energia": 4.5})
	estrela.scale = Vector3.ONE * RAIO_SOL * 2.0
	estrela.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(estrela)
	var corona := MeshInstance3D.new()
	corona.mesh = Modelos.quad()
	corona.material_override = Shaders.material("corona", {"energia": 2.2})
	corona.scale = Vector3.ONE * RAIO_SOL * 9.0
	add_child(corona)
	_rotulo(Vector3(0, RAIO_SOL * 1.4, 0), "ÁRTEMIS\nestrela", Color(1.0, 0.8, 0.4))
	# planetas
	for id in GameData.PLANETAS:
		var d: Dictionary = GameData.PLANETAS[id]
		var p := Planeta.new()
		p.id = id
		p.raio = float(d["raio"])
		p.position = d["pos"]
		add_child(p)
		p.definir_sol(-p.position.normalized())
		var status := _status_planeta(id)
		_rotulo(p.position + Vector3(0, p.raio * 1.35, 0), "%s\n%s\n%s" % [str(d["nome"]).to_upper(), d["titulo"], status[0]], status[1])
	# portais das rotas + trilhas de balizas
	for id in GameData.ROTAS:
		_criar_portal(id)
	# buracos negros (fora das rotas principais)
	for par in [[Vector3(600, 420, -5300), 50.0], [Vector3(-5600, -650, -2500), 60.0], [Vector3(5400, -300, 2600), 55.0]]:
		var b := BuracoNegro.new()
		b.raio_horizonte = par[1]
		b.raio_influencia = float(par[1]) * 19.0
		b.aceleracao_escape = 170.0
		b.position = par[0]
		add_child(b)
		_buracos.append(b)
		_rotulo(b.position + Vector3(0, float(par[1]) * 4.0, 0), "BURACO NEGRO\nperigo", Color(0.8, 0.5, 1.0))
	# cinturão de asteroides entre as órbitas
	var grupos := {}
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for i in int(1400 * Game.densidade()):
		var a := r.randf() * TAU
		var raio := r.randf_range(4800.0, 5400.0)
		var pos := Vector3(cos(a) * raio, r.randf_range(-70.0, 70.0) + sin(a * 3.0) * 40.0, sin(a) * raio)
		var s := r.randf_range(3.0, 26.0)
		var v := r.randi() % 5
		if not grupos.has(v):
			grupos[v] = []
		(grupos[v] as Array).append(Transform3D(Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, 0)) * Basis.from_scale(Vector3(s, s * 0.7, s)), pos))
	var mat_ast := Shaders.material("rocha", {"cor_a": Color(0.4, 0.37, 0.34), "cor_b": Color(0.14, 0.12, 0.11), "escala": 0.5, "metalico": 0.6})
	for v in grupos:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Modelos.malha_rocha(v)
		var lista: Array = grupos[v]
		mm.instance_count = lista.size()
		for i in lista.size():
			mm.set_instance_transform(i, lista[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat_ast
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _status_planeta(id: String) -> Array:
	var d: Dictionary = GameData.PLANETAS[id]
	if bool(d["em_breve"]):
		return ["EM BREVE", UI.COR_APAGADA]
	if not Game.desbloqueado(id):
		return ["BLOQUEADO", UI.COR_PERIGO]
	if Game.concluido(id):
		return ["LIBERTADO ✓", UI.COR_SUCESSO]
	return ["POUSE AQUI", UI.COR_DESTAQUE]


func _criar_portal(id: String) -> void:
	var rota: Dictionary = GameData.ROTAS[id]
	var de: Dictionary = GameData.PLANETAS[rota["de"]]
	var para: Dictionary = GameData.PLANETAS[rota["para"]]
	var dir := (Vector3(para["pos"]) - Vector3(de["pos"])).normalized()
	var pos: Vector3 = Vector3(de["pos"]) + dir * (float(de["raio"]) + 420.0)
	var liberado := Game.desbloqueado(id) and not bool(rota["em_breve"])
	var feito := Game.concluido(id)
	var portal := Node3D.new()
	portal.position = pos
	add_child(portal)
	portal.basis = Basis.looking_at(dir, Vector3.UP)
	var cor_a := Color(0.2, 0.85, 1.0) if liberado else Color(0.4, 0.4, 0.45)
	var cor_b := Color(0.55, 0.25, 1.0) if liberado else Color(0.25, 0.25, 0.3)
	Modelos.parte(portal, Modelos.toro(0.05, 64), Modelos.mat(Color(0.5, 0.52, 0.56), 0.9, 0.3), Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 150.0)
	for i in 8:
		var a := TAU * i / 8.0
		var cor := Color(0.3, 1.0, 0.6) if liberado else Color(1.0, 0.2, 0.15)
		Modelos.parte(portal, Modelos.esfera(10), Modelos.brilho(cor, 5.0), Vector3(cos(a), sin(a), 0) * 75.0, Vector3.ZERO, Vector3.ONE * 5.0)
	var disco := MeshInstance3D.new()
	disco.mesh = Modelos.quad()
	disco.material_override = Shaders.material("portal", {"cor_a": cor_a, "cor_b": cor_b, "energia": 1.6 if liberado else 0.5})
	disco.scale = Vector3.ONE * 142.0
	portal.add_child(disco)
	Modelos.desligar_sombras(portal)
	var texto := "ROTA: %s\n%s → %s" % [str(rota["nome"]).to_upper(), GameData.nome_de(rota["de"]), GameData.nome_de(rota["para"])]
	var cor_txt := UI.COR_SUCESSO if feito else (UI.COR_DESTAQUE if liberado else UI.COR_APAGADA)
	if bool(rota["em_breve"]):
		texto += "\nEM BREVE"
	elif not liberado:
		texto += "\nBLOQUEADA"
	elif feito:
		texto += "\nCONCLUÍDA ✓"
	_rotulo(pos + Vector3(0, 110, 0), texto, cor_txt)
	_portais[id] = pos
	# balizas mostrando o caminho até o planeta de destino
	if liberado:
		var fim: Vector3 = Vector3(para["pos"]) - dir * (float(para["raio"]) * 1.5)
		var dist := pos.distance_to(fim)
		var lista: Array = []
		var n := int(dist / 140.0)
		for i in range(1, n):
			lista.append(Transform3D(Basis.from_scale(Vector3.ONE * 4.0), pos.lerp(fim, float(i) / n)))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Modelos.esfera(8)
		mm.instance_count = lista.size()
		for i in lista.size():
			mm.set_instance_transform(i, lista[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = Modelos.brilho(Color(0.3, 0.9, 1.0) if not feito else Color(0.3, 1.0, 0.5), 3.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _rotulo(pos: Vector3, texto: String, cor: Color) -> Label3D:
	var l := Label3D.new()
	l.text = texto
	l.font_size = 44
	l.pixel_size = 0.001
	l.fixed_size = true
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = cor
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.shaded = false
	l.position = pos
	add_child(l)
	return l


func _criar_nave() -> void:
	nave = Node3D.new()
	add_child(nave)
	modelo = Modelos.nave_jogador()
	nave.add_child(modelo)
	_chamas = modelo.get_meta("chamas", [])
	cabine = Cabine.new()
	cabine.position = OLHOS
	cabine.visible = false
	nave.add_child(cabine)
	camera = Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.3
	camera.far = 40000.0
	add_child(camera)
	camera.make_current()


func _montar_alvos() -> void:
	_alvos.clear()
	for id in GameData.PLANETAS:
		var d: Dictionary = GameData.PLANETAS[id]
		_alvos.append({"id": id, "tipo": "planeta", "pos": d["pos"], "raio": float(d["raio"]), "nome": d["nome"]})
	for id in GameData.ROTAS:
		var rota: Dictionary = GameData.ROTAS[id]
		_alvos.append({"id": id, "tipo": "rota", "pos": _portais[id], "raio": 75.0, "nome": "Rota: " + str(rota["nome"])})
	var obj := GameData.proximo_objetivo()
	for i in _alvos.size():
		if _alvos[i]["id"] == obj:
			_i_alvo = i


func _posicionar_inicio() -> void:
	if not GameData.PLANETAS.has(local_inicial):
		local_inicial = "neridia"
	var p: Dictionary = GameData.PLANETAS[local_inicial]
	var centro: Vector3 = p["pos"]
	var alvo: Vector3 = _alvos[_i_alvo]["pos"]
	var dir := (alvo - centro).normalized()
	if alvo.distance_to(centro) < 1.0:
		dir = (Vector3.ZERO - centro).normalized()
	nave.position = centro + dir * float(p["raio"]) * 2.2 + Vector3(0, float(p["raio"]) * 0.4, 0)
	var olhar := alvo if alvo.distance_to(centro) > 1.0 else Vector3.ZERO
	nave.basis = Basis.looking_at((olhar - nave.position).normalized(), Vector3.UP)
	velocidade = 40.0
	camera.global_transform = _transform_camera_externa()


# -----------------------------------------------------------------------------
#  HUD
# -----------------------------------------------------------------------------
func _criar_hud() -> void:
	var camada := CanvasLayer.new()
	camada.layer = 10
	add_child(camada)
	var raiz := Control.new()
	UI.tela_cheia(raiz)
	raiz.theme = UI.tema()
	camada.add_child(raiz)
	_mat_vel = Shaders.material("velocidade", {"intensidade": 0.0})
	var linhas := ColorRect.new()
	UI.tela_cheia(linhas)
	linhas.material = _mat_vel
	raiz.add_child(linhas)
	_mat_vinheta = Shaders.material("vinheta", {"cor": Color(0.55, 0.2, 1.0), "intensidade": 0.0})
	var vinheta := ColorRect.new()
	UI.tela_cheia(vinheta)
	vinheta.material = _mat_vinheta
	raiz.add_child(vinheta)
	var esq := VBoxContainer.new()
	esq.position = Vector2(28, 22)
	raiz.add_child(esq)
	esq.add_child(UI.rotulo("MAPA DA GALÁXIA  •  SISTEMA ÁRTEMIS", 22, UI.COR_PRIMARIA, 4))
	_lbl_objetivo = UI.rotulo("", 18, UI.COR_DESTAQUE, 4)
	esq.add_child(_lbl_objetivo)
	_lbl_status = UI.rotulo("", 16, Color(0.8, 0.6, 1.0), 3)
	esq.add_child(_lbl_status)
	var dir := VBoxContainer.new()
	dir.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	dir.position = Vector2(-460, 22)
	dir.custom_minimum_size = Vector2(430, 0)
	raiz.add_child(dir)
	_lbl_alvo = UI.rotulo("", 24, Color.WHITE, 5)
	_lbl_alvo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dir.add_child(_lbl_alvo)
	_lbl_alvo_info = UI.rotulo("", 17, UI.COR_APAGADA, 3)
	_lbl_alvo_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dir.add_child(_lbl_alvo_info)
	_lbl_prompt = UI.rotulo("", 30, UI.COR_DESTAQUE, 7)
	_lbl_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_lbl_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_prompt.position = Vector2(-600, -190)
	_lbl_prompt.size = Vector2(1200, 80)
	raiz.add_child(_lbl_prompt)
	_lbl_gravidade = UI.rotulo("", 28, Color(0.85, 0.55, 1.0), 6)
	_lbl_gravidade.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_lbl_gravidade.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_gravidade.position = Vector2(-500, 120)
	_lbl_gravidade.size = Vector2(1000, 50)
	raiz.add_child(_lbl_gravidade)
	_lbl_vel = UI.rotulo("", 20, UI.COR_TEXTO, 4)
	_lbl_vel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_lbl_vel.position = Vector2(28, -120)
	raiz.add_child(_lbl_vel)
	var dica := UI.rotulo("Analógico: pilotar   RT: turbo   LT: freio   LB/RB: girar   X: próximo alvo   R3: piloto automático   Y: pousar   Back: câmera", 15, UI.COR_APAGADA, 3)
	dica.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	dica.position = Vector2(28, -40)
	raiz.add_child(dica)
	# marcador do alvo
	_marcador = Line2D.new()
	_marcador.points = PackedVector2Array([Vector2(0, -16), Vector2(16, 0), Vector2(0, 16), Vector2(-16, 0)])
	_marcador.closed = true
	_marcador.width = 3.0
	_marcador.default_color = UI.COR_DESTAQUE
	camada.add_child(_marcador)
	_lbl_marcador = UI.rotulo("", 16, UI.COR_DESTAQUE, 4)
	_lbl_marcador.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_marcador.size = Vector2(300, 30)
	camada.add_child(_lbl_marcador)
	_seta = Polygon2D.new()
	_seta.polygon = PackedVector2Array([Vector2(22, 0), Vector2(-10, -14), Vector2(-4, 0), Vector2(-10, 14)])
	_seta.color = UI.COR_DESTAQUE
	camada.add_child(_seta)
	# transmissão (história)
	_transmissao = PanelContainer.new()
	_transmissao.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_transmissao.position = Vector2(28, -380)
	_transmissao.custom_minimum_size = Vector2(620, 0)
	_transmissao.visible = false
	raiz.add_child(_transmissao)
	var m := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + lado, 16)
	_transmissao.add_child(m)
	_lbl_transmissao = UI.rotulo("", 19, UI.COR_TEXTO, 3)
	_lbl_transmissao.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_transmissao.custom_minimum_size = Vector2(590, 0)
	m.add_child(_lbl_transmissao)


func _mostrar_transmissao(titulo: String, texto: String) -> void:
	_lbl_transmissao.text = titulo + "\n\n" + texto
	_lbl_transmissao.visible_ratio = 0.0
	_transmissao.visible = true
	_transmissao_t = 0.0
	Game.sfx.tocar("alerta", -14.0, 0.0)


func _atualizar_hud(delta: float) -> void:
	var alvo: Dictionary = _alvos[_i_alvo]
	var pos: Vector3 = alvo["pos"]
	var dist := maxf(nave.position.distance_to(pos) - float(alvo["raio"]), 0.0)
	_lbl_objetivo.text = "Próximo objetivo: " + GameData.nome_de(GameData.proximo_objetivo())
	var st := ""
	if ancora:
		st = "ÂNCORA GRAVITACIONAL: ATIVA"
	if _auto:
		st += ("   •   " if st != "" else "") + "PILOTO AUTOMÁTICO"
	_lbl_status.text = st
	_lbl_alvo.text = "ALVO: " + str(alvo["nome"]).to_upper()
	var info := "%s  •  %s" % [_formatar_dist(dist), _descricao_alvo(alvo)]
	_lbl_alvo_info.text = info
	_lbl_vel.text = "VELOCIDADE  %d m/s" % int(velocidade)
	var intens := clampf((velocidade - VEL_CRUZEIRO) / (VEL_TURBO - VEL_CRUZEIRO), 0.0, 1.0)
	_mat_vel.set_shader_parameter("intensidade", intens * 0.8)
	_mat_vinheta.set_shader_parameter("intensidade", _prox_gravidade * 1.2)
	if _prox_gravidade > 0.02:
		_lbl_gravidade.text = "⚠ CAMPO GRAVITACIONAL — %d%%" % int(_prox_gravidade * 100.0)
		_lbl_gravidade.modulate.a = 0.6 + 0.4 * sin(_t * 8.0)
	else:
		_lbl_gravidade.text = ""
	# prompt de interação
	_lbl_prompt.text = _texto_interacao()
	# marcador na tela
	var tela := get_viewport().get_visible_rect().size
	var atras := camera.is_position_behind(pos)
	var p2 := camera.unproject_position(pos)
	var margem := 60.0
	var dentro := not atras and p2.x > margem and p2.x < tela.x - margem and p2.y > margem and p2.y < tela.y - margem
	if dentro:
		_marcador.visible = true
		_lbl_marcador.visible = true
		_seta.visible = false
		_marcador.position = p2
		_marcador.rotation = _t * 1.5
		_lbl_marcador.position = p2 + Vector2(-150, 22)
		_lbl_marcador.text = _formatar_dist(dist)
	else:
		_marcador.visible = false
		_lbl_marcador.visible = false
		_seta.visible = true
		var centro := tela * 0.5
		var d := (p2 - centro)
		if atras:
			d = -d
		if d.length() < 1.0:
			d = Vector2(0, 1)
		d = d.normalized()
		var k := minf((centro.x - margem) / maxf(absf(d.x), 0.001), (centro.y - margem) / maxf(absf(d.y), 0.001))
		_seta.position = centro + d * k
		_seta.rotation = d.angle()
	# transmissão
	if _transmissao.visible:
		_transmissao_t += delta
		_lbl_transmissao.visible_ratio = minf(1.0, _transmissao_t * 0.05 * 4.0 / maxf(_lbl_transmissao.text.length() / 120.0, 1.0))
		if _transmissao_t > 16.0:
			_transmissao.visible = false


func _formatar_dist(d: float) -> String:
	if d > 1000.0:
		return "%.1f km" % (d / 1000.0)
	return "%d m" % int(d)


func _descricao_alvo(alvo: Dictionary) -> String:
	var id: String = alvo["id"]
	if alvo["tipo"] == "planeta":
		var d: Dictionary = GameData.PLANETAS[id]
		var s: String = d["titulo"]
		if Game.concluido(id):
			s += "  •  recorde %d" % Game.recorde(id)
		return s + "  •  " + str(_status_planeta(id)[0])
	var rota: Dictionary = GameData.ROTAS[id]
	if bool(rota["em_breve"]):
		return "Em breve"
	if not Game.desbloqueado(id):
		return "Bloqueada (conclua %s)" % GameData.nome_de(GameData.requisito(id))
	if Game.concluido(id):
		return "Concluída  •  recorde %d" % Game.recorde(id)
	return "Liberada — entre no portal"


func _texto_interacao() -> String:
	if _interacao.is_empty():
		return ""
	var id: String = _interacao["id"]
	if _interacao["tipo"] == "planeta":
		var d: Dictionary = GameData.PLANETAS[id]
		if bool(d["em_breve"]):
			return "%s — %s\nEm construção. Volte em breve!" % [d["nome"], d["titulo"]]
		if not Game.desbloqueado(id):
			return "%s está bloqueado\nConclua: %s" % [d["nome"], GameData.nome_de(GameData.requisito(id))]
		return "[Y] POUSAR EM %s\n%s" % [str(d["nome"]).to_upper(), GameData.FASES[d["fase"]]["subtitulo"]]
	var rota: Dictionary = GameData.ROTAS[id]
	if bool(rota["em_breve"]):
		return "Rota %s — em breve" % rota["nome"]
	if not Game.desbloqueado(id):
		return "Rota bloqueada\nConclua: %s" % GameData.nome_de(GameData.requisito(id))
	return "[Y] ENTRAR NA ROTA: %s\n%s → %s" % [str(rota["nome"]).to_upper(), GameData.nome_de(rota["de"]), GameData.nome_de(rota["para"])]


func _interacao_disponivel() -> bool:
	if _interacao.is_empty():
		return false
	var id: String = _interacao["id"]
	var dados: Dictionary = GameData.PLANETAS[id] if _interacao["tipo"] == "planeta" else GameData.ROTAS[id]
	return not bool(dados["em_breve"]) and Game.desbloqueado(id) and str(dados["fase"]) != ""


# -----------------------------------------------------------------------------
#  Voo
# -----------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_t += delta
	if _saindo:
		velocidade = move_toward(velocidade, VEL_TURBO * 1.5, ACEL * 3.0 * delta)
		nave.position += -nave.basis.z * velocidade * delta
		_atualizar_camera(delta)
		return
	var entrada := Input.get_vector("mover_esquerda", "mover_direita", "mover_cima", "mover_baixo")
	if bool(Game.config["inverter_y"]):
		entrada.y = -entrada.y
	var rolagem := Input.get_axis("girar_esquerda", "girar_direita")
	var alvo_vel := VEL_CRUZEIRO
	if Input.is_action_pressed("turbo"):
		alvo_vel = VEL_TURBO
	elif Input.is_action_pressed("freio"):
		alvo_vel = 0.0
	if entrada.length() > 0.25 and _auto:
		_auto = false
	if _auto:
		var res := _piloto_automatico()
		entrada = res[0]
		alvo_vel = res[1]
		rolagem = 0.0
	_entrada = entrada
	var alvo_giro := Vector3(-entrada.y * 1.1, -entrada.x * 1.15, -rolagem * 1.9)
	_giro = _giro.lerp(alvo_giro, 1.0 - exp(-4.5 * delta))
	nave.rotate_object_local(Vector3.RIGHT, _giro.x * delta)
	nave.rotate_object_local(Vector3.UP, _giro.y * delta)
	nave.rotate_object_local(Vector3.FORWARD, -_giro.z * delta)
	# nivelamento suave quando não há rolagem manual
	if absf(rolagem) < 0.1 and not _modo_cabine:
		var direita := nave.basis.x
		var nivel := direita.dot(Vector3.UP)
		nave.rotate_object_local(Vector3.FORWARD, nivel * 0.6 * delta)
	nave.basis = nave.basis.orthonormalized()
	var acel := ACEL * (2.2 if alvo_vel > velocidade and alvo_vel >= VEL_TURBO else 1.0)
	velocidade = move_toward(velocidade, alvo_vel, acel * delta)
	# gravidade dos buracos negros
	var g := Vector3.ZERO
	_prox_gravidade = 0.0
	for b in _buracos:
		g += b.aceleracao_em(nave.position)
		_prox_gravidade = maxf(_prox_gravidade, b.proximidade(nave.position))
		if b.dentro_do_horizonte(nave.position, 4.0) and not _resgatando:
			_resgatar()
	if ancora:
		g *= 0.35
	_deriva += g * delta
	_deriva *= exp(-0.4 * delta)
	nave.position += (-nave.basis.z * velocidade + _deriva) * delta
	_colisoes()
	_detectar_interacao()
	_animar_nave(delta)
	_atualizar_camera(delta)
	_atualizar_luz()
	_atualizar_hud(delta)
	if _modo_cabine:
		var contatos: Array = []
		var inv := nave.global_transform.affine_inverse()
		for a in _alvos:
			contatos.append([inv * Vector3(a["pos"]), "planeta" if a["tipo"] == "planeta" else "portal"])
		for b in _buracos:
			contatos.append([inv * b.position, "buraco"])
		var texto := "ALERTA GRAVITACIONAL" if _prox_gravidade > 0.05 else ""
		cabine.atualizar(delta, velocidade, VEL_TURBO, 1.0, 1.0 - _prox_gravidade, contatos, 9000.0, _entrada, _prox_gravidade, texto, "ÂNCORA" if ancora else "")


func _piloto_automatico() -> Array:
	var alvo: Dictionary = _alvos[_i_alvo]
	var pos: Vector3 = alvo["pos"]
	var parada := float(alvo["raio"]) * (1.6 if alvo["tipo"] == "planeta" else 0.0) + (60.0 if alvo["tipo"] == "rota" else 0.0)
	var ate := pos - nave.position
	var dist := ate.length() - parada
	# desvia de buracos negros próximos
	for b in _buracos:
		var db := nave.position - b.position
		if db.length() < b.raio_influencia * 1.1:
			ate += db.normalized() * (b.raio_influencia * 1.4 - db.length()) * 3.0
	var local := nave.basis.inverse() * ate.normalized()
	var entrada := Vector2(clampf(local.x * 2.5, -1.0, 1.0), clampf(local.y * 2.5, -1.0, 1.0))
	if local.z > 0.0:
		entrada.x = 1.0 if local.x >= 0.0 else -1.0
	var vel := clampf(dist * 0.45, 0.0, VEL_TURBO)
	if local.z > -0.7:
		vel = minf(vel, VEL_CRUZEIRO * 0.6)
	if dist < 30.0:
		_auto = false
		Game.sfx.tocar("checkpoint", -8.0, 0.0)
	return [Vector2(entrada.x, -entrada.y), vel]


func _colisoes() -> void:
	for id in GameData.PLANETAS:
		var d: Dictionary = GameData.PLANETAS[id]
		var c: Vector3 = d["pos"]
		var minimo := float(d["raio"]) * 1.06
		var v := nave.position - c
		if v.length() < minimo:
			nave.position = c + v.normalized() * minimo
			velocidade *= 0.6
			_deriva = Vector3.ZERO
	var vs := nave.position
	if vs.length() < RAIO_SOL * 1.5:
		nave.position = vs.normalized() * RAIO_SOL * 1.5
		velocidade *= 0.5


func _detectar_interacao() -> void:
	_interacao = {}
	for a in _alvos:
		var lim := float(a["raio"]) * 2.0 if a["tipo"] == "planeta" else DIST_PORTAL
		if nave.position.distance_to(a["pos"]) < lim:
			_interacao = a
			return


func _resgatar() -> void:
	_resgatando = true
	Game.sfx.tocar("explosao_grande", -4.0, 0.0)
	_mostrar_transmissao("RESGATE DE EMERGÊNCIA", "A nave cruzou o horizonte de eventos! O sistema de salto de emergência tirou você de lá por um triz e levou a X-1 de volta ao último planeta.")
	var flash := ColorRect.new()
	flash.color = Color(1, 1, 1, 0)
	UI.tela_cheia(flash)
	var camada := CanvasLayer.new()
	camada.layer = 60
	add_child(camada)
	camada.add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "color:a", 1.0, 0.35)
	tw.tween_callback(_posicionar_inicio)
	tw.tween_callback(func() -> void: _deriva = Vector3.ZERO)
	tw.tween_property(flash, "color:a", 0.0, 0.8)
	tw.tween_callback(camada.queue_free)
	tw.tween_callback(func() -> void: _resgatando = false)


func _animar_nave(delta: float) -> void:
	modelo.rotation.z = lerpf(modelo.rotation.z, -_giro.y * 0.35, 1.0 - exp(-4.0 * delta))
	var forca := 0.5 + velocidade / VEL_CRUZEIRO * 0.6
	for c in _chamas:
		var mi := c as MeshInstance3D
		var f := (0.85 + randf() * 0.3) * minf(forca, 2.2)
		mi.scale = Vector3(0.42, 1.6 * f, 0.42)
		mi.position.z = 2.76 + 0.8 * f


func _transform_camera_externa() -> Transform3D:
	var turbo := clampf((velocidade - VEL_CRUZEIRO) / (VEL_TURBO - VEL_CRUZEIRO), 0.0, 1.0)
	var pos := nave.transform * Vector3(0, 3.2 + turbo, 14.0 + turbo * 5.0)
	var t := Transform3D(Basis.IDENTITY, pos)
	return t.looking_at(nave.transform * Vector3(0, 1.2, -30.0), nave.basis.y)


func _atualizar_camera(delta: float) -> void:
	var turbo := clampf((velocidade - VEL_CRUZEIRO) / (VEL_TURBO - VEL_CRUZEIRO), 0.0, 1.0)
	if _modo_cabine:
		camera.global_transform = nave.global_transform * Transform3D(Basis.IDENTITY, OLHOS)
		camera.near = 0.05
		camera.fov = lerpf(camera.fov, 78.0 + turbo * 10.0, 1.0 - exp(-4.0 * delta))
		return
	camera.near = 0.3
	var alvo := _transform_camera_externa()
	var k := 1.0 - exp(-7.0 * delta)
	camera.global_transform = Transform3D(camera.global_basis.slerp(alvo.basis, k).orthonormalized(), camera.global_position.lerp(alvo.origin, k))
	camera.fov = lerpf(camera.fov, 70.0 + turbo * 14.0, 1.0 - exp(-4.0 * delta))


func _atualizar_luz() -> void:
	var d := nave.position
	if d.length() > 1.0:
		sol.basis = Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.FORWARD)


# -----------------------------------------------------------------------------
#  Entrada
# -----------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if _menu != null or _saindo:
		return
	if event.is_action_pressed("pausar"):
		_pausar()
	elif event.is_action_pressed("interagir") or event.is_action_pressed("atirar"):
		if _transmissao.visible and _transmissao_t > 0.6:
			_transmissao.visible = false
		elif _interacao_disponivel():
			_entrar()
	elif event.is_action_pressed("proximo_alvo"):
		_i_alvo = (_i_alvo + 1) % _alvos.size()
		Game.sfx.tocar("menu", -8.0, 0.0)
	elif event.is_action_pressed("piloto_auto"):
		_auto = not _auto
		Game.sfx.tocar("checkpoint" if _auto else "menu", -10.0, 0.0)
	elif event.is_action_pressed("camera"):
		_alternar_camera()


func _alternar_camera() -> void:
	_modo_cabine = not _modo_cabine
	modelo.visible = not _modo_cabine
	cabine.visible = _modo_cabine
	Game.sfx.tocar("menu", -8.0, 0.0)


func _entrar() -> void:
	var id: String = _interacao["id"]
	var fase := str(GameData.PLANETAS[id]["fase"]) if _interacao["tipo"] == "planeta" else str(GameData.ROTAS[id]["fase"])
	if _interacao["tipo"] == "planeta":
		Game.progresso["ultimo_local"] = id
	_saindo = true
	_auto = false
	Game.sfx.tocar("warp", -2.0, 0.0)
	await get_tree().create_timer(0.5).timeout
	Game.iniciar_fase(fase)


func _pausar() -> void:
	get_tree().paused = true
	_menu = MenuOverlay.new("PAUSA", "Mapa da Galáxia")
	_menu.ao_cancelar = _continuar
	add_child(_menu)
	_menu.botao("Continuar", _continuar)
	var c := _menu.botao("Câmera: " + ("Cabine" if _modo_cabine else "Externa"), Callable())
	c.pressed.connect(_ciclar_camera_botao.bind(c))
	var q := _menu.botao("Qualidade gráfica: " + Game.nome_qualidade(), Callable())
	q.pressed.connect(_ciclar_qualidade_botao.bind(q))
	_menu.botao("Voltar ao título", Game.ir_para_titulo)
	_menu.botao("Sair do jogo", get_tree().quit)


func _ciclar_camera_botao(b: Button) -> void:
	_alternar_camera()
	b.text = "Câmera: " + ("Cabine" if _modo_cabine else "Externa")


func _ciclar_qualidade_botao(b: Button) -> void:
	Game.ciclar_qualidade()
	b.text = "Qualidade gráfica: " + Game.nome_qualidade()


func _continuar() -> void:
	if _menu:
		_menu.fechar()
		_menu = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _ao_mudar_qualidade() -> void:
	Game.ajustar_ambiente(ambiente)
	sol.shadow_enabled = Game.sombras_ativas()

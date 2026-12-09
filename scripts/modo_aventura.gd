class_name ModoAventura
extends Node3D
## =============================================================================
##  MODO AVENTURA — VOO LIVRE NO ESPAÇO PROFUNDO (parte do simulador da TEG;
##  entra-se pela pausa do mapa da Aventura). Tudo de dentro da cabine da X-1.
##  Espaço infinito gerado por setores (sempre o mesmo para as mesmas
##  coordenadas), com "origem flutuante" para manter a precisão em qualquer
##  distância. Sobreviva a ondas de caças robóticos, campos de asteroides e
##  buracos negros; colete energia e bata o recorde.
## =============================================================================

const TAM_SETOR := 600.0
const RAIO_SETORES_XZ := 2
const RAIO_SETORES_Y := 1
const VEL_CRUZEIRO := 80.0
const VEL_TURBO := 220.0
const VEL_FREIO := 10.0
const ACEL := 120.0
## olhos do piloto: vêm do perfil de cabine da nave (Cabine.PERFIS)
var olhos_cabine: Vector3 = Cabine.olhos()
const ESCUDO_MAX := 100.0
const RAIO_NAVE := 2.6
const VEL_LASER := 750.0
const ALCANCE_RADAR := 1200.0
const OFFSET_PLANETA := Vector3(-6500, 1800, -9500)
## Itens soltos no mundo (não pertencem a nenhum setor).
const SETOR_SOLTO := Vector3i(-999999, -999999, -999999)

const INIMIGOS_AV := {
	"drone": {"hp": 3.0, "raio": 2.0, "pontos": 100, "vel": 105.0, "tiro": 2.6},
	"caca": {"hp": 6.0, "raio": 2.8, "pontos": 220, "vel": 120.0, "tiro": 1.6},
	"sentinela": {"hp": 8.0, "raio": 2.6, "pontos": 260, "vel": 90.0, "tiro": 1.2},
}


class InimigoAv extends Node3D:
	var tipo := "drone"
	var hp := 3.0
	var raio := 2.0
	var pontos := 100
	var vel := Vector3.ZERO
	var vel_max := 100.0
	var intervalo := 2.0
	var cd := 2.0
	var desvio := Vector3.ZERO
	var t_desvio := 0.0
	var visual: Node3D
	var t := 0.0


class TiroAv:
	var no: MeshInstance3D
	var vel: Vector3
	var vida: float
	var dano: float
	var do_jogador: bool


var nave: Node3D
var cabine: Cabine
var camera: Camera3D
var mundo: Node3D
var sol: DirectionalLight3D
var ambiente: Environment
var planeta_fundo: Planeta

var velocidade := VEL_CRUZEIRO
var escudo := ESCUDO_MAX
## Nave do piloto (hangar do jogo salvo mais recente): peças valem aqui.
var escudo_max := ESCUDO_MAX
var _dano_mult := 1.0
var _reducao := 0.0
var _regen_escudo := 0.0
## A mira (uma só), lá fora no ponto onde os dois canhões convergem.
const DIST_MIRA_AV := 110.0
var _mira: MeshInstance3D
var _mat_mira: ShaderMaterial
var _trava_mira := 0.0
var energia := 100.0
var pontos := 0
var abates := 0
var tempo := 0.0
var nivel := 1
var onda := 0
var vivo := true

var _origem := Vector3i.ZERO
var _setor_atual := Vector3i(999999, 0, 0)
var _setores: Dictionary = {}
var _destruidos: Dictionary = {}
var _asteroides: Array = []
var _proximos: Array = []
var _itens: Array = []
var _buracos: Array[BuracoNegro] = []
var _inimigos: Array[InimigoAv] = []
var _tiros: Array[TiroAv] = []
var _deriva := Vector3.ZERO
var _giro := Vector3.ZERO
var _entrada := Vector2.ZERO
var _cd_tiro := 0.0
var _lado_tiro := 1.0
var _cd_onda := 6.0
var _estabilizador := 0.0
var _invul := 0.0
var _tremor := 0.0
var _prox_gravidade := 0.0
var _menu: MenuOverlay = null
var _mat_rocha: ShaderMaterial
var _mat_rocha_rica: ShaderMaterial
var _pontos_seg := 0.0

var _lbl_pontos: Label
var _lbl_info: Label
var _lbl_aviso: Label
var _lbl_dica: Label
var _mat_dano: ShaderMaterial
var _mat_grav: ShaderMaterial
var _mat_vel: ShaderMaterial
var _marcas: Array[Line2D] = []
var _aviso_t := 0.0
var _dano_vis := 0.0


func _ready() -> void:
	_criar_ambiente()
	mundo = Node3D.new()
	mundo.name = "Mundo"
	add_child(mundo)
	_mat_rocha = Shaders.material("rocha", {"cor_a": Color(0.4, 0.37, 0.35), "cor_b": Color(0.13, 0.12, 0.11), "escala": 0.45, "metalico": 0.7})
	_mat_rocha_rica = Shaders.material("rocha", {"cor_a": Color(0.36, 0.3, 0.3), "cor_b": Color(0.1, 0.08, 0.09), "escala": 0.45, "cor_veios": Color(0.3, 0.9, 1.0), "veios": 2.5, "metalico": 0.5})
	_aplicar_hangar()
	_criar_nave()
	_criar_mira()
	_criar_hud()
	_atualizar_setores()
	Game.sfx.tocar_ambiente("espaco")
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Game.qualidade_mudou.connect(_ao_mudar_qualidade)
	_aviso("MODO AVENTURA — sobreviva o máximo que puder!", UI.COR_PRIMARIA, 4.0)


func _criar_ambiente() -> void:
	var we := WorldEnvironment.new()
	ambiente = Environment.new()
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_espaco", {
		"cor_nebula_a": Color(0.2, 0.35, 0.75), "cor_nebula_b": Color(0.7, 0.15, 0.45),
		"intensidade_nebula": 1.2, "semente": Vector3(11.0, 2.0, 6.0), "mostrar_sol": 1.0,
		"eixo_galaxia": Vector3(-0.3, 1.0, 0.5),
	})
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.ambient_light_color = Color(0.25, 0.28, 0.42)
	ambiente.ambient_light_energy = 0.55
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.tonemap_mode = Environment.TONE_MAPPER_AGX
	ambiente.glow_enabled = true
	ambiente.glow_intensity = 1.0
	ambiente.glow_bloom = 0.1
	ambiente.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	we.environment = ambiente
	add_child(we)
	Game.ajustar_ambiente(ambiente)
	sol = DirectionalLight3D.new()
	sol.light_color = Color(1.0, 0.92, 0.82)
	sol.light_energy = 1.9
	sol.rotation_degrees = Vector3(-28, -35, 0)
	sol.shadow_enabled = Game.sombras_ativas()
	sol.directional_shadow_max_distance = 40.0
	add_child(sol)
	planeta_fundo = Planeta.new()
	# ao fundo, o último mundo visitado no simulador
	var ultimo := str(Game.geral.get("aventura_local", "neridia"))
	planeta_fundo.id = ultimo if GameData.PLANETAS.has(ultimo) else "neridia"
	planeta_fundo.raio = 2600.0
	planeta_fundo.segmentos = 128
	planeta_fundo.velocidade_rotacao = 0.004
	add_child(planeta_fundo)
	planeta_fundo.definir_sol(sol.global_transform.basis.z)


func _criar_nave() -> void:
	nave = Node3D.new()
	nave.name = "X1"
	add_child(nave)
	cabine = Cabine.new()
	cabine.position = olhos_cabine
	nave.add_child(cabine)
	camera = Camera3D.new()
	camera.position = olhos_cabine
	camera.fov = 80.0
	camera.near = 0.05
	camera.far = 16000.0
	nave.add_child(camera)
	camera.make_current()
	# luz interna suave da cabine
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.4, 0.7, 1.0)
	luz.light_energy = 0.35
	luz.omni_range = 2.0
	luz.position = olhos_cabine + Vector3(0, -0.2, -0.5)
	luz.shadow_enabled = false
	nave.add_child(luz)


func _aplicar_hangar() -> void:
	var cfg := Inventario.config_nave()
	escudo_max = float(cfg["escudo_max"])
	escudo = escudo_max
	_dano_mult = float(cfg["dano_mult"])
	_reducao = float(cfg["reducao_dano"])
	_regen_escudo = float(cfg["regen_escudo"])


func _criar_mira() -> void:
	_mat_mira = Shaders.material("mira", {"cor": Color(0.35, 1.0, 0.6, 0.95)})
	_mira = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	_mira.mesh = q
	_mira.material_override = _mat_mira
	_mira.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mira.extra_cull_margin = 4.0
	add_child(_mira)


func _atualizar_mira() -> void:
	var olhos := nave.global_transform * olhos_cabine
	var frente := -nave.global_transform.basis.z
	var p := olhos + frente * DIST_MIRA_AV
	_mira.global_position = p
	_mira.scale = Vector3.ONE * DIST_MIRA_AV * NaveJogador.MIRA_TELA
	# trava (vermelha) com um inimigo na linha de tiro
	var trava := 0.0
	for ie in _inimigos:
		if not is_instance_valid(ie):
			continue
		var v := ie.global_position - olhos
		var t := v.dot(frente)
		if t > 10.0 and t < 600.0 and (v - frente * t).length() < ie.raio + 1.5 + t * 0.03:
			trava = 1.0
			break
	_trava_mira = move_toward(_trava_mira, trava, 0.12)
	_mat_mira.set_shader_parameter("trava", _trava_mira)
	_mira.visible = vivo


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
	_mat_grav = Shaders.material("vinheta", {"cor": Color(0.55, 0.2, 1.0), "intensidade": 0.0})
	var vg := ColorRect.new()
	UI.tela_cheia(vg)
	vg.material = _mat_grav
	raiz.add_child(vg)
	_mat_dano = Shaders.material("vinheta", {"cor": Color(1.0, 0.08, 0.05), "intensidade": 0.0})
	var vd := ColorRect.new()
	UI.tela_cheia(vd)
	vd.material = _mat_dano
	raiz.add_child(vd)
	var topo := VBoxContainer.new()
	topo.set_anchors_preset(Control.PRESET_CENTER_TOP)
	topo.position = Vector2(-300, 16)
	topo.custom_minimum_size = Vector2(600, 0)
	raiz.add_child(topo)
	_lbl_pontos = UI.rotulo("0", 40, Color.WHITE, 7)
	_lbl_pontos.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	topo.add_child(_lbl_pontos)
	_lbl_info = UI.rotulo("", 18, UI.COR_APAGADA, 4)
	_lbl_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	topo.add_child(_lbl_info)
	_lbl_aviso = UI.rotulo("", 34, UI.COR_DESTAQUE, 7)
	_lbl_aviso.set_anchors_preset(Control.PRESET_CENTER)
	_lbl_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_aviso.position = Vector2(-600, -170)
	_lbl_aviso.size = Vector2(1200, 60)
	raiz.add_child(_lbl_aviso)
	_lbl_dica = UI.rotulo("Analógico: pilotar   A: atirar   RT: turbo   LT: freio   LB/RB: girar   Start: pausa", 17, UI.COR_APAGADA, 4)
	_lbl_dica.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_lbl_dica.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_dica.position = Vector2(-600, -44)
	_lbl_dica.size = Vector2(1200, 30)
	raiz.add_child(_lbl_dica)
	for i in 16:
		var l := Line2D.new()
		var s := 18.0
		l.points = PackedVector2Array([Vector2(-s, -s * 0.5), Vector2(-s, -s), Vector2(-s * 0.5, -s), Vector2(s * 0.5, -s), Vector2(s, -s), Vector2(s, -s * 0.5), Vector2(s, s * 0.5), Vector2(s, s), Vector2(s * 0.5, s), Vector2(-s * 0.5, s), Vector2(-s, s), Vector2(-s, s * 0.5)])
		l.width = 2.0
		l.default_color = Color(1.0, 0.3, 0.2, 0.85)
		l.visible = false
		camada.add_child(l)
		_marcas.append(l)


func _aviso(msg: String, cor: Color = UI.COR_DESTAQUE, dur: float = 2.5) -> void:
	_lbl_aviso.text = msg
	_lbl_aviso.label_settings.font_color = cor
	_lbl_aviso.modulate.a = 1.0
	_aviso_t = dur


# -----------------------------------------------------------------------------
#  Setores do espaço infinito
# -----------------------------------------------------------------------------
func _setor_de(p: Vector3) -> Vector3i:
	return _origem + Vector3i(floori(p.x / TAM_SETOR), floori(p.y / TAM_SETOR), floori(p.z / TAM_SETOR))


func _atualizar_setores() -> void:
	var s := _setor_de(nave.position)
	if s == _setor_atual:
		return
	_setor_atual = s
	var queridos := {}
	for x in range(-RAIO_SETORES_XZ, RAIO_SETORES_XZ + 1):
		for y in range(-RAIO_SETORES_Y, RAIO_SETORES_Y + 1):
			for z in range(-RAIO_SETORES_XZ, RAIO_SETORES_XZ + 1):
				queridos[s + Vector3i(x, y, z)] = true
	for k in _setores.keys():
		if not queridos.has(k):
			_descarregar_setor(k)
	for k in queridos:
		if not _setores.has(k):
			_gerar_setor(k)


func _descarregar_setor(chave: Vector3i) -> void:
	var raiz: Node3D = _setores[chave]
	_setores.erase(chave)
	var resto: Array = []
	for a in _asteroides:
		if a["setor"] != chave:
			resto.append(a)
	_asteroides = resto
	var itens: Array = []
	for it in _itens:
		if it["setor"] != chave:
			itens.append(it)
	_itens = itens
	for i in range(_buracos.size() - 1, -1, -1):
		if _buracos[i].get_meta("setor", Vector3i.ZERO) == chave:
			_buracos.remove_at(i)
	raiz.queue_free()


func _gerar_setor(chave: Vector3i) -> void:
	var raiz := Node3D.new()
	raiz.position = Vector3(chave - _origem) * TAM_SETOR
	mundo.add_child(raiz)
	_setores[chave] = raiz
	var r := RandomNumberGenerator.new()
	r.seed = hash(chave) ^ 0x5EED
	var inicio := chave == Vector3i.ZERO
	var dens := Game.densidade()
	# asteroides (às vezes um campo denso)
	var n := r.randi_range(1, 5)
	if r.randf() < 0.22:
		n += int(r.randi_range(10, 22) * dens)
	var centro := Vector3(r.randf(), r.randf(), r.randf()) * TAM_SETOR
	for i in n:
		var id := "%s#a%d" % [chave, i]
		var pos := centro + Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)) * TAM_SETOR * 0.45
		var s := r.randf_range(4.0, 26.0) if r.randf() < 0.8 else r.randf_range(30.0, 70.0)
		var rico := r.randf() < 0.12
		if _destruidos.has(id):
			continue
		if inicio and (Vector3(chave - _origem) * TAM_SETOR + pos).length() < 160.0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = Modelos.malha_rocha(r.randi() % 5)
		mi.material_override = _mat_rocha_rica if rico else _mat_rocha
		mi.position = pos
		mi.rotation = Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)
		mi.scale = Vector3(s, s * r.randf_range(0.6, 1.0), s * r.randf_range(0.8, 1.2))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if s > 20.0 and Game.sombras_ativas() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		raiz.add_child(mi)
		var vida := 3.0 + s * 0.4 if s < 30.0 else -1.0
		_asteroides.append({"no": mi, "raio": s * 0.82, "hp": vida, "pontos": 300 if rico else int(20 + s * 3.0), "rico": rico, "id": id, "setor": chave})
	# buraco negro raro
	if not inicio and r.randf() < 0.07:
		var b := BuracoNegro.new()
		b.raio_horizonte = r.randf_range(8.0, 14.0)
		b.raio_influencia = b.raio_horizonte * 16.0
		b.aceleracao_escape = 130.0
		b.position = Vector3(0.5, 0.5, 0.5) * TAM_SETOR
		b.set_meta("setor", chave)
		raiz.add_child(b)
		_buracos.append(b)
		# um estabilizador por perto
		_criar_item(raiz, b.position + Vector3(b.raio_influencia * 1.6, 0, 0), "gravidade", "%s#g" % [chave], chave)
	# itens
	if r.randf() < 0.35:
		var tipos := ["escudo", "energia", "cristal", "cristal"]
		var t: String = tipos[r.randi() % tipos.size()]
		_criar_item(raiz, Vector3(r.randf(), r.randf(), r.randf()) * TAM_SETOR, t, "%s#i" % [chave], chave)
	# nuvem de gás distante
	if r.randf() < 0.1:
		var q := MeshInstance3D.new()
		q.mesh = Modelos.quad()
		var cores := [Color(0.3, 0.4, 1.0), Color(0.9, 0.2, 0.5), Color(0.2, 0.8, 0.7)]
		q.material_override = Modelos.shader_mat("nuvem_nebulosa", {"cor": cores[r.randi() % cores.size()], "intensidade": 0.45})
		var s := r.randf_range(200.0, 420.0)
		q.scale = Vector3(s, s * 0.7, 1.0)
		q.position = Vector3(r.randf(), r.randf(), r.randf()) * TAM_SETOR
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		raiz.add_child(q)


func _criar_item(pai: Node3D, pos: Vector3, tipo: String, id: String, chave: Vector3i) -> void:
	if _destruidos.has(id):
		return
	var vis: Node3D
	match tipo:
		"escudo":
			vis = Modelos.item("escudo")
		"energia":
			vis = Modelos.item("laser")
		"gravidade":
			vis = Node3D.new()
			Modelos.parte(vis, Modelos.esfera(20), Modelos.mat(Color(0.02, 0.02, 0.03), 0.9, 0.2), Vector3.ZERO, Vector3.ZERO, Vector3.ONE)
			Modelos.parte(vis, Modelos.toro(0.1), Modelos.brilho(Color(0.7, 0.4, 1.0), 4.0), Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 2.0)
			Modelos.parte(vis, Modelos.toro(0.1), Modelos.brilho(Color(0.4, 0.9, 1.0), 4.0), Vector3.ZERO, Vector3(0, 0, 90), Vector3.ONE * 2.4)
		_:
			vis = Modelos.criar("cristal")
	vis.scale = Vector3.ONE * 2.2
	vis.position = pos
	pai.add_child(vis)
	Modelos.desligar_sombras(vis)
	_itens.append({"no": vis, "tipo": tipo, "id": id, "setor": chave})


## Origem flutuante: quando a nave se afasta, o mundo inteiro é deslocado
## por um número inteiro de setores e a nave volta para perto de (0,0,0).
func _origem_flutuante() -> void:
	var p := nave.position
	if absf(p.x) < TAM_SETOR * 1.5 and absf(p.y) < TAM_SETOR * 1.5 and absf(p.z) < TAM_SETOR * 1.5:
		return
	var passo := Vector3i(roundi(p.x / TAM_SETOR), roundi(p.y / TAM_SETOR), roundi(p.z / TAM_SETOR))
	var desloc := Vector3(passo) * TAM_SETOR
	_origem += passo
	nave.position -= desloc
	for c in mundo.get_children():
		(c as Node3D).position -= desloc
	for t in _tiros:
		t.no.position -= desloc


# -----------------------------------------------------------------------------
#  Laço principal
# -----------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if not vivo:
		_atualizar_tiros(delta)
		_atualizar_inimigos(delta)
		return
	tempo += delta
	nivel = 1 + int(tempo / 70.0)
	_pontos_seg += delta * 10.0 * nivel
	if _pontos_seg >= 1.0:
		pontos += int(_pontos_seg)
		_pontos_seg -= floorf(_pontos_seg)
	_pilotar(delta)
	_origem_flutuante()
	_atualizar_setores()
	_atirar(delta)
	_atualizar_mira()
	if _regen_escudo > 0.0:
		escudo = minf(escudo_max, escudo + _regen_escudo * delta)
	_atualizar_tiros(delta)
	_atualizar_inimigos(delta)
	_atualizar_itens(delta)
	_colisoes_asteroides()
	_ondas(delta)
	_atualizar_interface(delta)
	planeta_fundo.position = nave.position + OFFSET_PLANETA


func _pilotar(delta: float) -> void:
	var entrada := Input.get_vector("mover_esquerda", "mover_direita", "mover_cima", "mover_baixo")
	if bool(Game.config["inverter_y"]):
		entrada.y = -entrada.y
	if Game.args.has("auto"):
		entrada = Vector2(sin(tempo * 0.4) * 0.5, cos(tempo * 0.3) * 0.3)
	_entrada = entrada
	var rolagem := Input.get_axis("girar_esquerda", "girar_direita")
	var alvo_giro := Vector3(-entrada.y * 1.25, -entrada.x * 1.2, -rolagem * 2.2)
	_giro = _giro.lerp(alvo_giro, 1.0 - exp(-5.0 * delta))
	nave.rotate_object_local(Vector3.RIGHT, _giro.x * delta)
	nave.rotate_object_local(Vector3.UP, _giro.y * delta)
	nave.rotate_object_local(Vector3.FORWARD, -_giro.z * delta)
	nave.basis = nave.basis.orthonormalized()
	var alvo_vel := VEL_CRUZEIRO
	if Input.is_action_pressed("turbo") and energia > 1.0:
		alvo_vel = VEL_TURBO
		energia = maxf(0.0, energia - 20.0 * delta)
	else:
		energia = minf(100.0, energia + 9.0 * delta)
		if Input.is_action_pressed("freio"):
			alvo_vel = VEL_FREIO
	velocidade = move_toward(velocidade, alvo_vel, ACEL * delta)
	# buracos negros
	_estabilizador = maxf(0.0, _estabilizador - delta)
	_prox_gravidade = 0.0
	var g := Vector3.ZERO
	for b in _buracos:
		if not is_instance_valid(b):
			continue
		_prox_gravidade = maxf(_prox_gravidade, b.proximidade(nave.position))
		if _estabilizador <= 0.0:
			g += b.aceleracao_em(nave.position)
			if b.dentro_do_horizonte(nave.position, 1.0):
				_aviso("ENGOLIDO PELO BURACO NEGRO", Color(0.8, 0.5, 1.0), 3.0)
				_morrer()
				return
	_deriva += g * delta
	_deriva *= exp(-0.5 * delta)
	nave.position += (-nave.basis.z * velocidade + _deriva) * delta
	_tremor = maxf(_tremor - delta * 2.0, _prox_gravidade * 0.25 if _estabilizador <= 0.0 else 0.0)
	_invul = maxf(0.0, _invul - delta)


func _atirar(delta: float) -> void:
	_cd_tiro -= delta
	var disparar := Input.is_action_pressed("atirar") or Game.args.has("auto")
	if not disparar or _cd_tiro > 0.0:
		return
	_cd_tiro = 0.11
	_lado_tiro = -_lado_tiro
	var origem := nave.global_transform * Vector3(2.7 * _lado_tiro, -0.4, -1.5)
	var foco := nave.global_transform * (olhos_cabine + Vector3(0, 0, -DIST_MIRA_AV))
	var dir := (foco - origem).normalized()
	_criar_tiro(origem, dir * (VEL_LASER + velocidade), _dano_mult, true)
	Game.sfx.tocar("laser", -12.0, 0.08)


func _criar_tiro(pos: Vector3, vel: Vector3, dano: float, do_jogador: bool) -> void:
	var t := TiroAv.new()
	t.vel = vel
	t.dano = dano
	t.do_jogador = do_jogador
	t.vida = 1.6 if do_jogador else 5.0
	t.no = MeshInstance3D.new()
	t.no.mesh = Projeteis._malha("laser" if do_jogador else "bola")
	t.no.material_override = Projeteis._material("laser" if do_jogador else "bola_roxa")
	t.no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(t.no)
	t.no.position = pos
	if do_jogador:
		var d := vel.normalized()
		var cima := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
		t.no.basis = Basis.looking_at(d, cima) * Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(1.6, 4.0, 1.6))
	else:
		t.no.scale = Vector3.ONE * 1.6
	_tiros.append(t)


func _segmento_esfera(a: Vector3, b: Vector3, c: Vector3, r: float) -> bool:
	var ab := b - a
	var k := clampf((c - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return (a + ab * k).distance_squared_to(c) < r * r


func _atualizar_tiros(delta: float) -> void:
	_proximos.clear()
	for a in _asteroides:
		if is_instance_valid(a["no"]) and (a["no"] as Node3D).global_position.distance_to(nave.position) < 1300.0:
			_proximos.append(a)
	for i in range(_tiros.size() - 1, -1, -1):
		var t := _tiros[i]
		t.vida -= delta
		var de := t.no.position
		var para := de + t.vel * delta
		var acertou := false
		if t.do_jogador:
			for e in _inimigos:
				if e.hp > 0.0 and _segmento_esfera(de, para, e.global_position, e.raio + 0.6):
					_ferir_inimigo(e, t.dano, para)
					acertou = true
					break
		elif vivo and _segmento_esfera(de, para, nave.global_position, RAIO_NAVE):
			_receber_dano(t.dano)
			acertou = true
		if not acertou:
			for a in _proximos:
				var no: Node3D = a["no"]
				if is_instance_valid(no) and _segmento_esfera(de, para, no.global_position, float(a["raio"])):
					acertou = true
					if t.do_jogador:
						_ferir_asteroide(a, t.dano, para)
					else:
						Efeitos.faisca(mundo, para, Color(1.0, 0.5, 0.2))
					break
		if acertou or t.vida <= 0.0:
			t.no.queue_free()
			_tiros.remove_at(i)
			continue
		t.no.position = para


func _ferir_inimigo(e: InimigoAv, dano: float, ponto: Vector3) -> void:
	e.hp -= dano
	Efeitos.faisca(mundo, ponto, Color(0.5, 1.0, 0.7))
	if e.hp <= 0.0:
		pontos += e.pontos * nivel
		abates += 1
		Efeitos.explosao(mundo, e.global_position, e.raio * 1.4, "")
		Game.sfx.tocar("explosao", -2.0, 0.15)
		if randf() < 0.2:
			_criar_item(mundo, e.position, ["escudo", "energia", "cristal"][randi() % 3], "x%d" % randi(), SETOR_SOLTO)
		_inimigos.erase(e)
		e.queue_free()
	else:
		Game.sfx.tocar("impacto", -10.0, 0.2)


func _ferir_asteroide(a: Dictionary, dano: float, ponto: Vector3) -> void:
	Efeitos.faisca(mundo, ponto, Color(1.0, 0.8, 0.5))
	if float(a["hp"]) < 0.0:
		return
	a["hp"] = float(a["hp"]) - dano
	if float(a["hp"]) <= 0.0:
		var no: Node3D = a["no"]
		var s := no.scale.x
		Efeitos.explosao(mundo, no.global_position, clampf(s * 0.35, 2.0, 7.0), "")
		Game.sfx.tocar("explosao", -4.0, 0.2)
		pontos += int(a["pontos"])
		_destruidos[a["id"]] = true
		if bool(a["rico"]):
			_criar_item(mundo, mundo.to_local(no.global_position), "cristal", str(a["id"]) + "c", SETOR_SOLTO)
		_asteroides.erase(a)
		no.queue_free()


func _receber_dano(qtd: float) -> void:
	if _invul > 0.0 or not vivo or Game.args.has("invencivel"):
		return
	escudo -= qtd * (1.0 - _reducao)
	_invul = 0.35
	_dano_vis = 1.0
	_tremor = maxf(_tremor, 0.8)
	Game.sfx.tocar("dano", -2.0, 0.1)
	if escudo <= 0.0:
		_morrer()


func _colisoes_asteroides() -> void:
	for a in _proximos:
		var no: Node3D = a["no"]
		if not is_instance_valid(no):
			continue
		var d := nave.position - no.global_position
		var lim := float(a["raio"]) + RAIO_NAVE
		if d.length() < lim:
			var n := d.normalized()
			nave.position = no.global_position + n * lim
			_deriva += n * 30.0
			velocidade *= 0.35
			_receber_dano(18.0)
			Efeitos.faisca(mundo, nave.position - n * RAIO_NAVE, Color(1.0, 0.7, 0.4))


func _atualizar_itens(delta: float) -> void:
	for i in range(_itens.size() - 1, -1, -1):
		var it: Dictionary = _itens[i]
		var no: Node3D = it["no"]
		if not is_instance_valid(no):
			_itens.remove_at(i)
			continue
		no.rotate_y(delta * 1.8)
		var d := nave.position - no.global_position
		var dist := d.length()
		if dist < 45.0:
			no.global_position += d.normalized() * minf(dist, (60.0 + velocidade) * delta)
		if dist < 6.0:
			_coletar(it)
			_destruidos[it["id"]] = true
			no.queue_free()
			_itens.remove_at(i)


func _coletar(it: Dictionary) -> void:
	match str(it["tipo"]):
		"escudo":
			escudo = minf(escudo_max, escudo + 35.0)
			_aviso("ESCUDO +35", UI.COR_SUCESSO, 1.5)
		"energia":
			energia = 100.0
			_aviso("TURBO RECARREGADO", UI.COR_DESTAQUE, 1.5)
		"gravidade":
			_estabilizador = 15.0
			_aviso("ESTABILIZADOR GRAVITACIONAL (15 s)", Color(0.8, 0.6, 1.0), 2.0)
		_:
			pontos += 250 * nivel
			_aviso("CRISTAL +%d" % (250 * nivel), Color(1.0, 0.5, 0.9), 1.5)
	Game.sfx.tocar("item", -4.0, 0.0)


# -----------------------------------------------------------------------------
#  Inimigos
# -----------------------------------------------------------------------------
func _ondas(delta: float) -> void:
	_cd_onda -= delta
	if _cd_onda > 0.0 or _inimigos.size() > 3 + nivel:
		return
	onda += 1
	_cd_onda = clampf(26.0 - nivel * 2.0, 11.0, 26.0)
	var n := mini(2 + onda / 2, 10)
	for i in n:
		var tipo := "drone"
		var s := randf()
		if onda >= 2 and s < 0.45:
			tipo = "caca"
		if onda >= 3 and s > 0.8:
			tipo = "sentinela"
		var dir := (-nave.basis.z + Vector3(randf_range(-0.9, 0.9), randf_range(-0.5, 0.5), randf_range(-0.9, 0.9))).normalized()
		_criar_inimigo(tipo, nave.position + dir * randf_range(650.0, 900.0))
	_aviso("ONDA %d — %d CONTATOS HOSTIS" % [onda, n], UI.COR_PERIGO, 2.5)
	Game.sfx.tocar("alerta", -6.0, 0.0)


func _criar_inimigo(tipo: String, pos: Vector3) -> void:
	var d: Dictionary = INIMIGOS_AV[tipo]
	var e := InimigoAv.new()
	e.tipo = tipo
	e.hp = float(d["hp"]) * (1.0 + (nivel - 1) * 0.15)
	e.raio = float(d["raio"])
	e.pontos = int(d["pontos"])
	e.vel_max = float(d["vel"]) + nivel * 6.0
	e.intervalo = maxf(0.6, float(d["tiro"]) - nivel * 0.08)
	e.cd = randf_range(1.5, 3.5)
	e.visual = Modelos.criar(tipo)
	e.add_child(e.visual)
	e.position = pos
	e.desvio = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(40.0, 120.0)
	mundo.add_child(e)
	e.look_at_from_position(pos, nave.position, Vector3.UP)
	_inimigos.append(e)


func _atualizar_inimigos(delta: float) -> void:
	for e in _inimigos:
		e.t += delta
		e.t_desvio -= delta
		if e.t_desvio <= 0.0:
			e.t_desvio = randf_range(2.5, 5.0)
			e.desvio = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(30.0, 140.0)
		var alvo := nave.position + (-nave.basis.z * 70.0) + e.desvio
		var para_jog := nave.position - e.global_position
		var dist := para_jog.length()
		if dist < 40.0:
			# arremete para não bater
			alvo = e.global_position - para_jog.normalized() * 200.0 + e.desvio
		var desejo := (alvo - e.global_position).normalized() * e.vel_max
		e.vel = e.vel.lerp(desejo, 1.0 - exp(-1.4 * delta))
		if not vivo:
			e.vel = e.vel.lerp(-para_jog.normalized() * e.vel_max, 1.0 - exp(-0.8 * delta))
		e.position += e.vel * delta
		if e.vel.length() > 1.0:
			var b := Basis.looking_at(e.vel.normalized(), Vector3.UP if absf(e.vel.normalized().y) < 0.97 else Vector3.RIGHT)
			e.basis = e.basis.slerp(b, 1.0 - exp(-4.0 * delta)).orthonormalized()
		var rotor: Node3D = (e.visual.get_meta("anim_rotor_z") if e.visual.has_meta("anim_rotor_z") else null)
		if rotor:
			rotor.rotate_z(delta * 3.0)
		# tiro
		e.cd -= delta
		if vivo and e.cd <= 0.0 and dist < 520.0:
			var frente := -e.global_basis.z
			if frente.dot(para_jog / dist) > 0.82:
				e.cd = e.intervalo * randf_range(0.8, 1.3)
				var vel_t := 260.0
				var previsto := nave.position + (-nave.basis.z * velocidade + _deriva) * (dist / vel_t) * 0.85
				var origem := e.global_position + frente * (e.raio + 1.0)
				_criar_tiro(origem, (previsto - origem).normalized() * vel_t, 7.0 + nivel, false)
				Game.sfx.tocar("laser_inimigo", -14.0)
		# colisão com a nave
		if vivo and dist < e.raio + RAIO_NAVE:
			_receber_dano(25.0)
			e.hp = 0.0
		if e.hp <= 0.0 and is_instance_valid(e):
			Efeitos.explosao(mundo, e.global_position, e.raio * 1.4, "")
			e.queue_free()
	for i in range(_inimigos.size() - 1, -1, -1):
		var e := _inimigos[i]
		if not is_instance_valid(e) or e.is_queued_for_deletion() or e.global_position.distance_to(nave.position) > 2600.0:
			if is_instance_valid(e) and not e.is_queued_for_deletion():
				e.queue_free()
			_inimigos.remove_at(i)


# -----------------------------------------------------------------------------
#  Interface / cabine
# -----------------------------------------------------------------------------
func _atualizar_interface(delta: float) -> void:
	_lbl_pontos.text = str(pontos)
	var mm := int(tempo) / 60
	var ss := int(tempo) % 60
	var rec := Game.recorde("aventura")
	_lbl_info.text = "ONDA %d  •  NÍVEL %d  •  %02d:%02d  •  ABATES %d  •  RECORDE %d" % [onda, nivel, mm, ss, abates, maxi(rec, pontos)]
	if _aviso_t > 0.0:
		_aviso_t -= delta
		_lbl_aviso.modulate.a = clampf(_aviso_t * 2.0, 0.0, 1.0)
	_lbl_dica.modulate.a = clampf(1.0 - (tempo - 12.0) * 0.5, 0.0, 1.0)
	_dano_vis = maxf(0.0, _dano_vis - delta * 2.0)
	var critico := 0.35 * (1.0 - escudo / 40.0) if escudo < 40.0 else 0.0
	_mat_dano.set_shader_parameter("intensidade", _dano_vis * 1.4 + critico * (0.6 + 0.4 * sin(tempo * 6.0)))
	_mat_grav.set_shader_parameter("intensidade", _prox_gravidade * 1.3 if _estabilizador <= 0.0 else 0.0)
	_mat_vel.set_shader_parameter("intensidade", clampf((velocidade - VEL_CRUZEIRO) / (VEL_TURBO - VEL_CRUZEIRO), 0.0, 1.0) * 0.75)
	camera.fov = lerpf(camera.fov, Cabine.fov() + clampf((velocidade - VEL_CRUZEIRO) / (VEL_TURBO - VEL_CRUZEIRO), 0.0, 1.0) * 12.0, 1.0 - exp(-3.0 * delta))
	if _tremor > 0.0:
		camera.h_offset = randf_range(-1.0, 1.0) * _tremor * 0.02
		camera.v_offset = randf_range(-1.0, 1.0) * _tremor * 0.02
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
	# marcadores de inimigos na tela
	var n := 0
	for e in _inimigos:
		if n >= _marcas.size():
			break
		if camera.is_position_behind(e.global_position):
			continue
		var p := camera.unproject_position(e.global_position)
		var m := _marcas[n]
		m.visible = true
		m.position = p
		var dist := e.global_position.distance_to(nave.position)
		m.scale = Vector2.ONE * clampf(300.0 / maxf(dist, 1.0), 0.6, 2.0)
		n += 1
	for i in range(n, _marcas.size()):
		_marcas[i].visible = false
	# cabine
	var contatos: Array = []
	var inv := nave.global_transform.affine_inverse()
	for e in _inimigos:
		contatos.append([inv * e.global_position, "inimigo"])
	for it in _itens:
		if is_instance_valid(it["no"]):
			var p: Vector3 = (it["no"] as Node3D).global_position
			if p.distance_to(nave.position) < ALCANCE_RADAR * 1.5:
				contatos.append([inv * p, "item"])
	for b in _buracos:
		if is_instance_valid(b):
			contatos.append([inv * b.global_position, "buraco"])
	var alerta := 0.0
	var texto := ""
	if _prox_gravidade > 0.05 and _estabilizador <= 0.0:
		alerta = _prox_gravidade
		texto = "ALERTA GRAVITACIONAL"
	elif escudo < 30.0:
		alerta = 0.6
		texto = "ESCUDO CRÍTICO"
	var status := "ESTAB. %ds" % int(ceil(_estabilizador)) if _estabilizador > 0.0 else ""
	cabine.atualizar(delta, velocidade, VEL_TURBO, escudo / escudo_max, energia / 100.0, contatos, ALCANCE_RADAR, _entrada, alerta, texto, status)


# -----------------------------------------------------------------------------
#  Morte, pausa e resultados
# -----------------------------------------------------------------------------
func _morrer() -> void:
	if not vivo:
		return
	vivo = false
	escudo = 0.0
	Efeitos.explosao(mundo, nave.position + (-nave.basis.z * 6.0), 6.0, "")
	Game.sfx.tocar("explosao_grande", 0.0, 0.0)
	_tremor = 2.0
	cabine.visible = false
	var flash := ColorRect.new()
	flash.color = Color(1.0, 0.6, 0.3, 0.9)
	UI.tela_cheia(flash)
	var camada := CanvasLayer.new()
	camada.layer = 40
	add_child(camada)
	camada.add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "color", Color(0, 0, 0, 0.75), 1.2)
	await get_tree().create_timer(1.6).timeout
	var recorde := Game.registrar_recorde("aventura", pontos)
	get_tree().paused = true
	_menu = MenuOverlay.new("NAVE DESTRUÍDA", "Modo Aventura", UI.COR_PERIGO)
	add_child(_menu)
	_menu.linha("Pontos: %d" % pontos, 32, Color.WHITE)
	_menu.linha("Tempo: %02d:%02d   •   Onda %d   •   Abates %d" % [int(tempo) / 60, int(tempo) % 60, onda, abates], 22)
	if recorde:
		_menu.linha("NOVO RECORDE!", 28, UI.COR_DESTAQUE)
	else:
		_menu.linha("Recorde: %d" % Game.recorde("aventura"), 22, UI.COR_APAGADA)
	_menu.espaco(8)
	_menu.botao("Jogar de novo", Game.ir_para_espaco_profundo)
	_menu.botao("Voltar ao mapa do simulador", Game.ir_para_mapa_aventura.bind(""))
	_menu.botao("Voltar ao título", Game.ir_para_titulo)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pausar") and _menu == null and vivo:
		_pausar()
		get_viewport().set_input_as_handled()


func _pausar() -> void:
	get_tree().paused = true
	_menu = MenuOverlay.new("PAUSA", "Modo Aventura — %d pontos" % pontos)
	_menu.ao_cancelar = _continuar
	add_child(_menu)
	_menu.botao("Continuar", _continuar)
	var q := _menu.botao("Qualidade gráfica: " + Game.nome_qualidade(), Callable())
	q.pressed.connect(_ciclar_qualidade_botao.bind(q))
	_menu.botao("Recomeçar", Game.ir_para_espaco_profundo)
	_menu.botao("Voltar ao mapa do simulador", Game.ir_para_mapa_aventura.bind(""))
	_menu.botao("Voltar ao título", Game.ir_para_titulo)
	_menu.botao("Sair do jogo", get_tree().quit)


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

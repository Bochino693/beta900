class_name FaseBase
extends Node3D
## =============================================================================
##  Base de todas as fases do Modo História (estilo "trilho"): a nave avança
##  sozinha e o jogador desvia, atira e sobrevive até o chefe.
##
##  As fases filhas (FaseOceano, FaseSelva, FaseEspaco) implementam:
##    _configurar_ambiente()                 céu, luz, névoa, terreno, partículas
##    _criar_eventos()                       linha do tempo (ondas, avisos, itens)
##    _gerar_trecho(raiz, z0, z1, indice)    cenário procedural de cada trecho
##    _criar_chefe() -> Chefe
## =============================================================================

const TAM_TRECHO := 50.0
const ALCANCE := 480.0
const DIST_SURGIMENTO := 190.0

var id_fase := ""
var usar_checkpoint := false
var dados: Dictionary = {}
var tema := "espaco"
var comprimento := 4000.0
var velocidade_base := 45.0
var velocidade_atual := 45.0
var distancia := 0.0
var distancia_inicial := 0.0
var checkpoint_d := 0.0
var pontos := 0
var abates := 0
var resgatados := 0
var capsulas_criadas := 0
var capsulas_abertas := 0
var inimigos_criados := 0
var estado := "jogando"  # jogando, chefe, vitoria, derrota
var altura_trilho := 22.0
var limite_x := 15.0
var limite_y_min := -7.0
var limite_y_max := 8.0

var trilho: Node3D
var jogador: NaveJogador
var camera: Camera3D
var hud: HudFase
var projeteis: Projeteis
var mundo: WorldEnvironment
var ambiente: Environment
var sol: DirectionalLight3D
var terreno: Terreno = null
var chefe: Chefe = null
var buracos: Array[BuracoNegro] = []
var rng := RandomNumberGenerator.new()

var _eventos: Array = []
var _i_evento := 0
var _trechos: Dictionary = {}
var _tremor := 0.0
var _estabilizador := 0.0
var _menu: MenuOverlay = null
var _checkpoint_avisado := false
var _tempo := 0.0
var _seguidores: Array = []  # [Node3D, deslocamento z]
var _vitoria_t := 0.0
## Modo Arcade (caça ao alvo): null no modo história.
var arcade: Arcade = null
## Incursão livre do Modo Aventura (simulador): pista sem fim, sem missão e sem
## chefe. A linha do tempo da fase (inimigos, anéis, itens, perigos) se repete
## a cada volta e a nave nunca é perdida.
var exploracao := false
var _ciclo := 0.0
var _ciclo_base := 0.0


# -----------------------------------------------------------------------------
#  Métodos para as fases filhas
# -----------------------------------------------------------------------------
func _configurar_ambiente() -> void:
	pass


func _criar_eventos() -> void:
	pass


func _gerar_trecho(_raiz: Node3D, _z0: float, _z1: float, _indice: int) -> void:
	pass


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "fragata"
	return c


func altura_chao(_x: float, _z: float) -> float:
	if terreno:
		return terreno.altura(_x, _z)
	return altura_trilho - 14.0


func _tipos_para_aquecer() -> Array:
	return []


# -----------------------------------------------------------------------------
#  Montagem
# -----------------------------------------------------------------------------
func _ready() -> void:
	dados = GameData.FASES[id_fase]
	comprimento = float(dados["comprimento"])
	if Game.modo_arcade:
		comprimento = 1.0e9  # pista sem fim: a partida acaba pelo relógio
		usar_checkpoint = false
	exploracao = Game.aventura_ativa and not Game.modo_arcade
	if exploracao:
		usar_checkpoint = false
	velocidade_base = float(dados["velocidade"])
	velocidade_atual = velocidade_base
	checkpoint_d = comprimento * 0.5
	rng.seed = hash(id_fase)
	if usar_checkpoint:
		distancia_inicial = checkpoint_d
		_checkpoint_avisado = true
	# depuração: --distancia=3800 começa a fase mais adiante (ex.: testar o chefe)
	if Game.args.has("distancia"):
		distancia_inicial = float(Game.args["distancia"])
		_checkpoint_avisado = distancia_inicial >= checkpoint_d
	distancia = distancia_inicial
	_criar_base()
	_configurar_ambiente()
	Game.ajustar_ambiente(ambiente)
	Game.qualidade_mudou.connect(_ao_mudar_qualidade)
	if Game.modo_arcade:
		arcade = Arcade.new()
		arcade.fase = self
		add_child(arcade)
		hud.configurar_arcade()
		jogador.bombas = 0
	else:
		_criar_eventos()
	# revelação da história perto do fim (transmissão de um personagem)
	if dados.has("revelacao") and arcade == null and not exploracao:
		_ev(comprimento * 0.74, _revelar)
	_eventos.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) < float(b["d"]))
	while _i_evento < _eventos.size() and float(_eventos[_i_evento]["d"]) < distancia_inicial + 40.0:
		_i_evento += 1
	if exploracao:
		# a incursão não acaba: a linha do tempo recomeça a cada volta
		_ciclo = comprimento
		comprimento = 1.0e9
		_checkpoint_avisado = true
	trilho.position = Vector3(0, altura_trilho, -distancia)
	if terreno:
		terreno.seguir(trilho.position.z)
	_atualizar_trechos()
	_aquecer_shaders()
	# chegada pelo pouso do mapa: continua a entrada atmosférica (nuvens se
	# abrindo e a nave descendo até a altitude de combate)
	if Game.entrada_atmosferica.a > 0.0 and tema != "espaco" and not usar_checkpoint and not Game.args.has("distancia"):
		_iniciar_descida(Game.entrada_atmosferica)
	Game.entrada_atmosferica = Color(0, 0, 0, 0)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Game.sfx.tocar_ambiente(_som_ambiente())
	await get_tree().create_timer(0.6).timeout
	if arcade != null:
		return
	hud.mostrar_titulo(str(dados["nome"]).to_upper(), str(dados["subtitulo"]))
	if usar_checkpoint:
		hud.aviso("CHECKPOINT", UI.COR_SUCESSO, 1.5)
	elif exploracao:
		hud.aviso("INCURSÃO LIVRE — SEM MISSÃO", UI.COR_DESTAQUE, 3.0)
		if jogador != null and jogador.modo_submarino:
			await get_tree().create_timer(3.2).timeout
			if is_inside_tree():
				hud.transmissao("TRANSMISSÃO — ALMIRANTE VEGA", Game.txt(TEXTO_MODULO_ABISSAL), 10.0)
	elif dados.has("missao"):
		await get_tree().create_timer(3.2).timeout
		if is_inside_tree() and estado == "jogando":
			var texto := Game.txt(str(dados["missao"]))
			var dur := 14.0
			if jogador != null and jogador.modo_submarino:
				texto = Game.txt(TEXTO_MODULO_ABISSAL) + "\n\n" + texto
				dur = 20.0
			hud.transmissao("TRANSMISSÃO — ALMIRANTE VEGA", texto, dur)


func _revelar() -> void:
	var r: Array = dados["revelacao"]
	Game.sfx.tocar("alerta", -10.0, 0.0)
	hud.transmissao(Game.txt(str(r[0])), Game.txt(str(r[1])), 17.0)


func _som_ambiente() -> String:
	if tema == "espaco" and str(dados.get("variante", "")) == "nebulosa":
		return "nebulosa"
	if tema == "espaco" and str(dados.get("variante", "")) == "solar":
		return "solar"
	return tema


func _criar_base() -> void:
	mundo = WorldEnvironment.new()
	ambiente = Environment.new()
	ambiente.tonemap_mode = Environment.TONE_MAPPER_AGX
	ambiente.glow_enabled = true
	ambiente.glow_intensity = 0.9
	ambiente.glow_bloom = 0.08
	ambiente.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	ambiente.glow_hdr_threshold = 1.0
	ambiente.ssao_radius = 2.0
	ambiente.ssao_intensity = 1.6
	mundo.environment = ambiente
	add_child(mundo)
	sol = DirectionalLight3D.new()
	_ajustar_sombra_sol()
	add_child(sol)
	trilho = Node3D.new()
	trilho.name = "Trilho"
	add_child(trilho)
	projeteis = Projeteis.new()
	projeteis.fase = self
	add_child(projeteis)
	hud = HudFase.new()
	hud.fase = self
	add_child(hud)
	jogador = NaveJogador.new()
	jogador.fase = self
	trilho.add_child(jogador)
	jogador.morreu.connect(_ao_morrer)
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.1
	camera.far = 3000.0
	camera.position = Vector3(0, camera_ext.x, camera_ext.y)
	trilho.add_child(camera)
	camera.make_current()
	modo_camera = 1 if str(Game.config.get("camera_nave", "cabine")) == "externa" else 0
	if Game.args.has("camera"):  # testes: --camera=cabine|externa
		modo_camera = 1 if str(Game.args["camera"]) == "externa" else 0
	_aplicar_modo_camera()


## Instancia rapidamente modelos e efeitos atrás da tela preta do fade para
## compilar os shaders antes do jogo começar (evita travadinhas).
func _aquecer_shaders() -> void:
	var raiz := Node3D.new()
	add_child(raiz)
	raiz.position = trilho.position + Vector3(0, 0, -30)
	var x := -12.0
	for t in _tipos_para_aquecer():
		var m := Modelos.criar(str(t))
		raiz.add_child(m)
		m.position = Vector3(x, 0, 0)
		x += 5.0
	for t in ["escudo", "laser", "bomba", "anel"]:
		var it := Modelos.item(t)
		raiz.add_child(it)
		it.position = Vector3(x, 4, 0)
		x += 4.0
	Efeitos.explosao(self, raiz.position + Vector3(0, -4, 0), 3.0, tema)
	Efeitos.faisca(self, raiz.position + Vector3(4, -4, 0))
	projeteis.disparar_jogador(raiz.position, Vector3(0, 0, -1), 0.0, "laser")
	projeteis.disparar_jogador(raiz.position + Vector3(1, 0, 0), Vector3(0, 0, -1), 0.0, "plasma")
	projeteis.disparar_inimigo(raiz.position + Vector3(2, 0, 0), Vector3(0, 0, -1), 0.0, "bola")
	await get_tree().create_timer(0.25).timeout
	raiz.queue_free()


# -----------------------------------------------------------------------------
#  Laço principal
# -----------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_tempo += delta
	match estado:
		"jogando", "chefe":
			var alvo := velocidade_base * jogador.multiplicador_velocidade() * _dilatacao_temporal()
			velocidade_atual = move_toward(velocidade_atual, alvo, 70.0 * delta)
		"vitoria":
			velocidade_atual = move_toward(velocidade_atual, velocidade_base * 1.4, 30.0 * delta)
			_vitoria_t += delta
			jogador.position.z -= _vitoria_t * _vitoria_t * 6.0 * delta
		"derrota":
			velocidade_atual = move_toward(velocidade_atual, velocidade_base * 0.25, 40.0 * delta)
	distancia += velocidade_atual * delta
	trilho.position.z = -distancia
	if _descida_t >= 0.0:
		_atualizar_descida(delta)
	if estado == "jogando":
		_processar_eventos()
		if arcade == null and not _checkpoint_avisado and distancia >= checkpoint_d:
			_checkpoint_avisado = true
			hud.aviso("CHECKPOINT", UI.COR_SUCESSO, 1.5)
			Game.sfx.tocar("checkpoint", -4.0, 0.0)
		if distancia >= comprimento:
			_iniciar_chefe()
	_atualizar_trechos()
	_aplicar_gravidade(delta)
	if terreno:
		terreno.seguir(trilho.position.z)
	for s in _seguidores:
		if is_instance_valid(s[0]):
			(s[0] as Node3D).position.z = trilho.position.z + float(s[1])
	_atualizar_camera(delta)
	hud.atualizar(delta)


func seguir_trilho(no: Node3D, deslocamento_z: float = 0.0) -> void:
	_seguidores.append([no, deslocamento_z])


func _processar_eventos() -> void:
	while _i_evento < _eventos.size() and float(_eventos[_i_evento]["d"]) <= distancia:
		(_eventos[_i_evento]["f"] as Callable).call()
		_i_evento += 1
	# incursão livre: terminada a volta, a mesma vida da fase vem de novo
	if exploracao and _ciclo > 0.0 and _i_evento >= _eventos.size() and distancia > _ciclo_base + _ciclo - 60.0:
		_ciclo_base += _ciclo
		for e in _eventos:
			e["d"] = float(e["d"]) + _ciclo
		_i_evento = 0
		while _i_evento < _eventos.size() and float(_eventos[_i_evento]["d"]) < distancia + 40.0:
			_i_evento += 1


func _atualizar_trechos() -> void:
	var primeiro := int(floor((distancia - 80.0) / TAM_TRECHO))
	var ultimo := int(floor((distancia + ALCANCE) / TAM_TRECHO))
	for k in _trechos.keys():
		if int(k) < primeiro:
			(_trechos[k] as Node3D).queue_free()
			_trechos.erase(k)
	for k in range(maxi(primeiro, -2), ultimo + 1):
		if not _trechos.has(k):
			var raiz := Node3D.new()
			add_child(raiz)
			_trechos[k] = raiz
			var z0 := -k * TAM_TRECHO
			_gerar_trecho(raiz, z0, z0 - TAM_TRECHO, k)


## Pode colocar obstáculos no caminho neste trecho? (não logo após o início/
## checkpoint e não na arena do chefe)
func trecho_livre_para_obstaculos(z0: float) -> bool:
	var d := -z0
	return d > distancia_inicial + 170.0 and d < comprimento - 80.0


## Câmeras da nave (botão Back / V). A CABINE é a principal (painéis, telas e
## manche à vista); a EXTERNA fica logo atrás da nave, bem próxima.
## A escolha vale para as fases e para o mapa (Game.config["camera_nave"]).
const CAMERAS := ["CABINE", "EXTERNA"]
## olhos do piloto: vêm do perfil de cabine da nave (Cabine.PERFIS)
var olhos_cabine: Vector3 = Cabine.olhos()
var camera_ext: Vector2 = Cabine.camera_externa()   # (altura, distância) da câmera externa
var modo_camera := 0
var _cabine: Cabine = null
var _cabine_t := 0.0


func alternar_camera() -> void:
	modo_camera = (modo_camera + 1) % CAMERAS.size()
	Game.config["camera_nave"] = "externa" if modo_camera == 1 else "cabine"
	Game.salvar()
	_aplicar_modo_camera()
	hud.aviso_curto("CÂMERA: " + str(CAMERAS[modo_camera]), UI.COR_PRIMARIA)
	Game.sfx.tocar("menu", -8.0, 0.0)


func _aplicar_modo_camera() -> void:
	var cabine := modo_camera == 0
	if cabine and _cabine == null:
		_cabine = Cabine.new()
		_cabine.position = olhos_cabine
		jogador.pivo.add_child(_cabine)
	if _cabine:
		_cabine.visible = cabine
	jogador.modelo.visible = not cabine
	camera.near = 0.04 if cabine else 0.1


func _atualizar_camera(delta: float) -> void:
	var p := jogador.position
	var rolagem := -jogador.vel.x / NaveJogador.VEL_MAX * 0.05
	var fov_base := 72.0
	match modo_camera:
		1:  # externa: logo atrás e um pouco acima da nave, bem próxima
			var alvo := Vector3(p.x * 0.82, p.y * 0.82 + camera_ext.x, p.z + camera_ext.y)
			camera.position = camera.position.lerp(alvo, 1.0 - exp(-9.0 * delta))
			camera.look_at(trilho.global_position + Vector3(p.x * 0.6, p.y * 0.6 + 0.7, -55.0), Vector3.UP)
			rolagem *= 2.0
			fov_base = 75.0
		0:  # cabine: primeira pessoa, painel e mira à frente
			var b := jogador.pivo.global_basis
			var pos := jogador.pivo.global_transform * olhos_cabine
			camera.global_position = pos
			camera.global_basis = Basis.IDENTITY.slerp(b.orthonormalized(), 0.55)
			rolagem = 0.0
			fov_base = Cabine.fov()
			_cabine_t += delta
			if _cabine and _cabine.visible:
				var alerta := clampf(1.0 - jogador.escudo / (jogador.escudo_max * 0.35), 0.0, 1.0)
				_cabine.atualizar(delta, velocidade_atual, velocidade_base * 1.6, jogador.escudo / jogador.escudo_max,
					jogador.energia / jogador.energia_max, [], 200.0, jogador.vel / NaveJogador.VEL_MAX, alerta,
					"ESCUDO BAIXO" if alerta > 0.0 else "", str(dados.get("nome", "")).to_upper())
	if rolagem != 0.0:
		camera.rotate_object_local(Vector3.FORWARD, rolagem)
	if _descida_k > 0.0:  # mergulho: olhando para baixo, rumo ao chão
		camera.rotate_object_local(Vector3.RIGHT, -DESCIDA_PICADA * _descida_k)
	var fov_alvo := fov_base * (1.0 + (jogador.multiplicador_velocidade() - 1.0) * 0.22)
	camera.fov = lerpf(camera.fov, fov_alvo, 1.0 - exp(-4.0 * delta))
	# depuração: --camera-chefe=ÂNGULO orbita a câmera em volta do chefe
	if Game.args.has("camera-chefe") and chefe != null and is_instance_valid(chefe):
		var ang := deg_to_rad(float(Game.args["camera-chefe"]))
		var dist := float(Game.args.get("camera-dist", "55"))
		var foco := chefe.global_position + Vector3(0, 2.0, 0)
		camera.global_position = foco + Vector3(sin(ang) * dist, 6.0, cos(ang) * dist)
		camera.look_at(foco, Vector3.UP)
		camera.fov = 60.0
	if _tremor > 0.0:
		if modo_camera == 0:
			# cabine: a cabeça chacoalha (fração de grau, milímetros); meio metro
			# de deslocamento jogaria a câmera para fora do canopi
			camera.rotate_object_local(Vector3.RIGHT, randf_range(-1.0, 1.0) * _tremor * 0.012)
			camera.rotate_object_local(Vector3.UP, randf_range(-1.0, 1.0) * _tremor * 0.012)
			camera.h_offset = randf_range(-1.0, 1.0) * _tremor * 0.006
			camera.v_offset = randf_range(-1.0, 1.0) * _tremor * 0.006
		else:
			camera.h_offset = randf_range(-1.0, 1.0) * _tremor * 0.5
			camera.v_offset = randf_range(-1.0, 1.0) * _tremor * 0.5
		_tremor = maxf(0.0, _tremor - delta * 2.2)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func tremer(intensidade: float) -> void:
	_tremor = maxf(_tremor, intensidade)


# -----------------------------------------------------------------------------
#  Buracos negros
# -----------------------------------------------------------------------------
func criar_buraco_negro(pos: Vector3, raio_h: float = 6.0, influencia: float = 85.0) -> BuracoNegro:
	var b := BuracoNegro.new()
	b.raio_horizonte = raio_h
	b.raio_influencia = influencia
	b.position = pos
	add_child(b)
	buracos.append(b)
	return b


func gravidade_em(p: Vector3) -> Vector3:
	var g := Vector3.ZERO
	for b in buracos:
		if is_instance_valid(b):
			g += b.aceleracao_em(p)
	return g


func dentro_de_buraco(p: Vector3, margem: float = 0.0) -> bool:
	for b in buracos:
		if is_instance_valid(b) and b.dentro_do_horizonte(p, margem):
			return true
	return false


func ativar_estabilizador(segundos: float) -> void:
	_estabilizador = segundos


func estabilizador_ativo() -> bool:
	return _estabilizador > 0.0


func _proximidade_buracos() -> float:
	var prox := 0.0
	for b in buracos:
		if is_instance_valid(b):
			prox = maxf(prox, b.proximidade(jogador.global_position))
	return prox


## Perto de um buraco negro o tempo "passa mais devagar": o trilho desacelera.
func _dilatacao_temporal() -> float:
	if estabilizador_ativo():
		return 1.0
	return 1.0 - 0.5 * _proximidade_buracos()


func _aplicar_gravidade(delta: float) -> void:
	_estabilizador = maxf(0.0, _estabilizador - delta)
	for i in range(buracos.size() - 1, -1, -1):
		var b := buracos[i]
		if not is_instance_valid(b):
			buracos.remove_at(i)
		elif b.global_position.z > trilho.position.z + 120.0:
			b.queue_free()
			buracos.remove_at(i)
	if buracos.is_empty() or not jogador.vivo:
		hud.definir_gravidade(0.0, _estabilizador)
		return
	var prox := _proximidade_buracos()
	if not estabilizador_ativo():
		var g := gravidade_em(jogador.global_position)
		jogador.vel += Vector2(g.x, g.y) * delta
		jogador.vel = jogador.vel.limit_length(NaveJogador.VEL_MAX * 2.4)
		if dentro_de_buraco(jogador.global_position, 1.0):
			hud.aviso("ENGOLIDO PELO BURACO NEGRO", Color(0.8, 0.5, 1.0), 2.0)
			jogador.escudo = 0.0
			jogador.morrer()
		tremer(prox * 0.35)
	hud.definir_gravidade(prox if not estabilizador_ativo() else 0.0, _estabilizador)


# -----------------------------------------------------------------------------
#  Eventos (usados por _criar_eventos das fases)
# -----------------------------------------------------------------------------
func _ev(d: float, f: Callable) -> void:
	_eventos.append({"d": d, "f": f})


func _onda(d: float, tipo: String, formacao: String, n: int = 5, extra: Dictionary = {}) -> void:
	_ev(d, _formacao.bind(tipo, formacao, n, extra))


func _texto(d: float, msg: String, cor: Color = UI.COR_DESTAQUE) -> void:
	_ev(d, hud.aviso.bind(msg, cor, 2.5))


func _item_ev(d: float, tipo: String, x: float = 0.0, y: float = 0.0) -> void:
	_ev(d, _criar_item_a_frente.bind(tipo, x, y))


func _aneis_ev(d: float, n: int = 5) -> void:
	_ev(d, _criar_aneis.bind(n))


func _buraco_ev(d: float, x: float, y: float, raio_h: float = 6.0, influencia: float = 85.0) -> void:
	_ev(d, _buraco_a_frente.bind(x, y, raio_h, influencia))


## Cápsula-prisão com habitantes do planeta: destrua para libertá-los.
func _capsula_ev(d: float, x: float, y: float) -> void:
	_ev(d, _criar_capsula.bind(x, y))


func _criar_capsula(x: float, y: float) -> void:
	var vis := Modelos.capsula(tema)
	var pos := Vector3(x, altura_trilho + y, trilho.position.z - 170.0)
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(2.8)], null, 4.0, 6.0)
	o.pontos = 300
	o.explodir = false
	o.ao_destruir = _libertar
	capsulas_criadas += 1


func _libertar(pos: Vector3) -> void:
	var n := rng.randi_range(6, 14)
	resgatados += n
	capsulas_abertas += 1
	Efeitos.onda_choque(self, pos, 6.0, Color(0.4, 1.0, 0.6))
	for i in 3:
		Efeitos.faisca(self, pos + Vector3(randf_range(-1.5, 1.5), randf_range(-1.0, 2.0), randf_range(-1.5, 1.5)), Color(0.5, 1.0, 0.7))
	Game.sfx.tocar("item", -2.0, 0.0)
	hud.aviso_curto("+%d %s LIBERTADOS!" % [n, str(dados.get("povo", "habitantes")).to_upper()], UI.COR_SUCESSO)
	Inventario.saque_capsula(self, pos)


func _criar_item_a_frente(tipo: String, x: float, y: float) -> void:
	criar_item(tipo, Vector3(x, altura_trilho + y, trilho.position.z - 150.0))


func _criar_aneis(n: int) -> void:
	var x := rng.randf_range(-8.0, 8.0)
	var y := rng.randf_range(-3.0, 4.0)
	for i in n:
		x = clampf(x + rng.randf_range(-5.0, 5.0), -limite_x + 2.0, limite_x - 2.0)
		y = clampf(y + rng.randf_range(-3.0, 3.0), limite_y_min + 2.0, limite_y_max - 2.0)
		criar_item("anel", Vector3(x, altura_trilho + y, trilho.position.z - 160.0 - i * 28.0))


func _buraco_a_frente(x: float, y: float, raio_h: float, influencia: float) -> void:
	criar_buraco_negro(Vector3(x, altura_trilho + y, trilho.position.z - 420.0), raio_h, influencia)
	_texto_imediato("BURACO NEGRO À FRENTE!", Color(0.8, 0.55, 1.0))


func _texto_imediato(msg: String, cor: Color) -> void:
	hud.aviso(msg, cor, 2.5)
	Game.sfx.tocar("alerta", -8.0, 0.0)


func _formacao(tipo: String, formacao: String, n: int, extra: Dictionary) -> void:
	var z := trilho.position.z - float(extra.get("dist", DIST_SURGIMENTO))
	var y0 := altura_trilho + float(extra.get("y", 0.0))
	var x0 := float(extra.get("x", 0.0))
	match formacao:
		"linha":
			for i in n:
				var x := lerpf(-12.0, 12.0, float(i) / maxf(n - 1, 1)) + x0
				criar_inimigo(tipo, Vector3(x, y0, z), "onda", {"amp": 2.0, "fase": i * 0.6})
		"v":
			for i in n:
				var k := i - (n - 1) * 0.5
				criar_inimigo(tipo, Vector3(x0 + k * 4.5, y0 + absf(k) * 1.2, z - absf(k) * 7.0), "onda", {"amp": 3.0})
		"coluna":
			for i in n:
				criar_inimigo(tipo, Vector3(x0, y0, z - i * 9.0), "onda", {"amp": 7.0, "fase": i * 0.5, "freq": 2.2})
		"circulo":
			for i in n:
				var a := TAU * i / n
				criar_inimigo(tipo, Vector3(x0 + cos(a) * 8.0, y0 + sin(a) * 5.5, z), "onda", {"amp": 1.5, "fase": a})
		"cruzar":
			var lado := float(extra.get("lado", 1.0))
			for i in n:
				var pos := Vector3(lado * (34.0 + i * 7.0), y0 + rng.randf_range(-3.0, 4.0), trilho.position.z - 110.0 + i * 3.0)
				criar_inimigo(tipo, pos, "cruzar", {"lado": lado, "vel_x": 17.0, "vel": -velocidade_base * 0.78, "fase": float(i)})
		"escolta":
			var dur := float(extra.get("duracao", 9.0))
			for i in n:
				var k := i - (n - 1) * 0.5
				var alvo := Vector3(k * 8.0 + x0, 4.0 + absf(k) * 1.5 + float(extra.get("y", 0.0)), -46.0 - absf(k) * 6.0)
				criar_inimigo(tipo, Vector3(0, altura_trilho, trilho.position.z + 30.0), "escolta", {"alvo": alvo, "duracao": dur, "inicio": Vector3(k * 16.0, 12.0, 28.0)})
		"aleatorio":
			for i in n:
				var pos := Vector3(rng.randf_range(-limite_x, limite_x), altura_trilho + rng.randf_range(limite_y_min, limite_y_max), z - i * 14.0)
				criar_inimigo(tipo, pos, "", {})
		"minas":
			for i in n:
				var pos := Vector3(rng.randf_range(-limite_x - 2.0, limite_x + 2.0), altura_trilho + rng.randf_range(limite_y_min, limite_y_max), z - rng.randf_range(0.0, 170.0))
				criar_inimigo(tipo, pos, "mina", {})
		"torres":
			for i in n:
				var x := rng.randf_range(-26.0, 26.0)
				var zz := z - i * 32.0
				criar_inimigo(tipo, Vector3(x, altura_chao(x, zz), zz), "torre", {})
		"andadores":
			for i in n:
				var lado := -1.0 if i % 2 == 0 else 1.0
				var x := lado * rng.randf_range(5.0, 16.0)
				var zz := z - i * 26.0
				criar_inimigo(tipo, Vector3(x, altura_chao(x, zz), zz), "andador", {"lado": -lado})
		"kamikaze":
			for i in n:
				var pos := Vector3(rng.randf_range(-10.0, 10.0), altura_trilho + rng.randf_range(-4.0, 6.0), z - i * 20.0)
				criar_inimigo(tipo, pos, "kamikaze", {})


## Cria um MultiMesh (muitas cópias da mesma malha em uma só chamada de desenho).
func multimesh(pai: Node3D, malha: Mesh, material: Material, transforms: Array, cores: Array = [], sombra: bool = false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cores.is_empty()
	mm.mesh = malha
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, cores[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra and Game.sombras_ativas() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	return mi


## Gerador aleatório estável por trecho (o mesmo trecho sempre fica igual).
func rng_trecho(indice: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(id_fase) ^ (indice * 7919 + 13)
	return r


func criar_inimigo(tipo: String, pos: Vector3, comp: String = "", params: Dictionary = {}) -> Inimigo:
	var e := Inimigo.new()
	e.fase = self
	e.tipo = tipo
	e.comportamento = comp
	e.params = params
	e.position = pos
	add_child(e)
	inimigos_criados += 1
	return e


func criar_item(tipo: String, pos: Vector3) -> Item:
	var it := Item.new()
	it.fase = self
	it.tipo = tipo
	it.position = pos
	add_child(it)
	return it


func criar_obstaculo(pos: Vector3, visual: Node3D, formas: Array, pai: Node3D = null, vida: float = -1.0, dano: float = 20.0) -> Obstaculo:
	var o := Obstaculo.new()
	o.position = pos
	(pai if pai != null else self).add_child(o)
	o.configurar(self, visual, formas, vida, dano)
	return o


func inimigo_abatido(e: Inimigo) -> void:
	if arcade != null:
		arcade.acerto(e)
		return
	pontos += e.pontos
	abates += 1
	Inventario.soltar_saque(self, e.global_position, e.pontos)
	if rng.randf() < 0.09:
		var sorteio := rng.randf()
		var tipo := "escudo"
		if sorteio > 0.55:
			tipo = "laser" if jogador.nivel_laser < 3 else "bomba"
		elif sorteio > 0.35:
			tipo = "bomba"
		criar_item(tipo, e.global_position)


func explodir_bomba(pos: Vector3) -> void:
	Efeitos.explosao(self, pos, 7.0, tema)
	Efeitos.onda_choque(self, pos, 32.0, Color(1.0, 0.6, 0.3))
	Game.sfx.tocar("bomba", 0.0, 0.0)
	tremer(1.0)
	projeteis.call_deferred("limpar_inimigos", pos, 45.0)
	for c in get_children():
		if c is Inimigo and (c as Inimigo).vivo and (c as Node3D).global_position.distance_to(pos) < 34.0:
			(c as Inimigo).receber_dano(14.0)
	for o in get_tree().get_nodes_in_group("obstaculos"):
		var obs := o as Obstaculo
		if obs.hp > 0.0 and obs.global_position.distance_to(pos) < 30.0:
			obs.receber_dano(20.0)
	if chefe != null and is_instance_valid(chefe):
		for p in chefe.partes + [chefe.nucleo]:
			var parte := p as ParteChefe
			if not parte.destruida and parte.global_position.distance_to(pos) < 34.0:
				parte.receber_dano(10.0, parte.global_position)


# -----------------------------------------------------------------------------
#  Chefe, vitória e derrota
# -----------------------------------------------------------------------------
func _iniciar_chefe() -> void:
	estado = "chefe"
	Game.sfx.tocar("alerta", 0.0, 0.0)
	Game.musica.chefe(id_fase == "zenite")
	hud.aviso("!! ALERTA !!", UI.COR_PERIGO, 2.0)
	hud.mostrar_titulo(str(dados["chefe"]), str(dados.get("imperador", "")), 3.0)
	if dados.has("fala"):
		get_tree().create_timer(2.8, false).timeout.connect(hud.transmissao.bind(str(dados["chefe"]), Game.txt(str(dados["fala"])), 6.0))
	chefe = _criar_chefe()
	chefe.fase = self
	add_child(chefe)
	chefe.derrotado.connect(_ao_derrotar_chefe)
	hud.mostrar_chefe(str(dados["chefe"]))


func _ao_derrotar_chefe() -> void:
	estado = "vitoria"
	Inventario.saque_chefe(self)
	hud.esconder_chefe()
	for c in get_children():
		if c is Inimigo:
			(c as Inimigo).morrer(false)
	Game.sfx.tocar("vitoria", -2.0, 0.0)
	Game.musica.vitoria()
	hud.mostrar_titulo("%s VENCIDO!" % str(dados["chefe"]), "Sua majestade caiu" if dados.has("povo") else str(dados["nome"]), 2.5)
	await get_tree().create_timer(4.0).timeout
	_mostrar_resultado()


func _mostrar_resultado() -> void:
	var saque := Inventario.resumo_fase(self)
	var bonus := int(jogador.escudo) * 20
	pontos += bonus
	var primeira_vez := not Game.concluido(id_fase)
	var recorde := Game.registrar_conclusao(id_fase, pontos)
	get_tree().paused = true
	var titulo := "POVO LIBERTADO!" if dados.has("povo") else "ROTA CONCLUÍDA!"
	_menu = MenuOverlay.new(titulo, str(dados["nome"]) + " — " + str(dados["subtitulo"]), UI.COR_SUCESSO)
	add_child(_menu)
	if dados.has("libertacao"):
		var l := _menu.linha(Game.txt(str(dados["libertacao"])), 20, UI.COR_TEXTO)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(620, 0)
	_menu.linha("Pontos: %d" % pontos, 30, Color.WHITE)
	if capsulas_criadas > 0:
		_menu.linha("%s resgatados: %d   (cápsulas abertas %d / %d)" % [str(dados.get("povo", "Habitantes")).capitalize(), resgatados, capsulas_abertas, capsulas_criadas], 22, UI.COR_SUCESSO)
	_menu.linha("Inimigos abatidos: %d / %d" % [abates, inimigos_criados], 22)
	_menu.linha("Bônus de escudo: +%d" % bonus, 22)
	if arcade == null:
		_menu.linha("Estelares +%s ✦   (total %s ✦)" % [Inventario.formatar(int(saque["estelares"])), Inventario.formatar(Inventario.estelares())], 22, UI.COR_DESTAQUE)
		if not (saque["fragmentos"] as Dictionary).is_empty():
			var lf := _menu.linha("Fragmentos: " + Inventario.texto_fragmentos(saque["fragmentos"]), 19, Color(0.75, 0.85, 1.0))
			lf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lf.custom_minimum_size = Vector2(620, 0)
		if str(saque["reliquia"]) != "":
			_menu.linha("RELÍQUIA OBTIDA: " + Inventario.nome_fragmento(str(saque["reliquia"])).to_upper(), 22, Color(1.0, 0.82, 0.4))
	if recorde:
		_menu.linha("NOVO RECORDE!", 26, UI.COR_DESTAQUE)
	if primeira_vez and id_fase == "rota_cinturao":
		_menu.linha("Nova melhoria: ÂNCORA GRAVITACIONAL", 22, Color(0.8, 0.6, 1.0))
		_menu.linha("(buracos negros puxam bem menos na navegação)", 18, UI.COR_APAGADA)
	_menu.espaco(8)
	_menu.botao("Continuar viagem", _voltar_mapa.bind(str(dados["volta_para"])))
	_menu.botao("Jogar de novo", Game.iniciar_fase.bind(id_fase, false))


func _ao_morrer() -> void:
	if arcade != null:
		estado = "derrota"
		arcade.nave_destruida()
		return
	estado = "derrota"
	Game.musica.derrota()
	hud.esconder_chefe()
	Engine.time_scale = 0.35
	await get_tree().create_timer(1.3, true, false, true).timeout
	Engine.time_scale = 1.0
	get_tree().paused = true
	_menu = MenuOverlay.new("NAVE DESTRUÍDA", "Pontos: %d" % pontos, UI.COR_PERIGO)
	add_child(_menu)
	if distancia >= checkpoint_d:
		_menu.botao("Continuar do checkpoint", Game.iniciar_fase.bind(id_fase, true))
	_menu.botao("Recomeçar a fase", Game.iniciar_fase.bind(id_fase, false))
	_menu.botao("Voltar ao mapa da galáxia", _voltar_mapa.bind(""))


func _voltar_mapa(local: String) -> void:
	Game.ir_para_navegacao(local)


# -----------------------------------------------------------------------------
#  Pausa
# -----------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pausar") and _menu == null and (estado == "jogando" or estado == "chefe"):
		_pausar()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("camera") and _menu == null and estado != "derrota":
		alternar_camera()
		get_viewport().set_input_as_handled()


func _pausar() -> void:
	get_tree().paused = true
	_menu = MenuOverlay.new("PAUSA", ("ARCADE — " if arcade != null else "") + str(dados["nome"]))
	_menu.ao_cancelar = _continuar
	add_child(_menu)
	_menu.botao("Continuar", _continuar)
	var b := _menu.botao("Qualidade gráfica: " + Game.nome_qualidade(), Callable())
	b.pressed.connect(_ciclar_qualidade_botao.bind(b))
	if exploracao:
		_menu.botao("Voltar à órbita (mapa do simulador)", Game.ir_para_mapa_aventura.bind(""))
		_menu.botao("Hangar do simulador", Game.ir_para_hangar.bind("aventura"))
		_menu.botao("Voltar ao título", Game.ir_para_titulo)
		return
	if arcade != null:
		_menu.botao("Encerrar a corrida e voltar ao título", Game.ir_para_titulo)
		return
	_menu.botao("Recomeçar a fase", Game.iniciar_fase.bind(id_fase, false))
	_menu.botao("Voltar ao mapa da galáxia", _voltar_mapa.bind(""))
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


## Sombras do sol de acordo com a qualidade (cascatas custam caro na GPU).
func _ajustar_sombra_sol() -> void:
	var q := Game.qualidade()
	sol.shadow_enabled = Game.sombras_ativas()
	sol.directional_shadow_max_distance = [120.0, 150.0, 200.0, 260.0][q]
	sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 3 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sol.directional_shadow_blend_splits = q >= 2
	sol.shadow_bias = 0.04


func _ao_mudar_qualidade() -> void:
	Game.ajustar_ambiente(ambiente)
	_ajustar_sombra_sol()


# -----------------------------------------------------------------------------
#  Descida atmosférica (continuação do pouso feito no mapa)
#  A nave entra na fase ainda dentro das nuvens, bem acima da altitude de
#  combate e de nariz para baixo; as nuvens se abrem do centro para fora e ela
#  nivela sobre a paisagem. Os comandos já respondem durante a descida, mas os
#  canhões só liberam quando a nave nivela.
# -----------------------------------------------------------------------------
const DESCIDA_T := 3.4
const DESCIDA_ALTURA := 30.0
const DESCIDA_PICADA := 0.36
const SHADER_NUVENS_DESCIDA := """
shader_type canvas_item;
uniform vec4 cor : source_color = vec4(0.6, 0.75, 0.9, 1.0);
uniform float abertura = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) { v += a * ruido(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	q.x *= 1.78;
	float r = length(q);
	// perspectiva: as nuvens passam pela câmera, subindo (a nave desce)
	vec2 p = q / (0.45 + r * 0.6) * 1.8 + vec2(TIME * 0.12, TIME * 1.4);
	float n = fbm(p + fbm(p * 0.6 - vec2(0.0, TIME * 0.3)) * 1.3);
	float limiar = abertura * 1.45 - 0.22 - r * 0.28 * abertura;
	float a = smoothstep(limiar - 0.1, limiar + 0.14, n);
	a *= 1.0 - smoothstep(0.86, 1.0, abertura);
	vec3 luz = mix(cor.rgb, vec3(1.0), 0.6);
	vec3 c = mix(cor.rgb * 0.7, luz, smoothstep(0.35, 0.85, n));
	COLOR = vec4(c, clamp(a, 0.0, 1.0));
}
"""
## Mergulho (Nerídia): em vez de nuvens, a superfície do mar vem de encontro à
## câmera, a nave rompe a água num estouro de espuma e atravessa a cortina de
## bolhas, que se abre do centro para fora. abertura: 0 → 1.
const SHADER_MERGULHO := """
shader_type canvas_item;
uniform vec4 cor : source_color = vec4(0.05, 0.4, 0.55, 1.0);
uniform float abertura = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) { v += a * ruido(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}
// uma camada de bolhas num túnel: cada célula pode ter uma bolha (aro + reflexo)
float bolhas(vec2 q, float n_ang, float vel, float semente, float aa) {
	float r = length(q);
	float ang = atan(q.y, q.x) / 6.28318 + 0.5;
	vec2 g = vec2(ang * n_ang, 0.55 / (r + 0.04) + TIME * vel);
	vec2 i = floor(g);
	i.x = mod(i.x, n_ang);
	vec2 f = fract(g) - 0.5;
	float raio = 0.1 + 0.26 * h(i + semente);
	vec2 c = (vec2(h(i + semente + 3.1), h(i + semente + 7.7)) - 0.5) * (0.9 - 2.0 * raio);
	float existe = step(0.42, h(i + semente + 1.3));
	float d = length(f - c);
	float aro = smoothstep(raio, raio - aa, d) * smoothstep(raio - 0.07 - aa, raio - 0.02, d);
	float miolo = smoothstep(raio, raio * 0.4, d) * 0.12;
	float reflexo = smoothstep(raio * 0.32, raio * 0.05, length(f - c - vec2(-0.38, 0.38) * raio));
	return (aro * 0.9 + miolo + reflexo) * existe;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	q.x *= 1.78;
	float r = length(q);
	float t = abertura;
	vec3 fundo = cor.rgb;
	// 1) a superfície se aproxima: ondas, brilho do sol e cáusticas
	float antes = 1.0 - smoothstep(0.15, 0.2, t);
	vec2 sp = q * (2.2 - t * 9.0) + vec2(TIME * 0.2, TIME * 0.35);
	float onda = fbm(sp * 1.6 + fbm(sp * 0.7 + TIME * 0.4) * 1.6);
	float sol = pow(smoothstep(0.55, 0.95, ruido(sp * 9.0 + TIME * 1.3) * onda * 1.6), 3.0);
	vec3 sup = mix(fundo * 0.55, fundo * 1.4 + vec3(0.08, 0.14, 0.16), onda) + vec3(1.0, 0.97, 0.9) * sol * 1.6;
	// 2) o estouro: espuma branca que rasga do centro para fora
	float choque = smoothstep(0.13, 0.19, t) * (1.0 - smoothstep(0.2, 0.46, t));
	float espuma = smoothstep(0.35, 0.8, fbm(q * 3.0 / (0.3 + r) + vec2(0.0, TIME * 3.0)) + choque * 0.35);
	// 3) dentro d'água: cortina de bolhas passando pela câmera
	float depois = smoothstep(0.15, 0.22, t);
	float aa = 0.06;
	float b = bolhas(q, 26.0, 1.8, 0.0, aa) + bolhas(q * 1.13, 41.0, 2.6, 11.0, aa) * 0.8 + bolhas(q * 0.87, 63.0, 3.6, 23.0, aa) * 0.55;
	float limiar = (t - 0.2) / 0.8 * 2.6;
	float aberto = smoothstep(limiar - 0.45, limiar + 0.05, r);
	float fim = 1.0 - smoothstep(0.84, 1.0, t);
	vec3 agua = mix(fundo * 0.9, fundo * 1.6 + 0.06, smoothstep(1.2, 0.0, r));
	vec3 c = agua + vec3(0.85, 0.97, 1.0) * b * 0.85;
	float a_dentro = clamp((0.55 + b * 0.6) * aberto, 0.0, 1.0) * fim * depois;
	// composição
	vec3 cor_final = mix(c, sup, antes);
	cor_final = mix(cor_final, vec3(0.93, 0.98, 1.0), clamp(choque * (0.55 + espuma * 0.6), 0.0, 1.0));
	float alfa = max(antes, max(a_dentro, choque * (0.5 + espuma * 0.5)));
	COLOR = vec4(cor_final, clamp(alfa, 0.0, 1.0));
}
"""
## Fala de Vega quando a X-1 entra no oceano: explica o módulo abissal.
const TEXTO_MODULO_ABISSAL := "Módulo abissal ativo: o gerador de escudo envolveu a nave num campo de pressão e os motores viraram hidrojatos. Lá embaixo a pressão esmaga aço — não encoste o campo nas rochas."
var _descida_mar := false
var _descida_estouro := false
var _descida_t := -1.0
var _descida_k := 0.0
var _descida_veu: ShaderMaterial = null
var _descida_camada: CanvasLayer = null


func _iniciar_descida(cor: Color) -> void:
	_descida_t = 0.0
	_descida_k = 1.0
	trilho.position.y = altura_trilho + DESCIDA_ALTURA
	_descida_camada = CanvasLayer.new()
	_descida_camada.layer = 5
	add_child(_descida_camada)
	var veu := ColorRect.new()
	UI.tela_cheia(veu)
	veu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_descida_mar = tema == "oceano"
	_descida_estouro = false
	var sh := Shader.new()
	sh.code = SHADER_MERGULHO if _descida_mar else SHADER_NUVENS_DESCIDA
	_descida_veu = ShaderMaterial.new()
	_descida_veu.shader = sh
	if _descida_mar:
		cor = Color(0.03, 0.34, 0.48)  # água rasa de Nerídia, iluminada pelo sol
	_descida_veu.set_shader_parameter("cor", Color(cor.r, cor.g, cor.b, 1.0))
	_descida_veu.set_shader_parameter("abertura", 0.0)
	veu.material = _descida_veu
	_descida_camada.add_child(veu)
	jogador.travar_tiro(DESCIDA_T * 0.8)
	Game.sfx.tocar("sopro", -4.0 if not _descida_mar else -8.0, 0.0)
	if not _descida_mar:
		Game.sfx.iniciar_laco("reentrada", -6.0, 0.2, 1.0, self)


func _atualizar_descida(delta: float) -> void:
	_descida_t += delta
	var x := clampf(_descida_t / DESCIDA_T, 0.0, 1.0)
	# desacelera a queda até nivelar (sem tranco no fim)
	_descida_k = 1.0 - x * x * (3.0 - 2.0 * x)
	trilho.position.y = altura_trilho + DESCIDA_ALTURA * _descida_k
	if _descida_veu:
		var ab := clampf(_descida_t / (DESCIDA_T * 0.8), 0.0, 1.0)
		_descida_veu.set_shader_parameter("abertura", ab)
		# mergulho: o instante em que a nave rompe a superfície
		if _descida_mar and not _descida_estouro and ab >= 0.16:
			_descida_estouro = true
			_tremor = maxf(_tremor, 0.55)
			if Game.sfx.sons.has("mergulho"):
				Game.sfx.tocar("mergulho", -2.0, 0.0)
			else:
				Game.sfx.tocar("bomba", -14.0, 0.0)
				Game.sfx.tocar("sopro", -6.0, 0.0)
			hud.aviso("MÓDULO ABISSAL — CAMPO DE PRESSÃO ATIVO", Color(0.4, 0.92, 1.0), 2.4)
	if estado == "jogando" and _descida_k > 0.4:
		_tremor = maxf(_tremor, 0.12 * _descida_k)
	if x >= 1.0:
		_descida_t = -1.0
		_descida_k = 0.0
		trilho.position.y = altura_trilho
		Game.sfx.parar_laco("reentrada", 0.9)
		if _descida_camada:
			_descida_camada.queue_free()
			_descida_camada = null
		_descida_veu = null


## A nave ainda está descendo das nuvens (início da fase vindo do pouso)?
func em_descida() -> bool:
	return _descida_t >= 0.0

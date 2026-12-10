class_name FaunaPlaneta
extends Node3D
## =============================================================================
##  GALÁXIA X — vida selvagem de Arenária e de Cristalis (base comum).
##
##  As subclasses FaunaArenaria e FaunaCristalis dizem QUEM vive em cada
##  planeta (tabela ESP, sorteio por trecho, vozes, ambiente do cenário);
##  aqui fica o COMO: cada bicho (classe Bicho) pensa, anda, reage à nave e
##  aos tiros, e o custo fica limitado como na fauna de Verdânia.
##
##  Modos de comportamento (campo "modo" da tabela):
##    manada  — pasta em grupo; a nave baixa assusta, a manada levanta a
##              cabeça e debanda levantando poeira; o grandão leva tiro,
##              empina e urra antes de fugir (andejo, drusa).
##    casco   — em vez de fugir, a manada se fecha no casco de espelhos
##              quando a nave passa baixo ou o predador chega (broquel).
##    nadador — nada DENTRO da areia (só a nadadeira de fora, rastro de areia),
##              caça dando botes para fora do chão; a nave perto faz ele
##              emergir, sibilar e mergulhar de novo (sulcador).
##    cacador — corre atrás da manada com as lâminas erguidas (talhador).
##    giro    — planador de três asas que gira nas térmicas (girandola); ao
##              morrer cai em autorrotação, como semente.
##    voo     — bando de mariposas atraído pelas luzes da nave, que se
##              dispersa quando ela chega perto (prismela).
##    deriva  — sino que flutua pulsando, coração de cristal aceso (opalina).
##    colosso — o "morro que anda": atravessa o cânion por cima do trilho
##              (a nave passa por baixo da barriga), cada pata acha o chão,
##              solta areia/brilho; só urra e vira a cabeça quando leva tiro.
##
##  Tiros: Area3D na camada de inimigos só nos que estão perto do trilho
##  (meta "entidade" = Bicho, que tem receber_dano). Clarão no ponto do
##  golpe, voz própria, susto; poeira (Arenária) ou estilhaços (Cristalis)
##  na queda. Nunca ferem a nave (sem dano_colisao) e não contam como
##  inimigos: abater dá só um bônus de pontos (fora do Arcade).
##
##  Custo: pose dos ossos todo quadro até 70 m, depois a cada 2 ou 4
##  quadros, nada além de 320 m (o colosso a cada 2 quadros até 1500 m);
##  sombra só de perto; teto de bichos × Game.densidade(); o que fica para
##  trás é liberado; vozes sintetizadas uma vez só, numa thread.
##
##  Depuração: --fauna_teste=andejo,sulcador --fauna_d=400 põe esses bichos
##  a 400 m da largada; --fauna_log lista onde estão e quanto custam;
##  --fauna_dano atira sozinho no bicho mais perto (testa golpes e quedas);
##  --sem_fauna desliga os bichos; --sem_ambiente_vivo desliga redemoinhos,
##  miragem, cardumes de poeira e faíscas (para medir).
## =============================================================================

## Teto de bichos vivos ao mesmo tempo (× Game.densidade()).
const LIMITE_BICHOS := 40
const TAXA_SOM := 16000

var fase: FaseBase
## Tabela de espécies do planeta (preenchida pela subclasse).
var ESP: Dictionary = {}
## "areia" (quedas levantam poeira) ou "cristal" (quedas soltam estilhaços).
var tema_queda := "areia"
## Distâncias (m) onde o colosso cruza o cânion (a subclasse escolhe).
var distancias_colosso: Array = []
var com_bichos := true
var com_ambiente := true
var bichos: Array = []
var _quadro := 0
var _voz_cd := 0.0
var _mat_flash: StandardMaterial3D
var _aquecido := false
var _vozes: Array[AudioStreamPlayer] = []
var _vez := 0
var _us := 0
var _ms_inicio := 0
var _feitos := {}
var _nuvens: Array = []          # [GPUParticles3D, manada, segundos]
var _tarefa := -1
var _ultimo_colosso := -1.0e9

## Vozes sintetizadas (uma vez por execução do jogo): nome -> AudioStreamWAV.
static var _sons: Dictionary = {}
static var _sons_pedidos: Dictionary = {}
static var _cache: Dictionary = {}


# =============================================================================
#  Instalação (chamada pela fase em _configurar_ambiente)
# =============================================================================
func _instalar_em(f: FaseBase) -> void:
	fase = f
	com_bichos = ModelosFaunaAreiaCristal.tem_glb() and not Game.args.has("sem_fauna")
	com_ambiente = not Game.args.has("sem_ambiente_vivo")
	f.add_child(self)


func _ready() -> void:
	_ms_inicio = Time.get_ticks_msec()
	_mat_flash = StandardMaterial3D.new()
	_mat_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_flash.albedo_color = Color(2.2, 1.9, 1.5, 0.55)
	_mat_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.bus = &"Efeitos"
		add_child(p)
		_vozes.append(p)
	if com_bichos:
		_pedir_sons()
	if com_ambiente:
		_ambiente_criar()


func _exit_tree() -> void:
	if _tarefa >= 0:
		WorkerThreadPool.wait_for_task_completion(_tarefa)
		_tarefa = -1
	for b: Bicho in bichos:
		b.liberar()
	bichos.clear()
	_nuvens.clear()


# --- ganchos das subclasses -------------------------------------------------
## Sorteio do que vive no trecho (sem o colosso, que é tratado aqui).
func _povoar(_r: RandomNumberGenerator, _indice: int, _z0: float, _z1: float) -> void:
	pass


## --fauna_teste: põe a espécie pedida perto do ponto z.
func _teste(r: RandomNumberGenerator, e: String, z: float) -> void:
	if not ESP.has(e):
		return
	match str(ESP[e]["modo"]):
		"colosso":
			_colosso(r, e, z - 60.0)
		"giro", "voo", "deriva":
			_bando(r, e, 4, z)
		_:
			_manada(r, e, 4, z, 6.0)


## Nível da água (abaixo dele ninguém pisa). Arenária não tem água.
func _nivel_agua() -> float:
	return -1.0e6


## Até onde, a partir do centro do cânion, o chão ainda é andável.
func _max_ax() -> float:
	return 50.0


## O colosso pode cruzar aqui? (a subclasse evita ruínas e marcos)
func _caminho_livre(_z_a: float, _z_b: float) -> bool:
	return true


## Receitas das vozes do planeta: nome -> receita (ver _sintetizar).
func _receitas() -> Dictionary:
	return {}


func _ambiente_criar() -> void:
	pass


func _ambiente_atualizar(_delta: float, _nave: Vector3) -> void:
	pass


## Shaders e partículas para compilar antes de aparecerem.
func _nome_aquecer() -> String:
	return ""


# =============================================================================
#  Geração por trecho
# =============================================================================
func gerar_trecho(indice: int, z0: float, z1: float) -> void:
	if not com_bichos or fase.terreno == null:
		return
	var r := fase.rng_trecho(indice * 17 + 70003)     # sequência própria: não muda o cenário
	var d := -z0
	if d > fase.comprimento - 60.0 and fase.arcade == null and not fase.exploracao:
		return     # arena do chefe: sem bichos novos
	var zm := (z0 + z1) * 0.5
	if Game.args.has("fauna_teste"):
		var dt := fase.distancia_inicial + float(Game.args.get("fauna_d", "400"))
		if d <= dt and d + 50.0 > dt:
			for e in str(Game.args["fauna_teste"]).split(","):
				_teste(r, e, zm)
		return
	_povoar(r, indice, z0, z1)
	# o colosso: em distâncias escolhidas (cânion centrado, sem ruínas no
	# caminho); surge bem à frente, ainda na bruma, e vem andando
	for dc: float in _distancias_de_colosso(d):
		if _feitos.has(dc):
			continue
		if d + 50.0 > dc - 220.0 and dc > fase.distancia + 160.0:
			_feitos[dc] = true
			for e: String in ESP:
				if str(ESP[e]["modo"]) == "colosso":
					_colosso(r, e, -(dc + 10.0))
					break


## As distâncias da subclasse e, nas incursões sem fim (Arcade, exploração),
## mais um a cada ~1570 m (onde o cânion volta a passar pelo trilho).
func _distancias_de_colosso(d: float) -> Array:
	var lista: Array = distancias_colosso.duplicate()
	if lista.is_empty():
		return lista
	var ultimo: float = lista[lista.size() - 1]
	if fase.arcade != null or fase.exploracao:
		var periodo := PI / 0.004 * 2.0
		var k := int(ceil((d - ultimo) / periodo))
		for j in [k, k + 1]:
			if j <= 0:
				continue
			var dc := snappedf(ultimo + j * periodo, 5.0)
			if _caminho_livre(-dc - 35.0, -dc + 50.0):
				lista.append(dc)
	return lista


func _pode() -> bool:
	return bichos.size() < int(LIMITE_BICHOS * Game.densidade())


## Altura do chão (ou da água, se estiver acima).
func chao(x: float, z: float) -> float:
	return maxf(fase.terreno.altura(x, z), _nivel_agua())


## Chão firme (nem água, nem paredão)?
func chao_ok(x: float, z: float) -> bool:
	var t := fase.terreno
	if t.altura(x, z) < _nivel_agua() + 0.4:
		return false
	return absf(x - t.centro_canion(z)) < _max_ax()


## Manada no chão: posição ao lado do trilho, fora do corredor da nave.
func _manada(r: RandomNumberGenerator, e: String, qtd: int, z: float, espalho: float) -> Dictionary:
	var c: Dictionary = ESP[e]
	var m: Array = c["margem"]
	var livre := float(c.get("livre", 0.0))
	var t := fase.terreno
	var centro := t.centro_canion(z)
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var cx := centro + lado * r.randf_range(float(m[0]), float(m[1]))
	if absf(cx) < livre + espalho:
		lado = -lado
		cx = centro + lado * r.randf_range(float(m[0]), float(m[1]))
		if absf(cx) < livre + espalho:
			cx = signf(cx if cx != 0.0 else lado) * (livre + espalho + r.randf_range(0.0, 6.0))
	cx = clampf(cx, centro - _max_ax() + espalho, centro + _max_ax() - espalho)
	var manada := {"alarme": false, "fuga": 0.0, "membros": [], "lado": signf(cx) if cx != 0.0 else lado, "t": 0.0}
	var rumo := r.randf() * TAU
	for i in qtd:
		if not _pode():
			break
		var x := cx + r.randf_range(-espalho, espalho)
		var zz := z + r.randf_range(-espalho * 1.3, espalho * 1.3)
		var tent := 0
		while not chao_ok(x, zz) and tent < 8:
			x += signf(cx - centro if cx != centro else lado) * 3.0 * (-1.0 if absf(x - centro) > _max_ax() else 1.0)
			tent += 1
		if not chao_ok(x, zz):
			continue
		if absf(x) < livre:
			x = signf(cx) * (livre + r.randf_range(0.0, 4.0))
		var b := _novo(e, r, Vector3(x, 0.0, zz), rumo + r.randf_range(-0.6, 0.6))
		if b == null:
			break
		b.manada = manada
		(manada["membros"] as Array).append(b)
	return manada


## Predador atrás de uma manada (o sulcador nada até ela; o talhador corre).
func _cacada(r: RandomNumberGenerator, e_presa: String, e_cacador: String, z: float, n_presas: int) -> void:
	var presas := _manada(r, e_presa, n_presas, z, 3.5)
	var membros: Array = presas["membros"]
	if membros.is_empty():
		return
	var alvo: Bicho = membros[0]
	var lado: float = presas["lado"]
	for i in r.randi_range(1, 2):
		if not _pode():
			return
		var p := alvo.no.position + Vector3(lado * r.randf_range(5.0, 11.0), 0.0, r.randf_range(14.0, 26.0))
		if not chao_ok(p.x, p.z):
			p.x = alvo.no.position.x + lado * 3.0
		var b := _novo(e_cacador, r, p, 0.0)
		if b == null:
			return
		b.presa = alvo
		b.estado = "cacar"
		b.manada = {"alarme": false, "fuga": 0.0, "membros": [b], "lado": lado, "t": 0.0}
	if str(ESP[e_presa]["modo"]) != "casco":
		presas["alarme"] = true
		presas["fuga"] = 0.0        # fogem para a frente (-Z), longe do predador


## Bando no ar (girandolas, prismelas, opalinas).
func _bando(r: RandomNumberGenerator, e: String, qtd: int, z: float) -> void:
	var c: Dictionary = ESP[e]
	var t := fase.terreno
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var m: Array = c.get("margem", [14.0, 40.0])
	var cx := t.centro_canion(z) + lado * r.randf_range(float(m[0]), float(m[1]))
	var livre := float(c.get("livre", 12.0))
	if absf(cx) < livre:
		cx = signf(cx if cx != 0.0 else lado) * (livre + r.randf_range(0.0, 10.0))
	var h: Array = c.get("altura", [15.0, 35.0])
	var centro := Vector3(cx, chao(cx, z) + r.randf_range(float(h[0]), float(h[1])), z)
	var manada := {"alarme": false, "fuga": 0.0, "membros": [], "lado": signf(cx) if cx != 0.0 else lado, "t": 0.0}
	var modo := str(c["modo"])
	for i in qtd:
		if not _pode():
			return
		var p := centro + Vector3(r.randf_range(-8, 8), r.randf_range(-3, 3), r.randf_range(-8, 8))
		var b := _novo(e, r, p, r.randf() * TAU)
		if b == null:
			return
		b.estado = "voar"
		b.centro_voo = p if modo == "deriva" else centro + Vector3(r.randf_range(-5, 5), r.randf_range(-3, 3), r.randf_range(-5, 5))
		match modo:
			"giro":
				b.raio_voo = r.randf_range(9.0, 18.0)
				b.giro_voo = (0.3 if r.randf() < 0.5 else -0.3) * r.randf_range(0.8, 1.2)
				b.giro_proprio = (1.0 if r.randf() < 0.5 else -1.0) * r.randf_range(1.2, 1.8)
			"voo":
				b.raio_voo = r.randf_range(3.0, 7.0)
				b.giro_voo = (1.1 if r.randf() < 0.5 else -1.1) * r.randf_range(0.7, 1.3)
			_:
				b.raio_voo = 0.0
				b.giro_voo = r.randf_range(-0.08, 0.08)
		b.ang_voo = r.randf() * TAU
		b.manada = manada
		(manada["membros"] as Array).append(b)


## O colosso atravessa o cânion por cima do trilho, vindo na direção da nave.
func _colosso(r: RandomNumberGenerator, e: String, z: float) -> void:
	for b: Bicho in bichos:
		if str(b.cfg["modo"]) == "colosso":
			return      # um de cada vez
	var b := _novo(e, r, Vector3(0.0, 0.0, z), PI)    # de frente para a nave
	if b != null:
		b.estado = "andar"
		b.manada = {"alarme": false, "fuga": 0.0, "membros": [b], "lado": 1.0, "t": 0.0}
		b.rig.terreno = fase.terreno
		b.orientar_colosso(0.0, true)
		_ao_criar_colosso(b)


## A subclasse enfeita o colosso (areia escorrendo, brilho no lombo).
func _ao_criar_colosso(_b: Bicho) -> void:
	pass


func _novo(e: String, r: RandomNumberGenerator, pos: Vector3, rumo: float) -> Bicho:
	if not _aquecido:
		_aquecer()
	var no := ModelosFaunaAreiaCristal.criar("fauna_" + e)
	if no == null:
		return null
	var c: Dictionary = ESP[e]
	var esc: Array = c["escala"]
	var b := Bicho.new()
	b.fauna = self
	b.esp = e
	b.cfg = c
	b.modo = str(c["modo"])
	b.no = no
	b.rig = no.get_meta("rig")
	b.escala = r.randf_range(float(esc[0]), float(esc[1]))
	b.hp = float(c["hp"]) * (0.8 + 0.4 * b.escala / float(esc[1]))
	b.yaw = rumo
	b.yaw_quer = rumo
	b.semente = r.randf() * 100.0
	b.t_decide = r.randf_range(0.5, 5.0)
	no.scale = Vector3.ONE * b.escala
	add_child(no)
	no.position = pos
	b.malha = b.rig.malha
	var vis := float(c["vis"])
	if vis > 0.0:
		b.malha.visibility_range_end = vis
		b.malha.visibility_range_end_margin = 20.0
	b.malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.rig.vel = 0.0
	match b.modo:
		"manada", "casco", "cacador":
			b.rig.pastar_quer = 1.0 if r.randf() < 0.6 else 0.0
			b.orientar(0.0, true)
		"nadador":
			b.estado = "espreitar"
			b.afundar = 1.0
			b.rig.submerso = 1.0
			b.orientar(0.0, true)
			b.criar_rastro()
		"giro", "voo", "deriva":
			b.rig.voando = true
			no.rotation.y = rumo
	bichos.append(b)
	return b


## Compila shaders, pele e partículas antes de os bichos aparecerem (um de
## cada, minúsculo, na frente da câmera por meio segundo).
func _aquecer() -> void:
	_aquecido = true
	if fase.trilho == null:
		return
	var a := ModelosFaunaAreiaCristal.criar(_nome_aquecer())
	if a != null:
		fase.trilho.add_child(a)
		a.position = Vector3(-1.5, -0.5, -12.0)
		get_tree().create_timer(0.5, false).timeout.connect(a.queue_free)
	var p := fase.trilho.global_position + Vector3(1.5, -0.5, -14.0)
	for tipo in ["poeira", "estilhacos", "areia", "brilho"]:
		rajada(p, tipo, 0.02)


# =============================================================================
#  Laço
# =============================================================================
func _process(delta: float) -> void:
	if fase == null or fase.jogador == null:
		return
	_quadro += 1
	var t_ini := Time.get_ticks_usec()
	if _tarefa >= 0 and WorkerThreadPool.is_task_completed(_tarefa):
		WorkerThreadPool.wait_for_task_completion(_tarefa)
		_tarefa = -1
	var nave := fase.jogador.global_position
	if com_ambiente:
		_ambiente_atualizar(delta, nave)
	if not com_bichos:
		return
	_voz_cd = maxf(0.0, _voz_cd - delta)
	var cam := get_viewport().get_camera_3d()
	var olho := cam.global_position if cam != null else nave
	var frente := -cam.global_transform.basis.z if cam != null else Vector3.FORWARD
	var i := bichos.size() - 1
	while i >= 0:
		var b: Bicho = bichos[i]
		if not is_instance_valid(b.no):
			bichos.remove_at(i)
			i -= 1
			continue
		var pos := b.no.global_position
		var colosso := b.modo == "colosso"
		# ficou para trás: some
		if pos.z > nave.z + (150.0 if colosso else 70.0):
			b.liberar()
			bichos.remove_at(i)
			i -= 1
			continue
		b.pensar(delta, nave)
		# animação com nível de detalhe
		var rel := pos - olho
		var dist := rel.length()
		var visivel := dist < 40.0 or rel.dot(frente) > -dist * 0.2
		var cada := 0
		if colosso:
			cada = 2 if dist < 1500.0 else 0
		elif visivel:
			cada = 1 if dist < 70.0 else (2 if dist < 150.0 else (4 if dist < 320.0 else 0))
		b.acum += delta
		if cada > 0 and (_quadro + b.id_quadro) % cada == 0:
			b.rig.atualizar(minf(b.acum, 0.25))
			b.acum = 0.0
			if colosso:
				b.passos()
		# sombra só de perto
		var lim_sombra := 200.0 if colosso else (85.0 if b.cfg["grande"] else 55.0)
		var sombra := dist < lim_sombra and Game.sombras_ativas()
		if sombra != b.sombra:
			b.sombra = sombra
			b.malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# colisão para os tiros só perto do trilho
		var perto := b.vivo and absf(pos.x - nave.x) < 75.0 and pos.z < nave.z + 25.0 and pos.z > nave.z - 330.0
		if perto and b.area == null:
			b.criar_area()
		elif not perto and b.area != null:
			b.area.queue_free()
			b.area = null
		i -= 1
	_atualizar_nuvens(delta)
	_us += Time.get_ticks_usec() - t_ini
	if Game.args.has("fauna_log") and _quadro % 120 == 0:
		_log(nave)
	if Game.args.has("fauna_dano") and _quadro % 45 == 0:
		_dano_teste(nave)


## --fauna_dano (testes): a cada 45 quadros um tiro no bicho vivo mais perto
## da nave (até 220 m à frente) e, de vez em quando, uma bomba nele.
func _dano_teste(nave: Vector3) -> void:
	var alvo: Bicho = null
	var melhor := 220.0
	for b: Bicho in bichos:
		if b.vivo and is_instance_valid(b.no):
			var d := b.no.global_position.distance_to(nave)
			if d < melhor and b.no.global_position.z < nave.z:
				melhor = d
				alvo = b
	if alvo == null:
		return
	var p := alvo.no.global_position + Vector3(0, 1.5 * alvo.escala, 0)
	if _quadro % 450 == 0:
		explosao(p)
	else:
		alvo.receber_dano(4.0, p)
	print("FAUNA_DANO %s %s hp=%.1f d=%.0f" % [alvo.esp, alvo.estado, alvo.hp, melhor])


func _log(nave: Vector3) -> void:
	var t := "FAUNA nave z=%.0f, %d bichos, %d vozes (%.1f s reais), %.3f ms/quadro:" % [nave.z, bichos.size(),
			_sons.size(), (Time.get_ticks_msec() - _ms_inicio) / 1000.0, _us / 120000.0]
	_us = 0
	for b: Bicho in bichos:
		var p := b.no.global_position - nave
		t += " %s(%s %.0f,%.0f,%.0f)" % [b.esp, b.estado, p.x, p.y, p.z]
	print(t)


# =============================================================================
#  Sons
# =============================================================================
func voz(nome: String, volume: float, b: Bicho, prioridade: bool = false) -> void:
	if _voz_cd > 0.0 and not prioridade:
		return
	var s: AudioStreamWAV = _sons.get(nome, null)
	if s == null or fase.jogador == null:
		return
	_voz_cd = 0.45
	var d := b.no.global_position.distance_to(fase.jogador.global_position)
	var colosso := b.modo == "colosso"
	var vol := volume - (clampf((d - 80.0) / 30.0, 0.0, 16.0) if colosso else clampf((d - 30.0) / 12.0, 0.0, 18.0))
	if vol < -40.0:
		return
	var p := _vozes[_vez]
	_vez = (_vez + 1) % _vozes.size()
	p.stream = s
	p.volume_db = vol
	var esc: Array = b.cfg["escala"]
	var media := (float(esc[0]) + float(esc[1])) * 0.5
	p.pitch_scale = clampf(float(b.cfg.get("voz", 1.0)) / sqrt(b.escala / media) * randf_range(0.93, 1.07), 0.4, 2.5)
	p.play()


func _pedir_sons() -> void:
	var rec := _receitas()
	var falta := {}
	for nome: String in rec:
		if not _sons.has(nome) and not _sons_pedidos.has(nome):
			falta[nome] = rec[nome]
			_sons_pedidos[nome] = true
	if falta.is_empty():
		return
	_tarefa = WorkerThreadPool.add_task(_sintetizar_lote.bind(falta), false, "vozes da fauna")


## Roda numa thread: só mexe em dados próprios; entrega cada voz ao laço
## principal assim que fica pronta (as primeiras já soam enquanto o resto sai).
func _sintetizar_lote(receitas: Dictionary) -> void:
	for nome: String in receitas:
		var feito := {}
		feito[nome] = _para_wav(_sintetizar(receitas[nome]))
		FaunaPlaneta._guardar_sons.call_deferred(feito)


## Entrega as vozes prontas (estática: vale mesmo se a fase já acabou).
static func _guardar_sons(feitos: Dictionary) -> void:
	for nome: String in feitos:
		_sons[nome] = feitos[nome]


static func _para_wav(a: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(a.size() * 2)
	for i in a.size():
		bytes.encode_s16(i * 2, int(clampf(a[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = TAXA_SOM
	w.stereo = false
	w.data = bytes
	return w


## Ressonador de dois polos (formante): passa-faixa simples.
class Ress extends RefCounted:
	var b0 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	var y1 := 0.0
	var y2 := 0.0

	func _init(freq: float, q: float) -> void:
		ajustar(freq, q)

	func ajustar(freq: float, q: float) -> void:
		var f := clampf(freq, 20.0, TAXA_SOM * 0.45)
		var r := exp(-PI * f / (q * TAXA_SOM))
		a1 = 2.0 * r * cos(TAU * f / TAXA_SOM)
		a2 = -r * r
		b0 = 1.0 - r

	func passo(x: float) -> float:
		var y := b0 * x + a1 * y1 + a2 * y2
		y2 = y1
		y1 = y
		return y


static func _env(u: float, ataque: float, soltura: float) -> float:
	return smoothstep(0.0, ataque, u) * (1.0 - smoothstep(1.0 - soltura, 1.0, u))


static func _normalizar(a: PackedFloat32Array, pico: float) -> void:
	var m := 0.0001
	for v in a:
		m = maxf(m, absf(v))
	var k := pico / m
	for i in a.size():
		a[i] *= k


static func _curva3(u: float, a: float, b: float, c: float) -> float:
	return lerpf(a, b, smoothstep(0.0, 0.3, u)) if u < 0.3 else lerpf(b, c, smoothstep(0.3, 1.0, u))


## Receitas:
##   ["voz", dur, f_ini, f_meio, f_fim, formante1, formante2, aspereza, sopro, vibrato]
##   ["cristal", dur, [parciais Hz], decaimento, [instantes dos golpes], brilho]
##   ["assobio", dur, f_ini, f_meio, f_fim, sopro, trinado_hz]
##   ["chiado", dur, f_ini, f_fim, q, aspereza]
##   ["estalo", dur, n, freq]
##   ["canto", dur, f0, [[múltiplo, amplitude]...], tremolo]
##   ["baque", dur, f_ini, f_fim, areia]
##   ["estilhaco", dur, n]
##   ["mistura", [receita, ganho], [receita, ganho]...]
static func _sintetizar(rec: Array) -> PackedFloat32Array:
	var tipo := str(rec[0])
	var a := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(rec))
	match tipo:
		"mistura":
			var partes: Array = []
			var n := 0
			for k in range(1, rec.size()):
				var s := _sintetizar(rec[k][0])
				partes.append([s, float(rec[k][1])])
				n = maxi(n, s.size())
			a.resize(n)
			for pr: Array in partes:
				var s: PackedFloat32Array = pr[0]
				for i in s.size():
					a[i] += s[i] * float(pr[1])
			_normalizar(a, 0.85)
		"voz":
			var dur := float(rec[1])
			var n := int(dur * TAXA_SOM)
			a.resize(n)
			var r1 := Ress.new(float(rec[5]), 4.5)
			var r2 := Ress.new(float(rec[6]), 6.0)
			var asper := float(rec[7])
			var sopro := float(rec[8])
			var vib := float(rec[9])
			var f1 := 0.0
			var f2 := 0.0
			var ruido_lp := 0.0
			for i in n:
				var t := float(i) / TAXA_SOM
				var u := t / dur
				var f := _curva3(u, float(rec[2]), float(rec[3]), float(rec[4])) * (1.0 + sin(t * 33.0) * vib + sin(t * 7.0) * vib * 0.5)
				f1 = fmod(f1 + f / TAXA_SOM, 1.0)
				f2 = fmod(f2 + f * 0.5 / TAXA_SOM, 1.0)
				# pulso glotal (dente de serra amaciado) + sub-harmônico áspero
				var src := (2.0 * f1 - 1.0) - 0.6 * sin(TAU * f1) + asper * 0.7 * (2.0 * f2 - 1.0)
				var rn := rng.randf_range(-1.0, 1.0)
				ruido_lp = lerpf(ruido_lp, rn, 0.35)
				var rosnado := ruido_lp * asper * (0.55 + 0.45 * sin(TAU * 31.0 * t))
				var x := src * (1.0 - sopro) + rn * sopro * 1.4 + rosnado
				a[i] = (r1.passo(x) + r2.passo(x) * 0.7) * _env(u, 0.12, 0.35)
			_normalizar(a, 0.8)
		"cristal":
			var dur := float(rec[1])
			var n := int(dur * TAXA_SOM)
			a.resize(n)
			var parciais: Array = rec[2]
			var decai := float(rec[3])
			var golpes: Array = rec[4]
			var brilho := float(rec[5])
			for g: float in golpes:
				var i0 := int(g * TAXA_SOM)
				var amp_g := 1.0 / (1.0 + g * 2.0)
				for k in parciais.size():
					var fk := float(parciais[k]) * rng.randf_range(0.99, 1.01)
					var dk := decai * (1.0 + k * 0.6)
					var ak := amp_g / (1.0 + k * 0.5)
					var ph := rng.randf() * TAU
					for i in range(i0, n):
						var t := float(i - i0) / TAXA_SOM
						var e := exp(-t * dk)
						if e < 0.002:
							break
						a[i] += sin(TAU * fk * t + ph) * e * ak
				for i in range(i0, mini(i0 + 160, n)):
					a[i] += rng.randf_range(-1.0, 1.0) * brilho * (1.0 - float(i - i0) / 160.0)
			_normalizar(a, 0.7)
		"assobio":
			var dur := float(rec[1])
			var n := int(dur * TAXA_SOM)
			a.resize(n)
			var sopro := float(rec[5])
			var trin := float(rec[6])
			var ph := 0.0
			var r1 := Ress.new(float(rec[3]), 8.0)
			for i in n:
				var t := float(i) / TAXA_SOM
				var u := t / dur
				var f := _curva3(u, float(rec[2]), float(rec[3]), float(rec[4])) * (1.0 + (sin(TAU * trin * t) * 0.05 if trin > 0.0 else 0.0))
				ph = fmod(ph + f / TAXA_SOM, 1.0)
				r1.ajustar(f, 8.0)
				var s := sin(TAU * ph) + 0.18 * sin(TAU * ph * 2.0)
				a[i] = (s + r1.passo(rng.randf_range(-1.0, 1.0)) * sopro * 6.0) * _env(u, 0.1, 0.4)
			_normalizar(a, 0.7)
		"chiado":
			var dur := float(rec[1])
			var n := int(dur * TAXA_SOM)
			a.resize(n)
			var r1 := Ress.new(float(rec[2]), float(rec[4]))
			var asper := float(rec[5])
			for i in n:
				var t := float(i) / TAXA_SOM
				var u := t / dur
				if i % 64 == 0:
					r1.ajustar(lerpf(float(rec[2]), float(rec[3]), u), float(rec[4]))
				var am := 1.0 - asper * (0.5 + 0.5 * sin(TAU * 23.0 * t + sin(t * 9.0) * 2.0))
				a[i] = r1.passo(rng.randf_range(-1.0, 1.0)) * am * _env(u, 0.08, 0.45)
			_normalizar(a, 0.7)
		"estalo":
			var dur := float(rec[1])
			var n := int(dur * TAXA_SOM)
			a.resize(n)
			var qtd := int(rec[2])
			var r1 := Ress.new(float(rec[3]), 6.0)
			var marcas := {}
			for k in qtd:
				marcas[int(rng.randf_range(0.0, dur * 0.85) * TAXA_SOM)] = rng.randf_range(0.5, 1.0)
			var impulso := 0.0
			for i in n:
				if marcas.has(i):
					impulso = float(marcas[i])
				var x := rng.randf_range(-1.0, 1.0) * impulso
				impulso *= 0.93
				a[i] = r1.passo(x) + x * 0.3
			_normalizar(a, 0.7)
		"canto":
			var dur := float(rec[1])
			var n := int(dur * TAXA_SOM)
			a.resize(n)
			var f0 := float(rec[2])
			var parciais: Array = rec[3]
			var trem := float(rec[4])
			var fases := PackedFloat32Array()
			fases.resize(parciais.size() * 2)
			for i in n:
				var t := float(i) / TAXA_SOM
				var u := t / dur
				var s := 0.0
				for k in parciais.size():
					var fk := f0 * float(parciais[k][0])
					var ak := float(parciais[k][1]) * (1.0 + trem * sin(TAU * (0.9 + k * 0.37) * t + k))
					fases[k * 2] = fmod(fases[k * 2] + fk / TAXA_SOM, 1.0)
					fases[k * 2 + 1] = fmod(fases[k * 2 + 1] + fk * 1.004 / TAXA_SOM, 1.0)
					s += (sin(TAU * fases[k * 2]) + sin(TAU * fases[k * 2 + 1])) * ak
				a[i] = s * _env(u, 0.25, 0.4)
			_normalizar(a, 0.75)
		"baque":
			var dur := float(rec[1])
			var n := int(dur * TAXA_SOM)
			a.resize(n)
			var areia := float(rec[4])
			var ph := 0.0
			var lp := 0.0
			for i in n:
				var t := float(i) / TAXA_SOM
				var u := t / dur
				var f := lerpf(float(rec[2]), float(rec[3]), sqrt(u))
				ph = fmod(ph + f / TAXA_SOM, 1.0)
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.08)
				a[i] = sin(TAU * ph) * exp(-t * 6.0) + lp * areia * 3.0 * exp(-t * 2.2) * smoothstep(0.0, 0.04, u)
			_normalizar(a, 0.85)
		"estilhaco":
			var dur := float(rec[1])
			var n := int(dur * TAXA_SOM)
			a.resize(n)
			for i in mini(n, 2400):
				a[i] += rng.randf_range(-1.0, 1.0) * exp(-float(i) / 500.0) * 0.8
			for k in int(rec[2]):
				var i0 := int(pow(rng.randf(), 2.0) * dur * 0.5 * TAXA_SOM)
				var fk := rng.randf_range(2200.0, 7800.0)
				var ak := rng.randf_range(0.15, 0.5)
				var dk := rng.randf_range(18.0, 45.0)
				for i in range(i0, n):
					var t := float(i - i0) / TAXA_SOM
					var e := exp(-t * dk)
					if e < 0.003:
						break
					a[i] += sin(TAU * fk * t) * e * ak
			_normalizar(a, 0.75)
	return a


# =============================================================================
#  Efeitos: rajadas de poeira / estilhaços, nuvem das debandadas
# =============================================================================
## Rajada única (one-shot). tam escala tudo (posição, velocidade, grão).
func rajada(pos: Vector3, tipo: String, tam: float, mult: float = 1.0) -> void:
	var p := GPUParticles3D.new()
	var cfg: Array = _cfg_rajada(tipo)
	p.process_material = cfg[0]
	p.draw_pass_1 = cfg[1]
	p.amount = maxi(int(float(cfg[2]) * mult * Game.densidade()), 6)
	p.lifetime = float(cfg[3])
	p.one_shot = true
	p.explosiveness = 0.85
	p.local_coords = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-12, -6, -12), Vector3(24, 24, 24))
	p.scale = Vector3.ONE * maxf(tam, 0.01)
	fase.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.4, false).timeout.connect(p.queue_free)


## [ParticleProcessMaterial, QuadMesh, quantidade, vida] por tipo (em cache).
func _cfg_rajada(tipo: String) -> Array:
	var chave := "rajada_" + tipo
	if _cache.has(chave):
		return _cache[chave]
	var pm := ParticleProcessMaterial.new()
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.albedo_texture = Efeitos.textura_suave()
	var g := Gradient.new()
	var qtd := 30
	var vida := 2.4
	match tipo:
		"poeira":
			# nuvem de areia que sobe devagar e assenta
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 1.2
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 75.0
			pm.initial_velocity_min = 0.8
			pm.initial_velocity_max = 3.2
			pm.gravity = Vector3(0, -0.35, 0)
			pm.damping_min = 0.8
			pm.damping_max = 1.6
			pm.scale_min = 1.4
			pm.scale_max = 3.4
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.scale_curve = _curva_crescer()
			g.set_color(0, Color(0.86, 0.64, 0.42, 0.0))
			g.set_color(1, Color(0.8, 0.58, 0.38, 0.0))
			g.add_point(0.12, Color(0.88, 0.66, 0.44, 0.5))
			g.add_point(0.6, Color(0.82, 0.6, 0.4, 0.3))
			q.size = Vector2(1.0, 1.0)
			qtd = 26
			vida = 2.8
		"areia":
			# jato de areia (bote do sulcador, pata do colosso)
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.6
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 40.0
			pm.initial_velocity_min = 3.0
			pm.initial_velocity_max = 8.0
			pm.gravity = Vector3(0, -9.0, 0)
			pm.scale_min = 0.35
			pm.scale_max = 0.9
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			g.set_color(0, Color(0.9, 0.7, 0.48, 0.75))
			g.set_color(1, Color(0.8, 0.58, 0.38, 0.0))
			g.add_point(0.5, Color(0.86, 0.64, 0.42, 0.55))
			q.size = Vector2(0.8, 0.8)
			qtd = 34
			vida = 1.5
		"estilhacos":
			# lascas de cristal que se espalham em arco-íris
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.8
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 65.0
			pm.initial_velocity_min = 3.5
			pm.initial_velocity_max = 10.0
			pm.gravity = Vector3(0, -12.0, 0)
			pm.scale_min = 0.18
			pm.scale_max = 0.5
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.angular_velocity_min = -540.0
			pm.angular_velocity_max = 540.0
			pm.hue_variation_min = -0.5
			pm.hue_variation_max = 0.5
			g.set_color(0, Color(1.6, 1.3, 2.2, 1.0))
			g.set_color(1, Color(0.6, 0.5, 1.0, 0.0))
			g.add_point(0.6, Color(1.0, 0.85, 1.5, 0.85))
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_texture = textura_losango()
			q.size = Vector2(0.7, 1.1)
			qtd = 40
			vida = 1.6
		"brilho":
			# pó de cristal cintilante (queda em Cristalis, debandada)
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 1.4
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 80.0
			pm.initial_velocity_min = 0.6
			pm.initial_velocity_max = 2.6
			pm.gravity = Vector3(0, -0.2, 0)
			pm.damping_min = 0.5
			pm.damping_max = 1.2
			pm.scale_min = 0.8
			pm.scale_max = 2.2
			pm.scale_curve = _curva_crescer()
			pm.hue_variation_min = -0.12
			pm.hue_variation_max = 0.12
			g.set_color(0, Color(0.7, 0.6, 1.0, 0.0))
			g.set_color(1, Color(0.6, 0.5, 0.95, 0.0))
			g.add_point(0.15, Color(0.78, 0.68, 1.0, 0.4))
			q.size = Vector2(1.0, 1.0)
			qtd = 24
			vida = 2.6
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	q.material = m
	var r := [pm, q, qtd, vida]
	_cache[chave] = r
	return r


static func _curva_crescer() -> CurveTexture:
	if _cache.has("curva_crescer"):
		return _cache["curva_crescer"]
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.35))
	c.add_point(Vector2(0.4, 0.85))
	c.add_point(Vector2(1.0, 1.0))
	var ct := CurveTexture.new()
	ct.curve = c
	_cache["curva_crescer"] = ct
	return ct


## Lasca facetada (losango com borda viva) para os estilhaços.
static func textura_losango() -> ImageTexture:
	if _cache.has("tex_losango"):
		return _cache["tex_losango"]
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := absf((x + 0.5) / n * 2.0 - 1.0)
			var v := absf((y + 0.5) / n * 2.0 - 1.0)
			var d := u * 1.4 + v
			var a := clampf((1.0 - d) * 6.0, 0.0, 1.0)
			var borda := clampf(1.0 - absf(d - 0.85) * 8.0, 0.0, 1.0)
			var l := 0.55 + 0.45 * borda + (0.25 if x < n / 2 else 0.0)
			img.set_pixel(x, y, Color(l, l, l, a))
	var t := ImageTexture.create_from_image(img)
	_cache["tex_losango"] = t
	return t


## Estrela de quatro pontas (cintilação da luz refratada).
static func textura_estrela() -> ImageTexture:
	if _cache.has("tex_estrela"):
		return _cache["tex_estrela"]
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var raio := exp(-absf(u) * 22.0) * exp(-absf(v) * 2.6) + exp(-absf(v) * 22.0) * exp(-absf(u) * 2.6)
			var diag := (exp(-absf(u - v) * 30.0) + exp(-absf(u + v) * 30.0)) * exp(-r * 5.0) * 0.35
			var nucleo := exp(-r * r * 60.0)
			var a := clampf(raio + diag + nucleo, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	var t := ImageTexture.create_from_image(img)
	_cache["tex_estrela"] = t
	return t


## Emissor contínuo (rastro, areia escorrendo, brilho): fica preso a um nó,
## mas as partículas ficam no mundo.
func emissor(tipo: String, qtd: int) -> GPUParticles3D:
	var cfg: Array = _cfg_rajada(tipo)
	var p := GPUParticles3D.new()
	p.process_material = cfg[0]
	p.draw_pass_1 = cfg[1]
	p.amount = maxi(int(qtd * Game.densidade()), 8)
	p.lifetime = float(cfg[3])
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	return p


## A manada debandando levanta uma nuvem que a acompanha.
func nuvem_manada(manada: Dictionary) -> void:
	if manada.has("nuvem") or (manada["membros"] as Array).size() < 2:
		return
	var p := emissor("poeira" if tema_queda == "areia" else "brilho", 34)
	p.amount_ratio = 1.0
	p.explosiveness = 0.0
	add_child(p)
	manada["nuvem"] = p
	_nuvens.append([p, manada, 0.0])


func _atualizar_nuvens(delta: float) -> void:
	var i := _nuvens.size() - 1
	while i >= 0:
		var it: Array = _nuvens[i]
		var p: GPUParticles3D = it[0]
		var manada: Dictionary = it[1]
		it[2] = float(it[2]) + delta
		if not is_instance_valid(p):
			_nuvens.remove_at(i)
			i -= 1
			continue
		var soma := Vector3.ZERO
		var k := 0
		var correndo := false
		for b: Bicho in manada.get("membros", []):
			if b.vivo and is_instance_valid(b.no):
				soma += b.no.global_position
				k += 1
				correndo = correndo or b.vel > b.rig.v_andar * b.escala * 1.2
		if k > 0:
			p.global_position = soma / float(k) + Vector3(0, 0.5, 0)
		var acabou := float(it[2]) > 11.0 or k == 0 or not correndo and float(it[2]) > 2.0
		if acabou and p.emitting:
			p.emitting = false
			get_tree().create_timer(p.lifetime + 0.3, false).timeout.connect(p.queue_free)
			manada.erase("nuvem")
			_nuvens.remove_at(i)
		i -= 1


## Bomba: quem está perto leva dano; quem está longe se assusta e foge.
func explosao(pos: Vector3) -> void:
	if not com_bichos:
		return
	for b: Bicho in bichos.duplicate():
		if not b.vivo:
			continue
		var d := b.no.global_position.distance_to(pos)
		if d < 30.0 + (40.0 if b.modo == "colosso" else 0.0):
			b.receber_dano(14.0, b.no.global_position + Vector3(0, 2, 0))
		elif d < 120.0:
			b.alarmar(pos)


## Bônus de pontos (pelo mesmo placar dos inimigos, mas sem contar abate:
## missões, chefe e Arcade não veem a fauna).
func pontuar(b: Bicho) -> void:
	if fase.arcade != null:
		return
	fase.pontos += int(b.cfg["pontos"])


## O bicho caiu no chão: poeira (Arenária) ou estilhaços (Cristalis) e baque.
func queda(b: Bicho) -> void:
	var p := b.no.global_position
	var grande: bool = b.cfg["grande"]
	var tam := b.escala * float(b.cfg.get("tam_queda", 1.0))
	if tema_queda == "areia":
		rajada(p + Vector3(0, 0.3, 0), "poeira", tam, 1.4 if grande else 1.0)
		if grande:
			rajada(p, "areia", tam * 1.2)
		voz("queda_areia", -6.0 if grande else -12.0, b, true)
	else:
		rajada(p + Vector3(0, 0.6, 0), "estilhacos", tam, 1.5 if grande else 1.0)
		rajada(p + Vector3(0, 0.3, 0), "brilho", tam)
		voz("queda_cristal", -5.0 if grande else -11.0, b, true)


# =============================================================================
#  Um bicho
# =============================================================================
class Bicho extends RefCounted:
	static var _contador := 0
	var fauna: FaunaPlaneta
	var esp := ""
	var modo := "manada"
	var cfg: Dictionary
	var no: Node3D
	var rig: ModelosFaunaAreiaCristal.Rig
	var malha: MeshInstance3D
	var area: Area3D = null
	var manada: Dictionary = {}
	var escala := 1.0
	var hp := 1.0
	var vivo := true
	var estado := "pastar"
	var t_estado := 0.0
	var t_decide := 2.0
	var t_vida := 0.0
	var yaw := 0.0
	var yaw_quer := 0.0
	var vel := 0.0
	var vel_quer := 0.0
	var correr := 0.0
	var semente := 0.0
	var acum := 0.0
	var id_quadro := 0
	var sombra := false
	var flash := 0.0
	var bravo := false
	var presa: Bicho = null
	var olhar_t := 0.0
	var tentativas := 0
	# voo / giro / deriva
	var centro_voo := Vector3.ZERO
	var raio_voo := 20.0
	var ang_voo := 0.0
	var giro_voo := 0.3
	var giro_proprio := 1.4
	var giro_corpo := 0.0
	var vy := 0.0
	var tombo := Vector3.ZERO
	var fuga_voo := Vector3.ZERO
	# chão
	var _incl := Vector2.ZERO
	var _t_chao := 0.0
	# nadador
	var afundar := 0.0
	var afundar_quer := 1.0
	var rastro: GPUParticles3D = null
	var bote_v := Vector3.ZERO
	# colosso
	var _ph_pata: Array = []
	var t_canto := 0.0
	var t_chamado := 0.0
	var extra: GPUParticles3D = null

	func _init() -> void:
		_contador += 1
		id_quadro = _contador % 4

	func liberar() -> void:
		if is_instance_valid(no):
			no.queue_free()
		area = null
		presa = null
		manada = {}

	func frente() -> Vector3:
		return Vector3(-sin(yaw), 0.0, -cos(yaw))

	## Brilho dos cristais do corpo (crista, coração, geodos): só nas espécies
	## que têm cristal (o parâmetro "canto" por instância do shader CRISTAL).
	func _brilho(v: float) -> void:
		if cfg.get("brilha", false):
			rig.canto = v

	## Alinha o bicho ao chão (um pouco inclinado na encosta); o nadador
	## fica afundado na areia.
	func orientar(dt: float, ja: bool = false) -> void:
		var t := fauna.fase.terreno
		var p := no.position
		var a := float(cfg["a"]) * escala
		var f := frente()
		var di := Vector3(-f.z, 0.0, f.x)
		var hf := t.altura(p.x + f.x * a, p.z + f.z * a)
		var hb := t.altura(p.x - f.x * a, p.z - f.z * a)
		var hr := t.altura(p.x + di.x * a * 0.6, p.z + di.z * a * 0.6)
		var hl := t.altura(p.x - di.x * a * 0.6, p.z - di.z * a * 0.6)
		var hc := t.altura(p.x, p.z)
		var alvo := Vector2(clampf(atan2(hf - hb, 2.0 * a) * 0.75, -0.35, 0.35), clampf(atan2(hl - hr, 1.2 * a) * 0.5, -0.2, 0.2))
		_incl = alvo if ja else _incl.lerp(alvo, 1.0 - exp(-4.0 * dt))
		var y := minf(minf(hf, hb), hc) * 0.35 + hc * 0.65
		if modo == "nadador":
			y -= afundar * float(cfg.get("fundo", 0.8)) * escala
		no.position.y = y
		no.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _incl.x) * Basis(Vector3.BACK, _incl.y)
		no.scale = Vector3.ONE * escala

	## O colosso se apoia no chão médio sob as quatro patas.
	func orientar_colosso(dt: float, ja: bool = false) -> void:
		var t := fauna.fase.terreno
		var p := no.position
		var f := frente()
		var di := Vector3(-f.z, 0.0, f.x)
		var lx := float(cfg.get("pata_x", 11.0)) * escala
		var lz := float(cfg.get("pata_z", 8.0)) * escala
		var hfd := t.altura(p.x + f.x * lz + di.x * lx, p.z + f.z * lz + di.z * lx)
		var hfe := t.altura(p.x + f.x * lz - di.x * lx, p.z + f.z * lz - di.z * lx)
		var htd := t.altura(p.x - f.x * lz + di.x * lx, p.z - f.z * lz + di.z * lx)
		var hte := t.altura(p.x - f.x * lz - di.x * lx, p.z - f.z * lz - di.z * lx)
		var media := (hfd + hfe + htd + hte) * 0.25
		var alvo := Vector2(clampf(atan2((hfd + hfe) - (htd + hte), 4.0 * lz) * 0.5, -0.1, 0.1), clampf(atan2((hfe + hte) - (hfd + htd), 4.0 * lx) * 0.4, -0.08, 0.08))
		_incl = alvo if ja else _incl.lerp(alvo, 1.0 - exp(-1.5 * dt))
		var y_alvo := media
		no.position.y = y_alvo if ja else lerpf(no.position.y, y_alvo, 1.0 - exp(-2.0 * dt))
		no.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _incl.x) * Basis(Vector3.BACK, _incl.y)
		no.scale = Vector3.ONE * escala

	func alarmar(origem: Vector3) -> void:
		if manada.is_empty():
			return
		if not manada["alarme"]:
			manada["alarme"] = true
			manada["t"] = 0.0
			var c := no.global_position
			var fuga := Vector3(c.x - origem.x, 0.0, c.z - origem.z)
			# para longe da nave e do corredor dela, nunca para dentro d'água
			fuga.x += float(manada.get("lado", 1.0)) * 25.0
			manada["fuga"] = atan2(-fuga.x, -fuga.z)

	# ------------------------------------------------------------------
	func pensar(dt: float, nave: Vector3) -> void:
		t_estado += dt
		t_vida += dt
		flash = maxf(0.0, flash - dt)
		if flash <= 0.0 and malha.material_overlay != null:
			malha.material_overlay = null
		olhar_t = maxf(0.0, olhar_t - dt)
		var pos := no.global_position
		var d_nave := pos.distance_to(nave)
		rig.olhar_alvo = nave
		match modo:
			"giro":
				_pensar_giro(dt, d_nave)
				return
			"voo":
				_pensar_bando(dt, nave, d_nave)
				return
			"deriva":
				_pensar_deriva(dt, d_nave)
				return
			"colosso":
				_pensar_colosso(dt, d_nave)
				return
		match estado:
			"morrendo":
				_morrendo(dt)
				return
			"morto":
				return
		var baixa := nave.y - pos.y < 34.0
		# a nave passando baixo assusta a manada
		var al := float(cfg["alarme"])
		if vivo and baixa and d_nave < al and nave.z < pos.z + 40.0 and not manada.is_empty() and not manada["alarme"]:
			alarmar(nave)
			if modo == "manada" or modo == "casco":
				fauna.voz(esp + "_chamado", -10.0, self)
		var alarme: bool = vivo and not manada.is_empty() and manada["alarme"]
		if modo == "nadador":
			_pensar_nadador(dt, nave, d_nave, baixa)
			return
		match estado:
			"pastar", "andar":
				rig.olhar_quer = 1.0 if d_nave < 160.0 else 0.0
				t_decide -= dt
				if t_decide <= 0.0:
					t_decide = randf_range(2.5, 7.0)
					if randf() < 0.45:
						estado = "andar"
						yaw_quer = yaw + randf_range(-0.9, 0.9)
					else:
						estado = "pastar"
				vel_quer = rig.v_andar * escala * (0.8 if estado == "andar" else 0.0)
				rig.pastar_quer = 1.0 if estado == "pastar" and d_nave > 90.0 else 0.0
				rig.agachar_quer = 0.0
				_brilho(0.12 + 0.08 * sin(t_vida * 1.3 + semente))
				correr = 0.0
				if alarme:
					_mudar("encolher" if modo == "casco" else "alerta")
			"alerta":
				vel_quer = 0.0
				rig.olhar_quer = 1.0
				rig.pastar_quer = 0.0
				rig.alerta = 1.0
				_brilho(0.9)     # drusa: a crista acende no alerta
				if t_estado > 0.45 + fmod(semente, 0.6):
					_mudar("fugir")
					fauna.nuvem_manada(manada)
					if cfg["grande"]:
						fauna.voz(esp + "_urro", -12.0, self)
			"encolher":
				# broquel: fecha-se no casco de espelhos até a nave passar
				vel_quer = 0.0
				correr = 0.0
				rig.pastar_quer = 0.0
				rig.agachar_quer = 1.0
				rig.olhar_quer = 0.5
				rig.alerta = 1.0
				if t_estado > 2.5 + fmod(semente, 1.5) and (nave.z < pos.z - 30.0 or d_nave > al * 1.4):
					var ameaca := false
					for b: Bicho in fauna.bichos:
						if b.presa != null and b.presa.manada == manada and b.vivo and b.no.global_position.distance_to(pos) < 25.0:
							ameaca = true
							break
					if not ameaca:
						manada["alarme"] = false
						rig.agachar_quer = 0.0
						rig.alerta = 0.0
						_mudar("pastar")
			"fugir":
				yaw_quer = float(manada.get("fuga", yaw)) + sin(semente) * 0.35
				correr = 1.0
				vel_quer = rig.v_correr * escala * (0.85 + 0.15 * sin(semente * 3.0))
				rig.olhar_quer = 0.4 if d_nave < 60.0 else 0.0
				rig.pastar_quer = 0.0
				rig.agachar_quer = 0.0
				rig.alerta = 1.0
				_brilho(0.45)
				if t_estado > 9.0 + fmod(semente, 4.0):
					manada["alarme"] = false
					rig.alerta = 0.0
					_mudar("pastar")
			"bravo":
				vel_quer = 0.0
				rig.empinar_quer = 1.0 if t_estado < 1.3 else 0.0
				rig.boca_quer = 1.0 if t_estado < 1.5 else 0.0
				rig.olhar_quer = 1.0
				_brilho(1.0)
				olhar_t = 2.0
				if t_estado > 1.9:
					rig.empinar_quer = 0.0
					rig.boca_quer = 0.0
					_mudar("fugir")
					fauna.nuvem_manada(manada)
			"cacar":
				_cacar(dt, d_nave)
		_evitar(pos)
		_mover(dt)

	func _mudar(e: String) -> void:
		estado = e
		t_estado = 0.0

	## Não entra no corredor da nave, na água nem sobe o paredão.
	func _evitar(pos: Vector3) -> void:
		var t := fauna.fase.terreno
		var f := frente()
		var a := 6.0 * escala
		var ax := pos.x + f.x * a
		var az := pos.z + f.z * a
		var c := t.centro_canion(pos.z)
		var lado := signf(pos.x - c) if pos.x != c else 1.0
		var livre := float(cfg.get("livre", 0.0))
		if livre > 0.0 and absf(ax) < livre:
			yaw_quer = atan2(-signf(pos.x) if pos.x != 0.0 else -lado, -f.z * 0.5)
			return
		if t.altura(ax, az) < fauna._nivel_agua() + 0.5:
			yaw_quer = atan2(-lado, -f.z * 0.3)          # vira para longe da água
		elif absf(ax - t.centro_canion(az)) > fauna._max_ax() - 4.0:
			yaw_quer = atan2(lado, -signf(f.z) if f.z != 0.0 else -1.0)   # paredão: segue o vale

	func _mover(dt: float) -> void:
		var giro := 1.6 if correr > 0.5 else 0.9
		yaw = lerp_angle(yaw, yaw_quer, 1.0 - exp(-giro * dt))
		vel = move_toward(vel, vel_quer, (6.0 if correr > 0.5 else 2.5) * escala * dt)
		if vel > 0.01:
			no.position += frente() * vel * dt
		rig.vel = vel / escala
		rig.correr = move_toward(rig.correr, correr, dt * 1.5)
		_t_chao -= dt
		if vel > 0.01 or _t_chao <= 0.0 or modo == "nadador":
			_t_chao = 0.5
			orientar(dt if vel > 0.01 else 0.5)

	func _cacar(dt: float, d_nave: float) -> void:
		correr = 1.0
		rig.alerta = 1.0
		if presa == null or not presa.vivo or not is_instance_valid(presa.no) or t_estado > 12.0:
			presa = null
			correr = 0.0
			rig.empinar_quer = 0.0
			_mudar("andar")
			yaw_quer = yaw + PI * 0.7
			return
		var v := presa.no.global_position - no.global_position
		v.y = 0.0
		var dist := v.length()
		yaw_quer = atan2(-v.x, -v.z)
		vel_quer = rig.v_correr * escala * (0.9 if dist > 6.0 else 0.35)
		rig.olhar_alvo = presa.no.global_position + Vector3(0, 1.0, 0)
		rig.olhar_quer = 1.0
		rig.boca_quer = 0.7 if dist < 9.0 else 0.0
		# golpe das lâminas: ergue os braços em foice e baixa
		var golpe := dist < 5.5 * escala and fmod(t_estado, 1.6) < 0.55
		rig.empinar_quer = 1.0 if golpe else 0.0
		if golpe and fmod(t_estado, 1.6) < dt * 1.5:
			fauna.voz(esp + "_chamado", -12.0, self)
			presa.alarmar(no.global_position)
			presa.rig.assustar(1.0)
		if d_nave < 50.0 and fauna.fase.jogador.global_position.y - no.global_position.y < 25.0:
			presa = null
			rig.empinar_quer = 0.0
			alarmar(fauna.fase.jogador.global_position)
			_mudar("bravo")
			fauna.voz(esp + "_urro", -8.0, self)

	# ------------------------------------------------------------------
	#  nadador (sulcador): dentro da areia, botes para fora
	# ------------------------------------------------------------------
	func _pensar_nadador(dt: float, nave: Vector3, d_nave: float, baixa: bool) -> void:
		var pos := no.global_position
		var t := fauna.fase.terreno
		# a nave baixa e perto: emerge e sibila (uma vez), depois mergulha e foge
		if vivo and baixa and d_nave < float(cfg["alarme"]) and not bravo and estado in ["espreitar", "cacar"]:
			bravo = true
			_mudar("emergir")
			fauna.voz(esp + "_urro", -8.0, self, true)
		match estado:
			"espreitar":
				afundar_quer = 1.0
				correr = 0.0
				t_decide -= dt
				if t_decide <= 0.0:
					t_decide = randf_range(2.0, 5.0)
					yaw_quer = yaw + randf_range(-1.2, 1.2)
				vel_quer = rig.v_andar * escala
				rig.olhar_quer = 0.0
				rig.boca_quer = 0.0
			"cacar":
				afundar_quer = 1.0
				correr = 1.0
				if presa == null or not presa.vivo or not is_instance_valid(presa.no) or tentativas >= 3 or t_estado > 14.0:
					presa = null
					_mudar("espreitar")
					yaw_quer = yaw + PI
				else:
					var v := presa.no.global_position - pos
					v.y = 0.0
					yaw_quer = atan2(-v.x, -v.z)
					vel_quer = rig.v_correr * escala * (0.75 if v.length() > 12.0 else 0.5)
					if v.length() < 8.0 * escala and t_estado > 1.2:
						# bote: salta para fora da areia contra o casco
						_mudar("bote")
						tentativas += 1
						var dir := v.normalized()
						bote_v = dir * (7.0 + v.length() * 0.6) + Vector3(0, 7.5, 0)
						afundar = 0.0
						afundar_quer = 0.0
						rig.boca_quer = 1.0
						fauna.rajada(pos + Vector3(0, 0.4, 0), "areia", escala)
						fauna.voz(esp + "_chamado", -10.0, self)
						presa.alarmar(pos)
						presa.rig.assustar(1.0)
			"bote":
				bote_v.y -= 18.0 * dt
				no.position += bote_v * dt
				var h := t.altura(no.position.x, no.position.z)
				var horiz := Vector2(bote_v.x, bote_v.z).length()
				no.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, clampf(atan2(bote_v.y, horiz), -0.8, 0.8))
				no.scale = Vector3.ONE * escala
				rig.empinar_quer = 0.0
				rig.vel = horiz / escala
				rig.correr = 1.0
				if bote_v.y < 0.0 and no.position.y <= h:
					no.position.y = h
					fauna.rajada(no.global_position + Vector3(0, 0.3, 0), "areia", escala * 1.2)
					rig.boca_quer = 0.0
					afundar_quer = 1.0
					vel = rig.v_andar * escala
					_mudar("cacar")
				_rastro(dt)
				return
			"emergir":
				afundar_quer = 0.0
				vel_quer = 0.0
				rig.olhar_quer = 1.0
				rig.empinar_quer = 1.0 if t_estado < 1.1 else 0.0
				rig.boca_quer = 1.0 if t_estado < 1.3 else 0.0
				olhar_t = 2.0
				if t_estado > 1.6:
					rig.empinar_quer = 0.0
					rig.boca_quer = 0.0
					presa = null
					_mudar("fugir")
			"fugir":
				afundar_quer = 1.0
				correr = 1.0
				var c := no.global_position
				var fuga := Vector3(c.x - nave.x, 0.0, c.z - nave.z - 30.0)
				yaw_quer = atan2(-fuga.x, -fuga.z)
				vel_quer = rig.v_correr * escala
				rig.olhar_quer = 0.0
				if t_estado > 7.0:
					_mudar("espreitar")
		afundar = move_toward(afundar, afundar_quer, dt * (2.2 if afundar_quer < afundar else 1.2))
		rig.submerso = afundar
		_evitar(pos)
		_mover(dt)
		_rastro(dt)

	func criar_rastro() -> void:
		rastro = fauna.emissor("areia", 22)
		rastro.amount_ratio = 0.0
		rastro.position = rig.ponto_repouso("tronco") + Vector3(0, 0.7, 0)
		no.add_child(rastro)

	func _rastro(_dt: float) -> void:
		if rastro == null:
			return
		var k := 0.0
		if vivo and afundar > 0.4:
			k = clampf(vel / (rig.v_correr * escala), 0.15, 1.0)
		rastro.amount_ratio = k
		rastro.emitting = k > 0.0

	# ------------------------------------------------------------------
	#  girandola: gira nas térmicas; morta, cai em autorrotação
	# ------------------------------------------------------------------
	func _pensar_giro(dt: float, d_nave: float) -> void:
		rig.voando = true
		if estado == "cair":
			vy = maxf(vy - 9.0 * dt, -6.5)
			giro_corpo += dt * lerpf(3.0, 9.0, minf(t_estado, 1.0)) * signf(giro_proprio)
			no.position += Vector3(tombo.x, vy, tombo.z) * dt
			tombo = tombo.move_toward(Vector3.ZERO, dt * 2.0)
			rig.morte = minf(1.0, rig.morte + dt * 1.2)
			var h := fauna.chao(no.position.x, no.position.z)
			if no.position.y <= h + 0.5:
				no.position.y = h + 0.5
				_mudar("morto")
				no.basis = Basis(Vector3.UP, giro_corpo) * Basis(Vector3.BACK, 1.2)
				no.scale = Vector3.ONE * escala
				rig.bater = 0.0
				fauna.queda(self)
			else:
				no.basis = Basis(Vector3.UP, giro_corpo) * Basis(Vector3.RIGHT, sin(t_estado * 6.0) * 0.25)
				no.scale = Vector3.ONE * escala
			return
		if estado == "morto":
			return
		if not manada.is_empty() and not manada["alarme"] and d_nave < float(cfg["alarme"]):
			manada["alarme"] = true
			fauna.voz(esp + "_chamado", -10.0, self)
		var fugindo: bool = not manada.is_empty() and manada["alarme"]
		var w := giro_voo * (1.7 if fugindo else 1.0)
		ang_voo += w * dt
		if fugindo:
			centro_voo.y += dt * 5.0
			centro_voo.x += float(manada.get("lado", 1.0)) * dt * 6.0
		# térmica: sobe girando, depois plana descendo
		var termica := sin(t_vida * 0.21 + semente) * 5.0
		var alvo := centro_voo + Vector3(cos(ang_voo) * raio_voo, termica + sin(ang_voo * 1.7 + semente) * 1.5, sin(ang_voo) * raio_voo)
		var v := alvo - no.position
		no.position += v * minf(1.0, dt * 1.6)
		giro_corpo += dt * giro_proprio * (2.4 if fugindo else 1.0)
		rig.bater = 1.0 if fugindo else 0.35 + 0.25 * sin(t_vida * 0.5 + semente)
		rig.correr = 1.0 if fugindo else 0.0
		rig.olhar_quer = 1.0 if d_nave < 90.0 else 0.0
		# inclina para dentro da curva
		var radial := Vector3(cos(ang_voo), 0.0, sin(ang_voo))
		var eixo := radial.cross(Vector3.UP).normalized()
		var lean := clampf(-w * raio_voo * 0.03, -0.25, 0.25)
		no.basis = Basis(eixo, lean) * Basis(Vector3.UP, giro_corpo)
		no.scale = Vector3.ONE * escala

	# ------------------------------------------------------------------
	#  bando (prismela): atraído pelas luzes, dispersa quando a nave chega
	# ------------------------------------------------------------------
	func _pensar_bando(dt: float, nave: Vector3, d_nave: float) -> void:
		rig.voando = true
		if estado == "cair":
			vy -= 12.0 * dt
			no.position.y += vy * dt
			no.position += tombo * dt
			no.rotate_object_local(Vector3.FORWARD, dt * 6.0)
			no.rotate_object_local(Vector3.RIGHT, dt * 2.5)
			rig.morte = minf(1.0, rig.morte + dt * 2.0)
			var h := fauna.chao(no.position.x, no.position.z)
			if no.position.y <= h + 0.15:
				no.position.y = h + 0.15
				_mudar("morto")
				no.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI * 0.42)
				no.scale = Vector3.ONE * escala
				rig.bater = 0.0
				fauna.queda(self)
			return
		if estado == "morto":
			return
		var alarme: bool = not manada.is_empty() and manada["alarme"]
		if not alarme and d_nave < float(cfg["alarme"]):
			manada["alarme"] = true
			alarme = true
			fauna.voz(esp + "_urro", -12.0, self)
		if alarme:
			# dispersa: cada uma para um lado, subindo
			if fuga_voo == Vector3.ZERO:
				var dirf := no.global_position - nave
				dirf.y = 0.0
				dirf = dirf.normalized() if dirf.length() > 0.1 else Vector3.RIGHT
				fuga_voo = (dirf + Vector3(randf_range(-0.5, 0.5), randf_range(0.4, 1.0), randf_range(-0.6, 0.2))).normalized()
			centro_voo += fuga_voo * dt * 14.0
		elif d_nave < 170.0 and nave.z < no.global_position.z + 10.0:
			# as luzes da nave atraem: o bando chega perto do caminho dela
			var lado := float(manada.get("lado", 1.0))
			var atrai := Vector3(nave.x + lado * 8.0, nave.y + 2.0, centro_voo.z)
			centro_voo = centro_voo.move_toward(atrai, dt * 9.0)
		ang_voo += giro_voo * dt * (2.0 if alarme else 1.0)
		# voo de mariposa: círculo + tremido
		var tremido := Vector3(sin(t_vida * 3.1 + semente) * 1.2, sin(t_vida * 4.3 + semente * 2.0) * 0.9, cos(t_vida * 2.7 + semente) * 1.2)
		var alvo := centro_voo + Vector3(cos(ang_voo) * raio_voo, 0.0, sin(ang_voo) * raio_voo) + tremido
		var v := alvo - no.position
		var dir := v.normalized() if v.length() > 0.01 else frente()
		no.position += v * minf(1.0, dt * 2.6)
		var yq := atan2(-dir.x, -dir.z)
		var antes := yaw
		yaw = lerp_angle(yaw, yq, 1.0 - exp(-4.0 * dt))
		var w := wrapf(yaw - antes, -PI, PI) / maxf(dt, 0.001)
		rig.inclinar = lerpf(rig.inclinar, clampf(-w * 0.25, -0.6, 0.6), 1.0 - exp(-3.0 * dt))
		rig.bater = 1.0
		rig.correr = 1.0 if alarme else 0.3
		rig.olhar_quer = 1.0 if d_nave < 60.0 else 0.0
		no.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, clampf(v.y * 0.08, -0.4, 0.4))
		no.scale = Vector3.ONE * escala

	# ------------------------------------------------------------------
	#  deriva (opalina): pulsa e flutua; morta, murcha e desce
	# ------------------------------------------------------------------
	func _pensar_deriva(dt: float, d_nave: float) -> void:
		rig.voando = true
		var pulso := pow(0.5 + 0.5 * sin(TAU * rig.fase), 1.6)
		if estado == "cair":
			vy = move_toward(vy, -2.2, dt * 1.2)
			no.position.y += vy * dt
			rig.morte = minf(1.0, rig.morte + dt * 0.5)
			_brilho(0.0)
			rig.correr = 0.0
			var h := fauna.chao(no.position.x, no.position.z)
			if no.position.y <= h + 0.6:
				no.position.y = h + 0.6
				_mudar("morto")
				fauna.queda(self)
			return
		if estado == "morto":
			if fauna.fase.terreno.altura(no.position.x, no.position.z) < fauna._nivel_agua():
				no.position.y -= dt * 0.5     # afunda devagar no lago
			return
		var alarme: bool = not manada.is_empty() and manada["alarme"]
		if not alarme and d_nave < float(cfg["alarme"]):
			manada["alarme"] = true
			alarme = true
			fauna.voz(esp + "_chamado", -11.0, self)
		yaw += giro_voo * dt
		var vel_d := (0.35 + 1.5 * pulso) * escala * (2.0 if alarme else 1.0)
		no.position += frente() * vel_d * dt * 0.6
		var y_alvo := centro_voo.y + sin(t_vida * 0.3 + semente) * 2.0 + (t_estado * 1.5 if alarme else 0.0)
		no.position.y = lerpf(no.position.y, y_alvo + pulso * 0.4, 1.0 - exp(-1.2 * dt))
		if alarme:
			no.position.x += float(manada.get("lado", 1.0)) * dt * 2.5
		rig.correr = 1.0 if alarme else 0.0
		_brilho(0.25 + 0.55 * pulso + (0.3 if alarme else 0.0))
		rig.olhar_quer = 1.0 if d_nave < 120.0 else 0.0
		no.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, sin(t_vida * 0.4 + semente) * 0.07) * Basis(Vector3.BACK, cos(t_vida * 0.33 + semente) * 0.06)
		no.scale = Vector3.ONE * escala

	# ------------------------------------------------------------------
	#  colosso: atravessa por cima do trilho; só reage
	# ------------------------------------------------------------------
	func _pensar_colosso(dt: float, d_nave: float) -> void:
		var perto := d_nave < 470.0
		vel_quer = rig.v_andar * escala * (0.9 if perto else 0.0)
		correr = 0.0
		rig.olhar_quer = 1.0 if olhar_t > 0.0 or d_nave < 220.0 else 0.0
		rig.boca_quer = 1.0 if olhar_t > 4.2 else 0.0
		yaw_quer = PI
		# chamado / canto de tempos em tempos (de longe, para anunciar)
		t_chamado -= dt
		if t_chamado <= 0.0 and d_nave < 900.0:
			t_chamado = randf_range(7.0, 11.0)
			if cfg.get("canta", false):
				t_canto = 3.4
			fauna.voz(esp + "_chamado", -4.0, self, true)
		t_canto = maxf(0.0, t_canto - dt)
		if cfg.get("canta", false):
			rig.canto = maxf(clampf(t_canto / 1.0, 0.0, 1.0) * 1.0, 0.18 + 0.08 * sin(t_vida * 0.9))
			rig.boca_quer = maxf(rig.boca_quer, 0.5 if t_canto > 0.6 else 0.0)
			if extra != null:
				extra.amount_ratio = clampf(rig.canto, 0.1, 1.0)
		var giro := 0.5
		yaw = lerp_angle(yaw, yaw_quer, 1.0 - exp(-giro * dt))
		vel = move_toward(vel, vel_quer, 1.2 * escala * dt)
		if vel > 0.01:
			no.position += frente() * vel * dt
		rig.vel = vel / escala
		rig.correr = 0.0
		orientar_colosso(dt)

	## Patas do colosso tocando o chão: poeira, baque e um leve tremor.
	func passos() -> void:
		if rig.pernas.is_empty() or vel < 0.05:
			return
		if _ph_pata.is_empty():
			for pe: Dictionary in rig.pernas:
				_ph_pata.append(0.5)
		var nave := fauna.fase.jogador.global_position
		var d := no.global_position.distance_to(nave)
		for k in rig.pernas.size():
			var pe: Dictionary = rig.pernas[k]
			var ph := fmod(rig.fase + lerpf(float(pe["fa"]), float(pe["fc"]), rig.correr), 1.0)
			var antes: float = _ph_pata[k]
			_ph_pata[k] = ph
			if ph < antes and d < 700.0:
				var a: int = pe["a"]
				var wp := no.global_transform * rig.G(a).origin
				wp.y = fauna.fase.terreno.altura(wp.x, wp.z)
				fauna.rajada(wp + Vector3(0, 0.5, 0), "poeira" if fauna.tema_queda == "areia" else "brilho", escala * 1.5, 1.2)
				if d < 260.0:
					fauna.voz("passo_colosso", -8.0, self, true)
				if d < 90.0:
					fauna.fase.tremer(0.06)

	# ------------------------------------------------------------------
	#  Tiros
	# ------------------------------------------------------------------
	func criar_area() -> void:
		area = Area3D.new()
		area.collision_layer = GameData.CAMADA_INIMIGO
		area.collision_mask = 0
		area.monitoring = false
		area.set_meta("entidade", self)
		var rc := float(cfg["corpo"])
		if rig.o.has("ombro") and rig.o.has("quadril"):
			# corpo: caixa entre o quadril e o ombro
			var q := rig.ponto_repouso("quadril")
			var o := rig.ponto_repouso("ombro")
			var forma := CollisionShape3D.new()
			var caixa := BoxShape3D.new()
			caixa.size = Vector3(rc * 2.0, rc * 1.9, absf(q.z - o.z) + rc * 2.0)
			forma.shape = caixa
			forma.position = (q + o) * 0.5
			area.add_child(forma)
		else:
			var forma := CollisionShape3D.new()
			var s := SphereShape3D.new()
			s.radius = rc
			forma.shape = s
			forma.position = rig.ponto_repouso("tronco")
			area.add_child(forma)
		for f: Array in cfg["formas"]:
			var e := CollisionShape3D.new()
			var s := SphereShape3D.new()
			s.radius = float(f[1])
			e.shape = s
			e.position = rig.ponto_repouso(str(f[0]))
			area.add_child(e)
		if cfg.has("disco"):
			var dsc: Array = cfg["disco"]
			var e := CollisionShape3D.new()
			var cil := CylinderShape3D.new()
			cil.radius = float(dsc[0])
			cil.height = float(dsc[1])
			e.shape = cil
			e.position = rig.ponto_repouso("tronco")
			area.add_child(e)
		if cfg.has("asas_caixa"):
			var ac: Array = cfg["asas_caixa"]
			var e := CollisionShape3D.new()
			var cx := BoxShape3D.new()
			cx.size = Vector3(float(ac[0]), float(ac[1]), float(ac[2]))
			e.shape = cx
			e.position = rig.ponto_repouso("tronco")
			area.add_child(e)
		no.add_child(area)

	func receber_dano(dano: float, ponto: Vector3 = Vector3.ZERO) -> void:
		if not vivo:
			return
		flash = 0.07
		malha.material_overlay = fauna._mat_flash
		if ponto != Vector3.ZERO:
			Efeitos.faisca(fauna.fase, ponto, cfg.get("cor_golpe", Color(1.0, 0.85, 0.55)))
		rig.assustar(1.0 if not cfg["grande"] else 0.7)
		var nave := fauna.fase.jogador.global_position
		if cfg.get("imortal", false):
			# o colosso só reage: vira a cabeça para a nave e urra
			if olhar_t <= 0.5:
				fauna.voz(esp + "_urro", -3.0, self, true)
				if ponto != Vector3.ZERO:
					fauna.rajada(ponto, "areia" if fauna.tema_queda == "areia" else "estilhacos", escala * 0.6)
			olhar_t = 6.0
			rig.olhar_quer = 1.0
			return
		alarmar(nave)
		hp -= dano
		if hp <= 0.0:
			morrer()
			return
		match modo:
			"nadador":
				if estado != "emergir":
					_mudar("emergir")
					bravo = true
					fauna.voz(esp + "_urro", -6.0, self, true)
			"giro", "voo", "deriva":
				fauna.voz(esp + "_chamado", -10.0, self)
			_:
				if cfg["grande"] and not bravo:
					bravo = true
					_mudar("bravo")
					fauna.voz(esp + "_urro", -5.0, self, true)
				elif estado in ["pastar", "andar", "alerta", "encolher"]:
					_mudar("fugir")
					rig.agachar_quer = 0.0
					fauna.nuvem_manada(manada)
					fauna.voz(esp + "_chamado", -10.0, self)
				else:
					fauna.voz(esp + "_chamado", -14.0, self)

	func morrer() -> void:
		vivo = false
		if area != null:
			area.queue_free()
			area = null
		fauna.pontuar(self)
		rig.olhar_quer = 0.0
		rig.pastar_quer = 0.0
		rig.agachar_quer = 0.0
		_brilho(0.0)
		if rastro != null:
			rastro.emitting = false
		match modo:
			"giro":
				_mudar("cair")
				vy = 1.0
				tombo = Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
				fauna.voz(esp + "_urro", -8.0, self, true)
				return
			"voo":
				_mudar("cair")
				vy = 1.5
				tombo = frente() * 4.0
				fauna.voz(esp + "_urro", -10.0, self, true)
				return
			"deriva":
				_mudar("cair")
				vy = 0.0
				fauna.voz(esp + "_urro", -8.0, self, true)
				return
		vel_quer = 0.0
		afundar_quer = 0.0
		_mudar("morrendo")
		if cfg["grande"]:
			# o grandão fica bravo de vez: empina e urra antes de cair
			rig.empinar_quer = 1.0
			rig.boca_quer = 1.0
			fauna.voz(esp + "_urro", -2.0, self, true)
		else:
			fauna.voz(esp + "_urro", -8.0, self, true)
			var empurra := no.global_position - fauna.fase.jogador.global_position
			empurra.y = 0.0
			tombo = empurra.normalized() * 4.0 * escala

	func _morrendo(dt: float) -> void:
		vel = move_toward(vel, 0.0, 10.0 * dt)
		rig.vel = vel / escala
		if modo == "nadador":
			afundar = move_toward(afundar, 0.0, dt * 2.5)
			rig.submerso = afundar
			orientar(dt)
		var espera := 1.2 if cfg["grande"] else 0.0
		if t_estado < espera:
			return
		rig.empinar_quer = 0.0
		rig.boca_quer = 0.3
		var antes := rig.morte
		rig.morte = minf(1.0, rig.morte + dt / (1.4 if cfg["grande"] else 0.55))
		if tombo != Vector3.ZERO:
			no.position += tombo * dt * (1.0 - rig.morte)
		if antes < 1.0 and rig.morte >= 1.0:
			_mudar("morto")
			fauna.queda(self)
			if cfg["grande"]:
				var p := no.global_position
				Efeitos.onda_choque(fauna.fase, p + Vector3(0, 0.4, 0), 6.0 * escala, cfg.get("cor_onda", Color(0.75, 0.62, 0.42)))
				if p.distance_to(fauna.fase.jogador.global_position) < 80.0:
					fauna.fase.tremer(0.25)
			rig.boca_quer = 0.0

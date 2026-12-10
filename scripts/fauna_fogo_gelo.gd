class_name FaunaFogoGelo
extends Node3D
## =============================================================================
##  GALÁXIA X — vida selvagem de Ígnea e de Glacialis (base comum).
##
##  O mesmo jeito de viver da fauna de Verdânia (FaunaSelva), adaptado aos dois
##  planetas: FaunaIgnea (fase_vulcao) e FaunaGlacialis (fase_gelo) herdam
##  daqui e dizem só o que muda (espécies, onde se pisa, o que se sorteia a
##  cada trecho e a "vida do cenário": gêiseres, cachoeiras de lava, poeira de
##  diamante, auroras...).
##
##  A cada trecho de 50 m gerado, sorteia (com um gerador estável próprio, que
##  não muda o cenário) o que vive ali: manadas, bandos de saltadores, um
##  predador caçando, planadores/aves em bando e, de vez em quando, o COLOSSO
##  andando pela encosta baixa do cânion, ao lado do caminho da nave (fica
##  inteiro à vista, sem nada na frente).
##
##  Reações: a nave passando baixo faz a manada levantar a cabeça e debandar.
##  Tiros: Area3D na camada de inimigos (só nos que estão perto do trilho),
##  clarão no ponto do golpe (uniforme "golpe" do shader, sem material extra),
##  faísca, susto, voz própria (audio/fauna/*.ogg). Os pequenos caem com poucos
##  tiros; os grandes ficam bravos, empinam e urram antes de cair; ao cair,
##  levantam poeira/vapor/brasas (Ígnea) ou pó de neve e lascas (Glacialis).
##  O colosso só reage (urra e vira a cabeça para a nave).
##  Os bichos nunca ferem a nave e não contam como inimigos (missões, chefe,
##  mira automática): abater um soma só um bônus pequeno nos pontos (fora do
##  Arcade).
##
##  Custo: a pose dos ossos só é recalculada para quem está perto (todo quadro
##  até 70 m, depois a cada 2 ou 4 quadros, nada além de 320 m; o colosso a
##  cada 2 até 1200 m); sombra só de perto; o que fica para trás é liberado;
##  teto de bichos vivos × Game.densidade().
##
##  Testes: --fauna_teste=crostudo,ticao --fauna_d=400 põe só esses bichos a
##  400 m da largada; --fauna_log lista onde estão (e o custo por quadro);
##  --sem_fauna (na fase) desliga tudo; --sem_vida desliga só a vida do
##  cenário (gêiseres, auroras...); --so_fauna tira os eventos da fase
##  (inimigos, rádio) para fotos.
## =============================================================================

const PASTA_SONS := "res://audio/fauna/"
const LIMITE_BICHOS := 44

## Tabela das espécies (a subclasse preenche em _init). Campos:
## hp, pontos, escala [min, max], margem [min, max] (distância ao centro do
## cânion), alarme (m), vis (m, 0 = sempre), a (meio comprimento para inclinar
## no chão), grande, corpo (raio da caixa de colisão), formas [[osso, raio]],
## som (arquivo em audio/fauna/), imortal, asa (Vector3 caixa das asas),
## livre (|x| mínimo: fora do corredor da nave), pasta, voador, ondula, bate.
var ESP: Dictionary = {}
var planeta := ""
var tema_queda := "fogo"           # "fogo" | "gelo": som e partículas do golpe e da queda

var fase: FaseBase
var bichos: Array = []
var _quadro := 0
var _voz_cd := 0.0
var _aquecido := false
var _vozes: Array[AudioStreamPlayer] = []
var _vez := 0
var _sons: Dictionary = {}
var _us := 0
var _processos: Dictionary = {}
var _quads: Dictionary = {}
## Onde a fase não põe colunas/blocos (para os bichos ficarem à vista):
## clareiras das manadas [x, z, raio] e o caminho do colosso
## [lado, z_min, z_max, dx_min, dx_max] (dx = distância ao centro do cânion).
var _clareiras: Array = []
var _faixas: Array = []
## Linhas de visada dos mirantes: [x, z] do bicho; a fase não põe coluna no
## caminho entre ele e a nave que vem chegando de +z.
var _visadas: Array = []


static func disponivel() -> bool:
	return ResourceLoader.exists(ModelosFaunaFogoGelo.GLB)


func _ready() -> void:
	for i in 5:
		var p := AudioStreamPlayer.new()
		p.bus = &"Efeitos"
		add_child(p)
		_vozes.append(p)


func _exit_tree() -> void:
	for b: Bicho in bichos:
		b.liberar()
	bichos.clear()


## Compila os shaders e a pele antes dos bichos aparecerem (um de cada,
## minúsculo, na frente da câmera por meio segundo).
func _aquecer() -> void:
	_aquecido = true
	var a := ModelosFaunaFogoGelo.criar("fauna_aquecer_" + planeta)
	if a == null or fase.trilho == null:
		return
	fase.trilho.add_child(a)
	a.position = Vector3(-1.5, fase.altura_trilho - 0.5, -12.0)
	get_tree().create_timer(0.5, false).timeout.connect(a.queue_free)


# =============================================================================
#  O que a subclasse diz
# =============================================================================
## Altura em que o bicho pisa (x, z do mundo).
func chao(x: float, z: float) -> float:
	return fase.terreno.altura(x, z)


## Pode ficar parado/andar aqui? (sem lava funda, sem rio, sem paredão)
func pisavel(_esp: String, x: float, z: float) -> bool:
	return chao(x, z) > -50.0


## Céu aberto em z? (Glacialis: nas cavernas não há colosso nem bando no alto)
func ceu_aberto(_z: float) -> bool:
	return true


## Gerado a cada trecho (a subclasse sorteia as espécies e a vida do cenário).
func gerar_trecho(_raiz: Node3D, _indice: int, _z0: float, _z1: float) -> void:
	pass


## Partículas da queda / do golpe (a subclasse escolhe as cores).
func efeito_queda(_pos: Vector3, _escala: float, _grande: bool) -> void:
	pass


# =============================================================================
#  Clareiras: a fase pergunta antes de pôr colunas/blocos (que esconderiam
#  os bichos, como as árvores escondiam o colosso em Verdânia)
# =============================================================================
func sem_obstaculo(x: float, z: float) -> bool:
	for c: Array in _clareiras:
		var dx := x - float(c[0])
		var dz := z - float(c[1])
		if dx * dx + dz * dz < float(c[2]) * float(c[2]):
			return true
	for f: Array in _faixas:
		if z > float(f[1]) and z < float(f[2]):
			var d := (x - fase.terreno.centro_canion(z)) * float(f[0])
			if d > float(f[3]) and d < float(f[4]):
				return true
	var p := Vector2(x, z)
	for v: Array in _visadas:
		var a := Vector2(float(v[0]), float(v[1]))
		if z < a.y - 12.0 or z > a.y + 125.0:
			continue
		for alvo: Vector2 in [Vector2(a.x * 0.12, a.y + 115.0), Vector2(a.x * 0.2, a.y + 55.0)]:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, alvo)) < 9.0:
				return true
	return false


## Esquece clareiras que já ficaram para trás do trecho gerado agora.
func _podar_clareiras(z0: float) -> void:
	for i in range(_clareiras.size() - 1, -1, -1):
		if float(_clareiras[i][1]) > z0 + 120.0:
			_clareiras.remove_at(i)
	for i in range(_faixas.size() - 1, -1, -1):
		if float(_faixas[i][1]) > z0:
			_faixas.remove_at(i)
	for i in range(_visadas.size() - 1, -1, -1):
		if float(_visadas[i][1]) > z0 + 140.0:
			_visadas.remove_at(i)


# =============================================================================
#  Mirantes: onde a câmera VÊ o bicho
# =============================================================================
## Ponto de chão firme a 25–70 m do trilho (de lado), perto da altura da
## linha do horizonte da cabine (platôs e degraus de encosta, não o fundo do
## vale lá embaixo) e sem terreno tapando quem vem chegando de +z.
## Devolve Vector3.INF se não achar.
func _mirante(r: RandomNumberGenerator, esp: String, z: float) -> Vector3:
	var c: Dictionary = ESP[esp]
	var faixa: Array = c["mirante"]
	var alvo_h := fase.altura_trilho - float(c.get("abaixo", 8.0))
	var melhor := Vector3.INF
	var nota_melhor := -1.0e9
	var lado0 := -1.0 if r.randf() < 0.5 else 1.0
	for t in 40:
		var lado := lado0 if t % 2 == 0 else -lado0
		var x := lado * r.randf_range(float(faixa[0]), float(faixa[1]))
		var zz := z + r.randf_range(-10.0, 10.0)
		if absf(x) < _livre(esp) + 2.0 or not pisavel(esp, x, zz):
			continue
		var h := chao(x, zz)
		var inc := maxf(absf(chao(x + 2.0, zz) - chao(x - 2.0, zz)), absf(chao(x, zz + 2.0) - chao(x, zz - 2.0))) * 0.25
		if inc > float(c.get("inclinacao", 0.7)):
			continue
		var olho := Vector3(x, h + 1.4, zz)
		if not _visada(olho, 110.0) or not _visada(olho, 55.0):
			continue
		var nota := -absf(h - alvo_h) * 0.6 - inc * 6.0 - absf(absf(x) - float(faixa[0]) - 6.0) * 0.1 + r.randf() * 2.5
		if nota > nota_melhor:
			nota_melhor = nota
			melhor = Vector3(x, h, zz)
	return melhor


## O terreno não tapa a reta entre a cabine (no trilho, dist m atrás) e o bicho?
func _visada(alvo: Vector3, dist: float) -> bool:
	var olho := Vector3(alvo.x * 0.1, fase.altura_trilho, alvo.z + dist)
	for i in range(1, 7):
		var p := olho.lerp(alvo, float(i) / 7.0)
		if chao(p.x, p.z) > p.y - 0.6:
			return false
	return true


# =============================================================================
#  Ferramentas de sorteio (usadas pelas subclasses)
# =============================================================================
func _pode() -> bool:
	return bichos.size() < int(LIMITE_BICHOS * Game.densidade())


## Distância mínima (|x|) do trilho: os grandes não cruzam o caminho da nave
## (a câmera entraria neles). 0 = pode cruzar (pequenos e voadores).
func _livre(esp: String) -> float:
	return float(ESP[esp].get("livre", 0.0))


## Teste: --fauna_teste=esp1,esp2 --fauna_d=400 (devolve true se tratou o trecho).
func _teste(indice: int, z0: float, z1: float, r: RandomNumberGenerator, gerar: Callable) -> bool:
	if not Game.args.has("fauna_teste"):
		return false
	var d := -z0
	var dt := fase.distancia_inicial + float(Game.args.get("fauna_d", "400"))
	if d <= dt and d + 50.0 > dt:
		for e in str(Game.args["fauna_teste"]).split(","):
			gerar.call(r, str(e), (z0 + z1) * 0.5)
	return true


func _manada(r: RandomNumberGenerator, esp: String, qtd: int, z: float, espalho: float) -> Dictionary:
	var c: Dictionary = ESP[esp]
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var m: Array = c["margem"]
	var cx := fase.terreno.centro_canion(z) + lado * r.randf_range(float(m[0]), float(m[1]))
	var livre := _livre(esp)
	var mir := _mirante(r, esp, z) if c.has("mirante") else Vector3.INF
	if mir != Vector3.INF:
		# num mirante: à vista da cabine, com a linha de visada limpa
		cx = mir.x
		z = mir.z
		_visadas.append([cx, z])
	elif absf(cx) < livre + espalho:
		lado = -lado
		cx = fase.terreno.centro_canion(z) + lado * r.randf_range(float(m[0]), float(m[1]))
		if absf(cx) < livre + espalho:
			cx = signf(cx if cx != 0.0 else lado) * (livre + espalho + r.randf_range(0.0, 8.0))
	var lado_c := signf(cx - fase.terreno.centro_canion(z))
	var manada := {"alarme": false, "fuga": 0.0, "membros": [], "lado": lado_c if lado_c != 0.0 else lado}
	_clareiras.append([cx, z, espalho * 1.6 + 16.0])
	var rumo := r.randf() * TAU
	for i in qtd:
		if not _pode():
			break
		var x := cx + r.randf_range(-espalho, espalho)
		var zz := z + r.randf_range(-espalho * 1.3, espalho * 1.3)
		var tent := 0
		if mir != Vector3.INF:
			# mesmo degrau do mirante: troca o ponto se cair em outro nível
			while (not pisavel(esp, x, zz) or absf(chao(x, zz) - mir.y) > 2.5) and tent < 8:
				x = cx + r.randf_range(-espalho, espalho) * 0.6
				zz = z + r.randf_range(-espalho * 1.6, espalho * 1.6)
				tent += 1
			if absf(chao(x, zz) - mir.y) > 2.5:
				x = cx + r.randf_range(-1.0, 1.0)
				zz = z + r.randf_range(-espalho, espalho)
		while not pisavel(esp, x, zz) and tent < 16:
			x += float(manada["lado"]) * 3.0
			tent += 1
		if not pisavel(esp, x, zz):
			continue
		if absf(x) < livre:
			x = signf(cx) * (livre + r.randf_range(0.0, 4.0))
		var b := _novo(esp, r, Vector3(x, 0.0, zz), rumo + r.randf_range(-0.6, 0.6))
		if b == null:
			break
		b.manada = manada
		(manada["membros"] as Array).append(b)
	return manada


func _cacada(r: RandomNumberGenerator, predador: String, presa: String, z: float) -> void:
	var presas := _manada(r, presa, 3 + r.randi_range(0, 3), z, 3.5)
	var membros: Array = presas["membros"]
	if membros.is_empty():
		return
	var alvo: Bicho = membros[0]
	var lado: float = presas["lado"]
	for i in r.randi_range(1, 2):
		if not _pode():
			return
		var p := alvo.no.position + Vector3(lado * r.randf_range(4.0, 9.0), 0.0, r.randf_range(10.0, 22.0))
		if not pisavel(predador, p.x, p.z):
			p.x = alvo.no.position.x
		var b := _novo(predador, r, p, 0.0)
		if b == null:
			return
		b.presa = alvo
		b.estado = "cacar"
		b.manada = {"alarme": false, "fuga": 0.0, "membros": [b], "lado": lado}
	# o bote só sai quando a nave chega perto (_cacar): até lá predador e
	# presas ficam no mirante, à vista da cabine


## Bando no ar: circula em volta de um centro; foge subindo quando a nave chega.
func _bando(r: RandomNumberGenerator, esp: String, z: float, qtd: int, altura: Vector2, raio: Vector2, giro: float) -> void:
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var m: Array = ESP[esp]["margem"]
	var centro := Vector3(fase.terreno.centro_canion(z) + lado * r.randf_range(float(m[0]), float(m[1])), 0.0, z)
	centro.y = maxf(chao(centro.x, z), -4.0) + r.randf_range(altura.x, altura.y)
	var manada := {"alarme": false, "fuga": 0.0, "membros": [], "lado": lado}
	var sentido := 1.0 if r.randf() < 0.5 else -1.0
	var ang0 := r.randf() * TAU
	var rr := r.randf_range(raio.x, raio.y)
	for i in qtd:
		if not _pode():
			return
		var b := _novo(esp, r, centro, 0.0)
		if b == null:
			return
		b.estado = "voar"
		b.centro_voo = centro + Vector3(r.randf_range(-3, 3), r.randf_range(-3, 3), r.randf_range(-3, 3))
		b.raio_voo = rr * r.randf_range(0.85, 1.15)
		b.ang_voo = ang0 + float(i) * 0.22 + r.randf_range(-0.05, 0.05)
		b.giro_voo = giro * sentido * r.randf_range(0.92, 1.08)
		b.no.position = b.centro_voo + Vector3(cos(b.ang_voo) * b.raio_voo, 0.0, sin(b.ang_voo) * b.raio_voo)
		b.manada = manada
		(manada["membros"] as Array).append(b)


## O colosso anda ao longo do cânion pela encosta baixa, do lado em que o vale
## serpenteia para longe do trilho: fica sempre a 45+ m da nave e inteiro à
## vista (sem árvore nem borda de paredão na frente).
func _colosso(r: RandomNumberGenerator, esp: String, z: float) -> void:
	for b: Bicho in bichos:
		if b.esp == esp:
			return      # um de cada vez
	if not ceu_aberto(z) or not ceu_aberto(z - 200.0) or not ceu_aberto(z + 200.0):
		return
	var c := fase.terreno.centro_canion(z)
	var lado := signf(c) if absf(c) > 2.0 else (-1.0 if r.randf() < 0.5 else 1.0)
	var m: Array = ESP[esp]["margem"]
	var x := c + lado * r.randf_range(float(m[0]), float(m[1]))
	var rumo := 0.0 if r.randf() < 0.5 else PI
	# abre caminho: os trechos ainda não gerados não põem colunas nessa faixa
	_faixas.append([lado, z - 70.0, z + 240.0, float(m[0]) - 26.0, float(m[1]) + 8.0])
	var b := _novo(esp, r, Vector3(x, 0, z), rumo)
	if b != null:
		b.estado = "andar"
		b.manada = {"alarme": false, "fuga": 0.0, "membros": [b], "lado": lado}


func _novo(esp: String, r: RandomNumberGenerator, pos: Vector3, rumo: float) -> Bicho:
	if not _aquecido:
		_aquecer()
	var no := ModelosFaunaFogoGelo.criar("fauna_" + esp)
	if no == null:
		return null
	var c: Dictionary = ESP[esp]
	var esc: Array = c["escala"]
	var b := Bicho.new()
	b.fauna = self
	b.esp = esp
	b.cfg = c
	b.no = no
	b.rig = no.get_meta("rig")
	b.escala = r.randf_range(float(esc[0]), float(esc[1]))
	b.hp = float(c["hp"]) * (0.8 + 0.4 * b.escala / float(esc[1]))
	b.yaw = rumo
	b.yaw_quer = rumo
	b.semente = r.randf() * 100.0
	b.t_decide = r.randf_range(0.5, 5.0)
	b.voador = c.get("voador", false)
	no.scale = Vector3.ONE * b.escala
	add_child(no)
	no.position = pos
	if not b.voador:
		no.position.y = chao(pos.x, pos.z)
	b.malha = b.rig.malha
	var vis := float(c["vis"])
	if vis > 0.0:
		b.malha.visibility_range_end = vis
		b.malha.visibility_range_end_margin = 20.0
	b.malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.rig.vel = 0.0
	b.rig.pastar_quer = 1.0 if c.get("pasta", false) and r.randf() < 0.6 else 0.0
	if not b.voador:
		b.orientar(0.0, true)
	bichos.append(b)
	return b


# =============================================================================
#  Laço
# =============================================================================
func _process(delta: float) -> void:
	if fase == null or fase.jogador == null:
		return
	_quadro += 1
	if _quadro == 2 and Game.args.has("so_fauna"):
		# capturas: só a fauna (sem inimigos, rádio nem eventos da fase)
		var ev = fase.get("_eventos")
		if ev is Array:
			(ev as Array).clear()
	var t_ini := Time.get_ticks_usec()
	_voz_cd = maxf(0.0, _voz_cd - delta)
	var nave := fase.jogador.global_position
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
		var imortal: bool = b.cfg.get("imortal", false)
		var atras := 160.0 if imortal else 70.0
		if pos.z > nave.z + atras:
			b.liberar()
			bichos.remove_at(i)
			i -= 1
			continue
		b.pensar(delta, nave)
		var rel := pos - olho
		var dist := rel.length()
		var visivel := dist < 40.0 or rel.dot(frente) > -dist * 0.2
		var cada := 0
		if imortal:
			cada = 2 if dist < 1200.0 else 0
		elif visivel:
			cada = 1 if dist < 70.0 else (2 if dist < 150.0 else (4 if dist < 320.0 else 0))
		b.acum += delta
		if cada > 0 and (_quadro + b.id_quadro) % cada == 0:
			b.rig.atualizar(minf(b.acum, 0.25))
			b.acum = 0.0
		var lim_sombra := 200.0 if imortal else (85.0 if b.cfg["grande"] else 55.0)
		var sombra := dist < lim_sombra and Game.sombras_ativas()
		if sombra != b.sombra:
			b.sombra = sombra
			b.malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var perto := b.vivo and absf(pos.x - nave.x) < 75.0 + (40.0 if imortal else 0.0) and pos.z < nave.z + 25.0 and pos.z > nave.z - 330.0
		if perto and b.area == null:
			b.criar_area()
		elif not perto and b.area != null:
			b.area.queue_free()
			b.area = null
		i -= 1
	_us += Time.get_ticks_usec() - t_ini
	if Game.args.has("fauna_log") and _quadro % 120 == 0:
		_log(nave)


func _log(nave: Vector3) -> void:
	var t := "FAUNA %s nave z=%.0f, %d bichos, %.3f ms/quadro:" % [planeta, nave.z, bichos.size(), _us / 120000.0]
	_us = 0
	for b: Bicho in bichos:
		var p := b.no.global_position - nave
		t += " %s(%s %.0f,%.0f,%.0f)" % [b.esp, b.estado, p.x, p.y, p.z]
	print(t)


## Voz própria de cada espécie (audio/fauna/<som>.ogg); o tom acompanha o
## tamanho sorteado (o maior da manada é mais grave).
func voz(som: String, volume: float, b: Bicho, prioridade: bool = false) -> void:
	if _voz_cd > 0.0 and not prioridade:
		return
	_voz_cd = 0.4
	var st := _som(som)
	if st == null:
		return
	var d := b.no.global_position.distance_to(fase.jogador.global_position)
	var alcance := 30.0 if not b.cfg.get("imortal", false) else 140.0
	var vol := volume - clampf((d - alcance) / 12.0, 0.0, 22.0)
	if vol < -38.0:
		return
	var esc: Array = b.cfg["escala"]
	var media := (float(esc[0]) + float(esc[1])) * 0.5
	var p := _vozes[_vez]
	_vez = (_vez + 1) % _vozes.size()
	p.stream = st
	p.volume_db = vol
	p.pitch_scale = clampf(sqrt(media / b.escala) * randf_range(0.93, 1.07), 0.5, 2.0)
	p.play()


func _som(nome: String) -> AudioStream:
	if _sons.has(nome):
		return _sons[nome]
	var s: AudioStream = null
	var arq := PASTA_SONS + nome + ".ogg"
	if ResourceLoader.exists(arq):
		s = load(arq)
	elif Game.sfx != null and Game.sfx.sons.has(nome):
		s = Game.sfx.sons[nome]
	_sons[nome] = s
	return s


## Bomba: quem está perto leva dano; quem está longe se assusta e foge.
func explosao(pos: Vector3) -> void:
	for b: Bicho in bichos.duplicate():
		if not b.vivo:
			continue
		var d := b.no.global_position.distance_to(pos)
		if d < 30.0:
			b.receber_dano(14.0, b.no.global_position + Vector3(0, 2.0 * b.escala, 0))
		elif d < 120.0:
			b.alarmar(pos)


## Bônus de pontos (pelo placar, sem contar abate: missões, chefe e Arcade
## não veem a fauna).
func pontuar(b: Bicho) -> void:
	if fase.arcade != null:
		return
	fase.pontos += int(b.cfg["pontos"])


# =============================================================================
#  Partículas de um disparo (poeira, vapor, brasas, pó de neve, lascas)
# =============================================================================
## Nuvem de partículas que nasce e some sozinha. vel: velocidade inicial
## (direção + módulo), espalha: graus, grav: gravidade, t: tamanho (m).
func nuvem(pos: Vector3, cor: Color, qtd: int, t: Vector2, vel: Vector3, espalha: float, grav: Vector3, vida: float,
		raio: float, aditivo: bool) -> void:
	if not is_inside_tree():
		return
	var chave := "%s|%s|%s|%.1f|%s|%.1f|%.1f|%s" % [cor, t, vel, espalha, grav, vida, raio, aditivo]
	var pm: ParticleProcessMaterial = _processos.get(chave)
	if pm == null:
		pm = ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = raio
		pm.direction = vel.normalized() if vel != Vector3.ZERO else Vector3.UP
		pm.spread = espalha
		pm.initial_velocity_min = vel.length() * 0.45
		pm.initial_velocity_max = vel.length()
		pm.gravity = grav
		pm.damping_min = 0.5
		pm.damping_max = 2.0
		pm.scale_min = t.x
		pm.scale_max = t.y
		pm.angle_min = 0.0
		pm.angle_max = 360.0
		var g := Gradient.new()
		g.set_color(0, Color(cor.r, cor.g, cor.b, 0.0))
		g.set_color(1, Color(cor.r, cor.g, cor.b, 0.0))
		g.add_point(0.08, cor)
		g.add_point(0.55, Color(cor.r, cor.g, cor.b, cor.a * 0.6))
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		var cv := Curve.new()
		cv.add_point(Vector2(0, 0.3))
		cv.add_point(Vector2(1, 1.0))
		var ct := CurveTexture.new()
		ct.curve = cv
		pm.scale_curve = ct
		_processos[chave] = pm
	var q: QuadMesh = _quads.get(aditivo)
	if q == null:
		q = QuadMesh.new()
		q.size = Vector2.ONE
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if aditivo:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_color = Color(2.5, 2.0, 1.6, 1.0)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_texture = Efeitos.textura_suave()
		q.material = m
		_quads[aditivo] = q
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.amount = maxi(int(qtd * Game.densidade()), 3)
	p.lifetime = vida
	p.one_shot = true
	p.explosiveness = 0.9
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ext := maxf(vel.length() * vida, raio * 3.0) + t.y * 2.0
	p.visibility_aabb = AABB(Vector3.ONE * -ext, Vector3.ONE * ext * 2.0)
	fase.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


# =============================================================================
#  Um bicho
# =============================================================================
class Bicho extends RefCounted:
	static var _contador := 0
	var fauna: FaunaFogoGelo
	var esp := ""
	var cfg: Dictionary
	var no: Node3D
	var rig: ModelosFauna.Rig
	var malha: MeshInstance3D
	var area: Area3D = null
	var manada: Dictionary = {}
	var escala := 1.0
	var hp := 1.0
	var vivo := true
	var voador := false
	var estado := "pastar"
	var t_estado := 0.0
	var t_decide := 2.0
	var yaw := 0.0
	var yaw_quer := 0.0
	var vel := 0.0
	var vel_quer := 0.0
	var correr := 0.0
	var semente := 0.0
	var acum := 0.0
	var id_quadro := 0
	var sombra := false
	var golpe := 0.0
	var _golpe_pos := -1.0
	var fervura := 0.0
	var _fervura_pos := -1.0
	var bravo := false
	var presa: Bicho = null
	var olhar_t := 0.0
	var centro_voo := Vector3.ZERO
	var raio_voo := 20.0
	var ang_voo := 0.0
	var giro_voo := 0.3
	var vy := 0.0
	var tombo := Vector3.ZERO
	var _incl := Vector2.ZERO
	var _t_chao := 0.0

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

	## Alinha o bicho ao chão (um pouco inclinado na encosta).
	func orientar(dt: float, ja: bool = false) -> void:
		var p := no.position
		var a := float(cfg["a"]) * escala
		var f := frente()
		var di := Vector3(-f.z, 0.0, f.x)
		var h0 := fauna.chao(p.x, p.z)
		var hf := fauna.chao(p.x + f.x * a, p.z + f.z * a)
		var hb := fauna.chao(p.x - f.x * a, p.z - f.z * a)
		var hr := fauna.chao(p.x + di.x * a * 0.6, p.z + di.z * a * 0.6)
		var hl := fauna.chao(p.x - di.x * a * 0.6, p.z - di.z * a * 0.6)
		var alvo := Vector2(clampf(atan2(hf - hb, 2.0 * a) * 0.75, -0.35, 0.35), clampf(atan2(hl - hr, 1.2 * a) * 0.5, -0.2, 0.2))
		_incl = alvo if ja else _incl.lerp(alvo, 1.0 - exp(-4.0 * dt))
		no.position.y = minf(minf(hf, hb), h0) * 0.35 + h0 * 0.65
		no.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _incl.x) * Basis(Vector3.BACK, _incl.y)
		no.scale = Vector3.ONE * escala

	func alarmar(origem: Vector3) -> void:
		if manada.is_empty():
			return
		if not manada["alarme"]:
			manada["alarme"] = true
			var c := no.global_position
			# estouro: corre cânion adiante (para longe da nave, ao longo da
			# margem), abrindo um pouco para o lado de fora; a nave alcança e
			# passa por cima da manada
			var fuga := Vector3((c.x - origem.x) * 0.15 + float(manada.get("lado", 1.0)) * 6.0, 0.0, -40.0)
			if c.z - origem.z > 25.0:
				fuga.z = 40.0     # a origem ficou à frente: foge para trás
			manada["fuga"] = atan2(-fuga.x, -fuga.z)

	func _instancia(nome: String, v: float, antes: float) -> float:
		if absf(v - antes) > 0.02 or (v == 0.0 and antes != 0.0):
			malha.set_instance_shader_parameter(nome, v)
			return v
		return antes

	# ------------------------------------------------------------------
	func pensar(dt: float, nave: Vector3) -> void:
		t_estado += dt
		golpe = maxf(0.0, golpe - dt * 9.0)
		_golpe_pos = _instancia("golpe", golpe, _golpe_pos)
		var quer_ferver := 1.0 if estado in ["bravo", "cacar", "morrendo"] else (0.5 if estado in ["alerta", "fugir"] else 0.0)
		fervura = move_toward(fervura, quer_ferver, dt * 1.5)
		_fervura_pos = _instancia("fervura", fervura, _fervura_pos)
		olhar_t = maxf(0.0, olhar_t - dt)
		var pos := no.global_position
		var d_nave := pos.distance_to(nave)
		var baixa := nave.y - pos.y < 34.0
		rig.olhar_alvo = nave
		if voador:
			_pensar_voo(dt, nave, d_nave)
			return
		if cfg.get("imortal", false):
			_pensar_colosso(dt, d_nave)
			return
		match estado:
			"morrendo":
				_morrendo(dt)
				return
			"morto":
				return
		var al := float(cfg["alarme"])
		if vivo and baixa and d_nave < al and nave.z < pos.z + 40.0 and not manada.is_empty() and not manada["alarme"]:
			alarmar(nave)
		var alarme: bool = vivo and not manada.is_empty() and manada["alarme"]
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
				rig.pastar_quer = 1.0 if estado == "pastar" and d_nave > 90.0 and cfg.get("pasta", false) else 0.0
				correr = 0.0
				if alarme:
					_mudar("alerta")
			"alerta":
				vel_quer = 0.0
				rig.olhar_quer = 1.0
				rig.pastar_quer = 0.0
				rig.alerta = 1.0
				if t_estado > 0.45 + fmod(semente, 0.6):
					_mudar("fugir")
					if cfg["grande"] or randf() < 0.3:
						fauna.voz(str(cfg["som"]), -12.0, self)
			"fugir":
				yaw_quer = float(manada.get("fuga", yaw)) + sin(semente) * 0.35
				correr = 1.0
				vel_quer = rig.v_correr * escala * (0.85 + 0.15 * sin(semente * 3.0))
				rig.olhar_quer = 0.4 if d_nave < 60.0 else 0.0
				rig.pastar_quer = 0.0
				rig.alerta = 1.0
				if t_estado > 9.0 + fmod(semente, 4.0):
					manada["alarme"] = false
					rig.alerta = 0.0
					_mudar("pastar")
			"bravo":
				vel_quer = 0.0
				rig.empinar_quer = 1.0 if t_estado < 1.3 else 0.0
				rig.boca_quer = 1.0 if t_estado < 1.5 else 0.0
				rig.olhar_quer = 1.0
				olhar_t = 2.0
				if t_estado > 1.9:
					rig.empinar_quer = 0.0
					rig.boca_quer = 0.0
					_mudar("fugir")
			"cacar":
				_cacar(dt, d_nave)
		_evitar(pos)
		_mover(dt)

	func _mudar(e: String) -> void:
		estado = e
		t_estado = 0.0

	## Não entra no corredor da nave, não sai do que é pisável, não sobe paredão.
	func _evitar(pos: Vector3) -> void:
		var t := fauna.fase.terreno
		var f := frente()
		var a := 6.0 * escala
		var ax := pos.x + f.x * a
		var az := pos.z + f.z * a
		var c := t.centro_canion(pos.z)
		var lado := signf(pos.x - c)
		var livre := fauna._livre(esp)
		if livre > 0.0 and absf(ax) < livre:
			yaw_quer = atan2(-signf(pos.x), -f.z * 0.5)
			return
		if not fauna.pisavel(esp, ax, az):
			yaw_quer = atan2(lado, -f.z * 0.3)            # vira para a margem
		elif fauna.chao(ax, az) - fauna.chao(pos.x, pos.z) > a * 0.9 or absf(pos.x - c) > float(cfg["margem"][1]) + 14.0:
			yaw_quer = atan2(-lado, -signf(f.z) if f.z != 0.0 else -1.0)   # paredão: volta para o vale

	func _mover(dt: float) -> void:
		var giro := 1.6 if correr > 0.5 else 0.9
		yaw = lerp_angle(yaw, yaw_quer, 1.0 - exp(-giro * dt))
		vel = move_toward(vel, vel_quer, (6.0 if correr > 0.5 else 2.5) * escala * dt)
		if vel > 0.01:
			no.position += frente() * vel * dt
		rig.vel = vel / escala
		rig.correr = move_toward(rig.correr, correr, dt * 1.5)
		_t_chao -= dt
		if vel > 0.01 or _t_chao <= 0.0:
			_t_chao = 0.5
			orientar(dt if vel > 0.01 else 0.5)

	func _cacar(dt: float, d_nave: float) -> void:
		correr = 1.0
		rig.alerta = 1.0
		if presa == null or not presa.vivo or not is_instance_valid(presa.no) or t_estado > 10.0:
			presa = null
			correr = 0.0
			_mudar("pastar")
			return
		var v := presa.no.global_position - no.global_position
		yaw_quer = atan2(-v.x, -v.z)
		if d_nave > 230.0 and not presa.manada.is_empty() and not presa.manada["alarme"]:
			# espreita: parado, de olho na presa, até a nave chegar à vista
			vel_quer = 0.0
			correr = 0.0
			t_estado = 0.0
			rig.olhar_alvo = presa.no.global_position + Vector3(0, 0.6, 0)
			rig.olhar_quer = 1.0
			return
		presa.alarmar(no.global_position)
		vel_quer = rig.v_correr * escala * (0.9 if v.length() > 6.0 else 0.5)
		rig.olhar_alvo = presa.no.global_position + Vector3(0, 0.6, 0)
		rig.olhar_quer = 1.0
		rig.boca_quer = 0.6 if v.length() < 8.0 else 0.0
		if d_nave < 50.0 and fauna.fase.jogador.global_position.y - no.global_position.y < 25.0:
			presa = null
			alarmar(fauna.fase.jogador.global_position)
			_mudar("bravo")
			fauna.voz(str(cfg["som"]), -8.0, self, true)

	# ------------------------------------------------------------------
	func _pensar_colosso(dt: float, d_nave: float) -> void:
		vel_quer = rig.v_andar * escala * 0.9
		correr = 0.0
		rig.olhar_quer = 1.0 if olhar_t > 0.0 or d_nave < 300.0 else 0.0
		rig.boca_quer = 1.0 if olhar_t > 4.5 else 0.0
		var t := fauna.fase.terreno
		var c := t.centro_canion(no.position.z)
		var dx := no.position.x - c
		var lado := signf(dx)
		var m: Array = cfg["margem"]
		var meio := (float(m[0]) + float(m[1])) * 0.5
		var desvio := clampf((absf(dx) - meio) * 0.03, -0.4, 0.4) * lado
		var base := 0.0 if absf(wrapf(yaw, -PI, PI)) < PI * 0.5 else PI
		yaw_quer = base + (desvio if base == 0.0 else -desvio)
		# nunca chega perto do trilho
		if absf(no.position.x) < float(cfg.get("livre", 40.0)):
			yaw_quer = base + (0.4 if base == 0.0 else -0.4) * signf(no.position.x)
		_mover(dt)

	func _pensar_voo(dt: float, nave: Vector3, d_nave: float) -> void:
		rig.voando = true
		if estado == "cair":
			vy -= 14.0 * dt
			no.position.y += vy * dt
			no.position += tombo * dt
			no.rotate_object_local(Vector3.FORWARD, dt * 5.0)
			no.rotate_object_local(Vector3.RIGHT, dt * 2.0)
			rig.morte = minf(1.0, rig.morte + dt * 2.0)
			var ch := fauna.chao(no.position.x, no.position.z)
			if no.position.y <= ch + 0.2:
				no.position.y = ch + 0.2
				_mudar("morto")
				no.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI * 0.42)
				no.scale = Vector3.ONE * escala
				rig.bater = 0.0
				fauna.efeito_queda(no.global_position, escala, false)
			return
		if estado == "morto":
			return
		if not manada.is_empty() and not manada["alarme"] and d_nave < float(cfg["alarme"]):
			manada["alarme"] = true
			if randf() < 0.5:
				fauna.voz(str(cfg["som"]), -10.0, self)
		var fugindo: bool = not manada.is_empty() and manada["alarme"]
		var w := giro_voo * (1.8 if fugindo else 1.0)
		ang_voo += w * dt
		if fugindo:
			centro_voo.y += dt * 6.0
			centro_voo.x += float(manada.get("lado", 1.0)) * dt * 5.0
		var ondula := float(cfg.get("ondula", 2.5))
		var alvo := centro_voo + Vector3(cos(ang_voo) * raio_voo, sin(ang_voo * 2.3 + semente) * ondula, sin(ang_voo) * raio_voo)
		var v := (alvo - no.position)
		var dir := v.normalized() if v.length() > 0.01 else frente()
		no.position += v * minf(1.0, dt * 2.0)
		var yq := atan2(-dir.x, -dir.z)
		yaw = lerp_angle(yaw, yq, 1.0 - exp(-3.0 * dt))
		rig.inclinar = lerpf(rig.inclinar, clampf(-w * 1.4, -0.6, 0.6), 1.0 - exp(-2.0 * dt))
		var subir := clampf(v.y * 0.15, -0.3, 0.3)
		var bate := float(cfg.get("bate", 1.2))
		rig.bater = 1.0 if fugindo or subir > 0.05 or fmod(ang_voo + semente, TAU) < bate else 0.15
		rig.correr = 1.0 if fugindo else 0.0
		rig.olhar_quer = 1.0 if d_nave < 90.0 else 0.0
		no.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, subir)
		no.scale = Vector3.ONE * escala

	# ------------------------------------------------------------------
	#  Tiros
	# ------------------------------------------------------------------
	func criar_area() -> void:
		area = Area3D.new()
		area.collision_layer = GameData.CAMADA_INIMIGO
		area.collision_mask = 0
		area.monitoring = false
		area.set_meta("entidade", self)
		var q := rig.ponto_repouso("quadril")
		var o := rig.ponto_repouso("ombro")
		var rc := float(cfg["corpo"])
		var forma := CollisionShape3D.new()
		var caixa := BoxShape3D.new()
		caixa.size = Vector3(rc * 2.0, rc * 1.9, absf(q.z - o.z) + rc * 2.0)
		forma.shape = caixa
		forma.position = (q + o) * 0.5
		area.add_child(forma)
		for f: Array in cfg["formas"]:
			var e := CollisionShape3D.new()
			var s := SphereShape3D.new()
			s.radius = float(f[1])
			e.shape = s
			e.position = rig.ponto_repouso(str(f[0]))
			area.add_child(e)
		if cfg.has("asa"):
			var asa := CollisionShape3D.new()
			var cx := BoxShape3D.new()
			cx.size = cfg["asa"]
			asa.shape = cx
			asa.position = Vector3(0, 0.05, 0.0)
			area.add_child(asa)
		no.add_child(area)

	func receber_dano(dano: float, ponto: Vector3 = Vector3.ZERO) -> void:
		if not vivo:
			return
		golpe = 1.0
		_golpe_pos = _instancia("golpe", golpe, _golpe_pos)
		var fogo := fauna.tema_queda == "fogo"
		if ponto != Vector3.ZERO:
			Efeitos.faisca(fauna.fase, ponto, Color(1.0, 0.62, 0.25) if fogo else Color(0.7, 0.9, 1.0))
			if dano >= 1.0 and fauna.bichos.size() > 0:
				if fogo:
					fauna.nuvem(ponto, Color(1.0, 0.5, 0.15, 1.0), 6, Vector2(0.06, 0.14) * sqrt(escala), Vector3(0, 4, 0), 70.0, Vector3(0, -6, 0), 0.6, 0.15, true)
				else:
					fauna.nuvem(ponto, Color(0.8, 0.92, 1.0, 1.0), 6, Vector2(0.06, 0.14) * sqrt(escala), Vector3(0, 4, 0), 75.0, Vector3(0, -9, 0), 0.6, 0.15, true)
		rig.assustar(1.0 if not cfg["grande"] else 0.7)
		var nave := fauna.fase.jogador.global_position
		if cfg.get("imortal", false):
			# o colosso só reage: vira a cabeça para a nave e urra
			if olhar_t <= 0.5:
				fauna.voz(str(cfg["som"]), -4.0, self, true)
			olhar_t = 6.0
			rig.olhar_quer = 1.0
			return
		alarmar(nave)
		hp -= dano
		if hp <= 0.0:
			morrer()
			return
		if cfg["grande"] and not bravo:
			bravo = true
			_mudar("bravo")
			fauna.voz(str(cfg["som"]), -5.0, self, true)
		elif estado in ["pastar", "andar", "alerta"]:
			_mudar("fugir")
			fauna.voz(str(cfg["som"]), -10.0, self)
		else:
			fauna.voz("golpe_" + fauna.tema_queda, -12.0, self)

	func morrer() -> void:
		vivo = false
		if area != null:
			area.queue_free()
			area = null
		fauna.pontuar(self)
		rig.olhar_quer = 0.0
		rig.pastar_quer = 0.0
		if voador:
			_mudar("cair")
			vy = 2.0
			tombo = frente() * 6.0
			fauna.voz(str(cfg["som"]), -6.0, self, true)
			return
		vel_quer = 0.0
		_mudar("morrendo")
		if cfg["grande"]:
			# o grandão fica bravo de vez: empina e urra antes de cair
			rig.empinar_quer = 1.0
			rig.boca_quer = 1.0
			fauna.voz(str(cfg["som"]), -2.0, self, true)
		else:
			fauna.voz(str(cfg["som"]), -7.0, self, true)
			var empurra := no.global_position - fauna.fase.jogador.global_position
			empurra.y = 0.0
			tombo = empurra.normalized() * 4.0 * escala

	func _morrendo(dt: float) -> void:
		vel = move_toward(vel, 0.0, 10.0 * dt)
		rig.vel = vel / escala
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
			var p := no.global_position
			fauna.efeito_queda(p, escala, cfg["grande"])
			if cfg["grande"]:
				fauna.voz("queda_" + fauna.tema_queda, -3.0, self, true)
				if p.distance_to(fauna.fase.jogador.global_position) < 80.0:
					fauna.fase.tremer(0.25)
			else:
				fauna.voz("queda_" + fauna.tema_queda, -12.0, self)
			rig.boca_quer = 0.0

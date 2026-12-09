class_name FaunaSelva
extends Node3D
## =============================================================================
##  GALÁXIA X — vida selvagem de Verdânia (comportamento da fauna).
##
##  Criado pela FaseSelva (só se modelos3d/fauna_selva.glb existir). A cada
##  trecho de 50 m gerado, sorteia (com o gerador estável do trecho) o que vive
##  ali: manadas de gargalões e de bicudos pastando nas margens do rio, bandos
##  de saltins pulando perto da água, coriscos caçando saltins, pandorgas
##  planando em círculos e, de vez em quando, um morrão (o colosso de seis
##  patas) andando na beira do cânion, lá no alto.
##
##  Reações: quando a nave passa baixo, a manada levanta a cabeça e debanda.
##  Os bichos recebem tiros (Area3D na camada de inimigos, só nos que estão
##  perto do trilho): clarão no golpe, susto, tranco e urro. Pequenos caem
##  com poucos tiros; os grandes aguentam mais, ficam bravos, empinam e urram
##  antes de cair. O colosso só reage (urro e cabeça virando para a nave).
##  Os bichos nunca ferem a nave e não contam como inimigos (missões, chefe,
##  mira automática): abater um dá só um bônus pequeno de pontos.
##
##  Custo: a pose dos ossos só é recalculada para quem está perto (todo
##  quadro até 70 m, depois a cada 2 ou 4 quadros, nada além de 320 m); a
##  sombra só nos de perto (55 m os pequenos, 85 m os grandes, 180 m o
##  colosso); o que fica para trás é liberado.
##
##  Testes: --fauna_teste=gargalao,saltim --fauna_d=400 põe só esses bichos a
##  400 m da largada; --fauna_log lista onde estão; --sem_fauna (na fase) desliga.
## =============================================================================

## hp: tiros de 1 de dano. pontos: bônus ao abater. escala: faixa sorteada.
## margem: |x - centro do rio| onde vive. alarme: distância (m) em que a nave
## baixa assusta. vis: some além desta distância. a: meio comprimento para
## inclinar no terreno. formas: [osso, raio] esferas de colisão + caixa do corpo.
const ESP := {
	"gargalao": {"hp": 45.0, "pontos": 150, "escala": [0.78, 1.02], "margem": [17.0, 32.0], "alarme": 120.0, "vis": 700.0,
		"a": 3.0, "grande": true, "voz": 0.7, "corpo": 2.1, "formas": [["pescoco1", 1.0], ["pescoco3", 0.8], ["cabeca", 0.9], ["cauda2", 0.8]]},
	"bicudo": {"hp": 30.0, "pontos": 120, "escala": [0.9, 1.15], "margem": [15.0, 30.0], "alarme": 100.0, "vis": 520.0,
		"a": 2.0, "grande": true, "voz": 1.0, "corpo": 1.45, "formas": [["cabeca", 0.85], ["cauda2", 0.6]]},
	"corisco": {"hp": 8.0, "pontos": 70, "escala": [0.95, 1.2], "margem": [14.0, 30.0], "alarme": 80.0, "vis": 380.0,
		"a": 0.8, "grande": false, "voz": 1.5, "corpo": 0.55, "formas": [["cabeca", 0.45], ["cauda1", 0.3]]},
	"saltim": {"hp": 3.0, "pontos": 30, "escala": [1.0, 1.35], "margem": [12.0, 26.0], "alarme": 70.0, "vis": 260.0,
		"a": 0.3, "grande": false, "voz": 2.2, "corpo": 0.32, "formas": [["cabeca", 0.28]]},
	"pandorga": {"hp": 4.0, "pontos": 50, "escala": [1.1, 1.45], "margem": [10.0, 50.0], "alarme": 60.0, "vis": 450.0,
		"a": 1.0, "grande": false, "voz": 1.8, "corpo": 0.45, "formas": [["cabeca", 0.4]]},
	"morrao": {"hp": 1.0e9, "pontos": 0, "escala": [2.6, 3.0], "margem": [116.0, 124.0], "alarme": 0.0, "vis": 0.0,
		"a": 7.0, "grande": true, "imortal": true, "voz": 0.45, "corpo": 9.0, "formas": [["cabeca", 3.5]]},
}
## Teto de bichos vivos ao mesmo tempo (× Game.densidade(): 34 no Baixo, 55 no Ultra).
const LIMITE_BICHOS := 46

var fase: FaseBase
var bichos: Array = []
var _quadro := 0
var _voz_cd := 0.0
var _mat_flash: StandardMaterial3D
var _aquecido := false
var _vozes: Array[AudioStreamPlayer] = []
var _vez := 0
## Faixas do planalto sem árvores (o caminho do colosso): [lado, z_min, z_max].
var _sem_arvores: Array = []
var _us := 0     # microssegundos gastos no _process (só para --fauna_log)


static func disponivel() -> bool:
	return ModelosFauna.tem_glb()


func _ready() -> void:
	_mat_flash = StandardMaterial3D.new()
	_mat_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_flash.albedo_color = Color(2.2, 1.9, 1.5, 0.55)
	_mat_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	# vozes próprias: o tom muda com o tamanho do bicho (o urro grave do
	# colosso vira um chilreio no saltim)
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.bus = &"Efeitos"
		add_child(p)
		_vozes.append(p)


## Ao sair, desfaz as referências cruzadas (manada <-> bicho, presa).
func _exit_tree() -> void:
	for b: Bicho in bichos:
		b.liberar()
	bichos.clear()


## Compila os shaders e a pele dos bichos antes de eles aparecerem (um de
## cada, minúsculo, na frente da câmera por meio segundo).
func _aquecer() -> void:
	_aquecido = true
	var a := ModelosFauna.criar("fauna_aquecer")
	if a == null or fase.trilho == null:
		return
	fase.trilho.add_child(a)
	a.position = Vector3(-1.5, fase.altura_trilho - 0.5, -12.0)
	get_tree().create_timer(0.5, false).timeout.connect(a.queue_free)


# =============================================================================
#  Geração por trecho
# =============================================================================
func gerar_trecho(indice: int, z0: float, z1: float) -> void:
	if fase.terreno == null:
		return
	var r := fase.rng_trecho(indice * 13 + 90001)    # sequência própria: não muda o cenário
	for i in range(_sem_arvores.size() - 1, -1, -1):
		if float(_sem_arvores[i][1]) > z0:
			_sem_arvores.remove_at(i)     # faixa já toda gerada
	var dens := Game.densidade()
	var d := -z0
	if d > fase.comprimento - 60.0 and fase.arcade == null and not fase.exploracao:
		return     # arena do chefe: sem bichos novos
	var zm := (z0 + z1) * 0.5
	# depuração: --fauna_teste=gargalao,saltim --fauna_d=400 põe esses bichos
	# a 400 m do ponto de partida (para fotos e testes)
	if Game.args.has("fauna_teste"):
		var dt := fase.distancia_inicial + float(Game.args.get("fauna_d", "400"))
		if d <= dt and d + 50.0 > dt:
			for e in str(Game.args["fauna_teste"]).split(","):
				match e:
					"morrao":
						_colosso(r, zm - 150.0)
					"pandorga":
						_planadores(r, zm, 3)
					"corisco":
						_cacada(r, zm)
					_:
						if ESP.has(e):
							_manada(r, e, 5, zm, 9.0 if ESP[e]["grande"] else 4.0)
		return
	if indice % 7 == 3 and r.randf() < 0.85:
		_manada(r, "gargalao", 2 + int(round(2.5 * dens * r.randf())), zm, 11.0)
	elif indice % 7 == 6 and r.randf() < 0.85:
		_manada(r, "bicudo", 3 + int(round(3.0 * dens * r.randf())), zm, 8.0)
	if indice % 3 == 1 and r.randf() < 0.7:
		_manada(r, "saltim", 4 + int(round(5.0 * dens * r.randf())), zm + r.randf_range(-15.0, 15.0), 4.0)
	if indice % 9 == 5:
		_cacada(r, zm)
	if indice % 6 == 0 and dens >= 0.5:
		_planadores(r, zm, 2 + int(round(2.0 * dens * r.randf())))
	if indice % 22 == 11:
		_colosso(r, z0 - 360.0)


## Distância mínima (m) do trilho (x = 0) para os bichos de cada tamanho:
## os grandes não podem cruzar o caminho da nave (a câmera entraria neles).
func _livre(esp: String) -> float:
	match esp:
		"gargalao":
			return fase.limite_x + 12.0
		"bicudo":
			return fase.limite_x + 8.0
	return 0.0


## A fase pergunta antes de plantar cada árvore: do lado em que o colosso
## anda, por uns 340 m, a margem, a encosta e o planalto viram uma clareira
## (a "trilha do morrão"): ele não atravessa tronco e, sem as copas na frente,
## dá para vê-lo lá de baixo, do rio. O outro lado fica igual.
func sem_arvore(x: float, z: float) -> bool:
	for f: Array in _sem_arvores:
		if z > float(f[1]) and z < float(f[2]):
			var dx := (x - fase.terreno.centro_canion(z)) * float(f[0])
			if dx > 22.0 and dx < 152.0:
				return true
	return false


func _pode() -> bool:
	return bichos.size() < int(LIMITE_BICHOS * Game.densidade())


func _chao_ok(x: float, z: float) -> bool:
	return fase.terreno.altura(x, z) > FaseSelva.NIVEL_RIO + 0.6


func _manada(r: RandomNumberGenerator, esp: String, qtd: int, z: float, espalho: float) -> Dictionary:
	var c: Dictionary = ESP[esp]
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var m: Array = c["margem"]
	var cx := fase.terreno.centro_canion(z) + lado * r.randf_range(float(m[0]), float(m[1]))
	# os grandes ficam fora do corredor da nave (o rio serpenteia e às vezes
	# a margem cai bem embaixo do trilho): troca de margem se precisar
	var livre := _livre(esp)
	if absf(cx) < livre + espalho:
		lado = -lado
		cx = fase.terreno.centro_canion(z) + lado * r.randf_range(float(m[0]), float(m[1]))
		if absf(cx) < livre + espalho:
			cx = signf(cx if cx != 0.0 else lado) * (livre + espalho + r.randf_range(0.0, 8.0))
	var manada := {"alarme": false, "fuga": 0.0, "membros": [], "lado": lado}
	var rumo := r.randf() * TAU
	for i in qtd:
		if not _pode():
			break
		var x := cx + r.randf_range(-espalho, espalho)
		var zz := z + r.randf_range(-espalho * 1.3, espalho * 1.3)
		# nada de bicho dentro do rio
		var tent := 0
		while not _chao_ok(x, zz) and tent < 6:
			x += lado * 3.0
			tent += 1
		if absf(x) < livre:
			x = signf(cx) * (livre + r.randf_range(0.0, 4.0))
		var b := _novo(esp, r, Vector3(x, 0.0, zz), rumo + r.randf_range(-0.6, 0.6))
		if b == null:
			break
		b.manada = manada
		(manada["membros"] as Array).append(b)
	return manada


func _cacada(r: RandomNumberGenerator, z: float) -> void:
	var presas := _manada(r, "saltim", 3 + r.randi_range(0, 3), z, 3.5)
	var membros: Array = presas["membros"]
	if membros.is_empty():
		return
	var alvo: Bicho = membros[0]
	var lado: float = presas["lado"]
	for i in r.randi_range(1, 2):
		if not _pode():
			return
		var p := alvo.no.position + Vector3(lado * r.randf_range(4.0, 9.0), 0.0, r.randf_range(10.0, 22.0))
		var b := _novo("corisco", r, p, 0.0)
		if b == null:
			return
		b.presa = alvo
		b.estado = "cacar"
		b.manada = {"alarme": false, "fuga": 0.0, "membros": [b], "lado": lado}
	presas["alarme"] = true
	presas["fuga"] = 0.0        # fogem para a frente (-Z), longe do predador


func _planadores(r: RandomNumberGenerator, z: float, qtd: int) -> void:
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var centro := Vector3(fase.terreno.centro_canion(z) + lado * r.randf_range(14.0, 45.0), 0.0, z)
	# abaixo das copas (lá em cima as folhas das gigantes escondem o bando)
	centro.y = maxf(fase.terreno.altura(centro.x, z), FaseSelva.NIVEL_RIO) + r.randf_range(22.0, 34.0)
	var manada := {"alarme": false, "fuga": 0.0, "membros": [], "lado": lado}
	for i in qtd:
		if not _pode():
			return
		var b := _novo("pandorga", r, centro, 0.0)
		if b == null:
			return
		b.estado = "voar"
		b.centro_voo = centro + Vector3(r.randf_range(-6, 6), r.randf_range(-5, 5), r.randf_range(-6, 6))
		b.raio_voo = r.randf_range(14.0, 28.0)
		b.ang_voo = r.randf() * TAU
		b.giro_voo = (0.32 if r.randf() < 0.5 else -0.32) * r.randf_range(0.8, 1.2)
		b.manada = manada
		(manada["membros"] as Array).append(b)


func _colosso(r: RandomNumberGenerator, z: float) -> void:
	for b: Bicho in bichos:
		if b.esp == "morrao":
			return      # um de cada vez
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	# no planalto, longe da borda: as patas de dentro ficam no chão firme
	var x := fase.terreno.centro_canion(z) + lado * r.randf_range(116.0, 124.0)
	var rumo := 0.0 if r.randf() < 0.5 else PI       # anda ao longo do cânion
	# abre caminho: os trechos ainda não gerados não plantam árvores nessa faixa
	_sem_arvores.append([lado, z - 170.0, z + 170.0])
	var b := _novo("morrao", r, Vector3(x, 0, z), rumo)
	if b != null:
		b.estado = "andar"
		b.manada = {"alarme": false, "fuga": 0.0, "membros": [b], "lado": lado}


func _novo(esp: String, r: RandomNumberGenerator, pos: Vector3, rumo: float) -> Bicho:
	if not _aquecido:
		_aquecer()
	var no := ModelosFauna.criar("fauna_" + esp)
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
	b.semente = r.randf() * 100.0
	b.t_decide = r.randf_range(0.5, 5.0)
	no.scale = Vector3.ONE * b.escala
	add_child(no)
	no.position = pos
	if esp != "pandorga":
		no.position.y = fase.terreno.altura(pos.x, pos.z)
	b.malha = b.rig.malha
	var vis := float(c["vis"])
	if vis > 0.0:
		b.malha.visibility_range_end = vis
		b.malha.visibility_range_end_margin = 20.0
	b.malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.rig.vel = 0.0
	b.rig.pastar_quer = 1.0 if esp in ["gargalao", "bicudo"] and r.randf() < 0.6 else 0.0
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
		# ficou para trás: some
		var atras := 140.0 if b.esp == "morrao" else 70.0
		if pos.z > nave.z + atras:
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
		if b.esp == "morrao":
			cada = 2 if dist < 1200.0 else 0
		elif visivel:
			cada = 1 if dist < 70.0 else (2 if dist < 150.0 else (4 if dist < 320.0 else 0))
		b.acum += delta
		if cada > 0 and (_quadro + b.id_quadro) % cada == 0:
			b.rig.atualizar(minf(b.acum, 0.25))
			b.acum = 0.0
		# sombra só de perto
		var lim_sombra := 180.0 if b.esp == "morrao" else (85.0 if b.cfg["grande"] else 55.0)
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
	_us += Time.get_ticks_usec() - t_ini
	if Game.args.has("fauna_log") and _quadro % 120 == 0:
		_log(nave)


## --fauna_log: a cada 120 quadros lista onde estão os bichos (testes e fotos)
## e quanto o comportamento + a pose dos ossos custaram por quadro.
func _log(nave: Vector3) -> void:
	var t := "FAUNA nave z=%.0f, %d bichos, %.3f ms/quadro:" % [nave.z, bichos.size(), _us / 120000.0]
	_us = 0
	for b: Bicho in bichos:
		var p := b.no.global_position - nave
		t += " %s(%s %.0f,%.0f,%.0f)" % [b.esp, b.estado, p.x, p.y, p.z]
	print(t)


func voz(nome: String, volume: float, b: Bicho, prioridade: bool = false) -> void:
	if _voz_cd > 0.0 and not prioridade:
		return
	_voz_cd = 0.45
	var d := b.no.global_position.distance_to(fase.jogador.global_position)
	var vol := volume - clampf((d - 30.0) / 12.0, 0.0, 18.0)
	if not Game.sfx.sons.has(nome):
		return
	var p := _vozes[_vez]
	_vez = (_vez + 1) % _vozes.size()
	p.stream = Game.sfx.sons[nome]
	p.volume_db = vol
	p.pitch_scale = clampf(float(b.cfg["voz"]) / sqrt(b.escala) * randf_range(0.92, 1.08), 0.3, 3.0)
	p.play()


## Bomba: quem está perto leva dano; quem está longe se assusta e foge.
func explosao(pos: Vector3) -> void:
	for b: Bicho in bichos.duplicate():
		if not b.vivo:
			continue
		var d := b.no.global_position.distance_to(pos)
		if d < 30.0:
			b.receber_dano(14.0, b.no.global_position + Vector3(0, 2, 0))
		elif d < 120.0:
			b.alarmar(pos)


## Bônus de pontos (pelo mesmo placar dos inimigos, mas sem contar abate:
## missões, chefe e Arcade não veem a fauna).
func pontuar(b: Bicho) -> void:
	if fase.arcade != null:
		return
	fase.pontos += int(b.cfg["pontos"])


# =============================================================================
#  Um bicho
# =============================================================================
class Bicho extends RefCounted:
	static var _contador := 0
	var fauna: FaunaSelva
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
	var flash := 0.0
	var bravo := false
	var presa: Bicho = null
	var olhar_t := 0.0
	# voo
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
		var t := fauna.fase.terreno
		var p := no.position
		var a := float(cfg["a"]) * escala
		var f := frente()
		var di := Vector3(-f.z, 0.0, f.x)
		var hf := t.altura(p.x + f.x * a, p.z + f.z * a)
		var hb := t.altura(p.x - f.x * a, p.z - f.z * a)
		var hr := t.altura(p.x + di.x * a * 0.6, p.z + di.z * a * 0.6)
		var hl := t.altura(p.x - di.x * a * 0.6, p.z - di.z * a * 0.6)
		var alvo := Vector2(clampf(atan2(hf - hb, 2.0 * a) * 0.75, -0.35, 0.35), clampf(atan2(hl - hr, 1.2 * a) * 0.5, -0.2, 0.2))
		_incl = alvo if ja else _incl.lerp(alvo, 1.0 - exp(-4.0 * dt))
		no.position.y = minf(minf(hf, hb), t.altura(p.x, p.z)) * 0.35 + t.altura(p.x, p.z) * 0.65
		no.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _incl.x) * Basis(Vector3.BACK, _incl.y)
		no.scale = Vector3.ONE * escala

	func alarmar(origem: Vector3) -> void:
		if manada.is_empty():
			return
		if not manada["alarme"]:
			manada["alarme"] = true
			var c := no.global_position
			var fuga := Vector3(c.x - origem.x, 0.0, c.z - origem.z)
			# para longe da nave e do rio (subindo a margem), nunca para dentro d'água
			fuga.x += float(manada.get("lado", 1.0)) * 25.0
			manada["fuga"] = atan2(-fuga.x, -fuga.z)

	# ------------------------------------------------------------------
	func pensar(dt: float, nave: Vector3) -> void:
		t_estado += dt
		flash = maxf(0.0, flash - dt)
		if flash <= 0.0 and malha.material_overlay != null:
			malha.material_overlay = null
		olhar_t = maxf(0.0, olhar_t - dt)
		var pos := no.global_position
		var d_nave := pos.distance_to(nave)
		var baixa := nave.y - pos.y < 32.0
		rig.olhar_alvo = nave
		if esp == "pandorga":
			_pensar_voo(dt, nave, d_nave)
			return
		if esp == "morrao":
			_pensar_colosso(dt, d_nave)
			return
		match estado:
			"morrendo":
				_morrendo(dt)
				return
			"morto":
				return
		# a nave passando baixo assusta a manada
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
				rig.pastar_quer = 1.0 if estado == "pastar" and d_nave > 90.0 else 0.0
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
					if cfg["grande"]:
						fauna.voz("rugido", -12.0, self)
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
		_evitar_rio(pos)
		_mover(dt)

	func _mudar(e: String) -> void:
		estado = e
		t_estado = 0.0

	func _evitar_rio(pos: Vector3) -> void:
		var t := fauna.fase.terreno
		var f := frente()
		var a := 6.0 * escala
		var adiante := t.altura(pos.x + f.x * a, pos.z + f.z * a)
		var c := t.centro_canion(pos.z)
		var lado := signf(pos.x - c)
		var livre := fauna._livre(esp)
		if livre > 0.0 and absf(pos.x + f.x * a) < livre:
			yaw_quer = atan2(-signf(pos.x), -f.z * 0.5)   # não entra no corredor da nave
			return
		if adiante < FaseSelva.NIVEL_RIO + 0.5:
			yaw_quer = atan2(-lado, -f.z * 0.3)          # vira para longe da água
		elif adiante - t.altura(pos.x, pos.z) > a * 0.9 or absf(pos.x - c) > 70.0:
			yaw_quer = atan2(lado, -signf(f.z) if f.z != 0.0 else -1.0)   # parede íngreme: segue o vale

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
		vel_quer = rig.v_correr * escala * (0.9 if v.length() > 6.0 else 0.5)
		rig.olhar_alvo = presa.no.global_position + Vector3(0, 0.6, 0)
		rig.olhar_quer = 1.0
		rig.boca_quer = 0.6 if v.length() < 8.0 else 0.0
		if d_nave < 50.0 and fauna.fase.jogador.global_position.y - no.global_position.y < 25.0:
			presa = null
			alarmar(fauna.fase.jogador.global_position)
			_mudar("bravo")

	# ------------------------------------------------------------------
	func _pensar_colosso(dt: float, d_nave: float) -> void:
		vel_quer = rig.v_andar * escala * 0.9
		correr = 0.0
		rig.olhar_quer = 1.0 if olhar_t > 0.0 or d_nave < 260.0 else 0.0
		rig.boca_quer = 1.0 if olhar_t > 4.5 else 0.0
		var t := fauna.fase.terreno
		# segue a beira do cânion
		var c := t.centro_canion(no.position.z)
		var dx := no.position.x - c
		var lado := signf(dx)
		var desvio := clampf((absf(dx) - 120.0) * 0.03, -0.4, 0.4) * lado
		var base := 0.0 if absf(wrapf(yaw, -PI, PI)) < PI * 0.5 else PI
		yaw_quer = base + (desvio if base == 0.0 else -desvio)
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
			var chao := maxf(fauna.fase.terreno.altura(no.position.x, no.position.z), FaseSelva.NIVEL_RIO)
			if no.position.y <= chao + 0.2:
				no.position.y = chao + 0.2
				_mudar("morto")
				no.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI * 0.42)
				no.scale = Vector3.ONE * escala
				rig.bater = 0.0
			return
		if estado == "morto":
			return
		if not manada.is_empty() and not manada["alarme"] and d_nave < float(cfg["alarme"]):
			manada["alarme"] = true
		var fugindo: bool = not manada.is_empty() and manada["alarme"]
		var w := giro_voo * (1.8 if fugindo else 1.0)
		ang_voo += w * dt
		if fugindo:
			centro_voo.y += dt * 6.0
			centro_voo.x += float(manada.get("lado", 1.0)) * dt * 5.0
		var alvo := centro_voo + Vector3(cos(ang_voo) * raio_voo, sin(ang_voo * 2.3 + semente) * 2.5, sin(ang_voo) * raio_voo)
		var v := (alvo - no.position)
		var dir := v.normalized() if v.length() > 0.01 else frente()
		no.position += v * minf(1.0, dt * 2.0)
		var yq := atan2(-dir.x, -dir.z)
		yaw = lerp_angle(yaw, yq, 1.0 - exp(-3.0 * dt))
		rig.inclinar = lerpf(rig.inclinar, clampf(-w * 1.4, -0.6, 0.6), 1.0 - exp(-2.0 * dt))
		var subir := clampf(v.y * 0.15, -0.3, 0.3)
		rig.bater = 1.0 if fugindo or subir > 0.05 or fmod(ang_voo + semente, TAU) < 1.2 else 0.15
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
		# corpo: caixa entre o quadril e o ombro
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
		if esp == "pandorga":
			var asa := CollisionShape3D.new()
			var cx := BoxShape3D.new()
			cx.size = Vector3(5.6, 0.7, 1.6)
			asa.shape = cx
			asa.position = Vector3(0, 0.1, 0.0)
			area.add_child(asa)
		no.add_child(area)

	func receber_dano(dano: float, ponto: Vector3 = Vector3.ZERO) -> void:
		if not vivo:
			return
		flash = 0.07
		malha.material_overlay = fauna._mat_flash
		if ponto != Vector3.ZERO:
			Efeitos.faisca(fauna.fase, ponto, Color(1.0, 0.85, 0.55))
		rig.assustar(1.0 if not cfg["grande"] else 0.7)
		var nave := fauna.fase.jogador.global_position
		if cfg.get("imortal", false):
			# o colosso só reage: vira a cabeça para a nave e urra
			if olhar_t <= 0.5:
				fauna.voz("canto_baleia", -6.0, self, true)
				fauna.voz("rugido", -10.0, self, true)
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
			fauna.voz("rugido", -6.0, self, true)
		elif estado in ["pastar", "andar", "alerta"]:
			_mudar("fugir")
			fauna.voz("rugido" if cfg["grande"] else "sopro", -12.0, self)
		else:
			fauna.voz("impacto", -14.0, self)

	func morrer() -> void:
		vivo = false
		if area != null:
			area.queue_free()
			area = null
		fauna.pontuar(self)
		rig.olhar_quer = 0.0
		rig.pastar_quer = 0.0
		if esp == "pandorga":
			_mudar("cair")
			vy = 2.0
			tombo = frente() * 6.0
			fauna.voz("sopro", -8.0, self, true)
			return
		vel_quer = 0.0
		_mudar("morrendo")
		if cfg["grande"]:
			# o grandão fica bravo de vez: empina e urra antes de cair
			rig.empinar_quer = 1.0
			rig.boca_quer = 1.0
			fauna.voz("rugido", -3.0, self, true)
		else:
			fauna.voz("sopro", -8.0, self, true)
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
			if cfg["grande"]:
				var p := no.global_position
				Efeitos.onda_choque(fauna.fase, p + Vector3(0, 0.4, 0), 7.0 * escala, Color(0.75, 0.62, 0.42))
				fauna.voz("impacto", -4.0, self, true)
				if p.distance_to(fauna.fase.jogador.global_position) < 80.0:
					fauna.fase.tremer(0.25)
			rig.boca_quer = 0.0

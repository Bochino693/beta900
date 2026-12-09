class_name Chefe
extends Node3D
## =============================================================================
##  Chefe de fase. Fase 1: destrua os pontos fracos (o núcleo fica protegido
##  por escudo). Fase 2: o escudo cai, o chefe fica furioso e o núcleo pode
##  ser atingido. Ataques: leque, rajada, anel, espiral, lacaios, investida,
##  tridente (golpe com disparo triplo) e maremoto (muralha d'água com fresta).
## =============================================================================

signal derrotado

const CONFIG := {
	"rei_mar": {
		"ataques": ["tridente", "leque", "lacaios", "maremoto", "investida", "espiral", "tridente", "anel"],
		"lacaio": ["peixe", "peixe", "tubarao"], "bala": "bola_azul",
		"offset": Vector3(0, -2, -80), "entrada": Vector3(0, -80, -150), "escala": 1.8, "investida": 30.0,
		"corpo": [[6.2, Vector3(0, 0.5, 1.8)], [3.4, Vector3(0, 10.8, 0.8)], [4.4, Vector3(0, -8.0, 0.8)]],
	},
	"leviata": {
		"ataques": ["leque", "rajada", "lacaios", "anel", "investida"], "lacaio": "peixe", "bala": "bola",
		"offset": Vector3(0, 1, -78), "corpo": [[5.5, Vector3(0, 0, 2)], [4.5, Vector3(0, 0.6, -13)]],
	},
	"vespa": {
		"ataques": ["leque", "lacaios", "rajada", "investida", "anel"], "lacaio": "vespa", "bala": "bola_verde",
		"offset": Vector3(0, 4, -72), "corpo": [[4.0, Vector3.ZERO], [3.5, Vector3(0, -2, 9)]],
	},
	"fragata": {
		"ataques": ["rajada", "leque", "lacaios", "espiral", "anel"], "lacaio": "caca", "bala": "bola",
		"offset": Vector3(0, 2, -80), "corpo": [[4.5, Vector3(0, 0, -6)], [4.5, Vector3(0, 0, 6)], [3.0, Vector3(0, -0.5, -15)],
				[2.8, Vector3(8.3, -0.3, 8)], [2.8, Vector3(-8.3, -0.3, 8)]],
	},
	"soldador": {
		"ataques": ["rajada", "leque", "lacaios", "espiral", "investida", "anel"], "lacaio": "soldadinho", "bala": "bola",
		"offset": Vector3(0, 3, -84), "corpo": [[6.5, Vector3(0, -0.5, 0.8)], [2.8, Vector3(0, 9.4, 1.4)]],
	},
	"olho": {
		"ataques": ["anel", "espiral", "leque", "lacaios", "rajada"], "lacaio": "drone", "bala": "bola_roxa",
		"offset": Vector3(0, 2, -82), "corpo": [[8.0, Vector3.ZERO]],
	},
}

var fase: FaseBase
var tipo := "leviata"
var modelo: Node3D
var partes: Array[ParteChefe] = []
var nucleo: ParteChefe
var escudo: MeshInstance3D
var entrando := true
var morto := false
var furioso := false
var hp_max := 0.0

var _cfg: Dictionary
var _offset := Vector3.ZERO
var _i_ataque := 0
var _cd := 4.5
var _t := 0.0
var _rajada := 0
var _rajada_cd := 0.0
var _espiral := 0.0
var _espiral_ang := 0.0
var _investida := 0.0
var _gesto_dir := 0.0
var _gesto_esq := 0.0
var _tri := 0
var _tri_cd := 0.0
var _mare := 0
var _mare_cd := 0.0
const GESTO_DIR := 1.1
const GESTO_ESQ := 1.3


func _ready() -> void:
	_cfg = CONFIG[tipo] if CONFIG.has(tipo) else Modelos.config_chefe(tipo)
	if _cfg.is_empty():
		_cfg = CONFIG["olho"]
	_offset = _cfg["offset"]
	match tipo:
		"leviata":
			modelo = Modelos.chefe_leviata()
		"vespa":
			modelo = Modelos.chefe_vespa()
		"fragata":
			# versão esculpida (módulo de rotas), com a antiga como reserva
			var mf: Variant = Modelos.do_modulo("chefe", tipo)
			modelo = mf if mf is Node3D else Modelos.chefe_fragata()
		"soldador":
			modelo = Modelos.chefe_soldador()
		"rei_mar":
			modelo = Modelos.chefe_rei_mar()
		_:
			var m: Variant = Modelos.do_modulo("chefe", tipo)
			modelo = m if m is Node3D else Modelos.chefe_olho()
	modelo.rotation.y = PI
	modelo.scale = Vector3.ONE * float(_cfg.get("escala", 1.0))
	add_child(modelo)
	for f in modelo.get_meta("fracos", []):
		var p := ParteChefe.new()
		(f["no"] as Node3D).add_child(p)
		p.iniciar(self, float(f["hp"]), float(f["raio"]), false)
		partes.append(p)
	var n: Dictionary = modelo.get_meta("nucleo")
	nucleo = ParteChefe.new()
	(n["no"] as Node3D).add_child(nucleo)
	nucleo.iniciar(self, float(n["hp"]), float(n["raio"]), true)
	escudo = (modelo.get_meta("escudo") if modelo.has_meta("escudo") else null)
	for p in partes:
		hp_max += p.hp_max
	hp_max += nucleo.hp_max
	# corpo: absorve tiros e machuca quem encostar
	var corpo := Area3D.new()
	corpo.collision_layer = GameData.CAMADA_OBSTACULO
	corpo.collision_mask = 0
	corpo.monitoring = false
	for par in _cfg["corpo"]:
		var cs := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = float(par[0])
		cs.shape = s
		cs.position = par[1]
		corpo.add_child(cs)
	modelo.add_child(corpo)
	corpo.set_meta("entidade", self)
	position = _posicao_alvo(_entrada())


func _entrada() -> Vector3:
	return _cfg.get("entrada", Vector3(0, 0, -260))


func receber_dano(_qtd: float, ponto: Vector3 = Vector3.ZERO) -> void:
	Efeitos.faisca(fase, ponto, Color(0.7, 0.7, 0.8))


func dano_colisao() -> float:
	return 30.0


func hp_atual() -> float:
	var total := nucleo.hp
	for p in partes:
		total += maxf(p.hp, 0.0)
	return total


func _posicao_alvo(extra: Vector3) -> Vector3:
	var base := Vector3(0, fase.altura_trilho, fase.trilho.position.z)
	var balanco := Vector3(sin(_t * 0.45) * 9.0, sin(_t * 0.7) * 3.5, sin(_t * 0.3) * 6.0)
	return base + _offset + balanco + extra


func _physics_process(delta: float) -> void:
	if morto:
		return
	_t += delta
	var extra := Vector3.ZERO
	if entrando:
		var k := smoothstep(0.0, 4.5, _t)
		extra = _entrada() * (1.0 - k)
		if _t >= 4.5:
			entrando = false
	if _investida > 0.0:
		_investida -= delta
		var k2 := sin((1.0 - _investida / 2.4) * PI)
		extra.z += k2 * float(_cfg.get("investida", 48.0))
		extra.y += k2 * -2.0
	position = position.lerp(_posicao_alvo(extra), 1.0 - exp(-3.0 * delta))
	_animar(delta)
	if entrando or not fase.jogador.vivo:
		return
	# rajada em andamento
	if _rajada > 0:
		_rajada_cd -= delta
		if _rajada_cd <= 0.0:
			_rajada -= 1
			_rajada_cd = 0.1 if furioso else 0.13
			var o := _origem()
			_atirar_mirado(o, 55.0)
	if _espiral > 0.0:
		_espiral -= delta
		_espiral_ang += delta * (5.0 if furioso else 3.5)
		if int(_espiral * 20.0) % 2 == 0:
			var o := _origem()
			var frente := (fase.jogador.global_position - o).normalized()
			var lado := frente.cross(Vector3.UP).normalized()
			var cima := lado.cross(frente).normalized()
			for braco in 3:
				var a := _espiral_ang + TAU * braco / 3.0
				var d := (frente + (lado * cos(a) + cima * sin(a)) * 0.55).normalized()
				fase.projeteis.disparar_inimigo(o, d * 34.0, 10.0, str(_cfg["bala"]))
	# golpe do tridente: disparos triplos saindo da forquilha
	if _gesto_dir > 0.0:
		_gesto_dir -= delta
	if _gesto_esq > 0.0:
		_gesto_esq -= delta
	if _tri > 0:
		_tri_cd -= delta
		if _tri_cd <= 0.0:
			_tri -= 1
			_tri_cd = 0.2
			var o := _origem_tridente()
			var frente := (fase.jogador.global_position - o).normalized()
			for a in [-0.09, 0.0, 0.09]:
				fase.projeteis.disparar_inimigo(o, frente.rotated(Vector3.UP, a) * 52.0, 12.0, str(_cfg["bala"]))
			Game.sfx.tocar("laser_inimigo", -5.0)
	# maremoto: muralha de projéteis com uma fresta
	if _mare > 0:
		_mare_cd -= delta
		if _mare_cd <= 0.0:
			_mare -= 1
			_mare_cd = 1.25
			_onda_maremoto()
	_cd -= delta
	if _cd <= 0.0:
		_executar_ataque()


func _executar_ataque() -> void:
	var lista: Array = _cfg["ataques"]
	var ataque: String = lista[_i_ataque % lista.size()]
	_i_ataque += 1
	_cd = (1.7 if furioso else 2.6) + randf() * 0.6
	var o := _origem()
	match ataque:
		"leque":
			var n := 9 if furioso else 7
			var frente := (fase.jogador.global_position - o).normalized()
			for i in n:
				var ang := deg_to_rad(-32.0 + 64.0 * i / float(n - 1))
				fase.projeteis.disparar_inimigo(o, frente.rotated(Vector3.UP, ang) * 40.0, 10.0, str(_cfg["bala"]))
			if furioso:
				for i in n:
					var ang := deg_to_rad(-32.0 + 64.0 * i / float(n - 1))
					var f2 := frente.rotated(frente.cross(Vector3.UP).normalized(), 0.12)
					fase.projeteis.disparar_inimigo(o, f2.rotated(Vector3.UP, ang) * 36.0, 10.0, str(_cfg["bala"]))
			Game.sfx.tocar("laser_inimigo", -6.0)
		"rajada":
			_rajada = 10 if furioso else 6
			_rajada_cd = 0.0
		"anel":
			var frente := (fase.jogador.global_position - o).normalized()
			var lado := frente.cross(Vector3.UP).normalized()
			var cima := lado.cross(frente).normalized()
			var n := 20 if furioso else 16
			for i in n:
				var a := TAU * i / n
				var d := (frente + (lado * cos(a) + cima * sin(a)) * 0.35).normalized()
				fase.projeteis.disparar_inimigo(o, d * 30.0, 10.0, str(_cfg["bala"]))
			_atirar_mirado(o, 45.0)
			Game.sfx.tocar("laser_inimigo", -6.0)
		"espiral":
			_espiral = 3.0
		"lacaios":
			_gesto_esq = GESTO_ESQ
			for i in (4 if furioso else 3):
				var tipo_l := _tipo_lacaio()
				var comp := "kamikaze" if tipo_l in ["peixe", "caca", "vespa", "tubarao"] else "onda"
				var pos := global_position + Vector3(randf_range(-14, 14), randf_range(-4, 6), 10.0)
				var e := fase.criar_inimigo(tipo_l, pos, comp, {"vel": 20.0, "amp": 5.0})
				e.hp *= 0.7
		"tridente":
			_gesto_dir = GESTO_DIR
			_tri = 4 if furioso else 3
			_tri_cd = 0.6
		"maremoto":
			_gesto_esq = GESTO_ESQ
			_mare = 2 if furioso else 1
			_mare_cd = 0.7
			fase.hud.aviso_curto("MAREMOTO! ACHE A FRESTA!", UI.COR_PERIGO)
			Game.sfx.tocar("giro", -2.0, 0.0)
		"investida":
			_investida = 2.4
			Game.sfx.tocar("giro", 0.0, 0.0)
		_:
			# ataques próprios do chefe (definidos no script do modelo)
			if modelo.has_method("ataque"):
				modelo.call("ataque", self, ataque)


func _tipo_lacaio() -> String:
	var l: Variant = _cfg["lacaio"]
	if l is Array:
		return str((l as Array)[randi() % (l as Array).size()])
	return str(l)


func _origem_tridente() -> Vector3:
	var ponta: Node3D = (modelo.get_meta("ponta_tridente") if modelo.has_meta("ponta_tridente") else null)
	if ponta:
		for p in partes:
			if p.get_parent() == ponta and not p.destruida:
				return p.global_position + (fase.jogador.global_position - p.global_position).normalized() * 3.0
	return _origem()


## Muralha d'água: grade de projéteis cobrindo a área de voo, com uma fresta 3x3.
func _onda_maremoto() -> void:
	var z := global_position.z + 14.0
	var gx := randi_range(-5, 3)
	var gy := randi_range(-3, 2)
	for ix in range(-6, 7):
		for iy in range(-3, 5):
			if ix >= gx and ix <= gx + 2 and iy >= gy and iy <= gy + 2:
				continue
			var p := Vector3(ix * 2.4, fase.altura_trilho + iy * 2.4, z)
			fase.projeteis.disparar_inimigo(p, Vector3(0, 0, 16.0), 12.0, str(_cfg["bala"]))
	Game.sfx.tocar("laser_inimigo", -3.0)
	fase.tremer(0.25)


func _atirar_mirado(o: Vector3, vel: float) -> void:
	var alvo := fase.jogador.global_position
	var t_voo := o.distance_to(alvo) / (vel + fase.velocidade_atual)
	var previsto := alvo + Vector3(fase.jogador.vel.x, fase.jogador.vel.y, 0) * t_voo * 0.8
	fase.projeteis.disparar_inimigo(o, (previsto - o).normalized() * vel, 12.0, str(_cfg["bala"]))
	Game.sfx.tocar("laser_inimigo", -10.0)


func _origem() -> Vector3:
	var vivas: Array[ParteChefe] = []
	for p in partes:
		if not p.destruida:
			vivas.append(p)
	if vivas.is_empty():
		return nucleo.global_position
	return vivas[randi() % vivas.size()].global_position


func parte_destruida(p: ParteChefe) -> void:
	fase.pontos += 1000
	if p == nucleo:
		_morrer()
		return
	for outra in partes:
		if not outra.destruida:
			return
	# todas as partes caíram: escudo desliga
	furioso = true
	nucleo.blindado = false
	if escudo:
		var tw := escudo.create_tween()
		tw.tween_property(escudo, "scale", Vector3.ONE * 0.01, 0.6)
		tw.tween_callback(escudo.hide)
	fase.hud.aviso("O NÚCLEO ESTÁ EXPOSTO!", UI.COR_DESTAQUE, 2.5)
	Game.sfx.tocar("alerta", -4.0, 0.0)


func _morrer() -> void:
	morto = true
	fase.projeteis.call_deferred("limpar_todos")
	for i in 12:
		if not is_inside_tree():
			return
		var p := global_position + Vector3(randf_range(-12, 12), randf_range(-8, 8), randf_range(-14, 14))
		Efeitos.explosao(fase, p, randf_range(2.5, 5.0), fase.tema)
		Game.sfx.tocar("explosao", -2.0, 0.2)
		fase.tremer(0.5)
		await get_tree().create_timer(0.18).timeout
	Efeitos.explosao(fase, global_position, 12.0, fase.tema)
	Game.sfx.tocar("explosao_grande", 2.0, 0.0)
	fase.tremer(1.5)
	fase.pontos += 5000
	derrotado.emit()
	queue_free()


func _animar(delta: float) -> void:
	var asas: Array = modelo.get_meta("anim_asas", [])
	var va := float(modelo.get_meta("velocidade_asas", 20.0))
	for par in asas:
		(par[0] as Node3D).rotation.z = sin(_t * va) * 0.4 * float(par[1])
	var cauda: Node3D = (modelo.get_meta("anim_cauda") if modelo.has_meta("anim_cauda") else null)
	if cauda:
		cauda.rotation.y = sin(_t * 2.0) * 0.3
	var mand: Node3D = (modelo.get_meta("anim_mandibula") if modelo.has_meta("anim_mandibula") else null)
	if mand:
		mand.rotation.x = 0.15 + sin(_t * 1.5) * 0.12 + (0.35 if _investida > 0.0 else 0.0)
	var rz: Node3D = (modelo.get_meta("anim_rotor_z") if modelo.has_meta("anim_rotor_z") else null)
	if rz:
		rz.rotate_z(delta * (1.2 if furioso else 0.6))
	for par in modelo.get_meta("anim_bracos", []):
		var lado := float(par[1])
		var ataque := -0.55 if _investida > 0.0 else 0.0
		(par[0] as Node3D).rotation.x = sin(_t * 1.4 + lado) * 0.22 + ataque
		(par[0] as Node3D).rotation.z = sin(_t * 0.9 + lado * 2.0) * 0.12 * lado
	_animar_tita(delta)
	if modelo.has_method("animar"):
		modelo.call("animar", self, delta)
	modelo.rotation.z = sin(_t * 0.5) * 0.06


## Animações dos chefes humanoides (Rei dos Mares): cabelos e algas
## ondulando, cauda em onda, respiração, olhar que segue o jogador e braços
## que golpeiam com o tridente ou erguem a esfera d'água.
func _animar_tita(delta: float) -> void:
	var t := _t
	for par in modelo.get_meta("anim_cabelos", []):
		var f := float(par[1])
		var a := float(par[2])
		(par[0] as Node3D).rotation = Vector3(sin(t * 1.7 + f) * a, 0.0, cos(t * 1.25 + f * 1.3) * a * 0.6)
	for par in modelo.get_meta("anim_cauda_seg", []):
		var i := float(par[1])
		(par[0] as Node3D).rotation = Vector3(float(par[2]) + sin(t * 1.6 - i * 0.6) * 0.13, sin(t * 0.9 - i * 0.5) * 0.06, sin(t * 1.1 - i * 0.55) * 0.09)
	for par in modelo.get_meta("anim_giros", []):
		(par[0] as Node3D).rotate_object_local(par[1], float(par[2]) * delta)
	var i_p := 0
	for p in modelo.get_meta("anim_pisca", []):
		(p as Node3D).visible = sin(t * 31.0 + i_p * 2.3) + sin(t * 17.0 + i_p) > -0.4
		i_p += 1
	var resp: Node3D = (modelo.get_meta("anim_respira") if modelo.has_meta("anim_respira") else null)
	if resp:
		resp.scale = Vector3.ONE * (1.0 + sin(t * 1.3) * 0.022)
	var luz: OmniLight3D = (modelo.get_meta("anim_luz") if modelo.has_meta("anim_luz") else null)
	if luz:
		luz.light_energy = 4.0 * (0.85 + 0.15 * sin(t * 2.2)) * (1.4 if furioso else 1.0)
	# olhar
	var cab: Node3D = (modelo.get_meta("anim_cabeca") if modelo.has_meta("anim_cabeca") else null)
	if cab and fase.jogador.vivo:
		var v := modelo.to_local(fase.jogador.global_position) - cab.position
		var yaw := clampf(atan2(-v.x, -v.z), -0.6, 0.6)
		var pitch := clampf(atan2(v.y, Vector2(v.x, v.z).length()), -0.45, 0.35)
		cab.rotation = cab.rotation.lerp(Vector3(pitch, yaw, sin(t * 0.7) * 0.05), 1.0 - exp(-3.0 * delta))
	# braços
	var k_inv := sin((1.0 - _investida / 2.4) * PI) if _investida > 0.0 else 0.0
	var bd: Array = modelo.get_meta("anim_braco_dir", [])
	if not bd.is_empty():
		var g := 1.0 - _gesto_dir / GESTO_DIR if _gesto_dir > 0.0 else 0.0
		var puxa := sin(clampf(g / 0.45, 0.0, 1.0) * PI * 0.5) * (1.0 - smoothstep(0.45, 0.6, g)) if g > 0.0 else 0.0
		var golpe := smoothstep(0.45, 0.6, g) * (1.0 - smoothstep(0.75, 1.0, g))
		var base_o: Vector3 = bd[2]
		(bd[0] as Node3D).rotation = base_o + Vector3(sin(t * 0.9) * 0.05 - 0.45 * puxa + 0.45 * golpe + 0.6 * k_inv, 0.0, sin(t * 0.6) * 0.03)
		(bd[1] as Node3D).rotation.x = float(bd[3]) + 0.65 * puxa - 0.45 * golpe - 0.6 * k_inv
	var be: Array = modelo.get_meta("anim_braco_esq", [])
	if not be.is_empty():
		var g2 := 1.0 - _gesto_esq / GESTO_ESQ if _gesto_esq > 0.0 else 0.0
		var ergue := sin(g2 * PI)
		var base_e: Vector3 = be[2]
		(be[0] as Node3D).rotation = base_e + Vector3(sin(t * 0.8 + 1.0) * 0.06 + 0.8 * ergue, 0.0, 0.25 * ergue)
		(be[1] as Node3D).rotation.x = float(be[3]) - 0.4 * ergue
	if not bd.is_empty():
		modelo.rotation.x = -k_inv * 0.14 + sin(t * 0.8) * 0.03

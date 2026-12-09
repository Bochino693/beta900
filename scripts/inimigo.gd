class_name Inimigo
extends Node3D
## =============================================================================
##  Inimigo genérico. O "tipo" escolhe modelo e atributos (GameData.INIMIGOS);
##  o "comportamento" escolhe como ele se move:
##    onda     — vem em direção ao jogador balançando em seno
##    cruzar   — atravessa a tela de um lado para o outro
##    escolta  — voa na frente do jogador (preso ao trilho) atirando, depois foge
##    kamikaze — persegue o jogador para colidir
##    torre    — fica parada (no chão) mirando e atirando
##    mina     — parada; explode se o jogador chegar perto
##    deriva   — flutua devagar no lugar
##    andador  — robô que caminha pelo chão de um lado para o outro
##    alvo     — alvo do Modo Arcade: fica no lugar balançando de leve
## =============================================================================

var fase: FaseBase
var tipo := "peixe"
var comportamento := ""
var params: Dictionary = {}
var hp := 3.0
var hp_max := 3.0
var pontos := 100
var raio := 1.8
var intervalo_tiro := 0.0
var vivo := true
## Centro do corpo em relação à origem (robôs têm a origem nos pés).
var centro := Vector3.ZERO

var visual: Node3D
var area: Area3D
var origem := Vector3.ZERO
var _t := 0.0
var _cd_tiro := 1.0
var _malhas: Array[MeshInstance3D] = []
var _flash := 0.0
var _vel := Vector3.ZERO
var _fugindo := false
var _fase_anim := 0.0
var _escapou := false

static var _mat_flash: StandardMaterial3D


func _ready() -> void:
	add_to_group("inimigos")  # a mira do jogador procura alvos neste grupo
	var d: Dictionary = GameData.INIMIGOS[tipo]
	hp = float(d["hp"])
	hp_max = hp
	pontos = int(d["pontos"])
	raio = float(d["raio"])
	intervalo_tiro = float(d["tiro"])
	if comportamento == "":
		comportamento = str(d["comp"])
	visual = Modelos.criar(tipo)
	add_child(visual)
	area = Area3D.new()
	area.collision_layer = GameData.CAMADA_INIMIGO
	area.collision_mask = 0
	area.monitoring = false
	var forma := CollisionShape3D.new()
	var esf := SphereShape3D.new()
	esf.radius = raio
	forma.shape = esf
	centro = visual.get_meta("centro", Vector3.ZERO)
	forma.position = centro
	area.add_child(forma)
	add_child(area)
	area.set_meta("entidade", self)
	origem = position
	_fase_anim = randf() * TAU
	_cd_tiro = randf_range(0.8, maxf(intervalo_tiro, 1.0) + 0.6)
	_coletar_malhas(visual)
	if _mat_flash == null:
		_mat_flash = StandardMaterial3D.new()
		_mat_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_flash.albedo_color = Color(3.0, 3.0, 3.0, 0.7)
		_mat_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if comportamento == "kamikaze":
		_vel = Vector3(0, 0, float(d["vel"]))
	# o visual sempre começa olhando para o jogador (+Z)
	visual.rotation.y = PI


func _coletar_malhas(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			_malhas.append(c)
		_coletar_malhas(c)


func dano_colisao() -> float:
	return 25.0 if comportamento == "kamikaze" else 18.0


func _physics_process(delta: float) -> void:
	if not vivo:
		return
	_t += delta
	var jog := fase.jogador
	var z_trilho := fase.trilho.position.z
	var alvo := jog.global_position
	match comportamento:
		"onda":
			var vz := float(params.get("vel", GameData.INIMIGOS[tipo]["vel"]))
			position.z += vz * delta
			var amp := float(params.get("amp", 4.0))
			var freq := float(params.get("freq", 1.6))
			var desloc := float(params.get("fase", 0.0))
			position.x = origem.x + sin(_t * freq + desloc) * amp
			position.y = origem.y + cos(_t * freq * 0.7 + desloc) * amp * 0.4
		"cruzar":
			var lado := float(params.get("lado", 1.0))
			position.x += -lado * float(params.get("vel_x", 16.0)) * delta
			position.z += float(params.get("vel", 6.0)) * delta
			position.y = origem.y + sin(_t * 2.0 + float(params.get("fase", 0.0))) * 2.0
		"escolta":
			_mover_escolta(delta, z_trilho)
		"kamikaze":
			var desejo := (alvo - global_position).normalized() * _vel.length()
			if global_position.z > alvo.z - 12.0:
				desejo = _vel  # passou do ponto: segue reto
			_vel = _vel.lerp(desejo, 1.0 - exp(-1.6 * delta))
			position += _vel * delta
		"torre":
			pass
		"mina":
			position.y = origem.y + sin(_t * 1.5 + _fase_anim) * 0.6
			if global_position.distance_to(alvo) < 6.0 and jog.vivo:
				jog.receber_dano(22.0)
				morrer(false)
				return
		"alvo":
			var amp_a := float(params.get("amp", 0.8))
			position.x = origem.x + sin(_t * 0.9 + _fase_anim) * amp_a
			position.y = origem.y + cos(_t * 1.3 + _fase_anim) * amp_a * 0.6
		"deriva":
			position.x = origem.x + sin(_t * 0.7 + _fase_anim) * 2.5
			position.y = origem.y + sin(_t * 1.1 + _fase_anim) * 1.6
		"andador":
			var lado := float(params.get("lado", 1.0))
			var vel_a := float(GameData.INIMIGOS[tipo]["vel"])
			position.x = origem.x + sin(_t * vel_a / 14.0) * 14.0 * lado
			position.y = fase.altura_chao(position.x, position.z)
			visual.rotation.y = PI + (0.5 if cos(_t * vel_a / 14.0) * lado > 0.0 else -0.5) * 0.6
	_orientar(delta, alvo)
	_animar(delta)
	_tentar_atirar(delta, alvo)
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			for m in _malhas:
				m.material_overlay = null
	# Modo Arcade: o alvo passou da nave sem ser acertado
	if fase.arcade != null and not _escapou and global_position.z > z_trilho + 3.0:
		_escapou = true
		fase.arcade.perdido(self)
	# saiu da tela por trás da câmera
	if global_position.z > z_trilho + 26.0 or _t > 60.0:
		if fase.arcade != null and not _escapou:
			_escapou = true
			fase.arcade.perdido(self)
		queue_free()


func _mover_escolta(delta: float, z_trilho: float) -> void:
	var ancora := Vector3(0, fase.altura_trilho, z_trilho)
	var alvo_rel: Vector3 = params.get("alvo", Vector3(0, 4, -42))
	var duracao := float(params.get("duracao", 9.0))
	var rel: Vector3
	if _t < 2.2:
		# entra por trás da câmera e ultrapassa o jogador
		var k := smoothstep(0.0, 2.2, _t)
		var inicio: Vector3 = params.get("inicio", Vector3(alvo_rel.x * 2.0, alvo_rel.y + 6.0, 30.0))
		rel = inicio.lerp(alvo_rel, k)
	elif _t < 2.2 + duracao:
		var tt := _t - 2.2
		rel = alvo_rel + Vector3(sin(tt * 1.3 + _fase_anim) * 7.0, sin(tt * 2.1 + _fase_anim) * 2.5, sin(tt * 0.8) * 4.0)
	else:
		_fugindo = true
		var tt := _t - 2.2 - duracao
		rel = alvo_rel + Vector3(signf(alvo_rel.x + 0.01) * tt * tt * 12.0, tt * tt * 6.0, -tt * 30.0)
	position = ancora + rel


func _orientar(delta: float, alvo: Vector3) -> void:
	if not bool(visual.get_meta("virar", true)):
		var cabeca: Node3D = (visual.get_meta("cabeca") if visual.has_meta("cabeca") else null)
		if cabeca != null and cabeca.is_inside_tree():
			var alvo_cab := cabeca.global_position + (alvo - cabeca.global_position).normalized()
			if absf((alvo_cab - cabeca.global_position).normalized().dot(Vector3.UP)) < 0.98:
				var q_alvo := cabeca.global_transform.looking_at(alvo_cab, Vector3.UP).basis.get_rotation_quaternion()
				var q := cabeca.global_basis.get_rotation_quaternion().slerp(q_alvo, 1.0 - exp(-4.0 * delta))
				cabeca.global_basis = Basis(q)
		return
	var dir: Vector3
	if comportamento == "kamikaze":
		dir = _vel.normalized()
	elif comportamento == "escolta" and not _fugindo:
		dir = (alvo - global_position).normalized()
	elif comportamento == "escolta":
		dir = Vector3(0, 0, -1)
	else:
		dir = (alvo - global_position).normalized()
	if dir.length() < 0.5 or absf(dir.y) > 0.98:
		return
	var b := Basis.looking_at(dir, Vector3.UP)
	visual.basis = visual.basis.slerp(b, 1.0 - exp(-5.0 * delta)).orthonormalized()


func _animar(delta: float) -> void:
	var t := _t + _fase_anim
	var cauda: Node3D = (visual.get_meta("anim_cauda") if visual.has_meta("anim_cauda") else null)
	if cauda:
		cauda.rotation.y = sin(t * 9.0) * 0.45
	var asas: Array = visual.get_meta("anim_asas", [])
	var va := float(visual.get_meta("velocidade_asas", 30.0))
	for par in asas:
		(par[0] as Node3D).rotation.z = sin(t * va) * 0.55 * float(par[1])
	var rotor: Node3D = (visual.get_meta("anim_rotor") if visual.has_meta("anim_rotor") else null)
	if rotor:
		rotor.rotate_y(delta * 1.2)
	var rotor_z: Node3D = (visual.get_meta("anim_rotor_z") if visual.has_meta("anim_rotor_z") else null)
	if rotor_z:
		rotor_z.rotate_z(delta * 3.0)
	var pulso: Node3D = (visual.get_meta("anim_pulso") if visual.has_meta("anim_pulso") else null)
	if pulso:
		if not pulso.has_meta("escala_base"):
			pulso.set_meta("escala_base", pulso.scale)
		var eb: Vector3 = pulso.get_meta("escala_base")
		var s := 1.0 + sin(t * 3.0) * 0.08
		pulso.scale = Vector3(eb.x * s, eb.y / s, eb.z * s)
	var tent: Node3D = (visual.get_meta("anim_tentaculos") if visual.has_meta("anim_tentaculos") else null)
	if tent:
		tent.rotation = Vector3(sin(t * 1.3) * 0.12, t * 0.3, cos(t * 1.1) * 0.12)
	var pernas: Array = visual.get_meta("anim_pernas", [])
	for par in pernas:
		var ciclo := t * 4.2 + (PI if float(par[2]) > 0.0 else 0.0)
		(par[0] as Node3D).rotation.x = sin(ciclo) * 0.45
		(par[1] as Node3D).rotation.x = maxf(0.0, -cos(ciclo)) * 0.7
	var pisca: Array = visual.get_meta("anim_pisca", [])
	for p in pisca:
		(p as Node3D).visible = fmod(t, 0.8) < 0.4


func _tentar_atirar(delta: float, alvo: Vector3) -> void:
	if intervalo_tiro <= 0.0 or not fase.jogador.vivo or _fugindo:
		return
	_cd_tiro -= delta
	if _cd_tiro > 0.0:
		return
	var dist := global_position.distance_to(alvo)
	var na_frente := global_position.z < alvo.z - 18.0
	if not na_frente or dist > 160.0 or dist < 12.0:
		return
	_cd_tiro = intervalo_tiro * randf_range(0.8, 1.25)
	var origem_tiro := global_position + centro + (alvo - global_position - centro).normalized() * (raio + 0.8)
	var vel_tiro := 48.0
	var t_voo := dist / (vel_tiro + fase.velocidade_atual)
	var previsto := alvo + Vector3(fase.jogador.vel.x, fase.jogador.vel.y, -fase.velocidade_atual) * t_voo * 0.9
	var dir := (previsto - origem_tiro).normalized()
	var tipo_bala := "bola"
	match fase.tema:
		"selva":
			tipo_bala = "bola_verde"
		"gelo":
			tipo_bala = "bola_azul"
		"cristal":
			tipo_bala = "bola_roxa"
		"espaco":
			var v := str(fase.dados.get("variante", ""))
			tipo_bala = "bola_roxa" if v == "nebulosa" else ("bola_azul" if v == "gelo" else "bola")
	fase.projeteis.disparar_inimigo(origem_tiro, dir * vel_tiro, 10.0, tipo_bala)
	if tipo == "agua_viva" or tipo == "planta" or tipo == "cristal":
		for ang in [-0.18, 0.18]:
			fase.projeteis.disparar_inimigo(origem_tiro, dir.rotated(Vector3.UP, ang) * vel_tiro * 0.9, 10.0, tipo_bala)
	Game.sfx.tocar("laser_inimigo", -16.0)


func receber_dano(qtd: float, _ponto: Vector3 = Vector3.ZERO) -> void:
	if not vivo:
		return
	hp -= qtd
	_flash = 0.07
	for m in _malhas:
		m.material_overlay = _mat_flash
	if hp <= 0.0:
		morrer(true)
	else:
		Game.sfx.tocar("impacto", -10.0, 0.2)
		_arrancar_placas()


## Alvo blindado: cada acerto arranca placas da blindagem (meta "placas" do
## modelo esculpido), até sobrar só o núcleo exposto para o golpe final.
func _arrancar_placas() -> void:
	if visual == null or not visual.has_meta("placas"):
		return
	var placas: Array = visual.get_meta("placas")
	if not visual.has_meta("placas_total"):
		visual.set_meta("placas_total", placas.size())
	var total := int(visual.get_meta("placas_total"))
	var restantes := int(floor(total * clampf(hp / maxf(hp_max, 0.001), 0.0, 1.0)))
	var c0 := global_position + centro
	while placas.size() > restantes:
		var p := placas.pop_back() as MeshInstance3D
		if p == null or not is_instance_valid(p) or p.mesh == null:
			continue
		_malhas.erase(p)
		p.material_overlay = null
		var gt := p.global_transform
		var meio := gt * p.mesh.get_aabb().get_center()
		var dir := meio - c0
		dir = dir.normalized() if dir.length() > 0.05 else Vector3.UP
		p.get_parent().remove_child(p)
		fase.add_child(p)
		p.global_transform = gt
		var giro := Vector3(randf_range(-7.0, 7.0), randf_range(-7.0, 7.0), randf_range(-7.0, 7.0))
		var tw := p.create_tween().set_parallel()
		tw.tween_property(p, "global_position", gt.origin + dir * 11.0 + Vector3(0, 2.5, 0), 1.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(p, "rotation", p.rotation + giro, 1.0)
		tw.tween_property(p, "scale", p.scale * 0.15, 0.6).set_delay(0.4)
		tw.chain().tween_callback(p.queue_free)
		Efeitos.faisca(fase, meio, Color(1.0, 0.55, 0.2))


func morrer(pelo_jogador: bool) -> void:
	if not vivo:
		return
	vivo = false
	Efeitos.explosao(fase, global_position + centro, raio * 1.3, fase.tema)
	Game.sfx.tocar("explosao", -3.0, 0.15)
	fase.tremer(0.15)
	if pelo_jogador:
		fase.inimigo_abatido(self)
	elif fase.arcade != null and not _escapou:
		_escapou = true
		fase.arcade.perdido(self)
	queue_free()

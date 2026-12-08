class_name NaveJogador
extends Node3D
## =============================================================================
##  Nave do jogador nas fases (modo "trilho"): move-se num retângulo em frente
##  à câmera enquanto o trilho avança sozinho.
##  Controles: WASD/setas mover · Espaço/clique atirar · B/botão direito bomba
##             Q/E giro (rebate tiros) · Shift turbo · Ctrl freio
## =============================================================================

signal morreu

const ESCUDO_MAX := 100.0
const ENERGIA_MAX := 100.0
const VEL_MAX := 24.0
const ACELERACAO := 95.0

var fase: FaseBase
var escudo := ESCUDO_MAX
var energia := ENERGIA_MAX
var bombas := 3
var nivel_laser := 1
var vivo := true
var vel := Vector2.ZERO
var automatico := false  # piloto automático de teste (--auto)

var pivo: Node3D
var modelo: Node3D
var area: Area3D
var escudo_visual: MeshInstance3D
var mira_perto: MeshInstance3D
var mira_longe: MeshInstance3D

var _invulneravel := 0.0
var _cd_tiro := 0.0
var _giro_t := 0.0
var _giro_dir := 0.0
var _giro_cd := 0.0
var _giro_ang := 0.0
var _turbo := false
var _freio := false
var _chamas: Array = []
var _tempo := 0.0
var _mat_escudo: ShaderMaterial
var _auto_alvo := Vector2.ZERO
var _auto_t := 0.0


func _ready() -> void:
	pivo = Node3D.new()
	add_child(pivo)
	modelo = Modelos.nave_jogador()
	pivo.add_child(modelo)
	_chamas = modelo.get_meta("chamas", [])
	# escudo visível ao levar dano
	_mat_escudo = Shaders.material("escudo", {"cor": Color(0.4, 0.85, 1.0), "intensidade": 0.0})
	escudo_visual = Modelos.parte(pivo, Modelos.esfera(32), _mat_escudo, Vector3(0, 0, 0.2), Vector3.ZERO, Vector3(7.0, 3.0, 7.5))
	escudo_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# colisão
	area = Area3D.new()
	area.collision_layer = GameData.CAMADA_JOGADOR
	area.collision_mask = GameData.CAMADA_INIMIGO | GameData.CAMADA_OBSTACULO | GameData.CAMADA_ITEM
	area.monitorable = true
	var forma := CollisionShape3D.new()
	var esf := SphereShape3D.new()
	esf.radius = 1.4
	forma.shape = esf
	area.add_child(forma)
	add_child(area)
	area.set_meta("entidade", self)
	area.area_entered.connect(_ao_tocar)
	# miras 3D
	var mira_mat := Shaders.material("mira", {"cor": Color(0.35, 1.0, 0.6, 0.9)})
	var mira_mat2 := Shaders.material("mira", {"cor": Color(0.35, 1.0, 0.6, 0.6), "centro": 0.0})
	mira_perto = MeshInstance3D.new()
	var q1 := QuadMesh.new()
	q1.size = Vector2(2.6, 2.6)
	mira_perto.mesh = q1
	mira_perto.material_override = mira_mat
	mira_perto.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mira_longe = MeshInstance3D.new()
	var q2 := QuadMesh.new()
	q2.size = Vector2(5.0, 5.0)
	mira_longe.mesh = q2
	mira_longe.material_override = mira_mat2
	mira_longe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fase.add_child(mira_perto)
	fase.add_child(mira_longe)
	automatico = Game.args.has("auto")


func girando() -> bool:
	return _giro_t > 0.0


func multiplicador_velocidade() -> float:
	if _turbo:
		return 1.65
	if _freio:
		return 0.55
	return 1.0


func direcao_mira() -> Vector3:
	return -pivo.global_transform.basis.z


func _physics_process(delta: float) -> void:
	_tempo += delta
	if not vivo:
		return
	var entrada := Input.get_vector("mover_esquerda", "mover_direita", "mover_baixo", "mover_cima")
	if bool(Game.config.get("inverter_y", false)):
		entrada.y = -entrada.y
	if automatico:
		entrada = _entrada_automatica(delta)
	if fase.estado == "vitoria":
		entrada = Vector2(-position.x, -position.y).limit_length(1.0) * 0.5
	var vmax := VEL_MAX * (1.5 if girando() else 1.0)
	vel = vel.move_toward(entrada * vmax, ACELERACAO * delta)
	position.x += vel.x * delta
	position.y += vel.y * delta
	if absf(position.x) > fase.limite_x:
		position.x = clampf(position.x, -fase.limite_x, fase.limite_x)
		vel.x = 0.0
	if position.y < fase.limite_y_min or position.y > fase.limite_y_max:
		position.y = clampf(position.y, fase.limite_y_min, fase.limite_y_max)
		vel.y = 0.0
	# inclinações: o pivô define para onde a nave aponta (mira), o modelo rola
	var pitch := vel.y / VEL_MAX * 0.32
	var yaw := -vel.x / VEL_MAX * 0.28
	pivo.rotation.x = lerp_angle(pivo.rotation.x, pitch, 1.0 - exp(-10.0 * delta))
	pivo.rotation.y = lerp_angle(pivo.rotation.y, yaw, 1.0 - exp(-10.0 * delta))
	var roll_alvo := -vel.x / VEL_MAX * 0.75
	if girando():
		_giro_t -= delta
		_giro_ang += _giro_dir * TAU / 0.45 * delta
		if _giro_t <= 0.0:
			_giro_ang = 0.0
	else:
		_giro_cd -= delta
	modelo.rotation.z = lerp_angle(modelo.rotation.z, roll_alvo, 1.0 - exp(-8.0 * delta)) if not girando() else roll_alvo + _giro_ang
	# ações
	if fase.estado == "jogando" or fase.estado == "chefe":
		_processar_acoes(delta)
	# turbo / freio
	_turbo = (Input.is_action_pressed("turbo") or (automatico and _auto_t > 6.0 and _auto_t < 7.0)) and energia > 1.0 and fase.estado == "jogando"
	_freio = Input.is_action_pressed("freio") and energia > 1.0 and fase.estado == "jogando"
	if _turbo or _freio:
		energia = maxf(0.0, energia - 32.0 * delta)
	else:
		energia = minf(ENERGIA_MAX, energia + 18.0 * delta)
	# invulnerabilidade pisca a nave
	if _invulneravel > 0.0:
		_invulneravel -= delta
		modelo.visible = int(_invulneravel * 20.0) % 2 == 0 or _invulneravel <= 0.0
	var intens := float(_mat_escudo.get_shader_parameter("intensidade"))
	_mat_escudo.set_shader_parameter("intensidade", maxf(0.0, intens - delta * 3.0) if not girando() else 0.8)
	_animar_chamas()
	_atualizar_miras()


func _processar_acoes(delta: float) -> void:
	_cd_tiro -= delta
	var atirando := Input.is_action_pressed("atirar") or automatico
	if atirando and _cd_tiro <= 0.0:
		_atirar()
	if (Input.is_action_just_pressed("bomba") or (automatico and _auto_t > 3.0 and _auto_t < 3.05)) and bombas > 0:
		bombas -= 1
		var dir := direcao_mira()
		fase.projeteis.disparar_jogador(pivo.global_position + dir * 3.0, dir * 110.0 + Vector3(0, 0, -fase.velocidade_atual), 0.0, "bomba")
		Game.sfx.tocar("plasma", -2.0)
	if _giro_cd <= 0.0 and not girando():
		var dir_giro := 0.0
		if Input.is_action_just_pressed("girar_esquerda"):
			dir_giro = 1.0
		elif Input.is_action_just_pressed("girar_direita"):
			dir_giro = -1.0
		if dir_giro != 0.0:
			_giro_t = 0.45
			_giro_dir = dir_giro
			_giro_cd = 0.35
			vel.x += -dir_giro * 14.0
			Game.sfx.tocar("giro", -2.0)


func _atirar() -> void:
	var dir := direcao_mira()
	var base := pivo.global_position
	var lado := pivo.global_transform.basis.x
	var vel_mundo := dir * 240.0 + Vector3(0, 0, -fase.velocidade_atual)
	match nivel_laser:
		1:
			_cd_tiro = 0.13
			fase.projeteis.disparar_jogador(base + dir * 3.5, vel_mundo, 1.0, "laser")
			Game.sfx.tocar("laser", -14.0, 0.08)
		2:
			_cd_tiro = 0.12
			for s in [-1.0, 1.0]:
				fase.projeteis.disparar_jogador(base + lado * 2.75 * s + dir * 1.0 + Vector3(0, -0.28, 0), vel_mundo, 1.0, "laser")
			Game.sfx.tocar("laser", -13.0, 0.08)
		_:
			_cd_tiro = 0.11
			for s in [-1.0, 1.0]:
				fase.projeteis.disparar_jogador(base + lado * 2.75 * s + dir * 1.0 + Vector3(0, -0.28, 0), vel_mundo * 1.05, 2.0, "plasma")
			Game.sfx.tocar("plasma", -14.0, 0.06)


func receber_dano(qtd: float, _ponto: Vector3 = Vector3.ZERO) -> void:
	if not vivo or _invulneravel > 0.0 or fase.estado == "vitoria":
		return
	if fase.arcade != null:
		fase.arcade.colisao()  # no arcade a batida também quebra o combo
	if Game.args.has("invencivel"):
		qtd = 0.0
	escudo -= qtd
	_invulneravel = 0.8
	_mat_escudo.set_shader_parameter("intensidade", 2.2)
	fase.tremer(0.7)
	fase.hud.flash_dano()
	Game.sfx.tocar("dano", -2.0)
	if escudo <= 0.0:
		escudo = 0.0
		morrer()


func curar(qtd: float) -> void:
	escudo = minf(ESCUDO_MAX, escudo + qtd)


func morrer() -> void:
	vivo = false
	modelo.visible = false
	escudo_visual.visible = false
	mira_perto.visible = false
	mira_longe.visible = false
	Efeitos.explosao(fase, global_position, 4.5, fase.tema)
	Game.sfx.tocar("explosao_grande")
	morreu.emit()


func _ao_tocar(outra: Area3D) -> void:
	if not vivo or not outra.has_meta("entidade"):
		return
	var ent: Object = outra.get_meta("entidade")
	if not is_instance_valid(ent):
		return
	if ent is Item:
		(ent as Item).coletar(self)
	elif ent is Inimigo:
		var ini := ent as Inimigo
		receber_dano(ini.dano_colisao())
		if fase.arcade != null:
			ini.morrer(false)  # bater no alvo não conta como acerto
		else:
			ini.receber_dano(20.0, global_position)
	elif ent is Obstaculo:
		receber_dano((ent as Obstaculo).dano)
		vel = -vel * 0.5
	elif ent.has_method("dano_colisao"):
		receber_dano(float(ent.call("dano_colisao")))


func _animar_chamas() -> void:
	var forca := multiplicador_velocidade()
	for c in _chamas:
		var mi := c as MeshInstance3D
		var f := (0.85 + randf() * 0.3) * forca
		mi.scale = Vector3(0.42, 1.6 * f, 0.42)
		mi.position.z = 2.76 + 0.8 * f


func _atualizar_miras() -> void:
	var dir := direcao_mira()
	var p := pivo.global_position
	mira_perto.global_position = p + dir * 22.0
	mira_longe.global_position = p + dir * 48.0
	var visivel := fase.estado == "jogando" or fase.estado == "chefe"
	mira_perto.visible = visivel
	mira_longe.visible = visivel


## Piloto automático usado nos testes (--auto): desvia e atira sem parar.
func _entrada_automatica(delta: float) -> Vector2:
	_auto_t += delta
	if int(_auto_t * 10.0) % 15 == 0:
		_auto_alvo = Vector2(randf_range(-fase.limite_x, fase.limite_x), randf_range(fase.limite_y_min, fase.limite_y_max))
	var d := _auto_alvo - Vector2(position.x, position.y)
	return d.limit_length(4.0) / 4.0

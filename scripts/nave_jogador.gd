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
var escudo_max := ESCUDO_MAX
var energia_max := ENERGIA_MAX
var regen_energia := 18.0
var vel_lateral_mult := 1.0
var reducao_dano := 0.0
var dano_mult := 1.0
var bombas_max := 9
var regen_escudo := 0.0
var arma := "padrao"
var _sem_dano := 0.0
var vivo := true
var vel := Vector2.ZERO
var automatico := false  # piloto automático de teste (--auto)

var pivo: Node3D
var modelo: Node3D
var area: Area3D
var escudo_visual: MeshInstance3D
## A mira é uma só e fica lá fora, no ponto onde os canhões convergem. Com um
## inimigo na linha de tiro ela trava nele (vai para a distância dele, fecha e
## fica vermelha) e os tiros convergem ali.
const DIST_MIRA := 48.0
const MIRA_TELA := 0.15       # tamanho na tela (fração da distância até a câmera)
var mira: MeshInstance3D
var dist_mira := DIST_MIRA
var _mat_mira: ShaderMaterial
var _trava := 0.0
var _travado := false
var _claroes: Array = []      # [nariz, asa direita, asa esquerda]
var _forca_clarao := [0.0, 0.0, 0.0]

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
## Módulo abissal (só na fase do mar): o gerador de escudo envolve a X-1 num
## campo de pressão facetado que segura o oceano do lado de fora, e os motores
## passam a sugar e cuspir água (hidrojatos). Fora da água ele se recolhe.
var modo_submarino := false
var _campo: Node3D = null
var _mat_campo: ShaderMaterial = null
var _mat_campo_int: ShaderMaterial = null
var _campo_int: MeshInstance3D = null
var _jatos: Array = []      # [MeshInstance3D do bocal aceso, StandardMaterial3D, raio]
var _bolhas: Array = []     # GPUParticles3D, uma por bocal
var _impacto_campo := 0.0
static var _tex_bolha: ImageTexture = null
static var _env_malha: ArrayMesh = null
var _campo_ext: MeshInstance3D = null


func _ready() -> void:
	pivo = Node3D.new()
	add_child(pivo)
	modelo = Modelos.nave_jogador()
	pivo.add_child(modelo)
	_chamas = modelo.get_meta("chamas", [])
	_aplicar_configuracao()
	# (a nave nasce antes de a fase montar o ambiente: decide pelo tipo da fase)
	modo_submarino = fase.tema == "oceano" or str(fase.dados.get("tipo", "")) == "oceano"
	if modo_submarino:
		_montar_modulo_abissal()
		Game.sfx.iniciar_laco("hidrojato", -7.0, 0.8, 1.0, self)
	else:
		Game.sfx.iniciar_laco("motor", -15.0, 0.6, 1.0, self)
	# escudo visível ao levar dano
	# campo de energia facetado, justo ao formato da nave (não uma bolha)
	_mat_escudo = Shaders.material("escudo_facetado", {"cor": Color(0.4, 0.85, 1.0), "intensidade": 0.0})
	var forma_escudo: Array = modelo.get_meta("escudo_forma", [Vector3(0, 0.05, 0.25), Vector3(3.3, 1.15, 3.6)])
	escudo_visual = Modelos.parte(pivo, Modelos.casca_facetada(2), _mat_escudo, forma_escudo[0], Vector3.ZERO, forma_escudo[1])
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
	# a mira (uma só), lá fora no mundo
	_mat_mira = Shaders.material("mira", {"cor": Color(0.35, 1.0, 0.6, 0.95)})
	mira = MeshInstance3D.new()
	var q1 := QuadMesh.new()
	q1.size = Vector2(1.0, 1.0)
	mira.mesh = q1
	mira.material_override = _mat_mira
	mira.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mira.extra_cull_margin = 4.0
	fase.add_child(mira)
	# clarões na boca dos canhões (nariz e asas), presos à nave
	var mat_clarao := Shaders.material("clarao")
	var q2 := QuadMesh.new()
	q2.size = Vector2(1.0, 1.0)
	for pos in _canhoes():
		var c := MeshInstance3D.new()
		c.mesh = q2
		c.material_override = mat_clarao
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.position = pos
		c.visible = false
		pivo.add_child(c)
		_claroes.append(c)
	automatico = Game.args.has("auto")


## Bocas dos canhões [nariz, asa direita, asa esquerda] em coordenadas da nave.
func _canhoes() -> Array:
	return modelo.get_meta("canhoes", [Vector3(0, 0, -3.9), Vector3(2.75, -0.28, -1.45), Vector3(-2.75, -0.28, -1.45)])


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


func _aplicar_configuracao() -> void:
	# arcade: placar justo, peças de série (a pintura do hangar continua)
	var cfg := Inventario.config_nave(Inventario.PADRAO if Game.modo_arcade else {})
	escudo_max = float(cfg["escudo_max"])
	energia_max = float(cfg["energia_max"])
	regen_energia = float(cfg["regen_energia"])
	vel_lateral_mult = float(cfg["vel_lateral_mult"])
	reducao_dano = float(cfg["reducao_dano"])
	dano_mult = float(cfg["dano_mult"])
	bombas_max = int(cfg["bombas_max"])
	regen_escudo = float(cfg["regen_escudo"])
	arma = str(cfg["arma"])
	escudo = escudo_max
	energia = energia_max
	bombas = mini(int(cfg["bombas_iniciais"]), bombas_max)
	nivel_laser = int(cfg["laser_inicial"])
	Inventario.pintar(modelo)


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
	var vmax := VEL_MAX * vel_lateral_mult * (1.5 if girando() else 1.0)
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
		energia = minf(energia_max, energia + regen_energia * delta)
	# escudo regenerativo: volta sozinho depois de 3 s sem levar dano
	_sem_dano += delta
	if regen_escudo > 0.0 and _sem_dano > 3.0 and escudo < escudo_max:
		escudo = minf(escudo_max, escudo + regen_escudo * delta)
	# invulnerabilidade pisca a nave
	if _invulneravel > 0.0:
		_invulneravel -= delta
		# na câmera de cabine o casco externo fica sempre oculto (só pisca de fora)
		modelo.visible = (int(_invulneravel * 20.0) % 2 == 0 or _invulneravel <= 0.0) and fase.modo_camera != 0
	var intens := float(_mat_escudo.get_shader_parameter("intensidade"))
	_mat_escudo.set_shader_parameter("intensidade", maxf(0.0, intens - delta * 3.0) if not girando() else 0.8)
	if Game.args.has("ver_escudo"):  # testes: escudo sempre aceso
		_mat_escudo.set_shader_parameter("intensidade", 1.2)
	_animar_chamas()
	# o ronco do propulsor acompanha o turbo e o freio
	var f_som := multiplicador_velocidade()
	if modo_submarino:
		_atualizar_modulo_abissal(delta)
		Game.sfx.ajustar_laco("hidrojato", -7.0 + (f_som - 1.0) * 7.0, 0.85 + f_som * 0.15)
	else:
		Game.sfx.ajustar_laco("motor", -15.0 + (f_som - 1.0) * 9.0, 0.8 + f_som * 0.2)
	_atualizar_miras()


## Segura os canhões por alguns segundos (ex.: descida atmosférica no início).
func travar_tiro(segundos: float) -> void:
	_cd_tiro = maxf(_cd_tiro, segundos)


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
	var cima := pivo.global_transform.basis.y
	var avanco := Vector3(0, 0, -fase.velocidade_atual)
	# bocas dos canhões da nave (meta "canhoes" do modelo; X-1 por padrão)
	var cn := _canhoes()
	var c0: Vector3 = cn[0]
	var c1: Vector3 = cn[1]
	var c2: Vector3 = cn[2]
	var nariz := base + dir * (-c0.z - 0.4) + cima * c0.y
	var asa_d := base + lado * c1.x + dir * (-c1.z - 0.45) + cima * c1.y
	var asa_e := base + lado * c2.x + dir * (-c2.z - 0.45) + cima * c2.y
	var d := dano_mult
	var nv := clampi(nivel_laser, 1, 3)
	match arma:
		"duplo":
			_cd_tiro = [0.12, 0.11, 0.1][nv - 1]
			var t := "plasma" if nv == 3 else "laser"
			for p in [asa_d, asa_e]:
				_tiro(p, dir, 240.0, (2.0 if nv == 3 else 1.0) * d, t, avanco)
			if nv >= 2:
				_tiro(nariz, dir, 240.0, d, "laser", avanco)
			Game.sfx.tocar("plasma" if nv == 3 else "laser", -13.0, 0.08)
		"leque":
			_cd_tiro = [0.15, 0.14, 0.13][nv - 1]
			var n: int = [3, 5, 5][nv - 1]
			var abertura: float = [6.0, 12.0, 14.0][nv - 1]
			for k in n:
				var ang := deg_to_rad(lerpf(-abertura, abertura, float(k) / (n - 1)))
				_tiro(nariz, dir.rotated(cima, ang), 235.0, (1.4 if nv == 3 else 0.9) * d, "plasma" if nv == 3 else "laser", avanco)
			Game.sfx.tocar("laser", -12.0, 0.1)
		"feixe":
			_cd_tiro = [0.17, 0.16, 0.15][nv - 1]
			var dn := (2.2 if nv == 3 else 1.8) * d
			if nv != 2:
				_tiro(nariz, dir, 300.0, dn, "feixe", avanco)
			if nv >= 2:
				for p in [asa_d, asa_e]:
					_tiro(p, dir, 300.0, dn, "feixe", avanco)
			Game.sfx.tocar("laser", -11.0, 0.04)
		"canhao":
			_cd_tiro = [0.22, 0.21, 0.2][nv - 1]
			if nv != 2:
				_tiro(nariz, dir, 200.0, 3.6 * d, "canhao", avanco)
			if nv >= 2:
				for p in [asa_d, asa_e]:
					_tiro(p, dir, 200.0, 3.4 * d, "canhao", avanco)
			Game.sfx.tocar("plasma", -10.0, 0.05)
		"repetidora":
			_cd_tiro = [0.075, 0.07, 0.065][nv - 1]
			var dn: float = [1.0, 1.2, 1.3][nv - 1] * d
			for p in [asa_d, asa_e]:
				_tiro(p, dir.rotated(cima, randf_range(-0.012, 0.012)), 260.0, dn, "armada", avanco)
			if nv == 3:
				_tiro(nariz, dir, 260.0, dn, "armada", avanco)
			Game.sfx.tocar("laser", -17.0, 0.12)
		"prisma":
			_cd_tiro = [0.17, 0.16, 0.15][nv - 1]
			var n: int = [3, 5, 5][nv - 1]
			var abertura: float = [5.0, 9.0, 9.0][nv - 1]
			for k in n:
				var ang := deg_to_rad(lerpf(-abertura, abertura, float(k) / (n - 1)))
				_tiro(nariz, dir.rotated(cima, ang), 290.0, (2.0 if nv == 3 else 1.5) * d, "prisma", avanco)
			Game.sfx.tocar("plasma", -13.0, 0.08)
		_:
			match nv:
				1:
					_cd_tiro = 0.13
					_tiro(nariz, dir, 240.0, d, "laser", avanco)
					Game.sfx.tocar("laser", -14.0, 0.08)
				2:
					_cd_tiro = 0.12
					for p in [asa_d, asa_e]:
						_tiro(p, dir, 240.0, d, "laser", avanco)
					Game.sfx.tocar("laser", -13.0, 0.08)
				_:
					_cd_tiro = 0.11
					for p in [asa_d, asa_e]:
						_tiro(p, dir, 252.0, 2.0 * d, "plasma", avanco)
					Game.sfx.tocar("plasma", -14.0, 0.06)


func _tiro(pos: Vector3, direcao: Vector3, rapidez: float, dano: float, tipo: String, avanco: Vector3) -> void:
	# os canhões convergem no ponto da mira; o leque/espalhamento da arma
	# continua valendo em volta dessa linha
	var reto := direcao_mira()
	var conv := (pivo.global_position + reto * dist_mira - pos).normalized()
	var d := direcao
	if reto.dot(conv) < 0.99999:
		d = Basis(Quaternion(reto, conv)) * direcao
	fase.projeteis.disparar_jogador(pos, d * rapidez + avanco, dano, tipo)
	_clarao(pos, tipo)


## Acende o clarão do canhão mais próximo da posição do tiro.
func _clarao(pos: Vector3, tipo: String) -> void:
	var l := pivo.global_transform.affine_inverse() * pos
	var i := 0 if absf(l.x) < 1.0 else (1 if l.x > 0.0 else 2)
	var c := _claroes[i] as MeshInstance3D
	var cor := Projeteis.cor_tiro(tipo)
	# na cabine o clarão do nariz fica bem na frente dos olhos: menor
	var esc := 1.7 if i != 0 else (0.7 if fase.modo_camera == 0 else 1.5)
	if tipo in ["canhao", "plasma"]:
		esc *= 1.3
	c.scale = Vector3.ONE * esc * randf_range(0.85, 1.15)
	c.set_instance_shader_parameter("cor", Vector3(cor.r, cor.g, cor.b))
	c.set_instance_shader_parameter("giro", randf() * TAU)
	c.set_instance_shader_parameter("forca", 1.0)
	c.visible = true
	_forca_clarao[i] = 1.0


func _apagar_claroes(delta: float) -> void:
	for i in _claroes.size():
		if _forca_clarao[i] <= 0.0:
			continue
		_forca_clarao[i] = maxf(0.0, float(_forca_clarao[i]) - delta * 15.0)
		var c := _claroes[i] as MeshInstance3D
		c.set_instance_shader_parameter("forca", _forca_clarao[i])
		c.visible = _forca_clarao[i] > 0.0


func receber_dano(qtd: float, _ponto: Vector3 = Vector3.ZERO) -> void:
	if not vivo or _invulneravel > 0.0 or fase.estado == "vitoria":
		return
	if fase.arcade != null:
		fase.arcade.colisao()  # no arcade a batida também quebra o combo
	if Game.args.has("invencivel"):
		qtd = 0.0
	escudo -= qtd * (1.0 - reducao_dano)
	_sem_dano = 0.0
	_invulneravel = 0.8
	_mat_escudo.set_shader_parameter("intensidade", 2.2)
	if modo_submarino:
		_golpe_no_campo(_ponto)
	fase.tremer(0.7)
	fase.hud.flash_dano()
	Game.sfx.tocar("dano", -2.0)
	if escudo <= 0.0:
		escudo = 0.0
		morrer()


func curar(qtd: float) -> void:
	escudo = minf(escudo_max, escudo + qtd)


func morrer() -> void:
	if fase.exploracao:
		_restaurar_simulacao()
		return
	vivo = false
	Game.sfx.parar_laco("motor", 0.3)
	Game.sfx.parar_laco("hidrojato", 0.3)
	modelo.visible = false
	escudo_visual.visible = false
	mira.visible = false
	if _campo:
		_campo.visible = false
	for b in _bolhas:
		(b as GPUParticles3D).emitting = false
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
	if modo_submarino:
		return  # debaixo d'água não há chama: quem trabalha são os hidrojatos
	for c in _chamas:
		var mi := c as MeshInstance3D
		var f := (0.85 + randf() * 0.3) * forca
		mi.scale = Vector3(0.42, 1.6 * f, 0.42)
		mi.position.z = 2.76 + 0.8 * f


func _atualizar_miras() -> void:
	var delta := get_physics_process_delta_time()
	_apagar_claroes(delta)
	var dir := direcao_mira()
	var p := pivo.global_position
	# procura o inimigo mais próximo na linha de tiro (cone estreito)
	var melhor := -1.0
	for e in get_tree().get_nodes_in_group("inimigos"):
		var ini := e as Inimigo
		if ini == null or not ini.vivo:
			continue
		var v := ini.global_position - p
		var t := v.dot(dir)
		if t < 12.0 or t > 280.0:
			continue
		var tol := ini.raio + 1.2 + t * 0.03
		if (v - dir * t).length_squared() < tol * tol and (melhor < 0.0 or t < melhor):
			melhor = t
	if fase.chefe != null and is_instance_valid(fase.chefe) and fase.estado == "chefe":
		var v := fase.chefe.global_position - p
		var t := v.dot(dir)
		if t > 12.0 and t < 320.0 and (v - dir * t).length() < 7.0 + t * 0.03 and (melhor < 0.0 or t < melhor):
			melhor = t
	var travou := melhor > 0.0
	var dist_alvo := clampf(melhor, 25.0, 140.0) if travou else DIST_MIRA
	dist_mira = lerpf(dist_mira, dist_alvo, 1.0 - exp(-14.0 * delta))
	_trava = move_toward(_trava, 1.0 if travou else 0.0, delta * 7.0)
	if travou and not _travado:
		Game.sfx.tocar("menu", -20.0, 0.0)
	_travado = travou
	mira.global_position = p + dir * dist_mira
	var cam := get_viewport().get_camera_3d()
	var d_cam := cam.global_position.distance_to(mira.global_position) if cam else dist_mira
	mira.scale = Vector3.ONE * d_cam * MIRA_TELA * (1.0 - _trava * 0.1)
	_mat_mira.set_shader_parameter("trava", _trava)
	mira.visible = (fase.estado == "jogando" or fase.estado == "chefe") and not fase.em_descida()


## Piloto automático usado nos testes (--auto): desvia e atira sem parar.
func _entrada_automatica(delta: float) -> Vector2:
	_auto_t += delta
	# na luta contra o chefe o piloto de teste se alinha com um ponto fraco
	# vivo (troca a cada 3 s); fora dela, passeia ao acaso pela tela
	var ponto: Variant = _auto_ponto_fraco()
	if ponto is Vector3:
		var lp := (get_parent() as Node3D).to_local(ponto)
		_auto_alvo = Vector2(clampf(lp.x, -fase.limite_x, fase.limite_x), clampf(lp.y, fase.limite_y_min, fase.limite_y_max))
	elif int(_auto_t * 10.0) % 15 == 0:
		_auto_alvo = Vector2(randf_range(-fase.limite_x, fase.limite_x), randf_range(fase.limite_y_min, fase.limite_y_max))
	var d := _auto_alvo - Vector2(position.x, position.y)
	return d.limit_length(4.0) / 4.0


## Piloto de teste: posição global de um ponto fraco vivo do chefe (ou do
## núcleo, quando só ele resta); null fora da luta.
func _auto_ponto_fraco() -> Variant:
	var c := fase.chefe
	if c == null or not is_instance_valid(c) or c.entrando or c.morto:
		return null
	var vivos: Array[ParteChefe] = []
	for p in c.partes:
		if not p.destruida:
			vivos.append(p)
	if vivos.is_empty():
		return c.nucleo.global_position if not c.nucleo.destruida else null
	return vivos[int(_auto_t / 3.0) % vivos.size()].global_position


# -----------------------------------------------------------------------------
#  Módulo abissal (fase do mar)
# -----------------------------------------------------------------------------
func _montar_modulo_abissal() -> void:
	# envelope de pressão: segue a rolagem da nave, mas fica fora do modelo
	# para continuar valendo (por dentro) na câmera de cabine
	_campo = Node3D.new()
	_campo.name = "CampoPressao"
	pivo.add_child(_campo)
	var envelope := _malha_envelope()
	var cor := Color(0.36, 0.9, 1.0)
	var nome := "campo_pressao" if Game.qualidade() >= 1 else "campo_pressao_simples"
	_mat_campo = Shaders.material(nome, {"cor": cor, "intensidade": 1.0})
	_mat_campo_int = Shaders.material("campo_pressao_interno", {"cor": cor, "intensidade": 0.8})
	_mat_campo_int.render_priority = -1
	var env: Array = modelo.get_meta("envelope", [Vector3(0, 0.1, 0.25), Vector3(3.0, 1.75, 4.3)])
	var escala: Vector3 = env[1]
	var centro: Vector3 = env[0]
	for m in [_mat_campo_int, _mat_campo]:
		var mi := Modelos.parte(_campo, envelope, m, centro, Vector3.ZERO, escala)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2.0
		if m == _mat_campo_int:
			_campo_int = mi
		else:
			_campo_ext = mi
	# hidrojatos: nada de cone de luz — só o bocal aceso e o rastro de bolhas
	var cor_motor := Color(0.4, 0.85, 1.0)
	var id_motor := Inventario.equipado("motor_cor")
	if Inventario.CORES_MOTOR.has(id_motor):
		cor_motor = Inventario.CORES_MOTOR[id_motor]["cor"]
	var cor_jato := cor_motor.lerp(Color(0.75, 0.95, 1.0), 0.5)
	for c in _chamas:
		var ch := c as MeshInstance3D
		ch.visible = false
		var pai := ch.get_parent() as Node3D
		var base := Vector3(ch.position.x, ch.position.y, ch.position.z - ch.scale.y * 0.5)
		var raio := clampf(ch.scale.x * 0.5, 0.16, 0.36)
		var bocal := SphereMesh.new()
		bocal.radius = 1.0
		bocal.height = 2.0
		bocal.radial_segments = 20
		bocal.rings = 10
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.disable_receive_shadows = true
		mat.albedo_color = Color(cor_jato.r, cor_jato.g, cor_jato.b, 0.85)
		mat.rim_enabled = false
		var j := MeshInstance3D.new()
		j.mesh = bocal
		j.material_override = mat
		j.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		j.scale = Vector3(raio, raio, raio * 0.35)
		j.position = base + Vector3(0, 0, 0.04)
		pai.add_child(j)
		_jatos.append([j, mat, raio])
		var b := _emissor_bolhas()
		b.position = base + Vector3(0, 0, 0.35)
		pai.add_child(b)
		_bolhas.append(b)


func _atualizar_modulo_abissal(delta: float) -> void:
	var forca := multiplicador_velocidade()
	# o envelope rola junto com o casco (a asa nunca fura o campo)
	_campo.rotation.z = modelo.rotation.z
	# a face de dentro só aparece na câmera de cabine
	_campo_int.visible = fase.modo_camera == 0
	_impacto_campo = maxf(0.0, _impacto_campo - delta * 1.6)
	if Game.args.has("ver_golpe") and _impacto_campo <= 0.0:  # testes: golpes seguidos no campo
		_golpe_no_campo(Vector3.ZERO)
	var avanco := clampf((forca - 1.0) / 0.65, 0.0, 1.0)
	_mat_campo.set_shader_parameter("avanco", avanco)
	_mat_campo.set_shader_parameter("impacto", _impacto_campo)
	_mat_campo.set_shader_parameter("intensidade", 1.0 + _impacto_campo * 0.4)
	_mat_campo_int.set_shader_parameter("impacto", _impacto_campo)
	_mat_campo_int.set_shader_parameter("avanco", avanco)
	for item in _jatos:
		var j := item[0] as MeshInstance3D
		var raio := float(item[2])
		var f := clampf(forca * (0.94 + randf() * 0.08), 0.6, 1.7)
		j.scale = Vector3(raio, raio, raio * 0.35) * (0.85 + f * 0.15)
		var mat := item[1] as StandardMaterial3D
		mat.albedo_color.a = clampf(0.45 + f * 0.35, 0.4, 1.0)
	for b in _bolhas:
		(b as GPUParticles3D).amount_ratio = clampf(0.45 + forca * 0.5, 0.3, 1.0)


## Ponto do golpe no envelope (no espaço da malha) para a onda de choque.
func _golpe_no_campo(ponto: Vector3) -> void:
	_impacto_campo = 1.0
	if _campo_ext == null or _mat_campo == null:
		return
	var d := Vector3(randf_range(-0.6, 0.6), randf_range(-0.2, 0.5), -1.0)
	if ponto != Vector3.ZERO:
		var local := _campo_ext.to_local(ponto)
		if local.length() > 0.05:
			d = local
	d = d.normalized()
	_mat_campo.set_shader_parameter("ponto_impacto", d)
	_mat_campo_int.set_shader_parameter("ponto_impacto", d)


## Envelope hidrodinâmico (gota): proa afinada, popa cheia, normais lisas
## calculadas analiticamente — sem facetas, sem malha à vista.
static func _malha_envelope() -> ArrayMesh:
	if _env_malha != null:
		return _env_malha
	var esfera := SphereMesh.new()
	esfera.radius = 1.0
	esfera.height = 2.0
	esfera.radial_segments = 56
	esfera.rings = 28
	var arr := esfera.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns := PackedVector3Array()
	ns.resize(vs.size())
	for k in vs.size():
		var v := vs[k]
		# polo da esfera em Y → eixo da nave em Z (rotação, mantém o sentido das faces)
		var z := clampf(v.y, -1.0, 1.0)
		var radial := Vector2(v.x, -v.z)
		var ang := radial.angle() if radial.length() > 0.00001 else 0.0
		var r := _raio_envelope(z)
		var h := 0.002
		var dr := (_raio_envelope(minf(z + h, 1.0)) - _raio_envelope(maxf(z - h, -1.0))) / (minf(z + h, 1.0) - maxf(z - h, -1.0))
		vs[k] = Vector3(cos(ang) * r, sin(ang) * r, z)
		var n := Vector3(cos(ang), sin(ang), -dr)
		if r < 0.0005 or absf(z) > 0.9995:
			n = Vector3(0, 0, signf(z) if z != 0.0 else 1.0)
		ns[k] = n.normalized()
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TANGENT] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_env_malha = m
	return m


static func _raio_envelope(z: float) -> float:
	var base := sqrt(maxf(1.0 - z * z, 0.0))
	var t := clampf(-z, 0.0, 1.0)
	return base * (1.0 - 0.34 * t * t * (3.0 - 2.0 * t))


func _emissor_bolhas() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.2
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 16.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 7.0
	pm.inherit_velocity_ratio = 0.96
	pm.damping_min = 5.0
	pm.damping_max = 10.0
	pm.gravity = Vector3(0, 1.6, 0)  # empuxo: as bolhas sobem
	pm.scale_min = 0.035
	pm.scale_max = 0.1
	var curva := Curve.new()
	curva.add_point(Vector2(0.0, 0.35))
	curva.add_point(Vector2(0.25, 1.0))
	curva.add_point(Vector2(0.85, 1.1))
	curva.add_point(Vector2(1.0, 0.0))
	var ct := CurveTexture.new()
	ct.curve = curva
	pm.scale_curve = ct
	pm.turbulence_enabled = Game.qualidade() >= 2
	pm.turbulence_noise_strength = 1.3
	pm.turbulence_noise_scale = 1.6
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.08, Color(1, 1, 1, 0.95))
	g.add_point(0.75, Color(1, 1, 1, 0.7))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _textura_bolha()
	m.albedo_color = Color(0.7, 0.92, 1.0)
	m.disable_receive_shadows = true
	# perto da lente a bolha some (nada de aros gigantes cobrindo a tela)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 4.0
	m.distance_fade_max_distance = 10.0
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(int(64 * Game.densidade()), 24)
	p.lifetime = 1.1
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-24, -24, -30), Vector3(48, 48, 90))
	return p


## Bolha desenhada à mão (64 px): aro fino que pega a luz, miolo quase
## transparente e um reflexo no alto — lê como bolha de verdade mesmo pequena.
static func _textura_bolha() -> Texture2D:
	if _tex_bolha != null:
		return _tex_bolha
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / float(n) * 2.0 - Vector2.ONE
			var r := p.length()
			var aro := clampf(1.0 - absf(r - 0.8) / 0.13, 0.0, 1.0)
			aro = aro * aro * (3.0 - 2.0 * aro)
			var miolo := clampf(1.0 - r / 0.82, 0.0, 1.0) * 0.1
			var reflexo := clampf(1.0 - (p - Vector2(-0.3, -0.34)).length() / 0.2, 0.0, 1.0)
			reflexo *= reflexo
			var a := clampf(aro * 0.9 + miolo + reflexo, 0.0, 1.0) * clampf((0.98 - r) * 20.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	_tex_bolha = ImageTexture.create_from_image(img)
	return _tex_bolha


## Modo Aventura: o simulador não deixa a nave se perder — escudo de volta,
## alguns segundos de invulnerabilidade e a nave recentrada no corredor.
func _restaurar_simulacao() -> void:
	if _invulneravel > 1.0:
		escudo = escudo_max  # (o buraco negro zera o escudo a cada quadro)
		return
	escudo = escudo_max
	_invulneravel = 3.0
	_impacto_campo = 1.0
	vel = Vector2.ZERO
	position.x = 0.0
	position.y = 0.0
	Efeitos.explosao(fase, global_position, 2.2, fase.tema)
	fase.hud.aviso("SIMULAÇÃO — ESCUDO RESTAURADO", UI.COR_DESTAQUE, 2.0)
	Game.sfx.tocar("warp", -6.0, 0.0)

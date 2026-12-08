class_name ParteChefe
extends Node3D
## =============================================================================
##  Ponto fraco de um chefe (olhos, canhões, núcleo...). Fica preso dentro do
##  modelo do chefe e recebe tiros. "blindado" = protegido pelo escudo.
## =============================================================================

var chefe: Chefe
var hp := 30.0
var hp_max := 30.0
var raio := 2.0
var blindado := false
var destruida := false
var eh_nucleo := false
var area: Area3D
var _malhas: Array[MeshInstance3D] = []
var _flash := 0.0


func iniciar(c: Chefe, vida: float, r: float, nucleo: bool) -> void:
	chefe = c
	hp = vida
	hp_max = vida
	raio = r
	eh_nucleo = nucleo
	blindado = nucleo
	area = Area3D.new()
	area.collision_layer = GameData.CAMADA_INIMIGO
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	cs.shape = s
	area.add_child(cs)
	add_child(area)
	area.set_meta("entidade", self)
	for c2 in get_parent().get_children():
		if c2 is MeshInstance3D:
			_malhas.append(c2)


func dano_colisao() -> float:
	return 30.0


func receber_dano(qtd: float, ponto: Vector3 = Vector3.ZERO) -> void:
	if destruida or chefe.morto:
		return
	if blindado or chefe.entrando:
		Game.sfx.tocar("tink", -12.0)
		Efeitos.faisca(chefe.fase, ponto, Color(0.5, 0.8, 1.0))
		return
	hp -= qtd
	_flash = 0.06
	for m in _malhas:
		m.material_overlay = Inimigo._mat_flash
	Game.sfx.tocar("impacto", -12.0, 0.2)
	if hp <= 0.0:
		destruir()


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			for m in _malhas:
				if is_instance_valid(m):
					m.material_overlay = null


func destruir() -> void:
	destruida = true
	hp = 0.0
	area.collision_layer = 0
	Efeitos.explosao(chefe.fase, global_position, raio * 2.0, chefe.fase.tema)
	Game.sfx.tocar("explosao_grande", -2.0)
	chefe.fase.tremer(0.6)
	var alvo := get_parent() as Node3D
	var tw := alvo.create_tween()
	tw.tween_property(alvo, "scale", Vector3.ONE * 0.25, 0.35)
	for m in _malhas:
		m.material_override = Modelos.mat(Color(0.05, 0.05, 0.05), 0.5, 0.8)
	chefe.parte_destruida(self)

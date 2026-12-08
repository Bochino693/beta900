class_name Obstaculo
extends Node3D
## =============================================================================
##  Obstáculo com colisão (rochas, troncos, asteroides, destroços).
##  hp < 0 = indestrutível (absorve tiros). hp > 0 = destrutível.
## =============================================================================

var fase: FaseBase
var hp := -1.0
var dano := 20.0
var pontos := 0
var rotacao := Vector3.ZERO
## Velocidade de deriva (asteroides que cruzam o caminho).
var deriva := Vector3.ZERO
## Chamado quando é destruído (ex.: cápsula-prisão libera habitantes).
var ao_destruir: Callable = Callable()
## false = some sem explosão de fogo (ex.: cápsulas que soltam prisioneiros).
var explodir := true
var area: Area3D
var _malhas: Array[MeshInstance3D] = []
var _flash := 0.0


## formas: Array de [Shape3D, Transform3D]
func configurar(f: FaseBase, visual: Node3D, formas: Array, vida: float = -1.0, dano_colisao: float = 20.0) -> void:
	fase = f
	hp = vida
	add_to_group("obstaculos")
	dano = dano_colisao
	add_child(visual)
	area = Area3D.new()
	area.collision_layer = GameData.CAMADA_OBSTACULO
	area.collision_mask = 0
	area.monitoring = false
	for par in formas:
		var cs := CollisionShape3D.new()
		cs.shape = par[0]
		cs.transform = par[1]
		area.add_child(cs)
	add_child(area)
	area.set_meta("entidade", self)
	if hp > 0.0:
		_coletar(visual)


func _coletar(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			_malhas.append(c)
		_coletar(c)


func _physics_process(delta: float) -> void:
	if deriva != Vector3.ZERO:
		position += deriva * delta
	if rotacao != Vector3.ZERO:
		rotate_x(rotacao.x * delta)
		rotate_y(rotacao.y * delta)
		rotate_z(rotacao.z * delta)
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			for m in _malhas:
				m.material_overlay = null


func receber_dano(qtd: float, _ponto: Vector3 = Vector3.ZERO) -> void:
	if hp < 0.0:
		return
	hp -= qtd
	_flash = 0.06
	for m in _malhas:
		m.material_overlay = Inimigo._mat_flash
	if hp <= 0.0:
		if explodir:
			var tamanho := clampf(scale.x * 1.5, 1.5, 6.0)
			Efeitos.explosao(fase, global_position, tamanho, fase.tema)
			Game.sfx.tocar("explosao", -4.0, 0.2)
		fase.pontos += pontos
		if ao_destruir.is_valid():
			ao_destruir.call(global_position)
		queue_free()


static func esfera(raio: float, pos: Vector3 = Vector3.ZERO) -> Array:
	var s := SphereShape3D.new()
	s.radius = raio
	return [s, Transform3D(Basis.IDENTITY, pos)]


static func cilindro(raio: float, altura: float, pos: Vector3 = Vector3.ZERO) -> Array:
	var s := CylinderShape3D.new()
	s.radius = raio
	s.height = altura
	return [s, Transform3D(Basis.IDENTITY, pos)]


static func caixa(tamanho: Vector3, pos: Vector3 = Vector3.ZERO, b: Basis = Basis.IDENTITY) -> Array:
	var s := BoxShape3D.new()
	s.size = tamanho
	return [s, Transform3D(b, pos)]

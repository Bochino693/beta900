class_name BuracoNegro
extends Node3D
## =============================================================================
##  Buraco negro: puxa tudo dentro do raio de influência (gravidade ~ 1/d²).
##  Visual realista: sombra, anel de fótons, lente gravitacional que entorta
##  o fundo e disco de acreção com efeito Doppler.
##  Cruzar o horizonte de eventos = destruição.
## =============================================================================

var raio_horizonte := 6.0
var raio_influencia := 80.0
## Distância (em raios do horizonte) a partir da qual a nave não escapa mais
## sem ajuda (o motor da nave aguenta ~95 m/s² de aceleração lateral).
var ponto_sem_volta := 3.2
var aceleracao_escape := 95.0
var forca := 0.0
var inclinacao := Vector3(14, 0, 8)

var _disco: MeshInstance3D
var _lente: MeshInstance3D


func _ready() -> void:
	forca = aceleracao_escape * pow(ponto_sem_volta * raio_horizonte, 2.0)
	var rh := raio_horizonte
	# horizonte de eventos (preto absoluto)
	var horizonte := MeshInstance3D.new()
	horizonte.mesh = Modelos.esfera(40)
	var preto := StandardMaterial3D.new()
	preto.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preto.albedo_color = Color(0, 0, 0)
	preto.disable_fog = true
	horizonte.material_override = preto
	horizonte.scale = Vector3.ONE * rh * 2.0
	horizonte.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(horizonte)
	# disco de acreção
	_disco = MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2.ONE * rh * 16.0
	_disco.mesh = plano
	_disco.material_override = Shaders.material("disco_acrecao", {"interno": 0.2, "energia": 3.2})
	_disco.rotation_degrees = inclinacao
	_disco.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_disco)
	# lente gravitacional (quad sempre de frente para a câmera)
	_lente = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * rh * 10.0
	_lente.mesh = q
	_lente.material_override = Shaders.material("lente_gravitacional", {"raio_sombra": 0.2 * 1.0, "raio_einstein": 0.3})
	_lente.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lente.sorting_offset = -1.0
	add_child(_lente)
	(_disco.material_override as ShaderMaterial).render_priority = 1
	# luz quente do disco
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.55, 0.2)
	luz.light_energy = 3.0
	luz.omni_range = rh * 14.0
	add_child(luz)


## Aceleração gravitacional sentida em "p" (em m/s²).
func aceleracao_em(p: Vector3) -> Vector3:
	var d := global_position - p
	var dist := d.length()
	if dist > raio_influencia or dist < 0.01:
		return Vector3.ZERO
	var a := forca / maxf(dist * dist, raio_horizonte * raio_horizonte)
	var borda := 1.0 - smoothstep(raio_influencia * 0.65, raio_influencia, dist)
	return d / dist * a * borda


## 0 = fora da influência, 1 = no horizonte.
func proximidade(p: Vector3) -> float:
	var dist := global_position.distance_to(p)
	if dist >= raio_influencia:
		return 0.0
	return clampf(1.0 - (dist - raio_horizonte) / (raio_influencia - raio_horizonte), 0.0, 1.0)


func dentro_do_horizonte(p: Vector3, margem: float = 0.0) -> bool:
	return global_position.distance_to(p) < raio_horizonte + margem

class_name Planeta
extends Node3D
## =============================================================================
##  Planeta procedural: superfície (continentes, oceanos, gelo, lava), camada
##  de nuvens, atmosfera com espalhamento na borda e anéis opcionais.
##  Usado no mapa de navegação e no fundo das fases espaciais.
## =============================================================================

var id := "neridia"
var raio := 300.0
## Direção (no mundo) de onde vem a luz da estrela.
var dir_sol := Vector3(1.0, 0.3, 0.2)
var velocidade_rotacao := 0.02
var segmentos := 96

var superficie: MeshInstance3D
var nuvens: MeshInstance3D
var atmosfera: MeshInstance3D
var aneis: MeshInstance3D
var _mats: Array[ShaderMaterial] = []


func _ready() -> void:
	var dados: Dictionary = GameData.PLANETAS[id]
	var v: Dictionary = dados["visual"]
	var esf := SphereMesh.new()
	esf.radius = 1.0
	esf.height = 2.0
	esf.radial_segments = segmentos
	esf.rings = segmentos / 2
	# superfície
	var ms := Shaders.material("planeta", {
		"agua_funda": v["agua_funda"], "agua_rasa": v["agua_rasa"], "praia": v["praia"],
		"terra_a": v["terra_a"], "terra_b": v["terra_b"], "topo": v["topo"], "atmosfera": v["atmosfera"],
		"nivel_mar": v["nivel_mar"], "escala": v["escala"], "gelo": v["gelo"], "lava": v["lava"],
		"semente": v["semente"],
	})
	superficie = _esfera(esf, ms, raio)
	# nuvens
	if float(v["nuvens"]) > 0.0:
		var mn := Shaders.material("nuvens", {"cor_nuvem": v["cor_nuvem"], "cobertura": v["nuvens"], "semente": v["semente"]})
		nuvens = _esfera(esf, mn, raio * 1.012)
	# atmosfera (esfera maior, só a "casca" de trás, com brilho aditivo)
	var ma := Shaders.material("atmosfera", {"cor": v["atmosfera"], "raio_planeta": raio * 0.995, "raio_atm": raio * 1.11, "intensidade": 1.7})
	atmosfera = _esfera(esf, ma, raio * 1.11)
	# anéis
	if bool(v["aneis"]):
		aneis = MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(2, 2)
		aneis.mesh = q
		var m_anel := Shaders.material("aneis", {"cor_anel": v["cor_anel"], "interno": 0.55, "luz": 1.0})
		aneis.material_override = m_anel
		aneis.scale = Vector3.ONE * raio * 2.3
		aneis.rotation_degrees = Vector3(14, 0, 22)
		aneis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(aneis)
	definir_sol(dir_sol)
	rotation.y = randf() * TAU


func _esfera(malha: Mesh, m: ShaderMaterial, r: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malha
	mi.material_override = m
	mi.scale = Vector3.ONE * r
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_mats.append(m)
	return mi


func definir_sol(d: Vector3) -> void:
	dir_sol = d.normalized()
	for m in _mats:
		m.set_shader_parameter("dir_sol", dir_sol)


## Atualiza raio da atmosfera quando o planeta é reescalado pelo nó pai.
func definir_escala_global(s: float) -> void:
	scale = Vector3.ONE * s
	var m := atmosfera.material_override as ShaderMaterial
	m.set_shader_parameter("raio_planeta", raio * 0.995 * s)
	m.set_shader_parameter("raio_atm", raio * 1.11 * s)


func _physics_process(delta: float) -> void:
	superficie.rotate_y(delta * velocidade_rotacao)
	if nuvens:
		nuvens.rotate_y(delta * velocidade_rotacao * 1.35)

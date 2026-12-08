class_name Vitrine
extends Node3D
## =============================================================================
##  Vitrine de modelos (ferramenta de desenvolvimento). Mostra um modelo sob
##  luz de estúdio para conferir a modelagem de perto.
##    --vitrine=TIPO   rei_mar, soldador, nave, cabine ou qualquer tipo de Modelos.criar
##    --angulo=GRAUS   ângulo da câmera em volta do modelo (0 = de frente)
##    --dist=M         distância da câmera
##    --alvo=X,Y,Z     ponto para onde a câmera olha
##    --elev=M         altura da câmera em relação ao alvo
##    --fov=GRAUS      abertura da câmera
##    --mar            fundo/iluminação submarinos
## =============================================================================

var modelo: Node3D
var camera: Camera3D
var _t := 0.0


func _ready() -> void:
	var tipo := str(Game.args.get("vitrine", "rei_mar"))
	var mar := Game.args.has("mar")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.07, 0.1) if mar else Color(0.05, 0.055, 0.065)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.45, 0.55) if mar else Color(0.42, 0.44, 0.48)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.04
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	if mar:
		env.fog_enabled = true
		env.fog_light_color = Color(0.05, 0.22, 0.3)
		env.fog_density = 0.004
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# luz principal (sol), contraluz e preenchimento
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-38, -35, 0)
	sol.light_energy = 1.5
	sol.light_color = Color(0.85, 0.95, 1.0) if mar else Color(1.0, 0.96, 0.9)
	sol.shadow_enabled = true
	add_child(sol)
	var contra := DirectionalLight3D.new()
	contra.rotation_degrees = Vector3(-20, 150, 0)
	contra.light_energy = 1.1
	contra.light_color = Color(0.45, 0.8, 1.0)
	add_child(contra)
	var preench := DirectionalLight3D.new()
	preench.rotation_degrees = Vector3(-5, 60, 0)
	preench.light_energy = 0.3
	add_child(preench)

	modelo = _criar(tipo)
	add_child(modelo)

	camera = Camera3D.new()
	camera.fov = float(Game.args.get("fov", "40"))
	camera.far = 3000.0
	add_child(camera)
	camera.current = true
	_posicionar()


func _criar(tipo: String) -> Node3D:
	match tipo:
		"rei_mar":
			return Modelos.chefe_rei_mar()
		"soldador":
			return Modelos.chefe_soldador()
		"nave":
			return Modelos.nave_jogador()
	return Modelos.criar(tipo)


func _posicionar() -> void:
	var ang := deg_to_rad(float(Game.args.get("angulo", "0")))
	var dist := float(Game.args.get("dist", "40"))
	var elev := float(Game.args.get("elev", "0"))
	var alvo := Vector3.ZERO
	if Game.args.has("alvo"):
		var p := str(Game.args["alvo"]).split(",")
		if p.size() == 3:
			alvo = Vector3(float(p[0]), float(p[1]), float(p[2]))
	# frente do modelo = -Z
	camera.global_position = alvo + Vector3(sin(ang) * dist, elev, -cos(ang) * dist)
	camera.look_at(alvo, Vector3.UP)


func _process(delta: float) -> void:
	_t += delta
	if Game.args.has("girar"):
		modelo.rotation.y = _t * 0.4

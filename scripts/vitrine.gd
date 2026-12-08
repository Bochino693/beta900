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
		"glb":
			return _glb()
		"hd":
			# --vitrine=hd --script=res://scripts/modelos_naves.gd --tipo=caca
			var sc: Variant = load(str(Game.args.get("script", "res://scripts/modelos_naves.gd")))
			if sc != null:
				return sc.criar(str(Game.args.get("tipo", "nave")))
	return Modelos.criar(tipo)


## --vitrine=glb --arquivo=res://modelos3d/x.glb [--no=prefixo] [--espaco=M]
## Mostra as malhas de um .glb lado a lado (ou só as do prefixo dado), com
## materiais neutros que já usam a oclusão gravada nas cores dos vértices.
func _glb() -> Node3D:
	var raiz := Node3D.new()
	var caminho := str(Game.args.get("arquivo", "res://modelos3d/mar.glb"))
	var malhas := Modelos.malhas_glb(caminho)
	var prefixo := str(Game.args.get("no", ""))
	var espaco := float(Game.args.get("espaco", "0"))
	var grupos := {}
	for nome in malhas:
		var s := String(nome)
		if prefixo != "" and not s.begins_with(prefixo):
			continue
		var g := s.get_slice("__", 0)
		if not grupos.has(g):
			grupos[g] = []
		(grupos[g] as Array).append(s)
	var chaves := grupos.keys()
	chaves.sort()
	var x := 0.0
	for g in chaves:
		var pivo := Node3D.new()
		pivo.position.x = x
		raiz.add_child(pivo)
		for s in grupos[g]:
			var campo := String(s).get_slice("__", 1)
			var mi := MeshInstance3D.new()
			mi.mesh = malhas[s]
			mi.material_override = Shaders.material("vitrine_ao", {"cor": _cor_campo(campo)})
			pivo.add_child(mi)
		x += espaco
	return raiz


func _cor_campo(campo: String) -> Color:
	match campo:
		"rocha":
			return Color(0.42, 0.4, 0.36)
		"coral":
			return Color(0.95, 0.45, 0.4)
		"alga":
			return Color(0.25, 0.45, 0.15)
		"olho", "luz":
			return Color(0.4, 1.0, 0.9)
		"casco", "metal":
			return Color(0.45, 0.42, 0.38)
	return Color(0.6, 0.62, 0.66)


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

class_name FaunaArenaria
extends FaunaPlaneta
## =============================================================================
##  GALÁXIA X — vida de ARENÁRIA (cânion de arenito, Ato II).
##
##  Criada pela FaseDeserto em _configurar_ambiente (FaunaArenaria.instalar).
##  Bichos (modelos3d/fauna_areia_cristal.glb, ModelosFaunaAreiaCristal):
##    andejo    — manada de andarilhos de pernas de palafita e orelhas-vela;
##                levantam a cabeça, abrem as orelhas e debandam na poeira.
##    broquel   — manada de cascos de escudos espelhados; quando a nave passa
##                baixo (ou o sulcador chega) se fecham no casco e brilham.
##    sulcador  — predador que nada dentro da areia (só a nadadeira de fora)
##                e dá botes contra os broquéis; a nave perto faz ele emergir.
##    girandola — planadores de três asas girando nas térmicas.
##    duneiro   — o colosso, "um morro que anda": cruza o cânion por cima do
##                trilho (a nave passa sob a barriga), solta areia do lombo.
##  Cenário vivo: redemoinhos de poeira longe do trilho, miragem de calor nas
##  baixadas lá na frente, cardumes de poeira correndo pelas dunas com o
##  vento. Tudo some na tempestade de areia (que já tapa a vista sozinha).
## =============================================================================

## Onde o duneiro cruza: o cânion passa pelo trilho (centro perto de x = 0),
## sem colunatas, obeliscos ou marcos no caminho das patas e fora das
## tempestades de areia (para ser visto).
const D_COLOSSO := [795.0, 2310.0]

const ESP_ARENARIA := {
	"andejo": {"modo": "manada", "hp": 30.0, "pontos": 120, "escala": [0.88, 1.08], "margem": [26.0, 46.0], "livre": 27.0,
		"alarme": 135.0, "vis": 800.0, "a": 1.6, "grande": true, "voz": 1.0, "corpo": 0.95, "tam_queda": 2.2,
		"formas": [["pescoco1", 0.5], ["cabeca", 0.6], ["cauda2", 0.35]], "cor_golpe": Color(1.0, 0.8, 0.5)},
	"broquel": {"modo": "casco", "hp": 12.0, "pontos": 90, "escala": [0.9, 1.2], "margem": [14.0, 44.0], "livre": 8.0,
		"alarme": 95.0, "vis": 480.0, "a": 1.1, "grande": false, "voz": 1.0, "corpo": 1.05, "tam_queda": 1.0,
		"formas": [["cabeca", 0.45]], "cor_golpe": Color(1.0, 0.95, 0.8)},
	"sulcador": {"modo": "nadador", "hp": 10.0, "pontos": 100, "escala": [0.95, 1.2], "margem": [14.0, 44.0], "livre": 8.0,
		"alarme": 75.0, "vis": 480.0, "a": 2.0, "grande": false, "voz": 1.0, "corpo": 0.6, "fundo": 0.72, "tam_queda": 1.2,
		"formas": [["cabeca", 0.55], ["cauda2", 0.45]], "cor_golpe": Color(1.0, 0.75, 0.45)},
	"girandola": {"modo": "giro", "hp": 4.0, "pontos": 60, "escala": [1.0, 1.35], "margem": [14.0, 42.0], "livre": 16.0,
		"altura": [14.0, 40.0], "alarme": 70.0, "vis": 620.0, "a": 1.0, "grande": false, "voz": 1.0, "corpo": 0.55,
		"tam_queda": 0.8, "formas": [["cabeca", 0.5]], "disco": [3.1, 0.8], "cor_golpe": Color(1.0, 0.85, 0.6)},
	"duneiro": {"modo": "colosso", "hp": 1.0e9, "pontos": 0, "escala": [2.5, 2.6], "imortal": true, "vis": 0.0,
		"a": 7.0, "grande": true, "voz": 1.0, "corpo": 9.0, "pata_x": 11.0, "pata_z": 7.1,
		"formas": [["cabeca", 4.0]], "cor_golpe": Color(1.0, 0.8, 0.5)},
}

## Redemoinhos: [Node3D, MeshInstance3D, GPUParticles3D, vida, duração, velocidade (Vector3), altura]
var _redemoinhos: Array = []
var _cardumes: Array = []       # [GPUParticles3D, vida, velocidade (Vector3), fase]
var _miragem: MeshInstance3D
var _mat_miragem: ShaderMaterial
var _mat_redemoinho: ShaderMaterial
var _rng := RandomNumberGenerator.new()


## Chamada pela FaseDeserto no fim de _configurar_ambiente. null com
## --sem_fauna e --sem_ambiente_vivo juntos (fase original).
static func instalar(f: FaseBase) -> FaunaArenaria:
	if Game.args.has("sem_fauna") and Game.args.has("sem_ambiente_vivo"):
		return null
	var fa := FaunaArenaria.new()
	fa.name = "FaunaArenaria"
	fa.ESP = ESP_ARENARIA
	fa.tema_queda = "areia"
	fa.distancias_colosso = D_COLOSSO.duplicate()
	fa._instalar_em(f)
	return fa


func _nome_aquecer() -> String:
	return "fauna_aquecer_arenaria"


func _max_ax() -> float:
	return 52.0


# =============================================================================
#  Quem vive em cada trecho
# =============================================================================
func _povoar(r: RandomNumberGenerator, indice: int, z0: float, z1: float) -> void:
	var dens := Game.densidade()
	var zm := (z0 + z1) * 0.5
	if indice % 7 == 2 and r.randf() < 0.85:
		_manada(r, "andejo", 2 + int(round(2.0 * dens * r.randf())), zm, 10.0)
	if indice % 5 == 1 and r.randf() < 0.8:
		_manada(r, "broquel", 3 + int(round(4.0 * dens * r.randf())), zm + r.randf_range(-12.0, 12.0), 5.0)
	if indice % 9 == 4:
		_cacada(r, "broquel", "sulcador", zm, 3 + r.randi_range(0, 2))
	if indice % 5 == 3 and dens >= 0.5 and r.randf() < 0.8:
		_bando(r, "girandola", 2 + int(round(2.0 * dens * r.randf())), zm)


func _teste(r: RandomNumberGenerator, e: String, z: float) -> void:
	if e == "sulcador":
		_cacada(r, "broquel", "sulcador", z, 4)
	else:
		super(r, e, z)


## Patas do duneiro longe das colunatas, dos obeliscos e dos marcos.
func _caminho_livre(z_a: float, z_b: float) -> bool:
	var j0 := int(floor(-z_b / FaseBase.TAM_TRECHO))
	var j1 := int(floor(-z_a / FaseBase.TAM_TRECHO))
	for j in range(j0, j1 + 1):
		if j % 5 == 2 or j % 9 == 5:
			return false
	var marcos: Array = []
	marcos.append_array(FaseDeserto.D_CABECAS)
	marcos.append_array(FaseDeserto.D_PORTAIS)
	marcos.append_array(FaseDeserto.D_ESCAVACOES)
	marcos.append_array([FaseDeserto.D_MURAL, FaseDeserto.D_LIRA])
	for m: float in marcos:
		if -m > z_a - 60.0 and -m < z_b + 60.0:
			return false
	return true


## O duneiro escorre areia do lombo enquanto anda.
func _ao_criar_colosso(b: FaunaPlaneta.Bicho) -> void:
	var p := emissor("areia", 70)
	var pm := (p.process_material as ParticleProcessMaterial).duplicate() as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(10.0, 1.0, 13.0)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 12.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0, -7.0, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	p.process_material = pm
	p.lifetime = 3.2
	p.visibility_aabb = AABB(Vector3(-40, -60, -40), Vector3(80, 80, 80))
	p.position = Vector3(0, 19.5, 0.5)
	b.no.add_child(p)
	b.extra = p


# =============================================================================
#  Vozes (sintetizadas numa thread; ver FaunaPlaneta._sintetizar)
# =============================================================================
func _receitas() -> Dictionary:
	return {
		# andejo: chamado nasal de trompa; urro grave e áspero
		"andejo_chamado": ["voz", 1.1, 150.0, 205.0, 118.0, 720.0, 1550.0, 0.15, 0.12, 0.02],
		"andejo_urro": ["voz", 1.3, 96.0, 132.0, 70.0, 460.0, 1150.0, 0.6, 0.25, 0.03],
		# broquel: placas do casco batendo + guincho curto
		"broquel_chamado": ["mistura", [["estalo", 0.55, 10, 2600.0], 1.0], [["voz", 0.35, 520.0, 640.0, 470.0, 1250.0, 2700.0, 0.1, 0.15, 0.03], 0.5]],
		"broquel_urro": ["voz", 0.55, 700.0, 830.0, 420.0, 1400.0, 3000.0, 0.3, 0.3, 0.04],
		# sulcador: sibilo de areia; rosnado com chiado
		"sulcador_chamado": ["chiado", 0.8, 2600.0, 5200.0, 3.0, 0.45],
		"sulcador_urro": ["mistura", [["voz", 0.9, 112.0, 150.0, 80.0, 520.0, 1250.0, 0.8, 0.4, 0.02], 1.0], [["chiado", 0.9, 3200.0, 1800.0, 2.5, 0.3], 0.7]],
		# girandola: assobio que sobe e desce; grito trinado
		"girandola_chamado": ["assobio", 0.75, 1400.0, 2200.0, 1700.0, 0.08, 0.0],
		"girandola_urro": ["assobio", 0.6, 2600.0, 3100.0, 1500.0, 0.15, 18.0],
		# duneiro: gemido de pedra, infra-grave; urro com areia moída
		"duneiro_chamado": ["voz", 2.6, 34.0, 45.0, 30.0, 230.0, 540.0, 0.45, 0.2, 0.015],
		"duneiro_urro": ["mistura", [["voz", 2.2, 42.0, 58.0, 36.0, 270.0, 720.0, 0.85, 0.35, 0.02], 1.0], [["chiado", 2.2, 650.0, 300.0, 1.2, 0.5], 0.6]],
		"queda_areia": ["baque", 1.3, 72.0, 32.0, 0.7],
		"passo_colosso": ["baque", 1.0, 46.0, 24.0, 0.5],
	}


# =============================================================================
#  Cenário vivo: redemoinhos, miragem, cardumes de poeira
# =============================================================================
const SH_REDEMOINHO := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;
uniform vec3 cor : source_color = vec3(0.9, 0.68, 0.45);
uniform vec3 cor_sombra : source_color = vec3(0.56, 0.36, 0.22);
uniform vec3 dir_sol = vec3(0.4, 0.6, 0.5);
uniform float alfa = 0.5;
uniform float giro = 2.2;
uniform float semente = 0.0;
varying vec3 p_obj;
varying vec3 n_mundo;
#RUIDO
void vertex() {
	float h = VERTEX.y + 0.5;      // o cilindro vai de -0.5 a 0.5
	p_obj = vec3(VERTEX.x, h, VERTEX.z);
	// a coluna serpenteia: o meio e o topo balançam
	VERTEX.x += sin(h * 3.1 + TIME * 0.8 + semente) * 0.16 * h;
	VERTEX.z += cos(h * 2.5 + TIME * 0.6 + semente) * 0.16 * h;
	n_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float h = p_obj.y;
	float ang = atan(p_obj.z, p_obj.x) + h * 5.0 - TIME * giro;
	vec3 q = vec3(cos(ang) * 1.3, sin(ang) * 1.3, h * 4.0 - TIME * 1.1 + semente);
	float n = fbm3(q * 1.6, 4);
	float fios = smoothstep(0.38, 0.72, n);
	float base = smoothstep(0.0, 0.08, h) * (1.0 - smoothstep(0.45, 1.0, h));
	float dens = (0.35 + 0.65 * (1.0 - h)) * base;
	float lado = 1.0 - pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.6) * 0.5;
	float luz = 0.55 + 0.45 * max(dot(n_mundo, normalize(dir_sol)), 0.0);
	ALBEDO = mix(cor_sombra, cor, luz * (0.75 + 0.25 * n));
	ALPHA = clamp(fios * dens * alfa * lado, 0.0, 1.0);
}
"""

## Ondulação de calor nas baixadas lá na frente (miragem): copia a tela com
## um deslocamento trêmulo e um pouco do céu, só longe (não atrapalha a mira).
const SH_MIRAGEM := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D tela : hint_screen_texture, filter_linear;
uniform vec3 ceu : source_color = vec3(0.96, 0.8, 0.62);
uniform float forca = 1.0;
varying vec3 p_mundo;
#RUIDO
void vertex() {
	p_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float dist = length(VERTEX);
	float longe = smoothstep(120.0, 240.0, dist) * (1.0 - smoothstep(430.0, 520.0, dist));
	float n = fbm3(vec3(p_mundo.xz * 0.02, TIME * 0.04), 3);
	float poca = smoothstep(0.4, 0.6, n);
	float tremor = sin(p_mundo.z * 0.8 + TIME * 6.5 + sin(p_mundo.x * 0.35 + TIME * 1.7) * 2.0);
	vec2 off = vec2(tremor * 0.0018, -0.009 - 0.004 * sin(TIME * 2.7 + p_mundo.x * 0.15)) * longe;
	vec3 c = texture(tela, SCREEN_UV + off).rgb;
	ALBEDO = mix(c, ceu, 0.22);
	ALPHA = clamp(longe * poca * 0.5 * forca, 0.0, 1.0);
}
"""


func _ambiente_criar() -> void:
	_rng.seed = 4711
	var dens := Game.densidade()
	# cores um pouco mais vivas (sem lavar)
	fase.ambiente.adjustment_saturation = maxf(fase.ambiente.adjustment_saturation, 1.16)
	# escudos de espelho do broquel refletem o céu e o sol desta fase
	if com_bichos:
		ModelosFaunaAreiaCristal.ajustar("espelho", "dir_sol", fase.sol.global_transform.basis.z)
		ModelosFaunaAreiaCristal.ajustar("espelho", "ceu_alto", Color(0.62, 0.66, 0.74))
		ModelosFaunaAreiaCristal.ajustar("espelho", "ceu_baixo", Color(0.98, 0.74, 0.5))
	# redemoinhos de poeira
	var sh := Shader.new()
	sh.code = SH_REDEMOINHO.replace("#RUIDO", Shaders.RUIDO)
	_mat_redemoinho = ShaderMaterial.new()
	_mat_redemoinho.shader = sh
	_mat_redemoinho.set_shader_parameter("dir_sol", fase.sol.global_transform.basis.z)
	var tubo := CylinderMesh.new()
	tubo.top_radius = 1.0
	tubo.bottom_radius = 0.16
	tubo.height = 1.0
	tubo.radial_segments = 20
	tubo.rings = 6
	tubo.cap_top = false
	tubo.cap_bottom = false
	for i in 2 + int(round(dens)):
		var raiz := Node3D.new()
		add_child(raiz)
		var mi := MeshInstance3D.new()
		mi.mesh = tubo
		mi.position.y = 0.5
		var m := _mat_redemoinho.duplicate() as ShaderMaterial
		m.set_shader_parameter("semente", float(i) * 7.3)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		raiz.add_child(mi)
		var pe := _base_redemoinho()
		add_child(pe)
		_redemoinhos.append([raiz, mi, pe, 0.0, 0.0, Vector3.ZERO, 30.0])
	# miragem de calor (lá na frente, nas baixadas)
	var sm := Shader.new()
	sm.code = SH_MIRAGEM.replace("#RUIDO", Shaders.RUIDO)
	_mat_miragem = ShaderMaterial.new()
	_mat_miragem.shader = sm
	_miragem = MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(190.0, 320.0)
	_miragem.mesh = pl
	_miragem.material_override = _mat_miragem
	_miragem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_miragem)
	# cardumes de poeira correndo pelas dunas com o vento
	for i in int(3.0 * dens) + 1:
		var c := _cardume()
		add_child(c)
		_cardumes.append([c, 0.0, Vector3.ZERO, _rng.randf() * TAU])


func _base_redemoinho() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 3.0
	pm.emission_ring_inner_radius = 1.0
	pm.emission_ring_height = 0.5
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 35.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 5.0
	pm.gravity = Vector3(0, -1.5, 0)
	pm.tangential_accel_min = 4.0
	pm.tangential_accel_max = 8.0
	pm.scale_min = 1.2
	pm.scale_max = 3.0
	pm.scale_curve = FaunaPlaneta._curva_crescer()
	var g := Gradient.new()
	g.set_color(0, Color(0.88, 0.66, 0.44, 0.0))
	g.set_color(1, Color(0.82, 0.6, 0.4, 0.0))
	g.add_point(0.2, Color(0.88, 0.66, 0.44, 0.45))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.albedo_texture = Efeitos.textura_suave()
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(int(26 * Game.densidade()), 12)
	p.lifetime = 2.2
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-25, -5, -25), Vector3(50, 40, 50))
	return p


func _cardume() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.5, 0.25, 6.0)
	var vento := Vector3(-1.0, 0.04, 0.6).normalized()
	pm.direction = vento
	pm.spread = 5.0
	pm.initial_velocity_min = 7.0
	pm.initial_velocity_max = 12.0
	pm.gravity = Vector3(0, -0.6, 0)
	pm.damping_min = 0.4
	pm.damping_max = 1.0
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.turbulence_enabled = Game.qualidade() >= 2
	pm.turbulence_noise_strength = 0.8
	pm.turbulence_noise_scale = 5.0
	var g := Gradient.new()
	g.set_color(0, Color(0.92, 0.72, 0.5, 0.0))
	g.set_color(1, Color(0.9, 0.68, 0.46, 0.0))
	g.add_point(0.25, Color(0.94, 0.74, 0.52, 0.42))
	g.add_point(0.7, Color(0.9, 0.68, 0.46, 0.28))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.3, 0.7)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.albedo_texture = Efeitos.textura_suave()
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(int(70 * Game.densidade()), 24)
	p.lifetime = 1.9
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-40, -6, -40), Vector3(80, 16, 80))
	p.emitting = false
	return p


func _tempestade() -> float:
	var v: Variant = fase.get("_tempestade")
	return float(v) if v != null else 0.0


func _ambiente_atualizar(delta: float, nave: Vector3) -> void:
	var t := fase.terreno
	if t == null:
		return
	var calma := 1.0 - clampf(_tempestade() * 1.4, 0.0, 1.0)
	# --- redemoinhos: nascem lá na frente, longe do trilho, cruzam o leito
	for rd: Array in _redemoinhos:
		var raiz: Node3D = rd[0]
		var mi: MeshInstance3D = rd[1]
		var pe: GPUParticles3D = rd[2]
		rd[3] = float(rd[3]) + delta
		var vida: float = rd[3]
		var dur: float = rd[4]
		if dur <= 0.0 or vida > dur or raiz.position.z > nave.z + 60.0:
			# renasce à frente
			var z := nave.z - _rng.randf_range(160.0, 520.0)
			var lado := -1.0 if _rng.randf() < 0.5 else 1.0
			var c := t.centro_canion(z)
			var x := c + lado * _rng.randf_range(14.0, 46.0)
			if absf(x) < 26.0:
				x = signf(x if x != 0.0 else lado) * _rng.randf_range(26.0, 40.0)
			raiz.position = Vector3(x, t.altura(x, z), z)
			rd[3] = 0.0
			rd[4] = _rng.randf_range(14.0, 26.0)
			rd[5] = Vector3(-1.0, 0.0, 0.6).normalized() * _rng.randf_range(2.0, 4.5) + Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1))
			rd[6] = _rng.randf_range(26.0, 48.0)
			vida = 0.0
			dur = rd[4]
		var v: Vector3 = rd[5]
		var p := raiz.position + v * delta
		# não entra no corredor da nave
		if absf(p.x) < 24.0:
			p.x = signf(p.x if p.x != 0.0 else 1.0) * 24.0
			rd[5] = Vector3(-v.x, 0.0, v.z)
		p.y = lerpf(raiz.position.y, t.altura(p.x, p.z) - 0.5, 1.0 - exp(-3.0 * delta))
		raiz.position = p
		var k := smoothstep(0.0, 3.0, vida) * (1.0 - smoothstep(dur - 3.0, dur, vida)) * calma
		var alt: float = rd[6]
		raiz.scale = Vector3(alt * 0.2, alt * (0.6 + 0.4 * k), alt * 0.2)
		raiz.rotation.y += delta * 2.5
		(mi.material_override as ShaderMaterial).set_shader_parameter("alfa", 0.55 * k)
		mi.visible = k > 0.01
		pe.global_position = p + Vector3(0, 0.4, 0)
		pe.emitting = k > 0.2
	# --- miragem: acompanha a nave, rente às baixadas do leito
	if _miragem != null:
		var zm := nave.z - 300.0
		_miragem.position = Vector3(t.centro_canion(zm) * 0.5, -2.0, zm)
		_mat_miragem.set_shader_parameter("forca", calma)
		_miragem.visible = calma > 0.02
	# --- cardumes de poeira: correm com o vento rente às dunas
	for cd: Array in _cardumes:
		var p: GPUParticles3D = cd[0]
		cd[1] = float(cd[1]) - delta
		cd[3] = float(cd[3]) + delta
		if float(cd[1]) <= 0.0 or p.global_position.z > nave.z + 40.0:
			var z := nave.z - _rng.randf_range(90.0, 380.0)
			var x := t.centro_canion(z) + _rng.randf_range(-34.0, 34.0)
			p.global_position = Vector3(x, t.altura(x, z) + 0.4, z)
			cd[1] = _rng.randf_range(6.0, 12.0)
			cd[2] = Vector3(-1.0, 0.0, 0.6).normalized() * _rng.randf_range(4.0, 7.0)
		var vel: Vector3 = cd[2]
		var lateral := Vector3(-vel.z, 0.0, vel.x).normalized() * sin(float(cd[3]) * 1.3) * 2.5
		var np := p.global_position + (vel + lateral) * delta
		np.y = t.altura(np.x, np.z) + 0.4
		p.global_position = np
		p.emitting = calma > 0.3 and float(cd[1]) > 0.8

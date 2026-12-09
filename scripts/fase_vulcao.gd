class_name FaseVulcao
extends FaseBase
## =============================================================================
##  ÍGNEA — o Planeta Vulcânico (Ato II, a Guerra Intergaláctica).
##  Voo rasante por um cânion de basalto negro sobre um rio de lava cuja
##  crosta se parte em placas. Colunas de basalto, agulhas de obsidiana,
##  vulcões em erupção no horizonte, chuva de brasas e cinzas, céu rubro com
##  nuvens de fuligem iluminadas por baixo e relâmpagos vulcânicos.
##  No alto, caças da TEG e da Armada Suprema se enfrentam; naves abatidas
##  caem em chamas e os destroços fumegam nas encostas.
##  A Legião perfura o leito de lava com suas perfuratrizes acorrentadas, e os
##  Ígneos (o povo-salamandra) estão presos em jaulas de obsidiana.
##  Chefe: IGNAR, O SENHOR DAS BRASAS, colosso de magma vassalo dos
##  Imperadores Supremos, que se ergue do rio de lava.
## =============================================================================

const NIVEL_LAVA := -2.0
const RELEVO := {
	"t_base": 2.0, "t_amp": 0.9, "t_canyon_ini": 30.0, "t_canyon_fim": 88.0,
	"t_canyon_alt": 82.0, "t_vale": 12.0, "t_meandro": 22.0,
}
## Degraus de basalto nos paredões (o mesmo cálculo no shader e em GDScript).
const PASSO_TERRACO := 6.5

## Lido pelo chefe Ignar (onde fica a superfície do rio).
var nivel_lava := NIVEL_LAVA

var _mat_terreno: ShaderMaterial
var _mat_ceu: ShaderMaterial
var _mat_lava: ShaderMaterial
var _mats: Dictionary = {}
var _luz_lava: DirectionalLight3D
var _batalha: ModelosIgnea.Batalha
var _vulcoes: Array = []
var _calor: MeshInstance3D
var _relampago_cd := 5.0
var _avisou_nucleo := false
## Vida selvagem de Ígnea (null sem o .glb da fauna ou com --sem_fauna).
var fauna: FaunaIgnea = null


func _tipos_para_aquecer() -> Array:
	return ["mariposa_brasa", "salamandra", "golem_magma", "geiser", "bolha_lava", "meteoro", "drone", "robo", "sentinela"]


# -----------------------------------------------------------------------------
#  Terreno: a mesma função do Terreno + degraus de basalto nos paredões
# -----------------------------------------------------------------------------
const SH_TERRENO := """
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
uniform float t_base = 0.0;
uniform float t_amp = 1.0;
uniform float t_canyon_ini = 45.0;
uniform float t_canyon_fim = 110.0;
uniform float t_canyon_alt = 40.0;
uniform float t_vale = 0.0;
uniform float t_meandro = 18.0;
uniform float passo = 6.5;
uniform float nivel_lava = -2.0;
uniform vec3 cor_a : source_color = vec3(0.06, 0.053, 0.05);
uniform vec3 cor_b : source_color = vec3(0.15, 0.13, 0.12);
uniform vec3 cor_cinza : source_color = vec3(0.3, 0.28, 0.27);
uniform vec3 cor_lava : source_color = vec3(1.0, 0.3, 0.05);
#RUIDO
#RELEVO
varying vec3 wpos;
varying vec3 wnorm;
float altura_base(vec2 p) {
	float h = sin(p.x * 0.031 + sin(p.y * 0.011) * 2.0) * 3.5;
	h += sin(p.y * 0.023 + p.x * 0.012) * 3.0;
	h += sin(p.x * 0.071 - p.y * 0.052 + 1.7) * 1.4;
	h += sin(p.x * 0.13 + p.y * 0.11) * 0.6;
	h *= t_amp;
	float ax = abs(p.x + sin(p.y * 0.004) * t_meandro);
	float c = smoothstep(t_canyon_ini, t_canyon_fim, ax);
	h += c * c * t_canyon_alt * (0.8 + 0.2 * sin(p.y * 0.017 + p.x * 0.05));
	h -= t_vale * (1.0 - smoothstep(0.0, 24.0, ax));
	return h + t_base;
}
float altura(vec2 p) {
	float h = altura_base(p);
	float ax = abs(p.x + sin(p.y * 0.004) * t_meandro);
	float k = smoothstep(t_canyon_ini - 8.0, t_canyon_ini + 10.0, ax);
	float t = (h + 40.0) / passo;
	float f = fract(t);
	float d = (floor(t) + smoothstep(0.45, 0.85, f)) * passo - 40.0;
	return mix(h, d, k * 0.9);
}
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = altura(w.xz);
	float e = 0.8;
	float hx = altura(w.xz + vec2(e, 0.0));
	float hz = altura(w.xz + vec2(0.0, e));
	VERTEX.y = h - MODEL_MATRIX[3].y;
	wnorm = normalize(vec3(h - hx, e, h - hz));
	NORMAL = wnorm;
	wpos = vec3(w.x, h, w.z);
}
void fragment() {
	vec3 n = normalize(wnorm);
	float incl = 1.0 - n.y;
	// lascas de rocha fraturada: cada célula tem a sua face (arestas vivas)
	vec3 v = voronoi3(wpos * vec3(0.15, 0.28, 0.15));
	vec3 jit = hash33(vec3(v.z * 91.7, v.z * 13.1, v.z * 47.3)) - 0.5;
	float parede = smoothstep(0.18, 0.55, incl);
	vec3 nf = normalize(n + jit * (0.35 + 0.75 * parede));
	float borda = smoothstep(0.0, 0.05, v.y - v.x);
	float nn = fbm3(wpos * 0.045, 4);
	float n2 = ruido3(wpos * 0.8);
	vec3 c = mix(cor_a, cor_b, smoothstep(0.3, 0.75, nn)) * (0.72 + 0.5 * fract(v.z * 7.13));
	c *= 0.85 + n2 * 0.3;
	float h = wpos.y - nivel_lava;
	float plano = 1.0 - smoothstep(0.08, 0.3, incl);
	float alto = smoothstep(6.0, 22.0, h + (nn - 0.5) * 12.0);
	c = mix(c, cor_cinza * (0.78 + n2 * 0.3), plano * alto * 0.85);
	c *= mix(0.3, 1.0, borda);
	ALBEDO = c;
	ROUGHNESS = 0.86 - borda * 0.08;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(nf, 0.0)).xyz);
	// calor: margens incandescentes, fendas com magma e veios de lava antiga
	float quente = 1.0 - smoothstep(0.0, 4.5, h + (nn - 0.5) * 3.0);
	float fenda = (1.0 - borda) * smoothstep(10.0, 0.5, h);
	float veio = smoothstep(0.6, 0.66, fbm3(wpos * vec3(0.06, 0.015, 0.03), 3)) * plano * smoothstep(14.0, 2.0, h);
	float pul = 0.75 + 0.25 * sin(TIME * 1.3 + wpos.x * 0.15 + wpos.z * 0.07);
	EMISSION = cor_lava * (fenda * 2.0 + quente * 1.4 + veio * 1.1) * pul;
}
"""


func altura_rocha(x: float, z: float) -> float:
	var h := terreno.altura(x, z)
	var ax := absf(x + sin(z * 0.004) * float(RELEVO["t_meandro"]))
	var ini := float(RELEVO["t_canyon_ini"])
	var k := smoothstep(ini - 8.0, ini + 10.0, ax)
	if k <= 0.0:
		return h
	var t := (h + 40.0) / PASSO_TERRACO
	var f := t - floorf(t)
	var d := (floorf(t) + smoothstep(0.45, 0.85, f)) * PASSO_TERRACO - 40.0
	return lerpf(h, d, k * 0.9)


func altura_chao(x: float, z: float) -> float:
	return maxf(altura_rocha(x, z), NIVEL_LAVA)


# -----------------------------------------------------------------------------
#  Ambiente
# -----------------------------------------------------------------------------
func _configurar_ambiente() -> void:
	tema = "vulcao"
	altura_trilho = 18.0
	# céu: noite rubra, cinzas iluminadas por baixo
	_mat_ceu = ModelosIgnea.material("ceu", {
		"cor_zenite": Color(0.028, 0.012, 0.012), "cor_horizonte": Color(0.42, 0.1, 0.03),
		"cor_nuvem": Color(0.06, 0.035, 0.03), "cor_luz_baixo": Color(1.0, 0.3, 0.07),
		"cor_chao": Color(0.1, 0.025, 0.01), "cobertura": 0.62, "deriva": 3.7,
	})
	var ceu := Sky.new()
	ceu.sky_material = _mat_ceu
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ambiente.ambient_light_energy = 0.75
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.2, 0.055, 0.025)
	ambiente.fog_density = 0.0026
	ambiente.fog_aerial_perspective = 0.25
	ambiente.fog_sky_affect = 0.3
	ambiente.fog_height = NIVEL_LAVA + 6.0
	ambiente.fog_height_density = 0.03
	ambiente.volumetric_fog_density = 0.0065
	ambiente.volumetric_fog_albedo = Color(0.7, 0.45, 0.38)
	ambiente.volumetric_fog_emission = Color(0.025, 0.006, 0.002)
	ambiente.volumetric_fog_anisotropy = 0.45
	ambiente.volumetric_fog_length = 150.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.glow_intensity = 1.0
	ambiente.glow_bloom = 0.1
	ambiente.glow_hdr_threshold = 0.9
	ambiente.adjustment_enabled = true
	ambiente.adjustment_contrast = 1.14
	ambiente.adjustment_saturation = 1.08
	# luz: o pouco do sol que atravessa as cinzas, e o rio de lava por baixo
	sol.light_color = Color(1.0, 0.6, 0.42)
	sol.light_energy = 0.8
	sol.rotation_degrees = Vector3(-42, 150, 0)
	sol.light_volumetric_fog_energy = 0.5
	_luz_lava = DirectionalLight3D.new()
	_luz_lava.light_color = Color(1.0, 0.36, 0.1)
	_luz_lava.light_energy = 1.25
	_luz_lava.rotation_degrees = Vector3(62, 10, 0)
	_luz_lava.shadow_enabled = false
	_luz_lava.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_luz_lava.light_volumetric_fog_energy = 0.75
	_luz_lava.light_specular = 0.4
	add_child(_luz_lava)
	# chão: cânion de basalto com o rio de lava no fundo
	terreno = Terreno.new()
	terreno.configurar(RELEVO, {"cor_baixa": Color(0.1, 0.08, 0.07), "cor_media": Color(0.1, 0.08, 0.07),
		"cor_alta": Color(0.2, 0.18, 0.17), "cor_rocha": Color(0.08, 0.07, 0.065)})
	var sh := Shader.new()
	sh.code = SH_TERRENO.replace("#RUIDO", Shaders.RUIDO).replace("#RELEVO", ModelosIgnea._RELEVO)
	_mat_terreno = ShaderMaterial.new()
	_mat_terreno.shader = sh
	for k in RELEVO:
		_mat_terreno.set_shader_parameter(k, RELEVO[k])
	_mat_terreno.set_shader_parameter("passo", PASSO_TERRACO)
	_mat_terreno.set_shader_parameter("nivel_lava", NIVEL_LAVA)
	terreno.material = _mat_terreno
	terreno.material_override = _mat_terreno
	add_child(terreno)
	# rio de lava
	var lava := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(240, 1100)
	pm.subdivide_width = 48
	pm.subdivide_depth = 200
	lava.mesh = pm
	_mat_lava = ModelosIgnea.material("lava", {})
	lava.material_override = _mat_lava
	lava.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lava.position = Vector3(0, NIVEL_LAVA, 0)
	add_child(lava)
	seguir_trilho(lava, -420.0)
	# brasas subindo e cinzas caindo
	var brasas := Efeitos.ambiente_particulas(Color(1.0, 0.45, 0.12, 1.0), int(260 * Game.densidade()), Vector3(42, 16, 80), 0.17, Vector3(0.4, 1.4, 0))
	brasas.position = Vector3(0, -6, -60)
	trilho.add_child(brasas)
	var cinzas := Efeitos.ambiente_particulas(Color(0.3, 0.28, 0.27, 0.75), int(340 * Game.densidade()), Vector3(45, 20, 80), 0.24, Vector3(0.8, -1.3, 0), false)
	cinzas.position = Vector3(0, 4, -60)
	trilho.add_child(cinzas)
	# materiais do cenário
	_mats = ModelosIgnea.mats_padrao().duplicate()
	_mats["crosta"] = ModelosIgnea.mat_cache("crosta_cenario", "crosta", {"calor": 1.2, "cinza": 0.55, "escala": 0.5})
	_mats["basalto"] = ModelosIgnea.mat_cache("basalto_cenario", "basalto", {"nivel_lava": NIVEL_LAVA, "escala": 0.6})
	_mats["obsidiana"] = ModelosIgnea.mat_cache("obsidiana_cenario", "obsidiana", {"escala": 0.4, "borda": 0.8})
	_criar_vulcoes()
	_criar_calor()
	# a guerra no céu
	_batalha = ModelosIgnea.Batalha.new()
	_batalha.fase = self
	_batalha.centro = Vector3(0, 120, -470)
	_batalha.faixa = Vector3(460, 50, 210)
	_batalha.chao = NIVEL_LAVA
	add_child(_batalha)
	# fauna alienígena e vida do cenário (só com o .glb esculpido)
	if FaunaIgnea.disponivel() and not Game.args.has("sem_fauna"):
		fauna = FaunaIgnea.new()
		fauna.name = "Fauna"
		fauna.fase = self
		add_child(fauna)


## Ondulação de calor sobre o rio (cópia da tela com deslocamento).
func _criar_calor() -> void:
	_calor = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_calor.mesh = q
	var m := ModelosIgnea.material("calor", {})
	m.render_priority = -100
	_calor.material_override = m
	_calor.extra_cull_margin = 16384.0
	_calor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_calor.position = Vector3(0, 0, -1)
	_calor.visible = Game.qualidade() >= 2  # cópia da tela: só na qualidade Alta
	camera.add_child(_calor)


## Vulcões no horizonte, cuspindo bombas de lava e colunas de cinza.
func _criar_vulcoes() -> void:
	var m := ModelosIgnea.malha("vulcao_0__rocha")
	if m == null:
		return
	var mat := ModelosIgnea.material("vulcao", {})
	for v in [[-560.0, -1750.0, 1.0], [720.0, -2150.0, 1.3], [-150.0, -2550.0, 1.55], [400.0, -1550.0, 0.7]]:
		var no := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var esc := float(v[2])
		mi.scale = Vector3(560.0, 880.0, 560.0) * esc
		mi.rotation.y = float(v[0]) * 0.01
		no.add_child(mi)
		add_child(no)
		var topo := Vector3(0, 0.49 * 880.0 * esc, 0)
		# coluna de cinzas (sem neblina: fica a quilômetros)
		var pluma := _particulas_distantes(Color(0.09, 0.065, 0.055, 0.85), 26, 14.0, Vector3(0, 9.0, 0) * esc, Vector3(4.0, 1.0, 0), 90.0 * esc, 190.0 * esc, false)
		pluma.position = topo
		no.add_child(pluma)
		var brilho := _particulas_distantes(Color(1.0, 0.4, 0.08, 1.0), 14, 3.0, Vector3(0, 14.0, 0) * esc, Vector3(0, 0, 0), 50.0 * esc, 90.0 * esc, true)
		brilho.position = topo
		no.add_child(brilho)
		var bombas := _particulas_distantes(Color(1.0, 0.55, 0.15, 1.0), 40, 5.0, Vector3(0, 110.0, 0) * esc, Vector3(0, -42.0, 0) * esc, 6.0 * esc, 14.0 * esc, true)
		bombas.position = topo
		(bombas.process_material as ParticleProcessMaterial).spread = 28.0
		bombas.one_shot = true
		bombas.explosiveness = 0.75
		bombas.emitting = false
		no.add_child(bombas)
		_vulcoes.append({"no": no, "x": float(v[0]), "z": float(v[1]), "topo": topo, "bombas": bombas, "cd": randf_range(2.0, 7.0), "esc": esc})
	_posicionar_vulcoes()


func _particulas_distantes(cor: Color, qtd: int, vida: float, vel: Vector3, grav: Vector3, t0: float, t1: float, aditivo: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = t0 * 0.3
	pm.direction = vel.normalized() if vel != Vector3.ZERO else Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = vel.length() * 0.6
	pm.initial_velocity_max = vel.length()
	pm.gravity = grav
	pm.scale_min = t0
	pm.scale_max = t1
	var g := Gradient.new()
	g.set_color(0, Color(cor.r, cor.g, cor.b, 0.0))
	g.set_color(1, Color(cor.r * 0.6, cor.g * 0.6, cor.b * 0.6, 0.0))
	g.add_point(0.1, cor)
	g.add_point(0.7, Color(cor.r * 0.8, cor.g * 0.8, cor.b * 0.8, cor.a * 0.7))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var cv := Curve.new()
	cv.add_point(Vector2(0, 0.35))
	cv.add_point(Vector2(1, 1.0))
	var ct := CurveTexture.new()
	ct.curve = cv
	pm.scale_curve = ct
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if aditivo:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(3.0, 2.2, 1.6, 1.0)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = Efeitos.textura_suave()
	m.disable_fog = true
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(int(qtd * Game.densidade()), 6)
	p.lifetime = vida
	p.preprocess = vida
	p.local_coords = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-800, -400, -800), Vector3(1600, 1600, 1600))
	return p


func _posicionar_vulcoes() -> void:
	for v in _vulcoes:
		# aproximam-se devagar (paralaxe): parecem estar a quilômetros
		var z := trilho.position.z + float(v["z"]) + distancia * 0.08
		(v["no"] as Node3D).position = Vector3(float(v["x"]), -24.0, z)


func _physics_process(delta: float) -> void:
	super(delta)
	_posicionar_vulcoes()
	# erupções
	for v in _vulcoes:
		v["cd"] = float(v["cd"]) - delta
		if float(v["cd"]) <= 0.0:
			v["cd"] = randf_range(5.0, 12.0)
			_erupcao(v)
	# relâmpagos dentro das nuvens de cinza
	_relampago_cd -= delta
	if _relampago_cd <= 0.0:
		_relampago_cd = randf_range(3.5, 8.0)
		_relampago()
	if _calor:
		_calor.visible = Game.qualidade() >= 2
	# chefe: a batalha no céu recua e o ala avisa quando o núcleo fica exposto
	if estado == "chefe" and is_instance_valid(chefe):
		_batalha.intensidade = 0.6
		if chefe.furioso and not _avisou_nucleo:
			_avisou_nucleo = true
			_radio("{ALA} — ALA DA TEG", "A grade de obsidiana caiu! O coração de magma está exposto, {NOME}! Agora!", 6.0)


func _erupcao(v: Dictionary) -> void:
	var no := v["no"] as Node3D
	var topo: Vector3 = no.global_position + (v["topo"] as Vector3)
	var esc := float(v["esc"])
	(v["bombas"] as GPUParticles3D).restart()
	ModelosIgnea.clarao(self, topo + Vector3(0, 40.0 * esc, 0), 260.0 * esc, Color(1.0, 0.45, 0.12), 1.6, 3.0)
	# relâmpago vulcânico dentro da pluma
	if randf() < 0.5:
		_raio(topo + Vector3(randf_range(-60, 60), 120.0 * esc, 0), topo + Vector3(randf_range(-40, 40), 10.0, 0))
	Game.sfx.tocar("braam", -24.0, 0.2)


func _relampago() -> void:
	var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.12, 0.45), -1.0).normalized()
	var origem := camera.global_position
	var p := origem + dir * 900.0
	_mat_ceu.set_shader_parameter("dir_relampago", dir)
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void: _mat_ceu.set_shader_parameter("relampago", k), 1.4, 0.0, 0.45)
	ModelosIgnea.clarao(self, p, 320.0, Color(0.75, 0.75, 1.0), 0.35, 2.0)
	if randf() < 0.6:
		_raio(p + Vector3(0, 60, 0), p + Vector3(randf_range(-80, 80), -200, randf_range(-40, 40)))
	Game.sfx.tocar("explosao", -26.0, 0.3)


## Raio em zigue-zague (feixes curtos encadeados).
func _raio(a: Vector3, b: Vector3) -> void:
	var anterior := a
	var n := 6
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t)
		if i < n:
			p += Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)) * a.distance_to(b) * 0.08
		ModelosIgnea.feixe(self, anterior, p, Color(0.75, 0.8, 1.0), 5.0, 0.3, 6.0)
		anterior = p


func _radio(titulo: String, texto: String, dur: float = 8.0) -> void:
	if not is_inside_tree():
		return
	Game.sfx.tocar("alerta", -14.0, 0.0)
	hud.transmissao(Game.txt(titulo), Game.txt(texto), dur)


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(60.0, "Siga o rio de lava pelo Cânion de Basalto", Color(1.0, 0.6, 0.25))
	_onda(150.0, "mariposa_brasa", "v", 5)
	_onda(290.0, "mariposa_brasa", "linha", 6, {"y": 3.0})
	_aneis_ev(380.0, 5)
	_onda(470.0, "geiser", "torres", 4)
	_texto(530.0, "Jaulas de obsidiana! Atire para libertar os Ígneos", UI.COR_SUCESSO)
	_capsula_ev(555.0, -5.0, 3.0)
	_onda(600.0, "salamandra", "kamikaze", 3)
	_texto(700.0, "A Legião perfura o leito de lava", UI.COR_PERIGO)
	_onda(730.0, "robo", "andadores", 3)
	_item_ev(800.0, "laser", 0.0, 2.0)
	_onda(860.0, "drone", "v", 6)
	_capsula_ev(930.0, 6.0, 0.0)
	_ev(960.0, _radio.bind("{ALA} — ALA DA TEG", "Tenente {NOME}, {ALA} na escuta! Lá em cima a Armada caça tudo o que voa. Fique colad{o|a} no rio de lava que eu cubro a sua retaguarda.", 9.0))
	_onda(1000.0, "bolha_lava", "minas", 10)
	_onda(1100.0, "golem_magma", "andadores", 2)
	_onda(1200.0, "mariposa_brasa", "circulo", 8)
	_capsula_ev(1290.0, -7.0, 2.0)
	_onda(1340.0, "sentinela", "escolta", 3)
	_aneis_ev(1420.0, 6)
	_onda(1500.0, "salamandra", "kamikaze", 4)
	_ev(1580.0, _nave_abatida)
	_ev(1590.0, _radio.bind("{ALA} — ALA DA TEG", "Caça da Armada abatido! Ele vai cair bem na nossa frente, {NOME}. Desvie!", 6.0))
	_onda(1680.0, "geiser", "torres", 6)
	_item_ev(1740.0, "escudo", 0.0, 0.0)
	_capsula_ev(1780.0, 3.0, 4.0)
	_ev(1850.0, _bombas.bind(6))
	_onda(1950.0, "mariposa_brasa", "cruzar", 6, {"lado": 1.0})
	_onda(2030.0, "golem_magma", "andadores", 3)
	_onda(2120.0, "bolha_lava", "minas", 12)
	_capsula_ev(2200.0, -4.0, -2.0)
	_capsula_ev(2230.0, 7.0, 3.0)
	_onda(2260.0, "drone", "circulo", 8)
	_item_ev(2420.0, "bomba", 0.0, 2.0)
	_ev(2440.0, _radio.bind("ALMIRANTE VEGA — COMANDO DA TEG", "Esquadra Fênix, aqui é Vega. Segurem a Armada no alto. {NOME}, a sua guerra é lá embaixo: cada jaula aberta é um povo a mais do nosso lado.", 9.0))
	_texto(2500.0, "Estaleiro de perfuração da Legião à frente", UI.COR_DESTAQUE)
	_onda(2540.0, "robo", "andadores", 4)
	_onda(2600.0, "sentinela", "escolta", 4)
	_onda(2700.0, "salamandra", "kamikaze", 5)
	_capsula_ev(2760.0, 0.0, 5.0)
	_onda(2800.0, "mariposa_brasa", "v", 9)
	_aneis_ev(2880.0, 7)
	_ev(2960.0, _bombas.bind(8))
	_onda(3020.0, "golem_magma", "andadores", 4)
	_onda(3100.0, "geiser", "torres", 6)
	_item_ev(3160.0, "laser", 0.0, 0.0)
	_ev(3200.0, _radio.bind("{ALA} — ALA DA TEG", "Estão usando os Ígneos como escravos nas perfuratrizes. Quebre as jaulas, {NOME}: eles sabem lutar!", 7.0))
	_onda(3240.0, "drone", "cruzar", 6, {"lado": -1.0})
	_capsula_ev(3320.0, -6.0, 0.0)
	_onda(3420.0, "salamandra", "kamikaze", 4)
	_onda(3540.0, "bolha_lava", "minas", 14)
	_ev(3600.0, _nave_abatida)
	_onda(3680.0, "sentinela", "escolta", 5, {"duracao": 12.0})
	_onda(3780.0, "golem_magma", "andadores", 4)
	_ev(3820.0, _radio.bind("{ALA} — ALA DA TEG", "{NOME}, os sensores enlouqueceram... tem algo GIGANTE se mexendo debaixo da lava!", 7.0))
	_onda(3880.0, "mariposa_brasa", "linha", 8)
	_capsula_ev(3960.0, 5.0, -2.0)
	_capsula_ev(3990.0, -5.0, 3.0)
	_onda(4060.0, "salamandra", "kamikaze", 5)
	_ev(4160.0, _bombas.bind(8))
	_onda(4250.0, "drone", "v", 9, {"y": 3.0})
	_texto(4380.0, "O rio de lava está fervendo...", UI.COR_PERIGO)
	_item_ev(4450.0, "escudo", 0.0, 0.0)
	_item_ev(4480.0, "bomba", 3.0, 2.0)
	_ev(4560.0, tremer.bind(0.8))
	_ev(4640.0, tremer.bind(1.2))


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "ignar"
	# o colosso rompe o rio de lava
	var p := Vector3(0, NIVEL_LAVA, trilho.position.z - 95.0)
	Efeitos.explosao(self, p, 8.0, tema)
	Efeitos.onda_choque(self, p, 40.0, Color(1.0, 0.45, 0.1))
	tremer(1.5)
	Game.sfx.tocar("braam", 0.0, 0.0)
	return c


func _ao_derrotar_chefe() -> void:
	get_tree().create_timer(1.2).timeout.connect(_radio.bind("{ALA} — ALA DA TEG", "Ele virou pedra fria! Os Ígneos estão saindo das jaulas, {NOME}... e a Armada está recuando! Primeira vitória da guerra!", 6.0))
	super()


# -----------------------------------------------------------------------------
#  Eventos especiais
# -----------------------------------------------------------------------------
## Erupção: bombas de lava cruzam o cânion em arco.
func _bombas(n: int) -> void:
	if estado != "jogando":
		return
	hud.aviso("ERUPÇÃO! BOMBAS DE LAVA!", UI.COR_PERIGO, 2.0)
	Game.sfx.tocar("braam", -6.0, 0.0)
	tremer(0.5)
	if not _vulcoes.is_empty():
		_erupcao(_vulcoes[0])
	for i in n:
		get_tree().create_timer(0.3 + i * 0.38, false).timeout.connect(_bomba.bind(i))


func _bomba(i: int) -> void:
	if not is_inside_tree() or estado != "jogando":
		return
	var lado := -1.0 if rng.randf() < 0.5 else 1.0
	var inicio := Vector3(lado * rng.randf_range(60.0, 110.0), altura_trilho + rng.randf_range(60.0, 95.0), trilho.position.z - rng.randf_range(240.0, 320.0))
	var t_voo := rng.randf_range(2.0, 2.6)
	var alvo := Vector3(rng.randf_range(-limite_x, limite_x), altura_trilho + rng.randf_range(limite_y_min, limite_y_max), trilho.position.z - velocidade_atual * t_voo - rng.randf_range(10.0, 40.0))
	if i % 3 == 0:
		alvo.x = jogador.position.x
	var vis := Node3D.new()
	var nm := "pedra_%d" % [0, 2][i % 2]
	ModelosIgnea.por(vis, ModelosIgnea.malhas(), nm, {"crosta": ModelosIgnea.mat_cache("crosta_met", "crosta", {"calor": 2.2, "cinza": 0.0})}, false)
	ModelosIgnea.rastro_fogo(vis, 1.0, 20)
	var s := rng.randf_range(1.6, 2.4)
	vis.scale = Vector3.ONE * s
	var o := criar_obstaculo(inicio, vis, [Obstaculo.esfera(1.05 * s)], null, 4.0, 22.0)
	o.rotacao = Vector3(rng.randf_range(-3, 3), rng.randf_range(-3, 3), 0)
	o.pontos = 60
	var topo := (inicio + alvo) * 0.5 + Vector3(0, 38.0, 0)
	var fim := alvo + (alvo - topo).normalized() * 30.0
	fim.y = NIVEL_LAVA
	var tw := o.create_tween()
	tw.tween_method(func(k: float) -> void:
		o.global_position = inicio.lerp(topo, k).lerp(topo.lerp(alvo, k), k), 0.0, 1.0, t_voo)
	tw.tween_property(o, "global_position", fim, 0.6)
	tw.tween_callback(func() -> void:
		if is_instance_valid(o) and o.is_inside_tree():
			Efeitos.explosao(self, o.global_position, 3.0, tema)
			o.queue_free())


## Caça da Armada abatido cai em chamas atravessando o caminho.
func _nave_abatida() -> void:
	if estado != "jogando":
		return
	var vis := ModelosIgnea.nave_guerra("armada_caca", 15.0)
	if vis == null:
		return
	var lado := -1.0 if rng.randf() < 0.5 else 1.0
	var inicio := Vector3(lado * 90.0, altura_trilho + 70.0, trilho.position.z - 300.0)
	var t_voo := 3.2
	var alvo := Vector3(-lado * 4.0, altura_trilho + rng.randf_range(-2.0, 3.0), trilho.position.z - velocidade_atual * t_voo - 30.0)
	var fim := alvo + (alvo - inicio).normalized() * 50.0
	fim.y = NIVEL_LAVA
	var o := criar_obstaculo(inicio, vis, [Obstaculo.esfera(5.5)], null, 6.0, 30.0)
	o.pontos = 400
	ModelosIgnea.rastro_fogo(vis, 4.0, 46).lifetime = 2.0
	vis.basis = Basis.looking_at((alvo - inicio).normalized(), Vector3.UP)
	o.rotacao = Vector3(0, 0, lado * 2.2)
	var tw := o.create_tween()
	tw.tween_property(o, "global_position", alvo, t_voo).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(o, "global_position", fim, 0.8)
	tw.tween_callback(func() -> void:
		if is_instance_valid(o) and o.is_inside_tree():
			Efeitos.explosao(self, o.global_position, 6.0, tema)
			ModelosIgnea.coluna_fumaca(self, Vector3(o.global_position.x, NIVEL_LAVA, o.global_position.z), 8.0, 60.0, 8.0)
			Game.sfx.tocar("explosao_grande", -6.0, 0.0)
			o.queue_free())
	Game.sfx.tocar("sopro", -4.0, 0.0)


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
## Espalha um modelo do ignea.glb (todas as malhas da peça) em MultiMesh.
func _espalhar(raiz: Node3D, peca: String, transforms: Array, sombra: bool, alcance: float = 0.0) -> void:
	if transforms.is_empty():
		return
	var hi := ModelosIgnea.malhas()
	var prefixo := peca + "__"
	for nome in hi:
		var s := String(nome)
		if not s.begins_with(prefixo):
			continue
		var campo := s.substr(prefixo.length()).get_slice("__", 0)
		var mi := multimesh(raiz, hi[nome], _mats.get(campo, _mats["crosta"]), transforms, [], sombra)
		if alcance > 0.0:
			mi.visibility_range_end = alcance
			mi.visibility_range_end_margin = 30.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	if fauna != null:
		fauna.gerar_trecho(raiz, indice, z0, z1)
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var d := -z0
	# --- órgãos de basalto (colunas hexagonais) nas margens e paredões
	var colunas := [[], [], []]
	for i in int(9 * dens) + 3:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(19.0, 95.0)
		var z := r.randf_range(z1, z0)
		var y := altura_rocha(x, z)
		if y < NIVEL_LAVA + 0.5:
			y = NIVEL_LAVA - 1.5
		var s := r.randf_range(1.6, 3.4) * (1.0 + absf(x) / 120.0)
		var sy := s * r.randf_range(0.9, 2.3)
		var b := Basis(Vector3.UP, r.randf() * TAU).rotated(Vector3.FORWARD, r.randf_range(-0.06, 0.06)) * Basis.from_scale(Vector3(s, sy, s))
		var vc := r.randi() % 3
		if fauna != null and fauna.sem_obstaculo(x, z):
			continue     # clareira da manada / caminho do colosso
		(colunas[vc] as Array).append(Transform3D(b, Vector3(x, y - 0.8, z)))
	for v in 3:
		_espalhar(raiz, "colunas_%d" % v, colunas[v], true)
	# --- agulhas de obsidiana inclinadas sobre o rio
	var agulhas := [[], []]
	for i in int(6 * dens) + 1:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(17.0, 70.0)
		var z := r.randf_range(z1, z0)
		var y := maxf(altura_rocha(x, z), NIVEL_LAVA - 1.0)
		var s := r.randf_range(1.2, 3.2)
		var b := Basis(Vector3.UP, r.randf() * TAU)
		b = b.rotated(Vector3.FORWARD, lado * r.randf_range(0.1, 0.55)) * Basis.from_scale(Vector3(s, s * r.randf_range(1.0, 1.8), s))
		var va := r.randi() % 2
		if fauna != null and fauna.sem_obstaculo(x, z):
			continue
		(agulhas[va] as Array).append(Transform3D(b, Vector3(x, y - 0.5, z)))
	for v in 2:
		_espalhar(raiz, "agulha_%d" % v, agulhas[v], true)
	# --- blocos de rocha e escória nas margens
	var pedras := [[], [], []]
	for i in int(12 * dens) + 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(14.0, 55.0)
		var z := r.randf_range(z1, z0)
		var y := altura_rocha(x, z)
		var s := r.randf_range(1.2, 4.5)
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)) * Basis.from_scale(Vector3(s, s * r.randf_range(0.6, 1.0), s))
		(pedras[r.randi() % 3] as Array).append(Transform3D(b, Vector3(x, maxf(y, NIVEL_LAVA) - s * 0.2, z)))
	for v in 3:
		_espalhar(raiz, "pedra_%d" % v, pedras[v], false, 360.0)
	# --- fontes de lava borbulhando no rio
	if r.randf() < 0.3:
		_fonte_lava(raiz, Vector3(r.randf_range(-40.0, 40.0), NIVEL_LAVA, r.randf_range(z1, z0)))
	# --- fumarolas nos paredões
	if r.randf() < 0.3 * dens:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(45.0, 90.0)
		var z := r.randf_range(z1, z0)
		ModelosIgnea.coluna_fumaca(raiz, Vector3(x, altura_rocha(x, z), z), 7.0, 50.0, -1.0, false)
	# --- naves abatidas da guerra caídas nas encostas
	if d > 250.0 and r.randf() < 0.16:
		_destrocos(raiz, r, (z0 + z1) * 0.5)
	# --- perfuratrizes da Legião nas margens (fundo)
	if indice % 5 == 3:
		var lado := -1.0 if indice % 10 == 3 else 1.0
		_perfuratriz(raiz, r, lado * r.randf_range(32.0, 46.0), (z0 + z1) * 0.5, false)
	# --- obstáculos no caminho
	if not trecho_livre_para_obstaculos(z0):
		return
	var sorteio := r.randf()
	var zc := (z0 + z1) * 0.5
	if sorteio < 0.16:
		_pilar(raiz, r, r.randf_range(-11.0, 11.0), zc)
	elif sorteio < 0.26:
		_ponte_obsidiana(raiz, r, zc)
	elif sorteio < 0.34 and d > 600.0:
		_perfuratriz(raiz, r, r.randf_range(-9.0, 9.0), zc, true)
	elif sorteio < 0.42:
		_pilar(raiz, r, -9.5, z0 - 8.0)
		_pilar(raiz, r, 9.5, z0 - 34.0)


## A bomba também assusta (e fere) os bichos por perto.
func explodir_bomba(pos: Vector3) -> void:
	super(pos)
	if fauna != null:
		fauna.explosao(pos)


## Pilar de colunas de basalto erguendo-se da lava até acima da área de voo.
func _pilar(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var v := r.randi() % 3
	var alturas := [6.77, 7.68, 5.37]
	var topo := altura_trilho + limite_y_max + r.randf_range(4.0, 16.0)
	var alt := topo - (NIVEL_LAVA - 2.0)
	var s := r.randf_range(1.3, 1.7)
	var vis := Node3D.new()
	var piv := Modelos.pivo(vis)
	piv.scale = Vector3(s, alt / float(alturas[v]), s)
	piv.rotation.y = r.randf() * TAU
	ModelosIgnea.por(piv, ModelosIgnea.malhas(), "colunas_%d" % v, _mats)
	criar_obstaculo(Vector3(x, NIVEL_LAVA - 2.0, z), vis, [Obstaculo.cilindro(2.7 * s, alt, Vector3(0, alt * 0.5, 0))], raiz)


## Lasca gigante de obsidiana caída de paredão a paredão: passe por cima ou
## por baixo.
func _ponte_obsidiana(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var y := altura_trilho + (r.randf_range(-5.5, -2.5) if r.randf() < 0.5 else r.randf_range(2.5, 6.0))
	var comp := 96.0
	var s := r.randf_range(1.0, 1.25)
	var ang := r.randf_range(-0.2, 0.2)
	var vis := Node3D.new()
	var piv := Modelos.pivo(vis)
	piv.basis = Basis(Vector3.UP, ang) * Basis(Vector3.FORWARD, PI * 0.5) * Basis.from_scale(Vector3(s, comp / 6.5, s))
	piv.position = Vector3(cos(ang) * comp * 0.5, 0, -sin(ang) * comp * 0.5)
	ModelosIgnea.por(piv, ModelosIgnea.malhas(), "agulha_%d" % (r.randi() % 2), _mats)
	var b := Basis(Vector3.UP, ang)
	criar_obstaculo(Vector3(0, y, z), vis, [Obstaculo.caixa(Vector3(comp, 3.6 * s, 2.6 * s), Vector3.ZERO, b)], raiz)


## Perfuratriz da Legião cravada na lava (acorrentada aos paredões).
func _perfuratriz(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float, no_caminho: bool) -> void:
	var vis := Node3D.new()
	var piv := Modelos.pivo(vis)
	var s := r.randf_range(0.9, 1.15)
	piv.scale = Vector3.ONE * s
	piv.rotation.y = r.randf() * TAU if not no_caminho else r.randf_range(-0.4, 0.4)
	ModelosIgnea.por(piv, ModelosIgnea.malhas(), "perfuratriz_0", _mats, not no_caminho)
	# faíscas da broca e vapor
	var faiscas := Efeitos.ambiente_particulas(Color(1.0, 0.6, 0.2, 1.0), 30, Vector3(2.0, 0.5, 2.0), 0.3, Vector3(0, 5.0, 0))
	faiscas.lifetime = 1.4
	faiscas.preprocess = 1.4
	faiscas.position = Vector3(0, 0.5, 0)
	faiscas.visibility_aabb = AABB(Vector3(-10, -4, -10), Vector3(20, 20, 20))
	vis.add_child(faiscas)
	var vapor := Efeitos.ambiente_particulas(Color(0.25, 0.2, 0.18, 0.5), 20, Vector3(3.0, 0.5, 3.0), 6.0, Vector3(0.5, 3.0, 0), false)
	vapor.lifetime = 4.0
	vapor.preprocess = 4.0
	vapor.visibility_aabb = AABB(Vector3(-20, -4, -20), Vector3(40, 50, 40))
	vis.add_child(vapor)
	# luz piscando no alto
	var luz := Modelos.parte(vis, Modelos.quad(), ModelosIgnea.material("clarao", {"cor": Color(1.0, 0.15, 0.05), "energia": 4.0}), Vector3(0, 29.5 * s, 0), Vector3.ZERO, Vector3.ONE * 3.0)
	luz.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tw := luz.create_tween().set_loops()
	tw.tween_callback(luz.set_visible.bind(false)).set_delay(0.5)
	tw.tween_callback(luz.set_visible.bind(true)).set_delay(0.5)
	# correntes até as encostas
	for lado in [-1.0, 1.0]:
		var a := Vector3(lado * 3.0, 24.0 * s, 0)
		var b := Vector3(lado * 34.0, 30.0, r.randf_range(-10.0, 10.0))
		_corrente(vis, a, b, 2.2, 5.0)
	if no_caminho:
		var o := criar_obstaculo(Vector3(x, NIVEL_LAVA, z), vis, [Obstaculo.caixa(Vector3(9.0, 30.0, 9.0) * s, Vector3(0, 14.0 * s, 0))], raiz, 18.0, 25.0)
		o.pontos = 600
	else:
		vis.position = Vector3(x, NIVEL_LAVA, z)
		raiz.add_child(vis)


## Corrente pesada pendendo entre dois pontos (elos esculpidos em MultiMesh).
func _corrente(pai: Node3D, a: Vector3, b: Vector3, esc: float, flecha: float) -> void:
	var elo := ModelosIgnea.malha("prisao_elo__metal")
	if elo == null:
		return
	var passo := 0.24 * esc
	var n := int(a.distance_to(b) / passo)
	var tr: Array = []
	var anterior := a
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t) + Vector3(0, -sin(t * PI) * flecha, 0)
		var dir := (p - anterior)
		if dir.length() < 0.001:
			continue
		var bs := Modelos.basis_y(dir.normalized()).rotated(dir.normalized(), PI * 0.5 * float(i % 2)) * Basis.from_scale(Vector3.ONE * esc)
		tr.append(Transform3D(bs, (p + anterior) * 0.5))
		anterior = p
	multimesh(pai, elo, _mats["metal"], tr, [], false)


## Fonte de lava borbulhando (respingos em arco).
func _fonte_lava(raiz: Node3D, pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.5
	pm.direction = Vector3.UP
	pm.spread = 30.0
	pm.initial_velocity_min = 7.0
	pm.initial_velocity_max = 15.0
	pm.gravity = Vector3(0, -20.0, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	g.set_color(1, Color(0.5, 0.06, 0.01, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = Efeitos.textura_suave()
	m.albedo_color = Color(3.0, 2.0, 1.5, 1.0)
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(int(26 * Game.densidade()), 8)
	p.lifetime = 1.5
	p.preprocess = 1.5
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 14, 20))
	p.position = pos
	raiz.add_child(p)


## Destroços de uma nave abatida, fumegando na encosta.
func _destrocos(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var x := lado * r.randf_range(24.0, 62.0)
	var y := maxf(altura_rocha(x, z), NIVEL_LAVA)
	var vis := Node3D.new()
	raiz.add_child(vis)
	vis.position = Vector3(x, y - 1.2, z)
	vis.rotation = Vector3(r.randf_range(-0.5, 0.5), r.randf() * TAU, r.randf_range(-0.6, 0.6))
	var s := r.randf_range(3.2, 5.0)
	vis.scale = Vector3.ONE * s
	var hi := ModelosIgnea.malhas()
	ModelosIgnea.por(vis, hi, "casco_frag_%d" % (r.randi() % 2), _mats)
	# a treliça arrancada caída ao lado
	var tr := Modelos.pivo(vis, Vector3(r.randf_range(2.0, 3.0) * -lado, -0.2, r.randf_range(-2.0, 2.0)))
	tr.rotation = Vector3(r.randf_range(-0.4, 0.2), r.randf() * TAU, r.randf_range(-0.3, 0.3))
	tr.scale = Vector3.ONE * 0.8
	ModelosIgnea.por(tr, hi, "trelica_%d" % (r.randi() % 2), _mats, false)
	ModelosIgnea.coluna_fumaca(raiz, vis.position + Vector3(0, 2.0, 0), 7.0, 70.0)

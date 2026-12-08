class_name FaseRotaSolar
extends FaseEspaco
## =============================================================================
##  TEMPESTADE SOLAR — rota Glacialis → Arenária, rente à estrela Ártemis em
##  fúria.
##
##  A superfície da estrela ocupa o horizonte (granulação, manchas, coroa e
##  arcos de proeminência). Labaredas sobem da estrela e varrem faixas da rota
##  (perigo com aviso: as bordas da faixa piscam antes do plasma subir), o
##  vento solar empurra a nave, satélites de alerta da TEG/Aliança boiam
##  queimados e, ao fundo, a TEG e a Armada Suprema se enfrentam — naves
##  abatidas caem na estrela soltando fumaça.
##  Chefe: ARRAIA DE PLASMA (criatura domada pela Armada, arreio e implantes).
## =============================================================================

## Ártemis no céu: direção do centro (a partir da câmera) e raio angular.
## A estrela é desenhada no shader do céu (borda perfeita, sem malha); os arcos
## de proeminência são malhas 3D postas exatamente na borda visível, como se
## a estrela estivesse a DIST_ESTRELA unidades.
const DIR_ESTRELA := Vector3(0.121, -0.883, -0.453)
const RAIO_ANG := 0.87
const DIST_ESTRELA := 9000.0
## Câmera padrão relativa ao trilho (para achar a borda visível da estrela).
const CAMERA_REF := Vector3(0.0, 3.2, 13.5)
## Direção de onde vem a luz (mais rasante que o centro do disco).
const DIR_LUZ := Vector3(0.45, -0.55, -0.4)

const CEU := """
shader_type sky;
uniform vec3 dir_estrela = vec3(0.121, -0.883, -0.453);
uniform float raio_ang = 0.87;
uniform vec3 cor_quente : source_color = vec3(1.0, 0.64, 0.22);
uniform vec3 cor_media : source_color = vec3(0.95, 0.27, 0.03);
uniform vec3 cor_fria : source_color = vec3(0.5, 0.08, 0.02);
uniform float energia = 1.15;
uniform float coroa = 1.2;
uniform float granulos = 170.0;
uniform float fulgor = 0.0;
#RUIDO
// células de convecção (Voronoi 3D): x = distância até a borda, y = id
vec2 celulas(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 r = g + hash33(i + g) - f;
				float d = dot(r, r);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					id = hash13(i + g + 7.1);
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}
	return vec2(sqrt(d2) - sqrt(d1), id);
}
float pontos(vec3 d, float escala, float raridade, float tam) {
	vec3 p = d * escala;
	vec3 id = floor(p);
	vec3 f = fract(p) - 0.5;
	float h = hash13(id + 3.1);
	if (h < raridade) {
		return 0.0;
	}
	vec3 c = (hash33(id + 11.7) - 0.5) * 0.7;
	float b = (h - raridade) / (1.0 - raridade);
	return (1.0 - smoothstep(0.0, tam, length(f - c))) * (0.3 + b * b * 2.5);
}
vec3 superficie(vec3 N, float mu, vec2 nitidez, bool barato) {
	float n = fbm3(N * 7.0, 5);
	float n2 = fbm3(N * 26.0 + 3.0, 4);
	float ativo = smoothstep(0.55, 0.75, fbm3(N * 2.2 + 3.0, 4));
	float gran = 0.85;
	float supg = 0.75;
	if (!barato) {
		// granulação fina (some ao longe) e a rede da supergranulação
		vec2 c = celulas(N * granulos);
		gran = mix(0.85, 0.55 + 0.45 * smoothstep(0.0, 0.3, c.x) * (0.8 + c.y * 0.2), nitidez.x);
		vec2 c2 = celulas(N * granulos * 0.11 + 40.0);
		supg = mix(0.75, 0.55 + 0.45 * smoothstep(0.0, 0.12, c2.x), nitidez.y);
	}
	float br = gran * (0.7 + 0.3 * supg) * (0.62 + n * 0.5 + n2 * 0.3);
	vec3 col = mix(cor_media, cor_quente, clamp(br * 1.1 - 0.15 + ativo * 0.25, 0.0, 1.0));
	col = mix(cor_fria, col, smoothstep(0.12, 0.7, br));
	// manchas solares: umbra escura e penumbra
	float m = fbm3(N * 9.0 + 11.0, 4);
	float umbra = smoothstep(0.7, 0.75, m);
	float penumbra = smoothstep(0.61, 0.7, m);
	col = mix(col, cor_fria * 0.55, penumbra * 0.65);
	col = mix(col, vec3(0.05, 0.008, 0.0), umbra);
	// filamentos escuros e fáculas brilhantes nas regiões ativas
	float fil = pow(1.0 - abs(fbm3(N * 14.0 - 5.0, 3) * 2.0 - 1.0), 12.0);
	col = mix(col, cor_fria * 0.45, fil * 0.4 * (1.0 - umbra));
	col += cor_quente * ativo * 0.25 * (1.0 - penumbra);
	// escurecimento de borda (limbo), borda avermelhada
	col *= mix(0.3, 1.0, pow(mu, 0.5));
	col = mix(cor_fria * 0.8, col, smoothstep(0.0, 0.16, mu));
	return col * energia * (1.0 + fulgor * 0.45);
}
void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 C = normalize(dir_estrela);
	float r = sin(raio_ang);
	float b = dot(d, C);
	float h = b * b - (1.0 - r * r);
	float th = acos(clamp(b, -1.0, 1.0));
	float hh = max(th - raio_ang, 0.0) / raio_ang;
	// espaço: fundo avermelhado, véus de plasma, estrelas apagadas pelo clarão
	vec3 col = vec3(0.018, 0.005, 0.003);
	float veu = fbm3(d * 2.5 + vec3(4.0, 1.0, 7.0), 5);
	float veu2 = fbm3(d * 5.0 + veu * 2.0, 4);
	col += mix(vec3(0.45, 0.07, 0.02), vec3(0.9, 0.35, 0.08), veu2) * smoothstep(0.45, 0.8, veu) * 0.3 * exp(-hh * 1.4);
	float clarao = exp(-hh * 2.2);
	float e = 0.0;
	if (!AT_CUBEMAP_PASS) {
		e = pontos(d, 110.0, 0.9, 0.22) * 1.4 + pontos(d, 240.0, 0.84, 0.25) * 0.8;
	}
	col += vec3(1.0, 0.88, 0.75) * e * (1.0 - clarao * 0.92);
	// coroa: jatos e fios saindo da borda, anel fino da cromosfera
	vec3 radial = normalize(d - C * b + vec3(1e-5));
	float jatos = fbm3(radial * 7.0 + 2.0, 4);
	float fios = pow(abs(sin(dot(radial, vec3(41.0, 17.0, 29.0)) + jatos * 9.0)), 8.0);
	float k = exp(-hh * mix(30.0, 7.0, jatos)) * (0.4 + jatos * 0.9 + fios * 0.35);
	col += mix(cor_media, cor_quente, exp(-hh * 40.0)) * k * coroa * (1.0 + fulgor);
	col += vec3(1.0, 0.25, 0.05) * exp(-hh * 160.0) * 1.6;
	col += cor_media * clarao * 0.1;
	// disco da estrela (borda suavizada; derivadas fora do desvio)
	float t = b - sqrt(max(h, 0.0));
	vec3 N = normalize(d * t - C);
	float mu = clamp(dot(N, -d), 0.0, 1.0);
	vec2 nitidez = vec2(1.0 - smoothstep(0.25, 0.7, length(fwidth(N * granulos))),
		1.0 - smoothstep(0.25, 0.7, length(fwidth(N * granulos * 0.11))));
	float aa = max(fwidth(h) * 1.5, 1e-5);
	if (AT_CUBEMAP_PASS) {
		aa = 0.004;
		nitidez = vec2(0.0);
	}
	if (h > 0.0 && b > 0.0) {
		col = mix(col, superficie(N, mu, nitidez, AT_CUBEMAP_PASS), smoothstep(0.0, aa, h));
	}
	COLOR = col;
}
"""

## Arco de proeminência / filamento: tubo ao longo do arco (UV.x), plasma
## escorrendo pelas pernas, filamentos torcidos, mais quente nos pés.
const ARCO := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(1.0, 0.38, 0.08);
uniform vec3 cor_quente : source_color = vec3(1.0, 0.72, 0.32);
uniform float energia = 1.8;
uniform float alfa = 1.0;
uniform float semente = 0.0;
#RUIDO
void fragment() {
	float fr = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float desce = abs(UV.x - 0.5) * 2.0;
	float n = fbm3(vec3(UV.x * 16.0 + semente, UV.y * 2.5, TIME * 0.12 + semente) + vec3(-TIME * 0.35 * sign(UV.x - 0.5), 0.0, 0.0), 4);
	float fil = pow(abs(sin(UV.y * 18.85 + UV.x * 40.0 + n * 7.0)), 5.0);
	float corpo = pow(fr, 1.4);
	float k = (corpo * 0.8 + fil * corpo * 0.9) * (0.25 + n * 1.3) * (0.7 + desce * 0.6);
	vec3 c = mix(cor, cor_quente, clamp(n * 1.3 - 0.35 + desce * 0.35, 0.0, 1.0));
	ALBEDO = c * k * energia * alfa;
}
"""

## Cortina de plasma da labareda (quad voltado para a câmera): línguas de
## fogo subindo, bordas suaves; "altura" sobe do aviso (0.15) ao pico (1.0).
const CORTINA := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(1.0, 0.28, 0.03);
uniform vec3 cor_quente : source_color = vec3(1.0, 0.72, 0.3);
uniform float energia = 1.35;
uniform float alfa = 1.0;
uniform float altura = 1.0;
instance uniform float semente = 0.0;
instance uniform float fade = 1.0;
#RUIDO
void fragment() {
	float h = 1.0 - UV.y;
	float x = UV.x;
	float borda = smoothstep(0.0, 0.22, x) * (1.0 - smoothstep(0.78, 1.0, x));
	float n = fbm3(vec3(x * 5.0 + semente, h * 3.0 - TIME * 1.7, TIME * 0.3 + semente), 5);
	float linguas = fbm3(vec3(x * 11.0 - semente, h * 1.4 - TIME * 0.9, semente * 0.5), 3);
	float topo = 1.0 - smoothstep(altura - 0.3, altura + 0.02, h + (linguas - 0.5) * 0.5);
	float nucleo = pow(1.0 - abs(x - 0.5) * 2.0, 2.5);
	float k = borda * topo * (0.25 + n * 1.2) * (0.5 + nucleo * 0.9);
	vec3 c = mix(cor, cor_quente, clamp(n * 1.2 + nucleo * 0.5 - 0.45, 0.0, 1.0));
	ALBEDO = c * k * energia * alfa * fade;
}
"""

## Peça de cenário que gira sozinha (satélites, destroços ao longe).
class Girando extends Node3D:
	var giro := Vector3.ZERO

	func _process(delta: float) -> void:
		rotate_x(giro.x * delta)
		rotate_y(giro.y * delta)
		rotate_z(giro.z * delta)


var estrela: Node3D
var guerra: ModelosArenaria.Guerra
var _mat_ceu: ShaderMaterial
var _arcos: Array = []           # [nó, material, escala base, fase]
var _labaredas: Array = []       # dicionários (ver _labareda)
var _vento_solar: GPUParticles3D
var _vento := 0.0                # intensidade do vento solar (0..1)
var _vento_alvo := 0.0
var _fulgor := 0.0               # clarão da estrela (picos nas labaredas)
var _shader_arco: Shader
var _shader_cortina: Shader
var _cd_labareda_chefe := 12.0
var _tempo_estrela := 0.0


func _tipos_para_aquecer() -> Array:
	return ["chama_solar", "drone", "caca", "mina_espacial"]


## "solar": sem síntese própria no sfx.gd cai no zumbido espacial padrão.
func _som_ambiente() -> String:
	return "solar"


func _configurar_ambiente() -> void:
	super._configurar_ambiente()
	camera.far = 12000.0
	_shader_arco = _shader(ARCO)
	_shader_cortina = _shader(CORTINA)
	# céu: Ártemis gigante no horizonte (o clarão apaga as estrelas)
	_mat_ceu = ShaderMaterial.new()
	_mat_ceu.shader = _shader(CEU)
	_mat_ceu.set_shader_parameter("dir_estrela", DIR_ESTRELA.normalized())
	_mat_ceu.set_shader_parameter("raio_ang", RAIO_ANG)
	ambiente.sky.sky_material = _mat_ceu
	ambiente.ambient_light_color = Color(0.62, 0.32, 0.18)
	ambiente.ambient_light_energy = 0.6
	ambiente.glow_intensity = 0.75
	ambiente.glow_bloom = 0.02
	ambiente.glow_hdr_threshold = 1.2
	ambiente.adjustment_enabled = true
	ambiente.adjustment_contrast = 1.06
	ambiente.adjustment_saturation = 1.08
	# a luz vem da estrela (de baixo, à direita): contraluz dramática
	sol.light_color = Color(1.0, 0.72, 0.45)
	sol.light_energy = 2.0
	sol.basis = Basis.looking_at(-DIR_LUZ.normalized(), Vector3.UP)
	_mat_velocidade.set_shader_parameter("cor", Color(1.0, 0.78, 0.5))
	# pedras arrancadas de luas próximas, incandescentes (obstáculos e chuva)
	_mat_asteroide = Shaders.material("rocha", {"cor_a": Color(0.3, 0.2, 0.16), "cor_b": Color(0.08, 0.05, 0.04), "escala": 0.5,
		"cor_veios": Color(1.0, 0.45, 0.1), "veios": 1.6, "metalico": 0.35})
	_cores_nuvem = [Color(1.0, 0.35, 0.08), Color(0.9, 0.18, 0.05), Color(1.0, 0.55, 0.15)]
	_criar_proeminencias()
	# vento solar: partículas soprando da estrela
	_vento_solar = _criar_vento_solar()
	trilho.add_child(_vento_solar)
	# guerra ao fundo (as naves abatidas caem na direção da estrela)
	guerra = ModelosArenaria.Guerra.new()
	guerra.y_min = 40.0
	guerra.y_max = 190.0
	guerra.chao = -320.0
	trilho.add_child(guerra)
	guerra.iniciar(self)


func _shader(codigo: String) -> Shader:
	var s := Shader.new()
	s.code = codigo.replace("#RUIDO", Shaders.RUIDO)
	return s


## Arenária no alto, à esquerda, iluminada por baixo pela estrela.
func _posicionar_planeta() -> void:
	var p := clampf(distancia / comprimento, 0.0, 1.15)
	var desloc := Vector3(-2000, 1300, -3600).lerp(Vector3(-1500, 950, -2400), p)
	planeta_destino.position = trilho.position + desloc
	planeta_destino.definir_escala_global(lerpf(0.9, 1.6, p))
	# iluminada pela estrela (que está "embaixo", à direita)
	planeta_destino.definir_sol((DIR_ESTRELA.normalized() * DIST_ESTRELA - desloc).normalized())


# -----------------------------------------------------------------------------
#  Ártemis: proeminências (arcos de plasma na borda visível da estrela)
# -----------------------------------------------------------------------------
func _criar_proeminencias() -> void:
	estrela = Node3D.new()
	estrela.name = "Proeminencias"
	trilho.add_child(estrela)
	estrela.position = CAMERA_REF
	var malhas: Array = []
	for v in 3:
		malhas.append(_malha_tubo_arco(v))
	var C := DIR_ESTRELA.normalized()
	var D := DIST_ESTRELA
	var R := D * sin(RAIO_ANG)
	var centro := C * D
	var e1 := C.cross(Vector3.UP).normalized()
	var e2 := e1.cross(C).normalized()
	if e2.y < 0.0:
		e2 = -e2
	# ponto da borda no ângulo a (0 = topo do disco visto da câmera)
	var borda := func(a: float) -> Vector3:
		return (C * cos(RAIO_ANG) + (e2 * cos(a) + e1 * sin(a)) * sin(RAIO_ANG)) * D * cos(RAIO_ANG)
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	var angs := [-1.2, -0.85, -0.55, -0.3, -0.08, 0.16, 0.42, 0.7, 1.0, 1.3]
	for i in angs.size():
		var a: float = float(angs[i]) + r.randf_range(-0.04, 0.04)
		var p: Vector3 = borda.call(a)
		# alguns arcos um pouco para dentro do disco (laçadas sobre a superfície)
		if i % 3 == 1:
			p = centro + ((p - centro).normalized() - C * 0.1).normalized() * R
		var n := (p - centro).normalized()
		var tang := (e1 * cos(a) - e2 * sin(a)).normalized()
		var s := R * r.randf_range(0.035, 0.08)
		_arco(malhas[i % 3], p, n, tang.rotated(n, r.randf_range(-0.6, 0.6)), s, r.randf_range(0.8, 1.7), r.randf() * 50.0)
	# uma proeminência gigante em erupção, sempre à vista
	var pg: Vector3 = borda.call(0.3)
	_arco(malhas[0], pg, (pg - centro).normalized(), (e1 * cos(0.3) - e2 * sin(0.3)).normalized(), R * 0.12, 2.3, 7.0)


func _arco(malha: Mesh, p: Vector3, n: Vector3, tang: Vector3, s: float, altura: float, semente: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = malha
	var m := ShaderMaterial.new()
	m.shader = _shader_arco
	m.set_shader_parameter("semente", semente)
	m.set_shader_parameter("energia", 1.9)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var y := n.normalized()
	var x := (tang - y * tang.dot(y)).normalized()
	var z := x.cross(y)
	var esc := Vector3(s, s * altura, s * 0.9)
	mi.transform = Transform3D(Basis(x * esc.x, y * esc.y, z * esc.z), p - y * s * 0.08)
	estrela.add_child(mi)
	_arcos.append([mi, m, mi.transform, semente])


## Feixe de 3 fios de plasma ao longo de um semiarco (pés em x = ±1, topo em
## y ≈ 1.1), mais grossos nos pés, torcidos e assimétricos. UV.x corre ao
## longo do arco, UV.y em volta de cada fio.
static func _malha_tubo_arco(variante: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = 99 + variante * 17
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 72
	var m := 10
	var base := 0
	var inclina := r.randf_range(-0.35, 0.35)
	for fio in 3:
		var amp := r.randf_range(0.04, 0.1)
		var freq := r.randf_range(2.0, 4.5)
		var fase := r.randf() * TAU
		var alt := r.randf_range(0.85, 1.15)
		var grosso := r.randf_range(0.035, 0.06) * (1.4 if fio == 0 else 1.0)
		var pts: Array[Vector3] = []
		for i in n + 1:
			var u := float(i) / n
			var a := PI * u
			var y := sin(a) * 1.1 * alt + sin(a * 3.0 + fase) * 0.05
			var p := Vector3(-cos(a) + inclina * y * 0.4, y, sin(a * 2.0) * 0.16)
			p += Vector3(sin(u * freq * PI + fase), cos(u * freq * 1.3 * PI + fase), sin(u * freq * 0.7 * PI - fase)) * amp * sin(a)
			pts.append(p)
		for i in n + 1:
			var u := float(i) / n
			var p := pts[i]
			var tang := (pts[mini(i + 1, n)] - pts[maxi(i - 1, 0)]).normalized()
			var lado := tang.cross(Vector3.BACK).normalized()
			var bi := tang.cross(lado).normalized()
			var raio := grosso * (1.0 + 1.6 * pow(1.0 - sin(PI * u), 2.0)) * (1.0 + 0.3 * sin(u * 23.0 + fase))
			for j in m + 1:
				var v := float(j) / m
				var ang := TAU * v + u * 6.0
				var nrm := lado * cos(ang) + bi * sin(ang)
				st.set_uv(Vector2(u, v))
				st.set_normal(nrm)
				st.add_vertex(p + nrm * raio)
		for i in n:
			for j in m:
				var a := base + i * (m + 1) + j
				var b := a + m + 1
				st.add_index(a)
				st.add_index(b)
				st.add_index(a + 1)
				st.add_index(a + 1)
				st.add_index(b)
				st.add_index(b + 1)
		base += (n + 1) * (m + 1)
	return st.commit()


func _criar_vento_solar() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = int(900 * Game.densidade()) + 150
	p.lifetime = 1.8
	p.preprocess = 1.0
	p.visibility_aabb = AABB(Vector3(-90, -60, -160), Vector3(180, 120, 200))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(70, 35, 90)
	pm.direction = -DIR_LUZ.normalized() + Vector3(-0.4, 0.0, 0.0)
	pm.spread = 10.0
	pm.initial_velocity_min = 30.0
	pm.initial_velocity_max = 70.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.4
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.6, 0.2, 0.0))
	g.set_color(1, Color(1.0, 0.4, 0.1, 0.0))
	g.add_point(0.2, Color(1.0, 0.8, 0.45, 0.8))
	g.add_point(0.7, Color(1.0, 0.5, 0.15, 0.5))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.vertex_color_use_as_albedo = true
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mt.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mt.albedo_texture = Efeitos.textura_suave()
	mt.albedo_color = Color(2.0, 2.0, 2.0, 1.0)
	q.material = mt
	p.draw_pass_1 = q
	p.position = Vector3(30, -10, -50)
	p.amount_ratio = 0.25
	return p


func _physics_process(delta: float) -> void:
	super(delta)
	_tempo_estrela += delta
	# vento solar: empurra a nave para longe da estrela
	_vento = move_toward(_vento, _vento_alvo, delta * 0.6)
	_vento_solar.amount_ratio = 0.25 + _vento * 0.75
	if _vento > 0.01 and jogador.vivo and estado == "jogando":
		jogador.position.x -= 5.5 * _vento * delta
		jogador.position.y += 1.2 * _vento * delta
	# clarão da estrela
	if _fulgor > 0.0:
		_fulgor = maxf(0.0, _fulgor - delta * 0.7)
		_mat_ceu.set_shader_parameter("fulgor", _fulgor)
	sol.light_energy = 2.0 + _fulgor * 1.6
	ambiente.ambient_light_energy = 0.6 + _fulgor * 0.5
	# proeminências respiram (crescem/encolhem devagar) e cintilam
	for a in _arcos:
		var k := sin(_tempo_estrela * 0.21 + float(a[3])) * 0.5 + 0.5
		var t0: Transform3D = a[2]
		var mi := a[0] as MeshInstance3D
		mi.transform = Transform3D(t0.basis * Basis.from_scale(Vector3(1.0, 0.85 + k * 0.3, 1.0)), t0.origin)
		(a[1] as ShaderMaterial).set_shader_parameter("alfa", 0.75 + k * 0.35 + _fulgor * 0.4)
	_atualizar_labaredas(delta)
	if guerra:
		guerra.intensidade = 1.0 if estado != "vitoria" else 0.4
	# durante o chefe a estrela continua cuspindo labaredas
	if estado == "chefe":
		_cd_labareda_chefe -= delta
		if _cd_labareda_chefe <= 0.0:
			_cd_labareda_chefe = randf_range(11.0, 15.0)
			_labareda("jogador" if randf() < 0.6 else "par")


# -----------------------------------------------------------------------------
#  Labaredas solares (perigo com aviso)
#    A faixa é marcada por duas linhas pulsantes e as chamas lambem por baixo;
#    depois o plasma sobe por toda a altura da rota. Quem estiver na faixa
#    leva dano contínuo. "varre" anda de uma borda em direção ao centro.
# -----------------------------------------------------------------------------
func _labareda_ev(d: float, padrao: String) -> void:
	_ev(d, _labareda.bind(padrao))


func _labareda(padrao: String) -> void:
	var colunas: Array = []   # [x inicial, x final, largura]
	match padrao:
		"jogador":
			var x := clampf(jogador.position.x, -limite_x + 3.0, limite_x - 3.0)
			colunas.append([x, x, 9.0])
		"par":
			colunas.append([-10.5, -10.5, 9.0])
			colunas.append([10.5, 10.5, 9.0])
		"centro":
			colunas.append([0.0, 0.0, 13.0])
		"tripla":
			for x: float in [-13.0, 0.0, 13.0]:
				colunas.append([x, x, 6.5])
		"varre":
			var lado := -1.0 if randf() < 0.5 else 1.0
			colunas.append([lado * (limite_x + 5.0), lado * 1.0, 11.0])
	hud.aviso("LABAREDA SOLAR! SAIA DA FAIXA!", UI.COR_PERIGO, 1.8)
	Game.sfx.tocar("alerta", -6.0, 0.0)
	for c in colunas:
		_labaredas.append(_criar_labareda(float(c[0]), float(c[1]), float(c[2]), 2.6 if padrao == "varre" else 1.8))


func _criar_labareda(x0: float, x1: float, larg: float, duracao: float) -> Dictionary:
	var raiz := Node3D.new()
	trilho.add_child(raiz)
	raiz.position = Vector3(x0, 0, 0)
	var cortinas: Array = []
	var m := ShaderMaterial.new()
	m.shader = _shader_cortina
	m.set_shader_parameter("altura", 0.12)
	m.set_shader_parameter("alfa", 0.5)
	for i in 7:
		var q := MeshInstance3D.new()
		q.mesh = Modelos.quad()
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.set_instance_shader_parameter("semente", float(i) * 3.7 + randf() * 10.0)
		var z := -2.0 - i * 34.0
		q.position = Vector3(randf_range(-0.6, 0.6), 4.0, z)
		q.scale = Vector3(larg * 1.7, 80.0, 1.0)
		raiz.add_child(q)
		cortinas.append(q)
	var marcas: Array = []
	for lado: float in [-1.0, 1.0]:
		var a := Vector3(lado * larg * 0.5, limite_y_min - 6.0, -3.0)
		var b := Vector3(lado * larg * 0.5, limite_y_max + 8.0, -3.0)
		marcas.append(ModelosArenaria.feixe(raiz, a, b, 0.16, Color(1.0, 0.3, 0.08), 2.0))
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.55, 0.2)
	luz.light_energy = 0.0
	luz.omni_range = 45.0
	luz.position = Vector3(0, 0, -6.0)
	raiz.add_child(luz)
	var brasas := Efeitos.ambiente_particulas(Color(1.0, 0.62, 0.22, 0.9), 120, Vector3(larg * 0.45, 16.0, 70.0), 0.5, Vector3(0, 30.0, 0))
	brasas.position = Vector3(0, -8.0, -60.0)
	brasas.emitting = false
	raiz.add_child(brasas)
	return {"raiz": raiz, "mat": m, "cortinas": cortinas, "marcas": marcas, "luz": luz, "brasas": brasas,
		"x0": x0, "x1": x1, "larg": larg, "t": 0.0, "aviso": 1.7, "ativo": duracao, "subiu": false}


func _atualizar_labaredas(delta: float) -> void:
	for l in _labaredas:
		var t: float = float(l["t"]) + delta
		l["t"] = t
		var raiz := l["raiz"] as Node3D
		var m := l["mat"] as ShaderMaterial
		var aviso: float = l["aviso"]
		var ativo: float = l["ativo"]
		var larg: float = l["larg"]
		# as cortinas avançam pela rota (sensação de atravessar o plasma)
		for q in l["cortinas"]:
			var qn := q as Node3D
			qn.position.z += delta * 70.0
			if qn.position.z > 0.0:
				qn.position.z -= 7.0 * 34.0
			var fz := qn.position.z
			(qn as MeshInstance3D).set_instance_shader_parameter("fade", (1.0 - smoothstep(-24.0, 0.0, fz)) * smoothstep(-238.0, -200.0, fz))
		if t < aviso:
			var pulso := 0.5 + 0.5 * sin(t * 22.0)
			for mk in l["marcas"]:
				((mk as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("energia", 1.2 + pulso * 3.0)
			m.set_shader_parameter("altura", 0.06 + t / aviso * 0.12)
			m.set_shader_parameter("alfa", 0.6)
		elif t < aviso + ativo:
			var k := t - aviso
			if not bool(l["subiu"]):
				l["subiu"] = true
				_fulgor = 1.0
				tremer(0.45)
				Game.sfx.tocar("explosao", -6.0, 0.15)
				(l["brasas"] as GPUParticles3D).emitting = true
				for mk in l["marcas"]:
					((mk as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("energia", 0.6)
			var sobe := clampf(k / 0.35, 0.0, 1.0)
			var desce := clampf((aviso + ativo - t) / 0.4, 0.0, 1.0)
			m.set_shader_parameter("altura", lerpf(0.2, 1.08, sobe) * lerpf(0.4, 1.0, desce))
			m.set_shader_parameter("alfa", 1.0 * desce)
			(l["luz"] as OmniLight3D).light_energy = 7.0 * sobe * desce
			# varredura: a coluna anda durante a fase ativa
			var x := lerpf(float(l["x0"]), float(l["x1"]), smoothstep(0.0, 1.0, k / ativo))
			raiz.position.x = x
			if jogador.vivo and sobe > 0.6 and desce > 0.3 and absf(jogador.position.x - x) < larg * 0.5:
				jogador.receber_dano(14.0, jogador.global_position)
		else:
			raiz.queue_free()
			l["t"] = -1.0
	_labaredas = _labaredas.filter(func(l: Dictionary) -> bool: return float(l["t"]) >= 0.0)


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(60.0, "Tempestade Solar — atravesse rumo a Arenária", Color(1.0, 0.68, 0.3))
	_ev(120.0, _fala.bind("ALA — {ALA}", "Tenente {NOME}, Ártemis está em fúria! Quando o alarme soar, saia da faixa marcada: o plasma sobe da estrela e derrete qualquer casco."))
	_onda(170.0, "chama_solar", "v", 5)
	_labareda_ev(300.0, "centro")
	_onda(370.0, "drone", "linha", 6)
	_onda(470.0, "chama_solar", "circulo", 6)
	_aneis_ev(570.0, 5)
	_labareda_ev(660.0, "jogador")
	_onda(730.0, "caca", "escolta", 3)
	_item_ev(810.0, "laser", 0.0, 0.0)
	_satelites_ev(860.0, 3)
	_ev(940.0, _fala.bind("COMANDO DA TEG", "Tenente {NOME}, a Armada derrubou nossos satélites de alerta e deixou a tempestade queimar o resto. Siga o corredor até Arenária: o campo de prisioneiros não pode esperar."))
	_onda(1010.0, "mina_espacial", "minas", 10)
	_labareda_ev(1110.0, "par")
	_onda(1190.0, "chama_solar", "aleatorio", 6)
	_ev(1300.0, _vento_ev.bind(1.0, "VENTO SOLAR! COMPENSE O EMPURRÃO!"))
	_onda(1360.0, "drone", "cruzar", 6, {"lado": 1.0})
	_chuva_ev(1450.0, 8)
	_labareda_ev(1560.0, "varre")
	_ev(1650.0, _vento_ev.bind(0.0, ""))
	_onda(1710.0, "caca", "escolta", 4)
	_item_ev(1800.0, "escudo", 0.0, 0.0)
	_onda(1880.0, "chama_solar", "v", 7)
	_ev(2000.0, _fala.bind("ALA — {ALA}", "Olhe para cima, Tenente {NOME}! A frota da TEG está segurando os cruzadores da Armada para abrir caminho. Não desperdice!"))
	_labareda_ev(2080.0, "tripla")
	_onda(2160.0, "drone", "circulo", 8)
	_satelites_ev(2260.0, 4)
	_aneis_ev(2360.0, 6)
	_onda(2450.0, "chama_solar", "circulo", 8)
	_labareda_ev(2540.0, "jogador")
	_labareda_ev(2610.0, "jogador")
	_item_ev(2660.0, "bomba", 0.0, 0.0)
	_ev(2700.0, _vento_ev.bind(1.0, "RAJADA DE VENTO SOLAR!"))
	_onda(2760.0, "caca", "escolta", 4, {"duracao": 11.0})
	_chuva_ev(2850.0, 12)
	_labareda_ev(2950.0, "varre")
	_ev(3050.0, _vento_ev.bind(0.0, ""))
	_onda(3100.0, "mina_espacial", "minas", 12)
	_onda(3200.0, "chama_solar", "aleatorio", 8)
	_labareda_ev(3300.0, "par")
	_item_ev(3380.0, "vida", 0.0, 0.0)
	_ev(3450.0, _fala.bind("SENSORES", "Assinatura de plasma colossal à frente, com um sinal de controle da Armada preso a ela. Tenente {NOME}, aquilo não é uma labareda: está nadando na nossa direção!"))
	_onda(3520.0, "drone", "v", 9)
	_labareda_ev(3620.0, "tripla")
	_onda(3700.0, "caca", "escolta", 5)
	_item_ev(3820.0, "escudo", 0.0, 0.0)
	_item_ev(3850.0, "bomba", 3.0, 2.0)
	_ev(3920.0, _presagio)


func _fala(titulo: String, texto: String) -> void:
	hud.transmissao(Game.txt(titulo), Game.txt(texto), 8.0)


func _vento_ev(alvo: float, msg: String) -> void:
	_vento_alvo = alvo
	if msg != "":
		hud.aviso(msg, UI.COR_DESTAQUE, 2.2)
		Game.sfx.tocar("alerta", -10.0, 0.0)


func _presagio() -> void:
	hud.aviso("O PLASMA ESTÁ SE MOVENDO CONTRA A CORRENTE…", UI.COR_PERIGO, 3.0)
	_fulgor = 1.0
	tremer(0.6)
	Game.sfx.tocar("giro", -4.0, 0.0)


func _satelites_ev(d: float, n: int) -> void:
	_ev(d, _satelites_a_deriva.bind(n))


## Satélites de alerta queimados cruzam a rota (destrutíveis).
func _satelites_a_deriva(n: int) -> void:
	if not ModelosArenaria.tem_glb():
		return
	hud.aviso_curto("SATÉLITES À DERIVA!", UI.COR_DESTAQUE)
	var lado := -1.0 if rng.randf() < 0.5 else 1.0
	for i in n:
		var s := rng.randf_range(0.9, 1.25)
		var z := trilho.position.z - rng.randf_range(180.0, 320.0) - i * 30.0
		var pos := Vector3(lado * rng.randf_range(30.0, 50.0), rng.randf_range(-6.0, 6.0), z)
		var o := _satelite_obstaculo(self, pos, s)
		o.deriva = Vector3(-lado * rng.randf_range(9.0, 15.0), rng.randf_range(-1.0, 1.0), 0.0)
		get_tree().create_timer(16.0, false).timeout.connect(o.queue_free)


func _satelite_obstaculo(pai: Node3D, pos: Vector3, s: float) -> Obstaculo:
	var vis := Node3D.new()
	var sat := ModelosArenaria.cenario("satelite", "teg")
	sat.scale = Vector3.ONE * s
	vis.add_child(sat)
	var pisca := OmniLight3D.new()
	pisca.light_color = Color(1.0, 0.25, 0.1)
	pisca.light_energy = 2.0
	pisca.omni_range = 9.0
	vis.add_child(pisca)
	var formas: Array = [
		Obstaculo.caixa(Vector3(13.0, 1.0, 2.8) * s, Vector3(0.6, 0.4, 0.1) * s),
		Obstaculo.caixa(Vector3(4.0, 3.6, 2.8) * s, Vector3(0.6, 0.4, 0.1) * s),
	]
	var o := criar_obstaculo(pos, vis, formas, pai, 10.0, 22.0)
	o.rotacao = Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.2), randf_range(-0.6, 0.6))
	o.pontos = 250
	return o


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "arraia_plasma"
	# depuração: --matar_chefe=SEGUNDOS derrota o chefe sozinho
	if Game.args.has("matar_chefe"):
		get_tree().create_timer(float(Game.args["matar_chefe"]), false).timeout.connect(_matar_chefe_depuracao)
	return c


func _matar_chefe_depuracao() -> void:
	if chefe == null or not is_instance_valid(chefe):
		return
	for p in chefe.partes:
		var parte := p as ParteChefe
		if not parte.destruida:
			parte.receber_dano(9999.0, parte.global_position)
	await get_tree().create_timer(1.0, false).timeout
	if chefe != null and is_instance_valid(chefe) and not chefe.nucleo.destruida:
		chefe.nucleo.receber_dano(9999.0, chefe.nucleo.global_position)


# -----------------------------------------------------------------------------
#  Cenário procedural (trechos de 50 m)
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	# --- pedras incandescentes ao longe (poucas: aqui não há cinturão)
	var grupos := {}
	for i in int(3 * dens) + 1:
		var x := r.randf_range(-360.0, 360.0)
		var y := r.randf_range(-140.0, 160.0)
		if absf(x) < 40.0 and absf(y) < 28.0:
			x += signf(x + 0.01) * 55.0
		var s := r.randf_range(1.5, 6.0) * (1.0 + absf(x) / 160.0)
		var v := r.randi() % 5
		if not grupos.has(v):
			grupos[v] = []
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)) * Basis.from_scale(Vector3(s, s * r.randf_range(0.6, 1.0), s))
		(grupos[v] as Array).append(Transform3D(b, Vector3(x, y, r.randf_range(z1, z0))))
	for v in grupos:
		multimesh(raiz, Modelos.malha_rocha(v), _mat_asteroide, grupos[v], [], false)
	# --- véus de plasma perto do horizonte da estrela
	if indice % 2 == 0:
		var q := MeshInstance3D.new()
		q.mesh = Modelos.quad()
		var cor: Color = _cores_nuvem[r.randi() % _cores_nuvem.size()]
		q.material_override = Modelos.shader_mat("nuvem_nebulosa", {"cor": cor, "intensidade": 0.4})
		var s := r.randf_range(90.0, 200.0)
		q.scale = Vector3(s * 1.6, s * r.randf_range(0.5, 0.8), 1.0)
		q.position = Vector3(r.randf_range(-260.0, 300.0), r.randf_range(-160.0, -50.0), r.randf_range(z1, z0))
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		raiz.add_child(q)
	if not ModelosArenaria.tem_glb():
		return
	# --- satélites queimados boiando ao longe (TEG/Aliança), girando devagar
	if r.randf() < 0.4:
		var g := Girando.new()
		var sat := ModelosArenaria.cenario("satelite", "teg")
		g.add_child(sat)
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		g.position = Vector3(lado * r.randf_range(45.0, 200.0), r.randf_range(-50.0, 90.0), r.randf_range(z1, z0))
		g.rotation = Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)
		g.scale = Vector3.ONE * r.randf_range(1.2, 2.4)
		g.giro = Vector3(r.randf_range(-0.2, 0.2), r.randf_range(-0.3, 0.3), r.randf_range(-0.3, 0.3))
		raiz.add_child(g)
		if r.randf() < 0.3:
			_faiscas(g)
	# --- destroços da guerra à deriva, ainda soltando fumaça
	if r.randf() < 0.13 and -z0 > 80.0:
		var g := Girando.new()
		var faccao := "teg" if r.randf() < 0.5 else "armada"
		var d := ModelosArenaria.cenario("destroco0" if r.randf() < 0.6 else "destroco1", faccao)
		g.add_child(d)
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		g.position = Vector3(lado * r.randf_range(40.0, 150.0), r.randf_range(-40.0, 60.0), r.randf_range(z1, z0))
		g.rotation = Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)
		g.scale = Vector3.ONE * r.randf_range(1.6, 2.6)
		g.giro = Vector3(r.randf_range(-0.12, 0.12), r.randf_range(-0.15, 0.15), r.randf_range(-0.12, 0.12))
		raiz.add_child(g)
		var fumaca := Efeitos.ambiente_particulas(Color(0.22, 0.17, 0.15, 0.5), 40, Vector3(2, 2, 2), 8.0, Vector3(2.0, 1.5, 0), false)
		fumaca.position = g.position
		raiz.add_child(fumaca)
		var brasa := OmniLight3D.new()
		brasa.light_color = Color(1.0, 0.45, 0.15)
		brasa.light_energy = 3.0
		brasa.omni_range = 16.0
		brasa.position = g.position
		raiz.add_child(brasa)
	# --- obstáculos no caminho
	if not trecho_livre_para_obstaculos(z0):
		return
	if r.randf() < 0.25:
		for i in r.randi_range(1, 2):
			var s := r.randf_range(2.0, 5.5)
			var pos := Vector3(r.randf_range(-limite_x - 2.0, limite_x + 2.0), r.randf_range(limite_y_min - 1.0, limite_y_max + 1.0), r.randf_range(z1, z0))
			_asteroide(raiz, pos, s, false)
	elif r.randf() < 0.22:
		var pos := Vector3(r.randf_range(-10.0, 10.0), r.randf_range(-5.0, 5.0), (z0 + z1) * 0.5)
		_satelite_obstaculo(raiz, pos, r.randf_range(0.9, 1.2))


## Curto-circuito num satélite morto: um brilho azul que pisca.
func _faiscas(pai: Node3D) -> void:
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.5, 0.8, 1.0)
	luz.light_energy = 1.5
	luz.omni_range = 7.0
	pai.add_child(luz)

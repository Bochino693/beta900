class_name FaseGelo
extends FaseBase
## =============================================================================
##  GLACIALIS — o Planeta de Gelo (Ato II, a Guerra Intergaláctica).
##  Voo rasante sobre um rio congelado, alternando o Cânion de Gelo a céu
##  aberto (nevasca, aurora e a batalha entre a TEG e a Armada Suprema no
##  céu) e as Cavernas do Gelo Eterno (teto facetado, colunas, pingentes e
##  cristais acesos). Cachoeiras congeladas gigantes, pontes de gelo, torres
##  de perfuração da Legião e destroços de naves abatidas presos no gelo.
##  Os Glaciais estão congelados em blocos de gelo: quebre-os a tiros.
##  Chefe: BÓREA, A SERPENTE DO INVERNO.
## =============================================================================

const NIVEL_RIO := -4.0
const TETO_CAVERNA := 37.0
## Trechos de caverna (distância de início e fim).
const CAVERNAS := [[640.0, 1060.0], [1700.0, 2160.0], [2880.0, 3360.0], [3900.0, 4260.0]]

var _mat_terreno: ShaderMaterial
var _mat_rio: ShaderMaterial
var _mat_teto: ShaderMaterial
var _ceu: ShaderMaterial
var _batalha: Node3D
var _neve: GPUParticles3D
var _clarao := 0.0
var _caverna_k := 0.0
var _sol_base := 1.25
var _amb_base := 0.6
## Vida selvagem de Glacialis (null sem o .glb da fauna ou com --sem_fauna).
var fauna: FaunaGlacialis = null


func _tipos_para_aquecer() -> Array:
	return ["morcego_gelo", "serpe_gelo", "golem_gelo", "torre_gelo", "estilhaco_gelo", "caca", "drone", "robo", "sentinela"]


# =============================================================================
#  SHADERS DA FASE
# =============================================================================
## Céu polar: crepúsculo azul-marinho, estrelas, aurora em cortinas que
## ondulam (verde → violeta) e clarões das batalhas lá em cima.
const CEU_GELO := """
shader_type sky;
uniform vec3 cor_zenite : source_color = vec3(0.012, 0.03, 0.075);
uniform vec3 cor_meio : source_color = vec3(0.05, 0.11, 0.22);
uniform vec3 cor_horizonte : source_color = vec3(0.3, 0.42, 0.55);
uniform vec3 cor_chao : source_color = vec3(0.22, 0.27, 0.32);
uniform vec3 cor_aurora_a : source_color = vec3(0.15, 1.0, 0.62);
uniform vec3 cor_aurora_b : source_color = vec3(0.55, 0.32, 1.0);
uniform float aurora = 1.0;
uniform vec3 clarao_dir = vec3(0.0, 0.4, -1.0);
uniform float clarao = 0.0;
uniform vec3 cor_clarao : source_color = vec3(1.0, 0.75, 0.55);
uniform float caverna = 0.0;
#RUIDO
float estrelas(vec3 d) {
	vec3 p = d * 180.0;
	vec3 id = floor(p);
	float h = hash13(id);
	if (h < 0.985) { return 0.0; }
	vec3 f = fract(p) - 0.5 - (hash33(id + 3.1) - 0.5) * 0.6;
	return (1.0 - smoothstep(0.0, 0.12, length(f))) * (h - 0.985) * 70.0;
}
void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 c = mix(cor_horizonte, cor_meio, smoothstep(0.0, 0.22, h));
	c = mix(c, cor_zenite, smoothstep(0.22, 0.85, h));
	c = mix(c, cor_chao, smoothstep(0.0, -0.25, h));
	if (!AT_CUBEMAP_PASS) {
		if (h > 0.0) {
			c += vec3(0.85, 0.9, 1.0) * estrelas(d) * smoothstep(0.05, 0.4, h);
			// aurora: cortinas em camadas de altura (raios verticais)
			vec3 au = vec3(0.0);
			for (int i = 0; i < 7; i++) {
				float k = float(i) / 7.0;
				vec2 q = d.xz / (h + 0.12) * (1.0 + k * 0.35) * 0.55;
				float faixa = sin(q.x * 1.3 + fbm3(vec3(q * 0.45, TIME * 0.025), 2) * 7.0 + TIME * 0.05);
				float cortina = 1.0 - smoothstep(0.0, 0.55, abs(faixa - 0.35 + q.y * 0.08));
				float raio = 0.55 + 0.45 * ruido3(vec3(q.x * 9.0, k * 3.0, TIME * 0.2));
				au += mix(cor_aurora_a, cor_aurora_b, k * k) * cortina * raio * (1.0 - k) * 0.13;
			}
			c += au * aurora * smoothstep(0.03, 0.3, h) * (1.0 - caverna);
		}
		if (LIGHT0_ENABLED) {
			float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
			c += LIGHT0_COLOR * (smoothstep(0.9993, 0.9997, s) * 12.0 + pow(s, 200.0) * 0.8 + pow(s, 6.0) * 0.18);
		}
	}
	float fc = max(dot(d, normalize(clarao_dir)), 0.0);
	c += cor_clarao * clarao * (pow(fc, 10.0) * 1.6 + pow(fc, 2.0) * 0.12);
	c = mix(c, vec3(0.01, 0.035, 0.06), caverna * 0.85);
	COLOR = c;
}
"""

## Chão de gelo e neve: mesma altura do Terreno; nas encostas os vértices são
## empurrados em degraus partidos e a normal fica chapada por triângulo
## (paredões de gelo com faces e quinas vivas). Neve com sastrugi e cintilação
## no chão, gelo azul com fraturas nos paredões, faixas de rocha escura.
const TERRENO_GELO := """
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
uniform vec3 cor_neve : source_color = vec3(0.84, 0.89, 0.95);
uniform vec3 cor_neve_sombra : source_color = vec3(0.42, 0.52, 0.66);
uniform vec3 cor_gelo : source_color = vec3(0.3, 0.55, 0.74);
uniform vec3 cor_gelo_fundo : source_color = vec3(0.03, 0.12, 0.24);
uniform vec3 cor_rocha : source_color = vec3(0.16, 0.17, 0.2);
uniform float facetas = 1.0;
uniform float t_base = 0.0;
uniform float t_amp = 1.0;
uniform float t_canyon_ini = 45.0;
uniform float t_canyon_fim = 110.0;
uniform float t_canyon_alt = 40.0;
uniform float t_vale = 0.0;
uniform float t_meandro = 18.0;
#RUIDO
varying vec3 wpos;
varying float inclinacao;
float altura(vec2 p) {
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
float borda_v(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 r = g + hash33(i + g) - f;
				float d = dot(r, r);
				if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
			}
		}
	}
	return sqrt(f2) - sqrt(f1);
}
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = altura(w.xz);
	float e = 0.8;
	float hx = altura(w.xz + vec2(e, 0.0));
	float hz = altura(w.xz + vec2(0.0, e));
	vec3 n = normalize(vec3(h - hx, e, h - hz));
	float inc = 1.0 - n.y;
	// paredões: degraus partidos e blocos empurrados (fora da área de voo)
	float k = smoothstep(0.22, 0.55, inc) * smoothstep(26.0, 40.0, abs(w.x));
	float rr = fbm3(vec3(w.x, h, w.z) * 0.05, 3) - 0.5;
	float rr2 = ruido3(vec3(w.x, h * 1.3, w.z) * 0.19) - 0.5;
	vec2 lado = normalize(n.xz + vec2(0.0001, 0.0));
	vec2 empurra = lado * (rr * 10.0 + rr2 * 3.0) * k;
	float degrau = (floor(h / 5.0 + rr * 1.5) * 5.0 - h) * 0.5 * k;
	VERTEX.xz += empurra;
	VERTEX.y = h + degrau - MODEL_MATRIX[3].y;
	wpos = vec3(w.x + empurra.x, h + degrau, w.z + empurra.y);
	inclinacao = inc;
	NORMAL = n;
}
void fragment() {
	vec3 nf = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(nf, VIEW) < 0.0) { nf = -nf; }
	float parede = smoothstep(0.18, 0.45, inclinacao);
	vec3 nv = normalize(mix(NORMAL, nf, facetas * mix(0.35, 1.0, parede)));
	NORMAL = nv;
	vec3 nw = (INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz;
	float n = fbm3(wpos * 0.05, 4);
	float n2 = ruido3(wpos * 0.7);
	// neve com sastrugi (riscos do vento)
	float sast = ruido3(vec3(wpos.x * 0.9, 0.0, wpos.z * 0.12)) * 0.5 + ruido3(vec3(wpos.x * 2.3, 1.0, wpos.z * 0.3)) * 0.5;
	vec3 neve = mix(cor_neve_sombra, cor_neve, 0.75 + sast * 0.25 - (1.0 - nw.y) * 0.6);
	// gelo azul com fraturas internas nos paredões
	float fr = 0.0;
	float k_perto = (1.0 - smoothstep(60.0, 140.0, length(VERTEX))) * parede;
	if (k_perto > 0.0) {
		vec3 qf = wpos * vec3(0.09, 0.05, 0.09);
		fr = (1.0 - smoothstep(0.0, 0.025, borda_v(qf))) * smoothstep(0.55, 0.7, ruido3(qf * 0.6 + 4.0)) * k_perto;
	}
	vec3 gelo = mix(cor_gelo_fundo, cor_gelo, clamp(n * 1.2 + nw.y * 0.3, 0.0, 1.0));
	gelo = mix(gelo, vec3(0.75, 0.92, 1.0), fr * 0.25);
	float faixa_rocha = smoothstep(0.62, 0.7, ruido3(vec3(wpos.y * 0.22, wpos.x * 0.01, wpos.z * 0.01) + 3.0)) * parede;
	vec3 parede_c = mix(gelo, cor_rocha * (0.8 + n2 * 0.4), faixa_rocha);
	float k_neve = smoothstep(0.55, 0.8, nw.y + (n - 0.5) * 0.35);
	vec3 c = mix(parede_c, neve, k_neve);
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.18, 0.6, faixa_rocha), 0.82, k_neve);
	SPECULAR = 0.55;
	// cintilação da neve
	float brilho = step(0.996, hash13(floor(wpos * 26.0) + floor(VIEW * 3.0)));
	EMISSION = vec3(0.8, 0.9, 1.0) * brilho * k_neve * 1.6 + vec3(0.3, 0.6, 0.85) * fr * 0.06 * (1.0 - k_neve);
	BACKLIGHT = cor_gelo * 0.3 * (1.0 - k_neve);
}
"""

## Rio congelado: gelo liso e espelhado, rachaduras em duas profundidades
## (paralaxe), bolhas presas e montes de neve soprada.
const RIO_GELO := """
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
uniform vec3 cor_funda : source_color = vec3(0.008, 0.05, 0.11);
uniform vec3 cor_gelo : source_color = vec3(0.22, 0.46, 0.64);
uniform vec3 cor_racha : source_color = vec3(0.8, 0.95, 1.0);
#RUIDO
varying vec3 wpos;
float borda2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + hash33(vec3(i + g, 1.7)).xy - f;
			float d = dot(r, r);
			if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
		}
	}
	return sqrt(f2) - sqrt(f1);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 olho = normalize(CAMERA_POSITION_WORLD - wpos);
	vec2 par = olho.xz / max(olho.y, 0.08);
	float k_perto = 1.0 - smoothstep(70.0, 160.0, length(VERTEX));
	float c1 = 0.0;
	float c2 = 0.0;
	float c3 = 0.0;
	if (k_perto > 0.0) {
		// trincas soltas (nem toda borda de célula racha) em três profundidades
		c1 = (1.0 - smoothstep(0.0, 0.025, borda2(wpos.xz * 0.11))) * smoothstep(0.5, 0.68, ruido3(vec3(wpos.xz * 0.06, 1.0)));
		c2 = (1.0 - smoothstep(0.0, 0.04, borda2((wpos.xz - par * 1.2) * 0.06 + 7.0))) * smoothstep(0.45, 0.65, ruido3(vec3(wpos.xz * 0.03, 5.0)));
		c3 = 1.0 - smoothstep(0.0, 0.06, borda2((wpos.xz - par * 3.0) * 0.035 + 19.0));
		c1 *= k_perto;
		c2 *= k_perto;
		c3 *= k_perto;
	}
	vec2 qb = (wpos.xz - par * 0.6) * 3.0;
	float bol = step(0.93, hash13(vec3(floor(qb), 4.0))) * (1.0 - smoothstep(0.1, 0.3, length(fract(qb) - 0.5)));
	float n = fbm3(vec3(wpos.xz * 0.04, 0.0), 4);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 c = mix(cor_funda, cor_gelo, clamp(n * 0.9 + (1.0 - nv) * 0.3, 0.0, 1.0));
	c = mix(c, cor_racha, clamp(c1 * 0.55 + c2 * 0.3 + c3 * 0.15 + bol * 0.4, 0.0, 1.0));
	float neve = smoothstep(0.58, 0.72, fbm3(vec3(wpos.x * 0.06, 3.0, wpos.z * 0.02), 3) + abs(wpos.x) * 0.004);
	c = mix(c, vec3(0.86, 0.9, 0.96), neve);
	ALBEDO = c;
	ROUGHNESS = mix(0.03 + c1 * 0.3, 0.85, neve);
	SPECULAR = 0.6;
	EMISSION = cor_racha * (c2 * 0.05 + c3 * 0.04) * (1.0 - neve);
}
"""


# =============================================================================
#  AMBIENTE
# =============================================================================
func _configurar_ambiente() -> void:
	tema = "gelo"
	altura_trilho = 18.0
	_ceu = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = CEU_GELO.replace("#RUIDO", Shaders.RUIDO)
	_ceu.shader = sh
	var ceu := Sky.new()
	ceu.sky_material = _ceu
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ambiente.ambient_light_energy = _amb_base
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.28, 0.38, 0.5)
	ambiente.fog_density = 0.0019
	ambiente.fog_aerial_perspective = 0.45
	ambiente.fog_sky_affect = 0.3
	ambiente.volumetric_fog_density = 0.0045
	ambiente.volumetric_fog_albedo = Color(0.85, 0.92, 1.0)
	ambiente.volumetric_fog_anisotropy = 0.2
	ambiente.volumetric_fog_length = 170.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.set_meta("quer_ssr", true)
	ambiente.glow_intensity = 1.0
	ambiente.glow_bloom = 0.1
	ambiente.adjustment_enabled = true
	ambiente.adjustment_saturation = 1.05
	ambiente.adjustment_contrast = 1.08
	sol.light_color = Color(0.74, 0.85, 1.0)
	sol.light_energy = _sol_base
	# sol baixo atrás do jogador: luz rasante nos paredões e a névoa não estoura
	sol.rotation_degrees = Vector3(-19, 28, 0)
	sol.light_volumetric_fog_energy = 0.7
	# chão: cânion de paredões de gelo com o rio congelado no fundo
	terreno = Terreno.new()
	var params := {"t_base": 0.0, "t_amp": 0.85, "t_canyon_ini": 30.0, "t_canyon_fim": 86.0,
		"t_canyon_alt": 88.0, "t_vale": 9.0, "t_meandro": 24.0}
	terreno.configurar(params, {})
	_mat_terreno = ShaderMaterial.new()
	var st := Shader.new()
	st.code = TERRENO_GELO.replace("#RUIDO", Shaders.RUIDO)
	_mat_terreno.shader = st
	for k in params:
		_mat_terreno.set_shader_parameter(k, params[k])
	terreno.material_override = _mat_terreno
	add_child(terreno)
	# rio congelado
	var rio := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(130, 1100)
	rio.mesh = pm
	_mat_rio = ShaderMaterial.new()
	var sr := Shader.new()
	sr.code = RIO_GELO.replace("#RUIDO", Shaders.RUIDO)
	_mat_rio.shader = sr
	rio.material_override = _mat_rio
	rio.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rio.position = Vector3(0, NIVEL_RIO, 0)
	add_child(rio)
	seguir_trilho(rio, -420.0)
	# nevasca: flocos finos varridos pelo vento (a névoa faz o resto)
	_neve = Efeitos.ambiente_particulas(Color(1.0, 1.0, 1.0, 0.9), 800, Vector3(46, 24, 80), 0.13, Vector3(-7.0, -3.0, 4.0), false)
	_neve.position = Vector3(0, 2, -55)
	trilho.add_child(_neve)
	# guerra no céu
	var b := ModelosGlacialis.Batalha.new()
	b.fase = self
	b.n_pares = 3
	b.altura = Vector2(70.0, 230.0)
	b.raio_min = 200.0
	b.raio_max = 560.0
	b.clarao.connect(_ao_clarao)
	add_child(b)
	_batalha = b
	# material do teto das cavernas
	_mat_teto = ModelosGlacialis.shader_mat("gelo", {"escala_fratura": 0.16, "profundidade": 2.6, "neve": 0.0, "geada": 0.55, "fraturas": 0.4,
			"cor_funda": Color(0.01, 0.06, 0.15), "cor_rasa": Color(0.3, 0.6, 0.85), "emissao": 0.12, "translucidez": 0.9,
			"bolhas": 0.4})
	# fauna alienígena e vida do cenário (só com o .glb esculpido)
	if FaunaGlacialis.disponivel() and not Game.args.has("sem_fauna"):
		fauna = FaunaGlacialis.new()
		fauna.name = "Fauna"
		fauna.fase = self
		add_child(fauna)


func _ao_clarao(direcao: Vector3, forca: float) -> void:
	if forca > _clarao:
		_clarao = forca
		_ceu.set_shader_parameter("clarao_dir", direcao)


func _physics_process(delta: float) -> void:
	super(delta)
	ModelosGlacialis.depurar_chefe(self, delta)
	_clarao = maxf(0.0, _clarao - delta * 1.6)
	_ceu.set_shader_parameter("clarao", _clarao)
	# luz das cavernas: escurece o sol e o céu dentro, cristais assumem a cena
	var dentro := 0.0
	for c in CAVERNAS:
		dentro = maxf(dentro, smoothstep(float(c[0]) - 40.0, float(c[0]) + 30.0, distancia) * (1.0 - smoothstep(float(c[1]) - 30.0, float(c[1]) + 40.0, distancia)))
	_caverna_k = lerpf(_caverna_k, dentro, 1.0 - exp(-2.5 * delta))
	sol.light_energy = _sol_base * (1.0 - _caverna_k * 0.82)
	ambiente.ambient_light_energy = _amb_base * (1.0 - _caverna_k * 0.35)
	ambiente.fog_light_color = Color(0.28, 0.38, 0.5).lerp(Color(0.06, 0.16, 0.26), _caverna_k)
	ambiente.volumetric_fog_albedo = Color(0.85, 0.92, 1.0).lerp(Color(0.4, 0.75, 1.0), _caverna_k)
	_ceu.set_shader_parameter("caverna", _caverna_k)
	if _batalha:
		_batalha.visible = _caverna_k < 0.95
	if _neve:
		_neve.amount_ratio = 1.0 - _caverna_k * 0.6


func _na_caverna(d: float, margem: float = 0.0) -> bool:
	for c in CAVERNAS:
		if d > float(c[0]) - margem and d < float(c[1]) + margem:
			return true
	return false


# =============================================================================
#  LINHA DO TEMPO
# =============================================================================
func _radio(d: float, titulo: String, texto: String, dur: float = 9.0) -> void:
	_ev(d, _transmitir.bind(titulo, texto, dur))


func _transmitir(titulo: String, texto: String, dur: float) -> void:
	Game.sfx.tocar("alerta", -14.0, 0.0)
	hud.transmissao(Game.txt(titulo), Game.txt(texto), dur)


func _criar_eventos() -> void:
	_texto(60.0, "Siga o rio congelado pelo Cânion de Gelo", UI.COR_PRIMARIA)
	_onda(150.0, "morcego_gelo", "v", 5)
	_onda(260.0, "morcego_gelo", "linha", 6, {"y": 3.0})
	_radio(330.0, "CAPITÃ SALAZAR — 7ª ESQUADRA DA TEG",
			"Tenente {NOME}? Aqui é a Capitã Salazar, da 7ª Esquadra. Fomos abatidos há semanas e resistimos nos destroços do cânion. A Armada usa a serpente Bórea para manter os Glaciais congelados nas cavernas. Quebre os blocos de gelo!", 12.0)
	_capsula_ev(420.0, -5.0, 2.0)
	_onda(470.0, "torre_gelo", "torres", 4)
	_aneis_ev(540.0, 5)
	_texto(610.0, "Entrando nas Cavernas do Gelo Eterno", Color(0.6, 0.9, 1.0))
	_onda(680.0, "estilhaco_gelo", "minas", 9)
	_capsula_ev(760.0, 6.0, 0.0)
	_onda(800.0, "morcego_gelo", "circulo", 8)
	_item_ev(880.0, "laser", 0.0, 2.0)
	_onda(930.0, "serpe_gelo", "kamikaze", 3)
	_capsula_ev(1000.0, -4.0, -2.0)
	_texto(1080.0, "Céu aberto: a Armada Suprema domina a tempestade", UI.COR_PERIGO)
	_onda(1130.0, "caca", "escolta", 3)
	_onda(1250.0, "golem_gelo", "andadores", 3)
	_capsula_ev(1300.0, 4.0, 3.0)
	_onda(1360.0, "drone", "v", 7)
	_radio(1420.0, "CAPITÃ SALAZAR — 7ª ESQUADRA DA TEG",
			"Caças da Armada em cima da gente! {NOME}, abra caminho e as nossas baterias te cobrem do chão. Os Glaciais presos nas cavernas são a nossa única chance de virar esta guerra.", 10.0)
	_onda(1480.0, "morcego_gelo", "cruzar", 6, {"lado": 1.0})
	_item_ev(1540.0, "escudo", 0.0, 0.0)
	_onda(1580.0, "serpe_gelo", "kamikaze", 4)
	_capsula_ev(1640.0, -6.0, 1.0)
	_texto(1680.0, "Cavernas de cristal à frente", Color(0.6, 0.9, 1.0))
	_onda(1760.0, "estilhaco_gelo", "minas", 12)
	_onda(1840.0, "torre_gelo", "torres", 5)
	_capsula_ev(1900.0, 5.0, -1.0)
	_onda(1960.0, "morcego_gelo", "coluna", 6, {"x": -4.0})
	_aneis_ev(2040.0, 6)
	_capsula_ev(2120.0, -3.0, 4.0)
	_onda(2200.0, "robo", "andadores", 3)
	_radio(2260.0, "SINAL FRACO — FREQUÊNCIA DO ESQUADRÃO CORVO",
			"...{NOME}... é [o|a] {ALA}... se estiver ouvindo... não confie no silêncio da Armada... eles levam os prisioneiros para a f... [SINAL PERDIDO]", 9.0)
	_onda(2330.0, "sentinela", "escolta", 3, {"y": 2.0})
	_onda(2440.0, "morcego_gelo", "v", 9)
	_item_ev(2500.0, "bomba", -3.0, 2.0)
	_capsula_ev(2560.0, 3.0, 2.0)
	_onda(2600.0, "golem_gelo", "andadores", 4)
	_onda(2700.0, "caca", "escolta", 4, {"duracao": 11.0})
	_capsula_ev(2780.0, -5.0, -1.0)
	_texto(2860.0, "Galerias profundas: cuidado com as colunas!", Color(0.6, 0.9, 1.0))
	_onda(2940.0, "serpe_gelo", "kamikaze", 4)
	_onda(3040.0, "estilhaco_gelo", "minas", 14)
	_capsula_ev(3100.0, 6.0, 3.0)
	_item_ev(3160.0, "laser", 0.0, 0.0)
	_onda(3200.0, "morcego_gelo", "circulo", 10)
	_capsula_ev(3300.0, -6.0, 0.0)
	_radio(3420.0, "CAPITÃ SALAZAR — 7ª ESQUADRA DA TEG",
			"Bórea acordou, {NOME}! A serpente usa a coroa dos Imperadores Supremos: a gema na testa dela controla o frio do planeta. Quebre os cristais do corpo para derrubar o escudo e mire na coroa!", 12.0)
	_onda(3480.0, "drone", "linha", 8)
	_onda(3560.0, "torre_gelo", "torres", 6)
	_aneis_ev(3640.0, 7)
	_onda(3720.0, "sentinela", "escolta", 4)
	_capsula_ev(3780.0, 4.0, -2.0)
	_capsula_ev(3820.0, -4.0, 3.0)
	_onda(3860.0, "golem_gelo", "andadores", 4)
	_onda(3980.0, "estilhaco_gelo", "minas", 12)
	_onda(4060.0, "serpe_gelo", "kamikaze", 5)
	_texto(4280.0, "A tempestade se fecha... algo enorme se move no gelo", UI.COR_PERIGO)
	_onda(4320.0, "morcego_gelo", "v", 11, {"y": 3.0})
	_ev(4400.0, _rugido)
	_item_ev(4460.0, "escudo", 0.0, 0.0)
	_item_ev(4500.0, "bomba", 3.0, 2.0)


func _rugido() -> void:
	Game.sfx.tocar("braam", -2.0, 0.0)
	tremer(0.8)
	_clarao = 0.8
	_ceu.set_shader_parameter("clarao_dir", Vector3(0, 0.3, -1).normalized())


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "borea"
	return c


# =============================================================================
#  CENÁRIO
# =============================================================================
func _malha(nome: String) -> Mesh:
	return ModelosGlacialis.malha(nome)


## MultiMesh de uma peça do .glb (todos os campos dela com os seus materiais).
func _multi_peca(raiz: Node3D, peca: String, transforms: Array, mapa: Dictionary, sombra: bool = false, alcance: float = 420.0) -> void:
	if transforms.is_empty():
		return
	var h := ModelosGlacialis.hd()
	var p := peca + "__"
	for nome in h:
		var s := String(nome)
		if s.begins_with(p):
			var campo := s.substr(p.length())
			var mat: Material = ModelosGlacialis.material(str(mapa.get(campo, campo)))
			var mm := multimesh(raiz, h[nome], mat, transforms, [], sombra and campo != "luz")
			mm.visibility_range_end = alcance
			mm.visibility_range_end_margin = alcance * 0.15
			mm.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	if fauna != null:
		fauna.gerar_trecho(raiz, indice, z0, z1)
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var d := -z0
	var caverna := _na_caverna(d + 25.0)
	var zm := (z0 + z1) * 0.5
	# --- seracs e blocos partidos pelas encostas e na beira do rio
	var blocos := [[], [], []]
	for i in int(26 * dens) + 6:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(20.0, 120.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		var s := r.randf_range(2.5, 9.0) * (1.0 + maxf(absf(x) - 40.0, 0.0) / 60.0)
		var b := Basis.from_euler(Vector3(r.randf_range(-0.3, 0.3), r.randf() * TAU, r.randf_range(-0.3, 0.3))) * Basis.from_scale(Vector3(s, s * r.randf_range(0.8, 1.6), s))
		var vb := r.randi() % 3
		# decorativos: perto do rio só 1 em 3, juntos em montes (abre as
		# linhas de visada); nas encostas altas, 1 em 2 (sorteio intacto)
		if i % (3 if absf(x) < 75.0 else 2) != 0:
			continue
		if absf(x) < 75.0:
			var monte := (indice * 7 + int(i / 3.0)) % 4
			x = lerpf(x, lado * (30.0 + float(monte) * 11.0), 0.6)
			z = lerpf(z, lerpf(z0, z1, 0.2 + 0.6 * float(monte % 2)), 0.75)
			chao = terreno.altura(x, z)
		if fauna != null and fauna.sem_obstaculo(x, z):
			continue     # clareira da manada / caminho do colosso
		(blocos[vb] as Array).append(Transform3D(b, Vector3(x, chao + s * 0.35, z)))
	for v in 3:
		_multi_peca(raiz, "bloco%d" % v, blocos[v], {"gelo": "gelo_cenario"}, false, 460.0)
	# --- drusas de cristal (mais e mais acesas nas cavernas)
	var drusas := [[], []]
	for i in int((22 if caverna else 8) * dens) + 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(14.0, 70.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		if chao < NIVEL_RIO + 0.2:
			chao = NIVEL_RIO
		var s := r.randf_range(1.5, 5.0)
		var b := Basis.from_euler(Vector3(r.randf_range(-0.35, 0.35), r.randf() * TAU, r.randf_range(-0.35, 0.35))) * Basis.from_scale(Vector3.ONE * s)
		(drusas[r.randi() % 2] as Array).append(Transform3D(b, Vector3(x, chao + s * 0.15, z)))
	for v in 2:
		_multi_peca(raiz, "cristal%d" % v, drusas[v], {"cristal": "cristal_brilho" if caverna else "cristal", "gelo": "gelo_cenario"}, false, 300.0)
	# --- cachoeiras congeladas gigantes nos paredões (céu aberto)
	if not caverna and indice % 3 == 1:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(62.0, 72.0)
		var z := zm + r.randf_range(-15.0, 15.0)
		var s := r.randf_range(1.0, 1.35)
		var vis := Node3D.new()
		ModelosGlacialis.encaixar(vis, "cachoeira", {"gelo": "gelo_gigante"}, true)
		vis.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 * lado) * Basis.from_scale(Vector3.ONE * s), Vector3(x, terreno.altura(x * 0.82, z) - 3.0, z))
		raiz.add_child(vis)
	# --- ponte natural de gelo cruzando o cânion bem alto
	if not caverna and indice % 7 == 3:
		var vis := Node3D.new()
		ModelosGlacialis.encaixar(vis, "arco", {"gelo": "gelo_gigante"}, true)
		vis.position = Vector3(r.randf_range(-6.0, 6.0), altura_trilho + limite_y_max + r.randf_range(14.0, 26.0), zm)
		vis.rotation.y = r.randf_range(-0.25, 0.25)
		raiz.add_child(vis)
	# --- torres de perfuração da Legião, congeladas
	if indice % 6 == 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(30.0, 46.0)
		var vis := _ruina()
		vis.position = Vector3(x, terreno.altura(x, zm) - 1.0, zm)
		vis.rotation = Vector3(r.randf_range(-0.06, 0.06), r.randf() * TAU, r.randf_range(-0.08, 0.08))
		raiz.add_child(vis)
	# --- destroços de naves abatidas presos no gelo (marcas da guerra)
	if not caverna and indice % 4 == 0:
		_destroco(raiz, r, (-1.0 if r.randf() < 0.5 else 1.0) * r.randf_range(18.0, 44.0), zm + r.randf_range(-18.0, 18.0))
	# --- caverna: teto facetado, pingentes, colunas
	if _na_caverna(d, 0.0) or _na_caverna(d - TAM_TRECHO, 0.0):
		_teto(raiz, z0, z1, r)
	# --- obstáculos no caminho
	if not trecho_livre_para_obstaculos(z0):
		return
	var sorteio := r.randf()
	if caverna:
		if sorteio < 0.35:
			_coluna_no_caminho(raiz, r, r.randf_range(-11.0, 11.0), zm)
		elif sorteio < 0.5:
			_coluna_no_caminho(raiz, r, -9.0, z0 - 12.0)
			_coluna_no_caminho(raiz, r, 9.0, z0 - 38.0)
		elif sorteio < 0.68:
			_pingentes_no_caminho(raiz, r, zm)
	else:
		if sorteio < 0.2:
			_serac_no_caminho(raiz, r, r.randf_range(-12.0, 12.0), zm)
		elif sorteio < 0.28 and d > 900.0:
			_ponte_baixa(raiz, r, zm)
		elif sorteio < 0.38:
			_serac_no_caminho(raiz, r, -10.0, z0 - 8.0)
			_serac_no_caminho(raiz, r, 9.0, z0 - 34.0)


## A bomba também assusta (e fere) os bichos por perto.
func explodir_bomba(pos: Vector3) -> void:
	super(pos)
	if fauna != null:
		fauna.explosao(pos)


## Teto da caverna: abóbada de gelo partido (faces chapadas) que desce até
## enterrar nos paredões, com cachos de pingentes pendurados.
func _teto(raiz: Node3D, z0: float, z1: float, r: RandomNumberGenerator) -> void:
	var d0 := -z0
	var x_max := 96.0
	var nx := 24
	var nz := 6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = []
	for iz in nz + 1:
		var linha: Array = []
		var z := lerpf(z0, z1, float(iz) / nz)
		for ix in nx + 1:
			var u := float(ix) / nx * 2.0 - 1.0
			var x := u * x_max + sin(z * 0.004) * -24.0
			linha.append(Vector3(x, _altura_teto(x, z), z))
		pts.append(linha)
	for iz in nz:
		for ix in nx:
			var a: Vector3 = pts[iz][ix]
			var b: Vector3 = pts[iz][ix + 1]
			var c: Vector3 = pts[iz + 1][ix]
			var e: Vector3 = pts[iz + 1][ix + 1]
			for tri in [[a, c, b], [b, c, e]]:
				# o Godot considera frente a face em sentido horário: visto de
				# baixo, o produto vetorial (anti-horário) precisa apontar para cima
				var n := ((tri[1] as Vector3) - (tri[0] as Vector3)).cross((tri[2] as Vector3) - (tri[0] as Vector3)).normalized()
				if n.y < 0.0:
					n = -n
					tri = [tri[0], tri[2], tri[1]]
				n = -n
				for v in tri:
					st.set_normal(n)
					var ao := clampf(0.55 + ((v as Vector3).y - TETO_CAVERNA) * 0.05, 0.25, 1.0)
					st.set_color(Color(ao, 0.5 + n.y * -0.15, 0.0))
					st.add_vertex(v)
	# boca da caverna: parede de gelo acima da entrada
	for c in CAVERNAS:
		var ze := -float(c[0])
		if ze <= z0 and ze > z1:
			for ix in nx:
				var xa := (float(ix) / nx * 2.0 - 1.0) * x_max
				var xb := (float(ix + 1) / nx * 2.0 - 1.0) * x_max
				var ya := _altura_teto(xa, ze)
				var yb := _altura_teto(xb, ze)
				var j1 := r.randf_range(-2.0, 2.0)
				var q0 := Vector3(xa, ya, ze)
				var q1 := Vector3(xb, yb, ze)
				var q2 := Vector3(xb, yb + 60.0, ze + j1)
				var q3 := Vector3(xa, ya + 60.0, ze + j1)
				for tri in [[q0, q2, q1], [q0, q3, q2]]:
					for v in tri:
						st.set_normal(Vector3(0, 0, 1))
						st.set_color(Color(0.8, 0.55, 0.0))
						st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat_teto
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	raiz.add_child(mi)
	# pingentes pendurados (MultiMesh) e luz fria de cristal
	var ping := [[], []]
	for i in int(40 * Game.densidade()) + 8:
		var x := r.randf_range(-70.0, 70.0)
		var z := r.randf_range(z1, z0)
		var y := _altura_teto(x, z)
		var s := r.randf_range(3.0, 10.0)
		if absf(x) < 18.0:
			s = minf(s, maxf(y - (altura_trilho + limite_y_max + 2.0), 1.0))
		var b := Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(s * 0.6, s, s * 0.6))
		(ping[r.randi() % 2] as Array).append(Transform3D(b, Vector3(x, y + 0.5, z)))
	for v in 2:
		_multi_peca(raiz, "pingente%d" % v, ping[v], {"gelo": "cristal"}, false, 320.0)
	# colunas nas laterais
	var cols: Array = []
	for i in 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(22.0, 42.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		var alt := _altura_teto(x, z) - chao
		cols.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(r.randf_range(0.7, 1.1), alt / 36.0 + 0.1, r.randf_range(0.7, 1.1))), Vector3(x, chao - 1.0, z)))
	_multi_peca(raiz, "coluna", cols, {"gelo": "gelo_gigante"})
	if -z0 > 0.0 and int(-z0 / TAM_TRECHO) % 2 == 0 and Game.qualidade() >= 1:
		var luz := OmniLight3D.new()
		luz.light_color = Color(0.4, 0.8, 1.0)
		luz.light_energy = 2.2
		luz.omni_range = 46.0
		luz.shadow_enabled = false
		luz.position = Vector3(r.randf_range(-20.0, 20.0), NIVEL_RIO + 4.0, (z0 + z1) * 0.5)
		raiz.add_child(luz)


func _altura_teto(x: float, z: float) -> float:
	var xc := x + sin(z * 0.004) * 24.0
	var u := absf(xc) / 70.0
	var y := TETO_CAVERNA + 4.0 - u * u * 26.0
	y += sin(x * 0.21 + z * 0.13) * 1.6 + sin(x * 0.07 - z * 0.19 + 1.3) * 2.4 + sin(z * 0.41 + x * 0.05) * 0.9
	# cristas penduradas (dobras de gelo) que descem do teto
	y -= maxf(0.0, sin(x * 0.11 + sin(z * 0.05) * 2.0)) * 3.5
	return y


func _ruina() -> Node3D:
	var vis := Node3D.new()
	ModelosGlacialis.encaixar(vis, "ruina", {"gelo": "gelo_crosta", "metal": "metal", "escuro": "escuro", "luz": "alerta"}, true)
	return vis


## Destroço de nave abatida meio enterrado no gelo; os mais recentes ainda
## queimam e soltam fumaça, com sinalizadores da resistência da TEG.
func _destroco(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var vis := Node3D.new()
	var peca := "destroco_casco" if r.randf() < 0.6 else "destroco_asa"
	ModelosGlacialis.encaixar(vis, peca, {"metal": "metal_destroco", "escuro": "escuro", "gelo": "gelo_crosta", "luz": "alerta"}, true)
	var s := r.randf_range(0.9, 1.3)
	vis.transform = Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3.ONE * s), Vector3(x, terreno.altura(x, z) - 0.6, z))
	raiz.add_child(vis)
	if r.randf() < 0.45:
		var fogo := MeshInstance3D.new()
		fogo.mesh = Modelos.quad()
		fogo.material_override = ModelosGlacialis.mat_halo(Color(1.0, 0.5, 0.15), 2.2)
		fogo.scale = Vector3.ONE * 6.0
		fogo.position = vis.position + Vector3(0, 2.5, 0)
		fogo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		raiz.add_child(fogo)
		var fumaca := Efeitos.ambiente_particulas(Color(0.2, 0.2, 0.22, 0.5), 30, Vector3(2, 1, 2), 7.0, Vector3(-2.0, 4.0, 0), false)
		fumaca.lifetime = 5.0
		fumaca.position = vis.position + Vector3(0, 3.0, 0)
		raiz.add_child(fumaca)
	else:
		# sinalizador da TEG piscando na neve
		var sinal := MeshInstance3D.new()
		sinal.mesh = Modelos.quad()
		sinal.material_override = ModelosGlacialis.mat_halo(Color(1.0, 0.2, 0.15), 2.5)
		sinal.scale = Vector3.ONE * 2.2
		sinal.position = vis.position + Vector3(r.randf_range(-6.0, 6.0), 2.0, r.randf_range(-6.0, 6.0))
		sinal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		raiz.add_child(sinal)
		var tw := sinal.create_tween().set_loops()
		tw.tween_callback(sinal.set_visible.bind(false)).set_delay(0.6)
		tw.tween_callback(sinal.set_visible.bind(true)).set_delay(0.25)


## Coluna de gelo do chão ao teto, no meio do caminho (indestrutível).
func _coluna_no_caminho(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var chao := minf(terreno.altura(x, z), NIVEL_RIO)
	var alt := _altura_teto(x, z) - chao
	var vis := Node3D.new()
	var e := Node3D.new()
	e.scale = Vector3(0.55, alt / 36.0 + 0.08, 0.55)
	e.rotation.y = r.randf() * TAU
	vis.add_child(e)
	ModelosGlacialis.encaixar(e, "coluna", {"gelo": "gelo_gigante"}, true)
	criar_obstaculo(Vector3(x, chao - 1.0, z), vis, [Obstaculo.cilindro(2.6, alt + 2.0, Vector3(0, alt * 0.5, 0))], raiz, -1.0, 24.0)


## Cacho de pingentes gigantes pendurado no caminho (quebra a tiros).
func _pingentes_no_caminho(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	for i in r.randi_range(3, 5):
		var x := r.randf_range(-13.0, 13.0)
		var zz := z + r.randf_range(-10.0, 10.0)
		var topo := _altura_teto(x, zz)
		var comp := topo - (altura_trilho + r.randf_range(-3.0, 4.0))
		var vis := Node3D.new()
		var e := Node3D.new()
		e.scale = Vector3(comp * 0.3, comp, comp * 0.3)
		vis.add_child(e)
		ModelosGlacialis.encaixar(e, "pingente%d" % (i % 2), {"gelo": "cristal"}, false)
		var o := criar_obstaculo(Vector3(x, topo, zz), vis, [Obstaculo.cilindro(comp * 0.09, comp * 0.85, Vector3(0, -comp * 0.45, 0))], raiz, 3.0, 16.0)
		o.pontos = 40


## Serac (bloco de gelo gigante) saindo do rio até o corredor de voo.
func _serac_no_caminho(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var chao := NIVEL_RIO
	var alt := altura_trilho + r.randf_range(-2.0, 4.0) - chao
	var s := r.randf_range(4.5, 6.5)
	var vis := Node3D.new()
	var e := Node3D.new()
	e.scale = Vector3(s, alt / 1.8, s)
	e.rotation.y = r.randf() * TAU
	e.position.y = alt * 0.42
	vis.add_child(e)
	ModelosGlacialis.encaixar(e, "bloco%d" % (r.randi() % 3), {"gelo": "gelo_cenario"}, true)
	var o := criar_obstaculo(Vector3(x, chao, z), vis, [Obstaculo.cilindro(s * 0.75, alt + 1.0, Vector3(0, alt * 0.5, 0))], raiz, 14.0, 22.0)
	o.pontos = 120


## Ponte de gelo baixa: passe por baixo do tabuleiro.
func _ponte_baixa(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var vis := Node3D.new()
	ModelosGlacialis.encaixar(vis, "arco", {"gelo": "gelo_gigante"}, true)
	var y := altura_trilho + r.randf_range(1.0, 3.0)
	criar_obstaculo(Vector3(0, y, z), vis, [Obstaculo.caixa(Vector3(120.0, 6.0, 10.0), Vector3(0, 2.0, 0))], raiz, -1.0, 26.0)


func _exit_tree() -> void:
	if Game.args.has("depurar"):
		print("DEPURAR glacialis d=%.0f estado=%s chefe=%s nos=%d" % [distancia, estado, str(chefe != null and is_instance_valid(chefe)), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])

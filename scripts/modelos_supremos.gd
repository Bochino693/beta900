class_name ModelosSupremos
extends RefCounted
## =============================================================================
##  GALÁXIA X — Ato III: tudo o que pertence aos Imperadores Supremos.
##
##  Malhas esculpidas por ferramentas/esculpir/supremos.py em
##  res://modelos3d/supremos.glb ("<modelo>_<peça>__<campo>", já nas
##  coordenadas de cada pivô; frente = -Z, cima = +Y). Ônix, ouro, rubi e
##  âmbar, a mesma família visual da Armada Suprema.
##
##    ModelosSupremos.criar("guarda_imperial")   -> inimigos da Guarda Imperial
##    ModelosSupremos.chefe("arauto" / "trono")  -> chefes (com CHEFES abaixo)
##    ModelosSupremos.prisao("zenite")           -> cela com prisioneiros
##    ModelosSupremos.pecas("cid_torre_a")       -> [[malha, material]] p/ MultiMesh
##    ModelosSupremos.berco_ala()                -> berço de estase da ala
##    ModelosSupremos.ceu_galaxia_x({...})       -> céu com o núcleo da Galáxia X
##  Shaders próprios ficam nas constantes SHADER_* (céu, túnel, campo, feixe).
## =============================================================================

const GLB := "res://modelos3d/supremos.glb"

const RUBI := Color(1.0, 0.13, 0.08)
const AMBAR := Color(1.0, 0.55, 0.14)
const OURO := Color(1.0, 0.74, 0.3)
const COR_FEIXE := Color(1.0, 0.66, 0.25)

# Posições (iguais às de supremos.py)
const ARAUTO_OMBRO := Vector3(5.9, 5.6, 0.6)
const ARAUTO_ROSTO := Vector3(0.0, 9.0, -1.9)
const ARAUTO_NUCLEO := Vector3(0.0, 9.0, -1.2)
const ARAUTO_ESCUDO := Vector3(0.0, 9.0, -1.75)
const TRONO_C := Vector3(0.0, 2.4, 1.5)
const TRONO_L := Vector3(7.8, 1.2, 3.0)
const TRONO_COROA := Vector3(0.0, 12.5, -0.5)

## Os povos de Ártemis nas prisões de Zênite (cor da silhueta).
const POVOS := [
	["Nerídios", Color(0.2, 0.85, 1.0)], ["Verdanos", Color(0.4, 1.0, 0.35)], ["Ferrenses", Color(0.75, 0.8, 0.95)],
	["Ígneos", Color(1.0, 0.45, 0.12)], ["Glaciais", Color(0.65, 0.92, 1.0)], ["Arenários", Color(1.0, 0.78, 0.38)],
	["Cristalinos", Color(0.8, 0.5, 1.0)],
]

## Chefes do Ato III (lidos por Modelos.config_chefe).
const CHEFES := {
	"arauto": {
		"ataques": ["clarim", "leque", "aureola", "lacaios", "fanfarra", "rajada", "clarim", "anel", "aureola"],
		"lacaio": ["lanca_imperial", "guarda_imperial", "armada_caca"], "bala": "bola",
		"offset": Vector3(0, -5, -98), "entrada": Vector3(0, 60, -170), "escala": 1.4, "investida": 26.0,
		"corpo": [[5.2, Vector3(0, 1.5, 0.4)], [3.0, Vector3(0, -6.0, 0.8)], [2.6, Vector3(0, 9.3, 0.9)]],
	},
	"trono": {
		"ataques": ["decreto", "julgamento", "eclipse", "lacaios", "leque", "decreto", "eclipse", "julgamento", "rajada"],
		"lacaio": ["sentinela_imperial", "guarda_imperial"], "bala": "bola",
		"offset": Vector3(0, -8, -104), "entrada": Vector3(0, -80, -40), "escala": 1.7, "investida": 16.0,
		"corpo": [[8.5, Vector3(0, -8.5, 0)], [2.2, Vector3(0, 11.5, 2.7)]],
	},
}

static var _mats: Dictionary = {}
static var _shaders: Dictionary = {}
static var _feixe_malha: CylinderMesh = null


# =============================================================================
#  SHADERS
# =============================================================================
## Céu da Galáxia X: estamos dentro dela — a faixa do disco cruza o céu e o
## núcleo dourado, com braços violeta e nebulosas rubi, domina uma direção.
## horizonte > 0: atmosfera tênue de Zênite (brilho âmbar e chão escuro).
const SHADER_CEU := """
shader_type sky;
uniform vec3 dir_nucleo = vec3(0.0, 0.2, -1.0);
uniform vec3 normal_disco = vec3(0.12, 1.0, 0.2);
uniform float tam_nucleo = 0.32;
uniform float intensidade = 1.0;
uniform vec3 cor_nucleo : source_color = vec3(1.0, 0.8, 0.52);
uniform vec3 cor_bracos : source_color = vec3(0.62, 0.32, 1.0);
uniform vec3 cor_rubi : source_color = vec3(1.0, 0.22, 0.12);
uniform vec3 cor_fundo : source_color = vec3(0.006, 0.003, 0.012);
uniform float horizonte = 0.0;
uniform vec3 cor_horizonte : source_color = vec3(0.55, 0.25, 0.1);
uniform vec3 cor_chao : source_color = vec3(0.02, 0.012, 0.01);
float h13(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float ruido2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h12(i), h12(i + vec2(1.0, 0.0)), f.x), mix(h12(i + vec2(0.0, 1.0)), h12(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm2(vec2 p) {
	float s = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { s += a * ruido2(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return s;
}
float estrelas(vec3 d, float escala, float rar) {
	vec3 p = d * escala; vec3 id = floor(p); vec3 f = fract(p) - 0.5;
	float h = h13(id);
	if (h < rar) { return 0.0; }
	vec3 c = vec3(h13(id + 7.1), h13(id + 3.7), h13(id + 1.3)) - 0.5;
	float b = (h - rar) / (1.0 - rar);
	return (1.0 - smoothstep(0.0, 0.22, length(f - c * 0.6))) * (0.3 + b * b * 3.0);
}
void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 c = normalize(dir_nucleo);
	vec3 n = normalize(normal_disco - c * dot(normal_disco, c));
	vec3 b = cross(n, c);
	float x = dot(d, b); float y = dot(d, n); float z = dot(d, c);
	vec3 col = cor_fundo;
	float banda = exp(-y * y * 16.0);
	vec2 qb = vec2(atan(x, z) * 3.0, y * 9.0);
	float pb = fbm2(qb * 2.0);
	float poeira_b = smoothstep(0.5, 0.75, fbm2(qb * 5.0 + 3.1));
	col += mix(cor_bracos, cor_nucleo, 0.35) * banda * (0.14 + pb * 0.45) * (1.0 - poeira_b * 0.75) * intensidade;
	if (z > 0.02) {
		vec2 q = vec2(x, y) / z;
		vec2 p = vec2(q.x, q.y * 2.6) / tam_nucleo;
		float r = length(p);
		float a = atan(p.y, p.x);
		float espiral = sin(a * 2.0 - log(r + 0.05) * 4.2);
		float bracos = smoothstep(0.0, 1.0, espiral) * exp(-r * 0.5) * (0.45 + fbm2(p * 1.8 + vec2(a, r)));
		float poeira = smoothstep(0.55, 0.85, fbm2(p * 3.5)) * smoothstep(-0.2, 0.6, espiral) * exp(-r * 0.4);
		float bulbo = exp(-r * r * 0.9) * 3.0 + exp(-r * 1.6) * 1.2;
		col += cor_bracos * max(bracos - poeira * 0.8, 0.0) * 1.25 * intensidade;
		col += cor_rubi * smoothstep(0.62, 0.9, fbm2(p * 2.4 + 7.0)) * exp(-r * 0.6) * 0.9 * intensidade;
		col += cor_nucleo * bulbo * intensidade * (1.0 - poeira * 0.6);
		col += vec3(1.0, 0.96, 0.88) * exp(-r * r * 7.0) * 6.0 * intensidade;
	}
	float e = estrelas(d, 110.0, 0.9) + estrelas(d, 260.0, 0.85) * 0.7;
	col += vec3(1.0, 0.9, 0.8) * e * (0.5 + banda);
	if (horizonte > 0.0) {
		float hz = exp(-max(d.y, 0.0) * 6.0);
		col = mix(col, col * 0.55 + cor_horizonte, hz * horizonte * 0.85);
		col = mix(col, cor_chao, smoothstep(0.0, -0.1, d.y) * horizonte);
	}
	COLOR = col;
}
"""

## Paredes do túnel de dobra (cilindro em volta do trilho; eixo Y local).
## Ruído periódico no ângulo (sem emenda), riscas de luz e anéis que correm.
const SHADER_TUNEL := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor_a : source_color = vec3(0.55, 0.25, 1.0);
uniform vec3 cor_b : source_color = vec3(1.0, 0.7, 0.28);
uniform vec3 cor_c : source_color = vec3(1.0, 0.18, 0.12);
uniform float desloc = 0.0;
uniform float mistura = 0.3;
uniform float intensidade = 1.0;
uniform float opacidade = 0.95;
uniform float comprimento = 1800.0;
varying vec3 p_obj;
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float ruido_p(vec2 p, float per) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, per); float x1 = mod(i.x + 1.0, per);
	float a = h12(vec2(x0, i.y)); float b = h12(vec2(x1, i.y));
	float c = h12(vec2(x0, i.y + 1.0)); float d = h12(vec2(x1, i.y + 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm_p(vec2 p, float per) {
	float s = 0.0; float a = 0.5;
	for (int i = 0; i < 4; i++) { s += a * ruido_p(p, per); p = p * 2.0 + vec2(0.0, 7.7); per *= 2.0; a *= 0.5; }
	return s;
}
void vertex() { p_obj = VERTEX; }
void fragment() {
	float ang = atan(p_obj.x, p_obj.z) / 6.2832 + 0.5;
	float s = p_obj.y + desloc;
	float n1 = fbm_p(vec2(ang * 8.0, s * 0.008), 8.0);
	float n2 = fbm_p(vec2(ang * 16.0 + n1 * 3.0, s * 0.02), 16.0);
	float riscas = pow(ruido_p(vec2(ang * 96.0, s * 0.003), 96.0), 8.0);
	float aneis = pow(0.5 + 0.5 * sin(s * 0.045 + n1 * 5.0), 16.0);
	vec3 cor = mix(cor_a, cor_b, clamp(mistura + (n1 - 0.5) * 1.4, 0.0, 1.0));
	cor = mix(cor, cor_c, smoothstep(0.6, 0.8, n2) * 0.6);
	float bri = 0.05 + n1 * n1 * 0.9 + riscas * 4.0 + aneis * 0.7 + n2 * 0.15;
	float ponta = smoothstep(0.0, 0.22, 0.5 - abs(p_obj.y / comprimento));
	ALBEDO = cor * bri * intensidade;
	ALPHA = clamp(opacidade * (0.7 + bri), 0.0, 1.0) * ponta;
}
"""

## Véu do portal: redemoinho de luz dentro do anel (disco em QuadMesh).
const SHADER_VEU := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor_a : source_color = vec3(1.0, 0.7, 0.3);
uniform vec3 cor_b : source_color = vec3(0.5, 0.25, 1.0);
uniform float intensidade = 1.0;
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float ruido2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h12(i), h12(i + vec2(1.0, 0.0)), f.x), mix(h12(i + vec2(0.0, 1.0)), h12(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm2(vec2 p) {
	float s = 0.0; float a = 0.5;
	for (int i = 0; i < 4; i++) { s += a * ruido2(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return s;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) { discard; }
	float a = atan(p.y, p.x);
	float giro = 2.6 / (r + 0.25) + TIME * 1.1;
	vec2 q = mat2(vec2(cos(giro), sin(giro)), vec2(-sin(giro), cos(giro))) * p;
	float n = fbm2(q * 3.0 + 4.0);
	float espiral = sin(a * 5.0 + log(r + 0.02) * 9.0 - TIME * 3.0);
	float borda = smoothstep(0.72, 0.98, r);
	float centro = exp(-r * r * 7.0);
	vec3 c = mix(cor_b, cor_a, clamp(n * 1.3 - 0.1 + centro, 0.0, 1.0));
	float b = (0.2 + 0.8 * smoothstep(-0.3, 1.0, espiral)) * (0.3 + n) * (1.0 - r * 0.4) + borda * 1.4 + centro * 3.0;
	ALBEDO = c * b * intensidade * (1.0 - smoothstep(0.93, 1.0, r));
}
"""

## Campo de energia (cela-prisão, berço de estase): borda fresnel, grade e varredura.
const SHADER_CAMPO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(1.0, 0.18, 0.1);
uniform float intensidade = 1.0;
uniform float escala = 1.0;
varying vec3 p_obj;
void vertex() { p_obj = VERTEX / escala; }
void fragment() {
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.2);
	vec2 g = vec2(atan(p_obj.x, p_obj.z) * 3.0, p_obj.y * 2.2);
	vec2 f = abs(fract(g) - 0.5);
	float grade = smoothstep(0.43, 0.5, max(f.x, f.y));
	float varre = pow(abs(sin(p_obj.y * 1.4 - TIME * 1.8)), 18.0);
	float tremor = 0.85 + 0.15 * sin(TIME * 23.0 + p_obj.y * 4.0);
	ALBEDO = cor * (0.04 + fres * 1.1 + grade * 0.3 + varre * 0.7) * intensidade * tremor;
}
"""

## Campo de energia FACETADO (escudo do Arauto, gaiola da Coroa, cela, berço):
## a malha vem com coordenadas baricêntricas na cor do vértice, então cada
## faceta acende só nas arestas (rede de cristal), com enchimento fraco,
## borda fresnel, varredura subindo e tremor. "intensidade" é animável.
const SHADER_CAMPO_FACETADO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(1.0, 0.4, 0.15);
uniform float intensidade = 1.0;
uniform float aresta_px = 1.4;
uniform float enchimento = 0.05;
uniform float vel = 1.6;
varying vec3 bary;
varying vec3 p_obj;
void vertex() {
	bary = COLOR.rgb;
	p_obj = VERTEX;
}
void fragment() {
	vec3 d = fwidth(bary);
	vec3 a = smoothstep(vec3(0.0), d * aresta_px, bary);
	float aresta = 1.0 - min(min(a.x, a.y), a.z);
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0) * 0.5;
	float varre = pow(abs(sin(p_obj.y * 0.8 + p_obj.x * 0.25 - TIME * vel)), 12.0);
	float tremor = 0.88 + 0.12 * sin(TIME * 21.0 + p_obj.y * 3.0);
	float faceta = fract(sin(dot(floor(p_obj * 1.7), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	ALBEDO = cor * (enchimento * (0.6 + faceta * 0.8) + aresta * (0.5 + varre * 1.1) + fres * 0.35 + varre * 0.06)
			* intensidade * tremor;
}
"""

## Feixe de energia (cilindro ao longo de Y; UV.y ao longo do feixe).
const SHADER_FEIXE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(1.0, 0.7, 0.3);
uniform float intensidade = 1.0;
void fragment() {
	float f = abs(dot(NORMAL, VIEW));
	float nucleo = pow(f, 7.0);
	float halo = pow(f, 1.4);
	float ondas = 0.8 + 0.2 * sin(UV.y * 90.0 - TIME * 50.0);
	float pontas = smoothstep(0.0, 0.02, UV.y) * smoothstep(1.0, 0.9, UV.y);
	ALBEDO = (cor * halo * 0.9 + vec3(1.0, 0.95, 0.85) * nucleo * 1.6) * intensidade * ondas * pontas;
}
"""


## Piso de ônix de Zênite: lajes, juntas de ouro, linhas de rubi na avenida e o
## Abismo do Trono recortado (z < inicio_abismo e |x| < meia_abismo).
const ZENITE_AVENIDA := 30.0
const ZENITE_ABISMO := 72.0
const SHADER_CHAO := """
shader_type spatial;
render_mode cull_back;
uniform vec3 cor_pedra : source_color = vec3(0.03, 0.026, 0.03);
uniform vec3 cor_ouro : source_color = vec3(1.0, 0.72, 0.3);
uniform vec3 cor_rubi : source_color = vec3(1.0, 0.14, 0.07);
uniform vec3 cor_ambar : source_color = vec3(1.0, 0.55, 0.15);
uniform float meia_avenida = 30.0;
uniform float inicio_abismo = -1.0e9;
uniform float meia_abismo = 72.0;
varying vec3 pm;
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void vertex() { pm = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = pm.xz;
	if (pm.z < inicio_abismo && abs(p.x) < meia_abismo) { discard; }
	float dist = length(pm - CAMERA_POSITION_WORLD);
	float aa = clamp(dist / 900.0, 0.0, 1.0);
	vec2 g = p / 12.0; vec2 id = floor(g); vec2 f = fract(g);
	float var = h12(id);
	float borda = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float junta = (1.0 - smoothstep(0.0, 0.025 + aa * 0.05, borda)) * (1.0 - aa * 0.7);
	vec2 g4 = abs(fract(p / 48.0) - 0.5);
	float faixa = (1.0 - smoothstep(0.47, 0.49, max(g4.x, g4.y))) ;
	faixa = (1.0 - faixa) * (1.0 - aa * 0.6);
	vec3 base = cor_pedra * (0.6 + var * 0.8);
	float ouro = clamp(junta * 0.6 + faixa, 0.0, 1.0);
	float ax = abs(p.x);
	float linha = 1.0 - smoothstep(0.3, 0.6 + aa * 1.2, abs(ax - (meia_avenida - 1.5)));
	float pulso = pow(fract(p.y * 0.008 + TIME * 0.5), 10.0);
	float centro = (1.0 - smoothstep(0.15, 0.3 + aa, ax)) * step(0.5, fract(p.y / 14.0));
	float aro = (1.0 - smoothstep(0.0, 1.4 + aa * 2.0, abs(ax - meia_abismo))) * step(pm.z, inicio_abismo + 4.0);
	// grade mais sutil: juntas finas de ouro escurecido, só as faixas de 48 m brilham de leve
	ouro = clamp(junta * 0.22 + faixa * 0.55, 0.0, 1.0);
	vec3 emis = cor_rubi * linha * (0.6 + pulso * 2.2) + cor_ambar * centro * 0.45 + cor_ambar * aro * 2.2;
	ALBEDO = mix(base, cor_ouro * 0.55, ouro);
	METALLIC = mix(0.4, 1.0, ouro);
	ROUGHNESS = mix(0.14 + var * 0.2, 0.3, ouro);
	EMISSION = emis + cor_ouro * faixa * 0.012;
}
"""


static func shader(nome: String) -> Shader:
	if _shaders.has(nome):
		return _shaders[nome]
	var s := Shader.new()
	match nome:
		"ceu":
			s.code = SHADER_CEU
		"tunel":
			s.code = SHADER_TUNEL
		"veu":
			s.code = SHADER_VEU
		"campo":
			s.code = SHADER_CAMPO
		"campo_facetado":
			s.code = SHADER_CAMPO_FACETADO
		"feixe":
			s.code = SHADER_FEIXE
		_:
			push_error("ModelosSupremos: shader desconhecido " + nome)
	_shaders[nome] = s
	return s


static func material_shader(nome: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(nome)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


## Céu da Galáxia X (ver SHADER_CEU para os parâmetros).
static func ceu_galaxia_x(params: Dictionary = {}) -> Sky:
	var ceu := Sky.new()
	ceu.sky_material = material_shader("ceu", params)
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	return ceu


static func malha_feixe() -> CylinderMesh:
	if _feixe_malha == null:
		_feixe_malha = CylinderMesh.new()
		_feixe_malha.top_radius = 0.5
		_feixe_malha.bottom_radius = 0.5
		_feixe_malha.height = 1.0
		_feixe_malha.radial_segments = 12
		_feixe_malha.rings = 1
		_feixe_malha.cap_top = false
		_feixe_malha.cap_bottom = false
	return _feixe_malha


# =============================================================================
#  MATERIAIS
# =============================================================================
## Ônix polido. As linhas de painel NÃO brilham (emissao = 0): a forma vem da
## escultura (chanfros, vãos, camadas); a luz fica só nos acentos ("luz").
static func _casco(escala_painel: float, cor: Color = Color(0.055, 0.05, 0.06), emissao: float = 0.0,
		paineis: float = 0.14, metal: float = 0.8, rugos: float = 0.24, desgaste: float = 0.32) -> ShaderMaterial:
	return Modelos.shader_mat("casco", {"cor": cor, "cor_ventre": cor.darkened(0.3),
			"cor_metal": Color(0.55, 0.46, 0.34), "metal": metal, "rugos": rugos, "desgaste": desgaste, "sujeira": 0.4,
			"paineis": paineis, "escala_painel": escala_painel, "variacao": 0.06, "cor_emissao": RUBI,
			"emissao": emissao, "pulso": 0.0, "cor_borda": Color(1.0, 0.55, 0.3), "borda": 0.05})


## Materiais por campo. grupo: "nave" (inimigos), "chefe", "cid" (cidade).
static func mats(grupo: String = "nave") -> Dictionary:
	if _mats.has(grupo):
		return _mats[grupo]
	var painel := {"nave": 2.4, "chefe": 0.9, "cid": 0.5}.get(grupo, 2.0) as float
	var d := {
		"casco": _casco(painel, Color(0.06, 0.054, 0.064)),
		"escuro": _casco(painel, Color(0.016, 0.014, 0.018), 0.0, 0.0, 0.55, 0.5, 0.0),
		"aco": _casco(painel * 2.0, Color(0.2, 0.19, 0.2), 0.0, 0.0, 0.92, 0.34, 0.5),
		"ouro": Modelos.shader_mat("metal_nobre", {"cor": OURO, "emissao": 0.07, "patina_qtd": 0.0, "rugos": 0.2}),
		"garganta": _brilho(AMBAR, 3.0),
		"luz": _brilho(RUBI, 2.2 if grupo == "chefe" else 3.4),
		"luz_motor": _brilho(AMBAR, 5.0),
		"luz_ambar": _brilho(AMBAR, 3.5),
		"nucleo": _brilho(Color(1.0, 0.32, 0.14), 5.0),
		"acento": Modelos.mat(Color(0.45, 0.02, 0.03), 0.3, 0.12, RUBI, 0.9),
		"laca": _casco(painel, Color(0.2, 0.012, 0.02), 0.0, 0.0, 0.45, 0.2, 0.12),
		"janela": _brilho(Color(1.0, 0.6, 0.28), 1.0),
		"campo": material_shader("campo_facetado", {"cor": RUBI, "intensidade": 0.9}),
	}
	if grupo == "cid":
		d["luz"] = _brilho(RUBI, 2.6)
	_mats[grupo] = d
	return d


## Material de prisioneiro: silhueta escura com brilho da cor do povo.
static func mat_povo(cor: Color) -> StandardMaterial3D:
	var chave := "povo" + cor.to_html()
	if _mats.has(chave):
		return _mats[chave]
	var m := StandardMaterial3D.new()
	m.albedo_color = cor.darkened(0.7)
	m.roughness = 0.6
	m.emission_enabled = true
	m.emission = cor
	m.emission_energy_multiplier = 1.1
	m.rim_enabled = true
	m.rim = 0.8
	_mats[chave] = m
	return m


# =============================================================================
#  MONTAGEM
# =============================================================================
static func malhas() -> Dictionary:
	return Modelos.malhas_glb(GLB)


static func disponivel() -> bool:
	return malhas().has("guarda_corpo__casco")


## Encaixa no pivô todas as malhas "<prefixo>__<campo>".
static func encaixar(pai: Node3D, prefixo: String, m: Dictionary) -> Dictionary:
	var criados := {}
	var hd := malhas()
	var p := prefixo + "__"
	for nome in hd:
		var s := String(nome)
		if not s.begins_with(p):
			continue
		var campo := s.substr(p.length())
		var mi := MeshInstance3D.new()
		mi.mesh = hd[nome]
		mi.material_override = m.get(campo, m.get("casco"))
		mi.name = s
		if campo.begins_with("luz") or campo == "nucleo" or campo == "campo" or campo == "garganta":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pai.add_child(mi)
		criados[campo] = mi
	return criados


static func pivo(pai: Node3D, nome: String, pos: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = nome
	n.position = pos
	pai.add_child(n)
	return n


## Halo aditivo (leitura de longe): um cartaz voltado para a câmera com
## brilho radial que se apaga na borda (nada de bola). A escala do nó é o
## diâmetro, como antes (quem anima .scale continua funcionando).
static var _halo_malha: QuadMesh = null
static var _halo_tex: GradientTexture2D = null


static func halo(pai: Node3D, pos: Vector3, raio: float, cor: Color, energia: float = 1.4) -> MeshInstance3D:
	if _halo_malha == null:
		_halo_malha = QuadMesh.new()
		_halo_malha.size = Vector2.ONE
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.12, 0.4, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.62, 0.62, 0.62, 1), Color(0.14, 0.14, 0.14, 1), Color(0, 0, 0, 1)])
		_halo_tex = GradientTexture2D.new()
		_halo_tex.gradient = g
		_halo_tex.fill = GradientTexture2D.FILL_RADIAL
		_halo_tex.fill_from = Vector2(0.5, 0.5)
		_halo_tex.fill_to = Vector2(1.0, 0.5)
		_halo_tex.width = 128
		_halo_tex.height = 128
	var chave := "halo%s|%.2f" % [cor.to_html(), energia]
	var m: StandardMaterial3D = _mats.get(chave)
	if m == null:
		m = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.disable_receive_shadows = true
		m.disable_fog = true
		m.albedo_texture = _halo_tex
		var e := energia * 1.1
		m.albedo_color = Color(cor.r * e, cor.g * e, cor.b * e, 1.0)
		_mats[chave] = m
	var h := MeshInstance3D.new()
	h.mesh = _halo_malha
	h.material_override = m
	h.position = pos
	h.scale = Vector3.ONE * raio * 2.0
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(h)
	return h


## Malhas de uma peça (para MultiMesh): [[malha, material], ...].
static func pecas(prefixo: String, grupo: String = "cid") -> Array:
	var out: Array = []
	var hd := malhas()
	var m := mats(grupo)
	var p := prefixo + "__"
	for nome in hd:
		var s := String(nome)
		if s.begins_with(p):
			var campo := s.substr(p.length())
			out.append([hd[nome], m.get(campo, m["casco"])])
	return out


## Todas as peças de um prefixo como MultiMesh (cenário repetido, sem sombra).
static func multipecas(pai: Node3D, prefixo: String, transforms: Array, grupo: String = "cid", margem: float = 0.0) -> void:
	if transforms.is_empty():
		return
	for par in pecas(prefixo, grupo):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = par[0]
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = par[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = margem
		pai.add_child(mi)


# =============================================================================
#  INIMIGOS
# =============================================================================
static func criar(tipo: String) -> Node3D:
	if not disponivel():
		return null
	match tipo:
		"guarda_imperial":
			return _guarda()
		"sentinela_imperial":
			return _sentinela()
		"torreta_imperial":
			return _torreta()
		"lanca_imperial":
			return _lanca()
	if tipo.begins_with("vitrine_"):
		return _vitrine(tipo.substr(8))
	return null


static func _guarda() -> Node3D:
	var r := Node3D.new()
	r.name = "GuardaImperial"
	var m := mats("nave")
	for p in ["corpo", "asa_d", "asa_e"]:
		encaixar(r, "guarda_" + p, m)
	halo(r, Vector3(0, 0.35, -0.8), 0.32, RUBI, 0.7)
	for s: float in [-1.0, 1.0]:
		halo(r, Vector3(0.8 * s, -0.05, 2.25), 0.3, AMBAR, 1.2)
	return r


static func _sentinela() -> Node3D:
	var r := Node3D.new()
	r.name = "SentinelaImperial"
	var m := mats("nave")
	encaixar(r, "sentinela_corpo", m)
	var anel := pivo(r, "Anel")
	encaixar(anel, "sentinela_anel", m)
	halo(r, Vector3(0, 0, -0.55), 0.55, RUBI, 1.0)
	r.set_meta("anim_rotor_z", anel)
	return r


static func _torreta() -> Node3D:
	var r := Node3D.new()
	r.name = "TorretaImperial"
	var m := mats("nave")
	encaixar(r, "torreta_base", m)
	var cab := pivo(r, "Cabeca", Vector3(0, 2.6, 0))
	encaixar(cab, "torreta_cabeca", m)
	halo(cab, Vector3(0, 0.35, -0.6), 0.35, RUBI, 0.9)
	r.set_meta("cabeca", cab)
	r.set_meta("virar", false)
	r.set_meta("centro", Vector3(0, 2.4, 0))
	return r


static func _lanca() -> Node3D:
	var r := Node3D.new()
	r.name = "LancaImperial"
	encaixar(r, "lanca_corpo", mats("nave"))
	halo(r, Vector3(0, 0, 2.0), 0.4, AMBAR, 1.4)
	return r


## Vitrine de desenvolvimento: --vitrine=hd --script=res://scripts/modelos_supremos.gd --tipo=vitrine_arauto
## Várias tomadas numa execução só: --tomadas="dist,elev,angulo,ax,ay,az[,fov];..." --estudio=/pasta/prefixo
static func _vitrine(nome: String) -> Node3D:
	var m := _vitrine_modelo(nome)
	if m != null and Game.args.has("tomadas"):
		var e := Estudio.new()
		e.add_child(m)
		return e
	return m


class Estudio extends Node3D:
	func _ready() -> void:
		_rodar.call_deferred()

	func _rodar() -> void:
		await get_tree().create_timer(2.5).timeout
		var cam := get_viewport().get_camera_3d()
		var pref := str(Game.args.get("estudio", "user://estudio"))
		var i := 0
		for t in str(Game.args["tomadas"]).split(";", false):
			var v := t.split(",")
			var dist := float(v[0])
			var ang := deg_to_rad(float(v[2]))
			var alvo := Vector3(float(v[3]), float(v[4]), float(v[5]))
			if v.size() > 6:
				cam.fov = float(v[6])
			cam.global_position = alvo + Vector3(sin(ang) * dist, float(v[1]), -cos(ang) * dist)
			cam.look_at(alvo, Vector3.UP)
			for k in 8:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s_%d.png" % [pref, i])
			i += 1
		get_tree().quit()


static func _vitrine_modelo(nome: String) -> Node3D:
	match nome:
		"arauto", "trono":
			return chefe(nome)
		"cela":
			return prisao("zenite")
		"inimigos", "prisoes":
			var r := Node3D.new()
			var lista: Array = [["guarda_imperial", -9.0], ["sentinela_imperial", -3.0], ["torreta_imperial", 3.0],
					["lanca_imperial", 9.0]] if nome == "inimigos" else [["cela", -14.0], ["berco", 4.0], ["gerador", 20.0]]
			for item in lista:
				var n: Node3D
				match str(item[0]):
					"cela":
						n = prisao("zenite")
					"berco":
						n = berco_ala()
					"gerador":
						n = gerador()
					_:
						n = criar(str(item[0]))
				n.position.x = float(item[1])
				r.add_child(n)
			return r
		"berco":
			return berco_ala()
		"cid", "cid2", "portal":
			var r := Node3D.new()
			var lista: Array = {
				"cid": [["cid_torre_a", -24.0], ["cid_torre_b", -16.0], ["cid_torre_c", -8.0], ["cid_torre_d", 0.0],
					["cid_torre_e", 8.0], ["cid_obelisco", 14.0], ["cid_bloco", 22.0]],
				"cid2": [["cid_ponte", 0.0], ["cid_muralha", 30.0], ["cid_parede", -30.0]],
				"portal": [["portal_anel", -24.0], ["portal_destroco_a", -12.0], ["portal_destroco_b", 0.0]],
			}[nome]
			for item in lista:
				var pfx: String = item[0]
				var p := pivo(r, pfx, Vector3(float(item[1]), 0, 0))
				for par in pecas(pfx, "cid"):
					var mi := MeshInstance3D.new()
					mi.mesh = par[0]
					mi.material_override = par[1]
					p.add_child(mi)
			return r
	return null


# =============================================================================
#  PRISÃO (cela hexagonal com prisioneiros dos povos de Ártemis)
# =============================================================================
static func prisao(tema: String) -> Node3D:
	if tema != "zenite" or not disponivel():
		return null
	var r := VisPrisao.new()
	r.name = "CelaZenite"
	var corpo := pivo(r, "Corpo")
	corpo.scale = Vector3.ONE * 1.3
	var m := mats("nave").duplicate()
	m["campo"] = material_shader("campo_facetado", {"cor": RUBI, "intensidade": 0.75, "enchimento": 0.03})
	var criados := encaixar(corpo, "prisao_cela", m)
	if criados.has("luz"):
		r.luz = criados["luz"]
	var i0 := randi() % POVOS.size()
	var povos := [POVOS[i0], POVOS[(i0 + 1 + randi() % (POVOS.size() - 1)) % POVOS.size()]]
	var lugares := [[Vector3(0.42, -1.62, 0.15), "prisao_prisioneiro_a", 0.4], [Vector3(-0.45, -1.62, -0.25), "prisao_prisioneiro_b", -0.6],
			[Vector3(0.0, -1.62, -0.6), "prisao_prisioneiro_a", 2.6]]
	for k in (3 if randf() < 0.4 else 2):
		var l: Array = lugares[k]
		var fig := pivo(corpo, "Prisioneiro%d" % k, l[0])
		fig.rotation.y = PI + float(l[2])
		var cor: Color = povos[k % 2][1]
		encaixar(fig, str(l[1]), {"corpo": mat_povo(cor), "luz": Modelos.brilho(cor.lightened(0.4), 4.0)})
	halo(corpo, Vector3(0, 0, 0), 1.7, RUBI, 0.25)
	r.corpo = corpo
	return r


class VisPrisao extends Node3D:
	var corpo: Node3D
	var luz: MeshInstance3D
	var _t := 0.0

	func _ready() -> void:
		_t = randf() * 10.0

	func _physics_process(delta: float) -> void:
		_t += delta
		if corpo:
			corpo.position.y = sin(_t * 0.8) * 0.3
			corpo.rotation.y = _t * 0.25
		if luz:
			var f := fmod(_t, 1.4)
			luz.visible = f < 0.1 or (f > 0.25 and f < 0.35) or f > 0.7


## A cela se abre: os prisioneiros sobem brilhando e somem no céu.
static func libertar_prisioneiros(fase: Node3D, pos: Vector3) -> void:
	if fase == null or not fase.is_inside_tree() or not disponivel():
		return
	var raiz := Node3D.new()
	fase.add_child(raiz)
	raiz.global_position = pos
	for k in 4:
		var cor: Color = POVOS[randi() % POVOS.size()][1]
		var fig := pivo(raiz, "Livre%d" % k, Vector3(randf_range(-1.5, 1.5), -1.0, randf_range(-1.5, 1.5)))
		fig.rotation.y = randf() * TAU
		encaixar(fig, "prisao_prisioneiro_a", {"corpo": Modelos.brilho(cor, 2.2), "luz": Modelos.brilho(Color.WHITE, 4.0)})
		halo(fig, Vector3(0, 0.9, 0), 0.9, cor, 0.5)
		var tw := fig.create_tween()
		tw.tween_property(fig, "position", fig.position + Vector3(0, 3.0, 0), 1.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		tw.tween_property(fig, "position", fig.position + Vector3(randf_range(-8, 8), 70.0, randf_range(-6, 6)), 2.0).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var tw2 := raiz.create_tween()
	tw2.tween_interval(3.4)
	tw2.tween_callback(raiz.queue_free)


# =============================================================================
#  BERÇO DE ESTASE (a ala presa em Zênite)
# =============================================================================
## Berço com a nave TEG da ala dentro de um campo de estase. Metas: "nave",
## "campo", "bracos" (pivôs dos braços-garra), "geradores" (posições locais
## dos quatro geradores do campo, que a fase cria como obstáculos).
static func berco_ala() -> Node3D:
	var r := Node3D.new()
	r.name = "BercoEstase"
	if not disponivel():
		return r
	var m := mats("chefe")
	encaixar(r, "prisao_berco", m)
	var nave: Variant = Modelos.do_modulo("criar", "teg_caca")
	if not (nave is Node3D):
		nave = Modelos.criar("caca")
	var n := nave as Node3D
	n.name = "NaveAla"
	n.rotation = Vector3(0.12, 0.5, 0.18)
	r.add_child(n)
	# campo de estase facetado (icosaedro de arestas acesas; "intensidade" cai a cada gerador)
	var campo: MeshInstance3D = encaixar(r, "prisao_campo",
			{"campo": material_shader("campo_facetado", {"cor": RUBI, "intensidade": 1.0, "enchimento": 0.025})}).get("campo")
	halo(r, Vector3.ZERO, 3.6, RUBI, 0.3)
	r.set_meta("nave", n)
	r.set_meta("campo", campo)
	r.set_meta("geradores", [Vector3(8.0, -9.5, 3.0), Vector3(-8.0, -9.5, 3.0), Vector3(8.0, -9.5, -3.0), Vector3(-8.0, -9.5, -3.0)])
	return r


## Gerador do campo de estase (gema rubi num engaste com anel giratório).
static func gerador() -> Node3D:
	var r := Node3D.new()
	r.name = "GeradorEstase"
	if not disponivel():
		return r
	var m := mats("chefe").duplicate()
	m["nucleo"] = _brilho(Color(1.0, 0.3, 0.12), 1.8)
	var g := pivo(r, "Gema")
	g.scale = Vector3.ONE * 2.0
	encaixar(g, "arauto_gema", m)
	var anel := pivo(r, "Anel")
	anel.scale = Vector3.ONE * 1.3
	encaixar(anel, "sentinela_anel", mats("nave"))
	halo(r, Vector3.ZERO, 1.8, RUBI, 0.8)
	r.set_meta("anel", anel)
	return r


# =============================================================================
#  CHEFES
# =============================================================================
static func chefe(tipo: String) -> Node3D:
	if not disponivel():
		return null
	match tipo:
		"arauto":
			return _arauto()
		"trono":
			return _trono()
	return null


## Material próprio do núcleo (pulsa). A cor do vértice traz o brilho de
## cada faceta (gravado por supremos.py): a gema aparece lapidada, não lisa.
static func _mat_pulso(cor: Color, energia: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(cor.r * energia, cor.g * energia, cor.b * energia)
	return m


## Brilho lapidado compartilhado (luzes e gemas das peças esculpidas).
static func _brilho(cor: Color, energia: float) -> StandardMaterial3D:
	var chave := "bf%s|%.2f" % [cor.to_html(), energia]
	if not _mats.has(chave):
		_mats[chave] = _mat_pulso(cor, energia)
	return _mats[chave]


static func _arauto() -> Node3D:
	var r := VisArauto.new()
	r.name = "ArautoSupremo"
	var m := mats("chefe").duplicate()
	r.mat_nucleo = _mat_pulso(Color(1.0, 0.45, 0.15), 1.8)
	m["nucleo"] = r.mat_nucleo
	r.mat_garganta = _mat_pulso(AMBAR, 2.0)
	m["garganta"] = r.mat_garganta
	m["campo"] = material_shader("campo_facetado", {"cor": Color(1.0, 0.55, 0.2), "intensidade": 0.9, "enchimento": 0.02})
	encaixar(r, "arauto_casco", m)
	# auréola de 12 segmentos atrás da cabeça
	r.aureola = pivo(r, "Aureola", Vector3(0, 9.0, 3.0))
	for i in 12:
		var seg := pivo(r.aureola, "Seg%d" % i)
		seg.rotation.z = TAU * i / 12.0
		encaixar(seg, "arauto_halo", m)
		r.pontas.append(pivo(seg, "Ponta", Vector3(11.2, 0, 0)))
	# máscara em duas metades (abrem quando o Arauto fica furioso)
	for suf in ["d", "e"]:
		var lado := 1.0 if suf == "d" else -1.0
		var p := pivo(r, "Mascara_" + suf, ARAUTO_ROSTO)
		encaixar(p, "arauto_mascara_" + suf, m)
		r.mascara.append([p, lado])
	var nuc := pivo(r, "Nucleo", ARAUTO_NUCLEO)
	encaixar(nuc, "arauto_nucleo", m)
	r.brilho_nucleo = halo(nuc, Vector3(0, 0, -0.6), 2.0, Color(1.0, 0.45, 0.15), 0.6)
	# escudo: casca facetada justa sobre o rosto (vértices no pivô ESCUDO_ARAUTO);
	# o Chefe encolhe este nó até sumir quando os pontos fracos caem
	var pe := pivo(r, "Escudo", ARAUTO_ESCUDO)
	var escudo: MeshInstance3D = encaixar(pe, "arauto_escudo", m).get("campo")
	r.nucleo = nuc
	# asas, gemas e trombetas (pontos fracos)
	var fracos: Array = []
	for suf in ["d", "e"]:
		var lado := 1.0 if suf == "d" else -1.0
		var asa := pivo(r, "Asa_" + suf, Vector3(ARAUTO_OMBRO.x * lado, ARAUTO_OMBRO.y, ARAUTO_OMBRO.z))
		encaixar(asa, "arauto_asa_" + suf, m)
		r.asas.append([asa, lado])
		var gema := pivo(asa, "Gema_" + suf, Vector3(4.2 * lado, 0.2, -1.15))
		encaixar(gema, "arauto_gema", m)
		halo(gema, Vector3.ZERO, 0.9, RUBI, 0.7)
		fracos.append({"no": gema, "raio": 1.5, "hp": 24.0})
		var suporte := pivo(asa, "Trombeta_" + suf, Vector3(9.0 * lado, 2.0, -0.4))
		var sino := pivo(suporte, "Sino", Vector3(0, 0, -9.4))
		var tr := encaixar(sino, "arauto_trombeta_" + suf, m)
		for c in tr.values():
			(c as Node3D).position = Vector3(0, 0, 9.4)
		r.trombetas.append([suporte, sino, pivo(sino, "Boca", Vector3(0, 0, -1.5))])
		fracos.append({"no": sino, "raio": 2.4, "hp": 32.0})
	# motores traseiros
	for s: float in [-1.0, 1.0]:
		halo(r, Vector3(2.2 * s, 1.5, 4.5), 0.8, AMBAR, 1.0)
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": nuc, "raio": 2.3, "hp": 120.0})
	r.set_meta("escudo", escudo)
	return r


## O Arauto: trombetas que miram e disparam (clarim, fanfarra de feixes),
## auréola que gira e cospe anéis, máscara que se abre na fúria (olhar do núcleo).
class VisArauto extends Node3D:
	var mascara: Array = []        # [pivô, lado]
	var asas: Array = []           # [pivô, lado]
	var trombetas: Array = []      # [suporte, sino (ponto fraco), boca]
	var pontas: Array = []         # pontas dos raios da auréola
	var aureola: Node3D
	var nucleo: Node3D
	var brilho_nucleo: MeshInstance3D
	var mat_nucleo: StandardMaterial3D
	var mat_garganta: StandardMaterial3D
	var _t := 0.0
	var _abre := 0.0
	var _carga := 0.0
	var _pend: Array = []          # [segundos, Callable]
	var _furia_avisada := false

	func _depois(s: float, f: Callable) -> void:
		_pend.append([s, f])

	func _vivas() -> Array:
		var out: Array = []
		for t in trombetas:
			var sino := t[1] as Node3D
			if sino.scale.x > 0.6:
				out.append(t)
		return out

	func animar(c: Chefe, delta: float) -> void:
		_t += delta
		var furia := c.furioso
		if aureola:
			aureola.rotate_z(delta * (1.3 if furia else 0.3))
		for par in asas:
			var lado := float(par[1])
			var bate := sin(_t * 0.9) * 0.05 + (sin(_t * 3.2) * 0.1 if furia else 0.0)
			(par[0] as Node3D).rotation.z = lado * bate
		# trombetas miram no jogador
		var alvo := c.fase.jogador.global_position
		for t in _vivas():
			var sup := t[0] as Node3D
			var dir := (alvo - sup.global_position).normalized()
			if absf(dir.y) < 0.95:
				var q_alvo := Basis.looking_at(dir, Vector3.UP).get_rotation_quaternion()
				var q := sup.global_basis.get_rotation_quaternion().slerp(q_alvo, 1.0 - exp(-2.2 * delta))
				sup.global_basis = Basis(q)
		# máscara se abre na fúria
		_abre = move_toward(_abre, 1.0 if furia else 0.0, delta * 0.7)
		var k := smoothstep(0.0, 1.0, _abre)
		for par in mascara:
			var p := par[0] as Node3D
			var lado := float(par[1])
			p.position = ARAUTO_ROSTO + Vector3(lado * 1.7 * k, 0.4 * k, -0.7 * k)
			p.rotation.y = lado * 0.95 * k
		if furia and not _furia_avisada:
			_furia_avisada = true
			c.fase.hud.aviso("A MÁSCARA DO ARAUTO SE ABRIU!", UI.COR_PERIGO, 2.5)
			Efeitos.onda_choque(c.fase, nucleo.global_position, 26.0, Color(1.0, 0.6, 0.2))
		# brilho do núcleo e das gargantas
		_carga = maxf(0.0, _carga - delta * 0.8)
		var e := 1.7 + sin(_t * (6.0 if furia else 3.0)) * 0.5 + (1.6 if furia else 0.0)
		mat_nucleo.albedo_color = Color(1.0 * e, 0.45 * e, 0.15 * e)
		var g := 1.3 + _carga * 4.0
		mat_garganta.albedo_color = Color(1.0 * g, 0.55 * g, 0.14 * g)
		if nucleo:
			nucleo.rotation.z += delta * (2.0 if furia else 0.5)
		for i in range(_pend.size() - 1, -1, -1):
			_pend[i][0] = float(_pend[i][0]) - delta
			if float(_pend[i][0]) <= 0.0:
				var f: Callable = _pend[i][1]
				_pend.remove_at(i)
				if is_inside_tree() and not c.morto:
					f.call()

	func ataque(c: Chefe, nome: String) -> void:
		var vivas := _vivas()
		match nome:
			"clarim":
				if vivas.is_empty():
					_aureola(c, 2)
					return
				_carga = 1.0
				c.fase.hud.aviso_curto("O CLARIM DO ARAUTO!", UI.COR_PERIGO)
				Game.sfx.tocar("giro", -4.0, 0.0)
				for t in vivas:
					for k in (4 if c.furioso else 3):
						_depois(0.75 + k * 0.32, _salva.bind(c, t[2]))
			"fanfarra":
				if vivas.is_empty():
					_olhar(c)
					return
				_carga = 1.0
				c.fase.hud.aviso_curto("FANFARRA! SAIA DA FRENTE DOS FEIXES!", UI.COR_PERIGO)
				for i in vivas.size():
					var s := -1.0 if i % 2 == 0 else 1.0
					var b := vivas[i][2] as Node3D
					ModelosSupremos.feixe_varredura(c.fase, b, Vector3(15.0 * s, 7.0, 0.0), Vector3(-15.0 * s, -5.0, 0.0), COR_FEIXE, 2.3, 2.6)
			"aureola":
				_aureola(c, 2 if c.furioso else 1)
			"olhar":
				_olhar(c)
			_:
				_aureola(c, 1)

	func _salva(c: Chefe, boca: Node3D) -> void:
		if not is_instance_valid(boca) or not boca.is_inside_tree():
			return
		var o := boca.global_position
		var f := c.fase
		var alvo := f.jogador.global_position
		var dir := (alvo - o).normalized()
		var lado := dir.cross(Vector3.UP).normalized()
		for a in [-0.1, -0.05, 0.0, 0.05, 0.1]:
			f.projeteis.disparar_inimigo(o, dir.rotated(Vector3.UP, a) * 46.0 + lado * 0.0, 11.0, "bola")
		Efeitos.faisca(f, o, Color(1.0, 0.7, 0.3))
		Game.sfx.tocar("laser_inimigo", -5.0)

	func _aureola(c: Chefe, ondas: int) -> void:
		c.fase.hud.aviso_curto("A AURÉOLA DISPARA!", UI.COR_PERIGO)
		for w in ondas:
			_depois(0.2 + w * 0.9, _onda_aureola.bind(c))

	func _onda_aureola(c: Chefe) -> void:
		var f := c.fase
		var alvo := f.jogador.global_position
		for p in pontas:
			var o := (p as Node3D).global_position
			f.projeteis.disparar_inimigo(o, (alvo - o).normalized() * 30.0, 10.0, "bola")
		Game.sfx.tocar("laser_inimigo", -4.0)

	func _olhar(c: Chefe) -> void:
		if not c.furioso:
			_aureola(c, 1)
			return
		c.fase.hud.aviso_curto("O OLHAR DO ARAUTO!", UI.COR_PERIGO)
		Game.sfx.tocar("alerta", -6.0, 0.0)
		ModelosSupremos.feixe_varredura(c.fase, nucleo, Vector3(-13.0, 8.0, 0.0), Vector3(13.0, -6.0, 0.0), Color(1.0, 0.4, 0.15), 2.6, 3.4)
		_depois(1.6, func() -> void:
			ModelosSupremos.feixe_varredura(c.fase, nucleo, Vector3(13.0, 8.0, 0.0), Vector3(-13.0, -6.0, 0.0), Color(1.0, 0.4, 0.15), 2.6, 3.4)
		)


# -----------------------------------------------------------------------------
#  O TRONO SUPREMO
# -----------------------------------------------------------------------------
## Os três Imperadores Supremos. "x" = lado no modelo (+X aparece à esquerda
## de quem olha de frente). busto = id do ModelosPovos, se existir.
const IMPERADORES := [
	{"nome": "XERION", "titulo": "Xerion, o Imperador de Ouro", "busto": "imperador_2", "ataque": "julgamento",
		"x": 0.0, "escala": 1.15, "manto": "ouro", "pele": Color(0.6, 0.57, 0.68)},
	{"nome": "KRAVOS", "titulo": "Kravos, o Decreto Rubro", "busto": "imperador_1", "ataque": "decreto",
		"x": 1.0, "escala": 1.0, "manto": "rubi", "pele": Color(0.86, 0.78, 0.6)},
	{"nome": "NYXARA", "titulo": "Nyxara, a Imperatriz do Eclipse", "busto": "imperador_3", "ataque": "eclipse",
		"x": -1.0, "escala": 1.0, "manto": "rubi", "pele": Color(0.82, 0.77, 0.76)},
]


static func _mats_imperador(manto: String, pele: Color) -> Dictionary:
	var chave := "imp_" + manto + pele.to_html()
	if _mats.has(chave):
		return _mats[chave]
	var d := mats("chefe").duplicate()
	if manto == "ouro":
		d["manto"] = Modelos.shader_mat("metal_nobre", {"cor": Color(0.85, 0.62, 0.26), "emissao": 0.1, "patina_qtd": 0.0, "rugos": 0.42})
	else:
		d["manto"] = _casco(1.6, Color(0.3, 0.025, 0.04), 0.0, 0.0, 0.55, 0.38, 0.2)
	d["pele"] = Modelos.mat(pele, 0.0, 0.55)
	d["luz"] = Modelos.brilho(Color(1.0, 0.85, 0.5), 5.0)
	_mats[chave] = d
	return d


static func _trono() -> Node3D:
	var r := VisTrono.new()
	r.name = "TronoSupremo"
	var m := mats("chefe").duplicate()
	r.mat_coroa = _mat_pulso(Color(1.0, 0.3, 0.12), 1.8)
	m["nucleo"] = r.mat_coroa
	r.mat_aneis = _mat_pulso(AMBAR, 2.4)
	m["luz_motor"] = r.mat_aneis
	encaixar(r, "trono_base", m)
	var central := pivo(r, "TronoCentral", TRONO_C)
	var mc := m.duplicate()
	mc["acento"] = Modelos.mat(Color(0.6, 0.38, 0.05), 0.6, 0.15, AMBAR, 0.9)
	mc["laca"] = _casco(0.9, Color(0.16, 0.07, 0.012), 0.0, 0.0, 0.6, 0.22, 0.12)
	encaixar(central, "trono_cadeira_c", mc)
	var tronos := {0.0: central}
	for lado in [1.0, -1.0]:
		var t := pivo(r, "Trono_%s" % ("e" if lado > 0.0 else "d"), Vector3(TRONO_L.x * lado, TRONO_L.y, TRONO_L.z))
		t.rotation.y = lado * 0.3
		encaixar(t, "trono_cadeira_l", m)
		tronos[lado] = t
	var fracos: Array = []
	for info in IMPERADORES:
		var d: Dictionary = info
		var trono: Node3D = tronos[float(d["x"])]
		var assento := 2.32 if float(d["x"]) == 0.0 else 2.02
		var imp := pivo(trono, "Imperador_" + str(d["nome"]), Vector3(0, assento, 0.5))
		imp.scale = Vector3.ONE * float(d["escala"])
		var mi := _mats_imperador(str(d["manto"]), d["pele"])
		encaixar(imp, "trono_figura", mi)
		var cab := pivo(imp, "Cabeca", Vector3(0, 2.95, 0.05))
		var busto: Variant = Modelos.do_modulo("busto", str(d["busto"]))
		if busto is Node3D:
			var b := busto as Node3D
			b.scale = Vector3.ONE * 2.2
			b.position = Vector3(0, 0.45, 0)
			cab.add_child(b)
		else:
			encaixar(cab, "trono_cabeca", mi)
		var alvo := pivo(imp, "Alvo", Vector3(0, 1.7, -0.35))
		var mao := pivo(imp, "Mao", Vector3(1.2, 1.1, -1.7))
		var orbe := halo(mao, Vector3.ZERO, 0.7, Color(1.0, 0.75, 0.35) if str(d["manto"]) == "ouro" else RUBI, 0.9)
		orbe.visible = false
		fracos.append({"no": alvo, "raio": 2.0, "hp": 42.0})
		r.imperadores.append({"no": imp, "alvo": alvo, "mao": mao, "orbe": orbe, "cabeca": cab, "nome": d["nome"],
				"ataque": d["ataque"], "caido": false, "hp": -1.0, "parte": null, "flash": 0.0})
	var coroa := pivo(r, "Coroa", TRONO_COROA)
	encaixar(coroa, "trono_coroa", m)
	r.brilho_coroa = halo(coroa, Vector3(0, 0.55, 0), 2.2, Color(1.0, 0.35, 0.12), 0.5)
	# escudo: gaiola facetada (antiprismas) em volta da Coroa, arestas acesas
	var mg := {"campo": material_shader("campo_facetado", {"cor": Color(1.0, 0.36, 0.18), "intensidade": 0.9, "enchimento": 0.012})}
	var escudo: MeshInstance3D = encaixar(pivo(coroa, "Gaiola", Vector3(0, 0.6, 0)), "trono_gaiola", mg).get("campo")
	r.coroa = coroa
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": coroa, "raio": 2.7, "hp": 150.0})
	r.set_meta("escudo", escudo)
	return r


## O Trono: cada Imperador é um ponto fraco com ataque próprio (Kravos:
## decreto; Xerion: julgamento; Nyxara: eclipse). Quando os três caem, a
## Coroa desperta (fase 2): sobe, gira, dispara raios e anéis furiosos.
class VisTrono extends Node3D:
	var imperadores: Array = []
	var coroa: Node3D
	var brilho_coroa: MeshInstance3D
	var mat_coroa: StandardMaterial3D
	var mat_aneis: StandardMaterial3D
	var _t := 0.0
	var _pend: Array = []
	var _furia := 0.0
	var _furia_avisada := false
	var _espiral := 0.0
	var _espiral_ang := 0.0
	var _espiral_de: Node3D = null
	static var _mat_flash: StandardMaterial3D = null
	static var _mat_queimado: StandardMaterial3D = null

	func _depois(s: float, f: Callable) -> void:
		_pend.append([s, f])

	func _vivo(nome: String) -> Dictionary:
		for imp in imperadores:
			if str(imp["nome"]) == nome and not bool(imp["caido"]):
				return imp
		return {}

	func _malhas(n: Node, out: Array) -> void:
		for c in n.get_children():
			if c is MeshInstance3D:
				out.append(c)
			_malhas(c, out)

	func animar(c: Chefe, delta: float) -> void:
		_t += delta
		if _mat_flash == null:
			_mat_flash = StandardMaterial3D.new()
			_mat_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_mat_flash.albedo_color = Color(3.0, 2.6, 2.2, 0.6)
			_mat_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_mat_flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_mat_queimado = StandardMaterial3D.new()
			_mat_queimado.albedo_color = Color(0.05, 0.04, 0.04)
			_mat_queimado.roughness = 0.9
			_mat_queimado.emission_enabled = true
			_mat_queimado.emission = Color(0.6, 0.12, 0.03)
			_mat_queimado.emission_energy_multiplier = 0.25
		var alvo_j := c.fase.jogador.global_position
		for imp in imperadores:
			var no := imp["no"] as Node3D
			if imp["parte"] == null:
				for ch in (imp["alvo"] as Node3D).get_children():
					if ch is ParteChefe:
						imp["parte"] = ch
						imp["hp"] = (ch as ParteChefe).hp
			var parte := imp["parte"] as ParteChefe
			if parte == null:
				continue
			# piscar ao ser atingido
			if parte.hp < float(imp["hp"]) and not parte.destruida:
				imp["flash"] = 0.07
				var ms: Array = []
				_malhas(no, ms)
				for mi in ms:
					(mi as MeshInstance3D).material_overlay = _mat_flash
			imp["hp"] = parte.hp
			if float(imp["flash"]) > 0.0:
				imp["flash"] = float(imp["flash"]) - delta
				if float(imp["flash"]) <= 0.0:
					var ms2: Array = []
					_malhas(no, ms2)
					for mi in ms2:
						(mi as MeshInstance3D).material_overlay = null
			if parte.destruida and not bool(imp["caido"]):
				_cair(c, imp)
			if bool(imp["caido"]):
				continue
			# respiração e olhar
			no.position.y = no.position.y
			var cab := imp["cabeca"] as Node3D
			var d := (alvo_j - cab.global_position).normalized()
			var local := (no.global_basis.inverse() * d).normalized()
			cab.rotation.y = lerp_angle(cab.rotation.y, clampf(atan2(-local.x, -local.z), -0.6, 0.6), 1.0 - exp(-3.0 * delta))
			cab.rotation.x = lerpf(cab.rotation.x, clampf(asin(clampf(local.y, -1.0, 1.0)), -0.4, 0.4), 1.0 - exp(-3.0 * delta))
		# a Coroa
		var furia := c.furioso
		_furia = move_toward(_furia, 1.0 if furia else 0.0, delta * 0.5)
		var k := smoothstep(0.0, 1.0, _furia)
		if coroa:
			# furiosa, a Coroa desce à frente do Trono (ao alcance dos tiros)
			coroa.position = TRONO_COROA + Vector3(0, sin(_t * 1.2) * 0.35 - k * 5.0, -k * 6.0)
			coroa.rotation.y += delta * (0.4 + k * 3.0)
			coroa.rotation.z = sin(_t * 0.8) * 0.08 * (1.0 + k * 2.0)
		var e := 1.7 + sin(_t * (2.5 + k * 6.0)) * 0.5 + k * 1.8
		mat_coroa.albedo_color = Color(1.0 * e, 0.3 * e, 0.12 * e)
		var a := 2.2 + sin(_t * 4.0) * 0.6 + k * (1.5 + sin(_t * 17.0) * 1.0)
		mat_aneis.albedo_color = Color(1.0 * a, 0.55 * a, 0.14 * a)
		if brilho_coroa:
			brilho_coroa.scale = Vector3.ONE * (4.4 + k * 3.0 + sin(_t * 5.0) * 0.4)
		if furia and not _furia_avisada:
			_furia_avisada = true
			c.fase.hud.aviso("A COROA SUPREMA DESPERTOU!", UI.COR_PERIGO, 3.0)
			Game.sfx.tocar("explosao_grande", -4.0, 0.0)
			c.fase.tremer(1.2)
			Efeitos.onda_choque(c.fase, coroa.global_position, 40.0, Color(1.0, 0.4, 0.15))
			if c.fase.has_method("ao_despertar_coroa"):
				c.fase.call("ao_despertar_coroa")
		# espiral do eclipse
		if _espiral > 0.0:
			_espiral -= delta
			_espiral_ang += delta * 4.2
			if _espiral_de != null and is_instance_valid(_espiral_de) and int(_espiral * 16.0) % 2 == 0:
				var o := _espiral_de.global_position
				var frente := (alvo_j - o).normalized()
				var lado := frente.cross(Vector3.UP).normalized()
				var cima := lado.cross(frente).normalized()
				for braco in 3:
					var ang := _espiral_ang + TAU * braco / 3.0
					var dd := (frente + (lado * cos(ang) + cima * sin(ang)) * 0.6).normalized()
					c.fase.projeteis.disparar_inimigo(o, dd * 30.0, 10.0, "bola_roxa")
		for i in range(_pend.size() - 1, -1, -1):
			_pend[i][0] = float(_pend[i][0]) - delta
			if float(_pend[i][0]) <= 0.0:
				var f: Callable = _pend[i][1]
				_pend.remove_at(i)
				if is_inside_tree() and not c.morto:
					f.call()

	func _cair(c: Chefe, imp: Dictionary) -> void:
		imp["caido"] = true
		(imp["orbe"] as Node3D).visible = false
		var no := imp["no"] as Node3D
		var ms: Array = []
		_malhas(no, ms)
		for mi in ms:
			(mi as MeshInstance3D).material_overlay = null
			(mi as MeshInstance3D).material_override = _mat_queimado
		var tw := no.create_tween()
		tw.tween_property(no, "rotation:x", -0.5, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
		var cab := imp["cabeca"] as Node3D
		cab.create_tween().tween_property(cab, "rotation:x", -0.6, 0.8)
		for i in 3:
			Efeitos.explosao(c.fase, (imp["alvo"] as Node3D).global_position + Vector3(randf_range(-1.5, 1.5), randf_range(-1, 2), randf_range(-1, 1)), 2.5, c.fase.tema)
		ModelosSupremos.halo(no, Vector3(0, 1.5, 0), 1.6, Color(1.0, 0.4, 0.08), 0.6)
		c.fase.hud.aviso_curto("%s CAIU!" % str(imp["nome"]), UI.COR_SUCESSO)
		if c.fase.has_method("ao_cair_imperador"):
			c.fase.call("ao_cair_imperador", str(imp["nome"]))

	func ataque(c: Chefe, nome: String) -> void:
		var quem := ""
		match nome:
			"decreto":
				quem = "KRAVOS"
			"julgamento":
				quem = "XERION"
			"eclipse":
				quem = "NYXARA"
			"coroa":
				_coroa(c)
				return
			_:
				_coroa(c)
				return
		var imp := _vivo(quem)
		if imp.is_empty():
			# o Imperador caiu: outro toma a vez (ou a Coroa, na fúria)
			for outro in imperadores:
				if not bool(outro["caido"]):
					imp = outro
					break
		if imp.is_empty():
			_coroa(c)
			return
		var orbe := imp["orbe"] as Node3D
		orbe.visible = true
		_depois(2.4, func() -> void: orbe.visible = false)
		match str(imp["ataque"]):
			"decreto":
				c.fase.hud.aviso_curto("O DECRETO DE KRAVOS!", UI.COR_PERIGO)
				for w in 3:
					_depois(0.5 + w * 0.55, _decreto.bind(c, imp["mao"], w))
			"julgamento":
				c.fase.hud.aviso_curto("O JULGAMENTO DE XERION!", UI.COR_PERIGO)
				Game.sfx.tocar("alerta", -8.0, 0.0)
				var mao := imp["mao"] as Node3D
				ModelosSupremos.feixe_varredura(c.fase, mao, Vector3(-16.0, 7.0, 0.0), Vector3(16.0, -6.0, 0.0), Color(1.0, 0.78, 0.35), 2.2, 2.8)
				_depois(1.3, func() -> void:
					ModelosSupremos.feixe_varredura(c.fase, mao, Vector3(16.0, -6.0, 0.0), Vector3(-16.0, 7.0, 0.0), Color(1.0, 0.78, 0.35), 2.2, 2.8)
				)
			"eclipse":
				c.fase.hud.aviso_curto("O ECLIPSE DE NYXARA!", UI.COR_PERIGO)
				_espiral = 3.2
				_espiral_de = imp["mao"]
				for i in 2:
					var pos := (imp["mao"] as Node3D).global_position + Vector3(randf_range(-6, 6), randf_range(2, 6), 8.0)
					var s := c.fase.criar_inimigo("sentinela_imperial", pos, "onda", {"vel": 18.0, "amp": 4.0})
					s.hp *= 0.7

	func _decreto(c: Chefe, mao: Node3D, w: int) -> void:
		if not is_instance_valid(mao):
			return
		var o := mao.global_position
		var f := c.fase
		var frente := (f.jogador.global_position - o).normalized()
		var lado := frente.cross(Vector3.UP).normalized()
		var n := 11
		for i in n:
			var ang := deg_to_rad(-42.0 + 84.0 * i / float(n - 1)) + (0.04 if w % 2 == 1 else 0.0)
			var dd := frente.rotated(Vector3.UP, ang).rotated(lado, (w - 1) * 0.07)
			f.projeteis.disparar_inimigo(o, dd * 27.0, 12.0, "bola")
		Game.sfx.tocar("laser_inimigo", -5.0)

	func _coroa(c: Chefe) -> void:
		var f := c.fase
		f.hud.aviso_curto("A COROA SUPREMA!", UI.COR_PERIGO)
		for w in (4 if c.furioso else 2):
			_depois(0.25 + w * 0.5, _raios_coroa.bind(c, w))
		if c.furioso:
			ModelosSupremos.feixe_varredura(f, coroa, Vector3(-15.0, -6.0, 0.0), Vector3(15.0, 7.0, 0.0), Color(1.0, 0.3, 0.12), 2.6, 3.0)

	func _raios_coroa(c: Chefe, w: int) -> void:
		var o := coroa.global_position + Vector3(0, 0.6, 0)
		var f := c.fase
		var frente := (f.jogador.global_position - o).normalized()
		var lado := frente.cross(Vector3.UP).normalized()
		var cima := lado.cross(frente).normalized()
		var n := 14 if c.furioso else 10
		for i in n:
			var ang := TAU * i / n + w * 0.35 + _t
			var dd := (frente + (lado * cos(ang) + cima * sin(ang)) * 0.42).normalized()
			f.projeteis.disparar_inimigo(o, dd * 31.0, 11.0, "bola")
		Game.sfx.tocar("laser_inimigo", -4.0)


# =============================================================================
#  FEIXES (ataques e cenário)
# =============================================================================
static func _dist_segmento(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Feixe que sai de "fonte" (ou de p0 a p1). Com fonte: aviso fino e depois
## o feixe varre de "de" até "ate" (posições relativas ao trilho). nocivo =
## false: só enfeite (feixes do cenário, raios de contenção).
class Feixe extends Node3D:
	var fase: FaseBase
	var fonte: Node3D = null
	var de := Vector3.ZERO
	var ate := Vector3.ZERO
	var p0 := Vector3.ZERO
	var p1 := Vector3.ZERO
	var t_aviso := 0.9
	var t_ativo := 2.2
	var largura := 2.4
	var dano := 16.0
	var comprimento := 260.0
	var cor := Color(1.0, 0.7, 0.3)
	var nocivo := true
	var permanente := false
	## Pontas presas a nós (o feixe acompanha quando eles se movem).
	var no_a: Node3D = null
	var no_b: Node3D = null
	var intensidade_base := 1.0
	var _t := 0.0
	var _cd := 0.0
	var _pivo: Node3D
	var _m: ShaderMaterial

	func _ready() -> void:
		_pivo = Node3D.new()
		add_child(_pivo)
		var mi := MeshInstance3D.new()
		mi.mesh = ModelosSupremos.malha_feixe()
		mi.position = Vector3(0, 0.5, 0)
		_m = ModelosSupremos.material_shader("feixe", {"cor": cor, "intensidade": 0.0})
		mi.material_override = _m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 400.0
		_pivo.add_child(mi)
		_atualizar()

	func _physics_process(delta: float) -> void:
		_t += delta
		_cd -= delta
		if fase == null or not is_instance_valid(fase) or (fonte != null and not is_instance_valid(fonte)):
			queue_free()
			return
		if (no_a != null and not is_instance_valid(no_a)) or (no_b != null and not is_instance_valid(no_b)):
			queue_free()
			return
		_atualizar()

	func _atualizar() -> void:
		var a: Vector3
		var b: Vector3
		if fonte != null:
			a = fonte.global_position
			var k := smoothstep(0.0, 1.0, clampf((_t - t_aviso) / t_ativo, 0.0, 1.0))
			var rel := de.lerp(ate, k)
			var alvo := Vector3(rel.x, fase.altura_trilho + rel.y, fase.trilho.position.z + rel.z)
			b = a + (alvo - a).normalized() * comprimento
		else:
			a = no_a.global_position if no_a != null and no_a.is_inside_tree() else p0
			b = no_b.global_position if no_b != null and no_b.is_inside_tree() else p1
		var d := b - a
		var comp := maxf(d.length(), 0.01)
		global_position = a
		global_basis = Modelos.basis_y(d / comp)
		var w := 0.0
		var inten := 0.0
		if permanente:
			w = largura * (1.0 + 0.1 * sin(_t * 19.0))
			inten = 1.6 + 0.3 * sin(_t * 7.0)
			var jp := fase.jogador
			if nocivo and jp.vivo and _cd <= 0.0 and ModelosSupremos._dist_segmento(jp.global_position, a, b) < largura * 0.5 + 0.8:
				jp.receber_dano(dano)
				_cd = 0.55
				Efeitos.faisca(fase, jp.global_position, Color(1.0, 0.8, 0.5))
		else:
			var fim := t_aviso + t_ativo
			if _t < t_aviso:
				w = 0.4
				inten = 0.9 + 0.6 * sin(_t * 45.0)
			elif _t < fim:
				var entra := clampf((_t - t_aviso) / 0.12, 0.0, 1.0)
				w = largura * (0.35 + 0.65 * entra) * (1.0 + 0.08 * sin(_t * 31.0))
				inten = 3.0
				var jog := fase.jogador
				if nocivo and jog.vivo and _cd <= 0.0 and ModelosSupremos._dist_segmento(jog.global_position, a, b) < largura * 0.5 + 0.8:
					jog.receber_dano(dano)
					_cd = 0.55
					Efeitos.faisca(fase, jog.global_position, Color(1.0, 0.8, 0.5))
			elif _t < fim + 0.3:
				var s := 1.0 - (_t - fim) / 0.3
				w = largura * s
				inten = 3.0 * s
			else:
				queue_free()
				return
		_pivo.scale = Vector3(maxf(w, 0.001), comp, maxf(w, 0.001))
		_m.set_shader_parameter("intensidade", inten * intensidade_base)


static func feixe_varredura(fase: FaseBase, fonte: Node3D, de: Vector3, ate: Vector3, cor: Color, t_ativo: float = 2.2, largura: float = 2.4) -> Feixe:
	var f := Feixe.new()
	f.fase = fase
	f.fonte = fonte
	f.de = de
	f.ate = ate
	f.cor = cor
	f.t_ativo = t_ativo
	f.largura = largura
	fase.add_child(f)
	return f


## Feixe decorativo entre dois pontos (não machuca). permanente: fica até ser removido.
static func feixe_fixo(fase: FaseBase, p0: Vector3, p1: Vector3, cor: Color, largura: float, t_ativo: float = 1.0, permanente: bool = false) -> Feixe:
	var f := Feixe.new()
	f.fase = fase
	f.p0 = p0
	f.p1 = p1
	f.cor = cor
	f.largura = largura
	f.t_aviso = 0.0
	f.t_ativo = t_ativo
	f.nocivo = false
	f.permanente = permanente
	fase.add_child(f)
	return f


# =============================================================================
#  ALIADOS (a ala resgatada e as esquadras da TEG)
# =============================================================================
## Nave da TEG que voa em formação em volta do trilho e atira nos inimigos.
## Invulnerável; os tiros dela contam como do jogador. rel = posição em
## relação ao trilho (x, y somados a altura_trilho; z em relação ao jogador).
class Aliado extends Node3D:
	var fase: FaseBase
	var rel := Vector3(-8.0, 2.0, -12.0)
	## 0..1: quanto acompanha o x/y do jogador (a ala cola no jogador).
	var seguir_jogador := 0.0
	var cadencia := 0.45
	var dano := 0.6
	var tipo_modelo := "teg_caca"
	var escala := 1.0
	var atira := true
	## Entrada: vem de "de" (relativo ao trilho) em "chegada" segundos.
	var de := Vector3.ZERO
	var chegada := 0.0
	var modelo: Node3D
	var _t := 0.0
	var _cd := 1.0
	var _rel_atual := Vector3.ZERO
	var _alvo: Node3D = null
	var _busca := 0.0

	func _ready() -> void:
		var m: Variant = Modelos.do_modulo("criar", tipo_modelo)
		modelo = m if m is Node3D else Modelos.nave_jogador()
		add_child(modelo)
		modelo.scale = Vector3.ONE * escala
		Modelos.desligar_sombras(modelo)
		_t = randf() * 10.0
		_cd = randf_range(0.5, 1.5)
		_rel_atual = de if chegada > 0.0 else _rel_desejada()
		_posicionar()

	func _rel_desejada() -> Vector3:
		var j := fase.jogador.position
		var r := rel + Vector3(j.x, j.y, 0.0) * seguir_jogador
		return r + Vector3(sin(_t * 0.7) * 2.2, sin(_t * 1.13) * 1.1, sin(_t * 0.47) * 2.5)

	func _posicionar() -> void:
		position = Vector3(0.0, fase.altura_trilho, fase.trilho.position.z) + _rel_atual

	func _physics_process(delta: float) -> void:
		if fase == null or not is_instance_valid(fase):
			return
		_t += delta
		var antes := _rel_atual
		var desejada := _rel_desejada()
		if chegada > 0.0:
			chegada -= delta
			_rel_atual = _rel_atual.lerp(desejada, 1.0 - exp(-1.6 * delta))
		else:
			_rel_atual = _rel_atual.lerp(desejada, 1.0 - exp(-2.6 * delta))
		_posicionar()
		var v := (_rel_atual - antes) / maxf(delta, 0.001)
		modelo.rotation.z = lerpf(modelo.rotation.z, clampf(-v.x * 0.06, -0.8, 0.8), 1.0 - exp(-4.0 * delta))
		modelo.rotation.x = lerpf(modelo.rotation.x, clampf(v.y * 0.04, -0.4, 0.4), 1.0 - exp(-4.0 * delta))
		if not atira or fase.estado == "vitoria" or fase.estado == "derrota":
			return
		_busca -= delta
		if _busca <= 0.0:
			_busca = 0.35
			_alvo = _procurar()
		_cd -= delta
		if _cd <= 0.0 and _alvo != null and is_instance_valid(_alvo):
			_cd = cadencia * randf_range(0.8, 1.3)
			var p := global_position + Vector3(0, 0, -2.5)
			var dir := (_alvo.global_position - p).normalized()
			fase.projeteis.disparar_jogador(p, dir * 240.0 + Vector3(0, 0, -fase.velocidade_atual), dano, "laser")

	## Inimigo vivo mais próximo à frente; no chefe, uma parte exposta.
	func _procurar() -> Node3D:
		var melhor: Node3D = null
		var dm := 170.0
		var z := global_position.z
		for c in fase.get_children():
			if c is Inimigo and (c as Inimigo).vivo:
				var e := c as Inimigo
				var pe := e.global_position + e.centro
				if pe.z < z - 12.0:
					var d := pe.distance_to(global_position)
					if d < dm:
						dm = d
						melhor = e
		if melhor == null and fase.chefe != null and is_instance_valid(fase.chefe) and not fase.chefe.entrando and randf() < 0.6:
			var vivas: Array = []
			for p in fase.chefe.partes:
				if not (p as ParteChefe).destruida:
					vivas.append(p)
			if vivas.is_empty() and not fase.chefe.nucleo.blindado:
				vivas.append(fase.chefe.nucleo)
			if not vivas.is_empty():
				melhor = vivas[randi() % vivas.size()]
		return melhor

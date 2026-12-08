class_name ModelosGlacialis
## =============================================================================
##  GLACIALIS, o Planeta de Gelo, e o CORREDOR GELADO — modelos e materiais.
##
##  As malhas vêm de ferramentas/esculpir/glacialis.py (dual contouring, quinas
##  vivas) em res://modelos3d/glacialis.glb; cada nó se chama
##  "<peça>__<campo>" e já está nas coordenadas do pivô da peça.
##
##    criar(tipo)   morcego_gelo, serpe_gelo, golem_gelo, torre_gelo,
##                  estilhaco_gelo, cometa (null para outros tipos)
##    chefe(tipo)   "borea" (BÓREA, A SERPENTE DO INVERNO) e
##                  "cometa_fortaleza" (COMETA-FORTALEZA da Armada Suprema)
##    prisao(tema)  bloco de gelo com três Glaciais presos (tema "gelo")
##
##  Os shaders de gelo ficam aqui como constantes (Shader.new() + código):
##  GELO (fraturas internas com profundidade falsa, geada nas quinas, neve nas
##  faces de cima, translucidez), GELO_VIDRO (bloco da prisão, refrata o que
##  está dentro), CRISTAL/NÚCLEO, MEMBRANA, PELE e TECIDO dos Glaciais e CAUDA
##  (caudas de cometa e feixes de canhão).
## =============================================================================

const GLB := "res://modelos3d/glacialis.glb"

const CHEFES := {
	"borea": {
		"ataques": ["estilhacos", "sopro", "leque", "chuva", "lacaios", "abraco", "rajada", "estilhacos",
				"sopro", "investida", "anel", "chuva", "abraco", "espiral"],
		"lacaio": ["morcego_gelo", "morcego_gelo", "serpe_gelo"], "bala": "bola_azul",
		"offset": Vector3(0, 3, -62), "entrada": Vector3(0, 70, -170), "escala": 1.15, "investida": 34.0,
		"corpo": [],
	},
	"cometa_fortaleza": {
		"ataques": ["salva", "chuva_cometas", "leque", "lacaios", "feixe", "salva", "rajada", "chuva_cometas",
				"anel", "feixe", "espiral"],
		"lacaio": ["caca", "drone", "drone"], "bala": "bola_roxa",
		"offset": Vector3(0, 3, -88), "entrada": Vector3(0, 30, -320), "escala": 1.7, "investida": 0.0,
		"corpo": [[7.0, Vector3(0, -1.5, 1.8)], [5.5, Vector3(0, 1.5, 5.0)], [4.5, Vector3(0, -2.0, -3.2)]],
	},
}

static var _mats: Dictionary = {}
static var _shaders: Dictionary = {}
static var _malhas: Dictionary = {}


static func hd() -> Dictionary:
	return Modelos.malhas_glb(GLB)


static func disponivel() -> bool:
	return hd().has("bloco0__gelo")


## Malha de uma peça do .glb ("bloco0__gelo"); null se não existir.
static func malha(nome: String) -> Mesh:
	var h := hd()
	return h[nome] if h.has(nome) else null


# =============================================================================
#  SHADERS
# =============================================================================
## Gelo lapidado: as faces vêm chapadas da escultura; o shader põe fraturas
## internas que mudam com a paralaxe (planos de Voronoi amostrados "dentro"
## do gelo ao longo do raio de visão), bolhas presas, geada branca nas quinas
## (convexidade assada em COLOR.g), neve nas faces viradas para cima, fresnel
## e luz atravessando por trás (BACKLIGHT).
const GELO := """
shader_type spatial;
render_mode specular_schlick_ggx, cull_back;
uniform vec3 cor_funda : source_color = vec3(0.02, 0.1, 0.2);
uniform vec3 cor_rasa : source_color = vec3(0.42, 0.7, 0.86);
uniform vec3 cor_borda : source_color = vec3(0.86, 0.95, 1.0);
uniform vec3 cor_fratura : source_color = vec3(0.75, 0.95, 1.0);
uniform float fraturas = 1.0;
uniform float escala_fratura = 1.2;
uniform float profundidade = 0.35;
uniform float neve = 0.5;
uniform float geada = 0.6;
uniform float rugos = 0.1;
uniform float emissao = 0.0;
uniform float translucidez = 0.6;
uniform float bolhas = 0.5;
#RUIDO
varying vec3 p_obj;
varying vec3 olho_obj;
varying vec3 n_mundo;
float borda_voronoi(vec3 p) {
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
	p_obj = VERTEX;
	olho_obj = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
	n_mundo = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	vec3 olho = normalize(olho_obj);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = (1.0 - nv) * (1.0 - nv) * (1.0 - nv);
	// fraturas e bolhas "dentro" do gelo
	float fr = 0.0;
	float bo = 0.0;
	// as fraturas internas só são calculadas de perto (custo do Voronoi 3D)
	float k_perto = 1.0 - smoothstep(45.0, 100.0, length(VERTEX));
	if (fraturas > 0.0 && k_perto > 0.0) {
		for (int i = 0; i < 2; i++) {
			float k = float(i);
			float d = profundidade * (0.3 + 0.7 * k);
			vec3 q = (p_obj - olho * d) * escala_fratura + vec3(k * 7.3, k * 3.1, -k * 5.7);
			float e = borda_voronoi(q);
			// nem toda borda de célula vira trinca: rachaduras soltas, não uma rede
			float trecho = smoothstep(0.52, 0.7, ruido3(q * 0.5 + vec3(11.0 * k)));
			fr += (1.0 - smoothstep(0.0, 0.028 + 0.02 * k, e)) * (1.0 - 0.45 * k) * trecho;
		}
		fr *= k_perto;
		vec3 qb = (p_obj - olho * profundidade * 0.5) * escala_fratura * 9.0;
		vec3 cb = floor(qb);
		vec3 hb = hash33(cb);
		float db = length(fract(qb) - 0.5 - (hb - 0.5) * 0.6);
		bo = (1.0 - smoothstep(0.03, 0.09, db)) * step(0.86, hb.x) * bolhas * k_perto;
	}
	float n = fbm3(p_obj * 0.9, 3);
	float n_fino = ruido3(p_obj * 13.0);
	vec3 base = mix(cor_funda, cor_rasa, clamp(ao * 0.7 + (n - 0.5) * 0.5 + fres * 0.35 - 0.1, 0.0, 1.0));
	base = mix(base, cor_fratura, clamp(fr * 0.55 * fraturas + bo, 0.0, 1.0));
	// geada branca nas quinas vivas
	float quina = smoothstep(0.56, 0.8, conv + (n_fino - 0.5) * 0.22);
	base = mix(base, cor_borda, quina * geada);
	// neve assentada nas faces de cima
	float up = normalize(n_mundo).y;
	float k_neve = smoothstep(0.5, 0.8, up + (fbm3(p_obj * 1.7, 2) - 0.5) * 0.55) * neve;
	vec3 alb = mix(base, vec3(0.9, 0.94, 0.98) * (0.9 + n_fino * 0.1), k_neve);
	ALBEDO = alb * (0.5 + 0.5 * ao);
	ROUGHNESS = clamp(mix(rugos + quina * 0.12 + n_fino * 0.06, 0.85, k_neve), 0.0, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.65;
	RIM = 0.35 * (1.0 - k_neve);
	RIM_TINT = 0.7;
	EMISSION = (cor_fratura * fr * fraturas * 0.05 + cor_rasa * emissao * (0.35 + 0.65 * fres + fr * 0.6)) * (1.0 - k_neve);
	BACKLIGHT = cor_rasa * translucidez * (1.0 - k_neve);
}
"""

## Bloco da prisão: vidro de gelo que refrata o que está dentro (lê a tela),
## com fraturas, geada nas quinas e fresnel. Os Glaciais presos aparecem
## distorcidos e azulados através do gelo.
const GELO_VIDRO := """
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx;
uniform sampler2D tela : hint_screen_texture, filter_linear_mipmap;
uniform vec3 tinta : source_color = vec3(0.62, 0.88, 1.0);
uniform vec3 cor_borda : source_color = vec3(0.85, 0.95, 1.0);
uniform vec3 cor_fratura : source_color = vec3(0.8, 0.96, 1.0);
uniform float refracao = 0.035;
uniform float escala_fratura = 0.55;
uniform float profundidade = 0.9;
#RUIDO
varying vec3 p_obj;
varying vec3 olho_obj;
float borda_voronoi(vec3 p) {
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
	p_obj = VERTEX;
	olho_obj = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float conv = mix(0.5, COLOR.g, tem);
	vec3 olho = normalize(olho_obj);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = (1.0 - nv) * (1.0 - nv);
	float fr = 0.0;
	for (int i = 0; i < 2; i++) {
		float k = float(i);
		vec3 q = (p_obj - olho * profundidade * (0.35 + 0.65 * k)) * escala_fratura + vec3(k * 5.1, -k * 2.3, k * 8.9);
		fr += (1.0 - smoothstep(0.0, 0.05 + 0.03 * k, borda_voronoi(q))) * (1.0 - 0.4 * k);
	}
	float n = ruido3(p_obj * 2.2);
	vec2 desloc = NORMAL.xy * refracao * (0.6 + fres) + (vec2(n, ruido3(p_obj * 2.2 + 5.0)) - 0.5) * 0.025;
	vec3 atras = textureLod(tela, SCREEN_UV - desloc, 0.6 + fr * 1.6 + fres * 1.5).rgb;
	float quina = smoothstep(0.58, 0.8, conv + (ruido3(p_obj * 11.0) - 0.5) * 0.25);
	float leite = clamp(quina * 0.85 + fr * 0.4 + fres * 0.3, 0.0, 1.0);
	ALBEDO = mix(vec3(0.02, 0.05, 0.08), cor_borda, leite) * mix(0.25, 0.9, leite);
	EMISSION = atras * tinta * (1.0 - leite) * 0.92 + cor_fratura * fr * 0.05;
	ROUGHNESS = 0.04 + leite * 0.5;
	SPECULAR = 0.7;
	RIM = 0.3;
	RIM_TINT = 0.8;
	ALPHA = 1.0;
}
"""

## Núcleo/gema de energia: brilho interno pulsante com profundidade falsa.
const NUCLEO := """
shader_type spatial;
render_mode specular_schlick_ggx, cull_back;
uniform vec3 cor : source_color = vec3(0.35, 0.85, 1.0);
uniform vec3 cor_centro : source_color = vec3(0.92, 1.0, 1.0);
uniform float energia = 5.0;
uniform float pulso = 1.0;
#RUIDO
varying vec3 p_obj;
varying vec3 olho_obj;
void vertex() {
	p_obj = VERTEX;
	olho_obj = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
}
void fragment() {
	vec3 olho = normalize(olho_obj);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float n = fbm3((p_obj - olho * 0.25) * 3.0 + vec3(0.0, TIME * 0.4, 0.0), 3);
	float bat = 0.72 + 0.28 * sin(TIME * pulso * 3.2 + p_obj.y * 2.0);
	vec3 c = mix(cor, cor_centro, nv * nv * (0.4 + n * 0.8));
	ALBEDO = cor * 0.15;
	ROUGHNESS = 0.05;
	SPECULAR = 0.8;
	EMISSION = c * energia * bat * (0.55 + 0.6 * n);
}
"""

## Membrana de gelo das asas: película translúcida com nervuras.
const MEMBRANA := """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(0.5, 0.82, 1.0);
uniform float escala_nervura = 5.0;
#RUIDO
varying vec3 p_obj;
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
	p_obj = VERTEX;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float conv = mix(0.5, COLOR.g, tem);
	float nv = abs(dot(NORMAL, VIEW));
	float fres = (1.0 - nv) * (1.0 - nv);
	float veia = 1.0 - smoothstep(0.0, 0.08, borda_v(p_obj * escala_nervura));
	float borda = smoothstep(0.55, 0.75, conv);
	float n = ruido3(p_obj * 9.0);
	ALBEDO = mix(cor * 0.45, vec3(0.88, 0.96, 1.0), clamp(veia * 0.7 + borda * 0.8, 0.0, 1.0));
	ALPHA = clamp(0.32 + fres * 0.4 + veia * 0.35 + borda * 0.4 + n * 0.08, 0.0, 0.96);
	ROUGHNESS = 0.12 + veia * 0.2;
	SPECULAR = 0.7;
	EMISSION = cor * (veia * 0.35 + fres * 0.2);
	BACKLIGHT = cor * 0.7;
}
"""

## Pele cristalina dos Glaciais: microfacetas que cintilam (cada célula com
## normal e brilho próprios), subsuperfície azulada e glifos luminosos finos.
const PELE := """
shader_type spatial;
render_mode specular_schlick_ggx, cull_back;
uniform vec3 cor_pele : source_color = vec3(0.66, 0.8, 0.92);
uniform vec3 cor_sombra : source_color = vec3(0.16, 0.27, 0.45);
uniform vec3 cor_glifo : source_color = vec3(0.45, 0.95, 1.0);
uniform float facetas = 1.0;
uniform float glifos = 0.6;
uniform float escala_celula = 150.0;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	vec3 q = p_obj * escala_celula;
	vec3 c = floor(q + 0.5 * vec3(ruido3(q * 0.21)));
	vec3 h = hash33(c);
	NORMAL = normalize(NORMAL + (h - 0.5) * 0.22 * facetas);
	float n = fbm3(p_obj * 18.0, 3);
	vec3 alb = mix(cor_sombra, cor_pele, clamp(ao * 0.85 + (n - 0.5) * 0.3 + (conv - 0.5) * 0.4, 0.0, 1.0));
	alb *= 0.9 + h.y * 0.18;
	ALBEDO = alb;
	ROUGHNESS = 0.32 + h.z * 0.22;
	SPECULAR = 0.6;
	RIM = 0.45;
	RIM_TINT = 0.6;
	BACKLIGHT = cor_glifo * 0.25;
	// glifos: linhas finas de luz percorrendo o corpo
	float g = abs(sin(p_obj.y * 38.0 + sin(p_obj.x * 21.0) * 1.6 + sin(p_obj.z * 17.0) * 1.3));
	float linha = (1.0 - smoothstep(0.0, 0.06, g)) * step(0.62, ruido3(p_obj * 6.0)) * glifos;
	EMISSION = cor_glifo * linha * 1.6 + cor_pele * 0.04 * ao;
}
"""

## Tecido dos Glaciais: trama fina (sarja), bordados geométricos de fio de
## prata nas barras e pelagem curta para os mantos.
const TECIDO := """
shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;
uniform vec3 cor : source_color = vec3(0.1, 0.16, 0.34);
uniform vec3 cor_b : source_color = vec3(0.06, 0.09, 0.2);
uniform vec3 cor_bordado : source_color = vec3(0.78, 0.86, 0.96);
uniform float trama = 420.0;
uniform float bordado = 1.0;
uniform float pelo = 0.0;
#RUIDO
varying vec3 p_obj;
varying vec3 n_obj;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	vec3 an = abs(normalize(n_obj));
	vec2 uv = an.x > an.z ? p_obj.zy : p_obj.xy;
	if (an.y > 0.7) { uv = p_obj.xz; }
	// sarja: diagonais alternadas
	float d = (uv.x + uv.y) * trama;
	float fio = 0.5 + 0.5 * sin(d) * sin(uv.y * trama * 0.5);
	float n = fbm3(p_obj * 14.0, 3);
	vec3 c = mix(cor_b, cor, clamp(0.55 + (n - 0.5) * 0.7 + fio * 0.2, 0.0, 1.0));
	// pelagem (mantos): fiapos claros e escuros
	float fp = ruido3(p_obj * vec3(260.0, 60.0, 260.0));
	c = mix(c, c * (0.75 + fp * 0.6), pelo);
	// bordado de prata: faixa de meandros na altura das barras
	float faixa = smoothstep(0.012, 0.0, abs(fract(p_obj.y * 4.2) - 0.5) - 0.035);
	float meandro = step(0.5, fract((uv.x + floor(fract(p_obj.y * 4.2) * 7.0) * 0.006) * 46.0));
	float b = faixa * meandro * bordado;
	ALBEDO = mix(c, cor_bordado, b) * (0.45 + 0.55 * ao);
	METALLIC = b * 0.85;
	ROUGHNESS = mix(0.85 - fio * 0.08, 0.3, b);
	SPECULAR = 0.35;
	RIM = 0.6 * (1.0 - b);
	RIM_TINT = 0.4;
}
"""

## Cauda de cometa / feixe: tubo aditivo que some nas bordas e ao longo do
## comprimento (UV.y), com listras de gás correndo. Sem sombras.
const CAUDA := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(0.55, 0.88, 1.0);
uniform vec3 cor_ponta : source_color = vec3(0.25, 0.45, 1.0);
uniform float energia = 1.5;
uniform float velocidade = 1.2;
uniform float listras = 5.0;
uniform float pontas = 0.0;
#RUIDO
void fragment() {
	float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float miolo = nv * nv;
	float y = UV.y;
	float a = cos(UV.x * 6.2831853);
	float b = sin(UV.x * 6.2831853);
	float n = fbm3(vec3(a * listras, b * listras, y * 7.0 - TIME * velocidade), 3);
	float ao_longo = mix((1.0 - y) * (1.0 - y), smoothstep(0.0, 0.08, y) * smoothstep(1.0, 0.92, y), pontas);
	float k = miolo * ao_longo * (0.45 + 1.1 * n) * smoothstep(0.0, 0.03, y);
	ALBEDO = mix(cor, cor_ponta, y) * energia;
	ALPHA = clamp(k, 0.0, 1.0);
}
"""

## Halo aditivo voltado para a câmera (coma dos cometas, clarões).
const HALO := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(0.6, 0.9, 1.0);
uniform float energia = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float k = clamp(1.0 - d, 0.0, 1.0);
	ALBEDO = cor * energia;
	ALPHA = k * k * k;
}
"""


static func _shader(nome: String) -> Shader:
	if _shaders.has(nome):
		return _shaders[nome]
	var codigo := ""
	match nome:
		"gelo":
			codigo = GELO
		"gelo_vidro":
			codigo = GELO_VIDRO
		"nucleo":
			codigo = NUCLEO
		"membrana":
			codigo = MEMBRANA
		"pele":
			codigo = PELE
		"tecido":
			codigo = TECIDO
		"cauda":
			codigo = CAUDA
		"halo":
			codigo = HALO
	var s := Shader.new()
	s.code = codigo.replace("#RUIDO", Shaders.RUIDO)
	_shaders[nome] = s
	return s


## Material de shader deste módulo (um por combinação de parâmetros).
static func shader_mat(nome: String, params: Dictionary = {}) -> ShaderMaterial:
	var chave := "s" + nome + str(params)
	if _mats.has(chave):
		return _mats[chave]
	var m := ShaderMaterial.new()
	m.shader = _shader(nome)
	for k in params:
		m.set_shader_parameter(k, params[k])
	_mats[chave] = m
	return m


## Materiais nomeados (reutilizados por todos os modelos e pelas fases).
static func material(nome: String) -> Material:
	if _mats.has(nome):
		return _mats[nome]
	var m: Material
	match nome:
		"gelo":
			m = shader_mat("gelo", {})
		"gelo_cenario":
			m = shader_mat("gelo", {"escala_fratura": 0.42, "profundidade": 1.1, "neve": 0.75, "geada": 0.55,
					"cor_funda": Color(0.02, 0.09, 0.19), "cor_rasa": Color(0.4, 0.68, 0.85)})
		"gelo_gigante":
			m = shader_mat("gelo", {"escala_fratura": 0.16, "profundidade": 3.2, "neve": 0.7, "geada": 0.5, "fraturas": 0.5,
					"bolhas": 0.3, "cor_funda": Color(0.015, 0.08, 0.18), "cor_rasa": Color(0.36, 0.66, 0.86),
					"emissao": 0.06, "translucidez": 0.8})
		"gelo_criatura":
			m = shader_mat("gelo", {"escala_fratura": 3.2, "profundidade": 0.12, "neve": 0.0, "geada": 0.8,
					"rugos": 0.07, "cor_funda": Color(0.03, 0.12, 0.25), "cor_rasa": Color(0.5, 0.8, 0.96), "emissao": 0.08})
		"gelo_crosta":
			m = shader_mat("gelo", {"escala_fratura": 0.9, "profundidade": 0.4, "neve": 0.9, "geada": 0.7,
					"cor_funda": Color(0.05, 0.13, 0.22), "cor_rasa": Color(0.5, 0.72, 0.86)})
		"cristal":
			m = shader_mat("gelo", {"escala_fratura": 2.4, "profundidade": 0.2, "neve": 0.0, "geada": 0.55,
					"rugos": 0.04, "cor_funda": Color(0.04, 0.24, 0.46), "cor_rasa": Color(0.55, 0.92, 1.0),
					"emissao": 0.45, "translucidez": 1.0, "cor_fratura": Color(0.85, 1.0, 1.0)})
		"cristal_brilho":
			m = shader_mat("gelo", {"escala_fratura": 2.0, "profundidade": 0.25, "neve": 0.0, "geada": 0.5,
					"rugos": 0.04, "cor_funda": Color(0.05, 0.3, 0.55), "cor_rasa": Color(0.5, 0.95, 1.0),
					"emissao": 1.5, "translucidez": 1.2})
		"escamas":
			m = shader_mat("gelo", {"escala_fratura": 1.3, "profundidade": 0.3, "neve": 0.12, "geada": 0.95,
					"fraturas": 0.7, "rugos": 0.16, "cor_funda": Color(0.025, 0.07, 0.15),
					"cor_rasa": Color(0.3, 0.52, 0.74), "cor_borda": Color(0.8, 0.92, 1.0), "translucidez": 0.35})
		"placa":
			m = shader_mat("gelo", {"escala_fratura": 0.9, "profundidade": 0.45, "neve": 0.0, "geada": 0.7,
					"rugos": 0.05, "fraturas": 1.3, "cor_funda": Color(0.06, 0.28, 0.5), "cor_rasa": Color(0.68, 0.95, 1.0),
					"emissao": 0.32, "translucidez": 1.0})
		"dente":
			m = shader_mat("gelo", {"fraturas": 0.25, "neve": 0.0, "geada": 0.5, "rugos": 0.22, "bolhas": 0.0,
					"cor_funda": Color(0.4, 0.5, 0.58), "cor_rasa": Color(0.9, 0.95, 1.0), "translucidez": 0.3})
		"cabelo":
			m = shader_mat("gelo", {"fraturas": 0.0, "neve": 0.0, "geada": 0.9, "rugos": 0.12,
					"cor_funda": Color(0.22, 0.36, 0.52), "cor_rasa": Color(0.82, 0.94, 1.0), "emissao": 0.12})
		"membrana":
			m = shader_mat("membrana", {})
		"membrana_borea":
			m = shader_mat("membrana", {"escala_nervura": 0.9, "cor": Color(0.45, 0.78, 1.0)})
		"nucleo":
			m = shader_mat("nucleo", {})
		"nucleo_armada":
			m = shader_mat("nucleo", {"cor": Color(0.72, 0.3, 1.0), "cor_centro": Color(1.0, 0.86, 1.0), "energia": 3.2, "pulso": 1.6})
		"olho":
			m = Modelos.brilho(Color(0.45, 0.92, 1.0), 6.0)
		"luz":
			m = Modelos.brilho(Color(0.4, 0.86, 1.0), 3.2)
		"alerta":
			m = Modelos.brilho(Color(1.0, 0.14, 0.08), 5.0)
		"alerta_armada":
			m = Modelos.brilho(Color(0.75, 0.32, 1.0), 5.0)
		"metal":
			m = Modelos.shader_mat("casco", {"cor": Color(0.23, 0.24, 0.27), "cor_ventre": Color(0.16, 0.17, 0.19),
					"cor_metal": Color(0.62, 0.64, 0.68), "metal": 0.72, "rugos": 0.4, "desgaste": 0.8, "sujeira": 0.6,
					"paineis": 0.55, "escala_painel": 2.4, "variacao": 0.06})
		"escuro":
			m = Modelos.shader_mat("casco", {"cor": Color(0.07, 0.075, 0.085), "cor_ventre": Color(0.05, 0.055, 0.06),
					"cor_metal": Color(0.45, 0.46, 0.5), "metal": 0.6, "rugos": 0.46, "desgaste": 0.6, "sujeira": 0.5,
					"paineis": 0.35, "escala_painel": 3.0})
		"metal_destroco":
			m = Modelos.shader_mat("casco", {"cor": Color(0.62, 0.64, 0.67), "cor_ventre": Color(0.45, 0.47, 0.5),
					"cor_metal": Color(0.7, 0.72, 0.75), "metal": 0.45, "rugos": 0.5, "desgaste": 1.4, "sujeira": 0.9,
					"paineis": 0.6, "escala_painel": 1.6})
		"rocha":
			m = Shaders.material("rocha", {"cor_a": Color(0.3, 0.31, 0.34), "cor_b": Color(0.08, 0.09, 0.11),
					"escala": 0.45, "cor_veios": Color(0.45, 0.85, 1.0), "veios": 0.35})
		"rocha_cometa":
			m = Shaders.material("rocha", {"cor_a": Color(0.24, 0.23, 0.25), "cor_b": Color(0.05, 0.05, 0.06),
					"escala": 0.22, "cor_veios": Color(0.4, 0.8, 1.0), "veios": 0.3})
		"pele":
			m = shader_mat("pele", {})
		"veste0":
			m = shader_mat("tecido", {"cor": Color(0.1, 0.17, 0.38), "cor_b": Color(0.05, 0.08, 0.2)})
		"veste1":
			m = shader_mat("tecido", {"cor": Color(0.05, 0.27, 0.3), "cor_b": Color(0.02, 0.12, 0.15)})
		"veste2":
			m = shader_mat("tecido", {"cor": Color(0.3, 0.1, 0.22), "cor_b": Color(0.14, 0.04, 0.1)})
		"manto":
			m = shader_mat("tecido", {"cor": Color(0.8, 0.84, 0.88), "cor_b": Color(0.5, 0.56, 0.62), "pelo": 1.0,
					"bordado": 0.6, "cor_bordado": Color(0.55, 0.75, 0.95)})
		"adorno":
			m = Modelos.shader_mat("metal_nobre", {"cor": Color(0.74, 0.82, 0.92), "metal": 0.95, "rugos": 0.22,
					"emissao": 0.02, "patina_qtd": 0.0})
		"luz_glacial":
			m = Modelos.brilho(Color(0.5, 0.96, 1.0), 4.0)
		"gelo_prisao":
			m = shader_mat("gelo_vidro", {})
		_:
			m = shader_mat("gelo", {})
	_mats[nome] = m
	return m


## Material de cauda/feixe (aditivo). pontas = 1 apaga as duas extremidades.
static func mat_cauda(cor: Color, energia: float = 1.5, pontas: float = 0.0, velocidade: float = 1.2) -> ShaderMaterial:
	return shader_mat("cauda", {"cor": cor, "cor_ponta": cor.darkened(0.4), "energia": energia, "pontas": pontas,
			"velocidade": velocidade})


static func mat_halo(cor: Color, energia: float = 1.0) -> ShaderMaterial:
	return shader_mat("halo", {"cor": cor, "energia": energia})


# =============================================================================
#  MONTAGEM
# =============================================================================
## Campo do .glb → material. "mapa" troca materiais de campos específicos.
static func _mat_campo(campo: String, mapa: Dictionary) -> Material:
	if mapa.has(campo):
		return mapa[campo] if mapa[campo] is Material else material(str(mapa[campo]))
	match campo:
		"gelo":
			return material("gelo_criatura")
		"luz", "olho", "alerta", "nucleo", "metal", "escuro", "rocha", "cristal", "escamas", "placa", "dente", \
				"membrana", "pele", "manto", "adorno", "cabelo":
			return material(campo)
		"veste":
			return material("veste0")
	return material("gelo")


## Encaixa no pai todas as malhas "<peca>__<campo>". Devolve {campo: MeshInstance3D}.
static func encaixar(pai: Node3D, peca: String, mapa: Dictionary = {}, sombra: bool = true) -> Dictionary:
	var criados := {}
	var h := hd()
	var p := peca + "__"
	for nome in h:
		var s := String(nome)
		if not s.begins_with(p):
			continue
		var campo := s.substr(p.length())
		var mi := MeshInstance3D.new()
		mi.mesh = h[nome]
		mi.material_override = _mat_campo(campo, mapa)
		mi.name = s
		if not sombra or campo in ["luz", "olho", "alerta", "nucleo", "membrana"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pai.add_child(mi)
		criados[campo] = mi
	return criados


static func _pivo(pai: Node3D, nome: String, pos: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = nome
	n.position = pos
	pai.add_child(n)
	return n


## Icosaedro subdividido com faces chapadas (escudos facetados, halos de gelo).
static func icosaedro(subdiv: int = 1) -> ArrayMesh:
	var k := "ico%d" % subdiv
	if _malhas.has(k):
		return _malhas[k]
	var t := (1.0 + sqrt(5.0)) * 0.5
	var v: Array = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var f: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2],
		[10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11],
		[6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var tris: Array = []
	for tr in f:
		tris.append([(v[tr[0]] as Vector3).normalized(), (v[tr[1]] as Vector3).normalized(), (v[tr[2]] as Vector3).normalized()])
	for _i in subdiv:
		var novo: Array = []
		for tr in tris:
			var a: Vector3 = tr[0]
			var b: Vector3 = tr[1]
			var c: Vector3 = tr[2]
			var ab := ((a + b) * 0.5).normalized()
			var bc := ((b + c) * 0.5).normalized()
			var ca := ((c + a) * 0.5).normalized()
			novo.append_array([[a, ab, ca], [b, bc, ab], [c, ca, bc], [ab, bc, ca]])
		tris = novo
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tr in tris:
		var n := ((tr[1] as Vector3) - (tr[0] as Vector3)).cross((tr[2] as Vector3) - (tr[0] as Vector3)).normalized()
		for q in [0, 2, 1]:
			st.set_normal(-n)
			st.set_uv(Vector2((tr[q] as Vector3).x * 0.5 + 0.5, (tr[q] as Vector3).y * 0.5 + 0.5))
			st.add_vertex((tr[q] as Vector3) * 0.5)
	var m := st.commit()
	_malhas[k] = m
	return m


## Tubo aditivo de cauda/feixe: topo (UV.y = 0) na origem, cresce para +Z.
static func malha_cauda(r_cabeca: float, r_ponta: float, comp: float) -> Mesh:
	var k := "cauda%.2f|%.2f|%.1f" % [r_cabeca, r_ponta, comp]
	if _malhas.has(k):
		return _malhas[k]
	var c := CylinderMesh.new()
	c.top_radius = r_cabeca
	c.bottom_radius = r_ponta
	c.height = comp
	c.radial_segments = 20
	c.rings = 6
	c.cap_top = false
	c.cap_bottom = false
	# deita o cilindro: topo em z=0, base em z=+comp
	var am := ArrayMesh.new()
	var arr := c.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var b := Basis(Vector3.RIGHT, -PI * 0.5)
	for i in vs.size():
		vs[i] = b * vs[i] + Vector3(0, 0, comp * 0.5)
		ns[i] = b * ns[i]
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TANGENT] = null
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_malhas[k] = am
	return am


## Cauda de cometa (tubo + halo da coma), presa a um nó; aponta para +Z do pai.
static func cauda(pai: Node3D, raio: float, comp: float, cor: Color = Color(0.55, 0.88, 1.0), energia: float = 1.4) -> Node3D:
	var n := _pivo(pai, "Cauda")
	var mi := MeshInstance3D.new()
	mi.mesh = malha_cauda(raio * 0.9, raio * 3.2, comp)
	mi.material_override = mat_cauda(cor, energia)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = comp * 0.5
	n.add_child(mi)
	var mi2 := MeshInstance3D.new()
	mi2.mesh = malha_cauda(raio * 0.5, raio * 1.4, comp * 0.55)
	mi2.material_override = mat_cauda(Color(0.85, 0.96, 1.0), energia * 0.9, 0.0, 2.0)
	mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi2)
	var h := MeshInstance3D.new()
	h.mesh = Modelos.quad()
	h.material_override = mat_halo(cor, 0.9)
	h.scale = Vector3.ONE * raio * 5.0
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(h)
	return n


# =============================================================================
#  INIMIGOS
# =============================================================================
static func criar(tipo: String) -> Node3D:
	if not disponivel():
		return null
	match tipo:
		# vitrines de teste (--vitrine=hd --script=res://scripts/modelos_glacialis.gd --tipo=...)
		"vitrine_borea":
			var b := chefe("borea")
			if b and b.has_method("posar"):
				b.call("posar", 3.0)
			return b
		"vitrine_fortaleza":
			return chefe("cometa_fortaleza")
		"vitrine_prisao":
			return prisao("gelo")
		"morcego_gelo":
			return morcego()
		"serpe_gelo":
			return serpe()
		"golem_gelo":
			return golem()
		"torre_gelo":
			return torre()
		"estilhaco_gelo":
			return estilhaco()
		"cometa":
			return cometa(randi() % 3, true)
	return null


## MORCEGO DE CRISTAL: corpo de gelo lapidado, asas de membrana de gelo.
static func morcego() -> Node3D:
	var r := Node3D.new()
	var e := _pivo(r, "Escala")
	e.scale = Vector3.ONE * 1.3
	encaixar(e, "morcego_corpo", {"gelo": "gelo_criatura"}, false)
	var asas: Array = []
	for lado in [1.0, -1.0]:
		var a := _pivo(e, "Asa" + ("D" if lado > 0 else "E"), Vector3(0.24 * lado, 0.12, -0.2))
		encaixar(a, "morcego_asa_d" if lado > 0 else "morcego_asa_e", {}, false)
		asas.append([a, lado])
	r.set_meta("anim_asas", asas)
	r.set_meta("velocidade_asas", 13.0)
	return r


## SERPE DE GELO: cabeça de dragão e gomos de escamas que ondulam.
class Serpe extends Node3D:
	var gomos: Array = []
	var t := 0.0
	var fase_anim := 0.0

	func _ready() -> void:
		fase_anim = randf() * TAU

	func _physics_process(delta: float) -> void:
		t += delta
		var x_ant := 0.0
		var y_ant := 0.0
		var z := 0.05
		for i in gomos.size():
			var g := gomos[i] as Node3D
			var fase := t * 7.0 + fase_anim - i * 0.75
			var x := sin(fase) * (0.12 + i * 0.07)
			var y := sin(fase * 0.5 + 1.0) * (0.05 + i * 0.02)
			g.position = Vector3(x, y, z)
			g.rotation = Vector3(-(y - y_ant) * 0.8, -(x - x_ant) * 1.4 + 0.0, sin(fase) * 0.1)
			x_ant = x
			y_ant = y
			z += 1.08


static func serpe() -> Node3D:
	var r := Serpe.new()
	var cab := _pivo(r, "Cabeca", Vector3(0, 0, -0.4))
	encaixar(cab, "serpe_cabeca", {"escamas": "escamas", "cristal": "cristal"}, true)
	var corpo := _pivo(r, "Corpo", Vector3(0, 0, -0.4))
	for i in 6:
		var g := _pivo(corpo, "Gomo%d" % i)
		var tipo: int = [0, 0, 1, 1, 2, 2][i]
		encaixar(g, "serpe_gomo%d" % tipo, {"escamas": "escamas", "cristal": "cristal"}, i < 2)
		if i == 4:
			g.scale = Vector3(0.85, 0.85, 0.9)
		r.gomos.append(g)
	return r


## GOLEM DE GELO: rocha partida coberta de gelo, caminha pelo fundo do cânion.
static func golem() -> Node3D:
	var r := Node3D.new()
	var e := _pivo(r, "Escala")
	e.scale = Vector3.ONE * 0.78
	var quadril := _pivo(e, "Quadril", Vector3(0, 4.2, 0))
	encaixar(quadril, "golem_quadril", {"gelo": "gelo_crosta"})
	var torso := _pivo(e, "Torso", Vector3(0, 4.55, 0))
	encaixar(torso, "golem_torso", {"gelo": "gelo_criatura"})
	var pernas: Array = []
	for lado in [1.0, -1.0]:
		var coxa := _pivo(e, "Coxa", Vector3(0.9 * lado, 4.1, 0))
		encaixar(coxa, "golem_coxa_d" if lado > 0 else "golem_coxa_e", {"gelo": "gelo_crosta"})
		var canela := _pivo(coxa, "Canela", Vector3(0, -2.0, -0.3))
		encaixar(canela, "golem_canela_d" if lado > 0 else "golem_canela_e", {"gelo": "gelo_crosta"})
		pernas.append([coxa, canela, lado])
	r.set_meta("anim_pernas", pernas)
	r.set_meta("centro", Vector3(0, 3.4, 0))
	return r


## TORRE DE GELO: monte de gelo ancorado pela Legião, agulha de cristal que gira.
static func torre() -> Node3D:
	var r := Node3D.new()
	encaixar(r, "torre_base", {"gelo": "gelo_cenario"})
	var cab := _pivo(r, "Cabeca", Vector3(0, 2.6, 0))
	encaixar(cab, "torre_cabeca", {"cristal": "cristal_brilho"}, false)
	r.set_meta("virar", false)
	r.set_meta("cabeca", cab)
	r.set_meta("centro", Vector3(0, 1.8, 0))
	return r


## ESTILHAÇO: mina de lâminas de gelo em volta de um núcleo aceso.
static func estilhaco() -> Node3D:
	var r := Node3D.new()
	var giro := _pivo(r, "Giro")
	encaixar(giro, "estilhaco", {"cristal": "cristal"}, false)
	r.set_meta("virar", false)
	r.set_meta("anim_rotor", giro)
	r.set_meta("anim_pulso", giro)
	return r


## Cometa: núcleo de rocha e gelo com cauda de gás. Inimigo kamikaze da rota
## (a frente -Z vai na direção do movimento; a cauda fica para trás, em +Z).
static func cometa(variante: int, com_cauda: bool = true, escala: float = 2.0) -> Node3D:
	var r := Node3D.new()
	var giro := _pivo(r, "Giro")
	giro.scale = Vector3.ONE * escala
	encaixar(giro, "cometa%d" % (variante % 3), {"rocha": "rocha_cometa", "gelo": "gelo_criatura"}, false)
	if com_cauda:
		cauda(r, escala * 0.8, escala * 16.0)
	r.set_meta("virar", true)
	r.set_meta("anim_tentaculos", giro)
	return r


# =============================================================================
#  PRISÃO: bloco de gelo com três Glaciais adultos presos
# =============================================================================
## Um Glacial: corpo (pose 0 parado, 1 braço erguido contra o gelo, 2 encolhido)
## e cabeça (0 masculina, cabelos curtos; 1 feminina, cabelos longos).
static func glacial(pose: int, cabeca: int, veste: int) -> Node3D:
	var g := Node3D.new()
	var mapa := {"veste": "veste%d" % (veste % 3), "luz": "luz_glacial"}
	encaixar(g, "glacial_corpo%d" % pose, mapa, false)
	var c := _pivo(g, "Cabeca", Vector3(0, 1.7, 0))
	encaixar(c, "glacial_cabeca%d" % cabeca, {"cabelo": "cabelo", "luz": "luz_glacial"}, false)
	return g


static func prisao(tema: String) -> Node3D:
	if tema != "gelo" or not disponivel():
		return null
	var r := Node3D.new()
	r.name = "PrisaoGlacial"
	# os presos ficam dentro (opacos); o bloco refrata a imagem deles
	var dentro := _pivo(r, "Presos")
	var arranjo := [
		[Vector3(0.0, -2.0, -0.45), 0.0, 1, 0, 0],
		[Vector3(-1.05, -2.05, 0.4), 0.42, 0, 1, 1],
		[Vector3(1.05, -2.0, 0.35), -0.38, 2, 0, 2],
	]
	var sorteio := randi() % 3
	for i in arranjo.size():
		var a: Array = arranjo[i]
		var gl := glacial(int(a[2]), (int(a[3]) + sorteio) % 2, int(a[4]) + sorteio)
		gl.position = a[0]
		gl.rotation.y = PI + float(a[1])
		gl.scale = Vector3.ONE * 1.32
		dentro.add_child(gl)
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.55, 0.9, 1.0)
	luz.light_energy = 1.6
	luz.omni_range = 6.5
	luz.shadow_enabled = false
	luz.position = Vector3(0, 0.6, 1.6)
	r.add_child(luz)
	var bloco := encaixar(r, "prisao", {"gelo": "gelo_prisao"}, false)
	if bloco.has("gelo"):
		(bloco["gelo"] as MeshInstance3D).sorting_offset = 2.0
	# corrente que sobe até o teto da caverna (ou some no céu)
	var cor := _pivo(r, "Corrente", Vector3(0, 3.5, 0))
	encaixar(cor, "corrente", {"metal": "escuro"}, false)
	var pisca: Array = []
	for d in [Vector3(1.2, 2.95, 0.6), Vector3(-1.2, -2.95, 0.6)]:
		var p := MeshInstance3D.new()
		p.mesh = Modelos.quad()
		p.material_override = mat_halo(Color(1.0, 0.18, 0.1), 2.0)
		p.scale = Vector3.ONE * 0.9
		p.position = d
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_child(p)
		pisca.append(p)
	var tw := r.create_tween().set_loops()
	for p in pisca:
		tw.tween_callback((p as Node3D).set_visible.bind(false)).set_delay(0.5)
		tw.tween_callback((p as Node3D).set_visible.bind(true)).set_delay(0.5)
	return r


# =============================================================================
#  CHEFES
# =============================================================================
static func chefe(tipo: String) -> Node3D:
	if not disponivel():
		return null
	match tipo:
		"borea":
			return borea()
		"cometa_fortaleza":
			return fortaleza()
	return null


static func _escudo(pai: Node3D, raio: float, cor: Color, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = icosaedro(1)
	mi.material_override = Modelos.shader_mat("escudo", {"cor": cor, "intensidade": 0.8})
	mi.scale = Vector3.ONE * raio * 2.0
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	return mi


static func _area_corpo(pai: Node3D, entidade: Object, raio: float, pos: Vector3) -> Area3D:
	var a := Area3D.new()
	a.collision_layer = GameData.CAMADA_OBSTACULO
	a.collision_mask = 0
	a.monitoring = false
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = raio
	cs.shape = s
	cs.position = pos
	a.add_child(cs)
	pai.add_child(a)
	a.set_meta("entidade", entidade)
	return a


# -----------------------------------------------------------------------------
#  BÓREA, A SERPENTE DO INVERNO
# -----------------------------------------------------------------------------
const BOREA_R0 := [2.0, 1.72, 1.4, 1.05]
const BOREA_L := [4.4, 4.2, 3.8, 3.4]
const BOREA_SEQ := [0, 0, 0, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3]
const BOREA_CRISTAIS := [2, 5, 8, 11]


## Serpente-dragão colossal (~70 m): cabeça com coroa da Legião, gomos de
## escamas imbricadas com cristais (pontos fracos), barbatanas de membrana e
## o núcleo de controle cravado na testa. O corpo segue a cabeça como uma
## trilha (cada gomo na distância certa ao longo do rastro), ondulando no ar.
class Borea extends Node3D:
	var cabeca: Node3D
	var mandibula: Node3D
	var segs: Array = []
	var espacos: Array = []
	var cauda_no: Node3D
	var asas: Array = []
	var olhos: Array = []
	var areas: Array = []
	var areas_cabeca: Area3D
	var area_cauda: Area3D
	var sopro_part: GPUParticles3D
	var chefe: Chefe
	var t := 0.0
	var boca := 0.0
	var sopro := 0.0
	var sopro_cd := 0.0
	var sopro_lado := 1.0
	var abraco := 0.0
	var abraco_t := -1.0
	var abraco_centro := Vector3.ZERO
	var abraco_raio := 17.0
	var empinar := 0.0
	var alvo_olhar := Vector3(0.0, 0.0, -60.0)
	var _pts: PackedVector3Array = PackedVector3Array()
	var _arco: PackedFloat32Array = PackedFloat32Array()
	var _juntas: Array = []
	const AMOSTRAS := 120
	const DERIVA := 9.5

	func _ready() -> void:
		_pts.resize(AMOSTRAS)
		_arco.resize(AMOSTRAS)

	## Corpo do chefe: absorve tiros (faísca) e machuca quem encostar.
	func receber_dano(_qtd: float, ponto: Vector3 = Vector3.ZERO) -> void:
		if chefe:
			Efeitos.faisca(chefe.fase, ponto, Color(0.7, 0.9, 1.0))

	func dano_colisao() -> float:
		return 30.0

	## Caminho da cabeça no modo "nadando" (espaço local do modelo).
	func _cabeca_em(tt: float) -> Vector3:
		return Vector3(sin(tt * 0.55) * 7.5 + sin(tt * 0.23 + 1.3) * 3.5, sin(tt * 0.8 + 1.0) * 2.8 + sin(tt * 0.31) * 1.5, 0.0)

	## Rastro: a posição que a cabeça teve há "tau" segundos, levada pela correnteza.
	func _rastro(tau: float) -> Vector3:
		var p := _cabeca_em(t - tau)
		var k := minf(tau / 1.5, 1.0)
		p.y += sin(tau * 1.7 - t * 2.2) * 1.3 * k
		p.z += tau * DERIVA
		return p

	func _posicao_em_arco(s: float) -> Vector3:
		if s <= 0.0:
			return _pts[0]
		for i in range(1, AMOSTRAS):
			if _arco[i] >= s:
				var a := _arco[i - 1]
				var k := (s - a) / maxf(_arco[i] - a, 0.0001)
				return _pts[i - 1].lerp(_pts[i], k)
		var dir := (_pts[AMOSTRAS - 1] - _pts[AMOSTRAS - 2]).normalized()
		return _pts[AMOSTRAS - 1] + dir * (s - _arco[AMOSTRAS - 1])

	func _posicao_abraco(s: float, total: float) -> Vector3:
		var ang := 1.2 + s / abraco_raio * 1.05
		return abraco_centro + Vector3(cos(ang) * abraco_raio, sin(ang) * abraco_raio * 0.82, (s - total * 0.5) * 0.11)

	func animar(c: Chefe, delta: float) -> void:
		chefe = c
		t += delta
		alvo_olhar = to_local(c.fase.jogador.global_position)
		# abraço (enrolar o jogador)
		if abraco_t >= 0.0:
			abraco_t += delta
			var jog := c.fase.jogador
			var centro_mundo := Vector3(0.0, c.fase.altura_trilho + 0.5, jog.global_position.z - 2.0)
			abraco_centro = abraco_centro.lerp(to_local(centro_mundo), 1.0 - exp(-2.0 * delta))
			if abraco_t < 2.2:
				abraco = smoothstep(0.0, 2.2, abraco_t)
				abraco_raio = 17.0
			elif abraco_t < 6.0:
				abraco = 1.0
				abraco_raio = lerpf(17.0, 10.5, smoothstep(2.2, 5.6, abraco_t))
			elif abraco_t < 6.1:
				_soltar_abraco(c)
				abraco_t = 6.1
			elif abraco_t < 8.4:
				abraco = 1.0 - smoothstep(6.1, 8.4, abraco_t)
				abraco_raio = lerpf(10.5, 20.0, smoothstep(6.1, 7.2, abraco_t))
			else:
				abraco = 0.0
				abraco_t = -1.0
		_montar(delta, c.furioso)
		_processar_sopro(c, delta)

	## Pose parada para a vitrine (--vitrine=hd --tipo=vitrine_borea).
	func posar(tempo: float) -> void:
		if _pts.size() != AMOSTRAS:
			_pts.resize(AMOSTRAS)
			_arco.resize(AMOSTRAS)
		t = tempo
		alvo_olhar = Vector3(0.0, 2.0, -60.0)
		_montar(10.0, false)

	## Corpo inteiro a partir do rastro da cabeça (e do abraço, se houver).
	func _montar(delta: float, furioso: bool) -> void:
		# rastro amostrado e comprimento de arco
		var dt := 8.5 / float(AMOSTRAS - 1)
		var acum := 0.0
		for i in AMOSTRAS:
			_pts[i] = _rastro(i * dt)
			if i > 0:
				acum += _pts[i].distance_to(_pts[i - 1])
			_arco[i] = acum
		# juntas ao longo do corpo
		var total := 1.0
		for e in espacos:
			total += float(e)
		var s := 0.0
		_juntas.clear()
		var n_juntas := segs.size() + 2
		for i in n_juntas:
			var p := _posicao_em_arco(s)
			if abraco > 0.0:
				var k := clampf(abraco * 1.35 - float(i) / n_juntas * 0.35, 0.0, 1.0)
				k = k * k * (3.0 - 2.0 * k)
				p = p.lerp(_posicao_abraco(s, total), k)
			_juntas.append(p)
			s += 1.0 if i == 0 else (float(espacos[i - 1]) if i - 1 < espacos.size() else 3.0)
		# gomos
		for i in segs.size():
			var g := segs[i] as Node3D
			var a: Vector3 = _juntas[i + 1]
			var b: Vector3 = _juntas[i + 2]
			var z := (b - a).normalized()
			var lado := Vector3.UP.cross(z).normalized()
			if lado.length() < 0.5:
				lado = Vector3.RIGHT
			var cima := z.cross(lado).normalized()
			var curva := 0.0
			if i + 3 < _juntas.size():
				var z2: Vector3 = ((_juntas[i + 3] as Vector3) - b).normalized()
				curva = clampf(z.cross(z2).y * 2.5, -0.6, 0.6)
			var base := Basis(lado, cima, z).rotated(z, curva * (1.0 - abraco))
			if abraco > 0.0:
				var radial := (a - abraco_centro)
				radial.z = 0.0
				if radial.length() > 0.1:
					var cima2 := radial.normalized()
					var lado2 := cima2.cross(z).normalized()
					if lado2.length() > 0.5:
						base = base.slerp(Basis(lado2, z.cross(lado2).normalized(), z).orthonormalized(), abraco)
			g.transform = Transform3D(base.orthonormalized(), a)
		# cauda
		var ultimo: Vector3 = _juntas[_juntas.size() - 1]
		var penult: Vector3 = _juntas[_juntas.size() - 2]
		var zc := (ultimo - penult).normalized()
		var lc := Vector3.UP.cross(zc).normalized()
		cauda_no.transform = Transform3D(Basis(lc, zc.cross(lc).normalized(), zc).orthonormalized(), ultimo)
		cauda_no.rotate_object_local(Vector3.FORWARD, sin(t * 2.0) * 0.4)
		# cabeça: segue o pescoço e olha para o jogador
		var nuca: Vector3 = _juntas[0]
		var pescoco: Vector3 = _juntas[1]
		var frente := (nuca - pescoco).normalized()
		var alvo := alvo_olhar - nuca
		var olhar := frente.slerp(alvo.normalized(), 0.55 * (1.0 - abraco * 0.5)) if alvo.length() > 1.0 else frente
		olhar = (olhar + Vector3(0, 0.22 * empinar + (0.12 if furioso else 0.0), 0)).normalized()
		var bz := -olhar
		var bx := Vector3.UP.cross(bz).normalized()
		var bc := Basis(bx, bz.cross(bx).normalized(), bz).orthonormalized()
		var q := cabeca.basis.get_rotation_quaternion().slerp(bc.get_rotation_quaternion(), 1.0 - exp(-5.0 * delta))
		cabeca.transform = Transform3D(Basis(q), nuca)
		# mandíbula
		var alvo_boca := 0.1 + sin(t * 1.3) * 0.06 + (0.25 if furioso else 0.0)
		if sopro > 0.0 or abraco > 0.3:
			alvo_boca = 0.75
		boca = lerpf(boca, alvo_boca, 1.0 - exp(-6.0 * delta))
		mandibula.rotation.x = -boca * 0.62
		empinar = lerpf(empinar, 1.0 if sopro > 0.0 else 0.0, 1.0 - exp(-2.0 * delta))
		# barbatanas
		for par in asas:
			var lado2 := float(par[1])
			(par[0] as Node3D).rotation = Vector3(sin(t * 1.4) * 0.12, 0.0, (sin(t * 1.7 + lado2) * 0.38 + 0.12 + abraco * 0.5) * lado2)
		# olhos e brilho de fúria
		for o in olhos:
			(o as Node3D).scale = Vector3.ONE * (1.0 + (0.25 if furioso else 0.0) + sin(t * 9.0) * 0.04)

	# ------------------------------------------------------------------ ataques
	func ataque(c: Chefe, nome: String) -> void:
		chefe = c
		if Game.args.has("depurar"):
			print("DEPURAR ataque ", nome, " furioso=", c.furioso)
		match nome:
			"estilhacos":
				_estilhacos(c)
			"sopro":
				sopro = 2.4
				sopro_cd = 0.55
				sopro_lado = -1.0 if randf() < 0.5 else 1.0
				c.fase.hud.aviso_curto("SOPRO CONGELANTE!", Color(0.5, 0.9, 1.0))
				Game.sfx.tocar("sopro", 0.0, 0.0)
			"chuva":
				_chuva(c)
			"abraco":
				if abraco_t < 0.0:
					abraco_t = 0.0
					abraco_centro = to_local(c.fase.jogador.global_position)
					c.fase.hud.aviso("BÓREA ESTÁ SE ENROLANDO! FIQUE NO CENTRO!", UI.COR_PERIGO, 2.5)
					Game.sfx.tocar("braam", 0.0, 0.0)
					c.fase.tremer(0.6)
			_:
				_estilhacos(c)

	func _origens_cristais() -> Array:
		var out: Array = []
		for p in c_partes():
			if not (p as ParteChefe).destruida:
				out.append((p as Node3D).global_position)
		if out.is_empty():
			out.append(cabeca.global_position + cabeca.global_basis.z * -6.0)
		return out

	func c_partes() -> Array:
		return chefe.partes if chefe else []

	## Explosão de estilhaços: anéis de lascas saindo dos cristais do corpo.
	func _estilhacos(c: Chefe) -> void:
		var jog := c.fase.jogador.global_position
		for o in _origens_cristais():
			var frente := (jog - (o as Vector3)).normalized()
			var lado := frente.cross(Vector3.UP).normalized()
			var cima := lado.cross(frente).normalized()
			var n := 12 if c.furioso else 9
			for i in n:
				var a := TAU * i / n + randf() * 0.2
				var d := (frente + (lado * cos(a) + cima * sin(a)) * 0.42).normalized()
				c.fase.projeteis.disparar_inimigo(o, d * 30.0, 10.0, "bola_azul")
			Efeitos.faisca(c.fase, o, Color(0.6, 0.95, 1.0))
		Game.sfx.tocar("tink", -2.0, 0.0)
		Game.sfx.tocar("laser_inimigo", -4.0)

	## Sopro em leque: jato de projéteis varrendo de um lado ao outro.
	func _processar_sopro(c: Chefe, delta: float) -> void:
		if sopro <= 0.0:
			if sopro_part and sopro_part.emitting:
				sopro_part.emitting = false
			return
		sopro -= delta
		if sopro_cd > 0.0:
			sopro_cd -= delta
			return
		if sopro_part and not sopro_part.emitting:
			sopro_part.emitting = true
		var boca_p := mandibula.global_position + cabeca.global_basis.z * -5.0 + cabeca.global_basis.y * 0.4
		var jog := c.fase.jogador.global_position
		var prog := clampf(1.0 - sopro / 1.85, 0.0, 1.0)
		var ang := deg_to_rad(lerpf(-38.0, 38.0, prog) * sopro_lado)
		var frente := (jog - boca_p).normalized()
		for k in (3 if c.furioso else 2):
			var d := frente.rotated(Vector3.UP, ang + randf_range(-0.06, 0.06)).rotated(frente.cross(Vector3.UP).normalized(), randf_range(-0.12, 0.12))
			c.fase.projeteis.disparar_inimigo(boca_p, d * randf_range(34.0, 42.0), 9.0, "bola_azul")
		sopro_cd = 0.05

	## Chuva de estalactites: o rugido derruba pingentes gigantes no caminho.
	func _chuva(c: Chefe) -> void:
		c.fase.hud.aviso_curto("CHUVA DE ESTALACTITES!", UI.COR_PERIGO)
		Game.sfx.tocar("braam", -3.0, 0.0)
		c.fase.tremer(0.8)
		var f := c.fase
		var n := 12 if c.furioso else 9
		for i in n:
			var s := randf_range(3.5, 6.0)
			var vis := Node3D.new()
			var e := Node3D.new()
			e.scale = Vector3(s * 0.8, s * 1.6, s * 0.8)
			vis.add_child(e)
			ModelosGlacialis.encaixar(e, "pingente%d" % (i % 2), {"gelo": "cristal"}, false)
			var x := randf_range(-f.limite_x - 2.0, f.limite_x + 2.0)
			var dz := randf_range(55.0, 150.0)
			var pos := Vector3(x, f.altura_trilho + 36.0 + randf_range(0.0, 10.0), f.trilho.position.z - dz)
			var o := f.criar_obstaculo(pos, vis, [Obstaculo.cilindro(s * 0.32, s * 1.4, Vector3(0, -s * 0.75, 0))], null, 2.0, 22.0)
			o.deriva = Vector3(randf_range(-1.5, 1.5), -randf_range(24.0, 30.0), 0.0)
			o.rotacao = Vector3(0, randf_range(-0.6, 0.6), 0)
			o.pontos = 25
			f.get_tree().create_timer(6.0, false).timeout.connect(o.queue_free)

	func _soltar_abraco(c: Chefe) -> void:
		var centro := to_global(abraco_centro)
		for i in range(0, segs.size(), 2):
			var o := (segs[i] as Node3D).global_position
			var d := (centro - o).normalized()
			for k in 2:
				var dd := d.rotated(Vector3.FORWARD, randf_range(-0.25, 0.25))
				c.fase.projeteis.disparar_inimigo(o + dd * 2.5, dd * 24.0, 10.0, "bola_azul")
		c.fase.tremer(0.5)
		Game.sfx.tocar("giro", -2.0, 0.0)


static func borea() -> Node3D:
	var r := Borea.new()
	r.name = "Borea"
	var mapa_esc := {"escamas": "escamas", "placa": "placa", "cristal": "cristal", "dente": "dente",
		"metal": "metal", "alerta": "alerta_armada", "olho": "olho", "luz": "luz"}
	# cabeça e mandíbula
	r.cabeca = _pivo(r, "Cabeca")
	encaixar(r.cabeca, "borea_cabeca", mapa_esc)
	r.mandibula = _pivo(r.cabeca, "Mandibula", Vector3(0, -0.5, -0.9))
	encaixar(r.mandibula, "borea_mandibula", mapa_esc)
	for lado in [-1.0, 1.0]:
		var h := MeshInstance3D.new()
		h.mesh = Modelos.quad()
		h.material_override = mat_halo(Color(0.45, 0.9, 1.0), 2.2)
		h.position = Vector3(1.0 * lado, 0.84, -2.85)
		h.scale = Vector3.ONE * 1.5
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.cabeca.add_child(h)
		r.olhos.append(h)
	# núcleo de controle da Legião cravado na testa, sob a coroa
	var nuc := _pivo(r.cabeca, "Nucleo", Vector3(0, 1.75, -2.45))
	var nuc_m := _pivo(nuc, "Gema")
	nuc_m.basis = Modelos.basis_y(Vector3(0, 0.78, -0.62)) * Basis.from_scale(Vector3.ONE * 0.62)
	nuc_m.position = Vector3(0, -0.45, 0.2)
	encaixar(nuc_m, "borea_nucleo", {"nucleo": "nucleo_armada", "metal": "metal", "escuro": "escuro", "alerta": "alerta_armada"})
	var escudo := _escudo(r.cabeca, 1.25, Color(0.45, 0.9, 1.0), Vector3(0, 1.6, -2.35))
	# partículas do sopro (névoa gelada saindo da boca)
	var sp := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -0.1, -1)
	pm.spread = 16.0
	pm.initial_velocity_min = 30.0
	pm.initial_velocity_max = 48.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 1.5
	pm.scale_max = 4.5
	pm.damping_min = 4.0
	pm.damping_max = 8.0
	var g := Gradient.new()
	g.set_color(0, Color(0.8, 0.95, 1.0, 0.0))
	g.add_point(0.15, Color(0.8, 0.95, 1.0, 0.55))
	g.set_color(g.get_point_count() - 1, Color(0.6, 0.85, 1.0, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	sp.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 1.6
	var mq := StandardMaterial3D.new()
	mq.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mq.vertex_color_use_as_albedo = true
	mq.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mq.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mq.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mq.albedo_texture = Efeitos.textura_suave()
	q.material = mq
	sp.draw_pass_1 = q
	sp.amount = 160
	sp.lifetime = 1.4
	sp.emitting = false
	sp.local_coords = false
	sp.position = Vector3(0, -0.2, -5.6)
	sp.visibility_aabb = AABB(Vector3(-40, -40, -90), Vector3(80, 80, 100))
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.cabeca.add_child(sp)
	r.sopro_part = sp
	# corpo
	var fracos: Array = []
	for i in BOREA_SEQ.size():
		var tipo: int = BOREA_SEQ[i]
		var g2 := _pivo(r, "Gomo%d" % i)
		encaixar(g2, "borea_seg%d" % tipo, mapa_esc, i < 6)
		r.segs.append(g2)
		r.espacos.append(float(BOREA_L[tipo]) * 0.9)
		var raio: float = BOREA_R0[tipo]
		r.areas.append(_area_corpo(g2, r, raio * 0.92, Vector3(0, 0, float(BOREA_L[tipo]) * 0.5)))
		if i in BOREA_CRISTAIS:
			var no := _pivo(g2, "Cristal%d" % i, Vector3(0, raio * 0.85 + 1.1, float(BOREA_L[tipo]) * 0.42))
			var cm := _pivo(no, "Malha", Vector3(0, -1.1, 0))
			cm.scale = Vector3.ONE * (1.25 if i < 6 else 1.0)
			encaixar(cm, "borea_cristal", {"cristal": "cristal_brilho", "nucleo": "nucleo", "metal": "metal", "alerta": "alerta_armada"})
			fracos.append({"no": no, "hp": 32.0, "raio": 2.3})
		if i == 0:
			for lado in [1.0, -1.0]:
				var asa := _pivo(g2, "Barbatana", Vector3(1.55 * lado, 0.9, 0.9))
				encaixar(asa, "borea_asa_d" if lado > 0 else "borea_asa_e", {"membrana": "membrana_borea", "cristal": "cristal"}, false)
				r.asas.append([asa, lado])
		if i == 3:
			for lado in [1.0, -1.0]:
				var asa2 := _pivo(g2, "Barbatana2", Vector3(1.3 * lado, 0.7, 1.0))
				asa2.scale = Vector3.ONE * 0.62
				encaixar(asa2, "borea_asa_d" if lado > 0 else "borea_asa_e", {"membrana": "membrana_borea", "cristal": "cristal"}, false)
				r.asas.append([asa2, lado])
	r.cauda_no = _pivo(r, "Cauda")
	encaixar(r.cauda_no, "borea_cauda", mapa_esc, false)
	r.area_cauda = _area_corpo(r.cauda_no, r, 1.0, Vector3(0, 0, 2.0))
	r.areas_cabeca = _area_corpo(r.cabeca, r, 2.0, Vector3(0, 0.5, -1.8))
	_area_corpo(r.cabeca, r, 1.25, Vector3(0, 0.1, -4.6))
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": nuc, "hp": 110.0, "raio": 2.0})
	r.set_meta("escudo", escudo)
	# posição inicial razoável antes do primeiro quadro
	for i in r.segs.size():
		(r.segs[i] as Node3D).position = Vector3(0, 0, 1.0 + i * 3.8)
	r.cauda_no.position = Vector3(0, 0, 1.0 + r.segs.size() * 3.8)
	return r


# -----------------------------------------------------------------------------
#  COMETA-FORTALEZA (Armada Suprema)
# -----------------------------------------------------------------------------
## Bases dos canhões na escultura (impressas pelo glacialis.py): posição, normal.
const FORTALEZA_CANHOES := [
	[Vector3(-3.90, 2.83, -6.29), Vector3(-0.492, 0.357, -0.794)],
	[Vector3(4.83, 3.51, -7.79), Vector3(0.492, 0.357, -0.794)],
	[Vector3(-5.53, -1.73, -6.91), Vector3(-0.613, -0.192, -0.766)],
	[Vector3(5.04, -1.57, -6.29), Vector3(0.613, -0.192, -0.766)],
	[Vector3(-1.77, 4.05, -5.06), Vector3(-0.264, 0.603, -0.753)],
	[Vector3(2.71, 6.19, -7.74), Vector3(0.264, 0.603, -0.753)],
]
const FORTALEZA_REATOR := Vector3(0, 3.2, -7.9)


class Fortaleza extends Node3D:
	var torres: Array = []   # [pivô, canhão, normal, ParteChefe?]
	var reator: Node3D
	var feixe: MeshInstance3D
	var feixe_mira: MeshInstance3D
	var feixe_area: Area3D
	var feixe_forma: BoxShape3D
	var feixe_cs: CollisionShape3D
	var brilho_reator: MeshInstance3D
	var cauda_no: Node3D
	var chefe: Chefe
	var t := 0.0
	var salva := 0
	var salva_cd := 0.0
	var feixe_t := -1.0
	var feixe_y := 0.0
	var feixe_lado := 1.0

	func receber_dano(_qtd: float, ponto: Vector3 = Vector3.ZERO) -> void:
		if chefe:
			Efeitos.faisca(chefe.fase, ponto, Color(1.0, 0.6, 0.5))

	func dano_colisao() -> float:
		return 32.0

	## ParteChefe de uma torre (o Chefe cria uma por ponto fraco).
	func _parte_de(no: Node) -> ParteChefe:
		for p in no.get_children():
			if p is ParteChefe:
				return p
		return null

	func animar(c: Chefe, delta: float) -> void:
		chefe = c
		t += delta
		var jog := c.fase.jogador.global_position
		# torres miram no jogador (giram em volta da própria normal)
		for tr in torres:
			var piv := tr[0] as Node3D
			var can := tr[1] as Node3D
			if not is_instance_valid(can):
				continue
			var v := piv.to_local(jog)
			v.y = 0.0
			if v.length() > 0.1:
				var yaw := atan2(-v.x, -v.z)
				can.rotation.y = lerp_angle(can.rotation.y, yaw, 1.0 - exp(-4.0 * delta))
		# salva em andamento
		if salva > 0:
			salva_cd -= delta
			if salva_cd <= 0.0:
				salva -= 1
				salva_cd = 0.16
				for tr in torres:
					var parte := _parte_de(tr[3] as Node)
					if parte == null or parte.destruida:
						continue
					var can := tr[1] as Node3D
					var o := can.global_position + can.global_basis.y * 1.6 * c.modelo.scale.x - can.global_basis.z * 4.0 * c.modelo.scale.x
					var t_voo := o.distance_to(jog) / (60.0 + c.fase.velocidade_atual)
					var prev := jog + Vector3(c.fase.jogador.vel.x, c.fase.jogador.vel.y, 0) * t_voo * 0.7
					c.fase.projeteis.disparar_inimigo(o, (prev - o).normalized() * 60.0, 11.0, "bola_roxa")
				Game.sfx.tocar("laser_inimigo", -5.0)
		_processar_feixe(c, delta)
		# reator pulsa mais forte quando exposto
		if brilho_reator:
			var exposto := 1.6 if c.furioso else 1.0
			brilho_reator.scale = Vector3.ONE * (7.0 + sin(t * 6.0) * 0.6) * exposto
		if cauda_no and cauda_no.get_child_count() > 0:
			(cauda_no.get_child(0) as Node3D).rotation.z = t * 0.15

	func ataque(c: Chefe, nome: String) -> void:
		chefe = c
		if Game.args.has("depurar"):
			print("DEPURAR ataque ", nome, " furioso=", c.furioso)
		match nome:
			"salva":
				salva = 4 if c.furioso else 3
				salva_cd = 0.3
			"chuva_cometas":
				_chuva_cometas(c)
			"feixe":
				if feixe_t < 0.0:
					feixe_t = 0.0
					feixe_y = c.fase.jogador.global_position.y
					feixe_lado = -1.0 if randf() < 0.5 else 1.0
					c.fase.hud.aviso("FEIXE DO REATOR! SAIA DA LINHA!", UI.COR_PERIGO, 2.0)
					Game.sfx.tocar("alerta", -4.0, 0.0)
			_:
				salva = 3
				salva_cd = 0.2

	## Cometas arrancados do rio e lançados contra o caminho do jogador.
	func _chuva_cometas(c: Chefe) -> void:
		var f := c.fase
		f.hud.aviso_curto("CHUVA DE COMETAS!", UI.COR_PERIGO)
		Game.sfx.tocar("giro", -2.0, 0.0)
		var n := 8 if c.furioso else 6
		for i in n:
			var s := randf_range(1.3, 2.0)
			var vis := ModelosGlacialis.cometa(randi() % 3, true, s)
			var pos := global_position + Vector3(randf_range(-18.0, 18.0), randf_range(-10.0, 14.0), 12.0)
			var t_voo := randf_range(1.6, 2.6)
			var alvo := Vector3(randf_range(-f.limite_x, f.limite_x), f.altura_trilho + randf_range(f.limite_y_min, f.limite_y_max),
					f.trilho.position.z - f.velocidade_atual * t_voo)
			var vel := (alvo - pos) / t_voo
			vis.basis = Basis.looking_at(vel.normalized(), Vector3.UP)
			var o := f.criar_obstaculo(pos, vis, [Obstaculo.esfera(s * 1.1)], null, 3.0, 20.0)
			o.deriva = vel
			o.pontos = 60
			f.get_tree().create_timer(5.0, false).timeout.connect(o.queue_free)

	## Feixe do reator: carrega (mira fina piscando) e varre o corredor na
	## altura em que o jogador estava; suba ou desça para escapar.
	func _processar_feixe(c: Chefe, delta: float) -> void:
		if feixe_t < 0.0:
			return
		feixe_t += delta
		var origem := reator.global_position
		var f := c.fase
		var k := 0.0
		var ativo := feixe_t > 1.3 and feixe_t < 3.4
		if feixe_t <= 1.3:
			k = 0.0
		else:
			k = clampf((feixe_t - 1.3) / 2.1, 0.0, 1.0)
		var x := lerpf(-f.limite_x - 6.0, f.limite_x + 6.0, k) * feixe_lado
		var alvo := Vector3(x, feixe_y, f.trilho.position.z + 6.0)
		var dir := alvo - origem
		var comp := dir.length() + 30.0
		var b := Basis.looking_at(-dir.normalized(), Vector3.UP)
		feixe_mira.visible = feixe_t <= 1.3 and int(feixe_t * 12.0) % 2 == 0
		feixe.visible = ativo
		for mi in [feixe, feixe_mira]:
			var m := mi as MeshInstance3D
			m.global_transform = Transform3D(b * Basis.from_scale(Vector3(1.0, 1.0, comp / 100.0)), origem)
		feixe_cs.disabled = not ativo
		if ativo:
			feixe_area.global_transform = Transform3D(b, origem)
			feixe_forma.size = Vector3(2.4, 2.4, comp)
			feixe_cs.position = Vector3(0, 0, comp * 0.5)
			f.tremer(0.12)
			if int(feixe_t * 20.0) % 3 == 0:
				Efeitos.faisca(f, origem + dir.normalized() * randf_range(10.0, dir.length()), Color(0.85, 0.5, 1.0))
		if feixe_t >= 3.5:
			feixe_t = -1.0
			feixe.visible = false
			feixe_mira.visible = false
			feixe_cs.disabled = true


static func fortaleza() -> Node3D:
	var r := Fortaleza.new()
	r.name = "CometaFortaleza"
	var mapa := {"rocha": "rocha_cometa", "gelo": "gelo_crosta", "metal": "metal", "escuro": "escuro",
		"luz": "alerta_armada", "alerta": "alerta", "nucleo": "nucleo_armada"}
	encaixar(r, "fortaleza_nucleo", mapa)
	var fracos: Array = []
	for i in FORTALEZA_CANHOES.size():
		var par: Array = FORTALEZA_CANHOES[i]
		var piv := _pivo(r, "Torre%d" % i, par[0])
		piv.basis = Modelos.basis_y(par[1])
		var can := _pivo(piv, "Canhao")
		encaixar(can, "fortaleza_canhao", mapa)
		var no := _pivo(can, "Alvo", Vector3(0, 1.1, -0.6))
		fracos.append({"no": no, "hp": 26.0, "raio": 1.9})
		r.torres.append([piv, can, par[1], no])
	r.reator = _pivo(r, "Reator", FORTALEZA_REATOR)
	encaixar(r.reator, "fortaleza_reator", mapa)
	var br := MeshInstance3D.new()
	br.mesh = Modelos.quad()
	br.material_override = mat_halo(Color(0.75, 0.32, 1.0), 1.4)
	br.scale = Vector3.ONE * 7.0
	br.position = Vector3(0, 0, -1.6)
	br.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.reator.add_child(br)
	r.brilho_reator = br
	var escudo := _escudo(r, 3.6, Color(0.75, 0.4, 1.0), FORTALEZA_REATOR)
	# cauda de gás e poeira de gelo
	r.cauda_no = _pivo(r, "Cauda", Vector3(0, 1.0, 8.0))
	r.cauda_no.basis = Basis.looking_at(-Vector3(0.32, 0.38, 1.0).normalized(), Vector3.UP)
	var ct := MeshInstance3D.new()
	ct.mesh = malha_cauda(8.0, 34.0, 240.0)
	ct.material_override = mat_cauda(Color(0.5, 0.85, 1.0), 0.9, 0.0, 0.8)
	ct.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ct.extra_cull_margin = 200.0
	var giro := Node3D.new()
	r.cauda_no.add_child(giro)
	giro.add_child(ct)
	var ct2 := MeshInstance3D.new()
	ct2.mesh = malha_cauda(5.0, 14.0, 150.0)
	ct2.material_override = mat_cauda(Color(0.85, 0.95, 1.0), 0.8, 0.0, 1.6)
	ct2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	giro.add_child(ct2)
	var coma := MeshInstance3D.new()
	coma.mesh = Modelos.quad()
	coma.material_override = mat_halo(Color(0.55, 0.85, 1.0), 0.45)
	coma.scale = Vector3.ONE * 58.0
	coma.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(coma)
	var poeira := Efeitos.ambiente_particulas(Color(0.75, 0.92, 1.0, 0.7), 260, Vector3(11, 11, 11), 0.5, Vector3.ZERO)
	poeira.lifetime = 3.0
	r.add_child(poeira)
	# feixe do reator (mira fina e feixe grosso), com área de dano própria
	r.feixe = MeshInstance3D.new()
	r.feixe.mesh = malha_cauda(1.4, 1.0, 100.0)
	r.feixe.material_override = mat_cauda(Color(0.8, 0.35, 1.0), 3.5, 1.0, 3.0)
	r.feixe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.feixe.visible = false
	r.feixe.top_level = true
	r.add_child(r.feixe)
	r.feixe_mira = MeshInstance3D.new()
	r.feixe_mira.mesh = malha_cauda(0.12, 0.12, 100.0)
	r.feixe_mira.material_override = mat_cauda(Color(1.0, 0.3, 0.6), 3.0, 1.0, 4.0)
	r.feixe_mira.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.feixe_mira.visible = false
	r.feixe_mira.top_level = true
	r.add_child(r.feixe_mira)
	r.feixe_area = Area3D.new()
	r.feixe_area.collision_layer = GameData.CAMADA_OBSTACULO
	r.feixe_area.collision_mask = 0
	r.feixe_area.monitoring = false
	r.feixe_area.top_level = true
	r.feixe_cs = CollisionShape3D.new()
	r.feixe_forma = BoxShape3D.new()
	r.feixe_forma.size = Vector3(2, 2, 10)
	r.feixe_cs.shape = r.feixe_forma
	r.feixe_cs.disabled = true
	r.feixe_area.add_child(r.feixe_cs)
	r.add_child(r.feixe_area)
	r.feixe_area.set_meta("entidade", r)
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": r.reator, "hp": 120.0, "raio": 2.8})
	r.set_meta("escudo", escudo)
	return r


# =============================================================================
#  GUERRA INTERGALÁCTICA: naves da TEG e da Armada Suprema ao fundo
# =============================================================================
const COR_TEG := Color(0.35, 0.8, 1.0)
const COR_ARMADA := Color(0.78, 0.35, 1.0)


## Nave da guerra (teg_caca, teg_fragata, armada_caca, armada_cruzador) vinda
## dos módulos de naves; sem o modelo, usa uma silhueta equivalente.
static func nave_guerra(tipo: String) -> Node3D:
	var n: Variant = Modelos.do_modulo("criar", tipo)
	var r: Node3D = null
	if n is Node3D:
		r = n
	else:
		match tipo:
			"teg_caca":
				r = Modelos.nave_jogador()
			"teg_fragata":
				r = Node3D.new()
				var e := Modelos.nave_jogador()
				e.scale = Vector3.ONE * 18.0
				r.add_child(e)
			"armada_cruzador":
				r = Node3D.new()
				var e2 := Modelos.chefe_fragata()
				e2.scale = Vector3.ONE * 9.0
				r.add_child(e2)
			_:
				r = Modelos.criar("caca")
	Modelos.desligar_sombras(r)
	return r


## Maior dimensão (m) de um modelo, somando as caixas das malhas.
static func tamanho(no: Node3D) -> float:
	var caixa := AABB()
	var primeiro := true
	var pilha: Array = [[no, Transform3D.IDENTITY]]
	while not pilha.is_empty():
		var par: Array = pilha.pop_back()
		var n := par[0] as Node
		var tr: Transform3D = par[1]
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var b := tr * (n as MeshInstance3D).mesh.get_aabb()
			caixa = b if primeiro else caixa.merge(b)
			primeiro = false
		for c in n.get_children():
			if c is Node3D:
				pilha.append([c, tr * (c as Node3D).transform])
	return maxf(caixa.size.x, maxf(caixa.size.y, caixa.size.z)) if not primeiro else 1.0


## Batalha no céu. Fica presa ao trilho (anda junto com o jogador): pares de
## caças em perseguição trocando tiros, naves capitais trocando feixes ao
## longe, abatidos que caem soltando fumaça e explodem. O sinal "clarao"
## avisa a fase (para piscar o céu/aurora).
class Batalha extends Node3D:
	signal clarao(direcao: Vector3, forca: float)

	var fase: FaseBase
	var espaco := false
	var n_pares := 4
	var raio_min := 170.0
	var raio_max := 520.0
	var altura := Vector2(40.0, 200.0)
	var capitais_ativas := true
	var pares: Array = []
	var caindo: Array = []
	var capitais: Array = []
	var raios: Array = []
	var flashes: Array = []
	var feixes: Array = []
	var t := 0.0
	var rng := RandomNumberGenerator.new()
	var _i_raio := 0
	var _i_flash := 0
	var _cd_capital := 2.0
	var _cd_novo := 0.0

	func _ready() -> void:
		rng.randomize()
		var dens := Game.densidade()
		n_pares = maxi(2, int(round(n_pares * clampf(dens, 0.5, 1.2))))
		# munição: traços de laser e clarões reaproveitados
		for i in 28:
			var mi := MeshInstance3D.new()
			mi.mesh = ModelosGlacialis.malha_cauda(0.35, 0.35, 1.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			raios.append({"no": mi, "vel": Vector3.ZERO, "vida": 0.0})
		for i in 10:
			var h := MeshInstance3D.new()
			h.mesh = Modelos.quad()
			h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			h.visible = false
			add_child(h)
			flashes.append({"no": h, "vida": 0.0, "dur": 1.0, "tam": 10.0})
		for i in 3:
			var f := MeshInstance3D.new()
			f.mesh = ModelosGlacialis.malha_cauda(1.0, 1.0, 1.0)
			f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			f.visible = false
			add_child(f)
			feixes.append({"no": f, "vida": 0.0})
		if capitais_ativas:
			_criar_capitais()
		for i in n_pares:
			_novo_par(true)

	func _criar_capitais() -> void:
		var cru := ModelosGlacialis.nave_guerra("armada_cruzador")
		var alvo_c := 420.0 if not espaco else 620.0
		cru.scale *= alvo_c / maxf(ModelosGlacialis.tamanho(cru), 1.0)
		add_child(cru)
		var p_cru := Vector3(-340.0, altura.y + 220.0, -1250.0) if not espaco else Vector3(-520.0, 160.0, -1500.0)
		cru.position = p_cru
		cru.rotation = Vector3(0.05, deg_to_rad(68.0), 0.08)
		capitais.append({"no": cru, "lado": "armada", "base": p_cru, "fase": 0.0})
		var fra := ModelosGlacialis.nave_guerra("teg_fragata")
		fra.scale *= (150.0 if not espaco else 220.0) / maxf(ModelosGlacialis.tamanho(fra), 1.0)
		add_child(fra)
		var p_fra := Vector3(360.0, altura.y + 140.0, -1050.0) if not espaco else Vector3(480.0, -60.0, -1250.0)
		fra.position = p_fra
		fra.rotation = Vector3(-0.04, deg_to_rad(-110.0), -0.12)
		capitais.append({"no": fra, "lado": "teg", "base": p_fra, "fase": 1.7})
		if espaco:
			var fra2 := ModelosGlacialis.nave_guerra("teg_fragata")
			fra2.scale *= 170.0 / maxf(ModelosGlacialis.tamanho(fra2), 1.0)
			add_child(fra2)
			var p2 := Vector3(260.0, 220.0, -1800.0)
			fra2.position = p2
			fra2.rotation = Vector3(0.1, deg_to_rad(-80.0), 0.2)
			capitais.append({"no": fra2, "lado": "teg", "base": p2, "fase": 3.1})

	func _novo_par(inicio: bool) -> void:
		var lado := -1.0 if rng.randf() < 0.5 else 1.0
		var dist := rng.randf_range(raio_min, raio_max)
		var centro := Vector3(lado * dist * rng.randf_range(0.5, 1.0), rng.randf_range(altura.x, altura.y),
				-rng.randf_range(180.0, 650.0))
		if espaco:
			centro.y = rng.randf_range(-altura.y, altura.y)
		var teg_lidera := rng.randf() < 0.5
		var lider := ModelosGlacialis.nave_guerra("teg_caca" if teg_lidera else "armada_caca")
		var caca := ModelosGlacialis.nave_guerra("armada_caca" if teg_lidera else "teg_caca")
		for n in [lider, caca]:
			var nn := n as Node3D
			nn.scale *= 11.0 / maxf(ModelosGlacialis.tamanho(nn), 1.0)
			add_child(nn)
		var par := {
			"lider": lider, "caca": caca, "teg_lidera": teg_lidera, "centro": centro,
			"a": rng.randf_range(70.0, 150.0), "b": rng.randf_range(15.0, 45.0), "c": rng.randf_range(60.0, 140.0),
			"w": rng.randf_range(0.35, 0.6) * (-1.0 if rng.randf() < 0.5 else 1.0), "fase": rng.randf() * TAU,
			"cd": rng.randf_range(0.2, 0.6), "vida": rng.randf_range(7.0, 16.0) if not inicio else rng.randf_range(4.0, 18.0),
			"t": 0.0,
		}
		_posicionar(par, 0.0)
		pares.append(par)

	func _caminho(par: Dictionary, tt: float) -> Vector3:
		var a := float(par["w"]) * tt + float(par["fase"])
		return par["centro"] + Vector3(sin(a) * float(par["a"]), sin(a * 2.0) * float(par["b"]), cos(a) * float(par["c"]))

	func _orientar(no: Node3D, p: Vector3, p2: Vector3, p3: Vector3) -> void:
		no.position = p
		var v := p2 - p
		if v.length() < 0.01:
			return
		var acel := (p3 - p2) - v
		var b := Basis.looking_at(v.normalized(), Vector3.UP)
		var inclina := clampf(-acel.dot(b.x) * 2.5, -1.2, 1.2)
		no.basis = b.rotated(v.normalized(), inclina)

	func _posicionar(par: Dictionary, tt: float) -> void:
		var dt := 0.08
		_orientar(par["lider"], _caminho(par, tt), _caminho(par, tt + dt), _caminho(par, tt + dt * 2.0))
		var atras := tt - 0.75
		_orientar(par["caca"], _caminho(par, atras), _caminho(par, atras + dt), _caminho(par, atras + dt * 2.0))

	func _physics_process(delta: float) -> void:
		if fase == null:
			return
		t += delta
		position.z = fase.trilho.position.z
		# pares em perseguição
		for i in range(pares.size() - 1, -1, -1):
			var par: Dictionary = pares[i]
			par["t"] = float(par["t"]) + delta
			var tt := float(par["t"])
			_posicionar(par, tt)
			par["cd"] = float(par["cd"]) - delta
			if float(par["cd"]) <= 0.0:
				par["cd"] = rng.randf_range(0.12, 0.45)
				var c := par["caca"] as Node3D
				var l := par["lider"] as Node3D
				var cor := COR_ARMADA if bool(par["teg_lidera"]) else COR_TEG
				var mira := (l.position - c.position).normalized().rotated(Vector3.UP, rng.randf_range(-0.05, 0.05))
				_disparar(c.position - c.basis.z * 6.0, mira * 520.0, cor)
				if rng.randf() < 0.25:
					var cor2 := COR_TEG if bool(par["teg_lidera"]) else COR_ARMADA
					_disparar(l.position + l.basis.z * 6.0, l.basis.z * 480.0, cor2)
			par["vida"] = float(par["vida"]) - delta
			if float(par["vida"]) <= 0.0:
				_abater(par)
				pares.remove_at(i)
		# abatidos caindo
		for i in range(caindo.size() - 1, -1, -1):
			var q: Dictionary = caindo[i]
			var no := q["no"] as Node3D
			q["vel"] = (q["vel"] as Vector3) + Vector3(0, -22.0 if not espaco else 0.0, 0) * delta
			no.position += (q["vel"] as Vector3) * delta
			no.rotate_object_local(Vector3.FORWARD, float(q["giro"]) * delta)
			no.rotate_object_local(Vector3.RIGHT, 0.35 * delta)
			q["vida"] = float(q["vida"]) - delta
			var chao := fase.altura_chao(no.global_position.x, no.global_position.z) if not espaco else -1e9
			if float(q["vida"]) <= 0.0 or no.global_position.y < chao + 2.0:
				_explodir(no.position, 9.0)
				var f := q["fumaca"] as GPUParticles3D
				if is_instance_valid(f):
					f.emitting = false
					f.reparent(fase)
					fase.get_tree().create_timer(5.0, false).timeout.connect(f.queue_free)
				no.queue_free()
				caindo.remove_at(i)
		_cd_novo -= delta
		if pares.size() < n_pares and _cd_novo <= 0.0:
			_novo_par(false)
			_cd_novo = rng.randf_range(1.0, 3.0)
		_atualizar_raios(delta)
		_atualizar_capitais(delta)
		_atualizar_flashes(delta)

	func _disparar(de: Vector3, vel: Vector3, cor: Color) -> void:
		var r: Dictionary = raios[_i_raio]
		_i_raio = (_i_raio + 1) % raios.size()
		var mi := r["no"] as MeshInstance3D
		mi.material_override = ModelosGlacialis.mat_cauda(cor, 4.0, 1.0, 0.0)
		mi.visible = true
		mi.position = de
		mi.basis = Basis.looking_at(-vel.normalized(), Vector3.UP if absf(vel.normalized().y) < 0.95 else Vector3.RIGHT) * Basis.from_scale(Vector3(1.0, 1.0, 26.0))
		r["vel"] = vel
		r["vida"] = 0.55

	func _atualizar_raios(delta: float) -> void:
		for r in raios:
			if float(r["vida"]) <= 0.0:
				continue
			r["vida"] = float(r["vida"]) - delta
			var mi := r["no"] as MeshInstance3D
			mi.position += (r["vel"] as Vector3) * delta
			if float(r["vida"]) <= 0.0:
				mi.visible = false

	func _abater(par: Dictionary) -> void:
		# o perseguido é atingido: cai em chamas (às vezes o caçador é que cai)
		var vitima := par["lider"] as Node3D
		var outro := par["caca"] as Node3D
		if rng.randf() < 0.35:
			var tmp := vitima
			vitima = outro
			outro = tmp
		_flash(vitima.position, 26.0, Color(1.0, 0.7, 0.4), 0.5)
		var fum := _fumaca()
		vitima.add_child(fum)
		var vel := -vitima.basis.z * 70.0 + Vector3(0, rng.randf_range(-10.0, 5.0), 0)
		caindo.append({"no": vitima, "vel": vel, "giro": rng.randf_range(2.0, 5.0) * (-1.0 if rng.randf() < 0.5 else 1.0),
				"vida": rng.randf_range(4.0, 7.0), "fumaca": fum})
		# o sobrevivente vai embora e some
		var tw := outro.create_tween()
		tw.tween_property(outro, "position", outro.position - outro.basis.z * 900.0 + Vector3(0, 120, 0), 5.0)
		tw.tween_callback(outro.queue_free)
		clarao.emit((vitima.global_position - fase.camera.global_position).normalized(), 0.35)

	func _fumaca() -> GPUParticles3D:
		var p := GPUParticles3D.new()
		var pm := ParticleProcessMaterial.new()
		pm.gravity = Vector3(0, 2.0, 0)
		pm.initial_velocity_min = 0.0
		pm.initial_velocity_max = 3.0
		pm.spread = 180.0
		pm.scale_min = 2.5
		pm.scale_max = 6.0
		pm.scale_curve = null
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.7, 0.3, 0.9))
		g.add_point(0.12, Color(0.35, 0.3, 0.3, 0.7))
		g.set_color(g.get_point_count() - 1, Color(0.15, 0.15, 0.17, 0.0))
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		p.process_material = pm
		var q := QuadMesh.new()
		q.size = Vector2.ONE * 2.0
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_texture = Efeitos.textura_suave()
		q.material = m
		p.draw_pass_1 = q
		p.amount = maxi(int(70 * Game.densidade()), 24)
		p.lifetime = 3.0
		p.local_coords = false
		p.visibility_aabb = AABB(Vector3(-300, -300, -300), Vector3(600, 600, 600))
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return p

	func _explodir(pos_local: Vector3, tam: float) -> void:
		_flash(pos_local, tam * 4.0, Color(1.0, 0.65, 0.35), 0.8)
		Efeitos.explosao(fase, to_global(pos_local), tam, "espaco")
		clarao.emit((to_global(pos_local) - fase.camera.global_position).normalized(), 0.6)

	func _flash(pos_local: Vector3, tam: float, cor: Color, dur: float) -> void:
		var f: Dictionary = flashes[_i_flash]
		_i_flash = (_i_flash + 1) % flashes.size()
		var h := f["no"] as MeshInstance3D
		h.material_override = ModelosGlacialis.mat_halo(cor, 2.5)
		h.position = pos_local
		h.visible = true
		f["vida"] = dur
		f["dur"] = dur
		f["tam"] = tam

	func _atualizar_flashes(delta: float) -> void:
		for f in flashes:
			if float(f["vida"]) <= 0.0:
				continue
			f["vida"] = float(f["vida"]) - delta
			var k := clampf(float(f["vida"]) / float(f["dur"]), 0.0, 1.0)
			var h := f["no"] as MeshInstance3D
			h.scale = Vector3.ONE * float(f["tam"]) * (1.4 - k * 0.6) * k
			if float(f["vida"]) <= 0.0:
				h.visible = false

	## Naves capitais derivam devagar e trocam feixes; flak estoura em volta.
	func _atualizar_capitais(delta: float) -> void:
		if capitais.is_empty():
			return
		for c in capitais:
			var no := c["no"] as Node3D
			var ph := float(c["fase"])
			no.position = (c["base"] as Vector3) + Vector3(sin(t * 0.05 + ph) * 30.0, sin(t * 0.11 + ph) * 8.0, cos(t * 0.04 + ph) * 25.0)
		for f in feixes:
			if float(f["vida"]) > 0.0:
				f["vida"] = float(f["vida"]) - delta
				if float(f["vida"]) <= 0.0:
					(f["no"] as Node3D).visible = false
		_cd_capital -= delta
		if _cd_capital > 0.0:
			return
		_cd_capital = rng.randf_range(1.6, 3.4)
		var a := capitais[rng.randi() % capitais.size()] as Dictionary
		var b: Dictionary = a
		for c in capitais:
			if str(c["lado"]) != str(a["lado"]):
				b = c
				break
		if b == a:
			return
		var de := (a["no"] as Node3D).position
		var para := (b["no"] as Node3D).position + Vector3(rng.randf_range(-40, 40), rng.randf_range(-15, 15), rng.randf_range(-40, 40))
		var cor := COR_ARMADA if str(a["lado"]) == "armada" else COR_TEG
		for f in feixes:
			if float(f["vida"]) <= 0.0:
				var mi := f["no"] as MeshInstance3D
				var d := para - de
				mi.material_override = ModelosGlacialis.mat_cauda(cor, 5.0, 1.0, 4.0)
				mi.position = de
				mi.basis = Basis.looking_at(-d.normalized(), Vector3.UP) * Basis.from_scale(Vector3(5.0, 5.0, d.length()))
				mi.visible = true
				f["vida"] = rng.randf_range(0.5, 1.1)
				_flash(para, 70.0, cor.lightened(0.3), 0.7)
				_flash(de, 40.0, cor, 0.4)
				clarao.emit((to_global(para) - fase.camera.global_position).normalized(), 0.45)
				break
		# flak: estouros pequenos em volta do alvo
		for k in 3:
			var p := (b["no"] as Node3D).position + Vector3(rng.randf_range(-120, 120), rng.randf_range(-50, 60), rng.randf_range(-120, 120))
			_flash(p, rng.randf_range(14.0, 26.0), Color(1.0, 0.8, 0.5), rng.randf_range(0.3, 0.6))


# =============================================================================
#  TESTE: --matar_chefe=S destrói as partes do chefe uma a uma depois de S s
# =============================================================================
static var _dep_t := 0.0


static func depurar_chefe(fase: FaseBase, delta: float) -> void:
	if not Game.args.has("matar_chefe") or fase.chefe == null or not is_instance_valid(fase.chefe):
		return
	var c := fase.chefe
	if c.entrando or c.morto:
		return
	_dep_t += delta
	var s := float(Game.args["matar_chefe"])
	if _dep_t < s:
		return
	_dep_t = s - 3.0
	for p in c.partes:
		if not p.destruida:
			p.destruir()
			print("DEPURAR parte destruída; furioso=", c.furioso)
			return
	if c.nucleo and not c.nucleo.destruida:
		print("DEPURAR núcleo destruído")
		c.nucleo.destruir()

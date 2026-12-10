class_name ModelosArenaria
extends RefCounted
## =============================================================================
##  GALÁXIA X — modelos de ARENÁRIA (Planeta Deserto) e da TEMPESTADE SOLAR.
##
##  As malhas vêm de modelos3d/arenaria.glb, esculpidas por
##  ferramentas/esculpir/arenaria.py (dual contouring: quinas vivas). Cada nó
##  do glb se chama "<peça>__<campo>" e já está nas coordenadas do pivô.
##  Os materiais são shaders próprios (constantes deste arquivo):
##    BRONZE   bronze/ouro/metal com hieróglifos gravados e costuras de painel
##    ARENITO  arenito estratificado, glifos entalhados, areia nas saliências
##    LINHO    linho plissado dos Arenitas e macacão da TEG
##    PLASMA   plasma translúcido (chama solar, Arraia), com ondulação
##    AREIA    chão do deserto (mesma altura do Terreno + ondulações de duna)
##    CEU      céu de Arenária: dois sóis, lua gigante e o anel do planeta
##    FEIXE    feixes e arcos de energia (aditivo)
##
##  Inimigos: escaravelho, verme_areia, abutre, obelisco, mina_areia,
##  chama_solar. Prisão: sarcófago gradeado com um Arenita (ou a Dra. Lira).
##  Chefes: "kheprax" (Escaravelho-Rei) e "arraia_plasma" (Arraia de Plasma).
## =============================================================================

const GLB := "res://modelos3d/arenaria.glb"

## Pivôs do Kheprax no corpo (saem do arenaria.py, KH_PIVOS).
const KH_ELITRO := Vector3(0.25, 1.9, -1.5)
const KH_ASA := Vector3(1.6, 1.0, -0.9)
const KH_COXA := [Vector3(2.5, -0.9, -4.3), Vector3(2.9, -1.1, -1.2), Vector3(2.9, -1.1, 2.0)]
const KH_JOELHO := [Vector3(5.4, 0.5, -6.0), Vector3(6.1, 0.6, -1.0), Vector3(5.9, 0.4, 3.9)]
const KH_NUCLEO := Vector3(0.0, 1.919, -6.455)
const KH_NUCLEO_N := Vector3(0.0, 0.26, -0.966)
const KH_GEMAS := [[Vector3(2.3, 3.362, 0.685), Vector3(0.0, 0.984, -0.181)], [Vector3(2.433, 3.426, 4.127), Vector3(0.064, 0.982, 0.18)]]
const ARRAIA_SOQUETES := [
	[Vector3(-5.917, 1.348, 0.405), Vector3(-0.054, 0.999, -0.003)], [Vector3(-9.05, 1.099, 1.349), Vector3(-0.193, 0.898, 0.395)],
	[Vector3(5.917, 1.348, 0.405), Vector3(0.054, 0.999, -0.003)], [Vector3(9.05, 1.099, 1.349), Vector3(0.193, 0.898, 0.395)],
]
## Ondulação das asas da Arraia (a MESMA conta do shader, para os implantes).
const ONDA_AMP := 1.1
const ONDA_FREQ := 0.33
const ONDA_VEL := 2.4
const CAUDA_AMP := 1.6

const CHEFES := {
	"kheprax": {
		"ataques": ["leque", "rolar", "raio_sol", "enxame", "tempestade", "rajada", "anel", "rolar", "raio_sol", "investida"],
		"lacaio": "escaravelho", "bala": "bola",
		"offset": Vector3(0, 1, -84), "entrada": Vector3(0, -75, -150), "escala": 1.5, "investida": 30.0,
		# esferas por dentro da malha (já inclinadas como o corpo, -0,42 rad):
		# as gemas dos élitros e o sol do núcleo ficam para fora e levam tiro
		"corpo": [[3.6, Vector3(0, 1.04, 2.82)], [2.6, Vector3(2.6, 1.19, 3.41)], [2.6, Vector3(-2.6, 1.19, 3.41)],
				[2.9, Vector3(0, -1.2, -3.19)], [2.0, Vector3(0, -3.67, -8.22)]],
	},
	"arraia_plasma": {
		"ataques": ["ondas", "leque", "chicote", "lacaios", "descarga", "rajada", "mergulho", "anel", "ondas", "descarga"],
		"lacaio": "chama_solar", "bala": "bola",
		"offset": Vector3(0, 3, -96), "entrada": Vector3(0, 60, -280), "escala": 1.25, "investida": 28.0,
		# anel de esferas rente ao corpo achatado: o núcleo (no centro, dentro
		# do plasma) e os implantes das asas ficam de fora e levam tiro; a
		# frente do corpo fica livre para o tiro de frente chegar ao núcleo
		"corpo": [[2.4, Vector3(0, 0.4, 5.8)], [2.2, Vector3(3.6, 0, 1.5)], [2.2, Vector3(-3.6, 0, 1.5)],
				[2.0, Vector3(8.0, -0.2, 2.5)], [2.0, Vector3(-8.0, -0.2, 2.5)], [1.5, Vector3(10.8, 0, 3.5)], [1.5, Vector3(-10.8, 0, 3.5)],
				[1.0, Vector3(0, 0.3, 11.0)]],
	},
}

static var _mats := {}
static var _shaders := {}


# =============================================================================
#  SHADERS
# =============================================================================
## Hieróglifos procedurais (célula = um signo) e costuras de painel, usados
## pelos shaders de bronze e de arenito. "sulco" = 1 dentro da gravação.
const GLIFOS_GLSL := """
float glifo(vec2 uv, float sem) {
	vec2 c = floor(uv);
	vec2 f = fract(uv) - 0.5;
	float h = hash13(vec3(c, sem));
	float d;
	if (h < 0.16) {
		d = max(abs(f.x), abs(f.y) - 0.34);
		d = min(d, max(abs(f.y - 0.34), abs(f.x) - 0.16));
	} else if (h < 0.32) {
		d = max(abs(f.x), abs(f.y + 0.12) - 0.26);
		d = min(d, max(abs(f.y - 0.06), abs(f.x) - 0.22));
		d = min(d, abs(length((f - vec2(0.0, 0.25)) * vec2(1.3, 1.0)) - 0.12));
	} else if (h < 0.48) {
		d = abs(length(f * vec2(1.0, 2.3)) - 0.32);
		d = min(d, length(f) - 0.05);
		d = min(d, max(abs(f.x + 0.12 + f.y * 0.4), abs(f.y + 0.28) - 0.12));
	} else if (h < 0.62) {
		d = abs(f.y - 0.09 * sin(f.x * 26.0)) ;
		d = max(d, abs(f.x) - 0.38);
		d = min(d, max(abs(f.y + 0.22 - 0.09 * sin(f.x * 26.0)), abs(f.x) - 0.38));
	} else if (h < 0.76) {
		vec2 q = vec2(abs(f.x), f.y + 0.3);
		d = max(abs(q.x * 0.9 + q.y * 0.45 - 0.3), abs(f.y) - 0.34);
		d = min(d, max(abs(f.y + 0.3), abs(f.x) - 0.34));
	} else if (h < 0.9) {
		d = abs(length(f) - 0.26);
		d = min(d, length(f) - 0.06);
	} else {
		d = min(max(abs(f.x + 0.15), abs(f.y) - 0.36), max(abs(f.y - 0.25), abs(f.x) - 0.2));
		d = min(d, max(abs(f.y + 0.05), abs(f.x - 0.05) - 0.2));
	}
	float coluna = abs(abs(f.x) - 0.5);
	d = min(d, coluna);
	return 1.0 - smoothstep(0.045, 0.085, d);
}
float paineis_sulco(vec2 uv) {
	vec2 g = abs(fract(uv) - 0.5);
	float off = step(0.5, fract(floor(uv.y) * 0.5)) * 0.5;
	vec2 g2 = abs(fract(uv + vec2(off, 0.0)) - 0.5);
	float d = min(0.5 - g.y, 0.5 - g2.x);
	return 1.0 - smoothstep(0.012, 0.03, d);
}
vec2 triplanar_uv(vec3 p, vec3 n) {
	vec3 a = abs(n);
	if (a.x > a.y && a.x > a.z) return p.zy;
	if (a.z > a.y) return p.xy;
	return p.xz;
}
vec3 relevo(vec3 vtx, vec3 nrm, float h, float forca) {
	vec3 dpdx = dFdx(vtx);
	vec3 dpdy = dFdy(vtx);
	float hx = dFdx(h);
	float hy = dFdy(h);
	vec3 r1 = cross(dpdy, nrm);
	vec3 r2 = cross(nrm, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (hx * r1 + hy * r2);
	return normalize(abs(det) * nrm - grad * forca);
}
"""

const ONDA_GLSL := """
uniform float onda_amp = 0.0;
uniform float onda_freq = 0.33;
uniform float onda_vel = 2.4;
uniform float cauda_amp = 0.0;
uniform float tempo = 0.0;
void ondular(inout vec3 v, inout vec3 n) {
	if (onda_amp > 0.0) {
		float k = smoothstep(1.5, 12.0, abs(v.x));
		float fa = abs(v.x) * onda_freq - tempo * onda_vel + v.z * 0.12;
		v.y += onda_amp * sin(fa) * k;
		float d = onda_amp * cos(fa) * onda_freq * k * sign(v.x);
		n = normalize(n + vec3(-d, 0.0, 0.0) * n.y);
	}
	if (cauda_amp > 0.0) {
		float kc = smoothstep(5.0, 17.0, v.z);
		v.x += cauda_amp * sin(v.z * 0.38 - tempo * 3.1) * kc;
	}
}
"""

const BRONZE := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(0.55, 0.36, 0.18);
uniform vec3 cor_patina : source_color = vec3(0.12, 0.3, 0.26);
uniform vec3 cor_sulco : source_color = vec3(0.07, 0.045, 0.025);
uniform float metal = 0.95;
uniform float rugos = 0.3;
uniform float patina_qtd = 0.55;
uniform float glifos = 0.0;
uniform float escala_glifos = 3.0;
uniform float paineis = 0.0;
uniform float escala_paineis = 0.8;
uniform float queimado = 0.0;
uniform vec3 cor_emissao : source_color = vec3(0.0);
uniform float emissao = 0.0;
#RUIDO
#ONDA
#GLIFOS
varying vec3 p_obj;
varying vec3 n_obj;
void vertex() {
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	ondular(v, n);
	VERTEX = v;
	NORMAL = n;
	p_obj = v;
	n_obj = n;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	float n = fbm3(p_obj * 1.3, 4);
	float risco = ruido3(p_obj * vec3(46.0, 5.0, 46.0));
	vec2 uv = triplanar_uv(p_obj, n_obj);
	float sulco = 0.0;
	if (glifos > 0.0) {
		float zona = smoothstep(0.42, 0.5, ruido3(floor(p_obj * escala_glifos / 5.0) * 1.37 + 3.1));
		sulco = glifo(uv * escala_glifos, 3.0) * zona * glifos;
	}
	if (paineis > 0.0) {
		sulco = max(sulco, paineis_sulco(uv * escala_paineis) * paineis);
	}
	NORMAL = relevo(VERTEX, NORMAL, -sulco * 0.02, 1.0);
	float patina = (1.0 - smoothstep(0.15, 0.75, ao)) * smoothstep(0.3, 0.62, n + 0.12) * patina_qtd;
	patina = max(patina, sulco * patina_qtd * 0.6);
	vec3 c = mix(cor, cor_patina, patina);
	c *= 0.82 + n * 0.3;
	float quina = smoothstep(0.55, 0.85, conv);
	c = mix(c, min(cor * 1.45, vec3(1.0)), quina * 0.5 * (1.0 - patina));
	c = mix(c, cor_sulco, sulco * 0.85);
	float fuligem = queimado * smoothstep(0.35, 0.75, fbm3(p_obj * 0.55 + 4.0, 4));
	c = mix(c, vec3(0.03, 0.025, 0.02), fuligem);
	ALBEDO = c;
	METALLIC = mix(metal, 0.2, max(patina, fuligem));
	ROUGHNESS = clamp(rugos + (1.0 - quina) * 0.08 + risco * 0.08 + patina * 0.45 + sulco * 0.3 + fuligem * 0.5, 0.05, 1.0);
	AO = mix(0.15, 1.0, ao);
	AO_LIGHT_AFFECT = 0.6;
	EMISSION = cor_emissao * emissao;
}
"""

const ARENITO := """
shader_type spatial;
render_mode diffuse_burley;
uniform vec3 cor_a : source_color = vec3(0.7, 0.36, 0.2);
uniform vec3 cor_b : source_color = vec3(0.86, 0.58, 0.36);
uniform vec3 cor_c : source_color = vec3(0.42, 0.18, 0.11);
uniform vec3 cor_areia : source_color = vec3(0.9, 0.64, 0.4);
uniform float freq_estratos = 0.55;
uniform float glifos = 0.0;
uniform float escala_glifos = 1.0;
uniform float areia = 0.7;
uniform float tinta = 0.0;
#RUIDO
#ONDA
#GLIFOS
varying vec3 p_obj;
varying vec3 n_obj;
varying vec3 p_mundo;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	p_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	vec3 nm = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float n = fbm3(p_mundo * 0.35, 4);
	float g = ruido3(p_mundo * 9.0);
	float y = p_mundo.y * freq_estratos + n * 2.2 + sin(p_mundo.x * 0.05) * 0.6;
	float camada = fract(y);
	float faixa = floor(y);
	float hf = hash13(vec3(faixa, 1.0, 3.0));
	vec3 c = mix(cor_a, cor_b, smoothstep(0.35, 0.8, hf));
	c = mix(c, cor_c, smoothstep(0.82, 0.95, hf) * 0.85);
	float junta = 1.0 - smoothstep(0.0, 0.06, min(camada, 1.0 - camada));
	c *= 0.86 + g * 0.24;
	vec2 uv = triplanar_uv(p_obj, n_obj);
	float sulco = 0.0;
	if (glifos > 0.0) {
		float zona = smoothstep(0.4, 0.48, ruido3(floor(p_obj * escala_glifos / 5.0) * 1.31 + 7.0));
		sulco = glifo(uv * escala_glifos, 11.0) * zona * glifos;
	}
	float h = -sulco * 0.05 - junta * 0.02 + g * 0.006;
	NORMAL = relevo(VERTEX, NORMAL, h, 1.0);
	c = mix(c, c * 0.45, sulco * 0.8);
	c = mix(c, vec3(0.25, 0.42, 0.62), tinta * sulco * step(0.6, hash13(floor(vec3(uv * escala_glifos, 2.0)))));
	c *= 1.0 - junta * 0.25;
	float topo = smoothstep(0.55, 0.85, nm.y + (n - 0.5) * 0.4) * areia;
	c = mix(c, cor_areia * (0.9 + g * 0.15), topo);
	float quina = smoothstep(0.6, 0.9, conv);
	c = mix(c, c * 1.18, quina * 0.6);
	ALBEDO = c;
	ROUGHNESS = 0.92 - quina * 0.08;
	SPECULAR = 0.3;
	AO = mix(0.12, 1.0, ao);
	AO_LIGHT_AFFECT = 0.7;
}
"""

const LINHO := """
shader_type spatial;
render_mode diffuse_burley;
uniform vec3 cor : source_color = vec3(0.92, 0.88, 0.78);
uniform vec3 cor_listra : source_color = vec3(0.12, 0.24, 0.6);
uniform float listras = 0.0;
uniform float escala_listras = 6.0;
uniform float trama = 1.0;
uniform float brilho_tecido = 0.0;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	float fio = sin(p_obj.x * 900.0) * sin(p_obj.y * 900.0) * 0.5 + 0.5;
	float n = fbm3(p_obj * 6.0, 3);
	vec3 c = cor * (0.9 + n * 0.15) * (1.0 - fio * 0.05 * trama);
	if (listras > 0.0) {
		float l = step(0.5, fract(p_obj.y * escala_listras));
		c = mix(c, cor_listra, l * listras);
	}
	float quina = smoothstep(0.55, 0.85, conv);
	c *= 0.9 + quina * 0.2;
	ALBEDO = c;
	ROUGHNESS = 0.82 - brilho_tecido * 0.35;
	METALLIC = brilho_tecido * 0.2;
	AO = mix(0.18, 1.0, ao);
	AO_LIGHT_AFFECT = 0.6;
	SSS_STRENGTH = 0.25;
}
"""

const PLASMA := """
shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never;
uniform vec3 cor_a : source_color = vec3(1.0, 0.32, 0.08);
uniform vec3 cor_b : source_color = vec3(1.0, 0.82, 0.38);
uniform float intensidade = 1.6;
uniform float borda = 2.2;
uniform float fluxo = 0.7;
uniform float escala = 0.45;
#RUIDO
#ONDA
varying vec3 p_obj;
void vertex() {
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	ondular(v, n);
	VERTEX = v;
	NORMAL = n;
	p_obj = v;
}
void fragment() {
	float fr = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec3 q = p_obj * escala + vec3(0.0, TIME * fluxo, TIME * fluxo * 0.6);
	float n = fbm3(q, 5);
	float filam = pow(1.0 - abs(fbm3(q * 2.3 + 7.0, 4) * 2.0 - 1.0), 6.0);
	vec3 c = mix(cor_a, cor_b, smoothstep(0.35, 0.75, n));
	float a = 0.18 + pow(fr, borda) * 0.9 + filam * 0.55;
	ALBEDO = c * a * intensidade;
}
"""

const AREIA := """
shader_type spatial;
render_mode cull_back;
uniform vec3 cor_duna : source_color = vec3(0.86, 0.5, 0.27);
uniform vec3 cor_sombra : source_color = vec3(0.55, 0.26, 0.14);
uniform vec3 cor_crista : source_color = vec3(0.98, 0.72, 0.46);
uniform vec3 cor_rocha_a : source_color = vec3(0.62, 0.28, 0.15);
uniform vec3 cor_rocha_b : source_color = vec3(0.84, 0.56, 0.34);
uniform vec3 cor_rocha_c : source_color = vec3(0.38, 0.16, 0.1);
uniform float t_base = 0.0;
uniform float t_amp = 1.0;
uniform float t_canyon_ini = 45.0;
uniform float t_canyon_fim = 110.0;
uniform float t_canyon_alt = 40.0;
uniform float t_vale = 0.0;
uniform float t_meandro = 18.0;
uniform float vento = 1.0;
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
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = altura(w.xz);
	float e = 0.8;
	float hx = altura(w.xz + vec2(e, 0.0));
	float hz = altura(w.xz + vec2(0.0, e));
	VERTEX.y = h - MODEL_MATRIX[3].y;
	NORMAL = normalize(vec3(h - hx, e, h - hz));
	wpos = vec3(w.x, h, w.z);
	inclinacao = 1.0 - NORMAL.y;
}
void fragment() {
	vec2 p = wpos.xz;
	float n = fbm3(wpos * 0.045, 4);
	float n2 = ruido3(wpos * 0.5);
	// marcas de vento: ondulações finas, tortas pelo ruído
	vec2 dir = normalize(vec2(1.0, 0.35));
	float fase = dot(p, dir) * 1.9 + n * 9.0 + sin(dot(p, vec2(-dir.y, dir.x)) * 0.25) * 1.5;
	float onda = sin(fase);
	float marca = pow(onda * 0.5 + 0.5, 2.0);
	float sumir = (1.0 - smoothstep(0.2, 0.45, inclinacao)) * vento;
	float h = marca * 0.05 * sumir + ruido3(wpos * 14.0) * 0.004;
	vec3 vtx = VERTEX;
	NORMAL = normalize(NORMAL);
	{
		vec3 dpdx = dFdx(vtx);
		vec3 dpdy = dFdy(vtx);
		float hx = dFdx(h);
		float hy = dFdy(h);
		vec3 r1 = cross(dpdy, NORMAL);
		vec3 r2 = cross(NORMAL, dpdx);
		float det = dot(dpdx, r1);
		NORMAL = normalize(abs(det) * NORMAL - sign(det) * (hx * r1 + hy * r2));
	}
	float alt = wpos.y - t_base;
	vec3 c = mix(cor_sombra, cor_duna, smoothstep(-6.0, 4.0, alt + (n - 0.5) * 10.0));
	c = mix(c, cor_crista, smoothstep(5.0, 14.0, alt + (n - 0.5) * 6.0) * (1.0 - inclinacao * 2.0));
	c *= 0.92 + marca * 0.1 * sumir + (n2 - 0.5) * 0.12;
	// paredes do cânion: estratos de arenito
	float y = wpos.y * 0.42 + fbm3(wpos * 0.06, 3) * 2.5;
	float hf = hash13(vec3(floor(y), 2.0, 5.0));
	vec3 r = mix(cor_rocha_a, cor_rocha_b, smoothstep(0.3, 0.8, hf));
	r = mix(r, cor_rocha_c, smoothstep(0.85, 0.97, hf));
	r *= 0.8 + ruido3(wpos * vec3(0.8, 3.0, 0.8)) * 0.3;
	float parede = smoothstep(0.18, 0.4, inclinacao + (n2 - 0.5) * 0.15);
	c = mix(c, r, parede);
	// brilho dos grãos (cintila com o olhar)
	vec3 cel = floor(wpos * 7.0);
	float gr = hash13(cel);
	float cint = step(0.985, gr) * pow(clamp(dot(reflect(-VIEW, NORMAL), normalize(vec3(0.3, 0.8, 0.2))), 0.0, 1.0), 8.0);
	ALBEDO = c;
	ROUGHNESS = mix(0.86, 0.95, parede);
	SPECULAR = 0.35;
	EMISSION = vec3(1.0, 0.9, 0.7) * cint * (1.0 - parede) * 1.6;
}
"""

const CEU := """
shader_type sky;
uniform vec3 cor_zenite : source_color = vec3(0.32, 0.36, 0.5);
uniform vec3 cor_meio : source_color = vec3(0.86, 0.6, 0.42);
uniform vec3 cor_horizonte : source_color = vec3(1.0, 0.72, 0.45);
uniform vec3 cor_poeira : source_color = vec3(0.85, 0.5, 0.28);
uniform float poeira = 0.0;
uniform vec3 dir_sol2 = vec3(-0.55, 0.22, -0.8);
uniform vec3 dir_lua = vec3(0.45, 0.36, -0.82);
uniform float tam_lua = 0.2;
uniform vec3 cor_anel : source_color = vec3(0.92, 0.78, 0.6);
#RUIDO
void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 c = mix(cor_horizonte, cor_meio, smoothstep(0.0, 0.18, y));
	c = mix(c, cor_zenite, smoothstep(0.15, 0.8, y));
	c = mix(c, cor_poeira * 0.7, (1.0 - smoothstep(-0.25, 0.02, y)));
	// anel do planeta: faixa fina e brilhante atravessando o céu
	vec3 nrm = normalize(vec3(0.18, 1.0, 0.42));
	float dist = dot(d, nrm);
	float anel = (1.0 - smoothstep(0.0, 0.035, abs(dist - 0.32))) * (0.55 + 0.45 * sin(dist * 260.0));
	anel *= smoothstep(-0.05, 0.12, y) * 0.55;
	c = mix(c, cor_anel, anel * (1.0 - poeira));
	// lua gigante com crateras e fase
	vec3 dl = normalize(dir_lua);
	float cl = dot(d, dl);
	float r = tam_lua;
	float ang = acos(clamp(cl, -1.0, 1.0));
	if (ang < r) {
		vec3 t1 = normalize(cross(dl, vec3(0.0, 1.0, 0.0)));
		vec3 t2 = cross(t1, dl);
		vec2 uv = vec2(dot(d - dl * cl, t1), dot(d - dl * cl, t2)) / sin(r);
		float z = sqrt(max(1.0 - dot(uv, uv), 0.0));
		vec3 nl = uv.x * t1 + uv.y * t2 + z * (-dl) * -1.0;
		vec3 sp = vec3(uv, z);
		// lua de poeira ferruginosa: mares escuros suaves, crateras de borda clara
		float cr = fbm3(sp * 3.0, 5);
		float mares = smoothstep(0.42, 0.66, fbm3(sp * 1.6 + 5.0, 4));
		float cel = ruido3(sp * 10.0);
		float crat = smoothstep(0.6, 0.7, cel) * 0.22 - smoothstep(0.52, 0.6, cel) * (1.0 - smoothstep(0.6, 0.66, cel)) * 0.1;
		float luz = clamp(dot(normalize(vec3(uv.x, uv.y, z)), normalize(vec3(-0.6, 0.35, 0.7))), 0.0, 1.0);
		luz = smoothstep(0.0, 0.55, luz);
		vec3 cm = mix(vec3(0.66, 0.5, 0.4), vec3(0.9, 0.76, 0.62), cr);
		cm = mix(cm, vec3(0.5, 0.34, 0.26), mares * 0.35) * (1.0 - crat);
		// visto através da atmosfera: o lado escuro tem o brilho do céu à frente
		vec3 lua = max(cm * vec3(1.0, 0.9, 0.8) * (0.05 + luz * 0.75), c * 0.72);
		lua = mix(lua, c, 0.38 + 0.3 * (1.0 - smoothstep(0.0, 0.45, y)));
		float borda = 1.0 - smoothstep(r * 0.985, r, ang);
		c = mix(c, lua, borda * (1.0 - poeira * 0.85));
	}
	// sol principal (a luz da cena) e o segundo sol, menor e mais branco
	if (LIGHT0_ENABLED) {
		float s = dot(d, -LIGHT0_DIRECTION);
		c += LIGHT0_COLOR * (pow(max(s, 0.0), 1800.0) * 40.0 + pow(max(s, 0.0), 40.0) * 0.5 + pow(max(s, 0.0), 6.0) * 0.12) * (1.0 - poeira * 0.6);
	}
	float s2 = dot(d, normalize(dir_sol2));
	c += vec3(1.0, 0.95, 0.88) * (pow(max(s2, 0.0), 3500.0) * 30.0 + pow(max(s2, 0.0), 90.0) * 0.4) * (1.0 - poeira * 0.7);
	c = mix(c, cor_poeira, poeira * (0.5 + 0.5 * (1.0 - smoothstep(0.0, 0.6, y))));
	COLOR = c;
}
"""

const FEIXE := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform vec3 cor : source_color = vec3(1.0, 0.6, 0.2);
uniform float energia = 3.0;
uniform float alfa = 1.0;
uniform float fluxo = 4.0;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float fr = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float n = fbm3(vec3(p_obj.x * 3.0, p_obj.y * 0.5 - TIME * fluxo, p_obj.z * 3.0), 3);
	float k = pow(fr, 1.6) * (0.6 + n * 0.8);
	ALBEDO = mix(cor, vec3(1.0), pow(fr, 6.0) * 0.7) * k * energia * alfa;
}
"""


static func shader(nome: String) -> Shader:
	if _shaders.has(nome):
		return _shaders[nome]
	var codigo := ""
	match nome:
		"bronze": codigo = BRONZE
		"arenito": codigo = ARENITO
		"linho": codigo = LINHO
		"plasma": codigo = PLASMA
		"areia": codigo = AREIA
		"ceu": codigo = CEU
		"feixe": codigo = FEIXE
	var s := Shader.new()
	s.code = codigo.replace("#RUIDO", Shaders.RUIDO).replace("#ONDA", ONDA_GLSL).replace("#GLIFOS", GLIFOS_GLSL)
	_shaders[nome] = s
	return s


static func material(nome: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(nome)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


# =============================================================================
#  MATERIAIS POR CAMPO
# =============================================================================
static func mats() -> Dictionary:
	if _mats.has("base"):
		return _mats["base"]
	var d := {
		"bronze": material("bronze", {"glifos": 1.0, "escala_glifos": 3.2}),
		"ouro": material("bronze", {"cor": Color(0.95, 0.7, 0.3), "rugos": 0.2, "patina_qtd": 0.25, "cor_patina": Color(0.5, 0.32, 0.12)}),
		"escuro": material("bronze", {"cor": Color(0.1, 0.075, 0.055), "metal": 0.75, "rugos": 0.42, "patina_qtd": 0.3, "paineis": 0.6, "escala_paineis": 1.6}),
		"gema": Modelos.brilho(Color(0.2, 0.95, 0.85), 3.2),
		"olho": Modelos.brilho(Color(1.0, 0.18, 0.08), 4.0),
		"lapis": Modelos.mat(Color(0.06, 0.15, 0.5), 0.15, 0.22),
		"membrana": Shaders.material("membrana", {"cor_raiz": Color(0.35, 0.16, 0.05), "cor_borda": Color(0.95, 0.65, 0.25), "cor_brilho": Color(1.0, 0.75, 0.3), "cor": Color(0.8, 0.55, 0.3)}),
		"veia": material("bronze", {"cor": Color(0.35, 0.2, 0.08), "rugos": 0.35}),
		"metal": material("bronze", {"cor": Color(0.26, 0.27, 0.3), "metal": 0.85, "rugos": 0.34, "patina_qtd": 0.15, "cor_patina": Color(0.2, 0.08, 0.05), "paineis": 1.0, "escala_paineis": 1.2}),
		"luz": Modelos.brilho(Color(1.0, 0.2, 0.08), 4.5),
		"pedra": material("arenito", {"glifos": 1.0, "escala_glifos": 1.6}),
		"areia": material("arenito", {"cor_a": Color(0.82, 0.52, 0.3), "cor_b": Color(0.9, 0.66, 0.42), "areia": 1.0}),
		"placa": Shaders.material("quitina", {"cor_clara": Color(0.66, 0.44, 0.24), "cor_escura": Color(0.2, 0.1, 0.05), "cor_quina": Color(1.0, 0.82, 0.55), "iridescencia": 0.12, "metal": 0.25, "rugos": 0.45, "escala": 1.2, "pontos": 0.2}),
		"pele": Shaders.material("pele", {"cor_clara": Color(0.72, 0.42, 0.3), "cor_escura": Color(0.35, 0.14, 0.1), "cor_vinco": Color(0.12, 0.04, 0.03), "veios": 0.0, "borda": 0.05, "cor_borda": Color(1.0, 0.6, 0.4)}),
		"dente": Modelos.mat(Color(0.86, 0.8, 0.66), 0.05, 0.35),
		"ferro": material("bronze", {"cor": Color(0.2, 0.19, 0.18), "metal": 0.9, "rugos": 0.5, "patina_qtd": 0.6, "cor_patina": Color(0.36, 0.16, 0.06)}),
		"faixa": material("bronze", {"cor": Color(0.85, 0.12, 0.05), "metal": 0.4, "rugos": 0.4, "patina_qtd": 0.1}),
		"rocha": material("arenito", {"glifos": 0.0, "areia": 0.85}),
	}
	_mats["base"] = d
	return d


## Materiais dos Arenitas (pele dourada, linho, ouro, lápis) e da Dra. Lira.
static func mats_povo(lira: bool) -> Dictionary:
	var chave := "lira" if lira else "arenita"
	if _mats.has(chave):
		return _mats[chave]
	var b := mats()
	var d := {
		"ouro": b["ouro"],
		"olho": Modelos.mat(Color(0.05, 0.035, 0.03), 0.0, 0.08),
		"cabelo": Modelos.mat(Color(0.025, 0.02, 0.018), 0.1, 0.55),
	}
	if lira:
		d["pele"] = Shaders.material("pele", {"cor_clara": Color(0.86, 0.66, 0.55), "cor_escura": Color(0.6, 0.38, 0.3), "cor_vinco": Color(0.3, 0.14, 0.1), "veios": 0.0, "borda": 0.04, "cor_borda": Color(1.0, 0.8, 0.7)})
		d["tecido"] = material("linho", {"cor": Color(0.1, 0.15, 0.24), "trama": 0.5, "brilho_tecido": 0.3})
		d["metal"] = material("bronze", {"cor": Color(0.78, 0.8, 0.84), "metal": 0.6, "rugos": 0.3, "patina_qtd": 0.0, "paineis": 0.6, "escala_paineis": 4.0})
		d["cabelo"] = Modelos.mat(Color(0.22, 0.08, 0.04), 0.1, 0.5)
		d["luz"] = Modelos.brilho(Color(0.3, 0.8, 1.0), 4.0)
	else:
		d["pele"] = Shaders.material("pele", {"cor_clara": Color(0.86, 0.58, 0.3), "cor_escura": Color(0.52, 0.3, 0.13), "cor_vinco": Color(0.22, 0.1, 0.04), "veios": 0.0, "borda": 0.08, "cor_borda": Color(1.0, 0.8, 0.45)})
		d["tecido"] = material("linho", {"cor": Color(0.93, 0.9, 0.8), "listras": 0.0})
	_mats[chave] = d
	return d


static func mats_plasma(cor_a: Color, cor_b: Color, onda: bool) -> Dictionary:
	var d := {
		"plasma": material("plasma", {"cor_a": cor_a, "cor_b": cor_b}),
		"nucleo": Modelos.brilho(cor_b.lerp(Color.WHITE, 0.5), 7.0),
		"veio": material("plasma", {"cor_a": cor_b, "cor_b": Color(1, 1, 0.9), "intensidade": 3.0, "borda": 1.0}),
		"metal": material("bronze", {"cor": Color(0.16, 0.15, 0.17), "metal": 0.9, "rugos": 0.3, "patina_qtd": 0.1, "cor_patina": Color(0.4, 0.1, 0.05), "paineis": 1.0, "escala_paineis": 1.4}),
		"luz": material("bronze", {"cor": Color(0.2, 0.05, 0.03), "cor_emissao": Color(1.0, 0.15, 0.05), "emissao": 5.0}),
	}
	if onda:
		for k in ["plasma", "veio", "metal", "luz"]:
			var m := d[k] as ShaderMaterial
			m.set_shader_parameter("onda_amp", ONDA_AMP)
			m.set_shader_parameter("onda_freq", ONDA_FREQ)
			m.set_shader_parameter("onda_vel", ONDA_VEL)
			m.set_shader_parameter("cauda_amp", CAUDA_AMP)
	return d


## Materiais dos destroços: "teg" (casco claro, faixa azul) ou "armada"
## (casco carmim-negro, faixa de ouro).
static func mats_destroco(faccao: String) -> Dictionary:
	var chave := "destroco_" + faccao
	if _mats.has(chave):
		return _mats[chave]
	var teg := faccao == "teg"
	var d := {
		"casco": material("bronze", {"cor": Color(0.74, 0.76, 0.78) if teg else Color(0.22, 0.05, 0.06), "metal": 0.55, "rugos": 0.42,
			"patina_qtd": 0.0, "paineis": 1.0, "escala_paineis": 0.9, "queimado": 0.85}),
		"escuro": material("bronze", {"cor": Color(0.05, 0.045, 0.04), "metal": 0.6, "rugos": 0.6, "patina_qtd": 0.0, "queimado": 0.4}),
		"interno": material("bronze", {"cor": Color(0.3, 0.3, 0.32), "metal": 0.8, "rugos": 0.5, "patina_qtd": 0.0, "queimado": 0.6}),
		"faixa": material("bronze", {"cor": Color(0.1, 0.3, 0.85) if teg else Color(0.85, 0.6, 0.15), "metal": 0.3, "rugos": 0.4, "patina_qtd": 0.0, "queimado": 0.5}),
		"metal": material("bronze", {"cor": Color(0.7, 0.7, 0.72), "metal": 0.7, "rugos": 0.4, "patina_qtd": 0.0, "paineis": 0.8, "escala_paineis": 2.5, "queimado": 0.7}),
		"painel": material("bronze", {"cor": Color(0.04, 0.07, 0.2), "metal": 0.5, "rugos": 0.18, "patina_qtd": 0.0, "paineis": 1.0, "escala_paineis": 2.2, "queimado": 0.5}),
		"ouro": material("bronze", {"cor": Color(0.95, 0.72, 0.3), "rugos": 0.3, "patina_qtd": 0.0, "queimado": 0.6}),
	}
	_mats[chave] = d
	return d


# =============================================================================
#  UTILITÁRIOS
# =============================================================================
static func tem_glb() -> bool:
	return Modelos.malhas_glb(GLB).has("escaravelho_corpo__bronze")


## Encaixa a peça do glb no pivô (todos os campos).
static func encaixar(pai: Node3D, peca: String, m: Dictionary) -> void:
	var malhas := Modelos.malhas_glb(GLB)
	var prefixo := peca + "__"
	for nome in malhas:
		var s := String(nome)
		if s.begins_with(prefixo):
			var campo := s.substr(prefixo.length())
			var mat: Material = m.get(campo, m.get("bronze", mats()["bronze"]))
			var mi := Modelos.parte(pai, malhas[nome], mat)
			mi.name = s


## Malha de um campo de uma peça (para MultiMesh).
static func malha(peca: String, campo: String) -> Mesh:
	return Modelos.malhas_glb(GLB).get(peca + "__" + campo, null)


## Campos de uma peça (para montar um MultiMesh por campo).
static func campos(peca: String) -> Array:
	var r: Array = []
	var prefixo := peca + "__"
	for nome in Modelos.malhas_glb(GLB):
		var s := String(nome)
		if s.begins_with(prefixo):
			r.append(s.substr(prefixo.length()))
	return r


## Peça de cenário pronta (coluna, portal, cabeça colossal, rochas, destroços…).
static func cenario(peca: String, faccao: String = "") -> Node3D:
	var r := Node3D.new()
	var m := mats()
	if faccao != "":
		m = mats_destroco(faccao)
	encaixar(r, peca, m)
	return r


## Feixe aditivo de a até b (cilindro orientado).
static func feixe(pai: Node3D, a: Vector3, b: Vector3, raio: float, cor: Color, energia: float = 3.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = raio
	cm.bottom_radius = raio
	cm.height = 1.0
	cm.radial_segments = 12
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = material("feixe", {"cor": cor, "energia": energia})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	apontar_feixe(mi, a, b)
	return mi


static func apontar_feixe(mi: MeshInstance3D, a: Vector3, b: Vector3, largura: float = 1.0) -> void:
	var d := b - a
	var L := maxf(d.length(), 0.01)
	var y := d / L
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	mi.transform = Transform3D(Basis(x * largura, y * L, z * largura), (a + b) * 0.5)


static func distancia_segmento(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _gema(pai: Node3D, pos: Vector3, normal: Vector3, raio: float, mat: Material) -> Node3D:
	var no := Node3D.new()
	pai.add_child(no)
	no.position = pos
	var y := normal.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	no.basis = Basis(x, y, x.cross(y)).orthonormalized()
	var g := Modelos.parte(no, Escultor.gema(10), mat, Vector3.ZERO, Vector3.ZERO, Vector3(raio, raio * 0.55, raio) * 2.0)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return no


# =============================================================================
#  INIMIGOS
# =============================================================================
static func criar(tipo: String) -> Node3D:
	if not tem_glb():
		return null
	match tipo:
		"escaravelho":
			return _escaravelho()
		"verme_areia":
			return _verme()
		"abutre":
			return _abutre()
		"obelisco":
			return _obelisco()
		"mina_areia":
			return _mina()
		"chama_solar":
			return _chama()
		# vitrine (ferramenta): chefes e prisões montados
		"vitrine_kheprax":
			return _kheprax()
		"vitrine_arraia":
			return _arraia()
		"vitrine_sarcofago":
			return sarcofago(false, false)
		"vitrine_sarcofago_f":
			return sarcofago(true, false)
		"vitrine_lira":
			return sarcofago(true, true)
	return null


static func _escaravelho() -> Node3D:
	var r := Node3D.new()
	var m := mats()
	var corpo := Modelos.pivo(r)
	encaixar(corpo, "escaravelho_corpo", m)
	var asas: Array = []
	for lado: float in [1.0, -1.0]:
		var p := Modelos.pivo(corpo, Vector3(0.78 * lado, 0.22, -0.42))
		encaixar(p, "escaravelho_asa_d" if lado > 0 else "escaravelho_asa_e", m)
		p.rotation.y = -0.35 * lado
		asas.append([p, lado])
	r.set_meta("anim_asas", asas)
	r.set_meta("velocidade_asas", 42.0)
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.3, 1.0, 0.9)
	luz.light_energy = 1.2
	luz.omni_range = 4.0
	luz.position = Vector3(0, -0.7, 1.5)
	r.add_child(luz)
	return r


static func _abutre() -> Node3D:
	var r := Node3D.new()
	var m := mats()
	var corpo := Modelos.pivo(r)
	encaixar(corpo, "abutre_corpo", m)
	var asas: Array = []
	for lado: float in [1.0, -1.0]:
		var p := Modelos.pivo(corpo, Vector3(0.42 * lado, 0.18, -0.3))
		encaixar(p, "abutre_asa_d" if lado > 0 else "abutre_asa_e", m)
		asas.append([p, lado])
	r.set_meta("anim_asas", asas)
	r.set_meta("velocidade_asas", 5.5)
	return r


## Verme da areia: cabeça de três pétalas e anéis blindados que ondulam.
class AnimVerme extends Node3D:
	var aneis: Array[Node3D] = []
	var t := 0.0

	func _physics_process(delta: float) -> void:
		t += delta
		for i in aneis.size():
			var a := aneis[i]
			a.rotation = Vector3(sin(t * 5.0 - i * 0.7) * 0.16, sin(t * 3.6 - i * 0.55) * 0.2, 0.0)


static func _verme() -> Node3D:
	var r := Node3D.new()
	var m := mats()
	var anim := AnimVerme.new()
	r.add_child(anim)
	var cab := Modelos.pivo(anim)
	encaixar(cab, "verme_cabeca", m)
	var pai: Node3D = anim
	var z := 0.8
	for i in 7:
		var p := Modelos.pivo(pai, Vector3(0, 0, z))
		var s := 1.0 - i * 0.07
		var vis := Modelos.pivo(p, Vector3(0, 0, 0.72 * s))
		vis.scale = Vector3.ONE * s
		encaixar(vis, "verme_anel", m)
		anim.aneis.append(p)
		pai = p
		z = 1.38 * s
	r.set_meta("centro", Vector3(0, 0, 0.5))
	return r


static func _obelisco() -> Node3D:
	var r := Node3D.new()
	var m := mats()
	encaixar(r, "obelisco_base", m)
	var topo := Modelos.pivo(r, Vector3(0, 11.6, 0))
	encaixar(topo, "obelisco_topo", m)
	r.set_meta("virar", false)
	r.set_meta("cabeca", topo)
	r.set_meta("centro", Vector3(0, 9.0, 0))
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.35, 0.1)
	luz.light_energy = 2.0
	luz.omni_range = 9.0
	topo.add_child(luz)
	return r


static func _mina() -> Node3D:
	var r := Node3D.new()
	var p := Modelos.pivo(r)
	encaixar(p, "mina_areia", mats())
	r.set_meta("anim_pulso", p)
	r.set_meta("anim_rotor", p)
	return r


static func _chama() -> Node3D:
	var r := Node3D.new()
	var p := Modelos.pivo(r)
	var m := mats_plasma(Color(1.0, 0.42, 0.08), Color(1.0, 0.86, 0.42), false)
	encaixar(p, "chama_solar", m)
	r.set_meta("anim_pulso", p)
	r.set_meta("anim_rotor_z", p)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.6, 0.2)
	luz.light_energy = 2.5
	luz.omni_range = 8.0
	r.add_child(luz)
	return r


# =============================================================================
#  PRISÃO — sarcófago de bronze pendurado por correntes num guindaste da
#  Legião, a tampa entreaberta, o prisioneiro agarrado às grades.
# =============================================================================
static func prisao(tema: String) -> Node3D:
	if tema != "deserto" or not tem_glb():
		return null
	return sarcofago(randf() < 0.5, false)


static func sarcofago(feminino: bool, lira: bool) -> Node3D:
	var r := Node3D.new()
	var m := mats()
	encaixar(r, "sarcofago_caixa", m)
	var dobra := Modelos.pivo(r, Vector3(-0.86, 0.0, -0.44))
	dobra.rotation.y = 1.2
	var tampa := Modelos.pivo(dobra, Vector3.ZERO)
	encaixar(tampa, "sarcofago_tampa", m)
	# prisioneiro de pé no pedestal, mãos nas grades: Arenitas são altos
	# (~2,8 m); a Dra. Lira, humana, um pouco menor
	var s := 1.05 if lira else 1.15
	var preso := Modelos.pivo(r, Vector3(0, -1.76, -0.04 + 0.34 * s))
	preso.scale = Vector3.ONE * s
	if lira:
		encaixar(preso, "lira", mats_povo(true))
	else:
		encaixar(preso, "arenita_f" if feminino else "arenita", mats_povo(false))
	# corrente subindo até o guindaste (fora de quadro)
	var elo := malha("elo", "ferro")
	if elo:
		for i in 16:
			var e := Modelos.parte(r, elo, m["ferro"], Vector3(0, 3.35 + i * 0.62, 0), Vector3(0, PI * 0.5 * (i % 2), 0))
			e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.4, 0.85, 1.0) if lira else Color(1.0, 0.75, 0.4)
	luz.light_energy = 2.2 if lira else 1.2
	luz.omni_range = 6.0
	luz.position = Vector3(0, 0.6, -1.2)
	r.add_child(luz)
	return r


# =============================================================================
#  CHEFES
# =============================================================================
static func chefe(tipo: String) -> Node3D:
	if not tem_glb():
		return null
	match tipo:
		"kheprax":
			return _kheprax()
		"arraia_plasma":
			return _arraia()
	return null


## Raiz do Kheprax: anima patas, élitros e asas e executa os ataques próprios.
class Kheprax extends Node3D:
	var corpo: Node3D
	var elitros: Array = []   # [pivô, lado]
	var asas: Array = []
	var femures: Array = []   # [pivô, tíbia, i, lado]
	var gemas: Array[Node3D] = []
	var sol: Node3D
	var mat_sol: StandardMaterial3D
	var t := 0.0
	var abertura := 0.0
	# raio de sol
	var _carga := 0.0
	var _raio_t := 0.0
	var _raio_dir := Vector3.ZERO
	var _raio_varre := 0.0
	var _feixe: MeshInstance3D
	var _brilho_carga: MeshInstance3D
	var _chefe: Chefe
	var _tempestade := 0
	var _tempestade_cd := 0.0

	func animar(c: Chefe, delta: float) -> void:
		_chefe = c
		t += delta
		var alvo_ab := 1.0 if (c.furioso or _carga > 0.0 or _raio_t > 0.0) else 0.0
		abertura = move_toward(abertura, alvo_ab, delta * 1.4)
		var inv := c._investida > 0.0
		corpo.rotation = Vector3(-0.42 + sin(t * 1.1) * 0.05 - (0.25 if inv else 0.0), sin(t * 0.7) * 0.06, sin(t * 0.9) * 0.04)
		for e in elitros:
			var lado := float(e[1])
			var p := e[0] as Node3D
			p.rotation = Vector3(-0.15 * abertura, 0.35 * abertura * lado, 0.85 * abertura * lado + sin(t * 9.0) * 0.02 * abertura)
		for a in asas:
			var lado := float(a[1])
			var p := a[0] as Node3D
			var bater := sin(t * 26.0) * 0.5 * abertura
			p.rotation = Vector3(0.0, lerpf(-PI * 0.5 * lado, -0.2 * lado, abertura), (0.25 + bater) * lado * abertura)
			p.visible = abertura > 0.05
		for f in femures:
			var i := int(f[2])
			var lado := float(f[3])
			var ciclo := t * (5.0 if inv else 2.6) + i * 2.1 + (PI if lado < 0.0 else 0.0)
			(f[0] as Node3D).rotation = Vector3(0.0, sin(ciclo) * 0.28 * lado, (0.18 + cos(ciclo) * 0.16) * lado)
			(f[1] as Node3D).rotation = Vector3(0.0, 0.0, (-0.1 + maxf(0.0, sin(ciclo)) * 0.3) * lado)
		var pulso := 0.5 + 0.5 * sin(t * 4.0)
		if mat_sol:
			mat_sol.emission_energy_multiplier = 2.4 + pulso * 1.2 + _carga * 8.0
		_atualizar_raio(c, delta)
		_atualizar_tempestade(c, delta)

	func ataque(c: Chefe, nome: String) -> void:
		_chefe = c
		var f := c.fase
		match nome:
			"tempestade":
				_tempestade = 4 if c.furioso else 3
				_tempestade_cd = 0.3
				f.hud.aviso_curto("TEMPESTADE DE AREIA!", UI.COR_PERIGO)
				if f.has_method("rajada_tempestade"):
					f.call("rajada_tempestade", 6.0)
				Game.sfx.tocar("giro", -3.0, 0.0)
			"rolar":
				c._investida = 2.4
				var n := 3 if c.furioso else 2
				for i in n:
					_bola_areia(c, i, n)
				f.hud.aviso_curto("BOLAS DE AREIA!", UI.COR_PERIGO)
				Game.sfx.tocar("giro", 0.0, 0.0)
			"enxame":
				var n := 7 if c.furioso else 5
				for i in n:
					var a := TAU * i / n
					var pos := c.global_position + Vector3(cos(a) * 12.0, sin(a) * 6.0 + 2.0, 8.0)
					var e := f.criar_inimigo("escaravelho", pos, "onda", {"vel": 26.0 + i, "amp": 5.0, "fase": a})
					e.hp *= 0.6
				f.hud.aviso_curto("ENXAME!", UI.COR_PERIGO)
			"raio_sol":
				_carga = 1.6
				_raio_varre = 1.0 if c.furioso else 0.0
				var alvo := f.jogador.global_position
				_raio_dir = (alvo - sol.global_position).normalized()
				f.hud.aviso_curto("O SOL DO FARAÓ!", UI.COR_PERIGO)
				Game.sfx.tocar("alerta", -6.0, 0.0)

	func _bola_areia(c: Chefe, i: int, n: int) -> void:
		var f := c.fase
		var malhas := Modelos.malhas_glb(ModelosArenaria.GLB)
		var vis := Node3D.new()
		var s := 3.2
		for campo in ["areia", "bronze", "luz"]:
			var mm: Mesh = malhas.get("mina_areia__" + campo, null)
			if mm:
				var mat: Material = ModelosArenaria.mats()[campo]
				Modelos.parte(vis, mm, mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * s)
		var x := lerpf(-10.0, 10.0, (i + 0.5) / float(n)) + randf_range(-3.0, 3.0)
		var pos := Vector3(x, f.altura_trilho + randf_range(-4.0, 4.0), c.global_position.z + 8.0)
		var o := f.criar_obstaculo(pos, vis, [Obstaculo.esfera(1.9 * s)], null, 30.0, 25.0)
		o.deriva = Vector3(0, 0, -f.velocidade_base + 30.0 + randf() * 8.0)
		o.rotacao = Vector3(4.0, 0.0, randf_range(-1.0, 1.0))
		o.pontos = 150
		var tw := o.create_tween()
		tw.tween_interval(9.0)
		tw.tween_callback(o.queue_free)

	func _atualizar_tempestade(c: Chefe, delta: float) -> void:
		if _tempestade <= 0:
			return
		_tempestade_cd -= delta
		if _tempestade_cd > 0.0:
			return
		_tempestade -= 1
		_tempestade_cd = 1.05
		var f := c.fase
		var z := c.global_position.z + 14.0
		var gx := randi_range(-4, 2)
		var gy := randi_range(-2, 2)
		var deriva := randf_range(-4.0, 4.0)
		for ix in range(-6, 7):
			for iy in range(-3, 4):
				if ix >= gx and ix <= gx + 2 and iy >= gy and iy <= gy + 2:
					continue
				if randf() < 0.18:
					continue
				var p := Vector3(ix * 2.5 + randf_range(-0.4, 0.4), f.altura_trilho + iy * 2.5, z + randf_range(-2.0, 2.0))
				f.projeteis.disparar_inimigo(p, Vector3(deriva, 0, 17.0), 12.0, "bola")
		Game.sfx.tocar("laser_inimigo", -4.0)
		f.tremer(0.2)

	func _atualizar_raio(c: Chefe, delta: float) -> void:
		var f := c.fase
		if _carga > 0.0:
			_carga -= delta
			if _brilho_carga == null:
				_brilho_carga = Modelos.parte(sol, Modelos.esfera(16), Modelos.brilho(Color(1.0, 0.8, 0.35), 6.0, true))
				_brilho_carga.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var k := 1.0 - maxf(_carga, 0.0) / 1.6
			_brilho_carga.scale = Vector3.ONE * (0.5 + k * 3.5)
			_brilho_carga.visible = true
			if _carga <= 0.0:
				_brilho_carga.visible = false
				_raio_t = 1.3 if _raio_varre > 0.0 else 0.9
				Game.sfx.tocar("laser_inimigo", 2.0)
				f.tremer(0.4)
		if _raio_t > 0.0:
			_raio_t -= delta
			var o := sol.global_position
			var dir := _raio_dir
			if _raio_varre > 0.0:
				dir = dir.rotated(Vector3.UP, sin((1.3 - _raio_t) / 1.3 * PI - PI * 0.5) * 0.35)
			var fim := o + dir * 240.0
			if _feixe == null:
				_feixe = ModelosArenaria.feixe(f, o, fim, 1.4, Color(1.0, 0.7, 0.25), 5.0)
			_feixe.visible = true
			ModelosArenaria.apontar_feixe(_feixe, o, fim)
			var j := f.jogador
			if j.vivo and ModelosArenaria.distancia_segmento(j.global_position, o, fim) < 2.4:
				j.receber_dano(28.0 * delta * 3.0, j.global_position)
			if _raio_t <= 0.0 and _feixe:
				_feixe.visible = false

	func _exit_tree() -> void:
		if is_instance_valid(_feixe):
			_feixe.queue_free()


static func _kheprax() -> Node3D:
	var malhas := Modelos.malhas_glb(GLB)
	if not malhas.has("kheprax_corpo__bronze"):
		return null
	var r := Kheprax.new()
	r.name = "Kheprax"
	var m := mats()
	var corpo := Modelos.pivo(r)
	r.corpo = corpo
	encaixar(corpo, "kheprax_corpo", m)
	# núcleo: o sol do faraó, protegido por escudo até as gemas caírem
	var mat_sol := Modelos.brilho(Color(1.0, 0.72, 0.25), 3.0)
	r.mat_sol = mat_sol
	var sol := _gema(corpo, KH_NUCLEO + KH_NUCLEO_N * 0.15, KH_NUCLEO_N, 0.85, mat_sol)
	r.sol = sol
	var esc := Modelos._escudo(corpo, KH_NUCLEO + KH_NUCLEO_N * 0.4, 2.6, Color(1.0, 0.7, 0.3))
	var fracos: Array = []
	var mat_gema := Modelos.brilho(Color(0.2, 1.0, 0.85), 2.2)
	for lado: float in [1.0, -1.0]:
		var s := Vector3(lado, 1, 1)
		var pe := Modelos.pivo(corpo, KH_ELITRO * s)
		encaixar(pe, "kheprax_elitro_d" if lado > 0 else "kheprax_elitro_e", m)
		r.elitros.append([pe, lado])
		for g in KH_GEMAS:
			var pos: Vector3 = (g[0] as Vector3) * s - KH_ELITRO * s
			var n: Vector3 = (g[1] as Vector3) * s
			var no := _gema(pe, pos + n * 0.12, n, 0.55, mat_gema)
			fracos.append({"no": no, "hp": 55.0, "raio": 1.5})
		var pa := Modelos.pivo(corpo, KH_ASA * s)
		encaixar(pa, "kheprax_asa_d" if lado > 0 else "kheprax_asa_e", m)
		pa.visible = false
		r.asas.append([pa, lado])
		for i in 3:
			var pf := Modelos.pivo(corpo, (KH_COXA[i] as Vector3) * s)
			encaixar(pf, "kheprax_femur%d_%s" % [i, "d" if lado > 0 else "e"], m)
			var pt := Modelos.pivo(pf, ((KH_JOELHO[i] as Vector3) - (KH_COXA[i] as Vector3)) * s)
			encaixar(pt, "kheprax_tibia%d_%s" % [i, "d" if lado > 0 else "e"], m)
			r.femures.append([pf, pt, i, lado])
	for lado: float in [1.0, -1.0]:
		var olho := OmniLight3D.new()
		olho.light_color = Color(1.0, 0.15, 0.05)
		olho.light_energy = 2.0
		olho.omni_range = 7.0
		olho.position = Vector3(2.3 * lado, 0.5, -7.2)
		corpo.add_child(olho)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.75, 0.35)
	luz.light_energy = 3.0
	luz.omni_range = 16.0
	luz.position = KH_NUCLEO + KH_NUCLEO_N * 3.0
	corpo.add_child(luz)
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": sol, "hp": 150.0, "raio": 2.0})
	r.set_meta("escudo", esc)
	return r


## Raiz da Arraia de Plasma: ondula as asas (shader) e leva os implantes
## da Armada junto; ataques de plasma.
class Arraia extends Node3D:
	var corpo: Node3D
	var materiais: Array = []
	var implantes: Array = []   # [nó, posição base]
	var nucleo: Node3D
	var t := 0.0
	var _descargas: Array = []  # [pos, tempo, marcador]
	var _chicote := 0
	var _chicote_cd := 0.0
	var _chicote_lado := 1.0
	var _ondas := 0
	var _ondas_cd := 0.0

	func animar(c: Chefe, delta: float) -> void:
		t += delta
		for mm in materiais:
			(mm as ShaderMaterial).set_shader_parameter("tempo", t)
		var inv := c._investida > 0.0
		corpo.rotation = Vector3(-0.55 - (0.35 if inv else 0.0) + sin(t * 0.8) * 0.05, sin(t * 0.5) * 0.08, sin(t * 0.6) * 0.1)
		for par in implantes:
			var no := par[0] as Node3D
			var b: Vector3 = par[1]
			var k := smoothstep(1.5, 12.0, absf(b.x))
			var fa := absf(b.x) * ModelosArenaria.ONDA_FREQ - t * ModelosArenaria.ONDA_VEL + b.z * 0.12
			no.position = b + Vector3(0, ModelosArenaria.ONDA_AMP * sin(fa) * k, 0)
		if nucleo:
			nucleo.rotation.y += delta * (2.0 if c.furioso else 0.8)
			var s := 1.0 + sin(t * 5.0) * 0.06
			nucleo.scale = Vector3.ONE * s
		_atualizar(c, delta)

	func ataque(c: Chefe, nome: String) -> void:
		var f := c.fase
		match nome:
			"ondas":
				_ondas = 3 if c.furioso else 2
				_ondas_cd = 0.0
			"chicote":
				_chicote = 14 if c.furioso else 10
				_chicote_cd = 0.0
				_chicote_lado = -_chicote_lado
				f.hud.aviso_curto("CHICOTE DE PLASMA!", UI.COR_PERIGO)
			"descarga":
				var n := 4 if c.furioso else 3
				for i in n:
					var x := clampf(f.jogador.position.x + randf_range(-7.0, 7.0) if i > 0 else f.jogador.position.x, -f.limite_x, f.limite_x)
					var y := clampf(f.jogador.position.y + randf_range(-4.0, 4.0) if i > 0 else f.jogador.position.y, f.limite_y_min, f.limite_y_max)
					var marca := ModelosArenaria.feixe(f.trilho, Vector3(x, y - 30.0, -2.0), Vector3(x, y + 30.0, -2.0), 0.25, Color(1.0, 0.5, 0.2), 1.0)
					_descargas.append([Vector2(x, y), 1.1 + i * 0.25, marca, false])
				f.hud.aviso_curto("DESCARGA!", UI.COR_PERIGO)
				Game.sfx.tocar("alerta", -8.0, 0.0)
			"mergulho":
				c._investida = 2.4
				Game.sfx.tocar("giro", 0.0, 0.0)

	func _atualizar(c: Chefe, delta: float) -> void:
		var f := c.fase
		if _ondas > 0:
			_ondas_cd -= delta
			if _ondas_cd <= 0.0:
				_ondas -= 1
				_ondas_cd = 0.7
				var o := nucleo.global_position if nucleo else c.global_position
				var n := 24 if c.furioso else 18
				var fase_a := randf() * TAU
				for i in n:
					var a := TAU * i / n + fase_a
					var d := Vector3(cos(a) * 0.55, sin(a) * 0.32, 1.0).normalized()
					f.projeteis.disparar_inimigo(o, d * 30.0, 10.0, "bola")
				Game.sfx.tocar("laser_inimigo", -6.0)
		if _chicote > 0:
			_chicote_cd -= delta
			if _chicote_cd <= 0.0:
				_chicote -= 1
				_chicote_cd = 0.07
				var k := float(_chicote) / 14.0
				var o := c.global_position + Vector3(0, 0, 6.0)
				var alvo := Vector3(lerpf(-16.0, 16.0, k) * _chicote_lado, f.altura_trilho + sin(k * PI * 2.0) * 3.0, f.trilho.position.z)
				f.projeteis.disparar_inimigo(o, (alvo - o).normalized() * 55.0, 11.0, "bola")
		for d in _descargas:
			d[1] = float(d[1]) - delta
			var marca := d[2] as MeshInstance3D
			var pp := d[0] as Vector2
			var a := Vector3(pp.x, pp.y - 30.0, -2.0)
			var b := Vector3(pp.x, pp.y + 30.0, -2.0)
			if float(d[1]) > 0.0:
				if is_instance_valid(marca):
					ModelosArenaria.apontar_feixe(marca, a, b, 1.0 + sin(t * 30.0) * 0.4)
			elif float(d[1]) > -0.35:
				if is_instance_valid(marca) and not bool(d[3]):
					d[3] = true
					ModelosArenaria.apontar_feixe(marca, a, b, 8.0)
					(marca.material_override as ShaderMaterial).set_shader_parameter("energia", 6.0)
					f.tremer(0.25)
					Game.sfx.tocar("explosao", -8.0)
					var p := d[0] as Vector2
					var j := f.jogador
					if j.vivo and Vector2(j.position.x, j.position.y).distance_to(p) < 2.6:
						j.receber_dano(26.0, j.global_position)
			else:
				if is_instance_valid(marca):
					marca.queue_free()
		_descargas = _descargas.filter(func(d: Array) -> bool: return float(d[1]) > -0.35)

	func _exit_tree() -> void:
		for d in _descargas:
			if is_instance_valid(d[2]):
				(d[2] as Node).queue_free()


static func _arraia() -> Node3D:
	var malhas := Modelos.malhas_glb(GLB)
	if not malhas.has("arraia_corpo__plasma"):
		return null
	var r := Arraia.new()
	r.name = "Arraia"
	var m := mats_plasma(Color(1.0, 0.3, 0.12), Color(1.0, 0.75, 0.4), true)
	for k in m:
		if m[k] is ShaderMaterial:
			r.materiais.append(m[k])
	var corpo := Modelos.pivo(r)
	r.corpo = corpo
	encaixar(corpo, "arraia_corpo", m)
	var nuc := Modelos.pivo(corpo, Vector3(0, 0.1, 0.4))
	var mn := Modelos.brilho(Color(1.0, 0.92, 0.65), 7.0)
	encaixar(nuc, "arraia_nucleo", {"nucleo": mn})
	r.nucleo = nuc
	var esc := Modelos._escudo(corpo, Vector3(0, 0.1, 0.4), 3.0, Color(1.0, 0.55, 0.25))
	var fracos: Array = []
	var mi := {
		"metal": material("bronze", {"cor": Color(0.16, 0.15, 0.17), "metal": 0.9, "rugos": 0.3, "patina_qtd": 0.0, "paineis": 1.0, "escala_paineis": 3.0}),
		"escuro": material("bronze", {"cor": Color(0.05, 0.04, 0.04), "metal": 0.7, "rugos": 0.45, "patina_qtd": 0.0}),
		"luz": Modelos.brilho(Color(1.0, 0.2, 0.08), 5.0),
	}
	for s in ARRAIA_SOQUETES:
		var pos: Vector3 = s[0]
		var n: Vector3 = (s[1] as Vector3).normalized()
		var no := Modelos.pivo(corpo, pos + n * 0.1)
		var x := n.cross(Vector3.FORWARD).normalized()
		var base := Node3D.new()
		no.add_child(base)
		base.basis = Basis(x, n, x.cross(n)).orthonormalized()
		base.scale = Vector3.ONE * 1.5
		encaixar(base, "arraia_implante", mi)
		r.implantes.append([no, no.position])
		fracos.append({"no": no, "hp": 50.0, "raio": 1.8})
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.55, 0.2)
	luz.light_energy = 4.0
	luz.omni_range = 22.0
	nuc.add_child(luz)
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": nuc, "hp": 140.0, "raio": 2.2})
	r.set_meta("escudo", esc)
	return r


# =============================================================================
#  GUERRA NO CÉU — a TEG contra a Armada Suprema ao fundo: duas frotas
#  trocando feixes, clarões de explosão, caças cruzando e naves abatidas
#  caindo com rastro de fumaça. Fica preso ao trilho (sempre à vista).
#  Os modelos vêm de outro módulo (teg_* / armada_*); sem eles, silhuetas.
# =============================================================================
class Guerra extends Node3D:
	var fase: FaseBase
	var y_min := 70.0
	var y_max := 230.0
	var chao := -25.0
	var intensidade := 1.0
	var t := 0.0
	var teg: Array[Node3D] = []
	var armada: Array[Node3D] = []
	var _efeitos: Array = []   # [nó, vida, tipo, dados]
	var _cd_feixe := 0.5
	var _cd_queda := 3.0
	var _cd_cacas := 2.0
	var _mat_fumaca: StandardMaterial3D

	func iniciar(f: FaseBase) -> void:
		fase = f
		var r := RandomNumberGenerator.new()
		r.seed = 77
		for i in 5:
			var tipo := "teg_fragata" if i < 2 else "teg_caca"
			var n := ModelosArenaria.nave(tipo)
			add_child(n)
			n.position = Vector3(r.randf_range(-420.0, -90.0), r.randf_range(y_min + 30.0, y_max), r.randf_range(-950.0, -600.0))
			n.rotation.y = -PI * 0.5 + r.randf_range(-0.3, 0.3)   # frente (-Z) para a Armada (+X)
			n.scale = Vector3.ONE * (4.0 if i < 2 else 2.5)
			teg.append(n)
		for i in 5:
			var tipo := "armada_cruzador" if i < 2 else "armada_caca"
			var n := ModelosArenaria.nave(tipo)
			add_child(n)
			n.position = Vector3(r.randf_range(90.0, 420.0), r.randf_range(y_min + 30.0, y_max), r.randf_range(-1000.0, -640.0))
			n.rotation.y = PI * 0.5 + r.randf_range(-0.3, 0.3)    # frente (-Z) para a TEG (-X)
			n.scale = Vector3.ONE * (4.5 if i < 2 else 2.5)
			armada.append(n)

	func _physics_process(delta: float) -> void:
		if fase == null:
			return
		t += delta
		# frotas manobram devagar
		for i in teg.size():
			var n := teg[i]
			n.position += Vector3(sin(t * 0.13 + i) * 4.0, sin(t * 0.2 + i * 2.0) * 1.5, 0) * delta
		for i in armada.size():
			var n := armada[i]
			n.position += Vector3(sin(t * 0.11 + i * 1.7) * 4.0, cos(t * 0.17 + i) * 1.5, 0) * delta
		_cd_feixe -= delta * intensidade
		if _cd_feixe <= 0.0:
			_cd_feixe = randf_range(0.25, 0.9)
			_trocar_tiros()
		_cd_queda -= delta * intensidade
		if _cd_queda <= 0.0:
			_cd_queda = randf_range(4.0, 8.0)
			_nave_caindo()
		_cd_cacas -= delta * intensidade
		if _cd_cacas <= 0.0:
			_cd_cacas = randf_range(3.0, 6.0)
			_cacas_cruzando()
		for e in _efeitos:
			e[1] = float(e[1]) - delta
			var no := e[0] as Node3D
			if not is_instance_valid(no):
				continue
			match str(e[2]):
				"feixe":
					var mm := (no as MeshInstance3D).material_override as ShaderMaterial
					mm.set_shader_parameter("alfa", clampf(float(e[1]) / 0.35, 0.0, 1.0))
				"clarao":
					var k := 1.0 - float(e[1]) / float(e[3])
					no.scale = Vector3.ONE * (4.0 + k * 26.0) * float(e[4])
					var mt := (no as MeshInstance3D).material_override as StandardMaterial3D
					mt.albedo_color.a = (1.0 - k) * 0.9
				"queda":
					var v: Vector3 = e[3]
					v.y -= 9.0 * delta
					e[3] = v
					no.position += v * delta
					no.rotate_object_local(Vector3.FORWARD, delta * 1.6)
					no.rotate_object_local(Vector3.RIGHT, delta * 0.4)
					if no.position.y < chao:
						_clarao(no.position, Color(1.0, 0.55, 0.2), 2.5)
						e[1] = 0.0
				"caca":
					var v2: Vector3 = e[3]
					no.position += v2 * delta
					if randf() < delta * 1.5:
						var alvo := no.position + v2.normalized() * 260.0
						_feixe(no.position, alvo, Color(0.5, 0.8, 1.0) if float(e[4]) > 0.0 else Color(1.0, 0.3, 0.2), 0.6)
			if float(e[1]) <= 0.0:
				no.queue_free()
		_efeitos = _efeitos.filter(func(e: Array) -> bool: return float(e[1]) > 0.0 and is_instance_valid(e[0]))

	func _trocar_tiros() -> void:
		if teg.is_empty() or armada.is_empty():
			return
		var a := teg[randi() % teg.size()]
		var b := armada[randi() % armada.size()]
		var de_teg := randf() < 0.5
		var o := a.position if de_teg else b.position
		var alvo := (b.position if de_teg else a.position) + Vector3(randf_range(-30, 30), randf_range(-15, 15), randf_range(-30, 30))
		_feixe(o, alvo, Color(0.45, 0.75, 1.0) if de_teg else Color(1.0, 0.28, 0.18), 1.4 if randf() < 0.3 else 0.7)
		if randf() < 0.45:
			_clarao(alvo, Color(1.0, 0.7, 0.35), randf_range(0.6, 1.4))

	func _feixe(a: Vector3, b: Vector3, cor: Color, largura: float) -> void:
		var mi := ModelosArenaria.feixe(self, a, b, largura, cor, 4.0)
		_efeitos.append([mi, 0.35, "feixe", null])

	func _clarao(p: Vector3, cor: Color, tam: float) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = Modelos.esfera(12)
		var m := Modelos.brilho(cor, 5.0, true)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.position = p
		var vida := randf_range(0.6, 1.1)
		_efeitos.append([mi, vida, "clarao", vida, tam])

	func _nave_caindo() -> void:
		var de_teg := randf() < 0.5
		var tipo := ("teg_caca" if randf() < 0.6 else "teg_fragata") if de_teg else ("armada_caca" if randf() < 0.6 else "armada_cruzador")
		var n := ModelosArenaria.nave(tipo)
		add_child(n)
		var x := randf_range(-380.0, 380.0)
		n.position = Vector3(x, randf_range(y_max * 0.7, y_max), randf_range(-900.0, -520.0))
		n.scale = Vector3.ONE * (2.5 if tipo.ends_with("caca") else 3.5)
		n.rotation = Vector3(-0.5, randf() * TAU, randf_range(-0.6, 0.6))
		var v := Vector3(-signf(x) * randf_range(15.0, 35.0), -randf_range(6.0, 14.0), randf_range(-10.0, 10.0))
		# fogo e fumaça
		var fogo := MeshInstance3D.new()
		fogo.mesh = Modelos.esfera(10)
		fogo.material_override = Modelos.brilho(Color(1.0, 0.5, 0.15), 6.0, true)
		fogo.scale = Vector3.ONE * 2.2
		fogo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(fogo)
		n.add_child(_fumaca())
		_clarao(n.position, Color(1.0, 0.6, 0.25), 1.2)
		_efeitos.append([n, 30.0, "queda", v])

	func _cacas_cruzando() -> void:
		var de_teg := randf() < 0.5
		var lado := -1.0 if randf() < 0.5 else 1.0
		var y := randf_range(y_min, y_max * 0.8)
		var z := randf_range(-700.0, -380.0)
		for i in randi_range(2, 4):
			var n := ModelosArenaria.nave("teg_caca" if de_teg else "armada_caca")
			add_child(n)
			n.scale = Vector3.ONE * 2.0
			n.position = Vector3(lado * 520.0 + i * 14.0 * lado, y + i * 6.0, z + i * 12.0)
			var v := Vector3(-lado * randf_range(110.0, 150.0), randf_range(-5.0, 5.0), randf_range(-10.0, 10.0))
			n.basis = Basis.looking_at(v.normalized(), Vector3.UP)
			_efeitos.append([n, 9.0, "caca", v, 1.0 if de_teg else -1.0])

	func _fumaca() -> GPUParticles3D:
		var p := GPUParticles3D.new()
		p.amount = 60
		p.lifetime = 4.0
		p.local_coords = false
		var pm := ParticleProcessMaterial.new()
		pm.gravity = Vector3(0, 1.5, 0)
		pm.initial_velocity_min = 0.5
		pm.initial_velocity_max = 2.0
		pm.spread = 40.0
		pm.scale_min = 3.0
		pm.scale_max = 6.0
		var curva := Curve.new()
		curva.add_point(Vector2(0, 0.4))
		curva.add_point(Vector2(1, 2.4))
		var ct := CurveTexture.new()
		ct.curve = curva
		pm.scale_curve = ct
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.6, 0.25, 0.9))
		g.set_color(1, Color(0.12, 0.1, 0.09, 0.0))
		g.add_point(0.15, Color(0.25, 0.2, 0.18, 0.8))
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		p.process_material = pm
		var q := QuadMesh.new()
		q.size = Vector2.ONE * 4.0
		if _mat_fumaca == null:
			_mat_fumaca = StandardMaterial3D.new()
			_mat_fumaca.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_mat_fumaca.vertex_color_use_as_albedo = true
			_mat_fumaca.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_mat_fumaca.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			_mat_fumaca.albedo_texture = Efeitos.textura_suave()
		q.material = _mat_fumaca
		p.draw_pass_1 = q
		p.visibility_aabb = AABB(Vector3(-300, -300, -300), Vector3(600, 600, 600))
		return p


## Nave da guerra: modelo do módulo das naves (teg_*/armada_*) ou silhueta.
## O modelo é normalizado para um comprimento padrão (as escalas da Guerra
## valem para qualquer módulo de naves).
static func nave(tipo: String) -> Node3D:
	var n: Variant = Modelos.do_modulo("criar", tipo)
	if n is Node3D:
		var grande := tipo.ends_with("fragata") or tipo.ends_with("cruzador")
		var caixa := _caixa_malhas(n as Node3D, Transform3D.IDENTITY)
		var maior := maxf(caixa.size.x, maxf(caixa.size.y, caixa.size.z))
		if maior > 0.01:
			(n as Node3D).scale = Vector3.ONE * ((30.0 if grande else 5.0) / maior)
		var r := Node3D.new()
		r.add_child(n as Node3D)
		return r
	return _silhueta(tipo)


## Caixa das malhas de um modelo (sem partículas), no espaço da raiz.
static func _caixa_malhas(no: Node, t: Transform3D) -> AABB:
	var caixa := AABB()
	var vazio := true
	for c in no.get_children():
		if not c is Node3D:
			continue
		var tc := t * (c as Node3D).transform
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			var b := tc * (c as MeshInstance3D).get_aabb()
			caixa = b if vazio else caixa.merge(b)
			vazio = false
		var sub := _caixa_malhas(c, tc)
		if sub.size != Vector3.ZERO:
			caixa = sub if vazio else caixa.merge(sub)
			vazio = false
	return caixa


static func _silhueta(tipo: String) -> Node3D:
	var r := Node3D.new()
	var teg := tipo.begins_with("teg")
	var grande := tipo.ends_with("fragata") or tipo.ends_with("cruzador")
	var chave := "silhueta_" + ("teg" if teg else "armada")
	if not _mats.has(chave):
		_mats[chave] = [
			material("bronze", {"cor": Color(0.62, 0.66, 0.72) if teg else Color(0.18, 0.04, 0.05), "metal": 0.7, "rugos": 0.35, "patina_qtd": 0.0, "paineis": 1.0, "escala_paineis": 1.5}),
			Modelos.brilho(Color(0.4, 0.75, 1.0) if teg else Color(1.0, 0.3, 0.15), 6.0),
		]
	var m: Material = (_mats[chave] as Array)[0]
	var luz: Material = (_mats[chave] as Array)[1]
	if grande:
		Modelos.parte(r, Escultor.fuso(1.0, 12.0, 0.25), m, Vector3.ZERO, Vector3(-PI * 0.5, 0, 0), Vector3(1.6, 1.0, 1.0))
		Modelos.parte(r, Modelos.cilindro(0.5, 6), m, Vector3(0, 1.4, 2.0), Vector3.ZERO, Vector3(1.5, 2.0, 3.0))
		for lado: float in [-1.0, 1.0]:
			Modelos.parte(r, Escultor.fuso(0.5, 6.0, 0.2), m, Vector3(2.0 * lado, -0.3, 2.5), Vector3(-PI * 0.5, 0, 0))
			Modelos.parte(r, Modelos.esfera(8), luz, Vector3(2.0 * lado, -0.3, 5.6), Vector3.ZERO, Vector3.ONE * 0.8)
	else:
		Modelos.parte(r, Escultor.fuso(0.6, 5.0, 0.2), m, Vector3.ZERO, Vector3(-PI * 0.5, 0, 0))
		Modelos.parte(r, Escultor.lamina(4.5, 0.12, 2.0, 0.0), m, Vector3(0, 0, 0.8), Vector3(0, 0, PI * 0.5))
		Modelos.parte(r, Modelos.esfera(8), luz, Vector3(0, 0, 2.6), Vector3.ZERO, Vector3.ONE * 0.6)
	return r

class_name ModelosIgnea
## =============================================================================
##  ÍGNEA, o Planeta Vulcânico, e o CORREDOR DAS CINZAS — modelos esculpidos.
##
##  As malhas vêm de res://modelos3d/ignea.glb (ferramentas/esculpir/ignea.py,
##  dual contouring: arestas vivas, nada arredondado). Cada nó do .glb se chama
##  "<modelo>_<pivô>__<campo>" e já está nas coordenadas do pivô; aqui montamos
##  a hierarquia animável e escolhemos o material de cada campo.
##
##  Inimigos (Modelos.criar consulta este módulo primeiro):
##    mariposa_brasa  anim_asas (2 pivôs, batida lenta)
##    salamandra      anim_cauda (kamikaze planador)
##    golem_magma     anim_pernas, cabeca = torso (mira), virar = false
##    geiser          cabeca (mira), virar = false (torre)
##    bolha_lava      anim_pulso (mina)
##    meteoro         kamikaze com rastro de fogo
##  Prisão (tema "vulcao"): jaula de obsidiana com Ígneos acorrentados.
##  Chefes: "ignar" (Ignar, o Senhor das Brasas) e "encouracado" (Encouraçado
##  Fornalha), com animação e ataques próprios (classes internas).
##
##  Shaders novos ficam aqui como constantes (crosta, magma, obsidiana,
##  basalto, pele dos Ígneos, membrana, tecido, rio de lava, céu de cinzas,
##  vulcão distante, ondulação de calor e feixes de batalha).
## =============================================================================

const GLB := "res://modelos3d/ignea.glb"
const TIPOS := ["mariposa_brasa", "salamandra", "golem_magma", "geiser", "bolha_lava", "meteoro"]

## Configuração dos chefes (mesmo formato de Chefe.CONFIG).
## "corpo" fica atrás dos pontos fracos (+Z local = longe do jogador).
const CHEFES := {
	"ignar": {
		"ataques": ["leque", "meteoros", "punho", "rajada", "jatos", "onda_lava", "lacaios", "punho", "anel", "meteoros", "jatos", "onda_lava"],
		"lacaio": ["mariposa_brasa", "salamandra"], "bala": "bola",
		"offset": Vector3(0, -18, -80), "entrada": Vector3(0, -50, -30), "escala": 4.2, "investida": 20.0,
		"corpo": [[2.3, Vector3(0, 3.2, 1.1)], [1.5, Vector3(0, 7.1, 0.5)], [2.2, Vector3(0, 0.7, 0.9)]],
	},
	"encouracado": {
		"ataques": ["salva", "leque", "escoria", "rajada", "forja", "lacaios", "salva", "anel", "escoria", "forja"],
		"lacaio": ["drone", "caca"], "bala": "bola",
		"offset": Vector3(0, -3, -96), "entrada": Vector3(0, 40, -320), "escala": 3.0, "investida": 30.0,
		"corpo": [[3.0, Vector3(0, 0.3, 1.2)], [3.0, Vector3(0, 0.3, 5.6)], [2.2, Vector3(0, 0.0, -3.3)]],
	},
}

# Pivôs de Ignar (unidades do modelo; ver ignea.py)
const IG_CAB := Vector3(0.0, 6.15, -0.3)
const IG_OMB := Vector3(3.0, 5.15, 0.15)
const IG_COT := Vector3(0.55, -2.7, -0.45)
const IG_PUL := Vector3(-0.25, -0.7, -2.1)
const IG_NUC := Vector3(0.0, 3.95, -1.55)
const IG_GEMA := Vector3(0.45, 0.62, -0.95)

static var _mats: Dictionary = {}
static var _sh: Dictionary = {}


# =============================================================================
#  SHADERS
# =============================================================================
## Relevo por gradiente de superfície (bump sem textura, nítido de perto).
const _RELEVO := """
vec3 relevo(vec3 n, vec3 pv, float h, float forca) {
	vec3 dpdx = dFdx(pv);
	vec3 dpdy = dFdy(pv);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 g = sign(det) * (dhx * r1 + dhy * r2);
	return normalize(abs(det) * n - g * forca);
}
vec3 voronoi3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	float id = 0.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 r = g + hash33(i + g) - f;
				float d = dot(r, r);
				if (d < f1) {
					f2 = f1;
					f1 = d;
					id = hash13(i + g + 7.7);
				} else if (d < f2) {
					f2 = d;
				}
			}
		}
	}
	return vec3(sqrt(f1), sqrt(f2), id);
}
"""

## Casca de rocha vulcânica: basalto escuro facetado, arestas lascadas mais
## claras, cinza assentada nas faces de cima e brasa no fundo das frestas
## (oclusão gravada em COLOR.r; convexidade em COLOR.g).
const SH_CROSTA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_a : source_color = vec3(0.075, 0.064, 0.06);
uniform vec3 cor_b : source_color = vec3(0.2, 0.175, 0.16);
uniform vec3 cor_cinza : source_color = vec3(0.34, 0.32, 0.31);
uniform vec3 cor_calor : source_color = vec3(1.0, 0.3, 0.04);
uniform float calor = 1.0;
uniform float cinza = 0.35;
uniform float escala = 1.0;
uniform float pulso = 0.0;
uniform float aspereza = 0.6;
#RUIDO
#RELEVO
varying vec3 p_obj;
varying vec3 n_obj;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	vec3 p = p_obj * escala;
	float n = fbm3(p * 1.7, 4);
	vec3 vz = voronoi3(p * 6.0);
	float nf = ruido3(p * 17.0);
	vec3 c = mix(cor_a, cor_b, smoothstep(0.3, 0.78, n));
	c *= 0.82 + 0.3 * vz.z + nf * 0.14;
	float lasca = smoothstep(0.6, 0.86, conv);
	c = mix(c, c * 1.7 + 0.025, lasca * 0.55);
	float topo = smoothstep(0.5, 0.92, normalize(n_obj).y + (n - 0.5) * 0.5);
	c = mix(c, cor_cinza * (0.8 + nf * 0.3), topo * cinza);
	ALBEDO = c;
	ROUGHNESS = clamp(0.78 + nf * 0.14 - lasca * 0.18, 0.0, 1.0);
	SPECULAR = 0.4;
	AO = mix(0.2, 1.0, ao);
	AO_LIGHT_AFFECT = 0.55;
	// microfraturas: degraus secos entre as lascas de Voronoi
	float h = smoothstep(0.0, 0.07, vz.y - vz.x) * 0.6 + nf * 0.25;
	NORMAL = relevo(NORMAL, VERTEX, h, aspereza * 0.02);
	float fresta = smoothstep(0.72, 0.18, ao);
	float bat = 1.0 + pulso * 0.4 * sin(TIME * 2.3 + p_obj.y * 1.7 + p_obj.x);
	EMISSION = cor_calor * fresta * fresta * calor * (0.5 + 0.9 * n) * bat;
}
"""

## Magma vivo: correntes lentas, pele que esfria em placas escuras, brilho HDR.
const SH_MAGMA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_quente : source_color = vec3(1.0, 0.62, 0.16);
uniform vec3 cor_brasa : source_color = vec3(1.0, 0.16, 0.015);
uniform vec3 cor_casca : source_color = vec3(0.05, 0.025, 0.02);
uniform float energia = 4.0;
uniform float fluxo = 0.22;
uniform float casca = 0.35;
uniform float escala = 1.0;
uniform float pulso = 1.0;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	vec3 p = p_obj * escala;
	vec3 q = p + vec3(TIME * fluxo * 0.3, -TIME * fluxo, TIME * fluxo * 0.2);
	float n = fbm3(q * 2.2, 4);
	float n2 = fbm3(p * 5.0 + vec3(n * 2.0) + TIME * 0.06, 3);
	float quente = smoothstep(0.3, 0.8, n + n2 * 0.45);
	vec3 e = mix(cor_brasa, cor_quente, quente);
	float pele = smoothstep(0.56, 0.68, n2) * casca;
	ALBEDO = cor_casca * pele;
	ROUGHNESS = mix(0.35, 0.9, pele);
	float bat = 0.85 + 0.15 * sin(TIME * 2.1 * pulso + p.y * 1.3);
	EMISSION = e * energia * (1.0 - pele * 0.92) * bat;
}
"""

## Obsidiana: vidro vulcânico negro, espelhado, ondas de fratura conchoidal e
## arestas incandescentes (convexidade alta).
const SH_OBSIDIANA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(0.016, 0.014, 0.022);
uniform vec3 cor_reflexo : source_color = vec3(0.32, 0.16, 0.42);
uniform vec3 cor_borda : source_color = vec3(1.0, 0.32, 0.05);
uniform float borda = 1.0;
uniform float escala = 1.0;
#RUIDO
#RELEVO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float conv = mix(0.5, COLOR.g, tem);
	float ao = mix(1.0, COLOR.r, tem);
	vec3 p = p_obj * escala;
	float n = fbm3(p * 2.5, 3);
	float conco = sin(n * 34.0 + p.y * 3.0) * 0.5 + 0.5;
	ALBEDO = cor * (0.85 + 0.3 * n);
	METALLIC = 0.0;
	SPECULAR = 0.9;
	ROUGHNESS = 0.05 + n * 0.07;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.05;
	AO = mix(0.3, 1.0, ao);
	NORMAL = relevo(NORMAL, VERTEX, conco * 0.4, 0.01);
	float aresta = smoothstep(0.7, 0.93, conv);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float bat = 0.7 + 0.3 * sin(TIME * 1.7 + p_obj.y * 2.0 + p_obj.x);
	EMISSION = cor_borda * aresta * borda * bat * 1.6 + cor_reflexo * fres * 0.25;
}
"""

## Basalto colunar: estrias de resfriamento, cinza no topo e o brilho
## alaranjado da lava refletido nas faces de baixo (altura no mundo).
const SH_BASALTO := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_a : source_color = vec3(0.07, 0.068, 0.075);
uniform vec3 cor_b : source_color = vec3(0.17, 0.165, 0.17);
uniform vec3 cor_cinza : source_color = vec3(0.36, 0.34, 0.33);
uniform vec3 cor_lava : source_color = vec3(1.0, 0.3, 0.05);
uniform float nivel_lava = -2.0;
uniform float brilho_baixo = 1.0;
uniform float cinza = 0.55;
uniform float escala = 1.0;
#RUIDO
#RELEVO
varying vec3 p_obj;
varying vec3 n_obj;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	vec3 p = p_obj * escala;
	float n = fbm3(p * 1.3, 4);
	float nf = ruido3(p * 21.0);
	float estria = sin(p.y * 26.0 + n * 5.0) * 0.5 + 0.5;
	vec3 c = mix(cor_a, cor_b, smoothstep(0.25, 0.8, n)) * (0.88 + estria * 0.16 + nf * 0.1);
	float lasca = smoothstep(0.62, 0.88, conv);
	c = mix(c, c * 1.6 + 0.02, lasca * 0.5);
	float topo = smoothstep(0.55, 0.95, normalize(n_obj).y + (n - 0.5) * 0.4);
	c = mix(c, cor_cinza * (0.85 + nf * 0.25), topo * cinza);
	ALBEDO = c;
	ROUGHNESS = clamp(0.8 + nf * 0.12 - lasca * 0.2, 0.0, 1.0);
	AO = mix(0.25, 1.0, ao);
	AO_LIGHT_AFFECT = 0.5;
	NORMAL = relevo(NORMAL, VERTEX, estria * 0.5 + nf * 0.4, 0.012);
	float h = max(wpos.y - nivel_lava, 0.0);
	float perto = exp(-h / 7.0) * (0.55 - 0.45 * wnorm.y);
	EMISSION = cor_lava * perto * brilho_baixo * 0.55;
}
"""

## Pele dos Ígneos: escamas de salamandra com borda seca (relevo por célula de
## Voronoi), dorso escuro, ventre alaranjado e manchas.
const SH_PELE_IGNEO := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_dorso : source_color = vec3(0.24, 0.065, 0.035);
uniform vec3 cor_ventre : source_color = vec3(0.72, 0.34, 0.12);
uniform vec3 cor_mancha : source_color = vec3(0.05, 0.018, 0.012);
uniform vec3 cor_brilho : source_color = vec3(1.0, 0.42, 0.08);
uniform float escala_escama = 30.0;
#RUIDO
#RELEVO
varying vec3 p_obj;
varying vec3 n_obj;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	vec3 v = voronoi3(p_obj * escala_escama * vec3(1.0, 0.72, 1.0));
	float borda = smoothstep(0.0, 0.16, v.y - v.x);
	vec3 nn = normalize(n_obj);
	float ventre = smoothstep(-0.15, -0.75, nn.z) * smoothstep(1.75, 0.9, p_obj.y);
	float manchas = smoothstep(0.52, 0.66, fbm3(p_obj * 5.0, 3));
	vec3 c = mix(cor_dorso, cor_ventre, ventre * 0.85);
	c = mix(c, cor_mancha, manchas * (1.0 - ventre) * 0.75);
	c *= mix(0.42, 1.0, borda) * (0.88 + 0.24 * v.z);
	ALBEDO = c;
	ROUGHNESS = mix(0.62, 0.38, borda);
	SPECULAR = 0.55;
	AO = mix(0.25, 1.0, ao);
	AO_LIGHT_AFFECT = 0.5;
	float h = borda * (0.7 + 0.3 * v.z) - (v.x * 0.35);
	NORMAL = relevo(NORMAL, VERTEX, h, 0.0035);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = cor_brilho * fres * 0.12 * ventre;
}
"""

## Membrana (asas da mariposa, patágio da salamandra): fina, translúcida,
## nervuras incandescentes e luz atravessando por trás.
const SH_MEMBRANA := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(0.18, 0.045, 0.02);
uniform vec3 cor_brilho : source_color = vec3(1.0, 0.33, 0.04);
uniform float energia = 1.4;
uniform float escala = 4.0;
#RUIDO
#RELEVO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	vec3 v = voronoi3(p_obj * escala);
	float nerv = 1.0 - smoothstep(0.0, 0.07, v.y - v.x);
	float n = fbm3(p_obj * 3.0 + vec3(0.0, TIME * 0.05, 0.0), 3);
	ALBEDO = cor * (0.7 + 0.6 * n);
	ROUGHNESS = 0.55;
	BACKLIGHT = cor_brilho * 0.5;
	NORMAL = relevo(NORMAL, VERTEX, nerv, 0.004);
	EMISSION = cor_brilho * energia * (0.12 + 0.88 * nerv) * (0.55 + 0.6 * n);
}
"""

## Tecido rústico (tangas e faixas dos Ígneos): trama, bordas chamuscadas.
const SH_TECIDO := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(0.24, 0.13, 0.07);
uniform vec3 cor_queimado : source_color = vec3(0.03, 0.02, 0.015);
#RUIDO
#RELEVO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float trama = sin(p_obj.x * 420.0) * sin(p_obj.y * 420.0 + p_obj.z * 300.0);
	float n = fbm3(p_obj * 9.0, 3);
	vec3 c = cor * (0.75 + n * 0.5) * (0.9 + trama * 0.1);
	c = mix(c, cor_queimado, smoothstep(0.6, 0.75, n) * 0.8);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	AO = mix(0.25, 1.0, ao);
	NORMAL = relevo(NORMAL, VERTEX, trama * 0.5 + n, 0.002);
}
"""

## Rio de lava: placas de crosta arrastadas pela correnteza, que racham e
## afundam; ondas lentas de calor percorrem o rio.
const SH_LAVA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_quente : source_color = vec3(1.0, 0.56, 0.1);
uniform vec3 cor_brasa : source_color = vec3(0.95, 0.13, 0.01);
uniform vec3 cor_crosta : source_color = vec3(0.045, 0.024, 0.02);
uniform float energia = 5.5;
uniform float vel = 2.4;
uniform float escala = 0.055;
uniform float ondas = 0.45;
#RUIDO
varying vec3 wpos;
vec3 vor2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash33(vec3(i + g, 3.1)).xy;
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < f1) {
				f2 = f1;
				f1 = d;
				id = hash13(vec3(i + g, 9.3));
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return vec3(sqrt(f1), sqrt(f2), id);
}
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float o = sin(w.x * 0.07 + TIME * 0.5) * 0.3 + sin(w.z * 0.045 - TIME * 0.8 + w.x * 0.02) * 0.45;
	VERTEX.y += o * ondas;
	wpos = w;
}
void fragment() {
	vec2 p = wpos.xz;
	p.y -= TIME * vel;
	float n = fbm3(vec3(p * 0.035, TIME * 0.03), 4);
	vec2 q = p * escala + vec2(n * 1.6, n * 0.9);
	vec3 v = vor2(q);
	float borda = v.y - v.x;
	float derrete = smoothstep(0.78, 0.98, v.z + sin(TIME * 0.25 + v.z * 30.0) * 0.08);
	float placa = smoothstep(0.04, 0.2, borda + (n - 0.5) * 0.15) * (1.0 - derrete);
	float onda_calor = 0.5 + 0.5 * sin(wpos.z * 0.035 + TIME * 1.1 + n * 4.0);
	float n2 = fbm3(vec3(p * 0.12, TIME * 0.1), 3);
	vec3 e = mix(cor_brasa, cor_quente, smoothstep(0.3, 0.75, n2) * (0.6 + 0.4 * onda_calor));
	ALBEDO = cor_crosta * (0.7 + n2 * 0.6) * placa;
	ROUGHNESS = mix(0.3, 0.92, placa);
	float sob = smoothstep(0.2, 0.05, borda) * 0.5;
	EMISSION = e * energia * ((1.0 - placa) + placa * (0.03 + sob * 0.15)) * (0.75 + 0.35 * onda_calor);
}
"""

## Céu de Ígnea: noite rubra, nuvens de cinza iluminadas por baixo pela lava,
## relâmpagos dentro das nuvens e clarões de batalha no horizonte.
const SH_CEU := """
shader_type sky;
uniform vec3 cor_zenite : source_color = vec3(0.03, 0.01, 0.009);
uniform vec3 cor_horizonte : source_color = vec3(0.5, 0.12, 0.03);
uniform vec3 cor_nuvem : source_color = vec3(0.07, 0.04, 0.035);
uniform vec3 cor_luz_baixo : source_color = vec3(1.0, 0.32, 0.07);
uniform vec3 cor_chao : source_color = vec3(0.12, 0.03, 0.01);
uniform float cobertura = 0.6;
uniform float deriva = 0.0;
uniform float relampago = 0.0;
uniform vec3 dir_relampago = vec3(0.4, 0.3, -1.0);
uniform float clarao = 0.0;
uniform vec3 dir_clarao = vec3(-0.6, 0.12, -1.0);
uniform vec3 cor_clarao : source_color = vec3(1.0, 0.6, 0.3);
#RUIDO
void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 c = mix(cor_horizonte, cor_zenite, smoothstep(-0.02, 0.5, h));
	c = mix(c, cor_chao, smoothstep(0.0, -0.25, h));
	vec2 uv = d.xz / (max(h, 0.0) + 0.12);
	float t = deriva;
	float n = fbm3(vec3(uv * 0.9 + vec2(t, t * 0.4), t * 0.5), 5);
	float n2 = fbm3(vec3(uv * 2.4 - vec2(t * 1.5, 0.0), 1.7), 3);
	float dens = smoothstep(1.0 - cobertura, 1.05 - cobertura * 0.5, n + n2 * 0.25) * smoothstep(-0.03, 0.08, h);
	float baixo = 1.0 - smoothstep(0.0, 0.4, h);
	vec3 nuv = mix(cor_nuvem, cor_luz_baixo * 0.55, baixo * (1.0 - n2) * 0.9);
	c = mix(c, nuv, dens);
	float r = exp(-length(d - normalize(dir_relampago)) * 5.0);
	c += vec3(0.75, 0.7, 1.0) * relampago * r * (0.25 + dens * 1.5);
	float k = exp(-length(d - normalize(dir_clarao)) * 9.0);
	c += cor_clarao * clarao * k * (0.4 + dens);
	COLOR = c;
}
"""

## Vulcão distante: sem neblina do motor (fica a quilômetros), com névoa
## própria; derrames de lava descendo pelas ravinas e cratera acesa.
const SH_VULCAO := """
shader_type spatial;
render_mode fog_disabled, specular_schlick_ggx;
uniform vec3 cor_rocha : source_color = vec3(0.07, 0.055, 0.05);
uniform vec3 cor_lava : source_color = vec3(1.0, 0.32, 0.04);
uniform vec3 cor_nevoa : source_color = vec3(0.3, 0.08, 0.03);
uniform float nevoa = 0.55;
uniform float lava = 1.0;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float alt = p_obj.y / 0.5;
	float n = fbm3(p_obj * 9.0, 4);
	float ang = atan(p_obj.z, p_obj.x);
	float derrame = smoothstep(0.62, 0.95, sin(ang * 7.0 + n * 6.0) * 0.5 + 0.5) * smoothstep(0.2, 0.75, alt);
	derrame *= smoothstep(0.9, 0.35, ao + n * 0.2);
	float cratera = smoothstep(0.86, 1.0, alt);
	vec3 c = cor_rocha * (0.7 + n * 0.6);
	ALBEDO = mix(c, cor_nevoa, nevoa);
	ROUGHNESS = 0.9;
	float pul = 0.8 + 0.2 * sin(TIME * 0.7 + ang * 3.0);
	EMISSION = cor_lava * (derrame * 2.5 + cratera * 6.0) * lava * pul * (1.0 - nevoa * 0.5) + cor_nevoa * nevoa * 0.35;
}
"""

## Ondulação de calor na tela (sobe da lava): copia a tela com deslocamento.
const SH_CALOR := """
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D tela : hint_screen_texture, filter_linear;
uniform float forca = 0.0035;
void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}
void fragment() {
	vec2 uv = SCREEN_UV;
	float k = smoothstep(0.35, 1.0, uv.y);
	vec2 off = vec2(sin(uv.y * 70.0 + TIME * 3.1 + sin(uv.x * 23.0 + TIME)), cos(uv.x * 47.0 - TIME * 2.3 + uv.y * 30.0)) * forca * k;
	ALBEDO = texture(tela, uv + off).rgb;
}
"""

## Feixe de energia (lasers da batalha no céu, jatos): brilho aditivo suave.
const SH_FEIXE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(0.4, 0.8, 1.0);
uniform float energia = 4.0;
uniform float alfa = 1.0;
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float nucleo = exp(-x * x * 18.0);
	float halo = exp(-x * x * 3.0) * 0.35;
	float pontas = smoothstep(0.0, 0.08, UV.y) * smoothstep(1.0, 0.92, UV.y);
	ALBEDO = cor * energia * (nucleo + halo) * pontas * alfa;
}
"""

## Clarão / bola de fogo distante (billboard).
const SH_CLARAO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(1.0, 0.55, 0.2);
uniform float energia = 3.0;
uniform float alfa = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float k = exp(-r * r * 4.0) + exp(-r * 9.0) * 0.6;
	ALBEDO = cor * energia * k * alfa * smoothstep(1.0, 0.7, r);
}
"""

## Nuvem de fuligem (Corredor das Cinzas): fumaça densa com bordas em brasa
## e relâmpagos acendendo o interior (billboard).
const SH_FULIGEM := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 cor : source_color = vec3(0.07, 0.05, 0.045);
uniform vec3 cor_borda : source_color = vec3(1.0, 0.35, 0.08);
uniform float borda = 0.6;
uniform float alfa = 0.85;
uniform float relampago = 0.0;
uniform float semente = 0.0;
#RUIDO
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.25) {
		discard;  // cantos do quad: nunca há nuvem ali
	}
	float n = fbm3(vec3(UV * 2.6, semente + TIME * 0.015), 4);
	float n2 = fbm3(vec3(UV * 7.0 + n * 1.5, semente * 1.7 + TIME * 0.02), 3);
	float d = smoothstep(1.0, 0.2, r + (n - 0.5) * 0.9);
	float a = d * smoothstep(0.28, 0.62, n + n2 * 0.3) * alfa;
	vec3 c = cor * (0.55 + n2 * 0.9);
	c += cor_borda * borda * (1.0 - d) * smoothstep(0.45, 0.75, n2) * 0.8;
	c += vec3(0.7, 0.72, 1.0) * relampago * (0.4 + n2 * 1.2) * d * 2.5;
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

static func shader(nome: String) -> Shader:
	if _sh.has(nome):
		return _sh[nome]
	var codigo := ""
	match nome:
		"crosta":
			codigo = SH_CROSTA
		"magma":
			codigo = SH_MAGMA
		"obsidiana":
			codigo = SH_OBSIDIANA
		"basalto":
			codigo = SH_BASALTO
		"pele_igneo":
			codigo = SH_PELE_IGNEO
		"membrana":
			codigo = SH_MEMBRANA
		"tecido":
			codigo = SH_TECIDO
		"lava":
			codigo = SH_LAVA
		"ceu":
			codigo = SH_CEU
		"vulcao":
			codigo = SH_VULCAO
		"calor":
			codigo = SH_CALOR
		"feixe":
			codigo = SH_FEIXE
		"clarao":
			codigo = SH_CLARAO
		"fuligem":
			codigo = SH_FULIGEM
	var s := Shader.new()
	s.code = codigo.replace("#RUIDO", Shaders.RUIDO).replace("#RELEVO", _RELEVO)
	_sh[nome] = s
	return s


## Material novo (não compartilhado) com um dos shaders deste módulo.
static func material(nome: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(nome)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


## Material em cache (compartilhado entre todas as cópias).
static func mat_cache(chave: String, nome: String, params: Dictionary = {}) -> ShaderMaterial:
	if _mats.has(chave):
		return _mats[chave]
	var m := material(nome, params)
	_mats[chave] = m
	return m


## Metal da Legião/Armada (casco com frisos e emissão nas linhas de painel).
static func mat_metal(chave: String, cor: Color, emissao: float, cor_emissao: Color = Color(1.0, 0.3, 0.05)) -> ShaderMaterial:
	if _mats.has("metal_" + chave):
		return _mats["metal_" + chave]
	var m := Shaders.material("casco", {
		"cor": cor, "cor_ventre": cor.darkened(0.3), "cor_metal": Color(0.5, 0.47, 0.44),
		"metal": 0.65, "rugos": 0.5, "desgaste": 1.1, "sujeira": 0.9, "paineis": 0.75,
		"escala_painel": 1.6, "cor_emissao": cor_emissao, "emissao": emissao, "pulso": 1.3,
	})
	_mats["metal_" + chave] = m
	return m


## Materiais de cada campo das esculturas (em cache).
static func mats_padrao() -> Dictionary:
	if _mats.has("_padrao"):
		return _mats["_padrao"]
	var d := {
		"crosta": mat_cache("crosta", "crosta", {}),
		"magma": mat_cache("magma", "magma", {}),
		"obsidiana": mat_cache("obsidiana", "obsidiana", {}),
		"basalto": mat_cache("basalto", "basalto", {}),
		"chifre": mat_cache("chifre", "basalto", {"cinza": 0.2, "brilho_baixo": 0.0}),
		"olho": Modelos.brilho(Color(1.0, 0.72, 0.18), 5.0),
		"brasa": mat_cache("brasa", "magma", {"energia": 5.0, "casca": 0.1}),
		"membrana": mat_cache("membrana", "membrana", {}),
		"veia": mat_cache("veia", "magma", {"energia": 6.0, "casca": 0.0, "fluxo": 0.6}),
		"pelo": mat_cache("pelo", "crosta", {"cor_a": Color(0.05, 0.035, 0.03), "cor_b": Color(0.16, 0.09, 0.06), "calor": 0.7, "cinza": 0.2, "escala": 3.0, "aspereza": 1.5}),
		"metal": mat_metal("legiao", Color(0.17, 0.155, 0.15), 1.4),
		"escuro": mat_metal("escuro", Color(0.075, 0.07, 0.07), 0.6),
		"luz": Modelos.brilho(Color(1.0, 0.22, 0.06), 6.0),
		"rocha": mat_cache("rocha", "crosta", {"calor": 0.0, "cinza": 0.5}),
		"pele": mat_cache("pele_igneo", "pele_igneo", {}),
		"garra": Modelos.mat(Color(0.06, 0.045, 0.035), 0.1, 0.32),
		"tecido": mat_cache("tecido", "tecido", {}),
		"casco": mat_metal("armada", Color(0.2, 0.2, 0.215), 1.8, Color(1.0, 0.22, 0.04)),
		"fornalha": mat_cache("fornalha", "magma", {"energia": 7.0, "casca": 0.15, "fluxo": 0.5}),
		"coroa": mat_cache("coroa", "magma", {"energia": 6.0, "casca": 0.55, "cor_quente": Color(1.0, 0.78, 0.3)}),
		"nucleo": mat_cache("nucleo", "magma", {"energia": 9.0, "casca": 0.2, "pulso": 2.0}),
		"fraco": mat_cache("fraco", "magma", {"energia": 8.0, "casca": 0.0, "cor_quente": Color(1.0, 0.85, 0.4), "escala": 3.0}),
	}
	_mats["_padrao"] = d
	return d


static func _tem(hi: Dictionary, prefixo: String) -> bool:
	for nome in hi:
		if String(nome).begins_with(prefixo):
			return true
	return false


## Encaixa as malhas "<peca>__*" no nó (materiais por campo).
static func por(pai: Node3D, hi: Dictionary, peca: String, mats: Dictionary = {}, sombra: bool = true) -> Array[MeshInstance3D]:
	var base := mats_padrao()
	var lista: Array[MeshInstance3D] = []
	var prefixo := peca + "__"
	for nome in hi:
		var s := String(nome)
		if not s.begins_with(prefixo):
			continue
		var campo := s.substr(prefixo.length()).get_slice("__", 0)
		var m: Material = mats.get(campo, base.get(campo, base["crosta"]))
		var mi := Modelos.parte(pai, hi[nome], m)
		mi.name = s
		if not sombra:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lista.append(mi)
	return lista


## Junta várias malhas num só MeshInstance3D-pai (o escudo do chefe precisa
## ser um único MeshInstance3D que encolhe e some).
static func _agrupar(lista: Array[MeshInstance3D], pos: Vector3) -> MeshInstance3D:
	if lista.is_empty():
		return null
	var primeiro := lista[0]
	primeiro.position = pos
	for i in range(1, lista.size()):
		var mi := lista[i]
		mi.get_parent().remove_child(mi)
		primeiro.add_child(mi)
		mi.position = Vector3.ZERO
	return primeiro


## Malha avulsa do .glb (para MultiMesh no cenário).
static func malha(nome: String) -> Mesh:
	var hi := Modelos.malhas_glb(GLB)
	return hi.get(nome, null)


static func malhas() -> Dictionary:
	return Modelos.malhas_glb(GLB)


## Rastro de fogo e fumaça (partículas no mundo) para meteoros e naves abatidas.
static func rastro_fogo(pai: Node3D, tamanho: float, qtd: int, fumaca: bool = true) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = tamanho * 0.5
	pm.gravity = Vector3(0, 2.0, 0)
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 2.0
	pm.scale_min = tamanho * 0.8
	pm.scale_max = tamanho * 1.8
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	g.set_color(1, Color(0.05, 0.04, 0.04, 0.0))
	g.add_point(0.18, Color(1.0, 0.35, 0.05, 0.9))
	if fumaca:
		g.add_point(0.45, Color(0.16, 0.12, 0.1, 0.55))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var curva := CurveTexture.new()
	var cv := Curve.new()
	cv.add_point(Vector2(0, 0.4))
	cv.add_point(Vector2(1, 1.6))
	curva.curve = cv
	pm.scale_curve = curva
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = Efeitos.textura_suave()
	m.albedo_color = Color(1.6, 1.4, 1.3, 1.0)
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(int(qtd * Game.densidade()), 6)
	p.lifetime = 1.2
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3.ONE * -60.0, Vector3.ONE * 120.0)
	pai.add_child(p)
	return p


# =============================================================================
#  INIMIGOS
# =============================================================================
static func criar(tipo: String) -> Node3D:
	if not TIPOS.has(tipo):
		return null
	var hi := Modelos.malhas_glb(GLB)
	if hi.is_empty() or not _tem(hi, tipo + "_"):
		return null
	match tipo:
		"mariposa_brasa":
			return _mariposa(hi)
		"salamandra":
			return _salamandra(hi)
		"golem_magma":
			return _golem(hi)
		"geiser":
			return _geiser(hi)
		"bolha_lava":
			return _bolha(hi)
		"meteoro":
			return _meteoro(hi)
	return null


static func _mariposa(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	var corpo := Modelos.pivo(r)
	corpo.scale = Vector3.ONE * 0.95
	por(corpo, hi, "mariposa_brasa_corpo", {}, false)
	var asa_d := Modelos.pivo(corpo, Vector3(0.25, 0.1, -0.45))
	por(asa_d, hi, "mariposa_brasa_asa_d", {}, false)
	var asa_e := Modelos.pivo(corpo, Vector3(-0.25, 0.1, -0.45))
	por(asa_e, hi, "mariposa_brasa_asa_e", {}, false)
	r.set_meta("anim_asas", [[asa_d, 1.0], [asa_e, -1.0]])
	r.set_meta("velocidade_asas", 9.0)
	return r


static func _salamandra(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	var corpo := Modelos.pivo(r)
	corpo.scale = Vector3.ONE * 0.9
	var mats := {"crosta": mat_cache("crosta_sal", "crosta", {"cor_a": Color(0.07, 0.03, 0.025), "cor_b": Color(0.2, 0.08, 0.05), "calor": 1.4, "cinza": 0.1, "escala": 2.0})}
	por(corpo, hi, "salamandra_corpo", mats, false)
	var cauda := Modelos.pivo(corpo, Vector3(0, 0, 0.85))
	por(cauda, hi, "salamandra_cauda", mats, false)
	r.set_meta("anim_cauda", cauda)
	return r


static func _golem(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	var corpo := Modelos.pivo(r)
	corpo.scale = Vector3.ONE * 1.25
	var mats := {"crosta": mat_cache("crosta_golem", "crosta", {"calor": 1.6, "pulso": 1.0})}
	por(corpo, hi, "golem_magma_corpo", mats)
	var pernas := []
	for lado in [1.0, -1.0]:
		var suf := "_d" if lado > 0.0 else "_e"
		var coxa := Modelos.pivo(corpo, Vector3(0.78 * lado, 2.85, 0))
		por(coxa, hi, "golem_magma_coxa" + suf, mats)
		# o joelho dobra para trás (a Inimigo gira rotation.x no sentido da
		# frente; o pivô virado 180° inverte a dobra sem mexer na malha)
		var joelho := Modelos.pivo(coxa, Vector3(0.04 * lado, -1.38, -0.18))
		joelho.rotation.y = PI
		var canela := Modelos.pivo(joelho)
		canela.rotation.y = PI
		por(canela, hi, "golem_magma_joelho" + suf, mats)
		pernas.append([coxa, joelho, lado])
	var torso := Modelos.pivo(corpo, Vector3(0, 3.25, 0))
	por(torso, hi, "golem_magma_torso", mats)
	r.set_meta("anim_pernas", pernas)
	r.set_meta("virar", false)
	r.set_meta("cabeca", torso)
	r.set_meta("centro", Vector3(0, 3.6, 0))
	return r


static func _geiser(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	var corpo := Modelos.pivo(r)
	corpo.scale = Vector3.ONE * 1.3
	por(corpo, hi, "geiser_base")
	var cab := Modelos.pivo(corpo, Vector3(0, 2.7, 0))
	por(cab, hi, "geiser_cabeca")
	# vapor quente subindo da chaminé
	var vapor := Efeitos.ambiente_particulas(Color(0.35, 0.28, 0.25, 0.35), maxi(int(14 * Game.densidade()), 4), Vector3(0.6, 0.4, 0.6), 2.2, Vector3(0, 2.5, 0), false)
	vapor.position = Vector3(0, 3.6, 0)
	vapor.lifetime = 2.5
	vapor.preprocess = 2.5
	vapor.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 22, 12))
	corpo.add_child(vapor)
	r.set_meta("virar", false)
	r.set_meta("cabeca", cab)
	r.set_meta("centro", Vector3(0, 3.0, 0))
	return r


static func _bolha(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	var corpo := Modelos.pivo(r)
	corpo.scale = Vector3.ONE * 1.15
	por(corpo, hi, "bolha_lava_corpo", {}, false)
	r.set_meta("anim_pulso", corpo)
	r.set_meta("virar", false)
	return r


static func _meteoro(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	var corpo := Modelos.pivo(r)
	corpo.scale = Vector3.ONE * 1.05
	por(corpo, hi, "meteoro_corpo", {"crosta": mat_cache("crosta_met", "crosta", {"calor": 2.2, "cinza": 0.0})}, false)
	var fogo := rastro_fogo(corpo, 1.6, 26)
	fogo.position = Vector3(0, 0, 0.6)
	return r


# =============================================================================
#  PRISÃO — jaula de obsidiana da Legião pendurada sobre o rio de lava, com
#  Ígneos (povo-salamandra, adultos) acorrentados lá dentro.
# =============================================================================
static func prisao(tema: String) -> Node3D:
	if tema != "vulcao":
		return null
	var hi := Modelos.malhas_glb(GLB)
	if not hi.has("prisao_jaula__obsidiana"):
		return null
	var r := Node3D.new()
	por(r, hi, "prisao_jaula", {}, false)
	# Ígneos: um de pé agarrado às grades, uma ajoelhada e algemada
	var piso := -2.17
	var a := Modelos.pivo(r, Vector3(0.35, piso, 1.35))
	a.rotation.y = PI + 0.15
	por(a, hi, "prisao_igneo0", {}, false)
	var b := Modelos.pivo(r, Vector3(-0.85, piso, -0.1))
	b.rotation.y = PI - 0.75
	por(b, hi, "prisao_igneo1", {}, false)
	# correntes: da argola do topo para o alto (guindaste fora de cena) e
	# das coleiras até o aro do piso
	var elo := hi.get("prisao_elo__metal", null) as Mesh
	if elo != null:
		var tr: Array = []
		var passo := 0.24
		var n := int(46.0 / passo)
		for i in n:
			var bs := Basis(Vector3.UP, (PI * 0.5) * float(i % 2))
			tr.append(Transform3D(bs, Vector3(0, 3.42 + i * passo, 0)))
		for ig in [[a, Vector3(0.0, 1.47, -0.06)], [b, Vector3(-0.04, 1.08, -0.1)]]:
			var no := ig[0] as Node3D
			var ini: Vector3 = no.transform * (ig[1] as Vector3)
			var fim := Vector3(ini.x * 1.6, piso + 0.05, ini.z * 1.6).limit_length(2.0)
			fim.y = piso + 0.05
			var m := int(ini.distance_to(fim) / passo)
			for i in m:
				var t := float(i) / float(maxi(m, 1))
				var p := ini.lerp(fim, t) + Vector3(0, -sin(t * PI) * 0.25, 0)
				var dir := (fim - ini).normalized()
				var bs := Modelos.basis_y(dir).rotated(dir, (PI * 0.5) * float(i % 2))
				tr.append(Transform3D(bs, p))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = elo
		mm.instance_count = tr.size()
		for i in tr.size():
			mm.set_instance_transform(i, tr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mats_padrao()["metal"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_child(mmi)
	# brasa dentro da jaula (luz quente nos prisioneiros)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.45, 0.15)
	luz.light_energy = 1.6
	luz.omni_range = 7.5
	luz.shadow_enabled = false
	luz.position = Vector3(0, -0.6, 0)
	r.add_child(luz)
	# farol de socorro dos Ígneos (pisca no topo)
	var farol := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	farol.mesh = q
	farol.material_override = material("clarao", {"cor": Color(1.0, 0.55, 0.15), "energia": 3.0})
	farol.position = Vector3(0, 3.0, 0)
	farol.scale = Vector3.ONE * 2.2
	farol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(farol)
	var tw := farol.create_tween().set_loops()
	tw.tween_property(farol, "scale", Vector3.ONE * 3.2, 0.5)
	tw.tween_property(farol, "scale", Vector3.ONE * 1.4, 0.5)
	r.rotation.y = 0.0
	return r


# =============================================================================
#  CHEFES
# =============================================================================
static func chefe(tipo: String) -> Node3D:
	var hi := Modelos.malhas_glb(GLB)
	match tipo:
		"ignar":
			if hi.has("ignar_torso__crosta"):
				return _ignar(hi)
		"encouracado":
			if hi.has("encouracado_casco__casco"):
				return _encouracado(hi)
	return null


## Materiais próprios do chefe (não em cache: o brilho muda na fase 2).
static func _mats_ignar() -> Dictionary:
	return {
		"crosta": material("crosta", {"calor": 1.8, "pulso": 1.0, "cinza": 0.25, "escala": 0.8}),
		"magma": material("magma", {"energia": 5.0, "casca": 0.3}),
		"obsidiana": material("obsidiana", {"borda": 1.2, "escala": 0.6}),
		"chifre": material("basalto", {"cinza": 0.15, "brilho_baixo": 0.0, "escala": 0.7}),
		"coroa": material("magma", {"energia": 6.5, "casca": 0.55, "cor_quente": Color(1.0, 0.8, 0.32), "escala": 2.0}),
		"olho": Modelos.brilho(Color(1.0, 0.85, 0.35), 9.0),
		"nucleo": material("magma", {"energia": 10.0, "casca": 0.12, "pulso": 2.4, "escala": 2.0}),
		"fraco": material("magma", {"energia": 9.0, "casca": 0.0, "cor_quente": Color(1.0, 0.9, 0.45), "escala": 3.0}),
	}


static func _ignar(hi: Dictionary) -> Node3D:
	var r := AnimIgnar.new()
	var mats := _mats_ignar()
	r.mats = mats
	var torso := Modelos.pivo(r)
	por(torso, hi, "ignar_torso", mats)
	r.torso = torso
	var nuc := Modelos.pivo(torso, IG_NUC)
	por(nuc, hi, "ignar_nucleo", mats, false)
	r.nucleo = nuc
	var grade := _agrupar(por(torso, hi, "ignar_grade", mats), IG_NUC)
	var cab := Modelos.pivo(torso, IG_CAB)
	por(cab, hi, "ignar_cabeca", mats)
	r.cabeca = cab
	var fracos := []
	for lado in [1.0, -1.0]:
		var suf := "_d" if lado > 0.0 else "_e"
		var omb := Modelos.pivo(torso, Vector3(IG_OMB.x * lado, IG_OMB.y, IG_OMB.z))
		por(omb, hi, "ignar_braco" + suf, mats)
		var gema := Modelos.pivo(omb, Vector3(IG_GEMA.x * lado, IG_GEMA.y, IG_GEMA.z))
		por(gema, hi, "ignar_gema", mats, false)
		var cot := Modelos.pivo(omb, Vector3(IG_COT.x * lado, IG_COT.y, IG_COT.z))
		por(cot, hi, "ignar_antebraco" + suf, mats)
		var mao := Modelos.pivo(cot, Vector3(IG_PUL.x * lado, IG_PUL.y, IG_PUL.z))
		por(mao, hi, "ignar_mao" + suf, mats)
		r.ombros.append(omb)
		r.cotovelos.append(cot)
		r.maos.append(mao)
		r.gemas.append(gema)
		fracos.append({"no": mao, "raio": 1.15, "hp": 38.0})
		fracos.append({"no": gema, "raio": 0.9, "hp": 32.0})
	# luz do coração (única luz dinâmica do chefe)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.45, 0.12)
	luz.light_energy = 3.0
	luz.omni_range = 9.0
	luz.shadow_enabled = false
	luz.position = IG_NUC + Vector3(0, 0, -1.4)
	torso.add_child(luz)
	r.luz = luz
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": nuc, "raio": 0.9, "hp": 110.0})
	if grade:
		r.set_meta("escudo", grade)
	return r


static func _encouracado(hi: Dictionary) -> Node3D:
	var r := AnimEncouracado.new()
	var mats := {
		"casco": Shaders.material("casco", {
			"cor": Color(0.19, 0.19, 0.205), "cor_ventre": Color(0.11, 0.1, 0.1), "cor_metal": Color(0.55, 0.5, 0.46),
			"metal": 0.7, "rugos": 0.45, "desgaste": 1.2, "sujeira": 1.0, "paineis": 0.85, "escala_painel": 1.3,
			"cor_emissao": Color(1.0, 0.24, 0.04), "emissao": 2.2, "pulso": 1.6}),
		"fornalha": material("magma", {"energia": 7.5, "casca": 0.15, "fluxo": 0.5}),
	}
	r.mats = mats
	var casco := Modelos.pivo(r)
	por(casco, hi, "encouracado_casco", mats)
	var fracos := []
	for t in [Vector3(2.95, 1.25, -3.4), Vector3(-2.95, 1.25, -3.4), Vector3(3.15, 1.55, 1.6), Vector3(-3.15, 1.55, 1.6)]:
		var piv := Modelos.pivo(casco, t)
		por(piv, hi, "encouracado_torre", mats)
		r.torres.append(piv)
		fracos.append({"no": piv, "raio": 1.0, "hp": 34.0})
	var forja := Modelos.pivo(casco, Vector3(0, -0.1, -8.0))
	por(forja, hi, "encouracado_forja", mats, false)
	r.forja = forja
	var portas := _agrupar(por(casco, hi, "encouracado_portas", mats), Vector3(0, -0.1, -8.65))
	if portas:
		r.set_meta("escudo", portas)
	# fumaça e brasas das chaminés
	for c in [Vector3(0, 4.55, 6.0), Vector3(-0.95, 4.05, 6.8), Vector3(0.95, 4.05, 6.8)]:
		var f := Efeitos.ambiente_particulas(Color(0.12, 0.1, 0.09, 0.6), maxi(int(26 * Game.densidade()), 8), Vector3(0.3, 0.2, 0.3), 3.2, Vector3(0, 2.0, 2.5), false)
		f.position = c
		f.local_coords = true
		f.lifetime = 3.5
		f.preprocess = 3.5
		f.visibility_aabb = AABB(Vector3(-10, -4, -6), Vector3(20, 30, 40))
		casco.add_child(f)
		var b := Efeitos.ambiente_particulas(Color(1.0, 0.45, 0.1, 1.0), maxi(int(14 * Game.densidade()), 4), Vector3(0.3, 0.2, 0.3), 0.25, Vector3(0, 4.0, 1.0))
		b.position = c
		b.local_coords = true
		b.lifetime = 2.0
		b.preprocess = 2.0
		b.visibility_aabb = AABB(Vector3(-8, -4, -6), Vector3(16, 26, 30))
		casco.add_child(b)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.4, 0.1)
	luz.light_energy = 3.0
	luz.omni_range = 8.0
	luz.shadow_enabled = false
	luz.position = Vector3(0, -0.1, -9.6)
	casco.add_child(luz)
	r.luz = luz
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": forja, "raio": 1.0, "hp": 105.0})
	return r


# -----------------------------------------------------------------------------
#  Ignar: animação e ataques próprios
# -----------------------------------------------------------------------------
class AnimIgnar extends Node3D:
	var mats: Dictionary = {}
	var torso: Node3D
	var cabeca: Node3D
	var nucleo: Node3D
	var luz: OmniLight3D
	var ombros: Array[Node3D] = []
	var cotovelos: Array[Node3D] = []
	var maos: Array[Node3D] = []
	var gemas: Array[Node3D] = []
	var _t := 0.0
	var _gesto := ""
	var _gesto_t := 0.0
	var _lado := 0
	var _golpeou := false
	var _jatos: Array = []
	var _respingo: GPUParticles3D
	var _vapor: GPUParticles3D
	var _c: Chefe

	func _nivel(c: Chefe) -> float:
		var v: Variant = c.fase.get("nivel_lava")
		return float(v) if v != null else c.fase.altura_trilho - 20.0

	func animar(c: Chefe, delta: float) -> void:
		_c = c
		_t += delta
		if _respingo == null:
			_criar_respingo(c)
		var nivel := _nivel(c)
		_respingo.global_position = Vector3(c.global_position.x, nivel + 0.3, c.global_position.z)
		_vapor.global_position = _respingo.global_position + Vector3(0, 1.0, 0)
		var f := 1.45 if c.furioso else 1.0
		var tt := _t * f
		# respiração do coração e brilho
		nucleo.scale = Vector3.ONE * (1.0 + sin(tt * 2.6) * 0.06)
		luz.light_energy = (3.0 + sin(tt * 2.6) * 0.8) * (1.5 if c.furioso else 1.0)
		torso.rotation = Vector3(-0.05 + sin(tt * 0.6) * 0.03, sin(tt * 0.35) * 0.08, 0.0)
		# cabeça segue o jogador
		if c.fase.jogador.vivo:
			var v := to_local(c.fase.jogador.global_position) - cabeca.position - torso.position
			var yaw := clampf(atan2(-v.x, -v.z), -0.6, 0.6)
			var pitch := clampf(atan2(v.y, Vector2(v.x, v.z).length()), -0.35, 0.45)
			cabeca.rotation = cabeca.rotation.lerp(Vector3(pitch, yaw, sin(tt * 0.7) * 0.05), 1.0 - exp(-3.0 * delta))
		# braços: pose de guarda (mãos à frente, na altura do voo) + gestos
		_gesto_t += delta
		var alvo_o: Array[Vector3] = []
		var alvo_c: Array[float] = []
		for i in 2:
			var lado := 1.0 if i == 0 else -1.0
			alvo_o.append(Vector3(0.62 + sin(tt * 0.9 + i * 1.3) * 0.1, 0.26 * lado, -0.08 * lado))
			alvo_c.append(0.55 + sin(tt * 1.1 + i) * 0.08)
		var vel := 5.0
		match _gesto:
			"erguer":
				for i in 2:
					var lado := 1.0 if i == 0 else -1.0
					alvo_o[i] = Vector3(2.55, 0.1 * lado, -0.45 * lado)
					alvo_c[i] = 0.25
				if _gesto_t > 2.4:
					_gesto = ""
			"soco":
				var i := _lado
				var lado := 1.0 if i == 0 else -1.0
				if _gesto_t < 0.8:
					alvo_o[i] = Vector3(2.7, 0.15 * lado, -0.2 * lado)
					alvo_c[i] = 1.25
					vel = 6.0
				elif _gesto_t < 1.25:
					alvo_o[i] = Vector3(0.2, 0.3 * lado, -0.05 * lado)
					alvo_c[i] = 0.05
					vel = 16.0
					if not _golpeou and _gesto_t > 0.98:
						_golpeou = true
						_impacto_punho(c, i)
				elif _gesto_t > 2.0:
					_gesto = ""
			"jatos":
				for i in 2:
					var lado := 1.0 if i == 0 else -1.0
					alvo_o[i] = Vector3(0.95, 0.42 * lado, 0.1 * lado)
					alvo_c[i] = 0.05
				torso.rotation.x = -0.16
				if _gesto_t > 1.8:
					_gesto = ""
			"onda":
				var k := clampf(_gesto_t / 1.2, 0.0, 1.0)
				for i in 2:
					var lado := 1.0 if i == 0 else -1.0
					alvo_o[i] = Vector3(0.75, lerpf(-0.9, 0.5, k) * lado, -0.3 * lado)
					alvo_c[i] = 0.2
				if _gesto_t > 1.6:
					_gesto = ""
		var kk := 1.0 - exp(-vel * delta)
		for i in 2:
			ombros[i].rotation = ombros[i].rotation.lerp(alvo_o[i], kk)
			cotovelos[i].rotation.x = lerpf(cotovelos[i].rotation.x, alvo_c[i], kk)
			maos[i].rotation.x = lerpf(maos[i].rotation.x, -0.35 + sin(tt * 1.7 + i) * 0.1, kk)
		# coroa incandescente: arde mais nos gestos e na fase 2
		var arde := 1.0 + (1.2 if _gesto == "erguer" else 0.0) + (0.6 if c.furioso else 0.0)
		(mats["coroa"] as ShaderMaterial).set_shader_parameter("energia", 6.5 * arde)
		(mats["crosta"] as ShaderMaterial).set_shader_parameter("calor", 2.6 if c.furioso else 1.8)
		_processar_jatos(c, delta)

	func ataque(c: Chefe, nome: String) -> void:
		_c = c
		match nome:
			"meteoros":
				_gesto = "erguer"
				_gesto_t = 0.0
				c.fase.hud.aviso_curto("CHUVA DE METEOROS!", UI.COR_PERIGO)
				Game.sfx.tocar("braam", -3.0, 0.0)
				var n := 7 if c.furioso else 5
				for i in n:
					get_tree().create_timer(0.7 + i * 0.32, false).timeout.connect(_meteoro.bind(c, i))
			"punho":
				_lado = randi() % 2
				# prefere o braço cuja mão ainda está inteira
				if _mao_destruida(c, _lado) and not _mao_destruida(c, 1 - _lado):
					_lado = 1 - _lado
				_gesto = "soco"
				_gesto_t = 0.0
				_golpeou = false
				Game.sfx.tocar("giro", -2.0, 0.0)
			"jatos":
				_gesto = "jatos"
				_gesto_t = 0.0
				c.fase.hud.aviso_curto("JATOS DE MAGMA!", UI.COR_PERIGO)
				var n := 5 if c.furioso else 4
				var jx := clampf(c.fase.jogador.position.x, -12.0, 12.0)
				for i in n:
					var x := jx if i == 0 else clampf(jx + randf_range(-12.0, 12.0), -13.0, 13.0)
					# o jato fica ativo bem quando a nave passa por ele
					var aviso := 1.0 + i * 0.3
					var z := c.fase.trilho.position.z - c.fase.velocidade_atual * (aviso + 0.6)
					_jatos.append({"pos": Vector3(x, _nivel(c), z), "aviso": aviso, "dur": 1.3, "cd": 0.0, "fx": null})
				Game.sfx.tocar("sopro", -2.0, 0.0)
			"onda_lava":
				_gesto = "onda"
				_gesto_t = 0.0
				c.fase.hud.aviso_curto("ONDA DE LAVA! ACHE A FRESTA!", UI.COR_PERIGO)
				Game.sfx.tocar("giro", -2.0, 0.0)
				for i in (2 if c.furioso else 1):
					get_tree().create_timer(0.8 + i * 1.3, false).timeout.connect(_onda_lava.bind(c))

	func _mao_destruida(c: Chefe, i: int) -> bool:
		for p in c.partes:
			if p.get_parent() == maos[i]:
				return p.destruida
		return false

	# --- ataques ---------------------------------------------------------------
	func _meteoro(c: Chefe, i: int) -> void:
		if not is_inside_tree() or c.morto:
			return
		var f := c.fase
		var inicio := cabeca.global_position + Vector3(randf_range(-6, 6), 14.0, 0)
		var t_voo := 1.9
		var jog := f.jogador.global_position
		var alvo := Vector3(clampf(jog.x + randf_range(-9.0, 9.0), -f.limite_x, f.limite_x),
			jog.y + randf_range(-4.0, 4.0), jog.z - f.velocidade_atual * t_voo - randf_range(0.0, 12.0))
		if i == 0:
			alvo.x = jog.x
		var vis := Node3D.new()
		var m := ModelosIgnea.criar("meteoro")
		if m:
			vis.add_child(m)
		var s := randf_range(0.8, 1.3)
		vis.scale = Vector3.ONE * s
		var o := f.criar_obstaculo(inicio, vis, [Obstaculo.esfera(2.3 * s)], null, 6.0, 26.0)
		o.rotacao = Vector3(randf_range(-2, 2), randf_range(-2, 2), 0)
		o.pontos = 60
		var topo := (inicio + alvo) * 0.5 + Vector3(0, 32.0, 0)
		var fim := alvo + (alvo - topo).normalized() * 40.0
		fim.y = _nivel(c)
		var tw := o.create_tween()
		tw.tween_method(func(k: float) -> void:
			var a := inicio.lerp(topo, k)
			var b := topo.lerp(alvo, k)
			o.global_position = a.lerp(b, k), 0.0, 1.0, t_voo)
		tw.tween_property(o, "global_position", fim, 0.7)
		tw.tween_callback(func() -> void:
			if is_instance_valid(o) and o.is_inside_tree():
				Efeitos.explosao(f, o.global_position, 4.0, "vulcao")
				Efeitos.onda_choque(f, o.global_position, 9.0, Color(1.0, 0.45, 0.1))
				o.queue_free())
		Game.sfx.tocar("sopro", -8.0, 0.2)

	func _impacto_punho(c: Chefe, i: int) -> void:
		var f := c.fase
		var p := maos[i].global_position
		p.y = _nivel(c)
		Efeitos.explosao(f, p, 6.0, "vulcao")
		Efeitos.onda_choque(f, p, 26.0, Color(1.0, 0.4, 0.08))
		f.tremer(1.3)
		Game.sfx.tocar("explosao_grande", 0.0, 0.0)
		# onda de choque de lava rente ao rio, depois uma alta: suba e desça
		var z := p.z + 6.0
		for fileira in 2:
			for k in 15:
				var x := -17.0 + k * 2.45 + randf_range(-0.3, 0.3)
				var y := f.altura_trilho + (f.limite_y_min + 1.0 + fileira * 2.6)
				f.projeteis.disparar_inimigo(Vector3(x, y, z), Vector3(0, 0, 24.0), 12.0, "bola")
		get_tree().create_timer(0.95, false).timeout.connect(func() -> void:
			if not is_inside_tree() or c.morto:
				return
			for fileira in 2:
				for k in 15:
					var x := -17.0 + k * 2.45 + randf_range(-0.3, 0.3)
					var y := f.altura_trilho + (f.limite_y_max - 1.0 - fileira * 2.6)
					f.projeteis.disparar_inimigo(Vector3(x, y, z - 8.0), Vector3(0, 0, 24.0), 12.0, "bola"))

	func _onda_lava(c: Chefe) -> void:
		if not is_inside_tree() or c.morto:
			return
		var f := c.fase
		var z := c.global_position.z + 18.0
		var gx := randi_range(-5, 3)
		var gy := randi_range(-3, 2)
		for ix in range(-6, 7):
			for iy in range(-3, 5):
				if ix >= gx and ix <= gx + 2 and iy >= gy and iy <= gy + 2:
					continue
				var p := Vector3(ix * 2.5, f.altura_trilho + iy * 2.3, z + absf(ix) * 0.6)
				f.projeteis.disparar_inimigo(p, Vector3(0, 0, 17.0), 12.0, "bola")
		Game.sfx.tocar("laser_inimigo", -3.0)
		f.tremer(0.3)

	func _processar_jatos(c: Chefe, delta: float) -> void:
		var f := c.fase
		var i := 0
		while i < _jatos.size():
			var j: Dictionary = _jatos[i]
			if float(j["aviso"]) > 0.0:
				j["aviso"] = float(j["aviso"]) - delta
				if j["fx"] == null:
					var fx := Efeitos.ambiente_particulas(Color(1.0, 0.5, 0.12, 1.0), 40, Vector3(2.0, 0.3, 2.0), 0.7, Vector3(0, 6.0, 0))
					f.add_child(fx)
					fx.global_position = j["pos"]
					j["fx"] = fx
				i += 1
				continue
			j["dur"] = float(j["dur"]) - delta
			j["cd"] = float(j["cd"]) - delta
			if float(j["cd"]) <= 0.0:
				j["cd"] = 0.07
				var base: Vector3 = j["pos"]
				f.projeteis.disparar_inimigo(base + Vector3(randf_range(-0.8, 0.8), 0.5, randf_range(-0.8, 0.8)),
					Vector3(randf_range(-1.0, 1.0), randf_range(30.0, 36.0), randf_range(-1.0, 1.0)), 11.0, "bola")
				if randf() < 0.25:
					Efeitos.faisca(f, base + Vector3(0, 1.0, 0), Color(1.0, 0.5, 0.1))
			if float(j["dur"]) <= 0.0:
				if is_instance_valid(j["fx"]):
					(j["fx"] as Node).queue_free()
				_jatos.remove_at(i)
				continue
			i += 1

	func _criar_respingo(c: Chefe) -> void:
		# anel de lava agitada e vapor onde o colosso rompe o rio
		_respingo = GPUParticles3D.new()
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = 9.0
		pm.emission_ring_inner_radius = 6.5
		pm.emission_ring_height = 0.5
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 35.0
		pm.initial_velocity_min = 4.0
		pm.initial_velocity_max = 11.0
		pm.gravity = Vector3(0, -14.0, 0)
		pm.scale_min = 0.5
		pm.scale_max = 1.4
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.8, 0.35, 1.0))
		g.set_color(1, Color(0.6, 0.08, 0.01, 0.0))
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		_respingo.process_material = pm
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_texture = Efeitos.textura_suave()
		m.albedo_color = Color(3, 2, 1.6, 1)
		q.material = m
		_respingo.draw_pass_1 = q
		_respingo.amount = maxi(int(90 * Game.densidade()), 20)
		_respingo.lifetime = 1.1
		_respingo.local_coords = true
		_respingo.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 40, 60))
		_respingo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.add_child(_respingo)
		_vapor = Efeitos.ambiente_particulas(Color(0.25, 0.18, 0.15, 0.4), maxi(int(30 * Game.densidade()), 8), Vector3(8.0, 0.5, 8.0), 9.0, Vector3(0, 4.0, 0), false)
		_vapor.local_coords = true
		_vapor.lifetime = 4.0
		_vapor.visibility_aabb = AABB(Vector3(-20, -4, -20), Vector3(40, 50, 40))
		c.add_child(_vapor)


# -----------------------------------------------------------------------------
#  Encouraçado Fornalha: torres que miram, forja que respira e ataques próprios
# -----------------------------------------------------------------------------
class AnimEncouracado extends Node3D:
	var mats: Dictionary = {}
	var torres: Array[Node3D] = []
	var forja: Node3D
	var luz: OmniLight3D
	var _t := 0.0

	func animar(c: Chefe, delta: float) -> void:
		_t += delta
		var f := 1.5 if c.furioso else 1.0
		forja.scale = Vector3.ONE * (1.0 + sin(_t * 3.0 * f) * 0.05)
		luz.light_energy = (3.0 + sin(_t * 3.0 * f) * 1.0) * f
		(mats["fornalha"] as ShaderMaterial).set_shader_parameter("energia", 7.5 * f)
		rotation.x = sin(_t * 0.4) * 0.03
		if not c.fase.jogador.vivo:
			return
		var alvo := c.fase.jogador.global_position
		for t in torres:
			var v := t.get_parent().to_local(alvo) as Vector3 - t.position
			var yaw := atan2(-v.x, -v.z)
			t.rotation.y = lerp_angle(t.rotation.y, yaw, 1.0 - exp(-3.0 * delta))

	func ataque(c: Chefe, nome: String) -> void:
		var fs := c.fase
		match nome:
			"salva":
				fs.hud.aviso_curto("SALVA DE CANHÕES!", UI.COR_PERIGO)
				for k in 3:
					get_tree().create_timer(0.25 + k * 0.32, false).timeout.connect(_salva.bind(c))
			"escoria":
				fs.hud.aviso_curto("ESCÓRIA EM BRASA!", UI.COR_PERIGO)
				for i in (5 if c.furioso else 4):
					get_tree().create_timer(0.2 + i * 0.35, false).timeout.connect(_escoria.bind(c, i))
				Game.sfx.tocar("sopro", -3.0, 0.0)
			"forja":
				Game.sfx.tocar("braam", -4.0, 0.0)
				fs.hud.aviso_curto("A FORJA VAI DISPARAR!", UI.COR_PERIGO)
				get_tree().create_timer(0.7, false).timeout.connect(_sopro_forja.bind(c))

	func _salva(c: Chefe) -> void:
		if not is_inside_tree() or c.morto:
			return
		var fs := c.fase
		var alvo := fs.jogador.global_position
		for p in c.partes:
			if p.destruida:
				continue
			var o := p.global_position
			for ang in [-0.05, 0.05]:
				var d := (alvo - o).normalized().rotated(Vector3.UP, ang)
				fs.projeteis.disparar_inimigo(o + d * 3.0, d * 52.0, 11.0, "bola")
		Game.sfx.tocar("laser_inimigo", -4.0)

	func _escoria(c: Chefe, i: int) -> void:
		if not is_inside_tree() or c.morto:
			return
		var fs := c.fase
		var inicio := global_position + Vector3(randf_range(-4, 4), 14.0, randf_range(-6, 6))
		var jog := fs.jogador.global_position
		var t_voo := 1.7
		var alvo := Vector3(clampf(jog.x + randf_range(-8.0, 8.0), -fs.limite_x, fs.limite_x),
			jog.y + randf_range(-4.0, 4.0), jog.z - fs.velocidade_atual * t_voo - randf_range(0.0, 10.0))
		if i == 0:
			alvo.x = jog.x
		var vis := Node3D.new()
		var nm := "pedra_%d" % (0 if i % 2 == 0 else 2)
		ModelosIgnea.por(vis, ModelosIgnea.malhas(), nm, {"crosta": ModelosIgnea.mat_cache("crosta_met", "crosta", {"calor": 2.2, "cinza": 0.0})}, false)
		ModelosIgnea.rastro_fogo(vis, 1.2, 18)
		var s := randf_range(1.3, 1.9)
		vis.scale = Vector3.ONE * s
		var o := fs.criar_obstaculo(inicio, vis, [Obstaculo.esfera(1.1 * s)], null, 5.0, 22.0)
		o.rotacao = Vector3(randf_range(-3, 3), randf_range(-3, 3), 0)
		o.pontos = 50
		var topo := (inicio + alvo) * 0.5 + Vector3(0, 26.0, 0)
		var fim := alvo + (alvo - topo).normalized() * 60.0
		var tw := o.create_tween()
		tw.tween_method(func(k: float) -> void:
			var a := inicio.lerp(topo, k)
			var b := topo.lerp(alvo, k)
			o.global_position = a.lerp(b, k), 0.0, 1.0, t_voo)
		tw.tween_property(o, "global_position", fim, 0.9)
		tw.tween_callback(o.queue_free)

	func _sopro_forja(c: Chefe) -> void:
		if not is_inside_tree() or c.morto:
			return
		var fs := c.fase
		var o := forja.global_position + Vector3(0, 0, 4.0)
		var frente := (fs.jogador.global_position - o).normalized()
		var lado := frente.cross(Vector3.UP).normalized()
		var n := 14 if c.furioso else 11
		for anel in 2:
			for i in n:
				var a := TAU * i / n + anel * 0.3
				var d := (frente + (lado * cos(a) + Vector3.UP * sin(a)) * (0.18 + anel * 0.16)).normalized()
				fs.projeteis.disparar_inimigo(o, d * (34.0 - anel * 6.0), 12.0, "bola")
		Efeitos.explosao(fs, o, 3.0, "vulcao")
		fs.tremer(0.5)
		Game.sfx.tocar("explosao", -2.0, 0.0)


# =============================================================================
#  GUERRA INTERGALÁCTICA — naves da TEG e da Armada Suprema ao fundo
# =============================================================================
const COR_TEG := Color(0.35, 0.85, 1.0)
const COR_ARMADA := Color(1.0, 0.18, 0.08)


## Nave de guerra para o cenário. Os modelos teg_*/armada_* vêm do módulo das
## naves (Modelos.do_modulo); sem ele, a TEG usa a nave do jogador e a Armada
## o caça esculpido da Legião. Devolve null se não houver nada adequado
## (cruzadores/fragatas sem modelo ficam só como efeitos).
static func nave_guerra(tipo: String, comprimento: float) -> Node3D:
	var n: Variant = Modelos.do_modulo("criar", tipo)
	var no: Node3D = n if n is Node3D else null
	if no == null:
		match tipo:
			"teg_caca":
				no = Modelos.nave_jogador()
			"armada_caca":
				no = Modelos.criar("caca")
	if no == null:
		return null
	Modelos.desligar_sombras(no)
	var r := Node3D.new()
	r.add_child(no)
	var caixa := _caixa(no, Transform3D.IDENTITY)
	var maior := maxf(caixa.size.z, maxf(caixa.size.x, 0.001))
	no.scale = Vector3.ONE * (comprimento / maior)
	no.position = -caixa.get_center() * no.scale.x
	# brilho dos motores (lê de longe, atravessa a neblina)
	var cor := COR_TEG if tipo.begins_with("teg") else COR_ARMADA
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	m.mesh = q
	m.material_override = material("clarao", {"cor": cor.lerp(Color.WHITE, 0.35), "energia": 3.5})
	m.position = Vector3(0, 0, comprimento * 0.5)
	m.scale = Vector3.ONE * comprimento * 0.55
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(m)
	r.set_meta("cor", cor)
	return r


static func _caixa(no: Node, t: Transform3D) -> AABB:
	var caixa := AABB()
	var primeiro := true
	var tt := t
	if no is Node3D:
		tt = t * (no as Node3D).transform
	if no is MeshInstance3D and (no as MeshInstance3D).mesh != null:
		caixa = tt * (no as MeshInstance3D).get_aabb()
		primeiro = false
	for c in no.get_children():
		var b := _caixa(c, tt)
		if b.size == Vector3.ZERO:
			continue
		if primeiro:
			caixa = b
			primeiro = false
		else:
			caixa = caixa.merge(b)
	return caixa


## Feixe de laser entre dois pontos (some sozinho).
static func feixe(pai: Node, a: Vector3, b: Vector3, cor: Color, largura: float, dur: float, energia: float = 4.0) -> void:
	if pai == null or not pai.is_inside_tree():
		return
	var raiz := Node3D.new()
	pai.add_child(raiz)
	var d := b - a
	var comp := d.length()
	if comp < 0.01:
		raiz.queue_free()
		return
	raiz.global_transform = Transform3D(Modelos.basis_y(d / comp), (a + b) * 0.5)
	var mat := material("feixe", {"cor": cor, "energia": energia})
	var q := QuadMesh.new()
	q.size = Vector2(largura, comp)
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = mat
		mi.rotation.y = PI * 0.5 * i
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		raiz.add_child(mi)
	var tw := raiz.create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("alfa", v), 1.0, 0.0, dur)
	tw.tween_callback(raiz.queue_free)


## Clarão distante (explosão no céu, disparo, relâmpago na nuvem).
static func clarao(pai: Node, pos: Vector3, tam: float, cor: Color, dur: float, energia: float = 3.0) -> void:
	if pai == null or not pai.is_inside_tree():
		return
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	m.mesh = q
	var mat := material("clarao", {"cor": cor, "energia": energia})
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.extra_cull_margin = tam
	pai.add_child(m)
	m.global_position = pos
	m.scale = Vector3.ONE * tam * 0.4
	var tw := m.create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3.ONE * tam, dur * 0.4).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("alfa", v), 1.0, 0.0, dur)
	tw.chain().tween_callback(m.queue_free)


## Coluna de fumaça (destroços queimando, impacto de nave abatida).
static func coluna_fumaca(pai: Node, pos: Vector3, largura: float, altura: float, duracao: float = -1.0, fogo: bool = true) -> Node3D:
	var r := Node3D.new()
	pai.add_child(r)
	r.global_position = pos
	var vida := clampf(altura / 9.0, 3.0, 9.0)
	var f := Efeitos.ambiente_particulas(Color(0.09, 0.075, 0.07, 0.75), int(40 + largura * 3.0), Vector3(largura * 0.25, 0.5, largura * 0.25), largura * 1.4, Vector3(0.8, altura / (vida * vida) * 2.0, 0), false)
	f.lifetime = vida
	f.preprocess = vida
	f.visibility_aabb = AABB(Vector3(-largura * 3.0, -4, -largura * 3.0), Vector3(largura * 6.0, altura * 1.6, largura * 6.0))
	r.add_child(f)
	if fogo:
		var b := Efeitos.ambiente_particulas(Color(1.0, 0.42, 0.08, 1.0), int(24 + largura * 2.0), Vector3(largura * 0.3, 0.4, largura * 0.3), largura * 0.5, Vector3(0, 6.0, 0))
		b.lifetime = 1.0
		b.preprocess = 1.0
		b.visibility_aabb = AABB(Vector3(-largura * 2.0, -2, -largura * 2.0), Vector3(largura * 4.0, 14.0 + largura, largura * 4.0))
		r.add_child(b)
	if duracao > 0.0:
		var tw := r.create_tween()
		tw.tween_interval(duracao)
		tw.tween_callback(r.queue_free)
	return r


## Batalha no fundo da cena: duelos de caças, feixes cruzando o céu, flak e
## naves abatidas caindo em chamas. Tudo relativo ao trilho (fica sempre à
## vista, sem pesar no jogo: nada disso colide).
class Batalha extends Node3D:
	var fase: FaseBase
	var centro := Vector3(0, 95, -430)
	var faixa := Vector3(480, 60, 220)
	var chao := -2.0  # y do mundo onde as naves abatidas explodem
	var espaco := false
	var intensidade := 1.0
	var tam_caca := 22.0
	var _cd := 0.5
	var _cd_flak := 0.3
	var _naves: Array = []
	var _capitais: Array = []

	func _ready() -> void:
		# naves capitais ao longe (só se o módulo das naves existir)
		var lados := [[-1.0, "armada_cruzador", 300.0], [1.0, "teg_fragata", 170.0]]
		for l in lados:
			var no := ModelosIgnea.nave_guerra(str(l[1]), float(l[2]))
			if no == null:
				continue
			add_child(no)
			var rel := Vector3(float(l[0]) * faixa.x * 0.8, centro.y + 40.0, centro.z - 520.0)
			no.rotation.y = PI * 0.5 * float(l[0])
			_capitais.append({"no": no, "rel": rel, "lado": str(l[1]).substr(0, 3), "cd": randf_range(2.0, 5.0)})

	func _trilho() -> Vector3:
		return fase.trilho.global_position

	func _physics_process(delta: float) -> void:
		if fase == null or not is_instance_valid(fase.trilho):
			return
		var base := _trilho()
		var dens := Game.densidade()
		# naves capitais trocam salvas pesadas
		for c in _capitais:
			var no := c["no"] as Node3D
			no.global_position = base + (c["rel"] as Vector3)
			c["cd"] = float(c["cd"]) - delta
			if float(c["cd"]) <= 0.0:
				c["cd"] = randf_range(2.5, 5.5) / intensidade
				var outro: Variant = null
				for o in _capitais:
					if o != c:
						outro = o
				var de := no.global_position + Vector3(randf_range(-20, 20), randf_range(-8, 8), randf_range(-30, 30))
				var para: Vector3
				if outro != null:
					para = (outro["no"] as Node3D).global_position + Vector3(randf_range(-60, 60), randf_range(-20, 20), randf_range(-40, 40))
				else:
					para = base + Vector3(randf_range(-300, 300), (chao - base.y) if not espaco else randf_range(-150, 150), centro.z + randf_range(-200, 100))
				var cor: Color = ModelosIgnea.COR_TEG if c["lado"] == "teg" else ModelosIgnea.COR_ARMADA
				for k in 3:
					ModelosIgnea.feixe(fase, de + Vector3(0, k * 6.0, 0), para + Vector3(k * 14.0, 0, 0), cor, 4.5, 0.5, 6.0)
				ModelosIgnea.clarao(fase, para, 60.0, Color(1.0, 0.6, 0.3), 0.9, 2.5)
		# duelos de caças
		_cd -= delta * intensidade
		if _cd <= 0.0:
			_cd = randf_range(1.6, 3.6)
			if _naves.size() < int(6 * dens) + 2:
				_duelo()
		# flak e explosões distantes
		_cd_flak -= delta * intensidade
		if _cd_flak <= 0.0:
			_cd_flak = randf_range(0.25, 0.9) / maxf(dens, 0.5)
			var p := base + centro + Vector3(randf_range(-faixa.x, faixa.x), randf_range(-faixa.y, faixa.y * 1.5), randf_range(-faixa.z, faixa.z))
			ModelosIgnea.clarao(fase, p, randf_range(10.0, 24.0), Color(1.0, 0.65, 0.3) if randf() < 0.7 else Color(0.7, 0.85, 1.0), randf_range(0.35, 0.7), 2.5)
		# movimento das naves
		var i := 0
		while i < _naves.size():
			var n: Dictionary = _naves[i]
			if not is_instance_valid(n["no"]):
				_naves.remove_at(i)
				continue
			var no := n["no"] as Node3D
			n["t"] = float(n["t"]) + delta
			var vel: Vector3 = n["vel"]
			if bool(n["caindo"]):
				if not espaco:
					vel.y -= 22.0 * delta
				vel.x *= 1.0 - 0.3 * delta
				n["vel"] = vel
				n["rolar"] = float(n["rolar"]) + delta * float(n["giro"])
			var rel: Vector3 = n["rel"] + vel * delta
			n["rel"] = rel
			var ondula := Vector3(0, sin(float(n["t"]) * 1.7 + float(n["fase"])) * 6.0, 0) if not bool(n["caindo"]) else Vector3.ZERO
			var pos := base + rel + ondula
			var dir := (vel + Vector3(0, cos(float(n["t"]) * 1.7 + float(n["fase"])) * 10.0, 0)).normalized()
			no.global_transform = Transform3D(_olhar(dir) * Basis(Vector3.FORWARD, float(n["rolar"])), pos)
			# tiros contra o alvo
			var alvo: Variant = n["alvo"]
			if alvo != null and is_instance_valid(alvo) and not bool(n["caindo"]):
				n["cd"] = float(n["cd"]) - delta
				if float(n["cd"]) <= 0.0:
					n["cd"] = randf_range(0.18, 0.5)
					var ap := (alvo as Node3D).global_position + Vector3(randf_range(-9, 9), randf_range(-6, 6), randf_range(-9, 9))
					var de := pos + dir * tam_caca * 0.6
					var cor: Color = no.get_meta("cor", Color.WHITE)
					ModelosIgnea.feixe(fase, de, de + (ap - de).normalized() * minf(de.distance_to(ap), 70.0), cor, 1.6, 0.14, 7.0)
			# abatida?
			if not bool(n["caindo"]) and float(n["t"]) > float(n["morte"]):
				_abater(n)
			var fora := absf(rel.x - centro.x) > faixa.x * 1.5 or float(n["t"]) > 16.0
			var y_chao := chao
			if not espaco and bool(n["caindo"]):
				y_chao = maxf(chao, fase.altura_chao(pos.x, pos.z))
			var chao_atingido := not espaco and pos.y < y_chao + 2.0
			if chao_atingido:
				ModelosIgnea.clarao(fase, Vector3(pos.x, y_chao + 4.0, pos.z), 70.0, Color(1.0, 0.55, 0.2), 1.2, 3.0)
				ModelosIgnea.coluna_fumaca(fase, Vector3(pos.x, y_chao, pos.z), 10.0, 90.0, 9.0)
				Game.sfx.tocar("explosao", -22.0, 0.3)
			if fora or chao_atingido:
				no.queue_free()
				_naves.remove_at(i)
				continue
			i += 1

	func _olhar(dir: Vector3) -> Basis:
		var cima := Vector3.UP if absf(dir.y) < 0.95 else Vector3.BACK
		return Basis.looking_at(dir, cima)

	func _duelo() -> void:
		var lado := -1.0 if randf() < 0.5 else 1.0
		var teg_foge := randf() < 0.5
		var y := centro.y + randf_range(-faixa.y, faixa.y)
		var z := centro.z + randf_range(-faixa.z, faixa.z)
		var vel := Vector3(-lado * randf_range(70.0, 110.0), randf_range(-6.0, 6.0), randf_range(-25.0, 25.0))
		var inicio := Vector3(lado * faixa.x, y, z)
		var presa := _nave("teg_caca" if teg_foge else "armada_caca", inicio, vel)
		if presa.is_empty():
			return
		for k in (2 if randf() < 0.4 else 1):
			var atras := inicio - vel.normalized() * randf_range(35.0, 60.0) + Vector3(randf_range(-10, 10), randf_range(-8, 8), randf_range(-10, 10))
			var cacador := _nave("armada_caca" if teg_foge else "teg_caca", atras, vel * randf_range(1.0, 1.08))
			if cacador.is_empty():
				continue
			cacador["alvo"] = presa["no"]
			cacador["morte"] = 99.0
		# às vezes a presa vira o jogo
		presa["morte"] = randf_range(2.0, 5.5) if randf() < 0.65 else 99.0

	func _nave(tipo: String, rel: Vector3, vel: Vector3) -> Dictionary:
		var no := ModelosIgnea.nave_guerra(tipo, tam_caca)
		if no == null:
			return {}
		add_child(no)
		no.global_position = _trilho() + rel
		var n := {"no": no, "rel": rel, "vel": vel, "t": 0.0, "fase": randf() * TAU, "alvo": null,
			"cd": randf_range(0.3, 1.0), "morte": 99.0, "caindo": false, "giro": randf_range(-3.0, 3.0), "rolar": 0.0}
		_naves.append(n)
		return n

	func _abater(n: Dictionary) -> void:
		n["caindo"] = true
		var no := n["no"] as Node3D
		ModelosIgnea.clarao(fase, no.global_position, 45.0, Color(1.0, 0.6, 0.25), 0.8, 3.5)
		var fogo := ModelosIgnea.rastro_fogo(no, 6.0, 40)
		fogo.lifetime = 2.2
		n["vel"] = (n["vel"] as Vector3) * 0.6 + Vector3(0, -8.0 if not espaco else 0.0, 0)
		if espaco:
			n["morte"] = 99.0
			var tw := no.create_tween()
			tw.tween_interval(randf_range(1.5, 3.0))
			tw.tween_callback(func() -> void:
				if is_instance_valid(no) and is_inside_tree():
					ModelosIgnea.clarao(fase, no.global_position, 80.0, Color(1.0, 0.55, 0.2), 1.1, 3.0)
					no.queue_free())
		# quem caçava procura outra presa
		for o in _naves:
			if o.get("alvo") == no:
				o["alvo"] = null

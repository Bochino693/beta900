class_name ModelosCristalis
## =============================================================================
##  CRISTALIS (o Planeta de Cristal) e a FENDA PRISMÁTICA — modelos, materiais
##  e efeitos. As malhas vêm de res://modelos3d/cristalis.glb, esculpidas por
##  ferramentas/esculpir/cristalis.py: cristais são POLIEDROS de facetas
##  planas e arestas vivas (nada arredondado). Cada vértice traz nas cores:
##      RGB = coordenada baricêntrica com as arestas internas desligadas
##            (o shader desenha só as arestas verdadeiras da lapidação)
##      A   = oclusão de ambiente
##  Interface de módulo (Modelos.MODULOS):
##      criar(tipo)   prisma, eco, guardiao_cristal, fragmento, lanca_cristal,
##                    cristal (+ "vitrine_*" para a ferramenta de vitrine)
##      chefe(tipo)   arquiteto, hidra_cristal
##      prisao(tema)  "cristal": geodo com casulo escurecido e Cristalinos
##      CHEFES        configuração dos chefes (lida por Chefe)
##  Extras usados pelas fases: materiais "mat(nome)", malhas "malha(nome)",
##  feixes de luz (FeixeRisco), anéis de lâmina, batalha da Guerra
##  Intergaláctica ao fundo (Batalha), céus e terreno de cristal.
## =============================================================================

const GLB := "res://modelos3d/cristalis.glb"

static var _mats: Dictionary = {}
static var _shaders: Dictionary = {}
static var _malhas_extra: Dictionary = {}


# =============================================================================
#  SHADERS
# =============================================================================
## Cristal facetado: arestas de lapidação, dispersão (arco-íris nas bordas e
## nas facetas rasantes), falsa refração (veios internos vistos através da
## faceta, desviados pela normal) e brilho interno pulsando com o "canto".
const CRISTAL := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec3 cor_funda : source_color = vec3(0.07, 0.02, 0.18);
uniform vec3 cor_clara : source_color = vec3(0.62, 0.42, 1.0);
uniform vec3 cor_brilho : source_color = vec3(0.7, 0.45, 1.0);
uniform float brilho_interno = 1.0;
uniform float aresta = 1.4;
uniform float largura_aresta = 1.3;
uniform float dispersao = 0.7;
uniform float canto = 0.6;
uniform float freq_canto = 0.45;
uniform float veios = 0.8;
uniform float escala_veios = 2.2;
uniform float profundidade = 0.35;
uniform float rugosidade = 0.05;
uniform float alfa = 0.82;
uniform float energia_extra = 0.0;
#RUIDO
varying vec3 p_obj;
varying vec3 n_obj;
varying vec3 org;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	org = MODEL_MATRIX[3].xyz;
}
void fragment() {
	float ao = COLOR.a;
	float e = min(min(COLOR.r, COLOR.g), COLOR.b);
	float px = max(fwidth(e), 1e-5);
	float linha = (1.0 - smoothstep(px * 0.3, px * (0.3 + largura_aresta), e)) * clamp(0.05 / px, 0.0, 1.0);
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.5);
	float hf = hash13(floor(n_obj * 9.0 + 0.5) + floor(org * 0.25));
	float hi = hash13(floor(org * 0.5) + 3.1);
	vec3 vw = (INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz;
	vec3 vo = normalize(vw * mat3(MODEL_MATRIX));
	vec3 refr = normalize(vo - n_obj * 0.45);
	float acum = 0.0;
	for (int i = 0; i < 2; i++) {
		vec3 q = (p_obj + refr * profundidade * (float(i) * 0.8 + 0.3)) * escala_veios + vec3(hi * 17.0);
		float n = fbm3(q, 2);
		acum += smoothstep(0.5, 0.72, n) * (1.0 - float(i) * 0.3);
	}
	float pulso = 0.5 + 0.5 * sin(TIME * freq_canto * 6.2831 - p_obj.y * 5.0 + hi * 6.2831);
	float canto_k = mix(1.0, 0.3 + 0.7 * pulso, canto);
	float hue = fract(hf * 0.6 + ndv * 1.3 + dot(n_obj, vec3(0.21, 0.37, 0.53)));
	vec3 arco = 0.5 + 0.5 * cos(6.2831 * (hue + vec3(0.0, 0.33, 0.67)));
	vec3 base = mix(cor_funda, cor_clara, clamp(fres * 0.65 + acum * 0.25 + hf * 0.14, 0.0, 1.0));
	ALBEDO = base * (0.35 + 0.65 * ao);
	ROUGHNESS = rugosidade + hf * 0.05;
	METALLIC = 0.0;
	SPECULAR = 0.8;
	vec3 em = cor_brilho * brilho_interno * (acum * veios + 0.16 + hf * 0.08) * canto_k;
	em += mix(cor_clara, arco, dispersao * 0.6) * linha * aresta * (0.55 + 0.45 * canto_k);
	em += arco * dispersao * fres * 0.5;
	em += cor_brilho * energia_extra;
	EMISSION = em * (0.4 + 0.6 * ao);
	//ALFA
}
"""

## Rocha facetada (geodo, ilhas, pedras): xisto escuro em estratos, quinas
## lascadas claras e veios cristalinos acesos.
const ROCHA := """
shader_type spatial;
render_mode cull_back;
uniform vec3 cor_a : source_color = vec3(0.17, 0.14, 0.24);
uniform vec3 cor_b : source_color = vec3(0.05, 0.04, 0.08);
uniform vec3 cor_veio : source_color = vec3(0.7, 0.4, 1.0);
uniform float veios = 1.2;
uniform float escala = 0.6;
uniform float rugosidade = 0.72;
uniform float brilho_aresta = 0.35;
#RUIDO
varying vec3 p_obj;
varying vec3 n_obj;
varying vec3 org;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	org = MODEL_MATRIX[3].xyz;
}
void fragment() {
	float ao = COLOR.a;
	float e = min(min(COLOR.r, COLOR.g), COLOR.b);
	float px = max(fwidth(e), 1e-5);
	float linha = (1.0 - smoothstep(px * 0.3, px * 1.6, e)) * clamp(0.05 / px, 0.0, 1.0);
	vec3 q = p_obj * escala + org * 0.013;
	float n = fbm3(q * 1.7, 3);
	float hf = hash13(floor(n_obj * 7.0 + 0.5) + floor(org));
	float estr = 0.5 + 0.5 * sin(p_obj.y * 9.0 * escala + n * 6.0);
	vec3 c = mix(cor_b, cor_a, clamp(n * 1.2 + hf * 0.3 - 0.15, 0.0, 1.0)) * (0.82 + 0.25 * estr);
	c += vec3(0.5, 0.45, 0.6) * linha * brilho_aresta * 0.3;
	float r = 1.0 - abs(fbm3(q * 2.3 + 7.0, 3) - 0.5) * 2.0;
	float v = pow(clamp(r, 0.0, 1.0), 14.0);
	ALBEDO = c * (0.3 + 0.7 * ao);
	ROUGHNESS = clamp(rugosidade - linha * 0.3 - hf * 0.1, 0.05, 1.0);
	METALLIC = 0.15;
	SPECULAR = 0.55;
	EMISSION = cor_veio * v * veios * (0.6 + 0.4 * sin(TIME * 1.3 + org.x * 0.1)) * ao;
}
"""

## Metal geométrico da Legião / do Arquiteto: painéis gravados no plano da
## faceta, frisos dourados nas quinas e circuitos de luz.
const GEO := """
shader_type spatial;
render_mode cull_back;
uniform vec3 cor : source_color = vec3(0.11, 0.1, 0.15);
uniform vec3 cor_friso : source_color = vec3(0.78, 0.62, 0.36);
uniform vec3 cor_circuito : source_color = vec3(0.6, 0.35, 1.0);
uniform float circuito = 1.0;
uniform float escala_painel = 0.7;
uniform float metal = 0.85;
uniform float rugos = 0.3;
uniform float frisos = 0.7;
#RUIDO
varying vec3 p_obj;
varying vec3 n_obj;
varying vec3 org;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	org = MODEL_MATRIX[3].xyz;
}
void fragment() {
	float ao = COLOR.a;
	float e = min(min(COLOR.r, COLOR.g), COLOR.b);
	float px = max(fwidth(e), 1e-5);
	float linha = (1.0 - smoothstep(px * 0.3, px * 1.8, e)) * clamp(0.05 / px, 0.0, 1.0);
	vec3 q = p_obj * escala_painel;
	vec3 an = abs(n_obj);
	vec2 uv = an.x > max(an.y, an.z) ? q.yz : (an.y > an.z ? q.xz : q.xy);
	vec2 gg = abs(fract(uv) - 0.5);
	float borda = 0.5 - max(gg.x, gg.y);
	float pxs = max(fwidth(borda), 1e-5);
	float sulco = (1.0 - smoothstep(pxs * 0.5, pxs * 1.5 + 0.012, borda)) * clamp(0.08 / pxs, 0.0, 1.0);
	float cel = hash13(vec3(floor(uv), floor(dot(org, vec3(0.1, 0.07, 0.13)))));
	vec3 c = cor * (0.75 + 0.5 * cel);
	c = mix(c, cor_friso, linha * frisos);
	c *= 1.0 - sulco * 0.55;
	float trilha = (1.0 - smoothstep(0.0, 0.05, abs(gg.y - 0.22))) * step(0.78, cel) * step(gg.x, 0.38);
	ALBEDO = c * (0.3 + 0.7 * ao);
	METALLIC = metal;
	ROUGHNESS = clamp(rugos + sulco * 0.3 - linha * 0.15 + cel * 0.1, 0.05, 1.0);
	EMISSION = cor_circuito * trilha * circuito * (0.55 + 0.45 * sin(TIME * 2.0 + cel * 6.28)) * ao;
}
"""

## Chão de Cristalis: mesma altura do shader "terreno" (Terreno.altura) com
## placas cristalinas facetadas (normal própria por célula), fendas acesas
## entre as placas e paredões em estratos.
const TERRENO_CRISTAL := """
shader_type spatial;
render_mode cull_back;
uniform vec3 cor_placa : source_color = vec3(0.16, 0.12, 0.3);
uniform vec3 cor_placa_b : source_color = vec3(0.06, 0.08, 0.2);
uniform vec3 cor_parede : source_color = vec3(0.13, 0.1, 0.18);
uniform vec3 cor_fenda : source_color = vec3(0.55, 0.3, 1.0);
uniform vec3 cor_fenda_b : source_color = vec3(0.2, 0.8, 1.0);
uniform float fendas = 1.6;
uniform float escala_placa = 0.11;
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
varying vec3 n_mundo;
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
vec3 voronoi(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	vec2 id = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash33(vec3(i + g, 1.7)).xy;
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < d1) { d2 = d1; d1 = d; id = i + g; }
			else if (d < d2) { d2 = d; }
		}
	}
	return vec3(sqrt(d2) - sqrt(d1), id);
}
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = altura(w.xz);
	float e = 0.8;
	float hx = altura(w.xz + vec2(e, 0.0));
	float hz = altura(w.xz + vec2(0.0, e));
	VERTEX.y = h - MODEL_MATRIX[3].y;
	NORMAL = normalize(vec3(h - hx, e, h - hz));
	n_mundo = NORMAL;
	wpos = vec3(w.x, h, w.z);
	inclinacao = 1.0 - NORMAL.y;
}
void fragment() {
	vec3 v = voronoi(wpos.xz * escala_placa);
	vec3 v2 = voronoi(wpos.xz * escala_placa * 3.1 + 5.0);
	vec3 hc = hash33(vec3(v.yz, 3.3));
	vec3 hc2 = hash33(vec3(v2.yz, 9.1));
	float parede = smoothstep(0.25, 0.5, inclinacao);
	// cada placa tem sua própria inclinação: facetas planas, quinas vivas
	vec3 tilt = (hc - 0.5) * vec3(0.55, 0.0, 0.55) + (hc2 - 0.5) * vec3(0.18, 0.0, 0.18);
	vec3 nw = normalize(n_mundo + tilt * (1.0 - parede));
	// paredões: colunas de cristal (placas altas projetadas no plano z/y),
	// cada uma com a sua faceta plana inclinada
	vec3 vw = voronoi(vec2(wpos.z * 0.8, wpos.y * 0.35) * escala_placa * 2.2 + 11.0);
	vec3 hw = hash33(vec3(vw.yz, 5.5));
	vec3 np = normalize(n_mundo + (hw - 0.5) * vec3(0.5, 0.7, 0.9));
	nw = normalize(mix(nw, np, parede));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	float fenda = 1.0 - smoothstep(0.0, 0.045, mix(v.x, vw.x, parede));
	float fenda2 = (1.0 - smoothstep(0.0, 0.03, v2.x)) * 0.5 * (1.0 - parede);
	vec3 c = mix(cor_placa_b, cor_placa, hc.x * 0.8 + hc2.y * 0.3);
	c = mix(c, cor_parede * (0.55 + 0.75 * hw.x), parede);
	c *= 1.0 - max(fenda, fenda2) * 0.7;
	ALBEDO = c;
	METALLIC = mix(0.35, 0.1, parede);
	ROUGHNESS = mix(0.12 + hc.z * 0.25, 0.3 + hw.z * 0.3, parede) + fenda * 0.4;
	SPECULAR = 0.7;
	float pulso = 0.6 + 0.4 * sin(TIME * 1.1 + hc.x * 6.28 + wpos.z * 0.02);
	vec3 cf = mix(cor_fenda, cor_fenda_b, hc.y);
	EMISSION = cf * (fenda + fenda2 * 0.6) * fendas * pulso * (1.0 - parede * 0.55);
}
"""

## Lago-espelho: superfície negra polida com ondulações finas.
const LAGO := """
shader_type spatial;
render_mode cull_back;
uniform vec3 cor : source_color = vec3(0.015, 0.01, 0.04);
uniform vec3 cor_brilho : source_color = vec3(0.6, 0.4, 1.0);
#RUIDO
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz * 0.12;
	float t = TIME * 0.25;
	float a = fbm3(vec3(p, t), 3);
	float b = fbm3(vec3(p * 1.9 + 3.0, t * 1.3), 3);
	vec3 nw = normalize(vec3((a - 0.5) * 0.08, 1.0, (b - 0.5) * 0.08));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = cor;
	METALLIC = 1.0;
	ROUGHNESS = 0.03;
	SPECULAR = 1.0;
	float brilho = pow(ruido3(vec3(wpos.xz * 1.6, TIME * 0.8)), 18.0);
	EMISSION = cor_brilho * brilho * 2.0;
}
"""

## Feixe de luz (pontes de luz, raios que se partem em cores, feixes de
## ataque). Malha em cruz de 3 planos ao longo de +Y (0..1); UV.x = largura.
const FEIXE := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 cor : source_color = vec3(1.0, 1.0, 1.0);
uniform float intensidade = 2.0;
uniform float arco_iris = 1.0;
uniform float velocidade = 2.0;
uniform float suave_pontas = 0.03;
uniform float nucleo_forte = 1.6;
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float nucleo = exp(-x * x * 18.0);
	float halo = exp(-x * x * 3.0) * 0.45;
	vec3 rb = 0.5 + 0.5 * cos(6.2831 * (UV.x * 0.85 + vec3(0.0, 0.33, 0.67)));
	vec3 c = mix(cor, rb * 1.4, arco_iris * smoothstep(0.08, 0.85, x));
	float fluxo = 0.78 + 0.22 * sin(UV.y * 60.0 - TIME * velocidade * 10.0);
	float pontas = smoothstep(0.0, suave_pontas, UV.y) * smoothstep(1.0, 1.0 - suave_pontas, UV.y);
	float face = abs(dot(NORMAL, VIEW));
	float k = (nucleo * nucleo_forte + halo) * fluxo * pontas * smoothstep(0.0, 0.3, face);
	ALBEDO = c * k * intensidade;
}
"""

## Membrana do portal para a Galáxia X (disco no plano XY): vórtice com uma
## galáxia espiral no fundo. abre = 0 (apagado) .. 1 (aberto).
const PORTAL := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float abre = 0.0;
uniform vec3 cor_a : source_color = vec3(0.45, 0.6, 1.0);
uniform vec3 cor_b : source_color = vec3(1.0, 0.55, 0.85);
#RUIDO
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 1.0) { discard; }
	float a = atan(p.y, p.x);
	float t = TIME * 0.25;
	float espiral = 0.5 + 0.5 * cos(a * 2.0 - log(r + 0.02) * 5.5 - t * 3.0);
	espiral = pow(espiral, 3.0) * exp(-r * 1.6);
	float nucleo = exp(-r * r * 22.0) * 2.5;
	float redemoinho = fbm3(vec3(cos(a + r * 4.0 - t * 2.0) * r * 3.0, sin(a + r * 4.0 - t * 2.0) * r * 3.0, t), 3);
	vec3 st = hash33(floor(vec3(p * 90.0, 1.0)));
	float estrela = step(0.985, st.x) * (0.5 + st.y);
	float borda = smoothstep(0.75, 0.98, r) * (1.0 - smoothstep(0.98, 1.0, r));
	vec3 c = mix(cor_a, cor_b, espiral) * (espiral * 2.2 + nucleo) + vec3(1.0, 0.9, 0.8) * nucleo;
	c += mix(cor_b, cor_a, redemoinho) * redemoinho * 0.9 * smoothstep(0.2, 0.9, r);
	c += vec3(estrela) * 1.5 * (1.0 - r);
	c += vec3(0.8, 0.85, 1.0) * borda * 3.0;
	ALBEDO = c * abre;
}
"""

## Céu de Cristalis: violeta profundo, os anéis do planeta cruzando o céu,
## auroras, estrelas, a galáxia espiral distante (a Galáxia X) e clarões da
## batalha no alto.
const CEU_CRISTALIS := """
shader_type sky;
uniform vec3 cor_zenite : source_color = vec3(0.05, 0.015, 0.14);
uniform vec3 cor_meio : source_color = vec3(0.24, 0.08, 0.42);
uniform vec3 cor_horizonte : source_color = vec3(0.78, 0.42, 0.85);
uniform vec3 cor_baixo : source_color = vec3(0.12, 0.05, 0.2);
uniform vec3 cor_aurora_a : source_color = vec3(0.2, 1.0, 0.75);
uniform vec3 cor_aurora_b : source_color = vec3(0.85, 0.3, 1.0);
uniform vec3 cor_aneis : source_color = vec3(0.95, 0.85, 1.0);
uniform float aurora = 1.0;
uniform float aneis = 1.0;
uniform float galaxia = 1.0;
uniform float brilho_galaxia = 1.0;
uniform vec3 dir_galaxia = vec3(-0.35, 0.42, -0.84);
uniform vec3 dir_sol = vec3(0.4, 0.25, 0.88);
uniform vec4 clarao = vec4(0.0, 1.0, 0.0, 0.0);
uniform vec3 cor_clarao : source_color = vec3(1.0, 0.6, 0.35);
#RUIDO
vec3 galaxia_x(vec3 d) {
	vec3 g = normalize(dir_galaxia);
	vec3 u = normalize(cross(g, vec3(0.0, 1.0, 0.0)));
	vec3 v = cross(u, g);
	float k = dot(d, g);
	if (k < 0.0) { return vec3(0.0); }
	vec2 p = vec2(dot(d, u), dot(d, v)) / 0.13;
	p = mat2(vec2(0.86, 0.5), vec2(-0.5, 0.86)) * p;
	p.y /= 0.42;
	float r = length(p);
	float a = atan(p.y, p.x);
	float bracos = pow(0.5 + 0.5 * cos(a * 2.0 - log(r + 0.03) * 4.2), 2.5);
	float poeira = fbm3(vec3(p * 3.0, 1.0), 3);
	float corpo = bracos * exp(-r * 2.2) * (0.55 + poeira * 0.9);
	float nucleo = exp(-r * r * 30.0);
	return (vec3(0.55, 0.7, 1.0) * corpo * 1.4 + vec3(1.0, 0.85, 0.6) * nucleo * 2.4) * smoothstep(1.6, 0.4, r);
}
void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 c;
	if (y >= 0.0) {
		c = mix(cor_horizonte, cor_meio, smoothstep(0.0, 0.22, y));
		c = mix(c, cor_zenite, smoothstep(0.18, 0.75, y));
	} else {
		c = mix(cor_horizonte, cor_baixo, smoothstep(0.0, 0.2, -y));
	}
	float acima = smoothstep(-0.02, 0.06, y);
	// estrelas
	vec3 sd = d * 260.0;
	vec3 cel = floor(sd);
	vec3 hs = hash33(cel);
	float estrela = step(0.9972, hs.x) * smoothstep(0.45, 0.0, length(fract(sd) - 0.5 - (hs.yzx - 0.5) * 0.4));
	c += vec3(0.9, 0.85, 1.0) * estrela * (0.6 + hs.y) * smoothstep(0.05, 0.4, y) * 2.0;
	// sol frio
	float ds = max(dot(d, normalize(dir_sol)), 0.0);
	c += vec3(1.0, 0.92, 1.0) * (pow(ds, 900.0) * 12.0 + pow(ds, 40.0) * 0.25);
	// galáxia X
	c += galaxia_x(d) * galaxia * brilho_galaxia * acima;
	// anéis do planeta (observador na superfície, plano dos anéis inclinado)
	vec3 nr = normalize(vec3(0.0, 0.82, 0.57));
	float dn = dot(d, nr);
	if (dn < -0.001 && y > -0.05) {
		float t = -0.82 / dn;
		vec3 P = vec3(0.0, 1.0, 0.0) + d * t;
		float r = length(P);
		float banda = smoothstep(1.55, 1.62, r) * (1.0 - smoothstep(2.6, 2.75, r));
		float faixas = 0.55 + 0.45 * sin(r * 70.0) * sin(r * 23.0 + 1.0);
		float divisao = 1.0 - (1.0 - smoothstep(0.0, 0.02, abs(r - 2.05))) * 0.85;
		float sombra = smoothstep(-0.3, 0.2, P.x * 0.6 + P.z * 0.2);
		c += cor_aneis * banda * faixas * divisao * aneis * 0.55 * (0.35 + 0.65 * sombra) * smoothstep(-0.05, 0.08, y);
	}
	// auroras: cortinas dobradas acima do horizonte
	if (aurora > 0.0 && y > 0.02) {
		float az = atan(d.x, d.z);
		float tempo = TIME * 0.04;
		float dobra = fbm3(vec3(az * 2.2, tempo, 3.0), 3);
		float alt = 0.22 + dobra * 0.25;
		float cortina = exp(-pow((y - alt) * 7.0, 2.0)) + exp(-pow((y - alt - 0.12) * 4.0, 2.0)) * 0.5;
		float raios = 0.4 + 0.6 * pow(0.5 + 0.5 * sin(az * 90.0 + dobra * 20.0 + TIME * 0.3), 3.0);
		float mascara = smoothstep(0.35, 0.65, fbm3(vec3(az * 1.3 + 7.0, tempo * 0.7, 1.0), 2));
		vec3 ca = mix(cor_aurora_a, cor_aurora_b, smoothstep(alt - 0.05, alt + 0.2, y));
		c += ca * cortina * raios * mascara * aurora * 0.9;
	}
	// clarões da batalha
	if (clarao.w > 0.0) {
		float k = max(dot(d, normalize(clarao.xyz)), 0.0);
		c += cor_clarao * (pow(k, 60.0) * 2.0 + pow(k, 8.0) * 0.35) * clarao.w;
	}
	COLOR = c;
}
"""

## Céu da Fenda Prismática: espaço profundo rasgado por uma fenda de luz que
## se parte em cores, nebulosa iridescente, a Galáxia X ao longe e clarões
## da Guerra Intergaláctica.
const CEU_FENDA := """
shader_type sky;
uniform vec3 cor_fundo : source_color = vec3(0.012, 0.008, 0.03);
uniform vec3 cor_nebula_a : source_color = vec3(0.45, 0.15, 0.85);
uniform vec3 cor_nebula_b : source_color = vec3(0.1, 0.65, 0.9);
uniform float fenda = 1.0;
uniform float brilho_galaxia = 1.0;
uniform vec3 dir_galaxia = vec3(0.45, 0.3, -0.84);
uniform vec3 normal_fenda = vec3(0.92, 0.3, 0.25);
uniform vec4 clarao = vec4(0.0, 1.0, 0.0, 0.0);
uniform vec3 cor_clarao : source_color = vec3(1.0, 0.6, 0.35);
#RUIDO
vec3 galaxia_x(vec3 d) {
	vec3 g = normalize(dir_galaxia);
	vec3 u = normalize(cross(g, vec3(0.0, 1.0, 0.0)));
	vec3 v = cross(u, g);
	if (dot(d, g) < 0.0) { return vec3(0.0); }
	vec2 p = vec2(dot(d, u), dot(d, v)) / 0.1;
	p = mat2(vec2(0.7, -0.71), vec2(0.71, 0.7)) * p;
	p.y /= 0.5;
	float r = length(p);
	float a = atan(p.y, p.x);
	float bracos = pow(0.5 + 0.5 * cos(a * 2.0 - log(r + 0.03) * 4.5), 2.5);
	float corpo = bracos * exp(-r * 2.0) * (0.6 + fbm3(vec3(p * 3.0, 2.0), 3) * 0.8);
	float nucleo = exp(-r * r * 30.0);
	return (vec3(0.6, 0.72, 1.0) * corpo * 1.5 + vec3(1.0, 0.86, 0.62) * nucleo * 2.6) * smoothstep(1.6, 0.4, r);
}
float linha_fenda(vec3 d, float desloc) {
	vec3 n = normalize(normal_fenda);
	vec3 b1 = normalize(cross(n, vec3(0.0, 0.0, -1.0)));
	vec3 b2 = cross(n, b1);
	float ao_longo = atan(dot(d, b1), dot(d, b2));
	float s = dot(d, n);
	float zig = (fbm3(vec3(ao_longo * 6.0, 1.3, 0.0), 4) - 0.5) * 0.09 + (ruido3(vec3(ao_longo * 40.0, 2.0, 0.0)) - 0.5) * 0.012;
	float larg = 0.004 + 0.02 * pow(fbm3(vec3(ao_longo * 3.0, 5.0, 0.0), 2), 2.0);
	float x = (s - zig + desloc) / larg;
	return exp(-x * x);
}
void sky() {
	vec3 d = EYEDIR;
	vec3 c = cor_fundo;
	// nebulosa iridescente
	float n1 = fbm3(d * 2.2 + vec3(3.0, 1.0, 0.0), 5);
	float n2 = fbm3(d * 4.5 + vec3(7.0, 2.0, 5.0), 4);
	vec3 neb = mix(cor_nebula_a, cor_nebula_b, smoothstep(0.35, 0.7, n2));
	float hue = n2 * 2.0 + d.y;
	vec3 iris = 0.5 + 0.5 * cos(6.2831 * (hue + vec3(0.0, 0.33, 0.67)));
	c += mix(neb, iris, 0.2) * pow(smoothstep(0.38, 0.8, n1), 1.6) * 0.6;
	// estrelas
	vec3 sd = d * 300.0;
	vec3 hs = hash33(floor(sd));
	float estrela = step(0.996, hs.x) * smoothstep(0.45, 0.0, length(fract(sd) - 0.5));
	c += vec3(0.9, 0.9, 1.0) * estrela * (0.5 + hs.y) * 2.5;
	c += galaxia_x(d) * brilho_galaxia;
	// a fenda: núcleo branco com o espectro se abrindo para os lados
	vec3 n = normalize(normal_fenda);
	float frente = smoothstep(-0.2, 0.5, -d.z);
	float r = linha_fenda(d, 0.006);
	float g = linha_fenda(d, 0.0);
	float b = linha_fenda(d, -0.006);
	float halo = exp(-pow(dot(d, n) * 7.0, 2.0)) * 0.35;
	vec3 luz = vec3(r, g, b) * 3.0 + vec3(r * g * b) * 4.0;
	vec3 esp = 0.5 + 0.5 * cos(6.2831 * (dot(d, n) * 6.0 + vec3(0.0, 0.33, 0.67)));
	c += (luz + esp * halo) * fenda * frente;
	if (clarao.w > 0.0) {
		float k = max(dot(d, normalize(clarao.xyz)), 0.0);
		c += cor_clarao * (pow(k, 60.0) * 1.6 + pow(k, 22.0) * 0.12) * clarao.w;
	}
	COLOR = c;
}
"""


# =============================================================================
#  Shaders, materiais e malhas
# =============================================================================
static func shader(nome: String) -> Shader:
	if _shaders.has(nome):
		return _shaders[nome]
	var codigo := ""
	match nome:
		"cristal":
			codigo = CRISTAL
		"cristal_translucido":
			codigo = CRISTAL.replace("//ALFA", "ALPHA = clamp(alfa + fres * 0.4 + linha * 0.5, 0.0, 1.0);").replace("depth_draw_opaque", "depth_draw_always")
		"rocha":
			codigo = ROCHA
		"geo":
			codigo = GEO
		"terreno":
			codigo = TERRENO_CRISTAL
		"lago":
			codigo = LAGO
		"feixe":
			codigo = FEIXE
		"portal":
			codigo = PORTAL
		"ceu":
			codigo = CEU_CRISTALIS
		"ceu_fenda":
			codigo = CEU_FENDA
	var s := Shader.new()
	s.code = codigo.replace("#RUIDO", Shaders.RUIDO)
	_shaders[nome] = s
	return s


static func material_shader(nome: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(nome)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


static func _c(r: float, g: float, b: float) -> Color:
	return Color(r, g, b)


## Materiais prontos (em cache). Os de cristal usam o mesmo shader com
## paletas diferentes: violeta/ametista (o planeta), ciano/água-marinha,
## rosa (cristais corrompidos pela Legião), branco iridescente (Arquiteto).
static func mat(nome: String) -> Material:
	if _mats.has(nome):
		return _mats[nome]
	var m: Material
	match nome:
		"cristal", "violeta":
			m = material_shader("cristal", {"cor_funda": _c(0.06, 0.015, 0.16), "cor_clara": _c(0.6, 0.38, 1.0), "cor_brilho": _c(0.62, 0.36, 1.0), "brilho_interno": 1.1})
		"ciano":
			m = material_shader("cristal", {"cor_funda": _c(0.01, 0.06, 0.13), "cor_clara": _c(0.4, 0.9, 1.0), "cor_brilho": _c(0.3, 0.85, 1.0), "brilho_interno": 1.0})
		"rosa":
			m = material_shader("cristal", {"cor_funda": _c(0.14, 0.01, 0.07), "cor_clara": _c(1.0, 0.42, 0.72), "cor_brilho": _c(1.0, 0.28, 0.6), "brilho_interno": 1.3, "canto": 0.4})
		"branco":
			m = material_shader("cristal", {"cor_funda": _c(0.12, 0.12, 0.2), "cor_clara": _c(0.92, 0.94, 1.0), "cor_brilho": _c(0.75, 0.8, 1.0), "brilho_interno": 0.7, "dispersao": 1.2, "aresta": 1.7})
		"ambar":
			m = material_shader("cristal", {"cor_funda": _c(0.16, 0.06, 0.01), "cor_clara": _c(1.0, 0.72, 0.3), "cor_brilho": _c(1.0, 0.6, 0.2), "brilho_interno": 1.1})
		"colosso":
			m = material_shader("cristal", {"cor_funda": _c(0.05, 0.02, 0.14), "cor_clara": _c(0.55, 0.42, 1.0), "cor_brilho": _c(0.5, 0.45, 1.0), "brilho_interno": 1.4, "canto": 0.85, "escala_veios": 1.4, "largura_aresta": 1.0})
		"inimigo":
			m = material_shader("cristal", {"cor_funda": _c(0.12, 0.0, 0.09), "cor_clara": _c(1.0, 0.35, 0.8), "cor_brilho": _c(1.0, 0.22, 0.55), "brilho_interno": 1.5, "canto": 0.3, "freq_canto": 1.2, "aresta": 1.8})
		"inimigo_ciano":
			m = material_shader("cristal", {"cor_funda": _c(0.0, 0.05, 0.12), "cor_clara": _c(0.35, 0.85, 1.0), "cor_brilho": _c(0.2, 0.7, 1.0), "brilho_interno": 1.4, "canto": 0.3, "freq_canto": 1.2, "aresta": 1.8})
		"escuro":
			m = material_shader("cristal_translucido", {"cor_funda": _c(0.01, 0.0, 0.02), "cor_clara": _c(0.22, 0.12, 0.35), "cor_brilho": _c(0.5, 0.2, 0.8), "brilho_interno": 0.25, "dispersao": 0.35, "aresta": 0.9, "canto": 0.0, "alfa": 0.62, "rugosidade": 0.02})
		"corpo":
			# Cristalino aprisionado: cristal leitoso, brilho interno fraco
			m = material_shader("cristal", {"cor_funda": _c(0.1, 0.12, 0.2), "cor_clara": _c(0.72, 0.85, 1.0), "cor_brilho": _c(0.45, 0.75, 1.0), "brilho_interno": 0.55, "dispersao": 0.45, "aresta": 0.9, "largura_aresta": 0.9, "canto": 0.5, "veios": 0.5, "escala_veios": 9.0, "profundidade": 0.05})
		"corpo_livre":
			m = material_shader("cristal", {"cor_funda": _c(0.2, 0.3, 0.45), "cor_clara": _c(0.85, 0.95, 1.0), "cor_brilho": _c(0.55, 0.9, 1.0), "brilho_interno": 2.2, "dispersao": 0.9, "aresta": 1.6, "largura_aresta": 0.9, "canto": 0.8, "freq_canto": 0.9, "veios": 0.8, "escala_veios": 9.0, "profundidade": 0.05})
		"rocha":
			m = material_shader("rocha", {})
		"rocha_clara":
			m = material_shader("rocha", {"cor_a": _c(0.3, 0.26, 0.38), "cor_b": _c(0.1, 0.08, 0.14), "veios": 1.6})
		"geo":
			m = material_shader("geo", {})
		"geo_arq":
			m = material_shader("geo", {"cor": _c(0.09, 0.09, 0.12), "cor_friso": _c(0.9, 0.75, 0.45), "cor_circuito": _c(0.75, 0.85, 1.0), "escala_painel": 0.45, "circuito": 1.4})
		"geo_legiao":
			m = material_shader("geo", {"cor": _c(0.1, 0.09, 0.1), "cor_friso": _c(0.55, 0.5, 0.48), "cor_circuito": _c(1.0, 0.15, 0.1), "escala_painel": 1.6, "frisos": 0.5})
		"geo_teg":
			m = material_shader("geo", {"cor": _c(0.52, 0.55, 0.6), "cor_friso": _c(0.9, 0.92, 0.95), "cor_circuito": _c(0.3, 0.75, 1.0), "escala_painel": 0.25, "metal": 0.6, "rugos": 0.4})
		"geo_armada":
			m = material_shader("geo", {"cor": _c(0.07, 0.05, 0.07), "cor_friso": _c(0.6, 0.12, 0.12), "cor_circuito": _c(1.0, 0.1, 0.18), "escala_painel": 0.2, "circuito": 1.6})
		"cristal_armada":
			m = material_shader("cristal", {"cor_funda": _c(0.15, 0.0, 0.02), "cor_clara": _c(1.0, 0.2, 0.25), "cor_brilho": _c(1.0, 0.12, 0.15), "brilho_interno": 1.6, "canto": 0.2})
		"lago":
			m = material_shader("lago", {})
		"luz_violeta":
			m = _luz(Color(0.7, 0.45, 1.0), 4.0)
		"luz_ciano":
			m = _luz(Color(0.4, 0.9, 1.0), 4.0)
		"luz_rosa":
			m = _luz(Color(1.0, 0.35, 0.7), 4.5)
		"luz_ouro":
			m = _luz(Color(1.0, 0.8, 0.45), 4.0)
		"luz_branca":
			m = _luz(Color(0.95, 0.95, 1.0), 4.0)
		"luz_olhos_presos":
			m = _luz(Color(0.4, 0.7, 1.0), 0.9)
		"luz_legiao":
			m = _luz(Color(1.0, 0.12, 0.08), 5.0)
		"luz_teg":
			m = _luz(Color(0.35, 0.8, 1.0), 5.0)
		"luz_armada":
			m = _luz(Color(1.0, 0.15, 0.25), 5.0)
		_:
			m = material_shader("cristal", {})
	_mats[nome] = m
	return m


static func _luz(cor: Color, energia: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(cor.r * energia, cor.g * energia, cor.b * energia)
	m.disable_receive_shadows = true
	return m


## Material de luz próprio (para animar sem afetar os outros).
static func luz_nova(cor: Color, energia: float) -> StandardMaterial3D:
	return _luz(cor, energia)


static func malhas() -> Dictionary:
	return Modelos.malhas_glb(GLB)


static func disponivel() -> bool:
	return malhas().has("arq_torso__geo")


static func malha(nome: String) -> Mesh:
	var hd := malhas()
	if hd.has(nome):
		return hd[nome]
	return null


## Encaixa no pivô todas as malhas "<prefixo>__<campo>" (campo -> material).
static func encaixar(pai: Node3D, prefixo: String, mats: Dictionary, sombra: bool = false) -> Dictionary:
	var hd := malhas()
	var criados := {}
	var p := prefixo + "__"
	for nome in hd:
		var s := String(nome)
		if not s.begins_with(p):
			continue
		var campo := s.substr(p.length())
		var mi := MeshInstance3D.new()
		mi.mesh = hd[nome]
		mi.name = s
		var mt: Variant = mats.get(campo, null)
		if mt == null:
			mt = mat(_mat_padrao(campo))
		mi.material_override = mt
		var lanca_sombra := sombra and (campo == "rocha" or campo == "geo" or campo == "casco")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lanca_sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pai.add_child(mi)
		criados[campo] = mi
	return criados


static func _mat_padrao(campo: String) -> String:
	match campo:
		"rocha":
			return "rocha"
		"geo":
			return "geo"
		"luz":
			return "luz_violeta"
		"escuro":
			return "escuro"
		"corpo":
			return "corpo"
		"casco":
			return "geo_teg"
	return "cristal"


static func pivo(pai: Node3D, pos: Vector3 = Vector3.ZERO, nome: String = "") -> Node3D:
	var n := Node3D.new()
	n.position = pos
	if nome != "":
		n.name = nome
	pai.add_child(n)
	return n


## Malha do feixe: três planos em cruz ao longo de +Y (0..1), largura 1.
static func malha_feixe() -> ArrayMesh:
	if _malhas_extra.has("feixe"):
		return _malhas_extra["feixe"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := PI * k / 3.0
		var u := Vector3(cos(a), 0.0, sin(a)) * 0.5
		var n := Vector3(-sin(a), 0.0, cos(a))
		var cantos := [[-1.0, 0.0], [1.0, 0.0], [1.0, 1.0], [-1.0, 0.0], [1.0, 1.0], [-1.0, 1.0]]
		for c in cantos:
			st.set_normal(n)
			st.set_uv(Vector2(c[0] * 0.5 + 0.5, c[1]))
			st.add_vertex(u * float(c[0]) + Vector3(0, float(c[1]), 0))
	var m := st.commit()
	_malhas_extra["feixe"] = m
	return m


## Casca geodésica facetada (icosaedro subdividido, normais por face) — o
## escudo dos chefes como uma redoma de cristal-energia.
static func malha_redoma(sub: int = 1) -> ArrayMesh:
	var chave := "redoma%d" % sub
	if _malhas_extra.has(chave):
		return _malhas_extra[chave]
	var f := (1.0 + sqrt(5.0)) / 2.0
	var v: Array = [Vector3(-1, f, 0), Vector3(1, f, 0), Vector3(-1, -f, 0), Vector3(1, -f, 0),
		Vector3(0, -1, f), Vector3(0, 1, f), Vector3(0, -1, -f), Vector3(0, 1, -f),
		Vector3(f, 0, -1), Vector3(f, 0, 1), Vector3(-f, 0, -1), Vector3(-f, 0, 1)]
	var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
		[11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var tris: Array = []
	for fc in faces:
		tris.append([(v[fc[0]] as Vector3).normalized(), (v[fc[1]] as Vector3).normalized(), (v[fc[2]] as Vector3).normalized()])
	for _s in sub:
		var novos: Array = []
		for t in tris:
			var a: Vector3 = t[0]
			var b: Vector3 = t[1]
			var c: Vector3 = t[2]
			var ab := ((a + b) * 0.5).normalized()
			var bc := ((b + c) * 0.5).normalized()
			var ca := ((c + a) * 0.5).normalized()
			novos.append_array([[a, ab, ca], [b, bc, ab], [c, ca, bc], [ab, bc, ca]])
		tris = novos
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in tris:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var c: Vector3 = t[2]
		var n := (b - a).cross(c - a).normalized()
		if n.dot(a) < 0.0:
			var tmp := b
			b = c
			c = tmp
			n = -n
		for p in [a, b, c]:
			st.set_normal(n)
			st.add_vertex(p)
	var m := st.commit()
	_malhas_extra[chave] = m
	return m


## Brilho em billboard (clarões, explosões distantes).
static func mat_clarao(cor: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = Efeitos.textura_suave()
	m.albedo_color = cor
	m.disable_receive_shadows = true
	m.no_depth_test = false
	return m


## Adiciona o nó no próximo quadro (seguro dentro de _exit_tree); se o pai
## sumir antes disso, o nó é liberado em vez de ficar órfão.
static func adicionar_adiado(pai: Node, no: Node) -> void:
	var arvore := pai.get_tree()
	if arvore == null:
		no.free()
		return
	arvore.process_frame.connect(func() -> void:
		if is_instance_valid(pai) and pai.is_inside_tree() and not pai.is_queued_for_deletion():
			pai.add_child(no)
		else:
			no.free(), CONNECT_ONE_SHOT)


static func clarao(pai: Node, pos: Vector3, tamanho: float, cor: Color, duracao: float = 0.6) -> void:
	if pai == null or not pai.is_inside_tree():
		return
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	q.mesh = qm
	var m := mat_clarao(cor)
	q.material_override = m
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = (pai as Node3D).to_local(pos) if pai is Node3D else pos
	q.scale = Vector3.ONE * tamanho * 0.3
	# adiado: pode ser chamado de dentro de _exit_tree (pai ocupado)
	q.ready.connect(func() -> void:
		var tw := q.create_tween().set_parallel(true)
		tw.tween_property(q, "scale", Vector3.ONE * tamanho, duracao).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
		tw.tween_property(m, "albedo_color:a", 0.0, duracao).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(q.queue_free), CONNECT_ONE_SHOT)
	adicionar_adiado(pai, q)


## Estilhaços de cristal voando (inimigo de cristal quebrando, prisão se
## partindo). Partículas com malha facetada de verdade.
static func estilhacar(pai: Node, pos: Vector3, material: Material, tamanho: float = 1.0, quantidade: int = 16, gravidade: float = -9.0) -> void:
	if pai == null or not pai.is_inside_tree() or not disponivel():
		return
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.3, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 6.0 * tamanho
	pm.initial_velocity_max = 16.0 * tamanho
	pm.gravity = Vector3(0, gravidade, 0)
	pm.angular_velocity_min = -360.0
	pm.angular_velocity_max = 360.0
	pm.particle_flag_rotate_y = true
	pm.scale_min = 0.35 * tamanho
	pm.scale_max = 1.0 * tamanho
	pm.damping_min = 1.0
	pm.damping_max = 3.0
	var curva := Curve.new()
	curva.add_point(Vector2(0.0, 1.0))
	curva.add_point(Vector2(0.7, 0.85))
	curva.add_point(Vector2(1.0, 0.0))
	var ct := CurveTexture.new()
	ct.curve = curva
	pm.scale_curve = ct
	p.process_material = pm
	p.draw_pass_1 = malha("cristal_v1__cristal")
	p.material_override = material
	p.amount = maxi(int(quantidade * Game.densidade()), 6)
	p.lifetime = 1.5
	p.one_shot = true
	p.explosiveness = 0.95
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3.ONE * -40.0 * tamanho, Vector3.ONE * 80.0 * tamanho)
	# pode ser chamado de dentro de _exit_tree (pai ocupado): adiciona adiado
	p.position = (pai as Node3D).to_local(pos) if pai is Node3D and pai.is_inside_tree() else pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	adicionar_adiado(pai, p)


# =============================================================================
#  INIMIGOS
# =============================================================================
static func criar(tipo: String) -> Node3D:
	if not disponivel():
		return null
	match tipo:
		"prisma":
			return _prisma()
		"eco":
			return _eco()
		"guardiao_cristal":
			return _guardiao()
		"fragmento":
			return _fragmento()
		"lanca_cristal":
			return _lanca()
		"cristal":
			return _cristal()
	if tipo.begins_with("vitrine_"):
		return _vitrine(tipo.substr(8))
	return null


## O Inimigo orienta o visual com slerp (a raiz precisa ter escala 1): a
## escala vai para um pivô interno, e os pontos de referência acompanham.
static func _escala(r: VisInimigo, s: float) -> void:
	var p := Node3D.new()
	p.name = "escala"
	p.scale = Vector3.ONE * s
	for c in r.get_children():
		r.remove_child(c)
		p.add_child(c)
	r.add_child(p)
	r.origem_tiro *= s
	r.tam_estilhaco *= s
	if r.has_meta("centro"):
		r.set_meta("centro", (r.get_meta("centro") as Vector3) * s)


## Visual de inimigo de cristal: animações próprias, tiro de cristal (o
## Inimigo pai tem o tiro padrão desligado) e estilhaçamento ao morrer.
class VisInimigo extends Node3D:
	var modo_tiro := "simples"   # simples, prisma, rajada, leque3, nenhum
	var bala := "bola_roxa"
	var origem_tiro := Vector3.ZERO
	var mat_estilhaco: Material = null
	var tam_estilhaco := 1.0
	var giros: Array = []        # [Node3D, eixo local, rad/s]
	var lentes: Array = []       # pivôs das lentes do prisma (origem dos disparos)
	var luzes: Array = []        # [StandardMaterial3D, Color base] pulsando
	var inimigo: Inimigo = null
	var _intervalo := 0.0
	var _cd := 1.5
	var _rajada := 0
	var _rajada_cd := 0.0
	var _t := 0.0
	var _clarao := 0.0

	func _ready() -> void:
		inimigo = get_parent() as Inimigo
		if inimigo != null and modo_tiro != "nenhum":
			_intervalo = inimigo.intervalo_tiro
			inimigo.intervalo_tiro = 0.0
			_cd = randf_range(0.8, maxf(_intervalo, 1.0) + 0.6)

	func _physics_process(delta: float) -> void:
		_t += delta
		for g in giros:
			(g[0] as Node3D).rotate_object_local(g[1], float(g[2]) * delta)
		_clarao = maxf(0.0, _clarao - delta * 3.0)
		for par in luzes:
			var c: Color = par[1]
			var k := 0.75 + 0.25 * sin(_t * 5.0) + _clarao * 2.0
			(par[0] as StandardMaterial3D).albedo_color = Color(c.r * k, c.g * k, c.b * k)
		if inimigo == null or not inimigo.vivo or _intervalo <= 0.0:
			return
		var fase := inimigo.fase
		if fase == null or not fase.jogador.vivo or inimigo._fugindo:
			return
		if _rajada > 0:
			_rajada_cd -= delta
			if _rajada_cd <= 0.0:
				_rajada -= 1
				_rajada_cd = 0.14
				var o := global_transform * origem_tiro
				fase.projeteis.disparar_inimigo(o, _mirar(o, 50.0) * 50.0, 10.0, bala)
				Game.sfx.tocar("laser_inimigo", -16.0)
		_cd -= delta
		if _cd > 0.0:
			return
		var alvo := fase.jogador.global_position
		var dist := global_position.distance_to(alvo)
		if not (global_position.z < alvo.z - 18.0) or dist > 160.0 or dist < 12.0:
			return
		_cd = _intervalo * randf_range(0.8, 1.25)
		_clarao = 1.0
		match modo_tiro:
			"prisma":
				# cada lente dispara; os três raios convergem no alvo previsto
				for l in lentes:
					var o := (l as Node3D).global_position
					fase.projeteis.disparar_inimigo(o, _mirar(o, 46.0) * 46.0, 8.0, bala)
				Game.sfx.tocar("laser_inimigo", -14.0)
			"rajada":
				_rajada = 3
				_rajada_cd = 0.0
			"leque3":
				var o := global_transform * origem_tiro
				var d := _mirar(o, 48.0)
				for ang in [-0.18, 0.0, 0.18]:
					fase.projeteis.disparar_inimigo(o, d.rotated(Vector3.UP, ang) * 46.0, 10.0, bala)
				Game.sfx.tocar("laser_inimigo", -15.0)
			_:
				var o := global_transform * origem_tiro
				fase.projeteis.disparar_inimigo(o, _mirar(o, 48.0) * 48.0, 10.0, bala)
				Game.sfx.tocar("laser_inimigo", -16.0)

	func _mirar(o: Vector3, vel: float) -> Vector3:
		var fase := inimigo.fase
		var alvo := fase.jogador.global_position
		var t_voo := o.distance_to(alvo) / (vel + fase.velocidade_atual)
		var previsto := alvo + Vector3(fase.jogador.vel.x, fase.jogador.vel.y, -fase.velocidade_atual) * t_voo * 0.9
		return (previsto - o).normalized()

	func _exit_tree() -> void:
		if inimigo == null or inimigo.vivo or mat_estilhaco == null:
			return
		var f := inimigo.fase
		if f != null and f.is_inside_tree() and not f.is_queued_for_deletion():
			ModelosCristalis.estilhacar(f, global_position + inimigo.centro, mat_estilhaco, tam_estilhaco, 14, -6.0)


static func _prisma() -> Node3D:
	var r := VisInimigo.new()
	r.name = "Prisma"
	r.modo_tiro = "prisma"
	r.mat_estilhaco = mat("inimigo")
	var corpo := pivo(r, Vector3.ZERO, "corpo")
	var luz := luz_nova(Color(1.0, 0.35, 0.7), 4.0)
	encaixar(corpo, "prisma_nucleo", {"cristal": mat("inimigo"), "geo": mat("geo_legiao"), "luz": luz})
	r.luzes.append([luz, luz.albedo_color])
	var orbita := pivo(r, Vector3(0, 0, 0.2), "lentes")
	for k in 3:
		var a := TAU * k / 3.0 + PI * 0.5
		var l := pivo(orbita, Vector3(cos(a), sin(a), 0.0) * 2.1)
		l.rotation = Vector3(0.0, 0.0, a)
		encaixar(l, "prisma_lente", {"cristal": mat("ciano")})
		r.lentes.append(l)
	r.giros.append([orbita, Vector3(0, 0, 1), 1.7])
	r.giros.append([corpo, Vector3(0, 0, 1), -0.45])
	_escala(r, 1.1)
	return r


static func _eco() -> Node3D:
	var r := VisInimigo.new()
	r.name = "Eco"
	r.modo_tiro = "simples"
	r.bala = "bola_azul"
	r.mat_estilhaco = mat("inimigo_ciano")
	r.tam_estilhaco = 0.7
	var luz := luz_nova(Color(0.5, 0.95, 1.0), 5.0)
	encaixar(r, "eco_corpo", {"cristal": mat("inimigo_ciano"), "luz": luz})
	r.luzes.append([luz, luz.albedo_color])
	var ad := pivo(r, Vector3.ZERO, "asa_d")
	encaixar(ad, "eco_asa_d", {"cristal": mat("ciano")})
	var ae := pivo(r, Vector3.ZERO, "asa_e")
	encaixar(ae, "eco_asa_e", {"cristal": mat("ciano")})
	var cauda := pivo(r, Vector3.ZERO, "cauda")
	encaixar(cauda, "eco_cauda", {"cristal": mat("inimigo_ciano")})
	r.set_meta("anim_asas", [[ad, 1.0], [ae, -1.0]])
	r.set_meta("velocidade_asas", 7.0)
	r.set_meta("anim_cauda", cauda)
	r.origem_tiro = Vector3(0, 0.1, -1.2)
	_escala(r, 1.35)
	return r


static func _guardiao() -> Node3D:
	var r := VisInimigo.new()
	r.name = "Guardiao"
	r.modo_tiro = "rajada"
	r.mat_estilhaco = mat("inimigo")
	r.tam_estilhaco = 1.6
	var luz := luz_nova(Color(1.0, 0.15, 0.1), 5.0)
	var corpo := pivo(r, Vector3.ZERO, "corpo")
	encaixar(corpo, "guardiao_corpo", {"cristal": mat("inimigo"), "geo": mat("geo_legiao"), "luz": luz})
	r.luzes.append([luz, luz.albedo_color])
	var pernas: Array = []
	for lado: float in [1.0, -1.0]:
		var nome := "d" if lado > 0.0 else "e"
		var coxa := pivo(r, Vector3(0.62 * lado, 3.1, 0.0), "coxa_" + nome)
		encaixar(coxa, "guardiao_coxa_" + nome, {"cristal": mat("inimigo")})
		var canela := pivo(coxa, Vector3(0.0, -1.5, 0.0), "canela_" + nome)
		encaixar(canela, "guardiao_canela_" + nome, {"cristal": mat("inimigo")})
		pernas.append([coxa, canela, lado])
	r.set_meta("anim_pernas", pernas)
	r.set_meta("centro", Vector3(0, 3.6, 0))
	r.origem_tiro = Vector3(0, 4.7, -1.4)
	_escala(r, 0.9)
	return r


static func _fragmento() -> Node3D:
	var r := VisInimigo.new()
	r.name = "Fragmento"
	r.modo_tiro = "nenhum"
	r.mat_estilhaco = mat("rosa")
	var giro := pivo(r, Vector3.ZERO, "giro")
	var luz := luz_nova(Color(1.0, 0.3, 0.65), 5.0)
	encaixar(giro, "fragmento_corpo", {"cristal": mat("rosa"), "luz": luz})
	r.luzes.append([luz, luz.albedo_color])
	r.giros.append([giro, Vector3(0.3, 1.0, 0.2).normalized(), 1.4])
	r.set_meta("virar", false)
	_escala(r, 1.1)
	return r


static func _lanca() -> Node3D:
	var r := VisInimigo.new()
	r.name = "Lanca"
	r.modo_tiro = "nenhum"
	r.mat_estilhaco = mat("inimigo")
	var giro := pivo(r, Vector3.ZERO, "giro")
	var luz := luz_nova(Color(1.0, 0.35, 0.75), 6.0)
	encaixar(giro, "lanca_corpo", {"cristal": mat("inimigo"), "geo": mat("geo_legiao"), "luz": luz})
	r.luzes.append([luz, luz.albedo_color])
	r.set_meta("anim_rotor_z", giro)
	_escala(r, 1.15)
	return r


static func _cristal() -> Node3D:
	var r := VisInimigo.new()
	r.name = "Cristal"
	r.modo_tiro = "leque3"
	r.mat_estilhaco = mat("rosa")
	var nucleo := pivo(r, Vector3.ZERO, "nucleo")
	encaixar(nucleo, "cristal_nucleo", {"cristal": mat("rosa")})
	var orbita := pivo(r, Vector3.ZERO, "orbita")
	for k in 4:
		var a := TAU * k / 4.0
		var s := pivo(orbita, Vector3(cos(a) * 2.2, sin(a * 2.0) * 0.4, sin(a) * 2.2))
		s.rotation = Vector3(0.3, a, 0.4)
		encaixar(s, "cristal_satelite", {"cristal": mat("violeta")})
	r.giros.append([orbita, Vector3.UP, 1.3])
	r.giros.append([nucleo, Vector3.UP, -0.4])
	r.set_meta("virar", false)
	return r


# =============================================================================
#  PRISÃO — geodo flutuante preso por um grampo da Legião; dentro do casulo
#  de cristal escurecido, dois Cristalinos adultos (ele de mão espalmada
#  contra a parede, ela de braços cruzados e cabeça baixa).
# =============================================================================
static func prisao(tema: String) -> Node3D:
	if tema != "cristal" or not disponivel():
		return null
	var r := VisPrisao.new()
	r.name = "PrisaoCristal"
	var corpo := pivo(r, Vector3.ZERO, "corpo")
	encaixar(corpo, "prisao_base", {"rocha": mat("rocha"), "cristal": mat("violeta")})
	_cristalinos(corpo, mat("corpo"))
	for k in 6:
		var l := pivo(corpo, Vector3.ZERO, "lasca%d" % k)
		encaixar(l, "prisao_lasca%d" % k, {"escuro": mat("escuro")})
	var grampo := pivo(corpo, Vector3.ZERO, "grampo")
	var luz := luz_nova(Color(1.0, 0.12, 0.08), 5.0)
	encaixar(grampo, "prisao_grampo", {"geo": mat("geo_legiao"), "luz": luz})
	r.corpo = corpo
	r.grampo = grampo
	r.luz = luz
	return r


## Os dois Cristalinos (escala de adulto alto: ~2,2 m).
static func _cristalinos(pai: Node3D, m_corpo: Material, m_olhos: Material = null) -> Array:
	if m_olhos == null:
		m_olhos = mat("luz_olhos_presos")
	var a := pivo(pai, Vector3(0.42, -1.05, 0.2), "cristalino_a")
	a.rotation.y = PI - 0.35
	a.scale = Vector3.ONE * 1.2
	encaixar(a, "prisao_cristalino_a", {"corpo": m_corpo, "cristal": mat("ciano"), "luz": m_olhos})
	var b := pivo(pai, Vector3(-0.5, -1.05, -0.15), "cristalino_b")
	b.rotation.y = PI + 0.6
	b.scale = Vector3.ONE * 1.2
	encaixar(b, "prisao_cristalino_b", {"corpo": m_corpo, "cristal": mat("violeta"), "luz": m_olhos})
	return [a, b]


class VisPrisao extends Node3D:
	var corpo: Node3D
	var grampo: Node3D
	var luz: StandardMaterial3D
	var _t := 0.0

	func _ready() -> void:
		_t = randf() * 10.0

	func _physics_process(delta: float) -> void:
		_t += delta
		if corpo:
			corpo.position.y = sin(_t * 0.9) * 0.35
			corpo.rotation.y = sin(_t * 0.23) * 0.25
		if grampo:
			grampo.rotate_y(delta * 0.6)
		if luz:
			# pisca de socorro: dois pulsos curtos
			var f := fmod(_t, 1.6)
			var k := 0.25 + (1.0 if f < 0.12 or (f > 0.3 and f < 0.42) else 0.0) * 1.2
			luz.albedo_color = Color(5.0 * k, 0.6 * k, 0.4 * k)


## A prisão se parte: lascas escuras voam, os Cristalinos se acendem, erguem-se
## e partem para o céu.
static func libertar_cristalinos(fase: Node3D, pos: Vector3) -> void:
	if not disponivel() or fase == null or not fase.is_inside_tree():
		return
	estilhacar(fase, pos + Vector3(0, 1.0, 0), mat("escuro"), 2.2, 26, -12.0)
	estilhacar(fase, pos + Vector3(0, 0.5, 0), mat("violeta"), 1.2, 14, -12.0)
	clarao(fase, pos + Vector3(0, 1.0, 0), 22.0, Color(0.75, 0.6, 1.0, 1.0), 0.8)
	var raiz := Node3D.new()
	fase.add_child(raiz)
	raiz.global_position = pos
	var figs := _cristalinos(raiz, mat("corpo_livre"), mat("luz_branca"))
	for f in figs:
		var n := f as Node3D
		var alvo := n.position + Vector3(0, 3.5, 0)
		var tw := n.create_tween()
		tw.tween_property(n, "position", alvo, 1.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		tw.tween_property(n, "position", alvo + Vector3(randf_range(-6, 6), 60.0, randf_range(-10, 0)), 2.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var tw2 := raiz.create_tween()
	tw2.tween_interval(3.6)
	tw2.tween_callback(func() -> void:
		if is_instance_valid(raiz) and raiz.is_inside_tree():
			clarao(raiz.get_parent(), raiz.global_position + Vector3(0, 64, 0), 18.0, Color(0.6, 0.9, 1.0, 1.0), 0.7)
	)
	tw2.tween_callback(raiz.queue_free)


# =============================================================================
#  FEIXES, ANÉIS DE LÂMINA E CÓPIAS (ataques e perigos)
# =============================================================================
static func _dist_segmento(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Feixe de luz perigoso. Primeiro um traço fino piscando (aviso), depois o
## feixe pleno que machuca quem estiver nele. Dois modos:
##   fonte != null : nasce da fonte e varre de "de" até "ate" (pontos
##                   relativos ao trilho: x, y sobre a altura do trilho, z)
##   fonte == null : segmento fixo no mundo de p0 a p1 (feixes da Fenda)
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
	var comprimento := 230.0
	var cor := Color(1.0, 1.0, 1.0)
	var arco_iris := 1.0
	var _t := 0.0
	var _cd := 0.0
	var _mi: MeshInstance3D
	var _m: ShaderMaterial

	func _ready() -> void:
		_mi = MeshInstance3D.new()
		_mi.mesh = ModelosCristalis.malha_feixe()
		_m = ModelosCristalis.material_shader("feixe", {"cor": cor, "arco_iris": arco_iris, "intensidade": 0.0, "suave_pontas": 0.01})
		_mi.material_override = _m
		_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mi.extra_cull_margin = 400.0
		add_child(_mi)
		_atualizar(0.0)

	func _physics_process(delta: float) -> void:
		_t += delta
		_cd -= delta
		if fase == null or not is_instance_valid(fase) or (fonte != null and not is_instance_valid(fonte)):
			queue_free()
			return
		_atualizar(delta)

	func _atualizar(_delta: float) -> void:
		var a: Vector3
		var b: Vector3
		if fonte != null:
			a = fonte.global_position
			var k := smoothstep(0.0, 1.0, clampf((_t - t_aviso) / t_ativo, 0.0, 1.0))
			var rel := de.lerp(ate, k)
			var alvo := Vector3(rel.x, fase.altura_trilho + rel.y, fase.trilho.position.z + rel.z)
			b = a + (alvo - a).normalized() * comprimento
		else:
			a = p0
			b = p1
		var d := b - a
		var comp := maxf(d.length(), 0.01)
		global_position = a
		global_basis = Modelos.basis_y(d / comp)
		var fim := t_aviso + t_ativo
		var w := 0.0
		var inten := 0.0
		if _t < t_aviso:
			w = 0.45
			inten = 0.9 + 0.6 * sin(_t * 45.0)
		elif _t < fim:
			var entra := clampf((_t - t_aviso) / 0.12, 0.0, 1.0)
			w = largura * (0.35 + 0.65 * entra) * (1.0 + 0.08 * sin(_t * 31.0))
			inten = 3.2
			var jog := fase.jogador
			if jog.vivo and _cd <= 0.0 and ModelosCristalis._dist_segmento(jog.global_position, a, b) < largura * 0.5 + 0.8:
				jog.receber_dano(dano)
				_cd = 0.55
				Efeitos.faisca(fase, jog.global_position, Color(0.9, 0.8, 1.0))
		elif _t < fim + 0.3:
			var s := 1.0 - (_t - fim) / 0.3
			w = largura * s
			inten = 3.2 * s
		else:
			queue_free()
			return
		_mi.scale = Vector3(w, comp, w)
		_m.set_shader_parameter("intensidade", inten)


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


static func feixe_fixo(fase: FaseBase, p0: Vector3, p1: Vector3, cor: Color, t_aviso: float, t_ativo: float, largura: float = 3.0) -> Feixe:
	var f := Feixe.new()
	f.fase = fase
	f.p0 = p0
	f.p1 = p1
	f.cor = cor
	f.t_aviso = t_aviso
	f.t_ativo = t_ativo
	f.largura = largura
	fase.add_child(f)
	return f


## Feixe decorativo permanente (pontes de luz, raios que se partem em cores).
static func feixe_decorativo(pai: Node3D, a: Vector3, b: Vector3, largura: float, cor: Color, intensidade: float = 1.5, arco_iris: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malha_feixe()
	var chave := "feixe|%s|%.2f|%.2f" % [cor.to_html(), intensidade, arco_iris]
	if not _mats.has(chave):
		_mats[chave] = material_shader("feixe", {"cor": cor, "intensidade": intensidade, "arco_iris": arco_iris, "velocidade": 0.6})
	mi.material_override = _mats[chave]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	var d := b - a
	mi.position = a
	mi.basis = Modelos.basis_y(d.normalized()) * Basis.from_scale(Vector3(largura, d.length(), largura))
	return mi


## Anel de lâminas: o Arquiteto arremessa uma cópia do seu anel orbital, que
## cresce vindo na direção do jogador. Passe pelo meio (ou por fora)!
class AnelLamina extends Node3D:
	var fase: FaseBase
	var rel := Vector3(0, 0, -90)
	var vel_rel := 36.0
	var raio := 2.0
	var raio_final := 13.0
	var _passou := false
	var _vis: Node3D

	func _ready() -> void:
		_vis = Node3D.new()
		_vis.rotation.x = PI * 0.5
		add_child(_vis)
		ModelosCristalis.encaixar(_vis, "arq_anel0", {"geo": ModelosCristalis.mat("geo_arq"), "luz": ModelosCristalis.mat("luz_rosa"), "cristal": ModelosCristalis.mat("rosa")})
		_pos()

	func _pos() -> void:
		global_position = Vector3(rel.x, fase.altura_trilho + rel.y, fase.trilho.position.z + rel.z)
		_vis.scale = Vector3.ONE * raio / 9.0

	func _physics_process(delta: float) -> void:
		if fase == null or not is_instance_valid(fase):
			queue_free()
			return
		rel.z += vel_rel * delta
		raio = lerpf(raio, raio_final, 1.0 - exp(-1.1 * delta))
		_vis.rotate_object_local(Vector3.UP, delta * 2.6)
		_pos()
		var jog := fase.jogador
		if not _passou and global_position.z >= jog.global_position.z:
			_passou = true
			var d := Vector2(jog.global_position.x - global_position.x, jog.global_position.y - global_position.y).length()
			if absf(d - raio) < 2.3 and jog.vivo:
				jog.receber_dano(18.0)
				Efeitos.faisca(fase, jog.global_position, Color(1.0, 0.5, 0.8))
			else:
				Game.sfx.tocar("tink", -10.0)
		if rel.z > 30.0:
			queue_free()


## Cópia de cristal do Arquiteto: aparece, dispara dois leques e se estilhaça.
class CopiaArquiteto extends Node3D:
	var chefe: Chefe
	var _t := 0.0
	var _tiros := 0
	var _m: ShaderMaterial

	func _ready() -> void:
		_m = ModelosCristalis.material_shader("cristal_translucido", {"cor_funda": Color(0.3, 0.3, 0.5), "cor_clara": Color(0.85, 0.9, 1.0),
			"cor_brilho": Color(0.6, 0.8, 1.0), "brilho_interno": 1.4, "dispersao": 1.3, "aresta": 2.2, "alfa": 0.0})
		var ms := {"cristal": _m, "geo": _m, "luz": _m}
		ModelosCristalis.encaixar(self, "arq_torso", ms)
		var cab := ModelosCristalis.pivo(self, Vector3(0, 8.6, -0.4))
		ModelosCristalis.encaixar(cab, "arq_cabeca", ms)
		for s: float in [1.0, -1.0]:
			var nome := "d" if s > 0.0 else "e"
			var o := ModelosCristalis.pivo(self, Vector3(6.4 * s, 4.6, 0.2))
			ModelosCristalis.encaixar(o, "arq_ombro_" + nome, ms)
			var a := ModelosCristalis.pivo(o, Vector3(1.4 * s, -5.3, 0.0))
			a.rotation.x = -0.5
			ModelosCristalis.encaixar(a, "arq_antebraco_" + nome, ms)

	func _physics_process(delta: float) -> void:
		_t += delta
		_m.set_shader_parameter("alfa", clampf(_t / 0.6, 0.0, 1.0) * 0.32)
		if chefe == null or not is_instance_valid(chefe) or chefe.morto:
			queue_free()
			return
		var fase := chefe.fase
		if _tiros < 2 and _t > 1.0 + _tiros * 1.1:
			_tiros += 1
			var o := global_position + Vector3(0, 2.5, 4.0)
			var frente := (fase.jogador.global_position - o).normalized()
			for i in 7:
				var ang := deg_to_rad(-30.0 + 60.0 * i / 6.0)
				fase.projeteis.disparar_inimigo(o, frente.rotated(Vector3.UP, ang) * 36.0, 10.0, "bola_azul")
			Game.sfx.tocar("laser_inimigo", -8.0)
		if _t > 3.4:
			ModelosCristalis.estilhacar(fase, global_position + Vector3(0, 3, 0), ModelosCristalis.mat("branco"), 2.6, 30, -4.0)
			ModelosCristalis.clarao(fase, global_position + Vector3(0, 3, 0), 30.0, Color(0.7, 0.8, 1.0, 1.0), 0.6)
			Game.sfx.tocar("tink", -2.0)
			queue_free()


# =============================================================================
#  CHEFES
# =============================================================================
const CHEFES := {
	"arquiteto": {
		"ataques": ["feixe_prismatico", "leque", "aneis_lamina", "rajada", "copias", "espiral", "guardioes", "feixe_prismatico", "anel", "aneis_lamina"],
		"lacaio": ["eco", "prisma"], "bala": "bola_roxa",
		"offset": Vector3(0, 0, -104), "entrada": Vector3(0, 80, -140), "escala": 1.3, "investida": 34.0,
		"corpo": [[4.6, Vector3(0, 3.0, 1.8)], [2.2, Vector3(0, 9.4, 0.6)], [3.0, Vector3(0, -3.5, 1.2)]],
	},
	"hidra_cristal": {
		"ataques": ["sopro_leque", "sopro_feixe", "estilhacos", "lacaios", "sopro_leque", "anel", "sopro_feixe", "estilhacos", "investida", "espiral"],
		"lacaio": ["eco", "prisma"], "bala": "bola_roxa",
		"offset": Vector3(0, -2, -94), "entrada": Vector3(0, -70, -150), "escala": 1.25, "investida": 26.0,
		"corpo": [[5.6, Vector3(0, 0.5, 2.6)]],
	},
}


static func chefe(tipo: String) -> Node3D:
	if not disponivel():
		return null
	match tipo:
		"arquiteto":
			return _arquiteto()
		"hidra_cristal":
			return _hidra()
	return null


static func _escudo(pai: Node3D, pos: Vector3, raio: float, cor: Color) -> MeshInstance3D:
	var e := MeshInstance3D.new()
	e.mesh = malha_redoma(1)
	e.material_override = Shaders.material("escudo", {"cor": cor})
	e.position = pos
	e.scale = Vector3.ONE * raio
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(e)
	return e


static func _mat_nucleo() -> ShaderMaterial:
	return material_shader("cristal", {"cor_funda": Color(0.3, 0.3, 0.45), "cor_clara": Color(1.0, 1.0, 1.0), "cor_brilho": Color(0.9, 0.85, 1.0),
		"brilho_interno": 2.2, "dispersao": 2.2, "aresta": 2.4, "canto": 0.7, "freq_canto": 0.8})


# ---------------------------------------------------------------- O ARQUITETO
static func _arquiteto() -> Node3D:
	var r := VisArquiteto.new()
	r.name = "Arquiteto"
	var m_cr := mat("branco")
	var m_geo := mat("geo_arq")
	r.luz = luz_nova(Color(0.75, 0.85, 1.0), 4.5)
	r.luz_olhos = luz_nova(Color(1.0, 0.95, 0.85), 7.0)
	r.mat_nucleo = _mat_nucleo()
	var ms := {"cristal": m_cr, "geo": m_geo, "luz": r.luz}
	var corpo := pivo(r, Vector3.ZERO, "corpo")
	r.corpo = corpo
	encaixar(corpo, "arq_torso", ms)
	var cauda := pivo(corpo, Vector3(0, -8.0, 0.4), "cauda")
	encaixar(cauda, "arq_cauda", {"cristal": m_cr})
	r.cauda = cauda
	var nuc := pivo(corpo, Vector3(0, 2.3, -3.05), "nucleo")
	encaixar(nuc, "arq_nucleo", {"cristal": r.mat_nucleo})
	r.nucleo = nuc
	var cab := pivo(corpo, Vector3(0, 8.6, -0.4), "cabeca")
	encaixar(cab, "arq_cabeca", {"cristal": m_cr, "geo": m_geo, "luz": r.luz_olhos})
	r.cabeca = cab
	var fracos: Array = []
	for s: float in [1.0, -1.0]:
		var nome := "d" if s > 0.0 else "e"
		var olho := pivo(cab, Vector3(0.32 * s, 0.3, -1.5), "olho_" + nome)
		encaixar(olho, "arq_olho_" + nome, {"luz": r.luz_olhos})
		var alvo := pivo(olho, Vector3(0.3 * s, 0.0, 0.0))
		fracos.append({"no": alvo, "raio": 1.1, "hp": 30.0})
		r.olhos.append(olho)
	var halo := pivo(corpo, Vector3(0, 9.4, 2.4), "halo")
	encaixar(halo, "arq_halo", {"cristal": m_cr, "geo": m_geo, "luz": r.luz})
	r.halo = halo
	for s: float in [1.0, -1.0]:
		var nome := "d" if s > 0.0 else "e"
		var ombro := pivo(corpo, Vector3(6.4 * s, 4.6, 0.2), "ombro_" + nome)
		encaixar(ombro, "arq_ombro_" + nome, ms)
		var ante := pivo(ombro, Vector3(1.4 * s, -5.3, 0.0), "antebraco_" + nome)
		encaixar(ante, "arq_antebraco_" + nome, ms)
		r.bracos.append([ombro, ante, s])
	# anéis orbitais com as gemas-ponto-fraco
	var a0 := TAU * 0.5 / 6.0 + 0.26
	var raios := [9.0, 11.5, 14.0]
	var incl := [Vector3(1.15, 0.0, 0.25), Vector3(0.3, 0.0, -1.05), Vector3(-0.55, 0.4, 0.5)]
	for i in 3:
		var base := pivo(r, Vector3(0, 2.3, 0.6), "anel_base%d" % i)
		base.rotation = incl[i]
		var anel := pivo(base, Vector3.ZERO, "anel%d" % i)
		anel.rotation.y = i * 2.1
		encaixar(anel, "arq_anel%d" % i, {"geo": m_geo, "luz": r.luz, "cristal": m_cr})
		var rr: float = raios[i]
		var gp := pivo(anel, Vector3(cos(a0) * rr, 0.0, sin(a0) * rr), "gema%d" % i)
		gp.basis = Modelos.basis_y(Vector3(cos(a0), 0.0, sin(a0)))
		encaixar(gp, "arq_gema", {"cristal": mat("rosa"), "geo": m_geo})
		fracos.append({"no": gp, "raio": 1.5, "hp": 34.0})
		r.aneis.append([base, anel, 0.45 + i * 0.18, (1.0 if i % 2 == 0 else -1.0)])
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": nuc, "raio": 2.3, "hp": 120.0})
	r.set_meta("escudo", _escudo(corpo, nuc.position + Vector3(0, 0, -0.4), 3.1, Color(0.75, 0.8, 1.0)))
	return r


class VisArquiteto extends Node3D:
	var corpo: Node3D
	var nucleo: Node3D
	var cabeca: Node3D
	var halo: Node3D
	var cauda: Node3D
	var olhos: Array = []
	var bracos: Array = []   # [ombro, antebraço, lado]
	var aneis: Array = []    # [base, anel, vel, sentido]
	var luz: StandardMaterial3D
	var luz_olhos: StandardMaterial3D
	var mat_nucleo: ShaderMaterial
	var _t := 0.0
	var _gesto := 0.0
	var _gesto_tipo := ""
	var _quebrado := false
	var _chefe: Chefe = null

	func animar(c: Chefe, delta: float) -> void:
		_chefe = c
		_t += delta
		var f := 1.8 if c.furioso else 1.0
		if _gesto > 0.0:
			_gesto = maxf(0.0, _gesto - delta)
		for a in aneis:
			(a[1] as Node3D).rotate_object_local(Vector3.UP, float(a[2]) * float(a[3]) * f * delta)
			(a[0] as Node3D).rotate_object_local(Vector3(0.3, 0.0, 1.0).normalized(), 0.08 * f * delta * float(a[3]))
		halo.rotate_object_local(Vector3.FORWARD, delta * 0.25 * f)
		cauda.rotation = Vector3(sin(_t * 0.7) * 0.12, _t * 0.4, cos(_t * 0.5) * 0.1)
		corpo.position.y = sin(_t * 0.9) * 0.35
		# o olhar impassível acompanha o jogador
		if c.fase.jogador.vivo:
			var v := to_local(c.fase.jogador.global_position) - (corpo.position + cabeca.position)
			var yaw := clampf(atan2(-v.x, -v.z), -0.55, 0.55)
			var pitch := clampf(atan2(v.y, Vector2(v.x, v.z).length()), -0.4, 0.3)
			cabeca.rotation = cabeca.rotation.lerp(Vector3(pitch, yaw, 0.0), 1.0 - exp(-2.5 * delta))
		# braços: lâminas em guarda; gestos nos ataques
		var abre := 0.0
		var golpe := 0.0
		if _gesto > 0.0:
			var g := sin((1.0 - _gesto / 1.4) * PI)
			if _gesto_tipo == "abre":
				abre = g
			else:
				golpe = g
		for b in bracos:
			var lado: float = b[2]
			var ombro := b[0] as Node3D
			var ante := b[1] as Node3D
			ombro.rotation = Vector3(sin(_t * 0.8 + lado) * 0.08 - golpe * 0.9 * (1.0 if lado > 0.0 else 0.3), 0.0, lado * (0.12 + abre * 0.75 + sin(_t * 0.6) * 0.04))
			ante.rotation = Vector3(-0.35 - golpe * 0.6 + sin(_t * 1.1 + lado) * 0.06, 0.0, lado * abre * 0.4)
		# núcleo prismático e luzes
		var pulso := 0.5 + 0.5 * sin(_t * (3.2 if c.furioso else 2.0))
		nucleo.scale = Vector3.ONE * (1.0 + pulso * 0.06)
		mat_nucleo.set_shader_parameter("energia_extra", pulso * (1.2 if c.furioso else 0.5))
		var cl := Color(1.0, 0.45, 0.85) if c.furioso else Color(0.75, 0.85, 1.0)
		var k := 4.0 + pulso * 1.5
		luz.albedo_color = Color(cl.r * k, cl.g * k, cl.b * k)
		var ko := 6.0 + 2.0 * sin(_t * 7.0) if c.furioso else 6.0
		luz_olhos.albedo_color = Color(ko, ko * 0.9, ko * 0.8)
		for p in c.partes:
			if (p as ParteChefe).destruida:
				var no := (p as Node3D).get_parent() as Node3D
				if no.visible and no.scale.x < 0.3:
					no.visible = false
					ModelosCristalis.estilhacar(c.fase, no.global_position, ModelosCristalis.mat("rosa"), 1.6, 18, -5.0)

	func ataque(c: Chefe, nome: String) -> void:
		var fase := c.fase
		match nome:
			"feixe_prismatico":
				_gesto = 1.4
				_gesto_tipo = "abre"
				fase.hud.aviso_curto("FEIXE PRISMÁTICO!", UI.COR_PERIGO)
				Game.sfx.tocar("alerta", -8.0, 0.0)
				var py := fase.jogador.position.y
				var lado := -1.0 if randf() < 0.5 else 1.0
				ModelosCristalis.feixe_varredura(fase, nucleo, Vector3(-26.0 * lado, py, 6.0), Vector3(26.0 * lado, py, 6.0), Color(1.0, 1.0, 1.0), 2.4 if not c.furioso else 2.0, 2.6)
				if c.furioso:
					ModelosCristalis.feixe_varredura(fase, nucleo, Vector3(fase.jogador.position.x, 11.0, 6.0), Vector3(fase.jogador.position.x, -10.0, 6.0), Color(1.0, 0.8, 0.95), 2.2, 2.6)
			"aneis_lamina":
				_gesto = 1.4
				_gesto_tipo = "golpe"
				fase.hud.aviso_curto("ANÉIS DE LÂMINA! PASSE PELO CENTRO!", UI.COR_PERIGO)
				var n := 3 if c.furioso else 2
				for i in n:
					var anel := ModelosCristalis.AnelLamina.new()
					anel.fase = fase
					var rel := c.global_position - Vector3(0, fase.altura_trilho, fase.trilho.position.z)
					anel.rel = rel + Vector3(randf_range(-5, 5), randf_range(-2, 3), 8.0 - i * 22.0)
					anel.raio_final = randf_range(10.0, 14.0)
					fase.add_child(anel)
				Game.sfx.tocar("giro", -2.0, 0.0)
			"copias":
				_gesto = 1.4
				_gesto_tipo = "abre"
				fase.hud.aviso_curto("CÓPIAS DE CRISTAL!", UI.COR_DESTAQUE)
				for s in ([-1.0, 1.0] if not c.furioso else [-1.0, 1.0, 0.0]):
					var cp := ModelosCristalis.CopiaArquiteto.new()
					cp.chefe = c
					fase.add_child(cp)
					var off := Vector3(float(s) * 26.0, -2.0 + absf(float(s)) * 2.0, 14.0 if float(s) != 0.0 else -18.0)
					if float(s) == 0.0:
						off.y = 14.0
					cp.global_position = c.global_position + off
					cp.rotation.y = PI
					cp.scale = Vector3.ONE * 0.8
				Game.sfx.tocar("tink", -4.0)
			"guardioes":
				_gesto = 1.4
				_gesto_tipo = "abre"
				fase.hud.aviso_curto("O ARQUITETO CONVOCA SEUS GUARDIÕES!", UI.COR_DESTAQUE)
				for s: float in [-1.0, 1.0]:
					var pos := c.global_position + Vector3(s * 18.0, 4.0, 12.0)
					var e := fase.criar_inimigo("prisma", pos, "onda", {"vel": 8.0, "amp": 3.0})
					e.hp *= 0.8
					ModelosCristalis.clarao(fase, pos, 14.0, Color(1.0, 0.6, 0.9, 1.0), 0.5)
				if c.furioso:
					for s: float in [-1.0, 1.0]:
						var x := s * randf_range(8.0, 14.0)
						var z := fase.trilho.position.z - 120.0
						var e2 := fase.criar_inimigo("guardiao_cristal", Vector3(x, fase.altura_chao(x, z), z), "andador", {"lado": -s})
						e2.hp *= 0.8
			_:
				pass

	func _exit_tree() -> void:
		if _chefe != null and _chefe.morto and not _quebrado:
			_quebrado = true
			var f := _chefe.fase
			if f != null and f.is_inside_tree():
				for i in 5:
					var p := global_position + Vector3(randf_range(-10, 10), randf_range(-6, 14), randf_range(-6, 6))
					ModelosCristalis.estilhacar(f, p, ModelosCristalis.mat("branco"), 3.0, 30, -7.0)
				ModelosCristalis.clarao(f, global_position + Vector3(0, 4, 0), 120.0, Color(1.0, 0.95, 1.0, 1.0), 1.4)


# ---------------------------------------------------------- HIDRA DE CRISTAL
static func _hidra() -> Node3D:
	var r := VisHidra.new()
	r.name = "Hidra"
	r.mat_nucleo = _mat_nucleo()
	var corpo := pivo(r, Vector3.ZERO, "corpo")
	r.corpo = corpo
	encaixar(corpo, "hidra_corpo", {"rocha": mat("rocha_clara"), "cristal": mat("violeta")})
	var cor := pivo(corpo, Vector3(0, -0.3, -4.0), "coracao")
	cor.rotation.y = PI
	encaixar(cor, "hidra_coracao", {"cristal": r.mat_nucleo})
	r.coracao = cor
	var bases := [Vector3(-3.6, 3.0, -2.4), Vector3(0.0, 4.4, -1.6), Vector3(3.6, 3.0, -2.4)]
	# pescoços lançados para a frente (contra o jogador), não para o alto:
	# as três cabeças ficam dentro do alcance da nave (y até ~8 m, x ±10 m)
	var dirs := [Vector3(-0.3, 0.3, -0.9), Vector3(0.0, 0.18, -0.98), Vector3(0.3, 0.3, -0.9)]
	var mats_cab := [mat("violeta"), mat("ciano"), mat("rosa")]
	var luzes := [Color(0.8, 0.5, 1.0), Color(0.4, 0.95, 1.0), Color(1.0, 0.4, 0.7)]
	var fracos: Array = []
	for i in 3:
		var base := pivo(corpo, bases[i], "pescoco%d" % i)
		base.basis = Modelos.basis_y((dirs[i] as Vector3).normalized())
		var pai := base
		var segs: Array = []
		for k in 7:
			var s := pivo(pai, Vector3(0, 0.0 if k == 0 else 2.0, 0))
			encaixar(s, "hidra_vertebra", {"cristal": mats_cab[i], "geo": mat("geo"), "luz": mat("luz_violeta")})
			segs.append(s)
			pai = s
		var cab := pivo(pai, Vector3(0, 2.4, 0), "cabeca%d" % i)
		var vis := pivo(cab, Vector3.ZERO, "cabeca_vis%d" % i)
		var lz := luz_nova(luzes[i], 6.0)
		encaixar(vis, "hidra_cabeca", {"cristal": mats_cab[i], "luz": lz})
		var mand := pivo(vis, Vector3(0, -0.3, 0.6), "mandibula%d" % i)
		encaixar(mand, "hidra_mandibula", {"cristal": mats_cab[i]})
		var boca := pivo(vis, Vector3(0, -0.2, -3.0), "boca%d" % i)
		fracos.append({"no": vis, "raio": 2.2, "hp": 40.0})
		r.pescocos.append({"base": base, "segs": segs, "cab": cab, "vis": vis, "mand": mand, "boca": boca, "luz": lz, "cor": luzes[i], "fase": i * 2.1, "morta": false})
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": cor, "raio": 2.5, "hp": 110.0})
	r.set_meta("escudo", _escudo(corpo, cor.position + Vector3(0, 0, -0.3), 3.3, Color(0.7, 0.55, 1.0)))
	return r


class VisHidra extends Node3D:
	var corpo: Node3D
	var coracao: Node3D
	var mat_nucleo: ShaderMaterial
	var pescocos: Array = []
	var _t := 0.0
	var _boca := [0.0, 0.0, 0.0]
	var _chefe: Chefe = null
	var _quebrado := false

	func animar(c: Chefe, delta: float) -> void:
		_chefe = c
		_t += delta
		var f := 1.6 if c.furioso else 1.0
		corpo.rotation = Vector3(sin(_t * 0.5) * 0.04, sin(_t * 0.35) * 0.08, 0.0)
		for i in pescocos.size():
			var p: Dictionary = pescocos[i]
			_boca[i] = maxf(0.0, float(_boca[i]) - delta)
			var parte := c.partes[i] if i < c.partes.size() else null
			if parte != null and parte.destruida and not bool(p["morta"]):
				p["morta"] = true
				var vis := p["vis"] as Node3D
				ModelosCristalis.estilhacar(c.fase, vis.global_position, ModelosCristalis.mat("violeta"), 2.0, 26, -8.0)
				ModelosCristalis.clarao(c.fase, vis.global_position, 26.0, p["cor"], 0.7)
				vis.visible = false
			var morta := bool(p["morta"])
			var ph := float(p["fase"])
			var k := 0
			for s in p["segs"]:
				var no := s as Node3D
				if morta:
					# pescoço sem cabeça: pende, sem força
					no.rotation = no.rotation.lerp(Vector3(0.32 + sin(_t * 0.6 + k) * 0.03, 0.0, 0.05 * sin(ph)), 1.0 - exp(-1.5 * delta))
				else:
					no.rotation = Vector3(sin(_t * 1.3 * f - k * 0.55 + ph) * 0.11 - 0.05, sin(_t * 0.7 + ph + k * 0.3) * 0.06, cos(_t * 1.1 * f - k * 0.5 + ph) * 0.1)
				k += 1
			if morta:
				continue
			var cab := p["cab"] as Node3D
			if c.fase.jogador.vivo:
				var alvo := c.fase.jogador.global_position
				var dir := (alvo - cab.global_position).normalized()
				if absf(dir.y) < 0.97:
					var q_alvo := Basis.looking_at(dir, Vector3.UP).get_rotation_quaternion()
					var q := cab.global_basis.get_rotation_quaternion().slerp(q_alvo, 1.0 - exp(-3.0 * delta))
					var esc := (cab.get_parent() as Node3D).global_basis.get_scale().x
					cab.global_basis = Basis(q).scaled(Vector3.ONE * esc)
			var ab := 0.12 + sin(_t * 1.7 + ph) * 0.06 + float(_boca[i]) * 0.55
			(p["mand"] as Node3D).rotation.x = ab
			var cl: Color = p["cor"]
			var kk := 5.0 + 2.0 * sin(_t * 3.0 + ph) + float(_boca[i]) * 6.0
			(p["luz"] as StandardMaterial3D).albedo_color = Color(cl.r * kk, cl.g * kk, cl.b * kk)
		var pulso := 0.5 + 0.5 * sin(_t * (3.0 if c.furioso else 1.8))
		coracao.scale = Vector3.ONE * (1.0 + pulso * 0.07)
		mat_nucleo.set_shader_parameter("energia_extra", pulso * (1.3 if c.furioso else 0.4))

	func _cabeca_viva(i: int) -> bool:
		return i < pescocos.size() and not bool(pescocos[i]["morta"])

	func ataque(c: Chefe, nome: String) -> void:
		var fase := c.fase
		var i := {"sopro_leque": 0, "sopro_feixe": 1, "estilhacos": 2}.get(nome, -1) as int
		if i < 0:
			return
		if not _cabeca_viva(i):
			# cabeça perdida: o coração responde com um anel de cristais
			var o := coracao.global_position
			var frente := (fase.jogador.global_position - o).normalized()
			var lado := frente.cross(Vector3.UP).normalized()
			var cima := lado.cross(frente).normalized()
			var n := 18 if c.furioso else 14
			for j in n:
				var a := TAU * j / n
				fase.projeteis.disparar_inimigo(o, (frente + (lado * cos(a) + cima * sin(a)) * 0.33).normalized() * 30.0, 10.0, "bola_roxa")
			Game.sfx.tocar("laser_inimigo", -6.0)
			return
		_boca[i] = 1.2
		var boca := pescocos[i]["boca"] as Node3D
		var o := boca.global_position
		match nome:
			"sopro_leque":
				var frente := (fase.jogador.global_position - o).normalized()
				var n := 11 if c.furioso else 9
				for fila in (2 if c.furioso else 1):
					var f2 := frente.rotated(frente.cross(Vector3.UP).normalized(), 0.1 * fila)
					for j in n:
						var ang := deg_to_rad(-36.0 + 72.0 * j / float(n - 1))
						fase.projeteis.disparar_inimigo(o, f2.rotated(Vector3.UP, ang) * (38.0 - fila * 4.0), 10.0, "bola_roxa")
				Game.sfx.tocar("laser_inimigo", -5.0)
			"sopro_feixe":
				fase.hud.aviso_curto("SOPRO PRISMÁTICO!", UI.COR_PERIGO)
				Game.sfx.tocar("alerta", -8.0, 0.0)
				var jp := fase.jogador.position
				var lado := -1.0 if randf() < 0.5 else 1.0
				ModelosCristalis.feixe_varredura(fase, boca, Vector3(-24.0 * lado, jp.y - 4.0, 4.0), Vector3(24.0 * lado, jp.y + 4.0, 4.0), Color(0.6, 0.95, 1.0), 2.2, 2.4)
			"estilhacos":
				var frente := (fase.jogador.global_position - o).normalized()
				for v in (4 if c.furioso else 3):
					for j in 5:
						var d := frente.rotated(Vector3.UP, randf_range(-0.35, 0.35)).rotated(frente.cross(Vector3.UP).normalized(), randf_range(-0.2, 0.25))
						fase.projeteis.disparar_inimigo(o + d * float(v) * 3.0, d * (34.0 + v * 6.0), 9.0, "bola_azul")
				var e := fase.criar_inimigo("lanca_cristal", o + Vector3(0, 0, 6), "kamikaze", {})
				e.hp *= 0.7
				Game.sfx.tocar("laser_inimigo", -5.0)

	func _exit_tree() -> void:
		if _chefe != null and _chefe.morto and not _quebrado:
			_quebrado = true
			var f := _chefe.fase
			if f != null and f.is_inside_tree():
				for j in 4:
					var p := global_position + Vector3(randf_range(-8, 8), randf_range(-5, 8), randf_range(-6, 6))
					ModelosCristalis.estilhacar(f, p, ModelosCristalis.mat("violeta"), 3.0, 30, -7.0)
				ModelosCristalis.clarao(f, global_position, 90.0, Color(0.85, 0.7, 1.0, 1.0), 1.2)


# =============================================================================
#  GUERRA INTERGALÁCTICA — TEG x ARMADA SUPREMA ao fundo
# =============================================================================
const TAMANHO_NAVE := {"teg_fragata": 95.0, "teg_caca": 18.0, "armada_cruzador": 210.0, "armada_caca": 20.0}


## Nave da guerra: o modelo oficial (módulo de naves, se existir) ou a
## silhueta esculpida aqui. Sempre normalizada para o tamanho da classe.
static func nave_guerra(tipo: String) -> Node3D:
	var n: Variant = Modelos.do_modulo("criar", tipo)
	var no: Node3D
	if n is Node3D:
		no = n
		Modelos.desligar_sombras(no)
	else:
		no = _nave_reserva(tipo)
	var caixa := _aabb_local(no, Transform3D.IDENTITY)
	var maior := maxf(caixa.size.z, maxf(caixa.size.x, caixa.size.y))
	var alvo := float(TAMANHO_NAVE.get(tipo, 30.0))
	var raiz := Node3D.new()
	raiz.name = tipo
	raiz.add_child(no)
	if maior > 0.01:
		no.scale *= alvo / maior
	return raiz


static func _aabb_local(no: Node, xf: Transform3D) -> AABB:
	var caixa := AABB()
	var vazio := true
	if no is MeshInstance3D and (no as MeshInstance3D).mesh != null:
		caixa = xf * (no as MeshInstance3D).mesh.get_aabb()
		vazio = false
	for c in no.get_children():
		if c is Node3D:
			var sub := _aabb_local(c, xf * (c as Node3D).transform)
			if sub.size != Vector3.ZERO:
				caixa = sub if vazio else caixa.merge(sub)
				vazio = false
	return caixa


static func _nave_reserva(tipo: String) -> Node3D:
	var r := Node3D.new()
	match tipo:
		"teg_fragata":
			encaixar(r, "guerra_teg_fragata", {"casco": mat("geo_teg"), "luz": mat("luz_teg")})
		"teg_caca":
			encaixar(r, "guerra_teg_caca", {"casco": mat("geo_teg"), "luz": mat("luz_teg")})
		"armada_cruzador":
			encaixar(r, "guerra_armada_cruzador", {"geo": mat("geo_armada"), "cristal": mat("cristal_armada"), "luz": mat("luz_armada")})
		_:
			encaixar(r, "guerra_armada_caca", {"geo": mat("geo_armada"), "cristal": mat("cristal_armada"), "luz": mat("luz_armada")})
	return r


## Destroço cristalizado (casco partido tomado por cristais).
static func destroco(v: int) -> Node3D:
	var r := Node3D.new()
	encaixar(r, "destroco_v%d" % (v % 2), {"geo": mat("geo_legiao"), "cristal": mat("violeta")})
	return r


## A batalha acompanha o trilho, bem acima e dos lados: a frota da TEG
## (fragatas e caças) contra a Armada Suprema (cruzadores e caças).
## intensidade 0..1 controla feixes, explosões e naves abatidas.
class Batalha extends Node3D:
	var fase: FaseBase
	var intensidade := 0.4
	var espaco := false
	var ceu: ShaderMaterial = null
	var _naves: Array = []
	var _t := 0.0
	var _cd_feixe := 1.0
	var _cd_baixa := 8.0
	var _clarao := 0.0
	var _dir_clarao := Vector3.UP
	var _efeitos: Node3D
	var _mat_rastro: StandardMaterial3D

	func _ready() -> void:
		_efeitos = Node3D.new()
		add_child(_efeitos)
		_mat_rastro = ModelosCristalis.mat_clarao(Color(1.0, 0.55, 0.25, 0.9))
		var y0 := -120.0 if espaco else 80.0
		for i in 3:
			_nova("teg_fragata", "teg", Vector3(randf_range(-430, -250), randf_range(y0 + 20.0, 230), -380.0 - i * 330.0 - randf_range(0, 120)))
		for i in 2:
			_nova("armada_cruzador", "armada", Vector3(randf_range(320, 520), randf_range(y0 + 40.0, 260), -560.0 - i * 480.0))
		for i in 6:
			_nova("teg_caca", "teg", _pos_caca())
			_nova("armada_caca", "armada", _pos_caca())
		_atualizar(0.0)

	func _pos_caca() -> Vector3:
		var y0 := -100.0 if espaco else 70.0
		return Vector3(randf_range(-240, 240), randf_range(y0, 210), randf_range(-280, -800))

	func _nova(tipo: String, lado: String, base: Vector3) -> void:
		var no := ModelosCristalis.nave_guerra(tipo)
		add_child(no)
		var caca := tipo.ends_with("caca")
		var d := {"no": no, "tipo": tipo, "lado": lado, "base": base, "caca": caca, "fase": randf() * TAU,
			"raio": randf_range(35.0, 80.0), "vel": randf_range(0.45, 0.8) * (1.0 if randf() < 0.5 else -1.0),
			"estado": "ok", "t": 0.0, "v": Vector3.ZERO, "giro": Vector3.ZERO}
		# brilho dos motores (legível de longe)
		var cor := Color(0.45, 0.8, 1.0, 1.0) if lado == "teg" else Color(1.0, 0.2, 0.3, 1.0)
		var tam := float(ModelosCristalis.TAMANHO_NAVE.get(tipo, 30.0))
		var g := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE * tam * (0.55 if caca else 0.32)
		g.mesh = q
		g.material_override = ModelosCristalis.mat_clarao(cor)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.position = Vector3(0, 0, tam * 0.5)
		no.add_child(g)
		_naves.append(d)

	func _physics_process(delta: float) -> void:
		_atualizar(delta)

	func _atualizar(delta: float) -> void:
		if fase == null or not is_instance_valid(fase):
			return
		_t += delta
		global_position = Vector3(0, fase.altura_trilho, fase.trilho.position.z)
		for d in _naves:
			var no := d["no"] as Node3D
			var base: Vector3 = d["base"]
			var ph := float(d["fase"])
			match str(d["estado"]):
				"ok":
					if bool(d["caca"]):
						var a := _t * float(d["vel"]) + ph
						var rr := float(d["raio"])
						var p := base + Vector3(cos(a) * rr, sin(a * 1.7) * rr * 0.3, sin(a) * rr * 0.6)
						var p2 := base + Vector3(cos(a + 0.05) * rr, sin((a + 0.05) * 1.7) * rr * 0.3, sin(a + 0.05) * rr * 0.6)
						no.position = p
						var dir := (p2 - p).normalized() * signf(float(d["vel"]))
						if dir.length() > 0.5:
							no.basis = Basis.looking_at(dir + Vector3(0, 0, -0.3), Vector3.UP).orthonormalized()
					else:
						no.position = base + Vector3(sin(_t * 0.11 + ph) * 18.0, sin(_t * 0.17 + ph) * 8.0, 0.0)
						var yaw := 0.18 if str(d["lado"]) == "teg" else -0.25
						no.rotation = Vector3(sin(_t * 0.2 + ph) * 0.03, yaw, sin(_t * 0.13 + ph) * 0.05)
				"caindo":
					d["t"] = float(d["t"]) + delta
					var v: Vector3 = d["v"]
					v += Vector3(0, -3.0 if espaco else -11.0, 0) * delta
					d["v"] = v
					no.position += v * delta
					var gr: Vector3 = d["giro"]
					no.rotate_object_local(gr.normalized(), gr.length() * delta)
					if fmod(float(d["t"]), 0.18) < delta:
						_flash(no.position + Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4)), float(ModelosCristalis.TAMANHO_NAVE.get(str(d["tipo"]), 30.0)) * 0.35, Color(1.0, 0.5, 0.2, 0.9), 0.9)
					if float(d["t"]) > 7.0:
						d["estado"] = "ok"
						d["base"] = _pos_caca() if bool(d["caca"]) else Vector3(base.x, base.y, randf_range(-1300, -900))
						no.basis = Basis.IDENTITY
						no.visible = true
		# feixes cruzando o céu
		if delta > 0.0:
			_cd_feixe -= delta
			if _cd_feixe <= 0.0:
				_cd_feixe = lerpf(1.3, 0.16, intensidade) * randf_range(0.6, 1.4)
				_disparar()
			_cd_baixa -= delta
			if _cd_baixa <= 0.0:
				_cd_baixa = lerpf(16.0, 4.0, intensidade) * randf_range(0.7, 1.3)
				_abater()
		if ceu != null:
			_clarao = maxf(0.0, _clarao - delta * 1.6)
			ceu.set_shader_parameter("clarao", Vector4(_dir_clarao.x, _dir_clarao.y, _dir_clarao.z, _clarao))

	func _vivas(lado: String) -> Array:
		var l: Array = []
		for d in _naves:
			if str(d["lado"]) == lado and str(d["estado"]) == "ok":
				l.append(d)
		return l

	func _disparar() -> void:
		var lado := "teg" if randf() < 0.5 else "armada"
		var a := _vivas(lado)
		var b := _vivas("armada" if lado == "teg" else "teg")
		if a.is_empty() or b.is_empty():
			return
		var de: Dictionary = a[randi() % a.size()]
		var para: Dictionary = b[randi() % b.size()]
		var p0 := (de["no"] as Node3D).position
		var p1 := (para["no"] as Node3D).position + Vector3(randf_range(-6, 6), randf_range(-4, 4), randf_range(-8, 8))
		var cor := Color(0.4, 0.8, 1.0) if lado == "teg" else Color(1.0, 0.18, 0.3)
		var grosso := 3.5 if not bool(de["caca"]) else 1.2
		var f := ModelosCristalis.feixe_decorativo(_efeitos, p0, p1, grosso, cor, 2.4, 0.15)
		var dur := randf_range(0.25, 0.7)
		var tw := f.create_tween()
		tw.tween_property(f, "scale", Vector3(0.05, 1.0, 0.05), dur).set_ease(Tween.EASE_IN)
		tw.tween_callback(f.queue_free)
		_flash(p1, 10.0 + grosso * 6.0, Color(cor.r, cor.g, cor.b, 1.0).lerp(Color.WHITE, 0.4), 0.5)

	func _abater() -> void:
		var todas: Array = []
		for d in _naves:
			if str(d["estado"]) == "ok":
				todas.append(d)
		if todas.size() < 6:
			return
		var d: Dictionary = todas[randi() % todas.size()]
		var no := d["no"] as Node3D
		var tam := float(ModelosCristalis.TAMANHO_NAVE.get(str(d["tipo"]), 30.0))
		d["estado"] = "caindo"
		d["t"] = 0.0
		d["v"] = Vector3(randf_range(-8, 8), randf_range(-2, 4), randf_range(-6, 6))
		d["giro"] = Vector3(randf_range(-0.6, 0.6), randf_range(-0.3, 0.3), randf_range(-0.9, 0.9))
		_flash(no.position, tam * 1.6, Color(1.0, 0.75, 0.4, 1.0), 1.1)
		_flash(no.position, tam * 0.8, Color(1.0, 1.0, 0.9, 1.0), 0.4)
		_clarao = clampf(_clarao + 0.6 + tam / 200.0, 0.0, 1.6)
		_dir_clarao = (no.global_position - fase.camera.global_position).normalized()

	func _flash(pos_local: Vector3, tam: float, cor: Color, dur: float) -> void:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2.ONE
		q.mesh = qm
		var m := ModelosCristalis.mat_clarao(cor)
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.position = pos_local
		q.scale = Vector3.ONE * tam * 0.3
		_efeitos.add_child(q)
		var tw := q.create_tween().set_parallel(true)
		tw.tween_property(q, "scale", Vector3.ONE * tam, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
		tw.tween_property(m, "albedo_color:a", 0.0, dur).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(q.queue_free)


# =============================================================================
#  PORTAL ANTIGO (Cristalis) e OLHOS-VIGIA dos Imperadores (Fenda)
# =============================================================================
static func portal() -> VisPortal:
	var r := VisPortal.new()
	r.name = "Portal"
	r.luz = luz_nova(Color(0.55, 0.75, 1.0), 0.05)
	r.anel = pivo(r, Vector3.ZERO, "anel")
	encaixar(r.anel, "fort_portal", {"geo": mat("geo_arq"), "cristal": mat("colosso"), "luz": r.luz})
	var disco := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 112.0
	disco.mesh = q
	r.membrana = material_shader("portal", {"abre": 0.0})
	disco.material_override = r.membrana
	disco.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(disco)
	return r


class VisPortal extends Node3D:
	var anel: Node3D
	var luz: StandardMaterial3D
	var membrana: ShaderMaterial
	var aceso := 0.0
	var _alvo := 0.0
	var _t := 0.0

	func acender() -> void:
		_alvo = 1.0

	func _process(delta: float) -> void:
		_t += delta
		aceso = move_toward(aceso, _alvo, delta * 0.35)
		var k := 0.05 + aceso * 5.0 * (0.85 + 0.15 * sin(_t * 2.0))
		luz.albedo_color = Color(0.55 * k, 0.75 * k, 1.0 * k)
		membrana.set_shader_parameter("abre", smoothstep(0.25, 1.0, aceso))
		anel.rotate_object_local(Vector3.FORWARD, delta * (0.01 + aceso * 0.06))


static func vigia() -> VisVigia:
	var r := VisVigia.new()
	r.name = "Vigia"
	r.luz = luz_nova(Color(1.0, 0.55, 0.25), 4.0)
	r.moldura = pivo(r, Vector3.ZERO, "moldura")
	encaixar(r.moldura, "vigia_moldura", {"geo": mat("geo_arq"), "cristal": mat("ambar"), "luz": r.luz})
	r.iris = pivo(r.moldura, Vector3(0, 0, -0.6), "iris")
	encaixar(r.iris, "vigia_iris", {"cristal": mat("ambar"), "luz": r.luz})
	return r


## Olho de cristal gigante: os Imperadores Supremos vigiam por esta janela.
## A íris acompanha o jogador; abre() o faz surgir como uma pálpebra.
class VisVigia extends Node3D:
	var moldura: Node3D
	var iris: Node3D
	var luz: StandardMaterial3D
	var alvo: Node3D = null
	var _abre := 0.0
	var _alvo_abre := 0.0
	var _t := 0.0

	func abrir() -> void:
		_alvo_abre = 1.0

	func fechar() -> void:
		_alvo_abre = 0.0

	func _ready() -> void:
		moldura.scale = Vector3(1.0, 0.02, 1.0)

	func _process(delta: float) -> void:
		_t += delta
		_abre = move_toward(_abre, _alvo_abre, delta * 0.6)
		var e := smoothstep(0.0, 1.0, _abre)
		moldura.scale = Vector3(1.0, maxf(e, 0.02), 1.0)
		visible = _abre > 0.0
		var k := (3.0 + 1.5 * sin(_t * 1.7)) * e
		luz.albedo_color = Color(1.0 * k, 0.55 * k, 0.25 * k)
		if alvo != null and is_instance_valid(alvo):
			var v := moldura.to_local(alvo.global_position)
			var yaw := clampf(atan2(-v.x, -v.z) if v.z < 0.0 else atan2(v.x, v.z), -0.5, 0.5)
			var pitch := clampf(atan2(v.y, absf(v.z)), -0.4, 0.4)
			iris.rotation = iris.rotation.lerp(Vector3(pitch, yaw, 0.0), 1.0 - exp(-2.0 * delta))


# =============================================================================
#  VITRINE (--vitrine=hd --script=res://scripts/modelos_cristalis.gd --tipo=vitrine_X)
# =============================================================================
static func _vitrine(nome: String) -> Node3D:
	var r := Node3D.new()
	match nome:
		"prisao":
			r.add_child(prisao("cristal"))
		"cristalinos":
			var a := pivo(r, Vector3(-0.7, 0, 0))
			var figs := _cristalinos(a, mat("corpo"))
			(figs[0] as Node3D).position = Vector3(0, 0, 0)
			(figs[0] as Node3D).rotation.y = 0.15
			(figs[1] as Node3D).position = Vector3(1.6, 0, 0)
			(figs[1] as Node3D).rotation.y = -0.2
		"cristalinos_cru":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.75, 0.75, 0.78)
			m.roughness = 0.55
			var a := pivo(r, Vector3(-0.7, 0, 0))
			var figs := _cristalinos(a, m)
			(figs[0] as Node3D).position = Vector3(0, 0, 0)
			(figs[0] as Node3D).rotation.y = 0.15
			(figs[1] as Node3D).position = Vector3(1.6, 0, 0)
			(figs[1] as Node3D).rotation.y = -0.2
		"arquiteto":
			r.add_child(chefe("arquiteto"))
		"hidra":
			r.add_child(chefe("hidra_cristal"))
		"inimigos":
			var x := 0.0
			for t in ["prisma", "eco", "guardiao_cristal", "fragmento", "lanca_cristal", "cristal"]:
				var e := criar(t)
				r.add_child(e)
				e.position = Vector3(x, 0, 0)
				x += 7.0
		"guerra":
			var x := 0.0
			for t in ["teg_caca", "armada_caca", "teg_fragata", "armada_cruzador"]:
				var n := nave_guerra(t)
				r.add_child(n)
				n.position = Vector3(x, 0, 0)
				n.rotation.y = 0.6
				x += float(TAMANHO_NAVE[t]) * 0.8 + 20.0
		"portal":
			var p := portal()
			r.add_child(p)
			if Game.args.has("aceso"):
				p.acender()
				p.aceso = 1.0
		"vigia":
			var v := vigia()
			r.add_child(v)
			v.abrir()
		"cenario":
			var x := 0.0
			for nm in ["colosso_v0", "aglomerado_v1", "cristal_v2", "pedra_v1", "destroco_v0"]:
				var p := pivo(r, Vector3(x, 0, 0))
				encaixar(p, nm, {})
				p.scale = Vector3.ONE * (6.0 if nm.begins_with("colosso") or nm.begins_with("aglomerado") or nm.begins_with("cristal_") else 1.0)
				x += 7.0
		_:
			r.add_child(criar(nome))
	return r

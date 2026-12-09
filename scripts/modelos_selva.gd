class_name ModelosSelva
extends RefCounted
## =============================================================================
##  GALÁXIA X — VERDÂNIA, o Cânion das Árvores Gigantes: cenário esculpido.
##
##  As malhas vêm de modelos3d/selva.glb, geradas por
##  ferramentas/esculpir/selva.py (dual contouring: quinas vivas; folhas,
##  frondes, pétalas e capim como malhas diretas). Cada nó do glb se chama
##  "<peça>__<campo>" e já está nas coordenadas da peça (base em y = 0).
##
##  Árvores gigantes: 5 variantes (arvore0..4), cada uma com três níveis de
##  detalhe ("arvoreN" perto, "arvoreN_m" meio, "arvoreN_l" longe). Campos:
##  casca (lenho + fungos de prateleira, marcados em COLOR.b) e folha (cards
##  com recorte alfa procedural, em camadas).
##
##  Shaders próprios (constantes deste arquivo):
##    CASCA   casca em placas (oclusão e convexidade gravadas), fibras em
##            relevo por derivada de tela, musgo no alto das saliências e no
##            pé do tronco, liquens; fungos com lamelas acesas por baixo
##    FOLHA   cards de folhas: recorte procedural (leque de folhas lanceoladas,
##            fronde pinada ou folhas largas), dobra da nervura no normal map,
##            luz atravessando (translucidez) e vento por flexão
##    PLANTA  lâminas, pétalas e folhas geométricas (capim, flores, cipós),
##            cor por instância (INSTANCE_CUSTOM), estames acesos
##    PEDRA   rocha partida com estratos, musgo nas faces de cima, liquens
##    AVE     plumagem com brilho iridescente; o bater de asas é feito no
##            vértice, com fase própria por instância de MultiMesh
##
##  criar(tipo) só conhece os tipos "selva_*" (vitrine); devolve null para o
##  resto (os inimigos de Verdânia são do módulo de criaturas).
## =============================================================================

const GLB := "res://modelos3d/selva.glb"
const N_ARVORES := 5
## Altura de referência da copa (base da copa) de cada variante, em metros —
## a mesma do selva.py (ARVORES[i]["copa"]); o obstáculo escala por ela.
const COPA_REF := [40.0, 39.0, 34.0, 31.0, 36.0]
## Raio do tronco na altura de voo (para casar com o colisor do caminho).
const RAIO_REF := [2.45, 2.35, 2.5, 2.3, 2.6]
## Variantes que podem ficar no meio do caminho (fuste limpo até o alto).
const NO_CAMINHO := [0, 1, 2, 3]

static var _mats := {}
static var _shaders := {}
static var _sem_lod := {}


static func hd() -> Dictionary:
	return Modelos.malhas_glb(GLB)


static func tem_glb() -> bool:
	return hd().has("arvore0__casca")


## Malha de um nó do .glb ("arvore0__casca"); null se não existir.
static func malha(nome: String) -> Mesh:
	var h := hd()
	return h[nome] if h.has(nome) else null


## Cards de folha sem os LODs automáticos do importador (a redução de malha
## comeria cards inteiros e furaria a copa): cópia só com a superfície base.
static func malha_cards(nome: String) -> Mesh:
	if _sem_lod.has(nome):
		return _sem_lod[nome]
	var m := malha(nome)
	if m == null:
		return null
	var am := ArrayMesh.new()
	for s in m.get_surface_count():
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(s))
	_sem_lod[nome] = am
	return am


# =============================================================================
#  SHADERS
# =============================================================================
const CASCA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_clara : source_color = vec3(0.40, 0.31, 0.23);
uniform vec3 cor_escura : source_color = vec3(0.10, 0.07, 0.05);
uniform vec3 cor_quina : source_color = vec3(0.58, 0.5, 0.42);
uniform vec3 cor_musgo : source_color = vec3(0.13, 0.29, 0.05);
uniform vec3 cor_musgo2 : source_color = vec3(0.32, 0.42, 0.08);
uniform vec3 cor_liquen : source_color = vec3(0.6, 0.6, 0.5);
uniform float musgo = 0.75;
uniform float liquen = 0.18;
uniform float pe_musgo = 7.0;
uniform float escala = 1.0;
uniform float relevo = 1.0;
uniform vec3 cor_fungo : source_color = vec3(0.55, 0.27, 0.12);
uniform vec3 cor_fungo_borda : source_color = vec3(0.92, 0.78, 0.55);
uniform vec3 cor_lamela : source_color = vec3(0.2, 1.0, 0.78);
uniform float lamela_luz = 2.2;
#RUIDO
varying vec3 p_obj;
varying vec3 n_obj;
varying vec3 n_mundo;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	n_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
// relevo fino: fibras compridas na vertical + grão
float altura(vec3 p) {
	vec3 q = p * escala;
	float f = fbm3(vec3(q.x * 2.2, q.y * 0.45, q.z * 2.2), 3);
	float fibra = 1.0 - abs(ruido3(vec3(q.x * 7.0, q.y * 1.1, q.z * 7.0)) * 2.0 - 1.0);
	float grao = ruido3(q * 19.0);
	return f * 0.55 + fibra * fibra * 0.35 + grao * 0.1;
}
void fragment() {
	float ao = COLOR.r;
	float conv = COLOR.g;
	float fungo = step(0.5, COLOR.b);
	float h = altura(p_obj);
	// normal com o relevo fino (derivadas de tela, sem textura)
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	float amp = 0.06 * relevo * (1.0 - fungo * 0.8) / max(escala, 0.2);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	vec3 nb = normalize(abs(det) * NORMAL - grad * amp);
	NORMAL = normalize(mix(NORMAL, nb, step(1e-12, abs(det))));
	float n = fbm3(p_obj * escala * 0.35, 3);
	float n2 = ruido3(p_obj * escala * 3.1);
	// casca: escura nos sulcos (oclusão), clara e gasta nas placas (convexidade)
	vec3 c = mix(cor_escura, cor_clara, clamp(0.25 + 0.75 * smoothstep(0.05, 0.75, ao) * (0.7 + h * 0.6), 0.0, 1.0));
	c = mix(c, cor_quina, smoothstep(0.62, 0.9, conv) * 0.45 * (0.6 + n2 * 0.6));
	c *= 0.8 + n * 0.4;
	// musgo: faces de cima, pé do tronco e fundo úmido dos sulcos
	float cima = n_mundo.y;
	float pe = pe_musgo > 0.0 ? 1.0 - smoothstep(0.0, pe_musgo, p_obj.y + (n - 0.5) * 4.0) : 0.0;
	float m = smoothstep(0.25, 0.75, cima + (n - 0.5) * 0.9) * 0.85 + pe * 0.7 + (1.0 - ao) * 0.25 * pe;
	m = clamp(m * musgo * smoothstep(0.3, 0.6, n2 + n * 0.6), 0.0, 1.0);
	vec3 cm = mix(cor_musgo, cor_musgo2, smoothstep(0.4, 0.8, ruido3(p_obj * escala * 1.3)));
	c = mix(c, cm * (0.65 + 0.35 * ao), m);
	// liquens claros em manchas nas placas
	float lq = smoothstep(0.66, 0.72, ruido3(p_obj * escala * 4.3 + 4.0) * 0.75 + conv * 0.35) * liquen * (1.0 - m);
	c = mix(c, cor_liquen, lq * 0.7);
	float rug = 0.86 - lq * 0.1 - m * 0.05;
	vec3 emi = vec3(0.0);
	if (fungo > 0.5) {
		// fungo de prateleira: topo ocre com anéis, borda clara, lamelas acesas embaixo
		float aneis = 0.5 + 0.5 * sin(length(p_obj.xz) * 23.0 + p_obj.y * 8.0);
		vec3 topo = mix(cor_fungo * 0.55, cor_fungo, aneis * 0.6 + 0.4) * (0.6 + 0.4 * ao);
		topo = mix(topo, cor_fungo_borda, smoothstep(0.6, 0.85, conv) * 0.7);
		float baixo = smoothstep(0.05, -0.35, n_mundo.y);
		float lam = 0.55 + 0.45 * sin((p_obj.x + p_obj.z) * 61.0);
		c = mix(topo, cor_lamela * 0.25, baixo);
		emi = cor_lamela * lamela_luz * baixo * lam * (0.5 + 0.5 * ao)
				* (0.75 + 0.25 * sin(TIME * 1.3 + p_obj.y * 2.0));
		emi += cor_lamela * 0.35 * smoothstep(0.7, 0.95, conv) * lamela_luz * 0.3;
		rug = 0.55;
	}
	ALBEDO = c;
	ROUGHNESS = rug;
	SPECULAR = 0.35;
	AO = mix(0.2, 1.0, ao);
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = emi;
}
"""

## Cards de folhas: a forma das folhas é desenhada no UV (sem textura).
## UV: base do card em y = 0; UV2 = (semente, tom). COLOR.r = oclusão,
## COLOR.g = flexão ao vento.
const FOLHA := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform vec3 cor_escura : source_color = vec3(0.03, 0.12, 0.03);
uniform vec3 cor_clara : source_color = vec3(0.24, 0.47, 0.08);
uniform vec3 cor_variante : source_color = vec3(0.46, 0.5, 0.07);
uniform vec3 cor_verso : source_color = vec3(0.32, 0.42, 0.22);
uniform vec3 cor_nervura : source_color = vec3(0.6, 0.7, 0.3);
uniform vec3 cor_brilho : source_color = vec3(0.3, 1.0, 0.7);
uniform float brilho = 0.0;
uniform int forma = 0;
uniform float repete = 1.0;
uniform float vento = 1.0;
uniform float translucidez = 0.7;
uniform float variacao = 0.5;
varying float v_ao;
varying float v_flex;
varying vec2 v_sem;
varying vec3 v_base;

void vertex() {
	v_ao = COLOR.r;
	v_flex = COLOR.g;
	v_sem = UV2;
	vec3 base = MODEL_MATRIX[3].xyz;
	v_base = base;
	float fase = base.x * 0.071 + base.z * 0.053 + UV2.x * 6.283;
	float t = TIME;
	vec3 d = vec3(sin(t * 1.3 + fase + VERTEX.y * 0.15), 0.45 * sin(t * 2.2 + fase * 1.7), cos(t * 1.05 + fase * 0.8)) * 0.14;
	d.x += sin(t * 0.42 + base.x * 0.013 + base.z * 0.01) * 0.22;
	VERTEX += d * v_flex * vento;
}

float hsh(float x) {
	return fract(sin(x * 12.9898) * 43758.5453);
}

// leque de folhas lanceoladas saindo da base do card
// devolve x = dentro, y = nervura, z = posição através da folha (-1..1)
vec3 leque(vec2 uv, float s, float largas) {
	vec3 r = vec3(0.0, 0.0, 0.0);
	int nf = largas > 0.5 ? 4 : 7;
	for (int i = 0; i < 7; i++) {
		if (i >= nf) break;
		float fi = float(i);
		float h1 = hsh(s * 17.0 + fi * 3.1);
		float h2 = hsh(s * 29.0 + fi * 7.7);
		float abertura = largas > 0.5 ? 0.5 : 0.3;
		float ang = (fi - float(nf - 1) * 0.5) * abertura + (h1 - 0.5) * 0.3;
		float L = mix(0.62, 0.98, h2) * (1.0 - abs(ang) * 0.25);
		float W = largas > 0.5 ? mix(0.2, 0.26, h1) : mix(0.1, 0.15, h1);
		vec2 dir = vec2(sin(ang), cos(ang));
		vec2 p = uv - vec2(0.5, 0.02);
		float al = dot(p, dir) / L;
		float ac = dot(p, vec2(dir.y, -dir.x)) / L;
		ac -= 0.12 * al * al * sign(ang + 0.0001);
		if (al > 0.0 && al < 1.0) {
			float perfil = largas > 0.5 ? pow(sin(3.14159 * pow(al, 0.62)), 0.7) : pow(sin(3.14159 * pow(al, 0.8)), 0.85);
			float w = W * perfil * (1.0 + 0.09 * sin(al * 48.0 + h2 * 9.0));
			float a = abs(ac);
			if (a < w) {
				float nerv = 1.0 - smoothstep(0.0, 0.014, a);
				float veia = abs(fract(al * 8.0 - a * 11.0) - 0.5);
				nerv = max(nerv, (1.0 - smoothstep(0.0, 0.05, veia)) * 0.45 * step(0.018, a));
				r = vec3(1.0, nerv, ac / max(w, 1e-4));
			}
		}
	}
	return r;
}

// fronde pinada: ráquis no meio, folíolos alternados inclinados para a ponta
vec3 pinada(vec2 uv, float s) {
	float x = uv.x - 0.5;
	float ax = abs(x);
	float y = uv.y;
	if (ax < 0.014 && y < 0.97) return vec3(1.0, 1.0, 0.0);
	float n = 13.0;
	float lado = sign(x);
	float yy = y - ax * 0.75 + (lado > 0.0 ? 0.5 / n : 0.0);
	float k = floor(yy * n);
	float f = fract(yy * n) - 0.5;
	float yc = (k + 0.5) / n;
	float Lp = 0.48 * pow(clamp(sin(3.14159 * clamp(yc, 0.0, 1.0) * 0.98 + 0.06), 0.0, 1.0), 0.8);
	Lp *= 0.85 + 0.3 * hsh(k + s * 13.0);
	float t = ax / max(Lp, 1e-3);
	float w = 0.42 * (1.0 - t * t) * (1.0 + 0.12 * sin(t * 30.0));
	if (t < 1.0 && abs(f) < w && yc > 0.02 && yc < 1.0) {
		float nerv = 1.0 - smoothstep(0.0, 0.08, abs(f));
		return vec3(1.0, nerv * 0.6, f / max(w, 1e-3));
	}
	return vec3(0.0);
}

void fragment() {
	vec2 uv = UV;
	float s = v_sem.x;
	if (repete > 1.0) {
		vec2 g = floor(uv * repete);
		uv = fract(uv * repete);
		s = fract(s + g.x * 0.37 + g.y * 0.61);
	}
	vec3 r = forma == 1 ? pinada(uv, s) : leque(uv, s, forma == 2 ? 1.0 : 0.0);
	ALPHA = r.x;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	float tom = v_sem.y;
	vec3 c = mix(cor_escura, cor_clara, 0.35 + 0.65 * v_ao);
	c = mix(c, cor_variante * (0.4 + 0.6 * v_ao), smoothstep(0.55, 1.0, tom) * variacao);
	c *= 0.85 + 0.3 * hsh(s * 41.0);
	c = mix(c, cor_nervura * (0.4 + 0.6 * v_ao), r.y * 0.35);
	if (!FRONT_FACING) {
		// verso da folha: mais claro e fosco; a normal volumétrica vale dos dois lados
		c = mix(c, cor_verso * (0.35 + 0.65 * v_ao), 0.35);
		NORMAL = -NORMAL;
	}
	// dobra da nervura: cada metade da folha inclinada para um lado
	NORMAL_MAP = normalize(vec3(r.z * 0.45, 0.0, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	ALBEDO = c;
	ROUGHNESS = 0.58;
	SPECULAR = 0.32;
	BACKLIGHT = c * translucidez * (0.5 + 0.5 * v_ao);
	AO = mix(0.35, 1.0, v_ao);
	AO_LIGHT_AFFECT = 0.5;
	EMISSION = cor_brilho * brilho * r.y * v_ao;
}
"""

## Lâminas, pétalas e folhas geométricas. COLOR.r = oclusão, COLOR.g = flexão,
## COLOR.b = 1 nos estames acesos. UV.y = 0 na base, 1 na ponta; UV2.x = 1 nas
## pétalas. INSTANCE_CUSTOM.rgb (MultiMesh com custom data) = cor da pétala.
const PLANTA := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform vec3 cor_base : source_color = vec3(0.08, 0.2, 0.04);
uniform vec3 cor_ponta : source_color = vec3(0.45, 0.58, 0.14);
uniform vec3 cor_verso : source_color = vec3(0.35, 0.45, 0.2);
uniform float usa_instancia = 0.0;
uniform vec3 cor_luz : source_color = vec3(1.0, 0.85, 0.4);
uniform float luz = 0.0;
uniform float vento = 1.0;
uniform float translucidez = 0.6;
uniform float nervuras = 0.4;
varying float v_ao;
varying float v_flex;
varying float v_luz;
varying float v_petala;
varying vec3 v_cor;
void vertex() {
	v_ao = COLOR.r;
	v_flex = COLOR.g;
	v_luz = COLOR.b;
	v_petala = step(0.5, UV2.x) * usa_instancia;
	v_cor = usa_instancia > 0.5 ? INSTANCE_CUSTOM.rgb : vec3(1.0);
	vec3 base = MODEL_MATRIX[3].xyz;
	float fase = base.x * 0.31 + base.z * 0.17;
	float t = TIME;
	VERTEX.x += sin(t * 1.6 + fase + VERTEX.y * 0.8) * 0.1 * v_flex * vento;
	VERTEX.z += cos(t * 1.2 + fase * 1.3) * 0.07 * v_flex * vento;
}
void fragment() {
	float y = UV.y;
	vec3 c = mix(cor_base, cor_ponta, smoothstep(0.0, 1.0, y));
	if (v_petala > 0.5) {
		// pétala: garganta clara com pintas, corpo na cor da instância, ponta escura
		vec3 p = v_cor;
		c = mix(mix(vec3(1.0, 0.95, 0.82), p, smoothstep(0.08, 0.4, y)), p * 0.5, smoothstep(0.72, 1.0, y) * 0.55);
		float pinta = step(0.82, fract(sin(dot(floor(UV * vec2(9.0, 14.0)), vec2(12.9898, 78.233))) * 43758.5453));
		c = mix(c, p * 0.25, pinta * (1.0 - smoothstep(0.15, 0.45, y)) * 0.8);
	}
	float x = UV.x - 0.5;
	float nerv = 1.0 - smoothstep(0.0, 0.03, abs(x));
	float veia = abs(fract(y * 7.0 - abs(x) * 5.0) - 0.5);
	nerv = max(nerv, (1.0 - smoothstep(0.0, 0.06, veia)) * 0.5);
	c *= 1.0 - nerv * nervuras * 0.35;
	if (!FRONT_FACING) {
		c = mix(c, cor_verso * (v_petala > 0.5 ? v_cor : vec3(1.0)), 0.3);
	}
	c *= mix(0.3, 1.0, v_ao);
	ALBEDO = c;
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
	BACKLIGHT = c * translucidez;
	AO = mix(0.3, 1.0, v_ao);
	vec3 emi = cor_luz * luz * v_luz;
	if (v_petala > 0.5) {
		emi += v_cor * luz * 0.06 * smoothstep(0.55, 1.0, y);
	}
	EMISSION = emi;
}
"""

## Rocha partida: faces de fratura com tom próprio, estratos em faixas,
## musgo nas faces viradas para cima, liquens. COLOR.r = oclusão,
## COLOR.g = convexidade.
const PEDRA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_a : source_color = vec3(0.45, 0.41, 0.35);
uniform vec3 cor_b : source_color = vec3(0.2, 0.18, 0.15);
uniform vec3 cor_estrato : source_color = vec3(0.55, 0.45, 0.33);
uniform vec3 cor_musgo : source_color = vec3(0.14, 0.3, 0.06);
uniform vec3 cor_liquen : source_color = vec3(0.6, 0.64, 0.5);
uniform float musgo = 0.8;
uniform float escala = 1.0;
uniform float estratos = 1.0;
#RUIDO
varying vec3 p_obj;
varying vec3 n_mundo;
void vertex() {
	p_obj = VERTEX;
	n_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float ao = COLOR.r;
	float conv = COLOR.g;
	vec3 q = p_obj * escala;
	float n = fbm3(q * 1.3, 4);
	float n2 = ruido3(q * 9.0);
	float faixa = sin(q.y * 7.5 + n * 3.0) * 0.5 + 0.5;
	vec3 c = mix(cor_b, cor_a, smoothstep(0.25, 0.75, n));
	c = mix(c, cor_estrato, smoothstep(0.6, 0.95, faixa) * 0.45 * estratos);
	c *= 0.82 + n2 * 0.25;
	c = mix(c * 0.55, c, smoothstep(0.1, 0.8, ao));
	c = mix(c, c * 1.25 + 0.03, smoothstep(0.62, 0.88, conv) * 0.6);
	float m = smoothstep(0.35, 0.8, n_mundo.y + (n - 0.5) * 0.8) * musgo;
	m *= smoothstep(0.25, 0.55, n + n2 * 0.3);
	c = mix(c, cor_musgo * (0.6 + 0.4 * ao) * (0.8 + n2 * 0.4), m);
	float lq = smoothstep(0.68, 0.74, ruido3(q * 2.3 + 7.0) * 0.8 + conv * 0.3) * (1.0 - m);
	c = mix(c, cor_liquen, lq * 0.55);
	ALBEDO = c;
	ROUGHNESS = 0.9 - lq * 0.1;
	SPECULAR = 0.3;
	AO = mix(0.15, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
}
"""

## Ave planadora. Asas ao longo de ±X (frente = -Z). O vértice bate as asas
## com junta no ombro e no "cotovelo"; fase própria por instância.
const AVE := """
shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;
uniform vec3 cor_dorso : source_color = vec3(0.06, 0.05, 0.06);
uniform vec3 cor_ventre : source_color = vec3(0.55, 0.42, 0.3);
uniform vec3 cor_irid : source_color = vec3(0.1, 0.55, 0.5);
uniform vec3 cor_ponta : source_color = vec3(0.85, 0.25, 0.08);
uniform float ombro = 0.32;
uniform float cotovelo = 1.25;
uniform float bater = 1.0;
varying float v_ao;
varying float v_ponta;
varying vec3 v_n;
vec2 gira(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}
void vertex() {
	v_ao = COLOR.r;
	v_ponta = COLOR.g;
	float fase = float(INSTANCE_ID) * 1.93 + MODEL_MATRIX[3].x * 0.05;
	// alterna batidas e planeio; a ponta da asa atrasa em relação ao ombro
	float plana = smoothstep(-0.3, 0.6, sin(TIME * 0.35 + fase * 0.7));
	float a1 = (0.55 * sin(TIME * 5.2 + fase) + 0.1) * plana * bater + 0.06;
	float a2 = (0.35 * sin(TIME * 5.2 + fase - 0.9)) * plana * bater + 0.04;
	// trabalha no lado +X e espelha (as duas asas sobem juntas)
	float sx = VERTEX.x < 0.0 ? -1.0 : 1.0;
	vec2 p = vec2(VERTEX.x * sx, VERTEX.y);
	vec2 nn = vec2(NORMAL.x * sx, NORMAL.y);
	float w2 = smoothstep(cotovelo - 0.15, cotovelo + 0.15, p.x);
	p = mix(p, gira(p - vec2(cotovelo, 0.0), a2) + vec2(cotovelo, 0.0), w2);
	nn = mix(nn, gira(nn, a2), w2);
	float w1 = smoothstep(ombro - 0.1, ombro + 0.1, p.x);
	p = mix(p, gira(p - vec2(ombro, 0.0), a1) + vec2(ombro, 0.0), w1);
	nn = mix(nn, gira(nn, a1), w1);
	VERTEX.x = p.x * sx;
	VERTEX.y = p.y;
	NORMAL = normalize(vec3(nn.x * sx, nn.y, NORMAL.z));
	v_n = NORMAL;
}
void fragment() {
	float baixo = smoothstep(0.2, -0.6, v_n.y);
	vec3 c = mix(cor_dorso, cor_ventre, baixo * 0.55);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	c += cor_irid * pow(1.0 - nv, 2.0) * 0.5 * (1.0 - baixo);
	c = mix(c, cor_ponta, v_ponta * 0.8);
	c *= mix(0.35, 1.0, v_ao);
	ALBEDO = c;
	ROUGHNESS = 0.5;
	SPECULAR = 0.45;
	AO = mix(0.3, 1.0, v_ao);
}
"""


static func _shader(nome: String) -> Shader:
	if _shaders.has(nome):
		return _shaders[nome]
	var codigo := ""
	match nome:
		"casca":
			codigo = CASCA
		"folha":
			codigo = FOLHA
		"planta":
			codigo = PLANTA
		"pedra":
			codigo = PEDRA
		"ave":
			codigo = AVE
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


## Folhagem de cada variante: [forma, escura, clara, variante (tom), brilho].
const FOLHAGEM := [
	[0, Color(0.03, 0.13, 0.03), Color(0.22, 0.46, 0.07), Color(0.5, 0.52, 0.06), 0.0],
	[2, Color(0.02, 0.11, 0.05), Color(0.13, 0.4, 0.15), Color(0.05, 0.42, 0.38), 0.25],
	[0, Color(0.04, 0.12, 0.02), Color(0.3, 0.45, 0.06), Color(0.62, 0.36, 0.05), 0.0],
	[1, Color(0.02, 0.1, 0.04), Color(0.16, 0.42, 0.1), Color(0.3, 0.5, 0.12), 0.0],
	[2, Color(0.03, 0.12, 0.03), Color(0.2, 0.44, 0.09), Color(0.45, 0.2, 0.32), 0.15],
]
const CASCAS := [
	[Color(0.4, 0.31, 0.23), Color(0.1, 0.07, 0.05)],
	[Color(0.36, 0.33, 0.28), Color(0.09, 0.08, 0.07)],
	[Color(0.45, 0.34, 0.25), Color(0.12, 0.07, 0.05)],
	[Color(0.33, 0.27, 0.22), Color(0.08, 0.06, 0.05)],
	[Color(0.38, 0.35, 0.27), Color(0.1, 0.09, 0.06)],
]


## Materiais nomeados (criados uma vez e reutilizados por todas as instâncias).
static func material(nome: String) -> Material:
	if _mats.has(nome):
		return _mats[nome]
	var m: Material = null
	if nome.begins_with("casca_arvore"):
		# "casca_arvoreN" (perto) ou "casca_arvoreN_lod" (sem relevo fino)
		var i := int(nome.substr(12, 1))
		var cc: Array = CASCAS[i]
		m = shader_mat("casca", {"cor_clara": cc[0], "cor_escura": cc[1], "relevo": 0.0 if nome.ends_with("_lod") else 1.0})
	elif nome.begins_with("folha_arvore"):
		# "folha_arvoreN", "folha_arvoreN_m", "folha_arvoreN_l"
		var i := int(nome.substr(12, 1))
		var f: Array = FOLHAGEM[i]
		var rep := 1.0
		if nome.ends_with("_m"):
			rep = 2.0
		elif nome.ends_with("_l"):
			rep = 3.0
		m = shader_mat("folha", {"forma": f[0], "cor_escura": f[1], "cor_clara": f[2], "cor_variante": f[3],
				"brilho": f[4], "repete": rep})
	else:
		match nome:
			"casca_tronco":
				m = shader_mat("casca", {"cor_clara": Color(0.36, 0.28, 0.2), "cor_escura": Color(0.08, 0.06, 0.04),
						"musgo": 1.0, "pe_musgo": 0.0, "liquen": 0.06})
			"cipo":
				m = shader_mat("casca", {"cor_clara": Color(0.3, 0.3, 0.14), "cor_escura": Color(0.08, 0.1, 0.04),
						"musgo": 0.4, "liquen": 0.0, "escala": 2.5, "relevo": 0.6, "pe_musgo": 0.0})
			"folha_cipo":
				m = shader_mat("planta", {"cor_base": Color(0.05, 0.2, 0.04), "cor_ponta": Color(0.22, 0.5, 0.1),
						"vento": 0.6})
			"capim":
				m = shader_mat("planta", {"cor_base": Color(0.1, 0.17, 0.04), "cor_ponta": Color(0.55, 0.6, 0.2),
						"nervuras": 0.15})
			"flor":
				m = shader_mat("planta", {"cor_base": Color(0.08, 0.22, 0.05), "cor_ponta": Color(0.25, 0.45, 0.1),
						"usa_instancia": 1.0, "luz": 2.4, "cor_luz": Color(1.0, 0.85, 0.45), "vento": 0.5})
			"caule":
				m = shader_mat("planta", {"cor_base": Color(0.06, 0.16, 0.04), "cor_ponta": Color(0.2, 0.4, 0.1),
						"vento": 0.5})
			"samambaia":
				m = shader_mat("folha", {"forma": 1, "cor_escura": Color(0.02, 0.1, 0.02), "cor_clara": Color(0.2, 0.46, 0.08),
						"cor_variante": Color(0.42, 0.5, 0.1), "vento": 0.6})
			"pedra":
				m = shader_mat("pedra", {})
			"penhasco":
				m = shader_mat("pedra", {"escala": 0.25, "cor_a": Color(0.5, 0.45, 0.38), "cor_b": Color(0.22, 0.2, 0.17),
						"musgo": 0.9})
			"ave":
				m = shader_mat("ave", {})
			"metal":
				m = Modelos.shader_mat("casco", {"cor": Color(0.42, 0.4, 0.36), "cor_ventre": Color(0.3, 0.29, 0.27),
						"cor_metal": Color(0.7, 0.7, 0.72), "metal": 0.7, "rugos": 0.42, "desgaste": 1.0, "sujeira": 0.85,
						"paineis": 0.5, "escala_painel": 2.0, "variacao": 0.08})
			"escuro":
				m = Modelos.shader_mat("casco", {"cor": Color(0.08, 0.085, 0.09), "cor_ventre": Color(0.06, 0.06, 0.065),
						"cor_metal": Color(0.5, 0.5, 0.52), "metal": 0.6, "rugos": 0.45, "desgaste": 0.7, "sujeira": 0.6,
						"paineis": 0.35, "escala_painel": 3.0})
			"faixa":
				m = Modelos.shader_mat("casco", {"cor": Color(0.95, 0.6, 0.04), "cor_ventre": Color(0.8, 0.5, 0.04),
						"cor_metal": Color(0.55, 0.55, 0.55), "metal": 0.3, "rugos": 0.5, "desgaste": 1.3, "sujeira": 0.8,
						"paineis": 0.0})
			"luz":
				m = Modelos.brilho(Color(1.0, 0.16, 0.08), 6.0)
			"luz_ambar":
				m = Modelos.brilho(Color(1.0, 0.62, 0.15), 4.0)
			"cabo":
				m = Modelos.mat(Color(0.05, 0.05, 0.055), 0.4, 0.6)
			_:
				m = shader_mat("casca", {})
	_mats[nome] = m
	return m


# =============================================================================
#  MONTAGEM
# =============================================================================
## Uma instância de malha do .glb com material e sombra.
static func peca(pai: Node3D, no: String, mat: Material, sombra: bool = false, cards: bool = false) -> MeshInstance3D:
	var ms: Mesh = malha_cards(no) if cards else malha(no)
	if ms == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = ms
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = no
	pai.add_child(mi)
	return mi


## Árvore gigante montada (obstáculo do caminho e vitrine). Perto: detalhe
## total; a partir de "troca" metros, o nível do meio (visibility_range).
static func arvore(variante: int, sombra: bool = true, troca: float = 170.0) -> Node3D:
	var r := Node3D.new()
	var v := clampi(variante, 0, N_ARVORES - 1)
	var base := "arvore%d" % v
	for nivel in ["", "_m"]:
		var c := peca(r, base + nivel + "__casca", material("casca_" + base + ("_lod" if nivel != "" else "")), sombra)
		var f := peca(r, base + nivel + "__folha", material("folha_" + base + nivel), sombra, true)
		for mi in [c, f]:
			if mi == null:
				continue
			if nivel == "":
				mi.visibility_range_end = troca
				mi.visibility_range_end_margin = 12.0
			else:
				mi.visibility_range_begin = troca
				mi.visibility_range_begin_margin = 12.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	return r


## Torre de mineração treliçada da Legião: base com sapatas e tubo de
## perfuração, módulos de treliça de 4 m empilhados até "alt" e a casa de
## máquinas no topo (antena, dutos, faixas de alerta). Estais em catenária
## do topo até as âncoras no chão e a luz de alerta que pisca.
const TORRE_MODULO := 4.0
const TORRE_BASE := 1.6
## distância do eixo da torre ao vértice de cada montante (cantoneira em +-1,25 m)
const TORRE_CANTO := 1.77


static func torre(alt: float, giro: float = 0.0) -> Node3D:
	var r := Node3D.new()
	var corpo := Node3D.new()
	corpo.rotation.y = giro
	r.add_child(corpo)
	var mats := {"metal": material("metal"), "escuro": material("escuro"), "faixa": material("faixa"), "luz": material("luz")}
	_encaixar(corpo, "torre_base", mats, Vector3.ZERO, 1.0)
	# módulos de treliça (esticados por igual para fechar a altura exata),
	# fundidos numa malha por campo: poucas chamadas de desenho por torre
	var util := maxf(alt - TORRE_BASE, TORRE_MODULO)
	var n := maxi(1, int(round(util / TORRE_MODULO)))
	var esc := util / (n * TORRE_MODULO)
	var mods: Array = []
	for i in n:
		mods.append(Transform3D(Basis.from_scale(Vector3(1.0, esc, 1.0)), Vector3(0, TORRE_BASE + i * TORRE_MODULO * esc, 0)))
	_fundir(corpo, "torre_seg", mats, mods)
	var topo := _encaixar(corpo, "torre_topo", mats, Vector3(0, alt, 0), 1.0)
	# luz de alerta piscando (só a lâmpada some e volta)
	for no in topo:
		var mi := no as MeshInstance3D
		if String(mi.name).ends_with("__luz"):
			var tw: Tween = mi.create_tween().set_loops()
			tw.tween_callback(mi.set_visible.bind(false)).set_delay(0.45)
			tw.tween_callback(mi.set_visible.bind(true)).set_delay(0.45)
	# estais: do alto da treliça até quatro âncoras no chão
	var cabo := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var a := TAU * (k + 0.5) / 4.0
		var de := Vector3(cos(a) * TORRE_CANTO, alt * 0.82, sin(a) * TORRE_CANTO)
		var ate := Vector3(cos(a) * (alt * 0.55 + 4.0 - 0.95), 0.88, sin(a) * (alt * 0.55 + 4.0 - 0.95))
		_catenaria(st, de, ate, 0.06, alt * 0.035)
	st.generate_normals()
	cabo = st.commit()
	var mc := MeshInstance3D.new()
	mc.mesh = cabo
	mc.material_override = material("cabo")
	mc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corpo.add_child(mc)
	# âncoras de concreto (o esticador aponta para a torre), também fundidas
	var ancoras: Array = []
	for k in 4:
		var a := TAU * (k + 0.5) / 4.0
		ancoras.append(Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * (alt * 0.55 + 4.0), 0, sin(a) * (alt * 0.55 + 4.0))))
	_fundir(corpo, "torre_ancora", mats, ancoras)
	return r


## Junta várias cópias (transforms) das malhas "<peca>__<campo>" numa malha só
## por campo. Fica em cache pela lista de transforms (torres iguais reaproveitam).
static func _fundir(pai: Node3D, peca_glb: String, mats: Dictionary, tfs: Array) -> Array:
	var criados: Array = []
	var p := peca_glb + "__"
	var h := hd()
	for nome in h:
		var s := String(nome)
		if not s.begins_with(p):
			continue
		var campo := s.substr(p.length())
		var chave := "f%s|%d" % [s, str(tfs).hash()]
		var ms: Mesh = _sem_lod.get(chave)
		if ms == null:
			var st := SurfaceTool.new()
			for tf in tfs:
				st.append_from(h[nome], 0, tf)
			ms = st.commit()
			_sem_lod[chave] = ms
		var mi := MeshInstance3D.new()
		mi.mesh = ms
		mi.material_override = mats.get(campo, mats["metal"])
		mi.name = s
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pai.add_child(mi)
		criados.append(mi)
	return criados


## Encaixa as malhas "<peca>__<campo>" num pivô (posição e escala vertical).
static func _encaixar(pai: Node3D, peca_glb: String, mats: Dictionary, pos: Vector3, esc_y: float) -> Array:
	var criados: Array = []
	var p := peca_glb + "__"
	var h := hd()
	for nome in h:
		var s := String(nome)
		if not s.begins_with(p):
			continue
		var campo := s.substr(p.length())
		var mi := MeshInstance3D.new()
		mi.mesh = h[nome]
		mi.material_override = mats.get(campo, mats["metal"])
		mi.name = s
		mi.position = pos
		mi.scale = Vector3(1.0, esc_y, 1.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pai.add_child(mi)
		criados.append(mi)
	return criados


## Cabo pendurado (tubo de 6 lados) entre dois pontos, com barriga "flecha".
static func _catenaria(st: SurfaceTool, a: Vector3, b: Vector3, raio: float, flecha: float) -> void:
	var n := 14
	var lados := 6
	var pts: Array = []
	for i in n + 1:
		var t := float(i) / n
		pts.append(a.lerp(b, t) - Vector3(0, flecha * 4.0 * t * (1.0 - t), 0))
	for i in n:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var d := (p1 - p0).normalized()
		var u := d.cross(Vector3.UP).normalized()
		if u.length() < 0.1:
			u = Vector3.RIGHT
		var w := d.cross(u)
		for k in lados:
			var a0 := TAU * k / lados
			var a1 := TAU * (k + 1) / lados
			var o0 := (u * cos(a0) + w * sin(a0)) * raio
			var o1 := (u * cos(a1) + w * sin(a1)) * raio
			st.add_vertex(p0 + o0)
			st.add_vertex(p1 + o0)
			st.add_vertex(p1 + o1)
			st.add_vertex(p0 + o0)
			st.add_vertex(p1 + o1)
			st.add_vertex(p0 + o1)


# =============================================================================
#  TIPOS (vitrine)
# =============================================================================
static func criar(tipo: String) -> Node3D:
	if not tipo.begins_with("selva_") or not tem_glb():
		return null
	var t := tipo.substr(6)
	if t == "aquecer":
		# instâncias mínimas para compilar os shaders antes do jogo começar
		var a := Node3D.new()
		var i := 0
		for nm in ["casca_arvore0", "casca_arvore0_lod", "folha_arvore0", "folha_arvore0_m", "folha_arvore0_l", "pedra",
				"samambaia", "capim", "flor", "ave", "cipo", "folha_cipo", "casca_tronco", "penhasco", "metal", "escuro",
				"faixa", "luz", "cabo"]:
			var mi := MeshInstance3D.new()
			mi.mesh = Modelos.quad()
			mi.material_override = material(nm)
			mi.position = Vector3(i * 0.3, 0, 0)
			mi.scale = Vector3.ONE * 0.05
			a.add_child(mi)
			i += 1
		return a
	if t == "fila":
		# as cinco variantes lado a lado (vitrine)
		var f := Node3D.new()
		for v in N_ARVORES:
			var a := arvore(v, true, 1.0e6)
			a.position = Vector3((v - 2) * 42.0, 0, 0)
			f.add_child(a)
		return f
	if t.begins_with("arvore"):
		# selva_arvore2, selva_arvore2_m, selva_arvore2_l
		var v := int(t.substr(6, 1))
		var nivel := t.substr(7)
		if nivel == "":
			return arvore(v, true, 1.0e6)
		var r := Node3D.new()
		var base := "arvore%d" % v
		peca(r, base + nivel + "__casca", material("casca_" + base + "_lod"), true)
		peca(r, base + nivel + "__folha", material("folha_" + base + nivel), true, true)
		return r
	match t:
		"tronco":
			# tronco caído inteiro (90 m)
			var r := Node3D.new()
			peca(r, "tronco_caido__casca", material("casca_tronco"), true)
			peca(r, "tronco_caido__folha", material("samambaia"), false, true)
			return r
		"tronco_ponta", "tronco_raiz":
			# só uma ponta do tronco, trazida para a origem (detalhe de perto)
			var r := Node3D.new()
			var p := Node3D.new()
			p.position = Vector3(40.0 if t == "tronco_ponta" else -40.0, 0, 0)
			r.add_child(p)
			peca(p, "tronco_caido__casca", material("casca_tronco"), true)
			peca(p, "tronco_caido__folha", material("samambaia"), false, true)
			return r
		"cipos":
			var r := Node3D.new()
			for v in 2:
				var p := Node3D.new()
				p.position = Vector3((v - 0.5) * 2.2, 16.0, 0)
				r.add_child(p)
				peca(p, "cipo%d__casca" % v, material("cipo"), true)
				peca(p, "cipo%d__folha" % v, material("folha_cipo"), true)
			return r
		"plantas":
			# samambaias, capins e flores (as flores com cor por instância)
			var r := Node3D.new()
			var lista := [["samambaia0__folha", "samambaia", 1.6], ["samambaia1__folha", "samambaia", 1.6],
					["capim0__folha", "capim", 1.2], ["capim1__folha", "capim", 1.2],
					["flor0__planta", "flor", 1.0], ["flor1__planta", "flor", 1.0], ["flor2__planta", "flor", 1.0]]
			var cores := [Color(1.0, 0.25, 0.5), Color(0.95, 0.45, 0.08), Color(0.55, 0.3, 1.0)]
			var i := 0
			for item in lista:
				var no: String = item[0]
				var fl := no.begins_with("flor")
				var tf := Transform3D(Basis.from_scale(Vector3.ONE * float(item[2])), Vector3((i - 3) * 1.9, 0, 0))
				var cc: Array = [cores[(i - 4) % 3]] if fl else []
				_vitrine_mm(r, no, material(String(item[1])), tf, cc, no.begins_with("samambaia"))
				i += 1
			return r
		"rochas":
			var r := Node3D.new()
			for v in 4:
				var p := Node3D.new()
				p.position = Vector3((v - 1.5) * 3.2, 0, 2.5)
				r.add_child(p)
				peca(p, "rocha%d__pedra" % v, material("pedra"), true)
			for v in 2:
				var p := Node3D.new()
				p.position = Vector3((v - 0.5) * 7.0, 0, -3.0)
				p.scale = Vector3.ONE * 2.6
				r.add_child(p)
				peca(p, "penhasco%d__pedra" % v, material("penhasco"), true)
			return r
		"torre":
			return torre(22.0, 0.5)
		"aves":
			var r := Node3D.new()
			var tfs := []
			for k in 3:
				tfs.append(Transform3D(Basis(Vector3.UP, 0.5 + k * 0.4), Vector3((k - 1) * 5.5, k * 0.4, 0)))
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = malha("ave__corpo")
			mm.instance_count = tfs.size()
			for k in tfs.size():
				mm.set_instance_transform(k, tfs[k])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = material("ave")
			r.add_child(mi)
			return r
	return null


## MultiMesh de uma instância só (vitrine): flores precisam do dado por instância.
static func _vitrine_mm(pai: Node3D, no: String, mat: Material, tf: Transform3D, custom: Array, cards: bool) -> void:
	var ms: Mesh = malha_cards(no) if cards else malha(no)
	if ms == null:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = not custom.is_empty()
	mm.mesh = ms
	mm.instance_count = 1
	mm.set_instance_transform(0, tf)
	if not custom.is_empty():
		mm.set_instance_custom_data(0, custom[0])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	pai.add_child(mi)

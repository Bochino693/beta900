class_name Shaders
## =============================================================================
##  Biblioteca de shaders do jogo (linguagem de shader do Godot 4).
##  Tudo em código: Shaders.obter("planeta") devolve um Shader pronto (em cache).
##  Funciona no Vulkan (Forward+) e no OpenGL (Compatibility).
## =============================================================================

static var _cache: Dictionary = {}


static func obter(nome: String) -> Shader:
	if _cache.has(nome):
		return _cache[nome]
	var codigo := ""
	match nome:
		"ceu_espaco":
			codigo = CEU_ESPACO
		"ceu_submarino":
			codigo = CEU_SUBMARINO
		"ceu_dia":
			codigo = CEU_DIA
		"planeta":
			codigo = PLANETA
		"nuvens":
			codigo = NUVENS
		"atmosfera":
			codigo = ATMOSFERA
		"aneis":
			codigo = ANEIS
		"estrela":
			codigo = ESTRELA
		"corona":
			codigo = CORONA
		"terreno":
			codigo = TERRENO
		"alga":
			codigo = ALGA
		"copa":
			codigo = COPA
		"rocha":
			codigo = ROCHA
		"coral":
			codigo = CORAL
		"superficie_agua":
			codigo = SUPERFICIE_AGUA
		"rio":
			codigo = RIO
		"raio_luz":
			codigo = RAIO_LUZ
		"mira":
			codigo = MIRA
		"tiro":
			codigo = TIRO
		"clarao":
			codigo = CLARAO
		"portal":
			codigo = PORTAL
		"escudo":
			codigo = ESCUDO
		"escudo_facetado":
			codigo = ESCUDO_FACETADO
		"campo_pressao":
			codigo = CAMPO_PRESSAO
		"campo_pressao_simples":
			codigo = CAMPO_PRESSAO.replace("#define REFRACAO\n", "")
		"campo_pressao_interno":
			codigo = CAMPO_PRESSAO.replace("#define REFRACAO\n", "").replace("blend_premul_alpha", "blend_add").replace("cull_back", "cull_front").replace("#define EXTERNO\n", "")
		"hidrojato":
			codigo = HIDROJATO
		"bioluminescente":
			codigo = BIOLUMINESCENTE
		"nuvem_nebulosa":
			codigo = NUVEM_NEBULOSA
		"velocidade":
			codigo = VELOCIDADE
		"vinheta":
			codigo = VINHETA
		"lente_gravitacional":
			codigo = LENTE_GRAVITACIONAL
		"disco_acrecao":
			codigo = DISCO_ACRECAO
		"predio":
			codigo = PREDIO
		"pele":
			codigo = PELE
		"escamas":
			codigo = ESCAMAS
		"espuma":
			codigo = ESPUMA
		"tecido":
			codigo = TECIDO
		"vitrine_ao":
			codigo = VITRINE_AO
		"membrana":
			codigo = MEMBRANA
		"metal_nobre":
			codigo = METAL_NOBRE
		"metal_fundido":
			codigo = METAL_FUNDIDO
		"casco": codigo = CASCO
		"quitina": codigo = QUITINA
		"emblema_teg": codigo = EMBLEMA_TEG
		"emblema_teg_ui": codigo = EMBLEMA_TEG_UI
		_:
			push_error("Shader desconhecido: " + nome)
	var s := Shader.new()
	s.code = codigo.replace("#RUIDO", RUIDO).replace("#EMBLEMA", EMBLEMA_FN)
	_cache[nome] = s
	return s


## Cria um ShaderMaterial já com parâmetros.
static func material(nome: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = obter(nome)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


# -----------------------------------------------------------------------------
#  Funções de ruído compartilhadas (inseridas onde aparece #RUIDO)
# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
#  Emblema da TEG — Tropa de Exploração Galáctica (desenho vetorial, nítido em
#  qualquer tamanho). Distintivo redondo: anel laranja com marcas de bússola,
#  campo azul-marinho, a seta-delta branca (a nave que vai na frente) cortando
#  a órbita, a estrela Ártemis em ouro e as letras TEG.
#  emblema_teg(p, px, cor, alfa, metal): p em [-1, 1] com y para cima;
#  px = largura de um pixel em p (fwidth), para bordas sempre lisas.
# -----------------------------------------------------------------------------
const EMBLEMA_FN := """
float teg_seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}
float teg_tri(vec2 p, vec2 p0, vec2 p1, vec2 p2) {
	vec2 e0 = p1 - p0, e1 = p2 - p1, e2 = p0 - p2;
	vec2 v0 = p - p0, v1 = p - p1, v2 = p - p2;
	vec2 pq0 = v0 - e0 * clamp(dot(v0, e0) / dot(e0, e0), 0.0, 1.0);
	vec2 pq1 = v1 - e1 * clamp(dot(v1, e1) / dot(e1, e1), 0.0, 1.0);
	vec2 pq2 = v2 - e2 * clamp(dot(v2, e2) / dot(e2, e2), 0.0, 1.0);
	float s = sign(e0.x * e2.y - e0.y * e2.x);
	vec2 d = min(min(vec2(dot(pq0, pq0), s * (v0.x * e0.y - v0.y * e0.x)),
			vec2(dot(pq1, pq1), s * (v1.x * e1.y - v1.y * e1.x))),
			vec2(dot(pq2, pq2), s * (v2.x * e2.y - v2.y * e2.x)));
	return -sqrt(d.x) * sign(d.y);
}
float teg_cob(float d, float px) {
	return 1.0 - smoothstep(-px * 0.5, px * 0.5, d);
}
float teg_letras(vec2 p) {
	// T E G em traço reto (fonte militar), centradas em (0, 0), altura 0.14
	float w = 0.024;
	vec2 q = p - vec2(-0.155, 0.0);
	float d = min(teg_seg(q, vec2(-0.052, 0.07), vec2(0.052, 0.07)), teg_seg(q, vec2(0.0, 0.07), vec2(0.0, -0.07)));
	q = p;
	d = min(d, teg_seg(q, vec2(-0.045, 0.07), vec2(-0.045, -0.07)));
	d = min(d, teg_seg(q, vec2(-0.045, 0.07), vec2(0.05, 0.07)));
	d = min(d, teg_seg(q, vec2(-0.045, 0.0), vec2(0.03, 0.0)));
	d = min(d, teg_seg(q, vec2(-0.045, -0.07), vec2(0.05, -0.07)));
	q = p - vec2(0.155, 0.0);
	d = min(d, teg_seg(q, vec2(0.05, 0.07), vec2(-0.03, 0.07)));
	d = min(d, teg_seg(q, vec2(-0.03, 0.07), vec2(-0.05, 0.05)));
	d = min(d, teg_seg(q, vec2(-0.05, 0.05), vec2(-0.05, -0.05)));
	d = min(d, teg_seg(q, vec2(-0.05, -0.05), vec2(-0.03, -0.07)));
	d = min(d, teg_seg(q, vec2(-0.03, -0.07), vec2(0.05, -0.07)));
	d = min(d, teg_seg(q, vec2(0.05, -0.07), vec2(0.05, -0.005)));
	d = min(d, teg_seg(q, vec2(0.05, -0.005), vec2(0.005, -0.005)));
	return d - w * 0.5;
}
void emblema_teg(vec2 p, float px, out vec3 cor, out float alfa, out float metal) {
	vec3 marinho = vec3(0.035, 0.07, 0.15);
	vec3 laranja = vec3(1.0, 0.42, 0.06);
	vec3 branco = vec3(0.93, 0.95, 0.98);
	vec3 ouro = vec3(1.0, 0.78, 0.32);
	vec3 orbita_c = vec3(0.42, 0.78, 1.0);
	float r = length(p);
	float a = atan(p.y, p.x);
	// campo e anel externo
	float disco = teg_cob(r - 0.97, px);
	cor = marinho;
	metal = 0.0;
	float anel = teg_cob(abs(r - 0.915) - 0.055, px);
	// marcas de bússola recortadas no anel (16, as dos eixos mais largas)
	float setor = abs(fract(a / 6.2831853 * 16.0 + 0.5) - 0.5) / 16.0 * 6.2831853 * r;
	float eixo = abs(fract(a / 6.2831853 * 4.0 + 0.5) - 0.5) / 4.0 * 6.2831853 * r;
	float corte = teg_cob(setor - 0.008, px) * teg_cob(abs(r - 0.915) - 0.03, px);
	corte = max(corte, teg_cob(eixo - 0.022, px) * teg_cob(abs(r - 0.915) - 0.04, px));
	anel *= 1.0 - corte;
	cor = mix(cor, laranja, anel);
	metal = anel * 0.85;
	float filete = teg_cob(abs(r - 0.82) - 0.008, px);
	cor = mix(cor, branco, filete * 0.9);
	// órbita inclinada (passa por trás da seta)
	float ca = cos(-0.36), sa = sin(-0.36);
	vec2 po = vec2(ca * p.x - sa * p.y, sa * p.x + ca * p.y) - vec2(0.0, 0.02);
	vec2 eo = po / vec2(0.64, 0.2);
	float d_orb = (length(eo) - 1.0) * min(0.64, 0.2) * 1.15;
	float orbita = teg_cob(abs(d_orb) - 0.013, px) * teg_cob(r - 0.79, px);
	// estrela Ártemis: quatro pontas + brilho
	vec2 ps = p - vec2(-0.43, 0.33);
	float est = min(teg_tri(ps, vec2(0.0, 0.17), vec2(-0.035, 0.0), vec2(0.035, 0.0)), teg_tri(ps, vec2(0.0, -0.17), vec2(0.035, 0.0), vec2(-0.035, 0.0)));
	est = min(est, min(teg_tri(ps, vec2(0.17, 0.0), vec2(0.0, 0.035), vec2(0.0, -0.035)), teg_tri(ps, vec2(-0.17, 0.0), vec2(0.0, -0.035), vec2(0.0, 0.035))));
	float estrela = teg_cob(est, px);
	// pequenas estrelas do sistema
	float pontos = teg_cob(length(p - vec2(0.46, 0.42)) - 0.02, px) + teg_cob(length(p - vec2(0.3, 0.58)) - 0.014, px) + teg_cob(length(p - vec2(-0.2, 0.62)) - 0.012, px);
	// seta-delta: triângulo com entalhe atrás
	vec2 pt = vec2(0.0, 0.66), pe = vec2(-0.37, -0.36), pd = vec2(0.37, -0.36);
	float delta_d = max(teg_tri(p, pt, pe, pd), -teg_tri(p, vec2(0.0, -0.1), vec2(-0.42, -0.42), vec2(0.42, -0.42)));
	float contorno = teg_cob(delta_d - 0.03, px);
	float delta_c = teg_cob(delta_d, px);
	float risca = teg_cob(teg_seg(p, vec2(0.0, 0.5), vec2(0.0, -0.06)) - 0.03, px) * delta_c;
	float risca2 = teg_cob(teg_seg(p, vec2(0.0, 0.5), vec2(0.0, -0.06)) - 0.012, px) * delta_c;
	// composição (de trás para frente)
	cor = mix(cor, orbita_c * 1.1, orbita * (1.0 - contorno));
	cor = mix(cor, ouro, estrela);
	metal = mix(metal, 0.9, estrela);
	cor = mix(cor, branco, clamp(pontos, 0.0, 1.0) * 0.85);
	cor = mix(cor, marinho * 0.6, contorno * (1.0 - delta_c));
	cor = mix(cor, branco, delta_c);
	metal = mix(metal, 0.1, delta_c);
	cor = mix(cor, laranja, risca);
	metal = mix(metal, 0.85, risca);
	cor = mix(cor, branco, risca2 * 0.8);
	// letras TEG
	float letras = teg_cob(teg_letras(p - vec2(0.0, -0.6)), px);
	cor = mix(cor, branco, letras);
	metal = mix(metal, 0.0, letras);
	alfa = disco;
}
"""

const EMBLEMA_TEG := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Placa/decalque com o emblema da TEG. emissao > 0: placa retroiluminada.
uniform float emissao = 0.0;
uniform float verniz = 0.35;
#EMBLEMA
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float px = max(fwidth(p.x), fwidth(p.y)) * 1.3;
	vec3 c;
	float a;
	float m;
	emblema_teg(p, px, c, a, m);
	if (a < 0.01) {
		discard;
	}
	ALBEDO = c;
	METALLIC = m;
	ROUGHNESS = mix(0.5, 0.22, max(m, verniz));
	EMISSION = c * emissao;
	ALPHA = a;
}
"""

const EMBLEMA_TEG_UI := """
shader_type canvas_item;
uniform float brilho = 1.0;
#EMBLEMA
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float px = max(fwidth(p.x), fwidth(p.y)) * 1.3;
	vec3 c;
	float a;
	float m;
	emblema_teg(p, px, c, a, m);
	// leve brilho metálico de cima para baixo no anel e no ouro
	c *= 1.0 + m * 0.35 * (0.5 + 0.5 * p.y);
	COLOR = vec4(c * brilho, a * COLOR.a);
}
"""


const RUIDO := """
float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}
vec3 hash33(vec3 p3) {
	p3 = fract(p3 * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yxx) * p3.zyx);
}
float ruido3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = hash13(i);
	float b = hash13(i + vec3(1.0, 0.0, 0.0));
	float c = hash13(i + vec3(0.0, 1.0, 0.0));
	float d = hash13(i + vec3(1.0, 1.0, 0.0));
	float e = hash13(i + vec3(0.0, 0.0, 1.0));
	float f1 = hash13(i + vec3(1.0, 0.0, 1.0));
	float g = hash13(i + vec3(0.0, 1.0, 1.0));
	float h = hash13(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(a, b, u.x), mix(c, d, u.x), u.y), mix(mix(e, f1, u.x), mix(g, h, u.x), u.y), u.z);
}
float fbm3(vec3 p, int oitavas) {
	float soma = 0.0;
	float amp = 0.5;
	for (int i = 0; i < oitavas; i++) {
		soma += amp * ruido3(p);
		p = p * 2.02 + vec3(17.1, 3.7, 9.3);
		amp *= 0.5;
	}
	return soma;
}
"""

# -----------------------------------------------------------------------------
#  CÉUS
# -----------------------------------------------------------------------------
const CEU_ESPACO := """
shader_type sky;
uniform vec3 cor_fundo : source_color = vec3(0.003, 0.004, 0.012);
uniform vec3 cor_nebula_a : source_color = vec3(0.45, 0.1, 0.55);
uniform vec3 cor_nebula_b : source_color = vec3(0.05, 0.3, 0.65);
uniform float intensidade_nebula = 1.0;
uniform float brilho_estrelas = 1.0;
uniform vec3 eixo_galaxia = vec3(0.25, 1.0, 0.35);
uniform vec3 semente = vec3(0.0);
uniform float mostrar_sol = 0.0;
#RUIDO
float camada_estrelas(vec3 d, float escala, float raridade, float tam, out vec3 tom) {
	vec3 p = d * escala;
	vec3 id = floor(p);
	vec3 f = fract(p) - 0.5;
	float h = hash13(id + semente);
	tom = vec3(1.0);
	if (h < raridade) {
		return 0.0;
	}
	vec3 c = (hash33(id + 11.7) - 0.5) * 0.7;
	float dist = length(f - c);
	float b = (h - raridade) / (1.0 - raridade);
	tom = mix(vec3(0.65, 0.75, 1.0), vec3(1.0, 0.82, 0.6), hash13(id + 3.3));
	return (1.0 - smoothstep(0.0, tam, dist)) * (0.25 + b * b * 3.0);
}
void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 col = cor_fundo;
	vec3 eixo = normalize(eixo_galaxia);
	float plano = dot(d, eixo);
	float banda = exp(-plano * plano * 9.0);
	vec3 q = d * 2.0 + semente;
	float n1 = fbm3(q, 5);
	float n2 = fbm3(q * 1.8 + vec3(5.2, 1.3, 2.8) + n1 * 1.5, 5);
	float neb = smoothstep(0.42, 0.78, n2) * (0.2 + banda);
	vec3 cn = mix(cor_nebula_a, cor_nebula_b, smoothstep(0.35, 0.65, n1));
	col += cn * neb * neb * 1.5 * intensidade_nebula;
	col += cn * smoothstep(0.58, 0.85, n2) * 0.5 * intensidade_nebula * banda;
	float poeira = smoothstep(0.48, 0.68, fbm3(d * 4.5 + semente * 2.0, 4));
	col *= 1.0 - poeira * banda * 0.7;
	col += vec3(0.55, 0.5, 0.65) * banda * banda * 0.05 * (0.5 + fbm3(d * 9.0, 3));
	vec3 tom;
	vec3 estrelas = vec3(0.0);
	float e = camada_estrelas(d, 90.0, 0.88, 0.22, tom) * 1.6;
	estrelas += tom * e;
	e = camada_estrelas(d, 200.0, 0.82, 0.25, tom);
	estrelas += tom * e;
	e = camada_estrelas(d, 420.0, 0.75, 0.3, tom) * (0.25 + banda * 1.2);
	estrelas += tom * e * 0.7;
	col += estrelas * brilho_estrelas * (1.0 - poeira * banda * 0.5);
	if (mostrar_sol > 0.5 && LIGHT0_ENABLED) {
		float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
		col += LIGHT0_COLOR * (smoothstep(0.9996, 0.9999, s) * 30.0 + pow(s, 600.0) * 2.0 + pow(s, 40.0) * 0.12);
	}
	COLOR = col;
}
"""

const CEU_SUBMARINO := """
shader_type sky;
uniform vec3 cor_topo : source_color = vec3(0.3, 0.8, 0.9);
uniform vec3 cor_meio : source_color = vec3(0.02, 0.2, 0.32);
uniform vec3 cor_fundo : source_color = vec3(0.0, 0.03, 0.08);
uniform vec3 dir_luz = vec3(0.2, 1.0, -0.3);
void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 c = mix(cor_meio, cor_topo, smoothstep(0.0, 0.9, d.y));
	c = mix(c, cor_fundo, 1.0 - smoothstep(-0.6, 0.0, d.y));
	float s = max(dot(d, normalize(dir_luz)), 0.0);
	c += cor_topo * pow(s, 10.0) * 1.2;
	COLOR = c;
}
"""

const CEU_DIA := """
shader_type sky;
uniform vec3 cor_zenite : source_color = vec3(0.16, 0.4, 0.8);
uniform vec3 cor_horizonte : source_color = vec3(0.75, 0.85, 0.82);
uniform vec3 cor_chao : source_color = vec3(0.15, 0.22, 0.12);
uniform vec3 cor_nuvem : source_color = vec3(1.0, 0.97, 0.92);
uniform float cobertura = 0.5;
#RUIDO
void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 c = mix(cor_horizonte, cor_zenite, pow(clamp(d.y, 0.0, 1.0), 0.55));
	c = mix(c, cor_chao, 1.0 - smoothstep(-0.15, 0.0, d.y));
	float sol = 0.5;
	if (LIGHT0_ENABLED) {
		float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
		sol = s;
		c += LIGHT0_COLOR * (smoothstep(0.9993, 0.9997, s) * 25.0 + pow(s, 300.0) * 1.5 + pow(s, 8.0) * 0.25);
	}
	if (d.y > 0.0) {
		vec2 uv = d.xz / (d.y + 0.12) * 1.2;
		float n = fbm3(vec3(uv * 0.9, 0.5), 6);
		float nuv = smoothstep(0.62 - cobertura * 0.25, 0.85 - cobertura * 0.25, n);
		float esp = smoothstep(0.0, 0.25, d.y);
		vec3 luz_nuvem = cor_nuvem * (0.72 + 0.4 * sol) * (0.85 + 0.3 * n);
		c = mix(c, luz_nuvem, nuv * esp * 0.92);
	}
	COLOR = c;
}
"""

# -----------------------------------------------------------------------------
#  PLANETAS (mapa de navegação) — iluminação própria a partir de dir_sol
# -----------------------------------------------------------------------------
const PLANETA := """
shader_type spatial;
render_mode unshaded;
uniform vec3 dir_sol = vec3(1.0, 0.3, 0.2);
uniform vec3 agua_funda : source_color = vec3(0.01, 0.06, 0.2);
uniform vec3 agua_rasa : source_color = vec3(0.05, 0.35, 0.55);
uniform vec3 praia : source_color = vec3(0.8, 0.75, 0.55);
uniform vec3 terra_a : source_color = vec3(0.2, 0.45, 0.15);
uniform vec3 terra_b : source_color = vec3(0.35, 0.3, 0.2);
uniform vec3 topo : source_color = vec3(0.9, 0.9, 0.95);
uniform vec3 atmosfera : source_color = vec3(0.4, 0.7, 1.0);
uniform float nivel_mar = 0.5;
uniform float escala = 2.2;
uniform vec3 semente = vec3(0.0);
uniform float gelo = 0.15;
uniform float lava = 0.0;
#RUIDO
varying vec3 p_obj;
varying vec3 n_mundo;
varying vec3 p_mundo;
void vertex() {
	p_obj = normalize(VERTEX);
	n_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	p_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 p = p_obj * escala + semente;
	vec3 w = vec3(fbm3(p + vec3(1.3, 7.1, 2.9), 3), fbm3(p + vec3(8.4, 2.2, 5.6), 3), fbm3(p + vec3(4.7, 9.3, 1.1), 3));
	float h = fbm3(p + (w - 0.5) * 1.6, 6);
	h = clamp((h - 0.5) * 2.2 + 0.5, 0.0, 1.0);
	float detalhe = fbm3(p * 6.0, 3);
	vec3 cor;
	float agua = 0.0;
	if (h < nivel_mar) {
		float prof = (nivel_mar - h) / max(nivel_mar, 0.001);
		cor = mix(agua_rasa, agua_funda, smoothstep(0.0, 0.35, prof));
		agua = 1.0;
	} else {
		float t = (h - nivel_mar) / max(1.0 - nivel_mar, 0.001);
		cor = mix(praia, terra_a, smoothstep(0.0, 0.06, t));
		cor = mix(cor, terra_b, smoothstep(0.25, 0.6, t + (detalhe - 0.5) * 0.3));
		cor = mix(cor, topo, smoothstep(0.65, 0.85, t));
		cor *= 0.85 + detalhe * 0.3;
	}
	float lat = abs(p_obj.y);
	float calota = smoothstep(1.0 - gelo, 1.0 - gelo + 0.04, lat + (detalhe - 0.5) * 0.12);
	if (gelo <= 0.0) {
		calota = 0.0;
	}
	cor = mix(cor, vec3(0.92, 0.95, 1.0), calota);
	agua *= 1.0 - calota;
	vec3 N = normalize(n_mundo);
	vec3 L = normalize(dir_sol);
	vec3 V = normalize(CAMERA_POSITION_WORLD - p_mundo);
	float ndl = dot(N, L);
	float dif = clamp(ndl * 1.1 + 0.05, 0.0, 1.0);
	vec3 H = normalize(L + V);
	float esp = pow(max(dot(N, H), 0.0), 80.0) * agua * step(0.0, ndl) * (1.0 - lava);
	float fres = pow(1.0 - max(dot(N, V), 0.0), 4.0);
	vec3 c = cor * dif;
	c += vec3(1.0, 0.95, 0.85) * esp * 0.8;
	c += atmosfera * fres * clamp(ndl + 0.3, 0.0, 1.0) * 1.2;
	c += cor * 0.012;
	if (lava > 0.0) {
		float rach = 1.0 - smoothstep(0.0, 0.03, abs(h - nivel_mar - 0.03));
		vec3 brilho = vec3(1.0, 0.32, 0.04) * lava * (agua * (0.5 + detalhe * 1.2) + rach * 1.6);
		c += brilho * (0.7 + 0.8 * (1.0 - dif));
	}
	ALBEDO = c;
}
"""

const NUVENS := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
uniform vec3 dir_sol = vec3(1.0, 0.3, 0.2);
uniform vec3 cor_nuvem : source_color = vec3(1.0);
uniform float cobertura = 0.5;
uniform vec3 semente = vec3(0.0);
#RUIDO
varying vec3 p_obj;
varying vec3 n_mundo;
void vertex() {
	p_obj = normalize(VERTEX);
	n_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 p = p_obj * 3.0 + semente;
	vec3 w = vec3(fbm3(p * 1.5 + vec3(TIME * 0.01, 0.0, 0.0), 3), fbm3(p * 1.5 + vec3(3.3, TIME * 0.008, 7.7), 3), 0.0);
	float n = fbm3(p + w * 1.2, 5);
	float limiar = 0.62 - cobertura * 0.28;
	float a = smoothstep(limiar, limiar + 0.18, n);
	float ndl = dot(normalize(n_mundo), normalize(dir_sol));
	float dif = clamp(ndl * 1.1 + 0.08, 0.0, 1.0);
	ALBEDO = cor_nuvem * (dif * 0.95 + 0.03);
	ALPHA = a * 0.92;
}
"""

const ATMOSFERA := """
shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(0.4, 0.7, 1.0);
uniform float raio_planeta = 1.0;
uniform float raio_atm = 1.12;
uniform vec3 dir_sol = vec3(1.0, 0.3, 0.2);
uniform float intensidade = 1.6;
varying vec3 p_mundo;
void vertex() {
	p_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 centro = NODE_POSITION_WORLD;
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 rd = normalize(p_mundo - cam);
	float tca = dot(centro - cam, rd);
	vec3 perto = cam + rd * tca;
	float d = length(perto - centro);
	float t = clamp((raio_atm - d) / (raio_atm - raio_planeta), 0.0, 1.0);
	float a = pow(t, 2.6);
	float dia = clamp(dot(normalize(perto - centro), normalize(dir_sol)) * 0.9 + 0.35, 0.0, 1.0);
	ALBEDO = cor * a * dia * intensidade;
}
"""

const ANEIS := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 cor_anel : source_color = vec3(0.9, 0.8, 0.6);
uniform float interno = 0.55;
uniform float luz = 1.0;
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	if (r > 1.0 || r < interno) {
		discard;
	}
	float k = (r - interno) / (1.0 - interno);
	float bandas = 0.5 + 0.5 * sin(k * 90.0) * sin(k * 37.0 + 1.0);
	float bordas = smoothstep(0.0, 0.08, k) * (1.0 - smoothstep(0.85, 1.0, k));
	float divisao = smoothstep(0.015, 0.035, abs(k - 0.62));
	ALBEDO = cor_anel * (0.55 + 0.45 * bandas) * luz;
	ALPHA = bordas * (0.3 + 0.55 * bandas) * divisao;
}
"""

const ESTRELA := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform vec3 cor_a : source_color = vec3(1.0, 0.85, 0.45);
uniform vec3 cor_b : source_color = vec3(1.0, 0.38, 0.05);
uniform float energia = 4.0;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = normalize(VERTEX);
}
void fragment() {
	float n = fbm3(p_obj * 6.0 + vec3(TIME * 0.05, TIME * 0.03, 0.0), 5);
	float g = fbm3(p_obj * 24.0 - vec3(0.0, TIME * 0.1, 0.0), 3);
	vec3 c = mix(cor_b, cor_a, smoothstep(0.35, 0.75, n * 0.7 + g * 0.5));
	float borda = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.45);
	ALBEDO = c * energia * (0.55 + 0.45 * borda);
}
"""

const CORONA := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform vec3 cor : source_color = vec3(1.0, 0.55, 0.2);
uniform float energia = 2.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float ang = atan(uv.y, uv.x);
	float raios = 0.75 + 0.25 * sin(ang * 9.0 + TIME * 0.15) * sin(ang * 5.0 - TIME * 0.1);
	float a = pow(max(0.0, 1.0 - r), 3.0) * raios + exp(-r * 9.0) * 1.5;
	ALBEDO = cor * a * energia;
}
"""

# -----------------------------------------------------------------------------
#  TERRENO DAS FASES (altura procedural — a mesma função existe em Terreno.gd)
# -----------------------------------------------------------------------------
const TERRENO := """
shader_type spatial;
render_mode cull_back;
uniform vec3 cor_baixa : source_color = vec3(0.7, 0.65, 0.5);
uniform vec3 cor_media : source_color = vec3(0.5, 0.45, 0.35);
uniform vec3 cor_alta : source_color = vec3(0.35, 0.33, 0.3);
uniform vec3 cor_rocha : source_color = vec3(0.25, 0.24, 0.23);
uniform float caustica = 0.0;
uniform vec3 cor_caustica : source_color = vec3(0.5, 0.9, 1.0);
uniform float rugosidade = 0.95;
uniform float t_base = 0.0;
uniform float t_amp = 1.0;
uniform float t_canyon_ini = 45.0;
uniform float t_canyon_fim = 110.0;
uniform float t_canyon_alt = 40.0;
uniform float t_vale = 0.0;
uniform float t_meandro = 18.0;
uniform float t_fundo = 0.0;
#RUIDO
varying vec3 wpos;
varying float inclinacao;
// perfil do leito ao longo do caminho: trechos que afundam mais ou menos (0..1)
float perfil(float z) {
	float a = sin(z * 0.0021 + 0.7) * 0.5 + 0.5;
	float b = sin(z * 0.0057 + 2.1) * 0.5 + 0.5;
	return clamp(a * 0.65 + b * 0.35, 0.0, 1.0);
}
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
	h -= t_fundo * perfil(p.y) * (1.0 - c);
	return h + t_base;
}
float caust(vec2 p, float t) {
	vec2 q = p * 0.09;
	float c = sin(q.x * 3.1 + t * 1.3 + sin(q.y * 2.3 + t));
	c += sin(q.y * 3.7 - t * 1.1 + sin(q.x * 2.9 - t * 0.7));
	c += sin((q.x + q.y) * 2.6 + t * 0.9 + sin(q.x * 1.7));
	c = abs(c) / 3.0;
	return pow(1.0 - c, 8.0);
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
	float n = fbm3(wpos * 0.07, 4);
	float n2 = ruido3(wpos * 0.6);
	float alt = wpos.y - t_base;
	vec3 c = mix(cor_baixa, cor_media, smoothstep(-2.0, 6.0, alt + (n - 0.5) * 8.0));
	c = mix(c, cor_alta, smoothstep(12.0, 30.0, alt + (n - 0.5) * 10.0));
	c = mix(c, cor_rocha, smoothstep(0.22, 0.45, inclinacao + (n2 - 0.5) * 0.2));
	c *= 0.8 + n2 * 0.35;
	ALBEDO = c;
	ROUGHNESS = rugosidade;
	if (caustica > 0.0) {
		float k = caust(wpos.xz, TIME) * 0.6 + caust(wpos.xz * 1.37 + 11.0, TIME * 1.2) * 0.5;
		EMISSION = cor_caustica * k * caustica * (1.0 - inclinacao);
	}
}
"""

# -----------------------------------------------------------------------------
#  VEGETAÇÃO / ROCHAS
# -----------------------------------------------------------------------------
const ALGA := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 cor_base : source_color = vec3(0.08, 0.22, 0.06);
uniform vec3 cor_ponta : source_color = vec3(0.45, 0.62, 0.15);
uniform float forca = 1.0;
varying float k;
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	k = UV.y;
	float fase = base.x * 0.21 + base.z * 0.13;
	float curva = k * k;
	VERTEX.x += sin(TIME * 1.1 + fase + k * 3.0) * curva * 0.12 * forca;
	VERTEX.z += cos(TIME * 0.8 + fase * 1.3 + k * 2.0) * curva * 0.08 * forca;
}
void fragment() {
	ALBEDO = mix(cor_base, cor_ponta, k);
	ROUGHNESS = 0.55;
	SPECULAR = 0.3;
	BACKLIGHT = vec3(0.25, 0.45, 0.1);
}
"""

const COPA := """
shader_type spatial;
uniform vec3 cor_a : source_color = vec3(0.08, 0.3, 0.06);
uniform vec3 cor_b : source_color = vec3(0.25, 0.5, 0.1);
uniform float vento = 1.0;
#RUIDO
varying vec3 wpos;
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float f = base.x * 0.1 + base.z * 0.07;
	VERTEX += NORMAL * (ruido3(VERTEX * 3.5 + base * 0.013) - 0.5) * 0.4;
	VERTEX.x += sin(TIME * 0.9 + f) * vento * 0.03 * (VERTEX.y + 0.5);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float n = fbm3(wpos * 0.25, 4);
	float n2 = ruido3(wpos * 1.5);
	ALBEDO = mix(cor_a, cor_b, smoothstep(0.35, 0.7, n)) * (0.75 + n2 * 0.4);
	ROUGHNESS = 0.85;
	BACKLIGHT = vec3(0.12, 0.25, 0.04);
}
"""

const ROCHA := """
shader_type spatial;
uniform vec3 cor_a : source_color = vec3(0.36, 0.33, 0.31);
uniform vec3 cor_b : source_color = vec3(0.16, 0.15, 0.14);
uniform vec3 cor_musgo : source_color = vec3(0.18, 0.32, 0.08);
uniform float musgo = 0.0;
uniform float escala = 0.6;
uniform vec3 cor_veios : source_color = vec3(1.0, 0.4, 0.1);
uniform float veios = 0.0;
uniform float metalico = 0.0;
#RUIDO
varying vec3 p_obj;
varying vec3 n_mundo;
void vertex() {
	p_obj = VERTEX;
	n_mundo = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	float n = fbm3(p_obj * escala * 3.0, 5);
	float n2 = ruido3(p_obj * escala * 14.0);
	vec3 c = mix(cor_b, cor_a, smoothstep(0.3, 0.7, n)) * (0.8 + n2 * 0.3);
	float cima = clamp(normalize(n_mundo).y, 0.0, 1.0);
	c = mix(c, cor_musgo, musgo * smoothstep(0.4, 0.8, cima + (n - 0.5) * 0.6));
	ALBEDO = c;
	ROUGHNESS = 0.88 - metalico * 0.4;
	METALLIC = metalico * smoothstep(0.4, 0.6, n2);
	if (veios > 0.0) {
		float v = 1.0 - smoothstep(0.0, 0.035, abs(fbm3(p_obj * escala * 2.0 + 3.0, 4) - 0.5));
		EMISSION = cor_veios * v * veios;
	}
}
"""

const CORAL := """
shader_type spatial;
uniform float brilho = 0.7;
void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * brilho * (0.3 + 0.7 * UV.y);
	ROUGHNESS = 0.6;
}
"""

# -----------------------------------------------------------------------------
#  ÁGUA
# -----------------------------------------------------------------------------
const SUPERFICIE_AGUA := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec3 cor : source_color = vec3(0.45, 0.85, 1.0);
#RUIDO
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz * 0.04;
	float n = fbm3(vec3(p, TIME * 0.15), 4);
	float n2 = fbm3(vec3(p * 2.3 + 4.0, TIME * 0.22), 3);
	float brilho = smoothstep(0.45, 0.75, n * 0.6 + n2 * 0.5);
	ALBEDO = cor * (0.5 + brilho * 1.8);
}
"""

const RIO := """
shader_type spatial;
render_mode cull_back;
uniform vec3 cor_funda : source_color = vec3(0.02, 0.1, 0.1);
uniform vec3 cor_rasa : source_color = vec3(0.12, 0.35, 0.3);
#RUIDO
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz * 0.15;
	float t = TIME * 0.35;
	float e = 0.08;
	float h0 = fbm3(vec3(p, t), 3);
	float hx = fbm3(vec3(p + vec2(e, 0.0), t), 3);
	float hz = fbm3(vec3(p + vec2(0.0, e), t), 3);
	vec3 n_mundo = normalize(vec3((h0 - hx) * 2.5, 1.0, (h0 - hz) * 2.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_mundo, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(cor_funda, cor_rasa, fres + h0 * 0.2);
	ROUGHNESS = 0.04;
	SPECULAR = 0.9;
}
"""

const RAIO_LUZ := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(0.4, 0.8, 1.0);
uniform float intensidade = 0.25;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float faixa = sin(UV.x * 3.14159);
	faixa *= 0.55 + 0.45 * sin(UV.x * 23.0 + TIME * 0.7 + wpos.x * 0.1);
	float vert = pow(1.0 - UV.y, 1.4) * smoothstep(0.0, 0.08, UV.y);
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float esp = smoothstep(6.0, 25.0, dist) * (1.0 - smoothstep(90.0, 190.0, dist));
	float face = abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = cor * faixa * vert * esp * intensidade * face;
}
"""

# -----------------------------------------------------------------------------
#  EFEITOS / INTERFACE 3D
# -----------------------------------------------------------------------------
const MIRA := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix, fog_disabled, shadows_disabled;
// Mira única, lá fora no ponto de convergência dos canhões. Sempre de frente
// para a câmera. trava = 1: inimigo na linha de tiro (fecha, gira e avermelha).
uniform vec4 cor : source_color = vec4(0.35, 1.0, 0.6, 1.0);
uniform vec4 cor_trava : source_color = vec4(1.0, 0.28, 0.18, 1.0);
uniform float centro = 1.0;
uniform float trava = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float esc = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX[0] *= esc;
	MODELVIEW_MATRIX[1] *= esc;
	MODELVIEW_MATRIX[2] *= esc;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
float linha(float d, float w, float px) {
	w = max(w, px * 0.9);
	return 1.0 - smoothstep(w, w + px, abs(d));
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float px = fwidth(uv.x) * 1.2;
	float r = length(uv);
	float a = atan(uv.y, uv.x);
	// anel em 4 arcos, com vãos nos eixos; ao travar gira 45 graus e fecha
	float giro = trava * 0.785398;
	float raio_anel = mix(0.6, 0.47, trava);
	float setor = abs(fract((a + giro) / 1.570796) - 0.5) * 2.0;
	float arcos = linha(r - raio_anel, 0.03, px) * smoothstep(0.24, 0.32, setor);
	// marcas internas apontando para o centro
	vec2 g = abs(uv);
	float marcas = linha(min(g.x, g.y), 0.022, px) * step(0.15, max(g.x, g.y)) * (1.0 - step(0.33, max(g.x, g.y))) * (1.0 - trava * 0.6);
	// colchetes externos: só aparecem travado
	vec2 h = abs(vec2(uv.x + uv.y, uv.x - uv.y) * 0.7071);
	float caixa = max(h.x, h.y);
	float colchete = linha(caixa - 0.84, 0.026, px) * step(0.4, min(h.x, h.y)) * trava;
	float ponto = 1.0 - smoothstep(0.05, 0.05 + px, r);
	float linhas = clamp(arcos + marcas + colchete + ponto * centro, 0.0, 1.0);
	// contorno escuro fino: a mira lê bem sobre céu claro e sobre a água
	float sombra = clamp(linha(r - raio_anel, 0.055, px) * smoothstep(0.2, 0.3, setor) + (1.0 - smoothstep(0.08, 0.08 + px, r)) * centro
			+ linha(min(g.x, g.y), 0.045, px) * step(0.12, max(g.x, g.y)) * (1.0 - step(0.36, max(g.x, g.y))) * (1.0 - trava * 0.6), 0.0, 1.0);
	vec3 c = mix(cor.rgb, cor_trava.rgb, trava);
	ALBEDO = mix(vec3(0.0), c * 1.5, linhas);
	ALPHA = max(linhas, sombra * 0.45) * cor.a;
}
"""

## Raio de energia: núcleo branco-quente e halo da cor do tiro (aditivo).
const TIRO := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled, shadows_disabled;
uniform vec4 cor : source_color = vec4(0.3, 1.0, 0.55, 1.0);
uniform float energia = 4.0;
void fragment() {
	// visto de lado: núcleo branco-quente no meio, borda da cor do tiro se apagando
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float nucleo = smoothstep(0.62, 0.95, f);
	ALBEDO = mix(cor.rgb, vec3(1.0, 0.98, 0.94), nucleo) * energia;
	ALPHA = smoothstep(0.05, 0.55, f);
}
"""

## Clarão na boca do canhão: estrela de raios curtos, sempre de frente.
const CLARAO := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_add, fog_disabled, shadows_disabled;
instance uniform vec3 cor = vec3(0.4, 1.0, 0.6);
instance uniform float forca = 0.0;
instance uniform float giro = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float esc = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX[0] *= esc;
	MODELVIEW_MATRIX[1] *= esc;
	MODELVIEW_MATRIX[2] *= esc;
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float a = atan(uv.y, uv.x) + giro;
	float raios = pow(abs(cos(a * 3.0)), 18.0) * (1.0 - smoothstep(0.1, 1.0, r));
	float raios2 = pow(abs(cos(a * 3.0 + 0.52)), 30.0) * (1.0 - smoothstep(0.05, 0.6, r)) * 0.6;
	float nucleo = 1.0 - smoothstep(0.0, 0.28, r);
	float halo = (1.0 - smoothstep(0.0, 1.0, r)) * 0.35;
	vec3 c = mix(cor, vec3(1.0, 0.97, 0.9), clamp(nucleo * 1.2, 0.0, 1.0));
	ALBEDO = c * (raios + raios2 + nucleo * 1.6 + halo) * 3.0 * forca;
}
"""

const PORTAL := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform vec3 cor_a : source_color = vec3(0.2, 0.8, 1.0);
uniform vec3 cor_b : source_color = vec3(0.6, 0.2, 1.0);
uniform float energia = 1.5;
#RUIDO
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(uv.y, uv.x) + r * 4.0 - TIME * 0.8;
	vec3 q = vec3(cos(ang) * r * 2.5, sin(ang) * r * 2.5, TIME * 0.15);
	float n = fbm3(q * 1.4, 4);
	vec3 c = mix(cor_a, cor_b, smoothstep(0.3, 0.7, n));
	float brilho = smoothstep(0.35, 0.75, n) * 0.9 + (1.0 - r) * 0.35 + smoothstep(0.82, 1.0, r) * 1.2;
	ALBEDO = c * brilho * energia * (1.0 - smoothstep(0.96, 1.0, r));
}
"""

const ESCUDO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;
uniform vec3 cor : source_color = vec3(0.4, 0.8, 1.0);
uniform float intensidade = 1.0;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float padrao = smoothstep(0.55, 0.7, ruido3(p_obj * 5.0 + vec3(0.0, TIME * 1.5, 0.0)));
	ALBEDO = cor * (f * 1.6 + padrao * 0.25 + 0.04) * intensidade;
}
"""

## Campo de energia facetado (casca poliédrica): só as arestas acendem, com
## uma onda que varre as facetas; o miolo fica quase transparente.
const ESCUDO_FACETADO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;
uniform vec3 cor : source_color = vec3(0.4, 0.8, 1.0);
uniform float intensidade = 1.0;
varying vec3 bari;
varying vec3 p_obj;
void vertex() {
	bari = COLOR.rgb;
	p_obj = VERTEX;
}
void fragment() {
	float e = min(min(bari.x, bari.y), bari.z);
	float px = fwidth(e);
	float aresta = 1.0 - smoothstep(px * 0.6, px * 1.8 + 0.012, e);
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float onda = smoothstep(0.75, 1.0, sin(p_obj.z * 2.4 + p_obj.y * 1.3 - TIME * 7.0) * 0.5 + 0.5);
	ALBEDO = cor * (aresta * (0.55 + onda * 0.9) + f * 0.3 + onda * 0.06 + 0.015) * intensidade;
}
"""

# -----------------------------------------------------------------------------
#  Campo de pressão do módulo abissal (só no mar): redoma facetada em volta da
#  X-1 que segura o oceano do lado de fora. Arestas finas, borda que dobra a
#  luz da água (refração da tela), faixas de pressão correndo da proa à popa e
#  onda de proa que cresce com a velocidade. Pré-multiplicado: no miolo ela é
#  quase invisível (nada que passa atrás some), na silhueta vira lente.
# -----------------------------------------------------------------------------
const CAMPO_PRESSAO := """
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// Campo de pressão do módulo abissal: um envelope hidrodinâmico quase
// invisível. Em repouso só dobra a água numa borda fina; aparece de verdade
// quando leva um golpe (onda que corre a partir do ponto atingido) e na proa,
// comprimindo a água, quando a nave acelera.
#define REFRACAO
#define EXTERNO
#ifdef REFRACAO
uniform sampler2D tela : hint_screen_texture, filter_linear_mipmap, repeat_disable;
#endif
uniform vec3 cor : source_color = vec3(0.3, 0.9, 1.0);
uniform float intensidade = 1.0;
uniform float avanco = 0.0;
uniform float impacto = 0.0;
uniform vec3 ponto_impacto = vec3(0.0, 0.0, -1.0);
varying vec3 dir_obj;
void vertex() {
	dir_obj = normalize(VERTEX + vec3(0.0001));
}
void fragment() {
	float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	// só a silhueta rasante: o envelope é achatado e a câmera de perseguição
	// o vê quase de raspão — expoente alto para não velar a nave inteira
	float borda = pow(1.0 - nv, 9.0);
	// onda de choque do golpe: um anel fino que se abre sobre o envelope
	float ang = acos(clamp(dot(dir_obj, normalize(ponto_impacto)), -1.0, 1.0));
	float frente_onda = (1.0 - impacto) * 2.6;
	float anel = exp(-pow((ang - frente_onda) * 7.0, 2.0)) * impacto;
	float clarao = exp(-ang * ang * 6.0) * impacto * impacto;
	// proa: ondulações finas que escorrem para trás quando a nave acelera
	float proa = smoothstep(0.1, 0.85, -dir_obj.z) * avanco;
	float riscas = pow(0.5 + 0.5 * sin(dir_obj.z * 38.0 + TIME * 14.0), 8.0) * proa;
	float luz_k = borda * 0.08 + anel * 0.7 + clarao * 0.45 + riscas * 0.1 + proa * borda * 0.3;
	vec3 luz = cor * luz_k * intensidade;
#ifdef EXTERNO
	float a = clamp(borda * 0.55 + anel * 0.4 + riscas * 0.1 + proa * 0.03, 0.0, 0.85) * clamp(intensidade, 0.0, 1.0);
#ifdef REFRACAO
	vec2 desl = NORMAL.xy * (borda * 0.04 + anel * 0.025 + riscas * 0.006) * intensidade;
	vec3 fundo = textureLod(tela, SCREEN_UV - desl, 0.0).rgb;
	ALBEDO = fundo * a + luz;
#else
	ALBEDO = luz;
	a = 0.0;
#endif
	ALPHA = a;
#else
	// por dentro (câmera de cabine): só o golpe e a proa, nada de moldura
	ALBEDO = cor * (anel * 0.5 + clarao * 0.3 + riscas * 0.05) * intensidade;
#endif
}
"""

# -----------------------------------------------------------------------------
#  Hidrojato (motores da X-1 debaixo d'água): cone de água revolta saindo do
#  bocal, com estrias torcidas correndo para trás. Frio e esbranquiçado, nada de
#  fogo. UV.y vai do fim do jato (0) ao bocal (1).
# -----------------------------------------------------------------------------
const HIDROJATO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(0.55, 0.9, 1.0);
uniform float forca = 1.0;
#RUIDO
varying vec3 eixo;
void vertex() {
	eixo = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
void fragment() {
	float s = 1.0 - UV.y;
	float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	// visto de ponta (câmera atrás da nave) o cone vira um disco: apaga
	float ponta = 1.0 - pow(abs(dot(VIEW, eixo)), 3.0) * 0.8;
	float giro = UV.x * 9.0 + s * 2.2 + TIME * 0.6;
	float estria = ruido3(vec3(giro, s * 5.0 - TIME * (7.0 + forca * 5.0), 0.0));
	estria = smoothstep(0.35, 0.95, estria);
	float espuma = ruido3(vec3(UV.x * 23.0, s * 11.0 - TIME * 13.0, 3.7));
	float corpo = pow(nv, 0.8) * pow(1.0 - s, 1.6) * smoothstep(0.0, 0.06, s);
	float k = corpo * ponta * (0.18 + estria * 0.6 + espuma * 0.2) * forca;
	ALBEDO = mix(cor, vec3(0.9, 0.97, 1.0), estria * 0.5) * k * 0.75;
}
"""

const BIOLUMINESCENTE := """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;
float q2(float x) { return x * x; }
uniform vec3 cor : source_color = vec3(0.6, 0.3, 1.0);
uniform vec3 cor_brilho : source_color = vec3(0.3, 0.8, 1.0);
uniform float pulso_vel = 2.0;
void fragment() {
	float f = q2(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0));
	float pulso = 0.6 + 0.4 * sin(TIME * pulso_vel + UV.y * 10.0);
	ALBEDO = cor * 0.35;
	EMISSION = cor_brilho * (f * 2.2 + 0.25) * pulso;
	ALPHA = 0.4 + f * 0.55;
	ROUGHNESS = 0.2;
}
"""

const NUVEM_NEBULOSA := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(0.8, 0.2, 0.4);
uniform float intensidade = 0.35;
#RUIDO
varying vec3 centro;
void vertex() {
	centro = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sx, INV_VIEW_MATRIX[1] * sy, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float n = fbm3(vec3(uv * 1.6 + centro.xy * 0.013, centro.z * 0.011 + TIME * 0.03), 5);
	float a = (1.0 - smoothstep(0.0, 1.0, r)) * smoothstep(0.3, 0.75, n);
	float dist = length(centro - CAMERA_POSITION_WORLD);
	float esp = smoothstep(15.0, 70.0, dist);
	ALBEDO = cor * a * intensidade * esp;
}
"""

const VELOCIDADE := """
shader_type canvas_item;
uniform float intensidade = 0.0;
uniform vec3 cor : source_color = vec3(0.75, 0.9, 1.0);
float h11(float x) {
	return fract(sin(x * 127.1) * 43758.5453);
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	uv.x *= 1.7;
	float r = length(uv);
	float a = atan(uv.y, uv.x) / 6.28318 * 160.0;
	float id = floor(a);
	float h = h11(id);
	float faixa = smoothstep(0.55, 1.0, 1.0 - abs(fract(a) - 0.5) * 2.0);
	float mov = fract(r * 0.7 - TIME * (1.5 + h * 2.5) + h * 10.0);
	float traco = smoothstep(0.0, 0.08, mov) * (1.0 - smoothstep(0.25, 0.55, mov));
	float alfa = faixa * traco * step(0.5, h) * smoothstep(0.35, 1.2, r) * intensidade;
	COLOR = vec4(cor, alfa);
}
"""

const VINHETA := """
shader_type canvas_item;
uniform vec3 cor : source_color = vec3(1.0, 0.1, 0.05);
uniform float intensidade = 0.0;
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv * vec2(0.85, 1.0));
	float a = smoothstep(0.55, 1.35, r);
	COLOR = vec4(cor, a * intensidade);
}
"""

# -----------------------------------------------------------------------------
#  BURACO NEGRO — lente gravitacional (distorce o que está atrás) e disco
# -----------------------------------------------------------------------------
## Quad virado para a câmera. Usa a equação de lente (beta = theta - thetaE²/theta)
## para buscar a imagem do fundo deslocada: gera anel de Einstein e imagem
## espelhada, como num buraco negro de verdade.
const LENTE_GRAVITACIONAL := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
float q2(float x) { return x * x; }
uniform sampler2D tela : hint_screen_texture, filter_linear_mipmap;
uniform float raio_sombra = 0.2;
uniform float raio_einstein = 0.3;
uniform vec3 cor_quente : source_color = vec3(1.0, 0.8, 0.5);
uniform vec3 cor_fria : source_color = vec3(1.0, 0.35, 0.08);
uniform float brilho_disco = 2.5;
#RUIDO
void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sx, INV_VIEW_MATRIX[1] * sx, INV_VIEW_MATRIX[2] * sx, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	if (r > 1.0) {
		discard;
	}
	vec2 dir = uv / max(r, 0.0001);
	float desvio = raio_einstein * raio_einstein / max(r, 0.03);
	desvio *= 1.0 - smoothstep(0.5, 1.0, r);
	vec2 px = vec2(0.5 / max(abs(dFdx(UV.x)), 0.000001), 0.5 / max(abs(dFdy(UV.y)), 0.000001));
	vec2 deslocamento = -dir * desvio * px / VIEWPORT_SIZE;
	vec3 c = textureLod(tela, SCREEN_UV + deslocamento, 0.0).rgb;
	float sombra = 1.0 - smoothstep(raio_sombra * 0.96, raio_sombra * 1.02, r);
	c *= 1.0 - sombra;
	// imagem do disco de acreção curvada por cima e por baixo da sombra
	float ang = atan(uv.y, uv.x);
	float n = fbm3(vec3(cos(ang - TIME * 0.6) * 3.0, sin(ang - TIME * 0.6) * 3.0, r * 9.0), 4);
	float faixa = exp(-q2((r - raio_sombra * 1.32) / (raio_sombra * 0.2)));
	float arco = 0.45 + 0.55 * abs(uv.y / max(r, 0.0001));
	c += mix(cor_fria, cor_quente, smoothstep(0.3, 0.7, n)) * faixa * (0.3 + n) * brilho_disco * arco;
	// anel de fótons
	float anel = exp(-q2((r - raio_sombra * 1.05) / (raio_sombra * 0.045)));
	c += cor_quente * anel * 3.0;
	ALBEDO = c;
}
"""

const DISCO_ACRECAO := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
float q2(float x) { return x * x; }
uniform float interno = 0.22;
uniform vec3 cor_quente : source_color = vec3(1.0, 0.85, 0.6);
uniform vec3 cor_fria : source_color = vec3(1.0, 0.3, 0.06);
uniform float energia = 3.0;
#RUIDO
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	if (r < interno || r > 1.0) {
		discard;
	}
	float k = (r - interno) / (1.0 - interno);
	float ang = atan(uv.y, uv.x);
	float giro = ang + TIME * (1.4 / (0.25 + r * 1.5));
	vec3 q = vec3(cos(giro) * r * 3.0, sin(giro) * r * 3.0, r * 7.0);
	float n = fbm3(q * 1.6, 5);
	float faixas = 0.55 + 0.45 * sin(r * 70.0 + n * 7.0);
	vec3 tangente = normalize(vec3(-uv.y, 0.0, uv.x));
	vec3 tangente_vista = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(tangente, 0.0)).xyz);
	float doppler = 1.0 + 0.75 * dot(tangente_vista, VIEW);
	float brilho = pow(1.0 - k, 1.7) * smoothstep(0.0, 0.06, k) * (0.35 + n * 1.0) * faixas;
	vec3 c = mix(cor_fria, cor_quente, q2(1.0 - k));
	ALBEDO = c * brilho * energia * doppler;
}
"""


# -----------------------------------------------------------------------------
#  CIDADE (Ferrum)
# -----------------------------------------------------------------------------
## Fachada de prédio com janelas acesas em coordenadas do mundo (funciona em
## MultiMesh com caixas de qualquer tamanho). Teto escuro com dutos.
const PREDIO := """
shader_type spatial;
uniform vec3 cor_parede : source_color = vec3(0.16, 0.15, 0.15);
uniform vec3 cor_janela_a : source_color = vec3(1.0, 0.62, 0.25);
uniform vec3 cor_janela_b : source_color = vec3(0.35, 0.8, 1.0);
uniform float acesas = 0.42;
uniform float energia = 2.6;
uniform vec2 celula = vec2(2.4, 3.2);
#RUIDO
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = normalize(wnorm);
	vec3 tinta = COLOR.rgb;
	float sujeira = fbm3(wpos * 0.08, 3);
	if (abs(n.y) > 0.6) {
		// teto: concreto escuro com placas
		vec2 g = fract(wpos.xz * 0.25);
		float placa = step(0.06, g.x) * step(0.06, g.y);
		ALBEDO = cor_parede * tinta * (0.45 + 0.3 * placa) * (0.7 + sujeira * 0.5);
		ROUGHNESS = 0.9;
	} else {
		float u = abs(n.x) > abs(n.z) ? wpos.z : wpos.x;
		vec2 c = vec2(u, wpos.y) / celula;
		vec2 id = floor(c);
		vec2 f = fract(c);
		float jan = step(0.18, f.x) * step(f.x, 0.82) * step(0.28, f.y) * step(f.y, 0.78);
		float andar = step(0.92, f.y);
		float h = hash13(vec3(id, floor(wpos.x * 0.013) + floor(wpos.z * 0.011) * 7.0));
		float h2 = hash13(vec3(id.yx + 13.0, 3.0));
		float acesa = step(1.0 - acesas, h);
		// algumas janelas piscam (solda, telas)
		float pisca = step(0.985, h2) * step(0.5, fract(TIME * (1.5 + h2 * 3.0) + h));
		vec3 cor_j = mix(cor_janela_a, cor_janela_b, step(0.72, h2));
		vec3 parede = cor_parede * tinta * (0.75 + sujeira * 0.5) * (1.0 - andar * 0.4);
		ALBEDO = mix(parede, vec3(0.03, 0.035, 0.04), jan);
		ROUGHNESS = mix(0.85, 0.15, jan);
		METALLIC = jan * 0.6;
		float luz = jan * clamp(acesa + pisca, 0.0, 1.0) * (0.6 + 0.4 * h2);
		EMISSION = cor_j * luz * energia;
	}
}
"""

## Lago de metal derretido: crosta escura rachada boiando sobre metal incandescente.
const METAL_FUNDIDO := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 cor_quente : source_color = vec3(1.0, 0.42, 0.06);
uniform vec3 cor_branca : source_color = vec3(1.0, 0.85, 0.45);
uniform vec3 cor_crosta : source_color = vec3(0.06, 0.045, 0.04);
uniform float energia = 4.0;
#RUIDO
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz * 0.035;
	float t = TIME * 0.06;
	float n = fbm3(vec3(p + vec2(t, t * 0.4), t * 0.5), 5);
	float n2 = fbm3(vec3(p * 3.1 - vec2(t * 2.0, 0.0), t), 3);
	float crosta = smoothstep(0.47, 0.6, n + n2 * 0.18);
	float calor = 1.0 - crosta;
	float veio = 1.0 - smoothstep(0.0, 0.05, abs(n - 0.5));
	ALBEDO = mix(cor_quente * 0.3, cor_crosta, crosta);
	ROUGHNESS = mix(0.35, 0.95, crosta);
	METALLIC = 0.3;
	vec3 brilho = mix(cor_quente, cor_branca, smoothstep(0.25, 0.0, n - 0.2) * 0.8);
	EMISSION = brilho * energia * (calor * (0.55 + 0.45 * sin(TIME * 0.8 + n * 12.0)) + veio * 0.6 * crosta);
}
"""


# -----------------------------------------------------------------------------
#  ORGÂNICOS (malhas esculpidas)
# -----------------------------------------------------------------------------
## Pele de titã: variação suave de tom, poros finos, veios bioluminescentes
## discretos e brilho de borda (luz atravessando a água).
const PELE := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 cor_clara : source_color = vec3(0.4, 0.62, 0.66);
uniform vec3 cor_escura : source_color = vec3(0.12, 0.24, 0.31);
uniform vec3 cor_vinco : source_color = vec3(0.04, 0.1, 0.16);
uniform vec3 cor_veios : source_color = vec3(0.3, 1.0, 1.0);
uniform float veios = 0.14;
uniform vec3 cor_borda : source_color = vec3(0.35, 0.85, 1.0);
uniform float borda = 0.12;
uniform float escala = 0.55;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	// cor do vértice: R = oclusão gravada, G = convexidade, B = 0 quando existe
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	float n = fbm3(p_obj * escala, 4);
	float fino = ruido3(p_obj * escala * 11.0);
	float poros = ruido3(p_obj * escala * 38.0);
	vec3 c = mix(cor_escura, cor_clara, smoothstep(0.28, 0.72, n));
	c *= 0.92 + fino * 0.1 + poros * 0.05;
	c = mix(cor_vinco, c, smoothstep(0.0, 0.8, ao));
	c *= 0.92 + clamp(conv - 0.5, -0.3, 0.3) * 0.6;
	ALBEDO = c;
	AO = mix(0.25, 1.0, ao);
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = 0.42 + fino * 0.16 + (1.0 - ao) * 0.2;
	SPECULAR = 0.5;
	RIM = 0.3;
	RIM_TINT = 0.35;
	float v = 1.0 - smoothstep(0.0, 0.012, abs(fbm3(p_obj * escala * 1.6 + vec3(7.0), 4) - 0.5));
	v *= smoothstep(0.45, 0.6, fbm3(p_obj * escala * 0.7 + vec3(3.0), 3));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = cor_veios * v * veios * (0.6 + 0.4 * sin(TIME * 1.3 + n * 9.0)) + cor_borda * fres * borda * ao;
}
"""

## Barba e cabelos de espuma do mar: fios finos ao longo das mechas,
## fundo azulado nos vãos e um leve brilho de borda.
const ESPUMA := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 cor_clara : source_color = vec3(0.84, 0.94, 0.96);
uniform vec3 cor_funda : source_color = vec3(0.12, 0.3, 0.4);
uniform vec3 cor_brilho : source_color = vec3(0.35, 0.85, 1.0);
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float fios = fbm3(p_obj * vec3(7.0, 0.9, 7.0), 3);
	float fino = ruido3(p_obj * vec3(30.0, 3.0, 30.0));
	vec3 c = mix(cor_funda, cor_clara, smoothstep(0.05, 0.9, ao));
	c *= 0.8 + fios * 0.3 + fino * 0.1;
	ALBEDO = c;
	AO = mix(0.3, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = 0.55 - fino * 0.15;
	SPECULAR = 0.45;
	RIM = 0.6;
	RIM_TINT = 0.5;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = cor_brilho * fres * 0.16 * ao;
}
"""

## Metais nobres (ouro, bronze, coral polido): pátina verde nos vãos,
## quinas polidas mais claras, riscos finos e rugosidade variável.
const METAL_NOBRE := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(1.0, 0.78, 0.34);
uniform vec3 cor_patina : source_color = vec3(0.1, 0.28, 0.24);
uniform float metal = 1.0;
uniform float rugos = 0.22;
uniform float emissao = 0.12;
uniform float patina_qtd = 0.85;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	float n = fbm3(p_obj * 1.7, 4);
	float risco = ruido3(p_obj * vec3(40.0, 4.0, 40.0));
	float patina = (1.0 - smoothstep(0.1, 0.7, ao)) * smoothstep(0.3, 0.6, n + 0.15) * patina_qtd;
	vec3 c = mix(cor, cor_patina, patina);
	c *= 0.85 + n * 0.25;
	float quina = smoothstep(0.55, 0.85, conv);
	c = mix(c, min(cor * 1.3, vec3(1.0)), quina * 0.45);
	ALBEDO = c;
	METALLIC = mix(metal, 0.15, patina);
	ROUGHNESS = clamp(rugos + (1.0 - quina) * 0.1 + risco * 0.08 + patina * 0.5, 0.05, 1.0);
	AO = mix(0.2, 1.0, ao);
	AO_LIGHT_AFFECT = 0.5;
	EMISSION = cor * emissao * ao;
}
"""

## Escamas sobrepostas. Com "cilindrico" as coordenadas saem da posição
## (ângulo em volta do eixo Y e altura): serve para malhas sem UV.
const ESCAMAS := """
shader_type spatial;
uniform vec3 cor_a : source_color = vec3(0.16, 0.5, 0.46);
uniform vec3 cor_b : source_color = vec3(0.04, 0.17, 0.2);
uniform vec3 cor_brilho : source_color = vec3(0.3, 1.0, 0.85);
uniform vec2 repeticao = vec2(16.0, 3.0);
uniform bool cilindrico = false;
uniform float voltas = 24.0;
uniform float altura = 0.55;
uniform bool geometrico = false;
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
#RUIDO
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	if (geometrico) {
		// o relevo é da escultura: AO gravado escurece o encaixe de cada
		// escama, a convexidade acende a borda livre; iridescência pelo ângulo
		float conv = mix(0.5, COLOR.g, tem);
		float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float var_ = ruido3(p_obj * 1.7) * 0.5 + ruido3(p_obj * 5.3) * 0.25;
		vec3 base = mix(cor_b, cor_a, smoothstep(0.25, 0.95, ao) * (0.75 + var_ * 0.5));
		vec3 irid = 0.5 + 0.5 * cos(6.2831 * (vec3(0.0, 0.33, 0.67) + nv * 0.8 + var_ * 0.4));
		base = mix(base, base * (0.6 + irid * 0.8), 0.35);
		float borda = smoothstep(0.55, 0.85, conv);
		base += cor_brilho * borda * 0.08;
		ALBEDO = base * mix(0.3, 1.0, ao);
		METALLIC = 0.5;
		ROUGHNESS = mix(0.5, 0.22, borda) + var_ * 0.1;
		SPECULAR = 0.65;
		RIM = 0.35;
		RIM_TINT = 0.6;
		AO = mix(0.15, 1.0, ao);
		AO_LIGHT_AFFECT = 0.5;
		EMISSION = cor_brilho * borda * 0.06 * ao;
	} else {
	vec2 g = UV * repeticao;
	if (cilindrico) {
		g = vec2((atan(p_obj.x, p_obj.z) / 6.2831853 + 0.5) * voltas, -p_obj.y / altura);
	}
	float fila = floor(g.y);
	g.x += mod(fila, 2.0) * 0.5;
	vec2 f = fract(g) - vec2(0.5, 0.15);
	// escama em "U": topo coberto pela fila de cima, borda de baixo arredondada
	float d = length(f * vec2(1.0, 0.8));
	float escama = smoothstep(0.62, 0.5, d);
	float sombra = smoothstep(0.2, 0.75, f.y + 0.15);
	float borda = smoothstep(0.44, 0.55, d) * smoothstep(0.66, 0.56, d);
	vec3 c = mix(cor_b, cor_a, (0.55 + 0.45 * escama) * (1.0 - sombra * 0.45));
	c *= mix(0.35, 1.0, ao);
	ALBEDO = c;
	METALLIC = 0.45;
	ROUGHNESS = mix(0.55, 0.25, escama);
	SPECULAR = 0.6;
	RIM = 0.3;
	RIM_TINT = 0.5;
	AO = mix(0.25, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
	EMISSION = cor_brilho * borda * 0.1 * ao;
}
}
"""

# -----------------------------------------------------------------------------
#  TECIDO — capa e saiote de corte real. A malha leva nas cores dos vértices:
#  R = u (largura), G = v (queda), B = lado (1 fora / 0 forro), A = oclusão.
#  A barra bordada a ouro, o forro carmim e a ondulação na água saem daqui.
# -----------------------------------------------------------------------------
const TECIDO := """
shader_type spatial;
uniform vec3 cor_fora : source_color = vec3(0.018, 0.06, 0.1);
uniform vec3 cor_brilho_fora : source_color = vec3(0.08, 0.32, 0.42);
uniform vec3 cor_forro : source_color = vec3(0.2, 0.02, 0.04);
uniform vec3 cor_ouro : source_color = vec3(0.98, 0.74, 0.34);
uniform float largura = 1.0;
uniform float onda = 0.55;
uniform vec3 dir_onda = vec3(0.0, 0.0, 1.0);
uniform bool emblema = false;
varying vec2 uv_t;
varying float lado;
varying float oclusao;
#RUIDO
void vertex() {
	uv_t = COLOR.rg;
	lado = COLOR.b;
	oclusao = COLOR.a;
	float v = COLOR.g;
	float w = v * v;
	float t = TIME;
	float a = sin(t * 1.25 + v * 5.5 + COLOR.r * 4.0) * 0.55 + sin(t * 0.7 + v * 2.2 + COLOR.r * 1.3) * 0.45;
	VERTEX += dir_onda * a * onda * w;
	VERTEX.x += sin(t * 0.85 + v * 3.1 + 1.3) * onda * 0.45 * w;
}
float faixa(float d, float a, float b, float aa) {
	return smoothstep(a - aa, a, d) * (1.0 - smoothstep(b, b + aa, d));
}
// tridente estilizado (bordado do saiote)
float tridente(vec2 p) {
	float h = 1.0 - smoothstep(0.012, 0.018, abs(p.x)) ;
	h *= step(-0.32, p.y) * step(p.y, 0.2);
	float travessa = (1.0 - smoothstep(0.012, 0.02, abs(p.y - 0.12))) * step(abs(p.x), 0.11);
	float dentes = 0.0;
	for (int i = -1; i <= 1; i++) {
		float x = float(i) * 0.105;
		float alt = (i == 0) ? 0.34 : 0.28;
		float lin = (1.0 - smoothstep(0.011, 0.017, abs(p.x - x))) * step(0.12, p.y) * step(p.y, alt);
		float pt = 1.0 - smoothstep(0.0, 0.03, abs(p.x - x) - (alt + 0.06 - p.y) * 0.4);
		pt *= step(alt, p.y) * step(p.y, alt + 0.06);
		dentes = max(dentes, max(lin, pt));
	}
	float anel = faixa(length(p - vec2(0.0, 0.02)), 0.48, 0.5, 0.006);
	return max(max(h, travessa), max(dentes, anel));
}
void fragment() {
	vec2 uv = uv_t;
	float fora = step(0.5, lado);
	// distância à borda (lados e barra), em unidades de v
	float ds = min(uv.x, 1.0 - uv.x) * largura;
	float db = 1.0 - uv.y;
	float d = min(ds, db);
	float s = (ds < db) ? uv.y : uv.x * largura;
	// barra bordada: dois filetes e uma onda grega entre eles
	float onda_g = 0.032 + 0.009 * sin(s * 6.2831 / 0.05);
	float ouro = max(faixa(d, 0.008, 0.013, 0.002), faixa(d, 0.053, 0.058, 0.002));
	ouro = max(ouro, 1.0 - smoothstep(0.0025, 0.0045, abs(d - onda_g)));
	ouro *= step(0.0015, d);
	if (emblema) {
		vec2 pe = vec2((uv.x - 0.5) * largura, 0.33 - uv.y) / 0.3;
		ouro = max(ouro, tridente(pe) * step(length(pe), 0.52));
	}
	ouro *= fora;
	// trama do tecido e damasco discreto de escamas
	vec2 tr = vec2(uv.x * largura, uv.y) * 900.0;
	float trama = (sin(tr.x) * sin(tr.y)) * 0.5 + 0.5;
	vec2 dm = vec2(uv.x * largura, uv.y) * 22.0;
	dm.x += mod(floor(dm.y), 2.0) * 0.5;
	float esc = length((fract(dm) - vec2(0.5, 0.2)) * vec2(1.0, 0.8));
	float damasco = (smoothstep(0.5, 0.46, esc) - smoothstep(0.42, 0.38, esc)) * fora;
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float veludo = pow(1.0 - nv, 2.2);
	vec3 base = mix(cor_forro, mix(cor_fora, cor_brilho_fora, veludo * 0.9), fora);
	base *= 0.9 + trama * 0.12 + ruido3(vec3(uv * vec2(largura, 1.0) * 40.0, 1.0)) * 0.1;
	base = mix(base, base * 1.6 + cor_brilho_fora * 0.05, damasco * 0.35);
	float ao = mix(0.25, 1.0, oclusao);
	ALBEDO = mix(base, cor_ouro, ouro) * ao;
	METALLIC = ouro * 0.9;
	ROUGHNESS = mix(0.78 - veludo * 0.2, 0.3, ouro);
	SPECULAR = mix(0.35, 0.7, ouro);
	RIM = 0.45 * (1.0 - ouro);
	RIM_TINT = 0.6;
	AO = ao;
	AO_LIGHT_AFFECT = 0.5;
	EMISSION = cor_ouro * ouro * 0.05 + cor_brilho_fora * veludo * 0.04 * fora;
	BACKLIGHT = mix(cor_forro, cor_brilho_fora, fora) * 0.25;
}
"""

# -----------------------------------------------------------------------------
#  MEMBRANA — barbatanas: translúcida contra a luz, raios realçados pela
#  convexidade gravada, borda bioluminescente.
# -----------------------------------------------------------------------------
const MEMBRANA := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 cor_raiz : source_color = vec3(0.05, 0.22, 0.26);
uniform vec3 cor_borda : source_color = vec3(0.25, 0.75, 0.8);
uniform vec3 cor_brilho : source_color = vec3(0.3, 1.0, 0.9);
varying vec3 p_obj;
#RUIDO
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	float raio = smoothstep(0.55, 0.8, conv);
	float vinco = smoothstep(0.45, 0.2, conv);
	float n = ruido3(p_obj * 2.3) * 0.6 + ruido3(p_obj * 9.0) * 0.4;
	vec3 c = mix(cor_raiz, cor_borda, 0.35 + n * 0.4);
	c = mix(c, cor_raiz * 0.6, raio * 0.6);
	c *= 1.0 - vinco * 0.35;
	float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	ALBEDO = c * mix(0.35, 1.0, ao);
	METALLIC = 0.1;
	ROUGHNESS = 0.35 + n * 0.2;
	SPECULAR = 0.6;
	RIM = 0.5;
	RIM_TINT = 0.7;
	AO = mix(0.3, 1.0, ao);
	BACKLIGHT = cor_borda * 0.7;
	EMISSION = cor_brilho * (pow(1.0 - nv, 3.0) * 0.18 + raio * 0.03) * ao;
}
"""

# Material neutro de conferência: usa a oclusão gravada nas cores (modo
# "ao_conv": R = oclusão, B = 0; modo "cinza": RGB = oclusão).
const VITRINE_AO := """
shader_type spatial;
uniform vec3 cor : source_color = vec3(0.6);
void fragment() {
	float ao = (COLOR.b < 0.5) ? COLOR.r : COLOR.g;
	ALBEDO = cor * mix(0.3, 1.0, ao);
	ROUGHNESS = 0.6;
	AO = mix(0.3, 1.0, ao);
}
"""


# -----------------------------------------------------------------------------
#  SUPERFÍCIE DURA (naves e robôs esculpidos em modelos3d/naves.glb)
# -----------------------------------------------------------------------------
## Casco de nave/robô: pintura sobre metal. Lê a oclusão gravada (COLOR.r)
## para a fuligem dos vincos e a convexidade (COLOR.g) para o desgaste das
## quinas, que mostra o metal por baixo da tinta. Linhas de painel e
## rebites procedurais no espaço do objeto (triplanar), tom levemente
## diferente em cada painel, ventre em outra cor, brilho de borda e
## emissão opcional nas linhas de painel (inimigos) ou na peça inteira.
## paleta = true: várias tintas na mesma malha (uma chamada de desenho); o
## alfa da cor do vértice escolhe a tinta i, lida de pal_cor/pal_ven/
## pal_emi/pal_mat[i] (montadas por ModelosNaves._paleta).
const CASCO := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(0.85, 0.87, 0.9);
uniform vec3 cor_ventre : source_color = vec3(0.85, 0.87, 0.9);
uniform vec3 cor_metal : source_color = vec3(0.62, 0.64, 0.68);
uniform float metal : hint_range(0.0, 1.0) = 0.2;
uniform float rugos : hint_range(0.0, 1.0) = 0.38;
uniform float desgaste : hint_range(0.0, 2.0) = 0.7;
uniform float sujeira : hint_range(0.0, 1.0) = 0.5;
uniform float paineis : hint_range(0.0, 1.0) = 0.6;
uniform float escala_painel = 2.2;
uniform float variacao : hint_range(0.0, 0.3) = 0.05;
uniform vec3 cor_emissao : source_color = vec3(1.0, 0.25, 0.1);
uniform float emissao = 0.0;
uniform float emissao_base = 0.0;
uniform float pulso = 0.0;
uniform vec3 cor_borda : source_color = vec3(0.4, 0.7, 1.0);
uniform float borda = 0.0;
// Paleta: várias tintas numa malha só (uma chamada de desenho). A tinta de
// cada vértice vem do alfa da cor: índice = (255 - alfa) / 16. Cores lineares.
uniform bool paleta = false;
uniform vec4 pal_cor[16];   // rgb = tinta, a = brilho de borda
uniform vec4 pal_ven[16];   // rgb = tinta do ventre, a = variação por painel
uniform vec4 pal_emi[16];   // rgb = emissão constante, a = emissão das linhas de painel
uniform vec4 pal_mat[16];   // metal, rugosidade, painéis, desgaste (< 0: luz)
#RUIDO
varying vec3 p_obj;
varying vec3 n_obj;
varying flat int v_slot;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	v_slot = clamp(int(floor((1.0 - COLOR.a) * 15.9375 + 0.5)), 0, 15);
}
float omite(float b, float eixo) {
	return step(0.7, hash13(vec3(b, eixo, 5.3)));
}
// x = distância até a linha de painel (m), y = id do painel, z = distância ao longo da linha (rebites)
vec3 painel2(vec2 p, vec2 s, float eixo) {
	vec2 q = p * s;
	float fila = floor(q.y);
	q.x += hash13(vec3(fila, eixo, 7.7)) * 0.73 + fila * 0.37;
	vec2 c = floor(q);
	vec2 f = fract(q);
	float bx0 = c.x + fila * 31.0;
	float esq = mix(f.x, 9.0, omite(bx0, eixo));
	float dir = mix(1.0 - f.x, 9.0, omite(bx0 + 1.0, eixo));
	float dx = min(esq, dir) / s.x;
	float dy = min(f.y, 1.0 - f.y) / s.y;
	float id = bx0 - omite(bx0, eixo) + fila * 113.0 + eixo * 7.0;
	float ao_longo = dx < dy ? q.y / s.y : q.x / s.x;
	return vec3(min(dx, dy), id, ao_longo);
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	vec3 k_cor = cor;
	vec3 k_ventre = cor_ventre;
	float k_metal = metal;
	float k_rugos = rugos;
	float k_paineis = paineis;
	float k_desgaste = desgaste;
	float k_variacao = variacao;
	vec3 k_emi = cor * emissao_base;
	float k_linhas = emissao;
	float k_borda = borda;
	bool luz = false;
	if (paleta) {
		k_cor = pal_cor[v_slot].rgb;
		k_borda = pal_cor[v_slot].a;
		k_ventre = pal_ven[v_slot].rgb;
		k_variacao = pal_ven[v_slot].a;
		k_emi = pal_emi[v_slot].rgb;
		k_linhas = pal_emi[v_slot].a;
		k_metal = pal_mat[v_slot].x;
		k_rugos = pal_mat[v_slot].y;
		k_paineis = pal_mat[v_slot].z;
		k_desgaste = pal_mat[v_slot].w;
		luz = k_desgaste < 0.0;
		k_desgaste = max(k_desgaste, 0.0);
	}
	vec3 an = abs(normalize(n_obj));
	vec3 w = pow(an, vec3(6.0));
	w /= (w.x + w.y + w.z);
	vec2 s = vec2(escala_painel, escala_painel * 0.72);
	vec3 px = painel2(p_obj.zy, s, 1.0);
	vec3 py = painel2(p_obj.xz, s, 2.0);
	vec3 pz = painel2(p_obj.xy, s, 3.0);
	float dist = px.x * w.x + py.x * w.y + pz.x * w.z;
	float id = w.x > w.y ? (w.x > w.z ? px.y : pz.y) : (w.y > w.z ? py.y : pz.y);
	float ao_longo = w.x > w.y ? (w.x > w.z ? px.z : pz.z) : (w.y > w.z ? py.z : pz.z);
	float fw = max(fwidth(dist), 1e-5);
	float largura = 0.006;
	float linha = (1.0 - smoothstep(largura - fw, largura + fw, dist)) * k_paineis;
	float rebite_d = length(vec2(dist - 0.022, (fract(ao_longo * 14.0) - 0.5) / 14.0));
	float rebite = (1.0 - smoothstep(0.004 - fw, 0.004 + fw, rebite_d)) * k_paineis * 0.6;
	float n = fbm3(p_obj * 2.3, 3);
	float n_fino = ruido3(p_obj * 31.0);
	float tom = 1.0 + (hash13(vec3(id, 1.7, 9.1)) - 0.5) * 2.0 * k_variacao;
	vec3 tinta = mix(k_cor, k_ventre, smoothstep(0.05, -0.45, normalize(n_obj).y)) * tom;
	tinta *= 0.94 + n * 0.12;
	// desgaste: lascas de tinta nas quinas mostram o metal
	float quina = smoothstep(0.6, 0.85, conv);
	float lasca = smoothstep(0.74, 0.9, conv + (n_fino - 0.5) * 0.22 + (n - 0.5) * 0.1) * k_desgaste;
	lasca = clamp(lasca, 0.0, 1.0);
	// quinas chanfradas pegam mais luz (tinta mais clara no bisel)
	tinta = mix(tinta, min(tinta * 1.22 + 0.03, vec3(1.0)), quina * 0.6);
	// fuligem nos vincos
	float suj = (1.0 - ao) * sujeira * (0.55 + 0.45 * n);
	vec3 c = mix(tinta, cor_metal, lasca);
	c *= 1.0 - suj * 0.65;
	c *= 1.0 - linha * 0.6 - rebite * 0.25;
	float bat = 1.0;
	if (pulso > 0.0) {
		bat = 0.65 + 0.35 * sin(TIME * pulso + p_obj.z * 2.0);
	}
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	if (luz) {
		// lâmpada: só o brilho próprio (como um material sem sombreamento)
		ALBEDO = k_cor * 0.04;
		METALLIC = 0.0;
		ROUGHNESS = 0.3;
		AO = 1.0;
		EMISSION = k_emi;
	} else {
		ALBEDO = c;
		METALLIC = mix(k_metal, 0.92, lasca);
		float r = k_rugos + (hash13(vec3(id, 4.2, 2.2)) - 0.5) * 0.08 + n_fino * 0.05;
		r = mix(r, 0.28, lasca) + suj * 0.35 + linha * 0.25;
		ROUGHNESS = clamp(r, 0.04, 1.0);
		AO = mix(0.18, 1.0, ao) * (1.0 - linha * 0.3);
		AO_LIGHT_AFFECT = 0.45;
		vec3 emi = cor_emissao * k_linhas * linha / max(k_paineis, 0.01) * bat * ao;
		emi += k_emi * ao;
		emi += cor_borda * k_borda * fres;
		EMISSION = emi;
	}
}
"""

# -----------------------------------------------------------------------------
#  QUITINA — carapaça de inseto (malhas esculpidas): película fina iridescente
#  que muda de cor com o ângulo, verniz brilhante, pontuações finas, vincos
#  escuros pela oclusão gravada (COLOR.r) e quinas desgastadas pela
#  convexidade (COLOR.g).
# -----------------------------------------------------------------------------
const QUITINA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_clara : source_color = vec3(0.1, 0.5, 0.28);
uniform vec3 cor_escura : source_color = vec3(0.01, 0.07, 0.04);
uniform vec3 cor_quina : source_color = vec3(0.85, 0.9, 0.7);
uniform vec3 cor_brilho : source_color = vec3(0.0);
uniform float iridescencia = 0.6;
uniform float metal = 0.6;
uniform float rugos = 0.18;
uniform float escala = 1.6;
uniform float pontos = 0.35;
// brilho próprio que acompanha o relevo (olhos facetados, glândulas acesas)
uniform vec3 cor_emissao : source_color = vec3(0.0);
uniform float emissao = 0.0;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float n = fbm3(p_obj * escala, 3);
	float fino = ruido3(p_obj * escala * 26.0);
	// película fina: o matiz gira com o ângulo de visão e a espessura (ruído)
	vec3 irid = 0.5 + 0.5 * cos(6.2831 * (vec3(0.0, 0.33, 0.67) + nv * 1.15 + n * 0.45));
	vec3 c = mix(cor_escura, cor_clara, smoothstep(0.08, 0.85, ao) * (0.75 + n * 0.5));
	c = mix(c, c * (0.35 + irid * 1.3), iridescencia * (0.35 + 0.65 * (1.0 - nv)));
	// quinas polidas pelo atrito e pontuações (poros da carapaça)
	float quina = smoothstep(0.58, 0.86, conv);
	c = mix(c, c + cor_quina * 0.18, quina);
	float poro = smoothstep(0.62, 0.9, fino) * pontos;
	c *= 1.0 - poro * 0.45;
	ALBEDO = c;
	METALLIC = metal;
	ROUGHNESS = clamp(rugos + (1.0 - ao) * 0.25 + poro * 0.2 - quina * 0.06, 0.04, 1.0);
	SPECULAR = 0.75;
	RIM = 0.3;
	RIM_TINT = 0.65;
	AO = mix(0.18, 1.0, ao);
	AO_LIGHT_AFFECT = 0.5;
	EMISSION = cor_brilho * pow(1.0 - nv, 3.0) * ao + c * 0.025 * ao;
	EMISSION += cor_emissao * emissao * (0.25 + 0.75 * ao * ao) * (0.45 + 1.1 * conv);
}
"""

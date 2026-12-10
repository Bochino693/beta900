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
##
##  Duas partes:
##   PERIFERIA (0–3400 m): o cânion e as cavernas de sempre, com a fauna.
##   CAPITAL — HIEMÁLIA (3400 m até o chefe): o palácio-fortaleza de Bórea.
##   Ao sair das Galerias Profundas o cânion se endireita e é fechado por
##   uma muralha de gelo azul com o Portão da Geada; lá dentro o rio vira um
##   canal congelado entre cais de gelo: o Bairro dos Cativos (casas dos
##   Glaciais escravizados), o Portão da Espiral, a Avenida das Serpentes
##   (torres em espiral com torretas, colunas-serpente com a estátua de
##   Bórea, pontes de gelo, gaiolas de cristal com a elite dos Glaciais) e o
##   Portão do Paço, que se abre no lago congelado onde fica o Paço de
##   Bórea: a arena do chefe. A aurora se acende e a névoa fica anil.
##   Aventura (--explorar): a capital entra no ciclo, sem lago nem Paço;
##   sai-se por um portão dos fundos de volta ao cânion. Arcade: só a periferia.
## =============================================================================

const NIVEL_RIO := -4.0
const TETO_CAVERNA := 37.0
## Trechos de caverna (distância de início e fim).
const CAVERNAS := [[640.0, 1060.0], [1700.0, 2160.0], [2880.0, 3360.0], [3900.0, 4260.0]]
## Com a capital: as Galerias Profundas terminam antes (céu aberto diante da
## muralha) e a quarta caverna, que ficava onde hoje é a cidade, some.
const CAVERNAS_COM_CAPITAL := [[640.0, 1060.0], [1700.0, 2160.0], [2880.0, 3220.0]]

## --- HIEMÁLIA (posições em metros de pista; as da capital contam do portão)
const CAPITAL_INI := 3400.0
const CAP_PORTAO2 := 420.0
const CAP_PORTAO3 := 900.0
const CAP_SAIDA := 1150.0       # portão dos fundos (só na Aventura)
const LARG_CANAL := 20.0
const LARG_LAGO := 110.0
const CHAO_CIDADE := 5.0
const FUNDO_CANAL := -9.0
const RELEVO := {"t_base": 0.0, "t_amp": 0.85, "t_canyon_ini": 30.0, "t_canyon_fim": 86.0,
	"t_canyon_alt": 88.0, "t_vale": 9.0, "t_meandro": 24.0}
## Névoa, luz e céu de fora e de dentro da capital.
const NEVOA_FORA := Color(0.28, 0.38, 0.5)
const NEVOA_CAP := Color(0.18, 0.27, 0.52)
const VOL_FORA := Color(0.85, 0.92, 1.0)
const VOL_CAP := Color(0.68, 0.8, 1.0)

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

## Capital: ativa fora do Arcade; na Aventura volta a cada ciclo; o lago do
## Paço e a arena só existem no modo história.
var _cap_ativa := false
var _cap_ciclo := 0.0
var _cap_lago := false
var _k_amb := 0.0
var _k_amb_ceu := -1.0
var _paco: Node3D = null


func _tipos_para_aquecer() -> Array:
	return ["morcego_gelo", "serpe_gelo", "golem_gelo", "torre_gelo", "estilhaco_gelo", "caca", "drone", "robo", "sentinela",
		"torreta_imperial", "guarda_imperial", "sentinela_imperial", "lanca_imperial", "armada_caca"]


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
// Hiemália: o cânion se endireita, a muralha o fecha e, atrás dela, o vale
// tem chão de cidade (lajes de gelo), o canal reto e a encosta da geleira
uniform float cap_ativa = 0.0;
uniform float cap_ini = 3400.0;
uniform float cap_ciclo = 0.0;
uniform float cap_lago = 0.0;
uniform float cap_portao3 = 900.0;
uniform float cap_saida = 1150.0;
uniform float larg_canal = 20.0;
uniform float larg_lago = 110.0;
uniform float chao_cidade = 5.0;
uniform float fundo_canal = -9.0;
#RUIDO
varying vec3 wpos;
varying float inclinacao;
float dm_de(float z) {
	float d = -z;
	return cap_ciclo > 0.0 ? mod(d, cap_ciclo) : d;
}
float k_reta(float dm) {
	float k = smoothstep(cap_ini - 420.0, cap_ini - 140.0, dm);
	if (cap_ciclo > 0.0) {
		k *= 1.0 - smoothstep(cap_ciclo - 120.0, cap_ciclo - 20.0, dm);
	}
	return k * cap_ativa;
}
float k_cidade(float dm) {
	float k = smoothstep(cap_ini + 5.0, cap_ini + 110.0, dm);
	if (cap_ciclo > 0.0) {
		k *= 1.0 - smoothstep(cap_ini + cap_saida + 10.0, cap_ini + cap_saida + 110.0, dm);
	}
	return k * cap_ativa;
}
float largura(float dm) {
	return mix(larg_canal, larg_lago, cap_lago * smoothstep(cap_ini + cap_portao3 + 3.0, cap_ini + cap_portao3 + 10.0, dm));
}
float altura_canion(vec2 p, float kr) {
	float h = sin(p.x * 0.031 + sin(p.y * 0.011) * 2.0) * 3.5;
	h += sin(p.y * 0.023 + p.x * 0.012) * 3.0;
	h += sin(p.x * 0.071 - p.y * 0.052 + 1.7) * 1.4;
	h += sin(p.x * 0.13 + p.y * 0.11) * 0.6;
	h *= t_amp;
	float ax = abs(p.x + sin(p.y * 0.004) * t_meandro * (1.0 - kr));
	float c = smoothstep(t_canyon_ini, t_canyon_fim, ax);
	h += c * c * t_canyon_alt * (0.8 + 0.2 * sin(p.y * 0.017 + p.x * 0.05));
	h -= t_vale * (1.0 - smoothstep(0.0, 24.0, ax));
	return h + t_base;
}
float altura_cidade(vec2 p, float w) {
	float ax = abs(p.x);
	float h = mix(fundo_canal, chao_cidade + 0.35 * sin(p.x * 0.17 + p.y * 0.05), smoothstep(w - 1.5, w + 0.5, ax));
	float r0 = max(105.0, w + 40.0);
	float c = smoothstep(r0, r0 + 70.0, ax);
	return h + c * c * 95.0 * (0.85 + 0.15 * sin(p.y * 0.013 + p.x * 0.04));
}
float altura(vec2 p) {
	float dm = dm_de(p.y);
	float kc = k_cidade(dm);
	float h = 0.0;
	if (kc < 1.0) {
		h = altura_canion(p, k_reta(dm));
	}
	if (kc > 0.0) {
		h = mix(h, altura_cidade(p, largura(dm)), kc);
	}
	return h;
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
	// paredões: degraus partidos e blocos empurrados (fora da área de voo);
	// na cidade só a encosta da geleira (o cais e o lago ficam lisos)
	float k = smoothstep(0.22, 0.55, inc) * smoothstep(26.0, 40.0, abs(w.x));
	if (cap_ativa > 0.0) {
		float dmv = dm_de(w.z);
		float r0 = max(105.0, largura(dmv) + 40.0);
		k *= 1.0 - k_cidade(dmv) * (1.0 - smoothstep(r0 - 12.0, r0 + 4.0, abs(w.x)));
	}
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
	// Hiemália: lajes de gelo azul no chão da cidade, neve nas juntas e montes
	// de neve soprada
	float laje = 0.0;
	float monte = 0.0;
	if (cap_ativa > 0.0) {
		float kcf = k_cidade(dm_de(wpos.z));
		laje = kcf * (1.0 - smoothstep(0.05, 0.25, inclinacao)) * (1.0 - smoothstep(0.8, 2.2, abs(wpos.y - chao_cidade)));
		if (laje > 0.0) {
			vec2 q = wpos.xz / vec2(3.2, 2.4);
			q.x += floor(q.y) * 0.5;
			vec2 fq = fract(q);
			float dj = min(min(fq.x, 1.0 - fq.x) * 3.2, min(fq.y, 1.0 - fq.y) * 2.4);
			float pxl = length(fwidth(wpos.xz));
			float junta = (1.0 - smoothstep(0.05, 0.09 + pxl, dj)) * (1.0 - smoothstep(0.12, 0.35, pxl));
			float idl = hash13(vec3(floor(q), 2.0));
			vec3 cl = mix(cor_gelo_fundo * 2.6, cor_gelo * 0.95, 0.3 + idl * 0.55) * (0.88 + n2 * 0.22);
			cl = mix(cl, cor_neve * 0.9, junta * 0.85);
			monte = smoothstep(0.5, 0.66, n + sast * 0.12 - 0.04);
			cl = mix(cl, neve, monte);
			c = mix(c, cl, laje);
		}
	}
	ALBEDO = c;
	ROUGHNESS = mix(mix(mix(0.18, 0.6, faixa_rocha), 0.82, k_neve), mix(0.12, 0.85, monte), laje);
	SPECULAR = 0.55;
	// cintilação da neve
	float brilho = step(0.996, hash13(floor(wpos * 26.0) + floor(VIEW * 3.0)));
	EMISSION = vec3(0.8, 0.9, 1.0) * brilho * k_neve * mix(1.0, monte, laje) * 1.6 + vec3(0.3, 0.6, 0.85) * fr * 0.06 * (1.0 - k_neve);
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
	# Hiemália: fora do Arcade (e só com o .glb esculpido); na Aventura a
	# capital volta a cada ciclo da fase, sem o lago do Paço
	_cap_ativa = not Game.modo_arcade and ModelosCapitalGlacialis.disponivel()
	_cap_ciclo = comprimento if exploracao else 0.0
	_cap_lago = _cap_ativa and not exploracao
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
	# chão: cânion de paredões de gelo com o rio congelado no fundo (e o vale
	# da capital, com o canal reto e o lago do Paço)
	var th := TerrenoHiemalia.new()
	th.fase = self
	terreno = th
	var params: Dictionary = RELEVO.duplicate()
	terreno.configurar(params, {})
	_mat_terreno = ShaderMaterial.new()
	var st := Shader.new()
	st.code = TERRENO_GELO.replace("#RUIDO", Shaders.RUIDO)
	_mat_terreno.shader = st
	for k in params:
		_mat_terreno.set_shader_parameter(k, params[k])
	_mat_terreno.set_shader_parameter("cap_ativa", 1.0 if _cap_ativa else 0.0)
	_mat_terreno.set_shader_parameter("cap_ini", CAPITAL_INI)
	_mat_terreno.set_shader_parameter("cap_ciclo", _cap_ciclo)
	_mat_terreno.set_shader_parameter("cap_lago", 1.0 if _cap_lago else 0.0)
	_mat_terreno.set_shader_parameter("cap_portao3", CAP_PORTAO3)
	_mat_terreno.set_shader_parameter("cap_saida", CAP_SAIDA)
	_mat_terreno.set_shader_parameter("larg_canal", LARG_CANAL)
	_mat_terreno.set_shader_parameter("larg_lago", LARG_LAGO)
	_mat_terreno.set_shader_parameter("chao_cidade", CHAO_CIDADE)
	_mat_terreno.set_shader_parameter("fundo_canal", FUNDO_CANAL)
	terreno.material_override = _mat_terreno
	add_child(terreno)
	# rio congelado (mais largo com o lago do Paço)
	var rio := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(260.0 if _cap_lago else 130.0, 1100.0)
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
	# o Paço de Bórea no fim do lago congelado (arena do chefe)
	if _cap_lago:
		_criar_paco()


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
	for c in _cavernas():
		dentro = maxf(dentro, smoothstep(float(c[0]) - 40.0, float(c[0]) + 30.0, distancia) * (1.0 - smoothstep(float(c[1]) - 30.0, float(c[1]) + 40.0, distancia)))
	_caverna_k = lerpf(_caverna_k, dentro, 1.0 - exp(-2.5 * delta))
	# Hiemália: aurora acesa, névoa anil e o sol baixo enfraquecido
	if _cap_ativa:
		_k_amb = _k_ambiente(_dm(distancia))
		if absf(_k_amb - _k_amb_ceu) > 0.002:
			_k_amb_ceu = _k_amb
			_ceu_capital(_k_amb)
		_posicionar_paco()
	sol.light_energy = _sol_base * lerpf(1.0, 0.8, _k_amb) * (1.0 - _caverna_k * 0.82)
	sol.light_color = Color(0.74, 0.85, 1.0).lerp(Color(0.6, 0.74, 1.0), _k_amb)
	ambiente.ambient_light_energy = _amb_base * (1.0 - _caverna_k * 0.35)
	ambiente.fog_light_color = NEVOA_FORA.lerp(NEVOA_CAP, _k_amb).lerp(Color(0.06, 0.16, 0.26), _caverna_k)
	ambiente.volumetric_fog_albedo = VOL_FORA.lerp(VOL_CAP, _k_amb).lerp(Color(0.4, 0.75, 1.0), _caverna_k)
	_ceu.set_shader_parameter("caverna", _caverna_k)
	if _batalha:
		_batalha.visible = _caverna_k < 0.95
	if _neve:
		_neve.amount_ratio = 1.0 - _caverna_k * 0.6


## Cavernas desta partida (com a capital, as Galerias Profundas encurtam e a
## quarta caverna dá lugar à cidade).
func _cavernas() -> Array:
	return CAVERNAS_COM_CAPITAL if _cap_ativa else CAVERNAS


func _na_caverna(d: float, margem: float = 0.0) -> bool:
	for c in _cavernas():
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
	if _cap_ativa:
		_radio(2870.0, "CAPITÃ SALAZAR — 7ª ESQUADRA DA TEG",
				"Estas galerias desembocam numa muralha, {NOME}! É Hiemália, a capital de Bórea. A elite dos Glaciais está presa lá dentro, em gaiolas de cristal: solte-os e eles viram a guerra!", 8.0)
	_onda(3200.0, "morcego_gelo", "circulo", 10)
	_capsula_ev(3300.0, -6.0, 0.0)
	if not _cap_ativa:
		_eventos_fim_sem_capital()
		return
	# --- HIEMÁLIA: a capital de Bórea (elite da Armada e da guarda imperial)
	_texto(3320.0, "As muralhas de Hiemália fecham o cânion!", UI.COR_PERIGO)
	_ev(CAPITAL_INI + 6.0, _chegar_capital)
	_texto(CAPITAL_INI + 40.0, "Torretas nas torres em espiral!", UI.COR_PERIGO)
	_onda(CAPITAL_INI + 70.0, "guarda_imperial", "escolta", 3)
	_texto(CAPITAL_INI + 120.0, "Gaiolas de cristal! Liberte a elite dos Glaciais", UI.COR_SUCESSO)
	_onda(CAPITAL_INI + 180.0, "lanca_imperial", "kamikaze", 4)
	_onda(CAPITAL_INI + 230.0, "morcego_gelo", "cruzar", 6, {"lado": -1.0})
	_onda(CAPITAL_INI + 290.0, "golem_gelo", "andadores", 3)
	_onda(CAPITAL_INI + 350.0, "sentinela_imperial", "v", 7)
	_texto(CAPITAL_INI + CAP_PORTAO2 - 20.0, "Portão da Espiral — Avenida das Serpentes", UI.COR_DESTAQUE)
	_radio(CAPITAL_INI + 440.0, "CAPITÃ SALAZAR — 7ª ESQUADRA DA TEG",
			"Uma serpente de gelo enrolada em cada coluna... Bórea quer ser adorada. Derrube as torretas das torres e siga o canal, {NOME}!", 7.0)
	_onda(CAPITAL_INI + 500.0, "armada_caca", "escolta", 4)
	_item_ev(CAPITAL_INI + 560.0, "laser", 0.0, 0.0)
	_onda(CAPITAL_INI + 610.0, "lanca_imperial", "kamikaze", 5)
	_onda(CAPITAL_INI + 680.0, "serpe_gelo", "kamikaze", 4)
	_onda(CAPITAL_INI + 760.0, "estilhaco_gelo", "minas", 12)
	_onda(CAPITAL_INI + 830.0, "guarda_imperial", "escolta", 4, {"duracao": 12.0})
	if exploracao:
		# Aventura: sem o Paço nem o chefe; sai-se pelo portão dos fundos
		_onda(CAPITAL_INI + 960.0, "sentinela_imperial", "linha", 6)
		_onda(CAPITAL_INI + 1060.0, "lanca_imperial", "kamikaze", 4)
		_texto(CAPITAL_INI + CAP_SAIDA - 30.0, "Portão dos fundos: de volta ao Cânion de Gelo", UI.COR_DESTAQUE)
		return
	_texto(CAPITAL_INI + CAP_PORTAO3 - 30.0, "Portão do Paço!", UI.COR_PERIGO)
	_radio(CAPITAL_INI + 925.0, "CAPITÃ SALAZAR — 7ª ESQUADRA DA TEG",
			"Bórea acordou, {NOME}! A serpente usa a coroa dos Imperadores Supremos: a gema na testa dela controla o frio do planeta. Quebre os cristais do corpo para derrubar o escudo e mire na coroa!", 12.0)
	_texto(CAPITAL_INI + 985.0, "O lago do Paço está rachando... algo enorme se move sob o gelo", UI.COR_PERIGO)
	_ev(CAPITAL_INI + 1000.0, _rugido)
	_onda(CAPITAL_INI + 1010.0, "morcego_gelo", "v", 11, {"y": 3.0})
	_onda(CAPITAL_INI + 1070.0, "sentinela_imperial", "linha", 6)
	_item_ev(CAPITAL_INI + 1120.0, "escudo", 0.0, 0.0)
	_item_ev(CAPITAL_INI + 1150.0, "bomba", 3.0, 2.0)
	_ev(CAPITAL_INI + 1220.0, tremer.bind(0.8))


## Sem a capital (sem o .glb esculpido): o fim original da fase.
func _eventos_fim_sem_capital() -> void:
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
	# Hiemália: cidade no lugar do cânion (e sem a fauna selvagem)
	var c0 := _dm(-z0) - CAPITAL_INI
	if _cap_ativa and _na_capital(c0 + 25.0):
		_gerar_capital(raiz, z0, c0, indice)
		return
	if fauna != null and not _colosso_na_capital(indice, z0):
		fauna.gerar_trecho(raiz, indice, z0, z1)
	# a chegada à muralha fica limpa (nada encostado nela nem cruzando o vão)
	var perto_portao := _cap_ativa and c0 > -120.0 and c0 < 0.0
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
		if _junto_ao_portao(z):
			continue     # nada encostado na muralha de Hiemália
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
		var vd := r.randi() % 2
		if _junto_ao_portao(z):
			continue
		(drusas[vd] as Array).append(Transform3D(b, Vector3(x, chao + s * 0.15, z)))
	for v in 2:
		_multi_peca(raiz, "cristal%d" % v, drusas[v], {"cristal": "cristal_brilho" if caverna else "cristal", "gelo": "gelo_cenario"}, false, 300.0)
	# --- cachoeiras congeladas gigantes nos paredões (céu aberto)
	if not caverna and indice % 3 == 1 and not perto_portao:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(62.0, 72.0)
		var z := zm + r.randf_range(-15.0, 15.0)
		var s := r.randf_range(1.0, 1.35)
		var vis := Node3D.new()
		ModelosGlacialis.encaixar(vis, "cachoeira", {"gelo": "gelo_gigante"}, true)
		vis.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 * lado) * Basis.from_scale(Vector3.ONE * s), Vector3(x, terreno.altura(x * 0.82, z) - 3.0, z))
		raiz.add_child(vis)
	# --- ponte natural de gelo cruzando o cânion bem alto
	if not caverna and indice % 7 == 3 and not perto_portao:
		var vis := Node3D.new()
		ModelosGlacialis.encaixar(vis, "arco", {"gelo": "gelo_gigante"}, true)
		vis.position = Vector3(r.randf_range(-6.0, 6.0), altura_trilho + limite_y_max + r.randf_range(14.0, 26.0), zm)
		vis.rotation.y = r.randf_range(-0.25, 0.25)
		raiz.add_child(vis)
	# --- torres de perfuração da Legião, congeladas
	if indice % 6 == 2 and not perto_portao:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(30.0, 46.0)
		var vis := _ruina()
		vis.position = Vector3(x, terreno.altura(x, zm) - 1.0, zm)
		vis.rotation = Vector3(r.randf_range(-0.06, 0.06), r.randf() * TAU, r.randf_range(-0.08, 0.08))
		raiz.add_child(vis)
	# --- destroços de naves abatidas presos no gelo (marcas da guerra)
	if not caverna and indice % 4 == 0 and not perto_portao:
		_destroco(raiz, r, (-1.0 if r.randf() < 0.5 else 1.0) * r.randf_range(18.0, 44.0), zm + r.randf_range(-18.0, 18.0))
	# --- caverna: teto facetado, pingentes, colunas
	if _na_caverna(d, 0.0) or _na_caverna(d - TAM_TRECHO, 0.0):
		_teto(raiz, z0, z1, r)
	# --- obstáculos no caminho (a chegada ao portão e a saída ficam livres)
	if not trecho_livre_para_obstaculos(z0):
		return
	if _cap_ativa and ((c0 > -170.0 and c0 < 0.0) or (_cap_ciclo > 0.0 and c0 > CAP_SAIDA and c0 < CAP_SAIDA + 200.0)):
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
			var x := u * x_max + centro_canion(z)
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
	for c in _cavernas():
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
	var xc := x - centro_canion(z)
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
		print("DEPURAR glacialis d=%.0f estado=%s chefe=%s capital=%s nos=%d" % [distancia, estado, str(chefe != null and is_instance_valid(chefe)), str(_cap_ativa), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])


# =============================================================================
#  RELEVO: o cânion (que se endireita na chegada) e o vale da capital — a
#  mesma função do shader TERRENO_GELO, para pôr tudo no chão
# =============================================================================
func altura_gelo(x: float, z: float) -> float:
	var dm := _dm(-z)
	var kc := _k_cidade(dm)
	var h := 0.0
	if kc < 1.0:
		h = _altura_canion(x, z, _k_reta(dm))
	if kc > 0.0:
		h = lerpf(h, _altura_cidade(x, z, _largura(dm)), kc)
	return h


func _altura_canion(x: float, z: float, kr: float) -> float:
	var h := sin(x * 0.031 + sin(z * 0.011) * 2.0) * 3.5
	h += sin(z * 0.023 + x * 0.012) * 3.0
	h += sin(x * 0.071 - z * 0.052 + 1.7) * 1.4
	h += sin(x * 0.13 + z * 0.11) * 0.6
	h *= float(RELEVO["t_amp"])
	var ax := absf(x + sin(z * 0.004) * float(RELEVO["t_meandro"]) * (1.0 - kr))
	var c := smoothstep(float(RELEVO["t_canyon_ini"]), float(RELEVO["t_canyon_fim"]), ax)
	h += c * c * float(RELEVO["t_canyon_alt"]) * (0.8 + 0.2 * sin(z * 0.017 + x * 0.05))
	h -= float(RELEVO["t_vale"]) * (1.0 - smoothstep(0.0, 24.0, ax))
	return h + float(RELEVO["t_base"])


func _altura_cidade(x: float, z: float, w: float) -> float:
	var ax := absf(x)
	var h := lerpf(FUNDO_CANAL, CHAO_CIDADE + 0.35 * sin(x * 0.17 + z * 0.05), smoothstep(w - 1.5, w + 0.5, ax))
	var r0 := maxf(105.0, w + 40.0)
	var c := smoothstep(r0, r0 + 70.0, ax)
	return h + c * c * 95.0 * (0.85 + 0.15 * sin(z * 0.013 + x * 0.04))


## Centro do cânion (o meandro some na chegada à capital).
func centro_canion(z: float) -> float:
	return -sin(z * 0.004) * float(RELEVO["t_meandro"]) * (1.0 - _k_reta(_dm(-z)))


# --- posição na capital (a Aventura repete a fase em ciclos)
func _dm(d: float) -> float:
	return fposmod(d, _cap_ciclo) if _cap_ciclo > 0.0 else d


func _k_reta(dm: float) -> float:
	if not _cap_ativa:
		return 0.0
	var k := smoothstep(CAPITAL_INI - 420.0, CAPITAL_INI - 140.0, dm)
	if _cap_ciclo > 0.0:
		k *= 1.0 - smoothstep(_cap_ciclo - 120.0, _cap_ciclo - 20.0, dm)
	return k


func _k_cidade(dm: float) -> float:
	if not _cap_ativa:
		return 0.0
	var k := smoothstep(CAPITAL_INI + 5.0, CAPITAL_INI + 110.0, dm)
	if _cap_ciclo > 0.0:
		k *= 1.0 - smoothstep(CAPITAL_INI + CAP_SAIDA + 10.0, CAPITAL_INI + CAP_SAIDA + 110.0, dm)
	return k


func _largura(dm: float) -> float:
	if not _cap_lago:
		return LARG_CANAL
	return lerpf(LARG_CANAL, LARG_LAGO, smoothstep(CAPITAL_INI + CAP_PORTAO3 + 3.0, CAPITAL_INI + CAP_PORTAO3 + 10.0, dm))


## Luz, névoa e céu da capital (0 = cânion, 1 = dentro de Hiemália).
func _k_ambiente(dm: float) -> float:
	if not _cap_ativa:
		return 0.0
	var k := smoothstep(CAPITAL_INI - 80.0, CAPITAL_INI + 160.0, dm)
	if _cap_ciclo > 0.0:
		k *= 1.0 - smoothstep(CAPITAL_INI + CAP_SAIDA, CAPITAL_INI + CAP_SAIDA + 160.0, dm)
	return k


## O colosso da fauna nasce 360 m à frente do trecho que o sorteia (a cada 20
## trechos): se ele cairia dentro da capital, esse trecho fica sem fauna. Só
## acontece nos ciclos da Aventura; no modo história o trecho já é da cidade.
func _colosso_na_capital(indice: int, z0: float) -> bool:
	if not _cap_ativa or indice % 20 != 9:
		return false
	var c := _dm(-z0 + 360.0) - CAPITAL_INI
	return c > -100.0 and c < CAP_SAIDA + 260.0


# =============================================================================
#  HIEMÁLIA — a capital de Bórea
# =============================================================================
## Torres, estátua, ponte e gaiolas fixas de cada bairro (posição na capital,
## lado / x e altura sobre o trilho).
const CATIVOS_TORRES := [[135.0, -1.0], [315.0, 1.0]]
const CATIVOS_ESTATUA := [235.0, -1.0]
const CATIVOS_PONTE := 200.0
const CATIVOS_GAIOLAS := [[150.0, -6.0, 3.0], [330.0, 7.0, -2.0]]
const AV_TORRES := [480.0, 570.0, 660.0, 750.0, 840.0, 930.0, 1020.0, 1110.0]
const AV_ESTATUAS := [525.0, 615.0, 705.0, 795.0, 975.0, 1065.0]
const AV_PONTES := [[560.0, 9.0], [760.0, 16.0], [1000.0, 22.5]]
const AV_GAIOLAS := [[620.0, -5.0, 1.0], [830.0, 6.0, -3.0], [1080.0, 0.0, 2.0]]


func _na_capital(cm: float) -> bool:
	if cm < 0.0:
		return false
	return _cap_ciclo <= 0.0 or cm < CAP_SAIDA + 60.0


func _junto_ao_portao(z: float) -> bool:
	if not _cap_ativa:
		return false
	var c := _dm(-z) - CAPITAL_INI
	return c > -18.0 and c < 0.0


func _portoes() -> Array:
	var p := [[0.0, "externo"], [CAP_PORTAO2, "espiral"], [CAP_PORTAO3, "paco"]]
	if _cap_ciclo > 0.0:
		p.append([CAP_SAIDA, "saida"])
	return p


func _junto_de_portao(c: float, margem: float) -> bool:
	for g in _portoes():
		if absf(c - float(g[0])) < margem:
			return true
	return false


## Posição z (mundo) do ponto c da capital, no trecho que começa em z0 (c0).
func _zc(z0: float, c0: float, c: float) -> float:
	return z0 - (c - c0)


## Peças com a frente em +X: do lado esquerdo olham para o canal assim; do
## lado direito, meia volta.
func _rot_lado(lado: float) -> Basis:
	return Basis.IDENTITY if lado < 0.0 else Basis(Vector3.UP, PI)


func _por(tr: Dictionary, peca: String, b: Basis, p: Vector3) -> void:
	if not tr.has(peca):
		tr[peca] = []
	(tr[peca] as Array).append(Transform3D(b, p))


func _no_trecho(c: float, c0: float) -> bool:
	return c >= c0 and c < c0 + TAM_TRECHO


## Chegada: o cartão da capital ao passar pelo Portão da Geada.
func _chegar_capital() -> void:
	hud.mostrar_titulo("CAPITAL — HIEMÁLIA", "Palácio-fortaleza da Serpente do Inverno", 4.0)
	Game.sfx.tocar("braam", -8.0, 0.0)
	tremer(0.35)
	_clarao = 0.5
	_ceu.set_shader_parameter("clarao_dir", Vector3(0, 0.35, -1).normalized())


## Dentro de Hiemália a aurora de Bórea se acende (ciano e violeta), o
## crepúsculo fica anil e a névoa adensa. A luz do sol e a névoa seguem em
## _physics_process (misturadas com a das cavernas).
func _ceu_capital(k: float) -> void:
	_ceu.set_shader_parameter("aurora", lerpf(1.0, 2.1, k))
	_ceu.set_shader_parameter("cor_aurora_a", Color(0.15, 1.0, 0.62).lerp(Color(0.3, 0.9, 1.0), k))
	_ceu.set_shader_parameter("cor_aurora_b", Color(0.55, 0.32, 1.0).lerp(Color(0.8, 0.3, 1.0), k))
	_ceu.set_shader_parameter("cor_horizonte", Color(0.3, 0.42, 0.55).lerp(Color(0.24, 0.3, 0.52), k))
	_ceu.set_shader_parameter("cor_meio", Color(0.05, 0.11, 0.22).lerp(Color(0.06, 0.07, 0.24), k))
	_ceu.set_shader_parameter("cor_zenite", Color(0.012, 0.03, 0.075).lerp(Color(0.02, 0.018, 0.08), k))
	ambiente.fog_density = lerpf(0.0019, 0.0023, k)
	ambiente.adjustment_contrast = lerpf(1.08, 1.14, k)
	ambiente.adjustment_saturation = lerpf(1.05, 1.14, k)


## Paço de Bórea: no fim do lago congelado, com neve soprada das torres.
func _criar_paco() -> void:
	_paco = ModelosCapitalGlacialis.trono()
	_paco.name = "PacoDeBorea"
	_paco.scale = Vector3.ONE * 1.35     # domina o fim do lago, por trás da luta
	_paco.visible = false
	add_child(_paco)
	for p in [Vector3(-46.0, 80.0, 14.0), Vector3(46.0, 80.0, 14.0), Vector3(0.0, 112.0, -6.0)]:
		var vento := Efeitos.ambiente_particulas(Color(0.9, 0.95, 1.0, 0.5), 40, Vector3(6, 3, 6), 1.8, Vector3(-4.0, 0.2, 1.0), false)
		vento.position = p
		_paco.add_child(vento)


## Distância do Paço à frente da nave: parado no mundo até a arena; depois
## acompanha a nave e só se aproxima devagar (a luta não o ultrapassa).
func _l_paco(d: float) -> float:
	var a := CAPITAL_INI + 1160.0
	var l0 := 520.0
	if d <= a:
		return l0 + (a - d)
	var x := d - a
	var tau := 120.0
	return maxf(300.0, l0 - 0.05 * x - 0.95 * tau * (1.0 - exp(-x / tau)))


func _posicionar_paco() -> void:
	if _paco == null:
		return
	var vis := distancia > CAPITAL_INI + 700.0
	_paco.visible = vis
	if vis:
		_paco.position = Vector3(0, NIVEL_RIO - 1.0, trilho.position.z - _l_paco(distancia))


## Shaders da capital compilados antes de aparecerem (sem engasgo no portão).
func _aquecer_shaders() -> void:
	if _cap_ativa:
		var raiz := Node3D.new()
		add_child(raiz)
		raiz.position = trilho.position + Vector3(0, -8, -45)
		var x := -14.0
		for p in ["lampadario", "estandarte", "pedestal", "casa0"]:
			var n := Modelos.pivo(raiz, Vector3(x, 0, 0))
			n.scale = Vector3.ONE * 0.3
			ModelosCapitalGlacialis.por(n, p)
			x += 7.0
		var g := ModelosCapitalGlacialis.gaiola(0.0)
		g.position = Vector3(x, 0, 0)
		raiz.add_child(g)
		var e := ModelosCapitalGlacialis.estatua()
		e.position = Vector3(x + 6.0, 0, 0)
		e.scale = Vector3.ONE * 0.2
		raiz.add_child(e)
		get_tree().create_timer(0.3).timeout.connect(raiz.queue_free)
	super()


func _torreta(pos: Vector3) -> void:
	if arcade != null or estado != "jogando":
		return
	criar_inimigo("torreta_imperial", pos, "torre", {})


## Coluna-serpente (olha para o canal, um pouco virada para quem chega).
func _estatua(raiz: Node3D, pos: Vector3, lado: float, esc: float = 1.0) -> void:
	var e := ModelosCapitalGlacialis.estatua()
	e.position = pos
	e.rotation.y = -lado * (PI * 0.5 - 0.45)
	e.scale = Vector3.ONE * esc
	raiz.add_child(e)


## Ponte de gelo sobre o canal: passe por cima ou por baixo, conforme a altura.
func _ponte_canal(raiz: Node3D, z: float, y: float) -> void:
	var vis := Node3D.new()
	ModelosCapitalGlacialis.por(vis, "ponte", true)
	criar_obstaculo(Vector3(0, y, z), vis, [Obstaculo.caixa(Vector3(68.0, 5.4, 7.4), Vector3(0, 1.6, 0))], raiz)


## Gaiola de cristal da elite, pendurada sobre o canal e vigiada por guardas.
func _gaiola_elite(raiz: Node3D, pos: Vector3) -> void:
	if arcade != null:
		return
	var vis := ModelosCapitalGlacialis.gaiola(46.0)
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(2.5, Vector3(0, 0.2, 0))], raiz, 7.0, 8.0)
	o.pontos = 500
	o.explodir = false
	o.ao_destruir = _libertar_elite
	capsulas_criadas += 1
	var tw := vis.create_tween().set_loops()
	tw.tween_property(vis, "rotation:z", 0.05, 1.7).set_trans(Tween.TRANS_SINE)
	tw.tween_property(vis, "rotation:z", -0.05, 1.7).set_trans(Tween.TRANS_SINE)
	if estado == "jogando":
		for s in [-1.0, 1.0]:
			criar_inimigo("sentinela_imperial", pos + Vector3(s * 7.0, 2.0, 5.0), "alvo", {"amp": 1.2})


func _libertar_elite(pos: Vector3) -> void:
	_libertar(pos)
	ModelosIgnea.clarao(self, pos, 12.0, Color(0.6, 0.92, 1.0), 0.5, 2.5)


func _gerar_capital(raiz: Node3D, z0: float, c0: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var tr := {}
	var arena := _cap_lago and c0 >= CAP_PORTAO3
	var fim_cidade := CAP_SAIDA + 8.0 if _cap_ciclo > 0.0 else 1.0e9
	# --- cais do canal (peças de 25 m) e um lampadário por trecho, alternando
	for i in 2:
		var c := c0 + 12.5 + 25.0 * i
		if c > fim_cidade:
			continue
		var w := LARG_LAGO if (arena and c > CAP_PORTAO3 + 9.0) else LARG_CANAL
		for lado in [-1.0, 1.0]:
			_por(tr, "cais", _rot_lado(lado), Vector3(lado * w, 0.0, _zc(z0, c0, c)))
	var cb := c0 + 25.0
	if cb < fim_cidade and not _junto_de_portao(cb, 14.0):
		var lado_b := -1.0 if indice % 2 == 0 else 1.0
		var wb := LARG_LAGO if (arena and cb > CAP_PORTAO3 + 9.0) else LARG_CANAL
		_por(tr, "lampadario", Basis(Vector3.UP, r.randf() * TAU), Vector3(lado_b * (wb + 3.4), 6.0, _zc(z0, c0, cb)))
	# --- portões
	for g in _portoes():
		if _no_trecho(float(g[0]), c0):
			_portao(raiz, tr, _zc(z0, c0, float(g[0])), str(g[1]))
	# --- lago do Paço: cais ao longo da muralha do Portão do Paço
	if _cap_lago and _no_trecho(CAP_PORTAO3 + 9.0, c0):
		var zl := _zc(z0, c0, CAP_PORTAO3 + 9.0)
		for lado in [-1.0, 1.0]:
			for i in 4:
				_por(tr, "cais", Basis(Vector3.UP, PI * 0.5), Vector3(lado * (LARG_CANAL + 12.5 + 25.0 * i), 0.0, zl))
	# --- bairros
	if arena:
		_arena(raiz, tr, r, z0, c0)
	elif c0 < CAP_PORTAO2:
		_bairro_cativos(raiz, tr, r, z0, c0)
	elif c0 < fim_cidade:
		_avenida(raiz, tr, r, z0, c0)
	# --- uma chamada de desenho por peça e campo; sombra só nas grandes
	for peca in tr:
		var grande: bool = peca in ["muralha", "torre", "arco"]
		var alcance := 420.0 if peca in ["lampadario", "casa0", "casa1", "estandarte"] else 0.0
		ModelosCapitalGlacialis.espalhar(self, raiz, str(peca), tr[peca], grande, alcance)


## Portão: arco ogival com o leque de lâminas, muralha ao longo de X até a
## encosta, torres em espiral com torretas e estandartes congelados.
func _portao(raiz: Node3D, tr: Dictionary, z: float, tipo: String) -> void:
	# o Portão da Geada fica no leito do cânion: os pés afundam no rio congelado
	var y := NIVEL_RIO - 0.5 if tipo == "externo" else CHAO_CIDADE - 0.4
	_por(tr, "arco", Basis.IDENTITY, Vector3(0, y, z))
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			_por(tr, "estandarte", Basis(Vector3.UP, 0.0 if sz > 0.0 else PI), Vector3(sx * 13.0, y + 53.6, z + sz * 8.4))
	var lago := tipo == "paco" and _cap_lago
	var alcance := 154.0 if lago else 94.0
	var frente := Basis(Vector3.UP, -PI * 0.5)
	for lado in [-1.0, 1.0]:
		var x := 49.0
		while x - 15.0 < alcance - 1.0:
			_por(tr, "muralha", frente, Vector3(lado * x, y - 0.2, z))
			_por(tr, "estandarte", Basis.IDENTITY, Vector3(lado * x, y + 25.0, z + 5.6))
			x += 30.0
		_por(tr, "torre", Basis.IDENTITY, Vector3(lado * 40.0, y - 0.3, z + 2.0))
		if lago:
			_por(tr, "torre", Basis.IDENTITY, Vector3(lado * 140.0, y - 0.3, z + 1.0))
		_torreta(Vector3(lado * 35.4, y + 40.1, z + 3.5))
	# neve soprada do alto dos portões principais
	if tipo == "externo" or tipo == "paco":
		for lado in [-1.0, 1.0]:
			var vento := Efeitos.ambiente_particulas(Color(0.9, 0.95, 1.0, 0.45), 30, Vector3(5, 2, 5), 1.5, Vector3(-3.0 * lado, -0.3, 0.8), false)
			vento.position = Vector3(lado * 40.0, y + 50.0, z + 2.0)
			raiz.add_child(vento)


## Bairro dos Cativos: casas de gelo dos Glaciais escravizados viradas para
## o canal, duas torres com torretas, a primeira coluna-serpente, uma ponte
## alta e gaiolas.
func _bairro_cativos(raiz: Node3D, tr: Dictionary, r: RandomNumberGenerator, z0: float, c0: float) -> void:
	var dens := Game.densidade()
	for t in CATIVOS_TORRES:
		if _no_trecho(float(t[0]), c0):
			var lado := float(t[1])
			var z := _zc(z0, c0, float(t[0]))
			_por(tr, "torre", Basis.IDENTITY, Vector3(lado * 37.0, CHAO_CIDADE - 0.3, z))
			_torreta(Vector3(lado * 32.4, CHAO_CIDADE + 40.1, z + 1.0))
	if _no_trecho(float(CATIVOS_ESTATUA[0]), c0):
		_estatua(raiz, Vector3(float(CATIVOS_ESTATUA[1]) * 34.0, CHAO_CIDADE - 0.2, _zc(z0, c0, float(CATIVOS_ESTATUA[0]))), float(CATIVOS_ESTATUA[1]))
	if _no_trecho(CATIVOS_PONTE, c0):
		_ponte_canal(raiz, _zc(z0, c0, CATIVOS_PONTE), 22.5)
	for g in CATIVOS_GAIOLAS:
		if _no_trecho(float(g[0]), c0):
			_gaiola_elite(raiz, Vector3(float(g[1]), altura_trilho + float(g[2]), _zc(z0, c0, float(g[0]))))
	for fila in 2:
		var c := c0 + 12.5 + 25.0 * fila + r.randf_range(-3.0, 3.0)
		if c < 18.0 or c > CAP_PORTAO2 - 16.0:
			continue
		for lado in [-1.0, 1.0]:
			for slot in 4:
				var x := 40.0 + 20.0 * slot + r.randf_range(-2.5, 2.5)
				if r.randf() > 0.55 + 0.3 * dens or _reservado_cativos(lado, x, c):
					continue
				var tipo := "casa0" if r.randf() < 0.6 else "casa1"
				var b := Basis(Vector3.UP, lado * PI * 0.5 + r.randf_range(-0.12, 0.12))
				_por(tr, tipo, b, Vector3(lado * x, CHAO_CIDADE - 0.3, _zc(z0, c0, c)))


func _reservado_cativos(lado: float, x: float, c: float) -> bool:
	for t in CATIVOS_TORRES:
		if float(t[1]) == lado and absf(c - float(t[0])) < 16.0 and x < 58.0:
			return true
	if float(CATIVOS_ESTATUA[1]) == lado and absf(c - float(CATIVOS_ESTATUA[0])) < 14.0 and x < 52.0:
		return true
	return absf(c - CATIVOS_PONTE) < 12.0 and x < 50.0


## Avenida das Serpentes: muralhas dos dois lados do canal com estandartes,
## torres em espiral alternadas (torretas), colunas-serpente, pontes e gaiolas.
func _avenida(raiz: Node3D, tr: Dictionary, r: RandomNumberGenerator, z0: float, c0: float) -> void:
	var fim := CAP_PORTAO3 if _cap_lago else CAP_SAIDA
	var k := maxi(int(ceil((c0 - (CAP_PORTAO2 + 15.0)) / 30.0)), 0)
	while true:
		var c := CAP_PORTAO2 + 15.0 + 30.0 * k
		k += 1
		if c >= c0 + TAM_TRECHO or c + 15.0 > fim + 1.0:
			break
		if c < c0:
			continue
		var z := _zc(z0, c0, c)
		for lado in [-1.0, 1.0]:
			_por(tr, "muralha", _rot_lado(lado), Vector3(lado * 50.0, CHAO_CIDADE - 0.3, z))
			_por(tr, "estandarte", Basis(Vector3.UP, -lado * PI * 0.5), Vector3(lado * 44.6, CHAO_CIDADE + 24.8, z + r.randf_range(-6.0, 6.0)))
	for i in AV_TORRES.size():
		var c: float = AV_TORRES[i]
		if _no_trecho(c, c0) and c < fim - 20.0 and absf(c - CAP_PORTAO3) > 20.0:
			var lado := -1.0 if i % 2 == 0 else 1.0
			var z := _zc(z0, c0, c)
			_por(tr, "torre", Basis.IDENTITY, Vector3(lado * 50.0, CHAO_CIDADE - 0.3, z))
			_torreta(Vector3(lado * 45.4, CHAO_CIDADE + 40.1, z + 1.0))
	for i in AV_ESTATUAS.size():
		var c: float = AV_ESTATUAS[i]
		if _no_trecho(c, c0) and c < fim - 20.0:
			var lado := -1.0 if i % 2 == 0 else 1.0
			_estatua(raiz, Vector3(lado * 34.0, CHAO_CIDADE - 0.2, _zc(z0, c0, c)), lado)
	for p in AV_PONTES:
		if _no_trecho(float(p[0]), c0) and float(p[0]) < fim - 20.0:
			_ponte_canal(raiz, _zc(z0, c0, float(p[0])), float(p[1]))
	for g in AV_GAIOLAS:
		if _no_trecho(float(g[0]), c0) and float(g[0]) < fim - 20.0:
			_gaiola_elite(raiz, Vector3(float(g[1]), altura_trilho + float(g[2]), _zc(z0, c0, float(g[0]))))


## Arena do Paço: o lago congelado cercado pela muralha do recinto, torres em
## espiral e colunas-serpente gigantes; drusas de cristal brotam do gelo.
## Continua durante a luta.
func _arena(raiz: Node3D, tr: Dictionary, r: RandomNumberGenerator, z0: float, c0: float) -> void:
	var k := maxi(int(ceil((c0 - 915.0) / 30.0)), 0)
	while true:
		var c := 915.0 + 30.0 * k
		k += 1
		if c >= c0 + TAM_TRECHO:
			break
		if c < c0:
			continue
		for lado in [-1.0, 1.0]:
			_por(tr, "muralha", _rot_lado(lado), Vector3(lado * 140.0, CHAO_CIDADE - 0.3, _zc(z0, c0, c)))
	var kt := maxi(int(ceil((c0 - 1020.0) / 120.0)), 0)
	var ct := 1020.0 + 120.0 * kt
	if _no_trecho(ct, c0):
		var z := _zc(z0, c0, ct)
		for lado in [-1.0, 1.0]:
			_por(tr, "torre", Basis.IDENTITY, Vector3(lado * 140.0, CHAO_CIDADE - 0.3, z))
			if ct < 1260.0:
				_torreta(Vector3(lado * 135.4, CHAO_CIDADE + 40.1, z + 1.0))
	var ke := maxi(int(ceil((c0 - 970.0) / 100.0)), 0)
	var ce := 970.0 + 100.0 * ke
	if _no_trecho(ce, c0):
		var lado := -1.0 if ke % 2 == 0 else 1.0
		_estatua(raiz, Vector3(lado * 124.0, CHAO_CIDADE - 0.2, _zc(z0, c0, ce)), lado, 1.35)
	# drusas de cristal presas no lago (longe do corredor de voo)
	var drusas := [[], []]
	for i in int(4 * Game.densidade()) + 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var s := r.randf_range(2.5, 6.0)
		var b := Basis.from_euler(Vector3(r.randf_range(-0.3, 0.3), r.randf() * TAU, r.randf_range(-0.3, 0.3))) * Basis.from_scale(Vector3.ONE * s)
		var p := Vector3(lado * r.randf_range(34.0, 98.0), NIVEL_RIO + s * 0.1, _zc(z0, c0, c0 + r.randf_range(0.0, 50.0)))
		(drusas[r.randi() % 2] as Array).append(Transform3D(b, p))
	for v in 2:
		_multi_peca(raiz, "cristal%d" % v, drusas[v], {"cristal": "cristal_brilho", "gelo": "gelo_cenario"}, false, 380.0)


## Terreno da fase: a altura vem da própria fase (cânion + vale da capital).
class TerrenoHiemalia extends Terreno:
	var fase: FaseGelo

	func altura(x: float, z: float) -> float:
		return fase.altura_gelo(x, z)

	func centro_canion(z: float) -> float:
		return fase.centro_canion(z)

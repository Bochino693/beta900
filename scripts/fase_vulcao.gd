class_name FaseVulcao
extends FaseBase
## =============================================================================
##  ÍGNEA — o Planeta Vulcânico (Ato II, a Guerra Intergaláctica).
##  Voo rasante por um cânion de basalto negro sobre um rio de lava cuja
##  crosta se parte em placas. Colunas de basalto, agulhas de obsidiana,
##  vulcões em erupção no horizonte, chuva de brasas e cinzas, céu rubro com
##  nuvens de fuligem iluminadas por baixo e relâmpagos vulcânicos.
##  No alto, caças da TEG e da Armada Suprema se enfrentam; naves abatidas
##  caem em chamas e os destroços fumegam nas encostas.
##  A Legião perfura o leito de lava com suas perfuratrizes acorrentadas, e os
##  Ígneos (o povo-salamandra) estão presos em jaulas de obsidiana.
##  Chefe: IGNAR, O SENHOR DAS BRASAS, colosso de magma vassalo dos
##  Imperadores Supremos, que se ergue do rio de lava.
##
##  Duas partes:
##   PERIFERIA (0–3400 m): o cânion selvagem de sempre, com a fauna.
##   CAPITAL — CALDÁRIA (3400 m até o chefe): a cidadela de Ignar na caldeira
##   de um vulcão morto. O rio vira um canal reto entre cais de basalto; o
##   cânion é fechado por uma muralha com o portão externo; lá dentro, o Bairro
##   das Forjas, o Portão das Forjas, a Avenida dos Colossos (estátuas do
##   tirano, torres-fornalha com torretas, pontes sobre o canal, gaiolas de
##   bronze com nobres Ígneos) e o Portão do Trono, que se abre no lago de lava
##   onde fica o Trono-Fornalha: a arena do chefe.
##   Aventura (--explorar): a capital entra no ciclo, sem lago nem trono; sai-se
##   por um portão dos fundos de volta ao cânion. Arcade: só a periferia.
## =============================================================================

const NIVEL_LAVA := -2.0

## --- CALDÁRIA (posições em metros de pista; as da capital contam do portão)
const CAPITAL_INI := 3400.0
const CAP_PORTAO2 := 420.0
const CAP_PORTAO3 := 900.0
const CAP_SAIDA := 1150.0       # portão dos fundos (só na Aventura)
const LARG_CANAL := 20.0
const LARG_LAGO := 110.0
const CHAO_CIDADE := 5.0
const FUNDO_CANAL := -9.0
const RELEVO := {
	"t_base": 2.0, "t_amp": 0.9, "t_canyon_ini": 30.0, "t_canyon_fim": 88.0,
	"t_canyon_alt": 82.0, "t_vale": 12.0, "t_meandro": 22.0,
}
## Degraus de basalto nos paredões (o mesmo cálculo no shader e em GDScript).
const PASSO_TERRACO := 6.5

## Lido pelo chefe Ignar (onde fica a superfície do rio).
var nivel_lava := NIVEL_LAVA

var _mat_terreno: ShaderMaterial
var _mat_ceu: ShaderMaterial
var _mat_lava: ShaderMaterial
var _mats: Dictionary = {}
var _luz_lava: DirectionalLight3D
var _batalha: ModelosIgnea.Batalha
var _vulcoes: Array = []
var _calor: MeshInstance3D
var _relampago_cd := 5.0
var _avisou_nucleo := false
## Vida selvagem de Ígnea (null sem o .glb da fauna ou com --sem_fauna).
var fauna: FaunaIgnea = null

## Capital: ativa fora do Arcade; na Aventura volta a cada ciclo; o lago do
## trono e a arena só existem no modo história.
var _cap_ativa := false
var _cap_ciclo := 0.0
var _cap_lago := false
var _k_amb := -1.0
var _trono: Node3D = null


func _tipos_para_aquecer() -> Array:
	return ["mariposa_brasa", "salamandra", "golem_magma", "geiser", "bolha_lava", "meteoro", "drone", "robo", "sentinela",
		"torreta_imperial", "guarda_imperial", "sentinela_imperial", "lanca_imperial", "armada_caca"]


# -----------------------------------------------------------------------------
#  Terreno: a mesma função do Terreno + degraus de basalto nos paredões
# -----------------------------------------------------------------------------
const SH_TERRENO := """
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
uniform float t_base = 0.0;
uniform float t_amp = 1.0;
uniform float t_canyon_ini = 45.0;
uniform float t_canyon_fim = 110.0;
uniform float t_canyon_alt = 40.0;
uniform float t_vale = 0.0;
uniform float t_meandro = 18.0;
uniform float passo = 6.5;
uniform float nivel_lava = -2.0;
uniform vec3 cor_a : source_color = vec3(0.06, 0.053, 0.05);
uniform vec3 cor_b : source_color = vec3(0.15, 0.13, 0.12);
uniform vec3 cor_cinza : source_color = vec3(0.3, 0.28, 0.27);
uniform vec3 cor_lava : source_color = vec3(1.0, 0.3, 0.05);
// Caldária: o cânion se endireita, o portão o fecha e, atrás dele, a caldeira
// tem chão de cidade (lajes), canal reto de lava e a borda da cratera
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
#RELEVO
varying vec3 wpos;
varying vec3 wnorm;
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
float terraco(float h) {
	float t = (h + 40.0) / passo;
	float f = fract(t);
	return (floor(t) + smoothstep(0.45, 0.85, f)) * passo - 40.0;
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
	h += t_base;
	float k = smoothstep(t_canyon_ini - 8.0, t_canyon_ini + 10.0, ax);
	return mix(h, terraco(h), k * 0.9);
}
float altura_cidade(vec2 p, float w) {
	float ax = abs(p.x);
	float h = mix(fundo_canal, chao_cidade + 0.35 * sin(p.x * 0.17 + p.y * 0.05), smoothstep(w - 1.5, w + 0.5, ax));
	float r0 = max(105.0, w + 40.0);
	float c = smoothstep(r0, r0 + 70.0, ax);
	h += c * c * 95.0 * (0.85 + 0.15 * sin(p.y * 0.013 + p.x * 0.04));
	float k = smoothstep(r0 - 6.0, r0 + 12.0, ax);
	return mix(h, terraco(h), k * 0.9);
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
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = altura(w.xz);
	float e = 0.8;
	float hx = altura(w.xz + vec2(e, 0.0));
	float hz = altura(w.xz + vec2(0.0, e));
	VERTEX.y = h - MODEL_MATRIX[3].y;
	wnorm = normalize(vec3(h - hx, e, h - hz));
	NORMAL = wnorm;
	wpos = vec3(w.x, h, w.z);
}
void fragment() {
	vec3 n = normalize(wnorm);
	float incl = 1.0 - n.y;
	// lascas de rocha fraturada: cada célula tem a sua face (arestas vivas)
	vec3 v = voronoi3(wpos * vec3(0.15, 0.28, 0.15));
	vec3 jit = hash33(vec3(v.z * 91.7, v.z * 13.1, v.z * 47.3)) - 0.5;
	float parede = smoothstep(0.18, 0.55, incl);
	vec3 nf = normalize(n + jit * (0.35 + 0.75 * parede));
	float borda = smoothstep(0.0, 0.05, v.y - v.x);
	float nn = fbm3(wpos * 0.045, 4);
	float n2 = ruido3(wpos * 0.8);
	vec3 c = mix(cor_a, cor_b, smoothstep(0.3, 0.75, nn)) * (0.72 + 0.5 * fract(v.z * 7.13));
	c *= 0.85 + n2 * 0.3;
	float h = wpos.y - nivel_lava;
	float plano = 1.0 - smoothstep(0.08, 0.3, incl);
	float alto = smoothstep(6.0, 22.0, h + (nn - 0.5) * 12.0);
	c = mix(c, cor_cinza * (0.78 + n2 * 0.3), plano * alto * 0.85);
	// Caldária: lajes de basalto no chão da cidade, com cinza nos cantos
	float laje = 0.0;
	if (cap_ativa > 0.0) {
		float kcf = k_cidade(dm_de(wpos.z));
		laje = kcf * (1.0 - smoothstep(0.05, 0.25, incl)) * (1.0 - smoothstep(0.8, 2.2, abs(wpos.y - chao_cidade)));
		if (laje > 0.0) {
			vec2 q = wpos.xz / vec2(3.4, 2.6);
			q.x += floor(q.y) * 0.5;
			vec2 fq = fract(q);
			float dj = min(min(fq.x, 1.0 - fq.x) * 3.4, min(fq.y, 1.0 - fq.y) * 2.6);
			float pxl = length(fwidth(wpos.xz));
			float junta = (1.0 - smoothstep(0.05, 0.09 + pxl, dj)) * (1.0 - smoothstep(0.12, 0.35, pxl));
			float idl = hash13(vec3(floor(q), 2.0));
			vec3 cl = mix(cor_a * 1.4, cor_b * 1.25, idl) * (0.85 + n2 * 0.25);
			cl = mix(cl, cor_cinza * 0.9, smoothstep(0.42, 0.75, nn) * 0.6);
			cl *= 1.0 - junta * 0.75;
			c = mix(c, cl, laje);
			nf = normalize(mix(nf, n, laje * 0.85));
		}
	}
	c *= mix(0.3, 1.0, max(borda, laje));
	ALBEDO = c;
	ROUGHNESS = 0.86 - borda * 0.08;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(nf, 0.0)).xyz);
	// calor: margens incandescentes, fendas com magma e veios de lava antiga
	float quente = 1.0 - smoothstep(0.0, 4.5, h + (nn - 0.5) * 3.0);
	float fenda = (1.0 - borda) * smoothstep(10.0, 0.5, h);
	float veio = smoothstep(0.6, 0.66, fbm3(wpos * vec3(0.06, 0.015, 0.03), 3)) * plano * smoothstep(14.0, 2.0, h);
	float pul = 0.75 + 0.25 * sin(TIME * 1.3 + wpos.x * 0.15 + wpos.z * 0.07);
	EMISSION = cor_lava * (fenda * 2.0 + quente * 1.4 + veio * 1.1) * pul * (1.0 - laje);
}
"""


## Altura da rocha (com os degraus): a mesma função do shader, inclusive o
## cânion que se endireita e a caldeira da capital.
func altura_rocha(x: float, z: float) -> float:
	var dm := _dm(-z)
	var kc := _k_cidade(dm)
	var h := 0.0
	if kc < 1.0:
		h = _altura_canion(x, z, _k_reta(dm))
	if kc > 0.0:
		h = lerpf(h, _altura_cidade(x, z, _largura(dm)), kc)
	return h


func _terraco(h: float) -> float:
	var t := (h + 40.0) / PASSO_TERRACO
	var f := t - floorf(t)
	return (floorf(t) + smoothstep(0.45, 0.85, f)) * PASSO_TERRACO - 40.0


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
	h += float(RELEVO["t_base"])
	var ini := float(RELEVO["t_canyon_ini"])
	var k := smoothstep(ini - 8.0, ini + 10.0, ax)
	if k <= 0.0:
		return h
	return lerpf(h, _terraco(h), k * 0.9)


func _altura_cidade(x: float, z: float, w: float) -> float:
	var ax := absf(x)
	var h := lerpf(FUNDO_CANAL, CHAO_CIDADE + 0.35 * sin(x * 0.17 + z * 0.05), smoothstep(w - 1.5, w + 0.5, ax))
	var r0 := maxf(105.0, w + 40.0)
	var c := smoothstep(r0, r0 + 70.0, ax)
	h += c * c * 95.0 * (0.85 + 0.15 * sin(z * 0.013 + x * 0.04))
	var k := smoothstep(r0 - 6.0, r0 + 12.0, ax)
	if k <= 0.0:
		return h
	return lerpf(h, _terraco(h), k * 0.9)


func altura_chao(x: float, z: float) -> float:
	return maxf(altura_rocha(x, z), NIVEL_LAVA)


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


## Luz, névoa e céu da caldeira (0 = cânion, 1 = dentro da capital).
func _k_ambiente(dm: float) -> float:
	if not _cap_ativa:
		return 0.0
	var k := smoothstep(CAPITAL_INI - 80.0, CAPITAL_INI + 160.0, dm)
	if _cap_ciclo > 0.0:
		k *= 1.0 - smoothstep(CAPITAL_INI + CAP_SAIDA, CAPITAL_INI + CAP_SAIDA + 160.0, dm)
	return k


# -----------------------------------------------------------------------------
#  Ambiente
# -----------------------------------------------------------------------------
func _configurar_ambiente() -> void:
	tema = "vulcao"
	altura_trilho = 18.0
	# Caldária: fora do Arcade (e só com o .glb esculpido); na Aventura a
	# capital volta a cada ciclo da fase, sem o lago do trono
	_cap_ativa = not Game.modo_arcade and ModelosCapitalIgnea.disponivel()
	_cap_ciclo = comprimento if exploracao else 0.0
	_cap_lago = _cap_ativa and not exploracao
	# céu: noite rubra, cinzas iluminadas por baixo
	_mat_ceu = ModelosIgnea.material("ceu", {
		"cor_zenite": Color(0.028, 0.012, 0.012), "cor_horizonte": Color(0.42, 0.1, 0.03),
		"cor_nuvem": Color(0.06, 0.035, 0.03), "cor_luz_baixo": Color(1.0, 0.3, 0.07),
		"cor_chao": Color(0.1, 0.025, 0.01), "cobertura": 0.62, "deriva": 3.7,
	})
	var ceu := Sky.new()
	ceu.sky_material = _mat_ceu
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ambiente.ambient_light_energy = 0.75
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.2, 0.055, 0.025)
	ambiente.fog_density = 0.0026
	ambiente.fog_aerial_perspective = 0.25
	ambiente.fog_sky_affect = 0.3
	ambiente.fog_height = NIVEL_LAVA + 6.0
	ambiente.fog_height_density = 0.03
	ambiente.volumetric_fog_density = 0.0065
	ambiente.volumetric_fog_albedo = Color(0.7, 0.45, 0.38)
	ambiente.volumetric_fog_emission = Color(0.025, 0.006, 0.002)
	ambiente.volumetric_fog_anisotropy = 0.45
	ambiente.volumetric_fog_length = 150.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.glow_intensity = 1.0
	ambiente.glow_bloom = 0.1
	ambiente.glow_hdr_threshold = 0.9
	ambiente.adjustment_enabled = true
	ambiente.adjustment_contrast = 1.14
	ambiente.adjustment_saturation = 1.08
	# luz: o pouco do sol que atravessa as cinzas, e o rio de lava por baixo
	sol.light_color = Color(1.0, 0.6, 0.42)
	sol.light_energy = 0.8
	sol.rotation_degrees = Vector3(-42, 150, 0)
	sol.light_volumetric_fog_energy = 0.5
	_luz_lava = DirectionalLight3D.new()
	_luz_lava.light_color = Color(1.0, 0.36, 0.1)
	_luz_lava.light_energy = 1.25
	_luz_lava.rotation_degrees = Vector3(62, 10, 0)
	_luz_lava.shadow_enabled = false
	_luz_lava.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_luz_lava.light_volumetric_fog_energy = 0.75
	_luz_lava.light_specular = 0.4
	add_child(_luz_lava)
	# chão: cânion de basalto com o rio de lava no fundo (e a caldeira da capital)
	var tc := TerrenoCaldaria.new()
	tc.fase = self
	terreno = tc
	terreno.configurar(RELEVO, {"cor_baixa": Color(0.1, 0.08, 0.07), "cor_media": Color(0.1, 0.08, 0.07),
		"cor_alta": Color(0.2, 0.18, 0.17), "cor_rocha": Color(0.08, 0.07, 0.065)})
	var sh := Shader.new()
	sh.code = SH_TERRENO.replace("#RUIDO", Shaders.RUIDO).replace("#RELEVO", ModelosIgnea._RELEVO)
	_mat_terreno = ShaderMaterial.new()
	_mat_terreno.shader = sh
	for k in RELEVO:
		_mat_terreno.set_shader_parameter(k, RELEVO[k])
	_mat_terreno.set_shader_parameter("passo", PASSO_TERRACO)
	_mat_terreno.set_shader_parameter("nivel_lava", NIVEL_LAVA)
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
	terreno.material = _mat_terreno
	terreno.material_override = _mat_terreno
	add_child(terreno)
	# rio de lava
	var lava := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(240, 1100)
	pm.subdivide_width = 48
	pm.subdivide_depth = 200
	lava.mesh = pm
	_mat_lava = ModelosIgnea.material("lava", {})
	lava.material_override = _mat_lava
	lava.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lava.position = Vector3(0, NIVEL_LAVA, 0)
	add_child(lava)
	seguir_trilho(lava, -420.0)
	# brasas subindo e cinzas caindo
	var brasas := Efeitos.ambiente_particulas(Color(1.0, 0.45, 0.12, 1.0), int(260 * Game.densidade()), Vector3(42, 16, 80), 0.17, Vector3(0.4, 1.4, 0))
	brasas.position = Vector3(0, -6, -60)
	trilho.add_child(brasas)
	var cinzas := Efeitos.ambiente_particulas(Color(0.3, 0.28, 0.27, 0.75), int(340 * Game.densidade()), Vector3(45, 20, 80), 0.24, Vector3(0.8, -1.3, 0), false)
	cinzas.position = Vector3(0, 4, -60)
	trilho.add_child(cinzas)
	# materiais do cenário
	_mats = ModelosIgnea.mats_padrao().duplicate()
	_mats["crosta"] = ModelosIgnea.mat_cache("crosta_cenario", "crosta", {"calor": 1.2, "cinza": 0.55, "escala": 0.5})
	_mats["basalto"] = ModelosIgnea.mat_cache("basalto_cenario", "basalto", {"nivel_lava": NIVEL_LAVA, "escala": 0.6})
	_mats["obsidiana"] = ModelosIgnea.mat_cache("obsidiana_cenario", "obsidiana", {"escala": 0.4, "borda": 0.8})
	_criar_vulcoes()
	_criar_calor()
	# a guerra no céu
	_batalha = ModelosIgnea.Batalha.new()
	_batalha.fase = self
	_batalha.centro = Vector3(0, 120, -470)
	_batalha.faixa = Vector3(460, 50, 210)
	_batalha.chao = NIVEL_LAVA
	add_child(_batalha)
	# fauna alienígena e vida do cenário (só com o .glb esculpido)
	if FaunaIgnea.disponivel() and not Game.args.has("sem_fauna"):
		fauna = FaunaIgnea.new()
		fauna.name = "Fauna"
		fauna.fase = self
		add_child(fauna)
	# o Trono-Fornalha no fim do lago (arena do chefe)
	if _cap_lago:
		_criar_trono()


## Ondulação de calor sobre o rio (cópia da tela com deslocamento).
func _criar_calor() -> void:
	_calor = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_calor.mesh = q
	var m := ModelosIgnea.material("calor", {})
	m.render_priority = -100
	_calor.material_override = m
	_calor.extra_cull_margin = 16384.0
	_calor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_calor.position = Vector3(0, 0, -1)
	_calor.visible = Game.qualidade() >= 2  # cópia da tela: só na qualidade Alta
	camera.add_child(_calor)


## Vulcões no horizonte, cuspindo bombas de lava e colunas de cinza.
func _criar_vulcoes() -> void:
	var m := ModelosIgnea.malha("vulcao_0__rocha")
	if m == null:
		return
	var mat := ModelosIgnea.material("vulcao", {})
	for v in [[-560.0, -1750.0, 1.0], [720.0, -2150.0, 1.3], [-150.0, -2550.0, 1.55], [400.0, -1550.0, 0.7]]:
		var no := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var esc := float(v[2])
		mi.scale = Vector3(560.0, 880.0, 560.0) * esc
		mi.rotation.y = float(v[0]) * 0.01
		no.add_child(mi)
		add_child(no)
		var topo := Vector3(0, 0.49 * 880.0 * esc, 0)
		# coluna de cinzas (sem neblina: fica a quilômetros)
		var pluma := _particulas_distantes(Color(0.09, 0.065, 0.055, 0.85), 26, 14.0, Vector3(0, 9.0, 0) * esc, Vector3(4.0, 1.0, 0), 90.0 * esc, 190.0 * esc, false)
		pluma.position = topo
		no.add_child(pluma)
		var brilho := _particulas_distantes(Color(1.0, 0.4, 0.08, 1.0), 14, 3.0, Vector3(0, 14.0, 0) * esc, Vector3(0, 0, 0), 50.0 * esc, 90.0 * esc, true)
		brilho.position = topo
		no.add_child(brilho)
		var bombas := _particulas_distantes(Color(1.0, 0.55, 0.15, 1.0), 40, 5.0, Vector3(0, 110.0, 0) * esc, Vector3(0, -42.0, 0) * esc, 6.0 * esc, 14.0 * esc, true)
		bombas.position = topo
		(bombas.process_material as ParticleProcessMaterial).spread = 28.0
		bombas.one_shot = true
		bombas.explosiveness = 0.75
		bombas.emitting = false
		no.add_child(bombas)
		_vulcoes.append({"no": no, "x": float(v[0]), "z": float(v[1]), "topo": topo, "bombas": bombas, "cd": randf_range(2.0, 7.0), "esc": esc})
	_posicionar_vulcoes()


func _particulas_distantes(cor: Color, qtd: int, vida: float, vel: Vector3, grav: Vector3, t0: float, t1: float, aditivo: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = t0 * 0.3
	pm.direction = vel.normalized() if vel != Vector3.ZERO else Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = vel.length() * 0.6
	pm.initial_velocity_max = vel.length()
	pm.gravity = grav
	pm.scale_min = t0
	pm.scale_max = t1
	var g := Gradient.new()
	g.set_color(0, Color(cor.r, cor.g, cor.b, 0.0))
	g.set_color(1, Color(cor.r * 0.6, cor.g * 0.6, cor.b * 0.6, 0.0))
	g.add_point(0.1, cor)
	g.add_point(0.7, Color(cor.r * 0.8, cor.g * 0.8, cor.b * 0.8, cor.a * 0.7))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var cv := Curve.new()
	cv.add_point(Vector2(0, 0.35))
	cv.add_point(Vector2(1, 1.0))
	var ct := CurveTexture.new()
	ct.curve = cv
	pm.scale_curve = ct
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if aditivo:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(3.0, 2.2, 1.6, 1.0)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = Efeitos.textura_suave()
	m.disable_fog = true
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(int(qtd * Game.densidade()), 6)
	p.lifetime = vida
	p.preprocess = vida
	p.local_coords = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-800, -400, -800), Vector3(1600, 1600, 1600))
	return p


func _posicionar_vulcoes() -> void:
	for v in _vulcoes:
		# aproximam-se devagar (paralaxe): parecem estar a quilômetros
		var z := trilho.position.z + float(v["z"]) + distancia * 0.08
		(v["no"] as Node3D).position = Vector3(float(v["x"]), -24.0, z)


func _physics_process(delta: float) -> void:
	super(delta)
	_posicionar_vulcoes()
	if _cap_ativa:
		var k := _k_ambiente(_dm(distancia))
		if absf(k - _k_amb) > 0.002:
			_k_amb = k
			_ambiente_capital(k)
		_posicionar_trono()
	# erupções
	for v in _vulcoes:
		v["cd"] = float(v["cd"]) - delta
		if float(v["cd"]) <= 0.0:
			v["cd"] = randf_range(5.0, 12.0)
			_erupcao(v)
	# relâmpagos dentro das nuvens de cinza
	_relampago_cd -= delta
	if _relampago_cd <= 0.0:
		_relampago_cd = randf_range(3.5, 8.0)
		_relampago()
	if _calor:
		_calor.visible = Game.qualidade() >= 2
	# chefe: a batalha no céu recua e o ala avisa quando o núcleo fica exposto
	if estado == "chefe" and is_instance_valid(chefe):
		_batalha.intensidade = 0.6
		if chefe.furioso and not _avisou_nucleo:
			_avisou_nucleo = true
			_radio("{ALA} — ALA DA TEG", "A grade de obsidiana caiu! O coração de magma está exposto, {NOME}! Agora!", 6.0)


func _erupcao(v: Dictionary) -> void:
	var no := v["no"] as Node3D
	var topo: Vector3 = no.global_position + (v["topo"] as Vector3)
	var esc := float(v["esc"])
	(v["bombas"] as GPUParticles3D).restart()
	ModelosIgnea.clarao(self, topo + Vector3(0, 40.0 * esc, 0), 260.0 * esc, Color(1.0, 0.45, 0.12), 1.6, 3.0)
	# relâmpago vulcânico dentro da pluma
	if randf() < 0.5:
		_raio(topo + Vector3(randf_range(-60, 60), 120.0 * esc, 0), topo + Vector3(randf_range(-40, 40), 10.0, 0))
	Game.sfx.tocar("braam", -24.0, 0.2)


func _relampago() -> void:
	var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.12, 0.45), -1.0).normalized()
	var origem := camera.global_position
	var p := origem + dir * 900.0
	_mat_ceu.set_shader_parameter("dir_relampago", dir)
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void: _mat_ceu.set_shader_parameter("relampago", k), 1.4, 0.0, 0.45)
	ModelosIgnea.clarao(self, p, 320.0, Color(0.75, 0.75, 1.0), 0.35, 2.0)
	if randf() < 0.6:
		_raio(p + Vector3(0, 60, 0), p + Vector3(randf_range(-80, 80), -200, randf_range(-40, 40)))
	Game.sfx.tocar("explosao", -26.0, 0.3)


## Raio em zigue-zague (feixes curtos encadeados).
func _raio(a: Vector3, b: Vector3) -> void:
	var anterior := a
	var n := 6
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t)
		if i < n:
			p += Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)) * a.distance_to(b) * 0.08
		ModelosIgnea.feixe(self, anterior, p, Color(0.75, 0.8, 1.0), 5.0, 0.3, 6.0)
		anterior = p


func _radio(titulo: String, texto: String, dur: float = 8.0) -> void:
	if not is_inside_tree():
		return
	Game.sfx.tocar("alerta", -14.0, 0.0)
	hud.transmissao(Game.txt(titulo), Game.txt(texto), dur)


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(60.0, "Siga o rio de lava pelo Cânion de Basalto", Color(1.0, 0.6, 0.25))
	_onda(150.0, "mariposa_brasa", "v", 5)
	_onda(290.0, "mariposa_brasa", "linha", 6, {"y": 3.0})
	_aneis_ev(380.0, 5)
	_onda(470.0, "geiser", "torres", 4)
	_texto(530.0, "Jaulas de obsidiana! Atire para libertar os Ígneos", UI.COR_SUCESSO)
	_capsula_ev(555.0, -5.0, 3.0)
	_onda(600.0, "salamandra", "kamikaze", 3)
	_texto(700.0, "A Legião perfura o leito de lava", UI.COR_PERIGO)
	_onda(730.0, "robo", "andadores", 3)
	_item_ev(800.0, "laser", 0.0, 2.0)
	_onda(860.0, "drone", "v", 6)
	_capsula_ev(930.0, 6.0, 0.0)
	_ev(960.0, _radio.bind("{ALA} — ALA DA TEG", "Tenente {NOME}, {ALA} na escuta! Lá em cima a Armada caça tudo o que voa. Fique colad{o|a} no rio de lava que eu cubro a sua retaguarda.", 9.0))
	_onda(1000.0, "bolha_lava", "minas", 10)
	_onda(1100.0, "golem_magma", "andadores", 2)
	_onda(1200.0, "mariposa_brasa", "circulo", 8)
	_capsula_ev(1290.0, -7.0, 2.0)
	_onda(1340.0, "sentinela", "escolta", 3)
	_aneis_ev(1420.0, 6)
	_onda(1500.0, "salamandra", "kamikaze", 4)
	_ev(1580.0, _nave_abatida)
	_ev(1590.0, _radio.bind("{ALA} — ALA DA TEG", "Caça da Armada abatido! Ele vai cair bem na nossa frente, {NOME}. Desvie!", 6.0))
	_onda(1680.0, "geiser", "torres", 6)
	_item_ev(1740.0, "escudo", 0.0, 0.0)
	_capsula_ev(1780.0, 3.0, 4.0)
	_ev(1850.0, _bombas.bind(6))
	_onda(1950.0, "mariposa_brasa", "cruzar", 6, {"lado": 1.0})
	_onda(2030.0, "golem_magma", "andadores", 3)
	_onda(2120.0, "bolha_lava", "minas", 12)
	_capsula_ev(2200.0, -4.0, -2.0)
	_capsula_ev(2230.0, 7.0, 3.0)
	_onda(2260.0, "drone", "circulo", 8)
	_item_ev(2420.0, "bomba", 0.0, 2.0)
	_ev(2440.0, _radio.bind("ALMIRANTE VEGA — COMANDO DA TEG", "Esquadra Fênix, aqui é Vega. Segurem a Armada no alto. {NOME}, a sua guerra é lá embaixo: cada jaula aberta é um povo a mais do nosso lado.", 9.0))
	_texto(2500.0, "Estaleiro de perfuração da Legião à frente", UI.COR_DESTAQUE)
	_onda(2540.0, "robo", "andadores", 4)
	_onda(2600.0, "sentinela", "escolta", 4)
	_onda(2700.0, "salamandra", "kamikaze", 5)
	_capsula_ev(2760.0, 0.0, 5.0)
	_onda(2800.0, "mariposa_brasa", "v", 9)
	_aneis_ev(2880.0, 7)
	_ev(2960.0, _bombas.bind(8))
	_onda(3020.0, "golem_magma", "andadores", 4)
	_onda(3100.0, "geiser", "torres", 6)
	_item_ev(3160.0, "laser", 0.0, 0.0)
	if _cap_ativa:
		_ev(2890.0, _radio.bind("{ALA} — ALA DA TEG", "Os paredões estão ficando retos, {NOME}... é obra de pedreiro. É Caldária, a capital de Ignar! Os Ígneos são escravos nas forjas de lá: quebre as gaiolas, eles sabem lutar!", 7.0))
	else:
		_ev(3200.0, _radio.bind("{ALA} — ALA DA TEG", "Estão usando os Ígneos como escravos nas perfuratrizes. Quebre as jaulas, {NOME}: eles sabem lutar!", 7.0))
	_onda(3240.0, "drone", "cruzar", 6, {"lado": -1.0})
	_capsula_ev(3300.0, -6.0, 0.0)
	if not _cap_ativa:
		_eventos_fim_sem_capital()
		return
	# --- CALDÁRIA: a capital de Ignar (inimigos de elite da Armada e da guarda)
	_texto(3330.0, "As muralhas de Caldária fecham o cânion!", UI.COR_PERIGO)
	_ev(CAPITAL_INI + 6.0, _chegar_capital)
	_texto(CAPITAL_INI + 40.0, "Torretas nas torres-fornalha!", UI.COR_PERIGO)
	_onda(CAPITAL_INI + 70.0, "guarda_imperial", "escolta", 3)
	_texto(CAPITAL_INI + 120.0, "Gaiolas de bronze! Liberte os nobres Ígneos", UI.COR_SUCESSO)
	_onda(CAPITAL_INI + 180.0, "lanca_imperial", "kamikaze", 4)
	_ev(CAPITAL_INI + 200.0, _nave_abatida)
	_onda(CAPITAL_INI + 290.0, "golem_magma", "andadores", 3)
	_onda(CAPITAL_INI + 350.0, "sentinela_imperial", "v", 7)
	_texto(CAPITAL_INI + CAP_PORTAO2 - 20.0, "Portão das Forjas — Avenida dos Colossos", UI.COR_DESTAQUE)
	_ev(CAPITAL_INI + 440.0, _radio.bind("{ALA} — ALA DA TEG", "Estátuas de Ignar por toda parte... ele se acha um deus. Derrube as torretas e siga o canal, {NOME}!", 7.0))
	_onda(CAPITAL_INI + 500.0, "armada_caca", "escolta", 4)
	_item_ev(CAPITAL_INI + 560.0, "laser", 0.0, 0.0)
	_onda(CAPITAL_INI + 610.0, "lanca_imperial", "kamikaze", 5)
	_onda(CAPITAL_INI + 680.0, "mariposa_brasa", "circulo", 8)
	_ev(CAPITAL_INI + 760.0, _bombas.bind(8))
	_onda(CAPITAL_INI + 830.0, "guarda_imperial", "escolta", 4, {"duracao": 12.0})
	if exploracao:
		# Aventura: sem trono nem chefe; sai-se pelo portão dos fundos
		_onda(CAPITAL_INI + 960.0, "sentinela_imperial", "linha", 6)
		_onda(CAPITAL_INI + 1060.0, "lanca_imperial", "kamikaze", 4)
		_texto(CAPITAL_INI + CAP_SAIDA - 30.0, "Portão dos fundos: de volta ao Cânion de Basalto", UI.COR_DESTAQUE)
		return
	_texto(CAPITAL_INI + CAP_PORTAO3 - 30.0, "Portão do Trono!", UI.COR_PERIGO)
	_ev(CAPITAL_INI + CAP_PORTAO3 + 30.0, _radio.bind("{ALA} — ALA DA TEG", "{NOME}, o lago da fornalha... os sensores enlouqueceram. Tem algo GIGANTE se mexendo debaixo da lava!", 7.0))
	_texto(CAPITAL_INI + 980.0, "O lago de lava está fervendo...", UI.COR_PERIGO)
	_onda(CAPITAL_INI + 1000.0, "sentinela_imperial", "linha", 6)
	_item_ev(CAPITAL_INI + 1050.0, "escudo", 0.0, 0.0)
	_item_ev(CAPITAL_INI + 1080.0, "bomba", 3.0, 2.0)
	_ev(CAPITAL_INI + 1160.0, tremer.bind(0.8))
	_ev(CAPITAL_INI + 1240.0, tremer.bind(1.2))


## Sem a capital (sem o .glb): o fim original da fase, rio de lava até o chefe.
func _eventos_fim_sem_capital() -> void:
	_onda(3420.0, "salamandra", "kamikaze", 4)
	_onda(3540.0, "bolha_lava", "minas", 14)
	_ev(3600.0, _nave_abatida)
	_onda(3680.0, "sentinela", "escolta", 5, {"duracao": 12.0})
	_onda(3780.0, "golem_magma", "andadores", 4)
	_ev(3820.0, _radio.bind("{ALA} — ALA DA TEG", "{NOME}, os sensores enlouqueceram... tem algo GIGANTE se mexendo debaixo da lava!", 7.0))
	_onda(3880.0, "mariposa_brasa", "linha", 8)
	_capsula_ev(3960.0, 5.0, -2.0)
	_capsula_ev(3990.0, -5.0, 3.0)
	_onda(4060.0, "salamandra", "kamikaze", 5)
	_ev(4160.0, _bombas.bind(8))
	_onda(4250.0, "drone", "v", 9, {"y": 3.0})
	_texto(4380.0, "O rio de lava está fervendo...", UI.COR_PERIGO)
	_item_ev(4450.0, "escudo", 0.0, 0.0)
	_item_ev(4480.0, "bomba", 3.0, 2.0)
	_ev(4560.0, tremer.bind(0.8))
	_ev(4640.0, tremer.bind(1.2))


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "ignar"
	# o colosso rompe o rio de lava
	var p := Vector3(0, NIVEL_LAVA, trilho.position.z - 95.0)
	Efeitos.explosao(self, p, 8.0, tema)
	Efeitos.onda_choque(self, p, 40.0, Color(1.0, 0.45, 0.1))
	tremer(1.5)
	Game.sfx.tocar("braam", 0.0, 0.0)
	return c


func _ao_derrotar_chefe() -> void:
	get_tree().create_timer(1.2).timeout.connect(_radio.bind("{ALA} — ALA DA TEG", "Ele virou pedra fria! Os Ígneos estão saindo das jaulas, {NOME}... e a Armada está recuando! Primeira vitória da guerra!", 6.0))
	super()


# -----------------------------------------------------------------------------
#  Eventos especiais
# -----------------------------------------------------------------------------
## Erupção: bombas de lava cruzam o cânion em arco.
func _bombas(n: int) -> void:
	if estado != "jogando":
		return
	hud.aviso("ERUPÇÃO! BOMBAS DE LAVA!", UI.COR_PERIGO, 2.0)
	Game.sfx.tocar("braam", -6.0, 0.0)
	tremer(0.5)
	if not _vulcoes.is_empty():
		_erupcao(_vulcoes[0])
	for i in n:
		get_tree().create_timer(0.3 + i * 0.38, false).timeout.connect(_bomba.bind(i))


func _bomba(i: int) -> void:
	if not is_inside_tree() or estado != "jogando":
		return
	var lado := -1.0 if rng.randf() < 0.5 else 1.0
	var inicio := Vector3(lado * rng.randf_range(60.0, 110.0), altura_trilho + rng.randf_range(60.0, 95.0), trilho.position.z - rng.randf_range(240.0, 320.0))
	var t_voo := rng.randf_range(2.0, 2.6)
	var alvo := Vector3(rng.randf_range(-limite_x, limite_x), altura_trilho + rng.randf_range(limite_y_min, limite_y_max), trilho.position.z - velocidade_atual * t_voo - rng.randf_range(10.0, 40.0))
	if i % 3 == 0:
		alvo.x = jogador.position.x
	var vis := Node3D.new()
	var nm := "pedra_%d" % [0, 2][i % 2]
	ModelosIgnea.por(vis, ModelosIgnea.malhas(), nm, {"crosta": ModelosIgnea.mat_cache("crosta_met", "crosta", {"calor": 2.2, "cinza": 0.0})}, false)
	ModelosIgnea.rastro_fogo(vis, 1.0, 20)
	var s := rng.randf_range(1.6, 2.4)
	vis.scale = Vector3.ONE * s
	var o := criar_obstaculo(inicio, vis, [Obstaculo.esfera(1.05 * s)], null, 4.0, 22.0)
	o.rotacao = Vector3(rng.randf_range(-3, 3), rng.randf_range(-3, 3), 0)
	o.pontos = 60
	var topo := (inicio + alvo) * 0.5 + Vector3(0, 38.0, 0)
	var fim := alvo + (alvo - topo).normalized() * 30.0
	fim.y = NIVEL_LAVA
	var tw := o.create_tween()
	tw.tween_method(func(k: float) -> void:
		o.global_position = inicio.lerp(topo, k).lerp(topo.lerp(alvo, k), k), 0.0, 1.0, t_voo)
	tw.tween_property(o, "global_position", fim, 0.6)
	tw.tween_callback(func() -> void:
		if is_instance_valid(o) and o.is_inside_tree():
			Efeitos.explosao(self, o.global_position, 3.0, tema)
			o.queue_free())


## Caça da Armada abatido cai em chamas atravessando o caminho.
func _nave_abatida() -> void:
	if estado != "jogando":
		return
	var vis := ModelosIgnea.nave_guerra("armada_caca", 15.0)
	if vis == null:
		return
	var lado := -1.0 if rng.randf() < 0.5 else 1.0
	var inicio := Vector3(lado * 90.0, altura_trilho + 70.0, trilho.position.z - 300.0)
	var t_voo := 3.2
	var alvo := Vector3(-lado * 4.0, altura_trilho + rng.randf_range(-2.0, 3.0), trilho.position.z - velocidade_atual * t_voo - 30.0)
	var fim := alvo + (alvo - inicio).normalized() * 50.0
	fim.y = NIVEL_LAVA
	var o := criar_obstaculo(inicio, vis, [Obstaculo.esfera(5.5)], null, 6.0, 30.0)
	o.pontos = 400
	ModelosIgnea.rastro_fogo(vis, 4.0, 46).lifetime = 2.0
	vis.basis = Basis.looking_at((alvo - inicio).normalized(), Vector3.UP)
	o.rotacao = Vector3(0, 0, lado * 2.2)
	var tw := o.create_tween()
	tw.tween_property(o, "global_position", alvo, t_voo).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(o, "global_position", fim, 0.8)
	tw.tween_callback(func() -> void:
		if is_instance_valid(o) and o.is_inside_tree():
			Efeitos.explosao(self, o.global_position, 6.0, tema)
			ModelosIgnea.coluna_fumaca(self, Vector3(o.global_position.x, NIVEL_LAVA, o.global_position.z), 8.0, 60.0, 8.0)
			Game.sfx.tocar("explosao_grande", -6.0, 0.0)
			o.queue_free())
	Game.sfx.tocar("sopro", -4.0, 0.0)


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
## Espalha um modelo do ignea.glb (todas as malhas da peça) em MultiMesh.
func _espalhar(raiz: Node3D, peca: String, transforms: Array, sombra: bool, alcance: float = 0.0) -> void:
	if transforms.is_empty():
		return
	var hi := ModelosIgnea.malhas()
	var prefixo := peca + "__"
	for nome in hi:
		var s := String(nome)
		if not s.begins_with(prefixo):
			continue
		var campo := s.substr(prefixo.length()).get_slice("__", 0)
		var mi := multimesh(raiz, hi[nome], _mats.get(campo, _mats["crosta"]), transforms, [], sombra)
		if alcance > 0.0:
			mi.visibility_range_end = alcance
			mi.visibility_range_end_margin = 30.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	# Caldária: cidade no lugar do cânion (e sem a fauna selvagem)
	var c0 := _dm(-z0) - CAPITAL_INI
	if _cap_ativa and _na_capital(c0 + 25.0):
		_gerar_capital(raiz, z0, c0, indice)
		return
	if fauna != null and not _colosso_na_capital(indice, z0):
		fauna.gerar_trecho(raiz, indice, z0, z1)
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var d := -z0
	# --- órgãos de basalto (colunas hexagonais) nas margens e paredões
	var colunas := [[], [], []]
	for i in int(9 * dens) + 3:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(19.0, 95.0)
		var z := r.randf_range(z1, z0)
		var y := altura_rocha(x, z)
		if y < NIVEL_LAVA + 0.5:
			y = NIVEL_LAVA - 1.5
		var s := r.randf_range(1.6, 3.4) * (1.0 + absf(x) / 120.0)
		var sy := s * r.randf_range(0.9, 2.3)
		var b := Basis(Vector3.UP, r.randf() * TAU).rotated(Vector3.FORWARD, r.randf_range(-0.06, 0.06)) * Basis.from_scale(Vector3(s, sy, s))
		var vc := r.randi() % 3
		if fauna != null and fauna.sem_obstaculo(x, z):
			continue     # clareira da manada / caminho do colosso
		if _junto_ao_portao(z):
			continue     # nada encostado na muralha de Caldária
		(colunas[vc] as Array).append(Transform3D(b, Vector3(x, y - 0.8, z)))
	for v in 3:
		_espalhar(raiz, "colunas_%d" % v, colunas[v], true)
	# --- agulhas de obsidiana inclinadas sobre o rio
	var agulhas := [[], []]
	for i in int(6 * dens) + 1:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(17.0, 70.0)
		var z := r.randf_range(z1, z0)
		var y := maxf(altura_rocha(x, z), NIVEL_LAVA - 1.0)
		var s := r.randf_range(1.2, 3.2)
		var b := Basis(Vector3.UP, r.randf() * TAU)
		b = b.rotated(Vector3.FORWARD, lado * r.randf_range(0.1, 0.55)) * Basis.from_scale(Vector3(s, s * r.randf_range(1.0, 1.8), s))
		var va := r.randi() % 2
		if (fauna != null and fauna.sem_obstaculo(x, z)) or _junto_ao_portao(z):
			continue
		(agulhas[va] as Array).append(Transform3D(b, Vector3(x, y - 0.5, z)))
	for v in 2:
		_espalhar(raiz, "agulha_%d" % v, agulhas[v], true)
	# --- blocos de rocha e escória nas margens
	var pedras := [[], [], []]
	for i in int(12 * dens) + 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(14.0, 55.0)
		var z := r.randf_range(z1, z0)
		var y := altura_rocha(x, z)
		var s := r.randf_range(1.2, 4.5)
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)) * Basis.from_scale(Vector3(s, s * r.randf_range(0.6, 1.0), s))
		(pedras[r.randi() % 3] as Array).append(Transform3D(b, Vector3(x, maxf(y, NIVEL_LAVA) - s * 0.2, z)))
	for v in 3:
		_espalhar(raiz, "pedra_%d" % v, pedras[v], false, 360.0)
	# --- fontes de lava borbulhando no rio
	if r.randf() < 0.3:
		_fonte_lava(raiz, Vector3(r.randf_range(-40.0, 40.0), NIVEL_LAVA, r.randf_range(z1, z0)))
	# --- fumarolas nos paredões
	if r.randf() < 0.3 * dens:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(45.0, 90.0)
		var z := r.randf_range(z1, z0)
		ModelosIgnea.coluna_fumaca(raiz, Vector3(x, altura_rocha(x, z), z), 7.0, 50.0, -1.0, false)
	# --- naves abatidas da guerra caídas nas encostas
	if d > 250.0 and r.randf() < 0.16:
		_destrocos(raiz, r, (z0 + z1) * 0.5)
	# --- perfuratrizes da Legião nas margens (fundo)
	if indice % 5 == 3 and not (_cap_ativa and c0 > -80.0 and c0 < 0.0):
		var lado := -1.0 if indice % 10 == 3 else 1.0
		_perfuratriz(raiz, r, lado * r.randf_range(32.0, 46.0), (z0 + z1) * 0.5, false)
	# --- obstáculos no caminho (a chegada ao portão e a saída ficam livres)
	if not trecho_livre_para_obstaculos(z0):
		return
	if _cap_ativa and ((c0 > -170.0 and c0 < 0.0) or (_cap_ciclo > 0.0 and c0 > CAP_SAIDA and c0 < CAP_SAIDA + 200.0)):
		return
	var sorteio := r.randf()
	var zc := (z0 + z1) * 0.5
	if sorteio < 0.16:
		_pilar(raiz, r, r.randf_range(-11.0, 11.0), zc)
	elif sorteio < 0.26:
		_ponte_obsidiana(raiz, r, zc)
	elif sorteio < 0.34 and d > 600.0:
		_perfuratriz(raiz, r, r.randf_range(-9.0, 9.0), zc, true)
	elif sorteio < 0.42:
		_pilar(raiz, r, -9.5, z0 - 8.0)
		_pilar(raiz, r, 9.5, z0 - 34.0)


## A bomba também assusta (e fere) os bichos por perto.
func explodir_bomba(pos: Vector3) -> void:
	super(pos)
	if fauna != null:
		fauna.explosao(pos)


## Pilar de colunas de basalto erguendo-se da lava até acima da área de voo.
func _pilar(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var v := r.randi() % 3
	var alturas := [6.77, 7.68, 5.37]
	var topo := altura_trilho + limite_y_max + r.randf_range(4.0, 16.0)
	var alt := topo - (NIVEL_LAVA - 2.0)
	var s := r.randf_range(1.3, 1.7)
	var vis := Node3D.new()
	var piv := Modelos.pivo(vis)
	piv.scale = Vector3(s, alt / float(alturas[v]), s)
	piv.rotation.y = r.randf() * TAU
	ModelosIgnea.por(piv, ModelosIgnea.malhas(), "colunas_%d" % v, _mats)
	criar_obstaculo(Vector3(x, NIVEL_LAVA - 2.0, z), vis, [Obstaculo.cilindro(2.7 * s, alt, Vector3(0, alt * 0.5, 0))], raiz)


## Lasca gigante de obsidiana caída de paredão a paredão: passe por cima ou
## por baixo.
func _ponte_obsidiana(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var y := altura_trilho + (r.randf_range(-5.5, -2.5) if r.randf() < 0.5 else r.randf_range(2.5, 6.0))
	var comp := 96.0
	var s := r.randf_range(1.0, 1.25)
	var ang := r.randf_range(-0.2, 0.2)
	var vis := Node3D.new()
	var piv := Modelos.pivo(vis)
	piv.basis = Basis(Vector3.UP, ang) * Basis(Vector3.FORWARD, PI * 0.5) * Basis.from_scale(Vector3(s, comp / 6.5, s))
	piv.position = Vector3(cos(ang) * comp * 0.5, 0, -sin(ang) * comp * 0.5)
	ModelosIgnea.por(piv, ModelosIgnea.malhas(), "agulha_%d" % (r.randi() % 2), _mats)
	var b := Basis(Vector3.UP, ang)
	criar_obstaculo(Vector3(0, y, z), vis, [Obstaculo.caixa(Vector3(comp, 3.6 * s, 2.6 * s), Vector3.ZERO, b)], raiz)


## Perfuratriz da Legião cravada na lava (acorrentada aos paredões).
func _perfuratriz(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float, no_caminho: bool) -> void:
	var vis := Node3D.new()
	var piv := Modelos.pivo(vis)
	var s := r.randf_range(0.9, 1.15)
	piv.scale = Vector3.ONE * s
	piv.rotation.y = r.randf() * TAU if not no_caminho else r.randf_range(-0.4, 0.4)
	ModelosIgnea.por(piv, ModelosIgnea.malhas(), "perfuratriz_0", _mats, not no_caminho)
	# faíscas da broca e vapor
	var faiscas := Efeitos.ambiente_particulas(Color(1.0, 0.6, 0.2, 1.0), 30, Vector3(2.0, 0.5, 2.0), 0.3, Vector3(0, 5.0, 0))
	faiscas.lifetime = 1.4
	faiscas.preprocess = 1.4
	faiscas.position = Vector3(0, 0.5, 0)
	faiscas.visibility_aabb = AABB(Vector3(-10, -4, -10), Vector3(20, 20, 20))
	vis.add_child(faiscas)
	var vapor := Efeitos.ambiente_particulas(Color(0.25, 0.2, 0.18, 0.5), 20, Vector3(3.0, 0.5, 3.0), 6.0, Vector3(0.5, 3.0, 0), false)
	vapor.lifetime = 4.0
	vapor.preprocess = 4.0
	vapor.visibility_aabb = AABB(Vector3(-20, -4, -20), Vector3(40, 50, 40))
	vis.add_child(vapor)
	# luz piscando no alto
	var luz := Modelos.parte(vis, Modelos.quad(), ModelosIgnea.material("clarao", {"cor": Color(1.0, 0.15, 0.05), "energia": 4.0}), Vector3(0, 29.5 * s, 0), Vector3.ZERO, Vector3.ONE * 3.0)
	luz.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tw := luz.create_tween().set_loops()
	tw.tween_callback(luz.set_visible.bind(false)).set_delay(0.5)
	tw.tween_callback(luz.set_visible.bind(true)).set_delay(0.5)
	# correntes até as encostas
	for lado in [-1.0, 1.0]:
		var a := Vector3(lado * 3.0, 24.0 * s, 0)
		var b := Vector3(lado * 34.0, 30.0, r.randf_range(-10.0, 10.0))
		_corrente(vis, a, b, 2.2, 5.0)
	if no_caminho:
		var o := criar_obstaculo(Vector3(x, NIVEL_LAVA, z), vis, [Obstaculo.caixa(Vector3(9.0, 30.0, 9.0) * s, Vector3(0, 14.0 * s, 0))], raiz, 18.0, 25.0)
		o.pontos = 600
	else:
		vis.position = Vector3(x, NIVEL_LAVA, z)
		raiz.add_child(vis)


## Corrente pesada pendendo entre dois pontos (elos esculpidos em MultiMesh).
func _corrente(pai: Node3D, a: Vector3, b: Vector3, esc: float, flecha: float) -> void:
	var elo := ModelosIgnea.malha("prisao_elo__metal")
	if elo == null:
		return
	var passo := 0.24 * esc
	var n := int(a.distance_to(b) / passo)
	var tr: Array = []
	var anterior := a
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t) + Vector3(0, -sin(t * PI) * flecha, 0)
		var dir := (p - anterior)
		if dir.length() < 0.001:
			continue
		var bs := Modelos.basis_y(dir.normalized()).rotated(dir.normalized(), PI * 0.5 * float(i % 2)) * Basis.from_scale(Vector3.ONE * esc)
		tr.append(Transform3D(bs, (p + anterior) * 0.5))
		anterior = p
	multimesh(pai, elo, _mats["metal"], tr, [], false)


## Fonte de lava borbulhando (respingos em arco).
func _fonte_lava(raiz: Node3D, pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.5
	pm.direction = Vector3.UP
	pm.spread = 30.0
	pm.initial_velocity_min = 7.0
	pm.initial_velocity_max = 15.0
	pm.gravity = Vector3(0, -20.0, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	g.set_color(1, Color(0.5, 0.06, 0.01, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = Efeitos.textura_suave()
	m.albedo_color = Color(3.0, 2.0, 1.5, 1.0)
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(int(26 * Game.densidade()), 8)
	p.lifetime = 1.5
	p.preprocess = 1.5
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 14, 20))
	p.position = pos
	raiz.add_child(p)


## Destroços de uma nave abatida, fumegando na encosta.
func _destrocos(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var x := lado * r.randf_range(24.0, 62.0)
	var y := maxf(altura_rocha(x, z), NIVEL_LAVA)
	var vis := Node3D.new()
	raiz.add_child(vis)
	vis.position = Vector3(x, y - 1.2, z)
	vis.rotation = Vector3(r.randf_range(-0.5, 0.5), r.randf() * TAU, r.randf_range(-0.6, 0.6))
	var s := r.randf_range(3.2, 5.0)
	vis.scale = Vector3.ONE * s
	var hi := ModelosIgnea.malhas()
	ModelosIgnea.por(vis, hi, "casco_frag_%d" % (r.randi() % 2), _mats)
	# a treliça arrancada caída ao lado
	var tr := Modelos.pivo(vis, Vector3(r.randf_range(2.0, 3.0) * -lado, -0.2, r.randf_range(-2.0, 2.0)))
	tr.rotation = Vector3(r.randf_range(-0.4, 0.2), r.randf() * TAU, r.randf_range(-0.3, 0.3))
	tr.scale = Vector3.ONE * 0.8
	ModelosIgnea.por(tr, hi, "trelica_%d" % (r.randi() % 2), _mats, false)
	ModelosIgnea.coluna_fumaca(raiz, vis.position + Vector3(0, 2.0, 0), 7.0, 70.0)


# =============================================================================
#  CALDÁRIA — a capital de Ignar
# =============================================================================
## Torres e estátuas fixas de cada bairro (posição na capital, lado).
const FORJAS_TORRES := [[135.0, -1.0], [315.0, 1.0]]
const FORJAS_ESTATUA := [235.0, -1.0]
const FORJAS_PONTE := 200.0
const FORJAS_GAIOLAS := [[150.0, -6.0, 3.0], [330.0, 7.0, -2.0]]
const AV_TORRES := [480.0, 570.0, 660.0, 750.0, 840.0, 930.0, 1020.0, 1110.0]
const AV_ESTATUAS := [525.0, 615.0, 705.0, 795.0, 975.0, 1065.0]
const AV_PONTES := [[560.0, 9.0], [760.0, 16.0], [1000.0, 22.5]]
const AV_GAIOLAS := [[620.0, -5.0, 1.0], [830.0, 6.0, -3.0], [1080.0, 0.0, 2.0]]


## O colosso da fauna nasce 360 m à frente do trecho que o sorteia (a cada 22
## trechos): se ele cairia dentro da capital, esse trecho fica sem fauna. Só
## acontece nos ciclos da Aventura; no modo história o trecho já é da cidade.
func _colosso_na_capital(indice: int, z0: float) -> bool:
	if not _cap_ativa or indice % 22 != 11:
		return false
	var c := _dm(-z0 + 360.0) - CAPITAL_INI
	return c > -100.0 and c < CAP_SAIDA + 260.0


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
	var p := [[0.0, "externo"], [CAP_PORTAO2, "forjas"], [CAP_PORTAO3, "trono"]]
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


## Chegada: o cartão da capital ao passar pelo portão externo.
func _chegar_capital() -> void:
	hud.mostrar_titulo("CAPITAL — CALDÁRIA", "Cidadela da Caldeira de Ignar", 4.0)
	Game.sfx.tocar("braam", -8.0, 0.0)
	tremer(0.35)


## Dentro da caldeira: o ar parado das fornalhas é mais limpo que o do cânion
## (a cidade se lê de longe), a névoa fica mais quente, o sol some atrás da
## fumaça e o canal ilumina tudo por baixo.
func _ambiente_capital(k: float) -> void:
	ambiente.fog_light_color = Color(0.2, 0.055, 0.025).lerp(Color(0.26, 0.07, 0.025), k)
	ambiente.fog_density = lerpf(0.0026, 0.002, k)
	ambiente.volumetric_fog_density = lerpf(0.0065, 0.0045, k)
	ambiente.volumetric_fog_emission = Color(0.025, 0.006, 0.002).lerp(Color(0.03, 0.008, 0.002), k)
	ambiente.adjustment_contrast = lerpf(1.14, 1.2, k)
	sol.light_energy = lerpf(0.8, 0.7, k)
	sol.light_color = Color(1.0, 0.6, 0.42).lerp(Color(1.0, 0.52, 0.34), k)
	_luz_lava.light_energy = lerpf(1.25, 1.75, k)
	_mat_ceu.set_shader_parameter("cor_horizonte", Color(0.42, 0.1, 0.03).lerp(Color(0.62, 0.14, 0.03), k))
	_mat_ceu.set_shader_parameter("cor_luz_baixo", Color(1.0, 0.3, 0.07).lerp(Color(1.0, 0.42, 0.09), k))
	_mat_ceu.set_shader_parameter("cor_zenite", Color(0.028, 0.012, 0.012).lerp(Color(0.045, 0.012, 0.008), k))
	_mat_ceu.set_shader_parameter("cobertura", lerpf(0.62, 0.8, k))


## Trono-Fornalha: no fim do lago, com fumaça e brasa saindo das chaminés.
func _criar_trono() -> void:
	_trono = ModelosCapitalIgnea.trono()
	_trono.name = "TronoFornalha"
	_trono.visible = false
	add_child(_trono)
	for lado in [-1.0, 1.0]:
		var topo := Vector3(lado * 72.0, 110.0, -12.0)
		var pluma := _particulas_distantes(Color(0.08, 0.06, 0.05, 0.85), 22, 12.0, Vector3(0, 7.0, 0), Vector3(3.0, 1.0, 0), 26.0, 70.0, false)
		pluma.position = topo
		_trono.add_child(pluma)
		var brasa := _particulas_distantes(Color(1.0, 0.42, 0.1, 1.0), 12, 2.5, Vector3(0, 10.0, 0), Vector3.ZERO, 12.0, 24.0, true)
		brasa.position = topo + Vector3(0, 2.0, 0)
		_trono.add_child(brasa)
	var coroa := _particulas_distantes(Color(1.0, 0.5, 0.12, 1.0), 16, 2.0, Vector3(0, 8.0, 0), Vector3.ZERO, 9.0, 20.0, true)
	coroa.position = Vector3(0, 76.0, -4.0)
	_trono.add_child(coroa)


## Distância do trono à frente da nave: parado no mundo até a arena; depois
## acompanha a nave e só se aproxima devagar (a luta não o ultrapassa).
func _l_trono(d: float) -> float:
	var a := CAPITAL_INI + 1160.0
	var l0 := 520.0
	if d <= a:
		return l0 + (a - d)
	var x := d - a
	var tau := 120.0
	return maxf(300.0, l0 - 0.05 * x - 0.95 * tau * (1.0 - exp(-x / tau)))


func _posicionar_trono() -> void:
	if _trono == null:
		return
	var vis := distancia > CAPITAL_INI + 700.0
	_trono.visible = vis
	if vis:
		_trono.position = Vector3(0, NIVEL_LAVA - 1.6, trilho.position.z - _l_trono(distancia))


## Shaders da capital compilados antes de aparecerem (sem engasgo no portão).
func _aquecer_shaders() -> void:
	if _cap_ativa:
		var raiz := Node3D.new()
		add_child(raiz)
		raiz.position = trilho.position + Vector3(0, -8, -45)
		var x := -14.0
		for p in ["braseiro", "estandarte", "pedestal", "casa0"]:
			var n := Modelos.pivo(raiz, Vector3(x, 0, 0))
			n.scale = Vector3.ONE * 0.3
			ModelosCapitalIgnea.por(n, p)
			x += 7.0
		var g := ModelosCapitalIgnea.gaiola(0.0)
		g.position = Vector3(x, 0, 0)
		raiz.add_child(g)
		var e := ModelosCapitalIgnea.estatua()
		e.position = Vector3(x + 6.0, 0, 0)
		e.scale = Vector3.ONE * 0.2
		raiz.add_child(e)
		get_tree().create_timer(0.3).timeout.connect(raiz.queue_free)
	super()


func _torreta(pos: Vector3) -> void:
	if arcade != null or estado != "jogando":
		return
	criar_inimigo("torreta_imperial", pos, "torre", {})


## Estátua de Ignar (olha para o canal, um pouco virada para quem chega).
func _estatua(raiz: Node3D, pos: Vector3, lado: float, esc: float = 1.0) -> void:
	var e := ModelosCapitalIgnea.estatua()
	e.position = pos
	e.rotation.y = -lado * (PI * 0.5 - 0.45)
	e.scale = Vector3.ONE * esc
	raiz.add_child(e)


## Ponte sobre o canal: passe por cima ou por baixo, conforme a altura.
func _ponte_canal(raiz: Node3D, z: float, y: float) -> void:
	var vis := Node3D.new()
	ModelosCapitalIgnea.por(vis, "ponte", true)
	criar_obstaculo(Vector3(0, y, z), vis, [Obstaculo.caixa(Vector3(68.0, 5.4, 7.4), Vector3(0, 1.6, 0))], raiz)


## Gaiola de bronze da elite, pendurada sobre o canal e vigiada por guardas.
func _gaiola_elite(raiz: Node3D, pos: Vector3) -> void:
	if arcade != null:
		return
	var vis := ModelosCapitalIgnea.gaiola(46.0)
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
	ModelosIgnea.clarao(self, pos, 12.0, Color(1.0, 0.7, 0.3), 0.5, 2.5)


func _gerar_capital(raiz: Node3D, z0: float, c0: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var tr := {}
	var arena := _cap_lago and c0 >= CAP_PORTAO3
	var fim_cidade := CAP_SAIDA + 8.0 if _cap_ciclo > 0.0 else 1.0e9
	# --- cais do canal (peças de 25 m) e um braseiro por trecho, alternando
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
		_por(tr, "braseiro", Basis(Vector3.UP, r.randf() * TAU), Vector3(lado_b * (wb + 3.4), 6.0, _zc(z0, c0, cb)))
	# --- portões
	for g in _portoes():
		if _no_trecho(float(g[0]), c0):
			_portao(raiz, tr, _zc(z0, c0, float(g[0])), str(g[1]))
	# --- lago do trono: cais ao longo da muralha do Portão do Trono
	if _cap_lago and _no_trecho(CAP_PORTAO3 + 9.0, c0):
		var zl := _zc(z0, c0, CAP_PORTAO3 + 9.0)
		for lado in [-1.0, 1.0]:
			for i in 4:
				_por(tr, "cais", Basis(Vector3.UP, PI * 0.5), Vector3(lado * (LARG_CANAL + 12.5 + 25.0 * i), 0.0, zl))
	# --- bairros
	if arena:
		_arena(raiz, tr, r, z0, c0)
	elif c0 < CAP_PORTAO2:
		_bairro_forjas(raiz, tr, r, z0, c0)
	elif c0 < fim_cidade:
		_avenida(raiz, tr, r, z0, c0)
	# --- uma chamada de desenho por peça e campo; sombra só nas grandes
	for peca in tr:
		var grande: bool = peca in ["muralha", "torre", "arco"]
		var alcance := 420.0 if peca in ["braseiro", "casa0", "casa1", "estandarte"] else 0.0
		ModelosCapitalIgnea.espalhar(self, raiz, str(peca), tr[peca], grande, alcance)


## Portão: arco ogival, muralha ao longo de X até a rocha, torres-fornalha
## com torretas e estandartes; fogo nas chaminés dos portões principais.
func _portao(raiz: Node3D, tr: Dictionary, z: float, tipo: String) -> void:
	var y := 0.0 if tipo == "externo" else CHAO_CIDADE - 0.4
	_por(tr, "arco", Basis.IDENTITY, Vector3(0, y, z))
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			_por(tr, "estandarte", Basis(Vector3.UP, 0.0 if sz > 0.0 else PI), Vector3(sx * 13.0, y + 53.6, z + sz * 8.4))
	var lago := tipo == "trono" and _cap_lago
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
		if tipo == "externo" or tipo == "trono":
			ModelosIgnea.coluna_fumaca(raiz, Vector3(lado * 40.0, y + 48.0, z + 2.0), 5.0, 60.0, -1.0, true)


## Bairro das Forjas: casas-forja dos escravos viradas para o canal, duas
## torres com torretas, a primeira estátua do tirano, uma ponte alta e gaiolas.
func _bairro_forjas(raiz: Node3D, tr: Dictionary, r: RandomNumberGenerator, z0: float, c0: float) -> void:
	var dens := Game.densidade()
	for t in FORJAS_TORRES:
		if _no_trecho(float(t[0]), c0):
			var lado := float(t[1])
			var z := _zc(z0, c0, float(t[0]))
			_por(tr, "torre", Basis.IDENTITY, Vector3(lado * 37.0, CHAO_CIDADE - 0.3, z))
			_torreta(Vector3(lado * 32.4, CHAO_CIDADE + 40.1, z + 1.0))
	if _no_trecho(float(FORJAS_ESTATUA[0]), c0):
		_estatua(raiz, Vector3(float(FORJAS_ESTATUA[1]) * 34.0, CHAO_CIDADE - 0.2, _zc(z0, c0, float(FORJAS_ESTATUA[0]))), float(FORJAS_ESTATUA[1]))
	if _no_trecho(FORJAS_PONTE, c0):
		_ponte_canal(raiz, _zc(z0, c0, FORJAS_PONTE), 22.5)
	for g in FORJAS_GAIOLAS:
		if _no_trecho(float(g[0]), c0):
			_gaiola_elite(raiz, Vector3(float(g[1]), altura_trilho + float(g[2]), _zc(z0, c0, float(g[0]))))
	for fila in 2:
		var c := c0 + 12.5 + 25.0 * fila + r.randf_range(-3.0, 3.0)
		if c < 18.0 or c > CAP_PORTAO2 - 16.0:
			continue
		for lado in [-1.0, 1.0]:
			for slot in 4:
				var x := 40.0 + 20.0 * slot + r.randf_range(-2.5, 2.5)
				if r.randf() > 0.55 + 0.3 * dens or _reservado_forjas(lado, x, c):
					continue
				var tipo := "casa0" if r.randf() < 0.6 else "casa1"
				var b := Basis(Vector3.UP, lado * PI * 0.5 + r.randf_range(-0.12, 0.12))
				_por(tr, tipo, b, Vector3(lado * x, CHAO_CIDADE - 0.3, _zc(z0, c0, c)))
	if r.randf() < 0.35 * dens:
		var lado_f := -1.0 if r.randf() < 0.5 else 1.0
		ModelosIgnea.coluna_fumaca(raiz, Vector3(lado_f * r.randf_range(45.0, 90.0), CHAO_CIDADE + 14.0, _zc(z0, c0, c0 + r.randf_range(5.0, 45.0))), 4.0, 45.0, -1.0, false)


func _reservado_forjas(lado: float, x: float, c: float) -> bool:
	for t in FORJAS_TORRES:
		if float(t[1]) == lado and absf(c - float(t[0])) < 16.0 and x < 58.0:
			return true
	if float(FORJAS_ESTATUA[1]) == lado and absf(c - float(FORJAS_ESTATUA[0])) < 14.0 and x < 52.0:
		return true
	return absf(c - FORJAS_PONTE) < 12.0 and x < 50.0


## Avenida dos Colossos: muralhas dos dois lados do canal com estandartes,
## torres-fornalha alternadas (torretas), estátuas de Ignar, pontes e gaiolas.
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


## Arena do trono: o lago de lava cercado pela muralha do recinto, torres e
## estátuas gigantes de Ignar; o lago ferve. Continua durante a luta.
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
	if r.randf() < 0.55:
		_fonte_lava(raiz, Vector3(r.randf_range(-95.0, 95.0), NIVEL_LAVA, _zc(z0, c0, c0 + r.randf_range(0.0, 50.0))))


func _exit_tree() -> void:
	if Game.args.has("depurar"):
		print("DEPURAR ignea d=%.0f estado=%s chefe=%s capital=%s nos=%d" % [distancia, estado, str(chefe != null and is_instance_valid(chefe)), str(_cap_ativa), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])


## Terreno da fase: a altura vem da própria fase (cânion + caldeira da capital).
class TerrenoCaldaria extends Terreno:
	var fase: FaseVulcao

	func altura(x: float, z: float) -> float:
		return fase.altura_rocha(x, z)

	func centro_canion(z: float) -> float:
		return fase.centro_canion(z)

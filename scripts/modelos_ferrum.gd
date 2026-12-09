class_name ModelosFerrum
## =============================================================================
##  FERRUM — kit industrial de superfície dura da fase "Cidade do Grande
##  Soldador" (scripts/fase_cidade.gd).
##
##  As malhas ficam em res://modelos3d/ferrum.glb, geradas por
##  ferramentas/esculpir/ferrum.py com construção direta (caixas com chanfro
##  de 45°, prismas biselados, sólidos de revolução facetados e varreduras),
##  com a oclusão de ambiente e a convexidade gravadas nas cores dos vértices:
##    COLOR.r = oclusão   COLOR.g = convexidade (quina viva = 1)
##    COLOR.a = tinta da paleta: índice = (255 - alfa) / 16
##    UV.x / UV.y = aleatórios por peça (janela acesa, cor, fase da luz)
##
##  Um material só ("industrial", 16 tintas) para todo o kit: cada malha é
##  uma chamada de desenho e as repetições vão em MultiMesh. Luzes de aviso
##  piscam no próprio shader (nada de Tween por lâmpada).
##
##  Este módulo não reivindica nenhum tipo de inimigo nem chefe: criar()
##  só responde aos tipos de vitrine "ferrum_*".
## =============================================================================

const GLB := "res://modelos3d/ferrum.glb"

## Bico da caçamba no espaço da caçamba (pivô nos munhões, bico para -X).
const CACAMBA_BICO := Vector3(-5.2, 3.15, 0.0)
## Alturas das fendas dos emissores do portão de solda acima do tabuleiro.
const PORTAO_FENDAS := [6.0, 9.0, 12.0, 15.0, 18.0]
## Quantidade de variantes de prédio (predio_0 .. predio_5, cada uma com _lod).
const PREDIOS := 6
## Topo do mastro do guindaste de doca (centro de giro) acima da sapata.
const GUINDASTE_TOPO := 52.0
## Altura do pilone, do mastro da grua e da chaminé no modelo (escalados no jogo).
const PILONE_ALT := 35.0
const GRUA_ALT := 34.0
const CHAMINE_ALT := 80.0
const TORRE_RESFR_ALT := 68.0

## Tintas da paleta (ordem = SLOTS de ferrum.py). Cores lineares.
##   cor: tinta base     var: variação de tom por peça
##   metal / rug: metalicidade e rugosidade     desg: desgaste nas quinas
##   emi: energia de emissão (só nos slots de luz)
const PALETA := [
	# 0 concreto
	{"cor": Color(0.235, 0.215, 0.195), "var": 0.12, "metal": 0.0, "rug": 0.93, "desg": 0.5, "emi": 0.0},
	# 1 aço escuro (perfis, chapas pintadas de grafite)
	{"cor": Color(0.085, 0.088, 0.095), "var": 0.10, "metal": 0.55, "rug": 0.5, "desg": 0.7, "emi": 0.0},
	# 2 aço galvanizado
	{"cor": Color(0.38, 0.39, 0.4), "var": 0.08, "metal": 0.85, "rug": 0.38, "desg": 0.3, "emi": 0.0},
	# 3 amarelo de segurança (guindastes, guarda-corpos)
	{"cor": Color(0.72, 0.42, 0.035), "var": 0.06, "metal": 0.15, "rug": 0.5, "desg": 1.0, "emi": 0.0},
	# 4 óxido (tubos e tanques enferrujados)
	{"cor": Color(0.26, 0.095, 0.04), "var": 0.14, "metal": 0.35, "rug": 0.82, "desg": 0.4, "emi": 0.0},
	# 5 painel (chapa nervurada azul-acinzentada)
	{"cor": Color(0.13, 0.16, 0.18), "var": 0.12, "metal": 0.5, "rug": 0.48, "desg": 0.6, "emi": 0.0},
	# 6 janela
	{"cor": Color(0.012, 0.014, 0.018), "var": 0.0, "metal": 0.6, "rug": 0.08, "desg": 0.0, "emi": 2.4},
	# 7 luz vermelha de aviso
	{"cor": Color(1.0, 0.07, 0.04), "var": 0.0, "metal": 0.0, "rug": 0.25, "desg": 0.0, "emi": 7.0},
	# 8 luz quente (postes, refletores, portas)
	{"cor": Color(1.0, 0.66, 0.34), "var": 0.0, "metal": 0.0, "rug": 0.25, "desg": 0.0, "emi": 5.0},
	# 9 brasa (aço líquido, bocas de forno)
	{"cor": Color(1.0, 0.42, 0.07), "var": 0.0, "metal": 0.0, "rug": 0.4, "desg": 0.0, "emi": 6.0},
	# 10 faixa zebrada (amarelo e preto)
	{"cor": Color(0.78, 0.52, 0.03), "var": 0.04, "metal": 0.1, "rug": 0.55, "desg": 0.8, "emi": 0.0},
	# 11 manta de telhado / asfalto / cabos
	{"cor": Color(0.045, 0.043, 0.042), "var": 0.15, "metal": 0.0, "rug": 0.95, "desg": 0.0, "emi": 0.0},
	# 12 concreto claro (torres de resfriamento, chaminés)
	{"cor": Color(0.4, 0.375, 0.345), "var": 0.06, "metal": 0.0, "rug": 0.92, "desg": 0.4, "emi": 0.0},
	# 13 tinta (contêineres; a cor de cada um vem de tinta_inst)
	{"cor": Color(0.5, 0.12, 0.07), "var": 0.05, "metal": 0.4, "rug": 0.5, "desg": 0.9, "emi": 0.0},
	# 14 emblema do império (placa luminosa)
	{"cor": Color(1.0, 0.36, 0.08), "var": 0.0, "metal": 0.0, "rug": 0.3, "desg": 0.0, "emi": 2.0},
	# 15 luz ciano (núcleo do gerador)
	{"cor": Color(0.45, 0.85, 1.0), "var": 0.0, "metal": 0.0, "rug": 0.2, "desg": 0.0, "emi": 6.0},
]

static var _malhas: Dictionary = {}
static var _mats: Dictionary = {}
static var _sh: Dictionary = {}


# -----------------------------------------------------------------------------
#  Shaders (constantes do módulo; #RUIDO vem de Shaders.RUIDO)
# -----------------------------------------------------------------------------
## Material único do kit: concreto com placas de forma e escorrimentos,
## aço com ferrugem nos vincos, tinta lascada nas quinas (convexidade),
## chapa nervurada, faixa zebrada, janelas acesas, luzes que piscam e brasa.
const SH_INDUSTRIAL := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec4 pal_cor[16];   // rgb = tinta (linear), a = variação de tom por peça
uniform vec4 pal_mat[16];   // metal, rugosidade, desgaste nas quinas, emissão
uniform vec3 cor_janela_a : source_color = vec3(1.0, 0.62, 0.27);
uniform vec3 cor_janela_b : source_color = vec3(0.62, 0.86, 1.0);
uniform float acesas : hint_range(0.0, 1.0) = 0.42;
uniform float sujeira : hint_range(0.0, 1.0) = 0.65;
uniform float tempo_pisca = 1.25;
instance uniform vec4 tinta_inst : source_color = vec4(0.0);
#RUIDO
varying vec3 p_obj;
varying vec3 n_obj;
varying flat int v_slot;
varying float v_inst;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	v_slot = clamp(int(floor((1.0 - COLOR.a) * 15.9375 + 0.5)), 0, 15);
	// variação por instância (MultiMesh e cópias): hash da origem no mundo
	v_inst = hash13(floor(MODEL_MATRIX[3].xyz * 0.5) + vec3(3.1, 7.7, 1.3));
}
// distância (m) até a junta mais próxima numa grade de placas
float junta(vec2 q, vec2 tam) {
	vec2 f = fract(q / tam);
	vec2 d = min(f, 1.0 - f) * tam;
	return min(d.x, d.y);
}
void fragment() {
	int s = v_slot;
	vec4 pc = pal_cor[s];
	vec4 pm = pal_mat[s];
	float ao = COLOR.r;
	float conv = COLOR.g;
	vec3 an = abs(normalize(n_obj));
	bool vertical = an.y < 0.6;
	// coordenada da face: horizontal ao longo da parede e altura
	vec2 q = an.x > an.z ? p_obj.zy : p_obj.xy;
	if (!vertical) {
		q = p_obj.xz;
	}
	float tom = 1.0 + (fract(UV.x * 7.13 + v_inst * 3.71) - 0.5) * 2.0 * pc.a;
	vec3 c = pc.rgb * tom;
	if (s == 13 && tinta_inst.a > 0.0) {
		c = tinta_inst.rgb * (0.9 + 0.2 * fract(UV.x * 5.3));
	}
	float metal = pm.x;
	float rug = pm.y;
	float desg = pm.z;
	vec3 emi = vec3(0.0);
	// ruído: um valor suave por pixel; o grão fino é um hash em blocos (barato)
	float n_medio = ruido3(p_obj * 0.9 + 3.7);
	float n_fino = hash13(floor(p_obj * 9.0));
	float quina = smoothstep(0.6, 0.88, conv + (n_fino - 0.5) * 0.3 + (n_medio - 0.5) * 0.15);
	bool luz = false;
	if (s == 6) {
		// janela: vidro escuro; parte acesa (quente ou fria), algumas piscam
		float h = fract(UV.x * 1.0 + v_inst * 0.618);
		float acesa = step(h, acesas);
		float pisca = step(0.975, fract(UV.x * 13.7 + v_inst)) * step(0.5, fract(TIME * (0.8 + UV.y * 2.0) + UV.x * 9.0));
		vec3 cj = mix(cor_janela_a, cor_janela_b, step(0.78, UV.y)) * (0.45 + 0.55 * fract(UV.y * 3.7));
		emi = cj * pm.w * clamp(acesa + pisca, 0.0, 1.0);
		c = pc.rgb + vec3(0.02, 0.025, 0.03) * n_medio;
		metal = 0.6;
		rug = 0.06 + n_medio * 0.08;
	} else if (s == 7 || s == 8 || s == 14 || s == 15) {
		// lâmpadas e placas luminosas: UV.y < 0.5 pisca (fase em UV.x), senão fixa
		float k = 1.0;
		if (s == 7 && UV.y < 0.5) {
			float t = fract(TIME / tempo_pisca + UV.x + v_inst * 0.37);
			k = 0.06 + 0.94 * (smoothstep(0.0, 0.04, t) * (1.0 - smoothstep(0.26, 0.4, t)));
		}
		if (s == 14) {
			k = 0.8 + 0.2 * sin(TIME * 1.7 + p_obj.y * 0.4);
		}
		if (s == 15) {
			k = 0.75 + 0.25 * sin(TIME * 9.0 + v_inst * 6.0);
		}
		emi = pc.rgb * pm.w * k;
		luz = true;
	} else if (s == 9) {
		// brasa / aço líquido: veios mais claros correndo devagar
		float f1 = ruido3(p_obj * 0.8 + vec3(0.0, -TIME * 0.9, TIME * 0.3));
		float f2 = ruido3(p_obj * 2.6 + vec3(TIME * 0.5, -TIME * 1.7, 0.0));
		float calor = clamp(f1 * 0.7 + f2 * 0.5, 0.0, 1.0);
		vec3 quente = mix(vec3(1.0, 0.28, 0.04), vec3(1.0, 0.78, 0.38), smoothstep(0.45, 0.85, calor));
		emi = quente * pm.w * (0.55 + 0.7 * calor);
		c = vec3(0.08, 0.03, 0.01);
		luz = true;
	} else if (s == 0 || s == 12) {
		// concreto: placas de forma, furos de tirante, escorrimento e manchas
		float dj = junta(q + vec2(0.0, 0.3), vec2(2.4, 1.2));
		float fw = fwidth(q.x) + fwidth(q.y);
		float linha = (1.0 - smoothstep(0.012, 0.012 + fw * 1.5, dj)) * clamp(1.0 - fw * 6.0, 0.0, 1.0);
		vec2 ft = fract((q + vec2(0.0, 0.3)) / vec2(0.6, 0.6)) - 0.5;
		float furo = (1.0 - smoothstep(0.025, 0.025 + fw, length(ft * 0.6))) * clamp(1.0 - fw * 8.0, 0.0, 1.0) * 0.6;
		float escorre = 0.0;
		if (vertical) {
			escorre = smoothstep(0.5, 0.85, ruido3(vec3(q.x * 2.2, p_obj.y * 0.12, v_inst * 9.0)));
		}
		c *= (0.88 + 0.24 * n_medio) * (1.0 - linha * 0.35 - furo * 0.5) * (1.0 - escorre * 0.28);
		c *= 0.85 + 0.3 * ruido3(p_obj * 0.11 + v_inst * 17.0);
		c = mix(c, c * 1.25 + 0.02, quina * desg);
		rug = clamp(rug - escorre * 0.15, 0.0, 1.0);
	} else if (s == 5) {
		// chapa nervurada: nervuras verticais a cada 0,3 m nas paredes
		float fw = fwidth(q.x);
		float nerv = 0.5 + 0.5 * cos(q.x * 6.2832 / 0.3);
		float vis = clamp(1.0 - fw * 5.0, 0.0, 1.0);
		if (vertical) {
			c *= 1.0 - 0.22 * nerv * vis;
			rug += 0.1 * nerv * vis;
		}
		c *= 0.85 + 0.3 * fract(UV.x * 3.3 + v_inst);
		c = mix(c, vec3(0.32, 0.33, 0.34), quina * desg * 0.7);
		metal = mix(metal, 0.9, quina * desg * 0.7);
	} else if (s == 10) {
		// faixa zebrada a 45°
		float u = (p_obj.x + p_obj.y + p_obj.z) / 0.9;
		float fw = fwidth(u);
		float zebra = smoothstep(0.5 - fw, 0.5 + fw, abs(fract(u) - 0.5) * 2.0);
		c = mix(c, vec3(0.018, 0.018, 0.02), zebra);
		c = mix(c, vec3(0.3, 0.3, 0.31), quina * desg * 0.8);
		metal = mix(metal, 0.85, quina * desg * 0.8);
	} else if (s == 3 || s == 13) {
		// tinta: lascas nas quinas mostram o aço; manchas de poeira
		c *= 0.88 + 0.24 * n_medio;
		float lasca = clamp(quina * desg, 0.0, 1.0);
		c = mix(c, vec3(0.11, 0.105, 0.1), lasca);
		metal = mix(metal, 0.8, lasca);
		rug = mix(rug, 0.42, lasca);
	} else if (s == 4) {
		// óxido: dois tons de ferrugem e escamas
		float m = smoothstep(0.35, 0.75, n_medio * 0.7 + n_fino * 0.4);
		c = mix(c, vec3(0.13, 0.05, 0.025), m);
		c = mix(c, vec3(0.42, 0.2, 0.08), quina * 0.5);
		rug = clamp(rug + m * 0.1, 0.0, 1.0);
	} else if (s == 11) {
		// manta asfáltica: remendos
		c *= 0.8 + 0.4 * smoothstep(0.3, 0.7, n_medio);
	} else {
		// aço: grão fino, quinas polidas, ferrugem nos vincos
		c *= 0.9 + 0.2 * n_fino;
		c = mix(c, c * 1.6 + 0.04, quina * desg);
		float ferrugem = smoothstep(0.55, 0.85, n_medio) * (1.0 - ao) * 1.4;
		c = mix(c, vec3(0.16, 0.06, 0.025), clamp(ferrugem, 0.0, 0.8));
		rug = mix(rug, 0.85, clamp(ferrugem, 0.0, 1.0));
		metal = mix(metal, 0.2, clamp(ferrugem, 0.0, 1.0));
	}
	if (luz) {
		ALBEDO = c * 0.05;
		METALLIC = 0.0;
		ROUGHNESS = 0.3;
		EMISSION = emi;
	} else {
		// fuligem: escurece os vincos (oclusão) e as partes de baixo
		float suj = (1.0 - ao) * sujeira * (0.6 + 0.4 * n_medio);
		c *= 1.0 - suj * 0.7;
		ALBEDO = c;
		METALLIC = metal;
		ROUGHNESS = clamp(rug + suj * 0.25 + (n_fino - 0.5) * 0.06, 0.04, 1.0);
		AO = mix(0.25, 1.0, ao);
		AO_LIGHT_AFFECT = 0.35;
		EMISSION = emi;
	}
}
"""

## Feixe de energia do portão de solda (aditivo, tremula).
const SH_FEIXE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(0.55, 0.9, 1.0);
uniform float energia = 5.0;
uniform float halo = 0.0;
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float fres = abs(dot(NORMAL, VIEW));
	float tremor = 0.7 + 0.3 * sin(TIME * 61.0 + p_obj.x * 0.9) * sin(TIME * 23.0 + p_obj.x * 0.3);
	float pulso = 0.75 + 0.25 * sin(p_obj.x * 40.0 - TIME * 45.0);
	float k = halo > 0.5 ? pow(fres, 2.5) * 0.3 : (0.55 + 0.45 * fres) * pulso;
	ALBEDO = cor * energia * k * tremor;
	ALPHA = clamp(k, 0.0, 1.0);
}
"""

## Clarão de solda (quadro que sempre olha para a câmera, pisca irregular).
const SH_CLARAO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 cor : source_color = vec3(0.7, 0.9, 1.0);
uniform float energia = 8.0;
uniform float semente = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float nucleo = pow(max(1.0 - d, 0.0), 6.0);
	float halo = pow(max(1.0 - d, 0.0), 2.0) * 0.35;
	float t = floor(TIME * 22.0 + semente * 13.0);
	float liga = step(0.38, fract(sin(t * 91.7 + semente) * 437.53));
	float k = (nucleo + halo) * liga;
	ALBEDO = cor * energia * k;
	ALPHA = clamp(k, 0.0, 1.0);
}
"""

## Tela do telão: fundo escuro avermelhado com linhas de varredura e uma
## faixa clara que desce devagar (o texto em Label3D fica por cima).
const SH_TELA := """
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 cor_fundo : source_color = vec3(0.16, 0.025, 0.012);
uniform vec3 cor_luz : source_color = vec3(1.0, 0.32, 0.07);
uniform float energia = 1.0;
void fragment() {
	float scan = 0.8 + 0.2 * sin(UV.y * 480.0);
	float faixa = smoothstep(0.0, 0.08, fract(UV.y - TIME * 0.07)) * (1.0 - smoothstep(0.08, 0.16, fract(UV.y - TIME * 0.07)));
	float borda = smoothstep(0.0, 0.08, UV.x) * smoothstep(1.0, 0.92, UV.x) * smoothstep(0.0, 0.1, UV.y) * smoothstep(1.0, 0.9, UV.y);
	vec3 c = mix(cor_fundo, cor_luz, 0.12 + faixa * 0.25) * scan * (0.55 + 0.45 * borda);
	ALBEDO = c * energia;
}
"""


static func shader(nome: String) -> Shader:
	if _sh.has(nome):
		return _sh[nome]
	var codigo := ""
	match nome:
		"industrial":
			codigo = SH_INDUSTRIAL
		"feixe":
			codigo = SH_FEIXE
		"clarao":
			codigo = SH_CLARAO
		"tela":
			codigo = SH_TELA
	var s := Shader.new()
	s.code = codigo.replace("#RUIDO", Shaders.RUIDO)
	_sh[nome] = s
	return s


## Material de um dos shaders do módulo (em cache pela chave).
static func material(chave: String, nome: String, params: Dictionary = {}) -> ShaderMaterial:
	if _mats.has(chave):
		return _mats[chave]
	var m := ShaderMaterial.new()
	m.shader = shader(nome)
	for p in params:
		m.set_shader_parameter(p, params[p])
	_mats[chave] = m
	return m


## O material único do kit (paleta de 16 tintas).
static func material_industrial() -> ShaderMaterial:
	if _mats.has("industrial"):
		return _mats["industrial"]
	var cor := PackedVector4Array()
	var mt := PackedVector4Array()
	for p in PALETA:
		var c: Color = p["cor"]
		cor.append(Vector4(c.r, c.g, c.b, float(p["var"])))
		mt.append(Vector4(float(p["metal"]), float(p["rug"]), float(p["desg"]), float(p["emi"])))
	var m := material("industrial", "industrial")
	m.set_shader_parameter("pal_cor", cor)
	m.set_shader_parameter("pal_mat", mt)
	return m


# -----------------------------------------------------------------------------
#  Malhas e instâncias
# -----------------------------------------------------------------------------
## Malha do kit pelo nome do modelo ("predio_0", "torre_resfr_lod", ...),
## já com o material industrial. null se não existir.
static func malha(nome: String) -> Mesh:
	if _malhas.has(nome):
		return _malhas[nome]
	var todas := Modelos.malhas_glb(GLB)
	var m: Mesh = todas.get(nome + "__pal")
	if m != null:
		for i in m.get_surface_count():
			m.surface_set_material(i, material_industrial())
	_malhas[nome] = m
	return m


static func tem(nome: String) -> bool:
	return malha(nome) != null


## Carrega o .glb e compila o material antes do jogo (evita travada no 1º trecho).
static func preparar() -> void:
	material_industrial()
	malha("viaduto")


## Uma cópia de um modelo do kit. inicio/fim: faixa de distância em que
## aparece (0 = sem limite). sombra só para estruturas grandes perto da pista.
static func instancia(pai: Node3D, nome: String, pos: Vector3, giro_y: float = 0.0, escala: Vector3 = Vector3.ONE,
		sombra: bool = false, inicio: float = 0.0, fim: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malha(nome)
	mi.position = pos
	mi.rotation.y = deg_to_rad(giro_y)
	mi.scale = escala
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra and Game.sombras_ativas() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = inicio
	mi.visibility_range_end = fim
	pai.add_child(mi)
	return mi


## Várias cópias de um modelo em uma chamada de desenho (MultiMesh). As
## faixas de visibilidade trocam o detalhado (HI) pelo simplificado (LOD).
static func multimesh(pai: Node3D, nome: String, transforms: Array, sombra: bool = false, inicio: float = 0.0,
		fim: float = 0.0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	mm.mesh = malha(nome)
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra and Game.sombras_ativas() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = inicio
	mi.visibility_range_end = fim
	pai.add_child(mi)
	return mi


## Modelo detalhado perto e versão simplificada longe (troca a "troca" metros).
static func com_lod(pai: Node3D, nome: String, pos: Vector3, giro_y: float, escala: Vector3, troca: float,
		sombra: bool = false) -> Array:
	var hi := instancia(pai, nome, pos, giro_y, escala, sombra, 0.0, troca)
	var lo := instancia(pai, nome + "_lod", pos, giro_y, escala, false, troca - 4.0, 0.0)
	hi.visibility_range_end_margin = 4.0
	return [hi, lo]


## Feixe de energia do portão (núcleo + halo), ao longo de X.
static func feixe(pai: Node3D, centro: Vector3, comprimento: float) -> void:
	var nucleo := MeshInstance3D.new()
	nucleo.mesh = malha("feixe")
	nucleo.material_override = material("feixe", "feixe", {"energia": 5.0, "halo": 0.0})
	nucleo.position = centro
	nucleo.scale = Vector3(comprimento, 0.8, 0.8)
	nucleo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(nucleo)
	var halo := MeshInstance3D.new()
	halo.mesh = nucleo.mesh
	halo.material_override = material("feixe_halo", "feixe", {"energia": 2.2, "halo": 1.0})
	halo.position = centro
	halo.scale = Vector3(comprimento, 2.8, 2.8)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(halo)


## Clarão de arco de solda (quadro voltado para a câmera, pisca sozinho).
static func clarao(pai: Node3D, pos: Vector3, tamanho: float, semente: float) -> MeshInstance3D:
	var chave := "clarao_q%.1f" % tamanho
	var q: QuadMesh = _mats.get(chave)
	if q == null:
		q = QuadMesh.new()
		q.size = Vector2(tamanho, tamanho)
		_mats[chave] = q
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = material("clarao%d" % (int(semente) % 4), "clarao", {"semente": float(int(semente) % 4) * 1.7})
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = tamanho
	pai.add_child(mi)
	return mi


## Tela do telão (quadro plano com o shader de varredura).
static func tela(pai: Node3D, pos: Vector3, tamanho: Vector2) -> MeshInstance3D:
	var chave := "tela_q%.1fx%.1f" % [tamanho.x, tamanho.y]
	var q: QuadMesh = _mats.get(chave)
	if q == null:
		q = QuadMesh.new()
		q.size = tamanho
		_mats[chave] = q
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = material("tela", "tela")
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	return mi


# -----------------------------------------------------------------------------
#  Vitrine (--vitrine=hd --script=res://scripts/modelos_ferrum.gd --tipo=ferrum_X)
# -----------------------------------------------------------------------------
## Só os tipos "ferrum_*" (ex.: ferrum_predio_0, ferrum_torre_resfr,
## ferrum_cacamba_conjunto, ferrum_guindaste, ferrum_portao_conjunto).
## Qualquer outro tipo devolve null (inimigos e chefe são de outros módulos).
static func criar(tipo: String) -> Node3D:
	if not tipo.begins_with("ferrum_"):
		return null
	var nome := tipo.substr(7)
	var raiz := Node3D.new()
	raiz.name = tipo
	match nome:
		"cacamba_conjunto":
			instancia(raiz, "cacamba_portico", Vector3.ZERO)
			var b := Node3D.new()
			b.rotation.z = deg_to_rad(28.0)
			raiz.add_child(b)
			instancia(b, "cacamba", Vector3.ZERO)
			var bico := b.transform * CACAMBA_BICO
			instancia(raiz, "jorro", bico, 0.0, Vector3(1.0, 20.0, 1.0))
			instancia(raiz, "respingo", Vector3(bico.x, bico.y - 20.0, 0.0))
		"guindaste":
			instancia(raiz, "guindaste_torre", Vector3.ZERO)
			var g := Node3D.new()
			g.position.y = GUINDASTE_TOPO
			g.rotation.y = 0.5
			raiz.add_child(g)
			instancia(g, "guindaste_giro", Vector3.ZERO)
			instancia(g, "guindaste_carga", Vector3(-30.0, 0.8, 0.0))
		"grua":
			instancia(raiz, "grua_mastro", Vector3(0, -GRUA_ALT - 1.0, 0))
			instancia(raiz, "grua_lanca", Vector3.ZERO)
		"portao_conjunto":
			instancia(raiz, "portao", Vector3.ZERO)
			for i in [0, 1, 3, 4]:
				feixe(raiz, Vector3(0, float(PORTAO_FENDAS[i]), 0), 36.0)
			instancia(raiz, "gerador", Vector3(0, 20.6, 1.0))
		"containers":
			instancia(raiz, "viga_containers", Vector3(0, 34.0, 0))
			var cores := [Color(0.7, 0.16, 0.1), Color(0.12, 0.3, 0.6), Color(0.85, 0.5, 0.08)]
			for i in 3:
				var x := -8.0 + i * 8.0
				var y := 12.0 + i * 3.0
				var c := instancia(raiz, "container", Vector3(x, y, 0))
				c.set_instance_shader_parameter("tinta_inst", cores[i])
				instancia(raiz, "spreader", Vector3(x, y + 1.5, 0))
				instancia(raiz, "cabo", Vector3(x, y + 3.1, 0), 0.0, Vector3(1.0, 34.0 - y - 3.1, 1.0))
		"tubulacao":
			instancia(raiz, "tubo_obst", Vector3(0, 8.0, 0), 0.0, Vector3(1.0, 1.8, 1.8))
			for sx in [-24.0, 24.0]:
				instancia(raiz, "tubo_perna", Vector3(sx, 8.0 - 1.8, 0), 0.0, Vector3(1.0, 8.0 - 1.8, 1.0))
				instancia(raiz, "tubo_base", Vector3(sx, 0.0, 0))
		"telao":
			instancia(raiz, "telao", Vector3.ZERO)
			tela(raiz, Vector3(4.5, 0, -0.06), Vector2(18.0, 13.6))
		"forja":
			instancia(raiz, "alto_forno", Vector3.ZERO)
		_:
			if not tem(nome):
				return null
			instancia(raiz, nome, Vector3.ZERO)
	return raiz

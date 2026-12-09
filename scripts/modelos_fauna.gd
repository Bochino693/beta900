class_name ModelosFauna
extends RefCounted
## =============================================================================
##  GALÁXIA X — FAUNA DE VERDÂNIA: bichos alienígenas esculpidos com esqueleto.
##
##  As malhas vêm de modelos3d/fauna_selva.glb, geradas por
##  ferramentas/esculpir/fauna_selva.py: cada espécie tem uma árvore de ossos
##  "<espécie>_<osso>" e uma malha com pele (pesos de osso por vértice). Aqui o
##  esqueleto é recriado por bicho (a malha, a pele e os materiais são
##  compartilhados) e a classe Rig faz a animação procedural:
##    - passada de verdade: cada pata acha o chão por IK de dois ossos (quadril,
##      joelho, tornozelo), com fase própria; a passada acompanha a velocidade
##      (pé plantado não escorrega) e o corpo sobe e desce no ritmo;
##    - pescoço e cabeça olham para um alvo (a nave), os olhos também giram;
##    - pálpebras que piscam, respiração (barriga), cauda balançando, boca que
##      abre no urro; susto (tranco), empinar, queda e morte.
##
##  Espécies (todas originais):
##    gargalao  pescoçudo gigante de manada (franja de velas no pescoço)
##    corisco   predador bípede listrado, olhos em pedúnculos
##    bicudo    quadrúpede de bico curvo e capacete ósseo
##    saltim    saltador pequeno de bando, olhos na ponta das antenas
##    pandorga  planador de quatro asas de membrana
##    morrao    colosso de seis patas com rochas e musgo no dorso
##
##  criar("fauna_<espécie>") devolve o Node3D do bicho (meta "rig" = Rig);
##  "fauna_<espécie>_anim" já vem animado (vitrine: --vel=M/S e
##  --pose=susto|empinar|morte|boca|alerta|pastar|voo); null se o .glb faltar.
##  Shaders próprios: PELE (escamas, listras/manchas e pintas acesas na pose de
##  repouso — não "escorrem" com a animação), DURO (placas, garras, bico),
##  OLHO (íris, pupila e brilho úmido), MEMBRANA (velas e asas translúcidas com
##  raios e ocelos) e ROCHA (carapaça do colosso, com musgo).
## =============================================================================

const GLB := "res://modelos3d/fauna_selva.glb"
const ESPECIES := ["gargalao", "corisco", "bicudo", "saltim", "pandorga", "morrao"]

static var _dados: Dictionary = {}
static var _lido := false
static var _mats: Dictionary = {}
static var _shaders: Dictionary = {}


## Cada espécie: malha (ArrayMesh com pele), skin, nomes/pais/repousos dos ossos.
static func dados() -> Dictionary:
	if _lido:
		return _dados
	_lido = true
	if not ResourceLoader.exists(GLB):
		return _dados
	var cena := load(GLB) as PackedScene
	if cena == null:
		return _dados
	var raiz := cena.instantiate()
	for mi_v in raiz.find_children("*_malha", "MeshInstance3D", true, false):
		var mi := mi_v as MeshInstance3D
		var esp := String(mi.name).trim_suffix("_malha")
		var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if sk == null or mi.mesh == null or mi.skin == null:
			continue
		# o importador junta os esqueletos de todas as espécies num só:
		# fica só com os ossos "<espécie>_..." (a pele liga os ossos por nome)
		var d := {"malha": mi.mesh, "skin": mi.skin, "nomes": [], "pais": [], "rest": []}
		var novo := {}
		for i in sk.get_bone_count():
			var nome := String(sk.get_bone_name(i))
			if not nome.begins_with(esp + "_"):
				continue
			novo[i] = (d["nomes"] as Array).size()
			(d["nomes"] as Array).append(nome)
			var pai_i := sk.get_bone_parent(i)
			(d["pais"] as Array).append(int(novo.get(pai_i, -1)))
			(d["rest"] as Array).append(sk.get_bone_rest(i))
		# superfície -> campo ("gargalao__pele" -> "pele")
		var campos: Array = []
		for s in mi.mesh.get_surface_count():
			var mt := mi.mesh.surface_get_material(s)
			campos.append(mt.resource_name.get_slice("__", 1) if mt != null else "pele")
		d["campos"] = campos
		_dados[esp] = d
	raiz.free()
	return _dados


static func tem_glb() -> bool:
	return dados().has("gargalao")


static func tem(esp: String) -> bool:
	return dados().has(esp)


# =============================================================================
#  SHADERS
# =============================================================================
## Pele: UV = (x, y) e UV2.x = z na pose de repouso (o padrão não escorre com a
## animação). UV2.y = marca (0 pele, 1 pálpebra, 2 luz, 3 boca). COLOR: R =
## oclusão, G = convexidade, B = normal.y de repouso (dorso x ventre).
const PELE := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_dorso : source_color = vec3(0.12, 0.4, 0.45);
uniform vec3 cor_flanco : source_color = vec3(0.2, 0.55, 0.55);
uniform vec3 cor_ventre : source_color = vec3(0.85, 0.8, 0.6);
uniform vec3 cor_padrao : source_color = vec3(0.04, 0.15, 0.2);
uniform vec3 cor_padrao2 : source_color = vec3(0.9, 0.85, 0.5);
uniform vec3 cor_palpebra : source_color = vec3(0.1, 0.3, 0.35);
uniform vec3 cor_boca : source_color = vec3(0.42, 0.07, 0.12);
uniform vec3 cor_luz : source_color = vec3(0.3, 1.0, 0.85);
uniform float luz = 2.5;
uniform int padrao = 0;
uniform float freq_padrao = 1.0;
uniform float forca_padrao = 0.85;
uniform vec3 eixo_padrao = vec3(0.0, 0.0, 1.0);
uniform float escama = 7.0;
uniform float relevo = 1.0;
uniform float rugos = 0.62;
uniform float brilho = 0.15;
uniform float ventre_ini = 0.28;
uniform float ventre_fim = 0.48;
#RUIDO
varying vec3 p_rep;
varying flat float v_marca;
varying float v_cima;
void vertex() {
	p_rep = vec3(UV.x, UV.y, UV2.x);
	v_marca = UV2.y;
	v_cima = COLOR.b;
}
// células (escamas): F1 e F2 numa vizinhança 2x2x2 (barato)
vec2 celula(vec3 p) {
	vec3 i = floor(p - 0.5);
	float f1 = 9.0;
	float f2 = 9.0;
	for (int k = 0; k < 8; k++) {
		vec3 c = i + vec3(float(k & 1), float((k >> 1) & 1), float((k >> 2) & 1));
		vec3 o = c + 0.15 + 0.7 * hash33(c);
		float d = length(p - o);
		if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
	}
	return vec2(f1, f2);
}
void fragment() {
	float ao = COLOR.r;
	float conv = COLOR.g;
	float marca = v_marca;
	vec3 p = p_rep;
	// escamas em relevo (normal pelas derivadas de tela, sem textura)
	vec2 ce = celula(p * escama);
	// longe (célula menor que ~2 pixels) a escama some: sem cintilar
	float nitidez = 1.0 - smoothstep(0.08, 0.35, length(fwidth(p * escama)));
	float h = mix(0.5, smoothstep(0.0, 0.42, ce.y - ce.x), nitidez);
	float n1 = fbm3(p * 0.6, 3);
	float n2 = ruido3(p * 3.1);
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	float dist_fade = 1.0 - smoothstep(25.0, 60.0, length(VERTEX));
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	vec3 nb = normalize(abs(det) * NORMAL - grad * 0.03 * relevo * dist_fade * nitidez / max(escama * 0.1, 0.2));
	NORMAL = normalize(mix(NORMAL, nb, step(1e-12, abs(det))));
	// dorso, flanco e ventre
	float cima = v_cima;
	float ventre = 1.0 - smoothstep(ventre_ini, ventre_fim, cima + (n1 - 0.5) * 0.12);
	vec3 c = mix(cor_flanco, cor_dorso, smoothstep(0.55, 0.85, cima + (n1 - 0.5) * 0.2));
	// padrão
	float pd = 0.0;
	float contorno = 0.0;
	float coord = dot(p, eixo_padrao);
	if (padrao == 0) {
		// faixas transversais largas, quebradas por ruído
		float s = sin(coord * freq_padrao * 6.283 + n1 * 3.2 + p.x * 0.4);
		pd = smoothstep(0.35, 0.6, s);
	} else if (padrao == 1) {
		// rosetas: mancha escura com miolo claro
		vec2 cm = celula(p * freq_padrao + vec3(n1 * 0.6));
		pd = 1.0 - smoothstep(0.32, 0.4, cm.x);
		contorno = smoothstep(0.12, 0.2, cm.x) * pd;
	} else if (padrao == 2) {
		// listras de tigre: finas, irregulares, bifurcando
		float s = sin(coord * freq_padrao * 6.283 + n1 * 5.0 + p.y * 1.3 + n2 * 0.8);
		pd = smoothstep(0.55, 0.75, s) * smoothstep(0.25, 0.6, ruido3(p * vec3(0.8, 2.5, 0.8)) + 0.3);
	} else {
		// pintas
		vec2 cm = celula(p * freq_padrao);
		pd = 1.0 - smoothstep(0.18, 0.26, cm.x);
	}
	pd *= forca_padrao * (1.0 - ventre) * smoothstep(0.25, 0.55, cima + 0.15);
	c = mix(c, cor_padrao, pd);
	c = mix(c, cor_padrao2, contorno * forca_padrao * 0.8);
	c = mix(c, cor_ventre, ventre);
	// escamas: miolo mais claro, juntas mais escuras
	c *= 0.82 + h * 0.22 + n2 * 0.06;
	c *= mix(0.35, 1.0, smoothstep(0.05, 0.8, ao));
	c *= 0.92 + clamp(conv - 0.5, -0.3, 0.3) * 0.45;
	vec3 emi = vec3(0.0);
	float rug = rugos - h * 0.08;
	if (marca > 0.5 && marca < 1.5) {
		c = mix(cor_palpebra, cor_palpebra * 0.4, smoothstep(0.7, 0.45, ao)) * (0.85 + n2 * 0.2);
		rug = 0.5;
	} else if (marca > 1.5 && marca < 2.5) {
		c = cor_luz * 0.6;
		emi = cor_luz * luz * (0.7 + 0.3 * sin(TIME * 2.0 + p.z * 1.7 + p.x * 3.0));
		rug = 0.3;
	} else if (marca > 2.5) {
		c = cor_boca * (0.5 + 0.5 * ao);
		rug = 0.3;
	}
	ALBEDO = c;
	ROUGHNESS = rug;
	SPECULAR = 0.32;
	RIM = brilho;
	RIM_TINT = 0.55;
	AO = mix(0.2, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
	BACKLIGHT = cor_flanco * 0.12;
	EMISSION = emi;
}
"""

## Placas, garras, dentes, bicos, chifres. UV2.y: 0 placa/osso, 1 garra.
const DURO := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_placa : source_color = vec3(0.32, 0.3, 0.22);
uniform vec3 cor_placa2 : source_color = vec3(0.75, 0.7, 0.5);
uniform vec3 cor_garra : source_color = vec3(0.85, 0.8, 0.65);
uniform vec3 cor_garra2 : source_color = vec3(0.12, 0.1, 0.08);
uniform float brilho_placa = 0.0;
uniform vec3 cor_brilho : source_color = vec3(1.0, 0.5, 0.2);
#RUIDO
varying vec3 p_rep;
varying flat float v_marca;
void vertex() {
	p_rep = vec3(UV.x, UV.y, UV2.x);
	v_marca = UV2.y;
}
void fragment() {
	float ao = COLOR.r;
	float conv = COLOR.g;
	vec3 p = p_rep;
	float n = fbm3(p * 4.0, 3);
	float fino = ruido3(p * 31.0);
	vec3 c;
	float rug;
	if (v_marca < 0.5) {
		// placa óssea: miolo rugoso, quinas gastas mais claras
		c = mix(cor_placa * 0.6, cor_placa, smoothstep(0.2, 0.8, ao) * (0.7 + n * 0.6));
		c = mix(c, cor_placa2, smoothstep(0.55, 0.85, conv) * 0.7);
		c *= 0.85 + fino * 0.25;
		rug = 0.55 + fino * 0.2;
	} else {
		// queratina: veios ao longo, ponta escura nas quinas
		float veio = ruido3(vec3(p.x * 40.0, p.y * 6.0, p.z * 40.0));
		c = mix(cor_garra2, cor_garra, smoothstep(0.15, 0.85, ao) * (0.75 + veio * 0.4));
		c = mix(c, cor_garra2, smoothstep(0.7, 0.95, conv) * 0.5);
		rug = 0.32 + veio * 0.15;
	}
	ALBEDO = c * mix(0.4, 1.0, ao);
	ROUGHNESS = rug;
	SPECULAR = 0.5;
	AO = mix(0.2, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
	EMISSION = cor_brilho * brilho_placa * smoothstep(0.6, 0.9, conv) * (1.0 - v_marca);
}
"""

## Olho: UV = (x, y), UV2.x = z da direção no referencial do olho (z = olhar).
const OLHO := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_iris : source_color = vec3(1.0, 0.6, 0.1);
uniform vec3 cor_iris2 : source_color = vec3(0.4, 0.15, 0.02);
uniform vec3 cor_esclera : source_color = vec3(0.95, 0.93, 0.85);
uniform float iris = 0.72;
uniform float pupila = 0.36;
uniform float fenda = 0.0;
uniform float horizontal = 0.0;
uniform float brilho_iris = 0.35;
#RUIDO
varying vec3 d_olho;
void vertex() {
	d_olho = vec3(UV.x, UV.y, UV2.x);
}
void fragment() {
	vec3 d = normalize(d_olho);
	float r = length(d.xy);
	float frente = smoothstep(-0.05, 0.05, d.z);
	float aa = fwidth(r) * 1.5 + 0.004;
	float ir = (1.0 - smoothstep(iris - aa, iris + aa, r)) * frente;
	vec2 q = d.xy / vec2(pupila * mix(1.0, 0.22, fenda) * mix(1.0, 2.2, horizontal), pupila * mix(1.0, 1.35, fenda) * mix(1.0, 0.45, horizontal));
	float pu = (1.0 - smoothstep(1.0 - aa * 6.0, 1.0 + aa * 6.0, length(q))) * frente;
	float ang = atan(d.y, d.x);
	float fibra = ruido3(vec3(cos(ang) * 6.0, sin(ang) * 6.0, r * 9.0)) * 0.6 + ruido3(vec3(cos(ang) * 22.0, sin(ang) * 22.0, r * 3.0)) * 0.4;
	float t = clamp(r / iris, 0.0, 1.0);
	vec3 ci = mix(cor_iris * 1.15, cor_iris2, smoothstep(0.35, 1.0, t)) * (0.7 + fibra * 0.6);
	ci = mix(ci, cor_iris2 * 0.25, smoothstep(0.85, 1.0, t));       // anel escuro da borda
	ci = mix(ci, cor_iris * 1.4, (1.0 - smoothstep(0.0, 0.25, abs(t - 0.45))) * 0.25);
	float veias = smoothstep(0.72, 0.8, ruido3(d * 14.0)) * smoothstep(0.2, -0.6, d.z) * 0.5;
	vec3 esc = mix(cor_esclera, vec3(0.8, 0.3, 0.3), veias) * mix(0.55, 1.0, smoothstep(-0.9, 0.3, d.z));
	vec3 c = mix(esc, ci, ir);
	c = mix(c, vec3(0.01), pu);
	ALBEDO = c;
	ROUGHNESS = 0.06;
	SPECULAR = 0.9;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.03;
	EMISSION = ci * brilho_iris * ir * (1.0 - pu) * 0.6;
}
"""

## Membranas (velas, leques, asas): UV = (u ao longo, v base->borda), UV2.x =
## número de raios. Translúcidas, com raios, ocelos e borda recortada.
const MEMBRANA := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform vec3 cor_base : source_color = vec3(0.9, 0.35, 0.08);
uniform vec3 cor_borda : source_color = vec3(1.0, 0.8, 0.2);
uniform vec3 cor_raio : source_color = vec3(0.25, 0.06, 0.03);
uniform vec3 cor_ocelo : source_color = vec3(0.1, 0.9, 1.0);
uniform float ocelos = 0.0;
uniform float recorte = 0.18;
uniform float tremor = 1.0;
uniform float translucidez = 0.9;
uniform float brilho = 0.15;
#RUIDO
varying vec2 v_uv;
varying float v_raios;
void vertex() {
	v_uv = UV;
	v_raios = UV2.x;
	float f = sin(TIME * 3.1 + UV.x * 17.0 + UV.y * 3.0) * 0.5 + sin(TIME * 5.3 + UV.x * 31.0) * 0.25;
	VERTEX += NORMAL * f * 0.035 * UV.y * tremor;
}
void fragment() {
	float u = v_uv.x;
	float v = v_uv.y;
	float k = u * v_raios;
	float fr = abs(fract(k) - 0.5) * 2.0;
	// borda em leque: entre um raio e outro a membrana recua
	float limite = 1.0 - recorte * pow(1.0 - fr, 1.6) * smoothstep(0.0, 0.3, v);
	ALPHA = 1.0 - smoothstep(limite - 0.02, limite, v);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	float aa = fwidth(k) * 1.2 + 0.02;
	float raio = 1.0 - smoothstep(0.0, aa + 0.05, (1.0 - fr) * 0.5 * (1.0 + v));
	float n = fbm3(vec3(u * 9.0, v * 4.0, 1.3), 3);
	vec3 c = mix(cor_base, cor_borda, smoothstep(0.2, 1.0, v + (n - 0.5) * 0.3));
	// veias finas entre os raios
	float veia = smoothstep(0.85, 0.95, 1.0 - abs(ruido3(vec3(u * 60.0, v * 8.0, 0.0)) * 2.0 - 1.0));
	c = mix(c, cor_raio, max(raio, veia * 0.35));
	// ocelos: anéis no meio das asas
	if (ocelos > 0.0) {
		vec2 g = vec2(fract(k) - 0.5, (v - 0.55) * 2.2);
		float dd = length(g);
		float anel = smoothstep(0.32, 0.28, dd) * smoothstep(0.16, 0.2, dd);
		float miolo = smoothstep(0.14, 0.1, dd);
		float onde = step(0.5, fract(floor(k) * 0.5 + 0.25)) * ocelos;
		c = mix(c, cor_ocelo, anel * onde);
		c = mix(c, vec3(0.02), miolo * onde);
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		c *= 0.85;
	}
	ALBEDO = c * mix(0.45, 1.0, COLOR.r);
	ROUGHNESS = 0.42;
	SPECULAR = 0.45;
	BACKLIGHT = c * translucidez;
	RIM = 0.3;
	EMISSION = c * brilho;
}
"""

## Carapaça do colosso: rocha com estratos e liquens; UV2.y = 1 no musgo.
const ROCHA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_a : source_color = vec3(0.45, 0.41, 0.35);
uniform vec3 cor_b : source_color = vec3(0.2, 0.18, 0.15);
uniform vec3 cor_musgo : source_color = vec3(0.2, 0.42, 0.08);
uniform vec3 cor_musgo2 : source_color = vec3(0.45, 0.6, 0.12);
#RUIDO
varying vec3 p_rep;
varying flat float v_marca;
varying float v_cima;
void vertex() {
	p_rep = vec3(UV.x, UV.y, UV2.x);
	v_marca = UV2.y;
	v_cima = COLOR.b;
}
void fragment() {
	float ao = COLOR.r;
	float conv = COLOR.g;
	vec3 p = p_rep;
	float n = fbm3(p * 0.9, 4);
	float n2 = ruido3(p * 7.0);
	vec3 c;
	float rug = 0.88;
	if (v_marca < 0.5) {
		float faixa = sin(p.y * 6.5 + n * 3.0) * 0.5 + 0.5;
		c = mix(cor_b, cor_a, smoothstep(0.25, 0.75, n));
		c = mix(c, cor_a * 1.25, smoothstep(0.65, 0.95, faixa) * 0.35);
		c = mix(c, c * 1.3 + 0.03, smoothstep(0.6, 0.88, conv) * 0.5);
		float m = smoothstep(0.62, 0.85, v_cima + (n - 0.5) * 0.6) * smoothstep(0.3, 0.6, n + n2 * 0.3);
		c = mix(c, cor_musgo * (0.7 + n2 * 0.4), m);
	} else {
		c = mix(cor_musgo, cor_musgo2, smoothstep(0.3, 0.8, n)) * (0.75 + n2 * 0.4);
		rug = 0.95;
	}
	ALBEDO = c * mix(0.3, 1.0, ao);
	ROUGHNESS = rug;
	SPECULAR = 0.3;
	AO = mix(0.15, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
}
"""


static func _shader(nome: String) -> Shader:
	if _shaders.has(nome):
		return _shaders[nome]
	var codigo := ""
	match nome:
		"pele":
			codigo = PELE
		"duro":
			codigo = DURO
		"olho":
			codigo = OLHO
		"membrana":
			codigo = MEMBRANA
		"rocha":
			codigo = ROCHA
	var s := Shader.new()
	s.code = codigo.replace("#RUIDO", Shaders.RUIDO)
	_shaders[nome] = s
	return s


static func _sm(nome: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(nome)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


## Cores de cada espécie: {campo: parâmetros do shader}.
const PALETA := {
	"gargalao": {
		"pele": {"cor_dorso": Color(0.1, 0.36, 0.46), "cor_flanco": Color(0.22, 0.6, 0.62), "cor_ventre": Color(0.92, 0.86, 0.66),
			"cor_padrao": Color(0.05, 0.16, 0.26), "cor_palpebra": Color(0.95, 0.55, 0.2), "cor_luz": Color(0.35, 1.0, 0.9),
			"padrao": 0, "freq_padrao": 0.55, "escama": 6.0, "luz": 3.0},
		"duro": {"cor_placa": Color(0.62, 0.4, 0.2), "cor_placa2": Color(1.0, 0.78, 0.4), "cor_garra": Color(0.86, 0.8, 0.66),
			"cor_garra2": Color(0.2, 0.15, 0.1)},
		"olho": {"cor_iris": Color(1.0, 0.72, 0.12), "cor_iris2": Color(0.55, 0.22, 0.02), "pupila": 0.34, "fenda": 0.0},
		"membrana": {"cor_base": Color(1.0, 0.42, 0.08), "cor_borda": Color(1.0, 0.85, 0.25), "cor_raio": Color(0.3, 0.06, 0.02)},
	},
	"corisco": {
		"pele": {"cor_dorso": Color(0.24, 0.1, 0.42), "cor_flanco": Color(0.42, 0.18, 0.6), "cor_ventre": Color(0.9, 0.82, 0.95),
			"cor_padrao": Color(1.0, 0.62, 0.08), "cor_palpebra": Color(0.12, 0.05, 0.22), "cor_luz": Color(1.0, 0.4, 0.9),
			"cor_boca": Color(0.55, 0.05, 0.2), "padrao": 2, "freq_padrao": 1.6, "escama": 14.0, "forca_padrao": 1.0},
		"duro": {"cor_placa": Color(0.95, 0.75, 0.2), "cor_placa2": Color(1.0, 0.95, 0.7), "cor_garra": Color(0.95, 0.93, 0.85),
			"cor_garra2": Color(0.1, 0.06, 0.12)},
		"olho": {"cor_iris": Color(0.3, 1.0, 0.25), "cor_iris2": Color(0.04, 0.35, 0.1), "pupila": 0.42, "fenda": 1.0, "iris": 0.8},
		"membrana": {"cor_base": Color(1.0, 0.5, 0.05), "cor_borda": Color(1.0, 0.9, 0.3), "cor_raio": Color(0.2, 0.05, 0.2)},
	},
	"bicudo": {
		"pele": {"cor_dorso": Color(0.62, 0.36, 0.08), "cor_flanco": Color(0.86, 0.6, 0.18), "cor_ventre": Color(0.96, 0.92, 0.78),
			"cor_padrao": Color(0.3, 0.12, 0.04), "cor_palpebra": Color(0.2, 0.55, 0.85), "padrao": 1, "freq_padrao": 0.9,
			"escama": 9.0, "cor_padrao2": Color(1.0, 0.9, 0.55)},
		"duro": {"cor_placa": Color(0.85, 0.18, 0.1), "cor_placa2": Color(1.0, 0.85, 0.2), "cor_garra": Color(1.0, 0.78, 0.22),
			"cor_garra2": Color(0.35, 0.12, 0.04), "brilho_placa": 0.25, "cor_brilho": Color(1.0, 0.45, 0.1)},
		"olho": {"cor_iris": Color(0.25, 0.75, 1.0), "cor_iris2": Color(0.03, 0.15, 0.45), "pupila": 0.3, "horizontal": 1.0, "iris": 0.74},
		"membrana": {"cor_base": Color(0.9, 0.2, 0.1), "cor_borda": Color(1.0, 0.8, 0.2), "cor_raio": Color(0.3, 0.05, 0.02)},
	},
	"saltim": {
		"pele": {"cor_dorso": Color(0.75, 0.85, 0.1), "cor_flanco": Color(0.95, 0.95, 0.3), "cor_ventre": Color(1.0, 0.96, 0.85),
			"cor_padrao": Color(0.95, 0.2, 0.55), "cor_palpebra": Color(0.95, 0.3, 0.55), "padrao": 3, "freq_padrao": 5.0,
			"escama": 30.0, "relevo": 0.5, "cor_luz": Color(1.0, 0.5, 0.9)},
		"duro": {"cor_placa": Color(0.95, 0.3, 0.55), "cor_placa2": Color(1.0, 0.8, 0.9), "cor_garra": Color(0.3, 0.2, 0.3),
			"cor_garra2": Color(0.05, 0.03, 0.05)},
		"olho": {"cor_iris": Color(1.0, 0.45, 0.05), "cor_iris2": Color(0.5, 0.08, 0.02), "pupila": 0.45, "iris": 0.82},
		"membrana": {"cor_base": Color(0.95, 0.25, 0.6), "cor_borda": Color(1.0, 0.85, 0.3), "cor_raio": Color(0.4, 0.05, 0.2)},
	},
	"pandorga": {
		"pele": {"cor_dorso": Color(0.06, 0.12, 0.4), "cor_flanco": Color(0.15, 0.3, 0.75), "cor_ventre": Color(0.85, 0.92, 1.0),
			"cor_padrao": Color(0.95, 0.95, 1.0), "cor_palpebra": Color(0.05, 0.08, 0.3), "padrao": 3, "freq_padrao": 3.0,
			"escama": 22.0, "cor_luz": Color(0.4, 0.9, 1.0)},
		"duro": {"cor_placa": Color(0.2, 0.5, 1.0), "cor_placa2": Color(0.7, 0.95, 1.0), "cor_garra": Color(0.9, 0.9, 0.95),
			"cor_garra2": Color(0.1, 0.1, 0.15)},
		"olho": {"cor_iris": Color(1.0, 0.25, 0.6), "cor_iris2": Color(0.3, 0.02, 0.2), "pupila": 0.4, "iris": 0.8},
		"membrana": {"cor_base": Color(1.0, 0.35, 0.1), "cor_borda": Color(1.0, 0.15, 0.55), "cor_raio": Color(0.15, 0.04, 0.2),
			"cor_ocelo": Color(0.2, 0.95, 1.0), "ocelos": 1.0, "recorte": 0.1},
	},
	"morrao": {
		"pele": {"cor_dorso": Color(0.32, 0.34, 0.4), "cor_flanco": Color(0.42, 0.45, 0.5), "cor_ventre": Color(0.6, 0.55, 0.5),
			"cor_padrao": Color(0.2, 0.22, 0.28), "cor_palpebra": Color(0.3, 0.3, 0.36), "padrao": 1, "freq_padrao": 0.25,
			"forca_padrao": 0.35, "escama": 1.6, "relevo": 1.4, "rugos": 0.8, "brilho": 0.15, "cor_luz": Color(0.4, 1.0, 0.6)},
		"duro": {"cor_placa": Color(0.45, 0.4, 0.33), "cor_placa2": Color(0.7, 0.66, 0.55), "cor_garra": Color(0.5, 0.45, 0.38),
			"cor_garra2": Color(0.15, 0.13, 0.1)},
		"olho": {"cor_iris": Color(0.95, 0.85, 0.3), "cor_iris2": Color(0.4, 0.25, 0.05), "pupila": 0.3, "iris": 0.7, "brilho_iris": 0.6},
		"membrana": {"cor_base": Color(0.3, 0.5, 0.15), "cor_borda": Color(0.5, 0.7, 0.2), "cor_raio": Color(0.1, 0.2, 0.05)},
		"rocha": {"cor_a": Color(0.5, 0.46, 0.4), "cor_b": Color(0.22, 0.2, 0.17)},
	},
}


static func material(esp: String, campo: String) -> Material:
	var chave := esp + "|" + campo
	if _mats.has(chave):
		return _mats[chave]
	var pal: Dictionary = PALETA.get(esp, PALETA["gargalao"])
	var params: Dictionary = pal.get(campo, {})
	var sh := campo if campo in ["pele", "duro", "olho", "membrana", "rocha"] else "pele"
	var m := _sm(sh, params)
	_mats[chave] = m
	return m


# =============================================================================
#  MONTAGEM
# =============================================================================
## Bicho montado: Skeleton3D próprio + a malha com pele compartilhada.
## sombra: projeta sombra (os grandes perto do trilho).
static func montar(esp: String, sombra: bool = true) -> Node3D:
	var dd := dados()
	if not dd.has(esp):
		return null
	var d: Dictionary = dd[esp]
	var raiz := Node3D.new()
	raiz.name = esp
	var sk := Skeleton3D.new()
	sk.name = "Esqueleto"
	var nomes: Array = d["nomes"]
	var pais: Array = d["pais"]
	var rests: Array = d["rest"]
	for i in nomes.size():
		sk.add_bone(nomes[i])
	for i in nomes.size():
		if int(pais[i]) >= 0:
			sk.set_bone_parent(i, int(pais[i]))
		sk.set_bone_rest(i, rests[i])
	sk.reset_bone_poses()
	raiz.add_child(sk)
	var mi := MeshInstance3D.new()
	mi.name = "Malha"
	mi.mesh = d["malha"]
	mi.skin = d["skin"]
	sk.add_child(mi)
	mi.skeleton = NodePath("..")
	var campos: Array = d["campos"]
	for s in campos.size():
		mi.set_surface_override_material(s, material(esp, str(campos[s])))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# a pele dobra além da caixa de repouso
	mi.extra_cull_margin = (mi.mesh.get_aabb().size.length()) * 0.2
	var rig := Rig.new()
	rig.iniciar(esp, raiz, sk, mi, d)
	raiz.set_meta("rig", rig)
	if esp == "morrao":
		_jardim_no_dorso(sk, rig)
	return raiz


## O colosso carrega um pedaço de selva nas costas: samambaias e capim do
## cenário (ModelosSelva) presos ao osso do tronco, balançando com o passo.
const _JARDIM := [
	[Vector3(0.4, 17.2, 0.3), 2.6], [Vector3(2.8, 16.3, -1.5), 2.2], [Vector3(-2.6, 16.7, 1.8), 2.4],
	[Vector3(0.0, 15.1, -6.0), 2.0], [Vector3(0.2, 14.7, 6.0), 2.1], [Vector3(-3.2, 15.2, -4.4), 1.7],
	[Vector3(3.4, 14.9, 4.6), 1.8], [Vector3(-1.0, 15.2, 5.6), 1.6], [Vector3(1.8, 16.0, -4.0), 1.5],
]


static func _jardim_no_dorso(sk: Skeleton3D, rig: Rig) -> void:
	if not ModelosSelva.tem_glb():
		return
	var fet: Mesh = ModelosSelva.malha("samambaia0__folha")
	var cap: Mesh = ModelosSelva.malha("capim0__folha")
	if fet == null:
		return
	var ba := BoneAttachment3D.new()
	ba.bone_name = "morrao_tronco"
	sk.add_child(ba)
	var base := rig.ponto_repouso("tronco")
	var i := 0
	for item: Array in _JARDIM:
		var mi := MeshInstance3D.new()
		var capim := cap != null and i % 3 == 2
		mi.mesh = cap if capim else fet
		mi.material_override = ModelosSelva.material("capim" if capim else "samambaia")
		var s: float = item[1] * (1.6 if capim else 1.0)
		mi.basis = Basis(Vector3.UP, float(i) * 2.1).scaled(Vector3.ONE * s)
		mi.position = (item[0] as Vector3) - base
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 700.0
		ba.add_child(mi)
		i += 1


static func criar(tipo: String) -> Node3D:
	if not tipo.begins_with("fauna_") or not tem_glb():
		return null
	var t := tipo.substr(6)
	if t == "aquecer":
		# um de cada (pequeno) para compilar os shaders e a pele antes do jogo
		var a := Node3D.new()
		var x := 0.0
		for e in ESPECIES:
			var b := montar(str(e), false)
			if b != null:
				b.scale = Vector3.ONE * 0.05
				b.position.x = x
				x += 1.0
				a.add_child(b)
		return a
	var anim := t.ends_with("_anim")
	var esp := t.trim_suffix("_anim")
	var no := montar(esp, true)
	if no == null:
		return null
	if anim:
		var av := AnimVitrine.new()
		av.rig = no.get_meta("rig")
		no.add_child(av)
	return no


## Animação da vitrine: anda no lugar, olha para a câmera e pisca.
## --vel=M/S  --pose=susto|empinar|morte|boca|pastar|voo  --t0=S
class AnimVitrine extends Node:
	var rig: Rig
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		var vel := float(Game.args.get("vel", "0"))
		rig.vel = vel
		rig.correr = clampf((vel - rig.v_andar) / maxf(rig.v_correr - rig.v_andar, 0.1), 0.0, 1.0)
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			rig.olhar_alvo = cam.global_position
			rig.olhar_quer = 1.0
		match str(Game.args.get("pose", "")):
			"susto":
				if fmod(_t, 2.5) < delta:
					rig.assustar(1.0)
			"empinar":
				rig.empinar_quer = 1.0
				rig.boca_quer = 1.0
			"morte":
				rig.morte = clampf((_t - 0.5) / 1.5, 0.0, 1.0)
			"boca":
				rig.boca_quer = 1.0
				rig.alerta = 1.0
			"alerta":
				rig.alerta = 1.0
			"pastar":
				rig.pastar_quer = 1.0
				rig.olhar_quer = 0.0
			"voo":
				rig.voando = true
		rig.atualizar(delta)


# =============================================================================
#  RIG: animação procedural de cada bicho
# =============================================================================
## Configuração por espécie. tipo: andador (patas por IK), saltador, voador.
## pernas: [coxa, canela, pé, dedos ("" = sem), fase andando, fase correndo].
## passo / passo_correr = comprimento da passada (m, no espaço do modelo).
const CFG := {
	"gargalao": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "", 0.5, 0.0], ["coxa_fd", "canela_fd", "pe_fd", "", 0.75, 0.5],
			["coxa_te", "canela_te", "pe_te", "", 0.0, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "", 0.25, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1", "pescoco2", "pescoco3"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4"], "olhos": ["d", "e"],
		"v_andar": 1.6, "v_correr": 6.5, "passo": 3.6, "passo_correr": 6.8, "erguer": 0.55, "apoio": [0.68, 0.42],
		"balanco": 0.08, "boca_max": 0.45, "pastar": [-0.55, -0.4, -0.2, 0.05, 0.3], "empinar": 0.32,
	},
	"bicudo": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "", 0.5, 0.0], ["coxa_fd", "canela_fd", "pe_fd", "", 0.75, 0.5],
			["coxa_te", "canela_te", "pe_te", "", 0.0, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "", 0.25, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3"], "olhos": ["d", "e"],
		"v_andar": 1.3, "v_correr": 5.5, "passo": 2.0, "passo_correr": 3.9, "erguer": 0.35, "apoio": [0.66, 0.42],
		"balanco": 0.06, "boca_max": 0.55, "pastar": [-0.45, -0.35, -0.25], "empinar": 0.42,
	},
	"corisco": {
		"tipo": "andador", "bipede": true,
		"pernas": [["coxa_d", "canela_d", "pe_d", "dedos_d", 0.0, 0.0], ["coxa_e", "canela_e", "pe_e", "dedos_e", 0.5, 0.5]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula", "crista": "crista",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4"], "olhos": ["d", "e"],
		"bracos": [["braco_d", "antebraco_d", "mao_d"], ["braco_e", "antebraco_e", "mao_e"]],
		"v_andar": 1.8, "v_correr": 9.0, "passo": 1.3, "passo_correr": 3.4, "erguer": 0.22, "apoio": [0.6, 0.36],
		"balanco": 0.05, "boca_max": 0.6, "pastar": [-0.35, -0.3, -0.2], "empinar": 0.35,
	},
	"saltim": {
		"tipo": "saltador",
		"pernas": [["coxa_d", "canela_d", "pe_d", "dedos_d", 0.0, 0.0], ["coxa_e", "canela_e", "pe_e", "dedos_e", 0.0, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4"], "olhos": ["d", "e"],
		"antenas": [["antena_d0", "antena_d1", "antena_d2"], ["antena_e0", "antena_e1", "antena_e2"]],
		"orelhas": ["orelha_d", "orelha_e"],
		"bracos": [["braco_d", "antebraco_d", "mao_d"], ["braco_e", "antebraco_e", "mao_e"]],
		"v_andar": 1.5, "v_correr": 5.0, "passo": 0.75, "passo_correr": 1.6, "apoio": [0.45, 0.4],
		"salto": 0.28, "boca_max": 0.4, "pastar": [-0.4, -0.4], "empinar": 0.3,
	},
	"pandorga": {
		"tipo": "voador",
		"pescoco": ["pescoco0"], "cabeca": "cabeca", "mandibula": "mandibula", "corpo": ["quadril", "tronco", "ombro"],
		"barriga": "barriga", "cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4", "cauda5"], "olhos": ["d", "e"],
		"asas": [["asaf_d", 1.0, 0.0, 1.0], ["asaf_e", -1.0, 0.0, 1.0], ["asat_d", 1.0, 0.22, 0.8], ["asat_e", -1.0, 0.22, 0.8]],
		"pes": [["coxa_d", "canela_d", "pe_d"], ["coxa_e", "canela_e", "pe_e"]],
		"boca_max": 0.5, "pastar": [], "v_andar": 6.0, "v_correr": 14.0,
	},
	"morrao": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "", 0.5, 0.5], ["coxa_md", "canela_md", "pe_md", "", 0.83, 0.0],
			["coxa_fd", "canela_fd", "pe_fd", "", 0.17, 0.5], ["coxa_te", "canela_te", "pe_te", "", 0.0, 0.0],
			["coxa_me", "canela_me", "pe_me", "", 0.33, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "", 0.67, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2"], "olhos": ["d", "e"],
		"v_andar": 1.6, "v_correr": 3.0, "passo": 6.5, "passo_correr": 8.0, "erguer": 1.6, "apoio": [0.72, 0.6],
		"balanco": 0.3, "boca_max": 0.4, "pastar": [-0.2, -0.15], "empinar": 0.0,
	},
}


class Rig extends RefCounted:
	var esp := ""
	var tipo := "andador"
	var cfg: Dictionary = {}
	var no: Node3D
	var sk: Skeleton3D
	var malha: MeshInstance3D
	var n := 0
	var pai: PackedInt32Array = PackedInt32Array()
	var rest: Array[Transform3D] = []
	var grest: Array[Transform3D] = []
	var rq: Array[Quaternion] = []
	var q: Array[Quaternion] = []
	var p: PackedVector3Array = PackedVector3Array()
	var o: Dictionary = {}
	var pernas: Array = []
	var pescoco: PackedInt32Array = PackedInt32Array()
	var cauda: PackedInt32Array = PackedInt32Array()
	var olhos: Array = []      # [olho, pálpebra]
	var antenas: Array = []    # [PackedInt32Array]
	var orelhas: PackedInt32Array = PackedInt32Array()
	var bracos: Array = []
	var asas: Array = []       # [[o0, o1, o2], lado, fase, amplitude]
	var pes_voo: Array = []
	var i_quadril := -1
	var i_tronco := -1
	var i_ombro := -1
	var i_barriga := -1
	var i_cabeca := -1
	var i_mand := -1
	var i_crista := -1
	var v_andar := 1.5
	var v_correr := 6.0
	var altura := 1.0          # altura do quadril em repouso
	# --- estado escrito pelo comportamento
	var vel := 0.0             # m/s no espaço do modelo
	var correr := 0.0          # 0 anda .. 1 corre
	var olhar_alvo := Vector3.ZERO
	var olhar_quer := 0.0
	var pastar_quer := 0.0
	var boca_quer := 0.0
	var empinar_quer := 0.0
	var alerta := 0.0          # crista/orelhas em pé
	var morte := 0.0           # 0 vivo .. 1 caído
	var voando := false
	var bater := 1.0           # voador: 0 plana .. 1 bate as asas
	var inclinar := 0.0        # voador: rolagem na curva (rad)
	# --- estado interno
	var t := 0.0
	var fase := 0.0
	var olhar := 0.0
	var pastar := 0.0
	var boca := 0.0
	var empinar := 0.0
	var susto := 0.0
	var _alerta := 0.0
	var _bater := 1.0
	var _piscar_em := 2.0
	var _piscar := 0.0
	var _semente := 0.0
	var _yaw_cab := 0.0
	var _pitch_cab := 0.0
	var _corpo_y := 0.0
	var _vy_corpo := 0.0

	func iniciar(e: String, raiz: Node3D, s: Skeleton3D, mi: MeshInstance3D, d: Dictionary) -> void:
		esp = e
		no = raiz
		sk = s
		malha = mi
		cfg = CFG.get(e, {})
		tipo = str(cfg.get("tipo", "andador"))
		var nomes: Array = d["nomes"]
		n = nomes.size()
		pai.resize(n)
		p.resize(n)
		var rests: Array = d["rest"]
		for i in n:
			var nome := str(nomes[i]).trim_prefix(e + "_")
			o[nome] = i
			pai[i] = int((d["pais"] as Array)[i])
			var r: Transform3D = rests[i]
			rest.append(r)
			rq.append(r.basis.get_rotation_quaternion())
			q.append(rq[i])
			p[i] = r.origin
		for i in n:
			grest.append(rest[i] if pai[i] < 0 else grest[pai[i]] * rest[i])
		var corpo: Array = cfg.get("corpo", [])
		i_quadril = _i(corpo[0] if corpo.size() > 0 else "")
		i_tronco = _i(corpo[1] if corpo.size() > 1 else "")
		i_ombro = _i(corpo[2] if corpo.size() > 2 else "")
		i_barriga = _i(cfg.get("barriga", ""))
		i_cabeca = _i(cfg.get("cabeca", ""))
		i_mand = _i(cfg.get("mandibula", ""))
		i_crista = _i(cfg.get("crista", ""))
		altura = grest[i_quadril].origin.y if i_quadril >= 0 else 1.0
		for nm in cfg.get("pescoco", []):
			pescoco.append(_i(nm))
		for nm in cfg.get("cauda", []):
			cauda.append(_i(nm))
		for nm in cfg.get("orelhas", []):
			orelhas.append(_i(nm))
		for lado in cfg.get("olhos", []):
			if o.has("olho_" + str(lado)):
				olhos.append([int(o["olho_" + str(lado)]), int(o["palp_" + str(lado)])])
		for cad in cfg.get("antenas", []):
			var c := PackedInt32Array()
			for nm in cad:
				c.append(_i(nm))
			antenas.append(c)
		for cad in cfg.get("bracos", []):
			bracos.append([_i(cad[0]), _i(cad[1]), _i(cad[2])])
		for a in cfg.get("asas", []):
			var pref := str(a[0])
			asas.append([[_i(pref + "0"), _i(pref + "1"), _i(pref + "2")], float(a[1]), float(a[2]), float(a[3])])
		for pe in cfg.get("pes", []):
			pes_voo.append([_i(pe[0]), _i(pe[1]), _i(pe[2])])
		for pe in cfg.get("pernas", []):
			var c := _i(pe[0])
			var k := _i(pe[1])
			var a := _i(pe[2])
			var dd := _i(pe[3])
			var H := grest[c].origin
			var K := grest[k].origin
			var A := grest[a].origin
			var T := grest[dd].origin if dd >= 0 else A
			var contato := Vector3(T.x, 0.0, T.z)
			# dica do joelho: para onde ele dobra (perpendicular à linha quadril-tornozelo)
			var ha := (A - H).normalized()
			var dica := (K - H) - ha * (K - H).dot(ha)
			if dica.length() < 0.001:
				dica = Vector3(0, 0, -1)
			pernas.append({"c": c, "k": k, "a": a, "d": dd, "H": H, "K": K, "A": A, "C": contato,
				"off": A - contato, "L1": (K - H).length(), "L2": (A - K).length(), "dica": dica.normalized(),
				"fa": float(pe[4]), "fc": float(pe[5]), "frente": pai[c] != i_quadril and pai[c] != i_tronco})
		v_andar = float(cfg.get("v_andar", 1.5))
		v_correr = float(cfg.get("v_correr", 6.0))
		_semente = randf() * 100.0
		_piscar_em = randf_range(0.5, 4.0)
		fase = randf()

	func _i(nome: Variant) -> int:
		return int(o.get(str(nome), -1))

	## Global (espaço do esqueleto) do osso i na pose atual.
	func G(i: int) -> Transform3D:
		var tr := Transform3D(Basis(q[i]), p[i])
		var j := pai[i]
		while j >= 0:
			tr = Transform3D(Basis(q[j]), p[j]) * tr
			j = pai[j]
		return tr

	func assustar(forca: float) -> void:
		susto = maxf(susto, forca)
		_piscar = 0.0

	## Posição (espaço do esqueleto) de um osso na pose de repouso.
	func ponto_repouso(nome: String) -> Vector3:
		var i := _i(nome)
		return grest[i].origin if i >= 0 else Vector3.ZERO

	## Avança a animação (chamado só para quem está perto ou à vista).
	func atualizar(dt: float) -> void:
		t += dt
		olhar = lerpf(olhar, olhar_quer, 1.0 - exp(-3.0 * dt))
		pastar = lerpf(pastar, pastar_quer, 1.0 - exp(-1.6 * dt))
		boca = lerpf(boca, boca_quer, 1.0 - exp(-8.0 * dt))
		empinar = lerpf(empinar, empinar_quer, 1.0 - exp(-3.0 * dt))
		_alerta = lerpf(_alerta, maxf(alerta, susto), 1.0 - exp(-5.0 * dt))
		_bater = lerpf(_bater, bater, 1.0 - exp(-2.5 * dt))
		susto = maxf(0.0, susto - dt * 1.6)
		_piscar_em -= dt
		if _piscar_em <= 0.0:
			_piscar_em = randf_range(1.8, 5.5)
			_piscar = 1.0
		_piscar = maxf(0.0, _piscar - dt * 6.0)
		match tipo:
			"voador":
				_posar_voador(dt)
			"saltador":
				_posar_saltador(dt)
			_:
				_posar_andador(dt)
		_aplicar()

	func _aplicar() -> void:
		for i in n:
			sk.set_bone_pose_rotation(i, q[i])
			sk.set_bone_pose_position(i, p[i])

	func _respirar() -> void:
		if i_barriga >= 0:
			var r := sin(t * (1.3 if altura > 2.0 else 2.6) + _semente) * (1.0 - morte)
			sk.set_bone_pose_scale(i_barriga, Vector3(1.0 + 0.03 * r, 1.0 + 0.03 * r, 1.0 + 0.012 * r))

	# ------------------------------------------------------------------
	#  andador: quadrúpedes, bípede e o colosso de seis patas
	# ------------------------------------------------------------------
	func _passo() -> float:
		var ps := lerpf(float(cfg.get("passo", 2.0)), float(cfg.get("passo_correr", 4.0)), correr)
		return ps * clampf(0.5 + 0.5 * absf(vel) / maxf(v_andar, 0.1), 0.5, 1.25)

	func _posar_andador(dt: float) -> void:
		var passo := _passo()
		if morte <= 0.0:
			fase = fmod(fase + dt * absf(vel) / maxf(passo, 0.05), 1.0)
		var mov := clampf(absf(vel) / maxf(v_andar * 0.4, 0.05), 0.0, 1.0) * (1.0 - morte)
		var apoio_v: Array = cfg.get("apoio", [0.65, 0.45])
		var apoio := lerpf(float(apoio_v[0]), float(apoio_v[1]), correr)
		var w := TAU * fase
		var bipede: bool = cfg.get("bipede", false)
		var nb := 2.0 if bipede else float(pernas.size()) * 0.5
		# --- corpo: sobe e desce no ritmo dos passos, balança de lado
		var bal := float(cfg.get("balanco", 0.06)) * (1.0 + correr * 1.5) * mov
		var y_corpo := -bal * (0.5 + 0.5 * cos(nb * w)) - morte * altura * 0.5
		var tranco := susto * susto
		p[i_quadril] = rest[i_quadril].origin + Vector3(sin(w) * bal * 0.6 * (1.0 if bipede else 0.0), y_corpo + tranco * altura * 0.06, tranco * altura * 0.08)
		var rolar := sin(w) * (0.05 if bipede else 0.03) * mov + morte * 0.45
		var arfar := empinar * float(cfg.get("empinar", 0.3)) + correr * mov * 0.04 * sin(nb * w + 0.6)
		if bipede:
			arfar -= correr * mov * 0.12        # corre inclinado para a frente
		q[i_quadril] = rq[i_quadril] * Quaternion(Vector3.FORWARD, rolar) * Quaternion(Vector3.RIGHT, arfar)
		if i_tronco >= 0:
			q[i_tronco] = rq[i_tronco] * Quaternion(Vector3.UP, sin(w) * 0.04 * mov) * Quaternion(Vector3.RIGHT, -tranco * 0.08 + empinar * 0.05)
		if i_ombro >= 0:
			q[i_ombro] = rq[i_ombro] * Quaternion(Vector3.FORWARD, -rolar * 0.6) * Quaternion(Vector3.RIGHT, empinar * 0.08)
		_respirar()
		# --- pernas por IK
		var erguer := float(cfg.get("erguer", 0.4)) * (1.0 + correr * 0.5)
		for pe: Dictionary in pernas:
			var c: int = pe["c"]
			var gp := G(pai[c])
			var ph := fmod(fase + lerpf(float(pe["fa"]), float(pe["fc"]), correr), 1.0)
			var curso := apoio * passo
			var z_off := 0.0
			var lift := 0.0
			if ph < apoio:
				z_off = (-0.5 + ph / apoio) * curso
			else:
				var sw := (ph - apoio) / (1.0 - apoio)
				z_off = (0.5 - smoothstep(0.0, 1.0, sw)) * curso
				lift = sin(PI * sw) * erguer
			z_off *= mov
			lift *= mov
			var C: Vector3 = pe["C"]
			var alvo := C + Vector3(0, lift, z_off)
			if empinar > 0.01 and pe["frente"]:
				# patas da frente no ar, remando
				var rem := sin(t * 5.0 + float(pe["fa"]) * TAU)
				var Hh: Vector3 = pe["H"]
				alvo = alvo.lerp(Vector3(C.x, Hh.y * 0.75 + rem * Hh.y * 0.1, C.z - Hh.y * 0.12 + rem * Hh.y * 0.12), empinar)
			if morte > 0.0:
				var Hm: Vector3 = pe["H"]
				var dobra := Vector3(C.x * 1.3, Hm.y * 0.35, Hm.z + (-0.25 if pe["frente"] else 0.25) * Hm.y)
				alvo = alvo.lerp(dobra, morte)
			_ik_perna(pe, gp, alvo, lift / maxf(erguer, 0.01))
		_posar_bracos(w, mov)
		_posar_pescoco(dt, mov)
		_posar_cauda(mov, w)
		_posar_olhos()

	## IK de dois ossos: quadril (c) -> joelho (k) -> tornozelo (a), com o
	## tornozelo em contato + off (pé de pilar: off = altura do tornozelo;
	## digitígrado: o metatarso guarda o ângulo de repouso e os dedos pisam).
	func _ik_perna(pe: Dictionary, gp: Transform3D, contato: Vector3, ergue: float) -> void:
		var c: int = pe["c"]
		var k: int = pe["k"]
		var a: int = pe["a"]
		var H := gp * rest[c].origin
		var L1: float = pe["L1"]
		var L2: float = pe["L2"]
		var A := contato + (pe["off"] as Vector3)
		var dvec := A - H
		var dist := clampf(dvec.length(), absf(L1 - L2) + 0.02 * L1, (L1 + L2) * 0.999)
		var dir := dvec.normalized()
		var ca := (L1 * L1 - L2 * L2 + dist * dist) / (2.0 * dist)
		var h := sqrt(maxf(L1 * L1 - ca * ca, 0.0))
		# a dica do joelho acompanha o giro do corpo (rolagem e empinada)
		var dica: Vector3 = gp.basis * (pe["dica"] as Vector3)
		var dp := dica - dir * dica.dot(dir)
		dp = dp.normalized() if dp.length() > 0.001 else dica
		var K := H + dir * ca + dp * h
		var Areal := H + dir * dist
		var K0: Vector3 = pe["K"]
		var H0: Vector3 = pe["H"]
		var A0: Vector3 = pe["A"]
		var qc := Quaternion((K0 - H0).normalized(), (K - H).normalized())
		var de := qc * (A0 - K0).normalized()
		var qk := Quaternion(de.normalized(), (Areal - K).normalized()) * qc
		var gpq := gp.basis.get_rotation_quaternion()
		q[c] = gpq.inverse() * qc
		q[k] = qc.inverse() * qk
		# pé: guarda a orientação de repouso; na volta aponta os dedos para baixo
		var qa := Quaternion(Vector3.RIGHT, -ergue * 0.45 - morte * 0.5)
		q[a] = qk.inverse() * qa
		var dd: int = pe["d"]
		if dd >= 0:
			q[dd] = qa.inverse() * Quaternion(Vector3.RIGHT, -ergue * 0.6)

	func _posar_bracos(w: float, mov: float) -> void:
		var i := 0
		for br: Array in bracos:
			var lado := 1.0 if i == 0 else -1.0
			var bal := sin(w + PI * float(i)) * 0.25 * mov
			var ataque := maxf(empinar, susto * 0.6)
			q[br[0]] = rq[br[0]] * Quaternion(Vector3.RIGHT, bal + ataque * 0.9 - morte * 0.4) * Quaternion(Vector3.FORWARD, lado * ataque * 0.3)
			q[br[1]] = rq[br[1]] * Quaternion(Vector3.RIGHT, -0.2 - ataque * 0.6 + sin(t * 2.0 + float(i)) * 0.05)
			q[br[2]] = rq[br[2]] * Quaternion(Vector3.RIGHT, ataque * 0.5 + morte * 0.5)
			i += 1

	func _posar_pescoco(dt: float, mov: float) -> void:
		if i_cabeca < 0:
			return
		var nn := pescoco.size()
		var yaw := 0.0
		var pitch := 0.0
		if olhar > 0.01 and is_instance_valid(no) and no.is_inside_tree():
			var alvo := no.global_transform.affine_inverse() * olhar_alvo
			var base := grest[pescoco[0]].origin if nn > 0 else grest[i_cabeca].origin
			var cab := grest[i_cabeca].origin
			var v := alvo - base
			yaw = atan2(-v.x, -v.z)
			var vc := alvo - cab
			pitch = atan2(vc.y, Vector2(vc.x, vc.z).length())
		_yaw_cab = lerpf(_yaw_cab, clampf(yaw, -1.5, 1.5) * olhar, 1.0 - exp(-3.5 * dt))
		_pitch_cab = lerpf(_pitch_cab, clampf(pitch, -0.6, 0.8) * olhar, 1.0 - exp(-3.5 * dt))
		var past: Array = cfg.get("pastar", [])
		var balanco := (sin(t * 0.7 + _semente) * 0.05 + sin(t * 1.9 + _semente * 2.0) * 0.02) * (1.0 - morte)
		for i in nn:
			var b := pescoco[i]
			var f := float(i + 1) / float(maxi(nn, 1))
			var pp := float(past[i]) * pastar if i < past.size() else 0.0
			var y_i := _yaw_cab * 0.75 / float(nn) + balanco * (1.0 - pastar) * 0.6
			var p_i := pp + _pitch_cab * 0.3 / float(nn) + susto * 0.12 * f + empinar * 0.08 - morte * 0.3
			q[b] = rq[b] * Quaternion(Vector3.UP, y_i) * Quaternion(Vector3.RIGHT, p_i)
		var pc := float(past[nn]) * pastar if past.size() > nn else 0.0
		var y_cab := _yaw_cab * (0.25 if nn > 0 else 1.0)
		q[i_cabeca] = rq[i_cabeca] * Quaternion(Vector3.UP, y_cab) * Quaternion(Vector3.RIGHT, pc + _pitch_cab * 0.6 + susto * 0.2 + empinar * 0.3 - morte * 0.35)
		if i_mand >= 0:
			var mast := absf(sin(t * 5.0 + _semente)) * pastar * 0.35
			var bm := maxf(boca, maxf(susto * 0.5, mast))
			q[i_mand] = rq[i_mand] * Quaternion(Vector3.RIGHT, -bm * float(cfg.get("boca_max", 0.4)))
		if i_crista >= 0:
			q[i_crista] = rq[i_crista] * Quaternion(Vector3.RIGHT, lerpf(0.55, -0.12, maxf(_alerta, empinar)) + sin(t * 3.0) * 0.03)
		for i in orelhas.size():
			var b := orelhas[i]
			var lado := 1.0 if i == 0 else -1.0
			var abano := sin(t * 1.7 + _semente + float(i)) * 0.12
			q[b] = rq[b] * Quaternion(Vector3.FORWARD, lado * (lerpf(-0.35, 0.25, _alerta) + abano)) * Quaternion(Vector3.UP, lado * _alerta * 0.3)
		_posar_antenas(dt)

	func _posar_antenas(dt: float) -> void:
		var j := 0
		for cad: PackedInt32Array in antenas:
			var lado := 1.0 if j == 0 else -1.0
			for i in cad.size():
				var b := cad[i]
				var f := float(i + 1) / float(cad.size())
				var mola := sin(t * 2.3 + _semente + f * 1.4 + float(j)) * 0.08 + clampf(-_vy_corpo * 0.25, -0.5, 0.5) * f
				var olho_y := _yaw_cab * 0.25 * f
				q[b] = rq[b] * Quaternion(Vector3.UP, olho_y + lado * _alerta * 0.1) * Quaternion(Vector3.RIGHT, mola + _pitch_cab * 0.15 - morte * 0.5 * f) * Quaternion(Vector3.FORWARD, lado * (0.05 - _alerta * 0.15))
			j += 1

	func _posar_cauda(mov: float, w: float) -> void:
		var nc := cauda.size()
		for i in nc:
			var b := cauda[i]
			var u := float(i + 1) / float(nc)
			var amp := (0.05 + 0.08 * mov + correr * 0.06 + susto * 0.1) * (0.4 + u)
			var yaw := sin(w + t * 0.4 - u * 2.2 + _semente) * amp + sin(t * 0.9 + _semente - u * 1.5) * 0.05 * (1.0 - mov)
			var pit := (-0.05 * correr + susto * 0.12 - empinar * 0.1) * (1.0 - u * 0.4) - morte * 0.1
			if tipo == "voador":
				yaw = sin(t * 1.4 + _semente - u * 2.5) * 0.08 * u - inclinar * 0.3 * u
				pit = sin(t * 2.1 - u * 2.0) * 0.04
			q[b] = rq[b] * Quaternion(Vector3.UP, yaw * (1.0 - morte * 0.7)) * Quaternion(Vector3.RIGHT, pit)

	func _posar_olhos() -> void:
		var fecha := clampf(_piscar * 2.0, 0.0, 1.0)
		fecha = maxf(fecha, morte)
		var abre := _alerta * 0.2
		var alvo_s := Vector3.ZERO
		var ok := olhar > 0.01 and is_instance_valid(no) and no.is_inside_tree()
		if ok:
			alvo_s = no.global_transform.affine_inverse() * olhar_alvo
		for par: Array in olhos:
			var oi: int = par[0]
			var pi: int = par[1]
			var giro := Quaternion.IDENTITY
			if ok:
				var alvo_l := G(pai[oi]).affine_inverse() * alvo_s
				var d := rest[oi].basis.inverse() * (alvo_l - rest[oi].origin)
				var yaw := clampf(atan2(-d.x, -d.z), -0.5, 0.5) * olhar
				var pit := clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.35, 0.35) * olhar
				giro = Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pit)
			q[oi] = rq[oi] * giro
			q[pi] = rq[pi] * Quaternion(Vector3.RIGHT, -fecha * 1.75 + abre)

	# ------------------------------------------------------------------
	#  saltador: as duas patas juntas, o corpo voa entre um pulo e outro
	# ------------------------------------------------------------------
	func _posar_saltador(dt: float) -> void:
		var passo := _passo()
		var mov := clampf(absf(vel) / maxf(v_andar * 0.3, 0.05), 0.0, 1.0) * (1.0 - morte)
		if morte <= 0.0 and mov > 0.01:
			fase = fmod(fase + dt * absf(vel) / maxf(passo, 0.05), 1.0)
		var apoio_v: Array = cfg.get("apoio", [0.45, 0.4])
		var apoio := lerpf(float(apoio_v[0]), float(apoio_v[1]), correr)
		var h_salto := float(cfg.get("salto", 0.25)) * (0.6 + 0.6 * correr) * mov
		var y_corpo := 0.0
		var arfar := 0.0
		var curso := apoio * passo * mov
		var z_pe := 0.0
		var lift := 0.0
		if fase < apoio:
			var sa := fase / apoio
			y_corpo = -sin(PI * sa) * altura * 0.18 * mov        # agacha e empurra
			arfar = -sin(PI * sa) * 0.15 * mov
			z_pe = (-0.5 + sa) * curso
		else:
			var sv := (fase - apoio) / (1.0 - apoio)
			y_corpo = sin(PI * sv) * h_salto
			arfar = sin(TAU * sv) * 0.18 * mov
			z_pe = (0.5 - smoothstep(0.0, 1.0, sv)) * curso
			lift = y_corpo * 0.9 + sin(PI * sv) * altura * 0.15 * mov
		var y_ant := _corpo_y
		_corpo_y = y_corpo
		_vy_corpo = lerpf(_vy_corpo, (y_corpo - y_ant) / maxf(dt, 0.001), 0.3)
		# parado: respira, mexe a cabeça e às vezes dá um pulinho no lugar
		var tranco := susto * susto
		y_corpo += -morte * altura * 0.45 + tranco * altura * 0.15
		p[i_quadril] = rest[i_quadril].origin + Vector3(0, y_corpo, 0)
		q[i_quadril] = rq[i_quadril] * Quaternion(Vector3.FORWARD, morte * 1.2) * Quaternion(Vector3.RIGHT, arfar + empinar * 0.3)
		if i_tronco >= 0:
			q[i_tronco] = rq[i_tronco] * Quaternion(Vector3.RIGHT, -arfar * 0.4 + empinar * 0.15)
		if i_ombro >= 0:
			q[i_ombro] = rq[i_ombro] * Quaternion(Vector3.RIGHT, -arfar * 0.3)
		_respirar()
		for pe: Dictionary in pernas:
			var gp := G(pai[int(pe["c"])])
			var C: Vector3 = pe["C"]
			var alvo := C + Vector3(0, lift, z_pe)
			if morte > 0.0:
				alvo = alvo.lerp(C + Vector3(0, altura * 0.1, 0.1 * altura), morte)
			_ik_perna(pe, gp, alvo, clampf(lift / maxf(altura * 0.2, 0.01), 0.0, 1.0))
		_posar_bracos(0.0, 0.0)
		_posar_pescoco(dt, mov)
		_posar_cauda(mov * 0.5, TAU * fase)
		_posar_olhos()

	# ------------------------------------------------------------------
	#  voador: quatro asas batendo fora de fase (ou planando)
	# ------------------------------------------------------------------
	func _posar_voador(dt: float) -> void:
		var freq := lerpf(1.8, 3.2, correr)
		fase = fmod(fase + dt * freq * maxf(_bater, 0.15), 1.0)
		var w := TAU * fase
		var caindo := morte
		for a: Array in asas:
			var ossos: Array = a[0]
			var lado: float = a[1]
			var ph := w - TAU * float(a[2])
			var amp := float(a[3]) * (0.12 + 0.55 * _bater) * (1.0 - caindo)
			var plano := 0.1 * (1.0 - _bater)          # diedro ao planar
			var ang := sin(ph) * amp + plano + caindo * (0.9 + sin(t * 9.0 + lado) * 0.4)
			q[ossos[0]] = rq[ossos[0]] * Quaternion(Vector3.BACK, lado * ang) * Quaternion(Vector3.UP, -lado * cos(ph) * 0.12 * _bater)
			q[ossos[1]] = rq[ossos[1]] * Quaternion(Vector3.BACK, lado * sin(ph - 0.7) * amp * 0.45)
			q[ossos[2]] = rq[ossos[2]] * Quaternion(Vector3.BACK, lado * (sin(ph - 1.3) * amp * 0.35 - caindo * 0.4))
		# corpo sobe a cada batida, rola na curva
		var sobe := -sin(w) * 0.05 * _bater
		p[i_quadril] = rest[i_quadril].origin + Vector3(0, sobe, 0)
		q[i_quadril] = rq[i_quadril] * Quaternion(Vector3.FORWARD, -inclinar) * Quaternion(Vector3.RIGHT, susto * 0.3)
		_respirar()
		for pe: Array in pes_voo:
			q[pe[0]] = rq[pe[0]] * Quaternion(Vector3.RIGHT, 0.2 + sin(t * 1.3) * 0.05)
			q[pe[2]] = rq[pe[2]] * Quaternion(Vector3.RIGHT, -0.4 - susto * 0.4)
		_posar_pescoco(dt, 0.0)
		_posar_cauda(1.0, w)
		_posar_olhos()

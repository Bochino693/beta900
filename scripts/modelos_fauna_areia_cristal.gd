class_name ModelosFaunaAreiaCristal
extends RefCounted
## =============================================================================
##  GALÁXIA X — FAUNA DE ARENÁRIA E DE CRISTALIS: bichos esculpidos com esqueleto.
##
##  As malhas vêm de modelos3d/fauna_areia_cristal.glb, geradas por
##  ferramentas/esculpir/fauna_areia_cristal.py (mesmo escultor da fauna de
##  Verdânia, com peças minerais de facetas planas). Cada espécie tem a árvore
##  de ossos "<espécie>_<osso>" e uma malha com pele; aqui o esqueleto é
##  recriado por bicho (malha, pele e materiais compartilhados) e a classe Rig
##  faz a animação procedural (cópia ampliada da Rig de ModelosFauna):
##    - andador: passada por IK de dois ossos, com fase por pata (4 ou 6),
##      pés que acham o chão de verdade no colosso (terreno por pata),
##      agachar (o broquel se fecha no casco);
##    - nadador: o sulcador ondula o corpo e rema dentro da areia;
##    - girandola: três asas que flexionam enquanto o bicho gira;
##    - voador: a prismela bate quatro asas de vitral;
##    - flutuante: a opalina pulsa o sino, ondula a saia e os tentáculos;
##    - pescoço/cabeça/olhos olhando para a nave, pálpebras piscando,
##      respiração, boca no urro, susto, empinar, queda e morte.
##
##  ARENÁRIA: andejo (andarilho de palafitas com orelhas-vela), broquel (casco
##  de escudos de espelho), sulcador (predador que nada na areia), girandola
##  (planador de três asas que gira nas térmicas), duneiro (colosso: o morro
##  que anda). CRISTALIS: drusa (hexápode com geodos no lombo), talhador
##  (predador de lâminas de obsidiana), prismela (mariposa de asas de vitral),
##  opalina (sino translúcido com coração de cristal), carrilhao (colosso com
##  tubos de órgão de cristal que canta).
##
##  criar("fauna_<espécie>") devolve o Node3D do bicho (meta "rig" = Rig);
##  "fauna_<espécie>_anim" já vem animado para a vitrine (--vel=M/S e
##  --pose=susto|empinar|morte|boca|alerta|pastar|voo|agachar|canto);
##  "fauna_aquecer_arenaria" / "fauna_aquecer_cristalis" monta um de cada
##  (minúsculo) para compilar shaders. null se o .glb faltar.
##
##  Shaders: PELE/DURO/OLHO/MEMBRANA copiados de ModelosFauna e ampliados
##  (poeira assentada, faixas nas pernas, brilho iridescente, olho composto),
##  ROCHA (arenito em estratos; areia com marolas ou crosta mineral que
##  cintila), CRISTAL (facetas com arestas vivas, veios, dispersão em arco-íris
##  e "canto" por instância), ESPELHO (escudos espelhados com reflexo do céu e
##  do sol), VITRAL (asas de células coloridas com chumbo) e BOLHA (sino
##  translúcido com película iridescente).
## =============================================================================

const GLB := "res://modelos3d/fauna_areia_cristal.glb"
const ARENARIA := ["andejo", "broquel", "sulcador", "girandola", "duneiro"]
const CRISTALIS := ["drusa", "talhador", "prismela", "opalina", "carrilhao"]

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
		# o importador junta os esqueletos num só: fica com os "<espécie>_..."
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
		var campos: Array = []
		for s in mi.mesh.get_surface_count():
			var mt := mi.mesh.surface_get_material(s)
			campos.append(mt.resource_name.get_slice("__", 1) if mt != null else "pele")
		d["campos"] = campos
		_dados[esp] = d
	raiz.free()
	return _dados


static func tem_glb() -> bool:
	return dados().has("andejo")


static func tem(esp: String) -> bool:
	return dados().has(esp)


# =============================================================================
#  SHADERS
# =============================================================================
## Pele (de ModelosFauna, ampliada): UV = (x, y), UV2 = (z, marca) na pose de
## repouso; marca 0 pele, 1 pálpebra, 2 luz, 3 boca. COLOR: R oclusão,
## G convexidade, B normal.y de repouso. Novos: padrao 4 (faixas só nas
## pernas, abaixo de y_listras), poeira assentada (no dorso e nas pernas,
## abaixo de y_poeira) e irid (película iridescente no contorno).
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
uniform vec3 cor_poeira : source_color = vec3(0.78, 0.55, 0.33);
uniform float luz = 2.5;
uniform int padrao = 0;
uniform float freq_padrao = 1.0;
uniform float forca_padrao = 0.85;
uniform vec3 eixo_padrao = vec3(0.0, 0.0, 1.0);
uniform float y_listras = 3.0;
uniform float escama = 7.0;
uniform float relevo = 1.0;
uniform float rugos = 0.62;
uniform float brilho = 0.15;
uniform float ventre_ini = 0.28;
uniform float ventre_fim = 0.48;
uniform float poeira = 0.0;
uniform float y_poeira = 1.0;
uniform float irid = 0.0;
// legibilidade de longe (ajustada pela fase): contorno escuro e aro de luz
uniform float silhueta = 0.0;
uniform float aro = 0.0;
uniform vec3 cor_aro : source_color = vec3(0.7, 0.85, 1.0);
#RUIDO
varying vec3 p_rep;
varying flat float v_marca;
varying float v_cima;
void vertex() {
	p_rep = vec3(UV.x, UV.y, UV2.x);
	v_marca = UV2.y;
	v_cima = COLOR.b;
}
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
	vec2 ce = celula(p * escama);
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
	float cima = v_cima;
	float ventre = 1.0 - smoothstep(ventre_ini, ventre_fim, cima + (n1 - 0.5) * 0.12);
	vec3 c = mix(cor_flanco, cor_dorso, smoothstep(0.55, 0.85, cima + (n1 - 0.5) * 0.2));
	float pd = 0.0;
	float contorno = 0.0;
	float coord = dot(p, eixo_padrao);
	if (padrao == 0) {
		float s = sin(coord * freq_padrao * 6.283 + n1 * 3.2 + p.x * 0.4);
		pd = smoothstep(0.35, 0.6, s);
	} else if (padrao == 1) {
		vec2 cm = celula(p * freq_padrao + vec3(n1 * 0.6));
		pd = 1.0 - smoothstep(0.32, 0.4, cm.x);
		contorno = smoothstep(0.12, 0.2, cm.x) * pd;
	} else if (padrao == 2) {
		float s = sin(coord * freq_padrao * 6.283 + n1 * 5.0 + p.y * 1.3 + n2 * 0.8);
		pd = smoothstep(0.55, 0.75, s) * smoothstep(0.25, 0.6, ruido3(p * vec3(0.8, 2.5, 0.8)) + 0.3);
	} else if (padrao == 3) {
		vec2 cm = celula(p * freq_padrao);
		pd = 1.0 - smoothstep(0.18, 0.26, cm.x);
	} else {
		// faixas só nas pernas (abaixo de y_listras), um pouco tortas
		float s = sin(p.y * freq_padrao * 6.283 + n1 * 2.4 + n2 * 0.6);
		pd = smoothstep(0.2, 0.55, s) * (1.0 - smoothstep(y_listras - 0.6, y_listras, p.y));
	}
	float mascara = padrao == 4 ? 1.0 : (1.0 - ventre) * smoothstep(0.25, 0.55, cima + 0.15);
	pd *= forca_padrao * mascara;
	c = mix(c, cor_padrao, pd);
	c = mix(c, cor_padrao2, contorno * forca_padrao * 0.8);
	c = mix(c, cor_ventre, ventre * (padrao == 4 ? 1.0 - pd : 1.0));
	c *= 0.82 + h * 0.22 + n2 * 0.06;
	float rug = rugos - h * 0.08;
	// poeira assentada: no alto do lombo e nas pernas
	if (poeira > 0.0) {
		float pp = max(smoothstep(0.78, 0.97, cima) * 0.7, 1.0 - smoothstep(y_poeira * 0.35, y_poeira, p.y));
		pp *= poeira * smoothstep(0.25, 0.7, n1 + n2 * 0.4);
		c = mix(c, cor_poeira * (0.85 + n2 * 0.3), pp);
		rug = mix(rug, 0.92, pp);
	}
	c *= mix(0.35, 1.0, smoothstep(0.05, 0.8, ao));
	c *= 0.92 + clamp(conv - 0.5, -0.3, 0.3) * 0.45;
	vec3 emi = vec3(0.0);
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
	if (irid > 0.0) {
		float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		vec3 film = 0.5 + 0.5 * cos(6.283 * (vec3(0.0, 0.33, 0.67) + fr * 1.3 + p.y * 0.25 + n1));
		emi += film * fr * irid * 0.35;
		c = mix(c, c * film * 1.6, fr * irid * 0.4);
	}
	// de longe o bicho ganha um contorno escuro discreto (e, onde o fundo é
	// escuro, um aro de luz) para não sumir na paisagem; de perto nada muda
	float fr_s = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float longe = smoothstep(16.0, 60.0, length(VERTEX));
	c *= 1.0 - silhueta * longe * smoothstep(0.45, 0.9, fr_s);
	emi += cor_aro * aro * longe * fr_s * fr_s * fr_s;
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

## Placas, garras, dentes, presas (de ModelosFauna). UV2.y: 0 placa, 1 garra.
const DURO := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_placa : source_color = vec3(0.32, 0.3, 0.22);
uniform vec3 cor_placa2 : source_color = vec3(0.75, 0.7, 0.5);
uniform vec3 cor_garra : source_color = vec3(0.85, 0.8, 0.65);
uniform vec3 cor_garra2 : source_color = vec3(0.12, 0.1, 0.08);
uniform float brilho_placa = 0.0;
uniform vec3 cor_brilho : source_color = vec3(1.0, 0.5, 0.2);
uniform float verniz = 0.0;
uniform float silhueta = 0.0;
uniform float aro = 0.0;
uniform vec3 cor_aro : source_color = vec3(0.7, 0.85, 1.0);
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
		c = mix(cor_placa * 0.6, cor_placa, smoothstep(0.2, 0.8, ao) * (0.7 + n * 0.6));
		c = mix(c, cor_placa2, smoothstep(0.55, 0.85, conv) * 0.7);
		c *= 0.85 + fino * 0.25;
		rug = 0.55 + fino * 0.2 - verniz * 0.4;
	} else {
		float veio = ruido3(vec3(p.x * 40.0, p.y * 6.0, p.z * 40.0));
		c = mix(cor_garra2, cor_garra, smoothstep(0.15, 0.85, ao) * (0.75 + veio * 0.4));
		c = mix(c, cor_garra2, smoothstep(0.7, 0.95, conv) * 0.5);
		rug = 0.32 + veio * 0.15;
	}
	float fr_s = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float longe = smoothstep(16.0, 60.0, length(VERTEX));
	c *= 1.0 - silhueta * longe * smoothstep(0.45, 0.9, fr_s);
	ALBEDO = c * mix(0.4, 1.0, ao);
	ROUGHNESS = rug;
	SPECULAR = 0.5;
	CLEARCOAT = verniz;
	AO = mix(0.2, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
	EMISSION = cor_brilho * brilho_placa * smoothstep(0.6, 0.9, conv) * (1.0 - v_marca)
			+ cor_aro * aro * longe * fr_s * fr_s * fr_s;
}
"""

## Olho (de ModelosFauna): UV = (x, y), UV2.x = z da direção local (z = olhar).
## composto = 1: olho de inseto (facetas, sem esclera nem pupila).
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
uniform float composto = 0.0;
#RUIDO
varying vec3 d_olho;
void vertex() {
	d_olho = vec3(UV.x, UV.y, UV2.x);
}
void fragment() {
	vec3 d = normalize(d_olho);
	if (composto > 0.5) {
		vec3 g = d * 16.0;
		vec3 f = abs(fract(g) - 0.5);
		float borda = smoothstep(0.36, 0.48, max(max(f.x, f.y), f.z));
		float h = hash13(floor(g));
		vec3 ci = mix(cor_iris2, cor_iris, 0.4 + 0.6 * h);
		float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		vec3 film = 0.5 + 0.5 * cos(6.283 * (vec3(0.0, 0.33, 0.67) + fr + h * 0.3));
		ALBEDO = mix(ci, vec3(0.02), borda * 0.7) * 0.4;
		ROUGHNESS = 0.15;
		SPECULAR = 0.8;
		CLEARCOAT = 1.0;
		EMISSION = (ci * 0.5 + film * fr) * brilho_iris * (1.0 - borda * 0.6);
	} else {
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
		ci = mix(ci, cor_iris2 * 0.25, smoothstep(0.85, 1.0, t));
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
}
"""

## Membranas (de ModelosFauna): UV = (u ao longo, v base->borda), UV2.x = raios.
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
	float limite = 1.0 - recorte * pow(1.0 - fr, 1.6) * smoothstep(0.0, 0.3, v);
	ALPHA = 1.0 - smoothstep(limite - 0.02, limite, v);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	float aa = fwidth(k) * 1.2 + 0.02;
	float raio = 1.0 - smoothstep(0.0, aa + 0.05, (1.0 - fr) * 0.5 * (1.0 + v));
	float n = fbm3(vec3(u * 9.0, v * 4.0, 1.3), 3);
	vec3 c = mix(cor_base, cor_borda, smoothstep(0.2, 1.0, v + (n - 0.5) * 0.3));
	float veia = smoothstep(0.85, 0.95, 1.0 - abs(ruido3(vec3(u * 60.0, v * 8.0, 0.0)) * 2.0 - 1.0));
	c = mix(c, cor_raio, max(raio, veia * 0.35));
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

## Rocha do colosso: marca 0 = arenito/basalto em estratos; marca 1 = areia
## com marolas (estilo 0) ou crosta mineral com micro-cristais (estilo 1).
const ROCHA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_a : source_color = vec3(0.72, 0.45, 0.28);
uniform vec3 cor_b : source_color = vec3(0.42, 0.24, 0.14);
uniform vec3 cor_c : source_color = vec3(0.86, 0.62, 0.38);
uniform vec3 cor_d : source_color = vec3(0.7, 0.47, 0.28);
uniform vec3 cor_cintila : source_color = vec3(1.0, 0.9, 0.7);
uniform float estratos = 1.0;
uniform int estilo = 0;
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
	vec3 emi = vec3(0.0);
	if (v_marca < 0.5) {
		float faixa = sin(p.y * 6.5 + n * 3.0) * 0.5 + 0.5;
		float faixa2 = sin(p.y * 17.0 + n * 5.0) * 0.5 + 0.5;
		c = mix(cor_b, cor_a, smoothstep(0.25, 0.75, n));
		c = mix(c, cor_a * 1.2 + 0.03, smoothstep(0.6, 0.95, faixa) * 0.45 * estratos);
		c = mix(c, cor_b * 0.8, smoothstep(0.75, 0.95, faixa2) * 0.3 * estratos);
		c = mix(c, c * 1.3 + 0.03, smoothstep(0.6, 0.88, conv) * 0.5);
		c *= 0.85 + n2 * 0.25;
	} else if (estilo == 0) {
		// areia: marolas do vento e grãos que brilham
		float m = sin(dot(p.xz, vec2(1.7, 0.9)) * 4.6 + n * 7.0 + n2 * 0.8);
		float mancha = smoothstep(0.3, 0.75, n);
		c = mix(cor_d, cor_c, smoothstep(-0.6, 0.8, m) * 0.3 + mancha * 0.45 + n2 * 0.2);
		c *= mix(0.75, 1.0, smoothstep(0.3, 0.9, v_cima));
		float g = step(0.985, hash13(floor(p * 90.0)));
		emi = cor_cintila * g * 0.6 * smoothstep(0.5, 0.9, v_cima);
		rug = 0.95;
	} else {
		// crosta mineral: grossa, escura, salpicada de micro-cristais
		c = mix(cor_d, cor_c, smoothstep(0.3, 0.8, n)) * (0.75 + n2 * 0.4);
		vec3 cel = floor(p * 40.0);
		float g = step(0.965, hash13(cel));
		float pisca = 0.5 + 0.5 * sin(TIME * 2.5 + hash13(cel + 7.0) * 30.0);
		emi = cor_cintila * g * pisca * 1.2;
		c = mix(c, cor_cintila * 0.6, g * 0.5);
		rug = mix(0.9, 0.2, g);
	}
	ALBEDO = c * mix(0.3, 1.0, ao);
	ROUGHNESS = rug;
	SPECULAR = 0.3;
	AO = mix(0.15, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
	EMISSION = emi;
}
"""

## Cristal de facetas planas: COLOR.rgb = baricêntrica (arestas reais),
## COLOR.a = oclusão; UV2.y = marca (0 cor principal, 1 cristal claro, 2
## obsidiana). Opaco (barato, sem ordenação): o "vidro" vem do interior
## escuro com veios, da aresta acesa, do brilho especular e da dispersão em
## arco-íris pelo ângulo de visão. instance uniform canto: pulso por bicho.
const CRISTAL := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_a : source_color = vec3(0.55, 0.25, 0.95);
uniform vec3 cor_b : source_color = vec3(0.8, 0.95, 1.0);
uniform vec3 cor_obs : source_color = vec3(0.03, 0.025, 0.05);
uniform vec3 cor_brilho_obs : source_color = vec3(0.55, 0.3, 1.0);
uniform float brilho = 0.6;
uniform float dispersao = 0.7;
instance uniform float canto = 0.0;
#RUIDO
varying vec3 p_rep;
varying flat float v_marca;
void vertex() {
	p_rep = vec3(UV.x, UV.y, UV2.x);
	v_marca = UV2.y;
}
void fragment() {
	vec3 b = COLOR.rgb;
	float ao = COLOR.a;
	float borda = min(b.x, min(b.y, b.z));
	float w = fwidth(borda) * 1.5;
	float aresta = 1.0 - smoothstep(0.0, w + 0.02, borda);
	vec3 p = p_rep;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 3.0);
	float veio = fbm3(p * 3.0 + vec3(0.0, TIME * 0.03, 0.0), 3);
	vec3 arco = 0.5 + 0.5 * cos(6.283 * (vec3(0.0, 0.33, 0.67) + ndv * 1.7 + p.y * 0.35));
	vec3 c;
	vec3 e;
	float pulso = canto * (0.6 + 0.4 * sin(TIME * 9.0 + p.y * 2.0));
	if (v_marca > 1.5) {
		c = cor_obs * (0.7 + veio * 0.6);
		e = cor_brilho_obs * aresta * 0.35 + arco * fres * dispersao * 0.25;
		ROUGHNESS = 0.06;
	} else {
		vec3 base = v_marca > 0.5 ? cor_b : cor_a;
		c = base * (0.3 + 0.7 * smoothstep(0.2, 0.85, veio)) * 0.55;
		c = mix(c, base, aresta * 0.5);
		e = (base * 0.25 * veio + base * aresta * 0.8 + arco * fres * dispersao * 0.7) * brilho;
		ROUGHNESS = 0.04 + veio * 0.06;
	}
	e *= 1.0 + pulso * 4.0;
	ALBEDO = c * mix(0.45, 1.0, ao);
	METALLIC = 0.0;
	SPECULAR = 0.9;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.02;
	RIM = 0.35;
	RIM_TINT = 0.8;
	EMISSION = e * mix(0.5, 1.0, ao);
}
"""

## Escudos de espelho do broquel: metal polido com um céu falso refletido
## (garante o brilho mesmo sem sonda de reflexo) e o reflexo seco do sol.
const ESPELHO := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_espelho : source_color = vec3(0.95, 0.9, 0.78);
uniform vec3 cor_borda : source_color = vec3(0.3, 0.24, 0.18);
uniform vec3 ceu_alto : source_color = vec3(0.55, 0.62, 0.75);
uniform vec3 ceu_baixo : source_color = vec3(0.95, 0.7, 0.45);
uniform vec3 chao : source_color = vec3(0.45, 0.28, 0.16);
uniform vec3 dir_sol = vec3(0.3, 0.6, -0.7);
uniform float reflexo = 0.5;
#RUIDO
varying vec3 p_rep;
void vertex() {
	p_rep = vec3(UV.x, UV.y, UV2.x);
}
void fragment() {
	vec3 b = COLOR.rgb;
	float ao = COLOR.a;
	float borda = min(b.x, min(b.y, b.z));
	float w = fwidth(borda) * 1.5;
	float aresta = 1.0 - smoothstep(0.0, w + 0.03, borda);
	vec3 p = p_rep;
	float n = ruido3(p * 25.0);
	float risco = smoothstep(0.78, 0.82, ruido3(vec3(p.x * 90.0, p.y * 4.0, p.z * 90.0)));
	vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz);
	vec3 ceu = r.y > 0.0 ? mix(ceu_baixo, ceu_alto, smoothstep(0.0, 0.6, r.y)) : mix(ceu_baixo * 0.6, chao, smoothstep(0.0, -0.3, r.y));
	float sol = pow(max(dot(r, normalize(dir_sol)), 0.0), 600.0);
	ALBEDO = mix(cor_espelho, cor_borda, aresta * 0.8) * mix(0.5, 1.0, ao);
	METALLIC = 1.0 - aresta * 0.6;
	ROUGHNESS = 0.06 + n * 0.05 + risco * 0.25 + aresta * 0.35;
	SPECULAR = 0.8;
	EMISSION = (ceu * cor_espelho * reflexo + vec3(1.0, 0.95, 0.85) * sol * 8.0) * (1.0 - aresta) * mix(0.4, 1.0, ao);
}
"""

## Asas de vitral: células coloridas (Voronoi na UV da asa) separadas por
## "chumbo" escuro; a luz atravessa (BACKLIGHT) e as células brilham.
const VITRAL := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform vec3 cor_chumbo : source_color = vec3(0.04, 0.03, 0.06);
uniform float saturacao = 0.85;
uniform float brilho = 0.7;
uniform float matiz = 0.0;
uniform float faixa_matiz = 0.45;
#RUIDO
varying vec2 v_uv;
varying float v_cel;
vec2 h22(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}
void vertex() {
	v_uv = UV;
	v_cel = UV2.x;
	VERTEX += NORMAL * sin(TIME * 4.0 + UV.x * 9.0) * 0.01 * UV.y;
}
void fragment() {
	vec2 g = vec2(v_uv.x * v_cel, v_uv.y * v_cel * 0.6);
	vec2 i = floor(g);
	float f1 = 9.0;
	float f2 = 9.0;
	vec2 id = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 o = c + 0.2 + 0.6 * h22(c);
			float d = length(g - o);
			if (d < f1) { f2 = f1; f1 = d; id = c; } else if (d < f2) { f2 = d; }
		}
	}
	float aa = fwidth(f2 - f1) + 0.01;
	float chumbo = 1.0 - smoothstep(0.04, 0.04 + aa * 1.5, f2 - f1);
	float bordo = 1.0 - smoothstep(0.0, 0.05, v_uv.y) ;
	float fim = smoothstep(0.93, 1.0, v_uv.y);
	chumbo = max(chumbo, max(bordo, fim));
	float h = h22(id + 3.1).x;
	float ndv = abs(dot(NORMAL, VIEW));
	float hue = matiz + h * faixa_matiz + (1.0 - ndv) * 0.25 + v_uv.x * 0.15;
	vec3 col = 0.5 + 0.5 * cos(6.283 * (hue + vec3(0.0, 0.33, 0.67)));
	col = mix(vec3(dot(col, vec3(0.33))), col, saturacao);
	float miolo = smoothstep(0.0, 0.5, f1);
	vec3 c = mix(col * (0.75 + 0.25 * (1.0 - miolo)), cor_chumbo, chumbo);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = c * 0.45;
	ROUGHNESS = 0.08 + chumbo * 0.5;
	SPECULAR = 0.85;
	CLEARCOAT = 1.0 - chumbo;
	BACKLIGHT = col * (1.0 - chumbo) * 0.9;
	EMISSION = col * (1.0 - chumbo) * brilho * (0.55 + 0.45 * (1.0 - miolo));
}
"""

## Sino translúcido da opalina: película iridescente, mais opaca no contorno.
const BOLHA := """
shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;
uniform vec3 cor_a : source_color = vec3(0.65, 0.85, 1.0);
uniform float opacidade = 0.22;
#RUIDO
varying vec3 p_rep;
void vertex() {
	p_rep = vec3(UV.x, UV.y, UV2.x);
}
void fragment() {
	vec3 p = p_rep;
	float ndv = abs(dot(NORMAL, VIEW));
	float fres = pow(1.0 - ndv, 2.0);
	float n = fbm3(p * 1.5 + vec3(0.0, TIME * 0.05, 0.0), 3);
	vec3 film = 0.5 + 0.5 * cos(6.283 * (vec3(0.0, 0.33, 0.67) + fres * 1.6 + p.y * 0.5 + n * 0.8 + TIME * 0.03));
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = mix(cor_a, film, 0.55);
	ALPHA = clamp(opacidade + fres * 0.6 + n * 0.08, 0.0, 0.9) * mix(0.6, 1.0, COLOR.r);
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
	EMISSION = film * fres * 0.5 + cor_a * 0.06;
}
"""


static func _shader(nome: String) -> Shader:
	if _shaders.has(nome):
		return _shaders[nome]
	var codigo: String = {"pele": PELE, "duro": DURO, "olho": OLHO, "membrana": MEMBRANA, "rocha": ROCHA,
		"cristal": CRISTAL, "espelho": ESPELHO, "vitral": VITRAL, "bolha": BOLHA}.get(nome, PELE)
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


## Cores de cada espécie: {superfície: parâmetros do shader}.
const PALETA := {
	"andejo": {
		"pele": {"cor_dorso": Color(0.55, 0.25, 0.12), "cor_flanco": Color(0.8, 0.5, 0.24), "cor_ventre": Color(0.93, 0.84, 0.64),
			"cor_padrao": Color(0.16, 0.07, 0.05), "cor_palpebra": Color(0.36, 0.14, 0.08), "cor_luz": Color(0.2, 1.0, 0.86),
			"padrao": 4, "freq_padrao": 1.7, "forca_padrao": 0.55, "y_listras": 5.9, "escama": 9.0, "relevo": 0.8, "luz": 3.2,
			"poeira": 0.65, "y_poeira": 2.2, "cor_poeira": Color(0.82, 0.58, 0.34)},
		"duro": {"cor_placa": Color(0.3, 0.18, 0.12), "cor_placa2": Color(0.78, 0.6, 0.4), "cor_garra": Color(0.3, 0.24, 0.18),
			"cor_garra2": Color(0.08, 0.06, 0.05)},
		"olho": {"cor_iris": Color(1.0, 0.64, 0.16), "cor_iris2": Color(0.45, 0.16, 0.03), "pupila": 0.32, "horizontal": 1.0, "iris": 0.8},
		"membrana": {"cor_base": Color(0.88, 0.16, 0.26), "cor_borda": Color(1.0, 0.56, 0.22), "cor_raio": Color(0.32, 0.03, 0.08),
			"translucidez": 1.3, "recorte": 0.05, "tremor": 0.6, "brilho": 0.1},
	},
	"broquel": {
		"pele": {"cor_dorso": Color(0.4, 0.27, 0.17), "cor_flanco": Color(0.6, 0.42, 0.27), "cor_ventre": Color(0.84, 0.72, 0.52),
			"cor_padrao": Color(0.22, 0.12, 0.07), "cor_palpebra": Color(0.25, 0.14, 0.08), "padrao": 3, "freq_padrao": 3.2,
			"escama": 18.0, "relevo": 1.1, "poeira": 0.8, "y_poeira": 0.55},
		"duro": {"cor_placa": Color(0.2, 0.15, 0.11), "cor_placa2": Color(0.55, 0.42, 0.3), "cor_garra": Color(0.3, 0.25, 0.2),
			"cor_garra2": Color(0.07, 0.05, 0.04)},
		"olho": {"cor_iris": Color(0.72, 0.44, 0.13), "cor_iris2": Color(0.24, 0.1, 0.02), "pupila": 0.3, "horizontal": 1.0,
				"iris": 0.95, "cor_esclera": Color(0.42, 0.33, 0.22)},
		"espelho": {"cor_espelho": Color(0.98, 0.9, 0.74), "cor_borda": Color(0.32, 0.24, 0.16)},
	},
	"sulcador": {
		"pele": {"cor_dorso": Color(0.66, 0.43, 0.24), "cor_flanco": Color(0.8, 0.58, 0.34), "cor_ventre": Color(0.94, 0.86, 0.7),
			"cor_padrao": Color(0.3, 0.14, 0.07), "cor_padrao2": Color(0.95, 0.75, 0.45), "cor_palpebra": Color(0.4, 0.22, 0.1),
			"cor_luz": Color(1.0, 0.55, 0.12), "padrao": 1, "freq_padrao": 1.3, "escama": 16.0, "luz": 3.5,
			"poeira": 0.9, "y_poeira": 0.5, "cor_boca": Color(0.14, 0.07, 0.04)},
		"duro": {"cor_placa": Color(0.55, 0.37, 0.2), "cor_placa2": Color(0.95, 0.74, 0.46), "cor_garra": Color(0.95, 0.9, 0.78),
			"cor_garra2": Color(0.2, 0.12, 0.06), "verniz": 0.4},
		"olho": {"cor_iris": Color(0.82, 0.7, 0.2), "cor_iris2": Color(0.32, 0.16, 0.02), "pupila": 0.38, "fenda": 1.0, "iris": 0.97,
				"brilho_iris": 0.5, "cor_esclera": Color(0.3, 0.2, 0.1)},
		"membrana": {"cor_base": Color(0.95, 0.42, 0.1), "cor_borda": Color(1.0, 0.86, 0.42), "cor_raio": Color(0.25, 0.08, 0.03), "recorte": 0.22},
	},
	"girandola": {
		"pele": {"cor_dorso": Color(0.42, 0.2, 0.3), "cor_flanco": Color(0.72, 0.44, 0.4), "cor_ventre": Color(0.95, 0.85, 0.75),
			"cor_padrao": Color(0.2, 0.06, 0.12), "cor_palpebra": Color(0.3, 0.1, 0.18), "cor_luz": Color(0.35, 1.0, 0.9),
			"padrao": 3, "freq_padrao": 6.0, "escama": 26.0, "relevo": 0.6, "luz": 3.0},
		"duro": {"cor_placa": Color(0.35, 0.18, 0.12), "cor_placa2": Color(0.95, 0.7, 0.4), "cor_garra": Color(0.2, 0.15, 0.15),
			"cor_garra2": Color(0.05, 0.03, 0.03)},
		"olho": {"cor_iris": Color(0.3, 0.9, 1.0), "cor_iris2": Color(0.02, 0.25, 0.4), "pupila": 0.4, "iris": 0.85, "brilho_iris": 0.7},
		"membrana": {"cor_base": Color(0.98, 0.78, 0.42), "cor_borda": Color(1.0, 0.36, 0.42), "cor_raio": Color(0.3, 0.08, 0.1),
			"cor_ocelo": Color(0.15, 0.95, 0.9), "ocelos": 1.0, "recorte": 0.08, "translucidez": 1.4},
	},
	"duneiro": {
		# couro de arenito: faixas horizontais como os estratos do cânion, poeira
		# assentada no lombo e nas pernas (de longe vira parte da paisagem)
		"pele": {"cor_dorso": Color(0.6, 0.38, 0.23), "cor_flanco": Color(0.66, 0.45, 0.29), "cor_ventre": Color(0.62, 0.5, 0.38),
			"cor_padrao": Color(0.42, 0.24, 0.14), "cor_palpebra": Color(0.38, 0.24, 0.15), "cor_luz": Color(1.0, 0.62, 0.2),
			"padrao": 2, "eixo_padrao": Vector3(0.0, 1.0, 0.0), "freq_padrao": 0.16, "forca_padrao": 0.45, "escama": 2.6,
			"relevo": 1.0, "rugos": 0.88, "poeira": 1.0, "y_poeira": 16.0, "cor_poeira": Color(0.84, 0.6, 0.38),
			"cor_boca": Color(0.12, 0.06, 0.04), "luz": 1.6},
		"duro": {"cor_placa": Color(0.45, 0.34, 0.25), "cor_placa2": Color(0.75, 0.62, 0.46), "cor_garra": Color(0.5, 0.38, 0.26),
			"cor_garra2": Color(0.16, 0.1, 0.06)},
		"olho": {"cor_iris": Color(0.95, 0.52, 0.12), "cor_iris2": Color(0.3, 0.08, 0.02), "pupila": 0.22, "horizontal": 1.0,
				"iris": 0.98, "brilho_iris": 0.9, "cor_esclera": Color(0.2, 0.1, 0.05)},
		"rocha": {"cor_a": Color(0.76, 0.47, 0.28), "cor_b": Color(0.44, 0.24, 0.13), "cor_c": Color(0.9, 0.66, 0.4),
			"cor_d": Color(0.74, 0.5, 0.3), "estratos": 1.2, "estilo": 0},
	},
	"drusa": {
		"pele": {"cor_dorso": Color(0.36, 0.28, 0.55), "cor_flanco": Color(0.55, 0.45, 0.72), "cor_ventre": Color(0.86, 0.82, 0.92),
			"cor_padrao": Color(0.22, 0.15, 0.4), "cor_padrao2": Color(0.85, 0.72, 1.0), "cor_palpebra": Color(0.25, 0.18, 0.4),
			"cor_luz": Color(0.65, 0.45, 1.0), "padrao": 1, "freq_padrao": 1.1, "escama": 12.0, "irid": 0.35,
			"cor_boca": Color(0.1, 0.06, 0.14)},
		"duro": {"cor_placa": Color(0.3, 0.25, 0.4), "cor_placa2": Color(0.75, 0.7, 0.88), "cor_garra": Color(0.3, 0.26, 0.36),
			"cor_garra2": Color(0.06, 0.05, 0.08)},
		"olho": {"cor_iris": Color(0.2, 0.9, 0.8), "cor_iris2": Color(0.02, 0.25, 0.3), "pupila": 0.3, "horizontal": 1.0, "brilho_iris": 0.7,
				"iris": 0.96, "cor_esclera": Color(0.12, 0.1, 0.2)},
		"rocha": {"cor_a": Color(0.42, 0.38, 0.46), "cor_b": Color(0.2, 0.18, 0.24), "cor_c": Color(0.5, 0.45, 0.58),
			"cor_d": Color(0.26, 0.23, 0.32), "cor_cintila": Color(0.85, 0.7, 1.0), "estilo": 1},
		"cristal": {"cor_a": Color(0.55, 0.22, 0.95), "cor_b": Color(0.8, 0.95, 1.0), "brilho": 0.75},
	},
	"talhador": {
		"pele": {"cor_dorso": Color(0.05, 0.05, 0.14), "cor_flanco": Color(0.11, 0.11, 0.28), "cor_ventre": Color(0.34, 0.34, 0.5),
			"cor_padrao": Color(0.01, 0.01, 0.04), "cor_palpebra": Color(0.06, 0.06, 0.14), "cor_luz": Color(0.2, 0.95, 1.0),
			"cor_boca": Color(0.3, 0.02, 0.12), "padrao": 2, "freq_padrao": 1.8, "escama": 20.0, "irid": 0.6, "luz": 3.5, "brilho": 0.25},
		"duro": {"cor_placa": Color(0.1, 0.1, 0.18), "cor_placa2": Color(0.4, 0.4, 0.6), "cor_garra": Color(0.85, 0.85, 0.95),
			"cor_garra2": Color(0.1, 0.1, 0.15), "verniz": 0.6},
		"olho": {"cor_iris": Color(1.0, 0.18, 0.32), "cor_iris2": Color(0.3, 0.0, 0.08), "pupila": 0.45, "fenda": 1.0, "iris": 0.9, "brilho_iris": 1.2},
		"cristal": {"cor_a": Color(0.95, 0.38, 0.78), "cor_b": Color(0.85, 0.95, 1.0), "cor_brilho_obs": Color(0.3, 0.8, 1.0), "brilho": 0.8},
	},
	"prismela": {
		"pele": {"cor_dorso": Color(0.86, 0.82, 0.94), "cor_flanco": Color(0.78, 0.74, 0.9), "cor_ventre": Color(0.95, 0.92, 0.98),
			"cor_padrao": Color(0.4, 0.28, 0.62), "cor_palpebra": Color(0.5, 0.4, 0.7), "cor_luz": Color(0.85, 0.55, 1.0),
			"padrao": 3, "freq_padrao": 9.0, "escama": 40.0, "relevo": 0.4, "irid": 0.5},
		"duro": {"cor_placa": Color(0.08, 0.06, 0.12), "cor_placa2": Color(0.35, 0.3, 0.45), "cor_garra": Color(0.2, 0.18, 0.25),
			"cor_garra2": Color(0.05, 0.04, 0.06)},
		"olho": {"cor_iris": Color(0.35, 0.65, 1.0), "cor_iris2": Color(0.05, 0.1, 0.35), "composto": 1.0, "brilho_iris": 0.8},
		"vitral": {"matiz": 0.55, "faixa_matiz": 0.55, "brilho": 0.8},
	},
	"opalina": {
		"pele": {"cor_dorso": Color(0.72, 0.56, 0.88), "cor_flanco": Color(0.86, 0.72, 0.96), "cor_ventre": Color(0.95, 0.9, 1.0),
			"cor_padrao": Color(0.5, 0.3, 0.7), "cor_palpebra": Color(0.55, 0.4, 0.75), "cor_luz": Color(0.5, 0.9, 1.0),
			"padrao": 3, "freq_padrao": 4.0, "escama": 22.0, "relevo": 0.4, "irid": 0.8, "luz": 3.5},
		"duro": {"cor_placa": Color(0.6, 0.5, 0.8), "cor_placa2": Color(0.9, 0.85, 1.0)},
		"olho": {"cor_iris": Color(0.95, 0.7, 1.0), "cor_iris2": Color(0.4, 0.1, 0.5), "pupila": 0.3, "brilho_iris": 1.0},
		"membrana": {"cor_base": Color(0.78, 0.6, 1.0), "cor_borda": Color(0.5, 0.95, 1.0), "cor_raio": Color(0.35, 0.2, 0.55),
			"translucidez": 1.5, "recorte": 0.12, "brilho": 0.35, "tremor": 1.5},
		"bolha": {"cor_a": Color(0.65, 0.85, 1.0), "opacidade": 0.2},
		"cristal": {"cor_a": Color(0.98, 0.45, 0.85), "cor_b": Color(0.75, 0.95, 1.0), "brilho": 1.0},
	},
	"carrilhao": {
		"pele": {"cor_dorso": Color(0.28, 0.3, 0.44), "cor_flanco": Color(0.4, 0.42, 0.57), "cor_ventre": Color(0.7, 0.7, 0.8),
			"cor_padrao": Color(0.18, 0.2, 0.32), "cor_palpebra": Color(0.25, 0.27, 0.38), "cor_luz": Color(0.4, 0.9, 1.0),
			"padrao": 0, "freq_padrao": 0.18, "forca_padrao": 0.5, "escama": 2.0, "relevo": 1.3, "rugos": 0.8, "irid": 0.25, "luz": 3.0},
		"duro": {"cor_placa": Color(0.35, 0.36, 0.48), "cor_placa2": Color(0.75, 0.78, 0.9)},
		"olho": {"cor_iris": Color(0.9, 0.95, 0.55), "cor_iris2": Color(0.3, 0.4, 0.05), "pupila": 0.3, "brilho_iris": 0.8},
		"rocha": {"cor_a": Color(0.4, 0.4, 0.5), "cor_b": Color(0.2, 0.2, 0.28), "cor_c": Color(0.45, 0.45, 0.58),
			"cor_d": Color(0.24, 0.24, 0.32), "cor_cintila": Color(0.7, 0.95, 1.0), "estilo": 1},
		"cristal": {"cor_a": Color(0.4, 0.72, 1.0), "cor_b": Color(0.82, 0.95, 1.0), "brilho": 0.8},
	},
}


static func material(esp: String, campo: String) -> Material:
	var chave := esp + "|" + campo
	if _mats.has(chave):
		return _mats[chave]
	var pal: Dictionary = PALETA.get(esp, PALETA["andejo"])
	var params: Dictionary = pal.get(campo, {})
	var sh := campo if campo in ["pele", "duro", "olho", "membrana", "rocha", "cristal", "espelho", "vitral", "bolha"] else "pele"
	var m := _sm(sh, params)
	_mats[chave] = m
	return m


## Ajusta um parâmetro de todos os materiais de uma superfície (ex.: a
## direção do sol nos espelhos, lida da fase).
static func ajustar(campo: String, param: String, valor: Variant) -> void:
	for e in PALETA:
		var m := material(str(e), campo) as ShaderMaterial
		if m != null:
			m.set_shader_parameter(param, valor)


# =============================================================================
#  MONTAGEM
# =============================================================================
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
	mi.extra_cull_margin = (mi.mesh.get_aabb().size.length()) * 0.2
	var rig := Rig.new()
	rig.iniciar(esp, raiz, sk, mi, d)
	raiz.set_meta("rig", rig)
	return raiz


static func criar(tipo: String) -> Node3D:
	if not tipo.begins_with("fauna_") or not tem_glb():
		return null
	var t := tipo.substr(6)
	if t.begins_with("aquecer"):
		var lista: Array = CRISTALIS if t.ends_with("cristalis") else ARENARIA
		var a := Node3D.new()
		var x := 0.0
		for e in lista:
			var b := montar(str(e), false)
			if b != null:
				b.scale = Vector3.ONE * (0.004 if e in ["duneiro", "carrilhao"] else 0.04)
				b.position.x = x
				x += 0.6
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
## --vel=M/S  --pose=susto|empinar|morte|boca|alerta|pastar|voo|agachar|canto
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
			"agachar":
				rig.agachar_quer = 1.0
			"canto":
				rig.canto = 0.6 + 0.4 * sin(_t * 2.0)
				rig.boca_quer = 0.7
		rig.atualizar(delta)


# =============================================================================
#  RIG: animação procedural de cada bicho
# =============================================================================
## tipo: andador, nadador, girandola, voador, flutuante.
## pernas: [coxa, canela, pé, dedos ("" = sem), fase andando, fase correndo].
## passo / passo_correr: comprimento da passada (m, no espaço do modelo).
## chao: o colosso procura o chão de cada pata no terreno (Rig.terreno).
const CFG := {
	"andejo": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "dedos_td", 0.5, 0.0], ["coxa_fd", "canela_fd", "pe_fd", "", 0.75, 0.5],
			["coxa_te", "canela_te", "pe_te", "dedos_te", 0.0, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "", 0.25, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4"], "olhos": ["d", "e"], "orelhas": ["orelha_d", "orelha_e"],
		"v_andar": 1.8, "v_correr": 7.5, "passo": 3.3, "passo_correr": 6.6, "erguer": 0.65, "apoio": [0.66, 0.4],
		"balanco": 0.09, "boca_max": 0.35, "pastar": [-0.55, -0.45, 0.25], "empinar": 0.28, "orelha_ang": [-0.15, 0.35],
	},
	"broquel": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "", 0.5, 0.0], ["coxa_fd", "canela_fd", "pe_fd", "", 0.75, 0.5],
			["coxa_te", "canela_te", "pe_te", "", 0.0, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "", 0.25, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2"], "olhos": ["d", "e"],
		"v_andar": 0.9, "v_correr": 3.4, "passo": 0.75, "passo_correr": 1.4, "erguer": 0.16, "apoio": [0.66, 0.45],
		"balanco": 0.03, "boca_max": 0.4, "pastar": [-0.35, -0.3], "empinar": 0.15,
	},
	"sulcador": {
		"tipo": "nadador",
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4"], "olhos": ["d", "e"],
		"remos": [["braco_d", "antebraco_d", "mao_d", 1.0, 0.0], ["braco_e", "antebraco_e", "mao_e", -1.0, 0.5],
			["coxa_d", "canela_d", "pe_d", 1.0, 0.5], ["coxa_e", "canela_e", "pe_e", -1.0, 0.0]],
		"v_andar": 2.5, "v_correr": 9.0, "passo": 2.4, "passo_correr": 3.6, "boca_max": 0.55, "pastar": [], "empinar": 0.3,
	},
	"girandola": {
		"tipo": "girandola",
		"corpo": ["quadril", "tronco", ""], "barriga": "barriga", "cabeca": "cabeca",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4"], "olhos": ["a", "b", "c"],
		"asas_g": ["asa0_", "asa1_", "asa2_"], "pastar": [], "v_andar": 4.0, "v_correr": 9.0,
	},
	"duneiro": {
		"tipo": "andador", "chao": true,
		"pernas": [["coxa_td", "canela_td", "pe_td", "", 0.5, 0.5], ["coxa_fd", "canela_fd", "pe_fd", "", 0.75, 0.0],
			["coxa_te", "canela_te", "pe_te", "", 0.0, 0.0], ["coxa_fe", "canela_fe", "pe_fe", "", 0.25, 0.5]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1"], "olhos": ["d", "e"],
		"v_andar": 1.4, "v_correr": 2.6, "passo": 7.5, "passo_correr": 9.0, "erguer": 1.9, "apoio": [0.74, 0.62],
		"balanco": 0.32, "boca_max": 0.32, "pastar": [-0.12, -0.1, -0.08], "empinar": 0.0,
	},
	"drusa": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "", 0.5, 0.5], ["coxa_md", "canela_md", "pe_md", "", 0.83, 0.0],
			["coxa_fd", "canela_fd", "pe_fd", "", 0.17, 0.5], ["coxa_te", "canela_te", "pe_te", "", 0.0, 0.0],
			["coxa_me", "canela_me", "pe_me", "", 0.33, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "", 0.67, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0"], "cabeca": "cabeca", "mandibula": "mandibula", "crista": "crista", "crista_ang": [0.45, -0.18],
		"cauda": ["cauda0", "cauda1", "cauda2"], "olhos": ["d", "e"],
		"v_andar": 1.1, "v_correr": 4.2, "passo": 1.5, "passo_correr": 2.5, "erguer": 0.3, "apoio": [0.7, 0.52],
		"balanco": 0.05, "boca_max": 0.35, "pastar": [-0.4, -0.35], "empinar": 0.22,
	},
	"talhador": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "dedos_td", 0.5, 0.0], ["coxa_fd", "canela_fd", "pe_fd", "", 0.75, 0.5],
			["coxa_te", "canela_te", "pe_te", "dedos_te", 0.0, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "", 0.25, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4"], "olhos": ["d", "e", "d2", "e2"],
		"bracos": [["braco_d", "antebraco_d", "mao_d"], ["braco_e", "antebraco_e", "mao_e"]],
		"v_andar": 1.6, "v_correr": 9.5, "passo": 1.5, "passo_correr": 3.7, "erguer": 0.3, "apoio": [0.62, 0.36],
		"balanco": 0.05, "boca_max": 0.6, "pastar": [-0.3, -0.25, -0.2], "empinar": 0.38,
	},
	"prismela": {
		"tipo": "voador",
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga", "cabeca": "cabeca",
		"cauda": ["cauda0", "cauda1"], "olhos": ["d", "e"],
		"antenas": [["antena_d0", "antena_d1", "antena_d2"], ["antena_e0", "antena_e1", "antena_e2"]],
		"asas": [["asaf_d", 1.0, 0.0, 1.0], ["asaf_e", -1.0, 0.0, 1.0], ["asat_d", 1.0, 0.12, 0.85], ["asat_e", -1.0, 0.12, 0.85]],
		"pes": [["coxa_d", "canela_d", "pe_d"], ["coxa_e", "canela_e", "pe_e"]],
		"freq": [4.5, 7.5], "pastar": [], "v_andar": 3.0, "v_correr": 8.0,
	},
	"opalina": {
		"tipo": "flutuante",
		"corpo": ["quadril", "tronco", ""], "barriga": "barriga", "cabeca": "cabeca",
		"olhos": ["d", "e"], "pedunculos": ["ped_d", "ped_e"], "n_aba": 12, "n_tent": 6, "pastar": [], "v_andar": 1.0, "v_correr": 3.0,
	},
	"carrilhao": {
		"tipo": "andador", "chao": true,
		"pernas": [["coxa_td", "canela_td", "pe_td", "", 0.5, 0.5], ["coxa_fd", "canela_fd", "pe_fd", "", 0.75, 0.0],
			["coxa_te", "canela_te", "pe_te", "", 0.0, 0.0], ["coxa_fe", "canela_fe", "pe_fe", "", 0.25, 0.5]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1", "pescoco2", "pescoco3"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2"], "olhos": ["d", "e"],
		"v_andar": 1.2, "v_correr": 2.4, "passo": 7.0, "passo_correr": 8.5, "erguer": 1.7, "apoio": [0.74, 0.6],
		"balanco": 0.25, "boca_max": 0.4, "pastar": [-0.3, -0.25, -0.2, -0.15, -0.1], "empinar": 0.0,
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
	var olhos: Array = []      # [olho, pálpebra (-1 = sem)]
	var antenas: Array = []
	var orelhas: PackedInt32Array = PackedInt32Array()
	var bracos: Array = []
	var asas: Array = []       # voador: [[o0, o1, o2], lado, fase, amplitude]
	var asas_g: Array = []     # girandola: [[o0, o1, o2], eixo local por osso]
	var remos: Array = []      # nadador: [[o0, o1, o2], lado, fase]
	var abas: Array = []       # flutuante: [osso, eixo local]
	var tentaculos: Array = [] # flutuante: [PackedInt32Array]
	var pedunculos: PackedInt32Array = PackedInt32Array()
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
	var altura := 1.0
	# --- estado escrito pelo comportamento
	var vel := 0.0
	var correr := 0.0
	var olhar_alvo := Vector3.ZERO
	var olhar_quer := 0.0
	var pastar_quer := 0.0
	var boca_quer := 0.0
	var empinar_quer := 0.0
	var agachar_quer := 0.0
	var alerta := 0.0
	var morte := 0.0
	var voando := false
	var bater := 1.0
	var inclinar := 0.0
	var canto := 0.0           # colosso cantor: o lombo acende
	var submerso := 0.0        # nadador: 1 dentro da areia (remos recolhidos)
	var terreno: Terreno = null   # colosso: cada pata acha o chão
	# --- estado interno
	var t := 0.0
	var fase := 0.0
	var olhar := 0.0
	var pastar := 0.0
	var boca := 0.0
	var empinar := 0.0
	var agachar := 0.0
	var susto := 0.0
	var _alerta := 0.0
	var _bater := 1.0
	var _canto := 0.0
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
				olhos.append([int(o["olho_" + str(lado)]), _i("palp_" + str(lado))])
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
		for pref in cfg.get("asas_g", []):
			var ossos := [_i(str(pref) + "0"), _i(str(pref) + "1"), _i(str(pref) + "2")]
			var dirv := grest[ossos[2]].origin - grest[ossos[0]].origin
			dirv.y = 0.0
			# eixo que levanta a ponta da asa (no referencial de cada osso)
			var eixo_m := dirv.normalized().cross(Vector3.UP)
			var eixos := []
			for ob in ossos:
				eixos.append((grest[ob].basis.inverse() * eixo_m).normalized())
			asas_g.append([ossos, eixos])
		for rm in cfg.get("remos", []):
			remos.append([[_i(rm[0]), _i(rm[1]), _i(rm[2])], float(rm[3]), float(rm[4])])
		for i in int(cfg.get("n_aba", 0)):
			var ob := _i("aba%d" % i)
			if ob < 0:
				continue
			var radial := grest[ob].origin
			radial.y = 0.0
			var eixo_m := radial.normalized().cross(Vector3.UP)
			abas.append([ob, (grest[ob].basis.inverse() * eixo_m).normalized()])
		for i in int(cfg.get("n_tent", 0)):
			var c := PackedInt32Array()
			for k in 4:
				var ob := _i("tent%d_%d" % [i, k])
				if ob >= 0:
					c.append(ob)
			tentaculos.append(c)
		for nm in cfg.get("pedunculos", []):
			pedunculos.append(_i(nm))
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

	func ponto_repouso(nome: String) -> Vector3:
		var i := _i(nome)
		return grest[i].origin if i >= 0 else Vector3.ZERO

	func atualizar(dt: float) -> void:
		t += dt
		olhar = lerpf(olhar, olhar_quer, 1.0 - exp(-3.0 * dt))
		pastar = lerpf(pastar, pastar_quer, 1.0 - exp(-1.6 * dt))
		boca = lerpf(boca, boca_quer, 1.0 - exp(-8.0 * dt))
		empinar = lerpf(empinar, empinar_quer, 1.0 - exp(-3.0 * dt))
		agachar = lerpf(agachar, agachar_quer, 1.0 - exp(-4.0 * dt))
		_alerta = lerpf(_alerta, maxf(alerta, susto), 1.0 - exp(-5.0 * dt))
		_bater = lerpf(_bater, bater, 1.0 - exp(-2.5 * dt))
		var c_ant := _canto
		_canto = lerpf(_canto, canto, 1.0 - exp(-3.0 * dt))
		if absf(_canto - c_ant) > 0.002 or _canto > 0.01:
			malha.set_instance_shader_parameter(&"canto", _canto)
		susto = maxf(0.0, susto - dt * 1.6)
		_piscar_em -= dt
		if _piscar_em <= 0.0:
			_piscar_em = randf_range(1.8, 5.5)
			_piscar = 1.0
		_piscar = maxf(0.0, _piscar - dt * 6.0)
		match tipo:
			"voador":
				_posar_voador(dt)
			"nadador":
				_posar_nadador(dt)
			"girandola":
				_posar_girandola(dt)
			"flutuante":
				_posar_flutuante(dt)
			_:
				_posar_andador(dt)
		_aplicar()

	func _aplicar() -> void:
		for i in n:
			sk.set_bone_pose_rotation(i, q[i])
			sk.set_bone_pose_position(i, p[i])

	func _respirar(freq: float = -1.0, amp: float = 0.03) -> void:
		if i_barriga >= 0:
			var f := freq if freq > 0.0 else (1.3 if altura > 2.0 else 2.6)
			var r := sin(t * f + _semente) * (1.0 - morte)
			sk.set_bone_pose_scale(i_barriga, Vector3(1.0 + amp * r, 1.0 + amp * r, 1.0 + amp * 0.4 * r))

	# ------------------------------------------------------------------
	#  andador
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
		var nb := float(pernas.size()) * 0.5
		var bal := float(cfg.get("balanco", 0.06)) * (1.0 + correr * 1.5) * mov
		var y_corpo := -bal * (0.5 + 0.5 * cos(nb * w)) - morte * altura * 0.5 - agachar * altura * 0.42
		var tranco := susto * susto
		p[i_quadril] = rest[i_quadril].origin + Vector3(0.0, y_corpo + tranco * altura * 0.06, tranco * altura * 0.08)
		var rolar := sin(w) * 0.03 * mov + morte * 0.45
		var arfar := empinar * float(cfg.get("empinar", 0.3)) + correr * mov * 0.04 * sin(nb * w + 0.6)
		q[i_quadril] = rq[i_quadril] * Quaternion(Vector3.FORWARD, rolar) * Quaternion(Vector3.RIGHT, arfar)
		if i_tronco >= 0:
			q[i_tronco] = rq[i_tronco] * Quaternion(Vector3.UP, sin(w) * 0.04 * mov) * Quaternion(Vector3.RIGHT, -tranco * 0.08 + empinar * 0.05)
		if i_ombro >= 0:
			q[i_ombro] = rq[i_ombro] * Quaternion(Vector3.FORWARD, -rolar * 0.6) * Quaternion(Vector3.RIGHT, empinar * 0.08 - agachar * 0.12)
		_respirar()
		var erguer := float(cfg.get("erguer", 0.4)) * (1.0 + correr * 0.5)
		var usa_chao: bool = cfg.get("chao", false) and terreno != null and is_instance_valid(no) and no.is_inside_tree()
		var inv := Transform3D.IDENTITY
		var tg := Transform3D.IDENTITY
		if usa_chao:
			tg = no.global_transform
			inv = tg.affine_inverse()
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
			if usa_chao:
				# o chão de verdade sob esta pata (encosta, duna, fundo do lago)
				var wp := tg * Vector3(alvo.x, 0.0, alvo.z)
				var hw := terreno.altura(wp.x, wp.z)
				var loc := inv * Vector3(wp.x, hw, wp.z)
				alvo.y += clampf(loc.y, -altura * 0.25, altura * 0.25)
			if empinar > 0.01 and pe["frente"]:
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
		var qa := Quaternion(Vector3.RIGHT, -ergue * 0.45 - morte * 0.5)
		q[a] = qk.inverse() * qa
		var dd: int = pe["d"]
		if dd >= 0:
			q[dd] = qa.inverse() * Quaternion(Vector3.RIGHT, -ergue * 0.6)

	func _posar_bracos(w: float, mov: float) -> void:
		var i := 0
		for br: Array in bracos:
			var lado := 1.0 if i == 0 else -1.0
			var bal := sin(w + PI * float(i)) * 0.12 * mov
			var ataque := maxf(empinar, susto * 0.6)
			# braço de bote: dobrado sob o peito; no ataque abre a foice para a frente
			q[br[0]] = rq[br[0]] * Quaternion(Vector3.RIGHT, bal + ataque * 1.1 - morte * 0.4) * Quaternion(Vector3.FORWARD, lado * ataque * 0.25)
			q[br[1]] = rq[br[1]] * Quaternion(Vector3.RIGHT, -ataque * 0.9 + sin(t * 2.0 + float(i)) * 0.04)
			q[br[2]] = rq[br[2]] * Quaternion(Vector3.RIGHT, ataque * 0.6 + morte * 0.5)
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
			var p_i := pp + _pitch_cab * 0.3 / float(nn) + susto * 0.12 * f + empinar * 0.08 - morte * 0.3 + agachar * 0.25 / float(nn)
			q[b] = rq[b] * Quaternion(Vector3.UP, y_i) * Quaternion(Vector3.RIGHT, p_i)
		var pc := float(past[nn]) * pastar if past.size() > nn else 0.0
		var y_cab := _yaw_cab * (0.25 if nn > 0 else 1.0)
		if tipo == "girandola" or tipo == "flutuante":
			y_cab = 0.0
		q[i_cabeca] = rq[i_cabeca] * Quaternion(Vector3.UP, y_cab) * Quaternion(Vector3.RIGHT, pc + _pitch_cab * 0.6 * (0.0 if tipo == "girandola" else 1.0) + susto * 0.2 + empinar * 0.3 - morte * 0.35 + agachar * 0.3)
		if i_mand >= 0:
			var mast := absf(sin(t * 5.0 + _semente)) * pastar * 0.35
			var bm := maxf(boca, maxf(susto * 0.5, mast))
			q[i_mand] = rq[i_mand] * Quaternion(Vector3.RIGHT, -bm * float(cfg.get("boca_max", 0.4)))
		if i_crista >= 0:
			var ca: Array = cfg.get("crista_ang", [0.55, -0.12])
			q[i_crista] = rq[i_crista] * Quaternion(Vector3.RIGHT, lerpf(float(ca[0]), float(ca[1]), maxf(_alerta, empinar)) + sin(t * 3.0) * 0.03)
		var oa: Array = cfg.get("orelha_ang", [-0.35, 0.25])
		for i in orelhas.size():
			var b := orelhas[i]
			var lado := 1.0 if i == 0 else -1.0
			# orelhas-vela: abanam devagar (soltam o calor), em pé no alerta
			var abano := sin(t * 1.3 + _semente + float(i) * 0.7) * 0.14 + sin(t * 3.1 + float(i)) * 0.03
			q[b] = rq[b] * Quaternion(Vector3.FORWARD, lado * (lerpf(float(oa[0]), float(oa[1]), _alerta) + abano)) * Quaternion(Vector3.UP, lado * (_alerta * 0.3 - agachar * 0.4))
		_posar_antenas(dt)

	func _posar_antenas(dt: float) -> void:
		var j := 0
		for cad: PackedInt32Array in antenas:
			var lado := 1.0 if j == 0 else -1.0
			for i in cad.size():
				var b := cad[i]
				if b < 0:
					continue
				var f := float(i + 1) / float(cad.size())
				var mola := sin(t * 2.3 + _semente + f * 1.4 + float(j)) * 0.08 + clampf(-_vy_corpo * 0.25, -0.5, 0.5) * f
				q[b] = rq[b] * Quaternion(Vector3.UP, _yaw_cab * 0.25 * f + lado * _alerta * 0.1) * Quaternion(Vector3.RIGHT, mola + _pitch_cab * 0.15 - morte * 0.5 * f) * Quaternion(Vector3.FORWARD, lado * (0.05 - _alerta * 0.15))
			j += 1

	func _posar_cauda(mov: float, w: float) -> void:
		var nc := cauda.size()
		for i in nc:
			var b := cauda[i]
			if b < 0:
				continue
			var u := float(i + 1) / float(nc)
			var amp := (0.05 + 0.08 * mov + correr * 0.06 + susto * 0.1) * (0.4 + u)
			var yaw := sin(w + t * 0.4 - u * 2.2 + _semente) * amp + sin(t * 0.9 + _semente - u * 1.5) * 0.05 * (1.0 - mov)
			var pit := (-0.05 * correr + susto * 0.12 - empinar * 0.1) * (1.0 - u * 0.4) - morte * 0.1 + agachar * 0.35 * u
			if tipo == "voador" or tipo == "girandola":
				yaw = sin(t * 1.4 + _semente - u * 2.5) * 0.12 * u - inclinar * 0.3 * u
				pit = sin(t * 2.1 - u * 2.0) * 0.08 * u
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
			if pi >= 0:
				q[pi] = rq[pi] * Quaternion(Vector3.RIGHT, -fecha * 1.75 + abre)

	# ------------------------------------------------------------------
	#  nadador: ondula o corpo inteiro e rema (dentro da areia ou no salto)
	# ------------------------------------------------------------------
	func _posar_nadador(dt: float) -> void:
		var passo := lerpf(float(cfg.get("passo", 2.0)), float(cfg.get("passo_correr", 3.0)), correr)
		var mov := clampf(absf(vel) / maxf(v_andar * 0.3, 0.05), 0.0, 1.0) * (1.0 - morte)
		if morte <= 0.0:
			fase = fmod(fase + dt * maxf(absf(vel), 0.6) / maxf(passo, 0.05), 1.0)
		var w := TAU * fase
		var amp := (0.05 + 0.1 * mov + 0.06 * correr) * (1.0 - morte * 0.8)
		# coluna: onda que corre da cabeça para a cauda
		var coluna := [i_ombro, i_tronco, i_quadril]
		for i in coluna.size():
			var b: int = coluna[i]
			if b < 0:
				continue
			var u := float(i) / 3.0
			q[b] = rq[b] * Quaternion(Vector3.UP, sin(w - u * 1.8) * amp * (0.5 + u)) * Quaternion(Vector3.FORWARD, morte * (1.2 if i == 2 else 0.0))
		p[i_quadril] = rest[i_quadril].origin + Vector3(0.0, -morte * altura * 0.3, 0.0)
		var nc := cauda.size()
		for i in nc:
			var b := cauda[i]
			var u := float(i + 1) / float(nc)
			q[b] = rq[b] * Quaternion(Vector3.UP, sin(w - 1.8 - u * 2.6) * amp * (1.2 + u * 1.6)) * Quaternion(Vector3.RIGHT, sin(t * 1.2 + u) * 0.03 + empinar * 0.1 * u)
		# remos: puxam para trás com a palma aberta, voltam rentes ao corpo
		var recolher := submerso * 0.6
		for rm: Array in remos:
			var ossos: Array = rm[0]
			var lado: float = rm[1]
			var ph := w + TAU * float(rm[2])
			var puxa := sin(ph) * 0.65 * (0.4 + 0.6 * mov) * (1.0 - morte)
			q[ossos[0]] = rq[ossos[0]] * Quaternion(Vector3.UP, lado * (puxa - recolher * 0.6)) * Quaternion(Vector3.FORWARD, lado * (cos(ph) * 0.25 * mov - recolher * 0.3 - morte * 0.6))
			q[ossos[1]] = rq[ossos[1]] * Quaternion(Vector3.UP, lado * (0.25 + 0.25 * cos(ph)) * mov)
			q[ossos[2]] = rq[ossos[2]] * Quaternion(Vector3.FORWARD, lado * sin(ph + 0.8) * 0.4 * mov)
		_respirar(2.2, 0.025)
		_posar_pescoco(dt, mov)
		_posar_olhos()

	# ------------------------------------------------------------------
	#  girandola: as três asas flexionam (a rotação do corpo é do comportamento)
	# ------------------------------------------------------------------
	func _posar_girandola(dt: float) -> void:
		var freq := lerpf(2.2, 4.0, correr) * maxf(_bater, 0.3)
		fase = fmod(fase + dt * freq * 0.25, 1.0)
		var w := TAU * fase * 4.0
		var j := 0
		for a: Array in asas_g:
			var ossos: Array = a[0]
			var eixos: Array = a[1]
			var ph := w + float(j) * TAU / 3.0
			var amp := (0.08 + 0.28 * _bater) * (1.0 - morte)
			var diedro := 0.12 - morte * 0.9 + sin(t * 9.0 + float(j)) * 0.3 * morte
			for k in 3:
				var ang := diedro * (1.0 if k == 0 else 0.3) + sin(ph - float(k) * 0.6) * amp * (1.0 if k == 0 else 0.5)
				q[ossos[k]] = rq[ossos[k]] * Quaternion(eixos[k], ang)
			j += 1
		p[i_quadril] = rest[i_quadril].origin + Vector3(0.0, sin(w * 0.5) * 0.04 * _bater, 0.0)
		_respirar(3.0, 0.04)
		_posar_cauda(1.0, w)
		_posar_olhos()

	# ------------------------------------------------------------------
	#  voador (prismela): quatro asas fora de fase
	# ------------------------------------------------------------------
	func _posar_voador(dt: float) -> void:
		var fr: Array = cfg.get("freq", [1.8, 3.2])
		var freq := lerpf(float(fr[0]), float(fr[1]), correr)
		fase = fmod(fase + dt * freq * maxf(_bater, 0.15), 1.0)
		var w := TAU * fase
		var caindo := morte
		for a: Array in asas:
			var ossos: Array = a[0]
			var lado: float = a[1]
			var ph := w - TAU * float(a[2])
			var amp := float(a[3]) * (0.15 + 0.7 * _bater) * (1.0 - caindo)
			var plano := 0.12 * (1.0 - _bater)
			var ang := sin(ph) * amp + plano + caindo * (0.9 + sin(t * 9.0 + lado) * 0.4)
			q[ossos[0]] = rq[ossos[0]] * Quaternion(Vector3.BACK, lado * ang) * Quaternion(Vector3.UP, -lado * cos(ph) * 0.12 * _bater)
			q[ossos[1]] = rq[ossos[1]] * Quaternion(Vector3.BACK, lado * sin(ph - 0.7) * amp * 0.35)
			q[ossos[2]] = rq[ossos[2]] * Quaternion(Vector3.BACK, lado * (sin(ph - 1.3) * amp * 0.25 - caindo * 0.4))
		var sobe := -sin(w) * 0.03 * _bater
		p[i_quadril] = rest[i_quadril].origin + Vector3(0, sobe, 0)
		q[i_quadril] = rq[i_quadril] * Quaternion(Vector3.FORWARD, -inclinar) * Quaternion(Vector3.RIGHT, susto * 0.3)
		_vy_corpo = lerpf(_vy_corpo, -cos(w) * 0.6 * _bater, 0.3)
		_respirar(4.0, 0.05)
		for pe: Array in pes_voo:
			q[pe[0]] = rq[pe[0]] * Quaternion(Vector3.RIGHT, 0.2 + sin(t * 1.3) * 0.05)
			q[pe[2]] = rq[pe[2]] * Quaternion(Vector3.RIGHT, -0.4 - susto * 0.4)
		_posar_pescoco(dt, 0.0)
		_posar_cauda(1.0, w)
		_posar_olhos()

	# ------------------------------------------------------------------
	#  flutuante (opalina): o sino pulsa, a saia ondula, tentáculos com atraso
	# ------------------------------------------------------------------
	func _posar_flutuante(dt: float) -> void:
		var freq := lerpf(0.9, 1.8, correr) * (1.0 + susto * 0.8)
		fase = fmod(fase + dt * freq * 0.42, 1.0)
		var w := TAU * fase
		var pulso := pow(0.5 + 0.5 * sin(w), 1.6)       # contração rápida, relaxa devagar
		var na := abas.size()
		for i in na:
			var ob: int = abas[i][0]
			var eixo: Vector3 = abas[i][1]
			var onda := sin(t * 2.3 + float(i) * TAU * 2.0 / float(maxi(na, 1))) * 0.07
			var ang := (pulso * 0.3 - 0.06 + onda) * (1.0 - morte) - morte * 0.5
			q[ob] = rq[ob] * Quaternion(eixo, ang)
		if i_barriga >= 0:
			var s := 1.0 - pulso * 0.07 * (1.0 - morte)
			sk.set_bone_pose_scale(i_barriga, Vector3(s, 1.0 + pulso * 0.05 * (1.0 - morte) - morte * 0.3, s))
		var j := 0
		for cad: PackedInt32Array in tentaculos:
			for k in cad.size():
				var b := cad[k]
				var u := float(k + 1) / float(cad.size())
				var atraso := w - u * 1.6 - float(j) * 0.9
				var ax := sin(atraso) * (0.08 + 0.12 * u) * (1.0 - morte * 0.5) + sin(t * 0.7 + float(j)) * 0.05
				var az := cos(atraso * 0.8 + float(j)) * (0.06 + 0.1 * u)
				q[b] = rq[b] * Quaternion(Vector3.RIGHT, ax - vel * 0.05 * u) * Quaternion(Vector3.FORWARD, az)
			j += 1
		# pedúnculos dos olhos acompanham a nave
		var alvo_ok := olhar > 0.01 and is_instance_valid(no) and no.is_inside_tree()
		for pb in pedunculos:
			if pb < 0:
				continue
			var giro := Quaternion.IDENTITY
			if alvo_ok:
				var alvo_l := no.global_transform.affine_inverse() * olhar_alvo - grest[pb].origin
				giro = Quaternion(Vector3.UP, clampf(atan2(-alvo_l.x, -alvo_l.z), -0.7, 0.7) * olhar) * Quaternion(Vector3.RIGHT, clampf(atan2(alvo_l.y, Vector2(alvo_l.x, alvo_l.z).length()) + 0.4, -0.5, 0.6) * olhar)
			q[pb] = rq[pb] * giro * Quaternion(Vector3.RIGHT, sin(t * 1.7 + float(pb)) * 0.06 - morte * 0.6)
		p[i_quadril] = rest[i_quadril].origin + Vector3(0.0, pulso * 0.12 * (1.0 - morte), 0.0)
		_posar_olhos()

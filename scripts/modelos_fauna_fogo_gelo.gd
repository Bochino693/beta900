class_name ModelosFaunaFogoGelo
extends RefCounted
## =============================================================================
##  GALÁXIA X — FAUNA DE ÍGNEA E DE GLACIALIS: bichos alienígenas esculpidos
##  com esqueleto (modelos3d/fauna_fogo_gelo.glb, gerado por
##  ferramentas/esculpir/fauna_fogo_gelo.py).
##
##  Mesmo formato da fauna de Verdânia (ModelosFauna): cada espécie tem uma
##  árvore de ossos "<espécie>_<osso>" e uma malha com pele; o esqueleto é
##  recriado por bicho e a animação procedural é a de ModelosFauna.Rig (IK de
##  patas com passada sem escorregar, pescoço e olhos seguindo a nave,
##  pálpebras que piscam, cauda em cadeia, urro, susto, empinada e queda),
##  estendida aqui por RigFG (mandíbulas laterais do tição, bolsa térmica da
##  brasinha que pulsa, juba de agulhas do nevasco...).
##
##  Espécies (todas originais):
##    ÍGNEA      crostudo (manada de couraça de basalto, atravessa a lava),
##               ticao (predador de obsidiana), brasinha (saltador de bando),
##               velabrasa (planador de asas de costelas), cratero (colosso:
##               um vulcão que anda)
##    GLACIALIS  geadeiro (hexápode de manada com pelagem e escudos de gelo),
##               nevasco (predador de quatro olhos), floco (saltador felpudo),
##               asavidro (ave de bando de asas de cristal), glaciaro (colosso
##               de pescoço longo com uma geleira nas costas)
##
##  criar("fauna_<espécie>") devolve o Node3D do bicho (meta "rig" = RigFG);
##  "fauna_<espécie>_anim" já vem animado (vitrine: --vel=M/S e
##  --pose=susto|empinar|morte|boca|alerta|pastar|voo, a mesma de Verdânia);
##  "fauna_aquecer_ignea"/"fauna_aquecer_glacialis" monta um de cada,
##  minúsculo, para compilar os shaders. null se o .glb faltar.
##
##  Shaders próprios (PELE, DURO, MEMBRANA e ROCHA "FG"): magma brilhando nas
##  juntas das placas e nos vincos da pele (pulsa com a respiração e ferve
##  quando o bicho se irrita), obsidiana espelhada, pelagem em fios, geada
##  cintilante, cristal de gelo translúcido com fraturas internas, veios de
##  magma escorrendo e gelo de geleira. Os padrões ficam presos à pose de
##  repouso (não escorrem com a animação). O olho é o de Verdânia
##  (ModelosFauna.OLHO). Uniformes por instância: "golpe" (clarão do tiro) e
##  "fervura" (raiva/alerta), sem material extra.
## =============================================================================

const GLB := "res://modelos3d/fauna_fogo_gelo.glb"
const IGNEA := ["crostudo", "ticao", "brasinha", "velabrasa", "cratero"]
const GLACIALIS := ["geadeiro", "nevasco", "floco", "asavidro", "glaciaro"]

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
			(d["pais"] as Array).append(int(novo.get(sk.get_bone_parent(i), -1)))
			(d["rest"] as Array).append(sk.get_bone_rest(i))
		var campos: Array = []
		for s in mi.mesh.get_surface_count():
			var mt := mi.mesh.surface_get_material(s)
			campos.append(mt.resource_name.get_slice("__", 1) if mt != null else "pele")
		d["campos"] = campos
		_dados[esp] = d
	raiz.free()
	return _dados


static func tem(esp: String) -> bool:
	return dados().has(esp)


## Há fauna para o planeta? ("ignea" ou "glacialis")
static func tem_planeta(planeta: String) -> bool:
	var lista: Array = IGNEA if planeta == "ignea" else GLACIALIS
	for e in lista:
		if tem(str(e)):
			return true
	return false


# =============================================================================
#  SHADERS
# =============================================================================
## Células (escamas, fraturas): F1 e F2 numa vizinhança 2x2x2 (barato).
const _CELULA := """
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
"""

## Pele: UV = (x, y) e UV2.x = z na pose de repouso; UV2.y = marca (0 pele,
## 1 pálpebra, 2 luz, 3 boca, 4 pelagem). COLOR: R = oclusão, G = convexidade,
## B = normal.y de repouso (dorso x ventre).
const PELE := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_dorso : source_color = vec3(0.12, 0.1, 0.1);
uniform vec3 cor_flanco : source_color = vec3(0.25, 0.12, 0.08);
uniform vec3 cor_ventre : source_color = vec3(0.7, 0.4, 0.2);
uniform vec3 cor_padrao : source_color = vec3(0.04, 0.03, 0.03);
uniform vec3 cor_padrao2 : source_color = vec3(0.3, 0.12, 0.06);
uniform vec3 cor_palpebra : source_color = vec3(0.15, 0.08, 0.06);
uniform vec3 cor_boca : source_color = vec3(0.5, 0.08, 0.06);
uniform vec3 cor_luz : source_color = vec3(1.0, 0.45, 0.08);
uniform float luz = 3.0;
uniform int padrao = 0;
uniform float freq_padrao = 1.0;
uniform float forca_padrao = 0.85;
uniform vec3 eixo_padrao = vec3(0.0, 0.0, 1.0);
uniform float brilho_padrao = 0.0;
uniform float escama = 7.0;
uniform float relevo = 1.0;
uniform float rugos = 0.62;
uniform float espelho = 0.0;
uniform float brilho = 0.15;
uniform float ventre_ini = 0.28;
uniform float ventre_fim = 0.48;
uniform float calor = 0.0;
uniform vec3 cor_calor : source_color = vec3(1.0, 0.32, 0.04);
uniform float pelo = 0.0;
uniform vec3 cor_pelo : source_color = vec3(0.92, 0.94, 0.97);
uniform vec3 cor_pelo2 : source_color = vec3(0.45, 0.5, 0.6);
uniform float fios = 60.0;
uniform vec3 cor_pelo3 : source_color = vec3(0.6, 0.55, 0.5);
uniform vec3 eixo_pelo = vec3(0.0, -0.6, 1.0);
uniform float geada = 0.0;
uniform float luz_albedo = 0.6;
// contorno: brilho de borda (fresnel) que destaca o bicho do fundo
uniform vec3 cor_contorno : source_color = vec3(1.0, 0.45, 0.1);
uniform float contorno = 0.0;
// pele viva: pelo curto/escamas finas pelo shader, rugosidade variada, subsurface
uniform float pelo_curto = 0.0;
uniform float var_rug = 0.0;
uniform float sss = 0.0;
instance uniform float golpe = 0.0;
instance uniform float fervura = 0.0;
#RUIDO
#CELULA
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
	float marca = v_marca;
	vec3 p = p_rep;
	bool e_pelo = marca > 3.5 || pelo > 0.95;
	// escamas (pele) ou fios (pelagem) em relevo pelas derivadas de tela
	float h;
	float nitidez;
	// eixo dos fios: base (u1, u2) perpendicular ao sentido em que o pelo deita
	vec3 dp = normalize(eixo_pelo);
	vec3 u1 = normalize(cross(dp, abs(dp.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 u2 = cross(dp, u1);
	vec3 pf = vec3(dot(p, u1), dot(p, u2), dot(p, dp));
	if (e_pelo) {
		vec3 q = pf * vec3(fios, fios, fios * 0.07);
		nitidez = 1.0 - smoothstep(0.1, 0.45, length(fwidth(q.xy)));
		h = mix(0.5, ruido3(q) * 0.7 + ruido3(q * 2.3 + 7.0) * 0.3, nitidez);
	} else if (pelo_curto > 0.01) {
		// pelo curto rente: fios finos deitados + escamas miúdas por baixo
		vec3 q = pf * vec3(fios, fios, fios * 0.1);
		vec2 ce = celula(p * escama);
		nitidez = 1.0 - smoothstep(0.1, 0.45, length(fwidth(q.xy)));
		float fio = ruido3(q) * 0.65 + ruido3(q * 2.1 + 3.0) * 0.35;
		h = mix(0.5, mix(smoothstep(0.0, 0.42, ce.y - ce.x), fio, pelo_curto), nitidez);
		// tufos de pelo (escala de centímetros): ainda leem a média distância
		vec3 qt = pf * vec3(16.0, 16.0, 2.2);
		float nit_t = 1.0 - smoothstep(0.15, 0.6, length(fwidth(qt.xy)));
		h = mix(h, ruido3(qt) * 0.7 + ruido3(qt * 1.9 + 4.0) * 0.3, 0.4 * pelo_curto * nit_t);
	} else {
		vec2 ce = celula(p * escama);
		nitidez = 1.0 - smoothstep(0.08, 0.35, length(fwidth(p * escama)));
		h = mix(0.5, smoothstep(0.0, 0.42, ce.y - ce.x), nitidez);
	}
	float n1 = fbm3(p * 0.6, 3);
	float n2 = ruido3(p * 3.1);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	float dist_fade = 1.0 - smoothstep(25.0, 60.0, length(VERTEX));
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	float forca = (e_pelo ? 0.05 : mix(0.03 / max(escama * 0.1, 0.2), 0.045, pelo_curto)) * relevo;
	vec3 nb = normalize(abs(det) * NORMAL - grad * forca * dist_fade * nitidez);
	NORMAL = normalize(mix(NORMAL, nb, step(1e-12, abs(det))));
	float cima = v_cima;
	float ventre = 1.0 - smoothstep(ventre_ini, ventre_fim, cima + (n1 - 0.5) * 0.12);
	vec3 c = mix(cor_flanco, cor_dorso, smoothstep(0.55, 0.85, cima + (n1 - 0.5) * 0.2));
	float pd = 0.0;
	float cont_cel = 0.0;
	float coord = dot(p, eixo_padrao);
	float rasgo = (h - 0.5) * 1.6 * pelo_curto;     // borda da listra quebrada pelos fios
	if (padrao == 0) {
		float s = sin(coord * freq_padrao * 6.283 + n1 * 3.2 + p.x * 0.4) + rasgo;
		pd = smoothstep(0.35, 0.6, s);
	} else if (padrao == 1) {
		vec2 cm = celula(p * freq_padrao + vec3(n1 * 0.6));
		pd = 1.0 - smoothstep(0.32, 0.4, cm.x);
		cont_cel = smoothstep(0.12, 0.2, cm.x) * pd;
	} else if (padrao == 2) {
		float s = sin(coord * freq_padrao * 6.283 + n1 * 5.0 + p.y * 1.3 + n2 * 0.8) + rasgo;
		pd = smoothstep(0.55, 0.75, s) * smoothstep(0.25, 0.6, ruido3(p * vec3(0.8, 2.5, 0.8)) + 0.3);
	} else if (padrao == 3) {
		vec2 cm = celula(p * freq_padrao);
		pd = 1.0 - smoothstep(0.18, 0.26, cm.x);
	} else {
		// crosta rachada: linhas finas nas bordas das células (lava por baixo)
		vec2 cm = celula(p * freq_padrao + vec3(n1 * 0.8));
		vec2 cm2 = celula(p * freq_padrao * 2.3 + 3.1);
		float e1 = cm.y - cm.x;
		float e2 = cm2.y - cm2.x;
		float w1 = 0.06 + fwidth(e1);
		float w2 = 0.04 + fwidth(e2);
		pd = clamp((1.0 - smoothstep(0.0, w1, e1)) + (1.0 - smoothstep(0.0, w2, e2)) * 0.45, 0.0, 1.0);
		pd *= smoothstep(0.0, 0.08, w1 - fwidth(e1) * 0.5);
	}
	pd *= forca_padrao * (1.0 - ventre) * smoothstep(0.25, 0.55, cima + 0.15);
	c = mix(c, cor_padrao, pd);
	c = mix(c, cor_padrao2, cont_cel * forca_padrao * 0.8);
	c = mix(c, cor_ventre, ventre);
	float rug = rugos - h * 0.08;
	if (e_pelo) {
		// pelagem: raiz escura (oclusão), ponta clara (convexa), fios e
		// mechas com tons desencontrados (cor_pelo3 entra em manchas largas)
		float mecha = ruido3(pf * vec3(7.0, 7.0, 0.9));
		float tom = smoothstep(0.3, 0.75, fbm3(p * 1.7 + 11.0, 2));
		vec3 base_pelo = mix(cor_pelo2, cor_pelo3, tom * 0.8);
		float ponta = smoothstep(0.5, 0.82, conv) * 0.55 + smoothstep(0.6, 1.0, ao) * 0.45;
		if (marca < 3.5) {
			ponta *= 0.4;     // subpelo (pele coberta de pelo): mais escuro que as mechas
		}
		vec3 cp = mix(base_pelo, cor_pelo, clamp(ponta * 0.85 + (h - 0.5) * 0.35 + (mecha - 0.5) * 0.35, 0.0, 1.0));
		cp *= mix(0.45, 1.0, smoothstep(0.1, 0.7, ao));
		c = mix(c, cp, marca > 3.5 ? 1.0 : pelo);
		rug = 0.82 + h * 0.1;
	} else {
		c *= 0.82 + h * 0.22 + n2 * 0.06;
		c *= mix(1.0, 0.6 + 0.8 * smoothstep(0.25, 0.75, fbm3(p * 2.3 + 5.0, 2)), pelo_curto);     // manchas do pelo curto
		c *= mix(1.0, 0.8 + 0.4 * ruido3(pf * vec3(9.0, 9.0, 1.2)), pelo_curto);     // tufos rentes com tom próprio
		rug += (ruido3(p * 4.3 + 2.0) - 0.5) * var_rug + (h - 0.5) * var_rug * 0.6;
	}
	c *= mix(0.35, 1.0, smoothstep(0.05, 0.8, ao));
	c *= 0.92 + clamp(conv - 0.5, -0.3, 0.3) * 0.45;
	vec3 emi = vec3(0.0);
	float pulso = 0.78 + 0.22 * sin(TIME * 1.7 + p.z * 0.9 + p.x * 0.7);
	if (marca > 0.5 && marca < 1.5) {
		c = mix(cor_palpebra, cor_palpebra * 0.4, smoothstep(0.7, 0.45, ao)) * (0.85 + n2 * 0.2);
		rug = 0.5;
	} else if (marca > 1.5 && marca < 2.5) {
		c = cor_luz * luz_albedo;
		emi = cor_luz * luz * (0.7 + 0.3 * sin(TIME * 2.0 + p.z * 1.7 + p.x * 3.0)) * (1.0 + fervura * 1.5);
		rug = 0.3;
	} else if (marca > 2.5 && marca < 3.5) {
		c = cor_boca * (0.5 + 0.5 * ao);
		rug = 0.3;
		emi = cor_calor * calor * 0.35 * (1.0 - ao);
	} else {
		// magma nos vincos: juntas das placas, dobras do couro (dorso e flancos)
		float vinco = (1.0 - smoothstep(0.2, 0.62, ao)) * (1.0 - smoothstep(0.3, 0.55, conv) * 0.5);
		vinco *= smoothstep(0.25, 0.6, cima + 0.2) * (0.7 + 0.6 * n1);
		emi = cor_calor * calor * vinco * pulso * (1.0 + fervura * 2.2);
		emi += cor_padrao * pd * brilho_padrao * pulso * (1.0 + fervura);
		// geada: cristais que cintilam com o olhar
		float cint = step(0.993, hash13(floor(p * 70.0) + floor(VIEW * 4.0)));
		emi += vec3(0.75, 0.9, 1.0) * cint * geada * smoothstep(0.55, 0.85, cima) * dist_fade * 2.0;
		c = mix(c, vec3(0.9, 0.95, 1.0), geada * 0.25 * smoothstep(0.6, 0.9, cima + n2 * 0.2));
	}
	c = mix(c, vec3(1.0, 0.95, 0.85), golpe * 0.6);
	ALBEDO = c;
	ROUGHNESS = mix(rug, 0.08, espelho * (1.0 - float(e_pelo)));
	SPECULAR = mix(0.32, 0.7, espelho);
	CLEARCOAT = espelho * 0.8;
	CLEARCOAT_ROUGHNESS = 0.1;
	RIM = e_pelo ? 0.45 : brilho;
	RIM_TINT = e_pelo ? 0.8 : 0.55;
	AO = mix(0.2, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
	BACKLIGHT = (e_pelo ? cor_pelo * 0.25 : cor_flanco * (0.12 + sss * 0.5));
	SSS_STRENGTH = sss;
	// contorno: mais forte longe (onde o bicho vira silhueta), discreto perto
	// (longe, o bicho pequeno vira poucos pixels: um véu leve da cor do
	// contorno o descola do fundo escuro sem virar lâmpada)
	float longe = smoothstep(18.0, 90.0, length(VERTEX));
	float longe2 = smoothstep(40.0, 140.0, length(VERTEX));
	emi += cor_contorno * contorno * (fres * mix(0.45, 1.3, longe) + 0.1 * longe2) * (marca > 0.5 && marca < 3.5 ? 0.0 : 1.0);
	EMISSION = emi + vec3(1.4, 1.1, 0.8) * golpe;
}
"""

## Placas, garras, dentes, chifres e cristais. UV2.y: 0 placa/osso, 1 garra,
## 2 cristal (gelo translúcido com fraturas por dentro).
const DURO := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_placa : source_color = vec3(0.09, 0.085, 0.08);
uniform vec3 cor_placa2 : source_color = vec3(0.35, 0.33, 0.3);
uniform vec3 cor_garra : source_color = vec3(0.85, 0.8, 0.65);
uniform vec3 cor_garra2 : source_color = vec3(0.12, 0.1, 0.08);
uniform float espelho_garra = 0.0;
uniform float calor = 0.0;
uniform vec3 cor_calor : source_color = vec3(1.0, 0.32, 0.04);
uniform float brilho_placa = 0.0;
uniform vec3 cor_brilho : source_color = vec3(1.0, 0.5, 0.2);
uniform vec3 cor_cristal_fundo : source_color = vec3(0.02, 0.12, 0.3);
uniform vec3 cor_cristal : source_color = vec3(0.35, 0.75, 1.0);
uniform vec3 cor_cristal_borda : source_color = vec3(0.85, 0.97, 1.0);
uniform float cristal_brilho = 0.35;
uniform float escala_fratura = 6.0;
uniform vec3 cor_contorno : source_color = vec3(1.0, 0.45, 0.1);
uniform float contorno = 0.0;
instance uniform float golpe = 0.0;
instance uniform float fervura = 0.0;
#RUIDO
#CELULA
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
	vec3 emi = vec3(0.0);
	float rug;
	float spec = 0.5;
	float pulso = 0.75 + 0.25 * sin(TIME * 1.7 + p.z * 0.9 + p.x * 0.7);
	if (v_marca < 0.5) {
		// placa: miolo rugoso, quinas gastas mais claras; o magma acende a base e as rachaduras
		c = mix(cor_placa * 0.6, cor_placa, smoothstep(0.2, 0.8, ao) * (0.7 + n * 0.6));
		c = mix(c, cor_placa2, smoothstep(0.55, 0.85, conv) * 0.7);
		float poros = smoothstep(0.62, 0.7, ruido3(p * 22.0));
		c *= (0.85 + fino * 0.25) * (1.0 - poros * 0.35);
		rug = 0.62 + fino * 0.2;
		float base = 1.0 - smoothstep(0.15, 0.55, ao);
		emi = cor_calor * calor * base * pulso * (1.0 + fervura * 2.2);
		emi += cor_brilho * brilho_placa * smoothstep(0.6, 0.9, conv);
	} else if (v_marca < 1.5) {
		// queratina / obsidiana: veios ao longo, ponta escura nas quinas
		float veio = ruido3(vec3(p.x * 40.0, p.y * 6.0, p.z * 40.0));
		c = mix(cor_garra2, cor_garra, smoothstep(0.15, 0.85, ao) * (0.75 + veio * 0.4));
		c = mix(c, cor_garra2, smoothstep(0.7, 0.95, conv) * 0.5);
		rug = mix(0.32 + veio * 0.15, 0.06, espelho_garra);
		spec = mix(0.5, 0.8, espelho_garra);
	} else {
		// cristal de gelo: fundo azul, borda clara pelo fresnel, fraturas internas
		float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		vec2 c1 = celula(p * escala_fratura + VIEW * 0.15);
		vec2 c2 = celula(p * escala_fratura * 1.9 + 5.3 - VIEW * 0.3);
		float frat = (1.0 - smoothstep(0.0, 0.06, c1.y - c1.x)) * 0.7 + (1.0 - smoothstep(0.0, 0.05, c2.y - c2.x)) * 0.35;
		c = mix(cor_cristal_fundo, cor_cristal, clamp(ao * 0.55 + fr * 0.5 + n * 0.2, 0.0, 1.0));
		c = mix(c, cor_cristal_borda, clamp(fr * 0.7 + frat * 0.45 + smoothstep(0.7, 0.95, conv) * 0.4, 0.0, 1.0));
		rug = 0.05 + frat * 0.1;
		spec = 0.85;
		emi = cor_cristal * cristal_brilho * (0.4 + frat * 0.9 + fr * 0.6) * (1.0 + fervura);
		BACKLIGHT = cor_cristal * 0.9;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.03;
	}
	c = mix(c, vec3(1.0, 0.95, 0.85), golpe * 0.6);
	ALBEDO = c * mix(0.4, 1.0, ao);
	ROUGHNESS = rug;
	SPECULAR = spec;
	AO = mix(0.2, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
	if (v_marca < 1.5) {
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		emi += cor_contorno * contorno * (fres * mix(0.45, 1.3, smoothstep(18.0, 90.0, length(VERTEX))) + 0.1 * smoothstep(40.0, 140.0, length(VERTEX)));
	}
	EMISSION = emi + vec3(1.4, 1.1, 0.8) * golpe;
}
"""

## Membranas (asas, leques, cristas): UV = (u ao longo, v base->borda),
## UV2.x = número de raios. Translúcidas; "brasa" acende os raios e os veios
## (asas de brasa), "irisar" muda a cor com o ângulo (palhetas de cristal).
const MEMBRANA := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform vec3 cor_base : source_color = vec3(0.2, 0.05, 0.03);
uniform vec3 cor_borda : source_color = vec3(0.6, 0.15, 0.04);
uniform vec3 cor_raio : source_color = vec3(1.0, 0.45, 0.08);
uniform vec3 cor_iris : source_color = vec3(0.6, 0.3, 1.0);
uniform float brasa = 0.0;
uniform float irisar = 0.0;
uniform float recorte = 0.16;
uniform float tremor = 1.0;
uniform float translucidez = 0.9;
uniform float brilho = 0.1;
instance uniform float golpe = 0.0;
instance uniform float fervura = 0.0;
#RUIDO
varying vec2 v_uv;
varying float v_raios;
void vertex() {
	v_uv = UV;
	v_raios = UV2.x;
	float f = sin(TIME * 3.1 + UV.x * 17.0 + UV.y * 3.0) * 0.5 + sin(TIME * 5.3 + UV.x * 31.0) * 0.25;
	VERTEX += NORMAL * f * 0.03 * UV.y * tremor;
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
	c = mix(c, cor_raio * (brasa > 0.0 ? 0.6 : 1.0), max(raio, veia * 0.35));
	if (irisar > 0.0) {
		float fres = 1.0 - abs(dot(NORMAL, VIEW));
		float fase = fres * 2.2 + u * 1.5 + v * 0.8;
		vec3 iris = 0.5 + 0.5 * cos(6.283 * (vec3(0.0, 0.33, 0.67) + fase));
		c = mix(c, mix(cor_iris, iris, 0.5), irisar * (0.35 + fres * 0.5));
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		c *= 0.85;
	}
	c = mix(c, vec3(1.0, 0.95, 0.85), golpe * 0.6);
	ALBEDO = c * mix(0.45, 1.0, COLOR.r);
	ROUGHNESS = irisar > 0.0 ? 0.15 : 0.42;
	SPECULAR = irisar > 0.0 ? 0.8 : 0.45;
	BACKLIGHT = c * translucidez;
	RIM = 0.3;
	float pulso = 0.7 + 0.3 * sin(TIME * 2.3 + u * 9.0);
	EMISSION = c * brilho + cor_raio * brasa * (raio * 1.2 + veia * 0.6) * pulso * (1.0 + fervura * 1.5) * (1.0 - v * 0.4)
		+ vec3(1.4, 1.1, 0.8) * golpe;
}
"""

## Rocha dos colossos. UV2.y: 0 rocha, 1 veio (magma escorrendo, ou neve se
## "magma" = 0), 2 gelo de geleira.
const ROCHA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_a : source_color = vec3(0.2, 0.18, 0.17);
uniform vec3 cor_b : source_color = vec3(0.06, 0.055, 0.05);
uniform float calor = 0.0;
uniform vec3 cor_calor : source_color = vec3(1.0, 0.32, 0.04);
uniform float magma = 1.0;
uniform vec3 cor_veio : source_color = vec3(1.0, 0.42, 0.06);
uniform vec3 cor_veio2 : source_color = vec3(1.0, 0.85, 0.35);
uniform vec3 cor_neve : source_color = vec3(0.9, 0.94, 1.0);
uniform float neve_topo = 0.0;
uniform vec3 cor_gelo_fundo : source_color = vec3(0.02, 0.1, 0.24);
uniform vec3 cor_gelo : source_color = vec3(0.4, 0.72, 0.95);
uniform vec3 cor_contorno : source_color = vec3(1.0, 0.45, 0.1);
uniform float contorno = 0.0;
instance uniform float golpe = 0.0;
instance uniform float fervura = 0.0;
#RUIDO
#CELULA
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
	vec3 emi = vec3(0.0);
	float rug = 0.88;
	float spec = 0.3;
	float pulso = 0.75 + 0.25 * sin(TIME * 1.3 + p.y * 0.8 + p.x * 0.3);
	if (v_marca < 0.5) {
		float faixa = sin(p.y * 6.5 + n * 3.0) * 0.5 + 0.5;
		c = mix(cor_b, cor_a, smoothstep(0.25, 0.75, n));
		c = mix(c, cor_a * 1.25, smoothstep(0.65, 0.95, faixa) * 0.35);
		c = mix(c, c * 1.3 + 0.03, smoothstep(0.6, 0.88, conv) * 0.5);
		float fenda = (1.0 - smoothstep(0.15, 0.55, ao)) * smoothstep(0.4, 0.7, n + n2 * 0.4);
		emi = cor_calor * calor * fenda * pulso * (1.0 + fervura);
		float nv = smoothstep(0.62, 0.85, v_cima + (n - 0.5) * 0.5) * neve_topo;
		c = mix(c, cor_neve * (0.85 + n2 * 0.15), nv);
		rug = mix(0.88, 0.75, nv);
	} else if (v_marca < 1.5) {
		if (magma > 0.5) {
			// magma escorrendo: crosta escura que racha e corre para baixo
			float corre = ruido3(vec3(p.x * 3.0, p.y * 1.2 + TIME * 0.35, p.z * 3.0));
			float crosta = smoothstep(0.45, 0.62, fbm3(vec3(p.x * 2.2, p.y * 0.9 + TIME * 0.12, p.z * 2.2), 3));
			c = mix(cor_veio, cor_b * 0.6, crosta * 0.85);
			emi = mix(cor_veio, cor_veio2, corre) * (1.0 - crosta * 0.8) * 3.5 * pulso * (1.0 + fervura);
			rug = 0.5;
		} else {
			c = cor_neve * (0.88 + n2 * 0.12);
			rug = 0.7;
			spec = 0.5;
			float cint = step(0.992, hash13(floor(p * 18.0) + floor(VIEW * 4.0)));
			emi = vec3(0.8, 0.9, 1.0) * cint * 1.8;
		}
	} else {
		// gelo de geleira: azul fundo nas reentrâncias, fraturas e borda clara
		float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		vec2 ce = celula(p * 0.9 + VIEW * 0.4);
		float frat = 1.0 - smoothstep(0.0, 0.05, ce.y - ce.x);
		c = mix(cor_gelo_fundo, cor_gelo, clamp(ao * 0.7 + fr * 0.3 + n * 0.25, 0.0, 1.0));
		c = mix(c, vec3(0.85, 0.95, 1.0), clamp(frat * 0.35 + smoothstep(0.7, 0.95, conv) * 0.5 + fr * 0.3, 0.0, 1.0));
		float nv = smoothstep(0.7, 0.9, v_cima + (n - 0.5) * 0.4);
		c = mix(c, cor_neve, nv * 0.9);
		rug = mix(0.12, 0.7, nv);
		spec = 0.7;
		emi = cor_gelo * 0.08 * (1.0 - nv);
		BACKLIGHT = cor_gelo * 0.6;
	}
	c = mix(c, vec3(1.0, 0.95, 0.85), golpe * 0.5);
	ALBEDO = c * mix(0.3, 1.0, ao);
	ROUGHNESS = rug;
	SPECULAR = spec;
	AO = mix(0.15, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
	float fres_c = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	emi += cor_contorno * contorno * fres_c * mix(0.45, 1.0, smoothstep(18.0, 90.0, length(VERTEX)));
	EMISSION = emi + vec3(1.2, 1.0, 0.8) * golpe;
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
			codigo = ModelosFauna.OLHO
		"membrana":
			codigo = MEMBRANA
		"rocha":
			codigo = ROCHA
	var s := Shader.new()
	s.code = codigo.replace("#RUIDO", Shaders.RUIDO).replace("#CELULA", _CELULA)
	_shaders[nome] = s
	return s


## Cores de cada espécie: {campo: parâmetros do shader}.
const PALETA := {
	# --------------------------------------------------------------- ÍGNEA
	"crostudo": {
		"pele": {"cor_dorso": Color(0.16, 0.09, 0.07), "cor_flanco": Color(0.36, 0.13, 0.07), "cor_ventre": Color(0.78, 0.42, 0.2),
			"cor_padrao": Color(0.08, 0.045, 0.04), "cor_padrao2": Color(0.42, 0.16, 0.07), "cor_palpebra": Color(0.3, 0.12, 0.06),
			"cor_luz": Color(1.0, 0.5, 0.08), "cor_boca": Color(0.55, 0.12, 0.05), "padrao": 1, "freq_padrao": 0.8, "forca_padrao": 0.45, "escama": 9.0,
			"calor": 4.2, "luz": 7.0, "brilho": 0.3, "ventre_ini": 0.22, "ventre_fim": 0.42, "contorno": 1.1, "cor_contorno": Color(1.0, 0.4, 0.07)},
		"duro": {"cor_placa": Color(0.075, 0.07, 0.07), "cor_placa2": Color(0.36, 0.33, 0.31), "cor_garra": Color(0.45, 0.38, 0.3),
			"cor_garra2": Color(0.06, 0.05, 0.04), "calor": 5.0, "contorno": 1.1, "cor_contorno": Color(1.0, 0.4, 0.07)},
		"olho": {"cor_iris": Color(1.0, 0.82, 0.25), "cor_iris2": Color(0.65, 0.2, 0.02), "pupila": 0.28, "horizontal": 1.0, "iris": 0.76, "brilho_iris": 0.55},
		"rocha": {"cor_a": Color(0.16, 0.14, 0.13), "cor_b": Color(0.04, 0.035, 0.03), "calor": 2.5, "contorno": 1.0, "cor_contorno": Color(1.0, 0.4, 0.07)},
	},
	"ticao": {
		"pele": {"cor_dorso": Color(0.025, 0.02, 0.03), "cor_flanco": Color(0.06, 0.035, 0.07), "cor_ventre": Color(0.32, 0.09, 0.06),
			"cor_padrao": Color(1.0, 0.36, 0.05), "cor_palpebra": Color(0.05, 0.03, 0.05), "cor_luz": Color(1.0, 0.55, 0.1),
			"cor_boca": Color(0.8, 0.15, 0.05), "padrao": 4, "freq_padrao": 2.4, "forca_padrao": 0.95, "brilho_padrao": 2.6,
			"escama": 16.0, "espelho": 0.75, "calor": 1.6, "luz": 3.2, "brilho": 0.35, "contorno": 1.2, "cor_contorno": Color(1.0, 0.4, 0.07)},
		"duro": {"cor_placa": Color(0.03, 0.025, 0.035), "cor_placa2": Color(0.25, 0.2, 0.3), "cor_garra": Color(0.12, 0.1, 0.13),
			"cor_garra2": Color(0.01, 0.01, 0.015), "espelho_garra": 0.9, "calor": 2.5, "brilho_placa": 0.4, "cor_brilho": Color(1.0, 0.4, 0.08),
			"contorno": 1.2, "cor_contorno": Color(1.0, 0.4, 0.07)},
		"olho": {"cor_iris": Color(1.0, 0.9, 0.2), "cor_iris2": Color(1.0, 0.3, 0.02), "pupila": 0.4, "fenda": 1.0, "iris": 0.84, "brilho_iris": 1.6},
	},
	"brasinha": {
		"pele": {"cor_dorso": Color(0.44, 0.38, 0.34), "cor_flanco": Color(0.64, 0.55, 0.46), "cor_ventre": Color(0.9, 0.78, 0.6),
			"cor_padrao": Color(1.0, 0.48, 0.08), "cor_palpebra": Color(0.2, 0.14, 0.11), "cor_luz": Color(1.0, 0.42, 0.05),
			"cor_boca": Color(0.3, 0.05, 0.03), "padrao": 3, "freq_padrao": 9.0, "forca_padrao": 0.9, "brilho_padrao": 1.1,
			"escama": 34.0, "relevo": 0.8, "luz": 1.0, "luz_albedo": 0.26, "calor": 1.1, "rugos": 0.5, "contorno": 1.3, "cor_contorno": Color(1.0, 0.4, 0.07)},
		"duro": {"cor_placa": Color(0.3, 0.24, 0.2), "cor_placa2": Color(0.6, 0.3, 0.12), "cor_garra": Color(0.25, 0.15, 0.08),
			"cor_garra2": Color(0.04, 0.02, 0.01), "contorno": 1.3, "cor_contorno": Color(1.0, 0.4, 0.07)},
		"olho": {"cor_iris": Color(0.2, 0.95, 0.75), "cor_iris2": Color(0.02, 0.35, 0.3), "pupila": 0.46, "iris": 0.84, "brilho_iris": 0.6},
		"membrana": {"cor_base": Color(0.9, 0.2, 0.04), "cor_borda": Color(1.0, 0.7, 0.1), "cor_raio": Color(0.2, 0.04, 0.02)},
	},
	"velabrasa": {
		"pele": {"cor_dorso": Color(0.18, 0.03, 0.04), "cor_flanco": Color(0.42, 0.07, 0.06), "cor_ventre": Color(1.0, 0.55, 0.15),
			"cor_padrao": Color(0.04, 0.01, 0.02), "cor_palpebra": Color(0.25, 0.04, 0.04), "cor_luz": Color(1.0, 0.6, 0.12),
			"padrao": 0, "freq_padrao": 1.6, "forca_padrao": 0.6, "escama": 24.0, "calor": 1.4, "luz": 6.0, "contorno": 0.8, "cor_contorno": Color(1.0, 0.4, 0.07)},
		"duro": {"cor_placa": Color(0.12, 0.02, 0.03), "cor_placa2": Color(1.0, 0.5, 0.15), "cor_garra": Color(0.2, 0.18, 0.18),
			"cor_garra2": Color(0.02, 0.02, 0.02), "espelho_garra": 0.6, "brilho_placa": 1.2, "cor_brilho": Color(1.0, 0.45, 0.08)},
		"olho": {"cor_iris": Color(1.0, 0.95, 0.5), "cor_iris2": Color(0.9, 0.35, 0.02), "pupila": 0.3, "fenda": 1.0, "iris": 0.8, "brilho_iris": 1.2},
		"membrana": {"cor_base": Color(0.09, 0.02, 0.02), "cor_borda": Color(0.32, 0.06, 0.03), "cor_raio": Color(1.0, 0.42, 0.06),
			"brasa": 3.2, "recorte": 0.08, "translucidez": 1.4, "brilho": 0.15},
	},
	"cratero": {
		"pele": {"cor_dorso": Color(0.12, 0.1, 0.1), "cor_flanco": Color(0.2, 0.15, 0.13), "cor_ventre": Color(0.42, 0.24, 0.16),
			"cor_padrao": Color(0.07, 0.06, 0.06), "cor_palpebra": Color(0.2, 0.15, 0.13), "cor_luz": Color(1.0, 0.5, 0.1),
			"cor_padrao2": Color(0.3, 0.1, 0.05), "padrao": 1, "freq_padrao": 0.22, "forca_padrao": 0.35, "escama": 1.6, "relevo": 1.4,
			"rugos": 0.85, "calor": 2.2, "luz": 6.0, "contorno": 0.7, "cor_contorno": Color(1.0, 0.4, 0.07)},
		"duro": {"cor_placa": Color(0.07, 0.065, 0.065), "cor_placa2": Color(0.32, 0.3, 0.28), "cor_garra": Color(0.08, 0.07, 0.08),
			"cor_garra2": Color(0.01, 0.01, 0.01), "espelho_garra": 0.8, "calor": 3.0, "contorno": 0.7, "cor_contorno": Color(1.0, 0.4, 0.07)},
		"olho": {"cor_iris": Color(1.0, 0.6, 0.1), "cor_iris2": Color(0.6, 0.1, 0.0), "pupila": 0.25, "iris": 0.7, "brilho_iris": 2.0},
		"rocha": {"cor_a": Color(0.17, 0.15, 0.14), "cor_b": Color(0.045, 0.04, 0.035), "calor": 3.0, "magma": 1.0, "contorno": 0.7, "cor_contorno": Color(1.0, 0.4, 0.07)},
	},
	# ------------------------------------------------------------ GLACIALIS
	"geadeiro": {
		"pele": {"cor_dorso": Color(0.1, 0.08, 0.07), "cor_flanco": Color(0.16, 0.12, 0.1), "cor_ventre": Color(0.3, 0.24, 0.2),
			"cor_padrao": Color(0.06, 0.05, 0.05), "cor_palpebra": Color(0.12, 0.09, 0.08), "cor_boca": Color(0.3, 0.12, 0.16),
			"padrao": 0, "freq_padrao": 1.1, "forca_padrao": 0.3, "escama": 14.0, "geada": 0.7, "rugos": 0.78, "var_rug": 0.2,
			"cor_pelo": Color(0.8, 0.72, 0.6), "cor_pelo2": Color(0.24, 0.16, 0.11), "cor_pelo3": Color(0.46, 0.3, 0.19),
			"pelo": 1.0, "fios": 75.0, "eixo_pelo": Vector3(0.0, -0.9, 1.0), "contorno": 0.38, "cor_contorno": Color(1.0, 0.9, 0.75)},
		"duro": {"cor_garra": Color(0.36, 0.31, 0.27), "cor_garra2": Color(0.06, 0.05, 0.045), "cor_cristal_fundo": Color(0.02, 0.1, 0.28),
			"cor_cristal": Color(0.3, 0.72, 1.0), "cor_cristal_borda": Color(0.85, 0.97, 1.0), "cristal_brilho": 0.55, "escala_fratura": 5.0,
			"contorno": 0.45, "cor_contorno": Color(1.0, 0.9, 0.75)},
		"olho": {"cor_iris": Color(0.95, 0.65, 0.25), "cor_iris2": Color(0.45, 0.18, 0.04), "pupila": 0.3, "horizontal": 1.0, "iris": 0.78, "brilho_iris": 0.6},
	},
	"nevasco": {
		"pele": {"cor_dorso": Color(0.14, 0.17, 0.25), "cor_flanco": Color(0.38, 0.43, 0.54), "cor_ventre": Color(0.8, 0.83, 0.88),
			"cor_padrao": Color(0.15, 0.75, 1.0), "cor_palpebra": Color(0.12, 0.14, 0.2), "cor_boca": Color(0.25, 0.08, 0.18),
			"padrao": 2, "freq_padrao": 3.4, "forca_padrao": 0.66, "brilho_padrao": 0.5, "eixo_padrao": Vector3(0.15, 0.0, 1.0),
			"ventre_ini": 0.3, "ventre_fim": 0.45, "espelho": 0.0, "rugos": 0.76, "var_rug": 0.3, "relevo": 1.7,
			"pelo_curto": 1.0, "sss": 0.35, "eixo_pelo": Vector3(0.0, -0.25, 1.0),
			"escama": 30.0, "geada": 0.6, "cor_pelo": Color(0.96, 0.97, 1.0), "cor_pelo2": Color(0.4, 0.46, 0.6),
			"cor_pelo3": Color(0.62, 0.68, 0.8), "fios": 55.0, "contorno": 0.5, "cor_contorno": Color(0.7, 0.95, 1.0)},
		"duro": {"cor_garra": Color(0.92, 0.93, 0.95), "cor_garra2": Color(0.2, 0.22, 0.28), "cor_cristal_fundo": Color(0.0, 0.08, 0.3),
			"cor_cristal": Color(0.25, 0.8, 1.0), "cor_cristal_borda": Color(0.9, 1.0, 1.0), "cristal_brilho": 0.9, "escala_fratura": 9.0},
		"olho": {"cor_iris": Color(0.3, 0.95, 1.0), "cor_iris2": Color(0.0, 0.25, 0.55), "pupila": 0.36, "fenda": 1.0, "iris": 0.85, "brilho_iris": 1.6},
	},
	"floco": {
		"pele": {"cor_dorso": Color(0.36, 0.18, 0.08), "cor_flanco": Color(0.58, 0.32, 0.14), "cor_ventre": Color(0.9, 0.84, 0.72),
			"cor_padrao": Color(0.16, 0.07, 0.04), "cor_palpebra": Color(0.2, 0.1, 0.06), "cor_boca": Color(0.3, 0.1, 0.12),
			"padrao": 3, "freq_padrao": 9.0, "forca_padrao": 0.6, "escama": 30.0, "relevo": 0.6, "geada": 0.3,
			"cor_pelo": Color(0.98, 0.86, 0.66), "cor_pelo2": Color(0.4, 0.19, 0.08), "cor_pelo3": Color(0.7, 0.4, 0.15),
			"fios": 110.0, "pelo_curto": 0.8, "contorno": 0.75, "cor_contorno": Color(1.0, 0.85, 0.6)},
		"duro": {"cor_garra": Color(0.3, 0.25, 0.22), "cor_garra2": Color(0.05, 0.04, 0.04), "cor_cristal_fundo": Color(0.0, 0.12, 0.35),
			"cor_cristal": Color(0.35, 0.85, 1.0), "cor_cristal_borda": Color(0.92, 1.0, 1.0), "cristal_brilho": 1.3, "escala_fratura": 20.0,
			"contorno": 0.6, "cor_contorno": Color(1.0, 0.85, 0.6)},
		"olho": {"cor_iris": Color(0.12, 0.1, 0.08), "cor_iris2": Color(0.02, 0.02, 0.02), "pupila": 0.55, "iris": 0.9, "brilho_iris": 0.4},
		"membrana": {"cor_base": Color(0.75, 0.36, 0.14), "cor_borda": Color(1.0, 0.78, 0.5), "cor_raio": Color(0.4, 0.16, 0.06),
			"translucidez": 1.5, "recorte": 0.05},
	},
	"asavidro": {
		"pele": {"cor_dorso": Color(0.08, 0.12, 0.26), "cor_flanco": Color(0.2, 0.32, 0.58), "cor_ventre": Color(0.8, 0.88, 0.96),
			"cor_padrao": Color(0.55, 0.85, 1.0), "cor_palpebra": Color(0.1, 0.14, 0.26), "padrao": 0, "freq_padrao": 6.0,
			"forca_padrao": 0.5, "brilho_padrao": 0.6, "escama": 40.0, "cor_pelo": Color(0.92, 0.96, 1.0), "cor_pelo2": Color(0.35, 0.48, 0.72),
			"fios": 160.0, "contorno": 0.5, "cor_contorno": Color(0.8, 0.95, 1.0)},
		"duro": {"cor_garra": Color(0.2, 0.2, 0.25), "cor_garra2": Color(0.03, 0.03, 0.05), "cor_cristal_fundo": Color(0.0, 0.1, 0.32),
			"cor_cristal": Color(0.4, 0.85, 1.0), "cor_cristal_borda": Color(0.95, 1.0, 1.0), "cristal_brilho": 1.1, "escala_fratura": 24.0},
		"olho": {"cor_iris": Color(1.0, 0.85, 0.35), "cor_iris2": Color(0.7, 0.35, 0.02), "pupila": 0.34, "iris": 0.8, "brilho_iris": 0.8},
		"membrana": {"cor_base": Color(0.2, 0.45, 0.8), "cor_borda": Color(0.75, 0.93, 1.0), "cor_raio": Color(0.9, 0.97, 1.0),
			"irisar": 1.0, "translucidez": 1.4, "brilho": 0.3, "recorte": 0.1, "cor_iris": Color(0.5, 0.4, 1.0)},
	},
	"glaciaro": {
		"pele": {"cor_dorso": Color(0.16, 0.12, 0.1), "cor_flanco": Color(0.27, 0.2, 0.16), "cor_ventre": Color(0.42, 0.34, 0.28),
			"cor_padrao": Color(0.1, 0.08, 0.07), "cor_palpebra": Color(0.16, 0.12, 0.1), "cor_boca": Color(0.3, 0.1, 0.12),
			"padrao": 1, "freq_padrao": 0.3, "forca_padrao": 0.35, "cor_padrao2": Color(0.14, 0.1, 0.08), "escama": 1.5, "relevo": 1.4,
			"rugos": 0.8, "var_rug": 0.2, "geada": 0.6, "cor_pelo": Color(0.78, 0.66, 0.52), "cor_pelo2": Color(0.24, 0.15, 0.1),
			"cor_pelo3": Color(0.5, 0.33, 0.2), "fios": 16.0, "eixo_pelo": Vector3(0.0, -1.0, 0.6),
			"contorno": 0.6, "cor_contorno": Color(1.0, 0.86, 0.66)},
		"duro": {"cor_garra": Color(0.5, 0.56, 0.62), "cor_garra2": Color(0.08, 0.09, 0.11), "cor_cristal_fundo": Color(0.0, 0.08, 0.26),
			"cor_cristal": Color(0.32, 0.75, 1.0), "cor_cristal_borda": Color(0.88, 0.98, 1.0), "cristal_brilho": 0.75, "escala_fratura": 1.3,
			"contorno": 0.5, "cor_contorno": Color(1.0, 0.86, 0.66)},
		"olho": {"cor_iris": Color(1.0, 0.72, 0.25), "cor_iris2": Color(0.5, 0.18, 0.02), "pupila": 0.24, "iris": 0.72, "brilho_iris": 1.6},
		"rocha": {"magma": 0.0, "cor_a": Color(0.5, 0.56, 0.64), "cor_b": Color(0.2, 0.24, 0.3), "neve_topo": 1.0,
			"cor_gelo": Color(0.5, 0.82, 1.0), "cor_gelo_fundo": Color(0.03, 0.14, 0.34), "contorno": 0.35, "cor_contorno": Color(0.85, 0.97, 1.0)},
	},
}

static func material(esp: String, campo: String) -> Material:
	var chave := esp + "|" + campo
	if _mats.has(chave):
		return _mats[chave]
	var pal: Dictionary = PALETA.get(esp, {})
	var params: Dictionary = pal.get(campo, {})
	var sh := campo if campo in ["pele", "duro", "olho", "membrana", "rocha"] else "pele"
	var m := ShaderMaterial.new()
	m.shader = _shader(sh)
	for k in params:
		m.set_shader_parameter(k, params[k])
	_mats[chave] = m
	return m


# =============================================================================
#  MONTAGEM
# =============================================================================
## Bicho montado: Skeleton3D próprio + a malha com pele compartilhada.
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
	var rig := RigFG.new()
	rig.iniciar(esp, raiz, sk, mi, d)
	raiz.set_meta("rig", rig)
	match esp:
		"cratero":
			_fumarolas(sk, rig)
	return raiz


## O vulcão nas costas do cratero fumega: colunas de cinza e brasas saindo
## da cratera e das chaminés (presas ao osso do tronco; a fumaça fica no mundo).
static func _fumarolas(sk: Skeleton3D, rig: RigFG) -> void:
	var ba := BoneAttachment3D.new()
	ba.bone_name = "cratero_tronco"
	sk.add_child(ba)
	var base := rig.ponto_repouso("tronco")
	for item: Array in [[Vector3(0, 19.2, 0), 1.0], [Vector3(2.65, 16.6, -4.5), 0.45], [Vector3(-2.95, 15.8, 5.3), 0.5]]:
		var f: float = item[1]
		var fum := _particulas(Color(0.11, 0.08, 0.075, 0.8), int(34 * f) + 8, 9.0, Vector3(0, 7.0, 0), Vector3(1.6, 0.6, 0),
			2.2 * f + 1.2, 9.0 * f + 3.0, false, 1.4 * f)
		fum.position = (item[0] as Vector3) - base
		ba.add_child(fum)
		var br := _fagulhas(int(26 * f) + 8, 1.0 * f)
		br.position = (item[0] as Vector3) - base
		ba.add_child(br)


## Fagulhas de verdade: riscos finos esticados na direção do voo (quad
## alinhado à velocidade e virado para a câmera), branco-amarelo que esfria
## para laranja e some; sobem rápido, perdem força e caem em arco.
static func _fagulhas(qtd: int, raio: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = raio
	pm.direction = Vector3.UP
	pm.spread = 28.0
	pm.initial_velocity_min = 9.0
	pm.initial_velocity_max = 17.0
	pm.gravity = Vector3(0.6, -9.0, 0.0)
	pm.damping_min = 0.4
	pm.damping_max = 1.2
	pm.particle_flag_align_y = true
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.95, 0.75, 1.0))
	g.set_color(1, Color(0.6, 0.08, 0.0, 0.0))
	g.add_point(0.25, Color(1.0, 0.7, 0.25, 1.0))
	g.add_point(0.65, Color(1.0, 0.32, 0.04, 0.8))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var cv := Curve.new()
	cv.add_point(Vector2(0, 1.0))
	cv.add_point(Vector2(1, 0.25))
	var ct := CurveTexture.new()
	ct.curve = cv
	pm.scale_curve = ct
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.045, 0.42)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(2.4, 1.8, 1.2, 1.0)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.albedo_texture = Efeitos.textura_suave()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(int(qtd * Game.densidade()), 4)
	p.lifetime = 2.2
	p.randomness = 0.6
	p.preprocess = 2.0
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-20, -10, -20), Vector3(40, 40, 40))
	return p


## Partículas simples (cinza/fumaça ou brasas aditivas) em coordenadas do mundo.
static func _particulas(cor: Color, qtd: int, vida: float, vel: Vector3, grav: Vector3, t0: float, t1: float,
		aditivo: bool, raio: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = raio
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
	g.add_point(0.12, cor)
	g.add_point(0.7, Color(cor.r * 0.8, cor.g * 0.8, cor.b * 0.8, cor.a * 0.6))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var cv := Curve.new()
	if aditivo:     # brasa: nasce grande e apaga encolhendo
		cv.add_point(Vector2(0, 1.0))
		cv.add_point(Vector2(1, 0.15))
	else:           # fumaça: nasce pequena e abre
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
		m.albedo_color = Color(2.2, 1.6, 1.1, 1.0)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = Efeitos.textura_suave()
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(int(qtd * Game.densidade()), 4)
	p.lifetime = vida
	p.preprocess = vida * 0.5
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 140, 120))
	return p


static func criar(tipo: String) -> Node3D:
	if not tipo.begins_with("fauna_"):
		return null
	var t := tipo.substr(6)
	if t.begins_with("aquecer"):
		# um de cada (pequeno) para compilar os shaders e a pele antes do jogo
		var lista: Array = GLACIALIS if t.ends_with("glacialis") else (IGNEA if t.ends_with("ignea") else IGNEA + GLACIALIS)
		var a := Node3D.new()
		var x := 0.0
		for e in lista:
			if not tem(str(e)):
				continue
			var b := montar(str(e), false)
			if b != null:
				b.scale = Vector3.ONE * 0.05
				b.position.x = x
				x += 1.0
				a.add_child(b)
		return a if a.get_child_count() > 0 else null
	var anim := t.ends_with("_anim")
	var esp := t.trim_suffix("_anim")
	var no := montar(esp, true)
	if no == null:
		return null
	if anim:
		var av := ModelosFauna.AnimVitrine.new()
		av.rig = no.get_meta("rig")
		no.add_child(av)
	return no


# =============================================================================
#  RIG: a animação de Verdânia com as configurações e os extras destas espécies
# =============================================================================
## Configuração por espécie (mesmo formato de ModelosFauna.CFG). Extras:
## "laterais": [osso_d, osso_e] mandíbulas que abrem para os lados;
## "bolsa": osso que pulsa (bolsa térmica); "juba": osso das agulhas que se
## arrepiam no alerta; "dorso": osso de crista dorsal que se ergue no alerta.
const CFG := {
	"crostudo": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "", 0.5, 0.0], ["coxa_fd", "canela_fd", "pe_fd", "", 0.75, 0.5],
			["coxa_te", "canela_te", "pe_te", "", 0.0, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "", 0.25, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3"], "olhos": ["d", "e"],
		"v_andar": 1.15, "v_correr": 4.6, "passo": 1.9, "passo_correr": 3.6, "erguer": 0.33, "apoio": [0.68, 0.44],
		"balanco": 0.07, "boca_max": 0.5, "pastar": [-0.42, -0.32, -0.25], "empinar": 0.4,
	},
	"ticao": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "dedos_td", 0.5, 0.0], ["coxa_fd", "canela_fd", "pe_fd", "dedos_fd", 0.75, 0.5],
			["coxa_te", "canela_te", "pe_te", "dedos_te", 0.0, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "dedos_fe", 0.25, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4", "cauda5"], "olhos": ["d", "e"],
		"laterais": ["mand_d", "mand_e"], "dorso": "crista",
		"v_andar": 1.6, "v_correr": 8.5, "passo": 1.25, "passo_correr": 3.3, "erguer": 0.2, "apoio": [0.62, 0.36],
		"balanco": 0.04, "boca_max": 0.5, "pastar": [-0.35, -0.3, -0.2], "empinar": 0.3,
	},
	"brasinha": {
		"tipo": "saltador",
		"pernas": [["coxa_d", "canela_d", "pe_d", "dedos_d", 0.0, 0.0], ["coxa_e", "canela_e", "pe_e", "dedos_e", 0.0, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0"], "cabeca": "cabeca", "mandibula": "mandibula", "crista": "crista",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4"], "olhos": ["d", "e"],
		"bracos": [["braco_d", "antebraco_d", "mao_d"], ["braco_e", "antebraco_e", "mao_e"]], "bolsa": "bolsa",
		"v_andar": 1.4, "v_correr": 4.6, "passo": 0.7, "passo_correr": 1.5, "apoio": [0.45, 0.4],
		"salto": 0.26, "boca_max": 0.45, "pastar": [-0.4, -0.4], "empinar": 0.3,
	},
	"velabrasa": {
		"tipo": "voador",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula", "corpo": ["quadril", "tronco", "ombro"],
		"barriga": "barriga", "cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4"], "olhos": ["d", "e"],
		"asas": [["asa_d", 1.0, 0.0, 1.0], ["asa_e", -1.0, 0.0, 1.0]],
		"pes": [["coxa_d", "canela_d", "pe_d"], ["coxa_e", "canela_e", "pe_e"]],
		"boca_max": 0.5, "pastar": [], "v_andar": 6.0, "v_correr": 14.0,
	},
	"cratero": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "", 0.5, 0.0], ["coxa_fd", "canela_fd", "pe_fd", "", 0.75, 0.5],
			["coxa_te", "canela_te", "pe_te", "", 0.0, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "", 0.25, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2"], "olhos": ["d", "e"],
		"v_andar": 1.4, "v_correr": 2.6, "passo": 5.6, "passo_correr": 6.8, "erguer": 1.3, "apoio": [0.72, 0.62],
		"balanco": 0.26, "boca_max": 0.4, "pastar": [-0.2, -0.15], "empinar": 0.0,
	},
	"geadeiro": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "", 0.5, 0.5], ["coxa_md", "canela_md", "pe_md", "", 0.83, 0.0],
			["coxa_fd", "canela_fd", "pe_fd", "", 0.17, 0.5], ["coxa_te", "canela_te", "pe_te", "", 0.0, 0.0],
			["coxa_me", "canela_me", "pe_me", "", 0.33, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "", 0.67, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2"], "olhos": ["d", "e"],
		"v_andar": 1.3, "v_correr": 5.0, "passo": 1.7, "passo_correr": 3.4, "erguer": 0.3, "apoio": [0.7, 0.45],
		"balanco": 0.06, "boca_max": 0.4, "pastar": [-0.45, -0.35, -0.25], "empinar": 0.25,
	},
	"nevasco": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "dedos_td", 0.5, 0.0], ["coxa_fd", "canela_fd", "pe_fd", "dedos_fd", 0.75, 0.5],
			["coxa_te", "canela_te", "pe_te", "dedos_te", 0.0, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "dedos_fe", 0.25, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4", "cauda5"], "olhos": ["d", "e", "d2", "e2"],
		"juba": "juba",
		"v_andar": 1.7, "v_correr": 9.5, "passo": 1.4, "passo_correr": 3.6, "erguer": 0.22, "apoio": [0.62, 0.36],
		"balanco": 0.04, "boca_max": 0.55, "pastar": [-0.35, -0.3, -0.2], "empinar": 0.32,
	},
	"floco": {
		"tipo": "saltador",
		"pernas": [["coxa_d", "canela_d", "pe_d", "dedos_d", 0.0, 0.0], ["coxa_e", "canela_e", "pe_e", "dedos_e", 0.0, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3"], "olhos": ["d", "e"], "orelhas": ["orelha_d", "orelha_e"],
		"bracos": [["braco_d", "antebraco_d", "mao_d"], ["braco_e", "antebraco_e", "mao_e"]],
		"v_andar": 1.4, "v_correr": 5.0, "passo": 0.65, "passo_correr": 1.5, "apoio": [0.45, 0.4],
		"salto": 0.3, "boca_max": 0.4, "pastar": [-0.4, -0.4], "empinar": 0.3,
	},
	"asavidro": {
		"tipo": "voador",
		"pescoco": ["pescoco0", "pescoco1"], "cabeca": "cabeca", "mandibula": "mandibula", "corpo": ["quadril", "tronco", "ombro"],
		"barriga": "barriga", "cauda": ["cauda0", "cauda1", "cauda2", "cauda3", "cauda4"], "olhos": ["d", "e"],
		"asas": [["asa_d", 1.0, 0.0, 1.0], ["asa_e", -1.0, 0.0, 1.0]],
		"pes": [["coxa_d", "canela_d", "pe_d"], ["coxa_e", "canela_e", "pe_e"]],
		"boca_max": 0.5, "pastar": [], "v_andar": 7.0, "v_correr": 16.0,
	},
	"glaciaro": {
		"tipo": "andador",
		"pernas": [["coxa_td", "canela_td", "pe_td", "", 0.5, 0.0], ["coxa_fd", "canela_fd", "pe_fd", "", 0.75, 0.5],
			["coxa_te", "canela_te", "pe_te", "", 0.0, 0.5], ["coxa_fe", "canela_fe", "pe_fe", "", 0.25, 0.0]],
		"corpo": ["quadril", "tronco", "ombro"], "barriga": "barriga",
		"pescoco": ["pescoco0", "pescoco1", "pescoco2", "pescoco3"], "cabeca": "cabeca", "mandibula": "mandibula",
		"cauda": ["cauda0", "cauda1", "cauda2", "cauda3"], "olhos": ["d", "e"],
		"v_andar": 1.5, "v_correr": 2.6, "passo": 5.6, "passo_correr": 6.8, "erguer": 1.3, "apoio": [0.72, 0.62],
		"balanco": 0.22, "boca_max": 0.35, "pastar": [-0.16, -0.12, -0.06, 0.0, 0.05], "empinar": 0.0,
	},
}


class RigFG extends ModelosFauna.Rig:
	var i_laterais: PackedInt32Array = PackedInt32Array()
	var i_bolsa := -1
	var i_juba := -1
	var i_dorso := -1

	## O mesmo iniciar de ModelosFauna.Rig, lendo a configuração daqui.
	func iniciar(e: String, raiz: Node3D, s: Skeleton3D, mi: MeshInstance3D, d: Dictionary) -> void:
		esp = e
		no = raiz
		sk = s
		malha = mi
		cfg = ModelosFaunaFogoGelo.CFG.get(e, {})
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
		# extras destas espécies
		for nm in cfg.get("laterais", []):
			i_laterais.append(_i(nm))
		i_bolsa = _i(cfg.get("bolsa", ""))
		i_juba = _i(cfg.get("juba", ""))
		i_dorso = _i(cfg.get("dorso", ""))

	func atualizar(dt: float) -> void:
		super(dt)
		# mandíbulas laterais: abrem para os lados com a boca (e no susto)
		var ab := maxf(boca, susto * 0.6)
		for j in i_laterais.size():
			var b := i_laterais[j]
			if b < 0:
				continue
			var lado := 1.0 if j == 0 else -1.0
			sk.set_bone_pose_rotation(b, rq[b] * Quaternion(Vector3.UP, -lado * ab * 0.55) * Quaternion(Vector3.FORWARD, lado * ab * 0.25))
		# bolsa térmica: incha e murcha com a respiração; no susto, estufa
		if i_bolsa >= 0:
			var r := sin(t * 3.1 + _semente) * (1.0 - morte)
			var e := 1.0 + 0.07 * r + _alerta * 0.12 - morte * 0.25
			sk.set_bone_pose_scale(i_bolsa, Vector3(e, e * (1.0 + 0.03 * r), e))
		# juba de agulhas / crista dorsal: deitada em paz, arrepiada no alerta
		for b in [i_juba, i_dorso]:
			if b >= 0:
				var arrepio := maxf(_alerta, empinar)
				sk.set_bone_pose_rotation(b, rq[b] * Quaternion(Vector3.RIGHT, lerpf(0.18, -0.12, arrepio) + sin(t * 3.0 + _semente) * 0.02 * arrepio))

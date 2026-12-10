class_name ModelosFaunaFerrum
extends RefCounted
## =============================================================================
##  GALÁXIA X — FAUNA DE FERRUM: as máquinas que vivem soltas na Cidade do
##  Grande Soldador (scripts/fase_cidade.gd), com esqueleto e peças rígidas.
##
##  As malhas vêm de modelos3d/fauna_ferrum.glb, geradas por
##  ferramentas/esculpir/fauna_ferrum.py (SDF por osso, dual contouring,
##  oclusão gravada amostrando o bicho inteiro). Cada espécie tem a árvore de
##  ossos "<espécie>_<osso>" e UMA malha de UMA superfície presa rígida aos
##  ossos (máquina não dobra: as juntas giram em pinos). Um material só por
##  espécie (shader MAQUINA): a marca do material vem em UV2.y.
##
##  Espécies (todas originais):
##    chispim     pássaro de sucata com a brasa acesa dentro do casco; vive em
##                bando (MultiMesh: as asas batem no próprio shader)
##    ferrolho    catador de seis patas magnéticas; fecha a viseira e encolhe
##                as patas sob o casco quando a nave passa baixo
##    escumeiro   patinador do lago de metal derretido, rema com as pernas do
##                meio em arrancadas
##    vigia       drone de propaganda do império com holofote no cardã
##    guindarrao  o colosso: pórtico de estiva selvagem de seis pernas
##
##  criar("fauna_<espécie>") devolve o Node3D do bicho (meta "rig" = Rig);
##  "fauna_<espécie>_anim" já vem animado para a vitrine (--vel=M/S e
##  --pose=fechar|boca|catar|morte|alerta); "fauna_bando" monta um bando de
##  chispins em MultiMesh (vitrine); "fauna_aquecer_ferrum" monta um de cada,
##  minúsculo, para compilar os shaders. null se o .glb faltar.
##
##  Shader MAQUINA: chapas com costuras e rebites (projeção pelo eixo
##  dominante da normal de repouso), tinta da espécie desbotada com ferrugem
##  escorrendo e desgaste nas quinas (convexidade gravada), aço grafite,
##  cromo, cobre com azinhavre nos vincos, zebrado, borracha, cerâmica
##  refratária que esquenta embaixo, vidro com luz por trás, lâmpadas e brasa.
##  Uniformes por instância: golpe (clarão do tiro), brilho (luzes: piscam
##  no curto-circuito e apagam na morte), queimado (carcaça), calor (brasa).
## =============================================================================

const GLB := "res://modelos3d/fauna_ferrum.glb"
const ESPECIES := ["chispim", "ferrolho", "escumeiro", "vigia", "guindarrao"]

static var _dados: Dictionary = {}
static var _lido := false
static var _mats: Dictionary = {}
static var _shaders: Dictionary = {}
static var _malha_bando: ArrayMesh = null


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
			(d["pais"] as Array).append(int(novo.get(sk.get_bone_parent(i), -1)))
			(d["rest"] as Array).append(sk.get_bone_rest(i))
		_dados[esp] = d
	raiz.free()
	return _dados


static func tem_glb() -> bool:
	return dados().has("ferrolho")


static func tem(esp: String) -> bool:
	return dados().has(esp)


# =============================================================================
#  SHADER
# =============================================================================
## Marcas (UV2.y = marca + 20 x parte; ordem = MARCAS de fauna_ferrum.py):
## 0 tinta, 1 aço, 2 cromo, 3 luz, 4 brasa, 5 zebra, 6 borracha, 7 cobre,
## 8 cerâmica, 9 vidro, 10 tinta2, 11 tinta3, 12 pisca.
## COLOR: R oclusão, G convexidade. UV = (x, y) e UV2.x = z de repouso.
const MAQUINA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_tinta : source_color = vec3(0.6, 0.42, 0.08);
uniform vec3 cor_tinta2 : source_color = vec3(0.18, 0.2, 0.22);
uniform vec3 cor_tinta3 : source_color = vec3(0.42, 0.12, 0.06);
uniform vec3 cor_luz : source_color = vec3(1.0, 0.9, 0.7);
uniform float energia_luz = 5.0;
uniform vec3 cor_brasa : source_color = vec3(1.0, 0.45, 0.1);
uniform float energia_brasa = 4.0;
uniform vec3 cor_vidro : source_color = vec3(1.0, 0.72, 0.38);
uniform float energia_vidro = 1.6;
uniform float ferrugem = 0.35;
uniform float sujeira = 0.5;
uniform float painel = 1.0;
uniform float rebite = 0.02;
uniform float desbotar = 0.25;
uniform float aro = 0.0;
uniform vec3 cor_aro : source_color = vec3(1.0, 0.6, 0.3);
#INSTANCIA
#RUIDO
varying vec3 p_rep;
varying flat float v_marca;
#VARYINGS
void vertex() {
	p_rep = vec3(UV.x, UV.y, UV2.x);
	float pt = floor(UV2.y / 20.0 + 0.02);
	v_marca = UV2.y - pt * 20.0;
#VERTICE
}
void fragment() {
#LER
	float ao = COLOR.r;
	float conv = COLOR.g;
	float marca = v_marca;
	vec3 p = p_rep;
	// normal geométrica no repouso: escolhe o plano das chapas
	vec3 nr = cross(dFdx(p_rep), dFdy(p_rep));
	nr = length(nr) > 1e-12 ? normalize(nr) : vec3(0.0, 1.0, 0.0);
	vec3 an = abs(nr);
	vec2 uvp = an.x > an.y && an.x > an.z ? p.zy : (an.y > an.z ? p.xz : p.xy);
	float dist = length(VERTEX);
	// --- costuras das chapas e fileiras de rebites
	vec2 cel = uvp / painel;
	vec2 f = fract(cel);
	vec2 idc = floor(cel);
	vec2 db = min(f, 1.0 - f) * painel;
	float borda = min(db.x, db.y);
	float fw = max(length(fwidth(uvp)), 1e-4);
	float nit = 1.0 - smoothstep(0.02, 0.12, fw / painel * 4.0);
	float costura = (1.0 - smoothstep(0.0, max(painel * 0.014, fw * 1.4), borda - painel * 0.006)) * nit;
	float sr = rebite * 4.0;
	vec2 pr = vec2(db.x - rebite * 2.2, mod(uvp.y, sr) - sr * 0.5);
	vec2 pr2 = vec2(db.y - rebite * 2.2, mod(uvp.x, sr) - sr * 0.5);
	float rb = 1.0 - smoothstep(rebite * 0.55, rebite, min(length(pr), length(pr2)));
	rb *= nit * step(0.5, fract(sin(dot(idc, vec2(12.9898, 78.233))) * 43758.5453) + 0.35);
	float hpan = hash13(vec3(idc, floor(marca)));
	// relevo: costura afunda, rebite sobe
	float h = -costura * 0.5 + rb * 0.6;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	vec3 nb = normalize(abs(det) * NORMAL - grad * 0.004 * nit / max(rebite, 0.004) * 0.02);
	NORMAL = normalize(mix(NORMAL, nb, step(1e-12, abs(det))));
	// --- ruídos de desgaste
	float n1 = fbm3(p * 1.3, 3);
	float n2 = ruido3(p * 6.0);
	float escorre = fbm3(vec3(p.x * 4.0, p.y * 0.45, p.z * 4.0), 3);
	float suj = (1.0 - ao) * sujeira;
	vec3 alb = vec3(0.1);
	float met = 0.5;
	float rug = 0.5;
	vec3 emi = vec3(0.0);
	float ferr = 0.0;
	if (marca < 0.5 || (marca > 9.5 && marca < 11.5)) {
		// chapa pintada
		vec3 tinta = marca < 0.5 ? cor_tinta : (marca < 10.5 ? cor_tinta2 : cor_tinta3);
		tinta *= 0.9 + 0.2 * hpan;
		tinta = mix(tinta, tinta * vec3(1.06, 1.0, 0.92) + 0.03, desbotar * smoothstep(0.35, 0.7, n1));
		tinta = mix(tinta, tinta.gbr * 0.9 + tinta * 0.1, tom * 0.35);
		ferr = smoothstep(0.48, 0.78, n1 * 0.7 + escorre * 0.5 + suj * 0.6 + costura * 0.4 - (1.0 - ferrugem) * 0.55);
		// lascas só nas quinas vivas e em manchas (a convexidade de domos
		// largos fica alta em toda a peça)
		float lasca = smoothstep(0.88, 0.99, conv + (n2 - 0.5) * 0.22) * smoothstep(0.38, 0.62, n1);
		alb = tinta;
		met = 0.06;
		rug = 0.6 + 0.22 * n2;
		alb = mix(alb, vec3(0.36, 0.36, 0.37), lasca);
		met = mix(met, 0.7, lasca);
		rug = mix(rug, 0.4, lasca);
	} else if (marca < 1.5) {
		alb = vec3(0.1, 0.104, 0.11) * (0.85 + 0.3 * hpan);
		met = 0.7;
		rug = 0.42 + 0.15 * n2;
		ferr = smoothstep(0.62, 0.85, n1 * 0.6 + escorre * 0.4 + suj * 0.5 - (1.0 - ferrugem) * 0.4) * 0.8;
		alb = mix(alb, vec3(0.34, 0.34, 0.35), smoothstep(0.85, 0.99, conv) * 0.6);
	} else if (marca < 2.5) {
		alb = vec3(0.78, 0.78, 0.8);
		met = 1.0;
		rug = 0.14 + 0.1 * n2;
	} else if (marca < 3.5) {
		// lente: brilho forte no meio, anel mais fraco
		alb = vec3(0.05);
		met = 0.2;
		rug = 0.1;
		float pisc = brilho;
		emi = cor_luz * energia_luz * pisc * (0.75 + 0.25 * n2);
	} else if (marca < 4.5) {
		float fl = 0.65 + 0.35 * ruido3(p * 3.0 + vec3(0.0, TIME * 1.7, TIME * 0.6));
		alb = vec3(0.06, 0.03, 0.02);
		met = 0.0;
		rug = 0.7;
		emi = cor_brasa * energia_brasa * fl * calor * (0.25 + 0.75 * brilho);
	} else if (marca < 5.5) {
		float s = fract((uvp.x + uvp.y) / (painel * 0.7));
		float w = fwidth((uvp.x + uvp.y) / (painel * 0.7)) * 1.5;
		float am = smoothstep(0.5 - w, 0.5 + w, s) * (1.0 - smoothstep(1.0 - w, 1.0, s));
		am = mix(am, 0.5, smoothstep(0.3, 0.6, w));
		alb = mix(vec3(0.03, 0.028, 0.025), vec3(0.78, 0.52, 0.04), am);
		met = 0.2;
		rug = 0.6;
		ferr = smoothstep(0.6, 0.85, n1 * 0.7 + escorre * 0.4 + suj * 0.5 - (1.0 - ferrugem) * 0.5);
		float lasca = smoothstep(0.88, 0.99, conv + (n2 - 0.5) * 0.2) * smoothstep(0.38, 0.62, n1);
		alb = mix(alb, vec3(0.4), lasca);
	} else if (marca < 6.5) {
		alb = vec3(0.028, 0.027, 0.026);
		met = 0.0;
		rug = 0.88;
	} else if (marca < 7.5) {
		alb = vec3(0.78, 0.44, 0.24);
		met = 1.0;
		rug = 0.3 + 0.15 * n2;
		float pat = smoothstep(0.45, 0.75, (1.0 - ao) * 0.8 + n1 * 0.5);
		alb = mix(alb, vec3(0.2, 0.42, 0.36), pat);
		met = mix(met, 0.1, pat);
		rug = mix(rug, 0.8, pat);
	} else if (marca < 8.5) {
		alb = vec3(0.74, 0.7, 0.62) * (0.85 + 0.2 * n1);
		met = 0.0;
		rug = 0.85;
		float q = smoothstep(0.45, -0.15, p.y);
		emi = cor_brasa * energia_brasa * 0.8 * q * calor;
		alb = mix(alb, vec3(0.2, 0.1, 0.05), q * 0.6);
	} else if (marca < 9.5) {
		alb = vec3(0.015, 0.016, 0.018);
		met = 0.4;
		rug = 0.08;
		float acesa = step(0.35, hpan);
		emi = cor_vidro * energia_vidro * acesa * (0.8 + 0.2 * sin(TIME * 7.0 + hpan * 40.0)) * brilho;
	} else {
		alb = vec3(0.1, 0.02, 0.02);
		met = 0.0;
		rug = 0.3;
		float on = step(0.5, fract(TIME * 0.7 + hash13(floor(p * 3.0)) ));
		emi = vec3(1.0, 0.08, 0.04) * 7.0 * on * brilho;
	}
	// ferrugem escorrendo (por cima da tinta e do aço)
	vec3 cor_ferr = mix(vec3(0.24, 0.085, 0.035), vec3(0.42, 0.18, 0.07), n2);
	alb = mix(alb, cor_ferr, ferr * 0.9);
	rug = mix(rug, 0.88, ferr);
	met = mix(met, 0.15, ferr);
	// sujeira e fuligem nos vincos; costura escura
	alb *= mix(1.0, 0.45 + 0.55 * ao, sujeira);
	alb *= 1.0 - costura * 0.45;
	alb = mix(alb, alb * 0.12, queimado);
	rug = mix(rug, 0.9, queimado);
	emi *= 1.0 - queimado * 0.92;
	ALBEDO = alb;
	METALLIC = met;
	ROUGHNESS = clamp(rug, 0.04, 1.0);
	AO = mix(1.0, ao, 0.85);
	AO_LIGHT_AFFECT = 0.4;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = emi + vec3(2.2, 1.9, 1.5) * golpe + cor_aro * aro * fres * (1.0 - queimado);
}
"""

## Instância de bicho (esqueleto): uniformes por instância.
const _INST_PELE := """
instance uniform float golpe = 0.0;
instance uniform float brilho = 1.0;
instance uniform float queimado = 0.0;
instance uniform float calor = 1.0;
instance uniform float tom = 0.0;
"""

## Bando (MultiMesh): INSTANCE_CUSTOM = (fase da batida, amplitude, golpe,
## brilho); as asas giram em volta dos ombros e a cauda balança.
const _INST_BANDO := """
uniform vec3 ombro_d = vec3(0.24, 0.1, -0.1);
uniform vec3 ombro_e = vec3(-0.24, 0.1, -0.1);
uniform vec3 base_cauda = vec3(0.0, 0.02, 0.5);
"""
const _VARY_BANDO := """
varying float v_golpe;
varying float v_brilho;
"""
const _VERT_BANDO := """
	vec4 ic = INSTANCE_CUSTOM;
	float w = ic.x * 6.2831853;
	// ic.y > 0: amplitude da batida; ic.y < 0: asas recolhidas (pousado)
	float amp = max(ic.y, 0.0);
	float dobra = clamp(-ic.y, 0.0, 1.0);
	// desce rápido e sobe devagar
	float ang = (sin(w) + 0.35 * sin(2.0 * w - 0.6) + 0.18) * amp;
	if (pt > 0.5 && pt < 2.5) {
		float s = pt < 1.5 ? 1.0 : -1.0;
		vec3 o = pt < 1.5 ? ombro_d : ombro_e;
		vec3 q = VERTEX - o;
		vec3 nq = NORMAL;
		// recolher: a asa gira para trás (eixo Y) e cai um pouco
		float ad = -s * dobra * 1.42;
		float cd = cos(ad);
		float sd = sin(ad);
		q = vec3(q.x * cd + q.z * sd, q.y, -q.x * sd + q.z * cd);
		nq = vec3(nq.x * cd + nq.z * sd, nq.y, -nq.x * sd + nq.z * cd);
		q.y -= dobra * abs(q.z) * 0.12;
		// a ponta da asa dobra um pouco atrás do ombro (batida mais viva)
		float dob = clamp((abs(q.x) - 0.9) / 0.9, 0.0, 1.0) * sin(w - 0.9) * amp * 0.45;
		float a = s * (ang + dob) - s * dobra * 0.12;
		float c = cos(a);
		float sn = sin(a);
		VERTEX = o + vec3(q.x * c - q.y * sn, q.x * sn + q.y * c, q.z);
		NORMAL = vec3(nq.x * c - nq.y * sn, nq.x * sn + nq.y * c, nq.z);
	} else if (pt > 2.5) {
		vec3 q = VERTEX - base_cauda;
		float a = sin(w + 1.2) * 0.12 * amp - dobra * 0.15;
		float c = cos(a);
		float sn = sin(a);
		VERTEX = base_cauda + vec3(q.x, q.y * c - q.z * sn, q.y * sn + q.z * c);
	}
	v_golpe = ic.z;
	v_brilho = ic.w;
"""
const _LER_PELE := ""
const _LER_BANDO := """
	float golpe = v_golpe;
	float brilho = clamp(v_brilho, 0.0, 1.0);
	float queimado = 1.0 - smoothstep(0.0, 0.3, v_brilho + 0.3);
	float calor = 1.0;
	float tom = 0.0;
"""


static func _shader(nome: String) -> Shader:
	if _shaders.has(nome):
		return _shaders[nome]
	var c := MAQUINA.replace("#RUIDO", Shaders.RUIDO)
	if nome == "bando":
		c = c.replace("#INSTANCIA", _INST_BANDO).replace("#VARYINGS", _VARY_BANDO).replace("#VERTICE", _VERT_BANDO).replace("#LER", _LER_BANDO)
	else:
		c = c.replace("#INSTANCIA", _INST_PELE).replace("#VARYINGS", "").replace("#VERTICE", "").replace("#LER", _LER_PELE)
	var s := Shader.new()
	s.code = c
	_shaders[nome] = s
	return s


## Cores e acabamento de cada espécie (parâmetros do shader MAQUINA).
const PALETA := {
	"chispim": {"cor_tinta": Color(0.2, 0.46, 0.42), "cor_tinta2": Color(0.55, 0.3, 0.15), "cor_tinta3": Color(0.1, 0.1, 0.11),
		"cor_luz": Color(0.45, 0.95, 1.0), "energia_luz": 9.0, "cor_brasa": Color(1.0, 0.55, 0.14), "energia_brasa": 9.0,
		"ferrugem": 0.3, "sujeira": 0.45, "painel": 0.32, "rebite": 0.012, "desbotar": 0.2, "aro": 0.5, "cor_aro": Color(1.0, 0.62, 0.32)},
	"ferrolho": {"cor_tinta": Color(0.14, 0.33, 0.42), "cor_tinta2": Color(0.15, 0.15, 0.16), "cor_tinta3": Color(0.48, 0.14, 0.06),
		"cor_luz": Color(0.35, 1.0, 0.66), "energia_luz": 9.0, "cor_brasa": Color(1.0, 0.5, 0.12), "ferrugem": 0.42,
		"sujeira": 0.55, "painel": 0.62, "rebite": 0.02, "desbotar": 0.3, "aro": 0.38, "cor_aro": Color(1.0, 0.62, 0.32)},
	"escumeiro": {"cor_tinta": Color(0.1, 0.085, 0.075), "cor_tinta2": Color(0.36, 0.16, 0.08), "cor_tinta3": Color(0.2, 0.2, 0.2),
		"cor_luz": Color(0.3, 0.92, 1.0), "energia_luz": 8.0, "cor_brasa": Color(1.0, 0.42, 0.08), "energia_brasa": 6.0,
		"ferrugem": 0.2, "sujeira": 0.6, "painel": 0.7, "rebite": 0.03, "desbotar": 0.1},
	"vigia": {"cor_tinta": Color(0.4, 0.05, 0.035), "cor_tinta2": Color(0.06, 0.06, 0.065), "cor_tinta3": Color(0.3, 0.3, 0.3),
		"cor_luz": Color(1.0, 0.93, 0.78), "energia_luz": 5.5, "cor_brasa": Color(1.0, 0.38, 0.08), "energia_brasa": 5.0,
		"ferrugem": 0.12, "sujeira": 0.35, "painel": 0.45, "rebite": 0.016, "desbotar": 0.05, "aro": 0.3, "cor_aro": Color(1.0, 0.55, 0.3)},
	"guindarrao": {"cor_tinta": Color(0.62, 0.42, 0.07), "cor_tinta2": Color(0.15, 0.24, 0.34), "cor_tinta3": Color(0.44, 0.13, 0.06),
		"cor_luz": Color(1.0, 0.88, 0.66), "energia_luz": 16.0, "cor_brasa": Color(1.0, 0.45, 0.12), "energia_brasa": 6.0,
		"cor_vidro": Color(1.0, 0.7, 0.36), "energia_vidro": 4.0, "ferrugem": 0.55, "sujeira": 0.6, "painel": 2.2, "rebite": 0.07,
		"desbotar": 0.35, "aro": 0.28, "cor_aro": Color(1.0, 0.58, 0.28)},
}


static func material(esp: String) -> ShaderMaterial:
	if _mats.has(esp):
		return _mats[esp]
	var m := ShaderMaterial.new()
	m.shader = _shader("pele")
	for k in PALETA.get(esp, {}):
		m.set_shader_parameter(k, PALETA[esp][k])
	_mats[esp] = m
	return m


static func material_bando() -> ShaderMaterial:
	if _mats.has("_bando"):
		return _mats["_bando"]
	var m := ShaderMaterial.new()
	m.shader = _shader("bando")
	for k in PALETA["chispim"]:
		m.set_shader_parameter(k, PALETA["chispim"][k])
	var d: Dictionary = dados().get("chispim", {})
	if not d.is_empty():
		var nomes: Array = d["nomes"]
		var rests: Array = d["rest"]
		var gl := {}
		for i in nomes.size():
			var pi: int = (d["pais"] as Array)[i]
			var t: Transform3D = rests[i]
			gl[i] = t if pi < 0 else (gl[pi] as Transform3D) * t
		for i in nomes.size():
			var nome := str(nomes[i]).trim_prefix("chispim_")
			var o: Vector3 = (gl[i] as Transform3D).origin
			match nome:
				"asa_d":
					m.set_shader_parameter("ombro_d", o)
				"asa_e":
					m.set_shader_parameter("ombro_e", o)
				"cauda":
					m.set_shader_parameter("base_cauda", o)
	_mats["_bando"] = m
	return m


## Ajusta um parâmetro do material de todas as espécies (e do bando).
static func ajustar(param: String, valor: Variant) -> void:
	for e in ESPECIES:
		material(str(e)).set_shader_parameter(param, valor)
	material_bando().set_shader_parameter(param, valor)


## Malha do chispim sem pele (para o MultiMesh do bando).
static func malha_bando() -> ArrayMesh:
	if _malha_bando != null:
		return _malha_bando
	var d: Dictionary = dados().get("chispim", {})
	if d.is_empty():
		return null
	var orig: ArrayMesh = d["malha"]
	var arr := orig.surface_get_arrays(0)
	arr[Mesh.ARRAY_BONES] = null
	arr[Mesh.ARRAY_WEIGHTS] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, material_bando())
	_malha_bando = m
	return m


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
	mi.material_override = material(esp)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = mi.mesh.get_aabb().size.length() * 0.25
	var rig := Rig.new()
	rig.iniciar(esp, raiz, sk, mi, d)
	raiz.set_meta("rig", rig)
	return raiz


static func criar(tipo: String) -> Node3D:
	if not tipo.begins_with("fauna_") or not tem_glb():
		return null
	var t := tipo.substr(6)
	if t == "aquecer_ferrum":
		var a := Node3D.new()
		var x := 0.0
		for e in ESPECIES:
			var b := montar(str(e), false)
			if b != null:
				b.scale = Vector3.ONE * (0.002 if e == "guindarrao" else 0.04)
				b.position.x = x
				x += 0.5
				a.add_child(b)
		var bd := bando_vitrine(3)
		if bd != null:
			bd.scale = Vector3.ONE * 0.04
			bd.position.x = x
			a.add_child(bd)
		return a
	if t == "bando":
		return bando_vitrine(int(Game.args.get("qtd", "9")))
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


## Bando de chispins parado (vitrine e aquecimento): MultiMesh batendo as asas.
static func bando_vitrine(qtd: int) -> Node3D:
	var malha := malha_bando()
	if malha == null:
		return null
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = malha
	mm.instance_count = qtd
	for i in qtd:
		var a := TAU * float(i) / float(qtd)
		var tr := Transform3D(Basis(Vector3.UP, a * 0.5), Vector3(cos(a) * 3.5, sin(a * 2.0) * 0.6, sin(a) * 3.5))
		mm.set_instance_transform(i, tr)
		var amp := -1.0 if str(Game.args.get("pose", "")) == "pousado" else 0.6
		mm.set_instance_custom_data(i, Color(fmod(float(i) * 0.37, 1.0), amp, 0.0, 1.0))
	mmi.multimesh = mm
	var av := AnimBando.new()
	av.mm = mm
	mmi.add_child(av)
	return mmi


class AnimBando extends Node:
	var mm: MultiMesh
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		for i in mm.instance_count:
			var c := mm.get_instance_custom_data(i)
			c.r = fmod(c.r + delta * 2.6, 1.0)
			mm.set_instance_custom_data(i, c)


## Animação da vitrine: anda no lugar e olha para a câmera.
## --vel=M/S  --pose=fechar|boca|catar|morte|alerta|remar
class AnimVitrine extends Node:
	var rig: Rig
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		rig.vel = float(Game.args.get("vel", "0"))
		rig.correr = clampf((rig.vel - rig.v_andar) / maxf(rig.v_correr - rig.v_andar, 0.1), 0.0, 1.0)
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			rig.olhar_alvo = cam.global_position
			rig.olhar_quer = 1.0
			rig.mira = cam.global_position + Vector3(sin(_t) * 6.0, -4.0, 0.0)
			rig.mira_quer = 1.0
		rig.remar = 1.0
		match str(Game.args.get("pose", "")):
			"fechar":
				rig.fechar_quer = 1.0 if fmod(_t, 6.0) > 2.0 else 0.0
			"boca":
				rig.boca_quer = 0.5 + 0.5 * sin(_t * 1.5)
			"catar":
				rig.catar_quer = 1.0
			"morte":
				rig.morte = clampf((_t - 0.5) / 1.5, 0.0, 1.0)
			"alerta":
				rig.alerta = 1.0
		rig.atualizar(delta)


# =============================================================================
#  RIG: animação procedural de cada máquina
# =============================================================================
## pernas: [coxa, canela, pé, fase]; tipo: catador, patinador, drone, colosso, ave.
const CFG := {
	"ferrolho": {"tipo": "catador",
		"pernas": [["coxa_fd", "canela_fd", "pe_fd", 0.0], ["coxa_me", "canela_me", "pe_me", 0.0], ["coxa_td", "canela_td", "pe_td", 0.0],
			["coxa_fe", "canela_fe", "pe_fe", 0.5], ["coxa_md", "canela_md", "pe_md", 0.5], ["coxa_te", "canela_te", "pe_te", 0.5]],
		"v_andar": 1.3, "v_correr": 4.6, "passo": 1.0, "passo_correr": 1.7, "erguer": 0.42, "apoio": [0.56, 0.5]},
	"escumeiro": {"tipo": "patinador",
		"pernas": [["coxa_fd", "canela_fd", "pe_fd", 0.1], ["coxa_fe", "canela_fe", "pe_fe", 0.1],
			["coxa_md", "canela_md", "pe_md", 0.0], ["coxa_me", "canela_me", "pe_me", 0.0],
			["coxa_td", "canela_td", "pe_td", 0.05], ["coxa_te", "canela_te", "pe_te", 0.05]],
		"v_andar": 2.0, "v_correr": 7.0},
	"vigia": {"tipo": "drone", "v_andar": 3.0, "v_correr": 9.0},
	"chispim": {"tipo": "ave", "v_andar": 6.0, "v_correr": 14.0},
	"guindarrao": {"tipo": "colosso",
		"pernas": [["coxa_td", "canela_td", "pe_td", 0.0], ["coxa_md", "canela_md", "pe_md", 0.1667], ["coxa_fd", "canela_fd", "pe_fd", 0.3333],
			["coxa_te", "canela_te", "pe_te", 0.5], ["coxa_me", "canela_me", "pe_me", 0.6667], ["coxa_fe", "canela_fe", "pe_fe", 0.8333]],
		"v_andar": 1.6, "v_correr": 2.4, "passo": 9.0, "passo_correr": 10.0, "erguer": 3.2, "apoio": [0.8, 0.75]},
}


class Rig extends RefCounted:
	var esp := ""
	var tipo := "catador"
	var cfg: Dictionary = {}
	var no: Node3D
	var sk: Skeleton3D
	var malha: MeshInstance3D
	var n := 0
	var pai: PackedInt32Array = PackedInt32Array()
	var rest: Array[Transform3D] = []
	var grest: Array[Transform3D] = []
	var q: Array[Quaternion] = []
	var p: PackedVector3Array = PackedVector3Array()
	var o: Dictionary = {}
	var pernas: Array = []
	var v_andar := 1.5
	var v_correr := 5.0
	# --- estado escrito pelo comportamento
	var vel := 0.0
	var correr := 0.0
	var olhar_alvo := Vector3.ZERO
	var olhar_quer := 0.0
	var mira := Vector3.ZERO            # vigia: ponto iluminado pelo holofote (mundo)
	var mira_quer := 0.0
	var fechar_quer := 0.0              # ferrolho: fecha a viseira e encolhe
	var boca_quer := 0.0                # guindarrão: abre a garra
	var catar_quer := 0.0               # ferrolho: cata sucata com as pinças
	var remar := 0.0                    # escumeiro: força da remada
	var alerta := 0.0
	var morte := 0.0
	var chao: Callable                  # colosso: (x, z) do mundo -> y do chão
	var cargas: Array = [0.0, 0.0, 0.0] # colosso: queda de cada contêiner (m)
	var helices := 1.0                  # vigia: rotação dos rotores (0..1)
	# --- estado interno
	var t := 0.0
	var fase := 0.0
	var olhar := 0.0
	var fechar := 0.0
	var boca := 0.0
	var catar := 0.0
	var susto := 0.0
	var _yaw := 0.0
	var _pitch := 0.0
	var _myaw := 0.0
	var _mpitch := 0.0
	var _semente := 0.0
	var _acel := Vector3.ZERO
	var _pos_ant := Vector3.ZERO
	var _vel_ant := Vector3.ZERO
	var _hel := 0.0
	var _remada_ant := 0.0
	var remada_nova := false            # escumeiro: começou uma braçada (para o impulso)

	func iniciar(e: String, raiz: Node3D, s: Skeleton3D, mi: MeshInstance3D, d: Dictionary) -> void:
		esp = e
		no = raiz
		sk = s
		malha = mi
		cfg = CFG.get(e, {})
		tipo = str(cfg.get("tipo", "catador"))
		var nomes: Array = d["nomes"]
		n = nomes.size()
		pai.resize(n)
		p.resize(n)
		var rests: Array = d["rest"]
		for i in n:
			o[str(nomes[i]).trim_prefix(e + "_")] = i
			pai[i] = int((d["pais"] as Array)[i])
			var r: Transform3D = rests[i]
			rest.append(r)
			q.append(r.basis.get_rotation_quaternion())
			p[i] = r.origin
		for i in n:
			grest.append(rest[i] if pai[i] < 0 else grest[pai[i]] * rest[i])
		for pe in cfg.get("pernas", []):
			var c := _i(pe[0])
			var k := _i(pe[1])
			var a := _i(pe[2])
			if c < 0 or k < 0 or a < 0:
				continue
			var H := grest[c].origin
			var K := grest[k].origin
			var A := grest[a].origin
			var ha := (A - H).normalized()
			var dica := (K - H) - ha * (K - H).dot(ha)
			if dica.length() < 0.001:
				dica = Vector3.UP
			pernas.append({"c": c, "k": k, "a": a, "H": H, "K": K, "A": A, "C": Vector3(A.x, 0.0, A.z),
				"L1": (K - H).length(), "L2": (A - K).length(), "dica": dica.normalized(), "f": float(pe[3]),
				"lado": signf(A.x), "frente": A.z < -0.3 * absf(A.x) - 0.1, "tras": A.z > 0.3 * absf(A.x) + 0.1,
				"meio": absf(A.z) <= 0.3 * absf(A.x) + 0.1})
		v_andar = float(cfg.get("v_andar", 1.5))
		v_correr = float(cfg.get("v_correr", 5.0))
		_semente = randf() * 100.0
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

	func ponto_repouso(nome: String) -> Vector3:
		var i := _i(nome)
		return grest[i].origin if i >= 0 else Vector3.ZERO

	## Posição atual de um osso no espaço do modelo.
	func ponto(nome: String) -> Vector3:
		var i := _i(nome)
		return G(i).origin if i >= 0 else Vector3.ZERO

	func assustar(forca: float) -> void:
		susto = maxf(susto, forca)

	func atualizar(dt: float) -> void:
		t += dt
		olhar = lerpf(olhar, olhar_quer, 1.0 - exp(-3.0 * dt))
		fechar = move_toward(fechar, fechar_quer, dt * (2.6 if fechar_quer > fechar else 1.1))
		boca = lerpf(boca, boca_quer, 1.0 - exp(-2.5 * dt))
		catar = lerpf(catar, catar_quer, 1.0 - exp(-2.0 * dt))
		susto = maxf(0.0, susto - dt * 1.8)
		if is_instance_valid(no) and no.is_inside_tree():
			var pos := no.global_position
			var v := (pos - _pos_ant) / maxf(dt, 0.001)
			if _pos_ant != Vector3.ZERO:
				_acel = _acel.lerp((v - _vel_ant) / maxf(dt, 0.001), 1.0 - exp(-4.0 * dt))
				_vel_ant = v
			_pos_ant = pos
		match tipo:
			"catador":
				_posar_catador(dt)
			"patinador":
				_posar_patinador(dt)
			"drone":
				_posar_drone(dt)
			"colosso":
				_posar_colosso(dt)
		for i in n:
			sk.set_bone_pose_rotation(i, q[i])
			sk.set_bone_pose_position(i, p[i])

	# ------------------------------------------------------------------
	#  IK de duas juntas (fêmur e tíbia); o pé fica alinhado ao corpo
	# ------------------------------------------------------------------
	func _ik(pe: Dictionary, alvo: Vector3) -> void:
		var c: int = pe["c"]
		var k: int = pe["k"]
		var a: int = pe["a"]
		var gp := G(pai[c])
		var H := gp * rest[c].origin
		var L1: float = pe["L1"]
		var L2: float = pe["L2"]
		var dvec := alvo - H
		var dist := clampf(dvec.length(), absf(L1 - L2) + 0.02 * L1, (L1 + L2) * 0.999)
		var dir := dvec.normalized() if dvec.length() > 1e-5 else Vector3.DOWN
		var ca := (L1 * L1 - L2 * L2 + dist * dist) / (2.0 * dist)
		var h := sqrt(maxf(L1 * L1 - ca * ca, 0.0))
		var dica: Vector3 = gp.basis * (pe["dica"] as Vector3)
		var dp := dica - dir * dica.dot(dir)
		dp = dp.normalized() if dp.length() > 0.001 else dica
		var K := H + dir * ca + dp * h
		var Ar := H + dir * dist
		var K0: Vector3 = pe["K"]
		var H0: Vector3 = pe["H"]
		var A0: Vector3 = pe["A"]
		var qc := Quaternion((K0 - H0).normalized(), (K - H).normalized())
		var de := qc * (A0 - K0).normalized()
		var qk := Quaternion(de.normalized(), (Ar - K).normalized()) * qc
		q[c] = gp.basis.get_rotation_quaternion().inverse() * qc
		q[k] = qc.inverse() * qk
		q[a] = qk.inverse()

	## Passada: deslocamento do pé (z) e altura (y) pela fase da perna.
	func _passada(ph: float, apoio: float, curso: float, erguer: float) -> Vector2:
		if ph < apoio:
			return Vector2((-0.5 + ph / apoio) * curso, 0.0)
		var sw := (ph - apoio) / (1.0 - apoio)
		return Vector2((0.5 - smoothstep(0.0, 1.0, sw)) * curso, sin(PI * sw) * erguer)

	func _olhar_local() -> Vector3:
		if not is_instance_valid(no) or not no.is_inside_tree():
			return Vector3(0, 0, -10)
		return no.global_transform.affine_inverse() * olhar_alvo

	# ------------------------------------------------------------------
	#  catador (ferrolho): trípode alternado, cata sucata, fecha-se
	# ------------------------------------------------------------------
	func _posar_catador(dt: float) -> void:
		var passo := lerpf(float(cfg["passo"]), float(cfg["passo_correr"]), correr)
		var mov := clampf(absf(vel) / maxf(v_andar * 0.35, 0.05), 0.0, 1.0) * (1.0 - morte) * (1.0 - fechar)
		if morte <= 0.0:
			fase = fmod(fase + dt * absf(vel) / maxf(passo, 0.05), 1.0)
		var w := TAU * fase
		var apoio := lerpf(float(cfg["apoio"][0]), float(cfg["apoio"][1]), correr)
		var ic := _i("corpo")
		var tr := susto * susto
		p[ic] = rest[ic].origin + Vector3(0.0, -absf(sin(w * 2.0)) * 0.05 * mov - fechar * 0.62 - morte * 0.75 + tr * 0.1, tr * 0.08)
		q[ic] = Quaternion(Vector3.FORWARD, sin(w) * 0.03 * mov + morte * 0.25) * Quaternion(Vector3.RIGHT, fechar * 0.06 - morte * 0.12 + sin(t * 1.3 + _semente) * 0.01)
		for pe: Dictionary in pernas:
			var ph := fmod(fase + float(pe["f"]), 1.0)
			var ps := _passada(ph, apoio, passo, float(cfg["erguer"]) * (1.0 + correr * 0.4))
			var C: Vector3 = pe["C"]
			var A0: Vector3 = pe["A"]
			var alvo := Vector3(C.x, A0.y + ps.y * mov, C.z + ps.x * mov)
			if fechar > 0.0 or morte > 0.0:
				var H0: Vector3 = pe["H"]
				var dobra := Vector3(H0.x * 1.32, 0.2 + morte * 0.1, H0.z * 1.05 + (0.15 if pe["frente"] else (-0.15 if pe["tras"] else 0.0)))
				alvo = alvo.lerp(dobra, maxf(fechar, morte))
			_ik(pe, alvo)
		# viseira desce, cabeça recolhe
		var iv := _i("viseira")
		if iv >= 0:
			q[iv] = Quaternion(Vector3.RIGHT, -fechar * 0.75 - morte * 0.3 + susto * 0.12)
		var ica := _i("cabeca")
		if ica >= 0:
			var al := _olhar_local() - grest[ica].origin
			var yaw := clampf(atan2(-al.x, -al.z), -0.8, 0.8) * olhar * (1.0 - fechar)
			var pit := clampf(atan2(al.y, Vector2(al.x, al.z).length()), -0.5, 0.5) * olhar * (1.0 - fechar)
			_yaw = lerpf(_yaw, yaw, 1.0 - exp(-4.0 * dt))
			_pitch = lerpf(_pitch, pit, 1.0 - exp(-4.0 * dt))
			var cata := catar * (0.25 + 0.15 * sin(t * 2.1)) * (1.0 - fechar)
			q[ica] = Quaternion(Vector3.UP, _yaw + sin(t * 0.7 + _semente) * 0.08 * (1.0 - olhar)) * Quaternion(Vector3.RIGHT, _pitch - cata - morte * 0.4)
			p[ica] = rest[ica].origin + Vector3(0.0, -fechar * 0.12, fechar * 0.42)
		# braços: catam no chão em alternância; fechados, dobram sob a viseira
		for lado in ["d", "e"]:
			var ib := _i("braco_" + lado)
			var iab := _i("antebraco_" + lado)
			var ig := _i("garra_" + lado)
			if ib < 0:
				continue
			var off := 0.0 if lado == "d" else PI
			var mergulho := maxf(0.0, sin(t * 1.6 + off)) * catar * (1.0 - fechar)
			var bal := sin(w + off) * 0.1 * mov
			q[ib] = Quaternion(Vector3.RIGHT, -mergulho * 0.55 + bal + fechar * 0.75 - morte * 0.3)
			q[iab] = Quaternion(Vector3.RIGHT, -mergulho * 0.5 + fechar * 0.9)
			q[ig] = Quaternion(Vector3.RIGHT, mergulho * 0.4 + fechar * 0.4)
			var aberto := (0.5 + 0.5 * cos(t * 3.2 + off)) * catar + susto * 0.6
			var ia := _i("dedo_" + lado + "a")
			var ib2 := _i("dedo_" + lado + "b")
			if ia >= 0:
				q[ia] = Quaternion(Vector3.RIGHT, aberto * 0.45)
				q[ib2] = Quaternion(Vector3.RIGHT, -aberto * 0.45)
		var ics := _i("cesto")
		if ics >= 0:
			q[ics] = Quaternion(Vector3.FORWARD, sin(w) * 0.02 * mov)
		var icc := _i("casco")
		if icc >= 0:
			p[icc] = rest[icc].origin + Vector3(0.0, -fechar * 0.08, 0.0)
			q[icc] = Quaternion(Vector3.RIGHT, -fechar * 0.04 + sin(t * 2.0 + _semente) * 0.006)

	# ------------------------------------------------------------------
	#  patinador (escumeiro): braçadas das pernas do meio; os esquis ficam
	#  na superfície do metal
	# ------------------------------------------------------------------
	func _posar_patinador(dt: float) -> void:
		var freq := lerpf(0.45, 1.3, clampf(remar, 0.0, 1.0)) * (1.0 - morte)
		var antes := fase
		fase = fmod(fase + dt * freq, 1.0)
		remada_nova = fase < antes and morte <= 0.0
		var w := fase
		# braçada: puxa rápido (0..0.28), volta devagar rente ao metal
		var puxa := 0.0
		var ergue := 0.0
		if w < 0.28:
			puxa = smoothstep(0.0, 1.0, w / 0.28)
		else:
			var r := (w - 0.28) / 0.72
			puxa = 1.0 - smoothstep(0.0, 1.0, r)
			ergue = sin(PI * r) * 0.35
		var ic := _i("corpo")
		var surto := sin(clampf(w / 0.35, 0.0, 1.0) * PI) * remar
		p[ic] = rest[ic].origin + Vector3(0.0, sin(t * 1.7 + _semente) * 0.05 + surto * 0.12 - morte * 0.9, 0.0)
		q[ic] = Quaternion(Vector3.RIGHT, surto * 0.06 + sin(t * 1.1) * 0.015 + morte * 0.25) * Quaternion(Vector3.FORWARD, sin(t * 0.8 + _semente) * 0.02 + morte * 0.4)
		for pe: Dictionary in pernas:
			var C: Vector3 = pe["C"]
			var A0: Vector3 = pe["A"]
			var alvo := Vector3(C.x, A0.y, C.z)
			var lado: float = pe["lado"]
			if pe["meio"]:
				alvo.z += lerpf(-1.9, 1.7, puxa) * (0.5 + 0.5 * remar)
				alvo.y += ergue
				alvo.x -= lado * puxa * 0.4
			elif pe["frente"]:
				alvo.z += sin(t * 2.3 + lado) * 0.15
				alvo.y += 0.25 + 0.15 * sin(t * 1.9 + lado) + susto * 0.5
			else:
				alvo.x += lado * sin(t * 0.9 + lado) * 0.25
			if morte > 0.0:
				var H0: Vector3 = pe["H"]
				alvo = alvo.lerp(Vector3(H0.x * 2.0, -0.6, H0.z * 1.4), morte * 0.6)
			_ik(pe, alvo)
		var ia := _i("ancinho")
		if ia >= 0:
			q[ia] = Quaternion(Vector3.RIGHT, -0.12 + 0.18 * sin(t * 0.9 + _semente) - surto * 0.15 + alerta * 0.35)
		var ica := _i("cabeca")
		if ica >= 0:
			var al := _olhar_local() - grest[ica].origin
			var yaw := clampf(atan2(-al.x, -al.z), -1.2, 1.2) * olhar
			_yaw = lerpf(_yaw, yaw, 1.0 - exp(-3.0 * dt))
			q[ica] = Quaternion(Vector3.UP, _yaw + sin(t * 0.5 + _semente) * 0.2 * (1.0 - olhar)) * Quaternion(Vector3.RIGHT, -morte * 0.3)

	## O escumeiro está no meio da braçada (empurrando)?
	func empurrando() -> bool:
		return fase < 0.3 and morte <= 0.0

	# ------------------------------------------------------------------
	#  drone (vigia): rotores, holofote no cardã, estandarte de pêndulo
	# ------------------------------------------------------------------
	func _posar_drone(dt: float) -> void:
		_hel += dt * lerpf(0.0, 26.0, helices)
		for lado in ["d", "e"]:
			var ih := _i("helice_" + lado)
			if ih >= 0:
				q[ih] = Quaternion(Vector3.UP, _hel * (1.0 if lado == "d" else -1.0))
		var ih2 := _i("holofote")
		if ih2 >= 0:
			var yaw := 0.0
			var pit := -0.35
			if mira_quer > 0.01 and is_instance_valid(no) and no.is_inside_tree():
				var l := no.global_transform.affine_inverse() * mira - grest[ih2].origin
				yaw = clampf(atan2(-l.x, -l.z), -1.3, 1.3)
				pit = clampf(atan2(l.y, Vector2(l.x, l.z).length()), -1.2, 0.5)
			_myaw = lerp_angle(_myaw, yaw * mira_quer, 1.0 - exp(-2.5 * dt))
			_mpitch = lerpf(_mpitch, lerpf(-0.35, pit, mira_quer) - morte * 0.6, 1.0 - exp(-2.5 * dt))
			q[ih2] = Quaternion(Vector3.UP, _myaw) * Quaternion(Vector3.RIGHT, _mpitch + susto * 0.3 * sin(t * 30.0))
		var ie := _i("estandarte")
		if ie >= 0:
			var a := Vector3.ZERO
			if is_instance_valid(no) and no.is_inside_tree():
				a = no.global_transform.basis.inverse() * _acel
			q[ie] = Quaternion(Vector3.RIGHT, clampf(a.z * 0.03, -0.5, 0.5) + sin(t * 1.4 + _semente) * 0.06) * Quaternion(Vector3.FORWARD, clampf(-a.x * 0.03, -0.5, 0.5) + sin(t * 1.1) * 0.05)

	# ------------------------------------------------------------------
	#  colosso (guindarrão): seis pernas em onda, cada pata acha o chão;
	#  lança e garra balançam, contêineres em pêndulo
	# ------------------------------------------------------------------
	func _posar_colosso(dt: float) -> void:
		var passo := lerpf(float(cfg["passo"]), float(cfg["passo_correr"]), correr)
		if morte <= 0.0:
			fase = fmod(fase + dt * absf(vel) / maxf(passo, 0.05), 1.0)
		var mov := clampf(absf(vel) / maxf(v_andar * 0.3, 0.05), 0.0, 1.0)
		var w := TAU * fase
		var apoio := lerpf(float(cfg["apoio"][0]), float(cfg["apoio"][1]), correr)
		var ic := _i("corpo")
		var bal := (0.5 + 0.5 * cos(w * 3.0)) * 0.45 * mov
		p[ic] = rest[ic].origin + Vector3(sin(w) * 0.25 * mov, -bal, 0.0)
		q[ic] = Quaternion(Vector3.FORWARD, sin(w) * 0.012 * mov) * Quaternion(Vector3.RIGHT, sin(w * 3.0) * 0.004 * mov)
		var usa := chao.is_valid() and is_instance_valid(no) and no.is_inside_tree()
		var tg := Transform3D.IDENTITY
		var inv := Transform3D.IDENTITY
		if usa:
			tg = no.global_transform
			inv = tg.affine_inverse()
		for pe: Dictionary in pernas:
			var ph := fmod(fase + float(pe["f"]), 1.0)
			var ps := _passada(ph, apoio, passo, float(cfg["erguer"]))
			var C: Vector3 = pe["C"]
			var A0: Vector3 = pe["A"]
			var alvo := Vector3(C.x, A0.y + ps.y * mov, C.z + ps.x * mov)
			if usa:
				var wp := tg * Vector3(alvo.x, 0.0, alvo.z)
				var hw: float = chao.call(wp.x, wp.z)
				var loc := inv * Vector3(wp.x, hw, wp.z)
				alvo.y += clampf(loc.y, -9.0, 9.0)
			_ik(pe, alvo)
			pe["ph"] = ph
		var ica := _i("casa")
		if ica >= 0:
			q[ica] = Quaternion(Vector3.FORWARD, sin(w + 0.6) * 0.008 * mov) * Quaternion(Vector3.RIGHT, sin(t * 0.4) * 0.004)
		var ip0 := _i("pescoco0")
		var ip1 := _i("pescoco1")
		var ich := _i("cabeca")
		var al := _olhar_local()
		var yaw := 0.0
		if ip0 >= 0:
			var v := al - grest[ip0].origin
			yaw = clampf(atan2(-v.x, -v.z), -0.5, 0.5) * olhar
		_yaw = lerpf(_yaw, yaw, 1.0 - exp(-0.8 * dt))
		var ergue := boca * 0.06 + susto * 0.04
		if ip0 >= 0:
			q[ip0] = Quaternion(Vector3.UP, _yaw * 0.6) * Quaternion(Vector3.RIGHT, ergue + sin(t * 0.33 + _semente) * 0.015 + sin(w) * 0.01 * mov)
		if ip1 >= 0:
			q[ip1] = Quaternion(Vector3.UP, _yaw * 0.4) * Quaternion(Vector3.RIGHT, -olhar * 0.06 + sin(t * 0.41) * 0.02)
		if ich >= 0:
			# a garra pendurada: pêndulo pelos cabos + um pouco de olhar
			var sw := Vector2(sin(t * 0.7 + _semente) * 0.05 + sin(w) * 0.03 * mov, sin(t * 0.53) * 0.04 + clampf(-vel * 0.02, -0.1, 0.1))
			q[ich] = Quaternion(Vector3.UP, -_yaw * 0.3 + sin(t * 0.37) * 0.1) * Quaternion(Vector3.RIGHT, sw.y + susto * 0.12) * Quaternion(Vector3.FORWARD, sw.x)
		var ma := _i("mandibula_a")
		var mb := _i("mandibula_b")
		if ma >= 0:
			var ab := boca * 0.75 + susto * 0.25 + sin(t * 0.9) * 0.03
			q[ma] = Quaternion(Vector3.RIGHT, ab)
			q[mb] = Quaternion(Vector3.RIGHT, -ab)
		var icd := _i("cauda")
		if icd >= 0:
			q[icd] = Quaternion(Vector3.RIGHT, sin(w * 3.0 + 1.0) * 0.012 * mov + sin(t * 0.5) * 0.01) * Quaternion(Vector3.FORWARD, sin(w + 2.0) * 0.015 * mov)
		for i in 3:
			var ig := _i("carga%d" % i)
			if ig < 0:
				continue
			var fase_c := t * 0.62 + float(i) * 2.1 + _semente
			var sx := sin(fase_c) * 0.05 + sin(w + float(i)) * 0.035 * mov
			var sz := sin(fase_c * 0.8 + 1.3) * 0.04 + clampf(vel * 0.015, -0.08, 0.08)
			q[ig] = Quaternion(Vector3.FORWARD, sx) * Quaternion(Vector3.RIGHT, sz)
			var caiu: float = cargas[i]
			p[ig] = rest[ig].origin + Vector3(0.0, -caiu, 0.0)
			if caiu > 60.0:
				sk.set_bone_pose_scale(ig, Vector3.ONE * 0.001)

	## Transformação de pele do osso (repouso do modelo -> pose atual): leva
	## um ponto do modelo em repouso (lente, farol) para onde ele está agora.
	func pele(nome: String) -> Transform3D:
		var i := _i(nome)
		if i < 0:
			return Transform3D.IDENTITY
		return G(i) * grest[i].affine_inverse()

	## Posição de mundo onde a pata k tocou o chão (para poeira e respingo).
	func pe_mundo(pe: Dictionary) -> Vector3:
		return no.global_transform * G(int(pe["a"])).origin

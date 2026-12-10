class_name ModelosCapitalVerdania
extends RefCounted
## =============================================================================
##  GALÁXIA X — CERÁTRIA, a Colmeia Imperial (capital de Verdânia).
##
##  A sede da Vespa-Rainha não é construída: é SECRETADA. As operárias mastigam
##  a madeira das árvores gigantes e espalham a polpa em faixas (o "papel" de
##  vespa, listrado de bege, cinza, ferrugem e fibra escura, em conchas
##  imbricadas); a cera é moldada em favos hexagonais que viram muralhas,
##  pontes e arcos; o mel aceso nas células ilumina a cidade por dentro; a
##  quitina das mudas vira nervuras, espinhos e a máscara da Rainha.
##
##  As malhas vêm de modelos3d/capital_verdania.glb, geradas por
##  ferramentas/esculpir/capital_verdania.py (SDF esculpido, oclusão gravada em
##  COLOR.r e convexidade em COLOR.g). Cada nó do glb se chama
##  "<peça>__<campo>"; a frente das peças é -Z (gire PI para encarar a nave).
##
##  Peças: torre0 (torre-vespeiro inclinada com sacadas de favo), torre1
##  (colmeia-bulbo sobre caule torcido), favo (painel de favos), arco (ponte de
##  favo), arco_real (o Portão Real, com a máscara da Rainha e o resplendor),
##  larvario (cacho de casulos acesos), cela (prisão hexagonal de âmbar) e mae
##  (a Colmeia-Mãe, palácio em três andares com pratos de favo nas cinturas).
##
##  Shaders próprios (constantes deste arquivo):
##    PAPEL  faixas de polpa em meia-lua (paleta de 4 tons), estrias de fibra
##           em relevo por derivada de tela, papel fino deixando a luz passar,
##           frestas fundas acesas por dentro (opcional)
##    CERA   cera translúcida (luz atravessando), cantos claros, fundo das
##           células brilhando com o mel, fuligem em manchas
##    MEL    mel aceso e pulsando devagar, com fluxo de luz
##    AMBAR  resina transparente com bolhas e inclusões (dá para ver os presos)
##  A quitina usa o shader compartilhado "quitina" (Shaders.material).
## =============================================================================

const GLB := "res://modelos3d/capital_verdania.glb"
const PECAS := ["torre0", "torre1", "favo", "arco", "arco_real", "larvario", "cela", "mae"]
## Geometria dos arcos (unidades da peça; igual ao capital_verdania.py):
## eixo y = alt * (1 - |x / semi| ^ 2.2); meia largura da faixa + debrum.
const ARCO := {"semi": 14.0, "alt": 11.5, "meia": 2.0, "aro": 0.6}
const ARCO_REAL := {"semi": 13.5, "alt": 11.0, "meia": 2.3, "aro": 0.75}

static var _mats := {}
static var _shaders := {}


# =============================================================================
#  SHADERS
# =============================================================================
const PAPEL := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_1 : source_color = vec3(0.6, 0.53, 0.42);
uniform vec3 cor_2 : source_color = vec3(0.34, 0.3, 0.25);
uniform vec3 cor_3 : source_color = vec3(0.52, 0.31, 0.15);
uniform vec3 cor_4 : source_color = vec3(0.13, 0.1, 0.08);
uniform float faixas = 2.1;
uniform float escala = 1.0;
uniform float relevo = 1.0;
uniform vec3 cor_frestas : source_color = vec3(1.0, 0.55, 0.12);
uniform float frestas = 0.0;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float ao = COLOR.r;
	float conv = COLOR.g;
	vec3 q = p_obj * escala;
	float n = fbm3(q * 0.9, 3);
	// cada faixa é uma meia-lua de polpa mastigada: sobe e desce em volta do eixo
	float ang = atan(q.z, q.x);
	float t = q.y * faixas + sin(ang * 3.0 + n * 4.0) * 0.55 + n * 2.4;
	float id = floor(t);
	float f = fract(t);
	float h = fract(sin(id * 12.9898 + 3.1) * 43758.55);
	vec3 c = h < 0.32 ? cor_1 : (h < 0.58 ? cor_2 : (h < 0.84 ? cor_3 : cor_4));
	c *= 0.9 + 0.2 * fract(h * 7.31);
	// estrias de fibra dentro da faixa
	float fib = ruido3(vec3(q.x * 2.2, q.y * 38.0, q.z * 2.2) + id * 1.7);
	c *= 0.8 + 0.32 * fib;
	float borda = smoothstep(0.0, 0.1, f) * (1.0 - smoothstep(0.9, 1.0, f));
	c *= 0.86 + 0.14 * borda;
	c = mix(c * 0.4, c, smoothstep(0.05, 0.8, ao));
	c = mix(c, c * 1.18 + 0.035, smoothstep(0.62, 0.9, conv) * 0.55);
	// relevo fino (some com a distância para não cintilar)
	float longe = 1.0 - smoothstep(25.0, 110.0, length(VERTEX));
	float hb = (fib * 0.55 + borda * 0.6) * relevo * longe * 0.02;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(hb) * r1 + dFdy(hb) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad);
	ALBEDO = c;
	ROUGHNESS = 0.88 - conv * 0.1;
	SPECULAR = 0.25;
	BACKLIGHT = c * 0.35;
	AO = mix(0.18, 1.0, ao);
	AO_LIGHT_AFFECT = 0.5;
	EMISSION = cor_frestas * frestas * pow(1.0 - ao, 3.0) * (0.6 + 0.8 * n);
}
"""

const CERA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_cera : source_color = vec3(0.9, 0.62, 0.18);
uniform vec3 cor_funda : source_color = vec3(0.4, 0.17, 0.03);
uniform vec3 cor_borda : source_color = vec3(1.0, 0.87, 0.55);
uniform vec3 cor_brilho : source_color = vec3(1.0, 0.5, 0.1);
uniform float brilho = 0.5;
uniform float escala = 1.0;
uniform float fuligem = 0.45;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float ao = COLOR.r;
	float conv = COLOR.g;
	vec3 q = p_obj * escala;
	float n = fbm3(q * 1.7, 3);
	float n2 = ruido3(q * 11.0);
	vec3 c = mix(cor_funda, cor_cera, smoothstep(0.05, 0.75, ao));
	c = mix(c, cor_borda, smoothstep(0.6, 0.92, conv) * 0.65);
	c *= 0.84 + n * 0.32;
	// fuligem e cera velha escurecida em manchas
	float s = smoothstep(0.52, 0.78, fbm3(q * 0.3 + 3.0, 2));
	c = mix(c, c * vec3(0.45, 0.38, 0.32), s * fuligem);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = c;
	ROUGHNESS = clamp(0.3 + n2 * 0.16 + (1.0 - ao) * 0.2 + s * 0.25, 0.05, 1.0);
	SPECULAR = 0.55;
	BACKLIGHT = cor_cera * 0.55;
	AO = mix(0.25, 1.0, ao);
	AO_LIGHT_AFFECT = 0.45;
	// o fundo das células reflete o mel aceso
	EMISSION = cor_brilho * brilho * pow(1.0 - ao, 2.0) * (0.55 + 0.45 * n) * (1.0 - s * 0.6);
	EMISSION += c * 0.05 * pow(1.0 - nv, 2.0);
}
"""

const MEL := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_mel : source_color = vec3(1.0, 0.5, 0.06);
uniform vec3 cor_clara : source_color = vec3(1.0, 0.84, 0.35);
uniform float energia = 2.6;
uniform float pulso = 0.35;
#RUIDO
varying vec3 p_obj;
varying vec3 p_mundo;
void vertex() {
	p_obj = VERTEX;
	p_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float n = fbm3(p_obj * 2.0 + vec3(0.0, TIME * 0.12, 0.0), 3);
	float bat = 0.5 + 0.5 * sin(TIME * 1.5 + p_mundo.x * 0.11 + p_mundo.z * 0.07 + p_mundo.y * 0.13);
	vec3 c = mix(cor_mel, cor_clara, smoothstep(0.35, 0.85, n) * (0.4 + 0.6 * nv));
	ALBEDO = c * 0.3;
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
	EMISSION = c * energia * (1.0 - pulso + pulso * bat) * (0.55 + 0.45 * nv);
}
"""

const AMBAR := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(1.0, 0.5, 0.07);
uniform vec3 cor_funda : source_color = vec3(0.42, 0.11, 0.02);
uniform float opacidade = 0.38;
uniform float energia = 0.8;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fr = pow(1.0 - nv, 2.5);
	float n = fbm3(p_obj * 1.4, 3);
	float bolha = smoothstep(0.8, 0.86, ruido3(p_obj * 7.0));
	float inclusao = smoothstep(0.62, 0.7, fbm3(p_obj * 3.1 + 5.0, 2));
	vec3 c = mix(cor_funda, cor, 0.35 + 0.65 * n);
	c = mix(c, vec3(0.08, 0.04, 0.02), inclusao * 0.7);
	ALBEDO = c;
	ALPHA = clamp(opacidade + fr * 0.5 + bolha * 0.35 + inclusao * 0.4 + (n - 0.5) * 0.2, 0.0, 0.96);
	ROUGHNESS = 0.06 + bolha * 0.3;
	SPECULAR = 0.9;
	EMISSION = c * energia * (0.4 + 0.6 * n) * (0.5 + 0.5 * nv) * (1.0 - inclusao * 0.8);
}
"""


static func _shader(nome: String) -> Shader:
	if _shaders.has(nome):
		return _shaders[nome]
	var codigo := ""
	match nome:
		"papel":
			codigo = PAPEL
		"cera":
			codigo = CERA
		"mel":
			codigo = MEL
		"ambar":
			codigo = AMBAR
	var s := Shader.new()
	s.code = codigo.replace("#RUIDO", Shaders.RUIDO)
	_shaders[nome] = s
	return s


static func _shader_mat(nome: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(nome)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


## Materiais nomeados (um de cada, reutilizados por todas as instâncias).
static func material(nome: String) -> Material:
	if _mats.has(nome):
		return _mats[nome]
	var m: Material = null
	match nome:
		"papel":
			m = _shader_mat("papel", {})
		"papel_real":
			# o papel do palácio: polpa de madeira escura com faixas de ouro velho
			# e as frestas fundas acesas pelo mel lá dentro
			m = _shader_mat("papel", {"cor_1": Color(0.55, 0.4, 0.18), "cor_2": Color(0.2, 0.15, 0.11),
					"cor_3": Color(0.42, 0.2, 0.1), "cor_4": Color(0.07, 0.05, 0.04), "faixas": 1.7,
					"frestas": 1.6})
		"papel_casa":
			# casas da cidade: papel claro, frestas acesas de leve
			m = _shader_mat("papel", {"cor_1": Color(0.66, 0.6, 0.48), "cor_2": Color(0.4, 0.36, 0.3),
					"cor_3": Color(0.58, 0.38, 0.2), "cor_4": Color(0.16, 0.12, 0.09), "frestas": 0.7})
		"cera":
			m = _shader_mat("cera", {})
		"cera_velha":
			m = _shader_mat("cera", {"cor_cera": Color(0.72, 0.46, 0.14), "cor_funda": Color(0.25, 0.1, 0.02),
					"brilho": 0.8, "fuligem": 0.7})
		"mel":
			m = _shader_mat("mel", {})
		"mel_forte":
			m = _shader_mat("mel", {"energia": 4.0, "pulso": 0.45})
		"ambar":
			m = _shader_mat("ambar", {})
		"quitina":
			m = Shaders.material("quitina", {"cor_clara": Color(0.24, 0.15, 0.06), "cor_escura": Color(0.03, 0.02, 0.015),
					"cor_quina": Color(1.0, 0.72, 0.3), "iridescencia": 0.35, "metal": 0.55, "rugos": 0.26,
					"escala": 1.2, "pontos": 0.3})
		"quitina_ouro":
			m = Shaders.material("quitina", {"cor_clara": Color(0.9, 0.62, 0.18), "cor_escura": Color(0.28, 0.13, 0.02),
					"cor_quina": Color(1.0, 0.9, 0.55), "iridescencia": 0.18, "metal": 0.85, "rugos": 0.22,
					"escala": 1.0, "pontos": 0.2, "cor_emissao": Color(1.0, 0.55, 0.1), "emissao": 0.15})
		_:
			m = _shader_mat("papel", {})
	_mats[nome] = m
	return m


## Material de cada campo de uma peça.
static func mats_de(peca: String) -> Dictionary:
	match peca:
		"arco_real", "mae":
			return {"papel": material("papel_real"), "cera": material("cera_velha"), "mel": material("mel_forte"),
					"quitina": material("quitina_ouro"), "ambar": material("ambar")}
		"torre1", "larvario":
			return {"papel": material("papel_casa"), "cera": material("cera"), "mel": material("mel"),
					"quitina": material("quitina"), "ambar": material("ambar")}
	return {"papel": material("papel"), "cera": material("cera"), "mel": material("mel"),
			"quitina": material("quitina"), "ambar": material("ambar")}


# =============================================================================
#  MALHAS E MONTAGEM
# =============================================================================
static func hd() -> Dictionary:
	return Modelos.malhas_glb(GLB)


static func tem_glb() -> bool:
	return hd().has("arco_real__cera")


static func malha(nome: String) -> Mesh:
	var h := hd()
	return h[nome] if h.has(nome) else null


## Campos (materiais) de uma peça, em ordem estável.
static func campos(peca: String) -> Array:
	var r: Array = []
	var p := peca + "__"
	for nome in hd():
		var s := String(nome)
		if s.begins_with(p):
			r.append(s.substr(p.length()))
	r.sort()
	return r


## Uma peça inteira num pivô (todas as malhas "<peca>__<campo>").
## fim > 0: some a partir dessa distância (visibility_range).
static func montar(peca: String, sombra: bool = false, fim: float = 0.0) -> Node3D:
	var r := Node3D.new()
	r.name = peca
	var mats := mats_de(peca)
	for campo in campos(peca):
		var mi := MeshInstance3D.new()
		mi.mesh = malha(peca + "__" + campo)
		mi.material_override = mats.get(campo, mats["papel"])
		mi.name = campo
		# o âmbar transparente não projeta sombra
		var faz_sombra: bool = sombra and campo != "ambar" and Game.sombras_ativas()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if faz_sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if fim > 0.0:
			mi.visibility_range_end = fim
			mi.visibility_range_end_margin = 20.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		r.add_child(mi)
	return r


## Muitas cópias de uma peça: um MultiMesh por campo (poucas chamadas de desenho).
static func multimesh(pai: Node3D, peca: String, transforms: Array, sombra: bool = false, fim: float = 0.0,
		ini: float = 0.0) -> void:
	if transforms.is_empty():
		return
	var mats := mats_de(peca)
	for campo in campos(peca):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = malha(peca + "__" + campo)
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mats.get(campo, mats["papel"])
		mi.name = peca + "_" + campo
		var faz_sombra: bool = sombra and campo != "ambar" and Game.sombras_ativas()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if faz_sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if fim > 0.0:
			mi.visibility_range_end = fim
			mi.visibility_range_end_margin = 20.0
		if ini > 0.0:
			mi.visibility_range_begin = ini
			mi.visibility_range_begin_margin = 10.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		pai.add_child(mi)


## Altura (unidades da peça) da borda de baixo de um arco na coordenada x da
## peça: eixo menos meia faixa, debrum e as estalactites curtas.
static func vao_arco(cfg: Dictionary, x: float) -> float:
	var semi := float(cfg["semi"])
	var u := minf(absf(x) / semi, 1.0)
	return float(cfg["alt"]) * (1.0 - pow(u, 2.2)) - float(cfg["meia"]) - float(cfg["aro"]) * 0.6 - 1.3


## Altura (unidades da peça) do dorso de um arco em x (para pôr algo em cima).
static func dorso_arco(cfg: Dictionary, x: float) -> float:
	var semi := float(cfg["semi"])
	var u := minf(absf(x) / semi, 1.0)
	return float(cfg["alt"]) * (1.0 - pow(u, 2.2)) + float(cfg["meia"]) + float(cfg["aro"])


# =============================================================================
#  CELA DE ÂMBAR — prisão da elite verdana (piso em y = -2.33, gancho em ~6)
# =============================================================================
## corda > 0: haste de quitina subindo do gancho (para pendurar num arco).
static func cela_prisao(corda: float = 0.0) -> Node3D:
	var r := Node3D.new()
	r.name = "CelaAmbar"
	var apoio := Modelos.pivo(r, Vector3(0, 6.0, 0))
	var corpo := Modelos.pivo(apoio, Vector3(0, -6.0, 0))
	corpo.add_child(montar("cela"))
	# os presos: a mesma elite verdana das jaulas, atrás do âmbar
	var idx := ModelosPovos._indice_povos()
	if idx.has("verdano-em_pe"):
		var m := ModelosPovos._mats_povos()
		var cfg: Dictionary = ModelosPovos.PRISOES["selva"]
		for o in cfg["ocupantes"]:
			var n := ModelosPovos._por(corpo, idx, "verdano-" + str(o[0]), m,
					Vector3(float(o[1]) * 0.95, float(cfg["piso"]), float(o[2]) * 0.95), float(o[3]), "_v")
			if n != null:
				n.scale = Vector3.ONE * ModelosPovos.ESC_PRESO
				n.name = "preso_" + str(o[0])
	# farol de socorro girando dentro do âmbar (o mesmo sinal de todas as prisões)
	var giro := Modelos.pivo(corpo, Vector3(0, 2.2, 0))
	var farol := Modelos.brilho(Color(0.3, 1.0, 0.5), 6.0)
	ModelosPovos._parte(giro, Modelos.esfera(10), farol, Vector3(0.45, 0, 0), Vector3.ZERO, Vector3.ONE * 0.4)
	ModelosPovos._parte(giro, Modelos.esfera(10), farol, Vector3(-0.45, 0, 0), Vector3.ZERO, Vector3.ONE * 0.26)
	var tg := giro.create_tween().set_loops()
	tg.tween_property(giro, "rotation:y", TAU, 1.2).from(0.0)
	if corda > 0.0:
		# haste de quitina (pecíolo) até o arco
		var haste := MeshInstance3D.new()
		haste.mesh = Modelos.cilindro(0.7, 8)
		haste.material_override = material("quitina")
		haste.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		haste.position = Vector3(0, 6.0 + corda * 0.5, 0)
		haste.scale = Vector3(0.36, corda, 0.36)
		r.add_child(haste)
	# balança de leve em volta do gancho
	var tw := apoio.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(apoio, "rotation:z", deg_to_rad(2.0), 1.9).from(deg_to_rad(-2.0))
	tw.tween_property(apoio, "rotation:z", deg_to_rad(-2.0), 1.9)
	return r


## Cacho de casulos pendurado (obstáculo do caminho): topo no gancho (y = 0).
static func larvario(corda: float = 0.0) -> Node3D:
	var r := Node3D.new()
	r.name = "Larvario"
	r.add_child(montar("larvario"))
	if corda > 0.0:
		var haste := MeshInstance3D.new()
		haste.mesh = Modelos.cilindro(0.7, 8)
		haste.material_override = material("quitina")
		haste.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		haste.position = Vector3(0, corda * 0.5 + 0.8, 0)
		haste.scale = Vector3(0.3, corda, 0.3)
		r.add_child(haste)
	return r


## Uma cópia pequena de cada material (compila os shaders atrás do fade).
static func aquecer() -> Node3D:
	var r := Node3D.new()
	r.name = "AquecerCeratria"
	if not tem_glb():
		return r
	var x := 0.0
	for peca in ["larvario", "cela", "arco_real", "torre1"]:
		var n := montar(peca)
		n.scale = Vector3.ONE * 0.12
		n.position = Vector3(x, 0, 0)
		r.add_child(n)
		x += 3.0
	return r

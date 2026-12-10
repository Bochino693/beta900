class_name ModelosCapitalGlacialis
## =============================================================================
##  HIEMÁLIA — a capital de Bórea em Glacialis (o palácio-fortaleza da
##  Serpente do Inverno).
##
##  Bórea mandou congelar o rio numa vala reta entre cais de gelo azul e
##  ergueu ali a sua capital com o trabalho dos Glaciais escravizados:
##  muralhas de cantaria de gelo com merlões-lanceta (presas de gelo), franjas
##  de pingentes sob as cornijas e o selo da espiral (a serpente enrolada em
##  caracol, olho de cristal) em prata; torres cujo fuste se torce em
##  tambores, com o corpo da serpente subindo em rampa helicoidal até a
##  cabeça de cristal; portais ogivais com leques de lâminas de geada;
##  estandartes congelados; lampadários de cristal nos cais; o Bairro dos
##  Cativos (casas sextavadas de gelo); colunas-serpente com a estátua de
##  Bórea enrolada; gaiolas de cristal com a elite dos Glaciais; e, no lago
##  congelado do fim, o Paço de Bórea, a torre de menagem em espiral com a
##  rosácea de cristal.
##
##  As malhas vêm de res://modelos3d/capital_glacialis.glb
##  (ferramentas/esculpir/capital_glacialis.py: SDF talhado, oclusão gravada
##  nas cores dos vértices). Cada nó se chama "<peça>__<campo>".
##
##  O gelo das peças usa o shader CANTARIA_GELO (abaixo): blocos de gelo
##  assentados em fiadas desencontradas, cada bloco com o seu tom (do azul
##  fundo ao gelo leitoso), juntas cheias de geada, geada nas quinas, neve nas
##  faces de cima e luz atravessando por trás. Tudo sai da posição no espaço
##  do objeto (nada de textura) e as juntas somem com a distância.
## =============================================================================

const GLB := "res://modelos3d/capital_glacialis.glb"
const PECAS := ["cais", "muralha", "torre", "arco", "ponte", "lampadario", "casa0", "casa1",
	"trono", "estandarte", "gaiola", "pedestal"]

static var _mats: Dictionary = {}
static var _sh: Shader = null


# =============================================================================
#  SHADER — cantaria de gelo (blocos, juntas de geada, neve, translucidez)
# =============================================================================
const SH_CANTARIA_GELO := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_funda : source_color = vec3(0.025, 0.1, 0.21);
uniform vec3 cor_rasa : source_color = vec3(0.34, 0.6, 0.8);
uniform vec3 cor_leitosa : source_color = vec3(0.62, 0.76, 0.88);
uniform vec3 cor_junta : source_color = vec3(0.8, 0.88, 0.96);
uniform vec3 cor_neve : source_color = vec3(0.88, 0.92, 0.97);
uniform vec3 cor_brilho : source_color = vec3(0.4, 0.85, 1.0);
uniform float fiada = 1.2;
uniform float bloco = 2.4;
uniform float neve = 0.75;
uniform float brilho_juntas = 0.0;
uniform float translucidez = 0.55;
#RUIDO
#RELEVO
varying vec3 p_obj;
varying vec3 n_obj;
varying vec3 wnorm;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
// aparelho de blocos no plano (u horizontal, v vertical): distância até a
// junta (m), identidade do bloco e da fiada
vec3 aparelho(vec2 uv, float h, float L) {
	float f = floor(uv.y / h);
	float Lf = L * (0.75 + 0.5 * hash13(vec3(f, 9.2, 1.3)));
	float u = uv.x / Lf + hash13(vec3(f, 3.1, 7.7)) + f * 0.5;
	float col = floor(u);
	float fu = fract(u);
	float fv = fract(uv.y / h);
	float d = min(min(fu, 1.0 - fu) * Lf, min(fv, 1.0 - fv) * h);
	return vec3(d, hash13(vec3(col, f, 5.5)), f);
}
void fragment() {
	float tem = 1.0 - COLOR.b;
	float ao = mix(1.0, COLOR.r, tem);
	float conv = mix(0.5, COLOR.g, tem);
	vec3 n = normalize(n_obj);
	vec3 an = abs(n);
	vec2 uv;
	float h = fiada;
	if (an.y > an.x && an.y > an.z) {
		uv = p_obj.xz;
		h = bloco * 0.7;
	} else if (an.x > an.z) {
		uv = vec2(p_obj.z, p_obj.y);
	} else {
		uv = vec2(p_obj.x, p_obj.y);
	}
	vec3 a = aparelho(uv, h, bloco);
	float px = max(length(fwidth(uv)), 1e-4);
	float nitidez = 1.0 - smoothstep(0.05, 0.2, px);
	float tons = 1.0 - smoothstep(0.25, 0.9, px);
	float junta = (1.0 - smoothstep(0.03, 0.03 + px * 1.5 + 0.025, a.x)) * nitidez;
	float nb = fbm3(p_obj * 0.45, 3);
	float nf = ruido3(p_obj * 7.0);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = (1.0 - nv) * (1.0 - nv);
	// cada bloco com o seu gelo: azul fundo, azul claro ou leitoso
	vec3 c = mix(cor_funda, cor_rasa, clamp(0.34 + (a.y - 0.5) * 0.38 * tons + (nb - 0.5) * 0.7 + ao * 0.22 + fres * 0.25, 0.0, 1.0));
	c = mix(c, cor_leitosa * (0.85 + nf * 0.2), step(0.88, a.y) * 0.4 * tons);
	// veios de bolhas dentro de alguns blocos (riscos finos e inclinados)
	float veio = smoothstep(0.78, 0.92, ruido3(vec3(uv.x * 0.7 + uv.y * 1.6, uv.y * 0.35, a.y * 23.0))) * tons * step(0.35, a.y);
	c = mix(c, cor_leitosa, veio * 0.35);
	// geada nas quinas vivas
	float quina = smoothstep(0.6, 0.86, conv + (nf - 0.5) * 0.22);
	c = mix(c, cor_junta, quina * 0.55);
	// neve assentada nas faces de cima
	float topo = smoothstep(0.55, 0.85, normalize(wnorm).y + (nb - 0.5) * 0.55) * neve;
	c = mix(c, cor_neve * (0.9 + nf * 0.1), topo);
	// juntas cheias de geada
	c = mix(c, cor_junta * 0.9, junta * 0.8 * (1.0 - topo));
	ALBEDO = c * (0.55 + 0.45 * ao);
	ROUGHNESS = clamp(0.14 + nf * 0.08 + quina * 0.22 + junta * 0.45 + topo * 0.65, 0.0, 1.0);
	SPECULAR = 0.6;
	AO = mix(0.25, 1.0, ao) * (1.0 - junta * 0.2);
	AO_LIGHT_AFFECT = 0.4;
	float bossa = smoothstep(0.0, 0.14, a.x);
	NORMAL = relevo(NORMAL, VERTEX, bossa * 0.7 + nf * 0.15, 0.025 * nitidez + 0.003);
	RIM = 0.3 * (1.0 - topo);
	RIM_TINT = 0.65;
	BACKLIGHT = cor_rasa * translucidez * (1.0 - topo) * ao;
	float pulso = 0.7 + 0.3 * sin(TIME * 0.9 + p_obj.y * 0.35 + a.z);
	EMISSION = cor_brilho * (junta * brilho_juntas * pulso + veio * 0.03 + fres * 0.025) * (1.0 - topo);
}
"""


static func _shader() -> Shader:
	if _sh == null:
		_sh = Shader.new()
		_sh.code = SH_CANTARIA_GELO.replace("#RUIDO", Shaders.RUIDO).replace("#RELEVO", ModelosIgnea._RELEVO)
	return _sh


## Gelo de cantaria (material em cache pela chave).
static func cantaria(chave: String, params: Dictionary = {}) -> ShaderMaterial:
	if _mats.has("cant_" + chave):
		return _mats["cant_" + chave]
	var m := ShaderMaterial.new()
	m.shader = _shader()
	for k in params:
		m.set_shader_parameter(k, params[k])
	_mats["cant_" + chave] = m
	return m


## Materiais por campo das peças (em cache, compartilhados).
static func mats() -> Dictionary:
	if _mats.has("_campos"):
		return _mats["_campos"]
	var d := {
		"gelo": cantaria("gelo"),
		"prata": Modelos.shader_mat("metal_nobre", {"cor": Color(0.68, 0.74, 0.82), "cor_patina": Color(0.08, 0.12, 0.18),
			"metal": 0.95, "rugos": 0.28, "emissao": 0.02, "patina_qtd": 0.55}),
		"cristal": ModelosGlacialis.material("cristal_brilho"),
		"escuro": ModelosGlacialis.material("escuro"),
		"tecido": ModelosGlacialis.shader_mat("tecido", {"cor": Color(0.07, 0.12, 0.34), "cor_b": Color(0.03, 0.05, 0.16),
			"trama": 26.0, "bordado": 0.0}),
	}
	_mats["_campos"] = d
	return d


## O Paço tem blocos ciclópicos e juntas que brilham com a magia da serpente.
static func mats_trono() -> Dictionary:
	if _mats.has("_trono"):
		return _mats["_trono"]
	var d: Dictionary = mats().duplicate()
	d["gelo"] = cantaria("trono", {"fiada": 2.8, "bloco": 5.6, "brilho_juntas": 0.4, "neve": 0.55})
	_mats["_trono"] = d
	return d


static func malhas() -> Dictionary:
	return Modelos.malhas_glb(GLB)


static func disponivel() -> bool:
	return malhas().has("muralha__gelo")


## Encaixa as malhas "<peca>__*" no nó (materiais por campo).
static func por(pai: Node3D, peca: String, sombra: bool = true, extra: Dictionary = {}) -> Array[MeshInstance3D]:
	var hi := malhas()
	var base := mats()
	var lista: Array[MeshInstance3D] = []
	var prefixo := peca + "__"
	for nome in hi:
		var s := String(nome)
		if not s.begins_with(prefixo):
			continue
		var campo := s.substr(prefixo.length())
		var m: Material = extra.get(campo, base.get(campo, base["gelo"]))
		var mi := Modelos.parte(pai, hi[nome], m)
		mi.name = s
		if not sombra or campo == "cristal":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lista.append(mi)
	return lista


## Espalha uma peça em MultiMesh (uma chamada de desenho por campo).
static func espalhar(fase: FaseBase, raiz: Node3D, peca: String, transforms: Array, sombra: bool,
		alcance: float = 0.0, extra: Dictionary = {}) -> void:
	if transforms.is_empty():
		return
	var hi := malhas()
	var base := mats()
	var prefixo := peca + "__"
	for nome in hi:
		var s := String(nome)
		if not s.begins_with(prefixo):
			continue
		var campo := s.substr(prefixo.length())
		# só o gelo das peças grandes projeta sombra (cristais e frisos não)
		var sb := sombra and campo == "gelo"
		var mi := fase.multimesh(raiz, hi[nome], extra.get(campo, base.get(campo, base["gelo"])), transforms, [], sb)
		if alcance > 0.0:
			mi.visibility_range_end = alcance
			mi.visibility_range_end_margin = 40.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


# =============================================================================
#  COLUNA-SERPENTE: a estátua de Bórea esculpida em gelo eterno, enrolada
#  numa agulha de gelo sobre o pedestal, a cabeça erguida para o canal e as
#  barbatanas abertas (malhas do chefe, do glacialis.glb).
# =============================================================================
const EST_SEQ := [0, 0, 1, 1, 2, 2, 3, 3]


static func mats_estatua() -> Dictionary:
	if _mats.has("_estatua"):
		return _mats["_estatua"]
	var gelo := ModelosGlacialis.shader_mat("gelo", {"escala_fratura": 0.7, "profundidade": 0.7, "neve": 0.45, "geada": 0.85,
		"fraturas": 0.8, "rugos": 0.12, "cor_funda": Color(0.02, 0.07, 0.17), "cor_rasa": Color(0.38, 0.64, 0.84),
		"emissao": 0.05, "translucidez": 0.6})
	var d := {
		"escamas": gelo, "placa": ModelosGlacialis.material("placa"), "cristal": ModelosGlacialis.material("cristal_brilho"),
		"dente": ModelosGlacialis.material("dente"), "metal": mats()["prata"], "escuro": mats()["prata"],
		"alerta": ModelosGlacialis.material("luz"), "olho": ModelosGlacialis.material("olho"), "luz": ModelosGlacialis.material("luz"),
		"membrana": ModelosGlacialis.material("cristal"), "nucleo": ModelosGlacialis.material("cristal_brilho"),
	}
	_mats["_estatua"] = d
	return d


## Ponto do corpo enrolado a "s" metros da cabeça (do pescoço para a cauda).
static func _caminho_espiral(s: float, cab: Vector3, ini: Vector3, r: float, y0: float, y1: float, voltas: float) -> Vector3:
	var l0 := cab.distance_to(ini)
	if s <= l0:
		return cab.lerp(ini, s / l0)
	var u := s - l0
	var total := sqrt(pow(TAU * r * voltas, 2.0) + pow(y0 - y1, 2.0))
	var t := u / total
	var ang := -t * TAU * voltas
	return Vector3(cos(ang) * r, lerpf(y0, y1, t), sin(ang) * r)


static func estatua() -> Node3D:
	var r := Node3D.new()
	por(r, "pedestal", true)
	var h := ModelosGlacialis.hd()
	if not h.has("borea_cabeca__escamas"):
		return r
	var ms := mats_estatua()
	var topo := 8.0
	# agulha de gelo no centro do pedestal (o corpo se enrola nela)
	var agulha := Modelos.pivo(r, Vector3(0, topo - 0.5, 0))
	agulha.scale = Vector3(0.36, 0.45, 0.36)
	ModelosGlacialis.encaixar(agulha, "coluna", {"gelo": "gelo_gigante"}, true)
	# corpo: hélice que desce da nuca até a cauda (quase uma volta inteira)
	var raio := 3.9
	var ya := topo + 11.5
	var yb := topo + 1.5
	var voltas := 1.0
	var cab := Vector3(1.4, topo + 17.0, 3.0)
	var ini := Vector3(raio, ya, 0.0)
	var juntas: Array = []
	var s := 0.0
	juntas.append(_caminho_espiral(0.0, cab, ini, raio, ya, yb, voltas))
	s = 1.6
	for i in EST_SEQ.size() + 1:
		juntas.append(_caminho_espiral(s, cab, ini, raio, ya, yb, voltas))
		if i < EST_SEQ.size():
			s += float(ModelosGlacialis.BOREA_L[EST_SEQ[i]]) * 0.9
	for i in EST_SEQ.size():
		var tipo: int = EST_SEQ[i]
		var a: Vector3 = juntas[i + 1]
		var b: Vector3 = juntas[i + 2]
		var z := (b - a).normalized()
		var lado := Vector3.UP.cross(z).normalized()
		var cima := z.cross(lado).normalized()
		var g := Modelos.pivo(r, a)
		g.basis = Basis(lado, cima, z)
		ModelosGlacialis.encaixar(g, "borea_seg%d" % tipo, ms, i < 3)
		if i == 0:
			for l in [1.0, -1.0]:
				var asa := Modelos.pivo(g, Vector3(1.55 * l, 0.9, 0.9))
				asa.rotation = Vector3(-0.35, l * 0.25, l * 0.35)
				asa.scale = Vector3.ONE * 1.15
				ModelosGlacialis.encaixar(asa, "borea_asa_d" if l > 0.0 else "borea_asa_e", ms, false)
	# cauda saindo da última junta, com a ponta erguida
	var ult: Vector3 = juntas[juntas.size() - 1]
	var pen: Vector3 = juntas[juntas.size() - 2]
	var zc := (ult - pen).normalized()
	var cauda := Modelos.pivo(r, ult)
	cauda.basis = Basis.looking_at(-(zc + Vector3(0, 0.5, 0)).normalized(), Vector3.UP)
	ModelosGlacialis.encaixar(cauda, "borea_cauda", ms, false)
	# cabeça erguida, olhando para o canal (+Z) e um pouco para baixo
	var cabeca := Modelos.pivo(r, cab)
	cabeca.basis = Basis.looking_at(Vector3(0.12, -0.3, 1.0).normalized(), Vector3.UP)
	ModelosGlacialis.encaixar(cabeca, "borea_cabeca", ms, true)
	var mand := Modelos.pivo(cabeca, Vector3(0, -0.5, -0.9))
	mand.rotation.x = -0.32    # boca aberta, a sibilar
	ModelosGlacialis.encaixar(mand, "borea_mandibula", ms, false)
	return r


# =============================================================================
#  GAIOLA da elite: gaiola de cristal pendurada por corrente sobre o canal,
#  com dois Glaciais presos (malhas do glacialis.glb), luz fria dentro e um
#  farol dourado de socorro em cima.
# =============================================================================
static func gaiola(corrente: float = 40.0) -> Node3D:
	var r := Node3D.new()
	por(r, "gaiola", false)
	var piso := -2.05
	if ModelosGlacialis.disponivel():
		var a := ModelosGlacialis.glacial(1, 0, 1)
		a.position = Vector3(0.35, piso, 0.55)
		a.rotation.y = PI + 0.3
		a.scale = Vector3.ONE * 1.3
		r.add_child(a)
		var b := ModelosGlacialis.glacial(2, 1, 2)
		b.position = Vector3(-0.55, piso, -0.4)
		b.rotation.y = PI - 0.85
		b.scale = Vector3.ONE * 1.3
		r.add_child(b)
	var elo := ModelosGlacialis.malha("corrente__metal")
	if elo != null and corrente > 0.0:
		var n := int(ceil(corrente / 19.8))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = elo
		mm.instance_count = n
		for i in n:
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, 0.4 * float(i)), Vector3(0, 3.4 + 19.8 * i, 0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mats()["escuro"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_child(mmi)
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.55, 0.9, 1.0)
	luz.light_energy = 1.6
	luz.omni_range = 7.0
	luz.shadow_enabled = false
	luz.position = Vector3(0, -0.4, 0)
	r.add_child(luz)
	var farol := MeshInstance3D.new()
	farol.mesh = Modelos.quad()
	farol.material_override = ModelosGlacialis.mat_halo(Color(1.0, 0.8, 0.35), 1.6)
	farol.position = Vector3(0, 3.8, 0)
	farol.scale = Vector3.ONE * 1.6
	farol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(farol)
	var tw := farol.create_tween().set_loops()
	tw.tween_property(farol, "scale", Vector3.ONE * 2.3, 0.45)
	tw.tween_property(farol, "scale", Vector3.ONE * 1.0, 0.45)
	return r


# =============================================================================
#  PAÇO DE BÓREA (frente +Z): a menagem em espiral sobre o lago congelado
# =============================================================================
static func trono() -> Node3D:
	var r := Node3D.new()
	por(r, "trono", false, mats_trono())
	# brilho da rosácea e das pontas de cristal (sem luz dinâmica)
	for p in [[Vector3(0, 72.0, 13.5), 26.0], [Vector3(0, 125.0, -6.0), 34.0], [Vector3(-46.0, 86.0, 14.0), 16.0], [Vector3(46.0, 86.0, 14.0), 16.0]]:
		var h := MeshInstance3D.new()
		h.mesh = Modelos.quad()
		h.material_override = ModelosGlacialis.mat_halo(Color(0.45, 0.85, 1.0), 1.4)
		h.position = p[0]
		h.scale = Vector3.ONE * float(p[1])
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_child(h)
	return r


# =============================================================================
#  Vitrine: --vitrine=hd --script=res://scripts/modelos_capital_glacialis.gd --tipo=X
#  X = uma peça, "estatua", "gaiola", "trono" ou "pecas" (todas lado a lado)
# =============================================================================
static func criar(tipo: String) -> Node3D:
	match tipo:
		"estatua":
			return estatua()
		"gaiola":
			return gaiola(6.0)
		"trono":
			return trono()
		"pecas":
			var r := Node3D.new()
			var x := 0.0
			for p in ["cais", "muralha", "torre", "arco", "ponte", "lampadario", "casa0", "casa1", "estandarte", "gaiola", "pedestal"]:
				var n := Modelos.pivo(r, Vector3(x, 0, 0))
				por(n, p)
				x += 80.0 if p in ["arco", "ponte"] else 30.0
			return r
	var no := Node3D.new()
	por(no, tipo)
	return no

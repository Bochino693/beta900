class_name ModelosCapitalIgnea
## =============================================================================
##  CALDÁRIA — a capital de Ignar em Ígnea (cidadela da caldeira).
##
##  Ignar canalizou o rio de lava num canal reto entre cais de basalto, dentro
##  da caldeira de um vulcão morto, e ergueu ali a sua cidadela: muralhas com
##  talude, mata-cães e merlões em forma de chama com pontas de obsidiana,
##  bastiões que são fornalhas acesas, portais ogivais com a coroa de chamas em
##  bronze, pontes sobre o canal, o bairro das forjas dos escravos, estátuas do
##  tirano e, no lago de lava do fim, o Trono-Fornalha.
##
##  As malhas vêm de res://modelos3d/capital_ignea.glb
##  (ferramentas/esculpir/capital_ignea.py: SDF talhado, oclusão gravada nas
##  cores dos vértices). Cada nó se chama "<peça>__<campo>".
##
##  A pedra usa o shader CANTARIA (abaixo): as juntas dos blocos, as fiadas
##  desencontradas e a cor de cada bloco saem da posição no espaço do objeto
##  (nada de textura), e somem com a distância para não serrilhar.
## =============================================================================

const GLB := "res://modelos3d/capital_ignea.glb"
const PECAS := ["cais", "muralha", "torre", "arco", "ponte", "braseiro", "casa0", "casa1",
	"trono", "estandarte", "gaiola", "pedestal"]

static var _mats: Dictionary = {}
static var _sh: Shader = null


# =============================================================================
#  SHADER — cantaria de basalto (juntas, fiadas, cinza, brilho da lava)
# =============================================================================
const SH_CANTARIA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_a : source_color = vec3(0.07, 0.064, 0.064);
uniform vec3 cor_b : source_color = vec3(0.17, 0.155, 0.15);
uniform vec3 cor_junta : source_color = vec3(0.02, 0.016, 0.015);
uniform vec3 cor_cinza : source_color = vec3(0.36, 0.33, 0.31);
uniform vec3 cor_lava : source_color = vec3(1.0, 0.3, 0.05);
uniform float fiada = 1.1;
uniform float bloco = 2.2;
uniform float nivel_lava = -2.0;
uniform float brilho_baixo = 1.0;
uniform float cinza = 0.6;
uniform float brasa_juntas = 0.0;
#RUIDO
#RELEVO
varying vec3 p_obj;
varying vec3 n_obj;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	float junta = (1.0 - smoothstep(0.035, 0.035 + px * 1.5 + 0.025, a.x)) * nitidez;
	float nb = fbm3(p_obj * 0.7, 3);
	float nf = ruido3(p_obj * 8.0);
	vec3 c = mix(cor_a, cor_b, clamp((a.y - 0.5) * 0.55 * tons + nb * 0.75, 0.0, 1.0)) * (0.86 + nf * 0.2);
	// alguns blocos de basalto ferruginoso (avermelhados)
	c = mix(c, c * vec3(1.35, 0.92, 0.78), step(0.86, a.y) * 0.7 * tons);
	float quina = smoothstep(0.6, 0.86, conv);
	c = mix(c, c * 1.55 + 0.012, quina * 0.45);
	float topo = smoothstep(0.5, 0.9, normalize(wnorm).y + (nb - 0.5) * 0.5);
	c = mix(c, cor_cinza * (0.8 + nf * 0.3), topo * cinza);
	c = mix(c, cor_junta, junta * 0.9);
	ALBEDO = c;
	ROUGHNESS = clamp(0.8 + nf * 0.12 - quina * 0.15 + junta * 0.1, 0.0, 1.0);
	AO = mix(0.2, 1.0, ao) * (1.0 - junta * 0.4);
	AO_LIGHT_AFFECT = 0.5;
	float bossa = smoothstep(0.0, 0.16, a.x);
	NORMAL = relevo(NORMAL, VERTEX, bossa * 0.8 + nf * 0.18, 0.03 * nitidez + 0.004);
	float hh = max(wpos.y - nivel_lava, 0.0);
	float perto = exp(-hh / 6.0) * (0.55 - 0.45 * wnorm.y);
	float brasa = junta * brasa_juntas * (0.6 + 0.4 * sin(TIME * 1.4 + p_obj.y * 0.7 + a.z));
	EMISSION = cor_lava * (perto * brilho_baixo * 0.5 + brasa * 1.6);
}
"""


static func _shader() -> Shader:
	if _sh == null:
		_sh = Shader.new()
		_sh.code = SH_CANTARIA.replace("#RUIDO", Shaders.RUIDO).replace("#RELEVO", ModelosIgnea._RELEVO)
	return _sh


## Pedra de cantaria (material em cache pela chave).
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
		"pedra": cantaria("pedra"),
		"bronze": Modelos.shader_mat("metal_nobre", {"cor": Color(0.6, 0.37, 0.17), "cor_patina": Color(0.045, 0.035, 0.03),
			"metal": 0.95, "rugos": 0.3, "emissao": 0.05, "patina_qtd": 1.0}),
		"obsidiana": ModelosIgnea.mat_cache("cap_obsidiana", "obsidiana", {"escala": 0.5, "borda": 1.1}),
		"magma": ModelosIgnea.mat_cache("cap_magma", "magma", {"energia": 5.5, "casca": 0.18, "fluxo": 0.45}),
		"ferro": ModelosIgnea.mats_padrao()["escuro"],
		"tecido": ModelosIgnea.mat_cache("cap_tecido", "tecido", {"cor": Color(0.34, 0.04, 0.028), "cor_queimado": Color(0.025, 0.012, 0.01)}),
	}
	_mats["_campos"] = d
	return d


## O trono tem blocos maiores (ciclópicos) e juntas que brilham com a fornalha.
static func mats_trono() -> Dictionary:
	if _mats.has("_trono"):
		return _mats["_trono"]
	var d: Dictionary = mats().duplicate()
	d["pedra"] = cantaria("trono", {"fiada": 2.6, "bloco": 5.2, "brasa_juntas": 0.35, "cinza": 0.45})
	_mats["_trono"] = d
	return d


static func malhas() -> Dictionary:
	return Modelos.malhas_glb(GLB)


static func disponivel() -> bool:
	return malhas().has("muralha__pedra")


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
		var m: Material = extra.get(campo, base.get(campo, base["pedra"]))
		var mi := Modelos.parte(pai, hi[nome], m)
		mi.name = s
		if not sombra:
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
		# chamas pequenas de obsidiana e brasas não precisam de sombra
		var sb := sombra and campo == "pedra"
		var mi := fase.multimesh(raiz, hi[nome], extra.get(campo, base.get(campo, base["pedra"])), transforms, [], sb)
		if alcance > 0.0:
			mi.visibility_range_end = alcance
			mi.visibility_range_end_margin = 40.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


# =============================================================================
#  ESTÁTUA de Ignar: o tirano em bronze negro, de braço erguido, saindo de um
#  anel de chamas sobre o pedestal (malhas do chefe, do ignea.glb).
# =============================================================================
static func mats_estatua() -> Dictionary:
	if _mats.has("_estatua"):
		return _mats["_estatua"]
	var bronze := Modelos.shader_mat("metal_nobre", {"cor": Color(0.42, 0.27, 0.13), "cor_patina": Color(0.035, 0.028, 0.025),
		"metal": 0.9, "rugos": 0.38, "emissao": 0.03, "patina_qtd": 1.0})
	var brasa := ModelosIgnea.mat_cache("cap_estatua_brasa", "magma", {"energia": 4.0, "casca": 0.45, "fluxo": 0.2})
	var d := {
		"crosta": bronze, "chifre": bronze, "obsidiana": bronze, "magma": bronze, "fraco": bronze,
		"coroa": brasa, "olho": Modelos.brilho(Color(1.0, 0.6, 0.2), 6.0), "nucleo": brasa,
	}
	_mats["_estatua"] = d
	return d


static func estatua() -> Node3D:
	var r := Node3D.new()
	por(r, "pedestal", true)
	var hi := ModelosIgnea.malhas()
	if not hi.has("ignar_torso__crosta"):
		return r
	var ms := mats_estatua()
	var corpo := Modelos.pivo(r)
	var esc := 1.9
	corpo.scale = Vector3.ONE * esc
	var aabb := (hi["ignar_torso__crosta"] as Mesh).get_aabb()
	# a cintura afunda no anel de chamas do pedestal (topo em y=8)
	corpo.position = Vector3(0, 8.0 - (aabb.position.y + aabb.size.y * 0.12) * esc, 0)
	corpo.rotation.y = PI      # o rosto (-Z do modelo) para +Z: o pedestal gira para o canal
	ModelosIgnea.por(corpo, hi, "ignar_torso", ms)
	ModelosIgnea.por(Modelos.pivo(corpo, ModelosIgnea.IG_NUC), hi, "ignar_nucleo", ms, false)
	ModelosIgnea.por(Modelos.pivo(corpo, ModelosIgnea.IG_NUC), hi, "ignar_grade", ms)
	ModelosIgnea.por(Modelos.pivo(corpo, ModelosIgnea.IG_CAB), hi, "ignar_cabeca", ms)
	for lado in [1.0, -1.0]:
		var suf := "_d" if lado > 0.0 else "_e"
		var omb := Modelos.pivo(corpo, Vector3(ModelosIgnea.IG_OMB.x * lado, ModelosIgnea.IG_OMB.y, ModelosIgnea.IG_OMB.z))
		ModelosIgnea.por(omb, hi, "ignar_braco" + suf, ms)
		ModelosIgnea.por(Modelos.pivo(omb, Vector3(ModelosIgnea.IG_GEMA.x * lado, ModelosIgnea.IG_GEMA.y, ModelosIgnea.IG_GEMA.z)), hi, "ignar_gema", ms, false)
		var cot := Modelos.pivo(omb, Vector3(ModelosIgnea.IG_COT.x * lado, ModelosIgnea.IG_COT.y, ModelosIgnea.IG_COT.z))
		ModelosIgnea.por(cot, hi, "ignar_antebraco" + suf, ms)
		ModelosIgnea.por(Modelos.pivo(cot, Vector3(ModelosIgnea.IG_PUL.x * lado, ModelosIgnea.IG_PUL.y, ModelosIgnea.IG_PUL.z)), hi, "ignar_mao" + suf, ms)
		if lado > 0.0:
			# braço direito erguido, punho fechado para o céu
			omb.rotation = Vector3(-2.2, 0.0, 0.35)
			cot.rotation = Vector3(-0.5, 0.0, 0.0)
		else:
			omb.rotation = Vector3(-0.25, 0.0, -0.2)
			cot.rotation = Vector3(-0.9, 0.0, 0.0)
	return r


# =============================================================================
#  GAIOLA da elite: gaiola de bronze pendurada por corrente, com dois Ígneos
#  presos (malhas da prisão do ignea.glb), brasa dentro e farol de socorro.
# =============================================================================
static func gaiola(corrente: float = 40.0) -> Node3D:
	var r := Node3D.new()
	por(r, "gaiola", false)
	var hi := ModelosIgnea.malhas()
	var piso := -2.05
	if hi.has("prisao_igneo0__pele"):
		var a := Modelos.pivo(r, Vector3(0.3, piso, 0.75))
		a.rotation.y = PI + 0.25
		ModelosIgnea.por(a, hi, "prisao_igneo0", {}, false)
		var b := Modelos.pivo(r, Vector3(-0.6, piso, -0.35))
		b.rotation.y = PI - 0.8
		ModelosIgnea.por(b, hi, "prisao_igneo1", {}, false)
	var elo := hi.get("prisao_elo__metal", null) as Mesh
	if elo != null and corrente > 0.0:
		var passo := 0.3
		var n := int(corrente / passo)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = elo
		mm.instance_count = n
		for i in n:
			var bs := Basis(Vector3.UP, (PI * 0.5) * float(i % 2)) * Basis.from_scale(Vector3.ONE * 1.25)
			mm.set_instance_transform(i, Transform3D(bs, Vector3(0, 3.35 + i * passo, 0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mats()["ferro"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_child(mmi)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.5, 0.18)
	luz.light_energy = 1.5
	luz.omni_range = 7.0
	luz.shadow_enabled = false
	luz.position = Vector3(0, -0.5, 0)
	r.add_child(luz)
	var farol := MeshInstance3D.new()
	farol.mesh = Modelos.quad()
	farol.material_override = ModelosIgnea.material("clarao", {"cor": Color(1.0, 0.7, 0.3), "energia": 1.3})
	farol.position = Vector3(0, 3.2, 0)
	farol.scale = Vector3.ONE * 1.4
	farol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(farol)
	var tw := farol.create_tween().set_loops()
	tw.tween_property(farol, "scale", Vector3.ONE * 2.0, 0.45)
	tw.tween_property(farol, "scale", Vector3.ONE * 0.9, 0.45)
	return r


# =============================================================================
#  TRONO-FORNALHA (frente +Z): zigurate com a coroa de Ignar e fumaça
# =============================================================================
static func trono() -> Node3D:
	var r := Node3D.new()
	por(r, "trono", false, mats_trono())
	return r


# =============================================================================
#  Vitrine: --vitrine=hd --script=res://scripts/modelos_capital_ignea.gd --tipo=X
#  X = uma peça, "estatua", "gaiola" ou "pecas" (todas lado a lado)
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
			for p in ["cais", "muralha", "torre", "arco", "ponte", "braseiro", "casa0", "casa1", "estandarte", "gaiola", "pedestal"]:
				var n := Modelos.pivo(r, Vector3(x, 0, 0))
				por(n, p)
				x += 80.0 if p in ["arco", "ponte"] else 30.0
			return r
	var no := Node3D.new()
	por(no, tipo)
	return no

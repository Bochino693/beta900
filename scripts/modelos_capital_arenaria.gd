class_name ModelosCapitalArenaria
extends RefCounted
## =============================================================================
##  GALÁXIA X — SERAKHET, a Necrópole das Esferas (capital de Arenária).
##
##  Kheprax, o Escaravelho-Rei, diz que é ele quem ROLA O SOL pelo céu, e a
##  sua capital repete o gesto: tudo nela é esfera. Túmulos-esfera de arenito
##  meio enterrados nas encostas, cintados de bronze e fechados por uma roda de
##  pedra; pontes de contas (esferas de pedra enfiadas numa haste de bronze)
##  atravessando o cânion; uma avenida de escaravelhos de pedra que seguram o
##  sol de ouro; o Portão das Patas (duas patas dianteiras de bronze, tíbias
##  dentadas de escavador, erguendo a Esfera Solar) e, no coração, a Esfera do
##  Trono: o palácio-esfera plantado em seis patas, com a coroa de chifres.
##
##  Malhas: modelos3d/capital_arenaria.glb (ferramentas/esculpir/
##  capital_arenaria.py; oclusão em COLOR.r, convexidade em COLOR.g). Cada nó
##  é "<peça>__<campo>"; frente = -Z (gire PI para encarar a nave).
##  Campos: pedra, bronze, ouro, lapis, sol.
##
##  Materiais: reusa os shaders de Arenária (ModelosArenaria: arenito com
##  glifos, bronze com pátina e ouro). Shader próprio:
##    BRASA  brasa/luz solar viva nas janelas, portas e braseiros: núcleo
##           branco-dourado, borda alaranjada, cintilação lenta por instância
##
##  A prisão da elite (sarcófago DOURADO com a nobreza arenita) usa as peças
##  do sarcófago de Arenária com o casco trocado para ouro e lápis.
## =============================================================================

const GLB := "res://modelos3d/capital_arenaria.glb"
const PECAS := ["portao", "esfera", "estatua", "ponte", "incensario", "coluna", "trono"]
## Arco da ponte de contas (unidades da peça, igual ao capital_arenaria.py):
## eixo y = alt * (1 - (x / semi)^2); contas de raio ~2,5 (pés) a ~1,7 (alto).
const PONTE := {"semi": 14.0, "alt": 12.0}

static var _mats := {}
static var _shader_brasa: Shader = null

const BRASA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_borda : source_color = vec3(1.0, 0.36, 0.06);
uniform vec3 cor_miolo : source_color = vec3(1.0, 0.86, 0.5);
uniform float energia = 3.2;
#RUIDO
varying vec3 p_obj;
varying vec3 p_mundo;
void vertex() {
	p_obj = VERTEX;
	p_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float n = fbm3(p_obj * 3.0 + vec3(0.0, TIME * 0.4, 0.0), 3);
	float pisca = 0.82 + 0.18 * sin(TIME * 2.3 + p_mundo.x * 0.21 + p_mundo.z * 0.17 + n * 3.0);
	vec3 c = mix(cor_borda, cor_miolo, smoothstep(0.25, 0.85, nv * 0.7 + n * 0.5));
	ALBEDO = c * 0.25;
	ROUGHNESS = 0.3;
	EMISSION = c * energia * pisca;
}
"""


static func material(nome: String) -> Material:
	if _mats.has(nome):
		return _mats[nome]
	var b := ModelosArenaria.mats()
	var m: Material = null
	match nome:
		"pedra":
			# arenito claro da necrópole, com glifos pintados
			m = ModelosArenaria.material("arenito", {"cor_a": Color(0.8, 0.55, 0.33), "cor_b": Color(0.94, 0.75, 0.52),
					"cor_c": Color(0.5, 0.27, 0.15), "glifos": 1.0, "escala_glifos": 1.4, "areia": 0.45, "tinta": 0.6})
		"bronze":
			m = b["bronze"]
		"ouro":
			m = b["ouro"]
		"lapis":
			m = b["lapis"]
		"sol":
			if _shader_brasa == null:
				_shader_brasa = Shader.new()
				_shader_brasa.code = BRASA.replace("#RUIDO", Shaders.RUIDO)
			var sm := ShaderMaterial.new()
			sm.shader = _shader_brasa
			m = sm
		_:
			m = b["bronze"]
	_mats[nome] = m
	return m


static func mats() -> Dictionary:
	return {"pedra": material("pedra"), "bronze": material("bronze"), "ouro": material("ouro"),
			"lapis": material("lapis"), "sol": material("sol")}


static func hd() -> Dictionary:
	return Modelos.malhas_glb(GLB)


static func tem_glb() -> bool:
	return hd().has("portao__bronze") and ModelosArenaria.tem_glb()


static func malha(nome: String) -> Mesh:
	var h := hd()
	return h[nome] if h.has(nome) else null


static func campos(peca: String) -> Array:
	var r: Array = []
	var p := peca + "__"
	for nome in hd():
		var s := String(nome)
		if s.begins_with(p):
			r.append(s.substr(p.length()))
	r.sort()
	return r


## Uma peça inteira num pivô. fim > 0: some além dessa distância.
static func montar(peca: String, sombra: bool = false, fim: float = 0.0) -> Node3D:
	var r := Node3D.new()
	r.name = peca
	var m := mats()
	for campo in campos(peca):
		var mi := MeshInstance3D.new()
		mi.mesh = malha(peca + "__" + campo)
		mi.material_override = m.get(campo, m["pedra"])
		mi.name = campo
		var faz_sombra: bool = sombra and campo != "sol" and Game.sombras_ativas()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if faz_sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if fim > 0.0:
			mi.visibility_range_end = fim
			mi.visibility_range_end_margin = 20.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		r.add_child(mi)
	return r


## Muitas cópias de uma peça: um MultiMesh por campo.
static func multimesh(pai: Node3D, peca: String, transforms: Array, sombra: bool = false, fim: float = 0.0) -> void:
	if transforms.is_empty():
		return
	var m := mats()
	for campo in campos(peca):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = malha(peca + "__" + campo)
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m.get(campo, m["pedra"])
		mi.name = peca + "_" + campo
		var faz_sombra: bool = sombra and campo != "sol" and Game.sombras_ativas()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if faz_sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if fim > 0.0:
			mi.visibility_range_end = fim
			mi.visibility_range_end_margin = 20.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		pai.add_child(mi)


## Altura (unidades da peça) da borda de baixo das contas da ponte em x.
static func vao_ponte(x: float) -> float:
	var semi := float(PONTE["semi"])
	var u := minf(absf(x) / semi, 1.0)
	return float(PONTE["alt"]) * (1.0 - u * u) - (1.75 + 0.75 * u)


## Corrente de elos (do glb de Arenária) de "de" até "ate" (local ao pai).
static func corrente(pai: Node3D, de: Vector3, ate: Vector3, mat: Material) -> void:
	var elo := ModelosArenaria.malha("elo", "ferro")
	if elo == null:
		return
	var n := maxi(1, int(de.distance_to(ate) / 0.62))
	var tfs: Array = []
	for i in n:
		var p := de.lerp(ate, (float(i) + 0.5) / n)
		tfs.append(Transform3D(Basis(Vector3.UP, PI * 0.5 * (i % 2)), p))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = elo
	mm.instance_count = tfs.size()
	for i in tfs.size():
		mm.set_instance_transform(i, tfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)


## Sarcófago DOURADO da nobreza arenita (prisão da elite), pendurado por uma
## corrente de "corda" metros. Mesmo pivô do sarcófago comum.
static func sarcofago_dourado(corda: float = 10.0) -> Node3D:
	var r := Node3D.new()
	r.name = "SarcofagoDourado"
	var b := ModelosArenaria.mats()
	var m: Dictionary = b.duplicate()
	m["bronze"] = b["ouro"]
	m["escuro"] = b["lapis"]
	ModelosArenaria.encaixar(r, "sarcofago_caixa", m)
	var dobra := Modelos.pivo(r, Vector3(-0.86, 0.0, -0.44))
	dobra.rotation.y = 1.2
	var tampa := Modelos.pivo(dobra, Vector3.ZERO)
	ModelosArenaria.encaixar(tampa, "sarcofago_tampa", m)
	var preso := Modelos.pivo(r, Vector3(0, -1.76, -0.04 + 0.34 * 1.15))
	preso.scale = Vector3.ONE * 1.15
	ModelosArenaria.encaixar(preso, "arenita_f" if randf() < 0.5 else "arenita", ModelosArenaria.mats_povo(false))
	corrente(r, Vector3(0, 3.35, 0), Vector3(0, 3.35 + corda, 0), b["ouro"])
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.78, 0.35)
	luz.light_energy = 1.8
	luz.omni_range = 8.0
	luz.position = Vector3(0, 0.6, -1.4)
	r.add_child(luz)
	return r


## Braseiro-gaiola pendurado (obstáculo): argola no topo (y = 2,05).
static func braseiro(corda: float = 0.0) -> Node3D:
	var r := Node3D.new()
	r.name = "Braseiro"
	r.add_child(montar("incensario"))
	if corda > 0.0:
		corrente(r, Vector3(0, 2.2, 0), Vector3(0, 2.2 + corda, 0), material("bronze"))
	return r


## Compila os materiais da capital atrás do fade (cópias pequenas).
static func aquecer() -> Node3D:
	var r := Node3D.new()
	r.name = "AquecerSerakhet"
	if not tem_glb():
		return r
	var x := 0.0
	for peca in ["esfera", "estatua", "incensario"]:
		var n := montar(peca)
		n.scale = Vector3.ONE * 0.2
		n.position = Vector3(x, 0, 0)
		r.add_child(n)
		x += 3.0
	var s := sarcofago_dourado(1.0)
	s.scale = Vector3.ONE * 0.3
	s.position = Vector3(x, 0, 0)
	r.add_child(s)
	return r

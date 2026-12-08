class_name ModelosMar
## =============================================================================
##  Cenário do fundo do mar esculpido (rochas, pilares, arco, corais, anêmona,
##  alga gigante, baleia-leviatã e naufrágio). As malhas vêm de
##  res://modelos3d/mar.glb, gerado por ferramentas/esculpir/mar.py; cada nó do
##  .glb se chama "<peça>__<campo>" e já está em metros (frente = -Z, cima = +Y).
##
##  PEÇAS PEQUENAS (para MultiMesh: 1 material, até ~6k triângulos cada)
##    rocha0..rocha3   raio ~1 (y de -0.75 a ~0.9). 0 matacão, 1 laje em
##                     camadas, 2 bloco anguloso, 3 coluna alta partida.
##                     Base plana em y = -0.75: com escala s, ponha a origem
##                     em chão + 0.6 * s (afunda um pouco no leito).
##    coral_ramo0..2   base em y = 0, altura 2.2–2.9, largura ~3.
##                     0 chifre-de-veado, 1 chifre-de-alce (palmas), 2 vaso.
##    coral_cerebro    domo de base chata em y = 0, raio ~1.5, altura 1.1.
##    coral_leque      gorgônia: leque plano em XY (espessura 0.24 em Z),
##                     base em y = 0, altura 2.9, largura 4.4.
##    anemona          base em y = 0, altura 1.15, coroa com raio ~0.8.
##    alga             alga gigante normalizada: y de 0 a 1 (escala UNIFORME
##                     = altura desejada; com s = 20 o caule tem ~8 cm e as
##                     folhas ~0.6 x 2.4 m). Face única: o material é
##                     cull_disabled e balança pelo y do objeto.
##  Corais e anêmona aceitam cor por instância (MultiMesh com cores): o
##  vértice traz só a oclusão (cinza), a instância dá a cor.
##
##  PEÇAS GRANDES (um MeshInstance3D cada, até 60k triângulos)
##    pilar(0|1)    agulha de rocha: base em y = 0, altura ~61, raio 6 -> 3.
##    arco()        arco natural: pernas em x = ±20, pés em y = 0, vão até
##                  y ~30, topo ~36, espessura z ±6.5.
##    naufragio()   nave de guerra antiga partida em duas, ~48 m (z de -25 a
##                  +23, x de -15 a +10, altura 7.6), base em y = 0. Campos
##                  casco + luz (janelas acesas).
##    baleia()      leviatã de ~41 m (nariz em -Z, z de -21 a +20.4, largura
##                  28 com as nadadeiras), origem no centro do corpo (nada
##                  no meio da água). A cauda está num pivô em z = +6:
##                  meta "anim_cauda"; animar_baleia(no, t) faz o nado.
##
##  Uso típico (numa fase):
##    var xf: Array = []   # Transform3D de cada rocha
##    xf.append(Transform3D(Basis(Vector3.UP, ang).scaled(Vector3.ONE * s), Vector3(x, chao + 0.6 * s, z)))
##    ModelosMar.multimesh(raiz, ModelosMar.malha("rocha2"), ModelosMar.mat_rocha(), xf)
##    ModelosMar.multimesh(raiz, ModelosMar.malha("coral_ramo0"), ModelosMar.mat_coral(), xf_corais, cores)
##    ModelosMar.multimesh(raiz, ModelosMar.malha("alga"), ModelosMar.mat_alga(), xf_algas, [], false)
##    var nav := ModelosMar.naufragio(); raiz.add_child(nav); nav.position = Vector3(x, chao, z)
##  Todas as funções devolvem null (ou false em disponivel()) sem o .glb.
## =============================================================================

const GLB := "res://modelos3d/mar.glb"
const ROCHAS := ["rocha0", "rocha1", "rocha2", "rocha3"]
const CORAIS := ["coral_ramo0", "coral_ramo1", "coral_ramo2", "coral_cerebro", "coral_leque"]
## Cores de coral sugeridas para as instâncias (tons de recife alienígena).
const CORES_CORAL := [
	Color(0.95, 0.42, 0.36), Color(0.98, 0.62, 0.3), Color(0.72, 0.36, 0.86),
	Color(0.36, 0.8, 0.74), Color(0.95, 0.8, 0.5), Color(0.9, 0.3, 0.55),
]

static var _mats: Dictionary = {}


## O .glb do mar foi gerado e importado?
static func disponivel() -> bool:
	return Modelos.malhas_glb(GLB).has("rocha0__rocha")


## Malha de uma peça pequena ("rocha0", "coral_leque", "anemona", "alga"...)
## ou de um nó qualquer do .glb pelo nome completo ("baleia__olho").
static func malha(peca: String) -> Mesh:
	var hi := Modelos.malhas_glb(GLB)
	if hi.has(peca):
		return hi[peca]
	var prefixo := peca + "__"
	for nome in hi:
		if String(nome).begins_with(prefixo):
			return hi[nome]
	return null


static func malha_rocha(variante: int) -> Mesh:
	return malha(ROCHAS[posmod(variante, ROCHAS.size())])


# -----------------------------------------------------------------------------
#  Materiais (em cache: todas as instâncias dividem o mesmo)
# -----------------------------------------------------------------------------
## Rocha: tons em camadas, quinas claras (convexidade gravada), vida escura
## nas fendas (oclusão gravada) e sedimento nas faces voltadas para cima.
## escala: frequência do desenho por unidade do objeto (rochas pequenas 1.0,
## pilares/arco ~0.2 porque estão em metros de verdade).
static func mat_rocha(escala: float = 1.0, sedimento: float = 0.55, cor_a: Color = Color(0.36, 0.35, 0.33), cor_b: Color = Color(0.12, 0.13, 0.14)) -> ShaderMaterial:
	return _shader("rocha", ROCHA, {"escala": escala, "sedimento": sedimento, "cor_a": cor_a, "cor_b": cor_b})


## Coral: a cor vem da instância (MultiMesh com cores) ou de "cor" (sem
## cores por instância). Pontas (convexas) mais claras e com brilho fraco.
static func mat_coral(cor: Color = Color.WHITE, brilho: float = 0.35) -> ShaderMaterial:
	return _shader("coral", CORAL, {"cor": cor, "brilho": brilho})


## Anêmona: tentáculos balançam (y > 0.5 do objeto), pontas acesas.
static func mat_anemona(cor: Color = Color.WHITE, brilho: float = 0.6) -> ShaderMaterial:
	return _shader("anemona", ANEMONA, {"cor": cor, "brilho": brilho})


## Alga gigante: dupla face, balança pelo y normalizado da malha (0..1).
static func mat_alga(forca: float = 1.0) -> ShaderMaterial:
	return _shader("alga", ALGA, {"forca": forca})


## Pele do leviatã (shader "pele" do jogo: lê oclusão/convexidade gravadas).
static func mat_pele() -> ShaderMaterial:
	return Modelos.shader_mat("pele", {"cor_clara": Color(0.44, 0.52, 0.58), "cor_escura": Color(0.12, 0.16, 0.21),
		"cor_vinco": Color(0.03, 0.06, 0.09), "cor_veios": Color(0.3, 0.95, 1.0), "veios": 0.1, "borda": 0.08, "escala": 0.35})


## Casco do naufrágio (shader "casco" do jogo): metal velho, tinta gasta,
## fuligem nos vincos. As chapas e juntas já estão na geometria.
static func mat_casco() -> ShaderMaterial:
	return Modelos.shader_mat("casco", {"cor": Color(0.36, 0.4, 0.38), "cor_ventre": Color(0.22, 0.26, 0.25),
		"cor_metal": Color(0.5, 0.44, 0.36), "metal": 0.3, "rugos": 0.72, "desgaste": 1.1, "sujeira": 1.0,
		"paineis": 0.15, "escala_painel": 0.9, "variacao": 0.12})


static func mat_luz() -> StandardMaterial3D:
	return Modelos.brilho(Color(0.35, 1.0, 0.88), 2.4)


static func mat_olho() -> StandardMaterial3D:
	return Modelos.brilho(Color(0.45, 1.0, 0.95), 3.0)


static func _shader(chave: String, codigo: String, params: Dictionary) -> ShaderMaterial:
	var k := chave + str(params)
	if _mats.has(k):
		return _mats[k]
	if not _mats.has("shader_" + chave):
		var s := Shader.new()
		s.code = codigo.replace("#RUIDO", RUIDO)
		_mats["shader_" + chave] = s
	var m := ShaderMaterial.new()
	m.shader = _mats["shader_" + chave]
	for p in params:
		m.set_shader_parameter(p, params[p])
	_mats[k] = m
	return m


# -----------------------------------------------------------------------------
#  MultiMesh
# -----------------------------------------------------------------------------
## Espalha uma peça pequena: xforms = Array de Transform3D; cores (opcional)
## = Array de Color repetida em ciclo (liga as cores por instância).
static func multimesh(pai: Node3D, malha_: Mesh, material: Material, xforms: Array, cores: Array = [], sombra: bool = true) -> MultiMeshInstance3D:
	if malha_ == null or xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cores.is_empty()
	mm.mesh = malha_
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, cores[i % cores.size()])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	if not sombra:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mmi)
	return mmi


# -----------------------------------------------------------------------------
#  Peças grandes
# -----------------------------------------------------------------------------
static func pilar(variante: int) -> Node3D:
	return _peca("pilar%d" % posmod(variante, 2), {"rocha": mat_rocha(0.22, 0.45)})


static func arco() -> Node3D:
	return _peca("arco", {"rocha": mat_rocha(0.2, 0.5)})


static func naufragio() -> Node3D:
	return _peca("naufragio", {"casco": mat_casco(), "luz": mat_luz()})


## Leviatã: corpo + cauda num pivô na junta (z = +6). meta "anim_cauda".
static func baleia() -> Node3D:
	var r := _peca("baleia", {"pele": mat_pele(), "olho": mat_olho()})
	if r == null:
		return null
	var cauda := Node3D.new()
	cauda.name = "cauda"
	cauda.position = Vector3(0, 0, 6)
	r.add_child(cauda)
	_encaixar(cauda, "baleia_cauda", {"pele": mat_pele()})
	r.set_meta("anim_cauda", cauda)
	r.set_meta("virar", true)
	return r


## Nado do leviatã: a cauda sobe e desce (pivô em X) e o corpo acompanha de
## leve, em fase oposta. t = tempo em segundos.
static func animar_baleia(b: Node3D, t: float, ritmo: float = 0.55) -> void:
	if b == null or not b.has_meta("anim_cauda"):
		return
	var cauda: Node3D = b.get_meta("anim_cauda")
	cauda.rotation.x = sin(t * ritmo * TAU) * 0.2
	b.rotation.x = sin(t * ritmo * TAU + PI) * 0.025


static func _peca(peca: String, mats: Dictionary) -> Node3D:
	var hi := Modelos.malhas_glb(GLB)
	var tem := false
	for nome in hi:
		if String(nome).begins_with(peca + "__"):
			tem = true
			break
	if not tem:
		return null
	var r := Node3D.new()
	r.name = peca
	_encaixar(r, peca, mats)
	return r


static func _encaixar(pai: Node3D, peca: String, mats: Dictionary) -> void:
	var hi := Modelos.malhas_glb(GLB)
	var prefixo := peca + "__"
	for nome in hi:
		var s := String(nome)
		if not s.begins_with(prefixo):
			continue
		var campo := s.substr(prefixo.length())
		var mi := MeshInstance3D.new()
		mi.name = s
		mi.mesh = hi[nome]
		mi.material_override = mats.get(campo, mats.values()[0])
		if campo == "luz" or campo == "olho":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pai.add_child(mi)


# -----------------------------------------------------------------------------
#  Shaders próprios do cenário
# -----------------------------------------------------------------------------
const RUIDO := """
float hash_m(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}
float ruido_m(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash_m(i), hash_m(i + vec3(1, 0, 0)), u.x), mix(hash_m(i + vec3(0, 1, 0)), hash_m(i + vec3(1, 1, 0)), u.x), u.y),
		mix(mix(hash_m(i + vec3(0, 0, 1)), hash_m(i + vec3(1, 0, 1)), u.x), mix(hash_m(i + vec3(0, 1, 1)), hash_m(i + vec3(1, 1, 1)), u.x), u.y), u.z);
}
float fbm_m(vec3 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += ruido_m(p) * a;
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s / 0.9375;
}
"""

const ROCHA := """
shader_type spatial;
render_mode diffuse_burley;
uniform vec3 cor_a : source_color = vec3(0.36, 0.35, 0.33);
uniform vec3 cor_b : source_color = vec3(0.12, 0.13, 0.14);
uniform vec3 cor_sedimento : source_color = vec3(0.45, 0.42, 0.34);
uniform float sedimento = 0.55;
uniform vec3 cor_vida : source_color = vec3(0.1, 0.26, 0.2);
uniform float vida = 0.4;
uniform float escala = 1.0;
uniform float estratos = 0.5;
#RUIDO
varying vec3 p_obj;
varying vec3 n_mundo;
varying vec3 semente;
void vertex() {
	p_obj = VERTEX;
	n_mundo = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	semente = MODEL_MATRIX[3].xyz;
}
void fragment() {
	// cor do vértice: R = oclusão gravada, G = convexidade
	float ao = COLOR.r;
	float conv = COLOR.g;
	vec3 p = p_obj * escala + fract(semente * 0.0137) * 37.0;
	float n = fbm_m(p * 2.0);
	float fino = ruido_m(p * 17.0);
	float faixa = 0.5 + 0.5 * sin(p_obj.y * escala * 11.0 + n * 3.5);
	vec3 c = mix(cor_b, cor_a, smoothstep(0.3, 0.72, n));
	c *= mix(1.0, 0.8 + 0.32 * faixa, estratos);
	c *= 0.84 + fino * 0.26;
	c = mix(c, c * 1.35 + 0.03, smoothstep(0.62, 0.86, conv));
	c = mix(c, cor_vida, vida * smoothstep(0.8, 0.35, ao) * smoothstep(0.35, 0.6, n));
	float cima = normalize(n_mundo).y;
	c = mix(c, cor_sedimento * (0.9 + fino * 0.2), sedimento * smoothstep(0.5, 0.85, cima + (n - 0.5) * 0.5));
	ALBEDO = c;
	AO = mix(0.2, 1.0, ao);
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = 0.9;
	SPECULAR = 0.35;
}
"""

const CORAL := """
shader_type spatial;
render_mode diffuse_burley;
uniform vec3 cor : source_color = vec3(1.0);
uniform float brilho = 0.35;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	// COLOR.rgb = oclusão (cinza) x cor da instância; COLOR.a = convexidade
	vec3 base = COLOR.rgb * cor;
	float conv = COLOR.a;
	float pol = ruido_m(p_obj * 38.0);
	float ponta = smoothstep(0.58, 0.9, conv);
	vec3 c = base * (0.82 + pol * 0.3);
	c = mix(c, min(c * 1.45 + 0.06, vec3(1.0)), ponta);
	ALBEDO = c;
	ROUGHNESS = 0.62;
	SPECULAR = 0.4;
	EMISSION = base * brilho * (0.15 + 0.85 * ponta);
	BACKLIGHT = base * 0.25;
}
"""

const ANEMONA := """
shader_type spatial;
render_mode diffuse_burley;
uniform vec3 cor : source_color = vec3(1.0);
uniform float brilho = 0.6;
varying float h;
varying float conv;
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float fase = base.x * 0.37 + base.z * 0.23;
	h = max(VERTEX.y - 0.5, 0.0);
	float k = h * h;
	VERTEX.x += sin(TIME * 1.3 + fase + VERTEX.z * 5.0) * k * 0.35;
	VERTEX.z += cos(TIME * 1.1 + fase + VERTEX.x * 5.0) * k * 0.3;
	conv = COLOR.a;
}
void fragment() {
	vec3 base = COLOR.rgb * cor;
	float ponta = smoothstep(0.25, 0.6, h);
	vec3 c = mix(base * 0.55, min(base * 1.4 + 0.05, vec3(1.0)), smoothstep(0.0, 0.45, h));
	ALBEDO = c;
	ROUGHNESS = 0.5;
	EMISSION = base * brilho * ponta * (0.6 + 0.4 * conv);
	BACKLIGHT = base * 0.4;
}
"""

const ALGA := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform vec3 cor_base : source_color = vec3(0.1, 0.15, 0.05);
uniform vec3 cor_ponta : source_color = vec3(0.55, 0.5, 0.16);
uniform float forca = 1.0;
varying float k;
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	k = clamp(VERTEX.y, 0.0, 1.0);
	float fase = base.x * 0.21 + base.z * 0.13;
	float curva = k * k;
	VERTEX.x += sin(TIME * 0.7 + fase + k * 2.5) * curva * 0.07 * forca;
	VERTEX.z += cos(TIME * 0.5 + fase * 1.3 + k * 1.8) * curva * 0.05 * forca;
}
void fragment() {
	float ao = COLOR.r;
	ALBEDO = mix(cor_base, cor_ponta, smoothstep(0.0, 1.0, k)) * mix(0.35, 1.0, ao);
	ROUGHNESS = 0.5;
	SPECULAR = 0.35;
	BACKLIGHT = vec3(0.35, 0.42, 0.12);
}
"""

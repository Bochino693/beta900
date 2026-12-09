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


# =============================================================================
#  FAUNA DO MAR ABERTO E RUÍNAS DE TALASSOR (res://modelos3d/mar_fauna.glb,
#  gerado por ferramentas/esculpir/mar_fauna.py). Cada peça vem numa malha
#  só ("<peça>__pal") com uma tinta por vértice (alfa = índice da tinta) e
#  uma versão leve ("<peça>_lod__pal") para longe. Frente = -Z, cima = +Y.
#
#    baleia_ciborgue   ~33 m (z -16.9..16.5). Pele + armadura de placas
#                      chanfradas, cintas, olho ciborgue, reatores, luzes.
#    tubarao[_ciborgue] ~7.4 m (z -3.7..3.7).
#    manta             envergadura 16 m (x ±8), cauda até z = 11.8.
#    agua_viva_g       sino de 8 m (y -9..2.4) + "__fios" (36 filamentos
#                      de 14–24 m, tinta de luz, shader aditivo próprio).
#    lula              manto de 15 m (ponta em z = -15.2), coroa em z ~1.9;
#                      8 braços ("lula_braco", 9.6 m ao longo de +Z) e 2
#                      tentáculos ("lula_tentaculo", 16.8 m) encaixam na
#                      coroa (LULA_* abaixo; mesmos números do escultor).
#    serpente          ~76 m (cabeça em -Z).
#    peixe_cardume     ~1 m (MultiMesh com shader de cardume).
#    elo, cabo_pesado  corrente (elo 0.54 m em Y) e cabo de 10 m (y 0..10).
#    pilone            pilone octogonal partido de Talassor, base y = 0,
#                      altura ~39, raio 5.3.
#    arco_talassor     anel-portal partido no plano XY, raio 20, pés em
#                      y = -12 (o vão de baixo fica aberto).
#  Tintas: 0 pele, 1 placa, 2 metal, 3 ouro, 4 luz, 5 olho, 6 pele2, 7 osso.
# =============================================================================
const GLB_FAUNA := "res://modelos3d/mar_fauna.glb"
const LULA_BRACOS := [22.5, 67.5, 112.5, 157.5, 202.5, 247.5, 292.5, 337.5]
const LULA_TENTACULOS := [160.0, -160.0]
const LULA_COROA_Z := 1.85
const LULA_COROA_R := 0.62

## Tintas de cada espécie (cores lineares do shader FAUNA).
const PALETAS := {
	"baleia": {"pele_dorso": Color(0.075, 0.1, 0.13), "pele_ventre": Color(0.42, 0.45, 0.47), "pele_mancha": Color(0.2, 0.24, 0.26),
		"manchas": 0.55, "pele2": Color(0.42, 0.36, 0.36), "placa": Color(0.1, 0.12, 0.13), "metal": Color(0.26, 0.27, 0.28),
		"ouro": Color(0.82, 0.58, 0.22), "osso": Color(0.72, 0.68, 0.58), "cor_luz": Color(0.22, 1.0, 0.78), "forca_luz": 3.4,
		"cor_olho": Color(0.35, 1.0, 0.92), "forca_olho": 6.0, "cicatriz": 0.5},
	"tubarao": {"pele_dorso": Color(0.12, 0.16, 0.2), "pele_ventre": Color(0.62, 0.64, 0.65), "pele_mancha": Color(0.07, 0.09, 0.11),
		"manchas": 0.3, "pele2": Color(0.38, 0.16, 0.17), "placa": Color(0.09, 0.1, 0.11), "metal": Color(0.24, 0.25, 0.26),
		"ouro": Color(0.8, 0.56, 0.22), "osso": Color(0.86, 0.84, 0.74), "cor_luz": Color(0.25, 1.0, 0.72), "forca_luz": 3.0,
		"cor_olho": Color(0.9, 0.95, 0.55), "forca_olho": 2.2, "cicatriz": 0.7},
	"manta": {"pele_dorso": Color(0.03, 0.035, 0.045), "pele_ventre": Color(0.7, 0.72, 0.72), "pele_mancha": Color(0.55, 0.57, 0.58),
		"manchas": 0.22, "pele2": Color(0.3, 0.3, 0.32), "osso": Color(0.5, 0.48, 0.45), "cor_luz": Color(0.3, 0.85, 1.0),
		"forca_luz": 2.6, "cor_olho": Color(0.4, 0.8, 1.0), "forca_olho": 1.2, "cicatriz": 0.3},
	"lula": {"pele_dorso": Color(0.3, 0.06, 0.06), "pele_ventre": Color(0.55, 0.3, 0.27), "pele_mancha": Color(0.12, 0.015, 0.03),
		"manchas": 0.85, "escala_mancha": 1.4, "pele2": Color(0.7, 0.48, 0.42), "osso": Color(0.16, 0.12, 0.09),
		"cor_luz": Color(0.35, 0.7, 1.0), "forca_luz": 3.2, "cor_olho": Color(1.0, 0.7, 0.25), "forca_olho": 4.5, "cicatriz": 0.6},
	"serpente": {"pele_dorso": Color(0.035, 0.05, 0.045), "pele_ventre": Color(0.24, 0.26, 0.2), "pele_mancha": Color(0.01, 0.015, 0.015),
		"manchas": 0.7, "placa": Color(0.06, 0.075, 0.065), "metal": Color(0.2, 0.2, 0.2), "osso": Color(0.6, 0.57, 0.46),
		"cor_luz": Color(0.2, 1.0, 0.55), "forca_luz": 3.6, "cor_olho": Color(1.0, 0.3, 0.12), "forca_olho": 6.0, "cicatriz": 0.4},
	"talassor": {"pele_dorso": Color(0.12, 0.14, 0.13), "placa": Color(0.12, 0.15, 0.14), "metal": Color(0.2, 0.21, 0.21),
		"ouro": Color(0.62, 0.45, 0.2), "cor_luz": Color(0.22, 1.0, 0.75), "forca_luz": 3.0, "cor_olho": Color(0.3, 1.0, 0.9),
		"sedimento": 0.75, "desgaste": 0.35},
}

static var _fauna_mats: Dictionary = {}
static var _corrente: ArrayMesh = null
static var _dens_ser := 0.007


static func fauna_disponivel() -> bool:
	return Modelos.malhas_glb(GLB_FAUNA).has("baleia_ciborgue__pal")


## Malha de uma peça da fauna (lod = versão leve para longe).
static func malha_fauna(peca: String, lod: bool = false) -> Mesh:
	var hi := Modelos.malhas_glb(GLB_FAUNA)
	var k := peca + ("_lod__pal" if lod else "__pal")
	if hi.has(k):
		return hi[k]
	if hi.has(peca + "__pal"):
		return hi[peca + "__pal"]
	return hi.get(peca, null)


## Material de paleta de uma espécie (em cache: todas as instâncias dividem).
## Os seres usam a variante "fauna_ser": somem na água por transparência (a
## cor de fundo é a da própria cena) com uma névoa mais leve que a do cenário,
## para as silhuetas lerem a 100–200 m. As ruínas (talassor) ficam opacas,
## com a névoa da cena, como as rochas em volta.
static func mat_fauna(especie: String) -> ShaderMaterial:
	var k := "fauna_" + especie
	if _fauna_mats.has(k):
		return _fauna_mats[k]
	var m: ShaderMaterial
	if especie == "talassor":
		m = _material_codigo("fauna", FAUNA)
	else:
		m = _material_codigo("fauna_ser", FAUNA.replace("render_mode diffuse_burley, specular_schlick_ggx;",
			"render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;").replace(
			"instance uniform float revelar = 1.0;", "instance uniform float revelar = 1.0;" + NEVOA_SER_DECL).replace(
			"	//#SER", "	ALPHA = clamp(revelar * vis_ser(VERTEX), 0.0, 1.0);\n	FOG = vec4(0.0);"))
		m.set_shader_parameter("dens_ser", _dens_ser)
	var p: Dictionary = PALETAS.get(especie, PALETAS["baleia"])
	for nome in p:
		m.set_shader_parameter(nome, p[nome])
	_fauna_mats[k] = m
	return m


## A mesma paleta, opaca e com a névoa da cena: para um ser preso a um
## cenário (a lula enlaçada no naufrágio), que tem de sumir junto com ele.
static func mat_fauna_cena(especie: String) -> ShaderMaterial:
	var k := "cena_" + especie
	if _fauna_mats.has(k):
		return _fauna_mats[k]
	var m := _material_codigo("fauna", FAUNA)
	var p: Dictionary = PALETAS.get(especie, PALETAS["baleia"])
	for nome in p:
		m.set_shader_parameter(nome, p[nome])
	_fauna_mats[k] = m
	return m


static func mat_agua_viva(cor: Color = Color(0.3, 0.55, 1.0), luz: Color = Color(0.35, 0.95, 1.0)) -> ShaderMaterial:
	var k := "aguaviva" + str(cor) + str(luz)
	if _fauna_mats.has(k):
		return _fauna_mats[k]
	var m := _material_codigo("agua_viva", AGUA_VIVA.replace(
		"instance uniform float revelar = 1.0;", "instance uniform float revelar = 1.0;" + NEVOA_SER_DECL).replace(
		"	//#SER", "	ALPHA *= vis_ser(VERTEX);\n	FOG = vec4(0.0);"))
	m.set_shader_parameter("dens_ser", _dens_ser)
	m.set_shader_parameter("cor", cor)
	m.set_shader_parameter("cor_luz", luz)
	_fauna_mats[k] = m
	return m


static func mat_fios(luz: Color = Color(0.35, 0.95, 1.0)) -> ShaderMaterial:
	var k := "fios" + str(luz)
	if _fauna_mats.has(k):
		return _fauna_mats[k]
	var m := _material_codigo("fios", FIOS)
	m.set_shader_parameter("cor_luz", luz)
	_fauna_mats[k] = m
	return m


## Material do cardume. bola = true: os peixes giram em volta da origem do nó
## (isca viva), com raio/fase/velocidade/altura em INSTANCE_CUSTOM.
static func mat_cardume(dorso: Color, ventre: Color, bola: bool = false, tam: float = 1.0) -> ShaderMaterial:
	var k := "cardume" + str(dorso) + str(ventre) + str(bola) + str(tam)
	if _fauna_mats.has(k):
		return _fauna_mats[k]
	var m := _material_codigo("cardume", CARDUME)
	m.set_shader_parameter("cor_dorso", dorso)
	m.set_shader_parameter("cor_ventre", ventre)
	m.set_shader_parameter("bola", 1.0 if bola else 0.0)
	m.set_shader_parameter("tam", tam)
	_fauna_mats[k] = m
	return m


## Névoa própria dos seres de fundo (densidade por metro, além dos primeiros
## 25 m). A fase chama a cada mudança de profundidade/qualidade.
static func nevoa_seres(dens: float) -> void:
	_dens_ser = dens
	for k in _fauna_mats:
		var kk := String(k)
		if (kk.begins_with("fauna_") and kk != "fauna_talassor") or kk.begins_with("aguaviva"):
			(_fauna_mats[k] as ShaderMaterial).set_shader_parameter("dens_ser", dens)


## Posição da nave (mundo) para os peixes fugirem dela (todos os cardumes).
static func cardumes_fugir_de(p: Vector3) -> void:
	for k in _fauna_mats:
		if String(k).begins_with("cardume"):
			(_fauna_mats[k] as ShaderMaterial).set_shader_parameter("nave", p)


static func _material_codigo(chave: String, codigo: String) -> ShaderMaterial:
	if not _mats.has("shader_" + chave):
		var s := Shader.new()
		s.code = codigo.replace("#RUIDO", RUIDO)
		_mats["shader_" + chave] = s
	var m := ShaderMaterial.new()
	m.shader = _mats["shader_" + chave]
	return m


## Uma criatura esculpida (sem esqueleto): nó raiz + malha de paleta.
static func _criatura(peca: String, especie: String, lod: bool) -> Node3D:
	var malha_ := malha_fauna(peca, lod)
	if malha_ == null:
		return null
	var r := Node3D.new()
	r.name = peca
	var mi := MeshInstance3D.new()
	mi.name = "corpo"
	mi.mesh = malha_
	mi.material_override = mat_fauna(especie)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(mi)
	return r


## Baleia ciborgue com coluna de 12 ossos (ondula para cima e para baixo).
static func baleia_ciborgue(lod: bool = false) -> Node3D:
	var r := _criatura("baleia_ciborgue", "baleia", lod)
	if r:
		r.set_meta("esqueleto", Esqueleto.coluna(r, 12, Vector3(0, 0, 1)))
	return r


## Tubarão (orgânico ou ciborgue) com 8 ossos (ondula para os lados).
static func tubarao_fundo(ciborgue: bool, lod: bool = false) -> Node3D:
	var r := _criatura("tubarao_ciborgue" if ciborgue else "tubarao", "tubarao", lod)
	if r:
		r.set_meta("esqueleto", Esqueleto.coluna(r, 8, Vector3(0, 0, 1)))
	return r


static func manta(lod: bool = false) -> Node3D:
	var r := _criatura("manta", "manta", lod)
	if r:
		r.set_meta("asas", Esqueleto.asas(r, 4, 1.3))
	return r


static func serpente(lod: bool = false) -> Node3D:
	var r := _criatura("serpente", "serpente", lod)
	if r:
		r.set_meta("esqueleto", Esqueleto.coluna(r, 18, Vector3(0, 0, 1)))
	return r


## Água-viva gigante: sino (translúcido) + filamentos (aditivos). Anima no
## shader; "luz" muda a cor da bioluminescência.
static func agua_viva_gigante(lod: bool = false, cor: Color = Color(0.3, 0.55, 1.0), luz: Color = Color(0.35, 0.95, 1.0)) -> Node3D:
	var sino := malha_fauna("agua_viva_g", lod)
	if sino == null:
		return null
	var r := Node3D.new()
	r.name = "agua_viva_g"
	var mi := MeshInstance3D.new()
	mi.mesh = sino
	mi.material_override = mat_agua_viva(cor, luz)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(mi)
	var fios: Mesh = Modelos.malhas_glb(GLB_FAUNA).get("agua_viva_g__fios", null)
	if fios:
		var mf := MeshInstance3D.new()
		mf.mesh = fios
		mf.material_override = mat_fios(luz)
		mf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mf.extra_cull_margin = 6.0
		r.add_child(mf)
	return r


## Lula colossal: manto (nó "manto", pulsa no jato) e 10 braços, cada um com
## sua cadeia de 9 ossos (meta "bracos": Array de Skeleton3D; os 2 últimos
## são os tentáculos de caça).
static func lula(lod: bool = false) -> Node3D:
	var corpo := malha_fauna("lula", lod)
	var braco := malha_fauna("lula_braco", lod)
	var tent := malha_fauna("lula_tentaculo", lod)
	if corpo == null or braco == null or tent == null:
		return null
	var r := Node3D.new()
	r.name = "lula"
	var mat := mat_fauna("lula")
	var manto := MeshInstance3D.new()
	manto.name = "manto"
	manto.mesh = corpo
	manto.material_override = mat
	manto.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(manto)
	var ossos: Array = []
	for ang in LULA_BRACOS + LULA_TENTACULOS:
		var f := deg_to_rad(float(ang))
		var tentaculo := absf(float(ang)) == 160.0
		var raio := LULA_COROA_R * (0.7 if tentaculo else 1.0)
		var radial := Vector3(sin(f), cos(f), 0.0)
		var d := Vector3(sin(f) * 0.32, cos(f) * 0.32, 1.0).normalized()
		var y := (radial - d * radial.dot(d)).normalized()
		var x := y.cross(d)
		var no := Node3D.new()
		no.name = "braco_%d" % ossos.size()
		no.transform = Transform3D(Basis(x, y, d), radial * raio + Vector3(0, 0, LULA_COROA_Z) - d * 0.3)
		r.add_child(no)
		var mb := MeshInstance3D.new()
		mb.mesh = tent if tentaculo else braco
		mb.material_override = mat
		mb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		no.add_child(mb)
		ossos.append(Esqueleto.coluna(no, 9, Vector3(0, 0, 1)))
	r.set_meta("bracos", ossos)
	return r


## Pilone partido e anel-portal de Talassor (estáticos: LOD automático).
static func pilone() -> Node3D:
	return _criatura("pilone", "talassor", false)


static func arco_talassor() -> Node3D:
	return _criatura("arco_talassor", "talassor", false)


## Corrente de mina fundeada (uma malha só, em cache): 7 elos e depois cabo
## pesado descendo "comprimento" metros (de y = 0 para baixo).
static func corrente_mina(comprimento: float = 40.0) -> ArrayMesh:
	if _corrente != null:
		return _corrente
	var elo_ := malha_fauna("elo")
	var cabo := malha_fauna("cabo_pesado")
	if elo_ == null or cabo == null:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 0.0
	for i in 7:
		var b := Basis(Vector3.UP, PI * 0.5 * float(i % 2))
		st.append_from(elo_, 0, Transform3D(b, Vector3(0, y - 0.27, 0)))
		y -= 0.36
	var n := int(ceil(comprimento / 10.0))
	for i in n:
		st.append_from(cabo, 0, Transform3D(Basis.IDENTITY, Vector3(0, y - 10.0 * float(i + 1), 0)))
	_corrente = st.commit()
	return _corrente


# -----------------------------------------------------------------------------
#  Shaders da fauna
# -----------------------------------------------------------------------------
## Paleta orgânica + ciborgue: pele com contra-sombra (dorso escuro, ventre
## claro), manchas e cicatrizes; placas com quinas gastas; metal; ouro;
## faixas de luz com onda correndo pelo corpo; olho aceso; osso.
## COLOR.r = oclusão, COLOR.g = convexidade, COLOR.a = tinta.
## instance uniform "revelar": 0..1 (surge do escuro sem estalo).
const FAUNA := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 pele_dorso : source_color = vec3(0.1, 0.13, 0.16);
uniform vec3 pele_ventre : source_color = vec3(0.5, 0.52, 0.54);
uniform vec3 pele_mancha : source_color = vec3(0.2, 0.22, 0.24);
uniform float manchas = 0.5;
uniform float escala_mancha = 0.7;
uniform float cicatriz = 0.5;
uniform vec3 pele2 : source_color = vec3(0.45, 0.35, 0.35);
uniform vec3 placa : source_color = vec3(0.1, 0.12, 0.13);
uniform vec3 metal : source_color = vec3(0.26, 0.27, 0.28);
uniform vec3 ouro : source_color = vec3(0.8, 0.56, 0.22);
uniform vec3 osso : source_color = vec3(0.75, 0.7, 0.6);
uniform vec3 cor_luz : source_color = vec3(0.25, 1.0, 0.75);
uniform float forca_luz = 3.0;
uniform vec3 cor_olho : source_color = vec3(0.35, 1.0, 0.9);
uniform float forca_olho = 5.0;
uniform float desgaste = 0.6;
uniform float sedimento = 0.0;
instance uniform float revelar = 1.0;
#RUIDO
varying vec3 p_obj;
varying vec3 n_obj;
varying flat int slot;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	slot = clamp(int(floor((1.0 - COLOR.a) * 15.9375 + 0.5)), 0, 15);
}
void fragment() {
	float ao = COLOR.r;
	float conv = COLOR.g;
	float n1 = fbm_m(p_obj * escala_mancha);
	float fino = ruido_m(p_obj * 7.0);
	vec3 c = pele_dorso;
	float met = 0.0;
	float rug = 0.55;
	float esp = 0.45;
	vec3 emi = vec3(0.0);
	vec3 trans = vec3(0.0);
	if (slot == 0 || slot == 6) {
		float ventre = smoothstep(0.2, -0.45, n_obj.y);
		vec3 base = slot == 0 ? mix(pele_dorso, pele_ventre, ventre) : pele2;
		float m = smoothstep(0.52, 0.72, n1 + (fino - 0.5) * 0.2) * manchas * (1.0 - ventre * 0.6);
		base = mix(base, pele_mancha, m);
		// cicatrizes: riscos finos e claros
		float risco = 1.0 - smoothstep(0.0, 0.035, abs(sin(p_obj.z * 1.7 + p_obj.x * 3.1 + n1 * 6.0)));
		base = mix(base, base * 1.6 + 0.04, risco * cicatriz * smoothstep(0.62, 0.8, ruido_m(p_obj * 0.45)));
		base *= 0.86 + fino * 0.24;
		base = mix(base, base * 1.3 + 0.015, smoothstep(0.62, 0.9, conv) * 0.6);
		c = base;
		rug = slot == 0 ? 0.48 : 0.6;
		esp = 0.5;
		trans = base * 0.22;
	} else if (slot == 1) {
		float borda = smoothstep(0.6, 0.86, conv);
		c = placa * (0.82 + fino * 0.3) * mix(1.0, 0.75, smoothstep(0.45, 0.8, n1));
		c = mix(c, metal * 1.7, borda * desgaste);
		met = 0.5;
		rug = mix(0.52, 0.3, borda);
	} else if (slot == 2) {
		c = metal * (0.78 + fino * 0.35);
		met = 0.85;
		rug = 0.36 + n1 * 0.15;
	} else if (slot == 3) {
		c = ouro * (0.85 + fino * 0.2);
		met = 1.0;
		rug = 0.26 + n1 * 0.12;
	} else if (slot == 4) {
		c = cor_luz * 0.15;
		float onda = 0.72 + 0.28 * sin(TIME * 2.2 - p_obj.z * 0.45 - p_obj.y * 0.3);
		emi = cor_luz * forca_luz * onda;
		rug = 0.3;
	} else if (slot == 5) {
		c = vec3(0.01);
		emi = cor_olho * forca_olho * (0.85 + 0.15 * sin(TIME * 1.3));
		rug = 0.04;
		esp = 1.0;
	} else {
		c = osso * (0.84 + fino * 0.22);
		rug = 0.42;
	}
	// ruínas: sedimento e incrustação nas faces de cima
	if (sedimento > 0.0) {
		float cima = smoothstep(0.35, 0.85, n_obj.y + (n1 - 0.5) * 0.6);
		c = mix(c, vec3(0.2, 0.22, 0.19) * (0.8 + fino * 0.3), cima * sedimento * (slot == 4 ? 0.0 : 1.0));
		rug = mix(rug, 0.95, cima * sedimento);
		met *= 1.0 - cima * sedimento;
	}
	c *= mix(0.45, 1.0, ao);
	ALBEDO = c * revelar;
	METALLIC = met;
	ROUGHNESS = rug;
	SPECULAR = esp;
	AO = ao;
	AO_LIGHT_AFFECT = 0.45;
	EMISSION = emi * revelar;
	BACKLIGHT = trans * revelar;
	//#SER
}
"""

## Névoa própria dos seres: a da cena não se aplica (FOG zerado) e o ser some
## por transparência sobre o que está atrás (a água, já com a névoa certa).
## Os primeiros 25 m ficam limpos.
const NEVOA_SER_DECL := """
uniform float dens_ser = 0.007;
float vis_ser(vec3 v) {
	return exp(-max(length(v) - 25.0, 0.0) * dens_ser);
}
"""

## Sino translúcido da água-viva gigante (pulsa) e braços orais ondulando.
const AGUA_VIVA := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(0.3, 0.55, 1.0);
uniform vec3 cor_interna : source_color = vec3(0.95, 0.42, 0.55);
uniform vec3 cor_luz : source_color = vec3(0.35, 0.95, 1.0);
uniform float forca_luz = 3.5;
uniform float pulso = 0.33;
uniform float alfa = 0.4;
instance uniform float revelar = 1.0;
varying vec3 p_obj;
varying flat int slot;
void vertex() {
	slot = clamp(int(floor((1.0 - COLOR.a) * 15.9375 + 0.5)), 0, 15);
	p_obj = VERTEX;
	float fase = MODEL_MATRIX[3].x * 0.13 + MODEL_MATRIX[3].z * 0.07;
	float ciclo = sin(TIME * pulso * 6.2831 + fase);
	float aba = smoothstep(2.4, -0.6, VERTEX.y) * step(-1.2, VERTEX.y);
	VERTEX.xz *= 1.0 - ciclo * 0.1 * aba;
	VERTEX.y += ciclo * 0.15 * aba;
	float b = clamp((-VERTEX.y - 0.8) / 8.0, 0.0, 1.0);
	VERTEX.x += sin(TIME * 0.6 + VERTEX.y * 0.5 + fase) * b * b * 0.9;
	VERTEX.z += cos(TIME * 0.5 + VERTEX.y * 0.4 + fase) * b * b * 0.9;
}
void fragment() {
	float ao = COLOR.r;
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.2);
	vec3 c;
	float a;
	vec3 e = vec3(0.0);
	if (slot == 4) {
		c = cor_luz * 0.3;
		e = cor_luz * forca_luz * (0.6 + 0.4 * sin(TIME * 2.0 + p_obj.y * 2.0 + p_obj.x));
		a = 1.0;
	} else if (slot == 6) {
		c = cor_interna * mix(0.45, 1.0, ao);
		a = 0.82;
		e = cor_interna * 0.3;
	} else {
		c = cor * mix(0.55, 1.0, ao);
		a = clamp(alfa * 0.4 + fres * 0.85, 0.0, 0.92);
		e = cor * (0.08 + fres * 0.7);
	}
	ALBEDO = c * revelar;
	ALPHA = a * revelar;
	//#SER
	EMISSION = e * revelar;
	ROUGHNESS = 0.18;
	SPECULAR = 0.7;
	BACKLIGHT = c * 0.5;
}
"""

## Filamentos da água-viva: linhas de luz aditivas que balançam e somem na
## distância (sem névoa: a soma clarearia o fundo).
const FIOS := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor_luz : source_color = vec3(0.35, 0.95, 1.0);
uniform float forca = 1.1;
uniform float pulso = 0.33;
instance uniform float revelar = 1.0;
varying float h;
varying vec3 wpos;
void vertex() {
	h = clamp(-VERTEX.y / 25.0, 0.0, 1.0);
	float fase = MODEL_MATRIX[3].x * 0.13 + MODEL_MATRIX[3].z * 0.07;
	VERTEX.x += sin(TIME * 0.7 + VERTEX.y * 0.25 + fase) * h * h * 2.6;
	VERTEX.z += cos(TIME * 0.55 + VERTEX.y * 0.21 + fase) * h * h * 2.6;
	float ciclo = sin(TIME * pulso * 6.2831 + fase - h * 3.0);
	VERTEX.xz *= 1.0 - ciclo * 0.07 * (1.0 - h);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float some = 1.0 - smoothstep(70.0, 230.0, dist);
	float brilho = (0.3 + 0.7 * pow(1.0 - h, 1.6)) * (0.7 + 0.3 * sin(TIME * 3.0 - h * 30.0));
	ALBEDO = cor_luz * brilho * forca * some * revelar;
}
"""

## Cardume: rabo abanando, contra-sombra e fuga da nave. bola = 1: cada peixe
## gira em volta da origem do nó (INSTANCE_CUSTOM: raio, fase, vel, altura).
const CARDUME := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 cor_dorso : source_color = vec3(0.1, 0.18, 0.22);
uniform vec3 cor_ventre : source_color = vec3(0.7, 0.76, 0.78);
uniform float tam = 1.0;
uniform float bola = 0.0;
uniform vec3 nave = vec3(0.0, -9999.0, 0.0);
instance uniform float revelar = 1.0;
varying float v_ventre;
varying float v_tinta;
float hash_c(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
void vertex() {
	float s = hash_c(float(INSTANCE_ID) + 0.37);
	vec3 v = VERTEX * tam * (0.8 + s * 0.4);
	vec3 nrm = NORMAL;
	float k = clamp((VERTEX.z + 0.1) / 0.6, 0.0, 1.0);
	v.x += sin(TIME * 10.0 + s * 6.2831 - VERTEX.z * 6.0) * 0.1 * tam * k * k;
	vec3 pos = vec3(0.0);
	if (bola > 0.5) {
		vec4 cst = INSTANCE_CUSTOM;
		float ang = TIME * cst.z + cst.y;
		pos = vec3(cos(ang) * cst.x, cst.w + sin(ang * 1.7 + cst.y) * 1.4, sin(ang) * cst.x);
		vec3 fz = -normalize(vec3(-sin(ang), 0.12 * cos(ang * 1.7 + cst.y), cos(ang)) * sign(cst.z));
		vec3 fx = normalize(cross(vec3(0.0, 1.0, 0.0), fz));
		vec3 fy = cross(fz, fx);
		mat3 r = mat3(fx, fy, fz);
		v = r * v;
		nrm = r * nrm;
	} else {
		pos = vec3(sin(TIME * 0.7 + s * 13.0), sin(TIME * 0.9 + s * 7.0) * 0.6, sin(TIME * 0.5 + s * 5.0)) * 0.7;
	}
	vec3 w = (MODEL_MATRIX * vec4(pos, 1.0)).xyz;
	vec3 d = w - nave;
	float dist = max(length(d), 0.001);
	float fuga = (1.0 - smoothstep(2.0, 12.0, dist)) * 7.0;
	pos += transpose(mat3(MODEL_MATRIX)) * (d / dist) * fuga;
	VERTEX = v + pos;
	NORMAL = nrm;
	v_ventre = smoothstep(0.25, -0.35, nrm.y);
	v_tinta = s;
}
void fragment() {
	vec3 c = mix(cor_dorso, cor_ventre, v_ventre) * (0.85 + v_tinta * 0.3);
	c *= mix(0.6, 1.0, COLOR.r);
	ALBEDO = c * revelar;
	METALLIC = 0.35;
	ROUGHNESS = 0.32;
	SPECULAR = 0.7;
}
"""

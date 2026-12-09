class_name ModelosRotas
## =============================================================================
##  GALÁXIA X — modelos esculpidos das rotas antigas (Cinturão de Ferro e
##  Nebulosa Carmesim) e rochas novas do fundo do mar de Nerídia.
##
##  Malhas em res://modelos3d/rotas.glb (gerado por
##  ferramentas/esculpir/rotas.py: dual contouring, quinas vivas, oclusão e
##  convexidade gravadas na cor dos vértices — R = oclusão, G = convexidade).
##
##  Contrato com o resto do jogo:
##    chefe("fragata" | "olho")  -> chefe esculpido (metas "fracos", "nucleo",
##                                  "escudo" e, no olho, "anim_rotor_z");
##                                  null para qualquer outro tipo.
##    criar(tipo)                -> só os tipos "rotas_*" da vitrine; null
##                                  para todo o resto (não reivindica inimigos).
##    disponivel(), malha(nome), mat_asteroide(), malha_asteroide(),
##    aglomerado_cristal(), malha_lasca(), mat_cristal(), estacao(),
##    malha_rocha_mar()          -> usados por FaseEspaco e FaseOceano.
## =============================================================================

const GLB := "res://modelos3d/rotas.glb"

# pivôs da FRAGATA CORSÁRIA (coordenadas do modelo; frente = -Z)
const REATOR := Vector3(0.0, 0.1, -20.4)
const TORRES := [Vector3(-6.8, 3.0, -7.0), Vector3(6.8, 3.0, -7.0), Vector3(-6.8, -2.8, -1.0), Vector3(6.8, -2.8, -1.0)]
const BOCAIS := [[Vector3(0.0, 0.6, 16.35), 1.0, 6.0], [Vector3(-2.45, -0.9, 16.35), 0.68, 4.2],
		[Vector3(2.45, -0.9, 16.35), 0.68, 4.2], [Vector3(8.3, -0.3, 13.05), 1.05, 5.4],
		[Vector3(-8.3, -0.3, 13.05), 1.05, 5.4]]
# pivôs do OLHO DA NEBULOSA
const OLHO_IRIS := Vector3(0.0, 0.0, -8.4)
const OLHO_ROTOR := Vector3(0.0, 0.0, -2.0)
const N_ASTEROIDES := 6

static var _c: Dictionary = {}     # cache de materiais, shaders e malhas geradas
static var _ind: Dictionary = {}   # índice "prefixo" -> nós do .glb


# -----------------------------------------------------------------------------
#  Ponto de entrada dos módulos (Modelos.do_modulo)
# -----------------------------------------------------------------------------
static func chefe(tipo: String) -> Node3D:
	if not disponivel():
		return null
	match tipo:
		"fragata":
			return _fragata()
		"olho":
			return _olho()
	return null


## Só os tipos próprios da vitrine ("rotas_*"); qualquer outro devolve null.
static func criar(tipo: String) -> Node3D:
	if not tipo.begins_with("rotas_") or not disponivel():
		return null
	match tipo:
		"rotas_fragata":
			return _fragata()
		"rotas_olho":
			return _olho()
		"rotas_cristal":
			return aglomerado_cristal()
		"rotas_estacao":
			return estacao()
		"rotas_asteroides":
			return _vitrine_fileira("asteroide", N_ASTEROIDES, mat_asteroide(false), 2.6, false)
		"rotas_asteroides_longe":
			return _vitrine_fileira("asteroide", N_ASTEROIDES, mat_asteroide(false), 2.6, true)
		"rotas_lascas":
			return _vitrine_lascas()
		"rotas_mar":
			return _vitrine_fileira("mar", 4, ModelosMar.mat_rocha(1.0, 0.6), 2.6, false)
	return null


# -----------------------------------------------------------------------------
#  Acesso ao .glb
# -----------------------------------------------------------------------------
static func _hd() -> Dictionary:
	return Modelos.malhas_glb(GLB)


static func disponivel() -> bool:
	return not _nos("fragata_corpo").is_empty()


static func _nos(prefixo: String) -> Array:
	var hd := _hd()
	if int(_ind.get("#", -1)) != hd.size():
		_ind = {"#": hd.size()}
		for nome in hd:
			var s := String(nome)
			var k := s.get_slice("__", 0)
			if not _ind.has(k):
				_ind[k] = []
			(_ind[k] as Array).append(s)
	return _ind.get(prefixo, [])


## Malha pelo nome completo do nó ("asteroide_a0__rocha") ou null.
static func malha(nome: String) -> Mesh:
	return _hd().get(nome)


## Encaixa no pivô as malhas "<prefixo>__<campo>": a de paleta usa o shader
## "casco" com uma tinta por campo; as outras, mats[campo].
static func _encaixar(pai: Node3D, prefixo: String, mats: Dictionary, sombra: bool = false) -> Dictionary:
	var criados := {}
	var hd := _hd()
	for s in _nos(prefixo):
		var campo := String(s).substr(prefixo.length() + 2)
		var mi := MeshInstance3D.new()
		mi.mesh = hd[s]
		if campo.begins_with("pal-"):
			mi.material_override = ModelosNaves._paleta(mats, campo.substr(4).split("-"))
			campo = "pal"
		else:
			mi.material_override = mats.get(campo, mats.get("casco"))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra and Game.sombras_ativas() \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.name = prefixo + "__" + campo
		pai.add_child(mi)
		criados[campo] = mi
	return criados


# -----------------------------------------------------------------------------
#  Shaders próprios (constantes deste módulo)
# -----------------------------------------------------------------------------
const RUIDO := """
float rr_h3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float rr_vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(rr_h3(i), rr_h3(i + vec3(1, 0, 0)), f.x), mix(rr_h3(i + vec3(0, 1, 0)), rr_h3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(rr_h3(i + vec3(0, 0, 1)), rr_h3(i + vec3(1, 0, 1)), f.x), mix(rr_h3(i + vec3(0, 1, 1)), rr_h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float rr_fbm(vec3 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += rr_vn(p) * a;
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s / 0.9375;
}
"""

## Quitina blindada: escura e iridescente, quinas (convexidade) com fio de
## luz fraco, fendas (oclusão) bem escuras.
const QUITINA := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(0.09, 0.05, 0.12);
uniform vec3 irid_a : source_color = vec3(0.45, 0.12, 0.7);
uniform vec3 irid_b : source_color = vec3(0.1, 0.5, 0.6);
uniform vec3 cor_borda : source_color = vec3(1.0, 0.3, 0.7);
uniform float borda = 0.35;
uniform float metal = 0.25;
uniform float rugos = 0.42;
uniform float escala = 0.25;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float ao = COLOR.r;
	float conv = COLOR.g;
	float n = rr_fbm(p_obj * escala * 4.0);
	float riscos = rr_vn(p_obj * escala * vec3(3.0, 26.0, 3.0));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 irid = mix(irid_a, irid_b, 0.5 + 0.5 * sin(fres * 7.0 + n * 5.0));
	vec3 c = cor * (0.7 + 0.6 * n) * (0.9 + 0.2 * riscos);
	c = mix(c, irid * 0.45, fres * 0.6);
	ALBEDO = c * mix(0.25, 1.0, ao);
	METALLIC = metal;
	ROUGHNESS = clamp(rugos + (n - 0.5) * 0.25, 0.08, 1.0);
	float aresta = smoothstep(0.68, 0.92, conv) * ao;
	EMISSION = cor_borda * aresta * borda * (0.75 + 0.25 * sin(TIME * 1.7 + p_obj.y * 0.4)) + irid * fres * 0.06;
	AO = ao;
	AO_LIGHT_AFFECT = 0.55;
}
"""

## Cristal facetado opaco com "volume falso": veios internos amostrados ao
## longo da linha de visão (paralaxe), fresnel e quinas acesas.
const CRISTAL := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(1.0, 0.3, 0.7);
uniform vec3 cor_fundo : source_color = vec3(0.22, 0.02, 0.16);
uniform float brilho = 1.4;
uniform float escala = 0.9;
uniform float pulso = 1.3;
#RUIDO
varying vec3 p_obj;
varying vec3 n_obj;
varying vec3 cam_obj;
void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	cam_obj = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
void fragment() {
	float ao = COLOR.r;
	float conv = COLOR.g;
	vec3 vd = normalize(p_obj - cam_obj);
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.5);
	// cada faceta com um tom (o normal da faceta é constante)
	float faceta = rr_h3(floor(n_obj * 6.0 + 0.5) + vec3(3.1, 1.7, 5.3));
	// um plano de clivagem aceso lá dentro, com paralaxe
	float v1 = rr_fbm((p_obj + vd * 0.7) * escala * 1.6);
	float veio = smoothstep(0.47, 0.5, v1) * (1.0 - smoothstep(0.5, 0.53, v1));
	float fundo = rr_vn((p_obj + vd * 1.6) * escala * 0.8 + 4.0);
	float lp = 0.88 + 0.12 * sin(TIME * pulso + p_obj.y * 0.7 + p_obj.x * 0.3);
	ALBEDO = mix(cor_fundo, cor, 0.3 + 0.2 * faceta) * mix(0.4, 1.0, ao);
	METALLIC = 0.1;
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
	float aresta = smoothstep(0.66, 0.9, conv);
	vec3 e = cor_fundo * (1.0 + fundo) + cor * (0.18 + 0.32 * faceta + veio * 0.7) * ndv + cor * fres * 0.8
			+ mix(cor, vec3(1.0), 0.35) * aresta * 0.75;
	EMISSION = e * brilho * lp * mix(0.45, 1.0, ao);
	AO = ao;
}
"""

## Emissivo facetado (reator, coração de cristal, carne entre as placas,
## íris): plasma em movimento; "radial" > 0 faz as fibras da íris.
const NUCLEO := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor : source_color = vec3(0.3, 0.8, 1.0);
uniform vec3 cor_quente : source_color = vec3(0.9, 1.0, 1.0);
uniform float energia = 3.0;
uniform float pulso = 2.0;
uniform float escala = 1.0;
uniform float radial = 0.0;
uniform float fenda = 0.0;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float ao = COLOR.r;
	float n = rr_fbm(p_obj * escala + vec3(0.0, TIME * 0.35, TIME * 0.2));
	float k = mix(0.75, 1.0, 0.5 + 0.5 * sin(TIME * pulso + n * 6.0));
	float q = n;
	if (radial > 0.0) {
		float r = length(p_obj.xy);
		float a = atan(p_obj.y, p_obj.x);
		float fibra = rr_vn(vec3(a * 9.0, r * 1.2, TIME * 0.15));
		float anel = 0.5 + 0.5 * sin(r * 6.0 - TIME * 2.2);
		q = mix(n, fibra * (0.55 + 0.45 * anel), radial) + (1.0 - smoothstep(0.5, 2.6, r)) * 0.55;
	}
	vec3 c = mix(cor, cor_quente, clamp(q * 1.25 - 0.2, 0.0, 1.0));
	float oc = mix(mix(0.35, 1.0, ao), 1.0 + (1.0 - ao) * 0.6, fenda);
	ALBEDO = c * 0.08;
	ROUGHNESS = 0.3;
	EMISSION = c * energia * k * oc;
}
"""

## Asteroide: rocha em espaço do objeto (escala por instância), crateras e
## fendas escuras pela oclusão, quinas gastas e mais claras (convexidade),
## pintas de metal e veios acesos opcionais.
const ASTEROIDE := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 cor_a : source_color = vec3(0.42, 0.38, 0.35);
uniform vec3 cor_b : source_color = vec3(0.13, 0.12, 0.11);
uniform vec3 cor_poeira : source_color = vec3(0.6, 0.55, 0.5);
uniform float escala = 1.0;
uniform float metalico = 0.0;
uniform vec3 cor_veios : source_color = vec3(1.0, 0.6, 0.2);
uniform float veios = 0.0;
#RUIDO
varying vec3 p_obj;
void vertex() {
	p_obj = VERTEX;
}
void fragment() {
	float ao = COLOR.r;
	float conv = COLOR.g;
	float n = rr_fbm(p_obj * escala * 2.2);
	float n2 = rr_vn(p_obj * escala * 13.0);
	float n3 = rr_vn(p_obj * escala * 34.0 + 11.0);
	float camadas = rr_vn(vec3(p_obj.x * 0.6, p_obj.y * escala * 9.0, p_obj.z * 0.6));
	vec3 c = mix(cor_b, cor_a, smoothstep(0.28, 0.72, n)) * (0.78 + 0.32 * n2) * (0.9 + 0.2 * camadas);
	c = mix(c, cor_poeira, smoothstep(0.6, 0.88, conv) * 0.35);
	float pinta = smoothstep(0.7, 0.8, n3) * metalico;
	c = mix(c, vec3(0.5, 0.48, 0.45), pinta * 0.5);
	ALBEDO = c * mix(0.22, 1.0, ao);
	METALLIC = pinta * 0.8;
	ROUGHNESS = mix(0.88, 0.45, pinta);
	if (veios > 0.0) {
		float v = 1.0 - smoothstep(0.0, 0.022, abs(rr_fbm(p_obj * escala * 1.4 + 3.0) - 0.5));
		v *= smoothstep(0.45, 0.6, rr_vn(p_obj * escala * 2.5 + 7.0));
		EMISSION = cor_veios * veios * v * mix(1.3, 0.4, ao);
	}
	AO = ao;
	AO_LIGHT_AFFECT = 0.5;
}
"""

## Escudo: casca geodésica fina (80 facetas planas) com arestas acesas.
## Cor do vértice = baricêntrica do triângulo (aresta), alfa = fase da faceta.
const ESCUDO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(0.4, 0.85, 1.0);
uniform float energia = 0.8;
void fragment() {
	vec3 b = COLOR.rgb;
	float e = min(min(b.x, b.y), b.z);
	float w = fwidth(e);
	float linha = 1.0 - smoothstep(0.0, w * 1.3 + 0.006, e);
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.2);
	float pulso = 0.5 + 0.5 * sin(TIME * 2.6 + COLOR.a * 37.0);
	float varre = smoothstep(0.85, 1.0, sin(TIME * 1.3 + COLOR.a * 6.28));
	ALBEDO = cor * energia * (linha * (0.7 + 0.3 * pulso) + fres * 0.1 + varre * 0.06);
}
"""


static func _shader(nome: String, codigo: String) -> Shader:
	var k := "shader_" + nome
	if not _c.has(k):
		var s := Shader.new()
		s.code = codigo.replace("#RUIDO", RUIDO)
		_c[k] = s
	return _c[k]


static func _mat(nome: String, codigo: String, params: Dictionary) -> ShaderMaterial:
	var k := "mat_" + nome + str(params)
	if not _c.has(k):
		var m := ShaderMaterial.new()
		m.shader = _shader(nome, codigo)
		for p in params:
			m.set_shader_parameter(p, params[p])
		_c[k] = m
	return _c[k]


static func mat_quitina(cor: Color, params: Dictionary = {}) -> ShaderMaterial:
	var p := {"cor": cor}
	p.merge(params, true)
	return _mat("quitina", QUITINA, p)


static func mat_cristal(cor: Color = Color(1.0, 0.32, 0.72), brilho: float = 1.4, params: Dictionary = {}) -> ShaderMaterial:
	var p := {"cor": cor, "cor_fundo": cor.darkened(0.78), "brilho": brilho}
	p.merge(params, true)
	return _mat("cristal", CRISTAL, p)


static func mat_nucleo(cor: Color, quente: Color, energia: float, params: Dictionary = {}) -> ShaderMaterial:
	var p := {"cor": cor, "cor_quente": quente, "energia": energia}
	p.merge(params, true)
	return _mat("nucleo", NUCLEO, p)


## Material dos asteroides (Cinturão: ferro com pintas metálicas e veios
## fracos; Nebulosa: rocha avermelhada com veios rosados acesos).
static func mat_asteroide(nebulosa: bool) -> ShaderMaterial:
	if nebulosa:
		return _mat("asteroide", ASTEROIDE, {"cor_a": Color(0.32, 0.21, 0.25), "cor_b": Color(0.08, 0.05, 0.07),
				"cor_poeira": Color(0.55, 0.36, 0.4), "escala": 1.0, "metalico": 0.25,
				"cor_veios": Color(1.0, 0.25, 0.45), "veios": 1.6})
	return _mat("asteroide", ASTEROIDE, {"cor_a": Color(0.44, 0.4, 0.36), "cor_b": Color(0.13, 0.115, 0.105),
			"cor_poeira": Color(0.62, 0.56, 0.5), "escala": 1.0, "metalico": 0.85,
			"cor_veios": Color(1.0, 0.55, 0.18), "veios": 0.6})


static func _mat_escudo(cor: Color) -> ShaderMaterial:
	return _mat("escudo", ESCUDO, {"cor": cor})


# -----------------------------------------------------------------------------
#  Escudo facetado (geodésica de 80 facetas, raio 1)
# -----------------------------------------------------------------------------
static func _malha_escudo() -> ArrayMesh:
	if _c.has("malha_escudo"):
		return _c["malha_escudo"]
	var t := (1.0 + sqrt(5.0)) * 0.5
	var v := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
			Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
			Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2],
			[10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11],
			[6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var tris: Array = []
	for f in faces:
		tris.append([(v[f[0]] as Vector3).normalized(), (v[f[1]] as Vector3).normalized(), (v[f[2]] as Vector3).normalized()])
	for _k in 1:
		var novo: Array = []
		for tr in tris:
			var a: Vector3 = tr[0]
			var b: Vector3 = tr[1]
			var c: Vector3 = tr[2]
			var ab := ((a + b) * 0.5).normalized()
			var bc := ((b + c) * 0.5).normalized()
			var ca := ((c + a) * 0.5).normalized()
			novo.append_array([[a, ab, ca], [b, bc, ab], [c, ca, bc], [ab, bc, ca]])
		tris = novo
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for tr in tris:
		var n: Vector3 = ((tr[0] as Vector3) + (tr[1] as Vector3) + (tr[2] as Vector3)).normalized()
		var fase := rng.randf()
		for j in 3:
			var bc := [Color(1, 0, 0, fase), Color(0, 1, 0, fase), Color(0, 0, 1, fase)]
			st.set_color(bc[j])
			st.set_normal(n)
			st.add_vertex(tr[j])
	var m := st.commit()
	_c["malha_escudo"] = m
	return m


## Escudo facetado justo na parte protegida (raios = elipsoide).
static func _escudo(pai: Node3D, pos: Vector3, raios: Vector3, cor: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _malha_escudo()
	mi.material_override = _mat_escudo(cor)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.scale = raios
	mi.name = "Escudo"
	pai.add_child(mi)
	return mi


# -----------------------------------------------------------------------------
#  Animação dos chefes (Chefe chama modelo.animar(chefe, delta) no
#  _physics_process: tudo aqui anda no passo de física)
# -----------------------------------------------------------------------------
class ChefeRotas extends Node3D:
	var tipo := ""
	var t := 0.0
	var torres: Array = []          # pivôs de giro das torres (fragata)
	var chamas: Array = []          # [nó, escala base]
	var iris: Node3D                # olho: íris acompanha o jogador
	var anel: Node3D                # olho: anel de lâminas
	var pupila: Node3D
	var fragmentos: Array = []      # olho: pivôs dos fragmentos
	var halos: Array = []           # halos dos pontos fracos (somem quando destruídos)

	func animar(chefe: Node, delta: float) -> void:
		t += delta
		var furioso := bool(chefe.get("furioso"))
		var alvo := Vector3.ZERO
		var tem_alvo := false
		var fase: Node = chefe.get("fase")
		if fase:
			var jog: Variant = fase.get("jogador")
			if jog is Node3D and is_instance_valid(jog):
				alvo = (jog as Node3D).global_position
				tem_alvo = true
		var partes: Array = chefe.get("partes") if chefe.get("partes") != null else []
		for i in halos.size():
			if i < partes.size() and partes[i] != null and bool(partes[i].get("destruida")):
				(halos[i] as Node3D).visible = false
		var k := 1.0 - exp(-2.5 * delta)
		if tipo == "fragata":
			# torres giram para o jogador (as de baixo estão viradas em Z)
			if tem_alvo:
				for g in torres:
					var giro := g as Node3D
					var base := giro.get_parent() as Node3D
					var d := base.global_transform.affine_inverse() * alvo
					giro.rotation.y = lerp_angle(giro.rotation.y, atan2(-d.x, -d.z), k)
			for i in chamas.size():
				var par: Array = chamas[i]
				var s: Vector3 = par[1]
				var f := (1.25 if furioso else 1.0) * (0.92 + 0.08 * sin(t * 31.0 + i * 1.7) + 0.04 * sin(t * 13.0 + i))
				(par[0] as Node3D).scale = Vector3(s.x * (0.96 + 0.04 * f), s.y * f, s.z * (0.96 + 0.04 * f))
		elif tipo == "olho":
			if iris and tem_alvo:
				var d := (iris.get_parent() as Node3D).global_transform.affine_inverse() * alvo - iris.position
				var yaw := clampf(atan2(-d.x, -d.z), -0.22, 0.22)
				var pitch := clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.18, 0.18)
				iris.rotation.y = lerp_angle(iris.rotation.y, yaw, k)
				iris.rotation.x = lerp_angle(iris.rotation.x, pitch, k)
			if anel:
				anel.rotate_z(-delta * (1.3 if furioso else 0.55))
			if pupila:
				var alvo_x := 0.55 if furioso else 1.0 + 0.12 * sin(t * 0.9)
				pupila.scale.x = lerpf(pupila.scale.x, alvo_x, k)
			for i in fragmentos.size():
				(fragmentos[i] as Node3D).rotate_object_local(Vector3.UP, delta * (1.6 if furioso else 0.8) * (1.0 if i % 2 == 0 else -1.0))


# -----------------------------------------------------------------------------
#  FRAGATA CORSÁRIA
# -----------------------------------------------------------------------------
static func _mats_fragata() -> Dictionary:
	if not _c.has("fragata"):
		var laranja := Color(1.0, 0.45, 0.12)
		_c["fragata"] = {
			"casco": ModelosNaves._casco_inimigo(Color(0.38, 0.085, 0.06), laranja, {"cor_ventre": Color(0.17, 0.07, 0.06),
					"metal": 0.45, "rugos": 0.42, "desgaste": 1.35, "sujeira": 0.8, "escala_painel": 1.15, "emissao": 0.12,
					"borda": 0.1, "variacao": 0.09}),
			"escuro": ModelosNaves._escuro(Color(0.075, 0.072, 0.08)),
			"remendo": ModelosNaves._casco(Color(0.3, 0.31, 0.27), {"cor_metal": Color(0.55, 0.52, 0.48), "metal": 0.55,
					"rugos": 0.5, "desgaste": 1.7, "sujeira": 0.85, "paineis": 0.15, "variacao": 0.14}),
			"metal": ModelosNaves._metal(Color(0.5, 0.5, 0.52)),
			"amarelo": ModelosNaves._casco(Color(0.86, 0.6, 0.07), {"metal": 0.15, "rugos": 0.52, "desgaste": 1.5,
					"sujeira": 0.75, "paineis": 0.0, "variacao": 0.05}),
			"luz": Modelos.brilho(Color(1.0, 0.72, 0.38), 3.2),
			"luz_motor": Modelos.brilho(Color(1.0, 0.55, 0.18), 5.0),
			"luz_vermelha": Modelos.brilho(Color(1.0, 0.12, 0.08), 5.5),
			"nucleo": mat_nucleo(Color(0.2, 0.7, 1.0), Color(0.85, 1.0, 1.0), 4.2, {"escala": 1.2, "pulso": 2.6}),
		}
	return _c["fragata"]


## Fragata corsária (~45 m, proa em -Z): casco em camadas com chapas
## remendadas, 4 torres de canhão duplo (pontos fracos, giram para o
## jogador) e o reator de proa (núcleo) com escudo facetado.
## Chamadas: casco 1 + torres 4 + reator 2 + halos/chamas 3 + escudo 1.
static func _fragata() -> Node3D:
	var r := ChefeRotas.new()
	r.tipo = "fragata"
	r.name = "FragataCorsaria"
	var m := _mats_fragata()
	_encaixar(r, "fragata_corpo", m, true)
	var fracos: Array = []
	for i in TORRES.size():
		var p: Vector3 = TORRES[i]
		var base := Modelos.pivo(r, p)
		base.name = "Torre%d" % i
		if p.y < 0.0:
			base.rotation.z = PI
		var giro := Modelos.pivo(base)
		giro.name = "Giro"
		_encaixar(giro, "fragata_torre", m)
		var luz := Modelos.pivo(giro)
		ModelosNaves._halo(luz, Vector3(0.0, 0.47, -1.3), 0.28, Color(1.0, 0.15, 0.1), 1.2)
		r.halos.append(luz)
		r.torres.append(giro)
		fracos.append({"no": giro, "raio": 1.9, "hp": 26.0})
	var reator := Modelos.pivo(r, REATOR)
	reator.name = "Reator"
	_encaixar(reator, "fragata_reator", m)
	var brilho := Modelos.pivo(reator)
	ModelosNaves._halo(brilho, Vector3(0, 0, -2.2), 1.5, Color(0.35, 0.8, 1.0), 0.8)
	var escudo := _escudo(r, REATOR + Vector3(0, 0, -0.4), Vector3(2.95, 2.95, 3.35), Color(0.4, 0.85, 1.0))
	# chamas dos motores (base no bocal, ponta para +Z)
	var motores := Modelos.pivo(r)
	motores.name = "Chamas"
	var ch := ModelosNaves._chamas(motores, BOCAIS, Color(1.0, 0.45, 0.12), Color(1.0, 0.9, 0.6))
	for c in ch:
		r.chamas.append([c, (c as Node3D).scale])
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": reator, "raio": 2.6, "hp": 90.0})
	r.set_meta("escudo", escudo)
	r.set_meta("chamas", ch)
	return r


# -----------------------------------------------------------------------------
#  OLHO DA NEBULOSA
# -----------------------------------------------------------------------------
static func _mats_olho() -> Dictionary:
	if not _c.has("olho"):
		var rosa := Color(1.0, 0.3, 0.7)
		_c["olho"] = {
			"quitina": mat_quitina(Color(0.12, 0.065, 0.15), {"borda": 0.4, "cor_borda": rosa}),
			"cristal": mat_cristal(Color(1.0, 0.3, 0.68), 1.25),
			"carne": mat_nucleo(Color(0.75, 0.05, 0.3), Color(1.0, 0.45, 0.6), 2.4,
					{"escala": 0.35, "pulso": 1.6, "fenda": 1.0}),
			"iris": mat_nucleo(Color(0.9, 0.06, 0.08), Color(1.0, 0.62, 0.22), 2.3,
					{"escala": 0.9, "pulso": 2.2, "radial": 1.0}),
			"lamina": mat_quitina(Color(0.06, 0.035, 0.07), {"borda": 0.6, "cor_borda": Color(1.0, 0.4, 0.3),
					"metal": 0.6, "rugos": 0.22}),
			"pupila": mat_quitina(Color(0.005, 0.0, 0.01), {"borda": 0.9, "cor_borda": Color(1.0, 0.25, 0.1),
					"metal": 0.2, "rugos": 0.05}),
			"gema": mat_cristal(Color(1.0, 0.45, 0.85), 2.0, {"pulso": 2.4}),
			"engaste": mat_quitina(Color(0.16, 0.1, 0.07), {"borda": 0.5, "cor_borda": Color(1.0, 0.6, 0.3),
					"metal": 0.75, "rugos": 0.28, "irid_a": Color(0.7, 0.4, 0.2)}),
		}
	return _c["olho"]


## Olho da Nebulosa: carapaça de placas de quitina e cristal em camadas,
## pálpebras em lâminas, íris facetada com anéis de lâminas e pupila em
## fenda (núcleo), coroa de cristais e 5 fragmentos lapidados com engaste
## girando no rotor (pontos fracos).
static func _olho() -> Node3D:
	var r := ChefeRotas.new()
	r.tipo = "olho"
	r.name = "OlhoNebulosa"
	var m := _mats_olho()
	_encaixar(r, "olho_corpo", m, true)
	var iris := Modelos.pivo(r, OLHO_IRIS)
	iris.name = "Iris"
	var partes := _encaixar(iris, "olho_iris", m)
	if partes.has("pupila"):
		# a pupila vira um pivô próprio (estreita quando o chefe fica furioso)
		var pup := partes["pupila"] as MeshInstance3D
		r.pupila = pup
	var anel := Modelos.pivo(iris)
	anel.name = "Anel"
	_encaixar(anel, "olho_anel", m)
	r.anel = anel
	r.iris = iris
	var brilho := Modelos.pivo(iris)
	ModelosNaves._halo(brilho, Vector3(0, 0, -0.9), 3.4, Color(1.0, 0.25, 0.35), 0.9)
	var escudo := _escudo(r, OLHO_IRIS + Vector3(0, 0, -0.35), Vector3(5.3, 5.3, 2.7), Color(1.0, 0.45, 0.85))
	# rotor com os 5 fragmentos (eixo longo radial, como no modelo antigo)
	var rotor := Modelos.pivo(r, OLHO_ROTOR)
	rotor.name = "Rotor"
	var fracos: Array = []
	for i in 5:
		var a := TAU * i / 5.0
		var fr := Modelos.pivo(rotor, Vector3(cos(a) * 15.0, sin(a) * 15.0, -3.0))
		fr.name = "Fragmento%d" % i
		fr.rotation.z = a + PI * 0.5
		_encaixar(fr, "olho_fragmento", m)
		var h := Modelos.pivo(fr)
		ModelosNaves._halo(h, Vector3.ZERO, 1.9, Color(1.0, 0.45, 0.9), 1.1)
		r.halos.append(h)
		r.fragmentos.append(fr)
		fracos.append({"no": fr, "raio": 2.2, "hp": 24.0})
	r.set_meta("anim_rotor_z", rotor)
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": iris, "raio": 4.0, "hp": 95.0})
	r.set_meta("escudo", escudo)
	return r


# -----------------------------------------------------------------------------
#  ASTEROIDES, CRISTAIS E ESTAÇÃO (FaseEspaco)
# -----------------------------------------------------------------------------
## Asteroide esculpido (raio ~1). longe = versão leve (~760 tri) para o
## campo de fundo em MultiMesh; a cheia (~4 mil tri) é a dos obstáculos.
static func malha_asteroide(v: int, longe: bool = false) -> Mesh:
	return malha("asteroide_a%d__%s" % [posmod(v, N_ASTEROIDES), "longe" if longe else "rocha"])


## Lasca de cristal flutuante (comprimento ~3 no eixo Y, 3 variantes).
static func malha_lasca(v: int) -> Mesh:
	return malha("cristal_lasca%d__gema" % posmod(v, 3))


## Aglomerado de cristais vivos (raio ~7): rocha-mãe partida, cristais
## lapidados irradiando e coração facetado aceso entre os blocos (sem halo).
static func aglomerado_cristal() -> Node3D:
	if _nos("cristal_aglomerado").is_empty():
		return null
	var r := Node3D.new()
	r.name = "AglomeradoCristal"
	_encaixar(r, "cristal_aglomerado", {
		"gema": mat_cristal(Color(1.0, 0.32, 0.72), 1.5),
		"matriz": _mat("asteroide", ASTEROIDE, {"cor_a": Color(0.22, 0.15, 0.18), "cor_b": Color(0.05, 0.03, 0.045),
				"cor_poeira": Color(0.45, 0.3, 0.36), "escala": 0.6, "metalico": 0.2,
				"cor_veios": Color(1.0, 0.25, 0.55), "veios": 0.9}),
		"nucleo": mat_nucleo(Color(1.0, 0.2, 0.6), Color(1.0, 0.8, 0.92), 2.4, {"escala": 1.1, "pulso": 3.0}),
	})
	return r


static func _mats_estacao() -> Dictionary:
	if not _c.has("estacao"):
		_c["estacao"] = {
			"casco": ModelosNaves._casco(Color(0.4, 0.41, 0.43), {"cor_ventre": Color(0.3, 0.3, 0.31), "metal": 0.5,
					"rugos": 0.5, "desgaste": 1.6, "sujeira": 0.9, "paineis": 0.55, "escala_painel": 1.0, "variacao": 0.1}),
			"escuro": ModelosNaves._escuro(Color(0.06, 0.06, 0.065)),
			"remendo": ModelosNaves._casco(Color(0.34, 0.16, 0.08), {"metal": 0.4, "rugos": 0.6, "desgaste": 1.8,
					"sujeira": 0.9, "paineis": 0.1, "variacao": 0.15}),
			"metal": ModelosNaves._metal(Color(0.46, 0.46, 0.47)),
			"amarelo": ModelosNaves._casco(Color(0.8, 0.56, 0.08), {"metal": 0.15, "rugos": 0.55, "desgaste": 1.7,
					"sujeira": 0.85, "paineis": 0.0}),
			"luz": Modelos.brilho(Color(1.0, 0.55, 0.2), 2.6),
			"luz_azul": Modelos.brilho(Color(0.35, 0.75, 1.0), 3.0),
		}
	return _c["estacao"]


static func _pal(prefixo: String) -> Mesh:
	for s in _nos(prefixo):
		if String(s).contains("__pal-"):
			return _hd()[s]
	return null


## Estação corsária abandonada (~70 m): cubo central fixo, anel de módulos
## (dois arrancados, vizinhos rasgados) e raios em treliça girando juntos
## no pivô da meta "giro" (eixo Z). ~60 mil triângulos, 6 chamadas.
static func estacao() -> Node3D:
	var mod := _pal("estacao_modulo")
	var mod_q := _pal("estacao_modulo_q")
	var raio := _pal("estacao_raio")
	if mod == null or mod_q == null or raio == null:
		return null
	var m := _mats_estacao()
	var est := Node3D.new()
	est.name = "EstacaoAbandonada"
	_encaixar(est, "estacao_nucleo", m)
	var giro := Modelos.pivo(est)
	giro.name = "Giro"
	var mat_mod := ModelosNaves._paleta(m, _campos_pal("estacao_modulo"))
	var mat_q := ModelosNaves._paleta(m, _campos_pal("estacao_modulo_q"))
	var mat_r := ModelosNaves._paleta(m, _campos_pal("estacao_raio"))
	var inteiros: Array = []
	var rasgados: Array = []
	for k in 16:
		if k == 6 or k == 7:
			continue  # módulos arrancados
		var a := TAU * k / 16.0
		var b := Basis(Vector3(0, 0, 1), a - PI * 0.5)
		var p := Vector3(cos(a), sin(a), 0.0) * 34.0
		if k == 5:
			rasgados.append(Transform3D(b * Basis(Vector3.UP, PI), p))
		elif k == 8:
			rasgados.append(Transform3D(b, p))
		else:
			inteiros.append(Transform3D(b, p))
	# pedaço arrancado à deriva perto do rombo
	var ad := TAU * 6.4 / 16.0
	rasgados.append(Transform3D(Basis.from_euler(Vector3(0.7, 0.4, ad + 1.1)), Vector3(cos(ad), sin(ad), 0.0) * 46.0 + Vector3(0, 0, 7.0)))
	var raios: Array = []
	for k in 4:
		raios.append(Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5 * k - PI * 0.5), Vector3.ZERO))
	_mm(giro, mod, mat_mod, inteiros)
	_mm(giro, mod_q, mat_q, rasgados)
	_mm(giro, raio, mat_r, raios)
	est.set_meta("giro", giro)
	return est


static func _campos_pal(prefixo: String) -> PackedStringArray:
	for s in _nos(prefixo):
		var campo := String(s).substr(prefixo.length() + 2)
		if campo.begins_with("pal-"):
			return campo.substr(4).split("-")
	return PackedStringArray()


static func _mm(pai: Node3D, malha_: Mesh, mat: Material, xforms: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = malha_
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	return mi


# -----------------------------------------------------------------------------
#  NERÍDIA: rochas do fundo do mar (mesma convenção de ModelosMar:
#  raio ~1, base plana em y = -0,75)
# -----------------------------------------------------------------------------
static func malha_rocha_mar(v: int) -> Mesh:
	return malha("mar_rocha%d__rocha" % posmod(v, 4))


# -----------------------------------------------------------------------------
#  Vitrine
# -----------------------------------------------------------------------------
static func _vitrine_fileira(pref: String, n: int, mat: Material, passo: float, longe: bool) -> Node3D:
	var r := Node3D.new()
	for i in n:
		var nome := ("asteroide_a%d__%s" % [i, "longe" if longe else "rocha"]) if pref == "asteroide" else "mar_rocha%d__rocha" % i
		var mm := malha(nome)
		if mm == null:
			continue
		var mi := Modelos.parte(r, mm, mat, Vector3((i - (n - 1) * 0.5) * passo, 0, 0))
		mi.name = nome
	return r


static func _vitrine_lascas() -> Node3D:
	var r := Node3D.new()
	for i in 3:
		Modelos.parte(r, malha_lasca(i), mat_cristal(), Vector3((i - 1) * 2.6, 0, 0))
	return r

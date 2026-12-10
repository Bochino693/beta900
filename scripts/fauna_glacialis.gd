class_name FaunaGlacialis
extends FaunaFogoGelo
## =============================================================================
##  GALÁXIA X — vida de Glacialis (fase do gelo).
##
##  Bichos (ModelosFaunaFogoGelo):
##    geadeiro   manadas de hexápodes de pelagem e escudos de gelo, pastando
##               nas margens e no rio congelado; debandam com a nave baixa
##    nevasco    predador de quatro olhos caçando bandos de flocos
##    floco      saltadores felpudos de chifres de cristal
##    asavidro   aves de asas de cristal em bandos que circulam e fogem subindo
##    glaciaro   o colosso: pescoço longo e uma geleira nas costas, andando
##               pela encosta baixa (nunca nas cavernas)
##
##  Vida do cenário (--sem_vida desliga): neve soprada rente ao chão, pó de
##  diamante cintilando no ar, cristais acesos nas margens (mais nas
##  cavernas), cortinas de aurora no céu e menos névoa lavando a imagem.
## =============================================================================

var _auroras: Node3D
var _mat_aurora: ShaderMaterial
var _mat_cristal: ShaderMaterial
var _malha_cristal: Mesh
var _fase_gelo: FaseGelo


func _init() -> void:
	planeta = "glacialis"
	tema_queda = "gelo"
	ESP = {
		"geadeiro": {"hp": 38.0, "pontos": 140, "escala": [1.3, 1.65], "margem": [22.0, 36.0], "alarme": 110.0, "vis": 650.0,
			"a": 2.2, "grande": true, "corpo": 1.4, "formas": [["cabeca", 0.6], ["cauda1", 0.5]], "som": "geadeiro",
			"pasta": true, "livre": 29.0, "mirante": [32.0, 66.0], "abaixo": 10.0},
		"nevasco": {"hp": 10.0, "pontos": 90, "escala": [1.45, 1.7], "margem": [18.0, 38.0], "alarme": 85.0, "vis": 420.0,
			"a": 1.0, "grande": false, "corpo": 0.55, "formas": [["cabeca", 0.38], ["cauda2", 0.28]], "som": "nevasco",
			"mirante": [26.0, 60.0], "abaixo": 6.0, "inclinacao": 0.85},
		"floco": {"hp": 3.0, "pontos": 30, "escala": [2.1, 2.6], "margem": [14.0, 34.0], "alarme": 70.0, "vis": 260.0,
			"a": 0.3, "grande": false, "corpo": 0.22, "formas": [["cabeca", 0.2]], "som": "floco",
			"mirante": [26.0, 60.0], "abaixo": 5.0, "inclinacao": 0.85},
		"asavidro": {"hp": 3.0, "pontos": 45, "escala": [1.25, 1.6], "margem": [6.0, 40.0], "alarme": 70.0, "vis": 420.0,
			"a": 0.5, "grande": false, "corpo": 0.16, "formas": [["cabeca", 0.15]], "som": "asavidro", "voador": true,
			"asa": Vector3(2.6, 0.3, 0.7), "ondula": 1.5, "bate": 2.0},
		"glaciaro": {"hp": 1.0e9, "pontos": 0, "escala": [1.35, 1.6], "margem": [46.0, 52.0], "alarme": 0.0, "vis": 0.0,
			"a": 9.0, "grande": true, "imortal": true, "corpo": 6.5, "formas": [["cabeca", 2.2], ["pescoco2", 2.0]],
			"som": "glaciaro", "livre": 40.0},
	}


func _ready() -> void:
	super()
	_fase_gelo = fase as FaseGelo
	if not Game.args.has("sem_vida"):
		_vida_global()


# =============================================================================
#  Chão: margens e o rio congelado (dá para andar no gelo)
# =============================================================================
func chao(x: float, z: float) -> float:
	return maxf(fase.terreno.altura(x, z), FaseGelo.NIVEL_RIO)


func pisavel(_esp: String, x: float, z: float) -> bool:
	return fase.terreno.altura(x, z) < FaseGelo.NIVEL_RIO + 26.0


func ceu_aberto(z: float) -> bool:
	return _fase_gelo == null or not _fase_gelo._na_caverna(-z, 90.0)


# =============================================================================
#  Sorteio por trecho
# =============================================================================
func gerar_trecho(raiz: Node3D, indice: int, z0: float, z1: float) -> void:
	if fase.terreno == null:
		return
	var r := fase.rng_trecho(indice * 13 + 90001)
	_podar_clareiras(z0)
	var d := -z0
	if not Game.args.has("sem_vida"):
		_vida_trecho(raiz, r, indice, z0, z1)
	if d > fase.comprimento - 60.0 and fase.arcade == null and not fase.exploracao:
		return
	if _teste(indice, z0, z1, r, _gerar_um):
		return
	var dens := Game.densidade()
	var zm := (z0 + z1) * 0.5
	var aberto := ceu_aberto(zm)
	if indice % 7 == 2 and r.randf() < 0.85:
		_manada(r, "geadeiro", 2 + int(round(3.0 * dens * r.randf())), zm, 9.0)
	if indice % 3 == 0 and r.randf() < 0.7:
		_manada(r, "floco", 4 + int(round(5.0 * dens * r.randf())), zm + r.randf_range(-15.0, 15.0), 4.0)
	if indice % 9 == 4:
		_cacada(r, "nevasco", "floco", zm)
	if indice % 5 == 1 and aberto and dens >= 0.5:
		_bando(r, "asavidro", zm, 4 + int(round(4.0 * dens * r.randf())), Vector2(24.0, 38.0), Vector2(12.0, 22.0), 0.42)
	if indice % 20 == 9:
		_colosso(r, "glaciaro", z0 - 360.0)


func _gerar_um(r: RandomNumberGenerator, e: String, zm: float) -> void:
	match e:
		"glaciaro":
			_colosso(r, "glaciaro", zm - 150.0)
		"asavidro":
			_bando(r, "asavidro", zm, 6, Vector2(22.0, 30.0), Vector2(10.0, 16.0), 0.42)
		"nevasco":
			_cacada(r, "nevasco", "floco", zm)
		_:
			if ESP.has(e):
				_manada(r, e, 5, zm, 9.0 if ESP[e]["grande"] else 4.0)


# =============================================================================
#  Queda: pó de neve, lascas de gelo
# =============================================================================
func efeito_queda(pos: Vector3, escala: float, grande: bool) -> void:
	var k := escala * (2.2 if grande else 0.7)
	nuvem(pos + Vector3(0, 0.3 * k, 0), Color(0.92, 0.95, 1.0, 0.7), 20 if grande else 8, Vector2(0.9, 2.0) * k, Vector3(0, 3.0, 0) * sqrt(k),
		85.0, Vector3(-1.5, -0.4, 0), 2.8, 0.7 * k, false)
	nuvem(pos + Vector3(0, 0.4 * k, 0), Color(0.75, 0.92, 1.0, 1.0), 24 if grande else 10, Vector2(0.04, 0.1) * sqrt(k), Vector3(0, 6, 0) * sqrt(k),
		60.0, Vector3(0, -9.0, 0), 1.4, 0.4 * k, true)
	if grande:
		Efeitos.onda_choque(fase, pos + Vector3(0, 0.4, 0), 6.0 * escala, Color(0.6, 0.85, 1.0))


# =============================================================================
#  Vida do cenário
# =============================================================================
func _vida_global() -> void:
	if fase.trilho == null:
		return
	var y0 := -fase.altura_trilho
	# neve soprada rente ao chão (faixas que correm com o vento)
	var sopro := Efeitos.ambiente_particulas(Color(0.95, 0.97, 1.0, 0.45), 240, Vector3(70, 1.2, 90), 0.9, Vector3(-11.0, -0.15, 3.0), false)
	sopro.position = Vector3(0, y0 + FaseGelo.NIVEL_RIO + 1.4, -60)
	fase.trilho.add_child(sopro)
	# pó de diamante: cristais de gelo cintilando no ar
	var po := Efeitos.ambiente_particulas(Color(0.8, 0.92, 1.0, 1.0), 300, Vector3(40, 18, 75), 0.07, Vector3(0.25, -0.3, 0.0))
	po.position = Vector3(0, -2, -55)
	fase.trilho.add_child(po)
	# menos névoa lavando a imagem e um pouco mais de cor
	if fase.ambiente != null:
		fase.ambiente.fog_density *= 0.7
		fase.ambiente.volumetric_fog_density *= 0.7
		fase.ambiente.adjustment_saturation = maxf(fase.ambiente.adjustment_saturation, 1.12)
		fase.ambiente.adjustment_contrast = maxf(fase.ambiente.adjustment_contrast, 1.1)
	# cristais acesos
	_mat_cristal = ShaderMaterial.new()
	var sc := Shader.new()
	sc.code = CRISTAL.replace("#RUIDO", Shaders.RUIDO)
	_mat_cristal.shader = sc
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.5
	cm.height = 2.0
	cm.radial_segments = 6
	cm.rings = 2
	cm.material = _mat_cristal
	_malha_cristal = cm
	# cortinas de aurora no céu (seguem o trilho, como o próprio céu)
	_mat_aurora = ShaderMaterial.new()
	var sa := Shader.new()
	sa.code = AURORA.replace("#RUIDO", Shaders.RUIDO)
	_mat_aurora.shader = sa
	_auroras = Node3D.new()
	_auroras.name = "Auroras"
	fase.trilho.add_child(_auroras)
	var r := RandomNumberGenerator.new()
	r.seed = 7731
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = _cortina(r, 900.0 - i * 120.0, 150.0 + i * 25.0)
		mi.material_override = _mat_aurora
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2000.0
		mi.position = Vector3(r.randf_range(-220.0, 220.0), 150.0 + i * 45.0, -820.0 - i * 260.0)
		mi.rotation.y = r.randf_range(-0.35, 0.35)
		mi.set_instance_shader_parameter("tom", float(i) * 0.33)
		_auroras.add_child(mi)


## Cortina: faixa vertical ondulada (larga x alta), com UV u ao longo e v de
## baixo para cima.
func _cortina(r: RandomNumberGenerator, larg: float, alt: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 64
	var f1 := r.randf_range(2.0, 3.5)
	var f2 := r.randf_range(5.0, 8.0)
	for i in n + 1:
		var u := float(i) / n
		var x := (u - 0.5) * larg
		var z := sin(u * f1 * TAU + 0.7) * 60.0 + sin(u * f2 * TAU) * 18.0
		for j in 2:
			st.set_uv(Vector2(u * larg / 60.0, float(j)))
			st.add_vertex(Vector3(x, float(j) * alt, z))
	for i in n:
		var a := i * 2
		st.add_index(a)
		st.add_index(a + 2)
		st.add_index(a + 1)
		st.add_index(a + 1)
		st.add_index(a + 2)
		st.add_index(a + 3)
	return st.commit()


func _process(delta: float) -> void:
	super(delta)
	if _auroras != null and _fase_gelo != null:
		var k := float(_fase_gelo.get("_caverna_k"))
		_auroras.visible = k < 0.9
		_mat_aurora.set_shader_parameter("forca", 1.0 - k)


func _vida_trecho(raiz: Node3D, r: RandomNumberGenerator, _indice: int, z0: float, z1: float) -> void:
	if _malha_cristal == null:
		return
	var caverna := _fase_gelo != null and _fase_gelo._na_caverna(-z0 + 25.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var ts: Array = []
	var cs: Array = []
	var grupos := int((7 if caverna else 3) * Game.densidade()) + 1
	for g in grupos:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var z := r.randf_range(z1, z0)
		var x := fase.terreno.centro_canion(z) + lado * r.randf_range(15.0, 58.0)
		if absf(x) < 17.0:
			x = lado * r.randf_range(17.0, 30.0)
		var base := Vector3(x, chao(x, z), z)
		var tom := r.randf()
		for k in r.randi_range(4, 8):
			var s := r.randf_range(0.6, 2.2) * (1.6 if k == 0 else 1.0)
			var off := Vector3(r.randf_range(-1.6, 1.6), 0, r.randf_range(-1.6, 1.6)) * (0.0 if k == 0 else 1.0)
			var bb := Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.RIGHT, r.randf_range(-0.55, 0.55)) * Basis(Vector3.BACK, r.randf_range(-0.55, 0.55))
			bb = bb * Basis.from_scale(Vector3(s * 0.8, s * r.randf_range(1.0, 1.8), s * 0.8))
			ts.append(Transform3D(bb, base + off + Vector3(0, s * 0.6, 0)))
			cs.append(Color(tom, r.randf(), 1.0 if caverna else 0.7, 0.0))
	mm.instance_count = ts.size()
	for i in ts.size():
		mm.set_instance_transform(i, ts[i])
		mm.set_instance_custom_data(i, cs[i])
	mm.mesh = _malha_cristal
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 480.0
	raiz.add_child(mmi)


## Cristal aceso: núcleo que pulsa, borda clara pelo fresnel; tom por instância
## (ciano, turquesa ou violeta).
const CRISTAL := """
shader_type spatial;
render_mode specular_schlick_ggx;
#RUIDO
varying vec4 v_dado;
varying vec3 v_local;
void vertex() {
	v_dado = INSTANCE_CUSTOM;
	v_local = VERTEX;
}
void fragment() {
	vec3 c1 = vec3(0.25, 0.85, 1.0);
	vec3 c2 = vec3(0.3, 1.0, 0.8);
	vec3 c3 = vec3(0.65, 0.45, 1.0);
	vec3 cor = v_dado.x < 0.5 ? mix(c1, c2, v_dado.x * 2.0) : mix(c2, c3, (v_dado.x - 0.5) * 2.0);
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float pulso = 0.65 + 0.35 * sin(TIME * (0.8 + v_dado.y) + v_dado.y * 30.0);
	float veio = smoothstep(0.55, 0.8, ruido3(v_local * vec3(4.0, 1.2, 4.0) + v_dado.y * 10.0));
	float topo = smoothstep(-1.0, 1.0, v_local.y);
	ALBEDO = mix(cor * 0.15, vec3(0.85, 0.95, 1.0), fr * 0.6);
	ROUGHNESS = 0.08;
	SPECULAR = 0.9;
	CLEARCOAT = 1.0;
	EMISSION = cor * (0.5 + topo * 1.3 + veio * 0.8) * pulso * v_dado.z * 1.6 + vec3(0.8, 0.95, 1.0) * fr * 0.3;
	BACKLIGHT = cor * 0.8;
}
"""

## Cortina de aurora: raios verticais que correm, verde embaixo, ciano e
## magenta em cima; somada ao céu, sem névoa.
const AURORA := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#RUIDO
uniform float forca = 1.0;
instance uniform float tom = 0.0;
void fragment() {
	float u = UV.x;
	float v = UV.y;
	float raios = ruido3(vec3(u * 3.2 + TIME * 0.06, 0.0, tom * 10.0)) * 0.6 + ruido3(vec3(u * 11.0 - TIME * 0.15, 1.0, tom * 7.0)) * 0.4;
	raios = smoothstep(0.35, 0.85, raios);
	float onda = fbm3(vec3(u * 0.8 + TIME * 0.02, v * 0.5, tom * 3.0), 3);
	float base = smoothstep(0.0, 0.12, v) * (1.0 - smoothstep(0.35 + onda * 0.4, 1.0, v));
	vec3 verde = vec3(0.15, 1.0, 0.45);
	vec3 ciano = vec3(0.1, 0.75, 1.0);
	vec3 mag = vec3(0.85, 0.25, 0.9);
	vec3 c = mix(verde, ciano, smoothstep(0.15, 0.55, v + tom * 0.2));
	c = mix(c, mag, smoothstep(0.55, 0.95, v) * (0.5 + tom * 0.5));
	float a = base * (0.25 + raios * 0.9) * (0.6 + 0.4 * sin(TIME * 0.3 + u * 2.0 + tom * 5.0));
	ALBEDO = c * a * 0.55 * forca;
}
"""

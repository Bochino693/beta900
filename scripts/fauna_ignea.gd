class_name FaunaIgnea
extends FaunaFogoGelo
## =============================================================================
##  GALÁXIA X — vida de Ígnea (fase do vulcão).
##
##  Bichos (ModelosFaunaFogoGelo):
##    crostudo   manadas de couraça de basalto pastando nas margens e
##               atravessando os braços rasos do rio de lava (afundam até a
##               barriga); levantam a cabeça, urram e debandam com a nave baixa
##    ticao      predador de obsidiana caçando bandos de brasinhas
##    brasinha   saltadores de bando, bolsa térmica acesa nas costas
##    velabrasa  planadores de asas de costelas acesas, em bando sobre a lava
##    cratero    o colosso: um vulcão que anda pela encosta baixa, fumegando
##
##  Vida do cenário (--sem_vida desliga): gêiseres de vapor nas margens
##  (erupções periódicas com chiado próprio, crosta de enxofre em volta),
##  cachoeiras de lava descendo os terraços dos paredões (com vapor e brilho no
##  pé), enxames de fagulhas dançando rente à lava e um pouco mais de cor.
## =============================================================================

var _geiseres: Array = []          # [{no, prox, pos}]
var _mat_cascata: ShaderMaterial
var _mat_enxofre: StandardMaterial3D
var _malha_boca: Mesh


func _init() -> void:
	planeta = "ignea"
	tema_queda = "fogo"
	ESP = {
		"crostudo": {"hp": 40.0, "pontos": 140, "escala": [1.25, 1.6], "margem": [22.0, 36.0], "alarme": 110.0, "vis": 650.0,
			"a": 2.4, "grande": true, "corpo": 1.6, "formas": [["cabeca", 0.7], ["cauda2", 0.6], ["cauda3", 0.7]],
			"som": "crostudo", "pasta": true, "livre": 29.0, "mirante": [32.0, 68.0], "abaixo": 9.0},
		"ticao": {"hp": 9.0, "pontos": 80, "escala": [1.6, 1.9], "margem": [20.0, 38.0], "alarme": 85.0, "vis": 400.0,
			"a": 0.9, "grande": false, "corpo": 0.5, "formas": [["cabeca", 0.35], ["cauda2", 0.25]], "som": "ticao",
			"mirante": [26.0, 62.0], "abaixo": 4.0, "inclinacao": 0.85},
		"brasinha": {"hp": 3.0, "pontos": 30, "escala": [2.0, 2.4], "margem": [18.0, 36.0], "alarme": 70.0, "vis": 260.0,
			"a": 0.3, "grande": false, "corpo": 0.25, "formas": [["cabeca", 0.22]], "som": "brasinha",
			"mirante": [26.0, 62.0], "abaixo": 4.0, "inclinacao": 0.85},
		"velabrasa": {"hp": 4.0, "pontos": 50, "escala": [1.3, 1.7], "margem": [8.0, 40.0], "alarme": 60.0, "vis": 480.0,
			"a": 1.0, "grande": false, "corpo": 0.35, "formas": [["cabeca", 0.3]], "som": "velabrasa", "voador": true,
			"asa": Vector3(7.2, 0.5, 1.6), "bate": 1.4},
		"cratero": {"hp": 1.0e9, "pontos": 0, "escala": [1.5, 1.75], "margem": [46.0, 52.0], "alarme": 0.0, "vis": 0.0,
			"a": 9.0, "grande": true, "imortal": true, "corpo": 7.0, "formas": [["cabeca", 3.0]], "som": "cratero", "livre": 40.0},
	}


func _ready() -> void:
	super()
	if not Game.args.has("sem_vida"):
		_vida_global()


# =============================================================================
#  Chão
# =============================================================================
func _rocha(x: float, z: float) -> float:
	return (fase as FaseVulcao).altura_rocha(x, z)


## Pisa na rocha; na lava rasa, afunda até a barriga (o crostudo atravessa).
func chao(x: float, z: float) -> float:
	return maxf(_rocha(x, z), FaseVulcao.NIVEL_LAVA - 1.1)


func pisavel(esp: String, x: float, z: float) -> bool:
	var h := _rocha(x, z)
	var c := fase.terreno.centro_canion(z)
	if absf(x - c) > 62.0:
		return false       # paredão
	if esp == "crostudo" or esp == "cratero":
		return h > FaseVulcao.NIVEL_LAVA - 3.2
	return h > FaseVulcao.NIVEL_LAVA + 0.4


# =============================================================================
#  Sorteio por trecho
# =============================================================================
func gerar_trecho(raiz: Node3D, indice: int, z0: float, z1: float) -> void:
	if fase.terreno == null:
		return
	var r := fase.rng_trecho(indice * 13 + 90001)
	_podar_clareiras(z0)    # sequência própria: não muda o cenário
	var d := -z0
	if not Game.args.has("sem_vida"):
		_vida_trecho(raiz, r, indice, z0, z1)
	if d > fase.comprimento - 60.0 and fase.arcade == null and not fase.exploracao:
		return     # arena do chefe: sem bichos novos
	if _teste(indice, z0, z1, r, _gerar_um):
		return
	var dens := Game.densidade()
	var zm := (z0 + z1) * 0.5
	if indice % 7 == 3 and r.randf() < 0.85:
		_manada(r, "crostudo", 2 + int(round(3.0 * dens * r.randf())), zm, 9.0)
	if indice % 3 == 1 and r.randf() < 0.7:
		_manada(r, "brasinha", 4 + int(round(5.0 * dens * r.randf())), zm + r.randf_range(-15.0, 15.0), 4.0)
	if indice % 9 == 5:
		_cacada(r, "ticao", "brasinha", zm)
	if indice % 6 == 0 and dens >= 0.5:
		_bando(r, "velabrasa", zm, 2 + int(round(2.0 * dens * r.randf())), Vector2(30.0, 44.0), Vector2(16.0, 30.0), 0.3)
	if indice % 22 == 11:
		_colosso(r, "cratero", z0 - 360.0)


func _gerar_um(r: RandomNumberGenerator, e: String, zm: float) -> void:
	match e:
		"cratero":
			_colosso(r, "cratero", zm - 150.0)
		"velabrasa":
			_bando(r, "velabrasa", zm, 3, Vector2(26.0, 36.0), Vector2(14.0, 22.0), 0.3)
		"ticao":
			_cacada(r, "ticao", "brasinha", zm)
		_:
			if ESP.has(e):
				_manada(r, e, 5, zm, 9.0 if ESP[e]["grande"] else 4.0)


# =============================================================================
#  Queda: poeira de cinza, brasas e (na lava) vapor
# =============================================================================
func efeito_queda(pos: Vector3, escala: float, grande: bool) -> void:
	var k := escala * (2.2 if grande else 0.7)
	var na_lava := _rocha(pos.x, pos.z) < FaseVulcao.NIVEL_LAVA + 0.2
	nuvem(pos + Vector3(0, 0.3 * k, 0), Color(0.16, 0.13, 0.12, 0.75), 18 if grande else 8, Vector2(0.8, 1.8) * k, Vector3(0, 2.5, 0) * sqrt(k),
		85.0, Vector3(0, 0.25, 0), 2.6, 0.6 * k, false)
	nuvem(pos + Vector3(0, 0.4 * k, 0), Color(1.0, 0.5, 0.12, 1.0), 26 if grande else 10, Vector2(0.05, 0.12) * sqrt(k), Vector3(0, 7, 0) * sqrt(k),
		55.0, Vector3(0, -7.0, 0), 1.3, 0.4 * k, true)
	if na_lava:
		nuvem(pos + Vector3(0, 0.6, 0), Color(0.85, 0.8, 0.78, 0.55), 22 if grande else 8, Vector2(1.2, 3.0) * k, Vector3(0, 6, 0),
			30.0, Vector3(0, 1.2, 0), 3.2, 0.8 * k, false)
		nuvem(pos, Color(1.0, 0.45, 0.08, 1.0), 16, Vector2(0.15, 0.35) * sqrt(k), Vector3(0, 9, 0), 40.0, Vector3(0, -14, 0), 1.0, 0.5 * k, true)
	if grande:
		Efeitos.onda_choque(fase, pos + Vector3(0, 0.4, 0), 6.0 * escala, Color(1.0, 0.45, 0.15))


# =============================================================================
#  Vida do cenário
# =============================================================================
func _vida_global() -> void:
	if fase.trilho == null:
		return
	# fagulhas dançando rente à lava (turbulência nas qualidades altas)
	var f := Efeitos.ambiente_particulas(Color(1.0, 0.62, 0.18, 1.0), 170, Vector3(62, 3.0, 90), 0.2, Vector3(0.3, 0.9, 0.0))
	f.position = Vector3(0, FaseVulcao.NIVEL_LAVA + 3.5 - fase.altura_trilho, -60)
	(f.process_material as ParticleProcessMaterial).turbulence_enabled = Game.qualidade() >= 1
	(f.process_material as ParticleProcessMaterial).turbulence_noise_strength = 1.6
	(f.process_material as ParticleProcessMaterial).turbulence_noise_scale = 3.0
	fase.trilho.add_child(f)
	# um pouco mais de cor (sem lavar a imagem: só saturação)
	if fase.ambiente != null:
		fase.ambiente.adjustment_saturation = maxf(fase.ambiente.adjustment_saturation, 1.14)
	_mat_enxofre = StandardMaterial3D.new()
	_mat_enxofre.albedo_color = Color(0.75, 0.62, 0.12)
	_mat_enxofre.roughness = 0.85
	_mat_enxofre.emission_enabled = true
	_mat_enxofre.emission = Color(1.0, 0.55, 0.1)
	_mat_enxofre.emission_energy_multiplier = 0.25
	var cm := CylinderMesh.new()
	cm.top_radius = 1.1
	cm.bottom_radius = 2.4
	cm.height = 0.9
	cm.radial_segments = 12
	cm.rings = 1
	cm.material = _mat_enxofre
	_malha_boca = cm
	_mat_cascata = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = CASCATA.replace("#RUIDO", Shaders.RUIDO)
	_mat_cascata.shader = sh


func _vida_trecho(raiz: Node3D, r: RandomNumberGenerator, indice: int, z0: float, z1: float) -> void:
	if _mat_cascata == null:
		return
	var dens := Game.densidade()
	# gêiseres de vapor nas margens
	for i in (2 if r.randf() < 0.35 * dens else (1 if r.randf() < 0.6 else 0)):
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var z := r.randf_range(z1, z0)
		var x := fase.terreno.centro_canion(z) + lado * r.randf_range(22.0, 50.0)
		if not pisavel("brasinha", x, z) or absf(x) < 18.0:
			continue
		_geiser(raiz, r, Vector3(x, _rocha(x, z), z))
	# cachoeira de lava descendo os terraços do paredão
	if indice % 4 == 1 and r.randf() < 0.85:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		_cascata(raiz, r, lado, r.randf_range(z1, z0))


func _geiser(raiz: Node3D, r: RandomNumberGenerator, pos: Vector3) -> void:
	var no := Node3D.new()
	raiz.add_child(no)
	no.global_position = pos
	var boca := MeshInstance3D.new()
	boca.mesh = _malha_boca
	boca.position.y = 0.15
	boca.scale = Vector3.ONE * r.randf_range(0.8, 1.3)
	boca.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boca.visibility_range_end = 420.0
	no.add_child(boca)
	# fiapo de vapor constante
	var fio := Efeitos.ambiente_particulas(Color(0.8, 0.76, 0.74, 0.35), 14, Vector3(0.6, 0.3, 0.6), 2.6, Vector3(0.4, 2.2, 0), false)
	fio.amount = maxi(int(14 * Game.densidade()), 6)
	fio.lifetime = 4.0
	fio.preprocess = 4.0
	fio.position.y = 0.8
	fio.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 26, 16))
	no.add_child(fio)
	_geiseres.append({"no": no, "prox": r.randf_range(0.5, 4.0), "pos": pos + Vector3(0, 0.8, 0)})


func _erupcao(g: Dictionary) -> void:
	var p: Vector3 = g["pos"]
	var nave := fase.jogador.global_position
	var d := p.distance_to(nave)
	nuvem(p, Color(0.88, 0.85, 0.83, 0.6), 34, Vector2(1.4, 4.2), Vector3(0, 24, 0), 7.0, Vector3(0.6, -2.0, 0), 3.6, 0.6, false)
	if d < 220.0:     # as fagulhas só se veem de perto
		nuvem(p, Color(1.0, 0.75, 0.35, 1.0), 18, Vector2(0.06, 0.16), Vector3(0, 20, 0), 14.0, Vector3(0, -12, 0), 2.0, 0.4, true)
	if d < 160.0:
		var st := _som("geiser")
		if st != null:
			var pl := _vozes[_vez]
			_vez = (_vez + 1) % _vozes.size()
			pl.stream = st
			pl.volume_db = -10.0 - clampf((d - 30.0) / 10.0, 0.0, 22.0)
			pl.pitch_scale = randf_range(0.85, 1.1)
			pl.play()


func _process(delta: float) -> void:
	super(delta)
	if _geiseres.is_empty() or fase == null or fase.jogador == null:
		return
	var nz := fase.jogador.global_position.z
	for i in range(_geiseres.size() - 1, -1, -1):
		var g: Dictionary = _geiseres[i]
		if not is_instance_valid(g["no"]):
			_geiseres.remove_at(i)
			continue
		var p: Vector3 = g["pos"]
		if p.z > nz + 40.0 or p.z < nz - 360.0:
			continue
		g["prox"] = float(g["prox"]) - delta
		if float(g["prox"]) <= 0.0:
			g["prox"] = randf_range(3.5, 8.0)
			_erupcao(g)


## Cachoeira de lava: faixa que acompanha os terraços do paredão de cima a
## baixo (rente à rocha), com o brilho e o vapor no pé.
func _cascata(raiz: Node3D, r: RandomNumberGenerator, lado: float, z: float) -> void:
	var c := fase.terreno.centro_canion(z)
	var larg := r.randf_range(4.0, 8.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var linhas: Array = []
	var v := 0.0
	var ant := Vector3.ZERO
	var ax := 86.0
	var pe := Vector3.ZERO
	while ax > 18.0:
		var x := c + lado * ax
		# por cima dos degraus dos terraços (o maior chão em volta)
		var y := maxf(_rocha(x, z), maxf(_rocha(x - lado * 1.4, z), _rocha(x + lado * 1.4, z) - 0.6)) + 0.6
		var p := Vector3(x, y, z)
		if not linhas.is_empty():
			v += p.distance_to(ant)
		ant = p
		var ondula := sin(ax * 0.21 + z * 0.1) * 0.8
		linhas.append([Vector3(x, y, z - larg * 0.5 + ondula), Vector3(x, y, z + larg * 0.5 + ondula), v])
		pe = p
		if y < FaseVulcao.NIVEL_LAVA + 0.6:
			break
		ax -= 1.1
	if linhas.size() < 4:
		return
	var tot := float(linhas[-1][2])
	for i in linhas.size():
		var l: Array = linhas[i]
		for j in 2:
			st.set_uv(Vector2(float(j), float(l[2])))
			st.set_uv2(Vector2(float(l[2]) / maxf(tot, 1.0), larg))
			st.add_vertex(l[j])
	for i in linhas.size() - 1:
		var a := i * 2
		st.add_index(a)
		st.add_index(a + 2)
		st.add_index(a + 1)
		st.add_index(a + 1)
		st.add_index(a + 2)
		st.add_index(a + 3)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat_cascata
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 900.0
	raiz.add_child(mi)
	# pé da cachoeira: vapor e luz
	var vap := Efeitos.ambiente_particulas(Color(0.75, 0.6, 0.55, 0.4), 26, Vector3(larg * 0.5, 0.5, larg * 0.5), 4.0, Vector3(0.5, 3.0, 0), false)
	vap.amount = maxi(int(26 * Game.densidade()), 8)
	vap.lifetime = 4.5
	vap.preprocess = 4.5
	vap.visibility_aabb = AABB(Vector3(-15, -3, -15), Vector3(30, 40, 30))
	raiz.add_child(vap)
	vap.global_position = pe + Vector3(0, 1.0, 0)
	if Game.qualidade() >= 1:
		var luz := OmniLight3D.new()
		luz.light_color = Color(1.0, 0.42, 0.1)
		luz.light_energy = 2.2
		luz.omni_range = 26.0
		luz.shadow_enabled = false
		luz.distance_fade_enabled = true
		luz.distance_fade_begin = 260.0
		luz.distance_fade_length = 60.0
		raiz.add_child(luz)
		luz.global_position = pe + Vector3(-lado * 3.0, 4.0, 0)


## Lava escorrendo: crosta escura que racha e corre, bordas recortadas.
const CASCATA := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;
#RUIDO
varying vec2 v_uv;
varying vec2 v_uv2;
void vertex() {
	v_uv = UV;
	v_uv2 = UV2;
}
void fragment() {
	float u = v_uv.x;
	float s = v_uv.y;
	float corre = s - TIME * 5.5;
	float borda = fbm3(vec3(s * 0.35, 0.0, 3.0), 3);
	float m = smoothstep(0.0, 0.12 + borda * 0.1, u) * smoothstep(0.0, 0.12 + (1.0 - borda) * 0.1, 1.0 - u);
	ALPHA = m;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	float n = fbm3(vec3(u * 3.0, corre * 0.45, 1.7), 4);
	float n2 = ruido3(vec3(u * 9.0, corre * 1.3, 5.0));
	float crosta = smoothstep(0.52, 0.66, n + (1.0 - m) * 0.4);
	vec3 quente = mix(vec3(1.0, 0.3, 0.03), vec3(1.0, 0.8, 0.3), smoothstep(0.3, 0.75, n2));
	vec3 c = mix(quente, vec3(0.07, 0.04, 0.035), crosta);
	ALBEDO = c * 0.4;
	ROUGHNESS = mix(0.35, 0.9, crosta);
	EMISSION = quente * (1.0 - crosta * 0.92) * (2.6 + 1.2 * n2) * (0.65 + 0.35 * v_uv2.x);
}
"""

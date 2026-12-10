class_name FaunaCristalis
extends FaunaPlaneta
## =============================================================================
##  GALÁXIA X — vida de CRISTALIS (o cânion de cristal e o Lago Espelhado).
##
##  Criada pela FaseCristal em _configurar_ambiente (FaunaCristalis.instalar).
##  Bichos (modelos3d/fauna_areia_cristal.glb, ModelosFaunaAreiaCristal):
##    drusa     — manada de hexápodes com geodos de ametista no lombo; no
##                alerta a crista de prismas acende, depois debandam.
##    talhador  — predador de lâminas de obsidiana nos antebraços; corre atrás
##                das drusas com as foices erguidas.
##    prismela  — bando de mariposas de asas de vitral: as luzes da nave as
##                atraem, e elas se dispersam quando a nave chega perto.
##    opalina   — sinos translúcidos que flutuam pulsando sobre o vale, com o
##                coração de cristal aceso no ritmo do pulso.
##    carrilhao — o colosso: atravessa o lago por cima do trilho, com tubos de
##                cristal no lombo que cantam (o corpo acende no canto).
##  Cenário vivo: faíscas de luz refratada nos cristais das encostas e no
##  lago, e pó cintilante em arco-íris no ar (sem névoa que tape a vista).
## =============================================================================

## Onde o carrilhão cruza o lago: o vale passa pelo trilho (centro perto de
## x = 0) e ainda longe da fortaleza do Arquiteto.
const D_COLOSSO := [785.0, 1570.0, 3140.0]

const ESP_CRISTALIS := {
	"drusa": {"modo": "manada", "hp": 25.0, "pontos": 110, "escala": [1.1, 1.35], "margem": [22.0, 40.0], "livre": 20.0, "plato": 0.75,
		"alarme": 115.0, "vis": 650.0, "a": 1.6, "grande": true, "voz": 1.0, "corpo": 1.1, "brilha": true, "tam_queda": 1.6,
		"formas": [["cabeca", 0.6], ["crista", 0.7]], "cor_golpe": Color(0.85, 0.75, 1.0), "cor_onda": Color(0.7, 0.6, 1.0)},
	"talhador": {"modo": "cacador", "hp": 9.0, "pontos": 80, "escala": [1.1, 1.3], "margem": [22.0, 40.0], "livre": 20.0,
		"alarme": 85.0, "vis": 480.0, "a": 1.4, "grande": false, "voz": 1.0, "corpo": 0.7, "brilha": true, "tam_queda": 1.2,
		"formas": [["cabeca", 0.5], ["cauda2", 0.35]], "cor_golpe": Color(0.7, 0.9, 1.0)},
	"prismela": {"modo": "voo", "hp": 2.0, "pontos": 40, "escala": [1.0, 1.4], "margem": [20.0, 40.0], "livre": 20.0,
		"altura": [5.0, 20.0], "alt_trilho": [-7.0, 5.0], "alarme": 42.0, "vis": 380.0, "a": 0.5, "grande": false, "voz": 1.0, "corpo": 0.35,
		"tam_queda": 0.5, "formas": [["cabeca", 0.3]], "asas_caixa": [2.6, 0.3, 1.6], "cor_golpe": Color(1.0, 0.8, 1.0)},
	"opalina": {"modo": "deriva", "hp": 5.0, "pontos": 70, "escala": [1.1, 1.6], "margem": [16.0, 44.0], "livre": 16.0,
		"altura": [12.0, 34.0], "alarme": 70.0, "vis": 620.0, "a": 1.0, "grande": false, "voz": 1.0, "corpo": 1.9, "brilha": true,
		"tam_queda": 1.0, "formas": [], "cor_golpe": Color(0.8, 1.0, 1.0)},
	"carrilhao": {"modo": "colosso", "hp": 1.0e9, "pontos": 0, "escala": [2.35, 2.45], "imortal": true, "vis": 0.0,
		"a": 6.0, "grande": true, "voz": 1.0, "corpo": 8.0, "pata_x": 10.6, "pata_z": 6.0, "canta": true, "brilha": true,
		"formas": [["cabeca", 3.5]], "cor_golpe": Color(0.8, 0.9, 1.0)},
}

var _faiscas: Array[GPUParticles3D] = []
var _po: GPUParticles3D


static func instalar(f: FaseBase) -> FaunaCristalis:
	if Game.args.has("sem_fauna") and Game.args.has("sem_ambiente_vivo"):
		return null
	var fa := FaunaCristalis.new()
	fa.name = "FaunaCristalis"
	fa.ESP = ESP_CRISTALIS
	fa.tema_queda = "cristal"
	fa.distancias_colosso = D_COLOSSO.duplicate()
	fa._instalar_em(f)
	return fa


func _nome_aquecer() -> String:
	return "fauna_aquecer_cristalis"


func _nivel_agua() -> float:
	return FaseCristal.NIVEL_LAGO


func _max_ax() -> float:
	return 44.0


func _estilo_plataforma() -> String:
	return "colunas"


func _mat_plataforma() -> Material:
	return ModelosCristalis.mat("rocha")


func _povoar(r: RandomNumberGenerator, indice: int, z0: float, z1: float) -> void:
	var dens := Game.densidade()
	var zm := (z0 + z1) * 0.5
	if -z0 > fase.comprimento * FaseCristal.INICIO_FORTALEZA:
		# na fortaleza do Arquiteto só as mariposas e os sinos se arriscam
		if indice % 4 == 1 and r.randf() < 0.6:
			_bando(r, "prismela", 4 + int(round(3.0 * dens * r.randf())), zm)
		return
	if indice % 6 == 2 and r.randf() < 0.85:
		_manada(r, "drusa", 3 + int(round(2.0 * dens * r.randf())), zm, 7.0)
	if indice % 8 == 5:
		_cacada(r, "drusa", "talhador", zm, 2 + r.randi_range(0, 1))
	if indice % 3 == 1 and r.randf() < 0.7:
		_bando(r, "prismela", 5 + int(round(4.0 * dens * r.randf())), zm)
	if indice % 5 == 0 and r.randf() < 0.8:
		_bando(r, "opalina", 2 + int(round(1.0 * dens * r.randf())), zm)


func _teste(r: RandomNumberGenerator, e: String, z: float) -> void:
	if e == "talhador":
		_cacada(r, "drusa", "talhador", z, 3)
	else:
		super(r, e, z)


## O carrilhão acende os tubos de cristal do lombo quando canta.
func _ao_criar_colosso(b: FaunaPlaneta.Bicho) -> void:
	var p := emissor("estilhacos", 40)
	var pm := (p.process_material as ParticleProcessMaterial).duplicate() as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(5.0, 3.0, 9.0)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 30.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.0
	pm.gravity = Vector3(0, -0.6, 0)
	pm.angular_velocity_min = -90.0
	pm.angular_velocity_max = 90.0
	p.process_material = pm
	p.lifetime = 2.4
	p.amount_ratio = 0.2
	p.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 80, 80))
	p.position = Vector3(0, 27.0, 1.0)
	b.no.add_child(p)
	b.extra = p


# =============================================================================
#  Cenário vivo: faíscas de luz refratada e pó cintilante
# =============================================================================
func _ambiente_criar() -> void:
	var dens := Game.densidade()
	# luz e cor um pouco mais vivas, sem lavar nem enevoar
	fase.ambiente.adjustment_saturation = maxf(fase.ambiente.adjustment_saturation, 1.18)
	fase.ambiente.ambient_light_energy = maxf(fase.ambiente.ambient_light_energy, 0.62)
	# de longe: borda escurecida e um aro frio fino (lê contra o violeta)
	if com_bichos:
		for m in ["pele", "duro"]:
			ModelosFaunaAreiaCristal.ajustar(m, "silhueta", 0.35)
			ModelosFaunaAreiaCristal.ajustar(m, "aro", 0.9)
			ModelosFaunaAreiaCristal.ajustar(m, "cor_aro", Color(0.6, 0.8, 1.0))
	# faíscas: dos dois lados (cristais das encostas) e rente ao lago
	for lado: float in [-1.0, 1.0]:
		var f := _faisca(int(120 * dens) + 30, Vector3(46.0, 32.0, 190.0), Vector2(3.0, 9.0))
		f.set_meta("lado", lado)
		add_child(f)
		_faiscas.append(f)
	var lago := _faisca(int(70 * dens) + 20, Vector3(26.0, 0.6, 170.0), Vector2(1.6, 4.5))
	lago.set_meta("lado", 0.0)
	add_child(lago)
	_faiscas.append(lago)
	# pó cintilante em arco-íris, preso ao trilho
	_po = _faisca(int(220 * dens) + 60, Vector3(46.0, 22.0, 90.0), Vector2(0.12, 0.3))
	(_po.process_material as ParticleProcessMaterial).gravity = Vector3(0, 0.15, 0)
	(_po.process_material as ParticleProcessMaterial).turbulence_enabled = Game.qualidade() >= 2
	_po.lifetime = 4.0
	_po.preprocess = 4.0
	_po.local_coords = false
	_po.position = Vector3(0, 0, -60)
	fase.trilho.add_child(_po)


## Emissor de cintilações: cada partícula é uma estrela que pisca uma ou duas
## vezes, com a cor girada no arco-íris (luz que se parte no cristal).
func _faisca(qtd: int, caixa: Vector3, tamanho: Vector2) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = caixa
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.2
	pm.scale_min = tamanho.x
	pm.scale_max = tamanho.y
	pm.angle_min = -12.0
	pm.angle_max = 12.0
	pm.color = Color(1.0, 0.45, 0.75)
	pm.hue_variation_min = -0.5
	pm.hue_variation_max = 0.5
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.08, Color(1.5, 1.5, 1.5, 1))
	g.add_point(0.22, Color(0.4, 0.4, 0.4, 0.2))
	g.add_point(0.38, Color(1.2, 1.2, 1.2, 0.8))
	g.add_point(0.55, Color(0.0, 0.0, 0.0, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.albedo_texture = FaunaPlaneta.textura_estrela()
	m.albedo_color = Color(2.2, 2.2, 2.2, 1.0)
	m.disable_fog = false
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(qtd, 16)
	p.lifetime = 1.6
	p.preprocess = 1.6
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(-caixa * 1.5 - Vector3(0, 5, 0), caixa * 3.0 + Vector3(0, 10, 0))
	return p


func _ambiente_atualizar(_delta: float, nave: Vector3) -> void:
	var t := fase.terreno
	if t == null:
		return
	for f: GPUParticles3D in _faiscas:
		var lado: float = f.get_meta("lado")
		var z := nave.z - 210.0
		var c := t.centro_canion(z)
		if lado == 0.0:
			f.global_position = Vector3(c, FaseCristal.NIVEL_LAGO + 0.4, z)
		else:
			f.global_position = Vector3(c + lado * 92.0, 34.0, z)

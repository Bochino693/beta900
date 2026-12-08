class_name FaseCidade
extends FaseBase
## =============================================================================
##  FERRUM — o Planeta dos Robôs. Fase "Cidade do Grande Soldador".
##  Voo em paralelo à cidade-fábrica: à esquerda, prédios com janelas acesas,
##  chaminés e telões de propaganda do império; à direita, o lago de metal
##  derretido com torres de resfriamento, guindastes e caçambas despejando aço.
##  Embaixo, o viaduto elevado por onde marcham os robôs da Legião.
##  Missão: abrir as cápsulas de controle e libertar os robôs operários.
##  Chefe: O GRANDE SOLDADOR, imperador de Ferrum.
## =============================================================================

const PISO := -6.0          # chão da cidade
const NIVEL_LAGO := -2.0    # superfície do metal derretido
const DECK_Y := 12.0        # topo do viaduto
const DECK_MEIA := 30.0     # meia largura do viaduto
const PROPAGANDA := [
	"GLÓRIA AO\nGRANDE SOLDADOR",
	"TRABALHE.\nOBEDEÇA.\nSOLDE.",
	"LEGIÃO FERRUM\nA FORJA É ETERNA",
	"O IMPERADOR\nVÊ TUDO",
]
const CORES_CONTAINER := [
	Color(0.7, 0.16, 0.1), Color(0.12, 0.3, 0.6), Color(0.85, 0.5, 0.08), Color(0.2, 0.45, 0.25),
]

var _cubo: BoxMesh
var _cil: CylinderMesh
var _mat_predio: ShaderMaterial
var _mat_predio_frio: ShaderMaterial
var _mat_concreto: StandardMaterial3D
var _mat_deck: StandardMaterial3D
var _mat_escuro: StandardMaterial3D
var _mat_aco: StandardMaterial3D
var _mat_amarelo: StandardMaterial3D
var _mat_faixa: StandardMaterial3D
var _mat_cano: StandardMaterial3D
var _mat_lampada: StandardMaterial3D
var _mat_luz_vermelha: StandardMaterial3D
var _mat_brasa: StandardMaterial3D
var _mat_aco_liquido: StandardMaterial3D
var _mat_feixe: StandardMaterial3D
var _mat_torre_resfr: StandardMaterial3D


func _tipos_para_aquecer() -> Array:
	return ["drone", "soldadinho", "torreta", "robo", "sentinela", "mina"]


func _configurar_ambiente() -> void:
	tema = "cidade"
	altura_trilho = 24.0
	limite_y_min = -6.0
	# céu de fim de tarde coberto de fuligem
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_dia", {
		"cor_zenite": Color(0.16, 0.09, 0.1), "cor_horizonte": Color(0.95, 0.45, 0.17),
		"cor_chao": Color(0.07, 0.045, 0.035), "cor_nuvem": Color(0.42, 0.28, 0.24), "cobertura": 0.9,
	})
	ceu.radiance_size = Sky.RADIANCE_SIZE_128
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ambiente.ambient_light_energy = 0.65
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.55, 0.3, 0.18)
	ambiente.fog_density = 0.0042
	ambiente.fog_aerial_perspective = 0.4
	ambiente.fog_sky_affect = 0.3
	ambiente.volumetric_fog_density = 0.009
	ambiente.volumetric_fog_albedo = Color(1.0, 0.78, 0.6)
	ambiente.volumetric_fog_anisotropy = 0.6
	ambiente.volumetric_fog_length = 180.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.set_meta("quer_ssr", true)
	ambiente.adjustment_enabled = true
	ambiente.adjustment_saturation = 1.1
	ambiente.adjustment_contrast = 1.08
	ambiente.glow_intensity = 1.0
	# sol baixo e avermelhado sobre o lago (à frente, à direita)
	sol.light_color = Color(1.0, 0.56, 0.3)
	sol.light_energy = 1.35
	sol.rotation_degrees = Vector3(-13, 158, 0)
	sol.light_volumetric_fog_energy = 2.6
	# chão plano da cidade (malha larga e leve)
	terreno = Terreno.new()
	terreno.configurar(
		{"t_base": PISO, "t_amp": 0.22, "t_canyon_ini": 900.0, "t_canyon_fim": 1000.0,
		"t_canyon_alt": 0.0, "t_vale": 0.0, "t_meandro": 0.0, "largura": 680.0, "passo": 5.0},
		{"cor_baixa": Color(0.11, 0.095, 0.085), "cor_media": Color(0.17, 0.14, 0.12),
		"cor_alta": Color(0.22, 0.18, 0.15), "cor_rocha": Color(0.16, 0.13, 0.11), "rugosidade": 0.92})
	add_child(terreno)
	# lago de metal derretido (à direita do viaduto)
	var lago := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(640, 1100)
	lago.mesh = pm
	lago.material_override = Shaders.material("metal_fundido", {})
	lago.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lago.position = Vector3(DECK_MEIA + 4.0 + 320.0, NIVEL_LAGO, 0)
	add_child(lago)
	seguir_trilho(lago, -420.0)
	# o brilho do metal ilumina o viaduto e a nave por baixo
	for par in [[Vector3(62, 3, 0), -30.0], [Vector3(62, 3, 0), -150.0]]:
		var luz := OmniLight3D.new()
		luz.light_color = Color(1.0, 0.45, 0.12)
		luz.light_energy = 3.0
		luz.omni_range = 95.0
		luz.omni_attenuation = 1.4
		luz.position = par[0]
		luz.shadow_enabled = false
		add_child(luz)
		seguir_trilho(luz, float(par[1]))
	# brasas subindo do lago e fuligem no ar
	var brasas := Efeitos.ambiente_particulas(Color(1.0, 0.55, 0.18, 0.95), 320, Vector3(70, 12, 90), 0.14, Vector3(-0.4, 1.8, 0))
	brasas.position = Vector3(55, -8, -70)
	trilho.add_child(brasas)
	var fuligem := Efeitos.ambiente_particulas(Color(0.35, 0.3, 0.28, 0.55), 380, Vector3(42, 22, 70), 0.11, Vector3(0.5, -0.25, 0), false)
	fuligem.position = Vector3(0, 0, -50)
	trilho.add_child(fuligem)
	# malhas e materiais
	_cubo = Modelos.cubo()
	_cil = Modelos.cilindro(0.5, 14)
	_mat_predio = Shaders.material("predio", {
		"cor_parede": Color(0.22, 0.19, 0.17), "cor_janela_a": Color(1.0, 0.6, 0.24),
		"cor_janela_b": Color(1.0, 0.85, 0.55), "acesas": 0.42, "energia": 2.8,
	})
	_mat_predio_frio = Shaders.material("predio", {
		"cor_parede": Color(0.13, 0.14, 0.16), "cor_janela_a": Color(0.35, 0.8, 1.0),
		"cor_janela_b": Color(1.0, 0.25, 0.12), "acesas": 0.3, "energia": 3.0, "celula": Vector2(2.0, 2.8),
	})
	_mat_concreto = Modelos.mat(Color(0.3, 0.28, 0.26), 0.05, 0.9)
	_mat_deck = Modelos.mat(Color(0.17, 0.165, 0.16), 0.2, 0.75)
	_mat_escuro = Modelos.mat(Color(0.07, 0.07, 0.075), 0.85, 0.42)
	_mat_aco = Modelos.mat(Color(0.34, 0.33, 0.32), 0.92, 0.35)
	_mat_amarelo = Modelos.mat(Color(0.92, 0.6, 0.07), 0.5, 0.42)
	_mat_faixa = Modelos.mat(Color(0.95, 0.75, 0.1), 0.1, 0.6, Color(1.0, 0.7, 0.1), 0.25)
	_mat_cano = Modelos.mat(Color(0.42, 0.24, 0.16), 0.85, 0.45)
	_mat_lampada = Modelos.brilho(Color(1.0, 0.72, 0.4), 5.0)
	_mat_luz_vermelha = Modelos.mat(Color(0.2, 0.02, 0.02), 0.0, 0.5, Color(1.0, 0.08, 0.05), 6.0).duplicate()
	_mat_brasa = Modelos.brilho(Color(1.0, 0.42, 0.08), 5.0)
	_mat_aco_liquido = Modelos.brilho(Color(1.0, 0.6, 0.15), 8.0)
	_mat_feixe = Modelos.brilho(Color(0.55, 0.9, 1.0), 9.0).duplicate()
	_mat_torre_resfr = Modelos.mat(Color(0.42, 0.4, 0.38), 0.0, 0.95)
	# luzes de aviso das antenas piscam juntas
	var tw := create_tween().set_loops()
	tw.tween_property(_mat_luz_vermelha, "emission_energy_multiplier", 0.2, 0.55)
	tw.tween_property(_mat_luz_vermelha, "emission_energy_multiplier", 6.0, 0.25)
	# feixes dos portões de solda tremulam
	var tw2 := create_tween().set_loops()
	tw2.tween_property(_mat_feixe, "albedo_color", Color(0.55, 0.9, 1.0) * 4.5, 0.06)
	tw2.tween_property(_mat_feixe, "albedo_color", Color(0.55, 0.9, 1.0) * 9.0, 0.06)


## Torres e robôs pisam no viaduto; fora dele, no chão da cidade.
func altura_chao(x: float, z: float) -> float:
	if absf(x) < DECK_MEIA:
		return DECK_Y
	return terreno.altura(x, z)


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(60.0, "Siga o viaduto ao lado da cidade-fábrica", UI.COR_DESTAQUE)
	_onda(150.0, "drone", "v", 5)
	_onda(260.0, "soldadinho", "linha", 6, {"y": 2.0})
	_texto(330.0, "Cápsulas de controle! Atire para libertar os robôs operários", UI.COR_SUCESSO)
	_capsula_ev(380.0, -6.0, 2.0)
	_onda(440.0, "torreta", "torres", 3)
	_capsula_ev(520.0, 7.0, -2.0)
	_aneis_ev(600.0, 5)
	_onda(680.0, "robo", "andadores", 3)
	_onda(760.0, "soldadinho", "circulo", 8)
	_item_ev(820.0, "laser", 0.0, 2.0)
	_capsula_ev(900.0, 0.0, 4.0)
	_onda(960.0, "sentinela", "escolta", 3)
	_onda(1080.0, "drone", "kamikaze", 4)
	_onda(1160.0, "torreta", "torres", 4)
	_texto(1240.0, "Os telões exaltam o imperador. Ninguém em Ferrum é livre.", UI.COR_PERIGO)
	_capsula_ev(1300.0, -9.0, 0.0)
	_capsula_ev(1330.0, 9.0, 0.0)
	_onda(1400.0, "soldadinho", "v", 7)
	_onda(1500.0, "robo", "andadores", 4)
	_item_ev(1580.0, "escudo", 0.0, 0.0)
	_onda(1640.0, "drone", "cruzar", 6, {"lado": 1.0})
	_aneis_ev(1740.0, 6)
	_capsula_ev(1820.0, 4.0, 5.0)
	_onda(1880.0, "sentinela", "escolta", 4)
	_onda(2000.0, "torreta", "torres", 5)
	_texto(2080.0, "Guindastes giratórios à frente: passe por cima ou por baixo!", UI.COR_DESTAQUE)
	_onda(2150.0, "soldadinho", "coluna", 6, {"x": 5.0})
	_item_ev(2240.0, "bomba", -3.0, 2.0)
	_capsula_ev(2300.0, -5.0, -3.0)
	_onda(2380.0, "robo", "andadores", 5)
	_onda(2460.0, "mina", "minas", 10)
	_onda(2580.0, "soldadinho", "cruzar", 6, {"lado": -1.0})
	_capsula_ev(2660.0, 8.0, 3.0)
	_aneis_ev(2740.0, 7)
	_onda(2820.0, "sentinela", "escolta", 4, {"duracao": 11.0})
	_item_ev(2920.0, "laser", 2.0, 0.0)
	_onda(3000.0, "torreta", "torres", 6)
	_capsula_ev(3080.0, -7.0, 4.0)
	_capsula_ev(3110.0, 0.0, -4.0)
	_onda(3180.0, "drone", "circulo", 10)
	_texto(3280.0, "O calor aumenta... a Grande Forja está perto.", UI.COR_PERIGO)
	_onda(3340.0, "robo", "andadores", 6)
	_onda(3440.0, "soldadinho", "v", 9, {"y": 3.0})
	_item_ev(3520.0, "escudo", 0.0, 2.0)
	_onda(3600.0, "drone", "kamikaze", 5)
	_capsula_ev(3680.0, 6.0, -1.0)
	_onda(3760.0, "sentinela", "escolta", 5, {"duracao": 12.0})
	_onda(3880.0, "torreta", "torres", 6)
	_onda(3960.0, "soldadinho", "linha", 8)
	_capsula_ev(4040.0, -4.0, 3.0)
	_onda(4120.0, "mina", "minas", 12)
	_onda(4240.0, "robo", "andadores", 4)
	_texto(4400.0, "A GRANDE FORJA — o trono do imperador", UI.COR_PERIGO)
	_item_ev(4500.0, "escudo", 0.0, 0.0)
	_item_ev(4530.0, "bomba", 3.0, 2.0)


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "soldador"
	return c


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var d := -z0
	_viaduto(raiz, z0, z1, indice)
	_cidade(raiz, r, z0, z1, indice, dens)
	_margem_lago(raiz, r, z0, z1, indice, dens)
	if indice % 4 == 1:
		_telao(raiz, (z0 + z1) * 0.5, indice)
	if d > 4250.0:
		_grande_forja(raiz, (z0 + z1) * 0.5, indice)
	# cenário decorativo não projeta sombra (só prédios e o tabuleiro)
	for c in raiz.get_children():
		if c is MeshInstance3D and not c.has_meta("sombra"):
			(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# --- obstáculos
	if not trecho_livre_para_obstaculos(z0):
		return
	var zc := (z0 + z1) * 0.5
	var sorteio := r.randf()
	if sorteio < 0.18:
		_tubulacao(raiz, r, zc)
	elif sorteio < 0.3 and d > 800.0:
		_guindaste_giratorio(raiz, r, zc)
	elif sorteio < 0.42 and d > 600.0:
		_portao_solda(raiz, r, zc)
	elif sorteio < 0.54:
		_containers(raiz, r, zc)
	elif sorteio < 0.66:
		_pilone(raiz, r, r.randf_range(-11.0, 11.0), zc)
	elif sorteio < 0.72:
		_pilone(raiz, r, -8.0, z0 - 10.0)
		_pilone(raiz, r, 8.0, z0 - 36.0)


## Viaduto elevado: tabuleiro, pilares, faixas, guarda-corpos e postes.
func _viaduto(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var zc := (z0 + z1) * 0.5
	var comp := z0 - z1 + 0.2
	var tab := Modelos.parte(raiz, _cubo, _mat_deck, Vector3(0, DECK_Y - 1.2, zc), Vector3.ZERO, Vector3(DECK_MEIA * 2.0, 2.4, comp))
	tab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Game.sombras_ativas() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tab.set_meta("sombra", true)
	for lado in [-1.0, 1.0]:
		Modelos.parte(raiz, _cubo, _mat_escuro, Vector3(lado * (DECK_MEIA - 1.5), DECK_Y - 3.4, zc), Vector3.ZERO, Vector3(2.0, 2.2, comp))
		Modelos.parte(raiz, _cubo, _mat_faixa, Vector3(lado * DECK_MEIA, DECK_Y + 0.55, zc), Vector3.ZERO, Vector3(0.7, 1.1, comp))
		var alt := DECK_Y - 2.4 - PISO
		Modelos.parte(raiz, _cubo, _mat_concreto, Vector3(lado * 17.0, PISO + alt * 0.5, zc), Vector3.ZERO, Vector3(4.0, alt, 4.0))
	Modelos.parte(raiz, _cubo, _mat_concreto, Vector3(0, DECK_Y - 3.8, zc), Vector3.ZERO, Vector3(42.0, 2.8, 4.5))
	# faixas da pista e chevrons de perigo
	var faixas: Array = []
	for x in [-10.0, 10.0]:
		var z := z0 - 2.0
		while z > z1:
			faixas.append(Transform3D(Basis.from_scale(Vector3(0.35, 0.06, 3.0)), Vector3(x, DECK_Y + 0.02, z)))
			z -= 7.0
	for lado in [-1.0, 1.0]:
		faixas.append(Transform3D(Basis.from_scale(Vector3(0.25, 0.06, comp)), Vector3(lado * (DECK_MEIA - 2.0), DECK_Y + 0.02, zc)))
	multimesh(raiz, _cubo, _mat_faixa, faixas)
	# postes de luz nas bordas
	var postes: Array = []
	var bracos: Array = []
	var lampadas: Array = []
	for lado in [-1.0, 1.0]:
		for k in 2:
			var z := z0 - 12.5 - k * 25.0
			postes.append(Transform3D(Basis.from_scale(Vector3(0.35, 8.0, 0.35)), Vector3(lado * (DECK_MEIA - 1.0), DECK_Y + 4.0, z)))
			bracos.append(Transform3D(Basis.from_scale(Vector3(3.2, 0.3, 0.5)), Vector3(lado * (DECK_MEIA - 2.5), DECK_Y + 8.0, z)))
			lampadas.append(Transform3D(Basis.from_scale(Vector3(1.2, 0.2, 0.6)), Vector3(lado * (DECK_MEIA - 3.8), DECK_Y + 7.8, z)))
	multimesh(raiz, _cil, _mat_escuro, postes)
	multimesh(raiz, _cubo, _mat_escuro, bracos)
	multimesh(raiz, _cubo, _mat_lampada, lampadas)
	if Game.qualidade() >= 2 and indice % 2 == 0:
		var luz := OmniLight3D.new()
		luz.light_color = Color(1.0, 0.72, 0.42)
		luz.light_energy = 2.2
		luz.omni_range = 24.0
		luz.position = Vector3(-(DECK_MEIA - 4.0), DECK_Y + 7.0, z0 - 12.5)
		raiz.add_child(luz)


## Cidade-fábrica à esquerda: prédios (MultiMesh com shader de janelas),
## terraços, antenas com luz de aviso e chaminés soltando fumaça.
func _cidade(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, indice: int, dens: float) -> void:
	var quentes: Array = []
	var cores_q: Array = []
	var frios: Array = []
	var cores_f: Array = []
	var antenas: Array = []
	var luzes: Array = []
	var dutos: Array = []
	var n := int(12 * dens) + 5
	for i in n:
		var w := r.randf_range(10.0, 24.0)
		var prof := r.randf_range(10.0, 22.0)
		var dist := 44.0 + pow(r.randf(), 1.4) * 230.0
		var h := r.randf_range(16.0, 40.0) + (dist - 44.0) * r.randf_range(0.12, 0.42)
		var px := -dist - w * 0.5
		var pz := r.randf_range(z1 + prof * 0.5, z0 - prof * 0.5)
		var tinta := Color(1.0, 1.0, 1.0).lerp(Color(1.0, 0.75, 0.6), r.randf() * 0.6).darkened(r.randf() * 0.3)
		var t := Transform3D(Basis.from_scale(Vector3(w, h, prof)), Vector3(px, PISO + h * 0.5, pz))
		var quente := r.randf() < 0.62
		(quentes if quente else frios).append(t)
		(cores_q if quente else cores_f).append(tinta)
		var topo := PISO + h
		# terraço / bloco superior recuado
		if r.randf() < 0.45:
			var h2 := h * r.randf_range(0.18, 0.45)
			var t2 := Transform3D(Basis.from_scale(Vector3(w * 0.6, h2, prof * 0.6)), Vector3(px, topo + h2 * 0.5, pz))
			(quentes if quente else frios).append(t2)
			(cores_q if quente else cores_f).append(tinta)
			topo += h2
		# dutos e caixas d'água no telhado
		if r.randf() < 0.5:
			dutos.append(Transform3D(Basis.from_scale(Vector3(w * 0.3, 2.2, prof * 0.25)), Vector3(px + w * 0.2, PISO + h + 1.1, pz - prof * 0.2)))
		# antena com luz de aviso
		if r.randf() < 0.35:
			var ha := r.randf_range(8.0, 22.0)
			var ax := px + r.randf_range(-w * 0.25, w * 0.25)
			antenas.append(Transform3D(Basis.from_scale(Vector3(0.45, ha, 0.45)), Vector3(ax, topo + ha * 0.5, pz)))
			luzes.append(Transform3D(Basis.from_scale(Vector3.ONE * 1.0), Vector3(ax, topo + ha + 0.4, pz)))
	# arranha-céus distantes (silhuetas na fuligem)
	for i in 2:
		var w := r.randf_range(24.0, 40.0)
		var h := r.randf_range(120.0, 220.0)
		var px := -r.randf_range(300.0, 440.0)
		var pz := r.randf_range(z1, z0)
		(frios if i == 0 else quentes).append(Transform3D(Basis.from_scale(Vector3(w, h, w)), Vector3(px, PISO + h * 0.5, pz)))
		(cores_f if i == 0 else cores_q).append(Color(0.8, 0.8, 0.85))
		antenas.append(Transform3D(Basis.from_scale(Vector3(0.8, 30.0, 0.8)), Vector3(px, PISO + h + 15.0, pz)))
		luzes.append(Transform3D(Basis.from_scale(Vector3.ONE * 2.2), Vector3(px, PISO + h + 30.5, pz)))
	if not quentes.is_empty():
		multimesh(raiz, _cubo, _mat_predio, quentes, cores_q, true)
	if not frios.is_empty():
		multimesh(raiz, _cubo, _mat_predio_frio, frios, cores_f, true)
	if not dutos.is_empty():
		multimesh(raiz, _cubo, _mat_aco, dutos)
	if not antenas.is_empty():
		multimesh(raiz, _cil, _mat_escuro, antenas)
		multimesh(raiz, Modelos.esfera(8), _mat_luz_vermelha, luzes)
	# chaminé industrial com fumaça e boca incandescente
	if indice % 3 == 0:
		var cx := -r.randf_range(70.0, 150.0)
		var cz := r.randf_range(z1, z0)
		var ch := r.randf_range(60.0, 95.0)
		var cr := r.randf_range(2.6, 4.0)
		Modelos.parte(raiz, Modelos.cilindro(0.4, 16), _mat_concreto, Vector3(cx, PISO + ch * 0.5, cz), Vector3.ZERO, Vector3(cr * 2.0, ch, cr * 2.0))
		for k in 3:
			Modelos.parte(raiz, _cil, _mat_faixa if k % 2 == 0 else _mat_escuro, Vector3(cx, PISO + ch * (0.55 + k * 0.12), cz), Vector3.ZERO, Vector3(cr * 2.0 * (0.92 - k * 0.1), 2.0, cr * 2.0 * (0.92 - k * 0.1)))
		Modelos.parte(raiz, _cil, _mat_brasa, Vector3(cx, PISO + ch + 0.1, cz), Vector3.ZERO, Vector3(cr * 0.75, 0.4, cr * 0.75))
		if dens >= 0.6:
			var fumaca := Efeitos.ambiente_particulas(Color(0.22, 0.19, 0.18, 0.55), 46, Vector3(2, 1, 2), 8.0, Vector3(1.4, 4.0, 0), false)
			fumaca.position = Vector3(cx, PISO + ch + 3.0, cz)
			fumaca.lifetime = 6.0
			raiz.add_child(fumaca)
	# faíscas de solda caindo de uma obra
	if indice % 3 == 1 and dens >= 0.7:
		var sx := -r.randf_range(42.0, 60.0)
		var sy := r.randf_range(14.0, 30.0)
		var sz := r.randf_range(z1, z0)
		var faiscas := Efeitos.ambiente_particulas(Color(1.0, 0.85, 0.45, 1.0), 60, Vector3(0.6, 0.4, 0.6), 0.09, Vector3(0, -14.0, 0))
		faiscas.position = Vector3(sx, sy, sz)
		faiscas.lifetime = 1.4
		raiz.add_child(faiscas)
		var arco := Modelos.parte(raiz, Modelos.esfera(8), Modelos.brilho(Color(0.7, 0.9, 1.0), 12.0), Vector3(sx, sy, sz), Vector3.ZERO, Vector3.ONE * 0.6)
		var tw := arco.create_tween().set_loops()
		tw.tween_callback(arco.set_visible.bind(false)).set_delay(0.08)
		tw.tween_callback(arco.set_visible.bind(true)).set_delay(0.05)
		tw.tween_callback(arco.set_visible.bind(false)).set_delay(0.12)
		tw.tween_callback(arco.set_visible.bind(true)).set_delay(0.3)


## Telão de propaganda do império (história contada pelo cenário).
func _telao(raiz: Node3D, z: float, indice: int) -> void:
	var piv := Node3D.new()
	piv.position = Vector3(-37.0, DECK_Y + 20.0, z)
	piv.rotation_degrees = Vector3(0, 52, 0)
	raiz.add_child(piv)
	Modelos.parte(piv, _cubo, _mat_escuro, Vector3.ZERO, Vector3.ZERO, Vector3(28.0, 15.0, 0.8))
	Modelos.parte(piv, _cubo, _mat_faixa, Vector3(0, -7.7, 0), Vector3.ZERO, Vector3(28.4, 0.4, 0.9))
	Modelos.parte(piv, _cubo, _mat_faixa, Vector3(0, 7.7, 0), Vector3.ZERO, Vector3(28.4, 0.4, 0.9))
	var alt_poste := piv.position.y - 7.5 - PISO
	Modelos.parte(piv, _cubo, _mat_aco, Vector3(0, -7.5 - alt_poste * 0.5, -1.0), Vector3.ZERO, Vector3(2.0, alt_poste, 2.0))
	# emblema: máscara de solda com coroa
	Modelos.parte(piv, _cil, Modelos.brilho(Color(1.0, 0.45, 0.1), 2.5), Vector3(-9.5, 0, 0.45), Vector3(90, 0, 0), Vector3(8.0, 0.2, 8.0))
	Modelos.parte(piv, _cubo, Modelos.brilho(Color(1.0, 0.08, 0.04), 6.0), Vector3(-9.5, 0.4, 0.6), Vector3.ZERO, Vector3(5.5, 1.3, 0.1))
	for k in 3:
		Modelos.parte(piv, Modelos.cone(4), Modelos.brilho(Color(1.0, 0.8, 0.25), 3.0), Vector3(-11.5 + k * 2.0, 4.4 + (0.5 if k == 1 else 0.0), 0.5), Vector3.ZERO, Vector3(0.9, 1.8, 0.2))
	var txt := Label3D.new()
	txt.text = PROPAGANDA[posmod(int(indice / 4.0), PROPAGANDA.size())]
	txt.font_size = 64
	txt.pixel_size = 0.036
	txt.outline_size = 0
	txt.modulate = Color(1.0, 0.62, 0.25)
	txt.position = Vector3(4.0, 0, 0.5)
	txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	piv.add_child(txt)
	Modelos.desligar_sombras(piv)


## Margem do lago: muro de contenção, torres de resfriamento, guindastes,
## caçambas derramando aço líquido e fábricas na outra margem.
func _margem_lago(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, indice: int, dens: float) -> void:
	var zc := (z0 + z1) * 0.5
	Modelos.parte(raiz, _cubo, _mat_escuro, Vector3(DECK_MEIA + 3.5, (PISO + 1.5) * 0.5, zc), Vector3.ZERO, Vector3(3.0, 1.5 - PISO, z0 - z1 + 0.2))
	Modelos.parte(raiz, _cubo, _mat_faixa, Vector3(DECK_MEIA + 3.5, 1.6, zc), Vector3.ZERO, Vector3(3.1, 0.25, z0 - z1 + 0.2))
	match indice % 3:
		1:
			# torre de resfriamento soltando vapor
			var tx := r.randf_range(95.0, 230.0)
			var tz := r.randf_range(z1, z0)
			var th := r.randf_range(55.0, 80.0)
			var tr := r.randf_range(16.0, 22.0)
			Modelos.parte(raiz, Modelos.cilindro(0.36, 28), _mat_torre_resfr, Vector3(tx, NIVEL_LAGO + th * 0.35, tz), Vector3.ZERO, Vector3(tr * 2.0, th * 0.7, tr * 2.0))
			Modelos.parte(raiz, Modelos.cilindro(0.5, 28), _mat_torre_resfr, Vector3(tx, NIVEL_LAGO + th * 0.85, tz), Vector3(180, 0, 0), Vector3(tr * 0.72 * 2.0 * 0.62, th * 0.3, tr * 0.72 * 2.0 * 0.62))
			Modelos.parte(raiz, _cil, _mat_brasa, Vector3(tx, NIVEL_LAGO + 0.6, tz), Vector3.ZERO, Vector3(tr * 2.05, 1.2, tr * 2.05))
			if dens >= 0.6:
				var vapor := Efeitos.ambiente_particulas(Color(0.75, 0.68, 0.62, 0.42), 40, Vector3(tr * 0.5, 2, tr * 0.5), 16.0, Vector3(2.0, 5.0, 0), false)
				vapor.position = Vector3(tx, NIVEL_LAGO + th + 4.0, tz)
				vapor.lifetime = 7.0
				raiz.add_child(vapor)
		2:
			_guindaste_fixo(raiz, r, r.randf_range(48.0, 80.0), r.randf_range(z1, z0))
		_:
			_cacamba(raiz, r, r.randf_range(55.0, 110.0), r.randf_range(z1 + 8.0, z0 - 8.0))
	# fábricas na margem oposta
	if indice % 2 == 0:
		var fx := r.randf_range(300.0, 420.0)
		var fz := r.randf_range(z1, z0)
		var fw := r.randf_range(40.0, 70.0)
		var fh := r.randf_range(30.0, 55.0)
		Modelos.parte(raiz, _cubo, _mat_escuro, Vector3(fx, NIVEL_LAGO + fh * 0.5, fz), Vector3.ZERO, Vector3(fw, fh, fw * 0.8))
		Modelos.parte(raiz, _cubo, _mat_brasa, Vector3(fx - fw * 0.5 - 0.1, NIVEL_LAGO + fh * 0.3, fz), Vector3.ZERO, Vector3(0.2, fh * 0.35, fw * 0.4))
		for k in 3:
			Modelos.parte(raiz, Modelos.cilindro(0.4, 10), _mat_concreto, Vector3(fx + (k - 1) * 12.0, NIVEL_LAGO + fh + 15.0, fz), Vector3.ZERO, Vector3(4.0, 30.0, 4.0))


## Guindaste fixo de doca (decoração alta, fora da faixa de voo).
func _guindaste_fixo(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var topo := altura_trilho + limite_y_max + 20.0
	var g := Node3D.new()
	g.position = Vector3(x, NIVEL_LAGO, z)
	raiz.add_child(g)
	Modelos.parte(g, _cubo, _mat_amarelo, Vector3(0, topo * 0.5, 0), Vector3.ZERO, Vector3(2.4, topo, 2.4))
	for k in int(topo / 5.0):
		Modelos.parte(g, _cubo, _mat_escuro, Vector3(0, 2.5 + k * 5.0, 0), Vector3(0, 0, 45 if k % 2 == 0 else -45), Vector3(0.25, 3.3, 2.5))
	var giro := Modelos.pivo(g, Vector3(0, topo, 0))
	giro.rotation.y = r.randf_range(-0.6, 0.6)
	Modelos.parte(giro, _cubo, _mat_amarelo, Vector3(-22.0, 0, 0), Vector3.ZERO, Vector3(56.0, 1.8, 1.8))
	Modelos.parte(giro, _cubo, _mat_escuro, Vector3(8.0, -0.6, 0), Vector3.ZERO, Vector3(7.0, 3.5, 3.0))
	Modelos.parte(giro, _cubo, _mat_escuro, Vector3(0, 2.0, 0), Vector3.ZERO, Vector3(3.5, 3.0, 3.0))
	Modelos.parte(giro, Modelos.esfera(8), _mat_luz_vermelha, Vector3(-49.5, 1.2, 0), Vector3.ZERO, Vector3.ONE * 0.8)
	# cabo + carga pendurada (acima da nave)
	var cabo_x := -r.randf_range(25.0, 45.0)
	Modelos.parte(giro, _cil, _mat_escuro, Vector3(cabo_x, -6.0, 0), Vector3.ZERO, Vector3(0.15, 12.0, 0.15))
	Modelos.parte(giro, _cubo, _mat_cano, Vector3(cabo_x, -13.5, 0), Vector3.ZERO, Vector3(3.5, 3.0, 7.0))
	var tw := giro.create_tween().set_loops()
	var a0 := giro.rotation.y
	tw.tween_property(giro, "rotation:y", a0 + 0.5, 6.0).set_trans(Tween.TRANS_SINE)
	tw.tween_property(giro, "rotation:y", a0 - 0.3, 6.0).set_trans(Tween.TRANS_SINE)
	Modelos.desligar_sombras(g)


## Caçamba suspensa despejando aço líquido no lago.
func _cacamba(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var y := altura_trilho + r.randf_range(4.0, 14.0)
	var c := Node3D.new()
	c.position = Vector3(x, y, z)
	raiz.add_child(c)
	# pórtico
	for lado in [-1.0, 1.0]:
		Modelos.parte(c, _cubo, _mat_aco, Vector3(0, (NIVEL_LAGO - y + 7.8) * 0.5, lado * 12.0), Vector3.ZERO, Vector3(2.0, y - NIVEL_LAGO + 7.8, 2.0))
	Modelos.parte(c, _cubo, _mat_amarelo, Vector3(0, 7.0, 0), Vector3.ZERO, Vector3(2.4, 1.6, 26.0))
	Modelos.parte(c, _cil, _mat_escuro, Vector3(0, 3.5, 0), Vector3.ZERO, Vector3(0.2, 7.0, 0.2))
	# caçamba inclinada
	var balde := Modelos.pivo(c)
	balde.rotation_degrees = Vector3(0, 0, -28)
	Modelos.parte(balde, Modelos.cilindro(0.62, 18), _mat_escuro, Vector3.ZERO, Vector3.ZERO, Vector3(7.0, 6.0, 7.0))
	Modelos.parte(balde, _cil, _mat_aco_liquido, Vector3(0, 2.9, 0), Vector3.ZERO, Vector3(4.0, 0.3, 4.0))
	# jorro de aço líquido até o lago
	var bico := Vector3(-3.6, 1.4, 0)
	var queda := bico.y + y - NIVEL_LAGO
	Modelos.parte(c, _cil, _mat_aco_liquido, Vector3(bico.x - 0.5, bico.y - queda * 0.5, 0), Vector3.ZERO, Vector3(1.1, queda, 1.1))
	Modelos.parte(c, Modelos.esfera(12), _mat_aco_liquido, Vector3(bico.x - 0.5, NIVEL_LAGO - y + 0.3, 0), Vector3.ZERO, Vector3(5.0, 1.4, 5.0))
	var respingos := Efeitos.ambiente_particulas(Color(1.0, 0.65, 0.2, 1.0), 50, Vector3(2.0, 0.5, 2.0), 0.18, Vector3(0, -9.0, 0))
	respingos.position = Vector3(x + bico.x - 0.5, NIVEL_LAGO + 1.5, z)
	respingos.lifetime = 1.2
	raiz.add_child(respingos)
	Modelos.desligar_sombras(c)


## Reta final: fornalhas da Grande Forja e arcos com o brasão imperial.
func _grande_forja(raiz: Node3D, z: float, indice: int) -> void:
	var f := Node3D.new()
	f.position = Vector3(-52.0, PISO, z)
	raiz.add_child(f)
	Modelos.parte(f, _cubo, _mat_escuro, Vector3(-8.0, 40.0, 0), Vector3.ZERO, Vector3(22.0, 80.0, 46.0))
	Modelos.parte(f, _cubo, _mat_brasa, Vector3(2.95, 16.0, 0), Vector3.ZERO, Vector3(0.3, 18.0, 22.0))
	Modelos.parte(f, _cubo, _mat_aco_liquido, Vector3(3.0, 9.0, 0), Vector3.ZERO, Vector3(0.3, 3.0, 26.0))
	for k in 4:
		Modelos.parte(f, Modelos.cilindro(0.38, 12), _mat_concreto, Vector3(-12.0 + k * 3.0, 90.0, -15.0 + k * 10.0), Vector3.ZERO, Vector3(5.0, 22.0, 5.0))
		Modelos.parte(f, _cil, _mat_brasa, Vector3(-12.0 + k * 3.0, 101.2, -15.0 + k * 10.0), Vector3.ZERO, Vector3(2.0, 0.4, 2.0))
	if indice % 2 == 0:
		# arco imperial sobre o viaduto
		var topo := altura_trilho + limite_y_max + 14.0
		for lado in [-1.0, 1.0]:
			Modelos.parte(raiz, _cubo, _mat_aco, Vector3(lado * (DECK_MEIA + 6.0), (PISO + topo) * 0.5, z), Vector3.ZERO, Vector3(5.0, topo - PISO, 5.0))
			Modelos.parte(raiz, _cubo, _mat_faixa, Vector3(lado * (DECK_MEIA + 3.4), (DECK_Y + topo) * 0.5, z), Vector3.ZERO, Vector3(0.3, topo - DECK_Y, 3.0))
		Modelos.parte(raiz, _cubo, _mat_aco, Vector3(0, topo + 2.5, z), Vector3.ZERO, Vector3((DECK_MEIA + 8.5) * 2.0, 5.0, 5.0))
		Modelos.parte(raiz, _cubo, _mat_brasa, Vector3(0, topo + 2.5, z + 2.55), Vector3.ZERO, Vector3((DECK_MEIA + 6.0) * 2.0, 0.6, 0.1))
		Modelos.parte(raiz, _cil, Modelos.brilho(Color(1.0, 0.45, 0.1), 3.0), Vector3(0, topo + 7.5, z), Vector3(90, 0, 0), Vector3(9.0, 0.8, 9.0))
		Modelos.parte(raiz, _cubo, Modelos.brilho(Color(1.0, 0.08, 0.04), 6.0), Vector3(0, topo + 7.8, z + 0.5), Vector3.ZERO, Vector3(6.0, 1.4, 0.2))
	Modelos.desligar_sombras(f)


# -----------------------------------------------------------------------------
#  Obstáculos
# -----------------------------------------------------------------------------
## Tubulação atravessando a pista (alta, baixa, ou as duas com uma fresta).
func _tubulacao(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var alturas: Array = []
	var s := r.randf()
	if s < 0.35:
		alturas = [-5.0, 5.5]
	elif s < 0.68:
		alturas = [r.randf_range(-5.5, -2.5)]
	else:
		alturas = [r.randf_range(2.5, 5.5)]
	for dy in alturas:
		var y := altura_trilho + float(dy)
		var raio := r.randf_range(1.5, 2.1)
		var vis := Node3D.new()
		Modelos.parte(vis, _cil, _mat_cano, Vector3.ZERO, Vector3(0, 0, 90), Vector3(raio * 2.0, 130.0, raio * 2.0))
		for k in 6:
			Modelos.parte(vis, _cil, _mat_escuro, Vector3(-50.0 + k * 20.0, 0, 0), Vector3(0, 0, 90), Vector3(raio * 2.35, 0.9, raio * 2.35))
		Modelos.parte(vis, Modelos.esfera(8), _mat_luz_vermelha, Vector3(r.randf_range(-12.0, 12.0), raio + 0.3, 0), Vector3.ZERO, Vector3.ONE * 0.6)
		var h := y - DECK_Y
		for sx in [-24.0, 24.0]:
			Modelos.parte(vis, _cubo, _mat_escuro, Vector3(sx, -h * 0.5, 0), Vector3.ZERO, Vector3(1.3, h, 1.3))
		criar_obstaculo(Vector3(0, y, z), vis, [Obstaculo.caixa(Vector3(130.0, raio * 1.8, raio * 1.8))], raiz)


## Lança de guindaste girando sobre o viaduto: passe por cima ou por baixo.
func _guindaste_giratorio(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var y := altura_trilho + r.randf_range(-2.5, 3.5)
	var mx := DECK_MEIA + 9.0
	var topo_mastro := y + 7.0
	Modelos.parte(raiz, _cubo, _mat_amarelo, Vector3(mx, (NIVEL_LAGO + topo_mastro) * 0.5, z), Vector3.ZERO, Vector3(2.4, topo_mastro - NIVEL_LAGO, 2.4))
	for k in int((topo_mastro - NIVEL_LAGO) / 5.0):
		Modelos.parte(raiz, _cubo, _mat_escuro, Vector3(mx, NIVEL_LAGO + 2.5 + k * 5.0, z), Vector3(0, 0, 45 if k % 2 == 0 else -45), Vector3(0.25, 3.3, 2.5))
	var comp := 64.0
	var vis := Node3D.new()
	Modelos.parte(vis, _cubo, _mat_amarelo, Vector3(-comp * 0.5, 0, 0), Vector3.ZERO, Vector3(comp, 1.6, 1.6))
	for k in 13:
		Modelos.parte(vis, _cubo, _mat_escuro, Vector3(-2.5 - k * 4.8, 0, 0), Vector3(0, 0, 45 if k % 2 == 0 else -45), Vector3(0.22, 2.1, 1.7))
	Modelos.parte(vis, _cubo, _mat_escuro, Vector3(6.0, 0, 0), Vector3.ZERO, Vector3(8.0, 3.2, 3.2))
	Modelos.parte(vis, _cubo, _mat_amarelo, Vector3(0, 1.6, 0), Vector3.ZERO, Vector3(3.0, 2.4, 3.0))
	Modelos.parte(vis, Modelos.esfera(8), _mat_luz_vermelha, Vector3(-comp + 0.5, 1.1, 0), Vector3.ZERO, Vector3.ONE * 0.7)
	Modelos.desligar_sombras(vis)
	var o := criar_obstaculo(Vector3(mx, y, z), vis, [Obstaculo.caixa(Vector3(comp, 1.8, 1.8), Vector3(-comp * 0.5, 0, 0))], raiz)
	o.rotation.y = r.randf_range(0.0, TAU)
	o.rotacao = Vector3(0, r.randf_range(0.38, 0.6) * (-1.0 if r.randf() < 0.5 else 1.0), 0)


## Portão de solda: feixes de energia com uma fresta. Atire no gerador
## (em cima, no centro) para desligar todos os feixes.
func _portao_solda(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var topo := altura_trilho + limite_y_max + 6.0
	for lado in [-1.0, 1.0]:
		Modelos.parte(raiz, _cubo, _mat_aco, Vector3(lado * 19.0, (DECK_Y + topo) * 0.5, z), Vector3.ZERO, Vector3(2.6, topo - DECK_Y, 2.6))
		Modelos.parte(raiz, _cubo, _mat_faixa, Vector3(lado * 17.6, (DECK_Y + topo) * 0.5, z), Vector3.ZERO, Vector3(0.2, topo - DECK_Y, 2.0))
	Modelos.parte(raiz, _cubo, _mat_aco, Vector3(0, topo + 1.0, z), Vector3.ZERO, Vector3(41.0, 2.0, 2.6))
	# feixes: 5 posições, uma fresta de duas posições
	var slots := [-6.0, -3.0, 0.0, 3.0, 6.0]
	var fresta := r.randi_range(0, 3)
	var vis := Node3D.new()
	var formas: Array = []
	for i in slots.size():
		if i == fresta or i == fresta + 1:
			continue
		var dy := float(slots[i])
		Modelos.parte(vis, _cil, _mat_feixe, Vector3(0, dy, 0), Vector3(0, 0, 90), Vector3(0.5, 36.0, 0.5))
		Modelos.parte(vis, _cil, Modelos.brilho(Color(0.4, 0.75, 1.0), 2.0, true), Vector3(0, dy, 0), Vector3(0, 0, 90), Vector3(1.4, 36.0, 1.4))
		formas.append(Obstaculo.caixa(Vector3(36.0, 1.0, 1.0), Vector3(0, dy, 0)))
	Modelos.desligar_sombras(vis)
	var feixes := criar_obstaculo(Vector3(0, altura_trilho, z), vis, formas, raiz, -1.0, 18.0)
	# gerador (destrutível)
	var g := Node3D.new()
	Modelos.parte(g, _cubo, _mat_escuro, Vector3.ZERO, Vector3.ZERO, Vector3(4.0, 2.4, 2.4))
	Modelos.parte(g, Modelos.esfera(14), _mat_feixe, Vector3(0, 0, 1.1), Vector3.ZERO, Vector3(1.6, 1.6, 0.8))
	Modelos.parte(g, _cil, _mat_escuro, Vector3(0, (topo - altura_trilho - 8.6) * 0.5 + 1.2, 0), Vector3.ZERO, Vector3(0.5, topo - altura_trilho - 8.6, 0.5))
	var ger := criar_obstaculo(Vector3(0, altura_trilho + 8.6, z + 1.0), g, [Obstaculo.caixa(Vector3(4.0, 2.4, 2.6))], raiz, 6.0, 15.0)
	ger.pontos = 250
	ger.ao_destruir = _desligar_portao.bind(feixes)


func _desligar_portao(pos: Vector3, feixes: Obstaculo) -> void:
	Efeitos.onda_choque(self, pos, 5.0, Color(0.5, 0.85, 1.0))
	if is_instance_valid(feixes):
		for i in 4:
			Efeitos.faisca(self, feixes.global_position + Vector3(randf_range(-15.0, 15.0), randf_range(-5.0, 5.0), 0), Color(0.6, 0.9, 1.0))
		feixes.queue_free()
	hud.aviso_curto("PORTÃO DESLIGADO", UI.COR_SUCESSO)


## Contêineres pendurados em cabos (destrutíveis).
func _containers(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var topo := altura_trilho + limite_y_max + 14.0
	Modelos.parte(raiz, _cubo, _mat_amarelo, Vector3(0, topo, z), Vector3.ZERO, Vector3(70.0, 1.8, 2.2))
	for lado in [-1.0, 1.0]:
		Modelos.parte(raiz, _cubo, _mat_aco, Vector3(lado * 34.0, (DECK_Y + topo) * 0.5, z), Vector3.ZERO, Vector3(1.8, topo - DECK_Y, 1.8))
	for i in r.randi_range(2, 4):
		var x := r.randf_range(-13.0, 13.0)
		var y := altura_trilho + r.randf_range(-3.0, 5.0)
		var cor: Color = CORES_CONTAINER[r.randi() % CORES_CONTAINER.size()]
		var vis := Node3D.new()
		var m := Modelos.mat(cor, 0.6, 0.5)
		Modelos.parte(vis, _cubo, m, Vector3.ZERO, Vector3.ZERO, Vector3(3.2, 3.0, 6.5))
		for k in 5:
			Modelos.parte(vis, _cubo, _mat_escuro, Vector3(0, 0, -2.6 + k * 1.3), Vector3.ZERO, Vector3(3.3, 3.1, 0.15))
		Modelos.parte(vis, _cil, _mat_escuro, Vector3(0, (topo - y) * 0.5, 0), Vector3.ZERO, Vector3(0.18, topo - y, 0.18))
		var o := criar_obstaculo(Vector3(x, y, z + r.randf_range(-10.0, 10.0)), vis, [Obstaculo.caixa(Vector3(3.2, 3.0, 6.5))], raiz, 3.0, 16.0)
		o.pontos = 60


## Pilone de treliça plantado no viaduto (desvie).
func _pilone(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var alt := altura_trilho + limite_y_max + r.randf_range(10.0, 20.0) - DECK_Y
	var vis := Node3D.new()
	for lado in [-1.0, 1.0]:
		for frente in [-1.0, 1.0]:
			Modelos.parte(vis, _cubo, _mat_aco, Vector3(lado * 1.0, alt * 0.5, frente * 1.0), Vector3.ZERO, Vector3(0.35, alt, 0.35))
	for k in int(alt / 3.0):
		Modelos.parte(vis, _cubo, _mat_escuro, Vector3(0, 1.5 + k * 3.0, 1.0), Vector3(0, 0, 45 if k % 2 == 0 else -45), Vector3(0.2, 2.8, 0.2))
		Modelos.parte(vis, _cubo, _mat_escuro, Vector3(0, 1.5 + k * 3.0, -1.0), Vector3(0, 0, -45 if k % 2 == 0 else 45), Vector3(0.2, 2.8, 0.2))
	Modelos.parte(vis, _cubo, _mat_faixa, Vector3(0, 1.0, 0), Vector3.ZERO, Vector3(2.6, 2.0, 2.6))
	Modelos.parte(vis, Modelos.esfera(8), _mat_luz_vermelha, Vector3(0, alt + 0.5, 0), Vector3.ZERO, Vector3.ONE * 0.7)
	Modelos.desligar_sombras(vis)
	criar_obstaculo(Vector3(x, DECK_Y, z), vis, [Obstaculo.caixa(Vector3(2.4, alt, 2.4), Vector3(0, alt * 0.5, 0))], raiz)

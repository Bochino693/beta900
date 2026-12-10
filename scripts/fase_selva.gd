class_name FaseSelva
extends FaseBase
## =============================================================================
##  VERDÂNIA — o Planeta Selvagem. Voo rasante por um cânion de árvores
##  gigantes com rio no fundo, névoa, pólen e muita vida: vespas, libélulas,
##  besouros, plantas carnívoras, bandos de aves... e o exército de robôs
##  mineradores que invadiu o planeta. Missão: abrir as jaulas e libertar os
##  Verdanos. Chefe: VESPA-RAINHA COLOSSAL, a imperatriz da Colmeia.
##
##  Cenário esculpido (ModelosSelva, modelos3d/selva.glb): cinco variantes de
##  árvores gigantes alienígenas (contrafortes, tronco torcido com caneluras e
##  casca em placas, galhos que bifurcam, copa em camadas de folhas recortadas,
##  fungos de prateleira acesos), troncos caídos, cipós com folhas, flores,
##  samambaias, capim, rochas partidas com estratos, penhascos, torres
##  treliçadas de mineração e bandos de aves. A floresta inteira é MultiMesh
##  em três níveis de detalhe (visibility_range); só as árvores do caminho
##  projetam sombra.
##
##  Fauna alienígena (FaunaSelva + ModelosFauna, modelos3d/fauna_selva.glb):
##  manadas pastando nas margens, saltadores, predadores, planadores e o
##  colosso na beira do cânion. Recebem tiros, mas não ferem a nave nem contam
##  como inimigos. Sem o .glb da fauna a fase roda igual, só sem os bichos.
##  --sem_fauna desliga a fauna (para comparar desempenho).
##
##  CAPITAL — CERÁTRIA, a Colmeia Imperial (ModelosCapitalVerdania,
##  modelos3d/capital_verdania.glb), só no modo história: os últimos ~1340 m
##  antes da Rainha. A floresta perto do rio foi mastigada para virar papel;
##  no lugar, torres-vespeiro, colmeias-bulbo e paredões de favo nas encostas,
##  pontes de favo cruzando o cânion com larvários pendurados e celas de âmbar
##  com a elite verdana. A chegada é o PORTÃO REAL (arco de favo com a máscara
##  da Rainha, muralha de favos com torretas e duas torres) em D_PORTAO: a luz
##  fica âmbar, a névoa engrossa e o céu doura. A arena da Rainha tem a
##  Colmeia-Mãe ao fundo (acompanha o trilho durante a luta). A fauna selvagem
##  fica na periferia. Incursão livre e arcade: só a periferia.
##  --sem_capital desliga a capital (compara com a fase antiga).
## =============================================================================

const NIVEL_RIO := -5.0
const CORES_FLOR := [
	Color(1.0, 0.25, 0.35), Color(1.0, 0.75, 0.1), Color(0.95, 0.4, 1.0),
	Color(1.0, 1.0, 0.85), Color(0.3, 0.7, 1.0), Color(1.0, 0.5, 0.15),
]
## Distâncias (m) de troca dos níveis de detalhe da floresta.
const LOD_PERTO := 115.0     # árvores perto do rio: detalhe total até aqui
const LOD_MEIO := 330.0      # nível do meio até aqui, depois o de longe
const LOD_ENCOSTA := 125.0   # árvores das encostas (mais longe do rio)
const BANDA_PERTO := 62.0    # |x| abaixo disso = grupo "perto"

var _mat_rocha_velha: ShaderMaterial
var _mat_metal: StandardMaterial3D
var _hd := false
## Vida selvagem (null sem o .glb da fauna).
var fauna: FaunaSelva = null
var _mat_relva: Material = null

## --- CERÁTRIA (capital) ---
const D_PORTAO := 3260.0      # o Portão Real (chegada à capital)
const D_CAPITAL := 3220.0     # daqui em diante o cenário é o da capital
const D_ARCOS := [3560.0, 3830.0, 4100.0, 4370.0]   # pontes de favo sobre o cânion
const D_MAE := 4900.0         # a Colmeia-Mãe, ao fundo da arena
const ESC_PORTAO := 5.0
const Y_BASE_PORTAO := -12.0
const ESC_ARCO := 4.5
const Y_BASE_ARCO := -10.0
const ESC_MAE := 2.8
const ESC_MURO := 2.4         # painéis de favo da muralha do portão
var _capital := false
var _ceu_mat: ShaderMaterial = null
var _amb_base := {}
var _amb_k := -1.0
var _mae: Node3D = null
var _mae_segue := false
## [nó, distância]: marcos fixos da capital (portão, pontes), soltos depois de passar
var _capital_nos: Array = []


func _tipos_para_aquecer() -> Array:
	var t := ["vespa", "libelula", "besouro", "planta", "esporo", "robo", "sentinela"]
	if ModelosSelva.tem_glb():
		t.append_array(["selva_aquecer"])
	if _capital:
		t.append("torreta")    # as torretas da muralha de Cerátria
	return t


## Além dos tipos, compila os materiais da capital (papel, cera, mel, âmbar).
func _aquecer_shaders() -> void:
	if _capital:
		var n := ModelosCapitalVerdania.aquecer()
		add_child(n)
		n.position = trilho.position + Vector3(6, -2, -32)
		get_tree().create_timer(0.3, false).timeout.connect(n.queue_free)
	super()


func _configurar_ambiente() -> void:
	tema = "selva"
	altura_trilho = 16.0
	# --selva_antiga: cenário antigo de primitivas (só para comparar desempenho)
	_hd = ModelosSelva.tem_glb() and not Game.args.has("selva_antiga")
	var ceu := Sky.new()
	_ceu_mat = Shaders.material("ceu_dia", {
		"cor_zenite": Color(0.13, 0.47, 0.92), "cor_horizonte": Color(0.66, 0.88, 0.96),
		"cor_chao": Color(0.14, 0.24, 0.1), "cor_nuvem": Color(1.0, 0.98, 0.93), "cobertura": 0.42,
	})
	ceu.sky_material = _ceu_mat
	ceu.radiance_size = Sky.RADIANCE_SIZE_128
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ambiente.ambient_light_energy = 0.95
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.6, 0.78, 0.82)
	ambiente.fog_density = 0.0014  # neblina leve e azulada: ainda dá profundidade
	ambiente.fog_aerial_perspective = 0.35
	ambiente.fog_sky_affect = 0.2
	ambiente.volumetric_fog_density = 0.0028
	ambiente.volumetric_fog_albedo = Color(0.9, 0.95, 0.85)
	ambiente.volumetric_fog_anisotropy = 0.6
	ambiente.volumetric_fog_length = 160.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.set_meta("quer_ssr", true)
	ambiente.adjustment_enabled = true
	ambiente.adjustment_saturation = 1.22
	ambiente.adjustment_contrast = 1.05
	sol.light_color = Color(1.0, 0.9, 0.72)     # sol quente de manhã
	sol.light_energy = 1.85
	sol.rotation_degrees = Vector3(-38, 205, 0)
	sol.light_volumetric_fog_energy = 1.7  # raios de sol sem deixar a tela leitosa
	# chão: vale do rio entre paredões cobertos de floresta
	terreno = Terreno.new()
	terreno.configurar(
		{"t_base": 0.0, "t_amp": 0.95, "t_canyon_ini": 34.0, "t_canyon_fim": 95.0,
		"t_canyon_alt": 72.0, "t_vale": 11.0, "t_meandro": 26.0},
		{"cor_baixa": Color(0.32, 0.27, 0.16), "cor_media": Color(0.17, 0.32, 0.08),
		"cor_alta": Color(0.12, 0.27, 0.07), "cor_rocha": Color(0.34, 0.3, 0.24), "rugosidade": 0.95})
	add_child(terreno)
	# rio
	var rio := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(110, 1100)
	rio.mesh = pm
	rio.material_override = Shaders.material("rio", {"cor_funda": Color(0.02, 0.09, 0.07), "cor_rasa": Color(0.2, 0.42, 0.35)})
	rio.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rio.position = Vector3(0, NIVEL_RIO, 0)
	add_child(rio)
	seguir_trilho(rio, -420.0)
	# pólen e sementes no ar
	var polen := Efeitos.ambiente_particulas(Color(1.0, 0.95, 0.6, 0.7), 500, Vector3(40, 20, 70), 0.16, Vector3(0.2, -0.05, 0))
	polen.position = Vector3(0, 0, -50)
	trilho.add_child(polen)
	# pétalas coloridas e sementes-pluma flutuando (poucas e leves)
	var petalas := Efeitos.ambiente_particulas(Color(1.0, 0.5, 0.72, 0.9), int(140 * Game.densidade()) + 40,
		Vector3(44, 16, 70), 0.26, Vector3(0.35, -0.18, 0.05), false)
	petalas.position = Vector3(0, -2, -45)
	trilho.add_child(petalas)
	var plumas := Efeitos.ambiente_particulas(Color(0.75, 1.0, 0.95, 0.75), int(90 * Game.densidade()) + 20,
		Vector3(50, 22, 80), 0.12, Vector3(0.1, 0.06, 0.0))
	plumas.position = Vector3(0, 4, -55)
	trilho.add_child(plumas)
	# fauna alienígena (só com o .glb esculpido; sem ele a fase roda igual)
	if FaunaSelva.disponivel() and not Game.args.has("sem_fauna"):
		fauna = FaunaSelva.new()
		fauna.name = "Fauna"
		fauna.fase = self
		add_child(fauna)
	# reserva (sem o .glb esculpido): rochas antigas
	_mat_rocha_velha = Shaders.material("rocha", {"cor_a": Color(0.42, 0.38, 0.32), "cor_b": Color(0.18, 0.16, 0.13), "musgo": 0.9, "cor_musgo": Color(0.16, 0.34, 0.07), "escala": 0.35})
	_mat_metal = Modelos.mat(Color(0.5, 0.48, 0.42), 0.9, 0.35)
	# a capital: só no modo história (a incursão livre e o arcade ficam na periferia)
	_capital = _hd and ModelosCapitalVerdania.tem_glb() and not exploracao and not Game.modo_arcade \
			and not Game.args.has("sem_capital")
	if _capital:
		_montar_capital()


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(60.0, "Siga o rio pelo Cânion das Árvores Gigantes", UI.COR_SUCESSO)
	_onda(140.0, "vespa", "v", 5)
	_onda(280.0, "vespa", "linha", 6, {"y": 3.0})
	_aneis_ev(380.0, 5)
	_onda(480.0, "planta", "torres", 4)
	_texto(520.0, "Jaulas da Colmeia! Atire para libertar os Verdanos", UI.COR_SUCESSO)
	_capsula_ev(545.0, -5.0, 3.0)
	_onda(560.0, "vespa", "coluna", 6, {"x": -5.0})
	_texto(680.0, "Robôs mineradores invadiram Verdânia!", UI.COR_PERIGO)
	_onda(720.0, "robo", "andadores", 3)
	_item_ev(800.0, "laser", 0.0, 2.0)
	_onda(860.0, "libelula", "escolta", 3)
	_capsula_ev(960.0, 6.0, 0.0)
	_onda(1000.0, "esporo", "minas", 10)
	_onda(1120.0, "besouro", "kamikaze", 3)
	_onda(1200.0, "vespa", "circulo", 8)
	_onda(1320.0, "sentinela", "escolta", 3, {"y": 2.0})
	_capsula_ev(1380.0, -7.0, 2.0)
	_aneis_ev(1420.0, 6)
	_onda(1520.0, "robo", "andadores", 4)
	_onda(1580.0, "vespa", "cruzar", 5, {"lado": 1.0})
	_item_ev(1660.0, "escudo", 0.0, 0.0)
	_capsula_ev(1690.0, 3.0, 4.0)
	_onda(1720.0, "planta", "torres", 6)
	_onda(1840.0, "libelula", "escolta", 4, {"duracao": 11.0})
	_onda(1980.0, "besouro", "kamikaze", 4)
	_texto(2080.0, "Base de mineração robótica à frente", UI.COR_DESTAQUE)
	_onda(2150.0, "robo", "andadores", 5)
	_capsula_ev(2180.0, -4.0, -2.0)
	_capsula_ev(2210.0, 7.0, 3.0)
	_onda(2200.0, "sentinela", "escolta", 4)
	_item_ev(2300.0, "bomba", -3.0, 2.0)
	_onda(2380.0, "vespa", "v", 9)
	_onda(2500.0, "esporo", "minas", 14)
	_onda(2620.0, "vespa", "cruzar", 6, {"lado": -1.0})
	_capsula_ev(2680.0, 0.0, 5.0)
	_aneis_ev(2720.0, 7)
	_onda(2840.0, "robo", "andadores", 4)
	_onda(2900.0, "libelula", "escolta", 4)
	_item_ev(3000.0, "laser", 2.0, 0.0)
	_onda(3080.0, "besouro", "kamikaze", 5)
	_capsula_ev(3130.0, -6.0, 0.0)
	_onda(3180.0, "planta", "torres", 6)
	if _capital:
		_eventos_capital()
		return
	_texto(3260.0, "O zumbido fica mais alto...", UI.COR_PERIGO)
	_onda(3320.0, "vespa", "circulo", 10)
	_onda(3440.0, "sentinela", "escolta", 5, {"duracao": 12.0})
	_onda(3600.0, "robo", "andadores", 6)
	_onda(3700.0, "vespa", "linha", 8)
	_item_ev(3780.0, "escudo", 0.0, 2.0)
	_capsula_ev(3820.0, 5.0, -2.0)
	_capsula_ev(3840.0, -5.0, 3.0)
	_onda(3860.0, "besouro", "kamikaze", 4)
	_onda(3960.0, "esporo", "minas", 12)
	_onda(4080.0, "vespa", "v", 9, {"y": 3.0})
	_onda(4200.0, "libelula", "escolta", 4)
	_item_ev(4450.0, "escudo", 0.0, 0.0)
	_item_ev(4480.0, "bomba", 3.0, 2.0)


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "vespa"
	# depuração: --matar_chefe=SEGUNDOS derrota o chefe sozinho (como em Arenária)
	if Game.args.has("matar_chefe"):
		get_tree().create_timer(float(Game.args["matar_chefe"]), false).timeout.connect(_matar_chefe_depuracao)
	return c


func _matar_chefe_depuracao() -> void:
	if chefe == null or not is_instance_valid(chefe):
		return
	for p in chefe.partes:
		var parte := p as ParteChefe
		if not parte.destruida:
			parte.receber_dano(9999.0, parte.global_position)
	await get_tree().create_timer(1.0, false).timeout
	if chefe != null and is_instance_valid(chefe) and not chefe.nucleo.destruida:
		chefe.nucleo.receber_dano(9999.0, chefe.nucleo.global_position)


## A revelação da história (aos 74% do caminho) cai perto do portão da
## capital: espera o cartão "CAPITAL — ..." sair da tela antes de entrar.
func _revelar() -> void:
	if _capital and distancia < D_PORTAO + 170.0:
		var espera := (D_PORTAO + 210.0 - distancia) / maxf(velocidade_atual, 10.0)
		await get_tree().create_timer(maxf(espera, 0.5), false).timeout
		if not is_inside_tree() or estado != "jogando":
			return
	super()


## Testes (--auto): registra no console a vitória sobre o chefe.
func _ao_derrotar_chefe() -> void:
	if Game.args.has("auto"):
		print("CHEFE DERROTADO: %s aos %.0f m (%.0f s)" % [id_fase, distancia, _tempo])
	super()


## A Colmeia-Mãe passa a acompanhar o trilho: fica sempre ao fundo da arena.
func _iniciar_chefe() -> void:
	super()
	if _mae != null and is_instance_valid(_mae):
		seguir_trilho(_mae, _mae.position.z - trilho.position.z)
		_mae_segue = true
	# testes: --relatorio_chefe escreve a vida do chefe a cada 15 s
	if Game.args.has("relatorio_chefe"):
		var rel := Timer.new()
		rel.wait_time = 15.0
		rel.autostart = true
		add_child(rel)
		rel.timeout.connect(func() -> void:
			if chefe != null and is_instance_valid(chefe):
				print("CHEFE vida=%.0f aos %.0f s" % [chefe.hp_atual(), _tempo]))


## A bomba também assusta (e fere) os bichos por perto.
func explodir_bomba(pos: Vector3) -> void:
	super(pos)
	if fauna != null:
		fauna.explosao(pos)


# -----------------------------------------------------------------------------
#  MultiMesh com níveis de detalhe
# -----------------------------------------------------------------------------
## MultiMesh de uma malha do .glb visível entre "ini" e "fim" metros
## (medidos até o centro do grupo). custom = cor por instância no
## INSTANCE_CUSTOM (flores), sem material novo por instância.
func _mm(pai: Node3D, no: String, mat: Material, transforms: Array, ini: float, fim: float, sombra: bool = false,
		custom: Array = [], cards: bool = false) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var ms: Mesh = ModelosSelva.malha_cards(no) if cards else ModelosSelva.malha(no)
	if ms == null:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = not custom.is_empty()
	mm.mesh = ms
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, custom[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra and Game.sombras_ativas() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if ini > 0.0:
		mi.visibility_range_begin = ini
		mi.visibility_range_begin_margin = 10.0
	if fim > 0.0:
		mi.visibility_range_end = fim
		mi.visibility_range_end_margin = 10.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	pai.add_child(mi)
	return mi


## Grupo de árvores de uma variante em três níveis (perto / meio / longe).
func _floresta(raiz: Node3D, v: int, transforms: Array, limites: Array) -> void:
	var base := "arvore%d" % v
	var perto: float = limites[0]
	var meio: float = limites[1]
	if perto > 0.0:
		_mm(raiz, base + "__casca", ModelosSelva.material("casca_" + base), transforms, 0.0, perto)
		_mm(raiz, base + "__folha", ModelosSelva.material("folha_" + base), transforms, 0.0, perto, false, [], true)
	_mm(raiz, base + "_m__casca", ModelosSelva.material("casca_" + base + "_lod"), transforms, perto, meio)
	_mm(raiz, base + "_m__folha", ModelosSelva.material("folha_" + base + "_m"), transforms, perto, meio, false, [], true)
	_mm(raiz, base + "_l__casca", ModelosSelva.material("casca_" + base + "_lod"), transforms, meio, 0.0)
	_mm(raiz, base + "_l__folha", ModelosSelva.material("folha_" + base + "_l"), transforms, meio, 0.0, false, [], true)


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	# a fauna selvagem fica na periferia: na capital só as vespas da Rainha
	var na_capital := _capital and -z0 >= D_CAPITAL - 120.0
	if fauna != null and not na_capital:
		fauna.gerar_trecho(indice, z0, z1)
	if not _hd:
		_gerar_trecho_antigo(raiz, z0, z1, indice)
		return
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var zm := (z0 + z1) * 0.5
	var d := -z0
	# --- floresta: 3 das 5 variantes por trecho, em dois grupos (beira do rio / encostas)
	var vars := [0, 1, 2, 3, 4]
	for i in range(4, 0, -1):
		var j := r.randi() % (i + 1)
		var t: int = vars[i]
		vars[i] = vars[j]
		vars[j] = t
	var perto := [[], [], [], [], []]
	var longe := [[], [], [], [], []]
	for i in int(36 * dens) + 6:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(26.0, 170.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		var v: int = vars[r.randi() % 3]
		var s := r.randf_range(0.36, 0.8)
		var b := Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(s * r.randf_range(0.92, 1.08), s, s * r.randf_range(0.92, 1.08)))
		var tf := Transform3D(b, Vector3(x, chao - 0.6 * s, z))
		if fauna != null and fauna.sem_arvore(x, z):
			continue     # caminho do colosso (os sorteios já foram feitos: o resto não muda)
		if na_capital and absf(x - terreno.centro_canion(z)) < 92.0:
			continue     # perto da colmeia a floresta foi mastigada para virar papel
		if absf(x - terreno.centro_canion(z)) < BANDA_PERTO:
			(perto[v] as Array).append(tf)
		else:
			(longe[v] as Array).append(tf)
	# placa modesta: o detalhe total fica mais perto do rio (bem menos triângulos)
	var f_lod: float = [0.55, 0.7, 1.0, 1.15][Game.qualidade()]
	for v in 5:
		_floresta(raiz, v, perto[v], [LOD_PERTO * f_lod, LOD_MEIO * f_lod])
		_floresta(raiz, v, longe[v], [0.0, LOD_ENCOSTA * f_lod])
	# --- sub-bosque: samambaias, capim e flores
	_sub_bosque(raiz, r, z0, z1, dens)
	# --- relva viva e flores na beira do rio (gerador próprio: não muda o resto)
	_relva_rio(raiz, rng_trecho(indice + 50000), z0, z1, dens)
	# --- pedras partidas à beira do rio e afloramentos nas encostas
	_pedras(raiz, r, z0, z1, dens, indice)
	# --- bando de aves voando no alto (fauna de fundo)
	if indice % 5 == 2 and dens >= 0.7 and not na_capital:
		_bando_aves(raiz, r, zm)
	# --- base robótica (marco da história) entre 2050 m e 2500 m
	if d > 2050.0 and d < 2500.0 and indice % 2 == 0:
		_estrutura_robotica(raiz, r, (-1.0 if indice % 4 == 0 else 1.0) * r.randf_range(22.0, 30.0), zm, false)
	# --- Cerátria: favos, torres, pontes e os obstáculos da capital
	if na_capital:
		_capital_trecho(raiz, z0, z1, indice)
		return
	# --- obstáculos
	if not trecho_livre_para_obstaculos(z0):
		return
	var sorteio := r.randf()
	if sorteio < 0.2:
		_arvore_no_caminho(raiz, r, r.randf_range(-12.0, 12.0), zm)
	elif sorteio < 0.3:
		_tronco_caido(raiz, r, zm)
	elif sorteio < 0.4:
		_cipos(raiz, r, zm)
	elif sorteio < 0.47 and d > 1500.0:
		_estrutura_robotica(raiz, r, r.randf_range(-10.0, 10.0), zm, true)
	elif sorteio < 0.53:
		_arvore_no_caminho(raiz, r, -8.0, z0 - 10.0)
		_arvore_no_caminho(raiz, r, 8.0, z0 - 36.0)


## Samambaias, capim e flores alienígenas (MultiMesh, sem sombra, somem a 210 m).
func _sub_bosque(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, dens: float) -> void:
	var samambaias := [[], []]
	var capim := [[], []]
	for i in int(70 * dens):
		var x := r.randf_range(-120.0, 120.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		if chao < NIVEL_RIO + 0.3:
			continue
		var b := Basis(Vector3.UP, r.randf() * TAU)
		if r.randf() < 0.45:
			var s := r.randf_range(1.3, 2.6)
			(samambaias[r.randi() % 2] as Array).append(Transform3D(b.scaled(Vector3.ONE * s), Vector3(x, chao - 0.15, z)))
		else:
			var s := r.randf_range(0.9, 1.8)
			(capim[r.randi() % 2] as Array).append(Transform3D(b.scaled(Vector3(s, s * r.randf_range(0.8, 1.3), s)), Vector3(x, chao - 0.1, z)))
	for v in 2:
		_mm(raiz, "samambaia%d__folha" % v, ModelosSelva.material("samambaia"), samambaias[v], 0.0, 210.0, false, [], true)
		_mm(raiz, "capim%d__folha" % v, ModelosSelva.material("capim"), capim[v], 0.0, 170.0)
	var flores := [[], [], []]
	var cores := [[], [], []]
	for i in int(36 * dens):
		var x := r.randf_range(-62.0, 62.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		if chao < NIVEL_RIO + 0.3:
			continue
		var v := r.randi() % 3
		var s := r.randf_range(0.8, 1.6)
		(flores[v] as Array).append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, chao - 0.05, z)))
		(cores[v] as Array).append(CORES_FLOR[r.randi() % CORES_FLOR.size()])
	for v in 3:
		_mm(raiz, "flor%d__planta" % v, ModelosSelva.material("flor"), flores[v], 0.0, 190.0, false, cores[v])


## Faixa de relva verde-viva e canteiros de flores nas margens do rio
## (MultiMesh barato, sem sombra, some a 140/160 m).
func _relva_rio(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, dens: float) -> void:
	if _mat_relva == null:
		var base := ModelosSelva.material("capim")
		_mat_relva = base.duplicate() if base != null else null
		if _mat_relva is ShaderMaterial:
			(_mat_relva as ShaderMaterial).set_shader_parameter("cor_base", Color(0.08, 0.3, 0.05))
			(_mat_relva as ShaderMaterial).set_shader_parameter("cor_ponta", Color(0.5, 0.86, 0.22))
	var relva := [[], []]
	for i in int(64 * dens) + 8:
		var z := r.randf_range(z1, z0)
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := terreno.centro_canion(z) + lado * r.randf_range(10.5, 40.0)
		var chao := terreno.altura(x, z)
		if chao < NIVEL_RIO + 0.25:
			continue
		var s := r.randf_range(1.1, 2.1)
		var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, s * r.randf_range(0.9, 1.4), s))
		(relva[r.randi() % 2] as Array).append(Transform3D(b, Vector3(x, chao - 0.12, z)))
	for v in 2:
		_mm(raiz, "capim%d__folha" % v, _mat_relva, relva[v], 0.0, 140.0)
	var flores := [[], [], []]
	var cores := [[], [], []]
	for i in int(20 * dens) + 4:
		# canteiros: 3 a 5 flores juntas da mesma cor
		var z := r.randf_range(z1, z0)
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := terreno.centro_canion(z) + lado * r.randf_range(11.0, 34.0)
		var cor: Color = CORES_FLOR[r.randi() % CORES_FLOR.size()]
		var v := r.randi() % 3
		for k in r.randi_range(3, 5):
			var px := x + r.randf_range(-1.8, 1.8)
			var pz := z + r.randf_range(-1.8, 1.8)
			var chao := terreno.altura(px, pz)
			if chao < NIVEL_RIO + 0.3:
				continue
			var s := r.randf_range(0.9, 1.7)
			(flores[v] as Array).append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s), Vector3(px, chao - 0.05, pz)))
			(cores[v] as Array).append(cor)
	for v in 3:
		_mm(raiz, "flor%d__planta" % v, ModelosSelva.material("flor"), flores[v], 0.0, 160.0, false, cores[v])


## Pedras partidas com estratos à beira do rio; afloramentos rochosos
## (penhascos) saindo das encostas do cânion.
func _pedras(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, dens: float, indice: int) -> void:
	var pedras := [[], [], [], []]
	for i in int(7 * dens) + 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(14.0, 60.0)
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(1.5, 5.5)
		var b := Basis(Vector3.UP, r.randf() * TAU) * Basis.from_euler(Vector3(r.randf_range(-0.15, 0.15), 0, r.randf_range(-0.15, 0.15)))
		(pedras[r.randi() % 4] as Array).append(Transform3D(b.scaled(Vector3(s, s * r.randf_range(0.75, 1.1), s)), Vector3(x, terreno.altura(x, z) - s * 0.15, z)))
	for v in 4:
		_mm(raiz, "rocha%d__pedra" % v, ModelosSelva.material("pedra"), pedras[v], 0.0, 380.0)
	if indice % 2 == 0:
		var pen := [[], []]
		for i in 2:
			var lado := -1.0 if r.randf() < 0.5 else 1.0
			var x := lado * r.randf_range(48.0, 82.0)
			var z := r.randf_range(z1, z0)
			var s := r.randf_range(9.0, 16.0)
			# de frente para o rio, encaixado na encosta
			var b := Basis(Vector3.UP, (PI * 0.5 if lado < 0.0 else -PI * 0.5) + r.randf_range(-0.4, 0.4))
			(pen[r.randi() % 2] as Array).append(Transform3D(b.scaled(Vector3(s, s * r.randf_range(0.8, 1.2), s)), Vector3(x, terreno.altura(x, z) - s * 0.25, z)))
		for v in 2:
			_mm(raiz, "penhasco%d__pedra" % v, ModelosSelva.material("penhasco"), pen[v], 0.0, 0.0)


## Árvore gigante plantada no meio do caminho (desvie do tronco).
func _arvore_no_caminho(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var chao := terreno.altura(x, z)
	var alt := altura_trilho + limite_y_max + r.randf_range(14.0, 26.0) - chao
	var raio := r.randf_range(2.2, 3.2)
	if not _hd:
		var velha := Modelos.arvore_gigante(alt, raio)
		criar_obstaculo(Vector3(x, chao, z), velha, [Obstaculo.cilindro(raio * 0.9, alt, Vector3(0, alt * 0.5, 0))], raiz)
		return
	var v: int = ModelosSelva.NO_CAMINHO[r.randi() % ModelosSelva.NO_CAMINHO.size()]
	var vis := ModelosSelva.arvore(v, Game.sombras_ativas())
	# altura: a copa começa acima da área de voo; largura: o tronco cobre o colisor
	var sy: float = alt / float(ModelosSelva.COPA_REF[v])
	var sxz: float = maxf(raio * 0.95 / float(ModelosSelva.RAIO_REF[v]), sy * 0.72)
	var pivo := Node3D.new()
	pivo.add_child(vis)
	vis.transform = Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(sxz, sy, sxz)), Vector3(0, -0.6 * sy, 0))
	criar_obstaculo(Vector3(x, chao, z), pivo, [Obstaculo.cilindro(raio * 0.9, alt, Vector3(0, alt * 0.5, 0))], raiz)


## Tronco caído atravessando o cânion: passe por cima ou por baixo.
func _tronco_caido(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var y := altura_trilho + (r.randf_range(-6.0, -2.5) if r.randf() < 0.5 else r.randf_range(2.5, 6.0))
	var raio := r.randf_range(1.8, 2.6)
	var comp := 90.0
	var ang := r.randf_range(-12.0, 12.0)
	var b := Basis(Vector3.UP, deg_to_rad(ang))
	var vis := Node3D.new()
	if _hd and ModelosSelva.malha("tronco_caido__casca") != null:
		# a peça tem 90 m ao longo de X e raio ~2,2 m; a ponta das raízes fica num lado sorteado
		var s := raio / 2.2
		var lado := 1.0 if r.randf() < 0.5 else -1.0
		var no := Node3D.new()
		no.transform = Transform3D(b * Basis(Vector3.UP, 0.0 if lado > 0.0 else PI) * Basis.from_scale(Vector3(1.0, s, s)), Vector3.ZERO)
		vis.add_child(no)
		ModelosSelva.peca(no, "tronco_caido__casca", ModelosSelva.material("casca_tronco"), Game.sombras_ativas())
		ModelosSelva.peca(no, "tronco_caido__folha", ModelosSelva.material("samambaia"), false, true)
	else:
		var mat_tronco := Shaders.material("rocha", {"cor_a": Color(0.33, 0.23, 0.15), "cor_b": Color(0.14, 0.09, 0.06), "escala": 0.25, "musgo": 0.8, "cor_musgo": Color(0.15, 0.3, 0.08)})
		Modelos.parte(vis, Modelos.cilindro(0.45, 14), mat_tronco, Vector3.ZERO, Vector3(0, ang, 90), Vector3(raio * 2.0, comp, raio * 2.0))
	criar_obstaculo(Vector3(0, y, z), vis, [Obstaculo.caixa(Vector3(comp, raio * 1.8, raio * 1.8), Vector3.ZERO, b)], raiz)


## Cortina de cipós pendurados: destrutíveis a tiros.
func _cipos(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var topo := altura_trilho + limite_y_max + 10.0
	var tem := _hd and ModelosSelva.malha("cipo0__casca") != null
	for i in r.randi_range(3, 5):
		var x := r.randf_range(-14.0, 14.0)
		var comp := r.randf_range(10.0, 18.0)
		var vis := Node3D.new()
		if tem:
			# a peça tem 16 m de comprimento, pendurada para baixo a partir de y = 0
			var v := r.randi() % 2
			var no := Node3D.new()
			no.transform = Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(1.0, comp / 16.0, 1.0)), Vector3.ZERO)
			vis.add_child(no)
			ModelosSelva.peca(no, "cipo%d__casca" % v, ModelosSelva.material("cipo"))
			ModelosSelva.peca(no, "cipo%d__folha" % v, ModelosSelva.material("folha_cipo"))
		else:
			var mat_cipo := Modelos.mat(Color(0.12, 0.32, 0.07), 0.0, 0.8)
			Modelos.parte(vis, Modelos.cilindro(0.5, 6), mat_cipo, Vector3(0, -comp * 0.5, 0), Vector3.ZERO, Vector3(0.5, comp, 0.5))
		var o := criar_obstaculo(Vector3(x, topo, z + r.randf_range(-8.0, 8.0)), vis, [Obstaculo.cilindro(0.9, comp, Vector3(0, -comp * 0.5, 0))], raiz, 2.0, 12.0)
		o.pontos = 30


## Torre de mineração dos robôs (destrutível quando está no caminho):
## treliça de quatro montantes em módulos de 4 m, casa de máquinas no topo,
## estais até o chão e luz de alerta piscando.
func _estrutura_robotica(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float, no_caminho: bool) -> void:
	var chao := terreno.altura(x, z)
	var alt := r.randf_range(18.0, 26.0) if not no_caminho else altura_trilho + 4.0 - chao
	var vis := Node3D.new()
	if _hd and ModelosSelva.malha("torre_seg__metal") != null:
		vis = ModelosSelva.torre(alt, r.randf() * TAU)
	else:
		_torre_antiga(vis, alt)
	if no_caminho:
		var o := criar_obstaculo(Vector3(x, chao, z), vis, [Obstaculo.caixa(Vector3(4.2, alt + 2.4, 4.2), Vector3(0, (alt + 2.4) * 0.5, 0))], raiz, 16.0, 24.0)
		o.pontos = 500
	else:
		vis.position = Vector3(x, chao, z)
		raiz.add_child(vis)
		# fumaça da perfuração
		var fumaca := Efeitos.ambiente_particulas(Color(0.35, 0.33, 0.3, 0.45), 40, Vector3(2, 1, 2), 5.0, Vector3(0.6, 3.0, 0), false)
		fumaca.position = Vector3(x, chao + alt + 2.0, z)
		fumaca.lifetime = 4.0
		raiz.add_child(fumaca)


## Bando de aves planando ao longe: um MultiMesh (o bater de asas é do shader).
func _bando_aves(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var bando := Node3D.new()
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	bando.position = Vector3(lado * 120.0, altura_trilho + r.randf_range(25.0, 45.0), z - 80.0)
	raiz.add_child(bando)
	var tfs: Array = []
	var n := r.randi_range(7, 11)
	for i in n:
		var k := float(i) - float(n - 1) * 0.5
		var p := Vector3(absf(k) * 3.2 + r.randf_range(-0.8, 0.8), r.randf_range(-1.2, 1.2), k * 3.6)
		# frente da ave = -Z; o bando voa para -lado em X
		var b := Basis(Vector3.UP, lado * PI * 0.5) * Basis(Vector3.BACK, r.randf_range(-0.12, 0.12))
		tfs.append(Transform3D(b.scaled(Vector3.ONE * r.randf_range(0.85, 1.15)), p))
	if _hd and ModelosSelva.malha("ave__corpo") != null:
		_mm(bando, "ave__corpo", ModelosSelva.material("ave"), tfs, 0.0, 0.0)
	else:
		var mat_ave := Modelos.mat(Color(0.12, 0.1, 0.09), 0.0, 0.8)
		for t in tfs:
			Modelos.parte(bando, Modelos.cubo(), mat_ave, (t as Transform3D).origin, Vector3.ZERO, Vector3(5.0, 0.1, 1.0))
	var tw := bando.create_tween()
	tw.tween_property(bando, "position:x", -lado * 140.0, 16.0)


# -----------------------------------------------------------------------------
#  Reserva: cenário antigo (só se o .glb esculpido não existir)
# -----------------------------------------------------------------------------
func _gerar_trecho_antigo(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var mat_tronco := Shaders.material("rocha", {"cor_a": Color(0.33, 0.23, 0.15), "cor_b": Color(0.14, 0.09, 0.06), "escala": 0.25, "musgo": 0.8, "cor_musgo": Color(0.15, 0.3, 0.08)})
	var mat_copa := Shaders.material("copa", {"cor_a": Color(0.06, 0.26, 0.05), "cor_b": Color(0.24, 0.5, 0.08), "vento": 1.0})
	var troncos: Array = []
	var copas: Array = []
	for i in int(34 * dens) + 6:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(28.0, 170.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		var alt := r.randf_range(16.0, 38.0)
		var raio := r.randf_range(0.9, 2.0)
		troncos.append(Transform3D(Basis.from_scale(Vector3(raio * 2.0, alt, raio * 2.0)), Vector3(x, chao + alt * 0.5 - 1.0, z)))
		var lc := raio * r.randf_range(5.0, 7.5)
		copas.append(Transform3D(Basis.from_scale(Vector3(lc, lc * 0.55, lc)), Vector3(x, chao + alt, z)))
	multimesh(raiz, Modelos.cilindro(0.35, 8), mat_tronco, troncos)
	multimesh(raiz, Modelos.esfera(14), mat_copa, copas)
	var pedras := {}
	for i in int(6 * dens) + 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(14.0, 60.0)
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(1.5, 6.0)
		var v := r.randi() % 4
		if not pedras.has(v):
			pedras[v] = []
		(pedras[v] as Array).append(Transform3D(Basis.from_scale(Vector3(s, s * 0.6, s)), Vector3(x, terreno.altura(x, z), z)))
	for v in pedras:
		multimesh(raiz, Modelos.malha_rocha(v), _mat_rocha_velha, pedras[v])
	if not trecho_livre_para_obstaculos(z0):
		return
	var sorteio := r.randf()
	if sorteio < 0.2:
		_arvore_no_caminho(raiz, r, r.randf_range(-12.0, 12.0), (z0 + z1) * 0.5)
	elif sorteio < 0.3:
		_tronco_caido(raiz, r, (z0 + z1) * 0.5)
	elif sorteio < 0.4:
		_cipos(raiz, r, (z0 + z1) * 0.5)


func _torre_antiga(vis: Node3D, alt: float) -> void:
	for lado in [-1.0, 1.0]:
		for frente in [-1.0, 1.0]:
			Modelos.parte_dir(vis, Modelos.cubo(), _mat_metal, Vector3(lado * 1.6, alt * 0.5, frente * 1.6), Vector3(-lado * 0.08, 1.0, -frente * 0.08), Vector3(0.45, alt, 0.45))
	Modelos.parte(vis, Modelos.cubo(), _mat_metal, Vector3(0, alt + 1.2, 0), Vector3.ZERO, Vector3(5.0, 2.4, 5.0))
	Modelos.desligar_sombras(vis)


# =============================================================================
#  CERÁTRIA — a Colmeia Imperial (capital; só no modo história)
# =============================================================================
## Linha do tempo da capital (substitui a reta final da periferia).
func _eventos_capital() -> void:
	_texto(3110.0, "O zumbido fica mais alto... a Colmeia está à frente", UI.COR_PERIGO)
	_ev(D_PORTAO - 400.0, _guarda_portao)
	_ev(D_PORTAO, _chegar_capital)
	_onda(3300.0, "vespa", "circulo", 12)
	_texto(3440.0, "Celas de âmbar sob as pontes: liberte a elite verdana!", UI.COR_SUCESSO)
	_onda(3400.0, "libelula", "escolta", 5, {"duracao": 12.0})
	_onda(3470.0, "torreta", "torres", 4)
	_onda(3500.0, "besouro", "kamikaze", 5)
	_ev(D_ARCOS[0] - 170.0, _cela_elite.bind(-6.0, 3.0, D_ARCOS[0]))
	_onda(3610.0, "sentinela", "escolta", 5, {"duracao": 12.0})
	_onda(3690.0, "vespa", "v", 11, {"y": 2.0})
	_item_ev(3750.0, "escudo", 0.0, 2.0)
	_onda(3790.0, "robo", "andadores", 6)
	_onda(D_ARCOS[1] - 150.0, "torreta", "torres", 3)
	_onda(3880.0, "esporo", "minas", 16)
	_onda(3950.0, "libelula", "escolta", 6, {"duracao": 12.0})
	_onda(4020.0, "vespa", "cruzar", 8, {"lado": 1.0})
	_ev(D_ARCOS[2] - 170.0, _cela_elite.bind(5.0, 2.0, D_ARCOS[2]))
	_onda(4140.0, "besouro", "kamikaze", 6)
	_onda(4200.0, "sentinela", "escolta", 6, {"duracao": 13.0})
	_onda(4250.0, "vespa", "circulo", 12, {"y": 2.0})
	_item_ev(4300.0, "laser", 0.0, 0.0)
	_onda(D_ARCOS[3] - 150.0, "torreta", "torres", 3)
	_onda(4400.0, "libelula", "escolta", 5)
	_texto(4420.0, "A Colmeia-Mãe! O trono da Rainha está logo ali", UI.COR_PERIGO)
	_item_ev(4450.0, "escudo", 0.0, 0.0)
	_item_ev(4480.0, "bomba", 3.0, 2.0)


## Marcos fixos (existem desde o início, aparecem pela névoa): o Portão Real,
## as quatro pontes de favo e a Colmeia-Mãe. Luz e céu da capital guardados.
func _montar_capital() -> void:
	var M := ModelosCapitalVerdania
	_amb_base = {
		"fog": ambiente.fog_light_color, "dens": ambiente.fog_density,
		"vol": ambiente.volumetric_fog_density, "vol_cor": ambiente.volumetric_fog_albedo,
		"sol": sol.light_color, "sol_e": sol.light_energy, "amb_e": ambiente.ambient_light_energy,
		"sat": ambiente.adjustment_saturation,
		"zen": _ceu_mat.get_shader_parameter("cor_zenite"), "hor": _ceu_mat.get_shader_parameter("cor_horizonte"),
		"nuv": _ceu_mat.get_shader_parameter("cor_nuvem"), "cob": _ceu_mat.get_shader_parameter("cobertura"),
	}
	# --- o Portão Real
	var portao := Node3D.new()
	portao.name = "PortaoReal"
	portao.position = Vector3(0, 0, -D_PORTAO)
	add_child(portao)
	var arco := M.montar("arco_real", true, 1700.0)
	arco.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * ESC_PORTAO), Vector3(0, Y_BASE_PORTAO, 0))
	portao.add_child(arco)
	# muralha de favos dos dois lados do vão (duas fiadas, a de cima recuada)
	var muro: Array = []
	var b := Basis(Vector3.UP, PI).scaled(Vector3.ONE * ESC_MURO)
	var y1 := Y_BASE_PORTAO + 4.6 * ESC_MURO
	var y2 := y1 + 4.4 * ESC_MURO + 4.6 * ESC_MURO - 1.0
	for lado in [-1.0, 1.0]:
		for x in [36.0, 59.0, 82.0, 105.0]:
			muro.append(Transform3D(b, Vector3(lado * x, y1, 0.0)))
		for x in [41.0, 64.0, 87.0]:
			muro.append(Transform3D(b, Vector3(lado * x, y2, -6.0)))
	M.multimesh(portao, "favo", muro, true, 1500.0)
	# duas torres-vespeiro de guarda, à frente da muralha
	for lado in [-1.0, 1.0]:
		var t := M.montar("torre0", true, 1500.0)
		var zt := -D_PORTAO + 24.0
		var xt: float = lado * 46.0
		t.transform = Transform3D(Basis(Vector3.UP, PI + lado * 0.5).scaled(Vector3.ONE * 1.55),
				Vector3(xt, terreno.altura(xt, zt) - 3.0, 24.0))
		portao.add_child(t)
	# a máscara da Rainha acesa por dentro (a única luz dinâmica do portão)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.62, 0.22)
	luz.light_energy = 3.0
	luz.omni_range = 90.0
	luz.shadow_enabled = false
	luz.position = Vector3(0, Y_BASE_PORTAO + 14.0 * ESC_PORTAO, 12.0)
	luz.distance_fade_enabled = true
	luz.distance_fade_begin = 500.0
	luz.distance_fade_length = 100.0
	portao.add_child(luz)
	_capital_nos.append([portao, D_PORTAO])
	# --- pontes de favo atravessando o cânion (centradas no trilho: o vão fica livre)
	for i in D_ARCOS.size():
		var da: float = D_ARCOS[i]
		var ponte := Node3D.new()
		ponte.name = "Ponte%d" % i
		ponte.position = Vector3(0, 0, -da)
		add_child(ponte)
		var a := M.montar("arco", true, 1300.0)
		a.transform = Transform3D(Basis(Vector3.UP, PI * float(i % 2)).scaled(Vector3.ONE * ESC_ARCO), Vector3(0, Y_BASE_ARCO, 0))
		ponte.add_child(a)
		# larvários pendurados nas pernas do arco (enfeite, fora do caminho)
		for lado in [-1.0, 1.0]:
			for xl in [26.0, 35.0]:
				var x: float = lado * (xl + float(i % 2) * 2.0)
				var lv := M.larvario()
				lv.position = Vector3(x, _topo_vao(x) + 0.5, 0.0)
				lv.rotation.y = float(i) * 1.3 + x
				lv.scale = Vector3.ONE * 1.6
				ponte.add_child(lv)
		_capital_nos.append([ponte, da])
	# --- a Colmeia-Mãe, ao fundo (o portal da Rainha virado para a nave)
	_mae = M.montar("mae", false, 1500.0)
	_mae.name = "ColmeiaMae"
	_mae.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * ESC_MAE),
			Vector3(terreno.centro_canion(-D_MAE), -14.0, -D_MAE))
	add_child(_mae)
	_atualizar_atmosfera(true)


## Altura (mundo) da borda de baixo de uma ponte de favo em x (onde se pendura algo).
func _topo_vao(x: float) -> float:
	var M := ModelosCapitalVerdania
	return Y_BASE_ARCO + ESC_ARCO * (M.vao_arco(M.ARCO, x / ESC_ARCO) + 1.3)


## A Colmeia-Mãe acompanha as curvas do cânion (no passo de física, como o trilho).
func _physics_process(delta: float) -> void:
	super(delta)
	if _mae_segue and is_instance_valid(_mae):
		_mae.position.x = terreno.centro_canion(_mae.position.z)


func _process(_delta: float) -> void:
	if not _capital:
		return
	_atualizar_atmosfera()
	# marcos que já ficaram para trás
	for i in range(_capital_nos.size() - 1, -1, -1):
		var par: Array = _capital_nos[i]
		if distancia > float(par[1]) + 90.0:
			if is_instance_valid(par[0]):
				(par[0] as Node).queue_free()
			_capital_nos.remove_at(i)


## Luz, névoa e céu: a manhã azul da selva vira o ar dourado e enfumaçado da
## colmeia ao cruzar o Portão Real.
func _atualizar_atmosfera(forcar: bool = false) -> void:
	var k := smoothstep(D_PORTAO - 160.0, D_PORTAO + 240.0, distancia)
	if not forcar and absf(k - _amb_k) < 0.01:
		return
	_amb_k = k
	var B := _amb_base
	ambiente.fog_light_color = (B["fog"] as Color).lerp(Color(0.86, 0.6, 0.3), k)
	ambiente.fog_density = lerpf(float(B["dens"]), 0.0017, k)
	ambiente.volumetric_fog_density = lerpf(float(B["vol"]), 0.0036, k)
	ambiente.volumetric_fog_albedo = (B["vol_cor"] as Color).lerp(Color(1.0, 0.74, 0.4), k)
	ambiente.ambient_light_energy = lerpf(float(B["amb_e"]), 0.8, k)
	ambiente.adjustment_saturation = lerpf(float(B["sat"]), 1.12, k)
	sol.light_color = (B["sol"] as Color).lerp(Color(1.0, 0.68, 0.38), k)
	sol.light_energy = lerpf(float(B["sol_e"]), 1.55, k)
	_ceu_mat.set_shader_parameter("cor_zenite", (B["zen"] as Color).lerp(Color(0.36, 0.3, 0.26), k))
	_ceu_mat.set_shader_parameter("cor_horizonte", (B["hor"] as Color).lerp(Color(1.0, 0.7, 0.36), k))
	_ceu_mat.set_shader_parameter("cor_nuvem", (B["nuv"] as Color).lerp(Color(1.0, 0.78, 0.52), k))
	_ceu_mat.set_shader_parameter("cobertura", lerpf(float(B["cob"]), 0.62, k))


## Cruzou o Portão Real.
func _chegar_capital() -> void:
	hud.mostrar_titulo("CAPITAL — CERÁTRIA", "A Colmeia Imperial da Vespa-Rainha", 3.6)
	Game.sfx.tocar("braam", -5.0, 0.0)
	tremer(0.3)


## Torretas no parapeito da muralha do portão, de frente para a nave.
func _guarda_portao() -> void:
	var y := Y_BASE_PORTAO + 4.6 * ESC_MURO + 4.4 * ESC_MURO
	for x in [-27.0, 27.0]:
		criar_inimigo("torreta", Vector3(x, y, -D_PORTAO + 2.5), "torre", {})


## Cela de âmbar com a elite verdana pendurada na ponte de favo "da".
func _cela_elite(x: float, y: float, da: float) -> void:
	var pos := Vector3(x, altura_trilho + y, -da)
	var corda := maxf(1.0, _topo_vao(x) - (pos.y + 6.0) + 1.5)
	var vis := ModelosCapitalVerdania.cela_prisao(corda)
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(3.1, Vector3(0, 0.4, 0))], null, 8.0, 8.0)
	o.pontos = 500
	o.explodir = false
	o.ao_destruir = _libertar_elite
	capsulas_criadas += 1


func _libertar_elite(pos: Vector3) -> void:
	_libertar(pos)
	resgatados += 6      # a elite vale mais: guardas e artesãos da corte verdana
	hud.aviso("ELITE VERDANA LIBERTADA  +6", UI.COR_SUCESSO, 1.8)
	Efeitos.onda_choque(self, pos, 10.0, Color(1.0, 0.7, 0.25))


## Cenário de um trecho da capital (floresta e chão já foram feitos).
func _capital_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var M := ModelosCapitalVerdania
	var r := rng_trecho(indice + 90000)
	var dens := Game.densidade()
	var d := -z0
	var arena := d >= comprimento - 60.0
	var dentro := d >= D_PORTAO - 30.0
	# por onde a Colmeia-Mãe passa (ela acompanha o trilho na luta): nada perto
	# do meio do cânion, senão ela "atravessaria" os favos e as torres
	var sob_mae := d >= D_MAE - 21.5 * ESC_MAE - 12.0
	# --- paredões de favo nas encostas, virados para o rio (e um pouco para a nave)
	if dentro:
		var paineis: Array = []
		for i in int((12.0 if arena else 7.0) * dens) + 2:
			var z := r.randf_range(z1, z0)
			var c := terreno.centro_canion(z)
			var lado := -1.0 if r.randf() < 0.5 else 1.0
			var x := c + lado * r.randf_range(68.0 if sob_mae else (46.0 if arena else 38.0), 88.0)
			var s := r.randf_range(2.2, 3.8)
			var inclina := r.randf_range(-0.2, 0.04)
			if absf(x) < 36.0:
				continue
			var dir := Vector3(-lado, 0.0, 0.55).normalized()
			var b := (Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.RIGHT, inclina)).scaled(Vector3.ONE * s)
			var chao := terreno.altura(x, z)
			paineis.append(Transform3D(b, Vector3(x, chao + 4.6 * s - 1.5, z)))
			if arena or r.randf() < 0.35:
				# segunda fiada, mais alta e recuada para a encosta
				var x2 := x + lado * 5.0 * s
				paineis.append(Transform3D(b, Vector3(x2, maxf(chao, terreno.altura(x2, z)) + 4.6 * s * 2.0 - 2.5, z - 2.0)))
		M.multimesh(raiz, "favo", paineis, false, 560.0)
	# --- torres-vespeiro e colmeias-bulbo (já aparecem antes do portão)
	var torres := [[], []]
	for i in ((3 if arena else 2) if dens >= 0.7 else 1):
		var z := r.randf_range(z1, z0)
		var c := terreno.centro_canion(z)
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := c + lado * r.randf_range(72.0 if sob_mae else (62.0 if arena else 50.0), 100.0)
		var s := r.randf_range(1.1, 1.9)
		var v := r.randi() % 2
		var giro := r.randf() * TAU
		if absf(x) < 44.0 or (not dentro and r.randf() < 0.5):
			continue
		(torres[v] as Array).append(Transform3D(Basis(Vector3.UP, giro).scaled(Vector3.ONE * s),
				Vector3(x, terreno.altura(x, z) - 1.5 * s, z)))
	M.multimesh(raiz, "torre0", torres[0], false, 1150.0)
	M.multimesh(raiz, "torre1", torres[1], false, 1150.0)
	# --- obstáculos da capital (sempre com passagem livre)
	if not dentro or arena or not trecho_livre_para_obstaculos(z0):
		return
	var zm := (z0 + z1) * 0.5
	for i in D_ARCOS.size():
		var da: float = D_ARCOS[i]
		if da >= d and da < d + TAM_TRECHO:
			if i % 2 == 1:
				# larvários pendurados no vão (a cela de âmbar fica nas outras pontes)
				var meio := r.randf() < 0.5
				for x in ([0.0] if meio else [-9.5, 9.5]):
					_larvario_no_caminho(raiz, x, -da)
			return
	if absf(d - D_PORTAO) < 60.0:
		return
	# (sem árvores no caminho: perto da colmeia a floresta já virou papel)
	if r.randf() < 0.4:
		_colmeia_no_caminho(raiz, r, zm)


## Cacho de casulos pendurado na ponte de favo, dentro do vão: atire ou desvie.
func _larvario_no_caminho(raiz: Node3D, x: float, z: float) -> void:
	var s := 1.7
	var vis := ModelosCapitalVerdania.larvario()
	vis.scale = Vector3.ONE * s
	var pos := Vector3(x, _topo_vao(x) + 0.8, z)
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(2.3 * s, Vector3(0, -4.4 * s, 0))], raiz, 3.0, 16.0)
	o.pontos = 80


## Colmeia-bulbo plantada no rio, cobrindo meio caminho (desvie pelo outro lado).
func _colmeia_no_caminho(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var x := lado * r.randf_range(8.5, 11.5)
	var chao := terreno.altura(x, z)
	var s := (altura_trilho + 10.0 - chao) / 22.3
	var vis := ModelosCapitalVerdania.montar("torre1", true, 700.0)
	vis.transform = Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s), Vector3.ZERO)
	var pivo := Node3D.new()
	pivo.add_child(vis)
	criar_obstaculo(Vector3(x, chao, z), pivo, [
		Obstaculo.cilindro(5.4 * s, 13.0 * s, Vector3(0, 16.0 * s, 0)),
		Obstaculo.cilindro(1.6 * s, 10.0 * s, Vector3(0, 5.0 * s, 0)),
	], raiz)

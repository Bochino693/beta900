class_name FaseCristal
extends FaseBase
## =============================================================================
##  CRISTALIS — O Coração de Cristal (fase final de Ártemis)
##
##  Um cânion de cristais facetados gigantes que "cantam" (pulsam em ondas de
##  luz), ilhas flutuantes ligadas por pontes de luz, um lago espelhado no
##  fundo do vale e um céu violeta com anéis planetários, auroras e a espiral
##  da GALÁXIA X. Lá em cima, a frota da TEG enfrenta a Armada Suprema; a
##  batalha fica mais intensa conforme a fortaleza do Arquiteto se aproxima.
##  Os Cristalinos estão presos em geodos escuros (cápsulas) pelo caminho.
##  No fim, o Arquiteto — vice-rei dos Imperadores Supremos — defende a
##  cidadela flutuante. Quando ele cai, o portal colossal ao fundo se acende.
##
##  Modelos, materiais e chefes: scripts/modelos_cristalis.gd
##  Malhas: modelos3d/cristalis.glb (ferramentas/esculpir/cristalis.py)
##
##  Depuração: --matar_chefe=8 destrói o chefe 8 s depois que ele surge.
## =============================================================================

const NIVEL_LAGO := -1.5
const INICIO_FORTALEZA := 0.68      # fração do comprimento onde começa a fortaleza
const DIST_CIDADELA := 520.0        # a cidadela "estaciona" a esta distância à frente
const VARIANTES_CRISTAL := 6

var _ceu: ShaderMaterial
var _batalha: ModelosCristalis.Batalha
var _portal: ModelosCristalis.VisPortal
var _cidadela: Node3D
var _cidadela_presa := false
var _aneis_cidadela: Array = []      # [Node3D, eixo, velocidade]
var _ilhas: Array = []               # ilhas flutuantes que balançam
var _m := {}
## Vida selvagem e cenário vivo (FaunaCristalis). null com --sem_fauna e
## --sem_ambiente_vivo juntos.
var fauna: FaunaCristalis = null


func _tipos_para_aquecer() -> Array:
	return ["prisma", "eco", "guardiao_cristal", "fragmento", "lanca_cristal", "cristal"]


func _som_ambiente() -> String:
	return "cristal"


# -----------------------------------------------------------------------------
#  Ambiente
# -----------------------------------------------------------------------------
func _configurar_ambiente() -> void:
	tema = "cristal"
	camera.far = 4200.0
	# céu violeta: anéis, auroras, a espiral da Galáxia X logo acima do portal
	sol.light_color = Color(0.93, 0.86, 1.0)
	sol.light_energy = 1.55
	sol.rotation_degrees = Vector3(-26, 120, 0)
	sol.light_volumetric_fog_energy = 1.6
	sol.directional_shadow_max_distance = 220.0
	_ceu = ModelosCristalis.material_shader("ceu", {
		"dir_sol": sol.basis.z,
		"dir_galaxia": Vector3(0.1, 0.36, -0.93).normalized(),
		"galaxia": 1.0, "brilho_galaxia": 1.15, "aurora": 1.0, "aneis": 1.0,
	})
	var ceu := Sky.new()
	ceu.sky_material = _ceu
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.ambient_light_color = Color(0.36, 0.24, 0.55)
	ambiente.ambient_light_energy = 0.55
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.glow_intensity = 1.15
	ambiente.glow_bloom = 0.1
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.34, 0.2, 0.55)
	ambiente.fog_light_energy = 1.0
	ambiente.fog_density = 0.0009
	ambiente.fog_aerial_perspective = 0.55
	ambiente.fog_sky_affect = 0.0
	ambiente.volumetric_fog_density = 0.0022
	ambiente.volumetric_fog_albedo = Color(0.75, 0.6, 1.0)
	ambiente.volumetric_fog_emission = Color(0.03, 0.012, 0.06)
	ambiente.volumetric_fog_length = 200.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.set_meta("quer_ssr", true)
	ambiente.adjustment_enabled = true
	ambiente.adjustment_saturation = 1.12
	ambiente.adjustment_contrast = 1.06
	# chão: cânion de placas de cristal, paredões altos e um vale alagado
	terreno = Terreno.new()
	terreno.configurar(
		{"t_base": 0.0, "t_amp": 1.15, "t_canyon_ini": 42.0, "t_canyon_fim": 125.0,
		"t_canyon_alt": 95.0, "t_vale": 9.0, "t_meandro": 24.0}, {})
	var mt := ModelosCristalis.material_shader("terreno", terreno.params)
	terreno.material = mt
	terreno.material_override = mt
	add_child(terreno)
	# lago espelhado no fundo do vale
	var lago := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 1250)
	lago.mesh = pm
	lago.material_override = ModelosCristalis.mat("lago")
	lago.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lago.position = Vector3(0, NIVEL_LAGO, 0)
	add_child(lago)
	seguir_trilho(lago, -500.0)
	# poeira iridescente (a luz se partindo em cores no ar)
	var poeira := Efeitos.ambiente_particulas(Color(0.85, 0.72, 1.0, 0.7), int(520 * Game.densidade()) + 120, Vector3(46, 26, 90), 0.12, Vector3(0, 0.2, 0))
	poeira.position = Vector3(0, 0, -60)
	trilho.add_child(poeira)
	# materiais dos props
	for n in ["violeta", "ciano", "rosa", "branco", "colosso", "rocha", "rocha_clara", "geo_arq", "luz_violeta", "luz_ciano", "luz_ouro"]:
		_m[n] = ModelosCristalis.mat(n)
	_panorama()
	_criar_cidadela()
	# portal colossal ao fundo (apagado até o Arquiteto cair)
	_portal = ModelosCristalis.portal()
	add_child(_portal)
	_portal.scale = Vector3.ONE * 2.6
	_portal.position = Vector3(0, 300, 0)
	seguir_trilho(_portal, -1950.0)
	# a guerra no céu
	_batalha = ModelosCristalis.Batalha.new()
	_batalha.fase = self
	_batalha.ceu = _ceu
	_batalha.intensidade = 0.25
	add_child(_batalha)
	# fauna e cenário vivo (os bichos só com modelos3d/fauna_areia_cristal.glb)
	fauna = FaunaCristalis.instalar(self)


## A bomba também assusta (e fere) os bichos por perto.
func explodir_bomba(pos: Vector3) -> void:
	super(pos)
	if fauna != null:
		fauna.explosao(pos)


## Montanhas de cristal no horizonte (acompanham o trilho: silhuetas distantes).
func _panorama() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for i in 10:
		var lado := -1.0 if i % 2 == 0 else 1.0
		var no := MeshInstance3D.new()
		no.mesh = ModelosCristalis.malha("colosso_v%d" % (i % 3) + "__cristal")
		if no.mesh == null:
			continue
		no.material_override = _m["colosso"]
		no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var s := r.randf_range(320.0, 560.0)
		no.scale = Vector3(s, s * r.randf_range(0.9, 1.4), s)
		no.rotation = Vector3(r.randf_range(-0.15, 0.15), r.randf() * TAU, lado * r.randf_range(0.05, 0.25))
		no.position = Vector3(lado * r.randf_range(520.0, 980.0), r.randf_range(-60.0, 0.0), 0.0)
		add_child(no)
		seguir_trilho(no, -r.randf_range(900.0, 2100.0))


## A cidadela flutuante do Arquiteto: ilha invertida, torres de metal escuro
## com veios de cristal e anéis orbitais girando. Fica parada no mundo e,
## quando o jogador chega perto, passa a acompanhar o trilho (fundo da arena).
func _criar_cidadela() -> void:
	_cidadela = Node3D.new()
	_cidadela.name = "Cidadela"
	add_child(_cidadela)
	_cidadela.position = Vector3(0, 95, -(comprimento + DIST_CIDADELA + 160.0))
	var base := ModelosCristalis.pivo(_cidadela, Vector3.ZERO, "base")
	ModelosCristalis.encaixar(base, "ilha_v0", {"rocha": _m["rocha"], "cristal": _m["violeta"]})
	base.scale = Vector3(11.0, 9.0, 11.0)
	var mats := {"geo": _m["geo_arq"], "cristal": _m["colosso"], "luz": _m["luz_ouro"]}
	var torre := ModelosCristalis.pivo(_cidadela, Vector3(0, 2, 0), "torre_central")
	ModelosCristalis.encaixar(torre, "fort_torre", mats)
	torre.scale = Vector3.ONE * 2.3
	for p: Vector3 in [Vector3(-58, 0, 22), Vector3(58, 0, 22), Vector3(-42, 0, -46), Vector3(44, 0, -40)]:
		var t := ModelosCristalis.pivo(_cidadela, p, "torre")
		ModelosCristalis.encaixar(t, "fort_torre", mats)
		t.scale = Vector3.ONE * randf_range(1.15, 1.5)
		t.rotation.y = randf() * TAU
	for i in 12:
		var a := TAU * i / 12.0
		var b := ModelosCristalis.pivo(_cidadela, Vector3(cos(a) * 86.0, -2.0, sin(a) * 86.0), "bloco")
		ModelosCristalis.encaixar(b, "fort_bloco", mats)
		b.rotation.y = -a
		b.scale = Vector3.ONE * (1.1 if i % 2 == 0 else 0.8)
	for k in 3:
		var anel := ModelosCristalis.pivo(_cidadela, Vector3(0, 95.0 + k * 34.0, 0), "anel")
		ModelosCristalis.encaixar(anel, "fort_anel", {"geo": _m["geo_arq"], "cristal": _m["branco"], "luz": _m["luz_ciano"]})
		anel.scale = Vector3.ONE * (2.6 - k * 0.55)
		anel.rotation = Vector3(0.25 * k, 0, -0.3 * k)
		_aneis_cidadela.append([anel, Vector3(0.2 * k, 1.0, 0.1).normalized(), 0.12 + k * 0.07])
	# coroa de cristais colossais na borda da ilha
	for i in 9:
		var a := TAU * i / 9.0 + 0.2
		var c := MeshInstance3D.new()
		c.mesh = ModelosCristalis.malha("colosso_v%d__cristal" % (i % 3))
		if c.mesh == null:
			continue
		c.material_override = _m["colosso"]
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var s := randf_range(55.0, 95.0)
		c.scale = Vector3(s, s * 1.2, s)
		c.position = Vector3(cos(a) * 70.0, -4.0, sin(a) * 70.0)
		c.rotation = Vector3(sin(a) * 0.35, randf() * TAU, -cos(a) * 0.35)
		_cidadela.add_child(c)
	# feixe que sobe da torre (o canto dos cristais virando energia)
	ModelosCristalis.feixe_decorativo(_cidadela, Vector3(0, 140, 0), Vector3(0, 900, -120), 9.0, Color(0.7, 0.6, 1.0), 2.2, 0.8)


func _physics_process(delta: float) -> void:
	super(delta)
	var p := clampf(distancia / comprimento, 0.0, 1.0)
	# a guerra esquenta perto da fortaleza
	if _batalha:
		var alvo := lerpf(0.22, 0.6, smoothstep(0.0, INICIO_FORTALEZA, p)) + 0.4 * smoothstep(INICIO_FORTALEZA, 1.0, p)
		if estado == "chefe":
			alvo = 1.0
		elif estado == "vitoria":
			alvo = 0.35
		_batalha.intensidade = move_toward(_batalha.intensidade, alvo, delta * 0.2)
	# a cidadela "estaciona" à frente e vira o fundo da arena do chefe
	if _cidadela and not _cidadela_presa and _cidadela.position.z - trilho.position.z > -DIST_CIDADELA:
		_cidadela_presa = true
		seguir_trilho(_cidadela, _cidadela.position.z - trilho.position.z)
	# anéis e ilhas dos trechos somem junto com o trecho: limpa as referências
	_aneis_cidadela = _aneis_cidadela.filter(func(a: Array) -> bool: return is_instance_valid(a[0]))
	_ilhas = _ilhas.filter(func(a: Array) -> bool: return is_instance_valid(a[0]))
	for a in _aneis_cidadela:
		(a[0] as Node3D).rotate(a[1], float(a[2]) * delta)
	for il in _ilhas:
		var no := il[0] as Node3D
		no.position.y = float(il[1]) + sin(_tempo * 0.4 + float(il[2])) * 1.6
		no.rotation.y += delta * float(il[3])


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(50.0, "Siga o Lago Espelhado até a fortaleza do Arquiteto", UI.COR_SUCESSO)
	_onda(130.0, "eco", "v", 5)
	_ev(230.0, _fala.bind("ALMIRANTE VEGA — NAVE-HOSPITAL ESPERANÇA", "Tenente {NOME}, a frota da TEG chegou à órbita de Cristalis, mas a Armada Suprema chegou antes. Fique no vale: lá em cima é guerra aberta. Cada cristal que você ouve cantando é um Cristalino pedindo socorro."))
	_onda(300.0, "prisma", "aleatorio", 3)
	_aneis_ev(400.0, 5)
	_texto(470.0, "Geodos escuros! Quebre-os para libertar os Cristalinos", UI.COR_SUCESSO)
	_capsula_ev(500.0, -5.0, 2.0)
	_onda(560.0, "eco", "linha", 6, {"y": 3.0})
	_onda(700.0, "fragmento", "minas", 7)
	_capsula_ev(760.0, 6.0, -1.0)
	_onda(860.0, "lanca_cristal", "kamikaze", 3)
	_onda(980.0, "guardiao_cristal", "andadores", 2)
	_item_ev(1020.0, "laser", 0.0, 2.0)
	_capsula_ev(1100.0, -3.0, 4.0)
	_onda(1180.0, "eco", "circulo", 6, {"y": 2.0})
	_onda(1300.0, "cristal", "aleatorio", 3)
	_ev(1360.0, _fala.bind("DRA. LIRA SOREN — CIÊNCIA DA TEG", "{NOME}, os cristais gigantes não são decoração: são os Cristalinos mais antigos. O Arquiteto prende os jovens nos geodos e usa o canto deles como energia para a fortaleza. Cada geodo que você quebra enfraquece o escudo dele."))
	_onda(1420.0, "prisma", "v", 3)
	_capsula_ev(1500.0, 4.0, 3.0)
	_onda(1600.0, "eco", "cruzar", 5, {"lado": -1.0})
	_onda(1700.0, "guardiao_cristal", "andadores", 3)
	_aneis_ev(1780.0, 6)
	_capsula_ev(1880.0, -6.0, 0.0)
	_onda(1960.0, "lanca_cristal", "kamikaze", 4)
	_onda(2060.0, "fragmento", "minas", 8)
	_item_ev(2120.0, "escudo", 3.0, 0.0)
	_capsula_ev(2200.0, 2.0, -2.0)
	_onda(2300.0, "eco", "coluna", 6, {"x": 5.0})
	_onda(2420.0, "prisma", "aleatorio", 4)
	_ev(2560.0, _fala.bind("ALMIRANTE VEGA — NAVE-HOSPITAL ESPERANÇA", "Perdemos duas fragatas sobre o lago, mas a linha está segurando. Tenente {NOME}, a Armada está puxando os cruzadores para proteger a fortaleza. Isso quer dizer que você está no caminho certo."))
	_capsula_ev(2650.0, -4.0, 3.0)
	_onda(2720.0, "eco", "cruzar", 5, {"lado": 1.0})
	_onda(2840.0, "guardiao_cristal", "andadores", 3)
	_onda(2950.0, "cristal", "aleatorio", 4)
	_aneis_ev(3020.0, 5)
	_capsula_ev(3120.0, 5.0, 1.0)
	_onda(3200.0, "lanca_cristal", "kamikaze", 5)
	_item_ev(3280.0, "bomba", -3.0, 2.0)
	_onda(3380.0, "prisma", "circulo", 4, {"y": 1.0})
	# chegada à capital (a fortaleza começa em INICIO_FORTALEZA do comprimento)
	_ev(3540.0, func(): hud.mostrar_titulo("CAPITAL — FORTALEZA DO ARQUITETO", "A cidadela flutuante de Cristalis", 3.5))
	_ev(3560.0, _fala.bind("SINAL INTERCEPTADO — ORIGEM: ALÉM DO PORTAL", "...aqui é {ALA}, da TEG... se alguém estiver ouvindo... o portal de Cristalis... é a única saída daqui... {NOME}, se for você... não pare."))
	_capsula_ev(3620.0, -3.0, -1.0)
	_onda(3700.0, "eco", "v", 7)
	_onda(3820.0, "guardiao_cristal", "andadores", 4)
	_onda(3920.0, "fragmento", "minas", 9)
	_capsula_ev(4040.0, 4.0, 4.0)
	_onda(4120.0, "lanca_cristal", "kamikaze", 5)
	_onda(4240.0, "prisma", "aleatorio", 5)
	_item_ev(4300.0, "laser", 0.0, 0.0)
	_onda(4400.0, "eco", "circulo", 8, {"y": 2.0})
	_capsula_ev(4480.0, -5.0, 2.0)
	_onda(4560.0, "cristal", "aleatorio", 4)
	_onda(4680.0, "guardiao_cristal", "andadores", 4)
	_onda(4780.0, "lanca_cristal", "kamikaze", 6)
	_item_ev(4880.0, "escudo", 0.0, 3.0)
	_capsula_ev(4920.0, 3.0, -1.0)
	_onda(5000.0, "eco", "linha", 7, {"y": 2.0})


func _fala(titulo: String, texto: String) -> void:
	if estado != "jogando":
		return
	Game.sfx.tocar("alerta", -12.0, 0.0)
	hud.transmissao(Game.txt(titulo), Game.txt(texto), 12.0)


## Geodo quebrado: além da contagem, os Cristalinos saem voando livres.
func _libertar(pos: Vector3) -> void:
	super(pos)
	ModelosCristalis.libertar_cristalinos(self, pos)


# -----------------------------------------------------------------------------
#  Chefe e vitória
# -----------------------------------------------------------------------------
func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "arquiteto"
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


func _ao_derrotar_chefe() -> void:
	if _portal:
		_portal.acender()
	ModelosCristalis.clarao(self, _portal.global_position if _portal else trilho.position + Vector3(0, 200, -1500), 900.0, Color(0.6, 0.75, 1.0), 2.5)
	get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
		if is_inside_tree():
			hud.transmissao(Game.txt("DRA. LIRA SOREN — CIÊNCIA DA TEG"), Game.txt("O portal... está aceso! {NOME}, você conseguiu. Do outro lado fica a Galáxia X — e {ALA}."), 6.0))
	super()


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	if fauna != null:
		fauna.gerar_trecho(indice, z0, z1)
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var d := -z0
	var fortaleza := d > comprimento * INICIO_FORTALEZA
	# --- cristais facetados nas encostas do cânion (MultiMesh por variante)
	var secundario: String = ["ciano", "rosa", "ciano", "branco"][indice % 4]
	var grupos := {}
	var qtd := int((26 if not fortaleza else 16) * dens) + 6
	for i in qtd:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(34.0, 230.0)
		var z := r.randf_range(z1, z0)
		var h := terreno.altura(x, z)
		var s := r.randf_range(2.5, 7.0) * (1.0 + absf(x) / 70.0)
		var v := r.randi() % VARIANTES_CRISTAL
		var m: String = secundario if r.randf() < 0.3 else "violeta"
		var chave := "%d|%s" % [v, m]
		if not grupos.has(chave):
			grupos[chave] = []
		var b := Basis.from_euler(Vector3(r.randf_range(-0.3, 0.3), r.randf() * TAU, -lado * r.randf_range(0.0, 0.45))) * Basis.from_scale(Vector3(s, s * r.randf_range(1.6, 3.2), s))
		(grupos[chave] as Array).append(Transform3D(b, Vector3(x, h - 0.6, z)))
	for chave: String in grupos:
		var partes := chave.split("|")
		var mm := multimesh(raiz, ModelosCristalis.malha("cristal_v%s__cristal" % partes[0]), _m[partes[1]], grupos[chave])
		mm.visibility_range_end = 1500.0
	# --- rochas cristalizadas e aglomerados na margem do lago
	var pedras := {}
	for i in int(10 * dens) + 3:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(22.0, 95.0)
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(2.0, 6.5)
		var v := r.randi() % 3
		if not pedras.has(v):
			pedras[v] = []
		var b := Basis.from_euler(Vector3(r.randf_range(-0.2, 0.2), r.randf() * TAU, r.randf_range(-0.2, 0.2))) * Basis.from_scale(Vector3(s, s * r.randf_range(0.7, 1.1), s))
		(pedras[v] as Array).append(Transform3D(b, Vector3(x, maxf(terreno.altura(x, z), NIVEL_LAGO - 1.0) - 0.5, z)))
	for v: int in pedras:
		multimesh(raiz, ModelosCristalis.malha("pedra_v%d__rocha" % v), _m["rocha"], pedras[v], [], false)
		multimesh(raiz, ModelosCristalis.malha("pedra_v%d__cristal" % v), _m["violeta"], pedras[v])
	var aglo := {}
	for i in int(7 * dens) + 2:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(20.0, 70.0)
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(4.0, 11.0)
		var v := r.randi() % 4
		if not aglo.has(v):
			aglo[v] = []
		var b := Basis.from_euler(Vector3(0, r.randf() * TAU, 0)) * Basis.from_scale(Vector3(s, s * r.randf_range(1.0, 1.6), s))
		(aglo[v] as Array).append(Transform3D(b, Vector3(x, maxf(terreno.altura(x, z), NIVEL_LAGO - 2.0) - 0.4, z)))
	for v: int in aglo:
		multimesh(raiz, ModelosCristalis.malha("aglomerado_v%d__cristal" % v), _m["ciano" if v % 2 == 0 else "violeta"], aglo[v])
	# --- cristal colossal que canta (marco da paisagem)
	if indice % 3 == 1:
		var lado := -1.0 if indice % 2 == 0 else 1.0
		var x := lado * r.randf_range(115.0, 210.0)
		var z := (z0 + z1) * 0.5
		var c := MeshInstance3D.new()
		c.mesh = ModelosCristalis.malha("colosso_v%d__cristal" % (r.randi() % 3))
		c.material_override = _m["colosso"]
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var s := r.randf_range(70.0, 150.0)
		c.scale = Vector3(s, s * r.randf_range(1.0, 1.4), s)
		c.rotation = Vector3(r.randf_range(-0.1, 0.1), r.randf() * TAU, -lado * r.randf_range(0.05, 0.3))
		c.position = Vector3(x, terreno.altura(x, z) - 4.0, z)
		raiz.add_child(c)
		# o raio de luz que atravessa o colosso se parte em cores
		if r.randf() < 0.6:
			var topo := c.position + Vector3(-lado * s * 0.2, s * 1.1, 0)
			ModelosCristalis.feixe_decorativo(raiz, topo + Vector3(lado * 160.0, 520.0, -60.0), topo, r.randf_range(6.0, 12.0), Color(1.0, 0.95, 1.0), 1.6, 1.0)
	# --- ilhas flutuantes com pontes de luz por cima do vale
	if indice % 4 == 2:
		var z := (z0 + z1) * 0.5
		var pos_a := Vector3(-r.randf_range(55.0, 120.0), altura_trilho + r.randf_range(30.0, 62.0), z + r.randf_range(-15.0, 15.0))
		var pos_b := Vector3(r.randf_range(55.0, 120.0), altura_trilho + r.randf_range(30.0, 62.0), z + r.randf_range(-15.0, 15.0))
		for p: Vector3 in [pos_a, pos_b]:
			var ilha := ModelosCristalis.pivo(raiz, p, "ilha")
			ModelosCristalis.encaixar(ilha, "ilha_v%d" % (r.randi() % 2), {"rocha": _m["rocha_clara"], "cristal": _m["violeta" if r.randf() < 0.6 else "ciano"]})
			ilha.scale = Vector3.ONE * r.randf_range(1.8, 3.4)
			ilha.rotation.y = r.randf() * TAU
			_ilhas.append([ilha, p.y, r.randf() * TAU, r.randf_range(-0.04, 0.04)])
		# ponte de luz entre as duas ilhas (passa bem acima da nave)
		var ponte_y := minf(pos_a.y, pos_b.y) + 3.0
		ModelosCristalis.feixe_decorativo(raiz, Vector3(pos_a.x, ponte_y, pos_a.z), Vector3(pos_b.x, ponte_y, pos_b.z), 1.6, Color(0.6, 0.9, 1.0), 2.4, 0.6)
		ModelosCristalis.feixe_decorativo(raiz, Vector3(pos_a.x, ponte_y + 2.5, pos_a.z), Vector3(pos_b.x, ponte_y + 2.5, pos_b.z), 0.7, Color(1.0, 0.7, 1.0), 2.0, 1.0)
	# --- destroços cristalizados (naves que caíram em batalhas antigas)
	if indice % 6 == 4:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(32.0, 110.0)
		var z := (z0 + z1) * 0.5
		var dz := ModelosCristalis.destroco(r.randi() % 2)
		raiz.add_child(dz)
		var s := r.randf_range(1.6, 3.2)
		dz.scale = Vector3.ONE * s
		dz.rotation = Vector3(r.randf_range(-0.4, 0.4), r.randf() * TAU, r.randf_range(-0.5, 0.5))
		dz.position = Vector3(x, maxf(terreno.altura(x, z), NIVEL_LAGO) + s * 0.5, z)
	if fortaleza:
		_trecho_fortaleza(raiz, r, z0, z1, indice)
	# --- obstáculos no caminho
	if not trecho_livre_para_obstaculos(z0):
		return
	if r.randf() < (0.45 if not fortaleza else 0.3):
		_lanca_do_chao(raiz, r, Vector3(r.randf_range(-11.0, 11.0), 0.0, r.randf_range(z1, z0)))
	if r.randf() < 0.3:
		_cacho_flutuante(raiz, r, Vector3(r.randf_range(-12.0, 12.0), altura_trilho + r.randf_range(-5.0, 6.0), r.randf_range(z1, z0)))


## Fortaleza do Arquiteto: torres de metal escuro com veios de cristal,
## muralhas, arcos-portão por cima do vale e pontes de luz entre as torres.
func _trecho_fortaleza(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, indice: int) -> void:
	var mats := {"geo": _m["geo_arq"], "cristal": _m["colosso"], "luz": _m["luz_ouro"]}
	var z := (z0 + z1) * 0.5
	if indice % 2 == 0:
		var topos: Array = []
		for lado: float in [-1.0, 1.0]:
			var x := lado * r.randf_range(52.0, 95.0)
			var t := ModelosCristalis.pivo(raiz, Vector3(x, terreno.altura(x, z) - 2.0, z + r.randf_range(-12.0, 12.0)), "torre")
			ModelosCristalis.encaixar(t, "fort_torre", mats, true)
			var s := r.randf_range(0.9, 1.4)
			t.scale = Vector3.ONE * s
			t.rotation.y = r.randf() * TAU
			topos.append(t.position + Vector3(0, 48.0 * s, 0))
		if r.randf() < 0.7:
			ModelosCristalis.feixe_decorativo(raiz, topos[0], topos[1], 1.3, Color(1.0, 0.8, 0.5), 2.2, 0.4)
	# muralhas de blocos ao longo do vale
	for lado: float in [-1.0, 1.0]:
		for k in 2:
			var x := lado * r.randf_range(34.0, 48.0)
			var zz := lerpf(z0, z1, 0.25 + 0.5 * k)
			var b := ModelosCristalis.pivo(raiz, Vector3(x, terreno.altura(x, zz) - 3.0, zz), "bloco")
			ModelosCristalis.encaixar(b, "fort_bloco", mats)
			b.scale = Vector3.ONE * r.randf_range(0.8, 1.2)
			b.rotation.y = lado * PI * 0.5 + r.randf_range(-0.2, 0.2)
	# arco-portão sobre o caminho (a nave passa por baixo)
	if indice % 5 == 0:
		var a := ModelosCristalis.pivo(raiz, Vector3(0, minf(terreno.altura(-40.0, z), terreno.altura(40.0, z)) - 6.0, z), "arco")
		ModelosCristalis.encaixar(a, "fort_arco", mats, true)
		a.scale = Vector3.ONE * 1.55
	# anel orbital solto, girando lentamente acima do vale
	if indice % 7 == 3:
		var an := ModelosCristalis.pivo(raiz, Vector3(r.randf_range(-60.0, 60.0), altura_trilho + r.randf_range(55.0, 85.0), z), "anel")
		ModelosCristalis.encaixar(an, "fort_anel", {"geo": _m["geo_arq"], "cristal": _m["branco"], "luz": _m["luz_ciano"]})
		an.scale = Vector3.ONE * r.randf_range(1.0, 1.6)
		an.rotation = Vector3(r.randf_range(-0.6, 0.6), 0, r.randf_range(-0.6, 0.6))
		_aneis_cidadela.append([an, Vector3.UP, r.randf_range(0.1, 0.3)])


## Lança de cristal que brota do chão e invade o caminho (indestrutível na
## base, mas a ponta quebra e vale pontos).
func _lanca_do_chao(raiz: Node3D, r: RandomNumberGenerator, p: Vector3) -> void:
	var chao := maxf(terreno.altura(p.x, p.z), NIVEL_LAGO - 3.0)
	var topo := altura_trilho + r.randf_range(-4.0, 7.0)
	var h := topo - chao
	if h < 6.0:
		return
	var vis := MeshInstance3D.new()
	vis.mesh = ModelosCristalis.malha("cristal_v%d__cristal" % (r.randi() % VARIANTES_CRISTAL))
	vis.material_override = _m["violeta" if r.randf() < 0.6 else "rosa"]
	var larg := r.randf_range(4.5, 7.0)
	var inc := r.randf_range(-0.18, 0.18)
	vis.scale = Vector3(larg, h, larg)
	vis.rotation = Vector3(0, r.randf() * TAU, inc)
	var formas: Array = []
	var dir := Vector3(-sin(inc), cos(inc), 0.0)
	for k in 5:
		var t := (k + 0.5) / 5.0
		formas.append(Obstaculo.esfera(larg * 0.32 * (1.15 - t * 0.7), dir * h * t))
	var o := criar_obstaculo(Vector3(p.x, chao, p.z), vis, formas, raiz, 14.0, 22.0)
	o.pontos = 160


## Cacho de cristais flutuando no caminho (quebra com tiros).
func _cacho_flutuante(raiz: Node3D, r: RandomNumberGenerator, p: Vector3) -> void:
	var vis := Node3D.new()
	var m := MeshInstance3D.new()
	m.mesh = ModelosCristalis.malha("aglomerado_v%d__cristal" % (r.randi() % 4))
	m.material_override = _m["ciano" if r.randf() < 0.5 else "violeta"]
	var s := r.randf_range(3.5, 5.5)
	m.scale = Vector3.ONE * s
	m.position = Vector3(0, -s * 0.4, 0)
	vis.add_child(m)
	var m2 := MeshInstance3D.new()
	m2.mesh = m.mesh
	m2.material_override = m.material_override
	m2.scale = Vector3.ONE * s * 0.85
	m2.rotation = Vector3(PI, 0.7, 0)
	m2.position = Vector3(0, -s * 0.3, 0)
	vis.add_child(m2)
	var o := criar_obstaculo(p, vis, [Obstaculo.esfera(s * 0.6)], raiz, 6.0, 16.0)
	o.rotacao = Vector3(r.randf_range(-0.4, 0.4), r.randf_range(-0.8, 0.8), 0)
	o.pontos = 180

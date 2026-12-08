class_name FaseRotaPrisma
extends FaseEspaco
## =============================================================================
##  FENDA PRISMÁTICA — rota Arenária → Cristalis
##
##  Uma rachadura no espaço onde a luz se parte em mil cores: paredes de
##  prismas hexagonais gigantes, feixes coloridos cruzando o caminho (alguns
##  são inofensivos; os perigosos piscam um aviso antes de disparar), poeira
##  iridescente e destroços cristalizados. Olhos de cristal gigantes — as
##  janelas por onde os Imperadores Supremos vigiam Ártemis — se abrem nas
##  paredes da fenda, seguem a nave e varrem o caminho com raios.
##  Ao fundo, a frota da TEG cruza a fenda lutando contra a Armada Suprema.
##  Chefe: a HIDRA DE CRISTAL (três cabeças, corpo de geodo).
##
##  Modelos, materiais e chefe: scripts/modelos_cristalis.gd
## =============================================================================

const COR_PERIGO_FEIXE := Color(1.0, 0.35, 0.55)
const CORES_DECOR := [Color(0.55, 0.8, 1.0), Color(1.0, 0.6, 0.9), Color(0.75, 0.6, 1.0), Color(1.0, 0.9, 0.6)]

var _ceu_fenda: ShaderMaterial
var _batalha: ModelosCristalis.Batalha
var _mp := {}


func _tipos_para_aquecer() -> Array:
	return ["prisma", "eco", "cristal", "caca", "drone", "sentinela"]


func _som_ambiente() -> String:
	return "nebulosa"


# -----------------------------------------------------------------------------
#  Ambiente
# -----------------------------------------------------------------------------
func _configurar_ambiente() -> void:
	super()
	tema = "espaco"
	# céu: a fenda luminosa, nebulosas violeta/ciano e a espiral da Galáxia X
	_ceu_fenda = ModelosCristalis.material_shader("ceu_fenda", {"fenda": 1.0, "brilho_galaxia": 1.1})
	var ceu := Sky.new()
	ceu.sky_material = _ceu_fenda
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	ambiente.sky = ceu
	ambiente.ambient_light_color = Color(0.3, 0.24, 0.5)
	ambiente.ambient_light_energy = 0.55
	ambiente.glow_intensity = 1.2
	ambiente.glow_bloom = 0.12
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.2, 0.12, 0.38)
	ambiente.fog_density = 0.0011
	ambiente.fog_sky_affect = 0.0
	ambiente.adjustment_enabled = true
	ambiente.adjustment_saturation = 1.15
	sol.light_color = Color(0.9, 0.85, 1.0)
	sol.light_energy = 1.6
	_mat_velocidade.set_shader_parameter("cor", Color(0.8, 0.7, 1.0))
	# poeira iridescente (a luz se partindo no ar)
	# (um só sistema de partículas além da poeira da FaseEspaco: desempenho)
	var poeira_cor := Efeitos.ambiente_particulas(Color(1.0, 0.6, 0.95, 0.6), int(260 * Game.densidade()) + 60, Vector3(50, 34, 100), 0.09, Vector3(0.2, 0.05, 0))
	poeira_cor.position = Vector3(0, 0, -60)
	trilho.add_child(poeira_cor)
	for n in ["violeta", "ciano", "rosa", "branco", "colosso", "rocha_clara", "inimigo"]:
		_mp[n] = ModelosCristalis.mat(n)
	# a guerra atravessa a fenda junto com você
	_batalha = ModelosCristalis.Batalha.new()
	_batalha.fase = self
	_batalha.espaco = true
	_batalha.ceu = _ceu_fenda
	_batalha.intensidade = 0.3
	add_child(_batalha)


func _physics_process(delta: float) -> void:
	super(delta)
	if _batalha:
		var p := clampf(distancia / comprimento, 0.0, 1.0)
		var alvo := lerpf(0.3, 0.75, p)
		if estado == "chefe":
			alvo = 0.9
		_batalha.intensidade = move_toward(_batalha.intensidade, alvo, delta * 0.2)


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	_texto(60.0, "Fenda Prismática: a luz se parte em mil cores", UI.COR_PRIMARIA)
	_onda(140.0, "eco", "v", 5)
	_onda(260.0, "caca", "escolta", 3)
	_ev(360.0, _feixes.bind(1))
	_onda(450.0, "prisma", "aleatorio", 3)
	_aneis_ev(560.0, 5)
	_ev(640.0, _vigia.bind(1.0, 14.0, 2))
	_ev(660.0, _fala.bind("DRA. LIRA SOREN — CIÊNCIA DA TEG", "{NOME}, esses olhos não são enfeite. São janelas: os Imperadores Supremos vigiam Ártemis através da fenda. Se um deles se abrir, saia da mira — eles varrem o caminho com luz."))
	_onda(800.0, "drone", "circulo", 6)
	_onda(920.0, "cristal", "aleatorio", 3)
	_ev(1000.0, _feixes.bind(2))
	_onda(1100.0, "caca", "escolta", 4)
	_onda(1250.0, "eco", "cruzar", 5, {"lado": -1.0})
	_item_ev(1350.0, "laser", 0.0, 0.0)
	_onda(1450.0, "prisma", "v", 3)
	_ev(1550.0, _fala.bind("ALMIRANTE VEGA — NAVE-HOSPITAL ESPERANÇA", "Tenente {NOME}, a frota está atravessando a fenda logo atrás de você. A Armada Suprema montou uma linha de cruzadores do outro lado. Abra caminho — nós seguramos o céu."))
	_ev(1650.0, _feixes.bind(3))
	_onda(1760.0, "sentinela", "escolta", 3)
	_ev(1900.0, _vigia.bind(-1.0, 16.0, 3))
	_onda(1980.0, "eco", "circulo", 6)
	_onda(2200.0, "caca", "cruzar", 4, {"lado": 1.0})
	_onda(2350.0, "cristal", "aleatorio", 3)
	_onda(2420.0, "prisma", "aleatorio", 2)
	_ev(2520.0, _feixes.bind(2))
	_onda(2650.0, "eco", "circulo", 8)
	_item_ev(2800.0, "escudo", 0.0, 2.0)
	_onda(2900.0, "drone", "v", 7)
	_ev(3000.0, _vigia.bind(1.0, 15.0, 3))
	_ev(3020.0, _vigia.bind(-1.0, 15.0, 2))
	_onda(3250.0, "prisma", "aleatorio", 4)
	_ev(3400.0, _feixes.bind(3))
	_onda(3550.0, "caca", "escolta", 5, {"duracao": 11.0})
	_onda(3700.0, "eco", "linha", 7)
	_item_ev(3850.0, "bomba", 0.0, 0.0)
	_onda(3950.0, "cristal", "aleatorio", 4)
	_onda(4060.0, "eco", "v", 7)


func _fala(titulo: String, texto: String) -> void:
	if estado != "jogando":
		return
	Game.sfx.tocar("alerta", -12.0, 0.0)
	hud.transmissao(Game.txt(titulo), Game.txt(texto), 12.0)


## Feixes prismáticos perigosos: piscam finos (aviso) e depois disparam,
## atravessando o caminho num ponto fixo à frente da nave.
func _feixes(n: int) -> void:
	if estado != "jogando":
		return
	hud.aviso_curto("FEIXES PRISMÁTICOS!", UI.COR_PERIGO)
	Game.sfx.tocar("alerta", -8.0, 0.0)
	for i in n:
		var z := trilho.position.z - 150.0 - i * 55.0
		var y := rng.randf_range(limite_y_min + 2.0, limite_y_max - 2.0)
		var incl := rng.randf_range(-0.35, 0.35)
		var cor: Color = [COR_PERIGO_FEIXE, Color(0.5, 0.85, 1.0), Color(1.0, 0.85, 0.4)][i % 3]
		var p0 := Vector3(-260.0, y - 260.0 * incl, z)
		var p1 := Vector3(260.0, y + 260.0 * incl, z)
		# um a cada dois é vertical: força a desviar para os lados
		if i % 2 == 1:
			var x := rng.randf_range(-limite_x + 3.0, limite_x - 3.0)
			p0 = Vector3(x - 260.0 * incl, -260.0, z)
			p1 = Vector3(x + 260.0 * incl, 260.0, z)
		ModelosCristalis.feixe_fixo(self, p0, p1, cor, 1.6 + i * 0.4, 2.6, 2.6)


## Um olho de cristal se abre na parede da fenda, segue a nave e varre o
## caminho com raios. lado: -1 esquerda, 1 direita.
func _vigia(lado: float, duracao: float, varreduras: int) -> void:
	if estado != "jogando":
		return
	var v := ModelosCristalis.vigia()
	add_child(v)
	v.scale = Vector3.ONE * 1.8
	v.position = Vector3(lado * rng.randf_range(62.0, 78.0), rng.randf_range(55.0, 70.0), trilho.position.z - 480.0)
	# o olho olha para -Z; vira para a nave e inclina para dentro da fenda
	v.rotation = Vector3(-0.1, PI - lado * 0.14, 0.0)
	v.alvo = jogador
	seguir_trilho(v, -480.0)
	v.abrir()
	hud.aviso_curto("UM OLHO SE ABRE NA FENDA...", Color(1.0, 0.7, 0.35))
	Game.sfx.tocar("alerta", -6.0, 0.0)
	for k in varreduras:
		get_tree().create_timer(3.0 + k * 3.6, false).timeout.connect(_varrer.bind(v, k))
	get_tree().create_timer(duracao, false).timeout.connect(func() -> void:
		if is_instance_valid(v):
			v.fechar()
			get_tree().create_timer(2.5, false).timeout.connect(v.queue_free))


func _varrer(alvo_v: Variant, k: int) -> void:
	if not is_instance_valid(alvo_v) or estado != "jogando":
		return
	var v := alvo_v as ModelosCristalis.VisVigia
	var s := 1.0 if k % 2 == 0 else -1.0
	var y := rng.randf_range(-4.0, 4.0)
	var f := ModelosCristalis.feixe_varredura(self, v.iris, Vector3(-16.0 * s, y + 5.0, -18.0), Vector3(16.0 * s, y - 5.0, -18.0), Color(1.0, 0.6, 0.3), 2.4, 2.8)
	f.comprimento = 1100.0


# -----------------------------------------------------------------------------
#  Chefe
# -----------------------------------------------------------------------------
func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "hidra_cristal"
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


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	# --- paredes de prismas hexagonais gigantes (a "garganta" da fenda)
	var grupos := {}
	var qtd := int(9 * dens) + 4
	for i in qtd:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var vertical := r.randf() < 0.72
		var pos: Vector3
		var eixo: Vector3
		if vertical:
			# colunas nas laterais da fenda, quase de pé
			pos = Vector3(lado * r.randf_range(75.0, 230.0), r.randf_range(-70.0, 70.0), r.randf_range(z1, z0))
			eixo = Vector3(lado * r.randf_range(0.0, 0.25), 1.0, r.randf_range(-0.25, 0.25)).normalized()
		else:
			# vigas bem acima ou abaixo do caminho
			pos = Vector3(r.randf_range(-120.0, 120.0), lado * r.randf_range(120.0, 200.0), r.randf_range(z1, z0))
			eixo = Vector3(1.0, r.randf_range(-0.15, 0.15), r.randf_range(-0.35, 0.35)).normalized()
		var larg := r.randf_range(12.0, 34.0)
		var comp := r.randf_range(180.0, 380.0)
		var b := Modelos.basis_y(eixo) * Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(larg, comp, larg))
		var v := r.randi() % 3
		var m: String = ["violeta", "ciano", "branco", "rosa", "violeta"][r.randi() % 5]
		var chave := "%d|%s" % [v, m]
		if not grupos.has(chave):
			grupos[chave] = []
		(grupos[chave] as Array).append(Transform3D(b, pos))
	for chave: String in grupos:
		var partes := chave.split("|")
		var mm := multimesh(raiz, ModelosCristalis.malha("parede_v%s__cristal" % partes[0]), _mp[partes[1]], grupos[chave])
		mm.visibility_range_end = 1600.0
	# --- cristais soltos flutuando (longe do caminho)
	var soltos := {}
	for i in int(9 * dens) + 3:
		var x := r.randf_range(-170.0, 170.0)
		var y := r.randf_range(-110.0, 110.0)
		if absf(x) < 45.0 and absf(y) < 35.0:
			x += signf(x + 0.01) * 60.0
		var s := r.randf_range(2.0, 9.0)
		var v := r.randi() % 6
		if not soltos.has(v):
			soltos[v] = []
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)) * Basis.from_scale(Vector3(s, s * r.randf_range(2.0, 3.6), s))
		(soltos[v] as Array).append(Transform3D(b, Vector3(x, y, r.randf_range(z1, z0))))
	for v: int in soltos:
		multimesh(raiz, ModelosCristalis.malha("cristal_v%d__cristal" % v), _mp["ciano" if v % 2 == 0 else "rosa"], soltos[v])
	# --- feixes decorativos (inofensivos) entre as paredes: a luz se partindo
	if indice % 3 == 0:
		for i in 1:  # um feixe por trecho, no máximo
			var z := r.randf_range(z1, z0)
			var lado := -1.0 if r.randf() < 0.5 else 1.0
			var a := Vector3(lado * r.randf_range(70.0, 140.0), r.randf_range(-120.0, 120.0), z)
			var b := Vector3(-lado * r.randf_range(70.0, 160.0), r.randf_range(-120.0, 120.0), z - r.randf_range(40.0, 260.0))
			# mantém o feixe longe do caminho (passa acima ou abaixo)
			var meio_y := (a.y + b.y) * 0.5
			if absf(meio_y) < 40.0:
				a.y += signf(meio_y + 0.01) * 60.0
				b.y += signf(meio_y + 0.01) * 60.0
			ModelosCristalis.feixe_decorativo(raiz, a, b, r.randf_range(1.5, 5.0), CORES_DECOR[r.randi() % CORES_DECOR.size()], 1.8, 1.0)
	# --- destroços cristalizados à deriva
	if indice % 5 == 2:
		var dz := ModelosCristalis.destroco(r.randi() % 2)
		raiz.add_child(dz)
		dz.scale = Vector3.ONE * r.randf_range(2.0, 4.0)
		dz.rotation = Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		dz.position = Vector3(lado * r.randf_range(40.0, 110.0), r.randf_range(-50.0, 50.0), (z0 + z1) * 0.5)
	# --- ilha de rocha cristalizada à deriva
	if indice % 9 == 5:
		var ilha := ModelosCristalis.pivo(raiz, Vector3((-1.0 if r.randf() < 0.5 else 1.0) * r.randf_range(80.0, 150.0), r.randf_range(-60.0, 60.0), (z0 + z1) * 0.5), "ilha")
		ModelosCristalis.encaixar(ilha, "ilha_v%d" % (r.randi() % 2), {"rocha": _mp["rocha_clara"], "cristal": _mp["violeta"]})
		ilha.scale = Vector3.ONE * r.randf_range(3.0, 5.0)
		ilha.rotation = Vector3(r.randf_range(-0.6, 0.6), r.randf() * TAU, r.randf_range(-0.6, 0.6))
	# --- obstáculos no caminho: estilhaços de prisma girando
	if not trecho_livre_para_obstaculos(z0):
		return
	if r.randf() < 0.45:
		for i in r.randi_range(1, 3):
			var pos := Vector3(r.randf_range(-limite_x - 2.0, limite_x + 2.0), r.randf_range(limite_y_min - 1.0, limite_y_max + 1.0), r.randf_range(z1, z0))
			_estilhaco(raiz, r, pos)


## Estilhaço de prisma no caminho (quebra com tiros).
func _estilhaco(raiz: Node3D, r: RandomNumberGenerator, pos: Vector3) -> void:
	var vis := Node3D.new()
	var s := r.randf_range(2.2, 4.5)
	for k in 3:
		var m := MeshInstance3D.new()
		m.mesh = ModelosCristalis.malha("cristal_v%d__cristal" % r.randi_range(0, 5))
		m.material_override = _mp["violeta" if k != 1 else "ciano"]
		m.scale = Vector3(s, s * r.randf_range(2.2, 3.2), s) * (1.0 if k == 0 else 0.6)
		m.rotation = Vector3(r.randf_range(-1.2, 1.2), r.randf() * TAU, r.randf_range(-1.2, 1.2)) if k > 0 else Vector3(0, 0, PI * 0.5)
		m.position = Vector3(s * 1.4, 0, 0) if k == 0 else Vector3.ZERO
		vis.add_child(m)
	var vida := 5.0 if s < 3.4 else 10.0
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(s * 0.95)], raiz, vida, 14.0 + s * 3.0)
	o.rotacao = Vector3(r.randf_range(-0.9, 0.9), r.randf_range(-0.9, 0.9), r.randf_range(-0.6, 0.6))
	o.pontos = 60 if s < 3.4 else 160

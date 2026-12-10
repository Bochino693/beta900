class_name FaseOceano
extends FaseBase
## =============================================================================
##  NERÍDIA — o Planeta do Mar.
##  A fase começa no RASO (recife colorido, superfície e raios de sol à vista)
##  e logo chega à BORDA DO TALUDE: o leito despenca em paredões e degraus e a
##  nave mergulha no MAR ABERTO, sem fundo à vista — só azul profundo, neve
##  marinha, silhuetas de colunas e arcos surgindo da névoa e a fauna gigante
##  passando ao fundo (baleias ciborgues, tubarões, mantas, águas-vivas,
##  lulas colossais e a serpente do abismo). Mais dois mergulhos levam às
##  RUÍNAS DE TALASSOR e à CAPITAL SUBMERSA, onde o imperador-titã espera.
##  Missão: estourar as bolhas-prisão e libertar o povo Nerídio.
##  Chefe: TALASSOR, O REI DOS MARES.
##
##  Profundidade: o trilho desce em três mergulhos (y_trilho(d)); tudo o que
##  surge à frente (ondas, cápsulas, itens, anéis, minas) nasce na altura que
##  o trilho terá quando a nave chegar lá. A luz, a névoa (com névoa de altura
##  no abismo), o céu e o sol escurecem com a profundidade.
##  Os seres grandes são SEMPRE de fundo: nunca cruzam a rota da nave (ficam a
##  40 m ou mais para o lado, ou passam bem por baixo).
##  Incursão livre (Modo Aventura, exploracao): a pista não acaba; no fim de
##  cada volta o leito sobe em degraus do abismo até um novo recife raso e o
##  trilho sobe junto, de modo que a linha do tempo repetida (recife, talude,
##  mar aberto, ruínas, capital) volta a fazer sentido a cada volta.
## =============================================================================

const SUPERFICIE := 58.0
## Leito do recife raso (bem abaixo da área de voo).
const LEITO_BASE := -30.0
const LEITO_FOSSA := 50.0
## Borda do talude (onde a plataforma despenca) e profundidade do abismo.
const TALUDE_D := 880.0
const ABISMO := 430.0
## Mergulhos do trilho: [d_início, d_fim, y_início, y_fim].
const MERGULHOS := [[840.0, 1080.0, 24.0, -36.0], [2180.0, 2400.0, -36.0, -86.0], [3280.0, 3520.0, -86.0, -146.0]]
## Incursão livre: subida do trilho no fim de cada volta [começa, termina]
## (metros antes do fim da volta). O leito sobe junto (LeitoMar.SUBIDA_*).
const SUBIDA_INI := 640.0
const SUBIDA_FIM := 60.0
const CORES_CORAL := [
	Color(1.0, 0.35, 0.45), Color(1.0, 0.55, 0.2), Color(0.75, 0.3, 1.0),
	Color(1.0, 0.85, 0.25), Color(0.25, 0.9, 0.85), Color(1.0, 0.45, 0.75),
]
## Ambiente por profundidade (u = 0 no raso, 1 no abismo da capital).
const CHAVES_U := [0.0, 0.35, 0.65, 1.0]
const NEVOA_COR := [Color(0.035, 0.2, 0.27), Color(0.012, 0.08, 0.14), Color(0.005, 0.036, 0.075), Color(0.002, 0.014, 0.032)]
const NEVOA_DENS := [0.0042, 0.0049, 0.0056, 0.0062]
const NEVOA_ALT := [0.0, 0.010, 0.013, 0.015]
const SOL_ENERGIA := [1.3, 0.8, 0.45, 0.24]
const SOL_COR := [Color(0.55, 0.85, 1.0), Color(0.38, 0.68, 1.0), Color(0.28, 0.55, 0.95), Color(0.22, 0.45, 0.9)]
const AMB_COR := [Color(0.22, 0.5, 0.6), Color(0.1, 0.24, 0.36), Color(0.06, 0.15, 0.26), Color(0.05, 0.11, 0.2)]
const AMB_ENERGIA := [0.75, 0.6, 0.5, 0.45]
const CEU_TOPO := [Color(0.07, 0.32, 0.42), Color(0.02, 0.12, 0.2), Color(0.008, 0.05, 0.1), Color(0.003, 0.02, 0.045)]
const CEU_MEIO := [Color(0.01, 0.1, 0.17), Color(0.005, 0.05, 0.09), Color(0.002, 0.025, 0.05), Color(0.001, 0.01, 0.024)]
const VOL_EMISSAO := [Color(0.0, 0.03, 0.05), Color(0.0, 0.014, 0.026), Color(0.0, 0.007, 0.014), Color(0.0, 0.004, 0.009)]
const BRILHO := [1.0, 1.1, 1.2, 1.3]
## Distâncias mínimas dos seres de fundo à rota: [para o lado, por baixo].
const AFASTAMENTO := {
	"baleia": [48.0, 42.0], "manta": [42.0, 38.0], "lula": [72.0, 62.0], "serpente": [90.0, 60.0],
	"tubarao": [32.0, 28.0], "tubarao_c": [32.0, 28.0], "agua_viva": [36.0, 34.0], "agua_viva2": [36.0, 34.0], "cardume": [26.0, 22.0],
}

var _mat_alga: ShaderMaterial
var _mat_coral: ShaderMaterial
var _mat_rocha: ShaderMaterial
var _mat_raio: ShaderMaterial
var _mat_raio_fundo: ShaderMaterial
var _mat_bolhas: ShaderMaterial
var _mat_anemona: ShaderMaterial
var _malha_ramo: CylinderMesh
## Cenário esculpido do pacote do mar (ModelosMar); sem ele, o antigo.
var _hd := false
var _hd_rocha: ShaderMaterial
var _hd_coral: ShaderMaterial
var _hd_anemona: ShaderMaterial
var _hd_alga: ShaderMaterial
## Fauna e ruínas esculpidas (mar_fauna.glb).
var _fauna := false
var _t_mar := 0.0
var _ceu_mat: ShaderMaterial
var _u_ceu := -1.0
var _picada := 0.0
var _clarear := 0.0
var _superficie: MeshInstance3D
var _mat_superficie: ShaderMaterial
var _leito: LeitoMar
## Seres de fundo vivos (cada um um Dictionary) e reserva para reaproveitar.
var _seres: Array = []
var _reserva: Dictionary = {}
var _t_proximo_ser := 1.5
var _rng_fauna := RandomNumberGenerator.new()
## Correntes de bolhas ativas: {x, z, raio, forca}
var _correntes: Array = []
## Último canto de baleia / rugido de lula (para não amontoar os sons).
var _t_canto := -100.0
## Densidade atual da névoa própria dos seres (ModelosMar.nevoa_seres).
var _dens_ser := -1.0
var _t_rugido := -100.0
## Comprimento de uma volta na incursão livre (0 = fase normal, com chefe).
## Estático para y_trilho()/zona() continuarem funções puras de d.
static var _volta := 0.0
## Avisos de obstáculos especiais: [d_alvo, msg, cor]
var _avisos: Array = []
var _ultimo_aviso := -100.0


func _tipos_para_aquecer() -> Array:
	return ["peixe", "agua_viva", "mina", "tubarao", "torre_coral", "sentinela"]


# -----------------------------------------------------------------------------
#  Perfil de profundidade
# -----------------------------------------------------------------------------
## Distância dentro da volta (na fase normal, a própria d).
static func d_volta(d: float) -> float:
	return fposmod(d, _volta) if _volta > 0.0 else d


## Altura do trilho na distância d (os três mergulhos suaves e, na incursão
## livre, a subida de volta ao raso no fim de cada volta).
static func y_trilho(d: float) -> float:
	var dl := d_volta(d)
	var y := 24.0
	for m in MERGULHOS:
		var a: float = m[0]
		var b: float = m[1]
		if dl <= a:
			break
		if dl < b:
			var t := (dl - a) / (b - a)
			y = lerpf(float(m[2]), float(m[3]), t * t * (3.0 - 2.0 * t))
			break
		y = float(m[3])
	if _volta > 0.0:
		y += (24.0 - float(MERGULHOS[MERGULHOS.size() - 1][3])) * smoothstep(_volta - SUBIDA_INI, _volta - SUBIDA_FIM, dl)
	return y


static func em_mergulho(d: float, folga: float = 0.0) -> bool:
	var dl := d_volta(d)
	for m in MERGULHOS:
		if dl > float(m[0]) - folga and dl < float(m[1]) + folga:
			return true
	return _volta > 0.0 and dl > _volta - SUBIDA_INI - folga


## 0 recife raso, 1 talude, 2 mar aberto, 3 ruínas de Talassor, 4 capital.
## (Na incursão livre, o fim da volta é a subida: talude e depois recife.)
static func zona(d_: float) -> int:
	var d := d_volta(d_)
	if _volta > 0.0:
		if d > _volta - 240.0:
			return 0
		if d > _volta - 420.0:
			return 1
	if d < TALUDE_D - 40.0:
		return 0
	if d < 1120.0:
		return 1
	if d < 2400.0:
		return 2
	if d < 3400.0:
		return 3
	return 4


func _u_profundidade() -> float:
	return clampf((24.0 - altura_trilho) / 170.0, 0.0, 1.0)


func _amostra(vals: Array, u: float) -> Variant:
	for i in 3:
		var a: float = CHAVES_U[i]
		var b: float = CHAVES_U[i + 1]
		if u <= b or i == 2:
			var t := clampf((u - a) / (b - a), 0.0, 1.0)
			return lerp(vals[i], vals[i + 1], t * t * (3.0 - 2.0 * t))
	return vals[3]


## Rochas esculpidas de fundo (rotas.glb), com fallback para mar.glb / procedurais.
func _malha_rocha(v: int, hd: bool) -> Mesh:
	var m := ModelosRotas.malha_rocha_mar(v)
	if m:
		return m
	return ModelosMar.malha_rocha(v) if hd else Modelos.malha_rocha(v)


# -----------------------------------------------------------------------------
#  Ambiente
# -----------------------------------------------------------------------------
## Incursão livre do Modo Aventura? (lido sem depender da versão do FaseBase)
func _explorando() -> bool:
	var v: Variant = get("exploracao")
	return v is bool and v


func _configurar_ambiente() -> void:
	tema = "oceano"
	# incursão livre: a volta tem o comprimento da fase (o FaseBase só troca
	# comprimento por "sem fim" depois de montar o ambiente e os eventos)
	_volta = comprimento if _explorando() and comprimento < 1.0e8 else 0.0
	altura_trilho = y_trilho(distancia)
	_rng_fauna.seed = hash("fauna_neridia") ^ int(distancia)
	# esculpe o Talassor agora (tela ainda preta) para ele surgir sem engasgo
	Modelos.preparar_rei_mar()
	# céu "submarino" (gradiente da superfície ao abismo); muda com a profundidade
	var ceu := Sky.new()
	_ceu_mat = Shaders.material("ceu_submarino", {
		"cor_topo": CEU_TOPO[0], "cor_meio": CEU_MEIO[0],
		"cor_fundo": Color(0.0, 0.01, 0.03), "dir_luz": Vector3(0.25, 1.0, -0.4),
	})
	ceu.sky_material = _ceu_mat
	ceu.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ambiente.ambient_light_energy = 0.75
	ambiente.ambient_light_sky_contribution = 0.55
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# água: névoa azul-esverdeada; no fundo, névoa de altura (o abismo some)
	ambiente.fog_enabled = true
	ambiente.fog_light_energy = 1.0
	ambiente.fog_sky_affect = 0.55
	ambiente.volumetric_fog_density = 0.011
	ambiente.volumetric_fog_albedo = Color(0.35, 0.75, 0.85)
	ambiente.volumetric_fog_anisotropy = 0.55
	ambiente.volumetric_fog_length = 140.0
	ambiente.volumetric_fog_detail_spread = 1.5
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.adjustment_enabled = true
	ambiente.adjustment_saturation = 1.12
	ambiente.adjustment_contrast = 1.06
	# luz do sol filtrada pela água
	sol.rotation_degrees = Vector3(-62, 18, 0)
	sol.light_volumetric_fog_energy = 1.6
	sol.shadow_blur = 1.5
	_aplicar_profundidade(true)
	# chão: recife raso que despenca no talude (abismo de ~430 m)
	_leito = LeitoMar.new()
	_leito.configurar_mar(
		{"t_base": LEITO_BASE, "t_amp": 1.3, "t_canyon_ini": 52.0, "t_canyon_fim": 135.0,
		"t_canyon_alt": 125.0, "t_vale": 8.0, "t_meandro": 26.0, "t_fundo": LEITO_FOSSA},
		{"cor_baixa": Color(0.62, 0.58, 0.45), "cor_media": Color(0.42, 0.42, 0.36),
		"cor_alta": Color(0.25, 0.3, 0.3), "cor_rocha": Color(0.2, 0.22, 0.24),
		"caustica": 1.1, "cor_caustica": Color(0.45, 0.85, 1.0), "rugosidade": 0.92}, TALUDE_D, ABISMO, _volta)
	terreno = _leito
	terreno.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(terreno)
	# superfície vista de baixo (janela de Snell, ondas) no começo raso
	_criar_superficie()
	# neve marinha em duas camadas (perto e longe: paralaxe) e bolhas
	var neve := Efeitos.ambiente_particulas(Color(0.7, 0.9, 1.0, 0.55), 900, Vector3(40, 22, 70), 0.22, Vector3(0, -0.15, 0))
	neve.position = Vector3(0, 0, -50)
	trilho.add_child(neve)
	var neve_longe := Efeitos.ambiente_particulas(Color(0.55, 0.8, 0.95, 0.35), 420, Vector3(150, 70, 160), 0.55, Vector3(0, -0.25, 0))
	neve_longe.position = Vector3(0, -10, -190)
	trilho.add_child(neve_longe)
	var bolhas := Efeitos.ambiente_particulas(Color(0.8, 0.95, 1.0, 0.5), 120, Vector3(35, 18, 60), 0.35, Vector3(0, 2.2, 0))
	bolhas.position = Vector3(0, -6, -45)
	trilho.add_child(bolhas)
	# materiais do cenário
	_mat_alga = Shaders.material("alga", {"cor_base": Color(0.04, 0.16, 0.06), "cor_ponta": Color(0.35, 0.62, 0.2), "forca": 1.6})
	_mat_coral = Shaders.material("coral", {"brilho": 0.55})
	_mat_rocha = Shaders.material("rocha", {"cor_a": Color(0.38, 0.4, 0.38), "cor_b": Color(0.13, 0.15, 0.16),
		"musgo": 0.75, "cor_musgo": Color(0.12, 0.36, 0.3), "escala": 0.35})
	_mat_raio = Shaders.material("raio_luz", {"cor": Color(0.45, 0.85, 1.0), "intensidade": 0.32})
	_mat_raio_fundo = Shaders.material("raio_luz", {"cor": Color(0.35, 0.7, 1.0), "intensidade": 0.13})
	_mat_bolhas = Shaders.material("raio_luz", {"cor": Color(0.75, 0.95, 1.0), "intensidade": 0.22})
	_mat_anemona = Shaders.material("bioluminescente", {"cor": Color(0.2, 0.6, 1.0), "cor_brilho": Color(0.3, 1.0, 0.9), "pulso_vel": 1.6})
	_hd = ModelosMar.disponivel()
	if _hd:
		_hd_rocha = ModelosMar.mat_rocha(1.0, 0.6)
		_hd_coral = ModelosMar.mat_coral(Color.WHITE, 0.35)
		_hd_anemona = ModelosMar.mat_anemona(Color(0.35, 0.8, 1.0), 0.8)
		_hd_alga = ModelosMar.mat_alga(1.2)
	_fauna = ModelosMar.fauna_disponivel()
	if _fauna:
		_aquecer_fauna()
	_malha_ramo = CylinderMesh.new()
	_malha_ramo.top_radius = 0.18
	_malha_ramo.bottom_radius = 0.5
	_malha_ramo.height = 1.0
	_malha_ramo.radial_segments = 6
	_malha_ramo.rings = 1


## Névoa, céu, sol e luz ambiente de acordo com a profundidade do trilho.
func _aplicar_profundidade(forcar: bool = false) -> void:
	var u := _u_profundidade()
	var c := _clarear
	var cor_n: Color = _amostra(NEVOA_COR, u)
	ambiente.fog_light_color = cor_n.lerp(cor_n * 1.8 + Color(0.0, 0.02, 0.04), c * 0.5)
	ambiente.fog_density = float(_amostra(NEVOA_DENS, u)) * lerpf(1.0, 0.62, c)
	ambiente.fog_height = altura_trilho - 24.0
	ambiente.fog_height_density = float(_amostra(NEVOA_ALT, u)) * lerpf(1.0, 0.35, c)
	ambiente.volumetric_fog_emission = _amostra(VOL_EMISSAO, u)
	# a névoa volumétrica é densa no raso (raios de sol) e abre no mar aberto,
	# para as silhuetas dos seres de fundo lerem a 100–150 m
	ambiente.volumetric_fog_density = lerpf(lerpf(0.011, 0.0068, smoothstep(0.05, 0.35, u)), 0.0065, c)
	sol.light_energy = maxf(float(_amostra(SOL_ENERGIA, u)), 0.85 * c)
	sol.light_color = _amostra(SOL_COR, u)
	ambiente.ambient_light_color = _amostra(AMB_COR, u)
	ambiente.ambient_light_energy = float(_amostra(AMB_ENERGIA, u)) + 0.3 * c
	ambiente.glow_intensity = _amostra(BRILHO, u)
	# seres de fundo: névoa própria ~2/3 da efetiva da cena (silhuetas legíveis
	# a 100–200 m); acompanha a profundidade e a volumétrica ligada ou não
	var dens_cena := ambiente.fog_density + (ambiente.volumetric_fog_density * 0.85 if ambiente.volumetric_fog_enabled else 0.0)
	var ds := dens_cena * 0.68
	if forcar or absf(ds - _dens_ser) > 0.00015:
		_dens_ser = ds
		ModelosMar.nevoa_seres(ds)
	# o céu (e o reflexo dele) só é refeito quando a cor muda de verdade
	if forcar or absf(u - _u_ceu) > 0.015:
		_u_ceu = u
		_ceu_mat.set_shader_parameter("cor_topo", _amostra(CEU_TOPO, u))
		_ceu_mat.set_shader_parameter("cor_meio", _amostra(CEU_MEIO, u))
		_ceu_mat.set_shader_parameter("cor_fundo", Color(0.0, 0.01, 0.03).lerp(Color(0.0, 0.003, 0.01), u))
	if _mat_superficie:
		_mat_superficie.set_shader_parameter("forca", clampf(1.0 - u * 2.4, 0.0, 1.0))


func _criar_superficie() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1400)
	_superficie = MeshInstance3D.new()
	_superficie.name = "SuperficieMar"
	_superficie.mesh = pm
	var sh := Shader.new()
	sh.code = SUPERFICIE_GLSL
	_mat_superficie = ShaderMaterial.new()
	_mat_superficie.shader = sh
	_mat_superficie.set_shader_parameter("dir_sol", Vector3(0.25, 1.0, -0.4).normalized())
	_superficie.material_override = _mat_superficie
	_superficie.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_superficie.position = Vector3(0, SUPERFICIE, -distancia - 300.0)
	add_child(_superficie)
	seguir_trilho(_superficie, -300.0)


# -----------------------------------------------------------------------------
#  Linha do tempo da fase (distâncias em metros)
#  Mergulhos: 840–1080, 2180–2400 e 3280–3520 (só anéis, escoltas e
#  investidas por ali; o que é parado nasce na altura certa do trilho).
# -----------------------------------------------------------------------------
func _criar_eventos() -> void:
	if Game.args.has("teste_baleia"):  # testes: baleias passando ao lado (fundo)
		_ev(distancia + 60.0, _soltar_baleias.bind(1.0, true))
	if Game.args.has("teste_fauna"):  # testes: --teste_fauna=lula|serpente|manta|...
		_ev(distancia + 60.0, _teste_fauna.bind(str(Game.args["teste_fauna"])))
	if Game.args.has("teste_cena"):  # testes: --teste_cena=lula_baleia|naufragio|serpente
		_ev(distancia + 60.0, _teste_cena.bind(str(Game.args["teste_cena"])))
	if Game.args.has("so_fauna"):  # capturas de vitrine: só a fauna, sem inimigos
		return
	# --- recife raso
	_texto(60.0, "Atravesse o recife de Nerídia!", UI.COR_PRIMARIA)
	_onda(140.0, "peixe", "v", 5)
	_ev(250.0, _soltar_baleias.bind(-1.0, false))
	_onda(300.0, "peixe", "linha", 6, {"y": 2.0})
	_aneis_ev(420.0, 5)
	_texto(470.0, "Bolhas-prisão! Atire para libertar os Nerídios", UI.COR_SUCESSO)
	_capsula_ev(500.0, 5.0, 2.0)
	_onda(520.0, "peixe", "coluna", 5, {"x": -6.0})
	_onda(600.0, "peixe", "coluna", 5, {"x": 6.0})
	_onda(630.0, "torre_coral", "torres", 4)
	_capsula_ev(660.0, -7.0, -2.0)
	_onda(700.0, "mina", "minas", 9)
	# --- talude: o leito despenca e a nave mergulha no mar aberto
	_texto(770.0, "A borda do talude... o abismo começa aqui!", Color(0.6, 0.85, 1.0))
	_aneis_ev(800.0, 7)
	_ev(820.0, _cena_talude)
	_onda(860.0, "agua_viva", "aleatorio", 3)
	_item_ev(900.0, "laser", 0.0, 1.0)
	_onda(940.0, "tubarao", "kamikaze", 2)
	_texto(1090.0, "Mar aberto: nenhum fundo à vista", UI.COR_PRIMARIA)
	# --- mar aberto
	_onda(1100.0, "peixe", "circulo", 7)
	_texto(1180.0, "Tubarões-robô à frente!", UI.COR_PERIGO)
	_onda(1240.0, "tubarao", "kamikaze", 3)
	_capsula_ev(1300.0, 0.0, 4.0)
	_onda(1340.0, "peixe", "v", 7, {"y": -2.0})
	_aneis_ev(1440.0, 6)
	_onda(1560.0, "sentinela", "escolta", 3)
	_ev(1620.0, _soltar_tubaroes.bind(8, true))
	_onda(1700.0, "mina", "minas", 12)
	_texto(1720.0, "SONAR: confronto colossal a estibordo", Color(1.0, 0.7, 0.4))
	_ev(1730.0, _cena_lula_baleia.bind(1.0))
	_item_ev(1780.0, "escudo", -4.0, 0.0)
	_capsula_ev(1810.0, 8.0, 0.0)
	_capsula_ev(1840.0, -8.0, 0.0)
	_onda(1850.0, "agua_viva", "aleatorio", 4)
	_onda(1900.0, "peixe", "cruzar", 5, {"lado": 1.0})
	_onda(1960.0, "peixe", "cruzar", 5, {"lado": -1.0})
	_ev(2000.0, _cena_serpente.bind(-1.0, "paralela", 1.3))
	_onda(2040.0, "tubarao", "kamikaze", 2)
	# --- segundo mergulho: ruínas de Talassor
	_texto(2120.0, "Mergulho! Siga os anéis até as ruínas", UI.COR_PRIMARIA)
	_aneis_ev(2150.0, 7)
	_onda(2230.0, "sentinela", "escolta", 3)
	_capsula_ev(2260.0, -3.0, 3.0)
	_texto(2420.0, "Ruínas de Talassor", Color(0.55, 1.0, 0.85))
	_onda(2440.0, "sentinela", "escolta", 4, {"duracao": 11.0})
	_item_ev(2480.0, "bomba", 3.0, 2.0)
	_onda(2560.0, "peixe", "linha", 7)
	_ev(2580.0, _cena_naufragio_lula.bind(-1.0))
	_onda(2640.0, "agua_viva", "circulo", 5)
	_capsula_ev(2700.0, 6.0, -3.0)
	_aneis_ev(2760.0, 6)
	_onda(2880.0, "tubarao", "kamikaze", 4)
	_ev(2940.0, _soltar_lula.bind(1.0))
	_onda(2980.0, "mina", "minas", 14)
	_onda(3040.0, "peixe", "v", 9)
	_item_ev(3060.0, "laser", 0.0, 0.0)
	# --- terceiro mergulho: o abismo e a capital submersa
	_texto(3150.0, "As águas ficam mais escuras... siga os anéis", Color(0.6, 0.8, 1.0))
	_aneis_ev(3240.0, 7)
	_onda(3300.0, "sentinela", "escolta", 4)
	_onda(3420.0, "agua_viva", "aleatorio", 5)
	_capsula_ev(3440.0, -6.0, 3.0)
	# chegada à capital: cartão grande, igual em todos os planetas
	_ev(3540.0, func(): hud.mostrar_titulo("CAPITAL — TALASSOR", "A cidade submersa do Rei dos Mares", 3.5))
	_onda(3560.0, "sentinela", "escolta", 3)
	_onda(3600.0, "tubarao", "kamikaze", 4)
	_ev(3640.0, _cena_serpente.bind(1.0, "paralela", 1.6))
	_item_ev(3700.0, "escudo", 0.0, 2.0)
	_capsula_ev(3740.0, 4.0, 4.0)
	_capsula_ev(3760.0, -4.0, -3.0)
	_onda(3780.0, "peixe", "circulo", 8)
	_onda(3900.0, "peixe", "cruzar", 6, {"lado": -1.0})
	_onda(3980.0, "mina", "minas", 10)
	if _volta <= 0.0:
		_texto(4060.0, "Algo colossal se move no abismo...", Color(0.6, 0.85, 1.0))
	else:
		_texto(3700.0, "Subindo do abismo: um novo recife à frente", Color(0.6, 0.85, 1.0))
	_ev(4070.0, _cena_serpente.bind(-1.0, "abaixo", 2.2))
	_item_ev(4150.0, "escudo", 0.0, 0.0)
	_item_ev(4180.0, "bomba", 4.0, 2.0)


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "rei_mar"
	# a água clareia e as luzes da capital acendem para revelar o titã
	create_tween().tween_property(self, "_clarear", 1.0, 5.0)
	return c


# -----------------------------------------------------------------------------
#  O que surge à frente nasce na altura que o trilho terá ao chegar lá
# -----------------------------------------------------------------------------
func _formacao(tipo: String, formacao: String, n: int, extra: Dictionary) -> void:
	var z := trilho.position.z - float(extra.get("dist", DIST_SURGIMENTO))
	match formacao:
		"minas":
			# campo de minas fundeadas: cada uma presa numa corrente que some no fundo
			for i in n:
				var zz := z - rng.randf_range(0.0, 170.0)
				var pos := Vector3(rng.randf_range(-limite_x - 2.0, limite_x + 2.0), y_trilho(-zz) + rng.randf_range(limite_y_min, limite_y_max), zz)
				var e := criar_inimigo(tipo, pos, "mina", {})
				_prender_corrente(e)
		"aleatorio":
			for i in n:
				var zz := z - i * 14.0
				var pos := Vector3(rng.randf_range(-limite_x, limite_x), y_trilho(-zz) + rng.randf_range(limite_y_min, limite_y_max), zz)
				criar_inimigo(tipo, pos, "", {})
		"torres", "escolta", "kamikaze":
			super(tipo, formacao, n, extra)
		_:
			var antes := altura_trilho
			altura_trilho = y_trilho(distancia + (140.0 if formacao == "cruzar" else 160.0))
			super(tipo, formacao, n, extra)
			altura_trilho = antes


func _prender_corrente(e: Inimigo) -> void:
	if not _fauna or e == null:
		return
	var malha_ := ModelosMar.corrente_mina(30.0)
	if malha_ == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = malha_
	mi.material_override = ModelosMar.mat_fauna("talassor")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, -0.8, 0)
	mi.visibility_range_end = 320.0
	e.add_child(mi)


func _criar_capsula(x: float, y: float) -> void:
	var antes := altura_trilho
	altura_trilho = y_trilho(distancia + 170.0)
	super(x, y)
	altura_trilho = antes


func _criar_item_a_frente(tipo: String, x: float, y: float) -> void:
	var antes := altura_trilho
	altura_trilho = y_trilho(distancia + 150.0)
	super(tipo, x, y)
	altura_trilho = antes


## Anéis em fila: cada um na altura do trilho onde está (nos mergulhos, a fila
## desenha a descida).
func _criar_aneis(n: int) -> void:
	var x := rng.randf_range(-8.0, 8.0)
	var y := rng.randf_range(-3.0, 4.0)
	for i in n:
		x = clampf(x + rng.randf_range(-5.0, 5.0), -limite_x + 2.0, limite_x - 2.0)
		y = clampf(y + rng.randf_range(-3.0, 3.0), limite_y_min + 2.0, limite_y_max - 2.0)
		var zz := trilho.position.z - 160.0 - i * 28.0
		criar_item("anel", Vector3(x, y_trilho(-zz) + y, zz))


# -----------------------------------------------------------------------------
#  Laço
# -----------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	super(delta)
	_t_mar += delta
	# o trilho segue o perfil de profundidade (a descida das nuvens/da
	# superfície, quando houver, cuida da altura até terminar)
	altura_trilho = y_trilho(distancia)
	if not em_descida():
		trilho.position.y = altura_trilho
	# nos mergulhos a câmera aponta o nariz para baixo, acompanhando a rampa
	var incl := (y_trilho(distancia + 40.0) - y_trilho(distancia - 10.0)) / 50.0
	_picada = lerpf(_picada, atan(-incl) * 0.8, 1.0 - exp(-2.5 * delta))
	if absf(_picada) > 0.002:
		camera.rotate_object_local(Vector3.RIGHT, -_picada)
	_aplicar_profundidade()
	# o leito some quando o talude fica para trás (economiza a placa de vídeo);
	# na incursão livre ele volta para a subida ao recife no fim da volta
	var dl := d_volta(distancia)
	terreno.visible = dl < TALUDE_D + 230.0 or (_volta > 0.0 and dl > _volta - 760.0)
	if _superficie:
		_superficie.visible = dl < 1500.0 or (_volta > 0.0 and dl > _volta - 300.0)
	if _sinal:
		_sinal.albedo_color = Color(1.0, 0.45, 0.2) * (0.5 + 2.2 * float(fmod(_t_mar, 1.1) < 0.28))
	_atualizar_correntes(delta)
	_atualizar_avisos()
	if _fauna:
		ModelosMar.cardumes_fugir_de(jogador.global_position)
		_atualizar_fauna(delta)


func _avisar_em(d_alvo: float, msg: String, cor: Color = UI.COR_PERIGO) -> void:
	_avisos.append([d_alvo, msg, cor])


func _atualizar_avisos() -> void:
	for i in range(_avisos.size() - 1, -1, -1):
		var a: Array = _avisos[i]
		if distancia >= float(a[0]) - 230.0:
			_avisos.remove_at(i)
			if estado == "jogando" and _tempo - _ultimo_aviso > 2.6 and distancia < float(a[0]):
				_ultimo_aviso = _tempo
				hud.aviso(str(a[1]), a[2], 2.2)
				Game.sfx.tocar("alerta", -12.0, 0.0)


func _atualizar_correntes(delta: float) -> void:
	if _correntes.is_empty():
		return
	var p := jogador.global_position
	for i in range(_correntes.size() - 1, -1, -1):
		var c: Dictionary = _correntes[i]
		var cz: float = c["z"]
		if cz > trilho.position.z + 30.0:
			_correntes.remove_at(i)
			continue
		var dx := absf(p.x - float(c["x"]))
		var dz := absf(p.z - cz)
		var r: float = c["raio"]
		if dx < r and dz < r and jogador.vivo:
			var k := (1.0 - dx / r) * (1.0 - dz / r)
			jogador.position.y = minf(jogador.position.y + float(c["forca"]) * k * delta, limite_y_max)
			tremer(0.12 * k)


# -----------------------------------------------------------------------------
#  Cenário procedural de cada trecho
# -----------------------------------------------------------------------------
func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	if _hd:
		_gerar_trecho_hd(raiz, z0, z1, indice)
		return
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var zm := (z0 + z1) * 0.5
	if zona(-zm) <= 1:
		var algas: Array = []
		for i in int(60 * dens):
			var x := r.randf_range(-130.0, 130.0)
			var z := r.randf_range(z1, z0)
			var chao := terreno.altura(x, z)
			if chao < LEITO_BASE - 70.0:
				continue
			var alta := r.randf_range(6.0, 24.0) * (1.4 if absf(x) > 30.0 else 0.8)
			var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(r.randf_range(7.0, 12.0), alta, r.randf_range(7.0, 12.0)))
			algas.append(Transform3D(b, Vector3(x, chao - 0.5, z)))
		if not algas.is_empty():
			multimesh(raiz, Modelos.malha_alga(), _mat_alga, algas)
		var rochas := {}
		for i in int(8 * dens) + 2:
			var lado := -1.0 if r.randf() < 0.5 else 1.0
			var x := lado * r.randf_range(24.0, 110.0)
			var z := r.randf_range(z1, z0)
			var chao := terreno.altura(x, z)
			if chao < LEITO_BASE - 70.0:
				continue
			var s := r.randf_range(3.0, 13.0)
			var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)).scaled(Vector3(s, s * 0.7, s))
			var v := r.randi() % 4
			if not rochas.has(v):
				rochas[v] = []
			(rochas[v] as Array).append(Transform3D(b, Vector3(x, chao + s * 0.2, z)))
		for v in rochas:
			multimesh(raiz, _malha_rocha(v, false), _mat_rocha, rochas[v], [], true)
	if not trecho_livre_para_obstaculos(z0) or em_mergulho(-zm, 20.0):
		return
	var sorteio := r.randf()
	if sorteio < 0.3:
		_pilar(raiz, r, r.randf_range(-13.0, 13.0), zm)
	elif sorteio < 0.4 and zona(-zm) == 0:
		_coral_gigante(raiz, r, r.randf_range(-12.0, 12.0), zm)


## Leito esculpido (MultiMesh) no raso + estruturas e obstáculos de cada zona.
func _gerar_trecho_hd(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var zm := (z0 + z1) * 0.5
	var dm := -zm
	var zn := zona(dm)
	if zn <= 1:
		_leito_raso(raiz, r, z0, z1, indice)
	if _fauna:
		_silhuetas(raiz, r, zm, zn)
	# raios de sol: fortes no raso, fracos e longos no mar aberto
	if d_volta(dm) < 2350.0 or zn <= 1:
		_raios(raiz, r, z0, z1, zn)
	# obstáculos (nunca no meio dos mergulhos)
	if not trecho_livre_para_obstaculos(z0) or em_mergulho(dm, 25.0):
		return
	var sorteio := r.randf()
	match zn:
		0, 1:
			if sorteio < 0.22:
				_pilar(raiz, r, r.randf_range(-13.0, 13.0), zm)
			elif sorteio < 0.34:
				_arco(raiz, r, zm)
			elif sorteio < 0.46:
				_coral_gigante(raiz, r, r.randf_range(-12.0, 12.0), zm)
			elif sorteio < 0.52:
				_pilar(raiz, r, -9.0, z0 - 12.0)
				_pilar(raiz, r, 9.0, z0 - 38.0)
		2:
			if sorteio < 0.2:
				_pilar(raiz, r, r.randf_range(-12.0, 12.0), zm)
			elif sorteio < 0.28:
				_pilar(raiz, r, -10.0, z0 - 10.0)
				_pilar(raiz, r, 10.0, z0 - 36.0)
			elif sorteio < 0.36:
				_arco(raiz, r, zm)
			elif sorteio < 0.43 and _fauna:
				_destrocos_suspensos(raiz, r, zm)
			elif sorteio < 0.5:
				_corrente_bolhas(raiz, r, zm)
			elif sorteio < 0.56 and _fauna:
				_cardume_denso(raiz, r, zm)
		3, 4:
			if not _fauna:
				if sorteio < 0.35:
					_pilar(raiz, r, r.randf_range(-12.0, 12.0), zm)
				return
			if sorteio < 0.2:
				_pilone(raiz, r, r.randf_range(-11.0, 11.0), zm)
			elif sorteio < 0.3:
				_anel_portal(raiz, r, zm)
			elif sorteio < 0.38:
				_cortina_cabos(raiz, r, zm)
			elif sorteio < 0.45:
				_pilar(raiz, r, r.randf_range(-12.0, 12.0), zm)
			elif sorteio < 0.5:
				_destrocos_suspensos(raiz, r, zm)
			elif sorteio < 0.55 and zn == 3:
				_corrente_bolhas(raiz, r, zm)


## Recife raso: algas gigantes, corais, rochas, anêmonas e naufrágios, só
## sobre a plataforma (nada flutua sobre o abismo do talude).
func _leito_raso(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, indice: int) -> void:
	var dens := Game.densidade()
	var zm := (z0 + z1) * 0.5
	var fundo := Terreno.perfil(zm)  # 0 = leito mais raso, 1 = fossa
	var limite := LEITO_BASE - LEITO_FOSSA - 25.0
	# --- florestas de algas gigantes (mais nos trechos rasos e junto aos paredões)
	var algas: Array = []
	for i in int(lerpf(46.0, 14.0, fundo) * dens):
		var x := r.randf_range(-150.0, 150.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		if chao < limite:
			continue
		var alta := r.randf_range(9.0, 26.0) * (1.35 if absf(x) > 45.0 else 0.9)
		var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * alta)
		algas.append(Transform3D(b, Vector3(x, chao - 0.3, z)))
	ModelosMar.multimesh(raiz, ModelosMar.malha("alga"), _hd_alga, algas, [], false)
	# --- recifes: corais em ramo, cérebro e leque, coloridos por instância
	var corais := {}
	var cores := {}
	for i in int(22 * dens):
		var cx := r.randf_range(-110.0, 110.0)
		var cz := r.randf_range(z1, z0)
		if terreno.altura(cx, cz) < limite:
			continue
		for k in r.randi_range(2, 5):
			var peca: String = ModelosMar.CORAIS[r.randi() % ModelosMar.CORAIS.size()]
			var sc := r.randf_range(1.2, 3.2)
			var px := cx + r.randf_range(-4.0, 4.0)
			var pz := cz + r.randf_range(-4.0, 4.0)
			var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * sc)
			if not corais.has(peca):
				corais[peca] = []
				cores[peca] = []
			(corais[peca] as Array).append(Transform3D(b, Vector3(px, terreno.altura(px, pz) - 0.15, pz)))
			(cores[peca] as Array).append(ModelosMar.CORES_CORAL[r.randi() % ModelosMar.CORES_CORAL.size()])
	for peca in corais:
		ModelosMar.multimesh(raiz, ModelosMar.malha(peca), _hd_coral, corais[peca], cores[peca], false)
	# --- rochas esculpidas: matacões, lajes, blocos e colunas partidas
	var rochas := {}
	for i in int(14 * dens) + 3:
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		var x := lado * r.randf_range(10.0, 140.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		if chao < limite:
			continue
		var sc := r.randf_range(2.5, 11.0)
		var v := r.randi() % 4
		var b := Basis(Vector3.UP, r.randf() * TAU).rotated(Vector3(1, 0, 0), r.randf_range(-0.15, 0.15)).scaled(Vector3.ONE * sc)
		if not rochas.has(v):
			rochas[v] = []
		(rochas[v] as Array).append(Transform3D(b, Vector3(x, chao + 0.6 * sc - 0.8, z)))
	for v in rochas:
		ModelosMar.multimesh(raiz, _malha_rocha(v, true), _hd_rocha, rochas[v], [], Game.sombras_ativas())
	# --- anêmonas bioluminescentes
	var anemonas: Array = []
	for i in int((6 + fundo * 9) * dens):
		var x := r.randf_range(-80.0, 80.0)
		var z := r.randf_range(z1, z0)
		var chao := terreno.altura(x, z)
		if chao < limite:
			continue
		var sc := r.randf_range(0.9, 2.4)
		anemonas.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(x, chao - 0.1, z)))
	ModelosMar.multimesh(raiz, ModelosMar.malha("anemona"), _hd_anemona, anemonas, [], false)
	# --- naufrágio deitado no leito (marco visual) a cada ~450 m
	if indice % 9 == 4:
		var lado := -1.0 if indice % 2 == 0 else 1.0
		var x := lado * r.randf_range(40.0, 60.0)
		if terreno.altura(x, zm) > limite:
			var nav := ModelosMar.naufragio()
			if nav:
				nav.position = Vector3(x, terreno.altura(x, zm) - 1.0, zm)
				nav.rotation = Vector3(deg_to_rad(r.randf_range(-4, 4)), deg_to_rad(r.randf_range(-50, 50)), deg_to_rad(lado * r.randf_range(6, 16)))
				raiz.add_child(nav)


## Feixes de luz que descem da superfície (no mar aberto, poucos e fracos).
func _raios(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, zn: int) -> void:
	var dm := -(z0 + z1) * 0.5
	var fundo := Terreno.perfil((z0 + z1) * 0.5)
	if zn == 0 and fundo > 0.35:
		return
	var n := 2 if zn <= 1 else (1 if r.randf() < 0.5 else 0)
	for i in n:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		var alto := 140.0 if zn <= 1 else 200.0
		qm.size = Vector2(r.randf_range(8.0, 16.0) * (1.0 if zn <= 1 else 1.8), alto)
		q.mesh = qm
		q.material_override = _mat_raio if zn <= 1 else _mat_raio_fundo
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var topo := SUPERFICIE if zn <= 1 else minf(SUPERFICIE, y_trilho(dm) + 110.0)
		q.position = Vector3(r.randf_range(-70.0, 70.0), topo - alto * 0.5 + 20.0, r.randf_range(z1, z0))
		q.rotation = Vector3(0, r.randf() * TAU, deg_to_rad(r.randf_range(-14.0, -6.0)))
		raiz.add_child(q)


## Silhuetas gigantes que surgem da névoa (sem colisão): colunas e paredões
## no mar aberto, pilones e anéis de Talassor nas ruínas e a capital no fim.
func _silhuetas(raiz: Node3D, r: RandomNumberGenerator, zm: float, zn: int) -> void:
	var y0 := y_trilho(-zm)
	match zn:
		1, 2:
			if r.randf() < (0.45 if zn == 2 else 0.3):
				var lado := -1.0 if r.randf() < 0.5 else 1.0
				for k in r.randi_range(1, 3):
					var p := ModelosMar.pilar(r.randi() % 2)
					if p == null:
						return
					var s := r.randf_range(2.6, 4.2)
					var alt := r.randf_range(150.0, 230.0)
					p.scale = Vector3(s, alt / 61.0, s)
					p.rotation.y = r.randf() * TAU
					p.position = Vector3(lado * r.randf_range(110.0, 240.0), y0 + r.randf_range(20.0, 70.0) - alt, zm + r.randf_range(-25.0, 25.0))
					_sem_sombra(p)
					raiz.add_child(p)
		3:
			if r.randf() < 0.5:
				var lado := -1.0 if r.randf() < 0.5 else 1.0
				var x := lado * r.randf_range(80.0, 200.0)
				if r.randf() < 0.7:
					_torre_talassor(raiz, r, Vector3(x, y0 - r.randf_range(10.0, 60.0), zm), r.randf_range(1.8, 3.0), false)
				else:
					var a := ModelosMar.arco_talassor()
					if a:
						a.scale = Vector3.ONE * r.randf_range(2.0, 3.0)
						a.rotation = Vector3(deg_to_rad(r.randf_range(-12, 12)), deg_to_rad(r.randf_range(-60, 60)), deg_to_rad(r.randf_range(-25, 25)))
						a.position = Vector3(x, y0 + r.randf_range(-30.0, 10.0), zm)
						raiz.add_child(a)
		4:
			# capital: um horizonte de torres acesas dos dois lados
			if r.randf() < 0.8:
				var lado := -1.0 if r.randf() < 0.5 else 1.0
				var x := lado * r.randf_range(90.0, 280.0)
				_torre_talassor(raiz, r, Vector3(x, y0 - r.randf_range(40.0, 110.0), zm + r.randf_range(-20.0, 20.0)), r.randf_range(3.2, 5.5), r.randf() < 0.5)
			if r.randf() < 0.25:
				var a := ModelosMar.arco_talassor()
				if a:
					a.scale = Vector3.ONE * r.randf_range(3.5, 5.0)
					a.rotation = Vector3(0, deg_to_rad(r.randf_range(-20, 20)), deg_to_rad(r.randf_range(-8, 8)))
					a.position = Vector3(r.randf_range(-40.0, 40.0), y0 + r.randf_range(-20.0, 0.0), zm)
					raiz.add_child(a)


## Pilone de Talassor sobre um espigão de rocha que sobe do abismo.
func _torre_talassor(pai: Node3D, r: RandomNumberGenerator, base: Vector3, s: float, inteira: bool) -> Node3D:
	var no := Node3D.new()
	no.position = base
	pai.add_child(no)
	var p := ModelosMar.pilone()
	if p:
		p.scale = Vector3.ONE * s
		p.rotation.y = r.randf() * TAU
		no.add_child(p)
		if inteira:
			# torre inteira da capital: um segundo pilone por cima, girado
			var p2 := ModelosMar.pilone()
			if p2 == null:
				return no
			p2.scale = Vector3(s * 0.8, s * 0.9, s * 0.8)
			p2.position.y = 36.0 * s
			p2.rotation.y = p.rotation.y + PI / 8.0
			no.add_child(p2)
	var rocha := ModelosMar.pilar(r.randi() % 2)
	if rocha:
		var sr := s * 1.9
		rocha.scale = Vector3(sr, sr * 1.3, sr)
		rocha.position.y = -61.0 * sr * 1.3 + 2.0
		_sem_sombra(rocha)
		no.add_child(rocha)
	return no


func _sem_sombra(n: Node) -> void:
	for mi in n.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# -----------------------------------------------------------------------------
#  Obstáculos
# -----------------------------------------------------------------------------
## Coluna de rocha do fundo (ou do abismo) até acima da área de voo.
func _pilar(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var yt := y_trilho(-z)
	var chao := terreno.altura(x, z) if zona(-z) <= 1 else yt - 150.0
	chao = maxf(chao, yt - 150.0)
	var topo := yt + limite_y_max + r.randf_range(4.0, 20.0)
	var alt := topo - chao
	var raio := r.randf_range(2.6, 4.2)
	if _hd:
		# coluna esculpida (base y = 0, altura ~61, raio 6 -> 3), esticada até o topo
		var p := ModelosMar.pilar(r.randi() % 2)
		if p:
			var vis := Node3D.new()
			var larg := raio / 3.2 * clampf(alt / 70.0, 1.0, 1.6)
			p.scale = Vector3(larg, alt / 61.0, larg)
			p.rotation.y = r.randf() * TAU
			vis.add_child(p)
			criar_obstaculo(Vector3(x, chao, z), vis, [Obstaculo.cilindro(larg * 2.9, alt, Vector3(0, alt * 0.5, 0))], raiz)
			return
	var vis := Node3D.new()
	var n := int(ceil(alt / (raio * 1.5)))
	var pedras := {}
	for i in n:
		var s := raio * r.randf_range(1.0, 1.35) * lerpf(1.35, 1.0, float(i) / maxf(1.0, n - 1.0))
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)).scaled(Vector3(s, alt / n * 0.75, s))
		var v := r.randi() % 4
		if not pedras.has(v):
			pedras[v] = []
		(pedras[v] as Array).append(Transform3D(b, Vector3(r.randf_range(-0.5, 0.5), (i + 0.5) * alt / n, r.randf_range(-0.5, 0.5))))
	for v in pedras:
		multimesh(vis, _malha_rocha(v, false), _mat_rocha, pedras[v], [], true)
	criar_obstaculo(Vector3(x, chao, z), vis, [Obstaculo.cilindro(raio * 0.95, alt, Vector3(0, alt * 0.5, 0))], raiz)


## Arco de pedra: passe por baixo. No mar aberto ele é gigante e as pernas
## somem no abismo.
func _arco(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var yt := y_trilho(-z)
	var y := yt + r.randf_range(-1.0, 4.0)
	var vao := r.randf_range(13.0, 18.0)
	if _hd:
		var arco := ModelosMar.arco()
		if arco:
			var chao := minf(terreno.altura(-30.0, z), terreno.altura(30.0, z)) if zona(-z) <= 1 else yt - r.randf_range(80.0, 130.0)
			chao = maxf(chao, yt - 130.0)
			var sc := maxf(1.0, (y + 4.0 - chao) / 30.0)
			var vis := Node3D.new()
			arco.scale = Vector3.ONE * sc
			_sem_sombra(arco)
			vis.add_child(arco)
			var cx := AABB()
			var primeiro := true
			for mi in arco.find_children("*", "MeshInstance3D", true, false):
				var bb := (mi as MeshInstance3D).get_aabb()
				cx = bb if primeiro else cx.merge(bb)
				primeiro = false
			var topo := cx.end.y * sc
			var base_viga := 30.0 * sc
			var esp := maxf(3.0, topo - base_viga)
			criar_obstaculo(Vector3(0, chao, z), vis, [Obstaculo.caixa(Vector3(cx.size.x * sc * 0.9, esp * 0.85, maxf(4.0, cx.size.z * sc * 0.6)), Vector3(0, base_viga + esp * 0.5, 0))], raiz)
			return
	_pilar(raiz, r, -vao - 3.0, z)
	_pilar(raiz, r, vao + 3.0, z)
	var vis := Node3D.new()
	var pedras := {}
	for i in 7:
		var t := float(i) / 6.0
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, 0)).scaled(Vector3(4.2, 3.0, 4.0))
		var v := r.randi() % 4
		if not pedras.has(v):
			pedras[v] = []
		(pedras[v] as Array).append(Transform3D(b, Vector3(lerpf(-vao - 2.0, vao + 2.0, t), sin(t * PI) * 2.5, 0)))
	for v in pedras:
		multimesh(vis, _malha_rocha(v, false), _mat_rocha, pedras[v], [], true)
	criar_obstaculo(Vector3(0, y + 6.5, z), vis, [Obstaculo.caixa(Vector3(vao * 2.0 + 8.0, 5.0, 6.0), Vector3(0, 1.0, 0))], raiz)


## Coral gigante destrutível que cresce até a área de voo (vale pontos).
func _coral_gigante(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var chao := terreno.altura(x, z)
	var yt := y_trilho(-z)
	if yt - chao > 60.0:
		_pilar(raiz, r, x, z)
		return
	if _hd:
		var alt_hd := yt + r.randf_range(-2.0, 5.0) - chao
		var vis_hd := Node3D.new()
		var tronco := ModelosMar.pilar(r.randi() % 2)
		if tronco:
			tronco.scale = Vector3(0.55, alt_hd / 61.0, 0.55)
			vis_hd.add_child(tronco)
		var cor_c: Color = ModelosMar.CORES_CORAL[r.randi() % ModelosMar.CORES_CORAL.size()]
		var por_peca := {}
		for i in 9:
			var peca: String = ModelosMar.CORAIS[r.randi() % ModelosMar.CORAIS.size()]
			var d := Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized() * r.randf_range(0.5, 2.5)
			var sc := r.randf_range(2.2, 3.6)
			if not por_peca.has(peca):
				por_peca[peca] = []
			(por_peca[peca] as Array).append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(d.x, alt_hd * r.randf_range(0.55, 0.95), d.z)))
		for peca in por_peca:
			ModelosMar.multimesh(vis_hd, ModelosMar.malha(peca), _hd_coral, por_peca[peca], [cor_c, cor_c * 0.85, cor_c * 1.1], false)
		var o_hd := criar_obstaculo(Vector3(x, chao, z), vis_hd, [Obstaculo.cilindro(3.0, alt_hd, Vector3(0, alt_hd * 0.5, 0)), Obstaculo.esfera(5.5, Vector3(0, alt_hd * 0.8, 0))], raiz, 9.0, 18.0)
		o_hd.pontos = 150
		return
	var alt := yt + r.randf_range(-2.0, 5.0) - chao
	var cor: Color = CORES_CORAL[r.randi() % CORES_CORAL.size()]
	var vis := Node3D.new()
	var m := Modelos.mat(cor * 0.8, 0.0, 0.55, cor, 0.6)
	Modelos.parte(vis, _malha_ramo, m, Vector3(0, alt * 0.5, 0), Vector3.ZERO, Vector3(3.5, alt, 3.5))
	for i in 7:
		var d := Vector3(r.randf_range(-1, 1), r.randf_range(0.3, 1.0), r.randf_range(-1, 1)).normalized()
		var y := alt * r.randf_range(0.45, 0.95)
		var l := r.randf_range(4.0, 8.0)
		Modelos.parte_dir(vis, _malha_ramo, m, Vector3(0, y, 0) + d * l * 0.5, d, Vector3(1.6, l, 1.6))
	var o := criar_obstaculo(Vector3(x, chao, z), vis, [Obstaculo.cilindro(3.0, alt, Vector3(0, alt * 0.5, 0)), Obstaculo.esfera(5.5, Vector3(0, alt * 0.8, 0))], raiz, 9.0, 18.0)
	o.pontos = 150


## Pilone partido de Talassor no caminho, erguido sobre um espigão do abismo.
func _pilone(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var yt := y_trilho(-z)
	var s := r.randf_range(1.0, 1.3)
	var topo := yt + limite_y_max + r.randf_range(3.0, 12.0)
	var base := topo - 38.0 * s
	var vis := Node3D.new()
	var no := _torre_talassor(vis, r, Vector3.ZERO, s, false)
	no.position = Vector3.ZERO
	criar_obstaculo(Vector3(x, base, z), vis, [Obstaculo.cilindro(5.3 * s * 0.85, 38.0 * s + 120.0, Vector3(0, 38.0 * s * 0.5 - 60.0, 0))], raiz)


## Anel-portal de Talassor atravessando a rota: passe por dentro do anel.
func _anel_portal(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var a := ModelosMar.arco_talassor()
	if a == null:
		return
	var yt := y_trilho(-z)
	var s := r.randf_range(0.95, 1.1)
	var cx := r.randf_range(-6.0, 6.0)
	var vis := Node3D.new()
	a.scale = Vector3.ONE * s
	vis.add_child(a)
	var formas: Array = []
	# o anel (raio 20) vira uma corrente de caixas ao longo do arco
	for k in 16:
		var ang := deg_to_rad(lerpf(-112.0, 106.0, float(k) / 15.0))
		var d := Vector3(sin(ang), cos(ang), 0.0)
		var b := Basis(Vector3(cos(ang), -sin(ang), 0.0), d, Vector3.BACK)
		formas.append(Obstaculo.caixa(Vector3(5.2, 3.0, 3.2) * s, d * 20.0 * s, b))
	criar_obstaculo(Vector3(cx, yt + 1.0, z), vis, formas, raiz)
	_avisar_em(-z, "PORTAL DE TALASSOR — passe por dentro do anel", Color(0.55, 1.0, 0.85))


## Cortina de cabos de ancoragem pendurados atravessando a rota, com vãos.
func _cortina_cabos(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var cabo := ModelosMar.malha_fauna("cabo_pesado")
	if cabo == null:
		return
	var yt := y_trilho(-z)
	var vis := Node3D.new()
	var xs: Array = []
	var x := -limite_x - 4.0 + r.randf_range(0.0, 3.0)
	while x < limite_x + 4.0:
		xs.append(x)
		x += r.randf_range(7.0, 10.0)
	var segs: Array = []
	var formas: Array = []
	for cx in xs:
		var inclina := r.randf_range(-0.05, 0.05)
		for k in 14:
			var y := -60.0 + k * 10.0
			segs.append(Transform3D(Basis(Vector3.BACK, inclina), Vector3(float(cx) - y * inclina, y, 0.0)))
		formas.append(Obstaculo.cilindro(0.85, 140.0, Vector3(float(cx), 10.0, 0)))
	var mm := ModelosMar.multimesh(vis, cabo, ModelosMar.mat_fauna("talassor"), segs, [], false)
	if mm:
		mm.visibility_range_end = 420.0
	# sinalizadores piscando em cada cabo, na altura da rota
	for cx in xs:
		vis.add_child(_sinalizador(Vector3(float(cx), r.randf_range(-3.0, 3.0), 0.0)))
	criar_obstaculo(Vector3(0, yt, z), vis, formas, raiz)
	_avisar_em(-z, "CABOS DE ANCORAGEM À FRENTE", UI.COR_PERIGO)


## Brilho piscante (sinalizador de perigo dos cabos e destroços).
func _sinalizador(pos: Vector3) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2.6, 2.6)
	q.mesh = qm
	q.material_override = _mat_sinal()
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = pos
	return q


var _sinal: StandardMaterial3D
func _mat_sinal() -> StandardMaterial3D:
	if _sinal == null:
		_sinal = StandardMaterial3D.new()
		_sinal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_sinal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_sinal.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_sinal.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_sinal.albedo_texture = Efeitos.textura_suave()
		_sinal.albedo_color = Color(1.0, 0.45, 0.2, 1.0) * 2.2
		_sinal.disable_receive_shadows = true
	return _sinal


## Naufrágio pendurado por cabos no meio da água, invadindo metade da rota.
func _destrocos_suspensos(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var nav := ModelosMar.naufragio()
	var cabo := ModelosMar.malha_fauna("cabo_pesado")
	if nav == null or cabo == null:
		return
	var yt := y_trilho(-z)
	var lado := -1.0 if r.randf() < 0.5 else 1.0
	var s := 0.8
	var vis := Node3D.new()
	nav.scale = Vector3.ONE * s
	nav.rotation = Vector3(deg_to_rad(r.randf_range(-8, 8)), PI * 0.5, deg_to_rad(r.randf_range(-10, 10)))
	_sem_sombra(nav)
	vis.add_child(nav)
	# cabos de cima (sobem para a escuridão) e de baixo (âncoras no abismo)
	var segs: Array = []
	var formas: Array = [Obstaculo.caixa(Vector3(40.0 * s, 6.0 * s, 20.0 * s), Vector3(0, 3.5 * s, 0))]
	for px in [-14.0, -2.0, 10.0]:
		for k in 7:
			segs.append(Transform3D(Basis.IDENTITY, Vector3(px * s, 6.0 * s + k * 10.0, r.randf_range(-3.0, 3.0))))
		formas.append(Obstaculo.cilindro(0.9, 70.0, Vector3(px * s, 6.0 * s + 35.0, 0)))
		for k in 5:
			segs.append(Transform3D(Basis.IDENTITY, Vector3(px * s * 1.1, -10.0 - k * 10.0, 0.0)))
	ModelosMar.multimesh(vis, cabo, ModelosMar.mat_fauna("talassor"), segs, [], false)
	vis.add_child(_sinalizador(Vector3(-lado * 20.0 * s, 7.0 * s, 0.0)))
	criar_obstaculo(Vector3(lado * 24.0, yt + r.randf_range(-3.0, 1.0), z), vis, formas, raiz)
	_avisar_em(-z, "DESTROÇOS SUSPENSOS À FRENTE", UI.COR_PERIGO)


## Corrente de bolhas subindo do abismo: empurra a nave para cima.
func _corrente_bolhas(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var yt := y_trilho(-z)
	var x := r.randf_range(-9.0, 9.0)
	var col := Efeitos.ambiente_particulas(Color(0.8, 0.95, 1.0, 0.6), 260, Vector3(5.5, 40, 5.5), 0.5, Vector3(0, 7.0, 0))
	col.position = Vector3(x, yt - 10.0, z)
	raiz.add_child(col)
	for k in 2:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(12.0, 110.0)
		q.mesh = qm
		q.material_override = _mat_bolhas
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.position = Vector3(x, yt + 5.0, z)
		q.rotation.y = PI * 0.5 * k + 0.4
		raiz.add_child(q)
	_correntes.append({"x": x, "z": z, "raio": 7.5, "forca": 13.0})
	_avisar_em(-z, "CORRENTE DE BOLHAS — ela empurra a nave para cima!", Color(0.6, 0.9, 1.0))


## Cardume denso girando em bola bem na rota: tira a visão (sem dano).
func _cardume_denso(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var peixe := ModelosMar.malha_fauna("peixe_cardume")
	if peixe == null:
		return
	var n := int(520 * Game.densidade())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = peixe
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		var sentido := 1.0 if r.randf() < 0.85 else -1.0
		mm.set_instance_custom_data(i, Color(r.randf_range(3.0, 15.0), r.randf() * TAU, sentido * r.randf_range(0.5, 1.1), r.randf_range(-7.0, 7.0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = ModelosMar.mat_cardume(Color(0.12, 0.2, 0.26), Color(0.72, 0.8, 0.84), true, 1.15)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-28, -18, -28), Vector3(56, 36, 56))
	mi.position = Vector3(r.randf_range(-5.0, 5.0), y_trilho(-z), z)
	raiz.add_child(mi)
	_avisar_em(-z, "CARDUME DENSO — visibilidade baixa", Color(0.6, 0.9, 1.0))


# -----------------------------------------------------------------------------
#  VIDA AO FUNDO: baleias ciborgues, tubarões, mantas, águas-vivas, lulas
#  colossais e a serpente do abismo. Sempre algo vivo à vista (~5–7 s), em
#  reserva (sem recriar nós), LOD escolhido pela distância de passagem e
#  nunca sobre a rota da nave.
# -----------------------------------------------------------------------------
const TIPOS_FAUNA := ["baleia", "tubarao", "tubarao_c", "manta", "agua_viva", "agua_viva2", "lula", "serpente"]


## Monta um de cada (cheio e leve) atrás do fade: assa as peles com ossos e
## compila os shaders antes do jogo começar.
func _aquecer_fauna() -> void:
	var x := -40.0
	var lista: Array = []
	# quantos de cada já ficam prontos na reserva (cheio, leve)
	var quantos := {"baleia": [3, 3], "tubarao": [4, 4], "tubarao_c": [4, 4], "manta": [2, 2],
		"agua_viva": [2, 4], "agua_viva2": [2, 3], "lula": [1, 2], "serpente": [1, 1]}
	for t in TIPOS_FAUNA:
		for lod in [false, true]:
			var q: Array = quantos.get(t, [1, 1])
			for k in int(q[1 if lod else 0]):
				var n := _obter(str(t), bool(lod))
				if n:
					n.position = Vector3(x + k * 3.0, altura_trilho - 6.0 - k * 2.0, -distancia - 70.0 - k * 4.0)
					lista.append(n)
			x += 14.0
	var cardume := _novo_cardume(40, Color(0.2, 0.3, 0.36), Color(0.8, 0.84, 0.86))
	if cardume:
		add_child(cardume)
		cardume.position = Vector3(0, altura_trilho - 4.0, -distancia - 50.0)
		lista.append(cardume)
	get_tree().create_timer(0.4).timeout.connect(_guardar_aquecidos.bind(lista))


func _guardar_aquecidos(lista: Array) -> void:
	for n in lista:
		if is_instance_valid(n):
			if (n as Node).has_meta("chave"):
				_guardar(n)
			else:
				(n as Node).queue_free()


func _obter(tipo: String, lod: bool) -> Node3D:
	var chave := tipo + ("_l" if lod else "")
	var lista: Array = _reserva.get(chave, [])
	if not lista.is_empty():
		var r: Node3D = lista.pop_back()
		r.visible = true
		r.set_meta("na_reserva", false)
		return r
	var n: Node3D = null
	match tipo:
		"baleia":
			n = ModelosMar.baleia_ciborgue(lod)
		"tubarao":
			n = ModelosMar.tubarao_fundo(false, lod)
		"tubarao_c":
			n = ModelosMar.tubarao_fundo(true, lod)
		"manta":
			n = ModelosMar.manta(lod)
		"agua_viva":
			n = ModelosMar.agua_viva_gigante(lod)
		"agua_viva2":
			n = ModelosMar.agua_viva_gigante(lod, Color(0.75, 0.3, 0.62), Color(1.0, 0.5, 0.82))
		"lula":
			n = ModelosMar.lula(lod)
		"serpente":
			n = ModelosMar.serpente(lod)
	if n == null:
		return null
	n.set_meta("chave", chave)
	var malhas: Array = []
	for mi in n.find_children("*", "GeometryInstance3D", true, false):
		malhas.append(mi)
	n.set_meta("malhas", malhas)
	add_child(n)
	return n


func _devolver(n: Node3D) -> void:
	n.set_meta("na_reserva", true)
	n.visible = false
	n.position = Vector3(0, -3000, 0)
	var chave := str(n.get_meta("chave"))
	if not _reserva.has(chave):
		_reserva[chave] = []
	(_reserva[chave] as Array).append(n)


func _revelar_ser(n: Node3D, k: float) -> void:
	for mi in n.get_meta("malhas", []):
		if is_instance_valid(mi):
			(mi as GeometryInstance3D).set_instance_shader_parameter("revelar", k)


func _contar(tipo: String) -> int:
	var c := 0
	for s in _seres:
		if str((s as Dictionary)["tipo"]) == tipo:
			c += 1
	return c


## Põe um ser em cena. x, z no mundo; dy em relação ao trilho no z dele (o
## ser acompanha os mergulhos do perfil); vel em m/s (y muda o dy).
## cruza = atravessa a rota de lado (então passa por baixo, bem fundo).
func _soltar(tipo: String, x: float, dy: float, z: float, vel: Vector3, esc: float, cruza: bool = false, lod: int = -1) -> Dictionary:
	var af: Array = AFASTAMENTO.get(tipo, [40.0, 36.0])
	var lat: float = float(af[0]) * (0.75 + 0.25 * esc)
	var baixo: float = float(af[1]) * (0.75 + 0.25 * esc)
	if cruza or absf(x) < lat:
		dy = minf(dy, -baixo)
	dy = minf(dy, 22.0)
	# no raso (e no talude), nada atravessa o leito
	if zona(-z) <= 1:
		dy = maxf(dy, terreno.altura(x, z) + 12.0 * esc - y_trilho(-z))
		if dy > -baixo and absf(x) < lat:
			x = signf(x if x != 0.0 else 1.0) * lat
	var perto := Vector2(x, dy).length()
	var leve := perto > (110.0 if tipo != "baleia" else 90.0) if lod < 0 else lod == 1
	var n := _obter(tipo, leve)
	if n == null:
		return {}
	var s := {"tipo": tipo, "no": n, "x": x, "z": z, "dy": dy, "vel": vel, "esc": esc, "t": 0.0,
		"fase": _rng_fauna.randf() * 10.0, "vida": 70.0, "lat": lat, "baixo": baixo, "canto": false,
		"dir": vel.normalized() if vel.length() > 0.01 else Vector3.FORWARD}
	n.scale = Vector3.ONE * esc
	n.position = Vector3(x, y_trilho(-z) + dy, z)
	n.basis = Basis.looking_at(s["dir"], Vector3.UP).scaled(Vector3.ONE * esc)
	_revelar_ser(n, 0.0)
	_seres.append(s)
	return s


func _atualizar_fauna(delta: float) -> void:
	# um ser novo a cada ~5–7 s (sem o chefe na tela)
	if estado == "jogando":
		_t_proximo_ser -= delta
		if _t_proximo_ser <= 0.0:
			_t_proximo_ser = _rng_fauna.randf_range(4.5, 7.0)
			_ser_ambiente()
	var zt := trilho.position.z
	for i in range(_seres.size() - 1, -1, -1):
		var s: Dictionary = _seres[i]
		var n: Node3D = s["no"]
		if not is_instance_valid(n):
			_seres.remove_at(i)
			continue
		var t: float = s["t"] + delta
		s["t"] = t
		var vel: Vector3 = s["vel"]
		var tipo: String = s["tipo"]
		var ritmo := 1.0
		if tipo == "lula":
			# jato: o manto contrai e a lula dispara; depois plana
			var jato := maxf(0.0, sin((t + float(s["fase"])) * 0.55 * TAU))
			ritmo = 0.45 + jato * 1.3
			var manto := n.get_node_or_null("manto") as Node3D
			if manto:
				manto.scale = Vector3(1.0 - jato * 0.07, 1.0 - jato * 0.07, 1.0 + jato * 0.03)
		s["x"] = float(s["x"]) + vel.x * delta * ritmo
		s["z"] = float(s["z"]) + vel.z * delta * ritmo
		s["dy"] = float(s["dy"]) + vel.y * delta * ritmo
		var x: float = s["x"]
		var z: float = s["z"]
		# nunca sobre a rota: perto da nave, o ser afunda para longe dela
		if absf(x) < float(s["lat"]) and absf(z - zt) < 160.0 and float(s["dy"]) > -float(s["baixo"]):
			s["dy"] = move_toward(float(s["dy"]), -float(s["baixo"]), 10.0 * delta)
		var antes := n.position
		var novo := Vector3(x, y_trilho(-z) + float(s["dy"]), z)
		var preso := bool(s.get("preso", false))
		if not preso:
			n.position = novo
		var mov := novo - antes
		if not preso:
			if tipo.begins_with("agua_viva"):
				var balanco := Basis(Vector3.RIGHT, sin(t * 0.4 + float(s["fase"])) * 0.12)
				n.basis = (Basis(Vector3.UP, t * 0.06 + float(s["fase"])) * balanco).scaled(Vector3.ONE * float(s["esc"]))
			else:
				if mov.length() > 0.001:
					var d: Vector3 = (s["dir"] as Vector3).lerp(mov.normalized(), 1.0 - exp(-1.5 * delta)).normalized()
					s["dir"] = d
					if absf(d.dot(Vector3.UP)) < 0.97:
						s["base"] = Basis.looking_at(d, Vector3.UP).scaled(Vector3.ONE * float(s["esc"]))
				if s.has("base"):
					n.basis = s["base"]
		_animar_ser(s, n, t)
		# surge do escuro e some no fim da vida
		var vida: float = s["vida"]
		var rev := clampf(t / 2.2, 0.0, 1.0) * clampf((vida - t) / 2.0, 0.0, 1.0)
		_revelar_ser(n, rev)
		for extra in s.get("extras", []):
			if is_instance_valid(extra):
				_revelar_ser(extra, rev)
		# sons de fundo quando o ser se aproxima (baixos e espaçados)
		if not bool(s["canto"]) and absf(z - zt) < 150.0:
			s["canto"] = true
			_som_de_fundo(s, Vector2(x, float(s["dy"])).length())
		if bool(s.get("fim", false)):
			_seres.remove_at(i)
		elif z > zt + 70.0 or t > vida or absf(x) > 520.0:
			_encerrar_ser(s)
			_seres.remove_at(i)


## Canto grave da baleia ciborgue (de vez em quando: um por grupo) e rugido
## da lula colossal (o confronto com a baleia, o naufrágio, a lula a jato).
func _som_de_fundo(s: Dictionary, dist: float) -> void:
	var longe := clampf((dist - 40.0) / 160.0, 0.0, 1.0)
	var tipo := str(s["tipo"])
	var com_lula := s.has("lula_presa")
	if tipo == "baleia" and _t_mar - _t_canto > 9.0:
		_t_canto = _t_mar
		Game.sfx.tocar("canto_baleia", lerpf(-12.0, -18.0, longe), 0.12)
	if (tipo == "lula" or com_lula) and _t_mar - _t_rugido > 12.0:
		_t_rugido = _t_mar
		Game.sfx.tocar("rugido", lerpf(-13.0, -19.0, longe), 0.1)
		# no confronto, a baleia ainda geme de novo logo depois
		if tipo == "baleia":
			get_tree().create_timer(2.6).timeout.connect(func() -> void:
				if is_inside_tree():
					Game.sfx.tocar("canto_baleia", lerpf(-13.0, -18.0, longe), 0.16))


func _encerrar_ser(s: Dictionary) -> void:
	s["fim"] = true
	# a lula agarrada (na baleia ou no naufrágio) volta para a reserva antes
	if s.has("lula_presa"):
		var sl: Dictionary = s["lula_presa"]
		if not bool(sl.get("fim", false)):
			sl["fim"] = true
			_guardar(sl["no"])
	for extra in s.get("extras", []):
		if is_instance_valid(extra):
			if (extra as Node).has_meta("chave"):
				_guardar(extra)
			else:
				(extra as Node).queue_free()
	var n: Node3D = s["no"]
	if is_instance_valid(n):
		if n.has_meta("chave"):
			_guardar(n)
		else:
			n.queue_free()


## Devolve um ser à reserva (solta de quem o segurava e desfaz a pose).
func _guardar(n: Node3D) -> void:
	if not is_instance_valid(n) or bool(n.get_meta("na_reserva", false)):
		return
	if n.get_parent() != self:
		n.get_parent().remove_child(n)
		add_child(n)
	_soltar_bracos(n)
	for mi in n.get_meta("malhas", []):
		var g := mi as GeometryInstance3D
		if g and g.has_meta("mat_ser"):
			g.material_override = g.get_meta("mat_ser")
			g.remove_meta("mat_ser")
	n.transform = Transform3D.IDENTITY
	var manto := n.get_node_or_null("manto") as Node3D
	if manto:
		manto.scale = Vector3.ONE
	_devolver(n)


func _soltar_bracos(n: Node3D) -> void:
	for sk in n.get_meta("bracos", []):
		var k := sk as Skeleton3D
		if k:
			k.reset_bone_poses()


func _animar_ser(s: Dictionary, n: Node3D, t: float) -> void:
	var f: float = s["fase"]
	match str(s["tipo"]):
		"baleia":
			var luta := float(s.get("luta", 0.0))
			Esqueleto.ondular(n.get_meta("esqueleto", null), t + f, lerpf(0.24, 0.5, luta), lerpf(0.2, 0.5, luta), Vector3.RIGHT, 1.0, 1.5)
			if luta > 0.0:
				n.rotate_object_local(Vector3.FORWARD, sin(t * 1.1 + f) * 0.4 * luta)
				n.rotate_object_local(Vector3.RIGHT, sin(t * 0.7) * 0.2 * luta)
			else:
				n.rotate_object_local(Vector3.RIGHT, sin((t + f) * 0.2 * TAU + PI) * 0.03)
		"tubarao", "tubarao_c":
			Esqueleto.ondular(n.get_meta("esqueleto", null), t + f, 0.3, 0.8, Vector3.UP, 1.0, 1.4)
		"serpente":
			Esqueleto.ondular(n.get_meta("esqueleto", null), t + f, 0.42, 0.22, Vector3.UP, 0.55, 0.7)
		"manta":
			Esqueleto.bater_asas(n.get_meta("asas", null), t + f, 0.42, 0.26, 0.15)
			n.rotate_object_local(Vector3.RIGHT, sin((t + f) * 0.26 * TAU) * 0.08)
		"lula":
			var agarra := float(s.get("agarra", 0.0))
			var ossos: Array = n.get_meta("bracos", [])
			for k in ossos.size():
				var tentaculo := k >= 8
				var curva := lerpf(0.15, 1.5, agarra) * (0.35 if tentaculo else 1.0)
				var amp := lerpf(0.45, 0.3, agarra) * (1.6 if tentaculo else 1.0)
				_contorcer(ossos[k], t, amp, 0.32 if not tentaculo else 0.22, curva, f + float(k) * 0.79)


## Braço de lula: dobra viva em duas direções (onda da base para a ponta) e
## enrola para o lado das ventosas com "curva" (radianos no braço inteiro).
func _contorcer(sk: Skeleton3D, t: float, amp: float, freq: float, curva: float, fase: float) -> void:
	if sk == null:
		return
	var n := int(sk.get_meta("n_coluna", 0))
	if n < 2:
		return
	var passo := 2.0 / float(n - 1)
	for i in range(1, n):
		var u := float(i) / float(n - 1)
		var peso := (0.35 + u) * passo
		var ax := (amp * sin(TAU * t * freq - u * 4.0 + fase) + curva * 0.75) * peso
		var ay := amp * 0.8 * sin(TAU * t * freq * 0.73 - u * 3.0 + fase * 1.7) * peso
		sk.set_bone_pose_rotation(i, Quaternion.from_euler(Vector3(ax, ay, 0.0)))


## Sorteia o próximo ser de acordo com a zona.
func _ser_ambiente() -> void:
	var zn := zona(distancia + 250.0)
	var pesos: Dictionary
	match zn:
		0:
			pesos = {"cardume": 0.34, "tubaroes": 0.26, "manta": 0.22, "baleias": 0.1, "aguas": 0.08}
		1, 2:
			pesos = {"baleias": 0.24, "tubaroes": 0.2, "manta": 0.15, "aguas": 0.15, "cardume": 0.14, "lula": 0.06, "serpente": 0.06}
		3:
			pesos = {"tubaroes": 0.24, "aguas": 0.24, "baleias": 0.16, "cardume": 0.14, "lula": 0.12, "serpente": 0.1}
		_:
			pesos = {"aguas": 0.34, "tubaroes": 0.2, "serpente": 0.14, "lula": 0.14, "baleias": 0.12, "cardume": 0.06}
	var sorteio := _rng_fauna.randf()
	var escolha := "cardume"
	for k in pesos:
		sorteio -= float(pesos[k])
		if sorteio <= 0.0:
			escolha = str(k)
			break
	var lado := -1.0 if _rng_fauna.randf() < 0.5 else 1.0
	match escolha:
		"baleias":
			if _contar("baleia") < 3:
				_soltar_baleias(lado, _rng_fauna.randf() < 0.4 and zn >= 2)
				return
		"tubaroes":
			if _contar("tubarao") + _contar("tubarao_c") < 9:
				_soltar_tubaroes(_rng_fauna.randi_range(3, 7 if zn >= 2 else 5), zn >= 2)
				return
		"manta":
			if _contar("manta") < 3:
				_soltar_mantas(lado)
				return
		"aguas":
			if _contar("agua_viva") + _contar("agua_viva2") < 7:
				_soltar_aguas(lado)
				return
		"lula":
			if _contar("lula") < 1:
				_soltar_lula(lado)
				return
		"serpente":
			if _contar("serpente") < 1:
				_cena_serpente(lado, "paralela" if _rng_fauna.randf() < 0.6 else "abaixo", _rng_fauna.randf_range(1.0, 1.5))
				return
	_soltar_cardume(lado)


## Baleias ciborgues (1 a 3): passam ao lado, devagar, ou cruzam bem por baixo.
func _soltar_baleias(lado: float, por_baixo: bool) -> void:
	var zt := trilho.position.z
	var n := _rng_fauna.randi_range(1, 3)
	var z := zt - _rng_fauna.randf_range(240.0, 320.0)
	if por_baixo and zona(-z) >= 1:
		var x0 := lado * _rng_fauna.randf_range(120.0, 160.0)
		for i in n:
			_soltar("baleia", x0 + lado * i * 30.0, -_rng_fauna.randf_range(48.0, 75.0) - i * 9.0, z - i * 24.0,
				Vector3(-lado * 9.0, -0.3, 1.5), _rng_fauna.randf_range(0.95, 1.2), true)
	else:
		var x0 := lado * _rng_fauna.randf_range(55.0, 95.0)
		var vz := 6.0 if _rng_fauna.randf() < 0.6 else -5.0
		for i in n:
			_soltar("baleia", x0 + lado * i * 22.0, _rng_fauna.randf_range(-22.0, 4.0) - i * 6.0, z - i * 30.0,
				Vector3(-lado * 0.6, _rng_fauna.randf_range(-0.6, 0.2), vz), _rng_fauna.randf_range(0.9, 1.2))


## Cardume de tubarões ao fundo (alguns ciborgues), ondulando para os lados.
func _soltar_tubaroes(n: int, ciborgues: bool) -> void:
	var lado := -1.0 if _rng_fauna.randf() < 0.5 else 1.0
	var zt := trilho.position.z
	var z0 := zt - _rng_fauna.randf_range(220.0, 300.0)
	var cruza := _rng_fauna.randf() < 0.5 and zona(-z0) >= 1
	var x0 := lado * (_rng_fauna.randf_range(70.0, 110.0) if cruza else _rng_fauna.randf_range(38.0, 70.0))
	var dy0 := -_rng_fauna.randf_range(30.0, 55.0) if cruza else _rng_fauna.randf_range(-24.0, 6.0)
	var vel := Vector3(-lado * 11.0, 0.0, 3.0) if cruza else Vector3(-lado * 1.0, 0.0, _rng_fauna.randf_range(-12.0, 10.0))
	for i in n:
		var tipo := "tubarao_c" if ciborgues and _rng_fauna.randf() < 0.45 else "tubarao"
		var off := Vector3(_rng_fauna.randf_range(-8.0, 8.0), _rng_fauna.randf_range(-5.0, 5.0), _rng_fauna.randf_range(-14.0, 14.0))
		_soltar(tipo, x0 + off.x, dy0 + off.y, z0 + off.z, vel * _rng_fauna.randf_range(0.92, 1.08), _rng_fauna.randf_range(0.85, 1.25), cruza)


func _soltar_mantas(lado: float) -> void:
	var zt := trilho.position.z
	var n := _rng_fauna.randi_range(1, 3)
	var z := zt - _rng_fauna.randf_range(230.0, 300.0)
	for i in n:
		_soltar("manta", lado * (_rng_fauna.randf_range(46.0, 80.0) + i * 14.0), _rng_fauna.randf_range(-20.0, 8.0) - i * 5.0, z - i * 18.0,
			Vector3(-lado * 1.5, 0.0, _rng_fauna.randf_range(4.0, 7.0)), _rng_fauna.randf_range(0.85, 1.3))


## Águas-vivas gigantes à deriva (subindo devagar), em grupo.
func _soltar_aguas(lado: float) -> void:
	var zt := trilho.position.z
	var n := _rng_fauna.randi_range(3, 6)
	var z := zt - _rng_fauna.randf_range(230.0, 300.0)
	var x0 := lado * _rng_fauna.randf_range(42.0, 90.0)
	for i in n:
		var s := _soltar("agua_viva" if i % 3 != 2 else "agua_viva2", x0 + _rng_fauna.randf_range(-25.0, 25.0), _rng_fauna.randf_range(-26.0, 14.0), z + _rng_fauna.randf_range(-40.0, 40.0),
			Vector3(_rng_fauna.randf_range(-0.4, 0.4), 0.7, _rng_fauna.randf_range(-0.5, 0.5)), _rng_fauna.randf_range(0.6, 1.4))
		if not s.is_empty():
			s["vida"] = 45.0


## Lula colossal nadando a jato ao fundo (manto à frente, braços para trás).
func _soltar_lula(lado: float) -> void:
	var zt := trilho.position.z
	var esc := _rng_fauna.randf_range(1.5, 2.0)
	# vai para a frente, a jato, mais devagar que a nave: fica uns 10 s à vista
	_soltar("lula", lado * _rng_fauna.randf_range(88.0, 110.0), -_rng_fauna.randf_range(30.0, 55.0), zt - _rng_fauna.randf_range(260.0, 300.0),
		Vector3(-lado * 2.0, 0.5, -velocidade_base * _rng_fauna.randf_range(0.4, 0.55)), esc)


func _soltar_cardume(lado: float) -> void:
	var zt := trilho.position.z
	var zn := zona(distancia + 250.0)
	var cores := [Color(0.22, 0.3, 0.34), Color(0.85, 0.82, 0.62)] if zn == 0 else [Color(0.1, 0.16, 0.22), Color(0.6, 0.68, 0.74)]
	var mi := _novo_cardume(int(_rng_fauna.randf_range(70.0, 150.0) * Game.densidade()), cores[0], cores[1])
	if mi == null:
		return
	var x := lado * _rng_fauna.randf_range(28.0, 60.0)
	var z := zt - _rng_fauna.randf_range(220.0, 280.0)
	var dy := _rng_fauna.randf_range(-16.0, 8.0)
	if zn == 0:
		dy = maxf(dy, terreno.altura(x, z) + 6.0 - y_trilho(-z))
	add_child(mi)
	mi.position = Vector3(x, y_trilho(-z) + dy, z)
	var vel := Vector3(-lado * _rng_fauna.randf_range(0.5, 2.0), 0.0, _rng_fauna.randf_range(-10.0, 8.0))
	_seres.append({"tipo": "cardume", "no": mi, "x": x, "z": z, "dy": dy, "vel": vel, "esc": 1.0, "t": 0.0,
		"fase": 0.0, "vida": 40.0, "lat": 26.0, "baixo": 22.0, "canto": false, "dir": vel.normalized()})
	mi.set_meta("malhas", [mi])


func _novo_cardume(n: int, dorso: Color, ventre: Color) -> MultiMeshInstance3D:
	var peixe := ModelosMar.malha_fauna("peixe_cardume")
	if peixe == null:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = peixe
	mm.instance_count = n
	for i in n:
		var p := Vector3(_rng_fauna.randfn(0.0, 6.0), _rng_fauna.randfn(0.0, 2.2), _rng_fauna.randfn(0.0, 4.0))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _rng_fauna.randf_range(-0.15, 0.15)), p))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = ModelosMar.mat_cardume(dorso, ventre, false, 1.1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-30, -14, -24), Vector3(60, 28, 48))
	return mi


# -----------------------------------------------------------------------------
#  Cenas de fundo (roteiro)
# -----------------------------------------------------------------------------
## Borda do talude: baleias mergulhando no abismo e mantas planando sobre a
## quina do paredão.
func _cena_talude() -> void:
	if not _fauna:
		return
	var zt := trilho.position.z
	for i in 3:
		var s := _soltar("baleia", -70.0 - i * 26.0, -10.0 - i * 8.0, zt - 270.0 - i * 34.0, Vector3(0.5, -3.2, -5.5), 1.05 + i * 0.08)
		if not s.is_empty():
			s["vida"] = 60.0
	for i in 2:
		_soltar("manta", 58.0 + i * 16.0, -6.0 - i * 4.0, zt - 240.0 - i * 20.0, Vector3(-0.8, -0.6, 6.0), 1.2)


## Lula colossal atacando uma baleia ciborgue ao longe: a baleia se debate,
## os braços apertam, a luta solta bolhas.
func _cena_lula_baleia(lado: float) -> void:
	if not _fauna:
		return
	var zt := trilho.position.z
	# perto e quase na altura da nave, vindo devagar: mais fundo ou mais
	# longe, o painel da cabine e a névoa do abismo escondiam a briga inteira
	var sb := _soltar("baleia", lado * 58.0, -8.0, zt - 250.0, Vector3(-lado * 0.15, 0.0, -velocidade_base * 0.35), 1.15, false, 0)
	if sb.is_empty():
		return
	sb["luta"] = 1.0
	sb["vida"] = 34.0
	# o canto aflito e o rugido tocam quando a luta chega perto (_som_de_fundo)
	sb["canto"] = false
	_t_canto = -100.0
	var baleia: Node3D = sb["no"]
	var lula := _obter("lula", true)
	if lula == null:
		return
	# a lula agarrada no dorso, logo atrás da cabeça: braços para baixo,
	# manto para cima e para trás
	remove_child(lula)
	baleia.add_child(lula)
	var d := Vector3(lado * -0.25, -0.85, -0.4).normalized()
	lula.transform = Transform3D(Basis.looking_at(-d, Vector3.BACK).scaled(Vector3.ONE * 0.95), Vector3(0.0, 4.2, -6.0))
	var bolhas := Efeitos.ambiente_particulas(Color(0.8, 0.95, 1.0, 0.5), 90, Vector3(8, 5, 12), 0.6, Vector3(0, 3.5, 0))
	baleia.add_child(bolhas)
	# a luz da briga: os implantes da baleia e a bioluminescência da lula
	# acendem no escuro do abismo (sem ela a cena some na névoa)
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.45, 0.85, 1.0)
	luz.light_energy = 0.0
	luz.omni_range = 60.0
	luz.omni_attenuation = 1.2
	luz.shadow_enabled = false
	luz.position = Vector3(lado * 14.0, 12.0, -4.0)  # do lado da rota (a baleia vem de frente)
	baleia.add_child(luz)
	create_tween().tween_property(luz, "light_energy", 9.0, 2.5)
	sb["extras"] = [lula, bolhas, luz]
	_seres_lula_presa(lula, sb)


## A lula presa à baleia anima junto (registro à parte, sem mover o nó).
func _seres_lula_presa(lula: Node3D, dono: Dictionary) -> void:
	var s := {"tipo": "lula", "no": lula, "x": float(dono["x"]), "z": float(dono["z"]), "dy": float(dono["dy"]),
		"vel": dono["vel"], "esc": 0.95, "t": 0.0, "fase": 1.3, "vida": float(dono["vida"]), "lat": 999.0, "baixo": 0.0,
		"canto": true, "dir": Vector3.FORWARD, "preso": true, "agarra": 1.0, "dono": dono}
	_seres.append(s)
	dono["extras"] = (dono["extras"] as Array).filter(func(e: Variant) -> bool: return e != lula)
	dono["lula_presa"] = s


## Carcaça de nave enlaçada: um naufrágio suspenso com uma lula colossal
## agarrada por dentro (só os braços se mexem e o olho brilha).
func _cena_naufragio_lula(lado: float) -> void:
	if not _fauna:
		return
	var nav := ModelosMar.naufragio()
	if nav == null:
		return
	var zt := trilho.position.z
	var z := zt - 320.0
	var x := lado * 72.0
	var raiz := Node3D.new()
	raiz.position = Vector3(x, y_trilho(-z) - 34.0, z)
	add_child(raiz)
	nav.rotation = Vector3(deg_to_rad(-9.0), deg_to_rad(35.0 * lado), deg_to_rad(18.0 * lado))
	_sem_sombra(nav)
	raiz.add_child(nav)
	var cabo := ModelosMar.malha_fauna("cabo_pesado")
	if cabo:
		var segs: Array = []
		for px in [-12.0, 8.0]:
			for k in 9:
				segs.append(Transform3D(Basis(Vector3.BACK, 0.06 * lado), Vector3(px, 5.0 + k * 10.0, 0.0)))
		ModelosMar.multimesh(raiz, cabo, ModelosMar.mat_fauna("talassor"), segs, [], false)
	var s := {"tipo": "cena", "no": raiz, "x": x, "z": z, "dy": -34.0, "vel": Vector3.ZERO, "esc": 1.0, "t": 0.0,
		"fase": 0.0, "vida": 40.0, "lat": 999.0, "baixo": 0.0, "canto": false, "dir": Vector3.FORWARD}
	raiz.set_meta("malhas", [])
	var lula := _obter("lula", true)
	if lula:
		remove_child(lula)
		raiz.add_child(lula)
		# presa ao casco: some na névoa junto com ele (material opaco da cena)
		for mi in lula.get_meta("malhas", []):
			var g := mi as GeometryInstance3D
			if g and g.material_override:
				g.set_meta("mat_ser", g.material_override)
				g.material_override = ModelosMar.mat_fauna_cena("lula")
		lula.transform = Transform3D(Basis.looking_at(Vector3(-lado * 0.3, 0.75, 0.55).normalized(), Vector3.UP).scaled(Vector3.ONE * 1.35), Vector3(0.0, -1.0, 4.0))
		var sl := {"tipo": "lula", "no": lula, "x": x, "z": z, "dy": -34.0, "vel": Vector3.ZERO, "esc": 1.35, "t": 0.0,
			"fase": 2.1, "vida": 40.0, "lat": 999.0, "baixo": 0.0, "canto": true, "dir": Vector3.FORWARD, "preso": true, "agarra": 0.8}
		_seres.append(sl)
		s["lula_presa"] = sl
	_seres.append(s)


## Serpente do abismo: "paralela" nada ao lado da nave, longe, por muito
## tempo; "abaixo" cruza muito por baixo da rota.
func _cena_serpente(lado: float, modo: String, esc: float) -> void:
	if not _fauna or _contar("serpente") > 0:
		return
	var zt := trilho.position.z
	var s: Dictionary
	if modo == "abaixo":
		s = _soltar("serpente", lado * 210.0, -60.0, zt - 360.0, Vector3(-lado * 22.0, 0.0, 1.0), esc, true)
	else:
		s = _soltar("serpente", lado * 135.0 * esc / 1.3, -_rng_fauna.randf_range(28.0, 48.0), zt - 280.0,
			Vector3(lado * 0.6, 0.0, -velocidade_base * 0.78), esc)
	if not s.is_empty():
		s["vida"] = 30.0


func _teste_fauna(tipo: String) -> void:
	var zt := trilho.position.z
	match tipo:
		"lula":
			_soltar("lula", 86.0, -24.0, zt - 210.0, Vector3(-1.0, 0.0, -velocidade_base * 0.5), 1.6, false, 0)
		"serpente":
			_soltar("serpente", 95.0, -10.0, zt - 150.0, Vector3(0.0, 0.0, -velocidade_base), 1.0, false, 0)
		"manta":
			_soltar("manta", 44.0, -4.0, zt - 80.0, Vector3(0.0, 0.0, -velocidade_base + 6.0), 1.2, false, 0)
		"tubarao":
			for i in 5:
				_soltar("tubarao_c" if i % 2 == 0 else "tubarao", 34.0 + i * 4.0, -2.0 + i * 1.5, zt - 60.0 - i * 6.0, Vector3(0.0, 0.0, -velocidade_base + 4.0), 1.1, false, 0)
		"agua_viva":
			for i in 4:
				_soltar("agua_viva", 40.0 + i * 9.0, -6.0 + i * 3.0, zt - 90.0 - i * 15.0, Vector3(0.0, 0.5, -velocidade_base), 1.0, false, 0)
		_:
			for i in 2:
				_soltar("baleia", 50.0 + i * 20.0, -4.0 - i * 8.0, zt - 100.0 - i * 30.0, Vector3(0.0, 0.0, -velocidade_base + 5.0), 1.1, false, 0)


func _teste_cena(nome: String) -> void:
	match nome:
		"naufragio":
			_cena_naufragio_lula(1.0)
		"serpente":
			_cena_serpente(1.0, "paralela", 1.4)
		_:
			_cena_lula_baleia(1.0)


# -----------------------------------------------------------------------------
#  Leito com talude: o recife raso despenca em degraus até o abismo
#  (mesma fórmula no shader e em altura(), para posicionar coisas no chão).
# -----------------------------------------------------------------------------
class LeitoMar extends Terreno:
	## Incursão livre: o leito sobe de volta ao raso no fim de cada volta, em
	## degraus, começando SUBIDA_INI metros antes do fim e subindo ao longo de
	## SUBIDA_LEN (fica sempre 40 m ou mais abaixo do trilho, que sobe junto).
	const SUBIDA_INI := 700.0
	const SUBIDA_LEN := 640.0
	const TALUDE_GLSL := """
uniform float t_borda = 880.0;
uniform float t_abismo = 430.0;
uniform float t_volta = 0.0;
float degraus(float q) {
	float f = q * 4.0;
	float d = floor(min(f, 3.999));
	return (d + smoothstep(0.5, 1.0, f - d)) / 4.0;
}
float talude(vec2 p) {
	float d = -p.y;
	if (t_volta > 0.0) {
		d = mod(d, t_volta);
	}
	float b = sin(p.x * 0.045 + 0.6) * 28.0 + sin(p.x * 0.13 + 2.0) * 11.0;
	float prof = degraus(clamp((d - t_borda - b) / 150.0, 0.0, 1.0));
	if (t_volta > 0.0) {
		prof -= degraus(clamp((d - (t_volta - 700.0) - b) / 640.0, 0.0, 1.0));
	}
	return t_abismo * prof + sin(p.x * 0.21 + p.y * 0.07) * 3.0 * prof;
}
"""
	var borda := 880.0
	var abismo := 430.0
	var volta := 0.0

	func configurar_mar(p: Dictionary, cores: Dictionary, d_borda: float, prof: float, d_volta: float = 0.0) -> void:
		borda = d_borda
		abismo = prof
		volta = d_volta
		configurar(p, cores)
		var codigo := Shaders.TERRENO.replace("#RUIDO", Shaders.RUIDO)
		codigo = codigo.replace("uniform float t_fundo = 0.0;", "uniform float t_fundo = 0.0;\n" + TALUDE_GLSL)
		codigo = codigo.replace("return h + t_base;", "return h + t_base - talude(p);")
		var sh := Shader.new()
		sh.code = codigo
		material.shader = sh
		for k in params:
			material.set_shader_parameter(k, params[k])
		for k in cores:
			material.set_shader_parameter(k, cores[k])
		material.set_shader_parameter("t_borda", borda)
		material.set_shader_parameter("t_abismo", abismo)
		material.set_shader_parameter("t_volta", volta)
		custom_aabb = AABB(Vector3(-largura * 0.5, -abismo - 120.0, -profundidade * 0.5), Vector3(largura, abismo + 300.0, profundidade))

	func altura(x: float, z: float) -> float:
		return super.altura(x, z) - talude(x, z)

	## Mesma fórmula do TALUDE_GLSL.
	func talude(x: float, z: float) -> float:
		var d := -z
		if volta > 0.0:
			d = fposmod(d, volta)
		var b := sin(x * 0.045 + 0.6) * 28.0 + sin(x * 0.13 + 2.0) * 11.0
		var prof := _degraus(clampf((d - borda - b) / 150.0, 0.0, 1.0))
		if volta > 0.0:
			prof -= _degraus(clampf((d - (volta - SUBIDA_INI) - b) / SUBIDA_LEN, 0.0, 1.0))
		return abismo * prof + sin(x * 0.21 + z * 0.07) * 3.0 * prof

	static func _degraus(q: float) -> float:
		var f := q * 4.0
		var d := floorf(minf(f, 3.999))
		return (d + smoothstep(0.5, 1.0, f - d)) / 4.0


## Superfície vista de baixo: janela de luz (Snell), ondas e cáusticas.
const SUPERFICIE_GLSL := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec3 cor_janela : source_color = vec3(0.5, 0.88, 1.0);
uniform vec3 cor_reflexo : source_color = vec3(0.02, 0.15, 0.2);
uniform vec3 dir_sol = vec3(0.2, 0.9, -0.35);
uniform float forca = 1.0;
varying vec3 wpos;
float onda(vec2 p, float t) {
	return sin(p.x * 0.11 + t * 0.9 + sin(p.y * 0.07 + t * 0.5) * 2.0)
		+ sin(p.y * 0.13 - t * 0.7 + sin(p.x * 0.05) * 1.5) * 0.8
		+ sin((p.x + p.y) * 0.21 + t * 1.3) * 0.4;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 v = normalize(wpos - CAMERA_POSITION_WORLD);
	float t = TIME;
	float h0 = onda(wpos.xz, t);
	float hx = onda(wpos.xz + vec2(0.6, 0.0), t);
	float hz = onda(wpos.xz + vec2(0.0, 0.6), t);
	vec2 dn = vec2(h0 - hx, h0 - hz);
	float cima = clamp(v.y, 0.0, 1.0);
	float janela = smoothstep(0.55, 0.86, cima + (dn.x + dn.y) * 0.25);
	float caust = pow(abs(sin(wpos.x * 0.21 + h0 * 1.3 + t * 0.6) * sin(wpos.z * 0.19 - h0 + t * 0.4)), 6.0);
	vec3 c = mix(cor_reflexo * (0.8 + 0.3 * h0 * 0.3), cor_janela, janela);
	c += cor_janela * caust * 0.3 * janela;
	c += vec3(1.0, 0.97, 0.85) * pow(max(dot(v, normalize(dir_sol)), 0.0), 40.0) * 2.5 * janela;
	ALBEDO = c * forca;
}
"""

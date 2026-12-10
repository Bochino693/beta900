class_name FaseCidade
extends FaseBase
## =============================================================================
##  FERRUM — o Planeta dos Robôs. Fase "Cidade do Grande Soldador".
##  Voo em paralelo à cidade-fábrica: à esquerda, quarteirões de prédios com
##  janelas acesas, tanques esféricos, chaminés e telões de propaganda do
##  império; à direita, o lago de metal derretido com torres de resfriamento,
##  guindastes de doca e caçambas despejando aço. Embaixo, o viaduto elevado
##  por onde marcham os robôs da Legião.
##  Missão: abrir as cápsulas de controle e libertar os robôs operários.
##  Chefe: O GRANDE SOLDADOR, imperador de Ferrum.
##
##  Todo o cenário vem do kit esculpido de superfície dura (ModelosFerrum,
##  res://modelos3d/ferrum.glb): repetições em MultiMesh, troca para a versão
##  simplificada pela distância (visibility_range) e sombra só nas estruturas
##  grandes perto da pista.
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
## Distância (m) em que o prédio detalhado dá lugar ao simplificado (a
## segunda fileira troca antes: "troca" em FILEIRAS).
const TROCA_PREDIO := 170.0
## Idem para torres de resfriamento e chaminés.
const TROCA_ESTRUTURA := 260.0
## Fileiras de quarteirões à esquerda: frente do quarteirão (|x|), escala,
## se usa o modelo detalhado perto (e até que distância) e quais variantes
## de prédio sorteia.
const FILEIRAS := [
	{"x": 44.0, "s": [0.92, 1.1], "hi": true, "troca": TROCA_PREDIO, "tipos": [0, 2, 3, 5, 0, 5, 3]},
	{"x": 88.0, "s": [1.0, 1.28], "hi": true, "troca": 130.0, "tipos": [0, 1, 3, 4, 5, 1]},
	{"x": 136.0, "s": [1.25, 1.55], "hi": false, "tipos": [0, 1, 2, 3, 4, 5]},
	{"x": 186.0, "s": [1.4, 1.85], "hi": false, "tipos": [1, 3, 4, 0, 1, 4]},
	{"x": 240.0, "s": [1.6, 2.2], "hi": false, "tipos": [1, 4, 3, 1, 0, 4]},
]

var _caixas: Dictionary = {}   # variante de prédio -> AABB do modelo
## Vida mecânica solta na cidade (FaunaFerrum). null com --sem_fauna e
## --sem_ambiente_vivo juntos.
var fauna: FaunaFerrum = null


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
	ambiente.ambient_light_energy = 0.5
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# névoa de fuligem um pouco mais rala que antes: a silhueta e o detalhe
	# dos prédios aparecem até a terceira fileira
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.55, 0.3, 0.18)
	ambiente.fog_density = 0.0018  # fuligem sem apagar a cidade
	ambiente.fog_aerial_perspective = 0.45
	ambiente.fog_sky_affect = 0.3
	ambiente.volumetric_fog_density = 0.003
	ambiente.volumetric_fog_albedo = Color(1.0, 0.78, 0.6)
	ambiente.volumetric_fog_anisotropy = 0.6
	ambiente.volumetric_fog_length = 180.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.set_meta("quer_ssr", true)
	ambiente.adjustment_enabled = true
	ambiente.adjustment_saturation = 1.08
	ambiente.adjustment_contrast = 1.1
	ambiente.glow_intensity = 1.0
	# sol baixo e avermelhado sobre o lago (à frente, à direita)
	sol.light_color = Color(1.0, 0.56, 0.3)
	sol.light_energy = 1.45
	sol.rotation_degrees = Vector3(-15, 158, 0)
	sol.light_volumetric_fog_energy = 1.2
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
	# kit esculpido: carrega o .glb e compila o material antes do 1º trecho
	ModelosFerrum.preparar()
	for v in ModelosFerrum.PREDIOS:
		var m := ModelosFerrum.malha("predio_%d" % v)
		_caixas[v] = m.get_aabb() if m != null else AABB(Vector3(-8, 0, -10), Vector3(16, 30, 20))
	# fauna mecânica e cenário vivo (os bichos só com modelos3d/fauna_ferrum.glb)
	fauna = FaunaFerrum.instalar(self)


func explodir_bomba(pos: Vector3) -> void:
	super(pos)
	if fauna != null:
		fauna.explosao(pos)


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
	# chegada à capital (o cenário vira o alto-forno a partir de 4250 m)
	_ev(4260.0, func(): hud.mostrar_titulo("CAPITAL — A GRANDE FORJA", "O trono do Grande Soldador", 3.5))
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
	var forja := d > 4250.0
	var zc := (z0 + z1) * 0.5
	# passagem do guindarrão (colosso da fauna): sem telão, arco, guindaste de
	# doca nem obstáculos, que cruzariam as vigas e as pernas dele
	var zona := fauna != null and fauna.zona_colosso(z0, z1)
	# faixas de z já ocupadas em cada fileira (telão, tanques, chaminé, forja)
	var reservas: Array = [[], [], [], [], []]
	_viaduto(raiz, z0, z1, indice)
	if indice % 4 == 1 and not zona:
		_telao(raiz, zc, indice)
		reservas[0].append(Vector2(zc - 16.0, zc + 16.0))
	if forja:
		if zona:
			pass
		elif indice % 2 == 1:
			_alto_forno(raiz, zc)
			reservas[0].append(Vector2(z1 - 10.0, z0 + 10.0))
			reservas[1].append(Vector2(z1 - 10.0, z0 + 10.0))
		else:
			ModelosFerrum.instancia(raiz, "arco_imperial", Vector3(0, PISO, zc), 0.0, Vector3.ONE, true)
	elif indice % 5 == 2:
		_tanques(raiz, r, z0, z1, reservas[0])
	if indice % 3 == 0 and not forja:
		_chamine(raiz, r, z0, z1, reservas[1], dens)
	_cidade(raiz, r, z0, z1, indice, dens, reservas)
	_margem_lago(raiz, r, z0, z1, indice, dens)
	if fauna != null:
		fauna.gerar_trecho(indice, z0, z1)
	# --- obstáculos
	if not trecho_livre_para_obstaculos(z0) or zona:
		return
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


## Viaduto elevado (trecho de 50 m esculpido: laje, barreiras New Jersey,
## guarda-corpos, cornija, vigas-caixão e pilar-martelo) e os postes.
func _viaduto(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var zc := (z0 + z1) * 0.5
	ModelosFerrum.instancia(raiz, "viaduto", Vector3(0, DECK_Y, zc), 0.0, Vector3.ONE, true)
	# postes de luz sobre as cornijas, braço virado para a pista
	var postes: Array = []
	for lado in [-1.0, 1.0]:
		for k in 2:
			var z := z0 - 12.5 - k * 25.0
			var b := Basis(Vector3.UP, PI if lado < 0.0 else 0.0)
			postes.append(Transform3D(b, Vector3(lado * 29.4, DECK_Y + 0.4, z)))
	ModelosFerrum.multimesh(raiz, "poste", postes)
	if Game.qualidade() >= 2 and indice % 2 == 0:
		var luz := OmniLight3D.new()
		luz.light_color = Color(1.0, 0.72, 0.42)
		luz.light_energy = 2.2
		luz.omni_range = 24.0
		luz.position = Vector3(-(DECK_MEIA - 4.0), DECK_Y + 7.0, z0 - 12.5)
		raiz.add_child(luz)


## Cidade-fábrica à esquerda: fileiras de quarteirões. As duas primeiras usam
## os prédios detalhados (trocados pelos simplificados ao longe); as do fundo
## só os simplificados, maiores e mais altos (horizonte de arranha-céus).
func _cidade(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, indice: int, dens: float,
		reservas: Array) -> void:
	var perto := {}    # Vector2i(fileira, variante) -> transforms (modelo detalhado)
	var longe := {}    # variante -> transforms (só o simplificado)
	var n_fileiras := 2 + clampi(int(round(2.4 * dens)), 1, 3)
	# o fundo sorteia só 3 variantes por trecho (menos chamadas de desenho)
	var fundo_tipos: Array = [0, 1, 2, 3, 4, 5]
	for i in 3:
		fundo_tipos.remove_at(r.randi() % fundo_tipos.size())
	var frente_predios: Array = []
	for f in n_fileiras:
		var fil: Dictionary = FILEIRAS[f]
		var tipos: Array = fil["tipos"] if bool(fil["hi"]) else fundo_tipos
		var lista := _fileira(r, fil, tipos, z0, z1, reservas[f] if f < reservas.size() else [])
		for par in lista:
			var v: int = par[0]
			var dest: Dictionary = perto if bool(fil["hi"]) else longe
			var chave: Variant = Vector2i(f, v) if bool(fil["hi"]) else v
			if not dest.has(chave):
				dest[chave] = []
			(dest[chave] as Array).append(par[1])
			if f == 0:
				frente_predios.append(par)
	if fauna != null:
		fauna.anotar_predios(frente_predios, _caixas)
	# arranha-céu distante (silhueta na fuligem)
	var v_alto: int = 1 if indice % 2 == 0 else 4
	var s_alto := r.randf_range(2.6, 3.6)
	if not longe.has(v_alto):
		longe[v_alto] = []
	(longe[v_alto] as Array).append(Transform3D(Basis.from_scale(Vector3(s_alto, s_alto * r.randf_range(1.0, 1.3), s_alto)),
			Vector3(-r.randf_range(320.0, 430.0), PISO, r.randf_range(z1, z0))))
	# uma MultiMesh por fileira e variante: o alcance de visibilidade é medido
	# até o centro da caixa do grupo, então fileiras separadas trocam no ponto certo
	for chave in perto:
		var fv: Vector2i = chave
		var troca: float = FILEIRAS[fv.x]["troca"]
		ModelosFerrum.multimesh(raiz, "predio_%d" % fv.y, perto[chave], false, 0.0, troca)
		ModelosFerrum.multimesh(raiz, "predio_%d_lod" % fv.y, perto[chave], false, troca - 6.0, 0.0)
	for v in longe:
		ModelosFerrum.multimesh(raiz, "predio_%d_lod" % v, longe[v])
	# faíscas de solda caindo da fachada de um prédio da frente
	if indice % 3 == 1 and dens >= 0.7 and not frente_predios.is_empty():
		var par: Array = frente_predios[r.randi() % frente_predios.size()]
		var t: Transform3D = par[1]
		var cx: AABB = _caixas[par[0]]
		var s := t.basis.get_scale()
		var pos := Vector3(t.origin.x + cx.end.x * s.x + 0.6, PISO + cx.size.y * s.y * r.randf_range(0.35, 0.7),
				t.origin.z + r.randf_range(cx.position.z, cx.end.z) * s.z * 0.6)
		var faiscas := Efeitos.ambiente_particulas(Color(1.0, 0.85, 0.45, 1.0), 60, Vector3(0.6, 0.4, 0.6), 0.09, Vector3(0, -14.0, 0))
		faiscas.position = pos
		faiscas.lifetime = 1.4
		raiz.add_child(faiscas)
		ModelosFerrum.clarao(raiz, pos, 2.2, float(indice))


## Preenche uma fileira de quarteirões ao longo de z (frente do prédio = +X,
## virada para a pista). Devolve [[variante, Transform3D], ...].
func _fileira(r: RandomNumberGenerator, fil: Dictionary, tipos: Array, z0: float, z1: float, reservas: Array) -> Array:
	var out: Array = []
	var esc: Array = fil["s"]
	var hi := bool(fil["hi"])
	var z := z0 - r.randf_range(0.5, 4.0)
	var guarda := 0
	while guarda < 12:
		guarda += 1
		var v: int = tipos[r.randi() % tipos.size()]
		var cx: AABB = _caixas[v]
		var s := r.randf_range(float(esc[0]), float(esc[1]))
		var sy := s if hi else s * r.randf_range(1.0, 1.4)
		var pz := z - cx.end.z * s
		var z_fim := pz + cx.position.z * s
		if z_fim < z1:
			break
		var bate := false
		for res in reservas:
			var rv: Vector2 = res
			if z_fim < rv.y and z > rv.x:
				z = rv.x - 1.0
				bate = true
				break
		if bate:
			continue
		var px := -float(fil["x"]) - r.randf_range(0.0, 5.0) - cx.end.x * s
		out.append([v, Transform3D(Basis.from_scale(Vector3(s, sy, s)), Vector3(px, PISO, pz))])
		z = z_fim - r.randf_range(2.0, 7.0)
	return out


## Tanques esféricos (Horton) na primeira fileira, com escada para a pista.
func _tanques(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, reservas: Array) -> void:
	var ts: Array = []
	var zs := [z0 - 13.0, z1 + 13.0]
	for z in zs:
		var s := r.randf_range(0.9, 1.08)
		ts.append(Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(-44.0 - 13.5 * s, PISO, float(z))))
		reservas.append(Vector2(float(z) - 12.0, float(z) + 12.0))
	ModelosFerrum.multimesh(raiz, "tanque_esferico", ts)


## Chaminé segmentada (80 m no modelo) na segunda fileira, soltando fumaça.
func _chamine(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, reservas: Array, dens: float) -> void:
	var s := r.randf_range(0.8, 1.15)
	var cz := r.randf_range(z1 + 8.0, z0 - 8.0)
	var cx := -r.randf_range(98.0, 108.0)
	ModelosFerrum.com_lod(raiz, "chamine", Vector3(cx, PISO, cz), r.randf_range(0.0, 360.0), Vector3.ONE * s, TROCA_ESTRUTURA)
	reservas.append(Vector2(cz - 9.0, cz + 9.0))
	if dens >= 0.6:
		var fumaca := Efeitos.ambiente_particulas(Color(0.22, 0.19, 0.18, 0.55), 46, Vector3(2, 1, 2), 8.0, Vector3(1.4, 4.0, 0), false)
		fumaca.position = Vector3(cx, PISO + ModelosFerrum.CHAMINE_ALT * s + 3.0, cz)
		fumaca.lifetime = 6.0
		raiz.add_child(fumaca)


## Telão de propaganda do império (história contada pelo cenário).
func _telao(raiz: Node3D, z: float, indice: int) -> void:
	var piv := Node3D.new()
	piv.position = Vector3(-37.0, DECK_Y + 20.0, z)
	piv.rotation_degrees = Vector3(0, 52, 0)
	raiz.add_child(piv)
	ModelosFerrum.instancia(piv, "telao", Vector3.ZERO, 0.0, Vector3.ONE, true)
	ModelosFerrum.tela(piv, Vector3(4.5, 0.0, -0.08), Vector2(18.4, 14.4))
	var txt := Label3D.new()
	txt.text = PROPAGANDA[posmod(int(indice / 4.0), PROPAGANDA.size())]
	txt.font_size = 64
	txt.pixel_size = 0.034
	txt.outline_size = 0
	txt.modulate = Color(1.0, 0.66, 0.3)
	txt.position = Vector3(4.5, 0, -0.04)
	txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	txt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piv.add_child(txt)


## Margem do lago: muro de contenção, torres de resfriamento, guindastes,
## caçambas derramando aço líquido e fábricas na outra margem.
func _margem_lago(raiz: Node3D, r: RandomNumberGenerator, z0: float, z1: float, indice: int, dens: float) -> void:
	var zc := (z0 + z1) * 0.5
	ModelosFerrum.instancia(raiz, "muro_lago", Vector3(DECK_MEIA + 3.5, 1.5, zc))
	match indice % 3:
		1:
			# torre de resfriamento soltando vapor
			var tx := r.randf_range(95.0, 230.0)
			var tz := r.randf_range(z1, z0)
			var s := r.randf_range(0.82, 1.15)
			ModelosFerrum.com_lod(raiz, "torre_resfr", Vector3(tx, NIVEL_LAGO, tz), r.randf_range(0.0, 360.0), Vector3.ONE * s, TROCA_ESTRUTURA)
			if dens >= 0.6:
				var tr := 15.0 * s
				var vapor := Efeitos.ambiente_particulas(Color(0.75, 0.68, 0.62, 0.42), 40, Vector3(tr * 0.5, 2, tr * 0.5), 16.0, Vector3(2.0, 5.0, 0), false)
				vapor.position = Vector3(tx, NIVEL_LAGO + ModelosFerrum.TORRE_RESFR_ALT * s + 4.0, tz)
				vapor.lifetime = 7.0
				raiz.add_child(vapor)
		2:
			if fauna == null or not fauna.zona_colosso(z0, z1):
				_guindaste_fixo(raiz, r, r.randf_range(48.0, 80.0), r.randf_range(z1, z0))
		_:
			_cacamba(raiz, r, r.randf_range(55.0, 110.0), r.randf_range(z1 + 8.0, z0 - 8.0))
	# fábricas na margem oposta (galpão de dente de serra e chaminés)
	if indice % 2 == 0:
		var fx := r.randf_range(300.0, 420.0)
		var fz := r.randf_range(z1, z0)
		var s := r.randf_range(2.0, 2.6)
		var b := Basis(Vector3.UP, -PI * 0.5).scaled(Vector3.ONE * s)
		ModelosFerrum.multimesh(raiz, "predio_2_lod", [Transform3D(b, Vector3(fx, NIVEL_LAGO, fz))])
		var cham: Array = []
		for k in 2:
			var sc := r.randf_range(0.42, 0.55)
			cham.append(Transform3D(Basis.from_scale(Vector3.ONE * sc), Vector3(fx + 34.0 + k * 14.0, NIVEL_LAGO, fz + (k - 0.5) * 22.0)))
		ModelosFerrum.multimesh(raiz, "chamine_lod", cham)


## Guindaste de doca (decoração alta, fora da faixa de voo): mastro treliçado,
## parte giratória com lança e carga pendurada acima da nave.
func _guindaste_fixo(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var g := Node3D.new()
	g.position = Vector3(x, NIVEL_LAGO, z)
	raiz.add_child(g)
	ModelosFerrum.instancia(g, "guindaste_torre", Vector3.ZERO)
	var giro := Node3D.new()
	giro.position = Vector3(0, ModelosFerrum.GUINDASTE_TOPO, 0)
	giro.rotation.y = r.randf_range(-0.6, 0.6)
	g.add_child(giro)
	ModelosFerrum.instancia(giro, "guindaste_giro", Vector3.ZERO)
	ModelosFerrum.instancia(giro, "guindaste_carga", Vector3(-r.randf_range(25.0, 45.0), 0.8, 0))
	# giro lento no passo da física (interpolação de física ligada no projeto)
	var tw := giro.create_tween().set_loops().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var a0 := giro.rotation.y
	tw.tween_property(giro, "rotation:y", a0 + 0.5, 6.0).set_trans(Tween.TRANS_SINE)
	tw.tween_property(giro, "rotation:y", a0 - 0.3, 6.0).set_trans(Tween.TRANS_SINE)


## Caçamba de aço líquido no pórtico, inclinada nos munhões, despejando no lago.
func _cacamba(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var y := altura_trilho + 9.0
	var c := Node3D.new()
	c.position = Vector3(x, y, z)
	raiz.add_child(c)
	ModelosFerrum.instancia(c, "cacamba_portico", Vector3.ZERO)
	var balde := Node3D.new()
	balde.rotation.z = deg_to_rad(r.randf_range(25.0, 31.0))
	c.add_child(balde)
	ModelosFerrum.instancia(balde, "cacamba", Vector3.ZERO)
	# jorro do bico até o lago
	var bico := balde.transform * ModelosFerrum.CACAMBA_BICO + Vector3(-0.35, 0.0, 0.0)
	var queda := bico.y + y - NIVEL_LAGO
	ModelosFerrum.instancia(c, "jorro", bico, 0.0, Vector3(1.15, queda, 1.15))
	ModelosFerrum.instancia(c, "respingo", Vector3(bico.x, NIVEL_LAGO - y, 0.0))
	var respingos := Efeitos.ambiente_particulas(Color(1.0, 0.65, 0.2, 1.0), 50, Vector3(2.0, 0.5, 2.0), 0.18, Vector3(0, -9.0, 0))
	respingos.position = Vector3(x + bico.x, NIVEL_LAGO + 1.5, z)
	respingos.lifetime = 1.2
	raiz.add_child(respingos)


## Reta final: o alto-forno da Grande Forja (casa de corrida com a calha
## incandescente virada para a pista).
func _alto_forno(raiz: Node3D, z: float) -> void:
	ModelosFerrum.instancia(raiz, "alto_forno", Vector3(-60.0, PISO, z))
	if Game.qualidade() >= 2:
		var luz := OmniLight3D.new()
		luz.light_color = Color(1.0, 0.45, 0.12)
		luz.light_energy = 2.5
		luz.omni_range = 36.0
		luz.position = Vector3(-38.0, PISO + 5.0, z - 1.0)
		raiz.add_child(luz)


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
		# tubo de raio 1 no modelo: escala Y/Z = raio (flanges, cintas e selas juntas)
		ModelosFerrum.instancia(vis, "tubo_obst", Vector3.ZERO, 0.0, Vector3(1.0, raio, raio), true)
		var topo_perna := -1.17 * raio
		var h := y + topo_perna - DECK_Y
		for sx in [-24.0, 24.0]:
			ModelosFerrum.instancia(vis, "tubo_perna", Vector3(sx, topo_perna, 0), 0.0, Vector3(1.0, h, 1.0), true)
			ModelosFerrum.instancia(vis, "tubo_base", Vector3(sx, DECK_Y - y, 0))
		criar_obstaculo(Vector3(0, y, z), vis, [Obstaculo.caixa(Vector3(130.0, raio * 1.8, raio * 1.8))], raiz)


## Lança de guindaste girando sobre o viaduto: passe por cima ou por baixo.
func _guindaste_giratorio(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var y := altura_trilho + r.randf_range(-2.5, 3.5)
	var mx := DECK_MEIA + 9.0
	var alt := y - 1.0 - NIVEL_LAGO
	ModelosFerrum.instancia(raiz, "grua_mastro", Vector3(mx, NIVEL_LAGO, z), 0.0, Vector3(1.0, alt / ModelosFerrum.GRUA_ALT, 1.0))
	var comp := 64.0
	var vis := Node3D.new()
	ModelosFerrum.instancia(vis, "grua_lanca", Vector3.ZERO, 0.0, Vector3.ONE, true)
	var o := criar_obstaculo(Vector3(mx, y, z), vis, [Obstaculo.caixa(Vector3(comp, 1.8, 1.8), Vector3(-comp * 0.5, 0, 0))], raiz)
	o.rotation.y = r.randf_range(0.0, TAU)
	o.rotacao = Vector3(0, r.randf_range(0.38, 0.6) * (-1.0 if r.randf() < 0.5 else 1.0), 0)


## Portão de solda: feixes de energia com uma fresta. Atire no gerador
## (em cima, no centro) para desligar todos os feixes.
func _portao_solda(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	# o modelo do portão foi feito para o topo em altura_trilho + limite_y_max + 6
	var esc_y := (altura_trilho + limite_y_max + 6.0 - DECK_Y) / 26.0
	ModelosFerrum.instancia(raiz, "portao", Vector3(0, DECK_Y, z), 0.0, Vector3(1.0, esc_y, 1.0), true)
	# feixes: 5 fendas, uma fresta de duas posições
	var fresta := r.randi_range(0, 3)
	var vis := Node3D.new()
	var formas: Array = []
	for i in ModelosFerrum.PORTAO_FENDAS.size():
		if i == fresta or i == fresta + 1:
			continue
		var dy := float(ModelosFerrum.PORTAO_FENDAS[i]) * esc_y + DECK_Y - altura_trilho
		ModelosFerrum.feixe(vis, Vector3(0, dy, 0), 36.0)
		formas.append(Obstaculo.caixa(Vector3(36.0, 1.0, 1.0), Vector3(0, dy, 0)))
	var feixes := criar_obstaculo(Vector3(0, altura_trilho, z), vis, formas, raiz, -1.0, 18.0)
	# gerador (destrutível)
	var g := Node3D.new()
	ModelosFerrum.instancia(g, "gerador", Vector3.ZERO)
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


## Contêineres pendurados no pórtico (destrutíveis).
func _containers(raiz: Node3D, r: RandomNumberGenerator, z: float) -> void:
	var topo := altura_trilho + limite_y_max + 14.0
	ModelosFerrum.instancia(raiz, "viga_containers", Vector3(0, topo, z), 0.0, Vector3(1.0, (topo - DECK_Y) / 34.0, 1.0), true)
	for i in r.randi_range(2, 4):
		var x := r.randf_range(-13.0, 13.0)
		var y := altura_trilho + r.randf_range(-3.0, 5.0)
		var zc := z + r.randf_range(-10.0, 10.0)
		var cor: Color = CORES_CONTAINER[r.randi() % CORES_CONTAINER.size()]
		var vis := Node3D.new()
		var cont := ModelosFerrum.instancia(vis, "container", Vector3.ZERO, 0.0, Vector3.ONE, true)
		cont.set_instance_shader_parameter("tinta_inst", cor)
		ModelosFerrum.instancia(vis, "spreader", Vector3(0, 1.5, 0))
		# cabo do anel do balancim até a viga (inclinado se o contêiner está fora do plano da viga)
		var a := Vector3(0, 3.3, 0)
		var b := Vector3(0, topo - 0.92 - y, z - zc)
		var eixo := b - a
		var bas := Basis(Vector3.RIGHT, eixo, Vector3.RIGHT.cross(eixo.normalized()))
		var cabo := MeshInstance3D.new()
		cabo.mesh = ModelosFerrum.malha("cabo")
		cabo.transform = Transform3D(bas, a)
		cabo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vis.add_child(cabo)
		var o := criar_obstaculo(Vector3(x, y, zc), vis, [Obstaculo.caixa(Vector3(3.2, 3.0, 6.5))], raiz, 3.0, 16.0)
		o.pontos = 60


## Pilone de treliça plantado no viaduto (desvie).
func _pilone(raiz: Node3D, r: RandomNumberGenerator, x: float, z: float) -> void:
	var alt := altura_trilho + limite_y_max + r.randf_range(10.0, 20.0) - DECK_Y
	var vis := Node3D.new()
	ModelosFerrum.instancia(vis, "pilone", Vector3.ZERO, 0.0, Vector3(1.0, alt / ModelosFerrum.PILONE_ALT, 1.0), true)
	criar_obstaculo(Vector3(x, DECK_Y, z), vis, [Obstaculo.caixa(Vector3(2.4, alt, 2.4), Vector3(0, alt * 0.5, 0))], raiz)

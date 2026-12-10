class_name FaunaFerrum
extends Node3D
## =============================================================================
##  GALÁXIA X — VIDA MECÂNICA DE FERRUM (Cidade do Grande Soldador)
##
##  Máquinas que se soltaram das fábricas e vivem por conta própria na cidade
##  do imperador. Todas levam tiro (Area3D na camada de inimigos, meta
##  "entidade" com receber_dano), reagem ao acerto (clarão, faíscas, peças
##  voando, curto-circuito nas luzes) e têm queda/explosão própria. Nunca ferem
##  a nave (não têm dano_colisao), não contam como abate e só dão pontos fora
##  do Arcade. Os robôs operários (prisioneiros) não são daqui.
##
##    guindarrão  colosso: pórtico de estiva selvagem de seis pernas que vem
##                pela pista montado no viaduto (pés da esquerda no chão da
##                cidade, da direita no metal derretido). A nave passa por
##                baixo das vigas e dos contêineres; os faróis da garra varrem
##                a pista. Imortal (só reage), mas os três contêineres caem
##                se levarem tiro.
##    chispim     bando de pássaros de sucata pousado no guarda-corpo e nos
##                postes do viaduto: levanta voo quando a nave chega e cruza a
##                pista na altura do trilho; outros rodam sobre a cidade.
##                (MultiMesh: um desenho só; as asas batem no shader.)
##    ferrolho    catador de seis patas magnéticas no viaduto, nos telhados e
##                escalando as fachadas: com a nave baixa e perto, fecha a
##                viseira e encolhe sob o casco (blindado: leva menos dano) ou
##                foge. Morre em curto-circuito, explode e despenca da parede.
##    escumeiro   patinador do lago de metal derretido: rema em arrancadas,
##                deixa anéis incandescentes, salta quando leva tiro e afunda
##                emborcado no metal quando morre.
##    vigia       drone de propaganda do império: patrulha as fachadas com o
##                holofote varrendo os prédios, vira a luz para a nave e toca o
##                hino; abatido, a lâmpada estoura e ele cai rodando.
##  Cenário vivo (--sem_ambiente_vivo desliga): bolhas estourando no lago.
##
##  Instalação (fase_cidade.gd):
##    fauna = FaunaFerrum.instalar(self)              no fim de _configurar_ambiente
##    fauna.zona_colosso(z0, z1)                      clareira sem obstáculos
##    fauna.anotar_predios(frente_predios, _caixas)   fachadas da 1ª fileira
##    fauna.gerar_trecho(indice, z0, z1)              em _gerar_trecho
##    fauna.explosao(pos)                             em explodir_bomba
##
##  Depuração: --sem_fauna, --sem_ambiente_vivo, --fauna_teste=ferrolho,vigia
##  (só essas espécies, em --fauna_d=M depois do início), --fauna_log,
##  --fauna_dano (atira sozinho no bicho mais perto).
##
##  Desempenho: teto de bichos x Game.densidade(); pose dos ossos a cada 1, 2
##  ou 4 quadros conforme a distância (nenhuma fora da vista); sombra só de
##  perto; colisão só perto do trilho; tudo que fica para trás é liberado.
##  A física interpolada fica desligada neste nó (tudo anda em _process).
## =============================================================================

const LIMITE_BICHOS := 30
const LIMITE_BANDOS := 6
const PISO := -6.0
const NIVEL_LAGO := -2.0
const DECK_Y := 12.0
const DECK_MEIA := 30.0
const X_LAGO := 35.0            # daqui para a direita é metal derretido
const X_GUARDA := 28.0          # corrimão do guarda-corpo do viaduto
const Y_GUARDA := 14.25
## Altura da raiz do guindarrão. Os contêineres (alvos) ficam a ~41,6 m da
## raiz: com -10,5 o centro deles cai a ~31 m, no alto da faixa de voo da nave
## (teto 32 m), e as vigas continuam acima dela; as patas dobram mais.
const Y_COLOSSO := -10.5
## Guindarrão na campanha (distâncias); no Arcade e na exploração mais um a
## cada PERIODO_COLOSSO depois do último.
const DIST_COLOSSO := [1180.0, 2960.0]
const PERIODO_COLOSSO := 1450.0
## Clareira (sem obstáculos, telão e guindaste de doca) em volta do colosso:
## ele surge ~600 m à frente e anda ~25 m até a nave passar.
const ZONA_ANTES := 95.0
const ZONA_DEPOIS := 60.0
const PASTA_SONS := "res://audio/fauna/"

const ESP := {
	"ferrolho": {"hp": 8.0, "pontos": 150, "escala": [1.6, 2.0], "vis": 400.0, "cor": Color(1.0, 0.78, 0.45)},
	"escumeiro": {"hp": 12.0, "pontos": 200, "escala": [0.95, 1.2], "vis": 750.0, "cor": Color(1.0, 0.62, 0.3)},
	"vigia": {"hp": 6.0, "pontos": 250, "escala": [1.7, 2.0], "vis": 700.0, "cor": Color(1.0, 0.85, 0.6)},
	"guindarrao": {"hp": 1.0e9, "pontos": 300, "escala": [1.0, 1.0], "vis": 0.0, "cor": Color(1.0, 0.75, 0.4),
		"hp_carga": 8.0},
	"chispim": {"hp": 1.0, "pontos": 40, "escala": [2.3, 2.8], "vis": 520.0, "cor": Color(1.0, 0.7, 0.35)},
}

var fase: FaseBase
var com_bichos := true
var com_ambiente := true
var bichos: Array = []
var bandos: Array = []
var _predios: Array = []        # fachadas anotadas para o próximo gerar_trecho
var _feitos := {}
var _quadro := 0
var _us := 0
var _voz_cd := 0.0
var _vozes: Array[AudioStreamPlayer] = []
var _voz_passo: AudioStreamPlayer
var _vez := 0
var _aquecido := false
var _ondas: Array = []          # [MeshInstance3D, t, duração, r0, r1]
var _t_bolha := 0.0
var _spot_vigia: SpotLight3D = null
var _spot_colosso: SpotLight3D = null

static var _sons: Dictionary = {}
static var _cache: Dictionary = {}


# =============================================================================
#  Instalação
# =============================================================================
static func instalar(f: FaseBase) -> FaunaFerrum:
	if Game.args.has("sem_fauna") and Game.args.has("sem_ambiente_vivo"):
		return null
	var fa := FaunaFerrum.new()
	fa.name = "FaunaFerrum"
	fa.fase = f
	fa.com_bichos = ModelosFaunaFerrum.tem_glb() and not Game.args.has("sem_fauna")
	fa.com_ambiente = not Game.args.has("sem_ambiente_vivo")
	# tudo aqui anda em _process: sem interpolação de física
	fa.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	f.add_child(fa)
	return fa


func _ready() -> void:
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.bus = &"Efeitos"
		add_child(p)
		_vozes.append(p)
	_voz_passo = AudioStreamPlayer.new()
	_voz_passo.bus = &"Efeitos"
	add_child(_voz_passo)
	if Game.qualidade() >= 2:
		_spot_vigia = _novo_spot(Color(1.0, 0.92, 0.76), 7.0, 70.0, 13.0)
		_spot_colosso = _novo_spot(Color(1.0, 0.86, 0.62), 9.0, 95.0, 19.0)


func _novo_spot(cor: Color, energia: float, alcance: float, angulo: float) -> SpotLight3D:
	var s := SpotLight3D.new()
	s.light_color = cor
	s.light_energy = energia
	s.spot_range = alcance
	s.spot_angle = angulo
	s.spot_attenuation = 0.8
	s.shadow_enabled = false
	s.light_volumetric_fog_energy = 0.25
	s.visible = false
	add_child(s)
	return s


func _exit_tree() -> void:
	for b: Bicho in bichos:
		b.liberar()
	bichos.clear()
	for bd: Bando in bandos:
		bd.liberar()
	bandos.clear()


# =============================================================================
#  Ganchos da fase
# =============================================================================
## O trecho [z0, z1] cai na passagem de um guindarrão? (a fase não põe ali
## obstáculos, telão nem guindaste de doca: são altos e cruzariam o colosso)
func zona_colosso(z0: float, z1: float) -> bool:
	if not com_bichos:
		return false
	var d0 := -z0
	var d1 := -z1
	for dc: float in _distancias_colosso(d1):
		if d1 > dc - ZONA_ANTES and d0 < dc + ZONA_DEPOIS:
			return true
	return false


## Fachadas da primeira fileira de prédios (anotadas por _cidade antes de
## gerar_trecho): [[variante, Transform3D], ...] e as caixas dos modelos.
func anotar_predios(frente: Array, caixas: Dictionary) -> void:
	_predios = []
	for par: Array in frente:
		var cx: AABB = caixas.get(par[0], AABB())
		if cx.size == Vector3.ZERO:
			continue
		var t: Transform3D = par[1]
		var s := t.basis.get_scale()
		_predios.append({"x": t.origin.x + cx.end.x * s.x, "fundo": t.origin.x + cx.position.x * s.x,
			"topo": t.origin.y + cx.end.y * s.y, "za": t.origin.z + cx.position.z * s.z, "zb": t.origin.z + cx.end.z * s.z})


func gerar_trecho(indice: int, z0: float, z1: float) -> void:
	var predios := _predios
	_predios = []
	if not com_bichos or fase == null:
		return
	var r := fase.rng_trecho(indice * 17 + 90011)     # sequência própria: não muda o cenário
	var d := -z0
	if d > fase.comprimento - 60.0 and fase.arcade == null and not fase.exploracao:
		return     # arena do chefe: sem bichos novos
	var zm := (z0 + z1) * 0.5
	if Game.args.has("fauna_teste"):
		var dt := _d_teste()
		if d <= dt and d + 50.0 > dt:
			for e in str(Game.args["fauna_teste"]).split(","):
				_teste(r, e, zm, predios)
		return
	if d > fase.distancia_inicial + 60.0:
		_povoar(r, z0, z1, predios)
	# o guindarrão surge bem à frente, ainda na fuligem, e vem andando
	for dc: float in _distancias_colosso(d):
		if _feitos.has(dc):
			continue
		if d + 50.0 > dc - 150.0 and dc > fase.distancia + 200.0:
			_feitos[dc] = true
			_colosso(-dc)


func _d_teste() -> float:
	return fase.distancia_inicial + float(Game.args.get("fauna_d", "400"))


## Distâncias dos guindarrões até um pouco depois de d.
func _distancias_colosso(d: float) -> Array:
	var lista: Array = []
	if Game.args.has("fauna_teste"):
		if "guindarrao" in str(Game.args["fauna_teste"]).split(","):
			lista.append(_d_teste() + 100.0)
		return lista
	lista = DIST_COLOSSO.duplicate()
	if fase.arcade != null or fase.exploracao:
		var ultimo: float = lista[lista.size() - 1]
		var k := int(ceil((d - ultimo) / PERIODO_COLOSSO))
		for j in [k - 1, k, k + 1]:
			if j > 0:
				lista.append(ultimo + j * PERIODO_COLOSSO)
	return lista


func _pode() -> bool:
	return bichos.size() < int(LIMITE_BICHOS * Game.densidade())


## Sorteio do que vive no trecho.
func _povoar(r: RandomNumberGenerator, z0: float, z1: float, predios: Array) -> void:
	var zm := (z0 + z1) * 0.5
	var dens := Game.densidade()
	# bando de chispins pousado no guarda-corpo (e nos postes)
	if r.randf() < 0.3 and bandos.size() < LIMITE_BANDOS:
		_bando_poleiro(r, 1.0 if r.randf() < 0.5 else -1.0, zm + r.randf_range(-12.0, 12.0), int(r.randi_range(9, 16) * dens))
	# chispins rodando alto sobre a cidade
	if r.randf() < 0.1 and bandos.size() < LIMITE_BANDOS:
		_bando_roda(r, Vector3(-r.randf_range(70.0, 140.0), r.randf_range(55.0, 80.0), zm), int(r.randi_range(7, 12) * dens))
	# catadores no viaduto
	if r.randf() < 0.28:
		for i in r.randi_range(1, 2):
			_ferrolho_deck(r, 1.0 if r.randf() < 0.5 else -1.0, r.randf_range(z1 + 3.0, z0 - 3.0))
	# catadores nas fachadas e nos telhados da primeira fileira
	if r.randf() < 0.34 and not predios.is_empty():
		for i in r.randi_range(1, 2):
			var p: Dictionary = predios[r.randi() % predios.size()]
			if r.randf() < 0.65:
				_ferrolho_fachada(r, p)
			else:
				_ferrolho_telhado(r, p)
	# drone de propaganda
	if r.randf() < 0.16:
		_vigia(r, Vector3(-r.randf_range(35.0, 40.0), r.randf_range(26.0, 40.0), zm))
	# patinadores no lago
	if r.randf() < 0.22:
		for i in r.randi_range(1, 2):
			_escumeiro(r, Vector3(r.randf_range(42.0, 115.0), NIVEL_LAGO, r.randf_range(z1, z0)))


## --fauna_teste: põe as espécies pedidas perto do ponto z.
func _teste(r: RandomNumberGenerator, e: String, z: float, predios: Array) -> void:
	match e:
		"ferrolho":
			_ferrolho_deck(r, 1.0, z)
			_ferrolho_deck(r, -1.0, z - 12.0)
			for i in mini(predios.size(), 3):
				if i == 2:
					_ferrolho_telhado(r, predios[i])
				else:
					_ferrolho_fachada(r, predios[i])
		"escumeiro":
			_escumeiro(r, Vector3(48.0, NIVEL_LAGO, z))
			_escumeiro(r, Vector3(70.0, NIVEL_LAGO, z - 25.0))
		"vigia":
			_vigia(r, Vector3(-36.0, 30.0, z))
			_vigia(r, Vector3(-38.0, 36.0, z - 30.0))
		"guindarrao":
			_colosso(-(_d_teste() + 100.0))
		"chispim":
			_bando_poleiro(r, 1.0, z, 14)
			_bando_poleiro(r, -1.0, z - 30.0, 10)
			_bando_roda(r, Vector3(-90.0, 60.0, z - 40.0), 10)


# =============================================================================
#  Criação
# =============================================================================
func _novo(e: String, r: RandomNumberGenerator) -> Bicho:
	if not _pode():
		return null
	if not _aquecido:
		_aquecer()
	var no := ModelosFaunaFerrum.criar("fauna_" + e)
	if no == null:
		return null
	var c: Dictionary = ESP[e]
	var esc: Array = c["escala"]
	var b := Bicho.new()
	b.fauna = self
	b.esp = e
	b.cfg = c
	b.no = no
	b.rig = no.get_meta("rig")
	b.malha = b.rig.malha
	b.escala = r.randf_range(float(esc[0]), float(esc[1]))
	b.hp = float(c["hp"]) * (0.85 + 0.3 * r.randf())
	b.semente = r.randf() * 100.0
	b.t_decide = r.randf_range(1.0, 4.0)
	no.scale = Vector3.ONE * b.escala
	add_child(no)
	var vis := float(c["vis"])
	if vis > 0.0:
		b.malha.visibility_range_end = vis
		b.malha.visibility_range_end_margin = 30.0
	b.malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bichos.append(b)
	return b


func _ferrolho_deck(r: RandomNumberGenerator, lado: float, z: float) -> void:
	var b := _novo("ferrolho", r)
	if b == null:
		return
	var x0 := 20.5 * lado
	var x1 := 25.3 * lado
	b.superficie(Vector3(0, DECK_Y, 0), Vector3.UP, Vector3.RIGHT, Vector3.BACK,
		Vector2(minf(x0, x1), z - 22.0), Vector2(maxf(x0, x1), z + 22.0), Vector2(r.randf_range(x0, x1), z), r.randf() * TAU)
	b.fuga_borda = Vector2(x1, z)


func _ferrolho_fachada(r: RandomNumberGenerator, p: Dictionary) -> void:
	var topo: float = p["topo"]
	if topo < PISO + 12.0:
		return
	var b := _novo("ferrolho", r)
	if b == null:
		return
	# na parede: "chão" do bicho = fachada (normal +X); u ao longo de z, v para cima
	var za: float = p["za"]
	var zb: float = p["zb"]
	var y0 := maxf(PISO + 6.0, 8.0)
	var y1 := minf(topo - 3.0, 44.0)
	if y1 <= y0:
		y1 = y0 + 1.0
	b.superficie(Vector3(float(p["x"]) + 0.05, 0.0, 0.0), Vector3.RIGHT, Vector3.BACK, Vector3.UP,
		Vector2(za + 2.0, y0), Vector2(zb - 2.0, y1), Vector2(r.randf_range(za + 3.0, zb - 3.0), r.randf_range(y0, y1)),
		r.randf() * TAU)
	b.parede = true
	b.fuga_borda = Vector2(b.s.x, y1)


func _ferrolho_telhado(r: RandomNumberGenerator, p: Dictionary) -> void:
	var topo: float = p["topo"]
	if topo < 10.0 or topo > 36.0:
		return
	var b := _novo("ferrolho", r)
	if b == null:
		return
	var xf: float = p["x"]
	var za: float = p["za"]
	var zb: float = p["zb"]
	b.superficie(Vector3(0, topo, 0), Vector3.UP, Vector3.RIGHT, Vector3.BACK,
		Vector2(xf - 7.0, za + 2.0), Vector2(xf - 1.8, zb - 2.0), Vector2(r.randf_range(xf - 4.0, xf - 2.0), r.randf_range(za + 3.0, zb - 3.0)),
		r.randf() * TAU)
	b.fuga_borda = Vector2(xf - 7.0, b.s.y)


func _escumeiro(r: RandomNumberGenerator, pos: Vector3) -> void:
	var b := _novo("escumeiro", r)
	if b == null:
		return
	b.estado = "vagar"
	b.yaw = r.randf() * TAU
	b.yaw_quer = b.yaw
	b.no.position = Vector3(pos.x, NIVEL_LAGO - 0.08, pos.z)
	b.no.basis = Basis(Vector3.UP, b.yaw).scaled(Vector3.ONE * b.escala)


func _vigia(r: RandomNumberGenerator, pos: Vector3) -> void:
	var b := _novo("vigia", r)
	if b == null:
		return
	b.estado = "patrulha"
	b.patrulha_x = pos.x
	b.patrulha_y = pos.y
	b.sentido = 1.0 if r.randf() < 0.5 else -1.0
	b.yaw = 0.0 if b.sentido < 0.0 else PI
	b.no.position = pos
	b.no.basis = Basis(Vector3.UP, b.yaw).scaled(Vector3.ONE * b.escala)
	b.feixes.append(_feixe(b.no, "vigia"))


func _colosso(z: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = int(absf(z))
	var b := _novo("guindarrao", r)
	if b == null:
		return
	b.escala = 1.0
	b.no.scale = Vector3.ONE
	b.estado = "andar"
	b.yaw = PI     # a garra (frente do modelo, -Z) para o lado da nave
	b.no.position = Vector3(0.0, Y_COLOSSO, z)
	b.no.basis = Basis(Vector3.UP, b.yaw)
	b.rig.chao = _chao_colosso
	b.malha.visibility_range_end = 0.0
	for k in b.rig.pernas.size():
		b._ph.append(0.0)
	for i in 3:
		var c := Carga.new()
		c.bicho = b
		c.i = i
		c.hp = float(ESP["guindarrao"]["hp_carga"])
		b.cargas.append(c)
	b.feixes.append(_feixe(b.no, "colosso_d"))
	b.feixes.append(_feixe(b.no, "colosso_e"))


func _chao_colosso(x: float, _z: float) -> float:
	return NIVEL_LAGO - 1.6 if x > X_LAGO else PISO


# =============================================================================
#  Bandos de chispins
# =============================================================================
func _bando_poleiro(r: RandomNumberGenerator, lado: float, z: float, qtd: int) -> void:
	if not _aquecido:
		_aquecer()
	var malha := ModelosFaunaFerrum.malha_bando()
	if malha == null:
		return
	qtd = clampi(qtd, 5, 18)
	var bd := Bando.new()
	bd.fauna = self
	bd.tipo = "poleiro"
	bd.lado = lado
	bd.escala = r.randf_range(2.3, 2.8)
	bd.centro = Vector3(lado * X_GUARDA, Y_GUARDA, z)
	var pontos: Array = []
	# dois na luminária do poste mais perto (postes a 12,5 e 37,5 m do início
	# de cada trecho de 50 m), o resto no corrimão
	var z0 := -floorf(-z / 50.0) * 50.0
	var zp := z0 - 12.5 if absf(z - (z0 - 12.5)) < absf(z - (z0 - 37.5)) else z0 - 37.5
	for k in 2:
		pontos.append([Vector3(lado * (26.2 - k * 1.1), DECK_Y + 8.3, zp + r.randf_range(-0.15, 0.15)), r.randf() * TAU])
	var passo := bd.escala / 1.8
	var zz := z - qtd * 0.75 * passo
	for i in qtd - 2:
		zz += r.randf_range(1.15, 1.9) * passo
		pontos.append([Vector3(lado * X_GUARDA, Y_GUARDA, zz), (-PI * 0.5 if lado > 0.0 else PI * 0.5) + r.randf_range(-1.2, 1.2)])
	bd.iniciar(malha, pontos, r)
	add_child(bd.mmi)
	bandos.append(bd)


func _bando_roda(r: RandomNumberGenerator, c: Vector3, qtd: int) -> void:
	if not _aquecido:
		_aquecer()
	var malha := ModelosFaunaFerrum.malha_bando()
	if malha == null:
		return
	qtd = clampi(qtd, 4, 14)
	var bd := Bando.new()
	bd.fauna = self
	bd.tipo = "roda"
	bd.escala = r.randf_range(2.4, 2.9)
	bd.centro = c
	bd.raio_roda = r.randf_range(14.0, 24.0)
	var pontos: Array = []
	for i in qtd:
		pontos.append([c, 0.0])
	bd.iniciar(malha, pontos, r)
	add_child(bd.mmi)
	bandos.append(bd)


# =============================================================================
#  Aquecimento: compila shaders e partículas antes de aparecerem
# =============================================================================
func _aquecer() -> void:
	_aquecido = true
	if fase.trilho == null:
		return
	var a := ModelosFaunaFerrum.criar("fauna_aquecer_ferrum")
	if a != null:
		fase.trilho.add_child(a)
		a.position = Vector3(-1.5, -0.5, -12.0)
		var f := MeshInstance3D.new()
		f.mesh = _malha_feixe("vigia")
		f.material_override = _mat_feixe()
		f.scale = Vector3.ONE * 0.02
		a.add_child(f)
		var o := MeshInstance3D.new()
		o.mesh = _malha_onda()
		o.material_override = _mat_onda()
		o.scale = Vector3.ONE * 0.02
		o.position.x = 1.0
		a.add_child(o)
		get_tree().create_timer(0.5, false).timeout.connect(a.queue_free)
	var p := fase.trilho.global_position + Vector3(1.5, -0.5, -14.0)
	for tipo in ["faiscas", "pecas", "fumaca", "respingo", "vapor", "fuligem", "vidro", "arco"]:
		rajada(p, tipo, 0.02)
	for nome in ["guindarrao_chamado", "guindarrao_urro", "passo_guindarrao", "chispim_chamado", "chispim_urro",
			"ferrolho_chamado", "ferrolho_urro", "ferrolho_fecha", "escumeiro_chamado", "escumeiro_urro",
			"vigia_chamado", "vigia_urro", "queda_metal", "golpe_metal", "respingo_metal"]:
		_som(nome)


# =============================================================================
#  Laço
# =============================================================================
func _process(delta: float) -> void:
	if fase == null or fase.jogador == null:
		return
	_quadro += 1
	var t_ini := Time.get_ticks_usec()
	var nave := fase.jogador.global_position
	_voz_cd = maxf(0.0, _voz_cd - delta)
	if com_ambiente:
		_ambiente(delta, nave)
	_atualizar_ondas(delta)
	if not com_bichos:
		return
	var cam := get_viewport().get_camera_3d()
	var olho := cam.global_position if cam != null else nave
	var frente := -cam.global_transform.basis.z if cam != null else Vector3.FORWARD
	var spot_v: Bicho = null
	var spot_c: Bicho = null
	var melhor_v := 170.0
	var i := bichos.size() - 1
	while i >= 0:
		var b: Bicho = bichos[i]
		if not is_instance_valid(b.no):
			bichos.remove_at(i)
			i -= 1
			continue
		var pos := b.no.global_position
		var colosso := b.esp == "guindarrao"
		# ficou para trás (ou acabou): some
		if b.acabou or pos.z > nave.z + (260.0 if colosso else 70.0):
			b.liberar()
			bichos.remove_at(i)
			i -= 1
			continue
		b.pensar(delta, nave)
		# animação com nível de detalhe
		var rel := pos - olho
		var dist := rel.length()
		var visivel := dist < 40.0 or rel.dot(frente) > -dist * 0.25 or colosso
		var cada := 0
		if colosso:
			cada = 1 if dist < 400.0 else (2 if dist < 1500.0 else 0)
		elif visivel:
			cada = 1 if dist < 70.0 else (2 if dist < 150.0 else (4 if dist < 340.0 else 0))
		b.acum += delta
		if cada > 0 and (_quadro + b.id_quadro) % cada == 0:
			b.rig.atualizar(minf(b.acum, 0.25))
			b.acum = 0.0
			b.depois_da_pose()
		# sombra só de perto
		var lim_sombra := 320.0 if colosso else 55.0
		var sombra := dist < lim_sombra and Game.sombras_ativas()
		if sombra != b.sombra:
			b.sombra = sombra
			b.malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# colisão para os tiros só perto do trilho
		var lateral := 150.0 if b.esp == "escumeiro" else (90.0 if colosso else 80.0)
		var fundo := 430.0 if colosso else 330.0
		var perto := b.vivo and absf(pos.x - nave.x) < lateral and pos.z < nave.z + 30.0 and pos.z > nave.z - fundo
		if perto and b.area == null:
			b.criar_area()
		elif not perto and b.area != null:
			b.area.queue_free()
			b.area = null
		if colosso:
			b.areas_cargas(perto)
		# holofotes de verdade (só um de cada, no melhor nível de qualidade)
		if b.esp == "vigia" and b.vivo and dist < melhor_v:
			melhor_v = dist
			spot_v = b
		elif colosso and dist < 520.0:
			spot_c = b
		i -= 1
	_spots(spot_v, spot_c)
	var j := bandos.size() - 1
	while j >= 0:
		var bd: Bando = bandos[j]
		if bd.atualizar(delta, nave, olho, frente):
			bd.liberar()
			bandos.remove_at(j)
		j -= 1
	_us += Time.get_ticks_usec() - t_ini
	if Game.args.has("fauna_log") and _quadro % 120 == 0:
		_log(nave)
	if Game.args.has("fauna_dano") and _quadro % 45 == 0:
		_dano_teste(nave)
	if Game.args.has("fauna_fotos"):
		_fotos(delta, nave)


## --fauna_fotos=2.0,3.5 --fauna_saida=/caminho/base (testes): várias
## capturas numa execução (base_1.png, base_2.png...) com a lista dos bichos.
var _t_fotos := 0.0
var _n_fotos := 0


func _fotos(delta: float, nave: Vector3) -> void:
	_t_fotos += delta
	var tempos := str(Game.args["fauna_fotos"]).split(",")
	if _n_fotos >= tempos.size() or _t_fotos < float(tempos[_n_fotos]):
		return
	_n_fotos += 1
	var arq := "%s_%d.png" % [str(Game.args.get("fauna_saida", "user://fauna")), _n_fotos]
	get_viewport().get_texture().get_image().save_png(arq)
	print("foto ", arq)
	_log(nave)


func _spots(v: Bicho, c: Bicho) -> void:
	if _spot_vigia != null:
		_spot_vigia.visible = v != null and v.vivo
		if _spot_vigia.visible:
			_spot_vigia.global_transform = v.luz_holofote()
			_spot_vigia.light_energy = 7.0 * v.forca_feixe
	if _spot_colosso != null:
		_spot_colosso.visible = c != null
		if c != null:
			_spot_colosso.global_transform = c.luz_holofote()
			_spot_colosso.light_energy = 9.0 * c.forca_feixe


## --fauna_dano (testes): a cada 45 quadros um tiro no alvo vivo mais perto
## da nave (até 260 m à frente) e, de vez em quando, uma bomba nele.
func _dano_teste(nave: Vector3) -> void:
	var alvo: Object = null
	var ponto := Vector3.ZERO
	var melhor := 260.0
	var nome := ""
	for b: Bicho in bichos:
		if not b.vivo or not is_instance_valid(b.no):
			continue
		if b.esp == "guindarrao":
			for c: Carga in b.cargas:
				if c.viva:
					var pc := c.centro_mundo()
					var dc := pc.distance_to(nave)
					if dc < melhor and pc.z < nave.z:
						melhor = dc
						alvo = c
						ponto = pc
						nome = "guindarrao_carga%d" % c.i
			continue
		var p := b.centro_mundo()
		var d := p.distance_to(nave)
		if d < melhor and p.z < nave.z:
			melhor = d
			alvo = b
			ponto = p
			nome = b.esp + ":" + b.estado
	for bd: Bando in bandos:
		var k := bd.mais_perto(nave)
		if k >= 0:
			var p: Vector3 = bd.pos[k]
			var d := p.distance_to(nave)
			if d < melhor and p.z < nave.z:
				melhor = d
				alvo = bd
				ponto = p
				nome = "chispim"
	if alvo == null:
		return
	if _quadro % 450 == 0:
		explosao(ponto)
		nome += " (bomba)"
	else:
		alvo.call("receber_dano", 4.0, ponto)
	print("FAUNA_DANO %s d=%.0f" % [nome, melhor])


func _log(nave: Vector3) -> void:
	var t := "FAUNA nave z=%.0f y=%.1f, %d bichos, %d bandos, %d ondas, %d vozes, %.3f ms/quadro:" % [nave.z, nave.y,
			bichos.size(), bandos.size(), _ondas.size(), _sons.size(), _us / 120000.0]
	_us = 0
	for b: Bicho in bichos:
		var p := b.no.global_position - nave
		t += " %s(%s %.0f,%.0f,%.0f)" % [b.esp, b.estado, p.x, p.y, p.z]
	for bd: Bando in bandos:
		var p := bd.centro - nave
		var voando := 0
		var soma := Vector3.ZERO
		for k in bd.n:
			if bd.est[k] == 1:
				voando += 1
				soma += bd.pos[k]
		var pv := (soma / maxf(voando, 1) - nave) if voando > 0 else Vector3.ZERO
		t += " bando_%s(%d/%d %.0f,%.0f,%.0f voando %d em %.0f,%.0f,%.0f)" % [bd.tipo, bd.vivos, bd.n, p.x, p.y, p.z, voando, pv.x, pv.y, pv.z]
	print(t)


# =============================================================================
#  Bomba e pontos
# =============================================================================
## Bomba: quem está perto leva dano; quem está longe se assusta.
func explosao(pos: Vector3) -> void:
	if not com_bichos:
		return
	for b: Bicho in bichos.duplicate():
		if not b.vivo or not is_instance_valid(b.no):
			continue
		if b.esp == "guindarrao":
			for c: Carga in b.cargas:
				if c.viva and c.centro_mundo().distance_to(pos) < 22.0:
					c.receber_dano(14.0, c.centro_mundo())
			if b.no.global_position.distance_to(pos) < 90.0:
				b.receber_dano(14.0, pos)
			continue
		var d := b.centro_mundo().distance_to(pos)
		if d < 28.0:
			b.receber_dano(14.0, b.centro_mundo())
		elif d < 120.0:
			b.alarmar(pos)
	for bd: Bando in bandos:
		bd.explosao(pos)


## Bônus de pontos (pelo placar da fase, sem contar abate: missões, chefe e
## Arcade não veem a fauna).
func pontuar(pontos: int) -> void:
	if fase.arcade != null:
		return
	fase.pontos += pontos


## Altura do que está embaixo de (x, z): viaduto, lago ou chão da cidade.
func chao(x: float, _z: float) -> float:
	if absf(x) < DECK_MEIA:
		return DECK_Y
	if x > X_LAGO:
		return NIVEL_LAGO
	return PISO


# =============================================================================
#  Sons
# =============================================================================
func voz(nome: String, volume: float, pos: Vector3, prioridade: bool = false, tom: float = 1.0, alcance: float = 30.0) -> void:
	if _voz_cd > 0.0 and not prioridade:
		return
	var s := _som(nome)
	if s == null or fase.jogador == null:
		return
	var d := pos.distance_to(fase.jogador.global_position)
	var vol := volume - clampf((d - alcance) / (alcance * 0.4), 0.0, 22.0)
	if vol < -40.0:
		return
	_voz_cd = 0.35
	var p := _vozes[_vez]
	_vez = (_vez + 1) % _vozes.size()
	p.stream = s
	p.volume_db = vol
	p.pitch_scale = clampf(tom * randf_range(0.94, 1.06), 0.4, 2.5)
	p.play()


func passo(pos: Vector3) -> void:
	var s := _som("passo_guindarrao")
	if s == null or fase.jogador == null:
		return
	var d := pos.distance_to(fase.jogador.global_position)
	var vol := -4.0 - clampf((d - 90.0) / 35.0, 0.0, 24.0)
	if vol < -36.0:
		return
	_voz_passo.stream = s
	_voz_passo.volume_db = vol
	_voz_passo.pitch_scale = randf_range(0.9, 1.08)
	_voz_passo.play()


## Vozes pré-geradas (ferramentas/som/fauna_ferrum_sons.py): OGG em
## audio/fauna/. null se o arquivo não existir.
static func _som(nome: String) -> AudioStream:
	if _sons.has(nome):
		return _sons[nome]
	var arq := PASTA_SONS + nome + ".ogg"
	var s: AudioStream = load(arq) if ResourceLoader.exists(arq) else null
	_sons[nome] = s
	return s


# =============================================================================
#  Efeitos: rajadas de partículas, anéis no metal, cones de luz
# =============================================================================
## Rajada única (one-shot). tam escala tudo (posição, velocidade, grão).
func rajada(pos: Vector3, tipo: String, tam: float, mult: float = 1.0) -> void:
	var p := GPUParticles3D.new()
	var cfg: Array = _cfg_rajada(tipo)
	p.process_material = cfg[0]
	p.draw_pass_1 = cfg[1]
	p.amount = maxi(int(float(cfg[2]) * mult * Game.densidade()), 5)
	p.lifetime = float(cfg[3])
	p.one_shot = true
	p.explosiveness = 0.9
	p.local_coords = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-14, -14, -14), Vector3(28, 30, 28))
	p.scale = Vector3.ONE * maxf(tam, 0.01)
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fase.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.4, false).timeout.connect(p.queue_free)


## Emissor contínuo preso a um nó (as partículas ficam no mundo).
func emissor(tipo: String, qtd: int, tam: float = 1.0) -> GPUParticles3D:
	var cfg: Array = _cfg_rajada(tipo)
	var p := GPUParticles3D.new()
	p.process_material = cfg[0]
	p.draw_pass_1 = cfg[1]
	p.amount = maxi(int(qtd * Game.densidade()), 6)
	p.lifetime = float(cfg[3])
	p.local_coords = false
	p.explosiveness = 0.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	p.scale = Vector3.ONE * tam
	return p


## [ParticleProcessMaterial, QuadMesh, quantidade, vida] por tipo (em cache).
static func _cfg_rajada(tipo: String) -> Array:
	var chave := "rajada_" + tipo
	if _cache.has(chave):
		return _cache[chave]
	var pm := ParticleProcessMaterial.new()
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.albedo_texture = Efeitos.textura_suave()
	var g := Gradient.new()
	var qtd := 24
	var vida := 2.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.direction = Vector3(0, 1, 0)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	match tipo:
		"faiscas":
			# chuva de faíscas do aço cortado
			pm.emission_sphere_radius = 0.3
			pm.spread = 75.0
			pm.initial_velocity_min = 5.0
			pm.initial_velocity_max = 15.0
			pm.gravity = Vector3(0, -18.0, 0)
			pm.scale_min = 0.08
			pm.scale_max = 0.2
			g.set_color(0, Color(2.4, 2.0, 1.2, 1.0))
			g.set_color(1, Color(1.2, 0.3, 0.05, 0.0))
			g.add_point(0.4, Color(2.0, 1.1, 0.35, 1.0))
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			q.size = Vector2(0.5, 0.5)
			qtd = 30
			vida = 0.9
		"pecas":
			# lascas de chapa e parafusos: saem em brasa e esfriam no ar
			pm.emission_sphere_radius = 0.6
			pm.spread = 70.0
			pm.initial_velocity_min = 4.0
			pm.initial_velocity_max = 12.0
			pm.gravity = Vector3(0, -16.0, 0)
			pm.scale_min = 0.25
			pm.scale_max = 0.8
			pm.angular_velocity_min = -720.0
			pm.angular_velocity_max = 720.0
			g.set_color(0, Color(1.6, 0.7, 0.25, 1.0))
			g.set_color(1, Color(0.05, 0.045, 0.04, 0.0))
			g.add_point(0.22, Color(0.12, 0.1, 0.09, 1.0))
			g.add_point(0.85, Color(0.07, 0.06, 0.055, 1.0))
			m.albedo_texture = FaunaPlaneta.textura_losango()
			q.size = Vector2(0.5, 0.36)
			qtd = 16
			vida = 1.8
		"fumaca":
			# fumaça preta de óleo queimado
			pm.emission_sphere_radius = 0.8
			pm.spread = 35.0
			pm.initial_velocity_min = 1.0
			pm.initial_velocity_max = 3.2
			pm.gravity = Vector3(0.4, 1.1, 0)
			pm.damping_min = 0.4
			pm.damping_max = 0.9
			pm.scale_min = 1.6
			pm.scale_max = 3.6
			pm.scale_curve = FaunaPlaneta._curva_crescer()
			g.set_color(0, Color(0.1, 0.085, 0.08, 0.0))
			g.set_color(1, Color(0.16, 0.14, 0.13, 0.0))
			g.add_point(0.1, Color(0.09, 0.075, 0.07, 0.62))
			g.add_point(0.6, Color(0.14, 0.12, 0.11, 0.35))
			q.size = Vector2(1.0, 1.0)
			qtd = 14
			vida = 3.6
		"respingo":
			# gotas de metal derretido
			pm.emission_sphere_radius = 0.6
			pm.spread = 40.0
			pm.initial_velocity_min = 3.0
			pm.initial_velocity_max = 9.0
			pm.gravity = Vector3(0, -17.0, 0)
			pm.scale_min = 0.18
			pm.scale_max = 0.5
			g.set_color(0, Color(2.2, 1.25, 0.4, 1.0))
			g.set_color(1, Color(0.9, 0.18, 0.03, 0.0))
			g.add_point(0.5, Color(1.6, 0.6, 0.12, 0.9))
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			q.size = Vector2(0.5, 0.5)
			qtd = 26
			vida = 1.4
		"vapor":
			# vapor quente subindo do lago
			pm.emission_sphere_radius = 1.2
			pm.spread = 28.0
			pm.initial_velocity_min = 1.5
			pm.initial_velocity_max = 4.5
			pm.gravity = Vector3(0.6, 1.2, 0)
			pm.damping_min = 0.3
			pm.damping_max = 0.8
			pm.scale_min = 2.0
			pm.scale_max = 5.0
			pm.scale_curve = FaunaPlaneta._curva_crescer()
			g.set_color(0, Color(0.9, 0.62, 0.45, 0.0))
			g.set_color(1, Color(0.7, 0.62, 0.58, 0.0))
			g.add_point(0.12, Color(0.95, 0.7, 0.52, 0.34))
			g.add_point(0.6, Color(0.75, 0.66, 0.6, 0.2))
			q.size = Vector2(1.0, 1.0)
			qtd = 12
			vida = 3.0
		"fuligem":
			# poeira escura do chão da cidade (passo do colosso, queda)
			pm.emission_sphere_radius = 1.4
			pm.spread = 80.0
			pm.initial_velocity_min = 1.0
			pm.initial_velocity_max = 4.0
			pm.gravity = Vector3(0, -0.4, 0)
			pm.damping_min = 0.8
			pm.damping_max = 1.6
			pm.scale_min = 1.6
			pm.scale_max = 3.8
			pm.scale_curve = FaunaPlaneta._curva_crescer()
			g.set_color(0, Color(0.3, 0.24, 0.2, 0.0))
			g.set_color(1, Color(0.26, 0.21, 0.18, 0.0))
			g.add_point(0.12, Color(0.32, 0.26, 0.21, 0.5))
			g.add_point(0.6, Color(0.27, 0.22, 0.19, 0.3))
			q.size = Vector2(1.0, 1.0)
			qtd = 22
			vida = 2.8
		"vidro":
			# a lente do holofote estourando
			pm.emission_sphere_radius = 0.4
			pm.spread = 60.0
			pm.initial_velocity_min = 3.0
			pm.initial_velocity_max = 9.0
			pm.gravity = Vector3(0, -14.0, 0)
			pm.scale_min = 0.12
			pm.scale_max = 0.32
			pm.angular_velocity_min = -540.0
			pm.angular_velocity_max = 540.0
			g.set_color(0, Color(2.2, 2.1, 1.9, 1.0))
			g.set_color(1, Color(0.6, 0.7, 0.9, 0.0))
			g.add_point(0.5, Color(1.2, 1.25, 1.4, 0.8))
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_texture = FaunaPlaneta.textura_losango()
			q.size = Vector2(0.5, 0.8)
			qtd = 22
			vida = 1.2
		"arco":
			# curto-circuito: chispas azuladas, rápidas, sem gravidade
			pm.emission_sphere_radius = 0.7
			pm.spread = 180.0
			pm.initial_velocity_min = 2.0
			pm.initial_velocity_max = 7.0
			pm.gravity = Vector3.ZERO
			pm.damping_min = 6.0
			pm.damping_max = 10.0
			pm.scale_min = 0.08
			pm.scale_max = 0.22
			g.set_color(0, Color(2.0, 2.4, 3.2, 1.0))
			g.set_color(1, Color(0.4, 0.6, 1.4, 0.0))
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_texture = FaunaPlaneta.textura_estrela()
			q.size = Vector2(0.9, 0.9)
			qtd = 14
			vida = 0.35
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	q.material = m
	var r := [pm, q, qtd, vida]
	_cache[chave] = r
	return r


## Anel incandescente se abrindo no metal derretido (remada, passo, bolha).
const ONDA := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(1.0, 0.62, 0.22);
uniform float energia = 2.6;
instance uniform float vida = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float larg = mix(0.06, 0.22, vida);
	float anel = 1.0 - smoothstep(0.0, larg, abs(r - 0.8));
	float miolo = (1.0 - smoothstep(0.0, 0.75, r)) * 0.35 * (1.0 - vida);
	float a = (anel + miolo) * (1.0 - vida) * (1.0 - vida) * (1.0 - smoothstep(0.92, 1.0, r));
	float dist = length(VERTEX);
	a *= exp(-dist * 0.0022);
	ALBEDO = mix(cor, vec3(1.0, 0.9, 0.6), anel * (1.0 - vida)) * a * energia;
}
"""

## Cone de luz do holofote (aditivo, mais forte junto da lente).
const FEIXE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(1.0, 0.88, 0.66);
uniform float energia = 0.9;
instance uniform float forca = 1.0;
instance uniform float altura = 26.0;
instance uniform float raio = 5.5;
varying float v_t;
varying float v_dentro;
void vertex() {
	v_t = clamp(0.5 - VERTEX.y / altura, 0.0, 1.0);
	// câmera dentro do cone (ou logo além da boca): as paredes viram um véu
	// na tela inteira, então o feixe quase some
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	float tc = 0.5 - cam.y / altura;
	float rc = mix(raio * 0.06, raio, clamp(tc, 0.0, 1.8));
	v_dentro = smoothstep(rc * 1.7, rc * 0.9, length(cam.xz)) * smoothstep(-0.12, 0.0, tc);
}
void fragment() {
	float borda = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.8);
	float a = borda * (1.0 - smoothstep(0.35, 1.0, v_t)) * smoothstep(0.0, 0.05, v_t) * (1.0 - 0.55 * v_t);
	float dist = length(VERTEX);
	// perto da câmera some (a nave atravessando o cone não vê um véu)
	a *= exp(-dist * 0.0028) * smoothstep(5.0, 24.0, dist) * (1.0 - 0.9 * v_dentro);
	ALBEDO = cor * a * energia * forca;
}
"""


static func _mat_onda() -> ShaderMaterial:
	if _cache.has("mat_onda"):
		return _cache["mat_onda"]
	var s := Shader.new()
	s.code = ONDA
	var m := ShaderMaterial.new()
	m.shader = s
	_cache["mat_onda"] = m
	return m


static func _malha_onda() -> PlaneMesh:
	if _cache.has("malha_onda"):
		return _cache["malha_onda"]
	var p := PlaneMesh.new()
	p.size = Vector2(2.0, 2.0)
	_cache["malha_onda"] = p
	return p


static func _mat_feixe() -> ShaderMaterial:
	if _cache.has("mat_feixe"):
		return _cache["mat_feixe"]
	var s := Shader.new()
	s.code = FEIXE
	var m := ShaderMaterial.new()
	m.shader = s
	_cache["mat_feixe"] = m
	return m


## Cone: ponta estreita em +Y (na lente), boca larga em -Y.
static func _malha_feixe(tipo: String) -> CylinderMesh:
	var chave := "feixe_" + ("colosso" if tipo.begins_with("colosso") else "vigia")
	if _cache.has(chave):
		return _cache[chave]
	var c := CylinderMesh.new()
	if tipo.begins_with("colosso"):
		c.top_radius = 0.5
		c.bottom_radius = 8.5
		c.height = 46.0
	else:
		c.top_radius = 0.32
		c.bottom_radius = 5.5
		c.height = 26.0
	c.radial_segments = 20
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	_cache[chave] = c
	return c


func _feixe(pai: Node3D, tipo: String) -> MeshInstance3D:
	var f := MeshInstance3D.new()
	f.mesh = _malha_feixe(tipo)
	f.material_override = _mat_feixe()
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.set_instance_shader_parameter("altura", (f.mesh as CylinderMesh).height)
	f.set_instance_shader_parameter("raio", (f.mesh as CylinderMesh).bottom_radius)
	f.set_meta("tipo", tipo)
	f.set_meta("ganho", 1.7 if tipo.begins_with("colosso") else 1.0)
	f.extra_cull_margin = 4.0
	pai.add_child(f)
	return f


func onda(pos: Vector3, r0: float, r1: float, dur: float) -> void:
	if _ondas.size() >= 48:
		return
	var o := MeshInstance3D.new()
	o.mesh = _malha_onda()
	o.material_override = _mat_onda()
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(o)
	o.position = Vector3(pos.x, NIVEL_LAGO + 0.06, pos.z)
	o.scale = Vector3.ONE * r0
	o.rotation.y = randf() * TAU
	_ondas.append([o, 0.0, dur, r0, r1])


func _atualizar_ondas(delta: float) -> void:
	var i := _ondas.size() - 1
	while i >= 0:
		var it: Array = _ondas[i]
		var o: MeshInstance3D = it[0]
		it[1] = float(it[1]) + delta
		var f := float(it[1]) / float(it[2])
		if f >= 1.0 or not is_instance_valid(o):
			if is_instance_valid(o):
				o.queue_free()
			_ondas.remove_at(i)
		else:
			var e := 1.0 - pow(1.0 - f, 2.2)
			o.scale = Vector3.ONE * lerpf(float(it[3]), float(it[4]), e)
			o.set_instance_shader_parameter("vida", f)
		i -= 1


## Respingo no lago: gotas incandescentes, anel e um pouco de vapor.
func respingo(pos: Vector3, tam: float, som := true) -> void:
	var p := Vector3(pos.x, NIVEL_LAGO + 0.2, pos.z)
	rajada(p, "respingo", tam)
	onda(p, 0.6 * tam, 5.5 * tam, 1.6 + 0.4 * tam)
	if tam > 1.0:
		rajada(p + Vector3(0, 1.0, 0), "vapor", tam * 0.8)
	if som:
		voz("respingo_metal", -10.0 + minf(tam, 3.0) * 2.0, p, false, 1.2 / sqrt(maxf(tam, 0.3)))


## Cenário vivo: bolhas estourando no lago de metal à frente da nave.
func _ambiente(delta: float, nave: Vector3) -> void:
	_t_bolha -= delta
	if _t_bolha > 0.0:
		return
	_t_bolha = randf_range(0.3, 0.75) / maxf(Game.densidade(), 0.3)
	var p := Vector3(randf_range(40.0, 160.0), NIVEL_LAGO, nave.z - randf_range(50.0, 340.0))
	var tam := randf_range(0.5, 1.3)
	rajada(p + Vector3(0, 0.2, 0), "respingo", tam * 0.6, 0.5)
	onda(p, 0.4 * tam, 4.0 * tam, 1.8)
	if randf() < 0.2:
		rajada(p + Vector3(0, 1.0, 0), "vapor", tam)


# =============================================================================
#  Um bicho de esqueleto (ferrolho, escumeiro, vigia, guindarrão)
# =============================================================================
class Bicho extends RefCounted:
	static var _contador := 0
	var fauna: FaunaFerrum
	var esp := ""
	var cfg: Dictionary
	var no: Node3D
	var rig: ModelosFaunaFerrum.Rig
	var malha: MeshInstance3D
	var area: Area3D = null
	var escala := 1.0
	var hp := 1.0
	var vivo := true
	var acabou := false
	var estado := "catar"
	var t_estado := 0.0
	var t_vida := 0.0
	var t_decide := 2.0
	var semente := 0.0
	var acum := 0.0
	var id_quadro := 0
	var sombra := false
	var golpe := 0.0
	var curto := 0.0
	var queimado := 0.0
	var calor := 1.0
	var _p_brilho := -1.0
	var _p_golpe := -1.0
	var _p_queimado := -1.0
	var _p_calor := -1.0
	var _t_pecas := 0.0
	var _t_faisca := 0.0
	# superfície onde anda (ferrolho): chão, telhado ou fachada
	var sup_o := Vector3.ZERO
	var sup_n := Vector3.UP
	var sup_u := Vector3.RIGHT
	var sup_v := Vector3.BACK
	var s := Vector2.ZERO
	var s_min := Vector2.ZERO
	var s_max := Vector2.ZERO
	var s_alvo := Vector2.ZERO
	var ang := 0.0
	var parede := false
	var fuga_borda := Vector2.ZERO
	# movimento livre (escumeiro, vigia, colosso, carcaça caindo)
	var yaw := 0.0
	var yaw_quer := 0.0
	var vel := Vector3.ZERO
	var giro := Vector3.ZERO
	var fumaca: GPUParticles3D = null
	var feixes: Array = []
	var forca_feixe := 1.0
	var fade_feixe := 1.0
	var _p_feixe := -1.0
	# vigia
	var patrulha_x := -38.0
	var patrulha_y := 30.0
	var sentido := 1.0
	var avisou := false
	var _acel := Vector3.ZERO
	# colosso
	var cargas: Array = []
	var _ph: Array = []
	var olhar_t := 0.0
	var buzinou := 0
	var t_urro := 0.0

	func _init() -> void:
		_contador += 1
		id_quadro = _contador % 4

	func liberar() -> void:
		if is_instance_valid(fumaca) and fumaca.get_parent() != no:
			fumaca.queue_free()
		if is_instance_valid(no):
			no.queue_free()
		area = null
		for c: Carga in cargas:
			c.area = null
		cargas.clear()

	## Centro do corpo no mundo (alvo dos testes e da bomba).
	func centro_mundo() -> Vector3:
		match esp:
			"ferrolho":
				return no.global_transform * Vector3(0, 1.3, 0)
			"escumeiro":
				return no.global_transform * Vector3(0, 1.3, 0)
			"guindarrao":
				return no.global_transform * Vector3(0, 50.0, 0)
		return no.global_position

	# ------------------------------------------------------------------
	#  superfície (ferrolho)
	# ------------------------------------------------------------------
	func superficie(o: Vector3, n: Vector3, u: Vector3, v: Vector3, smin: Vector2, smax: Vector2, s0: Vector2, a0: float) -> void:
		sup_o = o
		sup_n = n
		sup_u = u
		sup_v = v
		s_min = smin
		s_max = smax
		s = s0.clamp(smin, smax)
		s_alvo = s
		ang = a0
		estado = "catar"
		_posicionar()

	func _posicionar() -> void:
		var f := sup_u * cos(ang) + sup_v * sin(ang)
		var dir := f.cross(sup_n)
		no.transform = Transform3D(Basis(dir, sup_n, -f).scaled(Vector3.ONE * escala), sup_o + sup_u * s.x + sup_v * s.y)

	## Anda na superfície em direção a s_alvo; true quando chegou.
	func _andar_sup(dt: float, v: float) -> bool:
		var d := s_alvo - s
		if d.length() < 0.4:
			rig.vel = 0.0
			return true
		var a := atan2(d.y, d.x)
		var dif := wrapf(a - ang, -PI, PI)
		ang += clampf(dif, -2.2 * dt, 2.2 * dt)
		var anda := v * clampf(1.0 - absf(dif) / 1.6, 0.15, 1.0)
		s += Vector2(cos(ang), sin(ang)) * anda * dt
		s = s.clamp(s_min, s_max)
		rig.vel = anda / escala
		rig.correr = clampf((rig.vel - rig.v_andar) / maxf(rig.v_correr - rig.v_andar, 0.1), 0.0, 1.0)
		return false

	# ------------------------------------------------------------------
	func pensar(dt: float, nave: Vector3) -> void:
		t_estado += dt
		t_vida += dt
		golpe = maxf(0.0, golpe - dt * 5.0)
		curto = maxf(0.0, curto - dt)
		_t_pecas = maxf(0.0, _t_pecas - dt)
		olhar_t = maxf(0.0, olhar_t - dt)
		t_urro = maxf(0.0, t_urro - dt)
		rig.olhar_alvo = nave
		if not feixes.is_empty():
			# o cone some quando a nave está dentro dele (perto da lente)
			var d_luz := no.global_position.distance_to(nave)
			if esp == "guindarrao":
				d_luz = (no.global_transform * Vector3(0, 46.0, -40.0)).distance_to(nave)
				fade_feixe = clampf((d_luz - 18.0) / 45.0, 0.12, 1.0)
			else:
				fade_feixe = clampf((d_luz - 10.0) / 30.0, 0.1, 1.0)
		match esp:
			"ferrolho":
				_pensar_ferrolho(dt, nave)
			"escumeiro":
				_pensar_escumeiro(dt, nave)
			"vigia":
				_pensar_vigia(dt, nave)
			"guindarrao":
				_pensar_colosso(dt, nave)
		_shader()

	## Uniformes por instância: clarão do tiro, luzes (curto-circuito), carcaça.
	func _shader() -> void:
		var br := 1.0
		if not vivo:
			br = 0.0 if curto <= 0.0 else (1.0 if randf() < 0.35 else 0.0)
		elif curto > 0.0:
			br = 1.0 if randf() < 0.55 else 0.15
		forca_feixe = br * fade_feixe
		if absf(br - _p_brilho) > 0.01:
			_p_brilho = br
			malha.set_instance_shader_parameter("brilho", br)
		if absf(forca_feixe - _p_feixe) > 0.02:
			_p_feixe = forca_feixe
			for f: MeshInstance3D in feixes:
				if is_instance_valid(f):
					f.set_instance_shader_parameter("forca", forca_feixe * float(f.get_meta("ganho", 1.0)))
		if absf(golpe - _p_golpe) > 0.02 or (golpe == 0.0 and _p_golpe != 0.0):
			_p_golpe = golpe
			malha.set_instance_shader_parameter("golpe", golpe)
		if absf(queimado - _p_queimado) > 0.01:
			_p_queimado = queimado
			malha.set_instance_shader_parameter("queimado", queimado)
		if absf(calor - _p_calor) > 0.01:
			_p_calor = calor
			malha.set_instance_shader_parameter("calor", calor)

	## Depois de cada pose: cones de luz, passos do colosso.
	func depois_da_pose() -> void:
		for f: MeshInstance3D in feixes:
			if not is_instance_valid(f):
				continue
			var tipo := str(f.get_meta("tipo"))
			var alt := (f.mesh as CylinderMesh).height
			if tipo == "vigia":
				f.transform = rig.pele("holofote") * Transform3D(_base_cone(Vector3(0, 0, -1)), Vector3(0, -0.05, -1.45 - alt * 0.5))
			else:
				var sx := 1.0 if tipo == "colosso_d" else -1.0
				var dir := Vector3(sx * 0.1, -0.42, -1.0).normalized()
				var p0 := Vector3(sx * 1.35, 47.8, -40.9)
				f.transform = rig.pele("cabeca") * Transform3D(_base_cone(dir), p0 + dir * alt * 0.5)
		if esp == "guindarrao":
			passos()

	## Base do cone com a boca larga para dir (o +Y da malha aponta para trás).
	static func _base_cone(dir: Vector3) -> Basis:
		var y := -dir.normalized()
		var x := y.cross(Vector3.UP)
		if x.length() < 0.01:
			x = y.cross(Vector3.FORWARD)
		x = x.normalized()
		return Basis(x, y, x.cross(y))

	## Onde fica a luz de verdade (SpotLight3D) deste bicho.
	func luz_holofote() -> Transform3D:
		var t: Transform3D
		if esp == "vigia":
			t = no.global_transform * rig.pele("holofote") * Transform3D(Basis.IDENTITY, Vector3(0, -0.05, -1.5))
		else:
			var dir := Vector3(0.0, -0.42, -1.0).normalized()
			t = no.global_transform * rig.pele("cabeca") * Transform3D(_base_cone(dir) * Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 47.6, -41.2))
		return t.orthonormalized()

	# ------------------------------------------------------------------
	#  ferrolho
	# ------------------------------------------------------------------
	func _pensar_ferrolho(dt: float, nave: Vector3) -> void:
		var pos := no.global_position
		var d := pos.distance_to(nave)
		match estado:
			"morrendo":
				_morrendo_ferrolho(dt)
				return
			"caindo":
				_cair(dt)
				return
			"desabar":
				rig.morte = minf(1.0, rig.morte + dt / 0.55)
				if rig.morte >= 1.0:
					_mudar("morto")
				return
			"morto":
				return
		# a nave chegando baixo e perto: fecha-se ou foge
		var chegando := d < 64.0 and nave.z > pos.z - 12.0
		if parede:
			chegando = chegando and absf(nave.x - pos.x) < 62.0
		else:
			chegando = chegando and nave.y - pos.y < 18.0
		rig.olhar_quer = 1.0 if d < 130.0 and estado != "fechado" else 0.0
		match estado:
			"catar":
				rig.catar_quer = 1.0
				rig.vel = 0.0
				rig.fechar_quer = 0.0
				if chegando:
					alarmar(nave)
				elif t_estado > t_decide:
					s_alvo = Vector2(randf_range(s_min.x, s_max.x), randf_range(s_min.y, s_max.y))
					if s_alvo.distance_to(s) > 7.0:
						s_alvo = s + (s_alvo - s).normalized() * 7.0
					_mudar("andar")
			"andar":
				rig.catar_quer = 0.0
				if chegando:
					alarmar(nave)
				elif _andar_sup(dt, rig.v_andar * escala) or t_estado > 9.0:
					t_decide = randf_range(2.0, 5.0)
					_mudar("catar")
			"fugir":
				rig.catar_quer = 0.0
				rig.fechar_quer = 0.0
				if _andar_sup(dt, rig.v_correr * escala) or t_estado > 3.5:
					_fechar()
			"fechado":
				rig.vel = 0.0
				rig.catar_quer = 0.0
				rig.fechar_quer = 1.0
				if t_estado > 3.0 and (d > 85.0 or nave.z < pos.z - 30.0):
					rig.fechar_quer = 0.0
					t_decide = randf_range(1.0, 3.0)
					_mudar("catar")
		_posicionar()

	func _fechar() -> void:
		_mudar("fechado")
		rig.vel = 0.0
		rig.fechar_quer = 1.0
		fauna.voz("ferrolho_fecha", -8.0, no.global_position, true, 1.0 / sqrt(escala / 1.5))

	## Ameaça: metade se fecha onde está, metade corre (para a borda do
	## viaduto, para o alto da fachada, para longe da beira do telhado).
	func alarmar(_origem: Vector3) -> void:
		if not vivo:
			return
		match esp:
			"ferrolho":
				if estado in ["fechado", "fugir"]:
					return
				if fmod(semente, 1.0) < 0.55:
					_fechar()
				else:
					s_alvo = Vector2(fuga_borda.x, s.y)
					if parede:
						s_alvo = Vector2(s.x + randf_range(-4.0, 4.0), s_max.y)
					_mudar("fugir")
					fauna.voz("ferrolho_chamado", -10.0, no.global_position, false, 1.0 / sqrt(escala / 1.5))
			"escumeiro":
				if estado == "vagar":
					_mudar("fugir")
			"vigia":
				if estado == "patrulha":
					_mudar("inspecionar")

	func _morrendo_ferrolho(dt: float) -> void:
		# curto-circuito: treme, pisca e solta chispas; depois explode
		var c := centro_mundo()
		if t_estado < 0.85:
			curto = 0.3
			rig.assustar(1.0)
			_t_faisca -= dt
			if _t_faisca <= 0.0:
				_t_faisca = 0.12
				var p := c + Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 0.9), randf_range(-1.0, 1.0)) * escala
				Efeitos.faisca(fauna.fase, p, Color(0.6, 0.8, 1.0))
				fauna.rajada(p, "arco", escala * 0.6)
			_posicionar()
			return
		Efeitos.explosao(fauna.fase, c, 1.5 * escala)
		fauna.rajada(c, "pecas", escala * 0.9, 1.4)
		fauna.rajada(c, "fumaca", escala * 0.8)
		fauna.voz("ferrolho_urro", -4.0, c, true, 1.0 / sqrt(escala / 1.5))
		queimado = 0.85
		calor = 0.0
		curto = 0.0
		rig.fechar_quer = 0.0
		_fumegar(c)
		if parede:
			# a carcaça despenca da fachada
			vel = sup_n * 3.5 + Vector3(0, 1.5, 0)
			giro = Vector3(randf_range(-4.0, 4.0), randf_range(-2.0, 2.0), randf_range(-4.0, 4.0))
			rig.morte = 1.0
			_mudar("caindo")
		else:
			_mudar("desabar")

	## Carcaça soltando fumaça (as partículas ficam no mundo).
	func _fumegar(_c: Vector3) -> void:
		if fumaca != null:
			return
		fumaca = fauna.emissor("fumaca", 16, 0.7 * escala)
		no.add_child(fumaca)
		fumaca.position = Vector3(0, 1.2, 0)
		fumaca.emitting = true

	## Queda livre (carcaça da fachada, drone abatido) até bater no chão.
	func _cair(dt: float) -> void:
		vel.y -= 20.0 * dt
		var p := no.position + vel * dt
		no.position = p
		no.basis = (no.basis.orthonormalized() * Basis.from_euler(giro * dt)).orthonormalized().scaled(Vector3.ONE * escala)
		var h := fauna.chao(p.x, p.z)
		if p.y <= h + 0.4:
			_impacto(Vector3(p.x, h, p.z))

	func _impacto(p: Vector3) -> void:
		var lago := p.y < NIVEL_LAGO + 0.5 and p.x > X_LAGO
		if lago:
			fauna.respingo(p, 1.4 * escala / 1.5)
		else:
			fauna.rajada(p + Vector3(0, 0.5, 0), "fuligem", escala * 0.8)
			fauna.rajada(p + Vector3(0, 0.4, 0), "faiscas", escala * 0.8)
		fauna.rajada(p + Vector3(0, 0.6, 0), "pecas", escala * 0.7)
		fauna.voz("queda_metal", -6.0, p, true, 1.2 / sqrt(escala))
		if esp == "vigia":
			Efeitos.explosao(fauna.fase, p + Vector3(0, 0.8, 0), 2.4)
			if is_instance_valid(fumaca):
				fumaca.emitting = false
				fumaca.reparent(fauna.fase)
				var fm := fumaca
				fauna.get_tree().create_timer(fm.lifetime + 0.3, false).timeout.connect(fm.queue_free)
			fumaca = null
			acabou = true
			return
		if lago:
			acabou = true
			return
		no.position = Vector3(p.x, p.y, p.z)
		var yy := randf() * TAU
		no.basis = (Basis(Vector3.UP, yy) * Basis(Vector3.RIGHT, randf_range(-0.25, 0.25))).scaled(Vector3.ONE * escala)
		_mudar("morto")

	# ------------------------------------------------------------------
	#  escumeiro
	# ------------------------------------------------------------------
	func _frente() -> Vector3:
		return Vector3(-sin(yaw), 0.0, -cos(yaw))

	func _pensar_escumeiro(dt: float, nave: Vector3) -> void:
		var pos := no.position
		var d := pos.distance_to(nave)
		match estado:
			"afundar":
				_afundar(dt)
				return
		rig.olhar_quer = 1.0 if d < 160.0 else 0.0
		match estado:
			"vagar":
				rig.remar = 0.3
				if t_estado > t_decide:
					t_decide = randf_range(3.0, 7.0)
					t_estado = 0.0
					yaw_quer = yaw + randf_range(-1.4, 1.4)
				if d < 100.0 and nave.z > pos.z - 20.0:
					alarmar(nave)
					fauna.voz("escumeiro_chamado", -8.0, pos, false, 1.0 / escala)
			"fugir":
				rig.remar = 1.0
				var fora := Vector3(pos.x - nave.x + 60.0, 0.0, pos.z - nave.z - 30.0)
				yaw_quer = atan2(-fora.x, -fora.z)
				if t_estado > 7.0 and d > 140.0:
					_mudar("vagar")
			"saltar":
				rig.remar = 0.0
				vel.y -= 18.0 * dt
		# não sai do lago (nem encosta no muro)
		if pos.x < 42.0:
			yaw_quer = lerp_angle(yaw_quer, -PI * 0.5, 0.2)
		elif pos.x > 190.0:
			yaw_quer = lerp_angle(yaw_quer, PI * 0.5, 0.2)
		yaw = lerp_angle(yaw, yaw_quer, 1.0 - exp(-0.9 * dt))
		# braçada: impulso para a frente e anéis nas pontas dos remos
		if rig.remada_nova and estado != "saltar":
			vel += _frente() * (2.0 + 4.0 * rig.remar) * escala
			if d < 360.0:
				for nome in ["pe_md", "pe_me"]:
					var pw := no.global_transform * rig.ponto(nome)
					fauna.onda(pw, 0.5 * escala, 3.6 * escala, 1.5)
				if d < 160.0:
					fauna.rajada(no.global_transform * rig.ponto("pe_md") + Vector3(0, 0.3, 0), "respingo", 0.45 * escala, 0.4)
					fauna.rajada(no.global_transform * rig.ponto("pe_me") + Vector3(0, 0.3, 0), "respingo", 0.45 * escala, 0.4)
		var horiz := Vector3(vel.x, 0.0, vel.z) * exp(-0.85 * dt)
		vel = Vector3(horiz.x, vel.y, horiz.z)
		pos += vel * dt
		var base := NIVEL_LAGO - 0.08
		if estado == "saltar":
			if pos.y <= base and vel.y < 0.0:
				pos.y = base
				vel.y = 0.0
				fauna.respingo(pos, 1.2 * escala)
				_mudar("fugir")
		else:
			pos.y = base
		no.position = pos
		var inc := clampf(vel.y * 0.03, -0.25, 0.25)
		no.basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, inc)).scaled(Vector3.ONE * escala)
		rig.vel = Vector2(vel.x, vel.z).length() / escala

	## Morte: emborca, a fornalha da barriga estoura e ele afunda no metal.
	func _afundar(dt: float) -> void:
		rig.remar = 0.0
		rig.morte = minf(1.0, rig.morte + dt / 1.1)
		var pos := no.position
		var rol := minf(t_estado * 1.6, 2.5)
		pos.y -= (0.25 + t_estado * 0.9) * dt * escala
		vel = Vector3(vel.x, 0.0, vel.z) * exp(-1.5 * dt)
		pos += vel * dt
		no.position = pos
		no.basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, rol * sentido)).scaled(Vector3.ONE * escala)
		curto = 0.2 if t_estado < 0.7 else 0.0
		if t_estado > 0.7 and _t_faisca >= 0.0:
			_t_faisca = -1.0
			var c := centro_mundo()
			Efeitos.explosao(fauna.fase, c, 2.2 * escala)
			fauna.respingo(c, 2.4 * escala)
			fauna.rajada(c, "pecas", escala, 1.2)
			fauna.voz("escumeiro_urro", -3.0, c, true, 1.0 / escala)
			queimado = 0.8
			calor = 0.0
		if pos.y < NIVEL_LAGO - 4.5 * escala:
			acabou = true

	# ------------------------------------------------------------------
	#  vigia
	# ------------------------------------------------------------------
	func _pensar_vigia(dt: float, nave: Vector3) -> void:
		var pos := no.position
		var d := pos.distance_to(nave)
		if estado == "caindo":
			rig.helices = maxf(0.0, rig.helices - dt * 0.5)
			rig.mira_quer = 0.0
			yaw += dt * 7.0
			giro = Vector3(sin(t_vida * 3.0) * 1.5, 0.0, cos(t_vida * 2.3) * 1.5)
			vel.y -= 16.0 * dt
			pos += vel * dt
			no.position = pos
			no.basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, giro.x * 0.3) * Basis(Vector3.FORWARD, giro.z * 0.3)).scaled(Vector3.ONE * escala)
			var h := fauna.chao(pos.x, pos.z)
			if pos.y <= h + 0.8 * escala:
				_impacto(Vector3(pos.x, h, pos.z))
			return
		var alvo := pos
		var olha := nave
		var veloc := 5.0
		match estado:
			"patrulha":
				alvo = Vector3(patrulha_x, patrulha_y + sin(t_vida * 0.6 + semente) * 1.5, pos.z + sentido * 20.0)
				rig.mira = Vector3(-47.0, patrulha_y - 9.0 + sin(t_vida * 0.5 + semente) * 9.0, pos.z + sin(t_vida * 0.33 + semente) * 18.0 + sentido * 8.0)
				rig.mira_quer = 1.0
				olha = pos + Vector3(0, 0, sentido * 10.0)
				var dz := nave.z - pos.z
				if dz > 0.0 and dz < 165.0 and absf(nave.x - pos.x) < 90.0:
					alarmar(nave)
			"inspecionar":
				# chega perto da pista, põe a luz na nave e toca o hino
				alvo = Vector3(lerpf(patrulha_x, -21.0, 0.7), maxf(patrulha_y - 2.0, nave.y + 5.0), pos.z - 6.0)
				rig.mira = nave
				rig.mira_quer = 1.0
				veloc = 8.0
				if not avisou and d < 150.0:
					avisou = true
					fauna.voz("vigia_chamado", -2.0, pos, true, 1.0, 45.0)
				if nave.z < pos.z - 25.0:
					sentido = -sentido
					_mudar("patrulha")
			"fugir":
				alvo = Vector3(patrulha_x - 6.0, patrulha_y + 10.0, pos.z + sentido * 25.0)
				rig.mira = nave
				rig.mira_quer = 0.6
				veloc = 9.0
				if t_estado > 2.5:
					_mudar("inspecionar")
		var quer := alvo - pos
		var vq := quer.normalized() * minf(veloc, quer.length() * 0.8) if quer.length() > 0.05 else Vector3.ZERO
		var antes := vel
		vel = vel.lerp(vq, 1.0 - exp(-1.4 * dt))
		_acel = _acel.lerp((vel - antes) / maxf(dt, 0.001), 1.0 - exp(-5.0 * dt))
		pos += vel * dt
		no.position = pos
		var para := olha - pos
		if Vector2(para.x, para.z).length() > 0.5:
			yaw = lerp_angle(yaw, atan2(-para.x, -para.z), 1.0 - exp(-1.6 * dt))
		var loc := Basis(Vector3.UP, yaw).inverse() * _acel
		var bal := Vector2(sin(t_vida * 1.3 + semente) * 0.03, sin(t_vida * 0.9) * 0.03)
		var susto := rig.susto
		no.basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, clampf(loc.z * 0.05, -0.3, 0.3) + bal.x + susto * 0.2 * sin(t_vida * 40.0))
			* Basis(Vector3.FORWARD, clampf(-loc.x * 0.05, -0.3, 0.3) + bal.y)).scaled(Vector3.ONE * escala)
		rig.vel = vel.length() / escala

	# ------------------------------------------------------------------
	#  guindarrão
	# ------------------------------------------------------------------
	func _pensar_colosso(dt: float, nave: Vector3) -> void:
		var pos := no.position
		var d := pos.distance_to(nave)
		rig.vel = 1.6
		no.position.z += 1.6 * dt     # vem pela pista, ao encontro da nave
		rig.olhar_quer = 1.0 if d < 300.0 or olhar_t > 0.0 else 0.0
		rig.boca_quer = (0.55 + 0.45 * sin(t_vida * 1.3)) if d < 160.0 else 0.06
		if buzinou == 0 and d < 480.0:
			buzinou = 1
			fauna.voz("guindarrao_chamado", 0.0, pos, true, 1.0, 140.0)
		elif buzinou == 1 and d < 170.0:
			buzinou = 2
			fauna.voz("guindarrao_chamado", 2.0, pos, true, 0.92, 140.0)
		# contêineres soltos caindo
		for c: Carga in cargas:
			c.atualizar(dt)

	## Cada pata que pousa: respingo no lago (direita) ou fuligem (esquerda).
	func passos() -> void:
		var nave := fauna.fase.jogador.global_position
		for k in rig.pernas.size():
			var pe: Dictionary = rig.pernas[k]
			var ph := float(pe.get("ph", 0.0))
			var antes := float(_ph[k])
			_ph[k] = ph
			if ph >= antes or antes - ph < 0.5:
				continue
			var pw := rig.pe_mundo(pe)
			var h := fauna.chao(pw.x, pw.z)
			var p := Vector3(pw.x, h, pw.z)
			var dist := p.distance_to(nave)
			if dist > 700.0:
				continue
			if p.x > X_LAGO:
				fauna.respingo(p, 1.6, false)
				fauna.onda(p, 2.0, 14.0, 2.6)
				fauna.rajada(p + Vector3(0, 2.0, 0), "vapor", 2.0)
			else:
				fauna.rajada(p + Vector3(0, 1.0, 0), "fuligem", 2.4)
				fauna.rajada(p + Vector3(0, 0.6, 0), "faiscas", 1.6, 0.6)
			fauna.passo(p)
			if dist < 110.0:
				fauna.fase.tremer(0.12)

	func areas_cargas(perto: bool) -> void:
		for c: Carga in cargas:
			if perto and c.viva and c.area == null:
				c.criar_area()
			elif (not perto or not c.viva) and c.area != null:
				c.area.queue_free()
				c.area = null

	# ------------------------------------------------------------------
	#  colisão, dano e morte
	# ------------------------------------------------------------------
	func criar_area() -> void:
		area = Area3D.new()
		area.collision_layer = GameData.CAMADA_INIMIGO
		area.collision_mask = 0
		area.monitoring = false
		area.set_meta("entidade", self)
		match esp:
			"ferrolho":
				_caixa(Vector3(0, 1.35, 0.1), Vector3(2.0, 1.5, 2.7))
				_esfera(Vector3(0, 1.1, -1.3), 0.6)
				for lado in [-1.0, 1.0]:
					_caixa(Vector3(lado * 1.45, 0.9, 0.05), Vector3(0.9, 1.4, 2.4))
			"escumeiro":
				_esfera(Vector3(0, 1.35, 0), 1.25)
				_esfera(Vector3(0, 2.1, -0.5), 0.6)
				for lado in [-1.0, 1.0]:
					_caixa(Vector3(lado * 3.5, 1.6, -0.2), Vector3(5.0, 1.2, 1.2))
			"vigia":
				_caixa(Vector3(0, 0, 0.1), Vector3(1.4, 1.1, 2.3))
				_esfera(Vector3(0, -0.05, -1.2), 0.6)
				for lado in [-1.0, 1.0]:
					_esfera(Vector3(lado * 1.25, 0.12, 0.15), 0.75)
				_caixa(Vector3(0, -1.4, 0.45), Vector3(1.1, 1.6, 0.3))
			"guindarrao":
				for zg in [-8.5, 8.5]:
					_caixa(Vector3(0, 50.5, zg), Vector3(72.0, 3.4, 1.8))
				for sx in [-1.0, 1.0]:
					_caixa(Vector3(sx * 34.0, 50.0, 0), Vector3(2.4, 3.6, 21.0))
				_caixa(Vector3(0, 58.0, 1.0), Vector3(17.0, 9.0, 16.0))
				_caixa(Vector3(0, 48.5, -38.0), Vector3(6.0, 6.0, 6.0))
				_caixa(Vector3(0, 61.0, -22.0), Vector3(3.0, 3.0, 30.0))
		no.add_child(area)

	func _caixa(c: Vector3, tam: Vector3) -> void:
		var f := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = tam
		f.shape = b
		f.position = c
		area.add_child(f)

	func _esfera(c: Vector3, r: float) -> void:
		var f := CollisionShape3D.new()
		var e := SphereShape3D.new()
		e.radius = r
		f.shape = e
		f.position = c
		area.add_child(f)

	func receber_dano(dano: float, ponto: Vector3 = Vector3.ZERO) -> void:
		if not vivo:
			return
		golpe = 1.0
		var cor: Color = cfg.get("cor", Color(1.0, 0.8, 0.45))
		if ponto != Vector3.ZERO:
			Efeitos.faisca(fauna.fase, ponto, cor)
			if _t_pecas <= 0.0:
				_t_pecas = 0.35
				fauna.rajada(ponto, "pecas", 0.35 * escala if esp != "guindarrao" else 1.2, 0.6)
				fauna.rajada(ponto, "faiscas", 0.6 if esp != "guindarrao" else 1.4, 0.7)
		curto = maxf(curto, 0.3)
		rig.assustar(1.0)
		if esp == "guindarrao":
			# o colosso só reage: luzes piscam, a garra abre e ele urra
			curto = 0.6
			olhar_t = 6.0
			if t_urro <= 0.0:
				t_urro = 2.5
				fauna.voz("guindarrao_urro", 0.0, ponto if ponto != Vector3.ZERO else no.global_position, true, 1.0, 140.0)
			return
		var fechado := esp == "ferrolho" and rig.fechar > 0.6
		if fechado:
			# casco blindado: o tiro ricocheteia
			Efeitos.faisca(fauna.fase, ponto + Vector3(0, 0.4, 0), Color(0.85, 0.9, 1.0))
		hp -= dano * (0.4 if fechado else 1.0)
		if hp <= 0.0:
			morrer()
			return
		match esp:
			"ferrolho":
				alarmar(fauna.fase.jogador.global_position)
				fauna.voz("ferrolho_chamado", -12.0, no.global_position, false, 1.0 / sqrt(escala / 1.5))
			"escumeiro":
				if estado != "saltar":
					vel.y = 6.5
					vel += Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0))
					_mudar("saltar")
					fauna.respingo(no.position, 1.0 * escala)
					fauna.voz("escumeiro_chamado", -6.0, no.position, true, 1.1 / escala)
			"vigia":
				_mudar("fugir")
				fauna.voz("vigia_urro", -12.0, no.position, false, 1.25)

	func morrer() -> void:
		vivo = false
		if area != null:
			area.queue_free()
			area = null
		fauna.pontuar(int(cfg["pontos"]))
		rig.olhar_quer = 0.0
		rig.catar_quer = 0.0
		golpe = 1.0
		match esp:
			"ferrolho":
				fauna.voz("ferrolho_urro", -8.0, no.global_position, true, 1.3 / sqrt(escala / 1.5))
				_t_faisca = 0.0
				_mudar("morrendo")
			"escumeiro":
				sentido = 1.0 if randf() < 0.5 else -1.0
				_t_faisca = 0.0
				_mudar("afundar")
				fauna.voz("escumeiro_urro", -8.0, no.position, true, 1.2 / escala)
			"vigia":
				# a lente estoura e ele cai rodando, soltando fumaça
				var lente := no.global_transform * rig.pele("holofote") * Vector3(0, -0.05, -1.45)
				fauna.rajada(lente, "vidro", escala * 0.6)
				Efeitos.faisca(fauna.fase, lente, Color(1.0, 0.95, 0.8))
				fauna.rajada(lente, "arco", escala * 0.6)
				fauna.voz("vigia_urro", -4.0, lente, true, 1.0)
				curto = 0.6
				vel = vel * 0.5 + Vector3(0, 1.0, 0)
				fumaca = fauna.emissor("fumaca", 26, 0.55 * escala)
				no.add_child(fumaca)
				fumaca.emitting = true
				_mudar("caindo")

	func _mudar(e: String) -> void:
		estado = e
		t_estado = 0.0


# =============================================================================
#  Contêiner pendurado no guindarrão (alvo próprio)
# =============================================================================
class Carga extends RefCounted:
	var bicho: Bicho
	var i := 0
	var hp := 8.0
	var viva := true
	var caiu := false
	var area: Area3D = null
	var queda := 0.0
	var vq := 0.0
	const X := [-17.0, 0.5, 17.0]
	const Y_CENTRO := 41.6
	const Y_FUNDO := 40.3

	func centro_mundo() -> Vector3:
		return bicho.no.global_transform * Vector3(float(X[i]), Y_CENTRO - queda, 0.0)

	func criar_area() -> void:
		area = Area3D.new()
		area.collision_layer = GameData.CAMADA_INIMIGO
		area.collision_mask = 0
		area.monitoring = false
		area.set_meta("entidade", self)
		var f := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(12.2, 2.8, 2.6)
		f.shape = b
		f.position = Vector3(float(X[i]), Y_CENTRO, 0.0)
		area.add_child(f)
		bicho.no.add_child(area)

	func receber_dano(dano: float, ponto: Vector3 = Vector3.ZERO) -> void:
		if not viva:
			return
		var fa := bicho.fauna
		if ponto != Vector3.ZERO:
			Efeitos.faisca(fa.fase, ponto, Color(1.0, 0.8, 0.45))
		hp -= dano
		bicho.rig.assustar(0.4)
		if hp > 0.0:
			return
		# os cabos estouram e o contêiner despenca
		viva = false
		if area != null:
			area.queue_free()
			area = null
		var topo := bicho.no.global_transform * Vector3(float(X[i]), 46.0, 0.0)
		for sx in [-1.0, 1.0]:
			var p := bicho.no.global_transform * Vector3(float(X[i]) + sx * 4.5, 44.0, 0.0)
			Efeitos.faisca(fa.fase, p, Color(1.0, 0.9, 0.6))
			fa.rajada(p, "faiscas", 1.2)
		fa.voz("golpe_metal", 0.0, topo, true, 1.0, 80.0)
		fa.pontuar(int(FaunaFerrum.ESP["guindarrao"]["pontos"]))

	func atualizar(dt: float) -> void:
		if viva or caiu:
			return
		vq += 20.0 * dt
		queda += vq * dt
		var fundo := bicho.no.global_transform * Vector3(float(X[i]), Y_FUNDO - queda, 0.0)
		var h := bicho.fauna.chao(fundo.x, fundo.z)
		if fundo.y <= h:
			caiu = true
			queda = 999.0
			var p := Vector3(fundo.x, h + 1.0, fundo.z)
			var fa := bicho.fauna
			Efeitos.explosao(fa.fase, p + Vector3(0, 1.0, 0), 3.2)
			fa.rajada(p, "pecas", 2.2, 1.6)
			fa.rajada(p, "fuligem", 2.6)
			fa.rajada(p + Vector3(0, 2.0, 0), "fumaca", 2.0)
			fa.voz("queda_metal", 2.0, p, true, 0.7, 80.0)
			if p.distance_to(fa.fase.jogador.global_position) < 120.0:
				fa.fase.tremer(0.3)
		bicho.rig.cargas[i] = queda


# =============================================================================
#  Bando de chispins (MultiMesh: um desenho para o bando inteiro)
# =============================================================================
class Bando extends RefCounted:
	var fauna: FaunaFerrum
	var mmi: MultiMeshInstance3D
	var mm: MultiMesh
	var n := 0
	var tipo := "poleiro"           # poleiro | roda
	var escala := 1.8
	var lado := 1.0
	var centro := Vector3.ZERO
	var raio_roda := 20.0
	var alarme := false
	var t_alarme := 0.0
	var t := 0.0
	var vivos := 0
	var area: Area3D = null
	var formas: Array[CollisionShape3D] = []
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var desvio := PackedVector3Array()
	var est := PackedInt32Array()       # 0 pousado, 1 voando, 2 caindo, 3 fora
	var bat := PackedFloat32Array()
	var amp := PackedFloat32Array()
	var golpe := PackedFloat32Array()
	var decola := PackedFloat32Array()
	var rumo := PackedFloat32Array()
	var giro := PackedVector3Array()
	var bases: Array[Basis] = []
	var _cd_voz := 0.0

	func iniciar(malha: ArrayMesh, pontos: Array, r: RandomNumberGenerator) -> void:
		n = pontos.size()
		vivos = n
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = malha
		mm.instance_count = n
		mmi = MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-160, -60, -160), Vector3(320, 220, 320))
		mmi.visibility_range_end = 520.0
		mmi.position = centro
		for k in n:
			var p: Array = pontos[k]
			var pp: Vector3 = p[0]
			pos.append(pp + Vector3(0, 0.12 * escala, 0) if tipo == "poleiro" else pp)
			vel.append(Vector3.ZERO)
			desvio.append(Vector3(r.randf_range(-1.0, 1.0), r.randf_range(-0.6, 0.6), r.randf_range(-1.0, 1.0)) * 5.0)
			est.append(0 if tipo == "poleiro" else 1)
			bat.append(r.randf())
			amp.append(-1.0 if tipo == "poleiro" else 0.3)
			golpe.append(0.0)
			decola.append(r.randf_range(0.0, 0.75))
			rumo.append(float(p[1]) if tipo == "poleiro" else TAU * float(k) / float(n))
			giro.append(Vector3.ZERO)
			bases.append(Basis.IDENTITY)
		_escrever()

	func liberar() -> void:
		if is_instance_valid(mmi):
			mmi.queue_free()
		area = null
		formas.clear()

	func alarmar() -> void:
		if alarme:
			return
		alarme = true
		t_alarme = 0.0
		if _cd_voz <= 0.0:
			_cd_voz = 1.5
			fauna.voz("chispim_chamado", -6.0, centro, true, 1.0, 40.0)

	## Devolve true quando o bando pode ser liberado.
	func atualizar(dt: float, nave: Vector3, olho: Vector3, frente: Vector3) -> bool:
		t += dt
		_cd_voz = maxf(0.0, _cd_voz - dt)
		if alarme:
			t_alarme += dt
		var rel := centro - nave
		if tipo == "poleiro" and not alarme and rel.z > -150.0 and rel.z < 10.0 and absf(rel.x) < 90.0:
			alarmar()
		# alvo do bando: cruza a pista na altura do trilho e se espalha alto
		var alvo := centro
		var cruza := -lado
		if tipo == "poleiro":
			var ta := t_alarme
			if ta < 2.2:
				alvo = centro + Vector3(cruza * 15.0 * ta, 5.0 + 7.5 * ta, -12.0 * ta)
			else:
				var tb := ta - 2.2
				alvo = centro + Vector3(cruza * (33.0 + 16.0 * tb), 21.5 + 6.0 * tb, -26.4 - 10.0 * tb)
		var vmax := 17.0 * escala / 1.8
		var mais_frente := 1.0e9
		var mais_tras := -1.0e9
		for k in n:
			var e := est[k]
			var p := pos[k]
			match e:
				0:
					if alarme and t_alarme >= decola[k]:
						est[k] = 1
						vel[k] = Vector3(cruza * 3.0 + randf_range(-2.0, 2.0), 7.0 + randf_range(0.0, 3.0), randf_range(-3.0, 1.0))
						amp[k] = 1.0
					else:
						# pousado: asas recolhidas, de vez em quando uma espreguiçada
						var esp := sin(t * 0.9 + rumo[k] * 7.0)
						amp[k] = -1.0 if esp < 0.93 else -0.35
						bat[k] = fmod(bat[k] + dt * 0.5, 1.0)
				1:
					var alvo_k: Vector3
					if tipo == "roda":
						var a := rumo[k] + t * (0.32 + 0.04 * sin(float(k)))
						var rr := raio_roda * (0.8 + 0.4 * fmod(float(k) * 0.618, 1.0))
						alvo_k = centro + Vector3(cos(a) * rr, sin(t * 0.5 + float(k)) * 3.0 + desvio[k].y, sin(a) * rr)
					else:
						var abre := 1.0 + maxf(0.0, t_alarme - 2.0) * 1.6
						alvo_k = alvo + desvio[k] * abre
					var quer := alvo_k - p
					var dq := quer.length()
					var vq := quer / maxf(dq, 0.01) * minf(vmax, dq * 2.2 + 3.0)
					vel[k] = vel[k].lerp(vq, 1.0 - exp(-2.4 * dt))
					p += vel[k] * dt
					# desvia da nave no último instante: passa rente, nunca
					# cobre a cabine (fica a uns 8 m do eixo do voo)
					p = _desviar(p, nave, k, dt)
					if olho.distance_squared_to(nave) > 4.0:
						p = _desviar(p, olho, k, dt)
					var sobe := clampf(vel[k].y / 5.0, -1.0, 1.0)
					var quer_amp := 0.55 + 0.45 * maxf(sobe, 0.0) if tipo == "poleiro" else (0.2 + 0.5 * maxf(sin(t * 0.7 + float(k)), 0.0))
					amp[k] = lerpf(amp[k], quer_amp, 1.0 - exp(-3.0 * dt))
					bat[k] = fmod(bat[k] + dt * (2.4 + 2.6 * amp[k]), 1.0)
				2:
					var vk := vel[k]
					vk.y -= 22.0 * dt
					vel[k] = vk
					p += vk * dt
					bases[k] = (bases[k] * Basis.from_euler(giro[k] * dt)).orthonormalized()
					var h := fauna.chao(p.x, p.z)
					if p.y <= h + 0.3:
						est[k] = 3
						var pc := Vector3(p.x, h + 0.3, p.z)
						if p.x > X_LAGO and h < NIVEL_LAGO + 0.5:
							fauna.respingo(pc, 0.5, false)
						else:
							fauna.rajada(pc, "faiscas", 0.5, 0.5)
							fauna.rajada(pc, "fumaca", 0.3, 0.5)
			golpe[k] = maxf(0.0, golpe[k] - dt * 5.0)
			pos[k] = p
			if est[k] != 3:
				mais_frente = minf(mais_frente, p.z)
				mais_tras = maxf(mais_tras, p.z)
		_escrever()
		_atualizar_area(nave)
		# liberar quando todo o bando ficou para trás (ou caiu)
		if vivos <= 0 and mais_frente > 1.0e8:
			return true
		if mais_frente < 1.0e8 and mais_frente > nave.z + 70.0:
			return true
		return centro.z > nave.z + 400.0

	## Empurra o pássaro para fora de um cilindro de 8 m em volta do eixo do
	## voo que passa por c (nave ou câmera externa).
	func _desviar(p: Vector3, c: Vector3, k: int, dt: float) -> Vector3:
		var dn := p - c
		if absf(dn.z) >= 30.0:
			return p
		var lat := Vector2(dn.x, dn.y)
		var ll := lat.length()
		if ll >= 8.0:
			return p
		if ll < 0.1:
			lat = Vector2(1.0 if k % 2 == 0 else -1.0, 0.6)
			ll = lat.length()
		var empurra := (8.0 - ll) * minf(1.0, dt * 9.0) * (1.0 - absf(dn.z) / 30.0)
		return p + Vector3(lat.x / ll * empurra, lat.y / ll * empurra, 0.0)

	func _escrever() -> void:
		for k in n:
			var tr: Transform3D
			var e := est[k]
			var br := 1.0
			if e == 3:
				tr = Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), pos[k] - centro)
			elif e == 2:
				tr = Transform3D(bases[k].scaled(Vector3.ONE * escala), pos[k] - centro)
				br = -0.3
			elif e == 0:
				tr = Transform3D(Basis(Vector3.UP, rumo[k]).scaled(Vector3.ONE * escala), pos[k] - centro)
			else:
				var v := vel[k]
				var b := Basis(Vector3.UP, rumo[k])
				if v.length() > 0.5:
					var f := v.normalized()
					var cima := Vector3.UP if absf(f.y) < 0.97 else Vector3.FORWARD
					b = Basis.looking_at(f, cima)
					var rola := sin(t * 1.7 + float(k) * 1.3) * 0.25
					b = b * Basis(Vector3.FORWARD, rola)
				bases[k] = b
				tr = Transform3D(b.scaled(Vector3.ONE * escala), pos[k] - centro)
			mm.set_instance_transform(k, tr)
			mm.set_instance_custom_data(k, Color(bat[k], amp[k], golpe[k], br))

	func _atualizar_area(nave: Vector3) -> void:
		var rel := centro - nave
		var perto := vivos > 0 and rel.z < 40.0 and rel.z > -340.0 and absf(rel.x) < 140.0
		if perto and area == null:
			area = Area3D.new()
			area.collision_layer = GameData.CAMADA_INIMIGO
			area.collision_mask = 0
			area.monitoring = false
			area.set_meta("entidade", self)
			for k in n:
				var f := CollisionShape3D.new()
				var s := SphereShape3D.new()
				s.radius = 0.7 * escala
				f.shape = s
				area.add_child(f)
				formas.append(f)
			mmi.add_child(area)
		elif not perto and area != null:
			area.queue_free()
			area = null
			formas.clear()
		if area != null:
			for k in n:
				var f := formas[k]
				var vivo := est[k] <= 1
				f.disabled = not vivo
				if vivo:
					f.position = pos[k] - centro

	## O pássaro vivo mais perto de p (-1 se não há).
	func mais_perto(p: Vector3, limite: float = 1.0e9) -> int:
		var melhor := limite
		var k_m := -1
		for k in n:
			if est[k] <= 1:
				var d := pos[k].distance_to(p)
				if d < melhor:
					melhor = d
					k_m = k
		return k_m

	func receber_dano(_dano: float, ponto: Vector3 = Vector3.ZERO) -> void:
		var k := mais_perto(ponto, 3.5 * escala)
		if k < 0:
			return
		_matar(k, ponto)

	func _matar(k: int, ponto: Vector3) -> void:
		est[k] = 2
		vivos -= 1
		golpe[k] = 1.0
		vel[k] = vel[k] * 0.35 + Vector3(randf_range(-2.0, 2.0), 2.5, randf_range(-2.0, 2.0))
		giro[k] = Vector3(randf_range(-9.0, 9.0), randf_range(-6.0, 6.0), randf_range(-9.0, 9.0))
		var p := pos[k] if ponto == Vector3.ZERO else ponto
		Efeitos.faisca(fauna.fase, p, Color(1.0, 0.75, 0.4))
		fauna.rajada(p, "pecas", 0.3, 0.5)
		fauna.rajada(p, "arco", 0.4, 0.6)
		fauna.voz("chispim_urro", -8.0, p, true, randf_range(0.9, 1.2), 40.0)
		fauna.pontuar(int(FaunaFerrum.ESP["chispim"]["pontos"]))
		alarmar()

	func explosao(p: Vector3) -> void:
		var algum := false
		for k in n:
			if est[k] <= 1:
				var d := pos[k].distance_to(p)
				if d < 22.0:
					_matar(k, pos[k])
				elif d < 120.0:
					algum = true
		if algum:
			alarmar()

class_name Projeteis
extends Node3D
## =============================================================================
##  Gerencia todos os tiros da fase (do jogador e dos inimigos).
##  Cada tiro faz um raycast do ponto anterior até o novo a cada quadro de
##  física, então nunca "atravessa" um alvo, mesmo em alta velocidade.
## =============================================================================

class Tiro:
	var no: MeshInstance3D
	var vel: Vector3
	var vida: float
	var dano: float
	var do_jogador: bool
	var tipo: String
	var mascara: int
	var perfura := 0               # quantos alvos ainda atravessa
	var ignorar: Variant = null    # Array[RID] dos alvos já atravessados (criado só se perfurar)

## Tiros alongados (orientados na direção do voo) e tiros que atravessam alvos.
const ALONGADOS := ["laser", "plasma", "feixe", "canhao", "armada", "prisma"]
const PERFURANTES := {"feixe": 4, "prisma": 3}

var fase: FaseBase
var tiros: Array[Tiro] = []
var _consulta := PhysicsRayQueryParameters3D.new()
var _com_exclusao := false
var _sem_exclusao: Array[RID] = []

static var _malhas: Dictionary = {}
static var _materiais: Dictionary = {}


func _ready() -> void:
	_consulta.collide_with_areas = true
	_consulta.collide_with_bodies = false


func disparar_jogador(pos: Vector3, vel: Vector3, dano: float, tipo: String = "laser") -> void:
	var t := _criar(pos, vel, dano, true, tipo, GameData.CAMADA_INIMIGO | GameData.CAMADA_OBSTACULO, 1.6)
	t.perfura = int(PERFURANTES.get(tipo, 0))


func disparar_inimigo(pos: Vector3, vel: Vector3, dano: float = 10.0, tipo: String = "bola") -> void:
	_criar(pos, vel, dano, false, tipo, GameData.CAMADA_JOGADOR | GameData.CAMADA_OBSTACULO, 6.0)


func _criar(pos: Vector3, vel: Vector3, dano: float, do_jogador: bool, tipo: String, mascara: int, vida: float) -> Tiro:
	var t := Tiro.new()
	t.vel = vel
	t.dano = dano
	t.do_jogador = do_jogador
	t.tipo = tipo
	t.mascara = mascara
	t.vida = vida
	t.no = MeshInstance3D.new()
	t.no.mesh = _malha(tipo)
	t.no.material_override = _material(tipo)
	t.no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(t.no)
	t.no.position = pos
	if tipo in ALONGADOS:
		var dir := vel.normalized()
		var cima := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
		t.no.basis = Basis.looking_at(dir, cima) * Basis(Vector3.RIGHT, -PI * 0.5)
	tiros.append(t)
	return t


func _physics_process(delta: float) -> void:
	if tiros.is_empty():
		return
	var espaco := get_world_3d().direct_space_state
	var jogador := fase.jogador
	var z_limite := fase.trilho.position.z + 30.0
	for i in range(tiros.size() - 1, -1, -1):
		# um acerto pode matar o chefe e limpar a lista no meio do laço
		if i >= tiros.size():
			continue
		var t := tiros[i]
		t.vida -= delta
		var de := t.no.position
		var para := de + t.vel * delta
		_consulta.from = de
		_consulta.to = para
		_consulta.collision_mask = t.mascara
		if t.ignorar != null:
			_consulta.exclude = t.ignorar
			_com_exclusao = true
		elif _com_exclusao:
			_consulta.exclude = _sem_exclusao
			_com_exclusao = false
		var r := espaco.intersect_ray(_consulta)
		if not r.is_empty():
			var alvo: Object = r["collider"]
			var ponto: Vector3 = r["position"]
			if t.tipo == "bomba":
				fase.explodir_bomba(ponto)
			else:
				var acertou := false
				if alvo != null and alvo.has_meta("entidade"):
					var ent: Object = alvo.get_meta("entidade")
					if is_instance_valid(ent) and ent.has_method("receber_dano"):
						ent.call("receber_dano", t.dano, ponto)
						acertou = true
				Efeitos.faisca(fase, ponto, Color(0.5, 1.0, 0.7) if t.do_jogador else Color(1.0, 0.5, 0.2))
				# feixes perfurantes seguem em frente através do alvo
				if acertou and t.perfura > 0:
					t.perfura -= 1
					if t.ignorar == null:
						var lista: Array[RID] = []
						t.ignorar = lista
					(t.ignorar as Array).append(r["rid"])
					t.no.position = ponto
					continue
			_remover(i)
			continue
		# giro do jogador rebate tiros inimigos
		if not t.do_jogador and jogador.vivo and jogador.girando() and para.distance_to(jogador.global_position) < 4.0:
			Efeitos.faisca(fase, para, Color(0.6, 0.9, 1.0))
			Game.sfx.tocar("tink", -8.0)
			_remover(i)
			continue
		if t.vida <= 0.0 or para.z > z_limite:
			if t.tipo == "bomba" and t.vida <= 0.0:
				fase.explodir_bomba(para)
			_remover(i)
			continue
		t.no.position = para


func _remover(i: int) -> void:
	if i >= tiros.size():
		return
	tiros[i].no.queue_free()
	tiros.remove_at(i)


## Remove tiros inimigos dentro de um raio (usado pela bomba).
func limpar_inimigos(centro: Vector3, raio: float) -> void:
	for i in range(tiros.size() - 1, -1, -1):
		var t := tiros[i]
		if not t.do_jogador and t.no.position.distance_to(centro) < raio:
			_remover(i)


func limpar_todos() -> void:
	for i in range(tiros.size() - 1, -1, -1):
		_remover(i)


static func _malha(tipo: String) -> Mesh:
	if _malhas.has(tipo):
		return _malhas[tipo]
	var m: Mesh
	match tipo:
		"laser":
			m = _capsula(0.17, 4.6, 10)
		"plasma":
			m = _capsula(0.28, 4.8, 12)
		"bomba":
			var s := SphereMesh.new()
			s.radius = 0.6
			s.height = 1.2
			m = s
		"feixe":
			m = _capsula(0.12, 8.0, 10)
		"canhao":
			m = _capsula(0.46, 3.6, 14)
		"armada":
			m = _capsula(0.18, 3.4, 10)
		"prisma":
			m = _capsula(0.15, 6.0, 10)
		_:
			var s := SphereMesh.new()
			s.radius = 0.68
			s.height = 1.36
			s.radial_segments = 18
			s.rings = 9
			m = s
	_malhas[tipo] = m
	return m


static func _capsula(raio: float, altura: float, seg: int) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = raio
	c.height = altura
	c.radial_segments = seg
	c.rings = 2
	return c


## Cor e energia de cada tipo de tiro (o clarão do canhão usa a mesma cor).
static func cor_tiro(tipo: String) -> Color:
	match tipo:
		"plasma": return Color(0.4, 0.7, 1.0)
		"bomba": return Color(1.0, 0.35, 0.2)
		"bola": return Color(1.0, 0.45, 0.12)
		"bola_roxa": return Color(0.78, 0.2, 1.0)
		"bola_verde": return Color(0.6, 1.0, 0.15)
		"bola_azul": return Color(0.35, 0.85, 1.0)
		"feixe": return Color(0.75, 0.95, 1.0)
		"canhao": return Color(0.3, 1.0, 0.85)
		"armada": return Color(1.0, 0.85, 0.45)
		"prisma": return Color(1.0, 0.55, 0.95)
	return Color(0.3, 1.0, 0.55)


static func _material(tipo: String) -> Material:
	if _materiais.has(tipo):
		return _materiais[tipo]
	var energia := 3.2
	match tipo:
		"plasma", "bomba", "bola_azul", "canhao", "armada": energia = 3.6
		"feixe", "prisma": energia = 4.0
		"bola_verde": energia = 2.9
		"bola_roxa": energia = 2.1  # a nebulosa já é clara: brilho contido para não ofuscar a nave
	var m := Shaders.material("tiro", {"cor": cor_tiro(tipo), "energia": energia})
	_materiais[tipo] = m
	return m

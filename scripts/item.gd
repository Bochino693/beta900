class_name Item
extends Node3D
## =============================================================================
##  Itens coletáveis nas fases:
##    escudo      — recupera 35 de escudo
##    laser       — melhora a arma (nível 1 → 2 → 3)
##    bomba       — +1 bomba
##    gravidade   — Estabilizador Gravitacional: anula buracos negros por 12 s
##    anel        — anel dourado: atravesse para ganhar pontos
## =============================================================================

const NOMES := {
	"escudo": "ESCUDO +35", "laser": "LASER MELHORADO", "bomba": "BOMBA +1",
	"gravidade": "ESTABILIZADOR GRAVITACIONAL", "anel": "+150",
}

var fase: FaseBase
var tipo := "escudo"
var visual: Node3D
var area: Area3D
var coletado := false
var _t := 0.0


func _ready() -> void:
	visual = Modelos.item(tipo) if tipo != "gravidade" else _visual_gravidade()
	add_child(visual)
	area = Area3D.new()
	area.collision_layer = GameData.CAMADA_ITEM
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 3.4 if tipo == "anel" else 2.2
	cs.shape = s
	area.add_child(cs)
	add_child(area)
	area.set_meta("entidade", self)


func _visual_gravidade() -> Node3D:
	var r := Node3D.new()
	Modelos.parte(r, Modelos.esfera(20), Modelos.mat(Color(0.02, 0.02, 0.03), 0.9, 0.2), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 1.0)
	Modelos.parte(r, Modelos.toro(0.1), Modelos.brilho(Color(0.7, 0.4, 1.0), 4.0), Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 2.0)
	Modelos.parte(r, Modelos.toro(0.1), Modelos.brilho(Color(0.4, 0.9, 1.0), 4.0), Vector3.ZERO, Vector3(0, 0, 90), Vector3.ONE * 2.4)
	Modelos.parte(r, Modelos.toro(0.1), Modelos.brilho(Color(1.0, 0.6, 0.2), 4.0), Vector3.ZERO, Vector3(0, 90, 0), Vector3.ONE * 2.8)
	Modelos.desligar_sombras(r)
	return r


func _physics_process(delta: float) -> void:
	_t += delta
	if tipo == "anel":
		visual.rotation.z = _t * 0.6
	else:
		visual.rotation.y = _t * 2.0
		visual.rotation.x = sin(_t * 1.3) * 0.4
		visual.position.y = sin(_t * 2.5) * 0.3
		# ímã: puxa para a nave quando perto
		var j := fase.jogador
		if j.vivo:
			var d := j.global_position - global_position
			if d.length() < 14.0:
				global_position += d.normalized() * minf(d.length(), 50.0 * delta)
	if global_position.z > fase.trilho.position.z + 25.0:
		queue_free()


func coletar(j: NaveJogador) -> void:
	if coletado:
		return
	coletado = true
	match tipo:
		"escudo":
			j.curar(35.0)
		"laser":
			j.nivel_laser = mini(j.nivel_laser + 1, 3)
		"bomba":
			j.bombas = mini(j.bombas + 1, j.bombas_max)
		"gravidade":
			fase.ativar_estabilizador(12.0)
		"anel":
			fase.pontos += 150
			j.curar(4.0)
	if tipo == "anel":
		Game.sfx.tocar("anel", -4.0, 0.0)
	else:
		Game.sfx.tocar("item", -3.0, 0.0)
		fase.pontos += 50
	fase.hud.aviso_curto(NOMES.get(tipo, tipo), Color(0.5, 1.0, 0.7) if tipo != "gravidade" else Color(0.8, 0.6, 1.0))
	Efeitos.faisca(fase, global_position, Color(0.6, 1.0, 0.8))
	queue_free()

class_name Cabine
extends Node3D
## =============================================================================
##  Interior da cabine da X-1 (visão em primeira pessoa): estrutura do vidro,
##  painel com telas brilhantes, radar, barras de escudo/turbo, velocímetro,
##  manche que acompanha o controle e mira holográfica.
##  O nó fica na posição dos olhos do piloto, olhando para -Z (medidas em metros).
## =============================================================================

const MAX_CONTATOS := 32
const RAIO_RADAR := 0.085

var _barra_escudo: MeshInstance3D
var _barra_energia: MeshInstance3D
var _barra_vel: MeshInstance3D
var _txt_vel: Label3D
var _txt_alerta: Label3D
var _txt_status: Label3D
var _radar: Node3D
var _pontos: Array[MeshInstance3D] = []
var _manche: Node3D
var _mat_alerta: StandardMaterial3D
var _mats_contato: Dictionary = {}
var _t := 0.0
var _hd := false


func _ready() -> void:
	var tela := Modelos.mat(Color(0.0, 0.02, 0.04), 0.0, 0.3, Color(0.03, 0.18, 0.3), 0.5)
	var t_esq: Node3D
	var t_dir: Node3D
	var t_cen: Node3D
	# cabine esculpida (naves.glb): painel, consoles, moldura e manche em alta definição
	var hd: Variant = Modelos.do_modulo("criar", "cabine_interior")
	if hd is Node3D:
		var cab := hd as Node3D
		add_child(cab)
		_hd = true
		t_esq = _tela_hd(cab.get_meta("tela_esq"), Vector2(0.34, 0.2), tela)
		t_dir = _tela_hd(cab.get_meta("tela_dir"), Vector2(0.34, 0.2), tela)
		t_cen = _tela_hd(cab.get_meta("tela_cen"), Vector2(0.26, 0.22), tela)
		_manche = cab.get_meta("manche")
	else:
		_estrutura_reserva()
		t_esq = _tela(Vector3(-0.4, -0.34, -0.7), Vector3(-30, 10, 0), Vector2(0.34, 0.2), tela)
		t_dir = _tela(Vector3(0.4, -0.34, -0.7), Vector3(-30, -10, 0), Vector2(0.34, 0.2), tela)
		t_cen = _tela(Vector3(0.0, -0.33, -0.74), Vector3(-30, 0, 0), Vector2(0.26, 0.22), tela)
	_texto(t_esq, "ESCUDO", Vector3(-0.07, 0.065, 0.004), 28, Color(0.4, 0.9, 1.0))
	_barra_escudo = _barra(t_esq, Vector3(0, 0.035, 0.004), Color(0.3, 0.9, 1.0))
	_texto(t_esq, "TURBO", Vector3(-0.075, -0.015, 0.004), 28, Color(1.0, 0.8, 0.3))
	_barra_energia = _barra(t_esq, Vector3(0, -0.045, 0.004), Color(1.0, 0.75, 0.2))
	_txt_vel = _texto(t_dir, "0", Vector3(-0.01, 0.03, 0.004), 70, Color(0.5, 1.0, 0.7))
	_texto(t_dir, "m/s", Vector3(0.11, 0.02, 0.004), 24, Color(0.4, 0.8, 0.6))
	_barra_vel = _barra(t_dir, Vector3(0, -0.055, 0.004), Color(0.4, 1.0, 0.6))
	_txt_status = _texto(t_dir, "", Vector3(0, 0.08, 0.004), 22, Color(0.8, 0.6, 1.0))
	# radar no centro
	_radar = Node3D.new()
	_radar.position = Vector3(0, 0, 0.004)
	t_cen.add_child(_radar)
	var azul := Modelos.brilho(Color(0.2, 0.8, 1.0), 2.0)
	Modelos.parte(_radar, Modelos.toro(0.04, 40), azul, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * RAIO_RADAR * 2.0)
	Modelos.parte(_radar, Modelos.toro(0.06, 32), Modelos.brilho(Color(0.2, 0.8, 1.0), 1.0), Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * RAIO_RADAR)
	Modelos.parte(_radar, Modelos.cubo(), azul, Vector3.ZERO, Vector3.ZERO, Vector3(0.002, RAIO_RADAR * 2.0, 0.001))
	Modelos.parte(_radar, Modelos.cubo(), azul, Vector3.ZERO, Vector3.ZERO, Vector3(RAIO_RADAR * 2.0, 0.002, 0.001))
	Modelos.parte(_radar, Modelos.cone(3), Modelos.brilho(Color(0.3, 1.0, 0.6), 3.0), Vector3(0, 0, 0.003), Vector3.ZERO, Vector3(0.012, 0.016, 0.002))
	for k in ["inimigo", "item", "buraco", "planeta", "portal"]:
		_mats_contato[k] = Modelos.brilho(cor_contato(k), 4.0)
	for i in MAX_CONTATOS:
		var p := Modelos.parte(_radar, Modelos.esfera(6), _mats_contato["inimigo"], Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 0.008)
		p.visible = false
		_pontos.append(p)
	# luz de alerta e aviso projetado no vidro
	_mat_alerta = StandardMaterial3D.new()
	_mat_alerta.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_alerta.albedo_color = Color(0.1, 0.02, 0.02)
	if _hd:
		# na cabine esculpida o alerta acende a moldura em volta do radar
		var borda := MeshInstance3D.new()
		var qb := QuadMesh.new()
		qb.size = Vector2(0.295, 0.255)
		borda.mesh = qb
		borda.material_override = _mat_alerta
		borda.position = Vector3(0, 0, 0.0008)
		t_cen.add_child(borda)
	else:
		Modelos.parte(self, Modelos.cubo(), _mat_alerta, Vector3(0, -0.245, -0.66), Vector3(-18, 0, 0), Vector3(0.5, 0.012, 0.03))
	_txt_alerta = Label3D.new()
	_txt_alerta.font_size = 48
	_txt_alerta.pixel_size = 0.0007
	_txt_alerta.modulate = Color(2.0, 0.6, 1.8)
	_txt_alerta.outline_size = 0
	_txt_alerta.shaded = false
	_txt_alerta.position = Vector3(0, 0.1, -0.95)
	add_child(_txt_alerta)
	# mira holográfica projetada no vidro
	var mira := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	mira.mesh = q
	mira.material_override = Shaders.material("mira", {"cor": Color(0.35, 1.0, 0.6, 0.85)})
	mira.position = Vector3(0, 0.0, -0.9)
	add_child(mira)
	Modelos.desligar_sombras(self)


## Reserva sem o .glb: moldura, painel, consoles e manche montados com peças simples.
func _estrutura_reserva() -> void:
	var metal := Modelos.mat(Color(0.16, 0.17, 0.2), 0.75, 0.45)
	var metal_claro := Modelos.mat(Color(0.55, 0.58, 0.62), 0.8, 0.35)
	var painel := Modelos.mat(Color(0.05, 0.055, 0.07), 0.3, 0.7)
	var laranja := Modelos.mat(Color(1.0, 0.42, 0.08), 0.3, 0.4, Color(1.0, 0.3, 0.05), 0.4)
	for lado in [-1.0, 1.0]:
		_viga(Vector3(0.62 * lado, -0.28, -0.78), Vector3(0.34 * lado, 0.42, -0.98), 0.045, metal_claro)
		_viga(Vector3(0.34 * lado, 0.42, -0.98), Vector3(0.36 * lado, 0.55, 0.2), 0.04, metal_claro)
		_viga(Vector3(0.62 * lado, -0.28, -0.78), Vector3(0.82 * lado, -0.12, 0.25), 0.05, metal)
		_viga(Vector3(0.82 * lado, -0.12, 0.25), Vector3(0.36 * lado, 0.55, 0.2), 0.04, metal)
	_viga(Vector3(-0.34, 0.42, -0.98), Vector3(0.34, 0.42, -0.98), 0.035, metal_claro)
	_viga(Vector3(0.0, 0.5, -0.6), Vector3(0.0, 0.6, 0.25), 0.03, metal)
	Modelos.parte(self, Modelos.cubo(), painel, Vector3(0, -0.47, -0.78), Vector3(-18, 0, 0), Vector3(1.45, 0.32, 0.5))
	Modelos.parte(self, Modelos.cubo(), laranja, Vector3(0, -0.31, -0.62), Vector3(-18, 0, 0), Vector3(1.42, 0.012, 0.02))
	for lado in [-1.0, 1.0]:
		Modelos.parte(self, Modelos.cubo(), painel, Vector3(0.78 * lado, -0.45, -0.25), Vector3(0, 0, 12 * lado), Vector3(0.3, 0.22, 0.9))
		for i in 4:
			var cor := Color(0.2, 1.0, 0.5) if (i + int(lado > 0.0)) % 2 == 0 else Color(1.0, 0.6, 0.1)
			Modelos.parte(self, Modelos.cubo(), Modelos.brilho(cor, 2.5), Vector3(0.74 * lado, -0.33, -0.55 + i * 0.12), Vector3.ZERO, Vector3(0.035, 0.012, 0.035))
	_manche = Node3D.new()
	_manche.position = Vector3(0, -0.62, -0.38)
	add_child(_manche)
	Modelos.parte(_manche, Modelos.cilindro(0.6, 10), metal, Vector3(0, 0.09, 0), Vector3.ZERO, Vector3(0.05, 0.18, 0.05))
	Modelos.parte(_manche, Modelos.cubo(), metal_claro, Vector3(0, 0.2, 0), Vector3.ZERO, Vector3(0.14, 0.05, 0.05))
	Modelos.parte(_manche, Modelos.esfera(8), Modelos.brilho(Color(1.0, 0.2, 0.1), 3.0), Vector3(0.05, 0.235, 0), Vector3.ZERO, Vector3.ONE * 0.02)


## Tela da cabine esculpida: o pivô já está no plano da tela (+Z para o piloto);
## aqui só entra o vidro escuro de fundo, logo à frente da moldura.
func _tela_hd(pivo: Node3D, tam: Vector2, m: Material) -> Node3D:
	var vidro := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = tam
	vidro.mesh = q
	vidro.material_override = m
	vidro.position = Vector3(0, 0, 0.0015)
	pivo.add_child(vidro)
	return pivo


func _viga(a: Vector3, b: Vector3, espessura: float, m: Material) -> void:
	var d := b - a
	Modelos.parte_dir(self, Modelos.cubo(), m, (a + b) * 0.5, d, Vector3(espessura, d.length(), espessura * 1.6))


func _tela(pos: Vector3, rot: Vector3, tam: Vector2, m: Material) -> Node3D:
	var pivo := Modelos.pivo(self, pos)
	pivo.rotation_degrees = rot
	Modelos.parte(pivo, Modelos.cubo(), m, Vector3(0, 0, -0.004), Vector3.ZERO, Vector3(tam.x, tam.y, 0.008))
	return pivo


func _barra(pai: Node3D, pos: Vector3, cor: Color) -> MeshInstance3D:
	Modelos.parte(pai, Modelos.cubo(), Modelos.mat(Color(0.02, 0.03, 0.04), 0.0, 0.5), pos, Vector3.ZERO, Vector3(0.27, 0.022, 0.002))
	var b := Modelos.parte(pai, Modelos.cubo(), Modelos.brilho(cor, 1.6), pos + Vector3(0, 0, 0.002), Vector3.ZERO, Vector3(0.26, 0.012, 0.002))
	b.set_meta("x0", pos.x - 0.13)
	return b


func _texto(pai: Node3D, txt: String, pos: Vector3, tamanho: int, cor: Color) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.font_size = tamanho
	l.pixel_size = 0.0005
	l.modulate = Color(cor.r * 1.8, cor.g * 1.8, cor.b * 1.8)
	l.outline_size = 0
	l.shaded = false
	l.position = pos
	pai.add_child(l)
	return l


func _definir_barra(b: MeshInstance3D, v: float) -> void:
	v = clampf(v, 0.001, 1.0)
	b.scale.x = 0.26 * v
	b.position.x = float(b.get_meta("x0")) + 0.13 * v


static func cor_contato(tipo: String) -> Color:
	match tipo:
		"item":
			return Color(1.0, 0.85, 0.2)
		"buraco":
			return Color(0.75, 0.35, 1.0)
		"planeta":
			return Color(0.3, 0.8, 1.0)
		"portal":
			return Color(0.4, 1.0, 0.6)
	return Color(1.0, 0.2, 0.15)


## contatos: Array de [posição local em relação à nave (Vector3), tipo (String)].
## alcance: distância (m) representada pela borda do radar.
func atualizar(delta: float, vel: float, vel_max: float, escudo: float, energia: float, contatos: Array, alcance: float, entrada: Vector2, alerta: float, texto_alerta: String = "", status: String = "") -> void:
	_t += delta
	_definir_barra(_barra_escudo, escudo)
	_definir_barra(_barra_energia, energia)
	_definir_barra(_barra_vel, vel / maxf(vel_max, 1.0))
	_txt_vel.text = str(int(vel))
	_txt_status.text = status
	var n := 0
	for c in contatos:
		if n >= MAX_CONTATOS:
			break
		var p: Vector3 = c[0]
		var plano := Vector2(p.x, p.z)
		if plano.length() > alcance:
			plano = plano.normalized() * alcance
		var r := plano / alcance * RAIO_RADAR
		var ponto := _pontos[n]
		ponto.visible = true
		# frente da nave (-Z) = topo do radar
		ponto.position = Vector3(r.x, -r.y, 0.004 + clampf(p.y / alcance, -1.0, 1.0) * 0.004)
		ponto.material_override = _mats_contato.get(str(c[1]), _mats_contato["inimigo"])
		n += 1
	for i in range(n, MAX_CONTATOS):
		_pontos[i].visible = false
	_manche.rotation = Vector3(entrada.y * 0.35, 0, -entrada.x * 0.35)
	var pisca := 0.5 + 0.5 * sin(_t * 12.0)
	var e := 0.1 + alerta * 6.0 * pisca
	_mat_alerta.albedo_color = Color(1.0 * e, 0.2 * e, 0.15 * e)
	_txt_alerta.text = texto_alerta
	_txt_alerta.visible = texto_alerta != "" and pisca > 0.25

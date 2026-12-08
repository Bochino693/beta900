class_name Saque
extends Node3D
## =============================================================================
##  Saque das fases: chips de estelares (✦) e fragmentos de fabricação.
##  Flutua, gira e é coletado quando a nave passa perto; o ímã da nave puxa
##  de mais longe (módulo Ímã de Estelares). O saque do chefe ("automatico")
##  voa sozinho até a nave.
##
##  Desempenho: nenhum item tem _process nem colisão própria. Um único nó
##  Saque.Gestor por fase anima todos os itens e testa a coleta por distância;
##  malhas e materiais ficam em cache estático (compartilhados).
##
##  Visual (malhas montadas aqui, em cache, com chanfros e normais por face):
##    chip de estelares — ficha hexagonal dourada chanfrada, gravada com a
##                        estrela ✦ nas duas faces e filetes acesos na borda
##    fragmento         — cristal facetado (cor do mundo), lasca de metal
##                        chanfrada ou gema lapidada com aro de ouro (núcleo
##                        de tirano e relíquias)
##  Também tem os geradores de malha facetada usados pelo hangar:
##    Saque.torno(), Saque.caixa(), Saque.tri(), Saque.quad()
## =============================================================================

const RAIO_COLETA := 3.0
## cores de vértice lidas pelos shaders "casco" e "metal_nobre":
## r = oclusão, g = convexidade (quinas desgastadas/claras), b = 0 (usar)
const COR_FACE := Color(1.0, 0.5, 0.0)
const COR_QUINA := Color(1.0, 0.92, 0.0)
const COR_VINCO := Color(0.45, 0.35, 0.0)

var fase: FaseBase
var tipo := "estelar"       # "estelar" ou "fragmento"
var id := ""                # id do fragmento
var valor := 10             # estelares (ou quantidade de fragmentos)
var vel := Vector3.ZERO
var automatico := false     # saque do chefe: voa até a nave
var espera := 0.5           # automático: tempo antes de partir para a nave
var ima := 9.0              # raio do ímã da nave
var coletado := false
var visual: Node3D
var _t := 0.0
var _fase_giro := 0.0
var _peca: MeshInstance3D

static var _malhas: Dictionary = {}
static var _mats: Dictionary = {}


func _ready() -> void:
	add_to_group("saque")
	if automatico:
		add_to_group("saque_auto")
	_fase_giro = randf() * TAU
	visual = Node3D.new()
	add_child(visual)
	_peca = MeshInstance3D.new()
	_peca.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.add_child(_peca)
	var cor_halo := Color(1.0, 0.75, 0.3)
	var escala := 1.0
	if tipo == "estelar":
		_peca.mesh = malha_chip()
		_peca.rotation.x = PI * 0.5
		escala = 1.2 + clampf(valor / 40.0, 0.0, 1.0) * 0.55
	else:
		var forma := str(Inventario.FRAGMENTOS.get(id, {}).get("forma", "cristal"))
		cor_halo = Inventario.cor_fragmento(id)
		_peca.mesh = malha_fragmento(forma)
		_peca.material_override = null
		_aplicar_mats_fragmento(forma)
		escala = 1.35 if forma != "nucleo" else (1.5 if id == "nucleo" else 1.8)
	visual.scale = Vector3.ONE * escala
	# halo aditivo: lê de longe e em velocidade
	var halo := MeshInstance3D.new()
	halo.mesh = _malha_halo()
	halo.material_override = _mat_halo(cor_halo)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.scale = Vector3.ONE * escala * (1.0 if tipo == "estelar" else 1.25)
	add_child(halo)
	if fase != null:
		Gestor.de(fase).registrar(self)


## Um passo de simulação (chamado pelo Gestor). false = item saiu de cena.
func passo(delta: float) -> bool:
	if coletado or fase == null:
		return false
	_t += delta
	var g := _t * (2.6 if tipo == "estelar" else 1.3) + _fase_giro
	visual.rotation = Vector3(sin(_t * 1.7 + _fase_giro) * 0.25, g, 0.0)
	visual.position.y = sin(_t * 2.4 + _fase_giro) * 0.25
	var j := fase.jogador
	var d := j.global_position - global_position
	var dist := d.length()
	var puxar := j.vivo and ((automatico and _t > espera) or dist < ima)
	if puxar:
		var rapidez := fase.velocidade_atual + (95.0 + _t * 40.0 if automatico else 60.0)
		vel = vel.lerp(d / maxf(dist, 0.01) * rapidez, 1.0 - exp(-9.0 * delta))
	else:
		vel *= exp(-2.2 * delta)
	global_position += vel * delta
	if j.vivo and dist < RAIO_COLETA:
		coletar(j)
		return false
	if global_position.z > fase.trilho.position.z + 25.0:
		if automatico:
			coletar(null)
		else:
			queue_free()
		return false
	return true


## j pode ser null (saque do chefe recolhido na tela de resultado).
func coletar(_j: Object = null) -> void:
	if coletado:
		return
	coletado = true
	if is_instance_valid(fase):
		Inventario.registrar_coleta(fase, tipo, id, valor)
		if fase.is_inside_tree() and _j != null:
			if tipo == "estelar":
				Game.sfx.tocar("tink", -15.0, 0.25)
				Efeitos.faisca(fase, global_position, Color(1.0, 0.8, 0.35))
			else:
				Game.sfx.tocar("brilho", -9.0, 0.1)
				var cor := Inventario.cor_fragmento(id)
				Efeitos.faisca(fase, global_position, cor)
				var txt := "+%d %s" % [valor, Inventario.nome_fragmento(id).to_upper()]
				if Inventario.eh_reliquia(id):
					txt = "RELÍQUIA: " + Inventario.nome_fragmento(id).to_upper()
				if fase.hud.has_method("aviso_saque"):
					fase.hud.call("aviso_saque", txt, cor.lerp(Color.WHITE, 0.25))
				else:
					fase.hud.aviso_curto(txt, cor.lerp(Color.WHITE, 0.25))
	queue_free()


# -----------------------------------------------------------------------------
#  Gestor: um nó por fase move todo o saque (em vez de um _process por item)
# -----------------------------------------------------------------------------
class Gestor extends Node:
	var itens: Array[Saque] = []

	static func de(f: Node) -> Gestor:
		var g: Gestor = null
		if f.has_meta("saque_gestor"):
			g = f.get_meta("saque_gestor") as Gestor
		if g == null:
			g = Gestor.new()
			g.name = "GestorSaque"
			f.add_child(g)
			f.set_meta("saque_gestor", g)
		return g

	func registrar(s: Saque) -> void:
		itens.append(s)
		set_physics_process(true)

	func _physics_process(delta: float) -> void:
		var i := itens.size() - 1
		while i >= 0:
			var s := itens[i]
			if not is_instance_valid(s) or not s.passo(delta):
				itens.remove_at(i)
			i -= 1
		if itens.is_empty():
			set_physics_process(false)


# -----------------------------------------------------------------------------
#  Materiais
# -----------------------------------------------------------------------------
static func mat_ouro() -> ShaderMaterial:
	if not _mats.has("ouro"):
		_mats["ouro"] = Shaders.material("metal_nobre", {"cor": Color(1.0, 0.76, 0.3), "emissao": 0.55, "patina_qtd": 0.0, "rugos": 0.18})
	return _mats["ouro"]


static func _mat_cristal(cor: Color) -> StandardMaterial3D:
	var chave := "cristal" + cor.to_html()
	if not _mats.has(chave):
		var m := StandardMaterial3D.new()
		m.albedo_color = cor.darkened(0.55)
		m.metallic = 0.25
		m.roughness = 0.07
		m.metallic_specular = 0.9
		m.emission_enabled = true
		m.emission = cor
		m.emission_energy_multiplier = 1.7
		m.rim_enabled = true
		m.rim = 0.7
		m.rim_tint = 0.6
		_mats[chave] = m
	return _mats[chave]


static func _mat_lasca(cor: Color) -> StandardMaterial3D:
	var chave := "lasca" + cor.to_html()
	if not _mats.has(chave):
		var m := StandardMaterial3D.new()
		m.albedo_color = cor.lerp(Color(0.55, 0.57, 0.6), 0.35)
		m.metallic = 0.9
		m.roughness = 0.28
		m.emission_enabled = true
		m.emission = cor
		m.emission_energy_multiplier = 0.35
		m.rim_enabled = true
		m.rim = 0.5
		m.rim_tint = 0.8
		_mats[chave] = m
	return _mats[chave]


func _aplicar_mats_fragmento(forma: String) -> void:
	var cor := Inventario.cor_fragmento(id)
	match forma:
		"cristal":
			_peca.set_surface_override_material(0, _mat_cristal(cor))
		"lasca":
			_peca.set_surface_override_material(0, _mat_lasca(cor))
			_peca.set_surface_override_material(1, Modelos.brilho(cor, 3.5))
		"nucleo":
			_peca.set_surface_override_material(0, _mat_cristal(cor))
			_peca.set_surface_override_material(1, mat_ouro())


static func _malha_halo() -> QuadMesh:
	if not _malhas.has("halo"):
		var q := QuadMesh.new()
		q.size = Vector2(2.6, 2.6)
		_malhas["halo"] = q
	return _malhas["halo"]


static func _mat_halo(cor: Color) -> StandardMaterial3D:
	var chave := "halo" + cor.to_html()
	if not _mats.has(chave):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_texture = Efeitos.textura_suave()
		m.albedo_color = Color(cor.r * 0.55, cor.g * 0.55, cor.b * 0.55, 0.55)
		m.disable_receive_shadows = true
		m.no_depth_test = false
		_mats[chave] = m
	return _mats[chave]


# -----------------------------------------------------------------------------
#  Malhas do saque
# -----------------------------------------------------------------------------
## Chip de estelares: ficha hexagonal com aro chanfrado, sulco gravado, estrela
## ✦ em relevo nas duas faces e seis filetes acesos na borda.
static func malha_chip() -> ArrayMesh:
	if _malhas.has("chip"):
		return _malhas["chip"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var perfil := PackedVector2Array([
		Vector2(0.0, 0.085), Vector2(0.17, 0.085), Vector2(0.2, 0.068), Vector2(0.33, 0.068),
		Vector2(0.35, 0.045), Vector2(0.39, 0.045), Vector2(0.41, 0.068), Vector2(0.47, 0.068),
		Vector2(0.53, 0.032), Vector2(0.53, -0.032), Vector2(0.47, -0.068), Vector2(0.41, -0.068),
		Vector2(0.39, -0.045), Vector2(0.35, -0.045), Vector2(0.33, -0.068), Vector2(0.2, -0.068),
		Vector2(0.17, -0.085), Vector2(0.0, -0.085)])
	var cores := [COR_FACE, COR_QUINA, COR_FACE, COR_VINCO, COR_VINCO, COR_VINCO, COR_FACE, COR_QUINA,
		COR_FACE, COR_QUINA, COR_FACE, COR_VINCO, COR_VINCO, COR_VINCO, COR_FACE, COR_QUINA, COR_FACE]
	torno(st, perfil, 6, Transform3D.IDENTITY, cores, deg_to_rad(30.0))
	# estrela de quatro pontas em relevo (o símbolo ✦ dos estelares)
	for lado: float in [1.0, -1.0]:
		_estrela(st, 0.085 * lado, 0.02 * lado, 0.14, 0.042)
	var m := st.commit()
	m.surface_set_material(0, mat_ouro())
	# filetes acesos no meio de cada face lateral
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var apotema := 0.53 * cos(deg_to_rad(30.0))
	for k in 6:
		var a := deg_to_rad(30.0 + 30.0 + 60.0 * k)
		var dir := Vector3(cos(a), 0, sin(a))
		var b := Basis(dir.cross(Vector3.UP).normalized(), Vector3.UP, dir)
		caixa(st2, Vector3(0.16, 0.026, 0.03), 0.008, Transform3D(b, dir * apotema))
	m = st2.commit(m)
	m.surface_set_material(1, Modelos.brilho(Color(0.35, 0.9, 1.0), 3.2))
	_malhas["chip"] = m
	return m


## Estrela de 4 pontas extrudada a partir do plano y0 (altura h; h < 0 = face de baixo).
static func _estrela(st: SurfaceTool, y0: float, h: float, r_ext: float, r_int: float) -> void:
	var cima := Vector3(0, signf(h), 0)
	var pts_b := PackedVector3Array()
	var pts_t := PackedVector3Array()
	for i in 8:
		var a := deg_to_rad(45.0 * i)
		var r := r_ext if i % 2 == 0 else r_int
		var p := Vector2(cos(a), sin(a)) * r
		pts_b.append(Vector3(p.x, y0, p.y))
		# topo levemente menor: chanfro nas laterais
		var q := p * (0.86 if i % 2 == 0 else 0.7)
		pts_t.append(Vector3(q.x, y0 + h, q.y))
	var centro := Vector3(0, y0 + h * 1.25, 0)
	for i in 8:
		var j := (i + 1) % 8
		# topo em pirâmide baixa: cada ponta vira duas facetas que pegam luz
		tri(st, pts_t[i], pts_t[j], centro, cima, COR_QUINA)
		var fora := ((pts_b[i] + pts_b[j]) * 0.5) * Vector3(1, 0, 1)
		quad(st, pts_b[i], pts_b[j], pts_t[j], pts_t[i], fora + cima * 0.3, COR_FACE)


static func malha_fragmento(forma: String) -> ArrayMesh:
	var chave := "frag_" + forma
	if _malhas.has(chave):
		return _malhas[chave]
	var m: ArrayMesh
	match forma:
		"lasca":
			m = _malha_lasca()
		"nucleo":
			m = _malha_nucleo()
		_:
			m = _malha_cristais()
	_malhas[chave] = m
	return m


## Aglomerado de três cristais de quartzo (prisma hexagonal + pontas).
static func _malha_cristais() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	cristal(st, Vector3(0, -0.45, 0), Vector3(0.05, 1, 0.02), 1.25, 0.26, rng)
	cristal(st, Vector3(0.16, -0.5, 0.06), Vector3(0.65, 1, 0.15), 0.78, 0.17, rng)
	cristal(st, Vector3(-0.15, -0.48, -0.05), Vector3(-0.7, 1, -0.25), 0.6, 0.14, rng)
	return st.commit()


## Cristal de quartzo: prisma hexagonal irregular, ponta em pirâmide e base
## lascada. Faces planas; o rng deixa cada um diferente.
static func cristal(st: SurfaceTool, base: Vector3, dir: Vector3, comp: float, raio: float, rng: RandomNumberGenerator, lados: int = 6) -> void:
	var b := Modelos.basis_y(dir)
	var xf := Transform3D(b, base)
	var anel_a: Array = []
	var anel_b: Array = []
	var giro := rng.randf() * TAU
	for i in lados:
		var a := giro + TAU * i / lados + rng.randf_range(-0.12, 0.12)
		var r := raio * rng.randf_range(0.82, 1.08)
		anel_a.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		anel_b.append(Vector3(cos(a) * r * 0.96, comp * rng.randf_range(0.6, 0.72), sin(a) * r * 0.96))
	var ponta := Vector3(rng.randf_range(-0.05, 0.05) * raio, comp, rng.randf_range(-0.05, 0.05) * raio)
	var fundo := Vector3(0, -raio * 0.9, 0)
	var meio := Vector3(0, comp * 0.4, 0)
	for i in lados:
		var j := (i + 1) % lados
		var a0: Vector3 = anel_a[i]
		var a1: Vector3 = anel_a[j]
		var b0: Vector3 = anel_b[i]
		var b1: Vector3 = anel_b[j]
		_quad_xf(st, xf, a0, a1, b1, b0, ((a0 + a1 + b0 + b1) * 0.25 - meio), COR_FACE)
		_tri_xf(st, xf, b0, b1, ponta, ((b0 + b1 + ponta) / 3.0 - meio), COR_QUINA)
		_tri_xf(st, xf, a1, a0, fundo, ((a0 + a1 + fundo) / 3.0 - meio), COR_FACE)


## Lasca de metal: placa irregular com chanfro em volta e um filete aceso.
static func _malha_lasca() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var contorno := PackedVector2Array([Vector2(-0.62, 0.05), Vector2(-0.3, -0.42), Vector2(0.22, -0.48), Vector2(0.6, -0.12),
		Vector2(0.52, 0.3), Vector2(0.05, 0.52), Vector2(-0.4, 0.4)])
	var xf := Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(18.0)), Vector3.ZERO)
	placa(st, contorno, 0.16, 0.05, xf)
	# segunda lasca menor, dobrada
	var c2 := PackedVector2Array([Vector2(-0.25, -0.05), Vector2(0.0, -0.3), Vector2(0.3, -0.18), Vector2(0.24, 0.2), Vector2(-0.12, 0.25)])
	placa(st, c2, 0.12, 0.035, Transform3D(Basis.from_euler(Vector3(0.6, 0.4, -0.9)), Vector3(0.35, -0.22, 0.12)))
	var m := st.commit()
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	# filetes de circuito acesos sobre a lasca maior
	for p in [[Vector3(-0.1, 0.085, 0.0), 0.0, 0.5], [Vector3(0.18, 0.085, 0.14), 1.2, 0.26]]:
		var bb := Basis(Vector3.UP, float(p[1]))
		caixa(st2, Vector3(float(p[2]), 0.02, 0.035), 0.008, xf * Transform3D(bb, p[0]))
	return st2.commit(m)


## Gema lapidada (coroa, mesa e pavilhão) num aro de ouro com quatro garras.
static func _malha_nucleo() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	var cintura: Array = []
	var mesa: Array = []
	for i in n:
		var a := TAU * i / n
		cintura.append(Vector3(cos(a) * 0.42, 0.0, sin(a) * 0.42))
		var a2 := a + PI / n
		mesa.append(Vector3(cos(a2) * 0.24, 0.3, sin(a2) * 0.24))
	var topo := Vector3(0, 0.3, 0)
	var fundo := Vector3(0, -0.62, 0)
	for i in n:
		var j := (i + 1) % n
		# coroa: triângulos alternados entre a cintura e a mesa (lapidação)
		tri(st, cintura[i], cintura[j], mesa[i], (cintura[i] + cintura[j] + mesa[i]) / 3.0, COR_FACE)
		tri(st, mesa[i], cintura[j], mesa[j], (mesa[i] + cintura[j] + mesa[j]) / 3.0 + Vector3(0, 0.2, 0), COR_QUINA)
		tri(st, mesa[i], mesa[j], topo, Vector3.UP, COR_FACE)
		# pavilhão em duas camadas de facetas
		var meio_i: Vector3 = (cintura[i] as Vector3) * 0.55 + Vector3(0, -0.3, 0)
		var meio_j: Vector3 = (cintura[j] as Vector3) * 0.55 + Vector3(0, -0.3, 0)
		quad(st, cintura[j], cintura[i], meio_i, meio_j, ((cintura[i] + cintura[j]) as Vector3) * 0.5 + Vector3(0, -0.3, 0), COR_FACE)
		tri(st, meio_j, meio_i, fundo, (meio_i + meio_j) * 0.5 + Vector3(0, -0.2, 0), COR_QUINA)
	var m := st.commit()
	# aro de ouro com garras
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var aro := PackedVector2Array([Vector2(0.4, 0.07), Vector2(0.47, 0.07), Vector2(0.5, 0.035), Vector2(0.5, -0.035),
		Vector2(0.47, -0.07), Vector2(0.4, -0.07)])
	torno(st2, aro, 8, Transform3D.IDENTITY, [COR_FACE, COR_QUINA, COR_FACE, COR_QUINA, COR_FACE], PI / 8.0)
	for i in 4:
		var a := TAU * i / 4.0 + PI / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		var base := d * 0.44 + Vector3(0, 0.05, 0)
		var ponta := d * 0.27 + Vector3(0, 0.27, 0)
		var eixo := (ponta - base).normalized()
		var bb := Basis(d.cross(eixo).normalized(), eixo, d)
		caixa(st2, Vector3(0.07, (ponta - base).length() + 0.04, 0.05), 0.012, Transform3D(bb.orthonormalized(), (base + ponta) * 0.5))
	return st2.commit(m)


## Placa de contorno qualquer, extrudada com chanfro (lasca, chapas).
static func placa(st: SurfaceTool, contorno: PackedVector2Array, espessura: float, chanfro: float, xf: Transform3D) -> void:
	var n := contorno.size()
	var centro := Vector2.ZERO
	for p in contorno:
		centro += p
	centro /= n
	var h := espessura * 0.5
	var ext_c: Array = []
	var ext_b: Array = []
	var int_c: Array = []
	var int_b: Array = []
	for p in contorno:
		var dentro := centro + (p - centro) * (1.0 - chanfro / maxf((p - centro).length(), 0.01))
		ext_c.append(Vector3(p.x, h - chanfro, p.y))
		ext_b.append(Vector3(p.x, -h + chanfro, p.y))
		int_c.append(Vector3(dentro.x, h, dentro.y))
		int_b.append(Vector3(dentro.x, -h, dentro.y))
	var c3 := Vector3(centro.x, 0, centro.y)
	for i in n:
		var j := (i + 1) % n
		_tri_xf(st, xf, int_c[i], int_c[j], c3 + Vector3(0, h, 0), Vector3.UP, COR_FACE)
		_tri_xf(st, xf, int_b[j], int_b[i], c3 - Vector3(0, h, 0), Vector3.DOWN, COR_FACE)
		var fora: Vector3 = ((ext_c[i] + ext_c[j]) as Vector3) * 0.5 - c3
		fora.y = 0.0
		_quad_xf(st, xf, int_c[i], int_c[j], ext_c[j], ext_c[i], fora + Vector3(0, 0.6, 0), COR_QUINA)
		_quad_xf(st, xf, ext_c[i], ext_c[j], ext_b[j], ext_b[i], fora, COR_FACE)
		_quad_xf(st, xf, ext_b[i], ext_b[j], int_b[j], int_b[i], fora - Vector3(0, 0.6, 0), COR_QUINA)


# -----------------------------------------------------------------------------
#  Geometria facetada (normais planas por face). Godot usa faces da frente em
#  sentido horário; "fora" diz para que lado a face aponta.
# -----------------------------------------------------------------------------
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, fora: Vector3, cor: Color = COR_FACE) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-14:
		return
	if n.dot(fora) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	st.set_color(cor)
	st.set_normal(n)
	st.add_vertex(a)
	st.set_color(cor)
	st.set_normal(n)
	st.add_vertex(c)
	st.set_color(cor)
	st.set_normal(n)
	st.add_vertex(b)


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, fora: Vector3, cor: Color = COR_FACE) -> void:
	tri(st, a, b, c, fora, cor)
	tri(st, a, c, d, fora, cor)


static func _tri_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3, fora: Vector3, cor: Color) -> void:
	tri(st, xf * a, xf * b, xf * c, xf.basis * fora, cor)


static func _quad_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3, fora: Vector3, cor: Color) -> void:
	quad(st, xf * a, xf * b, xf * c, xf * d, xf.basis * fora, cor)


## Torno facetado: gira o perfil (x = raio, y = altura; de cima para baixo,
## por fora) em volta de Y com "lados" faces planas. cores[i] = cor do
## segmento i do perfil (opcional).
static func torno(st: SurfaceTool, perfil: PackedVector2Array, lados: int, xf: Transform3D = Transform3D.IDENTITY, cores: Array = [], giro0: float = 0.0) -> void:
	for i in perfil.size() - 1:
		var p0 := perfil[i]
		var p1 := perfil[i + 1]
		var dp := p1 - p0
		var n2 := Vector2(-dp.y, dp.x)  # normal para fora do perfil
		var cor: Color = cores[i] if i < cores.size() else (COR_QUINA if absf(dp.x) > 0.001 and absf(dp.y) > 0.001 else COR_FACE)
		for j in lados:
			var a0 := giro0 + TAU * j / lados
			var a1 := giro0 + TAU * (j + 1) / lados
			var am := (a0 + a1) * 0.5
			var c0 := Vector3(cos(a0), 0, sin(a0))
			var c1 := Vector3(cos(a1), 0, sin(a1))
			var fora := Vector3(cos(am), 0, sin(am)) * n2.x + Vector3(0, n2.y, 0)
			var v00 := c0 * p0.x + Vector3(0, p0.y, 0)
			var v01 := c1 * p0.x + Vector3(0, p0.y, 0)
			var v10 := c0 * p1.x + Vector3(0, p1.y, 0)
			var v11 := c1 * p1.x + Vector3(0, p1.y, 0)
			if p0.x < 0.0001:
				_tri_xf(st, xf, v00, v11, v10, fora, cor)
			elif p1.x < 0.0001:
				_tri_xf(st, xf, v00, v01, v10, fora, cor)
			else:
				_quad_xf(st, xf, v00, v01, v11, v10, fora, cor)


## Caixa com todas as arestas chanfradas (26 faces): a peça básica de
## superfície dura. tam = dimensões totais; ch = largura do chanfro.
static func caixa(st: SurfaceTool, tam: Vector3, ch: float, xf: Transform3D = Transform3D.IDENTITY, cor: Color = COR_FACE, cor_ch: Color = COR_QUINA) -> void:
	var h := tam * 0.5
	ch = minf(ch, minf(h.x, minf(h.y, h.z)) * 0.9)
	var hx := h.x
	var hy := h.y
	var hz := h.z
	# faces principais
	for s: float in [-1.0, 1.0]:
		_quad_xf(st, xf, Vector3(s * hx, hy - ch, hz - ch), Vector3(s * hx, hy - ch, -hz + ch), Vector3(s * hx, -hy + ch, -hz + ch), Vector3(s * hx, -hy + ch, hz - ch), Vector3(s, 0, 0), cor)
		_quad_xf(st, xf, Vector3(hx - ch, s * hy, hz - ch), Vector3(-hx + ch, s * hy, hz - ch), Vector3(-hx + ch, s * hy, -hz + ch), Vector3(hx - ch, s * hy, -hz + ch), Vector3(0, s, 0), cor)
		_quad_xf(st, xf, Vector3(hx - ch, hy - ch, s * hz), Vector3(-hx + ch, hy - ch, s * hz), Vector3(-hx + ch, -hy + ch, s * hz), Vector3(hx - ch, -hy + ch, s * hz), Vector3(0, 0, s), cor)
	# chanfros das 12 arestas
	for sa: float in [-1.0, 1.0]:
		for sb: float in [-1.0, 1.0]:
			# arestas paralelas a Z
			_quad_xf(st, xf, Vector3(sa * hx, sb * (hy - ch), hz - ch), Vector3(sa * hx, sb * (hy - ch), -hz + ch),
				Vector3(sa * (hx - ch), sb * hy, -hz + ch), Vector3(sa * (hx - ch), sb * hy, hz - ch), Vector3(sa, sb, 0), cor_ch)
			# paralelas a X
			_quad_xf(st, xf, Vector3(hx - ch, sa * hy, sb * (hz - ch)), Vector3(-hx + ch, sa * hy, sb * (hz - ch)),
				Vector3(-hx + ch, sa * (hy - ch), sb * hz), Vector3(hx - ch, sa * (hy - ch), sb * hz), Vector3(0, sa, sb), cor_ch)
			# paralelas a Y
			_quad_xf(st, xf, Vector3(sa * hx, hy - ch, sb * (hz - ch)), Vector3(sa * hx, -hy + ch, sb * (hz - ch)),
				Vector3(sa * (hx - ch), -hy + ch, sb * hz), Vector3(sa * (hx - ch), hy - ch, sb * hz), Vector3(sa, 0, sb), cor_ch)
	# cantos
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				_tri_xf(st, xf, Vector3(sx * hx, sy * (hy - ch), sz * (hz - ch)), Vector3(sx * (hx - ch), sy * hy, sz * (hz - ch)),
					Vector3(sx * (hx - ch), sy * (hy - ch), sz * hz), Vector3(sx, sy, sz), cor_ch)

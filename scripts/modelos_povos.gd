class_name ModelosPovos
extends RefCounted
## =============================================================================
##  GALÁXIA X — personagens esculpidos (humanos e povos aliados)
##
##  Modelos gerados por ferramentas/esculpir/personagens*.py (SDF + dual
##  contouring) e gravados em modelos3d/personagens_*.glb. Cada peça do .glb
##  se chama "<grupo>_<peça>__<material>" e já vem posicionada no seu pivô
##  (olhos, pálpebras, mandíbula, cabeça), então as animações são rotações
##  simples dos nós.
##
##  Uso:
##    ModelosPovos.busto("vega")                       -> busto animável
##    ModelosPovos.busto("piloto_homem_capacete")      -> com capacete de voo
##    ModelosPovos.corpo("piloto_mulher")              -> corpo inteiro em pé
##    ModelosPovos.prisao("oceano")                    -> bolha/jaula/cápsula com o povo dentro
##    ModelosPovos.capacete()                          -> capacete avulso (adereço)
##  O papel ("protagonista" / "ala") só muda a cor da faixa do traje:
##  vazio = automático (pelo gênero escolhido em Game.piloto()).
##
##  Corpos: pés em y = 0, de frente para -Z, em metros (o chamador ajusta a
##  altura). Bustos: origem entre os ouvidos, de frente para -Z, em metros.
##  Metas dos bustos/corpos: "cabeca", "mandibula", "palpebras", "olhos",
##  "vivo" (o próprio nó raiz, um ModelosPovos.Vivo que respira, pisca,
##  move os olhos e fala com falar(true/false)).
## =============================================================================

const DIR := "res://modelos3d/"
const COR_PROTAGONISTA := Color(0.1, 0.35, 0.9)
const COR_ALA := Color(0.95, 0.45, 0.1)

## Aparência de cada personagem (cores lineares aproximadas).
const ASPECTO := {
	"piloto_homem": {"pele": Color(0.8, 0.62, 0.5), "iris": Color(0.36, 0.48, 0.58), "iris2": Color(0.55, 0.6, 0.62),
		"cabelo_raiz": Color(0.4, 0.31, 0.19), "cabelo_ponta": Color(0.84, 0.73, 0.52), "cabelo_luz": Color(0.93, 0.86, 0.68),
		"sobr": Color(0.46, 0.36, 0.23), "sardas": 0.0, "labio": Color(0.72, 0.42, 0.38)},
	"piloto_mulher": {"pele": Color(0.62, 0.43, 0.31), "iris": Color(0.42, 0.26, 0.1), "iris2": Color(0.62, 0.45, 0.18),
		"cabelo_raiz": Color(0.08, 0.055, 0.04), "cabelo_ponta": Color(0.2, 0.13, 0.08), "cabelo_luz": Color(0.8, 0.62, 0.38),
		"sobr": Color(0.08, 0.055, 0.04), "sardas": 0.0, "labio": Color(0.58, 0.3, 0.27)},
	"vega": {"pele": Color(0.78, 0.6, 0.5), "iris": Color(0.3, 0.42, 0.55), "iris2": Color(0.5, 0.58, 0.62),
		"cabelo_raiz": Color(0.5, 0.5, 0.52), "cabelo_ponta": Color(0.78, 0.78, 0.8), "cabelo_luz": Color(0.85, 0.85, 0.87),
		"sobr": Color(0.45, 0.44, 0.44), "sardas": 0.0, "labio": Color(0.66, 0.42, 0.4)},
	"imperador_1": {"pele": Color(0.86, 0.78, 0.6), "iris": Color(0.75, 0.55, 0.12), "iris2": Color(0.95, 0.8, 0.3),
		"cabelo_raiz": Color(0.75, 0.74, 0.72), "cabelo_ponta": Color(0.93, 0.92, 0.9), "cabelo_luz": Color(0.97, 0.96, 0.94),
		"sobr": Color(0.8, 0.8, 0.78), "sardas": 0.0, "labio": Color(0.62, 0.45, 0.4)},
	"imperador_2": {"pele": Color(0.6, 0.57, 0.68), "iris": Color(0.7, 0.15, 0.1), "iris2": Color(0.95, 0.4, 0.15),
		"cabelo_raiz": Color(0.1, 0.1, 0.12), "cabelo_ponta": Color(0.15, 0.15, 0.18), "cabelo_luz": Color(0.2, 0.2, 0.24),
		"sobr": Color(0.12, 0.12, 0.14), "sardas": 0.0, "labio": Color(0.42, 0.32, 0.4)},
	"imperador_3": {"pele": Color(0.82, 0.77, 0.76), "iris": Color(0.25, 0.6, 0.55), "iris2": Color(0.55, 0.85, 0.7),
		"cabelo_raiz": Color(0.12, 0.1, 0.12), "cabelo_ponta": Color(0.22, 0.18, 0.22), "cabelo_luz": Color(0.4, 0.3, 0.42),
		"sobr": Color(0.1, 0.08, 0.1), "sardas": 0.0, "labio": Color(0.45, 0.2, 0.25)},
	"lira": {"pele": Color(0.7, 0.52, 0.42), "iris": Color(0.25, 0.4, 0.22), "iris2": Color(0.45, 0.5, 0.25),
		"cabelo_raiz": Color(0.2, 0.07, 0.04), "cabelo_ponta": Color(0.42, 0.14, 0.07), "cabelo_luz": Color(0.6, 0.25, 0.12),
		"sobr": Color(0.18, 0.07, 0.04), "sardas": 0.6, "labio": Color(0.62, 0.36, 0.33)},
}

## Rosto: sombra de barba, idade (olheiras, manchas, rugosidade), rubor das
## bochechas/nariz e cor da esclera de cada personagem.
const ROSTO := {
	"piloto_homem": {"barba": 0.35, "idade": 0.1, "rubor": 1.0},
	"piloto_mulher": {"barba": 0.0, "idade": 0.05, "rubor": 0.9},
	"vega": {"barba": 0.0, "idade": 0.65, "rubor": 0.8},
	"lira": {"barba": 0.0, "idade": 0.3, "rubor": 1.1},
	"imperador_1": {"barba": 0.25, "idade": 0.75, "rubor": 0.5, "esclera": Color(0.78, 0.72, 0.6)},
	"imperador_2": {"barba": 0.45, "idade": 0.4, "rubor": 0.3, "esclera": Color(0.75, 0.62, 0.6)},
	"imperador_3": {"barba": 0.0, "idade": 0.5, "rubor": 0.6, "esclera": Color(0.76, 0.74, 0.74)},
}

static var _pecas_cache := {}
static var _mats := {}


## Interface antiga da vitrine: os personagens não são "criar(tipo)".
static func criar(_tipo: String) -> Node3D:
	return null


# =============================================================================
#  Carregamento das peças (malha + transformação do pivô)
# =============================================================================
static func _pecas(arquivo: String) -> Array:
	if _pecas_cache.has(arquivo):
		return _pecas_cache[arquivo]
	var lista: Array = []
	var caminho := DIR + arquivo
	if ResourceLoader.exists(caminho):
		var cena := load(caminho) as PackedScene
		if cena != null:
			var raiz := cena.instantiate()
			var pilha: Array = [[raiz, Transform3D.IDENTITY]]
			while pilha.size() > 0:
				var item: Array = pilha.pop_back()
				var n: Node = item[0]
				var xf: Transform3D = item[1]
				if n is Node3D and n != raiz:
					xf = xf * (n as Node3D).transform
				if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
					lista.append({"nome": String(n.name), "malha": (n as MeshInstance3D).mesh, "xf": xf})
				for c in n.get_children():
					pilha.append([c, xf])
			raiz.free()
	_pecas_cache[arquivo] = lista
	return lista


## "busto_olhoE__globo" -> ["busto", "olhoE", "globo"]
static func _partes_nome(nome: String) -> Array:
	var mat := nome.get_slice("__", 1)
	var esq := nome.get_slice("__", 0)
	var i := esq.find("_")
	return [esq.substr(0, i), esq.substr(i + 1), mat]


static func _papel_auto(id: String, papel: String) -> String:
	if papel != "":
		return papel
	if id.begins_with("piloto_"):
		var genero := "homem" if id.begins_with("piloto_homem") else "mulher"
		var g: Node = Engine.get_main_loop().root.get_node_or_null("Game") if Engine.get_main_loop() is SceneTree else null
		var prot := "homem"
		if g != null and g.has_method("piloto"):
			prot = str(g.call("piloto"))
		return "protagonista" if genero == prot else "ala"
	return "protagonista"


# =============================================================================
#  BUSTO
# =============================================================================
static func busto(id: String, papel := "") -> Node3D:
	var capacete := id.ends_with("_capacete")
	var quem := id.trim_suffix("_capacete")
	var pecas := _pecas("personagens_%s.glb" % quem)
	if pecas.is_empty():
		return null
	papel = _papel_auto(quem, papel)
	var r := _montar(quem, pecas, "busto", papel, capacete)
	r.name = "Busto_" + id
	return r


# =============================================================================
#  CORPO INTEIRO (pilotos)
# =============================================================================
static func corpo(id: String, papel := "") -> Node3D:
	var pecas := _pecas("personagens_%s_corpo.glb" % id)
	if pecas.is_empty():
		return null
	papel = _papel_auto(id, papel)
	var r := _montar(id, pecas, "corpo", papel, false)
	r.name = "Corpo_" + id
	return r


## Capacete avulso (adereço para carregar debaixo do braço).
static func capacete(papel := "protagonista") -> Node3D:
	var pecas := _pecas("personagens_piloto_homem.glb")
	if pecas.is_empty():
		return null
	var r := Node3D.new()
	r.name = "Capacete"
	var mats := _materiais("piloto_homem", papel)
	for p in pecas:
		var pn: Array = _partes_nome(p["nome"])
		if pn[1] != "capacete":
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = p["malha"]
		mi.transform = p["xf"]
		mi.material_override = mats.get(pn[2], mats["traje"])
		r.add_child(mi)
	return r


# =============================================================================
#  Montagem: cabeça com pivô, olhos, pálpebras, mandíbula
# =============================================================================
static func _montar(quem: String, pecas: Array, grupo: String, papel: String, capacete: bool) -> Node3D:
	var r := Vivo.new()
	var mats := _materiais(quem, papel)
	var no_cabeca := Node3D.new()
	no_cabeca.name = "cabeca"
	var pivos := {}
	# 1) pivôs (transformações das peças-âncora)
	for p in pecas:
		var pn: Array = _partes_nome(p["nome"])
		if pn[0] != grupo:
			continue
		var peca: String = pn[1]
		if peca in ["cabeca", "palpebras", "mandibula", "olhoE", "olhoD"] and not pivos.has(peca):
			pivos[peca] = (p["xf"] as Transform3D)
	# os .glb dos bustos passaram pelo decimar_glb.py, que "assa" as transformações
	# nos vértices: os pivôs chegam zerados. Sem eles os olhos giram em volta da
	# cabeça e o shader do olho não acha a íris (olho todo branco).
	var o_glb := _reconstruir_pivos(pecas, grupo, pivos)
	var xf_cab: Transform3D = pivos.get("cabeca", Transform3D.IDENTITY)
	no_cabeca.transform = xf_cab
	r.add_child(no_cabeca)
	var inv_cab := xf_cab.affine_inverse()
	var nos := {}
	for nome in ["palpebras", "mandibula", "olhoE", "olhoD"]:
		if pivos.has(nome):
			var n := Node3D.new()
			n.name = nome
			n.transform = inv_cab * (pivos[nome] as Transform3D)
			no_cabeca.add_child(n)
			nos[nome] = n
	var na_cabeca := ["cabeca", "cabelo", "rabo", "sobrancelha", "dentes", "capacete", "elastico", "acessorio"]
	var pele: Array = []
	var corpo_mis: Array = []
	for p in pecas:
		var pn: Array = _partes_nome(p["nome"])
		if pn[0] != grupo:
			continue
		var peca: String = pn[1]
		var mat: String = pn[2]
		if peca == "capacete" and not capacete:
			continue
		if capacete and peca in ["rabo", "cabelo", "elastico"]:
			continue  # o cabelo fica todo dentro do capacete
		var mi := MeshInstance3D.new()
		mi.name = "%s__%s" % [peca, mat]
		mi.mesh = p["malha"]
		var m: Material = mats.get(mat, mats["traje"])
		if peca == "capacete" and mat == "faixa":
			m = mats["faixa"]
		mi.material_override = m
		if mat in ["cilios", "cornea", "emblema", "metal", "dentes", "gengiva", "lingua", "elastico"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var xf: Transform3D = p["xf"]
		var inv_xf := xf.affine_inverse()
		if nos.has(peca):
			nos[peca].add_child(mi)
			mi.transform = (pivos[peca] as Transform3D).affine_inverse() * xf
		elif peca in na_cabeca:
			no_cabeca.add_child(mi)
			mi.transform = inv_cab * xf
		else:
			r.add_child(mi)
			mi.transform = xf
			corpo_mis.append(mi)
		# os shaders do rosto trabalham no espaço da malha (VERTEX): recebem ali
		# a origem da cabeça (entre os ouvidos), o centro do olho e a dobradiça
		if mat == "pele" or mat == "dentes":
			mi.set_instance_shader_parameter("origem", inv_xf * o_glb)
			if mat == "pele" and pivos.has("mandibula"):
				mi.set_instance_shader_parameter("dobradica", inv_xf * (pivos["mandibula"] as Transform3D).origin)
		elif mat in ["globo", "cornea"] and pivos.has(peca):
			mi.set_instance_shader_parameter("centro", inv_xf * (pivos[peca] as Transform3D).origin)
		if mat == "pele" and peca == "cabeca":
			pele.append(mi)
	# fundo da boca: anteparo escuro atrás dos dentes, dentro da cabeça; onde a
	# boca aberta deixar ver além da cavidade esculpida, aparece escuro (e não
	# o fundo da cena através da cabeça)
	if pivos.has("mandibula") and not pele.is_empty():
		var pm: MeshInstance3D = pele[0]
		var fundo := MeshInstance3D.new()
		fundo.name = "fundo_boca"
		var q := QuadMesh.new()
		q.size = Vector2(0.062, 0.04)
		fundo.mesh = q
		var mf := _padrao(Color(0.05, 0.014, 0.014), 1.0, 0.0)
		mf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mf.cull_mode = BaseMaterial3D.CULL_DISABLED
		fundo.material_override = mf
		fundo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fundo.position = (pm.get_instance_shader_parameter("origem") as Vector3) + Vector3(0.0, -0.046, -0.066)
		pm.add_child(fundo)
	r.cabeca = no_cabeca
	r.mandibula = nos.get("mandibula")
	r.palpebras = nos.get("palpebras")
	r.olhos = [nos.get("olhoE"), nos.get("olhoD")]
	r.pele = pele
	r.corpo_mis = corpo_mis
	r.e_corpo = grupo == "corpo"
	r.set_meta("cabeca", no_cabeca)
	r.set_meta("mandibula", nos.get("mandibula"))
	r.set_meta("palpebras", nos.get("palpebras"))
	r.set_meta("olhos", r.olhos)
	r.set_meta("vivo", r)
	r.set_meta("papel", papel)
	# quem esta cabeça é para a Voz (a boca segue a fala desse personagem)
	if quem.begins_with("piloto_"):
		r.voz_id = "ala" if papel == "ala" else "piloto"
	else:
		r.voz_id = quem
	return r


## Refaz os pivôs que o decimar_glb.py zerou (transformações assadas nos
## vértices), pelas medidas de ferramentas/esculpir/personagens.py: olho de
## 12 mm de raio com a frente para -Z; olho_y = 0,014·e; dobradiça da mandíbula
## em (0, -0,006·e, -0,006·e) e pescoço em (0, -0,145·e, 0,012·e), onde e é a
## escala do rosto. Devolve a origem da cabeça (entre os ouvidos) no .glb.
static func _reconstruir_pivos(pecas: Array, grupo: String, pivos: Dictionary) -> Vector3:
	var centros := {}
	for p in pecas:
		var pn: Array = _partes_nome(p["nome"])
		if pn[0] != grupo or pn[2] != "globo" or not (pn[1] in ["olhoE", "olhoD"]):
			continue
		var caixa: AABB = (p["xf"] as Transform3D) * (p["malha"] as Mesh).get_aabb()
		var raio := caixa.size.x * 0.5
		var c := caixa.get_center()
		c.z = caixa.end.z - raio  # a frente do globo é achatada (íris); o fundo é esférico
		centros[pn[1]] = c
	if centros.size() < 2:
		return Vector3.ZERO
	var meio: Vector3 = (centros["olhoE"] + centros["olhoD"]) * 0.5
	var assado := true
	for k in ["olhoE", "olhoD"]:
		if pivos.has(k) and not (pivos[k] as Transform3D).origin.is_zero_approx():
			assado = false
	if not assado:
		# pivôs intactos (corpo inteiro): só a origem da cabeça, pela altura do olho
		var cab: Vector3 = (pivos["cabeca"] as Transform3D).origin if pivos.has("cabeca") else meio
		var e_c := (meio.y - cab.y) / 0.159
		return cab - Vector3(0.0, -0.145 * e_c, 0.012 * e_c)
	var e := meio.y / 0.014
	var o := Vector3(0.0, meio.y - 0.014 * e, meio.z + 0.07 * e)
	for k in centros:
		pivos[k] = Transform3D(Basis.IDENTITY, centros[k])
	pivos["palpebras"] = Transform3D(Basis.IDENTITY, Vector3(0.0, meio.y, meio.z))
	pivos["mandibula"] = Transform3D(Basis.IDENTITY, o + Vector3(0.0, -0.006 * e, -0.006 * e))
	pivos["cabeca"] = Transform3D(Basis.IDENTITY, o + Vector3(0.0, -0.145 * e, 0.012 * e))
	return o


# =============================================================================
#  Animação: respiração, piscar, olhar, micro-movimentos e fala
# =============================================================================
class Vivo extends Node3D:
	## Ângulo (rad) que a pálpebra superior desce para fechar o olho.
	const PALPEBRA_FECHA := 0.72
	## Abertura máxima da mandíbula (rad) com a fala no volume máximo.
	const MANDIBULA_MAX := 0.17
	var cabeca: Node3D
	var mandibula: Node3D
	var palpebras: Node3D
	var olhos: Array = []
	var pele: Array = []
	var corpo_mis: Array = []
	var e_corpo := false
	var animar := true
	## Quem esta cabeça é para a Voz ("vega", "lira", "piloto", "ala",
	## "imperador_1"...). Quando Game.voz fala como ele, a boca segue a fala.
	var voz_id := ""
	## Para onde os olhos procuram (a câmera do retrato, por exemplo): o
	## personagem olha nos olhos de quem vê. Nulo = olha em frente.
	var olhar_alvo: Node3D = null
	## Testes: >= 0 fixa a abertura da boca (0..1) / o fechamento das pálpebras.
	var forcar_boca := -1.0
	var forcar_piscar := -1.0
	var _t := 0.0
	var _falando := false
	var _boca := 0.0
	var _vel_boca := 0.0
	var _alvo_boca := 0.0
	var _prox_silaba := 0.0
	var _prox_piscar := 1.2
	var _piscar := -1.0
	var _dur_piscar := 0.16
	var _piscar_de_novo := false
	var _desvio := Vector2.ZERO
	var _alvo_desvio := Vector2.ZERO
	var _prox_sacada := 0.9
	var _micro := Vector2.ZERO
	var _prox_micro := 0.3
	var _aceno := 0.0
	var _semente := randf() * 100.0
	var _voz: Node = null
	var _procurou_voz := false

	## Liga/desliga a boca falando sem a Voz (sílabas aleatórias). Com a Voz
	## falando como este personagem, a boca segue a amplitude dela.
	func falar(ativo: bool) -> void:
		_falando = ativo

	func _ready() -> void:
		_t = randf() * 10.0
		_prox_piscar = randf_range(0.6, 3.0)

	## Amplitude (0..1) da fala deste personagem, ou -1 se a Voz não fala como ele.
	func _amplitude_voz() -> float:
		if not _procurou_voz:
			_procurou_voz = true
			var ml := Engine.get_main_loop()
			var g: Node = (ml as SceneTree).root.get_node_or_null("Game") if ml is SceneTree else null
			if g != null:
				_voz = g.get("voz")
		if _voz == null or not is_instance_valid(_voz) or voz_id == "":
			return -1.0
		return float(_voz.call("boca_de", voz_id))

	## Direção (guinada, arfagem) do olho 'o' até o alvo, no espaço da cabeça.
	func _mirar(o: Node3D) -> Vector2:
		if olhar_alvo == null or not is_instance_valid(olhar_alvo) or cabeca == null:
			return Vector2.ZERO
		var local := cabeca.global_transform.affine_inverse() * olhar_alvo.global_position
		var d := (local - o.position).normalized()
		var guinada := atan2(-d.x, -d.z)
		var arfagem := asin(clampf(d.y, -1.0, 1.0))
		return Vector2(clampf(guinada, -0.4, 0.4), clampf(arfagem, -0.3, 0.3))

	func _process(delta: float) -> void:
		if not animar or not is_visible_in_tree():
			return
		_t += delta
		var amp := _amplitude_voz()
		var com_voz := amp >= 0.0
		var falando := com_voz or _falando
		# respiração (peito sobe e expande; cabeça acompanha de leve)
		var resp := sin(_t * TAU / 4.2) * 0.5 + 0.5
		for mi in corpo_mis:
			(mi as MeshInstance3D).set_instance_shader_parameter("respira", resp)
		# boca: amplitude da Voz; sem Voz, sílabas aleatórias (legado); calada, fechada
		if forcar_boca >= 0.0:
			_alvo_boca = forcar_boca
		elif com_voz:
			_alvo_boca = amp
		elif _falando:
			_prox_silaba -= delta
			if _prox_silaba <= 0.0:
				_prox_silaba = randf_range(0.07, 0.16)
				_alvo_boca = randf_range(0.15, 1.0) if randf() > 0.18 else 0.0
		else:
			_alvo_boca = 0.0
		# mandíbula com massa: mola criticamente amortecida (sem tremer quadro a quadro)
		# (em passos curtos: estável mesmo com quadros lentos)
		var w := 38.0
		var passos := maxi(1, ceili(delta * w / 0.5))
		var dt := delta / float(passos)
		for _p in passos:
			_vel_boca += (w * w * (_alvo_boca - _boca) - 2.0 * w * _vel_boca) * dt
			_boca = clampf(_boca + _vel_boca * dt, 0.0, 1.1)
		if not falando and _alvo_boca == 0.0 and _boca < 0.002:
			_boca = 0.0
			_vel_boca = 0.0
		var ang := _boca * MANDIBULA_MAX
		if mandibula:
			mandibula.rotation.x = -ang
		for mi in pele:
			(mi as MeshInstance3D).set_instance_shader_parameter("abre_boca", ang)
		# cabeça: balanço lento, respiração e acenos que acompanham a ênfase da fala
		_aceno = lerpf(_aceno, _boca if falando else 0.0, minf(1.0, delta * 4.0))
		if cabeca:
			var base: Transform3D = cabeca.get_meta("base", cabeca.transform)
			if not cabeca.has_meta("base"):
				cabeca.set_meta("base", base)
			var yaw := sin(_t * 0.37 + _semente) * 0.035 + sin(_t * 0.91 + _semente * 2.0) * 0.012
			var pitch := sin(_t * 0.29 + _semente * 0.5) * 0.02 + resp * 0.01
			var roll := sin(_t * 0.23 + _semente * 1.3) * 0.014
			if falando:
				pitch += _aceno * 0.03 + sin(_t * 2.3) * 0.008
				yaw += sin(_t * 1.3 + _semente) * 0.012
				roll += sin(_t * 0.8) * 0.006
			cabeca.transform = Transform3D(base.basis * Basis.from_euler(Vector3(pitch, yaw, roll)), base.origin + Vector3(0, resp * 0.0018, 0))
		# piscar: intervalo aleatório de 2 a 6 s, às vezes duas vezes seguidas;
		# fecha rápido e abre um pouco mais devagar
		_prox_piscar -= delta
		if _prox_piscar <= 0.0 and _piscar < 0.0:
			_piscar = 0.0
			_dur_piscar = randf_range(0.13, 0.2)
			if _piscar_de_novo:
				_piscar_de_novo = false
				_prox_piscar = randf_range(2.0, 6.0)
			elif randf() < 0.15:
				_piscar_de_novo = true
				_prox_piscar = randf_range(0.25, 0.4)
			else:
				_prox_piscar = randf_range(2.0, 6.0)
		var fecha := 0.0
		if _piscar >= 0.0:
			_piscar += delta / _dur_piscar
			var u := clampf(_piscar, 0.0, 1.0)
			fecha = smoothstep(0.0, 0.35, u) if u < 0.35 else 1.0 - smoothstep(0.45, 1.0, u)
			if _piscar >= 1.0:
				_piscar = -1.0
		if forcar_piscar >= 0.0:
			fecha = forcar_piscar
		# olhar: nos olhos de quem vê, com sacadas para o lado (menos ao falar)
		# e microssacadas
		_prox_sacada -= delta
		if _prox_sacada <= 0.0:
			if falando:
				_prox_sacada = randf_range(1.2, 3.2)
				_alvo_desvio = Vector2.ZERO if randf() < 0.75 else Vector2(randf_range(-0.12, 0.12), randf_range(-0.07, 0.03))
			else:
				_prox_sacada = randf_range(0.8, 2.6)
				_alvo_desvio = Vector2.ZERO if randf() < 0.55 else Vector2(randf_range(-0.22, 0.22), randf_range(-0.1, 0.05))
		_prox_micro -= delta
		if _prox_micro <= 0.0:
			_prox_micro = randf_range(0.25, 0.7)
			_micro = Vector2(randf_range(-0.012, 0.012), randf_range(-0.008, 0.008))
		_desvio = _desvio.lerp(_alvo_desvio + _micro, minf(1.0, delta * 28.0))
		var arf_media := 0.0
		var n := 0
		for o in olhos:
			if o:
				var m := _mirar(o as Node3D) + _desvio
				(o as Node3D).rotation = Vector3(m.y, m.x, 0)
				arf_media += m.y
				n += 1
		if n > 0:
			arf_media /= n
		if palpebras:
			# a pálpebra acompanha o olhar vertical e desce ao piscar
			palpebras.rotation.x = arf_media * 0.6 - fecha * PALPEBRA_FECHA


# =============================================================================
#  MATERIAIS
# =============================================================================
static func _shader(nome: String, codigo: String) -> Shader:
	var k := "sh_" + nome
	if not _mats.has(k):
		var s := Shader.new()
		s.code = codigo
		_mats[k] = s
	return _mats[k]


static func _sm(nome: String, codigo: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(nome, codigo)
	for p in params:
		m.set_shader_parameter(p, params[p])
	return m


static func _materiais(quem: String, papel: String) -> Dictionary:
	var chave := quem + "|" + papel
	if _mats.has(chave):
		return _mats[chave]
	var a: Dictionary = ASPECTO.get(quem, ASPECTO["piloto_homem"])
	var d := {}
	var rosto: Dictionary = ROSTO.get(quem, {})
	d["pele"] = _sm("pele", SH_PELE, {"albedo": a["pele"], "labio": a["labio"], "sardas": a["sardas"],
		"barba": float(rosto.get("barba", 0.0)), "idade": float(rosto.get("idade", 0.3)), "rubor": float(rosto.get("rubor", 1.0))})
	d["palp"] = d["pele"]
	d["cabelo"] = _sm("cabelo", SH_CABELO, {"raiz": a["cabelo_raiz"], "ponta": a["cabelo_ponta"], "luz": a["cabelo_luz"]})
	d["rabo"] = d["cabelo"]
	d["sobr"] = _sm("cabelo", SH_CABELO, {"raiz": a["sobr"], "ponta": a["sobr"] * 1.3, "luz": a["sobr"], "usa_g": false})
	d["cilios"] = _sm("cilios", SH_CILIOS, {"cor": Color(0.03, 0.025, 0.02)})
	d["globo"] = _sm("olho", SH_OLHO, {"iris": a["iris"], "iris2": a["iris2"], "esclera": rosto.get("esclera", Color(0.8, 0.72, 0.68))})
	d["cornea"] = _sm("cornea", SH_CORNEA, {})
	d["dentes"] = _sm("dentes", SH_DENTES, {})
	d["gengiva"] = _padrao(Color(0.5, 0.16, 0.16), 0.4, 0.0)
	d["lingua"] = _padrao(Color(0.48, 0.17, 0.18), 0.45, 0.0)
	d["elastico"] = _padrao(Color(0.03, 0.03, 0.035), 0.5, 0.0)
	var faixa := COR_ALA if papel == "ala" else COR_PROTAGONISTA
	d["traje"] = _sm("duro", SH_DURO, {"albedo": Color(0.12, 0.13, 0.15), "rugosidade": 0.82, "metal": 0.0, "trama": 1.0, "desgaste": 0.15})
	d["colete"] = _sm("duro", SH_DURO, {"albedo": Color(0.17, 0.18, 0.17), "rugosidade": 0.78, "metal": 0.0, "trama": 1.4, "desgaste": 0.2})
	d["placa"] = _sm("duro", SH_DURO, {"albedo": Color(0.42, 0.44, 0.47), "rugosidade": 0.55, "metal": 0.2, "trama": 0.0, "desgaste": 0.6})
	d["faixa"] = _sm("duro", SH_DURO, {"albedo": faixa, "rugosidade": 0.45, "metal": 0.0, "trama": 0.4, "desgaste": 0.1, "emissao": 0.25})
	d["luva"] = _sm("duro", SH_DURO, {"albedo": Color(0.03, 0.03, 0.032), "rugosidade": 0.5, "metal": 0.0, "trama": 0.3, "desgaste": 0.25})
	d["bota"] = _sm("duro", SH_DURO, {"albedo": Color(0.05, 0.045, 0.04), "rugosidade": 0.55, "metal": 0.0, "trama": 0.2, "desgaste": 0.35})
	d["metal"] = _sm("duro", SH_DURO, {"albedo": Color(0.62, 0.62, 0.64), "rugosidade": 0.28, "metal": 1.0, "trama": 0.0, "desgaste": 0.3})
	d["emblema"] = _sm("duro", SH_DURO, {"albedo": Color(0.82, 0.84, 0.88), "rugosidade": 0.22, "metal": 1.0, "trama": 0.0, "desgaste": 0.2})
	d["casco"] = _sm("duro", SH_DURO, {"albedo": Color(0.86, 0.9, 0.93), "rugosidade": 0.25, "metal": 0.0, "trama": 0.0, "desgaste": 0.35, "verniz": 0.8})
	d["borracha"] = _sm("duro", SH_DURO, {"albedo": Color(0.04, 0.04, 0.045), "rugosidade": 0.7, "metal": 0.0, "trama": 0.6, "desgaste": 0.0})
	d["viseira"] = _sm("duro", SH_DURO, {"albedo": Color(0.95, 0.55, 0.12), "rugosidade": 0.06, "metal": 1.0, "trama": 0.0, "desgaste": 0.0})
	# Vega (farda), Lira (jaqueta e fone), Imperadores (armadura, manto, coroa)
	d["farda"] = _sm("duro", SH_DURO, {"albedo": Color(0.035, 0.05, 0.1), "rugosidade": 0.7, "metal": 0.0, "trama": 0.8, "desgaste": 0.2})
	d["ouro"] = _sm("duro", SH_DURO, {"albedo": Color(0.95, 0.72, 0.32), "rugosidade": 0.28, "metal": 1.0, "trama": 0.0, "desgaste": 0.3})
	d["fita"] = _sm("duro", SH_DURO, {"albedo": Color(0.7, 0.1, 0.1), "rugosidade": 0.5, "metal": 0.0, "trama": 0.6, "desgaste": 0.0, "listras": 1.0})
	d["insignia"] = _sm("duro", SH_DURO, {"albedo": Color(0.85, 0.86, 0.9), "rugosidade": 0.22, "metal": 1.0, "trama": 0.0, "desgaste": 0.2})
	d["camisa"] = _sm("duro", SH_DURO, {"albedo": Color(0.16, 0.16, 0.17), "rugosidade": 0.85, "metal": 0.0, "trama": 1.2, "desgaste": 0.0})
	d["jaqueta"] = _sm("duro", SH_DURO, {"albedo": Color(0.2, 0.23, 0.16), "rugosidade": 0.8, "metal": 0.0, "trama": 1.4, "desgaste": 0.3})
	d["acessorio"] = _sm("duro", SH_DURO, {"albedo": Color(0.06, 0.065, 0.07), "rugosidade": 0.4, "metal": 0.2, "trama": 0.0, "desgaste": 0.4})
	d["armadura"] = _sm("duro", SH_DURO, {"albedo": Color(0.3, 0.2, 0.12), "rugosidade": 0.35, "metal": 0.9, "trama": 0.0, "desgaste": 0.6})
	d["manto"] = _sm("duro", SH_DURO, {"albedo": Color(0.32, 0.03, 0.05), "rugosidade": 0.9, "metal": 0.0, "trama": 0.5, "desgaste": 0.25})
	d["joia"] = _sm("duro", SH_DURO, {"albedo": Color(0.9, 0.08, 0.06), "rugosidade": 0.08, "metal": 0.0, "trama": 0.0, "desgaste": 0.0, "emissao": 1.5})
	_mats[chave] = d
	return d


static func _padrao(cor: Color, rug: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.roughness = rug
	m.metallic = metal
	return m


# =============================================================================
#  SHADERS
# =============================================================================
## Dentes: esmalte claro, separação entre os dentes ao longo da arcada,
## escurecendo para o fundo da boca e nas dobras (oclusão do vértice): com a
## boca aberta não aparecem como uma placa da cor da pele.
const SH_DENTES := """
shader_type spatial;
render_mode cull_back;
uniform vec4 cor : source_color = vec4(0.88, 0.86, 0.8, 1.0);
instance uniform vec3 origem = vec3(0.0);
varying vec3 p;
varying float ao;
void vertex() {
	p = (VERTEX - origem) * 100.0;  // centímetros; rosto para -Z
	ao = COLOR.r;
}
void fragment() {
	vec3 c = cor.rgb;
	// arcada: ângulo em torno de um centro atrás dos dentes; um vão a cada dente
	float k = atan(p.x, -(p.z + 5.6)) * 6.2;
	float d = abs(fract(k) - 0.5);
	c *= 1.0 - smoothstep(0.36, 0.5, d) * 0.6;
	// para o fundo da boca, escuro
	c *= mix(1.0, 0.18, smoothstep(-9.35, -7.7, p.z));
	c *= mix(1.0, ao, 0.75);
	ALBEDO = c;
	ROUGHNESS = 0.28;
	SPECULAR = 0.55;
}
"""


## Pele: difusa com espalhamento subsuperficial (SSS de pele do Godot), tom
## irregular em várias escalas, zonas do rosto (bochechas, nariz e orelhas
## mais vermelhos, testa mais amarelada, olheiras, sombra de barba), poros na
## rugosidade/normal, zona T mais oleosa, lábios pela máscara (COLOR.b),
## oclusão (COLOR.r) e deformação da mandíbula (peso em COLOR.a). As zonas
## usam a posição em relação à origem da cabeça (instance uniform "origem").
const SH_PELE := """
shader_type spatial;
render_mode cull_back, sss_mode_skin;
uniform vec4 albedo : source_color = vec4(0.8, 0.62, 0.5, 1.0);
uniform vec4 labio : source_color = vec4(0.7, 0.4, 0.37, 1.0);
uniform float sardas = 0.0;
uniform float barba = 0.0;
uniform float idade = 0.3;
uniform float rubor = 1.0;
instance uniform float abre_boca = 0.0;
instance uniform vec3 dobradica = vec3(0.0, -0.006, -0.006);
instance uniform vec3 origem = vec3(0.0);
varying vec3 p_obj;
varying vec3 p_rep;
varying vec3 n_rep;
varying vec4 cor;

float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float ruido(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float mancha(vec2 d, float r) { return exp(-dot(d, d) / (r * r)); }

void vertex() {
	cor = COLOR;
	// posição e normal de repouso (boca fechada): a cavidade da boca não muda de lugar
	p_rep = (VERTEX - origem) * 100.0;
	n_rep = NORMAL;
	float a = -abre_boca * COLOR.a;
	if (abs(a) > 0.0001) {
		// a boca abre em elipse: inteira no meio, quase nada nas comissuras.
		// Sem isso o lábio de baixo desce reto até o canto e os triângulos
		// que ligam os cantos esticam em faixas de pele.
		float esc = clamp((origem.y - dobradica.y) / 0.006, 0.7, 1.4);
		vec3 pc = p_rep / esc;
		float lx = clamp(abs(pc.x) / 2.75, 0.0, 1.0);
		float lente = 0.1 + 0.9 * sqrt(1.0 - lx * lx);
		float banda = smoothstep(-8.6, -6.2, pc.y) * smoothstep(-6.5, -8.8, pc.z);
		a *= mix(1.0, lente, banda);
		vec3 q = VERTEX - dobradica;
		float c = cos(a), s = sin(a);
		VERTEX = dobradica + vec3(q.x, q.y * c - q.z * s, q.y * s + q.z * c);
		vec3 n = NORMAL;
		NORMAL = vec3(n.x, n.y * c - n.z * s, n.y * s + n.z * c);
	}
	p_obj = VERTEX - origem;
}

void fragment() {
	// boca aberta: no modelo os lábios se tocam, e os triângulos que ligam o de
	// cima ao de baixo esticam até virar uma placa de pele na abertura. Mede-se
	// o quanto cada triângulo esticou (posição atual / de repouso): na frente
	// da boca os esticados somem (aparecem a cavidade, os dentes e a língua);
	// nos cantos, mais para dentro, viram parede escura da cavidade.
	float esticado = 0.0;
	if (abre_boca > 0.002) {
		float ex = length(dFdx(p_obj)) * 100.0 / max(length(dFdx(p_rep)), 1e-5);
		float ey = length(dFdy(p_obj)) * 100.0 / max(length(dFdy(p_rep)), 1e-5);
		float zona = (1.0 - smoothstep(2.4, 2.95, abs(p_rep.x))) * smoothstep(-6.2, -5.4, p_rep.y) * smoothstep(-3.1, -3.6, p_rep.y);
		esticado = smoothstep(1.6, 2.4, max(ex, ey)) * zona;
		if (esticado > 0.5 && p_rep.z < -9.75) {
			discard;
		}
	}
	vec3 p = p_obj * 100.0;  // centímetros; origem entre os ouvidos, rosto para -Z
	float v1 = ruido(p * 0.35);
	float v2 = ruido(p * 1.3 + 7.0);
	float v3 = ruido(p * 0.11 + 3.0);
	float v4 = ruido(p * 3.1 + 11.0);
	vec3 c = albedo.rgb;
	float frente = smoothstep(-3.0, -7.0, p.z);
	// tom irregular: manchas largas (amarelo/rosado) e variação fina
	c *= mix(vec3(1.0), vec3(1.05, 0.93, 0.88), smoothstep(0.3, 0.8, v3) * 0.7);
	c *= 0.95 + 0.1 * v1;
	c *= 0.985 + 0.03 * v4;
	// zonas avermelhadas: maçãs do rosto, nariz, orelhas, queixo
	float verm = mancha(vec2(abs(p.x) - 3.9, p.y + 1.4), 2.4) * frente;
	verm += mancha(vec2(p.x, p.y + 1.6), 1.5) * smoothstep(-8.5, -11.0, p.z) * 1.1;
	verm += smoothstep(6.6, 7.6, abs(p.x)) * 0.8;
	verm += mancha(vec2(p.x * 0.8, p.y + 8.2), 2.0) * frente * 0.45;
	c *= mix(vec3(1.0), vec3(1.08, 0.82, 0.8), clamp(verm * rubor, 0.0, 1.3) * 0.55);
	// testa e têmporas: um pouco mais amareladas
	c *= mix(vec3(1.0), vec3(1.03, 1.0, 0.9), smoothstep(3.5, 7.5, p.y) * 0.6);
	// olheiras: violáceas e mais escuras sob os olhos (crescem com a idade)
	float olh = mancha(vec2(abs(p.x) - 3.0, (p.y - 0.5) * 1.7), 1.3) * frente;
	c *= mix(vec3(1.0), vec3(0.84, 0.76, 0.82), olh * (0.35 + 0.5 * idade));
	// sardas no nariz e maçãs do rosto
	if (sardas > 0.0) {
		float zona = smoothstep(7.0, 2.0, length(vec2(abs(p.x) * 0.7, p.y + 0.6)));
		float pinta = smoothstep(0.78, 0.86, ruido(p * 2.6 + 3.0));
		c *= 1.0 - zona * pinta * sardas * 0.35 * vec3(0.7, 0.9, 1.0);
	}
	// manchas de idade, discretas
	c *= 1.0 - idade * 0.12 * smoothstep(0.72, 0.82, ruido(p * 0.9 + 21.0)) * vec3(0.5, 0.7, 0.9);
	// lábios (máscara em COLOR.b)
	float lb = smoothstep(0.2, 0.7, cor.b);
	// sombra de barba: buço, queixo e mandíbula (não nos lábios)
	float zb = smoothstep(-2.6, -3.4, p.y) * smoothstep(-13.0, -11.0, p.y) * smoothstep(-1.0, -5.5, p.z);
	zb *= 1.0 - smoothstep(3.6, 5.5, abs(p.x) - max(0.0, -p.y - 6.0) * 0.6);
	zb *= 1.0 - mancha(vec2(abs(p.x) - 3.6, p.y + 2.2), 1.6);
	float fio = smoothstep(0.35, 0.8, ruido(p * 7.0 + 5.0));
	c = mix(c, c * vec3(0.66, 0.68, 0.7), clamp(zb * barba * (0.55 + 0.45 * fio), 0.0, 1.0) * (1.0 - lb));
	c = mix(c, labio.rgb * (0.92 + 0.1 * v2), lb);
	// dentro da boca: escuro (as paredes da cavidade só aparecem com a boca aberta)
	float boca = (1.0 - smoothstep(2.0, 2.9, abs(p.x))) * smoothstep(-6.4, -5.6, p.y) * smoothstep(-3.0, -3.8, p.y);
	boca *= smoothstep(-10.2, -9.3, p.z) * smoothstep(0.5, 0.2, cor.r);
	c *= 1.0 - boca * 0.8;
	// cavidade da boca (céu, assoalho e laterais, atrás dos lábios): escura e
	// avermelhada — com a boca aberta não aparece "pele" lá dentro
	float cav = (1.0 - smoothstep(2.1, 2.9, abs(p_rep.x))) * smoothstep(-5.95, -5.45, p_rep.y) * smoothstep(-3.45, -3.95, p_rep.y);
	// perto dos lábios só as faces internas (normal para cima/baixo/dentro);
	// no fundo (garganta, de frente para a câmera) tudo é cavidade
	cav *= smoothstep(-10.05, -9.4, p_rep.z) * max(smoothstep(-0.65, -0.3, n_rep.z), smoothstep(-9.0, -8.2, p_rep.z));
	// a face interna dos lábios fica vermelha e úmida; mais para dentro, escuro
	float fundo = smoothstep(-9.5, -8.3, p_rep.z);
	vec3 interior = mix(labio.rgb * vec3(0.62, 0.42, 0.42), vec3(0.09, 0.025, 0.025), fundo);
	// o que ainda estica nos cantos é a dobra da comissura, na sombra: escura,
	// não uma faixa de lábio rosado
	interior = mix(interior, mix(labio.rgb * vec3(0.3, 0.16, 0.16), vec3(0.05, 0.015, 0.015), 0.55), esticado);
	cav = max(cav, esticado);
	c = mix(c, interior, cav);
	ALBEDO = c;
	AO = mix(1.0, cor.r, 0.7) * (1.0 - cav * 0.7);
	AO_LIGHT_AFFECT = 0.25;
	float poro = ruido(p * 9.0);
	// zona T (testa, nariz, queixo) mais oleosa; bochechas mais secas
	float zona_t = max(smoothstep(1.8, 0.0, abs(p.x)) * smoothstep(-9.0, 7.0, p.y), smoothstep(3.0, 7.0, p.y) * smoothstep(5.0, 2.0, abs(p.x)));
	float rug = 0.52 - 0.12 * zona_t * frente + 0.16 * (v2 - 0.5) + 0.12 * (poro - 0.5) + 0.08 * idade;
	ROUGHNESS = clamp(mix(rug, 0.32, lb), 0.28, 0.85);
	SPECULAR = 0.42;
	// microrrelevo dos poros na normal (mais fortes no nariz e bochechas)
	float e = 0.35;
	float px = ruido((p + vec3(e, 0, 0)) * 9.0) - poro;
	float py = ruido((p + vec3(0, e, 0)) * 9.0) - poro;
	float forca = 0.45 + 0.35 * verm;
	NORMAL_MAP = normalize(vec3(-px * forca, -py * forca, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.35;
	SSS_STRENGTH = 0.55 * (1.0 - cav * 0.8);
	// pelinhos finos: um brilho rasante suave na silhueta
	RIM = 0.18;
	RIM_TINT = 0.6;
}
"""

## Cabelo: Kajiya-Kay com tangente gravada (COLOR.b = ângulo do fio),
## raiz -> ponta (COLOR.g) e mechas claras/luzes (COLOR.a).
const SH_CABELO := """
shader_type spatial;
render_mode cull_back;
uniform vec4 raiz : source_color = vec4(0.3, 0.2, 0.1, 1.0);
uniform vec4 ponta : source_color = vec4(0.8, 0.6, 0.35, 1.0);
uniform vec4 luz : source_color = vec4(0.9, 0.75, 0.5, 1.0);
uniform bool usa_g = true;
varying vec3 tang;
varying vec4 cor;
varying vec3 p_obj;

void vertex() {
	cor = COLOR;
	p_obj = VERTEX;
	vec3 n = normalize(NORMAL);
	vec3 b1 = cross(vec3(0.0, 1.0, 0.0), n);
	if (length(b1) < 0.15) { b1 = cross(vec3(1.0, 0.0, 0.0), n); }
	b1 = normalize(b1);
	vec3 b2 = cross(n, b1);
	float a = COLOR.b * PI;
	vec3 t = cos(a) * b1 + sin(a) * b2;
	tang = normalize((MODELVIEW_MATRIX * vec4(t, 0.0)).xyz);
}

float h(float x) { return fract(sin(x * 91.7) * 43758.5); }

void fragment() {
	float g = usa_g ? cor.g : 0.5;
	vec3 c = mix(raiz.rgb, ponta.rgb, smoothstep(0.0, 0.85, g));
	// mechas claras: mais fortes em direção às pontas (balayage)
	float hl = step(0.9, cor.a) * smoothstep(0.1, 0.8, g);
	c = mix(c, luz.rgb, hl);
	// variação suave por tufo (sem pontilhado)
	c *= 0.9 + 0.16 * cor.a;
	ALBEDO = c;
	AO = mix(1.0, cor.r, 0.55);
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
}

void light() {
	vec3 T = normalize(tang);
	vec3 H = normalize(LIGHT + VIEW);
	float nl = dot(NORMAL, LIGHT);
	float dif = clamp(nl * 0.6 + 0.4, 0.0, 1.0);
	DIFFUSE_LIGHT += ALBEDO * dif * ATTENUATION * LIGHT_COLOR / PI;
	// dois lóbulos deslocados (branco e colorido)
	float th1 = dot(normalize(T + NORMAL * 0.12), H);
	float th2 = dot(normalize(T - NORMAL * 0.18), H);
	float s1 = pow(sqrt(max(1.0 - th1 * th1, 0.0)), 80.0) * 0.22;
	float s2 = pow(sqrt(max(1.0 - th2 * th2, 0.0)), 20.0) * 0.18;
	float vis = smoothstep(-0.1, 0.3, nl);
	SPECULAR_LIGHT += (vec3(s1) + ALBEDO * s2 * 2.0) * vis * ATTENUATION * LIGHT_COLOR / PI;
}
"""

## Cílios: cartões com fios desenhados (COLOR.r = u ao longo da margem,
## COLOR.g = v da raiz à ponta), recorte alfa.
const SH_CILIOS := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 cor : source_color = vec4(0.03, 0.025, 0.02, 1.0);
varying vec4 vc;
void vertex() { vc = COLOR; }
void fragment() {
	float u = vc.r * 70.0;
	float v = vc.g;
	float dobra = u + v * v * 1.6 * sin(floor(u) * 1.7);
	float fio = abs(fract(dobra) - 0.5);
	float larg = mix(0.3, 0.05, v);
	float a = smoothstep(larg, larg * 0.4, fio) * smoothstep(1.0, 0.75, v + 0.15 * fract(sin(floor(u) * 12.9) * 4375.0));
	ALBEDO = cor.rgb;
	ROUGHNESS = 0.6;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
}
"""

## Olho (globo): projeção pela direção do olhar (eixo -Z do olho, no espaço
## do olho com centro na instance uniform "centro"). Esclera levemente rosada
## com vasinhos e cantos avermelhados, íris com fibras radiais, colarete,
## criptas e anel do limbo, pupila escura, sombra da pálpebra superior em
## cima e oclusão nos cantos. A córnea (SH_CORNEA) dá o reflexo por cima.
const SH_OLHO := """
shader_type spatial;
render_mode cull_back;
uniform vec4 iris : source_color = vec4(0.35, 0.45, 0.55, 1.0);
uniform vec4 iris2 : source_color = vec4(0.55, 0.6, 0.62, 1.0);
uniform vec4 esclera : source_color = vec4(0.8, 0.72, 0.68, 1.0);
uniform float pupila = 1.0;
instance uniform vec3 centro = vec3(0.0);
varying vec3 p_olho;
void vertex() { p_olho = (VERTEX - centro) * 1000.0; }  // milímetros
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float r1(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(h(vec2(i, 0.0)), h(vec2(i + 1.0, 0.0)), f); }
float r2(vec2 x) {
	vec2 i = floor(x); vec2 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec3 p = p_olho;
	vec3 d = normalize(p);
	float r = length(p.xy);                      // distância ao eixo do olhar
	float frente = smoothstep(-5.0, -8.0, p.z);  // hemisfério da frente
	float ang = atan(p.y, p.x);
	const float LIMBO = 5.75;
	float rp = 1.85 * pupila;
	// --- esclera: branco-rosada, mais vermelha nos cantos, com vasinhos
	vec3 esc = esclera.rgb;
	float canto = smoothstep(5.0, 11.0, abs(p.x)) * (0.6 + 0.4 * frente);
	esc = mix(esc, vec3(0.78, 0.46, 0.42), canto * 0.55);
	float veia = smoothstep(0.93, 0.985, r2(vec2(ang * 9.0, r * 0.35)) * (0.6 + 0.4 * r2(vec2(ang * 31.0, r * 1.4))));
	esc = mix(esc, vec3(0.6, 0.12, 0.1), veia * smoothstep(6.5, 10.5, r) * 0.55);
	// --- íris: fibras radiais (ruído esticado no ângulo), colarete e criptas
	float rn = clamp((r - rp) / (LIMBO - rp), 0.0, 1.0);
	float fibras = r2(vec2(ang * 38.0, r * 1.2)) * 0.6 + r1(ang * 95.0 + r * 0.7) * 0.4;
	float criptas = smoothstep(0.62, 0.8, r2(vec2(ang * 11.0, r * 1.9) + 4.0)) * smoothstep(0.15, 0.4, rn) * smoothstep(0.85, 0.6, rn);
	vec3 ci = mix(iris2.rgb, iris.rgb, smoothstep(0.15, 0.75, rn));
	ci *= 0.62 + 0.62 * fibras;
	float colarete = exp(-pow((rn - 0.3 - 0.04 * sin(ang * 14.0)) / 0.07, 2.0));
	ci = mix(ci, iris2.rgb * 1.35, colarete * 0.45);
	ci *= 1.0 - criptas * 0.4;
	ci = mix(ci, iris.rgb * 0.22, smoothstep(0.78, 1.0, rn));          // anel do limbo
	ci = mix(ci, ci * 0.55, smoothstep(0.12, 0.0, rn));                  // borda da pupila
	float na_iris = (1.0 - smoothstep(LIMBO - 0.35, LIMBO + 0.25, r)) * frente;
	vec3 c = mix(esc, ci, na_iris);
	float pup = (1.0 - smoothstep(rp - 0.12, rp + 0.08, r)) * frente;
	c = mix(c, vec3(0.004, 0.004, 0.005), pup);
	// --- sombra da pálpebra superior (e dos cílios) e oclusão dos cantos
	float palp = smoothstep(1.2, 5.2, p.y);
	float ocl = (1.0 - 0.6 * palp) * (1.0 - 0.45 * smoothstep(6.5, 11.0, abs(p.x))) * (1.0 - 0.25 * smoothstep(-2.5, -6.0, p.y));
	ALBEDO = c * ocl;
	AO = ocl;
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = mix(0.22, 0.45, na_iris);
	SPECULAR = 0.45;
	SSS_STRENGTH = 0.25 * (1.0 - na_iris);
}
"""

## Córnea: lente transparente que só soma luz (reflexo especular da luz
## principal, um "catchlight" fixo de softbox no alto, à esquerda de quem vê, e
## um leve Fresnel nas bordas). Não escreve profundidade: a íris fica por baixo.
const SH_CORNEA := """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 caixa_luz = vec3(-0.42, 0.5, 0.76);
uniform float brilho = 2.2;
instance uniform vec3 centro = vec3(0.0);
void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	vec3 r = reflect(-v, n);
	vec3 l = normalize(caixa_luz);
	float k = dot(r, l);
	// softbox: um retângulo arredondado de luz refletido na córnea
	vec3 lx = normalize(cross(vec3(0.0, 1.0, 0.0), l));
	vec3 ly = cross(l, lx);
	vec2 q = vec2(dot(r, lx), dot(r, ly)) / max(k, 0.001);
	float caixa = (1.0 - smoothstep(0.08, 0.13, abs(q.x))) * (1.0 - smoothstep(0.1, 0.16, abs(q.y))) * step(0.0, k);
	// segunda luz, menor e mais fraca, embaixo do outro lado
	float ponto = smoothstep(0.9965, 0.9993, dot(r, normalize(vec3(0.55, -0.25, 0.8))));
	float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 4.0);
	vec3 c = vec3(1.0, 0.98, 0.95) * caixa * brilho + vec3(0.8, 0.9, 1.0) * ponto * 0.5 + vec3(0.06, 0.07, 0.08) * fres;
	ALBEDO = c;
}
"""

## Superfícies do traje/capacete: albedo + oclusão (COLOR.r), bordas gastas
## pela convexidade (COLOR.g), trama de tecido opcional, verniz (casco) e
## respiração (instance uniform "respira": o peito infla de leve).
const SH_DURO := """
shader_type spatial;
uniform vec4 albedo : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float rugosidade = 0.5;
uniform float metal = 0.0;
uniform float trama = 0.0;
uniform float desgaste = 0.2;
uniform float verniz = 0.0;
uniform float emissao = 0.0;
uniform float listras = 0.0;
instance uniform float respira = 0.0;
instance uniform vec2 peito_y = vec2(-0.45, -0.18);
varying vec4 cor;
varying vec3 p_obj;
void vertex() {
	cor = COLOR;
	float m = smoothstep(peito_y.x, mix(peito_y.x, peito_y.y, 0.5), VERTEX.y) * smoothstep(peito_y.y + 0.08, peito_y.y - 0.02, VERTEX.y);
	VERTEX += NORMAL * respira * 0.0035 * m;
	VERTEX.y += respira * 0.002 * smoothstep(peito_y.x, peito_y.y, VERTEX.y);
	p_obj = VERTEX;
}
float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
void fragment() {
	vec3 c = albedo.rgb;
	if (listras > 0.0) {
		// barra de condecorações: faixas coloridas
		float f = fract(p_obj.x * 180.0);
		int i = int(floor(p_obj.x * 180.0 + 100.0)) % 4;
		vec3 pal[4] = vec3[](vec3(0.7, 0.08, 0.08), vec3(0.08, 0.2, 0.6), vec3(0.85, 0.65, 0.15), vec3(0.1, 0.45, 0.2));
		c = mix(pal[i], vec3(0.9), step(0.82, f) * 0.6);
	}
	float conv = cor.g;
	// bordas vivas mais claras (gasto), cavidades mais escuras
	c *= 1.0 + desgaste * smoothstep(0.55, 0.85, conv) * 0.8;
	c *= 0.9 + 0.1 * h3(floor(p_obj * 300.0));
	float rug = rugosidade;
	if (trama > 0.0) {
		vec2 uv = vec2(p_obj.x + p_obj.z, p_obj.y) * 900.0;
		float w = sin(uv.x) * sin(uv.y);
		c *= 1.0 + trama * 0.05 * w;
		NORMAL_MAP = normalize(vec3(cos(uv.x) * sin(uv.y) * 0.3 * trama, sin(uv.x) * cos(uv.y) * 0.3 * trama, 1.0)) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = 0.25;
	}
	ALBEDO = c;
	METALLIC = metal;
	ROUGHNESS = clamp(rug - 0.15 * smoothstep(0.6, 0.9, conv) * desgaste, 0.03, 1.0);
	AO = mix(1.0, cor.r, 0.9);
	AO_LIGHT_AFFECT = 0.3;
	CLEARCOAT = verniz;
	CLEARCOAT_ROUGHNESS = 0.08;
	EMISSION = c * emissao;
}
"""


# =============================================================================
#  PRISÕES (bolha / gaiola / cápsula) com os povos dentro
# =============================================================================
## Peças em modelos3d/personagens_povos.glb (personagens_povos.py):
##   "<povo>-<pose>_corpo__<material>"  ocupantes, pés em y = 0, de frente para -Z
##   "prisao-<tema>_<peça>__<material>" estruturas, em metros, centradas na prisão
## Cada prisão completa fica em ~30 mil triângulos (3 ocupantes de 5–6,5 mil +
## estrutura + vidro + corrente), sem sombras. Origem no centro (colisor 2.8).
const GLB_POVOS := "personagens_povos.glb"

## Temas tratados aqui. Os outros ficam com quem já os trata: "cristal"
## (modelos_cristalis.gd), "vulcao" (modelos_ignea.gd) e o resto com a
## cápsula procedural de Modelos.capsula.
## ocupantes: [pose, x, z, rumo em Y (graus; 180 = de frente para o jogador)].
## O da pose "mao" fica encostado na parede (vidro/grades) com a mão nela.
const PRISOES := {
	"oceano": {"povo": "nerideo", "piso": -1.62,
		"ocupantes": [["mao", 0.05, 1.55, 182.0], ["agachado", 1.12, -0.2, 214.0], ["em_pe", -1.0, -0.38, 158.0]]},
	"selva": {"povo": "verdano", "piso": -2.33,
		"ocupantes": [["mao", 0.05, 1.5, 182.0], ["agachado", 1.15, -0.25, 214.0], ["em_pe", -1.08, -0.4, 158.0]]},
	"cidade": {"povo": "operario", "piso": -2.15,
		"ocupantes": [["mao", 0.05, 1.45, 182.0], ["agachado", 1.12, -0.25, 214.0], ["em_pe", -1.05, -0.4, 158.0]]},
}
## Escala dos presos: um pouco maiores que o natural, para lerem bem de longe.
const ESC_PRESO := 1.3


static func prisao(tema: String) -> Node3D:
	if not PRISOES.has(tema):
		return null
	var idx := _indice_povos()
	var cfg: Dictionary = PRISOES[tema]
	if not idx.has(str(cfg["povo"]) + "-em_pe"):
		return null
	var m := _mats_povos()
	var r := Node3D.new()
	r.name = "Prisao_" + tema
	var corpo := r
	match tema:
		"oceano":
			# bolha de vidro ancorada: piso, cintas, corrente até a âncora
			_parte(r, _malha("bolha"), Modelos.vidro(Color(0.5, 0.85, 1.0), 0.15), Vector3.ZERO)
			_parte(r, _malha("cinta"), m["aro"], Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 2.52)
			_parte(r, _malha("cinta"), m["aro"], Vector3.ZERO, Vector3(90, 45, 0), Vector3.ONE * 2.52)
			_parte(r, _malha("cinta"), m["aro"], Vector3.ZERO, Vector3(90, -45, 0), Vector3.ONE * 2.52)
			_parte(r, _malha("piso"), m["aro"], Vector3(0, float(cfg["piso"]) - 0.06, 0), Vector3.ZERO, Vector3(1.9, 0.12, 1.9))
			_parte(r, _malha("piso"), m["aro"], Vector3(0, -2.5, 0), Vector3.ZERO, Vector3(0.42, 0.3, 0.42))
			_corrente(r, Vector3(0, -2.62, 0), Vector3(0, -8.95, 0), m["corrente"])
			_por(r, idx, "prisao-oceano_ancora", m, Vector3(0, -11.0, 0), 35.0)
		"selva":
			# jaula pendurada no gancho; balança de leve em torno do ponto de apoio
			_corrente(r, Vector3(0.14, 4.34, 0), Vector3(0.14, 23.0, 0), m["corrente"])
			var apoio := Modelos.pivo(r, Vector3(0.14, 4.34, 0))
			corpo = Modelos.pivo(apoio, -apoio.position)
			_por(corpo, idx, "prisao-selva_jaula", m)
			var tw := apoio.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(apoio, "rotation:z", deg_to_rad(2.2), 1.7).from(deg_to_rad(-2.2))
			tw.tween_property(apoio, "rotation:z", deg_to_rad(-2.2), 1.7)
		"cidade":
			# cápsula de contenção de Ferrum: tubo de vidro entre as tampas, cabo para cima
			_por(r, idx, "prisao-cidade_capsula", m)
			_parte(r, _malha("tubo"), Modelos.vidro(Color(0.45, 0.95, 0.75), 0.12), Vector3.ZERO)
			_parte(r, _malha("cabo"), m["cabo_grosso"], Vector3(0, 14.0, 0), Vector3.ZERO, Vector3(1.0, 20.2, 1.0))
			for y in [5.2, 9.0, 13.5]:
				_parte(r, _malha("piso"), m["cabo_grosso"], Vector3(0, y, 0), Vector3.ZERO, Vector3(0.36, 0.22, 0.36))
	# os presos
	var povo := str(cfg["povo"])
	var suf: String = {"nerideo": "_n", "verdano": "_v"}.get(povo, "")
	for o in cfg["ocupantes"]:
		var n := _por(corpo, idx, povo + "-" + str(o[0]), m, Vector3(o[1], cfg["piso"], o[2]), o[3], suf)
		n.scale = Vector3.ONE * ESC_PRESO
		n.name = "preso_" + str(o[0])
	# farol de socorro girando (o mesmo sinal das prisões antigas)
	var alt_farol := {"oceano": 2.85, "selva": 2.95, "cidade": 4.2}
	var giro := Modelos.pivo(corpo, Vector3(0, alt_farol[tema], 0))
	var farol := Modelos.brilho(Color(0.3, 1.0, 0.5), 6.0)
	_parte(giro, Modelos.esfera(10), farol, Vector3(0.45, 0, 0), Vector3.ZERO, Vector3.ONE * 0.4)
	_parte(giro, Modelos.esfera(10), farol, Vector3(-0.45, 0, 0), Vector3.ZERO, Vector3.ONE * 0.26)
	var tg := giro.create_tween().set_loops()
	tg.tween_property(giro, "rotation:y", TAU, 1.2).from(0.0)
	return r


## Índice das peças do .glb: "nerideo-em_pe" -> [[malha, xf, material], ...]
static func _indice_povos() -> Dictionary:
	var k := "idx|" + GLB_POVOS
	if _pecas_cache.has(k):
		return _pecas_cache[k]
	var idx := {}
	for p in _pecas(GLB_POVOS):
		var nome: String = p["nome"]
		var chave := nome.get_slice("__", 0).trim_suffix("_corpo")
		if not idx.has(chave):
			idx[chave] = []
		idx[chave].append([p["malha"], p["xf"], nome.get_slice("__", 1)])
	_pecas_cache[k] = idx
	return idx


## Instancia um grupo de peças (sem sombra) num nó próprio.
static func _por(pai: Node3D, idx: Dictionary, chave: String, m: Dictionary, pos := Vector3.ZERO, rumo := 0.0, suf := "") -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = rumo
	pai.add_child(n)
	for item in idx.get(chave, []):
		var mi := MeshInstance3D.new()
		mi.mesh = item[0]
		mi.transform = item[1]
		mi.material_override = m.get(str(item[2]) + suf, m.get(item[2], m["ferro"]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	return n


static func _parte(pai: Node3D, malha: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, esc := Vector3.ONE) -> MeshInstance3D:
	var mi := Modelos.parte(pai, malha, mat, pos, rot, esc)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Malhas simples das prisões (criadas uma vez e compartilhadas).
static func _malha(nome: String) -> Mesh:
	var k := "malha|" + nome
	if _mats.has(k):
		return _mats[k]
	var mm: Mesh
	match nome:
		"bolha":
			var e := SphereMesh.new()
			e.radius = 2.5
			e.height = 5.0
			e.radial_segments = 28
			e.rings = 14
			mm = e
		"cinta":
			var t := TorusMesh.new()
			t.inner_radius = 0.975
			t.outer_radius = 1.0
			t.rings = 40
			t.ring_segments = 4
			mm = t
		"piso":
			var c := CylinderMesh.new()
			c.top_radius = 1.0
			c.bottom_radius = 1.0
			c.height = 1.0
			c.radial_segments = 24
			c.rings = 1
			mm = c
		"tubo":
			var c := CylinderMesh.new()
			c.top_radius = 2.12
			c.bottom_radius = 2.12
			c.height = 4.34
			c.radial_segments = 28
			c.rings = 1
			c.cap_top = false
			c.cap_bottom = false
			mm = c
		"cabo":
			var c := CylinderMesh.new()
			c.top_radius = 0.13
			c.bottom_radius = 0.13
			c.height = 1.0
			c.radial_segments = 8
			c.rings = 1
			c.cap_top = false
			c.cap_bottom = false
			mm = c
		"elo":
			# elo de corrente facetado (seção quadrada), alongado no MultiMesh
			var t := TorusMesh.new()
			t.inner_radius = 0.13
			t.outer_radius = 0.2
			t.rings = 8
			t.ring_segments = 4
			mm = t
	_mats[k] = mm
	return mm


## Corrente vertical de elos alternados num só MultiMesh.
static func _corrente(pai: Node3D, de: Vector3, ate: Vector3, mat: Material) -> MultiMeshInstance3D:
	var passo := 0.42
	var n := maxi(1, int(de.distance_to(ate) / passo))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _malha("elo")
	mm.instance_count = n
	var deitado := Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(1.0, 1.0, 1.6))
	for i in n:
		var b := Basis(Vector3.UP, PI * 0.5 * (i % 2)) * deitado
		mm.set_instance_transform(i, Transform3D(b, de.lerp(ate, (i + 0.5) / float(n))))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	return mi


## Materiais dos povos e das prisões (um shader leve, compartilhado).
static func _mats_povos() -> Dictionary:
	if _mats.has("povos"):
		return _mats["povos"]
	var d := {}
	# Nerídios: pele azul-esverdeada, barbatanas translúcidas no tom do mar, marcas bioluminescentes
	d["pele_n"] = _povo(Color(0.16, 0.36, 0.46), 0.4, 0.0, 0.2)
	d["olho_n"] = _povo(Color(0.02, 0.05, 0.07), 0.08, 0.0, 0.0, 0.6)
	d["barbatana"] = _povo(Color(0.1, 0.45, 0.55), 0.3, 0.0, 0.4, 0.2)
	d["marca"] = _povo(Color(0.35, 1.0, 0.95), 0.4, 0.0, 0.0, 3.0)
	d["roupa_n"] = _povo(Color(0.06, 0.2, 0.1), 0.75, 0.0, 0.3)
	# Verdanos: pele oliva, casca, folhas, fibras trançadas
	d["pele_v"] = _povo(Color(0.25, 0.36, 0.15), 0.6, 0.0, 0.2)
	d["olho_v"] = _povo(Color(0.75, 0.6, 0.15), 0.15, 0.0, 0.0, 1.2)
	d["folha"] = _povo(Color(0.16, 0.38, 0.1), 0.55, 0.0, 0.5)
	d["roupa_v"] = _povo(Color(0.42, 0.32, 0.18), 0.85, 0.0, 0.4)
	d["detalhe"] = _povo(Color(0.26, 0.17, 0.1), 0.9, 0.0, 0.7)
	# Operários de Ferrum: chapas gastas, metal, juntas e visor aceso
	d["placa"] = _povo(Color(0.62, 0.42, 0.08), 0.5, 0.2, 0.7)
	d["metal"] = _povo(Color(0.3, 0.31, 0.33), 0.35, 0.85, 0.5)
	d["junta"] = _povo(Color(0.08, 0.08, 0.09), 0.5, 0.4, 0.3)
	d["cabo"] = _povo(Color(0.04, 0.04, 0.045), 0.6, 0.0, 0.2)
	d["visor"] = _povo(Color(1.0, 0.55, 0.15), 0.2, 0.0, 0.0, 3.5)
	d["faixa"] = _povo(Color(0.95, 0.6, 0.08), 0.45, 0.0, 0.4, 0.25)
	# estruturas
	d["ferro"] = _povo(Color(0.2, 0.18, 0.16), 0.55, 0.7, 0.9)
	d["corrente"] = _povo(Color(0.16, 0.15, 0.14), 0.5, 0.75, 0.0)
	d["aro"] = _povo(Color(0.12, 0.13, 0.15), 0.4, 0.8, 0.0)
	d["casco"] = _povo(Color(0.3, 0.31, 0.33), 0.45, 0.4, 0.7)
	d["escuro"] = _povo(Color(0.07, 0.07, 0.08), 0.5, 0.5, 0.5)
	d["luz"] = _povo(Color(1.0, 0.15, 0.08), 0.3, 0.0, 0.0, 4.0)
	d["cabo_grosso"] = _povo(Color(0.06, 0.06, 0.065), 0.55, 0.3, 0.0)
	_mats["povos"] = d
	return d


static func _povo(cor: Color, rug: float, metal: float, desgaste: float, emissao := 0.0) -> ShaderMaterial:
	return _sm("povo", SH_POVO, {"albedo": cor, "rugosidade": rug, "metal": metal, "desgaste": desgaste, "emissao": emissao})


## Shader leve dos povos/prisões: albedo × oclusão (COLOR.r), bordas vivas
## mais claras pela convexidade (COLOR.g) e emissão opcional.
const SH_POVO := """
shader_type spatial;
uniform vec4 albedo : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float rugosidade = 0.5;
uniform float metal = 0.0;
uniform float desgaste = 0.2;
uniform float emissao = 0.0;
varying vec4 cor;
void vertex() {
	cor = COLOR;
}
void fragment() {
	vec3 c = albedo.rgb * (1.0 + desgaste * smoothstep(0.55, 0.85, cor.g) * 0.6);
	ALBEDO = c;
	METALLIC = metal;
	ROUGHNESS = rugosidade;
	AO = mix(1.0, cor.r, 0.85);
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = c * emissao;
}
"""

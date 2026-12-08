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
		if mat == "pele" and peca == "cabeca":
			pele.append(mi)
	# a pele deforma com a mandíbula: o shader precisa da dobradiça no espaço da malha
	if nos.has("mandibula"):
		var dob: Vector3 = (inv_cab * (pivos["mandibula"] as Transform3D)).origin
		for mi in pele:
			(mi as MeshInstance3D).set_instance_shader_parameter("dobradica", dob)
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
	return r


# =============================================================================
#  Animação: respiração, piscar, olhar, micro-movimentos e fala
# =============================================================================
class Vivo extends Node3D:
	var cabeca: Node3D
	var mandibula: Node3D
	var palpebras: Node3D
	var olhos: Array = []
	var pele: Array = []
	var corpo_mis: Array = []
	var e_corpo := false
	var animar := true
	var _t := 0.0
	var _falando := false
	var _boca := 0.0
	var _alvo_boca := 0.0
	var _prox_silaba := 0.0
	var _prox_piscar := 1.5
	var _piscar := -1.0
	var _olhar := Vector2.ZERO
	var _alvo_olhar := Vector2.ZERO
	var _prox_olhar := 0.8
	var _semente := randf() * 100.0

	## Liga/desliga a boca falando (sílabas aleatórias).
	func falar(ativo: bool) -> void:
		_falando = ativo

	func _ready() -> void:
		_t = randf() * 10.0

	func _process(delta: float) -> void:
		if not animar or not is_visible_in_tree():
			return
		_t += delta
		# respiração (peito sobe e expande; cabeça acompanha de leve)
		var resp := sin(_t * TAU / 4.2) * 0.5 + 0.5
		for mi in corpo_mis:
			(mi as MeshInstance3D).set_instance_shader_parameter("respira", resp)
		if cabeca:
			var base: Transform3D = cabeca.get_meta("base", cabeca.transform)
			if not cabeca.has_meta("base"):
				cabeca.set_meta("base", base)
			var yaw := sin(_t * 0.37 + _semente) * 0.035 + sin(_t * 0.91 + _semente * 2.0) * 0.012
			var pitch := sin(_t * 0.29 + _semente * 0.5) * 0.02 + resp * 0.008
			var roll := sin(_t * 0.23 + _semente * 1.3) * 0.012
			if _falando:
				pitch += sin(_t * 3.1) * 0.012
				yaw += sin(_t * 1.7) * 0.01
			cabeca.transform = Transform3D(base.basis * Basis.from_euler(Vector3(pitch, yaw, roll)), base.origin + Vector3(0, resp * 0.0015, 0))
		# piscar
		_prox_piscar -= delta
		if _prox_piscar <= 0.0 and _piscar < 0.0:
			_piscar = 0.0
			_prox_piscar = randf_range(2.0, 5.5)
		var fecha := 0.0
		if _piscar >= 0.0:
			_piscar += delta / 0.16
			fecha = sin(clampf(_piscar, 0.0, 1.0) * PI)
			if _piscar >= 1.0:
				_piscar = -1.0
		# olhar (sacadas curtas)
		_prox_olhar -= delta
		if _prox_olhar <= 0.0:
			_prox_olhar = randf_range(0.6, 2.4)
			_alvo_olhar = Vector2(randf_range(-0.12, 0.12), randf_range(-0.06, 0.05))
			if randf() < 0.45:
				_alvo_olhar = Vector2.ZERO
		_olhar = _olhar.lerp(_alvo_olhar, minf(1.0, delta * 18.0))
		for o in olhos:
			if o:
				(o as Node3D).rotation = Vector3(-_olhar.y, -_olhar.x, 0)
		if palpebras:
			# a pálpebra acompanha o olhar vertical e fecha ao piscar
			palpebras.rotation.x = -fecha * 0.85 + _olhar.y * 0.5
		# boca
		if _falando:
			_prox_silaba -= delta
			if _prox_silaba <= 0.0:
				_prox_silaba = randf_range(0.07, 0.16)
				_alvo_boca = randf_range(0.15, 1.0) if randf() > 0.18 else 0.0
		else:
			_alvo_boca = 0.0
		_boca = lerpf(_boca, _alvo_boca, minf(1.0, delta * 16.0))
		var ang := _boca * 0.16
		if mandibula:
			mandibula.rotation.x = -ang
		for mi in pele:
			(mi as MeshInstance3D).set_instance_shader_parameter("abre_boca", ang)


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
	d["pele"] = _sm("pele", SH_PELE, {"albedo": a["pele"], "labio": a["labio"], "sardas": a["sardas"]})
	d["palp"] = d["pele"]
	d["cabelo"] = _sm("cabelo", SH_CABELO, {"raiz": a["cabelo_raiz"], "ponta": a["cabelo_ponta"], "luz": a["cabelo_luz"]})
	d["rabo"] = d["cabelo"]
	d["sobr"] = _sm("cabelo", SH_CABELO, {"raiz": a["sobr"], "ponta": a["sobr"] * 1.3, "luz": a["sobr"], "usa_g": false})
	d["cilios"] = _sm("cilios", SH_CILIOS, {"cor": Color(0.03, 0.025, 0.02)})
	d["globo"] = _sm("olho", SH_OLHO, {"iris": a["iris"], "iris2": a["iris2"]})
	var cornea := StandardMaterial3D.new()
	cornea.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cornea.albedo_color = Color(1, 1, 1, 0.04)
	cornea.roughness = 0.02
	cornea.metallic_specular = 1.0
	cornea.render_priority = 1
	d["cornea"] = cornea
	d["dentes"] = _padrao(Color(0.86, 0.83, 0.75), 0.35, 0.0)
	d["gengiva"] = _padrao(Color(0.62, 0.25, 0.24), 0.4, 0.0)
	d["lingua"] = _padrao(Color(0.6, 0.27, 0.27), 0.45, 0.0)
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
## Pele: difusa com espalhamento subsuperficial (SSS do Godot), variação de
## cor, poros finos na rugosidade/normal, lábios pela máscara (COLOR.b),
## oclusão (COLOR.r) e deformação da mandíbula (peso em COLOR.a).
const SH_PELE := """
shader_type spatial;
render_mode cull_back;
uniform vec4 albedo : source_color = vec4(0.8, 0.62, 0.5, 1.0);
uniform vec4 labio : source_color = vec4(0.7, 0.4, 0.37, 1.0);
uniform float sardas = 0.0;
instance uniform float abre_boca = 0.0;
instance uniform vec3 dobradica = vec3(0.0, -0.006, -0.006);
varying vec3 p_obj;
varying vec4 cor;

float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float ruido(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
	cor = COLOR;
	float a = -abre_boca * COLOR.a;
	if (abs(a) > 0.0001) {
		vec3 q = VERTEX - dobradica;
		float c = cos(a), s = sin(a);
		VERTEX = dobradica + vec3(q.x, q.y * c - q.z * s, q.y * s + q.z * c);
		vec3 n = NORMAL;
		NORMAL = vec3(n.x, n.y * c - n.z * s, n.y * s + n.z * c);
	}
	p_obj = VERTEX;
}

void fragment() {
	vec3 p = p_obj * 100.0;  // centímetros
	float v1 = ruido(p * 0.35);
	float v2 = ruido(p * 1.3 + 7.0);
	vec3 c = albedo.rgb;
	// variação: bochechas/nariz/orelhas mais avermelhados, testa mais amarelada
	float rubor = smoothstep(0.35, 0.0, length(vec2(abs(p.x) - 4.2, p.y + 1.0)) / 6.0);
	rubor += smoothstep(3.0, 0.0, length(vec2(p.x, p.y + 1.2))) * 0.6;
	c *= mix(vec3(1.0), vec3(1.05, 0.9, 0.86), clamp(rubor, 0.0, 1.0) * 0.6);
	c *= 0.94 + 0.12 * v1;
	// sardas no nariz e maçãs do rosto
	if (sardas > 0.0) {
		float zona = smoothstep(7.0, 2.0, length(vec2(abs(p.x) * 0.7, p.y + 0.6)));
		float pinta = smoothstep(0.78, 0.86, ruido(p * 2.6 + 3.0));
		c *= 1.0 - zona * pinta * sardas * 0.35 * vec3(0.7, 0.9, 1.0);
	}
	// lábios (máscara em COLOR.b)
	float lb = smoothstep(0.2, 0.7, cor.b);
	c = mix(c, labio.rgb * (0.92 + 0.1 * v2), lb);
	ALBEDO = c;
	AO = mix(1.0, cor.r, 0.6);
	AO_LIGHT_AFFECT = 0.15;
	float poro = ruido(p * 9.0);
	ROUGHNESS = clamp(0.5 + 0.18 * v2 - 0.1 * lb + 0.12 * (poro - 0.5), 0.25, 0.85);
	SPECULAR = 0.45;
	// microrrelevo dos poros na normal
	float e = 0.35;
	float px = ruido((p + vec3(e, 0, 0)) * 9.0) - poro;
	float py = ruido((p + vec3(0, e, 0)) * 9.0) - poro;
	NORMAL_MAP = normalize(vec3(-px * 0.6, -py * 0.6, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.35;
	SSS_STRENGTH = 0.32;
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

## Olho: esclera úmida com vasinhos, íris radial com anel do limbo e pupila
## (a córnea transparente por cima dá o reflexo).
const SH_OLHO := """
shader_type spatial;
uniform vec4 iris : source_color = vec4(0.35, 0.45, 0.55, 1.0);
uniform vec4 iris2 : source_color = vec4(0.55, 0.6, 0.62, 1.0);
varying vec3 p_obj;
void vertex() { p_obj = VERTEX; }
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec3 p = p_obj * 1000.0;  // milímetros
	float r = length(p.xy);
	float frente = step(p.z, -8.0);
	vec3 esclera = vec3(0.93, 0.9, 0.86);
	float lado = smoothstep(4.0, 11.0, r);
	esclera = mix(esclera, vec3(0.92, 0.75, 0.72), lado * 0.35);
	float ang = atan(p.y, p.x);
	float raios = h(vec2(floor(ang * 18.0), 1.0));
	float fibras = 0.75 + 0.25 * sin(ang * 60.0 + raios * 6.0) * (0.5 + 0.5 * raios);
	vec3 ci = mix(iris2.rgb, iris.rgb, smoothstep(1.5, 5.2, r)) * fibras;
	ci = mix(ci, iris.rgb * 0.45, smoothstep(4.6, 5.6, r));  // anel do limbo
	float pupila = smoothstep(2.3, 2.0, r);
	vec3 c = mix(esclera, ci, smoothstep(5.9, 5.6, r) * frente);
	c = mix(c, vec3(0.01), pupila * frente);
	ALBEDO = c;
	ROUGHNESS = 0.35;
	SPECULAR = 0.3;
	SSS_STRENGTH = 0.15 * (1.0 - frente);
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

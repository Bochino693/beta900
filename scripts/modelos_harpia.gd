class_name ModelosHarpia
## =============================================================================
##  X-2 HARPIA — o caça pesado do Ato II. Casco e cabine esculpidos por
##  ferramentas/esculpir/harpia.py em res://modelos3d/harpia.glb, no mesmo
##  formato de naves.glb ("<modelo>_<pivô>__pal-<campos...>" com a tinta no
##  alfa da cor do vértice; o vidro vem separado).
##    criar("nave_harpia")   casco (frente = -Z, mesmas metas da X-1)
##    criar("cabine_harpia") interior em primeira pessoa (origem nos olhos)
##  Devolve null se o .glb não existir (o jogo cai na X-1).
##
##  Metas do casco, além das da X-1 ("chamas", "cabine", "vidro_cabine"):
##    "canhoes"       [nariz, asa direita, asa esquerda] (posições locais)
##    "escudo_forma"  [centro, escala] da casca facetada do escudo
##    "envelope"      [centro, escala] do campo de pressão do módulo abissal
##    "camera"        Vector2(altura, distância) da câmera externa
##  Chamas: o código das fases anima a chama como a da X-1 (escala
##  (0,42; 1,6 f; 0,42) e z = 2,76 + 0,8 f no pai). Cada chama da Harpia fica
##  num ADAPTADOR que leva esse referencial ao bocal retangular dela (mais
##  largo que alto e mais comprido), então nada daquilo precisa mudar.
## =============================================================================

const GLB := "res://modelos3d/harpia.glb"
const MOTOR := Vector3(0.62, -0.02, 3.36)          # bocal direito, plano de saída
const CHAMA_ESCALA := Vector3(1.1, 0.78, 1.2)       # bocal 2D: largo, baixo, chama longa
const LUZ_NAV := Vector3(3.47, -0.18, -0.75)        # ponta da asa direita (verde)
const CANHOES := [Vector3(0.0, -0.31, -4.2), Vector3(3.32, -0.2, -2.8), Vector3(-3.32, -0.2, -2.8)]
const ESCUDO_FORMA := [Vector3(0.0, 0.1, -0.4), Vector3(3.9, 1.35, 4.4)]
const ENVELOPE := [Vector3(0.0, 0.15, -0.4), Vector3(3.6, 1.95, 4.9)]
const PIVO_CABINE := Vector3(0.0, 0.8, -1.3)

static var _cache: Dictionary = {}
static var _ind: Dictionary = {}


static func disponivel() -> bool:
	return _tem(Modelos.malhas_glb(GLB), "harpia_corpo")


static func criar(tipo: String) -> Node3D:
	match tipo:
		"nave_harpia":
			return nave()
		"cabine_harpia":
			return cabine_interior()
	return null


# -----------------------------------------------------------------------------
#  Montagem (índice próprio: o de ModelosNaves é do naves.glb)
# -----------------------------------------------------------------------------
static func _nos(hd: Dictionary, prefixo: String) -> Array:
	if not _ind.has("#") or not is_same(_ind["#"], hd):
		_ind = {"#": hd}
		for nome in hd:
			var s := String(nome)
			var k := s.get_slice("__", 0)
			if not _ind.has(k):
				_ind[k] = []
			(_ind[k] as Array).append(s)
	return _ind.get(prefixo, [])


static func _tem(hd: Dictionary, prefixo: String) -> bool:
	return not _nos(hd, prefixo).is_empty()


## Como ModelosNaves._encaixar; a malha de paleta guarda os campos e os
## materiais (metas "paleta_campos" e "paleta_mats") para a pintura do hangar
## remontar a paleta com as cores escolhidas.
static func _encaixar(pai: Node3D, hd: Dictionary, prefixo: String, mats: Dictionary) -> Dictionary:
	var criados := {}
	for s in _nos(hd, prefixo):
		var campo := String(s).substr(prefixo.length() + 2)
		var mi := MeshInstance3D.new()
		mi.mesh = hd[s]
		if campo.begins_with("pal-"):
			var campos := campo.substr(4).split("-")
			mi.material_override = ModelosNaves._paleta(mats, campos)
			mi.set_meta("paleta_campos", campos)
			mi.set_meta("paleta_mats", mats)
			campo = "pal"
		else:
			mi.material_override = mats.get(campo, mats.get("casco"))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.name = prefixo + "__" + campo
		pai.add_child(mi)
		criados[campo] = mi
	return criados


# -----------------------------------------------------------------------------
#  Casco
# -----------------------------------------------------------------------------
## Mesma libré da X-1 (TEG: branco de serviço, cinza-grafite e laranja), para
## que as pinturas do hangar valham igual nas duas naves.
static func nave() -> Node3D:
	var hd := Modelos.malhas_glb(GLB)
	if not _tem(hd, "harpia_corpo"):
		return null
	var r := Node3D.new()
	r.name = "Nave"
	var corpo := _encaixar(r, hd, "harpia_corpo", ModelosNaves._mats_nave())
	# halos das luzes de navegação nas pontas das asas
	ModelosNaves._aditivo(r, [ModelosNaves._esf(LUZ_NAV, 0.09, ModelosNaves.VERDE_NAV, 2.0),
			ModelosNaves._esf(Vector3(-LUZ_NAV.x, LUZ_NAV.y, LUZ_NAV.z), 0.09, ModelosNaves.VERMELHO_NAV, 2.0)])
	# chamas nos adaptadores dos bocais
	var chamas: Array = []
	for s in [1.0, -1.0]:
		var ad := Node3D.new()
		ad.name = "Bocal" + ("D" if s > 0.0 else "E")
		ad.position = Vector3(MOTOR.x * s, MOTOR.y, MOTOR.z - 2.76 * CHAMA_ESCALA.z)
		ad.scale = CHAMA_ESCALA
		r.add_child(ad)
		chamas.append(ModelosNaves._chama(ad, Vector3(0, 0, 2.76 + 0.8), Vector3(90, 0, 0), Vector3(0.42, 1.6, 0.42),
				Color(0.25, 0.6, 1.0, 0.7), 1.6, Color(0.7, 0.92, 1.0, 0.9), 2.2))
	r.set_meta("chamas", chamas)
	var cab := ModelosNaves._pivo(r, "Cabine", PIVO_CABINE)
	r.set_meta("cabine", cab)
	if corpo.has("vidro"):
		r.set_meta("vidro_cabine", corpo["vidro"])
	r.set_meta("canhoes", CANHOES)
	r.set_meta("escudo_forma", ESCUDO_FORMA)
	r.set_meta("envelope", ENVELOPE)
	r.set_meta("nave_id", "harpia")
	# altura do ventre da fuselagem (apoio no berço do hangar e da cinemática;
	# as aletas ventrais descem abaixo disso)
	r.set_meta("ventre_y", -0.5)
	return r


# -----------------------------------------------------------------------------
#  CABINE DA HARPIA (primeira pessoa). Origem nos olhos, frente = -Z. Canopi
#  blindado: para-brisa pentagonal entre pilares grossos, sobrancelha em V
#  até a espinha do teto, janelas de teto e laterais; painel alto sob uma
#  capota de borda em V. Pivôs de hcab_referenciais() do harpia.py.
# -----------------------------------------------------------------------------
const TELAS := {
	"tela_cen": [Vector3(0.0000, -0.2951, -0.5551), Vector3(-22.00, 0.00, 0), Vector2(0.170, 0.170)],
	"tela_esq": [Vector3(-0.2450, -0.2812, -0.5607), Vector3(-22.00, 0.00, 0), Vector2(0.210, 0.150)],
	"tela_dir": [Vector3(0.2450, -0.2812, -0.5607), Vector3(-22.00, 0.00, 0), Vector2(0.210, 0.150)],
	"tela_sis": [Vector3(-0.4344, -0.2809, -0.4412), Vector3(-32.00, 36.00, 0), Vector2(0.165, 0.125)],
	"tela_nav": [Vector3(0.4344, -0.2809, -0.4412), Vector3(-32.00, -36.00, 0), Vector2(0.165, 0.125)],
	"emblema": [Vector3(0.0000, 0.3185, -0.5717), Vector3(29.12, 0.00, 0), Vector2(0.066, 0.066)],
	"alerta": [Vector3(0.0000, -0.1770, -0.5820), Vector3(0.00, 0.00, 0), Vector2(0.200, 0.007)],
}
const CAB_MANCHE := Vector3(0.42, -0.44, -0.33)
const CAB_MANETE := Vector3(-0.44, -0.43, -0.32)
# contorno do canopi (lado direito; o esquerdo é o espelho), igual ao harpia.py
const CAB_PILAR := [Vector3(0.66, -0.13, -0.70), Vector3(0.6, 0.08, -0.65), Vector3(0.5, 0.29, -0.585)]
const CAB_SOBR := [Vector3(0.5, 0.29, -0.585), Vector3(0.25, 0.345, -0.575), Vector3(0.0, 0.4, -0.565)]
const CAB_ESPINHA := [Vector3(0.0, 0.4, -0.565), Vector3(0.0, 0.5, -0.3), Vector3(0.0, 0.52, 0.1)]
const CAB_TRILHO := [Vector3(0.5, 0.29, -0.585), Vector3(0.6, 0.33, -0.25), Vector3(0.6, 0.34, 0.15)]
const CAB_SOLEIRA := [Vector3(0.66, -0.13, -0.70), Vector3(0.74, -0.15, -0.35), Vector3(0.76, -0.15, 0.15)]
const CAB_BASE_VIDRO := [Vector3(0.66, -0.13, -0.70), Vector3(0.4, -0.19, -0.82), Vector3(0.0, -0.2, -0.86)]


## Vidro: para-brisa pentagonal (base, pilares, sobrancelha em V), janelas de
## teto (sobrancelha, espinha, trilho) e laterais (soleira, trilho, pilar).
static func _vidro_canopi() -> ArrayMesh:
	if _cache.has("vidro_canopi"):
		return _cache["vidro_canopi"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var baixo: Array = ModelosNaves._espelho(CAB_BASE_VIDRO)
	var bd: Array = CAB_BASE_VIDRO.duplicate()
	bd.reverse()
	baixo += bd.slice(1)
	var cima: Array = ModelosNaves._espelho(CAB_SOBR)
	var sd: Array = CAB_SOBR.duplicate()
	sd.reverse()
	cima += sd.slice(1)
	ModelosNaves._retalho(st, baixo, cima, ModelosNaves._espelho(CAB_PILAR), CAB_PILAR, 8, 4, 0.04)
	for s in [-1.0, 1.0]:
		var pil: Array = CAB_PILAR if s > 0.0 else ModelosNaves._espelho(CAB_PILAR)
		var sol: Array = CAB_SOLEIRA if s > 0.0 else ModelosNaves._espelho(CAB_SOLEIRA)
		var tri: Array = CAB_TRILHO if s > 0.0 else ModelosNaves._espelho(CAB_TRILHO)
		var sob: Array = CAB_SOBR if s > 0.0 else ModelosNaves._espelho(CAB_SOBR)
		var esp: Array = CAB_ESPINHA
		ModelosNaves._retalho(st, sol, tri, pil, [sol[-1], tri[-1]], 3, 3, 0.035)
		ModelosNaves._retalho(st, tri, esp, sob, [tri[-1], esp[-1]], 3, 3, 0.035)
	var m := st.commit()
	_cache["vidro_canopi"] = m
	return m


static func _pivo_tela(pai: Node3D, nome: String) -> Node3D:
	var t := ModelosNaves._pivo(pai, nome.to_pascal_case(), TELAS[nome][0])
	t.rotation_degrees = TELAS[nome][1]
	return t


## Mesmas metas da cabine da X-1 (ver ModelosNaves.cabine_interior).
static func cabine_interior() -> Node3D:
	var hd := Modelos.malhas_glb(GLB)
	if not _tem(hd, "hcab_cockpit"):
		return null
	var r := Node3D.new()
	r.name = "CabineHarpia"
	var m := ModelosNaves._mats_cabine()
	_encaixar(r, hd, "hcab_cockpit", m)
	var manche := ModelosNaves._pivo(r, "Manche", CAB_MANCHE)
	_encaixar(manche, hd, "hcab_manche", m)
	r.set_meta("manche", manche)
	if _tem(hd, "hcab_manete"):
		var manete := ModelosNaves._pivo(r, "Manete", CAB_MANETE)
		_encaixar(manete, hd, "hcab_manete", m)
		r.set_meta("manete", manete)
	var vidro := MeshInstance3D.new()
	vidro.name = "Vidro"
	vidro.mesh = _vidro_canopi()
	vidro.material_override = m["vidro"]
	r.add_child(vidro)
	var emb := Modelos.emblema_teg(TELAS["emblema"][2].x, 0.45)
	emb.position = TELAS["emblema"][0]
	emb.rotation_degrees = TELAS["emblema"][1]
	r.add_child(emb)
	for nome in ["tela_esq", "tela_dir", "tela_cen", "tela_sis", "tela_nav", "alerta"]:
		r.set_meta(nome, _pivo_tela(r, nome))
		r.set_meta("tam_" + nome, TELAS[nome][2])
	# luz interna discreta sob a capota (sem sombras)
	var luz := OmniLight3D.new()
	luz.name = "LuzPainel"
	luz.position = Vector3(0.0, -0.12, -0.4)
	luz.light_color = Color(0.62, 0.82, 1.0)
	luz.light_energy = 0.32
	luz.omni_range = 0.9
	luz.omni_attenuation = 1.4
	luz.light_specular = 0.3
	r.add_child(luz)
	Modelos.desligar_sombras(r)
	return r

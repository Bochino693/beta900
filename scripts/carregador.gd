class_name Carregador
extends Node
## =============================================================================
##  Pré-carregamento do jogo (roda escondido durante a abertura).
##
##  1. Lê os modelos esculpidos (.glb) em threads, sem congelar a tela.
##  2. "Aquece" a placa de vídeo: desenha uma vez, numa SubViewport invisível,
##     cada shader, material, partícula, nave, inimigo e chefe do jogo. Assim
##     o Godot compila tudo agora (e guarda no cache de shaders em disco), e
##     nenhum efeito novo trava o jogo no meio de uma fase.
##
##  progresso vai de 0 a 1. "base_pronta" fica verdadeiro quando os shaders
##  da própria abertura já estão compilados; "pronto" quando acabou tudo.
## =============================================================================

signal concluido

const GLBS := [
	"res://modelos3d/talassor.glb",
	"res://modelos3d/mar.glb",
	"res://modelos3d/naves.glb",
	"res://modelos3d/harpia.glb",
	"res://modelos3d/criaturas.glb",
	"res://modelos3d/ignea.glb",
	"res://modelos3d/glacialis.glb",
	"res://modelos3d/arenaria.glb",
	"res://modelos3d/cristalis.glb",
	"res://modelos3d/ferrum.glb",
	"res://modelos3d/selva.glb",
	"res://modelos3d/mar_fauna.glb",
	"res://modelos3d/fauna_selva.glb",
	"res://modelos3d/fauna_fogo_gelo.glb",
	"res://modelos3d/fauna_areia_cristal.glb",
	"res://modelos3d/fauna_ferrum.glb",
	"res://modelos3d/capital_verdania.glb",
	"res://modelos3d/capital_arenaria.glb",
	"res://modelos3d/capital_ignea.glb",
	"res://modelos3d/capital_glacialis.glb",
]
const INIMIGOS := [
	"peixe", "agua_viva", "mina", "tubarao", "torre_coral", "vespa", "libelula", "besouro",
	"planta", "esporo", "caca", "drone", "mina_espacial", "cristal", "robo", "sentinela", "torreta", "soldadinho",
]
const ITENS := ["escudo", "laser", "bomba", "anel"]
const TEMAS := ["", "oceano", "selva", "espaco", "cidade"]

static var aquecido := false

var progresso := 0.0
var base_pronta := false
var pronto := false

var _vp: SubViewport
var _raiz: Node3D
var _env: Environment
var _ceus: Array = []
var _etapas: Array[Callable] = []
var _total := 1
var _feitas := 0
var _x := 0.0
var _y := 0.0
var _vivos: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for g in GLBS:
		if ResourceLoader.exists(g):
			ResourceLoader.load_threaded_request(g, "", true)
	_criar_palco()
	_planejar()


## SubViewport com mundo próprio, mesmas configurações de imagem da tela.
func _criar_palco() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(320, 180)
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.msaa_3d = get_viewport().msaa_3d
	_vp.screen_space_aa = get_viewport().screen_space_aa
	_vp.use_debanding = true
	_vp.positional_shadow_atlas_size = 1024
	add_child(_vp)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color.BLACK
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.glow_enabled = true
	_env.fog_enabled = true
	_env.fog_density = 0.002
	_env.ssao_enabled = Game.qualidade() >= 1
	_env.volumetric_fog_enabled = Game.qualidade() >= 1 and Game.renderizador_vulkan()
	_env.volumetric_fog_density = 0.01
	_env.ssr_enabled = Game.qualidade() >= 2
	_env.adjustment_enabled = true
	var we := WorldEnvironment.new()
	we.environment = _env
	_vp.add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-40, 30, 0)
	sol.shadow_enabled = Game.sombras_ativas()
	_vp.add_child(sol)
	var luz := OmniLight3D.new()
	luz.position = Vector3(0, 4, 6)
	luz.omni_range = 40.0
	luz.shadow_enabled = false
	_vp.add_child(luz)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 60)
	cam.fov = 70.0
	cam.far = 5000.0
	_vp.add_child(cam)
	cam.current = true
	_raiz = Node3D.new()
	_vp.add_child(_raiz)


func _planejar() -> void:
	# 1) todos os shaders do jogo (lidos das constantes de Shaders)
	var mapa: Dictionary = (Shaders as Script).get_script_constant_map()
	for chave in mapa:
		var v: Variant = mapa[chave]
		if v is String and (v as String).contains("shader_type"):
			_etapas.append(_aquecer_shader.bind(String(chave).to_lower(), v as String))
	# 2) interface e fontes
	_etapas.append(_aquecer_fontes)
	# a partir daqui a abertura já pode tocar lisa
	_etapas.append(func() -> bool:
		base_pronta = true
		return true)
	# 3) modelos esculpidos em alta resolução
	for g in GLBS:
		_etapas.append(_esperar_glb.bind(g))
	# 4) nave, inimigos, itens, efeitos, chefes
	_etapas.append(_modelo.bind(func() -> Node3D: return Modelos.nave_jogador()))
	for t in GameData.INIMIGOS:
		_etapas.append(_modelo.bind(func() -> Node3D: return Modelos.criar(t)))
	for t in ITENS:
		_etapas.append(_modelo.bind(func() -> Node3D: return Modelos.item(t)))
	for t in TEMAS:
		_etapas.append(func() -> bool:
			Efeitos.explosao(_raiz, _proxima_pos(), 3.0, t)
			return true)
	_etapas.append(func() -> bool:
		Efeitos.faisca(_raiz, _proxima_pos())
		Efeitos.onda_choque(_raiz, _proxima_pos(), 6.0, Color(0.4, 0.9, 1.0))
		_raiz.add_child(Efeitos.ambiente_particulas(Color(0.7, 0.9, 1.0, 0.5), 60, Vector3(10, 10, 10), 0.2, Vector3(0, -0.1, 0)))
		return true)
	for f in [Modelos.chefe_leviata, Modelos.chefe_vespa, Modelos.chefe_fragata, Modelos.chefe_olho, Modelos.chefe_rei_mar, Modelos.chefe_soldador]:
		_etapas.append(_modelo.bind(f, 0.08))
	_etapas.append(_modelo.bind(func() -> Node3D: return Modelos.naufragio(), 0.3))
	# chefes dos planetas novos (módulos de modelos)
	for m in Modelos.modulos():
		var consts: Dictionary = (m as GDScript).get_script_constant_map()
		if consts.has("CHEFES"):
			for tipo in (consts["CHEFES"] as Dictionary):
				_etapas.append(_modelo.bind(_chefe_modulo.bind(tipo), 0.08))
	for tema in ["vulcao", "gelo", "deserto", "cristal"]:
		_etapas.append(_modelo.bind(func() -> Node3D: return Modelos.capsula(tema), 0.3))
	_etapas.append(_planeta)
	# 5) dá alguns quadros para a GPU terminar e limpa o palco
	for i in 6:
		_etapas.append(func() -> bool: return true)
	_total = _etapas.size()


func _process(_delta: float) -> void:
	if pronto:
		return
	var inicio := Time.get_ticks_usec()
	# antes da abertura começar, corre; depois, divide o trabalho em fatias
	var limite := 40000 if not base_pronta else 7000
	while not _etapas.is_empty():
		var etapa: Callable = _etapas[0]
		if not bool(etapa.call()):
			break
		_etapas.pop_front()
		_feitas += 1
		if Time.get_ticks_usec() - inicio > limite:
			break
		# um lote de shaders por quadro: precisa desenhar para compilar
		if _feitas % 6 == 0:
			break
	progresso = float(_feitas) / float(_total)
	# o que já foi desenhado uma vez pode sair (mantém o palco leve)
	while _vivos.size() > 10:
		var n: Node = _vivos.pop_front()
		if is_instance_valid(n):
			n.queue_free()
	if _etapas.is_empty():
		_terminar()


func _terminar() -> void:
	pronto = true
	aquecido = true
	progresso = 1.0
	for n in _vivos:
		if is_instance_valid(n):
			n.queue_free()
	_vivos.clear()
	concluido.emit()
	# o palco some no quadro seguinte (os modelos ficam em cache no Modelos)
	_vp.queue_free.call_deferred()


func _proxima_pos() -> Vector3:
	_x += 6.0
	if _x > 30.0:
		_x = -30.0
		_y = fmod(_y + 6.0, 24.0)
	return Vector3(_x, _y - 12.0, 0)


func _aquecer_shader(nome: String, codigo: String) -> bool:
	var sh := Shaders.obter(nome)
	if codigo.contains("shader_type sky"):
		var mat := ShaderMaterial.new()
		mat.shader = sh
		var ceu := Sky.new()
		ceu.sky_material = mat
		ceu.radiance_size = Sky.RADIANCE_SIZE_32
		_env.background_mode = Environment.BG_SKY
		_env.sky = ceu
		_ceus.append(ceu)
	elif codigo.contains("shader_type canvas_item"):
		var r := ColorRect.new()
		r.size = Vector2(64, 64)
		r.material = ShaderMaterial.new()
		(r.material as ShaderMaterial).shader = sh
		_vp.add_child(r)
		_vivos.append(r)
	elif codigo.contains("shader_type spatial"):
		var mi := MeshInstance3D.new()
		mi.mesh = Modelos.esfera(16)
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mi.material_override = mat
		mi.position = _proxima_pos()
		mi.scale = Vector3.ONE * 2.0
		_raiz.add_child(mi)
		_vivos.append(mi)
	return true


func _aquecer_fontes() -> bool:
	var c := Control.new()
	c.theme = UI.tema()
	_vp.add_child(c)
	var v := VBoxContainer.new()
	c.add_child(v)
	v.add_child(UI.rotulo("GALÁXIA X", 64))
	v.add_child(UI.rotulo("Ação açúcar ÁÉÍÓÚ 0123", 24))
	v.add_child(UI.rotulo_mono("0123456789", 20))
	var b := Button.new()
	b.text = "MODO HISTÓRIA"
	v.add_child(b)
	v.add_child(UI.barra(UI.COR_PRIMARIA))
	var l3 := Label3D.new()
	l3.text = "GALÁXIA X"
	l3.font = UI.fonte_titulo()
	l3.position = _proxima_pos()
	_raiz.add_child(l3)
	var tm := MeshInstance3D.new()
	var texto := TextMesh.new()
	texto.text = "LAZER"
	texto.font = UI.fonte_titulo()
	texto.depth = 0.2
	tm.mesh = texto
	tm.position = _proxima_pos()
	_raiz.add_child(tm)
	_vivos.append_array([c, l3, tm])
	return true


func _esperar_glb(caminho: String) -> bool:
	if not ResourceLoader.exists(caminho):
		return true
	var st := ResourceLoader.load_threaded_get_status(caminho)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		ResourceLoader.load_threaded_get(caminho)
	Modelos.malhas_glb(caminho)
	return true


func _chefe_modulo(tipo: String) -> Node3D:
	var n: Variant = Modelos.do_modulo("chefe", tipo)
	return n if n is Node3D else Node3D.new()


func _modelo(criador: Callable, escala: float = 1.0) -> bool:
	var m: Variant = criador.call()
	if m is Node3D:
		var n := m as Node3D
		n.position = _proxima_pos()
		n.scale = Vector3.ONE * escala
		_raiz.add_child(n)
		_vivos.append(n)
	return true


func _planeta() -> bool:
	var p := Planeta.new()
	p.id = "neridia"
	p.raio = 8.0
	p.segmentos = 48
	p.position = _proxima_pos()
	_raiz.add_child(p)
	_vivos.append(p)
	return true

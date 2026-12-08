class_name Retrato
extends Control
## =============================================================================
##  Retrato de transmissão: o busto esculpido do personagem que fala, ao vivo
##  num SubViewport próprio (luz principal + contraluz), com um acabamento
##  discreto de holograma moderno (linhas finas, leve tremulação, moldura).
##
##  Uso:
##    var r := Retrato.new()
##    painel.add_child(r)
##    r.mostrar("vega")            # ou "lira", "imperador_1", "piloto", "ala"...
##    r.mostrar("piloto", true)    # com capacete (em voo)
##    r.falar(true)                # boca mexendo enquanto o texto aparece
##  "piloto" e "ala" são resolvidos por Game.piloto() / Game.ala().
## =============================================================================

const TAMANHO := Vector2(220, 255)

var quem := ""
var _cont: SubViewportContainer
var _vp: SubViewport
var _mundo: Node3D
var _busto: Node3D
var _cam: Camera3D
var _falando := false
var _t := 0.0
var _mat: ShaderMaterial


func _init() -> void:
	custom_minimum_size = TAMANHO
	size = TAMANHO
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_construir()


func _construir() -> void:
	_cont = SubViewportContainer.new()
	_cont.stretch = true
	_cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cont.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_cont)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_vp.size = Vector2i(TAMANHO)
	_cont.add_child(_vp)
	_mundo = Node3D.new()
	_vp.add_child(_mundo)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.42, 0.5)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	_mundo.add_child(we)
	# luz principal quente (do lado da câmera, de cima), contraluz fria e preenchimento
	var chave := DirectionalLight3D.new()
	chave.light_color = Color(1.0, 0.93, 0.84)
	chave.light_energy = 2.1
	chave.shadow_enabled = true
	chave.directional_shadow_max_distance = 4.0
	_mundo.add_child(chave)
	chave.look_at_from_position(Vector3(-1.1, 1.0, -1.6), Vector3.ZERO)
	var recorte := DirectionalLight3D.new()
	recorte.light_color = Color(0.45, 0.78, 1.0)
	recorte.light_energy = 2.4
	_mundo.add_child(recorte)
	recorte.look_at_from_position(Vector3(1.4, 0.7, 1.4), Vector3.ZERO)
	var preench := DirectionalLight3D.new()
	preench.light_color = Color(0.75, 0.82, 1.0)
	preench.light_energy = 0.35
	_mundo.add_child(preench)
	preench.look_at_from_position(Vector3(1.2, -0.3, -1.4), Vector3.ZERO)
	_cam = Camera3D.new()
	_cam.fov = 21.0
	_cam.near = 0.05
	_cam.far = 20.0
	_mundo.add_child(_cam)
	_cam.current = true
	# acabamento de holograma sobre a imagem
	var sh := Shader.new()
	sh.code = SHADER_HOLO
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_cont.material = _mat


## Mostra o busto de 'id'. Devolve false se o modelo não existir.
func mostrar(id: String, capacete := false) -> bool:
	var papel := ""
	var alvo := id
	if id == "piloto" or id == "ala":
		var g := _game()
		var genero := "homem"
		if g != null:
			genero = str(g.call("piloto")) if id == "piloto" else str(g.call("ala"))
		else:
			genero = "homem" if id == "piloto" else "mulher"
		alvo = "piloto_" + genero
		papel = "protagonista" if id == "piloto" else "ala"
		if capacete:
			alvo += "_capacete"
	var chave := alvo + "|" + papel
	if chave == quem and _busto != null:
		return true
	if _busto != null:
		_busto.queue_free()
		_busto = null
	var b := ModelosPovos.busto(alvo, papel)
	if b == null:
		quem = ""
		visible = false
		return false
	quem = chave
	_busto = b
	_mundo.add_child(b)
	_enquadrar(alvo)
	if _busto.has_method("falar"):
		_busto.call("falar", _falando)
	visible = true
	return true


## Boca mexendo enquanto o texto da transmissão aparece.
func falar(ativo: bool) -> void:
	_falando = ativo
	if _busto != null and _busto.has_method("falar"):
		_busto.call("falar", ativo)


func _enquadrar(id: String) -> void:
	# a cabeça fica no terço de cima; um pouco de três-quartos para dar volume
	var cab: Node3D = _busto.get_meta("cabeca") if _busto.has_meta("cabeca") else null
	var olhos := Vector3(0, 0.014, -0.07)
	if cab != null:
		olhos = cab.position + Vector3(0, 0.16, -0.19)
	var alvo := olhos + Vector3(0, -0.075, 0)
	var ang := deg_to_rad(-14.0)
	var dist := 1.12 if id.ends_with("_capacete") else 1.05
	# look_at_from_position funciona mesmo antes de o retrato entrar na árvore
	_cam.look_at_from_position(alvo + Vector3(sin(ang), 0.06, -cos(ang)) * dist, alvo, Vector3.UP)


## Quem fala numa transmissão, pelo título ("" = ninguém com busto).
static func id_do_titulo(titulo: String) -> String:
	var t := titulo.to_upper()
	if t.contains("ALMIRANTE VEGA"):
		return "vega"
	if t.contains("LIRA SOREN"):
		return "lira"
	if t.contains("IMPERADORES SUPREMOS"):
		return "imperador_1"
	var ml := Engine.get_main_loop()
	var g: Node = (ml as SceneTree).root.get_node_or_null("Game") if ml is SceneTree else null
	if g != null and g.has_method("nome_piloto"):
		var nome := str(g.call("nome_piloto")).to_upper()
		if nome != "" and t.contains("TENENTE " + nome):
			return "piloto"
		var ala := str(g.call("nome_ala")).to_upper()
		if ala != "" and t.contains(ala):
			return "ala"
	return ""


func _game() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("Game")
	return null


func _process(delta: float) -> void:
	_t += delta
	if _mat:
		_mat.set_shader_parameter("tempo", _t)


## Holograma discreto: linhas finas, tremulação leve, borda e fundo translúcido.
const SHADER_HOLO := """
shader_type canvas_item;
uniform float tempo = 0.0;
uniform vec4 tinta : source_color = vec4(0.45, 0.85, 1.0, 1.0);
float h(float x) { return fract(sin(x * 127.1) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	// raro deslize horizontal (interferência)
	float faixa = step(0.985, h(floor(tempo * 7.0))) * step(abs(uv.y - h(floor(tempo * 7.0) + 3.0)), 0.025);
	uv.x += faixa * 0.012;
	vec4 c = texture(TEXTURE, uv);
	// fundo do canal (onde não há busto)
	vec3 fundo = mix(vec3(0.02, 0.06, 0.1), vec3(0.04, 0.12, 0.18), uv.y);
	float a = c.a;
	vec3 cor = mix(fundo, c.rgb, a);
	// tinta leve do holograma e linhas finas
	cor = mix(cor, cor * tinta.rgb * 1.25, 0.12);
	float linha = 0.94 + 0.06 * sin((UV.y / SCREEN_PIXEL_SIZE.y) * 1.6 + tempo * 6.0);
	cor *= linha;
	cor *= 0.97 + 0.03 * sin(tempo * 23.0) * sin(tempo * 7.3);
	// vinheta e moldura fina
	vec2 d = abs(UV - 0.5) * 2.0;
	cor *= 1.0 - 0.25 * pow(max(d.x, d.y), 3.0);
	vec2 px = UV / SCREEN_PIXEL_SIZE;
	float borda = step(max(d.x, d.y), 1.0) * (1.0 - step(max(d.x - SCREEN_PIXEL_SIZE.x * 4.0, d.y - SCREEN_PIXEL_SIZE.y * 4.0), 0.992));
	cor = mix(cor, tinta.rgb, borda * 0.7);
	// cantos marcados
	float canto = step(0.9, d.x) * step(0.9, d.y) * step(0.985, max(d.x, d.y));
	cor = mix(cor, tinta.rgb * 1.3, canto);
	COLOR = vec4(cor, 0.93);
}
"""

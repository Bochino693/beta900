class_name Retrato
extends Control
## =============================================================================
##  Retrato de transmissão: o busto esculpido do personagem que fala, ao vivo
##  num SubViewport próprio renderizado com o dobro de pixels da tela (reduzido
##  com filtro: nítido e sem serrilhado, MSAA 4×), com luz de estúdio (principal
##  quente, preenchimento suave e contraluz na cor do personagem) e um
##  acabamento discreto de holograma (linhas finas, leve tremulação, moldura).
##
##  O personagem olha para a câmera (com sacadas e microssacadas), pisca,
##  respira, balança a cabeça e mexe a boca com a amplitude da fala de
##  Game.voz (Voz) enquanto é ele quem fala.
##
##  Uso:
##    var r := Retrato.new()
##    painel.add_child(r)
##    r.mostrar("vega")            # ou "lira", "imperadores", "piloto", "ala"...
##    r.mostrar("piloto", true)    # com capacete (em voo)
##  "piloto" e "ala" são resolvidos por Game.piloto() / Game.ala().
## =============================================================================

const TAMANHO := Vector2(220, 255)
## Pixels renderizados por pixel da tela (o busto é reduzido com filtro linear).
const SUPERAMOSTRA := 2.0

## Quem fala, pelo título da transmissão: [trecho do título, personagem].
## O primeiro trecho encontrado vence. "{NOME}" e "{ALA}" valem pelos nomes do
## piloto e do ala (e também casam com o título cru, antes de Game.txt()).
## ferramentas/voz/extrair_falas.py lê esta tabela: mantenha um par por linha.
const FALANTES := [
	["NARRADOR", "narrador"],
	["ALMIRANTE VEGA", "vega"],
	["COMANDO DA TEG", "vega"],
	["LIRA SOREN", "lira"],
	["IMPERADORES SUPREMOS", "imperadores"],
	["FÊNIX 2", "fenix_2"],
	["ESQUADRÃO CORVO", "ala"],
	["SINAL INTERCEPTADO", "ala"],
	["{ALA}", "ala"],
	["TENENTE {NOME}", "piloto"],
	["TALASSOR", "talassor"],
	["VESPA-RAINHA", "vespa_rainha"],
	["FRAGATA CORSÁRIA", "fragata_corsaria"],
	["OLHO DA NEBULOSA", "olho_nebulosa"],
	["GRANDE SOLDADOR", "grande_soldador"],
	["ENCOURAÇADO FORNALHA", "encouracado_fornalha"],
	["IGNAR", "ignar"],
	["COMETA-FORTALEZA", "cometa_fortaleza"],
	["BÓREA", "borea"],
	["ARRAIA DE PLASMA", "arraia_plasma"],
	["KHEPRAX", "kheprax"],
	["HIDRA DE CRISTAL", "hidra_cristal"],
	["ARQUITETO", "arquiteto"],
	["ARAUTO SUPREMO", "arauto_supremo"],
	["CAPITÃ SALAZAR", "salazar"],
	["SENSORES", "computador"],
	["SINAL DA TEG", "computador"],
	["RESGATE DE EMERGÊNCIA", "computador"],
	["SIMULADOR DA TEG", "computador"],
]

## Busto de cada personagem (quando não é o próprio id).
const BUSTOS := {"imperadores": "imperador_1"}

## Cor de cada personagem: contraluz, fundo e tinta do holograma.
const CORES := {
	"vega": Color(0.45, 0.72, 1.0),
	"lira": Color(0.35, 1.0, 0.72),
	"piloto": Color(0.38, 0.62, 1.0),
	"ala": Color(1.0, 0.62, 0.28),
	"imperadores": Color(1.0, 0.32, 0.22),
	"imperador_1": Color(1.0, 0.3, 0.22),
	"imperador_2": Color(1.0, 0.78, 0.3),
	"imperador_3": Color(0.7, 0.45, 1.0),
}
const COR_PADRAO := Color(0.45, 0.85, 1.0)

var quem := ""
## Personagem mostrado (como em FALANTES): a boca segue Game.voz quando é ele quem fala.
var id_fala := ""
var _vp: SubViewport
var _tela: TextureRect
var _mundo: Node3D
var _busto: Node3D
var _cam: Camera3D
var _chave: DirectionalLight3D
var _preench: DirectionalLight3D
var _contraluz: DirectionalLight3D
var _contraluz2: DirectionalLight3D
var _mat_fundo: ShaderMaterial
var _mat_ceu: ShaderMaterial
var _falando := false
var _t := 0.0
var _liga := 1.0
var _mat: ShaderMaterial


func _init() -> void:
	custom_minimum_size = TAMANHO
	size = TAMANHO
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_construir()


func _construir() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	# fundo opaco: com fundo transparente o Godot desliga o espalhamento
	# subsuperficial (SSS) e a pele vira plástico de manequim
	_vp.transparent_bg = false
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.use_debanding = true
	_vp.size = Vector2i(TAMANHO * SUPERAMOSTRA)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_tela = TextureRect.new()
	_tela.texture = _vp.get_texture()
	_tela.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tela.stretch_mode = TextureRect.STRETCH_SCALE
	_tela.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_tela.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tela.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_tela)
	_mundo = Node3D.new()
	_vp.add_child(_mundo)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.36, 0.42)
	env.ambient_light_energy = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 0.05
	env.ssao_intensity = 1.4
	env.ssao_power = 1.3
	# reflexos: um "céu" de estúdio só para o especular do ambiente (o fundo
	# continua de cor). A caixa de luz principal e as contraluzes aparecem como
	# brilhos largos na pele, nos lábios e nos olhos úmidos.
	var ceu := Sky.new()
	var shc := Shader.new()
	shc.code = SHADER_CEU
	_mat_ceu = ShaderMaterial.new()
	_mat_ceu.shader = shc
	ceu.sky_material = _mat_ceu
	ceu.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = ceu
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	_mundo.add_child(we)
	# luz de estúdio. O rosto olha para -Z; a câmera fica à frente, um pouco à esquerda.
	# principal: quente, alta, do lado da câmera (sombra suave sob o nariz e o queixo)
	_chave = DirectionalLight3D.new()
	_chave.light_color = Color(1.0, 0.93, 0.85)
	_chave.light_energy = 2.2
	_chave.shadow_enabled = true
	_chave.shadow_blur = 1.5
	_chave.directional_shadow_max_distance = 3.0
	_mundo.add_child(_chave)
	_chave.look_at_from_position(Vector3(-1.15, 0.8, -1.05), Vector3.ZERO)
	# preenchimento: do outro lado, baixo e fraco (abre as sombras sem achatar)
	_preench = DirectionalLight3D.new()
	_preench.light_color = Color(0.82, 0.88, 1.0)
	_preench.light_energy = 0.38
	_mundo.add_child(_preench)
	_preench.look_at_from_position(Vector3(1.2, 0.05, -1.0), Vector3.ZERO)
	# contraluz na cor do personagem: recorta cabelo, orelha e ombro
	_contraluz = DirectionalLight3D.new()
	_contraluz.light_energy = 3.2
	_mundo.add_child(_contraluz)
	_contraluz.look_at_from_position(Vector3(1.0, 0.7, 1.3), Vector3.ZERO)
	_contraluz2 = DirectionalLight3D.new()
	_contraluz2.light_energy = 1.4
	_mundo.add_child(_contraluz2)
	_contraluz2.look_at_from_position(Vector3(-1.3, 0.35, 1.0), Vector3.ZERO)
	_cam = Camera3D.new()
	_cam.fov = 21.0
	_cam.near = 0.05
	_cam.far = 20.0
	_mundo.add_child(_cam)
	_cam.current = true
	# fundo do estúdio: degradê na cor do personagem com grade fina de holograma
	var fundo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.4, 2.4)
	fundo.mesh = q
	var shf := Shader.new()
	shf.code = SHADER_FUNDO
	_mat_fundo = ShaderMaterial.new()
	_mat_fundo.shader = shf
	fundo.material_override = _mat_fundo
	fundo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cam.add_child(fundo)
	fundo.position = Vector3(0, 0, -4.0)
	# acabamento de holograma sobre a imagem
	var sh := Shader.new()
	sh.code = SHADER_HOLO
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_tela.material = _mat
	_pintar(COR_PADRAO)


## Mostra o busto de 'id' (um personagem de FALANTES ou um id de busto).
## Devolve false se o modelo não existir.
func mostrar(id: String, capacete := false) -> bool:
	var papel := ""
	var alvo: String = BUSTOS.get(id, id)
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
		id_fala = id
		_busto.set("voz_id", id)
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
	id_fala = id
	_busto = b
	_mundo.add_child(b)
	b.set("voz_id", id)
	b.set("olhar_alvo", _cam)
	_enquadrar(alvo)
	_pintar(CORES.get(id, CORES.get(alvo, COR_PADRAO)))
	if _busto.has_method("falar"):
		_busto.call("falar", _falando)
	_liga = 0.0
	visible = true
	return true


## Boca sem a Voz (sílabas aleatórias), para quando ninguém fala pela Voz.
## Com Game.voz falando como este personagem, a boca segue a fala sozinha.
func falar(ativo: bool) -> void:
	_falando = ativo
	if _busto != null and _busto.has_method("falar"):
		_busto.call("falar", ativo)


## O busto montado (um ModelosPovos.Vivo), para testes.
func busto() -> Node3D:
	return _busto


func _pintar(cor: Color) -> void:
	_contraluz.light_color = cor.lerp(Color.WHITE, 0.25)
	_contraluz2.light_color = cor.lerp(Color.WHITE, 0.45)
	_mat_fundo.set_shader_parameter("cor", cor)
	_mat_ceu.set_shader_parameter("cor", cor)
	_mat.set_shader_parameter("tinta", cor)


func _enquadrar(id: String) -> void:
	# do alto da cabeça ao começo do peito, num leve três-quartos
	var cab: Node3D = _busto.get_meta("cabeca") if _busto.has_meta("cabeca") else null
	var e := 1.0
	if cab != null:
		e = maxf(0.8, -cab.position.y / 0.145)
	var alvo := Vector3(0.0, -0.028 * e, -0.05 * e)
	var ang := deg_to_rad(-14.0)
	var dist := (1.02 if id.ends_with("_capacete") else 0.95) * e
	# look_at_from_position funciona mesmo antes de o retrato entrar na árvore
	_cam.look_at_from_position(alvo + Vector3(sin(ang), 0.07, -cos(ang)) * dist, alvo, Vector3.UP)


## Quem fala numa transmissão, pelo título ("" = ninguém com voz): veja FALANTES.
static func id_do_titulo(titulo: String) -> String:
	var t := titulo.to_upper()
	if t.strip_edges() == "":
		return ""
	var nome := ""
	var ala := ""
	var ml := Engine.get_main_loop()
	var g: Node = (ml as SceneTree).root.get_node_or_null("Game") if ml is SceneTree else null
	if g != null and g.has_method("nome_piloto"):
		nome = str(g.call("nome_piloto")).to_upper().strip_edges()
		ala = str(g.call("nome_ala")).to_upper().strip_edges()
	for par in FALANTES:
		var trecho: String = par[0]
		if t.contains(trecho):
			return par[1]
		if trecho.contains("{"):
			if (trecho.contains("{NOME}") and nome == "") or (trecho.contains("{ALA}") and ala == ""):
				continue
			if t.contains(trecho.replace("{NOME}", nome).replace("{ALA}", ala)):
				return par[1]
	return ""


func _game() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("Game")
	return null


func _process(delta: float) -> void:
	var ativo := is_visible_in_tree()
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if ativo else SubViewport.UPDATE_DISABLED
	if _busto != null:
		_busto.set("animar", ativo)
	if not ativo:
		return
	_t += delta
	_liga = minf(1.0, _liga + delta / 0.35)
	_mat.set_shader_parameter("tempo", _t)
	_mat.set_shader_parameter("liga", _liga)
	# resolução interna: SUPERAMOSTRA × os pixels reais da tela (a interface
	# escala com a janela)
	var esc := get_screen_transform().get_scale()
	var alvo := Vector2i((size * esc * SUPERAMOSTRA).round())
	alvo = alvo.clamp(Vector2i(64, 64), Vector2i(1400, 1600))
	if absi(alvo.x - _vp.size.x) > 4 or absi(alvo.y - _vp.size.y) > 4:
		_vp.size = alvo


## Fundo do estúdio (atrás do busto, preso à câmera).
const SHADER_FUNDO := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(0.45, 0.85, 1.0);
void fragment() {
	vec2 p = UV - vec2(0.5, 0.42);
	float r = length(p * vec2(1.0, 1.15));
	vec3 c = mix(vec3(0.02, 0.04, 0.06), vec3(0.004, 0.008, 0.014), smoothstep(0.0, 0.55, r));
	c += cor * 0.07 * exp(-r * r * 9.0);
	vec2 g = abs(fract(UV * vec2(30.0, 30.0)) - 0.5);
	c += cor * 0.02 * step(0.46, max(g.x, g.y)) * (1.0 - smoothstep(0.2, 0.6, r));
	ALBEDO = c;
}
"""

## Céu do estúdio (só reflexos): escuro, com a caixa de luz principal (alta,
## à esquerda de quem vê, do lado da câmera) e duas faixas de contraluz na cor
## do personagem atrás.
const SHADER_CEU := """
shader_type sky;
uniform vec3 cor : source_color = vec3(0.45, 0.85, 1.0);
void sky() {
	vec3 d = EYEDIR;
	vec3 c = mix(vec3(0.012, 0.014, 0.018), vec3(0.07, 0.075, 0.085), smoothstep(-0.4, 0.9, d.y));
	float k = dot(d, normalize(vec3(-1.15, 0.8, -1.05)));
	c += vec3(1.0, 0.94, 0.86) * 0.7 * smoothstep(0.9, 0.96, k);
	c += vec3(0.8, 0.86, 1.0) * 0.25 * smoothstep(0.85, 0.95, dot(d, normalize(vec3(1.2, 0.05, -1.0))));
	c += cor * 0.7 * smoothstep(0.88, 0.96, dot(d, normalize(vec3(1.0, 0.7, 1.3))));
	c += mix(cor, vec3(1.0), 0.45) * 0.35 * smoothstep(0.88, 0.96, dot(d, normalize(vec3(-1.3, 0.35, 1.0))));
	COLOR = c;
}
"""

## Holograma discreto: linhas finas, tremulação leve, moldura e a abertura
## do canal (do meio para as bordas) quando o retrato liga.
const SHADER_HOLO := """
shader_type canvas_item;
uniform float tempo = 0.0;
uniform float liga = 1.0;
uniform vec4 tinta : source_color = vec4(0.45, 0.85, 1.0, 1.0);
float h(float x) { return fract(sin(x * 127.1) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	// raro deslize horizontal (interferência)
	float faixa = step(0.985, h(floor(tempo * 7.0))) * step(abs(uv.y - h(floor(tempo * 7.0) + 3.0)), 0.025);
	uv.x += faixa * 0.008;
	vec3 cor = texture(TEXTURE, uv).rgb;
	// tinta leve do holograma e linhas finas na resolução da tela
	cor = mix(cor, cor * tinta.rgb * 1.2, 0.07);
	cor *= 0.97 + 0.03 * sin(FRAGCOORD.y * 2.1 + tempo * 5.0);
	cor *= 0.985 + 0.015 * sin(tempo * 23.0) * sin(tempo * 7.3);
	// vinheta, moldura fina e cantos marcados
	vec2 d = abs(UV - 0.5) * 2.0;
	cor *= 1.0 - 0.22 * pow(max(d.x, d.y), 4.0);
	vec2 pd = fwidth(UV) * 2.0;
	float borda = max(step(1.0 - pd.x * 1.5, d.x), step(1.0 - pd.y * 1.5, d.y));
	cor = mix(cor, tinta.rgb, borda * 0.55);
	float canto = step(0.86, d.x) * step(0.86, d.y) * max(step(1.0 - pd.x * 3.5, d.x), step(1.0 - pd.y * 3.5, d.y));
	cor = mix(cor, tinta.rgb * 1.3, canto);
	// ligando: o canal abre do meio para as bordas, com um traço de luz
	float abre = step(d.y, liga * 1.02);
	cor += tinta.rgb * exp(-pow((d.y - liga) * 25.0, 2.0)) * (1.0 - liga) * 2.5;
	COLOR = vec4(cor * abre, 0.96 * abre);
}
"""

class_name Prologo
extends Node3D
## =============================================================================
##  Cinemáticas do Modo História do GALÁXIA X.
##
##  roteiro = "prologo"  → Capítulo I  — A TROPA
##    1. O Sistema Ártemis e a Tropa de Exploração Galáctica (TEG).
##    2. A Legião Ferrum saindo das fornalhas de Ferrum.
##    3. Talassor erguendo-se no abismo de Nerídia.
##    4. Sala de briefing da TEG: os tiranos em holograma.
##    5. Estação Aurora: a Almirante Vega entrega a X-1 ao protagonista.
##
##  roteiro = "ataque"   → Capítulo II — GUERRA INTERGALÁCTICA (depois de Ferrum)
##    1. A Estação Aurora comemora a vitória.
##    2. Uma fenda se abre sobre Nerídia: chega a Armada Suprema.
##    3. A Aurora sob ataque.
##    4. Os Imperadores Supremos aparecem em todos os canais.
##    5. A fuga da X-1: o ala fica para trás e some dos radares.
##
##  Faixas de cinema, narração digitada (com quem fala) e cartão de capítulo.
##  START / A pula direto para o cartão.
## =============================================================================

const VEL_TEXTO := 36.0  # caracteres por segundo

## falas: [segundo, texto, quem (opcional)]. "{masc|fem}" segue o piloto escolhido.
const ROTEIROS := {
	"prologo": {
		"cartao": ["C A P Í T U L O   I", "A TROPA", "Nerídia — liberte o povo do mar e derrube o Rei dos Mares"],
		"destino": "neridia",
		"planos": [
			{"id": "artemis", "local": "SISTEMA ÁRTEMIS", "sub": "ANO 3127 DA ERA ESTELAR", "dur": 11.0,
				"falas": [[0.8, "Sistema Ártemis. Sete mundos em volta de uma estrela antiga — e, entre eles, a Tropa de Exploração Galáctica: a TEG, que mapeia, socorre e mantém a paz."]]},
			{"id": "ferrum", "local": "FERRUM", "sub": "O MUNDO-FÁBRICA", "dur": 10.5,
				"falas": [[0.6, "Até que as fornalhas de Ferrum acenderam sozinhas. O Grande Soldador forjou a Legião: um exército de máquinas que nunca dorme e nunca para de minerar."]]},
			{"id": "abismo", "local": "NERÍDIA", "sub": "ABISMO AZUL · 4.000 M", "dur": 12.0,
				"falas": [[0.8, "Mundo após mundo, tiranos tomaram o poder. No abismo de Nerídia, o titã Talassor ergueu seu tridente e se proclamou Rei dos Mares."]]},
			{"id": "briefing", "local": "SALA DE BRIEFING", "sub": "COMANDO DA TEG · ESTAÇÃO AURORA", "dur": 15.0,
				"falas": [[0.7, "Na Estação Aurora, a TEG estudava cada um deles: o Rei dos Mares, a Imperatriz da Colmeia, o Grande Soldador. Povos inteiros trancados em prisões."],
					[8.0, "Para o Comando, eram rebeliões isoladas. Ninguém perguntou de onde vinha tanto poder."]]},
			{"id": "aurora", "local": "ESTAÇÃO AURORA", "sub": "BASE DA TEG · ÓRBITA DE NERÍDIA", "dur": 17.5,
				"falas": [[0.8, "A Almirante Vega convocou a dupla de ases do Esquadrão Corvo: {NOME} e {ALA}. A {ele|ela}, entregou o protótipo X-1."],
					[8.4, "Tenente {NOME}, a TEG conta com você. Nerídia primeiro — e traga aquele povo de volta à luz.", "ALMIRANTE VEGA"]]},
		],
	},
	"ataque": {
		"cartao": ["C A P Í T U L O   I I", "GUERRA INTERGALÁCTICA", "A Armada Suprema ocupa Ártemis — reúna a TEG e siga para Ígnea"],
		"destino": "ferrum",
		"planos": [
			{"id": "festa", "local": "ESTAÇÃO AURORA", "sub": "UM DIA DEPOIS DE FERRUM", "dur": 11.0,
				"falas": [[0.8, "Ferrum estava livre. Pela primeira vez em meses, a Estação Aurora comemorava — e o Comando dava a crise de Ártemis por encerrada."]]},
			{"id": "fenda", "local": "ÓRBITA DE NERÍDIA", "sub": "ALERTA MÁXIMO", "dur": 13.0,
				"falas": [[0.8, "Então o céu se rasgou. Sobre Nerídia abriu-se uma fenda — e dela saiu uma frota que nenhum radar de Ártemis conhecia."]]},
			{"id": "ataque", "local": "ESTAÇÃO AURORA", "sub": "SOB ATAQUE", "dur": 12.0,
				"falas": [[0.8, "A Armada Suprema atacou sem aviso. Em minutos, todas as bases da TEG em Ártemis estavam em chamas."]]},
			{"id": "imperadores", "local": "TRANSMISSÃO EM TODOS OS CANAIS", "sub": "ORIGEM: GALÁXIA X", "dur": 18.0,
				"falas": [[0.8, "\"Tropa de Exploração Galáctica. Vocês derrubaram nossos tiranos e chamaram isso de paz.\"", "IMPERADORES SUPREMOS"],
					[6.2, "\"O Rei dos Mares, a Colmeia, o Soldador: todos serviam a nós. Cada mundo desta galáxia nos pertence — e quem não se ajoelha, queima.\"", "IMPERADORES SUPREMOS"],
					[12.6, "Os Imperadores Supremos. Por trás de cada tirano, sempre estiveram eles."]]},
			{"id": "fuga", "local": "X-1", "sub": "FUGA DA ESTAÇÃO AURORA", "dur": 16.0,
				"falas": [[0.6, "{NOME}, a Aurora está perdida! Saia daí agora — a Esperança vai recolher os sobreviventes!", "ALMIRANTE VEGA"],
					[5.6, "Vai na frente, {NOME}! Eu seguro os caças deles e te alcanço lá fora!", "TENENTE {ALA}"],
					[10.8, "Foi a última transmissão de {ALA}. A Aurora caiu — e a guerra tinha começado."]]},
		],
	},
}

## Holograma em alta definição: relevo, vincos e arestas acesos, varredura
## fina na tela e só a face da frente (pré-passe de profundidade).
const SHADER_HOLO := """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_prepass_alpha, shadows_disabled, fog_disabled;
float q2(float x) { return x * x; }
uniform vec3 cor : source_color = vec3(0.3, 0.8, 1.0);
uniform float intensidade = 1.0;
varying vec3 p_mundo;
void vertex() {
	p_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float ndv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 3.0);
	float forma = clamp(dot(NORMAL, normalize(vec3(0.35, 0.8, 0.5))), 0.0, 1.0);
	float vinco = clamp(length(fwidth(NORMAL)) * 5.0, 0.0, 1.0);
	float scan = 0.72 + 0.28 * step(0.5, fract(FRAGCOORD.y / 3.0));
	float faixa = exp(-q2(fract(p_mundo.y * 0.07 - TIME * 0.22) - 0.5) * 260.0);
	float pisca = 0.92 + 0.08 * sin(TIME * 41.0) * sin(TIME * 11.0);
	float c = 0.025 + forma * forma * 0.3 + fres * 1.2 + vinco * 0.85 + faixa * 0.55;
	ALBEDO = cor * c * scan * pisca * intensidade;
	ALPHA = 1.0;
}
"""

const SHADER_MESA := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
float q2(float x) { return x * x; }
uniform vec3 cor : source_color = vec3(0.3, 0.8, 1.0);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float aneis = exp(-q2((fract(r * 6.0 - TIME * 0.15) - 0.5) * 9.0)) * 0.35;
	float borda = exp(-q2((r - 0.95) * 70.0)) * 1.6 + exp(-q2((r - 0.9) * 140.0)) * 0.6;
	float marcas = step(0.92, fract(ang / 6.2831853 * 72.0)) * smoothstep(0.84, 0.86, r) * step(r, 0.88);
	float grade = (step(0.97, fract(p.x * 14.0)) + step(0.97, fract(p.y * 14.0))) * 0.12;
	float c = (aneis + grade) * smoothstep(1.0, 0.6, r) + borda + marcas;
	ALBEDO = cor * c * step(r, 1.0);
}
"""

const SHADER_ANEL := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 cor : source_color = vec3(0.35, 0.8, 1.0);
uniform float energia = 0.3;
void fragment() {
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.4);
	ALBEDO = cor * energia * (0.5 + fres * 1.5);
}
"""

## A fenda no espaço: um rasgo serrilhado de luz que se abre.
const SHADER_FENDA := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
float q2(float x) { return x * x; }
uniform float abertura = 0.0;
uniform vec3 cor_a : source_color = vec3(0.55, 0.22, 1.0);
uniform vec3 cor_b : source_color = vec3(1.0, 0.88, 1.0);
float h(float n) { return fract(sin(n) * 43758.5453); }
float ruido(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(h(i), h(i + 1.0), f); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float perfil = max(1.0 - q2(p.y), 0.0);
	float desvio = (ruido(p.y * 7.0) - 0.5) * 0.22 + (ruido(p.y * 29.0 + 3.0) - 0.5) * 0.07;
	float serra = abs(fract(p.y * 23.0) - 0.5) * 0.06;
	float largura = abertura * 0.13 * perfil + serra * abertura * perfil;
	float d = abs(p.x - desvio);
	float nucleo = 1.0 - smoothstep(largura * 0.4, largura + 0.004, d);
	float halo = exp(-d / (largura * 2.2 + 0.012)) * perfil;
	float fios = step(0.93, ruido(p.y * 80.0 + TIME * 9.0)) * exp(-d * 40.0) * perfil;
	float janela = (1.0 - smoothstep(0.8, 1.0, abs(p.x))) * (1.0 - smoothstep(0.9, 1.0, abs(p.y)));
	vec3 c = cor_a * halo * 0.9 + cor_b * nucleo * 2.6 + vec3(0.8, 0.6, 1.0) * fios * 1.5;
	ALBEDO = c * janela * smoothstep(0.0, 0.04, abertura);
}
"""

var roteiro := "prologo"

var _planos: Array = []
var _we: WorldEnvironment
var _camera: Camera3D
var _raiz: Node3D
var _animar: Callable
var _plano := -1
var _t_plano := 0.0
var _trocando := false
var _encerrando := false
var _t_total := 0.0
var _sh_holo: Shader

# interface
var _barra_cima: ColorRect
var _barra_baixo: ColorRect
var _preto: ColorRect
var _narracao: Label
var _quem: Label
var _local: Label
var _sub: Label
var _linha_local: ColorRect
var _dica: Label
var _cartao: Control
var _fala_atual := -1
var _tique := 0
var _quad_brilho: QuadMesh
var _mat_motor: StandardMaterial3D


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if not ROTEIROS.has(roteiro):
		roteiro = "prologo"
	_planos = ROTEIROS[roteiro]["planos"]
	_sh_holo = Shader.new()
	_sh_holo.code = SHADER_HOLO
	_we = WorldEnvironment.new()
	add_child(_we)
	_camera = Camera3D.new()
	_camera.fov = 50.0
	_camera.near = 0.1
	_camera.far = 30000.0
	add_child(_camera)
	_camera.make_current()
	_montar_interface()
	Game.sfx.tocar_ambiente("espaco")
	# depuração: --plano=N começa direto no plano N
	_ir_para(clampi(int(Game.args.get("plano", "0")), 0, _planos.size() - 1))


# -----------------------------------------------------------------------------
#  Controle dos planos
# -----------------------------------------------------------------------------
func _ir_para(i: int) -> void:
	_trocando = true
	if _plano >= 0:
		var tw := create_tween()
		tw.tween_property(_preto, "color:a", 1.0, 0.45)
		await tw.finished
	if _encerrando:
		return
	if is_instance_valid(_raiz):
		_raiz.queue_free()
	_plano = i
	_t_plano = 0.0
	_fala_atual = -1
	_narracao.text = ""
	_quem.text = ""
	_camera.fov = 50.0
	_raiz = Node3D.new()
	add_child(_raiz)
	var d: Dictionary = _planos[i]
	match str(d["id"]):
		"artemis":
			_animar = _montar_artemis(_raiz)
		"ferrum":
			_animar = _montar_ferrum(_raiz)
		"abismo":
			_animar = _montar_abismo(_raiz)
		"briefing":
			_animar = _montar_briefing(_raiz)
		"aurora":
			_animar = _montar_aurora(_raiz)
		"festa":
			_animar = _montar_festa(_raiz)
		"fenda":
			_animar = _montar_fenda(_raiz)
		"ataque":
			_animar = _montar_ataque(_raiz)
		"imperadores":
			_animar = _montar_imperadores(_raiz)
		"fuga":
			_animar = _montar_fuga(_raiz)
	_animar.call(0.0, 0.0)
	_local.text = str(d["local"])
	_sub.text = str(d["sub"])
	_local.modulate.a = 0.0
	_sub.modulate.a = 0.0
	_linha_local.scale.x = 0.0
	# deixa alguns quadros para o primeiro desenho (sem engasgo no fade)
	for k in 3:
		await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(_preto, "color:a", 0.0, 0.8)
	_trocando = false


func _process(delta: float) -> void:
	_t_total += delta
	if _encerrando or _plano < 0:
		return
	_t_plano += delta
	var d: Dictionary = _planos[_plano]
	var dur := float(d["dur"])
	if _animar.is_valid():
		_animar.call(_t_plano, clampf(_t_plano / dur, 0.0, 1.0))
	# faixas de cinema
	var k := clampf(_t_total / 1.4, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	_barra_cima.anchor_bottom = 0.11 * k
	_barra_baixo.anchor_top = 1.0 - 0.13 * k
	# local / data no canto
	var a := clampf((_t_plano - 0.4) / 0.6, 0.0, 1.0) * clampf((dur - _t_plano) / 0.6, 0.0, 1.0)
	_local.modulate.a = a
	_sub.modulate.a = a * 0.8
	_linha_local.scale.x = clampf((_t_plano - 0.2) / 0.7, 0.0, 1.0)
	# narração digitada
	var falas: Array = d["falas"]
	for j in range(falas.size() - 1, -1, -1):
		if _t_plano >= float(falas[j][0]):
			if j != _fala_atual:
				_fala_atual = j
				_narracao.text = Game.txt(str(falas[j][1]))
				_quem.text = Game.txt(str(falas[j][2])).to_upper() if (falas[j] as Array).size() > 2 else ""
				_narracao.visible_characters = 0
			var n := int((_t_plano - float(falas[j][0])) * VEL_TEXTO)
			if n != _narracao.visible_characters and n <= _narracao.text.length():
				_tique += 1
				if _tique % 3 == 0:
					Game.sfx.tocar("tink", -34.0, 0.2)
			_narracao.visible_characters = n
			break
	var fim := clampf((dur - _t_plano) / 0.5, 0.0, 1.0)
	_narracao.modulate.a = fim
	_quem.modulate.a = fim * 0.9
	_dica.modulate.a = clampf((_t_total - 2.0) / 1.0, 0.0, 0.55)
	if _t_plano >= dur and not _trocando:
		if _plano + 1 < _planos.size():
			_ir_para(_plano + 1)
		else:
			_mostrar_cartao()


func _unhandled_input(event: InputEvent) -> void:
	if _encerrando or _t_total < 1.0:
		return
	if event.is_action_pressed("pausar") or event.is_action_pressed("ui_accept") or event.is_action_pressed("atirar"):
		get_viewport().set_input_as_handled()
		_mostrar_cartao()


# -----------------------------------------------------------------------------
#  Ambientes e utilidades
# -----------------------------------------------------------------------------
func _env_base() -> Environment:
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.08
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.05
	return env


func _env_espaco(neb_a: Color, neb_b: Color, semente: Vector3, intensidade: float = 1.2) -> Environment:
	var env := _env_base()
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_espaco", {
		"cor_nebula_a": neb_a, "cor_nebula_b": neb_b,
		"intensidade_nebula": intensidade, "semente": semente, "mostrar_sol": 0.0,
	})
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = ceu
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.24, 0.36)
	env.ambient_light_energy = 0.45
	Game.ajustar_ambiente(env)
	return env


func _env_sala(cor_ambiente: Color) -> Environment:
	var env := _env_base()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.006, 0.012)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = cor_ambiente
	env.ambient_light_energy = 0.3
	env.glow_intensity = 1.1
	env.glow_bloom = 0.1
	env.glow_hdr_threshold = 1.0
	env.set_meta("quer_ssr", true)
	Game.ajustar_ambiente(env)
	return env


func _sol(r: Node3D, dir_sol: Vector3, cor: Color, energia: float, sombra: bool = false) -> DirectionalLight3D:
	var s := DirectionalLight3D.new()
	s.light_color = cor
	s.light_energy = energia
	s.shadow_enabled = sombra
	r.add_child(s)
	s.look_at_from_position(Vector3.ZERO, -dir_sol.normalized(), Vector3.UP if absf(dir_sol.normalized().y) < 0.95 else Vector3.FORWARD)
	return s


func _estrela(r: Node3D, pos: Vector3, tamanho: float, energia: float = 5.0) -> void:
	var e := MeshInstance3D.new()
	e.mesh = Modelos.esfera(32)
	e.material_override = Shaders.material("estrela", {"energia": energia})
	e.scale = Vector3.ONE * tamanho
	e.position = pos
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(e)
	var c := MeshInstance3D.new()
	c.mesh = Modelos.quad()
	c.material_override = Shaders.material("corona", {"energia": 2.4})
	c.scale = Vector3.ONE * tamanho * 15.0
	c.position = pos
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(c)


func _planeta(r: Node3D, id: String, raio: float, pos: Vector3, pos_sol: Vector3, seg: int = 128, giro: float = 0.01) -> Planeta:
	var p := Planeta.new()
	p.id = id
	p.raio = raio
	p.segmentos = seg
	p.velocidade_rotacao = giro
	p.position = pos
	r.add_child(p)
	p.definir_sol((pos_sol - pos).normalized())
	return p


func _preparar_brilho(cor: Color) -> void:
	_quad_brilho = QuadMesh.new()
	_quad_brilho.size = Vector2(2.6, 2.6)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.25, Color(1, 1, 1, 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	_mat_motor = StandardMaterial3D.new()
	_mat_motor.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_motor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_motor.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_motor.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mat_motor.no_depth_test = false
	_mat_motor.albedo_texture = tex
	_mat_motor.albedo_color = cor * 3.0
	_mat_motor.disable_receive_shadows = true


func _brilho_motor(n: Node3D, z: float = 1.8) -> void:
	var motor := MeshInstance3D.new()
	motor.mesh = _quad_brilho
	motor.material_override = _mat_motor
	motor.position = Vector3(0, 0, z)
	motor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(motor)


func _chamas(nave: Node3D, forca: float) -> void:
	for c in nave.get_meta("chamas", []):
		var mi := c as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var f := forca * (1.0 + randf() * 0.3)
		mi.scale = Vector3(0.42 * (0.6 + forca * 0.4), 1.8 * f, 0.42 * (0.6 + forca * 0.4))
		mi.position.z = 2.76 + 0.9 * f


## Transformação de um descendente relativa a "no", subindo pelos pais
## (serve para modelos que ainda não entraram na árvore).
func _relativo(no: Node3D, filho: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var atual: Node = filho
	while atual != null and atual != no:
		if atual is Node3D:
			t = (atual as Node3D).transform * t
		atual = atual.get_parent()
	return t


## Caixa do modelo em coordenadas do próprio nó (dentro ou fora da árvore).
func _caixa(no: Node3D) -> AABB:
	var total := AABB()
	var primeiro := true
	var na_arvore := no.is_inside_tree()
	var inv := no.global_transform.affine_inverse() if na_arvore else Transform3D.IDENTITY
	for n in no.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var rel := (inv * mi.global_transform) if na_arvore else _relativo(no, mi)
		var a: AABB = rel * mi.get_aabb()
		if primeiro:
			total = a
			primeiro = false
		else:
			total = total.merge(a)
	return total


## Ajusta o modelo para ter a altura pedida, centrado na origem do pai.
func _enquadrar(no: Node3D, altura: float) -> void:
	var cx := _caixa(no)
	if cx.size.y <= 0.001:
		return
	var s := altura / cx.size.y
	no.scale = Vector3.ONE * s
	no.position -= (cx.position + cx.size * 0.5) * s


## Ajusta o modelo para que a maior dimensão tenha o tamanho pedido, centrado.
func _dimensionar(no: Node3D, tamanho: float) -> void:
	var cx := _caixa(no)
	var maior := maxf(cx.size.x, maxf(cx.size.y, cx.size.z))
	if maior <= 0.001:
		return
	var s := tamanho / maior
	no.scale = Vector3.ONE * s
	no.position -= (cx.position + cx.size * 0.5) * s


## Modelo de um módulo em alta definição; se ainda não existir, usa a reserva.
func _modelo(tipo: String, reserva: String) -> Node3D:
	var m: Variant = Modelos.do_modulo("criar", tipo)
	if m is Node3D:
		return m
	return Modelos.criar(reserva)


func _holografar(no: Node, cor: Color, intensidade: float = 1.0) -> void:
	var m := ShaderMaterial.new()
	m.shader = _sh_holo
	m.set_shader_parameter("cor", cor)
	m.set_shader_parameter("intensidade", intensidade)
	for n in no.find_children("*", "", true, false):
		if n is MeshInstance3D:
			(n as MeshInstance3D).material_override = m
			(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif n is Light3D or n is GPUParticles3D or n is CPUParticles3D:
			(n as Node3D).visible = false
	if no is MeshInstance3D:
		(no as MeshInstance3D).material_override = m


func _mesa(pai: Node3D, cor: Color, raio: float) -> void:
	var sh := Shader.new()
	sh.code = SHADER_MESA
	var disco := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(raio * 2.0, raio * 2.0)
	disco.mesh = q
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("cor", cor)
	disco.material_override = m
	disco.rotation_degrees = Vector3(-90, 0, 0)
	disco.position.y = 0.04
	disco.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(disco)


func _piso_espelhado(r: Node3D, tamanho: float) -> void:
	var piso := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(tamanho, tamanho)
	piso.mesh = pm
	var mp := StandardMaterial3D.new()
	mp.albedo_color = Color(0.02, 0.025, 0.032)
	mp.metallic = 0.0
	mp.roughness = 0.12
	piso.material_override = mp
	piso.position.y = -0.05
	r.add_child(piso)


## Projeção holográfica sobre uma mesa: devolve o pivô que gira.
func _projecao(r: Node3D, modelo: Node3D, pos: Vector3, cor: Color, altura: float, raio_mesa: float) -> Node3D:
	var base := Node3D.new()
	base.position = pos
	r.add_child(base)
	_mesa(base, cor, raio_mesa)
	var feixe := MeshInstance3D.new()
	var fm := QuadMesh.new()
	fm.size = Vector2(raio_mesa * 1.7, altura * 1.25)
	feixe.mesh = fm
	feixe.material_override = Shaders.material("raio_luz", {"cor": cor, "intensidade": 0.35})
	feixe.position = Vector3(0, altura * 0.62, 0)
	feixe.rotation_degrees = Vector3(0, 0, 180)
	base.add_child(feixe)
	var pivo := Node3D.new()
	pivo.position = Vector3(0, 0.6 + altura * 0.5, 0)
	base.add_child(pivo)
	pivo.add_child(modelo)
	_enquadrar(modelo, altura)
	_holografar(modelo, cor)
	return pivo


## Explosões em pontos aleatórios da superfície de um modelo grande.
func _explodir_em(r: Node3D, alvo: Node3D, tamanho: float) -> void:
	var cx := _caixa(alvo)
	if cx.size.length() < 0.01:
		return
	var p := cx.position + Vector3(randf() * cx.size.x, randf() * cx.size.y, randf() * cx.size.z)
	Efeitos.explosao(r, alvo.global_transform * p, tamanho)


# -----------------------------------------------------------------------------
#  PRÓLOGO 1. Sistema Ártemis e a TEG
# -----------------------------------------------------------------------------
func _montar_artemis(r: Node3D) -> Callable:
	_we.environment = _env_espaco(Color(0.45, 0.12, 0.6), Color(0.05, 0.35, 0.75), Vector3(2, 5, 1), 1.35)
	var pos_sol := Vector3(5200, 900, -4300)
	_sol(r, pos_sol, Color(1.0, 0.92, 0.8), 2.0)
	_estrela(r, pos_sol, 80.0, 5.0)
	var ner := _planeta(r, "neridia", 300.0, Vector3(-360, -110, -900), pos_sol, 160, 0.012)
	var ver := _planeta(r, "verdania", 340.0, Vector3(820, 160, -3000), pos_sol, 128, 0.01)
	var fer := _planeta(r, "ferrum", 310.0, Vector3(-1600, 380, -4700), pos_sol, 96, 0.01)
	var _ign := _planeta(r, "ignea", 260.0, Vector3(2600, -300, -7600), pos_sol, 64, 0.01)
	# patrulha da TEG cruzando o quadro
	_preparar_brilho(Color(0.35, 0.75, 1.0))
	var patrulha: Array = []
	for i in 5:
		var n := _modelo("teg_caca", "caca")
		r.add_child(n)
		n.scale = Vector3.ONE * 1.6
		_brilho_motor(n)
		patrulha.append([n, Vector3((i - 2) * 7.0, absf(i - 2) * -2.5, absf(i - 2) * 6.0)])
	var poeira := Efeitos.ambiente_particulas(Color(0.8, 0.85, 1.0, 0.25), 160, Vector3(60, 40, 60), 0.12, Vector3.ZERO)
	r.add_child(poeira)
	return func(t: float, k: float) -> void:
		var e := k * k * (3.0 - 2.0 * k)
		_camera.position = Vector3(lerpf(120.0, -60.0, e), lerpf(60.0, 15.0, e), lerpf(420.0, 140.0, e))
		var alvo := Vector3(lerpf(-160.0, 120.0, e), lerpf(-40.0, 60.0, e), -1800.0)
		_camera.look_at(alvo, Vector3.UP)
		_camera.rotate_object_local(Vector3.FORWARD, lerpf(0.04, -0.02, e))
		poeira.position = _camera.position + Vector3(0, 0, -30)
		ner.rotation.y = t * 0.02
		ver.rotation.y = t * 0.015
		fer.rotation.y = t * 0.01
		# a esquadrilha passa por baixo da câmera rumo a Nerídia
		var centro := _camera.position + Vector3(lerpf(-30.0, 10.0, e), -14.0, lerpf(40.0, -260.0, clampf((t - 2.0) / 8.0, 0.0, 1.0)))
		var dirv := (ner.position - centro).normalized()
		for p in patrulha:
			var no: Node3D = p[0]
			no.position = centro + (p[1] as Vector3)
			no.basis = Basis.looking_at(dirv, Vector3.UP).scaled(Vector3.ONE * 1.6)
			no.visible = t > 2.0


# -----------------------------------------------------------------------------
#  PRÓLOGO 2. Ferrum e a Legião
# -----------------------------------------------------------------------------
func _montar_ferrum(r: Node3D) -> Callable:
	var env := _env_espaco(Color(0.6, 0.12, 0.05), Color(0.35, 0.05, 0.08), Vector3(7, 1, 3), 0.9)
	env.ambient_light_color = Color(0.4, 0.22, 0.18)
	_we.environment = env
	var pos_sol := Vector3(3000, -600, -12000)
	_sol(r, pos_sol, Color(1.0, 0.75, 0.55), 2.4)
	_estrela(r, pos_sol, 150.0, 4.0)
	# luz das fornalhas refletida do planeta, vinda de baixo
	var forno := _sol(r, Vector3(0.1, -1.0, 0.4), Color(1.0, 0.38, 0.12), 1.1)
	forno.shadow_enabled = false
	_planeta(r, "ferrum", 1300.0, Vector3(0, -1700, -1400), pos_sol, 224, 0.004)
	_preparar_brilho(Color(1.0, 0.45, 0.15))
	# frota da Legião subindo do planeta
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var frota: Array = []
	var tipos := ["caca", "caca", "drone", "caca", "sentinela"]
	for i in 34:
		var tipo: String = tipos[i % tipos.size()]
		var n := Modelos.criar(tipo)
		r.add_child(n)
		var fila := i / 6
		var col := i % 6
		var ini := Vector3((col - 2.5) * 40.0 + rng.randf_range(-14, 14), -190.0 - fila * 18.0 + rng.randf_range(-10, 10), -620.0 - fila * 90.0 + rng.randf_range(-40, 40))
		var fim := Vector3((col - 2.5) * 16.0 + rng.randf_range(-6, 6), 6.0 + fila * 5.0 + rng.randf_range(-3, 3), 120.0 - fila * 40.0)
		var esc := 2.4 if tipo != "sentinela" else 3.6
		n.scale = Vector3.ONE * esc
		_brilho_motor(n)
		frota.append({"no": n, "ini": ini, "fim": fim, "esc": esc, "atraso": fila * 0.5 + rng.randf() * 0.4, "giro": rng.randf_range(-0.5, 0.5)})
	var rugiu := {"v": false}
	return func(t: float, k: float) -> void:
		var e := k * k * (3.0 - 2.0 * k)
		_camera.position = Vector3(lerpf(-14.0, 10.0, e), lerpf(4.0, 12.0, e), lerpf(40.0, 70.0, e))
		_camera.look_at(Vector3(lerpf(-20.0, 0.0, e), lerpf(-150.0, -60.0, e), -900.0), Vector3.UP)
		for f in frota:
			var no: Node3D = f["no"]
			var u := clampf((t - 1.2 - float(f["atraso"])) / 6.5, 0.0, 1.0)
			var uu := u * u * (3.0 - 2.0 * u)
			var ini: Vector3 = f["ini"]
			var fim: Vector3 = f["fim"]
			var p := ini.lerp(fim, uu) + Vector3(0, sin(uu * PI) * 60.0, 0)
			var dirv := (fim - ini).normalized() + Vector3(0, cos(uu * PI) * 0.3, 0)
			no.position = p
			no.visible = u > 0.0 and u < 1.0
			if dirv.length() > 0.1:
				no.basis = Basis.looking_at(dirv.normalized(), Vector3.UP)
				no.rotate_object_local(Vector3.FORWARD, float(f["giro"]) * sin(t * 1.3))
				no.scale = Vector3.ONE * float(f["esc"])
		if t > 3.0 and not rugiu["v"]:
			rugiu["v"] = true
			Game.sfx.tocar("braam", -10.0, 0.0)


# -----------------------------------------------------------------------------
#  PRÓLOGO 3. Talassor no abismo de Nerídia
# -----------------------------------------------------------------------------
func _montar_abismo(r: Node3D) -> Callable:
	Game.sfx.tocar_ambiente("oceano")
	var env := _env_base()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.018, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.12, 0.3, 0.42)
	env.ambient_light_energy = 0.42
	env.fog_enabled = true
	env.fog_light_color = Color(0.015, 0.08, 0.12)
	env.fog_density = 0.0085
	env.glow_intensity = 0.75
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.3
	env.set_meta("quer_ssao", true)
	Game.ajustar_ambiente(env)
	_we.environment = env
	# luz que desce da superfície distante + contraluz frio + luz da pérola
	var cima := _sol(r, Vector3(0.25, 1.0, -0.35), Color(0.55, 0.85, 1.0), 1.25, true)
	cima.directional_shadow_max_distance = 120.0
	var contra := _sol(r, Vector3(-0.3, 0.35, 1.0), Color(0.25, 0.75, 1.0), 1.6)
	contra.shadow_enabled = false
	var tita := Node3D.new()
	r.add_child(tita)
	var corpo := Modelos.chefe_rei_mar()
	tita.add_child(corpo)
	_enquadrar(corpo, 44.0)
	var perola := OmniLight3D.new()
	perola.light_color = Color(0.3, 0.9, 1.0)
	perola.light_energy = 1.6
	perola.omni_range = 26.0
	perola.position = Vector3(0, -2.0, -9.0)
	tita.add_child(perola)
	# poucos feixes de luz, irregulares, em profundidades diferentes
	var mat_raio := Shaders.material("raio_luz", {"cor": Color(0.45, 0.85, 1.0), "intensidade": 0.2})
	var feixes := [[-38.0, 26.0, 9.0, -12.0], [-12.0, 48.0, 16.0, -4.0], [9.0, 22.0, 6.0, 7.0], [30.0, 60.0, 20.0, 13.0], [52.0, 34.0, 8.0, 18.0]]
	for f in feixes:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(float(f[2]), 160.0)
		q.mesh = qm
		q.material_override = mat_raio
		q.position = Vector3(float(f[0]), 45.0, float(f[1]))
		q.rotation_degrees = Vector3(12.0, 180.0, float(f[3]))
		r.add_child(q)
	var neve := Efeitos.ambiente_particulas(Color(0.75, 0.92, 1.0, 0.45), 420, Vector3(40, 30, 40), 0.07, Vector3(0, -0.12, 0))
	r.add_child(neve)
	# bolhas-prisão ao longe, brilhando no escuro
	for i in 5:
		var b := Modelos.capsula("oceano")
		var a := -2.2 + i * 1.1
		b.position = Vector3(sin(a) * 95.0, -8.0 + (i % 2) * 14.0, cos(a) * 95.0 + 40.0)
		b.scale = Vector3.ONE * 1.4
		r.add_child(b)
	var soou := {"v": false}
	return func(t: float, k: float) -> void:
		var e := k * k * (3.0 - 2.0 * k)
		tita.position = Vector3(0, lerpf(-12.0, 0.0, e), 0)
		tita.rotation.y = sin(t * 0.25) * 0.08
		# frente do titã = -Z: a câmera fica à frente, baixa, olhando para cima
		_camera.position = Vector3(lerpf(9.0, -4.0, e), lerpf(-20.0, -13.0, e), lerpf(-78.0, -50.0, e))
		_camera.look_at(Vector3(0, lerpf(2.0, 10.0, e), 0), Vector3.UP)
		neve.position = _camera.position + Vector3(0, 0, 25)
		perola.light_energy = 1.5 + sin(t * 2.0) * 0.3
		if t > 2.2 and not soou["v"]:
			soou["v"] = true
			Game.sfx.tocar("braam", -6.0, 0.0)


# -----------------------------------------------------------------------------
#  PRÓLOGO 4. Sala de briefing da TEG: os tiranos em holograma
# -----------------------------------------------------------------------------
func _montar_briefing(r: Node3D) -> Callable:
	Game.sfx.tocar_ambiente("espaco")
	Game.sfx.tocar("alerta", -18.0, 0.0)
	_we.environment = _env_sala(Color(0.1, 0.16, 0.24))
	_piso_espelhado(r, 140.0)
	# só esculturas em alta definição: o chefe esculpido, ou, enquanto ele não
	# existir, um soldado esculpido da mesma tropa (nunca o modelo procedural)
	var projecoes: Array = []
	var centro := _projecao(r, Modelos.chefe_rei_mar(), Vector3(0, 0, -3.0), Color(0.3, 0.8, 1.0), 10.5, 4.4)
	projecoes.append(centro)
	var colmeia := _hd_chefe("vespa", "vespa")
	if colmeia:
		projecoes.append(_projecao(r, colmeia, Vector3(-10.0, 0, 0.5), Color(1.0, 0.42, 0.3), 6.5, 3.4))
	var legiao := _hd_chefe("soldador", "robo")
	if legiao:
		projecoes.append(_projecao(r, legiao, Vector3(10.0, 0, 0.5), Color(1.0, 0.62, 0.22), 7.0, 3.4))
	# protagonista e ala, de costas, estudando os tiranos (se já esculpidos)
	for par in [[Game.piloto(), -1.3, 0.22], [Game.ala(), 1.3, -0.3]]:
		var corpo: Variant = Modelos.do_modulo("corpo", str(Game.PILOTOS[str(par[0])]["corpo"]))
		if corpo is Node3D:
			var suporte := Node3D.new()
			suporte.position = Vector3(float(par[1]), 0.0, 12.5)
			# corpos esculpidos olham para -Z: assim ficam de costas, voltados aos hologramas
			suporte.rotation.y = float(par[2])
			r.add_child(suporte)
			suporte.add_child(corpo as Node3D)
			_pousar(corpo as Node3D, 1.8 if str(par[0]) == "homem" else 1.7)
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.45, 0.7, 1.0)
	luz.light_energy = 1.2
	luz.omni_range = 30.0
	luz.position = Vector3(0, 8, 6)
	r.add_child(luz)
	return func(t: float, k: float) -> void:
		var e := k * k * (3.0 - 2.0 * k)
		_camera.fov = 50.0
		_camera.position = Vector3(lerpf(-5.0, 5.0, e), lerpf(4.6, 5.6, e), lerpf(27.0, 21.5, e))
		_camera.look_at(Vector3(lerpf(-1.5, 1.5, e), 4.8, -1.0), Vector3.UP)
		for i in projecoes.size():
			(projecoes[i] as Node3D).rotation.y = t * 0.3 + i * 2.1
		luz.light_energy = 1.1 + 0.2 * sin(t * 37.0) * sin(t * 7.0)


## Escala um corpo para a altura pedida e apoia os pés no chão (y = 0).
func _pousar(no: Node3D, altura: float) -> void:
	var cx := _caixa(no)
	if cx.size.y <= 0.001:
		return
	var s := altura / cx.size.y
	no.scale = Vector3.ONE * s
	no.position = Vector3(-(cx.position.x + cx.size.x * 0.5) * s, -cx.position.y * s, -(cx.position.z + cx.size.z * 0.5) * s)


## Chefe esculpido do módulo HD; senão, um inimigo esculpido da mesma tropa.
func _hd_chefe(chefe: String, tropa: String) -> Node3D:
	var c: Variant = Modelos.do_modulo("chefe", chefe)
	if c is Node3D:
		# no holograma o chefe aparece sem a bolha de escudo (ela é só da luta)
		var esc: Variant = (c as Node3D).get_meta("escudo") if (c as Node3D).has_meta("escudo") else null
		if esc is Node3D:
			(esc as Node3D).visible = false
		return c
	var m: Variant = Modelos.do_modulo("criar", tropa)
	if m is Node3D:
		return m
	return null


# -----------------------------------------------------------------------------
#  PRÓLOGO 5. Estação Aurora: lançamento da X-1
# -----------------------------------------------------------------------------
func _montar_aurora(r: Node3D) -> Callable:
	_we.environment = _env_espaco(Color(0.08, 0.3, 0.6), Color(0.35, 0.1, 0.5), Vector3(4, 2, 8), 1.0)
	var pos_sol := Vector3(-6000, 1800, 2500)
	_sol(r, pos_sol, Color(1.0, 0.93, 0.85), 2.2, true).directional_shadow_max_distance = 60.0
	_estrela(r, pos_sol, 90.0, 5.0)
	_planeta(r, "neridia", 2400.0, Vector3(300, -3100, -4200), pos_sol, 256, 0.003)
	var nave := Modelos.nave_jogador()
	r.add_child(nave)
	# portões de lançamento
	var sh := Shader.new()
	sh.code = SHADER_ANEL
	var portoes: Array = []
	for i in 10:
		var m := ShaderMaterial.new()
		m.shader = sh
		# portão esculpido (blocos de superfície dura) quando o .glb o traz
		var hd: Variant = Modelos.do_modulo("criar", "portal_velocidade")
		var g: Node3D
		if hd is Node3D:
			g = hd
			_dimensionar(g, 14.5)
			for n in g.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				if mi.name.contains("luz"):
					mi.material_override = m
			g.position = Vector3(0, 0, -16.0 - i * 15.0)
		else:
			var anel := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 6.2
			tm.outer_radius = 6.6
			tm.rings = 96
			tm.ring_segments = 12
			anel.mesh = tm
			anel.material_override = m
			anel.rotation_degrees = Vector3(90, 0, 0)
			anel.position = Vector3(0, 0, -16.0 - i * 15.0)
			g = anel
		r.add_child(g)
		portoes.append({"no": g, "mat": m, "passou": false})
	var luz_nave := OmniLight3D.new()
	luz_nave.light_color = Color(0.35, 0.8, 1.0)
	luz_nave.omni_range = 12.0
	luz_nave.light_energy = 0.0
	r.add_child(luz_nave)
	var estado := {"ignicao": false, "partiu": false}
	return func(t: float, k: float) -> void:
		# 0–9 s: câmera contorna a nave parada; 9 s: ignição; 10 s: partida
		var z := 0.0
		if t > 10.0:
			var dt := t - 10.0
			z = -(18.0 * dt * dt + 4.0 * dt * dt * dt)
		nave.position = Vector3(0, sin(t * 0.9) * 0.08, z)
		nave.rotation = Vector3(0, 0, sin(t * 0.7) * 0.02)
		var forca := 0.35
		if t > 9.0:
			forca = lerpf(0.35, 1.6, clampf((t - 9.0) / 0.8, 0.0, 1.0))
		_chamas(nave, forca)
		luz_nave.position = nave.position + Vector3(0, 0, 3.5)
		luz_nave.light_energy = forca * 2.5
		if t < 10.0:
			var a := lerpf(-2.1, -0.25, clampf(t / 9.5, 0.0, 1.0))
			var d := lerpf(9.0, 12.5, clampf(t / 9.5, 0.0, 1.0))
			_camera.position = Vector3(sin(a) * d, lerpf(1.2, 2.6, clampf(t / 9.5, 0.0, 1.0)), cos(a) * d)
			_camera.look_at(nave.position + Vector3(0, 0.3, -1.0), Vector3.UP)
		else:
			var u := clampf((t - 10.0) / 1.5, 0.0, 1.0)
			var atras := Vector3(sin(-0.25) * 12.5, 2.6, cos(-0.25) * 12.5)
			_camera.position = atras.lerp(Vector3(1.5, 3.2, 16.0), u) + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * clampf(1.0 - (t - 10.0) / 2.0, 0.0, 1.0) * 0.12
			_camera.look_at(nave.position.lerp(Vector3(0, 0, -400.0), clampf((t - 11.0) / 4.0, 0.0, 0.6)), Vector3.UP)
		for i in portoes.size():
			var p: Dictionary = portoes[i]
			var g: Node3D = p["no"]
			var m: ShaderMaterial = p["mat"]
			var acende := clampf((t - 5.0 - i * 0.22) / 0.3, 0.0, 1.0)
			var en := 0.25 + acende * 1.4
			if z < g.position.z + 2.0 and not bool(p["passou"]):
				p["passou"] = true
				p["t"] = t
				Game.sfx.tocar("plasma", -22.0, 0.1)
			if bool(p["passou"]):
				en += 5.0 * exp(-(t - float(p["t"])) * 3.0)
			m.set_shader_parameter("energia", en)
		if t > 9.0 and not estado["ignicao"]:
			estado["ignicao"] = true
			Game.sfx.tocar("sopro", -6.0, 0.0)
		if t > 10.0 and not estado["partiu"]:
			estado["partiu"] = true
			Game.sfx.tocar("warp", -4.0, 0.0)


# -----------------------------------------------------------------------------
#  ATAQUE 1. A Estação Aurora comemora
# -----------------------------------------------------------------------------
func _cena_orbita(r: Node3D) -> Dictionary:
	_we.environment = _env_espaco(Color(0.08, 0.3, 0.6), Color(0.35, 0.1, 0.5), Vector3(4, 2, 8), 1.0)
	var pos_sol := Vector3(-6000, 1800, 2500)
	_sol(r, pos_sol, Color(1.0, 0.93, 0.85), 2.2, true).directional_shadow_max_distance = 400.0
	_estrela(r, pos_sol, 90.0, 5.0)
	var p := _planeta(r, "neridia", 2600.0, Vector3(600, -3400, -3800), pos_sol, 256, 0.003)
	var est := Node3D.new()
	r.add_child(est)
	var modelo := _modelo("estacao_aurora", "sentinela")
	est.add_child(modelo)
	_dimensionar(modelo, 240.0)
	return {"estacao": est, "planeta": p, "sol": pos_sol}


func _montar_festa(r: Node3D) -> Callable:
	var c := _cena_orbita(r)
	var est: Node3D = c["estacao"]
	_preparar_brilho(Color(0.35, 0.75, 1.0))
	# a X-1 volta de Ferrum escoltada por caças da TEG
	var grupo := Node3D.new()
	r.add_child(grupo)
	var x1 := Modelos.nave_jogador()
	grupo.add_child(x1)
	var alas: Array = []
	for i in 4:
		var n := _modelo("teg_caca", "caca")
		grupo.add_child(n)
		n.scale = Vector3.ONE * 1.4
		n.position = Vector3((-1.0 if i % 2 == 0 else 1.0) * (6.0 + (i / 2) * 6.0), -1.0 - (i / 2) * 1.5, 5.0 + (i / 2) * 6.0)
		_brilho_motor(n)
		alas.append(n)
	# luzes de comemoração piscando na estação
	var luzes: Array = []
	var cores := [Color(0.3, 0.8, 1.0), Color(1.0, 0.75, 0.3), Color(0.5, 1.0, 0.6)]
	for i in 6:
		var l := OmniLight3D.new()
		l.light_color = cores[i % 3]
		l.omni_range = 70.0
		l.light_energy = 0.0
		l.position = Vector3(cos(i * 1.05) * 90.0, sin(i * 2.3) * 30.0, sin(i * 1.05) * 90.0)
		est.add_child(l)
		luzes.append(l)
	return func(t: float, k: float) -> void:
		var e := k * k * (3.0 - 2.0 * k)
		est.rotation.y = t * 0.012
		grupo.position = Vector3(lerpf(-40.0, -10.0, e), lerpf(30.0, 10.0, e), lerpf(420.0, 170.0, e))
		grupo.look_at(Vector3(0, 0, 0), Vector3.UP)
		_chamas(x1, 0.7)
		for i in alas.size():
			(alas[i] as Node3D).position.y += sin(t * 1.3 + i) * 0.005
		_camera.position = grupo.position + grupo.basis * Vector3(lerpf(9.0, 5.0, e), lerpf(3.0, 2.2, e), lerpf(18.0, 13.0, e))
		_camera.look_at(grupo.position.lerp(Vector3.ZERO, 0.35), Vector3.UP)
		for i in luzes.size():
			(luzes[i] as OmniLight3D).light_energy = maxf(sin(t * 2.4 + i * 1.3), 0.0) * 3.0


# -----------------------------------------------------------------------------
#  ATAQUE 2. A fenda se abre e a Armada Suprema chega
# -----------------------------------------------------------------------------
func _montar_fenda(r: Node3D) -> Callable:
	var c := _cena_orbita(r)
	var est: Node3D = c["estacao"]
	# a fenda, longe, acima do horizonte de Nerídia
	var sh := Shader.new()
	sh.code = SHADER_FENDA
	var mf := ShaderMaterial.new()
	mf.shader = sh
	var fenda := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1400, 2600)
	fenda.mesh = q
	fenda.material_override = mf
	fenda.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fenda.position = Vector3(-500, 700, -5200)
	fenda.rotation_degrees = Vector3(0, 8, -14)
	r.add_child(fenda)
	var luz_fenda := OmniLight3D.new()
	luz_fenda.light_color = Color(0.7, 0.4, 1.0)
	luz_fenda.omni_range = 7000.0
	luz_fenda.omni_attenuation = 0.4
	luz_fenda.light_energy = 0.0
	luz_fenda.position = fenda.position
	r.add_child(luz_fenda)
	# a frota sai da fenda
	_preparar_brilho(Color(1.0, 0.25, 0.3))
	var frota: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in 16:
		var grande := i < 4
		var n := _modelo("armada_cruzador" if grande else "armada_caca", "sentinela" if grande else "caca")
		r.add_child(n)
		var esc := 9.0 if grande else 2.6
		n.scale = Vector3.ONE * esc
		_brilho_motor(n, 2.0)
		var ini := fenda.position + Vector3(rng.randf_range(-60, 60), rng.randf_range(-500, 500), rng.randf_range(-20, 20))
		var fim := Vector3(rng.randf_range(-700, 500), rng.randf_range(-80, 240), rng.randf_range(-1400, -500)) * (0.6 if grande else 1.0)
		frota.append({"no": n, "ini": ini, "fim": fim, "esc": esc, "atraso": 4.0 + (i % 8) * 0.45 + (0.0 if grande else 1.5)})
	var sons := {"rasgo": false, "frota": false}
	return func(t: float, k: float) -> void:
		var e := k * k * (3.0 - 2.0 * k)
		est.rotation.y = t * 0.012
		# câmera no casco da estação, olhando para fora
		_camera.fov = lerpf(42.0, 50.0, e)
		_camera.position = Vector3(lerpf(150.0, 135.0, e), lerpf(40.0, 48.0, e), lerpf(80.0, 95.0, e))
		_camera.look_at(Vector3(-200, 260, -3000).lerp(Vector3(-300, 150, -1500), e), Vector3.UP)
		var ab := clampf((t - 1.8) / 4.0, 0.0, 1.0)
		ab = ab * ab * (3.0 - 2.0 * ab)
		mf.set_shader_parameter("abertura", ab)
		luz_fenda.light_energy = ab * 2.5
		if t > 1.8 and not sons["rasgo"]:
			sons["rasgo"] = true
			Game.sfx.tocar("braam", -4.0, 0.0)
			Game.sfx.tocar("alerta", -12.0, 0.0)
		if t > 5.5 and not sons["frota"]:
			sons["frota"] = true
			Game.sfx.tocar("warp", -8.0, 0.0)
		for f in frota:
			var no: Node3D = f["no"]
			var u := clampf((t - float(f["atraso"])) / 7.0, 0.0, 1.0)
			var uu := 1.0 - (1.0 - u) * (1.0 - u)
			var ini: Vector3 = f["ini"]
			var fim: Vector3 = f["fim"]
			no.position = ini.lerp(fim, uu)
			no.visible = u > 0.0
			var dirv := (fim - ini).normalized()
			no.basis = Basis.looking_at(dirv, Vector3.UP).scaled(Vector3.ONE * float(f["esc"]))


# -----------------------------------------------------------------------------
#  ATAQUE 3. A Aurora sob ataque
# -----------------------------------------------------------------------------
func _montar_ataque(r: Node3D) -> Callable:
	var c := _cena_orbita(r)
	var est: Node3D = c["estacao"]
	# troca pelo modelo danificado, se existir
	var dan: Variant = Modelos.do_modulo("criar", "estacao_aurora_danificada")
	if dan is Node3D:
		for filho in est.get_children():
			filho.queue_free()
		est.add_child(dan)
		_dimensionar(dan, 240.0)
	_preparar_brilho(Color(1.0, 0.25, 0.3))
	# caças da Armada atravessando; cruzadores disparando ao fundo
	var cacadores: Array = []
	for i in 7:
		var n := _modelo("armada_caca", "caca")
		r.add_child(n)
		n.scale = Vector3.ONE * 2.6
		_brilho_motor(n, 2.0)
		cacadores.append([n, i * 0.9, randf_range(-1.0, 1.0)])
	var defensores: Array = []
	for i in 3:
		var n := _modelo("teg_caca", "caca")
		r.add_child(n)
		n.scale = Vector3.ONE * 2.2
		defensores.append([n, 1.5 + i * 1.6])
	var cruzadores: Array = []
	for i in 3:
		var n := _modelo("armada_cruzador", "sentinela")
		r.add_child(n)
		n.scale = Vector3.ONE * 14.0
		n.position = Vector3(-700 + i * 520, 180 - i * 60, -1300 - i * 200)
		n.look_at(Vector3.ZERO, Vector3.UP)
		cruzadores.append(n)
	var mat_laser := Modelos.brilho(Color(1.0, 0.2, 0.25), 9.0, true)
	var lasers: Array = []
	for i in 6:
		var l := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0
		cm.bottom_radius = 1.0
		cm.height = 1.0
		cm.radial_segments = 8
		l.mesh = cm
		l.material_override = mat_laser
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l.visible = false
		r.add_child(l)
		lasers.append({"no": l, "t": -10.0, "de": Vector3.ZERO, "para": Vector3.ZERO})
	var estado := {"prox_exp": 0.3, "prox_laser": 0.6, "i_laser": 0}
	return func(t: float, k: float) -> void:
		var e := k * k * (3.0 - 2.0 * k)
		est.rotation.y = 0.4 + t * 0.008
		# câmera de batalha: tremida, aproximando-se da estação
		var tremor := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.6
		_camera.position = Vector3(lerpf(260.0, 190.0, e), lerpf(70.0, 40.0, e), lerpf(260.0, 200.0, e)) + tremor
		_camera.look_at(Vector3(0, lerpf(10.0, 0.0, e), 0), Vector3.UP)
		# explosões espalhadas pelo casco
		if t > estado["prox_exp"]:
			estado["prox_exp"] = t + randf_range(0.25, 0.7)
			_explodir_em(r, est, randf_range(6.0, 16.0))
			if randf() < 0.5:
				Game.sfx.tocar("explosao", -16.0, 0.2)
		# disparos dos cruzadores
		if t > estado["prox_laser"]:
			estado["prox_laser"] = t + randf_range(0.3, 0.8)
			var L: Dictionary = lasers[int(estado["i_laser"]) % lasers.size()]
			estado["i_laser"] = int(estado["i_laser"]) + 1
			var cr: Node3D = cruzadores[randi() % cruzadores.size()]
			L["t"] = t
			L["de"] = cr.global_position
			L["para"] = Vector3(randf_range(-80, 80), randf_range(-30, 30), randf_range(-80, 80))
			Game.sfx.tocar("plasma", -20.0, 0.15)
		for L in lasers:
			var l: MeshInstance3D = L["no"]
			var vida := t - float(L["t"])
			l.visible = vida >= 0.0 and vida < 0.35
			if l.visible:
				var de: Vector3 = L["de"]
				var para: Vector3 = L["para"]
				var meio := (de + para) * 0.5
				var comp := de.distance_to(para)
				l.global_position = meio
				var w := 2.2 * (1.0 - vida / 0.35)
				l.basis = Modelos.basis_y((para - de).normalized()) * Basis.from_scale(Vector3(w, comp, w))
		# caças da Armada em rasante
		for cc in cacadores:
			var n: Node3D = cc[0]
			var u := fmod(t * 0.28 + float(cc[1]) * 0.13, 1.0)
			var lado := float(cc[2])
			var p := Vector3(lerpf(-400.0, 300.0, u), 30.0 + lado * 60.0 + sin(u * 6.0) * 20.0, lerpf(300.0, -250.0, u) + lado * 80.0)
			var prox := Vector3(lerpf(-400.0, 300.0, u + 0.01), 30.0 + lado * 60.0 + sin((u + 0.01) * 6.0) * 20.0, lerpf(300.0, -250.0, u + 0.01) + lado * 80.0)
			n.position = p
			n.basis = Basis.looking_at((prox - p).normalized(), Vector3.UP).scaled(Vector3.ONE * 2.6)
			n.rotate_object_local(Vector3.FORWARD, sin(t * 2.0 + lado) * 0.6)
		# defensores da TEG perseguindo
		for i in defensores.size():
			var n: Node3D = defensores[i][0]
			var alvo: Node3D = cacadores[i][0]
			var atras := alvo.global_position + alvo.global_transform.basis.z.normalized() * 40.0
			n.position = atras + Vector3(sin(t + float(defensores[i][1])) * 6.0, 4.0, 0)
			n.look_at(alvo.global_position, Vector3.UP)
			n.scale = Vector3.ONE * 2.2


# -----------------------------------------------------------------------------
#  ATAQUE 4. Os Imperadores Supremos em todos os canais
# -----------------------------------------------------------------------------
func _montar_imperadores(r: Node3D) -> Callable:
	Game.sfx.tocar("alerta", -10.0, 0.0)
	var env := _env_sala(Color(0.2, 0.08, 0.06))
	env.glow_intensity = 1.2
	_we.environment = env
	_piso_espelhado(r, 160.0)
	# alarme vermelho girando na sala de comando
	var alarme := SpotLight3D.new()
	alarme.light_color = Color(1.0, 0.15, 0.1)
	alarme.light_energy = 8.0
	alarme.spot_range = 60.0
	alarme.spot_angle = 30.0
	alarme.position = Vector3(0, 16, 14)
	r.add_child(alarme)
	var cor_ouro := Color(1.0, 0.72, 0.3)
	var cor_rubi := Color(1.0, 0.3, 0.22)
	var pivos: Array = []
	var posicoes := [Vector3(-13.0, 0, -2.0), Vector3(0, 0, -7.0), Vector3(13.0, 0, -2.0)]
	for i in 3:
		var busto: Variant = Modelos.do_modulo("busto", "imperador_%d" % (i + 1))
		var m: Node3D = busto if busto is Node3D else Modelos.chefe_rei_mar()
		var cor := cor_ouro if i == 1 else cor_rubi
		var p := _projecao(r, m, posicoes[i], cor, 16.0 if i == 1 else 12.5, 5.0)
		pivos.append(p)
	var faiscas := Efeitos.ambiente_particulas(Color(1.0, 0.6, 0.3, 0.6), 160, Vector3(50, 20, 30), 0.05, Vector3(0, -0.6, 0))
	faiscas.position = Vector3(0, 10, 4)
	r.add_child(faiscas)
	var estado := {"tremor": 0.0, "prox": 2.0}
	return func(t: float, k: float) -> void:
		var e := k * k * (3.0 - 2.0 * k)
		# os imperadores encaram a câmera; rotação mínima
		for i in pivos.size():
			(pivos[i] as Node3D).rotation.y = PI + sin(t * 0.3 + i) * 0.06
		# câmera baixa, subindo devagar: eles dominam o quadro
		if t > estado["prox"]:
			estado["prox"] = t + randf_range(2.0, 3.5)
			estado["tremor"] = 0.6
			Game.sfx.tocar("explosao", -22.0, 0.2)
		estado["tremor"] = maxf(float(estado["tremor"]) - 0.016, 0.0)
		var tremor := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * float(estado["tremor"])
		_camera.fov = lerpf(48.0, 40.0, e)
		_camera.position = Vector3(sin(t * 0.08) * 3.0, lerpf(2.4, 4.0, e), lerpf(30.0, 24.0, e)) + tremor
		_camera.look_at(Vector3(0, lerpf(10.0, 11.5, e), -4.0), Vector3.UP)
		alarme.rotation.y = t * 2.6
		alarme.rotation.x = -0.6


# -----------------------------------------------------------------------------
#  ATAQUE 5. A fuga da X-1
# -----------------------------------------------------------------------------
func _montar_fuga(r: Node3D) -> Callable:
	var c := _cena_orbita(r)
	var est: Node3D = c["estacao"]
	var dan: Variant = Modelos.do_modulo("criar", "estacao_aurora_danificada")
	if dan is Node3D:
		for filho in est.get_children():
			filho.queue_free()
		est.add_child(dan)
		_dimensionar(dan, 240.0)
	# a estação fica atrás da X-1, que foge dela rumo a -Z
	est.position = Vector3(0, 40, 260)
	var nave := Modelos.nave_jogador()
	r.add_child(nave)
	# o ala voa ao lado e depois volta para segurar os caças da Armada
	_preparar_brilho(Color(0.35, 0.75, 1.0))
	var ala := _modelo("teg_caca", "caca")
	r.add_child(ala)
	_brilho_motor(ala)
	# caças da Armada que vêm da estação ao encontro do ala
	var cacas: Array = []
	for i in 4:
		var cc := _modelo("armada_caca", "caca")
		r.add_child(cc)
		cacas.append(cc)
	var mat_laser := Modelos.brilho(Color(1.0, 0.22, 0.12), 7.0)
	var lasers: Array = []
	for i in 6:
		var l := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0
		cm.bottom_radius = 1.0
		cm.height = 1.0
		cm.radial_segments = 8
		l.mesh = cm
		l.material_override = mat_laser
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l.visible = false
		r.add_child(l)
		lasers.append({"no": l, "t": -10.0, "de": Vector3.ZERO, "para": Vector3.ZERO})
	# destroços girando no caminho
	var destrocos: Array = []
	for i in 26:
		var d := MeshInstance3D.new()
		d.mesh = Modelos.malha_rocha(i % 6)
		d.material_override = Modelos.mat(Color(0.32, 0.33, 0.36), 0.8, 0.45)
		d.scale = Vector3.ONE * randf_range(0.8, 3.2)
		d.position = Vector3(randf_range(-30, 30), randf_range(-14, 14), -60.0 - i * 26.0)
		r.add_child(d)
		destrocos.append([d, Vector3(randf(), randf(), randf()).normalized(), randf_range(0.4, 1.6)])
	var estado := {"prox_exp": 0.2, "partiu": false, "prox_laser": 8.4, "i_laser": 0}
	return func(t: float, k: float) -> void:
		est.rotation.y = 0.4 + t * 0.008
		# a nave sai do hangar e se afasta da estação; salta no fim
		var z := 120.0 - 34.0 * t
		if t > 13.0:
			z -= (t - 13.0) * (t - 13.0) * 420.0
		nave.position = Vector3(sin(t * 1.1) * 6.0, 120.0 + sin(t * 0.8) * 3.0, z)
		nave.rotation = Vector3(0, 0, sin(t * 1.1) * 0.5)
		_chamas(nave, 1.2 if t < 12.5 else 1.9)
		# 0–6,5 s ao lado; depois faz a curva e volta para a batalha, rumo à estação
		if t < 6.5:
			ala.position = nave.position + Vector3(9.0, 1.5, 4.0)
			ala.basis = Basis.looking_at(Vector3(0, 0, -1), Vector3.UP).scaled(Vector3.ONE * 2.0)
			ala.rotate_object_local(Vector3.FORWARD, sin(t * 1.3) * 0.25)
			estado["ala_ini"] = ala.position
		elif t < 10.6:
			var u := clampf((t - 6.5) / 4.1, 0.0, 1.0)
			var ini: Vector3 = estado["ala_ini"]
			var ctrl := ini + Vector3(70.0, 8.0, -30.0)
			var fim := ini + Vector3(55.0, 22.0, 150.0)
			var p := ini.lerp(ctrl, u).lerp(ctrl.lerp(fim, u), u)
			var u2 := minf(u + 0.02, 1.0)
			var p2 := ini.lerp(ctrl, u2).lerp(ctrl.lerp(fim, u2), u2)
			ala.position = p
			if p2.distance_to(p) > 0.01:
				ala.basis = Basis.looking_at((p2 - p).normalized(), Vector3.UP).scaled(Vector3.ONE * 2.0)
				ala.rotate_object_local(Vector3.FORWARD, -sin(u * PI) * 1.1)
			estado["ala_pos"] = ala.position
		if t > 10.6 and not estado.get("ala_caiu", false):
			estado["ala_caiu"] = true
			Efeitos.explosao(r, ala.position, 12.0)
			Efeitos.onda_choque(r, ala.position, 40.0, Color(1.0, 0.6, 0.3))
			Game.sfx.tocar("explosao_grande", -4.0, 0.0)
		ala.visible = t < 10.6
		var alvo_ala: Vector3 = estado.get("ala_pos", ala.position)
		# os caças da Armada saem da estação em formação e cercam o ala
		for i in cacas.size():
			var cc: Node3D = cacas[i]
			var lado := -1.0 if i % 2 == 0 else 1.0
			var v := clampf((t - 7.0) / 3.6, 0.0, 1.0)
			var origem := Vector3(lado * (40.0 + i * 12.0), 70.0 + i * 8.0, 300.0 + i * 30.0)
			var perto := alvo_ala + Vector3(lado * (14.0 + i * 5.0), 4.0 + i * 3.0, 34.0 + i * 10.0)
			var pos := origem.lerp(perto, v * v * (3.0 - 2.0 * v))
			if t > 10.6:
				pos = perto + Vector3(lado * (t - 10.6) * 40.0, (t - 10.6) * 12.0, -(t - 10.6) * 60.0)
			var olhar := (alvo_ala - pos).normalized() if t <= 10.6 else Vector3(lado, 0.2, -1.0).normalized()
			cc.position = pos
			cc.visible = t > 6.8
			if olhar.length() > 0.5:
				cc.basis = Basis.looking_at(olhar, Vector3.UP).scaled(Vector3.ONE * 2.2)
				cc.rotate_object_local(Vector3.FORWARD, sin(t * 2.4 + i) * 0.5)
		# rajadas de laser contra o ala
		if t > float(estado["prox_laser"]) and t < 10.6:
			estado["prox_laser"] = t + randf_range(0.12, 0.3)
			var L: Dictionary = lasers[int(estado["i_laser"]) % lasers.size()]
			estado["i_laser"] = int(estado["i_laser"]) + 1
			var atirador: Node3D = cacas[randi() % cacas.size()]
			L["t"] = t
			L["de"] = atirador.global_position
			L["para"] = alvo_ala + Vector3(randf_range(-6, 6), randf_range(-3, 3), randf_range(-6, 6))
			Game.sfx.tocar("laser_inimigo", -10.0, 0.15)
			if t > 9.6:
				Efeitos.faisca(r, alvo_ala + Vector3(randf_range(-2, 2), randf_range(-1, 1), randf_range(-2, 2)))
		for L in lasers:
			var l: MeshInstance3D = L["no"]
			var vida := t - float(L["t"])
			l.visible = vida >= 0.0 and vida < 0.22
			if l.visible:
				var de: Vector3 = L["de"]
				var para: Vector3 = L["para"]
				l.global_position = (de + para) * 0.5
				var w := 0.5 * (1.0 - vida / 0.22)
				l.basis = Modelos.basis_y((para - de).normalized()) * Basis.from_scale(Vector3(w, de.distance_to(para), w))
		# câmera: atrás da X-1; de 7,8 s a 12,6 s, corte para a batalha do ala,
		# com a Aurora em chamas ao fundo
		if t >= 7.8 and t < 12.6:
			var foco: Vector3 = alvo_ala
			_camera.position = foco + Vector3(-16.0, 6.0, -34.0) + Vector3(0, 0, -(t - 7.8) * 3.0)
			_camera.look_at(foco + Vector3(4.0, 0.0, 40.0), Vector3.UP)
			_camera.fov = 52.0
			_camera.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * (0.25 if t > 10.6 else 0.1)
		else:
			_camera.fov = 60.0
			_camera.position = nave.position + Vector3(lerpf(4.0, -3.0, clampf(t / 10.0, 0.0, 1.0)), 2.6, 11.0)
			_camera.look_at(nave.position + Vector3(0, 0.5, -20.0), Vector3.UP)
			_camera.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.08
		for dd in destrocos:
			var d: MeshInstance3D = dd[0]
			d.rotate(dd[1], float(dd[2]) * 0.016)
			# reaparece à frente quando fica para trás
			if d.position.z > nave.position.z + 20.0:
				d.position = Vector3(nave.position.x + randf_range(-30, 30), nave.position.y + randf_range(-14, 14), nave.position.z - randf_range(300.0, 600.0))
		if t > estado["prox_exp"]:
			estado["prox_exp"] = t + randf_range(0.3, 0.8)
			_explodir_em(r, est, randf_range(10.0, 22.0))
			Efeitos.explosao(r, nave.position + Vector3(randf_range(-20, 20), randf_range(-8, 8), randf_range(10, 40)), randf_range(2.0, 4.0))
			Game.sfx.tocar("explosao", -14.0, 0.2)
		if t > 13.0 and not estado["partiu"]:
			estado["partiu"] = true
			Game.sfx.tocar("warp", -4.0, 0.0)


# -----------------------------------------------------------------------------
#  Interface: faixas de cinema, narração, local e cartão do capítulo
# -----------------------------------------------------------------------------
func _montar_interface() -> void:
	var camada := CanvasLayer.new()
	camada.layer = 40
	add_child(camada)
	var raiz := Control.new()
	UI.tela_cheia(raiz)
	raiz.theme = UI.tema()
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camada.add_child(raiz)
	_barra_cima = ColorRect.new()
	_barra_cima.color = Color.BLACK
	_barra_cima.anchor_right = 1.0
	_barra_cima.anchor_bottom = 0.0
	raiz.add_child(_barra_cima)
	_barra_baixo = ColorRect.new()
	_barra_baixo.color = Color.BLACK
	_barra_baixo.anchor_right = 1.0
	_barra_baixo.anchor_top = 1.0
	_barra_baixo.anchor_bottom = 1.0
	raiz.add_child(_barra_baixo)
	# narração dentro da faixa de baixo
	_narracao = Label.new()
	_narracao.add_theme_font_override("font", UI.fonte_media())
	_narracao.add_theme_font_size_override("font_size", 27)
	_narracao.add_theme_color_override("font_color", Color(0.9, 0.94, 1.0))
	_narracao.add_theme_constant_override("line_spacing", -2)
	_narracao.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_narracao.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_narracao.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_narracao.anchor_left = 0.16
	_narracao.anchor_right = 0.84
	_narracao.anchor_top = 0.875
	_narracao.anchor_bottom = 1.0
	_narracao.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	raiz.add_child(_narracao)
	# quem fala, logo acima do texto
	_quem = Label.new()
	_quem.add_theme_font_override("font", UI.fonte_mono())
	_quem.add_theme_font_size_override("font_size", 15)
	_quem.add_theme_color_override("font_color", UI.COR_DESTAQUE)
	_quem.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quem.anchor_left = 0.16
	_quem.anchor_right = 0.84
	_quem.anchor_top = 0.872
	_quem.offset_top = -4
	raiz.add_child(_quem)
	# local e data no canto superior esquerdo (abaixo da faixa)
	_local = Label.new()
	_local.add_theme_font_override("font", UI.fonte_titulo())
	_local.add_theme_font_size_override("font_size", 22)
	_local.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	_local.anchor_left = 0.045
	_local.anchor_top = 0.135
	raiz.add_child(_local)
	_linha_local = ColorRect.new()
	_linha_local.color = UI.COR_PRIMARIA
	_linha_local.anchor_left = 0.045
	_linha_local.anchor_top = 0.135
	_linha_local.offset_left = 0
	_linha_local.offset_right = 220
	_linha_local.offset_top = 36
	_linha_local.offset_bottom = 38
	raiz.add_child(_linha_local)
	_sub = Label.new()
	_sub.add_theme_font_override("font", UI.fonte_mono())
	_sub.add_theme_font_size_override("font_size", 15)
	_sub.add_theme_color_override("font_color", UI.COR_PRIMARIA)
	_sub.anchor_left = 0.045
	_sub.anchor_top = 0.135
	_sub.offset_top = 44
	raiz.add_child(_sub)
	_dica = Label.new()
	_dica.text = "START  PULAR"
	_dica.add_theme_font_override("font", UI.fonte_mono())
	_dica.add_theme_font_size_override("font_size", 14)
	_dica.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	_dica.anchor_left = 0.86
	_dica.anchor_top = 0.035
	_dica.modulate.a = 0.0
	raiz.add_child(_dica)
	_preto = ColorRect.new()
	_preto.color = Color(0, 0, 0, 1)
	UI.tela_cheia(_preto)
	_preto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(_preto)
	# cartão do capítulo (por cima de tudo)
	var cartao: Array = ROTEIROS[roteiro]["cartao"]
	_cartao = Control.new()
	UI.tela_cheia(_cartao)
	_cartao.visible = false
	_cartao.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(_cartao)
	var caixa := VBoxContainer.new()
	caixa.set_anchors_preset(Control.PRESET_CENTER)
	caixa.grow_horizontal = Control.GROW_DIRECTION_BOTH
	caixa.grow_vertical = Control.GROW_DIRECTION_BOTH
	caixa.alignment = BoxContainer.ALIGNMENT_CENTER
	caixa.add_theme_constant_override("separation", 14)
	_cartao.add_child(caixa)
	var cap := Label.new()
	cap.text = str(cartao[0])
	cap.add_theme_font_override("font", UI.fonte_mono())
	cap.add_theme_font_size_override("font_size", 20)
	cap.add_theme_color_override("font_color", UI.COR_PRIMARIA if roteiro == "prologo" else UI.COR_PERIGO)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.name = "Cap"
	caixa.add_child(cap)
	var nome := UI.rotulo(str(cartao[1]), 64, UI.COR_TEXTO, 0)
	nome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nome.name = "Nome"
	caixa.add_child(nome)
	var traco := ColorRect.new()
	traco.color = UI.COR_DESTAQUE
	traco.custom_minimum_size = Vector2(0, 2)
	traco.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	traco.name = "Traco"
	caixa.add_child(traco)
	var sub := UI.rotulo(str(cartao[2]), 22, UI.COR_APAGADA, 0)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.name = "Sub"
	caixa.add_child(sub)


func _mostrar_cartao() -> void:
	if _encerrando:
		return
	_encerrando = true
	var tw := create_tween()
	tw.tween_property(_preto, "color:a", 1.0, 0.5)
	await tw.finished
	if is_instance_valid(_raiz):
		_raiz.queue_free()
	_narracao.text = ""
	_quem.text = ""
	_local.modulate.a = 0.0
	_sub.modulate.a = 0.0
	_linha_local.scale.x = 0.0
	_dica.visible = false
	_cartao.visible = true
	_cartao.modulate.a = 0.0
	var traco := _cartao.find_child("Traco", true, false) as ColorRect
	Game.sfx.tocar("braam", -8.0, 0.0)
	var tw2 := create_tween()
	tw2.tween_property(_cartao, "modulate:a", 1.0, 0.9)
	tw2.parallel().tween_property(traco, "custom_minimum_size:x", 420.0, 1.2).from(0.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw2.tween_interval(2.8)
	tw2.tween_property(_cartao, "modulate:a", 0.0, 0.7)
	await tw2.finished
	Game.ir_para_navegacao(str(ROTEIROS[roteiro]["destino"]))

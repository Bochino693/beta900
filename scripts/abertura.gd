class_name Abertura
extends Node3D
## =============================================================================
##  Abertura do estúdio: LAZER E SPORT GAMES.
##
##  Letras de metal cromado (malhas 3D extrudadas da fonte Michroma) voam de
##  todas as direções e se encaixam uma a uma — cada encaixe solta faíscas —
##  até formar o letreiro. Um halo de luz se desenha atrás, uma varredura de
##  luz corre sobre o metal e a câmera recua devagar sobre o piso espelhado.
##
##  Enquanto isso o Carregador compila todos os shaders e lê os modelos em
##  alta resolução: quando a abertura acaba, o jogo já está pronto e liso.
##  Qualquer botão pula a animação (o carregamento continua até o fim).
## =============================================================================

const LINHA1 := "LAZER E SPORT"
const LINHA2 := "GAMES"
const DURACAO := 8.6

const SHADER_LETRA := """
shader_type spatial;
float q2(float x) { return x * x; }
uniform vec3 cor_metal : source_color = vec3(0.8, 0.84, 0.9);
uniform vec3 cor_borda_a : source_color = vec3(1.0, 0.42, 0.08);
uniform vec3 cor_borda_b : source_color = vec3(0.15, 0.75, 1.0);
uniform float brilho_borda = 2.6;
uniform float revelar = 0.0;
uniform float varredura = -40.0;
varying vec3 n_obj;
varying vec3 p_mundo;
void vertex() {
	n_obj = NORMAL;
	p_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float lado = 1.0 - abs(n_obj.z);
	lado = smoothstep(0.3, 0.9, lado);
	float faixa = exp(-q2((p_mundo.x - varredura + p_mundo.y * 0.6) * 0.8));
	vec3 borda = mix(cor_borda_a, cor_borda_b, clamp(p_mundo.x * 0.055 + 0.5, 0.0, 1.0));
	// metal escovado: riscos finos horizontais na face
	float riscos = sin(p_mundo.y * 420.0 + sin(p_mundo.x * 7.0) * 2.0) * 0.5 + 0.5;
	ALBEDO = mix(cor_metal * (0.92 + riscos * 0.08), borda * 0.4, lado * 0.7);
	METALLIC = mix(1.0, 0.4, lado);
	ROUGHNESS = mix(0.14 + riscos * 0.05, 0.3, lado);
	SPECULAR = 0.7;
	EMISSION = borda * lado * brilho_borda * revelar + vec3(1.0, 0.97, 0.92) * faixa * (1.0 - lado) * 3.2 * revelar;
}
"""

const SHADER_HALO := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
float q2(float x) { return x * x; }
uniform vec3 cor : source_color = vec3(0.25, 0.75, 1.0);
uniform float progresso = 0.0;
uniform float intensidade = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x) / 6.2831853 + 0.5;
	float anel = exp(-q2((r - 0.86) * 60.0)) + exp(-q2((r - 0.8) * 160.0)) * 0.5;
	float brilho = exp(-q2((r - 0.86) * 12.0)) * 0.2;
	float desenho = 1.0 - smoothstep(progresso - 0.02, progresso, ang);
	float cabeca = exp(-q2((ang - progresso) * 70.0)) * step(r, 0.95) * step(0.75, r) * step(progresso, 0.999);
	vec3 c = cor * (anel + brilho) * desenho + vec3(1.0, 0.9, 0.7) * cabeca * 2.0;
	// zera antes da borda do quad (sem retângulo visível)
	ALBEDO = c * intensidade * (1.0 - smoothstep(0.93, 0.995, r));
}
"""

const SHADER_CEU := """
shader_type sky;
float q2(float x) { return x * x; }
void sky() {
	vec3 d = EYEDIR;
	float faixa1 = exp(-q2((d.y - 0.32) * 9.0)) * smoothstep(0.2, 1.0, -d.z);
	float faixa2 = exp(-q2((d.x + 0.6) * 6.0)) * smoothstep(-0.2, 0.6, d.y);
	float faixa3 = exp(-q2((d.x - 0.7) * 7.0)) * smoothstep(-0.1, 0.7, d.y);
	vec3 c = vec3(0.004, 0.006, 0.012);
	c += vec3(0.9, 0.95, 1.0) * faixa1 * 0.6;
	c += vec3(1.0, 0.5, 0.15) * faixa2 * 0.9;
	c += vec3(0.2, 0.7, 1.0) * faixa3 * 0.9;
	if (AT_CUBEMAP_PASS) {
		COLOR = c;
	} else {
		COLOR = vec3(0.0, 0.003, 0.008) + c * 0.02;
	}
}
"""

var _carregador: Carregador
var _camera: Camera3D
var _letras: Array = []
var _mat_letras: Array = []
var _halo_mat: ShaderMaterial
var _halo: MeshInstance3D
var _apresenta: Label3D
var _varredura: OmniLight3D
var _cobertura: ColorRect
var _barra: ProgressBar
var _rotulo_carga: Label
var _t := -1.0
var _fim := false
var _quadros_prontos := 0
var _encaixes: Array = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_montar_mundo()
	_montar_letras()
	_montar_interface()
	_carregador = Carregador.new()
	add_child(_carregador)


# -----------------------------------------------------------------------------
#  Cenário: vazio escuro, piso espelhado, feixes de luz
# -----------------------------------------------------------------------------
func _montar_mundo() -> void:
	var env := Environment.new()
	var ceu := Sky.new()
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_CEU
	sm.shader = sh
	ceu.sky_material = sm
	ceu.radiance_size = Sky.RADIANCE_SIZE_256
	env.background_mode = Environment.BG_SKY
	env.sky = ceu
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.4
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 1.1
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(1, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(5, 0.6)
	env.fog_enabled = true
	env.fog_light_color = Color(0.004, 0.008, 0.016)
	env.fog_density = 0.02
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.set_meta("quer_ssr", true)
	Game.ajustar_ambiente(env)
	env.volumetric_fog_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# piso espelhado
	var piso := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	piso.mesh = pm
	var mp := StandardMaterial3D.new()
	mp.albedo_color = Color(0.01, 0.012, 0.016)
	mp.metallic = 0.55
	mp.roughness = 0.32
	mp.metallic_specular = 0.35
	piso.material_override = mp
	piso.position = Vector3(0, -2.6, 0)
	add_child(piso)
	# luzes: chave quente, contraluz fria e a luz que varre o letreiro
	var chave := DirectionalLight3D.new()
	chave.rotation_degrees = Vector3(-25, -30, 0)
	chave.light_energy = 0.6
	chave.light_color = Color(1.0, 0.9, 0.8)
	add_child(chave)
	var contra := SpotLight3D.new()
	contra.position = Vector3(0, 9, -8)
	contra.rotation_degrees = Vector3(-60, 0, 0)
	contra.light_color = Color(0.3, 0.7, 1.0)
	contra.light_energy = 6.0
	contra.spot_range = 30.0
	contra.spot_angle = 50.0
	add_child(contra)
	_varredura = OmniLight3D.new()
	_varredura.light_color = Color(1.0, 0.95, 0.85)
	_varredura.light_energy = 0.0
	_varredura.omni_range = 9.0
	_varredura.position = Vector3(-20, 1.5, 3.0)
	add_child(_varredura)
	# feixes de luz verticais ao fundo
	var mat_raio := Shaders.material("raio_luz", {"cor": Color(0.35, 0.7, 1.0), "intensidade": 0.18})
	for i in 5:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(2.5 + i * 0.4, 40.0)
		q.mesh = qm
		q.material_override = mat_raio
		q.position = Vector3(-16.0 + i * 8.0, 12.0, -14.0 - (i % 2) * 6.0)
		q.rotation_degrees = Vector3(0, 0, -8.0 + i * 4.0)
		add_child(q)
	# poeira no ar
	var poeira := Efeitos.ambiente_particulas(Color(0.8, 0.9, 1.0, 0.35), 220, Vector3(30, 12, 20), 0.05, Vector3(0, 0.05, 0))
	add_child(poeira)
	# halo que se desenha atrás das letras
	_halo = MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(15, 15)
	_halo.mesh = hq
	_halo_mat = ShaderMaterial.new()
	var hs := Shader.new()
	hs.code = SHADER_HALO
	_halo_mat.shader = hs
	_halo.material_override = _halo_mat
	_halo.position = Vector3(0, 0.6, -3.0)
	add_child(_halo)

	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.far = 400.0
	_camera.position = Vector3(1.5, 0.6, 15.0)
	add_child(_camera)
	_camera.make_current()


# -----------------------------------------------------------------------------
#  Letras 3D
# -----------------------------------------------------------------------------
func _montar_letras() -> void:
	var fonte := load(UI.FONTE_TITULO) as FontFile
	var sh := Shader.new()
	sh.code = SHADER_LETRA
	var rng := RandomNumberGenerator.new()
	rng.seed = 2077
	var linhas := [[LINHA1, 118, 0.0105, 0.95, 0.4], [LINHA2, 78, 0.0105, -1.25, 0.3]]
	var indice := 0
	for linha in linhas:
		var texto: String = linha[0]
		var tam: int = linha[1]
		var px: float = linha[2]
		var y: float = linha[3]
		var esp: float = linha[4]
		var extra := 0.62 if texto == LINHA2 else 0.1
		# largura total para centralizar
		var larguras: Array = []
		var total := 0.0
		for ch in texto:
			var w := fonte.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x * px
			if ch == " ":
				w *= 0.9
			larguras.append(w)
			total += w + extra
		total -= extra
		var x := -total * 0.5
		for i in texto.length():
			var ch := texto[i]
			var w: float = larguras[i]
			if ch != " ":
				var tm := TextMesh.new()
				tm.text = ch
				tm.font = fonte
				tm.font_size = tam
				tm.pixel_size = px
				tm.depth = esp
				tm.curve_step = 0.6
				var mi := MeshInstance3D.new()
				mi.mesh = tm
				var mat := ShaderMaterial.new()
				mat.shader = sh
				mi.material_override = mat
				add_child(mi)
				var final := Vector3(x + w * 0.5, y, 0.0)
				# parte de longe, girando, de um ponto aleatório em volta da câmera
				var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1.0), rng.randf_range(-0.4, 1.0)).normalized()
				var inicio := final + dir * rng.randf_range(14.0, 26.0)
				var giro := Vector3(rng.randf_range(-6, 6), rng.randf_range(-8, 8), rng.randf_range(-6, 6))
				mi.position = inicio
				mi.visible = false
				_letras.append({"no": mi, "ini": inicio, "fim": final, "giro": giro, "t0": 0.55 + indice * 0.085, "dur": 0.85, "encaixou": false})
				_mat_letras.append(mat)
				indice += 1
			x += w + extra
	_apresenta = Label3D.new()
	_apresenta.text = "A P R E S E N T A"
	_apresenta.font = UI.fonte_texto()
	_apresenta.font_size = 64
	_apresenta.pixel_size = 0.006
	_apresenta.modulate = Color(0.75, 0.85, 1.0, 0.0)
	_apresenta.outline_size = 0
	_apresenta.position = Vector3(0, -2.75, 0.4)
	add_child(_apresenta)


# -----------------------------------------------------------------------------
#  Interface: cobertura preta e indicador de carregamento
# -----------------------------------------------------------------------------
func _montar_interface() -> void:
	var camada := CanvasLayer.new()
	camada.layer = 50
	add_child(camada)
	var raiz := Control.new()
	UI.tela_cheia(raiz)
	raiz.theme = UI.tema()
	camada.add_child(raiz)
	_cobertura = ColorRect.new()
	_cobertura.color = Color.BLACK
	UI.tela_cheia(_cobertura)
	raiz.add_child(_cobertura)
	_barra = UI.barra(UI.COR_PRIMARIA, 240.0, 5.0)
	_barra.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_barra.position = Vector2(-300, -64)
	_barra.value = 0.0
	raiz.add_child(_barra)
	_rotulo_carga = UI.rotulo("PREPARANDO A GALÁXIA", 16, UI.COR_APAGADA, 2)
	_rotulo_carga.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_rotulo_carga.position = Vector2(-300, -96)
	raiz.add_child(_rotulo_carga)


# -----------------------------------------------------------------------------
#  Animação
# -----------------------------------------------------------------------------
func _process(delta: float) -> void:
	var p := _carregador.progresso if is_instance_valid(_carregador) else 1.0
	var carregado := not is_instance_valid(_carregador) or _carregador.pronto
	_barra.value = p * 100.0
	_rotulo_carga.text = "PREPARANDO A GALÁXIA   %d%%" % int(p * 100.0)
	var mostrar_carga := not carregado
	_barra.visible = mostrar_carga
	_rotulo_carga.visible = mostrar_carga
	# só começa depois que os shaders da própria abertura estão prontos
	if _t < 0.0:
		if is_instance_valid(_carregador) and _carregador.base_pronta:
			_quadros_prontos += 1
		if _quadros_prontos > 3 or carregado:
			_t = 0.0
			Game.sfx.tocar("sopro", -8.0, 0.0)
		return
	_t += delta
	_cobertura.color.a = clampf(1.0 - _t / 0.6, 0.0, 1.0) if _t < DURACAO - 0.8 else clampf((_t - (DURACAO - 0.8)) / 0.7, 0.0, 1.0)
	# letras voando para o lugar
	var todas := true
	for d in _letras:
		var mi: MeshInstance3D = d["no"]
		var k := clampf((_t - float(d["t0"])) / float(d["dur"]), 0.0, 1.0)
		mi.visible = _t >= float(d["t0"])
		var e := 1.0 - pow(1.0 - k, 4.0)
		var fim: Vector3 = d["fim"]
		mi.position = (d["ini"] as Vector3).lerp(fim, e)
		var g: Vector3 = d["giro"]
		mi.rotation = g * (1.0 - e)
		mi.scale = Vector3.ONE * lerpf(0.4, 1.0, e)
		if k >= 1.0 and not bool(d["encaixou"]):
			d["encaixou"] = true
			Efeitos.faisca(self, fim + Vector3(0, 0, 0.3), Color(1.0, 0.7, 0.35))
			Game.sfx.tocar("impacto_metal", -20.0, 0.15)
			_encaixes.append(_t)
		if k < 1.0:
			todas = false
	# bordas acendem quando o letreiro se completa
	var ultimo: Dictionary = _letras[_letras.size() - 1]
	var t_completo := float(ultimo["t0"]) + float(ultimo["dur"])
	var rev := clampf((_t - t_completo) / 0.5, 0.0, 1.0)
	var varr := lerpf(-18.0, 18.0, clampf((_t - t_completo - 0.6) / 1.6, 0.0, 1.0))
	for m in _mat_letras:
		(m as ShaderMaterial).set_shader_parameter("revelar", 0.15 + rev * 0.85)
		(m as ShaderMaterial).set_shader_parameter("varredura", varr)
	if todas and not has_meta("estrondo"):
		set_meta("estrondo", true)
		Game.sfx.tocar("braam", -4.0, 0.0)
	if _t > t_completo + 0.6 and not has_meta("brilho"):
		set_meta("brilho", true)
		Game.sfx.tocar("brilho", -12.0, 0.0)
	_varredura.position.x = varr
	_varredura.light_energy = 4.0 * sin(clampf((_t - t_completo - 0.6) / 1.6, 0.0, 1.0) * PI)
	# halo desenhando-se
	_halo_mat.set_shader_parameter("progresso", clampf((_t - t_completo + 0.4) / 1.4, 0.0, 1.0))
	_halo_mat.set_shader_parameter("intensidade", 1.0 + rev * 0.6)
	_apresenta.modulate.a = clampf((_t - t_completo - 1.0) / 0.8, 0.0, 0.9)
	# câmera: recua e contorna devagar; leve tremor a cada encaixe
	var c := clampf(_t / DURACAO, 0.0, 1.0)
	var tremor := 0.0
	for te in _encaixes:
		tremor += maxf(0.0, 0.12 - (_t - float(te))) * 0.25
	_camera.position = Vector3(lerpf(2.2, -1.2, c), lerpf(0.2, 0.9, c) + randf_range(-1, 1) * tremor, lerpf(13.5, 17.5, c))
	_camera.look_at(Vector3(0, 0.1, 0), Vector3.UP)
	if _t >= DURACAO:
		_concluir()


func _unhandled_input(event: InputEvent) -> void:
	if _fim or _t < 0.6:
		return
	if event.is_action_pressed("atirar") or event.is_action_pressed("ui_accept") or event.is_action_pressed("pausar") or event.is_action_pressed("interagir"):
		_t = maxf(_t, DURACAO - 0.8)
		get_viewport().set_input_as_handled()


func _concluir() -> void:
	if _fim:
		return
	if is_instance_valid(_carregador) and not _carregador.pronto:
		# segura na tela preta mostrando o carregamento até terminar
		_t = DURACAO
		return
	_fim = true
	Game.ir_para_titulo()

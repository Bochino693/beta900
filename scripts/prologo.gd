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
##    6. Na nave-hospital Esperança, Vega entrega a X-2 Harpia (a nave do Ato II).
##
##  roteiro = "final"    → Epílogo — A QUEDA DO TRONO (depois de Zênite)
##    1. O Trono Supremo despenca no abismo de Zênite.
##    2. A X-1 e o ala voltam a voar juntos sob o núcleo da Galáxia X.
##    3. A frota da TEG volta para casa pelo Portal Antigo.
##    4. Estação Aurora reconstruída: Vega condecora os dois pilotos.
##    Depois do cartão "FIM", os créditos sobem e o jogo volta ao título.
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
			{"id": "entrega", "local": "NAVE-HOSPITAL ESPERANÇA", "sub": "CONVÉS DE POPA · PROTÓTIPO X-2", "dur": 21.0,
				"falas": [[0.8, "A X-1 pousou na Esperança com o casco aberto e um motor morto. No convés de popa, os engenheiros da TEG passaram a noite montando um caça que ainda nem tinha nome."],
					[8.4, "{NOME}, a X-1 cumpriu o dever. Esta é a X-2 Harpia: blindagem com a liga de Ferrum, três canhões e um canopi blindado. É mais pesada e menos ágil — mas foi feita para voltar inteira.", "ALMIRANTE VEGA"],
					[16.4, "Não sei se {ALA} ainda está lá fora. Sei que você está. A Harpia é sua, Tenente.", "ALMIRANTE VEGA"]]},
		],
	},
	"final": {
		"cartao": ["E P Í L O G O", "FIM", "Os povos de Ártemis estão livres. Obrigado por jogar!"],
		"destino": "",
		"planos": [
			{"id": "queda", "local": "ZÊNITE", "sub": "A QUEDA DO TRONO SUPREMO", "dur": 13.0,
				"falas": [[0.8, "O Trono Supremo despencou no abismo de Zênite. A Coroa se apagou — e, sem ela, a Armada inteira parou no ar, como uma marionete de cordas cortadas."]]},
			{"id": "reencontro", "local": "CÉU DE ZÊNITE", "sub": "GALÁXIA X", "dur": 15.0,
				"falas": [[0.6, "Eu disse que te alcançava lá fora, lembra? Só não imaginei que seria você a vir me buscar.", "TENENTE {ALA}"],
					[7.6, "Os dois ases do Esquadrão Corvo voavam juntos outra vez — agora sob o céu de outra galáxia."]]},
			{"id": "retorno", "local": "PORTAL ANTIGO", "sub": "O CAMINHO DE CASA", "dur": 13.0,
				"falas": [[0.8, "A frota da TEG voltou pelo Portal Antigo, levando para casa os povos de Ártemis. Nenhum mundo voltaria a se ajoelhar diante de um trono."]]},
			{"id": "cerimonia", "local": "ESTAÇÃO AURORA", "sub": "RECONSTRUÍDA · ÓRBITA DE NERÍDIA", "dur": 19.0,
				"falas": [[0.8, "Meses depois, na Estação Aurora reconstruída, a TEG inteira se reuniu."],
					[5.6, "Tenente {NOME}. Tenente {ALA}. Pela coragem além de qualquer dever, a TEG concede a vocês a Estrela de Ártemis.", "ALMIRANTE VEGA"],
					[13.2, "Dois pilotos, uma tropa — e um universo livre outra vez."]]},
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
var _fala_t0 := 0.0      # quando a fala atual começou
var _fala_voz := false   # a fala atual tem voz (Game.voz): o texto segue a fala
var _fim_plano := 0.0    # o plano estica se uma fala ainda não acabou
var _tique := 0
var _quad_brilho: QuadMesh
var _mat_motor: StandardMaterial3D


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if not ROTEIROS.has(roteiro):
		roteiro = "prologo"
	_planos = ROTEIROS[roteiro]["planos"]
	# a X-2 Harpia é entregue no fim do ataque (vale mesmo pulando a cena)
	if roteiro == "ataque" and not Game.aventura_ativa and not Game.arcade_ativo:
		Inventario.entregar_nave("nave_harpia")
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
	Game.musica.tocar({"prologo": "prologo", "ataque": "cinematica", "final": "zenite"}.get(roteiro, "prologo"))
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
	_fala_voz = false
	_fim_plano = float((_planos[i] as Dictionary)["dur"])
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
		"entrega":
			_animar = _montar_entrega(_raiz)
		"queda":
			_animar = _montar_queda(_raiz)
		"reencontro":
			_animar = _montar_reencontro(_raiz)
		"retorno":
			_animar = _montar_retorno(_raiz)
		"cerimonia":
			_animar = _montar_cerimonia(_raiz)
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
	# narração e falas: cada uma espera a voz da anterior terminar; o texto
	# aparece no ritmo da fala e o plano só acaba quando a última fala acaba
	var falas: Array = d["falas"]
	var voz: Voz = Game.voz
	var ocupada := voz != null and voz.falando_agora(self)
	var prox := _fala_atual + 1
	if prox < falas.size() and _t_plano >= float(falas[prox][0]) and not ocupada:
		_fala_atual = prox
		var f: Array = falas[prox]
		var cru := str(f[1])
		var titulo := str(f[2]) if f.size() > 2 else "NARRADOR"
		_narracao.text = Game.txt(cru)
		_quem.text = Game.txt(str(f[2])).to_upper() if f.size() > 2 else ""
		_narracao.visible_characters = 0
		_fala_t0 = _t_plano
		# o texto exibido: a Voz acha o cru dele (Game.txt_cru), sem confundir o nome do jogador
		_fala_voz = voz != null and voz.falar(titulo, _narracao.text, self) > 0.0
		ocupada = _fala_voz
	if ocupada:
		_fim_plano = maxf(_fim_plano, _t_plano + voz.restante() + 0.7)
	elif _fala_atual + 1 < falas.size() and _t_plano > _fim_plano - 0.6:
		_fim_plano = _t_plano + 0.6
	if _fala_atual >= 0:
		var total := _narracao.text.length()
		var n := int((_t_plano - _fala_t0) * VEL_TEXTO)
		if _fala_voz:
			n = voz.caracteres_visiveis(total) if ocupada else total
		n = mini(n, total)
		if n > _narracao.visible_characters and n <= total:
			_tique += 1
			if _tique % 3 == 0:
				Game.sfx.tocar("tink", -34.0, 0.2)
		_narracao.visible_characters = n
	# local / data no canto
	var a := clampf((_t_plano - 0.4) / 0.6, 0.0, 1.0) * clampf((_fim_plano - _t_plano) / 0.6, 0.0, 1.0)
	_local.modulate.a = a
	_sub.modulate.a = a * 0.8
	_linha_local.scale.x = clampf((_t_plano - 0.2) / 0.7, 0.0, 1.0)
	var fim := clampf((_fim_plano - _t_plano) / 0.5, 0.0, 1.0)
	_narracao.modulate.a = fim
	_quem.modulate.a = fim * 0.9
	_dica.modulate.a = clampf((_t_total - 2.0) / 1.0, 0.0, 0.55)
	if _t_plano >= _fim_plano and not _trocando:
		if _plano + 1 < _planos.size():
			_ir_para(_plano + 1)
		else:
			_mostrar_cartao()


func _unhandled_input(event: InputEvent) -> void:
	if _encerrando or _t_total < 1.0:
		return
	if event.is_action_pressed("pausar") or event.is_action_pressed("ui_accept") or event.is_action_pressed("atirar"):
		get_viewport().set_input_as_handled()
		if Game.voz != null:
			Game.voz.parar()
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
	var nave := Modelos.nave_jogador("x1")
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
	var x1 := Modelos.nave_jogador("x1")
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
		if grande and n.has_meta("escala"):
			esc = 0.55  # o cruzador esculpido já tem ~560 m: só um ajuste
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
		# o esculpido já vem em ~560 m; só a reserva procedural precisa crescer
		n.scale = Vector3.ONE * (0.75 if n.has_meta("escala") else 14.0)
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
			if not n.has_meta("_voo_t"):
				n.scale = Vector3.ONE * 2.6
				n.basis = Basis.looking_at((prox - p).normalized(), Vector3.UP).scaled(Vector3.ONE * 2.6)
			_voar(n, p, t, 60.0)
		# defensores da TEG perseguindo
		for i in defensores.size():
			var n: Node3D = defensores[i][0]
			var alvo: Node3D = cacadores[i][0]
			var atras := alvo.global_position + alvo.global_transform.basis.z.normalized() * 40.0
			if not n.has_meta("_voo_t"):
				n.scale = Vector3.ONE * 2.2
			_voar(n, atras + Vector3(sin(t + float(defensores[i][1])) * 6.0, 4.0, 0), t, 60.0)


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
	var nave := Modelos.nave_jogador("x1")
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
		_voar(nave, Vector3(sin(t * 1.1) * 6.0, 120.0 + sin(t * 0.8) * 3.0, z), t, 12.0)
		_chamas(nave, 1.2 if t < 12.5 else 1.9)
		# 0–6,5 s ao lado; depois faz a curva e volta para a batalha, rumo à estação
		if t < 6.5:
			if not ala.has_meta("_voo_t"):
				ala.scale = Vector3.ONE * 2.0
			_voar(ala, nave.position + Vector3(9.0, 1.5, 4.0), t, 12.0)
			estado["ala_ini"] = ala.position
		elif t < 10.6:
			var u := clampf((t - 6.5) / 4.1, 0.0, 1.0)
			var ini: Vector3 = estado["ala_ini"]
			var ctrl := ini + Vector3(70.0, 8.0, -30.0)
			var fim := ini + Vector3(55.0, 22.0, 150.0)
			var p := ini.lerp(ctrl, u).lerp(ctrl.lerp(fim, u), u)
			var u2 := minf(u + 0.02, 1.0)
			var p2 := ini.lerp(ctrl, u2).lerp(ctrl.lerp(fim, u2), u2)
			_voar(ala, p, t, 12.0)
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
			if not cc.has_meta("_voo_t"):
				cc.scale = Vector3.ONE * 2.2
				cc.basis = Basis.looking_at((perto - origem).normalized(), Vector3.UP).scaled(Vector3.ONE * 2.2)
			_voar(cc, pos, t, 25.0)
			cc.visible = t > 6.8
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
#  ATAQUE 6. Esperança: a Almirante Vega entrega a X-2 Harpia
# -----------------------------------------------------------------------------
## Convés de popa aberto para o espaço. A Harpia aparece primeiro como
## holograma de projeto girando no escuro; os holofotes acendem um a um e o
## caça real "se materializa" no lugar do holograma, sobre a mesa giratória.
## A X-1, avariada, fica ao fundo com faíscas de solda.
func _montar_entrega(r: Node3D) -> Callable:
	var env := _env_espaco(Color(0.05, 0.16, 0.36), Color(0.42, 0.12, 0.16), Vector3(9, 3, 5), 0.85)
	env.ambient_light_color = Color(0.16, 0.19, 0.27)
	env.ambient_light_energy = 0.3
	_we.environment = env
	var pos_sol := Vector3(-5200, 1400, -3600)
	_sol(r, pos_sol, Color(1.0, 0.86, 0.72), 0.55)
	_estrela(r, pos_sol, 70.0, 4.0)
	# Ferrum e a frota que sobrou aparecem pela boca do hangar (+Z)
	_planeta(r, "ferrum", 1500.0, Vector3(1700, 350, 4950), pos_sol, 128, 0.003)
	_hangar_esperanca(r)
	# a frota que sobrou, reagrupada ao longe
	for par in [[Vector3(-90.0, 40.0, 300.0), 0.4], [Vector3(140.0, 62.0, 460.0), -0.3]]:
		var f: Variant = Modelos.do_modulo("criar", "teg_fragata")
		if f is Node3D:
			var fr := f as Node3D
			r.add_child(fr)
			_dimensionar(fr, 90.0)
			fr.position += par[0]
			fr.rotation.y = par[1]
			Modelos.desligar_sombras(fr)
	# mesa giratória, guindastes e faixas de luz do convés (superfície dura)
	var st_corpo := SurfaceTool.new()
	var st_det := SurfaceTool.new()
	var st_luz := SurfaceTool.new()
	var st_ambar := SurfaceTool.new()
	for st: SurfaceTool in [st_corpo, st_det, st_luz, st_ambar]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Saque.torno(st_corpo, PackedVector2Array([Vector2(0, 0.44), Vector2(5.0, 0.44), Vector2(5.12, 0.39), Vector2(5.7, 0.39),
		Vector2(5.84, 0.3), Vector2(5.84, 0.0)]), 32)
	for k in 16:
		var a := TAU * k / 16.0
		var d := Vector3(cos(a), 0, sin(a))
		var b := Basis(d.cross(Vector3.UP).normalized(), Vector3.UP, d)
		Saque.caixa(st_luz, Vector3(0.08, 0.025, 0.42), 0.01, Transform3D(b, d * 5.42 + Vector3(0, 0.4, 0)))
		if k % 4 == 1:
			Saque.caixa(st_det, Vector3(0.7, 0.16, 0.5), 0.04, Transform3D(b, d * 4.1 + Vector3(0, 0.52, 0)))
	var giro := Node3D.new()
	r.add_child(giro)
	var st_giro := SurfaceTool.new()
	st_giro.begin(Mesh.PRIMITIVE_TRIANGLES)
	Saque.torno(st_giro, PackedVector2Array([Vector2(0, 1.0), Vector2(0.4, 1.0), Vector2(0.5, 0.92), Vector2(0.5, 0.7),
		Vector2(0.72, 0.58), Vector2(0.8, 0.44)]), 8, Transform3D.IDENTITY, [], PI / 8.0)
	Saque.caixa(st_giro, Vector3(0.6, 0.18, 3.4), 0.05, Transform3D(Basis.IDENTITY, Vector3(0, 1.07, 0.3)))
	for z: float in [-0.9, 1.3]:
		Saque.caixa(st_giro, Vector3(1.9, 0.14, 0.46), 0.04, Transform3D(Basis.IDENTITY, Vector3(0, 1.14, z)))
	# guindastes de manutenção dos dois lados (coluna, lança, refletor)
	for lado: float in [-1.0, 1.0]:
		var x := lado * 8.2
		Saque.caixa(st_det, Vector3(1.4, 0.3, 1.4), 0.06, Transform3D(Basis.IDENTITY, Vector3(x, 0.15, -0.6)))
		Saque.caixa(st_corpo, Vector3(0.62, 7.4, 0.62), 0.07, Transform3D(Basis.IDENTITY, Vector3(x, 3.9, -0.6)))
		for y: float in [1.6, 3.4, 5.2]:
			Saque.caixa(st_det, Vector3(0.74, 0.12, 0.74), 0.03, Transform3D(Basis.IDENTITY, Vector3(x, y, -0.6)))
		Saque.caixa(st_corpo, Vector3(4.6, 0.42, 0.56), 0.06, Transform3D(Basis.IDENTITY, Vector3(x - lado * 2.0, 7.35, -0.6)))
		var esc := Basis(Vector3.BACK, lado * 0.62)
		Saque.caixa(st_det, Vector3(0.18, 2.6, 0.18), 0.03, Transform3D(esc, Vector3(x - lado * 0.75, 6.45, -0.6)))
		Saque.caixa(st_det, Vector3(0.9, 0.42, 0.7), 0.06, Transform3D(Basis.IDENTITY, Vector3(x - lado * 4.0, 7.0, -0.6)))
		Saque.caixa(st_luz, Vector3(0.66, 0.03, 0.46), 0.01, Transform3D(Basis.IDENTITY, Vector3(x - lado * 4.0, 6.78, -0.6)))
		Saque.caixa(st_ambar, Vector3(0.08, 0.08, 0.08), 0.01, Transform3D(Basis.IDENTITY, Vector3(x, 7.66, -0.6)))
	# faixas de pouso do convés
	for i in 22:
		var z := -46.0 + i * 4.4
		if z < -36.0 or z > 38.0:
			continue
		for lado: float in [-1.0, 1.0]:
			Saque.caixa(st_luz if i % 2 == 0 else st_ambar, Vector3(0.9, 0.04, 0.22), 0.01, Transform3D(Basis.IDENTITY, Vector3(lado * 13.5, 0.02, z)))
	var m_mesa := Modelos.shader_mat("casco", {"cor": Color(0.19, 0.2, 0.22), "cor_ventre": Color(0.16, 0.17, 0.19), "metal": 0.65, "rugos": 0.32,
		"desgaste": 0.45, "sujeira": 0.35, "paineis": 0.6, "escala_painel": 1.1, "variacao": 0.05})
	var m_det := Modelos.shader_mat("casco", {"cor": Color(0.4, 0.42, 0.45), "cor_ventre": Color(0.34, 0.35, 0.38), "cor_metal": Color(0.8, 0.8, 0.82),
		"metal": 0.75, "rugos": 0.3, "desgaste": 0.8, "sujeira": 0.4, "paineis": 0.0})
	for par in [[st_corpo, m_mesa, r, true], [st_det, m_det, r, true], [st_luz, Modelos.brilho(Color(0.3, 0.85, 1.0), 3.2), r, false],
			[st_ambar, Modelos.brilho(Color(1.0, 0.55, 0.15), 3.0), r, false], [st_giro, m_det, giro, true]]:
		var mi := MeshInstance3D.new()
		mi.mesh = (par[0] as SurfaceTool).commit()
		mi.material_override = par[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if par[3] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(par[2] as Node3D).add_child(mi)
	# a Harpia real (com a pintura do jogador) e o holograma de projeto no mesmo lugar
	var nave := Modelos.nave_jogador("harpia")
	giro.add_child(nave)
	Inventario.pintar(nave)
	var cx := _caixa(nave)
	nave.position = Vector3(0, 1.22 - float(nave.get_meta("ventre_y", cx.position.y)), 0.0)
	nave.visible = false
	var holo := Modelos.nave_jogador("harpia")
	giro.add_child(holo)
	holo.position = nave.position
	_holografar(holo, Color(0.3, 0.8, 1.0), 1.0)
	var mat_holo: ShaderMaterial = null
	for n in holo.find_children("*", "MeshInstance3D", true, false):
		mat_holo = (n as MeshInstance3D).material_override as ShaderMaterial
		if mat_holo != null:
			break
	# a X-1 avariada ao fundo, com um refletor de solda
	var x1 := Modelos.nave_jogador("x1")
	r.add_child(x1)
	x1.position = Vector3(-15.0, 1.15, 12.0)
	x1.rotation = Vector3(0.0, -2.3, 0.06)
	for c in x1.get_meta("chamas", []):
		if is_instance_valid(c):
			(c as Node3D).visible = false
	var solda := OmniLight3D.new()
	solda.light_color = Color(1.0, 0.62, 0.3)
	solda.omni_range = 9.0
	solda.light_energy = 0.0
	solda.position = x1.position + Vector3(1.2, 1.4, -0.6)
	r.add_child(solda)
	var luz_holo := OmniLight3D.new()
	luz_holo.light_color = Color(0.3, 0.75, 1.0)
	luz_holo.omni_range = 14.0
	luz_holo.light_energy = 1.4
	luz_holo.position = Vector3(0, 2.4, 0)
	r.add_child(luz_holo)
	# holofotes: acendem um a um na revelação
	var holofotes: Array = []
	for def in [[Vector3(0.0, 12.0, 5.5), 7.4, 6.5, true], [Vector3(-8.0, 6.8, -0.6), 7.9, 5.0, false], [Vector3(8.0, 6.8, -0.6), 8.3, 5.0, false],
			[Vector3(0.0, 7.0, -12.0), 8.8, 3.5, false]]:
		var sp := SpotLight3D.new()
		sp.light_color = Color(0.92, 0.95, 1.0)
		sp.spot_range = 30.0
		sp.spot_angle = 34.0
		sp.spot_attenuation = 0.6
		sp.light_energy = 0.0
		sp.shadow_enabled = bool(def[3])
		r.add_child(sp)
		sp.look_at_from_position(def[0], Vector3(0, 1.6, 0), Vector3.UP if absf((def[0] as Vector3).normalized().y) < 0.95 else Vector3.FORWARD)
		holofotes.append({"luz": sp, "t": float(def[1]), "e": float(def[2]), "aceso": false})
	var estado := {"prox_faisca": 0.4, "motor": false}
	return func(t: float, k: float) -> void:
		giro.rotation.y = -2.1 + t * 0.12
		# revelação: o holograma some e o caça real aparece
		var rev := clampf((t - 7.6) / 1.4, 0.0, 1.0)
		nave.visible = t >= 7.6
		holo.visible = rev < 1.0
		if mat_holo:
			mat_holo.set_shader_parameter("intensidade", (1.0 - rev) * (0.9 + 0.1 * sin(t * 23.0)))
		luz_holo.light_energy = 1.4 * (1.0 - rev)
		for h in holofotes:
			var sp: SpotLight3D = h["luz"]
			var u := t - float(h["t"])
			if u >= 0.0 and not bool(h["aceso"]):
				h["aceso"] = true
				Game.sfx.tocar("impacto_metal", -12.0, 0.1)
			# acende com um tremor, como lâmpada de arco
			sp.light_energy = 0.0 if u < 0.0 else float(h["e"]) * clampf(u / 0.25, 0.0, 1.0) * (0.55 + 0.45 * (1.0 if u > 0.45 or sin(u * 90.0) > 0.0 else 0.0))
		# motores em marcha lenta no fim
		if t > 16.0 and not estado["motor"]:
			estado["motor"] = true
			Game.sfx.tocar("sopro", -14.0, 0.0)
		_chamas(nave, 0.0 if t < 16.0 else lerpf(0.05, 0.35, clampf((t - 16.0) / 1.2, 0.0, 1.0)))
		for c in nave.get_meta("chamas", []):
			if is_instance_valid(c):
				(c as Node3D).visible = t > 16.0
		# solda na X-1
		solda.light_energy = 0.0
		if t > float(estado["prox_faisca"]):
			estado["prox_faisca"] = t + randf_range(0.25, 0.9)
			Efeitos.faisca(r, x1.position + Vector3(randf_range(0.6, 1.6), randf_range(0.2, 0.9), randf_range(-1.2, 0.4)))
			estado["flash"] = t
		var fl := t - float(estado.get("flash", -9.0))
		if fl < 0.18:
			solda.light_energy = 2.4 * (1.0 - fl / 0.18)
		# câmera: holograma de perto, recua na revelação e termina baixa, de frente
		if t < 15.5:
			var u2 := clampf(t / 15.5, 0.0, 1.0)
			u2 = u2 * u2 * (3.0 - 2.0 * u2)
			var a := lerpf(-0.55, 0.75, u2)
			var dist := lerpf(10.0, 12.0, u2)
			_camera.position = Vector3(sin(a) * dist, lerpf(2.5, 3.3, u2), -cos(a) * dist)
			_camera.look_at(Vector3(0, lerpf(1.9, 2.1, u2), 0), Vector3.UP)
			_camera.fov = lerpf(46.0, 52.0, u2)
		else:
			var u3 := clampf((t - 15.5) / 6.0, 0.0, 1.0)
			_camera.position = Vector3(lerpf(-6.5, -5.2, u3), lerpf(1.25, 1.6, u3), lerpf(-9.5, -8.2, u3))
			_camera.look_at(Vector3(0.4, 2.0, -0.6), Vector3.UP)
			_camera.fov = 44.0


## Campo de força que segura a atmosfera na boca do hangar: quase invisível,
## com faixas lentas subindo e a borda acesa junto aos emissores.
const _SH_CAMPO_HANGAR := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(0.3, 0.65, 1.0);
void fragment() {
	float d_borda = min(min(UV.x, 1.0 - UV.x), 1.0 - UV.y);
	float borda = smoothstep(0.03, 0.0, d_borda);
	float faixa = smoothstep(0.82, 1.0, sin(UV.y * 14.0 - TIME * 0.9) * 0.5 + 0.5);
	float onda = 0.5 + 0.5 * sin(UV.x * 7.0 + UV.y * 3.0 + TIME * 0.5);
	float rasante = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = cor * (0.012 + faixa * onda * 0.035 + borda * 0.3 + rasante * 0.04);
}
"""

## O convés de popa da Esperança em volta da mesa giratória: piso em placas,
## paredes com nervuras, passarelas e portas de manutenção, vigas e calhas de
## luz no teto, anteparo de fundo e a boca aberta para o espaço em +Z, fechada
## por um campo de força. Nada aqui faz sombra (o sol entra pela popa).
func _hangar_esperanca(r: Node3D) -> void:
	const MX := 20.0      # meia largura (as paredes ficam em x = ±MX)
	const Z0 := -38.0     # anteparo do fundo
	const Z1 := 34.0      # boca do hangar
	const H := 12.0       # pé-direito
	var meio := (Z0 + Z1) * 0.5
	var comp := Z1 - Z0
	var I := Basis.IDENTITY
	var st_piso := SurfaceTool.new()
	var st_piso2 := SurfaceTool.new()
	var st_par := SurfaceTool.new()
	var st_det := SurfaceTool.new()
	var st_luz := SurfaceTool.new()
	var st_ambar := SurfaceTool.new()
	for st: SurfaceTool in [st_piso, st_piso2, st_par, st_det, st_luz, st_ambar]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# piso: placas de 5 x 6 m em xadrez de dois tons, com uma rampa de 6 m
	# para fora da boca; olhais de amarração nos cantos
	for i in 8:
		for j in 13:
			var c := Vector3(-MX + 2.5 + i * 5.0, -0.03, Z0 + 3.0 + j * 6.0)
			Saque.caixa(st_piso if (i + j) % 2 == 0 else st_piso2, Vector3(4.94, 0.06, 5.94), 0.02, Transform3D(I, c))
			if i > 0 and j > 0 and absf(c.x - 2.5) > 7.0:
				Saque.caixa(st_det, Vector3(0.34, 0.05, 0.34), 0.015, Transform3D(I, Vector3(c.x - 2.5, 0.01, c.z - 3.0)))
	# paredes
	for lado: float in [-1.0, 1.0]:
		var xp := lado * MX
		Saque.caixa(st_par, Vector3(0.6, H + 0.6, comp), 0.05, Transform3D(I, Vector3(xp + lado * 0.3, H * 0.5, meio)))
		# rodapé chanfrado e a linha-guia de luz rente ao piso
		Saque.caixa(st_par, Vector3(1.2, 1.2, comp), 0.08, Transform3D(Basis(Vector3.BACK, lado * 0.55), Vector3(xp - lado * 0.25, 0.3, meio)))
		Saque.caixa(st_luz, Vector3(0.08, 0.05, comp - 2.0), 0.01, Transform3D(I, Vector3(xp - lado * 1.0, 0.04, meio)))
		# nervuras a cada 6 m, com mão-francesa até a viga do teto
		for k in 13:
			var z := Z0 + k * 6.0
			Saque.caixa(st_det, Vector3(1.3, H, 1.0), 0.08, Transform3D(I, Vector3(xp - lado * 0.65, H * 0.5, z)))
			Saque.caixa(st_det, Vector3(0.6, 2.6, 0.7), 0.06, Transform3D(Basis(Vector3.BACK, lado * 0.785), Vector3(xp - lado * 1.85, H - 1.55, z)))
		# entre as nervuras: painel recuado com calha de luz; embaixo, porta de
		# manutenção (luz âmbar em cima) ou armário de ferramentas, alternados
		for k in 12:
			var zc := Z0 + 3.0 + k * 6.0
			Saque.caixa(st_det, Vector3(0.22, 3.4, 4.5), 0.05, Transform3D(I, Vector3(xp - lado * 0.11, 8.9, zc)))
			Saque.caixa(st_luz, Vector3(0.06, 0.12, 4.3), 0.01, Transform3D(I, Vector3(xp - lado * 0.05, 10.85, zc)))
			if k % 2 == 0:
				Saque.caixa(st_det, Vector3(0.28, 3.4, 2.6), 0.05, Transform3D(I, Vector3(xp - lado * 0.14, 1.7, zc)))
				Saque.caixa(st_par, Vector3(0.1, 3.2, 0.06), 0.01, Transform3D(I, Vector3(xp - lado * 0.3, 1.7, zc)))
				Saque.caixa(st_ambar, Vector3(0.08, 0.1, 1.1), 0.01, Transform3D(I, Vector3(xp - lado * 0.3, 3.6, zc)))
			else:
				Saque.caixa(st_det, Vector3(1.1, 2.1, 3.6), 0.08, Transform3D(I, Vector3(xp - lado * 0.55, 1.05, zc)))
				Saque.caixa(st_luz, Vector3(0.04, 0.5, 0.3), 0.01, Transform3D(I, Vector3(xp - lado * 1.11, 1.5, zc + 1.2)))
		# passarela a 5,6 m: piso, guarda-corpo e a luz por baixo
		var xc := xp - lado * 2.3
		Saque.caixa(st_det, Vector3(2.0, 0.16, comp), 0.03, Transform3D(I, Vector3(xc, 5.6, meio)))
		Saque.caixa(st_luz, Vector3(0.1, 0.04, comp - 1.0), 0.01, Transform3D(I, Vector3(xc, 5.5, meio)))
		for y: float in [6.15, 6.65]:
			Saque.caixa(st_det, Vector3(0.06, 0.06, comp), 0.01, Transform3D(I, Vector3(xp - lado * 3.25, y, meio)))
		for k in 25:
			Saque.caixa(st_det, Vector3(0.07, 1.0, 0.07), 0.01, Transform3D(I, Vector3(xp - lado * 3.25, 6.18, Z0 + 0.5 + k * 2.95)))
	# teto: chapa contínua, vigas sobre as nervuras, longarinas e calhas de luz
	Saque.caixa(st_par, Vector3(MX * 2.0 + 1.2, 0.5, comp), 0.05, Transform3D(I, Vector3(0, H + 0.25, meio)))
	for k in 13:
		Saque.caixa(st_det, Vector3(MX * 2.0, 0.9, 0.8), 0.06, Transform3D(I, Vector3(0, H - 0.45, Z0 + k * 6.0)))
	for xl: float in [-12.0, -4.0, 4.0, 12.0]:
		Saque.caixa(st_det, Vector3(0.7, 0.6, comp), 0.05, Transform3D(I, Vector3(xl, H - 0.3, meio)))
	for k in 12:
		for xl: float in [-8.0, 0.0, 8.0]:
			Saque.caixa(st_luz, Vector3(3.2, 0.05, 0.45), 0.01, Transform3D(I, Vector3(xl, H - 0.03, Z0 + 3.0 + k * 6.0)))
	# anteparo do fundo com a porta blindada
	Saque.caixa(st_par, Vector3(MX * 2.0, H, 0.8), 0.06, Transform3D(I, Vector3(0, H * 0.5, Z0 - 0.4)))
	for lado: float in [-1.0, 1.0]:
		Saque.caixa(st_det, Vector3(6.9, 8.0, 0.4), 0.06, Transform3D(I, Vector3(lado * 3.5, 4.0, Z0 + 0.15)))
	Saque.caixa(st_ambar, Vector3(14.0, 0.12, 0.1), 0.01, Transform3D(I, Vector3(0, 8.25, Z0 + 0.4)))
	# boca do hangar: pilares e verga pesados, soleira, emissores do campo e
	# a faixa âmbar de sinalização na verga
	Saque.caixa(st_par, Vector3(MX * 2.0 + 5.0, 2.6, 3.2), 0.12, Transform3D(I, Vector3(0, H + 0.3, Z1)))
	Saque.caixa(st_ambar, Vector3(MX * 2.0 - 1.0, 0.1, 0.16), 0.01, Transform3D(I, Vector3(0, H - 1.02, Z1 - 1.5)))
	Saque.caixa(st_det, Vector3(MX * 2.0, 0.22, 2.4), 0.05, Transform3D(I, Vector3(0, 0.0, Z1)))
	for lado: float in [-1.0, 1.0]:
		Saque.caixa(st_par, Vector3(3.2, H + 1.6, 3.2), 0.12, Transform3D(I, Vector3(lado * (MX + 0.9), (H + 1.6) * 0.5, Z1)))
		for y: float in [1.4, 4.2, 7.0, 9.8]:
			Saque.caixa(st_det, Vector3(0.5, 0.9, 0.6), 0.04, Transform3D(I, Vector3(lado * (MX - 0.95), y, Z1 - 0.2)))
			Saque.caixa(st_luz, Vector3(0.12, 0.6, 0.12), 0.01, Transform3D(I, Vector3(lado * (MX - 1.25), y, Z1 - 0.2)))
	var m_piso := Modelos.shader_mat("casco", {"cor": Color(0.15, 0.16, 0.18), "cor_ventre": Color(0.15, 0.16, 0.18), "metal": 0.6, "rugos": 0.3,
		"desgaste": 0.55, "sujeira": 0.5, "paineis": 0.0, "variacao": 0.04})
	var m_piso2 := Modelos.shader_mat("casco", {"cor": Color(0.12, 0.13, 0.15), "cor_ventre": Color(0.12, 0.13, 0.15), "metal": 0.6, "rugos": 0.36,
		"desgaste": 0.5, "sujeira": 0.55, "paineis": 0.0, "variacao": 0.04})
	var m_par := Modelos.shader_mat("casco", {"cor": Color(0.2, 0.22, 0.25), "cor_ventre": Color(0.17, 0.18, 0.21), "metal": 0.5, "rugos": 0.42,
		"desgaste": 0.35, "sujeira": 0.4, "paineis": 0.7, "escala_painel": 0.9, "variacao": 0.06})
	var m_det := Modelos.shader_mat("casco", {"cor": Color(0.32, 0.34, 0.37), "cor_ventre": Color(0.28, 0.29, 0.32), "cor_metal": Color(0.75, 0.76, 0.78),
		"metal": 0.7, "rugos": 0.32, "desgaste": 0.7, "sujeira": 0.35, "paineis": 0.0})
	for par in [[st_piso, m_piso], [st_piso2, m_piso2], [st_par, m_par], [st_det, m_det],
			[st_luz, Modelos.brilho(Color(0.55, 0.85, 1.0), 2.6)], [st_ambar, Modelos.brilho(Color(1.0, 0.55, 0.15), 2.6)]]:
		var mi := MeshInstance3D.new()
		mi.mesh = (par[0] as SurfaceTool).commit()
		mi.material_override = par[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_child(mi)
	# o campo de força na boca
	var campo := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(MX * 2.0 - 1.6, H - 1.0)
	campo.mesh = qm
	var mc := ShaderMaterial.new()
	mc.shader = Shader.new()
	mc.shader.code = _SH_CAMPO_HANGAR
	campo.material_override = mc
	campo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	campo.position = Vector3(0, (H - 1.0) * 0.5, Z1 - 0.2)
	r.add_child(campo)
	# o nome do convés pintado na verga, de frente para quem está no hangar
	var placa := Label3D.new()
	placa.text = "ESPERANÇA · CONVÉS DE POPA 7"
	placa.font = UI.fonte_titulo()
	placa.font_size = 64
	placa.pixel_size = 0.014
	placa.modulate = Color(0.85, 0.88, 0.92, 0.85)
	placa.outline_size = 0
	placa.shaded = true
	placa.position = Vector3(0, H + 0.35, Z1 - 1.62)
	placa.rotation.y = PI
	r.add_child(placa)
	# luzes de preenchimento frias (o teto "acende" o convés)
	for z: float in [-14.0, 16.0]:
		var l := OmniLight3D.new()
		l.light_color = Color(0.6, 0.78, 1.0)
		l.omni_range = 26.0
		l.omni_attenuation = 1.4
		l.light_energy = 0.55
		l.position = Vector3(0, H - 1.5, z)
		r.add_child(l)


# -----------------------------------------------------------------------------
#  EPÍLOGO (roteiro "final"): utilidades
# -----------------------------------------------------------------------------
## Modelos do Ato III, carregados pelo caminho (não dependem do cache de classes).
const _SUP := preload("res://scripts/modelos_supremos.gd")

## Céu de Zênite: o núcleo da Galáxia X no alto, horizonte em brasa, névoa.
func _env_zenite(intensidade: float, nevoa: float) -> Environment:
	var env := _env_base()
	env.background_mode = Environment.BG_SKY
	env.sky = _SUP.ceu_galaxia_x({"dir_nucleo": Vector3(0.12, 0.42, -1.0), "tam_nucleo": 0.5,
			"normal_disco": Vector3(0.25, 1.0, 0.35), "intensidade": intensidade, "horizonte": 1.0,
			"cor_horizonte": Color(0.5, 0.24, 0.1), "cor_chao": Color(0.03, 0.018, 0.012)})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.32, 0.26)
	env.ambient_light_energy = 0.45
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_light_color = Color(0.17, 0.09, 0.045)
	env.fog_sun_scatter = 0.15
	env.fog_density = nevoa
	env.fog_sky_affect = 0.0
	env.volumetric_fog_density = nevoa * 1.6
	env.volumetric_fog_albedo = Color(0.85, 0.6, 0.42)
	env.volumetric_fog_emission = Color(0.006, 0.0025, 0.001)
	env.volumetric_fog_anisotropy = 0.15
	env.volumetric_fog_length = 260.0
	env.set_meta("quer_volumetrica", true)
	Game.ajustar_ambiente(env)
	return env


## Piso de ônix de Zênite; o Abismo do Trono se abre de z = inicio para -Z.
func _chao_zenite(r: Node3D, inicio: float, centro: Vector3, tamanho: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = _SUP.SHADER_CHAO
	m.set_shader_parameter("meia_avenida", _SUP.ZENITE_AVENIDA)
	m.set_shader_parameter("meia_abismo", _SUP.ZENITE_ABISMO)
	m.set_shader_parameter("inicio_abismo", inicio)
	var chao := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(tamanho, tamanho)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	chao.mesh = pm
	chao.material_override = m
	chao.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chao.position = centro
	r.add_child(chao)


## Torres de Zênite (MultiMesh): uma fileira perto do centro e a silhueta ao longe.
func _cidade_zenite(r: Node3D, y: float, z0: float, z1: float, x_min: float, semente: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var por := {"cid_torre_a": [], "cid_torre_b": [], "cid_obelisco": []}
	var chaves: Array = por.keys()
	for i in 120:
		var lado := -1.0 if i % 2 == 0 else 1.0
		var perto := i < 50
		var x := lado * (rng.randf_range(x_min, x_min + 110.0) if perto else rng.randf_range(x_min + 150.0, 1400.0))
		var s := rng.randf_range(5.0, 9.0) if perto else rng.randf_range(8.0, 18.0)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.5), s))
		(por[chaves[i % 3]] as Array).append(Transform3D(b, Vector3(x, y, rng.randf_range(z1, z0))))
	for pfx in por:
		_SUP.multipecas(r, str(pfx), por[pfx], "cid", 3000.0)


## A Cidadela Suprema ao longe (torre-coroa cercada de seis torres).
func _cidadela_zenite(r: Node3D, pos: Vector3) -> void:
	var cid := Node3D.new()
	cid.position = pos
	r.add_child(cid)
	var centro := _SUP.pivo(cid, "Centro")
	centro.scale = Vector3(26, 24, 26)
	_SUP.encaixar(centro, "cid_torre_b", _SUP.mats("cid"))
	var xf: Array = []
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		var s := 14.0 + (i % 2) * 4.0
		xf.append(Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * s), Vector3(cos(a), 0, sin(a)) * 150.0))
	_SUP.multipecas(cid, "cid_torre_a", xf, "cid", 600.0)
	_SUP.halo(cid, Vector3(0, 430, 0), 60.0, Color(1.0, 0.6, 0.25), 0.5)
	Modelos.desligar_sombras(cid)


## Caixas repetidas (paredes, nervuras, faixas de luz) numa só MultiMesh.
func _caixas(r: Node3D, mat: Material, xfs: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Modelos.cubo()
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2000.0
	r.add_child(mi)


## Nave de um módulo HD com tamanho fixo (maior dimensão), sem sombras.
func _nave_hd(r: Node3D, tipo: String, reserva: String, tamanho: float) -> Node3D:
	var suporte := Node3D.new()
	r.add_child(suporte)
	var m := _modelo(tipo, reserva)
	if m == null:
		return suporte
	suporte.add_child(m)
	_dimensionar(m, tamanho)
	Modelos.desligar_sombras(suporte)
	return suporte


# -----------------------------------------------------------------------------
#  EPÍLOGO 1. O Trono Supremo despenca no abismo de Zênite
# -----------------------------------------------------------------------------
func _montar_queda(r: Node3D) -> Callable:
	Game.sfx.tocar_ambiente("cidade")
	_we.environment = _env_zenite(1.0, 0.0008)
	_sol(r, Vector3(0.25, 0.85, -0.45), Color(1.0, 0.8, 0.52), 1.6)
	var inicio := -60.0
	var meia := float(_SUP.ZENITE_ABISMO)
	_chao_zenite(r, inicio, Vector3(0, 0, -700), 3200.0)
	_cidade_zenite(r, 0.0, 300.0, -2200.0, meia + 50.0, 77)
	_cidadela_zenite(r, Vector3(0, 0, -1500))
	# paredes do abismo: ônix, nervuras de ouro, arcos e faixas de luz âmbar
	var comp := 2200.0
	var zc := inicio - comp * 0.5
	var paredes: Array = []
	var nervuras: Array = []
	var luzes: Array = []
	for s: float in [-1.0, 1.0]:
		paredes.append(Transform3D(Basis.IDENTITY.scaled(Vector3(4.0, 460.0, comp)), Vector3(s * (meia + 2.0), -230.0, zc)))
		for k in 44:
			var z := inicio - 6.0 - k * 50.0
			nervuras.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 440.0, 1.8)), Vector3(s * (meia - 0.6), -220.0, z)))
			luzes.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.5, 2.4, 0.9)), Vector3(s * (meia - 1.5), -6.0, z)))
	for k in 10:
		var y: float = [-48.0, -115.0, -200.0, -300.0][k % 4]
		var z := inicio - 90.0 - k * 120.0
		paredes.append(Transform3D(Basis.IDENTITY.scaled(Vector3(meia * 2.0 + 4.0, 3.2, 5.0)), Vector3(0, y, z)))
		luzes.append(Transform3D(Basis.IDENTITY.scaled(Vector3(meia * 2.0, 0.5, 0.6)), Vector3(0, y + 1.9, z + 2.6)))
	var mat_parede := StandardMaterial3D.new()
	mat_parede.albedo_color = Color(0.035, 0.03, 0.035)
	mat_parede.metallic = 0.85
	mat_parede.roughness = 0.3
	_caixas(r, mat_parede, paredes)
	_caixas(r, _SUP.mats("cid")["ouro"], nervuras)
	_caixas(r, Modelos.brilho(Color(1.0, 0.5, 0.16), 3.0), luzes)
	# o coração de Zênite brilha no fundo do abismo
	var fundo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(meia * 1.6, comp)
	fundo.mesh = q
	var mat_fundo := Modelos.brilho(Color(1.0, 0.36, 0.1), 0.45, true)
	fundo.material_override = mat_fundo
	fundo.rotation_degrees = Vector3(-90, 0, 0)
	fundo.position = Vector3(0, -440.0, zc)
	fundo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(fundo)
	# o Trono Supremo: imperadores tombados, Coroa apagada
	var pos_trono := Vector3(0, 10.0, -250.0)
	var trono: Node3D = _SUP.chefe("trono")
	var coroa: Node3D = null
	var coroa_ini := Vector3.ZERO
	if trono == null:
		trono = _modelo("armada_cruzador", "sentinela")
	r.add_child(trono)
	trono.position = pos_trono
	trono.rotation.y = PI
	trono.scale = Vector3.ONE * 1.7
	if trono is _SUP.VisTrono:
		var vt := trono as _SUP.VisTrono
		var queimado := StandardMaterial3D.new()
		queimado.albedo_color = Color(0.05, 0.04, 0.04)
		queimado.roughness = 0.9
		queimado.emission_enabled = true
		queimado.emission = Color(0.6, 0.12, 0.03)
		queimado.emission_energy_multiplier = 0.25
		for imp in vt.imperadores:
			var no := imp["no"] as Node3D
			no.rotation.x = 0.4
			for mi in no.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = queimado
		vt.mat_coroa.albedo_color = Color(0.3, 0.07, 0.03)
		vt.mat_aneis.albedo_color = Color(0.4, 0.18, 0.05)
		vt.brilho_coroa.visible = false
		var escudo: Variant = vt.get_meta("escudo", null)
		if escudo is Node3D:
			(escudo as Node3D).visible = false
		coroa = vt.coroa
		coroa.reparent(r, true)
		coroa_ini = coroa.global_position
	Modelos.desligar_sombras(trono)
	# a X-1 e o ala pairam sobre o abismo, olhando o Trono cair
	var x1 := Modelos.nave_jogador()
	r.add_child(x1)
	var ala := _modelo("teg_caca", "caca")
	r.add_child(ala)
	ala.scale = Vector3.ONE * 1.4
	# cruzadores da Armada sem comando, caindo devagar sobre a cidade
	var cruzadores: Array = []
	for par in [[Vector3(-460.0, 190.0, -760.0), 0.8, 0.5], [Vector3(560.0, 250.0, -1050.0), 0.9, -0.6]]:
		var m: Variant = Modelos.do_modulo("criar", "armada_cruzador")
		if m is Node3D:
			var n := m as Node3D
			n.position = par[0]
			n.scale = Vector3.ONE * float(par[1])
			n.rotation.y = float(par[2])
			Modelos.desligar_sombras(n)
			r.add_child(n)
			cruzadores.append([n, par[0]])
	# a coluna de luz que sobe do abismo quando o Trono chega ao fundo
	var coluna := MeshInstance3D.new()
	coluna.mesh = _SUP.malha_feixe()
	var mat_coluna := _SUP.material_shader("feixe", {"cor": Color(1.0, 0.5, 0.18), "intensidade": 0.0})
	coluna.material_override = mat_coluna
	coluna.position = Vector3(0, -80.0, pos_trono.z - 20.0)
	coluna.scale = Vector3(70.0, 760.0, 70.0)
	coluna.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coluna.extra_cull_margin = 500.0
	r.add_child(coluna)
	var estado := {"prox_exp": 1.3, "soltou": false, "impacto": false, "tremor": 0.4}
	Game.sfx.tocar("explosao_grande", -6.0, 0.0)
	return func(t: float, k: float) -> void:
		# 0–1,6 s: o Trono estremece no ar; depois despenca girando devagar
		var q2 := maxf(t - 1.6, 0.0)
		trono.position = pos_trono + Vector3(sin(t * 23.0) * 0.4 * (1.0 if t < 1.6 else 0.3), -5.5 * q2 * q2, -q2 * 4.0)
		trono.rotation = Vector3(-0.02 * q2 * q2, PI + q2 * 0.06, 0.012 * q2 * q2)
		trono.visible = trono.position.y > -450.0
		if coroa != null:
			# a Coroa se solta, sobe um pouco e cai rodopiando na frente
			var c := maxf(t - 0.8, 0.0)
			coroa.position = coroa_ini + Vector3(c * 3.0, c * 7.0 - 4.2 * c * c, c * 9.0)
			coroa.rotation = Vector3(c * 1.3, c * 2.1, c * 0.7)
			coroa.scale = Vector3.ONE * 1.7
			coroa.visible = coroa.position.y > -470.0
		if t > 1.6 and not estado["soltou"]:
			estado["soltou"] = true
			Game.sfx.tocar("impacto_metal", -4.0, 0.0)
			estado["tremor"] = 0.8
		if t > float(estado["prox_exp"]) and t < 9.0:
			estado["prox_exp"] = t + randf_range(0.2, 0.5)
			if trono.visible:
				_explodir_em(r, trono, randf_range(3.0, 7.0))
				Game.sfx.tocar("explosao", -12.0, 0.2)
		# 10,4 s: o Trono chega ao fundo; uma coluna de luz sobe do abismo
		if t > 10.4 and not estado["impacto"]:
			estado["impacto"] = true
			estado["tremor"] = 1.6
			Efeitos.onda_choque(r, Vector3(0, -300.0, pos_trono.z - 30.0), 260.0, Color(1.0, 0.55, 0.2))
			Efeitos.explosao(r, Vector3(0, -380.0, pos_trono.z - 20.0), 40.0)
			Game.sfx.tocar("explosao_grande", 0.0, 0.0)
			Game.sfx.tocar("braam", -6.0, 0.0)
		var luz_col := 0.0
		if t > 10.4:
			var u := t - 10.4
			luz_col = clampf(u / 0.4, 0.0, 1.0) * exp(-u * 0.55)
		mat_coluna.set_shader_parameter("intensidade", luz_col * 0.9)
		coluna.scale.x = 70.0 * (0.4 + luz_col * 0.6)
		coluna.scale.z = coluna.scale.x
		mat_fundo.albedo_color = Color(1.0, 0.36, 0.1) * (0.45 + luz_col * 0.9)
		# a Armada sem comando: os cruzadores afundam inclinando
		for cz in cruzadores:
			var n: Node3D = cz[0]
			var p0: Vector3 = cz[1]
			n.position = p0 + Vector3(0, -t * t * 0.7, 0)
			n.rotation.z = t * 0.015 * signf(p0.x)
		# X-1 e ala pairando
		x1.position = Vector3(9.0, 31.0 + sin(t * 0.9) * 0.3, -92.0)
		x1.rotation = Vector3(-0.1, 0.06, sin(t * 0.7) * 0.04)
		_chamas(x1, 0.4)
		_chamas(ala, 0.4)
		ala.position = Vector3(-10.0, 34.0 + sin(t * 0.8 + 1.0) * 0.35, -106.0)
		ala.basis = Basis.looking_at(Vector3(0.1, -0.1, -1.0), Vector3.UP).scaled(Vector3.ONE * 1.4)
		# câmera atrás das duas naves; acompanha a queda e mergulha o olhar no abismo
		estado["tremor"] = maxf(float(estado["tremor"]) - 0.02, 0.0)
		var tremor := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * float(estado["tremor"])
		var e := k * k * (3.0 - 2.0 * k)
		# depois do impacto ela recua e sobe para ver a coluna de luz inteira
		var u := _suave(clampf((t - 10.3) / 2.7, 0.0, 1.0))
		_camera.fov = 46.0
		var cam := Vector3(lerpf(22.0, 15.0, e), lerpf(37.0, 46.0, e), lerpf(-66.0, -82.0, e))
		_camera.position = cam.lerp(Vector3(46.0, 64.0, 10.0), u) + tremor
		var olhar := Vector3(0, clampf(trono.position.y + 8.0, -260.0, 12.0), pos_trono.z + 10.0)
		_camera.look_at(olhar.lerp(Vector3(0, 20.0, pos_trono.z), u), Vector3.UP)


# -----------------------------------------------------------------------------
#  EPÍLOGO 2. A X-1 e o ala voltam a voar juntos
# -----------------------------------------------------------------------------
func _montar_reencontro(r: Node3D) -> Callable:
	Game.sfx.tocar_ambiente("espaco")
	_we.environment = _env_zenite(0.8, 0.0006)
	_sol(r, Vector3(0.12, 0.42, -1.0), Color(1.0, 0.8, 0.52), 1.8)
	_chao_zenite(r, -1.0e9, Vector3(0, 0, -900), 5200.0)
	_cidade_zenite(r, 0.0, 900.0, -3600.0, 40.0, 913)
	_cidadela_zenite(r, Vector3(-260, 0, -3000))
	var x1 := Modelos.nave_jogador()
	r.add_child(x1)
	var ala := _modelo("teg_caca", "caca")
	r.add_child(ala)
	# a Armada parada no ar: naves apagadas, à deriva
	var deriva: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	for i in 3:
		var m: Variant = Modelos.do_modulo("criar", "armada_cruzador")
		if m is Node3D:
			var n := m as Node3D
			var lado := -1.0 if i % 2 == 0 else 1.0
			var p0 := Vector3(lado * rng.randf_range(260.0, 520.0), rng.randf_range(140.0, 260.0), 200.0 - i * 700.0)
			n.position = p0
			n.scale = Vector3.ONE * rng.randf_range(0.6, 0.9)
			n.rotation = Vector3(rng.randf_range(-0.1, 0.1), rng.randf() * TAU, lado * 0.12)
			Modelos.desligar_sombras(n)
			r.add_child(n)
			deriva.append([n, p0])
	for i in 6:
		var cc := _modelo("armada_caca", "caca")
		r.add_child(cc)
		var p0 := Vector3(rng.randf_range(-140.0, 140.0), rng.randf_range(200.0, 330.0), 300.0 - i * 160.0)
		cc.position = p0
		cc.scale = Vector3.ONE * 2.0
		cc.rotation = Vector3(rng.randf_range(-1.0, 1.0), rng.randf() * TAU, rng.randf_range(-1.5, 1.5))
		Modelos.desligar_sombras(cc)
		deriva.append([cc, p0])
	var estado := {"giro_ala": false, "giro_x1": false, "acelerou": false}
	return func(t: float, k: float) -> void:
		var v := 62.0
		var g := Vector3(sin(t * 0.35) * 3.0, 270.0 + sin(t * 0.5) * 2.0, 700.0 - v * t)
		# depois de 11 s as duas naves sobem rumo ao núcleo da galáxia
		var arr := maxf(t - 11.2, 0.0)
		var g_naves := g + Vector3(0, arr * arr * 5.0, -arr * arr * 30.0)
		# tonneau: primeiro o ala, depois a X-1 responde
		var a_ala := TAU * _suave(clampf((t - 4.4) / 1.5, 0.0, 1.0))
		var a_x1 := -TAU * _suave(clampf((t - 6.6) / 1.5, 0.0, 1.0))
		var p_ala := g_naves + Vector3(4.4 + (1.0 - cos(a_ala)) * 2.0, 0.6 + sin(a_ala) * 2.0, 1.6)
		var p_x1 := g_naves + Vector3(-4.4 - (1.0 - cos(a_x1)) * 2.0, -sin(a_x1) * 2.0, 0.0)
		var subida := Vector3(0, arr * 0.35, -1.0).normalized()
		x1.position = p_x1
		x1.basis = Basis.looking_at(subida, Vector3.UP)
		x1.rotate_object_local(Vector3.FORWARD, a_x1 + sin(t * 0.9) * 0.08)
		ala.position = p_ala
		ala.basis = Basis.looking_at(subida, Vector3.UP).scaled(Vector3.ONE * 1.4)
		ala.rotate_object_local(Vector3.FORWARD, a_ala + sin(t * 0.8 + 1.0) * 0.08)
		_chamas(x1, 0.8 if t < 11.2 else 1.8)
		_chamas(ala, 0.8 if t < 11.2 else 1.8)
		if t > 4.4 and not estado["giro_ala"]:
			estado["giro_ala"] = true
			Game.sfx.tocar("giro", -8.0, 0.0)
		if t > 6.6 and not estado["giro_x1"]:
			estado["giro_x1"] = true
			Game.sfx.tocar("giro", -8.0, 0.0)
		if t > 11.2 and not estado["acelerou"]:
			estado["acelerou"] = true
			Game.sfx.tocar("sopro", -6.0, 0.0)
		for dd in deriva:
			var n: Node3D = dd[0]
			var p0: Vector3 = dd[1]
			n.position = p0 + Vector3(0, -t * 1.5, 0)
			n.rotate_object_local(Vector3.FORWARD, 0.0008)
		# câmera: ao lado das duas naves; depois por baixo e atrás, com o núcleo ao fundo
		var u := _suave(clampf((t - 7.8) / 3.2, 0.0, 1.0))
		var lado := Vector3(-17.0 + sin(t * 0.2) * 2.0, 3.4, 27.0 - t * 0.5)
		var tras := Vector3(3.0, -9.0, 40.0)
		_camera.fov = lerpf(32.0, 42.0, u)
		_camera.position = g + lado.lerp(tras, u)
		var foco := g_naves.lerp(g, 0.6) + Vector3(0, 0.5, -6.0)
		_camera.look_at(foco.lerp(g_naves + Vector3(0, 16.0, -60.0), u * 0.55), Vector3.UP)


## Voo com física: a nave aponta para onde está indo (nunca derrapa de lado)
## e inclina nas curvas na medida da aceleração lateral, como numa curva
## coordenada de avião. g_ref é a "gravidade" da cena: maior = inclina menos.
func _voar(no: Node3D, pos: Vector3, t: float, g_ref: float = 30.0) -> void:
	if not no.has_meta("_voo_t"):
		no.set_meta("_voo_esc", no.scale)
		no.set_meta("_voo_t", t)
		no.set_meta("_voo_pos", pos)
		no.set_meta("_voo_vel", Vector3.ZERO)
		no.set_meta("_voo_rol", 0.0)
		no.position = pos
		return
	var dt := t - float(no.get_meta("_voo_t"))
	if dt <= 0.0001:
		no.position = pos
		return
	var ant: Vector3 = no.get_meta("_voo_pos")
	var v_ant: Vector3 = no.get_meta("_voo_vel")
	var v := (pos - ant) / dt
	# salto de posição (trajetória que recomeça): não conta como velocidade
	if v_ant != Vector3.ZERO and v.length() > maxf(v_ant.length() * 4.0, 400.0):
		v = Vector3.ZERO
	elif v_ant != Vector3.ZERO:
		v = v_ant.lerp(v, clampf(dt * 10.0, 0.0, 1.0))
	var rol := float(no.get_meta("_voo_rol"))
	if v.length() > 0.05 and v_ant != Vector3.ZERO:
		var frente := v.normalized()
		var acel := (v - v_ant) / dt
		var direita := frente.cross(Vector3.UP)
		direita = direita.normalized() if direita.length() > 0.01 else Vector3.RIGHT
		var alvo_rol := clampf(atan2(acel.dot(direita), g_ref), -1.15, 1.15)
		rol = lerpf(rol, alvo_rol, clampf(dt * 3.5, 0.0, 1.0))
		var cima := Vector3.UP if absf(frente.dot(Vector3.UP)) < 0.995 else Vector3.FORWARD
		var b := Basis.looking_at(frente, cima) * Basis(Vector3.FORWARD, rol)
		var esc: Vector3 = no.get_meta("_voo_esc")
		no.basis = b.scaled(esc)
	no.position = pos
	no.set_meta("_voo_t", t)
	no.set_meta("_voo_pos", pos)
	no.set_meta("_voo_vel", v)
	no.set_meta("_voo_rol", rol)


func _suave(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


# -----------------------------------------------------------------------------
#  EPÍLOGO 3. A frota da TEG volta para casa pelo Portal Antigo
# -----------------------------------------------------------------------------
func _montar_retorno(r: Node3D) -> Callable:
	Game.sfx.tocar_ambiente("espaco")
	var env := _env_base()
	env.background_mode = Environment.BG_SKY
	env.sky = _SUP.ceu_galaxia_x({"dir_nucleo": Vector3(0.6, 0.3, -1.0), "tam_nucleo": 0.34,
			"normal_disco": Vector3(0.3, 1.0, 0.1), "intensidade": 0.85})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.3, 0.28)
	env.ambient_light_energy = 0.55
	env.glow_intensity = 1.1
	env.glow_bloom = 0.12
	Game.ajustar_ambiente(env)
	_we.environment = env
	_sol(r, Vector3(0.6, 0.3, -1.0), Color(1.0, 0.82, 0.55), 2.0)
	# a boca do Portal Antigo: anéis de ônix e ouro e o véu de luz
	var z_portal := -560.0
	var boca := Node3D.new()
	boca.position = Vector3(0, 0, z_portal)
	r.add_child(boca)
	var aneis: Array = []
	for k2 in 2:
		var anel := _SUP.pivo(boca, "Anel%d" % k2, Vector3(0, 0, 18.0 * k2))
		var esc := 9.2 if k2 == 0 else 11.8
		var xf: Array = []
		for i in 16:
			xf.append(Transform3D(Basis(Vector3.BACK, TAU * i / 16.0).scaled(Vector3.ONE * esc), Vector3.ZERO))
		_SUP.multipecas(anel, "portal_anel", xf, "cid", 400.0)
		aneis.append(anel)
	var xo: Array = []
	for i in 6:
		var a := TAU * i / 6.0 + 0.26
		var d := Vector3(cos(a), sin(a), 0.0)
		xo.append(Transform3D(Modelos.basis_y(d).scaled(Vector3.ONE * 7.0), d * 128.0 + Vector3(0, 0, 10)))
	_SUP.multipecas(boca, "cid_obelisco", xo, "cid", 400.0)
	var veu := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(196, 196)
	veu.mesh = q
	var mat_veu := _SUP.material_shader("veu", {"intensidade": 0.7})
	veu.material_override = mat_veu
	veu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veu.position = Vector3(0, 0, 6)
	boca.add_child(veu)
	_SUP.halo(boca, Vector3(0, 0, 10), 70.0, Color(1.0, 0.7, 0.35), 0.25)
	# destroços da batalha do Arauto, girando devagar
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for pfx in ["portal_destroco_a", "portal_destroco_b"]:
		var xd: Array = []
		for i in 9:
			var p := Vector3(rng.randf_range(-260.0, 260.0), rng.randf_range(-140.0, 140.0), rng.randf_range(-480.0, 120.0))
			if absf(p.x) < 70.0 and absf(p.y) < 60.0:
				p.x += signf(p.x + 0.01) * 90.0
			var b := Basis(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU)
			xd.append(Transform3D(b.scaled(Vector3.ONE * rng.randf_range(2.0, 4.5)), p))
		_SUP.multipecas(r, pfx, xd, "cid", 400.0)
	# a frota: Esperança, fragatas, caças, a X-1 e o ala (z0 = posição inicial)
	_preparar_brilho(Color(0.35, 0.75, 1.0))
	var frota: Array = []
	var esp := _nave_hd(r, "teg_fragata", "sentinela", 150.0)
	frota.append({"no": esp, "rel": Vector3(0, 6.0, -372.0), "grande": true})
	for par in [[Vector3(-38.0, -16.0, -282.0), 90.0], [Vector3(36.0, 18.0, -236.0), 80.0]]:
		var f := _nave_hd(r, "teg_fragata", "sentinela", float(par[1]))
		frota.append({"no": f, "rel": par[0], "grande": true})
	for rel in [Vector3(-16.0, 6.0, -150.0), Vector3(18.0, -5.0, -140.0), Vector3(-24.0, -8.0, -118.0), Vector3(26.0, 9.0, -108.0)]:
		var c := _modelo("teg_caca", "caca")
		r.add_child(c)
		c.scale = Vector3.ONE * 1.4
		_brilho_motor(c)
		frota.append({"no": c, "rel": rel, "grande": false})
	var x1 := Modelos.nave_jogador()
	r.add_child(x1)
	frota.append({"no": x1, "rel": Vector3(-2.6, 0.0, -10.0), "grande": false})
	var ala := _modelo("teg_caca", "caca")
	r.add_child(ala)
	ala.scale = Vector3.ONE * 1.4
	frota.append({"no": ala, "rel": Vector3(3.4, 0.8, -8.0), "grande": false})
	var v := 46.0
	return func(t: float, k: float) -> void:
		(aneis[0] as Node3D).rotation.z = t * 0.05
		(aneis[1] as Node3D).rotation.z = -t * 0.035
		for f in frota:
			var n: Node3D = f["no"]
			var rel: Vector3 = f["rel"]
			var pos := rel + Vector3(sin(t * 0.6 + rel.x) * 0.4, sin(t * 0.8 + rel.z) * 0.3, -v * t)
			if bool(f["grande"]):
				n.position = pos
			else:
				_voar(n, pos, t, 10.0)
			# atravessa o véu: some num clarão azul
			if pos.z < z_portal + 4.0 and n.visible:
				n.visible = false
				Efeitos.onda_choque(r, Vector3(pos.x, pos.y, z_portal + 6.0), 24.0 if bool(f["grande"]) else 8.0, Color(0.6, 0.85, 1.0))
				Game.sfx.tocar("warp", -10.0 if not bool(f["grande"]) else -4.0, 0.1)
		_chamas(x1, 1.0)
		_chamas(ala, 1.0)
		mat_veu.set_shader_parameter("intensidade", 0.7 + 0.25 * sin(t * 2.0))
		# câmera atrás da X-1, aproximando; no fim, o branco do salto
		var e := _suave(clampf(t / 10.0, 0.0, 1.0))
		var alvo := x1.position if x1.visible else Vector3(-2.6, 0, z_portal)
		_camera.fov = lerpf(50.0, 62.0, clampf((t - 10.5) / 2.0, 0.0, 1.0))
		_camera.position = Vector3(-2.6, 0, -10.0 - v * t) + Vector3(lerpf(16.0, 4.5, e), lerpf(8.0, 2.0, e), lerpf(40.0, 13.0, e))
		_camera.look_at(alvo.lerp(Vector3(0, 0, z_portal), 0.35) + Vector3(0, 0.5, -10.0), Vector3.UP)
		env.tonemap_exposure = 1.0 + pow(clampf((t - 11.2) / 1.6, 0.0, 1.0), 2.0) * 7.0


# -----------------------------------------------------------------------------
#  EPÍLOGO 4. Estação Aurora reconstruída: Vega condecora os dois pilotos
# -----------------------------------------------------------------------------
func _montar_cerimonia(r: Node3D) -> Callable:
	Game.sfx.tocar_ambiente("espaco")
	var env := _env_espaco(Color(0.08, 0.3, 0.6), Color(0.35, 0.1, 0.5), Vector3(4, 2, 8), 1.0)
	env.ambient_light_color = Color(0.5, 0.55, 0.66)
	env.ambient_light_energy = 1.0
	env.glow_intensity = 1.0
	env.set_meta("quer_ssr", true)
	Game.ajustar_ambiente(env)
	_we.environment = env
	# lá fora, pela janela: Nerídia e o sol de Ártemis
	var pos_sol := Vector3(-5200, 1400, -3400)
	_sol(r, pos_sol, Color(1.0, 0.93, 0.85), 1.1)
	_estrela(r, pos_sol, 70.0, 5.0)
	_planeta(r, "neridia", 1500.0, Vector3(1250, -1480, -2600), pos_sol, 256, 0.004)
	# o salão: piso espelhado, paredes, janela panorâmica
	_piso_espelhado(r, 140.0)
	var mat_parede := Modelos.mat(Color(0.16, 0.17, 0.2), 0.5, 0.4)
	var mat_palco := Modelos.mat(Color(0.26, 0.28, 0.33), 0.35, 0.35)
	var paredes: Array = [
		Transform3D(Basis.IDENTITY.scaled(Vector3(14.0, 26.0, 1.0)), Vector3(-27.0, 13.0, -24.0)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(14.0, 26.0, 1.0)), Vector3(27.0, 13.0, -24.0)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(40.0, 2.5, 1.0)), Vector3(0, 1.25, -24.0)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(40.0, 6.0, 1.0)), Vector3(0, 23.0, -24.0)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 26.0, 60.0)), Vector3(-34.0, 13.0, 6.0)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 26.0, 60.0)), Vector3(34.0, 13.0, 6.0)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(68.0, 1.0, 60.0)), Vector3(0, 26.0, 6.0)),
		# caixilhos da janela
		Transform3D(Basis.IDENTITY.scaled(Vector3(0.5, 17.5, 0.6)), Vector3(-10.0, 11.25, -23.8)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(0.5, 17.5, 0.6)), Vector3(10.0, 11.25, -23.8)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(40.0, 0.4, 0.6)), Vector3(0, 13.0, -23.8)),
	]
	_caixas(r, mat_parede, paredes)
	_caixas(r, mat_palco, [Transform3D(Basis.IDENTITY.scaled(Vector3(22.0, 0.6, 9.0)), Vector3(0, 0.3, -11.5))])
	var faixas: Array = [
		Transform3D(Basis.IDENTITY.scaled(Vector3(40.0, 0.06, 0.2)), Vector3(0, 2.52, -23.4)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(22.0, 0.08, 0.1)), Vector3(0, 0.62, -7.0)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(0.15, 0.15, 60.0)), Vector3(-33.4, 6.0, 6.0)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(0.15, 0.15, 60.0)), Vector3(33.4, 6.0, 6.0)),
	]
	_caixas(r, Modelos.brilho(Color(0.35, 0.8, 1.0), 1.3), faixas)
	# estandartes da TEG nas paredes ao lado da janela
	var azul := Modelos.mat(Color(0.05, 0.16, 0.42), 0.1, 0.7, Color(0.05, 0.2, 0.5), 0.3)
	var ouro := Modelos.mat(Color(1.0, 0.75, 0.3), 1.0, 0.25, Color(1.0, 0.7, 0.3), 0.6)
	var estandartes: Array = []
	var frisos: Array = []
	for x in [-27.0, 27.0, -33.3, 33.3]:
		var parede_lado := absf(x) > 30.0
		var pos := Vector3(x, 14.0, -23.3) if not parede_lado else Vector3(x, 14.0, -8.0)
		var b := Basis.IDENTITY if not parede_lado else Basis(Vector3.UP, -signf(x) * PI * 0.5)
		estandartes.append(Transform3D(b.scaled(Vector3(6.0, 16.0, 0.12)), pos))
		frisos.append(Transform3D(b.scaled(Vector3(6.2, 0.35, 0.2)), pos + Vector3(0, 7.6, 0)))
		frisos.append(Transform3D(b.scaled(Vector3(1.0, 15.0, 0.2)), pos))
		var emblema := MeshInstance3D.new()
		emblema.mesh = Modelos.toro(0.16, 48)
		emblema.material_override = ouro
		emblema.scale = Vector3.ONE * 2.2
		emblema.position = pos + b * Vector3(0, 3.0, 0.15)
		emblema.basis = b * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * 2.2)
		r.add_child(emblema)
	_caixas(r, azul, estandartes)
	_caixas(r, ouro, frisos)
	# a X-1 e o caça do ala expostos ao lado do palco
	var x1 := Modelos.nave_jogador()
	r.add_child(x1)
	x1.scale = Vector3.ONE * 1.2
	x1.position = Vector3(-15.5, 2.6, -14.0)
	x1.rotation = Vector3(0.05, deg_to_rad(-35.0), 0)
	var ala_nave := _modelo("teg_caca", "caca")
	r.add_child(ala_nave)
	ala_nave.scale = Vector3.ONE * 1.7
	ala_nave.position = Vector3(15.5, 2.6, -14.0)
	ala_nave.rotation = Vector3(0.05, deg_to_rad(35.0), 0)
	for pos in [Vector3(-15.5, 0.0, -14.0), Vector3(15.5, 0.0, -14.0)]:
		var base := MeshInstance3D.new()
		base.mesh = Modelos.cilindro(1.0, 48)
		base.material_override = mat_parede
		base.scale = Vector3(4.5, 1.2, 4.5)
		base.position = pos + Vector3(0, 0.6, 0)
		r.add_child(base)
		var anel := MeshInstance3D.new()
		anel.mesh = Modelos.toro(0.05, 64)
		anel.material_override = Modelos.brilho(Color(0.35, 0.8, 1.0), 3.0)
		anel.scale = Vector3.ONE * 4.6
		anel.position = pos + Vector3(0, 1.22, 0)
		r.add_child(anel)
	# a tribuna da Almirante Vega, no centro do palco
	var palco_y := 0.6
	var tribuna := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(1.9, 1.36, 0.9)
	tribuna.mesh = tb
	tribuna.material_override = mat_palco
	tribuna.position = Vector3(0, palco_y + 0.68, -11.85)
	r.add_child(tribuna)
	var selo := MeshInstance3D.new()
	selo.mesh = Modelos.toro(0.14, 48)
	selo.material_override = ouro
	selo.basis = Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * 0.42)
	selo.position = Vector3(0, palco_y + 0.85, -11.38)
	r.add_child(selo)
	var vega: Node3D = null
	var bv: Variant = Modelos.do_modulo("busto", "vega")
	if bv is Node3D:
		vega = bv
		var sv := Node3D.new()
		sv.position = Vector3(0, palco_y + 1.62, -12.1)
		sv.rotation.y = PI
		r.add_child(sv)
		sv.add_child(vega)
	else:
		vega = _figura(r, Vector3(0, palco_y, -12.1), 1.74, Color(0.85, 0.87, 0.92), Color(1.0, 0.75, 0.3))
	# os dois pilotos de pé, no palco, de frente para a tropa
	var medalhas: Array = []
	var pilotos: Array = []
	for par in [[Game.piloto(), -2.5, 0.28], [Game.ala(), 2.5, -0.28]]:
		var id := str(par[0])
		var altura := 1.8 if id == "homem" else 1.7
		var suporte := Node3D.new()
		suporte.position = Vector3(float(par[1]), palco_y, -9.6)
		suporte.rotation.y = PI + float(par[2])
		r.add_child(suporte)
		var corpo: Variant = Modelos.do_modulo("corpo", str(Game.PILOTOS[id]["corpo"]))
		var frente := -0.16
		if corpo is Node3D:
			suporte.add_child(corpo as Node3D)
			_pousar(corpo as Node3D, altura)
			var cx := _caixa(suporte)
			frente = minf(-0.1, cx.position.z * 0.72)
		else:
			_figura(suporte, Vector3.ZERO, altura, Color(0.12, 0.16, 0.24), _cor_faixa(id))
			frente = -0.27
		pilotos.append(suporte)
		# a Estrela de Ártemis (aparece na hora da condecoração)
		var med := Node3D.new()
		med.position = Vector3(-0.11 * altura / 1.8, altura * 0.735, frente)
		med.scale = Vector3.ZERO
		suporte.add_child(med)
		var fita := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(0.07, 0.09, 0.012)
		fita.mesh = fb
		fita.material_override = Modelos.mat(Color(0.1, 0.35, 0.9), 0.1, 0.6, Color(0.1, 0.35, 0.9), 0.4)
		fita.position = Vector3(0, 0.05, 0)
		med.add_child(fita)
		var disco := MeshInstance3D.new()
		disco.mesh = Modelos.cilindro(1.0, 24)
		disco.material_override = Modelos.mat(Color(1.0, 0.78, 0.32), 1.0, 0.2, Color(1.0, 0.7, 0.3), 1.6)
		disco.basis = Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(0.045, 0.012, 0.045))
		disco.position = Vector3(0, -0.03, -0.006)
		med.add_child(disco)
		medalhas.append(med)
	# a tropa da TEG e os povos de Ártemis, de costas para a câmera
	var corpos: Array = []
	var cores_c: Array = []
	var cabecas: Array = []
	var cores_h: Array = []
	var rngc := RandomNumberGenerator.new()
	rngc.seed = 7
	for fila in 4:
		for col in 16:
			var x := -16.5 + col * 2.2 + rngc.randf_range(-0.3, 0.3)
			if absf(x) < 1.8:
				continue
			var z := -2.2 + fila * 2.1 + rngc.randf_range(-0.25, 0.25)
			var h := rngc.randf_range(1.6, 1.9)
			corpos.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, h / 1.75, 1.0)), Vector3(x, h * 0.5 * 0.94, z)))
			var povo := rngc.randf() < 0.3
			var cor_corpo := Color(0.035, 0.06, 0.13) * rngc.randf_range(0.8, 1.3)
			var cor_cab := Color(0.75, 0.55, 0.42) * rngc.randf_range(0.6, 1.1)
			if povo:
				var pv: Array = _SUP.POVOS[rngc.randi() % _SUP.POVOS.size()]
				cor_corpo = (pv[1] as Color) * 0.3
				cor_cab = (pv[1] as Color) * 0.8
			cores_c.append(cor_corpo)
			cabecas.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.24), Vector3(x, h * 0.94 + 0.08, z)))
			cores_h.append(cor_cab)
	var capsula := CapsuleMesh.new()
	capsula.radius = 0.24
	capsula.height = 1.75
	var mat_tropa := StandardMaterial3D.new()
	mat_tropa.vertex_color_use_as_albedo = true
	mat_tropa.roughness = 0.85
	_multidao(r, capsula, mat_tropa, corpos, cores_c)
	_multidao(r, Modelos.esfera(16), mat_tropa, cabecas, cores_h)
	# luzes: foco no palco e tons das duas naves
	var foco := SpotLight3D.new()
	foco.light_color = Color(1.0, 0.93, 0.82)
	foco.light_energy = 5.5
	foco.spot_range = 34.0
	foco.spot_angle = 24.0
	foco.shadow_enabled = Game.sombras_ativas()
	foco.position = Vector3(0, 13.0, -1.0)
	r.add_child(foco)
	foco.look_at(Vector3(0, 0.6, -11.0), Vector3.UP)
	for par in [[Vector3(-15.5, 6.0, -10.0), Color(0.35, 0.75, 1.0)], [Vector3(15.5, 6.0, -10.0), Color(1.0, 0.6, 0.3)]]:
		var l := OmniLight3D.new()
		l.light_color = par[1]
		l.light_energy = 2.2
		l.omni_range = 16.0
		l.position = par[0]
		r.add_child(l)
	# luz de preenchimento: o palco e a plateia
	for pos in [Vector3(0, 5.0, -6.0), Vector3(-12.0, 9.0, 4.0), Vector3(12.0, 9.0, 4.0)]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.92, 0.8)
		l.light_energy = 1.6
		l.omni_range = 22.0
		l.position = pos
		r.add_child(l)
	var confete := Efeitos.ambiente_particulas(Color(1.0, 0.8, 0.35, 0.9), 420, Vector3(20, 3, 14), 0.22, Vector3(0, -1.6, 0))
	confete.position = Vector3(0, 14.0, -4.0)
	confete.emitting = false
	r.add_child(confete)
	var estado := {"m0": false, "m1": false, "festa": false, "falando": false}
	return func(t: float, k: float) -> void:
		x1.position.y = 2.6 + sin(t * 0.8) * 0.06
		ala_nave.position.y = 2.6 + sin(t * 0.8 + 1.4) * 0.06
		# Vega fala pela Voz: o busto esculpido (voz_id "vega") mexe a boca sozinho
		# as medalhas
		for i in medalhas.size():
			var t0 := 10.4 + i * 0.9
			var med: Node3D = medalhas[i]
			if t > t0:
				var u := clampf((t - t0) / 0.35, 0.0, 1.0)
				med.scale = Vector3.ONE * (u * (1.0 + sin(u * PI) * 0.4))
				if not bool(estado["m%d" % i]):
					estado["m%d" % i] = true
					Game.sfx.tocar("brilho", -4.0, 0.0)
					Efeitos.faisca(r, med.global_position, Color(1.0, 0.85, 0.4))
		if t > 13.3 and not estado["festa"]:
			estado["festa"] = true
			confete.emitting = true
			Game.sfx.tocar("vitoria", -6.0, 0.0)
		# câmera: plano aberto do salão → Vega → os pilotos → plano aberto
		if t < 5.4:
			var e := _suave(t / 5.4)
			_camera.fov = 50.0
			_camera.position = Vector3(lerpf(-3.0, 0.0, e), lerpf(8.0, 4.6, e), lerpf(22.0, 8.5, e))
			_camera.look_at(Vector3(0, lerpf(6.5, 3.0, e), -14.0), Vector3.UP)
		elif t < 10.0:
			var e := _suave((t - 5.4) / 4.6)
			_camera.fov = 26.0
			_camera.position = Vector3(lerpf(0.7, 0.3, e), palco_y + 1.52, lerpf(-8.6, -9.1, e))
			_camera.look_at(Vector3(0, palco_y + 1.6, -12.1), Vector3.UP)
		elif t < 14.0:
			var e := _suave((t - 10.0) / 4.0)
			_camera.fov = 44.0
			_camera.position = Vector3(lerpf(-0.6, 0.6, e), palco_y + 1.55, lerpf(-4.4, -4.9, e))
			_camera.look_at(Vector3(0, palco_y + 1.25, -9.8), Vector3.UP)
		else:
			var e := _suave((t - 14.0) / 5.0)
			_camera.fov = 52.0
			_camera.position = Vector3(0, lerpf(3.2, 7.0, e), lerpf(6.5, 15.0, e))
			_camera.look_at(Vector3(0, lerpf(2.2, 4.6, e), -14.0), Vector3.UP)


## Cor da faixa do traje (protagonista azul, ala laranja), como nos bustos.
func _cor_faixa(id: String) -> Color:
	return Color(0.1, 0.35, 0.9) if id == Game.piloto() else Color(0.95, 0.45, 0.1)


## Figura simples de reserva (quando os personagens esculpidos não existem).
func _figura(pai: Node3D, pos: Vector3, altura: float, cor: Color, cor_faixa: Color) -> Node3D:
	var f := Node3D.new()
	f.position = pos
	pai.add_child(f)
	var corpo := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.26 * altura / 1.8
	cm.height = altura * 0.84
	corpo.mesh = cm
	corpo.material_override = Modelos.mat(cor, 0.2, 0.6)
	corpo.position.y = altura * 0.42
	f.add_child(corpo)
	var faixa := MeshInstance3D.new()
	faixa.mesh = Modelos.cubo()
	faixa.material_override = Modelos.mat(cor_faixa, 0.3, 0.4, cor_faixa, 0.6)
	faixa.scale = Vector3(0.06, altura * 0.3, 0.5)
	faixa.position = Vector3(0.18, altura * 0.62, 0)
	f.add_child(faixa)
	var cab := MeshInstance3D.new()
	cab.mesh = Modelos.esfera(24)
	cab.material_override = Modelos.mat(Color(0.75, 0.56, 0.44), 0.0, 0.7)
	cab.scale = Vector3.ONE * 0.24 * altura / 1.8
	cab.position.y = altura * 0.93
	f.add_child(cab)
	return f


func _multidao(r: Node3D, malha: Mesh, mat: Material, xfs: Array, cores: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = malha
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, cores[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(mi)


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
	cap.add_theme_color_override("font_color", UI.COR_PRIMARIA if roteiro == "prologo" else (UI.COR_DESTAQUE if roteiro == "final" else UI.COR_PERIGO))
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
	if roteiro == "final":
		await _creditos()
		Game.ir_para_titulo()
		return
	Game.ir_para_navegacao(str(ROTEIROS[roteiro]["destino"]))


# -----------------------------------------------------------------------------
#  Créditos finais (depois do cartão "FIM"): sobem pela tela e voltam ao título
# -----------------------------------------------------------------------------
func _creditos() -> void:
	Game.musica.tocar("creditos", 2.5)
	var camada := CanvasLayer.new()
	camada.layer = 41
	add_child(camada)
	var raiz := Control.new()
	UI.tela_cheia(raiz)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camada.add_child(raiz)
	var fundo := ColorRect.new()
	fundo.color = Color.BLACK
	UI.tela_cheia(fundo)
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(fundo)
	var lista := VBoxContainer.new()
	lista.set_anchors_preset(Control.PRESET_TOP_WIDE)
	lista.alignment = BoxContainer.ALIGNMENT_BEGIN
	lista.add_theme_constant_override("separation", 12)
	lista.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(lista)
	var linha := func(texto: String, tamanho: int, cor: Color) -> void:
		var l := UI.rotulo(Game.txt(texto), tamanho, cor, 3)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lista.add_child(l)
	var espaco := func(altura: float) -> void:
		var c := Control.new()
		c.custom_minimum_size = Vector2(0, altura)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lista.add_child(c)
	var secao := func(titulo: String) -> void:
		espaco.call(54.0)
		linha.call(titulo, 20, UI.COR_PRIMARIA)
		espaco.call(6.0)
	linha.call("GALÁXIA X", 84, UI.COR_TEXTO)
	linha.call("Lazer e Sport Games", 30, UI.COR_DESTAQUE)
	secao.call("ELENCO")
	linha.call("Tenente {NOME} — piloto da X-1", 24, UI.COR_TEXTO)
	linha.call("Tenente {ALA} — ala do Esquadrão Corvo", 24, UI.COR_TEXTO)
	linha.call("Almirante Vega — comando da TEG", 24, UI.COR_TEXTO)
	linha.call("Dra. Lira Soren — ciência da TEG", 24, UI.COR_TEXTO)
	linha.call("Esquadrão Fênix e a tripulação da Esperança", 24, UI.COR_TEXTO)
	# os mundos libertados e os tiranos derrubados (lidos das fases)
	var mundos: Array = []
	var tiranos: Array = []
	for id in GameData.ORDEM:
		var f: Dictionary = GameData.FASES.get(id, {})
		if f.is_empty():
			continue
		var ultimo := ["rota_portal", "zenite"].has(str(id))
		if f.has("povo") and not str(id).begins_with("rota_") and not ultimo:
			mundos.append("%s — %s" % [str(f.get("nome", id)), str(f["povo"])])
		if f.has("chefe") and not ultimo:
			tiranos.append(str(f["chefe"]))
	if not mundos.is_empty():
		secao.call("MUNDOS LIBERTADOS")
		for m in mundos:
			linha.call(str(m), 22, UI.COR_TEXTO)
	if not tiranos.is_empty():
		secao.call("TIRANOS DERRUBADOS")
		for tir in tiranos:
			linha.call(str(tir), 20, UI.COR_APAGADA)
	secao.call("OS IMPERADORES SUPREMOS")
	linha.call("Xerion · Kravos · Nyxara", 24, UI.COR_PERIGO)
	linha.call("e o Arauto Supremo, guardião do Portal Antigo", 20, UI.COR_APAGADA)
	secao.call("UMA PRODUÇÃO")
	linha.call("Lazer e Sport Games", 30, UI.COR_DESTAQUE)
	linha.call("Feito com Godot Engine", 20, UI.COR_APAGADA)
	espaco.call(140.0)
	linha.call("Obrigado por jogar!", 44, UI.COR_DESTAQUE)
	var dica := UI.rotulo_mono("START  PULAR", 14, Color(0.7, 0.75, 0.85))
	dica.anchor_left = 0.86
	dica.anchor_top = 0.035
	dica.modulate.a = 0.0
	raiz.add_child(dica)
	Game.sfx.tocar("vitoria", -8.0, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var tela := raiz.size.y
	var total := lista.size.y
	# a lista sobe até "Obrigado por jogar!" parar no centro da tela
	var y0 := tela
	var y1 := tela * 0.5 - total + 40.0
	var dur := clampf((y0 - y1) / 70.0, 18.0, 48.0)
	var t := 0.0
	while t < dur + 3.5:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		t += get_process_delta_time()
		lista.position.y = lerpf(y0, y1, clampf(t / dur, 0.0, 1.0))
		dica.modulate.a = clampf((t - 2.0) / 1.0, 0.0, 0.55)
		if t > 2.0 and (Input.is_action_just_pressed("pausar") or Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("atirar")):
			break
	var tw := create_tween()
	tw.tween_property(lista, "modulate:a", 0.0, 0.8)
	tw.parallel().tween_property(dica, "modulate:a", 0.0, 0.4)
	await tw.finished

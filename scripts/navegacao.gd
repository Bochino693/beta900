class_name Navegacao
extends Node3D
## =============================================================================
##  MAPA DA GALÁXIA (Modo História) — Sistema Ártemis.
##  Voo livre entre os planetas. Pouse num planeta para jogar a fase dele;
##  atravesse um portal de rota para jogar a fase espacial até o próximo
##  planeta. Buracos negros puxam a nave de longe (a Âncora Gravitacional,
##  ganha no Cinturão de Ferro, reduz bastante a força deles).
## =============================================================================

const VEL_CRUZEIRO := 150.0
const VEL_TURBO := 640.0
const ACEL := 240.0
const RAIO_SOL := 700.0
const DIST_PORTAL := 170.0
## olhos do piloto: vêm do perfil de cabine da nave (Cabine.PERFIS)
var olhos_cabine: Vector3 = Cabine.olhos()

var local_inicial := "neridia"

var nave: Node3D
var modelo: Node3D
var cabine: Cabine
var camera: Camera3D
var sol: DirectionalLight3D
var ambiente: Environment
var velocidade := 0.0
var ancora := false

var _deriva := Vector3.ZERO
var _giro := Vector3.ZERO
var _entrada := Vector2.ZERO
var _alvos: Array = []
var _i_alvo := 0
var _auto := false
var _modo_cabine := false
var _buracos: Array[BuracoNegro] = []
var _portais: Dictionary = {}
var _interacao: Dictionary = {}
var _menu: MenuOverlay = null
var _chamas: Array = []
var _t := 0.0
var _resgatando := false
var _prox_gravidade := 0.0
var _saindo := false
## Pouso em andamento (entrada atmosférica): dados da trajetória; vazio = voo livre.
var _pouso: Dictionary = {}
var _planetas: Dictionary = {}

var _lbl_objetivo: Label
var _lbl_alvo: Label
var _lbl_alvo_info: Label
var _lbl_prompt: Label
var _lbl_vel: Label
var _lbl_status: Label
var _lbl_gravidade: Label
var _lbl_marcador: Label
var _marcador: Line2D
var _seta: Polygon2D
var _mat_vel: ShaderMaterial
var _mat_vinheta: ShaderMaterial
var _transmissao: PanelContainer
var _lbl_transmissao: Label
var _transmissao_t := 0.0
var _transmissao_voz := 0.0  # duração da fala da transmissão (0 = sem voz)
var _transmissao_ini := 0    # caracteres do título
var _retrato: Retrato


func _ready() -> void:
	ancora = Game.concluido("rota_cinturao") or Game.aventura_ativa
	_criar_ambiente()
	_criar_sistema()
	_criar_nave()
	_criar_hud()
	_montar_alvos()
	_posicionar_inicio()
	Game.sfx.tocar_ambiente("espaco")
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Game.qualidade_mudou.connect(_ao_mudar_qualidade)
	if Game.aventura_ativa:
		_mostrar_transmissao("SIMULADOR DA TEG — MODO AVENTURA", "Tudo liberado: todos os planetas, as rotas e a Galáxia X. Pouse em qualquer planeta ou entre em qualquer portal para uma incursão livre — sem missão, sem chefe, só explorar. No hangar (pausa) estão todas as peças, pinturas e propulsores. A nave não se perde: o simulador restaura o escudo.")
	elif Game.arcade_ativo:
		var concl := (Game.arcade["concluidas"] as Array).size()
		var total := Game.arenas_arcade().size()
		if concl == 0:
			_mostrar_transmissao("MODO ARCADE — CAÇA AO ALVO", "Escolha uma fase no mapa: pouse num planeta ou entre num portal de rota. Cada fase dura 90 segundos — bata a META de pontos para concluí-la. Não bateu a meta, ou a nave foi destruída: perde uma vida. Vidas: %d. Meta atual: %s pontos." % [int(Game.arcade["vidas"]), _milhar(Game.meta_arcade())])
		else:
			_mostrar_transmissao("MODO ARCADE — %d DE %d FASES" % [concl, total], "Vidas: %d   •   Pontos: %s\nPróxima meta: %s pontos. Escolha a próxima fase." % [int(Game.arcade["vidas"]), _milhar(int(Game.arcade["pontos"])), _milhar(Game.meta_arcade())])
	elif not Game.tem_save():
		_mostrar_transmissao("TRANSMISSÃO — ALMIRANTE VEGA", Game.txt("Tenente {NOME}, aqui é a Vega, da Estação Aurora. Sua primeira missão pela TEG: Nerídia, o Planeta do Mar. Um tirano tomou o oceano e aprisionou o povo-coral. Aproxime-se e pouse para começar — {ALA} cobre a sua retaguarda. E cuidado com os buracos negros: eles puxam a nave de muito longe."))
	elif Game.concluido("ferrum") and not Game.concluido("rota_cinzas"):
		_mostrar_transmissao("TRANSMISSÃO — ALMIRANTE VEGA", Game.txt("{NOME}, aqui é a Vega, da nave-hospital Esperança. A Aurora caiu, mas a TEG não. Ainda não achamos {ALA} — se [ele|ela] estiver [vivo|viva], vamos encontrar. A Armada Suprema está ocupando os mundos de Ártemis, um por um. Siga pelo Corredor das Cinzas até Ígnea: onde houver um povo preso, haverá uma esquadra nossa lutando. Você vai na frente."))
	elif ancora and local_inicial == "verdania" and not Game.concluido("verdania"):
		_mostrar_transmissao("MELHORIA INSTALADA", "ÂNCORA GRAVITACIONAL a bordo! Os buracos negros do mapa agora puxam a nave com 65% menos força. Verdânia, o Planeta Selvagem, espera por você.")
	if Game.args.has("pousar"):  # testes: --pousar=<planeta>
		_pouso_de_teste(str(Game.args["pousar"]))


## Testes: põe a nave perto do planeta e começa o pouso.
func _pouso_de_teste(id: String) -> void:
	if not GameData.PLANETAS.has(id):
		return
	var d: Dictionary = GameData.PLANETAS[id]
	var c: Vector3 = d["pos"]
	var raio := float(d["raio"])
	var fora := Vector3(0.3, 0.12, 1.0).normalized()
	nave.position = c + fora * raio * 2.3
	nave.basis = Basis.looking_at((c - nave.position).normalized().lerp(Vector3.RIGHT, 0.35).normalized(), Vector3.UP)
	await get_tree().create_timer(0.3).timeout
	_iniciar_pouso(id, str(d["fase"]))


# -----------------------------------------------------------------------------
#  Montagem do sistema solar
# -----------------------------------------------------------------------------
func _criar_ambiente() -> void:
	var mundo := WorldEnvironment.new()
	ambiente = Environment.new()
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_espaco", {
		"cor_nebula_a": Color(0.5, 0.12, 0.55), "cor_nebula_b": Color(0.06, 0.3, 0.7),
		"intensidade_nebula": 1.1, "semente": Vector3(7.0, 3.0, 2.0), "mostrar_sol": 0.0,
	})
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	ambiente.background_mode = Environment.BG_SKY
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.ambient_light_color = Color(0.22, 0.26, 0.4)
	ambiente.ambient_light_energy = 0.5
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ambiente.tonemap_mode = Environment.TONE_MAPPER_AGX
	ambiente.glow_enabled = true
	ambiente.glow_intensity = 1.0
	ambiente.glow_bloom = 0.1
	ambiente.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	mundo.environment = ambiente
	add_child(mundo)
	Game.ajustar_ambiente(ambiente)
	sol = DirectionalLight3D.new()
	sol.light_color = Color(1.0, 0.93, 0.82)
	sol.light_energy = 2.0
	sol.shadow_enabled = Game.sombras_ativas()
	sol.directional_shadow_max_distance = 80.0
	add_child(sol)


func _criar_sistema() -> void:
	# a estrela Ártemis no centro
	var estrela := MeshInstance3D.new()
	estrela.mesh = Modelos.esfera(48)
	estrela.material_override = Shaders.material("estrela", {"energia": 4.5})
	estrela.scale = Vector3.ONE * RAIO_SOL * 2.0
	estrela.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(estrela)
	var corona := MeshInstance3D.new()
	corona.mesh = Modelos.quad()
	corona.material_override = Shaders.material("corona", {"energia": 2.2})
	corona.scale = Vector3.ONE * RAIO_SOL * 9.0
	add_child(corona)
	_rotulo("artemis", Vector3.ZERO, RAIO_SOL * 1.2, "ÁRTEMIS", "estrela", Color(1.0, 0.8, 0.4), "ÁRTEMIS", 6000.0)
	# planetas
	for id in GameData.PLANETAS:
		var d: Dictionary = GameData.PLANETAS[id]
		if d.has("galaxia_x"):
			continue  # Zênite fica do outro lado do Portal Antigo (_criar_galaxia_x)
		var p := Planeta.new()
		p.id = id
		p.raio = float(d["raio"])
		p.position = d["pos"]
		add_child(p)
		_planetas[id] = p
		p.definir_sol(-p.position.normalized())
		var status := _status_planeta(id)
		_rotulo(id, p.position, p.raio * 1.08, str(d["nome"]).to_upper(), "%s\n%s" % [d["titulo"], status[0]], status[1], str(d["nome"]).to_upper(), 5200.0)
	# portais das rotas + trilhas de balizas
	for id in GameData.ROTAS:
		_criar_portal(id)
	# buracos negros (fora das rotas principais)
	for par in [[Vector3(0, -300, -7800), 60.0], [Vector3(-8200, 500, -5200), 50.0], [Vector3(7600, -400, -12400), 55.0]]:
		var b := BuracoNegro.new()
		b.raio_horizonte = par[1]
		b.raio_influencia = float(par[1]) * 19.0
		b.aceleracao_escape = 170.0
		b.position = par[0]
		add_child(b)
		_buracos.append(b)
		_rotulo("", b.position, float(par[1]) * 3.0, "BURACO NEGRO", "perigo", Color(0.8, 0.5, 1.0), "", 3800.0)
	_criar_galaxia_x()
	# cinturão de asteroides entre as órbitas
	var grupos := {}
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for i in int(1400 * Game.densidade()):
		var a := r.randf() * TAU
		var raio := r.randf_range(4800.0, 5400.0)
		var pos := Vector3(cos(a) * raio, r.randf_range(-70.0, 70.0) + sin(a * 3.0) * 40.0, sin(a) * raio)
		var s := r.randf_range(3.0, 26.0)
		var v := r.randi() % 5
		if not grupos.has(v):
			grupos[v] = []
		(grupos[v] as Array).append(Transform3D(Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, 0)) * Basis.from_scale(Vector3(s, s * 0.7, s)), pos))
	var mat_ast := Shaders.material("rocha", {"cor_a": Color(0.4, 0.37, 0.34), "cor_b": Color(0.14, 0.12, 0.11), "escala": 0.5, "metalico": 0.6})
	for v in grupos:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Modelos.malha_rocha(v)
		var lista: Array = grupos[v]
		mm.instance_count = lista.size()
		for i in lista.size():
			mm.set_instance_transform(i, lista[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat_ast
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## O objetivo final: a Galáxia X ao longe e o portal adormecido além de Cristalis.
const SHADER_GALAXIA := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
float q2(float x) { return x * x; }
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ruido(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}
uniform vec3 cor_nucleo : source_color = vec3(1.0, 0.8, 0.55);
uniform vec3 cor_bracos : source_color = vec3(0.6, 0.32, 1.0);
uniform float intensidade = 1.0;
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	vec2 p = vec2(q.x * 0.94 + q.y * 0.34, (q.y * 0.94 - q.x * 0.34) * 2.4);
	float r = length(p);
	float a = atan(p.y, p.x);
	float espiral = sin(a * 2.0 - log(r + 0.03) * 5.0 + TIME * 0.015);
	float poeira = ruido(p * 7.0 + vec2(a * 1.5, r * 3.0));
	float bracos = smoothstep(0.1, 1.0, espiral) * exp(-r * 2.4) * (0.55 + 0.9 * poeira);
	float faixa_escura = smoothstep(0.6, 1.0, ruido(p * 13.0)) * smoothstep(0.0, 0.5, espiral) * exp(-r * 3.0);
	float nucleo = exp(-q2(r * 4.5)) * 2.4 + exp(-r * 9.0) * 1.5;
	float estrelas = step(0.992, h(floor(UV * 520.0))) * exp(-r * 1.6) * 1.8;
	vec3 c = cor_nucleo * nucleo + cor_bracos * max(bracos - faixa_escura * 0.5, 0.0) + vec3(1.0, 0.95, 0.9) * estrelas;
	float borda = 1.0 - smoothstep(0.7, 1.0, length(q));
	ALBEDO = c * intensidade * borda;
}
"""

func _criar_galaxia_x() -> void:
	var revelada := bool(Game.progresso.get("ataque_visto", false)) or Game.aventura_ativa
	var aberto := Game.concluido("cristalis") or Game.aventura_ativa
	# a galáxia, muito além de Ártemis, na direção de Cristalis
	var sh := Shader.new()
	sh.code = SHADER_GALAXIA
	var mg := ShaderMaterial.new()
	mg.shader = sh
	mg.set_shader_parameter("intensidade", 1.0 if revelada else 0.45)
	var gal := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(9000, 9000)
	gal.mesh = q
	gal.material_override = mg
	gal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gal.position = Vector3(16000, 2600, -30000)
	add_child(gal)
	gal.look_at(Vector3.ZERO, Vector3.UP)
	gal.rotate_object_local(Vector3.UP, PI)
	if revelada:
		_rotulo("galaxia_x", gal.position, 2600.0, "GALÁXIA X", "o trono dos Imperadores Supremos", Color(0.85, 0.6, 1.0), "GALÁXIA X", 60000.0)
	else:
		_rotulo("galaxia_x", gal.position, 2600.0, "SINAL DESCONHECIDO", "galáxia sem registro", UI.COR_APAGADA, "???", 60000.0)
	# o portal antigo além de Cristalis: adormecido até o Arquiteto cair
	var c: Dictionary = GameData.PLANETAS["cristalis"]
	var dir := (gal.position - Vector3(c["pos"])).normalized()
	var pos: Vector3 = Vector3(c["pos"]) + dir * (float(c["raio"]) + 900.0)
	var shf := Shader.new()
	shf.code = Prologo.SHADER_FENDA
	var mf := ShaderMaterial.new()
	mf.shader = shf
	mf.set_shader_parameter("abertura", 1.0 if aberto else 0.18)
	var fenda := MeshInstance3D.new()
	var qf := QuadMesh.new()
	qf.size = Vector2(260, 520)
	fenda.mesh = qf
	fenda.material_override = mf
	fenda.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fenda.position = pos
	add_child(fenda)
	fenda.look_at(pos - dir, Vector3.UP)
	if revelada:
		var t := "PORTAL ANTIGO\n" + ("ABERTO — rumo à Galáxia X" if aberto else "adormecido")
		var cor_t := Color(0.85, 0.6, 1.0) if aberto else UI.COR_APAGADA
		# a fenda é o portal da rota "rota_portal" (Cristalis -> Zênite)
		if aberto or Game.arcade_ativo:
			t = "ROTA: PORTAL ANTIGO\nCristalis → Galáxia X"
			if GameData.em_breve("rota_portal"):
				t += "\nEM BREVE"
			elif Game.concluido("rota_portal"):
				t += "\nCONCLUÍDA ✓"
				cor_t = UI.COR_SUCESSO
			else:
				cor_t = UI.COR_DESTAQUE
		var linhas_t := t.split("\n", true, 1)
		_rotulo("rota_portal", pos, 280.0, linhas_t[0], linhas_t[1] if linhas_t.size() > 1 else "", cor_t, "PORTAL", 3000.0)
	_portais["rota_portal"] = pos
	if aberto or Game.arcade_ativo:
		mf.set_shader_parameter("abertura", 1.0)
	_criar_farol_zenite(pos, dir, revelada)


## Zênite, o Mundo-Trono: um farol dourado visto através da fenda.
const SHADER_FAROL := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color = vec3(1.0, 0.72, 0.32);
uniform float intensidade = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float a = atan(q.y, q.x);
	float nucleo = exp(-r * r * 60.0) * 3.0 + exp(-r * 7.0) * 0.9;
	float raios = pow(max(cos(a * 4.0), 0.0), 40.0) * exp(-r * 2.6) * 0.8 + pow(max(cos(a * 4.0 + 0.785), 0.0), 60.0) * exp(-r * 4.0) * 0.4;
	float anel = exp(-pow((r - 0.55 - 0.03 * sin(TIME * 0.7)) * 26.0, 2.0)) * 0.6;
	float borda = 1.0 - smoothstep(0.85, 1.0, r);
	ALBEDO = cor * (nucleo + raios + anel) * borda * intensidade;
}
"""


func _criar_farol_zenite(portal: Vector3, dir: Vector3, revelada: bool) -> void:
	var z: Dictionary = GameData.PLANETAS["zenite"]
	var pos: Vector3 = z["pos"]
	var sh := Shader.new()
	sh.code = SHADER_FAROL
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("intensidade", 1.0 if revelada else 0.25)
	var farol := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(320, 320)
	farol.mesh = q
	farol.material_override = m
	farol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	farol.position = pos
	add_child(farol)
	farol.look_at(portal, Vector3.UP)
	if revelada:
		var st := _status_planeta("zenite")
		_rotulo("zenite", pos + dir * 40.0, float(z["raio"]) * 2.0, str(z["nome"]).to_upper(), "%s\n%s" % [z["titulo"], st[0]], st[1], str(z["nome"]).to_upper(), 3000.0)


## 12500 -> "12.500"
static func _milhar(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "." + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _status_planeta(id: String) -> Array:
	if Game.aventura_ativa:
		if GameData.em_breve(id):
			return ["EM CONSTRUÇÃO", UI.COR_APAGADA]
		return ["INCURSÃO LIVRE", UI.COR_DESTAQUE]
	if Game.arcade_ativo:
		if GameData.em_breve(id):
			return ["EM CONSTRUÇÃO", UI.COR_APAGADA]
		if not Game.desbloqueado(id):
			return ["LIBERE NO MODO HISTÓRIA", UI.COR_PERIGO]
		if Game.concluido(id):
			return ["CONCLUÍDA ✓", UI.COR_SUCESSO]
		return ["ARCADE — JOGUE AQUI", UI.COR_DESTAQUE]
	if GameData.em_breve(id):
		return ["EM BREVE", UI.COR_APAGADA]
	if not Game.desbloqueado(id):
		return ["BLOQUEADO", UI.COR_PERIGO]
	if Game.concluido(id):
		return ["LIBERTADO ✓", UI.COR_SUCESSO]
	return ["POUSE AQUI", UI.COR_DESTAQUE]


func _criar_portal(id: String) -> void:
	if id == "rota_portal":
		return  # o portal desta rota é a fenda antiga (_criar_galaxia_x)
	var rota: Dictionary = GameData.ROTAS[id]
	var de: Dictionary = GameData.PLANETAS[rota["de"]]
	var para: Dictionary = GameData.PLANETAS[rota["para"]]
	var dir := (Vector3(para["pos"]) - Vector3(de["pos"])).normalized()
	var pos: Vector3 = Vector3(de["pos"]) + dir * (float(de["raio"]) + 420.0)
	var liberado := Game.desbloqueado(id) and not GameData.em_breve(id)
	var feito := Game.concluido(id)
	var portal := Node3D.new()
	portal.position = pos
	add_child(portal)
	portal.basis = Basis.looking_at(dir, Vector3.UP)
	var cor_a := Color(0.2, 0.85, 1.0) if liberado else Color(0.4, 0.4, 0.45)
	var cor_b := Color(0.55, 0.25, 1.0) if liberado else Color(0.25, 0.25, 0.3)
	var cor_luz := Color(0.3, 1.0, 0.6) if liberado else Color(1.0, 0.2, 0.15)
	# portal esculpido (blocos blindados chanfrados) quando o .glb o traz
	var hd: Variant = Modelos.do_modulo("criar", "portal_rota")
	if hd is Node3D:
		var g := hd as Node3D
		portal.add_child(g)
		var cx := AABB()
		var primeiro := true
		for n in g.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var b := (g.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
			cx = b if primeiro else cx.merge(b)
			primeiro = false
			if mi.name.contains("luz"):
				mi.material_override = Modelos.brilho(cor_luz, 4.0)
		var lado := maxf(cx.size.x, cx.size.y)
		if lado > 0.01:
			g.scale = Vector3.ONE * (168.0 / lado)
			g.position = -(cx.position + cx.size * 0.5) * g.scale.x
	else:
		Modelos.parte(portal, Modelos.toro(0.05, 64), Modelos.mat(Color(0.5, 0.52, 0.56), 0.9, 0.3), Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE * 150.0)
		for i in 8:
			var a := TAU * i / 8.0
			Modelos.parte(portal, Modelos.esfera(10), Modelos.brilho(cor_luz, 5.0), Vector3(cos(a), sin(a), 0) * 75.0, Vector3.ZERO, Vector3.ONE * 5.0)
	var disco := MeshInstance3D.new()
	disco.mesh = Modelos.quad()
	disco.material_override = Shaders.material("portal", {"cor_a": cor_a, "cor_b": cor_b, "energia": 1.6 if liberado else 0.5})
	disco.scale = Vector3.ONE * 142.0
	portal.add_child(disco)
	Modelos.desligar_sombras(portal)
	var texto := "%s → %s" % [GameData.nome_de(rota["de"]), GameData.nome_de(rota["para"])]
	var cor_txt := UI.COR_SUCESSO if feito else (UI.COR_DESTAQUE if liberado else UI.COR_APAGADA)
	if GameData.em_breve(id):
		texto += "\nEM BREVE"
	elif not liberado:
		texto += "\nBLOQUEADA"
	elif feito:
		texto += "\nCONCLUÍDA ✓"
	_rotulo(id, pos, 90.0, "ROTA: " + str(rota["nome"]).to_upper(), texto, cor_txt, "ROTA " + str(rota["nome"]).to_upper(), 2600.0, true)
	_portais[id] = pos
	# balizas mostrando o caminho até o planeta de destino
	if liberado:
		var fim: Vector3 = Vector3(para["pos"]) - dir * (float(para["raio"]) * 1.5)
		var dist := pos.distance_to(fim)
		var lista: Array = []
		var n := int(dist / 140.0)
		for i in range(1, n):
			lista.append(Transform3D(Basis.from_scale(Vector3.ONE * 4.0), pos.lerp(fim, float(i) / n)))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Modelos.esfera(8)
		mm.instance_count = lista.size()
		for i in lista.size():
			mm.set_instance_transform(i, lista[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = Modelos.brilho(Color(0.3, 0.9, 1.0) if not feito else Color(0.3, 1.0, 0.5), 3.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


# -----------------------------------------------------------------------------
#  Nomes no mapa
# -----------------------------------------------------------------------------
## Os nomes são etiquetas de tela presas ao astro, não objetos 3D. Ficam sempre
## nítidas, nunca se sobrepõem e só aparecem na área livre da vista. Na cabine,
## essa área é o vidro do canopi (Cabine.vista_livre, que muda com a nave), sem
## invadir painel nem colunas. Quando uma etiqueta precisa se afastar do astro
## para não cobrir outra, uma linha fina a liga a ele. O alvo tem prioridade,
## depois os mais próximos.
## O botão L3 (tecla N) troca o modo:
##   AUTOMÁTICO: o alvo completo e os nomes do que está por perto;
##   TODOS: o sistema inteiro, sem embolar;
##   SÓ O ALVO;
##   DESLIGADOS.
enum { NOMES_AUTO, NOMES_TODOS, NOMES_ALVO, NOMES_NENHUM }
const MODOS_NOMES := ["AUTOMÁTICO", "TODOS", "SÓ O ALVO", "DESLIGADOS"]
const MODOS_NOMES_MENU := ["Automático", "Todos", "Só o alvo", "Desligados"]
const FOLGA_NOMES := 10.0  # px livres entre etiquetas

var _rotulos: Array[Dictionary] = []
var _camada_nomes: Control
var _modo_nomes := NOMES_AUTO
var _aviso_nomes: Label
var _aviso_nomes_t := 0.0


## Registra o nome de um astro. centro/raio: a esfera que ele ocupa (a etiqueta
## fica logo acima do disco na tela); curto: o nome de longe ("" = some de longe);
## alcance: até onde aparece completo; secundario: rotas e afins, que só
## aparecem de perto no modo automático.
func _rotulo(id: String, centro: Vector3, raio: float, nome: String, info: String, cor: Color,
		curto: String = "", alcance: float = 4500.0, secundario: bool = false) -> void:
	var r := {
		"id": id, "centro": centro, "raio": raio, "nome": nome, "info": info, "cor": cor,
		"curto": curto, "alcance": alcance, "secundario": secundario,
		"estado": -1, "lado": 0, "alfa": 0.0,
		# astros com disco (sol e planetas) escondem o que está atrás deles
		"disco": id == "artemis" or GameData.PLANETAS.has(id),
	}
	_rotulos.append(r)
	if _camada_nomes:
		_montar_rotulo(r)


func _criar_camada_nomes() -> void:
	# camada própria, criada antes da do HUD: fica por baixo dele e do marcador
	var camada := CanvasLayer.new()
	camada.name = "Nomes"
	add_child(camada)
	_camada_nomes = Control.new()
	UI.tela_cheia(_camada_nomes)
	_camada_nomes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camada.add_child(_camada_nomes)
	_modo_nomes = clampi(int(Game.args.get("nomes", Game.config.get("nomes_mapa", NOMES_AUTO))), 0, MODOS_NOMES.size() - 1)
	for r in _rotulos:
		_montar_rotulo(r)
	_aviso_nomes = UI.rotulo("", 20, UI.COR_PRIMARIA, 4)
	_aviso_nomes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso_nomes.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_aviso_nomes.position = Vector2(-320, 168)
	_aviso_nomes.size = Vector2(640, 36)
	_aviso_nomes.modulate.a = 0.0
	camada.add_child(_aviso_nomes)


func _montar_rotulo(r: Dictionary) -> void:
	var cor: Color = r["cor"]
	var linha := Line2D.new()
	linha.width = 1.4
	linha.default_color = Color(cor.r, cor.g, cor.b, 0.5)
	linha.antialiased = true
	linha.points = PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	linha.visible = false
	_camada_nomes.add_child(linha)
	var caixa := VBoxContainer.new()
	caixa.add_theme_constant_override("separation", -3)
	caixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caixa.visible = false
	var ln := UI.rotulo(str(r["nome"]), 19, cor, 4)
	ln.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caixa.add_child(ln)
	var li := UI.rotulo(str(r["info"]), 14, Color(cor.lerp(Color.WHITE, 0.4), 0.82), 3)
	li.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caixa.add_child(li)
	_camada_nomes.add_child(caixa)
	r["caixa"] = caixa
	r["lbl_nome"] = ln
	r["lbl_info"] = li
	r["linha"] = linha
	# tamanhos das duas formas (completa e curta), medidos uma vez
	li.visible = str(r["info"]) != ""
	r["tam_completo"] = caixa.get_combined_minimum_size()
	ln.text = str(r["curto"]) if str(r["curto"]) != "" else str(r["nome"])
	li.visible = false
	r["tam_curto"] = caixa.get_combined_minimum_size()
	r["estado"] = 1


func _alternar_nomes() -> void:
	_modo_nomes = (_modo_nomes + 1) % MODOS_NOMES.size()
	Game.config["nomes_mapa"] = _modo_nomes
	Game.salvar()
	_aviso_nomes.text = "NOMES NO MAPA: " + str(MODOS_NOMES[_modo_nomes])
	_aviso_nomes_t = 1.8
	Game.sfx.tocar("menu", -8.0, 0.0)


## Área da tela onde os nomes podem ficar: o vidro livre da cabine, ou a tela
## inteira menos as faixas do HUD na câmera externa.
func _area_nomes(tela: Vector2) -> Rect2:
	if _modo_cabine:
		return Cabine.vista_livre(tela)
	return Rect2(tela * Vector2(0.03, 0.12), tela * Vector2(0.94, 0.7))


## O que cada nome mostra agora: 0 nada, 1 curto, 2 completo.
func _estado_rotulo(r: Dictionary, e_alvo: bool, d: float) -> int:
	var alcance: float = r["alcance"]
	var tem_curto := str(r["curto"]) != ""
	match _modo_nomes:
		NOMES_NENHUM:
			return 0
		NOMES_ALVO:
			return 2 if e_alvo else 0
		NOMES_TODOS:
			if e_alvo or d < alcance:
				return 2
			return 1 if tem_curto else 0
	# automático: o alvo completo; o resto só o nome, e só o que está por perto
	if e_alvo:
		return 2
	if d < alcance * (0.35 if r["secundario"] else 0.6):
		return 1
	return 0


func _atualizar_rotulos() -> void:
	if _camada_nomes == null:
		return
	var dt := get_physics_process_delta_time()
	if _aviso_nomes_t > 0.0:
		_aviso_nomes_t -= dt
		_aviso_nomes.modulate.a = clampf(_aviso_nomes_t * 2.0, 0.0, 1.0)
	var tela := get_viewport().get_visible_rect().size
	var area := _area_nomes(tela)
	var cam := camera.global_position
	var foco := tela.y / (2.0 * tan(deg_to_rad(camera.fov) * 0.5))
	var alvo_id := str(_alvos[_i_alvo]["id"]) if not _alvos.is_empty() else ""
	# discos dos astros na tela (escondem o que está atrás e não levam nomes por cima)
	var discos: Array = []
	for r in _rotulos:
		r["_pos"] = false
		r["_frente"] = false
		if not r.has("caixa"):
			continue
		var centro: Vector3 = r["centro"]
		if camera.is_position_behind(centro):
			continue
		var d := cam.distance_to(centro)
		r["_frente"] = true
		r["_c2"] = camera.unproject_position(centro)
		r["_rpx"] = minf(float(r["raio"]) / maxf(d, 1.0) * foco, tela.y)
		r["_d"] = d
		if r["disco"] and float(r["_rpx"]) > 3.0:
			discos.append(r)
	# candidatos: o que deveria aparecer, está à frente e não está encoberto
	var lista: Array = []
	for r in _rotulos:
		if not r["_frente"]:
			continue
		var d: float = r["_d"]
		var e_alvo := str(r["id"]) != "" and str(r["id"]) == alvo_id
		var est := _estado_rotulo(r, e_alvo, d)
		if est == 0 or _encoberto(r, discos):
			continue
		r["_est"] = est
		r["_alvo"] = e_alvo
		lista.append(r)
	# prioridade: alvo, depois completos, depois os mais próximos
	lista.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["_alvo"] != b["_alvo"]:
			return a["_alvo"]
		if a["_est"] != b["_est"]:
			return int(a["_est"]) > int(b["_est"])
		return float(a["_d"]) < float(b["_d"]))
	var ocupados: Array[Rect2] = []
	for r in lista:
		var est: int = r["_est"]
		var ret := _posicionar_rotulo(r, est, area, ocupados, discos)
		if ret.size.x <= 0.0 and est == 2 and not r["_alvo"]:
			# não coube completo: tenta só o nome
			est = 1
			ret = _posicionar_rotulo(r, est, area, ocupados, discos)
		if ret.size.x <= 0.0:
			continue
		ocupados.append(ret.grow(FOLGA_NOMES))
		r["_pos"] = true
		r["_ret"] = ret
		if est != int(r["estado"]):
			_mudar_forma_rotulo(r, est)
	# aplica: posição, linha até o astro e transparência (aparece e some suave)
	for r in _rotulos:
		if not r.has("caixa"):
			continue
		var caixa: Control = r["caixa"]
		var linha: Line2D = r["linha"]
		var alfa: float = r["alfa"]
		if r["_pos"]:
			var ret: Rect2 = r["_ret"]
			caixa.position = ret.position
			caixa.size = ret.size
			var longe := clampf((float(r["_d"]) - float(r["alcance"])) / (float(r["alcance"]) * 1.6), 0.0, 1.0)
			var meta := 1.0 if r["_alvo"] else lerpf(0.95, 0.6, longe)
			alfa = move_toward(alfa, meta, dt * 5.0)
			# a linha liga a etiqueta ao topo do disco quando ela se afastou dele
			var c2: Vector2 = r["_c2"]
			var ancora := c2 - Vector2(0.0, float(r["_rpx"]))
			var ponto := Vector2(clampf(ancora.x, ret.position.x, ret.end.x), clampf(ancora.y, ret.position.y, ret.end.y))
			linha.visible = ancora.distance_to(ponto) > 16.0 and area.has_point(ancora)
			if linha.visible:
				linha.points = PackedVector2Array([ancora, ponto])
		else:
			alfa = move_toward(alfa, 0.0, dt * 9.0)
			linha.visible = false
		r["alfa"] = alfa
		caixa.visible = alfa > 0.01
		caixa.modulate.a = alfa
		linha.modulate.a = alfa


## Procura um lugar livre para a etiqueta em volta do astro (acima, nos lados,
## embaixo e empilhada acima). Devolve um Rect2 vazio se não couber.
func _posicionar_rotulo(r: Dictionary, est: int, area: Rect2, ocupados: Array[Rect2], discos: Array) -> Rect2:
	var tam: Vector2 = r["tam_completo"] if est == 2 else r["tam_curto"]
	var c2: Vector2 = r["_c2"]
	var r_px: float = r["_rpx"]
	var topo := c2 - Vector2(0.0, r_px)
	var cands: Array[Vector2] = [
		topo + Vector2(-tam.x * 0.5, -tam.y - 6.0),               # acima
		topo + Vector2(10.0, -tam.y - 2.0),                       # acima à direita
		topo + Vector2(-tam.x - 10.0, -tam.y - 2.0),              # acima à esquerda
		c2 + Vector2(r_px * 0.75 + 12.0, -tam.y * 0.5),            # à direita
		c2 + Vector2(-r_px * 0.75 - 12.0 - tam.x, -tam.y * 0.5),   # à esquerda
		c2 + Vector2(-tam.x * 0.5, r_px + 6.0),                   # embaixo
		topo + Vector2(-tam.x * 0.5, -tam.y * 2.0 - 16.0),         # empilhado acima
		topo + Vector2(-tam.x * 0.5, -tam.y * 3.0 - 26.0),
	]
	# o astro (ou o topo dele) precisa estar dentro da vista; o alvo vale
	# também quando só um pedaço do disco dele está à vista
	if not area.has_point(topo) and not area.has_point(c2):
		var perto := c2.clamp(area.position, area.end)
		if not r["_alvo"] or c2.distance_to(perto) > r_px * 0.9:
			return Rect2()
	# tenta primeiro o lugar do quadro anterior (sem pular de um lado para o outro)
	var ordem: Array[int] = [int(r["lado"])]
	for i in cands.size():
		if i != int(r["lado"]):
			ordem.append(i)
	for i in ordem:
		var ret := Rect2(cands[i], tam)
		if not area.encloses(ret):
			continue
		var livre := true
		for o in ocupados:
			if o.intersects(ret):
				livre = false
				break
		if livre:
			# nem por cima do disco de outro astro
			for o in discos:
				if not is_same(o, r) and _rect_no_disco(ret, o["_c2"], float(o["_rpx"])):
					livre = false
					break
		if livre:
			r["lado"] = i
			return ret
	if r["_alvo"]:
		# o alvo sempre aparece: preso à borda da vista, acima do astro
		var p := cands[0]
		p.x = clampf(p.x, area.position.x, area.end.x - tam.x)
		p.y = clampf(p.y, area.position.y, area.end.y - tam.y)
		r["lado"] = 0
		return Rect2(p, tam)
	return Rect2()


## O astro está atrás do disco de outro mais perto da câmera?
func _encoberto(r: Dictionary, discos: Array) -> bool:
	var c2: Vector2 = r["_c2"]
	var d: float = r["_d"]
	for o in discos:
		if not is_same(o, r) and float(o["_d"]) < d and c2.distance_to(o["_c2"]) < float(o["_rpx"]) * 0.95:
			return true
	return false


static func _rect_no_disco(ret: Rect2, c: Vector2, raio: float) -> bool:
	if raio < 14.0:
		return false  # astro pequeno na tela: o nome pode encostar
	var q := c.clamp(ret.position, ret.end)
	return q.distance_to(c) < raio * 0.92


func _mudar_forma_rotulo(r: Dictionary, est: int) -> void:
	var ln: Label = r["lbl_nome"]
	var li: Label = r["lbl_info"]
	var curto := str(r["curto"]) if str(r["curto"]) != "" else str(r["nome"])
	ln.text = str(r["nome"]) if est == 2 else curto
	li.visible = est == 2 and str(r["info"]) != ""
	r["estado"] = est


func _criar_nave() -> void:
	nave = Node3D.new()
	add_child(nave)
	modelo = Modelos.nave_jogador()
	nave.add_child(modelo)
	_chamas = modelo.get_meta("chamas", [])
	Inventario.pintar(modelo)
	cabine = Cabine.new()
	cabine.position = olhos_cabine
	nave.add_child(cabine)
	# a cabine é a câmera principal; a escolha vale também para as fases
	_modo_cabine = str(Game.args.get("camera", Game.config.get("camera_nave", "cabine"))) != "externa"
	cabine.visible = _modo_cabine
	modelo.visible = not _modo_cabine
	camera = Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.3
	camera.far = 40000.0
	add_child(camera)
	camera.make_current()


func _montar_alvos() -> void:
	_alvos.clear()
	for id in GameData.PLANETAS:
		var d: Dictionary = GameData.PLANETAS[id]
		_alvos.append({"id": id, "tipo": "planeta", "pos": d["pos"], "raio": float(d["raio"]), "nome": d["nome"]})
	for id in GameData.ROTAS:
		var rota: Dictionary = GameData.ROTAS[id]
		_alvos.append({"id": id, "tipo": "rota", "pos": _portais[id], "raio": 75.0, "nome": "Rota: " + str(rota["nome"])})
	var obj := GameData.proximo_objetivo()
	for i in _alvos.size():
		if _alvos[i]["id"] == obj:
			_i_alvo = i


func _posicionar_inicio() -> void:
	if not GameData.PLANETAS.has(local_inicial):
		local_inicial = "neridia"
	var p: Dictionary = GameData.PLANETAS[local_inicial]
	var centro: Vector3 = p["pos"]
	var alvo: Vector3 = _alvos[_i_alvo]["pos"]
	var raio := float(p["raio"])
	if alvo.distance_to(centro) < 1.0:
		# começo no planeta-alvo: o sol fica às costas, o planeta iluminado à
		# frente e os outros mundos enfileirados ao fundo
		var lado_sol := (Vector3.ZERO - centro).normalized()
		nave.position = centro + lado_sol * raio * 5.2 + Vector3(raio * 0.9, raio * 0.7, 0)
		nave.basis = Basis.looking_at((centro + Vector3(-raio * 0.3, 0, 0) - nave.position).normalized(), Vector3.UP)
	else:
		var dir := (alvo - centro).normalized()
		nave.position = centro + dir * raio * 2.2 + Vector3(0, raio * 0.4, 0)
		nave.basis = Basis.looking_at((alvo - nave.position).normalized(), Vector3.UP)
	velocidade = 40.0
	camera.global_transform = _transform_camera_externa()


# -----------------------------------------------------------------------------
#  HUD
# -----------------------------------------------------------------------------
func _criar_hud() -> void:
	_criar_camada_nomes()
	var camada := CanvasLayer.new()
	camada.layer = 10
	add_child(camada)
	var raiz := Control.new()
	UI.tela_cheia(raiz)
	raiz.theme = UI.tema()
	camada.add_child(raiz)
	_hud_raiz = raiz
	_mat_vel = Shaders.material("velocidade", {"intensidade": 0.0})
	var linhas := ColorRect.new()
	UI.tela_cheia(linhas)
	linhas.material = _mat_vel
	raiz.add_child(linhas)
	_mat_vinheta = Shaders.material("vinheta", {"cor": Color(0.55, 0.2, 1.0), "intensidade": 0.0})
	var vinheta := ColorRect.new()
	UI.tela_cheia(vinheta)
	vinheta.material = _mat_vinheta
	raiz.add_child(vinheta)
	var esq := VBoxContainer.new()
	esq.position = Vector2(28, 22)
	raiz.add_child(esq)
	esq.add_child(UI.rotulo("MAPA DA GALÁXIA  •  SISTEMA ÁRTEMIS", 22, UI.COR_PRIMARIA, 4))
	_lbl_objetivo = UI.rotulo("", 18, UI.COR_DESTAQUE, 4)
	esq.add_child(_lbl_objetivo)
	_lbl_status = UI.rotulo("", 16, Color(0.8, 0.6, 1.0), 3)
	esq.add_child(_lbl_status)
	var dir := VBoxContainer.new()
	dir.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	dir.position = Vector2(-460, 22)
	dir.custom_minimum_size = Vector2(430, 0)
	raiz.add_child(dir)
	_lbl_alvo = UI.rotulo("", 24, Color.WHITE, 5)
	_lbl_alvo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dir.add_child(_lbl_alvo)
	_lbl_alvo_info = UI.rotulo("", 17, UI.COR_APAGADA, 3)
	_lbl_alvo_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dir.add_child(_lbl_alvo_info)
	_lbl_prompt = UI.rotulo("", 30, UI.COR_DESTAQUE, 7)
	_lbl_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_lbl_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_prompt.position = Vector2(-600, -190)
	_lbl_prompt.size = Vector2(1200, 80)
	raiz.add_child(_lbl_prompt)
	_lbl_gravidade = UI.rotulo("", 28, Color(0.85, 0.55, 1.0), 6)
	_lbl_gravidade.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_lbl_gravidade.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_gravidade.position = Vector2(-500, 120)
	_lbl_gravidade.size = Vector2(1000, 50)
	raiz.add_child(_lbl_gravidade)
	_lbl_vel = UI.rotulo("", 20, UI.COR_TEXTO, 4)
	_lbl_vel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_lbl_vel.position = Vector2(28, -120)
	raiz.add_child(_lbl_vel)
	var dica := UI.rotulo("Analógico: pilotar   RT: turbo   LT: freio   LB/RB: girar   X: próximo alvo   R3: piloto automático   L3: nomes   Y: pousar   Back: câmera", 15, UI.COR_APAGADA, 3)
	dica.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	dica.position = Vector2(28, -40)
	raiz.add_child(dica)
	# marcador do alvo
	_marcador = Line2D.new()
	_marcador.points = PackedVector2Array([Vector2(0, -16), Vector2(16, 0), Vector2(0, 16), Vector2(-16, 0)])
	_marcador.closed = true
	_marcador.width = 3.0
	_marcador.default_color = UI.COR_DESTAQUE
	camada.add_child(_marcador)
	_lbl_marcador = UI.rotulo("", 16, UI.COR_DESTAQUE, 4)
	_lbl_marcador.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_marcador.size = Vector2(300, 30)
	camada.add_child(_lbl_marcador)
	_seta = Polygon2D.new()
	_seta.polygon = PackedVector2Array([Vector2(22, 0), Vector2(-10, -14), Vector2(-4, 0), Vector2(-10, 14)])
	_seta.color = UI.COR_DESTAQUE
	camada.add_child(_seta)
	# transmissão (história)
	_transmissao = PanelContainer.new()
	_transmissao.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_transmissao.position = Vector2(28, -380)
	_transmissao.custom_minimum_size = Vector2(620, 0)
	_transmissao.visible = false
	raiz.add_child(_transmissao)
	var m := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + lado, 16)
	_transmissao.add_child(m)
	# retrato ao vivo de quem fala (busto esculpido) ao lado do texto
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 16)
	m.add_child(linha)
	_retrato = Retrato.new()
	_retrato.visible = false
	linha.add_child(_retrato)
	_lbl_transmissao = UI.rotulo("", 19, UI.COR_TEXTO, 3)
	_lbl_transmissao.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_transmissao.custom_minimum_size = Vector2(590, 0)
	linha.add_child(_lbl_transmissao)


func _mostrar_transmissao(titulo: String, texto: String) -> void:
	_lbl_transmissao.text = titulo + "\n\n" + texto
	_lbl_transmissao.visible_ratio = 0.0
	var quem := Retrato.id_do_titulo(titulo)
	_retrato.visible = quem != "" and _retrato.mostrar(quem, true)
	_retrato.falar(false)
	_transmissao_ini = titulo.length() + 2
	_transmissao_voz = Game.voz.falar(titulo, texto, self) if Game.voz != null else 0.0
	_transmissao.visible = true
	_transmissao_t = 0.0
	Game.sfx.tocar("alerta", -14.0, 0.0)


func _atualizar_hud(delta: float) -> void:
	var alvo: Dictionary = _alvos[_i_alvo]
	var pos: Vector3 = alvo["pos"]
	var dist := maxf(nave.position.distance_to(pos) - float(alvo["raio"]), 0.0)
	if Game.aventura_ativa:
		_lbl_objetivo.text = "SIMULADOR DA TEG   •   MODO AVENTURA   •   TUDO LIBERADO"
	elif Game.arcade_ativo:
		_lbl_objetivo.text = "ARCADE   •   VIDAS %d   •   PONTOS %s   •   META %s" % [int(Game.arcade["vidas"]), _milhar(int(Game.arcade["pontos"])), _milhar(Game.meta_arcade())]
	else:
		_lbl_objetivo.text = "Próximo objetivo: " + GameData.nome_de(GameData.proximo_objetivo())
	var st := ""
	if ancora:
		st = "ÂNCORA GRAVITACIONAL: ATIVA"
	if _auto:
		st += ("   •   " if st != "" else "") + "PILOTO AUTOMÁTICO"
	_lbl_status.text = st
	_lbl_alvo.text = "ALVO: " + str(alvo["nome"]).to_upper()
	var info := "%s  •  %s" % [_formatar_dist(dist), _descricao_alvo(alvo)]
	_lbl_alvo_info.text = info
	_lbl_vel.text = "VELOCIDADE  %d m/s" % int(velocidade)
	_lbl_vel.visible = not _modo_cabine
	var intens := clampf((velocidade - VEL_CRUZEIRO) / (VEL_TURBO - VEL_CRUZEIRO), 0.0, 1.0)
	_mat_vel.set_shader_parameter("intensidade", intens * 0.8)
	_mat_vinheta.set_shader_parameter("intensidade", _prox_gravidade * 1.2)
	if _prox_gravidade > 0.02:
		_lbl_gravidade.text = "⚠ CAMPO GRAVITACIONAL — %d%%" % int(_prox_gravidade * 100.0)
		_lbl_gravidade.modulate.a = 0.6 + 0.4 * sin(_t * 8.0)
	else:
		_lbl_gravidade.text = ""
	# prompt de interação
	_lbl_prompt.text = _texto_interacao()
	# marcador na tela
	var tela := get_viewport().get_visible_rect().size
	var atras := camera.is_position_behind(pos)
	var p2 := camera.unproject_position(pos)
	var margem := 60.0
	var dentro := not atras and p2.x > margem and p2.x < tela.x - margem and p2.y > margem and p2.y < tela.y - margem
	if dentro:
		_marcador.visible = true
		_lbl_marcador.visible = true
		_seta.visible = false
		_marcador.position = p2
		_marcador.rotation = _t * 1.5
		_lbl_marcador.position = p2 + Vector2(-150, 22)
		_lbl_marcador.text = _formatar_dist(dist)
	else:
		_marcador.visible = false
		_lbl_marcador.visible = false
		_seta.visible = true
		var centro := tela * 0.5
		var d := (p2 - centro)
		if atras:
			d = -d
		if d.length() < 1.0:
			d = Vector2(0, 1)
		d = d.normalized()
		var k := minf((centro.x - margem) / maxf(absf(d.x), 0.001), (centro.y - margem) / maxf(absf(d.y), 0.001))
		_seta.position = centro + d * k
		_seta.rotation = d.angle()
	# transmissão
	if _transmissao.visible:
		_transmissao_t += delta
		# com voz, o texto aparece no ritmo da fala e a caixa espera a fala acabar
		var falando := _transmissao_voz > 0.0 and Game.voz.falando_agora(self)
		if falando:
			_lbl_transmissao.visible_characters = _transmissao_ini + Game.voz.caracteres_visiveis(_lbl_transmissao.text.length() - _transmissao_ini)
		elif _transmissao_voz > 0.0:
			_lbl_transmissao.visible_ratio = 1.0
		else:
			_lbl_transmissao.visible_ratio = minf(1.0, _transmissao_t * 0.05 * 4.0 / maxf(_lbl_transmissao.text.length() / 120.0, 1.0))
		if _transmissao_t > maxf(16.0, _transmissao_voz + 2.5) and not falando:
			_transmissao.visible = false


func _formatar_dist(d: float) -> String:
	if d > 1000.0:
		return "%.1f km" % (d / 1000.0)
	return "%d m" % int(d)


func _descricao_alvo(alvo: Dictionary) -> String:
	var id: String = alvo["id"]
	if Game.aventura_ativa:
		if GameData.em_breve(id):
			return "Em construção"
		if alvo["tipo"] == "planeta":
			return str(GameData.PLANETAS[id]["titulo"]) + "  •  incursão livre"
		return "Rota liberada — incursão livre"
	if Game.arcade_ativo:
		if GameData.em_breve(id):
			return "Em construção"
		if not Game.desbloqueado(id):
			return "Bloqueada — no Modo História, conclua %s" % GameData.nome_de(GameData.requisito(id))
		if Game.concluido(id):
			return "Concluída  •  %s pts" % _milhar(int((Game.arcade["arena_pts"] as Dictionary).get(id, 0)))
		return "Meta %s pts  •  recorde da fase %s" % [_milhar(Game.meta_arcade()), _milhar(Game.recorde(Arcade.chave_recorde(id)))]
	if alvo["tipo"] == "planeta":
		var d: Dictionary = GameData.PLANETAS[id]
		var s: String = d["titulo"]
		if Game.concluido(id):
			s += "  •  recorde %d" % Game.recorde(id)
		return s + "  •  " + str(_status_planeta(id)[0])
	var rota: Dictionary = GameData.ROTAS[id]
	if GameData.em_breve(id):
		return "Em breve"
	if not Game.desbloqueado(id):
		return "Bloqueada (conclua %s)" % GameData.nome_de(GameData.requisito(id))
	if Game.concluido(id):
		return "Concluída  •  recorde %d" % Game.recorde(id)
	return "Liberada — entre no portal"


func _texto_interacao() -> String:
	if _interacao.is_empty():
		return ""
	var id: String = _interacao["id"]
	if Game.aventura_ativa:
		var nome_av := str(GameData.PLANETAS[id]["nome"]) if _interacao["tipo"] == "planeta" else str(GameData.ROTAS[id]["nome"])
		if GameData.em_breve(id):
			return "%s — em construção" % nome_av
		if _interacao["tipo"] == "planeta":
			return "[Y] INCURSÃO LIVRE EM %s\nSem missão — só explorar" % nome_av.to_upper()
		return "[Y] INCURSÃO LIVRE NA ROTA: %s\nSem missão — só explorar" % nome_av.to_upper()
	if Game.arcade_ativo:
		var nome := str(GameData.PLANETAS[id]["nome"]) if _interacao["tipo"] == "planeta" else str(GameData.ROTAS[id]["nome"])
		if GameData.em_breve(id):
			return "%s — em construção" % nome
		if not Game.desbloqueado(id):
			return "%s — bloqueada no Arcade\nLibere no Modo História: conclua %s" % [nome, GameData.nome_de(GameData.requisito(id))]
		if Game.concluido(id):
			return "%s — fase concluída ✓\nEscolha outra fase no mapa" % nome
		return "[Y] JOGAR: %s\nMeta %s pts  •  90 segundos" % [nome.to_upper(), _milhar(Game.meta_arcade())]
	if _interacao["tipo"] == "planeta":
		var d: Dictionary = GameData.PLANETAS[id]
		if GameData.em_breve(id):
			return "%s — %s\nEm construção. Volte em breve!" % [d["nome"], d["titulo"]]
		if not Game.desbloqueado(id):
			return "%s está bloqueado\nConclua: %s" % [d["nome"], GameData.nome_de(GameData.requisito(id))]
		return "[Y] POUSAR EM %s\n%s" % [str(d["nome"]).to_upper(), GameData.FASES[d["fase"]]["subtitulo"]]
	var rota: Dictionary = GameData.ROTAS[id]
	if GameData.em_breve(id):
		return "Rota %s — em breve" % rota["nome"]
	if not Game.desbloqueado(id):
		return "Rota bloqueada\nConclua: %s" % GameData.nome_de(GameData.requisito(id))
	return "[Y] ENTRAR NA ROTA: %s\n%s → %s" % [str(rota["nome"]).to_upper(), GameData.nome_de(rota["de"]), GameData.nome_de(rota["para"])]


func _interacao_disponivel() -> bool:
	if _interacao.is_empty():
		return false
	var id: String = _interacao["id"]
	var dados: Dictionary = GameData.PLANETAS[id] if _interacao["tipo"] == "planeta" else GameData.ROTAS[id]
	if Game.arcade_ativo and Game.concluido(id):
		return false
	return not GameData.em_breve(id) and Game.desbloqueado(id) and str(dados["fase"]) != ""


# -----------------------------------------------------------------------------
#  Voo
# -----------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_t += delta
	if not _pouso.is_empty():
		_voo_pouso(delta)
		return
	if _saindo:
		velocidade = move_toward(velocidade, VEL_TURBO * 1.5, ACEL * 3.0 * delta)
		nave.position += -nave.basis.z * velocidade * delta
		_atualizar_camera(delta)
		_atualizar_rotulos()
		return
	var entrada := Input.get_vector("mover_esquerda", "mover_direita", "mover_cima", "mover_baixo")
	if bool(Game.config["inverter_y"]):
		entrada.y = -entrada.y
	var rolagem := Input.get_axis("girar_esquerda", "girar_direita")
	var alvo_vel := VEL_CRUZEIRO
	if Input.is_action_pressed("turbo"):
		alvo_vel = VEL_TURBO
	elif Input.is_action_pressed("freio"):
		alvo_vel = 0.0
	if entrada.length() > 0.25 and _auto:
		_auto = false
	if _auto:
		var res := _piloto_automatico()
		entrada = res[0]
		alvo_vel = res[1]
		rolagem = 0.0
	_entrada = entrada
	var alvo_giro := Vector3(-entrada.y * 1.1, -entrada.x * 1.15, -rolagem * 1.9)
	_giro = _giro.lerp(alvo_giro, 1.0 - exp(-4.5 * delta))
	nave.rotate_object_local(Vector3.RIGHT, _giro.x * delta)
	nave.rotate_object_local(Vector3.UP, _giro.y * delta)
	nave.rotate_object_local(Vector3.FORWARD, -_giro.z * delta)
	# nivelamento suave quando não há rolagem manual
	if absf(rolagem) < 0.1 and not _modo_cabine:
		var direita := nave.basis.x
		var nivel := direita.dot(Vector3.UP)
		nave.rotate_object_local(Vector3.FORWARD, nivel * 0.6 * delta)
	nave.basis = nave.basis.orthonormalized()
	var acel := ACEL * (2.2 if alvo_vel > velocidade and alvo_vel >= VEL_TURBO else 1.0)
	velocidade = move_toward(velocidade, alvo_vel, acel * delta)
	# gravidade dos buracos negros
	var g := Vector3.ZERO
	_prox_gravidade = 0.0
	for b in _buracos:
		g += b.aceleracao_em(nave.position)
		_prox_gravidade = maxf(_prox_gravidade, b.proximidade(nave.position))
		if b.dentro_do_horizonte(nave.position, 4.0) and not _resgatando:
			_resgatar()
	if ancora:
		g *= 0.35
	_deriva += g * delta
	_deriva *= exp(-0.4 * delta)
	nave.position += (-nave.basis.z * velocidade + _deriva) * delta
	_colisoes()
	_detectar_interacao()
	_animar_nave(delta)
	_atualizar_camera(delta)
	_atualizar_luz()
	_atualizar_hud(delta)
	_atualizar_rotulos()
	if _modo_cabine:
		var contatos: Array = []
		var inv := nave.global_transform.affine_inverse()
		for a in _alvos:
			contatos.append([inv * Vector3(a["pos"]), "planeta" if a["tipo"] == "planeta" else "portal"])
		for b in _buracos:
			contatos.append([inv * b.position, "buraco"])
		var texto := "ALERTA GRAVITACIONAL" if _prox_gravidade > 0.05 else ""
		cabine.atualizar(delta, velocidade, VEL_TURBO, 1.0, 1.0 - _prox_gravidade, contatos, 9000.0, _entrada, _prox_gravidade, texto, "ÂNCORA" if ancora else "")


func _piloto_automatico() -> Array:
	var alvo: Dictionary = _alvos[_i_alvo]
	var pos: Vector3 = alvo["pos"]
	var parada := float(alvo["raio"]) * (1.6 if alvo["tipo"] == "planeta" else 0.0) + (60.0 if alvo["tipo"] == "rota" else 0.0)
	var ate := pos - nave.position
	var dist := ate.length() - parada
	# desvia de buracos negros próximos
	for b in _buracos:
		var db := nave.position - b.position
		if db.length() < b.raio_influencia * 1.1:
			ate += db.normalized() * (b.raio_influencia * 1.4 - db.length()) * 3.0
	var local := nave.basis.inverse() * ate.normalized()
	var entrada := Vector2(clampf(local.x * 2.5, -1.0, 1.0), clampf(local.y * 2.5, -1.0, 1.0))
	if local.z > 0.0:
		entrada.x = 1.0 if local.x >= 0.0 else -1.0
	var vel := clampf(dist * 0.45, 0.0, VEL_TURBO)
	if local.z > -0.7:
		vel = minf(vel, VEL_CRUZEIRO * 0.6)
	if dist < 30.0:
		_auto = false
		Game.sfx.tocar("checkpoint", -8.0, 0.0)
	return [Vector2(entrada.x, -entrada.y), vel]


func _colisoes() -> void:
	for id in GameData.PLANETAS:
		var d: Dictionary = GameData.PLANETAS[id]
		var c: Vector3 = d["pos"]
		var minimo := float(d["raio"]) * 1.06
		var v := nave.position - c
		if v.length() < minimo:
			nave.position = c + v.normalized() * minimo
			velocidade *= 0.6
			_deriva = Vector3.ZERO
	var vs := nave.position
	if vs.length() < RAIO_SOL * 1.5:
		nave.position = vs.normalized() * RAIO_SOL * 1.5
		velocidade *= 0.5


func _detectar_interacao() -> void:
	_interacao = {}
	for a in _alvos:
		var lim := float(a["raio"]) * 2.0 if a["tipo"] == "planeta" else DIST_PORTAL
		if nave.position.distance_to(a["pos"]) < lim:
			_interacao = a
			return


func _resgatar() -> void:
	_resgatando = true
	Game.sfx.tocar("explosao_grande", -4.0, 0.0)
	_mostrar_transmissao("RESGATE DE EMERGÊNCIA", "A nave cruzou o horizonte de eventos! O sistema de salto de emergência tirou você de lá por um triz e levou a nave de volta ao último planeta.")
	var flash := ColorRect.new()
	flash.color = Color(1, 1, 1, 0)
	UI.tela_cheia(flash)
	var camada := CanvasLayer.new()
	camada.layer = 60
	add_child(camada)
	camada.add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "color:a", 1.0, 0.35)
	tw.tween_callback(_posicionar_inicio)
	tw.tween_callback(func() -> void: _deriva = Vector3.ZERO)
	tw.tween_property(flash, "color:a", 0.0, 0.8)
	tw.tween_callback(camada.queue_free)
	tw.tween_callback(func() -> void: _resgatando = false)


func _animar_nave(delta: float) -> void:
	modelo.rotation.z = lerpf(modelo.rotation.z, -_giro.y * 0.35, 1.0 - exp(-4.0 * delta))
	var forca := 0.5 + velocidade / VEL_CRUZEIRO * 0.6
	for c in _chamas:
		var mi := c as MeshInstance3D
		var f := (0.85 + randf() * 0.3) * minf(forca, 2.2)
		mi.scale = Vector3(0.42, 1.6 * f, 0.42)
		mi.position.z = 2.76 + 0.8 * f


func _transform_camera_externa() -> Transform3D:
	var turbo := clampf((velocidade - VEL_CRUZEIRO) / (VEL_TURBO - VEL_CRUZEIRO), 0.0, 1.0)
	# bem próxima: logo atrás e um pouco acima da nave
	var ce := Cabine.camera_externa()
	var pos := nave.transform * Vector3(0, ce.x + 0.1 + turbo * 0.5, ce.y + 0.2 + turbo * 2.5)
	var t := Transform3D(Basis.IDENTITY, pos)
	return t.looking_at(nave.transform * Vector3(0, 0.9, -30.0), nave.basis.y)


func _atualizar_camera(delta: float) -> void:
	var turbo := clampf((velocidade - VEL_CRUZEIRO) / (VEL_TURBO - VEL_CRUZEIRO), 0.0, 1.0)
	if _modo_cabine:
		camera.global_transform = nave.global_transform * Transform3D(Basis.IDENTITY, olhos_cabine)
		camera.near = 0.05
		camera.fov = lerpf(camera.fov, Cabine.fov() - 2.0 + turbo * 10.0, 1.0 - exp(-4.0 * delta))
		return
	camera.near = 0.3
	var alvo := _transform_camera_externa()
	var k := 1.0 - exp(-7.0 * delta)
	camera.global_transform = Transform3D(camera.global_basis.slerp(alvo.basis, k).orthonormalized(), camera.global_position.lerp(alvo.origin, k))
	camera.fov = lerpf(camera.fov, 70.0 + turbo * 14.0, 1.0 - exp(-4.0 * delta))


func _atualizar_luz() -> void:
	var d := nave.position
	if d.length() > 1.0:
		sol.basis = Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.FORWARD)


# -----------------------------------------------------------------------------
#  Entrada
# -----------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if _menu != null or _saindo:
		return
	if event.is_action_pressed("pausar"):
		_pausar()
	elif event.is_action_pressed("interagir") or event.is_action_pressed("atirar"):
		if _transmissao.visible and _transmissao_t > 0.6:
			_transmissao.visible = false
			if Game.voz != null and Game.voz.falando_agora(self):
				Game.voz.parar()
		elif _interacao_disponivel():
			_entrar()
	elif event.is_action_pressed("proximo_alvo"):
		_i_alvo = (_i_alvo + 1) % _alvos.size()
		Game.sfx.tocar("menu", -8.0, 0.0)
	elif event.is_action_pressed("piloto_auto"):
		_auto = not _auto
		Game.sfx.tocar("checkpoint" if _auto else "menu", -10.0, 0.0)
	elif event.is_action_pressed("camera"):
		_alternar_camera()
	elif event.is_action_pressed("nomes"):
		_alternar_nomes()


func _alternar_camera() -> void:
	_modo_cabine = not _modo_cabine
	modelo.visible = not _modo_cabine
	cabine.visible = _modo_cabine
	Game.config["camera_nave"] = "cabine" if _modo_cabine else "externa"
	Game.salvar()
	Game.sfx.tocar("menu", -8.0, 0.0)


func _entrar() -> void:
	var id: String = _interacao["id"]
	var fase := str(GameData.PLANETAS[id]["fase"]) if _interacao["tipo"] == "planeta" else str(GameData.ROTAS[id]["fase"])
	if Game.aventura_ativa:
		Game.geral["aventura_local"] = id if _interacao["tipo"] == "planeta" else str(GameData.ROTAS[id]["de"])
	elif Game.arcade_ativo:
		Game.arcade["local"] = id if _interacao["tipo"] == "planeta" else str(GameData.ROTAS[id]["de"])
	elif _interacao["tipo"] == "planeta":
		Game.progresso["ultimo_local"] = id
	if _interacao["tipo"] == "planeta":
		_iniciar_pouso(id, fase)
		return
	_saindo = true
	_auto = false
	Game.sfx.tocar("warp", -2.0, 0.0)
	await get_tree().create_timer(0.5).timeout
	if Game.aventura_ativa:
		Game.iniciar_exploracao(fase)
	elif Game.arcade_ativo:
		Game.iniciar_arcade(fase)
	else:
		Game.iniciar_fase(fase)


func _pausar() -> void:
	get_tree().paused = true
	_menu = MenuOverlay.new("PAUSA", "Mapa da Galáxia" + ("  •  Modo Arcade" if Game.arcade_ativo else ("  •  Simulador (Modo Aventura)" if Game.aventura_ativa else "")))
	_menu.ao_cancelar = _continuar
	add_child(_menu)
	_menu.botao("Continuar", _continuar)
	var c := _menu.botao("Câmera: " + ("Cabine" if _modo_cabine else "Externa"), Callable())
	c.pressed.connect(_ciclar_camera_botao.bind(c))
	var n := _menu.botao("Nomes no mapa: " + str(MODOS_NOMES_MENU[_modo_nomes]), Callable())
	n.pressed.connect(_ciclar_nomes_botao.bind(n))
	var q := _menu.botao("Qualidade gráfica: " + Game.nome_qualidade(), Callable())
	q.pressed.connect(_ciclar_qualidade_botao.bind(q))
	if Game.aventura_ativa:
		_menu.botao("Hangar do simulador (tudo liberado)", Game.ir_para_hangar.bind("aventura"))
		_menu.botao("Voo livre no espaço profundo", Game.ir_para_espaco_profundo)
	elif not Game.arcade_ativo:
		_menu.botao("Hangar", Game.ir_para_hangar.bind("navegacao"))
	_menu.botao("Encerrar a corrida e voltar ao título" if Game.arcade_ativo else "Voltar ao título", Game.ir_para_titulo)
	_menu.botao("Sair do jogo", get_tree().quit)


func _ciclar_camera_botao(b: Button) -> void:
	_alternar_camera()
	b.text = "Câmera: " + ("Cabine" if _modo_cabine else "Externa")


func _ciclar_nomes_botao(b: Button) -> void:
	_alternar_nomes()
	b.text = "Nomes no mapa: " + str(MODOS_NOMES_MENU[_modo_nomes])


func _ciclar_qualidade_botao(b: Button) -> void:
	Game.ciclar_qualidade()
	b.text = "Qualidade gráfica: " + Game.nome_qualidade()


func _continuar() -> void:
	if _menu:
		_menu.fechar()
		_menu = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _ao_mudar_qualidade() -> void:
	Game.ajustar_ambiente(ambiente)
	sol.shadow_enabled = Game.sombras_ativas()


# -----------------------------------------------------------------------------
#  Pouso: entrada atmosférica
#  A nave se alinha, contorna o planeta por fora e entra na atmosfera num arco
#  rasante (nunca atravessa a superfície). Para dar a escala de um planeta de
#  verdade, nave e câmera "encolhem" junto durante a descida: o planeta cresce
#  até virar horizonte. Plasma de reentrada, tremor, nuvens e o véu da cor do
#  céu daquele planeta, que continua na descida do começo da fase.
# -----------------------------------------------------------------------------
const POUSO_T1 := 2.1    # aproximação até o topo da atmosfera
const POUSO_T2 := 3.0    # descida rasante pela atmosfera
var _hud_raiz: Control
const SHADER_PLASMA := """
shader_type canvas_item;
uniform float forca = 0.0;
uniform vec3 cor : source_color = vec3(1.0, 0.45, 0.12);
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) { v += a * ruido(p); p = p * 2.07 + vec2(3.1, 1.7); a *= 0.5; }
	return v;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	q.x *= 1.78;
	float r = length(q);
	vec2 dir = q / max(r, 0.001);
	// fogo de reentrada: chamas que lambem as bordas do vidro, vindo de fora para dentro
	float chama = fbm(dir * 3.0 + vec2(0.0, 0.0) + vec2(r * 2.5 - TIME * 3.2, TIME * 0.7));
	float borda = smoothstep(0.85 + chama * 0.55, 2.05, r + chama * 0.35);
	// riscos finos de ionização passando pela nave
	float n_ang = atan(q.y, q.x) / 6.2831853 * 140.0;
	float faixa = floor(n_ang);
	float fino = 1.0 - smoothstep(0.0, 0.16, abs(fract(n_ang) - 0.5));
	float vivo = step(0.72, h(vec2(faixa, 7.0)));
	float corre = fract(r * 0.9 - TIME * (1.6 + h(vec2(faixa, 2.0)) * 1.8) + h(vec2(faixa, 3.0)));
	float risco = fino * vivo * smoothstep(0.7, 0.98, corre) * smoothstep(0.55, 1.3, r);
	float tremula = 0.88 + 0.12 * sin(TIME * 41.0 + chama * 9.0);
	float i = (borda * tremula * 0.95 + risco * 0.55) * forca;
	vec3 quente = mix(cor, vec3(1.0, 0.95, 0.85), clamp(borda * 0.7 + risco, 0.0, 1.0));
	COLOR = vec4(quente * 1.3, clamp(i, 0.0, 0.85));
}
"""


func _iniciar_pouso(id: String, fase: String) -> void:
	var d: Dictionary = GameData.PLANETAS[id]
	var c: Vector3 = d["pos"]
	var raio := float(d["raio"])
	var d0 := (nave.position - c).normalized()
	var frente := -nave.basis.z
	var tang := frente - d0 * frente.dot(d0)
	if tang.length() < 0.05:
		tang = nave.basis.x - d0 * nave.basis.x.dot(d0)
	tang = tang.normalized()
	var d_atm := (d0 * cos(deg_to_rad(26.0)) + tang * sin(deg_to_rad(26.0))).normalized()
	var d_fim := (d0 * cos(deg_to_rad(58.0)) + tang * sin(deg_to_rad(58.0))).normalized()
	var r0 := maxf(nave.position.distance_to(c), raio * 1.3)
	var ctrl := c + (d0 + d_atm).normalized() * r0 * 1.04
	var cor: Color = d["visual"]["atmosfera"]
	_pouso = {"id": id, "fase": fase, "c": c, "raio": raio, "p0": nave.position, "ctrl": ctrl,
		"d_atm": d_atm, "d_fim": d_fim, "t": 0.0, "b0": nave.basis, "cor": cor, "sopro": false}
	_auto = false
	_saindo = true
	# planeta com mais polígonos: de perto o horizonte não pode ficar facetado
	var pl: Planeta = _planetas.get(id, null)
	if pl:
		var esf := SphereMesh.new()
		esf.radius = 1.0
		esf.height = 2.0
		esf.radial_segments = 256
		esf.rings = 128
		for mi in [pl.superficie, pl.nuvens, pl.atmosfera]:
			if mi != null:
				(mi as MeshInstance3D).mesh = esf
	# efeitos de tela (abaixo do HUD)
	var camada := CanvasLayer.new()
	camada.layer = 5
	add_child(camada)
	var plasma := ColorRect.new()
	UI.tela_cheia(plasma)
	plasma.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER_PLASMA
	var mp := ShaderMaterial.new()
	mp.shader = sh
	plasma.material = mp
	camada.add_child(plasma)
	var veu := ColorRect.new()
	UI.tela_cheia(veu)
	veu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veu.color = Color(cor.r, cor.g, cor.b, 0.0)
	camada.add_child(veu)
	_pouso["plasma"] = mp
	_pouso["veu"] = veu
	if _hud_raiz:
		_hud_raiz.visible = false
	if _camada_nomes:
		_camada_nomes.visible = false
	var titulo := UI.rotulo("ENTRADA ATMOSFÉRICA  •  %s" % str(d["nome"]).to_upper(), 26, UI.COR_PRIMARIA, 6)
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	titulo.offset_left = -500.0
	titulo.offset_right = 500.0
	titulo.offset_top = -120.0
	titulo.offset_bottom = -80.0
	titulo.modulate.a = 0.0
	camada.add_child(titulo)
	create_tween().tween_property(titulo, "modulate:a", 1.0, 0.6)
	Game.sfx.tocar("warp", -6.0, 0.0)


## Posição da nave na trajetória de pouso no instante t.
func _pos_pouso(t: float) -> Vector3:
	var c: Vector3 = _pouso["c"]
	var raio := float(_pouso["raio"])
	if t <= POUSO_T1:
		var u := _suave_pouso(t / POUSO_T1)
		var p0: Vector3 = _pouso["p0"]
		var ctrl: Vector3 = _pouso["ctrl"]
		var a: Vector3 = c + (_pouso["d_atm"] as Vector3) * raio * 1.13
		return p0.lerp(ctrl, u).lerp(ctrl.lerp(a, u), u)
	var w := clampf((t - POUSO_T1) / POUSO_T2, 0.0, 1.0)
	var dir := (_pouso["d_atm"] as Vector3).slerp(_pouso["d_fim"], w)
	var alt := lerpf(1.13, 1.006, 1.0 - pow(1.0 - w, 2.2))
	return c + dir * raio * alt


func _suave_pouso(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _voo_pouso(delta: float) -> void:
	var t := float(_pouso["t"]) + delta
	_pouso["t"] = t
	var c: Vector3 = _pouso["c"]
	var raio := float(_pouso["raio"])
	var pos := _pos_pouso(t)
	var prox := _pos_pouso(t + 0.03)
	var frente := (prox - pos)
	frente = frente.normalized() if frente.length() > 0.0001 else -nave.basis.z
	var radial := (pos - c).normalized()
	# olha um pouco abaixo da tangente: o horizonte fica logo acima do centro
	# do vidro e o planeta enche a metade de baixo
	var tang := frente - radial * frente.dot(radial)
	var olhar := frente
	if tang.length() > 0.1:
		tang = tang.normalized()
		var lado := tang.cross(radial).normalized()
		var mergulho := acos(clampf(raio / pos.distance_to(c), -1.0, 1.0))
		olhar = tang.rotated(lado, -(mergulho * 0.92))
	var alvo_b := Basis.looking_at(olhar, radial)
	# escala: a nave encolhe com a altitude (o planeta vira horizonte)
	var altitude := pos.distance_to(c) - raio
	var esc := clampf(altitude / (raio * 0.45), 0.012, 1.0)
	var k := _suave_pouso(t / 0.7)
	var b := (_pouso["b0"] as Basis).slerp(alvo_b, k).orthonormalized()
	nave.transform = Transform3D(b.scaled(Vector3.ONE * esc), pos)
	velocidade = VEL_CRUZEIRO
	# câmera sem atraso (a escala muda rápido demais para seguir com folga)
	if _modo_cabine:
		camera.global_transform = Transform3D(b, nave.transform * olhos_cabine)
		camera.near = maxf(0.05 * esc, 0.0006)
	else:
		var alvo := _transform_camera_externa()
		camera.global_transform = Transform3D(alvo.basis.orthonormalized(), alvo.origin)
		camera.near = maxf(0.3 * esc, 0.002)
	camera.fov = lerpf(camera.fov, 82.0, 1.0 - exp(-2.0 * delta))
	# reentrada: plasma e tremor na parte mais densa da atmosfera
	var w := clampf((t - POUSO_T1) / POUSO_T2, 0.0, 1.0)
	var calor := sin(clampf(w * 1.15, 0.0, 1.0) * PI) * (1.0 if w < 0.85 else (1.0 - w) / 0.15)
	(_pouso["plasma"] as ShaderMaterial).set_shader_parameter("forca", clampf(calor, 0.0, 1.0))
	# na cabine o olho não pode sair do canopi: tremor bem menor
	var k_tremor := 0.006 * esc * (2.0 if _modo_cabine else 40.0)
	camera.h_offset = randf_range(-1.0, 1.0) * calor * k_tremor
	camera.v_offset = randf_range(-1.0, 1.0) * calor * k_tremor
	if w > 0.0 and not bool(_pouso["sopro"]):
		_pouso["sopro"] = true
		Game.sfx.tocar("sopro", -2.0, 0.0)
	# véu da atmosfera: o céu do planeta toma conta da tela no fim
	var veu := _pouso["veu"] as ColorRect
	veu.color.a = clampf((w - 0.7) / 0.3, 0.0, 1.0)
	_chamas_pouso(calor)
	if t >= POUSO_T1 + POUSO_T2 and not bool(_pouso.get("fim", false)):
		_pouso["fim"] = true
		var cor: Color = _pouso["cor"]
		Game.entrada_atmosferica = Color(cor.r, cor.g, cor.b, 1.0)
		if Game.aventura_ativa:
			Game.iniciar_exploracao(str(_pouso["fase"]))
		elif Game.arcade_ativo:
			Game.iniciar_arcade(str(_pouso["fase"]))
		else:
			Game.iniciar_fase(str(_pouso["fase"]))


func _chamas_pouso(calor: float) -> void:
	for ch in _chamas:
		var mi := ch as MeshInstance3D
		var f := 0.6 + calor * 0.6 + randf() * 0.2
		mi.scale = Vector3(0.42, 1.6 * f, 0.42)
		mi.position.z = 2.76 + 0.8 * f

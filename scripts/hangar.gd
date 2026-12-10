class_name Hangar
extends Node3D
## =============================================================================
##  HANGAR — escolha do caça (X-1 ou, depois do ataque à Aurora, a X-2
##  Harpia), personalização (pintura, armas, escudo, propulsor, casco e
##  módulos) e fabricação de peças com estelares (✦) e fragmentos.
##
##  Cena montada em código: baia de manutenção de superfície dura (vigas,
##  colunas, piso espelhado, plataforma giratória), janela para o espaço com
##  a frota da TEG e luz de estúdio na nave.
##
##  Controle (joystick primeiro):
##    LB / RB  ou  ◀ ▶ ... troca de aba          ▲ ▼ ...... escolhe
##    A ................... fabrica / equipa       B ........ volta
##    analógico direito ... gira a câmera          LT / RT .. aproxima / afasta
##    Y ................... esconde os painéis (para admirar a nave)
##  Teclado: Q / E ou setas, Enter, Esc, F. Mouse: clique escolhe, clique de novo confirma.
## =============================================================================

## Para onde o botão "voltar" leva: "titulo" ou "navegacao".
static var voltar_para := "titulo"

const ABAS := [
	{"nome": "NAVE", "slots": ["nave"]},
	{"nome": "PINTURA", "slots": ["pintura", "motor_cor"]},
	{"nome": "ARMAS", "slots": ["arma"]},
	{"nome": "ESCUDO", "slots": ["escudo"]},
	{"nome": "MOTOR", "slots": ["motor"]},
	{"nome": "CASCO", "slots": ["casco"]},
	{"nome": "MÓDULOS", "slots": ["modulo"]},
]
const SECOES := {"nave": "CAÇA", "pintura": "PINTURA DO CASCO", "motor_cor": "COR DO PROPULSOR", "arma": "ARMA PRINCIPAL",
	"escudo": "GERADOR DE ESCUDO", "motor": "PROPULSOR", "casco": "BLINDAGEM", "modulo": "MÓDULO AUXILIAR"}

## [rótulo, máximo da barra, formato] — "pct" mostra em porcentagem
const STATS := {
	"poder": ["Poder de fogo (dano/s)", 30.0, "%.1f"],
	"cadencia": ["Cadência (tiros/s)", 14.0, "%.1f"],
	"cobertura": ["Cobertura", 100.0, "%d%%"],
	"perfuracao": ["Perfuração", 100.0, "%d%%"],
	"escudo_max": ["Escudo máximo", 220.0, "%d"],
	"regen_escudo": ["Regeneração do escudo (/s)", 4.0, "%.1f"],
	"reducao_dano": ["Redução de dano", 0.5, "pct"],
	"energia_max": ["Energia de turbo", 200.0, "%d"],
	"regen_energia": ["Recarga de energia (/s)", 50.0, "%d"],
	"vel_lateral_mult": ["Agilidade", 1.4, "pct"],
	"dano_mult": ["Dano das armas", 1.5, "pct"],
	"ima_raio": ["Raio do ímã (m)", 30.0, "%d"],
	"bombas_iniciais": ["Bombas na decolagem", 6.0, "%d"],
	"laser_inicial": ["Nível inicial da arma", 3.0, "%d"],
	"sorte_fragmento": ["Coleta de fragmentos", 2.0, "pct"],
}
const STATS_FIXOS := {
	"nave": ["escudo_max", "reducao_dano", "dano_mult", "vel_lateral_mult"],
	"arma": ["poder", "cadencia", "cobertura", "perfuracao"],
	"escudo": ["escudo_max", "regen_escudo", "reducao_dano"],
	"motor": ["energia_max", "regen_energia", "vel_lateral_mult"],
}

const ALVO_CAM := Vector3(0, 1.75, 0)
const COR_A := Color(0.36, 0.78, 0.3)
const COR_B := Color(0.86, 0.26, 0.22)
const COR_X := Color(0.25, 0.5, 0.95)
const COR_Y := Color(0.95, 0.75, 0.15)

# --- cena 3D ---
var _camera: Camera3D
var _ambiente: Environment
var _mesa: Node3D
var _nave: Node3D
var _nave_perfil := ""   # perfil do modelo na mesa ("x1", "harpia")
var _lbl_sub: Label
var _chamas: Array = []
var _scanner: MeshInstance3D
var _mat_scanner: ShaderMaterial
const ENERGIA_BASE := 1.3
var _luz_flash: OmniLight3D
var _exterior: Node3D
var _fragata: Node3D
var _cacas: Array = []
var _fogos: Array = []
var _cam_yaw := 0.42
var _cam_pitch := 0.2
var _cam_dist := 11.5
var _cam_yaw_alvo := 0.42
var _cam_pitch_alvo := 0.2
var _cam_dist_alvo := 11.5
var _manual_t := 0.0
var _t := 0.0

# --- interface ---
var _ui: Control
var _paineis: Array[Control] = []
var _lbl_estelares: Label
var _faixa_frag: HBoxContainer
var _abas_lbl: Array[Label] = []
var _lista: VBoxContainer
var _rolagem: ScrollContainer
var _entradas: Array = []      # [{"id", "painel", "tag", "amostra", "nome"}]
var _card_slot: Label
var _card_nome: Label
var _card_desc: Label
var _card_amostra: Amostra
var _card_stats: VBoxContainer
var _card_custo: VBoxContainer
var _card_estado: Label
var _card_acao: HBoxContainer
var _card_acao_lbl: Label
var _aviso: Label
var _estilo_normal: StyleBoxFlat
var _estilo_sel: StyleBoxFlat
const TAGS_ESTADO := {"equipado": "EQUIPADO", "possui": "NO HANGAR", "fabricar": "FABRICAR", "insuficiente": "FALTA MATERIAL", "bloqueado": "BLOQUEADO"}
var _aba := 0
var _sel := 0
var _confirmar := ""
var _confirmar_t := 0.0
var _repetir_t := 0.0
var _repetir_dir := 0
var _ui_visivel := true
var _pronto := false
var _saindo := false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_depuracao_inicial()
	_montar_ambiente()
	_construir_hangar()
	_montar_nave()
	_criar_exterior()
	_montar_luzes()
	_montar_interface()
	_mudar_aba(0, false)
	Game.sfx.tocar_ambiente("espaco")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Game.qualidade_mudou.connect(_ao_mudar_qualidade)
	# depuração: --aba=N abre outra aba; --previa=ID pré-visualiza (capturas)
	if Game.args.has("aba"):
		_mudar_aba(int(Game.args["aba"]), false)
	if Game.args.has("previa"):
		_selecionar_id(str(Game.args["previa"]))
	get_tree().create_timer(0.35).timeout.connect(_liberar_entrada)


func _liberar_entrada() -> void:
	_pronto = true


## Argumentos de teste: --concluir=a,b  --estelares=N  --dar_fragmentos=N  --fabricar=id1,id2
func _depuracao_inicial() -> void:
	var a := Game.args
	if a.has("concluir"):
		for f in str(a["concluir"]).split(",", false):
			if not Game.concluido(f):
				(Game.progresso["concluidos"] as Array).append(f)
	if a.has("estelares"):
		Inventario.adicionar_estelares(int(a["estelares"]), false)
	if a.has("dar_fragmentos"):
		var n := maxi(int(a["dar_fragmentos"]), 1)
		for f in Inventario.FRAGMENTOS:
			if not Inventario.eh_reliquia(str(f)):
				Inventario.adicionar_fragmento(str(f), n, false)
	if a.has("fabricar"):
		for id in str(a["fabricar"]).split(",", false):
			var ok := Inventario.fabricar(id)
			if ok:
				Inventario.equipar(id)
			print("[hangar] fabricar %s -> %s" % [id, "ok" if ok else Inventario.estado_item(id)])
	if a.has("concluir") or a.has("estelares") or a.has("dar_fragmentos") or a.has("fabricar"):
		Game.salvar()


# =============================================================================
#  AMBIENTE E LUZ
# =============================================================================
func _montar_ambiente() -> void:
	var mundo := WorldEnvironment.new()
	_ambiente = Environment.new()
	var ceu := Sky.new()
	ceu.sky_material = Shaders.material("ceu_espaco", {
		"cor_nebula_a": Color(0.35, 0.1, 0.5), "cor_nebula_b": Color(0.05, 0.28, 0.6),
		"intensidade_nebula": 0.9, "semente": Vector3(4.0, 1.0, 6.0), "mostrar_sol": 0.0,
	})
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	_ambiente.background_mode = Environment.BG_SKY
	_ambiente.sky = ceu
	_ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_ambiente.ambient_light_color = Color(0.14, 0.16, 0.21)
	_ambiente.ambient_light_energy = 0.6
	_ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	_ambiente.tonemap_mode = Environment.TONE_MAPPER_AGX
	_ambiente.tonemap_exposure = 0.95
	_ambiente.glow_enabled = true
	_ambiente.glow_intensity = 0.55
	_ambiente.glow_bloom = 0.02
	_ambiente.glow_hdr_threshold = 1.35
	_ambiente.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_ambiente.ssao_radius = 1.4
	_ambiente.ssao_intensity = 1.5
	_ambiente.ssr_max_steps = 48
	_ambiente.ssr_fade_in = 0.2
	_ambiente.ssr_fade_out = 2.5
	# sem névoa volumétrica: o hangar precisa rodar leve em qualquer PC
	_ambiente.set_meta("quer_ssr", true)
	mundo.environment = _ambiente
	add_child(mundo)
	Game.ajustar_ambiente(_ambiente)
	_camera = Camera3D.new()
	_camera.fov = 46.0
	_camera.near = 0.1
	_camera.far = 9000.0
	add_child(_camera)
	_camera.make_current()
	_atualizar_camera(1.0)


func _montar_luzes() -> void:
	var sombra := Game.sombras_ativas()
	# luz-chave de estúdio, por cima e pela frente
	_spot(Vector3(5.5, 9.5, 7.0), Color(1.0, 0.95, 0.88), 6.5, 30.0, 26.0, sombra)
	# recortes frio e quente por trás (desenham a silhueta)
	_spot(Vector3(-8.0, 6.0, -9.5), Color(0.45, 0.72, 1.0), 11.0, 24.0, 24.0, false)
	_spot(Vector3(8.5, 4.5, -8.5), Color(1.0, 0.68, 0.42), 9.0, 24.0, 24.0, false)
	# preenchimento geral do teto e brilho da plataforma por baixo
	var teto := OmniLight3D.new()
	teto.position = Vector3(0, 9.6, 1.0)
	teto.light_color = Color(0.78, 0.86, 1.0)
	teto.light_energy = 1.1
	teto.omni_range = 18.0
	teto.light_cull_mask = 1
	add_child(teto)
	# a luz da plataforma também faz o clarão da fabricação (sem luz extra)
	_luz_flash = OmniLight3D.new()
	_luz_flash.position = Vector3(0, 0.7, 0)
	_luz_flash.light_color = Color(0.3, 0.8, 1.0)
	_luz_flash.light_energy = ENERGIA_BASE
	_luz_flash.omni_range = 6.5
	_luz_flash.light_cull_mask = 1
	add_child(_luz_flash)
	# reflexos do hangar no casco e no piso (renderizado uma vez)
	var sonda := ReflectionProbe.new()
	sonda.position = Vector3(0, 4.5, 0)
	sonda.size = Vector3(30, 11, 29)
	sonda.origin_offset = Vector3(0, -2.5, 0)
	sonda.box_projection = true
	sonda.interior = true
	sonda.cull_mask = 1
	sonda.update_mode = ReflectionProbe.UPDATE_ONCE
	sonda.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	sonda.position.z = 1.5
	add_child(sonda)


func _spot(pos: Vector3, cor: Color, energia: float, angulo: float, alcance: float, sombra: bool) -> SpotLight3D:
	var s := SpotLight3D.new()
	add_child(s)
	s.look_at_from_position(pos, ALVO_CAM + Vector3(0, -0.3, 0), Vector3.UP)
	s.light_color = cor
	s.light_energy = energia
	s.spot_angle = angulo
	s.spot_range = alcance
	s.spot_attenuation = 0.7
	s.shadow_enabled = sombra
	s.shadow_blur = 1.5
	s.light_cull_mask = 1
	return s


func _ao_mudar_qualidade() -> void:
	Game.ajustar_ambiente(_ambiente)


# =============================================================================
#  ESTRUTURA DO HANGAR (superfície dura, chanfros nítidos, poucas chamadas
#  de desenho: cada material vira uma malha só)
# =============================================================================
func _mat_casco(cor: Color, params: Dictionary) -> ShaderMaterial:
	var p := {"cor": cor, "cor_ventre": cor.darkened(0.15)}
	p.merge(params, true)
	return Modelos.shader_mat("casco", p)


func _construir_hangar() -> void:
	var estrutura := SurfaceTool.new()
	var escuro := SurfaceTool.new()
	var acento := SurfaceTool.new()
	var luz := SurfaceTool.new()
	var ambar := SurfaceTool.new()
	var ciano := SurfaceTool.new()
	var vidro := SurfaceTool.new()
	var piso := SurfaceTool.new()
	for st: SurfaceTool in [estrutura, escuro, acento, luz, ambar, ciano, vidro, piso]:
		(st as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
	# ---- piso (placas de 3 m, verniz escuro espelhado) ----
	_cx(piso, Vector3(0, -0.25, 1.5), Vector3(31.0, 0.5, 29.5), 0.04)
	# ---- parede do fundo com a janela ----
	_cx(estrutura, Vector3(0, 0.7, -13.3), Vector3(31.0, 1.4, 0.7), 0.08)
	_cx(estrutura, Vector3(0, 10.15, -13.3), Vector3(31.0, 1.9, 0.7), 0.08)
	for s: float in [-1.0, 1.0]:
		_cx(estrutura, Vector3(s * 12.85, 5.4, -13.3), Vector3(4.7, 7.7, 0.7), 0.08)
	# moldura e montantes da janela
	_cx(escuro, Vector3(0, 9.25, -13.0), Vector3(21.6, 0.55, 0.9), 0.08)
	_cx(escuro, Vector3(0, 1.45, -12.85), Vector3(21.6, 0.5, 1.2), 0.08)
	for s: float in [-1.0, 1.0]:
		_cx(escuro, Vector3(s * 10.55, 5.35, -13.0), Vector3(0.55, 8.3, 0.9), 0.08)
		_cx(escuro, Vector3(s * 3.6, 5.35, -13.1), Vector3(0.36, 7.8, 0.6), 0.05)
		# mãos-francesas diagonais nos cantos de cima
		var d := Basis(Vector3(0, 0, 1), s * deg_to_rad(45.0))
		Saque.caixa(escuro, Vector3(0.3, 2.0, 0.5), 0.04, Transform3D(d, Vector3(s * 9.75, 8.45, -12.95)))
	_cx(escuro, Vector3(0, 6.3, -13.1), Vector3(21.0, 0.3, 0.5), 0.05)
	for x: float in [-7.05, 0.0, 7.05]:
		for y: float in [3.85, 7.75]:
			_cx(vidro, Vector3(x, y, -13.38), Vector3(6.6, 3.7 if y < 5.0 else 2.8, 0.04), 0.01)
	_cx(luz, Vector3(0, 1.72, -12.27), Vector3(20.6, 0.05, 0.06), 0.015)
	# ---- paredes laterais: placa de fundo, colunas, painéis e calhas ----
	for s: float in [-1.0, 1.0]:
		_cx(escuro, Vector3(s * 15.25, 5.5, 1.5), Vector3(0.5, 11.0, 29.5), 0.05)
		for z: float in [-10.0, -5.5, -1.0, 3.5, 8.0, 12.5]:
			_cx(estrutura, Vector3(s * 14.55, 5.5, z), Vector3(1.0, 11.0, 0.9), 0.1)
			_cx(escuro, Vector3(s * 14.0, 5.5, z), Vector3(0.18, 10.6, 0.5), 0.04)
			_cx(luz, Vector3(s * 13.9, 5.2, z), Vector3(0.06, 7.5, 0.14), 0.02)
			_cx(acento, Vector3(s * 14.03, 0.6, z), Vector3(0.12, 1.0, 0.95), 0.03)
		for z: float in [-7.75, -3.25, 1.25, 5.75, 10.25]:
			_cx(estrutura, Vector3(s * 14.8, 2.1, z), Vector3(0.4, 3.4, 3.7), 0.08)
			_cx(escuro, Vector3(s * 14.62, 2.1, z), Vector3(0.1, 2.6, 2.9), 0.03)
			_cx(estrutura, Vector3(s * 14.85, 6.4, z), Vector3(0.3, 4.0, 3.7), 0.08)
		# calhas de cabos
		_cx(estrutura, Vector3(s * 14.25, 8.6, 1.5), Vector3(0.6, 0.45, 29.0), 0.06)
		_cx(escuro, Vector3(s * 14.3, 4.35, 1.5), Vector3(0.35, 0.25, 29.0), 0.05)
	# ---- teto: laje, vigas principais com faixas de luz e vigas secundárias ----
	_cx(escuro, Vector3(0, 11.25, 1.5), Vector3(31.0, 0.5, 29.5), 0.05)
	for z: float in [-10.0, -5.5, -1.0, 3.5, 8.0, 12.5]:
		_cx(estrutura, Vector3(0, 10.5, z), Vector3(29.0, 1.0, 0.65), 0.08)
		_cx(escuro, Vector3(0, 9.97, z), Vector3(26.0, 0.12, 0.4), 0.03)
		_cx(luz, Vector3(0, 9.9, z), Vector3(25.0, 0.05, 0.22), 0.015)
	for x: float in [-10.0, -5.0, 5.0, 10.0]:
		_cx(escuro, Vector3(x, 10.75, 1.5), Vector3(0.45, 0.5, 28.0), 0.05)
	# ---- parede da frente (atrás da câmera; aparece nos reflexos) ----
	_cx(escuro, Vector3(0, 5.5, 16.4), Vector3(31.0, 11.0, 0.5), 0.05)
	for x: float in [-9.0, -3.0, 3.0, 9.0]:
		_cx(luz, Vector3(x, 7.5, 16.1), Vector3(3.6, 0.12, 0.06), 0.02)
	# ---- plataforma octogonal e faixas de advertência ----
	var g8 := deg_to_rad(22.5)
	Saque.torno(escuro, PackedVector2Array([Vector2(0, 0.34), Vector2(4.75, 0.34), Vector2(4.9, 0.27)]), 8, Transform3D.IDENTITY, [], g8)
	Saque.torno(acento, PackedVector2Array([Vector2(4.9, 0.27), Vector2(5.35, 0.27), Vector2(5.5, 0.2)]), 8, Transform3D.IDENTITY, [], g8)
	Saque.torno(escuro, PackedVector2Array([Vector2(5.5, 0.2), Vector2(5.5, 0.05), Vector2(5.62, 0.0)]), 8, Transform3D.IDENTITY, [], g8)
	var apotema := 5.5 * cos(g8)
	for k in 8:
		var a := g8 + TAU * k / 8.0 + PI / 8.0
		var dir := Vector3(cos(a), 0, sin(a))
		var b := Basis(dir.cross(Vector3.UP).normalized(), Vector3.UP, dir)
		for off: float in [-1.3, 0.0, 1.3]:
			var p := dir * (apotema + 0.005) + b.x * off + Vector3(0, 0.12, 0)
			Saque.caixa(ciano, Vector3(0.9, 0.05, 0.04), 0.012, Transform3D(b, p))
	# anel tracejado âmbar no piso e linhas-guia até a janela
	for k in 28:
		var a := TAU * k / 28.0
		var dir := Vector3(cos(a), 0, sin(a))
		Saque.caixa(ambar, Vector3(0.9, 0.02, 0.14), 0.01, Transform3D(Basis(dir.cross(Vector3.UP).normalized(), Vector3.UP, dir), dir * 7.0 + Vector3(0, 0.006, 0)))
	for s: float in [-1.0, 1.0]:
		var z := -7.0
		while z > -12.4:
			_cx(ambar, Vector3(s * 2.3, 0.006, z), Vector3(0.14, 0.02, 0.8), 0.01)
			z -= 1.3
		var z2 := 7.6
		while z2 < 15.5:
			_cx(ambar, Vector3(s * 2.3, 0.006, z2), Vector3(0.14, 0.02, 0.8), 0.01)
			z2 += 1.3
	# ---- braços de manutenção pendurados no teto ----
	for s: float in [-1.0, 1.0]:
		var x := s * 6.2
		_cx(estrutura, Vector3(x, 9.85, -1.0), Vector3(1.6, 0.35, 1.2), 0.06)
		_cx(escuro, Vector3(x, 8.5, -1.0), Vector3(0.55, 2.4, 0.55), 0.06)
		_cx(estrutura, Vector3(x, 6.75, -1.0), Vector3(0.42, 1.4, 0.42), 0.05)
		Saque.torno(escuro, PackedVector2Array([Vector2(0, 6.2), Vector2(0.38, 6.2), Vector2(0.45, 6.1), Vector2(0.45, 5.85), Vector2(0.38, 5.75), Vector2(0, 5.75)]), 8, Transform3D(Basis.IDENTITY, Vector3(x, 0, -1.0)))
		var ante := Basis(Vector3(0, 0, 1), s * deg_to_rad(-38.0))
		var junta := Vector3(x, 5.95, -1.0)
		var ponta := junta + ante * Vector3(0, -3.0, 0)
		Saque.caixa(estrutura, Vector3(0.36, 3.0, 0.36), 0.05, Transform3D(ante, junta + ante * Vector3(0, -1.5, 0)))
		Saque.caixa(escuro, Vector3(0.5, 0.6, 0.5), 0.05, Transform3D(ante, ponta + ante * Vector3(0, -0.2, 0)))
		Saque.caixa(acento, Vector3(0.52, 0.12, 0.52), 0.03, Transform3D(ante, ponta + ante * Vector3(0, 0.05, 0)))
		Saque.caixa(ciano, Vector3(0.14, 0.08, 0.14), 0.02, Transform3D(ante, ponta + ante * Vector3(0, -0.53, 0)))
	# ---- caixotes de peças e carrinho de ferramentas ----
	for c in [[Vector3(-11.2, 0.6, 5.5), 0.2], [Vector3(-11.4, 1.8, 5.6), 0.35], [Vector3(-9.9, 0.6, 6.2), -0.15],
			[Vector3(11.0, 0.6, -8.5), 0.1], [Vector3(11.3, 0.6, -6.9), -0.25], [Vector3(11.1, 1.8, -7.7), 0.05]]:
		var pos: Vector3 = c[0]
		var gy: float = c[1]
		var bb := Basis(Vector3.UP, gy)
		Saque.caixa(estrutura, Vector3(1.3, 1.2, 1.3), 0.08, Transform3D(bb, pos))
		Saque.caixa(escuro, Vector3(1.36, 0.16, 1.36), 0.04, Transform3D(bb, pos + Vector3(0, 0.32, 0)))
		Saque.caixa(acento, Vector3(1.34, 0.08, 1.34), 0.02, Transform3D(bb, pos + Vector3(0, -0.42, 0)))
	var carrinho := Transform3D(Basis(Vector3.UP, 0.5), Vector3(8.6, 0, 6.0))
	Saque.caixa(acento, Vector3(1.8, 0.9, 0.9), 0.06, carrinho * Transform3D(Basis.IDENTITY, Vector3(0, 0.75, 0)))
	Saque.caixa(escuro, Vector3(1.9, 0.08, 1.0), 0.02, carrinho * Transform3D(Basis.IDENTITY, Vector3(0, 1.24, 0)))
	for gx: float in [-0.7, 0.7]:
		for gz: float in [-0.32, 0.32]:
			Saque.caixa(escuro, Vector3(0.14, 0.3, 0.14), 0.02, carrinho * Transform3D(Basis.IDENTITY, Vector3(gx, 0.15, gz)))
	for k in 3:
		Saque.caixa(escuro, Vector3(1.6, 0.04, 0.02), 0.008, carrinho * Transform3D(Basis.IDENTITY, Vector3(0, 0.55 + k * 0.2, 0.46)))
	# ---- malhas finais (uma por material) ----
	var m_estr := _mat_casco(Color(0.3, 0.32, 0.35), {"metal": 0.5, "rugos": 0.46, "desgaste": 0.7, "sujeira": 0.6, "paineis": 0.55, "escala_painel": 0.6, "variacao": 0.06})
	var m_esc := _mat_casco(Color(0.075, 0.08, 0.09), {"cor_metal": Color(0.45, 0.46, 0.48), "metal": 0.6, "rugos": 0.42, "desgaste": 0.6, "sujeira": 0.4, "paineis": 0.4, "escala_painel": 0.8})
	var m_ac := _mat_casco(Color(0.95, 0.6, 0.07), {"metal": 0.3, "rugos": 0.42, "desgaste": 1.1, "sujeira": 0.5, "paineis": 0.0})
	var m_piso := _mat_casco(Color(0.05, 0.055, 0.06), {"cor_ventre": Color(0.05, 0.055, 0.06), "metal": 0.75, "rugos": 0.13, "desgaste": 0.0, "sujeira": 0.25,
			"paineis": 0.95, "escala_painel": 0.34, "variacao": 0.14})
	var m_vidro := StandardMaterial3D.new()
	m_vidro.albedo_color = Color(0.25, 0.35, 0.45, 0.07)
	m_vidro.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_vidro.roughness = 0.04
	m_vidro.metallic = 0.6
	m_vidro.cull_mode = BaseMaterial3D.CULL_DISABLED
	_instanciar(estrutura, m_estr, true)
	_instanciar(escuro, m_esc, true)
	_instanciar(acento, m_ac, true)
	_instanciar(piso, m_piso, false)
	_instanciar(luz, Modelos.brilho(Color(0.85, 0.92, 1.0), 4.5), false)
	_instanciar(ambar, Modelos.brilho(Color(1.0, 0.58, 0.14), 2.2), false)
	_instanciar(ciano, Modelos.brilho(Color(0.3, 0.85, 1.0), 4.0), false)
	_instanciar(vidro, m_vidro, false)
	# letreiro pintado no piso
	var baia := Label3D.new()
	baia.text = "BAIA 07"
	baia.font = UI.fonte_titulo()
	baia.font_size = 160
	baia.pixel_size = 0.006
	baia.outline_size = 0
	baia.modulate = Color(1.0, 0.62, 0.18, 0.5)
	baia.rotation_degrees = Vector3(-90, 0, 0)
	baia.position = Vector3(0, 0.012, 10.0)
	baia.shaded = false
	baia.double_sided = false
	add_child(baia)
	_montar_mesa(g8)


func _cx(st: SurfaceTool, centro: Vector3, tam: Vector3, ch: float = 0.06, giro_y: float = 0.0) -> void:
	Saque.caixa(st, tam, ch, Transform3D(Basis(Vector3.UP, giro_y), centro))


func _instanciar(st: SurfaceTool, mat: Material, sombra: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Mesa giratória com coluna e berço (gira junto com a nave).
func _montar_mesa(_g8: float) -> void:
	_mesa = Node3D.new()
	_mesa.name = "Mesa"
	add_child(_mesa)
	var corpo := SurfaceTool.new()
	var luzes := SurfaceTool.new()
	var detalhe := SurfaceTool.new()
	for st: SurfaceTool in [corpo, luzes, detalhe]:
		(st as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
	Saque.torno(corpo, PackedVector2Array([Vector2(0, 0.48), Vector2(3.55, 0.48), Vector2(3.65, 0.44), Vector2(4.15, 0.44),
		Vector2(4.25, 0.37), Vector2(4.25, 0.34)]), 24)
	# coluna hexagonal e berço
	Saque.torno(detalhe, PackedVector2Array([Vector2(0, 1.0), Vector2(0.34, 1.0), Vector2(0.42, 0.93), Vector2(0.42, 0.72),
		Vector2(0.6, 0.6), Vector2(0.66, 0.48)]), 8, Transform3D.IDENTITY, [], PI / 8.0)
	Saque.caixa(detalhe, Vector3(0.55, 0.16, 2.8), 0.04, Transform3D(Basis.IDENTITY, Vector3(0, 1.06, 0.2)))
	for z: float in [-0.75, 1.0]:
		Saque.caixa(detalhe, Vector3(1.5, 0.12, 0.42), 0.035, Transform3D(Basis.IDENTITY, Vector3(0, 1.13, z)))
	# travas em volta da mesa e luzes radiais
	for k in 12:
		var a := TAU * k / 12.0
		var dir := Vector3(cos(a), 0, sin(a))
		var b := Basis(dir.cross(Vector3.UP).normalized(), Vector3.UP, dir)
		Saque.caixa(luzes, Vector3(0.06, 0.02, 0.36), 0.008, Transform3D(b, dir * 3.9 + Vector3(0, 0.445, 0)))
		if k % 3 == 0:
			Saque.caixa(detalhe, Vector3(0.5, 0.14, 0.4), 0.03, Transform3D(b, dir * 2.9 + Vector3(0, 0.55, 0)))
	var m_mesa := _mat_casco(Color(0.2, 0.21, 0.23), {"metal": 0.65, "rugos": 0.3, "desgaste": 0.4, "sujeira": 0.3, "paineis": 0.6, "escala_painel": 1.1, "variacao": 0.05})
	var m_det := _mat_casco(Color(0.42, 0.44, 0.47), {"cor_metal": Color(0.8, 0.8, 0.82), "metal": 0.75, "rugos": 0.3, "desgaste": 0.8, "sujeira": 0.4, "paineis": 0.0})
	for par in [[corpo, m_mesa, true], [detalhe, m_det, true], [luzes, Modelos.brilho(Color(0.3, 0.85, 1.0), 3.5), false]]:
		var st: SurfaceTool = par[0]
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = par[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if par[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesa.add_child(mi)
	# varredura de fabricação (grade de laser que desce pela nave)
	_mat_scanner = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_SCANNER
	_mat_scanner.shader = sh
	_mat_scanner.set_shader_parameter("intensidade", 0.0)
	_scanner = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(9.0, 9.0)
	_scanner.mesh = pm
	_scanner.material_override = _mat_scanner
	_scanner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scanner.visible = false
	add_child(_scanner)


const SHADER_SCANNER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 cor : source_color = vec3(0.35, 0.9, 1.0);
uniform float intensidade = 0.0;
void fragment() {
	vec2 c = UV - 0.5;
	float r = length(c) * 2.0;
	float borda = 1.0 - smoothstep(0.55, 1.0, r);
	vec2 g = abs(fract(UV * 30.0) - 0.5);
	float grade = 1.0 - smoothstep(0.0, 0.06, min(g.x, g.y));
	ALBEDO = cor * (0.12 + grade * 1.2) * borda * intensidade;
}
"""


# =============================================================================
#  A NAVE
# =============================================================================
func _montar_nave(perfil: String = "") -> void:
	if perfil == "":
		perfil = Cabine.id_nave()
	if is_instance_valid(_nave):
		_nave.queue_free()
	_nave_perfil = perfil
	_nave = Modelos.nave_jogador(perfil)
	_mesa.add_child(_nave)
	# caça maior, câmera um pouco mais longe (na proporção da câmera externa)
	var cam: Vector2 = Cabine.PERFIS.get(perfil, Cabine.PERFIS["x1"]).get("camera", Vector2(1.7, 7.4))
	_cam_dist_alvo = clampf(11.5 * cam.y / 7.4, 7.5, 15.0)
	_chamas = _nave.get_meta("chamas", [])
	Inventario.pintar(_nave)
	# apoia o ventre da nave no berço, seja qual for o modelo
	var caixa := _aabb(_nave, _nave.global_transform.affine_inverse())
	_nave.position = Vector3(0, 1.2 - float(_nave.get_meta("ventre_y", caixa.position.y)), -0.1)
	_nave.rotation.y = 0.0
	if _lbl_sub == null:
		_mesa.rotation.y = deg_to_rad(205.0)


## Troca o caça na mesa (prévia da aba NAVE ou depois de equipar).
func _trocar_modelo(perfil: String) -> void:
	if perfil == _nave_perfil:
		return
	_montar_nave(perfil)


func _atualizar_subtitulo() -> void:
	if _lbl_sub == null:
		return
	var perfil := Cabine.id_nave()
	var nome := str(Cabine.PERFIS.get(perfil, Cabine.PERFIS["x1"])["nome"])
	_lbl_sub.text = "CAÇA %s  •  BAIA DE MANUTENÇÃO 07  •  TEN. %s" % [nome.to_upper(), Game.nome_piloto().to_upper()]


func _aabb(no: Node, base: Transform3D) -> AABB:
	var total := AABB()
	var primeiro := true
	for c in no.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null and not _chamas.has(c):
			var mi := c as MeshInstance3D
			var a := (base * mi.global_transform) * mi.mesh.get_aabb()
			total = a if primeiro else total.merge(a)
			primeiro = false
		if c is Node3D and not _chamas.has(c):
			var sub := _aabb(c, base)
			if sub.size != Vector3.ZERO:
				total = sub if primeiro else total.merge(sub)
				primeiro = false
	return total


# =============================================================================
#  VISTA PELA JANELA (camada 2: luz própria, fora da sonda de reflexo)
# =============================================================================
func _criar_exterior() -> void:
	_exterior = Node3D.new()
	_exterior.name = "Exterior"
	add_child(_exterior)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-15, -62, 0)
	sol.light_color = Color(1.0, 0.94, 0.85)
	sol.light_energy = 1.5
	sol.light_cull_mask = 2
	sol.shadow_enabled = false
	_exterior.add_child(sol)
	var depois := bool(Game.progresso.get("ataque_visto", false))
	var p := Planeta.new()
	p.id = "ferrum" if depois else "neridia"
	p.raio = 380.0
	p.segmentos = 112
	p.velocidade_rotacao = 0.006
	# enquadrado na janela a partir do ponto de vista inicial da câmera
	p.position = _ponto_na_tela(Vector2(0.63, 0.27), 2800.0)
	_exterior.add_child(p)
	p.definir_sol(sol.global_transform.basis.z)
	_fragata = Modelos.do_modulo("criar", "teg_fragata") as Node3D
	if _fragata:
		_fragata.position = _ponto_na_tela(Vector2(0.45, 0.17), 480.0)
		_fragata.rotation_degrees = Vector3(4, 62, -3)
		_exterior.add_child(_fragata)
	for i in 2:
		var c := Modelos.do_modulo("criar", "teg_caca") as Node3D
		if c:
			_exterior.add_child(c)
			_cacas.append(c)
	if depois:
		var est := Modelos.do_modulo("criar", "estacao_aurora_danificada") as Node3D
		if est:
			est.position = Vector3(-420, 80, -1500)
			est.rotation_degrees = Vector3(12, 30, 8)
			_exterior.add_child(est)
			_fogos = est.get_meta("fogos", [])
	_na_camada_exterior(_exterior)


## Ponto do mundo sob uma posição normalizada da tela, à distância dada da câmera inicial.
func _ponto_na_tela(n: Vector2, distancia: float) -> Vector3:
	var tam := get_viewport().get_visible_rect().size
	return _camera.project_position(n * tam, distancia)


func _na_camada_exterior(no: Node) -> void:
	for c in no.get_children():
		if c is VisualInstance3D:
			(c as VisualInstance3D).layers = 2
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_na_camada_exterior(c)


# =============================================================================
#  INTERFACE
# =============================================================================
func _montar_interface() -> void:
	var camada := CanvasLayer.new()
	camada.layer = 10
	add_child(camada)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.theme = UI.tema()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camada.add_child(_ui)
	_estilo_normal = UI.lamina(Color(0.02, 0.045, 0.09, 0.78), Color(0.3, 0.6, 0.95, 0.28), 1, 3)
	_estilo_sel = UI.lamina(Color(0.08, 0.17, 0.3, 0.94), UI.COR_DESTAQUE, 1, 8, UI.COR_DESTAQUE)
	# degradês nas bordas para os painéis lerem bem sobre a cena
	for lado: int in [0, 1]:
		var g := TextureRect.new()
		var grad := Gradient.new()
		grad.set_color(0, Color(0, 0.01, 0.03, 0.82))
		grad.set_color(1, Color(0, 0.01, 0.03, 0.0))
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill_from = Vector2(0.0 if lado == 0 else 1.0, 0.5)
		tex.fill_to = Vector2(1.0 if lado == 0 else 0.0, 0.5)
		g.texture = tex
		g.stretch_mode = TextureRect.STRETCH_SCALE
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if lado == 0:
			g.set_anchors_preset(Control.PRESET_LEFT_WIDE)
			g.offset_right = 620
		else:
			g.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
			g.offset_left = -640
		_ui.add_child(g)
		_paineis.append(g)
	# ---- título ----
	var topo := VBoxContainer.new()
	topo.position = Vector2(48, 26)
	topo.add_theme_constant_override("separation", 2)
	topo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(topo)
	var lugar := "NAVE ESPERANÇA" if bool(Game.progresso.get("ataque_visto", false)) else "ESTAÇÃO AURORA"
	topo.add_child(UI.rotulo("HANGAR — " + lugar, 42, Color.WHITE, 8))
	_lbl_sub = UI.rotulo("", 18, UI.COR_APAGADA, 3)
	topo.add_child(_lbl_sub)
	_atualizar_subtitulo()
	_paineis.append(topo)
	# ---- estelares e porão de fragmentos ----
	var dir := VBoxContainer.new()
	dir.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	dir.position = Vector2(-760, 26)
	dir.custom_minimum_size = Vector2(712, 0)
	dir.add_theme_constant_override("separation", 6)
	dir.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(dir)
	var linha_est := HBoxContainer.new()
	linha_est.alignment = BoxContainer.ALIGNMENT_END
	linha_est.add_theme_constant_override("separation", 10)
	dir.add_child(linha_est)
	linha_est.add_child(Inventario.Icone.new("estelar", 34.0))
	_lbl_estelares = UI.rotulo_mono("", 34, Color(1.0, 0.86, 0.5))
	linha_est.add_child(_lbl_estelares)
	_faixa_frag = HBoxContainer.new()
	_faixa_frag.alignment = BoxContainer.ALIGNMENT_END
	_faixa_frag.add_theme_constant_override("separation", 14)
	dir.add_child(_faixa_frag)
	_paineis.append(dir)
	# ---- abas ----
	var abas := HBoxContainer.new()
	abas.position = Vector2(48, 126)
	abas.add_theme_constant_override("separation", 18)
	_ui.add_child(abas)
	abas.add_child(_selo("LB", Color(0.32, 0.36, 0.42)))
	for i in ABAS.size():
		var l := UI.rotulo(str(ABAS[i]["nome"]), 21, UI.COR_APAGADA, 3)
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.gui_input.connect(_ao_clicar_aba.bind(i))
		abas.add_child(l)
		_abas_lbl.append(l)
	abas.add_child(_selo("RB", Color(0.32, 0.36, 0.42)))
	_paineis.append(abas)
	# ---- lista ----
	var painel_lista := PanelContainer.new()
	painel_lista.position = Vector2(48, 176)
	painel_lista.custom_minimum_size = Vector2(470, 590)
	painel_lista.size = Vector2(470, 590)
	painel_lista.add_theme_stylebox_override("panel", UI.caixa(Color(0.01, 0.025, 0.06, 0.55), Color(0.3, 0.6, 1.0, 0.22), 1, 4))
	_ui.add_child(painel_lista)
	_rolagem = ScrollContainer.new()
	_rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rolagem.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_rolagem.custom_minimum_size = Vector2(440, 560)
	painel_lista.add_child(_rolagem)
	_lista = VBoxContainer.new()
	_lista.add_theme_constant_override("separation", 6)
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rolagem.add_child(_lista)
	_paineis.append(painel_lista)
	# ---- cartão do item ----
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	card.position = Vector2(-528, 176)
	card.custom_minimum_size = Vector2(480, 590)
	card.add_theme_stylebox_override("panel", UI.caixa(Color(0.012, 0.03, 0.07, 0.84), Color(0.3, 0.7, 1.0, 0.35), 1, 4))
	_ui.add_child(card)
	var m := MarginContainer.new()
	for l: String in ["left", "right"]:
		m.add_theme_constant_override("margin_" + l, 14)
	for l: String in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + l, 8)
	card.add_child(m)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	m.add_child(cv)
	_card_slot = UI.rotulo("", 16, UI.COR_PRIMARIA, 3)
	cv.add_child(_card_slot)
	_card_nome = UI.rotulo("", 34, Color.WHITE, 5)
	_card_nome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_nome.custom_minimum_size = Vector2(440, 0)
	cv.add_child(_card_nome)
	_card_amostra = Amostra.new()
	_card_amostra.custom_minimum_size = Vector2(440, 34)
	cv.add_child(_card_amostra)
	_card_desc = UI.rotulo("", 19, UI.COR_TEXTO, 3)
	_card_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_desc.custom_minimum_size = Vector2(440, 0)
	cv.add_child(_card_desc)
	cv.add_child(_separador())
	_card_stats = VBoxContainer.new()
	_card_stats.add_theme_constant_override("separation", 4)
	cv.add_child(_card_stats)
	cv.add_child(_separador())
	_card_custo = VBoxContainer.new()
	_card_custo.add_theme_constant_override("separation", 4)
	cv.add_child(_card_custo)
	var esp := Control.new()
	esp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(esp)
	_card_estado = UI.rotulo("", 26, UI.COR_DESTAQUE, 5)
	cv.add_child(_card_estado)
	_card_acao = HBoxContainer.new()
	_card_acao.add_theme_constant_override("separation", 10)
	cv.add_child(_card_acao)
	_card_acao.add_child(_selo("A", COR_A))
	_card_acao_lbl = UI.rotulo("", 20, UI.COR_TEXTO, 3)
	_card_acao.add_child(_card_acao_lbl)
	_paineis.append(card)
	# ---- dicas de controle e aviso ----
	var dicas := HBoxContainer.new()
	dicas.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dicas.position = Vector2(-560, -56)
	dicas.custom_minimum_size = Vector2(1120, 0)
	dicas.alignment = BoxContainer.ALIGNMENT_CENTER
	dicas.add_theme_constant_override("separation", 10)
	dicas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(dicas)
	for par in [["LB", "RB", "Aba"], ["▲▼", "", "Escolher"], ["A", "", "Fabricar / equipar"], ["B", "", "Voltar"], ["RS", "", "Girar câmera"], ["Y", "", "Ocultar painéis"]]:
		var cor := Color(0.32, 0.36, 0.42)
		match str(par[0]):
			"A":
				cor = COR_A
			"B":
				cor = COR_B
			"Y":
				cor = COR_Y
		dicas.add_child(_selo(str(par[0]), cor))
		if str(par[1]) != "":
			dicas.add_child(_selo(str(par[1]), cor))
		var l := UI.rotulo(str(par[2]), 17, UI.COR_APAGADA, 3)
		dicas.add_child(l)
		var sep := Control.new()
		sep.custom_minimum_size = Vector2(14, 0)
		dicas.add_child(sep)
	_paineis.append(dicas)
	_aviso = UI.rotulo("", 30, UI.COR_SUCESSO, 6)
	_aviso.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_aviso.position = Vector2(-400, -150)
	_aviso.custom_minimum_size = Vector2(800, 0)
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.modulate.a = 0.0
	_ui.add_child(_aviso)
	_atualizar_topo()


## Selo de botão do controle (A, B, LB...).
func _selo(texto: String, cor: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = cor.darkened(0.25)
	s.border_color = cor.lightened(0.3)
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	s.content_margin_left = 9
	s.content_margin_right = 9
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	s.anti_aliasing = true
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UI.rotulo(texto, 16, Color.WHITE, 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


func _separador() -> Control:
	var c := ColorRect.new()
	c.color = Color(0.35, 0.65, 1.0, 0.25)
	c.custom_minimum_size = Vector2(0, 1)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _atualizar_topo() -> void:
	_lbl_estelares.text = Inventario.formatar(Inventario.estelares()) + " ✦"
	for c in _faixa_frag.get_children():
		c.queue_free()
	var frag := Inventario.todos_fragmentos()
	var reliquias := 0
	var algum := false
	for id in frag:
		if Inventario.eh_reliquia(str(id)):
			reliquias += 1
			continue
		algum = true
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 3)
		h.add_child(Inventario.Icone.new(str(id), 24.0))
		h.add_child(UI.rotulo_mono(str(frag[id]), 20, Inventario.cor_fragmento(str(id)).lerp(Color.WHITE, 0.35)))
		h.tooltip_text = Inventario.nome_fragmento(str(id))
		_faixa_frag.add_child(h)
	if reliquias > 0:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 3)
		h.add_child(Inventario.Icone.new("rel_neridia", 24.0))
		h.add_child(UI.rotulo("RELÍQUIAS %d" % reliquias, 17, Color(1.0, 0.82, 0.45), 3))
		_faixa_frag.add_child(h)
	if not algum and reliquias == 0:
		_faixa_frag.add_child(UI.rotulo("Porão vazio — abata inimigos nas fases para coletar fragmentos.", 17, UI.COR_APAGADA, 3))


# -----------------------------------------------------------------------------
#  Abas e lista
# -----------------------------------------------------------------------------
func _mudar_aba(i: int, som: bool = true) -> void:
	_aba = posmod(i, ABAS.size())
	_confirmar = ""
	for k in _abas_lbl.size():
		var l := _abas_lbl[k]
		l.label_settings.font_color = UI.COR_DESTAQUE if k == _aba else UI.COR_APAGADA
		l.label_settings.font_size = int((24 if k == _aba else 21) * 1.08)
	for c in _lista.get_children():
		_lista.remove_child(c)
		c.queue_free()
	_entradas.clear()
	var sel_inicial := -1
	for slot in ABAS[_aba]["slots"]:
		var cab := UI.rotulo(str(SECOES[slot]), 16, UI.COR_PRIMARIA, 3)
		_lista.add_child(cab)
		for id in Inventario.itens_do_slot(str(slot)):
			var e := _criar_entrada(str(id))
			_entradas.append(e)
			if sel_inicial < 0 and Inventario.esta_equipado(str(id)):
				sel_inicial = _entradas.size() - 1
		# módulo vazio também pode ficar marcado como "nenhum"
	_sel = maxi(sel_inicial, 0)
	_atualizar_lista()
	_mostrar_selecao()
	if som:
		Game.sfx.tocar("menu", -10.0, 0.0)


func _criar_entrada(id: String) -> Dictionary:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _estilo_normal)
	p.custom_minimum_size = Vector2(420, 48)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var a := Amostra.new()
	a.custom_minimum_size = Vector2(30, 30)
	a.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(a)
	var n := UI.rotulo(Inventario.nome(id), 21, UI.COR_TEXTO, 3)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	h.add_child(n)
	var tag := UI.rotulo("", 15, UI.COR_APAGADA, 3)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(tag)
	_lista.add_child(p)
	var e := {"id": id, "painel": p, "tag": tag, "amostra": a, "nome": n}
	p.gui_input.connect(_ao_clicar_entrada.bind(e))
	return e


func _atualizar_lista() -> void:
	for i in _entradas.size():
		var e: Dictionary = _entradas[i]
		var id := str(e["id"])
		var estado := Inventario.estado_item(id)
		var tag: Label = e["tag"]
		tag.text = str(TAGS_ESTADO[estado])
		tag.label_settings.font_color = _cor_estado(estado)
		(e["nome"] as Label).label_settings.font_color = UI.COR_TEXTO if estado != "bloqueado" else UI.COR_APAGADA
		(e["amostra"] as Amostra).definir(id, estado)
		(e["painel"] as PanelContainer).add_theme_stylebox_override("panel", _estilo_sel if i == _sel else _estilo_normal)


func _cor_estado(estado: String) -> Color:
	match estado:
		"equipado": return UI.COR_SUCESSO
		"possui": return UI.COR_PRIMARIA
		"fabricar": return UI.COR_DESTAQUE
		"bloqueado": return Color(0.85, 0.35, 0.3)
	return UI.COR_APAGADA


func _mover(passo: int) -> void:
	if _entradas.is_empty():
		return
	var antes := _sel
	_sel = clampi(_sel + passo, 0, _entradas.size() - 1)
	if _sel != antes:
		_confirmar = ""
		_atualizar_lista()
		_mostrar_selecao()
		Game.sfx.tocar("menu", -14.0, 0.0)


func _selecionar_id(id: String) -> void:
	for i in _entradas.size():
		if str(_entradas[i]["id"]) == id:
			_sel = i
			_atualizar_lista()
			_mostrar_selecao()
			return


func _garantir_visivel(alvo: Variant) -> void:
	if not is_instance_valid(alvo):
		return
	var c := alvo as Control
	if c != null and _rolagem.is_ancestor_of(c):
		_rolagem.ensure_control_visible(c)


func _id_sel() -> String:
	if _entradas.is_empty():
		return ""
	return str(_entradas[_sel]["id"])


func _mostrar_selecao() -> void:
	var id := _id_sel()
	if id == "":
		return
	var painel: Control = _entradas[_sel]["painel"]
	_garantir_visivel.call_deferred(painel)
	var slot := Inventario.slot_de(id)
	var estado := Inventario.estado_item(id)
	# prévia ao vivo no modelo (na aba NAVE, o próprio caça escolhido)
	var perfil := Cabine.id_nave()
	if slot == "nave":
		perfil = str(Inventario.ITENS[id].get("perfil", "x1"))
	_trocar_modelo(perfil)
	match slot:
		"pintura":
			Inventario.pintar(_nave, id, Inventario.equipado("motor_cor"))
		"motor_cor":
			Inventario.pintar(_nave, Inventario.equipado("pintura"), id)
		_:
			Inventario.pintar(_nave)
	_card_slot.text = str(SECOES.get(slot, "")) + ("  —  ITEM INICIAL" if Inventario.inicial(id) else "")
	_card_nome.text = Inventario.nome(id).to_upper()
	_card_desc.text = Inventario.descricao(id)
	_card_amostra.visible = slot == "pintura" or slot == "motor_cor"
	_card_amostra.definir(id, estado, true)
	_montar_stats(id, slot)
	_montar_custo(id, estado)
	_atualizar_estado_card(id, estado)


func _atualizar_estado_card(id: String, estado: String) -> void:
	var slot := Inventario.slot_de(id)
	_card_acao.visible = true
	match estado:
		"equipado":
			_card_estado.text = "EQUIPADO"
			_card_estado.label_settings.font_color = UI.COR_SUCESSO
			if slot == "modulo":
				_card_acao_lbl.text = "Remover módulo"
			else:
				_card_acao.visible = false
		"possui":
			_card_estado.text = "NO HANGAR"
			_card_estado.label_settings.font_color = UI.COR_PRIMARIA
			_card_acao_lbl.text = "Equipar"
		"fabricar":
			_card_estado.text = "PRONTO PARA FABRICAR"
			_card_estado.label_settings.font_color = UI.COR_DESTAQUE
			_card_acao_lbl.text = "Fabricar e equipar"
			if _confirmar == id:
				_card_estado.text = "CONFIRMAR FABRICAÇÃO?"
				_card_acao_lbl.text = "Confirmar      [B] Cancelar"
		"insuficiente":
			_card_estado.text = "FALTA MATERIAL"
			_card_estado.label_settings.font_color = UI.COR_PERIGO
			_card_acao.visible = false
		"bloqueado":
			_card_estado.text = "BLOQUEADO — " + Inventario.motivo_bloqueio(id).to_upper()
			_card_estado.label_settings.font_color = Color(0.9, 0.38, 0.32)
			_card_acao.visible = false


func _montar_stats(id: String, slot: String) -> void:
	for c in _card_stats.get_children():
		c.queue_free()
	if slot == "pintura" or slot == "motor_cor":
		var nome_nave := str(Cabine.PERFIS.get(_nave_perfil, Cabine.PERFIS["x1"])["nome"])
		var l := UI.rotulo("Estética: não altera o desempenho da nave.\nPré-visualização ao vivo na %s." % nome_nave, 17, UI.COR_APAGADA, 3)
		_card_stats.add_child(l)
		return
	var atual := Inventario.config_nave()
	var novo := Inventario.config_nave({slot: id})
	var chaves: Array = []
	if slot == "arma":
		atual = Inventario.ARMAS[str(atual["arma"])]
		novo = Inventario.ARMAS[str(novo["arma"])]
		chaves = STATS_FIXOS["arma"]
	elif STATS_FIXOS.has(slot):
		chaves = STATS_FIXOS[slot]
	else:
		for k in _chaves_atrib(id) + _chaves_atrib(Inventario.equipado(slot)):
			if STATS.has(k) and not chaves.has(k):
				chaves.append(k)
		if chaves.is_empty() and slot == "casco":
			chaves = ["reducao_dano", "vel_lateral_mult"]
	for k in chaves:
		var b := BarraAtributo.new()
		var info: Array = STATS[k]
		b.configurar(str(info[0]), float(atual[k]), float(novo[k]), float(info[1]), str(info[2]))
		_card_stats.add_child(b)
	if bool(novo.get("radar", false)) != bool(atual.get("radar", false)) or (slot == "modulo" and bool(novo.get("radar", false))):
		_card_stats.add_child(UI.rotulo("Radar de cápsulas: " + ("ATIVO" if bool(novo.get("radar", false)) else "desligado"), 18, UI.COR_SUCESSO, 3))
	if chaves.is_empty() and _card_stats.get_child_count() == 0:
		_card_stats.add_child(UI.rotulo("Sem módulo instalado.", 17, UI.COR_APAGADA, 3))


func _chaves_atrib(id: String) -> Array:
	var r: Array = []
	if Inventario.ITENS.has(id):
		for k in Inventario.ITENS[id]["atrib"]:
			r.append(str(k).trim_prefix("+").trim_prefix("*"))
	return r


func _montar_custo(id: String, estado: String) -> void:
	for c in _card_custo.get_children():
		c.queue_free()
	var entrega := bool(Inventario.ITENS.get(id, {}).get("entrega", false))
	if estado == "equipado" or estado == "possui":
		var txt := "Item inicial da X-1." if Inventario.inicial(id) else "Fabricado — guardado no hangar."
		if Inventario.slot_de(id) == "nave":
			txt = "Caça inicial da TEG." if Inventario.inicial(id) else "Entregue pela Almirante Vega na nave-hospital Esperança."
		_card_custo.add_child(UI.rotulo(txt, 18, UI.COR_APAGADA, 3))
		return
	if entrega:
		_card_custo.add_child(UI.rotulo("Não se fabrica: a TEG entrega este caça no Modo História.", 18, UI.COR_APAGADA, 3))
		return
	_card_custo.add_child(UI.rotulo("CUSTO DE FABRICAÇÃO", 15, UI.COR_PRIMARIA, 3))
	var c := Inventario.custo(id)
	for k in c:
		var chave := str(k)
		var precisa := int(c[k])
		var tem := Inventario.estelares() if chave == "est" else Inventario.fragmentos(chave)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		h.add_child(Inventario.Icone.new(chave, 24.0))
		var nome_k := "Estelares" if chave == "est" else Inventario.nome_fragmento(chave)
		var ln := UI.rotulo(nome_k, 18, UI.COR_TEXTO if not Inventario.eh_reliquia(chave) else Color(1.0, 0.82, 0.45), 3)
		ln.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(ln)
		var ok := tem >= precisa
		var lv := UI.rotulo_mono("%s / %s" % [Inventario.formatar(tem), Inventario.formatar(precisa)], 18, UI.COR_SUCESSO if ok else UI.COR_PERIGO)
		h.add_child(lv)
		_card_custo.add_child(h)


# -----------------------------------------------------------------------------
#  Ações
# -----------------------------------------------------------------------------
func _acionar() -> void:
	var id := _id_sel()
	if id == "":
		return
	var slot := Inventario.slot_de(id)
	match Inventario.estado_item(id):
		"equipado":
			if slot == "modulo":
				Inventario.desequipar("modulo")
				_avisar("MÓDULO REMOVIDO", UI.COR_APAGADA)
				Game.sfx.tocar("impacto_metal", -12.0, 0.05)
			else:
				Game.sfx.tocar("menu", -10.0, 0.0)
		"possui":
			Inventario.equipar(id)
			if slot == "nave":
				_trocar_modelo(Cabine.id_nave())
				_atualizar_subtitulo()
			_avisar("EQUIPADO: " + Inventario.nome(id).to_upper(), UI.COR_PRIMARIA)
			Game.sfx.tocar("impacto_metal", -8.0, 0.05)
			_efeito_equipar()
		"fabricar":
			if _confirmar != id:
				_confirmar = id
				_confirmar_t = 4.0
				Game.sfx.tocar("confirmar", -8.0, 0.0)
			elif Inventario.fabricar(id):
				_confirmar = ""
				Inventario.equipar(id)
				_avisar("FABRICADO E EQUIPADO: " + Inventario.nome(id).to_upper(), UI.COR_SUCESSO)
				_efeito_fabricacao()
		"insuficiente":
			_avisar("MATERIAL INSUFICIENTE", UI.COR_PERIGO)
			Game.sfx.tocar("alerta", -14.0, 0.0)
		"bloqueado":
			_avisar(Inventario.motivo_bloqueio(id).to_upper() + " PARA LIBERAR", Color(0.9, 0.4, 0.32))
			Game.sfx.tocar("alerta", -14.0, 0.0)
	_atualizar_topo()
	_atualizar_lista()
	_mostrar_selecao()


func _avisar(msg: String, cor: Color) -> void:
	_aviso.text = msg
	_aviso.label_settings.font_color = cor
	_aviso.modulate.a = 1.0
	var tw := _aviso.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(_aviso, "modulate:a", 0.0, 0.7)


func _efeito_fabricacao() -> void:
	Game.sfx.tocar("brilho", -4.0, 0.0)
	Game.sfx.tocar("impacto_metal", -6.0, 0.0)
	_scanner.visible = true
	_scanner.position = Vector3(0, 4.4, 0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_scanner, "position:y", 0.6, 1.3).set_trans(Tween.TRANS_SINE)
	tw.tween_method(_definir_scanner, 1.6, 0.0, 1.4)
	tw.chain().tween_callback(_scanner.hide)
	_efeito_equipar()
	var tw2 := create_tween()
	for i in 6:
		tw2.tween_callback(_faisca_na_nave)
		tw2.tween_interval(0.12)


func _definir_scanner(v: float) -> void:
	_mat_scanner.set_shader_parameter("intensidade", v)


func _efeito_equipar() -> void:
	_luz_flash.light_energy = 7.0
	_luz_flash.omni_range = 12.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_luz_flash, "light_energy", ENERGIA_BASE, 0.6)
	tw.tween_property(_luz_flash, "omni_range", 6.5, 0.6)


func _faisca_na_nave() -> void:
	var p := _nave.global_position + Vector3(randf_range(-2.5, 2.5), randf_range(-0.2, 0.6), randf_range(-2.5, 2.5))
	Efeitos.faisca(self, p, Color(0.5, 0.9, 1.0))


func _sair() -> void:
	if _saindo or Game.em_transicao():
		return
	_saindo = true
	Game.sfx.tocar("menu", -8.0, 0.0)
	if voltar_para == "aventura":
		Game.ir_para_mapa_aventura()
	elif voltar_para == "navegacao":
		Game.ir_para_navegacao("")
	else:
		Game.ir_para_titulo()


func _alternar_paineis() -> void:
	_ui_visivel = not _ui_visivel
	for p in _paineis:
		var tw := p.create_tween()
		tw.tween_property(p, "modulate:a", 1.0 if _ui_visivel else 0.0, 0.25)
	Game.sfx.tocar("menu", -12.0, 0.0)


# -----------------------------------------------------------------------------
#  Entrada
# -----------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if not _pronto or _saindo:
		return
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_RIGHT:
		var mm := event as InputEventMouseMotion
		_cam_yaw_alvo -= mm.relative.x * 0.006
		_cam_pitch_alvo = clampf(_cam_pitch_alvo + mm.relative.y * 0.004, -0.05, 0.75)
		_manual_t = 4.0
		return
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_dist_alvo = clampf(_cam_dist_alvo - 0.6, 7.5, 15.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_dist_alvo = clampf(_cam_dist_alvo + 0.6, 7.5, 15.0)
	if not _ui_visivel:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("interagir") or event.is_action_pressed("ui_accept") or event.is_action_pressed("pausar"):
			_alternar_paineis()
			get_viewport().set_input_as_handled()
		return
	var tratado := true
	if event.is_action_pressed("girar_esquerda"):
		_mudar_aba(_aba - 1)
	elif event.is_action_pressed("girar_direita"):
		_mudar_aba(_aba + 1)
	elif event.is_action_pressed("ui_left"):
		_mudar_aba(_aba - 1)
	elif event.is_action_pressed("ui_right"):
		_mudar_aba(_aba + 1)
	elif event.is_action_pressed("ui_up"):
		_mover(-1)
		_repetir_dir = -1
		_repetir_t = 0.38
	elif event.is_action_pressed("ui_down"):
		_mover(1)
		_repetir_dir = 1
		_repetir_t = 0.38
	elif event.is_action_pressed("ui_accept"):
		_acionar()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pausar"):
		if _confirmar != "":
			_confirmar = ""
			_mostrar_selecao()
			Game.sfx.tocar("menu", -10.0, 0.0)
		else:
			_sair()
	elif event.is_action_pressed("interagir"):
		_alternar_paineis()
	else:
		tratado = false
	if tratado:
		get_viewport().set_input_as_handled()


func _ao_clicar_entrada(event: InputEvent, e: Dictionary) -> void:
	if not (event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		return
	var i := _entradas.find(e)
	if i < 0:
		return
	if i == _sel:
		_acionar()
	else:
		_sel = i
		_confirmar = ""
		_atualizar_lista()
		_mostrar_selecao()
		Game.sfx.tocar("menu", -14.0, 0.0)


func _ao_clicar_aba(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_mudar_aba(i)


# -----------------------------------------------------------------------------
#  Laço
# -----------------------------------------------------------------------------
func _process(delta: float) -> void:
	_t += delta
	# repetição ao segurar ▲ ▼ (analógico ou teclado)
	if _repetir_dir != 0:
		var segurando := Input.is_action_pressed("ui_down") if _repetir_dir > 0 else Input.is_action_pressed("ui_up")
		if not segurando:
			_repetir_dir = 0
		else:
			_repetir_t -= delta
			if _repetir_t <= 0.0:
				_repetir_t = 0.09
				_mover(_repetir_dir)
	if _confirmar != "":
		_confirmar_t -= delta
		if _confirmar_t <= 0.0:
			_confirmar = ""
			_mostrar_selecao()
	# câmera: analógico direito gira, gatilhos aproximam/afastam
	var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(rx) > 0.18 or absf(ry) > 0.18:
		_cam_yaw_alvo -= rx * 1.8 * delta
		_cam_pitch_alvo = clampf(_cam_pitch_alvo + ry * 1.0 * delta, -0.05, 0.75)
		_manual_t = 4.0
	var zoom := Input.get_action_strength("turbo") - Input.get_action_strength("freio")
	if absf(zoom) > 0.1:
		_cam_dist_alvo = clampf(_cam_dist_alvo - zoom * 6.0 * delta, 7.5, 15.0)
	_manual_t = maxf(0.0, _manual_t - delta)
	if _manual_t <= 0.0:
		# deriva lenta de volta ao enquadramento padrão
		_cam_yaw_alvo = lerp_angle(_cam_yaw_alvo, 0.42 + sin(_t * 0.11) * 0.12, 1.0 - exp(-0.6 * delta))
		_cam_pitch_alvo = lerpf(_cam_pitch_alvo, 0.2, 1.0 - exp(-0.6 * delta))
	_atualizar_camera(delta)
	_mesa.rotation.y += delta * 0.16
	for c in _chamas:
		var mi := c as MeshInstance3D
		var f := 0.75 + randf() * 0.2
		mi.scale = Vector3(0.42, 1.1 * f, 0.42)
		mi.position.z = 2.76 + 0.55 * f
	# frota lá fora
	if _fragata:
		_fragata.position.x += delta * 1.6
	for i in _cacas.size():
		var c := _cacas[i] as Node3D
		var a := _t * 0.08 + i * PI
		var centro := Vector3(30, 35, -190)
		var p := centro + Vector3(cos(a) * 70.0, sin(_t * 0.3 + i) * 6.0, sin(a) * 26.0)
		var adiante := centro + Vector3(cos(a + 0.05) * 70.0, sin((_t + 0.6) * 0.3 + i) * 6.0, sin(a + 0.05) * 26.0)
		c.position = p
		if adiante.distance_to(p) > 0.01:
			c.look_at(adiante, Vector3.UP)
			c.rotate_object_local(Vector3.FORWARD, -0.35)
	for f in _fogos:
		(f as Node3D).scale = Vector3.ONE * (0.85 + randf() * 0.3)


func _atualizar_camera(delta: float) -> void:
	var k := 1.0 - exp(-5.0 * delta)
	_cam_yaw = lerp_angle(_cam_yaw, _cam_yaw_alvo, k)
	_cam_pitch = lerpf(_cam_pitch, _cam_pitch_alvo, k)
	_cam_dist = lerpf(_cam_dist, _cam_dist_alvo, k)
	var dir := Vector3(sin(_cam_yaw) * cos(_cam_pitch), sin(_cam_pitch), cos(_cam_yaw) * cos(_cam_pitch))
	_camera.position = ALVO_CAM + dir * _cam_dist
	_camera.look_at(ALVO_CAM + Vector3(0, 0.35, 0), Vector3.UP)


# =============================================================================
#  Controles desenhados (vetoriais, nítidos em qualquer resolução)
# =============================================================================
## Amostra de pintura/cor do propulsor, ou marcador de estado das peças.
class Amostra extends Control:
	var id := ""
	var estado := ""
	var grande := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func definir(_id: String, _estado: String, _grande: bool = false) -> void:
		id = _id
		estado = _estado
		grande = _grande
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var slot := Inventario.slot_de(id)
		if slot == "pintura":
			var cores: Array = Inventario.PINTURAS[id]["cores"]
			var larg := [0.55, 0.25, 0.2]
			var x := 0.0
			var inc := h * 0.3
			for i in 3:
				var lw: float = w * float(larg[i]) if grande else w / 3.0
				var pts := PackedVector2Array([Vector2(x + inc, 0), Vector2(x + lw + inc, 0), Vector2(x + lw, h), Vector2(x, h)])
				draw_colored_polygon(pts, cores[i])
				x += lw
			draw_polyline(PackedVector2Array([Vector2(inc, 0), Vector2(x + inc, 0), Vector2(x, h), Vector2(0, h), Vector2(inc, 0)]), Color(1, 1, 1, 0.35), 1.0, true)
			return
		if slot == "motor_cor":
			var cor: Color = Inventario.CORES_MOTOR[id]["cor"]
			var n := 12
			for i in n:
				var t := float(i) / n
				var c := cor.lerp(Color.WHITE, (1.0 - t) * 0.6)
				c.a = 1.0 - t * 0.85
				var x0 := w * t
				var x1 := w * (t + 1.0 / n) + 1.0
				var aperto := h * 0.5 * t * 0.8
				draw_rect(Rect2(x0, aperto, x1 - x0, h - aperto * 2.0), c)
			return
		# peças: losango com a cor do estado
		var cor_e := UI.COR_APAGADA
		match estado:
			"equipado":
				cor_e = UI.COR_SUCESSO
			"possui":
				cor_e = UI.COR_PRIMARIA
			"fabricar":
				cor_e = UI.COR_DESTAQUE
			"bloqueado":
				cor_e = Color(0.7, 0.3, 0.26)
		var c := Vector2(w, h) * 0.5
		var r := minf(w, h) * 0.38
		var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		if estado == "equipado" or estado == "possui":
			draw_colored_polygon(pts, cor_e.darkened(0.2))
		draw_polyline(pts + PackedVector2Array([pts[0]]), cor_e, 2.0, true)
		if estado == "bloqueado":
			draw_line(c + Vector2(-r * 0.5, 0), c + Vector2(r * 0.5, 0), cor_e, 2.0, true)


## Barra de atributo: valor atual × valor da peça escolhida.
class BarraAtributo extends Control:
	var nome := ""
	var atual := 0.0
	var novo := 0.0
	var maximo := 1.0
	var fmt := "%d"

	func _init() -> void:
		custom_minimum_size = Vector2(440, 38)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func configurar(_nome: String, _atual: float, _novo: float, _maximo: float, _fmt: String) -> void:
		nome = _nome
		atual = _atual
		novo = _novo
		maximo = maxf(_maximo, 0.001)
		fmt = _fmt
		queue_redraw()

	func _txt(v: float) -> String:
		if fmt == "pct":
			return "%d%%" % int(round(v * 100.0))
		if fmt.contains("%d"):
			return fmt % int(round(v))
		return fmt % v

	func _draw() -> void:
		var w := size.x
		var fonte := UI.fonte_texto()
		var mono := UI.fonte_mono()
		draw_string(fonte, Vector2(0, 17), nome, HORIZONTAL_ALIGNMENT_LEFT, w * 0.62, 19, UI.COR_TEXTO)
		var t := _txt(atual)
		var cor_v := UI.COR_TEXTO
		if absf(novo - atual) > 0.0001:
			t += "  →  " + _txt(novo)
			cor_v = UI.COR_SUCESSO if novo > atual else UI.COR_PERIGO
		draw_string(mono, Vector2(0, 17), t, HORIZONTAL_ALIGNMENT_RIGHT, w, 17, cor_v)
		var y := 24.0
		var hb := 9.0
		var inc := 4.0
		var trilha := PackedVector2Array([Vector2(inc, y), Vector2(w, y), Vector2(w - inc, y + hb), Vector2(0, y + hb)])
		draw_colored_polygon(trilha, Color(1, 1, 1, 0.07))
		var fa := clampf(atual / maximo, 0.0, 1.0)
		var fn := clampf(novo / maximo, 0.0, 1.0)
		var base := minf(fa, fn)
		if base > 0.0:
			draw_colored_polygon(_seg(0.0, base, y, hb, inc, w), UI.COR_PRIMARIA)
		if fn > fa:
			draw_colored_polygon(_seg(fa, fn, y, hb, inc, w), UI.COR_SUCESSO)
		elif fa > fn:
			draw_colored_polygon(_seg(fn, fa, y, hb, inc, w), Color(UI.COR_PERIGO, 0.7))
		draw_polyline(trilha + PackedVector2Array([trilha[0]]), Color(1, 1, 1, 0.18), 1.0, true)

	func _seg(a: float, b: float, y: float, hb: float, inc: float, w: float) -> PackedVector2Array:
		var xa := a * (w - inc)
		var xb := b * (w - inc)
		return PackedVector2Array([Vector2(xa + inc, y), Vector2(xb + inc, y), Vector2(xb, y + hb), Vector2(xa, y + hb)])

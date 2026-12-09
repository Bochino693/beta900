extends Node
## =============================================================================
##  Game  (autoload — registrado no project.godot)
##  - Progresso do jogador e save em JSON
##  - Controles (teclado, mouse e controle) criados por código
##  - Troca de cenas com fade
##  - Configurações de vídeo (qualidade) e áudio
## =============================================================================

signal qualidade_mudou

const TITULO := "GALÁXIA X"
const SUBTITULO := "A Odisseia dos Planetas"
const VERSAO := "0.1"
const CAMINHO_SAVE := "user://galaxia_x_save.json"
const NOMES_QUALIDADE: Array[String] = ["Baixa", "Média", "Alta", "Ultra"]

var host: Node = null
var cena_atual: Node = null
var sfx: Sfx = null
var musica: Musica = null
## Vozes das transmissões e cinemáticas (scripts/voz.gd).
var voz: Voz = null
var progresso: Dictionary = {}
## Jogos salvos do Modo História: id -> progresso (nome do piloto, fases, onde parou).
var slots: Dictionary = {}
var slot_atual := ""
## Dados que não pertencem a um piloto: recordes do Arcade/Aventura e o placar.
var geral: Dictionary = {"recordes": {}, "placar_arcade": []}
const MAX_SLOTS := 10
const TAM_PLACAR := 10
var config: Dictionary = {"qualidade": 2, "volume": 0.8, "tela_cheia": true, "inverter_y": false, "res_dinamica": true}
## Argumentos de depuração: godot --path . -- --fase=neridia --auto
var args: Dictionary = {}
## Modo Arcade ativo (a próxima fase criada roda como partida de caça ao alvo).
var modo_arcade := false
## Corrida do Modo Arcade em andamento (mapa + fases com vidas). Enquanto ela
## estiver ativa, concluido()/desbloqueado() respondem pela corrida, não pela história.
var arcade_ativo := false
var arcade: Dictionary = {}
## Modo Aventura (simulador da TEG) em andamento: mapa com tudo liberado,
## incursões livres nos planetas e rotas (sem missão) e hangar com todas as
## peças — num inventário próprio, que não mexe nos jogos do Modo História.
var aventura_ativa := false
## Cor da atmosfera do planeta em que a nave acabou de entrar (pouso no mapa);
## a fase começa descendo pelas nuvens dessa cor. Alfa 0 = sem descida.
var entrada_atmosferica := Color(0, 0, 0, 0)
## Fichas inseridas (modo crédito). Ficam na memória, como num fliperama.
var creditos := 0
var _camada_creditos: CanvasLayer
var _lbl_creditos: Label

var _fade_camada: CanvasLayer
var _fade: ColorRect
var _em_transicao := false
var _tempo_cena := 0.0
var _captura_feita := false
var _trocas_cena := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ler_argumentos()
	_configurar_controles()
	if args.has("teste_emblema"):  # testes: mostra o emblema da TEG por cima de tudo
		var cam := CanvasLayer.new()
		cam.layer = 128
		add_child(cam)
		for t in [[Vector2(40, 30), 470.0], [Vector2(560, 60), 160.0], [Vector2(760, 60), 64.0], [Vector2(560, 260), 32.0]]:
			var e := ColorRect.new()
			e.position = t[0]
			e.size = Vector2.ONE * float(t[1])
			e.material = Shaders.material("emblema_teg_ui")
			cam.add_child(e)
	progresso = _progresso_vazio()
	carregar()
	# gabinete: "--tela-cheia" força tela cheia ao abrir
	if args.has("tela-cheia"):
		config["tela_cheia"] = true
	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	musica = Musica.new()
	musica.name = "Musica"
	add_child(musica)
	Voz.criar_barramento()
	voz = Voz.new()
	voz.name = "Voz"
	add_child(voz)
	_criar_fade()
	if args.has("perf"):
		# mede o tempo dos scripts: do sinal de início do quadro até o Game,
		# que roda por último (prioridade alta)
		process_priority = 100000
		process_physics_priority = 100000
		get_tree().process_frame.connect(func() -> void: _perf_ini_proc = Time.get_ticks_usec())
		get_tree().physics_frame.connect(func() -> void: _perf_ini_fis = Time.get_ticks_usec())
	_criar_creditos()
	_criar_medidor()
	aplicar_janela()
	aplicar_volume()
	# vsync adaptativo: se um quadro atrasa, não espera o próximo ciclo do
	# monitor (evita cair de 60 para 30 e o "engasgo" que isso causa)
	if not args.has("captura"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ADAPTIVE)
	get_viewport().size_changed.connect(_aplicar_escala)
	_detectar_qualidade()
	aplicar_qualidade_viewport()


var _perf_t := 0
var _perf_n := 0
var _perf_soma := 0.0
var _perf_pior: Array = []
var _perf_proc := 0.0
var _perf_ini_proc := 0
var _perf_ini_fis := 0
var _perf_hist := {}
var _perf_picos: Array = []
var _perf_fis := 0.0
var _perf_proc_max := 0.0
var _perf_fis_max := 0.0
var _perf_fis_ult := 0.0


func _physics_process(_delta: float) -> void:
	if _perf_ini_fis > 0:
		_perf_fis_ult += (Time.get_ticks_usec() - _perf_ini_fis) / 1000.0


func _process(delta: float) -> void:
	_tempo_cena += delta
	_resolucao_dinamica(delta)
	_atualizar_medidor(delta)
	if args.has("perf"):
		_medir_quadro()
	if args.has("perf_info"):
		_relatorio_render(delta)
	# Captura de tela automática (usada para testes: --captura=SEGUNDOS --saida=arquivo.png)
	# --captura_troca=N: só captura depois da N-ésima troca de cena (ex.: na fase que vem depois do pouso)
	if args.has("captura") and not _captura_feita and not _em_transicao and _tempo_cena >= float(args["captura"]) \
			and _trocas_cena >= int(args.get("captura_troca", "0")):
		_captura_feita = true
		var img := get_viewport().get_texture().get_image()
		img.save_png(str(args.get("saida", "user://captura.png")))
		print("Captura salva.")
		get_tree().quit()


## --perf: registra quadros lentos (tempo de CPU entre quadros) e o resumo ao sair.
func _medir_quadro() -> void:
	var agora := Time.get_ticks_usec()
	if _perf_t > 0 and not _em_transicao:
		var ms := (agora - _perf_t) / 1000.0
		_perf_n += 1
		_perf_soma += ms
		var tp := (agora - _perf_ini_proc) / 1000.0
		var tf := _perf_fis_ult
		_perf_fis_ult = 0.0
		var faixa := int(tp + tf)
		faixa = 0 if faixa < 2 else 2 if faixa < 4 else 4 if faixa < 8 else 8 if faixa < 16 else 16 if faixa < 33 else 33
		_perf_hist[faixa] = int(_perf_hist.get(faixa, 0)) + 1
		if tp + tf > 8.0:
			_perf_picos.append([tp + tf, tp, tf, _tempo_cena, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		_perf_proc += tp
		_perf_fis += tf
		_perf_proc_max = maxf(_perf_proc_max, tp)
		_perf_fis_max = maxf(_perf_fis_max, tf)
		if ms > float(args.get("perf_lim", "12")):
			_perf_pior.append([ms, _tempo_cena, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
			print("PERF %.1f ms  t=%.1f  nos=%d" % [ms, _tempo_cena, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	_perf_t = agora


## --perf_info: a cada 2 s imprime chamadas de desenho, primitivas, objetos,
## tempo de script e física; aos --perf_censo=S segundos lista as malhas que
## mais pesam (instâncias × superfícies × triângulos).
var _ri_t := 0.0
var _ri_censo := false


func _relatorio_render(delta: float) -> void:
	_ri_t += delta
	if _ri_t < 2.0 or _em_transicao:
		return
	_ri_t = 0.0
	var vp := get_viewport().get_viewport_rid()
	var V := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var S := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	var DC := RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	var PR := RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME
	var OB := RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME
	print("GPU %.1f ms  CPU-render %.1f ms" % [RenderingServer.viewport_get_measured_render_time_gpu(vp), RenderingServer.viewport_get_measured_render_time_cpu(vp)])
	print("RENDER t=%.0f cena=%s fps=%d | desenho %d (+sombra %d) | tris %.0fk (+sombra %.0fk) | objetos %d (+sombra %d) | nós %d | script %.2f ms física %.2f ms | escala %.2f" % [
		_tempo_cena, cena_atual.get_class() if cena_atual == null else str(cena_atual.get_script().get_global_name()) if cena_atual.get_script() else cena_atual.name,
		Engine.get_frames_per_second(),
		RenderingServer.viewport_get_render_info(vp, V, DC), RenderingServer.viewport_get_render_info(vp, S, DC),
		RenderingServer.viewport_get_render_info(vp, V, PR) / 1000.0, RenderingServer.viewport_get_render_info(vp, S, PR) / 1000.0,
		RenderingServer.viewport_get_render_info(vp, V, OB), RenderingServer.viewport_get_render_info(vp, S, OB),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		get_viewport().scaling_3d_scale])
	if not _ri_censo and _tempo_cena >= float(args.get("perf_censo", "8")):
		_ri_censo = true
		_censo_malhas()


func _censo_malhas() -> void:
	var grupos := {}
	var luzes := [0, 0, 0]
	var particulas := 0
	var mm_inst := 0
	for n in get_tree().root.find_children("*", "", true, false):
		if n is MeshInstance3D and (n as MeshInstance3D).is_visible_in_tree() and (n as MeshInstance3D).mesh:
			var mi := n as MeshInstance3D
			var m := mi.mesh
			var chave := m.resource_path if m.resource_path != "" else (m.resource_name if m.resource_name != "" else "%s:%s" % [m.get_class(), mi.name])
			var tris := 0
			if m is ArrayMesh and not grupos.has(chave):
				for i in m.get_surface_count():
					var ni := RenderingServer.mesh_surface_get_arrays(m.get_rid(), i)
					var idx: PackedInt32Array = ni[Mesh.ARRAY_INDEX] if ni[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
					tris += idx.size() / 3 if idx.size() > 0 else (ni[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			var g: Array = grupos.get(chave, [0, m.get_surface_count(), tris, mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF])
			g[0] += 1
			grupos[chave] = g
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
			mm_inst += (n as MultiMeshInstance3D).multimesh.visible_instance_count if (n as MultiMeshInstance3D).multimesh.visible_instance_count >= 0 else (n as MultiMeshInstance3D).multimesh.instance_count
		elif n is DirectionalLight3D:
			luzes[0] += 1
		elif n is OmniLight3D or n is SpotLight3D:
			luzes[1] += 1
			if (n as Light3D).shadow_enabled:
				luzes[2] += 1
		elif n is GPUParticles3D or n is CPUParticles3D:
			particulas += 1
	var lista := []
	for k in grupos:
		var g: Array = grupos[k]
		lista.append([g[0] * g[1], k, g])
	lista.sort_custom(func(a, b): return a[0] > b[0])
	var total_inst := 0
	var total_sup := 0
	for e in lista:
		total_inst += e[2][0]
		total_sup += e[0]
	print("CENSO: %d MeshInstance3D, %d superfícies, %d instâncias em MultiMesh, luzes dir/pos/pos-sombra %s, partículas %d" % [total_inst, total_sup, mm_inst, str(luzes), particulas])
	for i in mini(25, lista.size()):
		var e: Array = lista[i]
		print("  %4d inst × %d sup  %6d tris  sombra=%s  %s" % [e[2][0], e[2][1], e[2][2], str(e[2][3]), str(e[1]).get_file()])


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if args.has("perf") and _perf_n > 0:
			var ks := _perf_hist.keys()
			ks.sort()
			var h := ""
			for k in ks:
				h += " %d+ms:%d" % [k, _perf_hist[k]]
			print("PERF SCRIPTS por quadro (process+física):" + h)
			_perf_picos.sort_custom(func(a, b): return a[0] > b[0])
			for i in mini(12, _perf_picos.size()):
				var p: Array = _perf_picos[i]
				print("  PICO %.1f ms (process %.1f, física %.1f) t=%.2f nós=%d" % p)
			print("PERF RESUMO: %d quadros, média %.2f ms, %d lentos | process média %.2f ms (máx %.1f) | física média %.2f ms (máx %.1f)" % [_perf_n, _perf_soma / _perf_n, _perf_pior.size(), _perf_proc / _perf_n, _perf_proc_max, _perf_fis / _perf_n, _perf_fis_max])


func _input(event: InputEvent) -> void:
	if modo_credito() and event.is_action_pressed("ficha") and not event.is_echo():
		inserir_ficha()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).physical_keycode == KEY_F11:
			alternar_tela_cheia()
		elif (event as InputEventKey).physical_keycode == KEY_F3:
			_medidor.visible = not _medidor.visible
		elif (event as InputEventKey).physical_keycode == KEY_F12:
			var img := get_viewport().get_texture().get_image()
			var nome := "user://screenshot_%d.png" % Time.get_unix_time_from_system()
			img.save_png(nome)
			print("Screenshot: ", ProjectSettings.globalize_path(nome))


# -----------------------------------------------------------------------------
#  Cenas
# -----------------------------------------------------------------------------
func registrar_host(no: Node) -> void:
	host = no
	# testes: --modo_credito força o modo fichas nesta execução (não grava)
	if args.has("modo_credito"):
		config["modo_credito"] = true
	if args.has("creditos"):
		creditos = int(args["creditos"])
	_atualizar_creditos()
	if args.has("teste_saves"):
		_teste_saves()
		return
	if args.has("arcade"):
		if str(args["arcade"]) in ["", "true", "1"]:
			novo_arcade()
			ir_para_mapa_arcade("neridia")
		else:
			iniciar_arcade(str(args["arcade"]))
	elif args.has("fase"):
		iniciar_fase(str(args["fase"]), args.has("checkpoint"))
	elif args.has("navegacao"):
		ir_para_navegacao(str(args["navegacao"]))
	elif args.has("explorar"):  # testes: --explorar=<fase> (incursão livre do simulador)
		aventura_ativa = true
		iniciar_exploracao(str(args["explorar"]))
	elif args.has("espaco_profundo"):
		ir_para_espaco_profundo()
	elif args.has("aventura"):
		ir_para_aventura()
	elif args.has("vitrine"):
		_trocar(func() -> Node: return Vitrine.new())
	elif args.has("titulo"):
		ir_para_titulo()
	elif args.has("prologo"):
		ir_para_prologo()
	elif args.has("cinematica"):
		if args.has("piloto"):
			progresso["piloto"] = str(args["piloto"])
		ir_para_cinematica(str(args["cinematica"]))
	elif args.has("selecao"):
		ir_para_selecao()
	elif args.has("hangar"):
		ir_para_hangar("titulo")
	else:
		# Abertura do estúdio: carrega e compila tudo enquanto se apresenta.
		cena_atual = Abertura.new()
		host.add_child(cena_atual)
		_fade.color.a = 0.0


func ir_para_titulo() -> void:
	_fechar_placar()
	arcade_ativo = false
	aventura_ativa = false
	musica.tocar("titulo")
	_trocar(func() -> Node: return TelaTitulo.new())


## Hangar da X-1 (pintura, propulsor e fabricação). voltar_para: "titulo" ou "navegacao".
func ir_para_hangar(voltar_para: String = "titulo") -> void:
	_fechar_placar()
	arcade_ativo = false
	aventura_ativa = voltar_para == "aventura"
	Hangar.voltar_para = voltar_para
	musica.tocar("titulo" if voltar_para == "titulo" else "mapa")
	_trocar(func() -> Node: return Hangar.new())


func ir_para_prologo() -> void:
	ir_para_cinematica("prologo")


## Cinemáticas do Modo História: "prologo" (Capítulo I) e "ataque" (Capítulo II).
func ir_para_cinematica(roteiro: String) -> void:
	_trocar(func() -> Node:
		var p := Prologo.new()
		p.roteiro = roteiro
		return p)


## Tela de escolha do piloto (Novo jogo).
func ir_para_selecao() -> void:
	arcade_ativo = false
	aventura_ativa = false
	musica.tocar("titulo")
	_trocar(func() -> Node: return SelecaoPiloto.new())


func ir_para_navegacao(local: String = "") -> void:
	arcade_ativo = false
	if aventura_ativa:
		ir_para_mapa_aventura(local)
		return
	if local != "":
		progresso["ultimo_local"] = local
		salvar()
	# A virada da história: depois de Ferrum, a Estação Aurora é atacada.
	if concluido("ferrum") and not bool(progresso.get("ataque_visto", false)):
		progresso["ataque_visto"] = true
		salvar()
		ir_para_cinematica("ataque")
		return
	# O fim do Modo História: depois de Zênite, a queda do Trono Supremo.
	if concluido("zenite") and not bool(progresso.get("final_visto", false)):
		progresso["final_visto"] = true
		salvar()
		ir_para_cinematica("final")
		return
	musica.tocar("mapa")
	_trocar(_criar_navegacao)


func _criar_navegacao() -> Node:
	var n := Navegacao.new()
	n.local_inicial = str(progresso.get("ultimo_local", "neridia"))
	return n


# -----------------------------------------------------------------------------
#  Modo Aventura — o simulador da TEG
#  Tudo liberado desde o começo, sem depender do Modo História: o mapa inteiro
#  (planetas, rotas e a Galáxia X), as incursões livres e todas as peças do
#  hangar. Incursão livre = o cenário da fase com a vida dela (inimigos, seres,
#  obstáculos), pista sem fim, sem missão e sem chefe; a nave nunca é perdida
#  (o simulador restaura o escudo). Sai-se pela pausa, de volta à órbita.
# -----------------------------------------------------------------------------
func ir_para_aventura() -> void:
	_fechar_placar()
	arcade_ativo = false
	modo_arcade = false
	aventura_ativa = true
	usar_piloto_mais_recente()  # só o nome e o rosto do piloto; o inventário é do simulador
	ir_para_mapa_aventura()


## Mapa da galáxia do simulador (local = planeta onde a nave aparece).
func ir_para_mapa_aventura(local: String = "") -> void:
	aventura_ativa = true
	arcade_ativo = false
	if local != "":
		geral["aventura_local"] = local
		salvar()
	musica.tocar("aventura")
	_trocar(func() -> Node:
		modo_arcade = false
		var n := Navegacao.new()
		n.local_inicial = str(geral.get("aventura_local", "neridia"))
		return n)


## Incursão livre no cenário da fase "id" (Modo Aventura).
func iniciar_exploracao(id: String) -> void:
	if not GameData.FASES.has(id):
		push_error("Fase inexistente: " + id)
		return
	aventura_ativa = true
	musica.tocar(Musica.faixa_da_fase(id))
	_trocar(func() -> Node:
		modo_arcade = false
		return GameData.criar_fase(id, false))


## Voo livre no espaço profundo (a patrulha em primeira pessoa), dentro do simulador.
func ir_para_espaco_profundo() -> void:
	aventura_ativa = true
	arcade_ativo = false
	musica.tocar("aventura")
	_trocar(func() -> Node: return ModoAventura.new())


func iniciar_fase(id: String, do_checkpoint: bool = false) -> void:
	if not GameData.FASES.has(id):
		push_error("Fase inexistente: " + id)
		return
	aventura_ativa = false
	if slot_atual != "":
		progresso["ultima_fase"] = id
		salvar()
	musica.tocar(Musica.faixa_da_fase(id))
	_trocar(func() -> Node:
		modo_arcade = false
		return GameData.criar_fase(id, do_checkpoint))


# -----------------------------------------------------------------------------
#  Modo Arcade: corrida com vidas pelo mapa da galáxia
#  O jogador escolhe no mapa as fases disponíveis (planetas e portais); cada
#  fase é uma partida rápida de caça ao alvo com META de pontos. Bateu a meta:
#  fase concluída. Não bateu, ou a nave foi destruída: perde uma vida. Sem
#  vidas: GAME OVER — em jogo livre a corrida recomeça do começo; no modo
#  crédito volta ao título e espera uma nova ficha.
# -----------------------------------------------------------------------------
func modo_credito() -> bool:
	return bool(config.get("modo_credito", false))


func vidas_iniciais() -> int:
	return clampi(int(config.get("vidas_arcade", 3)), 1, 9)


## Há crédito para começar um jogo? (em jogo livre, sempre)
func tem_credito() -> bool:
	return not modo_credito() or creditos > 0


## Gasta uma ficha (modo crédito). Devolve false se não houver.
func gastar_credito() -> bool:
	if not modo_credito():
		return true
	if creditos <= 0:
		sfx.tocar("alerta", -8.0, 0.0)
		return false
	creditos -= 1
	_atualizar_creditos()
	return true


func inserir_ficha() -> void:
	creditos = mini(creditos + 1, 99)
	sfx.tocar("brilho", -2.0, 0.0)
	_atualizar_creditos()
	if _lbl_creditos:
		_lbl_creditos.scale = Vector2.ONE * 1.3
		var tw := _lbl_creditos.create_tween()
		tw.tween_property(_lbl_creditos, "scale", Vector2.ONE, 0.25)


func novo_arcade() -> void:
	aventura_ativa = false
	arcade = {"vidas": vidas_iniciais(), "pontos": 0, "concluidas": [], "local": "neridia",
		"proxima_vida": 100000, "arena_pts": {}}
	arcade_ativo = true


## Começa uma corrida nova do Modo Arcade (gasta uma ficha no modo crédito).
func ir_para_arcade() -> void:
	if not gastar_credito():
		return
	usar_piloto_mais_recente()  # a pintura da nave do piloto vai junto
	novo_arcade()
	ir_para_mapa_arcade("neridia")


## Volta ao mapa da galáxia durante a corrida do arcade.
func ir_para_mapa_arcade(local: String = "") -> void:
	if not arcade_ativo:
		novo_arcade()
	if local != "":
		arcade["local"] = local
	musica.tocar("arcade")
	_trocar(func() -> Node:
		modo_arcade = false
		var n := Navegacao.new()
		n.local_inicial = str(arcade["local"])
		return n)


## Partida rápida de caça ao alvo no cenário da fase "id".
func iniciar_arcade(id: String) -> void:
	if not GameData.FASES.has(id):
		push_error("Arena inexistente: " + id)
		return
	if not arcade_ativo:
		novo_arcade()
	musica.tocar("arcade")
	_trocar(func() -> Node:
		modo_arcade = true
		return GameData.criar_fase(id, false))


## Pontos que a próxima fase pede (sobe a cada fase concluída).
func meta_arcade() -> int:
	if not arcade_ativo:
		return 15000
	return 10000 + 2500 * (arcade["concluidas"] as Array).size()


## Fases do arcade que existem (planetas + rotas com script jogável).
func arenas_arcade() -> Array:
	var lista: Array = []
	for id in Arcade.ARENAS_PLANETAS + Arcade.ARENAS_ESPACO:
		if Arcade.arena_disponivel(id) and liberado_na_historia(id):
			lista.append(id)
	return lista


## Todas as arenas que o arcade tem (abertas ou ainda presas na história).
func arenas_arcade_total() -> int:
	var n := 0
	for id in Arcade.ARENAS_PLANETAS + Arcade.ARENAS_ESPACO:
		if Arcade.arena_disponivel(id):
			n += 1
	return n


## Fim de uma fase do arcade. Devolve "continua", "game_over" ou "completo"
## e quantas vidas extras foram ganhas.
func fim_rodada_arcade(id: String, pontos: int, passou: bool) -> Dictionary:
	if not arcade_ativo:
		novo_arcade()
	arcade["pontos"] = int(arcade["pontos"]) + pontos
	var pts: Dictionary = arcade["arena_pts"]
	pts[id] = maxi(int(pts.get(id, 0)), pontos)
	var extras := 0
	while int(arcade["pontos"]) >= int(arcade["proxima_vida"]):
		arcade["proxima_vida"] = int(arcade["proxima_vida"]) + 150000
		if int(arcade["vidas"]) < 9:
			arcade["vidas"] = int(arcade["vidas"]) + 1
			extras += 1
	var concl: Array = arcade["concluidas"]
	if passou and not concl.has(id):
		concl.append(id)
	if not passou:
		arcade["vidas"] = int(arcade["vidas"]) - 1
	registrar_recorde("arcade_total", int(arcade["pontos"]))
	var estado := "continua"
	if int(arcade["vidas"]) <= 0:
		estado = "game_over"
	else:
		var todas := true
		for a in arenas_arcade():
			if not concl.has(a):
				todas = false
				break
		if todas:
			estado = "completo"
	var bonus := 0
	if estado == "completo":
		# bônus pelas vidas que sobraram
		bonus = int(arcade["vidas"]) * 50000
		arcade["pontos"] = int(arcade["pontos"]) + bonus
		registrar_recorde("arcade_total", int(arcade["pontos"]))
	var posicao := 0
	if estado != "continua":
		posicao = _fechar_placar()
	return {"estado": estado, "extras": extras, "posicao": posicao, "bonus": bonus}


## Entra no placar uma vez por corrida (fim de jogo ou corrida encerrada).
func _fechar_placar() -> int:
	if not arcade_ativo or bool(arcade.get("no_placar", false)):
		return 0
	arcade["no_placar"] = true
	return registrar_placar_arcade(int(arcade.get("pontos", 0)), (arcade.get("concluidas", []) as Array).size())


## Fim da corrida (game over ou arcade completo): no modo crédito volta ao
## título e espera a ficha; em jogo livre recomeça do começo.
func encerrar_arcade() -> void:
	arcade_ativo = false
	if modo_credito():
		ir_para_titulo()
	else:
		novo_arcade()
		ir_para_mapa_arcade("neridia")


# -----------------------------------------------------------------------------
#  Medidor de desempenho (F3): quadros por segundo, tempo da placa de vídeo,
#  chamadas de desenho, escala 3D e efeitos cortados.
# -----------------------------------------------------------------------------
var _medidor: Label
var _medidor_t := 0.0


func _criar_medidor() -> void:
	var camada := CanvasLayer.new()
	camada.layer = 122
	add_child(camada)
	_medidor = UI.rotulo_mono("", 15, Color(0.6, 1.0, 0.7))
	_medidor.position = Vector2(12, 8)
	_medidor.visible = args.has("medidor")
	camada.add_child(_medidor)
	_medidor.set_process(false)


func _atualizar_medidor(delta: float) -> void:
	if _medidor == null or not _medidor.visible:
		return
	_medidor_t += delta
	if _medidor_t < 0.5:
		return
	_medidor_t = 0.0
	var vp := get_viewport()
	var rid := vp.get_viewport_rid()
	var dc := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var ds := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var tris := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var jan := DisplayServer.window_get_size()
	_medidor.text = "%d FPS   GPU %.1f ms   CPU %.1f ms\n3D %dx%d (escala %.2f) de %dx%d   %s\ndesenho %d + sombra %d   tris %dk   nós %d\nqualidade %s%s" % [
		Engine.get_frames_per_second(), _gpu_ultima, RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu(),
		int(jan.x * vp.scaling_3d_scale), int(jan.y * vp.scaling_3d_scale), vp.scaling_3d_scale, jan.x, jan.y,
		RenderingServer.get_video_adapter_name(), dc, ds, tris / 1000, Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		nome_qualidade(), ("   cortes: " + ", ".join(cortes.keys())) if not cortes.is_empty() else ""]


func _criar_creditos() -> void:
	_camada_creditos = CanvasLayer.new()
	_camada_creditos.layer = 121
	add_child(_camada_creditos)
	_lbl_creditos = UI.rotulo_mono("", 18, UI.COR_DESTAQUE)
	_lbl_creditos.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_lbl_creditos.position = Vector2(-300, -40)
	_lbl_creditos.custom_minimum_size = Vector2(270, 0)
	_lbl_creditos.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_creditos.pivot_offset = Vector2(270, 12)
	_camada_creditos.add_child(_lbl_creditos)
	_atualizar_creditos()


func _atualizar_creditos() -> void:
	if _lbl_creditos == null:
		return
	_lbl_creditos.visible = modo_credito()
	_lbl_creditos.text = "CRÉDITOS  %d" % creditos


func _trocar(criador: Callable) -> void:
	if _em_transicao:
		return
	_em_transicao = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# no pouso, a transição é no branco da atmosfera, não no preto
	var cor_fade := entrada_atmosferica if entrada_atmosferica.a > 0.0 else Color.BLACK
	_fade.color = Color(cor_fade.r, cor_fade.g, cor_fade.b, _fade.color.a)
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.4)
	await tw.finished
	get_tree().paused = false
	Engine.time_scale = 1.0
	if is_instance_valid(cena_atual):
		cena_atual.queue_free()
		await get_tree().process_frame
	cena_atual = criador.call()
	host.add_child(cena_atual)
	# Alguns quadros com a tela preta para compilar shaders/aquecer efeitos.
	for i in 4:
		await get_tree().process_frame
	_tempo_cena = 0.0
	_trocas_cena += 1
	var tw2 := create_tween()
	tw2.tween_property(_fade, "color:a", 0.0, 0.7)
	_em_transicao = false


func em_transicao() -> bool:
	return _em_transicao


func _criar_fade() -> void:
	_fade_camada = CanvasLayer.new()
	_fade_camada.layer = 120
	add_child(_fade_camada)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_camada.add_child(_fade)


# -----------------------------------------------------------------------------
#  Progresso / save
# -----------------------------------------------------------------------------
func _progresso_vazio() -> Dictionary:
	return {"concluidos": [], "recordes": {}, "ultimo_local": "neridia", "piloto": "homem", "nome": "", "ataque_visto": false}


# -----------------------------------------------------------------------------
#  Protagonista da Tropa de Exploração Galáctica (TEG)
#  O jogador escolhe homem ou mulher e digita o próprio nome. O outro vira o
#  ala (personagem secundário): o jogo tem duas versões da mesma história.
# -----------------------------------------------------------------------------
const PILOTOS := {
	"homem": {"corpo": "piloto_homem", "busto": "piloto_homem", "ala_nome": "Caio Moreno"},
	"mulher": {"corpo": "piloto_mulher", "busto": "piloto_mulher", "ala_nome": "Ayla Moreno"},
}
const NOME_PADRAO := "Duarte"


func piloto() -> String:
	var p := str(progresso.get("piloto", "homem"))
	return p if PILOTOS.has(p) else "homem"


## Gênero do ala (o personagem secundário): sempre o oposto do protagonista.
func ala() -> String:
	return "mulher" if piloto() == "homem" else "homem"


func nome_piloto() -> String:
	var n := str(progresso.get("nome", "")).strip_edges()
	return n if n != "" else NOME_PADRAO


func nome_ala() -> String:
	return str(PILOTOS[ala()]["ala_nome"])


## Texto cru de cada texto exibido por txt(): a Voz fala o cru (sem o nome digitado).
var txt_cru: Dictionary = {}


## Texto da história:
##   {NOME} -> nome digitado pelo jogador      {ALA} -> nome do ala
##   {masc|fem} -> forma do gênero do protagonista
##   [masc|fem] -> forma do gênero do ala
func txt(s: String) -> String:
	var cru := s
	s = s.replace("{NOME}", nome_piloto()).replace("{ALA}", nome_ala())
	s = _genero(s, "\\{([^{}|]*)\\|([^{}|]*)\\}", piloto() == "mulher")
	s = _genero(s, "\\[([^\\[\\]|]*)\\|([^\\[\\]|]*)\\]", ala() == "mulher")
	if txt_cru.size() > 600:
		txt_cru.clear()
	txt_cru[s] = cru
	return s


func _genero(s: String, padrao: String, fem: bool) -> String:
	var re := RegEx.new()
	re.compile(padrao)
	var saida := ""
	var ini := 0
	for m in re.search_all(s):
		saida += s.substr(ini, m.get_start() - ini) + (m.get_string(2) if fem else m.get_string(1))
		ini = m.get_end()
	return saida + s.substr(ini)


func tem_save() -> bool:
	return not slots.is_empty()


## Novo jogo do Modo História: cria um jogo salvo novo (os outros continuam).
func novo_jogo() -> void:
	var agora := int(Time.get_unix_time_from_system())
	var id := "s%d" % Time.get_ticks_usec() if slots.has("s%d" % agora) else "s%d" % agora
	progresso = _progresso_vazio()
	progresso["criado"] = agora
	progresso["atualizado"] = agora
	slots[id] = progresso
	slot_atual = id
	# guarda só os MAX_SLOTS mais recentes
	var ids := lista_slots()
	while ids.size() > MAX_SLOTS:
		slots.erase(ids.pop_back())
	salvar()


## Ids dos jogos salvos, do mais recente para o mais antigo.
func lista_slots() -> Array:
	var ids: Array = slots.keys()
	ids.sort_custom(func(a, b) -> bool:
		return int((slots[a] as Dictionary).get("atualizado", 0)) > int((slots[b] as Dictionary).get("atualizado", 0)))
	return ids


func carregar_slot(id: String) -> void:
	if not slots.has(id):
		return
	slot_atual = id
	progresso = slots[id]
	for chave in _progresso_vazio():
		if not progresso.has(chave):
			progresso[chave] = _progresso_vazio()[chave]
	salvar()


## Continua o jogo salvo mais recente.
func continuar_ultimo() -> void:
	var ids := lista_slots()
	if ids.is_empty():
		return
	carregar_slot(str(ids[0]))
	ir_para_navegacao("")


func apagar_slot(id: String) -> void:
	slots.erase(id)
	if slot_atual == id:
		slot_atual = ""
		progresso = _progresso_vazio()
	salvar()


## Resumo de um jogo salvo para a tela de título.
func resumo_slot(id: String) -> Dictionary:
	var p: Dictionary = slots.get(id, {})
	var concl: Array = p.get("concluidos", [])
	var genero := str(p.get("piloto", "homem"))
	var nome := str(p.get("nome", "")).strip_edges()
	if nome == "":
		nome = NOME_PADRAO
	# próximo objetivo: primeira fase liberada e não concluída
	var proximo := ""
	for f in GameData.ORDEM:
		if concl.has(f):
			continue
		var req := GameData.requisito(f)
		if req == "" or concl.has(req):
			proximo = f
			if not GameData.em_breve(f):
				break
	var ultima := str(p.get("ultima_fase", ""))
	var onde := ""
	if ultima != "" and not concl.has(ultima):
		onde = GameData.nome_de(ultima)
	elif proximo != "":
		onde = GameData.nome_de(proximo)
	else:
		onde = "Campanha concluída"
	return {
		"nome": nome, "piloto": genero, "ala": str(PILOTOS["mulher" if genero == "homem" else "homem"]["ala_nome"]),
		"concluidas": concl.size(), "total": GameData.ORDEM.size(),
		"ultima": ultima, "ultima_concluida": concl.has(ultima), "onde": onde, "proximo": proximo,
		"data": data_curta(int(p.get("atualizado", 0))), "pontos": _soma_recordes(p),
	}


func _soma_recordes(p: Dictionary) -> int:
	var t := 0
	for k in (p.get("recordes", {}) as Dictionary):
		t += int(p["recordes"][k])
	return t


## "08/12 21:04" no fuso do computador.
static func data_curta(unix: int) -> String:
	if unix <= 0:
		return ""
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	var d := Time.get_datetime_dict_from_unix_time(unix + bias * 60)
	return "%02d/%02d/%04d %02d:%02d" % [d["day"], d["month"], d["year"], d["hour"], d["minute"]]


## Placar do Modo Arcade: só pontuação. Devolve a posição (1..TAM_PLACAR) ou 0.
func registrar_placar_arcade(pontos: int, fases: int) -> int:
	if pontos <= 0:
		return 0
	var placar: Array = geral["placar_arcade"]
	var item := {"pontos": pontos, "fases": fases, "data": int(Time.get_unix_time_from_system())}
	var pos := placar.size()
	for i in placar.size():
		if pontos > int((placar[i] as Dictionary)["pontos"]):
			pos = i
			break
	if pos >= TAM_PLACAR:
		return 0
	placar.insert(pos, item)
	while placar.size() > TAM_PLACAR:
		placar.pop_back()
	salvar()
	return pos + 1


func placar_arcade() -> Array:
	return geral["placar_arcade"]


## --teste_saves: confere jogos salvos e placar (sem tela).
func _teste_saves() -> void:
	slots.clear()
	slot_atual = ""
	geral = {"recordes": {}, "placar_arcade": []}
	novo_jogo()
	progresso["piloto"] = "mulher"
	progresso["nome"] = "Lívia"
	registrar_conclusao("neridia", 12000)
	progresso["ultima_fase"] = "verdania"
	salvar()
	var a := slot_atual
	await get_tree().create_timer(1.1).timeout
	novo_jogo()
	progresso["nome"] = "Rafa"
	salvar()
	print("SLOTS ", lista_slots().size(), " atual=", nome_piloto())
	for id in lista_slots():
		print("  ", resumo_slot(str(id)))
	carregar_slot(a)
	print("CARREGADO ", nome_piloto(), " ", piloto(), " concluidos=", progresso["concluidos"])
	novo_arcade()
	arcade["pontos"] = 54321
	print("PLACAR pos=", _fechar_placar(), " ", placar_arcade())
	novo_arcade()
	arcade["pontos"] = 99999
	print("PLACAR pos=", _fechar_placar(), " ", placar_arcade().size())
	registrar_recorde("arcade_total", 99999)
	print("REC geral=", recorde("arcade_total"), " no slot? ", (progresso["recordes"] as Dictionary).has("arcade_total"))
	# recarrega do disco
	slots.clear()
	geral = {"recordes": {}, "placar_arcade": []}
	carregar()
	print("RECARREGADO slots=", slots.size(), " atual=", nome_piloto(), " placar=", placar_arcade().size())
	apagar_slot(a)
	print("APAGADO slots=", slots.size())
	get_tree().quit()


## Recordes do Arcade e da Aventura são do jogo, não de um piloto.
static func _recorde_geral(id: String) -> bool:
	return id.begins_with("arcade") or id == "aventura"


func concluido(id: String) -> bool:
	if aventura_ativa:
		return false  # no simulador não há missão a cumprir
	if arcade_ativo:
		return (arcade.get("concluidas", []) as Array).has(id)
	return (progresso["concluidos"] as Array).has(id)


func desbloqueado(id: String) -> bool:
	if aventura_ativa:
		return true  # no simulador está tudo aberto
	if arcade_ativo:
		return liberado_na_historia(id)  # o mapa do arcade é o mapa da história
	var req := GameData.requisito(id)
	return req == "" or concluido(req)


# -----------------------------------------------------------------------------
#  Progressão: o MODO HISTÓRIA libera tudo
#  Planetas, rotas, peças do hangar e as naves saem da campanha. Os outros
#  modos usam o que a história já abriu:
#   - ARCADE: o mapa é o mesmo da história; só dá para jogar as fases já
#     abertas em algum jogo salvo (Nerídia, a primeira missão, sempre está).
#   - AVENTURA (exceção): é o simulador da TEG — vem com tudo liberado
#     (mapa, incursões livres e todas as peças do hangar, num inventário
#     próprio) e não mexe em nada dos jogos salvos.
#   - HANGAR: cada piloto (jogo salvo) tem o seu; as peças pedem missões
#     concluídas por aquele piloto e materiais das fases dele.
# -----------------------------------------------------------------------------
## Fases concluídas em qualquer jogo salvo do Modo História.
func concluidos_historia() -> Array:
	var todos: Array = []
	for id in slots:
		for f in (slots[id] as Dictionary).get("concluidos", []):
			if not todos.has(f):
				todos.append(f)
	return todos


## A fase já está aberta na história (o requisito foi concluído em algum jogo salvo)?
func liberado_na_historia(id: String) -> bool:
	var req := GameData.requisito(id)
	return req == "" or concluidos_historia().has(req)


func aventura_liberada() -> bool:
	return true  # o simulador está sempre aberto


## Carrega o piloto do jogo salvo mais recente (a nave dele vai para o Arcade
## e para o Aventura). Devolve o nome do piloto, ou "" se não há jogo salvo.
func usar_piloto_mais_recente() -> String:
	var ids := lista_slots()
	if ids.is_empty():
		return ""
	if slot_atual != str(ids[0]):
		carregar_slot(str(ids[0]))
	return nome_piloto()


## Último planeta libertado na história ("" se nenhum).
func ultimo_planeta_libertado() -> String:
	var feitos := concluidos_historia()
	var ultimo := ""
	for f in GameData.ORDEM:
		if feitos.has(f) and GameData.PLANETAS.has(f):
			ultimo = f
	return ultimo


func recorde(id: String) -> int:
	if _recorde_geral(id):
		return int((geral["recordes"] as Dictionary).get(id, 0))
	return int((progresso["recordes"] as Dictionary).get(id, 0))


func registrar_conclusao(id: String, pontos: int) -> bool:
	var novo_recorde := pontos > recorde(id)
	if not concluido(id):
		(progresso["concluidos"] as Array).append(id)
	if novo_recorde:
		(progresso["recordes"] as Dictionary)[id] = pontos
	salvar()
	return novo_recorde


## Recorde sem marcar como concluído (Modo Aventura).
func registrar_recorde(id: String, pontos: int) -> bool:
	if pontos <= recorde(id):
		return false
	if _recorde_geral(id):
		(geral["recordes"] as Dictionary)[id] = pontos
		salvar()
		return true
	(progresso["recordes"] as Dictionary)[id] = pontos
	salvar()
	return true


func salvar() -> void:
	var f := FileAccess.open(CAMINHO_SAVE, FileAccess.WRITE)
	if f == null:
		push_warning("Não foi possível salvar o progresso.")
		return
	if slot_atual != "":
		progresso["atualizado"] = int(Time.get_unix_time_from_system())
		slots[slot_atual] = progresso
	f.store_string(JSON.stringify({"versao": 2, "config": config, "slot": slot_atual, "slots": slots, "geral": geral}, "\t"))


func carregar() -> void:
	if not FileAccess.file_exists(CAMINHO_SAVE):
		return
	var dados: Variant = JSON.parse_string(FileAccess.get_file_as_string(CAMINHO_SAVE))
	if not dados is Dictionary:
		return
	var d := dados as Dictionary
	if d.get("slots") is Dictionary:
		slots = d["slots"]
		if d.get("geral") is Dictionary:
			for chave in (d["geral"] as Dictionary):
				geral[chave] = d["geral"][chave]
		var s_id := str(d.get("slot", ""))
		if slots.has(s_id):
			slot_atual = s_id
			progresso = slots[s_id]
			for chave in _progresso_vazio():
				if not progresso.has(chave):
					progresso[chave] = _progresso_vazio()[chave]
	elif d.get("progresso") is Dictionary:
		# save antigo (um só jogo): vira o primeiro jogo salvo
		var p := d["progresso"] as Dictionary
		for chave in p:
			progresso[chave] = p[chave]
		var recs: Dictionary = progresso.get("recordes", {})
		for k in recs.keys():
			if _recorde_geral(str(k)):
				geral["recordes"][k] = recs[k]
				recs.erase(k)
		if (progresso["concluidos"] as Array).size() > 0 or str(progresso.get("nome", "")) != "":
			var agora := int(Time.get_unix_time_from_system())
			progresso["criado"] = agora
			progresso["atualizado"] = agora
			slot_atual = "s%d" % agora
			slots[slot_atual] = progresso
	if d.get("config") is Dictionary:
		var c := d["config"] as Dictionary
		for chave in c:
			config[chave] = c[chave]


# -----------------------------------------------------------------------------
#  Vídeo / áudio
# -----------------------------------------------------------------------------
func qualidade() -> int:
	return clampi(int(config["qualidade"]), 0, 3)


func nome_qualidade() -> String:
	if qualidade_automatica():
		return "Automática (%s)" % NOMES_QUALIDADE[qualidade()]
	return NOMES_QUALIDADE[qualidade()]


## Automática: o jogo escolhe pela placa de vídeo e rebaixa sozinho se pesar.
func qualidade_automatica() -> bool:
	return bool(config.get("qualidade_auto", true))


## Ordem do botão: Automática -> Baixa -> Média -> Alta -> Ultra -> Automática.
func ciclar_qualidade() -> void:
	if qualidade_automatica():
		config["qualidade_auto"] = false
		config["qualidade"] = 0
	elif qualidade() >= 3:
		config["qualidade_auto"] = true
		config["qualidade"] = qualidade_pela_placa()
	else:
		config["qualidade"] = qualidade() + 1
	cortes.clear()
	aplicar_qualidade_viewport()
	_reaplicar_ambientes()
	salvar()
	qualidade_mudou.emit()


## Escolha automática pela placa de vídeo (como os jogos grandes fazem na
## primeira execução). As formas dos modelos são as mesmas em todas as
## qualidades: muda só resolução 3D, sombras, efeitos de tela e densidade.
func qualidade_pela_placa() -> int:
	if not renderizador_vulkan():
		return 0
	var tipo := RenderingServer.get_video_adapter_type()
	if tipo == RenderingDevice.DEVICE_TYPE_CPU or tipo == RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU:
		return 0
	var n := RenderingServer.get_video_adapter_name().to_lower()
	var q := -1
	var faixas := [
		[3, "rtx\\s*(40[6-9]0|50[6-9]0|30[7-9]0|3060\\s*ti|2080)|rx\\s*(6[7-9]\\d0|7[7-9]\\d0|90[67]0)|arc\\s*b5[78]0"],
		[2, "rtx\\s*(20[67]0|3060|3050|4050)|gtx\\s*(16[56]0|10[78]0)|rx\\s*(5[67]00|6[56]00|7600)|arc\\s*a7|radeon\\s*(780m|890m|8060s)"],
		[1, "gtx\\s*(1060|1650|9[78]0)|rtx\\s*2050|rx\\s*(4[78]0|5[789]0|5500|64\\d0|65\\d0)|arc\\s*a[35]|radeon\\s*(680m|760m|880m)|mx\\s*5"],
		[0, "gtx\\s*(1050|1030|9[56]0|7\\d0)|rx\\s*(5[45]0|460)|mx\\s*[1-4]|uhd|iris|hd graphics|vega|radeon\\(tm\\) graphics"],
	]
	for f in faixas:
		var re := RegEx.new()
		re.compile(str(f[1]))
		if re.search(n) != null:
			q = int(f[0])
			break
	if q < 0:
		q = 0 if tipo == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else 1
	# placas de notebook rendem menos que as de mesa com o mesmo nome
	if q > 0 and ("laptop" in n or "mobile" in n or "max-q" in n):
		q -= 1
	return q


## Na primeira execução (ou ao trocar de placa) escolhe a qualidade sozinho.
func _detectar_qualidade() -> void:
	# testes: --qualidade=0..3 força uma qualidade; capturas não mexem no salvo
	if args.has("qualidade"):
		config["qualidade"] = clampi(int(args["qualidade"]), 0, 3)
		config["qualidade_auto"] = false
		return
	if args.has("captura") or not qualidade_automatica():
		return
	var placa := RenderingServer.get_video_adapter_name()
	if str(config.get("qualidade_placa", "")) == placa:
		return
	config["qualidade"] = qualidade_pela_placa()
	config["qualidade_placa"] = placa
	print("Placa de vídeo: %s -> qualidade %s" % [placa, NOMES_QUALIDADE[qualidade()]])
	salvar()


## Multiplicador de densidade para decoração e partículas (perto de 1 em
## todas as qualidades: o cenário fica o mesmo, só um pouco mais ralo no Baixa).
func densidade() -> float:
	return [0.75, 0.9, 1.0, 1.2][qualidade()]


func sombras_ativas() -> bool:
	return qualidade() >= 1


func aplicar_qualidade_viewport() -> void:
	var vp := get_viewport()
	var q := qualidade()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if vp.msaa_3d == Viewport.MSAA_DISABLED else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_debanding = q >= 2
	# LOD fixo: as formas dos modelos são as mesmas em qualquer qualidade
	vp.mesh_lod_threshold = 1.0
	vp.positional_shadow_atlas_size = [1024, 2048, 2048, 4096][q]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 2048, 4096][q], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][q])
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW][q])
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var sem := str(args.get("sem", ""))
	if "msaa" in sem:
		vp.msaa_3d = Viewport.MSAA_DISABLED
	if "sombra" in sem:
		RenderingServer.directional_shadow_atlas_set_size(256, true)
	_aplicar_escala()


# -----------------------------------------------------------------------------
#  Resolução do 3D: o 3D é desenhado no máximo em Full HD (1080 linhas; 1440
#  no Ultra) e ampliado com FSR — em monitores 1440p/4K isso corta o custo
#  pela metade ou mais, e a interface continua nítida na resolução da tela.
#  Resolução dinâmica: mede o tempo da placa de vídeo e baixa a escala quando
#  passa do orçamento de 60 quadros; se nem a escala mínima segura, desliga
#  efeitos caros (governador de qualidade) até ficar liso.
# -----------------------------------------------------------------------------
var _escala_din := 1.0
## A resolução dinâmica não desce além disto: abaixo fica borrado. Se ainda
## pesar, o governador desliga efeitos (névoa volumétrica, SSR, SSIL...).
const ESCALA_DIN_MIN := 0.8
var _gpu_soma := 0.0
var _gpu_n := 0
var _gpu_janela := 0.0
var _gpu_ultima := 0.0
var _seg_desde_troca := 99.0
var _seg_pesado := 0.0
## Efeitos desligados pelo governador nesta sessão (volumetrica, ssao, msaa, sombras, glow).
var cortes: Dictionary = {}


func _escala_base() -> float:
	var q := qualidade()
	# a nitidez vem primeiro: mesmo no Baixa o 3D fica perto da resolução da
	# tela (quem cede antes são os efeitos caros, pelo governador)
	var base: float = [0.86, 0.93, 1.0, 1.0][q]
	var linhas := float(get_viewport().get_visible_rect().size.y)
	var janela := DisplayServer.window_get_size()
	if janela.y > 0:
		linhas = float(janela.y)
	var teto := 1440.0 if q >= 3 else 1080.0
	if linhas > teto:
		base *= teto / linhas
	return base


func _aplicar_escala() -> void:
	var vp := get_viewport()
	var e := clampf(_escala_base() * _escala_din, 0.67, 1.0)
	# trocar a escala realoca os buffers: só troca quando muda de verdade
	if absf(vp.scaling_3d_scale - e) < 0.005:
		return
	vp.scaling_3d_scale = e
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if e < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.fsr_sharpness = 0.15


func _resolucao_dinamica(delta: float) -> void:
	_seg_desde_troca += delta
	if not bool(config.get("res_dinamica", true)) or args.has("captura") or not renderizador_vulkan():
		return
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	if gpu <= 0.0:
		return
	_gpu_soma += gpu
	_gpu_n += 1
	_gpu_janela += delta
	if _gpu_janela < 0.75 or _em_transicao:
		return
	var media := _gpu_soma / _gpu_n
	_gpu_ultima = media
	_gpu_soma = 0.0
	_gpu_n = 0
	var janela := _gpu_janela
	_gpu_janela = 0.0
	# orçamento: 60 quadros = 16,7 ms; mira em ~13 ms para sobrar folga
	var antes := _escala_din
	if media > 15.0 and _seg_desde_troca > 1.5:
		_escala_din = maxf(ESCALA_DIN_MIN, _escala_din - (0.1 if media > 22.0 else 0.05))
	elif media < 9.5 and _escala_din < 1.0 and _seg_desde_troca > 4.0:
		_escala_din = minf(1.0, _escala_din + 0.06)
	if absf(antes - _escala_din) > 0.001:
		_seg_desde_troca = 0.0
		_aplicar_escala()
	# governador: escala no mínimo e ainda pesado por 3 s -> corta um efeito
	if media > 16.0 and _escala_din <= ESCALA_DIN_MIN + 0.01:
		_seg_pesado += janela
		if _seg_pesado > 3.0:
			_seg_pesado = 0.0
			_cortar_efeito()
	else:
		_seg_pesado = 0.0


func _cortar_efeito() -> void:
	for efeito in ["volumetrica", "ssr", "ssil", "msaa", "ssao", "sombras_suaves", "glow"]:
		if not cortes.has(efeito):
			cortes[efeito] = true
			print("Desempenho: desligando ", efeito)
			if efeito == "msaa":
				get_viewport().msaa_3d = Viewport.MSAA_DISABLED
				get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			elif efeito == "sombras_suaves":
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
				RenderingServer.directional_shadow_atlas_set_size(1024, true)
			_reaplicar_ambientes()
			_escala_din = 0.92
			_aplicar_escala()
			# na qualidade automática, a placa "ensina" o jogo: se precisou
			# cortar dois efeitos, a próxima sessão já começa um nível abaixo
			if qualidade_automatica() and cortes.size() >= 2 and qualidade() > 0:
				config["qualidade"] = qualidade() - 1
				salvar()
				print("Desempenho: qualidade automática rebaixada para ", NOMES_QUALIDADE[qualidade()])
			return


func _reaplicar_ambientes() -> void:
	for n in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var we := n as WorldEnvironment
		if we.environment:
			ajustar_ambiente(we.environment)


func renderizador_vulkan() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


## Liga/desliga os efeitos caros do Environment de acordo com a qualidade.
## As fases marcam o que querem com metadados ("quer_volumetrica", "quer_ssr").
func ajustar_ambiente(env: Environment) -> void:
	var q := qualidade()
	env.glow_enabled = true
	env.ssao_enabled = q >= 1
	env.ssil_enabled = q >= 3
	env.ssr_enabled = q >= 2 and bool(env.get_meta("quer_ssr", false))
	env.volumetric_fog_enabled = q >= 2 and bool(env.get_meta("quer_volumetrica", false))
	if cortes.has("volumetrica"):
		env.volumetric_fog_enabled = false
	if cortes.has("ssr"):
		env.ssr_enabled = false
	if cortes.has("ssil"):
		env.ssil_enabled = false
	if cortes.has("ssao"):
		env.ssao_enabled = false
	if cortes.has("glow"):
		env.glow_enabled = false
	# névoa comum compensa quando a volumétrica está desligada
	if env.get_meta("quer_volumetrica", false) and not env.volumetric_fog_enabled and not env.fog_enabled:
		env.fog_enabled = true
		env.fog_density = maxf(env.fog_density, env.volumetric_fog_density * 0.35)
	# testes de desempenho: --sem=vol,ssao,ssr,glow
	var sem := str(args.get("sem", ""))
	if "vol" in sem:
		env.volumetric_fog_enabled = false
	if "ssao" in sem:
		env.ssao_enabled = false
	if "ssr" in sem:
		env.ssr_enabled = false
	if "glow" in sem:
		env.glow_enabled = false


func alternar_tela_cheia() -> void:
	config["tela_cheia"] = not bool(config["tela_cheia"])
	aplicar_janela()
	salvar()


func aplicar_janela() -> void:
	if args.has("captura"):
		return
	if bool(config["tela_cheia"]):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func aplicar_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(float(config["volume"]), 0.0001, 1.0)))
	Musica.aplicar_volumes(config)


func ciclar_volume() -> void:
	var v := float(config["volume"]) + 0.2
	if v > 1.01:
		v = 0.0
	config["volume"] = snappedf(v, 0.1)
	aplicar_volume()
	salvar()


# -----------------------------------------------------------------------------
#  Controles
# -----------------------------------------------------------------------------
func _configurar_controles() -> void:
	_acao("mover_esquerda", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_acao("mover_direita", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_acao("mover_cima", [KEY_W, KEY_UP], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_LEFT_Y, -1.0]])
	_acao("mover_baixo", [KEY_S, KEY_DOWN], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_LEFT_Y, 1.0]])
	_acao("atirar", [KEY_SPACE, KEY_J], [JOY_BUTTON_A], [], [MOUSE_BUTTON_LEFT])
	_acao("bomba", [KEY_B, KEY_K], [JOY_BUTTON_B], [], [MOUSE_BUTTON_RIGHT])
	_acao("girar_esquerda", [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER])
	_acao("girar_direita", [KEY_E], [JOY_BUTTON_RIGHT_SHOULDER])
	_acao("turbo", [KEY_SHIFT], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_acao("freio", [KEY_CTRL, KEY_C], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_acao("interagir", [KEY_F, KEY_ENTER], [JOY_BUTTON_Y])
	_acao("proximo_alvo", [KEY_TAB], [JOY_BUTTON_X])
	_acao("piloto_auto", [KEY_R], [JOY_BUTTON_RIGHT_STICK])
	_acao("pausar", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START])
	_acao("camera", [KEY_V], [JOY_BUTTON_BACK])
	_acao("nomes", [KEY_N], [JOY_BUTTON_LEFT_STICK])
	# ficha do fliperama (modo crédito): tecla 5 / Insert, ou botão extra do gabinete
	_acao("ficha", [KEY_5, KEY_INSERT], [JOY_BUTTON_MISC1, JOY_BUTTON_GUIDE])
	# menus: garante analógico + d-pad + A/B do controle (gabinete só com joystick)
	_acao("ui_left", [], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_acao("ui_right", [], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_acao("ui_up", [], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_LEFT_Y, -1.0]])
	_acao("ui_down", [], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_LEFT_Y, 1.0]])
	_acao("ui_accept", [], [JOY_BUTTON_A])
	_acao("ui_cancel", [], [JOY_BUTTON_B])


func _acao(nome: String, teclas: Array, botoes: Array = [], eixos: Array = [], mouse: Array = []) -> void:
	if not InputMap.has_action(nome):
		InputMap.add_action(nome, 0.3)
	elif nome.begins_with("ui_"):
		InputMap.action_set_deadzone(nome, 0.5)
	for k in teclas:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(nome, e)
	for b in botoes:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		InputMap.action_add_event(nome, e)
	for par in eixos:
		var e := InputEventJoypadMotion.new()
		e.axis = par[0]
		e.axis_value = par[1]
		InputMap.action_add_event(nome, e)
	for m in mouse:
		var e := InputEventMouseButton.new()
		e.button_index = m
		InputMap.action_add_event(nome, e)


func _ler_argumentos() -> void:
	for a in OS.get_cmdline_user_args():
		var s := str(a).trim_prefix("--")
		var partes := s.split("=", true, 1)
		args[partes[0]] = partes[1] if partes.size() > 1 else "1"

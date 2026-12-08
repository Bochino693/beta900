class_name FaseRotaGlacial
extends FaseEspaco
## =============================================================================
##  CORREDOR GELADO — a rota de Ígnea a Glacialis.
##  Um rio de cometas atravessa uma nebulosa azul-gelo: cabeças de rocha e
##  gelo facetado com caudas que fluem todas para longe da estrela, poeira de
##  gelo, estilhaços flutuando e a batalha entre a TEG e a Armada Suprema ao
##  redor. Cometas-kamikaze e caças da Armada guardam o caminho.
##  Chefe: o COMETA-FORTALEZA da Armada Suprema.
## =============================================================================

var _rios: Array = []
var _dir_cauda := Vector3(0.6, -0.1, 0.8)
var _mat_cauda_rio: ShaderMaterial
var _mat_cauda_miolo: ShaderMaterial
var _mat_coma: ShaderMaterial
var _batalha: Node3D
var _ceu_mat: ShaderMaterial
var _clarao := 0.0


func _tipos_para_aquecer() -> Array:
	return ["cometa", "caca", "drone", "mina_espacial", "sentinela", "estilhaco_gelo"]


func _configurar_ambiente() -> void:
	super()
	variante = "gelo"
	# nebulosa azul-gelo com faixas violeta
	_ceu_mat = Shaders.material("ceu_espaco", {
		"cor_nebula_a": Color(0.1, 0.55, 0.9),
		"cor_nebula_b": Color(0.45, 0.3, 1.0),
		"intensidade_nebula": 1.3,
		"brilho_estrelas": 1.3,
		"eixo_galaxia": Vector3(-0.4, 1.0, 0.15),
		"semente": Vector3(6.0, 2.0, 8.0),
		"mostrar_sol": 1.0,
	})
	ambiente.sky.sky_material = _ceu_mat
	ambiente.ambient_light_color = Color(0.3, 0.45, 0.65)
	ambiente.ambient_light_energy = 0.55
	ambiente.fog_enabled = true
	ambiente.fog_light_color = Color(0.08, 0.18, 0.3)
	ambiente.fog_density = 0.0011
	ambiente.fog_sky_affect = 0.0
	ambiente.volumetric_fog_density = 0.0018
	ambiente.volumetric_fog_albedo = Color(0.35, 0.55, 0.78)
	ambiente.volumetric_fog_emission = Color(0.0, 0.015, 0.035)
	ambiente.volumetric_fog_length = 170.0
	ambiente.set_meta("quer_volumetrica", true)
	ambiente.glow_intensity = 1.0
	ambiente.glow_bloom = 0.06
	# estrela fria à esquerda: as caudas dos cometas fluem atravessando a tela
	sol.light_color = Color(0.85, 0.93, 1.0)
	sol.light_energy = 1.9
	sol.rotation_degrees = Vector3(-12, -78, 0)
	planeta_destino.definir_sol(sol.global_transform.basis.z)
	_dir_cauda = (-sol.global_transform.basis.z).normalized()
	_mat_velocidade.set_shader_parameter("cor", Color(0.7, 0.92, 1.0))
	# rochas e gelo do corredor
	_mat_asteroide = Shaders.material("rocha", {"cor_a": Color(0.5, 0.58, 0.68), "cor_b": Color(0.08, 0.1, 0.15), "escala": 0.5,
			"cor_veios": Color(0.45, 0.85, 1.0), "veios": 1.4, "metalico": 0.15})
	_cores_nuvem = [Color(0.08, 0.35, 0.75), Color(0.15, 0.5, 0.85), Color(0.3, 0.2, 0.8), Color(0.05, 0.25, 0.55)]
	_mat_cauda_rio = ModelosGlacialis.mat_cauda(Color(0.4, 0.75, 1.0), 0.4)
	_mat_cauda_miolo = ModelosGlacialis.mat_cauda(Color(0.8, 0.94, 1.0), 0.35, 0.0, 2.0)
	_mat_coma = ModelosGlacialis.mat_halo(Color(0.55, 0.88, 1.0), 0.45)
	# poeira de gelo cintilante
	var po := Efeitos.ambiente_particulas(Color(0.65, 0.9, 1.0, 0.8), 500, Vector3(50, 34, 90), 0.16, Vector3(_dir_cauda.x * 6.0, 0.0, 3.0))
	po.position = Vector3(0, 0, -60)
	trilho.add_child(po)
	# guerra ao redor
	var b := ModelosGlacialis.Batalha.new()
	b.fase = self
	b.espaco = true
	b.n_pares = 3
	b.altura = Vector2(-140.0, 160.0)
	b.raio_min = 180.0
	b.raio_max = 520.0
	b.clarao.connect(_ao_clarao)
	add_child(b)
	_batalha = b


func _ao_clarao(_direcao: Vector3, forca: float) -> void:
	_clarao = maxf(_clarao, forca)


func _physics_process(delta: float) -> void:
	super(delta)
	ModelosGlacialis.depurar_chefe(self, delta)
	# rio de cometas: as bandas derivam devagar na direção das caudas
	var i := _rios.size() - 1
	while i >= 0:
		var n: Variant = _rios[i]
		if not is_instance_valid(n):
			_rios.remove_at(i)
		else:
			(n as Node3D).position += _dir_cauda * 3.0 * delta
		i -= 1
	_clarao = maxf(0.0, _clarao - delta * 1.8)
	ambiente.glow_intensity = 1.0 + _clarao * 0.4


# -----------------------------------------------------------------------------
#  Linha do tempo
# -----------------------------------------------------------------------------
func _radio(d: float, titulo: String, texto: String, dur: float = 9.0) -> void:
	_ev(d, _transmitir.bind(titulo, texto, dur))


func _transmitir(titulo: String, texto: String, dur: float) -> void:
	Game.sfx.tocar("alerta", -14.0, 0.0)
	hud.transmissao(Game.txt(titulo), Game.txt(texto), dur)


func _criar_eventos() -> void:
	_texto(60.0, "Atravesse o Corredor Gelado rumo a Glacialis", UI.COR_PRIMARIA)
	_onda(150.0, "drone", "v", 5)
	_onda(280.0, "cometa", "kamikaze", 3)
	_radio(360.0, "COMANDO DA TEG — CANAL ABERTO",
			"Tenente {NOME}, o Corredor Gelado é a única passagem para Glacialis. Duas esquadras nossas sumiram lá dentro. Cuidado com os cometas: a Armada os lança contra tudo que se move.", 11.0)
	_chuva_cometas_ev(470.0, 6)
	_aneis_ev(600.0, 5)
	_onda(700.0, "caca", "escolta", 3)
	_onda(830.0, "mina_espacial", "minas", 10)
	_item_ev(900.0, "laser", 0.0, 0.0)
	_onda(980.0, "cometa", "kamikaze", 4)
	_onda(1080.0, "drone", "circulo", 8)
	_texto(1180.0, "Rio de cometas à frente!", Color(0.6, 0.9, 1.0))
	_chuva_cometas_ev(1240.0, 10)
	_onda(1380.0, "estilhaco_gelo", "minas", 10)
	_onda(1480.0, "sentinela", "escolta", 3)
	_item_ev(1560.0, "escudo", 3.0, 0.0)
	_onda(1640.0, "caca", "escolta", 4, {"duracao": 11.0})
	_radio(1720.0, "CAPITÃ SALAZAR — 7ª ESQUADRA DA TEG",
			"...aqui é a Capitã Salazar, da 7ª Esquadra... estamos presos na superfície de Glacialis... se alguém da TEG ouvir: a Armada fechou o corredor com uma fortaleza dentro de um cometa...", 10.0)
	_onda(1820.0, "drone", "cruzar", 6, {"lado": 1.0})
	_onda(1880.0, "drone", "cruzar", 6, {"lado": -1.0})
	_onda(1980.0, "cometa", "kamikaze", 5)
	_aneis_ev(2080.0, 6)
	_texto(2160.0, "Destroços de uma esquadra da TEG", UI.COR_DESTAQUE)
	_onda(2220.0, "mina_espacial", "minas", 14)
	_item_ev(2300.0, "bomba", 0.0, 0.0)
	_chuva_cometas_ev(2380.0, 12)
	_onda(2520.0, "caca", "escolta", 4)
	_onda(2640.0, "drone", "v", 9)
	_onda(2760.0, "cometa", "kamikaze", 6)
	_item_ev(2840.0, "laser", 0.0, 0.0)
	_onda(2920.0, "sentinela", "escolta", 4)
	_chuva_cometas_ev(3020.0, 16)
	_onda(3160.0, "estilhaco_gelo", "minas", 12)
	_onda(3260.0, "drone", "circulo", 10)
	_onda(3380.0, "caca", "escolta", 5, {"duracao": 12.0})
	_texto(3480.0, "Um cometa gigante muda de rota... é uma fortaleza!", UI.COR_PERIGO)
	_onda(3520.0, "cometa", "kamikaze", 6)
	_item_ev(3640.0, "escudo", 0.0, 0.0)
	_item_ev(3680.0, "bomba", 4.0, 2.0)


func _chuva_cometas_ev(d: float, n: int) -> void:
	_ev(d, _chuva_cometas.bind(n))


## Cometas que cruzam o caminho seguindo o rio (destrutíveis).
func _chuva_cometas(n: int) -> void:
	hud.aviso("CHUVA DE COMETAS!", Color(0.6, 0.9, 1.0), 2.0)
	Game.sfx.tocar("alerta", -10.0, 0.0)
	var lado := -signf(_dir_cauda.x + 0.001)
	for i in n:
		var s := rng.randf_range(1.0, 2.2)
		var z := trilho.position.z - rng.randf_range(170.0, 360.0)
		var pos := Vector3(lado * rng.randf_range(45.0, 80.0), rng.randf_range(-12.0, 12.0), z)
		var vis := ModelosGlacialis.cometa(rng.randi() % 3, true, s)
		vis.basis = Basis.looking_at(-_dir_cauda, Vector3.UP)
		var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(s * 1.1)], self, 4.0 if s < 1.6 else 9.0, 18.0 + s * 4.0)
		o.deriva = Vector3(-lado * rng.randf_range(13.0, 22.0), rng.randf_range(-2.0, 2.0), rng.randf_range(0.0, 8.0))
		o.pontos = 60 if s < 1.6 else 160
		o.set_meta("temporario", true)
		get_tree().create_timer(15.0, false).timeout.connect(o.queue_free)


func _criar_chefe() -> Chefe:
	var c := Chefe.new()
	c.tipo = "cometa_fortaleza"
	return c


# -----------------------------------------------------------------------------
#  Cenário procedural
# -----------------------------------------------------------------------------
func _multi_peca(raiz: Node3D, peca: String, transforms: Array, mapa: Dictionary, alcance: float = 520.0) -> void:
	if transforms.is_empty():
		return
	var h := ModelosGlacialis.hd()
	var p := peca + "__"
	for nome in h:
		var s := String(nome)
		if s.begins_with(p):
			var campo := s.substr(p.length())
			_alcance(multimesh(raiz, h[nome], ModelosGlacialis.material(str(mapa.get(campo, campo))), transforms, [], false), alcance)


func _alcance(mm: GeometryInstance3D, alcance: float) -> void:
	mm.visibility_range_end = alcance
	mm.visibility_range_end_margin = alcance * 0.15
	mm.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _gerar_trecho(raiz: Node3D, z0: float, z1: float, indice: int) -> void:
	var r := rng_trecho(indice)
	var dens := Game.densidade()
	var base_cauda := Basis.looking_at(-_dir_cauda, Vector3.UP)
	# --- o rio de cometas: uma banda inclinada de cometas que atravessa a cena
	var rio := Node3D.new()
	raiz.add_child(rio)
	_rios.append(rio)
	var cabecas := [[], [], []]
	var caudas: Array = []
	var comas: Array = []
	var y_rio := sin(float(indice) * 0.31) * 50.0 + 25.0
	for i in int(16 * dens) + 4:
		var x := r.randf_range(-420.0, 420.0)
		var y := y_rio + x * 0.12 + r.randf_range(-55.0, 55.0)
		if absf(x) < 40.0 and absf(y) < 28.0:
			y += 50.0 * signf(y + 0.01)
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(2.0, 6.5) * (1.0 + absf(x) / 220.0)
		var pos := Vector3(x, y, z)
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)) * Basis.from_scale(Vector3.ONE * s)
		(cabecas[r.randi() % 3] as Array).append(Transform3D(b, pos))
		var comp := r.randf_range(9.0, 18.0)
		caudas.append(Transform3D(base_cauda * Basis.from_scale(Vector3(s * 0.7, s * 0.7, s * comp / 16.0)), pos))
		comas.append(Transform3D(Basis.from_scale(Vector3.ONE * s * 4.5), pos))
	for v in 3:
		_multi_peca(rio, "cometa%d" % v, cabecas[v], {"rocha": "rocha_cometa", "gelo": "gelo_criatura"}, 700.0)
	_alcance(multimesh(rio, ModelosGlacialis.malha_cauda(0.75, 2.6, 16.0), _mat_cauda_rio, caudas, [], false), 700.0)
	_alcance(multimesh(rio, ModelosGlacialis.malha_cauda(0.4, 1.1, 9.0), _mat_cauda_miolo, caudas, [], false), 700.0)
	_alcance(multimesh(rio, Modelos.quad(), _mat_coma, comas, [], false), 700.0)
	# --- estilhaços de gelo e blocos à deriva (longe do caminho)
	var blocos := [[], [], []]
	var cristais := [[], []]
	for i in int(22 * dens) + 4:
		var x := r.randf_range(-300.0, 300.0)
		var y := r.randf_range(-150.0, 150.0)
		if absf(x) < 34.0 and absf(y) < 24.0:
			x += signf(x + 0.01) * 44.0
		var z := r.randf_range(z1, z0)
		var s := r.randf_range(1.5, 7.0) * (1.0 + absf(x) / 160.0)
		var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)) * Basis.from_scale(Vector3.ONE * s)
		if r.randf() < 0.65:
			(blocos[r.randi() % 3] as Array).append(Transform3D(b, Vector3(x, y, z)))
		else:
			(cristais[r.randi() % 2] as Array).append(Transform3D(b, Vector3(x, y, z)))
	for v in 3:
		_multi_peca(raiz, "bloco%d" % v, blocos[v], {"gelo": "gelo_cenario"})
	for v in 2:
		_multi_peca(raiz, "cristal%d" % v, cristais[v], {"cristal": "cristal_brilho", "gelo": "gelo_cenario"}, 360.0)
	# --- nuvens da nebulosa
	for i in int(2 * dens) + 1:
		var q := MeshInstance3D.new()
		q.mesh = Modelos.quad()
		var cor: Color = _cores_nuvem[r.randi() % _cores_nuvem.size()]
		q.material_override = Modelos.shader_mat("nuvem_nebulosa", {"cor": cor, "intensidade": 0.3})
		var s := r.randf_range(80.0, 180.0)
		q.scale = Vector3(s, s * r.randf_range(0.6, 1.0), 1.0)
		q.position = Vector3(r.randf_range(-220.0, 220.0), r.randf_range(-100.0, 100.0), r.randf_range(z1, z0))
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		raiz.add_child(q)
	# --- destroços congelados de naves da TEG
	if indice % 9 == 4:
		var vis := Node3D.new()
		ModelosGlacialis.encaixar(vis, "destroco_casco", {"metal": "metal_destroco", "escuro": "escuro", "gelo": "gelo_crosta", "luz": "alerta"}, false)
		var lado := -1.0 if r.randf() < 0.5 else 1.0
		vis.position = Vector3(lado * r.randf_range(50.0, 90.0), r.randf_range(-30.0, 30.0), (z0 + z1) * 0.5)
		vis.rotation = Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)
		vis.scale = Vector3.ONE * r.randf_range(1.2, 1.8)
		raiz.add_child(vis)
	# --- obstáculos no caminho: cometas e blocos de gelo
	if not trecho_livre_para_obstaculos(z0):
		return
	if r.randf() < 0.5:
		for i in r.randi_range(1, 3):
			var pos := Vector3(r.randf_range(-limite_x - 2.0, limite_x + 2.0), r.randf_range(limite_y_min - 1.0, limite_y_max + 1.0), r.randf_range(z1, z0))
			if r.randf() < 0.55:
				_bloco(raiz, r, pos)
			else:
				var s := r.randf_range(1.2, 2.4)
				var vis := ModelosGlacialis.cometa(r.randi() % 3, true, s)
				vis.basis = base_cauda
				var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(s * 1.1)], raiz, 4.0 if s < 1.8 else 10.0, 18.0 + s * 4.0)
				o.pontos = 60 if s < 1.8 else 160
	if r.randf() < 0.15:
		_aglomerado_gelo(raiz, r, Vector3(r.randf_range(-12.0, 12.0), r.randf_range(-6.0, 6.0), (z0 + z1) * 0.5))


func _bloco(raiz: Node3D, r: RandomNumberGenerator, pos: Vector3) -> void:
	var s := r.randf_range(2.0, 5.0)
	var vis := Node3D.new()
	ModelosGlacialis.encaixar(vis, "bloco%d" % (r.randi() % 3), {"gelo": "gelo_cenario"}, false)
	vis.scale = Vector3.ONE * s
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(s * 0.75)], raiz, 4.0 if s < 3.5 else 12.0, 15.0 + s * 3.0)
	o.rotacao = Vector3(r.randf_range(-0.6, 0.6), r.randf_range(-0.6, 0.6), r.randf_range(-0.4, 0.4))
	o.pontos = 40 if s < 3.5 else 150


## Drusa de cristais de gelo à deriva (destrutível, vale muitos pontos).
func _aglomerado_gelo(raiz: Node3D, r: RandomNumberGenerator, pos: Vector3) -> void:
	var vis := Node3D.new()
	for i in 3:
		var e := Node3D.new()
		e.rotation = Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)
		e.scale = Vector3.ONE * r.randf_range(1.6, 2.6)
		vis.add_child(e)
		ModelosGlacialis.encaixar(e, "cristal%d" % (i % 2), {"cristal": "cristal_brilho", "gelo": "gelo_cenario"}, false)
	var o := criar_obstaculo(pos, vis, [Obstaculo.esfera(3.4)], raiz, 8.0, 20.0)
	o.rotacao = Vector3(0.3, 0.5, 0.2)
	o.pontos = 400


func _exit_tree() -> void:
	if Game.args.has("depurar"):
		print("DEPURAR rota_glacial d=%.0f estado=%s chefe=%s nos=%d" % [distancia, estado, str(chefe != null and is_instance_valid(chefe)), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])

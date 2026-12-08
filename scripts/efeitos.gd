class_name Efeitos
## =============================================================================
##  Efeitos visuais: explosões, faíscas, fumaça, bolhas e ondas de choque.
##  Uso: Efeitos.explosao(no_pai, posicao, tamanho, tema)
## =============================================================================

static var _processos: Dictionary = {}
static var _malhas: Dictionary = {}
static var _textura: GradientTexture2D


static func explosao(pai: Node, pos: Vector3, tamanho: float = 2.0, tema: String = "") -> void:
	if pai == null or not pai.is_inside_tree():
		return
	var agua := tema == "oceano"
	var cristal := tema == "cristal"
	var gelo := tema == "gelo"
	var cor := Color(1.0, 0.55, 0.15)
	if agua:
		cor = Color(0.55, 0.85, 1.0)
	elif cristal:
		cor = Color(0.72, 0.5, 1.0)
	elif gelo:
		cor = Color(0.6, 0.9, 1.0)
	# bola de fogo (em Cristalis, um clarão prismático violeta e ciano)
	_bola(pai, pos, tamanho, cor, 4.0, 0.5)
	_bola(pai, pos, tamanho * 0.55, Color(0.85, 0.97, 1.0) if (cristal or gelo) else Color(1.0, 0.95, 0.8), 6.0, 0.22)
	var q := Game.densidade()
	_emissor(pai, pos, "faiscas", tamanho, int(28 * q + tamanho * 6))
	if agua:
		_emissor(pai, pos, "bolhas", tamanho, int(24 * q + tamanho * 4))
	elif not cristal and not gelo:
		_emissor(pai, pos, "fumaca", tamanho, int(10 * q + tamanho * 2))
	if tamanho >= 3.0:
		onda_choque(pai, pos, tamanho * 3.5, cor)
	if tamanho >= 2.2 and Game.qualidade() >= 1:
		var luz := OmniLight3D.new()
		luz.light_color = cor
		luz.light_energy = 5.0
		luz.omni_range = tamanho * 9.0
		luz.shadow_enabled = false
		pai.add_child(luz)
		luz.global_position = pos
		var tw := luz.create_tween()
		tw.tween_property(luz, "light_energy", 0.0, 0.5)
		tw.tween_callback(luz.queue_free)


## Faísca de impacto (tiro acertando algo).
static func faisca(pai: Node, pos: Vector3, cor: Color = Color(1.0, 0.8, 0.4)) -> void:
	if pai == null or not pai.is_inside_tree():
		return
	_bola(pai, pos, 0.6, cor, 5.0, 0.12)
	_emissor(pai, pos, "faiscas_peq", 0.6, int(8 * Game.densidade()) + 2)


static func onda_choque(pai: Node, pos: Vector3, raio: float, cor: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Modelos.esfera(32)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := Shaders.material("escudo", {"cor": cor, "intensidade": 2.0})
	mi.material_override = m
	pai.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * 0.5
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * raio * 2.0, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tw.tween_method(_definir_intensidade.bind(m), 2.0, 0.0, 0.6)
	tw.chain().tween_callback(mi.queue_free)


static func _definir_intensidade(valor: float, m: ShaderMaterial) -> void:
	m.set_shader_parameter("intensidade", valor)


static func _bola(pai: Node, pos: Vector3, tamanho: float, cor: Color, energia: float, duracao: float) -> void:
	var bola := MeshInstance3D.new()
	bola.mesh = Modelos.esfera(20)
	bola.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(cor.r * energia, cor.g * energia, cor.b * energia, 1.0)
	bola.material_override = m
	pai.add_child(bola)
	bola.global_position = pos
	bola.scale = Vector3.ONE * tamanho * 0.4
	var tw := bola.create_tween().set_parallel(true)
	tw.tween_property(bola, "scale", Vector3.ONE * tamanho * 2.0, duracao).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, duracao).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(bola.queue_free)


static func _emissor(pai: Node, pos: Vector3, tipo: String, tamanho: float, quantidade: int) -> void:
	var faixa := clampi(int(round(tamanho)), 1, 8)
	var p := GPUParticles3D.new()
	p.process_material = _processo(tipo, faixa)
	p.draw_pass_1 = _malha(tipo, faixa)
	p.amount = maxi(quantidade, 1)
	p.lifetime = {"faiscas": 0.8, "faiscas_peq": 0.35, "fumaca": 1.6, "bolhas": 2.2}[tipo]
	p.one_shot = true
	p.explosiveness = 0.95
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3.ONE * -30.0 * faixa, Vector3.ONE * 60.0 * faixa)
	pai.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


static func _processo(tipo: String, faixa: int) -> ParticleProcessMaterial:
	var chave := "%s%d" % [tipo, faixa]
	if _processos.has(chave):
		return _processos[chave]
	var t := float(faixa)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3 * t
	pm.direction = Vector3.UP
	pm.spread = 180.0
	var g := Gradient.new()
	match tipo:
		"faiscas", "faiscas_peq":
			pm.initial_velocity_min = 6.0 * t
			pm.initial_velocity_max = 22.0 * t
			pm.gravity = Vector3(0, -6, 0)
			pm.damping_min = 3.0 * t
			pm.damping_max = 6.0 * t
			pm.scale_min = 0.5
			pm.scale_max = 1.2
			g.set_color(0, Color(1.0, 0.95, 0.7, 1.0))
			g.set_color(1, Color(1.0, 0.2, 0.05, 0.0))
			g.add_point(0.4, Color(1.0, 0.55, 0.15, 1.0))
		"fumaca":
			pm.initial_velocity_min = 1.5 * t
			pm.initial_velocity_max = 5.0 * t
			pm.gravity = Vector3(0, 1.0, 0)
			pm.damping_min = 1.0
			pm.damping_max = 2.0
			pm.scale_min = 1.0
			pm.scale_max = 2.0
			g.set_color(0, Color(0.35, 0.3, 0.28, 0.7))
			g.set_color(1, Color(0.1, 0.1, 0.1, 0.0))
		"bolhas":
			pm.initial_velocity_min = 2.0 * t
			pm.initial_velocity_max = 9.0 * t
			pm.gravity = Vector3(0, 7.0, 0)
			pm.damping_min = 2.0
			pm.damping_max = 4.0
			pm.scale_min = 0.3
			pm.scale_max = 1.0
			g.set_color(0, Color(0.8, 0.95, 1.0, 0.9))
			g.set_color(1, Color(0.6, 0.9, 1.0, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var curva := Curve.new()
	if tipo == "fumaca":
		curva.add_point(Vector2(0, 0.4))
		curva.add_point(Vector2(1, 1.0))
	else:
		curva.add_point(Vector2(0, 1.0))
		curva.add_point(Vector2(1, 0.1))
	var ct := CurveTexture.new()
	ct.curve = curva
	pm.scale_curve = ct
	_processos[chave] = pm
	return pm


static func _malha(tipo: String, faixa: int) -> QuadMesh:
	var chave := "%s%d" % [tipo, faixa]
	if _malhas.has(chave):
		return _malhas[chave]
	var q := QuadMesh.new()
	var base: float = {"faiscas": 0.35, "faiscas_peq": 0.25, "fumaca": 1.6, "bolhas": 0.35}[tipo]
	q.size = Vector2.ONE * float(base) * (0.6 + faixa * 0.4)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = textura_suave()
	if tipo == "fumaca":
		m.albedo_color = Color(1, 1, 1, 1)
	else:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(4, 4, 4, 1) if tipo != "bolhas" else Color(1.6, 1.6, 1.6, 1)
	q.material = m
	_malhas[chave] = q
	return q


static func textura_suave() -> GradientTexture2D:
	if _textura == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.6))
		_textura = GradientTexture2D.new()
		_textura.gradient = g
		_textura.fill = GradientTexture2D.FILL_RADIAL
		_textura.fill_from = Vector2(0.5, 0.5)
		_textura.fill_to = Vector2(1.0, 0.5)
		_textura.width = 64
		_textura.height = 64
	return _textura


## Partículas de ambiente que acompanham a câmera (neve marinha, pólen, poeira).
static func ambiente_particulas(cor: Color, quantidade: int, caixa: Vector3, tamanho: float, gravidade: Vector3, aditivo: bool = true) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = caixa
	pm.gravity = gravidade
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.6
	pm.spread = 180.0
	pm.scale_min = 0.4
	pm.scale_max = 1.2
	pm.turbulence_enabled = Game.qualidade() >= 2
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 6.0
	var g := Gradient.new()
	g.set_color(0, Color(cor.r, cor.g, cor.b, 0.0))
	g.set_color(1, Color(cor.r, cor.g, cor.b, 0.0))
	g.add_point(0.2, cor)
	g.add_point(0.8, cor)
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE * tamanho
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if aditivo:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = textura_suave()
	m.albedo_color = Color(2, 2, 2, 1) if aditivo else Color(1, 1, 1, 1)
	q.material = m
	p.draw_pass_1 = q
	p.amount = maxi(int(quantidade * Game.densidade()), 16)
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(-caixa * 2.0, caixa * 4.0)
	return p

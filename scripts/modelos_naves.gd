class_name ModelosNaves
## =============================================================================
##  Modelos em alta resolução (superfície dura) da nave X-1 e dos inimigos
##  mecânicos, esculpidos por ferramentas/esculpir/naves.py em
##  res://modelos3d/naves.glb. Cada malha do .glb se chama
##  "<modelo>_<pivô>__<campo>" e já vem nas coordenadas do pivô.
##  ModelosNaves.criar(tipo) devolve null se o .glb não existir (o jogo cai
##  nos modelos procedurais de Modelos).
## =============================================================================

const GLB := "res://modelos3d/naves.glb"

static var _mats: Dictionary = {}


static func disponivel() -> bool:
	return Modelos.malhas_glb(GLB).has("nave_corpo__casco")


static func criar(tipo: String) -> Node3D:
	var hd := Modelos.malhas_glb(GLB)
	if not hd.has("nave_corpo__casco"):
		return null
	match tipo:
		"nave":
			return nave(hd)
		"caca":
			return caca(hd)
		"drone":
			return drone(hd)
		"mina":
			return mina(hd, Color(0.12, 0.14, 0.16), Color(1.0, 0.15, 0.1))
		"mina_espacial":
			return mina(hd, Color(0.25, 0.25, 0.3), Color(0.2, 0.6, 1.0))
		"robo":
			return robo(hd)
		"sentinela":
			return sentinela(hd)
		"torreta":
			return torreta(hd)
		"soldadinho":
			return soldadinho(hd)
		"cristal":
			return cristal(hd)
		"teg_caca":
			return teg_caca(hd)
		"teg_fragata":
			return teg_fragata(hd)
		"armada_caca":
			return armada_caca(hd)
		"armada_cruzador":
			return armada_cruzador(hd)
		"estacao_aurora":
			return estacao_aurora(hd, false)
		"estacao_aurora_danificada":
			return estacao_aurora(hd, true)
	return null


# -----------------------------------------------------------------------------
#  Montagem
# -----------------------------------------------------------------------------
## Encaixa no pivô todas as malhas "<prefixo>__<campo>" com mats[campo].
static func _encaixar(pai: Node3D, hd: Dictionary, prefixo: String, mats: Dictionary) -> Dictionary:
	var criados := {}
	var p := prefixo + "__"
	for nome in hd:
		var s := String(nome)
		if not s.begins_with(p):
			continue
		var campo := s.substr(p.length())
		var mi := MeshInstance3D.new()
		mi.mesh = hd[nome]
		mi.material_override = mats.get(campo, mats.get("casco"))
		mi.name = s
		if campo.begins_with("luz") or campo == "vidro":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pai.add_child(mi)
		criados[campo] = mi
	return criados


static func _pivo(pai: Node3D, nome: String, pos: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Modelos.pivo(pai, pos)
	n.name = nome
	return n


static func _casco(cor: Color, params: Dictionary = {}) -> ShaderMaterial:
	var p := {"cor": cor}
	p.merge(params, true)
	return Modelos.shader_mat("casco", p)


# -----------------------------------------------------------------------------
#  X-1 (nave do jogador)
# -----------------------------------------------------------------------------
const MOTOR := Vector3(0.64, -0.07, 2.78)   # x do motor direito, y, plano de saída


static func _mats_nave() -> Dictionary:
	if _mats.has("nave"):
		return _mats["nave"]
	var d := {
		"casco": _casco(Color(0.86, 0.88, 0.91), {"cor_ventre": Color(0.64, 0.67, 0.72), "metal": 0.25, "rugos": 0.34,
				"desgaste": 0.8, "sujeira": 0.55, "paineis": 0.5, "escala_painel": 1.9}),
		"escuro": _casco(Color(0.15, 0.16, 0.18), {"cor_ventre": Color(0.12, 0.13, 0.15), "cor_metal": Color(0.5, 0.52, 0.55),
				"metal": 0.55, "rugos": 0.42, "desgaste": 0.7, "sujeira": 0.4, "paineis": 0.3, "escala_painel": 2.6}),
		"acento": _casco(Color(1.0, 0.4, 0.07), {"cor_ventre": Color(0.85, 0.32, 0.05), "metal": 0.15, "rugos": 0.36,
				"desgaste": 0.9, "sujeira": 0.4, "paineis": 0.0}),
		"metal": _casco(Color(0.66, 0.68, 0.72), {"cor_metal": Color(0.85, 0.86, 0.88), "metal": 0.85, "rugos": 0.3,
				"desgaste": 0.5, "sujeira": 0.6, "paineis": 0.0, "variacao": 0.02}),
		"vidro": Modelos.vidro(Color(0.08, 0.2, 0.38), 0.5),
		"luz_branca": Modelos.brilho(Color(1.0, 0.95, 0.85), 2.2),
		"luz_painel": Modelos.brilho(Color(0.3, 0.85, 1.0), 2.0),
		"luz_motor": Modelos.brilho(Color(0.4, 0.85, 1.0), 5.0),
		"luz_canhao": Modelos.brilho(Color(0.4, 1.0, 0.7), 3.5),
	}
	# luzes de navegação: verde a estibordo (+X), vermelha a bombordo (-X)
	var dir := d.duplicate()
	dir["luz_nav"] = Modelos.brilho(Color(0.1, 1.0, 0.3), 5.0)
	var esq := d.duplicate()
	esq["luz_nav"] = Modelos.brilho(Color(1.0, 0.15, 0.1), 5.0)
	d["_d"] = dir
	d["_e"] = esq
	_mats["nave"] = d
	return d


## Cone de chama: base larga no bocal (y = -0,5) afinando até a ponta
## (y = +0,5); a cor dos vértices apaga a chama em direção à ponta.
## Girado 90° em X, a ponta aponta para trás (+Z).
static func _malha_chama() -> ArrayMesh:
	if _mats.has("malha_chama"):
		return _mats["malha_chama"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 24
	var aneis := 10
	for i in aneis:
		for j in seg:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var t := float(i + q[0]) / aneis
				var a := TAU * float(j + q[1]) / seg
				var raio := 0.66 * pow(1.0 - t, 0.7) * (1.0 + 0.12 * sin(t * PI))
				var alfa := pow(1.0 - t, 1.6)
				st.set_color(Color(1.0, 1.0, 1.0, alfa))
				st.set_normal(Vector3(cos(a), 0.3, sin(a)).normalized())
				st.add_vertex(Vector3(cos(a) * raio, t - 0.5, sin(a) * raio))
	var m := st.commit()
	_mats["malha_chama"] = m
	return m


static func _mat_chama(cor: Color, energia: float) -> StandardMaterial3D:
	var chave := "chama%s%.2f" % [cor.to_html(), energia]
	if _mats.has(chave):
		return _mats[chave]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(cor.r * energia, cor.g * energia, cor.b * energia, cor.a)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	_mats[chave] = m
	return m


static func nave(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	r.name = "Nave"
	var m := _mats_nave()
	var corpo := _encaixar(r, hd, "nave_corpo", m)
	for lado in ["d", "e"]:
		var ml: Dictionary = m["_" + lado]
		_encaixar(r, hd, "nave_asa_" + lado, ml)
		_encaixar(r, hd, "nave_bocal_" + lado, ml)
		_encaixar(r, hd, "nave_deriva_" + lado, ml)
	# halos das luzes de navegação (o brilho aditivo faz o "bloom")
	for s in [-1.0, 1.0]:
		var cor := Color(0.1, 1.0, 0.3) if s > 0.0 else Color(1.0, 0.15, 0.1)
		var halo := Modelos.parte(r, Modelos.esfera(10), Modelos.brilho(cor, 2.0, true), Vector3(2.88 * s, -0.21, 0.78), Vector3.ZERO, Vector3.ONE * 0.16)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# chamas dos motores: o script da nave ajusta escala e posição z
	var chama := _mat_chama(Color(0.25, 0.6, 1.0, 0.7), 1.6)
	var nucleo := _mat_chama(Color(0.7, 0.92, 1.0, 0.9), 2.2)
	var chamas: Array = []
	for s in [-1.0, 1.0]:
		var c := Modelos.parte(r, _malha_chama(), chama, Vector3(MOTOR.x * s, MOTOR.y, MOTOR.z + 0.8), Vector3(90, 0, 0), Vector3(0.42, 1.6, 0.42))
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var n := Modelos.parte(c, _malha_chama(), nucleo, Vector3(0, -0.2, 0), Vector3.ZERO, Vector3(0.55, 0.6, 0.55))
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chamas.append(c)
	r.set_meta("chamas", chamas)
	# pivô da cabine (câmera em primeira pessoa) e vidro separado
	var cab := _pivo(r, "Cabine", Vector3(0, 0.45, -0.9))
	r.set_meta("cabine", cab)
	if corpo.has("vidro"):
		r.set_meta("vidro_cabine", corpo["vidro"])
	return r



# -----------------------------------------------------------------------------
#  INIMIGOS — silhuetas fortes e luzes acesas para ler bem pequenos na tela
# -----------------------------------------------------------------------------
## Casco de inimigo: linhas de painel acesas na cor da facção e brilho de borda.
static func _casco_inimigo(cor: Color, cor_luz: Color, params: Dictionary = {}) -> ShaderMaterial:
	var p := {"cor_emissao": cor_luz, "emissao": 1.4, "pulso": 2.5, "cor_borda": cor_luz.lerp(Color.WHITE, 0.3),
			"borda": 0.25, "paineis": 0.55, "escala_painel": 2.0, "desgaste": 0.8, "sujeira": 0.55}
	p.merge(params, true)
	return _casco(cor, p)


static func _escuro(cor: Color = Color(0.1, 0.1, 0.12)) -> ShaderMaterial:
	return _casco(cor, {"cor_metal": Color(0.45, 0.46, 0.48), "metal": 0.6, "rugos": 0.45, "desgaste": 0.6,
			"sujeira": 0.4, "paineis": 0.25, "escala_painel": 2.6})


static func _metal(cor: Color = Color(0.6, 0.62, 0.66)) -> ShaderMaterial:
	return _casco(cor, {"cor_metal": Color(0.85, 0.86, 0.88), "metal": 0.85, "rugos": 0.32, "desgaste": 0.5,
			"sujeira": 0.6, "paineis": 0.0, "variacao": 0.02})


## Halo aditivo em volta de uma luz (ajuda a ler o inimigo de longe).
static func _halo(pai: Node3D, pos: Vector3, raio: float, cor: Color, energia: float = 1.6) -> MeshInstance3D:
	var h := Modelos.parte(pai, Modelos.esfera(12), Modelos.brilho(cor, energia, true), pos, Vector3.ZERO, Vector3.ONE * raio * 2.0)
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return h


static func _mats_caca() -> Dictionary:
	if not _mats.has("caca"):
		var laranja := Color(1.0, 0.45, 0.08)
		_mats["caca"] = {
			"casco": _casco_inimigo(Color(0.42, 0.07, 0.06), laranja, {"cor_ventre": Color(0.2, 0.05, 0.05), "metal": 0.45, "rugos": 0.36}),
			"escuro": _escuro(Color(0.08, 0.08, 0.09)),
			"metal": _metal(),
			"luz": Modelos.brilho(Color(1.0, 0.55, 0.1), 4.5),
			"luz_motor": Modelos.brilho(Color(1.0, 0.45, 0.1), 5.0),
		}
	return _mats["caca"]


## Caça da Legião: escolta que atira; o corpo inteiro gira para o jogador.
static func caca(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	var m := _mats_caca()
	for peca in ["corpo", "asa_d", "asa_e"]:
		_encaixar(r, hd, "caca_" + peca, m)
	for s in [-1.0, 1.0]:
		_halo(r, Vector3(0.5 * s, -0.02, 2.32), 0.3, Color(1.0, 0.45, 0.1), 1.2)
	return r


static func _mats_drone() -> Dictionary:
	if not _mats.has("drone"):
		var vermelho := Color(1.0, 0.15, 0.1)
		_mats["drone"] = {
			"casco": _casco_inimigo(Color(0.33, 0.35, 0.4), vermelho, {"metal": 0.7, "rugos": 0.3, "emissao": 1.0}),
			"escuro": _escuro(),
			"metal": _metal(),
			"luz": Modelos.brilho(vermelho, 5.0),
			"luz_motor": Modelos.brilho(Color(1.0, 0.3, 0.1), 3.5),
		}
	return _mats["drone"]


## Drone: núcleo com olho vermelho; o anel-rotor gira em volta do eixo Z.
static func drone(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	var m := _mats_drone()
	_encaixar(r, hd, "drone_corpo", m)
	var rotor := _pivo(r, "Rotor")
	_encaixar(rotor, hd, "drone_rotor", m)
	_halo(r, Vector3(0, 0, -0.62), 0.42, Color(1.0, 0.15, 0.1), 1.3)
	r.set_meta("anim_rotor_z", rotor)
	return r


static func _mats_mina(cor: Color, cor_luz: Color) -> Dictionary:
	var chave := "mina" + cor.to_html()
	if not _mats.has(chave):
		_mats[chave] = {
			"casco": _casco_inimigo(cor, cor_luz, {"metal": 0.75, "rugos": 0.34, "emissao": 1.2}),
			"escuro": _escuro(cor.darkened(0.45)),
			"metal": _metal(cor.lightened(0.45)),
			"luz": Modelos.brilho(cor_luz, 3.0),
			"luz_pisca": Modelos.brilho(cor_luz, 6.0),
		}
	return _mats[chave]


## Mina (oceano: escura/vermelha; espaço: azulada): gira devagar e pisca.
static func mina(hd: Dictionary, cor: Color, cor_luz: Color) -> Node3D:
	var r := Node3D.new()
	var criados := _encaixar(r, hd, "mina_corpo", _mats_mina(cor, cor_luz))
	var pisca: Array = []
	if criados.has("luz_pisca"):
		var luz: MeshInstance3D = criados["luz_pisca"]
		pisca.append(luz)
		pisca.append(_halo(luz, Vector3(0, 0, -1.0), 0.42, cor_luz, 1.6))
	r.set_meta("anim_pisca", pisca)
	r.set_meta("anim_rotor", r)
	r.set_meta("virar", false)
	return r


static func _mats_robo() -> Dictionary:
	if not _mats.has("robo"):
		var vermelho := Color(1.0, 0.15, 0.08)
		_mats["robo"] = {
			"casco": _casco_inimigo(Color(0.55, 0.5, 0.42), vermelho, {"metal": 0.55, "rugos": 0.42, "emissao": 0.7,
					"cor_ventre": Color(0.42, 0.39, 0.33)}),
			"escuro": _escuro(Color(0.09, 0.09, 0.1)),
			"metal": _metal(),
			"acento": _casco(Color(0.9, 0.55, 0.05), {"metal": 0.3, "rugos": 0.4, "desgaste": 1.0, "paineis": 0.0}),
			"luz": Modelos.brilho(vermelho, 6.0),
			"luz_pisca": Modelos.brilho(Color(1.0, 0.2, 0.1), 5.0),
		}
	return _mats["robo"]


## Mech bípede: anda pelo chão (pernas animadas, pé em y = 0) e o torso
## gira para mirar o canhão duplo.
static func robo(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	var m := _mats_robo()
	_encaixar(r, hd, "robo_quadril", m)
	var pernas: Array = []
	for lado in [-1.0, 1.0]:
		var sufixo := "d" if lado > 0.0 else "e"
		var coxa := _pivo(r, "Coxa_" + sufixo, Vector3(1.25 * lado, 4.3, 0))
		_encaixar(coxa, hd, "robo_coxa_" + sufixo, m)
		var joelho := _pivo(coxa, "Joelho_" + sufixo, Vector3(0, -2.2, -0.45))
		_encaixar(joelho, hd, "robo_canela_" + sufixo, m)
		pernas.append([coxa, joelho, lado])
	r.set_meta("anim_pernas", pernas)
	var torso := _pivo(r, "Torso", Vector3(0, 5.2, 0))
	var criados := _encaixar(torso, hd, "robo_torso", m)
	var pisca: Array = []
	if criados.has("luz_pisca"):
		pisca.append(criados["luz_pisca"])
		pisca.append(_halo(criados["luz_pisca"], Vector3(-0.9, 3.45, 0.6), 0.3, Color(1.0, 0.2, 0.1), 1.5))
	_halo(torso, Vector3(0, 1.12, -1.2), 0.45, Color(1.0, 0.15, 0.08), 0.9)
	r.set_meta("anim_pisca", pisca)
	r.set_meta("cabeca", torso)
	r.set_meta("virar", false)
	r.set_meta("centro", Vector3(0, 5.0, 0))
	return r


static func _mats_sentinela() -> Dictionary:
	if not _mats.has("sentinela"):
		var verde := Color(0.2, 1.0, 0.5)
		_mats["sentinela"] = {
			"casco": _casco_inimigo(Color(0.74, 0.76, 0.8), verde, {"metal": 0.6, "rugos": 0.26, "emissao": 1.1,
					"cor_ventre": Color(0.5, 0.52, 0.56)}),
			"escuro": _escuro(Color(0.08, 0.09, 0.11)),
			"metal": _metal(),
			"luz": Modelos.brilho(verde, 6.0),
			"luz_motor": Modelos.brilho(Color(0.3, 0.8, 1.0), 4.0),
		}
	return _mats["sentinela"]


## Sentinela: robô voador de escolta com olho de varredura e propulsores.
static func sentinela(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	_encaixar(r, hd, "sentinela_corpo", _mats_sentinela())
	_halo(r, Vector3(0, 0.05, -1.05), 0.45, Color(0.2, 1.0, 0.5), 1.2)
	for s in [-1.0, 1.0]:
		_halo(r, Vector3(2.2 * s, -0.78, 0.3), 0.28, Color(0.3, 0.8, 1.0), 1.3)
	return r


static func _mats_torreta() -> Dictionary:
	if not _mats.has("torreta"):
		var vermelho := Color(1.0, 0.15, 0.05)
		_mats["torreta"] = {
			"casco": _casco_inimigo(Color(0.32, 0.31, 0.3), vermelho, {"metal": 0.7, "rugos": 0.4, "emissao": 0.9}),
			"escuro": _escuro(Color(0.07, 0.07, 0.08)),
			"metal": _metal(),
			"acento": _casco(Color(0.95, 0.62, 0.05), {"metal": 0.3, "rugos": 0.45, "desgaste": 1.1, "sujeira": 0.7, "paineis": 0.0}),
			"luz": Modelos.brilho(vermelho, 6.0),
			"luz_pisca": Modelos.brilho(Color(1.0, 0.25, 0.1), 5.0),
		}
	return _mats["torreta"]


## Torreta antiaérea: a cabeça gira para mirar; antena pisca.
static func torreta(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	var m := _mats_torreta()
	_encaixar(r, hd, "torreta_base", m)
	var cabeca := _pivo(r, "Cabeca", Vector3(0, 2.8, 0))
	var criados := _encaixar(cabeca, hd, "torreta_cabeca", m)
	var pisca: Array = []
	if criados.has("luz_pisca"):
		pisca.append(criados["luz_pisca"])
		pisca.append(_halo(criados["luz_pisca"], Vector3(0.7, 1.1, 0.5), 0.28, Color(1.0, 0.25, 0.1), 1.5))
	_halo(cabeca, Vector3(0, 0.27, -1.05), 0.4, Color(1.0, 0.15, 0.05), 0.8)
	r.set_meta("cabeca", cabeca)
	r.set_meta("virar", false)
	r.set_meta("anim_pisca", pisca)
	r.set_meta("centro", Vector3(0, 2.6, 0))
	return r


static func _mats_soldadinho() -> Dictionary:
	if not _mats.has("soldadinho"):
		_mats["soldadinho"] = {
			"casco": _casco(Color(0.95, 0.62, 0.08), {"metal": 0.35, "rugos": 0.38, "desgaste": 1.0, "sujeira": 0.65,
					"paineis": 0.55, "escala_painel": 2.4, "cor_ventre": Color(0.75, 0.47, 0.06), "borda": 0.2,
					"cor_borda": Color(1.0, 0.8, 0.4)}),
			"escuro": _escuro(Color(0.08, 0.08, 0.09)),
			"metal": _metal(),
			"luz": Modelos.brilho(Color(0.3, 0.9, 1.0), 5.0),
			"luz_motor": Modelos.brilho(Color(1.0, 0.5, 0.15), 4.0),
		}
	return _mats["soldadinho"]


## Soldadinho: operário voador da Legião; a chama do maçarico pulsa.
static func soldadinho(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	_encaixar(r, hd, "soldadinho_corpo", _mats_soldadinho())
	for s in [-1.0, 1.0]:
		_halo(r, Vector3(1.0 * s, -0.2, 0.86), 0.26, Color(1.0, 0.5, 0.15), 1.2)
	var chama := Modelos.parte(r, Modelos.esfera(12), Modelos.brilho(Color(0.6, 0.85, 1.0), 8.0), Vector3(0.65, -1.05, -1.35), Vector3.ZERO, Vector3.ONE * 0.3)
	chama.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo(chama, Vector3.ZERO, 0.9, Color(0.5, 0.8, 1.0), 1.4)
	r.set_meta("anim_pulso", chama)
	return r


static func _mats_cristal() -> Dictionary:
	if not _mats.has("cristal"):
		_mats["cristal"] = {
			"cristal": Modelos.vidro(Color(1.0, 0.3, 0.7), 0.5),
			"lasca": Modelos.vidro(Color(0.85, 0.35, 1.0), 0.6),
			"nucleo": Modelos.brilho(Color(1.0, 0.4, 0.8), 4.0),
			"escuro": _escuro(),
		}
	return _mats["cristal"]


## Cristal vivo: gira devagar; o cristal-mãe pulsa em volta do núcleo aceso.
static func cristal(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	var criados := _encaixar(r, hd, "cristal_corpo", _mats_cristal())
	_halo(r, Vector3.ZERO, 0.8, Color(1.0, 0.4, 0.8), 1.0)
	r.set_meta("anim_rotor", r)
	r.set_meta("anim_pulso", criados.get("cristal", r))
	r.set_meta("virar", false)
	return r


# -----------------------------------------------------------------------------
#  GUERRA INTERGALÁCTICA — TEG (aliados) x ARMADA SUPREMA (Galáxia X)
#  As naves grandes são modeladas em unidades maiores e ganham um nó "Escala"
#  (fragata x10 m, cruzador x25 m, estação x20 m); frente = -Z.
# -----------------------------------------------------------------------------
## Chamas de motor (mesma malha da X-1): base no bocal, ponta para +Z.
static func _chamas(pai: Node3D, bocais: Array, cor: Color, nucleo_cor: Color) -> Array:
	var chama := _mat_chama(cor, 1.6)
	var nucleo := _mat_chama(nucleo_cor, 2.2)
	var out: Array = []
	for b in bocais:
		# b = [posição do bocal, raio, comprimento]
		var raio: float = b[1]
		var comp: float = b[2]
		var c := Modelos.parte(pai, _malha_chama(), chama, (b[0] as Vector3) + Vector3(0, 0, comp * 0.5), Vector3(90, 0, 0),
				Vector3(raio / 0.66, comp, raio / 0.66))
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var n := Modelos.parte(c, _malha_chama(), nucleo, Vector3(0, -0.2, 0), Vector3.ZERO, Vector3(0.55, 0.6, 0.55))
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(c)
	return out


static func _mats_teg() -> Dictionary:
	if _mats.has("teg"):
		return _mats["teg"]
	var d := {
		"casco": _casco(Color(0.7, 0.72, 0.76), {"cor_ventre": Color(0.52, 0.54, 0.59), "metal": 0.3, "rugos": 0.36,
				"desgaste": 0.75, "sujeira": 0.55, "paineis": 0.55, "escala_painel": 2.0}),
		"escuro": _casco(Color(0.13, 0.14, 0.16), {"cor_ventre": Color(0.11, 0.12, 0.14), "cor_metal": Color(0.5, 0.52, 0.55),
				"metal": 0.55, "rugos": 0.42, "desgaste": 0.7, "sujeira": 0.4, "paineis": 0.3, "escala_painel": 2.6}),
		"acento": _casco(Color(0.08, 0.3, 0.85), {"cor_ventre": Color(0.06, 0.22, 0.65), "metal": 0.25, "rugos": 0.34,
				"desgaste": 0.9, "sujeira": 0.35, "paineis": 0.0}),
		"metal": _metal(Color(0.62, 0.64, 0.68)),
		"vidro": Modelos.vidro(Color(0.08, 0.2, 0.38), 0.5),
		"luz_motor": Modelos.brilho(Color(0.35, 0.7, 1.0), 5.0),
		"luz_branca": Modelos.brilho(Color(1.0, 0.95, 0.85), 3.0),
		"luz_janela": Modelos.brilho(Color(1.0, 0.82, 0.5), 2.2),
		"luz_verde": Modelos.brilho(Color(0.1, 1.0, 0.3), 5.0),
		"luz_vermelha": Modelos.brilho(Color(1.0, 0.15, 0.1), 5.0),
		"celula": _casco(Color(0.04, 0.07, 0.16), {"cor_metal": Color(0.3, 0.4, 0.7), "metal": 0.7, "rugos": 0.18,
				"desgaste": 0.0, "sujeira": 0.2, "paineis": 0.9, "escala_painel": 6.0, "cor_borda": Color(0.3, 0.5, 1.0),
				"borda": 0.2}),
		"fogo": Modelos.brilho(Color(1.0, 0.45, 0.1), 6.0),
	}
	var dir := d.duplicate()
	dir["luz_nav"] = Modelos.brilho(Color(0.1, 1.0, 0.3), 5.0)
	var esq := d.duplicate()
	esq["luz_nav"] = Modelos.brilho(Color(1.0, 0.15, 0.1), 5.0)
	d["_d"] = dir
	d["_e"] = esq
	_mats["teg"] = d
	return d


## Materiais das peças grandes: painéis e rebites na escala certa (a malha
## está em unidades de 10/20 m, e o shader usa coordenadas do objeto).
static func _mats_teg_grande(escala_painel: float) -> Dictionary:
	var chave := "teg_g%.1f" % escala_painel
	if _mats.has(chave):
		return _mats[chave]
	var d: Dictionary = _mats_teg().duplicate()
	d["casco"] = _casco(Color(0.7, 0.72, 0.76), {"cor_ventre": Color(0.52, 0.54, 0.59), "metal": 0.3, "rugos": 0.38,
			"desgaste": 0.6, "sujeira": 0.6, "paineis": 0.65, "escala_painel": escala_painel})
	d["escuro"] = _casco(Color(0.13, 0.14, 0.16), {"cor_metal": Color(0.5, 0.52, 0.55), "metal": 0.55, "rugos": 0.42,
			"desgaste": 0.5, "sujeira": 0.4, "paineis": 0.35, "escala_painel": escala_painel * 1.3})
	d["acento"] = _casco(Color(0.08, 0.3, 0.85), {"metal": 0.25, "rugos": 0.34, "desgaste": 0.6, "paineis": 0.2,
			"escala_painel": escala_painel})
	_mats[chave] = d
	return d


## Caça de escolta da TEG (ala do jogador): mesma família da X-1.
static func teg_caca(hd: Dictionary) -> Node3D:
	if not hd.has("teg_caca_corpo__casco"):
		return null
	var r := Node3D.new()
	r.name = "CacaTEG"
	var m := _mats_teg()
	_encaixar(r, hd, "teg_caca_corpo", m)
	_encaixar(r, hd, "teg_caca_asa_d", m["_d"])
	_encaixar(r, hd, "teg_caca_asa_e", m["_e"])
	for s in [-1.0, 1.0]:
		var cor := Color(0.1, 1.0, 0.3) if s > 0.0 else Color(1.0, 0.15, 0.1)
		_halo(r, Vector3(2.3 * s, -0.16, 1.3), 0.08, cor, 1.6)
	r.set_meta("chamas", _chamas(r, [[Vector3(0, 0, 2.72), 0.28, 1.6]], Color(0.25, 0.6, 1.0, 0.7), Color(0.7, 0.92, 1.0, 0.9)))
	return r


## Fragata da TEG (~160 m).
static func teg_fragata(hd: Dictionary) -> Node3D:
	if not hd.has("teg_fragata_casco__casco"):
		return null
	var r := Node3D.new()
	r.name = "FragataTEG"
	var e := _pivo(r, "Escala")
	e.scale = Vector3.ONE * 10.0
	var criados := _encaixar(e, hd, "teg_fragata_casco", _mats_teg_grande(3.2))
	var bocais: Array = []
	for p in [Vector2(0.95, 0.55), Vector2(-0.95, 0.55), Vector2(0.95, -0.55), Vector2(-0.95, -0.55)]:
		bocais.append([Vector3(p.x, p.y, 7.66), 0.41, 2.2])
	r.set_meta("chamas", _chamas(e, bocais, Color(0.25, 0.6, 1.0, 0.7), Color(0.7, 0.92, 1.0, 0.9)))
	_halo(e, Vector3(3.32, 0, 5.4), 0.16, Color(0.1, 1.0, 0.3), 1.4)
	_halo(e, Vector3(-3.32, 0, 5.4), 0.16, Color(1.0, 0.15, 0.1), 1.4)
	var pisca: Array = []
	if criados.has("luz_branca"):
		pisca.append(criados["luz_branca"])
	r.set_meta("anim_pisca", pisca)
	r.set_meta("escala", 10.0)
	return r


static func _mats_armada(escala_painel: float = 2.4) -> Dictionary:
	var chave := "armada%.1f" % escala_painel
	if _mats.has(chave):
		return _mats[chave]
	var violeta := Color(0.65, 0.25, 1.0)
	var d := {
		# obsidiana: quase preta, lisa e espelhada, veios violeta nas juntas
		"casco": _casco(Color(0.035, 0.03, 0.05), {"cor_ventre": Color(0.03, 0.025, 0.04), "cor_metal": Color(0.32, 0.26, 0.42),
				"metal": 0.85, "rugos": 0.13, "desgaste": 0.25, "sujeira": 0.12, "paineis": 0.4,
				"escala_painel": escala_painel, "variacao": 0.03, "cor_emissao": violeta, "emissao": 0.35, "pulso": 1.2,
				"cor_borda": Color(0.75, 0.45, 1.0), "borda": 0.12}),
		"ouro": Modelos.shader_mat("metal_nobre", {"cor": Color(1.0, 0.74, 0.3), "emissao": 0.35, "patina_qtd": 0.0,
				"rugos": 0.2}),
		"luz": Modelos.brilho(Color(0.72, 0.3, 1.0), 3.2),
		"luz_motor": Modelos.brilho(Color(0.85, 0.5, 1.0), 5.0),
	}
	_mats[chave] = d
	return d


## Caça da Armada Suprema: lâminas de obsidiana com filetes de ouro.
static func armada_caca(hd: Dictionary) -> Node3D:
	if not hd.has("armada_caca_corpo__casco"):
		return null
	var r := Node3D.new()
	r.name = "CacaArmada"
	var m := _mats_armada()
	for peca in ["corpo", "asa_d", "asa_e"]:
		_encaixar(r, hd, "armada_caca_" + peca, m)
	_halo(r, Vector3(0, 0.2, 0.95), 0.22, Color(0.7, 0.3, 1.0), 0.5)
	r.set_meta("chamas", _chamas(r, [[Vector3(0, 0, 2.5), 0.24, 1.6]], Color(0.55, 0.25, 1.0, 0.7), Color(0.95, 0.75, 1.0, 0.9)))
	return r


## Cruzador da Armada Suprema (~560 m): canhões de feixe e gema-núcleo.
static func armada_cruzador(hd: Dictionary) -> Node3D:
	if not hd.has("armada_cruzador_casco__casco"):
		return null
	var r := Node3D.new()
	r.name = "CruzadorArmada"
	var e := _pivo(r, "Escala")
	e.scale = Vector3.ONE * 25.0
	_encaixar(e, hd, "armada_cruzador_casco", _mats_armada(4.0))
	var nucleo := _halo(e, Vector3(0, 0.85, 2.0), 1.5, Color(0.7, 0.3, 1.0), 0.7)
	var canhoes: Array = []
	for s in [-1.0, 1.0]:
		canhoes.append(_halo(e, Vector3(1.38 * s, 0, -11.0), 0.45, Color(0.75, 0.35, 1.0), 1.2))
	var bocais: Array = []
	for b in [[Vector3(1.25, 0, 8.82), 0.36], [Vector3(-1.25, 0, 8.82), 0.36], [Vector3(0, 0, 9.32), 0.5]]:
		bocais.append([b[0], b[1], 2.6])
	r.set_meta("chamas", _chamas(e, bocais, Color(0.55, 0.25, 1.0, 0.7), Color(0.95, 0.75, 1.0, 0.9)))
	r.set_meta("nucleo", nucleo)
	r.set_meta("canhoes", canhoes)
	r.set_meta("anim_pulso", nucleo)
	r.set_meta("escala", 25.0)
	return r


## Estação Aurora (base orbital da TEG, ~360 m): núcleo, anel octogonal de
## 8 módulos, 4 raios e 4 asas solares. O anel e os raios ficam no pivô
## "Giro" (meta "giro"; gire devagar em Y, ~0,03 rad/s). Danificada: três
## módulos com rombos, fogo e destroços, uma asa solar arrancada; os halos
## de fogo ficam na meta "fogos" (para tremular).
static func estacao_aurora(hd: Dictionary, danificada: bool) -> Node3D:
	if not hd.has("estacao_nucleo__casco"):
		return null
	var r := Node3D.new()
	r.name = "EstacaoAuroraDanificada" if danificada else "EstacaoAurora"
	var e := _pivo(r, "Escala")
	e.scale = Vector3.ONE * 20.0
	var m := _mats_teg_grande(3.0)
	var md := m.duplicate()
	md["luz_janela"] = Modelos.brilho(Color(1.0, 0.6, 0.3), 1.2)
	var criados := _encaixar(e, hd, "estacao_nucleo", m)
	var giro := _pivo(e, "Giro")
	var quebrados := [1, 2, 5] if danificada else []
	var fogos: Array = []
	for i in 8:
		var seg := _pivo(giro, "Modulo%d" % i)
		seg.rotation.y = deg_to_rad(45.0 * i)
		if i in quebrados:
			_encaixar(seg, hd, "estacao_anel_dan", md)
			for p in [Vector3(8.45, 0.05, 0.7), Vector3(8.1, 0.3, -1.5), Vector3(8.45, -0.1, -2.4)]:
				fogos.append(_halo(seg, p, 0.32, Color(1.0, 0.42, 0.08), 1.3))
		else:
			_encaixar(seg, hd, "estacao_anel", m)
	for i in 4:
		var raio := _pivo(giro, "Raio%d" % i)
		raio.rotation.y = deg_to_rad(90.0 * i)
		_encaixar(raio, hd, "estacao_raio", m)
	var asas := [[3.2, 0.0], [3.2, 180.0], [-3.2, 90.0], [-3.2, 270.0]]
	for i in asas.size():
		var asa := _pivo(e, "AsaSolar%d" % i, Vector3(0, asas[i][0], 0))
		asa.rotation.y = deg_to_rad(asas[i][1])
		_encaixar(asa, hd, "estacao_painel_dan" if danificada and i == 1 else "estacao_painel", m)
	var pisca: Array = []
	if criados.has("luz_vermelha"):
		pisca.append(criados["luz_vermelha"])
	for p in [Vector3(0, 8.68, 0), Vector3(0, -8.38, 0)]:
		pisca.append(_halo(e, p, 0.16, Color(1.0, 0.15, 0.1), 1.2))
	r.set_meta("anim_pisca", pisca)
	r.set_meta("giro", giro)
	r.set_meta("giro_vel", 0.03)
	r.set_meta("fogos", fogos)
	r.set_meta("escala", 20.0)
	return r


# -----------------------------------------------------------------------------
#  CHEFES
# -----------------------------------------------------------------------------
static func chefe(tipo: String) -> Node3D:
	if tipo != "soldador":
		return null
	var hd := Modelos.malhas_glb(GLB)
	if not hd.has("soldador_tronco__casco"):
		return null
	return soldador(hd)


static func _mats_soldador() -> Dictionary:
	if _mats.has("soldador"):
		return _mats["soldador"]
	var d := {
		"casco": _casco(Color(0.33, 0.32, 0.31), {"cor_ventre": Color(0.24, 0.23, 0.22), "cor_metal": Color(0.75, 0.74, 0.72),
				"metal": 0.85, "rugos": 0.36, "desgaste": 1.0, "sujeira": 0.75, "paineis": 0.55, "escala_painel": 0.9,
				"cor_emissao": Color(1.0, 0.45, 0.1), "emissao": 0.5, "pulso": 1.5}),
		"escuro": _casco(Color(0.075, 0.075, 0.08), {"cor_metal": Color(0.5, 0.5, 0.5), "metal": 0.75, "rugos": 0.45,
				"desgaste": 0.8, "sujeira": 0.5, "paineis": 0.3, "escala_painel": 1.2}),
		"amarelo": _casco(Color(0.95, 0.6, 0.06), {"cor_ventre": Color(0.8, 0.5, 0.05), "metal": 0.35, "rugos": 0.42,
				"desgaste": 1.3, "sujeira": 0.75, "paineis": 0.0}),
		"metal": _metal(Color(0.6, 0.6, 0.62)),
		"ouro": Modelos.shader_mat("metal_nobre", {"cor": Color(1.0, 0.75, 0.25), "emissao": 0.2, "patina_qtd": 0.3}),
		"brasa": Modelos.brilho(Color(1.0, 0.4, 0.06), 5.0),
		"luz": Modelos.brilho(Color(1.0, 0.12, 0.05), 6.0),
		"luz_azul": Modelos.brilho(Color(0.55, 0.85, 1.0), 8.0),
		"luz_joia": Modelos.brilho(Color(1.0, 0.1, 0.1), 5.0),
	}
	_mats["soldador"] = d
	return d


## O GRANDE SOLDADOR — mesmos pivôs e metas de Modelos.chefe_soldador():
## "fracos" (2 chaminés-reator + 2 maçaricos), "nucleo" (visor), "escudo",
## "anim_bracos" ([ombro, lado]); frente = -Z (o Chefe gira 180°).
static func soldador(hd: Dictionary) -> Node3D:
	var r := Node3D.new()
	r.name = "GrandeSoldador"
	var m := _mats_soldador()
	_encaixar(r, hd, "soldador_tronco", m)
	for lado in ["d", "e"]:
		_encaixar(r, hd, "soldador_ombreira_" + lado, m)
		_encaixar(r, hd, "soldador_propulsor_" + lado, m)
	# propulsores: chamas para baixo
	var chama := _mat_chama(Color(1.0, 0.5, 0.15, 0.7), 1.8)
	var nucleo_ch := _mat_chama(Color(1.0, 0.85, 0.5, 0.9), 2.4)
	for s in [-1.0, 1.0]:
		var c := Modelos.parte(r, _malha_chama(), chama, Vector3(3.5 * s, -12.1, 0.5), Vector3(180, 0, 0), Vector3(1.3, 3.0, 1.3))
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Modelos.parte(c, _malha_chama(), nucleo_ch, Vector3(0, -0.2, 0), Vector3.ZERO, Vector3(0.55, 0.6, 0.55)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cabeca := _pivo(r, "Cabeca", Vector3(0, 9.4, 0))
	_encaixar(cabeca, hd, "soldador_cabeca", m)
	var visor := _pivo(cabeca, "Visor", Vector3(0, 0.4, -3.1))
	_encaixar(visor, hd, "soldador_visor", m)
	var escudo := Modelos._escudo(visor, Vector3(0, 0, 0.6), 3.3, Color(1.0, 0.55, 0.15))
	var fracos: Array = []
	var bracos: Array = []
	for lado in [-1.0, 1.0]:
		var suf := "d" if lado > 0.0 else "e"
		var chamine := _pivo(r, "Chamine_" + suf, Vector3(8.8 * lado, 7.6, 1.2))
		_encaixar(chamine, hd, "soldador_chamine_" + suf, m)
		_halo(chamine, Vector3(0, 2.2, 0), 1.1, Color(1.0, 0.45, 0.1), 0.9)
		fracos.append({"no": chamine, "raio": 2.0, "hp": 34.0})
		var ombro := _pivo(r, "Ombro_" + suf, Vector3(9.2 * lado, 1.5, -0.5))
		_encaixar(ombro, hd, "soldador_ombro_" + suf, m)
		var cotovelo := _pivo(ombro, "Cotovelo_" + suf, Vector3(1.4 * lado, -6.6, -2.4))
		_encaixar(cotovelo, hd, "soldador_cotovelo_" + suf, m)
		var macarico := _pivo(cotovelo, "Macarico_" + suf, Vector3(0, -1.2, -7.4))
		_encaixar(macarico, hd, "soldador_macarico_" + suf, m)
		# chama do maçarico (azul-branca, para a frente) + ponto quente
		var ch := Modelos.parte(macarico, _malha_chama(), _mat_chama(Color(0.5, 0.8, 1.0, 0.8), 2.2), Vector3(0, 0, -2.9),
				Vector3(-90, 0, 0), Vector3(0.45, 2.2, 0.45))
		ch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halo(macarico, Vector3(0, 0, -2.0), 0.45, Color(0.7, 0.9, 1.0), 2.0)
		fracos.append({"no": macarico, "raio": 1.9, "hp": 30.0})
		bracos.append([ombro, lado])
	r.set_meta("anim_bracos", bracos)
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": visor, "raio": 2.5, "hp": 110.0})
	r.set_meta("escudo", escudo)
	return r

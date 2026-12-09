class_name Esqueleto
## =============================================================================
##  ESQUELETO PROCEDURAL DAS CRIATURAS
##  Transforma um modelo rígido (malhas do .glb) num corpo com ossos de verdade:
##  um Skeleton3D com uma cadeia de ossos ao longo da coluna (da cabeça à
##  cauda) e uma Skin, com cada vértice preso aos dois ossos mais próximos por
##  pesos suaves. A malha dobra inteira, como carne — sem juntas quebradas.
##
##  Uso:
##    var sk := Esqueleto.coluna(modelo, 10, Vector3(0, 0, 1))   # cabeça em -Z
##    ...a cada quadro:  Esqueleto.ondular(sk, tempo, 0.22, 0.5, Vector3.RIGHT)
##
##  - Baleias, golfinhos, orcas: ondulação vertical (eixo de flexão X).
##  - Tubarões, peixes, serpentes, enguias: ondulação lateral (eixo Y).
##  - Arraias e asas: Esqueleto.asas(...) cria duas cadeias laterais.
##  As malhas com ossos ficam em cache por malha: dez baleias iguais calculam
##  os pesos uma vez só. Custo por quadro: alguns ossos por criatura (a pele é
##  deformada na placa de vídeo).
## =============================================================================

static var _cache_malhas: Dictionary = {}


## Cadeia de "n" ossos ao longo de "eixo" (direção da cabeça para a cauda, no
## espaço da raiz), cobrindo todo o comprimento do modelo. Todas as
## MeshInstance3D abaixo da raiz passam a ser deformadas pela cadeia.
## Malhas marcadas com set_meta("rigida", true) ficam de fora (ex.: arpões).
static func coluna(raiz: Node3D, n: int = 8, eixo: Vector3 = Vector3(0, 0, 1)) -> Skeleton3D:
	eixo = eixo.normalized()
	var malhas := _malhas_de(raiz)
	if malhas.is_empty():
		return null
	# extensão do corpo ao longo do eixo (cantos das caixas das malhas)
	var t0 := INF
	var t1 := -INF
	var centro := Vector3.ZERO
	var k := 0
	for mi in malhas:
		var m := _relativo(raiz, mi)
		var cx := mi.get_aabb()
		for i in 8:
			var p := m * cx.get_endpoint(i)
			var t := p.dot(eixo)
			t0 = minf(t0, t)
			t1 = maxf(t1, t)
			centro += p
			k += 1
	centro /= float(k)
	var lateral := centro - eixo * centro.dot(eixo)
	n = maxi(n, 2)
	var sk := Skeleton3D.new()
	sk.name = "Esqueleto"
	raiz.add_child(sk)
	var passo := (t1 - t0) / float(n - 1)
	for i in n:
		sk.add_bone("osso_%d" % i)
		if i == 0:
			sk.set_bone_rest(i, Transform3D(Basis(), lateral + eixo * t0))
		else:
			sk.set_bone_parent(i, i - 1)
			sk.set_bone_rest(i, Transform3D(Basis(), eixo * passo))
	sk.reset_bone_poses()
	var chave := "col%d|%s|%.3f|%.3f" % [n, eixo, t0, t1]
	for mi in malhas:
		_prender(sk, raiz, mi, chave, func(p: Vector3) -> Array:
			var f := clampf((p.dot(eixo) - t0) / maxf(passo, 0.0001), 0.0, float(n - 1))
			var i0 := mini(int(floorf(f)), n - 2)
			var w := f - float(i0)
			# curva suave entre os dois ossos (a dobra não marca a pele)
			w = w * w * (3.0 - 2.0 * w)
			return [i0, i0 + 1, 1.0 - w, w])
	sk.set_meta("n_coluna", n)
	return sk


## Duas cadeias laterais ("asas" ou nadadeiras largas) saindo do corpo, de "n"
## ossos cada, ao longo de ±X. Vértices perto do centro (|x| < raiz_asa)
## ficam no osso do corpo (índice 0). Devolve o Skeleton3D.
static func asas(raiz: Node3D, n: int = 4, raiz_asa: float = 0.5) -> Skeleton3D:
	var malhas := _malhas_de(raiz)
	if malhas.is_empty():
		return null
	var x1 := 0.0
	for mi in malhas:
		var m := _relativo(raiz, mi)
		var cx := mi.get_aabb()
		for i in 8:
			x1 = maxf(x1, absf((m * cx.get_endpoint(i)).x))
	n = maxi(n, 2)
	var sk := Skeleton3D.new()
	sk.name = "Esqueleto"
	raiz.add_child(sk)
	sk.add_bone("corpo")
	sk.set_bone_rest(0, Transform3D())
	var passo := (x1 - raiz_asa) / float(n)
	for lado in [1.0, -1.0]:
		var antes := 0
		for i in n:
			var b := sk.get_bone_count()
			sk.add_bone("asa_%s_%d" % ["d" if lado > 0.0 else "e", i])
			sk.set_bone_parent(b, antes)
			var off := Vector3(lado * (raiz_asa if i == 0 else passo), 0, 0)
			sk.set_bone_rest(b, Transform3D(Basis(), off))
			antes = b
	sk.reset_bone_poses()
	var chave := "asa%d|%.3f|%.3f" % [n, raiz_asa, x1]
	for mi in malhas:
		_prender(sk, raiz, mi, chave, func(p: Vector3) -> Array:
			var ax := absf(p.x)
			if ax <= raiz_asa:
				return [0, 0, 1.0, 0.0]
			var base := 1 if p.x > 0.0 else 1 + n
			var f := clampf((ax - raiz_asa) / maxf(passo, 0.0001), 0.0, float(n - 1))
			var i0 := mini(int(floorf(f)), n - 2)
			var w := f - float(i0)
			w = w * w * (3.0 - 2.0 * w)
			return [base + i0, base + i0 + 1, 1.0 - w, w])
	sk.set_meta("n_asa", n)
	return sk


## Onda que corre da cabeça para a cauda (nado). amp em radianos na ponta da
## cauda; freq em ciclos por segundo; flexao = eixo de dobra de cada osso
## (Vector3.RIGHT: sobe e desce, baleia; Vector3.UP: para os lados, tubarão).
## rigidez_cabeca: quanto a frente do corpo fica parada (0 = tudo ondula).
static func ondular(sk: Skeleton3D, t: float, amp: float = 0.2, freq: float = 0.5,
		flexao: Vector3 = Vector3.RIGHT, comprimento_onda: float = 1.1, rigidez_cabeca: float = 1.6) -> void:
	if sk == null or not sk.has_meta("n_coluna"):
		return
	var n := int(sk.get_meta("n_coluna"))
	for i in range(1, n):
		var u := float(i) / float(n - 1)
		var a := amp * pow(u, rigidez_cabeca) * sin(TAU * (t * freq - u / comprimento_onda))
		# cada osso dobra só a diferença em relação ao anterior (a cadeia soma)
		var u0 := float(i - 1) / float(n - 1)
		var a0 := amp * pow(u0, rigidez_cabeca) * sin(TAU * (t * freq - u0 / comprimento_onda))
		sk.set_bone_pose_rotation(i, Quaternion(flexao, a - a0))


## Batida de asas / nadadeiras laterais (arraia, ave, inseto grande).
## amp em radianos; a ponta atrasa um pouco (dá a curva da asa).
static func bater_asas(sk: Skeleton3D, t: float, amp: float = 0.5, freq: float = 0.6, atraso: float = 0.18) -> void:
	if sk == null or not sk.has_meta("n_asa"):
		return
	var n := int(sk.get_meta("n_asa"))
	for i in n:
		var a := amp * sin(TAU * (t * freq) - float(i) * atraso * TAU) * (1.0 if i == 0 else 0.45)
		sk.set_bone_pose_rotation(1 + i, Quaternion(Vector3.FORWARD, -a))
		sk.set_bone_pose_rotation(1 + n + i, Quaternion(Vector3.FORWARD, a))


# -----------------------------------------------------------------------------
#  Internos
# -----------------------------------------------------------------------------
static func _malhas_de(raiz: Node3D) -> Array[MeshInstance3D]:
	var lista: Array[MeshInstance3D] = []
	for no in raiz.find_children("*", "MeshInstance3D", true, false):
		var mi := no as MeshInstance3D
		if mi.mesh == null or bool(mi.get_meta("rigida", false)):
			continue
		lista.append(mi)
	return lista


## Transformação da malha no espaço da raiz.
static func _relativo(raiz: Node3D, no: Node3D) -> Transform3D:
	var t := Transform3D()
	var n: Node = no
	while n != null and n != raiz:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Troca a malha por uma versão com ossos e pesos e liga a Skin.
## A malha é "assada" no espaço da raiz (vértices, normais e tangentes) e o
## nó passa a ser filho direto da raiz, sem transformação: assim o Skin fica
## simples (bind = inverso do repouso do osso) e a pele não sai do lugar.
## pesos(p) devolve [osso_a, osso_b, peso_a, peso_b] para um ponto no espaço
## da raiz; tipo identifica o esqueleto no cache.
static func _prender(sk: Skeleton3D, raiz: Node3D, mi: MeshInstance3D, tipo: String, pesos: Callable) -> void:
	var m := _relativo(raiz, mi)
	var chave := "%d|%s|%s" % [mi.mesh.get_instance_id(), str(m), tipo]
	var nova: ArrayMesh = _cache_malhas.get(chave, null)
	if nova == null:
		nova = ArrayMesh.new()
		var origem := mi.mesh
		var bn := m.basis.inverse().transposed()
		for s in origem.get_surface_count():
			var arr := origem.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ossos := PackedInt32Array()
			var ws := PackedFloat32Array()
			ossos.resize(vs.size() * 4)
			ws.resize(vs.size() * 4)
			for v in vs.size():
				var p := m * vs[v]
				vs[v] = p
				var q: Array = pesos.call(p)
				ossos[v * 4] = int(q[0])
				ossos[v * 4 + 1] = int(q[1])
				ws[v * 4] = float(q[2])
				ws[v * 4 + 1] = float(q[3])
			arr[Mesh.ARRAY_VERTEX] = vs
			if arr[Mesh.ARRAY_NORMAL] is PackedVector3Array:
				var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for v in ns.size():
					ns[v] = (bn * ns[v]).normalized()
				arr[Mesh.ARRAY_NORMAL] = ns
			if arr[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
				var ts: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
				for v in ts.size() / 4:
					var t := (m.basis * Vector3(ts[v * 4], ts[v * 4 + 1], ts[v * 4 + 2])).normalized()
					ts[v * 4] = t.x
					ts[v * 4 + 1] = t.y
					ts[v * 4 + 2] = t.z
				arr[Mesh.ARRAY_TANGENT] = ts
			arr[Mesh.ARRAY_BONES] = ossos
			arr[Mesh.ARRAY_WEIGHTS] = ws
			nova.add_surface_from_arrays(origem.surface_get_primitive_type(s), arr)
			nova.surface_set_material(s, origem.surface_get_material(s))
		_cache_malhas[chave] = nova
	var mats: Array = []
	for s in mi.get_surface_override_material_count():
		mats.append(mi.get_surface_override_material(s))
	var pai := mi.get_parent()
	if pai != raiz:
		pai.remove_child(mi)
		raiz.add_child(mi)
	mi.transform = Transform3D.IDENTITY
	mi.mesh = nova
	for s in mats.size():
		if mats[s] != null:
			mi.set_surface_override_material(s, mats[s])
	# a pele dobra além da caixa original: folga no recorte de visibilidade
	mi.extra_cull_margin = maxf(mi.extra_cull_margin, nova.get_aabb().size.length() * 0.15)
	var skin := Skin.new()
	for b in sk.get_bone_count():
		skin.add_bind(b, sk.get_bone_global_rest(b).affine_inverse())
	mi.skin = skin
	mi.skeleton = mi.get_path_to(sk)

class_name ModelosCriaturas
## =============================================================================
##  Criaturas esculpidas em alta resolução (inimigos orgânicos).
##  As malhas vêm de res://modelos3d/criaturas.glb, gerado por
##  ferramentas/esculpir/criaturas.py. Cada nó do .glb se chama
##  "<modelo>_<pivô>__<campo>" e já está nas coordenadas do pivô, então aqui
##  só montamos a hierarquia animável e escolhemos os materiais de cada campo.
##
##  Mesmas medidas, pivôs e metadados dos modelos procedurais de Modelos:
##    peixe       anim_cauda (pivô na raiz da cauda)
##    agua_viva   anim_pulso (sino), anim_tentaculos, virar = false
##    tubarao     anim_cauda
##    torre_coral cabeca (mira o jogador), virar = false
##    vespa       anim_asas (2 pivôs), velocidade_asas = 40
##    libelula    anim_asas (4 pivôs), velocidade_asas = 28
##    besouro     — (casco inteiro investe contra a nave)
##    planta      cabeca (mira o jogador), virar = false
##    esporo      anim_pulso (corpo), anim_rotor (raiz), virar = false
##
##  chefe("vespa") monta a VESPA-RAINHA de Verdânia (esculpida em escala 1:5 e
##  aumentada 5x), com os mesmos pivôs e metadados de Modelos.chefe_vespa():
##    anim_asas (4 pivôs), velocidade_asas = 22, fracos (2 olhos + 2 glândulas
##    de veneno), nucleo (coroa) e escudo.
##
##  criar() e chefe() devolvem null se o .glb não existir (o chamador usa o
##  procedural).
##
##  Desempenho: até ~35 mil triângulos por criatura comum e ~145 mil na rainha
##  (nenhuma malha acima de ~21 mil; o Godot gera LODs na importação). Malhas
##  e materiais são compartilhados entre todas as instâncias de cada tipo.
## =============================================================================

const GLB := "res://modelos3d/criaturas.glb"
const TIPOS := ["peixe", "agua_viva", "tubarao", "torre_coral", "vespa", "libelula", "besouro", "planta", "esporo"]

## Materiais por criatura (em cache: todos os inimigos do mesmo tipo dividem).
static var _mats: Dictionary = {}


static func criar(tipo: String) -> Node3D:
	if not TIPOS.has(tipo):
		return null
	var hi := Modelos.malhas_glb(GLB)
	if hi.is_empty():
		return null
	# confere se o modelo pedido está mesmo no arquivo (glb antigo/parcial)
	var tem := false
	for nome in hi:
		if String(nome).begins_with(tipo + "_"):
			tem = true
			break
	if not tem:
		return null
	match tipo:
		"peixe":
			return peixe(hi)
		"agua_viva":
			return agua_viva(hi)
		"tubarao":
			return tubarao(hi)
		"torre_coral":
			return torre_coral(hi)
		"vespa":
			return vespa(hi)
		"libelula":
			return libelula(hi)
		"besouro":
			return besouro(hi)
		"planta":
			return planta(hi)
		"esporo":
			return esporo(hi)
	return null


## Chefes deste módulo (Modelos.chefe_vespa() tenta este antes do procedural).
static func chefe(tipo: String) -> Node3D:
	if tipo != "vespa":
		return null
	var hi := Modelos.malhas_glb(GLB)
	if not hi.has("rainha_torax__quitina"):
		return null
	return rainha(hi)


## Encaixa as malhas "<tipo>_<pivô>__*" no nó dado.
static func _por(pai: Node3D, hi: Dictionary, tipo: String, pivo: String) -> void:
	Modelos._encaixar(pai, hi, tipo + "_" + pivo, _materiais(tipo))


## Olho composto: o brilho acompanha o relevo das facetas (cristas acesas,
## covinhas mais escuras), em vez de um brilho chapado que apaga o detalhe.
static func _olho_facetado(cor: Color, forca: float) -> ShaderMaterial:
	return Modelos.shader_mat("quitina", {"cor_clara": cor * 0.8, "cor_escura": cor * 0.12, "cor_quina": Color(1.0, 0.9, 0.7), "iridescencia": 0.2, "metal": 0.3, "rugos": 0.08, "pontos": 0.0, "cor_emissao": cor, "emissao": forca})


static func _sem_sombra(no: Node) -> void:
	for c in no.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# -----------------------------------------------------------------------------
#  Modelos
# -----------------------------------------------------------------------------
## Piranha-placoderma cibernética: a cauda balança em Y a partir da raiz.
static func peixe(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	_por(r, hi, "peixe", "corpo")
	var cauda := Modelos.pivo(r, Vector3(0, 0, 1.6))
	_por(cauda, hi, "peixe", "cauda")
	r.set_meta("anim_cauda", cauda)
	return r


## Medusa: o sino pulsa (escala), os braços e filamentos giram devagar.
static func agua_viva(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	var sino := Modelos.pivo(r)
	_por(sino, hi, "agua_viva", "sino")
	var tent := Modelos.pivo(r)
	_por(tent, hi, "agua_viva", "tentaculos")
	_sem_sombra(tent)
	r.set_meta("anim_pulso", sino)
	r.set_meta("anim_tentaculos", tent)
	r.set_meta("virar", false)
	return r


## Tubarão blindado: cauda com propulsores balança em Y.
static func tubarao(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	_por(r, hi, "tubarao", "corpo")
	var cauda := Modelos.pivo(r, Vector3(0, 0, 2.6))
	_por(cauda, hi, "tubarao", "cauda")
	r.set_meta("anim_cauda", cauda)
	return r


## Torreta de coral: a base fica parada, a cabeça (sifão-canhão) mira.
static func torre_coral(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	_por(r, hi, "torre_coral", "base")
	var cabeca := Modelos.pivo(r, Vector3(0, 1.4, 0))
	_por(cabeca, hi, "torre_coral", "cabeca")
	r.set_meta("cabeca", cabeca)
	r.set_meta("virar", false)
	return r


## Vespa: um pivô por lado na raiz das asas (cada um leva as duas asas).
static func vespa(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	_por(r, hi, "vespa", "corpo")
	var asas: Array = []
	for lado in [-1.0, 1.0]:
		var p := Modelos.pivo(r, Vector3(0.4 * lado, 0.5, -0.1))
		_por(p, hi, "vespa", "asa_d" if lado > 0.0 else "asa_e")
		_sem_sombra(p)
		asas.append([p, lado])
	r.set_meta("anim_asas", asas)
	r.set_meta("velocidade_asas", 40.0)
	return r


## Libélula: quatro asas, cada uma no seu pivô (1 = par da frente).
static func libelula(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	_por(r, hi, "libelula", "corpo")
	var asas: Array = []
	for frente in [-0.35, 0.35]:
		var par := "asa1_" if frente < 0.0 else "asa2_"
		for lado in [-1.0, 1.0]:
			var p := Modelos.pivo(r, Vector3(0.35 * lado, 0.4, frente))
			p.rotation_degrees.y = -6.0 * lado * signf(frente)
			_por(p, hi, "libelula", par + ("d" if lado > 0.0 else "e"))
			_sem_sombra(p)
			asas.append([p, lado])
	r.set_meta("anim_asas", asas)
	r.set_meta("velocidade_asas", 28.0)
	return r


## Besouro-rinoceronte: casco único (investe em linha reta).
static func besouro(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	_por(r, hi, "besouro", "corpo")
	return r


## Planta carnívora: caule fixo, a cabeça-vagem mira o jogador.
static func planta(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	_por(r, hi, "planta", "base")
	var cabeca := Modelos.pivo(r, Vector3(0, 4.4, 0))
	_por(cabeca, hi, "planta", "cabeca")
	r.set_meta("cabeca", cabeca)
	r.set_meta("virar", false)
	return r


## Vagem de esporos: o corpo pulsa, a coroa de espinhos gira com a raiz.
static func esporo(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	var corpo := Modelos.pivo(r)
	_por(corpo, hi, "esporo", "corpo")
	_por(r, hi, "esporo", "espinhos")
	r.set_meta("anim_pulso", corpo)
	r.set_meta("anim_rotor", r)
	r.set_meta("virar", false)
	return r


# -----------------------------------------------------------------------------
#  Chefe: Vespa-Rainha de Verdânia
# -----------------------------------------------------------------------------
## A rainha foi esculpida em escala 1:5: cada malha entra aumentada 5x, mas os
## pivôs ficam nas posições do modelo procedural (mesma colisão e animação).
const ESC_RAINHA := 5.0


static func _por_rainha(pai: Node3D, hi: Dictionary, pivo: String) -> void:
	var antes := pai.get_child_count()
	_por(pai, hi, "rainha", pivo)
	for i in range(antes, pai.get_child_count()):
		var c := pai.get_child(i) as Node3D
		if c:
			c.scale = Vector3.ONE * ESC_RAINHA


## Vespa-rainha colossal: cápsula de quitina lapidada, mandíbulas serrilhadas,
## gáster telescópico listrado de ouro e ferrão farpado. Pontos fracos: os dois
## olhos compostos e as duas glândulas de veneno; núcleo: a gema da coroa.
static func rainha(hi: Dictionary) -> Node3D:
	var r := Node3D.new()
	for peca in ["cabeca", "torax", "gaster"]:
		_por_rainha(r, hi, peca)
	var asas: Array = []
	for frente in [-1.5, 1.5]:
		for lado in [-1.0, 1.0]:
			var p := Modelos.pivo(r, Vector3(3.0 * lado, 3.6, frente))
			_por_rainha(p, hi, ("asa1_" if frente < 0.0 else "asa2_") + ("d" if lado > 0.0 else "e"))
			_sem_sombra(p)
			asas.append([p, lado])
	r.set_meta("anim_asas", asas)
	r.set_meta("velocidade_asas", 22.0)
	var fracos: Array = []
	for lado in [-1.0, 1.0]:
		var sufixo := "d" if lado > 0.0 else "e"
		var olho := Modelos.pivo(r, Vector3(2.7 * lado, 1.6, -9.2))
		_por_rainha(olho, hi, "olho_" + sufixo)
		fracos.append({"no": olho, "raio": 1.9, "hp": 30.0})
		var saco := Modelos.pivo(r, Vector3(5.6 * lado, -1.2, 4.5))
		_por_rainha(saco, hi, "saco_" + sufixo)
		fracos.append({"no": saco, "raio": 2.0, "hp": 36.0})
	var coroa := Modelos.pivo(r, Vector3(0, 4.6, -6.5))
	_por_rainha(coroa, hi, "coroa")
	var escudo := Modelos._escudo(coroa, Vector3.ZERO, 2.9, Color(1.0, 0.5, 1.0))
	r.set_meta("fracos", fracos)
	r.set_meta("nucleo", {"no": coroa, "raio": 2.0, "hp": 85.0})
	r.set_meta("escudo", escudo)
	return r


# -----------------------------------------------------------------------------
#  Materiais (campo da escultura -> material). Os shaders orgânicos leem a
#  oclusão (R) e a convexidade (G) gravadas nas cores dos vértices.
#  Todo dicionário precisa da chave "pele" (padrão de Modelos._encaixar).
# -----------------------------------------------------------------------------
static func _materiais(tipo: String) -> Dictionary:
	if _mats.has(tipo):
		return _mats[tipo]
	var d: Dictionary = {}
	match tipo:
		"peixe":
			d = {
				"pele": Modelos.shader_mat("escamas", {"geometrico": true, "cor_a": Color(0.22, 0.56, 0.62), "cor_b": Color(0.03, 0.11, 0.17), "cor_brilho": Color(0.3, 0.9, 1.0)}),
				"placa": Modelos.shader_mat("metal_nobre", {"cor": Color(0.62, 0.68, 0.74), "cor_patina": Color(0.05, 0.22, 0.26), "metal": 0.72, "rugos": 0.36, "emissao": 0.03, "patina_qtd": 0.6}),
				"barbatana": Modelos.shader_mat("membrana", {"cor_raiz": Color(0.04, 0.18, 0.26), "cor_borda": Color(0.3, 0.78, 0.95), "cor_brilho": Color(0.3, 0.9, 1.0)}),
				"dente": Modelos.shader_mat("metal_nobre", {"cor": Color(0.92, 0.9, 0.82), "cor_patina": Color(0.4, 0.32, 0.2), "metal": 0.15, "rugos": 0.3, "emissao": 0.0, "patina_qtd": 0.4}),
				"olho": Modelos.brilho(Color(1.0, 0.45, 0.1), 5.0),
				"luz": Modelos.brilho(Color(0.2, 0.9, 1.0), 2.8),
				"pupila": Modelos.mat(Color(0.02, 0.0, 0.0), 0.2, 0.3),
			}
		"tubarao":
			d = {
				"pele": Modelos.shader_mat("pele", {"cor_clara": Color(0.44, 0.48, 0.54), "cor_escura": Color(0.15, 0.18, 0.23), "cor_vinco": Color(0.04, 0.04, 0.06), "cor_veios": Color(1.0, 0.25, 0.1), "veios": 0.06, "cor_borda": Color(0.5, 0.75, 0.9), "borda": 0.1, "escala": 1.3}),
				"placa": Modelos.shader_mat("metal_nobre", {"cor": Color(0.5, 0.53, 0.58), "cor_patina": Color(0.3, 0.1, 0.05), "metal": 0.75, "rugos": 0.34, "emissao": 0.02, "patina_qtd": 0.7}),
				"dente": Modelos.shader_mat("metal_nobre", {"cor": Color(0.86, 0.87, 0.9), "cor_patina": Color(0.3, 0.1, 0.06), "metal": 0.85, "rugos": 0.18, "emissao": 0.02, "patina_qtd": 0.3}),
				"olho": Modelos.brilho(Color(1.0, 0.12, 0.06), 6.0),
				"luz": Modelos.brilho(Color(1.0, 0.18, 0.06), 4.0),
				"propulsor": Modelos.brilho(Color(1.0, 0.5, 0.12), 5.0),
			}
		"torre_coral":
			d = {
				"rocha": Modelos.shader_mat("pele", {"cor_clara": Color(0.46, 0.4, 0.36), "cor_escura": Color(0.2, 0.17, 0.18), "cor_vinco": Color(0.05, 0.04, 0.05), "veios": 0.0, "borda": 0.04, "escala": 1.3}),
				"coral": Modelos.shader_mat("metal_nobre", {"cor": Color(0.98, 0.36, 0.45), "cor_patina": Color(0.4, 0.06, 0.18), "metal": 0.05, "rugos": 0.55, "emissao": 0.28, "patina_qtd": 0.45}),
				"pele": Modelos.shader_mat("pele", {"cor_clara": Color(0.86, 0.46, 0.58), "cor_escura": Color(0.45, 0.14, 0.32), "cor_vinco": Color(0.14, 0.02, 0.08), "cor_veios": Color(1.0, 0.55, 0.85), "veios": 0.25, "cor_borda": Color(1.0, 0.5, 0.75), "borda": 0.2, "escala": 2.0}),
				"casca": Modelos.shader_mat("metal_nobre", {"cor": Color(0.9, 0.34, 0.3), "cor_patina": Color(0.28, 0.04, 0.12), "metal": 0.08, "rugos": 0.5, "emissao": 0.16, "patina_qtd": 0.8}),
				"olho": Modelos.brilho(Color(1.0, 0.85, 0.25), 5.0),
				"luz": Modelos.brilho(Color(1.0, 0.5, 0.8), 3.0),
				"pupila": Modelos.mat(Color(0.03, 0.0, 0.01), 0.2, 0.3),
			}
		"vespa":
			var preto := Modelos.shader_mat("quitina", {"cor_clara": Color(0.1, 0.09, 0.08), "cor_escura": Color(0.01, 0.01, 0.01), "iridescencia": 0.35, "metal": 0.5, "rugos": 0.2})
			d = {
				"pele": preto,
				"preto": preto,
				"amarelo": Modelos.shader_mat("quitina", {"cor_clara": Color(1.0, 0.72, 0.06), "cor_escura": Color(0.35, 0.14, 0.0), "iridescencia": 0.1, "metal": 0.25, "rugos": 0.24}),
				"olho": _olho_facetado(Color(1.0, 0.18, 0.04), 2.8),
				"luz": Modelos.brilho(Color(1.0, 0.45, 0.1), 4.0),
				"membrana": Modelos.vidro(Color(0.75, 0.55, 0.3), 0.2),
				"veia": Modelos.mat(Color(0.14, 0.09, 0.03), 0.4, 0.4),
			}
		"libelula":
			var casca := Modelos.shader_mat("quitina", {"cor_clara": Color(0.1, 0.56, 0.62), "cor_escura": Color(0.01, 0.08, 0.1), "iridescencia": 0.7, "metal": 0.75, "rugos": 0.16, "cor_brilho": Color(0.0, 0.3, 0.35)})
			d = {
				"pele": casca,
				"casca": casca,
				"escuro": Modelos.shader_mat("quitina", {"cor_clara": Color(0.05, 0.07, 0.08), "cor_escura": Color(0.01, 0.01, 0.01), "iridescencia": 0.3, "metal": 0.5, "rugos": 0.25}),
				"olho": _olho_facetado(Color(0.25, 1.0, 0.4), 1.3),
				"luz": Modelos.brilho(Color(0.3, 1.0, 0.8), 3.0),
				"membrana": Modelos.vidro(Color(0.4, 1.0, 0.8), 0.22),
				"veia": Modelos.mat(Color(0.05, 0.14, 0.14), 0.6, 0.35),
			}
		"besouro":
			var casca_b := Modelos.shader_mat("quitina", {"cor_clara": Color(0.1, 0.52, 0.26), "cor_escura": Color(0.0, 0.07, 0.03), "iridescencia": 0.8, "metal": 0.8, "rugos": 0.14})
			d = {
				"pele": casca_b,
				"casca": casca_b,
				"escuro": Modelos.shader_mat("quitina", {"cor_clara": Color(0.07, 0.07, 0.06), "cor_escura": Color(0.01, 0.01, 0.01), "iridescencia": 0.25, "metal": 0.5, "rugos": 0.3}),
				"olho": _olho_facetado(Color(1.0, 0.75, 0.1), 3.2),
				"luz": Modelos.brilho(Color(0.4, 1.0, 0.3), 3.0),
			}
		"planta":
			var espinho := Modelos.shader_mat("metal_nobre", {"cor": Color(0.86, 0.8, 0.6), "cor_patina": Color(0.4, 0.14, 0.1), "metal": 0.1, "rugos": 0.4, "emissao": 0.0, "patina_qtd": 0.5})
			var caule := Modelos.shader_mat("pele", {"cor_clara": Color(0.3, 0.56, 0.16), "cor_escura": Color(0.08, 0.2, 0.05), "cor_vinco": Color(0.02, 0.06, 0.02), "cor_veios": Color(0.7, 1.0, 0.2), "veios": 0.12, "cor_borda": Color(0.6, 1.0, 0.3), "borda": 0.1, "escala": 1.5})
			d = {
				"pele": caule,
				"caule": caule,
				"folha": Modelos.shader_mat("membrana", {"cor_raiz": Color(0.07, 0.24, 0.05), "cor_borda": Color(0.45, 0.78, 0.15), "cor_brilho": Color(0.6, 1.0, 0.2)}),
				"espinho": espinho,
				"dente": espinho,
				"bulbo": Modelos.shader_mat("pele", {"cor_clara": Color(0.72, 0.18, 0.44), "cor_escura": Color(0.3, 0.04, 0.18), "cor_vinco": Color(0.08, 0.0, 0.05), "cor_veios": Color(0.7, 1.0, 0.2), "veios": 0.35, "cor_borda": Color(1.0, 0.4, 0.7), "borda": 0.15, "escala": 1.8}),
				"garganta": Modelos.shader_mat("pele", {"cor_clara": Color(0.95, 0.38, 0.3), "cor_escura": Color(0.5, 0.08, 0.1), "cor_vinco": Color(0.15, 0.0, 0.02), "cor_veios": Color(0.8, 1.0, 0.2), "veios": 0.3, "borda": 0.0, "escala": 2.5}),
				"luz": Modelos.brilho(Color(0.7, 1.0, 0.2), 4.0),
			}
		"esporo":
			var placa := Modelos.shader_mat("quitina", {"cor_clara": Color(0.5, 0.54, 0.2), "cor_escura": Color(0.1, 0.1, 0.03), "cor_quina": Color(0.85, 1.0, 0.5), "iridescencia": 0.3, "metal": 0.35, "rugos": 0.32, "escala": 2.0})
			d = {
				"pele": placa,
				"placa": placa,
				"junta": Modelos.shader_mat("quitina", {"cor_clara": Color(0.3, 0.07, 0.26), "cor_escura": Color(0.04, 0.01, 0.04), "iridescencia": 0.0, "metal": 0.1, "rugos": 0.6, "pontos": 0.1}),
				"espinho": Modelos.shader_mat("quitina", {"cor_clara": Color(0.38, 0.2, 0.36), "cor_escura": Color(0.08, 0.03, 0.08), "iridescencia": 0.3, "metal": 0.2, "rugos": 0.35}),
				"luz": Modelos.brilho(Color(0.6, 1.0, 0.2), 3.2),
			}
		"agua_viva":
			var sino := Modelos.shader_mat("bioluminescente", {"cor": Color(0.7, 0.3, 1.0), "cor_brilho": Color(0.4, 0.7, 1.0)})
			d = {
				"pele": sino,
				"sino": sino,
				"nucleo": Modelos.brilho(Color(1.0, 0.4, 0.9), 3.5),
				"luz": Modelos.brilho(Color(0.45, 0.9, 1.0), 3.0),
				"braco": Modelos.shader_mat("bioluminescente", {"cor": Color(0.9, 0.4, 1.0), "cor_brilho": Color(0.9, 0.5, 1.0), "pulso_vel": 3.0}),
				"tentaculo": Modelos.brilho(Color(0.5, 0.6, 1.0, 0.8), 1.8, true),
			}
		"rainha":
			var quitina := Modelos.shader_mat("quitina", {"cor_clara": Color(0.15, 0.1, 0.2), "cor_escura": Color(0.012, 0.008, 0.02), "cor_quina": Color(0.9, 0.7, 1.0), "iridescencia": 0.55, "metal": 0.6, "rugos": 0.34, "escala": 2.6, "pontos": 0.12})
			d = {
				"pele": quitina,
				"quitina": quitina,
				"veia": quitina,
				"ouro": Modelos.shader_mat("quitina", {"cor_clara": Color(1.0, 0.66, 0.12), "cor_escura": Color(0.3, 0.12, 0.01), "cor_quina": Color(1.0, 0.95, 0.7), "iridescencia": 0.12, "metal": 0.78, "rugos": 0.24, "escala": 2.6, "pontos": 0.08}),
				"junta": Modelos.shader_mat("quitina", {"cor_clara": Color(0.32, 0.07, 0.09), "cor_escura": Color(0.04, 0.01, 0.015), "iridescencia": 0.0, "metal": 0.1, "rugos": 0.55, "pontos": 0.1}),
				"luz": Modelos.brilho(Color(1.0, 0.3, 0.9), 4.0),
				"nucleo": Modelos.shader_mat("quitina", {"cor_clara": Color(1.0, 0.4, 1.0), "cor_escura": Color(0.4, 0.05, 0.35), "cor_quina": Color(1.0, 0.9, 1.0), "iridescencia": 0.3, "metal": 0.2, "rugos": 0.05, "pontos": 0.0, "cor_emissao": Color(1.0, 0.3, 1.0), "emissao": 4.0}),
				"olho": Modelos.shader_mat("quitina", {"cor_clara": Color(0.9, 0.12, 0.04), "cor_escura": Color(0.15, 0.0, 0.0), "cor_quina": Color(1.0, 0.7, 0.4), "iridescencia": 0.2, "metal": 0.3, "rugos": 0.1, "pontos": 0.0, "cor_emissao": Color(1.0, 0.14, 0.04), "emissao": 3.6}),
				"veneno": Modelos.shader_mat("quitina", {"cor_clara": Color(0.5, 1.0, 0.15), "cor_escura": Color(0.08, 0.25, 0.0), "cor_quina": Color(0.9, 1.0, 0.6), "iridescencia": 0.15, "metal": 0.1, "rugos": 0.12, "pontos": 0.0, "cor_emissao": Color(0.5, 1.0, 0.15), "emissao": 3.4}),
				"membrana": Modelos.vidro(Color(0.6, 0.42, 0.24), 0.2),
			}
	_mats[tipo] = d
	return d

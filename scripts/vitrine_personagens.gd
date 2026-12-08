extends RefCounted
## =============================================================================
##  Montagens de teste para a vitrine (ferramenta de desenvolvimento):
##    --vitrine=hd --script=res://scripts/vitrine_personagens.gd --tipo=...
##  tipos:
##    busto:ID[:papel]     um busto (ex.: busto:piloto_mulher_capacete)
##    corpo:ID[:papel]     um corpo inteiro
##    giro:ID[:papel]      frente / três-quartos / costas lado a lado
##    par                  os dois pilotos lado a lado (protagonista e ala)
##    prisao:TEMA          prisão com o povo dentro
## =============================================================================


static func criar(tipo: String) -> Node3D:
	var n := _criar(tipo)
	if n != null:
		n.add_child(Estudio.new())
	return n


## Luz de retrato: principal quente, contraluz fria discreta, preenchimento.
class Estudio extends Node3D:
	func _ready() -> void:
		for l in get_parent().get_parent().get_children():
			if l is DirectionalLight3D:
				(l as DirectionalLight3D).light_energy *= 0.25
		var chave := DirectionalLight3D.new()
		chave.light_color = Color(1.0, 0.94, 0.86)
		chave.light_energy = 2.2
		chave.shadow_enabled = true
		add_child(chave)
		chave.look_at_from_position(Vector3(-1.2, 1.4, -1.8), Vector3.ZERO)
		var rec := DirectionalLight3D.new()
		rec.light_color = Color(0.6, 0.8, 1.0)
		rec.light_energy = 1.4
		add_child(rec)
		rec.look_at_from_position(Vector3(1.5, 0.8, 1.6), Vector3.ZERO)
		var pre := DirectionalLight3D.new()
		pre.light_color = Color(1.0, 0.95, 0.9)
		pre.light_energy = 0.5
		add_child(pre)
		pre.look_at_from_position(Vector3(1.5, 0.2, -1.2), Vector3.ZERO)


static func _criar(tipo: String) -> Node3D:
	var p := tipo.split(":")
	var papel := p[2] if p.size() > 2 else ""
	match p[0]:
		"busto":
			return ModelosPovos.busto(p[1], papel)
		"corpo":
			return ModelosPovos.corpo(p[1], papel)
		"giro":
			var r := Node3D.new()
			var angs := [0.0, -40.0, 180.0]
			for i in 3:
				var c := ModelosPovos.corpo(p[1], papel)
				if c == null:
					return null
				c.rotation_degrees.y = angs[i]
				c.position.x = -(i - 1) * 0.95
				r.add_child(c)
			return r
		"par":
			var r := Node3D.new()
			var a := ModelosPovos.corpo("piloto_homem", "protagonista")
			var b := ModelosPovos.corpo("piloto_mulher", "ala")
			if a == null or b == null:
				return null
			a.position.x = -0.5
			b.position.x = 0.5
			r.add_child(a)
			r.add_child(b)
			return r
		"bustos":
			# os dois pilotos lado a lado, com e sem capacete (giro opcional em p[1])
			var r := Node3D.new()
			var ids := ["piloto_homem", "piloto_homem_capacete", "piloto_mulher", "piloto_mulher_capacete"]
			var papeis := ["protagonista", "protagonista", "ala", "ala"]
			if p.size() > 2 and p[2] == "rostos":
				ids = ["piloto_homem", "piloto_mulher"]
				papeis = ["protagonista", "ala"]
			var giro := float(p[1]) if p.size() > 1 and p[1] != "" else -18.0
			for i in ids.size():
				var b := ModelosPovos.busto(ids[i], papeis[i])
				if b == null:
					return null
				b.rotation_degrees.y = giro
				b.position.x = -(i - (ids.size() - 1) * 0.5) * 0.56
				r.add_child(b)
			return r
		"imperadores":
			var r := Node3D.new()
			for i in 3:
				var b := ModelosPovos.busto("imperador_%d" % (i + 1))
				if b == null:
					return null
				b.position.x = -(i - 1) * 0.75
				b.rotation_degrees.y = -15.0
				r.add_child(b)
			return r
		"retratos":
			# os retratos holográficos do HUD (piloto e ala de capacete, e quem mais houver)
			var r := Node3D.new()
			var camada := CanvasLayer.new()
			r.add_child(camada)
			var linha := HBoxContainer.new()
			linha.add_theme_constant_override("separation", 24)
			linha.position = Vector2(40, 60)
			camada.add_child(linha)
			for q in ["piloto", "ala", "vega", "lira"]:
				var ret := Retrato.new()
				linha.add_child(ret)
				ret.mostrar(q, q == "piloto" or q == "ala")
				ret.falar(q == "piloto")
			return r
		"prisao":
			return ModelosPovos.prisao(p[1])
	return null

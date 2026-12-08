class_name Terreno
extends MeshInstance3D
## =============================================================================
##  Chão infinito das fases planetárias. A malha acompanha o trilho e o shader
##  calcula a altura em coordenadas do mundo, então o relevo parece parado
##  enquanto a malha "anda". A mesma função de altura existe aqui em GDScript
##  para posicionar plantas, rochas e torres exatamente no chão.
## =============================================================================

var params: Dictionary = {
	"t_base": 0.0, "t_amp": 1.0, "t_canyon_ini": 45.0, "t_canyon_fim": 110.0,
	"t_canyon_alt": 40.0, "t_vale": 0.0, "t_meandro": 18.0, "t_fundo": 0.0,
}
var passo := 2.5
var largura := 440.0
var profundidade := 900.0
var atras := 70.0
var material: ShaderMaterial


func configurar(p: Dictionary, cores: Dictionary) -> void:
	for k in p:
		if k == "largura" or k == "passo":
			continue
		params[k] = p[k]
	passo = 3.5 if Game.qualidade() == 0 else 2.5
	# fases de relevo plano podem pedir uma malha mais larga e mais leve
	if p.has("passo"):
		passo = float(p["passo"])
	if p.has("largura"):
		largura = float(p["largura"])
	var pm := PlaneMesh.new()
	pm.size = Vector2(largura, profundidade)
	pm.subdivide_width = int(largura / passo) - 1
	pm.subdivide_depth = int(profundidade / passo) - 1
	mesh = pm
	var todos := params.duplicate()
	for k in cores:
		todos[k] = cores[k]
	material = Shaders.material("terreno", todos)
	material_override = material
	var fundo := float(params["t_base"]) - float(params["t_fundo"]) - 20.0
	custom_aabb = AABB(Vector3(-largura * 0.5, minf(-80.0, fundo), -profundidade * 0.5), Vector3(largura, 260.0 + maxf(0.0, -80.0 - fundo), profundidade))


func seguir(z_trilho: float) -> void:
	position.z = snappedf(z_trilho - profundidade * 0.5 + atras, passo)


## Mesma fórmula do shader "terreno" (Shaders.TERRENO).
func altura(x: float, z: float) -> float:
	var h := sin(x * 0.031 + sin(z * 0.011) * 2.0) * 3.5
	h += sin(z * 0.023 + x * 0.012) * 3.0
	h += sin(x * 0.071 - z * 0.052 + 1.7) * 1.4
	h += sin(x * 0.13 + z * 0.11) * 0.6
	h *= float(params["t_amp"])
	var ax := absf(x + sin(z * 0.004) * float(params["t_meandro"]))
	var c := smoothstep(float(params["t_canyon_ini"]), float(params["t_canyon_fim"]), ax)
	h += c * c * float(params["t_canyon_alt"]) * (0.8 + 0.2 * sin(z * 0.017 + x * 0.05))
	h -= float(params["t_vale"]) * (1.0 - smoothstep(0.0, 24.0, ax))
	h -= float(params["t_fundo"]) * perfil(z) * (1.0 - c)
	return h + float(params["t_base"])


## Trechos do leito que afundam mais ou menos (0..1). Igual ao shader.
static func perfil(z: float) -> float:
	var a := sin(z * 0.0021 + 0.7) * 0.5 + 0.5
	var b := sin(z * 0.0057 + 2.1) * 0.5 + 0.5
	return clampf(a * 0.65 + b * 0.35, 0.0, 1.0)


## Centro do cânion (o vale serpenteia).
func centro_canion(z: float) -> float:
	return -sin(z * 0.004) * float(params["t_meandro"])

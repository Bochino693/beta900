class_name Cabine
extends Node3D
## =============================================================================
##  Interior da cabine da X-1 (visão em primeira pessoa): canopi panorâmico de
##  caça moderno, painel baixo e largo com cinco telas desenhadas por shader
##  (sistemas, velocidade, radar, status da nave com o emblema da TEG e
##  navegação), placa do emblema da TEG, luz de alerta na borda da viseira,
##  manche lateral que acompanha o controle e manete que acompanha a
##  velocidade. (A mira fica lá fora, no ponto de convergência dos canhões —
##  ver NaveJogador.)
##  O nó fica na posição dos olhos do piloto, olhando para -Z (medidas em metros).
## =============================================================================

## Perfis de cabine, um por nave da TEG. Cada perfil diz qual canopi esculpido
## montar (ModelosNaves), onde ficam os olhos do piloto (em relação ao pivô da
## nave), o campo de visão e a ÁREA LIVRE DO VIDRO na tela — a fração da tela
## sem painel, colunas nem moldura. Tudo o que é desenhado sobre a vista (nomes
## do mapa, marcadores, avisos) fica dentro dela, então uma nave com vidro
## maior ou painel mais baixo ganha mais espaço de visão sem mexer no resto.
## A nave equipada no hangar (slot "nave" do Inventario) escolhe o perfil;
## --nave=ID força um perfil para testar. "camera" = (altura, distância) da
## câmera externa atrás da nave; "silhueta" = desenho da tela de status.
const PERFIS := {
	"x1": {
		"nome": "X-1",
		"modelo": "cabine_interior",
		"olhos": Vector3(0, 0.5, -0.75),
		"fov": 80.0,
		# vidro livre: entre as colunas do canopi, abaixo da moldura e acima do painel
		"vista": Rect2(0.11, 0.075, 0.78, 0.6),
		# aviso projetado no vidro, abaixo do centro da vista
		"aviso": Vector3(0, -0.12, -0.9),
		"camera": Vector2(1.7, 7.4),
		"silhueta": 0,
	},
	# X-2 Harpia (Ato II): canopi blindado — para-brisa pentagonal entre pilares
	# grossos, sobrancelha em V no alto e painel alto sob capota funda. Menos
	# vidro que a X-1: a vista útil é mais estreita e começa mais alto.
	"harpia": {
		"nome": "X-2 Harpia",
		"modelo": "cabine_harpia",
		"olhos": Vector3(0, 0.72, -1.5),
		"fov": 76.0,
		"vista": Rect2(0.17, 0.17, 0.66, 0.5),
		"aviso": Vector3(0, -0.06, -0.9),
		"camera": Vector2(2.05, 8.7),
		"silhueta": 1,
	},
}
const PERFIL_PADRAO := "x1"

const MAX_CONTATOS := 32
const TIPOS_CONTATO := {"inimigo": 0.0, "item": 1.0, "buraco": 2.0, "planeta": 3.0, "portal": 4.0}
enum { SISTEMAS, VELOCIDADE, RADAR, STATUS, NAV }

## Telas da cabine: vidro escuro com o conteúdo desenhado em vetor (nítido em
## qualquer distância), sem textura. p em metros a partir do centro da tela.
const TELA_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform int modo = 0;
uniform vec2 tam = vec2(0.21, 0.15);
uniform float val_a = 1.0;
uniform float val_b = 1.0;
uniform float alerta = 0.0;
uniform vec2 entrada = vec2(0.0);
uniform float fase = 0.0;
uniform float liga = 1.0;
uniform vec4 contatos[32];
uniform int n_contatos = 0;
uniform int silhueta = 0;
#EMBLEMA
const vec3 CIANO = vec3(0.3, 0.85, 1.0);
const vec3 AMBAR = vec3(1.0, 0.62, 0.15);
const vec3 VERDE = vec3(0.35, 1.0, 0.6);
const vec3 VERMELHO = vec3(1.0, 0.2, 0.12);
const vec3 LARANJA = vec3(1.0, 0.45, 0.1);

float cobre(float d, float px) {
	return 1.0 - smoothstep(-px, px, d);
}
float caixa(vec2 p, vec2 b) {
	vec2 d = abs(p) - b;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}
// barra em segmentos (enche da esquerda para a direita)
vec3 barra(vec2 p, vec2 c, vec2 meia, float v, vec3 cor, float px) {
	vec2 q = p - c;
	float dentro = cobre(caixa(q, meia), px);
	float n = 24.0;
	float t = (q.x + meia.x) / (2.0 * meia.x);
	float i = floor(t * n);
	float f = fract(t * n);
	float vao = smoothstep(0.1, 0.22, f) * (1.0 - smoothstep(0.86, 0.98, f));
	float cheio = step((i + 0.5) / n, v);
	vec3 s = mix(cor * 0.07, cor * (1.1 + 0.5 * t), cheio) * vao;
	float borda = cobre(abs(caixa(q, meia + vec2(0.0024))) - 0.00045, px);
	return s * dentro + cor * 0.35 * borda;
}
// régua de marcas a cada 10% (as de 0, 50 e 100% mais altas)
vec3 regua(vec2 p, vec2 c, float meia, vec3 cor, float px) {
	vec2 q = p - c;
	float t = (q.x + meia) / (2.0 * meia) * 10.0;
	float k = floor(t + 0.5);
	float dx = abs(t - k) / 10.0 * 2.0 * meia;
	float h = mod(k, 5.0) < 0.5 ? 0.0032 : 0.0017;
	float dentro = step(-0.5, k) * step(k, 10.5);
	return cor * 0.5 * cobre(dx - 0.0005, px) * cobre(abs(q.y + h * 0.5) - h * 0.5, px) * dentro;
}
vec3 fundo(vec2 p, float px) {
	vec2 h = tam * 0.5;
	vec3 c = vec3(0.005, 0.011, 0.017) * (1.0 + 0.7 * p.y / h.y);
	vec2 g = abs(fract(p / 0.01) - 0.5) * 0.01;
	c += CIANO * 0.014 * cobre(min(g.x, g.y) - 0.0003, px) * (1.0 - smoothstep(0.0015, 0.004, px));
	float vin = smoothstep(0.0, 0.025, min(h.x - abs(p.x), h.y - abs(p.y)));
	c *= 0.5 + 0.5 * vin;
	float d = caixa(p, h - vec2(0.004));
	c += CIANO * 0.16 * cobre(abs(d) - 0.00035, px);
	vec2 a = abs(p) - (h - vec2(0.004));
	c += CIANO * 0.7 * step(-0.012, a.x) * step(-0.012, a.y) * cobre(abs(d) - 0.0007, px);
	return c;
}
float x1(vec2 p) {
	// a X-1 vista de cima (nariz para cima): fuselagem, asa delta, motores
	float d = teg_tri(p, vec2(0.0, 0.046), vec2(-0.009, -0.03), vec2(0.009, -0.03));
	d = min(d, teg_tri(p, vec2(0.0, 0.022), vec2(-0.05, -0.024), vec2(0.05, -0.024)));
	d = min(d, caixa(p - vec2(0.0, -0.026), vec2(0.014, 0.012)));
	d = min(d, caixa(vec2(abs(p.x), p.y) - vec2(0.0105, -0.041), vec2(0.0045, 0.006)));
	d = min(d, teg_tri(vec2(abs(p.x), p.y), vec2(0.016, -0.012), vec2(0.022, -0.036), vec2(0.016, -0.036)));
	return d;
}
vec2 hp(float x, float z) {
	return vec2(x, -(z + 0.45)) * 0.0128;
}
float harpia(vec2 p) {
	// a X-2 Harpia vista de cima: bico, corpo, naceles, asas de enflechamento
	// negativo com os casulos dos canhões, canards e bocais retangulares
	vec2 q = vec2(abs(p.x), p.y);
	float d = teg_tri(q, hp(0.0, -4.45), hp(0.84, -1.05), hp(0.0, -1.05));
	d = min(d, caixa(q - hp(0.0, 0.0), vec2(0.84, 1.05) * 0.0128));
	d = min(d, caixa(q - hp(0.62, 0.95), vec2(0.5, 2.0) * 0.0128));
	d = min(d, teg_tri(q, hp(1.0, -0.38), hp(3.3, -1.25), hp(1.0, 2.15)));
	d = min(d, teg_tri(q, hp(3.3, -1.25), hp(3.3, -0.46), hp(1.0, 2.15)));
	d = min(d, caixa(q - hp(3.32, -1.2), vec2(0.13, 1.4) * 0.0128));
	d = min(d, teg_tri(q, hp(0.4, -2.95), hp(1.35, -2.3), hp(0.4, -1.75)));
	d = min(d, caixa(q - hp(0.62, 3.13), vec2(0.3, 0.23) * 0.0128));
	return d;
}
void fragment() {
	vec2 p = (vec2(UV.x, 1.0 - UV.y) - 0.5) * tam;
	float px = max(fwidth(p.x), fwidth(p.y)) * 0.75;
	vec3 c = fundo(p, px);
	if (modo == 0) {
		// SISTEMAS: escudo e turbo
		vec3 ce = mix(VERMELHO, CIANO, smoothstep(0.2, 0.45, val_a));
		ce *= val_a < 0.3 ? 0.55 + 0.45 * step(0.5, fract(TIME * 2.5)) : 1.0;
		c += barra(p, vec2(0.0, 0.018), vec2(0.088, 0.0078), val_a, ce, px);
		c += regua(p, vec2(0.0, 0.0062), 0.088, ce, px);
		c += barra(p, vec2(0.0, -0.044), vec2(0.088, 0.0078), val_b, AMBAR, px);
		c += regua(p, vec2(0.0, -0.0558), 0.088, AMBAR, px);
	} else if (modo == 1) {
		// VELOCIDADE: arco em segmentos aberto embaixo, faixa de turbo no fim
		vec2 q = p - vec2(0.0, -0.004);
		float r = length(q);
		float t = (atan(q.x, q.y) + 2.25) / 4.5;
		float no_arco = step(0.0, t) * step(t, 1.0);
		float n = 30.0;
		float f = fract(t * n);
		float cheio = step((floor(t * n) + 0.5) / n, val_a);
		vec3 cv = mix(VERDE, CIANO, t);
		float anel = cobre(abs(r - 0.054) - 0.0058, px) * no_arco * smoothstep(0.1, 0.2, f) * (1.0 - smoothstep(0.8, 0.9, f));
		c += anel * mix(cv * 0.07, cv * 1.5, cheio);
		c += CIANO * 0.3 * cobre(abs(r - 0.0645) - 0.0004, px) * no_arco;
		c += VERMELHO * 0.7 * cobre(abs(r - 0.0645) - 0.001, px) * step(0.8, t) * no_arco;
		float tk = abs(fract(t * 10.0 + 0.5) - 0.5) / 10.0 * 4.5 * r;
		c += CIANO * 0.5 * cobre(tk - 0.0005, px) * cobre(abs(r - 0.0675) - 0.0022, px) * no_arco;
	} else if (modo == 2) {
		// RADAR: anéis, varredura com rastro, cone à frente e contatos
		float R = min(tam.x, tam.y) * 0.5 - 0.009;
		float r = length(p);
		float ang = atan(p.x, p.y);
		float dentro = cobre(r - R, px);
		float varr = mod(TIME * 1.7, TAU);
		float atras = mod(varr - ang + TAU, TAU);
		c += CIANO * 0.2 * exp(-atras * 2.4) * dentro;
		c += CIANO * 0.9 * cobre(min(atras, TAU - atras) * r - 0.0005, px) * dentro;
		c += CIANO * 0.04 * step(abs(ang), 0.62) * dentro;
		for (int k = 1; k <= 3; k++) {
			c += CIANO * (k == 3 ? 0.6 : 0.2) * cobre(abs(r - R * float(k) / 3.0) - 0.00045, px);
		}
		c += CIANO * 0.16 * cobre(min(abs(p.x), abs(p.y)) - 0.0003, px) * dentro;
		float a30 = abs(fract(ang / 0.5235988 + 0.5) - 0.5) * 0.5235988 * r;
		c += CIANO * 0.6 * cobre(a30 - 0.0005, px) * step(R - 0.0055, r) * step(r, R);
		for (int i = 0; i < 32; i++) {
			if (i >= n_contatos) {
				break;
			}
			vec4 k = contatos[i];
			vec2 q = p - k.xy * R;
			vec3 cc = k.w < 0.5 ? VERMELHO : (k.w < 1.5 ? vec3(1.0, 0.85, 0.2) : (k.w < 2.5 ? vec3(0.75, 0.35, 1.0)
					: (k.w < 3.5 ? vec3(0.3, 0.8, 1.0) : VERDE)));
			float idade = mod(varr - atan(k.x, k.y) + TAU, TAU);
			float luz = 0.5 + 0.5 * exp(-idade * 1.3);
			float d = abs(q.x) + abs(q.y) - 0.0045;
			float alt = k.z > 0.2 ? teg_seg(q, vec2(0.0, 0.0045), vec2(0.0, 0.009))
					: (k.z < -0.2 ? teg_seg(q, vec2(0.0, -0.0045), vec2(0.0, -0.009)) : 1.0);
			d = min(d, alt - 0.0007);
			c += cc * luz * (2.2 * cobre(d, px) + 0.3 * exp(-length(q) / 0.0055));
		}
		c += LARANJA * 1.6 * cobre(teg_tri(p, vec2(0.0, 0.0075), vec2(-0.0055, -0.0055), vec2(0.0055, -0.0055)), px);
	} else if (modo == 3) {
		// STATUS: a X-1 de cima no campo de escudo facetado + emblema da TEG
		vec3 ce = mix(VERMELHO, CIANO, smoothstep(0.2, 0.5, val_a));
		vec2 q = p - vec2(-0.008, -0.005);
		float d = silhueta == 1 ? harpia(q) : x1(q);
		c += ce * 0.22 * cobre(d, px) + ce * 1.3 * cobre(abs(d) - 0.0005, px);
		float hx = max(abs(q.x) * 0.866 + q.y * 0.5, abs(q.y));
		hx = max(hx, abs(q.x) * 0.866 - q.y * 0.5);
		float pisca = val_a < 0.3 ? 0.4 + 0.6 * step(0.5, fract(TIME * 3.0)) : 1.0;
		c += ce * (0.25 + 0.9 * val_a) * pisca * cobre(abs(hx - 0.049) - 0.0007, px);
		c += ce * 0.05 * val_a * cobre(hx - 0.049, px);
		vec3 ec;
		float ea;
		float em;
		vec2 pe = (p - vec2(-0.064, 0.044)) / 0.0145;
		emblema_teg(pe, px / 0.0145 * 1.3, ec, ea, em);
		c = mix(c, ec * 0.95, ea);
		// três indicadores à direita (motor, armas, escudo)
		for (int j = 0; j < 3; j++) {
			float y = 0.03 - float(j) * 0.024;
			float val = j == 2 ? val_a : 1.0;
			vec3 cj = j == 2 ? ce : VERDE;
			c += barra(p, vec2(0.066, y), vec2(0.011, 0.0032), val, cj, px);
			c += cj * 1.4 * cobre(caixa(p - vec2(0.066, y + 0.0085), vec2(0.0022)), px);
		}
	} else {
		// NAV: horizonte sintético (inclina com a curva, sobe/desce com o
		// arfagem), chão em grade de perspectiva que corre com a velocidade,
		// escada de arfagem e o símbolo fixo da nave no centro
		float b = -entrada.x * 0.3;
		vec2 q = vec2(cos(b) * p.x - sin(b) * p.y, sin(b) * p.x + cos(b) * p.y);
		float y = q.y - (0.006 - entrada.y * 0.012);
		float chao = step(y, 0.0);
		// ponto do chão (altura 1, distância focal 0.08) sob este pixel
		float z = 0.08 / max(-y, 0.0006);
		vec2 g = vec2(q.x * z / 0.08 * 1.6, z * 0.8 + fase);
		vec2 w = fwidth(g);
		vec2 dl = abs(fract(g - 0.5) - 0.5) / max(w, vec2(1e-4));
		float linha = 1.0 - min(min(dl.x, dl.y), 1.0);
		c += chao * VERDE * (0.5 * linha * exp(-z * 0.12) * smoothstep(0.0, 0.003, -y) + 0.035 * exp(-z * 0.2));
		c += (1.0 - chao) * CIANO * 0.06 * exp(-max(y, 0.0) * 50.0);
		c += CIANO * 0.9 * cobre(abs(y) - 0.0005, px);
		// escada de arfagem: traços a cada 0.018 acima e abaixo do horizonte
		for (int k = -2; k <= 2; k++) {
			if (k == 0) {
				continue;
			}
			float yk = y - float(k) * 0.018;
			float meio = k > 0 ? 0.014 : 0.01;
			float traco = cobre(abs(yk) - 0.0004, px) * step(0.006, abs(q.x)) * step(abs(q.x), meio);
			c += CIANO * 0.45 * traco;
		}
		// símbolo da nave (fixo): asas em "gaivota" e ponto central
		float sn = teg_seg(vec2(abs(p.x), p.y), vec2(0.007, 0.0), vec2(0.02, 0.0));
		sn = min(sn, teg_seg(vec2(abs(p.x), p.y), vec2(0.007, 0.0), vec2(0.0035, -0.0035)));
		sn = min(sn, caixa(p, vec2(0.0012)));
		c += LARANJA * 1.5 * cobre(sn - 0.0006, px);
	}
	c *= liga;
	if (alerta > 0.0) {
		vec2 h = tam * 0.5;
		float bd = min(h.x - abs(p.x), h.y - abs(p.y));
		c += VERMELHO * alerta * (0.5 + 0.5 * sin(TIME * 12.0)) * exp(-bd * 160.0) * 0.8;
	}
	ALBEDO = c;
}
"""

static var _shader_tela: Shader = null

var _mat_sis: ShaderMaterial
var _mat_vel: ShaderMaterial
var _mat_radar: ShaderMaterial
var _mat_status: ShaderMaterial
var _mat_nav: ShaderMaterial
var _txt_vel: Label3D
var _txt_escudo: Label3D
var _txt_turbo: Label3D
var _txt_alerta: Label3D
var _txt_status: Label3D
var _manche: Node3D
var _manete: Node3D
var _mat_alerta: StandardMaterial3D
var _contatos := PackedVector4Array()
var _t := 0.0
var _fase_nav := 0.0
var _manete_a := 0.25
var _manche_r := Vector3.ZERO
var _hd := false


## Nave que o piloto voa agora (o perfil de cabine dela): a equipada no
## hangar do piloto (no Aventura, a do simulador); --nave=ID força uma.
static func id_nave() -> String:
	var id := str(Game.args.get("nave", Inventario.nave_equipada()))
	return id if PERFIS.has(id) else PERFIL_PADRAO


static func perfil(id: String = "") -> Dictionary:
	return PERFIS[id if PERFIS.has(id) else id_nave()]


## Olhos do piloto em relação ao pivô da nave (a câmera de cabine fica aqui).
static func olhos() -> Vector3:
	return perfil()["olhos"]


static func fov() -> float:
	return float(perfil()["fov"])


## Câmera externa: (altura, distância) atrás do pivô da nave.
static func camera_externa() -> Vector2:
	return perfil().get("camera", Vector2(1.7, 7.4))


## Área livre do vidro em pixels, para uma tela deste tamanho.
static func vista_livre(tela: Vector2) -> Rect2:
	var v: Rect2 = perfil()["vista"]
	return Rect2(v.position * tela, v.size * tela)


static func _shader() -> Shader:
	if _shader_tela == null:
		_shader_tela = Shader.new()
		_shader_tela.code = TELA_SHADER.replace("#EMBLEMA", Shaders.EMBLEMA_FN)
	return _shader_tela


func _ready() -> void:
	# cabine esculpida (naves.glb): canopi, painel, consoles, manche, manete,
	# vidro e emblema; sem o .glb, uma reserva simples com os mesmos pivôs
	var cab: Node3D
	var p := perfil()
	var hd: Variant = Modelos.do_modulo("criar", str(p["modelo"]))
	if hd is Node3D:
		cab = hd as Node3D
		_hd = true
	else:
		cab = _estrutura_reserva()
	add_child(cab)
	_manche = cab.get_meta("manche")
	_manete = cab.get_meta("manete", null)
	_mat_sis = _tela(cab, "tela_esq", SISTEMAS)
	_mat_vel = _tela(cab, "tela_dir", VELOCIDADE)
	_mat_radar = _tela(cab, "tela_cen", RADAR)
	_mat_status = _tela(cab, "tela_sis", STATUS)
	_mat_nav = _tela(cab, "tela_nav", NAV)
	_mat_status.set_shader_parameter("silhueta", int(p.get("silhueta", 0)))
	_contatos.resize(MAX_CONTATOS)
	# textos (fonte de campo de distância: nítida a qualquer distância)
	var t_esq: Node3D = cab.get_meta("tela_esq")
	var t_dir: Node3D = cab.get_meta("tela_dir")
	var t_nav: Node3D = cab.get_meta("tela_nav")
	var ciano := Color(0.45, 0.9, 1.0)
	_texto(t_esq, "ESCUDO", Vector3(-0.088, 0.041, 0.003), 34, ciano, HORIZONTAL_ALIGNMENT_LEFT)
	_txt_escudo = _texto(t_esq, "100%", Vector3(0.088, 0.041, 0.003), 34, ciano, HORIZONTAL_ALIGNMENT_RIGHT)
	_texto(t_esq, "TURBO", Vector3(-0.088, -0.021, 0.003), 34, Color(1.0, 0.75, 0.3), HORIZONTAL_ALIGNMENT_LEFT)
	_txt_turbo = _texto(t_esq, "100%", Vector3(0.088, -0.021, 0.003), 34, Color(1.0, 0.75, 0.3), HORIZONTAL_ALIGNMENT_RIGHT)
	_txt_vel = _texto(t_dir, "0", Vector3(0.0, 0.008, 0.003), 84, Color(0.6, 1.0, 0.8))
	_texto(t_dir, "m/s", Vector3(0.0, -0.024, 0.003), 26, Color(0.45, 0.85, 0.7))
	_txt_status = _texto(t_dir, "", Vector3(0.0, -0.06, 0.003), 24, Color(0.8, 0.65, 1.0))
	_texto(t_nav, "NAV", Vector3(-0.072, 0.047, 0.003), 26, ciano, HORIZONTAL_ALIGNMENT_LEFT)
	# luz de alerta: a fenda na borda da viseira acende e pisca
	_mat_alerta = StandardMaterial3D.new()
	_mat_alerta.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_alerta.albedo_color = Color(0.12, 0.015, 0.01)
	var p_alerta: Node3D = cab.get_meta("alerta")
	var qa := QuadMesh.new()
	qa.size = cab.get_meta("tam_alerta", Vector2(0.25, 0.008))
	var la := MeshInstance3D.new()
	la.mesh = qa
	la.material_override = _mat_alerta
	p_alerta.add_child(la)
	# aviso projetado no vidro, abaixo do centro da vista
	_txt_alerta = Label3D.new()
	_txt_alerta.font = UI.fonte_titulo()
	_txt_alerta.font_size = 44
	_txt_alerta.pixel_size = 0.0007
	_txt_alerta.modulate = Color(2.0, 0.42, 0.3)
	_txt_alerta.outline_size = 0
	_txt_alerta.shaded = false
	_txt_alerta.position = p["aviso"]
	add_child(_txt_alerta)
	Modelos.desligar_sombras(self)


## Tela: quadro com o shader no pivô (que já está no plano do vidro, +Z para o piloto).
func _tela(cab: Node3D, nome: String, modo: int) -> ShaderMaterial:
	var pivo: Node3D = cab.get_meta(nome)
	var tam: Vector2 = cab.get_meta("tam_" + nome, Vector2(0.2, 0.15))
	var m := ShaderMaterial.new()
	m.shader = _shader()
	m.set_shader_parameter("modo", modo)
	m.set_shader_parameter("tam", tam)
	var q := QuadMesh.new()
	q.size = tam
	var mi := MeshInstance3D.new()
	mi.name = "Vidro"
	mi.mesh = q
	mi.material_override = m
	mi.position = Vector3(0, 0, 0.0015)
	pivo.add_child(mi)
	return m


## Reserva sem o .glb: painel, moldura e manche simples, com os mesmos pivôs
## da cabine esculpida (ModelosNaves.TELAS).
func _estrutura_reserva() -> Node3D:
	var r := Node3D.new()
	r.name = "CabineReserva"
	var metal := Modelos.mat(Color(0.2, 0.21, 0.23), 0.6, 0.45)
	var painel := Modelos.mat(Color(0.07, 0.075, 0.085), 0.25, 0.65)
	var laranja := Modelos.mat(Color(1.0, 0.42, 0.08), 0.2, 0.42, Color(1.0, 0.35, 0.05), 0.2)
	for lado in [-1.0, 1.0]:
		var col: Array = ModelosNaves.CAB_COLUNA
		for i in range(col.size() - 1):
			var a: Vector3 = col[i]
			var b: Vector3 = col[i + 1]
			_viga(r, Vector3(a.x * lado, a.y, a.z), Vector3(b.x * lado, b.y, b.z), 0.06, metal)
	_viga(r, Vector3(-0.655, 0.36, -0.495), Vector3(0.655, 0.36, -0.495), 0.05, metal)
	Modelos.parte(r, Modelos.cubo(), painel, Vector3(0, -0.45, -0.74), Vector3(-28, 0, 0), Vector3(1.5, 0.4, 0.3))
	Modelos.parte(r, Modelos.cubo(), laranja, Vector3(0, -0.26, -0.735), Vector3.ZERO, Vector3(1.4, 0.008, 0.01))
	for nome in ["tela_esq", "tela_dir", "tela_cen", "tela_sis", "tela_nav", "alerta"]:
		var t := Modelos.pivo(r, ModelosNaves.TELAS[nome][0])
		t.rotation_degrees = ModelosNaves.TELAS[nome][1]
		r.set_meta(nome, t)
		r.set_meta("tam_" + nome, ModelosNaves.TELAS[nome][2])
	var manche := Modelos.pivo(r, ModelosNaves.CAB_MANCHE)
	Modelos.parte(manche, Modelos.cubo(), painel, Vector3(0, 0.08, 0), Vector3(-12, 0, 0), Vector3(0.035, 0.16, 0.045))
	r.set_meta("manche", manche)
	return r


func _viga(pai: Node3D, a: Vector3, b: Vector3, espessura: float, m: Material) -> void:
	var d := b - a
	Modelos.parte_dir(pai, Modelos.cubo(), m, (a + b) * 0.5, d, Vector3(espessura, d.length(), espessura * 1.3))


func _texto(pai: Node3D, txt: String, pos: Vector3, tamanho: int, cor: Color,
		alinhar: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.font = UI.fonte_titulo()
	l.font_size = tamanho
	l.pixel_size = 0.0003
	l.modulate = Color(cor.r * 1.7, cor.g * 1.7, cor.b * 1.7)
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.horizontal_alignment = alinhar
	l.line_spacing = -2.0
	l.position = pos
	l.offset = Vector2.ZERO
	pai.add_child(l)
	return l


static func cor_contato(tipo: String) -> Color:
	match tipo:
		"item":
			return Color(1.0, 0.85, 0.2)
		"buraco":
			return Color(0.75, 0.35, 1.0)
		"planeta":
			return Color(0.3, 0.8, 1.0)
		"portal":
			return Color(0.4, 1.0, 0.6)
	return Color(1.0, 0.2, 0.15)


## contatos: Array de [posição local em relação à nave (Vector3), tipo (String)].
## alcance: distância (m) representada pela borda do radar.
func atualizar(delta: float, vel: float, vel_max: float, escudo: float, energia: float, contatos: Array, alcance: float, entrada: Vector2, alerta: float, texto_alerta: String = "", status: String = "") -> void:
	_t += delta
	escudo = clampf(escudo, 0.0, 1.0)
	energia = clampf(energia, 0.0, 1.0)
	var fv := clampf(vel / maxf(vel_max, 1.0), 0.0, 1.0)
	# as telas "ligam" no primeiro meio segundo
	var liga := clampf(_t * 2.5, 0.0, 1.0) * (0.85 + 0.15 * float(int(_t * 30.0) % 2)) if _t < 0.4 else 1.0
	_mat_sis.set_shader_parameter("val_a", escudo)
	_mat_sis.set_shader_parameter("val_b", energia)
	_mat_vel.set_shader_parameter("val_a", fv)
	_mat_status.set_shader_parameter("val_a", escudo)
	_fase_nav = fmod(_fase_nav + vel * delta * 0.02, 1000.0)
	_mat_nav.set_shader_parameter("fase", _fase_nav)
	_mat_nav.set_shader_parameter("entrada", entrada)
	for m in [_mat_sis, _mat_vel, _mat_radar, _mat_status, _mat_nav]:
		(m as ShaderMaterial).set_shader_parameter("liga", liga)
		(m as ShaderMaterial).set_shader_parameter("alerta", alerta)
	_txt_escudo.text = "%d%%" % roundi(escudo * 100.0)
	_txt_turbo.text = "%d%%" % roundi(energia * 100.0)
	_txt_vel.text = str(int(vel))
	_txt_status.text = status
	# radar: frente da nave (-Z) = topo; a altura vira marca acima/abaixo
	var n := 0
	for c in contatos:
		if n >= MAX_CONTATOS:
			break
		var p: Vector3 = c[0]
		var plano := Vector2(p.x, p.z)
		if plano.length() > alcance:
			plano = plano.normalized() * alcance
		var r := plano / maxf(alcance, 1.0)
		_contatos[n] = Vector4(r.x, -r.y, clampf(p.y / maxf(alcance, 1.0) * 4.0, -1.0, 1.0),
				float(TIPOS_CONTATO.get(str(c[1]), 0.0)))
		n += 1
	_mat_radar.set_shader_parameter("contatos", _contatos)
	_mat_radar.set_shader_parameter("n_contatos", n)
	# manche lateral (curso curto) e manete (acompanha a velocidade)
	var k := 1.0 - exp(-14.0 * delta)
	_manche_r = _manche_r.lerp(Vector3(entrada.y * 0.22, 0.0, -entrada.x * 0.22), k)
	_manche.rotation = _manche_r
	if _manete:
		_manete_a = lerpf(_manete_a, lerpf(0.3, -0.38, fv), 1.0 - exp(-5.0 * delta))
		_manete.rotation.x = _manete_a
	var pisca := 0.5 + 0.5 * sin(_t * 12.0)
	var e := 0.12 + alerta * 7.0 * pisca
	_mat_alerta.albedo_color = Color(1.0 * e, 0.16 * e, 0.1 * e)
	_txt_alerta.text = texto_alerta
	_txt_alerta.visible = texto_alerta != "" and pisca > 0.25

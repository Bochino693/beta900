class_name UI
## =============================================================================
##  Fábrica de interface: fontes, tema visual, rótulos, barras e painéis.
##
##  Fontes (todas com licença OFL em res://fontes):
##    Michroma ............ títulos e letreiros (larga, geométrica)
##    Rajdhani SemiBold ... textos, menus e HUD (técnica, condensada)
##    Share Tech Mono ..... números e telemetria
##  Símbolos que essas fontes não têm (→ ✓ ⚠ •) caem numa fonte do sistema.
## =============================================================================

const COR_PRIMARIA := Color(0.35, 0.85, 1.0)
const COR_DESTAQUE := Color(1.0, 0.78, 0.28)
const COR_PERIGO := Color(1.0, 0.32, 0.25)
const COR_SUCESSO := Color(0.4, 1.0, 0.55)
const COR_TEXTO := Color(0.92, 0.96, 1.0)
const COR_APAGADA := Color(0.55, 0.62, 0.72)

const FONTE_TITULO := "res://fontes/Michroma-Regular.ttf"
const FONTE_TEXTO := "res://fontes/Rajdhani-SemiBold.ttf"
const FONTE_MEDIA := "res://fontes/Rajdhani-Medium.ttf"
const FONTE_MONO := "res://fontes/ShareTechMono-Regular.ttf"

static var _tema: Theme = null
static var _fontes: Dictionary = {}


# -----------------------------------------------------------------------------
#  Fontes
# -----------------------------------------------------------------------------
static func _fonte(caminho: String, msdf: bool) -> Font:
	if _fontes.has(caminho):
		return _fontes[caminho]
	var f: FontFile = null
	if ResourceLoader.exists(caminho):
		f = (load(caminho) as FontFile)
		if f != null:
			f = f.duplicate() as FontFile
	if f == null:
		var sf := SystemFont.new()
		_fontes[caminho] = sf
		return sf
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	f.generate_mipmaps = true
	if msdf:
		# títulos são animados e escalados: campo de distância = sempre nítido
		f.multichannel_signed_distance_field = true
		f.msdf_pixel_range = 14
		f.msdf_size = 64
	var reserva := SystemFont.new()
	reserva.font_names = PackedStringArray(["Segoe UI Symbol", "Segoe UI", "Noto Sans Symbols 2", "Noto Sans", "DejaVu Sans"])
	f.fallbacks = [reserva]
	_fontes[caminho] = f
	return f


static func fonte_titulo() -> Font:
	return _fonte(FONTE_TITULO, true)


static func fonte_texto() -> Font:
	return _fonte(FONTE_TEXTO, false)


static func fonte_media() -> Font:
	return _fonte(FONTE_MEDIA, false)


static func fonte_mono() -> Font:
	return _fonte(FONTE_MONO, false)


# -----------------------------------------------------------------------------
#  Tema
# -----------------------------------------------------------------------------
static func tema() -> Theme:
	if _tema != null:
		return _tema
	var t := Theme.new()
	t.default_font = fonte_texto()
	t.default_font_size = 24
	# botões: lâminas inclinadas, translúcidas, com filete de luz à esquerda
	t.set_stylebox("normal", "Button", lamina(Color(0.03, 0.06, 0.12, 0.72), Color(0.3, 0.65, 1.0, 0.45), 1, 4))
	t.set_stylebox("hover", "Button", lamina(Color(0.07, 0.16, 0.3, 0.9), COR_PRIMARIA, 1, 6, COR_PRIMARIA))
	t.set_stylebox("pressed", "Button", lamina(Color(0.16, 0.3, 0.5, 0.95), COR_DESTAQUE, 1, 6, COR_DESTAQUE))
	t.set_stylebox("focus", "Button", lamina(Color(0.1, 0.22, 0.4, 0.55), COR_DESTAQUE, 2, 8, COR_DESTAQUE))
	t.set_stylebox("disabled", "Button", lamina(Color(0.04, 0.04, 0.06, 0.6), Color(0.3, 0.3, 0.35, 0.4), 1, 4))
	t.set_color("font_color", "Button", COR_TEXTO)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", COR_DESTAQUE)
	t.set_color("font_hover_pressed_color", "Button", COR_DESTAQUE)
	t.set_color("font_pressed_color", "Button", COR_DESTAQUE)
	t.set_color("font_disabled_color", "Button", COR_APAGADA)
	t.set_color("font_outline_color", "Button", Color(0, 0.02, 0.06, 0.9))
	t.set_constant("outline_size", "Button", 3)
	t.set_font_size("font_size", "Button", 26)
	t.set_font("font", "Button", fonte_texto())
	t.set_stylebox("panel", "PanelContainer", caixa(Color(0.015, 0.035, 0.08, 0.86), Color(0.3, 0.7, 1.0, 0.38), 1, 6))
	t.set_font("font", "Label", fonte_texto())
	_tema = t
	return t


static func caixa(fundo: Color, borda: Color, largura: int = 2, raio: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fundo
	s.border_color = borda
	s.set_border_width_all(largura)
	s.set_corner_radius_all(raio)
	s.set_content_margin_all(12)
	s.anti_aliasing = true
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 10
	return s


## Caixa inclinada (paralelogramo) com filete grosso à esquerda e brilho opcional.
static func lamina(fundo: Color, borda: Color, largura: int, filete: int, brilho: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fundo
	s.border_color = borda
	s.set_border_width_all(largura)
	s.border_width_left = filete
	s.set_corner_radius_all(2)
	s.skew = Vector2(0.18, 0.0)
	s.content_margin_left = 28
	s.content_margin_right = 20
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.anti_aliasing = true
	if brilho.a > 0.0:
		s.shadow_color = Color(brilho.r, brilho.g, brilho.b, 0.28)
		s.shadow_size = 12
	return s


## Rótulo com a fonte certa para o tamanho: títulos (>= 40) em Michroma.
static func rotulo(texto: String, tamanho: int = 22, cor: Color = COR_TEXTO, contorno: int = 5) -> Label:
	var l := Label.new()
	l.text = texto
	var ls := LabelSettings.new()
	var titulo := tamanho >= 40
	ls.font = fonte_titulo() if titulo else fonte_texto()
	# Michroma é bem larga: reduz um pouco para caber nos mesmos espaços
	ls.font_size = int(tamanho * 0.82) if titulo else int(tamanho * 1.08)
	ls.font_color = cor
	ls.outline_size = mini(contorno, 3 if not titulo else 8)
	ls.outline_color = Color(0.0, 0.02, 0.06, 0.9)
	ls.shadow_size = 8
	ls.shadow_color = Color(0, 0, 0, 0.5)
	ls.shadow_offset = Vector2(0, 3)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Rótulo de números / telemetria.
static func rotulo_mono(texto: String, tamanho: int = 20, cor: Color = COR_TEXTO) -> Label:
	var l := rotulo(texto, tamanho, cor, 3)
	l.label_settings.font = fonte_mono()
	l.label_settings.font_size = tamanho
	return l


static func barra(cor: Color, largura: float = 280.0, altura: float = 16.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(largura, altura)
	b.show_percentage = false
	b.min_value = 0.0
	b.max_value = 100.0
	b.value = 100.0
	var fundo := StyleBoxFlat.new()
	fundo.bg_color = Color(0.02, 0.03, 0.06, 0.75)
	fundo.border_color = Color(1, 1, 1, 0.18)
	fundo.set_border_width_all(1)
	fundo.skew = Vector2(0.3, 0.0)
	fundo.anti_aliasing = true
	var cheio := StyleBoxFlat.new()
	cheio.bg_color = cor
	cheio.border_color = cor.lightened(0.45)
	cheio.border_width_top = 2
	cheio.skew = Vector2(0.3, 0.0)
	cheio.shadow_color = Color(cor.r, cor.g, cor.b, 0.35)
	cheio.shadow_size = 6
	cheio.anti_aliasing = true
	b.add_theme_stylebox_override("background", fundo)
	b.add_theme_stylebox_override("fill", cheio)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


static func cor_barra(b: ProgressBar, cor: Color) -> void:
	var s := b.get_theme_stylebox("fill") as StyleBoxFlat
	if s:
		s.bg_color = cor
		s.border_color = cor.lightened(0.45)
		s.shadow_color = Color(cor.r, cor.g, cor.b, 0.35)


static func tela_cheia(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE

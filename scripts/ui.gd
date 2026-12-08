class_name UI
## =============================================================================
##  Fábrica de interface: tema visual, rótulos, barras e painéis.
## =============================================================================

const COR_PRIMARIA := Color(0.35, 0.85, 1.0)
const COR_DESTAQUE := Color(1.0, 0.78, 0.28)
const COR_PERIGO := Color(1.0, 0.32, 0.25)
const COR_SUCESSO := Color(0.4, 1.0, 0.55)
const COR_TEXTO := Color(0.92, 0.96, 1.0)
const COR_APAGADA := Color(0.55, 0.62, 0.72)

static var _tema: Theme = null


static func tema() -> Theme:
	if _tema != null:
		return _tema
	var t := Theme.new()
	t.default_font_size = 22
	t.set_stylebox("normal", "Button", caixa(Color(0.04, 0.07, 0.14, 0.9), Color(0.3, 0.65, 1.0, 0.55), 2))
	t.set_stylebox("hover", "Button", caixa(Color(0.08, 0.16, 0.3, 0.95), COR_PRIMARIA, 2))
	t.set_stylebox("pressed", "Button", caixa(Color(0.15, 0.3, 0.5, 1.0), COR_DESTAQUE, 2))
	t.set_stylebox("focus", "Button", caixa(Color(0, 0, 0, 0), COR_DESTAQUE, 3))
	t.set_stylebox("disabled", "Button", caixa(Color(0.05, 0.05, 0.07, 0.7), Color(0.3, 0.3, 0.35, 0.5), 2))
	t.set_color("font_color", "Button", COR_TEXTO)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", COR_DESTAQUE)
	t.set_color("font_hover_pressed_color", "Button", COR_DESTAQUE)
	t.set_color("font_pressed_color", "Button", COR_DESTAQUE)
	t.set_color("font_disabled_color", "Button", COR_APAGADA)
	t.set_font_size("font_size", "Button", 24)
	t.set_stylebox("panel", "PanelContainer", caixa(Color(0.02, 0.04, 0.09, 0.88), Color(0.3, 0.7, 1.0, 0.45), 2, 14))
	_tema = t
	return t


static func caixa(fundo: Color, borda: Color, largura: int = 2, raio: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fundo
	s.border_color = borda
	s.set_border_width_all(largura)
	s.set_corner_radius_all(raio)
	s.set_content_margin_all(10)
	s.anti_aliasing = true
	return s


static func rotulo(texto: String, tamanho: int = 22, cor: Color = COR_TEXTO, contorno: int = 5) -> Label:
	var l := Label.new()
	l.text = texto
	var ls := LabelSettings.new()
	ls.font_size = tamanho
	ls.font_color = cor
	ls.outline_size = contorno
	ls.outline_color = Color(0.0, 0.02, 0.06, 0.95)
	ls.shadow_size = 6
	ls.shadow_color = Color(0, 0, 0, 0.45)
	ls.shadow_offset = Vector2(2, 3)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func barra(cor: Color, largura: float = 280.0, altura: float = 16.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(largura, altura)
	b.show_percentage = false
	b.min_value = 0.0
	b.max_value = 100.0
	b.value = 100.0
	var fundo := caixa(Color(0.02, 0.03, 0.06, 0.8), Color(1, 1, 1, 0.25), 1, 4)
	fundo.set_content_margin_all(0)
	var cheio := caixa(cor, cor.lightened(0.4), 0, 4)
	cheio.set_content_margin_all(0)
	b.add_theme_stylebox_override("background", fundo)
	b.add_theme_stylebox_override("fill", cheio)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


static func cor_barra(b: ProgressBar, cor: Color) -> void:
	var s := b.get_theme_stylebox("fill") as StyleBoxFlat
	if s:
		s.bg_color = cor


static func tela_cheia(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE

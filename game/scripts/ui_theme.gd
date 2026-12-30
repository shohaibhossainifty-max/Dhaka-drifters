extends RefCounted
## Every colour, font size and timing of the menus in one place.

const ACCENT := Color("ffc72c")        # selected, title
const RED := Color("d3202a")
const INK := Color("0b1016")           # dark panels
const TEXT := Color("f4f6f8")
const DIM := Color("b9c2cc")
const GLASS := Color(0.035, 0.05, 0.07, 0.74)
const SLANT := 0.16                    # lean of buttons and panels
const TITLE := 76
const HEAD := 34
const ITEM := 28
const BODY := 20
const SMALL := 16
const T_FOCUS := 0.12                  # seconds
const T_SLIDE := 0.30
const T_ZOOM := 1.5                    # menu camera to race camera
const ORBIT := 0.11                    # radians per second

static var _fonts := {}
static func font(bold := true) -> Font:
	if not _fonts.has(bold):
		var f := SystemFont.new(); f.font_names = PackedStringArray(["Bahnschrift", "Arial Narrow", "Arial"]); f.font_weight = 700 if bold else 400; f.font_stretch = 75 if bold else 87; f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY; _fonts[bold] = f
	return _fonts[bold]

static func label(t: String, size: int, col := TEXT, bold := true) -> Label:
	var l := Label.new(); l.text = t; l.add_theme_font_override("font", font(bold)); l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; return l

static func box(bg: Color, edge := Color.TRANSPARENT, left := 0, slant := SLANT, pad := 18) -> StyleBoxFlat:
	var b := StyleBoxFlat.new(); b.bg_color = bg; b.border_color = edge; b.border_width_left = left; b.skew = Vector2(slant, 0); b.content_margin_left = pad + 6; b.content_margin_right = pad; b.content_margin_top = 8; b.content_margin_bottom = 8; return b

## Button in one of the looks "rail", "main", "small", "tab"
static func button(t: String, look := "small") -> Button:
	var b := Button.new(); b.text = t; b.focus_mode = Control.FOCUS_ALL; var big: bool = look in ["rail", "main"]; b.alignment = HORIZONTAL_ALIGNMENT_LEFT if big else HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_override("font", font()); b.add_theme_font_size_override("font_size", ITEM + 6 if look == "main" else ITEM if look == "rail" else BODY)
	var base: Color = RED if look == "main" else Color(INK, 0.62 if look == "rail" else 0.8)
	b.add_theme_stylebox_override("normal", box(base, ACCENT if look == "main" else Color(1, 1, 1, 0.22), 5 if big else 2)); b.add_theme_stylebox_override("hover", box(base.lightened(0.12), ACCENT, 5 if big else 2)); b.add_theme_stylebox_override("disabled", box(Color(INK, 0.45), Color(1, 1, 1, 0.12), 2))
	b.add_theme_stylebox_override("pressed", box(ACCENT.darkened(0.12), Color.WHITE, 5 if big else 2)); b.add_theme_stylebox_override("hover_pressed", box(ACCENT, Color.WHITE, 5 if big else 2)); var fo := box(ACCENT, Color.WHITE, 8 if big else 4)
	if not big: fo.draw_center = false; fo.border_color = Color.WHITE; fo.set_border_width_all(3)
	b.add_theme_stylebox_override("focus", fo)
	for c: String in ["font_color", "font_hover_color"]: b.add_theme_color_override(c, TEXT)
	for c: String in ["font_pressed_color", "font_hover_pressed_color"]: b.add_theme_color_override(c, INK)
	b.add_theme_color_override("font_focus_color", TEXT); b.add_theme_color_override("font_disabled_color", Color(DIM, 0.75))
	if big:                                                  # the gold focus plate is drawn over the button, so the text is a label above it
		b.text = ""; var l := label(t, ITEM + 6 if look == "main" else ITEM); l.set_anchors_preset(Control.PRESET_FULL_RECT); l.offset_left = 30; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; b.add_child(l); b.set_meta("label", l)
		b.focus_entered.connect(func() -> void: l.add_theme_color_override("font_color", INK)); b.focus_exited.connect(func() -> void: l.add_theme_color_override("font_color", TEXT))
	return b

static func dot(r: int, col: Color) -> ImageTexture:
	var im := Image.create(r * 2, r * 2, false, Image.FORMAT_RGBA8)
	for y in r * 2:
		for x in r * 2: im.set_pixel(x, y, Color(col, clampf(r - Vector2(x + 0.5 - r, y + 0.5 - r).length(), 0, 1)))
	return ImageTexture.create_from_image(im)

static func slider(v: float, lo: float, hi: float, step: float) -> HSlider:
	var s := HSlider.new(); s.min_value = lo; s.max_value = hi; s.step = step; s.value = v; s.custom_minimum_size = Vector2(300, 34); s.focus_mode = Control.FOCUS_ALL
	var a := StyleBoxFlat.new(); a.bg_color = Color(1, 1, 1, 0.20); a.content_margin_top = 4; a.content_margin_bottom = 4; var f := StyleBoxFlat.new(); f.bg_color = ACCENT; f.content_margin_top = 4; f.content_margin_bottom = 4
	s.add_theme_stylebox_override("slider", a); s.add_theme_stylebox_override("grabber_area", f); s.add_theme_stylebox_override("grabber_area_highlight", f); s.add_theme_icon_override("grabber", dot(10, Color.WHITE)); s.add_theme_icon_override("grabber_highlight", dot(13, Color.WHITE)); return s

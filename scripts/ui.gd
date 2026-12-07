class_name GameUI
extends CanvasLayer

## HUD for the tower defense: top bar, build panel, tower inspector and overlays.

const VIEW_W := 1280
const VIEW_H := 720

const DARK := Color("#12161f")
const PANEL := Color("#161d28")
const TEXT := Color("#e6edf7")
const DIM := Color("#8fa3c0")
const ACCENT := Color("#ffd166")

var game: Game = null

var root: Control = null
var gold_label: Label = null
var lives_label: Label = null
var wave_label: Label = null
var status_label: Label = null
var log_label: Label = null
var start_button: Button = null
var tower_buttons: Dictionary = {}
var info_label: Label = null
var upgrade_button: Button = null
var sell_button: Button = null
var hint_label: Label = null
var overlay: ColorRect = null
var overlay_label: Label = null
var restart_button: Button = null


func _ready() -> void:
	layer = 10
	_build()
	game = get_node("../Game") as Game
	if game != null:
		game.attach_ui(self)


func _build() -> void:
	root = Control.new()
	root.position = Vector2.ZERO
	root.size = Vector2(VIEW_W, VIEW_H)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- top bar
	_rect(Vector2(0, 0), Vector2(VIEW_W, 64), DARK)
	_rect(Vector2(0, 62), Vector2(VIEW_W, 2), Color("#3b465c"))

	gold_label = _label(Vector2(16, 12), Vector2(200, 40), 20, ACCENT)
	lives_label = _label(Vector2(232, 12), Vector2(180, 40), 20, Color("#ff7b8a"))
	wave_label = _label(Vector2(420, 12), Vector2(200, 40), 20, TEXT)
	status_label = _label(Vector2(624, 16), Vector2(470, 34), 15, DIM)

	start_button = _button(Vector2(1116, 14), Vector2(148, 36), "START WAVE")
	start_button.pressed.connect(_on_start)

	# --- map frame + log strip
	_rect(Vector2(0, 688), Vector2(960, 32), Color("#0e1418"))
	log_label = _label(Vector2(16, 694), Vector2(928, 22), 13, DIM)

	# --- right panel
	_rect(Vector2(960, 64), Vector2(320, 656), PANEL)
	_rect(Vector2(960, 64), Vector2(2, 656), Color("#3b465c"))

	var title := _label(Vector2(976, 76), Vector2(290, 24), 14, DIM)
	title.text = "BUILD  (keys 1 / 2 / 3)"

	var types := ["arrow", "cannon", "frost"]
	for i in types.size():
		var type_id: String = types[i]
		var b := _button(Vector2(976, 106 + i * 50), Vector2(288, 42), _tower_label(type_id))
		b.pressed.connect(_on_choose.bind(type_id))
		tower_buttons[type_id] = b

	info_label = _label(Vector2(976, 264), Vector2(292, 132), 14, TEXT)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	upgrade_button = _button(Vector2(976, 404), Vector2(140, 40), "UPGRADE")
	upgrade_button.pressed.connect(_on_upgrade)
	sell_button = _button(Vector2(1132, 404), Vector2(140, 40), "SELL")
	sell_button.pressed.connect(_on_sell)

	hint_label = _label(Vector2(976, 456), Vector2(292, 240), 13, DIM)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.text = "Left click: place or inspect\ntRight click / Esc: cancel\nSpace: start wave early\n\nClear all %d waves to win.\nEnemies that reach BASE cost lives." % Wave.MAX_WAVES

	_build_overlay()


func _build_overlay() -> void:
	overlay = ColorRect.new()
	overlay.position = Vector2.ZERO
	overlay.size = Vector2(VIEW_W, VIEW_H)
	overlay.color = Color(0.02, 0.03, 0.05, 0.85)
	overlay.visible = false
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(overlay)

	overlay_label = Label.new()
	overlay_label.position = Vector2(0, 220)
	overlay_label.size = Vector2(VIEW_W, 160)
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	overlay_label.add_theme_font_size_override("font_size", 30)
	overlay_label.add_theme_color_override("font_color", TEXT)
	overlay_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(overlay_label)

	restart_button = Button.new()
	restart_button.position = Vector2(VIEW_W / 2 - 90, 400)
	restart_button.size = Vector2(180, 44)
	restart_button.text = "PLAY AGAIN"
	restart_button.focus_mode = Control.FOCUS_NONE
	_style_button(restart_button)
	restart_button.pressed.connect(_on_restart)
	overlay.add_child(restart_button)


# ------------------------------------------------------------------ widgets

func _rect(pos: Vector2, size: Vector2, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(r)
	return r


func _label(pos: Vector2, size: Vector2, font_size: int, col: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = size
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l


func _button(pos: Vector2, size: Vector2, text: String) -> Button:
	var b := Button.new()
	b.position = pos
	b.size = size
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	_style_button(b)
	root.add_child(b)
	return b


func _tower_label(type_id: String) -> String:
	var t: Dictionary = Tower.TYPES[type_id]
	var key := "1"
	if type_id == "cannon":
		key = "2"
	elif type_id == "frost":
		key = "3"
	return "%s:  %s — %dg" % [key, str(t["name"]).to_upper(), int(t["cost"])]


func _style_button(b: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#1e2836")
	normal.border_color = Color("#3b465c")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 10
	normal.content_margin_right = 10

	var hover := normal.duplicate()
	hover.bg_color = Color("#2a3648")

	var pressed := normal.duplicate()
	pressed.bg_color = Color("#35445a")

	var disabled := normal.duplicate()
	disabled.bg_color = Color("#151b25")
	disabled.border_color = Color("#252d3a")

	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("#5b6474"))
	b.add_theme_font_size_override("font_size", 15)


# ------------------------------------------------------------------ refresh

func refresh(g: Game) -> void:
	if not is_node_ready() or root == null:
		return

	gold_label.text = "%d gold" % g.gold
	lives_label.text = "%d lives" % g.lives
	wave_label.text = "Wave %d / %d" % [g.wave_number, Wave.MAX_WAVES]

	match g.state:
		Game.State.BUILDING:
			status_label.text = "Building phase — wave starts in %.0fs" % g.build_timer
		Game.State.WAVE:
			status_label.text = "Wave %d in progress — %d hostiles remain" % [g.wave_number, g.enemies.size()]
		Game.State.LOST:
			status_label.text = "The base has fallen."
		Game.State.WON:
			status_label.text = "Every wave defeated."

	start_button.disabled = g.state != Game.State.BUILDING
	start_button.text = "START WAVE" if g.state == Game.State.BUILDING else "WAVE RUNNING"
	start_button.tooltip_text = "Space — start now, +%d gold per second left" % Game.EARLY_BONUS_PER_SEC

	for type_id in tower_buttons:
		var b: Button = tower_buttons[type_id]
		b.disabled = g.gold < Tower.cost_of(type_id) or g.state == Game.State.LOST or g.state == Game.State.WON

	if g.selected_tower != null and g.towers.has(g.selected_tower):
		var t := g.selected_tower
		var dmg := t.damage_now()
		var slow_txt := ""
		if t.slow_now() > 0.0:
			slow_txt = "\nSlows %d%% for %.1fs" % [int(round((1.0 - t.slow_now()) * 100)), t.slow_duration_now()]
		var splash_txt := ""
		if t.splash_now() > 0.0:
			splash_txt = "\nSplash radius %d" % int(round(t.splash_now()))
		info_label.text = "%s  (level %d)\nDamage %d   Range %d   Rate %.2fs%s%s\nInvested %d gold · %d shots fired" % [
			t.display_name, t.level,
			int(round(dmg)), int(round(t.range_now())), t.cooldown_now(),
			splash_txt, slow_txt,
			t.invested, t.shots,
		]
		if t.can_upgrade():
			upgrade_button.text = "UPGRADE  %dg" % t.upgrade_cost()
			upgrade_button.disabled = g.gold < t.upgrade_cost()
		else:
			upgrade_button.text = "MAX LEVEL"
			upgrade_button.disabled = true
		sell_button.text = "SELL  %dg" % t.sell_value()
		sell_button.disabled = false
	elif not g.selected_type.is_empty():
		var preview: Dictionary = Tower.TYPES[g.selected_type]
		info_label.text = "Placing: %s\n%s\nCost %d gold — click a free tile." % [
			str(preview["name"]), str(preview["desc"]), int(preview["cost"]),
		]
		upgrade_button.text = "UPGRADE"
		upgrade_button.disabled = true
		sell_button.text = "SELL"
		sell_button.disabled = true
	else:
		info_label.text = "Select a tower to build, or click an existing tower to inspect it."
		upgrade_button.text = "UPGRADE"
		upgrade_button.disabled = true
		sell_button.text = "SELL"
		sell_button.disabled = true

	if not g.messages.is_empty():
		log_label.text = g.messages[g.messages.size() - 1]

	match g.state:
		Game.State.LOST:
			overlay.visible = true
			overlay_label.text = "DEFEAT\n\nThe base fell on wave %d\nScore %d" % [g.wave_number, g.score]
		Game.State.WON:
			overlay.visible = true
			overlay_label.text = "VICTORY!\n\nAll %d waves defeated\nScore %d · %d lives left" % [Wave.MAX_WAVES, g.score, g.lives]
		_:
			overlay.visible = false


# ------------------------------------------------------------------ actions

func _on_start() -> void:
	if game != null:
		game.start_wave_early()


func _on_choose(type_id: String) -> void:
	if game != null:
		game.choose_type(type_id)


func _on_upgrade() -> void:
	if game != null:
		game.upgrade_selected()


func _on_sell() -> void:
	if game != null:
		game.sell_selected()


func _on_restart() -> void:
	if game != null:
		game.reset()

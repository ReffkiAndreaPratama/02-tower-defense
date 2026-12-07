class_name Game
extends Node2D

## Tower defense controller: economy, waves, targeting, projectiles, rendering.

const VIEW_W := 1280
const VIEW_H := 720

const START_GOLD := 250
const START_LIVES := 25
const BUILD_TIME := 12.0
const EARLY_BONUS_PER_SEC := 3

const MAP_RECT := Rect2(LanePath.MAP_X, LanePath.MAP_Y, LanePath.COLS * LanePath.TILE, LanePath.ROWS * LanePath.TILE)

const PROJ_FLYING := -1
const PROJ_FIZZLED := 0
const PROJ_HIT := 1

enum State { BUILDING, WAVE, LOST, WON }

var gold := START_GOLD
var lives := START_LIVES
var score := 0
var wave_number := 0
var state := State.BUILDING
var build_timer := BUILD_TIME

var towers: Array[Tower] = []
var enemies: Array[Enemy] = []
var projectiles: Array[Projectile] = []
var spawn_queue: Array[Dictionary] = []
var spawn_timer := 0.0
var current_hp_mult := 1.0

var selected_type := ""
var selected_tower: Tower = null
var hover_cell := Vector2i(-999, -999)

var messages: Array[String] = []
var ui: GameUI = null
var rng := RandomNumberGenerator.new()

## Incremented every time the map is repainted. Used by the test suite to
## prove the scene actually re-renders after state changes.
var draw_count := 0

## Incremented every simulation frame. The test suite asserts it keeps moving
## so a silently stalled game loop cannot slip through.
var process_count := 0

var _waypoints: Array[Vector2] = []


func _ready() -> void:
	rng.randomize()
	for c in LanePath.waypoints():
		_waypoints.append(LanePath.cell_center(c))
	reset()


func attach_ui(p_ui: GameUI) -> void:
	ui = p_ui
	sync_ui()


func sync_ui() -> void:
	if ui != null:
		ui.refresh(self)


func _log(text: String) -> void:
	messages.append(text)
	if messages.size() > 40:
		messages.pop_front()


# ------------------------------------------------------------------ lifecycle

func reset() -> void:
	gold = START_GOLD
	lives = START_LIVES
	score = 0
	wave_number = 0
	state = State.BUILDING
	build_timer = BUILD_TIME
	towers.clear()
	enemies.clear()
	projectiles.clear()
	spawn_queue.clear()
	spawn_timer = 0.0
	selected_type = ""
	selected_tower = null
	hover_cell = Vector2i(-999, -999)
	messages.clear()
	_log("Build your defenses, then press Start Wave (or Space).")
	sync_ui()


func _process(delta: float) -> void:
	process_count += 1
	tick(delta)
	# CanvasItem does not repaint on its own; the map, towers, enemies and
	# projectiles are all drawn in one pass, and the HUD reads live state.
	queue_redraw()
	sync_ui()


## One simulation step. Kept public so the test suite can drive it directly.
func tick(delta: float) -> void:
	if state == State.BUILDING:
		build_timer = maxf(0.0, build_timer - delta)
		if build_timer <= 0.0:
			start_wave()
		return
	if state != State.WAVE:
		return

	_spawn_step(delta)
	_move_enemies(delta)
	_fire_towers(delta)
	_resolve_projectiles(delta)
	_cull_dead()
	_check_wave_end()


# ------------------------------------------------------------------ waves

func start_wave() -> bool:
	if state != State.BUILDING:
		return false
	wave_number += 1
	current_hp_mult = Wave.hp_mult(wave_number)
	spawn_queue = Wave.build(wave_number)
	spawn_timer = 0.0
	state = State.WAVE
	_log("Wave %d incoming — %d hostiles." % [wave_number, spawn_queue.size()])
	sync_ui()
	return true


## Starts the wave immediately and banks the unused build time as gold.
func start_wave_early() -> bool:
	if state != State.BUILDING:
		return false
	var bonus := int(build_timer) * EARLY_BONUS_PER_SEC
	if bonus > 0:
		gold += bonus
		_log("Early deployment bonus: +%d gold." % bonus)
	build_timer = 0.0
	return start_wave()


func _spawn_step(delta: float) -> void:
	if spawn_queue.is_empty():
		return
	spawn_timer -= delta
	var guard := 0
	while spawn_timer <= 0.0 and not spawn_queue.is_empty() and guard < 64:
		guard += 1
		var entry: Dictionary = spawn_queue.pop_front()
		_spawn(str(entry["type"]))
		spawn_timer += maxf(0.05, float(entry["gap"]))


func _spawn(type: String) -> void:
	var entry_point: Vector2 = LanePath.cell_center(Vector2i(-1, 6))
	enemies.append(Enemy.create(type, entry_point, current_hp_mult))


func _move_enemies(delta: float) -> void:
	if state != State.WAVE:
		return
	var survivors: Array[Enemy] = []
	for e in enemies:
		if not e.alive:
			continue
		if e.advance(delta, _waypoints):
			lives -= e.lives_cost
			_log("A %s breached the gate! (-%d lives)" % [e.display_name, e.lives_cost])
			if lives <= 0:
				lives = 0
				state = State.LOST
			continue
		survivors.append(e)
	enemies = survivors


func _fire_towers(delta: float) -> void:
	for t in towers:
		t.cooldown_left -= delta
		if t.cooldown_left > 0.0:
			continue
		var target := _find_target(t)
		if target == null:
			continue
		projectiles.append(Projectile.from_tower(t, target))
		t.shots += 1
		t.cooldown_left = t.cooldown_now()


func _find_target(t: Tower) -> Enemy:
	var best: Enemy = null
	var best_travel := -1.0
	var r2 := t.range_now() * t.range_now()
	for e in enemies:
		if not e.alive:
			continue
		if t.pos.distance_squared_to(e.pos) > r2:
			continue
		if e.traveled > best_travel:
			best_travel = e.traveled
			best = e
	return best


func _resolve_projectiles(delta: float) -> void:
	var flying: Array[Projectile] = []
	for p in projectiles:
		var status := p.advance(delta)
		if status == PROJ_FLYING:
			flying.append(p)
		elif status == PROJ_HIT:
			_resolve_hit(p)
	projectiles = flying


func _resolve_hit(p: Projectile) -> void:
	var primary := p.target
	if primary == null or not primary.alive:
		return
	_apply_damage(primary, int(round(p.damage)), p)
	if p.splash > 0.0:
		for e in enemies:
			if e == primary or not e.alive:
				continue
			if e.pos.distance_to(primary.pos) <= p.splash:
				_apply_damage(e, int(round(p.damage * 0.7)), p)


func _apply_damage(e: Enemy, amount: int, p: Projectile) -> void:
	if not e.alive:
		return
	if p.slow > 0.0:
		e.apply_slow(p.slow, p.slow_duration)
	if e.take_damage(amount):
		gold += e.bounty
		score += e.bounty


func _cull_dead() -> void:
	var alive: Array[Enemy] = []
	for e in enemies:
		if e.alive:
			alive.append(e)
	enemies = alive


func _check_wave_end() -> void:
	if state != State.WAVE:
		return
	if not spawn_queue.is_empty() or not enemies.is_empty():
		return
	var bonus := Wave.clear_bonus(wave_number)
	gold += bonus
	_log("Wave %d cleared. +%d gold." % [wave_number, bonus])
	if wave_number >= Wave.MAX_WAVES:
		state = State.WON
		_log("All %d waves defeated. VICTORY!" % Wave.MAX_WAVES)
	else:
		state = State.BUILDING
		build_timer = BUILD_TIME
	sync_ui()


# ------------------------------------------------------------------ building

func tower_at(cell: Vector2i) -> Tower:
	for t in towers:
		if t.cell == cell:
			return t
	return null


func over_map(p: Vector2) -> bool:
	return p.x >= MAP_RECT.position.x and p.y >= MAP_RECT.position.y \
		and p.x < MAP_RECT.end.x and p.y < MAP_RECT.end.y


func can_place(type_id: String, cell: Vector2i) -> bool:
	if not LanePath.in_grid(cell):
		return false
	if LanePath.is_lane_cell(cell):
		return false
	if tower_at(cell) != null:
		return false
	if not Tower.TYPES.has(type_id):
		return false
	return gold >= Tower.cost_of(type_id)


func place_tower(type_id: String, cell: Vector2i) -> bool:
	if not can_place(type_id, cell):
		return false
	gold -= Tower.cost_of(type_id)
	var t := Tower.create(type_id, cell)
	towers.append(t)
	_log("Built %s for %d gold." % [t.display_name, Tower.cost_of(type_id)])
	sync_ui()
	return true


func select_tower(t: Tower) -> void:
	selected_tower = t
	selected_type = ""


func clear_selection() -> void:
	selected_tower = null
	selected_type = ""


func choose_type(type_id: String) -> void:
	selected_type = type_id
	selected_tower = null
	sync_ui()


func upgrade_selected() -> bool:
	var t := selected_tower
	if t == null or not t.can_upgrade():
		return false
	var cost := t.upgrade_cost()
	if gold < cost:
		return false
	gold -= cost
	t.upgrade()
	_log("%s upgraded to level %d." % [t.display_name, t.level])
	sync_ui()
	return true


func sell_selected() -> bool:
	var t := selected_tower
	if t == null:
		return false
	var value := t.sell_value()
	gold += value
	towers.erase(t)
	_log("Sold %s for %d gold." % [t.display_name, value])
	selected_tower = null
	sync_ui()
	return true


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if over_map(m.position):
			hover_cell = LanePath.point_to_cell(m.position)
		else:
			hover_cell = Vector2i(-999, -999)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_handle_click(mb.position)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			clear_selection()
			sync_ui()
		return

	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		if key.keycode == KEY_ESCAPE:
			clear_selection()
			sync_ui()
		elif key.keycode == KEY_SPACE:
			start_wave_early()
		elif key.keycode == KEY_1:
			choose_type("arrow")
		elif key.keycode == KEY_2:
			choose_type("cannon")
		elif key.keycode == KEY_3:
			choose_type("frost")


func _handle_click(p: Vector2) -> void:
	if not over_map(p):
		return
	var cell := LanePath.point_to_cell(p)
	if not LanePath.in_grid(cell):
		return
	var existing := tower_at(cell)
	if existing != null:
		select_tower(existing)
		sync_ui()
		return
	if selected_type.is_empty():
		return
	var type_id := selected_type
	if place_tower(type_id, cell):
		if gold < Tower.cost_of(type_id):
			selected_type = ""
		sync_ui()
	else:
		_log("Cannot build there (%d gold needed)." % Tower.cost_of(type_id))
		sync_ui()


# ------------------------------------------------------------------ save / load

func save_game() -> bool:
	var towers_arr: Array = []
	for t in towers:
		towers_arr.append(t.to_data())
	var enemies_arr: Array = []
	for e in enemies:
		enemies_arr.append(e.to_data())
	var data := {
		"version": 1,
		"gold": gold, "lives": lives, "score": score,
		"wave_number": wave_number, "state": int(state),
		"build_timer": build_timer, "current_hp_mult": current_hp_mult,
		"towers": towers_arr, "enemies": enemies_arr,
	}
	var f := FileAccess.open("user://td_save.json", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true


func load_game() -> bool:
	if not FileAccess.file_exists("user://td_save.json"):
		return false
	var f := FileAccess.open("user://td_save.json", FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	var d: Dictionary = parsed

	gold = int(d.get("gold", START_GOLD))
	lives = int(d.get("lives", START_LIVES))
	score = int(d.get("score", 0))
	wave_number = int(d.get("wave_number", 0))
	build_timer = float(d.get("build_timer", BUILD_TIME))
	current_hp_mult = float(d.get("current_hp_mult", 1.0))
	var st := int(d.get("state", int(State.BUILDING)))
	state = st if st >= 0 and st <=3 else State.BUILDING

	towers.clear()
	for entry in d.get("towers", []):
		if entry is Dictionary:
			towers.append(Tower.from_data(entry))

	enemies.clear()
	if state == State.WAVE:
		for entry in d.get("enemies", []):
			if entry is Dictionary:
				enemies.append(Enemy.from_data(entry, _waypoints))
		spawn_queue = Wave.build(wave_number)
		spawn_timer = 0.0
	else:
		spawn_queue.clear()

	projectiles.clear()
	selected_tower = null
	selected_type = ""
	_log("Game loaded (wave %d)." % wave_number)
	sync_ui()
	return true


# ------------------------------------------------------------------ rendering

func _draw() -> void:
	draw_count += 1
	var font := ThemeDB.fallback_font

	draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color("#0e1418"))

	# grass checkerboard
	for row in LanePath.ROWS:
		for col in LanePath.COLS:
			var cell := Vector2i(col, row)
			var base := Color("#1b2b20") if (col + row) % 2 == 0 else Color("#1e3024")
			if LanePath.is_lane_cell(cell):
				base = Color("#3a3325") if (col + row) % 2 == 0 else Color("#413829")
			var r := Rect2(
				LanePath.MAP_X + col * LanePath.TILE,
				LanePath.MAP_Y + row * LanePath.TILE,
				LanePath.TILE, LanePath.TILE
			)
			draw_rect(r, base)

	# lane edge so the path reads clearly
	for cell in LanePath.lane_cells():
		var c := LanePath.cell_center(cell)
		draw_circle(c, 5.0, Color("#6b5b3a"))

	# spawn and goal markers
	var spawn_c := LanePath.cell_center(Vector2i(0, 6))
	draw_circle(spawn_c, 14.0, Color("#2f6b4f"))
	draw_string(font, spawn_c + Vector2(-14, 5), "IN", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#d7ffe9"))
	var goal_c := LanePath.cell_center(Vector2i(19, 4))
	draw_circle(goal_c, 14.0, Color("#6b2f3a"))
	draw_string(font, goal_c + Vector2(-18, 5), "BASE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffd9de"))

	# placement preview
	if selected_type != "" and LanePath.in_grid(hover_cell) and not LanePath.is_lane_cell(hover_cell):
		var ok := can_place(selected_type, hover_cell)
		var col := Color(0.3, 1.0, 0.5, 0.75) if ok else Color(1.0, 0.3, 0.3, 0.75)
		var preview_pos := LanePath.cell_center(hover_cell)
		draw_circle(preview_pos, 16.0, col)
		var cost := Tower.cost_of(selected_type)
		draw_arc(preview_pos, _preview_range(selected_type), 0, TAU, 48, Color(col.r, col.g, col.b, 0.35), 1.5, true)

	# towers
	for t in towers:
		if t == selected_tower:
			draw_arc(t.pos, t.range_now(), 0, TAU, 64, Color(1, 1, 1, 0.5), 1.5, true)
		draw_circle(t.pos, 16.0, Color("#101820"))
		draw_circle(t.pos, 13.0, t.color)
		draw_circle(t.pos, 5.0, Color("#101820"))
		for i in t.level:
			draw_circle(t.pos + Vector2(-8 + i * 8, 20), 2.5, Color("#ffe657"))
		if t == selected_tower:
			draw_arc(t.pos, 18.0, 0, TAU, 40, Color("#ffffff"), 1.5, true)

	# enemies
	for e in enemies:
		if not e.alive:
			continue
		var body := e.color
		if e.slow_timer > 0.0:
			body = body.lerp(Color("#8ecae6"), 0.55)
		draw_circle(e.pos, float(e.size) * 0.5, body)
		draw_circle(e.pos, float(e.size) * 0.5 - 3.0, body.darkened(0.35))
		var bar_w := float(e.size) + 6.0
		var bar_pos := e.pos + Vector2(-bar_w * 0.5, -float(e.size) * 0.5 - 8.0)
		draw_rect(Rect2(bar_pos, Vector2(bar_w, 4.0)), Color("#2b1116"))
		draw_rect(Rect2(bar_pos, Vector2(bar_w * e.hp_ratio(), 4.0)), Color("#46d17a"))

	# projectiles
	for p in projectiles:
		draw_circle(p.pos, p.radius, p.color)

	# frame around the map
	draw_rect(MAP_RECT, Color("#3b465c"), false, 2.0)


func _preview_range(type_id: String) -> float:
	return float(Tower.TYPES[type_id]["range"])

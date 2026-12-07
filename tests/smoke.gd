extends Node

## Headless smoke test for the tower defense.
##   Godot --headless --path . res://tests/smoke.tscn

const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var failures: Array[String] = []
var checks := 0
var game: Game = null
var ui: GameUI = null
var _phase := 0
var _draws_before := 0
var _processes_before := 0


func _ready() -> void:
	var packed := load("res://scenes/main.tscn")
	if packed == null:
		_phase = 2
		_fail("could not load main.tscn")
		_finish()
		return
	add_child(packed.instantiate())


func _process(_delta: float) -> void:
	if _phase == 1:
		# Second frame: proves the simulation and the map both keep running.
		_phase = 2
		_check(game != null and game.draw_count > _draws_before,
			"map repaints every frame (%d -> %d)" % [_draws_before, game.draw_count if game != null else -1])
		_check(game != null and game.process_count > _processes_before,
			"simulation ticks every frame (%d -> %d)" % [_processes_before, game.process_count if game != null else -1])
		_finish()
		return
	if _phase != 0:
		return
	_phase = 1

	game = get_node_or_null("Main/Game") as Game
	ui = get_node_or_null("Main/UI") as GameUI
	if game == null or ui == null:
		_phase = 2
		_fail("scene nodes missing")
		_finish()
		return

	_check(ui.game == game, "UI holds a back-reference to Game")
	_check(game.ui == ui, "Game holds a back-reference to UI")

	_test_path()
	_test_placement(game)
	_test_targeting(game)
	_test_combat(game)
	_test_waves(game)
	_test_lives(game)
	_test_upgrades(game)
	_test_win(game)
	_test_live_updates(game, ui)
	_test_save_load(game)
	_test_soak(game)
	_draws_before = game.draw_count
	_processes_before = game.process_count


# ------------------------------------------------------------------ path

func _test_path() -> void:
	var cells := LanePath.lane_cells()
	_check(cells.size() > 20, "lane has cells (%d)" % cells.size())
	_check(cells.size() == _unique_count(cells), "lane cells are unique")

	var in_grid_count := 0
	for c in cells:
		if LanePath.in_grid(c):
			in_grid_count += 1
	_check(in_grid_count >= cells.size() - 2, "only entry/exit cells sit outside the grid")

	# Consecutive cells must be 4-neighbours (no diagonal jumps).
	var jumps := 0
	for i in cells.size() - 1:
		var d: Vector2i = cells[i + 1] - cells[i]
		if absi(d.x) + absi(d.y) != 1:
			jumps += 1
	_check(jumps == 0, "lane cells are contiguous (%d jumps)" % jumps)

	var wp := LanePath.waypoints()
	_check(wp.size() >= 8, "waypoint list is populated")
	var bad_axis := 0
	for i in wp.size() - 1:
		var d: Vector2i = wp[i + 1] - wp[i]
		if d.x != 0 and d.y != 0:
			bad_axis += 1
	_check(bad_axis == 0, "every lane segment is axis-aligned")

	_check(LanePath.is_lane_cell(Vector2i(2, 6)), "known lane cell detected")
	_check(not LanePath.is_lane_cell(Vector2i(2, 5)), "off-lane cell detected")
	_check(not LanePath.in_grid(Vector2i(-1, 6)), "entry cell is outside the grid")


func _unique_count(cells: Array[Vector2i]) -> int:
	var seen := {}
	for c in cells:
		seen[c] = true
	return seen.size()


# ------------------------------------------------------------------ placement

func _test_placement(g: Game) -> void:
	g.reset()
	var free_cell := Vector2i(2, 5)
	var lane_cell := Vector2i(2, 6)

	_check(not g.can_place("arrow", lane_cell), "cannot build on the lane")
	_check(not g.can_place("arrow", Vector2i(-1, 6)), "cannot build outside the grid")
	_check(not g.can_place("arrow", Vector2i(99, 99)), "cannot build outside the grid (far)")

	var gold_before := g.gold
	_check(g.place_tower("arrow", free_cell), "builds on a free tile")
	_check(g.gold == gold_before - Tower.cost_of("arrow"), "gold is deducted")
	_check(g.towers.size() == 1, "tower is registered")
	_check(not g.can_place("arrow", free_cell), "cannot stack on an occupied tile")

	g.gold = 0
	_check(not g.can_place("cannon", Vector2i(7, 7)), "cannot afford a tower")
	g.gold = Game.START_GOLD


func _test_targeting(g: Game) -> void:
	g.reset()
	var tower_cell := Vector2i(2, 5)
	_check(g.place_tower("arrow", tower_cell), "places the test tower")
	var t: Tower = g.towers[0]

	g.state = Game.State.WAVE
	g.enemies.clear()

	var near := Enemy.create("grunt", LanePath.cell_center(Vector2i(1, 6)), 1.0)
	near.traveled = 10.0
	g.enemies.append(near)

	_check(g._find_target(t) == near, "targets an enemy in range")

	var ahead := Enemy.create("grunt", LanePath.cell_center(Vector2i(3, 6)), 1.0)
	ahead.traveled = 500.0
	g.enemies.append(ahead)
	_check(g._find_target(t) == ahead, "prefers the enemy furthest along the lane")

	var out_of_range := Enemy.create("grunt", LanePath.cell_center(Vector2i(-1, 6)), 1.0)
	out_of_range.traveled = 9000.0
	g.enemies.append(out_of_range)
	_check(g._find_target(t) == ahead, "ignores enemies outside range")

	g.enemies.clear()
	_check(g._find_target(t) == null, "no target when the lane is empty")
	g.state = Game.State.BUILDING


# ------------------------------------------------------------------ combat

func _test_combat(g: Game) -> void:
	g.reset()
	g.state = Game.State.WAVE
	g.enemies.clear()
	_check(g.place_tower("arrow", Vector2i(2, 5)), "places combat tower")

	var foe := Enemy.create("grunt", LanePath.cell_center(Vector2i(1, 6)), 1.0)
	foe.hp = 20
	foe.max_hp = 20
	g.enemies.append(foe)
	var gold_before := g.gold

	var guard := 0
	while foe.alive and guard < 400:
		guard += 1
		g.tick(0.05)
		if g.state != Game.State.WAVE:
			break
	_check(not foe.alive, "tower kills the target")
	_check(g.gold > gold_before, "kill pays bounty (%d gold)" % (g.gold - gold_before))
	_check(g.score > 0, "score increases on kill")

	# Frost applies a slow, cannon applies splash.
	g.reset()
	g.state = Game.State.WAVE
	g.enemies.clear()
	_check(g.place_tower("frost", Vector2i(11, 5)), "places frost tower")
	var chilled := Enemy.create("grunt", LanePath.cell_center(Vector2i(11, 6)), 1.0)
	g.enemies.append(chilled)
	guard = 0
	while chilled.alive and chilled.slow_timer <= 0.0 and guard < 80:
		guard += 1
		g.tick(0.05)
	_check(chilled.slow_timer > 0.0 or not chilled.alive, "frost applies a slow")


# ------------------------------------------------------------------ waves

func _test_waves(g: Game) -> void:
	g.reset()
	_check(g.state == Game.State.BUILDING, "starts in the building phase")
	_check(g.start_wave(), "wave can be started")
	_check(g.state == Game.State.WAVE, "state flips to wave")
	_check(g.wave_number == 1, "wave counter increments")
	_check(g.spawn_queue.size() > 0, "spawn queue is filled (%d)" % g.spawn_queue.size())

	# Drain the spawn queue by ticking; enemies are cleared each step so the
	# queue itself is what we observe.
	var guard := 0
	while not g.spawn_queue.is_empty() and guard < 4000:
		guard += 1
		g.tick(0.05)
		g.enemies.clear()
	_check(g.spawn_queue.is_empty(), "queue drains")
	_check(Wave.build_count(1) >= 6, "wave 1 is substantial (%d)" % Wave.build_count(1))
	_check(Wave.build_count(20) > Wave.build_count(1), "later waves are larger")
	_check(Wave.hp_mult(20) > Wave.hp_mult(1), "later waves hit harder")

	# Clear the wave for real.
	g.reset()
	g.start_wave()
	g.spawn_queue.clear()
	g.enemies.clear()
	var gold_before := g.gold
	g._check_wave_end()
	_check(g.state == Game.State.BUILDING, "clearing a wave returns to building")
	_check(g.gold > gold_before, "clearing pays a bonus")
	_check(g.build_timer > 0.0, "build timer restarts")

	# Early start banks the remaining build time.
	g.build_timer = 10.0
	gold_before = g.gold
	g.start_wave_early()
	_check(g.gold > gold_before, "early start pays a bonus")
	_check(g.state == Game.State.WAVE, "early start begins the wave")
	g.state = Game.State.BUILDING


# ------------------------------------------------------------------ lives

func _test_lives(g: Game) -> void:
	g.reset()
	g.state = Game.State.WAVE
	g.enemies.clear()
	var lives_before := g.lives
	var runner := Enemy.create("grunt", LanePath.cell_center(Vector2i(19, 4)), 1.0)
	runner.path_index = 7
	runner.pos = LanePath.cell_center(Vector2i(19, 4))
	g.enemies.append(runner)

	var guard := 0
	while not g.enemies.is_empty() and guard < 600:
		guard += 1
		g.tick(0.05)
	_check(g.lives < lives_before, "a breach costs lives (%d left)" % g.lives)

	g.lives = 1
	g.enemies.clear()
	var breach := Enemy.create("grunt", LanePath.cell_center(Vector2i(19, 4)), 1.0)
	breach.path_index = 7
	breach.pos = LanePath.cell_center(Vector2i(19, 4))
	g.enemies.append(breach)
	guard = 0
	while not g.enemies.is_empty() and guard < 600:
		guard += 1
		g.tick(0.05)
	_check(g.state == Game.State.LOST, "losing the last life ends the game")
	g.state = Game.State.BUILDING


# ------------------------------------------------------------------ upgrades

func _test_upgrades(g: Game) -> void:
	g.reset()
	g.gold = 10000
	_check(g.place_tower("cannon", Vector2i(7, 7)), "places upgrade subject")
	var t: Tower = g.towers[0]
	g.selected_tower = t

	var dmg0 := t.damage_now()
	var range0 := t.range_now()
	var cost1 := t.upgrade_cost()
	var gold0 := g.gold
	_check(g.upgrade_selected(), "first upgrade succeeds")
	_check(t.level == 2, "level becomes 2")
	_check(g.gold == gold0 - cost1, "upgrade costs gold")
	_check(t.damage_now() > dmg0, "damage grows with level")
	_check(t.range_now() >= range0, "range grows with level")

	_check(g.upgrade_selected(), "second upgrade succeeds")
	_check(t.level == 3, "level becomes 3")
	_check(not t.can_upgrade(), "level 3 is the cap")
	_check(not g.upgrade_selected(), "cannot upgrade past the cap")

	var sell_gold := g.gold
	_check(g.sell_selected(), "sell succeeds")
	_check(g.gold == sell_gold + t.sell_value(), "sell refunds gold")
	_check(g.towers.is_empty(), "sold tower is removed")
	_check(g.selected_tower == null, "selection clears on sell")

	# Tier ordering sanity: cannon hits harder than arrow, frost is cheapest slow.
	_check(Tower.TYPES["cannon"]["damage"] > Tower.TYPES["arrow"]["damage"], "cannon out-damages arrow")
	_check(Tower.TYPES["frost"]["slow"] > 0.0, "frost actually slows")
	_check(Tower.cost_of("arrow") < Tower.cost_of("cannon"), "arrow is the cheap option")


# ------------------------------------------------------------------ victory

func _test_win(g: Game) -> void:
	g.reset()
	g.wave_number = Wave.MAX_WAVES - 1
	_check(g.start_wave(), "final wave starts")
	_check(g.wave_number == Wave.MAX_WAVES, "wave counter reaches the cap")
	g.spawn_queue.clear()
	g.enemies.clear()
	g._check_wave_end()
	_check(g.state == Game.State.WON, "clearing the final wave wins")
	g.reset()
	_check(g.state == Game.State.BUILDING, "reset returns to the build phase")
	_check(g.wave_number == 0, "reset clears the wave counter")


# ------------------------------------------------------------------ live updates

## Guards against the map going stale: CanvasItem only repaints when asked, and
## the HUD only changes when refresh() runs.
func _test_live_updates(g: Game, ui: GameUI) -> void:
	g.reset()
	g.start_wave()

	var guard := 0
	while g.enemies.is_empty() and guard < 60:
		guard += 1
		g._process(0.05)
	_check(g.enemies.size() > 0, "enemies spawn during the wave (%d)" % g.enemies.size())
	_check(ui.status_label.text.contains("hostiles remain"), "HUD status reads live enemy count")
	_check(ui.gold_label.text.contains("gold"), "HUD shows live gold")
	_check(ui.start_button.disabled, "start button disables while a wave runs")

	g.reset()
	_check(not ui.start_button.disabled, "start button re-enables between waves")


# ------------------------------------------------------------------ save

func _test_save_load(g: Game) -> void:
	g.reset()
	_check(g.place_tower("arrow", Vector2i(1, 5)), "places tower for save")
	_check(g.place_tower("frost", Vector2i(6, 1)), "places second tower")
	g.towers[0].level = 2
	g.towers[0].invested = 90
	g.gold = 777
	g.lives = 13
	g.wave_number = 4
	g.score = 500

	_check(g.save_game(), "save succeeds")
	g.reset()
	_check(g.load_game(), "load succeeds")
	_check(g.gold == 777, "gold restored (%d)" % g.gold)
	_check(g.lives == 13, "lives restored (%d)" % g.lives)
	_check(g.wave_number == 4, "wave restored (%d)" % g.wave_number)
	_check(g.score == 500, "score restored")
	_check(g.towers.size() == 2, "towers restored")
	_check(g.towers[0].level == 2, "tower level restored")
	_check(g.towers[0].invested == 90, "tower investment restored")
	_check(g.towers[0].cell == Vector2i(1, 5), "tower position restored")


# ------------------------------------------------------------------ soak

func _test_soak(g: Game) -> void:
	g.reset()
	g.gold = 100000
	var layout := [
		Vector2i(1, 5), Vector2i(5, 5), Vector2i(6, 1), Vector2i(7, 7),
		Vector2i(11, 6), Vector2i(16, 5), Vector2i(2, 8), Vector2i(12, 2),
		Vector2i(17, 8), Vector2i(5, 9), Vector2i(10, 5), Vector2i(13, 7),
		Vector2i(6, 11), Vector2i(15, 9), Vector2i(3, 10), Vector2i(8, 6),
		Vector2i(18, 1), Vector2i(11, 3),
	]
	var types := ["arrow", "cannon", "frost"]
	var placed := 0
	for i in layout.size():
		if g.place_tower(types[i % 3], layout[i]):
			placed += 1
	_check(placed >= 16, "soak layout built (%d towers)" % placed)

	var guard := 0
	while g.state != Game.State.LOST and g.state != Game.State.WON and guard < 40000:
		guard += 1
		g.tick(0.05)

	_check(g.state == Game.State.LOST or g.state == Game.State.WON, "soak run reaches an end state (%d)" % int(g.state))
	_check(g.lives >= 0, "lives never go negative")
	_check(g.gold >= 0, "gold never goes negative")
	_check(g.wave_number >= 1, "at least one wave ran (%d)" % g.wave_number)
	_check(g.towers.size() == placed, "no tower vanished during the soak")

	g.reset()
	_check(g.towers.is_empty(), "reset clears towers")
	_check(g.enemies.is_empty(), "reset clears enemies")
	_check(g.gold == Game.START_GOLD, "reset restores the starting gold")
	_check(g.lives == Game.START_LIVES, "reset restores the starting lives")


# ------------------------------------------------------------------ harness

func _check(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures.append(label)
		print("FAIL  ", label)
	else:
		print("ok    ", label)


func _fail(label: String) -> void:
	failures.append(label)
	print("FAIL  ", label)


func _finish() -> void:
	print("")
	if failures.is_empty():
		print("SMOKE TEST PASSED  (%d checks)" % checks)
	else:
		print("SMOKE TEST FAILED  (%d/%d checks failed)" % [failures.size(), checks])
		for f in failures:
			print("  - ", f)
	get_tree().quit(0 if failures.is_empty() else 1)

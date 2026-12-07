extends Node

## Captures a real screenshot of the running tower defense.
##   Godot --path . res://tests/screenshot.tscn

const OUT := "res://docs/screenshot.png"

var game: Game = null
var frame := 0


func _ready() -> void:
	var packed := load("res://scenes/main.tscn")
	add_child(packed.instantiate())
	DirAccess.make_dir_recursive_absolute("res://docs")


func _process(_delta: float) -> void:
	frame += 1
	if frame == 1:
		game = get_node_or_null("Main/Game") as Game
		if game == null:
			push_error("game node missing")
			get_tree().quit(1)
			return
		game.gold = 5000
		var layout := [
			Vector2i(1, 5), Vector2i(5, 5), Vector2i(6, 1), Vector2i(7, 7),
			Vector2i(11, 6), Vector2i(16, 5), Vector2i(2, 8), Vector2i(12, 2),
			Vector2i(17, 8), Vector2i(5, 9), Vector2i(10, 5), Vector2i(13, 7),
			Vector2i(3, 10), Vector2i(8, 6), Vector2i(18, 1), Vector2i(11, 3),
		]
		var types := ["arrow", "cannon", "frost"]
		for i in layout.size():
			game.place_tower(types[i % 3], layout[i])
		game.gold = 640
		game.start_wave()
		return

	# Let the wave get interesting before capturing.
	if frame < 300:
		return

	game.select_tower(game.towers[0] if not game.towers.is_empty() else null)
	game.sync_ui()
	game.queue_redraw()

	var img := get_viewport().get_texture().get_image()
	if img.save_png(OUT) != OK:
		push_error("could not save screenshot")
		get_tree().quit(1)
		return
	print("screenshot written: ", OUT, "  (", img.get_width(), "x", img.get_height(), ")")
	get_tree().quit(0)

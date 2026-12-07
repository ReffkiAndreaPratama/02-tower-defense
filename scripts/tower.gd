class_name Tower
extends RefCounted

## A placed tower. Stats are derived from type + level so upgrades stay data-driven.

const TYPES := {
	"arrow": {
		"name": "Arrow", "cost": 50, "range": 128.0, "damage": 9.0,
		"cooldown": 0.55, "color": "cfd8e3", "splash": 0.0,
		"slow": 0.0, "slow_duration": 0.0,
		"desc": "Fast, cheap single target",
	},
	"cannon": {
		"name": "Cannon", "cost": 110, "range": 112.0, "damage": 30.0,
		"cooldown": 1.7, "color": "ffb26b", "splash": 58.0,
		"slow": 0.0, "slow_duration": 0.0,
		"desc": "Slow shells, hits an area",
	},
	"frost": {
		"name": "Frost", "cost": 85, "range": 118.0, "damage": 4.0,
		"cooldown": 0.9, "color": "8ecae6", "splash": 0.0,
		"slow": 0.55, "slow_duration": 1.6,
		"desc": "Chills and slows the lane",
	},
}

const MAX_LEVEL := 3

var type := "arrow"
var display_name := "Arrow"
var desc := ""
var cell := Vector2i.ZERO
var pos := Vector2.ZERO
var level := 1
var invested := 0
var cooldown_left := 0.0
var color := Color.WHITE
var shots := 0

var base_range := 100.0
var base_damage := 10.0
var base_cooldown := 1.0
var base_splash := 0.0
var base_slow := 0.0
var base_slow_duration := 0.0


static func create(type_id: String, at: Vector2i) -> Tower:
	var t := Tower.new()
	var d: Dictionary = TYPES[type_id]
	t.type = type_id
	t.display_name = str(d["name"])
	t.desc = str(d["desc"])
	t.cell = at
	t.pos = LanePath.cell_center(at)
	t.color = Color("#" + str(d["color"]))
	t.base_range = float(d["range"])
	t.base_damage = float(d["damage"])
	t.base_cooldown = float(d["cooldown"])
	t.base_splash = float(d["splash"])
	t.base_slow = float(d["slow"])
	t.base_slow_duration = float(d["slow_duration"])
	t.invested = int(d["cost"])
	return t


static func cost_of(type_id: String) -> int:
	return int(TYPES[type_id]["cost"])


func range_now() -> float:
	return base_range * (1.0 + 0.12 * float(level - 1))


func damage_now() -> float:
	return base_damage * (1.0 + 0.6 * float(level - 1))


func cooldown_now() -> float:
	return base_cooldown * pow(0.9, float(level - 1))


func splash_now() -> float:
	return base_splash * (1.0 + 0.1 * float(level - 1))


func slow_now() -> float:
	return base_slow


func slow_duration_now() -> float:
	return base_slow_duration


func upgrade_cost() -> int:
	if level >= MAX_LEVEL:
		return 0
	return int(round(cost_of(type) * 0.75 * level))


func sell_value() -> int:
	return int(round(invested * 0.6))


func can_upgrade() -> bool:
	return level < MAX_LEVEL


func upgrade() -> bool:
	if not can_upgrade():
		return false
	var cost := upgrade_cost()
	invested += cost
	level += 1
	return true


func to_data() -> Dictionary:
	return {
		"type": type, "cell": [cell.x, cell.y], "level": level,
		"invested": invested, "cooldown_left": cooldown_left, "shots": shots,
	}


static func from_data(data: Dictionary) -> Tower:
	var t := Tower.create(str(data.get("type", "arrow")), Vector2i.ZERO)
	var c: Array = data.get("cell", [0, 0])
	t.cell = Vector2i(int(c[0]), int(c[1]))
	t.pos = LanePath.cell_center(t.cell)
	t.level = int(data.get("level", 1))
	t.invested = int(data.get("invested", t.invested))
	t.cooldown_left = float(data.get("cooldown_left", 0.0))
	t.shots = int(data.get("shots", 0))
	return t

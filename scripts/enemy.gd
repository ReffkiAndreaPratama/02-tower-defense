class_name Enemy
extends RefCounted

## An enemy walking the lane. Pure data + movement; the game owns the list.

const TYPES := {
	"grunt": {
		"name": "Grunt", "hp": 40, "speed": 60, "bounty": 10,
		"color": "7fd07f", "size": 14, "lives": 1,
	},
	"fast": {
		"name": "Runner", "hp": 26, "speed": 115, "bounty": 12,
		"color": "ffd166", "size": 11, "lives": 1,
	},
	"tank": {
		"name": "Brute", "hp": 175, "speed": 42, "bounty": 26,
		"color": "c77dff", "size": 18, "lives": 1,
	},
	"boss": {
		"name": "Behemoth", "hp": 950, "speed": 48, "bounty": 220,
		"color": "ff5f5f", "size": 25, "lives": 5,
	},
}

var type := "grunt"
var display_name := "Grunt"
var hp := 40
var max_hp := 40
var speed := 60.0
var bounty := 10
var lives_cost := 1
var color := Color.WHITE
var size := 14

var pos := Vector2.ZERO
var path_index := 0
var traveled := 0.0
var alive := true
var escaped := false

var slow_factor := 1.0
var slow_timer := 0.0


static func create(type_id: String, at: Vector2, hp_mult: float) -> Enemy:
	var e := Enemy.new()
	var t: Dictionary = TYPES[type_id]
	e.type = type_id
	e.display_name = str(t["name"])
	e.max_hp = maxi(1, int(round(int(t["hp"]) * hp_mult)))
	e.hp = e.max_hp
	e.speed = float(t["speed"])
	e.bounty = int(t["bounty"])
	e.lives_cost = int(t["lives"])
	e.color = Color("#" + str(t["color"]))
	e.size = int(t["size"])
	e.pos = at
	return e


func to_data() -> Dictionary:
	return {
		"type": type, "hp": hp, "max_hp": max_hp, "pos": [pos.x, pos.y],
		"path_index": path_index, "traveled": traveled,
		"slow_factor": slow_factor, "slow_timer": slow_timer,
	}


static func from_data(data: Dictionary, waypoints: Array[Vector2]) -> Enemy:
	var e := Enemy.create(str(data.get("type", "grunt")), Vector2.ZERO, 1.0)
	e.hp = int(data.get("hp", e.hp))
	e.max_hp = int(data.get("max_hp", e.max_hp))
	var p: Array = data.get("pos", [0, 0])
	e.pos = Vector2(float(p[0]), float(p[1]))
	e.path_index = int(data.get("path_index", 0))
	e.traveled = float(data.get("traveled", 0.0))
	e.slow_factor = float(data.get("slow_factor", 1.0))
	e.slow_timer = float(data.get("slow_timer", 0.0))
	if e.path_index >= waypoints.size() - 1:
		e.alive = false
	return e


func current_speed() -> float:
	return speed * slow_factor


func apply_slow(factor: float, duration: float) -> void:
	factor = clampf(factor, 0.1, 1.0)
	if factor < slow_factor:
		slow_factor = factor
	slow_timer = maxf(slow_timer, duration)


func take_damage(amount: int) -> bool:
	hp -= amount
	if hp <= 0:
		hp = 0
		alive = false
		return true
	return false


## Moves along the waypoint list. Returns true once the lane is completed.
func advance(delta: float, waypoints: Array[Vector2]) -> bool:
	if slow_timer > 0.0:
		slow_timer -= delta
		if slow_timer <= 0.0:
			slow_timer = 0.0
			slow_factor = 1.0

	var remaining := current_speed() * delta
	while remaining > 0.0 and path_index < waypoints.size() - 1:
		var target: Vector2 = waypoints[path_index + 1]
		var to_target := target - pos
		var dist := to_target.length()
		if dist <= remaining:
			pos = target
			traveled += dist
			remaining -= dist
			path_index += 1
		else:
			pos += to_target.normalized() * remaining
			traveled += remaining
			remaining = 0.0

	if path_index >= waypoints.size() - 1:
		escaped = true
		return true
	return false


func hp_ratio() -> float:
	return clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)

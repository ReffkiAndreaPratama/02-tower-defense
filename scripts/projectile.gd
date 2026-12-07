class_name Projectile
extends RefCounted

## A homing shot. Damage, splash and slow are resolved by the game on impact.

var pos := Vector2.ZERO
var target: Enemy = null
var speed := 420.0
var damage := 0.0
var splash := 0.0
var slow := 0.0
var slow_duration := 0.0
var color := Color.WHITE
var radius := 3.0
var alive := true
var source: Tower = null


static func from_tower(tower: Tower, target_enemy: Enemy) -> Projectile:
	var p := Projectile.new()
	p.source = tower
	p.target = target_enemy
	p.pos = tower.pos
	p.damage = tower.damage_now()
	p.splash = tower.splash_now()
	p.slow = tower.slow_now()
	p.slow_duration = tower.slow_duration_now()
	p.color = tower.color
	p.radius = 5.0 if tower.splash_now() > 0.0 else 3.0
	p.speed = 360.0 if tower.splash_now() > 0.0 else 520.0
	return p


## Returns PROJ_FLYING (-1) while travelling, PROJ_FIZZLED (0) when the target
## died first, and PROJ_HIT (1) on impact.
func advance(delta: float) -> int:
	if target == null or not target.alive:
		return 0
	var step := speed * delta
	var to_target := target.pos - pos
	var dist := to_target.length()
	if dist <= step:
		pos = target.pos
		return 1
	pos += to_target.normalized() * step
	return -1


func to_data() -> Dictionary:
	return {
		"pos": [pos.x, pos.y], "damage": damage, "splash": splash,
		"slow": slow, "slow_duration": slow_duration,
		"cell": [source.cell.x, source.cell.y] if source != null else [0, 0],
	}

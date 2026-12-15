class_name MeleeAttack
extends Node
## Gives the parent dummy a melee slam: when the player is close it stops, a red circle
## fills in on the ground (the telegraph), then everything inside it gets hit.
## Step out of the circle before it fills to dodge. Pair with Behavior.CHASE.

@export var reach := 3.5 ## radius of the slam
@export var trigger_distance := 3.0 ## starts winding up when the player is this close
@export var windup := 0.6
@export var damage := 120.0
@export var cooldown := 1.2
@export var color := Color(1.0, 0.25, 0.2)

var _cooldown := 0.0
var _charging := -1.0
var _disc: MeshInstance3D
var _disc_mat: StandardMaterial3D
var _edge: MeshInstance3D

@onready var enemy: TrainingDummy = get_parent()


func _ready() -> void:
	_disc_mat = Fx.additive_material(Color(color, 0.0))
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 40
	disc.material = _disc_mat
	_disc = MeshInstance3D.new()
	_disc.mesh = disc
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disc.visible = false

	# The outer edge shows the full reach from the first frame of the windup.
	var ring := TorusMesh.new()
	ring.inner_radius = reach - 0.08
	ring.outer_radius = reach
	ring.rings = 48
	ring.material = Fx.additive_material(Color(color, 0.7))
	_edge = MeshInstance3D.new()
	_edge.mesh = ring
	_edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_edge.visible = false
	enemy.add_child.call_deferred(_disc)
	enemy.add_child.call_deferred(_edge)
	_disc.position.y = 0.06
	_edge.position.y = 0.06


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null or enemy._dead or enemy.is_stunned() or Cheats.enemies_frozen \
			or Cheats.enemies_passive:
		_stop()
		return
	if _charging >= 0.0:
		_charging += delta
		var t := clampf(_charging / windup, 0.0, 1.0)
		_disc.scale = Vector3(reach * t, 1.0, reach * t)
		_disc_mat.albedo_color.a = lerpf(0.15, 0.45, t)
		if _charging >= windup:
			_strike(player)
			_stop()
		return
	if _cooldown <= 0.0 and _flat_distance(player) <= trigger_distance \
			and absf(player.global_position.y - enemy.global_position.y) < 2.5:
		_charging = 0.0
		_disc.visible = true
		_edge.visible = true
		enemy.busy = true


func _stop() -> void:
	if _charging >= 0.0:
		_cooldown = cooldown
	_charging = -1.0
	_disc.visible = false
	_edge.visible = false
	enemy.busy = false


func _flat_distance(player: Player) -> float:
	var d := player.global_position - enemy.global_position
	return Vector2(d.x, d.z).length()


func _strike(player: Player) -> void:
	var parent := enemy.get_parent()
	var center := enemy.global_position + Vector3.UP * 0.1
	Fx.ring(parent, center, Vector3.UP, reach, Color(color, 0.9), 0.3)
	Fx.burst(parent, center + Vector3.UP * 0.8, reach * 0.9, Color(color, 0.5), 0.25)
	var dy := player.global_position.y - enemy.global_position.y
	if _flat_distance(player) <= reach + 0.45 and dy > -1.0 and dy < 1.8: # 0.45 = player radius; a well-timed jump clears it
		var taken := player.take_damage(damage, enemy.global_position + Vector3.UP * 1.2)
		Fx.damage_number(parent, player.global_position + Vector3.UP * 1.6, taken, false,
				Color(1.0, 0.4, 0.35))

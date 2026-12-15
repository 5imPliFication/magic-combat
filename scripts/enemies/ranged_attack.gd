class_name RangedAttack
extends Node
## Gives the parent dummy a ranged attack: it winds up (a glowing orb grows over its head),
## then fires a homing bolt at the player.
##
## Bolt homing follows docs/homing.md: H = 48 / 80 = 0.6, so it punishes standing still or
## running straight, while zigzags and any dash shake it. Its speed stays ~2.8x the player's
## sprint (25 m/s); much slower and a diagonal sprint escapes it outright. Sim (speed=70,
## a_max=48, lag=0.3, blind=0.15, give_up=50, radius=0.35, spread=0): zigzag 1 s hits 27% at
## 60 m, random moves ~57%, dashes 0%.

@export var attack_range := 80.0
@export var interval := 2.5 ## seconds between shots
@export var windup := 0.7 ## telegraph before each shot
@export var damage := 80.0
@export var bolt_speed := 70.0
@export var turn_accel := 48.0 ## H = 0.6 against the player's 80 m/s^2
@export var color := Color(1.0, 0.45, 0.25)

var _timer := 0.0
var _charging := -1.0 ## seconds into the windup, or < 0 when not winding up
var _orb: MeshInstance3D
var _orb_mat: StandardMaterial3D

@onready var enemy: TrainingDummy = get_parent()


func _ready() -> void:
	_timer = randf_range(0.8, interval)
	_orb_mat = Fx.additive_material(Color(color, 0.8))
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.material = _orb_mat
	_orb = MeshInstance3D.new()
	_orb.mesh = mesh
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb.position = Vector3(0, 3.0, 0)
	_orb.visible = false
	enemy.add_child.call_deferred(_orb)


func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null or enemy._dead or enemy.is_stunned() or Cheats.enemies_frozen \
			or Cheats.enemies_passive:
		_stop()
		return
	if _charging >= 0.0:
		_charging += delta
		var t := _charging / windup
		_orb.scale = Vector3.ONE * lerpf(0.15, 0.7, t) * (1.0 + sin(_charging * 40.0) * 0.08)
		if _charging >= windup:
			_fire(player)
			_stop()
		return
	_timer -= delta
	if _timer <= 0.0 and _can_see(player):
		_charging = 0.0
		_orb.visible = true
		enemy.busy = true


func _stop() -> void:
	if _charging >= 0.0:
		_timer = interval
	_charging = -1.0
	_orb.visible = false
	enemy.busy = false


func _can_see(player: Player) -> bool:
	var from := _orb.global_position
	var to := player.global_position + Vector3.UP * 1.3
	if from.distance_to(to) > attack_range:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to, 1) # world only
	return enemy.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _fire(player: Player) -> void:
	var origin := _orb.global_position
	var aim := SpellCaster._intercept(origin, bolt_speed, player.global_position + Vector3.UP * 1.3,
			player.velocity)
	var bolt := HomingBolt.new()
	bolt.velocity = (aim - origin).normalized() * bolt_speed
	bolt.damage = damage
	bolt.radius = 0.35
	bolt.max_turn_accel = turn_accel
	bolt.tracking_lag = 0.3
	bolt.commit_time = 0.15
	bolt.give_up_angle_deg = 50.0
	bolt.lifetime = attack_range / bolt_speed + 0.5
	bolt.color = color
	bolt.target = player
	bolt.target_group = &"player"
	bolt.hit_mask = HomingBolt.ENEMY_HIT_MASK
	bolt.number_color = Color(1.0, 0.4, 0.35)
	bolt.exclude = [enemy.get_rid()]
	enemy.get_parent().add_child(bolt)
	bolt.global_position = origin
	Fx.burst(enemy.get_parent(), origin, 1.2, Color(color, 0.7), 0.15)

class_name Stats
extends Node
## Health and energy for a combatant.
##
## Health only goes down (no natural regen); refill() restores it.
## Energy is the casting resource: spells spend it, and it regenerates on its own
## once nothing has been spent for regen_delay seconds.

signal health_changed(value: float, max_value: float)
signal energy_changed(value: float, max_value: float)
signal energy_denied(cost: float) ## a cast was refused for lack of energy
signal died

@export_group("Health")
@export var max_health := 1000.0

@export_group("Energy")
@export var max_energy := 100.0
@export var energy_regen := 30.0 ## per second, once regen resumes
@export var regen_delay := 0.6 ## seconds after the last spend before regen resumes

var health := 0.0
var energy := 0.0
var regen_paused := false ## e.g. while charging a spell

var _regen_wait := 0.0


func _ready() -> void:
	refill()


func _physics_process(delta: float) -> void:
	_regen_wait = maxf(_regen_wait - delta, 0.0)
	if regen_paused or _regen_wait > 0.0 or energy >= max_energy:
		return
	energy = minf(energy + energy_regen * delta, max_energy)
	energy_changed.emit(energy, max_energy)


func is_dead() -> bool:
	return health <= 0.0


func take_damage(amount: float) -> void:
	if is_dead() or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	if is_dead():
		died.emit()


func heal(amount: float) -> void:
	if is_dead():
		return
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health)


func restore_energy(amount: float) -> void:
	energy = minf(energy + amount, max_energy)
	energy_changed.emit(energy, max_energy)


func can_afford(cost: float) -> bool:
	return energy >= cost


## Spends `cost` energy if there is enough. Returns false (and spends nothing) otherwise.
func spend_energy(cost: float) -> bool:
	if energy < cost:
		energy_denied.emit(cost)
		return false
	energy -= cost
	_regen_wait = regen_delay
	energy_changed.emit(energy, max_energy)
	return true


func refill() -> void:
	health = max_health
	energy = max_energy
	_regen_wait = 0.0
	health_changed.emit(health, max_health)
	energy_changed.emit(energy, max_energy)

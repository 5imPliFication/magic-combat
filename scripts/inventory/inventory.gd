class_name Inventory
extends Node
## The player's bag (a fixed grid of stacks) and quickslots (shortcuts to items in it).
##
## A quickslot points at an Item, not at a bag slot: it uses the first stack of that item,
## shows the total count, and stays assigned (dimmed) when the item runs out.

signal changed
signal item_used(item: Item)
signal use_refused(item: Item)

const BAG_SIZE := 16
const QUICKSLOT_COUNT := 4

@export var starting_items: Dictionary[Item, int] = {
	preload("res://items/health_potion.tres"): 5,
	preload("res://items/energy_tonic.tres"): 3,
	preload("res://items/mend.tres"): 1,
}
@export var starting_quickslots: Array[Item] = [
	preload("res://items/health_potion.tres"),
	preload("res://items/mend.tres"),
	preload("res://items/energy_tonic.tres"),
]

## Each entry is null or {item: Item, count: int}.
var slots: Array = []
var quickslots: Array[Item] = []

var _cooldowns := {} ## Item -> seconds left

@onready var player: Player = get_parent()
@onready var stats: Stats = player.get_node("Stats")


func _ready() -> void:
	slots.resize(BAG_SIZE)
	quickslots.resize(QUICKSLOT_COUNT)
	for item in starting_items:
		add(item, starting_items[item])
	for i in mini(starting_quickslots.size(), QUICKSLOT_COUNT):
		quickslots[i] = starting_quickslots[i]
	changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	for i in QUICKSLOT_COUNT:
		if event.is_action_pressed("quickslot_%d" % (i + 1)):
			use(quickslots[i])
			get_viewport().set_input_as_handled()
			return


func _physics_process(delta: float) -> void:
	if Cheats.no_cooldowns:
		_cooldowns.clear()
	for item in _cooldowns.keys():
		_cooldowns[item] -= delta
		if _cooldowns[item] <= 0.0:
			_cooldowns.erase(item)


# --- Bag -------------------------------------------------------------------------

## Back to the starting items (quickslots are kept).
func restock() -> void:
	slots.fill(null)
	_cooldowns.clear()
	for item in starting_items:
		add(item, starting_items[item])
	changed.emit()


## Adds `count` of `item`, topping up existing stacks first. Returns how many didn't fit.
func add(item: Item, count := 1) -> int:
	for s in slots:
		if count > 0 and s and s.item == item and s.count < item.max_stack:
			var n := mini(count, item.max_stack - s.count)
			s.count += n
			count -= n
	for i in BAG_SIZE:
		if count > 0 and slots[i] == null:
			var n := mini(count, item.max_stack)
			slots[i] = {item = item, count = n}
			count -= n
	changed.emit()
	return count


## Removes up to `count` of `item`, emptying the last stacks first.
func remove(item: Item, count := 1) -> void:
	for i in range(BAG_SIZE - 1, -1, -1):
		var s = slots[i]
		if count > 0 and s and s.item == item:
			var n := mini(count, s.count)
			s.count -= n
			count -= n
			if s.count <= 0:
				slots[i] = null
	changed.emit()


func count_of(item: Item) -> int:
	var total := 0
	for s in slots:
		if s and s.item == item:
			total += s.count
	return total


## Drag `from` onto `to`: merges matching stacks, otherwise swaps them.
func move(from: int, to: int) -> void:
	if from == to:
		return
	var a = slots[from]
	var b = slots[to]
	if a and b and a.item == b.item:
		var n := mini(a.count, a.item.max_stack - b.count)
		b.count += n
		a.count -= n
		if a.count <= 0:
			slots[from] = null
	else:
		slots[from] = b
		slots[to] = a
	changed.emit()


# --- Quickslots ------------------------------------------------------------------

func set_quickslot(index: int, item: Item) -> void:
	# An item lives on one quickslot at a time: assigning it elsewhere moves it.
	for i in QUICKSLOT_COUNT:
		if quickslots[i] == item:
			quickslots[i] = quickslots[index] if i != index else null
	quickslots[index] = item
	changed.emit()


func swap_quickslots(a: int, b: int) -> void:
	var t := quickslots[a]
	quickslots[a] = quickslots[b]
	quickslots[b] = t
	changed.emit()


# --- Using -----------------------------------------------------------------------

func cooldown_left(item: Item) -> float:
	return _cooldowns.get(item, 0.0)


func cooldown_fraction(item: Item) -> float:
	if item == null or item.cooldown <= 0.0:
		return 0.0
	return clampf(cooldown_left(item) / item.cooldown, 0.0, 1.0)


## Whether using `item` now would do anything (ignores cooldown and count).
func would_help(item: Item) -> bool:
	var heals := item.heal > 0.0 and stats.health < stats.max_health
	var restores := item.restore_energy > 0.0 and stats.energy < stats.max_energy
	return heals or restores or (item.heal <= 0.0 and item.restore_energy <= 0.0)


func use(item: Item) -> bool:
	if item == null or count_of(item) <= 0 or cooldown_left(item) > 0.0 or stats.is_dead():
		return false
	if not would_help(item):
		use_refused.emit(item) # don't waste a potion at full health
		return false
	if item.energy_cost > 0.0 and not stats.spend_energy(item.energy_cost):
		use_refused.emit(item)
		return false
	if item.heal > 0.0:
		stats.heal(item.heal)
	if item.restore_energy > 0.0:
		stats.restore_energy(item.restore_energy)
	if item.consumable and not Cheats.infinite_items:
		remove(item, 1)
	if item.cooldown > 0.0 and not Cheats.no_cooldowns:
		_cooldowns[item] = item.cooldown
	Fx.ring(player.get_parent(), player.global_position + Vector3.UP * 0.15, Vector3.UP, 1.8,
			Color(item.color, 0.8), 0.4)
	Fx.burst(player.get_parent(), player.global_position + Vector3.UP * 1.2, 1.4,
			Color(item.color, 0.5), 0.25)
	item_used.emit(item)
	changed.emit()
	return true

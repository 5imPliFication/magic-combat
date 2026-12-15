class_name Item
extends Resource
## Something that can sit in the inventory and be put on a quickslot:
## a consumable (potion, tonic) or a known spell (not consumed, costs energy instead).

enum Icon { POTION, VIAL, RUNE }

@export var name := "Item"
@export_multiline var description := ""
@export var icon: Icon = Icon.POTION ## drawn procedurally; no art yet
@export var color := Color(0.8, 0.3, 0.3)
@export var max_stack := 10

@export_group("Use")
@export var consumable := true ## false: a spell, kept after use
@export var heal := 0.0
@export var restore_energy := 0.0
@export var energy_cost := 0.0
@export var cooldown := 1.0 ## seconds before this item can be used again

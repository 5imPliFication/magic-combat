extends Node
## Testing toggles, flipped from the Test Lab panel (F2). Autoloaded as Cheats.

var infinite_health := false ## hits still register (numbers, flash) but cost no health
var infinite_energy := false
var no_cooldowns := false ## item/spell and dash cooldowns; the bolt's fire rate stays
var infinite_items := false ## using an item doesn't consume it
var enemies_passive := false ## enemies never start an attack
var enemies_frozen := false ## enemies neither move nor attack
var slow_motion := false:
	set(value):
		slow_motion = value
		Engine.time_scale = 0.3 if value else 1.0
var character: CharacterDef = null ## who the player plays; null = the scene's own (the mage)

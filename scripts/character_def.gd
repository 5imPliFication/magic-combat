class_name CharacterDef
extends Resource
## A playable character other than the mage built into player.tscn: its model, its basic
## attack (the node that handles left mouse) and its skills. Player applies it in _ready when
## Cheats.character is set (the Test Lab picks it, then reloads the scene).

@export var name := "Character"
@export var model: PackedScene ## replaces Player/Model; needs a CastPoint marker for skill effects
@export var basic_attack: Script ## replaces SpellCaster; the node is named after the script's class
@export var known: Array[Skill] = []
@export var loadout: Array[Skill] = [] ## Q E R F X, like SkillCaster.default_loadout

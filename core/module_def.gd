class_name ModuleDef
extends Resource
## A module's manifest, saved as modules/<id>/module.tres.

@export var id: StringName
@export var display_name: String
@export_multiline var description: String
## Modules that must be enabled for this one to load.
@export var depends_on: Array[StringName] = []
## A script that extends GameModule.
@export var module_script: Script
## Screens this module adds to the office, such as the cork board.
@export var screens: Array[PackedScene] = []

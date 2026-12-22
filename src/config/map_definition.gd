class_name MapDefinition
extends Resource

## Handcrafted odd-r hex map definition.
## Each row string contains single-character tile codes separated by spaces:
##   . = Passable plains (unowned)
##   F = Passable forest (unowned, +forest defense)
##   H = Passable hills (unowned, +hills defense)
##   M = Impassable mountain
##   L = Central landmark (passable plains, unowned)
##   P = Player capital (plains, owned by Player)
##   p = Player starting territory (passable plains, owned by Player)
##   R = Rival capital (plains, owned by Rival)
##   r = Rival starting territory (passable plains, owned by Rival)

@export var width: int = 7
@export var height: int = 7
@export var rows: PackedStringArray = PackedStringArray([
	". . H F . r .",
	". F M . H R r",
	". . F . . F .",
	"H M . L . M H",
	". F . . F . .",
	"p P H . M F .",
	". p . F H . .",
])

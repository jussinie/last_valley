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

@export var width: int = 11
@export var height: int = 9
@export var rows: PackedStringArray = PackedStringArray([
	". . H F . . F H . . .",
	". F . . H M . . r . .",
	". . M . F . . . H R r",
	"H . . F H . M . F H .",
	". F M . . L . . M F .",
	"H F . M . H F . . H .",
	"p P H . . . F . M . .",
	". p . . M H . . F . .",
	". . . H F . . F H . .",
])

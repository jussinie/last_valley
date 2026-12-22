class_name MapDefinition
extends Resource

## Handcrafted odd-r hex map definition.
## Each row string contains single-character tile codes separated by spaces:
##   . = Passable plains (unowned)
##   M = Impassable mountain
##   L = Central landmark (passable, unowned)
##   P = Player capital (owned by Player)
##   p = Player starting territory (passable, owned by Player)
##   R = Rival capital (owned by Rival)
##   r = Rival starting territory (passable, owned by Rival)

@export var width: int = 7
@export var height: int = 7
@export var rows: PackedStringArray = PackedStringArray([
	". . . . . r .",
	". . M . . R r",
	". . . . . . .",
	". M . L . M .",
	". . . . . . .",
	"p P . . M . .",
	". p . . . . .",
])

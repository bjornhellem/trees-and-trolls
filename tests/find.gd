extends Node
## Looks for the LAN games run.sh has started.
func _ready() -> void:
	var g: Array[Dictionary] = await Net.find_games()
	print("%s finding LAN games: %d found" % ["PASS" if g.size() > 0 else "FAIL", g.size()])
	get_tree().quit(0 if g.size() > 0 else 1)

extends Node
## The first frames of a round, to see that nothing flashes.
func _ready() -> void:
	var w := World.new()
	w.map = 1
	w.size = 4
	add_child(w)
	var v := View.new(w)
	add_child(v)
	w.start()
	for i in 4:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://shots/first%d.png" % i)
	get_tree().quit()

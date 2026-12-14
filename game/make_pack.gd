extends SceneTree
# Builds tornado-v2.pck from the plain project files (no export templates needed).
func _init():
	var out := "tornado-v2.pck"
	var p := PCKPacker.new()
	print("pck_start ", p.pck_start(out))
	for f in ["project.godot", "main.tscn", "main.gd", "arrow.gd", "CREDITS.txt"]:
		print("add ", f, " ", p.add_file("res://" + f, "project/" + f))
	print("flush ", p.flush(true))
	quit()

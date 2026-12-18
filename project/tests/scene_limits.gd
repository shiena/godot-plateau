## Run with --headless --script res://tests/scene_limits.gd
## Reproduces binary name truncation without loading the extension or rendering.
extends SceneTree

const GROUP_SIZE := 1024

func _init() -> void:
	var errors := 0
	for count in [256, 128]:
		var city := Node.new()
		city.name = "City"
		for i in count:
			var group := Node.new()
			group.name = "Group%d" % i
			city.add_child(group)
			group.owner = city
			for j in GROUP_SIZE:
				var building := Node.new()
				building.name = "Building%d" % (i * GROUP_SIZE + j)
				group.add_child(building)
				building.owner = city
		var scene := PackedScene.new()
		var status := scene.pack(city)
		city.free()
		var path := "user://plateau-limit-%s.scn" % OS.get_process_id()
		if status != OK or ResourceSaver.save(scene, path) != OK:
			quit(1)
			return
		var loaded := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if not loaded or loaded.get_state().get_node_count() != scene.get_state().get_node_count():
			quit(1)
			return
		var changed := 0
		for i in scene.get_state().get_node_count():
			if loaded.get_state().get_node_name(i) != scene.get_state().get_node_name(i):
				changed += 1
		print("nodes=%d changed_names=%d" % [scene.get_state().get_node_count(), changed])
		# A future engine may also preserve the names in the oversized case.
		if count == 128:
			errors += changed
	quit(1 if errors else 0)

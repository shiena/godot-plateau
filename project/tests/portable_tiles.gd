## Attach to a Node in a standalone project. Copy the entry and its tile directory beside it.
extends Node

@export_file("*.tscn") var entry := "res://relocated/city.tscn"

func _ready() -> void:
	var city = load(entry).instantiate()
	var ok: bool = city.get_child_count() == 0
	city.auto_update = false
	add_child(city)
	var center: Vector3 = city.bounds(city.catalog.tiles[0]).get_center()
	for y in [4000, 0, 4000]:
		city.update_position(center + Vector3.UP * y)
		for i in 15:
			await get_tree().process_frame
		var visible_count := 0
		for block in city.get_children():
			if block.visible:
				visible_count += 1
		ok = ok and visible_count == (8 if y == 0 else 1) and city.usage().failed == 0
		var repacked := PackedScene.new()
		ok = ok and repacked.pack(city) == OK and repacked.get_state().get_node_count() == 1
		print("portable y=",y," visible=",visible_count," packed=",repacked.get_state().get_node_count())
	print("extension=", ClassDB.class_exists("PLATEAUCityModel"), " ok=", ok)
	get_tree().quit(0 if ok else 1)

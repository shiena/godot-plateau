extends SceneTree

func _init() -> void:
	var parent := PLATEAUCityObjectTypeNode.new()
	var child := PLATEAUCityObjectTypeNode.new()
	parent.add_child(child)
	child.add_child(parent)
	var ok := child.get_parent() == parent and child.get_child_count() == 0
	var observer: WeakRef = weakref(parent)
	parent = null
	ok = ok and observer.get_ref() == null and child.get_parent() == null
	print("CHECK type_lifetime ok=", ok)
	quit(0 if ok else 1)

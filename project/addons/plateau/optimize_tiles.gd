## Run with --headless --script res://addons/plateau/optimize_tiles.gd -- <source.tscn> <new.tscn>
extends SceneTree

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Expected an existing tile entry and a new entry path.")
		quit(1)
		return
	var result := preload("plateau_tile_optimizer.gd").optimize(args[0], args[1])
	if result != OK:
		printerr("PLATEAU: ", error_string(result))
		quit(1)
		return
	print("Optimized entry: ",args[1])
	quit(0)

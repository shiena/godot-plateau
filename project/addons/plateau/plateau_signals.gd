@tool
extends HFlowContainer

var panel
var arm := OptionButton.new()
var step := OptionButton.new()
var color := OptionButton.new()
var duration := SpinBox.new()
var distance := SpinBox.new()
var program := {}
var node_id := 0

func setup(host) -> void:
	panel = host
	name = "Signals"
	panel._button(self,"Controller","Create / reset",change.bind("reset"))
	panel._button(self,"Remove","Remove",change.bind("remove"))
	arm.item_selected.connect(func(_i): refresh())
	step.item_selected.connect(func(_i): refresh())
	for title in ["Red","Yellow","Green"]:
		color.add_item(title)
	duration.min_value = 1
	duration.max_value = 600
	duration.suffix = "s"
	distance.min_value = 0
	distance.max_value = 50
	distance.step = 0.1
	distance.suffix = "m"
	distance.tooltip_text = "Lamp distance from the junction border along the approach"
	for control in [arm,distance,step,duration,color]:
		add_child(control)
	panel._button(self,"Apply","Update",change.bind("update"))
	panel._button(self,"Append","Add step",change.bind("append"))
	panel._button(self,"Delete","Delete step",change.bind("delete"))

static func approaches(junction: PLATEAURnIntersection) -> Array:
	var arms := {}
	for edge in junction.get_borders():
		if edge.get_flow_type() & PLATEAURnIntersectionEdge.FLOW_INBOUND:
			arms[edge.get_road().id] = true
	return arms.keys()

static func defaults(junction: PLATEAURnIntersection) -> Dictionary:
	var result := {"lights":{}, "steps":[]}
	for id in approaches(junction):
		result.lights[id] = 1.0
		for state in ["GREEN","YELLOW"]:
			result.steps.append({"seconds":30 if state == "GREEN" else 3,"colors":{id:state}})
	return result

func sync(item: PLATEAURnRoadBase) -> void:
	var old_arm := arm.selected
	var old_step := step.selected
	arm.clear()
	step.clear()
	program = {}
	node_id = 0
	if not item is PLATEAURnIntersection:
		return
	node_id = item.id
	program = panel.layer.signal_plans.get(node_id,{})
	if program.is_empty():
		return
	for id in program.lights:
		arm.add_item("Road %d"%id)
		arm.set_item_metadata(arm.item_count-1,id)
	for i in program.steps.size():
		step.add_item("Step %d"%(i+1))
	if arm.item_count and step.item_count:
		arm.select(clampi(old_arm,0,arm.item_count-1))
		step.select(clampi(old_step,0,step.item_count-1))
		refresh()

func refresh() -> void:
	if arm.selected < 0 or step.selected < 0:
		return
	var id: int = arm.get_item_metadata(arm.selected)
	distance.value = program.lights[id]
	var phase: Dictionary = program.steps[step.selected]
	duration.value = phase.seconds
	color.select(["RED","YELLOW","GREEN"].find(phase.colors.get(id,"RED")))

func change(action: String) -> void:
	if not node_id:
		panel.notice("Select a junction.",true)
		return
	var layer = panel.layer
	var next: Dictionary = layer.signal_plans.duplicate(true)
	if action == "reset":
		next[node_id] = defaults(layer.items[node_id])
	elif action == "remove":
		next.erase(node_id)
	elif step.selected >= 0 and arm.selected >= 0:
		var data: Dictionary = next[node_id]
		var id: int = arm.get_item_metadata(arm.selected)
		if action == "append":
			data.steps.append({"seconds":int(duration.value),"colors":{}})
		elif action == "delete" and data.steps.size() > 1:
			data.steps.remove_at(step.selected)
		elif action == "update":
			data.lights[id] = distance.value
			data.steps[step.selected].seconds = int(duration.value)
			data.steps[step.selected].colors[id] = color.get_item_text(color.selected).to_upper()
	if next == layer.signal_plans:
		return
	var history: EditorUndoRedoManager = panel.plugin.get_undo_redo()
	history.create_action("PLATEAU signal plan",UndoRedo.MERGE_DISABLE,layer)
	history.add_do_property(layer,"signal_plans",next)
	history.add_undo_property(layer,"signal_plans",layer.signal_plans)
	history.commit_action()

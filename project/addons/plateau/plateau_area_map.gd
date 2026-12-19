@tool
extends Control

var grid: GridContainer
var cells := {}
var bounds := Rect2()
var drag := false
var start := Vector2.ZERO
var cursor := Vector2.ZERO
var include := true
var query := ""

static func extent(code: String) -> Rect2:
	if code.length() < 4 or not code.is_valid_int():
		return Rect2()
	var origin := Vector2(code.substr(2,2).to_int(), -code.left(2).to_int()-1)
	var size_value := 1.0
	for i in [4,6]:
		if code.length() < i+2:
			break
		var n := 8 if i == 4 else 10
		size_value /= n
		origin += Vector2(code[i+1].to_int(),n-1-code[i].to_int())*size_value
	for i in range(8,code.length()):
		size_value *= 0.5
		var q := code[i].to_int()-1
		origin += Vector2(q%2,1-(q>>1))*size_value
	return Rect2(origin,Vector2.ONE*size_value)

func setup(parent: Control, checks: GridContainer) -> void:
	grid = checks
	name = "AreaMap"
	var search := LineEdit.new()
	search.placeholder_text = "Mesh code prefix · drag to select, right-drag to exclude"
	search.clear_button_enabled = true
	search.text_changed.connect(filter)
	parent.add_child(search)
	custom_minimum_size.y = 180
	parent.add_child(self)

func filter(prefix: String) -> void:
	query = prefix
	for item in grid.get_children():
		item.visible = item.text.begins_with(prefix)
	queue_redraw()

func rebuild() -> void:
	cells.clear()
	bounds = Rect2()
	for item in grid.get_children():
		var rect := extent(item.text)
		if rect.has_area():
			cells[item] = rect
			bounds = bounds.merge(rect) if bounds.has_area() else rect
			item.toggled.connect(func(_b): queue_redraw())
	filter(query)

func screen(rect: Rect2) -> Rect2:
	var scale_factor := minf(size.x/bounds.size.x,size.y/bounds.size.y)
	return Rect2((rect.position-bounds.get_center())*scale_factor+size*0.5,rect.size*scale_factor)

func select(rect: Rect2, state: bool) -> void:
	for item in cells:
		if item.visible and screen(cells[item]).intersects(rect):
			item.button_pressed = state

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		if event.pressed:
			drag = true
			include = event.button_index == MOUSE_BUTTON_LEFT
			start = event.position
			cursor = start
		elif drag:
			drag = false
			select(Rect2(start,event.position-start).abs().grow(0.1),include)
		accept_event()
		queue_redraw()
	elif event is InputEventMouseMotion:
		cursor = event.position
		queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("192733"))
	for item in cells:
		if not is_instance_valid(item) or not item.visible:
			continue
		var rect := screen(cells[item])
		draw_rect(rect, Color("268d93") if item.button_pressed else Color("435764"))
		draw_rect(rect,Color("13232f"),false,1)
		if rect.has_point(cursor):
			draw_rect(rect,Color.YELLOW,false,2)
			tooltip_text = item.text
		if rect.size.x > 82:
			draw_string(get_theme_default_font(),rect.get_center()+Vector2(-38,5),item.text,HORIZONTAL_ALIGNMENT_CENTER,76,12)
	if drag:
		draw_rect(Rect2(start,cursor-start).abs(), Color.LIME_GREEN if include else Color.TOMATO,false,2)

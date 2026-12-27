class_name FitScroll
extends TouchScroll
## Alto quanto il contenuto, ma mai più dello spazio disponibile: oltre quello, scorre.

var room := 600.0


static func wrap(child: Control, p_room: float) -> FitScroll:
	var s := FitScroll.new()
	s.room = p_room
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.follow_focus = true
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(child)
	child.minimum_size_changed.connect(s._fit)
	s._fit()
	return s


func _fit() -> void:
	if get_child_count() > 0:
		var want := minf((get_child(0) as Control).get_combined_minimum_size().y, room)
		if absf(want - custom_minimum_size.y) > 0.5:
			custom_minimum_size.y = want

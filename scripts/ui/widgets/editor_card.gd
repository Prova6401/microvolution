class_name EditorCard
extends GlassButton
## Scheda dell'inventario trascinabile sulla creatura.

var part_id := ""


func _get_drag_data(_at: Vector2) -> Variant:
	if part_id == "" or SettingsManager.uses_touch():
		return null
	var holder := Control.new()
	var d := PartThumb.part(part_id, Blueprint.palette_colors("lagoon"), Vector2(130, 90))
	d.size = Vector2(130, 90)
	d.position = -d.size * 0.5
	holder.add_child(d)
	set_drag_preview(holder)
	return {"part": part_id}

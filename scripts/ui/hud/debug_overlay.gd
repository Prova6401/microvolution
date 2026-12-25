class_name DebugOverlay
extends Control
## Prestazioni e rete in tempo reale (F3). Solo lettura: nessun comando.

var client: GameClient
var layer: CreatureLayer
var _times := PackedFloat32Array()
var _at := 0
var _text := Label.new()
var _t := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(330, 292)
	_times.resize(160)
	_text.add_theme_font_size_override("font_size", 13)
	_text.position = Vector2(12, 74)
	_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_child(_text)


func _process(delta: float) -> void:
	_times[_at] = delta * 1000.0
	_at = (_at + 1) % _times.size()
	if not visible:
		return
	queue_redraw()
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	var sorted := _times.duplicate()
	sorted.sort()
	var lines := PackedStringArray([
		"%d FPS   mediana %.1f ms   p99 %.1f ms" % [Engine.get_frames_per_second(), sorted[80], sorted[158]],
		"CPU %.2f ms   draw call %d   primitive %d" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)],
		"RAM %.0f MB   VRAM %.0f MB   nodi %d" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)],
		"qualità %s   scala %.2f" % [SettingsManager.quality_name(), get_viewport().get_final_transform().x.x]])
	if client:
		lines.append_array(PackedStringArray([
			"creature %d   cibo %d   corpi %d" % [client.entities.size(), client.food_pos.size(), layer.bodies.size()],
			"ping %d ms   giù %.1f KB/s   snapshot %d" % [roundi(client.ping_ms), client.bytes_in_rate / 1024.0, client.snapshots],
			"correzione media %.2f u   pos %d, %d" % [client.corrections, roundi(client.render_pos.x), roundi(client.render_pos.y)]]))
	if NetworkManager.server:
		var m := NetworkManager.server.metrics()
		lines.append("server tick %.2f ms (max %.1f)   snap %.2f ms" % [m.tick_ms, m.tick_max_ms, m.snap_ms])
		lines.append("server creature %d   cibo %d   IA %.2f ms" % [m.creatures, m.food, m.ai_ms])
	_text.text = "\n".join(lines)


func _draw() -> void:
	draw_style_box(UI.box(Color(0.0, 0.05, 0.08, 0.86), 14.0, Color(UI.ACCENT, 0.3), 1), Rect2(Vector2.ZERO, size))
	draw_line(Vector2(10, 66 - 16.7 * 1.6), Vector2(size.x - 10, 66 - 16.7 * 1.6), Color(UI.DNA, 0.4))
	for i in _times.size():
		var v := _times[(_at + i) % _times.size()]
		var h := minf(v * 1.6, 58.0)
		draw_line(Vector2(10 + i * 1.94, 66), Vector2(10 + i * 1.94, 66 - h), UI.DNA if v < 17.5 else (UI.WARN if v < 34.0 else UI.DANGER), 1.6)

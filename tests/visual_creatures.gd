extends Node2D
## Foglio di verifica visiva: genera un PNG con creature diverse. Uso: vedi tools/shots.


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("0b4a5e"))
	var views: Array[CreatureView] = []
	for i in 12:
		var d := Blueprint.default_creature() if i == 0 else CreatureGenerator.random(i * 97 + 5, 4 + i * 3)
		var v := CreatureView.new()
		add_child(v)
		v.set_blueprint(d)
		v.position = Vector2(200 + (i % 4) * 400, 150 + (i / 4) * 300)
		v.scale = Vector2.ONE * minf(1.55, 170.0 / v.shape.bound)
		views.append(v)
	for f in 40:
		for v in views:
			v.animate(1.0 / 60.0, -0.25, 0.8)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tests/output/creatures.png")
	get_tree().quit()

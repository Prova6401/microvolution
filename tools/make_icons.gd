extends SceneTree
## Genera dalle sorgenti SVG le icone per Windows (.ico), Android e macOS in assets/icons/export/.
##   python tools/gd.py --limit 30 -- -s res://tools/make_icons.gd

const OUT := "res://assets/icons/export/"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var svg := FileAccess.get_file_as_string("res://assets/icons/app_icon.svg")
	var draw := func(text: String, size: int) -> Image:
		var img := Image.new()
		img.load_svg_from_string(text, size / 256.0)
		return img
	(draw.call(svg, 192) as Image).save_png(OUT + "android_192.png")
	(draw.call(svg, 1024) as Image).save_png(OUT + "mac_1024.png")
	# Icona adattiva: sfondo pieno senza angoli tondi, disegno al centro nell'area sicura.
	var bg := draw.call(svg.replace('rx="58"', 'rx="0"'), 432) as Image
	var cut := svg.find("<rect")
	var end := svg.find("/>", cut) + 2
	var back := svg.substr(0, end).replace('rx="58"', 'rx="0"') + "</svg>"
	(draw.call(back, 432) as Image).save_png(OUT + "android_bg.png")
	var fg := draw.call(svg.substr(0, cut) + svg.substr(end), 300) as Image
	fg.convert(Image.FORMAT_RGBA8)
	var canvas := Image.create_empty(432, 432, false, Image.FORMAT_RGBA8)
	canvas.blit_rect(fg, Rect2i(0, 0, 300, 300), Vector2i(66, 66))
	canvas.save_png(OUT + "android_fg.png")
	# ICO con immagini PNG, letto da Windows Vista in poi.
	var sizes := [16, 24, 32, 48, 64, 128, 256]
	var pngs := []
	for s: int in sizes:
		pngs.append((draw.call(svg, s) as Image).save_png_to_buffer())
	var f := FileAccess.open(OUT + "windows.ico", FileAccess.WRITE)
	f.store_16(0); f.store_16(1); f.store_16(sizes.size())
	var at := 6 + 16 * sizes.size()
	for i in sizes.size():
		f.store_8(sizes[i] % 256); f.store_8(sizes[i] % 256); f.store_16(0); f.store_16(1); f.store_16(32)
		f.store_32(pngs[i].size()); f.store_32(at)
		at += pngs[i].size()
	for p: PackedByteArray in pngs:
		f.store_buffer(p)
	f.close()
	quit()

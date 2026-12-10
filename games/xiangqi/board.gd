extends Control

# The web overlay places its accessible pieces at the centers of the same 9 × 10 grid.
func _ready() -> void:
	resized.connect(queue_redraw)
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("window").boardReady()

func point(x: float, y: float) -> Vector2:
	return Vector2((x + 0.5) * size.x / 9, (y + 0.5) * size.y / 10)

func stroke(x: float, y: float, xx: float, yy: float) -> void:
	draw_line(point(x, y), point(xx, yy), Color("#76532f"), maxf(1, size.x / 480), true)

func _draw() -> void:
	for y in 10:
		stroke(0, y, 8, y)
	for x in 9:
		if x == 0 or x == 8:
			stroke(x, 0, x, 9)
		else:
			stroke(x, 0, x, 4)
			stroke(x, 5, x, 9)
	for y in [0, 7]:
		stroke(3, y, 5, y + 2)
		stroke(5, y, 3, y + 2)
	draw_rect(Rect2(point(-0.09,-0.09),point(8.09,9.09)-point(-0.09,-0.09)),Color("#805b36"),false,maxf(1, size.x / 230))
	for y in [2,3,6,7]:
		var files := [1,7] if y == 2 or y == 7 else [0,2,4,6,8]
		for x in files:
			for dx in [-1,1]:
				if x + dx < 0 or x + dx > 8:
					continue
				for dy in [-1,1]:
					var a: float = x + dx * 0.09
					var b: float = y + dy * 0.09
					stroke(a, b, x + dx * 0.22, b)
					stroke(a, b, a, y + dy * 0.22)

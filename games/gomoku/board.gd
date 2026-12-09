extends Control

const N := 15
var cells := PackedByteArray()
var player := 1
var moves := 0
var finished := false
var last := Vector2i(-1, -1)
var winning := PackedVector2Array()
var web_window: JavaScriptObject
var restart_callback: JavaScriptObject

func _ready() -> void:
	if OS.has_feature("web"):
		restart_callback = JavaScriptBridge.create_callback(_restart)
		web_window = JavaScriptBridge.get_interface("window")
		web_window.restartGame = restart_callback
	resized.connect(queue_redraw)
	_restart([])

func _restart(_args: Array) -> void:
	cells.resize(N * N)
	cells.fill(0)
	player = 1
	moves = 0
	finished = false
	last = Vector2i(-1, -1)
	winning.clear()
	if web_window:
		web_window.resetBoard(N)
	_status("黑方先行")
	queue_redraw()

func _status(message: String) -> void:
	if web_window:
		web_window.showTurn(message)

func _step() -> float:
	return minf(size.x, size.y) / (N + 1)

func _origin() -> Vector2:
	return (size - Vector2.ONE * (N - 1) * _step()) / 2

func _point(p: Vector2) -> Vector2:
	return _origin() + p * _step()

func _inside(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < N and p.y < N

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and _step() > 0:
		place(Vector2i(((event.position - _origin()) / _step()).round()))

func place(p: Vector2i) -> void:
	if finished or not _inside(p) or cells[p.y * N + p.x] != 0:
		return
	cells[p.y * N + p.x] = player
	last = p
	moves += 1
	for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i(1, 1), Vector2i(1, -1)]:
		var a := p
		var b := p
		while _inside(a - d) and cells[(a.y - d.y) * N + a.x - d.x] == player:
			a -= d
		while _inside(b + d) and cells[(b.y + d.y) * N + b.x + d.x] == player:
			b += d
		if maxi(absi(b.x - a.x), absi(b.y - a.y)) >= 4:
			winning = PackedVector2Array([Vector2(a), Vector2(b)])
			break
	if web_window:
		web_window.showStone(p.x, p.y, player)
		if winning.size() == 2:
			web_window.showWin(winning[0].x, winning[0].y, winning[1].x, winning[1].y)
	finished = not winning.is_empty() or moves == N * N
	if not winning.is_empty():
		_status("黑方获胜" if player == 1 else "白方获胜")
	elif finished:
		_status("和棋")
	else:
		player = 3 - player
		_status("黑方落子" if player == 1 else "白方落子")
	queue_redraw()

func _draw() -> void:
	var step := _step()
	draw_rect(Rect2(_origin() - Vector2.ONE * step * 0.7, Vector2.ONE * step * (N + 0.4)), Color("#e8c994"))
	for i in N:
		draw_line(_point(Vector2(i, 0)), _point(Vector2(i, N - 1)), Color("#856940"), 1.0)
		draw_line(_point(Vector2(0, i)), _point(Vector2(N - 1, i)), Color("#856940"), 1.0)
	for y in [3, 7, 11]:
		for x in [3, 7, 11]:
			draw_circle(_point(Vector2(x, y)), step * 0.075, Color("#704f32"))
	if web_window or cells.size() != N * N:
		return
	for y in N:
		for x in N:
			var stone := cells[y * N + x]
			if stone != 0:
				var color := Color("#252a29") if stone == 1 else Color("#fffaf0")
				draw_circle(_point(Vector2(x, y)), step * 0.43, color, true, -1, true)
	if last.x >= 0:
		draw_circle(_point(Vector2(last)), step * 0.11, Color("#d97a46"))
	if winning.size() == 2:
		draw_line(_point(winning[0]), _point(winning[1]), Color("#d97a46"), step * 0.13, true)

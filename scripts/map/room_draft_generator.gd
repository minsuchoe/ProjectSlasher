class_name RoomDraftGenerator
extends RefCounted
## "AI 초안" 방 생성기. 파라미터와 시드로 방 격자를 절차적으로 만든 뒤 RoomValidator를
## 통과할 때까지 시드를 바꿔 재시도한다. 결과는 항상 origin=GENERATED, status=DRAFT로 나오며
## 사람이 에디터에서 검토·수정·승인해야 런타임 풀에 들어간다.

const DEFAULT_PARAMS: Dictionary = {
	"width": 36,
	"height": 20,
	"doors": [&"left", &"right"],
	"platform_density": 0.55,
	"enemy_count": 3,
	"room_type": RoomTemplate.RoomType.COMBAT,
	"seed": 0,
	"id_prefix": "draft",
}
const MAX_ATTEMPTS: int = 40
const DOOR_SIZE: int = 3
const DOOR_CLEARANCE: int = 4


static func generate(params: Dictionary = {}) -> RoomTemplate:
	var p: Dictionary = DEFAULT_PARAMS.duplicate()
	p.merge(params, true)
	var base_seed: int = p["seed"]
	var template: RoomTemplate = null
	for attempt: int in MAX_ATTEMPTS:
		var seed_value: int = base_seed + attempt * 7919
		var rows: PackedStringArray = generate_rows(p, seed_value)
		template = _wrap(rows, p, seed_value)
		if not RoomValidator.has_errors(RoomValidator.validate(template)):
			return template
	return template  # 실패 시 마지막 시도(에러 포함)를 돌려주고 에디터가 표시한다


static func generate_rows(p: Dictionary, seed_value: int) -> PackedStringArray:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var w: int = maxi(int(p["width"]), RoomValidator.MIN_WIDTH)
	var h: int = maxi(int(p["height"]), RoomValidator.MIN_HEIGHT)
	var doors: Array = p["doors"]
	var density: float = clampf(float(p["platform_density"]), 0.0, 1.0)
	var cells: Cells = Cells.new(w, h)

	# 1) 지면 높낮이: 1~3칸 두께로 구간마다 오르내리는 랜덤 워크
	var ground_top: PackedInt32Array = PackedInt32Array()
	ground_top.resize(w)
	var thickness: int = rng.randi_range(1, 2)
	var x: int = 1
	while x < w - 1:
		var run: int = rng.randi_range(4, 9)
		for i: int in run:
			if x + i < w - 1:
				ground_top[x + i] = h - 1 - thickness
		x += run
		thickness = clampi(thickness + rng.randi_range(-1, 1), 1, 3)
	ground_top[0] = ground_top[1]
	ground_top[w - 1] = ground_top[w - 2]
	for cx: int in range(1, w - 1):
		for cy: int in range(ground_top[cx], h - 1):
			cells.put(cx, cy, RoomTiles.SOLID)

	# 2) 문
	var reserved: Dictionary = {}  # 발판·장애물 금지 영역
	if doors.has(RoomTemplate.SIDE_LEFT):
		_side_door(cells, 0, ground_top[1], reserved)
	if doors.has(RoomTemplate.SIDE_RIGHT):
		_side_door(cells, w - 1, ground_top[w - 2], reserved)
	var top_x: int = -1
	if doors.has(RoomTemplate.SIDE_TOP):
		top_x = rng.randi_range(floori(w * 0.25), floori(w * 0.75))
		for dx: int in range(-1, 2):
			cells.put(top_x + dx, 0, RoomTiles.DOOR)
			for ry: int in range(1, 3):
				reserved[Vector2i(top_x + dx, ry)] = true
	if doors.has(RoomTemplate.SIDE_BOTTOM):
		var bottom_x: int = rng.randi_range(floori(w * 0.25), floori(w * 0.75))
		if top_x >= 0 and absi(bottom_x - top_x) < 5:
			bottom_x = clampi(top_x + (8 if top_x * 2 < w else -8), 3, w - 4)
		for dx: int in range(-1, 2):
			for cy: int in range(1, h - 1):
				if cy >= ground_top[bottom_x + dx]:
					cells.put(bottom_x + dx, cy, RoomTiles.EMPTY)
				reserved[Vector2i(bottom_x + dx, cy)] = true
			cells.put(bottom_x + dx, h - 1, RoomTiles.DOOR)

	var highest_ground: int = h
	for cx: int in range(1, w - 1):
		highest_ground = mini(highest_ground, ground_top[cx])

	# 3) 위쪽 문까지 계단식 발판 (먼저 깔아 두고, 일반 발판은 이것을 피해 배치)
	if top_x >= 0:
		var step_y: int = 4
		var offset: int = 0
		while step_y < highest_ground - 2:
			var sx: int = clampi(top_x + offset - 2, 2, w - 7)
			if _area_free(cells, reserved, sx, sx + 4, step_y, step_y, false):
				for i: int in 5:
					cells.put(sx + i, step_y, RoomTiles.PLATFORM)
			step_y += 3
			offset = 4 if offset <= 0 else -4

	# 4) 발판 층: 지면에서 3~4칸 간격으로 위로 쌓는다 (1단 점프로 오를 수 있는 간격).
	#    위아래 1칸·좌우 1칸에 다른 지형이 있으면 놓지 않는다 (겹친 발판·조각 발판 방지).
	var layer_y: int = highest_ground - rng.randi_range(3, 4)
	while layer_y >= 3:
		var cursor: int = rng.randi_range(2, 5)
		while cursor < w - 3:
			if rng.randf() < density:
				var length: int = mini(rng.randi_range(3, 7), w - 2 - cursor)
				var tile: String = RoomTiles.SOLID if rng.randf() < 0.18 else RoomTiles.PLATFORM
				if length >= 3 and _area_free(cells, reserved, cursor - 1, cursor + length, layer_y - 1, layer_y + 1, true):
					for i: int in length:
						cells.put(cursor + i, layer_y, tile)
				cursor += length + rng.randi_range(3, 6)
			else:
				cursor += rng.randi_range(3, 5)
		layer_y -= rng.randi_range(3, 4)

	# 5) 랜덤 블록: 지면 위 1칸 둔덕
	var bumps: int = roundi(density * 4.0)
	for i: int in bumps:
		var bx: int = rng.randi_range(DOOR_CLEARANCE, w - 1 - DOOR_CLEARANCE)
		var by: int = ground_top[bx] - 1
		if not _is_reserved(reserved, bx, by) and cells.at(bx, by) == RoomTiles.EMPTY:
			cells.put(bx, by, RoomTiles.RANDOM_SOLID)

	# 6) 마커: 적 / 보상
	var stand_spots: Array[Vector2i] = _stand_spots(cells, reserved)
	var room_type: int = p["room_type"]
	if room_type == RoomTemplate.RoomType.TREASURE:
		var center: Vector2i = _closest_spot(stand_spots, Vector2i(w >> 1, h >> 1))
		if center.x >= 0:
			cells.put(center.x, center.y, RoomTiles.TREASURE)
	elif room_type == RoomTemplate.RoomType.COMBAT or room_type == RoomTemplate.RoomType.BOSS:
		var enemy_total: int = int(p["enemy_count"])
		var placed: Array[Vector2i] = []
		# Array.shuffle은 전역 RNG를 쓰므로 시드 재현을 위해 직접 섞는다
		stand_spots = _seeded_shuffle(stand_spots, rng)
		for spot: Vector2i in stand_spots:
			if placed.size() >= enemy_total + 2:
				break
			var too_close: bool = false
			for other: Vector2i in placed:
				if absi(other.x - spot.x) < 4 and absi(other.y - spot.y) < 3:
					too_close = true
					break
			if too_close:
				continue
			placed.append(spot)
			cells.put(spot.x, spot.y, RoomTiles.ENEMY if placed.size() <= enemy_total else RoomTiles.ENEMY_OPTIONAL)
	return cells.to_rows()


static func _wrap(rows: PackedStringArray, p: Dictionary, seed_value: int) -> RoomTemplate:
	var template: RoomTemplate = RoomTemplate.new()
	template.id = "%s_%d" % [p["id_prefix"], absi(seed_value) % 1000000]
	template.room_type = p["room_type"]
	template.origin = RoomTemplate.Origin.GENERATED
	template.status = RoomTemplate.Status.DRAFT
	template.generator_seed = seed_value
	var door_names: PackedStringArray = PackedStringArray()
	for side: Variant in p["doors"]:
		door_names.append(str(side))
	template.notes = "AI 초안 — 문:%s 밀도:%.2f 적:%d 시드:%d" % [
		",".join(door_names), float(p["platform_density"]), int(p["enemy_count"]), seed_value]
	template.set_rows(rows)
	return template


static func _side_door(cells: Cells, x: int, floor_row: int, reserved: Dictionary) -> void:
	var inner: int = 1 if x == 0 else x - 1
	for i: int in DOOR_SIZE:
		var y: int = floor_row - 1 - i
		cells.put(x, y, RoomTiles.DOOR)
	for dx: int in DOOR_CLEARANCE:
		var cx: int = inner + dx if x == 0 else inner - dx
		for i: int in DOOR_SIZE + 1:
			reserved[Vector2i(cx, floor_row - 1 - i)] = true


## 영역의 모든 칸이 비어 있는가. check_reserved면 문 앞 금지 영역도 피한다.
static func _area_free(cells: Cells, reserved: Dictionary, x0: int, x1: int, y0: int, y1: int, check_reserved: bool) -> bool:
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			if x <= 0 or x >= cells.w - 1 or y <= 0 or y >= cells.h - 1:
				continue
			if cells.at(x, y) != RoomTiles.EMPTY:
				return false
			if check_reserved and reserved.has(Vector2i(x, y)):
				return false
	return true


static func _is_reserved(reserved: Dictionary, x: int, y: int) -> bool:
	return reserved.has(Vector2i(x, y)) or reserved.has(Vector2i(x, y + 1)) or reserved.has(Vector2i(x, y - 1))


static func _stand_spots(cells: Cells, reserved: Dictionary) -> Array[Vector2i]:
	var spots: Array[Vector2i] = []
	for y: int in range(2, cells.h - 1):
		for x: int in range(2, cells.w - 2):
			if reserved.has(Vector2i(x, y)):
				continue
			var here: String = cells.at(x, y)
			var above: String = cells.at(x, y - 1)
			var below: String = cells.at(x, y + 1)
			if here == RoomTiles.EMPTY and above == RoomTiles.EMPTY \
					and (below == RoomTiles.SOLID or below == RoomTiles.PLATFORM):
				spots.append(Vector2i(x, y))
	return spots


static func _closest_spot(spots: Array[Vector2i], target: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_dist: float = INF
	for spot: Vector2i in spots:
		var d: float = Vector2(spot - target).length_squared()
		if d < best_dist:
			best_dist = d
			best = spot
	return best


static func _seeded_shuffle(items: Array[Vector2i], rng: RandomNumberGenerator) -> Array[Vector2i]:
	for i: int in range(items.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = items[i]
		items[i] = items[j]
		items[j] = tmp
	return items


## 편집용 가변 격자.
class Cells:
	var w: int
	var h: int
	var data: PackedStringArray = PackedStringArray()

	func _init(p_w: int, p_h: int) -> void:
		w = p_w
		h = p_h
		data = RoomTemplate.make_empty_rows(w, h)

	func at(x: int, y: int) -> String:
		if x < 0 or y < 0 or x >= w or y >= h:
			return RoomTiles.SOLID
		return data[y][x]

	func put(x: int, y: int, c: String) -> void:
		if x < 0 or y < 0 or x >= w or y >= h:
			return
		var row: String = data[y]
		data[y] = row.substr(0, x) + c + row.substr(x + 1)

	func to_rows() -> PackedStringArray:
		return data.duplicate()

extends SceneTree
## 층 조립 스모크 테스트 (헤드리스).
## 실행: "$GODOT" --headless --path . --script res://tests/floor_generation_test.gd

const SEED_COUNT: int = 40

var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_layouts()
	_test_determinism()
	_test_prefers_approved_rooms()
	await _test_floor_run_transitions()
	print("RESULT: %s (%d failure(s))" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   - ", label)
	else:
		failures += 1
		print("  FAIL - ", label)


func _test_layouts() -> void:
	var templates: Array[RoomTemplate] = RoomLibrary.load_all(true)
	var problems: PackedStringArray = PackedStringArray()
	var sizes: Dictionary = {}
	var gaps: Dictionary = {}
	var started: int = Time.get_ticks_msec()
	for i: int in SEED_COUNT:
		var seed_value: int = 5000 + i * 131
		var layout: FloorLayout = FloorGenerator.generate(seed_value, templates)
		var problem: String = _layout_problem(layout)
		if not problem.is_empty():
			problems.append("seed %d: %s" % [seed_value, problem])
		sizes[layout.rooms.size()] = int(sizes.get(layout.rooms.size(), 0)) + 1
		for gap: String in layout.content_gaps:
			gaps[gap] = true
	for problem: String in problems.slice(0, 5):
		print("    ", problem)
	_check(problems.is_empty(), "층 %d개 구조 검사 (%d ms, 방 수 분포 %s)" % [SEED_COUNT, Time.get_ticks_msec() - started, str(sizes)])
	print("    부족한 방 조합 %d종: %s" % [gaps.size(), ", ".join(PackedStringArray(gaps.keys()))])


func _layout_problem(layout: FloorLayout) -> String:
	var count: int = layout.rooms.size()
	if count < 8 or count > 12:
		return "방 수 %d" % count
	var starts: int = 0
	var bosses: int = 0
	for pos: Vector2i in layout.order:
		var room: FloorLayout.Room = layout.get_room(pos)
		if room.room_type == RoomTemplate.RoomType.START:
			starts += 1
		if room.room_type == RoomTemplate.RoomType.BOSS:
			bosses += 1
		if room.sides.is_empty():
			return "고립된 방 %s" % pos
		for side: StringName in room.sides:
			var other: FloorLayout.Room = layout.get_room(layout.neighbor_pos(pos, side))
			if other == null or not other.sides.has(FloorLayout.OPPOSITE[side]):
				return "비대칭 연결 %s %s" % [pos, side]
		if room.template == null:
			return "템플릿 없음 %s" % pos
		var template_sides: Array[StringName] = room.template.get_door_sides()
		for side: StringName in room.sides:
			if not template_sides.has(side):
				return "템플릿 %s에 %s 문 없음" % [room.template.id, side]
		if room.template.room_type != room.room_type:
			return "방 종류 불일치 %s" % pos
		if RoomValidator.has_errors(RoomValidator.validate(room.template)):
			return "검증 실패 템플릿 %s" % room.template.id
	if starts != 1 or bosses != 1:
		return "시작 %d개 / 보스 %d개" % [starts, bosses]
	if layout.main_path[layout.main_path.size() - 1] != layout.boss_pos:
		return "보스가 주경로 끝이 아님"
	if layout.get_room(layout.main_path[layout.main_path.size() - 2]).room_type != RoomTemplate.RoomType.REST:
		return "보스 직전이 휴식처가 아님"
	for i: int in range(1, layout.main_path.size()):
		if layout.main_path[i].y < layout.main_path[i - 1].y:
			return "주경로가 위로 올라감"
	# 전체 연결성
	var seen: Dictionary = {layout.start_pos: true}
	var queue: Array[Vector2i] = [layout.start_pos]
	while not queue.is_empty():
		var pos_q: Vector2i = queue.pop_front()
		for side: StringName in layout.get_room(pos_q).sides:
			var next: Vector2i = layout.neighbor_pos(pos_q, side)
			if not seen.has(next):
				seen[next] = true
				queue.append(next)
	if seen.size() != count:
		return "연결되지 않은 방 있음"
	return ""


func _test_determinism() -> void:
	var templates: Array[RoomTemplate] = RoomLibrary.load_all(true)
	var a: FloorLayout = FloorGenerator.generate(777, templates)
	var b: FloorLayout = FloorGenerator.generate(777, templates)
	var same: bool = a.order == b.order
	if same:
		for pos: Vector2i in a.order:
			var ra: FloorLayout.Room = a.get_room(pos)
			var rb: FloorLayout.Room = b.get_room(pos)
			if ra.room_type != rb.room_type or ra.template.grid != rb.template.grid or ra.build_seed != rb.build_seed:
				same = false
	_check(same, "같은 시드 → 같은 층")


func _test_prefers_approved_rooms() -> void:
	# 승인된 좌우 전투방이 있으면 [좌,우] 전투 자리는 AI 대체 없이 채워져야 한다
	var templates: Array[RoomTemplate] = RoomLibrary.load_all(true)
	var lr_slots: int = 0
	var lr_fallbacks: int = 0
	for i: int in 20:
		var layout: FloorLayout = FloorGenerator.generate(9000 + i, templates)
		for pos: Vector2i in layout.order:
			var room: FloorLayout.Room = layout.get_room(pos)
			if room.room_type == RoomTemplate.RoomType.COMBAT and room.sides.size() == 2 \
					and room.sides.has(&"left") and room.sides.has(&"right"):
				lr_slots += 1
				if room.is_fallback:
					lr_fallbacks += 1
	_check(lr_slots > 0 and lr_fallbacks == 0, "좌우 전투 자리 %d곳 모두 승인된 방 사용" % lr_slots)
	var no_fallback: FloorLayout = FloorGenerator.generate(1, [] as Array[RoomTemplate], {"allow_fallback": false})
	var empty_slots: int = 0
	for pos: Vector2i in no_fallback.order:
		if no_fallback.get_room(pos).template == null:
			empty_slots += 1
	_check(empty_slots == no_fallback.rooms.size(), "대체 금지 시 빈 자리로 남김")


func _test_floor_run_transitions() -> void:
	FloorRun.forced_seed = 4242
	var run: FloorRun = (load("res://scenes/floor_run.tscn") as PackedScene).instantiate() as FloorRun
	root.add_child(run)
	await _frames(20)
	_check(run.current_pos == run.layout.start_pos and run.player.is_on_floor(), "시작방에서 착지")
	# 주경로를 따라 보스방까지 문을 통과한다 (잠긴 방은 적을 처치 처리)
	var path: Array[Vector2i] = run.layout.main_path
	var ok: bool = true
	for i: int in range(1, path.size()):
		var side: StringName = FloorLayout.side_toward(path[i - 1], path[i])
		for enemy: Node in run.room.get_node("Enemies").get_children():
			if enemy.has_signal(&"died"):
				enemy.emit_signal(&"died")
			enemy.queue_free()
		await _frames(2)
		var door_index: int = -1
		for d: int in run.room.doors.size():
			if run.room.doors[d]["side"] == side:
				door_index = d
		if door_index < 0 or run.room.doors_locked:
			ok = false
			print("    문 %s 없음/잠김 at %s" % [side, path[i - 1]])
			break
		run.room.door_entered.emit(door_index, side)
		await _frames(12)
		if run.current_pos != path[i]:
			ok = false
			print("    이동 실패 %s -> %s" % [path[i - 1], path[i]])
			break
		var player_cell: Vector2i = Vector2i(run.player.global_position / RoomTemplate.TILE_SIZE)
		var rows: PackedStringArray = run.room.rows
		if player_cell.y < 0 or player_cell.y >= rows.size() or player_cell.x < 0 or player_cell.x >= rows[0].length() \
				or rows[player_cell.y][player_cell.x] == RoomTiles.SOLID:
			ok = false
			print("    벽 속에 스폰 %s (%s 진입)" % [player_cell, side])
			break
	_check(ok, "주경로 %d개 방을 문으로 통과해 보스방 도달" % path.size())
	var start_room: FloorLayout.Room = run.layout.get_room(run.layout.start_pos)
	_check(start_room.visited and start_room.cleared, "방문·클리어 상태 기록")
	run.queue_free()
	FloorRun.forced_seed = 0
	await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await physics_frame

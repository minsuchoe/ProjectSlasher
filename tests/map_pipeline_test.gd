extends SceneTree
## 맵 파이프라인 스모크 테스트 (헤드리스).
## 실행: "$GODOT" --headless --path . --script res://tests/map_pipeline_test.gd

const HAND_ROOM: String = "res://resources/rooms/combat_ruins_hall_01.tres"
const TEMP_PATH: String = "user://map_pipeline_test_room.tres"

var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_validator_catches_errors()
	_test_generator_produces_valid_rooms()
	_test_saved_rooms_valid()
	_test_save_roundtrip()
	await _test_builder()
	await _test_scenes_load()
	print("RESULT: %s (%d failure(s))" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   - ", label)
	else:
		failures += 1
		print("  FAIL - ", label)


func _test_validator_catches_errors() -> void:
	var rows: PackedStringArray = RoomTemplate.make_empty_rows(20, 10)
	var no_doors: Dictionary = RoomValidator.validate_rows(rows, RoomTemplate.RoomType.COMBAT)
	_check(RoomValidator.has_errors(no_doors), "문 없는 방은 에러")
	# 왼쪽 문 + 오른쪽 문을 벽으로 가로막기
	for y: int in range(6, 9):
		rows[y] = "D" + rows[y].substr(1, 18) + "D"
	_check(not RoomValidator.has_errors(RoomValidator.validate_rows(rows, RoomTemplate.RoomType.REST)), "평지 양쪽 문은 통과")
	var blocked: PackedStringArray = rows.duplicate()
	for y: int in range(1, 9):
		blocked[y] = blocked[y].substr(0, 10) + "#" + blocked[y].substr(11)
	_check(RoomValidator.has_errors(RoomValidator.validate_rows(blocked, RoomTemplate.RoomType.REST)), "벽으로 막힌 문은 에러")
	var low_wall: PackedStringArray = rows.duplicate()
	for y: int in range(7, 9):
		low_wall[y] = low_wall[y].substr(0, 10) + "#" + low_wall[y].substr(11)
	_check(not RoomValidator.has_errors(RoomValidator.validate_rows(low_wall, RoomTemplate.RoomType.REST)), "2칸 벽은 점프로 통과")
	_check(RoomValidator.max_rise_tiles() >= 4, "점프 높이 %d칸 계산" % RoomValidator.max_rise_tiles())


func _test_generator_produces_valid_rooms() -> void:
	var door_sets: Array = [
		[&"left", &"right"], [&"left", &"top"], [&"right", &"bottom"],
		[&"left", &"right", &"top", &"bottom"], [&"top", &"bottom"], [&"left"],
	]
	var total: int = 0
	var valid: int = 0
	var started: int = Time.get_ticks_msec()
	for i: int in 24:
		var doors: Array = door_sets[i % door_sets.size()]
		var typed_doors: Array[StringName] = []
		typed_doors.assign(doors)
		var template: RoomTemplate = RoomDraftGenerator.generate({
			"doors": typed_doors, "seed": 1000 + i * 37, "platform_density": 0.3 + 0.05 * (i % 10),
		})
		total += 1
		var result: Dictionary = RoomValidator.validate(template)
		if RoomValidator.has_errors(result):
			print("    generator fail seed=%d doors=%s: %s" % [template.generator_seed, str(doors), result["issues"][0]["message"]])
		else:
			valid += 1
		_check_once_sides(template, typed_doors)
	_check(valid == total, "AI 초안 %d/%d개 검증 통과 (%d ms)" % [valid, total, Time.get_ticks_msec() - started])
	var a: RoomTemplate = RoomDraftGenerator.generate({"seed": 42})
	var b: RoomTemplate = RoomDraftGenerator.generate({"seed": 42})
	_check(a.grid == b.grid, "같은 시드 → 같은 초안")
	_check(a.origin == RoomTemplate.Origin.GENERATED and a.status == RoomTemplate.Status.DRAFT, "초안은 GENERATED/DRAFT")


var _side_mismatch_reported: bool = false


func _check_once_sides(template: RoomTemplate, doors: Array[StringName]) -> void:
	var sides: Array[StringName] = template.get_door_sides()
	for side: StringName in doors:
		if not sides.has(side) and not _side_mismatch_reported:
			_side_mismatch_reported = true
			_check(false, "요청한 문 방향 %s 누락 (%s)" % [side, template.id])


func _test_saved_rooms_valid() -> void:
	var paths: PackedStringArray = RoomLibrary.list_paths()
	_check(paths.size() >= 1, "방 라이브러리 %d개" % paths.size())
	for path: String in paths:
		var template: RoomTemplate = RoomLibrary.load_template(path, true)
		var result: Dictionary = RoomValidator.validate(template)
		_check(template != null and not RoomValidator.has_errors(result), "검증 통과: %s" % path.get_file())
	var approved: Array[RoomTemplate] = RoomLibrary.load_all(true)
	for template: RoomTemplate in approved:
		if template.status != RoomTemplate.Status.APPROVED:
			_check(false, "load_all(only_approved)에 초안 포함됨")
	var lr: Array[StringName] = [&"left", &"right"]
	_check(not RoomLibrary.filter(approved, RoomTemplate.RoomType.COMBAT, lr).is_empty(), "승인된 좌우 전투방 필터")


func _test_save_roundtrip() -> void:
	var template: RoomTemplate = RoomDraftGenerator.generate({"seed": 7})
	var err: Error = RoomLibrary.save_template(template, TEMP_PATH)
	_check(err == OK, "저장 성공")
	var loaded: RoomTemplate = RoomLibrary.load_template(TEMP_PATH, true)
	_check(loaded != null and loaded.grid == template.grid and loaded.generator_seed == template.generator_seed, "저장→로드 격자 동일")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_PATH))


func _test_builder() -> void:
	var template: RoomTemplate = RoomLibrary.load_template(HAND_ROOM, true)
	var builder: RoomBuilder = RoomBuilder.new()
	root.add_child(builder)
	builder.build(template, 1234)
	await _frames(2)
	var terrain: Node = builder.get_node_or_null("Terrain")
	_check(terrain != null and terrain.get_child_count() > 0 and terrain.get_child_count() < 40, "지형 충돌 병합 (%d개)" % (terrain.get_child_count() if terrain else 0))
	_check(builder.get_node("Platforms").get_child_count() == 5, "일방향 발판 5개")
	_check(builder.doors.size() == 2, "문 2개")
	var fixed_enemies: int = RoomTemplate.find_chars(template.get_rows(), RoomTiles.ENEMY).size()
	_check(builder.get_alive_enemy_count() >= fixed_enemies, "적 스폰 %d개 (확정 %d)" % [builder.get_alive_enemy_count(), fixed_enemies])
	_check(builder.doors_locked, "전투 중 문 잠김")
	var cleared: Array[bool] = [false]
	builder.room_cleared.connect(func() -> void: cleared[0] = true)
	for enemy: Node in builder.get_node("Enemies").get_children():
		enemy.emit_signal(&"died")
	_check(cleared[0] and not builder.doors_locked, "적 전멸 → 문 개방")
	builder.build(template, 99)
	await _frames(2)
	_check(builder.get_node("Enemies").get_child_count() >= fixed_enemies, "재빌드 동작")
	builder.queue_free()
	await _frames(2)


func _test_scenes_load() -> void:
	RoomPlaytest.pending_template = RoomLibrary.load_template(HAND_ROOM, true)
	var playtest: Node = (load("res://scenes/tools/room_playtest.tscn") as PackedScene).instantiate()
	root.add_child(playtest)
	await _frames(30)
	var player: Player = playtest.get_node("Player") as Player
	_check(player.is_on_floor(), "플레이테스트: 플레이어가 바닥에 착지")
	playtest.queue_free()
	RoomPlaytest.pending_template = null
	await _frames(2)
	var editor: Node = (load("res://scenes/tools/map_editor.tscn") as PackedScene).instantiate()
	root.add_child(editor)
	await _frames(3)
	_check(editor.get("_template") != null, "맵 에디터 씬 로드")
	editor.call("_generate")
	_check(not RoomValidator.has_errors(editor.get("_last_result")), "에디터 AI 초안 생성")
	editor.queue_free()
	await _frames(2)
	await _test_editor_review()


## 검토 흐름: 초안 큐·이동·다시 뽑기·에러 시 승인 거부. 파일을 쓰지 않는 동작만 검사한다.
func _test_editor_review() -> void:
	var editor: MapEditor = (load("res://scenes/tools/map_editor.tscn") as PackedScene).instantiate() as MapEditor
	root.add_child(editor)
	await _frames(3)
	var queue: PackedStringArray = editor.review_queue()
	var draft_count: int = 0
	for template: RoomTemplate in RoomLibrary.load_all(false):
		if template.status == RoomTemplate.Status.DRAFT:
			draft_count += 1
	_check(queue.size() == draft_count, "검토 큐 = 초안 %d개" % draft_count)
	if queue.size() < 2:
		editor.queue_free()
		return
	_check(editor.get("_path") == queue[0], "에디터는 첫 초안부터 연다")
	editor.go_to_draft(1)
	_check(editor.get("_path") == queue[1], "다음 초안으로 이동")
	editor.go_to_draft(-1)
	editor.go_to_draft(-1)
	_check(editor.get("_path") == queue[queue.size() - 1], "처음에서 이전 → 마지막 초안 (순환)")

	var before: RoomTemplate = (editor.get("_template") as RoomTemplate).make_copy()
	editor.reroll()
	var after: RoomTemplate = editor.get("_template")
	_check(after.id == before.id and editor.get("_path") == queue[queue.size() - 1], "다시 뽑기: ID·파일 유지")
	_check(after.get_door_sides() == before.get_door_sides() and after.get_width() == before.get_width(), "다시 뽑기: 문 조합·크기 유지")
	_check(after.grid != before.grid and editor.get("_dirty"), "다시 뽑기: 격자 변경·미저장 표시")

	# 문을 모두 지워 에러를 만들면 승인 저장이 거부되고 상태도 초안으로 돌아와야 한다.
	var canvas: RoomCanvas = editor.get("_canvas")
	var rows: PackedStringArray = canvas.rows
	for y: int in rows.size():
		rows[y] = rows[y].replace(RoomTiles.DOOR, RoomTiles.SOLID)
	canvas.set_rows(rows)
	var path_before: String = editor.get("_path")
	var modified_before: int = FileAccess.get_modified_time(path_before)
	editor.approve_and_next()
	_check(editor.get("_path") == path_before and FileAccess.get_modified_time(path_before) == modified_before, "에러 있는 초안은 승인·이동하지 않음")
	_check((editor.get("_template") as RoomTemplate).status == RoomTemplate.Status.DRAFT, "승인 실패 시 상태는 초안 유지")
	editor.set("_dirty", false)
	editor.queue_free()
	await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await physics_frame

class_name MapEditor
extends Control
## 전용 맵(방 조각) 에디터. 게임 안에서 실행되는 툴 씬이다.
## - AI 초안 생성 → 사람이 칠해서 수정 → 검증(도달성) → 플레이테스트 → 승인 후 저장
## - 처음부터 사람이 직접 그리는 것도 같은 흐름
## 단축키(project.godot [input]): Ctrl+Z/Ctrl+Y 실행 취소/다시, Ctrl+S 저장, F5 플레이테스트.
## 초안 검토: PgUp/PgDn 이전·다음 초안, Ctrl+Enter 승인하고 다음, Ctrl+R 같은 조합으로 다시 뽑기.

const EDITOR_SCENE: String = "res://scenes/tools/map_editor.tscn"
const PLAYTEST_SCENE: String = "res://scenes/tools/room_playtest.tscn"
const DEFAULT_WIDTH: int = 36
const DEFAULT_HEIGHT: int = 20
const MAX_UNDO: int = 100
const VALIDATE_DELAY: float = 0.2
const ACTION_UNDO: StringName = &"editor_undo"
const ACTION_REDO: StringName = &"editor_redo"
const ACTION_SAVE: StringName = &"editor_save"
const ACTION_PLAYTEST: StringName = &"editor_playtest"
const ACTION_APPROVE_NEXT: StringName = &"editor_approve_next"
const ACTION_NEXT_DRAFT: StringName = &"editor_next_draft"
const ACTION_PREV_DRAFT: StringName = &"editor_prev_draft"
const ACTION_REROLL: StringName = &"editor_reroll"
const ERROR_COLOR: Color = Color(1.0, 0.45, 0.4)
const WARNING_COLOR: Color = Color(1.0, 0.85, 0.4)
const OK_COLOR: Color = Color(0.5, 1.0, 0.6)
const SIDES: Array[StringName] = [&"left", &"right", &"top", &"bottom"]

## 플레이테스트에서 돌아올 때 작업 상태를 복원하기 위한 값.
static var _resume: Dictionary = {}

var _template: RoomTemplate = null
var _path: String = ""
var _dirty: bool = false
var _edited_since_generation: bool = false
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _last_result: Dictionary = {}
var _syncing_ui: bool = false

var _canvas: RoomCanvas
var _room_picker: OptionButton
var _id_edit: LineEdit
var _type_option: OptionButton
var _status_option: OptionButton
var _origin_label: Label
var _width_spin: SpinBox
var _height_spin: SpinBox
var _door_checks: Dictionary = {}
var _density_slider: HSlider
var _enemy_spin: SpinBox
var _seed_spin: SpinBox
var _issues_list: ItemList
var _status_label: Label
var _hover_label: Label
var _reachable_check: CheckBox
var _validate_timer: Timer
var _confirm: ConfirmationDialog
var _pending_confirm: Callable
## 방 목록 캐시: {path, template}. 검토 큐·조합 커버리지 계산에 쓴다.
var _entries: Array[Dictionary] = []
var _drafts_only_check: CheckBox
var _review_label: Label
var _combo_label: Label


func _ready() -> void:
	_build_ui()
	_refresh_room_list()
	if not _resume.is_empty():
		_restore_snapshot(_resume)
		_dirty = _resume.get("dirty", false)
		_resume = {}
		_update_title()
		_set_status("플레이테스트에서 복귀했습니다.", OK_COLOR)
	elif not review_queue().is_empty():
		_open_path(review_queue()[0])
	elif _room_picker.item_count > 0:
		_open_path(_room_picker.get_item_metadata(0))
	else:
		_new_room()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION_UNDO):
		_apply_history(_undo, _redo, "실행 취소")
	elif event.is_action_pressed(ACTION_REDO):
		_apply_history(_redo, _undo, "다시 실행")
	elif event.is_action_pressed(ACTION_SAVE):
		_save()
	elif event.is_action_pressed(ACTION_PLAYTEST):
		_playtest()
	elif event.is_action_pressed(ACTION_APPROVE_NEXT):
		approve_and_next()
	elif event.is_action_pressed(ACTION_NEXT_DRAFT):
		go_to_draft(1)
	elif event.is_action_pressed(ACTION_PREV_DRAFT):
		go_to_draft(-1)
	elif event.is_action_pressed(ACTION_REROLL):
		reroll()
	else:
		return
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 파일 / 상태

func _new_room() -> void:
	var template: RoomTemplate = RoomTemplate.new()
	template.id = "room_new"
	template.origin = RoomTemplate.Origin.HAND
	template.status = RoomTemplate.Status.DRAFT
	var rows: PackedStringArray = RoomTemplate.make_empty_rows(DEFAULT_WIDTH, DEFAULT_HEIGHT)
	for y: int in range(DEFAULT_HEIGHT - 4, DEFAULT_HEIGHT - 1):
		rows[y] = RoomTiles.DOOR + rows[y].substr(1, DEFAULT_WIDTH - 2) + RoomTiles.DOOR
	template.set_rows(rows)
	_open_template(template, "")
	_set_status("새 방 — 직접 그리거나 'AI 초안 생성'으로 시작하세요.", OK_COLOR)


func _open_path(path: String) -> void:
	var loaded: RoomTemplate = RoomLibrary.load_template(path, true)
	if loaded == null:
		_set_status("불러오기 실패: %s" % path, ERROR_COLOR)
		return
	_open_template(loaded.make_copy(), path)
	_select_in_picker(path)
	_set_status("불러옴: %s" % path, OK_COLOR)


func _open_template(template: RoomTemplate, path: String) -> void:
	_template = template
	_path = path
	_dirty = false
	_edited_since_generation = template.origin == RoomTemplate.Origin.GENERATED_EDITED
	_undo.clear()
	_redo.clear()
	_canvas.set_rows(template.get_rows())
	_sync_ui_from_template()
	_validate_now()


func _snapshot() -> Dictionary:
	_sync_template_from_ui()
	return {
		"template": _template.make_copy(),
		"path": _path,
		"edited": _edited_since_generation,
		"dirty": _dirty,
	}


func _restore_snapshot(snap: Dictionary) -> void:
	_template = (snap["template"] as RoomTemplate).make_copy()
	_path = snap["path"]
	_edited_since_generation = snap["edited"]
	_canvas.set_rows(_template.get_rows())
	_sync_ui_from_template()
	_validate_now()


func _push_undo() -> void:
	_undo.append(_snapshot())
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()


func _apply_history(from: Array[Dictionary], to: Array[Dictionary], label: String) -> void:
	if from.is_empty():
		return
	to.append(_snapshot())
	_restore_snapshot(from.pop_back())
	_mark_dirty()
	_set_status(label, OK_COLOR)


func _mark_dirty() -> void:
	_dirty = true
	_update_title()


func _sync_template_from_ui() -> void:
	if _template == null:
		return
	_template.id = _id_edit.text.strip_edges()
	_template.room_type = _type_option.selected as RoomTemplate.RoomType
	_template.status = _status_option.selected as RoomTemplate.Status
	_template.set_rows(_canvas.rows)


func _sync_ui_from_template() -> void:
	_syncing_ui = true
	_id_edit.text = _template.id
	_type_option.select(_template.room_type)
	_status_option.select(_template.status)
	_width_spin.value = _template.get_width()
	_height_spin.value = _template.get_height()
	# 열린 방의 문 조합을 AI 초안 문 선택에 반영 → 같은 조합으로 다시 뽑기 쉽게
	var sides: Array[StringName] = _template.get_door_sides()
	if not sides.is_empty():
		for side: StringName in SIDES:
			(_door_checks[side] as CheckBox).button_pressed = sides.has(side)
	_syncing_ui = false
	_update_title()


func _update_title() -> void:
	var origin_text: String = RoomTemplate.ORIGIN_NAMES[_template.origin]
	if _template.origin == RoomTemplate.Origin.GENERATED and _edited_since_generation:
		origin_text += " → 저장 시 'AI 생성 + 사람 수정'"
	var file_text: String = _path.get_file() if not _path.is_empty() else "(저장 안 됨)"
	_origin_label.text = "%s   |   %s%s" % [origin_text, file_text, "  *" if _dirty else ""]


func _refresh_room_list(select_path: String = "") -> void:
	_entries.clear()
	for path: String in RoomLibrary.list_paths():
		var template: RoomTemplate = RoomLibrary.load_template(path, true)
		if template != null:
			_entries.append({"path": path, "template": template})
	_room_picker.clear()
	var drafts_only: bool = _drafts_only_check.button_pressed
	for entry: Dictionary in _entries:
		var template: RoomTemplate = entry["template"]
		if drafts_only and template.status != RoomTemplate.Status.DRAFT:
			continue
		var label: String = "%s   [%s · %s · %s]" % [
			template.id,
			FloorGenerator.combo_key(template.room_type, template.get_door_sides()),
			RoomTemplate.STATUS_NAMES[template.status],
			RoomTemplate.ORIGIN_NAMES[template.origin],
		]
		_room_picker.add_item(label)
		_room_picker.set_item_metadata(_room_picker.item_count - 1, entry["path"])
	_select_in_picker(select_path)
	_update_review_labels()


func _select_in_picker(path: String) -> void:
	for i: int in _room_picker.item_count:
		if _room_picker.get_item_metadata(i) == path:
			_room_picker.select(i)
			return
	_room_picker.select(-1)


func _save() -> bool:
	_sync_template_from_ui()
	if _template.id.is_empty() or _template.id != _template.id.validate_filename():
		_set_status("ID가 비었거나 파일 이름으로 쓸 수 없는 문자가 있습니다.", ERROR_COLOR)
		return false
	_validate_now()
	if _template.status == RoomTemplate.Status.APPROVED and RoomValidator.has_errors(_last_result):
		_set_status("에러가 있는 방은 '승인'으로 저장할 수 없습니다. 고치거나 '초안'으로 저장하세요.", ERROR_COLOR)
		return false
	var path: String = RoomLibrary.path_for_id(_template.id)
	if path != _path and FileAccess.file_exists(path):
		_set_status("같은 ID의 방이 이미 있습니다: %s — ID를 바꾸세요." % path.get_file(), ERROR_COLOR)
		return false
	if _template.origin == RoomTemplate.Origin.GENERATED and _edited_since_generation:
		_template.origin = RoomTemplate.Origin.GENERATED_EDITED
	var err: Error = RoomLibrary.save_template(_template.make_copy(), path)
	if err != OK:
		_set_status("저장 실패 (%s): %s" % [error_string(err), path], ERROR_COLOR)
		return false
	_path = path
	_dirty = false
	_refresh_room_list(path)
	_update_title()
	_set_status("저장함: %s" % path, OK_COLOR)
	return true


# ---------------------------------------------------------------- 초안 검토

## 검토 순서: 유형 → 문 조합 → ID. 같은 조합의 초안이 붙어 나와 비교하기 쉽다.
func review_queue() -> PackedStringArray:
	var drafts: Array[Dictionary] = []
	for entry: Dictionary in _entries:
		var template: RoomTemplate = entry["template"]
		if template.status == RoomTemplate.Status.DRAFT:
			drafts.append({
				"path": entry["path"],
				"key": "%02d %s %s" % [template.room_type, _sides_code(template.get_door_sides()), template.id],
			})
	drafts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["key"] < b["key"])
	var out: PackedStringArray = PackedStringArray()
	for draft: Dictionary in drafts:
		out.append(draft["path"])
	return out


## 이 유형·문 조합 자리를 채울 수 있는 승인된 방 수 (층 생성기와 같은 규칙: 문이 더 많아도 됨). 현재 방은 제외.
func coverage_of(room_type: int, sides: Array[StringName]) -> int:
	var approved: Array[RoomTemplate] = []
	for entry: Dictionary in _entries:
		var template: RoomTemplate = entry["template"]
		if template.status == RoomTemplate.Status.APPROVED and entry["path"] != _path:
			approved.append(template)
	return RoomLibrary.filter(approved, room_type, sides).size()


func go_to_draft(step: int) -> void:
	var queue: PackedStringArray = review_queue()
	if queue.is_empty():
		_set_status("검토할 초안이 없습니다.", OK_COLOR)
		return
	var index: int = queue.find(_path)
	var target: String
	if index < 0:
		target = queue[0] if step > 0 else queue[queue.size() - 1]
	else:
		target = queue[posmod(index + step, queue.size())]
	if target == _path:
		_set_status("남은 초안이 이것 하나입니다.", OK_COLOR)
		return
	_ask("저장하지 않은 변경을 버리고 다른 초안을 열까요?", _open_path.bind(target))


## 현재 방을 '승인'으로 저장하고 다음 초안을 연다. 검증 에러가 있으면 저장하지 않고 머문다.
func approve_and_next() -> void:
	var queue: PackedStringArray = review_queue()
	var next_path: String = ""
	var index: int = queue.find(_path)
	if index >= 0:
		queue.remove_at(index)
		if not queue.is_empty():
			next_path = queue[index % queue.size()]
	elif not queue.is_empty():
		next_path = queue[0]
	var previous_status: int = _status_option.selected
	_status_option.select(RoomTemplate.Status.APPROVED)
	if not _save():
		_status_option.select(previous_status)
		_sync_template_from_ui()
		return
	var approved_id: String = _template.id
	if next_path.is_empty():
		_set_status("'%s' 승인 — 모든 초안을 검토했습니다." % approved_id, OK_COLOR)
		return
	_open_path(next_path)
	_set_status("'%s' 승인 → 다음 초안: %s" % [approved_id, _template.id], OK_COLOR)


## 같은 크기·유형·문 조합으로 새 시드를 뽑아 격자를 바꾼다. ID와 파일은 유지(저장하면 덮어씀). Ctrl+Z로 되돌릴 수 있다.
func reroll() -> void:
	var sides: Array[StringName] = _current_sides()
	if sides.is_empty():
		_set_status("문이 없는 방은 다시 뽑을 수 없습니다.", ERROR_COLOR)
		return
	_push_undo()
	var seed_value: int = randi_range(1, 999999)
	var generated: RoomTemplate = RoomDraftGenerator.generate({
		"width": _canvas.rows[0].length(),
		"height": _canvas.rows.size(),
		"doors": sides,
		"platform_density": _density_slider.value,
		"enemy_count": int(_enemy_spin.value),
		"room_type": _type_option.selected,
		"seed": seed_value,
		"id_prefix": _type_prefix(),
	})
	generated.id = _id_edit.text.strip_edges()
	_template = generated
	_edited_since_generation = false
	_canvas.set_rows(generated.get_rows())
	_sync_ui_from_template()
	_mark_dirty()
	_validate_now()
	var failed: bool = RoomValidator.has_errors(_last_result)
	_set_status("다시 뽑음 (시드 %d)%s — 저장하면 이 파일을 덮어씁니다. Ctrl+Z로 되돌리기." % [
		generated.generator_seed, "  ※ 검증 실패" if failed else ""],
		WARNING_COLOR if failed else OK_COLOR)


## 초안 파일을 휴지통으로 옮긴다 (승인된 방은 지울 수 없음).
func _delete_draft() -> void:
	if _path.is_empty() or not FileAccess.file_exists(_path):
		_set_status("저장되지 않은 방입니다 — 지울 파일이 없습니다.", WARNING_COLOR)
		return
	var on_disk: RoomTemplate = RoomLibrary.load_template(_path, true)
	if on_disk == null or on_disk.status != RoomTemplate.Status.DRAFT:
		_set_status("승인된 방은 여기서 지울 수 없습니다. 먼저 '초안'으로 저장하세요.", ERROR_COLOR)
		return
	_ask("초안 '%s'을(를) 휴지통으로 옮길까요?" % on_disk.id, _trash_current, true)


func _trash_current() -> void:
	var queue: PackedStringArray = review_queue()
	var index: int = queue.find(_path)
	var next_path: String = ""
	if index >= 0:
		queue.remove_at(index)
		if not queue.is_empty():
			next_path = queue[index % queue.size()]
	var removed: String = _path
	var err: Error = OS.move_to_trash(ProjectSettings.globalize_path(removed))
	if err != OK:
		_set_status("휴지통으로 옮기지 못했습니다 (%s): %s" % [error_string(err), removed], ERROR_COLOR)
		return
	_dirty = false
	_refresh_room_list()
	if next_path.is_empty():
		_new_room()
	else:
		_open_path(next_path)
	_set_status("휴지통으로 옮김: %s" % removed.get_file(), OK_COLOR)


func _current_sides() -> Array[StringName]:
	var sides: Array[StringName] = []
	for door: Dictionary in RoomTemplate.find_doors(_canvas.rows):
		if not sides.has(door["side"]):
			sides.append(door["side"])
	return sides


func _sides_code(sides: Array[StringName]) -> String:
	var code: String = ""
	for side: StringName in SIDES:
		code += String(side).substr(0, 1).to_upper() if sides.has(side) else "-"
	return code


func _update_review_labels() -> void:
	if _review_label == null:
		return
	var queue: PackedStringArray = review_queue()
	var approved: int = 0
	for entry: Dictionary in _entries:
		if (entry["template"] as RoomTemplate).status == RoomTemplate.Status.APPROVED:
			approved += 1
	var index: int = queue.find(_path)
	var position_text: String = ("  ·  현재 %d번째" % (index + 1)) if index >= 0 else ""
	_review_label.text = "검토 대기 초안 %d개  ·  승인된 방 %d개%s" % [queue.size(), approved, position_text]
	if _template == null or _canvas == null or _canvas.rows.is_empty():
		_combo_label.text = ""
		return
	var sides: Array[StringName] = _current_sides()
	var covered: int = coverage_of(_type_option.selected, sides)
	_combo_label.text = "조합 %s  ·  이 자리를 채울 다른 승인 방 %d개%s" % [
		FloorGenerator.combo_key(_type_option.selected, sides), covered,
		"  (아직 없음 — 우선 승인 대상)" if covered == 0 else ""]
	_combo_label.add_theme_color_override(&"font_color", WARNING_COLOR if covered == 0 else OK_COLOR)


func _playtest() -> void:
	_validate_now()
	if RoomValidator.has_errors(_last_result):
		_set_status("에러가 있으면 플레이테스트 결과가 부정확할 수 있습니다 (그래도 실행).", WARNING_COLOR)
	_resume = _snapshot()
	RoomPlaytest.pending_template = (_resume["template"] as RoomTemplate).make_copy()
	RoomPlaytest.return_scene = EDITOR_SCENE
	get_tree().change_scene_to_file(PLAYTEST_SCENE)


# ---------------------------------------------------------------- 생성 / 편집

func _generate() -> void:
	var doors: Array[StringName] = []
	for side: StringName in SIDES:
		if (_door_checks[side] as CheckBox).button_pressed:
			doors.append(side)
	if doors.is_empty():
		_set_status("문을 최소 1개 선택하세요.", ERROR_COLOR)
		return
	_push_undo()
	var seed_value: int = int(_seed_spin.value)
	var generated: RoomTemplate = RoomDraftGenerator.generate({
		"width": int(_width_spin.value),
		"height": int(_height_spin.value),
		"doors": doors,
		"platform_density": _density_slider.value,
		"enemy_count": int(_enemy_spin.value),
		"room_type": _type_option.selected,
		"seed": seed_value,
		"id_prefix": _type_prefix(),
	})
	_template = generated
	_path = ""
	_edited_since_generation = false
	_canvas.set_rows(generated.get_rows())
	_sync_ui_from_template()
	_mark_dirty()
	_validate_now()
	_seed_spin.value = seed_value + 1
	var failed: bool = RoomValidator.has_errors(_last_result)
	_set_status(("AI 초안 생성 (시드 %d)%s — 마음에 들 때까지 다시 누르거나 직접 고치세요." % [
		generated.generator_seed, "  ※ 검증 실패: 수동 수정 필요" if failed else ""]),
		WARNING_COLOR if failed else OK_COLOR)


func _type_prefix() -> String:
	const PREFIXES: PackedStringArray = ["combat", "treasure", "shop", "rest", "event", "boss", "start"]
	return "draft_" + PREFIXES[_type_option.selected]


func _resize() -> void:
	var nw: int = int(_width_spin.value)
	var nh: int = int(_height_spin.value)
	var old: PackedStringArray = _canvas.rows
	var ow: int = old[0].length()
	var oh: int = old.size()
	if nw == ow and nh == oh:
		return
	_push_undo()
	var rows: PackedStringArray = RoomTemplate.make_empty_rows(nw, nh)
	# 왼쪽-아래 기준으로 내용 유지 (바닥이 아래에 붙어 있도록)
	for y: int in oh:
		var ny: int = _map_axis(y, oh, nh, true)
		if ny < 0:
			continue
		for x: int in ow:
			var nx: int = _map_axis(x, ow, nw, false)
			if nx < 0:
				continue
			var row: String = rows[ny]
			rows[ny] = row.substr(0, nx) + old[y][x] + row.substr(nx + 1)
	_canvas.set_rows(rows)
	_on_grid_changed()


## 가장자리는 가장자리로, 안쪽은 기준(앞/뒤)에 맞춰 옮긴다. 범위를 벗어나면 -1.
func _map_axis(v: int, old_n: int, new_n: int, anchor_end: bool) -> int:
	var is_old_border: bool = v == 0 or v == old_n - 1
	if v == 0:
		return 0
	if v == old_n - 1:
		return new_n - 1
	var mapped: int = v + (new_n - old_n if anchor_end else 0)
	if is_old_border or mapped <= 0 or mapped >= new_n - 1:
		return -1
	return mapped


func _on_stroke_started() -> void:
	_push_undo()


func _on_grid_changed() -> void:
	if _template != null and _template.origin == RoomTemplate.Origin.GENERATED:
		_edited_since_generation = true
	_mark_dirty()
	_validate_timer.start(VALIDATE_DELAY)


func _on_meta_changed(_value: Variant = null) -> void:
	if _syncing_ui:
		return
	_sync_template_from_ui()
	_mark_dirty()
	_validate_timer.start(VALIDATE_DELAY)


func _validate_now() -> void:
	_validate_timer.stop()
	_last_result = RoomValidator.validate_rows(_canvas.rows, _type_option.selected)
	_canvas.reachable = _last_result["reachable"]
	_canvas.highlight_cells = []
	_issues_list.clear()
	var errors: int = 0
	var warnings: int = 0
	for issue: Dictionary in _last_result["issues"]:
		var is_error: bool = issue["severity"] == RoomValidator.SEVERITY_ERROR
		if is_error:
			errors += 1
		else:
			warnings += 1
		var index: int = _issues_list.add_item(("[에러] " if is_error else "[경고] ") + issue["message"])
		_issues_list.set_item_custom_fg_color(index, ERROR_COLOR if is_error else WARNING_COLOR)
		_issues_list.set_item_metadata(index, issue["cells"])
	if errors == 0 and warnings == 0:
		var index_ok: int = _issues_list.add_item("문제 없음 — 모든 문이 서로 연결되고 적·보상에 닿을 수 있습니다.")
		_issues_list.set_item_custom_fg_color(index_ok, OK_COLOR)
	_canvas.queue_redraw()
	_update_review_labels()


func _on_issue_selected(index: int) -> void:
	var cells: Variant = _issues_list.get_item_metadata(index)
	_canvas.highlight_cells.clear()
	if cells is Array:
		_canvas.highlight_cells.assign(cells)
	_canvas.queue_redraw()


func _set_status(text: String, color: Color) -> void:
	_status_label.text = text
	_status_label.add_theme_color_override(&"font_color", color)


func _ask(text: String, on_ok: Callable, always: bool = false) -> void:
	if not _dirty and not always:
		on_ok.call()
		return
	_pending_confirm = on_ok
	_confirm.dialog_text = text
	_confirm.popup_centered()


func _on_confirmed() -> void:
	if _pending_confirm.is_valid():
		_pending_confirm.call()
	_pending_confirm = Callable()


# ---------------------------------------------------------------- UI 구성

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background: ColorRect = ColorRect.new()
	background.color = Color(0.12, 0.13, 0.17)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	add_child(margin)
	var root: VBoxContainer = VBoxContainer.new()
	margin.add_child(root)

	# 1행: 파일
	var bar1: HBoxContainer = HBoxContainer.new()
	root.add_child(bar1)
	bar1.add_child(_label("방"))
	_room_picker = OptionButton.new()
	_room_picker.custom_minimum_size.x = 420
	_room_picker.tooltip_text = "resources/rooms/ 의 방 목록"
	_room_picker.item_selected.connect(func(index: int) -> void:
		var path: String = _room_picker.get_item_metadata(index)
		_ask("저장하지 않은 변경을 버리고 다른 방을 열까요?", _open_path.bind(path)))
	bar1.add_child(_room_picker)
	bar1.add_child(_button("새 방", func() -> void: _ask("저장하지 않은 변경을 버리고 새 방을 만들까요?", _new_room)))
	bar1.add_child(_button("목록 새로고침", func() -> void: _refresh_room_list(_path)))
	bar1.add_child(VSeparator.new())
	bar1.add_child(_label("ID"))
	_id_edit = LineEdit.new()
	_id_edit.custom_minimum_size.x = 200
	_id_edit.tooltip_text = "파일 이름이 됩니다. ID를 바꿔 저장하면 사본으로 저장됩니다."
	_id_edit.text_changed.connect(func(_t: String) -> void:
		if not _syncing_ui:
			_mark_dirty())
	bar1.add_child(_id_edit)
	_type_option = _option(RoomTemplate.TYPE_NAMES, "방 유형")
	_type_option.item_selected.connect(_on_meta_changed)
	bar1.add_child(_type_option)
	_status_option = _option(RoomTemplate.STATUS_NAMES, "초안은 게임에 나오지 않습니다. 검토 후 '승인'으로 바꾸세요.")
	_status_option.item_selected.connect(_on_meta_changed)
	bar1.add_child(_status_option)
	bar1.add_child(_button("저장 (Ctrl+S)", _save))
	bar1.add_child(_button("플레이테스트 (F5)", _playtest))
	_origin_label = _label("")
	_origin_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_origin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bar1.add_child(_origin_label)

	# 2행: 크기 / AI 초안
	var bar2: HBoxContainer = HBoxContainer.new()
	root.add_child(bar2)
	bar2.add_child(_label("크기"))
	_width_spin = _spin(RoomValidator.MIN_WIDTH, 120, DEFAULT_WIDTH)
	bar2.add_child(_width_spin)
	bar2.add_child(_label("×"))
	_height_spin = _spin(RoomValidator.MIN_HEIGHT, 80, DEFAULT_HEIGHT)
	bar2.add_child(_height_spin)
	bar2.add_child(_button("크기 적용", _resize))
	bar2.add_child(VSeparator.new())
	bar2.add_child(_label("AI 초안 — 문"))
	for side: StringName in SIDES:
		var check: CheckBox = CheckBox.new()
		check.text = RoomTemplate.SIDE_NAMES[side]
		check.button_pressed = side == RoomTemplate.SIDE_LEFT or side == RoomTemplate.SIDE_RIGHT
		_door_checks[side] = check
		bar2.add_child(check)
	bar2.add_child(_label("발판 밀도"))
	_density_slider = HSlider.new()
	_density_slider.min_value = 0.0
	_density_slider.max_value = 1.0
	_density_slider.step = 0.05
	_density_slider.value = 0.55
	_density_slider.custom_minimum_size.x = 110
	_density_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar2.add_child(_density_slider)
	bar2.add_child(_label("적"))
	_enemy_spin = _spin(0, 12, 3)
	bar2.add_child(_enemy_spin)
	bar2.add_child(_label("시드"))
	_seed_spin = _spin(0, 999999, randi_range(1, 99999))
	bar2.add_child(_seed_spin)
	bar2.add_child(_button("무작위 시드", func() -> void: _seed_spin.value = randi_range(1, 999999)))
	bar2.add_child(_button("AI 초안 생성", _generate))

	# 3행: 초안 검토
	var bar3: HBoxContainer = HBoxContainer.new()
	root.add_child(bar3)
	bar3.add_child(_label("초안 검토"))
	bar3.add_child(_button("◀ 이전 (PgUp)", go_to_draft.bind(-1)))
	bar3.add_child(_button("다음 ▶ (PgDn)", go_to_draft.bind(1)))
	var approve_button: Button = _button("승인하고 다음 (Ctrl+Enter)", approve_and_next)
	approve_button.add_theme_color_override(&"font_color", OK_COLOR)
	approve_button.tooltip_text = "상태를 '승인'으로 저장하고 다음 초안을 엽니다. 검증 에러가 있으면 저장하지 않습니다."
	bar3.add_child(approve_button)
	var reroll_button: Button = _button("다시 뽑기 (Ctrl+R)", reroll)
	reroll_button.tooltip_text = "같은 크기·유형·문 조합으로 새 시드를 뽑습니다. 파일 이름은 유지되고, Ctrl+Z로 되돌릴 수 있습니다."
	bar3.add_child(reroll_button)
	var delete_button: Button = _button("초안 삭제", _delete_draft)
	delete_button.tooltip_text = "초안 파일을 휴지통으로 옮깁니다 (승인된 방은 불가)."
	bar3.add_child(delete_button)
	_drafts_only_check = CheckBox.new()
	_drafts_only_check.text = "목록에 초안만"
	_drafts_only_check.toggled.connect(func(_on: bool) -> void: _refresh_room_list(_path))
	bar3.add_child(_drafts_only_check)
	bar3.add_child(VSeparator.new())
	_review_label = _label("")
	bar3.add_child(_review_label)
	bar3.add_child(VSeparator.new())
	_combo_label = _label("")
	_combo_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar3.add_child(_combo_label)

	# 본문: 팔레트 | 캔버스
	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var palette: VBoxContainer = VBoxContainer.new()
	palette.custom_minimum_size.x = 190
	body.add_child(palette)
	palette.add_child(_label("브러시 (좌클릭 칠하기 / 우클릭 지우기 / Shift+드래그 사각형)", true))
	var group: ButtonGroup = ButtonGroup.new()
	for entry: Dictionary in RoomTiles.PALETTE:
		var brush_button: Button = Button.new()
		brush_button.toggle_mode = true
		brush_button.button_group = group
		brush_button.text = "%s   %s" % [entry["char"], entry["name"]]
		brush_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		brush_button.add_theme_color_override(&"font_color", (entry["color"] as Color).lightened(0.35))
		brush_button.button_pressed = entry["char"] == RoomTiles.SOLID
		brush_button.pressed.connect(func() -> void: _canvas.brush = entry["char"])
		palette.add_child(brush_button)
	_reachable_check = CheckBox.new()
	_reachable_check.text = "도달 가능 위치 표시"
	_reachable_check.button_pressed = true
	_reachable_check.toggled.connect(func(on: bool) -> void:
		_canvas.show_reachable = on
		_canvas.queue_redraw())
	palette.add_child(_reachable_check)
	palette.add_child(_label("초록 점 = 플레이어가 설 수 있고 닿을 수 있는 칸.\n문은 가장자리 3칸 이상.\n'?'와 'e'는 판마다 50% 확률로 바뀝니다.", true))
	_hover_label = _label("")
	palette.add_child(_hover_label)

	_canvas = RoomCanvas.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.stroke_started.connect(_on_stroke_started)
	_canvas.grid_changed.connect(_on_grid_changed)
	_canvas.cell_hovered.connect(func(cell: Vector2i) -> void:
		_hover_label.text = "" if cell.x < 0 else "칸 (%d, %d)  %s" % [cell.x, cell.y, RoomTiles.name_of(_canvas.rows[cell.y][cell.x])])
	body.add_child(_canvas)

	# 하단: 검증 결과 / 상태
	_issues_list = ItemList.new()
	_issues_list.custom_minimum_size.y = 96
	_issues_list.tooltip_text = "항목을 클릭하면 해당 칸이 빨갛게 표시됩니다."
	_issues_list.item_selected.connect(_on_issue_selected)
	root.add_child(_issues_list)
	_status_label = _label("")
	root.add_child(_status_label)

	_validate_timer = Timer.new()
	_validate_timer.one_shot = true
	_validate_timer.timeout.connect(_validate_now)
	add_child(_validate_timer)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "확인"
	_confirm.confirmed.connect(_on_confirmed)
	add_child(_confirm)


func _label(text: String, wrap: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = text
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 180
	return label


func _button(text: String, on_pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.pressed.connect(on_pressed)
	return button


func _option(items: PackedStringArray, tooltip: String) -> OptionButton:
	var option: OptionButton = OptionButton.new()
	for item: String in items:
		option.add_item(item)
	option.tooltip_text = tooltip
	return option


func _spin(min_value: int, max_value: int, value: int) -> SpinBox:
	var spin: SpinBox = SpinBox.new()
	spin.min_value = min_value
	spin.max_value = max_value
	spin.value = value
	spin.rounded = true
	return spin

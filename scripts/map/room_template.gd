class_name RoomTemplate
extends Resource
## 방 조각(Room Template) — 맵 파이프라인의 단일 데이터 포맷.
## AI 초안 생성기, 맵 에디터(사람), 런타임 빌더가 모두 이 리소스를 읽고 쓴다.
## grid는 한 칸 = 한 글자(RoomTiles 범례)인 여러 줄 문자열이라 .tres에서도 그대로 읽힌다.

enum RoomType { COMBAT, TREASURE, SHOP, REST, EVENT, BOSS, START }
## 누가 만들었는가: 사람 / AI 생성 / AI 생성 후 사람이 수정.
enum Origin { HAND, GENERATED, GENERATED_EDITED }
## DRAFT는 런타임 풀에 들어가지 않는다. 사람이 검토 후 APPROVED로 바꿔야 게임에 등장.
enum Status { DRAFT, APPROVED }

const TILE_SIZE: int = 32
const ROOMS_DIR: String = "res://resources/rooms/"
const SIDE_LEFT: StringName = &"left"
const SIDE_RIGHT: StringName = &"right"
const SIDE_TOP: StringName = &"top"
const SIDE_BOTTOM: StringName = &"bottom"

const TYPE_NAMES: PackedStringArray = ["전투", "보물", "상점", "휴식", "이벤트", "보스", "시작"]
const ORIGIN_NAMES: PackedStringArray = ["사람 제작", "AI 생성", "AI 생성 + 사람 수정"]
const STATUS_NAMES: PackedStringArray = ["초안", "승인"]
const SIDE_NAMES: Dictionary = {&"left": "왼쪽", &"right": "오른쪽", &"top": "위쪽", &"bottom": "아래쪽"}

@export var id: String = ""
@export var room_type: RoomType = RoomType.COMBAT
@export var origin: Origin = Origin.HAND
@export var status: Status = Status.DRAFT
@export var biome: StringName = &"ruins"
## 같은 조건의 방들 사이에서 뽑힐 상대 확률.
@export var weight: float = 1.0
@export var tags: PackedStringArray = PackedStringArray()
## AI 초안일 때 재현용 시드 (사람 제작이면 0).
@export var generator_seed: int = 0
@export_multiline var notes: String = ""
@export_multiline var grid: String = ""


func get_rows() -> PackedStringArray:
	var rows: PackedStringArray = PackedStringArray()
	for line: String in grid.split("\n", false):
		var row: String = line.strip_edges()
		if not row.is_empty():
			rows.append(row)
	return rows


func set_rows(rows: PackedStringArray) -> void:
	grid = "\n".join(rows)


func get_width() -> int:
	var rows: PackedStringArray = get_rows()
	return 0 if rows.is_empty() else rows[0].length()


func get_height() -> int:
	return get_rows().size()


func get_size_px() -> Vector2:
	return Vector2(get_width() * TILE_SIZE, get_height() * TILE_SIZE)


func get_door_sides() -> Array[StringName]:
	var sides: Array[StringName] = []
	for door: Dictionary in find_doors(get_rows()):
		if not sides.has(door["side"]):
			sides.append(door["side"])
	return sides


func make_copy() -> RoomTemplate:
	var copy: RoomTemplate = duplicate(true) as RoomTemplate
	return copy


## 가장자리의 'D' 칸을 연속 구간 단위로 묶어 문 목록을 만든다.
## 반환: [{side: StringName, cells: Array[Vector2i]}]
static func find_doors(rows: PackedStringArray) -> Array[Dictionary]:
	var doors: Array[Dictionary] = []
	if rows.is_empty():
		return doors
	var w: int = rows[0].length()
	var h: int = rows.size()
	var edges: Array = [
		[SIDE_LEFT, _edge_cells(Vector2i(0, 1), Vector2i(0, 1), h - 2)],
		[SIDE_RIGHT, _edge_cells(Vector2i(w - 1, 1), Vector2i(0, 1), h - 2)],
		[SIDE_TOP, _edge_cells(Vector2i(1, 0), Vector2i(1, 0), w - 2)],
		[SIDE_BOTTOM, _edge_cells(Vector2i(1, h - 1), Vector2i(1, 0), w - 2)],
	]
	for edge: Array in edges:
		var side: StringName = edge[0]
		var current: Array[Vector2i] = []
		for cell: Vector2i in edge[1]:
			var is_door: bool = cell.y < h and cell.x < rows[cell.y].length() \
				and rows[cell.y][cell.x] == RoomTiles.DOOR
			if is_door:
				current.append(cell)
			elif not current.is_empty():
				doors.append({"side": side, "cells": current})
				current = []
		if not current.is_empty():
			doors.append({"side": side, "cells": current})
	return doors


static func find_chars(rows: PackedStringArray, chars: String) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for y: int in rows.size():
		var row: String = rows[y]
		for x: int in row.length():
			if chars.contains(row[x]):
				found.append(Vector2i(x, y))
	return found


static func make_empty_rows(w: int, h: int) -> PackedStringArray:
	var rows: PackedStringArray = PackedStringArray()
	for y: int in h:
		if y == 0 or y == h - 1:
			rows.append(RoomTiles.SOLID.repeat(w))
		else:
			rows.append(RoomTiles.SOLID + RoomTiles.EMPTY.repeat(w - 2) + RoomTiles.SOLID)
	return rows


static func _edge_cells(start: Vector2i, step: Vector2i, count: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for i: int in maxi(count, 0):
		cells.append(start + step * i)
	return cells

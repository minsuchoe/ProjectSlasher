class_name ItemStash
extends RefCounted
## 마을 보관함 (하이브리드 영구 보관, docs/loot_system.md 5장).
## 런 종료 시 일부 장비만 반출해 보관하고, 다음 런 시작 시 일부를 반입한다.

const DEFAULT_PATH: String = "user://stash.json"
const SAVE_VERSION: int = 1
const CAPACITY: int = 20
const CARRY_OUT_ON_DEATH: int = 1
const CARRY_OUT_ON_CLEAR: int = 2
const CARRY_IN_PER_RUN: int = 1

var items: Array[ItemInstance] = []


static func get_carry_out_limit(run_cleared: bool) -> int:
	return CARRY_OUT_ON_CLEAR if run_cleared else CARRY_OUT_ON_DEATH


func is_full() -> bool:
	return items.size() >= CAPACITY


func add(item: ItemInstance) -> bool:
	if item == null or is_full() or item in items:
		return false
	items.append(item)
	return true


func remove(item: ItemInstance) -> bool:
	var index: int = items.find(item)
	if index < 0:
		return false
	items.remove_at(index)
	return true


func save_to_file(path: String = DEFAULT_PATH) -> Error:
	var item_list: Array[Dictionary] = []
	for item: ItemInstance in items:
		item_list.append(item.to_dict())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"v": SAVE_VERSION, "items": item_list}, "\t"))
	file.close()
	return OK


## 파일이 없으면 빈 보관함으로 OK. 테이블에서 사라진 아이템은 버린다.
func load_from_file(table: LootTable, path: String = DEFAULT_PATH) -> Error:
	items.clear()
	if not FileAccess.file_exists(path):
		return OK
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return ERR_PARSE_ERROR
	var item_list: Array = (parsed as Dictionary).get("items", []) as Array
	for entry: Variant in item_list:
		if entry is Dictionary and items.size() < CAPACITY:
			var item: ItemInstance = ItemInstance.from_dict(entry as Dictionary, table)
			if item != null:
				items.append(item)
	return OK

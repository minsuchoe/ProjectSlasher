class_name RunBagComponent
extends Node
## 런 가방: 장착하지 않은 장비를 런 동안 들고 다닌다 (docs/loot_system.md 5장).
## 런이 끝나면 비워지며, 보관함 반출 후보가 된다.

signal bag_changed()

const DEFAULT_CAPACITY: int = 8

@export var capacity: int = DEFAULT_CAPACITY

var _items: Array[ItemInstance] = []


func get_items() -> Array[ItemInstance]:
	return _items


func get_item(index: int) -> ItemInstance:
	if index < 0 or index >= _items.size():
		return null
	return _items[index]


func get_count() -> int:
	return _items.size()


func has_room() -> bool:
	return _items.size() < capacity


func has(item: ItemInstance) -> bool:
	return _items.has(item)


func add(item: ItemInstance) -> bool:
	if item == null or not has_room() or _items.has(item):
		return false
	_items.append(item)
	bag_changed.emit()
	return true


func remove_at(index: int) -> ItemInstance:
	var item: ItemInstance = get_item(index)
	if item == null:
		return null
	_items.remove_at(index)
	bag_changed.emit()
	return item


func remove(item: ItemInstance) -> bool:
	var index: int = _items.find(item)
	if index < 0:
		return false
	remove_at(index)
	return true


## index 자리의 아이템을 꺼내고 그 자리에 replacement를 넣는다 (null이면 그냥 꺼냄).
func replace_at(index: int, replacement: ItemInstance) -> ItemInstance:
	var item: ItemInstance = get_item(index)
	if item == null:
		return null
	if replacement == null:
		_items.remove_at(index)
	else:
		_items[index] = replacement
	bag_changed.emit()
	return item


func clear() -> void:
	if _items.is_empty():
		return
	_items.clear()
	bag_changed.emit()

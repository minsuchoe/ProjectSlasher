class_name StatBlock
extends Resource
## 기본 스탯 + 수정자 리스트로 최종 스탯을 계산한다. 장비·유물·버프가 모두 같은 방식으로 붙는다.
## .tres로 공유될 수 있으므로 캐릭터마다 duplicate()해서 사용한다.

signal stats_changed()

@export var base_values: Dictionary = {}

var _modifiers: Array[StatModifier] = []
var _cache: Dictionary = {}


func _init() -> void:
	base_values = StatIds.DEFAULT_BASE.duplicate()


func get_base(stat: String) -> float:
	return float(base_values.get(stat, 0.0))


func set_base(stat: String, value: float) -> void:
	base_values[stat] = value
	_invalidate()


func get_stat(stat: String) -> float:
	if _cache.has(stat):
		return float(_cache[stat])

	var flat_sum: float = 0.0
	var percent_sum: float = 0.0
	for mod: StatModifier in _modifiers:
		if mod.stat != stat:
			continue
		if mod.type == StatModifier.Type.FLAT:
			flat_sum += mod.value
		else:
			percent_sum += mod.value

	var result: float = (get_base(stat) + flat_sum) * maxf(0.0, 1.0 + percent_sum)
	_cache[stat] = result
	return result


func get_stat_int(stat: String) -> int:
	return roundi(get_stat(stat))


func add_modifier(mod: StatModifier) -> void:
	_modifiers.append(mod)
	_invalidate()


func add_modifiers(mods: Array[StatModifier]) -> void:
	if mods.is_empty():
		return
	_modifiers.append_array(mods)
	_invalidate()


## source가 추가한 수정자를 모두 제거하고 제거한 개수를 반환한다.
func remove_modifiers_from_source(source: Object) -> int:
	var kept: Array[StatModifier] = []
	for mod: StatModifier in _modifiers:
		if mod.source != source:
			kept.append(mod)
	var removed: int = _modifiers.size() - kept.size()
	_modifiers = kept
	if removed > 0:
		_invalidate()
	return removed


func get_modifier_count() -> int:
	return _modifiers.size()


func _invalidate() -> void:
	_cache.clear()
	stats_changed.emit()

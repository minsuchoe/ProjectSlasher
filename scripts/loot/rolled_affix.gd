class_name RolledAffix
extends RefCounted
## 아이템에 실제로 굴려진 옵션 1개.

var affix: AffixData = null
var tier_index: int = 0
var value: float = 0.0


func _init(p_affix: AffixData = null, p_tier_index: int = 0, p_value: float = 0.0) -> void:
	affix = p_affix
	tier_index = p_tier_index
	value = p_value


func get_text() -> String:
	return affix.format_value(value)


func get_roll_quality() -> float:
	return affix.get_roll_quality(tier_index, value)

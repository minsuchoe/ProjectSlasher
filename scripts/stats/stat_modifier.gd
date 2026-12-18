class_name StatModifier
extends RefCounted
## 스탯 수정자. 최종값 = (기본값 + FLAT 합) × (1 + PERCENT 합).
## source로 출처(장비·유물·버프)를 기록해 한 번에 제거할 수 있다.

enum Type { FLAT, PERCENT }

var stat: String = ""
var type: Type = Type.FLAT
var value: float = 0.0
var source: Object = null


func _init(p_stat: String = "", p_type: Type = Type.FLAT, p_value: float = 0.0, p_source: Object = null) -> void:
	stat = p_stat
	type = p_type
	value = p_value
	source = p_source

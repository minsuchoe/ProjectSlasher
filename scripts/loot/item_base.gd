class_name ItemBase
extends Resource
## 아이템 기반 종류(한손검, 반지 등). 고정(implicit) 스탯을 가지며 무작위 옵션은 ItemInstance가 가진다.

enum Slot { WEAPON, OFFHAND, TRINKET }

const SLOT_NAMES: Array[String] = ["무기", "보조 장비", "장신구"]

@export var id: String = ""
@export var item_name: String = ""
@export var slot: Slot = Slot.WEAPON
## 무기 동작 종류 (sword / greatsword / dagger / spear). 무기가 아니면 비워 둔다.
@export var weapon_type: String = ""
@export var min_item_level: int = 1
@export var drop_weight: int = 100
## 고정 스탯 (스탯 ID → FLAT 값). 아이템 레벨 1 기준.
@export var implicit_flat: Dictionary = {}
## 아이템 레벨 1당 고정 스탯 증가율 (0.06 = 레벨당 +6%).
@export var implicit_scaling_per_level: float = 0.0


func get_implicit_value(stat: String, item_level: int) -> float:
	var base_value: float = float(implicit_flat.get(stat, 0.0))
	var scale: float = 1.0 + implicit_scaling_per_level * float(maxi(item_level - 1, 0))
	return snappedf(base_value * scale, 0.01)

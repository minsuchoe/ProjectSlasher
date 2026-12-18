class_name Rarity
extends RefCounted
## 아이템 등급 정의 (docs/loot_system.md 2장).

enum Tier { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }

const NAMES: Array[String] = ["일반", "고급", "희귀", "영웅", "전설"]
const COLORS: Array[Color] = [
	Color(0.85, 0.85, 0.85),
	Color(0.35, 0.85, 0.35),
	Color(0.3, 0.55, 1.0),
	Color(0.7, 0.35, 0.95),
	Color(1.0, 0.55, 0.1),
]
## 기본 드롭 가중치 (합 1000 = 각 0.1% 단위).
const BASE_WEIGHTS: Array[float] = [600.0, 250.0, 110.0, 35.0, 5.0]
const AFFIX_COUNT_MIN: Array[int] = [0, 1, 2, 3, 4]
const AFFIX_COUNT_MAX: Array[int] = [0, 1, 3, 4, 4]


## 아이템 발견(magic_find)은 등급 인덱스에 비례해 가중치를 키운다: weight × (1 + mf × tier).
static func get_weights(magic_find: float, min_tier: int = Tier.COMMON) -> Array[float]:
	var weights: Array[float] = []
	for tier: int in range(BASE_WEIGHTS.size()):
		if tier < min_tier:
			weights.append(0.0)
		else:
			weights.append(BASE_WEIGHTS[tier] * (1.0 + maxf(0.0, magic_find) * float(tier)))
	return weights


static func get_tier_name(tier: int) -> String:
	return NAMES[clampi(tier, 0, NAMES.size() - 1)]


static func get_color(tier: int) -> Color:
	return COLORS[clampi(tier, 0, COLORS.size() - 1)]

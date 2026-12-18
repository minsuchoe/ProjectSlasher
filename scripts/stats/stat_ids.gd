class_name StatIds
extends RefCounted
## 스탯 ID·기본값·표시 이름. 모든 스탯 키는 String으로 통일한다 (기획서 5장).

const MAX_HP: String = "max_hp"
const MAX_MP: String = "max_mp"
const ATTACK_POWER: String = "attack_power"
const ATTACK_SPEED: String = "attack_speed"
const CRIT_CHANCE: String = "crit_chance"
const CRIT_DAMAGE: String = "crit_damage"
const DEFENSE: String = "defense"
const MOVE_SPEED: String = "move_speed"
const DASH_CHARGES: String = "dash_charges"
const ELEMENT_POWER: String = "element_power"
const FIRE_DAMAGE: String = "fire_damage"
const COLD_DAMAGE: String = "cold_damage"
const LIGHTNING_DAMAGE: String = "lightning_damage"
const SHADOW_DAMAGE: String = "shadow_damage"
const MP_ON_HIT: String = "mp_on_hit"
const MAGIC_FIND: String = "magic_find"
const GOLD_FIND: String = "gold_find"

const DEFAULT_BASE: Dictionary = {
	MAX_HP: 100.0,
	MAX_MP: 50.0,
	ATTACK_POWER: 0.0,
	ATTACK_SPEED: 1.0,
	CRIT_CHANCE: 0.05,
	CRIT_DAMAGE: 1.5,
	DEFENSE: 0.0,
	MOVE_SPEED: 380.0,
	DASH_CHARGES: 2.0,
	ELEMENT_POWER: 1.0,
	FIRE_DAMAGE: 0.0,
	COLD_DAMAGE: 0.0,
	LIGHTNING_DAMAGE: 0.0,
	SHADOW_DAMAGE: 0.0,
	MP_ON_HIT: 0.0,
	MAGIC_FIND: 0.0,
	GOLD_FIND: 0.0,
}

const DISPLAY_NAMES: Dictionary = {
	MAX_HP: "최대 체력",
	MAX_MP: "최대 마나",
	ATTACK_POWER: "공격력",
	ATTACK_SPEED: "공격 속도",
	CRIT_CHANCE: "치명타 확률",
	CRIT_DAMAGE: "치명타 피해",
	DEFENSE: "방어력",
	MOVE_SPEED: "이동 속도",
	DASH_CHARGES: "대시 횟수",
	ELEMENT_POWER: "속성 위력",
	FIRE_DAMAGE: "화염 피해",
	COLD_DAMAGE: "냉기 피해",
	LIGHTNING_DAMAGE: "번개 피해",
	SHADOW_DAMAGE: "그림자 피해",
	MP_ON_HIT: "적중 시 마나 회복",
	MAGIC_FIND: "아이템 발견",
	GOLD_FIND: "골드 획득",
}


## 0.05 = 5%로 표시하는 비율 스탯.
const RATIO_STATS: Array[String] = [CRIT_CHANCE, CRIT_DAMAGE, MAGIC_FIND, GOLD_FIND]


## 1.0 = 기준 배율로 표시하는 스탯 (×1.15).
const MULTIPLIER_STATS: Array[String] = [ATTACK_SPEED, ELEMENT_POWER]


static func get_display_name(stat: String) -> String:
	return String(DISPLAY_NAMES.get(stat, stat))


## 최종 스탯 값 표시 (부호 없음). 예: crit_chance 0.12 → "치명타 확률  12%", attack_speed 1.1 → "공격 속도  ×1.1"
static func format_total(stat: String, value: float) -> String:
	if stat in RATIO_STATS:
		return "%s  %s%%" % [get_display_name(stat), AffixData.format_number(value * 100.0)]
	if stat in MULTIPLIER_STATS:
		return "%s  ×%s" % [get_display_name(stat), AffixData.format_number(value)]
	return "%s  %s" % [get_display_name(stat), AffixData.format_number(value)]


## FLAT 값 표시용 문자열. 예: ("crit_chance", 0.05) → "치명타 확률 +5%"
## 변화량 표시. 예: ("attack_power", PERCENT, 0.1) → "공격력 +10%", ("defense", FLAT, -3) → "방어력 -3"
static func format_delta(stat: String, mod_type: StatModifier.Type, delta: float) -> String:
	var sign_text: String = "+" if delta >= 0.0 else "-"
	var magnitude: float = absf(delta)
	if mod_type == StatModifier.Type.PERCENT or stat in RATIO_STATS:
		return "%s %s%s%%" % [get_display_name(stat), sign_text, AffixData.format_number(magnitude * 100.0)]
	return "%s %s%s" % [get_display_name(stat), sign_text, AffixData.format_number(magnitude)]


static func format_flat(stat: String, value: float) -> String:
	if stat in RATIO_STATS:
		return "%s +%s%%" % [get_display_name(stat), AffixData.format_number(value * 100.0)]
	return "%s +%s" % [get_display_name(stat), AffixData.format_number(value)]

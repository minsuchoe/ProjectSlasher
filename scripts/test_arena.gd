extends Node2D
## 테스트 아레나: 플레이어 시그널을 HUD에 연결하고, 사망 시 씬을 재시작한다.

const RESTART_DELAY: float = 2.0
const PARRY_TEXT_COLOR: Color = Color(0.75, 0.95, 1.0, 1.0)
const DODGE_TEXT_COLOR: Color = Color(0.55, 1.0, 0.7, 1.0)

@onready var player: Player = $Player
@onready var player_hud: PlayerHud = $HUD/PlayerHud


func _ready() -> void:
	Engine.time_scale = 1.0
	player.health_changed.connect(player_hud.set_health)
	player.parried.connect(_on_player_parried)
	player.perfect_dodged.connect(_on_player_perfect_dodged)
	player.died.connect(_on_player_died)
	player_hud.set_health(player.health.current_health, player.health.max_health)


func _on_player_parried(_source: Node2D) -> void:
	player_hud.show_combat_text("패링!  반격 준비", PARRY_TEXT_COLOR)


func _on_player_perfect_dodged() -> void:
	player_hud.show_combat_text("저스트 회피!", DODGE_TEXT_COLOR)


func _on_player_died() -> void:
	player_hud.show_death()
	await get_tree().create_timer(RESTART_DELAY, true, false, true).timeout
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()

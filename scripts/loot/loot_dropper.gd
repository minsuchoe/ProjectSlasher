class_name LootDropper
extends Node
## 적 씬에 자식으로 붙이는 드롭 컴포넌트. 부모의 died 시그널을 받아
## LootManager 그룹에 드롭을 요청한다 (적은 LootManager를 직접 알지 않는다).

@export var drop_source: LootGenerator.DropSource = LootGenerator.DropSource.NORMAL
## 0이면 LootManager의 현재 아이템 레벨(층 기준)을 쓴다.
@export var item_level_override: int = 0


func _ready() -> void:
	var host: Node = get_parent()
	if host != null and host.has_signal(&"died"):
		host.connect(&"died", _on_host_died, CONNECT_ONE_SHOT)


func _on_host_died() -> void:
	var host: Node2D = get_parent() as Node2D
	if host == null or host.get_parent() == null:
		return
	# 물리 콜백 도중일 수 있으므로 지연 호출
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, LootManager.GROUP, &"request_drop",
		int(drop_source), host.global_position, host.get_parent(), item_level_override)

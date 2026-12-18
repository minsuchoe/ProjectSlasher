class_name RoomLibrary
extends RefCounted
## resources/rooms/ 폴더의 방 조각 목록·저장·필터링.
## 런타임 풀은 기본적으로 승인(APPROVED)된 방만 사용한다.


static func list_paths(dir_path: String = RoomTemplate.ROOMS_DIR) -> PackedStringArray:
	var paths: PackedStringArray = PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir_path):
		return paths
	for file_name: String in DirAccess.get_files_at(dir_path):
		# 내보낸 빌드에서는 .tres가 .tres.remap으로 바뀐다
		var clean: String = file_name.trim_suffix(".remap")
		if clean.ends_with(".tres") and not paths.has(dir_path.path_join(clean)):
			paths.append(dir_path.path_join(clean))
	paths.sort()
	return paths


static func load_template(path: String, fresh: bool = false) -> RoomTemplate:
	var mode: ResourceLoader.CacheMode = ResourceLoader.CACHE_MODE_REPLACE if fresh else ResourceLoader.CACHE_MODE_REUSE
	return ResourceLoader.load(path, "", mode) as RoomTemplate


static func load_all(only_approved: bool = true) -> Array[RoomTemplate]:
	var templates: Array[RoomTemplate] = []
	for path: String in list_paths():
		var template: RoomTemplate = load_template(path)
		if template == null:
			continue
		if only_approved and template.status != RoomTemplate.Status.APPROVED:
			continue
		templates.append(template)
	return templates


## 층 생성기가 쓸 필터: 방 유형 + 필요한 문 방향을 모두 가진 방.
static func filter(templates: Array[RoomTemplate], room_type: int, required_sides: Array[StringName]) -> Array[RoomTemplate]:
	var matches: Array[RoomTemplate] = []
	for template: RoomTemplate in templates:
		if template.room_type != room_type:
			continue
		var sides: Array[StringName] = template.get_door_sides()
		var ok: bool = true
		for side: StringName in required_sides:
			if not sides.has(side):
				ok = false
				break
		if ok:
			matches.append(template)
	return matches


static func pick_weighted(templates: Array[RoomTemplate], rng: RandomNumberGenerator) -> RoomTemplate:
	if templates.is_empty():
		return null
	var total: float = 0.0
	for template: RoomTemplate in templates:
		total += maxf(template.weight, 0.0)
	var roll: float = rng.randf() * total
	for template: RoomTemplate in templates:
		roll -= maxf(template.weight, 0.0)
		if roll <= 0.0:
			return template
	return templates[templates.size() - 1]


static func path_for_id(id: String) -> String:
	return RoomTemplate.ROOMS_DIR.path_join(id.validate_filename() + ".tres")


static func save_template(template: RoomTemplate, path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	return ResourceSaver.save(template, path)

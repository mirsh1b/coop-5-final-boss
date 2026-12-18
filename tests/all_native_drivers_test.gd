extends SceneTree
## The two-seat runners are external to a shipping PCK, so validating an export
## does not validate GDScript used to drive it. Compile every test driver before
## a long match. This loads code, but does not instantiate a peer or touch a slot.
var entries: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _collect(path: String) -> void:
	for filename in DirAccess.get_files_at(path):
		if filename.ends_with(".gd"):
			entries.append(path.path_join(filename))
	for child in DirAccess.get_directories_at(path):
		if not child.begins_with("."):
			_collect(path.path_join(child))

func _run() -> void:
	_collect("res://tests")
	entries.sort()
	var failures: Array[String] = []
	for path in entries:
		if path == get_script().resource_path:
			continue
		var candidate: Script = ResourceLoader.load(path, "Script") as Script
		if candidate == null or not candidate.can_instantiate():
			failures.append(path)
	if entries.size() < 30:
		push_error("Missing native test source: " + str(entries.size()) + " drivers.")
		quit(1)
		return
	if not failures.is_empty():
		for path in failures:
			push_error("Driver failed native compilation: " + path)
		quit(1)
		return
	print("PASS native driver compilation: ", entries.size(), " GDScripts discovered; no peer, match, or profile was started.")
	quit(0)

extends RefCounted
## Terrain3D is a native add-on. Should it ever take the game down on a device,
## the next start draws the ground with plain meshes instead of crashing again.

const PATH := "user://terrain3d_guard.txt"
## bump to give Terrain3D another chance after an update
const REVISION := "1"

static var enabled := true  # the tests and the screenshot tour turn it off

## from what the last run left behind: [may use Terrain3D, text to store]
static func decide(stored: String, revision: String) -> Array:
	if stored == "ok:" + revision:
		return [true, stored]
	if stored == "trying:" + revision or stored == "failed:" + revision:
		return [false, "failed:" + revision]
	return [true, "trying:" + revision]

static func allow() -> bool:
	if not enabled:
		return true
	var verdict := decide(_read(), REVISION)
	_write(verdict[1])
	return verdict[0]

## the ground has been on screen for a while: it works on this device
static func survived() -> void:
	if enabled and _read() == "trying:" + REVISION:
		_write("ok:" + REVISION)

## the game was closed or the map freed before there was a verdict
static func forget() -> void:
	if enabled and _read() == "trying:" + REVISION:
		_write("")

static func _read() -> String:
	if not FileAccess.file_exists(PATH):
		return ""
	return FileAccess.get_file_as_string(PATH).strip_edges()

static func _write(text: String) -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file:
		file.store_string(text)

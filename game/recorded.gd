extends RefCounted
## A recording under res://assets/audio/, or null while the game still makes that
## sound itself.

static func clip(path: String) -> AudioStreamWAV:
	var full := "res://assets/audio/" + path + ".wav"
	return load(full) as AudioStreamWAV if ResourceLoader.exists(full) else null

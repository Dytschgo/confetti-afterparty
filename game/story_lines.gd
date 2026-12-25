extends RefCounted
## Loading and caption time shared by the Cleaner's and the Narrator's story lines.

static func clip(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var stream := ResourceLoader.load(path) as AudioStream
	return stream if stream != null and stream.get_length() > 0.0 else null

## How long a caption without a recording stays up.
static func read_seconds(words: String) -> float:
	return clampf(words.split(" ", false).size() * 0.36 + 1.2, 2.5, 9.0)

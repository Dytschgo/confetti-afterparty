extends RefCounted
## Fits a sign to its text. Rooms are built on a thread behind the moving card,
## and measuring a text there while the main thread draws one corrupts the heap:
## fonts share the engine's fallback font, which has no lock. The game closed
## without a word about once in forty ways to the Lobby.

## Runs `fit`, which may measure text, on the main thread: at once, or as soon as
## the room with `label` in it hangs in the game.
static func fit(label: Label3D, work: Callable) -> void:
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		work.call()
	else:
		label.ready.connect(work,CONNECT_ONE_SHOT)

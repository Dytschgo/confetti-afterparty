extends RefCounted
## First-person look is calibrated in screen pixels. Canvas stretch scales
## relative but leaves screen_relative unchanged. Local scripted events and
## input fixtures sometimes provide only a viewport delta.
const RADIANS_PER_PIXEL := 0.0023

# A no-focus observation window must never take the player's pointer,
# including after a scene replacement, door or inspection screen.
static func can_capture() -> bool:
	return DisplayServer.get_name() != "headless" \
		and not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS) \
		and not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH)

static func pixels(event: InputEventMouseMotion) -> Vector2:
	return event.relative if event.screen_relative == Vector2.ZERO else event.screen_relative

static func angles(event: InputEventMouseMotion, sensitivity: float) -> Vector2:
	return pixels(event) * (RADIANS_PER_PIXEL * sensitivity)

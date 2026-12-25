extends RefCounted
## One optional baggage claim per tour. Only the gallery and Port Mail
## transactions can change it. The coach card has no economic side effects.
enum { NONE, STAMPED, SENT }
const GALLERY_HINT := "Claim 101 stamped · Port mail"
const MAIL_HINT := "G  Mail claim 101 with bag"
const MAIL_SENT := "Claim 101 sent to Express"
var state := NONE

func stamp(stage: int, portraits: int) -> bool:
	if stage != 0 or portraits != 7 or state != NONE:
		return false
	state = STAMPED
	return true

func stamped() -> bool:
	return state == STAMPED

func send(stage: int) -> bool:
	if stage != 2 or not stamped():
		return false
	state = SENT
	return true

func card(stage: int, machine: int, original: String) -> String:
	if stage != 8 or state != SENT:
		return original
	var line := "The conductor grins. “Claim 101? Your broom rode first class.” "
	return line + ("Hold right mouse for a stroke every half second." if machine == 8 else "Every pull collects 25% more paper on the Express.")

static func valid(value: int, stage: int, gallery_mask: int) -> bool:
	match value:
		NONE:
			return true
		STAMPED:
			return stage != 0 or gallery_mask == 7
		SENT:
			return stage >= 2
	return false

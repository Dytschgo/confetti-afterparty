extends RefCounted
## One timeline per fight. Time includes hit-stop, recovery and the wing
## reveal. It excludes introductions, paused menus and the result screen.
var elapsed := 0.0
var first_half := 0.0
var reveal := 0.0
var successful_attacks := 0
var casts := 0
var openings := 0
var punishes := 0
var finished := false
var _landed_cast := false
var _open := false
var _converted := false
var _first := 0.0
var _last := 0.0


func tick(seconds: float, second: bool, changing: bool) -> void:
	elapsed += seconds
	if not second:
		first_half += seconds
	if changing:
		reveal += seconds


## One continuous recovery (including the time until he starts the next
## windup) or a poise break. Several hits in it convert only one opening.
func opening() -> void:
	if not _open:
		openings += 1
		_open = true
		_converted = false


func close() -> void:
	_open = false


func cast() -> void:
	casts += 1
	_landed_cast = false


func landed(source: String, tear: bool) -> void:
	if source.is_empty():
		return # Fixture damage has no player action.
	if source == "riposte":
		if tear:
			return # Count the stab and the extraction as one attack.
	elif source not in ["blade", "gun"]:
		if _landed_cast:
			return
		_landed_cast = true
	successful_attacks += 1
	if _open and not _converted:
		_converted = true
		if punishes == 0:
			_first = elapsed
		_last = elapsed
		punishes += 1


func report(damage: float, remaining: float, staggers: int, ripostes: int) -> Dictionary:
	return {
		"time_seconds": elapsed,
		"phase_1_seconds": first_half,
		"phase_2_seconds": elapsed - first_half,
		"transition_seconds": reveal,
		"damage_dealt": damage,
		"effective_dps": damage / elapsed if elapsed > 0.0 else 0.0,
		"successful_attacks": successful_attacks,
		"staggers": staggers,
		"ripostes": ripostes,
		"ultra_casts": casts,
		"punish_opportunities": openings,
		"successful_punishes": punishes,
		"average_punish_interval": (_last - _first) / (punishes - 1) if punishes > 1 else null,
		"boss_hp_remaining": remaining,
	}

extends RefCounted
## Durable state is a three-bit mask owned by Tour. Partial streaks live only
## for the current contract. No rewards, platform services or UI side effects.
const TAILWIND := 1
const NORTHERN_LIGHTS := 2
const SINGULARITY := 4
const ALL := TAILWIND | NORTHERN_LIGHTS | SINGULARITY
const NAMES := ["Tailwind", "Northern Lights", "Singularity"]
const DESCRIPTIONS := [
	"Land 10 sweeps in one Polar Wind.",
	"Light all five Aurora tiers.",
	"Hold Void suction for 12 successful pulls."
]
const WIND_TARGET := 10
const VOID_TARGET := 12
var wind_hits := 0
var void_hits := 0

func reset() -> void:
	wind_hits = 0
	void_hits = 0

# Call only on active simulation ticks. Wind allows breaks during its charge.
# Void needs a continuous hold, including the ticks between suction pulses.
func tick(wind_active: bool, void_held: bool) -> void:
	if not wind_active:
		wind_hits = 0
	if not void_held:
		void_hits = 0

# Call once per accepted pull. The owner merges only new bits into its save.
func collect(owned: int, wind_active: bool, aurora_tier: int, void_pull: bool) -> int:
	var fresh := 0
	if wind_active and not (owned & TAILWIND):
		wind_hits = mini(WIND_TARGET,wind_hits+1)
		if wind_hits == WIND_TARGET:
			fresh |= TAILWIND
	if aurora_tier == 5:
		fresh |= NORTHERN_LIGHTS
	if void_pull and not (owned & SINGULARITY):
		void_hits = mini(VOID_TARGET,void_hits+1)
		if void_hits == VOID_TARGET:
			fresh |= SINGULARITY
	return fresh & ~owned

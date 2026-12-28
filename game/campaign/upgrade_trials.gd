extends RefCounted
## Collection 06 price and effect trial. COSTS[id][owned] buys the next tier.
## Effect arrays use the resulting level, including the unpurchased value at 0.
## Percentages are totals. Keep QA8 motor speed and radius growth out of this trial.
const BagLadder = preload("res://game/campaign/bag_ladder.gd")
# Only equipment belongs in the cash budget. Training uses skill points.
const EQUIPMENT := ["vacuum","motor","bag","pull","speed","wide","reach","walk","sprint","empty","tips","luck"]
const COSTS := {
	"vacuum": [108],
	"motor": [160, 340, 620, 1750, 300000, 1350000, 4200000, 9000000, 16000000, 27000000, 49300000],
	"bag": BagLadder.COSTS,
	"pull": [80, 1200, 90000, 650000, 2400000, 8000000, 17000000, 27000000, 42000000, 66000000],
	"speed": [95, 1100, 180000, 700000, 1900000, 6800000, 15000000, 24000000, 37000000, 58000000],
	"wide": [85, 900, 150000, 600000, 1700000, 5800000, 13000000, 20500000, 32000000, 50000000],
	"reach": [100, 1300, 160000, 650000, 1800000, 6300000, 14000000, 22000000, 34000000, 53000000],
	"walk": [45, 190, 110000, 550000, 1500000, 6000000, 24000000, 65000000],
	"sprint": [65, 260, 135000, 620000, 1600000, 6500000, 26000000, 62000000],
	"empty": [65, 2200, 240000, 1450000, 12500000, 55000000],
	"tips": [120, 1600, 200000, 600000, 900000, 2400000, 4800000, 8000000, 13000000, 19000000],
	"luck": [35, 240, 12500, 250000, 3500000],
	# Old save data still carries these four lines. No Collection shop can sell them.
	"find": [0],
	"shock": [150, 6000, 170000, 650000, 1500000, 4200000, 8200000, 14500000, 22000000, 33000000],
	"overdrive": [180, 15000, 190000, 600000, 1400000, 3900000, 7600000, 13500000, 21000000, 32000000],
	"magnet": [180, 12000, 175000, 550000, 1300000, 3700000, 7300000, 13000000, 20000000, 31000000],
}

## Every tier of these lines after the first is sold in two halves. The first
## half costs 40 percent and gives half the gain, the second completes the tier.
## Together they cost exactly the price in COSTS.
const SPLIT := ["pull", "speed", "wide", "reach", "walk", "sprint", "empty"]


static func splits(id: String, level: int) -> bool:
	if id=="motor":
		return level>=3 and level<COSTS.motor.size()
	return id in SPLIT and level > 0 and level < COSTS[id].size()


static func half_price(id: String, level: int, second: bool) -> int:
	var whole: int = COSTS[id][level]
	# 45/55 keeps even the closely priced late drive steps increasing.
	var first := whole * 45 / 100 if id=="motor" else whole * 2 / 5
	return whole - first if second else first


## The value at a completed tier, or halfway to the next one.
static func at(table: Array, level: int, half := false) -> float:
	if half and level + 1 < table.size():
		return (table[level] + table[level + 1]) * 0.5
	return float(table[level])


## BASE_PULL[0] is the owned Lobby Vac with no motor. Hand pickup stays separate.
const HAND_PULL := 1
const VACUUM_PULL := [1, 6]
# Five small fittings on the stock Lobby Vac precede Motor I. Keep the drive
# indices stable for old saves, machine models, the hotel service and room gates.
const TUNE_COST := [20, 25, 30, 35, 50]
const TUNE_PULL := [8, 10, 13, 16, 20]
const BASE_PULL := [6, 36, 145, 780, 1450, 3300, 7000, 9800, 13200, 25000, 42800, 66528]
# Each entry names the venue and the percentage of its floor to clean.
# Index by completed drive, not by the venue's historical save number.
# The first three are whole purchases. Motor IV onwards has two fittings.
const MOTOR_STOPS := [
	[], [["after_hours",20]], [["after_hours",70]],
	[["sunrise",5],["sunrise",45]],
	[["winter",15],["winter",50]],
	[["ocean",15],["ocean",50]],
	[["neon",15],["neon",50]],
	[["foundry",15],["foundry",50]],
	[["orbit",15],["orbit",50]],
	[["tidal",25],["express",30]],
	[["aurora",30],["works",35]],
]
const BAG_SLOTS := BagLadder.BASE
const PULL_PERCENT := [100, 110, 120, 135, 155, 180, 210, 250, 300, 360, 440]
const FREQUENCY_PERCENT := [100, 105, 110, 116, 123, 131, 140, 150, 161, 173, 186]
## QA8 starter intervals retained as controls. Carry timing residuals between pulses.
const HAND_CADENCE_SECONDS := 0.84
const BASE_CADENCE_SECONDS := 0.19
const WIDE_M := [0.0, 0.12, 0.24, 0.38, 0.52, 0.68, 0.84, 1.0, 1.18, 1.38, 1.6]
# A thinning floor lets the purchased nozzle spread further. This is
# additional coverage, independent of motor pull, perks and machine stats.
const WIDE_START := 55
const WIDE_FULL := 80
const WIDE_FINISH := 1.35 # 4.50 m final radius at Big Sweep X, before relics.
const REACH_M := [0.0, 0.15, 0.30, 0.45, 0.60, 0.80, 1.00, 1.20, 1.45, 1.70, 2.00]
const WALK_MPS := [3.7, 3.9, 4.1, 4.3, 4.5, 4.7, 4.9, 5.1, 5.3]
const SPRINT_SECONDS := [0.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0]
const SPRINT_MPS := [0.0, 1.5, 1.7, 1.9, 2.1, 2.3, 2.5, 2.7, 2.9]
# Easy Empty VI removes the wait at every paid counter.
const UNLOAD_SECONDS := [2.8, 2.2, 1.8, 1.4, 1.1, 0.8, 0.0]
const TRANSFER_SECONDS := [0.0, 2.0, 4.0, 6.0, 8.0, 10.0, 12.0]
const TRANSFER_PERCENT := 150
const TIP_CENTS := [100, 110, 120, 130, 140, 150, 160, 170, 180, 190, 200]
const FIND_SECONDS := [0.0, 8.0]

const SHOCK_MULTIPLIER := [0, 12, 14, 16, 18, 20, 22, 24, 26, 28, 32]
const SHOCK_RADIUS_M := [0.0, 3.95, 4.15, 4.35, 4.55, 4.75, 4.95, 5.15, 5.35, 5.55, 5.75]
const SHOCK_PULSES := [0, 30, 29, 28, 27, 26, 25, 24, 23, 22, 21]
const OVERDRIVE_PERCENT := [100, 150, 160, 170, 180, 190, 200, 210, 220, 230, 240]
const MAGNET_M := [0.0, 0.60, 0.70, 0.80, 0.90, 1.00, 1.10, 1.20, 1.30, 1.40, 1.50]
## C and X each own a separate timer, both indexed by their own fired tier.
const ACTIVE_SECONDS := [0.0, 4.0, 4.5, 5.0, 5.5, 6.0, 6.5, 7.0, 7.5, 8.0, 8.5]
const REST_SECONDS := [0.0, 60.0, 57.0, 54.0, 51.0, 48.0, 45.0, 41.0, 37.0, 33.0, 30.0]
## Shockwave also waits this long, on top of the sweeps that charge it.
const SHOCK_REST_SECONDS := [0.0, 60.0, 57.0, 54.0, 51.0, 48.0, 45.0, 41.0, 37.0, 33.0, 30.0]

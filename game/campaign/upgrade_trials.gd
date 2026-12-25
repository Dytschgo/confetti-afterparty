extends RefCounted
## Collection 06 price and effect trial. COSTS[id][owned] buys the next tier.
## Effect arrays use the resulting level, including the unpurchased value at 0.
## Percentages are totals. Keep QA8 motor speed and radius growth out of this trial.
const BagLadder = preload("res://game/campaign/bag_ladder.gd")
const COSTS := {
	"vacuum": [108],
	"motor": [160, 340, 620, 1750, 750000, 2400000, 6000000, 12000000, 19000000, 27000000, 40000000],
	"bag": BagLadder.COSTS,
	"pull": [80, 1200, 60000, 420000, 1200000, 3600000, 7000000, 12000000, 20000000, 34000000],
	"speed": [95, 1100, 160000, 480000, 1000000, 3000000, 6000000, 10500000, 18000000, 30000000],
	"wide": [85, 900, 130000, 450000, 850000, 2600000, 5500000, 9800000, 17000000, 28000000],
	"reach": [100, 1300, 145000, 470000, 950000, 2800000, 5800000, 10200000, 17500000, 29000000],
	"walk": [45, 190, 90000, 380000, 700000, 2300000, 6200000, 14000000],
	"sprint": [65, 260, 110000, 430000, 800000, 2500000, 6600000, 15000000],
	"empty": [65, 2200, 180000, 900000, 3400000, 11000000],
	"tips": [120, 1600, 200000, 600000, 900000, 2400000, 4800000, 8000000, 13000000, 19000000],
	"find": [45],
	"shock": [150, 6000, 170000, 650000, 1500000, 4200000, 8200000, 14500000, 22000000, 33000000],
	"overdrive": [180, 15000, 190000, 600000, 1400000, 3900000, 7600000, 13500000, 21000000, 32000000],
	"magnet": [180, 12000, 175000, 550000, 1300000, 3700000, 7300000, 13000000, 20000000, 31000000],
}

## BASE_PULL[0] is the owned Lobby Vac with no motor. Hand pickup stays separate.
const HAND_PULL := 1
const VACUUM_PULL := [1, 6]
const BASE_PULL := [6, 24, 104, 650, 1450, 3300, 7000, 9800, 13200, 25000, 42800, 66528]
const BAG_SLOTS := BagLadder.BASE
const PULL_PERCENT := [100, 110, 120, 135, 155, 180, 210, 250, 300, 360, 440]
const FREQUENCY_PERCENT := [100, 105, 110, 116, 123, 131, 140, 150, 161, 173, 186]
## QA8 starter intervals retained as controls. Carry timing residuals between pulses.
const HAND_CADENCE_SECONDS := 0.84
const BASE_CADENCE_SECONDS := 0.19
const WIDE_M := [0.0, 0.12, 0.24, 0.38, 0.52, 0.68, 0.84, 1.0, 1.18, 1.38, 1.6]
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

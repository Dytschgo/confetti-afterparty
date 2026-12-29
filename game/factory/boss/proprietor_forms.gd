extends RefCounted
## Additional attack keys for the minute hand. Same local metres and clock
## as the duelist's original MOVES. Each line is a physical pose, including
## the dead part of the swing. A link can only start after "chain".
## Damage follows the existing glove, backhand, cleave, thrust, spin, dash
## and overhead families. No combo, phase or reaction damage bonuses.

## A short wrist cut. He keeps the sword on the far side for the return.
const FLICK := {"tell":0.40, "hit":0.70, "chain":0.765, "end":1.18, "damage":22.0, "keys":[
	[0.25, "out", {"grip":Vector3(-1.85, 2.25, 0.95), "aim":Vector3(-0.94, 0.21, 0.26), "yaw":-0.58, "drop":0.30}],
	[0.36, "hold", {"grip":Vector3(-2.1, 1.92, 0.6), "aim":Vector3(-0.95, 0.16, -0.24), "drop":0.48}],
	[0.49, "in", {"grip":Vector3(-1.75, 1.6, 1.32), "aim":Vector3(-0.86, 0.02, 0.48), "go":0.40}],
	[0.55, "line", {"grip":Vector3(-0.21, 1.44, 2.14), "aim":Vector3(0.05, -0.12, 0.99), "yaw":0.22, "go":0.75}],
	[0.65, "line", {"grip":Vector3(1.24, 1.55, 1.45), "aim":Vector3(0.94, 0.02, 0.33), "yaw":0.63, "go":1.10}],
	[0.78, "out", {"grip":Vector3(1.18, 2.18, 1.25), "aim":Vector3(0.86, 0.35, -0.37), "yaw":0.83}],
	[1.18, "slow", {}]]}

## The pommel tucks against his ribs. Close, narrow, no chase.
const NEEDLE := {"tell":0.36, "hit":0.65, "chain":0.76, "end":1.20, "damage":22.0, "line":true, "keys":[
	[0.22, "out", {"grip":Vector3(-1.1, 1.93, -0.12), "aim":Vector3(0.03, -0.10, 0.99), "yaw":-0.54, "drop":0.53, "off":Vector3(1.2, 2.4, 1.46)}],
	[0.32, "hold", {"grip":Vector3(-0.84, 1.8, -0.44), "drop":0.62}],
	[0.46, "in", {"grip":Vector3(-0.66, 1.44, 0.60), "go":0.24, "pitch":0.25}],
	[0.54, "line", {"grip":Vector3(-0.06, 1.38, 2.18), "aim":Vector3(-0.06, -0.07, 0.99), "yaw":0.28, "go":0.86}],
	[0.72, "out", {"grip":Vector3(-0.45, 1.52, 1.4), "drop":0.54}],
	[1.20, "slow", {}]]}

## Low to high, ending in the high guard shared with the axe blows.
const LIFT := {"tell":0.55, "hit":0.91, "chain":1.04, "end":1.61, "damage":24.0, "keys":[
	[0.32, "out", {"grip":Vector3(-1.62, 1.18, 1.18), "aim":Vector3(-0.89, -0.2, 0.42), "yaw":-0.62, "drop":0.72, "pitch":0.27}],
	[0.51, "hold", {"grip":Vector3(-1.50, 0.81, 1.2), "aim":Vector3(-0.43, -0.18, 0.88), "drop":0.93}],
	[0.66, "in", {"grip":Vector3(-0.78, 0.77, 1.9), "aim":Vector3(-0.17, -0.12, 0.98), "go":0.48}],
	[0.75, "line", {"grip":Vector3(0.05, 1.06, 2.16), "aim":Vector3(0.10, 0.22, 0.97), "yaw":0.40, "go":1.17, "drop":0.53}],
	[0.90, "line", {"grip":Vector3(1.06, 3.22, 1.82), "aim":Vector3(0.56, 0.76, 0.34), "yaw":0.8, "drop":0.06, "pitch":-0.18, "go":1.68}],
	[1.10, "out", {"grip":Vector3(0.84, 3.8, 1.45), "aim":Vector3(0.70, 0.65, -0.15)}],
	[1.61, "slow", {}]]}

## The rig leads with the knee, extends the boot and folds it under the hip.
## Only the moving shin and boot make contact. The point stays out of play.
const KICK := {"tell":0.43, "hit":0.74, "chain":0.96, "end":1.39, "damage":19.0, "boot":true, "keys":[
	[0.22, "out", {"grip":Vector3(-1.84, 2.54, 0.05), "aim":Vector3(-0.48, 0.24, -0.84), "yaw":-0.16, "pitch":0.07, "off":Vector3(1.0, 2.58, 1.47), "drop":0.32}],
	[0.39, "hold", {"pitch":-0.22, "yaw":-0.43, "drop":0.53}],
	[0.60, "in", {"pitch":-0.34, "off":Vector3(1.78, 2.4, -0.25), "go":0.57, "drop":0.39}],
	[0.78, "out", {"pitch":-0.18, "go":0.80, "drop":0.42}],
	[1.0, "out", {"pitch":0.10, "drop":0.65}],
	[1.39, "slow", {}]]}

## An open palm, fingers closing, then a pull instead of knockback.
const SNATCH := {"tell":0.74, "hit":1.06, "chain":9.0, "end":2.02, "damage":19.0, "glove":true, "keys":[
	[0.45, "out", {"grip":Vector3(-2.1, 2.25, 0.15), "aim":Vector3(-0.65, 0.15, -0.73), "yaw":0.58, "pitch":-0.08, "off":Vector3(1.52, 3.1, 1.72), "drop":0.26}],
	[0.70, "hold", {"off":Vector3(1.61, 3.30, 1.22), "drop":0.61, "pitch":0.12}],
	[0.85, "in", {"off":Vector3(1.05, 2.31, 2.05), "drop":0.72, "go":0.48}],
	[0.96, "line", {"off":Vector3(0.04, 1.36, 2.75), "yaw":-0.52, "drop":0.83, "pitch":0.46, "go":1.56}],
	[1.09, "hold2", {"off":Vector3(-0.22, 1.48, 2.38), "go":1.8}],
	[1.39, "out", {"off":Vector3(0.62, 2.48, 1.56), "yaw":0.22, "pitch":0.12, "drop":0.28}],
	[2.02, "slow", {}]]}

## A raised crossguard, a lateral slip and the cut coming out on his left.
## The short bind is against the moving edge of a light attack only.
const TRAVERSE := {"tell":0.68, "hit":1.03, "chain":1.17, "end":1.76, "damage":22.0, "slip":1.58, "keys":[
	[0.22, "out", {"grip":Vector3(-0.86, 1.22, 1.82), "aim":Vector3(0.97, 0.22, 0.08), "off":Vector3(1.03, 2.52, 1.74), "drop":0.52, "yaw":0.12}],
	[0.42, "hold", {"grip":Vector3(-0.66, 1.18, 1.78), "aim":Vector3(0.99, 0.10, 0.06), "drop":0.58}],
	[0.64, "out", {"grip":Vector3(1.2, 2.26, 1.14), "aim":Vector3(0.99, 0.06, -0.06), "yaw":0.81, "off":Vector3(1.83, 2.35, -0.49)}],
	[0.78, "in", {"grip":Vector3(1.13, 1.63, 1.36), "aim":Vector3(0.86, -0.16, 0.48), "go":0.58, "drop":0.55}],
	[0.89, "line", {"grip":Vector3(-0.04, 1.55, 2.18), "aim":Vector3(0.09, -0.08, 0.99), "yaw":0.06, "go":1.24}],
	[1.05, "out", {"grip":Vector3(-1.61, 1.75, 1.03), "aim":Vector3(-0.98, -0.11, 0.16), "yaw":-0.72, "go":1.51}],
	[1.76, "slow", {}]]}

## Both hands start in the overhead's exact first pose. The glove peels
## away and the edge rolls flat before the hips begin the actual sweep.
const FALSE_HOUR := {"tell":1.04, "hit":1.43, "chain":1.60, "end":2.19, "damage":24.0, "turn_at":0.62, "keys":[
	[0.62, "out", {"grip":Vector3(-1.40, 4.08, 1.38), "aim":Vector3(-0.46, 0.87, -0.10), "yaw":-0.36, "pitch":-0.16, "drop":0.02, "two":1.0}],
	[0.80, "hold", {"grip":Vector3(-1.81, 3.33, 0.62), "aim":Vector3(-0.93, 0.36, -0.08), "yaw":-0.70, "pitch":0.05, "two":0.0, "off":Vector3(1.5, 2.75, 1.65)}],
	[1.00, "out", {"grip":Vector3(-2.10, 2.28, 0.03), "aim":Vector3(-0.96, 0.03, -0.28), "yaw":-0.96, "drop":0.6}],
	[1.16, "in", {"grip":Vector3(-1.98, 1.81, 1.2), "aim":Vector3(-0.97, -0.11, 0.23), "go":0.58}],
	[1.26, "line", {"grip":Vector3(-0.14, 1.41, 2.14), "aim":Vector3(0.03, -0.07, 0.99), "yaw":0.1, "go":1.20, "pitch":0.22}],
	[1.39, "line", {"grip":Vector3(1.20, 1.54, 1.65), "aim":Vector3(0.92, -0.08, 0.36), "yaw":0.86, "go":1.95, "off":Vector3(1.52, 2.17, -0.8)}],
	[1.59, "out", {"grip":Vector3(1.38, 1.69, 0.75), "aim":Vector3(0.86, 0.14, -0.49), "drop":0.55}],
	[2.19, "slow", {}]]}

## A half-step, a check on the front heel, then the true lunge.
const STUTTER := {"tell":1.08, "hit":1.51, "chain":1.72, "end":2.26, "damage":30.0, "lunge":4.0, "turn_at":0.55, "keys":[
	[0.29, "out", {"grip":Vector3(-1.58, 2.2, -0.86), "aim":Vector3(0.10, -0.03, 0.99), "yaw":-0.75, "drop":0.30, "off":Vector3(0.46, 2.49, 1.85)}],
	[0.52, "in", {"grip":Vector3(-0.61, 1.95, 1.26), "pitch":0.16, "drop":0.58, "go":0.70}],
	[0.70, "out", {"grip":Vector3(-1.35, 2.26, -0.27), "pitch":-0.04, "yaw":-1.01, "drop":0.36, "go":0.43}],
	[1.04, "hold", {"grip":Vector3(-1.63, 2.13, -1.05), "drop":0.57, "off":Vector3(0.81, 2.71, 1.93)}],
	[1.22, "in", {"grip":Vector3(-1.44, 1.93, -0.63), "aim":Vector3(0.10, -0.08, 0.99), "pitch":0.24, "go":1.20}],
	[1.34, "line", {"grip":Vector3(-0.12, 1.33, 2.18), "aim":Vector3(-0.02, -0.09, 0.99), "yaw":0.43, "drop":0.64, "go":3.36, "off":Vector3(1.7, 2.23, -0.67)}],
	[1.51, "out", {"go":4.0, "drop":0.54}],
	[1.73, "hold2", {"yaw":0.51}],
	[2.26, "slow", {}]]}

## The low reverse orbit crosses in the direction opposite the original spin.
const REAP := {"tell":0.71, "hit":1.56, "chain":9.0, "end":2.38, "damage":26.0, "keys":[
	[0.42, "out", {"grip":Vector3(1.38, 2.28, 1.42), "aim":Vector3(0.90, 0.28, -0.31), "yaw":0.96, "drop":0.18, "off":Vector3(1.70, 2.75, -0.54)}],
	[0.67, "hold", {"grip":Vector3(1.22, 1.66, 1.40), "aim":Vector3(0.82, -0.09, -0.56), "yaw":1.02, "drop":0.64}],
	[0.90, "in", {"grip":Vector3(1.45, 1.30, 1.62), "aim":Vector3(0.87, -0.14, 0.45), "yaw":0.63, "turn":-0.52, "drop":0.75, "go":0.18}],
	[1.56, "line", {"turn":-6.52, "go":1.16}],
	[1.80, "out", {"grip":Vector3(-0.6, 1.58, 1.86), "aim":Vector3(-0.33, 0.06, 0.94), "yaw":-0.61, "turn":-TAU-0.86}],
	[2.01, "hold2", {"turn":-TAU, "drop":0.80}],
	[2.38, "slow", {"turn":-TAU}]]}

## The stop-thrust answers a visible commitment. He steps first, point up.
## By the time the blade levels, his narrow path is already locked. A
## successful bait leaves him overextended, with no link out of the miss.
const INTERCEPT := {"tell":0.40, "hit":0.68, "chain":9.0, "end":1.58, "damage":30.0, "reach":true, "keys":[
	[0.16, "out", {"grip":Vector3(-1.45, 1.72, 1.24), "aim":Vector3(-0.34, 0.85, 0.40), "drop":0.61, "yaw":-0.56, "off":Vector3(1.51, 1.95, 1.32), "go":0.08}],
	[0.39, "in", {"grip":Vector3(-1.14, 1.55, 1.48), "aim":Vector3(-0.22, 0.36, 0.90), "pitch":0.14, "go":0.54}],
	[0.50, "line", {"grip":Vector3(-0.18, 1.31, 2.15), "aim":Vector3(0.07,-0.12,0.99), "yaw":0.22, "go":0.89, "off":Vector3(1.71, 2.33,-0.62)}],
	[0.63, "out", {"grip":Vector3(-0.03, 1.21, 2.40), "yaw":0.36, "pitch":0.46, "drop":0.78, "go":1.0}],
	[0.92, "hold2", {"pitch":0.39}],
	[1.58, "slow", {}]]}

## The point starts under his trailing elbow. His charge has a longer,
## planted line than a thrust and commits him to the landing.
const IMPALE := {"tell":0.81, "hit":1.42, "chain":9.0, "end":2.48, "damage":32.0, "reach":true, "keys":[
	[0.46, "out", {"grip":Vector3(-1.42, 1.61, -0.5), "aim":Vector3(0.08, 0.06, 0.99), "yaw":-0.82, "pitch":0.25, "drop":0.72, "off":Vector3(1.22, 1.0, 1.31)}],
	[0.77, "hold", {"grip":Vector3(-1.21, 1.37, -1.14), "off":Vector3(1.15, 0.58, 1.58), "pitch":0.46, "drop":0.95}],
	[0.98, "in", {"grip":Vector3(-0.78, 1.15, -0.62), "off":Vector3(1.60, 1.61, 1.05), "go":0.18, "up":0.18}],
	[1.09, "line", {"grip":Vector3(-0.04, 1.33, 2.23), "aim":Vector3(-0.05, 0.02, 0.99), "off":Vector3(1.86, 2.42, -0.94), "yaw":0.34, "go":0.51, "up":0.27}],
	[1.35, "out", {"grip":Vector3(-0.11, 1.54, 2.42), "go":1.0, "up":0.0, "drop":0.72}],
	[1.83, "hold2", {"grip":Vector3(-0.55, 1.83, 1.67), "pitch":0.28}],
	[2.48, "slow", {}]]}

## He skims the stones under one wing, driving the sword across the body.
## Can stay in the air into a second dive or settle onto his leading leg.
const WING_CUT := {"tell":0.77, "hit":1.24, "chain":1.40, "end":2.07, "damage":24.0, "reach":true, "wings":true, "keys":[
	[0.22, "out", {"grip":Vector3(-1.84, 2.34, 0.32), "aim":Vector3(-0.72, 0.05, -0.68), "yaw":-0.85, "drop":0.78, "off":Vector3(0.85, 1.46, 1.61)}],
	[0.54, "out", {"grip":Vector3(-2.05, 3.51, 0.42), "aim":Vector3(-0.97, 0.16, -0.13), "pitch":-0.16, "drop":0.07, "up":1.97, "go":0.20}],
	[0.73, "hold", {"grip":Vector3(-2.26, 2.69, 0.32), "aim":Vector3(-0.88, -0.36, -0.3), "pitch":0.25, "yaw":-1.08, "up":1.75, "go":0.32}],
	[0.96, "in", {"grip":Vector3(-1.92, 1.42, 1.28), "aim":Vector3(-0.90, -0.31, 0.30), "yaw":-0.48, "drop":0.72, "go":0.82, "up":0.63}],
	[1.07, "line", {"grip":Vector3(-0.05, 1.25, 2.22), "aim":Vector3(0.08, -0.24, 0.97), "yaw":0.15, "off":Vector3(1.54, 2.43, -0.7), "go":0.96, "up":0.26}],
	[1.23, "line", {"grip":Vector3(1.35, 1.87, 1.39), "aim":Vector3(0.96, 0.06, 0.24), "yaw":0.8, "go":1.0, "up":0.48}],
	[1.40, "out", {"grip":Vector3(1.17, 2.61, 1.15), "aim":Vector3(0.92, 0.33, -0.16), "drop":0.32, "up":0.61}],
	[1.62, "in", {"up":0.0, "drop":0.65}],
	[2.07, "slow", {}]]}

## The last stroke of the Thirteenth Hour. The tip is down before the
## descent. Wing lift suspends the body and the point punches into the floor.
const PLUMMET := {"tell":1.00, "hit":1.43, "chain":9.0, "end":2.85, "damage":34.0, "reach":true, "wings":true, "floor":true, "keys":[
	[0.26, "out", {"grip":Vector3(-1.44, 2.97, 1.01), "aim":Vector3(-0.5, -0.84, 0.15), "drop":0.53, "pitch":0.18, "up":0.44, "off":Vector3(0.92, 2.45, 1.59)}],
	[0.66, "out", {"grip":Vector3(-0.69, 3.09, 1.95), "aim":Vector3(0.06, -0.96, 0.27), "drop":0.02, "pitch":-0.09, "up":3.14, "go":0.51, "two":1.0}],
	[0.96, "hold", {"grip":Vector3(-0.34, 3.2, 2.1), "yaw":0.12, "pitch":0.15, "up":3.25, "go":0.73}],
	[1.19, "in", {"grip":Vector3(-0.22, 2.61, 2.25), "aim":Vector3(0.08, -0.86, 0.50), "pitch":0.23, "up":2.56, "go":0.86}],
	[1.34, "line", {"grip":Vector3(-0.16, 1.40, 2.24), "aim":Vector3(0.06, -0.48, 0.87), "pitch":0.54, "drop":0.84, "up":0.0, "go":1.0}],
	[1.67, "hold2", {"drop":0.96, "pitch":0.58}],
	[2.18, "hold2", {"grip":Vector3(-0.43, 1.65, 2.07), "drop":0.65}],
	[2.85, "slow", {}]]}

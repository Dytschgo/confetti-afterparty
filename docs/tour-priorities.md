# Grand Tour priorities

Source review at `c22e3fa`, 12 December 2026. Keep nine contracts while improving the existing route. The trigger column describes current play. Missing beats and checks are proposals.

## C06 integration · 12 December

The [current launcher](active-playtest.md) starts one campaign. A confirmed New Game begins in the Lobby. The old split title survives only in earlier checkpoints.

| Priority | Evidence | Next measurable step |
|---|---|---|
| Distinct cleanup | Both C05 presets show the Winter shortcut, Tidal crossing, foundry seals and Aurora Relay. | Check the empty first ride and loaded return on the same saved garden pass. |
| Connected discoveries | The continuous assisted controller linked Guest 101, the stamped ticket and coach. | Walk the two orders of clock and Orrery, reopen between discoveries and check exactly one Gravity Lens. |
| Working finale | The C05 roller and depot films show boarding, braking, transfer and dismount. | On a live cast check the cab seal above the dashboard, retain the floor pulse and clear it on dismount. |
| Upgrade pacing | The C05 assisted route bought 43 upgrades but spent nothing after Aurora. | Buy the new equipment from live late earnings and replay the decisions. Keep assisted timing distinct from the 2–3 hour human target. |
| Single Windows game | C05 passed 98 cases. The campaign preview passed 99 plus both title presets. | The 15 changes are ready. Replay the fresh hotel, continuous Tour, choices, shortcuts, all late upgrades and full train loops on one clean hash. |

## C04 consolidated progress · 12 December

The [playtest](active-playtest.md) and [ledger](consolidation-ledger.md) identify the frozen package. All paths in the table are local to `evidence/whole-game` unless specified.

| Priority | Verified at b50bfc7 | Next measurement |
|---|---|---|
| Distinct routes | Winter Garden grants one charge and preserves 3,900 collected scraps through a saved return. Tidal opens its crossover after two pumps with 640 scraps still at the third. The east-glass walk shows whales at player height. See c04-garden, c04-lane and c04-shore. | Test finding the route without assisted aim. Compare legibility at a distance and obliquely. Record other pump orders and a partly swept third intake. |
| Connected discoveries | c04-claim2 records the Sunrise stamp, a $99 Port Mail payment and the Express conductor callback through a reload. Intermediate clears are staged. | Walk the entire chain without bulk clears. Check player recall of the clue and the inspection reward at 720p. |
| Collector finale | c04-ride and c04-depot verify driving, reverse, an occupied parking position, a full bin and one $25,600 transfer. Ten seated train crossings per preset are recorded separately from video. | Check steering and signals at full brake dive, stepping off at blocked positions and the distance needed to stop at the depot. Then measure first-use hitches independently of cap wait. |
| Pacing | c04-ballroom is a 1M clear using 732 guided pulls. Five early exits and the rank-zero 100M Aurora route took 16 loads in an assisted simulation, including the final partial load. See ../c04-qa-pacing/paired-results.json. | Reduce repetitive input while preserving earned charges. Time ordinary players through the hotel, 70% and full clears, shop decisions and detours. The 120–180 minute target is open. |
| Consolidation | 15 reviewed units integrated. The audit covers 26 videos with 427 chapters on one clean candidate, including both presets, reloads and the rank-four gate cases. | At 15 new reviewed units or explicit request, reconcile every working copy, freeze one new clean export and repeat the full suite, train loops and four independent assessments. |

## Original baseline and acceptance tests

| Priority | Current constraint | Next acceptance test |
| --- | --- | --- |
| 1. Distinct room mechanics | Three optional service passages share three sites of 640 scraps and one prize. The rooms differ visually, but the action repeats. | Start with Tidal. Open a traversable current lane after the second pump and compare the route against the first-pump state. Verify collision, reload, guidance from both sides, exactly 1,920 service pickups, zero contract credit and one prize. |
| 2. Connected discoveries | The three Room 101 paintings establish the party popper joke. Finds have local explanations and benefits. `Tour.advance()` clears the room snapshot, including service progress. | Carry a stamped Room 101 baggage claim through the port to the coach. Replay an all-clues save and an old no-clues save through the finale. Both can finish. Only the first gets the conductor's callback. Reopening the card never pays twice. |
| 3. Driveable collector finale | RMB steers the existing walking camera. Machines 4–6 and 8 add cruise when eligible. Night Piston raises minimum speed to 7 m/s. Its visible linkage and faster charge do not provide a separate cab, braking or turning model. | Prototype an optional ride-on sweeper in the station. Compare the same lane on foot and driving. Record turn radius, distance to stop, scraps per second and visibility of the brush edge. Test reverse, brake, dismount, full bin, menu resume, near-wall turns and return to the exit. Keep walking available at every rank. |
| 4. Measured pacing | Seven contracts open at 70%. Aurora and Express require 100%. Promotion can reset cash and motor, while workshop fittings persist. Scripted clears do not measure discovery or travel time. | Time a fresh hotel-to-Express run at 1×, including shopping, travel and chosen detours. Target 120–180 active minutes. Log first tool, each purchase and balance, prestige choice, unload trips, quota and final 5% time. Compare five promotions with one missed promotion before tuning prices. |
| 5. Consolidated build | Source, staged candidates and installed playtests can differ. | At each 15-PR checkpoint, reconcile local changes once, run focused checks and export a single isolated candidate. Record revision and SHA-256. On the same binary verify both presets, saves and upgrades, all nine contracts, all three side routes and repeated train wraps. Keep installed launchers, saves and rollback build intact. |

## Room checks

Inputs and rewards follow [Grand Tour](../game/scale/grand_tour.gd), [progression](../game/scale/tour.gd) and [service passages](../game/scale/service_passage.gd). At a service sign use G, F for directions, E at the prize and I inside to inspect again. Service upgrades last for the contract. Rank 5 unlocks the stage-specific machines in the final three rooms.

| Room and count | Current trigger and result | Missing beat and next check |
| --- | --- | --- |
| Sunrise Ballroom · 1M | Expose and walk over the key. G guides to the gallery. Inspect three portraits with E to charge a core-clearing Q while paper remains. | Carry the guest's identity forward. Read the paintings backwards, reload and expend the bonus exactly once. |
| Winter Garden · 3M | G points to an arch or rides it when close. The first crossing charges Q. | Give the return trip a visible purpose. Cross with a loaded bin, unload, reload and prove the second ride grants no charge. |
| Ocean Terminal · 10M | G guides to a mail chute or dispatches the bag there. | Make the bag traceable to the train. Check an empty send, one paid send and a repeated G during flight for duplicate credit. |
| Neon Arena · 30M | Sustain 24 successful sweeps for an Encore lighting sequence and chime. | Let a lit section reveal a clue. Break at 23, then reach 24 and verify one reveal across reload. |
| Orbital Pavilion · 60M | Clear the clock disc to animate the planets. The Orrery Annex awards a Gravity Lens for +1 m Q radius. | Link the two discoveries. Clear them in both orders and verify the clock points toward the remaining objective. |
| Aurora Grand Finale · 100M | Five sky milestones. G accesses the Arctic crossing. E at the wind station stores a 60-second +50% boost for the return. | Signal that three rooms follow the apparent finale. Check wind expiry and the 100% exit to Ember. |
| Ember Foundry · 40M | Clear 80% around each brass seal. In the shutter layout, the first two open bays and the third completes the Night Key for a total +1 m Q radius. | Explain what the key operates beyond the forge. Reload before and after each threshold and verify each bay opens once. |
| Tidal Observatory · 70M | Clear the Glass Undertow pumps to open the central bypass. The Pearl Impeller adds 0.8 m to Tide or the lower-rank sweep. | Test the earlier current lane in priority 1. Compare actual brush coverage before and after pickup at ranks 4 and 5. |
| Midnight Express · 100M | Clear both aisles in the Velvet Limited. The Conductor’s Cam changes piston cooldown from 0.7 to 0.5 s or grants 25% more suction on earlier machines. | Give the collector a final boarding run. Verify both reward branches, the last scrap, exact payout and the Room 101 callback. |

## Evidence boundary

[Active playtest](active-playtest.md) records the earlier `e0ed06c` candidate, 83 focused cases and a packaged nine-room rehearsal. The private train traces saw ten wraps per preset with zero drift, but slow frames remained away from wraps. Preserve the [fixed sweep](../verify/focused/express_profile.gd) reference of 93 pulls, 33,849,472 pickups and 91,370 poses on its unchanged route. A human pacing score needs a timed playthrough. Use [benchmark rules](tour-climb.md) for serial timings. Keep unattended runs muted, isolated and off the active desktop. Listening, first-use clarity, lower-spec performance and a full human run remain separate evidence.

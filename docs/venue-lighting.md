# Venue lighting

The lobby’s four pendants cast warm pools onto the terrazzo. Two softer angles from the back row pick up the reception counter and the gate’s brass trim. In The After Hours, the work floor uses pale fill. Teal and rose are concentrated toward the sides of the stage and the adjoining tile apron, where the existing satin finish can catch a specular highlight.

| Room | Normal | Low | Shadow maps |
| --- | --- | --- | --- |
| Hotel Lobby | Four pendant pools, two reception and gate accents | Four pendant pools | 0 |
| The After Hours | Four work fills, two stage accents | Four work fills | 0 |

The counts cover venue lights. Normal also uses the existing camera spot. Both presets keep the existing ambient fill and depth-tested floor contact patches under the stations, reception, stage and fan. The club’s ceiling and back cornice get one batch of 18 fixed flecks in Normal. The lighting uses the existing Compatibility renderer, with fixed real-time lights and a material-based treatment for contacts and flecks.

## Verification

The silent focused suite passed. A headless scene check verified the active light and shadow counts in both presets after building the lobby, switching to the club, and returning to the lobby. It also checked that both stations and gates retained their positions.

Visual review remains open in both presets. Check the lobby spawn and a raking view of the reception and gate, then the dance doorway, the fan-side edge of the stage, and the view back to the station. Compare paper and bare tile from the working camera angle and verify that the glints read as part of the ceiling and cornice when looking up.

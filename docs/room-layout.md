# Adding a campaign room

The first two rooms simulate individual scraps. The larger halls group pieces into columns with stable IDs. Both use the same journey, kit and counter rules. Each venue supplies its own geometry and activity.

## Start with the route and the floor

1. Keep each saved room ID fixed in [VenueIdentity](../game/campaign/venue_identity.gd). The asset key, count and lap identify the paper field. The order at the doors is separate. Two rooms may contain the same number of pieces. For an additional room, update the save schema and its migration checks, the model, lighting, name and route together.
2. Keep shared station, door, guest key and gate locations in [HallPlan](../game/campaign/hall_plan.gd). Register the layout in [the map catalogue](../game/scale/maps/catalog.gd) by physical stage. Its static `shape` sets the outline and bounding rectangle. The field fits that rectangle to a 10 cm grid in whole 8 × 8 chunks, up to 1,048,576 addresses. The old 24 × 20 m floor remains the minimum address space. Build the paving and walls from the same coordinates in `build(low, reduced)`.
3. Use [RoomSurface](../game/campaign/room_surface.gd) for the outer outline and solid islands. Supply a polygon in local XZ metres. Mark a raised planter as an island when nothing can cross it. For a counter players can see over, use `add_box` with its actual height and the paper margin. Walkable trim and objects with separate round collisions can disable the box's walking constraint.
4. Load large rooms with `Field.setup_hall`. Pass the resulting `floor_area` to the room for movement. The same outline controls where paper can land, how piles fade toward an edge, and whether a pull can reach a column. Register closed sections such as Foundry shutters in `same_section`. Window ledges require their own reach checks before accepting paper beyond the grid.
5. Give changes to saved pile addresses or placement a new recipe number. Keep old layouts reproducible from their checkpoints. The Ballroom keeps its window recipe. Mapped halls use `fringe = 4` plus the physical `map` key. [WalkGrid](../game/scale/maps/walk_grid.gd) starts at the station. Each live stack must have a nearby stance on the connected floor. Trim the irregular edge and protected gaps before assigning IDs. Keep the footprint, obstacles, reserved positions and reach rules stable for an existing recipe.
6. Use `landmarks()` for walkable approaches. For a three-game layout, add its stage to `GAMES` and supply `site_0` through `site_2` together with three corresponding 3D interaction points in `targets()`. The host checks range, direction and sight, saves completed games and restores the player's camera on exit. A passage and a hall console for the same activity share one completion record.

## Keep the player's state together

- Bind both controllers and the Front Desk to `Journey.kit`. Bag capacity, current cash, held paper, pending value, upgrades and timed effects move together. Use the shared sale prompt and the ledger's unload timer for manual sales. Give the sale one receipt. Port Mail donations stay optional and unpaid.
- Write local activity state alongside the paper. Register persistent fields with `Journey._room_progress` so a paper-only checkpoint preserves them. Validate each activity on restore and check that a retry cannot repeat a reward.
- A bridge directly over another path will need separate elevation and surface identities for each deck. This floor model has one height per column. Stacked decks need their own reach, visibility and save checks before play.

## Checks for a room change

Run the focused cases `placement`, `collection-floors`, `collection-maps`, `collection-activities`, `collection-unload`, `collection-route` and `collection-shop` on disposable profiles. The bent-floor fixture includes a planter and a solid counter. Check that a final scrap can be picked up from its own side, that a blocked pull and Shockwave agree, and that the original quantity survives loading. The map fixture checks all mapped stages, including a last scrap outside the original rectangle.

Inspect both graphics presets from floor level. Walk against each piece of furniture, around corners and through every entrance. Look for clipped props, straight paper borders, hidden pieces and gaps between the station and its prompt. Compare a fresh visit, a return with paper in the bag and a cold resume.

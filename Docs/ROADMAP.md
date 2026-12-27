# Roadmap

Proposed task order. Each phase should leave something playable. Written 24 Dec 2026, after
the stable-ID / state-table refactor; reorder freely.

## Where things stand

Units: the builder's yard, two blockout test buildings (`test`, `test2`), an aqueduct, the
`field_N` placeholder fields (using `empty.s3o`), `folk_male`, `folk_builder` and two boats.

Not yet in the repo: features, sounds, unit pics, bitmaps and any UI. Testing uses an
existing map picked from outside the repo.

## Phase 0: test bed (no new art)

- Debug commands: spawn goods and units, skip time.
- Fix the `utilities.lua` double-include: it re-wraps `Spring.MoveCtrl.SetRotation` and
  `SetRotationVelocity` with a sign flip on every include (three includes today).
- Fix the `TransferResource` quirk (it creates resources if the sender has too few) and the
  stale `deliverys[unitID]` left behind when a delivery is rejected.

## Phase 1: goods and storage (no new art) - done

- `GG.Goods` (`LuaRules/Includes/goods.lua`) lists the goods; anything unknown is refused.
  Add a goods by adding an entry there.
- Objects hold only what their unitdef's `stores` allows; workers carry up to their
  `capacity`. Folk carry by weight: each goods has a weight, each folk a `carryweight`. Transfers are all-or-nothing and never create goods.
- A refused task step (yard out of stock, site full) is retried every 30 frames while the
  worker is still on the task.
- Abandoned deliveries: leftover cargo is deposited at the workplace on arrival. A worker
  that dies mid-task releases its reservation and its place in the task is refilled. The
  load it was carrying is lost.
- `game_resources.lua` removed.

Carried into later phases: delivery is still hard-wired to bricks (`TODO` in `cmd_deliver`);
a delivery to a storage target does not reserve space for loads still on their way;
a dead worker is not replaced by a new one; retries never give up.

## Phase 2: first production chain (done, confirmed in the engine)

The food chain: wheat field, mill, bakery, plus warehouses.

- **Goods:** flour and bread added.
- **Logistics:** everything is pulled. A building that has room for an input and an idle
  worker sends that worker to fetch it from the nearest building that offers it (producers
  offer what they make, warehouses everything; direct producers are preferred to
  warehouses). The one push is overflow: a nearly full output store has a worker haul the
  excess to the nearest warehouse. Stock and space are reserved for each trip.
- **Fields:** sow, grow and harvest on timers (no seasons until Phase 8), staffed by the
  idle workers present. A full store pauses the harvest.
- **Producers:** a recipe from the unitdef; work advances with the number of idle workers,
  so staffing sets the pace. A worker on a supply errand is not working.
- **Orders:** refusals are detected by the command gadget itself rather than the return
  value of `GiveOrderToUnit`; one-off errands give up after four refusals.
- **Unitdefs:** `mill`, `bakery`, `warehouse` in `Units/Production.lua`, all on the placeholder
  model. `Docs/ART.md` says what real models need.
- **Dev:** `/luarules ind_eat <goods> <n>` stands in for the folk eating; `ind_spawn` now staffs
  what it spawns; `ind_dump` lists every store.

Not done, carried forward: timber (how trees are harvested needs the same design
discussion as non-rectangular fields), spoilage, a worker's supply errands are lost on
save/load until Phase 5, and a producer whose workplace is destroyed strands its workers.

## Phase 3: homes and demand

- A house class with residents living in it, and folk needs (food first, fuel later) that
  consume goods. This is what makes a chain matter.
- New unitdefs and models: cottage and terrace, plus a female and a child folk unit (or at
  least tint variants).

Status: done, confirmed in the engine (cottages, eating, the hunger slowdown, the labour pool).
- `cottage` (2 residents) and `terrace` (4) in `Units/Housing.lua`; residents are folk
  assigned to the home. Every 250 ticks each resident eats 1 bread; a missed meal raises the
  home's hunger (0..3), each level taking 20% off its residents' walking speed.
- Homes pull bread like producers do (`GG.SupplyInputs`), from a bakery or a warehouse. The
  `CanFetchFrom` hook lets a building restrict its sources (later: shops only).
- Every folk can have a `homeOid` (where they live and eat) and a `workplaceOid`. Hunger
  (0..3) belongs to the person; a home feeds all its residents each meal, whatever they do.
  A home's one worker is its housekeeper, who fetches the bread (until shops exist). The
  other residents start jobless and the labour pool (`Employ`, in `settlement.lua`) puts them
  into vacancies at finished buildings, nearest first. The player will later be able to
  weight or enforce allocations.
- Folk recruited by other buildings (`recruits`, a hack) have no home yet, so they do not
  eat. Planned: newcomers arrive homeless and jobless, faster when jobs are open, and move
  into free housing; new towns start with pre-spawned houses.
- Carrying is by weight: each goods has a weight (`goods.lua`) and each folk a `carryweight`
  (5), so a trip takes 1 brick or plank, 2 wheat or flour, or 5 loaves. One goods type per
  trip; mixed loads are possible later but complicate delivery.
- Selecting a building lists its workers (a home lists residents, hunger and jobs) via
  `cmd_distIcon.lua`, a stop-gap until Phase 4.
- Models `res_cottage.s3o` and `res_terrace.s3o` (made from the yard's model, centred on their
  origin) are in use, both on a 4 x 6 footprint; the terrace is the cottage with taller walls.
  No textures or UVs yet.
- Deferred: starvation, disease vulnerability, residents getting fed up and leaving, shops,
  other needs (fuel).
- `ind_dump` lists each home's residents with hunger, job and max speed.

## Phase 4: RmlUi HUD

- A goods panel, a build menu and a building info panel.
- New art: build pics for each unit in `UnitPics`, plus icons.

## Phase 5: save/load completion

- Respawn units, rebind them to their objects (`State.Bind`), resume tasks and write the file.
  Cheaper to do now, before there is much content.
- Check first whether Recoil's savegame callin suits this or whether we need file I/O of our own.

Status: first pass written (`game_saveload.lua`), passing in the stub engine, NOT yet tried in
Recoil.
- `/luarules ind_save [name]` and `ind_load [name]` keep the game in memory: quick save and
  load for testing. Loading destroys the units of the old game, makes the new ones from the
  objects (folk where they stood, sites with their build progress), clears pending
  `GG.Delay` calls and trip reservations, and next frame gives each worker on a task the step
  it was on again.
- `gadget:Save(zip)` / `gadget:Load(zip)` write and read the same text as `industry.lua` in an
  engine savegame (`/save <name>`, `/reloadgame <name>`, or start the engine on `Saves/<name>.ssf`; there is no `/load` or `/loadgame`). `/save` is confirmed to write a file; loading it is untried. The wiki calls Save unsynced, but
  the state lives in the synced half, so if `/save` says nothing the hook is not reaching it.
- Not saved: which way a unit faces (folk), anything a gadget keeps in local tables, and a
  worker's progress through a step (it starts the step again). A worker part-way through a
  field furrow is untested.

## Phase 6: transport

- Roads first. Spike how a road changes folk speed before committing to a design.
- Then canals and boats, then rail.
- New unitdefs and models: road pieces, canal segments, a lock, bridges, track pieces
  (straight, curve, points), a locomotive and wagons, and a wharf or station. Boats and the
  aqueduct already exist.

## Phase 7: composite sites

- Placement rules for multi-part industrial sites. Decide first between `buildingMask` and
  Lua-side placement validation. (Fields now use the mask to keep buildings off, see
  `production_fields.lua`: it is per map square, and Lua can set but not read it.)
- New unitdefs and models: a few sub-buildings (for example a mill with a wheel, a yard and a
  chimney) so the placement rules can be tested.

## Phase 8: time and money

- Calendar and seasons (fields need them), a treasury, and the external-trade stub (the
  ledger).

## Phase 9: multiple towns

- Spring restarts between towns, with trade routes linking them.
- The only phase that needs a second map.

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
  `capacity`. Transfers are all-or-nothing and never create goods.
- A refused task step (yard out of stock, site full) is retried every 30 frames while the
  worker is still on the task.
- Abandoned deliveries: leftover cargo is deposited at the workplace on arrival. A worker
  that dies mid-task releases its reservation and its place in the task is refilled. The
  load it was carrying is lost.
- `game_resources.lua` removed.

Carried into later phases: delivery is still hard-wired to bricks (`TODO` in `cmd_deliver`);
a delivery to a storage target does not reserve space for loads still on their way;
a dead worker is not replaced by a new one; retries never give up.

## Phase 2: first production chain

- A producer building class: inputs to outputs over time, staffed by workers.
- Suggested chain: wheat field, mill, bakery. Or timber, sawmill, which also feeds construction.
- New unitdefs: one per stage (mill, bakery, woodcutter's hut).
- New models: the same number. Recoloured blockouts are enough to test.
- New features: a tree feature def and model if timber is chosen, since harvesting from the
  map needs resource nodes.

## Phase 3: homes and demand

- A house class with residents living in it, and folk needs (food first, fuel later) that
  consume goods. This is what makes a chain matter.
- New unitdefs and models: cottage and terrace, plus a female and a child folk unit (or at
  least tint variants).

## Phase 4: RmlUi HUD

- A goods panel, a build menu and a building info panel.
- New art: build pics for each unit in `UnitPics`, plus icons.

## Phase 5: save/load completion

- Respawn units, rebind them to their objects (`State.Bind`), resume tasks and write the file.
  Cheaper to do now, before there is much content.
- Check first whether Recoil's savegame callin suits this or whether we need file I/O of our own.

## Phase 6: transport

- Roads first. Spike how a road changes folk speed before committing to a design.
- Then canals and boats, then rail.
- New unitdefs and models: road pieces, canal segments, a lock, bridges, track pieces
  (straight, curve, points), a locomotive and wagons, and a wharf or station. Boats and the
  aqueduct already exist.

## Phase 7: composite sites

- Placement rules for multi-part industrial sites. Decide first between `buildingMask` and
  Lua-side placement validation.
- New unitdefs and models: a few sub-buildings (for example a mill with a wheel, a yard and a
  chimney) so the placement rules can be tested.

## Phase 8: time and money

- Calendar and seasons (fields need them), a treasury, and the external-trade stub (the
  ledger).

## Phase 9: multiple towns

- Spring restarts between towns, with trade routes linking them.
- The only phase that needs a second map.

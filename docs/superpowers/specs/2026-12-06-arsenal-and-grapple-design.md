# Arc pistol on key 2, weapon upgrade tree, grappling hook

Date: 2026-12-06. Requested by Joshua in the project chat.

## Why

Joshua could not find the gun (it only fired with Q and had no visible model or
slot). He wants the gun to be "just button number 2", with its own upgrade tree.
He also wants a grappling hook: look at something, fire, get pulled exactly
there; fire again to let go. It should be craftable early, as an alternative to
flying up a mountain with the jetpack.

## Goals

- Key 2 draws the arc pistol. It is visible in the hand and named in the HUD
  with its ammo. Left click fires; holding fires at the fire rate. Q still
  quick-fires from any slot.
- A real weapon upgrade tree (branch "Weapons") with damage, fire rate,
  magazine, reload, range and special effects.
- A grappling hook (key G) that is fabricated early in the Workshop and has a
  field guide entry and a couple of upgrades.

## Non-goals

- New creatures or bosses. The research tree UI itself (another thread owns it,
  including double-click buying and sell-all on S).
- Building/crafting expansion (another thread).

## Anti-goals

- Breaking muscle memory without telling the player: help text, field guide
  and HUD cues must show the new keys.
- A hook that flings the player through rock or leaves them stuck inside it.

## Approaches considered

1. **Insert "pistol" into the SLOTS array at index 1** (all later slots shift).
   Clean in theory, but every hard-coded slot index in frontier.gd moves and the
   building thread is editing the same array. High conflict risk.
2. **A drawn-weapon flag on top of slot 0 (chosen).** Key 2 sets `armed` and
   slot 0; any other slot key clears it. Keys 3–8 map to the old slots 1–6
   (charge 3, panels 4–7, bore 8). Saves are unaffected. Small diff.
3. **Make the gun a separate always-on Q weapon with a HUD badge only.** Keeps
   the "where is it?" problem; Joshua asked for a number key.

Grapple: hold-to-reel rope physics with swinging was considered, but Joshua
asked to be taken "exactly to where that is", so the hook reels in a straight
line and then hangs at the point until released. Pressing G again or jumping
(Space) lets go.

## Design

### Arc pistol
- `armed` flag in frontier.gd. Key 1 holsters, 2 draws, 3 charge, 4–7 starter
  panels, 8 bore. B palette picks still work (they set a non-zero slot).
- Magazine: `pistol_capacity` (base 10), `pistol_reload` (base 1.4 s). Empty
  magazine reloads automatically; R reloads while the pistol is drawn.
- HUD tool line: `Arc pistol · 7/10` or `Arc pistol · reloading`. Cue:
  `Left click fire · R reload · 1 pick`.
- Procedural pistol model in the hand (bronze frame, steel barrel, glowing
  turquoise coil, matching the Fieldworks rig materials) with recoil kick.
- Special stats: `pistol_chain` (arc jumps to N more creatures within 6 m),
  `pistol_stun` (seconds a hit freezes a creature), `pistol_bore` (shots that
  hit rock carve a small pocket and collect its ore), `pistol_bounty` (extra
  bounty fraction).

### Weapons upgrade tree (branch "Weapons")
Existing arc pistol nodes move to "Weapons" (ids unchanged). New nodes, each
with a clear early to late path:

| id | name | level | effect | needs |
|---|---|---|---|---|
| extended_cell | Extended charge cell | 2 | +6 magazine | – |
| focusing_barrel | Focusing barrel | 3 | +8 m range | arc_pistol_tuning |
| quick_cradle | Quick-swap cradle | 3 | −0.4 s reload | extended_cell |
| stun_coils | Stun coils | 4 | hits freeze creatures 0.7 s | arc_pistol_tuning |
| trophy_rig | Trophy rig | 4 | +50% creature bounty | stun_coils |
| chain_arc | Chain arc | 6 | arc jumps to 1 more creature | arc_capacitor |
| drum_cell | Drum cell | 7 | +12 magazine, −0.3 s reload | quick_cradle |
| rock_splitter | Rock-splitter rounds | 8 | shots carve 1 m pockets of rock | focusing_barrel |
| forked_lightning | Forked lightning | 10 | arc jumps to 2 more creatures | chain_arc, stun_coils |
| seismic_rounds | Seismic rounds | 12 | +0.6 m rock pocket | rock_splitter, arc_lance |
| overcharge | Overcharged coils | 13 | +20 damage, +1 shot/s | arc_lance, drum_cell |

Until the new tree UI lands, a one-line mapping shows "Weapons" inside the
existing Destruction tab.

### Grappling hook
- Workshop recipe `grapple` (Grapple launcher): level 1 (required: research alone does not give a hook), 8 basalt, 4 iron,
  2 copper; permanent equipment. Grants `grapple_range` 26 m and
  `grapple_speed` 15 m/s.
- Research in Character Mobility: `grapple_winch` (+7 m/s reel, level 3),
  `long_line` (+14 m range, level 5).
- G fires along the view (terrain and structures). Too far or no hit: a notice
  and nothing else. Hit: a rope and claw appear, the player reels straight to
  the point (offset off the surface so they stand on a ledge), then hangs there
  with no gravity. G again or Space releases. The anchor is stored relative to
  the body centre so orbiting worlds don't break it. If reeling stalls on an
  obstacle for 0.35 s the player hangs where they are.
- Disabled on the station deck, in the hovercraft and in the shuttle.
- Field guide entry and help text.

## Left to the builder
Exact model shapes, sound choices from the existing sound bank, tracer colours.

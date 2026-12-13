# Living Worlds playtest • 0.2.0-preview.1

Start a **New expedition**. The preview has its own Windows profile in `%APPDATA%/Planet Killer Living Worlds Preview`. The older executable cannot read a new world. Older saves opened in the new code keep their terrain, layouts and machinery. The authored conveyor trial is still a layout 1 exercise.

![Vesper herd](living-worlds/wildlife-high.png)

## A first excursion

1. Walk the Vesper landing shelf. Find a herd, then watch it scatter when you excavate. Open **M → Journal** to check the species and local coordinates.
2. Look for a signal mast. Right-click a module on foot, check the shelter plan in the journal, and try a second module. A settlement pays once. Find a fossil for amber journal trim.
3. Make a manual save and mine a foundation. The unsupported module should drop and lose collision immediately. Check that a reload of the excavated state keeps the gap and an earlier manual point restores the building.
4. Inspect a vein on the live survey and dig through the stone bridge. Compare the opening on the ground and on the chart. Fly to Rime after 50% removal.
5. Change graphics presets on the same planet. Detail, weather and nearby animals change while geology, structures and discovery records stay consistent.

![Recovered frontier site](living-worlds/ruins-high.png)

## Reproduce the checks

Use Godot 4.7.2 on a clean copy with a separate test profile. The accelerated player moves directly between faces and makes menu purchases instantly. The action counts measure excavation pacing. Actual player completion times and exploration choices need human playtests.

```sh
godot --headless --path . --import
godot --headless --path . -s res://tests/smoke_test.gd
godot --headless --path . -s res://tests/bore_stress.gd
godot --headless --path . -s res://tests/belt_stress.gd
godot --headless --fixed-fps 60 --path . -s res://tests/campaign_run.gd -- 15731
godot --headless --fixed-fps 60 --path . -s res://tests/campaign_run.gd -- 15731 --invest
godot --headless --fixed-fps 60 --path . -s res://tests/campaign_run.gd -- 15731 --drills --invest
godot --windowed --audio-driver Dummy --path . -s res://tests/living_benchmark.gd -- <absolute-output-directory>
```

## Results

Godot 4.7.2 clean import and 996 smoke checks passed with zero failures. The Windows ZIP passed all three SHA-256 comparisons, a headless start and a 90-frame Forward+ launch after extraction.

All nine worlds, the atlas, breakup and resume passed on seven routes. Repeat the investment run with seeds 7, 32918, 482211 and 2000000000 for the full set. On 15731 the mixed run took 150 actions against 138 on the progression branch (+8.7%). The invested drill run took 2,172 against 2,071 (+4.9%). That run required 409 sales versus 329 before the expansion. Players who want fewer interruptions should test the larger pack recipes alongside freight expansion.

The combined bore stress passed 71 checks. Straight, zigzag, spiral and open pit delivered 56, 123, 140 and 952 units in the trial. Both 24-rig fleets finished three pits and 21 shafts. The layout 3 fleet accounted for 12,112 whole units including 9,651 loose, plus mineral fractions. Its busiest accelerated step took 69.4 ms, and 95% were at or below 14.9 ms. Conveyor tests included an hour of mixed simulation and 600 fittings. All 19,200 units reached storage through 17 reloads.

The GPU test uses a 1920×1080 render target independent of desktop DPI, 48 warm-up frames and 240 timed frames per preset. It pans across Vesper with the live HUD. VSync is off. Low runs the 3D scene at 75% scale with up to 8 animals. High uses 100% scale and up to 24. With the campaign and stress tests stopped, the RTX 5070 Ti Laptop GPU averaged 374.5 FPS on Low and 240.0 FPS on High. The 95th-percentile frame intervals were 8.74 ms and 10.34 ms respectively. This measures a short surface sweep on one laptop. A large visible factory, lower-end PCs and sustained thermal behavior still need testing.

## Why 0.75 m

An isolated 0.50 m experiment changed the grid spacing only. The median of three serial headless builds per body on seed 15731 included density, surface nets and collision. Vesper took 0.73 s at 0.75 m and 2.23 s at 0.50 m. Ilyra took 2.11 s and 6.66 s respectively. The finer Ilyra had 3,176,523 samples versus 970,299. These are relative measurements under concurrent QA load, excluding dressing and GPU costs. Keep 0.50 m experimental.

## Windows packaging

Use the Windows release script with `-LivingPreview`, a fresh output directory and matching templates. The switch applies the separate profile to the staged build only. The portable ZIP includes the executable, data pack and Godot notices. Extract all three files together.

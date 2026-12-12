# Planet Killer · Windows release candidate 0.1.0-rc.1

**Decision**  Ready for a private Windows playtest. Hold public release for the checks below. No Steam build has been uploaded. The candidate uses the same local profile as the desktop development build. Close one before starting the other, and use F5 to make a manual point before switching. Back up the entire Planet Killer folder before testing upgrades.

## What to run

Extract the complete Windows ZIP and run `PlanetKiller.exe`. Keep `PlanetKiller.pck` and `GODOT-NOTICES.txt` beside it. A separate Godot install is unnecessary. The unsigned build uses Forward+ and keyboard and mouse. Its version appears on the title screen. On Windows, saves live under `%APPDATA%\Godot\app_userdata\Planet Killer\`. Include the whole folder in a backup. Solar Frontier uses `expeditions`, while Original quarry uses separate files.

## Reproduce the checks

Run in a fresh checkout with Godot 4.7.2. Use a disposable Windows profile or set APPDATA and LOCALAPPDATA to fresh temporary directories in the test process. The long runs have separate commands so normal development startup stays quick.

```powershell
godot --headless --path . --import
godot --headless --path . -s res://tests/smoke_test.gd
godot --headless --path . -s res://tests/bore_stress.gd
godot --headless --path . -s res://tests/belt_stress.gd
foreach ($seed in 7,15731,32918,482211,2000000000) {
    godot --headless --fixed-fps 60 --path . -s res://tests/campaign_run.gd -- $seed
    if ($LASTEXITCODE -ne 0) { throw "Failed seed $seed" }
}
godot --headless --fixed-fps 60 --path . -s res://tests/campaign_run.gd -- 15731 --drills
```

Check each exit code and log. A script error, missing PASS or failure blocks release. Any lost minerals, bypassed landing permit, stuck tool, duplicated reward or unsaved progress needs investigation even if the process exits normally.

## What the trials established

| Test | Observed on this Windows PC |
| --- | --- |
| Clean import and smoke test | Godot 4.7.2 passed 939 checks. The Windows ZIP round-tripped through extraction, SHA-256 verification and a 90-frame Vulkan startup with all nine worlds. |
| Nine-world campaign | Five seeds plus a second pass on 15731 with picks and powered drills. All six reached the atlas, nine exposed cores, nine breakups and a reopened final record. Four disk round trips per run include an active transfer. |
| Mining volume | The six expeditions removed 891,955 solid samples in 2,711 successful cuts. The run without charges took 2,071 cuts. |
| Working bore lines | Straight, zigzag, spiral and open pit delivered 56, 123, 140 and 952 units on the authored trial site. Tests block the depot and reload cargo in transit. |
| Fleet | 24 upgraded rigs on nine worlds with inherited permits. Three pits completed and 21 shafts stopped at the core boundary. The accounting matched all 11,734 mined units by mineral, including 9,234 loose. |
| Long lines | 12 lines of 48 belts with 24 preloaded hoppers, 600 fittings and up to 1,152 simultaneous parcels. All 19,200 units arrived with correct delivery credit through 17 reloads and two minutes of blocked storage. |
| Mixed freight | One simulated hour of merged, filtered and manually fed traffic, with moving sites and broken lines. The checks accounted for 27,104 fresh deliveries, 1,600 backpack deliveries and 30 salvage units. |
| CPU profiles | Worst machinery update in a synchronized four-second start fell from 444.7 ms to 15.6 ms. The whole mixed-step fleet run reached 44.8 ms on a 100 ms simulation step. The large network's 95th percentile update during the initial 60 Hz window fell from 3.28 ms to 1.85 ms. These are individual headless samples and vary with load. |

The bot moves directly between exposed faces and calls real menu transactions immediately. It exercises collisions, cooldowns, costs, travel, progress gates and saves. It does not measure walking, player decision time, graphical frame rate or how easy the UI is to learn. The two large logistics fixtures isolate throughput from supply by using preloaded hoppers. The four smaller lines test actual terrain through to delivery.

## Before offering it for sale

1. **Player experience.** Have first-time players start without coaching, finish Vesper and build a line. Record time to first freight and first flight. The automated runs earned large balances quickly. Compare a charge-heavy path to powered tools before changing prices. Run a full campaign at player speed, including interrupted sessions and the credits record.
2. **Hardware.** Test the standalone depot on another Windows installation, a lower-end GPU and the intended minimum hardware. Measure sustained frame times, RAM and video memory on a large visible factory. Test screen sizes, fullscreen toggling, pause, focus changes, sleep, low disk space, and quit with active machinery. The recorded Vulkan startup used an RTX 5070 Ti Laptop GPU. Do not infer minimum requirements from it.
3. **Upgrades.** Restore a copy of a prior save on a clean install. Compare playtime, terrain, freight, loose ore, research and expedition history after a restart. Keep a separate copy before any downgrade. Check the exported Original quarry route too.
4. **Product and account.** Confirm the game's public name, rights to all assets and audio, developer and publisher credits, support address, price, territories and launch window. Complete [Steamworks onboarding](https://partner.steamgames.com/doc/gettingstarted/onboarding) in the owner's account. Check the dashboard for the applicable fee and timing gates, including the public Coming Soon period.
5. **Store.** Review [the draft store text](STEAM_STORE_DRAFT.md), the [Early Access rules](https://partner.steamgames.com/doc/store/earlyaccess) and the [Content Survey](https://partner.steamgames.com/doc/gettingstarted/contentsurvey). Supply accurate ratings and AI disclosures. Verify the seven gameplay screenshots, trailer, capsules, icons and library logo placement against Valve's [store](https://partner.steamgames.com/doc/store/assets/standard), [library](https://partner.steamgames.com/doc/store/assets/libraryassets), [icon](https://partner.steamgames.com/doc/store/assets/community) and [trailer](https://partner.steamgames.com/doc/store/trailer) instructions.
6. **Distribution.** Configure the actual Windows depot and launch action, run a SteamPipe preview, inspect the mapped files and install through a private branch. Test first launch, update, offline restart, rollback and uninstall with a backed-up profile. Keep the previous known-good Steam build ID. Complete the separate [store and build reviews](https://partner.steamgames.com/doc/store/review_process) before the owner makes a release decision.

## Build and SteamPipe

Use a new output path and the matching official [Godot 4.7.2 templates](https://godotengine.org/download/archive/4.7.2-stable/). The Windows script stages only game directories, isolates its test profile, includes [engine and third-party notices](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html), boots the exported application and writes a ZIP and SHA-256 list. Run it in its own PowerShell process.

```powershell
pwsh -NoProfile -File tools/release/build-windows.ps1 -Godot $GodotConsole -Templates $TemplateDirectory -Output $NewBuildDirectory
pwsh -NoProfile -File tools/release/steam-preview.ps1 -AppId $SteamAppId -DepotId $WindowsDepotId -Build $NewBuildDirectory
```

Set those variables to the local console executable, template folder, fresh absolute output path and assigned Steam IDs. Only `content` belongs in the Windows depot. Set the Windows launcher to `PlanetKiller.exe` with no additional options. The preview generator verifies the three files and writes a [SteamPipe](https://partner.steamgames.com/doc/sdk/uploading) VDF with Preview enabled and no live branch. It neither logs in nor uploads. Use the authorized SDK and a private test branch for actual distribution. Keep credentials, release logs, test profiles and IDs outside Git. Steam Cloud, achievements, Workshop integration and controller support are unverified and should stay off the listing.

## Recreate the media

Use a disposable graphical copy. Run `tools/release/store-art.gd` with the absolute output folder after `--`. It draws the title in the game font and uses the real Cinder breakup scene. For video, set the **copy's** viewport to 1920 × 1080 before import so Movie Maker records at native resolution. Run with `--fixed-fps 30 --write-movie <full-path>/run.avi -s res://tools/release/capture.gd -- <absolute-output-directory>`. The script stages equipment and travel for actual gameplay shots. Run `tools/release/trailer.ps1` with `-Recording` and `-Output` paths, and FFmpeg and FFprobe on PATH. Review every cut and the stereo mix before submission. The final title screen, survey and breakup are trailer shots. Use gameplay frames for store screenshots.

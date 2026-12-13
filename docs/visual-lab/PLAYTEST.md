# Planet Killer Visual Lab

Double-click **Planet Killer Visual Lab** on Josh's Windows desktop. **Play Codex** opens the amber-and-ivory Fieldworks edition. **Play Claude** opens the indigo-and-silver Night Observatory edition. **Play Original** opens the shared gameplay baseline. Choose **Refresh versions** to load the latest published revisions from GitHub.

The separate **Planet Killer - Fieldworks (Codex)** desktop script follows the selected Fieldworks industry branch. From its title, choose **New conveyor trial** to try a complete working factory. Like other Lab launches, this script uses a fresh test profile each time. **Planet Killer** on the desktop uses the regular expedition library for ongoing play.

Both editions have pull requests with screenshots and test results. [Fieldworks #10](https://github.com/Joshs-DevAcc/PlanetKiller/pull/10) · [Night Observatory #11](https://github.com/Joshs-DevAcc/PlanetKiller/pull/11)

For a hybrid, choose the source of the **interface**, **tool models**, **animation** and **world graphics** separately, then click **Play my mix**. The chooser remembers those selections. **Copy my choices** includes the versions you reviewed. Send that text to the project chat when you want them integrated into the main game. The regular Planet Killer shortcut continues to open the gameplay build.

## A five-minute comparison

1. Choose **Continue** on the title screen. Every launch has its own fresh **Field survey 15731** expedition, docked at the station with all nine tools available.
2. Open the skill tree, zoom out, then select an upgrade. Look for the prerequisite and the purchase button. Compare how easily you can read both.
3. From the station, open **Star chart**, select **Vesper**, then choose **Deploy to Vesper**. Mine once with the pick, walk a few steps, then switch to a powered head through the workshop. Canopy is also available in this sample. Compare what the model and motion tell you about when the tool makes contact.
4. Inspect a freshly cut wall, open the star chart and walk the station deck. Compare mineral readability and the difference between exposed rock and undisturbed surfaces.
5. Close the game. Try the same route with the other edition or a custom mix. Launching again restores the common starting conditions in a new preview profile. Normal expeditions live in your regular game.

## Reuse the chosen pieces

Both candidates start from the published industrial-expeditions build at `ee354b0ad4edbb0e53499876f02e965b3461ce37`. Each artist publishes four sets of single-category commits under `docs/visual-lab/layers.json`. The preview launcher replays your chosen categories in a private Git index and opens the exported game in a separate folder. If the chosen patches conflict, it reports the category so the integration can be resolved in a review branch.

To adopt a preferred mix, use the copied edition revisions to look up the exact four commit lists. On a new integration branch from the accepted gameplay build, apply those commits in UI, models, motion and world order, then import and run the normal smoke suite before opening a PR. Individual designs within a category can also be named in the project chat, for example “Codex drill housing with Claude's visor HUD.”

[Claude's complete assignment](../../tools/visual-lab/CLAUDE_PROMPT.md) · [Codex art direction](../ART_DIRECTION.md)

## Install on another Windows checkout

From the repository root in PowerShell, run the following with your Godot console executable. The installer puts **Planet Killer Visual Lab** on your desktop.

```powershell
.\tools\visual-lab\install.ps1 -Godot 'C:\path\to\Godot_v4.7.2-stable_win64_console.exe'
```

The local Git checkout supplies the remote branches and comparison baseline. Preview builds and separate save profiles live under `%LOCALAPPDATA%\PlanetKillerVisualLab\Cache` by default. The game is stock Godot 4, and the Windows chooser requires Git for Windows and PowerShell 5.1 or newer.


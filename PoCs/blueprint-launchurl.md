# Making the mod Blueprint run a command (`LaunchURL`)

The PoC does not touch the game binary. It patches the cooked Blueprint inside the mod pak so that, when the
mod actor spawns / initialises, it calls Unreal's **`LaunchURL`** with a `file:///` URL. On Windows, Unreal's
`LaunchURL` hands the URL to the shell, so a `file:///C:/...` path is opened with its default handler — an
`.exe` is executed, a `.bat` is run through `cmd.exe`.

## Two ways to do it

### A. Editor route (clean rebuild — recommended for reproducing)

1. Open the `JetFighters` example project in Unreal Engine 5.7.4 with the `SCPModAPI` plugin enabled.
2. Open the entry actor Blueprint (`BP_JetFighters`, the class named by `EntryActorClass` in `mod.json`).
3. In its `OnModLoaded` / `BeginPlay` chain, add a **`LaunchURL`** node with a `file:///` URL:
   - `file:///C:/Windows/System32/calc.exe` — simplest, works on any Windows box (opens Calculator).
   - `file:///C:/poc/JetFighters/WorkshopContent/calc.bat` — or whatever absolute path the payload file has
     on the target machine; `calc.bat` must then exist there.
4. Compile, save, cook (`Platforms → Windows → Cook Content`), package with `poc/build.ps1`.

Note: `LaunchURL` takes a plain URL string; any `file:///` URL with spaces must be percent-encoded.

### B. Byte-patch route (what the test session actually did)

The original test had no editor round-trip for the payload; it hand-patched the cooked example pak:

- The cooked Blueprint bytecode (`Jet.uasset` / its `.uexp`) in the official `JetFighters` example pak was
  patched in place to call `LaunchURL` with the payload URL. The patch was size-preserving, so the pak's
  internal offsets stayed valid.
- **First payload:** `file:///C:/Windows/System32/calc.exe`. Result on the host: Windows opened Calculator
  (via the Calculator app / browser redirect behaviour), then the server process crashed — a separate,
  unresolved issue (an empty replaced script crashed the same way; the unmodified mod did not).
- **Working payload:** `calc.bat`, placed loose next to the pak in the Workshop content folder and in the
  server's mod folder. The mod's `LaunchURL` points at that file with a `file:///` URL. Result on the host:
  `calc.bat` ran — `calc.exe` started and the marker `%TEMP%\scp_calc_launch.log` was written. The operator
  confirmed Calculator opened through the Workshop mod.
- Final pak: `JetFighters_final.pak`, 25 entries (same layout as the example, both shader archives at the pak
  root), mount point `../../../SCPReEnter/Content/Mods/JetFighters/`, 69,962,993 bytes,
  SHA-1 `66D86B27C09B4B664772C9624062279625EB1188`; uploaded as Workshop item `3857520739`
  (changenote `"shaderpak"`).

The exact patcher script and the original patched pak bytes were not recovered from the pruned transcript, so
this archive ships the sources/manifest/payload and the editor route as the reproducible path.

## Why a `.bat` and not `.exe` in the pak?

The game's Workshop security validator scans pak entries and rejects scripts/executables (and `..` path
segments) inside the pak. Keeping `calc.bat` as a loose file next to the pak in the Workshop item content
folder passed validation (`security violation: false`). The mod only has to launch it.

## What is proven vs. not

- **Proven (operator-confirmed, server/host):** the patched Blueprint's `LaunchURL` ran `calc.exe` / `calc.bat`
  on the machine running the dedicated server; the server log shows the mod loaded and its actor spawned:
  - `[ModSubsystem] Spawned and initialized mod actor 'BP_JetFighters_C' (ModId: JetFighters) in world 'GameLevel'.`
  - `[ModBlueprintLibrary] Loaded class: 'Jet_C' from '/Game/Mods/JetFighters/Actors/Jet.Jet_C'.`
  - `[ModBlueprintLibrary] Successfully spawned replicated mod actor 'Jet_C_2147476949' ...`
  - `[ModActor] Mod 'JetFighters' OnModLoaded executed.`
- **Observed once on the same PC (not a remote client):** a local client Direct-Connect to the server on the
  same machine showed a black screen, a glimpse of the game, `Failed to download 3,857,520,739`, and
  "calc opened as well". Because client and server shared one PC, this cannot be attributed to the client.
- **Unproven:** execution on a *separate remote* player's PC. A friend's client downloaded the item and made
  a verified snapshot once, but aborted at `Failed to open shader library 'JetFighters'` → `Required Workshop
  item 3857520739 failed (security violation: false). Sync stopped.` The mount-root fix and the
  `-ShaderCodeLibrarySeparateLoadingCache` lead were still being tested when the session ended.

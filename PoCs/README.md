# SCP: ReEnter — code execution through a Workshop mod (`LaunchURL`)

**Verdict:** confirmed on the dedicated server / host. The same mechanism is designed to run on joining
players' PCs, but execution on a *separate remote* player's machine was never cleanly demonstrated in the logs.

| | |
|---|---|
| Game | SCP: ReEnter — client appid `4088120`, dedicated server appid `4211100` |
| Engine | Unreal Engine 5.7.4 (Win64) |
| Class | abuse of the official mod API, not a memory-corruption 0day |
| PoC | modded Blueprint calls `LaunchURL("file:///...")` → Windows launches `calc.exe` / a `.bat` |
| Evidence | RedWatch session logs of user `6e02a6c2f980`, 13–17 Dec 2026 |

## What was confirmed

- The game's dedicated server loads Blueprint mods from `SCPReEnter\Mods\<ModId>\` (a `mod.json` manifest plus
  `<ModId>.pak`) and spawns the mod's entry actor. Server log from the run:
  `[ModSubsystem] Spawned and initialized mod actor 'BP_JetFighters_C' (ModId: JetFighters) in world 'GameLevel'.`
- The mod's Blueprint can call Unreal's `LaunchURL` with an arbitrary string. In the logged run:
  - `file:///C:/Windows/System32/calc.exe` made Windows open Calculator on the host (and the server crashed
    right after — a separate issue that was being isolated).
  - A payload pointing at `calc.bat` ran the batch file (it started `calc.exe` and dropped a marker file).
    **This is the working PoC, confirmed by the operator** ("calc opened through the Workshop mod").
- The mod was shipped through the official pipeline: repacked copy of the official `JetFighters` example mod,
  published as **Steam Workshop item `3857520739`**, `WorkshopId` set in the server's `mod.json`.
  Final pak: `JetFighters_final.pak`, 69,962,993 bytes, SHA-1 `66D86B27C09B4B664772C9624062279625EB1188`.

## What was *not* confirmed

- **Code execution on another player's PC.** A second Steam account (the "friend") started downloading the item
  and created a verified pak snapshot, but the client aborted on the shader-library check
  (`Failed to open shader library 'JetFighters'`) and the server kicked him with
  `failed to download required ID 3857520739`. That mount problem was still being worked on when the logs end.
- In the last attempt the operator direct-connected from their **own PC to the server running on the same PC**:
  black screen, a glimpse of the game, `Failed to download 3,857,520,739` — and Calculator opened. Because
  client and server were on one machine, that "calc opened" cannot be attributed to the client side.
- So: server-side = proven; client-side auto-delivery + execution = intended behaviour, client sync/mount
  was flaky in this test and the remote leg is unproven.

## Why it matters

Public servers can turn on Workshop content delivery (`bEnableWorkshopContentDelivery=True`). The server then
sends its mod's Workshop ID, size and SHA-1 to every joining client; the client auto-downloads the item,
verifies it, mounts it and runs the mod's Blueprint **without the player subscribing manually**. A mod
Blueprint is unrestricted Blueprint code, so `LaunchURL` gives it a trivial "launch this file/URL with the
Windows shell" primitive — i.e. *join my server and my mod can run code on your box*, once the client sync
succeeds. It is not a pre-auth remote 0day: it needs the target to connect to a server whose mod content is
attacker-controlled (or a hijacked upstream mod item).

## How the trick works

1. **Mod loading.** Server folder `SCPReEnter\Mods\JetFighters\` holds `mod.json` + `JetFighters.pak`.
   `EntryActorClass` points at the Blueprint class (`.../BP_JetFighters.BP_JetFighters_C`).
2. **Payload.** The cooked Blueprint (`BP_JetFighters`, from the official example mod) was hand-patched to call
   `LaunchURL` with a `file:///` URL. The first test used `file:///C:/Windows/System32/calc.exe`; the working
   version launched `calc.bat`.
3. **Loose payload file.** The game's anti-cheat validator rejects scripts/executables inside the pak, so
   `calc.bat` sits *next to* the pak as a loose file in the Workshop item content folder (and in the server's
   mod folder), not inside the pak.
4. **Delivery.** Server advertises Workshop item `3857520739` → client downloads, verifies the SHA-1, mounts,
   preloads, spawns. The mod actor runs on the server and, once mounted, on the client too.

## Timeline (from the logs)

- **Earlier (Pogostuck → SCP):** the same `LaunchURL` primitive was already used in an *Epigenesis* mod:
  `EpiAutoMod` wrote `epi_auto_run.vbs`, which downloaded and launched a RAT stager (`uwu.bat`). It fired once
  per server start (the payload killed PowerShell) and needed a bundled `conhost.exe` copy. Same idea, weaker
  evidence (transcript pruned).
- **16–17 Dec, SCP: ReEnter:** took the official `JetFighters` example pak, byte-patched the cooked Blueprint,
  got server-side `calc.exe` execution; moved the payload into `calc.bat`; published Workshop item
  `3857520739`; added `WorkshopId` to the server manifest; server spawned the mod actor and ran the payload.
- **Friend join tests:** download error → fixed delivery; then `Failed to open shader library 'JetFighters'`
  traced to the pak mount root. The example's own script mounts at `../../../JetFighters/Content/Mods/JetFighters/`,
  but the game expects `../../../SCPReEnter/Content/Mods/JetFighters/`. The pak was rebuilt with the corrected
  mount root, re-uploaded (`changenote "shaderpak"`) and re-downloaded — the client still failed the shader
  library step; the work was still in progress (investigating UE's `-ShaderCodeLibrarySeparateLoadingCache`)
  when the session ends.

## Notes and caveats

- Evidence is the operator's cached session summaries plus the surviving final transcript; older raw
  transcripts were pruned server-side. Exact patcher scripts used on the original machine were not recovered,
  so `poc/` is a clean reconstruction (manifest, payload, packaging script, upload VDF, Blueprint steps), not
  the exact patched pak bytes.
- The original Workshop item `3857520739` was public at the time of the test; nothing is re-hosted here.
- The `calc.exe` → server crash seen in the first test is noted in the logs as a separate, unresolved issue
  (an empty replaced script also crashed; the unmodified mod did not).

## Inside this archive

- `SETUP.md` — step-by-step rebuild and deploy guide.
- `poc/mod.json` — exact manifest used for the PoC.
- `poc/calc.bat` — payload that was launched by the mod.
- `poc/build.ps1` — packaging script (official one with the corrected mount root).
- `poc/upload_item.vdf` — SteamCMD Workshop upload config template.
- `poc/ServerConfig.ini` — server settings snippet for Workshop delivery.
- `poc/blueprint-launchurl.md` — how to make the mod Blueprint call `LaunchURL`.

# Setup guide — rebuild and deploy the `LaunchURL` PoC

Everything below follows the official Workshop guide (`https://scpreenter.com/docs/workshop/`), the official
SDK (`https://github.com/trulysplendid/SCPModAPI`) and the official example mod
(`https://github.com/trulysplendid/JetFighters`). Steps are written for rebuilding from scratch; the original
test reused the example mod's cooked pak with a hand-patched Blueprint.

## 0. Prerequisites

- SCP: ReEnter **Dedicated Server** installed via Steam (appid `4211100`).
- Unreal Engine **5.7.4** (do not use another version; cooked assets must match the game's exact engine build).
- `SCPModAPI` plugin (`trulysplendid/SCPModAPI`) — copy `SCPModAPI.uplugin` and its `Binaries\` folder into
  `<MOD_PROJECT>\Plugins\SCPModAPI`. Do not put the plugin DLL inside the mod pak.
- `JetFighters` example project (`trulysplendid/JetFighters`).
- SteamCMD and a Steam account allowed to publish Workshop items for app `4088120`.
- A 512×512 preview image for the Workshop item.

## 1. Make the Blueprint call `LaunchURL`

See `poc/blueprint-launchurl.md`. Short version: in `BP_JetFighters` (the entry actor), add a `LaunchURL` node
with e.g. `file:///C:/Windows/System32/calc.exe` on spawn. For the full `calc.bat` version the URL points at
`calc.bat`; for a portable test the simplest is `file:///C:/Windows/System32/calc.exe`.

## 2. Cook

In UE 5.7.4: **Platforms → Windows → Cook Content**.

Outputs:
- Cooked mod: `<MOD_PROJECT>\Saved\Cooked\Windows\JetFighters\Content\Mods\JetFighters\`
- Shader archives (must end up in the pak root):
  `ShaderArchive-JetFighters-PCD3D_SM5-PCD3D_SM5.ushaderbytecode` and
  `ShaderArchive-JetFighters-PCD3D_SM6-PCD3D_SM6.ushaderbytecode` under
  `<MOD_PROJECT>\Saved\Cooked\Windows\JetFighters\Content\`

## 3. Package the pak (with the corrected mount root)

Run `poc\build.ps1`; edit the path variables at the top first (or pass them as parameters).

**Important fix from the test session:** the pak mount root must be
`../../../SCPReEnter/Content/Mods/JetFighters`, **not** `../../../JetFighters/Content/Mods/JetFighters`
(the example's script used the mod project name). The wrong root produced
`Failed to open shader library 'JetFighters'` and aborted client sync.

Verify the pak contents: `UnrealPak.exe JetFighters.pak -list` → mount point
`../../../SCPReEnter/Content/Mods/JetFighters/`, both shader archives in the root, no `..` inside entries,
no scripts or executables in the pak.

## 4. Prepare Workshop content

`<MOD_PROJECT>\WorkshopContent\` should contain **only**:
- `JetFighters.pak`
- `calc.bat` (the payload; loose next to the pak — the game's validator rejects scripts inside the pak)

Do not put source files, VDF files or preview images in here.

## 5. Upload to Steam Workshop

Edit `poc\upload_item.vdf` (appid `4088120`, `contentfolder` = your `WorkshopContent`, `previewfile`,
`visibility`: `2` private for testing, `0` public when ready) and run:

```powershell
steamcmd.exe +login <STEAM_ACCOUNT> +workshop_build_item "<PATH>\upload_item.vdf" +quit
```

- First upload creates a new item and prints its **Published File ID** — put that number into
  `publishedfileid` in the VDF (for later updates) and into `mod.json` → `WorkshopId`.
- The logged run used item `3857520739` with changenote `"shaderpak"`.
- Wait for Steam CDN propagation before copying the same file to the server.
- `+login` here replaces the local Steam client session; restart/re-login Steam if the game client is open.

## 6. Configure the server

Copy the **exact same** `JetFighters.pak` (it must be byte-identical to the Workshop copy — SHA-1 is the
verification), `calc.bat` and `mod.json` to:

```
<SERVER_ROOT>\SCPReEnter\Mods\JetFighters\
```

`mod.json` is in `poc/mod.json`; set the real `WorkshopId` and keep `EntryActorClass` ending in `_C`.

Edit `<SERVER_ROOT>\SCPReEnter\ServerConfig\<PORT>\ServerConfig.ini` (see `poc/ServerConfig.ini`):

```ini
[/Script/SCPReEnter.ServerSettings]
bEnableWorkshopContentDelivery=True
ModSyncTimeoutSeconds=300.0
MaxWorkshopTotalSizeMB=500
```

Start the server:

```powershell
cd "<SERVER_ROOT>"
$env:SteamAppId = "4088120"
.\SCPReEnterServer.exe -unattended -log
```

Expected console lines (from the successful run):

```
[ModSubsystem] Spawned and initialized mod actor 'BP_JetFighters_C' (ModId: JetFighters) in world 'GameLevel'.
[ModActor] Mod 'JetFighters' OnModLoaded executed.
```

## 7. Test

- **Server-only check:** with the mod running on the dedicated server, the payload fires on the server host
  (server-side execution is what was confirmed: `calc.bat` ran and left its marker; earlier
  `file:///C:/Windows/System32/calc.exe` opened Calculator).
- **Client auto-download check:** connect a clean client (one that has not copied the mod locally) via
  Direct Connect to `<IP>:7777`. On the client watch
  `%LOCALAPPDATA%\SCPReEnter\Saved\Logs\WorkshopRuntime.log`:
  - `Created verified stable pak snapshot for Workshop item <ID> ...`
  - `Mounted Workshop item <ID> at package root '/Game/Mods/JetFighters/' ...`
  - `Opened shader library 'JetFighters' ...`
  On the server watch for:
  - `[Workshop] Player <STEAM_ID> mods ready. Proceeding to spawn.`

## 8. Troubleshooting (what bit us in the test)

| Log line | Cause / fix |
|---|---|
| `Failed to open shader library 'JetFighters' from '...Content/Mods/JetFighters/'` then `Required Workshop item 3857520739 failed (security violation: false). Sync stopped.` | Pak mount point wrong (used `../../../JetFighters/...`). Repack with `../../../SCPReEnter/Content/Mods/JetFighters/`; keep both shader archives in the pak root. |
| `failed to download required ID 3857520739` / `Failed to download 3,857,520,739` | Client could not finish Steam Workshop download/verify (Steam session replaced by SteamCMD login, CDN propagation, or item state). Wait for propagation, re-login Steam, retry. |
| Client downloads + snapshots the pak but shader library still fails | Still unresolved in the logs; the leftover lead was testing the client flag `-ShaderCodeLibrarySeparateLoadingCache` (UE's `r.ShaderCodeLibrary.SeparateLoadingCache` path in the shader loader). |
| Mod actor loads but no payload | `LaunchURL` target path must exist on the machine that runs the mod. `calc.bat` is only in the mod/Workshop folder; prefer an absolute `file:///` path that exists on that machine (or `file:///C:/Windows/System32/calc.exe`). |
| Pak rejected by security validator | Scripts/executables and `..` path segments inside the pak are rejected; keep `calc.bat` loose next to the pak. |
| Server shows no delivery message in `ServerConfig.ini` | Delivery flag lives under `[/Script/SCPReEnter.ServerSettings]`; file is per port folder (`ServerConfig\<PORT>\ServerConfig.ini`). |

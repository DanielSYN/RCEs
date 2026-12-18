# ==========================================
# SCP: ReEnter Mod Packaging Script (corrected mount root)
# Adapted from the official JetFighters build.ps1.
# Change: pak mount root uses the GAME project name (SCPReEnter), not the mod project name (JetFighters).
# ==========================================
param(
    [string]$ModProject  = 'C:\poc\JetFighters',
    [string]$ModEngine   = 'C:\UE_5.7',
    [string]$ProjectName = 'JetFighters',   # cook output folder + ShaderArchive-<name> prefix
    [string]$ModId       = 'JetFighters',
    [string]$GameProject = 'SCPReEnter'     # game's own project name, used in the mount root
)

$CookedContent   = Join-Path $ModProject "Saved\Cooked\Windows\$ProjectName\Content"
$CookedMod       = Join-Path $CookedContent "Mods\$ModId"
$WorkshopContent = Join-Path $ModProject 'WorkshopContent'
$PakFile         = Join-Path $WorkshopContent "$ModId.pak"
$ResponseFile    = Join-Path $ModProject 'pak_list.txt'
$PakMount        = "../../../$GameProject/Content/Mods/$ModId"

New-Item -ItemType Directory -Force -Path $WorkshopContent | Out-Null

$CookedFiles = Get-ChildItem -Path $CookedMod -Recurse -File
$PakEntries = [System.Collections.Generic.List[string]]::new()

foreach ($File in $CookedFiles) {
    $RelativePath = $File.FullName.Substring($CookedMod.Length).TrimStart('\', '/').Replace('\', '/')
    $PakEntries.Add(('"{0}" "{1}/{2}"' -f $File.FullName, $PakMount, $RelativePath))
}

# Required shader bytecode libraries, stored in the pak root.
$ShaderSM5 = Join-Path $CookedContent "ShaderArchive-$ProjectName-PCD3D_SM5-PCD3D_SM5.ushaderbytecode"
if (Test-Path $ShaderSM5) {
    $PakEntries.Add(('"{0}" "{1}/ShaderArchive-{2}-PCD3D_SM5-PCD3D_SM5.ushaderbytecode"' -f $ShaderSM5, $PakMount, $ProjectName))
} else { Write-Warning "Missing $ShaderSM5" }

$ShaderSM6 = Join-Path $CookedContent "ShaderArchive-$ProjectName-PCD3D_SM6-PCD3D_SM6.ushaderbytecode"
if (Test-Path $ShaderSM6) {
    $PakEntries.Add(('"{0}" "{1}/ShaderArchive-{2}-PCD3D_SM6-PCD3D_SM6.ushaderbytecode"' -f $ShaderSM6, $PakMount, $ProjectName))
} else { Write-Warning "Missing $ShaderSM6" }

$PakEntries | Set-Content -LiteralPath $ResponseFile -Encoding ascii

if (Test-Path $PakFile) { Remove-Item $PakFile -Force }
& "$ModEngine\Engine\Binaries\Win64\UnrealPak.exe" $PakFile "-create=$ResponseFile"
& "$ModEngine\Engine\Binaries\Win64\UnrealPak.exe" $PakFile -list

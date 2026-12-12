# Generate a local SteamPipe preview only. No login, upload or branch changes.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateRange(1,4294967295)][long]$AppId,
    [Parameter(Mandatory)][ValidateRange(1,4294967295)][long]$DepotId,
    [Parameter(Mandatory)][string]$Build
)
$ErrorActionPreference = 'Stop'
$dir = (Resolve-Path -LiteralPath $Build).Path
$files = @('PlanetKiller.exe','PlanetKiller.pck','GODOT-NOTICES.txt')
$hashes = Get-Content -LiteralPath "$dir/SHA256SUMS.txt"
foreach ($file in $files) {
    $sha = (Get-FileHash -Algorithm SHA256 -LiteralPath "$dir/content/$file").Hash
    if ("$sha  $file" -notin $hashes) { throw "Unverified file $file" }
}
$maps = foreach ($file in $files) {
    '            "FileMapping" { "LocalPath" "' + $file + '" "DepotPath" "." "Recursive" "0" }'
}
$preview = @(
    '"AppBuild"'
    '{'
    ('    "AppID" "' + $AppId + '"')
    '    "Desc" "Planet Killer Windows candidate"'
    '    "Preview" "1"'
    '    "ContentRoot" "content"'
    '    "BuildOutput" "steam-output"'
    '    "Depots"'
    '    {'
    ('        "' + $DepotId + '"')
    '        {'
    $maps
    '        }'
    '    }'
    '}'
)
New-Item -ItemType Directory -Path "$dir/steam-output" -Force | Out-Null
$preview | Set-Content -LiteralPath "$dir/preview.vdf" -Encoding ASCII
Write-Output "SteamPipe preview written to $dir/preview.vdf"

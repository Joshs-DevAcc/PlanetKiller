# Run in a separate PowerShell process. The staging copy never sees the player's profile.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$Output,
    [string]$Templates = (Join-Path $env:APPDATA 'Godot/export_templates/4.7.2.stable'),
    [switch]$LivingPreview
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$Godot = (Get-Command $Godot -CommandType Application).Source
$Templates = (Resolve-Path -LiteralPath $Templates).Path
$Output = [IO.Path]::GetFullPath($Output)
if (Test-Path -LiteralPath $Output) { throw 'Choose a fresh output directory. Existing builds are never overwritten.' }
if ((& $Godot --version) -notmatch '^4\.7\.2\.stable\.') { throw 'Use the Godot 4.7.2 console executable.' }
if ((Get-Content -LiteralPath "$Templates/version.txt" -Raw).Trim() -ne '4.7.2.stable') { throw 'The release templates must match Godot 4.7.2.' }
$game = Join-Path $Output 'stage'
$content = Join-Path $Output 'content'
$env:APPDATA = Join-Path $Output 'test-profile'
$env:LOCALAPPDATA = Join-Path $Output 'test-local'
$templateDir = Join-Path $env:APPDATA 'Godot/export_templates/4.7.2.stable'
New-Item -ItemType Directory -Path $game,$content,$templateDir,$env:LOCALAPPDATA | Out-Null
Copy-Item -LiteralPath "$Templates/windows_release_x86_64.exe","$Templates/version.txt" -Destination $templateDir
# A clean allowlist keeps docs, captures, QA, SteamPipe and developer metadata out of the depot.
foreach ($entry in 'art','scenes','scripts','shaders','solar','project.godot','export_presets.cfg') {
    Copy-Item -LiteralPath (Join-Path $root $entry) -Destination $game -Recurse -Exclude '*_checks.gd','*_checks.gd.uid'
}
if ($LivingPreview) {
    # Persist the separate user:// directory in the exported project, so even
    # double-clicking the unpacked EXE cannot discover or migrate retail saves.
    $projectFile = Join-Path $game 'project.godot'
    $projectText = [IO.File]::ReadAllText($projectFile)
    if ($projectText -notmatch '(?m)^\[application\]\s*$' -or $projectText -match '(?m)^config/(use_custom_user_dir|custom_user_dir_name)=') {
        throw 'Check the staged project profile settings before exporting a preview.'
    }
    $profile = @(
        '[application]'
        'config/use_custom_user_dir=true'
        'config/custom_user_dir_name="Planet Killer Living Worlds Preview"'
    ) -join "`n"
    [IO.File]::WriteAllText($projectFile, $projectText.Replace('[application]', $profile))
}
function Invoke-GameBuildStep([string]$Step, [string[]]$Options) {
    $log = Join-Path $Output "$Step.log"
    & $Godot --headless --path $game @Options *> $log
    if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR:|ERROR:|Parse Error:|Failed to load' -Quiet)) {
        Get-Content -LiteralPath $log -Tail 24
        throw "$Step failed. Inspect $log"
    }
}
Invoke-GameBuildStep 'import' @('--import')
Invoke-GameBuildStep 'notices' @('-s',"$PSScriptRoot/notices.gd",'--',"$content/GODOT-NOTICES.txt")
Invoke-GameBuildStep 'export' @('--export-release','Windows Desktop',"$content/PlanetKiller.exe")
$files = @('PlanetKiller.exe','PlanetKiller.pck','GODOT-NOTICES.txt')
foreach ($file in $files) {
    if ((Get-Item -LiteralPath "$content/$file").Length -lt 1024) { throw "Incomplete output $file" }
}
$unexpected = Get-ChildItem -LiteralPath $content -Force | Where-Object { $_.Name -notin $files }
if ($unexpected) { throw "Review unexpected depot contents $unexpected" }
$launchLog = Join-Path $Output 'startup.log'
$process = Start-Process -FilePath "$content/PlanetKiller.exe" -WorkingDirectory $content -WindowStyle Hidden -PassThru -ArgumentList @('--headless','--quit-after','45','--log-file',('"{0}"' -f $launchLog))
if (-not $process.WaitForExit(120000)) { throw 'Release startup timed out' }
$lines = Get-Content -LiteralPath $launchLog
$generated = @($lines -match 'System generated in \d+ ms \(layout 3\)').Count -gt 0
if ($process.ExitCode -ne 0 -or ($lines -match 'ERROR:|SCRIPT ERROR|Parse Error') -or -not $generated) {
    $lines | Select-Object -Last 20
    throw 'The exported application did not start cleanly with all nine worlds.'
}
$files | ForEach-Object {
    $hash = (Get-FileHash -LiteralPath "$content/$_" -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $_"
} | Set-Content -LiteralPath "$Output/SHA256SUMS.txt" -Encoding ASCII
Compress-Archive -Path "$content/*" -DestinationPath "$Output/PlanetKiller-win64.zip" -CompressionLevel Optimal
Write-Output "Verified nine-world Windows release in $content"

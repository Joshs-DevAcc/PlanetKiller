[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Godot,
    [string]$Repository = (Join-Path $PSScriptRoot '..\..'),
    [string]$InstallDirectory = (Join-Path $env:LOCALAPPDATA 'PlanetKillerVisualLab'),
    [string]$Desktop = [Environment]::GetFolderPath('DesktopDirectory'),
    [string]$GameplayLauncher
)

$ErrorActionPreference = 'Stop'
$gameExe = (Resolve-Path -LiteralPath $Godot).ProviderPath
$repoPath = (Resolve-Path -LiteralPath $Repository).ProviderPath
$gitExe = (Get-Command git -CommandType Application | Select-Object -First 1).Source
$repoTop = & $gitExe -C $repoPath rev-parse --show-toplevel
if ($LASTEXITCODE -ne 0) { throw 'Select a local Planet Killer Git checkout.' }
$repoPath = (Resolve-Path -LiteralPath $repoTop).ProviderPath
$dest = [IO.Path]::GetFullPath($InstallDirectory)
$null = [IO.Directory]::CreateDirectory($dest)
foreach ($file in @('start.ps1','choose.ps1','engine.ps1','seed_preview.gd','CLAUDE_PROMPT.md')) {
    $source = Join-Path $PSScriptRoot $file
    $target = Join-Path $dest $file
    if ([IO.Path]::GetFullPath($source) -ne $target) {
        Copy-Item -LiteralPath $source -Destination $target -Force
    }
}

# Josh's gameplay shortcut follows the newest remote branch. Omit art candidates
# from that one selection; allow accepted work on the development branch.
if ($GameplayLauncher) {
    $path = (Resolve-Path -LiteralPath $GameplayLauncher).ProviderPath
    $old = [IO.File]::ReadAllText($path)
    $anchor = '    $newest = $refs | Where-Object { $_ -and $_ -ne ''refs/remotes/origin/HEAD'' } | Select-Object -First 1'
    $filter = @'
    # Planet Killer Visual Lab candidates are played from the comparison shortcut.
    $newest = $refs | Where-Object {
        if (-not $_ -or $_ -eq 'refs/remotes/origin/HEAD') { return $false }
        if ($_ -match '^refs/remotes/origin/(codex/visual-|claude/visual-)') { return $false }
        if ($_ -in @('refs/remotes/origin/main','refs/remotes/origin/claude/project-thread-98ws02')) { return $true }
        & $git -C $game cat-file -e ("${_}:docs/visual-lab/layers.json") 2>$null
        return $LASTEXITCODE -ne 0
    } | Select-Object -First 1
'@
    if ($old.Contains($anchor)) {
        $tempPath = "$path.visual-lab-$([Guid]::NewGuid().ToString('N')).tmp"
        $backup = "$path.before-visual-lab-$([DateTime]::UtcNow.ToString('yyyyMMddHHmmssfff'))"
        [IO.File]::WriteAllText($tempPath,$old.Replace($anchor,$filter),[Text.UTF8Encoding]::new($false))
        [IO.File]::Replace($tempPath,$path,$backup)
    } elseif (-not $old.Contains('Planet Killer Visual Lab candidates')) {
        throw 'The gameplay launcher format has changed. Its branch selector must be checked before installing this comparison shortcut.'
    }
}

$pwsh = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$shortcutPath = Join-Path $Desktop 'Planet Killer Visual Lab.lnk'
$cachePath = Join-Path $dest 'Cache'
$startPath = Join-Path $dest 'start.ps1'
$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($shortcutPath)
$shortcut.TargetPath = $pwsh
$shortcut.Arguments = '-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Repository "{1}" -Godot "{2}" -Git "{3}" -Cache "{4}"' -f $startPath,$repoPath,$gameExe,$gitExe,$cachePath
$shortcut.WorkingDirectory = $dest
$shortcut.IconLocation = $gameExe + ',0'
$shortcut.Description = 'Play the original, compare visual editions or test a custom mix.'
$shortcut.Save()
Write-Output $shortcutPath


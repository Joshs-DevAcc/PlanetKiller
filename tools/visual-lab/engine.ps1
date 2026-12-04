# Windows PowerShell 5.1. Git child processes receive a temporary index and
# object store for mixed builds. Godot child processes receive their own profile.
$script:LabBaseline = 'ee354b0ad4edbb0e53499876f02e965b3461ce37'
$script:LabLanes = @('ui', 'models', 'motion', 'world')
$script:LabArtists = @{ Codex = 'codex/visual-fieldworks'; Claude = 'claude/visual-observatory' }
$script:LabSeedScript = Join-Path $PSScriptRoot 'seed_preview.gd'

function ConvertTo-LabArgument([string]$Value) {
    # ProcessStartInfo.ArgumentList is available in PowerShell 7. Desktop
    # PowerShell uses the Windows CRT escaping rules for quotes and final slashes.
    return '"' + (($Value -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"'
}

function Invoke-LabProcess {
    param([string]$File, [string[]]$Arguments, [string]$Directory,
        [hashtable]$Variables = @{}, [switch]$Play)
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $File
    $info.Arguments = (($Arguments | ForEach-Object { ConvertTo-LabArgument $_ }) -join ' ')
    $info.WorkingDirectory = $Directory
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    if ($Play) {
        $info.WindowStyle = [Diagnostics.ProcessWindowStyle]::Normal
    } else {
        $info.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
    }
    foreach ($key in $Variables.Keys) { $info.EnvironmentVariables[$key] = $Variables[$key] }
    $proc = [Diagnostics.Process]::Start($info)
    try {
        if ($Play) { return $proc.Id }
        $stdout = $proc.StandardOutput.ReadToEndAsync()
        $stderr = $proc.StandardError.ReadToEndAsync()
        $proc.WaitForExit()
        return [pscustomobject]@{ Code = $proc.ExitCode; Text = ($stdout.Result + [Environment]::NewLine + $stderr.Result).Trim() }
    } finally { $proc.Dispose() }
}

function Invoke-LabGit {
    param([string]$Repository, [string[]]$Arguments, [hashtable]$Variables = @{}, [switch]$Try)
    $git = Get-Command git.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($git) {
        $exe = $git.Source
    } else {
        $exe = Join-Path $env:LOCALAPPDATA 'hermes\git\cmd\git.exe'
        if (-not [IO.File]::Exists($exe)) { throw 'Git for Windows could not be found.' }
    }
    $envForGit = @{ GIT_TERMINAL_PROMPT = '0'; GCM_INTERACTIVE = 'never' }
    foreach ($key in $Variables.Keys) { $envForGit[$key] = $Variables[$key] }
    $reply = Invoke-LabProcess $exe $Arguments $Repository $envForGit
    if ($Try) { return $reply }
    if ($reply.Code -ne 0) { throw "Git $($Arguments[0]) failed. $($reply.Text)" }
    return $reply.Text
}

function Update-LabRefs {
    param([Parameter(Mandatory)][string]$Repository)
    return (Invoke-LabGit $Repository @('fetch','--prune','origin') -Try).Code -eq 0
}

function Read-LabManifest {
    param([string]$Repository, [string]$Artist, [string]$Ref)
    $tip = Invoke-LabGit $Repository @('rev-parse','--verify',($Ref + '^{commit}'))
    $json = Invoke-LabGit $Repository @('show',($tip + ':docs/visual-lab/layers.json'))
    $manifest = ConvertFrom-Json -InputObject $json -ErrorAction Stop
    if ($manifest.base -cne $script:LabBaseline -or -not $manifest.layers) {
        throw "$Artist uses a different gameplay baseline or an incomplete layer manifest."
    }
    $null = Invoke-LabGit $Repository @('merge-base','--is-ancestor',$script:LabBaseline,$tip)
    $seen = @{}
    foreach ($lane in $script:LabLanes) {
        $entries = $manifest.layers.PSObject.Properties[$lane]
        if (-not $entries -or $entries.Value -isnot [Array] -or $entries.Value.Count -eq 0) {
            throw "$Artist supplies no commit list for $lane."
        }
        foreach ($sha in $entries.Value) {
            if ($sha -isnot [string] -or $sha -cnotmatch '^[0-9a-f]{40}$' -or $seen.ContainsKey($sha) -or $sha -eq $script:LabBaseline) {
                throw "$Artist has an invalid or repeated commit in $lane."
            }
            $seen[$sha] = $true
            $null = Invoke-LabGit $Repository @('merge-base','--is-ancestor',$script:LabBaseline,$sha)
            $null = Invoke-LabGit $Repository @('merge-base','--is-ancestor',$sha,$tip)
            $parents = (Invoke-LabGit $Repository @('rev-list','--parents','-n','1',$sha)).Split(' ')
            if ($parents.Count -ne 2) { throw "$Artist lists a non-feature commit in $lane." }
        }
    }
    return [pscustomobject]@{ Tip = $tip; Layers = $manifest.layers }
}

function Read-LabArtist {
    param([string]$Repository, [string]$Artist)
    $preferred = 'refs/remotes/origin/' + $script:LabArtists[$Artist]
    try { return Read-LabManifest $Repository $Artist $preferred }
    catch {
        if ($Artist -ne 'Claude') { throw }
        $reason = $_.Exception.Message
    }
    # Cloud Claude can receive a generated branch name. Only a complete,
    # common-base manifest makes that branch eligible as a visual variant.
    $refs = (Invoke-LabGit $Repository @('for-each-ref','--format=%(refname)','refs/remotes/origin/claude/')) -split '\r?\n'
    $found = @()
    foreach ($candidate in $refs) {
        if (-not $candidate -or $candidate -eq $preferred -or $candidate -eq 'refs/remotes/origin/claude/project-thread-98ws02') { continue }
        if ((Invoke-LabGit $Repository @('cat-file','-e',($candidate + ':docs/visual-lab/layers.json')) -Try).Code -ne 0) { continue }
        try { $found += (Read-LabManifest $Repository $Artist $candidate) } catch { continue }
    }
    if ($found.Count -eq 1) { return $found[0] }
    if ($found.Count -gt 1) { throw 'Multiple Claude visual branches are ready. Publish the chosen one to claude/visual-observatory to select it.' }
    throw $reason
}

function Get-LabRevisions {
    param([Parameter(Mandatory)][string]$Repository)
    $revs = @{ Original = $null; Codex = $null; Claude = $null }
    if ((Invoke-LabGit $Repository @('cat-file','-e',($script:LabBaseline + '^{commit}')) -Try).Code -eq 0) {
        $revs.Original = $script:LabBaseline
    }
    foreach ($artist in $script:LabArtists.Keys) {
        try { $revs[$artist] = (Read-LabArtist $Repository $artist).Tip }
        catch {
            $revs[$artist] = $null
            if ($_.Exception.Message -like 'Multiple Claude visual*') { $revs['ClaudeError'] = $_.Exception.Message }
        }
    }
    return $revs
}

function Get-LabTree {
    param([string]$Repository, [Collections.IDictionary]$Picks, [hashtable]$Artists,
        [hashtable]$GitEnv, [string]$Scratch)
    $owners = @($script:LabLanes | ForEach-Object { $Picks[$_] } | Select-Object -Unique)
    if ($owners.Count -eq 1) {
        $rev = if ($owners[0] -eq 'Original') { $script:LabBaseline } else { $Artists[$owners[0]].Tip }
        return Invoke-LabGit $Repository @('rev-parse','--verify',($rev + '^{tree}'))
    }
    $null = Invoke-LabGit $Repository @('read-tree',$script:LabBaseline) $GitEnv
    $patch = Join-Path $Scratch 'layer.patch'
    foreach ($lane in $script:LabLanes) {
        $artist = $Picks[$lane]
        if ($artist -eq 'Original') { continue }
        foreach ($sha in $Artists[$artist].Layers.PSObject.Properties[$lane].Value) {
            $null = Invoke-LabGit $Repository @('diff','--binary','--full-index','--no-ext-diff','--no-textconv',('--output=' + $patch),($sha + '^'),$sha,'--') $GitEnv
            if ((Get-Item -LiteralPath $patch).Length -eq 0) { throw "$artist has an empty $lane layer." }
            try {
                $null = Invoke-LabGit $Repository @('apply','--cached','--3way','--whitespace=nowarn','--',$patch) $GitEnv
            } catch {
                throw "Cannot combine the $artist $lane layer with this selection. $($_.Exception.Message)"
            }
        }
    }
    return Invoke-LabGit $Repository @('write-tree') $GitEnv
}

function Invoke-LabGodot {
    param([string]$Godot, [string]$Directory, [string[]]$Arguments, [hashtable]$ProfileEnv,
        [string]$Log, [string]$Step)
    $reply = Invoke-LabProcess $Godot $Arguments $Directory $ProfileEnv
    [IO.File]::WriteAllText($Log,$reply.Text)
    if ($reply.Code -ne 0 -or $reply.Text -match '(?im)^\s*(SCRIPT ERROR:|ERROR:)') {
        throw "$Step failed. Read $Log for the Godot error."
    }
    return $reply.Text
}

function Start-LabGame {
    [CmdletBinding(DefaultParameterSetName='Mix')]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Godot,
        [Parameter(Mandatory)][string]$Cache,
        [Parameter(Mandatory,ParameterSetName='Mix')][Collections.IDictionary]$Picks,
        [Parameter(Mandatory,ParameterSetName='Release')][ValidatePattern('^[0-9a-f]{40}$')][string]$EditionCommit,
        [switch]$CheckOnly)
    $ErrorActionPreference = 'Stop'
    $Repository = (Get-Item -LiteralPath $Repository).FullName
    $Godot = (Get-Item -LiteralPath $Godot).FullName
    if (-not (Test-Path -LiteralPath $script:LabSeedScript -PathType Leaf)) { throw "The comparison fixture is missing from $script:LabSeedScript." }
    $artists = @{}
    if ($Picks) {
        foreach ($lane in $script:LabLanes) {
            $owner = $Picks[$lane]
            if ($owner -notin @('Original','Codex','Claude')) { throw "Choose a version for $lane." }
            if ($owner -ne 'Original' -and -not $artists.ContainsKey($owner)) {
                try { $artists[$owner] = Read-LabArtist $Repository $owner }
                catch { throw "$owner is unavailable for this comparison. $($_.Exception.Message)" }
            }
        }
    }
    $Cache = [IO.Directory]::CreateDirectory([IO.Path]::GetFullPath($Cache)).FullName
    $builds = [IO.Directory]::CreateDirectory((Join-Path $Cache 'builds')).FullName
    $profiles = [IO.Directory]::CreateDirectory((Join-Path $Cache 'sessions')).FullName
    $tag = [Guid]::NewGuid().ToString('N')
    $sessionDir = [IO.Directory]::CreateDirectory((Join-Path $profiles $tag)).FullName
    $scratchParent = [IO.Directory]::CreateDirectory((Join-Path $Cache 'staging')).FullName
    $scratch = [IO.Directory]::CreateDirectory((Join-Path $scratchParent $tag)).FullName
    $profileEnv = @{
        APPDATA = [IO.Directory]::CreateDirectory((Join-Path $sessionDir 'Roaming')).FullName
        LOCALAPPDATA = [IO.Directory]::CreateDirectory((Join-Path $sessionDir 'Local')).FullName
    }
    $lock = $null
    try {
        $objects = Invoke-LabGit $Repository @('rev-parse','--path-format=absolute','--git-path','objects')
        $gitEnv = @{
            GIT_INDEX_FILE = Join-Path $scratch 'index'
            GIT_OBJECT_DIRECTORY = [IO.Directory]::CreateDirectory((Join-Path $scratch 'objects')).FullName
            GIT_ALTERNATE_OBJECT_DIRECTORIES = $objects
        }
        if ($EditionCommit) {
            $tree = Invoke-LabGit $Repository @('rev-parse','--verify',($EditionCommit + '^{tree}'))
        } else {
            $tree = Get-LabTree $Repository $Picks $artists $gitEnv $scratch
        }
        if ($tree -cnotmatch '^[0-9a-f]{40}$') { throw 'Git did not produce a valid game tree.' }
        $version = Invoke-LabProcess $Godot @('--version') $Repository $profileEnv
        if ($version.Code -ne 0 -or $version.Text -notmatch '^4\.[\w.-]+$') { throw 'A Godot 4 executable is required.' }
        $key = $tree + '-' + $version.Text
        $build = Join-Path $builds $key
        $lockfile = Join-Path $builds ($key + '.lock')
        $deadline = [DateTime]::UtcNow.AddMinutes(3)
        while (-not $lock) {
            try { $lock = [IO.File]::Open($lockfile,'OpenOrCreate','ReadWrite','None') }
            catch [IO.IOException] {
                if ([DateTime]::UtcNow -ge $deadline) { throw 'Another preview is still preparing this game. Retry after it opens.' }
                Start-Sleep -Milliseconds 250
            }
        }
        $marker = Join-Path $build '.visual-lab-ready'
        if (-not ([IO.File]::Exists($marker) -and [IO.File]::ReadAllText($marker) -eq $key -and [IO.File]::Exists((Join-Path $build 'project.godot')))) {
            if ([IO.Directory]::Exists($build)) {
                # Preserve an interrupted or damaged cache entry before replacing it.
                [IO.Directory]::Move($build,(Join-Path $builds ($key + '.incomplete-' + $tag)))
            }
            $zip = Join-Path $scratch 'project.zip'
            $stagedGame = Join-Path $scratch 'game'
            $null = Invoke-LabGit $Repository @('archive','--format=zip',('--output=' + $zip),$tree) $gitEnv
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [IO.Compression.ZipFile]::ExtractToDirectory($zip,$stagedGame)
            $null = Invoke-LabGodot $Godot $stagedGame @('--headless','--path',$stagedGame,'--import') $profileEnv (Join-Path $sessionDir 'import.log') 'Import'
            [IO.File]::WriteAllText((Join-Path $stagedGame '.visual-lab-ready'),$key)
            [IO.Directory]::Move($stagedGame,$build)
        }
        $lock.Dispose()
        $lock = $null
        $seedEnv = $profileEnv.Clone()
        $seedEnv['PLANET_KILLER_VISUAL_LAB'] = '1'
        $seedEnv['PLANET_KILLER_VISUAL_PROFILE'] = $profileEnv.APPDATA
        $log = Join-Path $sessionDir 'fixture.log'
        $seed = Invoke-LabGodot $Godot $build @('--headless','--path',$build,'-s',$script:LabSeedScript) $seedEnv $log 'Expedition setup'
        if ($seed -notmatch '(?m)^VISUAL_SAMPLE_READY(?:[ \t].*)?\r?$') { throw "The preview expedition was not created. Read $log." }
        $gamePid = $null
        if ($CheckOnly) {
            $null = Invoke-LabGodot $Godot $build @('--headless','--path',$build,'--fixed-fps','60','--quit-after','120') $profileEnv (Join-Path $sessionDir 'boot.log') 'Startup'
        } else {
            $gui = $Godot -replace '_console\.exe$','.exe'
            if (-not [IO.File]::Exists($gui)) { $gui = $Godot }
            $gamePid = Invoke-LabProcess $gui @('--path',$build) $build $profileEnv -Play
        }
        return [pscustomobject]@{ Build = $build; Profile = $sessionDir; Tree = $tree; GamePid = $gamePid }
    } finally {
        if ($lock) { $lock.Dispose() }
        # Only this invocation's GUID staging directory can be cleaned up.
        $expected = [IO.Path]::GetFullPath((Join-Path $scratchParent $tag))
        if ($scratch -eq $expected -and [IO.Path]::GetDirectoryName($expected) -eq $scratchParent -and $tag -match '^[0-9a-f]{32}$' -and [IO.Directory]::Exists($scratch)) {
            Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

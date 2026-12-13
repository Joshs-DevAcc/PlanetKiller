[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Repository,
    [Parameter(Mandatory = $true)][string]$Godot,
    [Parameter(Mandatory = $true)][string]$Cache
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$enginePath = Join-Path $PSScriptRoot 'engine.ps1'
$briefPath = Join-Path $PSScriptRoot 'CLAUDE_PROMPT.md'
$settingsPath = Join-Path $Cache 'visual-choices.json'
$parts = [ordered]@{ui='Interface'; models='Tool models'; motion='Animation'; world='World graphics'}
$versions = @('Codex', 'Claude', 'Original')
$choices = @{ui='Codex'; models='Codex'; motion='Codex'; world='Codex'}
if (Test-Path -LiteralPath $settingsPath -PathType Leaf) {
    try {
        $saved = Get-Content -Raw -LiteralPath $settingsPath | ConvertFrom-Json
        foreach ($part in $parts.Keys) {
            if ($versions -contains $saved.$part) { $choices[$part] = $saved.$part }
        }
    } catch {
        # A fresh choice can replace a preference from an earlier launcher format.
    }
}

function Save-Choices {
    [void][IO.Directory]::CreateDirectory($Cache)
    $temp = Join-Path $Cache ('choices-' + [Guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [IO.File]::WriteAllText($temp, ($choices | ConvertTo-Json), [Text.Encoding]::UTF8)
        if ([IO.File]::Exists($settingsPath)) {
            [IO.File]::Replace($temp, $settingsPath, ($settingsPath + '.bak'))
        } else {
            [IO.File]::Move($temp, $settingsPath)
        }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Lab-Color([string]$hex) {
    return [Drawing.ColorTranslator]::FromHtml($hex)
}

$paper = Lab-Color '#f4f2ec'
$ink = Lab-Color '#142b32'
$muted = Lab-Color '#40585e'
$accent = Lab-Color '#174e56'
$state = @{refs=@{}; job=$null; handle=$null; operation=''; rebuilding=$false; closing=$false}
$boxes = @{}
$presets = @{}

$form = New-Object Windows.Forms.Form
$form.Text = 'Planet Killer | Visual comparison'
$form.StartPosition = 'CenterScreen'
$form.AutoScaleMode = 'Dpi'
$form.AutoScaleDimensions = New-Object Drawing.SizeF(96,96)
$form.Font = New-Object Drawing.Font('Segoe UI',10)
$form.BackColor = $paper
$form.ForeColor = $ink
$form.ClientSize = New-Object Drawing.Size(656,500)
$form.MinimumSize = New-Object Drawing.Size(560,475)

$surface = New-Object Windows.Forms.Panel
$surface.Dock = 'Fill'
$surface.AutoScroll = $true
$form.Controls.Add($surface)
$layout = New-Object Windows.Forms.TableLayoutPanel
$layout.Dock = 'Top'
$layout.AutoSize = $true
$layout.AutoSizeMode = 'GrowAndShrink'
$layout.ColumnCount = 1
$layout.Padding = New-Object Windows.Forms.Padding(22,16,22,16)
[void]$layout.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',100)))
$surface.Controls.Add($layout)

function Add-Section([Windows.Forms.Control]$control) {
    $index = $layout.RowCount
    $layout.RowCount = $index + 1
    [void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('AutoSize')))
    $layout.Controls.Add($control,0,$index)
}

function New-Label([string]$caption, [single]$points=10, [bool]$bold=$false) {
    $label = New-Object Windows.Forms.Label
    $label.Text = $caption
    $label.AutoSize = $true
    $label.Dock = 'Fill'
    $label.UseMnemonic = $false
    $style = if ($bold) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }
    $label.Font = New-Object Drawing.Font('Segoe UI',$points,$style)
    $label.Margin = New-Object Windows.Forms.Padding(0,2,0,5)
    return $label
}

function New-Button([string]$caption, [bool]$highlight=$false) {
    $button = New-Object Windows.Forms.Button
    $button.Text = $caption
    $button.UseMnemonic = $false
    $button.AutoSize = $true
    $button.AutoSizeMode = 'GrowAndShrink'
    $button.Dock = 'Fill'
    $button.FlatStyle = 'Flat'
    $button.FlatAppearance.BorderColor = Lab-Color '#819397'
    $button.BackColor = if ($highlight) { $accent } else { [Drawing.Color]::White }
    $button.ForeColor = if ($highlight) { [Drawing.Color]::White } else { $ink }
    $button.Padding = New-Object Windows.Forms.Padding(8,4,8,4)
    $button.Margin = New-Object Windows.Forms.Padding(0,0,6,0)
    return $button
}

function New-Row([int]$count) {
    $row = New-Object Windows.Forms.TableLayoutPanel
    $row.ColumnCount = $count
    $row.RowCount = 1
    $row.AutoSize = $true
    $row.Dock = 'Fill'
    $row.Margin = New-Object Windows.Forms.Padding(0,0,0,6)
    for ($i=0; $i -lt $count; $i++) {
        [void]$row.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',(100.0 / $count))))
    }
    return $row
}

Add-Section (New-Label 'Compare the visual editions' 21 $true)
$intro = New-Label 'Each launch opens the same test expedition in a separate save profile.'
$intro.ForeColor = $muted
Add-Section $intro

$versionRow = New-Row 3
for ($i=0; $i -lt $versions.Count; $i++) {
    $version = $versions[$i]
    $button = New-Button ('Play ' + $version)
    $button.Tag = $version
    $button.Add_Click({
        param($sender,$eventArgs)
        $edition = [string]$sender.Tag
        Start-Work 'launch' @{ui=$edition; models=$edition; motion=$edition; world=$edition}
    })
    $presets[$version] = $button
    $versionRow.Controls.Add($button,$i,0)
}
Add-Section $versionRow
$availability = New-Label 'Checking for published art branches...'
$availability.ForeColor = $muted
Add-Section $availability

$divider = New-Object Windows.Forms.Panel
$divider.Height = 1
$divider.Dock = 'Top'
$divider.Margin = New-Object Windows.Forms.Padding(0,7,0,7)
$divider.BackColor = Lab-Color '#bfcbca'
Add-Section $divider
Add-Section (New-Label 'Build your mix' 15 $true)

$grid = New-Row 2
$grid.RowCount = 2
$index = 0
foreach ($part in $parts.Keys) {
    $group = New-Object Windows.Forms.TableLayoutPanel
    $group.ColumnCount = 1
    $group.RowCount = 2
    $group.AutoSize = $true
    $group.Dock = 'Fill'
    $group.Margin = New-Object Windows.Forms.Padding(0,0,9,6)
    $label = New-Label $parts[$part]
    $label.Margin = New-Object Windows.Forms.Padding(0,0,0,2)
    $group.Controls.Add($label,0,0)
    $box = New-Object Windows.Forms.ComboBox
    $box.DropDownStyle = 'DropDownList'
    $box.AccessibleName = $parts[$part]
    $box.Tag = $part
    $box.Dock = 'Fill'
    $box.Margin = New-Object Windows.Forms.Padding(0)
    $box.Add_SelectedIndexChanged({
        param($sender,$eventArgs)
        if ($state.rebuilding -or $null -eq $sender.SelectedItem) { return }
        $choices[[string]$sender.Tag] = ([string]$sender.SelectedItem).Split(' ')[0]
        try { Save-Choices } catch { $status.Text = 'Could not remember these choices. ' + $_.Exception.Message }
        Set-Availability
    })
    $group.Controls.Add($box,0,1)
    $grid.Controls.Add($group,($index % 2),[int][math]::Floor($index/2))
    $boxes[$part] = $box
    $index++
}
Add-Section $grid

$mixRow = New-Row 2
$playMix = New-Button 'Play my mix' $true
$playMix.Add_Click({ Start-Work 'launch' $choices.Clone() })
$mixRow.Controls.Add($playMix,0,0)
$copyMix = New-Button 'Copy my choices'
$copyMix.Add_Click({
    try {
        $lines = @('My Planet Killer visual choices')
        foreach ($part in $parts.Keys) {
            $edition = $choices[$part]
            $revision = [string]$state.refs[$edition]
            $suffix = if ($revision) { ' (' + $revision.Substring(0, [math]::Min(8, $revision.Length)) + ')' } else { ' (unavailable)' }
            $lines += ($parts[$part] + ' - ' + $edition + $suffix)
        }
        [Windows.Forms.Clipboard]::SetText(($lines -join [Environment]::NewLine))
        $status.Text = 'Selections copied. Paste them into your project chat.'
    } catch { $status.Text = 'Clipboard unavailable. ' + $_.Exception.Message }
})
$mixRow.Controls.Add($copyMix,1,0)
Add-Section $mixRow

$utilities = New-Row 2
$copyBrief = New-Button 'Copy prompt for Claude'
$copyBrief.Add_Click({
    try {
        $promptText = [IO.File]::ReadAllText($briefPath)
        [Windows.Forms.Clipboard]::SetText($promptText)
        $status.Text = 'Prompt copied. Paste it into Claude with the Planet Killer repository open.'
    } catch { $status.Text = 'Could not copy the prompt. ' + $_.Exception.Message }
})
$utilities.Controls.Add($copyBrief,0,0)
$refresh = New-Button 'Refresh versions'
$refresh.Add_Click({ Start-Work 'refresh' @{} })
$utilities.Controls.Add($refresh,1,0)
Add-Section $utilities
$status = New-Label ''
$status.ForeColor = $muted
Add-Section $status

function Set-Availability {
    $idle = $null -eq $state.job
    foreach ($version in $versions) {
        $presets[$version].Enabled = $idle -and [bool]$state.refs[$version]
    }
    $anyReady = [bool]($state.refs.Codex -or $state.refs.Claude -or $state.refs.Original)
    $valid = $anyReady
    foreach ($part in $parts.Keys) {
        $boxes[$part].Enabled = $idle -and $anyReady
        if (-not $state.refs[$choices[$part]]) { $valid = $false }
    }
    $playMix.Enabled = $idle -and $valid
    $refresh.Enabled = $idle
    $form.UseWaitCursor = -not $idle
}

function Fill-Choices {
    $state.rebuilding = $true
    try {
        foreach ($part in $parts.Keys) {
            $box = $boxes[$part]
            $box.Items.Clear()
            foreach ($version in $versions) {
                if ($state.refs[$version]) { [void]$box.Items.Add($version) }
            }
            $preferred = $choices[$part]
            if (-not $state.refs[$preferred]) {
                $preferred += ' (unavailable)'
                [void]$box.Items.Add($preferred)
            }
            $box.SelectedItem = $preferred
        }
    } finally { $state.rebuilding = $false }
    if ($state.refs.Claude) {
        $availability.Text = 'Claude is published. Play a full version or combine parts below.'
    } else {
        $availability.Text = 'Claude has not published a complete candidate yet. Refresh after it is ready.'
    }
    if (-not $state.refs.Codex) {
        $availability.Text += ' The Codex branch is also unavailable.'
    }
    if (-not $state.refs.Original) {
        $availability.Text += ' The original gameplay revision could not be found.'
    }
}

# Keep Git operations and Godot imports off the event thread so the chooser
# repaints and stays keyboard accessible even during a first build.
$worker = {
    param($engine,$operation,$repoPath,$exePath,$cachePath,$picks)
    $ErrorActionPreference = 'Stop'
    . $engine
    if ($operation -eq 'refresh') {
        $updated = $false
        $detail = ''
        try { $updated = Update-LabRefs -Repository $repoPath }
        catch { $detail = $_.Exception.Message }
        $found = Get-LabRevisions -Repository $repoPath
        return [pscustomobject]@{refs=$found; online=$updated; problem=$detail}
    }
    Start-LabGame -Repository $repoPath -Godot $exePath -Cache $cachePath -Picks $picks | Out-Null
}

function Start-Work([string]$operation,[hashtable]$picks) {
    if ($state.job) { return }
    $state.operation = $operation
    $pipeline = [PowerShell]::Create()
    try {
        [void]$pipeline.AddScript($worker.ToString()).AddArgument($enginePath).AddArgument($operation).AddArgument($Repository).AddArgument($Godot).AddArgument($Cache).AddArgument($picks)
        $state.job = $pipeline
        $state.handle = $pipeline.BeginInvoke()
        $status.Text = if ($operation -eq 'refresh') { 'Checking GitHub for published versions...' } else { 'Preparing the selected art and opening the test expedition...' }
        Set-Availability
    } catch {
        $pipeline.Dispose()
        $state.job = $null
        $status.Text = 'Could not start the comparison. ' + $_.Exception.Message
        Set-Availability
    }
}

$timer = New-Object Windows.Forms.Timer
$timer.Interval = 120
$timer.Add_Tick({
    if (-not $state.job -or -not $state.handle.IsCompleted) { return }
    try {
        $output = $state.job.EndInvoke($state.handle)
        if ($state.operation -eq 'refresh') {
            $result = $output | Select-Object -Last 1
            if ($null -eq $result -or $null -eq $result.refs) { throw 'No version information was returned.' }
            $state.refs = $result.refs
            Fill-Choices
            if ($result.online) {
                $status.Text = 'Ready.'
            } else {
                $status.Text = 'GitHub could not be reached. Showing locally cached versions. ' + $result.problem
            }
        } else {
            $status.Text = 'Game launched. Close the game, choose another edition and compare.'
        }
    } catch {
        $status.Text = $_.Exception.GetBaseException().Message
        if ($state.operation -eq 'refresh' -and $state.refs.Count -eq 0) {
            $availability.Text = 'Versions could not be loaded. Check the repository and refresh.'
        }
    } finally {
        $state.job.Dispose()
        $state.job = $null
        $state.handle = $null
        Set-Availability
        if ($state.closing) { $form.Close() }
    }
})
$form.Add_FormClosing({
    param($sender,$eventArgs)
    if ($state.job) {
        $eventArgs.Cancel = $true
        $state.closing = $true
        $status.Text = 'Finishing the current operation before closing.'
    }
})
$form.Add_Shown({ $timer.Start(); Start-Work 'refresh' @{} })
Set-Availability
try {
    [Windows.Forms.Application]::Run($form)
} finally {
    $timer.Stop()
    $timer.Dispose()
    $form.Dispose()
}

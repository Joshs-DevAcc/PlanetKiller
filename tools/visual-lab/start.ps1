[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Repository,
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$Git,
    [Parameter(Mandatory)][string]$Cache
)

$ErrorActionPreference = 'Stop'
$env:Path = [IO.Path]::GetDirectoryName($Git) + [IO.Path]::PathSeparator + $env:Path
try {
    & (Join-Path $PSScriptRoot 'choose.ps1') -Repository $Repository -Godot $Godot -Cache $Cache
} catch {
    Add-Type -AssemblyName System.Windows.Forms
    [void][Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Planet Killer Visual Lab')
}


<#
.SYNOPSIS
  Build a dereferenced, secret-free tar of Claude skills for the Shield.

.DESCRIPTION
  Rail B of the parity design. Copies <Source>\<Dirs> into a staging dir,
  FOLLOWING symlinks and junctions (so council skills that are links on DEVIL
  become real files), then writes a tar with tar.exe.

    - Link entries: none. Every link is copied as real content.
    - SKILL.md: Windows paths (C:\... , C:\\...) are rewritten to Shield paths.
    - Secrets: files named .env*, *.sops, *.key, *.pem, *token*, *secret*,
      *credential*, id_rsa*, id_ed25519*, *.pfx, *.kdbx are never copied.
    - Topology: if any copied text file holds an IPv4 address or a host from
      -DenyPattern, the export FAILS (exit 3) and lists file names only.
    - *.sh and SKILL.md are written LF (Android sh rejects CRLF).

  Tar paths are relative to the .claude dir, e.g. skills/foo/SKILL.md.
  Unpack with docker-bringup/claude-parity-apply.sh.

.PARAMETER Source
  The .claude dir to export from. Default: $env:USERPROFILE\.claude

.PARAMETER Out
  Output tar path (required).

.PARAMETER Dirs
  Sub-dirs of Source to export. Default: skills

.PARAMETER ShieldHome
  Shield-side home for path rewrites. Default: /home/claude

.PARAMETER DropTopologyFiles
  Instead of failing, drop files holding topology and list their names.
  Dropping a SKILL.md leaves that skill without instructions, so review the list.

.PARAMETER StageRoot
  Where the temporary staging dir is made (removed at the end). Default: temp.

.PARAMETER DenyPattern
  Regex of topology that must not appear in exported text.
  Default: IPv4 addresses and starhold/quadstronix hostnames.
#>
param(
  [string]$Source = (Join-Path $env:USERPROFILE '.claude'),
  [Parameter(Mandatory = $true)][string]$Out,
  [string[]]$Dirs = @('skills'),
  [string]$ShieldHome = '/home/claude',
  [switch]$DropTopologyFiles,
  [string]$StageRoot = [System.IO.Path]::GetTempPath(),
  [string]$DenyPattern = '(?<![0-9.])(?:[0-9]{1,3}\.){3}[0-9]{1,3}(?![0-9.])|starhold\.(?:app|dev)|quadstronix'
)
$ErrorActionPreference = 'Stop'

$SecretName = '^(\.env.*|.*\.sops(\..*)?|.*\.key|.*\.pem|.*\.pfx|.*\.kdbx|.*token.*|.*secret.*|.*credential.*|id_rsa.*|id_ed25519.*)$'
$SkipDir = '^(\.git|node_modules|\.trash|synced)$'
$MaxDepth = 12
function Stop-Export([string]$Msg, [int]$Code) { [Console]::Error.WriteLine("Export-ShieldParity: $Msg"); exit $Code }
$Utf8 = New-Object System.Text.UTF8Encoding($false)

if (-not (Test-Path -LiteralPath $Source -PathType Container)) { Stop-Export "Source not found: $Source" 2 }
$tarExe = (Get-Command tar.exe -ErrorAction SilentlyContinue)
if (-not $tarExe) { Stop-Export 'tar.exe not found on PATH' 2 }

function ConvertTo-ShieldPath([string]$Token) {
  # Token is a Windows path, single or doubled backslashes. Return a Shield path.
  $parts = @($Token -split '\\+' | Where-Object { $_ -ne '' })
  $drive = $parts[0].TrimEnd(':').ToLower()
  $rest = @()
  if ($parts.Count -gt 1) { $rest = $parts[1..($parts.Count - 1)] }
  if ($rest.Count -ge 2 -and $rest[0] -ieq 'Users') {
    $rest = $rest[2..($rest.Count - 1)]
    return ($ShieldHome + '/' + ($rest -join '/')).TrimEnd('/')
  }
  if ($rest.Count -ge 1 -and $rest[0] -ieq 'Documents') {
    $rest = @($rest | Select-Object -Skip 1)
    return ('/data/claude/' + ($rest -join '/')).TrimEnd('/')
  }
  return ('/data/claude/_' + $drive + '/' + ($rest -join '/')).TrimEnd('/')
}

function Convert-SkillText([string]$Text) {
  $t = $Text -replace "`r`n", "`n"
  $evaluator = [System.Text.RegularExpressions.MatchEvaluator]{ param($m) ConvertTo-ShieldPath $m.Value }
  return [regex]::Replace($t, '(?<![A-Za-z])[A-Za-z]:\\+[^\s"''`<>)|*?,;]*', $evaluator)
}

function Copy-Deref([string]$From, [string]$To, [int]$Depth) {
  if ($Depth -gt $MaxDepth) { Write-Warning "depth limit at $From"; return }
  if (-not (Test-Path -LiteralPath $To)) { New-Item -ItemType Directory -Path $To | Out-Null }
  foreach ($item in Get-ChildItem -LiteralPath $From -Force) {
    $name = $item.Name
    if ($name -imatch $SecretName) { $script:skipped += $item.FullName; continue }
    $dest = Join-Path $To $name
    if ($item.PSIsContainer) {
      if ($name -imatch $SkipDir) { continue }
      Copy-Deref $item.FullName $dest ($Depth + 1)
    } else {
      $isText = ($name -ieq 'SKILL.md') -or ($name -like '*.sh')
      if ($isText) {
        $txt = [System.IO.File]::ReadAllText($item.FullName)
        if ($name -ieq 'SKILL.md') { $txt = Convert-SkillText $txt } else { $txt = $txt -replace "`r`n", "`n" }
        [System.IO.File]::WriteAllText($dest, $txt, $Utf8)
      } else {
        Copy-Item -LiteralPath $item.FullName -Destination $dest -Force
      }
    }
  }
}

$script:skipped = @()
$stage = Join-Path $StageRoot ('shield-parity-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
try {
  foreach ($d in $Dirs) {
    $src = Join-Path $Source $d
    if (-not (Test-Path -LiteralPath $src -PathType Container)) { Write-Warning "missing dir: $d"; continue }
    Copy-Deref $src (Join-Path $stage $d) 0
  }

  # Topology gate: names only, never contents.
  $hits = @()
  $deny = New-Object System.Text.RegularExpressions.Regex($DenyPattern, 'IgnoreCase')
  foreach ($f in Get-ChildItem -LiteralPath $stage -Recurse -File -Force) {
    $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
    if ($bytes.Length -gt 2MB -or ($bytes -contains 0)) { continue }
    if ($deny.IsMatch($Utf8.GetString($bytes))) { $hits += $f.FullName.Substring($stage.Length + 1) }
  }
  if ($hits.Count -gt 0 -and $DropTopologyFiles) {
    foreach ($h in $hits) { Remove-Item -LiteralPath (Join-Path $stage $h) -Force }
    [Console]::Error.WriteLine('Export-ShieldParity: dropped (topology): ' + ($hits -join ', '))
    $hits = @()
  }
  if ($hits.Count -gt 0) {
    Stop-Export ("topology (IP or host) found in: " + ($hits -join ', ')) 3
  }

  $outFull = [System.IO.Path]::GetFullPath($Out)
  $outDir = Split-Path -Parent $outFull
  if (-not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir | Out-Null }
  if (Test-Path -LiteralPath $outFull) { Remove-Item -LiteralPath $outFull -Force }
  & $tarExe.Source -cf $outFull -C $stage .
  if ($LASTEXITCODE -ne 0) { Stop-Export "tar failed: $LASTEXITCODE" 4 }
  $n = (Get-ChildItem -LiteralPath $stage -Recurse -File -Force | Measure-Object).Count
  Write-Output ("exported {0} files, skipped {1} secret-named, tar={2}" -f $n, $script:skipped.Count, $outFull)
  exit 0
} finally {
  if ($stage -and $stage.StartsWith($StageRoot) -and (Test-Path -LiteralPath $stage)) {
    # Unlink directory links first so Remove-Item never follows into Source.
    Get-ChildItem -LiteralPath $stage -Recurse -Force -Directory -ErrorAction SilentlyContinue |
      Where-Object { $_.Attributes -band [System.IO.FileAttributes]::ReparsePoint } |
      ForEach-Object { [System.IO.Directory]::Delete($_.FullName) }
    Remove-Item -LiteralPath $stage -Recurse -Force
  }
}

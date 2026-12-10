<#
.SYNOPSIS
  Offline test for Export-ShieldParity.ps1 and the Shield settings template.
  No device, no network. Exit 0 = all pass.

.PARAMETER WorkRoot
  Parent dir for the throw-away fixture (default: temp). Only the fixture dir
  this script makes inside it is removed.
#>
param([string]$WorkRoot = [System.IO.Path]::GetTempPath())
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$export = Join-Path $here 'Export-ShieldParity.ps1'
$template = Join-Path (Split-Path -Parent $here) 'docker-bringup\shield-settings.json'
$fails = @()
function Check([bool]$ok, [string]$what) {
  if ($ok) { Write-Output "ok   $what" } else { Write-Output "FAIL $what"; $script:fails += $what }
}

$work = Join-Path $WorkRoot ('parity-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding($false)
try {
  # ---- fixture ----
  $src = Join-Path $work 'src'
  $shared = Join-Path $work 'shared\council'
  New-Item -ItemType Directory -Path (Join-Path $src 'skills\plain'), $shared | Out-Null
  $win1 = 'C:' + '\Users\Someone\.claude\skills\plain\run.js'
  $win2 = 'C:' + '\\Users\\Someone\\.claude\\skills\\plain\\run.js'
  $win3 = 'G:' + '\Documents\GIT\thing\x.js'
  [System.IO.File]::WriteAllText((Join-Path $src 'skills\plain\SKILL.md'),
    "---`r`nname: plain`r`n---`r`nWorkflow scriptPath `"$win1`"`r`nalso $win2 and $win3`r`n", $utf8)
  [System.IO.File]::WriteAllText((Join-Path $src 'skills\plain\run.sh'), "echo hi`r`n", $utf8)
  [System.IO.File]::WriteAllText((Join-Path $shared 'SKILL.md'), "name: council`nbody`n", $utf8)
  [System.IO.File]::WriteAllText((Join-Path $shared 'prompt.txt'), "council prompt`n", $utf8)
  # Link the council skill dir: junction needs no privilege. Try a real symlink first.
  $linkKind = 'Junction'
  try { New-Item -ItemType SymbolicLink -Path (Join-Path $src 'skills\council') -Target $shared | Out-Null; $linkKind = 'SymbolicLink' }
  catch { New-Item -ItemType Junction -Path (Join-Path $src 'skills\council') -Target $shared | Out-Null }
  Write-Output "fixture link kind: $linkKind"
  # decoy secrets (content is fake)
  foreach ($n in '.env', 'prod.sops', 'my-token.txt', 'id_rsa', 'deploy.key', 'api-secret.json') {
    [System.IO.File]::WriteAllText((Join-Path $src "skills\plain\$n"), "DECOY_SECRET_VALUE`n", $utf8)
  }

  # ---- export ----
  $tar = Join-Path $work 'out.tar'
  $stageRoot = Join-Path $work 'stage'
  New-Item -ItemType Directory -Path $stageRoot | Out-Null
  & powershell -NoProfile -ExecutionPolicy Bypass -File $export -Source $src -Out $tar -StageRoot $stageRoot | Out-Null
  Check ($LASTEXITCODE -eq 0) 'export exits 0'
  Check (Test-Path -LiteralPath $tar) 'tar exists'

  # R1: no link entries, council content present as real files
  $listing = & tar.exe -tvf $tar
  $names = & tar.exe -tf $tar
  $linkLines = @($listing | Where-Object { $_ -match '^[lh]' })
  Check ($linkLines.Count -eq 0) 'R1 zero link entries in tar -tvf'
  Check (@($names | Where-Object { $_ -match 'skills/council/SKILL\.md$' }).Count -eq 1) 'R1 council SKILL.md present as file'
  Check (@($names | Where-Object { $_ -match 'skills/council/prompt\.txt$' }).Count -eq 1) 'R1 council prompt.txt present as file'

  # unpack to inspect content
  $un = Join-Path $work 'unpacked'
  New-Item -ItemType Directory -Path $un | Out-Null
  & tar.exe -xf $tar -C $un
  Check ($LASTEXITCODE -eq 0) 'tar unpacks'

  # R2: no Windows drive paths in exported SKILL.md
  $skillMds = @(Get-ChildItem -LiteralPath $un -Recurse -Filter SKILL.md -File)
  $driveHits = @($skillMds | Where-Object { [System.IO.File]::ReadAllText($_.FullName) -cmatch '[A-Za-z]:\\' })
  Check ($skillMds.Count -eq 2) 'R2 two SKILL.md exported'
  Check ($driveHits.Count -eq 0) 'R2 no drive-letter path in SKILL.md'
  $plain = [System.IO.File]::ReadAllText((Join-Path $un 'skills\plain\SKILL.md'))
  Check ($plain.Contains('/home/claude/.claude/skills/plain/run.js')) 'R2 scriptPath rewritten to Shield path'
  Check ($plain.Contains('/data/claude/GIT/thing/x.js')) 'R2 Documents path mapped to /data/claude'
  Check (-not $plain.Contains("`r")) 'R2 SKILL.md is LF'
  $sh = [System.IO.File]::ReadAllText((Join-Path $un 'skills\plain\run.sh'))
  Check (-not $sh.Contains("`r")) 'R7 exported .sh is LF'

  # R3: no secret-named files, no decoy content, no topology
  $secretNames = @($names | Where-Object { $_ -match '(^|/)(\.env[^/]*|[^/]*\.sops|[^/]*token[^/]*|id_rsa[^/]*|[^/]*\.key|[^/]*secret[^/]*)$' })
  Check ($secretNames.Count -eq 0) 'R3 no secret-named files in tar'
  $allText = (Get-ChildItem -LiteralPath $un -Recurse -File | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) }) -join "`n"
  Check (-not $allText.Contains('DECOY_SECRET_VALUE')) 'R3 no decoy secret content'
  Check ($allText -notmatch '(?<![0-9.])(\d{1,3}\.){3}\d{1,3}(?![0-9.])') 'R3 no IPv4 in export'
  Check ($allText -notmatch '(?i)starhold\.(app|dev)|quadstronix') 'R3 no server hostnames in export'

  # R3 gate: a topology leak must fail the export and write no tar
  $leakSrc = Join-Path $work 'leak'
  New-Item -ItemType Directory -Path (Join-Path $leakSrc 'skills\leaky') | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $leakSrc 'skills\leaky\SKILL.md'), "connect to 10.20.30.40 now`n", $utf8)
  $leakTar = Join-Path $work 'leak.tar'
  $ErrorActionPreference = 'Continue'
  $leakMsg = (& powershell -NoProfile -ExecutionPolicy Bypass -File $export -Source $leakSrc -Out $leakTar -StageRoot $stageRoot 2>&1 | Out-String)
  $leakRc = $LASTEXITCODE
  $ErrorActionPreference = 'Stop'
  Check ($leakRc -eq 3) 'R3 IP in skill text fails export with exit 3'
  Check (-not (Test-Path -LiteralPath $leakTar)) 'R3 no tar written on leak'
  Check ($leakMsg -notmatch '10\.20\.30\.40') 'R3 leak message names files, not the value'

  $ErrorActionPreference = 'Continue'
  & powershell -NoProfile -ExecutionPolicy Bypass -File $export -Source $leakSrc -Out $leakTar -StageRoot $stageRoot -DropTopologyFiles 2>&1 | Out-Null
  $dropRc = $LASTEXITCODE
  $ErrorActionPreference = 'Stop'
  Check ($dropRc -eq 0) 'R3 -DropTopologyFiles exits 0'
  Check (@(& tar.exe -tf $leakTar | Where-Object { $_ -match 'SKILL\.md' }).Count -eq 0) 'R3 leaking file dropped from tar'

  # R6: settings template
  $raw = [System.IO.File]::ReadAllText($template)
  $parsed = $null
  try { $parsed = $raw | ConvertFrom-Json } catch { }
  Check ($null -ne $parsed) 'R6 template parses as JSON'
  Check ($raw -notmatch '[A-Za-z]:[\\/]') 'R6 template has no drive-letter path'
  Check ($raw -notmatch '(?i)(password|apikey|api_key|bearer|ghp_|sk-[a-z0-9]|AKIA)') 'R6 template has no secret patterns'
  Check ($raw -notmatch '(?<![0-9.])(\d{1,3}\.){3}\d{1,3}(?![0-9.])') 'R6 template has no IPs'
}
finally {
  if ($work -and $work.StartsWith($WorkRoot) -and (Test-Path -LiteralPath $work)) {
    # Unlink fixture links first so Remove-Item can never follow one out of $work.
    Get-ChildItem -LiteralPath $work -Recurse -Force -Directory -ErrorAction SilentlyContinue |
      Where-Object { $_.Attributes -band [System.IO.FileAttributes]::ReparsePoint } |
      ForEach-Object { [System.IO.Directory]::Delete($_.FullName) }
    Remove-Item -LiteralPath $work -Recurse -Force
  }
}

if ($fails.Count -gt 0) { Write-Output ("{0} FAILED" -f $fails.Count); exit 1 }
Write-Output 'PASS Test-ParityExport'
exit 0

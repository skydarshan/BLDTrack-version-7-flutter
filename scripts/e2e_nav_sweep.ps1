# Autonomous navigation sweep — Flutter Android via ADB (staging session)
$ErrorActionPreference = 'Continue'
$adb = "C:\Users\SHIVA\AppData\Local\Android\Sdk\platform-tools\adb.exe"
$serial = "emulator-5554"
$results = [System.Collections.Generic.List[object]]::new()
$TestTag = "QA-NAV-$(Get-Date -Format 'yyyyMMdd-HHmmss')"

function UiRefresh {
  & $adb -s $serial shell uiautomator dump /sdcard/ui.xml 2>$null | Out-Null
  return (& $adb -s $serial shell cat /sdcard/ui.xml)
}

function Tap-Desc([string]$desc) {
  $xml = UiRefresh
  $esc = [regex]::Escape($desc)
  $m = [regex]::Match($xml, "content-desc=`"$esc`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"")
  if (-not $m.Success) { return $false }
  $cx = ([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2
  $cy = ([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2
  & $adb -s $serial shell input tap $cx $cy | Out-Null
  Start-Sleep 2
  return $true
}

function Tap-DescLike([string]$pattern) {
  $xml = UiRefresh
  $m = [regex]::Match($xml, "content-desc=`"([^`"]*$pattern[^`"]*)`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"")
  if (-not $m.Success) { return $null }
  $cx = ([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2
  $cy = ([int]$m.Groups[3].Value + [int]$m.Groups[5].Value) / 2
  & $adb -s $serial shell input tap $cx $cy | Out-Null
  Start-Sleep 2
  return $m.Groups[1].Value
}

function ScreenSignals($xml) {
  $anr = $xml -match "isn't responding"
  $err = $xml -match 'content-desc="[^"]*(?i)(error|failed|permission)[^"]*"'
  $load = $xml -match 'CircularProgressIndicator' -or ($xml -match 'content-desc="Retry"')
  $title = $null
  $m = [regex]::Match($xml, 'content-desc="([^"]{3,40})"[^>]*bounds="\[42,\d+\]')
  if ($m.Success) { $title = $m.Groups[1].Value }
  return @{ anr = $anr; err = $err; loading = $load; title = $title }
}

function Test-Module($module, $screen, $tapAction) {
  $ok = & $tapAction
  Start-Sleep 2
  $xml = UiRefresh
  $sig = ScreenSignals $xml
  $status = if (-not $ok) { 'BLOCKED' } elseif ($sig.anr) { 'FAIL' } elseif ($sig.err) { 'FAIL' } else { 'PASS' }
  $results.Add([pscustomobject]@{
    Module = $module; Screen = $screen; Navigate = $(if ($ok) { 'PASS' } else { 'FAIL' })
    Load = $status; Title = $sig.title; ANR = $sig.anr; TestTag = $TestTag
  })
  & $adb -s $serial shell input keyevent 4 | Out-Null
  Start-Sleep 1
}

# Workspaces via switcher
Tap-DescLike "Switch workspace" | Out-Null
foreach ($ws in @('Procurement','Inventory','Project Management')) {
  if (Tap-Desc $ws) {
    $xml = UiRefresh
    $sig = ScreenSignals $xml
    $results.Add([pscustomobject]@{ Module = 'Platform'; Screen = "Workspace $ws"; Navigate = 'PASS'; Load = $(if ($sig.anr) {'FAIL'} else {'PASS'}); Title = $sig.title; ANR = $sig.anr; TestTag = $TestTag })
  }
}

Tap-Desc "More" | Out-Null
# scroll to capture all tiles
$tiles = [System.Collections.Generic.HashSet[string]]::new()
for ($i = 0; $i -lt 8; $i++) {
  $xml = UiRefresh
  foreach ($m in [regex]::Matches($xml, 'content-desc="([^"]+)"')) {
    $t = $m.Groups[1].Value -replace '&#10;', ' ' -replace '&amp;', '&'
    if ($t.Length -ge 3 -and $t.Length -le 50 -and $t -notmatch 'Open BldTrack|Long press|Switch workspace|Scrim|Home|Issue|Transfer|Scrap|More|Orders|Approvals|RR|Logout|Signed in') {
      [void]$tiles.Add($t)
    }
  }
  & $adb -s $serial shell input swipe 540 1700 540 600 350 | Out-Null
  Start-Sleep 1
}

foreach ($t in ($tiles | Sort-Object)) {
  Tap-Desc "More" | Out-Null
  Start-Sleep 1
  if (Tap-Desc $t) {
    Start-Sleep 2
    $xml = UiRefresh
    $sig = ScreenSignals $xml
    $results.Add([pscustomobject]@{
      Module = 'More hub'; Screen = $t; Navigate = 'PASS'
      Load = $(if ($sig.anr) {'FAIL'} elseif ($sig.err) {'FAIL'} else {'PASS'})
      Title = $sig.title; ANR = $sig.anr; TestTag = $TestTag
    })
    & $adb -s $serial shell input keyevent 4 | Out-Null
    Start-Sleep 1
  } else {
    $results.Add([pscustomobject]@{ Module = 'More hub'; Screen = $t; Navigate = 'FAIL'; Load = 'BLOCKED'; Title = ''; ANR = $false; TestTag = $TestTag })
  }
}

$out = Join-Path $PSScriptRoot "e2e_nav_results_$TestTag.json"
$results | ConvertTo-Json -Depth 4 | Set-Content $out
Write-Host "Wrote $out"
$results | Format-Table -AutoSize
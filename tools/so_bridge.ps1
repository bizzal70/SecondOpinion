# SO Bridge: SecondOpinion's report to the clipboard and your AI's answer
# back into the game, with no keyboard (for controllers and handhelds).
# WoW addons can't use the clipboard, so this does it from outside the game.
#
#   1. In the game, "Copy for me (reloads)" saves the report into
#      SecondOpinionDB.clip and reloads. This sees the saved file change and
#      puts the report on the clipboard (only while WoW runs on this
#      computer, and only a request from the last 5 minutes).
#   2. For the next 2 hours it looks at the clipboard every 2 seconds. When
#      it holds an SO-PLAN block (your AI's answer, copied with the AI's own
#      copy button), it writes it into the SecondOpinionPlan companion addon
#      (Paste.lua). Nothing else on the clipboard is kept or sent anywhere.
#   3. In the game, "Load my AI's answer (reloads)" reads it.
#
# It also writes SecondOpinionPlan\Bridge.lua, which tells SecondOpinion the
# bridge is here so its pages show the two buttons.
#
# Use: dot-source it and call Step-SOBridge <WoW folder> every couple of
# seconds, or run it on its own: powershell -File so_bridge.ps1 -SOBridgeFolder <WoW
# folder> -SOBridgeLoop. <WoW folder> holds WTF (or HODR) and Interface\AddOns
# (or AddOns).

param([string]$SOBridgeFolder, [switch]$SOBridgeLoop)

$script:sobState = $null
$script:sobStampAt = 0   # when Bridge.lua was last stamped (this run only)
$script:sobSeenWrite = $null
$script:sobStateFile = Join-Path $env:LOCALAPPDATA "so-bridge.json"

function SOB-Unlua($s) {
    return [regex]::Replace($s, '\\(\d{1,3}|.)', {
        param($m)
        $c = $m.Groups[1].Value
        if ($c -match '^\d+$') { return [string][char][int]$c }
        if ($c -ceq 'n') { return "`n" }
        if ($c -ceq 't') { return "`t" }
        if ($c -ceq 'r') { return "" }
        return $c
    })
}

function SOB-State() {
    if (-not $script:sobState) {
        $script:sobState = @{ clipAt = 0; armedUntil = 0; copiedHash = ""; answerHash = ""; char = $null }
        if (Test-Path $script:sobStateFile) {
            try {
                $saved = Get-Content $script:sobStateFile -Raw | ConvertFrom-Json
                foreach ($key in @("clipAt", "armedUntil", "copiedHash", "answerHash", "char")) {
                    if ($null -ne $saved.$key) { $script:sobState[$key] = $saved.$key }
                }
            } catch { }
        }
    }
    return $script:sobState
}
function SOB-SaveState() {
    try { ($script:sobState | ConvertTo-Json) | Set-Content $script:sobStateFile -Encoding UTF8 } catch { }
}

function SOB-Hash($text) {
    $norm = ($text -replace "`r", "").Trim()
    $sha = [System.Security.Cryptography.SHA256]::Create()
    return [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($norm)))
}

function SOB-Now() { return [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }

function SOB-Paths($root) {
    $wtf = if (Test-Path (Join-Path $root "HODR")) { Join-Path $root "HODR" } else { Join-Path $root "WTF\Account" }
    $addons = if (Test-Path (Join-Path $root "AddOns")) { Join-Path $root "AddOns" } else { Join-Path $root "Interface\AddOns" }
    return @{ wtf = $wtf; plan = (Join-Path $addons "SecondOpinionPlan") }
}

$utf8 = New-Object Text.UTF8Encoding $false

# Written whole or not at all: the game may reload at any moment, and a
# half-written file would be an error in the game and a lost answer.
function SOB-WriteFile($path, $text) {
    $tmp = "$path.tmp"
    [IO.File]::WriteAllText($tmp, $text, $utf8)
    Move-Item -LiteralPath $tmp -Destination $path -Force
}

# The companion addon's files: Bridge.lua says the bridge is here;
# Paste.lua carries answers. Both listed in its .toc (a new file needs one
# game restart before the game loads it).
# $seen: when the helper last said it's running (the game counts it as
# running for 40 minutes after). 0 writes the file only if it's missing.
function SOB-EnsureFiles($plan, $seen = 0) {
    # The first time, for someone without it: made only beside SecondOpinion.
    if (-not (Test-Path (Join-Path (Split-Path $plan) "SecondOpinion"))) { return $false }
    if (-not (Test-Path $plan)) { [void][IO.Directory]::CreateDirectory($plan) }
    $toc = Join-Path $plan "SecondOpinionPlan.toc"
    if (-not (Test-Path $toc)) {
        SOB-WriteFile $toc ("## Interface: 16001`r`n## Title: SecondOpinion Plan`r`n## Notes: Your AI's answers for SecondOpinion.`r`n## Dependencies: SecondOpinion`r`n")
    }
    $bridge = Join-Path $plan "Bridge.lua"
    $want = "-- Written by SO Bridge (SecondOpinion's tools\so_bridge.ps1) while it runs on this computer.`r`nSecondOpinionBridge = { version = 1, seen = $seen }`r`n"
    if (-not (Test-Path $bridge) -or ($seen -gt 0 -and [IO.File]::ReadAllText($bridge) -ne $want)) { SOB-WriteFile $bridge $want }
    $paste = Join-Path $plan "Paste.lua"
    if (-not (Test-Path $paste)) { SOB-WriteFile $paste "SecondOpinionPlanPaste = SecondOpinionPlanPaste or {}`r`n" }
    $lines = [IO.File]::ReadAllLines($toc)
    $add = @()
    foreach ($file in @("Bridge.lua", "Paste.lua")) { if ($lines -notcontains $file) { $add += $file } }
    if ($add.Count -gt 0) { [IO.File]::AppendAllText($toc, "`r`n" + ($add -join "`r`n") + "`r`n", $utf8) }
    return $true
}

# SecondOpinionDB.clip from the shared saved file: @{ at; char; text } or $null.
$script:sobFiles = $null
$script:sobScannedAt = 0
function SOB-ReadClip($wtf) {
    # The account-wide saved files (not the characters' own), found once:
    # looking through every folder every 2 seconds would be wasteful. Until
    # the game has saved one, it looks again once a minute.
    if (-not $script:sobFiles -and (SOB-Now) - $script:sobScannedAt -ge 60) {
        $script:sobScannedAt = SOB-Now
        $direct = Join-Path $wtf "SavedVariables\SecondOpinion.lua"
        if (Test-Path $direct) { $script:sobFiles = @($direct) } else {
            $script:sobFiles = @(Get-ChildItem -Path $wtf -Filter "SecondOpinion.lua" -Recurse -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Directory.Name -eq "SavedVariables" -and $_.Directory.Parent.Name -notmatch "-" } |
                ForEach-Object { $_.FullName })
        }
    }
    $file = $script:sobFiles | ForEach-Object { Get-Item -LiteralPath $_ -ErrorAction SilentlyContinue } |
        Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
    if (-not $file) { return $null }
    $stamp = "$($file.FullName)|$($file.LastWriteTimeUtc.Ticks)"
    if ($script:sobSeenWrite -eq $stamp) { return $null }
    # Read before it's marked as read: while the game still writes it, the
    # read fails and the next look tries again.
    try { $all = [IO.File]::ReadAllLines($file.FullName, [Text.Encoding]::UTF8) } catch { return $null }
    $script:sobSeenWrite = $stamp
    # The saved file has no indentation: braces are counted.
    $depth, $clipDepth, $linesDepth = 0, -1, -1
    $at, $char = 0, $null
    $text = New-Object System.Collections.Generic.List[string]
    $found = $false
    foreach ($l in $all) {
        $opens = $l -match '\{\s*$'
        $closes = $l -match '^\s*\},?\s*(-- \[\d+\])?\s*$'
        if ($clipDepth -lt 0) {
            if ($depth -eq 1 -and $l -match '^\s*\["clip"\] = \{') { $clipDepth = $depth + 1; $found = $true }
        } elseif ($linesDepth -ge 0) {
            if ($depth -eq $linesDepth -and $l -match '^\s*"(.*)",(\s*-- \[\d+\])?\s*$') { $text.Add((SOB-Unlua $matches[1])) }
        } elseif ($depth -eq $clipDepth) {
            if ($l -match '^\s*\["lines"\] = \{') { $linesDepth = $depth + 1 }
            elseif ($l -match '^\s*\["at"\] = (\d+)') { $at = [int64]$matches[1] }
            elseif ($l -match '^\s*\["char"\] = "(.*)",') { $char = SOB-Unlua $matches[1] }
        }
        if ($opens) { $depth++ }
        if ($closes) {
            $depth--
            if ($linesDepth -ge 0 -and $depth -lt $linesDepth) { $linesDepth = -1 }
            if ($clipDepth -ge 0 -and $depth -lt $clipDepth) { break }
        }
    }
    $in = $found
    if (-not $in -or $text.Count -eq 0) { return $null }
    return @{ at = $at; char = $char; text = ($text -join "`r`n") }
}

function SOB-WowRunning() {
    foreach ($process in @(Get-Process -Name "Wow" -ErrorAction SilentlyContinue)) {
        $path = $null
        try { $path = $process.Path } catch { }
        if (-not $path -or $path -match "_forever_") { return $true }
    }
    return $false
}

# Whether this text ends in an AI's answer: its last SO-PLAN block is
# finished and isn't the empty example at the end of the report itself.
function SOB-IsAnswer($text) {
    if (-not $text) { return $false }
    $blocks = [regex]::Matches($text, '(?m)^[^\w\r\n]*SO-PLAN\s+\d')
    if ($blocks.Count -eq 0) { return $false }
    $last = $text.Substring($blocks[$blocks.Count - 1].Index)
    return ($last -match '(?m)^[^\w\r\n]*END\b') -and -not $last.Contains("by: (your name")
}

# Writes an answer for the game to read at its next reload.
function SOB-WriteAnswer($plan, $char, $text) {
    $body = ($text -replace "`r", "")
    $level = 1
    while ($body.Contains("]" + ("=" * $level) + "]")) { $level++ }
    $eq = "=" * $level
    $name = $char -replace '\\', '\\' -replace '"', '\"'
    $lua = "-- Your AI's answer, brought in by SO Bridge from the clipboard. SecondOpinion reads it at the next reload.`n" +
        "SecondOpinionPlanPaste = SecondOpinionPlanPaste or {}`n" +
        "SecondOpinionPlanPaste[`"$name`"] = { at = $(SOB-Now), text = [$eq[`n$body`n]$eq] }`n"
    SOB-WriteFile (Join-Path $plan "Paste.lua") $lua
}

# One look: call it every couple of seconds. Returns what it did, or "".
function Step-SOBridge($root) {
    $paths = SOB-Paths $root
    $now = SOB-Now
    # While the game runs here, stamp Bridge.lua at its start and every 30
    # minutes, so the game knows the helper is really running.
    $seen = 0
    if (SOB-WowRunning) {
        if ($now - $script:sobStampAt -gt 1800) { $script:sobStampAt = $now }
        $seen = $script:sobStampAt
    } else { $script:sobStampAt = 0 }
    if (-not (SOB-EnsureFiles $paths.plan $seen)) { return "" }
    $state = SOB-State
    $did = ""
    $clip = SOB-ReadClip $paths.wtf
    if ($clip -and $clip.at -gt $state.clipAt) {
        $copied = $true
        if ($now - $clip.at -lt 600 -and (SOB-WowRunning)) {
            # Another program can hold the clipboard for a moment.
            $copied = $false
            foreach ($try in 1..3) {
                try { Set-Clipboard -Value $clip.text -ErrorAction Stop; $copied = $true; break } catch { Start-Sleep -Milliseconds 300 }
            }
            if ($copied) {
                $state.copiedHash = SOB-Hash $clip.text
                $state.armedUntil = $now + 2 * 3600
                $state.char = $clip.char
                $did = "report for $($clip.char) put on the clipboard"
            } else {
                # Not done: the next look reads the file again and retries.
                $script:sobSeenWrite = $null
                $did = "couldn't put the report on the clipboard (another program has it): trying again"
            }
        }
        if ($copied) { $state.clipAt = $clip.at; SOB-SaveState }
    }
    if ($now -lt $state.armedUntil) {
        $board = $null
        try { $board = Get-Clipboard -Raw -ErrorAction Stop } catch { }
        if (SOB-IsAnswer $board) {
            $hash = SOB-Hash $board
            if ($hash -ne $state.copiedHash -and $hash -ne $state.answerHash) {
                $char = $state.char
                if (-not $char -and $board -match '(?m)^[^\w\r\n]*SO-PLAN\s+\d+\s+(\S+)') { $char = $matches[1] }
                if ($char) {
                    SOB-WriteAnswer $paths.plan $char $board
                    $state.answerHash = $hash
                    SOB-SaveState
                    $did = "answer for $char written to Paste.lua"
                }
            }
        }
    }
    return $did
}

if ($SOBridgeLoop -and $SOBridgeFolder) {
    while ($true) {
        try { $did = Step-SOBridge $SOBridgeFolder; if ($did) { Write-Host ((Get-Date).ToString("HH:mm:ss") + " " + $did) } } catch { Write-Host $_ }
        Start-Sleep -Seconds 2
    }
}

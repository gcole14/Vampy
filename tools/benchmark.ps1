# Repeatable, isolated real ConPTY + offscreen renderer exercise. No user profile, config or network.
param(
    [string] $Executable = "$PSScriptRoot\..\dist\vampy.exe",
    [ValidateRange(1,50)][int] $Runs = 3,
    [switch] $Baseline,
    [switch] $Stress
)
$ErrorActionPreference = 'Stop'
$exe = (Get-Item -LiteralPath $Executable).FullName
$dist = Split-Path $exe
$version = (Get-Item -LiteralPath $exe).VersionInfo.ProductVersion
$work = Join-Path $dist ("bench-" + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work
function Measure-TerminalRun([string]$scenario, [int]$run, [string]$keys, [int]$waitMs) {
    $dir = Join-Path $work "$scenario-$run"
    $null = New-Item -ItemType Directory -Path $dir
    $log = Join-Path $dir 'frame.png'
    $cfg = Join-Path $dir 'terminal.conf'
    $stats = Join-Path $dir 'stats.txt'
    $program = '@echo off', 'echo started>started.txt'
    if ($scenario -eq 'output') {
        $esc = [char]27
        $line = "$esc[1;32mPASS$esc[0m  package/test  0123456789 abcdefghijklmnopqrstuvwxyz"
        $redraw = "$esc[?25l$esc[H$esc[2J$esc[3mRefresh$esc[0m$esc[?25h"
        [IO.File]::WriteAllLines((Join-Path $dir 'lines.txt'), [string[]](@($line) * 40000 + @($redraw) * 1000))
        $program += 'type lines.txt'
    }
    $program += 'echo VAMPY_READY', 'echo complete>done.txt'
    [IO.File]::WriteAllLines((Join-Path $dir 'exercise.cmd'), $program, [Text.Encoding]::ASCII)
    [IO.File]::WriteAllText($cfg, "auto-update = false" + [Environment]::NewLine + "command = cmd.exe /d /q /k .\exercise.cmd")
    $arguments = "--dir ""$dir"" --config ""$cfg"" --screenshot ""$log"" --wait $waitMs"
    if (!$Baseline) { $arguments += " --timings ""$stats""" }
    if ($keys.Length) { $arguments += " --keys ""$keys""" }
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process -FilePath $exe -WindowStyle Hidden -WorkingDirectory $dir -ArgumentList $arguments -PassThru
    try {
        $start = $p.StartTime.ToUniversalTime()
        Start-Sleep -Milliseconds ([int]($waitMs * 0.55))
        $p.Refresh()
        $cpu = $p.TotalProcessorTime
        $sample = $clock.Elapsed.TotalMilliseconds
        Start-Sleep -Milliseconds ([int]($waitMs * 0.35))
        $p.Refresh()
        $cpuPct = ($p.TotalProcessorTime - $cpu).TotalMilliseconds * 100 / ($clock.Elapsed.TotalMilliseconds - $sample)
        $privateMiB = $p.PrivateMemorySize64 / 1MB
        if (!$p.WaitForExit(30000) -or $p.ExitCode -ne 0 -or !(Test-Path -LiteralPath $log)) {
            throw "$scenario failed, exit $($p.ExitCode)"
        }
        $childMs = ((Get-Item -LiteralPath (Join-Path $dir 'started.txt')).CreationTimeUtc - $start).TotalMilliseconds
        $doneMs = ((Get-Item -LiteralPath (Join-Path $dir 'done.txt')).CreationTimeUtc - $start).TotalMilliseconds
        $values = $null
        if (!$Baseline) {
            $values = [long[]]([IO.File]::ReadAllText($stats).Split(','))
            if ($values[0] -le 0 -or $values[1] -le 0) { throw "Missing first frame or ready marker in $scenario" }
            if ($scenario -eq 'tabs' -and $values[4] -ne 20) { throw 'Expected 20 sessions' }
            if ($scenario -eq 'closed' -and $values[4] -ne 1) { throw 'Expected a single surviving session' }
        }
        [pscustomobject]@{
            version = $version
            scenario = $scenario
            run = $run
            childMs = [math]::Round($childMs,2)
            doneMs = [math]::Round($doneMs,2)
            firstFrameMs = $(if ($values) { [math]::Round($values[0]/1e6,2) })
            readyMs = $(if ($values) { [math]::Round($values[1]/1e6,2) })
            privateMiB = [math]::Round($privateMiB,2)
            sampleCpuPct = [math]::Round($cpuPct,2)
            frames = $(if ($values) { $values[2] })
            secondHalfFrames = $(if ($values) { $values[3] })
            panes = $(if ($values) { $values[4] })
        }
    } finally {
        if (!$p.HasExited) { $p.Kill(); $p.WaitForExit() }
        $p.Dispose()
    }
}
try {
    $rows = @(
        foreach ($iteration in 1..$Runs) { Measure-TerminalRun idle $iteration '' 1600 }
        Measure-TerminalRun output 1 '' 4500
        if ($Stress) {
            $openTabs = '<ctrl+shift+t>' * 19
            Measure-TerminalRun tabs 1 $openTabs 5000
            Measure-TerminalRun closed 1 ($openTabs + '<ctrl+shift+w>' * 19) 5000
        }
    )
    $path = Join-Path $dist "benchmark-$version.csv"
    $rows | Export-Csv -NoTypeInformation -LiteralPath $path
    $rows | Format-Table -AutoSize | Out-String -Width 200 | Write-Host
    Write-Host "Offscreen samples saved to $path"
} finally {
    $target = (Resolve-Path -LiteralPath $work).Path
    if ((Split-Path $target) -eq $dist -and (Split-Path $target -Leaf) -match '^bench-[0-9a-f]{32}$') {
        foreach ($try in 1..20) {
            try { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction Stop; break } catch {
                if ($try -eq 20) { Write-Warning "Could not remove $target" } else { Start-Sleep -Milliseconds 100 }
            }
        }
    }
}

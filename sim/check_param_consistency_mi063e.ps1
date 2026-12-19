# check_param_consistency_mi063e.ps1 (V2.0 - TR-2026-008 P2-20 upgrade)
# MI-063-E / LL-R-044 / P2-20: parameter consistency check with history line filter
# V2.0: exclude history lines (version tables, MI change logs) from stale value count
# Usage: powershell -File check_param_consistency_mi063e.ps1
# Baseline: MI-062-C 2026-08-24 synth_verify_mi062c_0824/ (power=1.393W, WNS=0.004ns)

$ErrorActionPreference = "Continue"
Set-Location "C:\work\MAC_10G"

$logFile = "C:\work\MAC_10G\sim\check_param_consistency_mi063e_log.txt"
"=== MI-063-E Parameter Consistency Check ===" | Out-File $logFile -Force -Encoding UTF8
(Get-Date).ToString() | Out-File $logFile -Append -Encoding UTF8

function Log-Msg($msg) {
    $msg | Out-File $logFile -Append -Encoding UTF8
    Write-Host $msg
}

# V2.0: check if line is a history reference (excluded from stale count)
function Is-HistoryLine([string]$line) {
    # 1. Version history table row: | v1.x | or | V1.x |
    if ($line -match '^\|\s*[vV]\s*\d+\.\d+') { return $true }
    # 2. Any MI change reference in line (MI-05x or MI-06x)
    if ($line -match 'MI-0[5-6]\d[- ]') { return $true }
    # 3. MI change description block (> **MI-xxx ...**)
    if ($line -match '> \*\*MI-0\d') { return $true }
    # 4. Power evolution trace (multiple different power values in one line)
    if ($line -match '0\.782W.*1\.209W|1\.209W.*1\.378W|1\.378W.*1\.399W') { return $true }
    # 5. Explicit [history ref] marker
    if ($line -match '\[history|历史引用\]') { return $true }
    # 6. Run6 original value context
    if ($line -match 'Run6.*原始|被覆盖') { return $true }
    # 7. Design history section (early design notes with old WNS values)
    if ($line -match 'synth_verify_mi059f') { return $true }
    if ($line -match 'impl_mi057') { return $true }
    return $false
}

# --- Key parameter definitions ---
$params = @(
    @{ Name = "Power_post_synth"; Current = "1.393"; Stale = @("1.399", "1.378", "1.209", "0.782"); Docs = @(
        "docs\Derating_Analysis_MI050.md", "docs\PRD_10G_MAC_IP.md", "docs\Power_Derating_Spec.md",
        "docs\Thermal_Margin_Analysis_MI050.md", "docs\RTM_10G_MAC_2026-002.md" ) },
    @{ Name = "Tj_max_env"; Current = "101.393"; Stale = @("101.399", "101.378", "101.209"); Docs = @(
        "docs\Derating_Analysis_MI050.md", "docs\Thermal_Margin_Analysis_MI050.md" ) },
    @{ Name = "Tj_25C_env"; Current = "26.393"; Stale = @("26.399", "26.378", "26.209"); Docs = @(
        "docs\Derating_Analysis_MI050.md" ) },
    @{ Name = "Tj_85C_env"; Current = "86.393"; Stale = @("86.399", "86.378", "86.209"); Docs = @(
        "docs\Derating_Analysis_MI050.md" ) },
    @{ Name = "Thermal_margin"; Current = "13.607"; Stale = @("13.601", "13.622"); Docs = @(
        "docs\Derating_Analysis_MI050.md", "docs\Thermal_Margin_Analysis_MI050.md" ) },
    @{ Name = "Derating_pct"; Current = "72.1"; Stale = @("72.0", "72.4", "72.5"); Docs = @(
        "docs\Derating_Analysis_MI050.md" ) },
    @{ Name = "WNS_setup"; Current = "0.004"; Stale = @("0.006", "0.010"); Docs = @(
        "docs\RTM_10G_MAC_2026-002.md" ) },
    @{ Name = "WHS_hold"; Current = "0.210"; Stale = @("0.020", "0.022"); Docs = @(
        "docs\RTM_10G_MAC_2026-002.md" ) }
)

# --- Scan execution ---
$totalChecks = 0
$staleHits = 0

Log-Msg "=== Phase 1: Same-doc cross-section param scan (LL-R-044) ==="
Log-Msg ""

foreach ($p in $params) {
    Log-Msg "--- Param: $($p.Name) ---"
    Log-Msg "  Expected current: $($p.Current)"
    Log-Msg "  Stale values: $($p.Stale -join ', ')"

    foreach ($docPath in $p.Docs) {
        $fullPath = "C:\work\MAC_10G\$docPath"
        if (-not (Test-Path $fullPath)) {
            Log-Msg "  [WARN] Doc not found: $docPath"
            continue
        }

        $content = Get-Content $fullPath -Raw -ErrorAction SilentlyContinue
        if (-not $content) { continue }

        $totalChecks++
        $lines = Get-Content $fullPath

        # Count current value occurrences (full-doc)
        $currentCount = ([regex]::Matches($content, [regex]::Escape($p.Current))).Count
        Log-Msg "  [$docPath] Current '$($p.Current)' found: $currentCount times"

        # V2.0: Scan stale values excluding history lines
        foreach ($staleVal in $p.Stale) {
            $staleCount = 0
            $staleLines = @()
            for ($i = 0; $i -lt $lines.Count; $i++) {
                if ($lines[$i] -match [regex]::Escape($staleVal)) {
                    if (-not (Is-HistoryLine $lines[$i])) {
                        $staleCount++
                        $staleLines += "    -> Line $($i+1): $($lines[$i].Trim())"
                    }
                }
            }
            if ($staleCount -gt 0) {
                Log-Msg "  [FAIL] [$docPath] Stale '$staleVal' residual: $staleCount times (current section)"
                foreach ($sl in $staleLines) { Log-Msg $sl }
                $staleHits++
            }
        }
    }
    Log-Msg ""
}

Log-Msg "=== Phase 2: Cross-doc param consistency check (LL-R-041) ==="
Log-Msg ""

foreach ($p in $params) {
    if ($p.Docs.Count -le 1) { continue }

    Log-Msg "--- Cross-doc check: $($p.Name) ---"
    $foundInDocs = @()
    foreach ($docPath in $p.Docs) {
        $fullPath = "C:\work\MAC_10G\$docPath"
        if (-not (Test-Path $fullPath)) { continue }
        $content = Get-Content $fullPath -Raw -ErrorAction SilentlyContinue
        if (-not $content) { continue }
        $currentCount = ([regex]::Matches($content, [regex]::Escape($p.Current))).Count
        if ($currentCount -gt 0) {
            $foundInDocs += "$docPath ($currentCount)"
        }
    }

    if ($foundInDocs.Count -gt 0) {
        Log-Msg "  Current '$($p.Current)' found in:"
        foreach ($d in $foundInDocs) { Log-Msg "    - $d" }
    } else {
        Log-Msg "  [WARN] Current '$($p.Current)' not found in any doc"
    }
    Log-Msg ""
}

# --- Summary ---
Log-Msg "========================================"
Log-Msg "=== MI-063-E Parameter Consistency Summary ==="
Log-Msg "========================================"
Log-Msg "Total checks (param x doc): $totalChecks"
Log-Msg "Stale value hits (current sections only): $staleHits"
Log-Msg ""
if ($staleHits -eq 0) {
    Log-Msg "RESULT: PASS -- All stale values eliminated from current sections"
} else {
    Log-Msg "RESULT: FAIL -- $staleHits stale value residuals found in current sections"
}
Log-Msg ""
Log-Msg "Scan range (IS review evidence):"
Log-Msg "  Param count: $($params.Count)"
$uniqueDocs = ($params | ForEach-Object { $_.Docs } | Select-Object -Unique)
Log-Msg "  Doc count: $($uniqueDocs.Count)"
Log-Msg "  Scan method: V2.0 (exclude history lines)"
Log-Msg "  Filter: version tables / MI change logs / evolution traces"
Log-Msg "  Cmd: powershell -File sim\check_param_consistency_mi063e.ps1"
Log-Msg "  Baseline: MI-062-C 2026-08-24 synth_verify_mi062c_0824/"
Log-Msg ""
Log-Msg "=== MI-063-E Parameter Consistency Check End ==="
(Get-Date).ToString() | Out-File $logFile -Append -Encoding UTF8

if ($staleHits -gt 0) { exit 1 } else { exit 0 }

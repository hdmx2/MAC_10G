# check_param_consistency_mi063e.ps1
# MI-063-E / LL-R-044 tool: same-doc cross-section param scan + cross-doc check
# Usage: powershell -File check_param_consistency_mi063e.ps1
# Output: console + log file sim/check_param_consistency_mi063e_log.txt

$ErrorActionPreference = "Continue"
Set-Location "C:\work\MAC_10G"

$logFile = "C:\work\MAC_10G\sim\check_param_consistency_mi063e_log.txt"
"=== MI-063-E Parameter Consistency Check ===" | Out-File $logFile -Force
(Get-Date).ToString() | Out-File $logFile -Append

function Log-Msg($msg) {
    $msg | Out-File $logFile -Append
    Write-Host $msg
}

# --- Key parameter definitions ---
# Each param: Current value, Stale values (must be eliminated), Doc list
$params = @(
    @{ Name = "Power (post-synth)"; Current = "1.399"; Stale = @("1.378", "1.209", "0.782"); Docs = @(
        "docs\Derating_Analysis_MI050.md", "docs\PRD_10G_MAC_IP.md", "docs\Power_Derating_Spec.md",
        "docs\Thermal_Margin_Analysis_MI050.md", "docs\RTM_10G_MAC_2026-002.md" ) },
    @{ Name = "Tj (max env)"; Current = "101.399"; Stale = @("101.378", "101.209"); Docs = @(
        "docs\Derating_Analysis_MI050.md", "docs\Thermal_Margin_Analysis_MI050.md" ) },
    @{ Name = "Tj (25C env)"; Current = "26.399"; Stale = @("26.378", "26.209"); Docs = @(
        "docs\Derating_Analysis_MI050.md" ) },
    @{ Name = "Tj (85C env)"; Current = "86.399"; Stale = @("86.378", "86.209"); Docs = @(
        "docs\Derating_Analysis_MI050.md" ) },
    @{ Name = "Thermal margin"; Current = "13.601"; Stale = @("13.622"); Docs = @(
        "docs\Derating_Analysis_MI050.md", "docs\Thermal_Margin_Analysis_MI050.md" ) },
    @{ Name = "Derating pct"; Current = "72.0"; Stale = @("72.4", "72.5"); Docs = @(
        "docs\Derating_Analysis_MI050.md" ) },
    @{ Name = "WNS (setup)"; Current = "0.006"; Stale = @("0.010"); Docs = @(
        "docs\RTM_10G_MAC_2026-002.md" ) },
    @{ Name = "WHS (hold)"; Current = "0.210"; Stale = @("0.020", "0.022"); Docs = @(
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
    Log-Msg "  Stale values to eliminate: $($p.Stale -join ', ')"

    foreach ($docPath in $p.Docs) {
        $fullPath = "C:\work\MAC_10G\$docPath"
        if (-not (Test-Path $fullPath)) {
            Log-Msg "  [WARN] Doc not found: $docPath"
            continue
        }

        $content = Get-Content $fullPath -Raw -ErrorAction SilentlyContinue
        if (-not $content) { continue }

        $totalChecks++

        # Scan current value occurrences (full-doc, not section-limited)
        $currentCount = ([regex]::Matches($content, [regex]::Escape($p.Current))).Count
        Log-Msg "  [$docPath] Current '$($p.Current)' found: $currentCount times"

        # Scan stale value residuals (full-doc scan)
        foreach ($staleVal in $p.Stale) {
            $staleCount = ([regex]::Matches($content, [regex]::Escape($staleVal))).Count
            if ($staleCount -gt 0) {
                Log-Msg "  [FAIL] [$docPath] Stale '$staleVal' residual: $staleCount times"
                $staleHits++

                # Locate stale value line numbers (full-doc scan evidence)
                $lines = Get-Content $fullPath
                for ($i = 0; $i -lt $lines.Count; $i++) {
                    if ($lines[$i] -match [regex]::Escape($staleVal)) {
                        Log-Msg "    -> Line $($i+1): $($lines[$i].Trim())"
                    }
                }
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
Log-Msg "Stale value hits: $staleHits"
Log-Msg ""
if ($staleHits -eq 0) {
    Log-Msg "RESULT: PASS -- All stale values eliminated, cross-section consistent"
} else {
    Log-Msg "RESULT: FAIL -- $staleHits stale value residuals found, must re-propagate and re-run"
}
Log-Msg ""
Log-Msg "Scan range (IS review evidence):"
Log-Msg "  Param count: $($params.Count)"
$uniqueDocs = ($params | ForEach-Object { $_.Docs } | Select-Object -Unique)
Log-Msg "  Doc count: $($uniqueDocs.Count)"
Log-Msg "  Scan method: full-doc regex match (not section-limited grep)"
Log-Msg "  Review cmd: powershell -File sim\check_param_consistency_mi063e.ps1"
Log-Msg "  Log archive: sim\check_param_consistency_mi063e_log.txt"
Log-Msg ""
Log-Msg "=== MI-063-E Parameter Consistency Check End ==="
(Get-Date).ToString() | Out-File $logFile -Append

if ($staleHits -gt 0) { exit 1 } else { exit 0 }

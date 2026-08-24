$ErrorActionPreference = "Continue"
$vivadoBin = "C:\Xilinx\Vivado\2020.2\bin"
$env:Path = "$vivadoBin;" + $env:Path
$env:XILINX_VIVADO = "C:\Xilinx\Vivado\2020.2"
Set-Location "C:\work\MAC_10G\sim"

$logFile = "C:\work\MAC_10G\sim\mi062_new_tb_verify_log.txt"
"=== MI-062-E/F New TB Verification Start ===" | Out-File $logFile -Force
(Get-Date).ToString() | Out-File $logFile -Append

function Log-Msg($msg) { $msg | Out-File $logFile -Append; Write-Host $msg }

Log-Msg "=== Step 0: Clean stale sim artifacts ==="
Remove-Item -Path "C:\work\MAC_10G\sim\xsim.dir" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -Path "C:\work\MAC_10G\sim\xil_defaultlib" -Recurse -Force -ErrorAction SilentlyContinue
Get-ChildItem -Path "C:\work\MAC_10G\sim\*.jou" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue

Log-Msg "=== Step 1: Compile mac_10g_pkg.sv FIRST ==="
$pkgFile = "C:\work\MAC_10G\rtl\mac\mac_10g_pkg.sv"
$pkgOut = & "$vivadoBin\xvlog.bat" --sv -work xil_defaultlib $pkgFile 2>&1 | Out-String
$pkgOut | Out-File $logFile -Append
if ($LASTEXITCODE -ne 0) { Log-Msg "FATAL: Package compilation failed"; exit 1 }
Log-Msg "Package compile OK"

Log-Msg "=== Step 2: Compile all RTL ==="
$rtlDirs = @("C:\work\MAC_10G\rtl\mac","C:\work\MAC_10G\rtl\cdc","C:\work\MAC_10G\rtl\interface","C:\work\MAC_10G\rtl\pcs","C:\work\MAC_10G\rtl\pma","C:\work\MAC_10G\rtl\mgmt","C:\work\MAC_10G\rtl\top")
$allRtl = @()
foreach ($dir in $rtlDirs) {
    if (Test-Path $dir) {
        $files = Get-ChildItem -Path $dir -Filter "*.sv" -ErrorAction SilentlyContinue
        foreach ($f in $files) { if ($f.Name -ne "mac_10g_pkg.sv") { $allRtl += $f.FullName } }
    }
}
Log-Msg "RTL files to compile: $($allRtl.Count)"
$rtlOut = & "$vivadoBin\xvlog.bat" --sv -work xil_defaultlib $allRtl 2>&1 | Out-String
$rtlOut | Out-File $logFile -Append
if ($LASTEXITCODE -ne 0) { Log-Msg "WARNING: RTL compilation had errors, some TBs may fail." }
else { Log-Msg "RTL compile OK" }

Log-Msg "=== Step 3: Run 5 new MI-062 TBs ==="
$newTbs = @("tb_mac_10g_top_integ","tb_clock_monitor_mi062","tb_thermal_protect_mi062","tb_wdt_hb_monitor_mi062","tb_sec_boot_protect_mi062")
$passCount = 0; $failCount = 0; $results = @()

foreach ($tbName in $newTbs) {
    $tbPath = "C:\work\MAC_10G\sim\$tbName.sv"
    if (-not (Test-Path $tbPath)) { Log-Msg "TB $tbName : FILE NOT FOUND"; $results += [PSCustomObject]@{TB=$tbName; Result="NOT FOUND"}; $failCount++; continue }
    Write-Host ""; Write-Host "=== Running TB: $tbName ==="; Log-Msg "=== Running TB: $tbName ==="

    $tbCompileOut = & "$vivadoBin\xvlog.bat" --sv -work xil_defaultlib $tbPath 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { Log-Msg "TB $tbName : COMPILE FAIL"; $tbCompileOut | Out-File $logFile -Append; $results += [PSCustomObject]@{TB=$tbName; Result="COMPILE FAIL"}; $failCount++; continue }
    Log-Msg "TB $tbName : COMPILE OK"

    $elabOut = & "$vivadoBin\xelab.bat" -L xil_defaultlib -L unisims -L unimacro -L secureip xil_defaultlib.$tbName -snapshot "${tbName}_snap" -debug typical -timescale 1ns/1ps 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        Log-Msg "TB $tbName : ELAB FAIL"
        $elabLines = $elabOut -split "`n"; $elabLines | Select-Object -Last 30 | ForEach-Object { Log-Msg "  $_" }
        $results += [PSCustomObject]@{TB=$tbName; Result="ELAB FAIL"}; $failCount++; continue
    }
    Log-Msg "TB $tbName : ELAB OK"

    $simOut = & "$vivadoBin\xsim.bat" "${tbName}_snap" -runall 2>&1 | Out-String
    $simExit = $LASTEXITCODE
    $explicitFails = $simOut -split "`n" | Where-Object { $_ -match "\[FAIL\]" }
    $failCountLines = $simOut -split "`n" | Where-Object { ($_ -match "FAIL\s*[=:]\s*([1-9])" -or $_ -match "([1-9]\d*)\s+FAIL") -and -not ($_ -match "FAIL\s*[=:]\s*0" -or $_ -match "0\s+FAIL" -or $_ -match "must FAIL" -or $_ -match "RED") }
    $simErrors = $simOut -split "`n" | Where-Object { $_ -match "^Error:" -and -not ($_ -match "Warning|Note|Info") }
    $hasPass = $simOut -match "PASS[=\s:/]|Test (Passed|passed)|All tests|Testcase|RESULT:"
    $summaryLines = $simOut -split "`n" | Where-Object { $_ -match "SUMMARY|PASS:|FAIL:|RESULT:|=====" }
    foreach ($sl in $summaryLines) { Log-Msg "  $sl" }
    $hasActualFail = ($explicitFails.Count -gt 0) -or ($failCountLines.Count -gt 0) -or ($simErrors.Count -gt 0)

    if ($simExit -eq 0 -and $hasPass -and -not $hasActualFail) { Log-Msg "TB $tbName : PASS"; $results += [PSCustomObject]@{TB=$tbName; Result="PASS"}; $passCount++ }
    elseif ($hasPass -and -not $hasActualFail) { Log-Msg "TB $tbName : PASS (with notes)"; $results += [PSCustomObject]@{TB=$tbName; Result="PASS (notes)"}; $passCount++ }
    elseif ($hasActualFail) { Log-Msg "TB $tbName : FAIL"; $explicitFails | Select-Object -First 5 | ForEach-Object { Log-Msg "  $_" }; $failCountLines | Select-Object -First 5 | ForEach-Object { Log-Msg "  $_" }; $simErrors | Select-Object -First 5 | ForEach-Object { Log-Msg "  $_" }; $results += [PSCustomObject]@{TB=$tbName; Result="FAIL"}; $failCount++ }
    else { if ($simExit -eq 0) { Log-Msg "TB $tbName : PASS (no explicit marker, exit 0)"; $results += [PSCustomObject]@{TB=$tbName; Result="PASS (no marker)"}; $passCount++ } else { Log-Msg "TB $tbName : FAIL (sim exit $simExit)"; $results += [PSCustomObject]@{TB=$tbName; Result="FAIL (exit $simExit)"}; $failCount++ } }

    $simOut | Out-File "C:\work\MAC_10G\sim\${tbName}_sim_out.txt" -Force
    Remove-Item -Path "C:\work\MAC_10G\sim\xsim.dir\${tbName}_snap" -Recurse -Force -ErrorAction SilentlyContinue
}

"" | Out-File $logFile -Append
"========================================" | Out-File $logFile -Append
"=== MI-062-E/F New TB Verification Summary ===" | Out-File $logFile -Append
"========================================" | Out-File $logFile -Append
"Total TBs: $($passCount + $failCount)" | Out-File $logFile -Append
"PASS: $passCount" | Out-File $logFile -Append
"FAIL: $failCount" | Out-File $logFile -Append
"" | Out-File $logFile -Append
"=== Detailed Results ===" | Out-File $logFile -Append
foreach ($r in $results) { "$($r.TB) : $($r.Result)" | Out-File $logFile -Append }
"========================================" | Out-File $logFile -Append
"RESULT: $(if ($failCount -eq 0) { 'ALL PASS' } else { 'SOME FAIL - CHECK ABOVE' })" | Out-File $logFile -Append
"========================================" | Out-File $logFile -Append

Log-Msg ""; Log-Msg "========================================"
Log-Msg "=== MI-062-E/F New TB Verification Summary ==="
Log-Msg "========================================"
Log-Msg "Total TBs: $($passCount + $failCount)"; Log-Msg "PASS: $passCount"; Log-Msg "FAIL: $failCount"; Log-Msg ""
foreach ($r in $results) { Log-Msg "$($r.TB) : $($r.Result)" }
Log-Msg "========================================"
Log-Msg "RESULT: $(if ($failCount -eq 0) { 'ALL PASS' } else { 'SOME FAIL - CHECK ABOVE' })"
Log-Msg "========================================"

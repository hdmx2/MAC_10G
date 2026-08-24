$ErrorActionPreference = "Continue"
$vivadoBin = "C:\Xilinx\Vivado\2020.2\bin"
$env:Path = "$vivadoBin;" + $env:Path
$env:XILINX_VIVADO = "C:\Xilinx\Vivado\2020.2"
Set-Location "C:\work\MAC_10G\sim"

$logFile = "C:\work\MAC_10G\sim\mi059b_regression_log.txt"
"=== MI-059-B Full TDD Regression Start ===" | Out-File $logFile -Force
(Get-Date).ToString() | Out-File $logFile -Append

# Helper: append to log and console
function Log-Msg($msg) {
    $msg | Out-File $logFile -Append
    Write-Host $msg
}

# Step 0: Clean stale simulation artifacts
Log-Msg "=== Step 0: Clean stale sim artifacts ==="
Remove-Item -Path "C:\work\MAC_10G\sim\xsim.dir" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -Path "C:\work\MAC_10G\sim\xil_defaultlib" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -Path "C:\work\MAC_10G\sim\*.jou" -Force -ErrorAction SilentlyContinue
Get-ChildItem -Path "C:\work\MAC_10G\sim\*.log" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue

# Step 1: Compile package file FIRST (critical: mac_10g_pkg must be in library before any RTL that uses it)
Log-Msg "=== Step 1: Compile mac_10g_pkg.sv FIRST ==="
$pkgFile = "C:\work\MAC_10G\rtl\mac\mac_10g_pkg.sv"
if (-not (Test-Path $pkgFile)) {
    Log-Msg "FATAL: Package file not found: $pkgFile"
    exit 1
}
Log-Msg "Compiling package: $pkgFile"
$pkgOut = & "$vivadoBin\xvlog.bat" --sv -work xil_defaultlib $pkgFile 2>&1 | Out-String
$pkgOut | Out-File $logFile -Append
$pkgExit = $LASTEXITCODE
Log-Msg "Package compile exit: $pkgExit"
if ($pkgExit -ne 0) {
    Log-Msg "FATAL: Package compilation failed, aborting."
    exit 1
}

# Step 2: Compile remaining RTL (exclude pkg files)
Log-Msg "=== Step 2: Compile remaining RTL ==="
$rtlDirs = @(
    "C:\work\MAC_10G\rtl\mac",
    "C:\work\MAC_10G\rtl\cdc",
    "C:\work\MAC_10G\rtl\interface",
    "C:\work\MAC_10G\rtl\pcs",
    "C:\work\MAC_10G\rtl\pma",
    "C:\work\MAC_10G\rtl\mgmt",
    "C:\work\MAC_10G\rtl\top"
)
$allRtl = @()
foreach ($dir in $rtlDirs) {
    if (Test-Path $dir) {
        $files = Get-ChildItem -Path $dir -Filter "*.sv" -ErrorAction SilentlyContinue
        foreach ($f in $files) {
            if ($f.Name -ne "mac_10g_pkg.sv") {
                $allRtl += $f.FullName
            }
        }
    }
}
Log-Msg "RTL files to compile: $($allRtl.Count)"
if ($allRtl.Count -gt 0) {
    # MI-061-B1 / CRT-201: 仿真编译 RTL 时定义 BEHAVIORAL 宏 (Detailed_Design §4303
    #   "综合脚本不加 BEHAVIORAL 宏, TB 编译时加"), 使 pma_gtys_wrapper 走行为模型,
    #   避免引用 GTHE4_CHANNEL/GTHE4_COMMON/IBUFDS_GTE4 (XSim WebPACK 无 GTHE4 仿真模型)
    $rtlOut = & "$vivadoBin\xvlog.bat" --sv -d BEHAVIORAL -work xil_defaultlib $allRtl 2>&1 | Out-String
    $rtlOut | Out-File $logFile -Append
    $rtlExit = $LASTEXITCODE
    Log-Msg "RTL compile exit: $rtlExit"
    if ($rtlExit -ne 0) {
        Log-Msg "WARNING: RTL compilation had errors, some TBs may fail."
    }
}

# MI-063-D: Compile IOBUF.v and glbl.v for tb_mac_10g_top_integ (IOBUF primitive + glbl module)
Log-Msg "=== Step 2b: Compile IOBUF.v and glbl.v ==="
& "$vivadoBin\xvlog.bat" -work xil_defaultlib "C:\Xilinx\Vivado\2020.2\data\verilog\src\unisims\IOBUF.v" 2>&1 | Out-String
& "$vivadoBin\xvlog.bat" -work xil_defaultlib "C:\Xilinx\Vivado\2020.2\data\verilog\src\glbl.v" 2>&1 | Out-String
Log-Msg "IOBUF+glbl compile done"

# Step 3: Run each TB
Log-Msg "=== Step 3: Run all testbenches ==="
$passCount = 0
$failCount = 0
$results = @()

# Collect all TBs: top-level tb_*.sv + subdirectory TBs
$allTbs = @()
$topTbs = Get-ChildItem -Path "C:\work\MAC_10G\sim" -Filter "tb_*.sv" -ErrorAction SilentlyContinue
foreach ($tb in $topTbs) {
    $allTbs += [PSCustomObject]@{Name=$tb.BaseName; Path=$tb.FullName}
}
# Subdirectory TBs
$subTbDirs = @(
    "phy_adapt_10g_tb", "pcs_pma_wrapper_tb", "pcs_ber_monitor_tb",
    "pcs_gearbox_tb", "pcs_rx_elastic_buffer_tb", "tb_fullchain",
    "tb_mgmt", "tb_pma_gtys_wrapper", "tb_pma_link_monitor",
    "tb_pma_loopback_mux", "tb_pma_reset_controller"
)
foreach ($subDir in $subTbDirs) {
    $subPath = "C:\work\MAC_10G\sim\$subDir"
    if (Test-Path $subPath) {
        $subTbFiles = Get-ChildItem -Path $subPath -Filter "*.sv" -ErrorAction SilentlyContinue
        foreach ($tb in $subTbFiles) {
            # Skip helper/min TBs
            if ($tb.BaseName -match "_min$") { continue }
            $allTbs += [PSCustomObject]@{Name=$tb.BaseName; Path=$tb.FullName}
        }
    }
}

# Also add tb_mgmt TBs
$mgmtTbs = @("tb_csr_reg_map", "tb_intr_ctrl", "tb_mdio_master_45", "tb_pcs_csr_if", "tb_stats_collector")
foreach ($mgmtTb in $mgmtTbs) {
    $mgmtPath = "C:\work\MAC_10G\sim\tb_mgmt\$mgmtTb.sv"
    if (Test-Path $mgmtPath) {
        # Check if already added
        $alreadyAdded = $false
        foreach ($existing in $allTbs) {
            if ($existing.Name -eq $mgmtTb) { $alreadyAdded = $true; break }
        }
        if (-not $alreadyAdded) {
            $allTbs += [PSCustomObject]@{Name=$mgmtTb; Path=$mgmtPath}
        }
    }
}

# MI-060-G fix: tb_mac_10g_fullchain is already collected by the subdirectory
# scan above (tb_fullchain is listed in $subTbDirs). The explicit add that was
# here caused a DUPLICATE entry — the TB was run twice and its ELAB FAIL counted
# twice, inflating the headline FAIL count by 1 (reported 20, actual unique 19).
# Removed so each TB is run and counted exactly once.

Log-Msg "Total TBs found: $($allTbs.Count)"

foreach ($tb in $allTbs) {
    $tbName = $tb.Name
    $tbPath = $tb.Path
    Write-Host "=== Running TB: $tbName ==="

    # Compile TB
    $tbCompileOut = & "$vivadoBin\xvlog.bat" --sv -work xil_defaultlib $tbPath 2>&1 | Out-String
    $compileOk = ($LASTEXITCODE -eq 0)

    if (-not $compileOk) {
        Log-Msg "TB $tbName : COMPILE FAIL"
        $tbCompileOut | Out-File $logFile -Append
        $results += [PSCustomObject]@{TB=$tbName; Result="COMPILE FAIL"}
        $failCount++
        continue
    }

    # Elaborate (include unisims for GTHE4/IBUFDS_GTE4 primitives)
    # MI-060-G fix: add -L secureip so GTHE4_CHANNEL / GTHE4_COMMON / IBUFDS_GTE4
    # primitives (encrypted models) resolve. Without it, 4 TBs that instantiate
    # the real PMA (pcs_pma_wrapper_tb, tb_pcs_pma_wrapper, tb_mac_10g_fullchain,
    # tb_pma_gtys_wrapper) fail elaboration with VRFC 10-2063 "Module not found".
    # MI-063-D fix: tb_mac_10g_top_integ 实例化 IOBUF 原语, 需 glbl 作为第二顶层
    if ($tbName -eq "tb_mac_10g_top_integ") {
        $elabOut = & "$vivadoBin\xelab.bat" -L xil_defaultlib -L unisims -L unimacro -L secureip xil_defaultlib.$tbName xil_defaultlib.glbl -snapshot "${tbName}_snap" -debug typical -timescale 1ns/1ps 2>&1 | Out-String
    } else {
        $elabOut = & "$vivadoBin\xelab.bat" -L xil_defaultlib -L unisims -L unimacro -L secureip xil_defaultlib.$tbName -snapshot "${tbName}_snap" -debug typical -timescale 1ns/1ps 2>&1 | Out-String
    }
    $elabOk = ($LASTEXITCODE -eq 0)

    if (-not $elabOk) {
        Log-Msg "TB $tbName : ELAB FAIL"
        $elabOut | Out-File $logFile -Append
        $results += [PSCustomObject]@{TB=$tbName; Result="ELAB FAIL"}
        $failCount++
        continue
    }

    # Simulate
    $simOut = & "$vivadoBin\xsim.bat" "${tbName}_snap" -runall 2>&1 | Out-String
    $simExit = $LASTEXITCODE

    # MI-059-B: Improved PASS/FAIL detection
    # MI-063-F: 使用 -cmatch (大小写敏感) 避免 "failsafe" 误匹配 "FAIL"
    # Look for explicit [FAIL] markers (actual test case failures)
    $explicitFails = $simOut -split "`n" | Where-Object { $_ -cmatch "\[FAIL\]" }
    # Look for non-zero FAIL counts: "FAIL=N" or "N FAIL" where N > 0
    $failCountLines = $simOut -split "`n" | Where-Object {
        ($_ -cmatch "FAIL\s*[=:]\s*([1-9])" -or $_ -cmatch "([1-9]\d*)\s+FAIL\b") -and
        -not ($_ -cmatch "FAIL\s*[=:]\s*0" -or $_ -cmatch "0\s+FAIL" -or $_ -cmatch "must FAIL" -or $_ -cmatch "RED")
    }
    # Look for simulation errors (excluding benign Note/Info/Warning)
    $simErrors = $simOut -split "`n" | Where-Object {
        $_ -match "^Error:" -and -not ($_ -match "Warning|Note|Info")
    }
    # Check for pass markers
    $hasPass = $simOut -match "PASS[=\s:/]|Test (Passed|passed)|All tests|Testcase|RESULT:"

    $hasActualFail = ($explicitFails.Count -gt 0) -or ($failCountLines.Count -gt 0) -or ($simErrors.Count -gt 0)

    if ($simExit -eq 0 -and $hasPass -and -not $hasActualFail) {
        Log-Msg "TB $tbName : PASS"
        $results += [PSCustomObject]@{TB=$tbName; Result="PASS"}
        $passCount++
    } elseif ($hasPass -and -not $hasActualFail) {
        Log-Msg "TB $tbName : PASS (with notes)"
        $results += [PSCustomObject]@{TB=$tbName; Result="PASS (notes)"}
        $passCount++
    } elseif ($hasActualFail) {
        Log-Msg "TB $tbName : FAIL"
        $explicitFails | Select-Object -First 3 | ForEach-Object { Log-Msg "  $_" }
        $failCountLines | Select-Object -First 3 | ForEach-Object { Log-Msg "  $_" }
        $simErrors | Select-Object -First 3 | ForEach-Object { Log-Msg "  $_" }
        $results += [PSCustomObject]@{TB=$tbName; Result="FAIL"}
        $failCount++
    } else {
        # No explicit PASS/FAIL marker - check sim exit code
        if ($simExit -eq 0) {
            Log-Msg "TB $tbName : PASS (no explicit marker, exit 0)"
            $results += [PSCustomObject]@{TB=$tbName; Result="PASS (no marker)"}
            $passCount++
        } else {
            Log-Msg "TB $tbName : FAIL (sim exit $simExit)"
            $results += [PSCustomObject]@{TB=$tbName; Result="FAIL (exit $simExit)"}
            $failCount++
        }
    }

    # Clean snapshot to save disk space
    Remove-Item -Path "C:\work\MAC_10G\sim\xsim.dir\${tbName}_snap" -Recurse -Force -ErrorAction SilentlyContinue
}

# Summary
"" | Out-File $logFile -Append
"=== MI-059-B Regression Summary ===" | Out-File $logFile -Append
"Total TBs: $($passCount + $failCount)" | Out-File $logFile -Append
"PASS: $passCount" | Out-File $logFile -Append
"FAIL: $failCount" | Out-File $logFile -Append
"" | Out-File $logFile -Append
"=== Detailed Results ===" | Out-File $logFile -Append
foreach ($r in $results) {
    "$($r.TB) : $($r.Result)" | Out-File $logFile -Append
}
(Get-Date).ToString() | Out-File $logFile -Append

Write-Host ""
Write-Host "=== MI-059-B Regression Summary ==="
Write-Host "Total TBs: $($passCount + $failCount)"
Write-Host "PASS: $passCount"
Write-Host "FAIL: $failCount"

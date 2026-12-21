$ErrorActionPreference = "Continue"

# ============================================================================
# 回归入口: MI-059-B 全量 TDD 回归
#   - 根路径 / 工具链路径均可通过环境变量覆盖, 默认值保留原 Windows 环境:
#       MAC_10G_ROOT   仓库根 (默认 C:\work\MAC_10G)
#       XILINX_VIVADO  Vivado 安装根 (默认 C:\Xilinx\Vivado\2020.2)
#       SIM_TIMEOUT_SEC 单个 TB 仿真超时秒数 (默认 600)
#   - 编译宏统一 XSIM + BEHAVIORAL: SVA 参与编译, PMA 走行为模型
#   - 单 TB 仿真带超时, 日志按 BOM/字节特征识别 UTF-16, FAIL 判定不再吞含 RED 的行
# ============================================================================

$repoRoot   = if ($env:MAC_10G_ROOT) { $env:MAC_10G_ROOT } else { "C:\work\MAC_10G" }
$vivadoHome = if ($env:XILINX_VIVADO) { $env:XILINX_VIVADO } else { "C:\Xilinx\Vivado\2020.2" }
$vivadoBin  = Join-Path $vivadoHome "bin"
$simDir     = Join-Path $repoRoot "sim"
$timeoutSec = if ($env:SIM_TIMEOUT_SEC) { [int]$env:SIM_TIMEOUT_SEC } else { 600 }

$env:Path = "$vivadoBin;" + $env:Path
$env:XILINX_VIVADO = $vivadoHome
Set-Location $simDir

$logFile = Join-Path $simDir "mi059b_regression_log.txt"
"=== MI-059-B Full TDD Regression Start ===" | Out-File $logFile -Encoding UTF8 -Force
(Get-Date).ToString() | Out-File $logFile -Encoding UTF8 -Append

# Helper: append to log and console
function Log-Msg($msg) {
    $msg | Out-File $logFile -Encoding UTF8 -Append
    Write-Host $msg
}

# Helper: 读取日志文本, 兼容 UTF-16 (BOM 或无 BOM 的 0x00 交替) / UTF-8
function Read-LogText([string]$path) {
    if (-not (Test-Path $path)) { return "" }
    $bytes = [System.IO.File]::ReadAllBytes($path)
    if ($bytes.Length -eq 0) { return "" }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        return [System.Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2)
    }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
        return [System.Text.Encoding]::BigEndianUnicode.GetString($bytes, 2, $bytes.Length - 2)
    }
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        return [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
    }
    $probe = [Math]::Min($bytes.Length, 2000)
    $nul = 0
    for ($i = 0; $i -lt $probe; $i++) { if ($bytes[$i] -eq 0) { $nul++ } }
    if ($nul -gt ($probe / 4)) {
        return [System.Text.Encoding]::Unicode.GetString($bytes)
    }
    return [System.Text.Encoding]::UTF8.GetString($bytes)
}

# Step 0: Clean stale simulation artifacts
Log-Msg "=== Step 0: Clean stale sim artifacts ==="
Remove-Item -Path (Join-Path $simDir "xsim.dir") -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -Path (Join-Path $simDir "xil_defaultlib") -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -Path (Join-Path $simDir "*.jou") -Force -ErrorAction SilentlyContinue
Get-ChildItem -Path (Join-Path $simDir "*.log") -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue

# 编译宏: XSIM (SVA) + BEHAVIORAL (PMA 行为模型)
$xvlogDefs = @("-d", "XSIM", "-d", "BEHAVIORAL")

# Step 1: Compile package file FIRST (critical: mac_10g_pkg must be in library before any RTL that uses it)
Log-Msg "=== Step 1: Compile mac_10g_pkg.sv FIRST ==="
$pkgFile = Join-Path $repoRoot "rtl\mac\mac_10g_pkg.sv"
if (-not (Test-Path $pkgFile)) {
    Log-Msg "FATAL: Package file not found: $pkgFile"
    exit 1
}
Log-Msg "Compiling package: $pkgFile"
$pkgOut = & "$vivadoBin\xvlog.bat" --sv $xvlogDefs -work xil_defaultlib $pkgFile 2>&1 | Out-String
$pkgOut | Out-File $logFile -Encoding UTF8 -Append
$pkgExit = $LASTEXITCODE
Log-Msg "Package compile exit: $pkgExit"
if ($pkgExit -ne 0) {
    Log-Msg "FATAL: Package compilation failed, aborting."
    exit 1
}

# Step 2: Compile remaining RTL (exclude pkg files)
Log-Msg "=== Step 2: Compile remaining RTL ==="
$rtlDirs = @(
    (Join-Path $repoRoot "rtl\mac"),
    (Join-Path $repoRoot "rtl\cdc"),
    (Join-Path $repoRoot "rtl\interface"),
    (Join-Path $repoRoot "rtl\pcs"),
    (Join-Path $repoRoot "rtl\pma"),
    (Join-Path $repoRoot "rtl\mgmt"),
    (Join-Path $repoRoot "rtl\top")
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
    # BEHAVIORAL: pma_gtys_wrapper 走行为模型, 避免引用 GTHE4_CHANNEL/GTHE4_COMMON/IBUFDS_GTE4
    # XSIM: 使 `ifdef XSIM 的 SVA/cover 真正参与编译 (与 sim/Makefile 保持一致)
    $rtlOut = & "$vivadoBin\xvlog.bat" --sv $xvlogDefs -work xil_defaultlib $allRtl 2>&1 | Out-String
    $rtlOut | Out-File $logFile -Encoding UTF8 -Append
    $rtlExit = $LASTEXITCODE
    Log-Msg "RTL compile exit: $rtlExit"
    if ($rtlExit -ne 0) {
        Log-Msg "WARNING: RTL compilation had errors, some TBs may fail."
    }
}

# MI-063-D: Compile IOBUF.v and glbl.v for tb_mac_10g_top_integ (IOBUF primitive + glbl module)
Log-Msg "=== Step 2b: Compile IOBUF.v and glbl.v ==="
& "$vivadoBin\xvlog.bat" -work xil_defaultlib (Join-Path $vivadoHome "data\verilog\src\unisims\IOBUF.v") 2>&1 | Out-String
& "$vivadoBin\xvlog.bat" -work xil_defaultlib (Join-Path $vivadoHome "data\verilog\src\glbl.v") 2>&1 | Out-String
Log-Msg "IOBUF+glbl compile done"

# Step 3: Run each TB
Log-Msg "=== Step 3: Run all testbenches ==="
$passCount = 0
$failCount = 0
$results = @()

# Collect all TBs: top-level tb_*.sv + subdirectory TBs
$allTbs = @()
$topTbs = Get-ChildItem -Path $simDir -Filter "tb_*.sv" -ErrorAction SilentlyContinue
foreach ($tb in $topTbs) {
    # 0013: tb_phy_adapt_10g 已从回归清单移除 (phy_adapt_10g 为死模块, 未被顶层例化)
    if ($tb.BaseName -eq "tb_phy_adapt_10g") { continue }
    $allTbs += [PSCustomObject]@{Name=$tb.BaseName; Path=$tb.FullName}
}
# Subdirectory TBs
# 0013: "phy_adapt_10g_tb" 已从回归清单移除 (同上, 死模块 phy_adapt_10g 的 TB)
$subTbDirs = @(
    "pcs_pma_wrapper_tb", "pcs_ber_monitor_tb",
    "pcs_gearbox_tb", "pcs_rx_elastic_buffer_tb", "tb_fullchain",
    "tb_mgmt", "tb_pma_gtys_wrapper", "tb_pma_link_monitor",
    "tb_pma_loopback_mux", "tb_pma_reset_controller"
)
foreach ($subDir in $subTbDirs) {
    $subPath = Join-Path $simDir $subDir
    if (Test-Path $subPath) {
        $subTbFiles = Get-ChildItem -Path $subPath -Filter "*.sv" -ErrorAction SilentlyContinue
        foreach ($tb in $subTbFiles) {
            # Skip helper/min TBs
            if ($tb.BaseName -match "_min$") { continue }
            # 0015: tb_pcs_csr_if 仅测死模块 pcs_csr_if (顶层未例化), 移出回归
            if ($tb.BaseName -eq "tb_pcs_csr_if") { continue }
            $allTbs += [PSCustomObject]@{Name=$tb.BaseName; Path=$tb.FullName}
        }
    }
}

# Also add tb_mgmt TBs
# 0015: tb_pcs_csr_if 已移出 (pcs_csr_if 为死模块)
$mgmtTbs = @("tb_csr_reg_map", "tb_intr_ctrl", "tb_mdio_master_45", "tb_stats_collector")
foreach ($mgmtTb in $mgmtTbs) {
    $mgmtPath = Join-Path $simDir "tb_mgmt\$mgmtTb.sv"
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

Log-Msg "Total TBs found: $($allTbs.Count)"

foreach ($tb in $allTbs) {
    $tbName = $tb.Name
    $tbPath = $tb.Path
    Write-Host "=== Running TB: $tbName ==="

    # Compile TB
    $tbCompileOut = & "$vivadoBin\xvlog.bat" --sv $xvlogDefs -work xil_defaultlib $tbPath 2>&1 | Out-String
    $compileOk = ($LASTEXITCODE -eq 0)

    if (-not $compileOk) {
        Log-Msg "TB $tbName : COMPILE FAIL"
        $tbCompileOut | Out-File $logFile -Encoding UTF8 -Append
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
        $elabOut | Out-File $logFile -Encoding UTF8 -Append
        $results += [PSCustomObject]@{TB=$tbName; Result="ELAB FAIL"}
        $failCount++
        continue
    }

    # Simulate (带逐 TB 超时, 输出重定向到文件后按编码识别读回, 避免管道阻塞)
    #   通过临时 .cmd 启动, 规避 Start-Process 参数内嵌引号的转义问题
    $simLog = Join-Path $simDir ("xsim_{0}.log" -f $tbName)
    if (Test-Path $simLog) { Remove-Item -Path $simLog -Force -ErrorAction SilentlyContinue }
    $simCmdFile = Join-Path $simDir ("run_{0}.cmd" -f $tbName)
    $simCmdText = "@echo off`r`n`"$vivadoBin\xsim.bat`" `"${tbName}_snap`" -runall > `"$simLog`" 2>&1`r`n"
    Set-Content -Path $simCmdFile -Value $simCmdText -Encoding ASCII
    $simProc = Start-Process -FilePath "cmd.exe" -ArgumentList "/c", "`"$simCmdFile`"" -NoNewWindow -PassThru
    $timedOut = $false
    if (-not $simProc.WaitForExit($timeoutSec * 1000)) {
        $timedOut = $true
        try { Stop-Process -Id $simProc.Id -Force -ErrorAction SilentlyContinue } catch { }
        Log-Msg "TB $tbName : TIMEOUT after ${timeoutSec}s (killed)"
    }
    $simExit = if ($timedOut) { -9 } else { $simProc.ExitCode }
    $simOut = Read-LogText $simLog
    Remove-Item -Path $simCmdFile -Force -ErrorAction SilentlyContinue

    # MI-059-B: Improved PASS/FAIL detection
    # MI-063-F: 使用 -cmatch (大小写敏感) 避免 "failsafe" 误匹配 "FAIL"
    # Look for explicit [FAIL] markers (actual test case failures)
    $explicitFails = $simOut -split "`n" | Where-Object { $_ -cmatch "\[FAIL\]" }
    # Look for non-zero FAIL counts: "FAIL=N" or "N FAIL" where N > 0
    # 注意: 不再排除含 "RED" 的行 — RED/Expect-ALL-FAIL 阶段的真实 FAIL 必须计入
    $failCountLines = $simOut -split "`n" | Where-Object {
        ($_ -cmatch "FAIL\s*[=:]\s*([1-9])" -or $_ -cmatch "([1-9]\d*)\s+FAIL\b") -and
        -not ($_ -cmatch "FAIL\s*[=:]\s*0" -or $_ -cmatch "0\s+FAIL" -or $_ -cmatch "must FAIL")
    }
    # Look for simulation errors (excluding benign Note/Info/Warning)
    $simErrors = $simOut -split "`n" | Where-Object {
        $_ -match "^Error:" -and -not ($_ -match "Warning|Note|Info")
    }
    # Check for pass markers
    # 0013: RESULT: PASS/FAIL 为强判定 — RESULT: FAIL 必判失败; 单独 "RESULT:" 不再算 PASS 证据
    $explicitResultFail = $simOut -match "RESULT:\s*FAIL"
    $explicitResultPass = $simOut -match "RESULT:\s*PASS"
    $hasPass = $simOut -match "PASS[=\s:/]|Test (Passed|passed)|All tests|Testcase|RESULT:\s*PASS|\[TC PASS\]"

    $hasActualFail = ($explicitFails.Count -gt 0) -or ($failCountLines.Count -gt 0) -or ($simErrors.Count -gt 0) -or $timedOut -or $explicitResultFail

    $tbResult = ""
    if ($hasActualFail) {
        $tbResult = "FAIL"
        Log-Msg "TB $tbName : FAIL"
        $explicitFails | Select-Object -First 3 | ForEach-Object { Log-Msg "  $_" }
        $failCountLines | Select-Object -First 3 | ForEach-Object { Log-Msg "  $_" }
        $simErrors | Select-Object -First 3 | ForEach-Object { Log-Msg "  $_" }
        $results += [PSCustomObject]@{TB=$tbName; Result="FAIL"}
        $failCount++
    } elseif ($simExit -eq 0 -and $hasPass -and -not $explicitResultFail) {
        $tbResult = "PASS"
        Log-Msg "TB $tbName : PASS"
        $results += [PSCustomObject]@{TB=$tbName; Result="PASS"}
        $passCount++
    } else {
        # P0-03: 删除旧 "PASS (with notes)" 宽判据 —— 该分支在 exit≠0 且日志出现任意
        #   PASS 字样时仍记 PASS, 是可利用的假 PASS 通道。现在退出码非 0 一律判 FAIL。
        # 保留旧行为: 退出码 0 且无显式标记 (无自检 TB) → "PASS (no marker)",
        #   结果串本身标注判定强度弱, 不作为强判定证据。
        if ($simExit -eq 0 -and -not $explicitResultFail) {
            $tbResult = "PASS"
            Log-Msg "TB $tbName : PASS (no explicit marker, exit 0)"
            $results += [PSCustomObject]@{TB=$tbName; Result="PASS (no marker)"}
            $passCount++
        } else {
            $tbResult = "FAIL"
            $reason = if ($simExit -ne 0) { "sim exit $simExit" } else { "RESULT: FAIL" }
            Log-Msg "TB $tbName : FAIL ($reason)"
            $results += [PSCustomObject]@{TB=$tbName; Result="FAIL ($reason)"}
            $failCount++
        }
    }

    # tb_pcs_csr_if 只打印 [TC PASS]/[TC FAIL], 无 RESULT: 行 — 补一条统一汇总行
    if ($tbName -eq "tb_pcs_csr_if") {
        Log-Msg "[tb_pcs_csr_if] RESULT: $tbResult"
    }

    # Clean snapshot to save disk space
    Remove-Item -Path (Join-Path $simDir "xsim.dir\${tbName}_snap") -Recurse -Force -ErrorAction SilentlyContinue
}

# Summary
"" | Out-File $logFile -Encoding UTF8 -Append
"=== MI-059-B Regression Summary ===" | Out-File $logFile -Encoding UTF8 -Append
"Total TBs: $($passCount + $failCount)" | Out-File $logFile -Encoding UTF8 -Append
"PASS: $passCount" | Out-File $logFile -Encoding UTF8 -Append
"FAIL: $failCount" | Out-File $logFile -Encoding UTF8 -Append
"" | Out-File $logFile -Encoding UTF8 -Append
"=== Detailed Results ===" | Out-File $logFile -Encoding UTF8 -Append
foreach ($r in $results) {
    "$($r.TB) : $($r.Result)" | Out-File $logFile -Encoding UTF8 -Append
}
(Get-Date).ToString() | Out-File $logFile -Encoding UTF8 -Append

Write-Host ""
Write-Host "=== MI-059-B Regression Summary ==="
Write-Host "Total TBs: $($passCount + $failCount)"
Write-Host "PASS: $passCount"
Write-Host "FAIL: $failCount"

# 回归失败以非零退出码上报 (供 CI / 批处理判断)
if ($failCount -gt 0) { exit 1 } else { exit 0 }

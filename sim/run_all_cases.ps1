#Requires -Version 5.1
<#
============================================================================
 sim/run_all_cases.ps1 — MAC_10G 全 case 回归入口 (MI-064)
============================================================================
 与 run_regression_mi059b.ps1 的关系:
   - mi059b 用通配符/目录硬编码挑选 TB, 且遗漏 tb/ 与 cocotb 用例;
   - 本脚本以 sim/cases_manifest.json 为唯一清单 (逐 case 有 status/超时/判定强度),
     不再靠通配符推断, 新增或排除用例只改清单。

 约定:
   - 编译宏固定 -d XSIM -d BEHAVIORAL (SVA 参与编译, PMA 走行为模型);
   - 包文件 rtl/mac/mac_10g_pkg.sv 最先编译;
   - 每个 TB 独立编译到独立库 tb_<case>, 避免 TB 内自带原语占位模型
     (tb_pma_qpll_wrapper 的 IBUFDS_GTE4/GTHE4_COMMON) 污染后续 case;
   - 逐 case 超时: 超时后 taskkill /T 杀掉整个进程树;
   - 所有日志 UTF-8 (无 BOM); CSV 用 UTF-8 BOM 便于 Excel 打开中文;
   - 逐 case 结果: PASS / FAIL / TIMEOUT / COMPILE_ERROR / NOT_RUN;
   - 任一 FAIL/TIMEOUT/COMPILE_ERROR → exit 1;
     环境不具备 (缺 xvlog/xelab/xsim) → 全 case NOT_RUN + exit 2。

 用法 (Windows PowerShell, 在仓库根或任意目录):
   powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1
   powershell ... -File sim\run_all_cases.ps1 -IncludeOptional
   powershell ... -File sim\run_all_cases.ps1 -Case tb_mac_10g,tb_vlan_tag_10g
   powershell ... -File sim\run_all_cases.ps1 -RepoRoot D:\work\MAC_10G -VivadoHome D:\Xilinx\Vivado\2020.2
============================================================================
#>
[CmdletBinding()]
param(
    # P0-05: 默认根目录由脚本位置推导 (sim/ 的上一级), 不再硬编码绝对路径;
    #   $env:MAC_10G_ROOT 仍优先, 也可用 -RepoRoot 显式指定。
    [string]$RepoRoot = $(if ($env:MAC_10G_ROOT) { $env:MAC_10G_ROOT } else { Split-Path -Parent $PSScriptRoot }),
    [string]$VivadoHome = $(if ($env:XILINX_VIVADO) { $env:XILINX_VIVADO } else { "C:\Xilinx\Vivado\2020.2" }),
    [int]$DefaultTimeoutSec = 600,
    [string[]]$Case = @(),
    [switch]$IncludeOptional,
    [switch]$KeepSnapshots,
    [switch]$SkipClean,
    [string]$OutDir = ""
)

$ErrorActionPreference = "Continue"

# ---------- 控制台与路径 ----------
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [System.Text.Encoding]::UTF8
} catch { }

$repoRoot   = (Resolve-Path -LiteralPath $RepoRoot).Path
$vivadoBin  = Join-Path $VivadoHome "bin"
$simDir     = Join-Path $repoRoot "sim"
$manifestPath = Join-Path $simDir "cases_manifest.json"
$outDir     = if ($OutDir -ne "") { $OutDir } else { Join-Path $simDir "fullcase_results" }
$script:utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:utf8Bom   = New-Object System.Text.UTF8Encoding($true)
$script:runLog    = Join-Path $outDir "fullcase_run.log"

function Write-Log {
    param([string]$Text, [string]$Level = "INFO")
    $line = "[{0}] [{1}] {2}" -f (Get-Date).ToString("HH:mm:ss"), $Level, $Text
    Write-Host $line
    try { [System.IO.File]::AppendAllText($script:runLog, $line + "`r`n", $script:utf8NoBom) } catch { }
}

function Read-LogTextUtf8 {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return "" }
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -eq 0) { return "" }
    # XSim 在中文 Windows 上可能吐 GBK/UTF-16; 这里按 BOM 判定, 其余统一按 UTF-8 读取
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        return [System.Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2)
    }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
        return [System.Text.Encoding]::BigEndianUnicode.GetString($bytes, 2, $bytes.Length - 2)
    }
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        return [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
    }
    return [System.Text.Encoding]::UTF8.GetString($bytes)
}

function Save-LogText {
    param([string]$Path, [string]$Text)
    [System.IO.File]::WriteAllText($Path, $Text, $script:utf8NoBom)
}

# ---------- 判定 ----------
# PASS 判定强度:
#   strict → 必须出现显式 PASS 证据 (RESULT: PASS / [PASS] / [TC PASS] / "n/m PASS" 且 n>=1)
#   exit   → TB 无自检, 仅凭 xsim 退出码 (清单里已标注, 不掩盖问题)
# P0-03: 假 PASS 通道封堵 —
#   - PASS 计数必须为正: "PASS: 0" / "0/8 PASS" 不作为 PASS 证据 (否则 0 条通过也判 PASS);
#   - 超时看护文本 (TIMEOUT 句式) 一律计失败证据, 不再只依赖外部 kill 的 TimedOut;
#   - 12 条看护 TB 已改为 `[FAIL] TIMEOUT` + $fatal(1), 39 条无 $fatal 的 TB 已补失败退出。
function Get-CaseVerdict {
    param(
        [string]$Text,
        [string]$Judge,
        [int]$ExitCode,
        [bool]$TimedOut
    )
    if ($TimedOut) {
        return @{ Result = "TIMEOUT"; Stage = "sim"; Evidence = "超过清单 timeout_sec 被强制终止" }
    }

    $lines = $Text -split "`r?`n"
    $failEvidence = @()
    $passEvidence = @()
    foreach ($ln in $lines) {
        if ($ln.Trim() -eq "") { continue }
        # 预期失败/红相位说明行不算失败证据
        if ($ln -match '(?i)expected\s+FAIL|must\s+FAIL|预期.{0,6}FAIL|RED\s+PHASE\s*[:：]') { }
        elseif ($ln -match '\[FAIL\]|\[TC\s*FAIL\]|-\s*FAIL\s*$|-\s*FAIL[:：\s]') { $failEvidence += $ln; continue }
        else {
            # 计数写法: "FAIL: 3" / "FAIL=3" / "3 FAIL" / "12/15 PASS, 3 FAIL"
            # 先把 "PASS: 4" 抹掉, 否则 "PASS: 4 FAIL: 0" 会把 4 误当成 FAIL 计数
            $probe = $ln -replace '(?i)PASS\s*[:=]\s*\d+', 'PASS_N'
            $mEq = [regex]::Match($probe, '(?i)FAIL\s*[=:]\s*(\d+)')
            if ($mEq.Success) {
                if ([int]$mEq.Groups[1].Value -gt 0) { $failEvidence += $ln; continue }
            } else {
                $m = [regex]::Match($probe, '(?i)(\d+)\s+FAIL\b')
                if ($m.Success -and [int]$m.Groups[1].Value -gt 0) { $failEvidence += $ln; continue }
            }
        }
        if ($ln -match '(?i)^\s*(ERROR|FATAL)\s*:') { $failEvidence += $ln; continue }
        # P0-03: 超时看护文本判失败。只认“看护句式”, 不用裸 TIMEOUT 子串,
        #   否则 wdt_timeout_o / TIMEOUT_CYCLES / "TC-002: WAIT_PLL timeout" 这类正常输出会误判。
        if ($ln -match '\[\s*FAIL\s*\]\s*TIMEOUT|^\s*TIMEOUT\b|\[TIMEOUT\]|GLOBAL\s+TIMEOUT|Simulation\s+timeout|仿真超时') { $failEvidence += $ln; continue }
        # P0-03: PASS 证据必须 > 0 条用例; 拒绝 "PASS: 0" 与 "0/8 PASS"
        if ($ln -match 'RESULT:\s*PASS|\[PASS\]|\[TC\s*PASS\]|(?i)[1-9]\d*/\d+\s+PASS|(?i)PASS\s*[:=]\s*[1-9]') { $passEvidence += $ln }
    }

    if ($failEvidence.Count -gt 0) {
        return @{ Result = "FAIL"; Stage = "sim"; Evidence = $failEvidence[0].Trim() }
    }
    if ($ExitCode -ne 0) {
        return @{ Result = "FAIL"; Stage = "sim"; Evidence = "xsim 退出码 $ExitCode" }
    }
    if ($Judge -eq "exit") {
        return @{ Result = "PASS"; Stage = "sim"; Evidence = "无自检 TB, 仅退出码 0 (判定强度弱)" }
    }
    if ($passEvidence.Count -gt 0) {
        return @{ Result = "PASS"; Stage = "sim"; Evidence = $passEvidence[0].Trim() }
    }
    return @{ Result = "FAIL"; Stage = "sim"; Evidence = "未找到 PASS 证据 (strict 判定, 退出码 0 不足以判 PASS)" }
}

# ---------- 载入清单 ----------
if (-not (Test-Path -LiteralPath $manifestPath)) {
    Write-Host "FATAL: 未找到清单 $manifestPath" -ForegroundColor Red
    exit 2
}
try {
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
} catch {
    Write-Host "FATAL: 清单解析失败 $manifestPath : $_" -ForegroundColor Red
    exit 2
}

New-Item -ItemType Directory -Force -Path $outDir | Out-Null
Save-LogText -Path $script:runLog -Text ""
Write-Log "=== MAC_10G 全 case 回归 (MI-064) ==="
Write-Log "repoRoot   = $repoRoot"
Write-Log "vivadoHome = $VivadoHome"
Write-Log "manifest   = $manifestPath"
Write-Log "outDir     = $outDir"

# ---------- 用例筛选 ----------
# -File 调用时 "a,b" 会被当成单个字符串, 这里统一按逗号拆分, 同时支持 -Case a -Case b
$caseFilter = @()
foreach ($v in $Case) {
    foreach ($part in ([string]$v -split ',')) {
        if ($part.Trim() -ne "") { $caseFilter += $part.Trim() }
    }
}
$selected = @()
foreach ($c in $manifest.cases) {
    $st = [string]$c.status
    if ($st -eq "excluded") { continue }
    if ($st -eq "optional" -and -not $IncludeOptional) { continue }
    if ($caseFilter.Count -gt 0) {
        $hit = $false
        foreach ($want in $caseFilter) {
            if ($c.name -eq $want -or $c.id -eq $want -or $c.top -eq $want) { $hit = $true; break }
        }
        if (-not $hit) { continue }
    }
    $selected += $c
}
if ($selected.Count -eq 0) {
    Write-Log "没有匹配的 case (检查 -Case 参数或清单 status)" "ERROR"
    exit 2
}
Write-Log "选中 case 数: $($selected.Count) (optional=$IncludeOptional)"

# ---------- 环境探测 ----------
$toolPaths = @{
    xvlog = Join-Path $vivadoBin "xvlog.bat"
    xelab = Join-Path $vivadoBin "xelab.bat"
    xsim  = Join-Path $vivadoBin "xsim.bat"
}
$missingTools = @()
foreach ($k in $toolPaths.Keys) {
    if (-not (Test-Path -LiteralPath $toolPaths[$k])) { $missingTools += $toolPaths[$k] }
}

$results = @()
if ($missingTools.Count -gt 0) {
    Write-Log "缺少仿真器: $($missingTools -join ', ')" "ERROR"
    Write-Log "所有动态 case 标记 NOT_RUN (本环境不具备 Vivado 2020.2 XSim)" "ERROR"
    foreach ($c in $selected) {
        $results += [PSCustomObject]@{
            id = $c.id; name = $c.name; top = $c.top; category = $c.category
            status = $c.status; result = "NOT_RUN"; stage = "preflight"
            duration_s = 0; exit_code = ""
            log = ""; evidence = "缺 xvlog/xelab/xsim"; note = ""
        }
    }
    $envOk = $false
} else {
    $envOk = $true
    foreach ($k in $toolPaths.Keys) {
        $exe = $toolPaths[$k]
        $v = & $exe -version 2>&1 | Out-String
        Write-Log ("{0}: {1}" -f $k, (($v -split "`r?`n") | Where-Object { $_.Trim() -ne "" } | Select-Object -First 1))
    }
}

# ---------- 编译阶段 ----------
$compileOk = $false
if ($envOk) {
    $env:Path = "$vivadoBin;" + $env:Path
    $env:XILINX_VIVADO = $VivadoHome
    Push-Location $simDir

    if (-not $SkipClean) {
        Write-Log "清理陈旧仿真产物 (xsim.dir / xil_defaultlib / *.jou)"
        Remove-Item -Path (Join-Path $simDir "xsim.dir") -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -Path (Join-Path $simDir "xil_defaultlib") -Recurse -Force -ErrorAction SilentlyContinue
        Get-ChildItem -Path $simDir -Filter "*.jou" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    }

    $xvlogDefs = @("-d", "XSIM", "-d", "BEHAVIORAL")
    $xvlogExe = $toolPaths.xvlog
    $xelabExe = $toolPaths.xelab
    $xsimExe  = $toolPaths.xsim
    $pkgRel = [string]$manifest.compile.package_first
    $pkgPath = Join-Path $repoRoot ($pkgRel -replace "/", "\")

    Write-Log "=== 阶段 1/3: 编译包文件 $pkgRel ==="
    $pkgLog = Join-Path $outDir "00_compile_pkg.log"
    $pkgOut = & $xvlogExe --sv $xvlogDefs -work xil_defaultlib $pkgPath 2>&1 | Out-String
    Save-LogText -Path $pkgLog -Text $pkgOut
    if ($LASTEXITCODE -ne 0) {
        Write-Log "包文件编译失败 (exit $LASTEXITCODE), 见 $pkgLog" "ERROR"
    } else {
        Write-Log "包文件编译 OK"

        Write-Log "=== 阶段 2/3: 编译 RTL ==="
        $rtlFiles = @()
        foreach ($d in $manifest.compile.rtl_dirs) {
            $dir = Join-Path $repoRoot ($d -replace "/", "\")
            if (-not (Test-Path -LiteralPath $dir)) { continue }
            foreach ($f in (Get-ChildItem -Path $dir -Filter "*.sv" -ErrorAction SilentlyContinue)) {
                if ($manifest.compile.exclude_from_rtl -contains $f.Name) { continue }
                $rtlFiles += $f.FullName
            }
        }
        $rtlLog = Join-Path $outDir "00_compile_rtl.log"
        if ($rtlFiles.Count -eq 0) {
            Save-LogText -Path $rtlLog -Text "FATAL: rtl_dirs 下未收集到任何 .sv (检查 -RepoRoot)"
            $rtlExit = 1
        } else {
            $rtlOut = & $xvlogExe --sv $xvlogDefs -work xil_defaultlib $rtlFiles 2>&1 | Out-String
            Save-LogText -Path $rtlLog -Text $rtlOut
            $rtlExit = $LASTEXITCODE
        }
        Write-Log "RTL 文件数: $($rtlFiles.Count), 编译 exit: $rtlExit"

        Write-Log "=== 阶段 2b/3: 编译 IOBUF.v / glbl.v (unisim + 全局复位) ==="
        $utilLog = Join-Path $outDir "00_compile_utils.log"
        $utilOut = ""
        foreach ($src in $manifest.compile.extra_sources) {
            $p = [string]$src -replace '\$VIVADO_HOME', $VivadoHome
            $p = $p -replace "/", "\"
            if (-not (Test-Path -LiteralPath $p)) {
                $utilOut += "MISSING: $p`r`n"
                continue
            }
            $utilOut += (& $xvlogExe -work xil_defaultlib $p 2>&1 | Out-String)
        }
        Save-LogText -Path $utilLog -Text $utilOut

        if ($rtlExit -ne 0) {
            Write-Log "RTL 编译失败, 全部 case 记 COMPILE_ERROR(stage=rtl)" "ERROR"
            foreach ($c in $selected) {
                $results += [PSCustomObject]@{
                    id = $c.id; name = $c.name; top = $c.top; category = $c.category
                    status = $c.status; result = "COMPILE_ERROR"; stage = "rtl"
                    duration_s = 0; exit_code = $rtlExit
                    log = $rtlLog; evidence = "RTL 编译失败"; note = ""
                }
            }
        } else {
            $compileOk = $true
        }
    }
    if (-not $compileOk -and $results.Count -eq 0) {
        # 包编译失败
        foreach ($c in $selected) {
            $results += [PSCustomObject]@{
                id = $c.id; name = $c.name; top = $c.top; category = $c.category
                status = $c.status; result = "COMPILE_ERROR"; stage = "pkg"
                duration_s = 0; exit_code = 1
                log = $pkgLog; evidence = "包文件编译失败"; note = ""
            }
        }
    }
    Pop-Location
}

# ---------- 逐 case 执行 ----------
if ($compileOk) {
    $env:Path = "$vivadoBin;" + $env:Path
    $env:XILINX_VIVADO = $VivadoHome
    $xvlogExe = $toolPaths.xvlog
    $xelabExe = $toolPaths.xelab
    $xsimExe  = $toolPaths.xsim
    $xvlogDefs = @("-d", "XSIM", "-d", "BEHAVIORAL")
    Push-Location $simDir

    $idx = 0
    foreach ($c in $selected) {
        $idx++
        $name = [string]$c.name
        $top  = [string]$c.top
        $lib  = ("tb_" + $name) -replace '[^A-Za-z0-9_]', '_'
        $snap = "${name}_snap"
        $tbPath = Join-Path $repoRoot ([string]$c.file -replace "/", "\")
        $toSec = if ([int]$c.timeout_sec -gt 0) { [int]$c.timeout_sec } else { $DefaultTimeoutSec }
        $sw = [System.Diagnostics.Stopwatch]::StartNew()

        $compileLog = Join-Path $outDir ("{0}.compile.log" -f $name)
        $elabLog    = Join-Path $outDir ("{0}.elab.log" -f $name)
        $simLogPath = Join-Path $outDir ("{0}.sim.log" -f $name)

        Write-Host ("[{0}/{1}] {2} ... " -f $idx, $selected.Count, $name) -NoNewline

        $verdict = $null
        if (-not (Test-Path -LiteralPath $tbPath)) {
            $verdict = @{ Result = "COMPILE_ERROR"; Stage = "compile"; Evidence = "TB 文件不存在: $tbPath" }
        } else {
            # 1) 编译 TB 到独立库
            $cOut = & $xvlogExe --sv $xvlogDefs -work $lib $tbPath 2>&1 | Out-String
            Save-LogText -Path $compileLog -Text $cOut
            if ($LASTEXITCODE -ne 0) {
                $verdict = @{ Result = "COMPILE_ERROR"; Stage = "compile"; Evidence = "xvlog exit $LASTEXITCODE" }
            }
        }

        if ($null -eq $verdict) {
            # 2) 详细化
            $elabArgs = @("-L", $lib, "-L", "xil_defaultlib", "-L", "unisims", "-L", "unimacro", "-L", "secureip",
                          "$lib.$top", "-snapshot", $snap, "-debug", "typical", "-timescale", "1ns/1ps")
            if ($c.needs_glbl) { $elabArgs += "xil_defaultlib.glbl" }
            $eOut = & $xelabExe @elabArgs 2>&1 | Out-String
            Save-LogText -Path $elabLog -Text $eOut
            if ($LASTEXITCODE -ne 0) {
                $verdict = @{ Result = "COMPILE_ERROR"; Stage = "elab"; Evidence = "xelab exit $LASTEXITCODE" }
            }
        }

        if ($null -eq $verdict) {
            # 3) 仿真 + 逐 case 超时 (经 .cmd 启动, 规避参数引号转义; taskkill /T 杀进程树)
            if (Test-Path -LiteralPath $simLogPath) { Remove-Item -LiteralPath $simLogPath -Force -ErrorAction SilentlyContinue }
            $cmdFile = Join-Path $outDir ("run_{0}.cmd" -f $name)
            $cmdText = "@echo off`r`n`"$xsimExe`" `"$snap`" -runall > `"$simLogPath`" 2>&1`r`n"
            Set-Content -LiteralPath $cmdFile -Value $cmdText -Encoding Ascii
            $proc = Start-Process -FilePath "cmd.exe" -ArgumentList "/c", "`"$cmdFile`"" -NoNewWindow -PassThru
            $timedOut = $false
            if (-not $proc.WaitForExit($toSec * 1000)) {
                $timedOut = $true
                & taskkill.exe /F /T /PID $proc.Id 2>&1 | Out-Null
                try { $proc.WaitForExit(10000) | Out-Null } catch { }
            }
            $simExit = if ($timedOut) { -9 } else { $proc.ExitCode }
            Remove-Item -LiteralPath $cmdFile -Force -ErrorAction SilentlyContinue
            $simText = Read-LogTextUtf8 -Path $simLogPath
            $verdict = Get-CaseVerdict -Text $simText -Judge ([string]$c.judge) -ExitCode $simExit -TimedOut $timedOut
            $verdict["ExitCode"] = $simExit
        }

        $sw.Stop()
        $dur = [math]::Round($sw.Elapsed.TotalSeconds, 1)
        $logForCase = switch ($verdict.Stage) {
            "compile" { $compileLog }
            "elab"    { $elabLog }
            default   { $simLogPath }
        }
        $results += [PSCustomObject]@{
            id = $c.id; name = $name; top = $top; category = $c.category
            status = $c.status; result = $verdict.Result; stage = $verdict.Stage
            duration_s = $dur
            exit_code = $(if ($verdict.ContainsKey("ExitCode")) { $verdict.ExitCode } else { "" })
            log = $logForCase
            evidence = $verdict.Evidence
            note = [string]$c.notes
        }

        $color = "Green"
        if ($verdict.Result -ne "PASS") { $color = "Red" }
        Write-Host ("{0} ({1}s, {2})" -f $verdict.Result, $dur, $verdict.Stage) -ForegroundColor $color

        # 释放每个 case 的库与快照, 控制磁盘占用
        if (-not $KeepSnapshots) {
            Remove-Item -Path (Join-Path $simDir "xsim.dir\$snap") -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path (Join-Path $simDir "xsim.dir\$lib") -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    Pop-Location
}

# ---------- 汇总 ----------
$all      = @($results)
$passN    = @($all | Where-Object { $_.result -eq "PASS" }).Count
$failN    = @($all | Where-Object { $_.result -eq "FAIL" }).Count
$timeoutN = @($all | Where-Object { $_.result -eq "TIMEOUT" }).Count
$compN    = @($all | Where-Object { $_.result -eq "COMPILE_ERROR" }).Count
$notRunN  = @($all | Where-Object { $_.result -eq "NOT_RUN" }).Count
$totalDur = ($all | Measure-Object -Property duration_s -Sum).Sum
if ($null -eq $totalDur) { $totalDur = 0 }

Write-Log ""
Write-Log "=== 全 case 回归汇总 ==="
Write-Log ("Total: {0}  PASS: {1}  FAIL: {2}  TIMEOUT: {3}  COMPILE_ERROR: {4}  NOT_RUN: {5}" -f `
    $all.Count, $passN, $failN, $timeoutN, $compN, $notRunN)
Write-Log ("总耗时: {0}s (参考清单预估约 {1}s)" -f ([math]::Round($totalDur, 1)), `
    (($selected | Measure-Object -Property est_sec -Sum).Sum))

# CSV (UTF-8 BOM, Excel 友好)
$csvPath = Join-Path $outDir "fullcase_results.csv"
$csvRows = @()
foreach ($r in $all) {
    $csvRows += [PSCustomObject]@{
        id = $r.id; name = $r.name; category = $r.category; status = $r.status
        result = $r.result; stage = $r.stage; duration_s = $r.duration_s
        exit_code = $r.exit_code; evidence = $r.evidence; log = $r.log; note = $r.note
    }
}
$csvText = ($csvRows | ConvertTo-Csv -NoTypeInformation) -join "`r`n"
Save-LogText -Path $csvPath -Text ""
[System.IO.File]::WriteAllText($csvPath, $csvText + "`r`n", $script:utf8Bom)

# Markdown 汇总
$md = New-Object System.Collections.Generic.List[string]
$md.Add("# MAC_10G 全 case 回归报告 (MI-064)")
$md.Add("")
$md.Add(("- 时间: {0}" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")))
$md.Add(("- 仓库: {0}" -f $repoRoot))
$md.Add(("- Vivado: {0}" -f $VivadoHome))
$md.Add(("- 清单: sim/cases_manifest.json (manifest 共 $($manifest.cases.Count) 条)"))
$md.Add(("- 选中: {0} 条 (optional 开关: {1})" -f $all.Count, [bool]$IncludeOptional))
$md.Add("")
$md.Add("## 汇总")
$md.Add("")
$md.Add("| 结果 | 数量 |")
$md.Add("|---|---|")
$md.Add("| PASS | $passN |")
$md.Add("| FAIL | $failN |")
$md.Add("| TIMEOUT | $timeoutN |")
$md.Add("| COMPILE_ERROR | $compN |")
$md.Add("| NOT_RUN | $notRunN |")
$md.Add("| **合计** | **$($all.Count)** |")
$md.Add("")
$md.Add(("总耗时 {0}s；清单预估 {1}s。" -f ([math]::Round($totalDur, 1)), (($selected | Measure-Object -Property est_sec -Sum).Sum)))
$md.Add("")
$md.Add("## 逐 case 结果")
$md.Add("")
$md.Add("| ID | Case | 类别 | 结果 | 阶段 | 耗时(s) | 证据 |")
$md.Add("|---|---|---|---|---|---|---|")
foreach ($r in $all) {
    $ev = ([string]$r.evidence).Replace("|", "\|")
    if ($ev.Length -gt 110) { $ev = $ev.Substring(0, 107) + "..." }
    $md.Add(("| {0} | {1} | {2} | **{3}** | {4} | {5} | {6} |" -f $r.id, $r.name, $r.category, $r.result, $r.stage, $r.duration_s, $ev))
}
$md.Add("")
if (-not $envOk) {
    $md.Add("> 本环境缺少 xvlog/xelab/xsim，所有动态 case 均为 NOT_RUN，**不代表 PASS**。")
    $md.Add("> 请在 Windows + Vivado 2020.2 环境重跑：")
    $md.Add("> powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1")
    $md.Add("")
}
$bad = @($all | Where-Object { $_.result -ne "PASS" })
if ($bad.Count -gt 0) {
    $md.Add("## 非 PASS 明细")
    $md.Add("")
    foreach ($r in $bad) {
        $md.Add(("- {0} → **{1}** ({2})：{3}；日志 {4}" -f $r.name, $r.result, $r.stage, $r.evidence, $r.log))
    }
    $md.Add("")
}
$mdPath = Join-Path $outDir "fullcase_summary.md"
Save-LogText -Path $mdPath -Text (($md -join "`r`n") + "`r`n")

Write-Log "CSV : $csvPath"
Write-Log "MD  : $mdPath"
Write-Log "LOG : $script:runLog"

if (-not $envOk) { exit 2 }
if ($bad.Count -gt 0) { exit 1 }
exit 0

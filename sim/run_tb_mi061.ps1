# MI-061: 单 TB 快速验证脚本 (与 run_regression_mi059b.ps1 相同的编译/精化/仿真方式)
# 用法: .\run_tb_mi061.ps1 <tb_name> <tb_path>
param(
    [Parameter(Mandatory=$true)][string]$TbName,
    [Parameter(Mandatory=$true)][string]$TbPath
)
$ErrorActionPreference = "Continue"
$vivadoBin = "C:\Xilinx\Vivado\2020.2\bin"
$env:Path = "$vivadoBin;" + $env:Path
$env:XILINX_VIVADO = "C:\Xilinx\Vivado\2020.2"
Set-Location "C:\work\MAC_10G\sim"

# Step 1: 若库不存在则编译全部 RTL (与回归脚本一致)
if (-not (Test-Path "C:\work\MAC_10G\sim\xil_defaultlib")) {
    & "$vivadoBin\xvlog.bat" --sv -work xil_defaultlib "C:\work\MAC_10G\rtl\mac\mac_10g_pkg.sv" | Out-Null
    $rtlDirs = @("mac","cdc","interface","pcs","pma","mgmt","top")
    $allRtl = @()
    foreach ($d in $rtlDirs) {
        Get-ChildItem -Path "C:\work\MAC_10G\rtl\$d" -Filter "*.sv" -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_.Name -ne "mac_10g_pkg.sv") { $allRtl += $_.FullName }
        }
    }
    # MI-061-B1 / CRT-201: 仿真编译 RTL 加 BEHAVIORAL 宏 (与回归脚本一致)
    $rtlOut = & "$vivadoBin\xvlog.bat" --sv -d BEHAVIORAL -work xil_defaultlib $allRtl 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        Write-Host "RTL COMPILE FAIL:"; Write-Host $rtlOut
        exit 1
    }
}

# Step 2: 编译 TB
$tbCompileOut = & "$vivadoBin\xvlog.bat" --sv -work xil_defaultlib $TbPath 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) {
    Write-Host "TB COMPILE FAIL:"; Write-Host $tbCompileOut
    exit 1
}

# Step 3: 精化 (与回归脚本一致: unisims/unimacro/secureip)
$elabOut = & "$vivadoBin\xelab.bat" -L xil_defaultlib -L unisims -L unimacro -L secureip xil_defaultlib.$TbName -snapshot "${TbName}_mi061" -debug typical -timescale 1ns/1ps 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) {
    Write-Host "ELAB FAIL:"; Write-Host $elabOut
    exit 1
}

# Step 4: 仿真
$simOut = & "$vivadoBin\xsim.bat" "${TbName}_mi061" -runall 2>&1 | Out-String
Write-Host $simOut

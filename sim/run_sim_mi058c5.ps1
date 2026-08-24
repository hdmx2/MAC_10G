$ErrorActionPreference = "Continue"
$vivadoBin = "C:\Xilinx\Vivado\2020.2\bin"
$env:Path = "$vivadoBin;" + $env:Path
$env:XILINX_VIVADO = "C:\Xilinx\Vivado\2020.2"
Set-Location "C:\work\MAC_10G"

$logFile = "C:\work\MAC_10G\sim\mi058c5_sim_log.txt"
"=== MI-058-C5 TDD Simulation Start ===" | Out-File $logFile -Force
(Get-Date).ToString() | Out-File $logFile -Append

# Step 1: Compile shared DUT dependencies
Write-Host "=== Step 1: Compile dependencies (cdc_sync_2ff + cdc_pulse_sync) ==="
$deps = @(
    "C:\work\MAC_10G\rtl\cdc\cdc_sync_2ff.sv",
    "C:\work\MAC_10G\rtl\cdc\cdc_pulse_sync.sv"
)
foreach ($f in $deps) {
    try {
        $out = & "$vivadoBin\xvlog.bat" -sv $f 2>&1 | Out-String
        $out | Out-File $logFile -Append
        "$f exit: $LASTEXITCODE" | Out-File $logFile -Append
    } catch {
        "ERROR compiling $f : $_" | Out-File $logFile -Append
    }
}

# Step 2: Compile stats_cdc_bridge
Write-Host "=== Step 2: Compile stats_cdc_bridge ==="
try {
    $out = & "$vivadoBin\xvlog.bat" -sv "C:\work\MAC_10G\rtl\cdc\stats_cdc_bridge.sv" 2>&1 | Out-String
    $out | Out-File $logFile -Append
    "stats_cdc_bridge exit: $LASTEXITCODE" | Out-File $logFile -Append
} catch {
    "ERROR: $_" | Out-File $logFile -Append
}

# Step 3: Compile TBs
Write-Host "=== Step 3: Compile TBs ==="
$tbs = @(
    "C:\work\MAC_10G\sim\tb_cdc_pulse_sync_mi058c5.sv",
    "C:\work\MAC_10G\sim\tb_stats_cdc_bridge_mi058c5.sv"
)
foreach ($f in $tbs) {
    try {
        $out = & "$vivadoBin\xvlog.bat" -sv $f 2>&1 | Out-String
        $out | Out-File $logFile -Append
        "$f exit: $LASTEXITCODE" | Out-File $logFile -Append
    } catch {
        "ERROR compiling $f : $_" | Out-File $logFile -Append
    }
}

# Step 4: Elaborate + Simulate TB1 (cdc_pulse_sync)
Write-Host "=== Step 4: Elaborate + Simulate tb_cdc_pulse_sync_mi058c5 ==="
try {
    $out = & "$vivadoBin\xelab.bat" tb_cdc_pulse_sync_mi058c5 -snapshot c5_pulse_snap -debug typical 2>&1 | Out-String
    $out | Out-File $logFile -Append
    "Elab pulse exit: $LASTEXITCODE" | Out-File $logFile -Append
} catch {
    "Elab pulse ERROR: $_" | Out-File $logFile -Append
}
try {
    $out = & "$vivadoBin\xsim.bat" c5_pulse_snap -runall 2>&1 | Out-String
    $out | Out-File $logFile -Append
    "Sim pulse exit: $LASTEXITCODE" | Out-File $logFile -Append
} catch {
    "Sim pulse ERROR: $_" | Out-File $logFile -Append
}

# Step 5: Elaborate + Simulate TB2 (stats_cdc_bridge)
Write-Host "=== Step 5: Elaborate + Simulate tb_stats_cdc_bridge_mi058c5 ==="
try {
    $out = & "$vivadoBin\xelab.bat" tb_stats_cdc_bridge_mi058c5 -snapshot c5_bridge_snap -debug typical 2>&1 | Out-String
    $out | Out-File $logFile -Append
    "Elab bridge exit: $LASTEXITCODE" | Out-File $logFile -Append
} catch {
    "Elab bridge ERROR: $_" | Out-File $logFile -Append
}
try {
    $out = & "$vivadoBin\xsim.bat" c5_bridge_snap -runall 2>&1 | Out-String
    $out | Out-File $logFile -Append
    "Sim bridge exit: $LASTEXITCODE" | Out-File $logFile -Append
} catch {
    "Sim bridge ERROR: $_" | Out-File $logFile -Append
}

"=== MI-058-C5 TDD Simulation End ===" | Out-File $logFile -Append
(Get-Date).ToString() | Out-File $logFile -Append
Write-Host "=== Done. Log: $logFile ==="

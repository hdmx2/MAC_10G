$ErrorActionPreference = "Continue"
$vivadoBin = "C:\Xilinx\Vivado\2020.2\bin"
$env:Path = "$vivadoBin;" + $env:Path
$env:XILINX_VIVADO = "C:\Xilinx\Vivado\2020.2"
Set-Location "C:\work\MAC_10G"

$logFile = "C:\work\MAC_10G\sim\mi058_sim_log.txt"
"=== MI-058 TDD Simulation Start ===" | Out-File $logFile -Force
(Get-Date).ToString() | Out-File $logFile -Append

Write-Host "=== Step 1: Compile DUT (cdc_async_fifo.sv) ==="
try {
    $out = & "C:\Xilinx\Vivado\2020.2\bin\xvlog.bat" -sv "C:\work\MAC_10G\rtl\cdc\cdc_async_fifo.sv" 2>&1 | Out-String
    $out | Out-File $logFile -Append
    "DUT exit: $LASTEXITCODE" | Out-File $logFile -Append
} catch {
    "DUT ERROR: $_" | Out-File $logFile -Append
}

Write-Host "=== Step 2: Compile TB ==="
try {
    $out = & "C:\Xilinx\Vivado\2020.2\bin\xvlog.bat" -sv "C:\work\MAC_10G\sim\tb_pcs_pma_tx_cdc_mi058.sv" 2>&1 | Out-String
    $out | Out-File $logFile -Append
    "TB exit: $LASTEXITCODE" | Out-File $logFile -Append
} catch {
    "TB ERROR: $_" | Out-File $logFile -Append
}

Write-Host "=== Step 3: Elaborate ==="
try {
    $out = & "C:\Xilinx\Vivado\2020.2\bin\xelab.bat" tb_pcs_pma_tx_cdc_mi058 -snapshot mi058_snap -debug typical 2>&1 | Out-String
    $out | Out-File $logFile -Append
    "Elab exit: $LASTEXITCODE" | Out-File $logFile -Append
} catch {
    "Elab ERROR: $_" | Out-File $logFile -Append
}

Write-Host "=== Step 4: Simulate ==="
try {
    $out = & "C:\Xilinx\Vivado\2020.2\bin\xsim.bat" mi058_snap -runall 2>&1 | Out-String
    $out | Out-File $logFile -Append
    "Sim exit: $LASTEXITCODE" | Out-File $logFile -Append
} catch {
    "Sim ERROR: $_" | Out-File $logFile -Append
}

"=== MI-058 TDD Simulation End ===" | Out-File $logFile -Append
(Get-Date).ToString() | Out-File $logFile -Append

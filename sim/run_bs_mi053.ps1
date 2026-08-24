$ErrorActionPreference = "Continue"
$vivadoBin = "C:\Xilinx\Vivado\2020.2\bin"
$env:Path = "$vivadoBin;" + $env:Path
Set-Location "c:\work\MAC_10G"

Write-Host "=== Step 1: Compile DUT ==="
& xvlog.bat -sv rtl/pcs/pcs_block_sync.sv 2>&1 | Write-Host
Write-Host "DUT exit code: $LASTEXITCODE"

Write-Host "=== Step 2: Compile TB ==="
& xvlog.bat -sv -i . sim/tb_pcs_block_sync.sv 2>&1 | Write-Host
Write-Host "TB exit code: $LASTEXITCODE"

Write-Host "=== Step 3: Elaborate ==="
& xelab.bat tb_pcs_block_sync -snapshot tb_bs_snap -debug typical 2>&1 | Write-Host
Write-Host "Elab exit code: $LASTEXITCODE"

Write-Host "=== Step 4: Simulate ==="
& xsim.bat tb_bs_snap -runall 2>&1 | Write-Host
Write-Host "Sim exit code: $LASTEXITCODE"

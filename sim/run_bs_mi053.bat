@echo off
cd /d c:\work\MAC_10G
call C:\Xilinx\Vivado\2020.2\settings64.bat >nul 2>&1
echo === Compiling DUT ===
xvlog -sv rtl/pcs/pcs_block_sync.sv
if %errorlevel% neq 0 (echo DUT COMPILE FAILED & exit /b 1)
echo === Compiling TB ===
xvlog -sv -i . sim/tb_pcs_block_sync.sv
if %errorlevel% neq 0 (echo TB COMPILE FAILED & exit /b 1)
echo === Elaborating ===
xelab tb_pcs_block_sync -snapshot tb_bs_snap -debug typical
if %errorlevel% neq 0 (echo ELAB FAILED & exit /b 1)
echo === Running Simulation ===
xsim tb_bs_snap -runall
if %errorlevel% neq 0 (echo SIM FAILED & exit /b 1)
echo === Done ===

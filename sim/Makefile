# MAC_10G Phase 2 — Vivado 2020.2 XSim 原生 Makefile (xvlog/xelab/xsim)
# Targets: test_tx, test_rx, clean
# 工具链: C:\Xilinx\Vivado\2020.2\bin

# ========== 环境变量 ==========
VIVADO_BIN := C:/Xilinx/Vivado/2020.2/bin
MSVC_HOME := C:/Program Files/Microsoft Visual Studio/18/Community/VC/Tools/MSVC/14.51.36231
MSVC_BIN  := $(MSVC_HOME)/bin/Hostx64/x64
MSVC_INC  := $(MSVC_HOME)/include
MSVC_LIB  := $(MSVC_HOME)/lib/x64
WINSDK_INC := C:/Program Files (x86)/Windows Kits/10/Include/10.0.26100.0
WINSDK_LIB := C:/Program Files (x86)/Windows Kits/10/Lib/10.0.26100.0

export PATH := $(VIVADO_BIN);$(MSVC_BIN);$(PATH)
export LIB := $(MSVC_LIB);$(WINSDK_LIB)/ucrt/x64;$(WINSDK_LIB)/um/x64;C:/Xilinx/Vivado/2020.2/lib/win64.o
export INCLUDE := $(MSVC_INC);$(WINSDK_INC)/ucrt;$(WINSDK_INC)/um;$(WINSDK_INC)/shared

# ========== 文件路径 ==========
RTL_MAC := ../rtl/mac
WORK_LIB := xil_defaultlib

# 编译源文件
RTL_SRCS := $(wildcard $(RTL_MAC)/*.sv)
TX_SRCS  := $(RTL_SRCS) tb_tx_engine_10g.sv
RX_SRCS  := $(RTL_SRCS) tb_rx_engine_10g.sv
GEN_SRCS := $(RTL_SRCS) tb_crc32_gen_10g.sv
CHK_SRCS := $(RTL_SRCS) tb_crc32_chk_10g.sv
AF_SRCS  := $(RTL_SRCS) tb_addr_filter_10g.sv
FC_SRCS  := $(RTL_SRCS) tb_flow_ctrl_10g.sv
SB_SRCS  := $(RTL_SRCS) tb_stats_block_10g.sv

# ========== 编译选项 ==========
XVLOG_OPTS := --sv -work $(WORK_LIB) -d XSIM
XELAB_OPTS := -L $(WORK_LIB) --debug typical

# ========== Targets ==========
.PHONY: test_tx test_rx test_crc32_gen test_crc32_chk test_addr_filter test_flow_ctrl test_stats_block test_mac clean

test_tx:
	@echo "=== XSim test_tx: xvlog ==="
	xvlog $(XVLOG_OPTS) $(TX_SRCS)
	@echo "=== XSim test_tx: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_tx_engine_10g $(WORK_LIB).tb_tx_engine_10g
	@echo "=== XSim test_tx: xsim ==="
	xsim tb_tx_engine_10g --runall 2>&1 | tee xsim_tx.log
	@echo "=== XSim test_tx: 结果 ==="
	@if grep -q "PASS" xsim_tx.log && ! grep -q "FAIL" xsim_tx.log; then \
		echo "[test_tx] RESULT: PASS"; \
	else \
		echo "[test_tx] RESULT: FAIL"; \
	fi

test_rx:
	@echo "=== XSim test_rx: xvlog ==="
	xvlog $(XVLOG_OPTS) $(RX_SRCS)
	@echo "=== XSim test_rx: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_rx_engine_10g $(WORK_LIB).tb_rx_engine_10g
	@echo "=== XSim test_rx: xsim ==="
	xsim tb_rx_engine_10g --runall 2>&1 | tee xsim_rx.log
	@echo "=== XSim test_rx: 结果 ==="
	@if grep -q "PASS" xsim_rx.log && ! grep -q "FAIL" xsim_rx.log; then \
		echo "[test_rx] RESULT: PASS"; \
	else \
		echo "[test_rx] RESULT: FAIL"; \
	fi

test_crc32_gen:
	@echo "=== XSim test_crc32_gen: xvlog ==="
	xvlog $(XVLOG_OPTS) $(GEN_SRCS)
	@echo "=== XSim test_crc32_gen: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_crc32_gen_10g $(WORK_LIB).tb_crc32_gen_10g
	@echo "=== XSim test_crc32_gen: xsim ==="
	xsim tb_crc32_gen_10g --runall 2>&1 | tee xsim_gen.log
	@echo "=== XSim test_crc32_gen: 结果 ==="
	@if grep -q "RESULT: PASS" xsim_gen.log; then \
		echo "[test_crc32_gen] RESULT: PASS"; \
	else \
		echo "[test_crc32_gen] RESULT: FAIL"; \
	fi

test_crc32_chk:
	@echo "=== XSim test_crc32_chk: xvlog ==="
	xvlog $(XVLOG_OPTS) $(CHK_SRCS)
	@echo "=== XSim test_crc32_chk: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_crc32_chk_10g $(WORK_LIB).tb_crc32_chk_10g
	@echo "=== XSim test_crc32_chk: xsim ==="
	xsim tb_crc32_chk_10g --runall 2>&1 | tee xsim_chk.log
	@echo "=== XSim test_crc32_chk: 结果 ==="
	@if grep -q "RESULT: PASS" xsim_chk.log; then \
		echo "[test_crc32_chk] RESULT: PASS"; \
	else \
		echo "[test_crc32_chk] RESULT: FAIL"; \
	fi

test_addr_filter:
	@echo "=== XSim test_addr_filter: xvlog ==="
	xvlog $(XVLOG_OPTS) $(AF_SRCS)
	@echo "=== XSim test_addr_filter: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_addr_filter_10g $(WORK_LIB).tb_addr_filter_10g
	@echo "=== XSim test_addr_filter: xsim ==="
	xsim tb_addr_filter_10g --runall 2>&1 | tee xsim_af.log
	@echo "=== XSim test_addr_filter: 结果 ==="
	@if grep -q "RESULT: PASS" xsim_af.log; then \
		echo "[test_addr_filter] RESULT: PASS"; \
	else \
		echo "[test_addr_filter] RESULT: FAIL"; \
	fi

test_flow_ctrl:
	@echo "=== XSim test_flow_ctrl: xvlog ==="
	xvlog $(XVLOG_OPTS) $(FC_SRCS)
	@echo "=== XSim test_flow_ctrl: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_flow_ctrl_10g $(WORK_LIB).tb_flow_ctrl_10g
	@echo "=== XSim test_flow_ctrl: xsim ==="
	xsim tb_flow_ctrl_10g --runall 2>&1 | tee xsim_fc.log
	@echo "=== XSim test_flow_ctrl: 结果 ==="
	@if grep -q "RESULT: PASS" xsim_fc.log; then \
		echo "[test_flow_ctrl] RESULT: PASS"; \
	else \
		echo "[test_flow_ctrl] RESULT: FAIL"; \
	fi

test_stats_block:
	@echo "=== XSim test_stats_block: xvlog ==="
	xvlog $(XVLOG_OPTS) $(SB_SRCS)
	@echo "=== XSim test_stats_block: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_stats_block_10g $(WORK_LIB).tb_stats_block_10g
	@echo "=== XSim test_stats_block: xsim ==="
	xsim tb_stats_block_10g --runall 2>&1 | tee xsim_sb.log
	@echo "=== XSim test_stats_block: 结果 ==="
	@if grep -q "RESULT: PASS" xsim_sb.log; then \
		echo "[test_stats_block] RESULT: PASS"; \
	else \
		echo "[test_stats_block] RESULT: FAIL"; \
	fi

test_mac:
	@echo "=== XSim test_mac: xvlog ==="
	xvlog $(XVLOG_OPTS) $(RTL_SRCS) tb_mac_10g.sv
	@echo "=== XSim test_mac: xelab ==="
	xelab $(XELAB_OPTS) -timescale 1ns/1ps -snapshot tb_mac_10g $(WORK_LIB).tb_mac_10g
	@echo "=== XSim test_mac: xsim ==="
	xsim tb_mac_10g --runall 2>&1 | tee xsim_mac.log
	@echo "=== XSim test_mac: 结果 ==="
	@if grep -q "RESULT: PASS" xsim_mac.log && ! grep -q "FAIL" xsim_mac.log; then \
		echo "[test_mac] RESULT: PASS"; \
	else \
		echo "[test_mac] RESULT: FAIL"; \
	fi

clean:
	@echo "=== Clean XSim artifacts ==="
	rm -rf xsim.dir *.log *.pb *.jou *.wdb webtalk* .Xil xsim_tx.log xsim_rx.log
	@echo "=== Clean done ==="

# MAC_10G Phase 2 — Vivado 2020.2 XSim 原生 Makefile (xvlog/xelab/xsim)
# Targets: test_tx, test_rx, test_crc32_gen, test_crc32_chk, test_addr_filter,
#          test_flow_ctrl, test_stats_block, test_mac,
#          test_cdc_handshake_sync, test_pma_qpll_wrapper, test_vlan, clean
#
# 工具链根路径可通过环境变量覆盖 (默认值即 Windows + Vivado 2020.2 环境):
#   VIVADO_HOME  (默认 C:/Xilinx/Vivado/2020.2)
#   MSVC_HOME    (默认 VS 18 Community MSVC 工具集)
#   WINSDK_ROOT  (默认 Windows Kits/10)
#
# 编译宏统一为 XSIM + BEHAVIORAL:
#   XSIM        → RTL/TB 的 `ifdef XSIM 段 (SVA 断言 / cover) 参与编译
#   BEHAVIORAL  → pma_gtys_wrapper 走行为模型, 避免 XSim 引用 GTHE4 原语

# ========== 环境变量 ==========
VIVADO_HOME ?= C:/Xilinx/Vivado/2020.2
VIVADO_BIN  := $(VIVADO_HOME)/bin
MSVC_HOME   ?= C:/Program Files/Microsoft Visual Studio/18/Community/VC/Tools/MSVC/14.51.36231
MSVC_BIN    := $(MSVC_HOME)/bin/Hostx64/x64
MSVC_INC    := $(MSVC_HOME)/include
MSVC_LIB    := $(MSVC_HOME)/lib/x64
WINSDK_ROOT ?= C:/Program Files (x86)/Windows Kits/10
WINSDK_VER  ?= 10.0.26100.0
WINSDK_INC  := $(WINSDK_ROOT)/Include/$(WINSDK_VER)
WINSDK_LIB  := $(WINSDK_ROOT)/Lib/$(WINSDK_VER)

export PATH := $(VIVADO_BIN);$(MSVC_BIN);$(PATH)
export LIB := $(MSVC_LIB);$(WINSDK_LIB)/ucrt/x64;$(WINSDK_LIB)/um/x64;$(VIVADO_HOME)/lib/win64.o
export INCLUDE := $(MSVC_INC);$(WINSDK_INC)/ucrt;$(WINSDK_INC)/um;$(WINSDK_INC)/shared

# ========== 文件路径 ==========
RTL_MAC := ../rtl/mac
WORK_LIB := xil_defaultlib

# 编译源文件: mac_10g_pkg.sv 必须最先编译 (其余文件 import 该包)
RTL_PKG  := $(RTL_MAC)/mac_10g_pkg.sv
RTL_SRCS := $(RTL_PKG) $(filter-out $(RTL_PKG),$(wildcard $(RTL_MAC)/*.sv))

TX_SRCS  := $(RTL_SRCS) tb_tx_engine_10g.sv
RX_SRCS  := $(RTL_SRCS) tb_rx_engine_10g.sv
GEN_SRCS := $(RTL_SRCS) tb_crc32_gen_10g.sv
CHK_SRCS := $(RTL_SRCS) tb_crc32_chk_10g.sv
AF_SRCS  := $(RTL_SRCS) tb_addr_filter_10g.sv
FC_SRCS  := $(RTL_SRCS) tb_flow_ctrl_10g.sv
SB_SRCS  := $(RTL_SRCS) tb_stats_block_10g.sv

# CDC / PMA 用例使用各自目录下的 DUT (不参与 RTL_SRCS 的 rtl/mac 通配)
CDC_SRCS := $(RTL_PKG) ../rtl/cdc/cdc_sync_2ff.sv ../rtl/cdc/cdc_handshake_sync.sv \
            tb_cdc_handshake_sync.sv
PMA_SRCS := $(RTL_PKG) ../rtl/pma/pma_qpll_wrapper.sv tb_pma_qpll_wrapper.sv
# 0016: VLAN 插入/剥离 (仅依赖 mac_10g_pkg + vlan_tag_10g)
VLAN_SRCS := $(RTL_PKG) $(RTL_MAC)/vlan_tag_10g.sv tb_vlan_tag_10g.sv

# ========== 编译选项 ==========
XVLOG_OPTS := --sv -work $(WORK_LIB) -d XSIM -d BEHAVIORAL
XELAB_OPTS := -L $(WORK_LIB) --debug typical

# ========== 判定用 FAIL 证据正则 ==========
# P0-03: 旧写法 `! grep -q "FAIL"` 会被汇总行 "FAIL: 0" 恒匹配, 导致恒报 FAIL (假失败)。
#   这里改为只匹配"非零失败"的证据: RESULT: FAIL / [FAIL] / [TC FAIL] / SOME TESTS FAILED /
#   FAIL:n(n>0) / n FAIL / ERROR:, 不再匹配计数为 0 的汇总行。
FAIL_PAT := RESULT: FAIL|\[FAIL\]|\[TC[[:space:]]*FAIL\]|SOME TESTS FAILED|FAIL[[:space:]]*[=:][[:space:]]*[1-9][0-9]*|[1-9][0-9]*[[:space:]]+FAIL([^=:0-9A-Za-z_]|$)|ERROR:

# ========== Targets ==========
.PHONY: test_tx test_rx test_crc32_gen test_crc32_chk test_addr_filter test_flow_ctrl test_stats_block test_mac test_cdc_handshake_sync test_pma_qpll_wrapper test_vlan clean

test_tx:
	@echo "=== XSim test_tx: xvlog ==="
	xvlog $(XVLOG_OPTS) $(TX_SRCS)
	@echo "=== XSim test_tx: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_tx_engine_10g $(WORK_LIB).tb_tx_engine_10g
	@echo "=== XSim test_tx: xsim ==="
	@xsim tb_tx_engine_10g --runall > xsim_tx.log 2>&1; \
	rc=$$?; cat xsim_tx.log; \
	if grep -q "RESULT: PASS" xsim_tx.log && ! grep -Eq "$(FAIL_PAT)" xsim_tx.log; then \
		echo "[test_tx] RESULT: PASS"; \
	else \
		echo "[test_tx] RESULT: FAIL"; rc=1; \
	fi; \
	exit $$rc

test_rx:
	@echo "=== XSim test_rx: xvlog ==="
	xvlog $(XVLOG_OPTS) $(RX_SRCS)
	@echo "=== XSim test_rx: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_rx_engine_10g $(WORK_LIB).tb_rx_engine_10g
	@echo "=== XSim test_rx: xsim ==="
	@xsim tb_rx_engine_10g --runall > xsim_rx.log 2>&1; \
	rc=$$?; cat xsim_rx.log; \
	if grep -q "RESULT: PASS" xsim_rx.log && ! grep -Eq "$(FAIL_PAT)" xsim_rx.log; then \
		echo "[test_rx] RESULT: PASS"; \
	else \
		echo "[test_rx] RESULT: FAIL"; rc=1; \
	fi; \
	exit $$rc

test_crc32_gen:
	@echo "=== XSim test_crc32_gen: xvlog ==="
	xvlog $(XVLOG_OPTS) $(GEN_SRCS)
	@echo "=== XSim test_crc32_gen: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_crc32_gen_10g $(WORK_LIB).tb_crc32_gen_10g
	@echo "=== XSim test_crc32_gen: xsim ==="
	@xsim tb_crc32_gen_10g --runall > xsim_gen.log 2>&1; \
	rc=$$?; cat xsim_gen.log; \
	if grep -q "RESULT: PASS" xsim_gen.log && ! grep -Eq "$(FAIL_PAT)" xsim_gen.log; then \
		echo "[test_crc32_gen] RESULT: PASS"; \
	else \
		echo "[test_crc32_gen] RESULT: FAIL"; rc=1; \
	fi; \
	exit $$rc

test_crc32_chk:
	@echo "=== XSim test_crc32_chk: xvlog ==="
	xvlog $(XVLOG_OPTS) $(CHK_SRCS)
	@echo "=== XSim test_crc32_chk: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_crc32_chk_10g $(WORK_LIB).tb_crc32_chk_10g
	@echo "=== XSim test_crc32_chk: xsim ==="
	@xsim tb_crc32_chk_10g --runall > xsim_chk.log 2>&1; \
	rc=$$?; cat xsim_chk.log; \
	if grep -q "RESULT: PASS" xsim_chk.log && ! grep -Eq "$(FAIL_PAT)" xsim_chk.log; then \
		echo "[test_crc32_chk] RESULT: PASS"; \
	else \
		echo "[test_crc32_chk] RESULT: FAIL"; rc=1; \
	fi; \
	exit $$rc

test_addr_filter:
	@echo "=== XSim test_addr_filter: xvlog ==="
	xvlog $(XVLOG_OPTS) $(AF_SRCS)
	@echo "=== XSim test_addr_filter: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_addr_filter_10g $(WORK_LIB).tb_addr_filter_10g
	@echo "=== XSim test_addr_filter: xsim ==="
	@xsim tb_addr_filter_10g --runall > xsim_af.log 2>&1; \
	rc=$$?; cat xsim_af.log; \
	if grep -q "RESULT: PASS" xsim_af.log && ! grep -Eq "$(FAIL_PAT)" xsim_af.log; then \
		echo "[test_addr_filter] RESULT: PASS"; \
	else \
		echo "[test_addr_filter] RESULT: FAIL"; rc=1; \
	fi; \
	exit $$rc

test_flow_ctrl:
	@echo "=== XSim test_flow_ctrl: xvlog ==="
	xvlog $(XVLOG_OPTS) $(FC_SRCS)
	@echo "=== XSim test_flow_ctrl: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_flow_ctrl_10g $(WORK_LIB).tb_flow_ctrl_10g
	@echo "=== XSim test_flow_ctrl: xsim ==="
	@xsim tb_flow_ctrl_10g --runall > xsim_fc.log 2>&1; \
	rc=$$?; cat xsim_fc.log; \
	if grep -q "RESULT: PASS" xsim_fc.log && ! grep -Eq "$(FAIL_PAT)" xsim_fc.log; then \
		echo "[test_flow_ctrl] RESULT: PASS"; \
	else \
		echo "[test_flow_ctrl] RESULT: FAIL"; rc=1; \
	fi; \
	exit $$rc

test_stats_block:
	@echo "=== XSim test_stats_block: xvlog ==="
	xvlog $(XVLOG_OPTS) $(SB_SRCS)
	@echo "=== XSim test_stats_block: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_stats_block_10g $(WORK_LIB).tb_stats_block_10g
	@echo "=== XSim test_stats_block: xsim ==="
	@xsim tb_stats_block_10g --runall > xsim_sb.log 2>&1; \
	rc=$$?; cat xsim_sb.log; \
	if grep -q "RESULT: PASS" xsim_sb.log && ! grep -Eq "$(FAIL_PAT)" xsim_sb.log; then \
		echo "[test_stats_block] RESULT: PASS"; \
	else \
		echo "[test_stats_block] RESULT: FAIL"; rc=1; \
	fi; \
	exit $$rc

test_cdc_handshake_sync:
	@echo "=== XSim test_cdc_handshake_sync: xvlog ==="
	xvlog $(XVLOG_OPTS) $(CDC_SRCS)
	@echo "=== XSim test_cdc_handshake_sync: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_cdc_handshake_sync $(WORK_LIB).tb_cdc_handshake_sync
	@echo "=== XSim test_cdc_handshake_sync: xsim ==="
	@xsim tb_cdc_handshake_sync --runall > xsim_cdc_hs.log 2>&1; \
	rc=$$?; cat xsim_cdc_hs.log; \
	if grep -q "RESULT: PASS" xsim_cdc_hs.log && ! grep -Eq "$(FAIL_PAT)" xsim_cdc_hs.log; then \
		echo "[test_cdc_handshake_sync] RESULT: PASS"; \
	else \
		echo "[test_cdc_handshake_sync] RESULT: FAIL"; rc=1; \
	fi; \
	exit $$rc

test_pma_qpll_wrapper:
	@echo "=== XSim test_pma_qpll_wrapper: xvlog ==="
	xvlog $(XVLOG_OPTS) $(PMA_SRCS)
	@echo "=== XSim test_pma_qpll_wrapper: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_pma_qpll_wrapper $(WORK_LIB).tb_pma_qpll_wrapper
	@echo "=== XSim test_pma_qpll_wrapper: xsim ==="
	@xsim tb_pma_qpll_wrapper --runall > xsim_qpll.log 2>&1; \
	rc=$$?; cat xsim_qpll.log; \
	if grep -q "RESULT: PASS" xsim_qpll.log && ! grep -Eq "$(FAIL_PAT)" xsim_qpll.log; then \
		echo "[test_pma_qpll_wrapper] RESULT: PASS"; \
	else \
		echo "[test_pma_qpll_wrapper] RESULT: FAIL"; rc=1; \
	fi; \
	exit $$rc

test_vlan:
	@echo "=== XSim test_vlan: xvlog ==="
	xvlog $(XVLOG_OPTS) $(VLAN_SRCS)
	@echo "=== XSim test_vlan: xelab ==="
	xelab $(XELAB_OPTS) -snapshot tb_vlan_tag_10g $(WORK_LIB).tb_vlan_tag_10g
	@echo "=== XSim test_vlan: xsim ==="
	@xsim tb_vlan_tag_10g --runall > xsim_vlan.log 2>&1; \
	rc=$$?; cat xsim_vlan.log; \
	if grep -q "RESULT: PASS" xsim_vlan.log && ! grep -Eq "$(FAIL_PAT)" xsim_vlan.log; then \
		echo "[test_vlan] RESULT: PASS"; \
	else \
		echo "[test_vlan] RESULT: FAIL"; rc=1; \
	fi; \
	exit $$rc

test_mac:
	@echo "=== XSim test_mac: xvlog ==="
	xvlog $(XVLOG_OPTS) $(RTL_SRCS) tb_mac_10g.sv
	@echo "=== XSim test_mac: xelab ==="
	xelab $(XELAB_OPTS) -timescale 1ns/1ps -snapshot tb_mac_10g $(WORK_LIB).tb_mac_10g
	@echo "=== XSim test_mac: xsim ==="
	@xsim tb_mac_10g --runall > xsim_mac.log 2>&1; \
	rc=$$?; cat xsim_mac.log; \
	if grep -q "RESULT: PASS" xsim_mac.log && ! grep -Eq "$(FAIL_PAT)" xsim_mac.log; then \
		echo "[test_mac] RESULT: PASS"; \
	else \
		echo "[test_mac] RESULT: FAIL"; rc=1; \
	fi; \
	exit $$rc

clean:
	@echo "=== Clean XSim artifacts ==="
	rm -rf xsim.dir *.log *.pb *.jou *.wdb webtalk* .Xil xsim_tx.log xsim_rx.log
	@echo "=== Clean done ==="

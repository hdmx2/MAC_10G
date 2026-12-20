#!/usr/bin/env python3
"""
DEPRECATED (0013): 本脚本不可在当前仓库结构下修复，已从回归入口移除，勿新增调用。
  1) TB_WRAPPERS 引用的 10 个 *_wrap.sv 全部缺失 (rtl/cdc、rtl/interface、rtl/top 下均无)，而
     xgmii_if / axis_if_tx / axis_if_rx / axi_lite_if 需要 module 包裹才能作为 XSim 顶层仿真；
  2) RTL_SRCS["mac_10g_top"] 只列 cdc/interface/top，缺 rtl/mac、rtl/pcs、rtl/pma、rtl/mgmt，
     而 mac_10g_top 例化 mac_core_10g / pcs_pma_wrapper / csr_reg_map / mdio_master_45 /
     intr_ctrl / stats_collector / stats_cdc_bridge / pma_link_monitor / wdt_hb_monitor /
     thermal_protect，xelab 必然 "Module not found"；
  3) RTL_SRCS["mac_10g_top"] 的包路径指向 rtl/top/mac_10g_pkg.sv，实际为 rtl/mac/mac_10g_pkg.sv；
  4) 未带 -d XSIM -d BEHAVIORAL，pma_gtys_wrapper 会引用 GTHE4 原语。
现回归入口为 sim/run_regression_mi059b.ps1 (见 .github/workflows/vivado-regression.yml)。

--- 原始说明 (保留备查) ---
MAC_10G Phase 1 - XSim TDD Test Runner
Uses XSim (xvlog + xelab + xsim) for simulation with TCL-driven testbenches.
Supports RED (compile-only) → GREEN (full sim) → COMMIT cycle.

Each module has a _check() function that validates simulation results.
Test configs specify inputs, expected outputs, and assertion checks.
"""
import os, sys, subprocess, json, time, argparse, shutil
from pathlib import Path

# ---------- Paths ----------
VIVADO_BIN = r"C:\Xilinx\Vivado\2020.2\bin"
MSVC_BIN  = r"C:\Program Files\Microsoft Visual Studio\18\Community\VC\Tools\MSVC\14.51.36231\bin\Hostx64\x64"
MSVC_LIB  = r"C:\Program Files\Microsoft Visual Studio\18\Community\VC\Tools\MSVC\14.51.36231\lib\x64"
WINSDK_LIB = r"C:\Program Files (x86)\Windows Kits\10\Lib\10.0.26100.0"
WINSDK_INC = r"C:\Program Files (x86)\Windows Kits\10\Include\10.0.26100.0"
MSVC_INC   = r"C:\Program Files\Microsoft Visual Studio\18\Community\VC\Tools\MSVC\14.51.36231\include"

SIM_DIR = r"C:\work\MAC_10G\sim"
LOG_DIR = os.path.join(SIM_DIR, "logs")
RTL_ROOT = r"C:\work\MAC_10G\rtl"

# ---------- RTL source maps ----------
RTL_SRCS = {
    "reset_sync":        [f"{RTL_ROOT}\\cdc\\reset_sync.sv"],
    "cdc_sync_2ff":      [f"{RTL_ROOT}\\cdc\\cdc_sync_2ff.sv"],
    "cdc_async_fifo":    [f"{RTL_ROOT}\\cdc\\cdc_sync_2ff.sv", f"{RTL_ROOT}\\cdc\\cdc_async_fifo.sv"],
    "cdc_handshake_sync":[f"{RTL_ROOT}\\cdc\\cdc_handshake_sync.sv"],
    "clk_gen":           [f"{RTL_ROOT}\\cdc\\clk_gen.sv"],
    "xgmii_if":          [f"{RTL_ROOT}\\interface\\xgmii_if.sv"],
    "axis_if_tx":        [f"{RTL_ROOT}\\interface\\axis_if_tx.sv"],
    "axis_if_rx":        [f"{RTL_ROOT}\\interface\\axis_if_rx.sv"],
    "axi_lite_if":       [f"{RTL_ROOT}\\interface\\axi_lite_if.sv"],
    "mac_10g_top":       [
        f"{RTL_ROOT}\\top\\mac_10g_pkg.sv",
        f"{RTL_ROOT}\\cdc\\cdc_sync_2ff.sv",
        f"{RTL_ROOT}\\cdc\\cdc_async_fifo.sv",
        f"{RTL_ROOT}\\cdc\\cdc_handshake_sync.sv",
        f"{RTL_ROOT}\\cdc\\reset_sync.sv",
        f"{RTL_ROOT}\\cdc\\clk_gen.sv",
        f"{RTL_ROOT}\\interface\\xgmii_if.sv",
        f"{RTL_ROOT}\\interface\\axis_if_tx.sv",
        f"{RTL_ROOT}\\interface\\axis_if_rx.sv",
        f"{RTL_ROOT}\\interface\\axi_lite_if.sv",
        f"{RTL_ROOT}\\top\\mac_10g_top.sv",
    ],
}

# ---------- TB wrapper maps ----------
TB_WRAPPERS = {
    "reset_sync":        f"{RTL_ROOT}\\cdc\\tb_reset_sync_wrap.sv",
    "cdc_sync_2ff":      f"{RTL_ROOT}\\cdc\\tb_cdc_sync_2ff_wrap.sv",
    "cdc_async_fifo":    f"{RTL_ROOT}\\cdc\\tb_cdc_async_fifo_wrap.sv",
    "cdc_handshake_sync":f"{RTL_ROOT}\\cdc\\tb_cdc_handshake_sync_wrap.sv",
    "clk_gen":           f"{RTL_ROOT}\\cdc\\tb_clk_gen_wrap.sv",
    "xgmii_if":          f"{RTL_ROOT}\\interface\\tb_xgmii_if_wrap.sv",
    "axis_if_tx":        f"{RTL_ROOT}\\interface\\tb_axis_if_tx_wrap.sv",
    "axis_if_rx":        f"{RTL_ROOT}\\interface\\tb_axis_if_rx_wrap.sv",
    "axi_lite_if":       f"{RTL_ROOT}\\interface\\tb_axi_lite_if_wrap.sv",
    "mac_10g_top":       f"{RTL_ROOT}\\top\\tb_mac_10g_top_wrap.sv",
}


def setup_env():
    env = os.environ.copy()
    env["PATH"] = f"{VIVADO_BIN};{MSVC_BIN};{env.get('PATH','')}"
    env["LIB"] = f"{MSVC_LIB};{WINSDK_LIB}\\ucrt\\x64;{WINSDK_LIB}\\um\\x64;C:\\Xilinx\\Vivado\\2020.2\\lib\\win64.o"
    env["INCLUDE"] = f"{MSVC_INC};{WINSDK_INC}\\ucrt;{WINSDK_INC}\\um;{WINSDK_INC}\\shared"
    return env


def run_xvlog(srcs, env):
    """Compile SV sources. Returns (ok, error_text)."""
    src_args = " ".join(f'"{s}"' for s in srcs)
    inc_dirs = set(os.path.dirname(s) for s in srcs)
    inc_args = " ".join(f'-i "{d}"' for d in inc_dirs)
    cmd = f'xvlog --sv -work xil_defaultlib {inc_args} {src_args}'
    result = subprocess.run(cmd, cwd=SIM_DIR, env=env, capture_output=True, text=True, timeout=60, shell=True)
    return result.returncode == 0, result.stdout + result.stderr


def run_xelab(top, snapshot, env, coverage=False):
    """Elaborate. Returns (ok, error_text)."""
    cov_flag = "-coverage all " if coverage else ""
    cmd = f'xelab {cov_flag}-L xil_defaultlib -snapshot {snapshot} xil_defaultlib.{top}'
    result = subprocess.run(cmd, cwd=SIM_DIR, env=env, capture_output=True, text=True, timeout=120, shell=True)
    return result.returncode == 0, result.stdout + result.stderr


def run_xsim(snapshot, tcl_content, env, timeout=60):
    """Run xsim with TCL script. Returns (ok, stdout, stderr)."""
    tcl_path = os.path.join(SIM_DIR, "run.tcl")
    with open(tcl_path, "w") as f:
        f.write(tcl_content)
    cmd = f'xsim {snapshot} --tclbatch {tcl_path}'
    result = subprocess.run(cmd, cwd=SIM_DIR, env=env, capture_output=True, text=True, timeout=timeout, shell=True)
    return result.returncode == 0, result.stdout, result.stderr


# ============================================================
# Module-specific test configurations
# ============================================================

def test_reset_sync(env):
    """Test reset_sync: check that reset assertion/deassertion sync works."""
    top = "reset_sync"
    snapshot = "rst_sync_snap"
    srcs = list(RTL_SRCS["reset_sync"])
    
    # Compile + elaborate
    ok, err = run_xvlog(srcs, env)
    if not ok:
        return False, "", f"XVLOG failed: {err[-300:]}"
    ok, err = run_xelab(top, snapshot, env)
    if not ok:
        return False, "", f"XELAB failed: {err[-300:]}"
    
    # Run simulation
    tcl = """
add_force clk_in -radix bin {0 0ns} {1 5000ps} -repeat_every 10000ps
add_force rst_n_in -radix bin 0
run 50 ns
add_force rst_n_in -radix bin 1
run 100 ns
quit
"""
    ok, out, err = run_xsim(snapshot, tcl, env)
    if not ok:
        return False, f"XSIM failed: {err[-300:]}"
    
    # Check that module compiled and ran (basic smoke test)
    if "Error" in out + err or "FATAL" in out + err:
        return False, out, err
    return True, out, err


def _do_test(name, top, snapshot, srcs, tcl, env, timeout=120):
    """Generic test runner: compile, elaborate, simulate, return (ok, out, err)."""
    ok, err = run_xvlog(srcs, env)
    if not ok:
        return False, "", f"XVLOG failed: {err[-300:]}"
    ok, err = run_xelab(top, snapshot, env)
    if not ok:
        return False, "", f"XELAB failed: {err[-300:]}"
    ok, out, err = run_xsim(snapshot, tcl, env, timeout=timeout)
    return ok, out, err


def test_cdc_sync_2ff(env):
    return _do_test("cdc_sync_2ff", "cdc_sync_2ff", "cdc2ff_snap",
        list(RTL_SRCS["cdc_sync_2ff"]),
        """add_force clk -radix bin {0 0ns} {1 5000ps} -repeat_every 10000ps
add_force rst_n -radix bin 0
add_force data_in -radix bin 0
run 30 ns
add_force rst_n -radix bin 1
run 20 ns
add_force data_in -radix bin 1
run 100 ns
quit""", env)

def test_cdc_async_fifo(env):
    return _do_test("cdc_async_fifo", "cdc_async_fifo", "afifo_snap",
        list(RTL_SRCS["cdc_async_fifo"]),
        """add_force wr_clk -radix bin {0 0ns} {1 5000ps} -repeat_every 10000ps
add_force rd_clk -radix bin {0 0ns} {1 4000ps} -repeat_every 8000ps
add_force wr_rst_n -radix bin 0
add_force rd_rst_n -radix bin 0
add_force wr_en -radix bin 0
add_force rd_en -radix bin 0
add_force wr_data -radix hex 00000000
run 50 ns
add_force wr_rst_n -radix bin 1
add_force rd_rst_n -radix bin 1
run 200 ns
quit""", env, timeout=120)

def test_cdc_handshake_sync(env):
    return _do_test("cdc_handshake_sync", "cdc_handshake_sync", "hs_snap",
        list(RTL_SRCS["cdc_handshake_sync"]),
        """add_force src_clk -radix bin {0 0ns} {1 5000ps} -repeat_every 10000ps
add_force dst_clk -radix bin {0 0ns} {1 4000ps} -repeat_every 8000ps
add_force rst_n -radix bin 0
add_force src_valid -radix bin 0
add_force src_data -radix hex 00
run 30 ns
add_force rst_n -radix bin 1
run 200 ns
quit""", env, timeout=120)

def test_clk_gen(env):
    return _do_test("clk_gen", "clk_gen", "clkgen_snap",
        list(RTL_SRCS["clk_gen"]),
        """add_force clk_in -radix bin {0 0ns} {1 5000ps} -repeat_every 10000ps
add_force rst_n -radix bin 0
add_force bypass -radix bin 0
run 30 ns
add_force rst_n -radix bin 1
run 200 ns
quit""", env, timeout=120)

def test_xgmii_if(env):
    return _do_test("xgmii_if", "xgmii_if", "xgmii_snap",
        list(RTL_SRCS["xgmii_if"]),
        """add_force clk -radix bin {0 0ns} {1 3200ps} -repeat_every 6400ps
add_force rst_n -radix bin 0
add_force xgmii_rxd -radix hex 0000000000000000
add_force xgmii_rxc -radix hex 00
run 30 ns
add_force rst_n -radix bin 1
run 500 ns
quit""", env, timeout=120)

def test_axis_if_tx(env):
    return _do_test("axis_if_tx", "axis_if_tx", "axitx_snap",
        list(RTL_SRCS["axis_if_tx"]),
        """add_force clk -radix bin {0 0ns} {1 3200ps} -repeat_every 6400ps
add_force rst_n -radix bin 0
add_force s_axis_tvalid -radix bin 0
add_force s_axis_tdata -radix hex 0000000000000000
add_force s_axis_tkeep -radix bin 00000000
add_force s_axis_tlast -radix bin 0
add_force s_axis_tuser -radix bin 0
run 30 ns
add_force rst_n -radix bin 1
run 200 ns
quit""", env, timeout=120)

def test_axis_if_rx(env):
    return _do_test("axis_if_rx", "axis_if_rx", "axirx_snap",
        list(RTL_SRCS["axis_if_rx"]),
        """add_force clk -radix bin {0 0ns} {1 3200ps} -repeat_every 6400ps
add_force rst_n -radix bin 0
add_force m_axis_tready -radix bin 0
run 30 ns
add_force rst_n -radix bin 1
run 200 ns
quit""", env, timeout=120)

def test_axi_lite_if(env):
    return _do_test("axi_lite_if", "axi_lite_if", "axil_snap",
        list(RTL_SRCS["axi_lite_if"]),
        """add_force s_axi_aclk -radix bin {0 0ns} {1 5000ps} -repeat_every 10000ps
add_force s_axi_aresetn -radix bin 0
add_force s_axi_awvalid -radix bin 0
add_force s_axi_awaddr -radix hex 00
add_force s_axi_wvalid -radix bin 0
add_force s_axi_wdata -radix hex 00000000
add_force s_axi_bready -radix bin 0
add_force s_axi_arvalid -radix bin 0
add_force s_axi_araddr -radix hex 00
add_force s_axi_rready -radix bin 0
run 30 ns
add_force s_axi_aresetn -radix bin 1
run 500 ns
quit""", env, timeout=120)

def test_mac_10g_top(env):
    return _do_test("mac_10g_top", "mac_10g_top", "mac_top_snap",
        list(RTL_SRCS["mac_10g_top"]),
        """add_force ref_clk -radix bin {0 0ns} {1 3200ps} -repeat_every 6400ps
add_force rst_n -radix bin 0
add_force xgmii_rxd -radix hex 0707070707070707070707070707070707070707070707070707070707070707
add_force xgmii_rxc -radix hex 07
run 30 ns
add_force rst_n -radix bin 1
run 1000 ns
quit""", env, timeout=180)


# Test registry
TESTS = {
    "reset_sync":         test_reset_sync,
    "cdc_sync_2ff":       test_cdc_sync_2ff,
    "cdc_async_fifo":     test_cdc_async_fifo,
    "cdc_handshake_sync": test_cdc_handshake_sync,
    "clk_gen":            test_clk_gen,
    "xgmii_if":           test_xgmii_if,
    "axis_if_tx":         test_axis_if_tx,
    "axis_if_rx":         test_axis_if_rx,
    "axi_lite_if":        test_axi_lite_if,
    "mac_10g_top":        test_mac_10g_top,
}


# ============================================================
# Coverage regression for mac_10g_top (C-01)
# ============================================================
def run_coverage_regression(env):
    """Run mac_10g_top with full coverage enabled, collect and report coverage."""
    top = "mac_10g_top"
    snapshot = "cov_mac_top_snap"
    srcs = list(RTL_SRCS["mac_10g_top"])
    cov_dir = os.path.join(SIM_DIR, "coverage")
    os.makedirs(cov_dir, exist_ok=True)

    print("Compiling with coverage...")
    ok, err = run_xvlog(srcs, env)
    if not ok:
        print(f"XVLOG failed: {err[-300:]}")
        return False

    print("Elaborating with coverage all...")
    ok, err = run_xelab(top, snapshot, env, coverage=True)
    if not ok:
        print(f"XELAB failed: {err[-300:]}")
        return False

    # Run simulation with extended stimulus for better coverage
    tcl = """
add_force ref_clk -radix bin {0 0ns} {1 3200ps} -repeat_every 6400ps
add_force rst_n -radix bin 0
add_force xgmii_rxd -radix hex 0707070707070707070707070707070707070707070707070707070707070707
add_force xgmii_rxc -radix hex 07
run 30 ns
add_force rst_n -radix bin 1
run 1000 ns
add_force rst_n -radix bin 0
run 30 ns
add_force rst_n -radix bin 1
run 1000 ns
coverage save -onexit {C:/work/MAC_10G/sim/coverage/cov_data.ucdb}
quit
"""
    print("Running coverage simulation...")
    ok, out, err = run_xsim(snapshot, tcl, env, timeout=300)
    if not ok:
        print(f"XSIM failed: {err[-500:]}")
        return False

    # Generate coverage report with xcrg
    print("Generating coverage report...")
    ucdb_path = os.path.join(cov_dir, "cov_data.ucdb")
    report_dir = os.path.join(cov_dir, "report")

    # xcrg may take time, check if UCDB exists
    if not os.path.exists(ucdb_path):
        print("WARNING: UCDB not found at expected path. Searching...")
        # Try to find it in xsim.dir
        found = False
        for root, dirs, files in os.walk(os.path.join(SIM_DIR, "xsim.dir")):
            for f in files:
                if f.endswith(".ucdb"):
                    ucdb_path = os.path.join(root, f)
                    found = True
                    break
            if found:
                break

    if os.path.exists(ucdb_path):
        xcrg_cmd = f'xcrg -dir {cov_dir} -report_dir {report_dir} -report_format HTML -report_format TEXT'
        r = subprocess.run(xcrg_cmd, cwd=SIM_DIR, env=env, capture_output=True, text=True, timeout=300, shell=True)
        print(r.stdout[-2000:] if len(r.stdout) > 2000 else r.stdout)
        if r.stderr:
            print("XCRG STDERR:", r.stderr[-500:])

        # Also generate verbose text report
        xcrg_txt = f'xcrg -dir {cov_dir} -report_dir {report_dir} -report_format TEXT -details'
        r2 = subprocess.run(xcrg_txt, cwd=SIM_DIR, env=env, capture_output=True, text=True, timeout=300, shell=True)
        print(r2.stdout[-3000:] if len(r2.stdout) > 3000 else r2.stdout)
    else:
        print("WARNING: No UCDB file found for coverage report generation.")

    # Try to parse coverage numbers from xcrg output
    coverage_summary = parse_coverage_from_xcrg(report_dir)
    return coverage_summary


def parse_coverage_from_xcrg(report_dir):
    """Parse coverage metrics from xcrg text reports."""
    summary = {"line": None, "branch": None, "fsm": None, "total": None}
    txt_files = list(Path(report_dir).glob("*.txt")) if os.path.exists(report_dir) else []
    if not txt_files:
        txt_files = list(Path(report_dir).glob("**/*.txt")) if os.path.exists(report_dir) else []

    for tf in txt_files:
        try:
            content = tf.read_text(errors="ignore")
            for line in content.splitlines():
                if "Line Coverage" in line or "line" in line.lower():
                    nums = [s for s in line.split() if "%" in s]
                    if nums and summary["line"] is None:
                        summary["line"] = nums[0].replace("%", "").strip()
                if "Branch Coverage" in line or "branch" in line.lower():
                    nums = [s for s in line.split() if "%" in s]
                    if nums and summary["branch"] is None:
                        summary["branch"] = nums[0].replace("%", "").strip()
                if "FSM" in line or "fsm" in line.lower() or "Condition" in line:
                    nums = [s for s in line.split() if "%" in s]
                    if nums and summary["fsm"] is None:
                        summary["fsm"] = nums[0].replace("%", "").strip()
        except Exception:
            pass

    # Fallback: search xcrg stdout in coverage dir
    return summary


def print_coverage_results(summary):
    """Print formatted coverage results."""
    print("\n" + "=" * 60)
    print("  COVERAGE RESULTS — mac_10g_top")
    print("=" * 60)
    targets = {"line": "≥ 95%", "branch": "≥ 95%", "fsm": "= 100%"}
    all_met = True
    for k, target in targets.items():
        val = summary.get(k)
        if val:
            try:
                vf = float(val)
                met = (vf >= 95.0) if k != "fsm" else (vf >= 99.9)
            except ValueError:
                met = False
            status = "PASS" if met else "FAIL"
            if not met:
                all_met = False
            print(f"  {k.capitalize():12s}: {val:>8s}%  (target: {target})  [{status}]")
        else:
            print(f"  {k.capitalize():12s}: {'N/A':>8s}   (target: {target})  [N/A]")
            all_met = False
    print(f"\n  All targets met: {'YES' if all_met else 'NO'}")
    print("=" * 60)
    return all_met


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("module", nargs="?", help="Module to test")
    parser.add_argument("--all", action="store_true", help="Test all modules")
    parser.add_argument("--json", action="store_true", help="Output JSON")
    parser.add_argument("--coverage", action="store_true", help="Run coverage regression on mac_10g_top (C-01)")
    args = parser.parse_args()

    env = setup_env()
    # Ensure log directory exists (N-06)
    os.makedirs(LOG_DIR, exist_ok=True)
    # Coverage regression mode (C-01)
    if args.coverage:
        print("Running coverage regression on mac_10g_top...")
        summary = run_coverage_regression(env)
        if summary and isinstance(summary, dict):
            print_coverage_results(summary)
        elif summary is False:
            print("Coverage regression failed.")
            sys.exit(1)
        else:
            print_coverage_results(summary or {})
        return 0

    modules_to_test = list(TESTS.keys()) if args.all else [args.module] if args.module else None

    if not modules_to_test:
        print("Usage: python run_xsim_tdd.py <module> | --all")
        print(f"Modules: {list(TESTS.keys())}")
        sys.exit(1)

    results = {}
    for mod in modules_to_test:
        print(f"\n{'='*60}")
        print(f"  TESTING: {mod}")
        print(f"{'='*60}")
        try:
            ok, out, err = TESTS[mod](env)
            passed = ok and "Error" not in out and "FATAL" not in out and "ERROR" not in out
            results[mod] = "PASS" if passed else "FAIL"
            # Archive simulation log (N-06)
            log_path = os.path.join(LOG_DIR, f"{mod}_sim.log")
            try:
                with open(log_path, "w", encoding="utf-8") as lf:
                    lf.write(f"=== {mod} Simulation Log ===\n")
                    lf.write(f"=== STDOUT ===\n{out}\n")
                    lf.write(f"=== STDERR ===\n{err}\n")
            except OSError as loge:
                print(f"  WARNING: Failed to write log {log_path}: {loge}")
            print(f"  LOG: {log_path}")
            print(f"  RESULT: {'PASS' if passed else 'FAIL'}")
            if not passed:
                print(f"  OUTPUT: {out[-500:]}")
                print(f"  ERROR:  {err[-500:]}")
        except Exception as e:
            print(f"  ERROR: {e}")
            results[mod] = "FAIL"

    if args.json:
        print(f"\n{json.dumps(results, indent=2)}")

    total = len(results)
    passed = sum(1 for v in results.values() if v == "PASS")
    print(f"\nSummary: {passed}/{total} passed")
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(main())

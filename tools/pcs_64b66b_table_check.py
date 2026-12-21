#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
pcs_64b66b_table_check.py — 64B/66B 码表静态核对 (P0-02)

纯 Python, 不依赖 Vivado / 仿真器:
  1. 解析 rtl/mac/mac_10g_pkg.sv 与 rtl/pcs/pcs_64b66b_enc.sv 中的
     XGMII txc 常量及 case 分支;
  2. 按 IEEE 802.3 Table 49-1 / Figure 49-7 的期望码表, 对 0x00..0xFF
     全部 256 种 txc 逐一比对 BTF 与数据 lane 位置;
  3. 非法 txc 必须映射为错误块 BTF=0x00 (0x00 不在标准有效 BTF 集合内)。

退出码: 0 = 无 FAIL (允许已登记偏差); 1 = 存在 FAIL。

用法:
    python3 tools/pcs_64b66b_table_check.py [--repo-root .]
"""

import argparse
import re
import sys
from pathlib import Path

# ---------------------------------------------------------------------------
# IEEE 802.3 Table 49-1 / Figure 49-7 期望表
#   控制块 BTF -> (块格式, 数据起始 lane, 数据字节数)
#   终止块 0x87..0xFF 依次对应 /T/ 在 lane0..7
# ---------------------------------------------------------------------------
BTF_FORMAT = {
    0x1E: ("8C",            None, 0),
    0x2D: ("7C+1D",          7,    1),
    0x33: ("6C+2D",          6,    2),
    0x66: ("4C+4D",          4,    4),
    0x55: ("2C+6D",          2,    6),
    0x78: ("S+7D",           1,    7),
    0x4B: ("O+7D",           1,    7),
    0x87: ("T0+7C",         None, 0),
    0x99: ("1D+T1+6C",       0,    1),
    0xAA: ("2D+T2+5C",       0,    2),
    0xB4: ("3D+T3+4C",       0,    3),
    0xCC: ("4D+T4+3C",       0,    4),
    0xD2: ("5D+T5+2C",       0,    5),
    0xE1: ("6D+T6+1C",       0,    6),
    0xFF: ("7D+T7",          0,    7),
}

# txc -> 允许的 BTF 集合 (含字符相关分支与错误回退)
EXPECTED = {
    0x00: {"kind": "data", "btf": set()},
    0x01: {"kind": "ctrl", "btf": {0x78, 0x4B, 0x00}},   # /S/, /O/, 非法字符
    0x0F: {"kind": "ctrl", "btf": {0x66}},   # 4C+4D
    0x03: {"kind": "ctrl", "btf": {0x55}},   # 2C+6D
    0x3F: {"kind": "ctrl", "btf": {0x33}},
    0x7F: {"kind": "ctrl", "btf": {0x2D}},
    0x80: {"kind": "ctrl", "btf": {0xFF}},
    0xC0: {"kind": "ctrl", "btf": {0xE1}},
    0xE0: {"kind": "ctrl", "btf": {0xD2}},
    0xF0: {"kind": "ctrl", "btf": {0xCC}},
    0xF8: {"kind": "ctrl", "btf": {0xB4}},
    0xFC: {"kind": "ctrl", "btf": {0xAA}},
    0xFE: {"kind": "ctrl", "btf": {0x99}},
    0xFF: {"kind": "ctrl", "btf": {0x87, 0x1E, 0x00}},  # T lane0 / 全 IDLE / 非法
}
ERROR_BTF = {0x00}

# 已登记偏差: 标准合法模式但本设计未实现 (不计 FAIL)
DEVIATIONS = {
    0xF1: "标准 XGMII 序列有序集模式 (lane0=/Q/, lane1-3=O code, lane4-7=/I/); "
          "本设计用 0x01+/O/ 简化映射产生 0x4B, 未实现 0xF1 入口",
}

# 各 BTF 的数据 payload 赋值 (规范化后的源码片段)
SLICE_EXPECT = {
    0x78: ["enc_block0[65:10]=txd_q[63:8]"],
    0x4B: ["enc_block0[65:10]=txd_q[63:8]"],
    0x87: ["enc_block0[65:10]=IDLE56"],
    0x1E: ["enc_block0[65:10]=IDLE56"],
    0x99: ["enc_block0[17:10]=txd_q[7:0]"],
    0xAA: ["enc_block0[25:10]=txd_q[15:0]"],
    0xB4: ["enc_block0[33:10]=txd_q[23:0]"],
    0xCC: ["enc_block0[41:10]=txd_q[31:0]"],
    0xD2: ["enc_block0[49:10]=txd_q[39:0]"],
    0xE1: ["enc_block0[57:10]=txd_q[47:0]"],
    0xFF: ["enc_block0[65:10]=txd_q[55:0]"],
    0x66: ["enc_block0[65:34]=txd_q[63:32]"],
    0x55: ["enc_block0[65:18]=txd_q[63:16]"],
    0x33: ["enc_block0[65:50]=txd_q[63:48]"],
    0x2D: ["enc_block0[65:58]=txd_q[63:56]"],
}

CASE_ITEM_RE = re.compile(r"^ {12}([A-Za-z_0-9]+|default):", re.M)
DEC_ITEM_RE = re.compile(r"^ {20}(8'h[0-9A-Fa-f]{2}|default):", re.M)
BTF_ASSIGN_RE = re.compile(r"enc_block0\[9:2\]\s*=\s*8'h([0-9A-Fa-f]{2})")
DEC_TXC_RE = re.compile(r"dec_txc\s*=\s*(?:8'h([0-9A-Fa-f]{2})|(XGMII_TXC_\w+))")
PKG_CONST_RE = re.compile(
    r"localparam\s+logic\s*\[7:0\]\s+(XGMII_TXC_\w+)\s*=\s*8'h([0-9A-Fa-f]+)")
ENC_CONST_RE = re.compile(
    r"localparam\s+logic\s*\[7:0\]\s+(TXC_\w+)\s*=\s*8'h([0-9A-Fa-f]+)")

# 解码器 BTF -> 期望 XGMII txc
DEC_EXPECT = {
    0x1E: 0xFF, 0x78: 0x01, 0x4B: 0x01,
    0x87: 0xFF, 0x99: 0xFE, 0xAA: 0xFC, 0xB4: 0xF8,
    0xCC: 0xF0, 0xD2: 0xE0, 0xE1: 0xC0, 0xFF: 0x80,
    0x66: 0x0F, 0x55: 0x03, 0x33: 0x3F, 0x2D: 0x7F,
}


def norm_expr(s: str) -> str:
    return re.sub(r"\s+", "", s)


def parse_consts(text: str, regex) -> dict:
    return {m.group(1): int(m.group(2), 16) for m in regex.finditer(text)}


def extract_case_block(enc_text: str) -> str:
    start = enc_text.index("case (txc_q)")
    # 外层 endcase 缩进 8 空格; 内层 case(txd_q) 的 endcase 缩进 16 空格
    end_m = re.compile(r"\n {8}endcase").search(enc_text, start)
    if not end_m:
        raise RuntimeError("未找到 case (txc_q) 的 endcase")
    return enc_text[start:end_m.end()]


def parse_branches(case_text: str, consts: dict):
    """返回 {txc: {"btf": set(), "body": str}}, 以及 default 分支。"""
    items = list(CASE_ITEM_RE.finditer(case_text))
    branches, default_body = {}, ""
    for i, m in enumerate(items):
        label = m.group(1)
        body = case_text[m.end(): items[i + 1].start() if i + 1 < len(items) else len(case_text)]
        if label == "default":
            default_body = body
            continue
        if label in consts:
            val = consts[label]
        elif label.startswith("8'h"):
            val = int(label, 16)
        else:
            continue
        btf = {int(x, 16) for x in BTF_ASSIGN_RE.findall(body)}
        branches[val] = {"btf": btf, "body": body}
    return branches, default_body


def parse_dec_branches(dec_text: str, consts: dict) -> dict:
    start = dec_text.index("case (btf)")
    end_m = re.compile(r"\n {16}endcase").search(dec_text, start)
    if not end_m:
        raise RuntimeError("未找到 case (btf) 的 endcase")
    text = dec_text[start:end_m.end()]
    items = list(DEC_ITEM_RE.finditer(text))
    out = {}
    for i, m in enumerate(items):
        label = m.group(1)
        if label == "default":
            continue
        body = text[m.end(): items[i + 1].start() if i + 1 < len(items) else len(text)]
        tm = DEC_TXC_RE.search(body)
        if not tm:
            continue
        out[int(label.replace("8'h", ""), 16)] = (
            int(tm.group(1), 16) if tm.group(1) else consts.get(tm.group(2), -1))
    return out


def check(repo_root: Path) -> int:
    pkg = (repo_root / "rtl/mac/mac_10g_pkg.sv").read_text(encoding="utf-8", errors="replace")
    enc = (repo_root / "rtl/pcs/pcs_64b66b_enc.sv").read_text(encoding="utf-8", errors="replace")

    consts = parse_consts(pkg, PKG_CONST_RE)
    consts.update(parse_consts(enc, ENC_CONST_RE))
    branches, default_body = parse_branches(extract_case_block(enc), consts)

    default_btf = {int(x, 16) for x in BTF_ASSIGN_RE.findall(default_body)}
    if not default_btf:
        default_btf = set(ERROR_BTF)

    print("=== PCS 64B/66B Table Check (IEEE 802.3 Table 49-1 / Figure 49-7) ===")
    print(f"RTL      : {repo_root / 'rtl/pcs/pcs_64b66b_enc.sv'}")
    print(f"case 分支: {len(branches)} 个显式 txc + default")
    print()
    print("txc    expected BTF            actual BTF              result")
    print("-----  ----------------------  ----------------------  ------")

    fails = []
    devs = []
    explicit = sorted(branches)

    # 1) 显式分支
    for txc in explicit:
        exp = EXPECTED.get(txc)
        act = branches[txc]["btf"]
        if exp is None:
            # RTL 显式分支但标准无此合法模式 (应只允许错误块)
            exp_btf = ERROR_BTF
        else:
            exp_btf = exp["btf"]
        if txc == 0x00:
            # 数据块: 无 BTF 常量, 检查 SH=01 与 64bit 数据直通
            ok = ("enc_block0[1:0]=2'b01" in norm_expr(branches[txc]["body"]) and
                  "enc_block0[65:2]=txd_q" in norm_expr(branches[txc]["body"]))
            exp_s = "DATA (SH=01)"
            act_s = "DATA (SH=01)" if ok else norm_expr(branches[txc]["body"])[:22]
            result = "OK" if ok else "FAIL"
            if not ok:
                fails.append((txc, exp_s, act_s))
        else:
            exp_s = "{" + ",".join(f"0x{b:02X}" for b in sorted(exp_btf)) + "}"
            act_s = "{" + ",".join(f"0x{b:02X}" for b in sorted(act)) + "}"
            ok = (act == exp_btf)
            result = "OK" if ok else "FAIL"
            if not ok:
                fails.append((txc, exp_s, act_s))
        print(f"0x{txc:02X}   {exp_s:<22}  {act_s:<22}  {result}")

    # 2) 其余 256 - 显式 的 txc: 必须走 default 错误块
    hidden = [t for t in range(256) if t not in branches]
    bad_hidden = [t for t in hidden if default_btf != ERROR_BTF]
    ok_hidden = len(hidden) - len(bad_hidden)
    print(f"other  {len(hidden):>3} patterns        -> default BTF "
          f"{{{','.join(f'0x{b:02X}' for b in sorted(default_btf))}}}"
          f"        {'OK' if not bad_hidden else 'FAIL'}")

    # 3) 数据 payload 位置检查 (按 BTF 对应分支)
    print()
    print("-- payload lane 位置检查 --")
    slice_fail = []
    for txc in explicit:
        body = norm_expr(branches[txc]["body"])
        for btf in branches[txc]["btf"]:
            for exp_expr in SLICE_EXPECT.get(btf, []):
                ok = exp_expr in body
                if not ok:
                    slice_fail.append((txc, btf, exp_expr))
                    print(f"0x{txc:02X} BTF 0x{btf:02X}: 期望 {exp_expr}  [FAIL]")
    if not slice_fail:
        print("all explicit branches: payload/data lane 赋值与 Table 49-1 一致  [OK]")

    # 4) 解码器反向映射
    dec = (repo_root / "rtl/pcs/pcs_64b66b_dec.sv").read_text(encoding="utf-8", errors="replace")
    dec_map = parse_dec_branches(dec, consts)
    print()
    print("-- 解码器 BTF -> txc 反向映射检查 --")
    dec_fail = []
    for btf, exp_txc in sorted(DEC_EXPECT.items()):
        act = dec_map.get(btf)
        ok = (act == exp_txc)
        print(f"BTF 0x{btf:02X} -> txc 0x{exp_txc:02X}  实际 "
              f"{'0x%02X' % act if act is not None else 'MISSING'}  "
              f"{'OK' if ok else 'FAIL'}")
        if not ok:
            dec_fail.append((btf, exp_txc, act))
    extra = sorted(set(dec_map) - set(DEC_EXPECT))
    if extra:
        print(f"额外 BTF 分支: {', '.join('0x%02X' % b for b in extra)} (需人工复核)")

    # 5) 已登记偏差
    print()
    print("-- 已登记偏差 (不计 FAIL) --")
    if DEVIATIONS:
        for t, msg in DEVIATIONS.items():
            act = branches.get(t, default_btf)
            print(f"0x{t:02X}: 期望 0x4B, 实际 "
                  f"{{{','.join(f'0x{b:02X}' for b in sorted(act))}}} — {msg}")
    else:
        print("none")

    total = 256
    n_fail = len(fails) + len(bad_hidden) + len(slice_fail) + len(dec_fail)
    print()
    print(f"SUMMARY: {total} txc patterns, {len(explicit)} explicit + {ok_hidden} default; "
          f"enc FAIL={len(fails) + len(bad_hidden) + len(slice_fail)}, "
          f"dec FAIL={len(dec_fail)}, DEV={len(DEVIATIONS)}")
    if n_fail:
        print("RESULT: FAIL")
        return 1
    print("RESULT: PASS (with registered deviations)" if DEVIATIONS else "RESULT: PASS")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo-root", default=".", help="仓库根目录 (默认当前目录)")
    args = ap.parse_args()
    return check(Path(args.repo_root).resolve())


if __name__ == "__main__":
    sys.exit(main())

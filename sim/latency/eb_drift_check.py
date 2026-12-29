#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""eb_drift_check.py — 弹性缓冲 ±ppm 漂移专用检查器 (N=8 / N=16 值守)

为什么单独写:
  全通路周期模型 rx_latency_model.py --mode drift 把「写侧列流生成」「EB」
  「rx_engine」「AXIS 对齐」混在一个事件循环里, 长跑时定位困难; 且它的
  输出流比对按"位置"逐列对齐, 插入/删除 IDLE 后会整体错位, 产生假 mismatch。
  本检查器只建模 pcs_rx_elastic_buffer 的读写语义, 逐行可对照 RTL, 判据为:
    1. 无数据列丢失/重复/错序 (输入非 IDLE 列序列 == 输出非 IDLE 列序列)
    2. 无覆盖写: 写侧真实占用 (wptr-rptr, 模 2^PT_W) 从不超过 FIFO_DEPTH
    3. 水位均值/峰值、IDLE 插入/删除次数、帧内插入次数

与 RTL 的对应关系 (rtl/pcs/pcs_rx_elastic_buffer.sv):
  - 写口: wr_valid_i 每拍最多写 1 条, 指针按 2^PT_W 回绕
  - 读口: 每 rd_clk 拍固定尝试输出 1 条
      level = (wr_ptr_synced - rd_ptr) mod 2^PT_W        (:85-87, 本轮修正)
      level == 0                → 插入 IDLE 列, 指针不动   (:98)
      level >= OVERFLOW 且队头 IDLE → 删除该列, 指针 +1    (:96)
      否则                      → 输出队头, 指针 +1
  - 写指针经 3-FF 同步 (rd 侧看到的是 3 拍前的值)            (:44-46)
  - 复位后 SETTLE_CYCLES 拍内只预取不输出 (启动屏蔽窗口)

用法:
  python3 sim/latency/eb_drift_check.py --depth 8  --ovf 6  --settle 4 --ppm 100
  python3 sim/latency/eb_drift_check.py --depth 16 --ovf 14 --settle 4 --ppm -100
  python3 sim/latency/eb_drift_check.py --sweep
"""

import argparse
import json
import math
import random

T_XGMII = 6.40          # ns, 156.25 MHz 读侧
IDLE_BYTE = 0x07
CHAR_TERM = 0xFD


def idle_col():
    return (0x0707070707070707, 0xFF, 'I')


def data_col(i):
    return (0x1000000000000000 + i, 0x00, 'D')


def build_stream(seed, n_read_slots, ifg_cols=3):
    """生成连续 XGMII 列流: 帧 (64/512/1518 随机) + IFG IDLE 列

    线侧永远是满列流 (10GBASE-R 连续 66-bit 块), 帧之间为 IDLE 列。
    ifg_cols=3 → 24 字节 IFG (标准 12 字节上取整到列 + 1 列余量)。
    """
    rnd = random.Random(seed)
    cols = []
    fid = 0
    di = 0
    while len(cols) < n_read_slots + 4096:
        L = rnd.choice([64, 128, 512, 1024, 1518])
        ncols = (L + 4 + 7) // 8
        for k in range(ncols):
            cols.append(data_col(di))
            di += 1
        for _ in range(ifg_cols):
            cols.append(idle_col())
        fid += 1
    return cols


def run(depth, ovf, settle, ppm, slots, seed=1, ifg_cols=3, under=2,
        delete_mode='skip'):
    ADDR_W = max(1, (depth - 1).bit_length())
    PT_W = ADDR_W + 1
    PMOD = 1 << PT_W
    cols = build_stream(seed, slots, ifg_cols)

    mem = [None] * depth
    wptr = 0
    rptr = 0
    w_total = 0               # 单调写计数 (真实占用用, 不能用模指针相减)
    r_total = 0
    sync = [0, 0, 0]          # 3-FF: sync[0] 最新
    n_ins = n_del = ins_mid = del_mid = 0
    overrun = 0
    max_true_occ = 0
    occ_sum = 0
    occ_n = 0
    level_hist = {}
    out = []
    frame_open = False

    tw = T_XGMII / (1.0 + ppm * 1e-6)     # 写侧列周期 (线侧频偏)
    next_w = 0.0
    wi = 0
    t = 0.0
    settle_t = settle * T_XGMII

    for slot in range(slots):
        t = slot * T_XGMII
        # ---- 写侧: 到点就把下一列写入 (可能多列) ----
        while next_w <= t and wi < len(cols):
            c = cols[wi]
            wi += 1
            next_w += tw
            if w_total - r_total >= depth:
                overrun += 1          # 覆盖未读数据 → 真实丢字节
            mem[wptr % depth] = c
            wptr = (wptr + 1) % PMOD
            w_total += 1
            max_true_occ = max(max_true_occ, w_total - r_total)
        # ---- 3-FF 同步 ----
        sync = [wptr, sync[0], sync[1]]
        synced = sync[2]
        level = (synced - rptr) % PMOD
        level_hist[min(level, 63)] = level_hist.get(min(level, 63), 0) + 1
        occ_sum += w_total - r_total
        occ_n += 1

        head = mem[rptr % depth]
        if head is None:
            head = idle_col()
        startup = t > settle_t
        if not startup:
            continue                  # 启动屏蔽窗口: 不输出, 指针不动
        if level >= ovf and head[2] == 'I':
            n_del += 1
            if frame_open:
                del_mid += 1
            if delete_mode == 'legacy':
                # 现行 RTL: 删除拍不输出, 指针 +1 —— 与普通读拍消耗条目数相同,
                # 因此对"水位"没有任何收敛作用 (本检查器的关键发现)
                rptr = (rptr + 1) % PMOD
                r_total += 1
            else:
                # 修正: 删除拍同时输出"下一个条目"并把指针 +2 (一次消耗 2 条)
                nxt = mem[(rptr + 1) % depth] or idle_col()
                rptr = (rptr + 2) % PMOD
                r_total += 2
                out.append(nxt)
                if nxt[2] == 'D':
                    frame_open = True
                else:
                    frame_open = False
        elif level == 0:
            out.append(idle_col())
            n_ins += 1
            if frame_open:
                ins_mid += 1
        else:
            out.append(head)
            if head[2] == 'D':
                frame_open = True
            else:
                frame_open = False
            rptr = (rptr + 1) % PMOD
            r_total += 1

    # ---- 判据 1: 非 IDLE 列序列必须逐列一致 ----
    #   有限长跑的尾部允许有未排空列 (tail_unflushed), 不算丢失;
    #   真正判据是"已输出列必须与期望序列逐列相同, 且无重复"
    exp = [c for c in cols[:wi] if c[2] == 'D']
    got = [c for c in out if c[2] == 'D']
    n_cmp = min(len(exp), len(got))
    mismatch = sum(1 for k in range(n_cmp) if exp[k] != got[k])
    tail_unflushed = len(exp) - len(got) if len(exp) > len(got) else 0
    dup = len(got) - len(exp) if len(got) > len(exp) else 0

    return {
        'depth': depth, 'ovf_thresh': ovf, 'under_thresh': under,
        'settle_cycles': settle, 'ppm': ppm, 'read_slots': slots,
        'write_period_ns': round(tw, 6),
        'columns_written': wi, 'columns_read_out': len(out),
        'idle_inserted': n_ins, 'idle_deleted': n_del,
        'midframe_insert': ins_mid, 'midframe_delete': del_mid,
        'overrun_write': overrun,
        'max_true_occupancy': max_true_occ,
        'mean_true_occupancy': round(occ_sum / max(1, occ_n), 3),
        'level_hist': dict(sorted(level_hist.items())),
        'data_columns_expected': len(exp), 'data_columns_out': len(got),
        'data_mismatch': mismatch, 'tail_unflushed': tail_unflushed,
        'data_dup': dup,
        'verdict': 'PASS' if (overrun == 0 and mismatch == 0 and dup == 0)
                   else 'FAIL',
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--depth', type=int, default=8)
    ap.add_argument('--ovf', type=int, default=6)
    ap.add_argument('--under', type=int, default=2)
    ap.add_argument('--settle', type=int, default=4)
    ap.add_argument('--ppm', type=float, default=100.0)
    ap.add_argument('--slots', type=int, default=1000000)
    ap.add_argument('--seed', type=int, default=1)
    ap.add_argument('--ifg-cols', type=int, default=3)
    ap.add_argument('--sweep', action='store_true')
    ap.add_argument('--delete-mode', default='skip',
                    choices=['skip', 'legacy'],
                    help='skip=删除拍同时输出下一条并 +2 (修正); legacy=现行 RTL (+1 不输出)')
    ap.add_argument('--json', default='')
    a = ap.parse_args()

    if a.sweep:
        out = []
        for (d, o, s) in ((32, 30, 20), (16, 14, 4), (16, 12, 4),
                          (16, 10, 4), (8, 6, 4), (8, 4, 4)):
            for ppm in (100.0, -100.0, 200.0):
                r = run(d, o, s, ppm, a.slots, a.seed, a.ifg_cols, a.under,
                        a.delete_mode)
                out.append(r)
                print(json.dumps({k: r[k] for k in (
                    'depth', 'ovf_thresh', 'settle_cycles', 'ppm',
                    'idle_inserted', 'idle_deleted', 'midframe_insert',
                    'midframe_delete', 'overrun_write', 'max_true_occupancy',
                    'mean_true_occupancy', 'tail_unflushed', 'data_dup',
                    'data_mismatch', 'verdict')}, ensure_ascii=False))
        if a.json:
            json.dump(out, open(a.json, 'w', encoding='utf-8'),
                      ensure_ascii=False, indent=1)
        return 0

    r = run(a.depth, a.ovf, a.settle, a.ppm, a.slots, a.seed, a.ifg_cols,
            a.under, a.delete_mode)
    print(json.dumps(r, ensure_ascii=False, indent=1))
    if a.json:
        json.dump(r, open(a.json, 'w', encoding='utf-8'),
                  ensure_ascii=False, indent=1)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())

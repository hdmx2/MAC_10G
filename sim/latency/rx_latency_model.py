#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""rx_latency_model.py — RX 通路周期级模型（延迟标定 + ±100ppm 弹性缓冲漂移）

逐级对应 RTL（参数名与 RTL 一致）：
  pcs_gearbox (RX 32→66)              rtl/pcs/pcs_gearbox.sv:135-175
  pcs_block_sync / descrambler / dec   纯组合，0 个 always_ff → 0 拍
  pcs_rx_elastic_buffer               rtl/pcs/pcs_rx_elastic_buffer.sv
      wr_clk=pcs_clk, rd_clk=xgmii_clk, wr_ptr 3-FF 同步, 队头预取 head_r,
      输出寄存 rd_valid_o, 水位 0 插 IDLE, 水位 ≥ OVERFLOW_THRESHOLD 且队头 IDLE 删 IDLE,
      读侧自由走（不等待半满）
  rx_engine_10g                       rtl/mac/rx_engine_10g.sv:433-466 / 187-428
  cdc_async_fifo (FWFT, 3-FF Gray)    rtl/cdc/cdc_async_fifo.sv:162-190
  axis_if_rx (FWFT 输出寄存)           rtl/interface/axis_if_rx.sv:47-66

探针点（时间戳统一取“寄存器更新沿”）：
  P_line  : gearbox 输出含 SFD 的 66-bit 块所在 pcs 沿（块内最后一字到达）
  P_block : 该块送弹性缓冲写侧的 pcs 沿
  P_xgmii : 弹性缓冲输出该列（PCS→MAC XGMII，rx_engine 输入）的 xgmii 沿 —— PRD 口径
  P_axis  : m_axis_rx_tvalid 首拍置位的 s_axi 沿

用法：
  python3 sim/latency/rx_latency_model.py --mode latency --frames 1000 --seeds 3
  python3 sim/latency/rx_latency_model.py --mode sweep
  python3 sim/latency/rx_latency_model.py --mode drift --cycles 1000000 --ppm 100
  python3 sim/latency/rx_latency_model.py --mode gearbox
"""

import argparse
import json
import math
import random
import sys

F_PCS = 322.265625e6
F_XGMII = 156.25e6
F_SAXI = 100e6
T_PCS = 1e9 / F_PCS        # 3.10303 ns
T_XGMII = 1e9 / F_XGMII    # 6.40 ns
T_SAXI = 1e9 / F_SAXI      # 10.00 ns

IDLE_BYTE = 0x07
CHAR_START = 0xFB
CHAR_TERM = 0xFD
IDLE_COL = (0x0707070707070707, 0xFF)
START_COL = (0xD5555555555555FB, 0x01)   # lane0=/S/, lane1..6=0x55, lane7=SFD 0xD5


def term_col(n_data):
    data = 0
    rxc = 0
    for i in range(8):
        if i < n_data:
            data |= (0x30 + i) << (8 * i)
        elif i == n_data:
            data |= CHAR_TERM << (8 * i)
            rxc |= 1 << i
        else:
            data |= IDLE_BYTE << (8 * i)
            rxc |= 1 << i
    return (data, rxc)


def data_col(seed):
    data = 0
    for i in range(8):
        data |= ((seed * 31 + i * 7) & 0xFF) << (8 * i)
    return (data, 0x00)


def encode_col(col):
    data, rxc = col
    return (0b10 if rxc else 0b01) | (data << 2)


def decode_block(block):
    sync = block & 0x3
    payload = block >> 2
    rxc = 0
    if sync == 0b10:
        for i in range(8):
            b = (payload >> (8 * i)) & 0xFF
            if b in (IDLE_BYTE, CHAR_START, CHAR_TERM, 0xFE, 0x9C):
                rxc |= 1 << i
    return (payload, rxc)


def build_line(frames, ifg_scale=1.0, isolated=False):
    """生成 XGMII 列流: (data, rxc, tag)，tag=(fid,'start'|'data'|'term') 或 None

    isolated=True  : 帧间插入足够长的 IDLE，使 RX CDC 每帧前排空
                     （PRD 延迟指标的常规前提：单帧、下游无积压）
    isolated=False : 仅按“平均列速率 ≤ s_axi 列速率”配 IFG（漂移/长跑用）
    """
    cols = []
    meta = []
    for fid, length in enumerate(frames):
        ncols = (length + 4 + 7) // 8      # 数据+FCS 占用的列数
        start_idx = len(cols)
        cols.append((START_COL[0], START_COL[1], (fid, 'start')))
        for i in range(ncols):
            if i == ncols - 1:
                n = (length + 4) - 8 * i
                if n < 8:
                    c = term_col(n)
                    cols.append((c[0], c[1], (fid, 'term')))
                else:
                    c = data_col(i)
                    cols.append((c[0], c[1], (fid, 'data')))
            else:
                c = data_col(i)
                cols.append((c[0], c[1], (fid, 'data')))
        meta.append({'fid': fid, 'length': length,
                     'start_idx': start_idx, 'end_idx': len(cols) - 1})
        # IFG
        line_cols = ncols + 1
        if isolated:
            # 每帧前完整排空 RX CDC：帧内列数 × (T_SAXI/T_XGMII) + 余量
            ifg = int(math.ceil(line_cols * (T_SAXI / T_XGMII))) + 16
        else:
            # 使平均列速率不超过 s_axi 列速率（不压满 RX CDC）
            ifg = max(2, int(math.ceil(line_cols * (T_SAXI / T_XGMII - 1.0))) + 2)
        ifg = max(2, int(ifg * ifg_scale))
        for _ in range(ifg):
            cols.append((IDLE_COL[0], IDLE_COL[1], None))
    return cols, meta


class ElasticBuffer:
    """pcs_rx_elastic_buffer 读侧模型（写侧由调用者直接写 mem）"""

    def __init__(self, depth=32, half_full=16, ovf_thresh=30, under_thresh=2,
                 settle_cycles=20, level_fix=False, del_mode='legacy'):
        self.DEPTH = depth
        # 指针位宽/模数：与 RTL 一致 PT_W = $clog2(DEPTH)+1, 指针按 2^PT_W 回绕
        self.ADDR_W = max(1, (depth - 1).bit_length())
        self.PT_W = self.ADDR_W + 1
        self.PMOD = 1 << self.PT_W
        self.level_fix = level_fix
        self.del_mode = del_mode
        self.HALF = half_full
        self.OVF = ovf_thresh
        self.UNDER = under_thresh
        self.SETTLE = settle_cycles
        self.mem = [None] * depth
        self.wptr = 0
        self.rptr = 0
        self.s1 = self.s2 = self.s3 = 0
        self.settle = 0
        self.head = (0, 0, None)
        self.valid = 0
        self.data = (0, 0, None)
        self.n_ins = 0
        self.n_del = 0
        self.n_ins_mid = 0
        self.n_del_mid = 0
        self.overflow = 0
        self.underflow = 0
        self.level_hist = {}
        self.rd_frame_active = False
        self.wr_count = 0
        self.rd_count = 0

    def write(self, col):
        self.mem[self.wptr % self.DEPTH] = col
        self.wptr = (self.wptr + 1) % self.PMOD
        self.wr_count += 1

    def read_step(self):
        """一个 xgmii 沿：更新 3-FF 同步链 + 输出寄存器（非阻塞语义）"""
        self.s1, self.s2, self.s3 = self.wptr, self.s1, self.s2
        self.synced = self.s3
        if self.level_fix:
            # 修正口径：指针空间为 2^PT_W，直接模减
            level = (self.synced - self.rptr) % self.PMOD
        else:
            # RTL 现值: 回绕分支按 FIFO_DEPTH+1 补偿（与 2^PT_W 指针空间不一致）
            level = (self.synced - self.rptr) if self.synced >= self.rptr else \
                    (self.DEPTH + 1 + self.synced - self.rptr) % self.PMOD
        startup = self.settle > self.SETTLE
        head = self.head
        head_is_idle = (head[1] == 0xFF)
        del_idle = startup and level >= self.OVF and head_is_idle
        ins_idle = startup and level == 0
        nv, nd, nr, nh = 0, self.data, self.rptr, head
        if not startup:
            nh = self.mem[self.rptr % self.DEPTH] or (0, 0, None)
        elif del_idle:
            self.n_del += 1
            if head[2] is not None:
                self.n_del_mid += 1
            if self.del_mode == 'skip':
                # 修正语义: 删 IDLE 的同拍把下一条目输出, 指针 +2 (一次消耗 2 条)
                nv = 1
                nd = self.mem[(self.rptr + 1) % self.DEPTH] or (0, 0, None)
                nr = (self.rptr + 2) % self.PMOD
                nh = self.mem[nr % self.DEPTH] or (0, 0, None)
            else:
                nr = (self.rptr + 1) % self.PMOD
                nh = self.mem[nr % self.DEPTH] or (0, 0, None)
        elif ins_idle:
            nv, nd = 1, (IDLE_COL[0], IDLE_COL[1], None)
            self.n_ins += 1
            if self.rd_frame_active:
                self.n_ins_mid += 1
        else:
            nv, nd = 1, head
            nr = (self.rptr + 1) % self.PMOD
            nh = self.mem[nr % self.DEPTH] or (0, 0, None)
        self.level_hist[min(level, 31)] = self.level_hist.get(min(level, 31), 0) + 1
        if startup and level > self.OVF:
            self.overflow += 1
        if startup and level < self.UNDER:
            self.underflow += 1
        self.rptr, self.head, self.valid, self.data = nr, nh, nv, nd
        self.settle += 1
        if nv:
            self.rd_count += 1
            if nd[2] is not None:
                self.rd_frame_active = True
            elif self.rd_frame_active:
                self.rd_frame_active = False
        # 返回: (输出有效, 输出列, 是否插入 IDLE, 是否删除, 被删除列)
        return nv, nd, ins_idle, del_idle, (head if del_idle else None)


class RxPath:
    def __init__(self, eb_depth=32, eb_half=16, eb_ovf=30, ppm=0.0, seed=0,
                 settle=20, cdc_depth=16384, level_fix=False, del_mode='legacy',
                 axis_reg=True):
        rnd = random.Random(seed)
        self.t_pcs = T_PCS * (1.0 - ppm * 1e-6)
        self.t_xgmii = T_XGMII
        self.t_saxi = T_SAXI
        self.next_pcs = rnd.uniform(0.0, self.t_pcs)
        self.next_xgmii = rnd.uniform(0.0, self.t_xgmii)
        self.next_saxi = rnd.uniform(0.0, self.t_saxi)
        self.now = 0.0
        self.eb = ElasticBuffer(depth=eb_depth, half_full=eb_half,
                                ovf_thresh=eb_ovf, settle_cycles=settle,
                                level_fix=level_fix, del_mode=del_mode)
        self.gb_bits = 0
        self.gb_shift = 0
        self.pending_block = None
        # rx_engine
        self.st = 'IDLE'
        self.pre = None
        self.rx_valid = 0
        self.rx_last = 0
        self.rx_keep_nz = 0
        # 监视用（非 RTL 信号）：当前帧号，随 CDC 条目透传，仅用于把 AXI 首拍与帧配对
        self.cur_fid = None
        # CDC
        self.cdc = [None] * cdc_depth
        self.cdc_depth = cdc_depth
        self.cdc_w = 0
        self.cdc_r = 0
        self.cs1 = self.cs2 = self.cs3 = 0
        self.cdc_overflow = 0
        self.axis_reg = axis_reg
        # axis_if_rx
        self.ax_valid = 0
        self.ax_keep_nz = 0
        self.ax_last = 0
        self.ax_fid = None

    # ---- pcs 域 ----
    def pcs_step(self, word, record=None):
        self.gb_shift |= (word << self.gb_bits)
        self.gb_bits += 32
        blk = None
        if self.gb_bits >= 66:
            blk = self.gb_shift & ((1 << 66) - 1)
            self.gb_shift >>= 66
            self.gb_bits -= 66
        if self.pending_block is not None:
            col = decode_block(self.pending_block)
            if record is not None:
                record('block', col)
            self.eb.write(col)
        self.pending_block = blk

    # ---- xgmii 域 ----
    def xgmii_step(self, record=None):
        v, col, _ins, _del, _dc = self.eb.read_step()
        if v and record is not None:
            record('xgmii', col)
        self.rx_step(v, col)
        if self.rx_valid:
            if self.cdc_w - self.cdc_r >= self.cdc_depth:
                self.cdc_overflow += 1
            else:
                self.cdc[self.cdc_w % self.cdc_depth] = (self.rx_keep_nz, self.rx_last,
                                                         self.cur_fid)
                self.cdc_w += 1

    def rx_step(self, valid, col):
        data, rxc, tag = col
        if valid and tag is not None:
            self.cur_fid = tag[0]
        nxt = self.st
        if self.st == 'IDLE':
            if valid and rxc == 0x01:
                nxt = 'PREAMBLE'
        elif self.st == 'PREAMBLE':
            if valid and rxc == 0x00:
                nxt = 'DATA'
            elif not valid:
                nxt = 'IDLE'
        elif self.st == 'DATA':
            if valid and rxc == 0xFF:
                nxt = 'CHECK'
            elif not valid:
                nxt = 'IDLE'
        elif self.st == 'CHECK':
            nxt = 'IDLE'

        nv, nl, nk = 0, 0, 0
        if nxt != self.st:
            if nxt == 'DATA':
                if self.pre is not None:
                    pdata, prxc = self.pre
                    nbytes = 8 - bin(prxc).count('1')
                    emit = nbytes - 4 if nbytes > 4 else 0    # fcs_strip=1
                    if emit:
                        nv, nk = 1, 1
                    self.pre = None
            elif nxt == 'CHECK':
                nv, nl = 1, 1
        else:
            if self.st == 'PREAMBLE':
                if valid and rxc == 0x00:
                    self.pre = (data, rxc)
            elif self.st == 'DATA':
                if valid and rxc != 0xFF:
                    nbytes = 8 - bin(rxc).count('1')
                    emit = nbytes - 4 if nbytes > 4 else 0
                    if emit:
                        nv, nk = 1, 1
        self.st = nxt
        self.rx_valid, self.rx_last, self.rx_keep_nz = nv, nl, nk

    # ---- s_axi 域 ----
    def saxi_step(self, tready=1):
        self.cs1, self.cs2, self.cs3 = self.cdc_w, self.cs1, self.cs2
        empty = (self.cdc_r == self.cs3)
        if not self.axis_reg:
            # PERF-RX-LAT-64NS: axis_if_rx 取消输出寄存, tvalid = !empty,
            # 数据 = FIFO show-ahead 头字, rd_en = tvalid && tready
            if not empty:
                nk, nl, nf = self.cdc[self.cdc_r % self.cdc_depth]
                self.ax_valid, self.ax_keep_nz, self.ax_last, self.ax_fid = 1, nk, nl, nf
                if tready:
                    self.cdc_r += 1
            else:
                self.ax_valid, self.ax_keep_nz, self.ax_last, self.ax_fid = 0, 0, 0, None
            return
        pop = (not empty) and ((not self.ax_valid) or tready)
        nv, nk, nl = self.ax_valid, self.ax_keep_nz, self.ax_last
        nf = self.ax_fid
        if pop:
            nk, nl, nf = self.cdc[self.cdc_r % self.cdc_depth]
            self.cdc_r += 1
            nv = 1
        elif self.ax_valid and tready:
            nv, nk, nl, nf = 0, 0, 0, None
        self.ax_valid, self.ax_keep_nz, self.ax_last, self.ax_fid = nv, nk, nl, nf


def to_words(cols):
    """66-bit 列流 → 32-bit 字流 (LSB 先出)

    增量实现: 逐列拼装并即时吐出 32-bit 字, 位宽恒定 <98 bit。
    (旧实现把整条位流拼成一个大整数再循环右移, 复杂度 O(n²),
     1e6 拍长跑不可用; 语义不变, 尾部不足 32 bit 的残余同样丢弃。)
    """
    words = []
    acc = 0
    bits = 0
    for (d, r, _) in cols:
        acc |= encode_col((d, r)) << bits
        bits += 66
        while bits >= 32:
            words.append(acc & 0xFFFFFFFF)
            acc >>= 32
            bits -= 32
    return words


def run_latency(frames, eb_depth, eb_half, eb_ovf, ppm=0.0, seed=0, settle=20,
                level_fix=False, del_mode='legacy', axis_reg=True):
    cols, meta = build_line(frames, isolated=True)
    words = to_words(cols)
    p = RxPath(eb_depth=eb_depth, eb_half=eb_half, eb_ovf=eb_ovf, ppm=ppm,
               seed=seed, settle=settle, level_fix=level_fix,
               del_mode=del_mode, axis_reg=axis_reg)
    t_xgmii, t_block, t_line = {}, {}, {}
    block_idx = 0
    word_time = []     # 每个 32-bit 字被 pcs 沿采样的时刻

    axis_first = {}    # fid → t_axis（首拍 s_axi 沿）
    expect_first = True
    n_axis_frames = 0
    word_i = 0
    drain_deadline = None

    guard = 0
    while True:
        t = min(p.next_pcs, p.next_xgmii, p.next_saxi)
        p.now = t
        if t == p.next_pcs:
            w = words[word_i] if word_i < len(words) else 0
            word_time.append(t)
            # gearbox 与 EB 写（RTL: 块在 pcs 沿寄存输出，EB 在下一沿写入）
            p.gb_shift |= (w << p.gb_bits)
            p.gb_bits += 32
            blk = None
            if p.gb_bits >= 66:
                blk = p.gb_shift & ((1 << 66) - 1)
                p.gb_shift >>= 66
                p.gb_bits -= 66
            if p.pending_block is not None:
                col = decode_block(p.pending_block)
                tag = cols[block_idx][2] if block_idx < len(cols) else None
                if tag is not None and tag[1] == 'start':
                    t_block[tag[0]] = t
                    # 线侧起点 = 该块第一个 32-bit 字进入 gearbox 的 pcs 沿
                    first_word = (66 * block_idx) // 32
                    t_line[tag[0]] = word_time[first_word] if first_word < len(word_time) else t
                p.eb.write((col[0], col[1], tag))
                block_idx += 1
            p.pending_block = blk
            word_i += 1
            p.next_pcs += p.t_pcs
            if n_axis_frames >= len(meta) and word_i >= len(words):
                break
            if word_i >= len(words) + 8 and p.cdc_w == p.cdc_r and not p.ax_valid:
                # 线流已排空且 CDC/输出寄存器均已排空
                break
        elif t == p.next_xgmii:
            v, col, _ins, _del, _dc = p.eb.read_step()
            tag = col[2] if v else None
            if tag is not None and tag[1] == 'start':
                t_xgmii[tag[0]] = t
            p.rx_step(v, col)
            if p.rx_valid:
                p.cdc[p.cdc_w % p.cdc_depth] = (p.rx_keep_nz, p.rx_last, p.cur_fid)
                p.cdc_w += 1
            p.next_xgmii += p.t_xgmii
        else:
            # axis_if_rx 输出级:
            #   axis_reg=True  → m_axis_* 为寄存器输出, 本沿更新后要到下一 s_axi 沿
            #                    才对端口可见, 因此采样"本沿之前的寄存器值";
            #   axis_reg=False → tvalid=tvalid_comb(!empty)、数据=FIFO show-ahead 头字,
            #                    与 FIFO 头字同沿可见, 采样本沿之后的值 (少 1 拍 = 10ns)。
            pv, pk, pf = p.ax_valid, p.ax_keep_nz, p.ax_fid
            p.saxi_step()
            if p.axis_reg:
                cv, ck, cf = pv, pk, pf
            else:
                cv, ck, cf = p.ax_valid, p.ax_keep_nz, p.ax_fid
            if cv and ck and expect_first and cf is not None:
                expect_first = False
                if cf not in axis_first:
                    axis_first[cf] = t
                    n_axis_frames += 1
            if cv and p.ax_last:
                expect_first = True
            p.next_saxi += p.t_saxi
        guard += 1
        if guard > 20_000_000:
            break

    samp = {'xgmii': [], 'block': [], 'line': [], 'eb': []}
    for f in meta:
        fid = f['fid']
        if fid in axis_first and fid in t_xgmii:
            samp['xgmii'].append(axis_first[fid] - t_xgmii[fid])
        if fid in axis_first and fid in t_block:
            samp['block'].append(axis_first[fid] - t_block[fid])
        if fid in axis_first and fid in t_line:
            samp['line'].append(axis_first[fid] - t_line[fid])
        if fid in t_xgmii and fid in t_block:
            samp['eb'].append(t_xgmii[fid] - t_block[fid])
    return {
        'samples': samp,
        'eb': {'ins': p.eb.n_ins, 'del': p.eb.n_del,
               'ins_mid': p.eb.n_ins_mid, 'del_mid': p.eb.n_del_mid,
               'overflow': p.eb.overflow, 'underflow': p.eb.underflow,
               'level_hist': dict(sorted(p.eb.level_hist.items())),
               'wr': p.eb.wr_count, 'rd': p.eb.rd_count},
        'frames_measured': n_axis_frames, 'frames_expected': len(meta),
        'cdc_overflow': p.cdc_overflow,
    }


def pct(vals, q):
    if not vals:
        return float('nan')
    s = sorted(vals)
    k = (len(s) - 1) * q / 100.0
    lo, hi = int(math.floor(k)), int(math.ceil(k))
    if lo == hi:
        return s[lo]
    return s[lo] + (s[hi] - s[lo]) * (k - lo)


def run_drift(cycles, ppm, depth, half, ovf, settle=20, level_fix=False,
              del_mode='legacy', axis_reg=True):
    rnd = random.Random(7)
    frames = []
    total = 0
    while total < cycles * 1.05:
        L = rnd.choice([60, 64, 128, 300, 512, 1024, 1518])
        frames.append(L)
        total += (L + 4) // 8 + 6
    cols, meta = build_line(frames, ifg_scale=1.0)
    words = to_words(cols)
    p = RxPath(eb_depth=depth, eb_half=half, eb_ovf=ovf, ppm=ppm, seed=11,
               settle=settle, level_fix=level_fix, del_mode=del_mode,
               axis_reg=axis_reg)

    tag_seq = [c[2] for c in cols]
    expect = [(c[0], c[1]) for c in cols]
    got = 0
    mism = 0
    mid_ins = mid_del = 0
    ins = dele = 0
    wr_frame_active = False
    end_t = cycles * T_PCS
    word_i = 0

    while p.now < end_t:
        t = min(p.next_pcs, p.next_xgmii, p.next_saxi)
        p.now = t
        if t == p.next_pcs:
            w = words[word_i] if word_i < len(words) else 0
            p.gb_shift |= (w << p.gb_bits)
            p.gb_bits += 32
            blk = None
            if p.gb_bits >= 66:
                blk = p.gb_shift & ((1 << 66) - 1)
                p.gb_shift >>= 66
                p.gb_bits -= 66
            if p.pending_block is not None:
                col = decode_block(p.pending_block)
                tag = tag_seq[got] if got < len(tag_seq) else None
                p.eb.write((col[0], col[1], tag))
                if tag is not None:
                    wr_frame_active = True
                elif wr_frame_active:
                    wr_frame_active = False
            p.pending_block = blk
            word_i += 1
            p.next_pcs += p.t_pcs
        elif t == p.next_xgmii:
            v, col, inserted, deleted, del_col = p.eb.read_step()
            if deleted:
                if got < len(expect) and del_col is not None:
                    if (del_col[0], del_col[1]) != expect[got]:
                        mism += 1
                if del_col is not None and del_col[2] is not None:
                    mid_del += 1          # 帧内数据列被删除 → 丢字节
                got += 1
            if inserted:
                ins += 1
                if wr_frame_active:
                    mid_ins += 1
            if v:
                if got < len(expect):
                    if (col[0], col[1]) != expect[got]:
                        mism += 1
                else:
                    mism += 1
                got += 1
            p.rx_step(v, col)
            if p.rx_valid:
                if p.cdc_w - p.cdc_r >= p.cdc_depth:
                    p.cdc_overflow += 1
                else:
                    p.cdc[p.cdc_w % p.cdc_depth] = (p.rx_keep_nz, p.rx_last, p.cur_fid)
                    p.cdc_w += 1
            p.next_xgmii += p.t_xgmii
        else:
            p.saxi_step()
            p.next_saxi += p.t_saxi

    dele = p.eb.n_del
    mid_del = p.eb.n_del_mid
    return {
        'ppm': ppm, 'pcs_clocks': cycles, 'eb_depth': depth,
        'eb_half': half, 'eb_ovf': ovf,
        'columns_written': p.eb.wr_count, 'columns_checked': got,
        'columns_expected': len(cols),
        'idle_inserted': p.eb.n_ins, 'idle_deleted': dele,
        'midframe_insert': mid_ins, 'midframe_delete': mid_del,
        'data_mismatch': mism,
        'overflow_events': p.eb.overflow, 'underflow_events': p.eb.underflow,
        'cdc_overflow': p.cdc_overflow,
        'level_hist': dict(sorted(p.eb.level_hist.items())),
    }


def gearbox_check(nblocks=20000):
    rnd = random.Random(1234)
    blocks = [rnd.getrandbits(66) for _ in range(nblocks)]
    stream = 0
    off = 0
    for b in blocks:
        stream |= b << off
        off += 66
    nwords = off // 32
    bits = 0
    shift = 0
    out = []
    for k in range(nwords):
        w = (stream >> (32 * k)) & 0xFFFFFFFF
        shift |= (w << bits)
        bits += 32
        if bits >= 66:
            out.append(shift & ((1 << 66) - 1))
            shift >>= 66
            bits -= 66
    mism = sum(1 for a, b in zip(blocks, out) if a != b)
    min_words = math.ceil(66 / 32)
    return {
        'blocks_in': len(blocks), 'blocks_out': len(out),
        'mismatch': mism,
        'all_blocks_intact': (mism == 0 and len(out) == len(blocks) - 0),
        'min_words_per_block': min_words,
        'min_pcs_clocks_per_block': min_words,
        'conclusion': ('字序/块序不变、无丢块；每块最少需 %d 个 32-bit 字（%d 个 pcs 拍 = '
                       '%.2f ns），1 拍对齐在 66 > 2×32 的位宽比下不可能'
                       % (min_words, min_words, min_words * T_PCS)),
    }


def print_table(out):
    print('| EB 配置 (depth/half/ovf) | 帧长 | 样本 | P50@xgmii | P99@xgmii | max@xgmii '
          '| P50@block | max@block | P50@line | max@line |')
    print('|---|---|---|---|---|---|---|---|---|---|')
    for cfg, per in out.items():
        for L, d in per.items():
            print(f"| {cfg} | {L} | {d['n']} | {d['xgmii']['p50']:.2f} | "
                  f"{d['xgmii']['p99']:.2f} | {d['xgmii']['max']:.2f} | "
                  f"{d['block']['p50']:.2f} | {d['block']['max']:.2f} | "
                  f"{d['line']['p50']:.2f} | {d['line']['max']:.2f} |")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--mode', default='latency',
                    choices=['latency', 'drift', 'gearbox', 'sweep'])
    ap.add_argument('--frames', type=int, default=200)
    ap.add_argument('--seeds', type=int, default=1)
    ap.add_argument('--ppm', type=float, default=0.0)
    ap.add_argument('--cycles', type=int, default=200000)
    ap.add_argument('--eb-depth', type=int, default=32)
    ap.add_argument('--eb-half', type=int, default=16)
    ap.add_argument('--eb-ovf', type=int, default=30)
    ap.add_argument('--settle', type=int, default=20)
    ap.add_argument('--del-mode', default='legacy',
                    choices=['legacy', 'skip'],
                    help='skip: 删除 IDLE 的同拍输出下一条并 +2 (本轮 RTL 修正)')
    ap.add_argument('--axis-reg', dest='axis_reg', action='store_true', default=True,
                    help='axis_if_rx 保留 1 拍输出寄存 (旧实现)')
    ap.add_argument('--no-axis-reg', dest='axis_reg', action='store_false',
                    help='axis_if_rx 取消输出寄存 (本轮: show-ahead 直驱)')
    ap.add_argument('--level-fix', action='store_true',
                    help='EB 水位回绕补偿改用 2^PT_W（修正 RTL 的 DEPTH+1）')
    ap.add_argument('--json', default='')
    a = ap.parse_args()

    if a.mode == 'gearbox':
        print(json.dumps(gearbox_check(), ensure_ascii=False, indent=1))
        return 0

    if a.mode == 'drift':
        r = run_drift(a.cycles, a.ppm, a.eb_depth, a.eb_half, a.eb_ovf,
                      settle=a.settle, level_fix=a.level_fix,
                      del_mode=a.del_mode)
        print(json.dumps(r, ensure_ascii=False, indent=1))
        if a.json:
            json.dump(r, open(a.json, 'w', encoding='utf-8'),
                      ensure_ascii=False, indent=1)
        return 0

    cfgs = [(a.eb_depth, a.eb_half, a.eb_ovf, a.settle)] if a.mode == 'latency' else \
           [(32, 16, 30, 20), (16, 8, 14, 8), (8, 4, 6, 4), (8, 4, 4, 4)]
    out = {}
    for (dep, half, ovf, st) in cfgs:
        key = f'{dep}/{half}/{ovf}/settle{st}/{a.del_mode}'
        for length in (64, 512, 1518):
            agg = {'xgmii': [], 'block': [], 'line': []}
            ebstat = None
            measured = 0
            for seed in range(a.seeds):
                r = run_latency([length] * a.frames, dep, half, ovf,
                                ppm=a.ppm, seed=seed, settle=st,
                                level_fix=a.level_fix, del_mode=a.del_mode,
                                axis_reg=a.axis_reg)
                for k in agg:
                    agg[k].extend(r['samples'][k])
                ebstat = r['eb']
                measured += r['frames_measured']
            out.setdefault(key, {})[length] = {
                'n': len(agg['xgmii']),
                'xgmii': {'p50': pct(agg['xgmii'], 50), 'p99': pct(agg['xgmii'], 99),
                          'max': max(agg['xgmii']) if agg['xgmii'] else float('nan')},
                'block': {'p50': pct(agg['block'], 50), 'p99': pct(agg['block'], 99),
                          'max': max(agg['block']) if agg['block'] else float('nan')},
                'line': {'p50': pct(agg['line'], 50), 'p99': pct(agg['line'], 99),
                         'max': max(agg['line']) if agg['line'] else float('nan')},
                'eb': ebstat, 'frames_measured': measured,
            }
    print_table(out)
    if a.json:
        json.dump(out, open(a.json, 'w', encoding='utf-8'),
                  ensure_ascii=False, indent=1)
    return 0


if __name__ == '__main__':
    sys.exit(main())

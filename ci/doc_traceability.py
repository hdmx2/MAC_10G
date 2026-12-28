"""文档可追溯性检查：RTM 需求 ID、DD 章节引用、TOE 声明与 RTL 实现一致性。"""

from __future__ import annotations

import re
import sys
from pathlib import Path
from typing import Dict, List

from common import (
    REPO_ROOT,
    CheckResult,
    git_tracked_files,
    line_number,
    read_text,
    run_main,
)

RTM_PATH = "docs/RTM_10G_MAC_2026-002.md"
PRD_PATH = "docs/PRD_10G_MAC_IP.md"
DD_PATH = "docs/Detailed_Design.md"

RTM_ID_ROW_RE = re.compile(r"^\|\s*\**\s*([A-Z]-\d{3}(?:\.\d+)?)\b", re.MULTILINE)
DD_HEADING_RE = re.compile(
    r"^#{1,6}\s+(?:附录\s*)?(\d+(?:\.\d+)*)(?=[.、\s]|$)", re.MULTILINE
)
DD_REF_RE = re.compile(
    r"(?:\bDD\b|Detailed_Design(?:\.md)?)\s*§\s*"
    r"(\d+(?:\.\d+)*)(?:\s*/\s*(\d+(?:\.\d+)*))?"
)
TOE_LINE_RE = re.compile(
    r"TOE|TCP\s*/\s*UDP|TCP/IP|TCP\s*协议栈|tcp_toe|tcp_udp_ip|l3_stack",
    re.IGNORECASE,
)
TOE_DOCS = ("docs/PRD_10G_MAC_IP.md", "docs/High_Level_Design.md")


def _iter_docs() -> List[str]:
    docs = []
    for path in sorted((REPO_ROOT / "docs").rglob("*.md")):
        docs.append(path.relative_to(REPO_ROOT).as_posix())
    return docs


def _rtl_toe_evidence() -> List[str]:
    """查找 rtl/ 中是否存在 TCP/UDP/IP 协议栈（TOE）实现痕迹。"""
    evidence: List[str] = []
    module_re = re.compile(r"\bmodule\s+(?:tcp|udp|l3|ip)[_A-Za-z0-9]*", re.IGNORECASE)
    token_re = re.compile(r"\btcp_toe\b|\btcp_udp_ip\b|\bl3_stack\b", re.IGNORECASE)
    for path in git_tracked_files():
        if not path.startswith("rtl/") or not path.endswith(".sv"):
            continue
        name = Path(path).name
        if re.search(r"(?:^|[_/])(?:tcp|udp|l3_stack|toe)", name, re.IGNORECASE):
            evidence.append(path)
            continue
        text = read_text(path)
        if module_re.search(text) or token_re.search(text):
            evidence.append(path)
    return evidence


def run() -> CheckResult:
    result = CheckResult(
        name="doc_traceability",
        title="文档可追溯性（RTM / DD 章节 / TOE 声明）",
    )

    # ---------- 1. RTM 需求 ID 是否存在于 PRD ----------
    rtm_text = read_text(RTM_PATH)
    prd_text = read_text(PRD_PATH)
    rtm_ids: Dict[str, int] = {}
    for match in RTM_ID_ROW_RE.finditer(rtm_text):
        rtm_ids.setdefault(match.group(1), line_number(rtm_text, match.start()))

    rtm_missing = []
    for rid, line in sorted(rtm_ids.items()):
        pattern = re.compile(
            r"(?<![A-Za-z0-9-])" + re.escape(rid) + r"(?![0-9.])"
        )
        if not pattern.search(prd_text):
            rtm_missing.append((rid, line))
            result.add(
                "rtm-id-missing-in-prd",
                f"{RTM_PATH}:{line}",
                f"RTM 需求 {rid} 在 PRD 中不存在（可能 ID 错位或需求未定义）",
            )

    # ---------- 2. 文档引用的 DD 章节是否存在 ----------
    dd_headings = {
        m.group(1) for m in DD_HEADING_RE.finditer(read_text(DD_PATH))
    }
    dd_refs_total = 0
    dd_missing = []
    for doc in _iter_docs():
        text = read_text(doc)
        for match in DD_REF_RE.finditer(text):
            refs = [g for g in match.groups() if g]
            for ref in refs:
                dd_refs_total += 1
                if ref not in dd_headings:
                    line = line_number(text, match.start())
                    dd_missing.append((doc, line, ref))
                    result.add(
                        "dd-section-missing",
                        f"{doc}:{line}",
                        f"引用 DD §{ref}，但 Detailed_Design.md 无该编号章节",
                    )

    # ---------- 3. TOE 声明与 rtl 实现是否一致 ----------
    rtl_evidence = _rtl_toe_evidence()
    toe_claims = []
    if not rtl_evidence:
        for doc in TOE_DOCS:
            text = read_text(doc)
            for index, line_text in enumerate(text.splitlines(), start=1):
                if TOE_LINE_RE.search(line_text):
                    claim = line_text.strip()
                    if len(claim) > 160:
                        claim = claim[:157] + "..."
                    toe_claims.append((doc, index, claim))
                    result.add(
                        "toe-claim-without-rtl",
                        f"{doc}:{index}",
                        "文档声明 TOE/TCP/UDP 协议栈能力，但 rtl/ 中无对应模块"
                        f"（现状仅 MAC 数据通路）：{claim}",
                    )

    result.stats = {
        "rtm_ids": len(rtm_ids),
        "rtm_ids_missing_in_prd": len(rtm_missing),
        "dd_headings": len(dd_headings),
        "dd_refs": dd_refs_total,
        "dd_refs_missing": len(dd_missing),
        "toe_claims": len(toe_claims),
        "rtl_toe_modules": len(rtl_evidence),
    }
    if rtl_evidence:
        result.notes.append(
            "rtl/ 中发现 TOE 相关实现痕迹，TOE 一致性检查按“存在即不判失败”处理："
            + ", ".join(rtl_evidence)
        )
    else:
        result.notes.append(
            "扫描 PRD/HLD 的 TOE/协议栈声明；rtl/ 无 TCP/UDP/IP 模块。"
            "User_Manual 与 Integration_Guide 未声明 TOE，故未纳入。"
        )
    result.notes.append(
        "DD 章节号存在重复编号（如上篇 §9/§10 与下篇 §9/§10），"
        "本检查只校验编号是否存在，不校验引用语义。"
    )
    result.metadata = {
        "rtm_missing": rtm_missing,
        "dd_missing": dd_missing,
        "toe_claims": toe_claims,
        "rtl_toe_evidence": rtl_evidence,
        "dd_headings": sorted(
            dd_headings, key=lambda s: [int(p) for p in s.split(".")]
        ),
    }
    return result


def main() -> int:
    return run_main(run)


if __name__ == "__main__":
    sys.exit(main())

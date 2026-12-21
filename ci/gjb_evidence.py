"""GJB 证据完备性检查（P0-06）。

独立于 `ci/run_all.py` 的静态门禁：本脚本只读，**不参与门禁判定与计数**，
也不修改 `ci/common.py`、`ci/run_all.py` 的任何判定逻辑。用途是把 GJB 438C
文档、评审记录、配置项清单、RTM 链接、签署栏占位与"人工待办"集中成可自动化的证据清单。

检查项（每项独立成败，任一失败都不影响 `ci/run_all.py`）：

1. `docs`    GJB 438C 必需文档是否存在、文档头是否含编号/版本/日期；
2. `review`  TR-2026-009 评审记录是否存在且关键字段、签署栏、复评条件齐全；
3. `cil`     配置项清单是否存在，基线提交/候选树能否在 Git 中追溯，tag 状态是否一致；
4. `rtm`     RTM 需求 ID、§8.1 衍生需求清单是否与实际缺口一致，链接是否可解析；
5. `sign`    签署栏占位与"需人工签批清单"（姓名/角色/日期/结论一律待人工）；
6. `issue`   Issue_Log 中"已闭但验证人为 `-`"的条目清单与人工关闭台账是否一致；
7. `mi`      Micro_Improvement_Log 索引与 MI-064/065/067 条目是否一致；
8. `pack`    P0-04 归档证据路径、`.gitignore` 白名单/黑名单是否按预期生效；
9. `link`    关键文档之间的交叉指针是否存在。

退出码：`0` 全部检查通过；`1` 存在待补证/待人工项；`2` 脚本自身异常。

用法（仓库根目录）：

    python3 ci/gjb_evidence.py
    python3 ci/gjb_evidence.py --json ci/gjb_evidence_report.json \
                               --markdown ci/gjb_evidence_report.md
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

import doc_traceability
from common import (
    REPO_ROOT,
    enable_utf8_stdout,
    git_check_ignored,
    read_text,
    run_git,
)

SCHEMA = "mac10g.gjb_evidence/1"

REVIEW_RECORD = "docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md"
CIL = "docs/Configuration_Item_List_2026-12-21.md"
TEST_REPORT = "docs/Test_Report_2026-12-21.md"
RTM = "docs/RTM_10G_MAC_2026-002.md"
PRD = "docs/PRD_10G_MAC_IP.md"
ISSUE_LOG = "docs/Issue_Log.md"
ISSUE_CLOSURE = "docs/Issue_Closure_Todo_2026-12-21.md"
MI_LOG = "docs/Micro_Improvement_Log.md"
REV_INDEX = "docs/REV-INDEX-10G-MAC.md"
GITIGNORE = ".gitignore"
EVIDENCE_README = "evidence/README.md"

PLACEHOLDERS = {"", "-", "—", "－", "待签", "待定", "tbd", "n/a", "na"}
# 已终结状态：Closed / Resolved / Deferred 均不应缺验证人与关闭日期
FINAL_STATES = {"Closed", "Resolved", "Deferred"}


@dataclass(frozen=True)
class DocSpec:
    code: str
    title: str
    path: str


# GJB 438C 交付文档与仓库内实际文档的对应关系（路径即证据位置）
GJB_DOCS: Tuple[DocSpec, ...] = (
    DocSpec("SRS", "软件需求规格说明", PRD),
    DocSpec("SDD", "软件设计说明（概要设计）", "docs/High_Level_Design.md"),
    DocSpec("SDDD", "软件详细设计说明", "docs/Detailed_Design.md"),
    DocSpec("RTM", "需求追溯矩阵", RTM),
    DocSpec("ICD", "接口设计文档（寄存器映射）", "docs/CSR_Register_Map.md"),
    DocSpec("IRS", "接口需求规格（集成指南）", "docs/Integration_Guide_10G_MAC_IP.md"),
    DocSpec("SUM", "软件用户手册", "docs/User_Manual_10G_MAC_IP.md"),
    DocSpec("SDP", "软件开发计划", "docs/Development_Plan.md"),
    DocSpec("STR", "软件测试报告", TEST_REPORT),
    DocSpec("REL", "可靠性（MTBF）分析报告", "docs/MTBF_Analysis_Report.md"),
    DocSpec("PWR", "功耗降额分析报告", "docs/Power_Derating_Spec.md"),
    DocSpec("THM", "热分析报告", "docs/Thermal_Margin_Analysis_MI050.md"),
    DocSpec("SEC", "安全性设计说明", "docs/Security_Design_Spec.md"),
    DocSpec("VDD", "软件版本说明", "docs/Version_Description.md"),
)

# 需要签署栏的受控文档（缺签署栏即 P0-06 的"签署栏为空"证据）
SIGNED_DOCS: Tuple[Tuple[str, str], ...] = (
    (PRD, "项目经理 R7 / 文档工程师 D11"),
    ("docs/High_Level_Design.md", "项目经理 R7 / 架构师 D1"),
    ("docs/Detailed_Design.md", "项目经理 R7 / 架构师 D1"),
    ("docs/User_Manual_10G_MAC_IP.md", "文档工程师 D11"),
    ("docs/Integration_Guide_10G_MAC_IP.md", "文档工程师 D11"),
    (RTM, "产品经理 D8 / QA-01"),
    (TEST_REPORT, "测试 D3 / QA-01"),
    (CIL, "配置管理员 / R7 / QA-01"),
    (REVIEW_RECORD, "评审组 / R7 / QA-01"),
    (REV_INDEX, "文档工程师 D11"),
    ("docs/GJB_438C_Conversion_Plan.md", "编制 / 审核 / 批准 / 标准化审查"),
)

# 交叉指针：源文档必须包含的目标字符串
POINTERS: Tuple[Tuple[str, str, str], ...] = (
    (REV_INDEX, "GJB_Review_TR-2026-009", "评审索引未登记 TR-2026-009 记录"),
    (CIL, "GJB_Review_TR-2026-009/Review_Record_2026-12-21.md", "配置项清单未指向 TR-2026-009 记录"),
    (TEST_REPORT, "Configuration_Item_List_2026-12-21.md", "测试报告未指向配置项清单"),
    (ISSUE_LOG, "Issue_Closure_Todo_2026-12-21.md", "Issue_Log 未指向人工关闭台账"),
    (REV_INDEX, "Issue_Closure_Todo_2026-12-21.md", "评审索引未登记人工关闭台账"),
    (REV_INDEX, "Test_Report_2026-12-21.md", "评审索引未登记本轮测试报告"),
)

ID_ROW_RE = re.compile(r"^\|\s*\**\s*([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-\d+)\s*\**\s*\|", re.MULTILINE)
LINK_RE = re.compile(r"\]\(\s*([^)\s]+)")
SHA_RE = re.compile(r"\b([0-9a-f]{40}|[0-9a-f]{7,12})\b")
HEADING_RE = re.compile(r"^(#{1,6})\s+(.*)$", re.MULTILINE)


def _lines(rel: str) -> List[str]:
    return read_text(rel).splitlines()


def _table_cells(line: str) -> List[str]:
    return [c.strip() for c in line.strip().strip("|").split("|")]


def _is_placeholder(value: str) -> bool:
    text = value.strip().strip("*").strip("`").strip()
    if text.lower() in PLACEHOLDERS:
        return True
    return bool(re.fullmatch(r"[_—\-.\s]*", text))


def _read_optional(rel: str) -> Optional[str]:
    path = REPO_ROOT / rel
    if not path.is_file():
        return None
    return read_text(rel)


def _git_object_exists(rev: str, kind: str) -> bool:
    if not re.fullmatch(r"[0-9a-f]{7,40}", rev):
        return False
    proc = run_git(["cat-file", "-e", f"{rev}^{{{kind}}}"], check=False)
    return proc.returncode == 0


@dataclass
class EvidenceCheck:
    key: str
    name: str
    findings: List[Dict[str, object]] = field(default_factory=list)
    stats: Dict[str, object] = field(default_factory=dict)
    notes: List[str] = field(default_factory=list)
    metadata: Dict[str, object] = field(default_factory=dict)

    def add(self, category: str, path: str, message: str, *,
            line: int = 0, severity: str = "major", owner: str = "待人工确认",
            action: str = "待补证") -> None:
        self.findings.append({
            "id": f"{self.key.upper()}-{len(self.findings) + 1:02d}",
            "category": category,
            "severity": severity,
            "location": f"{path}:{line}" if line else path,
            "path": path,
            "line": line,
            "message": message,
            "owner": owner,
            "action": action,
        })

    @property
    def ok(self) -> bool:
        return not self.findings


# ---------------------------------------------------------------- 1. 文档
def check_docs() -> EvidenceCheck:
    check = EvidenceCheck("doc", "GJB 438C 必需文档")
    missing = 0
    header_gaps = 0
    for spec in GJB_DOCS:
        text = _read_optional(spec.path)
        if text is None:
            missing += 1
            check.add(
                "doc-missing", spec.path,
                f"GJB 438C 必需文档缺失（{spec.code} {spec.title}）；需编制或出具不适用说明",
                severity="blocking", owner="文档工程师 D11",
            )
            continue
        head = "\n".join(text.splitlines()[:20])
        gaps = []
        if not re.search(r"文档编号|文件编号", head):
            gaps.append("文档编号")
        if not re.search(r"版本|V\d", head):
            gaps.append("版本")
        if not re.search(r"日期|20\d{2}-\d{2}-\d{2}", head):
            gaps.append("日期")
        if gaps:
            header_gaps += 1
            check.add(
                "doc-header-incomplete", spec.path,
                f"文档头（前 20 行）缺少 {'/'.join(gaps)}，不满足 GJB 438C 受控文档标识要求",
                line=1,
                severity="major" if "文档编号" in gaps else "minor",
                owner="文档工程师 D11",
            )
    check.stats = {
        "required": len(GJB_DOCS),
        "present": len(GJB_DOCS) - missing,
        "missing": missing,
        "header_incomplete": header_gaps,
    }
    check.notes.append("缺失项按事实登记，不由脚本代写文档；补齐后重跑本项即可消除。")
    return check


# ---------------------------------------------------------------- 2. 评审记录
def check_review_record() -> EvidenceCheck:
    check = EvidenceCheck("rev", "TR-2026-009 评审记录")
    text = _read_optional(REVIEW_RECORD)
    if text is None:
        check.add("review-record-missing", REVIEW_RECORD,
                  "TR-2026-009 评审记录不存在，评审闭环无证据",
                  severity="blocking", owner="文档工程师 D11")
        check.stats = {"record_present": 0}
        return check

    required = ("评审编号", "评审对象", "评审日期", "评审结论", "评审依据", "评审限制")
    absent = [key for key in required if key not in text]
    for key in absent:
        check.add("review-field-missing", REVIEW_RECORD,
                  f"评审记录缺少字段/章节：{key}", line=1, owner="文档工程师 D11")

    if re.search(r"^#{2,4}\s*[\d.、\s]*签署", text, re.MULTILINE) is None:
        check.add("review-signoff-missing", REVIEW_RECORD,
                  "评审记录缺少签署栏章节", line=1, severity="blocking", owner="项目经理 R7")

    if "复评前置条件" not in text:
        check.add("review-recheck-missing", REVIEW_RECORD,
                  "评审记录缺少复评前置条件，整改闭环无法判定", line=1, owner="QA-01")

    conclusion = "不通过" if "不通过" in text else ("通过" if "通过" in text else "未识别")
    if conclusion == "未识别":
        check.add("review-conclusion-missing", REVIEW_RECORD,
                  "评审记录未给出明确结论（通过/不通过）", line=1,
                  severity="blocking", owner="评审组")

    check.stats = {
        "record_present": 1,
        "fields_missing": len(absent),
        "conclusion": conclusion,
        "signed": "否（待签）" if "待签" in text else "需核查",
    }
    check.notes.append("评审记录只证明“评审已发生并经文档化”，不构成签署授权。")
    return check


# ---------------------------------------------------------------- 3. 配置项清单
def check_cil() -> EvidenceCheck:
    check = EvidenceCheck("cil", "配置项清单与基线可追溯性")
    text = _read_optional(CIL)
    if text is None:
        check.add("cil-missing", CIL, "配置项清单不存在，基线无配置项登记",
                  severity="blocking", owner="配置管理员")
        check.stats = {"cil_present": 0}
        return check

    fields: Dict[str, str] = {}
    for line in text.splitlines():
        if not line.startswith("|"):
            continue
        cells = _table_cells(line)
        if len(cells) < 2 or not cells[0]:
            continue
        if all(set(c) <= {"-", ":", " "} for c in cells):
            continue
        key = cells[0].strip("*").strip()
        if key:
            fields.setdefault(key, cells[1])

    for key in ("基线提交", "候选树", "基线 tag", "推送状态", "文档状态"):
        if key not in fields:
            check.add("cil-field-missing", CIL, f"配置项清单缺少字段：{key}",
                      line=1, owner="配置管理员")

    base_commit = next((m.group(1) for m in SHA_RE.finditer(fields.get("基线提交", ""))), "")
    tree = next((m.group(1) for m in SHA_RE.finditer(fields.get("候选树", ""))), "")
    patch_tree = next((m.group(1) for m in SHA_RE.finditer(fields.get("基线补丁树", ""))), "")

    commit_ok = _git_object_exists(base_commit, "commit") if base_commit else False
    tree_ok = _git_object_exists(tree, "tree") if tree else False
    patch_tree_ok = _git_object_exists(patch_tree, "tree") if patch_tree else False
    if base_commit and not commit_ok:
        check.add("cil-commit-untraceable", CIL,
                  f"基线提交 {base_commit} 在本仓库不可追溯（git cat-file 失败）",
                  line=1, severity="blocking", owner="配置管理员")
    if tree and not tree_ok:
        check.add("cil-tree-untraceable", CIL,
                  f"候选树 {tree} 在本仓库不可追溯（可能来自未入库的 18 补丁树），"
                  "须在归档前提供可达的提交或补丁校验值",
                  line=1, severity="blocking", owner="配置管理员")
    if patch_tree and not patch_tree_ok:
        check.add("cil-patch-tree-untraceable", CIL,
                  f"基线补丁树 {patch_tree} 在本仓库不可追溯，配置项标识失效",
                  line=1, severity="blocking", owner="配置管理员")

    tags = [t for t in run_git(["tag"], check=False).stdout.split() if t]
    tag_field = fields.get("基线 tag", "")
    if "未打" in tag_field and tags:
        check.add("cil-tag-mismatch", CIL,
                  f"清单声明未打 tag，但仓库存在 tag：{', '.join(tags)}",
                  line=1, owner="配置管理员")
    if "未打" not in tag_field and not tags:
        check.add("cil-tag-mismatch", CIL, "清单声明已建 tag，但仓库无任何 tag",
                  line=1, owner="配置管理员")

    if "待批准" in tag_field or "未打" in tag_field:
        check.notes.append("基线 tag 未创建属当前受控状态（需用户批准），不作为脚本失败原因。")

    check.stats = {
        "cil_present": 1,
        "base_commit": base_commit or "未登记",
        "base_commit_traceable": commit_ok,
        "candidate_tree": tree or "未登记",
        "candidate_tree_traceable": tree_ok,
        "patch_tree": patch_tree or "未登记",
        "patch_tree_traceable": patch_tree_ok,
        "tags": len(tags),
    }
    check.metadata = {"fields": fields}
    return check


# ---------------------------------------------------------------- 4. RTM
def _rtm_derived_ids(text: str) -> List[str]:
    """解析 RTM §8.1 衍生需求表的 ID 列表。"""
    section = re.search(r"^###\s*8\.1.*?$(.*?)(?=^###\s|\Z)", text, re.MULTILINE | re.DOTALL)
    if not section:
        return []
    ids: List[str] = []
    for line in section.group(1).splitlines():
        if line.startswith("|"):
            cells = _table_cells(line)
            if cells and re.fullmatch(r"[A-Z]-\d{3}", cells[0]):
                ids.append(cells[0])
    return ids


def check_rtm() -> EvidenceCheck:
    check = EvidenceCheck("rtm", "RTM 链接与衍生需求")
    text = _read_optional(RTM)
    if text is None:
        check.add("rtm-missing", RTM, "RTM 不存在，需求追溯链断裂",
                  severity="blocking", owner="需求管理员")
        check.stats = {"rtm_present": 0}
        return check

    trace = doc_traceability.run()
    missing_ids = [rid for rid, _ in trace.metadata.get("rtm_missing", [])]
    derived = _rtm_derived_ids(text)
    if set(missing_ids) != set(derived):
        only_missing = sorted(set(missing_ids) - set(derived))
        only_listed = sorted(set(derived) - set(missing_ids))
        check.add("rtm-derived-list-mismatch", RTM,
                  f"§8.1 衍生需求清单与实际缺口不一致：未登记 {only_missing}；多余 {only_listed}",
                  owner="需求管理员")

    windows_links = 0
    broken = 0
    for index, line in enumerate(text.splitlines(), start=1):
        for match in LINK_RE.finditer(line):
            target = match.group(1)
            if target.startswith(("http://", "https://", "#")):
                continue
            if re.match(r"(?i)^(file:///)?[a-z]:", target):
                windows_links += 1
                continue
            if not (REPO_ROOT / "docs" / target).resolve().exists():
                broken += 1
                check.add("rtm-link-broken", RTM,
                          f"RTM 链接目标不存在：{target}", line=index,
                          owner="文档工程师 D11")
    if windows_links:
        check.add("rtm-link-windows-absolute", RTM,
                  f"RTM 含 {windows_links} 处 Windows 绝对路径链接，跨机不可解析（存量整改项）",
                  owner="文档工程师 D11", action="待整改（本轮未改）")

    check.stats = {
        "rtm_present": 1,
        "requirement_ids": trace.stats.get("rtm_ids", 0),
        "ids_missing_in_prd": len(missing_ids),
        "derived_ids_listed": len(derived),
        "windows_links": windows_links,
        "broken_relative_links": broken,
    }
    check.notes.append(
        "RTM 缺少 PRD 定义的 15 个 ID 属 P1-11 已知缺口；本项只校验“缺口清单与 §8.1 登记一致”，"
        "不以删除追溯行消除 finding。"
    )
    return check


# ---------------------------------------------------------------- 5. 签署栏
def _signature_rows(text: str) -> List[Tuple[str, Dict[str, str]]]:
    """返回 [(章节标题, 行字典)]；只解析含“签署”标题下的表格。"""
    rows: List[Tuple[str, Dict[str, str]]] = []
    headings = list(HEADING_RE.finditer(text))
    for position, heading in enumerate(headings):
        if "签署" not in heading.group(2):
            continue
        start = heading.end()
        end = headings[position + 1].start() if position + 1 < len(headings) else len(text)
        block = text[start:end]
        header: List[str] = []
        for line in block.splitlines():
            if not line.startswith("|"):
                header = [] if not line.strip() else header
                continue
            cells = _table_cells(line)
            if all(set(c) <= {"-", ":", " "} for c in cells):
                continue
            if not header:
                header = cells
                continue
            record = {header[i] if i < len(header) else f"col{i}": cells[i]
                      for i in range(len(cells))}
            rows.append((heading.group(2).strip(), record))
    return rows


def check_signatures() -> EvidenceCheck:
    check = EvidenceCheck("sig", "签署栏占位与人工签批清单")
    entries: List[Dict[str, str]] = []
    missing_blocks = 0

    for path, owner in SIGNED_DOCS:
        text = _read_optional(path)
        if text is None:
            continue
        rows = _signature_rows(text)
        if not rows:
            missing_blocks += 1
            check.add("signature-block-missing", path,
                      "缺少签署栏（GJB 438C 受控文档要求编制/审核/批准签署）",
                      line=1, severity="blocking", owner=owner)
            continue
        for section, record in rows:
            role = next((v for k, v in record.items() if "角色" in k), "")
            name = next((v for k, v in record.items() if "姓名" in k), "")
            date = next((v for k, v in record.items() if "日期" in k), "")
            opinion = next((v for k, v in record.items() if "意见" in k or "结论" in k), "")
            if not role:
                continue
            name_pending = _is_placeholder(name)
            date_pending = _is_placeholder(date)
            if name_pending and date_pending:
                status = "待签"
            elif name_pending:
                status = "待签（已填日期/无实名，需核验授权）"
            elif date_pending:
                status = "已填姓名/未填日期（待核验）"
            else:
                status = "已填（需核验授权）"
                check.add("signature-unverified-fill", path,
                          f"签署栏“{role}”已填“{name}”/“{date}”，需人工核验签署授权",
                          severity="minor", owner=owner)
            entries.append({
                "document": path,
                "section": section,
                "role": role,
                "name": "待人工填写" if name_pending else name,
                "date": "待人工填写" if date_pending else date,
                "conclusion": opinion or "待人工签署",
                "status": status,
            })

    pending = sum(1 for e in entries if e["status"].startswith("待签"))
    check.stats = {
        "signed_docs": len(SIGNED_DOCS),
        "signature_rows": len(entries),
        "pending_rows": pending,
        "docs_without_block": missing_blocks,
    }
    check.metadata = {"signoff": entries}
    check.notes.append(
        "脚本只读取占位状态，不填写任何姓名、签名或日期；“需人工签批清单”见报告同名章节。"
    )
    return check


# ---------------------------------------------------------------- 6. Issue 关闭
def _issue_rows(text: str) -> List[Dict[str, object]]:
    rows: List[Dict[str, object]] = []
    statuses = {"Open", "In Progress", "Resolved", "Closed", "Deferred", "Won't Fix"}
    for index, line in enumerate(text.splitlines(), start=1):
        match = ID_ROW_RE.match(line)
        if not match:
            continue
        cells = [c.strip().strip("*").strip() for c in _table_cells(line)]
        status = next((c for c in cells if c in statuses), "")
        rows.append({
            "id": match.group(1),
            "line": index,
            "status": status,
            "verifier": cells[-1] if cells else "",
            "owner": cells[10] if len(cells) > 10 else "",
        })
    return rows


def check_issues() -> EvidenceCheck:
    check = EvidenceCheck("iss", "Issue_Log 假关闭核查")
    text = _read_optional(ISSUE_LOG)
    if text is None:
        check.add("issue-log-missing", ISSUE_LOG, "Issue_Log 不存在",
                  severity="blocking", owner="QA-01")
        return check

    rows = _issue_rows(text)
    closed_unverified = [r for r in rows
                         if r["status"] in FINAL_STATES and _is_placeholder(str(r["verifier"]))]
    open_unverified = [r for r in rows
                       if r["status"] not in FINAL_STATES and _is_placeholder(str(r["verifier"]))]

    for row in closed_unverified:
        check.add("issue-closed-without-verifier", ISSUE_LOG,
                  f"{row['id']} 状态为 {row['status']}，但验证人为 `{row['verifier']}`、无关闭日期；"
                  "应标“待人工验证关闭”，不得视为已闭环",
                  line=int(row["line"]), severity="major", owner="QA-01",
                  action="待人工验证关闭")

    closure_text = _read_optional(ISSUE_CLOSURE)
    listed: List[str] = []
    if closure_text is None:
        check.add("issue-closure-list-missing", ISSUE_CLOSURE,
                  "已闭未验证条目的人工关闭台账不存在", severity="major", owner="QA-01")
    else:
        listed = [m.group(1) for m in ID_ROW_RE.finditer(closure_text)
                  if "待人工验证关闭" in closure_text[m.start():closure_text.find("\n", m.start())]]
        expected = {str(r["id"]) for r in closed_unverified}
        if set(listed) != expected:
            check.add("issue-closure-list-drift", ISSUE_CLOSURE,
                      "人工关闭台账与 Issue_Log 不一致："
                      f"缺 {sorted(expected - set(listed))}；多 {sorted(set(listed) - expected)}",
                      owner="QA-01")
        if re.search(r"关闭日期", closure_text) is None:
            check.add("issue-closure-date-missing", ISSUE_CLOSURE,
                      "人工关闭台账缺少关闭日期栏", severity="minor", owner="QA-01")

    if "关闭日期" not in text:
        check.add("issue-close-date-column-missing", ISSUE_LOG,
                  "Issue_Log 主表无“关闭日期”列，闭环时间无法追溯（结构性缺口）",
                  severity="minor", owner="QA-01", action="待人工确认口径")

    check.stats = {
        "issue_rows": len(rows),
        "final_state": sum(1 for r in rows if r["status"] in FINAL_STATES),
        "closed_without_verifier": len(closed_unverified),
        "open_without_verifier": len(open_unverified),
        "closure_list_rows": len(listed),
    }
    check.metadata = {
        "closed_without_verifier": [
            {"id": r["id"], "line": r["line"], "status": r["status"],
             "owner": r["owner"], "verifier": r["verifier"]}
            for r in closed_unverified
        ],
        "open_without_verifier": [r["id"] for r in open_unverified],
    }
    check.notes.append(
        "清单中的验证人/关闭日期一律保持待人工，不由脚本推断；Open 条目不属假关闭，仅提示缺验证人。"
    )
    return check


# ---------------------------------------------------------------- 7. MI 台账
def check_mi() -> EvidenceCheck:
    check = EvidenceCheck("mi", "MI 台账索引一致性")
    text = _read_optional(MI_LOG)
    if text is None:
        check.add("mi-log-missing", MI_LOG, "微改进台账不存在",
                  severity="blocking", owner="文档工程师 D11")
        return check

    index_region = text.split("## MI-001", 1)[0]
    for mi in ("MI-064", "MI-065", "MI-067"):
        if mi not in index_region:
            check.add("mi-index-missing", MI_LOG,
                      f"索引目录缺少 {mi}（条目已补登但索引未同步）",
                      line=1, severity="minor", owner="文档工程师 D11")
        if re.search(rf"^###\s*{mi}\b", text, re.MULTILINE) is None:
            check.add("mi-entry-missing", MI_LOG,
                      f"正文缺少 {mi} 条目", line=1, severity="major",
                      owner="文档工程师 D11")

    if "MI-066" not in text:
        check.add("mi-066-undocumented", MI_LOG,
                  "台账未说明 MI-066 是否存在（编号断裂无说明）",
                  severity="minor", owner="文档工程师 D11")

    verified_claims = len(re.findall(r"验证状态[^\n]*PASS", text))
    check.stats = {
        "indexed": sum(1 for mi in ("MI-064", "MI-065", "MI-067") if mi in index_region),
        "entries": sum(1 for mi in ("MI-064", "MI-065", "MI-067")
                       if re.search(rf"^###\s*{mi}\b", text, re.MULTILINE)),
        "pass_claims_in_verification_field": verified_claims,
    }
    return check


# ---------------------------------------------------------------- 8. 证据打包
EVIDENCE_ALLOWED = (
    "evidence/2026-12-21-fullcase-01/fullcase_results_20261221-1200.csv",
    "evidence/2026-12-21-fullcase-01/logs/FC-001_tx_engine.log",
    "evidence/2026-12-21-fullcase-01/SUMMARY.md",
    "evidence/2026-12-21-fullcase-01/reports/timing_summary.rpt",
)
EVIDENCE_FORBIDDEN = (
    "evidence/2026-12-21-fullcase-01/mac_10g_top.bit",
    "evidence/2026-12-21-fullcase-01/design.xsa",
    "evidence/2026-12-21-fullcase-01/impl.dcp",
    "evidence/2026-12-21-fullcase-01/tb.wdb",
)


def check_evidence_packing() -> EvidenceCheck:
    check = EvidenceCheck("pack", "P0-04 归档证据与 .gitignore")
    if not (REPO_ROOT / GITIGNORE).is_file():
        check.add("gitignore-missing", GITIGNORE, "仓库缺少 .gitignore",
                  severity="blocking", owner="CI 维护")
        return check

    ignored = git_check_ignored(list(EVIDENCE_ALLOWED) + list(EVIDENCE_FORBIDDEN))
    wrongly_ignored = [p for p in EVIDENCE_ALLOWED if p in ignored]
    wrongly_allowed = [p for p in EVIDENCE_FORBIDDEN if p not in ignored]
    for path in wrongly_ignored:
        check.add("evidence-allowed-path-ignored", path,
                  "归档证据白名单未生效：该 CSV/日志/报告仍被 .gitignore 排除",
                  owner="CI 维护")
    for path in wrongly_allowed:
        check.add("evidence-forbidden-path-allowed", path,
                  "二进制/构建产物未被排除：bit/xsa/dcp/wdb 不得进入证据目录",
                  owner="CI 维护")

    fullcase = "sim/fullcase_results/fullcase_results_20261221-1200.csv"
    if fullcase not in git_check_ignored([fullcase]):
        check.add("fullcase-results-not-ignored", "sim/fullcase_results/",
                  "sim/fullcase_results/ 未按 MI-064 约定忽略（回归临时产物不应入库）",
                  owner="CI 维护")

    if _read_optional(EVIDENCE_README) is None:
        check.add("evidence-readme-missing", EVIDENCE_README,
                  "证据目录缺少采集规范（命名/允许类型/采集命令）",
                  severity="minor", owner="QA-01")

    check.stats = {
        "allowed_probes": len(EVIDENCE_ALLOWED),
        "allowed_wrongly_ignored": len(wrongly_ignored),
        "forbidden_probes": len(EVIDENCE_FORBIDDEN),
        "forbidden_wrongly_allowed": len(wrongly_allowed),
        "fullcase_results_ignored": fullcase in git_check_ignored([fullcase]),
    }
    check.notes.append(
        "本项只验证忽略规则的可执行效果，不产生任何证据文件；本轮证据采集为 NOT RUN。"
    )
    check.notes.append(
        "注意：证据目录内被跟踪的 *.log 仍会被 `repo_hygiene` 计入构建产物 finding；"
        "首次归档前需由 CI/QA 在 P0-05 中决定 allowlist，本脚本不改门禁规则。"
    )
    return check


# ---------------------------------------------------------------- 9. 交叉指针
def check_pointers() -> EvidenceCheck:
    check = EvidenceCheck("link", "文档交叉指针")
    for source, needle, message in POINTERS:
        text = _read_optional(source)
        if text is None:
            check.add("pointer-source-missing", source, "指针源文档不存在",
                      severity="blocking", owner="文档工程师 D11")
            continue
        if needle not in text:
            check.add("pointer-missing", source, message,
                      owner="文档工程师 D11")
    check.stats = {
        "pointers": len(POINTERS),
        "satisfied": len(POINTERS) - len(check.findings),
    }
    return check


CHECKS = (
    check_docs,
    check_review_record,
    check_cil,
    check_rtm,
    check_signatures,
    check_issues,
    check_mi,
    check_evidence_packing,
    check_pointers,
)


# ---------------------------------------------------------------- 报告
def _repo_state() -> Dict[str, str]:
    def git(*args: str) -> str:
        return run_git(list(args), check=False).stdout.strip()

    return {
        "branch": git("rev-parse", "--abbrev-ref", "HEAD"),
        "commit": git("rev-parse", "HEAD"),
        "tree": git("rev-parse", "HEAD^{tree}"),
        "describe": git("describe", "--tags", "--always") or "no-tag",
    }


def build_report(results: Sequence[EvidenceCheck]) -> Dict[str, object]:
    findings = [f for r in results for f in r.findings]
    signoff = next((r.metadata.get("signoff", []) for r in results if r.key == "sig"), [])
    closures = next((r.metadata.get("closed_without_verifier", [])
                     for r in results if r.key == "iss"), [])
    severity_count: Dict[str, int] = {}
    for finding in findings:
        key = str(finding["severity"])
        severity_count[key] = severity_count.get(key, 0) + 1
    return {
        "schema": SCHEMA,
        "generated_at": dt.datetime.now().astimezone().isoformat(timespec="seconds"),
        "repo": _repo_state(),
        "summary": {
            "checks": len(results),
            "failed_checks": sum(1 for r in results if not r.ok),
            "findings": len(findings),
            "severity": severity_count,
            "pending_signoffs": sum(1 for s in signoff if s["status"].startswith("待签")),
            "pending_issue_closures": len(closures),
            "verdict": "PASS" if not findings else "FAIL",
        },
        "checks": [
            {
                "key": r.key,
                "name": r.name,
                "status": "PASS" if r.ok else "FAIL",
                "stats": r.stats,
                "notes": r.notes,
                "findings": r.findings,
            }
            for r in results
        ],
        "human_signoff": signoff,
        "pending_issue_closures": closures,
    }


def _md_cell(value: object, limit: int = 180) -> str:
    text = str(value).replace("|", "\\|").replace("\n", " ")
    return text if len(text) <= limit else text[: limit - 3] + "..."


def render_markdown(report: Dict[str, object]) -> str:
    summary = report["summary"]
    repo = report["repo"]
    lines: List[str] = [
        "# MAC_10G GJB 证据完备性报告（P0-06）",
        "",
        f"> 生成时间: {report['generated_at']}  ",
        f"> 仓库状态: `{repo['branch']}` @ `{str(repo['commit'])[:12]}` / tree `{str(repo['tree'])[:12]}`  ",
        "> 生成命令: `python3 ci/gjb_evidence.py --markdown ci/gjb_evidence_report.md`  ",
        "> 判定: "
        + ("**PASS（无待补证据项）**" if summary["verdict"] == "PASS"
           else f"**FAIL — {summary['findings']} 项待补证/待人工**"),
        "",
        "本报告是**证据清单**，不是评审结论，也不代表门禁通过：动态仿真与综合在本轮均为 NOT RUN。",
        "脚本不参与 `ci/run_all.py` 的判定与计数，签署栏一律保持“待签”。",
        "",
        "## 1. 总览",
        "",
        "| 检查项 | 结果 | 发现 | 关键统计 |",
        "|---|---|---|---|",
    ]
    for check in report["checks"]:
        stats = ", ".join(f"{k}={v}" for k, v in check["stats"].items())
        lines.append(
            f"| `{check['key']}` {check['name']} | {check['status']} | "
            f"{len(check['findings'])} | {_md_cell(stats, 200)} |"
        )
    lines += [
        "",
        f"合计 **{summary['findings']}** 项；严重度分布："
        + ", ".join(f"{k}={v}" for k, v in sorted(summary["severity"].items())),
        "",
    ]

    for index, check in enumerate(report["checks"], start=2):
        lines += [f"## {index}. {check['name']}", ""]
        if check["stats"]:
            lines += ["| 统计项 | 值 |", "|---|---|"]
            for key, value in check["stats"].items():
                lines.append(f"| {key} | {_md_cell(value, 240)} |")
            lines.append("")
        if check["findings"]:
            lines += ["| ID | 类别 | 位置 | 严重度 | 说明 | 责任/状态 |", "|---|---|---|---|---|---|"]
            for finding in check["findings"]:
                lines.append(
                    f"| {finding['id']} | `{finding['category']}` | "
                    f"`{_md_cell(finding['location'], 90)}` | {finding['severity']} | "
                    f"{_md_cell(finding['message'], 260)} | "
                    f"{finding['owner']} / {finding['action']} |"
                )
        else:
            lines.append("无发现。")
        for note in check["notes"]:
            lines.append(f"- 注：{note}")
        lines.append("")

    lines += [
        f"## {len(report['checks']) + 2}. 需人工签批清单（姓名/角色/日期/结论）",
        "",
        "> 下表由脚本从各文档签署栏读取占位状态生成；姓名、签名、日期、结论均须由相应角色本人填写，",
        "> 脚本与质量工程师**不代签、不推定**。未取得授权前，一律视为未签署。",
        "",
        "| 文档 | 签署栏 | 角色 | 姓名 | 日期 | 结论 | 当前状态 |",
        "|---|---|---|---|---|---|---|",
    ]
    for entry in report["human_signoff"]:
        lines.append(
            f"| `{entry['document']}` | {_md_cell(entry['section'], 40)} | "
            f"{_md_cell(entry['role'], 60)} | {entry['name']} | {entry['date']} | "
            f"{_md_cell(entry['conclusion'], 40)} | {entry['status']} |"
        )
    lines.append("")

    lines += [
        f"## {len(report['checks']) + 3}. 待人工验证关闭的 Issue（不编造姓名/日期）",
        "",
        f"共 **{len(report['pending_issue_closures'])}** 条：状态为 Closed/Resolved 但验证人为 `-`，"
        "且 Issue_Log 无关闭日期列。",
        "处置口径：保持原状态不变，由质量角色逐条补验证人与关闭证据后签署关闭；"
        "详见 [Issue_Closure_Todo_2026-12-21.md](../docs/Issue_Closure_Todo_2026-12-21.md)。",
        "",
        "| Issue | Issue_Log 行 | 原状态 | 责任人 | 验证人 | 关闭日期 | 处置 |",
        "|---|---|---|---|---|---|---|",
    ]
    for item in report["pending_issue_closures"]:
        lines.append(
            f"| {item['id']} | {item['line']} | {item['status']} | "
            f"{_md_cell(item['owner'], 40)} | 待人工验证 | 待人工填写 | 待人工验证关闭 |"
        )
    lines += [
        "",
        "## 复跑方式",
        "",
        "```bash",
        "python3 ci/gjb_evidence.py                       # 终端摘要",
        "python3 ci/gjb_evidence.py --json out.json       # 结构化 JSON",
        "python3 ci/gjb_evidence.py --markdown out.md     # Markdown 报告",
        "```",
        "",
        "> 本脚本不改变 `ci/run_all.py` 的判定与计数；补齐证据后重跑即可消除对应 finding。",
        "",
    ]
    return "\n".join(lines)


def main() -> int:
    enable_utf8_stdout()
    parser = argparse.ArgumentParser(description="MAC_10G GJB 证据完备性检查（P0-06）")
    parser.add_argument("--json", help="结构化 JSON 报告输出路径")
    parser.add_argument("--markdown", help="Markdown 报告输出路径")
    parser.add_argument("--quiet", action="store_true", help="只输出汇总")
    args = parser.parse_args()

    try:
        results = [check() for check in CHECKS]
    except Exception as exc:  # noqa: BLE001 - 脚本异常必须与“检查失败”区分
        import traceback

        traceback.print_exc()
        print(f"ERROR: 证据检查脚本异常: {exc}")
        return 2

    report = build_report(results)
    if not args.quiet:
        print("=== GJB 证据完备性检查（P0-06，独立于 ci/run_all.py 门禁）===")
        for check in report["checks"]:
            print(f"[{check['status']}] {check['key']:<5} {check['name']}: "
                  f"{len(check['findings'])} finding(s)")
            for finding in check["findings"]:
                print(f"  - {finding['id']} {finding['location']}: {finding['message']}")
        summary = report["summary"]
        print("=== 汇总 ===")
        print(f"  检查项: {summary['checks']}，失败: {summary['failed_checks']}，"
              f"发现: {summary['findings']}")
        print(f"  待人工签批: {summary['pending_signoffs']}，"
              f"待人工验证关闭: {summary['pending_issue_closures']}")

    if args.json:
        target = Path(args.json)
        if not target.is_absolute():
            target = REPO_ROOT / target
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n",
                          encoding="utf-8")
        print(f"JSON 报告已写入: {target}")
    if args.markdown:
        target = Path(args.markdown)
        if not target.is_absolute():
            target = REPO_ROOT / target
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(render_markdown(report) + "\n", encoding="utf-8")
        print(f"Markdown 报告已写入: {target}")

    return 0 if report["summary"]["verdict"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())

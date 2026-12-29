"""仓库卫生检查：被跟踪的构建产物、Windows 硬编码路径、.gitignore 覆盖缺口。"""

from __future__ import annotations

import re
import sys
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from common import (
    REPO_ROOT,
    CheckResult,
    git_check_ignored,
    git_tracked_files,
    git_untracked_files,
    is_probably_binary,
    is_text_candidate,
    line_number,
    read_text,
    run_main,
)

# 构建产物识别规则：规则名 -> 正则（匹配仓库相对路径）
ARTIFACT_RULES: Sequence[Tuple[str, re.Pattern]] = (
    ("xsim-waveform", re.compile(r"\.(?:wdb|wdf)$", re.I)),
    ("vivado-journal", re.compile(r"\.jou$", re.I)),
    ("vivado-log", re.compile(r"\.(?:log|pb|str)$", re.I)),
    ("vivado-report", re.compile(r"\.(?:rpt|rpx)$", re.I)),
    ("vivado-checkpoint", re.compile(r"\.(?:dcp|sdb)$", re.I)),
    ("vivado-project", re.compile(r"(?:^|/)(?:xsim\.dir|\.Xil)(?:/|$)", re.I)),
    ("vivado-project", re.compile(
        r"(?:^|/)[^/]*\.(?:cache|hw|gen|ip_user_files|runs)(?:/|$)", re.I
    )),
    ("vivado-project", re.compile(r"\.(?:xpr|xpr\.bak)$", re.I)),
    ("sim-text-output", re.compile(r"(?:^|/)(?:sim|synth)[^/]*/.*\.txt$", re.I)),
    ("root-text-output", re.compile(r"^[^/]+\.txt$", re.I)),
    ("temp-source", re.compile(r"(?:^|/)temp_[^/]*\.(?:sv|svh|v)$", re.I)),
    ("backup", re.compile(r"(?:\.bak$|\.backup\.|~$)", re.I)),
)

# .gitignore 中显式保留的日志（N-06），属于有意跟踪，不计入失败
ALLOWED_EXCEPTIONS: Sequence[re.Pattern] = (
    re.compile(r"^sim/logs/[^/]+\.log$", re.I),
)

HARDCODED_PATH_RE = re.compile(r"C:[\\/]work[\\/]MAC_10G", re.I)

SCRIPT_SUFFIXES = {
    ".bat", ".cmd", ".do", ".mk", ".ps1", ".py", ".sh", ".sv", ".svh", ".tcl",
    ".v", ".xdc", ".yaml", ".yml",
}
DOC_SUFFIXES = {".md", ".txt", ".html"}


def classify_artifact(path: str) -> Optional[str]:
    if any(p.match(path) for p in ALLOWED_EXCEPTIONS):
        return None
    for rule, pattern in ARTIFACT_RULES:
        if pattern.search(path):
            return rule
    return None


def _hardcoded_category(path: str) -> str:
    suffix = Path(path).suffix.lower()
    if Path(path).name in {"Makefile", "makefile"} or suffix in SCRIPT_SUFFIXES:
        return "hardcoded-path-script"
    if suffix in DOC_SUFFIXES:
        return "hardcoded-path-doc"
    return "hardcoded-path-other"


def run() -> CheckResult:
    result = CheckResult(
        name="repo_hygiene",
        title="仓库卫生（构建产物 / 硬编码路径 / .gitignore 覆盖）",
    )
    tracked = git_tracked_files()

    # ---------- 1. 被跟踪的构建产物 ----------
    artifacts: Dict[str, str] = {}
    exceptions: List[str] = []
    for path in tracked:
        rule = classify_artifact(path)
        if rule:
            artifacts[path] = rule
        elif any(p.match(path) for p in ALLOWED_EXCEPTIONS):
            exceptions.append(path)

    ignored = git_check_ignored(list(artifacts))
    unignored = [p for p in artifacts if p not in ignored]
    covered_but_tracked = [p for p in artifacts if p in ignored]

    for path in sorted(unignored):
        result.add(
            "artifact-tracked-unignored",
            path,
            f"构建产物被 Git 跟踪且 .gitignore 未覆盖（类别: {artifacts[path]}）；"
            "应补充忽略规则并 git rm --cached",
        )
    for path in sorted(covered_but_tracked):
        result.add(
            "artifact-tracked-ignored",
            path,
            f"构建产物已被 .gitignore 覆盖但仍在 Git 索引中（类别: {artifacts[path]}）；"
            "应执行 git rm --cached 停止跟踪",
        )

    # ---------- 2. Windows 硬编码路径 ----------
    hardcoded: Dict[str, List[Tuple[str, int, int]]] = {
        "hardcoded-path-script": [],
        "hardcoded-path-doc": [],
        "hardcoded-path-other": [],
    }
    for path in tracked:
        if path in artifacts or path.startswith(("ci/", ".github/")):
            continue
        if not is_text_candidate(path):
            continue
        full = REPO_ROOT / path
        if not full.is_file() or is_probably_binary(full):
            continue
        text = read_text(path)
        matches = list(HARDCODED_PATH_RE.finditer(text))
        if not matches:
            continue
        category = _hardcoded_category(path)
        line = line_number(text, matches[0].start())
        hardcoded[category].append((path, len(matches), line))

    for category in sorted(hardcoded):
        for path, count, line in sorted(hardcoded[category]):
            result.add(
                category,
                f"{path}:{line}",
                f"硬编码 Windows 路径 C:\\work\\MAC_10G（共 {count} 处），"
                "CI/自托管 runner 下会失效",
            )

    # ---------- 3. .gitignore 覆盖缺口 ----------
    if not (REPO_ROOT / ".gitignore").is_file():
        result.add("gitignore-missing", ".gitignore", "仓库缺少 .gitignore")

    untracked_artifacts: List[Tuple[str, str]] = []
    for path in git_untracked_files():
        rule = classify_artifact(path)
        if rule:
            untracked_artifacts.append((path, rule))
    for path, rule in sorted(untracked_artifacts):
        result.add(
            "artifact-untracked-unignored",
            path,
            f"工作区存在未跟踪且未被忽略的构建产物（类别: {rule}），"
            "存在误提交风险",
        )

    # ---------- 统计 ----------
    by_rule: Dict[str, int] = {}
    for rule in artifacts.values():
        by_rule[rule] = by_rule.get(rule, 0) + 1

    result.stats = {
        "tracked_files": len(tracked),
        "build_artifacts_tracked": len(artifacts),
        "artifacts_not_ignored": len(unignored),
        "artifacts_ignored_but_tracked": len(covered_but_tracked),
        "allowed_log_exceptions": len(exceptions),
        "hardcoded_script_files": len(hardcoded["hardcoded-path-script"]),
        "hardcoded_doc_files": len(hardcoded["hardcoded-path-doc"]),
        "hardcoded_other_files": len(hardcoded["hardcoded-path-other"]),
        "untracked_artifacts": len(untracked_artifacts),
    }
    result.notes.append(
        "sim/logs/*.log 为 .gitignore 显式保留（N-06），不计入构建产物失败。"
    )
    result.metadata = {
        "artifact_total": len(artifacts),
        "artifact_by_rule": by_rule,
        "artifact_unignored": sorted(unignored),
        "artifact_ignored_but_tracked": sorted(covered_but_tracked),
        "hardcoded": {k: sorted(v) for k, v in hardcoded.items()},
        "untracked": sorted(untracked_artifacts),
        "exceptions": sorted(exceptions),
    }
    return result


def main() -> int:
    return run_main(run)


if __name__ == "__main__":
    sys.exit(main())

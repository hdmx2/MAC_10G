"""MAC_10G CI 公共工具。

只依赖 Python 3 标准库；所有路径均相对仓库根目录。
"""

from __future__ import annotations

import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Set

REPO_ROOT = Path(__file__).resolve().parent.parent

# 参与文本扫描的源码/脚本/文档后缀（不含构建产物，产物由 repo_hygiene 单独处理）
TEXT_SUFFIXES = {
    ".bat", ".cfg", ".cmd", ".csv", ".do", ".html", ".ini", ".json", ".md",
    ".mk", ".ps1", ".py", ".sh", ".sv", ".svh", ".tcl", ".txt", ".v", ".xdc",
    ".xml", ".yaml", ".yml",
}
TEXT_FILENAMES = {"makefile", "Makefile", ".gitignore"}


def enable_utf8_stdout() -> None:
    """避免 Windows 本地运行时中文输出触发编码异常。"""
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")


def run_git(args: Sequence[str], input_text: Optional[str] = None,
            check: bool = True) -> subprocess.CompletedProcess:
    proc = subprocess.run(
        ["git", "-C", str(REPO_ROOT), *args],
        input=input_text,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if check and proc.returncode != 0:
        raise RuntimeError(
            f"git {' '.join(args)} 失败（exit={proc.returncode}）: {proc.stderr.strip()}"
        )
    return proc


def git_tracked_files() -> List[str]:
    out = run_git(["ls-files", "-z"]).stdout
    return [p for p in out.split("\0") if p]


def git_untracked_files() -> List[str]:
    out = run_git(["ls-files", "--others", "--exclude-standard", "-z"]).stdout
    return [p for p in out.split("\0") if p]


def git_check_ignored(paths: Sequence[str]) -> Set[str]:
    """返回其中被 .gitignore 命中的路径（含已被跟踪的文件）。"""
    if not paths:
        return set()
    proc = run_git(
        ["check-ignore", "--no-index", "-z", "--stdin"],
        input_text="\0".join(paths) + "\0",
        check=False,
    )
    if proc.returncode not in (0, 1):
        raise RuntimeError(f"git check-ignore 失败: {proc.stderr.strip()}")
    return {p for p in proc.stdout.split("\0") if p}


def read_text(rel_path: str) -> str:
    """以 UTF-8（容忍 BOM）读取仓库内文本文件。"""
    return (REPO_ROOT / rel_path).read_text(encoding="utf-8-sig", errors="replace")


def line_number(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def is_probably_binary(path: Path) -> bool:
    try:
        with path.open("rb") as fh:
            return b"\0" in fh.read(4096)
    except OSError:
        return True


def is_text_candidate(rel_path: str) -> bool:
    p = Path(rel_path)
    if p.name in TEXT_FILENAMES:
        return True
    return p.suffix.lower() in TEXT_SUFFIXES


@dataclass
class Finding:
    category: str
    location: str
    message: str


@dataclass
class CheckResult:
    name: str
    title: str
    findings: List[Finding] = field(default_factory=list)
    stats: Dict[str, object] = field(default_factory=dict)
    notes: List[str] = field(default_factory=list)
    metadata: Dict[str, object] = field(default_factory=dict)

    def add(self, category: str, location: str, message: str) -> None:
        self.findings.append(Finding(category, location, message))

    @property
    def ok(self) -> bool:
        return not self.findings

    def by_category(self) -> Dict[str, List[Finding]]:
        grouped: Dict[str, List[Finding]] = {}
        for finding in self.findings:
            grouped.setdefault(finding.category, []).append(finding)
        return grouped

    def count(self, category: str) -> int:
        return sum(1 for f in self.findings if f.category == category)


def print_result(result: CheckResult, max_per_category: int = 20) -> int:
    print(f"=== {result.name} — {result.title} ===")
    if result.stats:
        for key in sorted(result.stats):
            print(f"  {key}: {result.stats[key]}")
    for category in sorted(result.by_category()):
        items = result.by_category()[category]
        print(f"[{category}] {len(items)} 项")
        for finding in items[:max_per_category]:
            print(f"  - {finding.location}: {finding.message}")
        if len(items) > max_per_category:
            print(f"  ... 其余 {len(items) - max_per_category} 项省略")
    for note in result.notes:
        print(f"NOTE: {note}")
    verdict = "PASS" if result.ok else "FAIL"
    print(f"RESULT: {verdict} — {len(result.findings)} finding(s)")
    return 0 if result.ok else 1


def run_main(check_fn) -> int:
    """统一入口：异常返回 2，失败返回 1，通过返回 0。"""
    enable_utf8_stdout()
    try:
        result = check_fn()
    except Exception as exc:  # noqa: BLE001 - CI 脚本需要区分“检查失败”和“脚本异常”
        import traceback

        traceback.print_exc()
        print(f"ERROR: 检查脚本异常退出: {exc}")
        return 2
    return print_result(result)

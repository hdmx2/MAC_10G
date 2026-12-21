"""运行全部静态检查，可选写入 GitHub Step Summary 与基线报告。"""

from __future__ import annotations

import argparse
import datetime as dt
import os
import platform
import sys
from pathlib import Path
from typing import Dict, List

import doc_traceability
import param_consistency
import repo_hygiene
from common import REPO_ROOT, CheckResult, enable_utf8_stdout, print_result, read_text, run_git

CHECK_MODULES = (repo_hygiene, param_consistency, doc_traceability)
WORKFLOW_FILES = (
    ".github/workflows/static-checks.yml",
    ".github/workflows/vivado-regression.yml",
)


def _md(text: object, limit: int = 220) -> str:
    value = str(text).replace("|", "\\|").replace("\n", " ")
    if len(value) > limit:
        value = value[: limit - 3] + "..."
    return value


def _value(value, kind: str) -> str:
    if kind == "hex":
        return f"0x{int(value):08X}"
    if kind == "float":
        return f"{float(value):g}"
    return str(value)


def _display(value, kind: str, unit: str) -> str:
    text = _value(value, kind)
    return f"{text} {unit}".strip()


def _summary_table(results: List[CheckResult]) -> List[str]:
    lines = [
        "| 检查 | 结果 | 发现数 | 关键统计 |",
        "|---|---|---|---|",
    ]
    for result in results:
        stats = ", ".join(f"{k}={v}" for k, v in sorted(result.stats.items()))
        lines.append(
            f"| {result.name} | {'PASS' if result.ok else 'FAIL'} | "
            f"{len(result.findings)} | {_md(stats, 300)} |"
        )
    return lines


def _category_table(result: CheckResult, limit: int = 8) -> List[str]:
    grouped = result.by_category()
    if not grouped:
        return ["无失败项。"]
    lines = [
        "| 类别 | 数量 | 典型明细 |",
        "|---|---|---|",
    ]
    for category in sorted(grouped):
        items = grouped[category]
        samples = "<br>".join(
            f"`{_md(f.location, 120)}` {_md(f.message, 160)}" for f in items[:limit]
        )
        if len(items) > limit:
            samples += f"<br>… 其余 {len(items) - limit} 项"
        lines.append(f"| `{category}` | {len(items)} | {samples} |")
    return lines


def _param_table(result: CheckResult) -> List[str]:
    rows = result.metadata.get("rows", [])
    lines = [
        "| 参数 | 期望值 | RTL 实测 | 文档实测 | 结论 |",
        "|---|---|---|---|---|",
    ]
    for row in rows:
        kind = row["kind"]
        unit = row["unit"]
        expected = _display(row["expected"], kind, unit)
        rtl_values = []
        doc_values = []
        seen_doc = set()
        for source in row["sources"]:
            if source.get("missing") or source.get("value") is None:
                label = "未匹配"
            else:
                label = _display(source["value"], kind, unit)
            if source["kind"] == "rtl":
                if label not in rtl_values:
                    rtl_values.append(label)
            else:
                if label in seen_doc:
                    continue
                seen_doc.add(label)
                if not source["ok"] and not source.get("missing"):
                    label += f" ← `{source['path']}:{source['line']}`"
                doc_values.append(label)
        lines.append(
            f"| `{row['id']}` | {expected} | "
            f"{_md('; '.join(rtl_values) or '—', 120)} | "
            f"{_md('; '.join(doc_values) or '—', 180)} | {row['status']} |"
        )
    return lines


def validate_workflows() -> List[Dict[str, str]]:
    rows: List[Dict[str, str]] = []
    try:
        import yaml  # type: ignore
    except ImportError:
        for rel in WORKFLOW_FILES:
            rows.append({"path": rel, "status": "SKIP", "detail": "PyYAML 未安装"})
        return rows

    for rel in WORKFLOW_FILES:
        full = REPO_ROOT / rel
        if not full.is_file():
            rows.append({"path": rel, "status": "FAIL", "detail": "文件不存在"})
            continue
        try:
            data = yaml.safe_load(read_text(rel))
        except Exception as exc:  # noqa: BLE001 - 解析失败要原样报告
            rows.append({"path": rel, "status": "FAIL", "detail": f"YAML 解析失败: {exc}"})
            continue

        details = []
        if not isinstance(data, dict):
            rows.append({"path": rel, "status": "FAIL", "detail": "顶层不是映射"})
            continue
        triggers = data.get("on", data.get(True))
        jobs = data.get("jobs")
        if not isinstance(jobs, dict) or not jobs:
            rows.append({"path": rel, "status": "FAIL", "detail": "缺少 jobs"})
            continue
        details.append(f"jobs={len(jobs)}")

        if rel.endswith("static-checks.yml"):
            trigger_names = set(triggers) if isinstance(triggers, dict) else set()
            if trigger_names >= {"push", "pull_request"}:
                details.append("触发=push+pull_request")
            else:
                details.append(f"触发异常={sorted(trigger_names)}")
            job = next(iter(jobs.values()))
            details.append(f"runs-on={job.get('runs-on')}")
            commands = "\n".join(
                str(step.get("run", "")) for step in job.get("steps", [])
            )
            details.append("调用 ci/run_all.py" if "ci/run_all.py" in commands else "未调用 ci/run_all.py")
        else:
            trigger_names = set(triggers) if isinstance(triggers, dict) else set()
            details.append(
                "workflow_dispatch"
                if "workflow_dispatch" in trigger_names
                else f"触发异常={sorted(trigger_names)}"
            )
            job = next(iter(jobs.values()))
            labels = job.get("runs-on")
            labels = labels if isinstance(labels, list) else [labels]
            details.append(f"runs-on={labels}")
            commands = "\n".join(
                str(step.get("run", "")) for step in job.get("steps", [])
            )
            details.append(
                "regression"
                if "run_regression_mi059b.ps1" in commands else "缺 regression"
            )
            details.append("synth" if "run_vivado.tcl" in commands else "缺 synth")
            details.append(
                "upload-artifact"
                if "upload-artifact" in str(job) else "缺 upload-artifact"
            )
        rows.append({"path": rel, "status": "PASS", "detail": "; ".join(details)})
    return rows


def _write_github_summary(results: List[CheckResult]) -> None:
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if not path:
        return
    lines = ["## MAC_10G 静态检查", ""]
    lines += _summary_table(results)
    lines.append("")
    for result in results:
        lines.append(f"### {result.name}")
        lines.append(f"- 结果: {'PASS' if result.ok else 'FAIL'}")
        lines.append(f"- 发现: {len(result.findings)}")
        if result.findings:
            lines.append("")
            lines += _category_table(result, limit=5)
        lines.append("")
    with open(path, "a", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")


def _branch_and_commit() -> tuple:
    branch = run_git(["rev-parse", "--abbrev-ref", "HEAD"]).stdout.strip()
    commit = run_git(["rev-parse", "--short", "HEAD"]).stdout.strip()
    return branch, commit


def write_baseline(results: List[CheckResult], path: Path) -> None:
    now = dt.datetime.now().astimezone()
    branch, commit = _branch_and_commit()
    total = sum(len(r.findings) for r in results)
    categories = sum(len(r.by_category()) for r in results)
    workflow_rows = validate_workflows()

    lines: List[str] = [
        "# MAC_10G CI 基线报告（Baseline）",
        "",
        f"> 生成时间: {now.strftime('%Y-%m-%d %H:%M:%S %Z')}  ",
        f"> 仓库状态: `{branch}` @ `{commit}`  ",
        f"> 运行环境: Python {platform.python_version()} / {platform.system()}  ",
        "> 生成命令: `python3 ci/run_all.py --write-baseline`",
        "",
        "本报告只做只读检查，检查过程不修改 `rtl/`、`docs/`。**FAIL 表示门禁未通过，是阻断项，"
        "不是可接受的“期望基线”**；本报告用于量化当前仓库卫生、参数一致性与文档追溯的存量问题，"
        "并作为整改前后差值的比较基准。",
        "",
        "## 1. 总览",
        "",
    ]
    lines += _summary_table(results)
    lines += [
        "",
        f"合计 **{total}** 项失败发现，覆盖 **{categories}** 个失败类别。",
        "",
    ]
    if workflow_rows:
        lines += [
            "### Workflow YAML 校验",
            "",
            "| 文件 | 解析 | 关键字段 |",
            "|---|---|---|",
        ]
        for row in workflow_rows:
            lines.append(
                f"| `{row['path']}` | {row['status']} | {_md(row['detail'], 300)} |"
            )
        lines.append("")

    for index, result in enumerate(results, start=2):
        lines += [f"## {index}. {result.name} — {result.title}", ""]
        lines += [
            "| 统计项 | 值 |",
            "|---|---|",
        ]
        for key, value in sorted(result.stats.items()):
            lines.append(f"| {key} | {value} |")
        lines += ["", "### 失败类别", ""]
        lines += _category_table(result)
        lines += ["", "### 说明", ""]
        for note in result.notes:
            lines.append(f"- {note}")
        lines.append("")

        if result.name == "repo_hygiene":
            meta = result.metadata
            lines += ["### 构建产物按规则分布", "", "| 规则 | 数量 |", "|---|---|"]
            for rule, count in sorted(meta.get("artifact_by_rule", {}).items()):
                lines.append(f"| `{rule}` | {count} |")
            lines += ["", "### 硬编码路径文件（前 15 个）", ""]
            hardcoded = meta.get("hardcoded", {})
            lines += ["| 类型 | 文件 | 处数 | 首次行 |", "|---|---|---|---|"]
            entries = []
            for category, items in hardcoded.items():
                for fpath, count, line in items:
                    entries.append((category, fpath, count, line))
            for category, fpath, count, line in entries[:15]:
                lines.append(f"| `{category}` | `{fpath}` | {count} | {line} |")
            if len(entries) > 15:
                lines.append(f"| … | 其余 {len(entries) - 15} 个文件 | | |")
            lines.append("")

        if result.name == "param_consistency":
            lines += ["### 参数核对明细", ""]
            lines += _param_table(result)
            lines += [""]

        if result.name == "doc_traceability":
            meta = result.metadata
            lines += ["### RTM 需求 ID 未在 PRD 中找到", ""]
            missing = meta.get("rtm_missing", [])
            if missing:
                lines += ["| 需求 ID | RTM 行号 |", "|---|---|"]
                for rid, line in missing:
                    lines.append(f"| {rid} | {line} |")
            else:
                lines.append("无。")
            lines += ["", "### 引用的 DD 章节不存在", ""]
            dd_missing = meta.get("dd_missing", [])
            if dd_missing:
                lines += ["| 文档:行号 | 引用章节 |", "|---|---|"]
                for doc, line, ref in dd_missing[:40]:
                    lines.append(f"| `{doc}:{line}` | §{ref} |")
                if len(dd_missing) > 40:
                    lines.append(f"| … | 其余 {len(dd_missing) - 40} 项 |")
            else:
                lines.append("无。")
            lines += ["", "### TOE 声明但 RTL 无实现", ""]
            toe = meta.get("toe_claims", [])
            lines.append(f"共 {len(toe)} 处声明（PRD / HLD），`rtl/` 中无 TCP/UDP/IP 模块。")
            if toe:
                lines += ["", "| 文档:行号 | 声明摘录 |", "|---|---|"]
                for doc, line, claim in toe[:25]:
                    lines.append(f"| `{doc}:{line}` | {_md(claim, 180)} |")
                if len(toe) > 25:
                    lines.append(f"| … | 其余 {len(toe) - 25} 项 |")
            lines += [""]

    lines += [
        f"## {len(results) + 2}. 结论",
        "",
        f"- 门禁实测失败共 **{total}** 项：该结果是**未通过**，不得作为放行依据，"
        "也不得以“预期基线”表述豁免。",
        "- `static-checks` 在 GitHub 上显示失败（红色）属真实门禁失败；在 finding 清零或经批准的"
        "allowlist/偏差登记前，不得判定通过。",
        "- 整改应逐类消除 finding（构建产物 `git rm --cached`、硬编码路径参数化、文档追溯补齐），"
        "每次整改后重跑本报告并保留差值。",
        "- `vivado-regression` 依赖自托管 runner，不影响 `static-checks` 的触发与结果。",
        "",
        "## 复跑方式",
        "",
        "```bash",
        "python3 ci/run_all.py                                   # 运行全部检查",
        "python3 ci/repo_hygiene.py                             # 单项检查",
        "python3 ci/param_consistency.py",
        "python3 ci/doc_traceability.py",
        "python3 ci/run_all.py --write-baseline                 # 重新生成本报告",
        "```",
        "",
        "Workflow YAML 解析校验（需要 PyYAML）：",
        "",
        "```bash",
        "python3 -m pip install pyyaml",
        "python3 -c \"import yaml; [yaml.safe_load(open(p, encoding='utf-8')) "
        "for p in ['.github/workflows/static-checks.yml', "
        "'.github/workflows/vivado-regression.yml']]; print('YAML OK')\"",
        "```",
        "",
    ]

    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines), encoding="utf-8")


def main() -> int:
    enable_utf8_stdout()
    parser = argparse.ArgumentParser(description="MAC_10G 静态检查")
    parser.add_argument("--write-baseline", action="store_true",
                        help="写入基线报告 ci/baseline_report.md")
    parser.add_argument("--baseline-path", default="ci/baseline_report.md",
                        help="基线报告输出路径")
    parser.add_argument("--github-summary", action="store_true",
                        help="写入 GITHUB_STEP_SUMMARY")
    parser.add_argument("--max-details", type=int, default=20,
                        help="终端每个类别最多打印的明细数")
    args = parser.parse_args()

    results = []
    internal_errors = 0
    for module in CHECK_MODULES:
        try:
            result = module.run()
        except Exception as exc:  # noqa: BLE001 - 单项异常不应阻断其余检查
            import traceback

            traceback.print_exc()
            internal_errors += 1
            result = CheckResult(
                name=module.__name__, title="检查脚本异常"
            )
            result.add("check-error", f"ci/{module.__name__}.py",
                       f"{type(exc).__name__}: {exc}")
        print_result(result, max_per_category=args.max_details)
        print()
        results.append(result)

    if args.github_summary:
        _write_github_summary(results)
    if args.write_baseline:
        target = Path(args.baseline_path)
        if not target.is_absolute():
            target = REPO_ROOT / target
        write_baseline(results, target)
        print(f"基线报告已写入: {target}")

    failed = [r.name for r in results if not r.ok]
    print("=== 汇总 ===")
    for result in results:
        print(f"  {result.name}: {'PASS' if result.ok else 'FAIL'} "
              f"({len(result.findings)} findings)")
    if failed:
        print(f"结果: FAIL（{', '.join(failed)}）")
        return 2 if internal_errors else 1
    print("结果: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())

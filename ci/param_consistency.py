"""参数一致性检查：以 ci/params_manifest.py 为单一清单核对 RTL 与 docs。"""

from __future__ import annotations

import re
import sys
from typing import Dict, List

from common import REPO_ROOT, CheckResult, line_number, read_text, run_main
from params_manifest import PARAMS


# 0015: top 改用 pkg 常量名引用 FIFO 深度, 清单正则可能捕获符号名 → 在此解析
SYMBOLS = {
    "TX_CDC_FIFO_DEPTH": 8192,
    "RX_CDC_FIFO_DEPTH": 16384,
}


def parse_value(raw: str, kind: str):
    text = raw.strip()
    if text in SYMBOLS:
        return SYMBOLS[text]
    text = text.replace("_", "")
    if kind == "int":
        return int(text, 10)
    if kind == "float":
        return float(text)
    if kind == "hex":
        match = re.search(r"(?:32'h|0x)?([0-9A-Fa-f]+)$", text)
        if not match:
            raise ValueError(f"无法解析十六进制值: {raw!r}")
        return int(match.group(1), 16)
    raise ValueError(f"未知参数类型: {kind}")


def format_value(value, kind: str) -> str:
    if kind == "hex":
        return f"0x{value:08X}"
    if kind == "float":
        return f"{value:g}"
    return str(value)


def values_equal(actual, expected, kind: str, tolerance: float) -> bool:
    if kind == "float":
        return abs(float(actual) - float(expected)) <= tolerance
    return actual == expected


def run() -> CheckResult:
    result = CheckResult(
        name="param_consistency",
        title="关键参数一致性（RTL / docs / 约束）",
    )
    rows: List[Dict[str, object]] = []
    total_sources = 0
    matched_sources = 0
    missing_sources = 0
    mismatch_count = 0
    # 同一文件中的重复值合并为一条失败明细（例如 DD 中重复的参数表）
    mismatch_groups: Dict[tuple, Dict[str, object]] = {}

    for param in PARAMS:
        pid = param["id"]
        title = param["title"]
        expected = param["expected"]
        kind = param["kind"]
        unit = param.get("unit", "")
        tolerance = param.get("tolerance", 1e-6 if kind == "float" else 0)
        row_sources: List[Dict[str, object]] = []
        row_ok = True

        for source in param["sources"]:
            total_sources += 1
            path = source["path"]
            full = REPO_ROOT / path
            source_kind = source["kind"]
            if not full.is_file():
                missing_sources += 1
                row_ok = False
                result.add(
                    "param-source-missing",
                    path,
                    f"{pid}（{title}）：清单引用的文件不存在",
                )
                row_sources.append({
                    "kind": source_kind, "path": path, "line": 0,
                    "raw": "", "value": None, "ok": False, "missing": True,
                })
                continue

            text = read_text(path)
            matches = list(re.finditer(source["regex"], text, re.MULTILINE))
            if not matches:
                missing_sources += 1
                row_ok = False
                result.add(
                    "param-source-missing",
                    path,
                    f"{pid}（{title}）：正则未匹配到参数，"
                    "文档结构可能已变更或参数被删除",
                )
                row_sources.append({
                    "kind": source_kind, "path": path, "line": 0,
                    "raw": "", "value": None, "ok": False, "missing": True,
                })
                continue

            matched_sources += 1
            scale = source.get("scale")
            for match in matches:
                raw = match.group("value")
                try:
                    value = parse_value(raw, kind)
                    if scale is not None:
                        value = value * float(scale)
                except ValueError as exc:
                    row_ok = False
                    result.add(
                        "param-parse-error",
                        f"{path}:{line_number(text, match.start())}",
                        f"{pid}（{title}）：{exc}",
                    )
                    continue

                ok = values_equal(value, expected, kind, tolerance)
                line = line_number(text, match.start())
                if not ok:
                    row_ok = False
                    mismatch_count += 1
                    category = (
                        "param-rtl-mismatch" if source_kind == "rtl"
                        else "param-doc-mismatch"
                    )
                    shown = format_value(value, kind)
                    key = (category, path, pid, shown)
                    group = mismatch_groups.setdefault(key, {
                        "line": line,
                        "count": 0,
                        "title": title,
                        "unit": unit,
                        "expected": format_value(expected, kind),
                    })
                    group["count"] = int(group["count"]) + 1
                row_sources.append({
                    "kind": source_kind,
                    "path": path,
                    "line": line,
                    "raw": raw,
                    "value": value,
                    "ok": ok,
                    "missing": False,
                })

        rows.append({
            "id": pid,
            "title": title,
            "expected": expected,
            "kind": kind,
            "unit": unit,
            "status": "PASS" if row_ok else "FAIL",
            "sources": row_sources,
        })

    for (category, path, pid, shown), info in sorted(mismatch_groups.items()):
        result.add(
            category,
            f"{path}:{info['line']}",
            f"{pid}（{info['title']}）：实测 {shown}{info['unit']} "
            f"≠ 清单期望 {info['expected']}{info['unit']}（共 {info['count']} 处）",
        )

    result.stats = {
        "params": len(PARAMS),
        "sources": total_sources,
        "sources_matched": matched_sources,
        "sources_missing": missing_sources,
        "value_mismatches": mismatch_count,
        "params_failed": sum(1 for row in rows if row["status"] == "FAIL"),
    }
    result.notes.append(
        "清单期望值以 RTL 实际取值为基准；doc 不匹配代表文档需整改，本阶段不修改 docs。"
    )
    result.metadata = {"rows": rows}
    return result


def main() -> int:
    return run_main(run)


if __name__ == "__main__":
    sys.exit(main())

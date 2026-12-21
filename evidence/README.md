# 归档证据目录规范（P0-04）

本目录用于存放**可归档、可追溯**的仿真/综合证据，使 `.gitignore` 不再整体排除验证结果。
本轮（2026-12-21）只建立路径与命名规范，**未采集任何证据，状态为 NOT RUN**。

## 1. 允许入库的文件

| 类型 | 后缀 | 说明 |
|---|---|---|
| 用例结果表 | `.csv` | 逐 case 结果（case id / result / duration / log） |
| 运行日志 | `.log` | XSim、`run_all_cases.ps1`、`run_regression_mi059b.ps1` 的原始日志 |
| 报告 | `.md`、`.json`、`.rpt` | 汇总报告、结构化结果、Vivado `report_*` 文本报告 |

## 2. 禁止入库的文件

`*.bit`、`*.xsa`、`*.dcp`、`*.wdb`、`*.wdf`、`*.jou`、`*.pb`、`*.xpr`、`*.str`、`*.rpx`、`*.sdb`
以及任何 `xsim.dir/`、`.Xil/`、`.cache/`、`.hw/` 构建目录。`.gitignore` 已对上述后缀显式封死，
即使同名白名单命中也不会放行。

## 3. 路径与命名

```
evidence/<YYYY-MM-DD>-<批次>/                 例：evidence/2026-12-21-fullcase-01/
├── SUMMARY.md                                必填：命令、时间、环境、用例统计、结论
├── fullcase_results_<YYYYMMDD-HHMM>.csv      run_all_cases.ps1 的 CSV 输出
├── logs/<CASE-ID>_<tb>.log                   逐 case 日志（case id 与 CSV 首列一致）
├── logs/regression_<YYYYMMDD-HHMM>.log       历史入口 run_regression_mi059b.ps1
└── reports/
    ├── repo_state_<YYYYMMDD-HHMM>.log        git rev-parse HEAD/HEAD^{tree}、status
    ├── timing_summary_<YYYYMMDD-HHMM>.rpt
    ├── cdc_<YYYYMMDD-HHMM>.rpt
    ├── drc_<YYYYMMDD-HHMM>.rpt
    ├── power_<YYYYMMDD-HHMM>.rpt
    └── utilization_<YYYYMMDD-HHMM>.rpt
```

约束：

1. 一个批次一个目录，批次号不可复用；重跑同批次须新建 `-02` 后缀目录。
2. 文件名带时间戳，**不得覆盖历史证据**（基线报告被覆盖是本项目的既有教训）。
3. `SUMMARY.md` 必须写明：命令、执行人角色（D3/QA-01）、Vivado 版本、器件
   `xczu15eg-ffvb1156-2-i`、用例总数/通过数/失败数、以及“本目录文件来自实跑”的声明。
4. 未实际执行时，不得在 `SUMMARY.md` 写 PASS；只写 NOT RUN 并在本文档登记。

## 4. Windows 采集命令（Vivado 2020.2，本轮 NOT RUN）

```powershell
# 0) 变量：用实际仓库根替换，不要写死盘符路径（P2-01）
$repo  = "D:\work\MAC_10G"
$batch = "2026-12-21-fullcase-01"
$ev    = Join-Path $repo "evidence\$batch"
Set-Location $repo
New-Item -ItemType Directory -Force -Path "$ev\logs", "$ev\reports" | Out-Null

# 1) 仓库状态（提交/树/工作区）——证明证据出自哪棵树
git rev-parse HEAD, HEAD^{tree}, status --short |
  Tee-Object "$ev\reports\repo_state_$(Get-Date -f yyyyMMdd-HHmm).log"

# 2) 全 case 回归（52 active；可选 -IncludeOptional）
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_all_cases.ps1
if (Test-Path sim\fullcase_results) {
  Copy-Item sim\fullcase_results\*.csv "$ev\fullcase_results_$(Get-Date -f yyyyMMdd-HHmm).csv"
  Copy-Item sim\fullcase_results\*.md  "$ev\SUMMARY.md"
  Copy-Item sim\fullcase_results\* -Recurse -Include *.log -Destination "$ev\logs"
}

# 3) 历史入口（对照用）
powershell -NoProfile -ExecutionPolicy Bypass -File sim\run_regression_mi059b.ps1 |
  Tee-Object "$ev\logs\regression_$(Get-Date -f yyyyMMdd-HHmm).log"

# 4) 综合 + 实现后报告（每个 report_* 单独落盘）
vivado -mode batch -source synth\run_vivado.tcl
# 在 Vivado Tcl 控制台执行：
#   open_run impl_1
#   report_timing_summary -file evidence/<批次>/reports/timing_summary_<时间戳>.rpt
#   report_cdc            -file evidence/<批次>/reports/cdc_<时间戳>.rpt
#   report_drc            -file evidence/<批次>/reports/drc_<时间戳>.rpt
#   report_power          -file evidence/<批次>/reports/power_<时间戳>.rpt
#   report_utilization    -file evidence/<批次>/reports/utilization_<时间戳>.rpt

# 5) 校验与入库（只加白名单后缀，二进制被 .gitignore 拦住）
Get-ChildItem $ev -Recurse -File | Get-FileHash -Algorithm SHA256 |
  Format-Table -AutoSize
git add "$ev"
git status --short            # 期望只出现 csv/log/md/rpt，不得出现 bit/xsa/dcp/wdb
```

## 5. 已知限制（登记，不在本目录内解决）

1. `repo_hygiene` 把任意被跟踪的 `*.log` 计为构建产物 finding；证据目录首次入库前，
   需由 CI/QA 在 P0-05 中决定 allowlist（建议 `^evidence/.+\.(csv|log|md|json|rpt)$`）。
   本目录不修改门禁规则，也不以此为由放宽判定。
2. `evidence/` 内不得存放历史 2026-08 的日志冒充本轮结果；历史数据只能作为背景引用。
3. 本轮无 Vivado/XSim 环境，上述命令均未执行，验收点见
   `docs/Test_Report_2026-12-21.md` §5.3。

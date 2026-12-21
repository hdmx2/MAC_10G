# MAC_10G CI 静态检查

本目录是第一阶段的 CI/CD 基础设施：只读检查仓库卫生、参数一致性与文档可追溯性，
**不修改 `rtl/`、`docs/`**，也不替代 Vivado 仿真/综合。

- 只依赖 Python 3 标准库与 `git`（不需要 Vivado、XSim、第三方包）。
- 每项检查独立可执行；失败明细打印到 stdout，退出码约定：
  - `0`：检查通过；
  - `1`：检查发现失败项；
  - `2`：脚本自身异常（文件缺失、正则崩溃等）。
- 当前基线失败是预期结果，详见 [baseline_report.md](baseline_report.md)。

## 1. 目录与文件

| 文件 | 作用 |
|---|---|
| `common.py` | Git/文件/结果输出公共工具 |
| `repo_hygiene.py` | 构建产物、`C:\work\MAC_10G` 硬编码、`.gitignore` 覆盖缺口 |
| `param_consistency.py` | 按单一清单核对 RTL / docs / 约束中的关键参数 |
| `params_manifest.py` | 参数单一清单（期望值 + 每个来源的文件、正则、单位换算） |
| `doc_traceability.py` | RTM 需求 ID、DD 章节引用、TOE 声明与 RTL 一致性 |
| `run_all.py` | 汇总运行、GitHub Step Summary、基线报告生成 |
| `baseline_report.md` | 当前仓库的基线失败报告（自动生成） |

GitHub Actions：

| Workflow | 触发 | Runner |
|---|---|---|
| `.github/workflows/static-checks.yml` | `push` / `pull_request` | `ubuntu-latest` |
| `.github/workflows/vivado-regression.yml` | `workflow_dispatch`（可选 `schedule`） | `[self-hosted, windows, vivado-2020.2]` |

## 2. 检查项

### 2.1 repo_hygiene

| 类别 | 含义 | 处理建议 |
|---|---|---|
| `artifact-tracked-unignored` | 构建产物被 Git 跟踪，且 `.gitignore` 未覆盖 | 补充忽略规则并 `git rm --cached` |
| `artifact-tracked-ignored` | 产物已被 `.gitignore` 覆盖，但仍在 Git 索引中 | 执行 `git rm --cached` |
| `artifact-untracked-unignored` | 工作区存在未跟踪且未忽略的产物 | 补充 `.gitignore`，避免误提交 |
| `hardcoded-path-script` | 脚本/约束/RTL 中硬编码 `C:\work\MAC_10G` | 改为相对路径或 runner 变量 |
| `hardcoded-path-doc` | 文档中的 Windows 绝对路径 | 文档整改项 |
| `hardcoded-path-other` | 其他文本文件中的硬编码路径 | 按文件性质处理 |
| `gitignore-missing` | 仓库缺少 `.gitignore` | 补充 |

产物识别覆盖 `.wdb/.wdf/.jou/.log/.pb/.str/.rpt/.rpx/.dcp/.sdb/.xpr`、
`xsim.dir/`、`.Xil/`、`.cache/`、`.hw/`、`temp_*.sv`、`*.bak`、`sim|synth` 下的 `.txt`
等。`sim/logs/*.log` 是 `.gitignore` 中显式保留（N-06）的日志，不计入失败。

`.gitignore` 覆盖判断使用 `git check-ignore --no-index`，因此能同时识别
“该忽略但被跟踪”和“未忽略但被跟踪”两种情况。

### 2.2 param_consistency

`params_manifest.py` 是唯一参数清单。当前覆盖：

- XGMII 数据/控制位宽；
- TX/RX CDC FIFO 深度、CDC FIFO 位宽（73-bit）；
- 过温告警/关断/恢复阈值；
- WNS/WHS 目标；
- CRC32 多项式、CRC32 残差魔数；
- PCS 弹性缓冲深度、Gearbox TX/RX FIFO 深度；
- XGMII / PCS 时钟周期。

每个来源的 `regex` 必须包含命名分组 `(?P<value>...)`；`kind` 支持
`int` / `float` / `hex`；`scale` 用于单位换算（如 RTL 温度值 `850 × 0.1 = 85.0°C`）。

期望值以 RTL 当前取值为基准。RTL 与清单不一致记为 `param-rtl-mismatch`（需评估是
RTL 漂移还是清单过期）；文档不一致记为 `param-doc-mismatch`（文档整改项）。正则
未匹配到参数记为 `param-source-missing`，通常意味着文档结构变化或参数被删除。

### 2.3 doc_traceability

| 类别 | 含义 |
|---|---|
| `rtm-id-missing-in-prd` | RTM 表格首列的需求 ID 在 PRD 中找不到 |
| `dd-section-missing` | 文档引用的 `DD §x.y` 在 `Detailed_Design.md` 中没有对应编号章节 |
| `toe-claim-without-rtl` | PRD/HLD 声明 TOE/TCP/UDP 协议栈能力，但 `rtl/` 无对应模块 |

说明：

- RTM ID 只取表格首列的 `X-###` / `X-###.#`，避免把正文中的评审编号当成需求 ID。
- DD 章节号存在重复编号（上篇 §9/§10 与下篇 §9/§10），本检查只校验编号存在性，
  不校验引用语义；`DD §2681` 这类行号式引用会被视为无效章节号。
- TOE 扫描范围为 PRD 与 HLD；`User_Manual` / `Integration_Guide` 当前未声明 TOE，
  故未纳入。`rtl/` 中一旦出现 TCP/UDP/L3 模块，本项自动放行。

## 3. 本地复跑

在仓库根目录执行（Windows PowerShell / Linux 均可）：

```bash
python3 ci/run_all.py                     # 全部检查，任一失败退出码 1
python3 ci/repo_hygiene.py                # 单项检查
python3 ci/param_consistency.py
python3 ci/doc_traceability.py
python3 ci/run_all.py --write-baseline    # 重新生成 ci/baseline_report.md
```

常用参数：

- `--max-details N`：终端每个类别最多打印 N 条明细（默认 20）；
- `--baseline-path PATH`：自定义基线报告路径；
- `--github-summary`：向 `GITHUB_STEP_SUMMARY` 追加 Markdown 摘要（CI 使用）。

Workflow YAML 解析校验（需要 PyYAML，不属于 `ci/` 检查的运行时依赖）：

```bash
python3 -m pip install pyyaml
python3 -c "import yaml; [yaml.safe_load(open(p, encoding='utf-8')) for p in ['.github/workflows/static-checks.yml', '.github/workflows/vivado-regression.yml']]; print('YAML OK')"
```

两个 workflow 也已通过 `actionlint` 校验；唯一提示是自定义标签 `vivado-2020.2`，
这是自托管 runner 的合法标签，不是语法错误。

### 新增/调整参数

1. 在 `params_manifest.py` 增加条目，填写 `expected`、`kind`、`unit`；
2. 为每个来源提供 `path` 与含 `(?P<value>...)` 的 `regex`；
3. 需要单位换算时增加 `scale`（如 `0.1`）；
4. 本地运行 `python3 ci/param_consistency.py`，确认 `sources_missing=0`。

### 调整检查规则

产物规则在 `repo_hygiene.py` 的 `ARTIFACT_RULES`，异常放行在 `ALLOWED_EXCEPTIONS`。
规则应保持“可解释、可复核”，不要把源码或测试脚本误判为产物。

## 4. GitHub 启用条件

### 4.1 static-checks

- 推送仓库到 GitHub 后自动生效，无需 secret、无需自托管 runner。
- 建议在分支保护中把 `static-checks / Static checks (hygiene / params / traceability)`
  设为 required status check。
- 当前基线未清零，首次运行会失败；这是预期的存量问题，不是 workflow 故障。

### 4.2 vivado-regression

需要一台 Windows 自托管 runner，并满足：

1. Runner 标签：`self-hosted`、`windows`、`vivado-2020.2`；
2. Vivado 2020.2 安装在 `C:\Xilinx\Vivado\2020.2`（脚本内部硬编码该路径）；
3. Runner 用户可创建 `C:\work\MAC_10G` junction。Workflow 会先检查：
   - 不存在则创建指向 `GITHUB_WORKSPACE` 的 junction；
   - 已存在且指向当前 workspace 则复用；
   - 已存在但指向别处则直接失败，避免误用陈旧副本。
4. 回归结果门禁依赖 `sim/run_regression_mi059b.ps1` 与 `synth/run_vivado.tcl`
   的输出格式，脚本改动时需同步 workflow 的解析逻辑。

触发与产物：

- 手动触发：Actions → `vivado-regression` → Run workflow；
- `run_synthesis=false` 可只跑回归；
- 回归日志出现 `FAIL: <n>` 且 `n > 0` 时 job 失败；
- 综合日志出现 `STATUS : FAIL`（WNS/WHS 为负）时 job 失败；
- 无论成功失败，都会上传 `sim/mi059b_regression_log.txt`、`sim/*.log`、
  `sim/logs/*.log`、`synth/vivado_regression.*`、`synth/reports/**` 与综合报告。

可选定时回归：取消 `vivado-regression.yml` 中 `schedule` 注释即可。没有自托管
runner 时，该 workflow 只会停在排队状态，**不影响 `static-checks`**。

## 5. 当前基线（2026-12-20）

| 检查 | 结果 | 失败发现 |
|---|---|---|
| `repo_hygiene` | FAIL | 2539（产物 2466、硬编码路径 73） |
| `param_consistency` | PASS | 0（第二批已把 DD/HLD 参数回灌到与 RTL 一致） |
| `doc_traceability` | FAIL | 79（RTM 15、DD 章节 28、TOE 36） |

合计 2618 项，完整类别与样例见 [baseline_report.md](baseline_report.md)。这些失败对应
仓库既有问题（2466 个被跟踪构建产物、Windows 硬编码路径、PRD/HLD/DD/RTM 追溯链不一致、
TOE 声明无 RTL 实现），按本阶段要求**不做修复**。

## 6. 已知限制

- 参数与章节检查基于正则，文档措辞/结构变化会导致 `param-source-missing`，
  需要同步维护清单，而不是直接视为代码缺陷。
- 云端沙箱与 `static-checks` 均无 Vivado/XSim，静态检查不产生任何仿真或综合结论；
  真实回归只在自托管 runner 上执行。
- `repo_hygiene` 只识别已知 Vivado/XSim 产物模式，未知工具链产物需补充规则。
- `sim/run_xsim_tdd.py` 已标记 **DEPRECATED (0013)**：其 `TB_WRAPPERS` 引用的 10 个 `*_wrap.sv`
  全部缺失、`mac_10g_top` 源文件清单缺 `rtl/mac|pcs|pma|mgmt`、包路径指向 `rtl/top/`（实际在
  `rtl/mac/`），无法在当前仓库结构下最小修复。仿真回归入口统一为
  `sim/run_regression_mi059b.ps1`（本 README 原先未引用该脚本，无需删除调用）。
- 仓库脚本中的 `C:\work\MAC_10G` 仍是根因；workflow 的 junction 只是让现有脚本在
  自托管 runner 上可运行，路径参数化留待后续整改。

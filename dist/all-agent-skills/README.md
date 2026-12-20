# MAC_10G 多 Agent 技能汇总包

- 生成时间：2026-12-20
- 来源：5 个 Agent 的技能导出 ZIP，**sha256 全部校验通过**（与派发清单逐字节一致）
- 已导出技能：**10 个**，来自 5 个 Agent
- 文件总数：**275** 个技能文件（另有本 `README.md` 与 `MISSING.md`，包内合计 277 个文件）
- 未导出技能：**4 项**，详见 [MISSING.md](MISSING.md)
- 安全工程师：**无绑定技能**（未提供导出 ZIP）
- 本次仅做汇总打包，**未修改任何代码或配置**

---

## 汇总

| # | Agent | 技能数 | 文件数 | 来源 ZIP sha256（完整值见各节） |
|---|---|---|---|---|
| 1 | FPGA架构师 | 3 | 213 | `5cc9401a62da0c795d08099475b8d5fa98aab88cdedc60d873e63aca475414e5` |
| 2 | FPGA开发工程师 | 2 | 16 | `627fb72ce0c841a33d9c4d1d2fd45643cf35fdd218dfba3a373ad2ab37660ade` |
| 3 | FPGA测试工程师 | 2 | 8 | `9d7787a1ba4430ccad2ec71e90d8b279b8eaab5ab4e16530ae17b69f9a3abfb4` |
| 4 | 文档工程师 | 2 | 34 | `d0597d45e3f34cdec8d707815ccb4d2b70b85f707c522f58bd274eb4c077b79c` |
| 5 | 质量工程师 | 1 | 4 | `b9cb550e3a6635a49b3ad57a5696471771cf864da984175c3da8d67ec8c0b24a` |
| 6 | 安全工程师 | 0 | 0 | —（无绑定技能） |
| | **合计** | **10** | **275** | |

版本列均取自各技能 `SKILL.md` 的 YAML frontmatter：优先 `version`，其次 `metadata.version`；
两者都不存在时标注「未声明」。

---

## 1. FPGA架构师

- 来源 ZIP：`/trae/shared/agv2_dff741a801eecda954b23100ece41f7d476d7c7a/skills-export-fpga-architect.zip`
- sha256：`5cc9401a62da0c795d08099475b8d5fa98aab88cdedc60d873e63aca475414e5`
- 原始 ZIP 内含 `skills-export/` 外层，已剥离

| 技能 | 版本 | 文件数 | 用途 |
|---|---|---|---|
| `archify` | 3.2 | 201 | 生成可交互的架构/时序/数据流/状态图（独立 HTML，支持导出）与一页式说明页 |
| `varch` | 未声明 | 4 | 把 IP 需求分解为子模块、定义接口，产出架构文档 + 逐模块需求文件 + 顶层骨架 |
| `vdesign` | 未声明 | 8 | 由需求文件生成设计方案、文档与 RTL 骨架 |

未导出：`writing-plans`（原因见 `MISSING.md`）。

## 2. FPGA开发工程师

- 来源 ZIP：`/trae/shared/agv2_432823dc7eef91641334e9956d5f943a53a27da4/skills-export-fpga-dev.zip`
- sha256：`627fb72ce0c841a33d9c4d1d2fd45643cf35fdd218dfba3a373ad2ab37660ade`
- ZIP 内无 `skills-export/` 外层

| 技能 | 版本 | 文件数 | 用途 |
|---|---|---|---|
| `vfill` | 未声明 | 8 | 依据已批准的设计方案实现 Verilog，并做 lint 与仿真 |
| `vsynth` | 未声明 | 8 | 用 Vivado 综合单个模块或整个 IP，报告资源、Fmax 与功耗 |

未导出：`test-driven-development`（原因见 `MISSING.md`）。

## 3. FPGA测试工程师

- 来源 ZIP：`/trae/shared/agv2_9e1a06ae53247d60079b88bf15f0ab0ef01cc6bb/skills-export-fpga-test.zip`
- sha256：`9d7787a1ba4430ccad2ec71e90d8b279b8eaab5ab4e16530ae17b69f9a3abfb4`
- ZIP 内无 `skills-export/` 外层

| 技能 | 版本 | 文件数 | 用途 |
|---|---|---|---|
| `axi-stream-verification` | 未声明 | 4 | AXI-Stream 握手稳定性规则、构造即稳定输出、协议监视器与背压测试方法 |
| `cocotb-testbench` | 未声明 | 4 | 自校验 cocotb testbench 方法论：黄金模型、随机激励 + 背压、相位安全驱动、错误事件契约 |

未导出：`report-page`（平台同步失败，原因见 `MISSING.md`）。

## 4. 文档工程师

- 来源 ZIP：`/trae/shared/agv2_4b1fcfb56b45b936a20b2330e0a9915d4fc283d6/skills-export-doc-engineer.zip`
- sha256：`d0597d45e3f34cdec8d707815ccb4d2b70b85f707c522f58bd274eb4c077b79c`
- ZIP 内无 `skills-export/` 外层

| 技能 | 版本 | 文件数 | 用途 |
|---|---|---|---|
| `living-docs` | 0.40.0 | 30 | 把工程决策当活文档维护：MADR-lite ADR、issue、research、可选 PRD、项目章程、Mermaid 架构视图，索引不漂移 |
| `requirement-architect` | 1.9 | 4 | 把高层产品意图转成可追溯的 PRD 与 User Story（Agile V，含人工门禁交接） |

未导出：`doc-page`（原因见 `MISSING.md`）。

## 5. 质量工程师

- 来源 ZIP：`/trae/shared/agv2_144af2a1e58dcb1a5eee3261d728979233ddd9c0/skills-export-quality-engineer.zip`
- sha256：`b9cb550e3a6635a49b3ad57a5696471771cf864da984175c3da8d67ec8c0b24a`
- 原始 ZIP 内含 `skills-export/` 外层，已剥离

| 技能 | 版本 | 文件数 | 用途 |
|---|---|---|---|
| `agile-v-quality-gates` | 2.3 | 4 | 质量门禁：接口校验、测试质量、DoD、数据类型感知、时间分配，以及 AI-BOM 门禁（AIBOM-G0..G7） |

未导出：`report-page`（平台同步失败，原因见 `MISSING.md`）。

## 6. 安全工程师

**无绑定技能。**

该 Agent 未提供技能导出 ZIP，本次汇总中不包含其任何技能目录，也不在 `MISSING.md` 中记为缺项
（缺项仅记录「应导出但未导出」的技能）。

---

## 目录布局

```
dist/all-agent-skills/
├── README.md                     本文件
├── MISSING.md                    未导出技能与原因
├── FPGA架构师/
│   ├── archify/                  SKILL.md · LICENSE · SOURCE.md · .toolhost-sync.json · shared/ ...
│   ├── varch/
│   └── vdesign/
├── FPGA开发工程师/
│   ├── vfill/
│   └── vsynth/
├── FPGA测试工程师/
│   ├── axi-stream-verification/
│   └── cocotb-testbench/
├── 文档工程师/
│   ├── living-docs/              hooks/ · rules/ · scripts/ · templates/ ...
│   └── requirement-architect/
└── 质量工程师/
    └── agile-v-quality-gates/
```

每个技能目录下均含 `SKILL.md`（已逐个抽查存在），以及 `LICENSE`、`SOURCE.md`、
`.toolhost-sync.json` 等附带文件。ZIP 内原有的 `skills-export/` 外层已剥离
（架构师与质量工程师两个包存在该层，其余三个包本就没有）。

## 校验方式

来源 ZIP 的校验（脚本化复现）：

```bash
sha256sum /trae/shared/agv2_dff741a801eecda954b23100ece41f7d476d7c7a/skills-export-fpga-architect.zip
sha256sum /trae/shared/agv2_432823dc7eef91641334e9956d5f943a53a27da4/skills-export-fpga-dev.zip
sha256sum /trae/shared/agv2_9e1a06ae53247d60079b88bf15f0ab0ef01cc6bb/skills-export-fpga-test.zip
sha256sum /trae/shared/agv2_4b1fcfb56b45b936a20b2330e0a9915d4fc283d6/skills-export-doc-engineer.zip
sha256sum /trae/shared/agv2_144af2a1e58dcb1a5eee3261d728979233ddd9c0/skills-export-quality-engineer.zip
```

本汇总包（`dist/all-agent-skills.zip`）自身完整性：

```bash
unzip -t all-agent-skills.zip
unzip -Z1 all-agent-skills.zip | grep -c '/SKILL.md$'    # 期望 10
```

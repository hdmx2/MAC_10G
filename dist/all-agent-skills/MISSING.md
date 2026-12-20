# 未导出技能清单（MISSING）

本清单记录**应导出但未出现在任何技能 ZIP 中**的 4 个技能，逐项给出定位结论与原因。
每个结论都标注了可复核的证据（沙箱路径检索、或平台日志原文）。

| # | 技能 | 归属 Agent | 原因分类 | 结论 |
|---|---|---|---|---|
| 1 | `writing-plans` | FPGA架构师 | 沙箱无实体目录 | 未导出 |
| 2 | `test-driven-development` | FPGA开发工程师 | 沙箱无实体目录 | 未导出 |
| 3 | `doc-page` | 文档工程师 | 沙箱无实体目录 | 未导出 |
| 4 | `report-page` | FPGA测试工程师、质量工程师 | 平台同步失败 | 未导出 |

安全工程师不在此列：该 Agent **无绑定技能**，不存在「应导出而未导出」的情况。

---

## 1. `writing-plans`（FPGA架构师）

**原因：沙箱内没有该技能的实体目录，导出工具无内容可打包。**

证据：

- 全盘检索（`find / -maxdepth 6 -type d -name writing-plans`）**零命中**；
- 平台技能同步日志 `/var/log/tool/agent-tool-host.log` 中 `writing-plans` **零命中**，
  说明该技能从未在本沙箱发生过同步/落地事件。

结论：不是打包遗漏，而是该技能在本 Agent 沙箱内未被实例化为磁盘目录。若后续需要归档，
应在该 Agent 沙箱恢复技能安装后再导出，而不是从已有 ZIP 中寻找。

## 2. `test-driven-development`（FPGA开发工程师）

**原因：同上，沙箱内没有实体目录。**

证据：

- `find / -maxdepth 6 -type d -name test-driven-development` **零命中**；
- `/var/log/tool/agent-tool-host.log` 中 `test-driven-development` **零命中**。

补充说明：该技能缺失不影响本次交付的回归资产——`sim/` 下的 TDD 实践已经落在具体
TB 与 `ci/run_all.py` 门禁里，但**技能本体确实没有导出**，此处仅如实记录。

## 3. `doc-page`（文档工程师）

**原因：同上，沙箱内没有实体目录。**

证据：

- `find / -maxdepth 6 -type d -name doc-page` **零命中**；
- `/var/log/tool/agent-tool-host.log` 中 `doc-page` **零命中**。

该 Agent 实际导出的是 `living-docs` 与 `requirement-architect` 两个技能（见 `README.md` 第 4 节）。

## 4. `report-page`（FPGA测试工程师、质量工程师）

**原因：平台同步失败，不是沙箱缺目录。日志明确报 `package checksum is required`。**

证据（`/var/log/tool/agent-tool-host.log` 原文，共 5 条命中，摘 3 条）：

```
2026-12-20T23:50:31.812424+08:00  WARN toolhost_hooks::turn_start::package: [TurnStart] skill sync item failed skill_id=trae/report-page error=package checksum is required
2026-12-20T23:56:32.208442+08:00  WARN toolhost_hooks::turn_start::package: [TurnStart] skill sync item failed skill_id=trae/report-page error=package checksum is required
2026-12-20T23:56:32.833195+08:00  WARN toolhost_hooks::turn_start::package: [TurnStart] skill sync item failed skill_id=trae/report-page error=package checksum is required
```

判读：

- 失败发生在 `TurnStart` 的 **skill sync** 阶段（`toolhost_hooks::turn_start::package`），
  即平台把技能包下发到 Agent 沙箱时就被拒收，实体目录自然也不会生成；
- 错误信息 `package checksum is required` 表示该技能包缺少必需的校验和字段，
  属于**包分发侧的元数据缺失**，不是技能内容问题，也不由 Agent 侧操作引起；
- 该技能同时挂在 **FPGA测试工程师** 与 **质量工程师** 名下，两个 Agent 的 ZIP 中均无
  `report-page`，与该日志一致（同一 skill_id `trae/report-page` 被两边引用）。

处置建议：由平台侧补齐该技能包的 checksum 元数据后重新同步，再重新导出这两个 Agent 的
技能 ZIP；本汇总包不需要为此改动（当前包内已如实标注缺项）。

---

## 汇总口径

- 「沙箱无实体目录」= 全盘 `find` 零命中 **且** 平台日志零命中，判定为技能未落地；
- 「平台同步失败」= 平台日志有明确的 sync 失败记录与错误码，判定为分发侧问题；
- 两类原因都不会通过重新打包现有 ZIP 解决，因此本包保持 10 个技能不变，仅在文档中留痕。

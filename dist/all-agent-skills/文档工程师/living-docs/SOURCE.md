# 来源与打包说明

- 技能名（原样，未修改）：`living-docs`
- 来源仓库：https://github.com/ejklock/living-docs-skill
- 固定 commit：`80807de7c64e5396e02ad11103b285bb9cf129a8`
- 原始路径：`skills/living-docs`
- 许可证：MIT（见同目录 LICENSE 原文）
- 获取与打包日期：2026-12-19
- 打包方式：仅打包，未修改 SKILL.md 的 `name` / `description`，未改动任何正文内容。

## 安装

将本 ZIP 解压到 Agent 的技能目录，使 `SKILL.md` 位于 `<skills_dir>/living-docs/SKILL.md`。
已按打包规则排除 tests/（技能自测夹具）；SKILL.md 未引用该目录。

## 内容与排除项

- 已包含：`SKILL.md`、原技能目录内的全部资源文件、`LICENSE`、本说明。
- 已排除：`.git`、缓存目录（`__pycache__` / `.pytest_cache` / `.mypy_cache`）、字节码文件、`tests/`。
- 本包不包含上游仓库其余技能；如需完整技能集请回到源仓库对应 commit。

## 声明

本包为第三方开源技能的再分发副本，许可证与著作权归原作者。上游仓库后续提交可能已变化，复现请使用上述 commit。

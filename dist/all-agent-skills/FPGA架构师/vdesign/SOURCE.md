# 来源与打包说明（便携版）

- 技能名（原样，未修改）：`vdesign`
- 来源仓库：https://github.com/phamcuong21478/rtl-skills
- 固定 commit：`1800fd191faccabb3a6d29543d20e24137ec4a18`
- 原始路径：`skills/vdesign`
- 许可证：Apache-2.0（见同目录 LICENSE 原文）
- 获取与打包日期：2026-12-19
- 便携版说明：仅调整 shared 引用路径以适配独立安装（`.claude/skills/shared/` → 包内相对路径 `shared/`），其余内容一字未改；frontmatter 的 `name` / `description` 保持原样。

## 安装

将本 ZIP 解压到 Agent 的技能目录，使 `SKILL.md` 位于 `<skills_dir>/vdesign/SKILL.md`，且包内 `shared/` 与该 `SKILL.md` 同处 `vdesign/` 目录下（即 `<skills_dir>/vdesign/shared/xxx.md`），SKILL.md 中的相对引用 `shared/xxx.md` 可直接解析，无需额外安装 shared。

## 内容与排除项

- 已包含：`SKILL.md`（仅 shared 路径替换）、`shared/` 契约文件、`LICENSE`、本说明。
- 已排除：`.git`、缓存目录（`__pycache__` / `.pytest_cache` / `.mypy_cache`）、字节码文件。
- 本包不包含上游仓库其余技能；如需完整技能集请回到源仓库对应 commit。

## 声明

本包为第三方开源技能的再分发副本，许可证与著作权归原作者。上游仓库后续提交可能已变化，复现请使用上述 commit。

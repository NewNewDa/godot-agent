我们在这里开发 Agent 和 Skill。随后，它们将被 Claude Code 在另一个文件夹中用于 Godot 游戏开发。

## 布局 (Layout)

源代码位于仓库的根目录：
- `skills/` — skill 定义（`SKILL.md`）及其工具脚本
- `teleforge.md` — 游戏文件夹中的 CLAUDE.md（包含 Telegram 连接）
- `publish.sh` — 创建准备好进行开发的游戏文件夹

## Skills

- godogen — 协调器 (orchestrator) + 脚手架 (scaffold) + 分解器 (decomposer) + 资产规划 (asset planning) + 资产生成 (asset generation) + 视觉目标 (visual target)（主线程）
- godot-task — 任务执行 (task execution) + GDScript 文档 + 截图捕获 + 视觉 QA（上下文：分支）

编写 skill 时：不要提供显而易见的指导。Agent 是一个能力极强的 LLM —— 手把手指导只会污染上下文。

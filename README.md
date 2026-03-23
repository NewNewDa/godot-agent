# Godogen：通过 Claude Code 的 skill 构建完整的 Godot 4 项目

[![观看视频](https://img.youtube.com/vi/eUz19GROIpY/maxresdefault.jpg)](https://youtu.be/eUz19GROIpY)

[观看演示](https://youtu.be/eUz19GROIpY) · [提示词](demo_prompts.md)

你只需描述你想要什么。AI 管道将设计架构，生成艺术资产，编写每一行代码，从运行中的引擎截取屏幕截图，并修复看起来不对劲的地方。输出结果是一个真实的 Godot 4 项目，具有组织良好的场景、可读的脚本和合适的游戏架构。支持 2D 和 3D，可在普通硬件上运行。

## 它是如何工作的

- **两个 Claude Code skill** 协调整个管道 —— 一个负责规划，一个负责执行。每项任务都在全新的上下文环境中运行以保持专注。
- **Godot 4 输出** —— 有着正确的场景树、脚本和资产组织的真实项目。
- **资产生成** —— Gemini 创建 2D 艺术和纹理；Tripo3D 将选定的图像转换为 3D 模型。具有预算意识：最大化每一美分的视觉冲击力。
- **GDScript 专长** —— 定制构建的语言参考和针对所有 850 多个 Godot 类的延迟加载 API 文档，弥补了 LLM 在 GDScript 上训练数据薄弱的问题。
- **视觉 QA 闭环** —— 从运行中的游戏捕获实际屏幕截图，并使用 Gemini Flash 视觉模型进行分析。捕获 z-fighting、缺失纹理、损坏的物理效果等。
- **在普通硬件上运行** —— 任何装有 Godot 和 Claude Code 的 PC 都可以运行。

## 快速入门

### 前置条件

- [Godot 4](https://godotengine.org/download/) (无头模式或编辑器)，已配置到 `PATH` 环境
- 已安装 [Claude Code](https://docs.anthropic.com/en/docs/claude-code)
- 环境变量中设置 API 密钥：
  - `GOOGLE_API_KEY` —— Gemini，用于图像生成和视觉 QA
  - `TRIPO3D_API_KEY` —— [Tripo3D](https://platform.tripo3d.ai/)，用于将图像转换为 3D 模型 (仅用于 3D 游戏)
- 安装有 pip 的 Python 3 (资产工具会安装它们自己的依赖)
- 已在 Ubuntu 和 Debian 上测试。macOS 未测试 —— 屏幕截图捕获依赖于 X11/xvfb/Vulkan，并且需要本地捕获路径来工作。

### 创建游戏项目

此仓库是 skill 开发源。要开始制作游戏，运行 `publish.sh` 设置具有所有已安装 skill 的新项目文件夹：

```bash
./publish.sh ~/my-game          # 使用 teleforge.md 作为 CLAUDE.md
./publish.sh ~/my-game local.md # 否则使用给定的自定义 CLAUDE.md
```

这将会创建带有 `.claude/skills/` 的目标目录和一个 `CLAUDE.md` 文件，然后初始化一个 git 仓库。在那个文件夹中打开 Claude Code，并告诉它你要制作什么游戏 —— 之后所有的事情将由 `/godogen` skill 负责处理。

### 在虚拟机上运行

一次模型生成运行可能需要几个小时。在云端虚拟机上运行可以腾出你的本地机器，还能为 Godot 提供处理截图所需配置的 GPU 支援。带 T4 或 L4 GPU 的基础 GCE 实例表现就不错。

默认的 `CLAUDE.md` (`teleforge.md`) 为 [Teleforge](https://github.com/htdt/teleforge) 准备 —— 这是一个轻型的 Telegram 桥接器，使你可以通过手机监控进度并发送消息以干预正在运行的会话。如果你不使用 Teleforge，在 `publish.sh` 中传递你的 `CLAUDE.md` 或者在发布后直接编辑那个生成的文件。

## Claude Code 是唯一的选项吗？

各类 skill 在不同的配置下进行了测试。Claude Code 与 Opus 4.6 提供最优质的成果。Sonnet 4.6 也是可行的，只是需要用户提供更多一点的指导。[OpenCode](https://opencode.ai/) 的表现极佳，移植这套 skill 是非常顺畅的 —— 如果你寻求一个替代方案我对此强烈推荐。

## 路线图

- 将图像生成迁移至 `grok-imagine-image` (进一步降低单图成本)
- 将精灵图 (spritesheets) 生成迁移至 `grok-imagine-video` (通过视频转换生成动画序列)
- 添加适用于游戏构建配方 (例如 Android 导出)
- 探索把 C# 选作 GDScript 替代语言
- 端到端呈现制作一款公开演示版的完整游戏
- 研究评估以 Bevy 引擎作为 Godot 替代品

追踪与关注进展: [@alex_erm](https://x.com/alex_erm)

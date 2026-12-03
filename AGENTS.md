# 协作规范（AGENTS.md）

## Git 提交规范
- **必须使用中文编写 Git commit 信息**，简洁清晰地概括本次改动的目的与主要内容（例如：`重做河谷守夜怪物视野外刷新与寻路逻辑`、`清理旧版 2D 关卡与冗余测试`）。
- 除非用户明确要求，否则不要自行执行 `git add`、`git commit` 或 `git push`。

## 项目结构与验证
- 主入口场景：`res://scenes/valley/VigilStartup.tscn`（河谷守夜 / ValleyVigil）。
- 修改脚本或场景后，建议运行项目资源校验与核心 Godot headless 回归测试，确保 0 引擎/脚本错误。

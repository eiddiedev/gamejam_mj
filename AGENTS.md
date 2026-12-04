# 协作规范（AGENTS.md）

## 开发阶段的存档约定

游戏仍处于开发阶段，目前没有真实玩家或用户。只需支持当前版本的存档和游戏进度，无需兼容或迁移旧版本的存档和进度。存档格式或进度规则变更后，可以直接重新开局。

## Git 提交规范
- **必须使用中文编写 Git commit 信息**，简洁清晰地概括本次改动的目的与主要内容

- 保持代码洁癖，删除冗余代码，不留临时代码
## 项目结构与验证
- 主入口场景：`res://scenes/valley/VigilStartup.tscn`（河谷守夜 / ValleyVigil）。
- 修改脚本或场景后，使用 `./tools/run_tests.sh` 分层验证，确保 0 引擎/脚本错误，避免每次日常改动都全量跑完 30 个测试拖慢开发节奏：
  - **日常快检（默认）**：`./tools/run_tests.sh --fast`（守夜冒烟、刷怪寻路、营地推进，3 个核心测试约 18s；实时播放开场视频的 `valley_startup` 归入 `--ui`）。
  - **按模块专项**：改动对应系统时追加 `--combat`、`--ui`、`--action` 或 `--tools`，或直接传单个测试名（如 `./tools/run_tests.sh valley_climbing`）。
  - **烘焙 / 渲染专项**：仅在重新烘焙地形/水体、改角色动画重定向或遮挡 Shader 时跑 `--bake` / `--render`。
  - **合并分支 / 里程碑提交前**：运行 `./tools/run_tests.sh --all` 做全量 headless 回归。

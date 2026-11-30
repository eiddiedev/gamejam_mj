# 长夜守望者

一款用 Godot 制作的 2.5D 动作生存肉鸽。你提着灯、带着剑，沿旧烽火道从陨王遗谷走向黑曜长墙。**白天只有两分钟**，要决定是跑远些找零件，还是留在营地修好防线。天黑后亲自迎敌，只要营火撑到黎明，就能带着新铸的誓言继续北上。

远古巨人的战争留下了谷底的颅骨、断肋与锈剑。许多年后，上一批守夜人在这些遗迹旁架弩、修桥、设柴仓，直到永夜从北方山口压下来。你沿途遇见的每一处工事，都能看出他们当时在守什么。巨骨猎场还留着系绳的木桩，把旧军绳接回下颌，拉动绞索发出的骨鸣能让围攻营地的地面怪物同时失衡。

## 打开项目

用 **Godot 4.7.2** 导入仓库根目录的 [project.godot](project.godot)，等首次资源导入完成后按 **F5**。默认进入锈剑营火，人物、道路、河流和六处主线营地都在同一张 3D 地图上。命令行也可以从仓库根目录启动。

```sh
godot --headless --path . --import
godot --path .
```

**地编漫游**用 `godot --path . -- --walk-only` 启动。可以带着角色走完整张战役地图，检查道路、碰撞和遮挡。按数字 1–4 跳到四个地貌区，F2 查看裸地形。分发当前 macOS 战役时，在 Godot 的导出面板选择 **macOS Valley Vigil**。名为 **macOS** 和 **Windows** 的预设仍指向旧入口。

## 第一次守夜

1. **先去西路。** 开局有 7 骨材、9 余烬。出生点和西路断桩之间有一根带白色标记的散骨，按 E 拾取。凑齐 8 骨材后，在金色标记的骨围栏旁长按 E 约 2.5 秒。松手或离开会中断，完成时才扣材料。
2. **再决定往哪找。** 北边的弩机零件能修旧弩床，桥口的灯盆能照出影潜者。全地图另有 23 处野外物资点，每轮从各地标的候选落点抽取，每份 1–3 个同类材料。可以越过营地边界探索，下一站的专属补给要等抵达后才开放。
3. **看刚修的工事怎么起作用。** 两分钟到点自动入夜，也可在营火旁按 Enter 提前开始。首夜先有爬尸从西路冲向围栏，随后桥口出现影潜者。举灯把它照出来，修好的弩床在第 49 秒上弦。你可以在围栏前挥剑，也可以赶去桥口补漏。
4. **守到天亮。** 第一晚守 100 秒。倒计时归零时营火仍燃，余敌消散，天色渐亮，再结算奖励。若本站还有一夜，工事保留，再有两分钟整备。守完本站最后一夜，铸誓后角色沿路自动走向下一处篝火，抵达时生火。

## 河谷地图

四片地貌分布在一张连续地图上。当前共 **6 个主线营地、10 个主线守夜，另有 3 个可选营地**。游戏中的圆形小地图和展开总图共用实景俯拍底图，叠加角色与路线。下图是河谷战役的俯拍预览。

![河谷战役俯拍图，西南是陨王巨骨，西侧为砂岩古台，东岸为水门环堡，北方是雪墙](assets/maps/valley/valley_vigil_atlas.webp)

| 行军顺序 | 守夜 | 这个地方能做什么 |
| --- | --- | --- |
| 1 · 锈剑营火 | 1 夜 | 用散骨补西路围栏，借桥口灯盆显影，让断剑旁的旧弩床射击。 |
| 2 · 巨骨猎场 | 2 夜 | 在陨王头骨东侧扎营。沿肩外猎径取回旧军绳，修好颌骨鸣索。夜里靠近按 R，震波从头骨传出，打断周围地面敌人的攻击。 |
| 3 · 风口驿营 | 2 夜 | 找回转轴修复砂岩高台箭位。石阶脚下有导油渠，迎风矮墙可以替火盆挡沙。 |
| 4 · 水门营火 | 2 夜 | 在巨树盘住的环堡找回吊桥铁链。操作东桥绞盘，把地面怪潮引向外环。庭院泄水口和旧窑也可修复。 |
| 5 · 双像高桥 | 1 夜 | 两尊守望像脚下留下警钟、链闸和火油沟。借警钟标出来敌，在桥头拦截。 |
| 6 · 北墙烽台 | 2 夜 | 修开雪地储柴仓，把柴带回烽火续燃。第二夜「永夜先驱」会熄灭附近火盆并召来爬尸。营火守到黎明即通关。 |

六站首轮的首夜依次为 100、120、135、150、165、180 秒，同营第二夜延长 15 秒。白天可以在**废渡口、旧烽火台、雪盆孤碑**的冷火堆旁按 E 接下可选守夜，完成后自动返回原主线营地。地图另有八处调查事件，包括断路铁匠铺、盲眼守灯人和冻僵的逃兵。

## 战斗、资源与成长

**生命、火势、灯油各管一件事。** 生命归零，巡夜人退回营火，恢复到 62 点生命，损失最多 7 余烬。火势归零，本夜失守，可重试并回到入夜前的状态。灯油维持提灯照明。靠近营火按 Q 可用余烬或带回的柴添火，同时补油。骨材主要修围栏、弩床与柴仓，余烬主要供灯盆、油渠与旧窑使用，部分三级工程才同时消耗两种材料。

五种常规敌人会迫使你改变优先顺序。夜行爬尸啃防线，掘骨巨尸擅长拆路障。影潜者在暗处避开弩矢，提灯能让它显形，但点亮的光源也会引来噬火蛾。遇上灰烬咒术师时，要留意被它压制的弩台。北墙另有一名 Boss「永夜先驱」。

| 何时获得 | 当前版本的成长规则 |
| --- | --- |
| 夜里击杀 | 经验达到门槛后，三选一强化剑、灯、步法或生命。夜阶最高 5 阶，印记在当前营地有效，同营第二夜沿用。 |
| 守完营地 | 通过改写一个字母铸誓。例如把 `SWORD` 刻成 `SWORE`，挥剑命中便能短暂强化附近工事。当前有 16 个誓言，能与照明、近战和工事联动。誓言、遗物、蓝图和材料可以随角色跨营地。 |
| 北墙通关 | 可以继续下一轮永夜，保留誓言、遗物和蓝图，材料按轮回规则补足，敌人变强。当前进度保存在运行内存，重新启动战役会重新开局。 |

团队正在讨论在巨骨猎场与风口驿营之间加入**灰炭窑场**，在风口驿营与水门营火之间加入**断桨水磨**。跨局永久升级、长刃、巡火环与四照提灯也属于下一轮设计提案。

## 操作速查

| 按键 | 用途 |
| --- | --- |
| WASD / 方向键、鼠标 | 移动、瞄准。滚轮调整镜头远近。 |
| 左键、空格 / J | 夜间挥剑。按住左键后松开可蓄力重斩。 |
| Shift | 白天跑步，夜间冲刺。 |
| E | 拾取白色标记物资、操作设施、接受可选守夜。修缮或升级时长按约 2.5 秒。 |
| G | 白天调查附近带金色名称的遗迹，或与幸存者交谈。 |
| F / Q / R | 开关提灯 / 在营火旁添火补油 / 操作当地机关，如颌骨鸣索或吊桥。 |
| 1 / 2 / 3 | 在夜战印记界面选取强化，也可用鼠标点选。 |
| Enter | 在营火旁提前入夜、失守后重试，或通关后进入下一轮。 |
| M / 点击小地图 | 打开总图，选择据点查看步行路线。读图期间暂停倒计时。 |
| Esc / F10 | 关闭总图或打开暂停与音量设置 / 切换 60 帧与 30 帧省电模式。 |

## 协作入口

| 想改什么 | 从哪里开始 |
| --- | --- |
| 营地、设施、物资、来敌路线 | 每站的篝火坐标、零件、设施及入口集中在 [ValleyVigilSites.gd](scripts/valley/ValleyVigilSites.gd)。野外掉落见 [ValleyWildSalvage.gd](scripts/valley/ValleyWildSalvage.gd)，实景奇遇见 [ValleyDiscoveries.gd](scripts/valley/ValleyDiscoveries.gd)。 |
| 路网、地形、景观碰撞 | [ValleyLayout.gd](scripts/valley/ValleyLayout.gd) 将底图像素换算为世界坐标，每像素 0.30 米。[ValleyTrailGuide.gd](scripts/valley/ValleyTrailGuide.gd) 管路网与导航。战役入口是 [ValleyVigil.tscn](scenes/valley/ValleyVigil.tscn)，与漫游场景共用[已烘焙的地形和地标](scenes/valley/groundwork)。 |
| 工事模型、植被、光照、遮挡 | 工事摆放与修复外观见 [VigilWorks.gd](scripts/valley/look/VigilWorks.gd)，昼夜过渡见 [ValleyVigilLook.gd](scripts/valley/ValleyVigilLook.gd)，遮挡见 [ValleyOcclusion.gd](scripts/valley/ValleyOcclusion.gd)。[地图模型目录](assets/maps/valley/vigil)包含圆塔、砂岩门、沉船等 Tripo 景观。 |
| 战役、战斗和成长 | [ValleyVigil.gd](scripts/valley/ValleyVigil.gd) 管整备、行军与结算，[ValleyVigilField.gd](scripts/valley/ValleyVigilField.gd) 管当夜规则。[EnemySystem.gd](scripts/entities/EnemySystem.gd)、[TowerSystem.gd](scripts/entities/TowerSystem.gd) 和 [WaveSpawner.gd](scripts/battle/WaveSpawner.gd) 管敌人、工事和刷怪。[OathDatabase.gd](scripts/autoload/OathDatabase.gd) 与 [RunState.gd](scripts/autoload/RunState.gd) 管誓言与轮回。 |
| HUD 和音效 | 河谷 HUD 在 [ValleyVigilHUD.gd](scripts/valley/ValleyVigilHUD.gd)，印记与铸誓面板在 [scenes/ui](scenes/ui)，建造、交互与战斗音效由 [BattleAudio.gd](scripts/battle/BattleAudio.gd) 调度。 |

正常试玩直接使用已提交的场景。改动道路或静态地编生成器时，再按[地表与植被说明](scripts/valley/look/ASSET_SOURCES.md)更新道路遮罩，并用图形渲染器运行[场景烘焙工具](tools/valley/bake_stage.gd)。水面、桥材和角色另有[河道素材说明](scripts/valley/crossings/ASSET_SOURCES.md)与[角色素材说明](scripts/valley/watcher/ASSET_SOURCES.md)。

首次导入后，从仓库根目录运行以下两组回归。第一组覆盖九处遭遇、建造、夜战、巨骨机关和轮回。第二组驱动角色实际走完主线和支线返程，检查沿途的营火、补给与碰撞。

```sh
godot --headless --fixed-fps 60 --path . --script res://tests/valley_vigil_smoke.gd
godot --headless --fixed-fps 60 --path . --script res://tests/valley_camp_progression.gd
```

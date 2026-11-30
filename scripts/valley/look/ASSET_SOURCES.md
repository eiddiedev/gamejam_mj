# 河谷地表与植被素材

地表使用 Poly Haven 的实拍扫描。此目录保留了重新调色的漫反射、开放式法线的 XY 分量和粗糙度。石块经过减面和缩图，在 Godot 中以实例绘制。源素材按 [CC0](https://polyhaven.com/license) 发布。

| 地图用途 | 源素材 |
| --- | --- |
| 苔土、步道和冲积泥 | [Leafy Grass](https://polyhaven.com/a/leafy_grass)、[Brown Mud Rocks 01](https://polyhaven.com/a/brown_mud_rocks_01)、[Forest Floor](https://polyhaven.com/a/forest_floor) |
| 蚀沙古台的裸岩 | [Sandstone Cracks](https://polyhaven.com/a/sandstone_cracks) |
| 北岭积雪 | [Snow Field Aerial](https://polyhaven.com/a/snow_field_aerial) |
| 苔石与砂砾 | [Rock Moss Set 01](https://polyhaven.com/a/rock_moss_set_01)、[Namaqualand Rocks 01](https://polyhaven.com/a/namaqualand_rocks_01) |
| 林缘蕨丛与薹草 | 项目原创三维叶片，每类三种株型。叶脉、湿叶根与浅色叶尖由材质沿叶片 UV 绘制。|

道路以 `valley_layout.json` 和环堡的 `keep_approach.json` 为准。调整路径后先运行 `python3 tools/valley/bake_trails.py`，再在 Godot 原生渲染器中运行 `res://tools/valley/bake_stage.gd`。路面材质和植被分布读取同一张道路遮罩。场景烘焙还会根据实际植物位置生成地表腐殖土的分布图。

落叶、湿泥细纹、风化岩层和雪痕由 `tools/valley/draw_ground_ink.py` 绘制，分别保存在 `field_pen.png` 的四个通道中。

光照参考 [Cinderwatch 的场景光色配置](https://github.com/kevintngo/cinderwatch/blob/main/src/29-biome.js)。本场景以 Godot 的日光、天空环境光及远景薄雾实现。

枯木环堡东北墙缺口的橡树由项目的 Tripo Studio 账号生成。原始模型有 1,969,884 个三角面。游戏模型为 19,996 个三角面，使用单一材质、2048 × 2048 的树皮颜色贴图，以及从原始网格烘焙的 1024 × 1024 切线空间法线贴图。模型原点位于主干入土处。[Tripo 原始模型](https://studio.tripo3d.com/workspace/generate/one-isolated-realistic-ancient-leafless-oak-for-a-dark-fantasy-3d-game-622d61e2-9128-4016-80c9-b21779f15bda)

墙脚的根材取自 [Root Cluster 01](https://polyhaven.com/a/root_cluster_01)，树皮细节使用 [Jolcham Oak Bark 01](https://polyhaven.com/a/jolcham_oak_bark_01)，石墙使用 [Mossy Stone Wall](https://polyhaven.com/a/mossy_stone_wall)。河岸树丛与漂木分别使用 [Tree Small 02](https://polyhaven.com/a/tree_small_02) 和 [Dead Tree Trunk 02](https://polyhaven.com/a/dead_tree_trunk_02)。

成熟树冠从 [Jacaranda Tree](https://polyhaven.com/a/jacaranda_tree) 原模型的枝叶空间分布重采样，保留扫描枝条、树干和叶片纹理。大型出露岩体采用 Rock Moss Set 01 保留较高精度的几何、[Rock Face 03](https://polyhaven.com/a/rock_face_03) 与上述地表扫描。苔地还混合了 [Rocky Terrain 03](https://polyhaven.com/a/rocky_terrain_03) 的大尺度裸岩分布。

灰炭窑场的双窑和断桨水磨的磨房使用本项目 Tripo 账号生成并在本地减面。双窑从 1,884,900 个三角面减至 9,998 个，磨房从 1,895,192 个减至 12,488 个，各使用一张 1024 像素底色贴图。活动风箱、水轮、离合、排烟沟和运炭车由 Godot 单独绘制，使机关能随修复与操作改变。建筑碰撞采用独立简化形状。[双窑源模型](https://studio.tripo3d.com/workspace/generate/game-prop-a-linked-pair-of-abandoned-charcoal-kilns-for-a-dark-mediev-5c918bda-7b4a-49fe-8cfb-0c09fdf9714d) · [磨房源模型](https://studio.tripo3d.com/workspace/generate/game-prop-abandoned-medieval-millhouse-for-a-dark-river-valley-heavy-ecbd0c56-655e-4ad2-9660-045684b41600)

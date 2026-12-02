# 巨人遗物（战争 4 类 + 生活 4 类）与河岸铁灯 · 原创 Blender `.glb` 资产目录

本目录包含用 Blender 制作的 8 种巨裔遗物、裂口油瓮变体和河岸铁灯（CC BY 4.0 原创非代码素材）。遗物由 `scripts/valley/look/GiantRelics.gd` 加载并设置交互与碰撞，灯柱由 `ValleyGuidance.gd` 摆放。

| 文件名 | 类别 | 对应 POI 物件 | 尺规 |
|---|---|---|---:|
| `giant_oil_jar.glb` | 战争 1 | 巨型铁箍焦油瓮（攀跳取遗匣） | 关卡台阶高 0.95、1.62、2.28 m |
| `giant_cracked_oil_jar.glb` | 战争变体 | 带发光裂口的焦油瓮（营地夜战引爆） | 关卡高度 1.72 m |
| `giant_shield.glb` | 战争 2 | 倾覆铁铆鸢盾（斜坡跳板 / 撬铆钉） | 2.4 × 3.2 m |
| `giant_war_horn.glb` | 战争 3 | 巨王曲号角（炙腔鸣号 / 标图减速） | 长 3.6 m |
| `giant_war_helm.glb` | 战争 4 | 沉没统领铁盔（搜寻遗物 / 加经验） | 高 2.8 m |
| `giant_cauldron.glb` | 生活 1 | 巨人行军铁釜（复燃熬汤 / 满血油） | 直径 3.4 m |
| `giant_wine_jar.glb` | 生活 2 | 巨型蜡封橡木酒桶（启封淬火 / 刻铭 HOME） | 高 2.5 m |
| `giant_oar.glb` | 生活 3 | 长船巨型断桨（泥滩捷径 / 劈橡木得干柴） | 长 5.2 m |
| `giant_millstone.glb` | 生活 4 | 巨人花岗岩磨盘（磨刃永增剑伤） | 直径 3.2 m |
| `watertown_lantern.glb` | 空间引导 | 西方铸铁河岸灯柱（一级主路串珠照明） | 高 2.2 m |

九款遗物模型和断链锚桩共用静态碰撞库 `RelicContacts.tres`。更改几何后，可用 Blender 运行 [碰撞烘焙脚本](../../../../tools/valley/bake_relic_collision.py) 更新接触面。

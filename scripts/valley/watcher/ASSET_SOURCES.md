# 河谷巡行者

风化大衣、双层披肩、兜帽、围巾、皮带、行囊、靴子及提灯在本项目中使用 Blender 建模。提灯玻璃的火光贴图为本项目绘制。模型沿用原有 22 根骨骼、逆绑定矩阵以及 Idle、Walk、Run 三个原地循环。

兜帽内的面部取自 MakeHuman 的 CC0 人体基础网格，保留原有面部拓扑和双眼。布料与皮具复用本目录中 Poly Haven 的 CC0 Rough Linen 和 Brown Leather 法线贴图。底色和粗糙度贴图由本目录既有的衣料和皮带纹理调制，与顶点染色一起打包在 GLB 内。

- [MakeHuman 基础网格与 CC0 声明](https://github.com/makehumancommunity/makehuman/blob/master/makehuman/data/3dobjs/base.obj)
- [Rough Linen](https://polyhaven.com/a/rough_linen)
- [Brown Leather](https://polyhaven.com/a/brown_leather)

河谷地面走跑使用卡内基梅隆大学 Graphics Lab 的真人动捕。行走取自 16_15，奔跑取自 09_11。两个循环已重定向到巡行者骨架，提灯手的摆幅经过收敛。重定向后的循环存放在 `tools/valley/watcher_mocap.tres`。运行 `tools/valley/bake_watcher_strides.gd` 会根据角色步幅重新生成八方向动画。该动捕数据库由 NSF Grant #0196217 支持。[CMU Graphics Lab Motion Capture Database](https://mocap.cs.cmu.edu/) · [行走原始数据](https://mocap.cs.cmu.edu/subjects/16/16_15.amc) · [奔跑原始数据](https://mocap.cs.cmu.edu/subjects/09/09_11.amc)

地面步态和战斗沿用上述工作区素材。Idle 来自角色 GLB，Wade、战斗和交互动作来自本项目的 `watcher_actions.tres`。24 条派生步幅存放在 `directional_strides.res`。烘焙保留走跑的上身摆动和摆动腿的靴尖角度，按实际位移重新求解支撑腿、侧移步宽和涉水提脚曲线。

## 自由攀爬与撑缘翻越动捕

两段动作取自 Carnegie Mellon University Graphics Lab Motion Capture Database，采集由 NSF Grant #0196217 支持。使用条款为 CMU 数据库公开授权，允许复制、修改和再分发。游戏随附重定向后的动作资源。[数据库及资助说明](https://mocap.cs.cmu.edu/) · [CMU 使用条款（How can I use this data?）](https://mocap.cs.cmu.edu/faqs.php)

| 游戏动作 | CMU 记录 | 原始素材 | 取样范围（原始帧号，从 1 开始，含首尾） |
| --- | --- | --- | --- |
| 贴壁攀爬 `climb.res` | Subject 13 / Trial 33，爬梯 | [试次目录](https://mocap.cs.cmu.edu/search.php?subjectnumber=13) · [13.asf 骨架](https://mocap.cs.cmu.edu/subjects/13/13.asf) · [13_33.amc 动作](https://mocap.cs.cmu.edu/subjects/13/13_33.amc) | 265–553，2.40 秒的交替上升，末尾 0.24 秒收拢到循环起始姿态 |
| 撑缘翻越 `mantle.res` | Subject 01 / Trial 12，游乐器械攀爬、引体、悬坐和下降 | [试次目录](https://mocap.cs.cmu.edu/search.php?subjectnumber=1) · [01.asf 骨架](https://mocap.cs.cmu.edu/subjects/01/01.asf) · [01_12.amc 动作](https://mocap.cs.cmu.edu/subjects/01/01_12.amc) | 1771–2071，2.50 秒的攀上、撑身片段，游戏按实测台高推进播放 |

在项目根目录执行以下命令，可以从原始数据重新烘焙两段动作。运行时直接加载本目录的 `climb.res` 和 `mantle.res`。

```sh
capture_dir="$(mktemp -d)"
for subject in 13 01; do
  curl -fLsS "https://mocap.cs.cmu.edu/subjects/$subject/$subject.asf" -o "$capture_dir/$subject.asf"
done
for trial in 13_33 01_12; do
  curl -fLsS "https://mocap.cs.cmu.edu/subjects/${trial%_*}/$trial.amc" -o "$capture_dir/$trial.amc"
done
/Users/tanglei/Desktop/godot/Godot_mono.app/Contents/MacOS/Godot \
  --headless --path . --script res://tools/valley/bake_watcher_climbing.gd -- "$capture_dir"
```

适配器按 ASF 的层级、关节轴和自由度还原 120 Hz AMC 旋转，将人物朝向对齐 +Z，并用巡行者的手臂角度和站距生成参考姿势。它调用 `retarget_watcher.gd` 的 `retarget()`，以 60 Hz 将 19 根人体骨骼的旋转映射到 22 骨巡行者，另写一条按腿长缩放的髋平移轨道。髋部保留局部重心摆动，净平移及净升高由游戏胶囊驱动。提灯和两根衣摆骨骼继承现有骨架动作。四肢在重定向姿态上根据墙面、台缘与落脚面做 Two-Bone IK。

## 导入一段攀爬动作

1. 将有使用授权的源模型及动画导入 Godot，并在本文件登记作者、原始链接、许可证和使用的片段名。工具读取含一个 Skeleton3D 和一个 AnimationPlayer 的场景。源角色和巡行者使用 Y 向上的坐标，巡行者面向 +Z。
2. 编写 JSON 映射。左侧是巡行者骨名，右侧是源骨名。以下是单手抓缘的示例。双手动作补上左臂链，全身动作另补髋、脊柱、腿和脚。工具只输出映射中的骨骼，未映射的通道可继续播放当前步态。

   ```json
   {
     "bones": {
       "Shoulder.R": "RightShoulder",
       "Arm.R": "RightUpperArm",
       "Fore.R": "RightLowerArm",
       "Hand.R": "RightHand"
     },
     "yaw_degrees": 0
   }
   ```

3. 在项目根目录运行下列命令。将示例路径和 `Climb` 替换为实际的源场景、AnimationPlayer 片段名和目标路径。工具以 60 Hz 采样，将源骨骼相对参考姿态的全局旋转变化转换到目标父骨骼空间，输出一个可直接加载的 Godot Animation。

   ```sh
   GODOT=/Users/tanglei/Desktop/godot/Godot_mono.app/Contents/MacOS/Godot
   "$GODOT" --headless --path . --script res://tools/valley/retarget_watcher.gd -- \
     res://art/climb.glb Climb res://art/climb_map.json res://art/watcher_climb.tres
   ```

   `yaw_degrees` 校正源角色的朝向。两者的静置肢体张角有差异时，在源模型上准备与巡行者静置姿态一致的参考帧，用 JSON 的 `reference_clip` 和 `reference_time` 指定片段和秒数。映射 Hips 会输出髋平移，并移除水平净位移，保留重心摆动。另映射 Foot.L 会按参考姿态中的髋脚距离自动换算单位，也可指定 `hip_scale`。翻越位移由控制器驱动时，设 `strip_vertical_travel` 为 true 可同时移除净升高。

4. 在现有动作控制器中，先设置动作时间和 IK 权重，再按原调用顺序执行 `present_pose(delta)`。下例中的 `ledge_grip` 是 Hand.R 骨骼期望的世界空间 Transform3D，包含手腕朝向。`reach_weight` 随接触窗口从 0 升到 1，松手时再降到 0。Hand.L、Foot.L 和 Foot.R 使用相同接口，适合双手抓缘或单脚迈高阶。

   ```gdscript
   const CLIMB := preload("res://art/watcher_climb.tres")

   func sample_climb(seconds: float, ledge_grip: Transform3D, reach_weight: float) -> void:
       figure.set_traversal_action(CLIMB, seconds)
       figure.set_limb_target(&"Hand.R", ledge_grip, reach_weight)

   func finish_climb() -> void:
       figure.set_limb_target(&"Hand.R", Transform3D.IDENTITY, 0.0)
       figure.set_traversal_action(null)
   ```

   片段采样可以由翻越进度驱动。碰撞、根节点位移和可达边缘判定由移动控制器负责。IK 将超出可达距离的末端限制在肢体长度内。Hand.R 和 Lamp 的 BoneAttachment3D 会跟随最终姿态。

## 重新烘焙方向步幅

源片段应覆盖同一只脚连续两次落地之间的完整周期，左脚的支撑中点在周期的 25%，右脚在 75%。在源素材中裁切、对齐循环后，可用同一工具重定向。默认命令使用项目里的 Walk、Run 和 Wade。命令行可覆盖其中任一片段，并用 `output` 写到另一个 AnimationLibrary，便于比较。

```sh
"$GODOT" --headless --path . --script res://tools/valley/bake_watcher_strides.gd
"$GODOT" --headless --path . --script res://tools/valley/bake_watcher_strides.gd -- \
  Walk=res://art/new_walk.tres output=res://art/preview_strides.res
```

每个方向包含 96 个等分采样和闭环末帧。资源上的 `cycle_distance_m`、`support_fraction`、`ankle_centers` 分别用于按距离推进步相、识别支撑段、修正八方向之间的偏角。运行 `tests/valley_directional_strides.gd` 检查防滑和收步，再运行 `tests/valley_watcher_pose.gd` 检查姿态过渡、斜坡、台阶和四肢挂点。

extends Resource
## 主角姿势在游戏运行时读取。步幅在重新烘焙动画库时读取。

@export_group("提灯与持剑")
## 左腕相对于左肩的偏移，单位为米。+X 为角色左侧，+Y 向上，+Z 向前。
@export var lantern_offset := Vector3(.14, -.34, .22)
## 剑手相对原始握姿可弯曲的最大角度。
@export_range(0.0, 90.0, 1.0, "degrees") var wrist_limit := 47.0
## 站定持剑时，前脚向前、后脚向后各错开多少米。
@export_range(0.0, .20, .005, "suffix:m") var guard_stagger := .105

@export_group("移动姿势")
## 移动时额外的上身前倾角度，负角度向后倾。
@export_range(-15.0, 25.0, 1.0, "degrees") var travel_lean := 0.0

@export_group("烘焙步态")
## 慢步完整周期（同一只脚两次落地）的前进距离。
@export_range(.9, 1.8, .01, "suffix:m") var step_distance := 1.45
## 冲刺完整周期的前进距离。
@export_range(2.6, 3.8, .01, "suffix:m") var sprint_distance := 3.30
## 常速移动时，慢步与跑步动捕的混合比例。
@export_range(0.0, 1.0, .01) var jog_mix := .58

# 《长夜守望者》开场制作工程

用 Blender 5.2.2 打开 [The_Long_Watch.blend](edit/The_Long_Watch.blend)。时间线为 1920×1200、24 fps，共 1803 帧（75.125 秒）。第 1692 帧从老人说到 *Long* 开始显出金字，第 1751 帧显稳，第 1767 帧进入开始提示。Blender 从 1 起算，[分镜数据](edit/sequence.json) 从 0 起算。

## 从哪个文件开始

| 工作 | 源文件 |
| --- | --- |
| 改节奏、换镜头、调字幕或声音 | 剪辑工程中的 **01 Layered edit**。镜头底片、字卡中英文、运动镜头字幕、片名金字、泛光、中文片名、操作提示和三条声音可分别调节。[分镜与台词](edit/分镜与台词.md) |
| 与上线版对画面 | 同一工程中的 **02 Locked picture**。逐镜头保留已合成的定稿，包括原版字迹的显影。分层剪辑中的字卡默认用透明度曲线显现，两条时间线可在同一帧交叉比对。 |
| 重拍两幅石壁 | [巨人南下](valley_chronicle/migration.blend)、[水门之战](valley_chronicle/floodgate.blend)。相机与灯光在场景中；[壁画源图](art/murals)有墨线、颜色、表面纹理和高度场。旧三联的三幅线稿及边饰在 [triptych](art/triptych)。 |
| 重拍雪堡与围栏 | [失守的雪堡](valley_chronicle/northern_postern.blend)、[角色库](valley_chronicle/actors.blend)、[无人围栏](valley_chronicle/west_road_empty.blend)。[雪与黑白显影](capture/snow_and_reveal.py)用于后期。 |
| 重拍银币、巨骨、城墙和片名营地 | 银币从 [watch_coin.blend](watch_coin.blend) 开始，模具和纹章在 [art/coin](art/coin)。巨骨与城墙用 [Godot 机位脚本](capture/cameras.gd) 拍项目地形。营地用 [游戏实景采集脚本](capture/clean_capture.gd)。 |
| 改字和片名 | 字卡文案和字幕时码在 [copy.json](edit/copy.json)。修改字卡后运行 `python3 design/cinematics/edit/render_type.py` 重排中英文。需要 Pillow、NumPy。中文默认用 macOS 宋体，其他系统可通过 `WATCH_CJK_FONT` 和 `WATCH_CJK_FACE` 指定字体文件及字面索引。直接渲染已有剪辑使用已排版字层。[底纹和花角](art/cards)、[片名矢量轮廓与发光层](art/title)、[最终画面字层](edit/layers)可独立取用。 |
| 调声音 | [最终声音](opening_sound/final)有老人独白、配乐环境拟音、近景飞雪三条同步音轨。各版原始乐器、动作、环境分轨及旁白素材在 [opening_sound](opening_sound)。 |
| 找美术原图 | [参考图](art/references)、[概念画](art/concepts)、[壁画设计稿](art/mural_studies)、[插画原稿](opening_illustrations)。顶层其他 Blender 文件保留早期场景和构图。 |

## 试渲染

在仓库根目录执行。第一条渲染雪堡的三维场景；第二条渲染已剪辑的片名段画面。改完三维机位后，可在剪辑工程中替换同名镜头底片。预剪底片位于 `edit/media`，定稿逐镜素材位于 `edit/conform`。

```sh
mkdir -p /tmp/long-watch-render
blender -b design/cinematics/valley_chronicle/northern_postern.blend -o '/tmp/long-watch-render/fort-####' -F PNG -f 72
blender -b design/cinematics/edit/The_Long_Watch.blend -S '01 Layered edit' -o '/tmp/long-watch-render/title-####' -F PNG -f 1732
```

要试拍游戏地形，在有图形渲染器的完整 Godot 项目检出中运行以下命令。首次导入项目资源后，`PROOF=1` 会输出两处机位各四种布光的小样；去掉它，按定稿灯位输出两段逐帧图像。

```sh
mkdir -p /tmp/long-watch-render/valley
PROOF=1 CINE_OUT=/tmp/long-watch-render/valley KING_LIGHT=3 GATE_LIGHT=2 godot --path . --fixed-fps 24 --script "$PWD/design/cinematics/capture/cameras.gd"
```

整个制作目录带有 `.gdignore`。Godot 启动时先播放独立银币循环，河谷准备好后才开始序章时钟。镜头使用 `edit/media` 中的无字幕底片，中文字幕、四张字卡和金色片名由引擎叠加。最终营地来自游戏相机。

在仓库根目录运行 `python3 design/cinematics/edit/build_game_picture.py` 可重编码 1920×1200、24 fps 的银币和无字幕序章，需要带 libtheora 和 libvorbis 的 FFmpeg，可通过 `FFMPEG` 指定路径。三条最终音轨在原帧号混合。字卡和片名对应的视频时段保留空画面，使旁白跨过每个切点。运行 `python3 design/cinematics/edit/build_game_letters.py` 可从独立字层、暗纹纸面和逐镜定稿重新生成 Godot 资源，需要 Pillow、NumPy 和 OpenCV。每个字卡时间贴图的三个通道分别记录原版笔画达到 10%、50% 和 90% 墨色的帧时刻。

重新生成时间线可用 `blender -b --python design/cinematics/edit/build_edit.py`，该命令会覆盖同目录的剪辑工程。

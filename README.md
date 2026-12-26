# nova-lottery

「NOVA · 星耀盛典」是一款使用 Godot 制作的离线互动抽奖演示。预览视频由 Git LFS 管理，克隆后可运行 `git lfs pull` 下载视频。运行抽奖程序无需下载视频。

双击 [NOVA.cmd](NOVA.cmd) 进入互动版。也可以在 Godot 中打开 [project.godot](project.godot)，按 F5 运行。项目使用系统中文字体，能在本机离线运行。启动脚本需要在 PATH 中找到 `godot.exe`。已在 Windows、Godot 4.8、Forward+ 和 RTX 3050 上实测。

[新版羽翼演示](preview/NOVA-Wings.mp4) · [白金双翼](preview/wing-UR-open.png) · [赤金六翼](preview/wing-SP-open.png) · [中奖收藏](preview/nova-wall.png) · [同角色四档对比](preview/nova-compare.png)

**本演示含高速镜头、短时强光和镜头震动。** 首次启动需要编译着色器和生成员工卡图集。

## 快速体验

- 按左右方向键选择奖项。按一次空格开始穿梭，再按一次空格锁定人选。卡片飞入黑洞后以卡背朝向观众飞出，翻面才揭晓姓名。开奖结束后再按空格回到待机页。回车和屏幕下方按钮也可以操作。
- 在待机页按 **G** 打开闪卡图鉴。滚轮或 Tab 切换 12 组形象，悬停并移动鼠标可观察倾斜、立绘视差和镭射反光。左键选定奖项，不会指定获奖人或改变员工形象。
- 在图鉴里**右键点击一张卡**，并排预览该角色的四种卡面及演出时长。滚轮切换角色，右键返回。也可使用 C 键或右上角的「对比四档」按钮。未指向卡片时，默认展示当前奖项栏的角色。
- 待机或开奖结束后按 **H** 查看本场中奖收藏。左右方向键或滚轮翻页，每页四张。单击卡片放大，此时可切换同页的获奖人。再次点击可缩回，H 关闭收藏。
- 主界面按 **M** 切换音效，**F11** 切换全屏。Esc 逐级返回，主界面下可退出全屏。

## 员工与角色

程序默认使用 1,000 位虚拟员工。如需体验自己的名单，将 [示例文件](employees.example.csv) 复制到项目根目录，命名为 `employees.csv`，用 UTF-8 保存并重新启动。使用 Excel 编辑时请把工号列设为文本，以保留开头的零。支持 1 至 1,024 人。

| 表头 | 内容 |
| --- | --- |
| 工号 | 必填，作为唯一标识，不允许重复 |
| 姓名 | 必填，显示在员工卡和中奖卡上 |
| 部门 | 可选，显示在中奖卡的姓名下方 |
| 性别 | 可选，填男或女可限定角色范围，留空时可分配任意角色 |
| 角色编号 | 可选，填写 [编号图](preview/roles.png) 中的 01 至 48。填写性别时，两项须匹配 |

不指定编号时，程序按工号和可选的性别稳定分配角色。角色库共 48 位，男女各 24 位，分为星舰领航、星域骑士、天穹神话三个系列。多个工号可以使用同一个角色。想给特定员工固定形象，直接指定编号即可。

星轨、穿梭和锁定镜头裁取同一张原画的头像。中奖立绘和收藏卡沿用这张原画，保留脸、发型和服饰。四档奖项共用同一个奖池，角色、性别和图鉴操作均不参与抽取。每次抽一人，同场获奖工号从后续抽取中移除。名单格式错误会显示错误提示并暂停抽奖。

**使用范围**　中奖记录保存在内存中，退出即清空。此 Demo 没有断电恢复、存档或审计功能。真实名单属于本地明文文件，已在 `.gitignore` 中排除 `employees.csv`。请勿随项目分发名单或包含个人信息的录屏。以下自动演示和回归测试始终用虚拟名单。

## 开奖演出

时长从按下揭晓键开始计算，到卡面稳定为止。此前的穿梭时长由主持人控制。

| 奖项 | 时长 | 画面 |
| --- | --- | --- |
| [SR 三等奖](preview/nova-SR.png) | 2.0 秒 | 冰蓝星环、短促光浪、快速翻面 |
| [SSR 二等奖](preview/nova-SSR.png) | 3.5 秒 | 紫电裂隙、飞散晶体、侧向入场 |
| [UR 一等奖](preview/wing-UR-open.png) | 5.0 秒 | 金色光柱、白金双翼舒展、环绕慢镜头 |
| [SP 特等奖](preview/wing-SP-open.png) | 8.6 秒 | 黑洞吞没、双重心跳、三对赤金羽翼依次展开、皇冠与金色姓名聚合 |

在一等奖或特等奖开奖后，把鼠标移入卡面，羽翼会轻振一次。移动鼠标时，翼尖会稍后跟上卡牌的倾斜动作。点击「下一轮」可看到羽翼随卡牌向后收起。

## 原画与实现

12 张原创透明角色图集使用内置 imagegen 生成。程序每次读取同一组本地素材，运行中无需生成图片或上传名单。以下为使用的提示词。

| 系列 | 首组 | 其余三组 |
| --- | --- | --- |
| 星舰领航 | [领航原始提示词](art/navigators-prompt.txt) | [领航扩展提示词](art/navigators-extra-prompts.txt) |
| 星域骑士 | [骑士原始提示词](art/knights-prompt.txt) | [骑士扩展提示词](art/knights-extra-prompts.txt) |
| 天穹神话 | [神话原始提示词](art/myths-prompt.txt) | [神话扩展提示词](art/myths-extra-prompts.txt) |

- `scripts/portraits.gd` 管理图集、角色编号和头像裁切。`draw_pool.gd` 读取名单、抽取和记录结果。
- `scripts/stage.gd` 编排输入与镜头。`grades.gd` 设置节奏、主色和慢动作倍率。`regalia.gd` 通过相机坐标把羽翼附在飞出的卡背，响应鼠标移入和退场。
- `scripts/flight_feathers.gd` 生成带弧度的飞羽与覆羽网格。`shaders/plume.gdshader` 控制关节、羽尖滞后和羽片光泽。`shaders/downdraft.gdshader` 绘制飘羽和星尘。
- `scripts/galaxy.gd`、`badges.gd`、`tunnel.gd`、`crystals.gd` 和 `shaders/` 绘制星轨、吸积盘、穿梭与爆发。
- `scripts/collection.gd`、`relic.gd` 和 `hud.gd` 实现翻面、镭射卡、图鉴和收藏墙。`sound.gd` 在本地合成音效。

## 复验

在项目根目录依次运行以下命令。第一条自动连抽四档并展示收藏与同角色对比，按 Esc 可提前退出。第二条检查 192 种角色与奖项组合、CSV 校验、视差、穿梭、翻面时机、连按保护、收藏和 1,000 个工号的唯一性。第三条刷新角色编号图。

```powershell
godot_console --path . -- --demo
godot_console --path . --fixed-fps 24 --script tests/flow.gd
godot_console --path . --script tests/cast_index.gd
```

自动演示命令末尾加 `--stills` 可刷新 `preview/nova-*.png`。四名获奖人将随机变化。

要单独检查新版羽翼，可执行下方命令。它使用虚拟名单演示一等奖和特等奖，检查翻面、鼠标轻振和退场。加上 `--stills` 可保存两组各八张关键帧到 `preview/wing-*.png`。

```powershell
godot_console --path . --fixed-fps 60 --script tests/wings.gd -- --stills
```

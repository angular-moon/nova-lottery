# ![NOVA · 星耀盛典](preview/nova-banner.svg)

<p align="center">
  <strong>年会、校园活动与聚会的现场抽奖工具</strong>
</p>
<p align="center">
  <a href="#下载与试用"><strong>下载客户端</strong></a> &nbsp;·&nbsp; <a href="https://nova.angular-moon.com/">网页版试用</a> &nbsp;·&nbsp; <a href="docs/README.md">使用手册</a>
</p>

> **正式活动推荐使用客户端，现场体验优于网页版。** 桌面版支持投影分屏和手机遥控，主持人用手机开奖，观众只看到舞台画面。Android 客户端可独立离线抽奖。

## 桌面版实机演示

**2 分钟** · 1080p 60fps · [原片](preview/NOVA-Guide.mp4) · [跳到主题短片](#角色主题对比)

「星光派对」来了 36 位嘉宾，谁能带走首轮的 4 副无线耳机？跟着主持人导入名单、设置奖项、彩排、开奖，最后导出中奖明细。两段视频都有中文字幕，打开声音可听普通话讲解。

https://github.com/user-attachments/assets/9a3d1038-203d-4d66-9a3a-bf716c2cdfc4

## 角色主题对比

**30 秒** · 1080p 60fps · [原片](preview/NOVA-Themes.mp4) · [59 套人界篇造型](preview/fanren-roles.jpg)

从 NOVA 原版切换到[凡人修仙传 · 人界篇](docs/fanren.md)，翻看闪卡图鉴，欣赏特等奖的青竹蜂云剑阵。片尾并排展示同一位嘉宾的两种造型。切换主题不改变名单和中奖概率。

https://github.com/user-attachments/assets/ec562f51-05f7-4454-96d7-65301558e61f

## 下载与试用

| 客户端 | 启动方式 |
| --- | --- |
| [Windows x64](https://github.com/angular-moon/nova-lottery/releases/latest/download/NOVA-Windows-x64.zip) | 解压后双击 `NOVA.exe` |
| [macOS 通用版](https://github.com/angular-moon/nova-lottery/releases/latest/download/NOVA-macOS-Universal.zip) | 解压后打开 `NOVA.app`，支持 Apple 芯片和 Intel 处理器 |
| [Linux x64](https://github.com/angular-moon/nova-lottery/releases/latest/download/NOVA-Linux-x64.zip) | 在解压目录运行 `./NOVA.x86_64` |
| [Android APK](https://github.com/angular-moon/nova-lottery/releases/latest/download/NOVA.apk) | 在 Android 7.0 及以上的 64 位设备上[安装应用](tools/android/README.md) |

桌面客户端无需安装 Godot 或 Node.js。可在[发布页](https://github.com/angular-moon/nova-lottery/releases/latest)查看全部安装包和校验文件。

**想先试一轮？** 打开[电脑网页版](https://nova.angular-moon.com/pc/)或[手机网页版](https://nova.angular-moon.com/mobile/)，不填名单，直接点「进入彩排」。NOVA 会准备 1,000 位虚拟参与者，彩排不会写入正式记录。

各版本的名单和活动不会自动同步。网页存档保存在当前浏览器中，请使用同一设备、浏览器和网址。清除网站数据或卸载 Android 应用会删除对应存档，请及时导出中奖明细。

## 现场设置

在系统显示设置中选「扩展」，再到桌面版的[投影与遥控](docs/README.md#投影与遥控)中选择观众屏。只有一块屏幕时，可以用「单屏互动」直接操作。

| 主持人的导播台 | 观众看到的大屏 |
| :---: | :---: |
| <img src="preview/show-directing.png" width="640" alt="导播台显示舞台预览、剩余人数和下一轮按钮"> | <img src="preview/show-winning.png" width="640" alt="大屏展示四位虚拟嘉宾的中奖卡"> |

### 从准备到发奖

1. **导入名单**　新建活动，打开[名单库](docs/README.md#名单库)，导入 Excel、UTF-8 CSV 或 NOVA JSON。核对人数和同名人员，点「确认导入」保存，再点「选用」用于本场。
2. **设置奖项**　填写奖品和名额，每轮可揭晓 1 至 4 人。可按[标签](docs/README.md#品牌与参与范围)限定参与范围，例如只抽「星河组」里的「志愿者」。
3. **现场彩排**　接好投影和音响，点「进入彩排」。试播[音乐与音效](docs/README.md#音乐与音效)，确认台下看得清姓名，再按 <kbd>F2</kbd> 回到控制台。
4. **正式开奖**　点「创建正式活动」，核对后锁定名单和奖项。用 <kbd>←</kbd> <kbd>→</kbd> 选奖，按 <kbd>空格</kbd> 开始，再按一次锁定。揭晓后按 <kbd>空格</kbd> 确认并进入下一轮。
5. **核对发奖**　按 <kbd>H</kbd> 查看或收起中奖名单，按 <kbd>F2</kbd> 返回活动明细。导出 CSV，筛选状态为「有效」的记录后再发奖。请将真实名单、中奖明细和备份保存在仓库之外。

<details>
<summary>表格只有「姓名」一列，能直接导入吗？</summary>

从 v1.0.2 起，Excel 或 CSV 首行写「姓名」，下方每行填一个姓名或昵称即可。编号缺失或重复时会[自动补号](docs/README.md#参与者与角色)。遇到同名提示时，请核对行号，确认是不同参与者后再继续。使用旧版时，请按[示例 CSV](participants.example.csv)填写唯一编号。

</details>

**开奖中断怎么办？** 在原设备打开「历史活动」，载入原场并[重播已锁定轮次](docs/README.md#存档和中断处理)。获奖人和揭晓顺序保持不变。

### 主持人速查

- **手机遥控**　手机与电脑连入同一可信局域网，开启[手机遥控](docs/README.md#手机浏览器遥控桌面版)后扫码配对。电脑负责抽奖和存档。若想在 Android 上独立开奖，可[扫码接收电脑名单](docs/README.md#从电脑扫码接收)。
- **闪卡图鉴**　单屏互动待机时按 <kbd>G</kbd> 翻看[原版角色](preview/roles.png)或[人界篇图鉴](preview/fanren-gallery.png)，右键点卡片可对比同一角色的四档特效。
- **抽奖动画**　为每个奖项[单独选择动画](preview/desk-motion.png)，或沿用本场默认设置。待机时按 <kbd>A</kbd> 切换动画。[四种动画对比](preview/NOVA-Modes.mp4) · [多人揭晓](preview/NOVA-Orbit.mp4)
- **画质与声音**　单屏互动时点喇叭旁的[设置图标](preview/stage-settings.png)切换「原画」或「流畅」。讲话时按 <kbd>V</kbd> 压低音乐，按 <kbd>M</kbd> 一键静音。

[主持人操作单](docs/NOVA.txt) · [示例 CSV](participants.example.csv) · [舞台快捷键](docs/README.md#舞台快捷键) · [用 Excel 备份名单](docs/README.md#用-excel-修改或备份名单)

## 命令行

从源码运行时，用 Godot 4.8 打开 [project.godot](project.godot)，按 <kbd>F5</kbd>。另装 Node.js 20 或更高版本后，可在仓库根目录使用以下命令，无需安装 npm 依赖。

| 命令 | 用途 |
| --- | --- |
| `node nova.js` | 打开活动控制台 |
| `node nova.js demo` | 使用虚拟名单自动演示 |
| `node nova.js start web` | 启动 [PC 网页版](tools/web/README.md) |
| `node nova.js start mobile` | 启动[手机网页版](tools/mobile/README.md) |
| `node nova.js --help` | 查看全部命令和选项 |

首次[启动本地网页版](docs/build.md#启动网页版)时，缺少模板可加 `--fetch-template`。预览原片由 Git LFS 管理，克隆后可用 `git lfs pull` 获取，运行程序无需下载视频。

[贡献指南](CONTRIBUTING.md) · [构建与发布](docs/build.md) · [安全反馈](SECURITY.md)

## 许可

源码采用 [MIT 许可证](LICENSE)。内置音乐和音效由 Codex 生成，随 NOVA 免费发行。美术、音频和视频的使用说明见[素材清单](ASSET_LICENSES.md)和[第三方声明](THIRD_PARTY_NOTICES.md)。

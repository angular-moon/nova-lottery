# nova-lottery

「NOVA · 星耀盛典」是用 Godot 开发的离线年会抽奖程序，支持名单导入、彩排、投影分屏、手机遥控和中奖记录导出。

项目源码采用 [MIT 许可证](LICENSE)。内置音乐和音效的授权待确认，详见[素材与许可](ASSET_LICENSES.md)和[第三方声明](THIRD_PARTY_NOTICES.md)。参与开发请先阅读[贡献指南](CONTRIBUTING.md)和[安全问题反馈](SECURITY.md)。

现场版支持 Windows x64、Linux x64 和 macOS（Intel 与 Apple 芯片）。解压对应的 ZIP 即可运行。源码运行可用 Godot 4.8 打开 [project.godot](project.godot) 后按 F5。

## 命令行

安装 Node.js 20 或更高版本和 Godot 4.8，在项目根目录运行 [nova.js](nova.js)，无需安装 npm 依赖。CMD、PowerShell、Linux 和 macOS 终端使用相同的命令。

| 命令 | 用途 |
| --- | --- |
| `node nova.js` | 打开活动控制台，也可用 `start` 或 `run` |
| `node nova.js dev` | 打开活动控制台，保存项目文件后自动重启 Godot |
| `node nova.js demo` | 使用虚拟名单自动演示 |
| `node nova.js check` | 导入资源并检查脚本 |
| `node nova.js test` | 运行无界面回归测试 |
| `node nova.js test --with-display` | 追加窗口、现场流程和舞台动画测试 |
| `node --test tests/build.test.js tests/dev.test.js` | 离线检查开发模式、资源导入、打包和产物清理 |
| `node tools/check-project.js` | 检查文档链接、素材清单和文件格式 |
| `node nova.js build` | 打包当前系统的版本，也可用 `package` |
| `node nova.js build linux` | 指定目标平台，可选 `windows`、`linux` 或 `macos` |
| `node nova.js build all --fetch-template` | 首次下载并校验缺少的模板，一次生成三个平台的 ZIP |
| `node nova.js build all` | 使用已有模板离线构建三个版本 |
| `node nova.js --help` | 查看命令和选项 |

`dev` 监听根目录的 `project.godot`、场景和资源文件，以及 `scripts/`、`shaders/`、`art/`、`audio/` 下的脚本、着色器、图片和音频。连续保存会合并为一次重启，图片和音频变更会先重新导入。关闭 Godot 窗口后，下一次保存仍会启动程序。在终端按 **Ctrl+C** 可停止监听并关闭本次启动的 Godot。

**重启会丢失未保存的设置和抽奖进度。** 现场运行请使用 `node nova.js start`。

CLI 会搜索 PATH 和项目根目录，也会检查 Windows 的 WinGet 安装目录和 macOS 的 Applications 目录。可用环境变量 `GODOT_CONSOLE` 或 `--console` 指定 Godot 可执行文件。带空格的路径请加双引号，例如 `node nova.js check --console "D:\Godot Engine\Godot_v4.8-stable_win64_console.exe"`。旧选项 `-Console`、`-WithDisplay`、`-FetchTemplate` 仍可使用。

## 持续集成与自动发布

提交 PR 或推送到 `main` 时，[工作流](.github/workflows/release.yml) 会在 Windows、Linux 和 macOS 上运行只读检查。推送新标签还会触发打包，解压后验证首次抽取、重启恢复和导出。全部通过后，工作流会创建 GitHub Release，附上三个 ZIP 和 `SHA256SUMS.txt`。详见[发布步骤和失败处理](docs/build.md#github-release)。

## 项目文件

- `preview/` 保存正式预览图和视频。测试数据、审阅截图和日志分别写入 `.tmp/tests/`、`.tmp/review/` 和 `.tmp/logs/`。
- `build/` 只保留最近一次成功构建的发行包和对应目录。每次打包都会清理其他平台的旧产物，保留 `build/.cache/` 中的离线模板。需要三个平台的版本时请运行 `node nova.js build all`。
- `audio/` 根目录存放三首内置音乐，`audio/sfx/` 存放舞台立体声音效。本地音频原件放在 `audio/.originals/`，不提交也不打包。
- 仓库只保留[虚构示例名单](employees.example.csv)。请将真实名单、中奖明细和活动备份保存在项目目录之外。

## 现场设置

单屏抽奖时，点右上角喇叭左侧的[设置图标](preview/stage-settings.png)，在「舞台画质」中切换「原画」或「流畅」。抽奖中也能切换，当前轮次和声音保持不变。默认使用「原画」，低配置电脑可选「流畅」降低 3D 渲染分辨率。画质保存在本机，与「投影与遥控」共用。

在[奖项设置](preview/desk-setup.png)顶部选择「默认动画」，再按需为每个奖项[单独选择动画](preview/desk-motion.png)。切换奖项时自动使用对应动画，未指定的奖项跟随本场默认设置。[观看四种模式对比](preview/NOVA-Modes.mp4)。

待机时可打开单屏右上角的[现场设置](preview/stage-settings.png)临时切换动画，也可按 **A** 或 **Shift+A** 前后切换。导播台和手机保留「动画」按钮。

「品牌与待场」可设置品牌名、图标和开场文案。奖项支持增删、复用四种特效，并可按部门多选候选人。导播台按 F10 切换观众全屏。手机配对后可控制中奖名单翻页、待场、预览和全屏。

单击抽奖页右上角的**喇叭**或按 **M** 可一键静音，再次操作恢复。点喇叭左侧的**设置图标**，可分别开关音乐和音效、调节两路音量。导播台和手机也能操作。**B** 暂停或继续音乐，**+ / −** 调整音乐音量，**V** 切换人声优先。要试听、更换曲目或保存当前设置，请打开控制台的[「音乐与音效」](docs/README.md#音乐与音效)。

- [使用说明](docs/README.md) 包含活动设置、投影与遥控、存档恢复和测试方法。
- [主持人操作单](docs/NOVA.txt) 供现场彩排和开奖时查阅。
- [跨平台打包说明](docs/build.md) 介绍构建环境、命令和交付文件。

# nova-lottery

「NOVA · 星耀盛典」是一款用 Godot 开发的通用活动抽奖工具，适合朋友聚会、校园活动、社群互动和现场庆典。

桌面版、Android 应用、PC 网页版和手机网页版都可独立[编辑或导入名单](docs/README.md#参与者与角色)、设置奖项、彩排、开奖、恢复活动和导出结果。桌面版另支持投影分屏和手机遥控。

打开 [nova.angular-moon.com](https://nova.angular-moon.com/) 可自动进入对应的网页版，也可以直接访问[电脑版](https://nova.angular-moon.com/pc/)或[手机版](https://nova.angular-moon.com/mobile/)。活动保存在当前浏览器中。局域网扫码传名单请使用下表中的本机服务或桌面程序。

新建活动时可选择 NOVA 原版或[凡人修仙传 · 人界篇](docs/fanren.md)。凡人主题包含 [59 套角色造型](preview/fanren-roles.jpg)和特等奖青竹蜂云剑阵。主题只影响形象与演出，详见[素材使用说明](ASSET_LICENSES.md)。

项目源码采用 [MIT 许可证](LICENSE)。内置音乐和音效由 Codex 生成，随 NOVA 免费发行，详见[素材与许可](ASSET_LICENSES.md)和[第三方声明](THIRD_PARTY_NOTICES.md)。参与开发请先阅读[贡献指南](CONTRIBUTING.md)和[安全问题反馈](SECURITY.md)。

桌面版支持 Windows x64、Linux x64 和 macOS（Intel 与 Apple 芯片）。解压对应的 ZIP 即可运行。源码运行可用 Godot 4.8 打开 [project.godot](project.godot) 后按 F5。

| 使用场景 | 启动方式 |
| --- | --- |
| 现场大屏、投影或手机遥控 | 解压 Windows、Linux 或 macOS 发行包，运行桌面程序 |
| [Android 离线抽奖](tools/android/README.md) | 在 64 位 Android 手机上安装 `NOVA-Android.zip` 内的 `NOVA.apk`。可离线录入、导入文件和抽奖，也可在局域网内扫码接收电脑名单 |
| [PC 浏览器抽奖](tools/web/README.md) | 解压 `NOVA-Web.zip`，在目录内运行 `node serve.cjs`，在本机 Chrome 或 Edge 打开显示的地址 |
| [手机浏览器抽奖](tools/mobile/README.md) | 解压 `NOVA-Mobile.zip`，运行 `node serve.cjs --addresses`，再运行 `node serve.cjs 电脑私网IPv4`。用同网 Android Chrome 或 iPhone Safari 打开完整地址 |

两个网页版均可在 Windows 双击包内 CMD 启动，附带的静态服务需要 Node.js 20 或更新版本。网页版的正式活动保存在发起抽奖的浏览器中，请固定使用同一设备、浏览器和站点地址。Android 应用在手机内独立保存活动，卸载或清除数据会删除存档。各版本之间不自动同步，请及时导出明细。手机遥控模式下由桌面程序抽取和保存。

## 命令行

安装 Node.js 20 或更高版本和 Godot 4.8，在项目根目录运行 [nova.js](nova.js)，日常运行和构建无需安装 npm 依赖。浏览器回归测试另需 [Playwright Core 和浏览器](docs/build.md#浏览器回归测试)。CMD、PowerShell、Linux 和 macOS 终端使用相同的命令。

| 命令 | 用途 |
| --- | --- |
| `node nova.js` | 打开活动控制台，也可用 `start` 或 `run` |
| `node nova.js dev` | 打开活动控制台，保存项目文件后自动重启 Godot |
| `node nova.js demo` | 使用虚拟名单自动演示 |
| `node nova.js check` | 导入资源并检查脚本 |
| `node nova.js test` | 运行无界面回归测试 |
| `node nova.js test --with-display` | 追加窗口、现场流程和舞台动画测试 |
| `node nova.js test --with-display --group core` / `--group fanren` | 分开运行桌面常规测试（含无界面测试）和凡人主题窗口测试 |
| `node --test tests/build.test.js tests/dev.test.js tests/vercel.test.js tests/release-plan.test.js tests/release-version.test.js` | 离线检查开发模式、命令参数、打包、发布计划、版本规则和网页部署 |
| `node nova.js version` / `node nova.js version v1.0.2` | 用已登录的 GitHub CLI 查询下一个可用版本号，或[检查指定的发布标签](docs/build.md#检查版本号) |
| `node tools/check-project.js` | 检查文档链接、素材清单和文件格式 |
| `node nova.js build` | 打包当前系统的版本，也可用 `package` |
| `node nova.js build linux` | 指定目标平台，可选 `windows`、`linux`、`macos`、`web`、`mobile` 或 `android` |
| `node nova.js build desktop` | 一次导出三个桌面版本 |
| `node nova.js build android --fetch-template` | [配置 JDK 和 Android SDK](docs/build.md#android-应用) 后生成 `build/NOVA-Android/NOVA.apk` 和配套 ZIP |
| `node nova.js build all --fetch-template` | 首次准备模板、中文字体、字体许可和 Android 扫码依赖，生成六个 ZIP |
| `node nova.js build all` | 使用已有缓存离线构建六个版本，含 Android |
| `node nova.js start web` / `node nova.js start mobile` | [启动 PC 或手机网页版](docs/build.md#启动网页版)，包缺失、不完整或过期时自动重建。首次缺少缓存时加上 `--fetch-template` |
| `node nova.js serve web` | 启动已构建的 PC 网页版，默认仅本机 8765 端口 |
| `node nova.js serve mobile` | 在本机 8766 端口预览已构建的手机版 |
| `node nova.js serve mobile --addresses` | 列出可用私网 IPv4 地址 |
| `node nova.js serve mobile --host 192.168.1.20` | 把示例地址替换为本机私网地址，供同网手机访问 |
| `node nova.js test web` / `node nova.js test mobile` | 测试对应网页版的实际发行目录 |
| `node nova.js test android --with-display` | 在电脑上测试 Android 触控界面、存档、旋转和舞台重播 |
| `node nova.js test all --with-display` | 连续执行 Android 界面、桌面无界面、窗口和两套浏览器测试 |
| `node nova.js --help` | 查看命令和选项 |

`dev` 监听根目录的 `project.godot`、场景和资源文件，以及 `scripts/`、`shaders/`、`art/`、`audio/` 下的脚本、着色器、图片和音频。连续保存会合并为一次重启，图片和音频变更会先重新导入。关闭 Godot 窗口后，下一次保存仍会启动程序。在终端按 **Ctrl+C** 可停止监听并关闭本次启动的 Godot。

**重启会丢失未保存的设置和抽奖进度。** 现场运行请使用 `node nova.js start`。

CLI 会搜索 PATH 和项目根目录，也会检查 Windows 的 WinGet 安装目录和 macOS 的 Applications 目录。可用环境变量 `GODOT_CONSOLE` 或 `--console` 指定 Godot 可执行文件。带空格的路径请加双引号，例如 `node nova.js check --console "D:\Godot Engine\Godot_v4.8-stable_win64_console.exe"`。旧选项 `-Console`、`-WithDisplay`、`-FetchTemplate` 仍可使用。

## 持续集成与自动发布

**六端正式版和网页独立版共用一条递增的版本序列。** 例如，发布 `web-v1.0.1` 后，下一次修订可选 `v1.0.2` 或 `web-v1.0.2`，同一版本号只能发布到其中一个渠道。

在 **Actions → NOVA CI and release → Run workflow** 可选全部六端、单个平台、两个网页版、仅测试或仅检查版本号（`version`）。手动构建的包在 Actions 中保留 7 天，Android 使用测试签名。普通分支推送和 PR 不会触发[工作流](.github/workflows/release.yml)。

| 新标签示例 | GitHub Release | 更新网站 |
| --- | --- | --- |
| `v1.2.3` | 全部六端统一构建，包含六个 ZIP、正式签名的 `NOVA.apk` 和 `SHA256SUMS.txt`，标记为 Latest | 是 |
| `web-v1.2.4` | 独立发布 PC 和手机网页 ZIP 及校验清单，保留原有 Latest | 是 |
| `v1.3.0-rc.1` | 按相对于上个正式版的改动选择平台，范围不明确时构建六端，标记为预发布 | 否 |

其他标签不构建。正式版和网页独立版发布后，GitHub Actions 会把两个网页版一起[直接部署到 Vercel](docs/build.md#vercel-网页部署)。如需重新部署最近发布的网页版，在 `main` 上保留默认目标 `all` 并勾选仅重新部署选项。详见[构建选项和发布步骤](docs/build.md#github-release)。

## 项目文件

- `preview/` 保存正式预览图和视频。测试数据、审阅截图和日志分别写入 `.tmp/tests/`、`.tmp/review/` 和 `.tmp/logs/`。
- `build/` 中仅替换本次指定目标的目录和 ZIP，其他目标和 `build/.cache/` 得以保留。需要同一版本的六个包时请运行 `node nova.js build all`。
- `audio/` 根目录存放三首内置音乐，`audio/sfx/` 存放舞台立体声音效。本地音频原件放在 `audio/.originals/`，不提交也不打包。
- 仓库只保留[虚构示例名单](participants.example.csv)。请将真实名单、中奖明细和活动备份保存在项目目录之外。

## 现场设置

新建活动后，打开[名单库](docs/README.md#名单库)，点「下载模板」获取示例 CSV，或点「导入名单」选择 Excel、UTF-8 CSV 或 NOVA JSON 文件。桌面版和 PC 网页版也可直接拖入文件。核对预览后，点「确认导入」只保存到名单库。草稿为空且只有一份名单时，可点「导入并选用」直接用于本场。

手动添加参与者时，只填姓名或昵称即可自动编号。用表格导入时，请保留「编号」「姓名」两列表头，每人一个唯一编号。点「保存名单」并命名后，下次在「名单库」点「选用」即可复用。草稿已有参与者时需确认替换。各端支持[用 Excel 编辑或备份名单](docs/README.md#用-excel-修改或备份名单)，也可以导出 NOVA JSON。

每个奖项默认面向所有人，也可以[按标签设置参与范围](docs/README.md#品牌与参与范围)。例如，给参与者填写「星河组、志愿者」两个标签，就可以单独为星河组的志愿者开奖。匹配多个标签也只计一人。

电脑和手机连入同一可信局域网后，在电脑「名单库」点「扫码分享」生成二维码。在 Android 应用打开「名单库」→「扫码接收」，首次使用时允许相机权限。对准二维码，核对收到的名单后点「确认导入」。[扫码分享](docs/README.md#从电脑扫码接收)使用明文 HTTP，2 分钟内限领一次。

单屏抽奖时，点右上角喇叭左侧的[设置图标](preview/stage-settings.png)，在「舞台画质」中切换「原画」或「流畅」。抽奖中也能切换，当前轮次和声音保持不变。默认使用「原画」，低配置电脑可选「流畅」降低 3D 渲染分辨率。画质保存在本机，与「投影与遥控」共用。

在[奖项设置](preview/desk-setup.png)顶部选择「默认动画」，再按需为每个奖项[单独选择动画](preview/desk-motion.png)。切换奖项时自动使用对应动画，未指定的奖项跟随本场默认设置。[观看四种模式对比](preview/NOVA-Modes.mp4)。

待机时可打开单屏右上角的[现场设置](preview/stage-settings.png)临时切换动画，也可按 **A** 或 **Shift+A** 前后切换。导播台和手机保留「动画」按钮。

「品牌与待场」可设置品牌名、图标和开场文案。奖项支持增删，可复用四种特效。导播台按 F10 切换观众全屏。手机配对后可控制中奖名单翻页、待场、预览和全屏。

单击抽奖页右上角的**喇叭**或按 **M** 可一键静音，再次操作恢复。点喇叭左侧的**设置图标**，可分别开关音乐和音效、调节两路音量。导播台和手机也能操作。**B** 暂停或继续音乐，**+ / −** 调整音乐音量，**V** 切换人声优先。要试听、更换曲目或保存当前设置，请打开控制台的[「音乐与音效」](docs/README.md#音乐与音效)。

- [使用说明](docs/README.md) 包含活动设置、投影与遥控、存档恢复和测试方法。
- [主持人操作单](docs/NOVA.txt) 供现场彩排和开奖时查阅。
- [跨平台打包说明](docs/build.md) 介绍构建环境、命令和交付文件。

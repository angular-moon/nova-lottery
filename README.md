# nova-lottery

「NOVA · 星耀盛典」是一款用 Godot 开发的通用活动抽奖工具，适合朋友聚会、校园活动、社群互动和现场庆典。

桌面版、Android 应用、PC 网页版和手机网页版都可独立[编辑或导入名单](docs/README.md#参与者与角色)、设置奖项、彩排、开奖、恢复活动和导出结果。桌面版另支持投影分屏和手机遥控。

打开 [nova.angular-moon.com](https://nova.angular-moon.com/) 可自动进入对应的网页版，也可以直接访问[电脑版](https://nova.angular-moon.com/pc/)或[手机版](https://nova.angular-moon.com/mobile/)。活动保存在当前浏览器中。局域网扫码传名单请使用下表中的本机服务或桌面程序。

新建活动时可选择 NOVA 原版或[凡人修仙传 · 人界篇](docs/fanren.md)。凡人主题包含 [59 套角色造型](preview/fanren-roles.jpg)和特等奖青竹蜂云剑阵。主题只影响形象与演出，详见[素材使用说明](ASSET_LICENSES.md)。

项目源码采用 [MIT 许可证](LICENSE)。内置音乐和音效由 Codex 生成，随 NOVA 免费发行，详见[素材与许可](ASSET_LICENSES.md)和[第三方声明](THIRD_PARTY_NOTICES.md)。参与开发请先阅读[贡献指南](CONTRIBUTING.md)和[安全问题反馈](SECURITY.md)。

桌面版支持 Windows x64、Linux x64 和 macOS（Intel 与 Apple 芯片）。解压对应的 ZIP 即可运行。也可以用 Godot 4.8 打开 [project.godot](project.godot) 后按 F5，或[从命令行启动](#命令行)。

| 使用场景 | 启动方式 |
| --- | --- |
| 现场大屏、投影或手机遥控 | 解压 Windows、Linux 或 macOS 发行包，运行桌面程序 |
| [Android 离线抽奖](tools/android/README.md) | 在 64 位 Android 手机上安装 `NOVA-Android.zip` 内的 `NOVA.apk`。可离线录入、导入文件和抽奖，也可在局域网内扫码接收电脑名单 |
| [PC 浏览器抽奖](tools/web/README.md) | 解压 `NOVA-Web.zip`，在目录内运行 `node serve.cjs`，在本机 Chrome 或 Edge 打开显示的地址 |
| [手机浏览器抽奖](tools/mobile/README.md) | 解压 `NOVA-Mobile.zip`，运行 `node serve.cjs --addresses`，再运行 `node serve.cjs 电脑私网IPv4`。用同网 Android Chrome 或 iPhone Safari 打开完整地址 |

两个网页版均可在 Windows 双击包内 CMD 启动，附带的静态服务需要 Node.js 20 或更新版本。网页版的正式活动保存在发起抽奖的浏览器中，请固定使用同一设备、浏览器和站点地址。Android 应用在手机内独立保存活动，卸载或清除数据会删除存档。各版本之间不自动同步，请及时导出明细。手机遥控模式下由桌面程序抽取和保存。

## 现场设置

新建活动后，打开[名单库](docs/README.md#名单库)，点「下载模板」获取[示例 CSV](participants.example.csv)，或点「导入名单」选择 Excel、UTF-8 CSV 或 NOVA JSON 文件。桌面版和 PC 网页版也可直接拖入文件。核对预览后，点「确认导入」只保存到名单库。草稿为空且只有一份名单时，可点「导入并选用」直接用于本场。

请将真实名单、中奖明细和活动备份保存在项目目录之外。

手动添加参与者时，只填姓名或昵称即可自动编号。导入 Excel 或 CSV 时，首行只需写「姓名」，下方每行填一个姓名或昵称。「编号」列可省略，编号缺失或重复时会[自动补号](docs/README.md#参与者与角色)。同一份名单中有人同名时，请按提示核对姓名和行号，确认是不同参与者后再进入预览。

点「保存名单」并命名后，下次在「名单库」点「选用」即可复用。草稿已有参与者时需确认替换。各端支持[用 Excel 编辑或备份名单](docs/README.md#用-excel-修改或备份名单)，也可以导出 NOVA JSON。

每个奖项默认面向所有人，也可以[按标签设置参与范围](docs/README.md#品牌与参与范围)。例如，给参与者填写「星河组、志愿者」两个标签，就可以单独为星河组的志愿者开奖。匹配多个标签也只计一人。

电脑和手机连入同一可信局域网后，在电脑「名单库」点「扫码分享」生成二维码。在 Android 应用打开「名单库」→「扫码接收」，首次使用时允许相机权限。对准二维码，核对收到的名单后点「确认导入」。[扫码分享](docs/README.md#从电脑扫码接收)使用明文 HTTP，2 分钟内限领一次。

单屏抽奖时，点右上角喇叭左侧的[设置图标](preview/stage-settings.png)，在「舞台画质」中切换「原画」或「流畅」。抽奖中也能切换，当前轮次和声音保持不变。默认使用「原画」，低配置电脑可选「流畅」降低 3D 渲染分辨率。画质保存在本机，与「投影与遥控」共用。

在[奖项设置](preview/desk-setup.png)顶部选择「默认动画」，再按需为每个奖项[单独选择动画](preview/desk-motion.png)。切换奖项时自动使用对应动画，未指定的奖项跟随本场默认设置。[观看四种模式对比](preview/NOVA-Modes.mp4)。

待机时可打开单屏右上角的[现场设置](preview/stage-settings.png)临时切换动画，也可按 **A** 或 **Shift+A** 前后切换。导播台和手机保留「动画」按钮。

「品牌与待场」可设置品牌名、图标和开场文案。奖项支持增删，可复用四种特效。导播台按 F10 切换观众全屏。手机配对后可控制中奖名单翻页、待场、预览和全屏。

单击抽奖页右上角的**喇叭**或按 **M** 可一键静音，再次操作恢复。点喇叭左侧的**设置图标**，可分别开关音乐和音效、调节两路音量。导播台和手机也能操作。**B** 暂停或继续音乐，**+ / −** 调整音乐音量，**V** 切换人声优先。要试听、更换曲目或保存当前设置，请打开控制台的[「音乐与音效」](docs/README.md#音乐与音效)。

更多操作见[使用说明](docs/README.md)。现场彩排和开奖时可以直接查阅[主持人操作单](docs/NOVA.txt)。

## 命令行

安装 Godot 4.8 和 Node.js 20 或更高版本，在项目根目录运行以下命令，无需安装 npm 依赖。

| 命令 | 用途 |
| --- | --- |
| `node nova.js` | 打开活动控制台 |
| `node nova.js demo` | 用虚拟名单自动演示 |
| `node nova.js start web` / `node nova.js start mobile` | [启动 PC 或手机网页版](docs/build.md#启动网页版)，首次缺少模板时加上 `--fetch-template` |
| `node nova.js --help` | 查看全部命令和选项 |

开发与测试见[贡献指南](CONTRIBUTING.md#修改和验证)，打包和发布见[构建说明](docs/build.md)。

# 桌面版、网页版与 Android 应用构建

安装 Node.js 20 或更高版本和官方标准版 Godot 4.8 stable，在项目根目录运行命令。Windows、Linux 和 macOS 构建机都可以导出下表中的六个目标。Android 目标另需 JDK 17 和 Android SDK 36。桌面版使用系统中文字体。两个网页版附带静态服务和中文字体，提供服务的电脑需要 Node.js，手机仅需浏览器。

| 目标 | 构建命令 | 本地构建产物 | 解压后启动 |
| --- | --- | --- | --- |
| Windows x64 | `node nova.js build windows` | `build/NOVA-Windows-x64.zip` | 双击 `NOVA.exe` |
| Linux x64 | `node nova.js build linux` | `build/NOVA-Linux-x64.zip` | 在解压目录运行 `./NOVA.x86_64` |
| macOS 通用版 | `node nova.js build macos` | `build/NOVA-macOS-Universal.zip` | 在访达打开 `NOVA.app` |
| PC 网页版 | `node nova.js build web` | `build/NOVA-Web.zip` | `node serve.cjs`，打开本机 8765 端口的页面 |
| 手机网页版 | `node nova.js build mobile` | `build/NOVA-Mobile.zip` | `node serve.cjs --addresses` 查看地址，再运行 `node serve.cjs 电脑私网IPv4` |
| Android 应用 | `node nova.js build android` | `build/NOVA-Android.zip` | 在手机上安装 `NOVA.apk` |

`node nova.js build` 默认选择当前系统，`node nova.js build desktop` 一次生成三个桌面 ZIP，`node nova.js build all` 一次生成六个 ZIP。也可用 `package` 代替 `build`，用 `--target linux` 或 `--platform linux` 指定目标。只选一种方式指定目标。重复选项、空值或不适用于当前命令的选项会在构建前报错。命令找不到 Godot 时，用 `--console` 或环境变量 `GODOT_CONSOLE` 指定构建机上的编辑器可执行文件。Windows 优先使用 `*_console.exe`，macOS 可指定 `/Applications/Godot.app/Contents/MacOS/Godot`。

**每次构建只替换本次选中的平台。** 所有目标在临时目录导出、打包并校验完毕后，才替换各自的目录和 ZIP。未选中的平台仍保留原来的版本，交付前请核对版本。导出或检查失败时保留旧包，替换期间若文件被占用则回滚已移动的文件。请把自用文件放在发行目录之外，整个发行目录都会被替换。

首次构建会自动创建 `build/.cache/` 和空文件 `build/.gdignore`。后续构建会保留模板缓存，缺少标记文件时会自动补上。[Godot 只检查要忽略的目录里是否有这个文件](https://docs.godotengine.org/en/4.8/tutorials/best_practices/project_organization.html#ignoring-specific-folders)。根目录的 `.gitignore` 已忽略整个 `build/`，换机后无需手动创建或提交这些文件。

## 首次构建与离线复用

默认构建不联网。首次构建或缓存不全时，在命令末尾加 `--fetch-template`。下面的命令会准备模板、中文字体、字体许可和 Android 扫码依赖，并生成六个发行包。

```text
node nova.js build all --fetch-template
```

脚本先校验 `build/.cache/` 和本机 Godot 4.8 stable 已安装的发行模板。只下载缺少或校验失败的目标，按 HTTP Range 分块读取 [Godot 4.8 官方模板包](https://godotengine.org/download/archive/4.8-stable/)，分别核对压缩数据和解压文件的 SHA-256。校验通过后才写入缓存。若网络不支持分段下载，可用 Godot 编辑器安装同版本模板。两个网页版使用同一份单线程模板。Android 使用原生发行模板，与网页版共用经 SHA-256 校验的中文字体及许可。离线构建前，需先准备好下表中对应的文件。[Android 应用](#android-应用)还需缓存 ZXing Core。

| 缓存文件 | 下载量 |
| --- | --- |
| `windows_release_x86_64.exe` | 约 37 MB |
| `linux_release.x86_64` | 约 30 MB |
| `macos.zip` | 约 118 MB |
| `web_nothreads_release.zip` | 约 9.7 MB |
| `android_release.apk` | 约 102 MB |
| `NotoSansSC.ttf` 和 `NotoSansSC-OFL.txt` | 共约 18 MB |

## Android 应用

应用使用 Godot 预编译的 Android 发行模板，配有独立触控界面，与桌面版共用抽奖、存档、名单解析及舞台代码。包内包含 ARM64 和 x86_64 库，最低 Android 7.0（API 24），目标 API 36。建议在支持 Vulkan 的手机上使用。详见 [Android 操作说明](../tools/android/README.md)。

APK 声明 `android.permission.CAMERA` 和 `android.permission.INTERNET`。首次扫码时申请相机权限，识别过程在设备内完成，画面不上传。应用通过局域网 HTTP 从电脑接收一份名单，不自动同步名单或活动。录入、使用系统文件选择器导入本地文件和抽奖都可离线进行。

1. 安装完整的 JDK 17 并设置 `JAVA_HOME`。将 `ANDROID_HOME` 指向 Android SDK 根目录。使用 SDK Manager 安装 Command-line Tools（latest）、Platform Tools、Android SDK Platform 36 和 Build Tools 36.1.0。构建扫码组件会调用 JDK 的 `javac` 和 Build Tools 的 D8，无需重新编译 Godot 引擎。
2. 首次运行 `node nova.js build android --fetch-template`，除模板和字体外还会准备 ZXing Core 3.5.3，缓存到 `build/.cache/zxing-core-3.5.3.jar`。缓存齐备后可用 `node nova.js build android` 离线重建。脚本同时支持 `ANDROID_SDK_ROOT`、系统默认的 SDK 目录，以及在本仓库 `.tmp/android-tools/java` 和 `.tmp/android-tools/sdk` 下准备的便携环境。
3. 输出为 `build/NOVA-Android/NOVA.apk` 和 `build/NOVA-Android.zip`。构建会进行 16 KB 原生库对齐、签名、解压校验，并检查启动入口、架构、许可与权限。ZXing 许可证随包提供，APK 中的路径为 `assets/legal/ZXing-LICENSE.txt`。ZIP 内的 `BUILD.json` 标明包名、签名类型、版本号和 APK 摘要。

### 签名和更新

未提供签名配置时，工具首次构建会在 `build/.cache/android-local.keystore` 生成测试密钥，用于包名 `org.novalottery.app.local`。本地密钥使用公开测试口令，仅限测试。保留此文件才能用同一签名继续覆盖安装。请勿提交密钥、口令或带有个人数据的测试文件。

正式包名为 `org.novalottery.app`。请在构建进程的环境中提供下列变量，密钥库放在仓库之外。签名工具从环境变量读取口令。缺少任一必填值时构建会终止。

| 环境变量 | 用途 |
| --- | --- |
| `NOVA_ANDROID_KEYSTORE` | 正式密钥库路径 |
| `NOVA_ANDROID_ALIAS` | 签名密钥别名 |
| `NOVA_ANDROID_STORE_PASS` | 密钥库口令 |
| `NOVA_ANDROID_KEY_PASS` | 可选，默认使用密钥库口令 |
| `NOVA_ANDROID_VERSION_CODE` | 可选，1 至 2100000000 的整数。默认按主版本 × 1000000 + 次版本 × 1000 + 修订号生成，最低取 1 |

更新需沿用原包名和签名。正式发布时请保证版本号递增。手动构建和候选版使用临时测试密钥，跨次构建的测试包可能无法覆盖安装。测试版和正式版的存档相互独立。卸载或清除数据会删除活动，导出的 CSV 不能恢复存档。

### NOVA 正式签名

正式应用使用 `org.novalottery.app`，密钥别名为 `nova-release`。证书 SHA-256 指纹为 `19929561cda0d11e541c5f73f9ee4b634ebea041c6ed9b3359bff74ff4d22c78`。证书有效期至 2056 年 12 月。签名任务从 APK 读取实际证书并与 [构建脚本](../tools/android/build.js) 中固定的指纹比对，结果也写入 `BUILD.json`。

- GitHub 的 `android-release` 环境只允许匹配 `v*.*.*` 的标签。环境机密 `NOVA_ANDROID_KEYSTORE_B64` 保存 PKCS12 密钥库的 Base64 编码，`NOVA_ANDROID_STORE_PASS` 保存口令。仅签名步骤使用这些机密，密钥库临时文件在步骤退出时清理。请限制版本标签和工作流的写入权限。
- 创建密钥的 Windows 账号在 `%LOCALAPPDATA%\NOVA-Lottery\signing` 中保存 `nova-release.p12` 和 DPAPI 保护的 `nova-release.dpapi`。在干净的正式版本标签上，准备好模板、字体和 ZXing 缓存后，用 PowerShell 7 运行 `./tools/android/release.ps1`。常规 `node nova.js build android` 默认继续生成测试版。
- **异机备份**　DPAPI 口令依赖原 Windows 账号和系统。用 PowerShell 7 运行 `./tools/android/release.ps1 -BackupTo 'E:\NOVA-release-backup.p12'`，将示例路径换为仓库外安全介质上的新文件。按提示设置并复核独立口令，核对证书指纹，将口令与备份分开保管。更换构建机时可用备份和独立口令配置上面的签名变量。请勿把密钥、口令或备份上传到 Release。

### 验证 Android

- `node nova.js test android` 在临时项目测试名单库的 CSV、Excel 和 NOVA JSON 导入、预览和选用，以及粘贴表格、奖项配置、存档重载、作废和导出。需要前面构建缓存中的中文字体与许可，可由任一网页版的构建准备。该步骤无需 SDK 或连接手机。
- `node nova.js test android --with-display` 追加电脑端窗口测试，检查舞台取消、锁定重播、画质和横竖屏切换。
- 将 APK 传到目标手机安装。离线打开「名单库」，点「下载模板」保存 CSV，再用「导入名单」选取文件。用虚构名单检查「确认导入」仅入库、空草稿单份名单可「导入并选用」、已有参与者时选用需确认替换。再测试键盘、彩排和正式开奖。锁定并看到结果后，先不确认，关闭应用再从历史活动重播。核对人选与顺序，确认后导出 CSV 并检查参与者编号和标签。覆盖安装前后再核对历史活动。
- 在可信局域网内用电脑分享一份虚构名单。手机打开「名单库」→「扫码接收」，先拒绝相机权限并确认仍可从文件导入，再允许权限并扫码。核对预览和同名另存结果，确认退出扫码后相机关闭、已领取的二维码无法重用。

## 启动网页版

在仓库根目录执行 `node nova.js start web` 或 `node nova.js start mobile`，也可用 `run` 代替 `start`。启动时会检查对应的发行目录，并将当前源码、素材和构建脚本等文件的内容摘要与 `BUILD.json` 中的 `sourceHash` 比对。包缺失、不完整、没有摘要或摘要不一致时，只重新构建所选版本。构建成功后才启动服务，失败时保留旧包。

只有需要构建时才会调用 Godot，可用 `--console` 指定路径。默认离线构建，首次缺少模板或字体时加上 `--fetch-template`，例如 `node nova.js start web --fetch-template`。若要直接使用已有包，执行 `node nova.js serve web` 或 `node nova.js serve mobile`，跳过构建检查，无需 Godot。

默认仅监听本机回环地址。供同一可信网络的手机访问时，先执行 `node nova.js start mobile --addresses`，再用列出的实际网卡地址替换下方示例。`--addresses` 只列出地址，不会构建或启动服务。`serve mobile` 也支持 `--addresses` 和 `--host`。

```sh
node nova.js start mobile --host 192.168.1.20
```

请在手机上打开输出的完整地址。电脑仅提供静态文件，名单与抽奖记录保存在发起活动的浏览器中。按 Ctrl+C 关闭服务。独立脚本 `node tools/web/build.js` 和 `node tools/mobile/build.js` 仍可使用，等价于相应的 CLI 构建命令。参阅 [PC 网页版](../tools/web/README.md) 和 [手机网页版](../tools/mobile/README.md)。

## 交付与检查

- 每个平台在 `build/` 下生成 ZIP 和同名目录。请交付 ZIP，尤其从 Windows 导出 Linux 或 macOS 时，压缩包内记录了 Unix 执行权限。若 Linux 解压工具丢失权限，可在解压目录执行 `chmod +x NOVA.x86_64`。
- Windows 和 Linux 将 PCK 嵌入主程序。Windows 版未使用发行者证书签名，重建时会清理旧版的 `NOVA.pck`。macOS 的资源保留在应用包内，请勿拆分。通用版支持 Intel 和 Apple 芯片，使用 [Godot 内置临时签名](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html)，没有 Developer ID 签名和 Apple 公证，系统可能限制首次打开。
- 桌面 ZIP 附[主持人操作单](NOVA.txt)和程序生成的虚构示例名单 `participants.example.csv`，网页版 ZIP 附 `README.md`、静态服务器、Windows 启动脚本和字体许可。Android ZIP 附已签名的 APK、示例名单、说明、哈希和字体许可。六个版本均包含[源码 MIT 许可证](../LICENSE)、[素材清单](../ASSET_LICENSES.md)、[第三方声明](../THIRD_PARTY_NOTICES.md)和 `GODOT_NOTICES.txt`。请保留这些声明。内置音乐和音效由 Codex 生成，随 NOVA 免费发行，使用范围见素材清单。
- `BUILD.json` 记录目标平台、标签、完整提交号、工作区修改状态、引擎版本和存档格式。在桌面控制台的全屏按钮上悬停可查看构建标识。无 Git 信息时标记 `dev · source`，本地有改动时附加 `modified`。`v1.2.3`、`web-v1.2.3` 和 `v1.2.3-rc.1` 均把 `1.2.3` 写入应用版本字段，完整标签保留在构建标识中。无法解析版本号时使用 `0.0.0`。
- 脚本在 `.tmp/` 下创建独立项目，只复制项目配置、入口场景、脚本、着色器、窗口图标、12 张角色图集、音频总线、三首内置音乐和舞台音效。启动器和打包脚本共用 [资源清单](../tools/assets.js)，新增内置图集或音频时请同步更新。ZIP 从全新目录生成，排除真实名单、存档、自选曲目、自定义图片、测试文件和旧包内的其他文件。
- 三个桌面目标共用一次资源导入。两个网页版分别在隔离的临时工程中导入资源和检查脚本，手机版单独缩小贴图。每个 ZIP 生成后，脚本将其解压到临时目录，逐项比对文件摘要与构建信息。网页版还检查启动资源、许可、HTML 引用和 WASM、PCK 文件头。桌面版在系统和架构匹配时运行解压出的程序，否则由本机 Godot 加载解压出的 PCK。首次启动用示例名单在独立目录创建活动并锁定一名中奖者，第二次启动从历史活动恢复、确认并导出。脚本核对两次的活动编号、参与者编号、版本、待揭晓状态和 CSV。交叉导出的程序仍需在目标机实测。日志位于 `.tmp/logs/`。

执行 `node tools/check-project.js` 可检查文件格式、文档本地路径和素材清单。执行 `node --test tests/build.test.js tests/dev.test.js tests/vercel.test.js tests/release-plan.test.js tests/release-version.test.js` 可离线检查目标选择、参数校验、测试完成判定、构建标识、产物清理、缓存保留、模板下载、开发模式、发布计划、版本规则和网页部署。

桌面完整回归使用 `node nova.js test --with-display`。若只需复验 Linux 上的某一组测试，可使用 `node nova.js test --with-display --group core` 运行无界面测试和常规窗口测试，或使用 `node nova.js test --with-display --group fanren` 单独运行凡人主题窗口测试。

重新打包前请退出从输出目录打开的程序。换机时请单独备份活动存档与音乐设置。演出前用现场投影和音响设备检查画面比例、字体、遥控与音效。

## 浏览器回归测试

日常构建无需安装 Playwright。运行下列测试前，请先生成对应的网页发行包，并安装 Chrome。使用项目内的临时目录安装测试依赖，避免引入运行时依赖。

```sh
npm install --prefix .tmp/web-pc --no-audit --no-fund --ignore-scripts playwright-core@1.66.1
node .tmp/web-pc/node_modules/playwright-core/cli.js install webkit
node nova.js test web
node nova.js test mobile
```

`node nova.js test desktop` 与 `node nova.js test` 等效。用 `node nova.js test all --with-display` 依次运行 Android 触控界面、桌面无界面、桌面窗口、PC Chrome 和手机浏览器测试。去掉 `--with-display` 可跳过需要窗口的 Godot 测试。若要测试刚解压的 ZIP，可将 `NOVA_TEST_BUILD` 设为包含 `NOVA-Web/` 和 `NOVA-Mobile/` 的可信父目录，默认使用 `build/`。测试会运行包内的 `serve.cjs`。

浏览器测试使用隔离的用户配置和虚拟名单，覆盖锁定、重载、重播、确认、作废及 CSV 导出。手机版另在 Chrome 和 WebKit 模拟触控，测试横竖屏、千人彩排与四档揭晓。测试截图和导出表存放在 `.tmp/web-pc/`、`.tmp/mobile-test/`。实际手机的图形性能和声音仍需现场彩排。

## GitHub Release

### 手动构建与检查

在 **Actions → NOVA CI and release → Run workflow** 中选择分支和目标 `target`，保持仅重新部署选项未勾选。手动构建不创建 Release，也不更新网站。在本次运行的 **Artifacts** 下载测试包，保留期为 7 天。普通分支推送和 PR 不会自动运行检查，工作流也没有定时任务。

| 目标 | 检查与打包范围 |
| --- | --- |
| `all`（默认） | 六端完整检查和打包，Android 使用测试签名 |
| `windows`、`linux`、`macos`、`android` | 只构建所选应用，Android 使用测试签名 |
| `web`、`mobile`、`browsers` | 分别构建并测试 PC 网页版、手机网页版或两者 |
| `tests` | 项目检查、Node.js 测试、三个桌面系统的无界面测试、Linux 两组窗口测试和 Android 界面测试。跳过打包与浏览器测试 |
| `version` | 仅查询下一个可用版本号。可在 `version_tag` 填写完整标签进行预检，跳过构建和发布 |

**依赖缓存**　在默认分支 `main` 手动运行一次 `all`，后续标签构建即可复用默认分支缓存。工作流校验 Godot 编辑器、导出模板、字体和 ZXing 的 SHA-256，并缓存 Playwright 的 npm 下载和 WebKit。更新依赖后可再次运行 `all` 预热。缓存排除密钥、日志和发行包，每次按所选平台重新打包。

### 检查版本号

在仓库根目录用已登录的 GitHub CLI 查询远程标签和 Release。运行 `node nova.js version` 查看下一个可用版本号，或运行 `node nova.js version v1.0.2` 检查指定标签。两条命令都不会创建标签或发布版本。

- **六端正式版和网页独立版共用版本号。** 新版本须高于两个渠道已发布的最高版本，可以跳号。例如，发布 `web-v1.0.1` 后，下一次修订可选 `v1.0.2` 或 `web-v1.0.2`，二者只能选一个。未发布的远程标签和 Release 草稿只占用对应号码，不提高已发布的最高版本。
- **候选版按目标版本单独编号。** 目标版本须高于已发布的最高版本。`-rc.N` 中的 `N` 为无前导零的正整数，按同一目标版本递增。可以从 `v1.1.0-rc.1` 到 `v1.1.0-rc.2` 再发布 `v1.1.0`，期间仍可发布 `web-v1.0.2` 等修复版。
- 所有渠道统一遵循 [Android 版本码限制](#签名和更新)。三段数字均无前导零，范围为 `0.0.1` 至 `2100.0.0`，次版本和修订号各不超过 999。工具会自动进位，例如 `1.0.999` 之后提示 `1.1.0`。

### 推送发布标签

确认提交包含[工作流](../.github/workflows/release.yml)、构建脚本、测试和运行资源。选用下表中的一种新标签，更新或删除已有标签不会发布。

| 标签 | 发布内容 | 更新生产网站 |
| --- | --- | --- |
| `v1.2.3` | 统一重建六端，发布三个桌面 ZIP、两个网页 ZIP 和正式签名的 `NOVA.apk`，设为 GitHub Latest | 是 |
| `web-v1.2.4` | 独立发布 `NOVA-Desktop-Web.zip` 和 `NOVA-Mobile-Web.zip`，不替换 Latest | 是 |
| `v1.3.0-rc.1` | 按变更打包候选版，标为 Pre-release，不替换 Latest。若包含 Android，提供测试签名的 `NOVA-Android-Test.zip`，包名为 `org.novalottery.app.local` | 否 |
| 其他标签 | 不构建、不创建 Release | 否 |

GitHub 下载页用 `NOVA-Desktop-Web.zip` 表示电脑网页版，`NOVA-Mobile-Web.zip` 表示手机网页版。解压后的目录仍为 `NOVA-Web/` 和 `NOVA-Mobile/`。本地构建命令和输出路径见本文开头的表格。

Android 正式版只提供 `NOVA.apk`。本地构建和签名任务仍生成 `NOVA-Android.zip`，供发布前核验 APK、签名信息及校验值。应用内可查看许可声明。

以下命令发布正式版。请将示例标签替换为[预检通过](#检查版本号)的标签。若只发布网页，两行都使用网页标签，如 `web-v1.2.4`。

```text
git tag -a v1.2.3 -m "NOVA v1.2.3"
git push origin refs/tags/v1.2.3
```

**候选版按需构建**　[发布计划](../tools/release-plan.js)对比最近的六端正式版与候选提交。仅改 `tools/android/` 时可只构建 Android，仅改 `docs/NOVA.txt` 时构建三个桌面版。两个网页共用部分代码，字体配置和扫码许可也可能影响 Android。涉及通用资源、缺少基准或无法确认差异范围时，回退到六端构建。

### 检查与交付

1. 完整检查覆盖 Windows x64、Linux x64 和 macOS Apple 芯片。Linux 在独立运行器上用虚拟显示器并行运行 `core` 和 `fanren` 两组测试。每组 Godot 测试须在时限内以零状态退出，输出对应的 `NOVA_TEST_DONE` 标记，且日志中无引擎错误。macOS 生成通用版，自动启动测试使用 Apple 芯片。现场显卡、投影和音响仍需实测。
2. PC 网页版在 Windows 解压后用 Chrome 测试。手机网页版在 Linux 解压后用 WebKit 和 Chrome 测试触控操作。
3. 只有正式版在其他检查通过后进入隔离的 `android-release` 环境签名，校验 APK 的包名、证书、权限和对齐。签名或指纹验证失败会阻止发布。工作流从正式 Android ZIP 提取 `NOVA.apk` 并与签名任务的摘要比对。
4. 发布前验证本次所选 ZIP 的完整性，核对目标平台、标签、远程提交、存档格式和工作区状态。所有 Release 均附 `SHA256SUMS.txt` 和自动生成的发行说明。只有创建 Release 的任务需要 `contents: write` 权限。网页部署任务只读仓库，并用 `id-token: write` 申请短期身份凭据。

工作流在构建前和创建 Release 前各检查一次版本号。重号或版本回退会中止发布并提示下一个可用版本号。已推送的标签不会自动删除。若因临时网络问题失败，且尚未创建 Release，可在 Actions 中重跑原标签的失败任务。若需要修改源码，请提交修复并推送新标签。

## Vercel 网页部署

发布前请核对[素材许可](../ASSET_LICENSES.md)，包括角色图及参考素材的授权范围。两个网页 ZIP 会随 Release 公开，网站也会提供其中的运行资源。

1. 正式版和网页独立版共用同一生产站。GitHub Actions 的 `deploy` 任务按发布时间在两类 Release 中选择最近的一次，跳过草稿、所有预发布版和其他标签。它会核对标签指向的提交，并比对 GitHub 附件摘要与发布任务计算的 SHA-256。若已有更新的正式版或网页独立版，重跑旧任务会跳过部署。GitHub Latest 始终用于六端正式版。
2. [准备脚本](../tools/vercel/prepare.js)只把 [构建脚本](../tools/vercel/build.js)、[配置](../tools/vercel/vercel.json)、入口页和本次清单放入独立临时目录。工作流通过 [GitHub OIDC](https://vercel.com/docs/cli/oidc) 获取短期凭据，运行 Vercel CLI 直接部署到生产项目。无需关联 Git 仓库或保存个人令牌。
3. Vercel 按标签下载公开的 `NOVA-Desktop-Web.zip` 和 `NOVA-Mobile-Web.zip`，校验摘要、版本和运行资源，两端都通过才上线。重新部署旧版时也支持成对的 `NOVA-Web.zip` 和 `NOVA-Mobile.zip`，不能混用新旧文件名。构建失败时保留上一次成功的部署。
4. [主入口](https://nova.angular-moon.com/) 按设备跳转到 [PC](https://nova.angular-moon.com/pc/) 或[手机](https://nova.angular-moon.com/mobile/)。工作流核对 [deployment.json](https://nova.angular-moon.com/deployment.json) 中的运行编号和尝试次数，再检查两个入口下的 `BUILD.json`，确保域名已切换到本次部署。

**重试**　在 Actions 中重跑失败的部署任务。若已在 `main` 修复工作流，可在 **NOVA CI and release → Run workflow** 选择 `main`，保留默认目标 `all` 并勾选仅重新部署选项（`deploy_latest`）。此组合使用当前部署脚本和按上述规则选出的两份已发布网页包，跳过应用打包、签名和创建 Release。

手动重新部署会下载两个网页 ZIP，核对 GitHub 附件摘要、平台、标签和工作区状态。两份 `BUILD.json` 必须指向同一提交。若发布后有人移动过标签，工作流发出警告并沿用两份已验证发行包中的原始提交号。新标签自动发布仍严格要求标签、提交和发布包一致。

**重新配置站点**

- 在 Vercel 团队 `moons-projects-d2738899` 下使用 `nova-lottery` 项目，根目录设为 `tools/vercel`。保持 Git 自动部署关闭，清空 Ignored Build Step 中的分支条件。域名为 `nova.angular-moon.com`，在 Cloudflare 将 `nova` CNAME 指向 Vercel 提示的地址，代理状态选「仅 DNS」。
- 在 GitHub 的 `nova-production` 环境允许 `main` 分支和发布标签，设置环境变量 `VERCEL_ORG_ID` 和 `VERCEL_PROJECT_ID`，分别填入团队和项目 ID。
- 在 Vercel 的 [OIDC Policies](https://vercel.com/docs/cli/oidc-policies) 中为 Vercel CLI 创建仅限该项目的 `deploy` 策略。签发方为 `https://token.actions.githubusercontent.com`，受众为 `https://github.com/angular-moon`。匹配仓库 `angular-moon/nova-lottery`、仓库 ID `1512199572`、工作流名 `NOVA CI and release`、环境 `nova-production` 和事件 `push` 或 `workflow_dispatch`。更名或迁移仓库时同步更新策略。

网页版存档仅保存在当前设备、浏览器和站点下。从本地服务转到域名时，存档不会自动迁移。在线静态站点不提供本机的局域网扫码分享服务。

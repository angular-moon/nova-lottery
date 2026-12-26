# 桌面版和网页版构建

安装 Node.js 20 或更高版本和官方标准版 Godot 4.8 stable，在项目根目录运行命令。Windows、Linux 和 macOS 构建机都可以导出下表中的五个目标。桌面版使用系统中文字体。两个网页版附带静态服务和中文字体，提供服务的电脑需要 Node.js，手机仅需浏览器。

| 目标 | 构建命令 | 交付文件 | 解压后启动 |
| --- | --- | --- | --- |
| Windows x64 | `node nova.js build windows` | `build/NOVA-Windows-x64.zip` | 双击 `NOVA.exe` |
| Linux x64 | `node nova.js build linux` | `build/NOVA-Linux-x64.zip` | 在解压目录运行 `./NOVA.x86_64` |
| macOS 通用版 | `node nova.js build macos` | `build/NOVA-macOS-Universal.zip` | 在访达打开 `NOVA.app` |
| PC 网页版 | `node nova.js build web` | `build/NOVA-Web.zip` | `node serve.cjs`，打开本机 8765 端口的页面 |
| 手机网页版 | `node nova.js build mobile` | `build/NOVA-Mobile.zip` | `node serve.cjs --addresses` 查看地址，再运行 `node serve.cjs 电脑私网IPv4` |

`node nova.js build` 默认选择当前系统，`node nova.js build desktop` 一次生成三个桌面 ZIP，`node nova.js build all` 一次生成五个 ZIP。也可用 `package` 代替 `build`，用 `--target linux` 或 `--platform linux` 指定目标。只选一种方式指定目标。重复选项、空值或不适用于当前命令的选项会在构建前报错。命令找不到 Godot 时，用 `--console` 或环境变量 `GODOT_CONSOLE` 指定构建机上的编辑器可执行文件。Windows 优先使用 `*_console.exe`，macOS 可指定 `/Applications/Godot.app/Contents/MacOS/Godot`。

**每次构建只替换本次选中的平台。** 所有目标在临时目录导出、打包并校验完毕后，才替换各自的目录和 ZIP。未选中的平台仍保留原来的版本，交付前请核对版本。导出或检查失败时保留旧包，替换期间若文件被占用则回滚已移动的文件。请把自用文件放在发行目录之外，整个发行目录都会被替换。

首次构建会自动创建 `build/.cache/` 和空文件 `build/.gdignore`。后续构建会保留模板缓存，缺少标记文件时会自动补上。[Godot 只检查要忽略的目录里是否有这个文件](https://docs.godotengine.org/en/4.8/tutorials/best_practices/project_organization.html#ignoring-specific-folders)。根目录的 `.gitignore` 已忽略整个 `build/`，换机后无需手动创建或提交这些文件。

## 首次构建与离线复用

默认构建不联网。缺少模板时，在命令末尾加 `--fetch-template`。下面的命令会准备全部模板、字体和许可，并生成五个发行包。

```text
node nova.js build all --fetch-template
```

脚本先校验 `build/.cache/` 和本机 Godot 4.8 stable 已安装的发行模板。只下载缺少或校验失败的目标，按 HTTP Range 分块读取 [Godot 4.8 官方模板包](https://godotengine.org/download/archive/4.8-stable/)，分别核对压缩数据和解压文件的 SHA-256。校验通过后才写入缓存。若网络不支持分段下载，可用 Godot 编辑器安装同版本模板。两个网页版使用同一份单线程模板，并按 SHA-256 校验从 Google Fonts 下载的中文字体及许可。离线构建前，需先准备好下表中对应的文件。

| 缓存文件 | 下载量 |
| --- | --- |
| `windows_release_x86_64.exe` | 约 37 MB |
| `linux_release.x86_64` | 约 30 MB |
| `macos.zip` | 约 118 MB |
| `web_nothreads_release.zip` | 约 9.7 MB |
| `NotoSansSC.ttf` 和 `NotoSansSC-OFL.txt` | 共约 18 MB |

## 启动网页版

在仓库根目录执行 `node nova.js serve web` 或 `node nova.js serve mobile`，也可使用 `start web` 或 `start mobile`。这些命令读取已构建的目录，不需要 Godot。默认仅监听本机回环地址。供同一可信网络的手机访问时，先执行 `node nova.js serve mobile --addresses`，再用列出的实际网卡地址替换下方示例。

```sh
node nova.js serve mobile --host 192.168.1.20
```

请在手机上打开输出的完整地址。电脑仅提供静态文件，名单与抽奖记录保存在发起活动的浏览器中。按 Ctrl+C 关闭服务。独立脚本 `node tools/web/build.js` 和 `node tools/mobile/build.js` 仍可使用，等价于相应的 CLI 构建命令。参阅 [PC 网页版](../tools/web/README.md) 和 [手机网页版](../tools/mobile/README.md)。

## 交付与检查

- 每个平台在 `build/` 下生成 ZIP 和同名目录。请交付 ZIP，尤其从 Windows 导出 Linux 或 macOS 时，压缩包内记录了 Unix 执行权限。若 Linux 解压工具丢失权限，可在解压目录执行 `chmod +x NOVA.x86_64`。
- Windows 和 Linux 将 PCK 嵌入主程序。Windows 版未使用发行者证书签名，重建时会清理旧版的 `NOVA.pck`。macOS 的资源保留在应用包内，请勿拆分。通用版支持 Intel 和 Apple 芯片，使用 [Godot 内置临时签名](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html)，没有 Developer ID 签名和 Apple 公证，系统可能限制首次打开。
- 桌面 ZIP 附[主持人操作单](NOVA.txt)和程序生成的虚构示例名单 `employees.example.csv`，网页版 ZIP 附 `README.md`、静态服务器、Windows 启动脚本和字体许可。五个版本均包含[源码 MIT 许可证](../LICENSE)、[素材清单](../ASSET_LICENSES.md)、[第三方声明](../THIRD_PARTY_NOTICES.md)和 `GODOT_NOTICES.txt`。请保留这些声明。**内置音乐和音效授权待确认**，对外分发前请核实来源、署名和再分发范围。
- `BUILD.json` 记录目标平台、标签、完整提交号、工作区修改状态、引擎版本和存档格式。在桌面控制台的全屏按钮上悬停可查看构建标识。无 Git 信息时标记 `dev · source`，本地有改动时附加 `modified`。如 `v1.2.3` 或 `v1.2.3-rc1` 的标签会把 `1.2.3` 写入应用版本字段，其他格式使用 `0.0.0`，完整标签保留在构建标识中。
- 脚本在 `.tmp/` 下创建独立项目，只复制项目配置、入口场景、脚本、着色器、窗口图标、12 张角色图集、音频总线、三首内置音乐和舞台音效。启动器和打包脚本共用 [资源清单](../tools/assets.js)，新增内置图集或音频时请同步更新。ZIP 从全新目录生成，排除真实名单、存档、自选曲目、自定义图片、测试文件和旧包内的其他文件。
- 三个桌面目标共用一次资源导入。两个网页版分别在隔离的临时工程中导入资源和检查脚本，手机版单独缩小贴图。每个 ZIP 生成后，脚本将其解压到临时目录，逐项比对文件摘要与构建信息。网页版还检查启动资源、许可、HTML 引用和 WASM、PCK 文件头。桌面版在系统和架构匹配时运行解压出的程序，否则由本机 Godot 加载解压出的 PCK。首次启动用示例名单在独立目录创建活动并锁定一名中奖者，第二次启动从历史活动恢复、确认并导出。脚本核对两次的活动编号、工号、版本、待揭晓状态和 CSV。交叉导出的程序仍需在目标机实测。日志位于 `.tmp/logs/`。

执行 `node tools/check-project.js` 可检查文件格式、文档本地路径和素材清单。执行 `node --test tests/build.test.js tests/dev.test.js` 可离线检查目标选择、参数校验、测试完成判定、构建标识、产物清理、缓存保留、模板下载逻辑和开发模式。

重新打包前请退出从输出目录打开的程序。换机时请单独备份活动存档与音乐设置。演出前用现场投影和音响设备检查画面比例、字体、遥控与音效。

## 浏览器回归测试

日常构建无需安装 Playwright。运行下列测试前，请先生成对应的网页发行包，并安装 Chrome。使用项目内的临时目录安装测试依赖，避免引入运行时依赖。

```sh
npm install --prefix .tmp/web-pc --no-audit --no-fund --ignore-scripts playwright-core@1.66.1
node .tmp/web-pc/node_modules/playwright-core/cli.js install webkit
node nova.js test web
node nova.js test mobile
```

`node nova.js test desktop` 与 `node nova.js test` 等效。用 `node nova.js test all --with-display` 依次运行桌面无界面、桌面窗口、PC Chrome 和手机触控测试。去掉 `--with-display` 可跳过桌面窗口。若要测试刚解压的 ZIP，可将 `NOVA_TEST_BUILD` 设为包含 `NOVA-Web/` 和 `NOVA-Mobile/` 的可信父目录，默认使用 `build/`。测试会运行包内的 `serve.cjs`。

浏览器测试使用隔离的用户配置和虚拟名单，覆盖锁定、重载、重播、确认、作废及 CSV 导出。手机版另在 Chrome 和 WebKit 模拟触控，测试横竖屏、千人彩排与四档揭晓。测试截图和导出表存放在 `.tmp/web-pc/`、`.tmp/mobile-test/`。实际手机的图形性能和声音仍需现场彩排。

## GitHub Release

**手动检查**　在仓库的 **Actions → NOVA CI and release → Run workflow** 中选择分支并运行。手动运行会执行完整检查，不会上传发行包或创建 Release。推送到任何分支（包括 `main`）和提交 PR 都不会自动运行检查，工作流也没有定时任务。

**正式发布**　确保要发布的提交包含[工作流](../.github/workflows/release.yml)、构建脚本、测试和运行资源。推送任意新标签都会触发完整检查和打包，包括不以 `v` 开头的标签。更新或删除已有标签不会发布。以下示例使用 `v1.2.3`，执行前请换成新的版本号。

```text
git tag -a v1.2.3 -m "NOVA v1.2.3"
git push origin refs/tags/v1.2.3
```

1. 手动运行和推送新标签都会在 Windows x64、Linux x64 和 macOS Apple 芯片运行器上检查项目文件，运行 Node.js 测试，校验并安装 Godot 4.8，运行无界面回归。Linux 还会在虚拟显示器上运行窗口测试。每组 Godot 测试须在时限内以零状态退出，输出对应的 `NOVA_TEST_DONE` 标记，且日志中无引擎错误。现场显卡、投影和音响仍需实测。
2. Windows 任务另外构建两套网页版，用 7-Zip 解压后在 Chrome 和 WebKit 中执行上述回归。新标签触发时，各系统再核对工作区与标签，打包和测试对应的桌面程序。macOS 生成通用版，自动启动测试使用 Apple 芯片。
3. 仅当推送新标签且三个平台都成功后，发布任务才会在 Ubuntu 上校验五个 ZIP 的完整性，核对远程标签指向的提交与各包中的目标、标签、提交、存档格式和工作区状态。通过后生成 `SHA256SUMS.txt`，为原标签创建带自动发行说明的 Release。只有发布任务使用仓库自带令牌的 `contents: write` 权限，无需额外配置个人令牌。

若构建失败，可在 Actions 中查看失败平台的日志。临时网络问题可重跑失败任务。若需要修改源码，请提交修复并推送新标签。工作流不会覆盖已发布的同名 Release。

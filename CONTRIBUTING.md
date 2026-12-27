# 参与 NOVA

普通故障和功能建议请使用对应的 Issue 模板。涉及未授权遥控、名单泄露或开奖结果完整性的问题，请走[安全反馈流程](SECURITY.md)。

## 在本机运行

使用 Godot 4.8 stable 和 Node.js 20 或更高版本。常规运行和打包使用 Node.js 内置模块，只有浏览器自动化测试需要另装依赖。在仓库根目录运行以下命令。

```sh
node nova.js check
node nova.js dev
```

找不到引擎时，用环境变量 `GODOT_CONSOLE` 或 `--console` 指定可执行文件。开发模式会在文件变动后重启，按 Ctrl+C 结束。请用[虚构示例名单](participants.example.csv)或虚拟参与者彩排，勿在正式活动中启用开发模式。

## 修改和验证

保持改动聚焦。GDScript 使用制表符缩进，JavaScript 使用两个空格。修复缺陷时，尽量先补一个能重现问题的测试，再验证修复后的行为。

| 改动范围 | 在仓库根目录运行 |
| --- | --- |
| 所有改动 | `node tools/check-project.js`，离线检查本地文档链接、内置素材及其清单覆盖和行尾空白 |
| 名单、抽取、存档、音乐、二维码或遥控服务 | `node nova.js test` |
| 桌面控制台、舞台、投影、渲染或手机遥控 | `node nova.js test --with-display`，包含无界面测试，会打开窗口 |
| PC 网页版或手机独立版 | 先按[浏览器回归测试](docs/build.md#浏览器回归测试)准备 Chrome、Playwright Core 和 WebKit。执行 `node nova.js build web` 与 `node nova.js test web`，手机版将 `web` 换为 `mobile` |
| Android 应用 | 按 [Android 构建说明](docs/build.md#android-应用) 生成 APK，运行 `node nova.js test android --with-display`，再在手机或模拟器上核对系统文件选择、键盘、横竖屏与中断重播 |
| 共享构建和发布流程 | `node nova.js build all` 后执行 `node nova.js test all --with-display`，首次构建可加 `--fetch-template` |
| 启动器、构建、发布计划、版本检查和部署工具 | `node --test tests/build.test.js tests/dev.test.js tests/vercel.test.js tests/release-plan.test.js tests/release-version.test.js` |

- **抽奖和存档**　保持彩排与正式记录隔离。覆盖旧存档加载、保存失败和锁定后重启重播，核对人选和顺序。测试数据请使用 [tests/paths.gd](tests/paths.gd) 分配临时位置，避免读写用户活动目录。
- **操作和演出**　核对键盘、电脑与手机在同一阶段允许的动作。投影改动需说明断开、重连或本屏接管的验证结果。单项测试和截图方式见[复验说明](docs/README.md#复验)。
- **打包**　参阅[构建说明](docs/build.md)。只替换所选目标的发行目录和 ZIP。请保留单目标互不影响、联合发布失败回滚和缓存复用的测试。两个网页版需核对包内说明、字体许可和启动脚本，并注明使用的浏览器及是否真机测试。

## 提交前

1. 在 PR 中概述影响、运行过的测试及未验证的平台。操作方式变化时，同步更新[使用说明](docs/README.md)和[主持人操作单](docs/NOVA.txt)。
2. 用 `git diff --cached --check` 和 `git diff --cached --stat` 检查待提交内容。不要提交真实名单、存档、中奖表、配对码、凭据或含个人信息的截图和日志。
3. 项目源码按 [MIT](LICENSE) 授权。新增媒体请说明来源、再分发范围和署名，更新[素材清单](ASSET_LICENSES.md)。新增内置素材还需更新 [tools/assets.js](tools/assets.js)。现有音频由 Codex 生成，随 NOVA 免费发行。

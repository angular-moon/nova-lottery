# NOVA 手机网页版

## 在手机上试用

1. 在装有 Node.js 20 或更新版本的电脑上解压整个目录。让手机和电脑连入同一个可信局域网。预览使用 HTTP，请勿在开放网络中使用。
2. Windows 双击 `NOVA-Mobile.cmd`，输入电脑连接该网络的私有 IPv4 地址。其他系统在解压目录运行 `node serve.cjs --addresses` 查看地址，然后运行 `node serve.cjs 192.168.1.20`，把示例地址换成本机地址。只在电脑预览时运行 `node serve.cjs`。
3. 保持服务窗口打开，用 Android Chrome 或 iPhone Safari 普通窗口打开显示的完整网址，包含随机路径和末尾斜线。地址每次启动都会变化。手机需能访问电脑的 8766 端口，访客 Wi-Fi 可能隔离设备。请勿直接打开 HTML 文件。
4. 首次打开需传输约 53 MB，浏览器需支持 WebAssembly、WebGL 2 和网站存储。先点「进入彩排」，可使用 1,000 位虚拟员工或已导入名单测试。彩排不会写入历史活动。试用后在服务窗口按 Ctrl+C 关闭服务。

## 正式抽奖

- 下载模板后导入 XLSX 或 CSV，支持最多 1,024 人、8 MB。也能粘贴单列姓名或带工号、姓名表头的表格。点人数核对名单。点奖项设置奖品、名额、每轮人数、候选部门、是否允许跨奖复中和动画。
- 点「创建正式活动」后，名单和奖项锁定。左右箭头选奖，点「开始抽奖」后，可取消或点「锁定揭晓」。本轮先在手机浏览器中保存，再播放揭晓。点「确认 · 下一轮」继续，或在揭晓后点「返回」确认并查看明细。
- 默认静音，点「开启声音」启用。来电或切换应用后可再次点按。竖屏便于操作，横屏可观看更完整的舞台画面。舞台沿用原有 Godot 动画，手机端画布为 1024 × 576，帧率上限为 30，实际流畅度取决于设备。请用活动当天的手机提前彩排。
- 在活动明细里导出 CSV，核对中奖名单。如需作废，填写原因后可补抽，原记录仍可追溯。导出表不能用作可恢复的活动存档。

电脑只提供静态文件，无需打开桌面抽奖程序。抽奖、名单、历史活动均在手机本地处理。与电脑及其他手机之间不会同步，手机独立版未提供双屏输出或远程控制。请保持抽奖页面在前台，避免同时开多个标签页。首次加载和刷新需要能访问静态文件，本包不含离线安装功能。

请始终使用同一手机、浏览器、协议、主机地址和端口。重启预览服务后随机路径改变不影响同一地址和端口下的历史活动。清除网站数据、使用无痕窗口或系统回收存储可能造成存档丢失。中断后打开「历史活动」，载入活动并点「重播原结果」。请及时导出并妥善保管含个人信息的文件。

## 从源码构建和测试

在项目根目录使用 Godot 4.8 stable 和 Node.js 20 或更新版本。首次加上 `--fetch-template` 会下载并校验单线程 Web 模板和中文字体，后续可省略。构建生成 `build/NOVA-Mobile/` 和 `build/NOVA-Mobile.zip`，手机资源缩放在临时工程中进行。

```sh
node nova.js build mobile --fetch-template
node nova.js serve mobile --addresses
node nova.js serve mobile --host 192.168.1.20
```

请将示例地址换为电脑连接手机网络的私有 IPv4。只在电脑预览时运行 `node nova.js serve mobile`。

触控回归测试需要可用的 Chrome、Playwright Core 和对应版本的 WebKit。测试使用独立浏览器上下文和虚构数据，截图位于 `.tmp/mobile-test`。可通过 `NOVA_TEST_XLSX` 指定含 24 人的测试表，通过 `NOVA_TEST_URL` 指定本机预览地址。模拟测试不能代替真机验收。

```sh
npm install --prefix .tmp/web-pc --no-audit --no-fund --ignore-scripts playwright-core@1.66.1
node .tmp/web-pc/node_modules/playwright-core/cli.js install webkit
node nova.js test mobile
```

内置音乐和音效由 Codex 生成，随 NOVA 免费发行，见 [素材说明](../../ASSET_LICENSES.md)。中文字体使用 Noto Sans SC，见包内的 OFL 许可文件 `NotoSansSC-OFL.txt`。

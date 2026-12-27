# NOVA · PC 浏览器试用版

## 在本机运行

1. 使用装有 Node.js 20 或更新版本的电脑。解压整个文件夹，Windows 双击 `NOVA-Web.cmd`，其他系统在解压目录运行 `node serve.cjs`。
2. 保持服务窗口打开，在 Chrome 或 Edge 中访问 [http://127.0.0.1:8765/](http://127.0.0.1:8765/)。页面需要 WebGL 2.0，建议开启浏览器硬件加速。直接双击 HTML 文件无法加载完整程序。
3. 点击「进入彩排」可用 1,000 位虚拟员工测试。首场进入舞台时要准备特效，建议在正式开奖前用实际设备彩排四档动画。
4. 正式场次先导入 CSV 或 XLSX，设置奖项、名额和每轮人数，点击「创建正式活动」。空格开始，再按一次锁定，揭晓后按空格确认并继续。方向键选奖，A 换动画，H 查中奖名单，F8 切换纯净画面，F2 回到活动明细。
5. 在活动明细中点击「导出中奖明细」，务必核对浏览器下载的 CSV。关闭网页后，在服务窗口按 Ctrl+C 停止本机服务。

## 存档与显示

- 本地服务仅在本机回环地址提供静态文件，没有名单上传接口。活动保存在当前浏览器的站点存储中，桌面版和其他浏览器无法直接读取。请固定使用相同的浏览器、用户配置和网址，包括端口。
- 使用普通窗口并允许网站存储。一次只打开一个标签页。开奖期间将页面保持在前台，避免立即关闭或强制刷新。浏览器异步写入，异常断电或关闭可能丢失最近的操作。清除网站数据可能删除全部活动。
- 若中断，重新打开同一网址，先核对「历史活动」。有待揭晓轮次时可重播已锁定的原结果。CSV 是明细表，无法替代可恢复的活动存档。
- Web 版可切换单屏互动、单屏纯净和画质。需要独立观众窗口、局域网手机遥控或直接管理存档目录时请使用桌面版。
- 内置音乐和音效由 Codex 生成，随 NOVA 免费发行。详见 [素材说明](../../ASSET_LICENSES.md)。字体为 Noto Sans SC，附带 OFL 许可文件 `NotoSansSC-OFL.txt`。

## 从源码重新导出

在项目根目录运行以下命令，需要官方 Godot 4.8 stable 和 Node.js 20 或以上版本。

```sh
node nova.js build web --fetch-template
node nova.js serve web
```

首次构建会下载并校验单线程 Web 模板、中文字体和许可，后续可离线运行 `node nova.js build web`。生成 `build/NOVA-Web/` 和 `build/NOVA-Web.zip`。构建仅在临时工程中选择 Compatibility 渲染器并加载 Web 脚本，桌面导出仍然走原有命令。

可选的端到端测试使用独立浏览器配置和虚拟名单。截图及 CSV 保存在 `.tmp/web-pc` 下。

```sh
npm install --prefix .tmp/web-pc --no-audit --no-fund --ignore-scripts playwright-core@1.66.1
node nova.js test web
node tools/web/smoke.js msedge
```

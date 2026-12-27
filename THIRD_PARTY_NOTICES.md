# 第三方声明

NOVA 使用 Godot Engine。发行包中的 `GODOT_NOTICES.txt` 由构建使用的 Godot 实例生成，包含引擎版权、许可证全文及引擎所列的第三方组件声明。再分发发行包时请一并保留该文件。

- 引擎许可见 <https://godotengine.org/license/>。
- 项目许可见 [LICENSE](LICENSE)，媒体清单见 [ASSET_LICENSES.md](ASSET_LICENSES.md)。
- 桌面版使用系统字体。Android 应用、PC 和手机网页版内嵌 Noto Sans SC，随包提供 `NotoSansSC-OFL.txt` 和字体版权声明。
- 手机网页版使用 [jsQR 1.4.0](https://github.com/cozmo/jsQR) 在设备上识别二维码。该库采用 Apache License 2.0，许可证随手机网页版提供，文件名为 `jsQR-LICENSE.txt`。
- Android 应用使用 [ZXing Core 3.5.3](https://github.com/zxing/zxing/tree/zxing-3.5.3/core) 在本机识别二维码。版权归 ZXing authors 所有，采用 Apache License 2.0，许可证见随包提供的 `ZXing-LICENSE.txt`。
- 源码开发和打包使用 Node.js 的内置模块。Android 打包另需 JDK 和 Android SDK，安装后可独立运行。桌面版直接运行无需 Node.js。网页版附带的静态服务器使用 Node.js，访问页面的设备只需浏览器。自动化浏览器测试另用 Playwright Core。

# Windows 64 位离线发行包

构建机需要 Windows PowerShell 5.1 或 PowerShell 7、标准版 Godot 4.8 stable 官方 Windows x64 编辑器和相同版本的发行模板。年会电脑只需要解压成品。手机遥控页面与配对二维码生成器随项目脚本一起打包，默认不启动网络监听。

在项目根目录运行以下命令。已安装官方模板或已缓存时，默认构建全程离线。

```powershell
.\tools\windows.ps1
```

没有模板时，首次构建可运行以下命令。用 `-Console` 指定 Godot 的控制台程序也可跳过 PATH 查找。

```powershell
.\tools\windows.ps1 -FetchTemplate
```

脚本通过系统自带的 curl 从 [Godot 4.8 官方模板包](https://godotengine.org/download/archive/4.8-stable/) 读取末尾约 37 MB 的 Windows x64 发行模板，检查下载分段与解压后程序的 SHA-256，再将程序缓存到 `build/.cache/windows_release_x86_64.exe`。偏移和校验值对应 4.8 stable。若代理不支持 HTTP Range，可用 Godot 编辑器安装相同版本的官方模板后再离线运行。

## 输出和检查

- `build/NOVA-Live-Windows-x64.zip` 是可交付的完整离线包。解压后双击同名文件夹内的 `NOVA.exe`。另有 `build/NOVA-Live-Windows-x64/` 可本地运行，重新构建前请退出从此目录打开的程序。
- 脚本在独立临时目录中导入 12 张角色图集，通过 `binary_format/embed_pck=true` 将 PCK 嵌入 `NOVA.exe`。程序可单独运行，未使用发行者证书签名。重新构建时会清理上述输出目录中旧版的 `NOVA.pck`。
- ZIP 另附[主持人操作单](NOVA-Windows.txt)、虚拟员工模板 `employees.example.csv` 和许可声明 `GODOT_NOTICES.txt`。分发时请保留许可声明。
- 只从项目选取 `project.godot`、`stage.tscn`、`scripts/*.gd`、当前着色器和 12 张角色原画。员工模板通过程序内置的虚构数据重新生成。压缩包始终从干净的输出目录创建，排除真实名单、活动存档、测试素材、录屏和旧发行包里额外放入的文件。
- `GODOT_NOTICES.txt` 通过 Godot 的引擎 API 生成，包含 [引擎与第三方许可和版权声明](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html)。
- 每次构建会校验原始发行模板的 SHA-256，检查入口脚本、导出日志和 EXE 大小，在仅有 `NOVA.exe` 的目录中用虚拟名单进行无界面启动测试，再检查交付文件并压缩。日志在 `build/.cache/`。上台前还应使用实际投影设备确认分辨率、音效、图形渲染和中文字体。

安装或复制新版本时，请独立备份活动存档。重新打包不会迁移存档。

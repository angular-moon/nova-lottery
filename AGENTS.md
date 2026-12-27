# NOVA 仓库维护约定

开发环境、代码风格和提交要求见[贡献指南](CONTRIBUTING.md)。按[修改范围](CONTRIBUTING.md#修改和验证)选择验证命令。

## 预览与临时文件

- `preview/` 只保留当前文档配图、演示视频和[舞台动画关键帧](docs/README.md#舞台回归)。清理前核对文档链接和截图脚本，旧版素材从 Git 历史查找。保留 `preview/.gdignore`，避免 Godot 导入预览文件。
- [界面测试](docs/README.md#复验)中，`--review` 用于审阅截图，`--stills` 会更新正式预览。
- 测试数据、审阅截图和日志分别写入 `.tmp/tests/`、`.tmp/review/`、`.tmp/logs/`。新增临时文件也放在 `.tmp/`，避免在 `.gitignore` 中逐个列出。
- 内置音乐放在 `audio/`，音效放在 `audio/sfx/`。本地音频原件放在 `audio/.originals/`，不提交也不打包。

## 开发与发布

- `node nova.js dev` 监听根目录的项目文件及 `scripts/`、`shaders/`、`art/`、`audio/`。保存改动会重启 Godot，未保存的活动进度会丢失。关闭窗口后仍会监听，结束调试时在终端按 Ctrl+C。
- 修改[启动器](nova.js)时留意旧脚本使用的 `-Console`、`-WithDisplay`、`-FetchTemplate` 兼容选项。
- 清理构建产物时保留 `build/.cache/`。需要六端版本一致时运行 `node nova.js build all`。
- 六端正式版和网页独立版共用递增版本号。发布前用 `node nova.js version <标签>` [检查版本号](docs/build.md#检查版本号)。两种正式发布都会更新生产网站，候选版不会，详见[发布流程](docs/build.md#github-release)。

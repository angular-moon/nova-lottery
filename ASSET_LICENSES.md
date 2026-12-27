# NOVA 素材与许可

[MIT 许可证](LICENSE) 适用于本项目的源码，包括脚本和着色器。分发时请保留版权及许可声明。下列媒体单独记录，第三方内容沿用各自的许可。

| 路径 | 来源与用途 | 授权记录 |
| --- | --- | --- |
| `scripts/hud_art.gd` | 以代码绘制的界面图形 | 源码适用 MIT |
| `art/nova.svg` | NOVA 项目图标 | 仓库未另列图标许可 |
| `art/knights*.png`、`art/myths*.png`、`art/navigators*.png` | 使用 imagegen 生成的 12 张角色图集，提示词保存在 art 目录 | 仓库未另列图集许可 |
| `audio/standby.ogg`、`audio/drawing.ogg`、`audio/victory.ogg` | 待场、抽奖和中奖音乐，共 3 首 | 项目维护者确认由 Codex 生成，随 NOVA 免费发行 |
| `audio/sfx/*.ogg` | 交互和舞台音效，共 26 个 | 项目维护者确认由 Codex 生成，随 NOVA 免费发行 |
| `preview/*.png`、`preview/*.mp4` | 界面和演出预览，不进入发行包 | 项目录制内容中的第三方素材及音轨沿用其各自许可 |

上述音频的来源和随应用发行的范围由项目维护者提供。源码 MIT 许可不涵盖这些音频。此处没有授予单独提取、销售或再许可音频的权利。

实际打包的素材逐项列在源码的 `tools/assets.js`。新增或替换媒体时请同时更新来源、许可范围及所需署名。用户导入的音乐、品牌、名单和活动文件不随软件发布，也不在项目许可范围内。

引擎和依赖见 [第三方声明](THIRD_PARTY_NOTICES.md)。

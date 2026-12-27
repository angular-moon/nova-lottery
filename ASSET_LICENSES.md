# NOVA 素材与许可

[MIT 许可证](LICENSE) 适用于本项目的源码，包括脚本和着色器。分发时请保留版权及许可声明。下列媒体单独记录，第三方内容沿用各自的许可。

## 第三方使用说明

《凡人修仙传》相关角色及参考图的知识产权归原权利人所有，不在本项目 MIT 许可范围内。

**Fork 项目的维护者及其他第三方**如需转载、再分发或在其他项目中使用这些素材，请自行确认相关授权及署名要求。含有这些素材的截图和演示视频也适用这一说明。

## 素材清单

《凡人修仙传》主题的角色图标以角色设定图、人物近照和截图为参考，经 AI 二次生成。下表分别记录角色设定图、卡面、头像和立绘的来源与制作方式。

| 路径 | 来源与用途 | 授权记录 |
| --- | --- | --- |
| `scripts/hud_art.gd` | 以代码绘制的界面图形 | 源码适用 MIT |
| `art/nova.svg` | NOVA 项目图标 | 未另列许可 |
| `preview/nova-banner.svg` | 参考 NOVA 图标和舞台卡背绘制的仓库首页横幅，使用内嵌矢量图形和系统字体 | 仅用于文档，不进入发行包，未另列许可 |
| `art/knights*.png`、`art/myths*.png`、`art/navigators*.png` | 使用 imagegen 生成的 12 张角色图集，提示词保存在 art 目录 | 未另列许可 |
| `art/fanren_hanli.png`、`art/fanren_nangongwan.png`、`art/fanren_yinyue.png` | 韩立、南宫婉和银月的角色设定图，来源与取景见[主题说明](docs/fanren.md) | 不在 MIT 许可范围内 |
| `art/fanren_ziling_ref.png`、`art/fanren_ziling.png` | 51 号紫灵的卡面和头像使用正面近照。制作透明立绘时，参照三张图用 imagegen 补全发髻和肩部 | 不在 MIT 许可范围内 |
| `art/fanren_cast_*.png` | 由 52 张角色设定图打包而成的运行时图集。各编号与文件见[角色对照表](docs/fanren.md) | 不在 MIT 许可范围内 |
| `art/fanren_zhongshenshi.png` | 以仲神师截图为参考，使用 imagegen 制作透明背景立绘 | 不在 MIT 许可范围内 |
| `art/fanren_mupeiling_green_ref.png`、`art/fanren_mupeiling_green.png` | 73 号绿衣慕沛灵的卡面和圆头像使用右转近照。制作透明立绘时，参照四张截图用 imagegen 补全发髻、金饰和衣肩 | 不在 MIT 许可范围内 |
| `art/fanren_mupeiling_red.png` | 以红衣慕沛灵的单人图为参考，使用 imagegen 生成透明背景立绘 | 不在 MIT 许可范围内 |
| `art/fanren_sword.png` | 使用 imagegen 生成的旧版飞剑概念图。此图不再随应用打包 | 未另列许可 |
| `scripts/bamboo_swords.gd`、`shaders/bamboo_*.gdshader`（阵盘、剑光与拖尾）、`shaders/fanren_sword.gdshader` | 依据飞剑正视图和阵形参考图编写。造型参考 [Emerald Excalibur](https://www.meshy.ai/zh/posts/Emerald-Excalibur-01a08df7-9602-73fd-8f2e-e58b2f7c0784)。运行时程序化建模，未导入或打包网站模型、贴图及动画截图 | 代码适用 MIT 许可，参考图及原作权利不在许可范围内 |
| `art/fanren_mountains.png`、`art/fanren_jade.png` | 使用 imagegen 生成的山海背景和金边卡底，见 [主题说明](docs/fanren.md) | 未另列许可 |
| `audio/standby.ogg`、`audio/drawing.ogg`、`audio/victory.ogg` | 待场、抽奖和中奖音乐，共 3 首，由 Codex 生成 | 随 NOVA 免费发行 |
| `audio/sfx/*.ogg` | 交互和舞台音效，共 26 个，由 Codex 生成 | 随 NOVA 免费发行 |
| `preview/NOVA-Guide.mp4`、`preview/NOVA-Themes.mp4` | 90 秒桌面版操作演示使用 NOVA 原版实机画面，含手机遥控网页演示及四种抽奖动画对比。30 秒角色主题短片对比 NOVA 原版与《凡人修仙传》人界篇。两片均由 Codex 剪辑，使用虚构名单和项目音效。普通话旁白与原创配乐由 OpenAI Sound 生成 | 不进入发行包。片中素材和音轨沿用各自许可，见[第三方使用说明](#第三方使用说明) |
| `preview/*.png`、`preview/*.jpg`、`preview/*.mp4` | 界面和演出预览，不进入发行包 | 第三方素材及音轨沿用各自许可。涉及《凡人修仙传》的画面见[第三方使用说明](#第三方使用说明) |

源码 MIT 许可不涵盖上述音乐和音效。此处没有授予单独提取、销售或再许可音频的权利。

实际打包的素材逐项列在源码的 `tools/assets.js`。新增或替换媒体时请同时更新来源、许可范围及所需署名。用户导入的音乐、品牌、名单和活动文件不随软件发布，也不在项目许可范围内。

引擎和依赖见 [第三方声明](THIRD_PARTY_NOTICES.md)。

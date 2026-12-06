<a href="https://2026gamejam.osgame.org/"><img src="https://atompie.osgame.org/api/v1/promotions/9/revisions/14/image?file_id=2963" alt="2026 开源游戏开发大赛" width="100%" /></a>

# 守望工厂

![Godot 4.7.2](https://img.shields.io/badge/Godot-4.7.2-478CBF?style=for-the-badge)
[![代码许可 MIT](https://img.shields.io/badge/License-MIT-527A35?style=for-the-badge)](LICENSE)
[![原创美术 CC BY 4.0](https://img.shields.io/badge/Assets-CC%20BY%204.0-647B36?style=for-the-badge)](LICENSES/CC-BY-4.0.txt)

## 游戏介绍

在废土中回收废金属和变异树脂，建设电网、自动产线和防御阵地。玩家操控守望 AI，从资源采集与科技研究起步，保卫储存最后一批纯净人类的人类温室，直到击退两波入侵怪物。

## 操作说明

1. 从 [AtomGit 发行版](https://atomgit.com/gcw_Hl9lmyJz/gamejam2026-watch/releases) 下载 Windows 10 / 11 x64 运行包 `Watch-Windows-x64.zip`。完整解压后双击 `Watch.exe`，并将 `Watch.pck` 和 `Watch.exe` 放在同一目录。
2. 从源码运行时，用 Godot 4.7.2 导入根目录的 `project.godot`，按 F5 运行项目。安装对应版本的导出模板后，可使用项目内的 Windows Desktop 预设导出。
3. 在常规模式按 Esc 可暂停，选择「退出游戏」关闭程序。

| 动作 | 按键 |
| --- | --- |
| 移动与角色朝向 | WASD |
| 武器 I / II | 左键 / 右键，攻击以鼠标位置瞄准 |
| 采集脚下资源 / 交互 | 长按 F / E |
| 打开待施工蓝图 / 快速投入材料 | 左键点击蓝图 / G |
| 建造 / 拆除 / 升级 | B / X / U |
| 旋转建筑 / 切换物流接口变体 | R / F |
| 建筑快捷槽 | 1–9 |
| 背包 / 科技 / 简报 | Tab / T / H，重按可关闭对应界面 |
| 镜头缩放 / 重置 | 滚轮 / F9 |
| 继续或结束对话 | Enter / 空格 |

## 开源协议

| 范围 | 适用许可 | 署名 |
| --- | --- | --- |
| 项目原创代码 | [MIT](LICENSE) | 傻狍子 |
| 队伍原创非代码资产 | [CC BY 4.0](LICENSES/CC-BY-4.0.txt) | 傻狍子团队，五张菜单立绘由因幡めぐる绘制 |
| 两首 AI 配乐 | 团队已确认拥有随公开源码及 Windows 运行包分发的授权 | 傻狍子团队 |

## 第三方素材与组件

以图像与音频的原始素材文件计，81 个文件中有 74 个来自 Kenney，约占 91%。其余为五张队伍原创立绘、两首 AI 配乐。立绘的衍生遮罩按对应原图计。仓库初次提交日期为 2026 年 11 月 29 日，现有记录可追溯到该日期。

| 素材或组件 | 作者与来源 | 许可证或授权依据 | 使用位置 |
| --- | --- | --- | --- |
| Kenney 图像与粒子 | [Kenney 素材清单](assets/art/README.md) | [CC0 1.0 授权文本](assets/art/licenses/) | 地图、建筑、角色、物品、UI、特效，部分在游戏中着色或缩放 |
| Kenney 音效 | [Interface Sounds](https://kenney.nl/assets/interface-sounds)、[Impact Sounds](https://kenney.nl/assets/impact-sounds)、[Sci-fi Sounds](https://kenney.nl/assets/sci-fi-sounds) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | 按钮点击、建筑放置、武器攻击 |
| Godot Engine 4.7.2 | [Godot Engine](https://godotengine.org/) | [MIT](LICENSES/Godot-LICENSE.txt) 与 [引擎第三方声明](LICENSES/Godot-COPYRIGHT.txt) | Windows 运行时 |
| Godot 内置字体与回退资源 | [Godot 4.7.2 上游版权清单](https://github.com/godotengine/godot/blob/4.7.2-stable/COPYRIGHT.txt) | [各字体版权和许可全文](LICENSES/Godot-COPYRIGHT.txt) | 引擎默认与回退字体 |
| 系统字体 | Windows 本机字体，另可回退到已安装的 Noto Sans CJK SC | 系统安装与使用许可 | UI 通过 SystemFont 读取已安装字体 |

## AIGC 声明

| 工具或模型 | 生成或辅助的内容 | 核对 |
| --- | --- | --- |
| OpenAI Codex | GDScript、界面实现、测试和提交文档辅助 | 工程在 Godot 4.7.2 中编译、运行，并执行自动回归与 Windows 导出测试 |
| 生成式 AI 音乐工具，具体名称待补充 | 主界面与常规流程配乐 `main.ogg`、入侵配乐 `siege.ogg` | 团队确认具有随工程和运行包公开分发的授权 |

# 幸运米卡（Lucky Mika）

> 2079 · 柔和像素手帐风横版实时清关动作游戏（Godot 4）

- **在线试玩（网页版）**：https://lucky-mika.kk-mint.workers.dev/
- **离线安装包下载**：前往右侧 [Releases](https://github.com/kkunbuzz/lucky-mika/releases) 下载 Windows（单文件 `.exe` / 文件夹 `.zip`）、macOS（`.dmg`）或 HTML5 网页版包。

---

## 版权声明 · Copyright Notice

本游戏《幸运米卡》为基于角色 **Mika** 形象创作的非官方、非商业性质同人二次创作作品，且完全开源，仅用于个人爱好交流与作品展示。

角色 **Mika** 及其相关形象的著作权与所有权均归属 **University of Washington（华盛顿大学）Sikai Beyond 社团** 所有。本作品不代表该社团的官方立场。

*Unofficial, non-commercial fan-made game. The character “Mika” and all associated rights belong to Sikai Beyond at the University of Washington.*

---

## 游戏简介

- **类型**：横版 2.5D 实时清关动作 + 构筑（Roguelite 词条商店）
- **美术风格**：柔和粉彩像素 + 手帐纸张 UI
- **平台支持**：Windows / macOS / Web（支持桌面键鼠、手柄与移动端触控）
- **核心内容**：10 个主线关卡（含普通 / 困难双难度与多阶段 Boss 战）、33 张可升星核心词条、米卡的家与木桩训练场、剧情手帐、怪物图鉴与成就系统。

---

## 本地运行与测试

本工程基于 **Godot 4** 开发，克隆仓库后可直接用 Godot 打开根目录运行：

```bash
# 首次导入资源
godot --headless --path . --import

# 运行全量自动化测试套件
godot --headless --path . --script res://tests/run_tests.gd
```

---

## 制作人员

| 职责 | 署名 |
| --- | --- |
| 剧本 / 程序 | 小眠 |
| 美术 | 软狗 |
| 美术支持 | Max, Meowa, framer |
| 声音 | Gemini |
| 测试 | UCL25届群友 |
| 审核 | CC |
| 特别鸣谢 | 小埋 |

---

## 开源协议

本项目**源代码**采用 [MIT License](./LICENSE) 开源，供学习与交流使用。  
请注意：开源协议仅适用于本项目原创代码，**不包含**角色 **Mika** 及其相关形象的版权（相关权利归属 University of Washington Sikai Beyond 社团所有）。

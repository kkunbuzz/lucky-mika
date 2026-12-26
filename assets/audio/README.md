# 音乐与音效资源 (Audio)

游戏内置双轨平滑交叉淡化与运行时强制无缝循环引擎（`scripts/main_audio_director.gd`）。

## 1. 全套官方 Google AI Studio `Lyria-4` 主题原声（2026-12-17 入库）

全部曲目均以 `D 小调 / F 大调` 统一核心动机创作，由 `tools/build_lyria4_bgm_suite.py` 执行 Pre-Roll 相位对齐等功率无缝循环裁切与统一响度母带（原档 48kHz WAV 与 `manifest.json` 归档于 `assets/art/raw/lyria4_bgm_suite_2026-12-17/`）：

| 文件 | 曲名 / 调性 / BPM | 触发场景 |
|---|---|---|
| `bgm_home_rain.ogg` | *Rainy Night*（D minor · 84 BPM） | `22:00` 雨夜米卡的家、主菜单、选关、第 1~8 关前手帐、战斗暂停静思 |
| `bgm_home_sunny.ogg` | *Sunlit Morning*（F major `Fmaj9` · 88 BPM） | 第 10 关通关后 `06:12` 初晴的米卡的家、通关留档与制作人员表、对话 3 破晓铺底 |
| `bgm_dream_urban.ogg` | *Clockwork Melee*（D Dorian · 138 BPM） | 第 1 关雨夜新京街头、第 5 关发条天空城、第 6 关齿轮工厂 普通波 |
| `bgm_dream_whimsy.ogg` | *Tiny Toy Brawl*（F major / A minor · 132 BPM） | 第 2 关水晶魔法洞穴、第 3 关蘑菇花园、第 4 关小人国 普通波 |
| `bgm_dream_lyrical.ogg` | *Misty Blade*（D minor / G Dorian · 128 BPM） | 第 7 关江南水乡、第 8 关金色胡杨林 普通波 |
| `bgm_dream_hospital.ogg` | *Ward 099*（D minor · 116 BPM） | 第 9 关阿卡汉姆医院、第 9~10 关前揭秘手帐、第 10 关对话 1 对峙与对话 2 揭底 |
| `bgm_miniboss.ogg` | *Guardian Melee*（D minor · 146 BPM） | 第 2 / 4 / 6 / 8 / 9 关 **第 3 波主题小 Boss 战**自动切入 |
| `bgm_boss99_p1.ogg` | *Iron Ward*（D minor · 142 BPM） | 第 10 关 99 号突袭开战与 **A 形态（陪护外壳）** 100 击决战 |
| `bgm_boss99_p2.ogg` | *Core Rebirth*（D minor → F major · 154 BPM） | 第 10 关 99 号破壳冲天与 **B 形态（裂壳核心）** 100 击宿命决战 |

*(旧版 `bgm_main_1.ogg` ~ `bgm_main_9.ogg`、`bgm_boss.mp3`、`bgm_story.wav` 作为 CC0 离线回退保留在目录中。)*

## 2. 战斗肉搏音效与角色对话发声粒子（`assets/audio/sfx/`）

- **硬派肉搏音效（36 个）**：由 `tools/generate_brawler_sfx.py` 合成（`whiff_1..3`、`hit_light_1..3`、`hit_heavy_1..3`、`dash_1..3`、`crit_snap`、`kill_thud` 等）。
- **五态角色发声粒子与手帐拟音（25 个）**：由 `tools/generate_dialogue_voice_sfx.py` 按 `D 小调 / F 大调` 五声调式合成：
  - `sfx_voice_mika` / `_1..4`（米卡薄荷毡槌木琴 + 笔尖触纸泛音）
  - `sfx_voice_99a` / `_1..4`（99 号 A 形态病房陪护三角波钟音）
  - `sfx_voice_99_alert` / `_1..3`（99 号警报/指令过载双音脉冲）
  - `sfx_voice_99b` / `_1..4`（99 号 B 形态裂壳玻璃腔共鸣 + 残破八音盒齿音）
  - `sfx_voice_99_warm` / `_1..3`（99 号第三幕破晓释然纯净钢片琴泛音）
  - `sfx_dialogue_next.wav`（手帐对话卡片轻叩推进音）、`sfx_page_turn.wav`（C4 手帐棉纸翻页声）

## 免费商用音乐来源（更多选择）

1. **OpenGameArt**（首选，专为游戏）→ <https://opengameart.org>
   搜索时勾选 **CC0**（最安全，可商用、无需署名）。
2. **Incompetech**（Kevin MacLeod，海量）→ <https://incompetech.com/music/>
   CC-BY 授权：免费商用，但需在游戏致谢页署名。
3. **Kenney**（CC0）→ <https://kenney.nl>
4. **Pixabay Music**（免费商用）→ <https://pixabay.com/music/>
5. **魔王魂**（日系，商用免费，需署名「森田交一」）→ <https://maou.audio/rule/>
6. **OpenTracks（旧 DOVA-SYNDROME）**（近2万首）→ <https://opentracks.com/>

## 具体推荐曲目（CC0，可直接下载）

| 槽位 | 推荐曲目 | 作者 | 链接 |
|---|---|---|---|
| `bgm_boss` | Urban Boss Battle（可循环，mp3+ogg） | MintoDog | https://opengameart.org/content/urban-boss-battle |
| `bgm_boss` 备选 | Savage Ambush（赛博都市战） | Ruskerdax | https://opengameart.org/content/savage-ambush |
| `bgm_story` | First Light Particles（钢琴/氛围，故事向） | Yoiyami | https://opengameart.org/content/first-light-particles-%E2%80%93-cc0-atmospheric-pianoambient-track |
| `bgm_story` 备选 | Cyberpunk Moonlight Sonata（赛博版月光） | Joth | https://opengameart.org/content/cyberpunk-moonlight-sonata |
| `bgm_main` | T & T Free Cyberpunk Pack（多首赛博曲，OGG） | tricksntraps | https://opengameart.org/content/t-t-free-cyberpunk-pack |
| `bgm_main` 备选 | Mirrorshade（dub techno 循环） | cinameng | https://opengameart.org/content/mirrorshade |

## 音效（后续）
脚步、掷骰、命中、召唤等音效可放 `assets/audio/sfx/` 文件夹，用 `sfx_` 前缀命名。

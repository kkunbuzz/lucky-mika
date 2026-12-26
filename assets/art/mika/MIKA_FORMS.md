# 米卡双形态（枪形态 / 近战形态）

> **状态：整体作废（2026-12-04 用户裁决 v5）。枪形态取消，米卡只有纯近战一种形态。**
>
> 本文件保留作为历史档案，**不得再据此生成任何美术**。当前有效设定见 `assets/art/mika/MIKA_CANON.md` v5。
>
> 作废原因：本项目自 2025-12 起已是纯近战（`docs/SPEC.md`：「本项目当前为纯近战」），`docs/workstreams/art-mika/PIXELLAB_ANIMATION_PROMPTS.md` v2 也已把枪形态整套砍掉、只维护一个无枪 PixelLab group。本文件是唯一还在维护旧双形态口径的地方。
>
> v5 同步变更：① 取消枪形态，双手空空、无武器；② 腿部去掉全部装饰（无吊袜带、无心形膝贴、无横条袜），角色右腿=纯黑过膝长袜，角色左腿=光腿；③ 枪形态原型 `assets/art/mika/pixellab/proto_idle_gun/` 只作历史档案，**不作参考图**。

---

## 一、现有原型资产（历史档案）

| 形态 | PixelLab group_id | 本地存档 |
|---|---|---|
| 枪 | `a7e7b6a7-c6c4-4c9b-bc92-95ee9854b491` | `assets/art/mika/pixellab/proto_idle_gun/`（metadata + south/east） |
| 近战 | `96ba8aca-ff83-4938-808f-79cbbd509d15` | `assets/art/mika/pixellab/proto_idle_melee/`（metadata + south/east） |

共同参数：**256×256、8 方向、low top-down、mannequin 模板**、透明背景、alpha 仅 0/255、正面 31 色 / 其余方向约 46 色、角色可见高 147–159px。

用户原始导出目录（只读，未入库）：`~/Downloads/Chibi_girl_about_2.5_heads (gun)/`、`~/Downloads/Chibi_girl_about_2.5_heads （no gun)/`。

诊断图（人眼复核用，下划线开头=临时件）：
`_pixellab_idle_contact.png`（双形态 8 方向总览）、`_pixellab_eye_compare.png`（眼睛差异）、`_pixellab_body_compare.png`（身体差异）、`_gun_crop_gun.png` / `_gun_crop_nogun.png`。

---

## 二、两形态真正的差异

1. **枪**：黑色手枪握在**角色左手**（正面时在**画面右侧**腰旁），枪口朝下。近战形态完全没有枪，双手空手。
2. **眼睛**：枪形态保留**硬黑色瞳孔/内眼像素**，眼神更警觉；近战形态去掉这组硬黑像素，仍是绿色、冷静。
3. 除此之外正面**没有别的差别**——正面两张图逐像素差约 341 px，全部落在枪和眼睛这两处。这一版的质量是可用的。

## 三、已知问题（必须知道，别当前提）

- **正面（south）一致，侧面/背面不一致。** 非正面方向两张图差 5,400–7,000 px，漂移范围包括帽子、腿、轮廓，不只是枪和眼睛。
- 结论：**不要把两套 8 方向直接当换装版本切来切去**，否则换形态时侧身/背身会"跳"。
- 现阶段定位：**原型形态基准**。正式接入前二选一：
  1. 以其中一套为基准，重出另一套（推荐，成本低）；
  2. 只做局部改：在 east 图上手工去枪 / 补枪 + 改眼，逐帧对齐。
- 游戏只需要 **east（朝右）**，所以真正要修的方向只有 1 个，问题可控。

## 四、PixelLab 提示词口径（重要经验）

- PixelLab 的 Character Description 用**角色自身的左右**（her left / her right）最稳，不要写"画面左右"。
- 已经验证：写 `pink heart clip on her left bangs`，在**正面图里就出现在画面右侧**，与 MIKA_CANON 的"刘海画面右侧心形发夹"完全一致。
  所以：**canon 用画面侧描述验收，提示词用 her left / her right 描述生成**。
- 视角固定 **low top-down**（不是 high top-down）。
- 提示词里**不要写** "sword""blade""energy blade""glow" 之类，PixelLab 会真的给你加一把武器/特效。

## 五、形态差异写法（追加到共同描述之后）

**枪形态（追加句）**
`She holds a black pistol in her left hand, low at her side, muzzle pointing down. The pistol never leaves her hand and there is only one pistol. Eyes have crisp hard black pupil pixels, alert expression.`

**近战形态（追加句）**
`Both hands are empty: no gun, no weapon, no holster, nothing in her hands. Eyes are plain calm green with no hard black pupil pixels.`

## 六、验收要点（两形态通用）

1. 2.5 头身、粉双马尾+薄荷绿渐变卷梢、黄绿发绳；
2. 薄荷绿猫耳针织帽 + 左（画面右）侧粉蝴蝶结贴片 + 顶缝粉色卷丝带；
3. 黑耳麦 + 麦克风从她左脸颊（画面右）伸向嘴边；
4. 奶油白 oversize 卫衣、卡其袋鼠兜、黑水手领双薄荷绿镶边、胸前粉蝴蝶结、**她左袖（画面右）**粉色心形贴布；
5. 黑百褶裙 + 薄荷绿裙摆线；
6. **她右腿**（正面=画面左）黑过膝袜+粉吊袜带；**她左腿**（正面=画面右）粉白横条及膝袜+粉心形膝贴；灰袜即弃；
7. 黑军靴 + 薄荷绿鞋带；
8. 枪形态：枪在她左手、枪口朝下、不脱手、不出现第二把；近战形态：绝对无枪无武器；
9. 平涂、同色系暗描边、无抗锯齿、透明背景、无地面阴影、无 FX、无文字。

## 七、变更记录

- 2026-11-29 建立：记录双形态原型（正面一致、侧面待重制）、PixelLab 提示词 anatomical 口径、group_id 与本地存档位置。

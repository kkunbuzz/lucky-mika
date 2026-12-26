# 美术资源 (Art)

已由 `tools/generate_art.py` 自动生成，从你的手绘照片（`_reference/` 下的 HEIC/PNG）转成像素风。

## 目录说明

```
assets/art/
├── mika/              女主角米卡（从你的手绘提取）
│   ├── mika_3223_sprite_48x64.png      透明底线稿（1x 像素格）
│   ├── mika_3223_sprite_48x64_4x.png   4x 放大预览
│   ├── mika_3223_sprite_64x96.png      透明底线稿（更大）
│   ├── mika_3223_sprite_64x96_4x.png
│   ├── mika_3223_pixel_64x96.png       白底深色像素线稿
│   ├── mika_3223_pixel_64x96_4x.png
│   └── …（3225 同理）
├── weapons/           三把武器枪（像素画，右侧为枪口）
│   ├── gun_pierce.png      穿透（电磁轨道枪）
│   ├── gun_lightning.png   闪电链（特斯拉电弧枪）
│   ├── gun_machine.png     机枪（弹匣 + 散热枪管）
│   └── gun_*_4x.png        各自的 4x 放大预览
├── contact_sheet.png  全部素材总览图
└── _reference/        你的原始参考照片（转好的 PNG）
```

## 命名约定
- `mika_3223` / `mika_3225` 对应你提供的两张参考图 `IMG_3223`、`IMG_3225`（两张都做了，请挑更像米卡那张）。
- `sprite` = 透明底线稿（可直接做游戏精灵）；`pixel` = 白底深色像素线稿（看清线条用）。
- 武器均为 32×18 的原生像素格，`_4x` 是 128×72 的预览。

## 如何重新生成 / 调整
```bash
# 用项目内 Python 运行
python tools/generate_art.py

# 常用参数：
python tools/generate_art.py --noise-thr 10   # 铅笔太淡→调大(去噪)；线条太碎→调小
python tools/generate_art.py --ncolors 12     # 像素化调色板颜色数
```
- 生成脚本读取 `assets/art/_reference/` 下的 `.png`（或 `.heic`）。
- 读取 HEIC 依赖 `pillow-heif`，已随项目放在 `tools/../.py-deps`，脚本会自动加载。

## 说明
- 米卡部分是从照片自动“提线 + 像素化”，**保真**你的手绘；如果你的铅笔稿很淡，可调大 `--noise-thr` 让线条更干净。
- 需要上色、描粗、或改成带枪的立绘，把最终选定的参考图告诉我即可继续迭代。

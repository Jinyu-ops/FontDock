# ADR 0008：字体风格识别与行缩略图缓存

- 状态：已接受
- 日期：2026-12-14
- 关联：`app/src/Style.swift`、`app/src/ThumbnailCache.swift`、`app/src/SpecimenText.swift`

## 背景

用户要求把语言 / 类别 / 状态做得更细，并在导入时识别风格。

先实测了本机 74 个字体文件：

- OS/2 表 74/74 都有；
- PANOSE 非零 56/74；
- bSerifStyle 有值 26/74；
- **bProportion 有值 1/74**、bContrast 10/74；
- name 表里 geometric / rounded / didone 命中 **0**。

再试字形几何分析：CoreText 路径数出的「双层 a」与「单层 a」都是 1 个洞；光栅化 + 连通域检测在本机字体上同样区分不出来（Inter 双层 a 与 Bungee 单层 a 都返回 1 个洞）。靠它判「几何」会乱标。

## 决策

- 风格标签分两组：**自动**（geometric / humanist / condensed / extended / black / rounded / slab / didone）与**手动**（retro / funny / tech / elegant）。
- 自动识别只做三件可验证的事：
  1. 名字关键词（rounded / maru / slab / didone / geometric / futura / condensed / extended …）；
  2. H 的宽高比（< 0.62 判窄体）；
  3. 竖笔画厚度 / 大写高度（> 0.5 判「设计上超粗」的展示字体，Bold 字重不触发）。
- 判不出来的**留空**，不做概率猜测；详情弹窗里可手动增删，人工值优先于自动值（`styleOverride`）。
- 行缩略图缓存放**字体库根目录的 `.fontdock-cache/rows/`**（用户指定）。key 含字体路径、face、文件修改时间、文字、字号、颜色、行尺寸；换字体文件自动失效。库不可写时回退 `~/Library/Caches/FontDock/rows`。
- 缓存只存行预览位图（PNG），`NSCache` 内存层 500 张 / 64MB 上限，PNG 编码与写盘放后台。

## 结果与代价

- 本机 19 个真实字体里自动识别出 2 个（Bungee 粗黑、Zen Maru Gothic 圆体）；其余留空。覆盖率低，但不会把「现代无衬线」误标成「几何」。
- 缓存首次滚动每行仍要栅格化一次（24MB 字体约 2ms），之后命中内存/磁盘直接贴图。

## 什么时候重新考虑

- 找到可靠的多层 a / g 检测（或字体自带更完整的设计分类）后，把 geometric / humanist 加回自动识别。
- 缓存条数过千、PC 磁盘占用明显时，加 LRU 上限和「只保留最近 90 天」的清理策略。

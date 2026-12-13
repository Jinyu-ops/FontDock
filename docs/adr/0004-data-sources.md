# ADR 0004：目录用 fontsource，字体文件用 google/fonts

- 状态：已接受
- 日期：2026-12-13
- 关联：DETAILS.md、ADR 0002

## 背景

需要一个可维护的开源字体目录，同时保证下载到的字体是**全量**的（不是网页子集）。这两件事不能交给同一个接口。

## 已验证事实（2026-12-13）

| 事实 | 证据 |
|---|---|
| fontsource 目录有 2,258 个 family | `GET api.fontsource.org/v1/fonts` 返回 2,258 条，577KB |
| 许可分布：2,211 OFL / 36 Apache / 5 UFL / MIT / CC0 / Unlicense | 同上，按 `license` 字段统计 |
| fontsource 的 ttf 是子集 | `inter@latest/latin-400-normal.ttf` 66KB，缺 U+0416 |
| Google CSS（老 UA）的 ttf 也是子集 | gstatic ttf 66KB，缺 U+0416 |
| google/fonts 仓库的可变 ttf 是全量 | `ofl/inter/Inter[opsz,wght].ttf` 876KB，含 U+0416 |
| jsDelivr 可稳定取 google/fonts 文件 | 本次实测下载成功 |

## 决定

1. **目录元数据**：发布时拉 fontsource `/v1/fonts`，生成版本化快照，随 App 发（只读数据，不打包字体）。
2. **字体文件**：按需从 google/fonts 仓库取全量 ttf/otf（jsDelivr CDN），落本地 vault。
3. **索引构建**：构建期对每个 family 抓 `METADATA.pb`，解析 `filename`，生成 `family → files[] + sha256 + size`。
4. **Fontshare**：v1 不做；v2 只做“官方源下载”，绝不打包（ITF FFL）。

## 数据管线

```
fontsource /v1/fonts
  → catalog.json（id/family/category/license/subsets/variants/lastModified）
  → 对每个 family：google/fonts 的 ofl|apache|ufl/<id>/METADATA.pb
  → files[]（path, sha256, size）
  → 发布时快照（catalog + files）
运行时：
  选中 family → 查 files[] → jsDelivr 下载 → 校验 → vault → 注册
```

- 路径回退顺序：`ofl/<id>` → `apache/<id>` → `ufl/<id>`。
- 版本 pin：记录 google/fonts 提交或文件哈希；上游变更时 diff 提示。
- CDN 回退：jsDelivr 失败 → GitHub raw（不稳，仅兜底）。

## 禁止

- 不用 fontsource / gstatic 的 ttf 当桌面字体（子集，缺字）。
- 不把字体文件打进 App 包（体积与许可都不可控）。
- 不打包 Fontshare 的 ITF FFL 字体。
- 不修改字体名、不做子集化后再分发。

## 许可与合规

- 每个 family 保留 `license`、`source`、版权声明；UI 可查。
- OFL：随附许可文本，保留字体名，不单独售卖字体。
- Apache/MIT/CC0/Unlicense：保留声明。
- UFL：可再分发，但不是 OSI；UI 标注清楚。
- 用户手动导入的本地字体只存引用，不复制、不再分发。

## 风险与待验证

1. `METADATA.pb` 抓取 2,258 次，构建耗时与失败率待测（可用并发 + 重试）。
2. jsDelivr 对大文件（CJK 5–20MB）的限制待测；失败需回退 GitHub raw。
3. 上游目录/文件名变化；用哈希与版本快照兜底。
4. 部分 family 的 `id` 与 google/fonts 目录名不一致；构建时报错并跳过，不猜。
5. 字体文件损坏/伪造：SHA256 + 字体头解析双重校验。

## 代价

- 目录快照需要随上游更新（发布节奏绑定）。
- 首次下载依赖网络；离线只能用手头已缓存的 family。

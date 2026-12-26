# 案例 2 · 需求卡 → 2~3 套 BOM

**状态（2026-12-17）：BOM 生成器已实现并通过离线自测**（所有者：员工 B，截止 12/31）

当前样例：原理图最小闭环的 3 颗器件（R1/R2 = 10kΩ 0603，C1 = 100nF 0603），产出 2 套方案：
- **方案 A 基础件优选**：R1/R2=C25804（Basic），C1=C14663（Basic）→ 扩展件 0 种，换料费 0 元；
- **方案 B 品牌替代**：R1/R2=C98220（Extended，国巨 10k 0603），C1=C14663（Basic）→ 扩展件 1 种，换料费 20 元，扩展件必给 `suggest_basic_alt = C25804`。

真实 C 编号来自 jlc-smt 商品页人工核对（`parts_catalog.json`，`verified_at=2026-12-17`；分类会变动，下单前须复查）；**本文件不含价格，价格以下单页实时报价为准，不编造**，每行附 `price_source_url` 单价来源页链接。

## 输入

- `parts_catalog.json`：真实 C 编号目录（lcsc_id / name / manufacturer / value / package / spec / part_class / source_url / verified_at）。
- `demand.json`：需求行（设计ator、参数、候选 C 编号）+ ≥2 套方案的选型与差异理由。

## 运行

```powershell
# 生成 BOM（≥2 套方案；换料费、扩展件替代建议自动计算）
# R-4 起：可选后续模块——用户明确说「继续」之后才跑；不带 -UserSaidContinue 会跳过（退出码 3）
pwsh -NoProfile -File .\agent\build_bom.ps1 -UserSaidContinue

# 离线自测（不需要密钥、不联网）：方案数、C 编号、part_type、换料费可复算、替代件为 Basic、反例必报错
pwsh -NoProfile -File .\agent\selftest_bom.ps1
```

## 输出

`tests/case2_bom/output_bom.json`（每次运行覆盖）：`options[]` 每项含 `items`（designator / lcsc_id / name / spec / part_type / suggest_basic_alt / price_source_url）、`bom_hash`、`distinct_extended_types`、`extended_lcsc_ids`、`rework_fee_cny`、`rework_fee_formula`、`lcsc_coverage`、`basic_ratio`、`price_note`。

## 预期结果（selftest_bom.ps1 自动断言）

- `options_count >= 2`，每套有差异理由；
- 每行 `lcsc_id` 匹配 `^C\d+$`，`part_type ∈ {basic, extended, unknown}` 且与目录 `part_class` 一致；
- `rework_fee_cny = 扩展件种类数（按 lcsc_id 去重）× 20` 可复算；
- 扩展件必须有同参数（value + package）基础件候选，并在 `suggest_basic_alt` 给出该 C 编号；找不到时写 `TODO` 说明，不编造；
- 反例：引用目录外 C 编号、或方案数不足 2 套时，生成器必须报错退出。

## 尚未完成

- S1 的 `getByLcscIds` 反查日志与 S6 的"关键词检索 vs C 编号检索"对比日志未做；需求卡冻结（R4）未实现，当前样例用 `demand.json` 而非冻结需求卡。
- 价格/库存实时抓取未做（只给来源链接与 TODO 说明）。

## 验收口径

见 `docs/acceptance.md` S1 ~ S6。
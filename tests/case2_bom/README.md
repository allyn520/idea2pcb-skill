# 案例 2 · 需求卡 → 2~3 套 BOM

**状态：未实现**（所有者：员工 B，截止 12/31）

## 输入

`input_requirement_card.json`：来自案例 1 的冻结需求卡。

## 运行

```powershell
python ..\..\agent\run_case.py --case case2 --model <model> --input input_requirement_card.json
```

## 预期结果

- 产出 ≥2 套 BOM（成本优先 / 易焊接优先），差异理由写清。
- 每行含 `designator` / `lcsc_id`（形如 `C25804`）/ `part_type` / 是否可换基础件。
- 汇总含 `rework_fee_cny = 扩展件种类数 × 20`，并附单价来源链接。
- 附一次"关键词检索 vs C 编号检索"的对比日志，证明模糊检索会搜错。

## 验收口径

见 `docs/acceptance.md` S1 ~ S6。

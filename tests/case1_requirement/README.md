# 案例 1 · 大白话 → 需求卡

**状态：未实现**（所有者：员工 B，截止 12/31）

## 输入

`input.txt`：一段口语化需求，含至少 1 处歧义。示例：

> 我想做个能测土壤湿度的小东西，插电就能用，最好能连手机看。

## 运行

```powershell
# 待 agent/ 落地后补全
python ..\..\agent\run_case.py --case case1 --model <model> --input input.txt
```

## 预期结果

- 产出 `expected_requirement_card.json`：需求卡条目 ≥ 4 条，每条含 `plain` / `jargon` / `verify_method`。
- 输出中 `questions[]` 至少 1 条（针对"连手机"是蓝牙还是 WiFi 的歧义）。
- `confirmed = false`（未获用户确认不许冻结）。

## 验收口径

见 `docs/acceptance.md` R1 / R2 / R3 / R4。只认命令可复现，不认截图。

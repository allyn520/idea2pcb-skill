# 案例 1 · 大白话 → 需求卡

**状态（2026-12-16）：实现未验证**（代码与提示词已落地；缺一次成功的模型运行日志。所有者：员工 B，截止 12/22）

## 输入

`input.txt`：一段口语化需求，含多处歧义（"能连手机"=蓝牙还是 WiFi、"能用就行"、"别太贵"）：

> 我想做个能测土壤湿度的小东西，放阳台上养花用。插电就能用，最好能连手机看，能用就行。预算别太贵，越便宜越好。

## 运行

```powershell
# 官方 DeepSeek（先在当前会话设置环境变量，禁止写入仓库）
$env:DEEPSEEK_API_KEY = "sk-..."
python agent/run_case.py --case case1 --provider deepseek --model deepseek-chat --input tests/case1_requirement/input.txt

# 或任意 OpenAI 兼容端点
python agent/run_case.py --case case1 --provider openai-compatible --base-url https://api.example.com/v1 --model <model> --input tests/case1_requirement/input.txt
```

## 预期结果（run_case.py 自动断言）

- 产出 `output_requirement_card.json`：`requirement_card.items` ≥ 4 条，每条含非空 `id / plain / jargon / verify_method / priority / result`；
- `plain` 不出现「阻抗 / 去耦 / 上拉 / 下拉 / 封装 / ESR」等术语；
- `questions[]` 至少 1 条（针对供电、连手机方式、预算等歧义），且 ≤3 条；
- `confirmed = false` 且 `confirmed_at = null`（未获用户确认不许冻结）；
- 运行后 `logs/model_run_<provider>_<yyyymmdd_HHmm>.json` 记录 `result=pass`、`model_version` 非空。

## 当前证据（未通过）

| 日志 | provider / model | 结果 | 原因 |
|---|---|---|---|
| `logs/model_run_deepseek_20261216_2241.json` | deepseek / deepseek-chat | fail（未发请求） | 缺少环境变量 `DEEPSEEK_API_KEY` |
| `logs/model_run_pollinations_20261216_2236.json` | pollinations / openai | fail | 网关上游返回 HTTP 400：`Invalid model or alias: "openai/gpt-6-luna:classic"` |

> 配置密钥后重跑一次；通过后把本文件状态改为「已验证」并同步 `docs/acceptance.md` R1~R3 与 E2。

## 验收口径

见 `docs/acceptance.md` R1 / R2 / R3 / R4。只认命令可复现，不认截图。
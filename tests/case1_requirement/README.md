# 案例 1 · 大白话 → 需求卡

**状态（2026-12-17）：已验证**（真实调用 DeepSeek：`logs/model_run_deepseek_20261217_2210.json`，`result=pass`，`model_version=deepseek-flash`；所有者：员工 B）

## 输入

`input.txt`：一段口语化需求，含多处歧义（"能连手机"=蓝牙还是 WiFi、"能用就行"、"别太贵"）：

> 我想做个能测土壤湿度的小东西，放阳台上养花用。插电就能用，最好能连手机看，能用就行。预算别太贵，越便宜越好。

`standard_answer_soil_moisture.json`、`standard_answer_watering_reminder.json`：A-06 两份手写标准答案需求卡（人话/行话双列 + 判定方法），用于对照模型输出是否"看着像对"；两份都能通过 `agent/selftest.ps1` 的同一套断言。

## 运行

```powershell
# 先在当前会话设置环境变量（密钥只放环境变量，禁止写进仓库/日志/截图）
$env:DEEPSEEK_API_KEY = "你的密钥"

# PowerShell 版（本机推荐；不需要 Python）
pwsh -NoProfile -File .\agent\run_case.ps1 -Case case1 -Provider deepseek -Model deepseek-chat -InputFile .\tests\case1_requirement\input.txt

# Python 版（Python 3.10+；与 ps1 版等价的日志字段与断言）
python .\agent\run_case.py --case case1 --provider deepseek --model deepseek-chat --input .\tests\case1_requirement\input.txt

# 离线自测（不需要任何密钥、不联网）：断言正反例 + 缺密钥路径 + 标准答案 + 密钥形态扫描
pwsh -NoProfile -File .\agent\selftest.ps1
```

说明：DeepSeek 的 `deepseek-chat` 是推理模型，调用必须显式带 `max_tokens`（ps1/py 默认 6000）；服务端会在响应 `model` 字段回显真实模型标识（实测为 `deepseek-flash`），日志的 `model_version` 记录该回显值；若 `content` 为空，记 `fail_reason="content 为空（推理 token 占用）"` 并最多重试 2 次。

## 预期结果（run_case.ps1 / run_case.py 自动断言）

- 产出 `output_requirement_card.json`：`requirement_card.items` ≥ 4 条，每条含非空 `id / plain / jargon / verify_method / priority / result`；
- `plain` 不出现「阻抗 / 去耦 / 上拉 / 下拉 / 封装 / ESR」等术语；
- `questions[]` 至少 1 条（针对供电、连手机方式、预算等歧义），且 ≤ 3 条；
- `confirmed = false` 且 `confirmed_at = null`（未获用户确认不许冻结）；
- 运行后 `logs/model_run_<provider>_<yyyymmdd_HHmm>.json` 记录 `result=pass`、`model_version` 非空、`usage` 有数字、`output_digest` 非空。

## 当前证据（2026-12-17）

| 日志 / 输出 | provider / model | 结果 | 说明 |
|---|---|---|---|
| `logs/model_run_deepseek_20261217_2210.json` | deepseek / deepseek-chat（回显 `deepseek-flash`） | **pass** | 耗时 5086 ms；`usage.total_tokens=1837`（prompt 783 / completion 1054）；输出 5 条需求 + 3 条追问，断言 0 错误 |
| `tests/case1_requirement/output_requirement_card.json` | — | 产出 | `output_digest=1db3037d…`，与日志一致 |
| `logs/model_run_deepseek_20261217_2209.json` | deepseek / deepseek-chat | fail（保留） | 首次调用已拿到 `deepseek-flash` 响应，但 ps1 初版把单元素 `choices` 数组展开导致误判"缺少 choices"；修正后重跑通过 |
| `logs/model_run_deepseek_20261216_2241.json` | deepseek / deepseek-chat | fail（保留） | 当时缺少环境变量 `DEEPSEEK_API_KEY`，未发起请求 |
| `logs/model_run_pollinations_20261216_2236.json` | pollinations / openai | fail（保留） | 匿名网关上游返回 HTTP 400 |

## 验收口径

见 `docs/acceptance.md` R1 / R2 / R3（已验证）与 R4（未实现：需求冻结）。只认命令可复现，不认截图。
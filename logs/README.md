# logs/ —— 模型运行日志

每次模型运行写一个文件：`model_run_<provider>_<yyyymmdd_hhmm>.json`

必须含：

```json
{
  "provider": "厂商名",
  "model_name": "模型名",
  "model_version": "版本号或 API 返回的版本标识",
  "started_at": "ISO8601",
  "duration_ms": 0,
  "command": "实际执行的命令（含参数，去掉密钥）",
  "input_case": "case1|case2|case3",
  "input_digest": "输入文件 sha256",
  "output_digest": "输出文件 sha256",
  "output_path": "产出文件路径",
  "result": "pass|fail",
  "fail_reason": ""
}
```

规则：

1. **密钥一律脱敏**，出现 API 密钥串 / `Bearer` 之类的字段必须打码后再提交。
2. 失败也要写日志，`fail_reason` 写清是接口不兼容、工具调用不支持，还是输出不合规。
3. 日志是兼容性矩阵的唯一证据来源，`docs/model_matrix.md` 的每一行都要能指回一个日志文件。

## 现有日志

| 文件 | provider / model_name | 结果 | 说明 |
|---|---|---|---|
| `model_run_deepseek_20261217_2210.json` | deepseek / deepseek-chat（`model_version=deepseek-flash`） | **pass** | 2026-12-17 真实调用；耗时 5086 ms，`usage.total_tokens=1837`，`output_digest` 非空；产出 `tests/case1_requirement/output_requirement_card.json`（5 条需求 + 3 条追问） |
| `model_run_deepseek_20261217_2209.json` | deepseek / deepseek-chat | fail（保留） | 已收到模型响应，但 ps1 初版把单元素 `choices` 数组展开导致误判"响应缺少 choices[0].message.content"；修脚本后重跑通过 |
| `model_run_deepseek_20261216_2241.json` | deepseek / deepseek-chat | fail（历史） | 缺少环境变量 `DEEPSEEK_API_KEY`，未发起请求（`duration_ms=0`） |
| `model_run_pollinations_20261216_2236.json` | pollinations / openai | fail（历史） | 匿名网关上游返回 HTTP 400：`Invalid model or alias: "openai/gpt-6-luna:classic"` |

> 2026-12-17 起 `deepseek` 已有 `result=pass` 成功日志，R1~R3 / E2 升级为「已验证」；其余历史 fail 日志继续保留，用于说明失败路径与排错过程。复跑命令：
> `pwsh -NoProfile -File agent/run_case.ps1 -Case case1 -Provider deepseek -Model deepseek-chat -InputFile tests/case1_requirement/input.txt`
> （或等价的 Python 版 `python agent/run_case.py --case case1 --provider deepseek --model deepseek-chat --input tests/case1_requirement/input.txt`）

## 多轮人话对话日志（R-2，2026-12-19 起）

`agent/chat_layman.ps1` 每跑一次写 `logs/chat_layman_<yyyyMMdd_HHmm>[_<tag>].json`：

- 字段：`provider` / `model_name`（请求的模型）/ `model_version`（响应顶层 `model`，如 `deepseek-flash`）/ `started_at` / `finished_at` / `duration_ms` / `command` / `prompt_file` / `prompt_version` / `prompt_sha256` / `round_count` / `rounds[]`（每轮 `user` / `assistant` / `usage` / `at` / `duration_ms`）/ `total_usage` / `result`。
- 密钥只从环境变量读，落盘前脱敏；`command` 里不含密钥。
- 复跑命令（仓库根目录）：
  `pwsh -NoProfile -File agent/chat_layman.ps1 -Provider deepseek -Model deepseek-chat -InputFile tests/chat_layman/soil_moisture_replay.txt`
- 离线自测（mock，不联网不需要密钥）：`pwsh -NoProfile -File agent/selftest_chat_layman.ps1`

### 现有 chat_layman 日志

| 文件 | 场景 | 轮数 | 结果 | 说明 |
|---|---|---|---|---|
| `chat_layman_20261219_2301_main.json` + `..._main_transcript.md` | 主流程（土壤湿度，含 ①理解确认 → ②认知确认 → ③授权确认） | 11 | **pass** | `model_version=deepseek-flash`，总 tokens 55333；含确认页、未定项单列、取舍摘要 |
| `chat_layman_20261219_2300_undecided.json` | D-1 未定项场景（供电没定） | 8 | **pass** | 确认页表下「这几件还没定：供电方式（插电还是电池）」，合计 ¥24 不含未定项 |
| `chat_layman_20261219_2300_skip.json` | E-3 跳过校准（连说三次「别问了」） | 5 | **pass** | 日志有「校准状态：用户跳过」，不卡住、不重复劝 |
| `chat_layman_20261219_2304_pro.json` + `..._pro_transcript.md` | P-1 专业支线（24V→5V / 3A / CAN / 40×30mm；提示词 `pro_landing_gate.md`） | 3 | **pass** | 五段结构齐全（电路思路 / 器件 / 替代与代价 / 风险 / 成本）；第 2 轮照用户的 MP2315 + TJA1050 只标风险；第 3 轮不画板不推销；无小白话术 |

### v0.4.0 日志（2026-12-20）

| 文件 | 场景 | 轮数 | 结果 | 说明 |
|---|---|---|---|---|
| `chat_layman_20261220_1509_turtle_v040.json` + `..._turtle_v040_transcript.md` | A 线六步（`requirement_gate.md` v6，输入 `tests/chat_layman/turtle_7_v040.txt`） | 7 | **pass** | `model_version=deepseek-flash`，总 tokens 26213；轮 1 身份分流问句原句；轮 2 复述 + 认知提升 2 条 + AskUserQuestion（纯文本 API 下为工具调用文本，降级形态）；轮 6 理解回显 + 确认选项卡；轮 7 五段式 ①~⑤（合计约 160–225 元「预估，能改」、可替换项与代价、不画时给可交付文档） |
| `chat_layman_20261220_1510_pro_v040.json` + `..._pro_v040_transcript.md` | B 线专业支线（`pro_landing_gate.md` v2，输入 `tests/chat_layman/pro_24v_replay.txt`） | 3 | **pass** | `model_version=deepseek-flash`，总 tokens 11116；每轮三段式（思路 / 选型 / 风险）；指定 MP2315 + TJA1050 只标风险；第 3 轮说不用画 → 不推销画板；无大白话场景 |

> `logs/layman_turtle_20261220_director.md` 是总监 12-20 的 v0.3.0 小乌龟 7 轮基线日志，保留作对照；v0.4.0 口径以 `*_v040` 两份为准。
## 决策记录（Decision Log）

- 每次对话的取舍记录落 `logs/decision_log_<yyyyMMdd_HHmm>.md`（模板 `agent/prompts/decision_log_template.md`）。
- 已产出：`logs/decision_log_20261219_2301.md`（防水 / 看数方式 / 供电 / 探针精度 4 条，理由均为用户原话）。

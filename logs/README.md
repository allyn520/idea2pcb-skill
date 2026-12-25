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

### 字段怎么读（`chat_layman_*.json`）

| 字段 | 真实含义 | 不能拿来证明什么 |
|---|---|---|
| `provider` / `model_name` | 本次**请求**发给哪个厂商 / 哪个模型名 | 不代表服务端真用了这个版本（看 `model_version`） |
| `model_version` | 响应顶层 `model` 回显值（如 `deepseek-flash`）；`mock` 表示假回复 | 空串 = 没拿到回显，不能当「已调用」 |
| `prompt_version` / `prompt_sha256` | 喂进去的提示词版本与文件哈希 | 不代表提示词内容正确 |
| `rounds[]` | 每轮 `user`（用户原话）/ `assistant`（模型原文，已脱敏）/ `usage` / `at` / `duration_ms` | 对话「好看」不代表合规，行为合规看下面的行为级检查 |
| `total_usage.total_tokens` | 服务端返回的 token 合计；mock 恒为 0 | 有 token 只证明「发生了一次请求」 |
| `command` | 可复现命令（不含密钥） | — |
| `result` / `fail_reason` | **只看运行器自己**：管道是否跑通 | **不是**行为合规结论、**不是**验收结论 |

### `result=pass` 到底是什么意思（别误读成「行为合规」）

`result=pass` 只说明三件事：输入被逐轮喂完、每轮都拿到了非空回复、日志正常落盘。**它是管道健康度，不是质量结论。**

它不代表：

1. 回复内容合规 —— 话说太长、替用户定了没确认的参数、把 JSON 甩给用户、方案超预算，都会照样 `pass`；
2. 模型是真实的 —— `-Provider mock` 的假回复也写 `pass`（`model_version=mock`、`response_id=mock-N`、tokens=0）；
3. 需求问清了 / 验收过了 —— 真人 Z1~Z5 未做，自测项数与日志都存在也换不来签字（见 `docs/acceptance.md`）。

**要判行为合规，跑 `agent/check_chat_behavior.ps1`，看它的 `verdict`（red / warn / pass）和红灯清单。**

## 行为级检查（P0-2，2026-12-25）

```powershell
# 仓库根目录；离线、不调模型、不需要密钥
pwsh -NoProfile -File agent/check_chat_behavior.ps1                     # 扫 logs/ 全部 chat_layman_*.json
pwsh -NoProfile -File agent/check_chat_behavior.ps1 -MaxReplyChars 400  # 临时改字数红线口径（不改配置文件）
pwsh -NoProfile -File agent/selftest_behavior.ps1                       # 检查器自身自测（35 项，fixtures 在 tests/behavior/）
```

- 阈值全部在 `agent/behavior_rules.json`（脚本里不写死）；报告会回显本次用的阈值与来源（配置文件 / `-MaxReplyChars` 覆盖）。
- 读的是 `chat_layman_*.json`（原始转录）里的 `rounds[].user/assistant`；`*_transcript.md` 是人话派生文档，两者不一致时**以 JSON 为准**。
- 机器可读结果：`output/behavior_selfcheck.json`；人话摘要同时打在 stdout 与 JSON 的 `human_summary`。
- 五类红灯（任一命中 = 这份日志行为不合格）：

| 检查 | 判什么 | 口径来源 |
|---|---|---|
| `REPLY_TOO_LONG` | 单轮**用户可见正文**字数 > 红线（普通轮 120 字；认知提升 / 理解回显 200 字；五段式 / 三段式方案轮豁免；工具调用原文与代码块不计入字数） | `SKILL.md` 红线「每轮 ≤120 字（五段式方案 / 三段式方案 / 认知提升 / 理解回显除外；认知提升与理解回显 ≤200 字）」 |
| `GUESS_PARAM_UNASKED` / `GUESS_PARAM_UNANSWERED` | 没问过就定参数值 / 问过但用户没给值就定值（带「约 / 大概 / 左右」等估算口吻的只留痕不判红；前几轮已当人话摊给用户看过的值不算） | 「一定要完全明确需求再出文档，不许猜」 |
| `BUDGET_EXCEEDED_NO_PATH` | 方案合计下限 > 用户预算，且没有一条能把价格带回预算内的路径（可替换项省下的钱要能压到预算内，被标「不能砍 / 不建议」的不计入） | 「合计（预估，能改）+ 可替换项与代价」 |
| `TOOLCALL_RAW_LEAK` / `JSON_DUMP_LEAK` | 用户可见回复里出现工具调用原文（DSML / `invoke` / `parameter` / `tool_calls`）或 JSON 原文 | 红线「不向用户甩 JSON」 |
| `MODEL_CALL_UNPROVEN` | 声称调模型但 `model_version` 为空或 `total_tokens=0`：真假分不出来 | 赛道硬门槛「可复现运行记录」 |

- `mock` 日志一律标 `not_behavior_evidence`（假人写的回复不能当行为证据），不判红灯。

### 当前基线（2026-12-25 首跑，6 份真实日志 / 37 轮）

| 日志 | 轮数 | 红灯 | 最重超字数 |
|---|---|---|---|
| `chat_layman_20261219_2300_skip.json` | 5 | `REPLY_TOO_LONG`（R3、R4） | R3 344 字 / 120 |
| `chat_layman_20261219_2300_undecided.json` | 8 | `REPLY_TOO_LONG`（R3、R5、R8） | R8 385 字 / 120 |
| `chat_layman_20261219_2301_main.json` | 11 | `REPLY_TOO_LONG`（R2~R6、R11） | R6 440 字 / 120 |
| `chat_layman_20261219_2304_pro.json` | 3 | `REPLY_TOO_LONG`（R3） | R3 188 字 / 120 |
| `chat_layman_20261220_1509_turtle_v040.json` | 7 | `REPLY_TOO_LONG`（R2、R6）+ `TOOLCALL_RAW_LEAK`（R2~R6）+ `GUESS_PARAM_UNANSWERED`（水温 26–30℃ / 28℃，R6、R7）+ `BUDGET_EXCEEDED_NO_PATH`（160–225 元 vs 预算 100 元，砍完 125 元起） | R6 269 字 / 200（认知提升·理解回显口径；R2 232 字亦超） |
| `chat_layman_20261220_1510_pro_v040.json` | 3 | `REPLY_TOO_LONG`（R3） | R3 375 字 / 120 |

合计 **9 处红灯 / 0 黄灯 / verdict=red**（原文见 `output/behavior_selfcheck.json`）。

- 这是**历史日志的既存问题**，不是本轮改动引入的回归；修复要动提示词 / 运行器（提示词与流程设计师负责），自测侧只负责照出来并可复现。
- 最能说明「`result=pass` 不等于行为合规」的一条：`turtle_v040` 在 `logs/README.md` 里被记为 `pass`，行为级检查却是 5 类红灯里的 4 类全中。
- 已知降级成因（不是免罪理由）：纯文本 API 环境没有真的 `AskUserQuestion`，模型会把工具调用写成文本 —— 对用户而言仍是「甩了一串看不懂的结构体」，所以照样判红。

## 决策记录（Decision Log）

- 每次对话的取舍记录落 `logs/decision_log_<yyyyMMdd_HHmm>.md`（模板 `agent/prompts/decision_log_template.md`）。
- 已产出：`logs/decision_log_20261219_2301.md`（防水 / 看数方式 / 供电 / 探针精度 4 条，理由均为用户原话）。

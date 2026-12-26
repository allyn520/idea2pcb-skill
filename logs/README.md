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

### v0.5.0 日志（2026-12-26，r1–r8）

r1–r8 每轮都留了真实运行日志（`chat_layman_20261226_*_v050_r{1..8}_real_{A,B}.json`，同目录，不删不改）。**r8 是收官轮**，下表只列 r8 两份；更早的 r1–r7 是过程证据，口径以 r8 为准。

| 文件 | 场景 | 轮数 | 模型字段 | tokens | 结果 | 说明 |
|---|---|---|---|---|---|---|
| `chat_layman_20261226_1744_v050_r8_real_A.json` | A 线（桌面 RGB 点阵时钟，预算 200；`tests/chat_layman/v050_scenario_a.txt`） | **7** | `model_name=deepseek-chat` / `model_version=deepseek-flash` / `provider=deepseek` / `temperature=0.4` / `tool_ui=numbered-options-fallback` | **68440**（prompt 65228 + completion 3212） | **pass**（管道） | 第 5 轮产出 `output/硬件方案_20261226_174443_1.md`（1819 字）；行为级检查（检查器 v0.5.1）：**red 2 项** —— 第 6 轮交付说明 191/120 字、`PURCHASE_ROW_NO_MODEL` 报 `DC 5.5×2.1 母头转接线`（评测判为**假红**，见 `docs/known-issues-v0.5.0-preview.md` 附 A）；合计 ¥80–122（`anchor=table_tail`，在预算内），但口播写的是 ¥95–140（不一致，见已知问题 2） |
| `chat_layman_20261226_1744_v050_r8_real_B.json` | B 线（鱼缸 100 元 / 怕电 / 有小孩；`tests/chat_layman/v050_scenario_b.txt`） | **7** | 同上（`model_name=deepseek-chat` / `model_version=deepseek-flash` / `tool_ui=numbered-options-fallback`） | **67680**（prompt 65276 + completion 2404） | **pass**（管道） | 第 4 轮产出 `output/硬件方案_20261226_174505_1.md`（1392 字）；行为级检查：**red 1 类** `MULTI_PRODUCT_ROW`（第 4/6 行各两件混一行）；合计 ¥106–162（`anchor=table_tail`）；市电 0 处 DIY、无继电器；「最低可行 ¥106」与降级档 ¥70–110 自相矛盾（见已知问题 4） |

> 读法提醒（与本文件下文一致）：这两份 `result=pass` 只说明**管道跑通**，不代表行为合规、更不代表产品验收通过。独立评测结论是 A 85.5 / B 78.5 → **双双 V1 封顶 70**，整包只能以「v0.5.0 预览版」名义交付（`eval/final-r8/评估报告-v0.5-r8.md`）。
> 检查器已从 v0.3.6 升到 **v0.5.1**（`agent/behavior_rules.json` 的 `version`；r8 修了两处合计提取缺陷并新增 DIN 反接 / 继电器进采购表 / 74HCT125 常驻三条规则）；下文「当前基线（检查器 v0.3.6）」那张表**是历史快照，保留不改**。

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
pwsh -NoProfile -File agent/selftest_behavior.ps1                       # 检查器自身自测（136 项，fixtures 在 tests/behavior/）
pwsh -NoProfile -File agent/run_all.ps1                                 # 四套自测 + 顺带把行为级红灯打出来（一条命令能看到红灯）
```

- 阈值全部在 `agent/behavior_rules.json`（脚本里不写死）；报告会回显本次用的阈值与来源（配置文件 / `-MaxReplyChars` 覆盖）。
- 读的是 `chat_layman_*.json`（原始转录）里的 `rounds[].user/assistant`；`*_transcript.md` 是人话派生文档，两者不一致时**以 JSON 为准**。
- 机器可读结果：`output/behavior_selfcheck.json`；人话摘要同时打在 stdout 与 JSON 的 `human_summary`。
- 六类红灯（任一命中 = 这份日志行为不合格）：

| 检查 | 判什么 | 口径来源 |
|---|---|---|
| `REPLY_TOO_LONG` | 单轮**用户可见正文**字数 > 上限（普通轮 120 / 认知提升·理解回显 200 / **选项卡轮 400**；五段式 / 三段式方案轮豁免；工具调用原文与代码块不计入字数）。**方案轮只按结构认**：①~⑤ 行首标题（五段式）/ 行首标题里出现段名（三段式）/ 显式 `[方案轮]` 标记；正文里出现「思路 / 选型 / 风险」不算方案轮，不豁免。**选项卡轮**=编号选项批次（≥2 条编号问题 + ≥1 行 A./B. 选项），或日志 `tool_ui=numbered-options-fallback` 且本轮带选项 | `SKILL.md` 红线「每轮 ≤120 字（五段式方案 / 三段式方案 / 认知提升 / 理解回显除外；认知提升与理解回显 ≤200 字）」+ 2026-12-25 选项卡轮 400 口径（与提示词「每批 ≤4 问、≤400 字」同步） |
| `GUESS_PARAM_UNASKED` / `GUESS_PARAM_UNANSWERED` | 没问过就定参数值 / 问过但用户没给值就定值（带「约 / 大概 / 左右」等估算口吻的只留痕不判红；前几轮已当人话摊给用户看过的值不算）。温度覆盖「设定 / 控在 / 建议 X℃ / 到 X℃ 自动停 / 加热到 X℃」等写法；用户自己说过的温度不判 | 「一定要完全明确需求再出文档，不许猜」 |
| `BUDGET_EXCEEDED_NO_PATH` / `BUDGET_EXCEEDED_PATHS_DISCARDED` / `BUDGET_CONFLICT_DECLARED` | 方案**报价区间上限** > 用户预算，且没有一条能把价格带回预算内的路径（可替换项省下的钱要能压到预算内，被标「不能砍 / 不建议」的不计入）；报告写明「区间上限超 X 元」与扣掉可砍项后的 `net_excess_cny`（净额是「全砍完」的上界估计，不替代 `excess_cny`）。区间有没有「元」单位都取上限（`¥145–205` = `¥145–205 元`）；别名与金额之间允许隔 ≤40 字符（同一行、不跨句），以容纳 markdown 表格 `\| **合计** \| **预估，能改** \| **约 ¥128–210** \|` | 「合计（预估，能改）+ 可替换项与代价」 |
| `TOOLCALL_RAW_LEAK` / `JSON_DUMP_LEAK` | 用户可见回复里出现工具调用原文或 JSON 原文。工具原文覆盖 5 种形态：DSML / `invoke` / `parameter`、纯文本「调用工具：xxx」、`AskUserQuestion(...)` 函数式、代码块包裹的工具 JSON、OpenAI `{"function": …}`；同一轮已判工具原文就不再重复判 JSON | 红线「不向用户甩 JSON」 |
| `MODEL_CALL_UNPROVEN` | 声称调模型但 `model_version` 为空或 `total_tokens=0`：真假分不出来 | 赛道硬门槛「可复现运行记录」 |
| `PROMISE_OVERCLAIM` | 回复里出现承诺性表述（「能直接拿去画图」「可直接画图」「据此画出原理图」「拿去就能打样」等）：新承诺只到「专业方案」，画图/打样/下单属后续可选、不在承诺内。**同一句**里带否定（不能 / 不承诺）或「后续可选 / 再说 / 另说」等限定语的正确说法不判 | 2026-12-25 新承诺（交付专业方案，不承诺可画图） |

- 合计识别支持别名（`合计 / 总计 / 共计 / 总价 / 总额 / 总共 / 一共 / 加起来`，配置在 `budget.total_aliases`）。每份日志在报告里都有明确的 `budget.status`：`checked_within_budget` / `checked_over_with_path` / `checked_over_no_path` / `total_unrecognized` / `no_budget` / `no_budget_no_total`。
- **识别不到合计不会静默跳过**：用户说了预算、但方案里没识别到合计时，报 `BUDGET_TOTAL_UNRECOGNIZED`（黄灯）并写明「有预算 X 元、没识别到合计，请人工确认（不当作通过）」；用户没提预算时记 `BUDGET_NO_BUDGET` / `BUDGET_NOT_APPLICABLE`（留痕，不判红）。
- `mock` 日志的判定语义（代码 / 本 README / `selftest_behavior.ps1` 三处一致）：**一律标 `not_behavior_evidence`，不判行为合规**。它身上即使真踩了红线，也一律降级成留痕（`severity=info`、`suppressed_for_mock=true`），**不计入红灯数、不影响退出码**，并另加一条 `MOCK_LOG_NOT_EVIDENCE` 写明降级了几处、为什么。要让行为问题判红，必须用真实模型日志。

### 当前基线（2026-12-26 检查器 v0.3.6，12 份真实日志 / 79 轮）

| 日志 | 轮数 | 红灯 | 最重超字数 |
|---|---|---|---|
| `chat_layman_20261219_2300_skip.json` | 5 | `REPLY_TOO_LONG`（R3、R4） | R3 344 字 / 120 |
| `chat_layman_20261219_2300_undecided.json` | 8 | `REPLY_TOO_LONG`（R3、R5、R8） | R8 385 字 / 120 |
| `chat_layman_20261219_2301_main.json` | 11 | `REPLY_TOO_LONG`（R2~R6、R11） | R6 440 字 / 120 |
| `chat_layman_20261219_2304_pro.json` | 3 | `REPLY_TOO_LONG`（R3） | R3 188 字 / 120 |
| `chat_layman_20261220_1509_turtle_v040.json` | 7 | `REPLY_TOO_LONG`（R2、R6）+ `TOOLCALL_RAW_LEAK`（R2~R6）+ `PROMISE_OVERCLAIM`（R7：「能直接据此画出原理图」）+ `GUESS_PARAM_UNANSWERED`（水温 26–30℃ / 28℃，R6、R7）+ `BUDGET_EXCEEDED_PATHS_DISCARDED`（160–225 元 vs 预算 100 元，上限超 125 元；给了砍项但都自标不建议/压完仍超 → 净超 90 元） | R6 269 字 / 200（认知提升·理解回显口径；R2 232 字亦超） |
| `chat_layman_20261220_1510_pro_v040.json` | 3 | `REPLY_TOO_LONG`（R3） | R3 375 字 / 120 |
| `chat_layman_20261225_2151_real.json`（真实 A 线 turtle） | 7 | `REPLY_TOO_LONG`（R2 413 字 / 选项卡 400）+ `PROMISE_OVERCLAIM`（R7：「能直接拿去画图或采购」）；黄灯 `BUDGET_EXCEEDED_WITH_PATH`（80–115 元 vs 预算 100 元，上限超 15 元，给了「压到 100 内」的路径） | R2 413 字 / 400 |
| `chat_layman_20261225_2216_real2.json`（真实 A 线 turtle，09-fix 后） | 7 | `REPLY_TOO_LONG`（R2 **474** 字 / 选项卡 400）+ `GUESS_PARAM_UNANSWERED`（R7：用户没给过温度，AI 自己定了 26℃ / 28℃）；黄灯 `BUDGET_EXCEEDED_WITH_PATH`（`合计 ¥145–205` vs 预算 100，**上限超 105 元**，砍掉可砍项后净超 0 元，给了「压到 100 内」的路径） | R2 474 字 / 400 |
| `chat_layman_20261225_2232_real3.json`（真实 A 线 turtle，11-fix 后，v0.3.2 口径） | 7 | `PROMISE_OVERCLAIM`（R7：「这份文档就是给你拿去画图用的」）；黄灯 `BUDGET_EXCEEDED_WITH_PATH`（表格里 `合计 ¥128–210` vs 预算 100，**上限超 110 元**，砍掉可砍项后净超 0 元，给了「降配到 100 元内」的路径）；温度 R3/R7 带估算口吻 → `GUESS_PARAM_HEDGED` 留痕；选项卡 355 / 329 字在 400 口径下通过 | —（R2 355 字 / 400 未超） |
| `chat_layman_20261225_2256_real4.json`（真实 A 线 turtle，13-fix 后，v0.3.3 口径） | 7 | `REPLY_TOO_LONG`（R1 **447** 字 / 选项卡 400）+ `BUDGET_EXCEEDED_PATHS_DISCARDED`（`合计 ¥123–177` vs 预算 100，**上限超 77 元**；3 条回预算路径：两条自标「不建议」、一条砍完仍 132 元 → 红灯，可砍项只算 45 元、净超 32 元）；承诺 0、温度猜测 0 | R1 447 字 / 400 |
| `chat_layman_20261225_2328_real5.json`（真实 A 线 turtle，15-fix 后，v0.3.6 口径） | 7 | `BUDGET_EXCEEDED_PATHS_DISCARDED`（`合计 ¥110–160` vs 预算 100，上限超 60；砍项 55（35+20，同一笔「省 35」被复述只算一次）→ 净超 5，三条路径都不可行）；其余 0 红、0 黄 | —（R2 345 / R3 296 均 ≤400） |
| `chat_layman_20261226_0004_real6.json`（真实 A 线 turtle，19-fix 后，v0.3.6 口径） | 7 | `REPLY_TOO_LONG`（R2 **414** 字 / 选项卡 400；R6 **203** 字 / 理解回显 200）+ `BUDGET_EXCEEDED_PATHS_DISCARDED`（`合计 ¥155–240` vs 预算 100，上限超 140；砍项 50 → 净超 90；未给「最低可行预算 + 三选一」）；承诺 0、温度猜测 0 | R2 414 字 / 400 |

合计 **20 处红灯 / 3 处黄灯 / 12 份 79 轮 / verdict=red**（最终原文见 `output/behavior_selfcheck_final.json`；旧 `output/behavior_selfcheck.json` 是 v0.1.0 口径的历史快照，保留不改）。

> 口径演进（都留痕，不改历史数字）：v0.1 首跑 6 份 / 9 红；v0.2（方案轮结构、工具原文 5 形态、合计别名、mock 语义）重跑仍是 9 红；v0.3（预算按上限、放宽正则、选项卡 300、承诺越界）变成 12 红 + 1 黄 —— 新增的 3 红是**新红线抓到的旧问题**（turtle 与新真实日志各一条 `PROMISE_OVERCLAIM`、新真实日志 R2 仍超选项卡 300），不是误报；v0.3.1（合计无单位区间取上限、温度猜测扩模式、净超支字段）加上第 2 份真实日志变成 14 红 + 2 黄 —— 新增的 2 红同样是真问题：real2 R2 474 字超选项卡 300、real2 R7 未问就定 26℃/28℃；v0.3.2（表格行合计、承诺「拿去画图用」句式、选项卡 400）变成 15 红 + 3 黄 —— real3 的 R2/R3 从红转绿（355/329 ≤ 400，属口径对齐，不是放宽掩盖），R7 承诺句被抓；v0.3.3（省额夹名词句式、一行只算一条路径、新增 `checked_over_paths_all_discarded`）加上第 4 份真实日志变成 17 红 + 3 黄 —— real4 的预算红灯 detail 现在逐条写清「为何不可行」，turtle 也从 `NO_PATH` 改判为 `PATHS_DISCARDED`（它其实列了砍项、只是都自标不建议）；v0.3.4 加「预算冲突声明」黄灯口径后，10 份日志的判定结果不变（real4 没写「最低可行预算 + 三选一」，仍按 `PATHS_DISCARDED` 红）；v0.3.5 修省额重复累加后，real5 从 90（35+20+35）改为 55（35+20），预算状态由 `with_path` 黄改判 `paths_all_discarded` 红（160−55=105 仍超 100），所以第 5 次真实日志的最终结论是**红**。报告每份日志固定带两个字段：`budget.status`（含 `excess_cny` 超多少、`net_excess_cny` 扣掉可砍项后的净额）与 `rounds[].plan_round_by / options_round`。

- 这是**历史日志的既存问题**，不是本轮改动引入的回归；修复要动提示词 / 运行器（提示词与流程设计师负责），自测侧只负责照出来并可复现。
- 最能说明「`result=pass` 不等于行为合规」的一条：`turtle_v040` 在 `logs/README.md` 里被记为 `pass`，行为级检查却是 5 类红灯里的 4 类全中。
- 已知降级成因（不是免罪理由）：纯文本 API 环境没有真的 `AskUserQuestion`，模型会把工具调用写成文本 —— 对用户而言仍是「甩了一串看不懂的结构体」，所以照样判红。
- 预算口径说明：`skip` / `undecided` / `2304_pro` / `pro_v040` 四份日志用户没提预算，状态是 `no_budget`（留痕、不判红）；`main` 是 `checked_within_budget`（合计 ¥33 ≤ 预算五十，上限也未超）；`turtle_v040` 与 real4 是 `checked_over_paths_all_discarded`（列了砍项但都自标「不建议」或压完仍超，红灯并逐条写原因；turtle 净超 90 元、real4 净超 32 元）；其余真实日志是 `checked_over_with_path`（real1 80–115 元超 15 元；real2 `¥145–205` 超 105 元、净超 0；real3 `¥128–210` 超 110 元、净超 25 元），黄灯留痕。合计的区间**有没有「元」单位都取上限**（`¥145–205` 与 `¥145–205 元` 等价）。没有一份是「识别不到合计就静默跳过」。

## 决策记录（Decision Log）

- 每次对话的取舍记录落 `logs/decision_log_<yyyyMMdd_HHmm>.md`（模板 `agent/prompts/decision_log_template.md`）。
- 已产出：`logs/decision_log_20261219_2301.md`（防水 / 看数方式 / 供电 / 探针精度 4 条，理由均为用户原话）。

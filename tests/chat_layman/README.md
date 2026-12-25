# tests/chat_layman —— 多轮人话对话回放（R-2）

这里放 `agent/chat_layman.ps1` 的**用户输入序列**：每行一句用户的话，空行和 `#` 开头的行跳过。

| 文件 | 适用提示词版本 | 用途 |
|---|---|---|
| `turtle_7_v040.txt` | **v0.4.0（当前口径）** | **A 线主线回放（7 句）**：把「想让你陪我把想法捋清楚」并入第 2 句、把「对，就按这个出方案 + 不画图」并入第 7 句，适配六步主线（分流 → 认知提升 → 选项卡 → 理解回显 → 五段式 → 画板询问） |
| `pro_24v_replay.txt` | 与版本无关（B 线只吃参数） | P-1 专业支线验收：24V→5V / 3A / CAN / 40×30mm；第 2 轮指定 MP2315 + TJA1050（照他的、只标风险）；第 3 轮不画板。v0.4.0 下用 `pro_landing_gate.md` v2 跑，判据是三段式 |
| `soil_moisture_replay.txt` | v2.1（2026-12-19，**历史对照**） | 主流程 11 轮：土壤湿度小东西（含 D-3 确认轮、D-4 建议、E-1 的 ①理解确认 → ②认知确认 → ③授权确认）。**这是 v2.1「确认页 + ①②③ 校准」机制的用例**，不是 v0.4.0 口径；v0.4.0 复跑会走不同机制，结果不可比对 |
| `undecided_power_replay.txt` | v2.1（未定项机制 v0.4.0 仍保留） | D-1 未定项场景：供电一直没定 → 「这几件还没定」，不进合计。可换 v0.4.0 提示词复跑，只判「未定项有没有混进合计」 |
| `skip_calibration_replay.txt` | v2.1（跳过校准 v0.4.0 仍保留） | E-3 场景：连续三次「别问了，直接给方案」→ 不卡住、不重复劝、有「校准状态：用户跳过」。可换 v0.4.0 提示词复跑，只判留痕 |
| `mock_replies.json` | 任意 | 离线自测用的假回复（mock 模式，不联网、不需要密钥） |
| `mock_toolcall_pure_json.json` | 任意 | **P0-3 降级 fixture（纯 JSON）**：整段就是 `AskUserQuestion` 工具调用 JSON，无正文；断言渲染成编号选项、不甩 JSON |
| `mock_dsml_mixed.json` | 任意 | **P0-3 降级 fixture（正文 + DSML 混合）**：`logs/chat_layman_20261220_1509_turtle_v040.json` 第 2 轮 assistant 原文（1442 字符 / 6 处 DSML 标记）固化；断言 DSML / JSON / `AskUserQuestion` / `"questions"` 0 命中、正文保留、编号选项 ≥4 题、`tool_ui=numbered-options-fallback`、`tool_call_rendered=true` |

> **版本注记（P1⑤）**：上面 3 份 `*_replay.txt` 是 2026-12-19 v2.1 的回归用例，**没有改写**（改写会动既有断言的判定口径）；
> 现在按「文件头写明适用提示词版本 + 本表标注」的方式区分口径。v0.4.0 的行为判据以 `turtle_7_v040.txt`（A 线）与
> `pro_24v_replay.txt`（B 线）为准；v2.1 的 4 份历史日志见 `logs/README.md`。

## 一条命令复现（仓库根目录，需 PowerShell 7）

```powershell
# 密钥只放当前会话的环境变量，禁止写进仓库/日志/命令行
$env:DEEPSEEK_API_KEY = "你的密钥"

# 主流程（11 轮）：逐轮打印，并把整段落 logs/chat_layman_<yyyyMMdd_HHmm>_main.json
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -InputFile .\tests\chat_layman\soil_moisture_replay.txt -Tag main

# 另外两个场景
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -InputFile .\tests\chat_layman\undecided_power_replay.txt -Tag undecided
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -InputFile .\tests\chat_layman\skip_calibration_replay.txt -Tag skip

# P-1 专业支线（换提示词 pro_landing_gate.md）
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -Prompt .\agent\prompts\pro_landing_gate.md -InputFile .\tests\chat_layman\pro_24v_replay.txt -Tag pro
```

- 日志字段：`model_name`（请求的模型）、`model_version`（响应顶层 `model`）、`started_at` / `finished_at`、`rounds[]`（每轮 `user` / `assistant` / `usage` / `at`）、`total_usage`、`prompt_file` / `prompt_version` / `prompt_sha256`、`command`。
- 密钥只从环境变量读；日志落盘前对密钥形态脱敏。
- **同样** = 同一份输入序列 + 同一个提示词版本（`prompt_sha256` 一致）；模型回复本身有随机性（`temperature=0.4`），不保证逐字相同。
- 离线自测（mock 模式，不联网、不需要密钥）：`pwsh -NoProfile -File .\agent\selftest_chat_layman.ps1`

## 已跑出来的日志（2026-12-19 晚，真实 DeepSeek）

| 日志 | 轮数 | 结果 |
|---|---|---|
| `logs/chat_layman_20261219_2301_main.json`（人话版 `…_main_transcript.md`） | 11 | pass；`model_version=deepseek-flash`，总 tokens 55333 |
| `logs/chat_layman_20261219_2300_undecided.json` | 8 | pass；未定项单列、合计不含未定项 |
| `logs/chat_layman_20261219_2300_skip.json` | 5 | pass；三次「用户跳过」有记录 |
| `logs/chat_layman_20261219_2304_pro.json`（转录 `…_pro_transcript.md`） | 3 | pass；专业支线五段输出，无小白话术 |

## v0.4.0 主线复跑（2026-12-20 15:09 / 15:10，真实 DeepSeek）

```powershell
# 密钥只放当前会话的环境变量，禁止写进仓库/日志/命令行
$env:DEEPSEEK_API_KEY = "你的密钥"

# A 线（v0.4.0 六步，7 句）：logs/chat_layman_<yyyyMMdd_HHmm>_turtle_v040.json
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -InputFile .\tests\chat_layman\turtle_7_v040.txt -Tag turtle_v040 -MaxTokens 3500

# B 线（专业三段式，3 句）：logs/chat_layman_<yyyyMMdd_HHmm>_pro_v040.json
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -Prompt .\agent\prompts\pro_landing_gate.md -InputFile .\tests\chat_layman\pro_24v_replay.txt -Tag pro_v040 -MaxTokens 3500
```

| 日志 | 轮数 | 结果 |
|---|---|---|
| `logs/chat_layman_20261220_1509_turtle_v040.json`（转录 `…_turtle_v040_transcript.md`） | 7 | `model_version=deepseek-flash`，总 tokens 26213；R1 原句分流 → R2 复述 + 认知提升 2 条 + AskUserQuestion 工具调用文本（纯文本 API 无真选项卡，降级形态）→ R6 理解回显 + 确认选项卡 → R7 五段式（①~⑤ + 不画时可交付文档） |
| `logs/chat_layman_20261220_1510_pro_v040.json`（转录 `…_pro_v040_transcript.md`） | 3 | `model_version=deepseek-flash`，总 tokens 11116；每轮固定三段（思路 / 选型 / 风险）；指定型号只标风险；第 3 轮不画板则止于方案 |

> 2026-12-19 的 4 份 v2.1 日志（main / undecided / skip / pro）保留作历史证据，不再代表当前口径。
> 2026-12-25 P0-3：`chat_layman.ps1` 已加无工具环境降级（system 末尾声明 + 工具调用 JSON 就地渲染编号选项）；上表 2026-12-20 日志里的 `AskUserQuestion` 工具调用文本属修复前历史证据，原样保留不改。
# agent/ —— 模型接入层

> 赛道硬门槛：AI Agent 赛道必须接入模型，且提供**可复现运行记录**（厂商、模型名、版本、输入、输出、时间、运行命令）。
>
> **2026-12-18 深夜 · 17 号返工（R-0 / R-1）**：需求主线改为「对话式需求探索」（多轮追问 + 边问边教 + 确认页）。`prompts/requirement_gate.md` 已重写为 v2，新增 `prompts/confirm_page_template.md`；原 `run_case.ps1/.py -Case case1` 的一次性 JSON 需求卡断言对应 v1 提示词（历史证据保留），R-2 时换成多轮对话运行器。旧三套自测 22/17/27 仍全过，另加 `selftest_rework17.ps1`（42 项）。
>
> **2026-12-19 晚 · 20 号整改清单（D-1~D-4 / E-1~E-3 / R-2）**：`prompts/requirement_gate.md` 升 v2.1（确认页未定项单列不进合计、已知事实清单、动作 0 先复述、每个问题带价格的「我的建议」、三种确认 + 四个校准动作、决策记录、可跳过留痕）；新增 `chat_layman.ps1` 多轮对话运行器与 `selftest_chat_layman.ps1`（mock 离线自测 19 项）；新增 `prompts/decision_log_template.md`。真实模型跑出 3 份 `logs/chat_layman_*.json`（主流程 11 轮 / 未定项 8 轮 / 跳过校准 5 轮）与 `logs/decision_log_20261219_2301.md`。
>
> **2026-12-19 深夜–12-20 凌晨 · 20 号 R-4**：可选后续模块全部加触发闸 `-UserSaidContinue`（用户没说「继续」→ 直接跳过、退出码 3，不读不写、不启动 EDA）——`build_bom.ps1`、`build_factory_report.ps1`、`verify/run_verify.ps1`（新增包装入口）、`verify/run_verify_pcb.ps1`；`verify/*.js` 头部加守卫（不可直接 invoke）。`selftest_rework17.ps1` 增至 **91 项**（含 R-4 触发闸与全仓旧口径清零断言；12-20 的 changelog 当时记成 105 项，与脚本实际断言不符，**以 91 为准**——见文末「自测项数（以实际断言为准）」）。
> **2026-12-20 下午 · v0.4.0（21 号修改要点 + 20 号 F-3/F-4）**：`skills/idea2pcb-3gates/SKILL.md` 升 v0.4.0（六步主线：身份分流 → 认知提升 → 连续多批可点击 `AskUserQuestion` 选项卡 → 理解回显 → 出文档 A 线五段式 / B 线三段式 → 画板询问前置），`references/` 含 5 份提示词 + A 线 few-shot 样例（新增 `audience_route.md`、`pro_landing_gate.md`，与 `prompts/` 逐字节一致）；`pro_landing_gate.md` 升 v2 改三段（思路 / 选型 / 风险）；`audience_route.md` 升 v2（开场第一句分流）；`confirm_page_template.md`、`optional-pipeline.md` 标 v0.4.0（画图前必须读嘉立创文章 `https://oshwhub.com/article/article_lbarnkya`；不画时给「可交付文档」）。F-3：`selftest_rework17.ps1` 无 pwsh 时 4 项触发闸检查 SKIP 不中断（顶部输出 `passed / failed / skipped`，失败才退出 1）；F-4：README / 作品说明书 / 验收表「确认页」统一改「五段式方案」，5 段写入验收项。真模型回归：小乌龟 7 句 `logs/chat_layman_20261220_1509_turtle_v040.json`、专业支线 `logs/chat_layman_20261220_1510_pro_v040.json`。
>
> **2026-12-25 · 评测整改（P0-3 / P1②③④ / P2）**：`chat_layman.ps1` 无工具环境降级（system 末尾声明 + 把 `AskUserQuestion` 工具调用 JSON 就地渲染成编号选项；日志新增 `tool_ui` / `runtime_note` / `tool_call_rendered`）；`requirement_gate.md` 补 ≤120/≤200 字、无工具编号选项、先回应「我怕…」、术语解释、决策记录落点；A/B 红线分线（B 线可用 C 编号 / 换料费 / 打样口径）；新增 `fewshot_a_line.md`；SKILL 合并第 5 步 ⑤ 与第 6 步、补 5 行安装说明。详见 `changelog/2026-12-25.md`。

## 当前结构（2026-12-20）

```
agent/
├── run_case.ps1              # 模型运行 PowerShell 版（本机推荐，与 py 版等价）
├── run_case.py               # 模型运行 Python 版（Python 3.10+，等价）
├── lib_requirement_card.ps1  # PowerShell 版校验/哈希/JSON 提取公共函数
├── selftest.ps1              # 需求闸离线自测（22 项，不需要密钥、不联网）
├── build_bom.ps1             # [可选后续] 选型样例 BOM 生成器；不带 -UserSaidContinue 直接跳过（退出码 3）
├── selftest_bom.ps1          # BOM 生成器离线自测（17 项；内部调用自动带 -UserSaidContinue）
├── build_factory_report.ps1  # [可选后续] 出厂报告生成器；不带 -UserSaidContinue 直接跳过（退出码 3）
├── validate_factory_report.ps1 # 按 schemas/factory_report.schema.json 校验报告
├── selftest_report.ps1       # 出厂报告离线自测（27 项，含 9 项篡改必报错）
├── run_all.ps1               # 三套旧自测兼容入口（PS5.1 有 pwsh 自动转交，无 pwsh 给出安装指引；不调用模型）
├── selftest_rework17.ps1     # 17 号返工 + 20 号整改 + v0.4.0 结构自检（91 项，离线；版本统一 / 六步 / 五段式 / 三段式 / 触发闸 / 旧口径清零；无 pwsh 时 SKIP 不崩溃）
├── chat_layman.ps1           # R-2 多轮人话对话运行器（逐轮打印 + logs/chat_layman_<时间>.json；无工具环境降级为编号选项；mock 模式可离线自测）
├── selftest_chat_layman.ps1  # chat_layman 离线自测（mock，39 项，不需要密钥、不联网；含 P0-3 纯 JSON / DSML 混合降级）
├── check_chat_behavior.ps1   # 多轮对话「行为级」检查（P0-2：字数红线 / 猜参数 / 超预算无回归 / 甩工具调用原文 / 真假调用）
├── behavior_rules.json       # 行为级检查的阈值配置（字数红线等口径都在这里，脚本不写死）
├── selftest_behavior.ps1     # 行为级检查器自身自测（35 项，fixtures 在 tests/behavior/）
├── prompts/
│   ├── requirement_gate.md        # 需求探索提示词 v6（A 线 · 小白主线 · v0.4.0：分流 / 认知提升 / 选项卡连续多批 / 理解回显 / 五段式）
│   ├── confirm_page_template.md   # 五段式方案模板 v0.4.0（①~⑤ + 第 5 段先问画不画；不画→可交付文档；未定项单列不进合计）
│   ├── decision_log_template.md   # E-2 决策记录（Decision Log）模板
│   ├── audience_route.md          # 入口分流 v2（开场第一句就问：陪你把想法捋清楚 还是 心里已经有方案、想让我帮你落地）
│   ├── pro_landing_gate.md        # 专业支线提示词 v2（三段式：思路 → 选型 → 风险；可选理解回显；不写大白话场景）
│   └── fewshot_a_line.md          # A 线五段式完整合格样例（与 references/ 逐字节一致）
└── README.md
logs/
├── model_run_<provider>_<yyyymmdd_HHmm>.json   # 每次运行一条，含 model_name / model_version
├── chat_layman_<yyyymmdd_HHmm>_<tag>.json      # R-2 多轮对话日志（每轮输入输出 / usage / prompt 版本与 sha256）；配套 *_transcript.md 人话转录
├── decision_log_<yyyymmdd_HHmm>.md             # E-2 决策记录（取舍 / 选项与代价 / 用户选择 / 原话理由 / 风险确认）
└── README.md
verify/
├── run_verify.ps1                 # [可选后续] 原理图最小闭环入口；不带 -UserSaidContinue 跳过（退出码 3）
├── run_verify_pcb.ps1             # [可选后续] PCB → 制造文件入口；不带 -UserSaidContinue 跳过（退出码 3）
└── run_verify*.js / pitfall_probe.js  # 头部有「用户已说继续」守卫，不能直接 lceda-pro invoke
tests/case1_requirement/
├── input.txt
├── output_requirement_card.json   # 成功运行产出（2026-12-17）
├── standard_answer_*.json         # A-06 手写标准答案（土壤湿度 / 浇花提醒）
└── README.md
tests/case2_bom/
├── parts_catalog.json             # 真实 C 编号目录（2026-12-17 人工核对）
├── demand.json                    # 2 套方案定义
└── output_bom.json                # 生成结果（方案 A 换料费 0 / 方案 B 换料费 20）
tests/behavior/                    # 行为级检查器的 fixture（干净 / 超字数 / 猜参数 / 超预算 / 甩工具调用 / 甩 JSON / mock / 无调用证据）
output/factory_report.json         # 出厂报告样例（schema 校验通过，待老板签：signed_by 为空、pending_approval_by=老板）
output/behavior_selfcheck.json     # 行为级检查首跑报告（2026-12-25 基线：6 份日志 / 37 轮 / 9 处红灯）
```

## 自测项数（以实际断言为准，2026-12-25 实测）

> 历史上出现过「42 / 78 / 91 / 105」几种说法，都是文档手记，不等于脚本实际断言数。**唯一口径：跑一遍，看末尾那行 `N passed / M failed`。**
> 复核命令：`for f in selftest selftest_bom selftest_report selftest_rework17 selftest_chat_layman selftest_behavior; do pwsh -NoProfile -File agent/$f.ps1 | tail -1; done`

| 脚本 | 实际断言数 | 说明 |
|---|---|---|
| `selftest_chat_layman.ps1` | **39** | mock 管道 / 日志字段 / 脱敏 / 缺密钥 / 提示词不存在 + **P0-3 无工具降级**（工具调用 JSON → 编号选项、`tool_call_rendered=true`、无 JSON 外泄） |
| `selftest.ps1` | **22** | 需求卡断言正反例 + 缺密钥端到端 + 标准答案 + 密钥扫描 |
| `selftest_bom.ps1` | **17** | 含循环内逐行断言，随方案/器件行数变化 |
| `selftest_report.ps1` | **27** | 含 9 项篡改必报错 |
| `selftest_rework17.ps1` | **91**（无 pwsh 时 87 + 1 skip） | 12-20 changelog 记的「105 项」与脚本不符，以 91 为准 |
| `selftest_behavior.ps1` | **35** | 行为级检查器自身自测（每类红灯必须有 fixture 能被抓住） |

## 实时行为级检查（P0-2，2026-12-25）

`agent/check_chat_behavior.ps1` 对 `logs/chat_layman_*.json` 做行为级检查，**不看 JSON 字段齐不齐，只看 AI 对用户做了什么**：

```powershell
pwsh -NoProfile -File .\agent\check_chat_behavior.ps1      # 退出码 0=无红灯 / 1=有红灯；报告 output/behavior_selfcheck.json
```

- 五类红灯：字数超红线（阈值在 `agent/behavior_rules.json`：普通轮 120 字、认知提升 / 理解回显 200 字、方案轮豁免）、猜参数（没问 / 问了没答）、超预算无回归路径、甩工具调用原文或 JSON、真假模型调用分不出来。
- 首跑基线：6 份真实日志 **9 处红灯**（详见 `logs/README.md` 的「当前基线」表与 `output/behavior_selfcheck.json`）。
- **`logs/*.json` 里的 `result=pass` 只代表管道跑通，不代表行为合规** —— 这一点写进了 `logs/README.md`。

## 状态（如实，2026-12-17）

- **B-04 已通过**：`agent/run_case.ps1` 真实调用 DeepSeek 成功，日志 `logs/model_run_deepseek_20261217_2210.json`：`result=pass`、`model_version=deepseek-flash`、`usage.total_tokens=1837`、`output_digest=1db3037d…`；需求卡输出见 `tests/case1_requirement/output_requirement_card.json`（5 条需求 + 3 条追问，断言 0 错误）。R1~R3 / E2 升为「已验证」。
- **B-05 已完成样例**：`agent/build_bom.ps1` + `tests/case2_bom/output_bom.json`，2 套方案、真实 C 编号（C25804/C98220/C14663）、换料费=扩展件种类×20 可复算、扩展件给基础件替代；`selftest_bom.ps1` 17 项全过。未接实时价格/库存（不编造价格）。
- **B-06/C-05 已完成样例**：`agent/build_factory_report.ps1` 读取 `verify/verify_result.json`（22 步）生成 `output/factory_report.json`（项目 UUID、BOM hash、DRC 前后 7/6→1/0、告警 owner=platform、签核栏为待老板签正式状态：`signed_by` 为空、`pending_approval_by=老板`、`approval_requested_at` 时间戳），`validate_factory_report.ps1` 过 schema；`selftest_report.ps1` 27 项全过（9 项篡改必报错）。F4/F5/F7 升级，F6 仍「实现未验证」（无真人签核）。
- **先自测、后上传**：不调用模型也能验证——`pwsh -NoProfile -File agent/selftest.ps1`（22 项）、`agent/selftest_bom.ps1`（17 项）、`agent/selftest_report.ps1`（27 项），或 `pwsh -NoProfile -File agent/run_all.ps1` 一次跑完；三套脚本需要 PowerShell 7（`pwsh`），PS5.1 会因 `#requires -Version 7.0` 拒跑，可用 `agent/run_all.ps1` 作为兼容入口。只有需要"真实模型运行日志"这条验收证据时才需要用 `DEEPSEEK_API_KEY` 调一次模型。
- Python 版 `agent/run_case.py` 保留（评委环境可能有 Python 3.10+）；两版日志字段与断言一致。`run_case.ps1` 参数用 `-InputFile`（`$input` 在 PowerShell 里是保留自动变量），其余参数与 py 版一一对应。
- 首次失败日志 `logs/model_run_deepseek_20261217_2209.json` 保留：当时脚本已收到 `deepseek-flash` 响应，但 PowerShell 把单元素 `choices` 数组展开导致误判，修复 `lib_requirement_card.ps1` 后重跑通过。

## 实测到的 DeepSeek 接口特性（2026-12-17）

| 项 | 实测 | 脚本处理 |
|---|---|---|
| 模型名回显 | 请求 `model=deepseek-chat`，响应顶层 `model` 返回 **`deepseek-flash`** | 日志 `model_version` 取响应 `model` 值，不手填、不猜 |
| 推理模型空内容 | 该模型先输出推理内容；`max_tokens` 过小时 `content` 可能为空字符串 | 调用显式带 `max_tokens`（默认 6000）；若 `content` 为空，记 `fail_reason="content 为空（推理 token 占用）"` 并最多重试 2 次，不把空内容当需求卡 |
| 密钥 | 只从环境变量 `DEEPSEEK_API_KEY` 读取 | 不进命令行、不进日志；日志落盘前对密钥前缀形态 / `Bearer` 形态脱敏 |

## 接入方案（B-01，2026-12-16）

### 1. 选定的第一家厂商 / 模型

| 项 | 值 |
|---|---|
| 厂商 | 深度求索 DeepSeek 官方开放平台（`https://api.deepseek.com`） |
| 模型 | `deepseek-chat`（DeepSeek-V3 系列对话模型；实际版本以 API 响应 `model` 字段为准，写入日志 `model_version`，不手填） |
| 接口 | OpenAI 兼容 `POST /chat/completions`，`stream=false` |
| 调用方式 | PowerShell（推荐）：`pwsh -NoProfile -File agent/run_case.ps1 -Case case1 -Provider deepseek -Model deepseek-chat -InputFile tests/case1_requirement/input.txt`；Python（等价）：`python agent/run_case.py --case case1 --provider deepseek --model deepseek-chat --input tests/case1_requirement/input.txt` |
| 密钥 | 只从环境变量 `DEEPSEEK_API_KEY` 读取；禁止写进仓库、日志、命令行参数 |
| 超时 | 120 秒（`--timeout` 可调） |

除 DeepSeek 外，`run_case.py` 另带两类适配器，便于 P3 多模型矩阵复用同一入口：

- `--provider openai-compatible --base-url <URL> --model <name>`：任意 OpenAI 兼容端点，密钥读 `OPENAI_API_KEY`（或 `--base-url` 走 `OPENAI_BASE_URL`）。
- `--provider pollinations --model openai`：匿名免费网关（无密钥），**仅用于本机 smoke test**，不代表任何厂商的正式兼容性结论。

### 2. 调用流程（所有 case 统一）

1. `run_case.py` 读取 `agent/prompts/<case>.md` 作为 system 提示词，读取 `--input` 文件作为 user 消息；
2. 从环境变量取密钥（无需密钥的 provider 跳过）；缺失时不发请求，直接写失败日志；
3. POST 一次 `/chat/completions`，取 `choices[0].message.content`，按首个 JSON 对象解析；
4. 按案例断言校验（case1：`items≥4`、每条含 `plain/jargon/verify_method`、`questions≥1`、`confirmed=false` 等）；
5. 通过则写产出文件并记日志；失败也写日志，`fail_reason` 写明原因。

### 3. 日志字段（逐项对齐 `logs/README.md`）

| 日志字段 | 来源 / 含义 |
|---|---|
| `provider` | 命令行 `--provider`（deepseek / openai-compatible / pollinations） |
| `model_name` | 请求里的模型名（如 `deepseek-chat`） |
| `model_version` | API 响应顶层的 `model` 字段（服务端返回，不手填；2026-12-17 实测回显 `deepseek-flash`；失败时为空串） |
| `started_at` | 发起请求的本地时间（ISO8601，带时区） |
| `duration_ms` | 整个命令耗时（毫秒） |
| `command` | 完整复现命令（含参数；无密钥） |
| `input_case` | `case1` |
| `input_digest` | 输入文件 sha256 |
| `output_digest` | 产出文件 sha256（失败时为空串，并写 `fail_reason`） |
| `output_path` | 产出文件相对路径（失败时为 `""`） |
| `result` | `pass` / `fail`（按断言判定） |
| `fail_reason` | 缺密钥 / HTTP 错误 / 输出不合 JSON 结构 / 断言未通过 |
| `input_excerpt` / `output_excerpt` | 输入摘要（前 200 字）与原始输出摘要（前 300 字） |
| `raw_response` | 模型原始返回内容（完整保留；失败时为错误响应体） |
| `api_endpoint` | 实际请求的 URL |
| `response_id` / `usage` | 响应 id 与 token 用量（若服务端返回） |

### 4. 硬要求

1. 日志必须能回答：**哪个厂商、哪个模型、哪个版本、什么时候、输入什么、输出什么、命令是什么**。
2. 同一作品版本跑多家模型，才能计入兼容性加分（见 `docs/model_matrix.md`）。
3. 密钥只从环境变量读，禁止入库。
4. 模型不得直接臆造 EDA API：调用前先查官方文档，失败即报错，不猜。
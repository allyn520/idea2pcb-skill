# agent/ —— 模型接入层

> 赛道硬门槛：AI Agent 赛道必须接入模型，且提供**可复现运行记录**（厂商、模型名、版本、输入、输出、时间、运行命令）。

## 当前结构（2026-12-16）

```
agent/
├── run_case.py            # 统一入口（本版实现 --case case1）
├── prompts/
│   └── requirement_gate.md  # 需求闸提示词模板 v1（需求卡 + questions + 不确认不冻结）
└── README.md
logs/
├── model_run_<provider>_<yyyymmdd_HHmm>.json   # 每次运行一条，含 model_name / model_version
└── README.md
tests/case1_requirement/
├── input.txt
├── output_requirement_card.json   # 成功运行时生成
└── README.md
```

## 状态（如实）

- `agent/run_case.py` 与 `agent/prompts/requirement_gate.md` 已落地并可在缺密钥时正确落失败日志；**尚未取得一次成功的模型运行日志**（本机无 `DEEPSEEK_API_KEY`，匿名网关 `pollinations` 上游返回 400），证据见 `logs/` 下两条 `result=fail` 日志。
- 所以 R1~R3 目前只能标「实现未验证」，不能标「已验证」。配置任一密钥后按下面命令重跑即可闭环。

## 接入方案（B-01，2026-12-16）

### 1. 选定的第一家厂商 / 模型

| 项 | 值 |
|---|---|
| 厂商 | 深度求索 DeepSeek 官方开放平台（`https://api.deepseek.com`） |
| 模型 | `deepseek-chat`（DeepSeek-V3 系列对话模型；实际版本以 API 响应 `model` 字段为准，写入日志 `model_version`，不手填） |
| 接口 | OpenAI 兼容 `POST /chat/completions`，`stream=false` |
| 调用方式 | `python agent/run_case.py --case case1 --provider deepseek --model deepseek-chat --input tests/case1_requirement/input.txt` |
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
| `model_version` | API 响应顶层的 `model` 字段（服务端返回，不手填；失败时为空串） |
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
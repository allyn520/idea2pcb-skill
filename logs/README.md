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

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

1. **密钥一律脱敏**，出现 `sk-` / `Bearer` 之类的字段必须打码后再提交。
2. 失败也要写日志，`fail_reason` 写清是接口不兼容、工具调用不支持，还是输出不合规。
3. 日志是兼容性矩阵的唯一证据来源，`docs/model_matrix.md` 的每一行都要能指回一个日志文件。

## 现有日志（2026-12-16）

| 文件 | provider / model_name | result | 说明 |
|---|---|---|---|
| `model_run_deepseek_20261216_2241.json` | deepseek / deepseek-chat | fail | 缺少环境变量 `DEEPSEEK_API_KEY`，未发起请求（`duration_ms=0`） |
| `model_run_pollinations_20261216_2236.json` | pollinations / openai | fail | 匿名网关上游返回 HTTP 400：`Invalid model or alias: "openai/gpt-6-luna:classic"` |

> 两条都是**失败日志**，只证明调用脚本与日志格式可用，不能计入模型兼容性矩阵，也不能把需求闸标为「已验证」。配置 `DEEPSEEK_API_KEY` 后重跑：
> `python agent/run_case.py --case case1 --provider deepseek --model deepseek-chat --input tests/case1_requirement/input.txt`

# 多模型兼容性矩阵

> 官方口径：**经实测通过的厂商越多，兼容性加分越多；同一家厂商只计一次**。
> 前提：同一作品版本 + 同一组测试样例。中途改作品版本，前面的实测全部作废。

## 测试口径

- 作品版本（git tag）：待填
- 测试样例：`tests/case1_requirement` + `tests/case2_bom` + `tests/case3_fabrication`
- 判定：三个案例全部产出预期文件且字段完整，即记 PASS

## 矩阵

| 厂商 | 模型名与版本 | 运行命令 | 结果 | 证据（截图/日志路径） | 日期 |
|---|---|---|---|---|---|
| DeepSeek（深度求索） | `deepseek-chat`（响应回显 `deepseek-flash`） | `pwsh -NoProfile -File agent/run_case.ps1 -Case case1 -Provider deepseek -Model deepseek-chat -InputFile tests/case1_requirement/input.txt` | 部分通过（仅案例 1 通过；案例 2/3 未实现，不记整板 PASS） | `logs/model_run_deepseek_20261217_2210.json`、`tests/case1_requirement/output_requirement_card.json` | 2026-12-17 |

## 记录规则

1. 每家写清**厂商 + 模型名 + 版本号**，只写"用了大模型"不算。
2. 运行日志放 `logs/`，命名 `logs/model_run_<厂商>_<日期>.json`。
3. 失败也要记录，并在备注里写失败原因（接口不兼容 / 工具调用不支持 / 输出不合规）。

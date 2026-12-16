# agent/ —— 模型接入层

> 赛道硬门槛：AI Agent 赛道必须接入模型，且提供**可复现运行记录**（厂商、模型名、版本、输入、输出、时间、运行命令）。
> 当前状态：**空**。这里还没有一行模型调用代码。

## 计划结构

```
agent/
├── run_case.py            # 统一入口：--case case1|case2|case3 --model <name>
├── providers/             # 各家模型适配器（同一接口）
├── prompts/               # 提示词模板（需求闸 / 选型闸 / 出厂闸）
└── README.md
logs/
└── model_run_<provider>_<date>.json   # 每次运行一条，含 model_name / model_version
tests/case*/
└── README.md              # 安装、运行命令、预期结果
```

## 硬要求

1. 日志必须能回答：**哪个厂商、哪个模型、哪个版本、什么时候、输入什么、输出什么、命令是什么**。
2. 同一作品版本跑多家模型，才能计入兼容性加分（见 `docs/model_matrix.md`）。
3. 密钥只从环境变量读，禁止入库。
4. 模型不得直接臆造 EDA API：调用前先查官方文档，失败即报错，不猜。

# Idea2PCB · 先把想法聊清楚，再决定要不要做板子（Skill 库）

> 你不是专家，也能拿到专家级方案；而且你会知道这个方案值不值得做、风险在哪。

`#嘉立创EDA AI生态热身赛`

| 项 | 内容 |
|---|---|
| 赛事 | 嘉立创EDA AI驱动硬件开发工具生态热身赛 |
| 赛道 | AI Agent 赛道（Agent / Skill / Workflow） |
| 报名状态 | **2026-12-16 审核通过**（申请账号 `eda_yuopsgd`，证据见 [evidence/](evidence/)） |
| 截止 | 2027-02-12 |
| 本仓库 | 一个仓库两用：既是参赛**项目仓库**，也是每次修改都留痕的 **skill 库** |

---

## 一、这是什么

**它不替人画板子：先当「决策前的认知校准器」，再交一份「可执行的方案」，最后才谈板子。**

| 层 | 干什么 | 交付 | 没有它会怎样 |
|---|---|---|---|
| ① 认知校准（内核） | 让用户理解自己在确认什么、代价是什么 | 取舍记录 + 风险确认 | 变成又一个澄清器 |
| ② 可执行方案 | 把想清楚的东西变成器件、价格、做法 | 确认页（功能 + 硬件 + 大致价格） | 聊完就散 |
| ③ 落地（可选） | 用户明确说「继续」才做 | 选型 BOM / 图纸 / 制造文件 + 报价页 | 只停在纸面 |

主线是**对话式需求探索**：用户用大白话说想法，AI 一轮一问、边问边教、每个问题带价格，聊清楚后给一页能核对、能改的确认页；确认页之后还要过「认知确认」（用户自己复述 + 说理由）和「授权确认」（用户明确说「继续」），才进入**可选后续模块**（选型、画板、出厂报告）。

**两类用户，两种走法（入口不贴标签）**——只问一句人话，不问「你是小白还是专业」、不让回数字：

> 你是想让我陪你把想法捋清楚，还是你心里已经有方案、想让我帮你落地？

| | A · 捋想法（主线） | B · 帮我落地（专业支线） |
|---|---|---|
| 进门状态 | 有想法、不懂电子、说不清取舍 | 懂术语、有方案或强偏好 |
| 我们做什么 | 多轮人话追问 + 边问边教 + 认知校准 | 给关键电路思路、器件、替代与代价、风险、成本 |
| 我们不做 | 不问清就给清单；不替他拍板 | 不装作比他懂；不推翻他的设计偏好 |
| 交付物 | 一页确认页 + 取舍记录 | 带取舍、风险与成本的落地建议 |
| 出口 | 用户说「继续」才做板子 | 他说画图 / 继续才进选型 / 画板 |

**这个仓库解决谁的什么问题**：给有硬件想法、但说不清需求、也不知道价格由什么决定的零基础用户（学生、爱好者、软件转硬件）一条从大白话到「想清楚 + 确认页」的路径；他愿意的话，再走到能下单的制造文件（Gerber / BOM / 坐标文件 + 下单页 URL，不支付、不下单、不采购）。同时把提示词、多轮对话日志、验收表、出厂报告 Schema 与已知陷阱开源，供想给 EDA 流程加「可判定质量关」的开发者复用。**能力现状以下表为准，未实现的不宣称。**

### 主线上的四条硬规矩

1. **一轮一问**。不许一次抛问卷。
2. **每个问题都说清为什么问**，并附一个带价格 / 代价的「我的建议：<选哪个> —— 因为<省多少钱 / 少什么麻烦>。你也可以改。」
3. **不许猜**。用户没说的不写进确认页；没定的单列「这几件还没定：…」，**不进合计**。
4. **不替他拍板**。给依据、讲后果，让他选；他说「别问了」就记 `校准状态：用户跳过` 照给方案（可跳过但留痕）。

### 认知校准：三种确认 + 四个动作 + 决策记录

- **① 理解确认**（确认页只承载这一层）→ **② 认知确认**（用户用自己的话复述 + 说出取舍理由；只回「嗯 / 对 / 可以 / 一样」不算过）→ **③ 授权确认**（用户明确说「继续」才进选型 / 画板；只问一次）。
- 四个校准动作（每个 ≤2 句）：代价显性化 / 反事实提问 / 最坏情况三问 / 自述检验；术语解释完必须接「所以这笔钱 / 这个风险，你接受吗？」。
- **决策记录（Decision Log）**：每次真实取舍落 `logs/decision_log_<时间>.md`（取舍 / 选项与代价 / 用户选择 / 用户理由原话 / 风险是否接受），确认页下方附 3~5 行摘要。
- 不教术语，教「这个词值多少钱、会怎么坑你」：**用人话解释术语**（它是什么、为什么跟他有关）。

---

## 二、现状

| 能力 | 状态 | 证据 |
|---|---|---|
| 对话式需求探索（主线，`requirement_gate.md` v2.1） | ✅ 真实模型多轮实录已落盘；**真人 Z1~Z5 未做** | 11 轮主流程 `logs/chat_layman_20261219_2301_main.json`（人话转录 `…_main_transcript.md`）：`model_version=deepseek-flash`、总 tokens 55333；确认页表下「这几件还没定」单列、未进合计；8 轮未定项场景 `…_2300_undecided.json`；5 轮跳过校准 `…_2300_skip.json`；决策记录 `logs/decision_log_20261219_2301.md`（4 条取舍，理由均为用户原话）。**真人 Z1~Z5 测试尚未进行（计划 2026-12-21 由老板帮找人），在此之前不算验收通过** |
| 专业支线（`audience_route.md` + `pro_landing_gate.md` v1） | ✅ 真实模型实录已落盘 | `logs/chat_layman_20261219_2304_pro.json`（3 轮：24V→5V / 3A / CAN / 40×30mm）：固定五段（电路思路 / 器件 / 替代与代价 / 风险 / 成本）；第 2 轮照用户指定的 MP2315 + TJA1050 只标风险；第 3 轮不画板不推销；无小白话术 |
| 多轮人话对话运行器（R-2） | ✅ 已验证（离线自测 19 项 + 真模型 4 份日志） | `agent/chat_layman.ps1`、`agent/selftest_chat_layman.ps1`、`tests/chat_layman/`；日志字段含模型版本 / 时间 / 每轮输入输出 / token 用量 / prompt 版本与 sha256；密钥只从环境变量读 |
| （可选后续）选型样例 BOM | 🟡 样例已验证，未接实时价格 / 库存 | `agent/build_bom.ps1 -UserSaidContinue` 生成 `tests/case2_bom/output_bom.json`（2 套方案：全基础件换料费 0 / 含 1 种扩展件换料费 20 且给出 `suggest_basic_alt=C25804`）；`agent/selftest_bom.ps1` 17 项全过；未接需求卡与实时商城数据 |
| （可选后续）原理图侧最小闭环 | ✅ 已验证（需本机 lceda-pro V4.1.70+） | `verify/verify_result.json`：22 步全过，悬空引脚 6→2→0，违规对象 7→3→1，`project.uuidReadbackMatched=true`；耗时以该文件 `totalMs` 为准（约 4~13 秒，随机器与新建工程波动） |
| （可选后续）出厂报告（结构化签核文件） | ✅ 结构已验证（原理图侧样本） | `agent/build_factory_report.ps1 -UserSaidContinue` → `output/factory_report.json`，`agent/validate_factory_report.ps1` 过 `schemas/factory_report.schema.json` 校验；`agent/selftest_report.ps1` 27 项全过；签核栏为**待老板签**（`signed_by` 为空），人工签核未完成 |
| （可选后续）PCB → Gerber / BOM / 坐标文件 → 下单 URL | 🟡 制造文件已验证；报价截图未完成 | `verify/run_verify_pcb.ps1 -UserSaidContinue` 跑通建板→导入变更→摆件→建板框→自动布线→PCB DRC（0 违规）→导出：`output/gerber_sample.zip`、`output/bom_sample.csv`、`output/pick_place_sample.csv`，`verify/verify_pcb_result.json` verdict=PASS；报价页截图被登录拦截未完成，F8 保持「实现未验证」；详见 [docs/pcb_link_plan.md](docs/pcb_link_plan.md) |
| 多模型兼容性矩阵 | ❌ 未开始 | 见 [docs/model_matrix.md](docs/model_matrix.md) |

**我们不做的事**：不用说明书补（无代码支撑的能力，一律标注"规划中"或删除）；不把「DRC 全绿」说成「电路正确」；不替用户签字；不主动推荐打样 / 买板。

---

## 三、快速开始

### 环境

- **离线自测与多轮对话运行器需要 PowerShell 7（`pwsh`）**：安装命令（Windows 10/11 自带 winget）：`winget install --id Microsoft.PowerShell --source winget`
- **可选后续模块里的原理图 / PCB 验证**另需嘉立创 EDA 专业版客户端 **V4.1.70+**（内置 CLI `lceda-pro` 需在 PATH 中）
- **可选后续模块只有在用户明确说「继续」之后才跑**；没带 `-UserSaidContinue` 的入口脚本会直接跳过（退出码 3，不读不写）

### 主线：对话式需求探索（一条命令复现，需要模型密钥）

```powershell
# 密钥只放当前会话的环境变量，禁止写进仓库 / 日志 / 截图
$env:DEEPSEEK_API_KEY = "你的密钥"

# 主流程 11 轮回放：逐轮打印，并落 logs/chat_layman_<yyyyMMdd_HHmm>_main.json
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -InputFile .\tests\chat_layman\soil_moisture_replay.txt -Tag main

# 另外两个场景
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -InputFile .\tests\chat_layman\undecided_power_replay.txt -Tag undecided
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -InputFile .\tests\chat_layman\skip_calibration_replay.txt -Tag skip
```

期望：每轮只问一个问题、带「为什么问这个」和「我的建议…」；确认页未定项单列、不进合计；只说「一样」会进入 ② 认知确认；用户明确说「继续」才进后续。输入文件与日志字段见 [tests/chat_layman/README.md](tests/chat_layman/README.md) 与 [logs/README.md](logs/README.md)。

### 专业支线（同一个运行器，换提示词）

```powershell
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -Prompt .\agent\prompts\pro_landing_gate.md -InputFile .\tests\chat_layman\pro_24v_replay.txt -Tag pro
```

### 离线自测（不联网、不需要密钥）

```powershell
pwsh -NoProfile -File .\agent\selftest_rework17.ps1    # 结构 / 口径自检（含 R-4 触发闸与旧口径清零）
pwsh -NoProfile -File .\agent\selftest_chat_layman.ps1 # 多轮运行器离线自测（mock，19 项）
pwsh -NoProfile -File .\agent\run_all.ps1              # 旧三套回归（需求卡 22 + BOM 17 + 出厂报告 27 项）
```

### 可选后续模块（只有用户说「继续」之后才跑；不做就不提、不跑）

```powershell
# 选型样例 BOM
pwsh -NoProfile -File .\agent\build_bom.ps1 -UserSaidContinue
# 原理图最小闭环（需 lceda-pro；会新建唯一工程并回读校验 UUID）
pwsh -NoProfile -File .\verify\run_verify.ps1 -UserSaidContinue
# PCB → Gerber / BOM / 坐标文件 → 下单 URL
pwsh -NoProfile -File .\verify\run_verify_pcb.ps1 -UserSaidContinue
# 出厂报告（结构化签核文件；signed_by 永远由人填）
pwsh -NoProfile -File .\agent\build_factory_report.ps1 -UserSaidContinue
```

> 只生成制造文件与下单页 URL，**不支付、不下单、不采购**；脚本每次新建唯一工程，回读 UUID 不一致立即中止。已知陷阱与对策见 [docs/known_pitfalls.md](docs/known_pitfalls.md)。

---

## 四、目录

```
.
├── README.md                      # 你正在看的文件（评委第一个打开的）
├── skills/idea2pcb-3gates/        # 本项目的核心 Skill 定义（装进 EDA 宿主用；v0.3.0）
├── agent/                         # 提示词、多轮对话运行器、离线自测、可选后续脚本
│   ├── prompts/                   # requirement_gate（主线 v2.1）/ confirm_page_template / decision_log_template / audience_route / pro_landing_gate
│   ├── chat_layman.ps1            # 多轮人话对话运行器（逐轮打印 + 日志落盘 + 脱敏）
│   └── selftest_*.ps1             # 离线自测
├── docs/
│   ├── acceptance.md              # 目标验收表（主线按 Z1~Z5 真小白测试口径）
│   ├── 作品说明书.md               # 面向评委的长文（按 2026-12-19 产品定义）
│   ├── signoff_boundary.md        # AI 不该签什么
│   ├── known_pitfalls.md          # 已知陷阱与对策
│   ├── pcb_link_plan.md           # PCB → 制造文件链路（可选后续）
│   └── model_matrix.md            # 多模型兼容性矩阵
├── tests/
│   ├── chat_layman/               # 多轮对话回放输入（主流程 / 未定项 / 跳过校准 / 专业支线）
│   ├── case1_requirement/         # v1 需求卡样例（历史证据）
│   ├── case2_bom/                 # 选型样例：2 套 BOM
│   └── case3_fabrication/         # 原理图 / PCB 制造文件验证说明（可选后续）
├── verify/                        # 可选后续：原理图与 PCB 验证脚本（入口带 -UserSaidContinue 触发闸）
├── logs/                          # 模型运行日志、多轮对话日志、决策记录
├── output/                        # 样例 Gerber / BOM / 坐标文件 / 出厂报告
├── schemas/factory_report.schema.json
├── changelog/                     # 每次修改的文字版变更记录
└── evidence/                      # 赛事侧证据（报名通过等）
```

---

## 五、每次修改怎么记录（skill 库的用法）

一次修改 = 一个 commit + 一条 changelog。目的：让"连续开发"有证据，也让任何人能回看某次改动到底动了什么。

1. 动手前：`git switch -c feat/<一句话>`（或至少记住当前 HEAD，方便 `git reset --hard` 复原）
2. 改完：更新 `changelog/YYYY-MM-DD.md`（写了什么 / 为什么 / 怎么验证 / 影响哪些文件）
3. 提交：`git add ... && git commit -m "<任务号>: <一句话>"`（每条任务一笔，message 带任务号）
4. 阶段性成果打 tag：`git tag v0.1.0-p0 && git push --tags`

**红线**：不许在截止日前一次性上传全部内容；不许把密钥写进仓库 / 日志。

---

## 六、成本口径（可采购性的数字依据）

| 收费项 | 经济型贴片 | 标准型贴片 |
|---|---|---|
| 基础件换料费 | **0 元** | 8 元 / 种 |
| 扩展件换料费 | **20 元 / 种** | 8 元 / 种 |
| 工程费（开机费） | 约 50 元（推广期） | 按官方实时报价 |
| 焊点费 | 约 0.01 元 / 焊点 | 按官方实时报价 |

算例：10 种不同的扩展件电阻 = 10 × 20 = **200 元换料费**，哪怕只做 5 块板；全部换成基础件 = **0 元**。

价格来源（官方）：[基础库和扩展库的区别](https://www.jlc.com/portal/t7i38538.html)、[SMT 下单教程与收费口径](https://www.jlc.com/portal/q6i19326.html)、[嘉立创 SMT 收费明细（英文官方页）](https://jlcpcb.com/help/article/pcb-assembly-price)。

核价要求：导出制造文件后，必须把官方下单页/报价页截图存进 [output/](output/)，截完即关闭、**不支付、不下单**；**以下单页实时报价为准，不许用上表直接下单**。

---

## 七、不承诺什么

见 [docs/signoff_boundary.md](docs/signoff_boundary.md)。一句话：

> DRC 全绿只说明规则没被违反，不说明电路是对的。我们卖的是后者。

---

## 八、参考

- [赛事主页与参赛须知](https://oshwhub.com/activities/ai-hardware-tool-ecosystem)
- [嘉立创 EDA CLI（面向 AI Agent 的官方文档）](https://prodocs.lceda.cn/docs/cli-for-ai.md)
- [嘉立创 EDA CLI 使用指南](https://prodocs.lceda.cn/cn/api/guide/cli.html)
- [基础库与扩展库的区别（官方）](https://www.jlc.com/portal/t7i38538.html)

## 许可

MIT
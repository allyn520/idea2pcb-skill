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

**它不替人画板子：先分流、再帮你想清楚，然后给一份能核对、能改、能照着买的方案；要不要画原理图和 PCB 图，最后由你说了算。**

| 层 | 干什么 | 交付 | 没有它会怎样 |
|---|---|---|---|
| ① 认知提升（内核） | 主动点出你没想到的坑，让每个选择都带上价格 / 代价 | 1~2 条你没想到的点 + 带价选项 | 变成只会追问的问卷 |
| ② 可执行方案 | 把想清楚的事变成功能、器件、价格、风险 | **五段式方案**（A 线）/ **三段式方案**（B 线：思路 / 选型 / 风险） | 聊完就散 |
| ③ 画图（可选） | 用户说「要画」才读文章、才动 EDA | 原理图 / PCB / 制造文件 + 下单 URL（报价页截图受登录拦截，未闭环） | 方案照样交付；画图属后续功能，不在承诺内 |

**主线六步（顺序固定）**：

1. **身份分流**（开场第一句就问）：**「你是想让我陪你把想法捋清楚，还是心里已经有方案、想让我帮你落地？」** → 答「捋清楚」走 A 线；答「有方案 / 第一句就带参数」走 B 线。不问「你是小白还是专业」。
2. **认知提升**：AI 主动说 1~2 条你可能没想到的点（例：「做水温控制要考虑继电器卡死的兜底」）。
3. **选项卡明确需求**：调用**可点击的 `AskUserQuestion` 选项卡**（不是文字 A B C）；**一轮对话里可以连续多次调用**——点完第一批 4 题，不打废话、立刻再调第二批，用**最少的用户来回次数**问完；每题 3~4 个选项，推荐项排第一标「（推荐）」，description 写省 / 多花多少钱。
4. **理解回显**：出一段「**我理解你要做的是… + 我的建议是…**」（**不是五段式**），用选项卡问「A 对，就按这个出方案 / B 有一处要改」，**用户点头才出文档**。
5. **出文档**：A 线**五段式方案**（① 我认为你要做的是 + 3 条编号功能 ② 你可能没想到的 ③ **下单级七列**采购表 + 合计「预估，能改」+ 可替换项与代价 ④ 风险 ⑤ 画板询问）；B 线**三段式方案**（思路 / 选型 / 风险）；**默认再交一份 `硬件方案-<项目名>.md`**（每行写清搜什么型号、买几个、多少钱、买回来接哪里）。
6. **画板询问**：明确问「**要不要现在就画原理图和 PCB 图？**」要画 → **先读嘉立创文章** `https://oshwhub.com/article/article_lbarnkya`，严格按文章要求画；不画 → 交一份**优秀的专业方案**（硬件清单 + 价格 + 可替换项与代价 + 风险），支撑你自主进行下一步计划；画图 / PCB 属后续可选，不在承诺内。

**两类用户，两种走法（入口不贴标签）**——只问一句人话，不问「你是小白还是专业」、不让回数字：

| | A · 捋想法（主线） | B · 帮我落地（专业支线） |
|---|---|---|
| 进门状态 | 有想法、不懂电子、说不清取舍 | 懂术语、有方案或强偏好 |
| 我们做什么 | 认知提升 → 选项卡连续问清 → 理解回显 | 理解回显（已给完整参数可跳过）→ 三段式 |
| 我们不做 | 不问清就给清单；不替他拍板 | 不装作比他懂；不推翻他的设计偏好 |
| 交付物 | **五段式方案**（功能 / 硬件 / 价格 / 风险 / 要不要画） | **三段式方案**：思路 / 选型 / 风险 |
| 出口 | 问「要不要现在就画原理图和 PCB 图？」 | 他要画图才进画图 |

**这个仓库解决谁的什么问题**：给有硬件想法、但说不清需求、也不知道价格由什么决定的零基础用户（学生、爱好者、软件转硬件）一条从大白话到「想清楚 + 五段式方案」的路径；他愿意的话，可以继续往原理图 / PCB 走，但制造文件（Gerber / BOM / 坐标文件 + 下单页 URL，不支付、不下单、不采购）属后续可选功能、尚未闭环，不在本次承诺内。同时把提示词、多轮对话日志、验收表、出厂报告 Schema 与已知陷阱开源，供想给 EDA 流程加「可判定质量关」的开发者复用。**能力现状以下表为准，未实现的不宣称。**

---

## 二、现状

| 能力 | 状态 | 证据 |
|---|---|---|
| **v0.5.0 预览版（Preview）整包** | 🟡 **有条件交付，只能以「预览版」名义**：六套离线自测 **383 项 0 失败**、A/B 各 7 轮真实运行；但两条线各 1 行采购写不出型号 → 独立评测 **双双 V1 封顶 70.0**（A 85.5 / B 78.5），正式版名义按 rubric 属「不可交付」 | 提交 `test/v0.5.0` @ `4c95f2f`；`eval/final-r8/评估报告-v0.5-r8.md`；**已知问题 5 条见 [docs/known-issues-v0.5.0-preview.md](docs/known-issues-v0.5.0-preview.md)**。对外**不许**说「全绿 / 可照着买 / 已验收 / 已核价」 |
| 对话式需求探索（主线，SKILL v0.5.0 · `requirement_gate.md` v7） | 🟡 结构自检已按新口径更新（`selftest_rework17.ps1` L76/L119 已回归，见 changelog 更正）+ 真实模型小乌龟 7 句重跑已落盘；**真人 Z1~Z5 未做** | `logs/chat_layman_20261220_1509_turtle_v040.json`（7 轮 / 26213 tokens / `deepseek-flash`；转录 `…_turtle_v040_transcript.md`）：轮 1 身份分流 → 轮 2 复述 + 认知提升 2 条 + AskUserQuestion → 轮 3–5 连续补问 + 代价 → 轮 6 理解回显（我理解你要做的是… + 我的建议是…）+ 确认选项卡 → 轮 7 五段式（3 条编号功能 / 合计「约 160–225 元（预估，能改）」/ 可替换项与代价 / 风险四项 / 第 ⑤ 段画板询问 + 可交付文档）。2026-12-19 的 4 份旧实录（主流程 11 轮等）保留在 `logs/` 作历史证据。**真人 Z1~Z5 测试尚未进行，在此之前不算验收通过** |
| 专业支线（`audience_route.md` + `pro_landing_gate.md` v2） | ✅ 真实模型三段式实录已落盘 | `logs/chat_layman_20261220_1510_pro_v040.json`（3 轮 / 11116 tokens）：固定三段（思路 / 选型 / 风险）；照用户指定的 MP2315 + TJA1050 只标风险；第 3 轮用户说不用画 → 不进画图；无小白话术（旧五段实录 `…_2304_pro.json` 保留作历史证据） |
| 多轮人话对话运行器（R-2） | ✅ 已验证（离线自测 33 项 + 真模型多份日志） | `agent/chat_layman.ps1`、`agent/selftest_chat_layman.ps1`、`tests/chat_layman/`；日志字段含模型版本 / 时间 / 每轮输入输出 / token 用量 / prompt 版本与 sha256；密钥只从环境变量读 |
| 多轮对话**行为级检查**（P0-2，2026-12-25；检查器 v0.5.1） | 🔴 真实日志仍有红灯（历史日志的既存问题 + v0.5.0 两处口径分叉，未全清） | `agent/check_chat_behavior.ps1` + `agent/behavior_rules.json`：首跑基线 6 份 / 37 轮 → 9 处红灯（2026-12-25）；此后真实日志累计与逐份清单见 [logs/README.md](logs/README.md)（v0.3.6 口径为 12 份 / 79 轮 / 20 处红灯）。**r8 两轮**：A 线 red 2 项（交付说明 191/120 字 + `PURCHASE_ROW_NO_MODEL` 报 `DC 5.5×2.1`，后者评测判为假红）、B 线 red 1 类（`MULTI_PRODUCT_ROW`）。口径分叉见 [docs/known-issues-v0.5.0-preview.md](docs/known-issues-v0.5.0-preview.md) 附 B |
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

### 主线：对话式需求探索 v0.5.0（一条命令复现，需要模型密钥）

```powershell
# 密钥只放当前会话的环境变量，禁止写进仓库 / 日志 / 截图
$env:DEEPSEEK_API_KEY = "你的密钥"

# 小乌龟 7 句回放（A 线：分流 → 认知提升 → 选项卡 → 理解回显 → 五段式 → 画板询问；输入文件仍叫 v040，是历史命名）
# 逐轮打印，并落 logs/chat_layman_<yyyyMMdd_HHmm>_turtle_v040.json
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -InputFile .\tests\chat_layman\turtle_7_v040.txt -Tag turtle_v040

# 历史回放（2026-12-19 旧提示词 v2.1 的输入，保留作证据）
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -InputFile .\tests\chat_layman\soil_moisture_replay.txt -Tag main
```

期望（v0.5.0）：第 1 轮是身份分流问句 → 第 2 轮复述 + 认知提升 1~2 条 + 选项（Trae 宿主用可点击 `AskUserQuestion`；纯文本 API / 命令行运行器没有该工具，按提示词降级为正文编号选项，如 `1A / 2B`，**不应输出工具调用原文或 JSON**）→ 多批连续问完 → **理解回显**「我理解你要做的是… + 我的建议是…」等用户点头 → 方案轮：**先看结论（≤200 字）** → 五段式方案（第 1 段 3 条编号功能、第 3 段**下单级七列**采购表 + 合计标「（预估，能改）」+ 可替换项与代价、第 4 段四项风险、第 5 段先问「要不要现在就画原理图和 PCB 图？」）→ **默认再交一份 `硬件方案-<项目名>.md`**（纯文本宿主为一个 ```markdown 代码块，首行 `# 硬件方案：<项目名>`）。输入与日志字段见 [tests/chat_layman/README.md](tests/chat_layman/README.md) 与 [logs/README.md](logs/README.md)。
### 专业支线（同一个运行器，换提示词）

```powershell
pwsh -NoProfile -File .\agent\chat_layman.ps1 -Provider deepseek -Model deepseek-chat -Prompt .\agent\prompts\pro_landing_gate.md -InputFile .\tests\chat_layman\pro_24v_replay.txt -Tag pro
```

### 离线自测（不联网、不需要密钥）

```powershell
pwsh -NoProfile -File .\agent\selftest_rework17.ps1    # 结构 / 口径自检（含 R-4 触发闸与旧口径清零，92 项）
pwsh -NoProfile -File .\agent\selftest_chat_layman.ps1 # 多轮运行器离线自测（mock，33 项；含 P0-3 无工具降级）
pwsh -NoProfile -File .\agent\selftest_behavior.ps1    # 行为级检查器自测（192 项，fixtures 68 份，每类红灯都有 fixture 能抓住）
pwsh -NoProfile -File .\agent\run_all.ps1              # 四套回归（需求卡 22 + BOM 17 + 出厂报告 27 + 行为 192 项），末尾附行为检查输出
# 六套全量合计 383 项（22 + 17 + 27 + 92 + 33 + 192），2026-12-26 r8 复跑 0 失败
```

### 行为级检查（对真实多轮日志判「AI 对用户做了什么」）

```powershell
# 扫描 logs/chat_layman_*.json：字数超红线 / 猜参数 / 超预算无回归路径 / 甩工具调用原文或 JSON / 真假调用分不清
# 退出码 0 = 无红灯，1 = 有红灯；机器可读结果 output/behavior_selfcheck.json
pwsh -NoProfile -File .\agent\check_chat_behavior.ps1
```

> 阈值在 `agent/behavior_rules.json`（普通轮 120 字、认知提升 / 理解回显 200 字、方案轮豁免），改口径只改配置、不改脚本。
> **`logs/*.json` 的 `result=pass` 只代表管道跑通，不代表行为合规** —— 2026-12-25 首跑基线：6 份真实日志 9 处红灯，清单见 [logs/README.md](logs/README.md)。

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
├── skills/idea2pcb-3gates/        # 本项目的核心 Skill 定义（装进 EDA 宿主用；v0.5.0；references/ 含 6 份提示词 + 五段式模板 + 硬件方案 md 模板 + A 线 few-shot 样例）
├── agent/                         # 提示词、多轮对话运行器、离线自测、可选后续脚本
│   ├── prompts/                   # requirement_gate（A 线 v7）/ confirm_page_template（五段式 v0.5.0）/ hardware_plan_template（默认交付的 md 文件骨架）/ pro_landing_gate（B 线三段 v3）/ audience_route（分流 v3）/ decision_log_template / fewshot_a_line（A 线完整样例）
│   ├── chat_layman.ps1            # 多轮人话对话运行器（逐轮打印 + 日志落盘 + 脱敏）
│   ├── check_chat_behavior.ps1    # 行为级检查（字数红线 / 猜参数 / 超预算无回归 / 甩工具调用原文 / 真假调用）
│   ├── behavior_rules.json        # 行为级检查阈值配置（口径可调，脚本不写死）
│   └── selftest_*.ps1             # 离线自测
├── docs/
│   ├── acceptance.md              # 目标验收表（主线按 Z1~Z5 真小白测试口径）
│   ├── 作品说明书.md               # 面向评委的长文（按 2026-12-19 产品定义）
│   ├── signoff_boundary.md        # AI 不该签什么
│   ├── known_pitfalls.md          # 已知陷阱与对策
│   ├── pcb_link_plan.md           # PCB → 制造文件链路（可选后续）
│   └── model_matrix.md            # 多模型兼容性矩阵
├── tests/
│   ├── chat_layman/               # 多轮对话回放输入（v0.4.0 主线 / v2.1 历史对照 / 未定项 / 跳过校准 / 专业支线；每份文件头写明适用版本）
│   ├── behavior/                  # 行为级检查 fixture（干净 / 超字数 / 猜参数 / 超预算 / 甩工具调用 / 甩 JSON / mock / 无调用证据）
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
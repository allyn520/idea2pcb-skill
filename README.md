# Idea2PCB · 从想法到制造文件可下单（Skill 库）

> 不是"AI 帮你画板"，是 **"AI 给这块板签字放行"**。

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

给「有想法但不知道怎么选硬件、怎么开工程」的人用的一条流水线。用户说大白话，AI 把话翻译成工程需求、选零件、画原理图、跑检查，最后**签字放行**——交付的不是"一块板子"，而是"一块板子 + 每条需求都被证明做到了"。

**这个仓库解决谁的什么问题**：给有硬件想法、但不知道怎么选器件、怎么开工程的零基础用户（学生、爱好者、软件转硬件）一条从大白话到可下单 PCB 的路径——不只给设计，还给每条需求都有证据的"签字放行"。同时把验收表、出厂报告 Schema、已知陷阱与原理图验证脚本开源，供想给 EDA 流程加一道"可判定质量闸门"的开发者直接复用（能力现状以下表为准，未实现的不宣称）。

我们只做到 **制造文件可下单**（Gerber / BOM / 坐标文件 + 下单页报价截图，不支付、不下单、不采购），不承诺硬件成品交付。这是与「AI 接管嵌入式开发全流程」类作品的分工：他们管板子到手之后，我们管板子存在之前。

### 三道闸门

| 闸门 | 输入 → 输出 | 过关判据（机器可判定） |
|---|---|---|
| 需求闸 | 大白话 → 需求卡（人话 / 行话双列） | 每条需求都有"判定方法"字段，用户逐条确认 |
| 选型闸 | 需求卡 → 2~3 套 BOM | 每颗器件有立创 C 编号、基础件/扩展件判定、预估换料费 |
| 出厂闸 | BOM + 原理图 → 出厂报告 | 需求逐条打勾、DRC 前后对比、残留告警有归属、有人工签核栏 |

---

## 二、现状（诚实版）

| 能力 | 状态 | 证据 |
|---|---|---|
| 原理图侧最小闭环（选型样例 / 放器件 / 连线 / DRC / No-Connect 修复 / 复测 / 强制新建唯一工程 + UUID 回读） | ✅ 已验证 | [verify/verify_result.json](verify/verify_result.json)：22 步全过，悬空引脚 6→2→0，违规对象 7→3→1，`project.uuidReadbackMatched=true`；耗时以该文件 `totalMs` 为准（约 4~13 秒，随机器与新建工程波动） |
| 需求闸（案例 1：大白话 → 需求卡） | ✅ 已验证 | [logs/model_run_deepseek_20261217_2210.json](logs/model_run_deepseek_20261217_2210.json)：`result=pass`，`model_version=deepseek-flash`，`usage.total_tokens=1837`，产出 [output_requirement_card.json](tests/case1_requirement/output_requirement_card.json)（5 条需求 + 3 条追问） |
| 选型闸（2~3 套 BOM + 换料费 + 基础件替代） | 🟡 样例已验证，未接实时价格/库存 | `agent/build_bom.ps1` 生成 `tests/case2_bom/output_bom.json`（2 套方案：全基础件换料费 0 / 含 1 种扩展件换料费 20 且给出 `suggest_basic_alt=C25804`）；`agent/selftest_bom.ps1` 17 项全过；真实 C 编号与分类见 `tests/case2_bom/parts_catalog.json`；未接需求卡与实时商城数据（S2~S5 已验证，S1/S6 仍未实现） |
| 出厂报告（结构化签核文件） | ✅ 结构已验证（原理图侧样本） | `agent/build_factory_report.ps1` 由 `verify/verify_result.json` 生成 `output/factory_report.json`，`agent/validate_factory_report.ps1` 过 `schemas/factory_report.schema.json` 校验；`agent/selftest_report.ps1` 27 项全过（含 9 项篡改必报错）；签核栏为**待老板签**正式状态（`signed_by` 为空、`pending_approval_by=老板`、`approval_requested_at` 有时间戳），人工签核未完成 |
| AI 模型接入 | ✅ 已验证（需求闸案例 1） | [agent/](agent/) 双版本运行器（`run_case.ps1` / `run_case.py`）+ [logs/](logs/) 成功日志；状态见 [docs/acceptance.md](docs/acceptance.md) E2 |
| PCB → Gerber / BOM / 坐标文件 → 下单 URL | 🟡 制造文件已验证；报价截图未完成 | `verify/run_verify_pcb.ps1` 跑通建板→绑定 Board→导入变更→自动布局/摆件→建板框→极速自动布线→PCB DRC（0 违规）→导出：`output/gerber_sample.zip`（10267 B）、`output/bom_sample.csv`（494 B）、`output/pick_place_sample.csv`（1458 B），结果 `verify/verify_pcb_result.json` verdict=PASS；PCB/SMT 下单 URL 已生成，但匿名打开被登录页拦截，未取得报价页截图（`evidence/pcb_order_page_20261217.png` 为登录框），F8 保持「实现未验证」；详见 [docs/pcb_link_plan.md](docs/pcb_link_plan.md) |
| 多模型兼容性矩阵 | ❌ 未开始 | 见 [docs/model_matrix.md](docs/model_matrix.md) |

**我们不做的事**：不用说明书补（无代码支撑的能力，一律标注"规划中"或删除）。

---

## 三、快速开始

### 环境

- 嘉立创 EDA 专业版客户端 **V4.1.70+**（内置 CLI `lceda-pro`，需在 PATH 中）
- Windows + PowerShell 7+：原理图验证脚本在 EDA 客户端内执行，不需要 Node.js / Python
- **三套离线自测脚本（`agent/selftest*.ps1`）需要 PowerShell 7（`pwsh`）**：脚本带 `#requires -Version 7.0`，Windows PowerShell 5.1 会直接拒绝运行（报 `ScriptRequiresUnmatchedPSVersion`）。安装命令（Windows 10/11 自带 winget）：`winget install --id Microsoft.PowerShell --source winget`；官方安装说明见 [安装 PowerShell on Windows](https://learn.microsoft.com/zh-cn/powershell/scripting/install/installing-powershell-on-windows)。兼容入口 `agent/run_all.ps1` 可在 PS5.1 下自动检测并转交 `pwsh`，未安装时打印安装指引；**无 pwsh 时可用下方「三条命令跑通」+ 总监结构校验替代**（校验项见 `evidence/repo_public_verify_20261218.txt` 附带独立复检）
- 案例 1（需求闸）两版等价：**PowerShell 版 `agent/run_case.ps1`** 只需 PowerShell 7（本机推荐）；Python 版 `agent/run_case.py` 需 Python 3.10+，两版日志字段与断言完全一致

### 三条命令跑通（在仓库根目录执行，照抄即可）

```powershell
# 1) 启动无头会话，取出 session id
$session = ((lceda-pro open --headless true | Out-String) -split "`n" | Where-Object { $_ -match '"sessionId"' } | ConvertFrom-Json).value.sessionId

# 2) 执行验证脚本：自动新建带时间戳的唯一工程并回读校验 UUID；走 --code-file 避开 32KB 命令行上限
lceda-pro invoke --session $session --code-file ".\verify\run_verify.js" --timeout 300000 | Set-Content -Encoding UTF8 ".\verify\verify_result.json"

# 3) 看结论（期望 verdict = PASS）
(Get-Content ".\verify\verify_result.json" -Raw | ConvertFrom-Json).value | Select-Object verdict, totalMs, scope
```

预期输出：`verdict = PASS`、`scope = schematic_min_closed_loop`；`project.mode = created`、`project.uuidReadbackMatched = true`；悬空引脚 `6→2→0`、违规对象 `7→3→1`（耗时随机器与新建工程约 4~13 秒，以输出文件 `totalMs` 为准）。

### 跑 PCB 链路到制造文件（C-04，一条命令）

```powershell
# 仓库根目录执行：自动建唯一工程 → 原理图 → 建 PCB/绑 Board → 导入变更 → 摆件 → 建板框 → 自动布线 → PCB DRC → 导出三件套 → 生成下单 URL
pwsh -NoProfile -File .\verify\run_verify_pcb.ps1
# 期望 verdict = PASS，产出 output/gerber_sample.zip、bom_sample.csv、pick_place_sample.csv 与 verify/verify_pcb_result.json
```

> 只生成制造文件与下单页 URL，**不支付、不下单、不采购**；脚本每次新建唯一工程。报价页截图需登录后人工打开 URL 完成（匿名打开会停在登录页），当前验收表 F8 保持「实现未验证」。

> 脚本每次都会新建唯一工程（`Idea2PCB_验证_<UTC时间戳>_<随机4位>`），绝不复用或改写当前已打开的工程；若回读 `getCurrentProjectInfo` 的 UUID 不一致会立即中止。已知陷阱与对策见 [docs/known_pitfalls.md](docs/known_pitfalls.md)。
>
> 范围说明：上述只覆盖原理图侧最小闭环（选型样例 → 放置/连线 → DRC → 修复 → 复测）；需求闸案例 1 已真实调用模型验证（见下），选型闸样例生成器与出厂报告生成器见 [agent/README.md](agent/README.md)，均不等于整板全链路完成，见「现状（诚实版）」。

### 跑案例 1（需求闸提示词，需模型 API 密钥）

```powershell
# 密钥只放当前会话的环境变量，禁止写进仓库/日志/截图（Windows PowerShell 7）
$env:DEEPSEEK_API_KEY = "你的密钥"

# PowerShell 版（本机推荐；max_tokens 已内置 6000，日志里的 model_version 取响应真实回显）
pwsh -NoProfile -File .\agent\run_case.ps1 -Case case1 -Provider deepseek -Model deepseek-chat -InputFile .\tests\case1_requirement\input.txt

# 等价 Python 版（Python 3.10+，与 ps1 版同样的日志字段与断言）
python .\agent\run_case.py --case case1 --provider deepseek --model deepseek-chat --input .\tests\case1_requirement\input.txt

# 不调用模型、不需要密钥的离线自测（需 PowerShell 7 / pwsh；校验需求卡断言 / 缺密钥路径 / 标准答案 / 密钥扫描）
pwsh -NoProfile -File .\agent\selftest.ps1
# 一次跑完三套自测（兼容入口；PS5.1 有 pwsh 时自动转交，没有则给出安装提示）
pwsh -NoProfile -File .\agent\run_all.ps1
```

说明见 [agent/README.md](agent/README.md) 与 [tests/case1_requirement/README.md](tests/case1_requirement/README.md)。

---

## 四、目录

```
.
├── README.md                      # 你正在看的文件（评委第一个打开的）
├── skills/idea2pcb-3gates/        # 本项目的核心 Skill 定义（装进 EDA 宿主用）
├── agent/                         # 模型接入代码与提示词模板
│   └── prompts/
├── docs/
│   ├── acceptance.md              # 目标验收表（本仓库的心脏）
│   ├── signoff_boundary.md        # AI 不该签什么（主动声明边界）
│   ├── known_pitfalls.md          # 已知陷阱与对策
│   ├── pcb_link_plan.md           # PCB → 制造文件链路预研（API / 限制 / 回退）
│   ├── model_matrix.md            # 多模型兼容性矩阵
│   └── 作品说明书.md               # 面向评委的长文
├── schemas/factory_report.schema.json   # 出厂报告结构定义
├── tests/
│   ├── case1_requirement/         # 案例 1：大白话 → 需求卡
│   ├── case2_bom/                 # 案例 2：需求卡 → 2~3 套 BOM
│   └── case3_fabrication/         # 案例 3：BOM → PCB → 制造文件
├── verify/                        # 原理图与 PCB 最小闭环验证脚本及原始输出
├── logs/                          # 模型运行日志（含模型名与版本）
├── output/                        # Gerber / BOM / 坐标文件 / 下单截图
├── changelog/                     # 每次修改的文字版变更记录
└── evidence/                      # 赛事侧证据（报名通过等）
```

---

## 五、每次修改怎么记录（skill 库的用法）

一次修改 = 一个 commit + 一条 changelog。目的：让"连续开发"有证据，也让任何人能回看某次改动到底动了什么。

1. 动手前：`git switch -c feat/<一句话>`
2. 改完：更新 `changelog/YYYY-MM-DD.md`（写了什么 / 为什么 / 怎么验证 / 影响哪些文件）
3. 提交：

```powershell
git add -A
git commit -m "feat(需求闸): 新增需求卡生成器，附案例1运行日志"
git push
```

4. 阶段性成果打 tag：`git tag v0.1.0-p0 && git push --tags`

**红线**：不许在截止日前一次性上传全部内容。提交时间戳必须连续。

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

## 七、生态指标（我们如何证明自己有用）

| 指标 | 定义 | 当前 |
|---|---|---|
| C 编号覆盖率 | BOM 中带立创 C 编号的器件占比 | 100%（3/3，样本过小） |
| 基础件占比 | 可用基础件实现的器件占比 | 100%（方案 A：3/3）；方案 B：2/3（演示扩展件） |
| 预估换料费 | 扩展件种类数 × 20 元 | 0 元 |
| 一次下单就绪率 | 首次生成即通过全部闸门的比例 | 待测 |

---

## 八、不承诺什么

见 [docs/signoff_boundary.md](docs/signoff_boundary.md)。一句话：

> DRC 全绿只说明规则没被违反，不说明电路是对的。我们卖的是后者。

---

## 九、参考

- [赛事主页与参赛须知](https://oshwhub.com/activities/ai-hardware-tool-ecosystem)
- [嘉立创 EDA CLI（面向 AI Agent 的官方文档）](https://prodocs.lceda.cn/docs/cli-for-ai.md)
- [嘉立创 EDA CLI 使用指南](https://prodocs.lceda.cn/cn/api/guide/cli.html)
- [基础库与扩展库的区别（官方）](https://www.jlc.com/portal/t7i38538.html)

## 许可

MIT

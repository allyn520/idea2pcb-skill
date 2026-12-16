# Idea2PCB · 从想法到打样（Skill 库）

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

我们只做到 **PCB 可下单无报错**，不承诺"板子点亮"。这是与「AI 接管嵌入式开发全流程」类作品的分工：他们管板子到手之后，我们管板子存在之前。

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
| 原理图侧最小闭环（放器件 / 连线 / DRC / No-Connect 修复 / 复测） | ✅ 已验证 | [verify/verify_result.json](verify/verify_result.json)：21 步全过，4156 ms，悬空引脚 6→2→0，违规对象 7→3→1 |
| 需求闸 | ❌ 未实现 | 代码中不存在（见 [docs/acceptance.md](docs/acceptance.md) R1~R3） |
| 完整选型闸（2~3 套方案 + 价格 + 库存） | ❌ 未实现 | 当前只按 2 个写死编号检索 |
| 出厂报告（结构化签核文件） | ❌ 未实现 | 当前只有内存里的 `ok` 布尔值 |
| AI 模型接入 | ❌ 零代码 | 赛道硬门槛，见 [agent/](agent/) |
| PCB → Gerber / BOM / 坐标文件 → 下单 | ❌ 未开始 | 见 [tests/case3_fabrication/](tests/case3_fabrication/) |
| 多模型兼容性矩阵 | ❌ 未开始 | 见 [docs/model_matrix.md](docs/model_matrix.md) |

**我们不做的事**：不用说明书补（无代码支撑的能力，一律标注"规划中"或删除）。

---

## 三、快速开始

### 环境

- 嘉立创 EDA 专业版客户端 **V4.1.70+**（内置 CLI `lceda-pro`，需在 PATH 中）
- Node.js 18+（脚本为纯 JS，无需额外依赖）

### 跑通原理图最小闭环

```powershell
# 1. 启动无头会话（返回 session id）
lceda-pro open --headless true | Out-String

# 2. 执行验证脚本（必须走 --code-file，命令行有 32KB 上限）
lceda-pro invoke --session <SESSION_ID> --code-file "<仓库绝对路径>\verify\run_verify.js" --timeout 300000 |
  Set-Content -Encoding UTF8 "<仓库绝对路径>\verify\verify_result.json"

# 3. 看结论
Get-Content ".\verify\verify_result.json" -Raw | ConvertFrom-Json |
  Select-Object -ExpandProperty value | Select-Object verdict, totalMs
```

预期：`verdict = PASS`，`totalMs ≈ 4000~5000`。

> ⚠️ 本脚本会在当前工程里新建图页。已知陷阱与对策见 [docs/known_pitfalls.md](docs/known_pitfalls.md)。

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
│   ├── model_matrix.md            # 多模型兼容性矩阵
│   └── 作品说明书.md               # 面向评委的长文
├── schemas/factory_report.schema.json   # 出厂报告结构定义
├── tests/
│   ├── case1_requirement/         # 案例 1：大白话 → 需求卡
│   ├── case2_bom/                 # 案例 2：需求卡 → 2~3 套 BOM
│   └── case3_fabrication/         # 案例 3：BOM → PCB → 制造文件
├── verify/                        # 已验证的原理图最小闭环脚本与原始输出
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

打样核价要求：下单前必须把官方报价页截图存进 [output/](output/)，**以下单页实时报价为准，不许用上表直接下单**。

---

## 七、生态指标（我们如何证明自己有用）

| 指标 | 定义 | 当前 |
|---|---|---|
| C 编号覆盖率 | BOM 中带立创 C 编号的器件占比 | 100%（3/3，样本过小） |
| 基础件占比 | 可用基础件实现的器件占比 | 100%（2/2） |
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

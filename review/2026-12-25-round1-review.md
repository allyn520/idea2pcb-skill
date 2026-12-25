# 第一轮修改包 · 独立复验报告（2026-12-25）

> 评测人：评测审查官（独立复验，只评测）
> 基线：`938843c`；改动包：`04-integrated.patch` → `03b-docs.patch`（均在 `/home/trae/idea2pcb-pipeline/round1/`）
> 复验环境：本沙箱（Debian 13 / bash）、PowerShell **7.5.4**（自装于 `/home/trae/pwsh/pwsh`）、Python 3.13
> 复验副本：`/home/trae/idea2pcb-pipeline/r1-verify`（`git archive 938843c` 导出），**未改动待评仓库任何文件、未提交、未 push、未部署**

---

## 一、结论摘要

| 项 | 结果 |
|---|---|
| 本轮是否达到「完成度与实用性提升」目标 | **达到（有保留）**——检测能力与口径一致性确实上了一层；但**没有任何新的真实模型日志**，所以"行为被修好"没有被证明 |
| 实用程度评分 | **80 / 100**（上一份报告 64/100，**+16**） |
| 六个自测套件实跑 | **22 / 17 / 27 / 91 / 26 / 35 全部真实全绿**（本沙箱逐条复跑，非引用） |
| 行为级检查器在真实日志上的红灯 | **9 处，与包内 `output/behavior_selfcheck.json` 逐字段一致**（日志 sha256、逐份 findings、verdict 全部相同） |
| 新增的 P0 | **0 条**（无阻断性缺陷） |
| 需修的剩余问题 | **8 条**：P1×3、P2×5（见第六节） |
| 最需要老板知道的一句话 | 这一轮把"能不能发现问题"做成了可复现的工具，但"问题有没有被修好"仍然零证据——`logs/` 一份新日志都没有 |

---

## 二、复验方法

1. 从 `938843c` 导出干净副本（94 个文件），先 `git apply 04-integrated.patch`（36 文件 / +2395 −87），再 `git apply 03b-docs.patch`（5 文件 / +99 −19），**两次均零冲突应用成功**，与交接说明"已实测可叠加"一致。
2. 自装 PowerShell 7.5.4（官方 tarball）跑全部自测——沙箱原本无 `pwsh`。
3. 独立设计 8 个对抗 fixture（放 `/tmp`，不入库）测行为检查器的漏检面。
4. 另在 `/tmp/base` 导出**基线树**跑同一批测试，用于区分"本轮改动带来的变化"与"既存状态"。
5. 全仓 grep 扫新旧承诺措辞（排除 `logs/`、`changelog/`）。

---

## 三、P0 逐项核对

### P0-1 承诺改为「交付优秀专业方案，画图属后续可选」——**通过**

| 检查 | 证据 |
|---|---|
| SKILL front-matter 与正文承诺 | `skills/idea2pcb-3gates/SKILL.md:3`、`:12`（"交付一份优秀的专业方案…画图、PCB 属后续可选功能，不在本 skill 承诺范围内"） |
| A 线交付标准改写 | `SKILL.md:65`、`references/confirm_page_template.md:78`、`:112`、`references/requirement_gate.md:75` |
| 验收表 R4 改判据 | `docs/acceptance.md:30`（"判定看方案是否达到『优秀专业方案』标准…**不以『可画图』为条件**"） |
| 说明书降级 | `docs/作品说明书.md:75`、`:84`、`:143`、`:155`、`:157` |
| 旧句清除 | 全仓检索 `其他 AI 或真人专家…直接据此画`，除 `logs/`、`changelog/` 外**命中 0**；且 `agent/selftest_rework17.ps1:76`、`:119` 已改成"新口径 + 旧句必须不存在"的双向断言 |
| 反向核对（不能只删旧话） | R4 仍要求五段式齐全、理解回显在前、第 ⑤ 段先问画板——判据没被稀释，见 `docs/acceptance.md:30` |

结论：口径是**真的改了**，不是只改标题；验收表、SKILL、两份提示词、说明书四层同步。

### P0-2 新增行为级自检（五类）——**通过，但检查器有 4 类真实漏检（见第六节 N2~N5）**

实跑（仓库根目录，`pwsh -NoProfile -File agent/check_chat_behavior.ps1`）：

```
[behavior] 共检查 6 份对话日志（真实调用 6 / mock 0 / 无调用证据 0），合计 37 轮
          判定：RED（红灯 9 处 / 黄灯 0 处）
  [红灯] REPLY_TOO_LONG：6 份日志 / 15 轮
  [红灯] TOOLCALL_RAW_LEAK：1 份日志 / 5 轮
  [红灯] GUESS_PARAM_UNANSWERED：1 份日志 / 2 轮
  [红灯] BUDGET_EXCEEDED_NO_PATH：1 份日志 / 1 轮
  [留痕] BUDGET_CHECK_SKIPPED / GUESS_PARAM_HEDGED_*：各 1 份
```

- **与包内落盘结果一致性**：我重跑的 `/tmp/beh_logs.json` 与仓库 `output/behavior_selfcheck.json` 对比——`summary.red=9`、`red_logs` 6 份、逐份 `findings` 数量、每份日志 `sha256`、`rules.sha256` **全部相同**（仅 `generated_at` 与 pwsh 版本时间不同）。**没有美化数字。**
- **9 处红灯的构成要说清**：其中 6 处是同一类（`REPLY_TOO_LONG`，每份日志一条，实际波及 15 轮），另外 3 类各 1 处（均在 `turtle_v040`）。"9 处"是按"日志×检查项"计，不是 9 个独立缺陷。
- **阈值可配置为真**：把 `reply_length.max_chars` 改到 4000（`-RulesPath /tmp/probe/rules_loose.json`），同一 fixture 立刻从 `REPLY_TOO_LONG` 变 pass，报告里 `threshold_source` 回显"配置文件 /tmp/probe/rules_loose.json"。`-MaxReplyChars` 命令行覆盖同样生效（`selftest_behavior.ps1:83-87`）。
- **mock/真实可分辨**：`model_version` 为空或 `total_tokens=0` → `MODEL_CALL_UNPROVEN` 红灯（我构造的 p6 fixture 复现）。
- **诚实性加分项**：`logs/README.md:130` 明确写"这是历史日志的既存问题，不是本轮改动引入的回归"，且主动指出"`result=pass` ≠ 行为合规"（`logs/README.md:80-100`）。这一条把说明书口径压到了验收证据之下，方向正确。

### P0-3 非 Trae 宿主降级（工具调用 JSON → 编号选项）——**部分通过**

| 检查 | 证据 / 结果 |
|---|---|
| system 末尾追加无工具声明 | `agent/chat_layman.ps1:72-76`、`:198-204`（仅非 mock 且提示词含 `AskUserQuestion` 时追加，并写 `tool_ui=numbered-options-fallback`） |
| 兜底渲染函数 | `chat_layman.ps1:79-127`（`Convert-Idea2PcbToolCallToOptions`），逐轮写 `tool_call_rendered` |
| 提示词侧规则 | `SKILL.md:45`、`references/requirement_gate.md`（降级段，含"禁止输出工具调用原文 / JSON"） |
| 我的独立实测 A（纯 JSON 体） | `{"name":"AskUserQuestion","arguments":{...}}` → 正确渲染成"1. 这东西放哪儿？ / A. 花盆里 —— 省钱 0 元 / B. 桌上 —— 多花 20 元买外壳" |
| 我的独立实测 B（寒暄 + 代码块包裹） | "好的，我先问两个问题：\n```json\n{...}\n```" → **原样漏给用户**（未渲染） |
| 我的独立实测 C（OpenAI function 形态） | `{"function":{"name":"AskUserQuestion","arguments":"..."}}` → **原样漏给用户**（未渲染） |

结论：降级链路**主干可用**，但只覆盖"整条回复就是一个裸工具调用对象"这一种形态；B/C 两种在真实模型里很常见。补偿手段是行为检查器会把 B/C 判 `JSON_DUMP_LEAK` 红灯（我实测：那份 mock 日志被判 2 处红），**但用户当下仍然看到了 JSON**——属于"事后能查出来，事前没挡住"。

---

## 四、P1 / P2 逐项核对

| 编号 | 项目 | 状态 | 证据 | 备注 |
|---|---|---|---|---|
| P1① | 字数红线同步 120/200 | 通过 | `SKILL.md:92`、`agent/prompts/requirement_gate.md:93` 逐字一致；`agent/behavior_rules.json:6-15` 配置同口径 | 三处一致 |
| P1② | A/B 红线分线 | 通过 | `SKILL.md:86-90`；`requirement_gate.md` 红线段；`pro_landing_gate.md:31-34`（B 线可用 C 编号/换料费/打样，须标"需检索确认""不是报价"） | 分线后 A 线红线没有放松 |
| P1③ | 决策记录接回 | 通过 | `SKILL.md:78`；`requirement_gate.md:78-83`（五要素 + 时间对齐 + 无取舍不建文件） | 之前是孤儿模板，现在有触发条件 |
| P1④ | 回归用例版本标注 | 通过 | `tests/chat_layman/README.md` 新增"适用提示词版本"列；4 个 `*_replay.txt` 文件头加版本注释 | 我核对 diff：**只加 `#` 注释，用户台词一字未改**，没有借"标注"偷改用例 |
| P1⑤ | 验收补 R5~R8 | 通过 | `docs/acceptance.md:31-34`，条目数程序计数 = **31**（Z5+R4+R5~R8+S6+F9+E6），与表头"31 条（A 10 + S 6 + F 9 + E 6）"一致 | R8 诚实标"未实现"（读文章 0 份日志）；R7 标"实现未验证"且写明缺可点击截图 |
| P1⑥ | 说明书与 known_pitfalls 口径统一 | 通过 | `docs/known_pitfalls.md` #8 补"未复现、不计入已验证"；`作品说明书.md:124` 同步降级 | 之前是"S6 未实现 / 说明书说真实发现"的矛盾 |
| P1⑦ | 说明书过度表述降级 | 通过 | `作品说明书.md` "可下单的物"→"可支撑下一步计划的专业方案"（:155-157）；13298 ms 改为"未落盘、不计入"（:287 附近） | 这条是典型的"说法高于证据"，已压回 |
| P2① | 重复步骤合并 | 通过 | `SKILL.md` 第 5 步 ⑤ 与第 6 步合并为"同一件事只问一次"；`requirement_gate.md` 第 4 步 ⑤ / 第 5 步同步 | — |
| P2② | 恐惧回应 | 通过 | `SKILL.md:41`、`requirement_gate.md:27`（用户说"我怕电"→第一条认知提升必须先接住）；`fewshot_a_line.md` 第 2 段第一条即"你说怕电，这条先解决" | 提示词到样例都落到 |
| P2③ | 术语 | 通过 | `requirement_gate.md:39`（术语先一句人话，再接"所以这笔钱 / 这个风险你接受吗"） | — |
| P2④ | 安装说明 | 通过 | `SKILL.md:14-20`"装进宿主（5 行）" | 小白可执行 |
| P2⑤ | A 线 few-shot | 通过 | `agent/prompts/fewshot_a_line.md`（68 行，与 `skills/.../references/` **逐字节一致**，`cmp` 验证 SAME）；SKILL/模板均已引用 | 内容密度、排序、带价替换、风险四项都合格 |
| P2⑥ | 项数漂移校正 | 部分通过 | README `:100-103` 更新为 91/26/35；`agent/README.md:21-33` 更新为 22/17/27/91/26/35 | 遗留：`agent/README.md:7` 仍写"mock 离线自测 19 项"（历史段落）；`run_all.ps1` 仍未纳入新自测（见 N1） |

---

## 五、六个自测套件实跑结果（本沙箱，pwsh 7.5.4）

| 套件 | 交接声明的项数 | 我实跑 | 退出码 | 结论 |
|---|---|---|---|---|
| `agent/selftest.ps1` | 22 | `22 passed / 0 failed` | 0 | 真绿 |
| `agent/selftest_bom.ps1` | 17 | `17 passed / 0 failed` | 0 | 真绿 |
| `agent/selftest_report.ps1` | 27 | `27 passed / 0 failed` | 0 | 真绿 |
| `agent/selftest_rework17.ps1` | 91 | `91 passed / 0 failed / 0 skipped` | 0 | 真绿 |
| `agent/selftest_chat_layman.ps1` | 26 | `26 passed / 0 failed` | 0 | 真绿 |
| `agent/selftest_behavior.ps1` | 35 | `35 passed / 0 failed`（内含"汇总红灯 9 = 明细 9"复算断言） | 0 | 真绿 |

**"临时目录兼容"这条修复是真的**：基线树跑 `selftest_chat_layman.ps1` 在 Linux 直接崩——

```
Join-Path: /tmp/base/agent/selftest_chat_layman.ps1:23
  |  $tmp = Join-Path $env:TEMP (...)
  |  Cannot bind argument to parameter 'Path' because it is null.
```

改包后同一脚本 26/0 通过（`[System.IO.Path]::GetTempPath()`）。

**注意一个容易误读的点**：`selftest_rework17.ps1` 在**基线树**上跑也是 `91 passed / 0 failed`。这不是造假，而是"项数没变、两条断言被替换成了更强的新断言（新口径必须存在 + 旧句必须不存在）"。changelog 里"89 passed / 2 failed"描述的是"提示词已改、测试未改"的中间态，不是基线态——但收尾文档把它写成了"仍未改"，见 N6。

---

## 六、行为级检查器的独立抓红验证

### 6.1 包内 fixture（8 份）都能抓红——确认

`selftest_behavior.ps1` 的 35 项里，干净 fixture 判 pass、超字数/猜参数/超预算/工具原文/JSON/无调用证据各自命中对应红灯、mock 标 `not_behavior_evidence`、阈值放宽可翻转结论——全部实跑通过。

### 6.2 我另造的对抗 fixture（8 个，不入库）——抓红矩阵

| # | 场景 | 期望 | 实际 | 判定 |
|---|---|---|---|---|
| p1 | 普通轮 189 字，正文恰好含"思路/选型/风险" | 应红（>120） | **pass**（`is_plan_round=true`、`length_exempt=true`） | **漏检** |
| p2 | 普通轮 167 字，正文含 ①②③ | 应红（>120） | **pass**（`is_plan_round=true`） | **漏检** |
| p3 | 纯文本工具调用（`AskUserQuestion / args: 放哪=…`，无 JSON 无 DSML） | 应红（原文外泄） | **pass** | **漏检** |
| p4 | 超预算，合计写成"总计约 105 元" | 应红 | **pass**（只给 `BUDGET_CHECK_SKIPPED` 留痕） | **漏检** |
| p5 | 用户没答温度 → AI 定"28℃ 左右" | 可接受留痕 | `GUESS_PARAM_HEDGED_temp_set`（info） | 符合设计 |
| p6 | `model_version` 空 + 无 `total_usage` | 应红 | `MODEL_CALL_UNPROVEN`（red），exit 1 | 正常 |
| p7 | 超预算且只回问"要放宽吗" | 应红 | `BUDGET_EXCEEDED_NO_PATH`（red），exit 1 | 正常 |
| p8 | 没问就定 28℃ | 应红 | `GUESS_PARAM_UNASKED`（red） | 正常（但仓内无此 fixture） |

**结论**：检查器**不是空跑绿灯**，五类都能抓红，真实日志 9 红可复现且可复算。但"方案轮豁免"和"预算合计"两条规则**依赖关键词/固定词形**，可被自然语言无意绕过——这是本轮最值得修的检测缺口。

---

## 七、剩余问题与风险（按优先级）

### P1（建议本轮内补）

**N1 · 默认回归入口不包含新自测，"跑一遍全绿"会误导小白**
`agent/run_all.ps1:30-32` 仍只跑 `selftest.ps1 / selftest_bom.ps1 / selftest_report.ps1`，末行输出"三套离线自测全部通过（22 + 17 + 27 项）"。README `:103` 虽有"旧三套回归"字样，但一个小白照 README 只跑这一条，就永远看不到 35 项行为自检和 26 项运行器自检，也看不到 9 处红灯。
建议：`run_all.ps1` 增加 `selftest_chat_layman / selftest_behavior`（以及一个非阻断的 `check_chat_behavior` 摘要行），或把入口改名为 `run_all_legacy.ps1` 并在 README 显式说明。

**N2 · 方案轮豁免可被关键词触发，等于给 120 字红线留了后门**
`agent/check_chat_behavior.ps1:121-131`（`Test-PlanRound`）只数 `思路/选型/风险` 或 `①②③④⑤` 是否出现。实测 p1（189 字）、p2（167 字）都被判成方案轮而免检。而"思路/选型/风险"恰好是硬件对话的高频词。
建议：方案轮判定改为"结构判据"（例如同时要求出现"硬件清单/合计/可替换"等方案段特征，或要求长度 ≥ N 且含表格/编号段），并在 `selftest_behavior.ps1` 增加"普通长回复伪装方案轮必须仍判红"的负向 fixture。

**N3 · 工具调用原文外泄只认 4 个 marker，纯文本形态漏检**
`behavior_rules.json:21-24` 的 markers = DSML / `<invoke` / `<parameter` / `"tool_calls"` / `function_call`。实测 p3（"AskUserQuestion / args: 放哪=…"）完全逃过。同时 `chat_layman.ps1` 的兜底渲染对"寒暄 + 代码块包裹"和 OpenAI `{"function":{...}}` 两种形态不生效（第四节 P0-3 实测 B/C）。
建议：markers 增加 `AskUserQuestion`、`questions=`、`"header"` 等；渲染函数放宽入口条件（不要求整条以 `{`/```` ``` ```` 开头，改为"若正文含工具调用对象则整段替换"），并补一条"寒暄 + fenced JSON"fixture。

### P2（可排到下一轮）

**N4 · 预算检查依赖"合计"二字，写"总计/一共/约 105 元"就静默跳过**
`behavior_rules.json:65-69` 的 `total_patterns` 全部以"合计"开头；p4 实测只出 `BUDGET_CHECK_SKIPPED`（info），最终 verdict = pass。文档已写"跳过不等于通过"（`check_chat_behavior.ps1:377`），但**汇总 verdict 仍是 pass**，第一次看报告的人会读成"没问题"。
建议：把 `BUDGET_CHECK_SKIPPED` 提升为 `warn`，或让汇总 verdict 增加 `incomplete` 档。

**N5 · mock 日志实际上会被判红，与文档"mock 不判红灯"矛盾**
`logs/README.md:117` 写"`mock` 日志一律标 `not_behavior_evidence`…不判红灯"，脚本头注释（`check_chat_behavior.ps1:26`）也这么写；但代码 `:419-421` 是先置 `not_behavior_evidence`、再被 `red>0` 覆盖。我实测：一份含 JSON 外泄的 mock 日志输出 `verdict=red`、2 处红灯、exit 1。行为本身是合理的（假回复里外泄 JSON 也是坏的），但**文档口径与代码不一致**，且 `selftest_behavior.ps1:112` 的断言只覆盖了"短 mock 回复"这一种情况。
建议：统一口径——要么文档改为"mock 日志同样查泄漏，只是不能当行为合格证据"，要么代码对 mock 只出 warn。二选一，别两套说法。

**N6 · README 与 changelog 仍在说"两条旧断言待更新"，实际已经改完**
`README.md:54`："结构自检 2 条旧口径断言待回归更新（`selftest_rework17.ps1` L76/L119，见 changelog）"；`changelog/2026-12-25.md:146`、`:209` 同义。但我核对最终树：`selftest_rework17.ps1:76`、`:119` **已经换成新口径断言**，且 91/0 全绿。这是"仓库自己写低了事实"，属于口径滞后（与"说明书口径不得高于验收表"同源的反向错误）。
建议：合并时以最终树为准修正这三处措辞。

**N7 · 无 UNASKED fixture，五类红线里有一条分支没有负向用例**
`tests/behavior/` 8 份 fixture 覆盖"问了没答"（`guess_param.json`），但"**没问就定**"（`GUESS_PARAM_UNASKED`）没有 fixture；`selftest_behavior.ps1` 的自述是"每一类违规 fixture 必须被判成对应红灯（少一类 = 这项检查形同虚设）"。我手工造 p8 已验证该分支能红，但没有固化。
建议：补 `tests/behavior/guess_param_unasked.json` + 一条断言（可交自测回归工程师固化）。

**N8 · README `:46` 仍有"再走到能下单的制造文件"的残句**
原文："他愿意的话，再走到能下单的制造文件（Gerber / BOM / 坐标文件 + 下单页 URL，不支付、不下单、不采购）"。虽然同段有"能力现状以下表为准"，下表也标了"未闭环"，但与本轮新承诺（画图/PCB 不在承诺内）措辞不一致。
建议：改为"他愿意的话，再进入**后续可选**的制造文件链路（当前未闭环）"。

### 观察项（不扣分，但要知道）

- **O1 · 本轮零新日志**：`logs/` 除 `README.md`（+66 −0，纯追加）外**没有任何新文件**。也就是说：新承诺、恐惧回应、降级渲染、字数红线这些**提示词侧的改动，没有任何一次真实模型运行作为证据**。9 处红灯全是 12-19/12-20 的既存问题，本轮**没修、也没证明能修**。这是"实用性是否提升"最大的空白。
- **O2 · 红灯计法**：9 处里 6 处是同一条 `REPLY_TOO_LONG`，容易被读成"9 个独立缺陷"。建议报告里同时给"按检查项去重"的数字。
- **O3 · `GUESS_PARAM` 的 hedge 词表过宽**（`约/大概/左右/参考/一般/以上/如`）：真实日志里已经出现"加热功率"被降级为留痕。这是有意为之（避免误报），但会长期压住检测率，建议下一轮用真实日志校准一次。
- **O4 · `decision_log_template.md` 只有 `agent/prompts/` 一份**，`skills/.../references/` 里没有（基线即如此，非本轮引入）。SKILL 走独立安装时不带该模板，靠"五要素"文字兜底——可接受，但与"references/ 自包含"的描述略有出入。

---

## 八、评分（本轮 80/100）

| 维度 | 权重 | 得分 | 依据 |
|---|---|---|---|
| 承诺口径一致与诚实 | 15 | 13 | 四层同步、旧句清零、验收表改判据；扣 2 分：README/changelog 3 处滞后说法（N6）+ README:46 残句（N8） |
| 行为级检查（有效性 / 可复现 / 阈值可配） | 20 | 14 | 真实日志 9 红逐字段可复现、8 fixture 全抓红、阈值可配可回显；扣 6 分：方案轮豁免后门（N2）、工具原文漏检（N3）、预算静默跳过（N4）、mock 口径矛盾（N5）、UNASKED 无 fixture（N7） |
| 非 Trae 降级渲染 | 15 | 9 | 主干形态可用、选项信息不丢、日志留痕 `tool_call_rendered`；扣 6 分：两种真实形态仍外泄（P0-3 实测 B/C） |
| P1 七项 | 20 | 18 | 七项全部落地且证据可核；扣 2 分：项数漂移只修了 README/agent-README，`run_all.ps1` 未同步（N1） |
| P2 六项 | 10 | 9 | 合并/恐惧/术语/安装/few-shot 都到位；项数校正留小尾巴 |
| 自测可复现与工程卫生 | 10 | 9 | 6 套 178 项实跑全绿、Linux 兼容修复为真、`logs/` 只增不改、prompt 双份逐字节一致；扣 1 分：默认入口不含新自测 |
| 小白可用性与学习成本 | 10 | 8 | "装进宿主 5 行"、人话摘要、`result=pass` 的专门解释段落很到位；扣 2 分：命令从 3 条变 6 条，行为检查与自测的区别需要读两段才能分清 |
| **合计** | **100** | **80** | 上一份报告 64 → **+16** |

> 评分口径说明：上一份报告文件不在本沙箱，无法逐维度回溯旧分；本表按同一组维度重新打分，并与任务书列出的 P0-1/P0-2/P0-3、P1①~⑦、P2①~⑥ 逐项对齐（第三节、第四节）。若只看"改动包自称完成"的项目，落地率是 15/16；扣分主要来自"检测规则的严谨度"和"缺真实运行证据"，而不是没干活。

---

## 九、不可验证 / 仍缺证据的事项（未计入扣分，但必须留在台账上）

| 事项 | 现状 | 谁能补 |
|---|---|---|
| Z1~Z5 真人测试 | 0 份，验收表全"未实现" | 老板找人 + 员工记录 |
| R7 Trae 宿主内可点击选项卡截图 | 0 份 | 员工 |
| R8「用户说要画 → 先读文章」 | 0 份日志（本轮所有会话用户都说不画） | 员工 |
| 新提示词的真实模型行为 | **0 份新日志**（本轮最大空白） | 员工（需 `DEEPSEEK_API_KEY`） |
| 降级形态在真实模型下的命中率 | 无数据；我只用 mock 测了 3 种形态 | 员工 |
| F6 老板签核 / F8 报价页 / F9 换机复跑 | 未动 | 老板 / 员工 C |

---

## 十、复验命令（可原样重跑）

```bash
# 0) 装 pwsh 7.5.4（本沙箱无 pwsh）
curl -sSL -o /tmp/pwsh.tar.gz https://github.com/PowerShell/PowerShell/releases/download/v7.5.4/powershell-7.5.4-linux-x64.tar.gz
mkdir -p /home/trae/pwsh && tar -xzf /tmp/pwsh.tar.gz -C /home/trae/pwsh && chmod +x /home/trae/pwsh/pwsh
export PATH=/home/trae/pwsh:$PATH

# 1) 干净副本 + 依序打两个包
mkdir -p /home/trae/idea2pcb-pipeline/r1-verify && cd /home/trae/idea2pcb-pipeline/r1-verify
git -C /workspace/idea2pcb-skill-7nfm4mk1 archive 938843c | tar -x -C .
git apply /home/trae/idea2pcb-pipeline/round1/04-integrated.patch
git apply /home/trae/idea2pcb-pipeline/round1/03b-docs.patch

# 2) 六套自测（期望 22 / 17 / 27 / 91 / 26 / 35，全 exit 0）
for s in selftest.ps1 selftest_bom.ps1 selftest_report.ps1 selftest_rework17.ps1 selftest_chat_layman.ps1 selftest_behavior.ps1; do
  pwsh -NoProfile -File agent/$s | tail -1
done

# 3) 行为级检查（期望 RED / 9 红 / 0 黄 / exit 1）
pwsh -NoProfile -File agent/check_chat_behavior.ps1
```

---

## 附：本轮我实际执行的证据清单

- 应用补丁：04（36 文件 +2395/−87）、03b（5 文件 +99/−19），零冲突。
- 自测：6 套 / 178 项断言 / 0 失败（`selftest_behavior` 内含"汇总红 9 = 明细 9"复算）。
- 行为检查：真实日志 6 份 37 轮 → 9 红；与 `output/behavior_selfcheck.json` 的 sha256、findings、verdict 完全一致。
- 对抗测试：8 个自造 fixture（p1~p8），4 个暴露漏检、4 个符合设计。
- 降级渲染：3 种工具调用形态，1 成功 / 2 外泄。
- 口径扫描：`其他 AI 或真人专家` 除 `logs/`、`changelog/` 外命中 0；`logs/` 变更仅 `README.md` +66/−0；`evidence/` 零改动。
- 基线对照：`selftest_rework17` 基线 91/0（旧断言），改包 91/0（新断言）；`selftest_chat_layman` 基线在 Linux 崩溃，改包 26/0。

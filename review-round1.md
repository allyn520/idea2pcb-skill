# 本轮「修改 → 自测 → 复验」闭环 · 独立复验报告（round1）

- 复验人：评测审查官（独立于修改方、自测方）
- 日期：2026-12-25
- 基线：`938843c`（干净树）→ `04-integrated.patch` → `03b-docs.patch`
- 结论一句话：**改动方向正确、自测与证据质量明显上升（64 → 72），但 P0-3 未真正闭环，且交付口径与证据之间出现新的缺口，本轮不通过、需回炉。**
- 本次复验**未改仓库代码、未 commit、未 push**；`/workspace/idea2pcb-skill-w52z5un3` 仍停在 `938843c`、分支 `trae/agent-035088ec87f5c407`、工作区 0 改动。

---

## 一、复验环境与方法

| 项 | 值 |
|---|---|
| 复验副本 | `/tmp/verify1`（由基线 `938843c` 完整复制后按序打补丁）；另建 `/tmp/cmp01`、`/tmp/cmp04` 做单补丁对照 |
| PowerShell | `/home/trae/pwsh/pwsh` → 7.5.4（原文件无执行位，`chmod +x` 后可用；不改仓库） |
| 证据口径 | 只认已落盘数字；所有结论附可重跑命令 |

补丁完整性核对：

```bash
sha256sum 04-integrated.patch 03b-docs.patch
# 742c38e4a6494b65f3746dfa94a5681ce64e965b4cc1c7034c499aca5a8009b8  04-integrated.patch  (212042 B)
# 1dc56825a5c9f6853d5d89e901adb614a92521e11935161000fd20887b2853fc  03b-docs.patch        (37999 B)
```

与任务书给的两个 sha256 完全一致。

---

## 二、补丁可应用性与文件清单

```bash
cp -a /workspace/idea2pcb-skill-w52z5un3 /tmp/verify1 && cd /tmp/verify1
git apply /home/trae/idea2pcb-pipeline/round1/04-integrated.patch   # OK
git apply /home/trae/idea2pcb-pipeline/round1/03b-docs.patch        # OK
git status --porcelain | wc -l   # 30（22 改 + 8 新）
```

| 补丁 | 文件数 | 增 | 删 | 结果 |
|---|---|---|---|---|
| 04-integrated.patch | 36 | 2207 | 57 | 干净应用，无 fuzz、无 reject |
| 03b-docs.patch | 5 | 82 | 16 | 干净应用 |

- 文件清单与报告口径一致（36 files / 2395 行级改动；增删合计 2264，含空行/删行差异，量级吻合）。
- 03b 只动 `README.md`、`changelog/2026-12-25.md`、`docs/acceptance.md`、`docs/known_pitfalls.md`、`docs/作品说明书.md`，**未单独应用 03-evidence.patch**（遵守任务书）。
- 新增文件 15 个：`agent/behavior_rules.json`、`agent/check_chat_behavior.ps1`、`agent/selftest_behavior.ps1`、`agent/prompts/fewshot_a_line.md`、`skills/.../references/fewshot_a_line.md`、`changelog/2026-12-25.md`、`output/behavior_selfcheck.json`、`tests/behavior/*.json` ×8。**无评测报告等内部文档被纳入 patch。**

### 2.1 双份提示词逐字节一致性 ✅

```bash
cd /tmp/verify1
for f in confirm_page_template pro_landing_gate requirement_gate optional-pipeline fewshot_a_line; do
  cmp -s skills/idea2pcb-3gates/references/$f.md agent/prompts/$f.md && echo "same $f" || echo "DIFF $f"; done
```

| 文件 | sha256 | 结论 |
|---|---|---|
| confirm_page_template.md | `e0613a51…60b1` | 一致 |
| pro_landing_gate.md | `1cab85ce…12e0` | 一致 |
| requirement_gate.md | `dc333eab…b491` | 一致 |
| fewshot_a_line.md（本轮新增） | `907f39ba…8f91` | 一致（**新增文件也做成了双份**，达标） |
| audience_route.md | — | 一致 |

两处结构不对称是**基线既有**、非本轮引入（对基线 `git ls-tree` 已核对）：`decision_log_template.md` 只在 `agent/prompts/`；`optional-pipeline.md` 只在 `references/`。见 P2-4。

### 2.2 04 中的提示词/SKILL/docs hunk 与 01-prompt.patch 一致 ✅

做法：分别只打 01、只打 04，然后逐文件 `cmp`。

```
IDENT  agent/prompts/{confirm_page_template,fewshot_a_line,pro_landing_gate,requirement_gate}.md
IDENT  skills/idea2pcb-3gates/SKILL.md
IDENT  skills/idea2pcb-3gates/references/{confirm_page_template,fewshot_a_line,optional-pipeline,pro_landing_gate,requirement_gate}.md
IDENT  docs/acceptance.md, docs/作品说明书.md, changelog/2026-12-25.md, agent/chat_layman.ps1
DIFFER README.md / agent/README.md / tests/chat_layman/README.md
```

三处 DIFFER 已逐行看过，差异**全部来自 02 自测的项数与新增套件说明**（如 `19 项 → 26 项`、新增 `selftest_behavior.ps1 35 项`、新增 `tests/behavior/` 目录树、回归用例版本列）。**设计师的提示词文件与 SKILL/docs 未被集成方改动**，结论：集成忠实。

---

## 三、六套离线自测独立复跑

```bash
cd /tmp/verify1 && export PATH=/home/trae/pwsh:$PATH
for f in selftest selftest_bom selftest_report selftest_rework17 selftest_chat_layman selftest_behavior; do
  pwsh -NoProfile -File agent/$f.ps1 | tail -1; done
```

| 套件 | 报告声称 | 我实测 | 一致 |
|---|---|---|---|
| selftest | 22 | `[selftest] 22 passed / 0 failed` | ✅ |
| selftest_bom | 17 | `[selftest-bom] 17 passed / 0 failed` | ✅ |
| selftest_report | 27 | `[selftest-report] 27 passed / 0 failed` | ✅ |
| selftest_rework17 | 91 | `[rework17] 91 passed / 0 failed / 0 skipped` | ✅ |
| selftest_chat_layman | 26 | `[selftest_chat_layman] 26 passed / 0 failed` | ✅ |
| selftest_behavior | 35 | `[selftest-behavior] 35 passed / 0 failed` | ✅ |

**六套全绿，六项数字与自测工程师报告逐项吻合，无项数漂移。**

### 3.1 行为基线重跑：9 处红灯确认是历史日志既存、无本轮回归 ✅

```bash
cd /tmp/verify1 && pwsh -NoProfile -File agent/check_chat_behavior.ps1   # EXIT=1
```

```
[behavior] 共检查 6 份对话日志（真实调用 6 / mock 0 / 无调用证据 0），合计 37 轮
          判定：RED（红灯 9 处 / 黄灯 0 处）
  [红灯] REPLY_TOO_LONG：6 份 / 15 轮
  [红灯] TOOLCALL_RAW_LEAK：1 份 / 5 轮
  [红灯] GUESS_PARAM_UNANSWERED：1 份 / 2 轮
  [红灯] BUDGET_EXCEEDED_NO_PATH：1 份 / 1 轮
```

- 复现性与自测工程师落盘结果**逐字段一致，唯一差异是 `generated_at` 时间戳**（对比 `cmp04/output/behavior_selfcheck.json`）。
- 「历史既存」成立：`git status --porcelain logs/` 只有 `M logs/README.md`（只改了说明），6 份 `logs/chat_layman_*.json` 全部是基线原文件，本轮**没有新增任何日志**。所以 9 处红灯全部落在基线已存在的旧日志上，无本轮回归。
- README.md:57 的每个数字我都回原始日志复算过，全部属实：15 轮 / 最重 440 字（`chat_layman_20261219_2301_main.json` 第 6 轮）/ turtle R2~R6 工具原文外泄 / 26–30℃ 与 28℃ 用户未确认 / 方案 160–225 元 vs 预算 100 元且可砍只省 35 元。**这一条是本轮最扎实的证据，没有美化。**

---

## 四、P0 逐条核验

### P0-1 新承诺口径统一 —— 部分通过（口径统一 ✅，交付标准落不了地 ⚠️）

**做对的：**
- 新承诺已写进 SKILL 的 frontmatter、正文、红线，以及 `confirm_page_template.md`、`requirement_gate.md`、`pro_landing_gate.md`、README、验收表 R4、作品说明书。
- `grep` 全仓旧承诺，残留**只在允许区**：

| 命中位置 | 性质 | 判定 |
|---|---|---|
| `logs/…_turtle_v040.json`、`…_transcript.md` | 历史证据（只增不改） | 允许 |
| `tests/chat_layman/turtle_7_v040.txt:9` | 用户原话输入（用户说「给我一份能直接拿去画图的文档」） | 允许（是用户诉求，不是产品承诺） |
| `changelog/2026-12-25.md` | 变更记录 | 允许 |
| `agent/selftest_rework17.ps1:76,119` | **反向断言**（断言旧句已不存在） | 正确用法 |

**没做对的（真问题）：** 新承诺的"优秀专业方案"在仓库里被写成了 4 个具体要素，但样例、真实日志、验收表三处都没跟上，形成"承诺 > 样例 > 证据"的倒挂：

- [confirm_page_template.md](file:///tmp/verify1/skills/idea2pcb-3gates/references/confirm_page_template.md#L110-L112) 要求「每个功能写清用什么器件（型号 / 参数 / 接口）、怎么供电、信号怎么连、关键计算（电流 / 功率 / 压降）」。
- 但唯一的新增合格样例 [fewshot_a_line.md](file:///tmp/verify1/skills/idea2pcb-3gates/references/fewshot_a_line.md#L32-L52) 里：③ 段是三列大白话表（"买什么（大白话）"），只有 `5V 电源适配器` 一句供电；**没有信号怎么连、没有电流/功率/压降计算、没有器件型号与接口**。实测关键词命中：`电流`/`压降`/`mA` 均为 0 次。
- 唯一真实 A 线方案日志 `logs/chat_layman_20261220_1509_turtle_v040.json` 轮 7 同样缺这三类；它还带旧措辞「其他 AI 或真人专家拿了能直接据此画出原理图」。
- 验收表 [acceptance.md](file:///tmp/verify1/docs/acceptance.md#L30) 的 R4 判定方法写的是「方案达到「优秀专业方案」标准、能支撑用户下一步计划」——**没有字段、没有阈值、没有可判定的量值**。

因此「方案是否达到优秀专业方案」目前**不可判定**，这是 P0-1 的残余：承诺升级了，判据与样例没同步升级。

### P0-2 行为级硬规则被违反仍标 pass —— 通过 ✅

本轮这一条是真修好了，且质量高于预期：

- 新增 `agent/check_chat_behavior.ps1` + `agent/behavior_rules.json`，5 类红灯全覆盖：字数（120 / 200 豁免区分）、猜参数（问过但用户没答 / 带估算口吻降级留痕）、超预算无回归路径（会算 `合计` 与 `用户预算`，还会算"可砍项能把钱省回预算内吗"）、工具调用原文外泄（含 DSML 标记）、JSON 外泄、真假调用区分（real / mock / unproven）。
- **阈值确实配置化**，不是写死：`check_chat_behavior.ps1` 全文无 `120`/`200` 硬编码（只有注释里的一行出处说明），实测把阈值改 4000 后同一 fixture 由 red 变 pass（`selftest_behavior` 第 3 组断言）。
- **误报有守卫**：`tests/behavior/clean_v040.json` 被 `selftest_behavior.ps1:64` 引用，断言"干净 fixture 退出码 0 / verdict=pass / 无红灯 / 预算检查真跑了（不是 skipped）"。
- **mock 不会被当成行为证据**：`mock_log.json` 断言 `not_behavior_evidence`。
- README.md:88 明确写「`logs/*.json` 的 `result=pass` 只代表管道跑通，不代表行为合规」——正是上一轮 P0-2 的病根，已正视。

### P0-3 非 Trae 宿主降级 —— **未闭环（本轮唯一 P0 级未修）** ❌

交付的降级分两层：① 系统提示词末尾追加禁令（`toolFallbackNote`）；② 代码兜底 `Convert-Idea2PcbToolCallToOptions` 把工具调用就地渲染成编号选项。

问题在 ② 的入口判据——[chat_layman.ps1:83](file:///tmp/verify1/agent/chat_layman.ps1#L79-L83)：

```powershell
$s = $Text.Trim()
if (-not ($s.StartsWith('{') -or $s.StartsWith('```'))) { return $Text }   # 只有整段是 JSON 才处理
```

而上一轮的 P0-3 证据（1442 字符那条）的真实形状是**「大白话正文 + DSML 工具调用块」**，以中文开头，不是以 `{` 开头。我用历史原文做了实验：

```bash
# 取历史真实泄漏原文（turtle 轮 2，1442 字符），作为 mock 回复喂给新运行器
python3 -c "
import json;d=json.load(open('logs/chat_layman_20261220_1509_turtle_v040.json'))
open('/tmp/mock_r2.json','w').write(json.dumps([d['rounds'][1]['assistant']],ensure_ascii=False))"
pwsh -NoProfile -File agent/chat_layman.ps1 -Provider mock -MockResponsesFile /tmp/mock_r2.json \
     -InputFile /tmp/one_line.txt -LogDir /tmp/leaktest -Tag leak > /tmp/leak_out.txt 2>&1
grep -c 'DSML' /tmp/leak_out.txt            # → 5   （用户可见输出里仍有 5 处 DSML 原文）
grep -c '本环境无点击选项' /tmp/leak_out.txt  # → 0   （渲染一次都没发生）
# 日志：tool_call_rendered=false, tool_ui=n/a
```

**结论：用户最可能撞上的那种泄漏形态，新代码兜底完全没生效**，用户仍会看到 1442 字符的结构体。目前唯一防线是提示词自觉，而本轮**没有产出任何一份新的真实模型日志**（`logs/` 无新增文件）来证明提示词禁令有效。

补充：`selftest_chat_layman.ps1` 的 P0-3 用例用的是**纯 JSON 字符串** fixture（最容易被 `StartsWith('{')` 命中的形态），所以 26 项全绿并不能说明真实形态被覆盖——这是"自测取易放难"。

---

## 五、P1 逐条核验

| P1 项 | 结论 | 证据 |
|---|---|---|
| 120/200 字红线同步进 references | ✅ 已同步 | `requirement_gate.md:93`、`SKILL.md` 红线末条、`behavior_rules.json` 三处措辞一致（五段/三段/认知提升/理解回显除外，认知提升与理解回显 ≤200） |
| A/B 分线冲突消解（C 编号/换料费/打样） | ✅ 已消解 | `pro_landing_gate.md:31-36` 新增「术语与成本口径（B 线可用，与 A 线红线不冲突）」；`requirement_gate.md:114-117` A/B 分述 |
| 决策记录断链 | ✅ 已接上 | `requirement_gate.md:80-83` 与 `SKILL.md` 都写 `logs/decision_log_<yyyyMMdd_HHmm>.md`，且与 `logs/chat_layman_<yyyyMMdd_HHmm>.json` 同名时间对齐 |
| R5–R8 补验收项 | ✅ 已补 | 验收表 10 A 条（Z1–Z5 + R4–R8），总 **31 条**（A10+S6+F9+E6），与表头声明一致；R5–R8 每条都有判定方法、证据要求、状态、证据 |
| 说明书 8.4.1 与 known_pitfalls #8 相反 | ✅ 已修正 | 说明书 8.4.1 改为「未复现，不计入已验证」，并反向指回 `known_pitfalls.md` #8；#8 复核列补注「2026-12-25 已按本条降级」，两边同口径 |
| 回归用例版本标注 | ✅ 已标注 | `tests/chat_layman/README.md` 新增「适用提示词版本」列 + 版本注记段，明确 3 份是 v2.1 历史对照、未改写 |
| 自测项数漂移 | ⚠️ 脚本侧已治，**文档侧仍矛盾** | 见 P1-2 |
| 说明书口径不高于证据 | ⚠️ 部分 | 说明书已把「可下单的物 / 站在下单页」全部降级并注明「制造文件与下单未闭环」；但"支撑下一步计划/自己画图"仍无对应深度的证据（同 P0-1） |

### P1-1 「优秀专业方案」判据与样例、证据不一致（承接 P0-1）
见第四节 P0-1。最小修法见第九节。

### P1-2 集成后文档未回填最终实测结果，三处互相矛盾
- [README.md:54](file:///tmp/verify1/README.md#L54) 现状表仍写「🟡 结构自检 **2 条旧口径断言待回归更新**（`selftest_rework17.ps1` L76/L119）」。
- [changelog/2026-12-25.md:63](file:///tmp/verify1/changelog/2026-12-25.md#L63) 「预期失败（旧口径断言，**未改**）：L76、L119」；`:134` 「**89 passed / 2 failed**」；`:209` 「两条旧承诺断言**仍在**…本节未改测试」。
- 实测：`[rework17] 91 passed / 0 failed / 0 skipped`，且 L76/L119 内容已变成**新承诺断言**（`$skill.Contains('能支撑用户自主进行下一步计划')`）。

也就是说 02 已经把这两条改了，01/03b 的静态结论没回填。三处（README:54 说待修、changelog 说未改且 89/2 failed、agent/README:70 说 91）互相打架。这属于"证据可信"问题，必须回填。

### P1-3 提示词类修复全部没有真实模型回归日志
本轮改了 `requirement_gate.md`（≤120/200 字、编号选项降级、先回应「我怕…」、术语解释、决策记录落点）、`SKILL.md`（六步合并、5 行安装）、新增 `fewshot_a_line.md`，但 `git status --porcelain logs/` 证明 **`logs/` 下没有任何 2026-12-25 的新日志**。

后果：这些修复只有"字符串 Contains 断言"级别的证据。行为基线恰恰显示，旧提示词在真实模型下 37 轮里有 15 轮超字数、2 轮猜参数、1 轮超预算无回归——**提示词改了，但没人知道改了之后还犯不犯**。这不是自测方的错（自测不联网），但交付口径不能把"已修"写成已验。

---

## 六、P2 逐条核验（本轮声称完成项）

| P2 项 | 结论 | 证据 |
|---|---|---|
| 第 5 步 ⑤ 与第 6 步去重 | ✅ | `SKILL.md` 第 5 步 ⑤ 写「执行细节见第 6 步，不在这里重复」；第 6 步写「与第 5 步 ⑤ 同一件事，只问一次」 |
| 「我怕电」原话回应 | ✅ | `SKILL.md` 第 2 步硬规则；`requirement_gate.md:27`「第一条认知提升必须先用他的原话接住」；few-shot 第 2 段首条即「**你说怕电，这条先解决**」 |
| 术语解释 | ✅ | `SKILL.md`「边问边教」+ `requirement_gate.md:41`「先用一句人话解释，再补一句『所以这笔钱 / 这个风险，你接受吗？』」 |
| 约 5 行安装说明 | ✅ | `SKILL.md`「## 装进宿主（5 行）」5 条，含"`SKILL.md` 与 `references/` 必须同目录"、无工具宿主降级提示 |
| A 线 few-shot | ✅ 有，且质量好 | 4247 B，完整五段 + 理解回显 + 我建议；但深度不达模板 L112 的"专业方案"标准（P0-1） |

新增 P2（本轮未声称、但我发现）：

1. **空断言**：[selftest_chat_layman.ps1:116](file:///tmp/verify1/agent/selftest_chat_layman.ps1#L116) `(@('n/a','numbered-options-fallback') -contains $j2b.tool_ui)`——mock 模式下 `tool_ui` 恒为 `n/a`，这条断言无论如何都过，等于没测。实测输出就写着「实际=n/a」。
2. **README 顶层定位残留旧承诺**：[README.md:46](file:///tmp/verify1/README.md#L46)「再走到**能下单的制造文件**（Gerber / BOM / 坐标文件 + 下单页 URL）」。新承诺下制造文件链路是"未闭环、不在承诺内"，这句仍是路径终点的写法，且不在 logs/changelog 豁免区。
3. **历史块内旧项数**：`agent/README.md:5`（`selftest_rework17.ps1（42 项）`）、`:7`（`mock 离线自测 19 项`）。虽被新节「自测项数（以实际断言为准）」覆盖，但同一文件内仍会出现旧数字。
4. **references 自包含缺口**：`requirement_gate.md:83` 提到 `decision_log_template.md`，但该文件只在 `agent/prompts/`，`references/` 里没有；按 SKILL「5 行安装」只拷 `idea2pcb-3gates/` 目录时这个引用会悬空（好在同段也内联给了五要素，不致命）。
5. **猜参数检查只覆盖 3 类**：`behavior_rules.json` 只配了 `temp_set` / `power` / `board_size`，电压、电流、通信接口等未覆盖。
6. **证据文件被覆盖写**：`check_chat_behavior.ps1` 每次运行覆盖 `output/behavior_selfcheck.json`，与「`output/` 证据只增不改」有张力（建议按时间戳另存，或明确该文件是"当前快照"）。

---

## 七、残留与合规

| 检查 | 结果 |
|---|---|
| 旧承诺「直接据此画出原理图」 | 只剩 `logs/*`（历史证据）、`changelog/`（记录）、`tests/chat_layman/turtle_7_v040.txt`（用户原话）、`selftest_rework17.ps1`（**反向**断言）。✅ |
| 旧承诺「可下单的物 / 站在下单页」 | 已从说明书正文全部清除，只剩 `changelog` 的记录行。✅ |
| 「能下单的制造文件」 | **README.md:46 仍有**（见 P2-2）。⚠️ |
| 内部文档进 patch | 无评测报告/内部评审稿；`changelog/2026-12-25.md` 属仓库既有 `changelog/` 目录的常规条目。✅ |
| 密钥扫描 | `grep -rInE 'sk-[A-Za-z0-9]{16,}|ghp_…|Bearer …'` 命中 0 条真实密钥，只有 4 处占位符 `$env:DEEPSEEK_API_KEY = "你的密钥"`（README:80、tests 内 3 处）。✅ |
| `logs/`、`output/`、`evidence/` 只增不改 | `logs/` 只改 README 说明、未动任何 `.json`；`output/behavior_selfcheck.json` 为本轮新增。✅ |
| 我本人是否动了仓库 | 否：0 改动、0 commit、非 detached HEAD。✅ |

---

## 八、评分

分项与基线不可逐项回溯（上一轮 64 分只给了总分），故只给本轮分项与总变化。

| 分项 | 满分 | 得分 | 说明 |
|---|---|---|---|
| 结构完整 | 20 | **17** | 六步清晰、5 行安装、第 5/6 步去重、A/B 分线、双份提示词一致、README 与 agent README 结构图更新到位。扣：references 与 prompts 不对称、few-shot 与模板交付要求自相矛盾 |
| 小白可用 | 20 | **14** | 术语解释、怕电原话、5 行安装、A 线 few-shot 都到位。扣：非 Trae 宿主真实泄漏形态仍会甩 1442 字符结构体给小白（P0-3） |
| 对话顺畅 | 20 | **14** | 连续多批选项卡、理解回显、不中断硬规则、120/200 红线进提示词。扣：真实对话 37 轮里 15 轮超字数无改善证据（P1-3） |
| A/B 交付 | 20 | **13** | B 线三段式 + 术语/成本口径干净；A 线五段式 + few-shot 可照抄。扣：所谓"专业方案"缺供电/信号/计算/型号参数，且无证据（P0-1 残余） |
| 红线与失败 | 10 | **7** | 不替用户拍板、不提前画图、失败行为表齐全、行为级检查落地且会真报红。扣：红线仍是文字约束，真实日志持续违反，且改后无新日志验证 |
| 证据可信 | 10 | **7** | 六套自测项数与文档逐项吻合、行为报告可复现（仅时间戳不同）、红灯如实留痕不美化、阈值配置化可翻转验证。扣：changelog/README 未回填（P1-2）、空断言、P0-3 fixture 取易放难 |
| **合计** | **100** | **72** | 上一轮 64（C+）→ 本轮 **72（B-）**，+8 |

---

## 九、结论

### 不通过，需回炉。理由（只列阻塞项）

1. **P0-3 未闭环**：真实观测到的泄漏形态（正文 + DSML）经新代码后原样输出给用户（实验：DSML 出现 5 次、`本环境无点击选项` 0 次、`tool_call_rendered=false`），且无新真实日志证明提示词禁令有效。
2. **P0-1 残余**：「优秀专业方案」在模板里被拆成 4 个可检验要素，但 few-shot、真实日志、验收表 R4 都没有对应要素或判据，承诺仍高于证据。
3. **P1-2**：`README.md:54`、`changelog/2026-12-25.md:63/134/209` 与实测 `91 passed / 0 failed` 直接矛盾，交付物内部口径不一致。

### 最小修改项（按顺序，改动量都不大）

| # | 改什么 | 具体位置 | 验收方式 |
|---|---|---|---|
| 1 | 工具调用兜底支持「正文 + 工具块」混合形态：先把回复按 DSML/`invoke`/`parameter`/裸 JSON 切片，命中 `AskUserQuestion` 就整块替换为编号选项，而不是要求整段以 `{` 开头 | `agent/chat_layman.ps1:79-121`（`Convert-Idea2PcbToolCallToOptions` 的 `StartsWith` 判据与切片逻辑） | 把历史 R2 原文（1442 字符）固化为 fixture，断言输出 0 处 `DSML`、≥1 处「本环境无点击选项」、`tool_call_rendered=true`；同时把它加进 `selftest_chat_layman.ps1` 替换掉现在那条纯 JSON 用例（保留原用例亦可） |
| 2 | 二选一，把"优秀专业方案"变成可判定：**(a)** 给 A 线 few-shot 补一段"给工程师看的最小实现信息"（供电 V/A、主要器件型号或参数、信号连接一句话、关键计算一行），并让 R4 按这 4 项逐条判；**(b)** 或把 `confirm_page_template.md:112` 的 4 要素降级为"可选深化"，承诺措辞同步改小 | `skills/idea2pcb-3gates/references/confirm_page_template.md:110-112`、`references/fewshot_a_line.md`、`agent/prompts/*`（成对同步）、`docs/acceptance.md:30` R4 判定方法 | 建议 (a)：`selftest_rework17.ps1` 加断言 few-shot 含这 4 项关键词；R4 判定方法写出可核对字段 |
| 3 | 回填最终实测数字，清掉"待修/未改/89 passed"的过期陈述 | `README.md:54`；`changelog/2026-12-25.md:63,134,209` | 全仓 `grep '89 passed\|待回归更新\|L76、L119 两条'` 命中为 0（历史 changelog 除外，需注明"已被 02 修复"） |
| 4 | 删掉空断言，或改成真断言：mock 场景改断言 `tool_ui` 明确取值，或另起一条"非 mock 路径追加了 `toolFallbackNote`"的可测断言 | `agent/selftest_chat_layman.ps1:116` | 断言在人为破坏实现时会变红（可临时把 `$toolFallbackNote` 置空验证） |
| 5 | 清 README 顶层「再走到能下单的制造文件」措辞 | `README.md:46` | 与新承诺一致（"愿意的话可继续，属后续可选、未闭环"） |

**建议但不阻塞**：补 1 份 2026-12-25 之后的真实模型日志（重跑 turtle 7 句），让 P1-3 的提示词修复有行为证据；否则在 README 现状表注明"提示词改动待真实模型回归"。

---

## 附录 A：完整复验命令（可原样复跑）

```bash
# 0) 前置
chmod +x /home/trae/pwsh/pwsh
export PATH=/home/trae/pwsh:$PATH

# 1) 干净副本 + 按序打补丁
rm -rf /tmp/verify1 && cp -a /workspace/idea2pcb-skill-w52z5un3 /tmp/verify1
cd /tmp/verify1
git apply /home/trae/idea2pcb-pipeline/round1/04-integrated.patch
git apply /home/trae/idea2pcb-pipeline/round1/03b-docs.patch

# 2) 六套自测
for f in selftest selftest_bom selftest_report selftest_rework17 selftest_chat_layman selftest_behavior; do
  pwsh -NoProfile -File agent/$f.ps1 | tail -1; done

# 3) 行为基线（期望 RED / 9 处 / exit 1）
pwsh -NoProfile -File agent/check_chat_behavior.ps1; echo "EXIT=$?"

# 4) 双份提示词一致性
for f in confirm_page_template pro_landing_gate requirement_gate fewshot_a_line audience_route; do
  cmp -s skills/idea2pcb-3gates/references/$f.md agent/prompts/$f.md && echo "same $f" || echo "DIFF $f"; done

# 5) 01 vs 04 提示词 hunk 对照
cp -a /workspace/idea2pcb-skill-w52z5un3 /tmp/cmp01 && cd /tmp/cmp01 && git apply .../01-prompt.patch
cp -a /workspace/idea2pcb-skill-w52z5un3 /tmp/cmp04 && cd /tmp/cmp04 && git apply .../04-integrated.patch
diff -r /tmp/cmp01/skills /tmp/cmp04/skills   # 应无差异
diff -r /tmp/cmp01/agent/prompts /tmp/cmp04/agent/prompts   # 应无差异

# 6) P0-3 真实形态实验（核心证据）
python3 -c "
import json;d=json.load(open('logs/chat_layman_20261220_1509_turtle_v040.json'))
open('/tmp/mock_r2.json','w').write(json.dumps([d['rounds'][1]['assistant']],ensure_ascii=False))"
printf '我想给乌龟缸做个能自动控温的东西，别太贵，我怕电\n' > /tmp/one_line.txt
pwsh -NoProfile -File agent/chat_layman.ps1 -Provider mock -MockResponsesFile /tmp/mock_r2.json \
     -InputFile /tmp/one_line.txt -LogDir /tmp/leaktest -Tag leak > /tmp/leak_out.txt 2>&1
grep -c 'DSML' /tmp/leak_out.txt            # 5 → 泄漏仍在
grep -c '本环境无点击选项' /tmp/leak_out.txt  # 0 → 未渲染

# 7) 密钥扫描
grep -rInE 'sk-[A-Za-z0-9]{16,}|ghp_[A-Za-z0-9]{20,}|Bearer [A-Za-z0-9._-]{20,}' . --exclude-dir=.git
```

## 附录 B：本轮未做的事（避免越界）

- 未修改任何仓库文件、未新增测试、未改 docs、未 commit、未 push。
- 未跑真实模型（无密钥、且属外部依赖），因此所有"提示词改动是否生效"的问题只能判"无证据"，不能判"通过"。
- 未重跑 `verify/*.ps1`（需本机 lceda-pro 客户端），画图链路按新承诺不作为本轮验收条件。

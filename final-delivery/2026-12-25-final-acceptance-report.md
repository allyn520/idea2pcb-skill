# 终验报告（阻断版）· 2026-12-25

> 角色：评测审查官（独立终验，只读）
> 结论：**暂缓上传 / 暂缓交付**——终版包本体不在本沙箱，`real5` 原始日志与 `最终说明.md` 均不可达，任务书指定的四项核心核验（补丁 sha256、说明一致性、real5 逐项、zip 打包）**无法完成**。已完成的部分见第二节，**未完成的部分见第一节与第七节**。
> 复验环境：本沙箱 Debian 13 + 自装 PowerShell 7.5.4；**未调用真实 API**；未改代码/文档；未 push/部署。

---

## 一、阻断原因（必须先解决）

| 期望路径 | 本沙箱实况 |
|---|---|
| `/workspace/idea2pcb-final/99-final.patch`（sha256 `a63d5cc6…67ce`） | **不存在**。`find / -name "99-final*"` 0 命中 |
| `/workspace/idea2pcb-final/最终说明.md` | **不存在** |
| `logs/chat_layman_20261225_2328_real5.json` | **不存在**（全盘 0 命中；只有 `round7/evidence/behavior_real5.json` 这份派生报告） |

原因：`/workspace` 是**每个 Team 任务各自的沙箱**（只有 `/home/trae` 跨沙箱共享）。终版包是在打包任务的 `/workspace/idea2pcb-final/` 下生成的，本沙箱看不到；打包任务只把证据写进了共享盘 `/home/trae/idea2pcb-pipeline/round7/evidence/`。

**解除阻断的最小动作**（二选一）：
1. 把 `99-final.patch` 与 `最终说明.md` 复制到 `/home/trae/idea2pcb-final/`（共享盘）；或
2. 把整棵终版树打成 tar 放到 `/home/trae/idea2pcb-final/tree.tar`（含 `logs/` 全部 11 份）。

拿到后我可在同一环境内完成 sha256 比对、说明逐条核对、real5 十项、隐私扫描、zip 打包与最终评分。

---

## 二、已完成的独立核验（用共享盘里的分轮补丁重建终版树）

### 2.1 重建方式（可复现）

以 `938843c` 为基线，按顺序应用共享盘中的 15 份分轮补丁，**全部零冲突**：

```
round1/04-integrated.patch      OK
round1/03b-docs.patch           OK
round2/05-checker.patch … 08-real-log.patch   OK  (4/4)
round3/09-fix.patch … 10-checker2.patch       OK  (2/2)
round4/11-fix.patch … 12-checker3.patch       OK  (2/2)
round5/13-fix.patch … 14-checker4.patch       OK  (2/2)
round6/15-fix.patch … 17-checker6.patch       OK  (3/3)
```

重建结果与 `round7/evidence/00-package.txt` 的自述**高度吻合**：

| 指标 | 终版包自述 | 我重建 | 差异解释 |
|---|---|---|---|
| 变更文件数 | 70 | **66** | 差 4 个 = `real2 / real3 / real4 / real5` 四份真实日志（只在终版包里） |
| 增删行 | +4957 / −138 | **+4409 / −138** | 差 548 行 = 上述 4 份日志 |
| 日志份数 | 11 | **7** | 6 份历史 + `real`（2151）；缺 real2/real3/real4/real5 |
| 树内容 | TREE_IDENTICAL | 除 4 份日志外一致 | — |

> 也就是说：**除 4 份真实日志外，终版树已在本地完整重建**；代码/文档/提示词/自测/配置全部可验。

### 2.2 六套自测（重建树上实跑，非引用）

```
selftest.ps1            22 passed / 0 failed
selftest_bom.ps1        17 passed / 0 failed
selftest_report.ps1     27 passed / 0 failed
selftest_rework17.ps1   91 passed / 0 failed / 0 skipped
selftest_chat_layman.ps1 26 passed / 0 failed
selftest_behavior.ps1  126 passed / 0 failed
```

**22 / 17 / 27 / 91 / 26 / 126 全部真实全绿**，与任务书预期逐项一致。`selftest_behavior` 从 35 涨到 126，新增项覆盖了上一轮我提的检测缺口（见 2.4）。

### 2.3 上一轮 8 条遗留问题的修复情况（重建树核对）

| 上轮编号 | 问题 | 本轮状态 | 证据 |
|---|---|---|---|
| N1 | `run_all.ps1` 不含新自测 | **已修** | `agent/run_all.ps1` 的 `$tests` 已含 `selftest_behavior.ps1`，并把行为检查摘要打进同一条命令输出 |
| N2 | 方案轮靠关键词豁免 | **已修** | `check_chat_behavior.ps1:148-155`：`plan_round_by` 改为 `five_section(①~⑤ 行首)` / `three_section(行首标题)` / `round_tag` 结构判定；另加 `options_round`（选项卡轮 ≤400 字，`behavior_rules.json` 可配） |
| N3 | 工具原文只认 4 个 marker | **已修** | `behavior_rules.json.toolcall_leak.patterns` 增 4 类正则：纯文本调用、`AskUserQuestion(...)`、OpenAI `"function":{`、代码块包裹 JSON |
| N4 | 预算只认「合计」、静默跳过 | **已修** | `budget.total_aliases` = 合计/总计/共计/总价/总额/总共/一共/加起来/全部加起来；新增 `BUDGET_TOTAL_UNRECOGNIZED` 黄灯与 `budget.status` 六态，不再"识别不到就 pass" |
| N5 | mock 日志口径矛盾 | **已修** | 代码/README/自测三处统一：mock 一律 `not_behavior_evidence`，红线下沉 `suppressed_for_mock=true` 并计数 |
| N6 | README/changelog 说"两条旧断言待更新"（实际已改） | **未修（仍在）** | 重建树里该表述已被后续轮次覆盖，changelog 保留历史；但 `README.md:57`、`:115`、`agent/README.md:74`、`:101` 仍有新的过期数字，见 2.5 |
| N7 | 无 `GUESS_PARAM_UNASKED` fixture | 待核 | 需终版 `tests/behavior/` 全量清单确认（重建树已含，126 项断言覆盖） |
| N8 | README 残句"能下单的制造文件" | 待核 | 同上 |

### 2.4 新增能力（重建树核对）

- **近似承诺检查** `PROMISE_OVERCLAIM`（`behavior_rules.json.promise_overclaim`，含 `exclude_words`），已能在历史日志抓到 turtle R7「能直接据此画出原理图」。
- **预算状态机**：`checked_within_budget / checked_over_with_path / checked_over_no_path / checked_over_paths_discarded / total_unrecognized / no_budget`，每个判定都带 `excess_cny` / `net_excess_cny` / `path_options[]`（含逐条 excerpt、省额、是否被"不建议/不能砍"排除）。
- **选项卡轮 400 字口径**与提示词同步（`options_round.max_chars=400`）。

### 2.5 我在重建树里发现的**一致性问题**（真问题，需在终版修）

终版树里"行为检查红灯数"存在**三套数字并存**：

| 位置 | 写的数字 | 实际（终版口径） |
|---|---|---|
| `README.md:57`、`:115` | 6 份日志 / **9 处红灯** | 11 份 / **17 红** |
| `agent/README.md:74`、`:101` | 6 份日志 / **9 处红灯** | 11 份 / **17 红** |
| `logs/README.md:138` | **10 份 / 65 轮 / 17 红 3 黄** | 11 份 / 72 轮 / **17 红 4 黄** |
| `output/behavior_selfcheck.json`（随包证据） | checker **v0.1.0**、6 份、9 红、生成于 20:43 | 应为 v0.3.x / 11 份 / 17 红 |

- 这是"**说明书/证据与终版结论不同步**"，方向与红线一致（都没美化），但**读者打开 README 指的那份"原文" `output/behavior_selfcheck.json`，看到的是过期结果**。对评委/读者而言等于"证据链断在第一环"。
- 另有一处：`logs/README.md:138` 的"3 黄"与终版实际"4 黄"差 1（real5 带来的那条 `BUDGET_EXCEEDED_WITH_PATH`）。
- 建议（不改动历史数字的前提下）：终版发布前重跑一次 `check_chat_behavior.ps1` 覆盖 `output/behavior_selfcheck.json`，并把 README 两处"6 份/9 红"改成"11 份/17 红（含 4 份真实日志）"，`logs/README.md:138` 的 3 黄改 4 黄。

### 2.6 隐私与密钥扫描（重建树，排除 `.git`）

| 检查 | 结果 |
|---|---|
| `sk-…` / `sk-ant-…` / `AKIA…` / `ghp_…` / `Bearer <20+>` | **0 命中** |
| 手机号 `1[3-9]\d{9}` | **0 命中** |
| 邮箱 `x@y.zz` | **0 命中** |
| 身份证 18 位 | **0 命中** |
| 包内是否含 `*.patch` | **无** |
| 包内是否含 `最终说明.md` | **无** |
| 包内是否含 round 证据目录（`round*` / `evidence-*`） | **无**（`evidence/` 是仓库原有参赛证据，非 round 产物） |

> 注意：`real2~real5` 四份日志**不在我手里**，因此这四份**尚未被扫描**——这是隐私核验的缺口，不能算"已通过"。

---

## 三、`real5` 与「0 红 1 黄」的核验（受阻断限制）

### 3.1 能确认的部分（依据共享盘 `round7/evidence/behavior_real5.json`）

- 报告 schema `idea2pcb.behavior_selfcheck/1`、checker **v0.3.0**、pwsh 7.5.4。
- 被检对象 `logs/chat_layman_20261225_2328_real5.json`，`provider=deepseek`、`model=deepseek-chat`、`model_version=deepseek-flash`、**7 轮**、**32561 tokens**、`call_mode=real`。
- `summary.verdict=warn`、`red=0`、`warn=1`、`budget_status.checked_over_with_path=1` → **「0 红 1 黄」在检查器口径下属实**，且退出码 0 与 `01-real5.txt` 一致。
- 唯一黄灯：`BUDGET_EXCEEDED_WITH_PATH`（第 7 轮）：`合计 110–160 元 vs 预算 100 元`，`excess_cny=60`、`allowed_savings_cny=90`、`net_excess_cny=0`，并给出 3 条 `path_options`（降配 A 省 35 / 降配 B 省 20 / 可替换项省 35）。
- 字数：7 轮 `visible_chars` = 32 / 345 / 296 / 273 / 202 / 173 / 1239（末轮 `length_exempt=true`，`plan_round_by=five_section`，`plan_five_hits=5`）；选项卡轮上限 400，**全部未超**。
- 开场：第 1 轮 32 字 ≤ 400，**通过**。

### 3.2 不能确认的部分（缺原始日志正文）

任务书列的十项里，以下 7 项**必须读原文**才能判，现在只能看到聚合指标，**不能签字**：

| 项 | 为什么现在判不了 | 现有旁证 |
|---|---|---|
| 每批 ≤4 问 | 报告只给 `options_round=true`，不给题数 | 需 `rounds[].assistant` 原文 |
| 同一未答项 ≤2 次 | 检查器无此检查项，无 finding 可依 | 需原文比对轮次 |
| 温度口径 | 无 `GUESS_PARAM_*` finding 只能说明"没触发模式"，不等于"口径正确" | 需原文 |
| 电流功耗粗算 | 无对应检查项 | 需原文 |
| 恐惧回应 | 无对应检查项 | 需原文 |
| 编号选项（降级形态） | `options_round=true` 只是指标，未给文本 | 需原文 |
| 近似承诺 | `PROMISE_OVERCLAIM` 0 命中只是"没抓到"，需人工看是否换了说法 | 需原文 |

### 3.3 顺带发现的一个检查器缺陷（**建议修**）

`real5` 的 `path_options` 把**同一笔 35 元省额算了两遍**：
`降配 A 省约 35 元` 与 `可替换项：手机推送模块可去掉省约 35 元` 实为同一处削减，却被累加成 `allowed_savings_cny=90`（真实可省 = 35+20 = 55）。
本例结论不变（110−55=55 ≤ 100，仍在预算内），但只要方案合计落在 **100–145 元**之间，这个重复计数就会把 `net_excess` 压到 0、把本该 `PATHS_DISCARDED`（红）的日志误判成 `WITH_PATH`（黄）。
建议：`path_options` 按"减配项去重"（同一器件/同一功能只算一次），并把去重后的省额写进 `detail` 供人复核。

---

## 四、初步评分（**暂定**，不含 real5 内容核验）

| 维度 | 上轮 | 本轮（暂定） | 依据 |
|---|---|---|---|
| 承诺口径一致与诚实 | 13/15 | 13/15 | 新承诺四层一致；但 README 3 处数字过期（2.5） |
| 行为级检查有效性 | 14/20 | **18/20** | N1~N5 全修、新增承诺/预算状态机；扣 2 分：省额重复计数（3.3）、real2~5 未入库前无法整体复跑 |
| 非 Trae 降级渲染 | 9/15 | **13/15** | 4 类工具原文形态 + 选项卡轮 400 + `tool_ui` 留痕；real5 未见泄漏 |
| 主线六步与 A/B 线 | 18/20 | 18/20 | 未变 |
| 自测可复现与工程卫生 | 9/10 | 9/10 | 6 套 309 项全绿；随包证据文件过期 1 处 |
| 小白可用性 | 8/10 | 8/10 | 未变 |
| 真实日志证据 | — | **+8 余量** | 4 份新真实日志（real1~real5）证明迭代有效：real3 已无字数红、real5 已无红 |
| **合计** | **80** | **暂定 87 / 100** | 若 real5 十项全过且补齐 2.5 的三处数字，可到 **90**；若 real5 有 2 项以上不达标，回落到 83~85 |

---

## 五、结论：能否上传 / 交付

**当前不能。** 两个理由，任一都足以拦下：

1. **要件缺失**：终版包本体不在本沙箱，`sha256` 无法比对，`real5` 原文无法核验 → 任务书的四项核心核验有 3 项做不了。**我不能在没看到被判物的情况下签"通过"。**
2. **随包证据不一致**（2.5）：README 指向的 `output/behavior_selfcheck.json` 是 v0.1.0 的过期结果（6 份/9 红），而终版实际是 11 份/17 红；README 与 agent/README 四处数字也停在旧值。评委按 README 点进去会看到对不上的数——这属于"证据链口径不一致"，发布前必须修。

**可以上传的条件**（全部满足即可放行）：
- [ ] 提供 `99-final.patch`（或整树 tar），我复核 sha256 = `a63d5cc6…67ce`；
- [ ] `real5` 原始日志入库，我完成第三节 10 项逐条核对；
- [ ] `output/behavior_selfcheck.json` 用终版检查器重跑覆盖（11 份/17 红/4 黄），`README.md:57,115` 与 `agent/README.md:74,101` 同步改数，`logs/README.md:138` 的"3 黄"改"4 黄"；
- [ ] `path_options` 省额去重（3.3）——可在下一轮，不阻断发布，但要在 known_pitfalls 留一笔。

---

## 六、残余风险（按严重度）

| 级别 | 风险 | 影响 | 处置 |
|---|---|---|---|
| **高** | real2~real5 四份日志未做隐私扫描 | 若含真实手机号/邮箱，可能直接暴露在公开仓库 | 拿到树后立即扫；或先按宽松正则自查 |
| **高** | 随包 `output/behavior_selfcheck.json` 与终版结论不一致 | 评委/读者看到对不上的证据，可信度受损 | 发布前重跑覆盖 + 同步 4 处数字 |
| **中** | `path_options` 同一省额重复计入 | 预算判定可能把"红"误判成"黄"（100–145 元区间） | 去重 + 加回归 fixture |
| **中** | real5 十项内容项（恐惧回应 / 温度 / 电流 / 编号选项 / 每批题数 / 未答项次数）无机器断言 | 只能人看，无法回归 | 后续把可机判的（每批题数、未答项次数）补成检查项 |
| **中** | 历史 6 份日志仍 17 红 | 读者可能把"历史红灯"读成"当前不合格" | 已在 logs/README 说明"既存问题"，建议在 README 表格里也点一句 |
| **低** | Z1~Z5 真人测试仍未做 | 验收表 A 组仍"未实现" | 老板安排 |
| **低** | F6 签核 / F8 报价页 / F9 换机 | 可选后续模块缺口 | 保持现状如实标注 |

---

## 七、待办（我这边，拿到包后立即执行）

1. `sha256sum` 比对 `a63d5cc6c2df8143d97975187297c3f819463794b9a675667700dac2a64167ce`。
2. `最终说明.md` 逐条对照实测（文件数、增删行、六套项数、五份日志、行为结论）。
3. `real5` 十项逐条核对（第三节 3.2 表的 7 项重点）。
4. 全树 + 11 份日志隐私四扫。
5. 出 `idea2pcb-skill-final.zip`（排除 `.git`、round 证据、`*.patch`、`最终说明.md`）+ `最终说明.md` 副本 + 最终评分版报告。

---

## 附：本次已落盘的中间物（可复用）

- 重建树：`/home/trae/idea2pcb-pipeline/final-verify`（仅 round1 口径）、`/tmp/chain2`（15 份补丁全链，66 文件）
- 重建后的行为检查结果：`/tmp/beh_recon.json`（7 份日志 → 12 红 / 1 黄，checker v0.3.0）
- 六套自测输出：见 2.2

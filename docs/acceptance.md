# 目标验收表 v1

> 这是本项目的"心脏"：把"我们要做到什么"写成一条条**机器可判定**的检查项。
> 每条都必须有：`判定方法`（谁/什么跑、看什么字段、什么值算过）。
> 状态只能填四种：`未实现` / `实现未验证` / `已验证` / `已放弃（写明原因）`。
> 只认证据，不认说法。修改日期：2026-12-25（老板修改指令第 1 条：R4 判定改为「优秀专业方案 + 支撑用户下一步计划」，不以「可画图」为条件）。
> 条目数为 **27 条**（A 6 + S 6 + F 9 + E 6）。2026-12-19 R-4：A 组旧口径按 19 号产品定义更新为 Z1~Z5 真小白测试 + R4。2026-12-20 v0.4.0：R4 改为核对**五段式方案 + 理解回显 + 画板询问**（5 段逐段写入判定方法）。

## 使用方式

- 员工交付时先自检本表，逐条附证据路径。
- 总监复核时只按本表判定，不听取口头说明。
- 任何一条 `未实现`，都必须在 README 的"现状（诚实版）"表里如实体现，不允许说明书口径高于本表。

---

## A. 对话式需求探索（主线；Z1~Z5 真小白测试 + R4 五段式方案 / v0.4.0 六步）

> 判定原则（19 号）：**只看一条主线——用户自己想清楚了没有**。Z1~Z5 必须真人、逐字记原话，不许自评、不许用「聊得挺顺」替代。
> 辅助证据（必要但不充分）：真实模型多轮日志（含 2026-12-20 v0.4.0 小乌龟 7 句重跑）、六步流程可逐轮对上（分流 → 认知提升 → 选项卡 → 理解回显 → 文档 → 画板询问）、文档每行能在对话里找到出处、未定项没混进合计。
> 不算数的证据：JSON 字段齐、文件哈希、DRC 数字、自测项数。

| 编号 | 检查项 | 判定方法 | 证据要求 | 状态（2026-12-19） | 证据 / 说明 |
|---|---|---|---|---|---|
| Z1 | 复述：聊完不给看输出，让用户自己说需求 | 说清功能 / 场景 / 预算，且用的是他自己的词 | `tests/z_test/2026-12-21_<化名>.md` 逐字原话 | 未实现 | 真人测试尚未进行（待老板帮找非团队真人，计划 2026-12-21）。辅助证据已有：`logs/chat_layman_20261219_2301_main.json`（11 轮真实模型实录，逐轮可追溯） |
| Z2 | 发现：问「有没有你一开始没想到的事？」 | 至少 1 条，如「防水要多花钱」 | 同上逐字原话 | 未实现 | 同上，待真人测试 |
| Z3 | 拍板：「A 便宜但大，B 小巧但贵，选哪个？为什么？」 | 能说「选 A 因为省钱」，不是「随便」 | 同上逐字原话 | 未实现 | 同上，待真人测试 |
| Z4 | **代价认知**：「你为了要 X 多花了多少钱？」 | 能说出 ≥1 条「为了 X 多花约 ¥Y」，不是「差不多吧」 | 同上逐字原话 | 未实现 | 19 号新增的认知校准验收；**Z4 不过 = 认知校准没做成**；决策记录实物 `logs/decision_log_20261219_2301.md`（4 条取舍）只算辅助证据，不算 Z4 |
| Z5 | **风险认知**：「这东西最坏会怎样？你能接受吗？」 | 能说出 1 条最坏情况 + 明确接受或改需求，不是「应该没事吧」 | 同上逐字原话 | 未实现 | 同上；**Z4/Z5 任一不过 = 认知校准没做成**，Z1~Z3 全过且 Z4/Z5 也过才算过 |
| R4 | **五段式方案 + 理解回显 + 画板询问**：① 我认为你要做的是（一句话 + **3 条编号功能**）；② 你可能没想到的（≤3 条）；③ 硬件清单三列表 + 合计「（预估，能改）」+ 可替换项与代价；④ 风险（最坏 / 最易翻车 / 安全动作 / 兜底）；⑤ 先问「要不要现在就画原理图和 PCB 图？」（要画→读文章 `https://oshwhub.com/article/article_lbarnkya`；不画→可交付文档）；**判定看方案是否达到「优秀专业方案」标准、能否支撑用户自主进行下一步计划（画图 / 找工程师 / 采购或其他），不以「可画图」为条件**；出文档前有「我理解你要做的是… + 我的建议是…」理解回显且用户点头 | 日志逐段核对 **5 段齐全** + 理解回显在文档之前 + 第 ⑤ 段先问画板 + 不画时给可交付文档（硬件清单 / 价格 / 可替换项与代价 / 风险），且方案达到「优秀专业方案」标准、能支撑用户下一步计划（不要求可画图） | 对话日志（`logs/chat_layman_*.json`）+ 转录 | 实现未验证 | 2026-12-20 v0.4.0 小乌龟 7 句实录 `logs/chat_layman_20261220_1509_turtle_v040.json`：7 轮走完 分流 → 认知提升 → 选项卡 → 理解回显 → 五段式 → 画板询问 + 可交付文档；**纯文本 API 无法真调 `AskUserQuestion`（输出为工具调用文本），Trae 环境才是可点击选项卡；真小白 Z1~Z5 未测，不升「已验证」** |

## B. 可选后续模块 · 选型（用户明确说「继续」才触发）

| 编号 | 检查项 | 判定方法 | 证据要求 | 状态（2026-12-16） | 证据 / 说明 |
|---|---|---|---|---|---|
| S1 | 器件检索以立创 C 编号为准 | 选型结果每条含 `lcsc_id`，且能被 `getByLcscIds` 反查命中 | 检索日志 + 反查结果 | 实现未验证 | `verify/run_verify.js` 以 C 编号（C25804 / C14663）`searchByProperties(supplierId)` 命中 2/2（见 `verify_result.json`）；尚无 `getByLcscIds` 反查日志 |
| S2 | 输出 2~3 套可采购 BOM | 同一次运行产出 ≥2 套方案，每套标明差异理由 | `tests/case2_bom/` 输出 | 已验证 | 2026-12-17：`agent/build_bom.ps1` 产出 `tests/case2_bom/output_bom.json` 2 套方案（A 全基础件 / B 含扩展件 C98220，各带 reason）；`agent/selftest_bom.ps1` 17 项全过 |
| S3 | 每颗器件带基础件/扩展件判定 | BOM 每行含 `part_type ∈ {basic, extended, unknown}` | BOM JSON | 已验证 | `output_bom.json` 每行 `part_type` 由真实目录 `part_class`（jlc-smt 商品页 2026-12-17 核对）判定：C25804/C14663=basic、C98220=extended；selftest 校验与目录一致 |
| S4 | 预估换料费可算且可解释 | BOM 汇总含 `rework_fee = 扩展件种类数 × 20`，并列出单价来源链接 | BOM JSON + 截图 | 已验证 | `output_bom.json` 方案 A：种类 0→0 元；方案 B：种类 1→20 元，`rework_fee_formula` 写明口径；每行带 `price_source_url`（jlc-smt 商品页）；selftest 可复算。注：未填单价，不编造价格 |
| S5 | 扩展件给出基础件替代建议 | 每条扩展件附 `suggest_basic_alt`（找到则给编号，找不到写原因） | BOM JSON | 已验证 | 方案 B 扩展件 C98220 → `suggest_basic_alt=C25804`（同 10kΩ/0603 且目录为 Basic）；selftest 校验替代件确为目录 Basic；找不到时写 TODO 说明 |
| S6 | 关键词模糊检索的不可信有证据 | 同一需求用"关键词"与"编号"两种方式各检索一次，记录错配样本 | 对比日志 | 未实现 | 尚无仓库内对比日志（仅有口头结论，不算证据） |

## C. 可选后续模块 · 画板 / 出厂报告（用户明确说「继续」才触发）

| 编号 | 检查项 | 判定方法 | 证据要求 | 状态（2026-12-16） | 证据 / 说明 |
|---|---|---|---|---|---|
| F1 | 原理图能放置器件并连线成功 | `SCH_PrimitiveWire.create` 返回成功数量 = 预期数量 | 已验证：2/2（`verify/verify_result.json`） | 已验证 | 2026-12-16 22:33 重跑：`wires_ok = 2/2`，`place_R1/R2/C1` 全 ok（`verify/verify_result.json`） |
| F2 | DRC 违规对象数在修复后下降 | 记录修复前后 `violation_objects`，必须严格下降 | 已验证：7→3→1 | 已验证 | `selfHeal.violationObjectCounts = 7→3→1`（`verify/verify_result.json`） |
| F3 | 悬空引脚在修复后归零或全部盖章 | 悬空引脚数或 未盖章悬空数 = 0 | 已验证：6→2→0 | 已验证 | `selfHeal.floatingPinCounts = 6→2→0`，`targetCounts = 7→3→1`（`verify/verify_result.json`） |
| F4 | 出厂报告是结构化文件 | 输出通过 `schemas/factory_report.schema.json` 校验 | 报告 JSON + 校验命令输出 | 已验证 | 2026-12-17：`agent/build_factory_report.ps1` 由 `verify/verify_result.json` 生成 `output/factory_report.json`；`agent/validate_factory_report.ps1 -Path output/factory_report.json` 输出 `[valid]`；`agent/selftest_report.ps1` 27 项全过（含 9 项篡改必报错） |
| F5 | 每条残留告警有归属分类 | 报告中每条告警含 `owner ∈ {platform, user_decision, tool_limit}` | 报告 JSON | 已验证 | `output/factory_report.json` 的 `warnings[0]`：`code=ATTRMATCHCODE`、`owner=platform`、`handling` 非空（规则映射 + `docs/signoff_boundary.md` 归属表） |
| F6 | 有人工签核栏 | 报告含 `signoff.status / risks_accepted / signed_by / signed_at` | 报告 JSON | 实现未验证 | 字段结构已齐全且已改为**待老板签**正式状态：`status=conditional_pass`、`signed_by=""`（空，不许代签）、`signed_at` 记录报告生成时间、`pending_approval_by="老板"`、`approval_requested_at` 时间戳，schema 校验通过（`signoff` 新增待签字段）；但老板尚未回复签核指令、无真人签核，**仍不能算通过**，保持「实现未验证」 |
| F7 | 工程唯一编号可回读校验 | 报告记录工程 UUID，且与实际 `getCurrentProjectInfo` 一致 | 日志 | 已验证 | `output/factory_report.json` 的 `project.uuid=8038c086…722cfc` 与 `verify/verify_result.json` 的 `project.uuid` / `verifyProjectUuid.value.uuid` 一致，且 `uuidReadbackMatched=true`；`agent/selftest_report.ps1` 自动断言 |
| F8 | 能导出 Gerber / BOM / 坐标文件 | 三份文件存在、非空、可上传下单页 | `output/` + 下单页截图 | 实现未验证 | 2026-12-17：`verify/run_verify_pcb.ps1` 跑通建板→绑定 Board→`importChanges`→自动布局/摆件→建板框→极速自动布线→`PCB_Drc.check`（bool=true，详情顶层 0 类）→导出三份文件并落盘：`output/gerber_sample.zip`（10267 B）、`output/bom_sample.csv`（494 B，UTF-16LE TSV）、`output/pick_place_sample.csv`（1458 B，UTF-16LE TSV），结果 `verify/verify_pcb_result.json` verdict=PASS；已生成 PCB/SMT 下单 URL。**未完成报价页截图**：匿名访问下单页被登录页拦截，证据 `evidence/pcb_order_page_20261217.png` 为登录框、`evidence/smt_bom_page_20261217.png` 为 BOM 上传首页，尚无价格页截图，也未实际点击上传验证，故不升「已验证」 |
| F9 | 换台电脑能重跑 | 全新环境按 README 命令跑通三案例 | 复现日志或录屏 | 未实现 | 仅本机单环境跑通原理图闭环；三案例未齐 |

## D. 工程与合规（不通过则整体不通过）

| 编号 | 检查项 | 判定方法 | 证据要求 | 状态（2026-12-16） | 证据 / 说明 |
|---|---|---|---|---|---|
| E1 | 不演示代码里不存在的功能 | 演示脚本每步都能在仓库找到对应代码或日志 | 对照表 | 实现未验证 | 2026-12-20：主线由 `agent/chat_layman.ps1` + `requirement_gate.md` v6 / SKILL v0.4.0 跑出真实日志（`logs/chat_layman_20261220_1509_turtle_v040.json`，7 轮）；专业支线由 `pro_landing_gate.md` v2 跑出三段式日志（`logs/chat_layman_20261220_1510_pro_v040.json`，3 轮）；2026-12-19 旧 v2.1 日志保留作历史证据；可选后续脚本全部带 `-UserSaidContinue` 触发闸（不带则退出码 3 跳过）：`verify/run_verify.ps1`、`verify/run_verify_pcb.ps1`、`agent/build_bom.ps1`、`agent/build_factory_report.ps1`；但真人 Z1~Z5 未测、报价页截图未完成、选型未接实时价格/库存，尚不能做到"每步都完整验证" |
| E2 | AI Agent 赛道接入模型 | 存在模型调用代码，日志含厂商/模型名/版本/输入输出 | `agent/` + `logs/` | 已验证 | 2026-12-17：`agent/run_case.ps1`（含等价 `run_case.py`）+ `logs/model_run_deepseek_20261217_2210.json`：`provider=deepseek`、`model_name=deepseek-chat`、`model_version=deepseek-flash`、`duration_ms=5086`、`usage.total_tokens=1837`、`input_digest`/`output_digest` 非空，`result=pass`；另 2026-12-19 新增多轮对话日志 `logs/chat_layman_*.json`（4 份：主流程 11 轮 / 未定项 8 轮 / 跳过校准 5 轮 / 专业支线 3 轮，含 `model_version`、时间、每轮输入输出、`usage`、`prompt_version` / `prompt_sha256`），密钥只从环境变量读 |
| E3 | README 含完整参赛话题 | 全文检索 `#嘉立创EDA AI生态热身赛` 一字不差 | README | 已验证 | README 第 5 行原文包含；2026-12-16 脚本检索命中 1 次 |
| E4 | 提交记录连续 | commit 时间分布覆盖开发期，无截止日集中上传 | `git log` | 实现未验证 | 持续项：2026-12-15/16 已有连续提交；需保持至封版（2027-02-12） |
| E5 | 仓库公开可访问 | 匿名访问仓库 URL 返回 200 | 链接 | 已验证 | 2026-12-18 项目总监复查全历史 16 笔提交无真实密钥、无 GitHub token、无 Bearer 明文后，将仓库从 private 恢复为 public（`visibility=public`），匿名复验网页与 API 均 200；证据 `evidence/repo_public_verify_20261218.txt`（原样提交）。此前 2026-12-17 员工以保护密钥为由转 private 属处置流程错误，已按任务书第 8 条红线整改；密钥轮换责任在老板 |
| E6 | 密钥不入库 | 全仓库检索 token/key/secret，无明文 | 检索输出 | 已验证 | 2026-12-16 提交前全仓扫描无 API 密钥明文 / GitHub token / `Bearer ` 明文；密钥仅从环境变量读 |

---

## 变更记录

| 日期 | 改动 | 负责人 |
|---|---|---|
| 2026-12-16 | 建立 v1，共 4 组 22 条 | 项目总监 |
| 2026-12-16 | B-03 自检：校正为 25 条；逐条按仓库证据改为真实状态并补证据列；F1~F3 用新运行记录；F7、E1、E2 如实标"实现未验证" | 员工 B |
| 2026-12-17 | B-04 后：R1~R3、E2 升「已验证」并补日志证据；E5 因仓库暂设私有改为「已放弃（临时）」并注明恢复条件 | 员工 B |
| 2026-12-17 | B-06/C-05 后：F4/F5/F7 升「已验证」并补报告与校验证据；F6 签核栏结构齐全但无真人签核，保持「实现未验证」 | 员工 B |
| 2026-12-17 | B-05 后：S2~S5 升「已验证」，补 `output_bom.json` 与 `selftest_bom.ps1`（17 项）证据；S1/S6 仍未实现 | 员工 B |
| 2026-12-17 | C-04 后：F8 改为「实现未验证」并补 PCB 链路实跑证据（三份制造文件非空、DRC 0 违规、下单 URL 已生成）；报价页截图因匿名访问触发登录拦截未完成，诚实保留未验证 | 员工 C |
| 2026-12-18 | T-1：项目总监核清历史无密钥并恢复仓库 public，匿名复验 200；E5 升「已验证」，证据 `evidence/repo_public_verify_20261218.txt` | 项目总监 / 员工回填 |
| 2026-12-18 | T-3：出厂报告签核栏改为待老板签正式状态（`signed_by=""`、`pending_approval_by=老板`、`approval_requested_at` 时间戳）；F6 仍为「实现未验证」（老板尚未签核） | 员工 B |
| 2026-12-19 | 20 号整改：D-1~D-4 / E-1~E-3 / R-2 / P-1 落地（`requirement_gate.md` v2.1、`confirm_page_template.md` v2、`decision_log_template.md`、`audience_route.md`、`pro_landing_gate.md`、`chat_layman.ps1` + 4 份真实模型日志 + 决策记录）；本表新增的 Z 组只算待验证口径，不因这些日志自动升「已验证」 | 员工 |
| 2026-12-19 | R-4：旧 R1~R3 口径按 19 号 Z1~Z5 真小白测试更新（加 Z4 代价认知 / Z5 风险认知，新增 R4 行）；B/C 组标题改为可选后续模块（用户说继续才触发）；E1/E2 补 2026-12-19 证据；全表共 27 条 | 员工 A |
| 2026-12-20 | v0.4.0（21 号修改要点）：SKILL 六步（身份分流 / 认知提升 / 选项卡连续多批 / 理解回显 / 文档 / 画板询问）；A 线五段式第 ⑤ 段改画板询问前置 + 可交付文档；B 线专业支线改三段（思路 / 选型 / 风险）；旧称统一改「五段式方案」，5 段写入 R4；文档口径同步 | 员工 A |
| 2026-12-25 | 老板修改指令第 1 条：R4 判定改为看方案是否达到「优秀专业方案」标准、能否支撑用户下一步计划，不再以「可画图」为条件；与 SKILL / 提示词 / 作品说明书口径同步 | 提示词与流程设计师 |

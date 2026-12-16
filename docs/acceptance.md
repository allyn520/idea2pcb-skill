# 目标验收表 v1

> 这是本项目的"心脏"：把"我们要做到什么"写成一条条**机器可判定**的检查项。
> 每条都必须有：`判定方法`（谁/什么跑、看什么字段、什么值算过）。
> 状态只能填四种：`未实现` / `实现未验证` / `已验证` / `已放弃（写明原因）`。
> 只认证据，不认说法。修改日期：2026-12-16。
> 条目数为 **25 条**（R 4 + S 6 + F 9 + E 6；v1 表头误写 22 条，2026-12-16 已校正）。

## 使用方式

- 员工交付时先自检本表，逐条附证据路径。
- 总监复核时只按本表判定，不听取口头说明。
- 任何一条 `未实现`，都必须在 README 的"现状（诚实版）"表里如实体现，不允许说明书口径高于本表。

---

## A. 闸门一·需求闸（Requirement Gate）

| 编号 | 检查项 | 判定方法 | 证据要求 | 状态（2026-12-16） | 证据 / 说明 |
|---|---|---|---|---|---|
| R1 | 能把一句大白话转成需求卡 | 输入一段口语化需求，输出含「人话 / 行话」双列的需求卡 | `tests/case1_requirement/` 下的输入文件 + 输出需求卡 | 实现未验证 | 提示词 v1 + `agent/run_case.py` 已落地，`input.txt` 已就绪；**缺一次成功的模型运行日志**（两条 fail 日志见 `logs/`，R1~R3 均卡在此） |
| R2 | 需求卡每条都有判定方法字段 | 遍历需求卡条目，`verify_method` 字段非空 | 脚本断言 + 日志 | 实现未验证 | `run_case.py::validate_requirement_card` 已断言 `verify_method` 非空；无成功输出 JSON 可验 |
| R3 | 歧义需求必须追问而不是猜 | 喂入含歧义样本（如"能用就行"），输出中必须包含 `questions[]` 且 ≥1 条 | 运行日志与输出 JSON | 实现未验证 | `input.txt` 含"能连手机/能用就行/别太贵"歧义，断言 `questions` 1~3 条；无成功运行日志 |
| R4 | 用户逐条确认后可冻结需求 | 冻结后需求卡写入 `confirmed: true` 与时间戳，后续不得静默变更 | 状态文件与版本对比 | 未实现 | 无确认/冻结流程与版本状态文件 |

## B. 闸门二·选型闸（Selection Gate）

| 编号 | 检查项 | 判定方法 | 证据要求 | 状态（2026-12-16） | 证据 / 说明 |
|---|---|---|---|---|---|
| S1 | 器件检索以立创 C 编号为准 | 选型结果每条含 `lcsc_id`，且能被 `getByLcscIds` 反查命中 | 检索日志 + 反查结果 | 实现未验证 | `verify/run_verify.js` 以 C 编号（C25804 / C14663）`searchByProperties(supplierId)` 命中 2/2（见 `verify_result.json`）；尚无 `getByLcscIds` 反查日志 |
| S2 | 输出 2~3 套可采购 BOM | 同一次运行产出 ≥2 套方案，每套标明差异理由 | `tests/case2_bom/` 输出 | 未实现 | 无多方案 BOM 生成代码 |
| S3 | 每颗器件带基础件/扩展件判定 | BOM 每行含 `part_type ∈ {basic, extended, unknown}` | BOM JSON | 未实现 | 验证脚本只读了 `partClass` 文本，未产出 BOM JSON |
| S4 | 预估换料费可算且可解释 | BOM 汇总含 `rework_fee = 扩展件种类数 × 20`，并列出单价来源链接 | BOM JSON + 截图 | 未实现 | 只有说明书/README 中的口径与算例，无计算代码 |
| S5 | 扩展件给出基础件替代建议 | 每条扩展件附 `suggest_basic_alt`（找到则给编号，找不到写原因） | BOM JSON | 未实现 | 无替代建议逻辑 |
| S6 | 关键词模糊检索的不可信有证据 | 同一需求用"关键词"与"编号"两种方式各检索一次，记录错配样本 | 对比日志 | 未实现 | 尚无仓库内对比日志（仅有口头结论，不算证据） |

## C. 闸门三·出厂闸（Fabrication Gate）

| 编号 | 检查项 | 判定方法 | 证据要求 | 状态（2026-12-16） | 证据 / 说明 |
|---|---|---|---|---|---|
| F1 | 原理图能放置器件并连线成功 | `SCH_PrimitiveWire.create` 返回成功数量 = 预期数量 | 已验证：2/2（`verify/verify_result.json`） | 已验证 | 2026-12-16 22:33 重跑：`wires_ok = 2/2`，`place_R1/R2/C1` 全 ok（`verify/verify_result.json`） |
| F2 | DRC 违规对象数在修复后下降 | 记录修复前后 `violation_objects`，必须严格下降 | 已验证：7→3→1 | 已验证 | `selfHeal.violationObjectCounts = 7→3→1`（`verify/verify_result.json`） |
| F3 | 悬空引脚在修复后归零或全部盖章 | 悬空引脚数或 未盖章悬空数 = 0 | 已验证：6→2→0 | 已验证 | `selfHeal.floatingPinCounts = 6→2→0`，`targetCounts = 7→3→1`（`verify/verify_result.json`） |
| F4 | 出厂报告是结构化文件 | 输出通过 `schemas/factory_report.schema.json` 校验 | 报告 JSON + 校验命令输出 | 未实现 | 只有 Schema 文件，无生成代码与校验输出 |
| F5 | 每条残留告警有归属分类 | 报告中每条告警含 `owner ∈ {platform, user_decision, tool_limit}` | 报告 JSON | 未实现 | 同 F4（无报告生成） |
| F6 | 有人工签核栏 | 报告含 `signoff.status / risks_accepted / signed_by / signed_at` | 报告 JSON | 未实现 | 同 F4（签核边界见 `docs/signoff_boundary.md`） |
| F7 | 工程唯一编号可回读校验 | 报告记录工程 UUID，且与实际 `getCurrentProjectInfo` 一致 | 日志 | 实现未验证 | 验证脚本已改为强制新建唯一工程 + 回读校验：`project.uuidReadbackMatched=true`、`verifyProjectUuid` ok（`verify_result.json`）；但结构化出厂报告未实现，"报告记录 UUID"尚无法验收 |
| F8 | 能导出 Gerber / BOM / 坐标文件 | 三份文件存在、非空、可上传下单页 | `output/` + 下单页截图 | 未实现 | PCB 链路未打通，预研见 `docs/pcb_link_plan.md` |
| F9 | 换台电脑能重跑 | 全新环境按 README 命令跑通三案例 | 复现日志或录屏 | 未实现 | 仅本机单环境跑通原理图闭环；三案例未齐 |

## D. 工程与合规（不通过则整体不通过）

| 编号 | 检查项 | 判定方法 | 证据要求 | 状态（2026-12-16） | 证据 / 说明 |
|---|---|---|---|---|---|
| E1 | 不演示代码里不存在的功能 | 演示脚本每步都能在仓库找到对应代码或日志 | 对照表 | 实现未验证 | 第 5 步已改为 `verify/run_verify.js` 真实可复跑的悬空引脚自愈（6→2→0）；第 2/3/6 步已标 `[规划中]`，尚不能做到"每步都有代码或日志" |
| E2 | AI Agent 赛道接入模型 | 存在模型调用代码，日志含厂商/模型名/版本/输入输出 | `agent/` + `logs/` | 实现未验证 | `agent/run_case.py` + 提示词 v1 + 两条 fail 日志（缺 `DEEPSEEK_API_KEY`；匿名网关 HTTP 400），**无成功运行日志**，不能标已验证 |
| E3 | README 含完整参赛话题 | 全文检索 `#嘉立创EDA AI生态热身赛` 一字不差 | README | 已验证 | README 第 5 行原文包含；2026-12-16 脚本检索命中 1 次 |
| E4 | 提交记录连续 | commit 时间分布覆盖开发期，无截止日集中上传 | `git log` | 实现未验证 | 持续项：2026-12-15/16 已有连续提交；需保持至封版（2027-02-12） |
| E5 | 仓库公开可访问 | 匿名访问仓库 URL 返回 200 | 链接 | 已验证 | `git ls-remote` 匿名可读；`https://github.com/allyn520/idea2pcb-skill` 公开 |
| E6 | 密钥不入库 | 全仓库检索 token/key/secret，无明文 | 检索输出 | 已验证 | 2026-12-16 提交前全仓扫描无 `sk-` / `ghp_` / `Bearer ` 明文；密钥仅从环境变量读 |

---

## 变更记录

| 日期 | 改动 | 负责人 |
|---|---|---|
| 2026-12-16 | 建立 v1，共 4 组 22 条 | 项目总监 |
| 2026-12-16 | B-03 自检：校正为 25 条；逐条按仓库证据改为真实状态并补证据列；F1~F3 用新运行记录；F7、E1、E2 如实标"实现未验证" | 员工 B |
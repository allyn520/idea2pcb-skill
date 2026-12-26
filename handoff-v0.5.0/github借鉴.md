# GitHub 借鉴（v0.5.0 · 实际抓取，非二手转述）

抓取时间：**2026-12-26**（本机 `date -I` = 2026-12-26）；工具：`curl -sS -m 25 -w "%{http_code}"`；来源均为 `raw.githubusercontent.com`。

抓取记录（HTTP 状态 + 字节数，可复现）：

| 仓库 | URL | 状态 | 字节 |
|---|---|---|---|
| anthropics/skills | `https://raw.githubusercontent.com/anthropics/skills/main/README.md` | 200 | 5547 |
| anthropics/skills（skill 本体） | `https://raw.githubusercontent.com/anthropics/skills/main/skills/docx/SKILL.md` | 200 | 7488 |
| obra/superpowers | `https://raw.githubusercontent.com/obra/superpowers/main/README.md` | 200 | 14886 |
| travisvn/awesome-claude-skills | `https://raw.githubusercontent.com/travisvn/awesome-claude-skills/main/README.md` | 200 | 21783 |
| ComposioHQ/awesome-claude-skills | `https://raw.githubusercontent.com/ComposioHQ/awesome-claude-skills/master/README.md`（默认分支是 `master`；`main` 返回 404） | 200 | 40668 |

> 说明：第一个 404 是 `ComposioHQ/.../main/README.md`（仓库默认分支为 `master`），换 `master` 后 200；`anthropics/skills/main/spec/README.md` 也是 404，所以 spec 未作为来源。

---

## 1. 自包含目录 + SKILL.md 承载元数据（anthropics/skills）

**摘录**（README.md L18，≤3 行）：

> Each skill is self-contained in its own folder with a `SKILL.md` file containing the instructions and metadata that Claude uses. Browse through these skills to get inspiration for your own skills or to understand different patterns and approaches.

**提炼**：skill 必须自包含——宿主要能只靠一个目录（SKILL.md + references）跑起来，元数据写在 SKILL.md 里。

**落到哪**：`SKILL.md` L14-20「装进宿主（5 行）」保留并强调「`SKILL.md` 与 `references/` 必须同目录，不能只拷 `SKILL.md`」；新增的 `references/hardware_plan_template.md` 也放进同目录，保证自包含。

---

## 2. description 写触发词 + 明确「不适用」（anthropics/skills · skills/docx/SKILL.md）

**摘录**（SKILL.md L3，取 2 行）：

> `description: "Use this skill whenever the user wants to create, read, edit, or manipulate Word documents (.docx files)... Triggers include: any mention of 'Word doc', 'word document', '.docx'..."`
> `Do NOT use for PDFs, spreadsheets, Google Docs, or general coding tasks unrelated to document generation.`

**提炼**：description 里同时写「什么时候用（触发词）」和「什么时候别用」；触发词要贴用户真实说法。

**落到哪**：`SKILL.md` L3 front matter——补用户原话触发词「给我硬件清单」「生成一份 markdown 方案」「把硬件信息写全」，并写「不适用：已画好的图只要检查（用 EDA 自带 DRC）、要固件 / 结构件 / 量产工艺」。

---

## 3. 交付前自检 / Verify the output（anthropics/skills · skills/docx/SKILL.md）

**摘录**（L36-L38，≤3 行）：

> ## Verify the output
> After writing a `.docx`, render it and look at it:

**提炼**：产出物不是「写完就算」，要有一段固定的验证动作；验证动作写成可逐条打勾的步骤，而不是「请自行检查」。

**落到哪**：`SKILL.md` L99-111「陌生人下单测试」（四问逐行自检）+ `references/hardware_plan_template.md` L142-148「写文件前的自检（逐条打勾）」5 条。这直接回应了本次打回的核心（示例写了「一块指甲盖大的开发板」而没人验证「拿这句话能买到吗」）。

---

## 4. 先问「你到底想做什么」，再分块交付（obra/superpowers）

**摘录**（README.md L38、L40）：

> Instead, it steps back and asks you what you're really trying to do.
> Once it's teased a spec out of the conversation, it shows it to you in chunks short enough to actually read and digest.

**提炼**：① 不要一上来就产出，先问清意图；② 产出要分块，每块短到能读完。

**落到哪**：① 保留六步主线第 1~4 步（身份分流 → 认知提升 → 选项卡 → 理解回显），**没有**改成「一句话直接甩清单」；② 方案轮定「先看结论 ≤200 字 → 五段式 → md 文件」的三段式顺序（`SKILL.md` L64-66、`confirm_page_template.md` L7-11）。

---

## 5. 渐进披露 + 示例密度（travisvn / ComposioHQ 两个 awesome 列表）

**摘录**（travisvn README L21、L202、L204）：

> Skills employ a **progressive disclosure architecture** for efficiency:
> **Keep descriptions concise** - The frontmatter description is used for skill discovery
> **Include examples** - Show specific examples in your SKILL.md

**摘录**（ComposioHQ README L103、L432）：

> Skills load progressively. At session start, the agent sees only each skill's name and description — roughly 100 tokens per skill. The full SKILL.md body (typically under 5,000 tokens) loads only when the agent decides the skill is relevant to the current task.
> Write instructions for Claude, not end users

**提炼**：SKILL.md 主文件要薄、细节进 references 按需加载；示例（few-shot）比形容词更能约束输出；指令是写给模型执行的，不是写给读者欣赏的。

**落到哪**：`SKILL.md` 压到 **160 行**（≤160 门槛），把采购表列定义、九块骨架、完整样例全部下沉到 `references/confirm_page_template.md`（168 行）与 `references/hardware_plan_template.md`（148 行）；`references/fewshot_a_line.md` 换成七列下单级样例（示例密度上升，形容词减少）。

---

## 未借鉴 / 明确不采纳

| 来源里的做法 | 为什么不采纳 |
|---|---|
| obra/superpowers 的「subagent-driven development / 自动跑几小时」 | 本 skill 的定位是陪用户聊清需求、交付方案；自动长跑与「不替用户拍板」红线冲突 |
| anthropics docx 的「渲染成图再看」 | 本 skill 的交付物是 markdown 文本，没有可渲染的二进制产物；改成「陌生人口语测试 + 写文件前 5 条自检」 |
| awesome 列表里「安全审计脚本」类做法 | 本次改动范围只到提示词与模板；脚本侧（`agent/*.ps1`）归其他角色 |

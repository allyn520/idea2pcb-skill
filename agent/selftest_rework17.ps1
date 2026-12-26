# Idea2PCB v0.4.0 结构自检（离线：不调用模型、不需要密钥、不联网）
# 对照：21-修改要点-v0.4.0-2026-12-20.md（六步主线 / 五段式 / 专业三段式 / 画板询问前置 / 可交付文档）
#      20-员工整改清单 第十节 F-3（无 pwsh 时 SKIP 不中断；输出 passed/failed/skipped；退出码 0）
# 说明：本脚本只做「文件里的口径对不对」的结构检查，不能替代真模型重跑实测和真小白验收。
# 用法（仓库根目录）：pwsh -NoProfile -File agent/selftest_rework17.ps1
#       或 Windows PowerShell 5.1：powershell -NoProfile -ExecutionPolicy Bypass -File agent\selftest_rework17.ps1
# 退出码 0 = 没有失败（允许有 skipped）；非 0 = 有失败。

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$script:pass = 0
$script:fail = 0
$script:skip = 0
function Check-True {
    param([bool]$Cond, [string]$Name)
    if ($Cond) { $script:pass++; Write-Output "[ok]   $Name" }
    else { $script:fail++; Write-Output "[FAIL] $Name" }
}
function Check-Skip {
    param([string]$Name, [string]$Reason = '无 pwsh')
    $script:skip++
    Write-Output "[skip] $Name（$Reason）"
}
function Read-Text([string]$rel) {
    $full = Join-Path $repoRoot $rel
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { return '' }
    return [System.IO.File]::ReadAllText($full, [System.Text.UTF8Encoding]::new($false))
}

$pwshCmd = Get-Command pwsh -ErrorAction SilentlyContinue
$pwshExe = $null
if ($pwshCmd) { $pwshExe = $pwshCmd.Source }

# =====================================================================
# 一、版本号统一 v0.4.0（21 号验收 9）
# =====================================================================
$skill = Read-Text 'skills/idea2pcb-3gates/SKILL.md'
$gateRef = Read-Text 'skills/idea2pcb-3gates/references/requirement_gate.md'
$tplRef = Read-Text 'skills/idea2pcb-3gates/references/confirm_page_template.md'
$pipeRef = Read-Text 'skills/idea2pcb-3gates/references/optional-pipeline.md'
$proRef = Read-Text 'skills/idea2pcb-3gates/references/pro_landing_gate.md'
$routeRef = Read-Text 'skills/idea2pcb-3gates/references/audience_route.md'
$gateAgent = Read-Text 'agent/prompts/requirement_gate.md'
$tplAgent = Read-Text 'agent/prompts/confirm_page_template.md'
$proAgent = Read-Text 'agent/prompts/pro_landing_gate.md'
$routeAgent = Read-Text 'agent/prompts/audience_route.md'

Check-True ($skill.Contains('version: 0.4.0')) '版本 SKILL.md front matter = 0.4.0'
Check-True ($gateRef.Contains('v0.4.0')) '版本 references/requirement_gate.md 标 v0.4.0'
Check-True ($tplRef.Contains('v0.4.0')) '版本 references/confirm_page_template.md 标 v0.4.0'
Check-True ($pipeRef.Contains('v0.4.0')) '版本 references/optional-pipeline.md 标 v0.4.0'
Check-True ($proRef.Contains('v0.4.0')) '版本 references/pro_landing_gate.md 标 v0.4.0'
Check-True ($routeRef.Contains('v0.4.0')) '版本 references/audience_route.md 标 v0.4.0'
Check-True (Test-Path -LiteralPath (Join-Path $repoRoot 'skills/idea2pcb-3gates/references/audience_route.md')) 'references/audience_route.md 已存在（SKILL 第一步引用）'
Check-True ($gateRef -eq $gateAgent -and $gateRef.Length -gt 1000) 'references 与 agent/prompts 的 requirement_gate.md 两份完全一致'
Check-True ($tplRef -eq $tplAgent -and $tplRef.Length -gt 1000) 'references 与 agent/prompts 的 confirm_page_template.md 两份完全一致'
Check-True ($proRef -eq $proAgent -and $proRef.Length -gt 1000) 'references 与 agent/prompts 的 pro_landing_gate.md 两份完全一致'
Check-True ($routeRef -eq $routeAgent -and $routeRef.Length -gt 500) 'references 与 agent/prompts 的 audience_route.md 两份完全一致'

# =====================================================================
# 二、SKILL.md · 六步主线（21 号改动 B / C / D / E）
# =====================================================================
Check-True ($skill.Contains('身份分流') -and $skill.Contains('认知提升') -and $skill.Contains('选项卡明确需求') -and $skill.Contains('理解回显') -and $skill.Contains('出文档') -and $skill.Contains('画板询问')) 'SKILL 主线六步齐全：身份分流 / 认知提升 / 选项卡明确需求 / 理解回显 / 出文档 / 画板询问'
Check-True ($skill.Contains('你是想让我陪你把想法捋清楚，还是心里已经有方案、想让我帮你落地？')) 'SKILL 第一步含分流问句原句'
Check-True ($skill.Contains('references/audience_route.md')) 'SKILL 第一步显式引用 references/audience_route.md'
Check-True ($skill.Contains('references/requirement_gate.md') -and $skill.Contains('references/pro_landing_gate.md') -and $skill.Contains('references/confirm_page_template.md') -and $skill.Contains('references/optional-pipeline.md')) 'SKILL 四条路径都指向 references/ 内文件（自包含）'
Check-True ($skill.Contains('AskUserQuestion') -and $skill.Contains('一轮对话里可以连续多次调用工具') -and $skill.Contains('最少的用户来回次数') -and $skill.Contains('不是限制工具调用次数')) 'SKILL 改动用工具：一轮里连续多次调用 AskUserQuestion，用最少用户来回'
Check-True ($skill.Contains('推荐项排第一') -and $skill.Contains('（推荐）') -and $skill.Contains('multiSelect')) 'SKILL 选项卡规则：推荐项排第一标（推荐）、可多选设 multiSelect'
Check-True ($skill.Contains('不是五段式') -and $skill.Contains('我理解你要做的是') -and $skill.Contains('我的建议是')) 'SKILL 理解回显：「我理解你要做的是 + 我的建议是」，不是五段式'
Check-True ($skill.Contains('A 对，就按这个出方案') -and $skill.Contains('B 有一处要改')) 'SKILL 理解回显用选项卡：A 对就出方案 / B 有一处要改'
Check-True ($skill.Contains('A 线 · 五段式') -and $skill.Contains('B 线 · 三段式') -and $skill.Contains('思路 → 选型 → 风险')) 'SKILL 输出结构：A 线五段式 / B 线三段式（思路 → 选型 → 风险）'
Check-True ($skill.Contains('要不要现在就画原理图和 PCB 图？')) 'SKILL 第 6 步：明确问「要不要现在就画原理图和 PCB 图？」'
Check-True ($skill.Contains('https://oshwhub.com/article/article_lbarnkya') -and $skill.Contains('画图前必须读取')) 'SKILL 引用嘉立创画图文章（画图前必须读取）'
Check-True ($skill.Contains('能支撑用户自主进行下一步计划') -and $skill.Contains('后续可选功能') -and $skill.Contains('不列为本次交付门槛') -and (-not $skill.Contains('其他 AI 或真人专家'))) 'SKILL 交付口径（2026-12-25 起）：方案够专业、支撑用户自主进行下一步计划，画图/PCB 是后续可选功能不列为交付门槛（旧句「其他 AI 或真人专家直接据此画出原理图」不再作为交付要求）'
Check-True ($skill.Contains('不提旧流程的内部代号') -and $skill.Contains('不提打样') -and $skill.Contains('不向用户甩 JSON')) 'SKILL 红线保留：不提内部代号 / 不提打样 / 不甩 JSON'
Check-True ($skill.Contains('不提打样、实物、点亮')) 'SKILL 红线：不提打样 / 实物 / 点亮'

# =====================================================================
# 三、references/requirement_gate.md · A 线（改动 A~D）
# =====================================================================
Check-True ($gateRef.Contains('## 第 0 步 · 身份分流')) 'A 线改动 A：第 0 步身份分流（在开场之前）'
Check-True ($gateRef.Contains('你是想让我陪你把想法捋清楚，还是心里已经有方案、想让我帮你落地？')) 'A 线分流问句原句'
Check-True ($gateRef.Contains('不要') -and $gateRef.Contains('同时弹选项卡')) 'A 线分流问完就停，不同时弹选项卡'
Check-True ($gateRef.Contains('直接进 B 线') -and $gateRef.Contains('pro_landing_gate.md')) 'A 线：第一句带参数/有方案 → 直接进 B 线（不问分流句）'
Check-True ($gateRef.Contains('## 第 1 步 · 复述一句 + 认知提升')) 'A 线改动 B：认知提升在选项卡之前'
Check-True ($gateRef.Contains('1~2 条') -and $gateRef.Contains('用户可能没想到')) 'A 线认知提升：主动给 1~2 条用户可能没想到的点'
Check-True ($gateRef.Contains('一轮对话里可以连续多次调用工具') -and $gateRef.Contains('立刻再调第二批') -and $gateRef.Contains('用最少的用户来回次数')) 'A 线改动 C：一轮里连续多次调用工具、立刻再调第二批、用最少用户来回'
Check-True ($gateRef.Contains('一定要完全明确需求再出文档，不许猜')) 'A 线改动 C：完全明确需求再出文档，不许猜'
Check-True ($gateRef.Contains('放哪') -and $gateRef.Contains('多大') -and $gateRef.Contains('供电') -and $gateRef.Contains('预算') -and $gateRef.Contains('查看方式') -and $gateRef.Contains('最在意') -and $gateRef.Contains('最怕') -and $gateRef.Contains('要不要做板子')) 'A 线问题清单 8 项齐全（放哪/多大/供电/预算/查看方式/最在意/最怕/要不要做板子）'
Check-True ($gateRef.Contains('AskUserQuestion') -and $gateRef.Contains('推荐项排第一位') -and $gateRef.Contains('multiSelect: true')) 'A 线：必须调用 AskUserQuestion、推荐项排第一、多选设 multiSelect'
Check-True ($gateRef.Contains('本环境无点击选项')) 'A 线：仅当环境无工具才降级文字选项'
Check-True ($gateRef.Contains('## 第 3 步 · 理解回显')) 'A 线改动 D：理解回显（在出五段式之前）'
Check-True ($gateRef.Contains('我理解你要做的是') -and $gateRef.Contains('我的建议是') -and $gateRef.Contains('不是五段式')) 'A 线理解回显：我理解你要做的是… + 我的建议是…，不是五段式'
Check-True ($gateRef.Contains('A 对，就按这个出方案') -and $gateRef.Contains('B 有一处要改')) 'A 线回显用选项卡：A 对就出方案 / B 有一处要改'
Check-True ($gateRef.Contains('① 我认为你要做的是') -and $gateRef.Contains('② 你可能没想到的') -and $gateRef.Contains('③ 大概需要这些硬件') -and $gateRef.Contains('④ 会有什么风险') -and $gateRef.Contains('⑤')) 'A 线五段式 ①~⑤ 齐'
Check-True ($gateRef.Contains('3 条编号功能') -and $gateRef.Contains('预估，能改') -and $gateRef.Contains('可替换项与代价')) 'A 线五段式：3 条编号功能 / 预估，能改 / 可替换项与代价'
Check-True ($gateRef.Contains('要不要现在就画原理图和 PCB 图？')) 'A 线第 ⑤ 段：先问「要不要现在就画原理图和 PCB 图？」'
Check-True ($gateRef.Contains('https://oshwhub.com/article/article_lbarnkya') -and $gateRef.Contains('画图前必须读取') -and $gateRef.Contains('不抓')) 'A 线：画图前必须读文章，提问阶段不抓'
Check-True ($gateRef.Contains('confirm_page_template.md') -and $gateRef.Contains('optional-pipeline.md')) 'A 线指向 confirm_page_template.md 与 optional-pipeline.md'
Check-True ($gateRef.Contains('不甩 JSON') -and $gateRef.Contains('不提打样') -and $gateRef.Contains('用户跳过校准')) 'A 线红线：不甩 JSON / 不提打样 / 用户跳过校准留痕'
Check-True (-not $gateRef.Contains('第 0 步 · 身份分流') -or $gateRef.IndexOf('## 第 0 步 · 身份分流') -lt $gateRef.IndexOf('## A 线流程')) 'A 线：身份分流在 A 线流程之前'

# =====================================================================
# 四、references/confirm_page_template.md · 五段式（改动 A / B）
# =====================================================================
Check-True ($tplRef.Contains('## 1. 我认为你要做的是') -and $tplRef.Contains('## 2. 你可能没想到的') -and $tplRef.Contains('## 3. 大概需要这些硬件（预估，能改）') -and $tplRef.Contains('## 4. 会有什么风险（看完再决定）') -and $tplRef.Contains('## 5. 要不要现在就画原理图和 PCB 图？')) '五段式模板 1~5 段标题齐全（第 ⑤ 段=画板询问）'
Check-True ($tplRef.Contains('必须 3 条编号') -and $tplRef.Contains('1. 【能干什么】') -and $tplRef.Contains('2. 【能干什么】') -and $tplRef.Contains('3. 【能干什么】')) '第 1 段：必须有 3 条编号功能'
Check-True ($tplRef.Contains('（预估，能改）')) '第 3 段：合计必须标「（预估，能改）」'
Check-True ($tplRef.Contains('可以换的（换了要付什么代价）') -and $tplRef.Contains('可替换项与代价')) '第 3 段：有可替换项与代价'
Check-True ($tplRef.Contains('最坏情况') -and $tplRef.Contains('最容易翻车的地方') -and $tplRef.Contains('安全提醒') -and $tplRef.Contains('兜底方案')) '第 4 段：最坏 / 最易翻车 / 安全动作 / 兜底齐全'
Check-True ($tplRef.Contains('要不要现在就画原理图和 PCB 图？')) '第 ⑤ 段：先问「要不要现在就画原理图和 PCB 图？」'
Check-True ($tplRef.Contains('https://oshwhub.com/article/article_lbarnkya') -and $tplRef.Contains('画图前必须读取') -and $tplRef.Contains('严格按文章要求画原理图和 PCB')) '要画 → 画图前必须读取嘉立创文章，严格按文章要求画'
Check-True ($tplRef.Contains('这时才展开') -and $tplRef.Contains('四步路线') -and $tplRef.Contains('lceda-pro doctor')) '嘉立创四步路线只在用户说要画时才展开'
Check-True ($tplRef.Contains('## 可交付文档（用户不画原理图 / PCB 时交这份）')) '新增「可交付文档」段（用户不画时交）'
Check-True ($tplRef.Contains('### 硬件清单') -and $tplRef.Contains('### 可替换项与代价') -and $tplRef.Contains('### 风险')) '可交付文档含：硬件清单 / 可替换项与代价 / 风险'
Check-True ($tplRef.Contains('合计：¥XX–XX（预估，能改）')) '可交付文档：合计标「（预估，能改）」'
Check-True ($tplRef.Contains('支撑用户自主进行下一步计划') -and $tplRef.Contains('优秀的专业方案') -and $tplRef.Contains('不许有模糊表述') -and (-not $tplRef.Contains('其他 AI 或真人专家'))) '可交付文档：交付标准改为「优秀的专业方案、支撑用户自主进行下一步计划」(v0.4.0 起)，不许有模糊表述；旧句「其他 AI 或真人专家直接据此画出原理图」不再作为交付要求'
Check-True ($tplRef.Contains('❌ 第 ⑤ 段没问')) '反例：第 ⑤ 段没问画板询问算不合格'

# =====================================================================
# 五、agent/prompts/pro_landing_gate.md · B 线三段式 + 理解回显
# =====================================================================
Check-True ($proRef.Contains('固定输出结构（三段，顺序不变）')) 'B 线改动 A：固定输出结构 = 三段'
Check-True ($proRef.Contains('1. **思路**') -and $proRef.Contains('2. **选型**') -and $proRef.Contains('3. **风险**')) 'B 线三段：思路 / 选型 / 风险'
Check-True ($proRef.Contains('占空比') -and $proRef.Contains('电感量') -and $proRef.Contains('损耗') -and $proRef.Contains('温升')) 'B 线思路段：关键粗算（占空比/电感量/电流/损耗/温升）'
Check-True ($proRef.Contains('推荐器件') -and $proRef.Contains('替代方案') -and $proRef.Contains('成本估算') -and $proRef.Contains('换料费') -and $proRef.Contains('未计入项')) 'B 线选型段含：推荐器件 + 替代方案 + 成本估算（换料费/未计入项）'
Check-True ($proRef.Contains('至少 3 条') -and $proRef.Contains('触发条件') -and $proRef.Contains('缓解手段') -and $proRef.Contains('DRC 查不出来')) 'B 线风险段：≥3 条、排序、触发条件与缓解手段、哪些 DRC 查不出'
Check-True ($proRef.Contains('不写大白话场景') -and $proRef.Contains('用起来是这样的')) 'B 线：不写大白话场景（反例：用起来是这样的）'
Check-True ($proRef.Contains('理解回显') -and $proRef.Contains('我理解你的约束是') -and $proRef.Contains('我的建议是') -and $proRef.Contains('用户点头再出方案')) 'B 线改动 B：出三段式前先理解回显「我理解你的约束是…，我的建议是…」，点头再出'
Check-True ($proRef.Contains('可以跳过回显')) 'B 线：已给完整参数可以跳过回显直接出方案'
Check-True (-not $proRef.Contains('固定输出结构（五段')) 'B 线旧五段结构已删除'
Check-True (-not $proRef.Contains('关键电路思路')) 'B 线旧段名「关键电路思路」已删除'
Check-True ($proRef.Contains('就照他的') -and $proRef.Contains('不许装作比他懂') -and $proRef.Contains('DRC 全绿 ≠ 电路正确')) 'B 线保留：指定型号照他的 / 不许装作比他懂 / DRC 全绿≠电路正确'
Check-True ($proRef.Contains('https://oshwhub.com/article/article_lbarnkya') -and $proRef.Contains('画图前必须读取')) 'B 线出口：要画图前必须读取嘉立创文章'

# =====================================================================
# 六、audience_route.md（分流） + optional-pipeline.md（文章引用）
# =====================================================================
Check-True ($routeRef.Contains('你是想让我陪你把想法捋清楚，还是心里已经有方案、想让我帮你落地？')) 'audience_route 含指定分流问句（原句）'
Check-True ($routeRef.Contains('开场第一句就问这一句')) 'audience_route：开场第一句就是分流问句'
Check-True ($routeRef.Contains('你是小白还是专业') -and $routeRef.Contains('不许列选项让用户回数字')) 'audience_route：不问「你是小白还是专业」、不让回数字/字母'
Check-True ($routeRef.Contains('直接进 B 支线') -and $routeRef.Contains('requirement_gate.md') -and $routeRef.Contains('pro_landing_gate.md')) 'audience_route：两条路各指向对应提示词，带参数直接进 B'
Check-True ($pipeRef.Contains('画图前必须读取') -and $pipeRef.Contains('https://oshwhub.com/article/article_lbarnkya') -and $pipeRef.Contains('提问阶段不抓这篇文章的关键词') -and $pipeRef.Contains('严格按文章要求画原理图和 PCB')) 'optional-pipeline 二、画板最前：画图前必须读取文章，提问阶段不抓'
Check-True ($pipeRef.Contains('lceda-pro doctor') -and $pipeRef.Contains('Gerber') -and $pipeRef.Contains('不支付')) 'optional-pipeline 嘉立创 CLI 流程保留（未乱动）'

# =====================================================================
# 七、R-4 可选后续触发闸（保留；无 pwsh 时 SKIP 不中断 —— F-3）
# =====================================================================
$bomSrc = Read-Text 'agent/build_bom.ps1'
$reportSrc = Read-Text 'agent/build_factory_report.ps1'
$rvSrc = Read-Text 'verify/run_verify.ps1'
$rvPcbSrc = Read-Text 'verify/run_verify_pcb.ps1'
$rvJs = Read-Text 'verify/run_verify.js'
$rvPcbJs = Read-Text 'verify/run_verify_pcb.js'
$probeJs = Read-Text 'verify/pitfall_probe.js'
Check-True ($bomSrc.Contains('[switch]$UserSaidContinue') -and $bomSrc.Contains('exit 3') -and $bomSrc.Contains('可选后续模块')) 'R-4 build_bom.ps1 触发闸：只有 -UserSaidContinue 才触发'
Check-True ($reportSrc.Contains('[switch]$UserSaidContinue') -and $reportSrc.Contains('exit 3') -and $reportSrc.Contains('可选后续模块')) 'R-4 build_factory_report.ps1 触发闸：只有 -UserSaidContinue 才触发'
Check-True ($rvPcbSrc.Contains('[switch]$UserSaidContinue') -and $rvPcbSrc.Contains('exit 3') -and $rvPcbSrc.Contains('__IDEA2PCB_USER_SAID_CONTINUE__')) 'R-4 verify/run_verify_pcb.ps1 触发闸 + 注入「用户已说继续」标记'
Check-True ($rvSrc.Contains('[switch]$UserSaidContinue') -and $rvSrc.Contains('exit 3') -and $rvSrc.Contains('__IDEA2PCB_USER_SAID_CONTINUE__')) 'R-4 verify/run_verify.ps1 触发闸 + 注入标记'
$jsGuard = "__IDEA2PCB_USER_SAID_CONTINUE__ === 'undefined'"
Check-True ($rvJs.Contains($jsGuard) -and $rvPcbJs.Contains($jsGuard) -and $probeJs.Contains($jsGuard)) 'R-4 verify/*.js 三个脚本都带「用户说继续」守卫'

if ($pwshExe) {
    & $pwshExe -NoProfile -File (Join-Path $repoRoot 'agent/build_bom.ps1') *> $null
    Check-True ($LASTEXITCODE -eq 3) 'R-4 不带 -UserSaidContinue 跑 build_bom.ps1 → 退出码 3（跳过）'
    & $pwshExe -NoProfile -File (Join-Path $repoRoot 'agent/build_factory_report.ps1') *> $null
    Check-True ($LASTEXITCODE -eq 3) 'R-4 不带 -UserSaidContinue 跑 build_factory_report.ps1 → 退出码 3（跳过）'
    & $pwshExe -NoProfile -File (Join-Path $repoRoot 'verify/run_verify.ps1') *> $null
    Check-True ($LASTEXITCODE -eq 3) 'R-4 不带 -UserSaidContinue 跑 verify/run_verify.ps1 → 退出码 3（跳过，不启动 lceda-pro）'
    & $pwshExe -NoProfile -File (Join-Path $repoRoot 'verify/run_verify_pcb.ps1') *> $null
    Check-True ($LASTEXITCODE -eq 3) 'R-4 不带 -UserSaidContinue 跑 verify/run_verify_pcb.ps1 → 退出码 3（跳过，不启动 lceda-pro）'
} else {
    Check-Skip 'R-4 build_bom / build_factory_report / run_verify / run_verify_pcb 不带参数退出码 3（4 项）' '无 pwsh'
}

# =====================================================================
# 八、文档口径（F-4：确认页 → 五段式方案；旧主线清零）
# =====================================================================
$readme = Read-Text 'README.md'
$manual = Read-Text 'docs/作品说明书.md'
$acc = Read-Text 'docs/acceptance.md'
Check-True ($readme.Contains('五段式方案') -and (-not $readme.Contains('确认页'))) 'README：「确认页」统一改为「五段式方案」'
Check-True ($manual.Contains('五段式方案') -and (-not $manual.Contains('确认页'))) '作品说明书：「确认页」统一改为「五段式方案」'
Check-True ($acc.Contains('五段式方案') -and (-not $acc.Contains('确认页'))) '验收表：「确认页」统一改为「五段式方案」'
Check-True ($acc.Contains('| Z1 |') -and $acc.Contains('| Z2 |') -and $acc.Contains('| Z3 |') -and $acc.Contains('| Z4 |') -and $acc.Contains('| Z5 |')) '验收表 Z1~Z5 保留（真人测试未做=未实现）'

# 全仓旧口径清零（除 changelog/ 历史记录）：5 个词用字符码拼出来，避免本文件自己命中
$banTerms = @(
    (-join [char[]](0x4E09, 0x9053, 0x95F8, 0x95E8)),
    (-join [char[]](0x9009, 0x578B, 0x95F8)),
    (-join [char[]](0x51FA, 0x5382, 0x95F8)),
    (-join [char[]](0x96F6, 0x672F, 0x8BED)),
    (-join [char[]](0x9884, 0x786E, 0x8BA4))
)
$gitCmd = Get-Command git -ErrorAction SilentlyContinue
if (-not $gitCmd) {
    Check-Skip '全仓检索 5 个旧口径词（除 changelog/）' '无 git（降级跳过，不崩溃）'
} else {
    $trackedFiles = @(& git -C $repoRoot ls-files)
    $untracked = @(& git -C $repoRoot ls-files --others --exclude-standard -- skills)
    $scanFiles = @($trackedFiles) + @($untracked) | Sort-Object -Unique
    $banHits = @()
    foreach ($f in $scanFiles) {
        if (-not $f) { continue }
        if ($f -like 'changelog/*') { continue }
        $full = Join-Path $repoRoot $f
        if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }
        $txt = [System.IO.File]::ReadAllText($full, [System.Text.UTF8Encoding]::new($false))
        foreach ($t in $banTerms) { if ($txt.Contains($t)) { $banHits += ($f + ' :: ' + $t) } }
    }
    if ($banHits.Count -gt 0) { $banHits | ForEach-Object { Write-Output "  [ban-hit] $_" } }
    Check-True ($banHits.Count -eq 0) '全仓检索 5 个旧口径词（除 changelog/）命中 = 0'
}

Write-Output ("[rework17] {0} passed / {1} failed / {2} skipped" -f $script:pass, $script:fail, $script:skip)
if ($script:fail -gt 0) { exit 1 }
exit 0
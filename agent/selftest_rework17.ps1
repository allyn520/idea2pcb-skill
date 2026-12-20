# Idea2PCB 17 号返工 + 20 号整改自检（离线结构自检：不调用模型、不需要密钥、不联网）
# 对照：17-给员工的返工指令-我们造了什么垃圾.md（2026-12-18）R-0 / R-1 与「四、核心机制」「五、要砍掉的东西」「七、老板拍板」
#      20-员工整改清单-总监与监理合并版-2026-12-19.md 的 D-1~D-4 / E-1~E-3
# 说明：本脚本只做"文件里的口径对不对"的结构检查，不能替代真模型重跑实测和真小白 Z1~Z5 验收。
# 用法（仓库根目录）：pwsh -NoProfile -File agent/selftest_rework17.ps1
# 退出码 0 = 全过；非 0 = 有失败。

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$script:pass = 0
$script:fail = 0
function Check-True {
    param([bool]$Cond, [string]$Name)
    if ($Cond) { $script:pass++; Write-Output "[ok]   $Name" }
    else { $script:fail++; Write-Output "[FAIL] $Name" }
}
function Read-Text([string]$rel) {
    $full = Join-Path $repoRoot $rel
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { return '' }
    return [System.IO.File]::ReadAllText($full, [System.Text.UTF8Encoding]::new($false))
}

# ---------- R-0：agent/prompts/requirement_gate.md（多轮追问 + 边问边教）----------
$gatePath = 'agent/prompts/requirement_gate.md'
$gate = Read-Text $gatePath
Check-True (Test-Path -LiteralPath (Join-Path $repoRoot $gatePath)) 'R-0 文件存在：agent/prompts/requirement_gate.md'
Check-True ($gate.Length -gt 1500) "R-0 文件非空且为完整提示词（chars=$($gate.Length)）"
Check-True ($gate.Contains('v2') -and $gate.Contains('多轮追问') -and $gate.Contains('边问边教')) 'R-0 已标为 v2「多轮追问 + 边问边教」'
Check-True ($gate.Contains('动作 1') -and $gate.Contains('用场景提问') -and $gate.Contains('不用表格选项')) 'R-0 动作1：用场景提问、不用表格选项'
Check-True ($gate.Contains('一轮一问') -and $gate.Contains('只问 1 个问题')) 'R-0 一轮一问（每轮只问 1 个问题）'
Check-True ($gate.Contains('从**他刚才的回答**里长出来') -or $gate.Contains('从回答里长出新问题')) 'R-0 从回答里长出新问题'
Check-True ($gate.Contains('为什么问这个')) 'R-0 动作2：每个追问跟「为什么问这个」'
Check-True ($gate.Contains('动作 3') -and $gate.Contains('没想到的约束')) 'R-0 动作3：帮用户发现他没想到的约束'
Check-True ($gate.Contains('动作 4') -and $gate.Contains('确认页')) 'R-0 动作4：对话结束后输出确认页'
Check-True ($gate.Contains('我理解的对吗？') -and $gate.Contains('- 一样 →') -and $gate.Contains('- 不一样 →')) 'R-0 确认页两条路（一样→ / 不一样→）原样保留'
Check-True ($gate.Contains('预付') -eq $false) 'R-0 不出现旧版「预付…」开头的作废口径'
Check-True ($gate.Contains('预估，能改')) 'R-0 价格标「预估，能改」'
Check-True ($gate.Contains('能追溯到用户说过的话')) 'R-0 确认页每条能追溯到用户说过的话'
Check-True ($gate.Contains('不出现 C 编号') -and $gate.Contains('封装代号') -and $gate.Contains('换料费') -and $gate.Contains('JSON')) 'R-0 禁止向用户甩 C 编号 / 封装代号 / 换料费 / JSON'
Check-True ($gate.Contains('用自己的话复述 + 说出取舍理由')) 'R-0 用户说「一样」后要复述确认（E-1 加强：复述 + 说取舍理由）'
Check-True ($gate.Contains('要不要我帮你把它做成能下单的板子') -and $gate.Contains('你说继续我才做')) 'R-0 结尾问「要不要做成板子」+「你说继续我才做」'
Check-True (-not $gate.Contains('只输出一个 JSON 对象')) 'R-0 已删除旧规则「只输出一个 JSON 对象」'
Check-True (-not $gate.Contains('一次最多问 3 个问题')) 'R-0 已删除旧规则「一次最多问 3 个问题」'
Check-True (-not $gate.Contains('身份判别')) 'R-0 已删除「身份判别」（不让用户回复数字选身份）'
Check-True ($gate.Contains('confirm_page_template.md')) 'R-0 指向配套确认页模板 confirm_page_template.md'

# ---------- R-1：agent/prompts/confirm_page_template.md ----------
$tplPath = 'agent/prompts/confirm_page_template.md'
$tpl = Read-Text $tplPath
Check-True (Test-Path -LiteralPath (Join-Path $repoRoot $tplPath)) 'R-1 文件存在：agent/prompts/confirm_page_template.md'
Check-True ($tpl.Contains('| 它负责什么 | 用什么 | 大概多少钱 |')) 'R-1 表格三列：它负责什么 | 用什么 | 大概多少钱'
Check-True ($tpl.Contains('我听明白了，你想做的是：')) 'R-1 第一句：我听明白了，你想做的是：'
Check-True ($tpl.Contains('你要的功能是：')) 'R-1 含「你要的功能是：」'
Check-True ($tpl.Contains('合计大概 ¥XX')) 'R-1 含「合计大概 ¥XX」'
Check-True ($tpl.Contains('我理解的对吗？')) 'R-1 含「我理解的对吗？」'
Check-True ($tpl.Contains('- 一样 →') -and $tpl.Contains('- 不一样 →')) 'R-1 两条路：一样 → / 不一样 →'
Check-True ($tpl.Contains('预估，能改')) 'R-1 价格标「预估，能改」'
Check-True ($tpl.Contains('多轮询问之后')) 'R-1 写明时机：多轮询问之后（不是一上来就发）'
Check-True ($tpl.Contains('追溯到用户说过的话')) 'R-1 写明来处：能追溯到用户说过的话'
Check-True ($tpl.Contains('不写 C 编号') -and $tpl.Contains('0603') -and $tpl.Contains('换料费')) 'R-1 禁止写 C 编号 / 0603 封装代号 / 换料费'
Check-True ($tpl.Contains('能改') -and $tpl.Contains('重发')) 'R-1 用户说不一样 → 改完重发（能核对、能改）'

# ---------- SKILL 主线：skills/idea2pcb-3gates/SKILL.md ----------
$skill = Read-Text 'skills/idea2pcb-3gates/SKILL.md'
Check-True ($skill.Contains('对话式需求探索')) 'SKILL 主线改为「对话式需求探索」'
Check-True ($skill.Contains('可选后续')) 'SKILL 把旧的三段流程降级为「可选后续」'
Check-True ($skill.Contains('version: 0.3.0')) 'SKILL 版本升到 0.3.0（20 号整改：对话式需求探索 v2.1 + 专业支线 + 可选后续）'
Check-True ($skill.Contains('一轮一问')) 'SKILL 写明一轮一问'
Check-True ($skill.Contains('requirement_gate.md') -and $skill.Contains('confirm_page_template.md')) 'SKILL 指向新提示词与确认页模板'
Check-True (-not $skill.Contains('闸门一 · 需求闸')) 'SKILL 不再以「闸门一 · 需求闸」为天字第一号主线'
Check-True ($skill.Contains('认知校准') -and $skill.Contains('三种确认') -and $skill.Contains('决策记录')) 'SKILL 写入认知校准 / 三种确认 / 决策记录（20 号 E-1~E-3）'
Check-True ($skill.Contains('用人话解释术语')) 'SKILL 改为「用人话解释术语，教会不是屏蔽」'
Check-True ($skill.Contains('不向用户甩 JSON / C 编号 / 换料费')) 'SKILL 写明 JSON / C 编号 / 换料费只进后台数据层'
Check-True ($skill.Contains('不要让用户回复数字选身份')) 'SKILL 砍掉「身份判别回复数字」'

# ---------- 20 号 · D-1：确认页未定项单列、不进合计 ----------
Check-True ($tpl.Contains('这几件还没定')) 'D-1 确认页模板含「这几件还没定」单列行'
Check-True ($tpl.Contains('不进合计') -and $tpl.Contains('只放「已确认」项')) 'D-1 确认页模板：表格只放已确认项，未定项不进合计'
Check-True ($tpl.Contains('电池盒（或插电线，你还没定）')) 'D-1 确认页模板把「未定项塞进表格」列为反例'
Check-True ($gate.Contains('这几件还没定') -and $gate.Contains('不进合计')) 'D-1 requirement_gate 硬要求：未定项单列、不进合计'
Check-True ($gate.Contains('没定的不许当确定项报价')) 'D-1 requirement_gate：没定的不许当确定项报价'
Check-True ($gate.Contains('合计只把表格里已确认的行加起来')) 'D-1 requirement_gate：合计只加已确认的行'

# ---------- 20 号 · D-2：已知事实清单（不丢早期约束） ----------
Check-True ($gate.Contains('已知事实清单')) 'D-2 requirement_gate 新增《已知事实清单》一节'
Check-True ($gate.Contains('放哪儿') -and $gate.Contains('淋不淋雨') -and $gate.Contains('怎么供电') -and $gate.Contains('怎么查看') -and $gate.Contains('预算') -and $gate.Contains('其他')) 'D-2 事实清单栏位齐：放哪儿/淋不淋雨/怎么供电/怎么查看/预算/其他'
Check-True ($gate.Contains('先纠正再继续')) 'D-2 发现新话与早前矛盾，先纠正再继续'
Check-True ($gate.Contains('用户说过的不能再问第二遍') -and $gate.Contains('你前面还没说')) 'D-2 用户说过的不能再问第二遍，不许说「你前面还没说 X」'
Check-True ($gate.Contains('出确认页之前，拿清单逐项对一遍')) 'D-2 出确认页前先自检一遍清单'
Check-True ($gate.Contains('（我记下的：')) 'D-2 每轮末尾一行「我记下的」清单（可追溯）'

# ---------- 20 号 · D-3：动作 0 先复述再问第一个问题 ----------
Check-True ($gate.Contains('动作 0') -and $gate.Contains('先复述')) 'D-3 requirement_gate 新增「动作 0：先复述」'
Check-True ($gate.Contains('我理解你想做的是') -and $gate.Contains('我哪里理解错了')) 'D-3 复述句式：我理解你想做的是 X，对吗？我哪里理解错了？'
Check-True ($gate.Contains('下一轮才进入动作 1')) 'D-3 用户确认后才问第一个场景问题（下一轮才进入动作 1）'
Check-True ($gate.Contains('第一轮只做这一件事')) 'D-3 第一轮只做复述确认，不抛问题、不列清单'

# ---------- 20 号 · D-4：每个问题附一个带价格的推荐答案 ----------
Check-True ($gate.Contains('我的建议：<选哪个> —— 因为<省多少钱 / 少什么麻烦>。你也可以改。')) 'D-4 推荐答案句式：我的建议：<选哪个> —— 因为<省多少钱/少什么麻烦>。你也可以改。'
Check-True ($gate.Contains('推荐必须带价格或代价')) 'D-4 硬约束：推荐必须带价格或代价，不许只写「我建议 A」'
Check-True ([regex]::Matches($gate, '我的建议：').Count -ge 2) 'D-4 动作 2 至少 2 个「我的建议」示例'
Check-True ($gate.Contains('推荐不许跟用户已经说过的约束打架')) 'D-4 推荐不许跟用户已说过的约束冲突'

# ---------- 20 号 · E-1：三种确认分离 + 四个校准动作 + 术语解释新用途 ----------
Check-True ($gate.Contains('认知校准') -and $gate.Contains('① 理解确认') -and $gate.Contains('② 认知确认') -and $gate.Contains('③ 授权确认')) 'E-1 requirement_gate 三种确认分离：①理解确认 / ②认知确认 / ③授权确认'
Check-True ($gate.Contains('只回「嗯 / 对 / 可以 / 一样」不算过')) 'E-1 认知确认硬规则：只回嗯/对/可以/一样不算过，必须复述 + 说理由'
Check-True ($gate.Contains('代价显性化') -and $gate.Contains('反事实提问') -and $gate.Contains('最坏情况三问') -and $gate.Contains('自述检验')) 'E-1 四个校准动作齐全：代价显性化 / 反事实提问 / 最坏情况三问 / 自述检验'
Check-True ($gate.Contains('所以这笔钱 / 这个风险，你接受吗？')) 'E-1 术语解释完必须接「所以这笔钱 / 这个风险，你接受吗？」'
Check-True ($tpl.Contains('三种确认') -and $tpl.Contains('① 理解确认') -and $tpl.Contains('② 认知确认') -and $tpl.Contains('③ 授权确认')) 'E-1 确认页模板写明三种确认分开走'
Check-True ($tpl.Contains('只做第 ① 层「理解确认」')) 'E-1 确认页模板写明只做第 ① 层理解确认'

# ---------- 20 号 · E-2：决策记录 Decision Log ----------
$dlogPath = 'agent/prompts/decision_log_template.md'
$dlog = Read-Text $dlogPath
Check-True (Test-Path -LiteralPath (Join-Path $repoRoot $dlogPath)) 'E-2 决策记录模板文件存在：agent/prompts/decision_log_template.md'
Check-True ($dlog.Contains('取舍') -and $dlog.Contains('选项') -and $dlog.Contains('用户选择') -and $dlog.Contains('用户理由') -and $dlog.Contains('风险确认')) 'E-2 模板五要素：取舍 / 选项与代价 / 用户选择 / 用户理由 / 风险确认'
Check-True ($dlog.Contains('用户原话') -and $dlog.Contains('一个字不改')) 'E-2 用户理由必须来自原话（一个字不改）'
Check-True ($dlog.Contains('logs/decision_log_')) 'E-2 落盘路径 logs/decision_log_<时间>.md'
Check-True ($gate.Contains('decision_log_template.md') -and $gate.Contains('3~5 行摘要')) 'E-2 requirement_gate 指向决策记录模板 + 确认页下方 3~5 行摘要'
Check-True ($tpl.Contains('这次聊下来的取舍') -and $tpl.Contains('取舍摘要')) 'E-2 确认页模板含取舍摘要（3~5 行）'

# ---------- 20 号 · E-3：可跳过但留痕 ----------
Check-True ($gate.Contains('校准状态：用户跳过')) 'E-3 用户说别问了 → 记录 校准状态：用户跳过'
Check-True ($gate.Contains('连续 3 次') -and $gate.Contains('不再主动做校准')) 'E-3 连续 3 次跳过后本次会话不再主动校准'
Check-True ($gate.Contains('别问了，直接给方案')) 'E-3 明确列出跳过话术（别问了，直接给方案）'
Check-True ($tpl.Contains('校准状态：用户跳过')) 'E-3 确认页模板同样写明 校准状态：用户跳过'

# ---------- 20 号 · P-1：专业支线（audience_route + pro_landing_gate） ----------
$routePath = 'agent/prompts/audience_route.md'
$proPath = 'agent/prompts/pro_landing_gate.md'
$route = Read-Text $routePath
$pro = Read-Text $proPath
Check-True (Test-Path -LiteralPath (Join-Path $repoRoot $routePath)) 'P-1 入口分流问句文件存在：agent/prompts/audience_route.md'
Check-True ($route.Contains('你是想让我陪你把想法捋清楚，还是你心里已经有方案、想让我帮你落地？')) 'P-1 audience_route 含指定分流问句（原句）'
Check-True ($route.Contains('你是小白还是专业') -and $route.Contains('不许列选项让用户回数字')) 'P-1 audience_route：不问「你是小白还是专业」、不让回数字 / 字母'
Check-True ($route.Contains('requirement_gate.md') -and $route.Contains('pro_landing_gate.md')) 'P-1 audience_route 两条路各指向对应提示词'
Check-True (Test-Path -LiteralPath (Join-Path $repoRoot $proPath)) 'P-1 专业支线提示词文件存在：agent/prompts/pro_landing_gate.md'
Check-True ($pro.Contains('关键电路思路') -and $pro.Contains('推荐器件及理由') -and $pro.Contains('替代方案与代价') -and $pro.Contains('风险点') -and $pro.Contains('成本估算')) 'P-1 专业输出结构五段齐全'
Check-True ($pro.Contains('就照他的') -and $pro.Contains('风险与代价标清') -and $pro.Contains('不推翻')) 'P-1 他指定型号 / 封装就照他的，只标风险，不推翻'
Check-True ($pro.Contains('不许装作比他懂')) 'P-1 不许装作比他懂'
Check-True ($pro.Contains('才进入选型 / 画板')) 'P-1 他要求画图才进选型 / 画板'
Check-True ($pro.Contains('DRC 全绿 ≠ 电路正确')) 'P-1 不把 DRC 全绿说成电路正确'
Check-True ($skill.Contains('你是想让我陪你把想法捋清楚') -and $skill.Contains('pro_landing_gate.md')) 'P-1 SKILL 含入口分流问句与专业支线指引'
$proLog = Read-Text 'logs/chat_layman_20261219_2304_pro_transcript.md'
Check-True ($proLog.Length -gt 0 -and $proLog.Contains('## 1. 关键电路思路') -and $proLog.Contains('## 4. 风险点')) 'P-1 专业输入（24V转5V/3A/CAN/40×30mm）实录已落盘且有取舍与风险'
Check-True (-not $proLog.Contains('我的建议：') -and -not $proLog.Contains('这几件还没定') -and -not $proLog.Contains('大白话')) 'P-1 实录不出现小白话术（我的建议：/ 这几件还没定 / 大白话）'

# ---------- 20 号 · R-4：可选后续模块降级 + 旧口径清零 ----------
$bomSrc = Read-Text 'agent/build_bom.ps1'
$reportSrc = Read-Text 'agent/build_factory_report.ps1'
$rvSrc = Read-Text 'verify/run_verify.ps1'
$rvPcbSrc = Read-Text 'verify/run_verify_pcb.ps1'
$rvJs = Read-Text 'verify/run_verify.js'
$rvPcbJs = Read-Text 'verify/run_verify_pcb.js'
$probeJs = Read-Text 'verify/pitfall_probe.js'
Check-True ($bomSrc.Contains('[switch]$UserSaidContinue') -and $bomSrc.Contains('exit 3') -and $bomSrc.Contains('可选后续模块')) 'R-4 build_bom.ps1 触发闸：只有 -UserSaidContinue（用户说继续）才触发'
Check-True ($reportSrc.Contains('[switch]$UserSaidContinue') -and $reportSrc.Contains('exit 3') -and $reportSrc.Contains('可选后续模块')) 'R-4 build_factory_report.ps1 触发闸：只有 -UserSaidContinue（用户说继续）才触发'
Check-True ($rvPcbSrc.Contains('[switch]$UserSaidContinue') -and $rvPcbSrc.Contains('exit 3') -and $rvPcbSrc.Contains('__IDEA2PCB_USER_SAID_CONTINUE__')) 'R-4 verify/run_verify_pcb.ps1 触发闸 + 给 JS 注入「用户已说继续」标记'
Check-True ($rvSrc.Contains('[switch]$UserSaidContinue') -and $rvSrc.Contains('exit 3') -and $rvSrc.Contains('__IDEA2PCB_USER_SAID_CONTINUE__')) 'R-4 verify/run_verify.ps1（新增包装入口）触发闸 + 注入标记'
$jsGuard = "__IDEA2PCB_USER_SAID_CONTINUE__ === 'undefined'"
Check-True ($rvJs.Contains($jsGuard) -and $rvPcbJs.Contains($jsGuard) -and $probeJs.Contains($jsGuard)) 'R-4 verify/*.js 三个脚本都带「用户说继续」守卫（直接 invoke 会报错退出）'
& pwsh -NoProfile -File (Join-Path $repoRoot 'agent/build_bom.ps1') *> $null
Check-True ($LASTEXITCODE -eq 3) 'R-4 不带 -UserSaidContinue 跑 build_bom.ps1 → 退出码 3（跳过）'
& pwsh -NoProfile -File (Join-Path $repoRoot 'agent/build_factory_report.ps1') *> $null
Check-True ($LASTEXITCODE -eq 3) 'R-4 不带 -UserSaidContinue 跑 build_factory_report.ps1 → 退出码 3（跳过）'
& pwsh -NoProfile -File (Join-Path $repoRoot 'verify/run_verify.ps1') *> $null
Check-True ($LASTEXITCODE -eq 3) 'R-4 不带 -UserSaidContinue 跑 verify/run_verify.ps1 → 退出码 3（跳过，不启动 lceda-pro）'
& pwsh -NoProfile -File (Join-Path $repoRoot 'verify/run_verify_pcb.ps1') *> $null
Check-True ($LASTEXITCODE -eq 3) 'R-4 不带 -UserSaidContinue 跑 verify/run_verify_pcb.ps1 → 退出码 3（跳过，不启动 lceda-pro）'

$readme = Read-Text 'README.md'
Check-True ($readme.Contains('对话式需求探索') -and $readme.Contains('可选后续模块')) 'R-4 README 主叙事改为「对话式需求探索」，旧闸门章节改为「可选后续模块」'
Check-True ($readme.Contains('-UserSaidContinue') -and $readme.Contains('chat_layman.ps1')) 'R-4 README 主线命令是多轮 runner；可选后续命令都带 -UserSaidContinue'
$manual = Read-Text 'docs/作品说明书.md'
Check-True ($manual.Contains('认知校准') -and $manual.Contains('用人话解释术语') -and $manual.Contains('可选后续模块')) 'R-4 作品说明书按 19 号定义改写（认知校准 / 用人话解释术语 / 可选后续模块）'
$acc = Read-Text 'docs/acceptance.md'
Check-True ($acc.Contains('| Z1 |') -and $acc.Contains('| Z2 |') -and $acc.Contains('| Z3 |') -and $acc.Contains('| Z4 |') -and $acc.Contains('| Z5 |')) 'R-4 验收表旧 R1~R3 口径已按 Z1~Z5（真小白测试）更新'

# 全仓旧口径清零（除 changelog/ 历史记录）：三个词用字符码拼出来，避免本文件自己命中
$banTerms = @(
    (-join [char[]](0x4E09, 0x9053, 0x95F8, 0x95E8)),
    (-join [char[]](0x96F6, 0x672F, 0x8BED)),
    (-join [char[]](0x9884, 0x786E, 0x8BA4))
)
$trackedFiles = @(& git -C $repoRoot ls-files)
$banHits = @()
foreach ($f in $trackedFiles) {
    if ($f -like 'changelog/*') { continue }
    $full = Join-Path $repoRoot $f
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }
    $txt = [System.IO.File]::ReadAllText($full, [System.Text.UTF8Encoding]::new($false))
    foreach ($t in $banTerms) { if ($txt.Contains($t)) { $banHits += ($f + ' :: ' + $t) } }
}
if ($banHits.Count -gt 0) { $banHits | ForEach-Object { Write-Output "  [ban-hit] $_" } }
Check-True ($banHits.Count -eq 0) 'R-4 全仓检索 3 个旧口径词（除 changelog/）命中 = 0'

Write-Output ("[rework17] {0} passed / {1} failed" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
exit 0
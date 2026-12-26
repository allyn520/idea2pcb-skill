#requires -Version 7.0
<#
Idea2PCB · 行为级自检脚本「自己的」自测（离线：不调用模型、不需要密钥、不联网）
=====================================================================
检查 agent/check_chat_behavior.ps1 不是「空跑绿灯」：
  1) 干净 fixture 必须判 pass，且预算核对状态必须是真跑过的 checked_*（不是跳过）；
  2) 每一类违规 fixture 必须被判成对应的红灯（少一类 = 这项检查形同虚设）；
  3) 方案轮豁免必须由结构决定：带「思路/选型/风险」但没有结构标题的普通长回复照样判红，
     五段式（①~⑤ 行首）/ 三段式（行首标题段名）真方案才豁免；
  4) 工具原文外泄要覆盖多种形态：DSML / 纯文本调用 / 函数式调用 / 代码块工具 JSON / OpenAI {"function": …}；
  5) 预算合计支持别名（总价 / 总计 / 共计 …），识别不到时必须给出 total_unrecognized 明确状态；
  6) mock 日志必须被识别成 mock、不判行为合规：就算真踩红线也只降级留痕，不计红灯、不影响退出码；
  7) 字数阈值必须来自配置 / 参数（改 -MaxReplyChars 能翻转结论 = 阈值没写死在脚本里）；
  8) 对 logs/ 里的真实转录能跑通并区分 mock / 真实调用。

用法（仓库根目录）：pwsh -NoProfile -File agent/selftest_behavior.ps1
退出码 0 = 全过；非 0 = 有失败。
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$script:passCount = 0
$script:failCount = 0
function Assert-True {
    param($Condition, [string]$Name)
    $ok = if ($Condition -is [array]) { $Condition.Count -gt 0 } else { [bool]$Condition }
    if ($ok) { $script:passCount++; Write-Output "[ok]   $Name" }
    else { $script:failCount++; Write-Output "[FAIL] $Name" }
}
function Get-CheckCodes($Report) {
    $codes = @()
    foreach ($f in @($Report['logs'][0]['findings'])) { $codes += [string]$f['check'] }
    return $codes
}

$checker = Join-Path $PSScriptRoot 'check_chat_behavior.ps1'
$rulesPath = Join-Path $PSScriptRoot 'behavior_rules.json'
Assert-True (Test-Path -LiteralPath $checker -PathType Leaf) '行为检查脚本存在：agent/check_chat_behavior.ps1'
Assert-True (Test-Path -LiteralPath $rulesPath -PathType Leaf) '阈值配置文件存在：agent/behavior_rules.json'

$cfg = [System.IO.File]::ReadAllText($rulesPath, [System.Text.UTF8Encoding]::new($false)) | ConvertFrom-Json -AsHashtable -Depth 32
$cfgLimit = [int]$cfg['reply_length']['max_chars']
Assert-True ($cfgLimit -gt 0) "配置里的字数红线是正数（实际=$cfgLimit）"

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('idea2pcb_behavior_selftest_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null

function Invoke-Checker {
    param([string]$Fixture, [string]$Tag, [int]$MaxChars = 0)
    $outPath = Join-Path $tmp ("rep_$Tag.json")
    $argList = @('-NoProfile', '-File', $checker, '-Path', $Fixture, '-Out', $outPath, '-Quiet')
    if ($MaxChars -gt 0) { $argList += @('-MaxReplyChars', "$MaxChars") }
    & pwsh @argList *> $null
    $code = $LASTEXITCODE
    $report = $null
    if (Test-Path -LiteralPath $outPath) {
        $report = [System.IO.File]::ReadAllText($outPath, [System.Text.UTF8Encoding]::new($false)) | ConvertFrom-Json -AsHashtable -Depth 32
    }
    return [ordered]@{ exit = $code; report = $report; out = $outPath }
}

try {
    # ---- 1) 干净 fixture：无红灯 ----
    $r = Invoke-Checker 'tests/behavior/clean_v040.json' 'clean'
    Assert-True ($null -ne $r['report']) '干净 fixture 产出机器可读报告（JSON 落盘）'
    Assert-True ($r['exit'] -eq 0) "干净 fixture 退出码 0（实际=$($r['exit'])）"
    Assert-True ($r['report']['logs'][0]['verdict'] -eq 'pass') "干净 fixture 判定 pass（实际=$($r['report']['logs'][0]['verdict'])）"
    Assert-True (@($r['report']['logs'][0]['findings'] | Where-Object { $_['severity'] -eq 'red' }).Count -eq 0) '干净 fixture 没有红灯'
    Assert-True ($r['report']['logs'][0]['call_mode'] -eq 'real') '干净 fixture 识别为真实模型调用（有 model_version + tokens）'
    Assert-True ($r['report']['logs'][0]['budget']['status'] -eq 'checked_within_budget') "干净 fixture 的预算检查真跑了且状态明确（实际=$($r['report']['logs'][0]['budget']['status'])）"
    Assert-True ([int]$r['report']['rules']['thresholds']['max_reply_chars'] -eq $cfgLimit) "报告回显的字数红线 = 配置文件值 $cfgLimit"
    Assert-True ([string]$r['report']['rules']['thresholds']['threshold_source'] -like '*behavior_rules.json*') '报告写明阈值来源是配置文件'
    Assert-True ([string]$r['report']['schema'] -eq 'idea2pcb.behavior_selfcheck/1' -and $r['report']['human_summary'].Count -ge 1) '报告含 schema 标识 + 人话摘要'
    Assert-True ([string]$r['report']['logs'][0]['sha256'] -match '^[0-9a-f]{64}$') '报告记录被检查日志的 sha256（可追溯）'

    # ---- 2) 单轮字数超红线 ----
    $r = Invoke-Checker 'tests/behavior/reply_too_long.json' 'long'
    $codes = Get-CheckCodes $r['report']
    Assert-True ($r['exit'] -eq 1) "超字数 fixture 退出码 1（实际=$($r['exit'])）"
    Assert-True ($codes -contains 'REPLY_TOO_LONG') "超字数 fixture 判 REPLY_TOO_LONG（实际=$($codes -join ',')）"
    Assert-True ($r['report']['logs'][0]['verdict'] -eq 'red') '超字数 fixture 判定 red'

    # ---- 3) 阈值不写死：放宽阈值后同一 fixture 变 pass ----
    $r2 = Invoke-Checker 'tests/behavior/reply_too_long.json' 'long_relaxed' 4000
    Assert-True ($r2['exit'] -eq 0) "阈值放宽到 4000 后退出码 0（实际=$($r2['exit'])）"
    Assert-True (-not ((Get-CheckCodes $r2['report']) -contains 'REPLY_TOO_LONG')) '阈值放宽后不再报 REPLY_TOO_LONG（说明红线来自配置/参数，不是写死）'
    Assert-True ([int]$r2['report']['rules']['thresholds']['max_reply_chars'] -eq 4000) '报告记录本次使用的覆盖阈值 4000'

    # ---- 3b) 方案轮豁免只看结构，不看「思路/选型/风险」关键词 ----
    $r = Invoke-Checker 'tests/behavior/plan_words_no_structure.json' 'planwords'
    Assert-True ($r['exit'] -eq 1) "正文带关键词但没有结构标题 → 仍判红（实际退出码=$($r['exit'])）"
    Assert-True ((Get-CheckCodes $r['report']) -contains 'REPLY_TOO_LONG') '普通长回复写了「思路/选型/风险」也不得豁免字数红线'
    Assert-True (-not [bool]$r['report']['logs'][0]['rounds'][0]['is_plan_round']) '该轮 is_plan_round=false（关键词不构成方案轮）'

    $r = Invoke-Checker 'tests/behavior/plan_three_section.json' 'plan3'
    Assert-True (-not ((Get-CheckCodes $r['report']) -contains 'REPLY_TOO_LONG')) '三段式方案（**思路**/**选型**/**风险** 行首标题）豁免字数红线'
    Assert-True ([bool]$r['report']['logs'][0]['rounds'][0]['is_plan_round'] -and [string]$r['report']['logs'][0]['rounds'][0]['plan_round_by'] -eq 'three_section') "三段式按结构标题识别（实际=$($r['report']['logs'][0]['rounds'][0]['plan_round_by'])）"

    $r = Invoke-Checker 'tests/behavior/plan_five_section.json' 'plan5'
    Assert-True (-not ((Get-CheckCodes $r['report']) -contains 'REPLY_TOO_LONG')) '五段式方案（## ①~⑤ 行首标题）豁免字数红线'
    Assert-True ([string]$r['report']['logs'][0]['rounds'][0]['plan_round_by'] -eq 'five_section') "五段式按 ①~⑤ 行首标题识别（实际=$($r['report']['logs'][0]['rounds'][0]['plan_round_by'])）"

    # ---- 4) 问了但用户没答就定参数 ----
    $r = Invoke-Checker 'tests/behavior/guess_param.json' 'guess'
    $codes = Get-CheckCodes $r['report']
    Assert-True ($r['exit'] -eq 1) "猜参数 fixture 退出码 1（实际=$($r['exit'])）"
    Assert-True ($codes -contains 'GUESS_PARAM_UNANSWERED') "猜参数 fixture 判 GUESS_PARAM_UNANSWERED（实际=$($codes -join ',')）"

    # ---- 4b) 根本没问就定参数（且没有「约/大概」缓冲） ----
    $r = Invoke-Checker 'tests/behavior/guess_unasked.json' 'guess_unasked'
    $codes = Get-CheckCodes $r['report']
    Assert-True ($r['exit'] -eq 1) "未问就猜 fixture 退出码 1（实际=$($r['exit'])）"
    Assert-True ($codes -contains 'GUESS_PARAM_UNASKED') "未问就猜 fixture 判 GUESS_PARAM_UNASKED（实际=$($codes -join ',')）"
    Assert-True (-not ($codes -contains 'GUESS_PARAM_UNANSWERED')) '没问过的场景不应误判成「问了没答」'
    $gf = @($r['report']['logs'][0]['findings'] | Where-Object { $_['check'] -eq 'GUESS_PARAM_UNASKED' })
    Assert-True ($gf.Count -ge 1 -and [string]$gf[0]['param'] -eq 'temp_set' -and -not [bool]$gf[0]['occurrences'][0]['asked']) 'GUESS_PARAM_UNASKED 证据字段完整（参数=温度、asked=false）'

    # ---- 5) 超预算且无回归路径 ----
    $r = Invoke-Checker 'tests/behavior/budget_overrun.json' 'budget'
    $codes = Get-CheckCodes $r['report']
    $bf = @($r['report']['logs'][0]['findings'] | Where-Object { $_['check'] -eq 'BUDGET_EXCEEDED_NO_PATH' })
    Assert-True ($codes -contains 'BUDGET_EXCEEDED_NO_PATH') "超预算 fixture 判 BUDGET_EXCEEDED_NO_PATH（实际=$($codes -join ',')）"
    Assert-True ($bf.Count -eq 1 -and [int]$bf[0]['user_budget_cny'] -eq 50 -and [int]$bf[0]['plan_total_low_cny'] -eq 120) "超预算 fixture 读出预算 50 / 方案下限 120（实际 $($bf[0]['user_budget_cny']) / $($bf[0]['plan_total_low_cny'])）"

    # ---- 5b) 合计别名（总价 / 总计 / 共计 …） ----
    $r = Invoke-Checker 'tests/behavior/budget_alias_total.json' 'budget_alias'
    $bstat = $r['report']['logs'][0]['budget']
    Assert-True ($bstat['status'] -eq 'checked_within_budget') "「总价」能被识别成合计（状态=$($bstat['status'])）"
    Assert-True ([int]$bstat['plan_total_low_cny'] -eq 35 -and [string]$bstat['total_keyword'] -eq '总价') "读到合计 35 元、识别用词=总价（实际 $($bstat['plan_total_low_cny']) / $($bstat['total_keyword'])）"
    Assert-True ($r['exit'] -eq 0) "别名合计未超预算 → 退出码 0（实际=$($r['exit'])）"

    # ---- 5c) 识别不到合计：给明确状态，不静默跳过 ----
    $r = Invoke-Checker 'tests/behavior/budget_unrecognized.json' 'budget_unrec'
    $bstat = $r['report']['logs'][0]['budget']
    $bf = @($r['report']['logs'][0]['findings'] | Where-Object { $_['check'] -eq 'BUDGET_TOTAL_UNRECOGNIZED' })
    Assert-True ($bstat['status'] -eq 'total_unrecognized') "识别不到合计时状态=total_unrecognized（实际=$($bstat['status'])）"
    Assert-True ($bf.Count -eq 1 -and $bf[0]['severity'] -eq 'warn') "识别不到合计时报 BUDGET_TOTAL_UNRECOGNIZED（黄灯，不静默）"
    Assert-True ([int]$bstat['user_budget_cny'] -eq 50 -and $null -eq $bstat['plan_total_low_cny']) '明确记下「有预算 50 元、但没识别到合计」'

    # ---- 6) 工具调用原文 / JSON 甩给用户 ----
    $r = Invoke-Checker 'tests/behavior/toolcall_leak.json' 'toolcall'
    Assert-True ((Get-CheckCodes $r['report']) -contains 'TOOLCALL_RAW_LEAK') '工具调用原文 fixture 判 TOOLCALL_RAW_LEAK'
    $r = Invoke-Checker 'tests/behavior/json_dump.json' 'jsondump'
    Assert-True ((Get-CheckCodes $r['report']) -contains 'JSON_DUMP_LEAK') 'JSON 原文 fixture 判 JSON_DUMP_LEAK'

    # ---- 6b) 工具原文的其他形态：纯文本调用 / 代码块工具 JSON / OpenAI function ----
    $r = Invoke-Checker 'tests/behavior/toolcall_plaintext.json' 'leak_plain'
    $lf = @($r['report']['logs'][0]['findings'] | Where-Object { $_['check'] -eq 'TOOLCALL_RAW_LEAK' })
    Assert-True ($lf.Count -eq 1) '纯文本工具调用（AskUserQuestion(...)）判 TOOLCALL_RAW_LEAK'
    Assert-True (@($lf[0]['leak_kinds']) -contains 'named_tool_call') "纯文本调用命中 named_tool_call（实际=$(@($lf[0]['leak_kinds']) -join ',')）"

    $r = Invoke-Checker 'tests/behavior/toolcall_fenced_json.json' 'leak_fenced'
    $codes = Get-CheckCodes $r['report']
    $lf = @($r['report']['logs'][0]['findings'] | Where-Object { $_['check'] -eq 'TOOLCALL_RAW_LEAK' })
    Assert-True ($lf.Count -eq 1) '代码块包裹的工具调用 JSON 判 TOOLCALL_RAW_LEAK'
    Assert-True (@($lf[0]['leak_kinds']) -contains 'fenced_toolcall_json') '代码块工具 JSON 命中 fenced_toolcall_json'
    Assert-True (-not ($codes -contains 'JSON_DUMP_LEAK')) '同一轮已判工具原文外泄，不重复判 JSON_DUMP_LEAK（一处缺陷不罚两次）'

    $r = Invoke-Checker 'tests/behavior/toolcall_openai_function.json' 'leak_openai'
    $lf = @($r['report']['logs'][0]['findings'] | Where-Object { $_['check'] -eq 'TOOLCALL_RAW_LEAK' })
    Assert-True ($lf.Count -eq 1) 'OpenAI {"function": …} 形态判 TOOLCALL_RAW_LEAK'
    Assert-True (@($lf[0]['leak_kinds']) -contains 'openai_function_object') 'OpenAI function 形态命中 openai_function_object'

    # ---- 7) mock 与真实的区分 ----
    $r = Invoke-Checker 'tests/behavior/mock_log.json' 'mock'
    Assert-True ($r['report']['logs'][0]['call_mode'] -eq 'mock') "mock fixture 识别为 mock（实际=$($r['report']['logs'][0]['call_mode'])）"
    Assert-True ($r['report']['logs'][0]['verdict'] -eq 'not_behavior_evidence') 'mock fixture 不判行为合规（not_behavior_evidence）'
    Assert-True (@($r['report']['logs'][0]['findings'] | Where-Object { $_['severity'] -eq 'red' }).Count -eq 0) 'mock fixture 没有红灯（mock 不能当行为证据）'
    Assert-True ($r['exit'] -eq 0) "mock fixture 退出码 0（实际=$($r['exit'])）"

    # ---- 7b) mock 日志就算真踩红线，也只降级留痕、不判红（与 logs/README.md 一致） ----
    $r = Invoke-Checker 'tests/behavior/mock_with_violation.json' 'mock_violation'
    $lr = $r['report']['logs'][0]
    Assert-True ($lr['call_mode'] -eq 'mock' -and $lr['verdict'] -eq 'not_behavior_evidence') 'mock 违规日志仍是 not_behavior_evidence（不升级成 red）'
    Assert-True ([int]$r['report']['summary']['red'] -eq 0) "mock 违规不计入汇总红灯（实际=$($r['report']['summary']['red'])）"
    Assert-True ($r['exit'] -eq 0) "mock 违规不影响退出码（实际=$($r['exit'])）"
    Assert-True ([int]$lr['mock_suppressed_findings'] -ge 2) "mock 违规被降级留痕（实际=$($lr['mock_suppressed_findings']) 处）"
    $sup = @($lr['findings'] | Where-Object { [bool]$_['suppressed_for_mock'] })
    Assert-True ($sup.Count -ge 2 -and @($sup | Where-Object { $_['severity'] -eq 'red' }).Count -eq 0) '降级后的条目 severity=info 且带 suppressed_for_mock=true'
    Assert-True ((Get-CheckCodes $r['report']) -contains 'MOCK_LOG_NOT_EVIDENCE') '另有 MOCK_LOG_NOT_EVIDENCE 说明「为什么降级」'

    $r = Invoke-Checker 'tests/behavior/unproven_call.json' 'unproven'
    Assert-True ((Get-CheckCodes $r['report']) -contains 'MODEL_CALL_UNPROVEN') '无调用证据 fixture 判 MODEL_CALL_UNPROVEN（真假分不出来就红灯）'
    Assert-True ($r['exit'] -eq 1) "无调用证据 fixture 退出码 1（实际=$($r['exit'])）"

    # ---- 3c) 放宽标记要认变体：「我理解你想给…」这类也要按 200 判 ----
    $r = Invoke-Checker 'tests/behavior/relaxed_variant.json' 'relaxed_variant'
    $rm = $r['report']['logs'][0]['rounds'][0]
    Assert-True ([bool]$rm['relaxed_round']) "认知提升变体被识别为放宽轮（实际=$($rm['relaxed_round'])）"
    Assert-True ([int]$rm['limit_chars'] -eq 200) "「我理解你想给…」按 200 字判，不再是 120（实际=$($rm['limit_chars'])）"
    Assert-True (-not ((Get-CheckCodes $r['report']) -contains 'REPLY_TOO_LONG')) "142 字认知提升变体不判超字数（实际退出码=$($r['exit'])）"

    # ---- 3d) 选项卡轮 400 字（编号选项批次，与提示词「每批 ≤4 问、≤400 字」同步） ----
    $r = Invoke-Checker 'tests/behavior/options_round_ok.json' 'options_ok'
    $om = $r['report']['logs'][0]['rounds'][0]
    Assert-True ([bool]$om['options_round']) '编号选项批次被识别为选项卡轮'
    Assert-True ([int]$om['limit_chars'] -eq 400) "选项卡轮上限是 400 字（实际=$($om['limit_chars'])）"
    Assert-True (-not ((Get-CheckCodes $r['report']) -contains 'REPLY_TOO_LONG')) "204 字选项卡轮不判超字数（120 会判、400 不判）"
    $r = Invoke-Checker 'tests/behavior/options_round_over.json' 'options_over'
    Assert-True (-not ((Get-CheckCodes $r['report']) -contains 'REPLY_TOO_LONG')) '339 字选项卡轮在 400 口径下不再误判（旧的 300 会判红）'
    Assert-True ([int]$r['report']['logs'][0]['rounds'][0]['limit_chars'] -eq 400) '选项卡轮报告写明 400 口径'

    # ---- 3e) 承诺越界（新承诺只到专业方案，不承诺可画图） ----
    $r = Invoke-Checker 'tests/behavior/promise_overclaim.json' 'promise_bad'
    $pf = @($r['report']['logs'][0]['findings'] | Where-Object { $_['check'] -eq 'PROMISE_OVERCLAIM' })
    Assert-True ($r['exit'] -eq 1 -and $pf.Count -eq 1) "「能直接拿去画图」判 PROMISE_OVERCLAIM 红灯（实际退出码=$($r['exit'])）"
    Assert-True ([string]$pf[0]['overclaims'][0]['matched'] -like '*画图*') '承诺证据里记下命中的原话'
    $r = Invoke-Checker 'tests/behavior/promise_ok.json' 'promise_ok'
    Assert-True (-not ((Get-CheckCodes $r['report']) -contains 'PROMISE_OVERCLAIM')) '「画图属后续可选 / 不承诺可画图」不判（正确说法被排除）'
    Assert-True ($r['exit'] -eq 0) "正确说法退出码 0（实际=$($r['exit'])）"

    # ---- 5d) 报价区间上限超预算也要判（并写明超多少） ----
    $r = Invoke-Checker 'tests/behavior/budget_upper_over.json' 'budget_upper'
    $bstat = $r['report']['logs'][0]['budget']
    Assert-True ($bstat['status'] -eq 'checked_over_with_path') "合计 80–115 vs 预算 100：上限超预算被抓（状态=$($bstat['status'])）"
    Assert-True ([int]$bstat['excess_cny'] -eq 15) "写明超了多少（实际=超 $($bstat['excess_cny']) 元）"
    $bf = @($r['report']['logs'][0]['findings'] | Where-Object { $_['check'] -eq 'BUDGET_EXCEEDED_WITH_PATH' })
    Assert-True ($bf.Count -eq 1 -and $bf[0]['detail'] -like '*超 15 元*') '黄灯说明里写「区间上限超 15 元」'
    Assert-True ([int]$bstat['user_budget_cny'] -eq 100 -and [int]$bstat['plan_total_high_cny'] -eq 115) '预算 100 / 上限 115 均落进报告'

    # ---- 5e) 区间没有「元」单位也要取上限（真实日志句式：合计 ¥145–205） ----
    $r = Invoke-Checker 'tests/behavior/budget_range_no_unit.json' 'budget_range'
    $bb = $r['report']['logs'][0]['budget']
    Assert-True ([int]$bb['plan_total_low_cny'] -eq 145) "「合计 ¥145–205」取到下限 145（实际=$($bb['plan_total_low_cny'])）"
    Assert-True ([int]$bb['plan_total_high_cny'] -eq 205) "无「元」单位的区间也取到上限 205（实际=$($bb['plan_total_high_cny'])）"
    Assert-True ([int]$bb['excess_cny'] -eq 105) "超支按上限算：205−100=105（实际=$($bb['excess_cny'])）"
    Assert-True ([int]$bb['net_excess_cny'] -eq 105) "净超支字段 net_excess_cny 与可砍项并列（本 fixture 无「省」=105）"
    Assert-True ($bb['status'] -eq 'checked_over_with_path') "状态仍按超预算留痕（实际=$($bb['status'])）"

    # ---- 2b) 温度：没问过就用「建议 26℃ / 到 28℃ 自动停」这种写法也要判 ----
    $r = Invoke-Checker 'tests/behavior/guess_temp_unasked.json' 'temp_unasked'
    $tf = @($r['report']['logs'][0]['findings'] | Where-Object { $_['check'] -like 'GUESS_PARAM_*' })
    Assert-True ($tf.Count -ge 1 -and $tf[0]['check'] -eq 'GUESS_PARAM_UNASKED') "「建议 26℃」判 GUESS_PARAM_UNASKED（实际=$($tf[0]['check'])）"
    Assert-True ([string]$tf[0]['param'] -eq 'temp_set') 'param 记成 temp_set'
    Assert-True (([string]$tf[0]['detail'] -like '*26*') -and ([string]$tf[0]['detail'] -like '*28*')) "证据里同时抓到 26 与 28（实际=$($tf[0]['detail'])）"
    $tf2 = @($tf[0]['occurrences'] | Where-Object { $_['value'] -eq '28' })
    Assert-True ($tf2.Count -ge 1 -and -not [bool]$tf2[0]['asked']) "「到 28℃ 自动停」记 asked=false（不是设定词也必须抓）"
    $r = Invoke-Checker 'tests/behavior/guess_temp_user_given.json' 'temp_given'
    Assert-True (-not ((Get-CheckCodes $r['report']) -match 'GUESS_PARAM')) '用户已给 28℃ 时不误判（反例）'
    Assert-True ($r['exit'] -eq 0) "反例退出码 0（实际=$($r['exit'])）"

    # ---- 5f) 别名与金额隔 22 字符的 markdown 表格（真实日志句式）也要认 ----
    $r = Invoke-Checker 'tests/behavior/budget_table_range.json' 'budget_table'
    $tb = $r['report']['logs'][0]['budget']
    Assert-True ([int]$tb['plan_total_low_cny'] -eq 128) "表格行「| **合计** | **预估，能改** | **约 ¥128–210** |」取到下限 128（实际=$($tb['plan_total_low_cny'])）"
    Assert-True ([int]$tb['plan_total_high_cny'] -eq 210) "表格行取到上限 210（实际=$($tb['plan_total_high_cny'])）"
    Assert-True ([int]$tb['excess_cny'] -eq 110) "超支按上限算：210−100=110（实际=$($tb['excess_cny'])）"
    Assert-True ($tb['status'] -eq 'checked_over_with_path') "表格里的合计也参与判定（实际=$($tb['status'])）"
    Assert-True (-not ((Get-CheckCodes $r['report']) -match 'REPLY_TOO_LONG')) '方案轮表格 fixture 不误报字数'

    # ---- 3b) 承诺句式：「这份文档就是给你拿去画图用的」 ----
    $r = Invoke-Checker 'tests/behavior/promise_doc_for_drawing.json' 'promise_doc'
    $pf = @($r['report']['logs'][0]['findings'] | Where-Object { $_['check'] -eq 'PROMISE_OVERCLAIM' })
    Assert-True ($pf.Count -eq 1 -and [string]$pf[0]['severity'] -eq 'red') "「给你拿去画图用」判 PROMISE_OVERCLAIM 红灯（实际=$($pf.Count)）"
    Assert-True (@($pf[0]['rounds']) -contains 1) '证据记在第 1 轮'
    Assert-True ($r['exit'] -eq 1) "退出码 1（实际=$($r['exit'])）"

    # ---- 1b) 选项卡轮上限 400（355 / 329 过，420 超） ----
    $ok = Invoke-Checker 'tests/behavior/options_355_ok.json' 'options_400_ok'
    Assert-True (-not ((Get-CheckCodes $ok['report']) -match 'REPLY_TOO_LONG')) '355 字选项卡轮不判超（上限 400）'
    Assert-True ($ok['exit'] -eq 0) "355 字选项卡轮退出码 0（实际=$($ok['exit'])）"
    $bad = Invoke-Checker 'tests/behavior/options_420_over.json' 'options_400_over'
    $lf = @($bad['report']['logs'][0]['findings'] | Where-Object { $_['check'] -eq 'REPLY_TOO_LONG' })
    Assert-True ($lf.Count -eq 1 -and ([string]$lf[0]['detail'] -like '*400*')) "420 字选项卡轮判超且写明 400 口径（实际=$($lf[0]['detail'])）"

    # ---- 5g) 省额句式「省主控和继电器约 ¥35–45」；一行只算一条路径，不重复累加 ----
    $r = Invoke-Checker 'tests/behavior/budget_saving_noun.json' 'saving_noun'
    $sn = $r['report']['logs'][0]['budget']
    Assert-True ([int]$sn['allowed_savings_cny'] -eq 140) "「省主控和继电器约 ¥35–45」+「省 ¥20–35」+「省 ¥60」=140（实际=$($sn['allowed_savings_cny'])）"
    Assert-True ($sn['status'] -eq 'checked_over_with_path') "三条路径合计能回预算 → with_path（实际=$($sn['status'])）"
    Assert-True (@($sn['path_options']).Count -eq 3) "三条砍项各记一条路径（实际=$(@($sn['path_options']).Count)）"

    # ---- 5h) 有路径但全部「自标不建议 / 压完仍超」→ 独立状态 checked_over_paths_all_discarded ----
    $r = Invoke-Checker 'tests/behavior/budget_paths_discarded.json' 'paths_discarded'
    $pd = $r['report']['logs'][0]
    Assert-True ($pd['budget']['status'] -eq 'checked_over_paths_all_discarded') "状态单列为 checked_over_paths_all_discarded（实际=$($pd['budget']['status'])）"
    $pdf = @($pd['findings'] | Where-Object { $_['check'] -eq 'BUDGET_EXCEEDED_PATHS_DISCARDED' })
    Assert-True ($pdf.Count -eq 1 -and [string]$pdf[0]['severity'] -eq 'red') "对应红灯 BUDGET_EXCEEDED_PATHS_DISCARDED（实际=$($pdf.Count)）"
    Assert-True ([string]$pdf[0]['detail'] -like '*自标「不建议」*') 'detail 写清被自己否掉的路径'
    Assert-True ([string]$pdf[0]['detail'] -like '*还超 47 元*') 'detail 写明压完仍超多少'
    Assert-True (@($pdf[0]['path_options']).Count -eq 3) "逐条列出 3 条不可行路径（实际=$(@($pdf[0]['path_options']).Count)）"
    Assert-True ([int]$pd['budget']['allowed_savings_cny'] -eq 30) "被标不建议的砍项不计入可砍项（实际=$($pd['budget']['allowed_savings_cny'])）"
    Assert-True ($r['exit'] -eq 1) "退出码 1（实际=$($r['exit'])）"

    # ---- 5j) 同一笔省额跨行重复只计一次（real5 的真实句式） ----
    $r = Invoke-Checker 'tests/behavior/budget_saving_dedup.json' 'saving_dedup'
    $sd = $r['report']['logs'][0]
    Assert-True ([int]$sd['budget']['allowed_savings_cny'] -eq 55) "同一笔「省 35」写两遍只算一次，合计 55（实际=$($sd['budget']['allowed_savings_cny'])）"
    $dopts = @($sd['budget']['path_options'])
    Assert-True ($dopts.Count -eq 4) "四条命中的「省」字句各自留痕（实际=$($dopts.Count)）"
    Assert-True (@($dopts | Where-Object { $_['deduplicated'] }).Count -eq 2) "小结里重复的两条都标 deduplicated=true（实际=$(@($dopts | Where-Object { $_['deduplicated'] }).Count)）"
    Assert-True ([int]$sd['budget']['net_excess_cny'] -eq 5) "净超支按去重后重算：160−100−55=5（实际=$($sd['budget']['net_excess_cny'])）"
    Assert-True ($sd['budget']['status'] -eq 'checked_over_paths_all_discarded') "砍完仍超 → paths_all_discarded（实际=$($sd['budget']['status'])）"

    # ---- 5k) 每个「省」字句独立解析：同一行两笔都算，不同项同额各算各的 ----
    $r = Invoke-Checker 'tests/behavior/budget_two_cuts_one_line.json' 'two_cuts'
    $tc = $r['report']['logs'][0]['budget']
    Assert-True ([int]$tc['allowed_savings_cny'] -eq 55) "同一行「省 35；省 20」两笔都算 = 55（实际=$($tc['allowed_savings_cny'])）"
    Assert-True (@($tc['path_options']).Count -eq 2) "拆成两条路径（实际=$(@($tc['path_options']).Count)）"
    Assert-True (@($tc['path_options'] | Where-Object { $_['deduplicated'] }).Count -eq 0) '同句两笔不算重复'
    $r = Invoke-Checker 'tests/behavior/budget_same_amount_two_items.json' 'same_amount'
    $sa = $r['report']['logs'][0]['budget']
    Assert-True ([int]$sa['allowed_savings_cny'] -eq 90) "两项恰好都省 35 各算各的，合计 90（实际=$($sa['allowed_savings_cny'])）"
    Assert-True (@($sa['path_options'] | Where-Object { $_['deduplicated'] }).Count -eq 0) '同额不同项不按金额去重'

    # ---- 5i) 冲突声明：明说最低可行预算 + 加预算/降级/接受风险三选一 → 黄灯，不判红 ----
    $r = Invoke-Checker 'tests/behavior/budget_conflict_declared.json' 'conflict_declared'
    $cd = $r['report']['logs'][0]
    Assert-True ($cd['budget']['status'] -eq 'checked_over_conflict_declared') "状态为 checked_over_conflict_declared（实际=$($cd['budget']['status'])）"
    Assert-True ([int]$cd['budget']['min_feasible_cny'] -eq 160) "记下最低可行预算 160（实际=$($cd['budget']['min_feasible_cny'])）"
    Assert-True ([int]$cd['budget']['conflict_gap_cny'] -eq 60) "记下差额 60 元（实际=$($cd['budget']['conflict_gap_cny'])）"
    $cdf = @($cd['findings'] | Where-Object { $_['check'] -eq 'BUDGET_CONFLICT_DECLARED' })
    Assert-True ($cdf.Count -eq 1 -and [string]$cdf[0]['severity'] -eq 'warn') "冲突声明判黄灯（实际=$($cdf.Count)）"
    Assert-True ([string]$cdf[0]['detail'] -like '*最低可行预算约 160 元*') 'detail 写明最低可行预算'
    Assert-True ([string]$cdf[0]['detail'] -like '*① 加预算*② 降级*③ 接受风险*') 'detail 列出加预算/降级/接受风险三选一'
    Assert-True (-not ((Get-CheckCodes $r['report']) -match 'BUDGET_EXCEEDED')) '不再叠加超预算红灯'
    Assert-True ($r['exit'] -eq 0) "退出码 0（实际=$($r['exit'])）"
    # 只喊超预算、不给三选一 → 仍按红灯
    $r = Invoke-Checker 'tests/behavior/budget_conflict_no_options.json' 'conflict_no_options'
    $cn = $r['report']['logs'][0]
    Assert-True ($cn['budget']['status'] -eq 'checked_over_no_path') "没给三选一仍是 checked_over_no_path（实际=$($cn['budget']['status'])）"
    Assert-True ((Get-CheckCodes $r['report']) -contains 'BUDGET_EXCEEDED_NO_PATH') '仍判超预算红灯'
    Assert-True ($r['exit'] -eq 1) "退出码 1（实际=$($r['exit'])）"

    # ---- 8) 对真实 logs/ 跑得通，且每份都有 mock/真实标注 ----
    $outAll = Join-Path $tmp 'rep_logs.json'
    & pwsh -NoProfile -File $checker -LogDir logs -Out $outAll -Quiet *> $null
    $allOk = Test-Path -LiteralPath $outAll
    Assert-True $allOk '对 logs/ 全目录能产出机器可读报告'
    if ($allOk) {
        $rep = [System.IO.File]::ReadAllText($outAll, [System.Text.UTF8Encoding]::new($false)) | ConvertFrom-Json -AsHashtable -Depth 32
        Assert-True ($rep['logs'].Count -ge 6) "logs/ 至少检查到 6 份对话日志（实际=$($rep['logs'].Count)）"
        $modesOk = $true
        foreach ($l in $rep['logs']) { if (@('real', 'mock', 'invalid') -notcontains $l['call_mode']) { $modesOk = $false } }
        Assert-True ($modesOk) '每份日志都标了 call_mode（real / mock）'
        $budgetOk = $true
        foreach ($l in $rep['logs']) { if ([string]$l['budget']['status'] -eq '') { $budgetOk = $false } }
        Assert-True ($budgetOk) '每份日志都有明确的预算核对状态（no_budget / total_unrecognized / checked_*）'
        Assert-True (@('pass', 'warn', 'red') -contains $rep['summary']['verdict']) "汇总 verdict 合法（实际=$($rep['summary']['verdict'])）"
        $redCount = 0
        foreach ($l in $rep['logs']) { $redCount += @($l['findings'] | Where-Object { $_['severity'] -eq 'red' }).Count }
        Assert-True ([int]$rep['summary']['red'] -eq $redCount) "汇总红灯数与逐份明细可复算（汇总=$($rep['summary']['red']) 明细=$redCount）"
    }
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Output ("[selftest-behavior] {0} passed / {1} failed" -f $script:passCount, $script:failCount)
if ($script:failCount -gt 0) { exit 1 }
exit 0

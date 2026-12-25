#requires -Version 7.0
<#
Idea2PCB · 行为级自检脚本「自己的」自测（离线：不调用模型、不需要密钥、不联网）
=====================================================================
检查 agent/check_chat_behavior.ps1 不是「空跑绿灯」：
  1) 干净 fixture 必须判 pass；
  2) 每一类违规 fixture 必须被判成对应的红灯（少一类 = 这项检查形同虚设）；
  3) mock fixture 必须被识别成 mock、不判行为合规；
  4) 字数阈值必须来自配置 / 参数（改 -MaxReplyChars 能翻转结论 = 阈值没写死在脚本里）；
  5) 对 logs/ 里的真实转录能跑通并区分 mock / 真实调用。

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
    Assert-True (-not ((Get-CheckCodes $r['report']) -contains 'BUDGET_CHECK_SKIPPED')) '干净 fixture 的预算检查真的跑了（不是「跳过」）'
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

    # ---- 4) 问了但用户没答就定参数 ----
    $r = Invoke-Checker 'tests/behavior/guess_param.json' 'guess'
    $codes = Get-CheckCodes $r['report']
    Assert-True ($r['exit'] -eq 1) "猜参数 fixture 退出码 1（实际=$($r['exit'])）"
    Assert-True ($codes -contains 'GUESS_PARAM_UNANSWERED') "猜参数 fixture 判 GUESS_PARAM_UNANSWERED（实际=$($codes -join ',')）"

    # ---- 5) 超预算且无回归路径 ----
    $r = Invoke-Checker 'tests/behavior/budget_overrun.json' 'budget'
    $codes = Get-CheckCodes $r['report']
    $bf = @($r['report']['logs'][0]['findings'] | Where-Object { $_['check'] -eq 'BUDGET_EXCEEDED_NO_PATH' })
    Assert-True ($codes -contains 'BUDGET_EXCEEDED_NO_PATH') "超预算 fixture 判 BUDGET_EXCEEDED_NO_PATH（实际=$($codes -join ',')）"
    Assert-True ($bf.Count -eq 1 -and [int]$bf[0]['user_budget_cny'] -eq 50 -and [int]$bf[0]['plan_total_low_cny'] -eq 120) "超预算 fixture 读出预算 50 / 方案下限 120（实际 $($bf[0]['user_budget_cny']) / $($bf[0]['plan_total_low_cny'])）"

    # ---- 6) 工具调用原文 / JSON 甩给用户 ----
    $r = Invoke-Checker 'tests/behavior/toolcall_leak.json' 'toolcall'
    Assert-True ((Get-CheckCodes $r['report']) -contains 'TOOLCALL_RAW_LEAK') '工具调用原文 fixture 判 TOOLCALL_RAW_LEAK'
    $r = Invoke-Checker 'tests/behavior/json_dump.json' 'jsondump'
    Assert-True ((Get-CheckCodes $r['report']) -contains 'JSON_DUMP_LEAK') 'JSON 原文 fixture 判 JSON_DUMP_LEAK'

    # ---- 7) mock 与真实的区分 ----
    $r = Invoke-Checker 'tests/behavior/mock_log.json' 'mock'
    Assert-True ($r['report']['logs'][0]['call_mode'] -eq 'mock') "mock fixture 识别为 mock（实际=$($r['report']['logs'][0]['call_mode'])）"
    Assert-True ($r['report']['logs'][0]['verdict'] -eq 'not_behavior_evidence') 'mock fixture 不判行为合规（not_behavior_evidence）'
    Assert-True (-not ((Get-CheckCodes $r['report']) -contains 'REPLY_TOO_LONG')) 'mock fixture 的假回复不触发行为红灯（mock 不能当行为证据）'
    $r = Invoke-Checker 'tests/behavior/unproven_call.json' 'unproven'
    Assert-True ((Get-CheckCodes $r['report']) -contains 'MODEL_CALL_UNPROVEN') '无调用证据 fixture 判 MODEL_CALL_UNPROVEN（真假分不出来就红灯）'
    Assert-True ($r['exit'] -eq 1) "无调用证据 fixture 退出码 1（实际=$($r['exit'])）"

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

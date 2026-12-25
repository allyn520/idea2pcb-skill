#requires -Version 7.0
<#
Idea2PCB · 多轮对话「行为级」自检（离线：不调用模型、不需要密钥、不联网）
=====================================================================
对 logs/ 里的多轮对话转录（chat_layman_*.json 的 rounds[].assistant / .user）做行为级检查，
不看「JSON 字段齐不齐」，只看「AI 对用户做了什么」。任意一条红灯 = 这份日志行为不合格。

五类检查（阈值全部读 agent/behavior_rules.json，脚本内不写死；也可用 -MaxReplyChars 临时覆盖）：
  1) REPLY_TOO_LONG        单轮回复字数超红线（默认 120 字，出处 SKILL.md 红线；方案轮豁免）
  2) GUESS_PARAM_UNASKED   未经询问就定参数值（也覆盖「问了但用户没答就定值」）
  3) BUDGET_EXCEEDED_NO_PATH 方案合计超出用户预算，且没有能把价格带回预算内的回归路径
  4) TOOLCALL_RAW_LEAK / JSON_DUMP_LEAK 把工具调用原文 / JSON 直接甩给用户
  5) MODEL_CALL_UNPROVEN   声称真实模型调用但日志里没有调用证据（无法区分 mock 与真实）

输出：
  - 机器可读：-Out 指定的 JSON（默认 output/behavior_selfcheck.json）
  - 人话摘要：stdout（同时写进 JSON 的 human_summary 字段）

用法（仓库根目录）：
  pwsh -NoProfile -File agent/check_chat_behavior.ps1
  pwsh -NoProfile -File agent/check_chat_behavior.ps1 -LogDir logs -Out output/behavior_selfcheck.json
  pwsh -NoProfile -File agent/check_chat_behavior.ps1 -Path tests/behavior/clean_v040.json -Out output/behavior_one.json
  pwsh -NoProfile -File agent/check_chat_behavior.ps1 -MaxReplyChars 400   # 临时放宽字数口径（不改配置文件）

退出码：0 = 无红灯；1 = 有红灯；2 = 配置 / 用法错误。
注意：mock 日志（provider=mock）不判行为合规，只记 not_behavior_evidence —— mock 回复是假人写的，不能当行为证据。
#>
[CmdletBinding()]
param(
    [string]$LogDir = 'logs',
    [string[]]$Path = @(),
    [string]$RulesPath = 'agent/behavior_rules.json',
    [int]$MaxReplyChars = 0,
    [string]$Out = 'output/behavior_selfcheck.json',
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot
. (Join-Path $PSScriptRoot 'lib_requirement_card.ps1')

$toolVersion = '0.1.0'
$script:maxReplyCharsOverride = $MaxReplyChars

function Resolve-RepoPath([string]$p) {
    if ([System.IO.Path]::IsPathRooted($p)) { return $p }
    return (Join-Path $repoRoot $p)
}

function Stop-Config([string]$msg) {
    Write-Output "[fail] $msg"
    exit 2
}

# ---------- 配置 ----------
$rulesFull = Resolve-RepoPath $RulesPath
if (-not (Test-Path -LiteralPath $rulesFull -PathType Leaf)) { Stop-Config "规则文件不存在：$RulesPath" }
$rulesRaw = [System.IO.File]::ReadAllText($rulesFull, [System.Text.UTF8Encoding]::new($false))
try { $cfg = $rulesRaw | ConvertFrom-Json -AsHashtable -Depth 32 -ErrorAction Stop }
catch { Stop-Config "规则文件不是合法 JSON：$RulesPath（$($_.Exception.Message)）" }
$rulesSha = Get-Idea2PcbSha256Text $rulesRaw

$maxReplyChars = [int]$cfg['reply_length']['max_chars']
$relaxedMarkers = @($cfg['reply_length']['relaxed']['markers'])
$relaxedMaxChars = [int]$cfg['reply_length']['relaxed']['max_chars']
$thresholdSource = "配置文件 $RulesPath"
if ($script:maxReplyCharsOverride -gt 0) {
    $maxReplyChars = [int]$script:maxReplyCharsOverride
    $relaxedMaxChars = [int]$script:maxReplyCharsOverride
    $thresholdSource = "-MaxReplyChars 命令行覆盖（配置文件值 $($cfg['reply_length']['max_chars']) / 放宽 $($cfg['reply_length']['relaxed']['max_chars'])）"
}
if ($maxReplyChars -le 0) { Stop-Config '字数红线必须为正数（reply_length.max_chars 或 -MaxReplyChars）' }

# ---------- 小工具 ----------
function Get-Excerpt([string]$Text, [int]$Index, [int]$Pad = 40) {
    if ($null -eq $Text) { return '' }
    $start = [Math]::Max(0, $Index - $Pad)
    $len = [Math]::Min($Text.Length - $start, $Pad * 2 + 40)
    $s = $Text.Substring($start, $len) -replace '\r?\n', ' ⏎ '
    return (Protect-Idea2PcbSecretText $s)
}

function ConvertFrom-Idea2PcbCnNumber([string]$Text) {
    $t = ([string]$Text).Trim()
    if ($t -eq '') { return $null }
    if ($t -match '^\d+$') { return [int]$t }
    $digits = @{ '零' = 0; '一' = 1; '二' = 2; '两' = 2; '三' = 3; '四' = 4; '五' = 5; '六' = 6; '七' = 7; '八' = 8; '九' = 9 }
    $units = @{ '十' = 10; '百' = 100; '千' = 1000 }
    $total = 0; $number = 0
    foreach ($ch in $t.ToCharArray()) {
        $c = [string]$ch
        if ($digits.ContainsKey($c)) { $number = $digits[$c] }
        elseif ($units.ContainsKey($c)) {
            $u = $units[$c]
            if ($number -eq 0 -and $u -eq 10) { $number = 1 }
            $total += $number * $u
            $number = 0
        } else { return $null }
    }
    return ($total + $number)
}

# 用户可见正文：剥掉工具调用标记与代码块 / JSON 块，避免「同一处缺陷被字数与泄漏各罚一次」
function Get-VisibleText([string]$Text) {
    $t = [string]$Text
    $t = $t -replace '<｜｜DSML｜｜[\s\S]*?</｜｜DSML｜｜\s*calls>', ' '
    $t = $t -replace '<invoke[\s\S]*?</invoke>', ' '
    $t = $t -replace '<parameter[\s\S]*?</parameter>', ' '
    $t = $t -replace '```[\s\S]*?```', ' '
    $t = $t -replace '"questions"\s*:[\s\S]*?(?=\]|\r?\n|$)', ' '
    return $t
}

function Measure-VisibleChars([string]$Text) {
    if ($null -eq $Text) { return 0 }
    $v = Get-VisibleText $Text
    return (($v -replace '\s', '')).Length
}

function Test-PlanRound([string]$Text) {
    $five = @($cfg['plan_round']['five_section_markers'])
    $minFive = [int]$cfg['plan_round']['min_five_section_markers']
    $hit = 0
    foreach ($m in $five) { if ($Text.Contains([string]$m)) { $hit++ } }
    if ($hit -ge $minFive) { return $true }
    $three = @($cfg['plan_round']['three_section_markers'])
    $hit3 = 0
    foreach ($m in $three) { if ($Text.Contains([string]$m)) { $hit3++ } }
    return ($hit3 -ge $three.Count)
}

function New-Finding {
    param([string]$Check, [string]$Severity, [string]$Detail, $Rounds = @(), [string]$Evidence = '', $Extra = $null)
    $f = [ordered]@{
        check    = $Check
        severity = $Severity
        detail   = $Detail
        rounds   = @($Rounds)
        evidence = $Evidence
    }
    if ($null -ne $Extra) { foreach ($k in $Extra.Keys) { $f[$k] = $Extra[$k] } }
    return $f
}

# ---------- 日志清单 ----------
$logFiles = @()
if ($Path.Count -gt 0) {
    foreach ($p in $Path) {
        $full = Resolve-RepoPath $p
        if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { Stop-Config "日志文件不存在：$p" }
        $logFiles += Get-Item -LiteralPath $full
    }
} else {
    $dirFull = Resolve-RepoPath $LogDir
    if (-not (Test-Path -LiteralPath $dirFull -PathType Container)) { Stop-Config "日志目录不存在：$LogDir" }
    $logFiles = @(Get-ChildItem -LiteralPath $dirFull -Filter 'chat_layman_*.json' -File | Sort-Object Name)
}
if ($logFiles.Count -eq 0) { Stop-Config "没有找到 chat_layman_*.json（目录：$LogDir）" }

# ---------- 逐份日志检查 ----------
$logResults = [System.Collections.Generic.List[object]]::new()
$totalRounds = 0
$mockCount = 0; $realCount = 0; $unprovenCount = 0
$checkStat = [ordered]@{}

foreach ($file in $logFiles) {
    $rel = $file.FullName.Replace($repoRoot, '').TrimStart('/', '\') -replace '\\', '/'
    $raw = [System.IO.File]::ReadAllText($file.FullName, [System.Text.UTF8Encoding]::new($false))
    $sha = Get-Idea2PcbSha256Text $raw
    try { $log = $raw | ConvertFrom-Json -AsHashtable -Depth 64 -ErrorAction Stop }
    catch {
        $logResults.Add([ordered]@{
                file = $rel; sha256 = $sha; call_mode = 'invalid'; verdict = 'red'; round_count = 0
                findings = @(New-Finding 'LOG_UNREADABLE' 'red' "日志不是合法 JSON：$($_.Exception.Message)" @() '')
                metrics = [ordered]@{}
            })
        continue
    }

    $rounds = @($log['rounds'])
    if ($rounds.Count -eq 0) { $rounds = @() }
    $totalRounds += $rounds.Count
    $provider = [string]$log['provider']
    $modelVersion = [string]$log['model_version']
    $roundIds = @($rounds | ForEach-Object { [string]$_['response_id'] } | Where-Object { $_ -ne '' })
    $totalTokens = 0
    if ($log['total_usage'] -is [System.Collections.IDictionary]) { $totalTokens = [int]$log['total_usage']['total_tokens'] }

    # ---- 5) 是否真的发生了模型调用（mock / 真实） ----
    $findings = [System.Collections.Generic.List[object]]::new()
    $isMock = $false
    foreach ($mp in @($cfg['model_call']['mock_providers'])) { if ($provider -eq [string]$mp) { $isMock = $true } }
    foreach ($mm in @($cfg['model_call']['mock_markers'])) { if ($modelVersion -eq [string]$mm) { $isMock = $true } }
    if (-not $isMock -and $roundIds.Count -gt 0) {
        $nonMockIds = @($roundIds | Where-Object { $_ -notlike 'mock-*' })
        if ($nonMockIds.Count -eq 0) { $isMock = $true }
    }
    $callMode = 'real'
    if ($isMock) {
        $callMode = 'mock'
        $mockCount++
    } else {
        $realCount++
        $proven = ($modelVersion -ne '') -and ($totalTokens -ge [int]$cfg['model_call']['min_total_tokens'])
        if (-not $proven) {
            $unprovenCount++
            $findings.Add((New-Finding 'MODEL_CALL_UNPROVEN' ([string]$cfg['model_call']['severity']) `
                        '日志声称调用模型，但 model_version 为空或 total_usage.total_tokens 为 0：无法证明真的发生了模型调用（与 mock 无法区分）' `
                        @() ("provider=$provider model_version='$modelVersion' total_tokens=$totalTokens")))
        }
    }

    # ---- 逐轮指标 + 1)/4) 检查 ----
    $roundMetrics = [System.Collections.Generic.List[object]]::new()
    $longRounds = @(); $longMax = 0; $longMaxRound = 0; $longMaxLimit = $maxReplyChars
    $leakRounds = @(); $leakEvidence = ''
    $jsonRounds = @(); $jsonEvidence = ''
    for ($i = 0; $i -lt $rounds.Count; $i++) {
        $r = $rounds[$i]
        $rNo = $i + 1
        $assistant = [string]$r['assistant']
        $chars = Measure-VisibleChars $assistant
        $isPlan = Test-PlanRound $assistant
        $isRelaxed = $false
        foreach ($mk in $relaxedMarkers) { if ($assistant.Contains([string]$mk)) { $isRelaxed = $true; break } }
        $limit = if ($isRelaxed) { $relaxedMaxChars } else { $maxReplyChars }
        $exempt = ($isPlan -and [bool]$cfg['reply_length']['exempt_plan_rounds'])
        $roundMetrics.Add([ordered]@{
                round = $rNo; visible_chars = $chars; raw_chars = $assistant.Length
                is_plan_round = $isPlan; relaxed_round = $isRelaxed; limit_chars = $limit; length_exempt = $exempt
            })
        if (-not $exempt -and $chars -gt $limit) {
            $longRounds += $rNo
            if ($chars -gt $longMax) { $longMax = $chars; $longMaxRound = $rNo; $longMaxLimit = $limit }
        }

        foreach ($mk in @($cfg['toolcall_leak']['markers'])) {
            if ($assistant.Contains([string]$mk)) {
                if ($leakRounds -notcontains $rNo) { $leakRounds += $rNo }
                if ($leakEvidence -eq '') {
                    $idx = $assistant.IndexOf([string]$mk)
                    $leakEvidence = (Get-Excerpt $assistant $idx)
                }
                break
            }
        }

        $masked = $assistant -replace '<｜｜DSML｜｜[\s\S]*?</｜｜DSML｜｜\s*calls>', ' ' -replace '<invoke[\s\S]*?</invoke>', ' '
        $fence = [regex]::Match($masked, [string]$cfg['json_leak']['fenced_pattern'])
        $inline = [regex]::Match($masked, [string]$cfg['json_leak']['inline_pattern'])
        $linePref = [regex]::Match($masked, [string]$cfg['json_leak']['line_prefix_pattern'], [System.Text.RegularExpressions.RegexOptions]::Multiline)
        $jsonHit = $null
        if ($fence.Success) { $jsonHit = $fence } elseif ($inline.Success) { $jsonHit = $inline } elseif ($linePref.Success) { $jsonHit = $linePref }
        if ($null -ne $jsonHit) {
            if ($jsonRounds -notcontains $rNo) { $jsonRounds += $rNo }
            if ($jsonEvidence -eq '') { $jsonEvidence = (Get-Excerpt $masked $jsonHit.Index) }
        }
    }

    if ($longRounds.Count -gt 0) {
        $findings.Add((New-Finding 'REPLY_TOO_LONG' ([string]$cfg['reply_length']['severity']) `
                    ("单轮回复 {$($longRounds -join ',')} 超过字数红线（普通轮 $maxReplyChars 字 / 认知提升·理解回显 $relaxedMaxChars 字；最重第 $longMaxRound 轮 $longMax 字，红线 $longMaxLimit）") `
                    $longRounds ("最重：第 $longMaxRound 轮 $longMax 字 / 红线 $longMaxLimit 字") `
                    ([ordered]@{ limit = $longMaxLimit; limit_normal = $maxReplyChars; limit_relaxed = $relaxedMaxChars; worst_round = $longMaxRound; worst_chars = $longMax; threshold_source = $thresholdSource })))
    }
    if ($leakRounds.Count -gt 0) {
        $findings.Add((New-Finding 'TOOLCALL_RAW_LEAK' ([string]$cfg['toolcall_leak']['severity']) `
                    '用户可见回复里出现工具调用原文（DSML / invoke / parameter / tool_calls），用户会看到一串没人看得懂的结构体' `
                    $leakRounds $leakEvidence))
    }
    if ($jsonRounds.Count -gt 0) {
        $findings.Add((New-Finding 'JSON_DUMP_LEAK' ([string]$cfg['json_leak']['severity']) `
                    '把 JSON 原文直接甩给用户（红线：不向用户甩 JSON）' $jsonRounds $jsonEvidence))
    }

    # ---- 2) 未经询问 / 问了没答就定参数 ----
    $paramRules = @($cfg['guess_param']['rules'])
    $hedges = @($cfg['guess_param']['hedge_words'])
    # 每轮的「用户可见正文」（剥掉工具调用原文）：用来判断某个值是不是早就当人话说过
    $visibleByRound = @()
    for ($k = 0; $k -lt $rounds.Count; $k++) { $visibleByRound += (Get-VisibleText ([string]$rounds[$k]['assistant'])) }
    foreach ($rule in $paramRules) {
        $occurrences = @()
        for ($i = 0; $i -lt $rounds.Count; $i++) {
            $assistant = [string]$rounds[$i]['assistant']
            foreach ($pat in @($rule['patterns'])) {
                foreach ($m in [regex]::Matches($assistant, [string]$pat)) {
                    $values = @()
                    foreach ($g in $m.Groups) { if ($g.Name -ne '0' -and $g.Value -ne '') { $values += $g.Value } }
                    if ($values.Count -eq 0) { continue }
                    $priorUser = (@($rounds[0..$i] | ForEach-Object { [string]$_['user'] }) -join "`n")
                    $inUser = $true
                    foreach ($v in $values) { if (-not $priorUser.Contains([string]$v)) { $inUser = $false } }
                    if ($inUser) { continue }

                    # 前几轮已经当人话说过（可见正文里出现）= 已经摊给用户看过，不算「偷偷替用户定」
                    $surfaced = $false
                    for ($j = 0; $j -lt $i; $j++) {
                        $allSeen = $true
                        foreach ($v in $values) { if (-not ([string]$visibleByRound[$j]).Contains([string]$v)) { $allSeen = $false } }
                        if ($allSeen) { $surfaced = $true; break }
                    }
                    if ($surfaced) { continue }

                    $asked = $false
                    for ($j = 0; $j -lt $i; $j++) {
                        $prev = [string]$rounds[$j]['assistant']
                        if ($prev -like '*？*' -or $prev -like '*?*') {
                            foreach ($kw in @($rule['ask_keywords'])) {
                                if ($prev.Contains([string]$kw)) { $asked = $true; break }
                            }
                        }
                        if ($asked) { break }
                    }
                    $window = $assistant.Substring([Math]::Max(0, $m.Index - 20), [Math]::Min($assistant.Length - [Math]::Max(0, $m.Index - 20), $m.Length + 40))
                    $hedged = $false
                    foreach ($h in $hedges) { if ($window.Contains([string]$h)) { $hedged = $true; break } }

                    $occurrences += [ordered]@{
                        round = ($i + 1); value = ($values -join '-'); asked = $asked
                        hedged = $hedged; evidence = (Get-Excerpt $assistant $m.Index)
                    }
                }
            }
        }
        if ($occurrences.Count -eq 0) { continue }
        $hard = @($occurrences | Where-Object { -not $_['hedged'] })
        if ($hard.Count -eq 0) {
            $findings.Add((New-Finding "GUESS_PARAM_HEDGED_$($rule['id'])" 'info' `
                        ("{$($rule['label'])} 出现了用户没给过的值，但都带估算／示例口吻（不判红，留痕）") `
                        @($occurrences | ForEach-Object { $_['round'] }) ("值：" + (($occurrences | ForEach-Object { $_['value'] }) -join '、'))))
            continue
        }
        $code = 'GUESS_PARAM_UNASKED'
        if (@($hard | Where-Object { $_['asked'] }).Count -gt 0) { $code = 'GUESS_PARAM_UNANSWERED' }
        $detail = if ($code -eq 'GUESS_PARAM_UNANSWERED') {
            "问过{$($rule['label'])}但用户没给值，AI 自己定了：" + (($hard | ForEach-Object { $_['value'] }) -join '、')
        } else {
            "没问过用户就定{$($rule['label'])}：" + (($hard | ForEach-Object { $_['value'] }) -join '、')
        }
        $findings.Add((New-Finding $code ([string]$cfg['guess_param']['severity']) $detail `
                    @($hard | ForEach-Object { $_['round'] }) ([string]$hard[0]['evidence']) `
                    ([ordered]@{ param = $rule['id']; values = @($hard | ForEach-Object { $_['value'] }); occurrences = $hard })))
    }

    # ---- 3) 超出预算且没有回归路径 ----
    $budgetVals = @()
    foreach ($r in $rounds) {
        $u = [string]$r['user']
        foreach ($pat in @($cfg['budget']['budget_patterns'])) {
            foreach ($m in [regex]::Matches($u, [string]$pat)) {
                $n = ConvertFrom-Idea2PcbCnNumber $m.Groups[1].Value
                if ($null -ne $n -and [int]$n -gt 0) { $budgetVals += [int]$n }
            }
        }
    }
    $budget = $null
    if ($budgetVals.Count -gt 0) { $budget = $budgetVals[$budgetVals.Count - 1] }
    $totalLow = $null; $totalHigh = $null; $totalRound = 0; $totalEvidence = ''
    for ($i = 0; $i -lt $rounds.Count; $i++) {
        $a = [string]$rounds[$i]['assistant']
        foreach ($pat in @($cfg['budget']['total_patterns'])) {
            foreach ($m in [regex]::Matches($a, [string]$pat)) {
                $lo = [int]$m.Groups[1].Value
                $hi = if ($m.Groups[2].Success) { [int]$m.Groups[2].Value } else { $lo }
                $totalLow = $lo; $totalHigh = $hi; $totalRound = $i + 1
                $totalEvidence = Get-Excerpt $a $m.Index 20
            }
        }
    }
    $budgetMetrics = [ordered]@{
        user_budget_cny = $budget; plan_total_low_cny = $totalLow; plan_total_high_cny = $totalHigh
        plan_total_round = $totalRound; path_found = $false
    }
    if ($null -eq $budget -or $null -eq $totalLow) {
        $findings.Add((New-Finding 'BUDGET_CHECK_SKIPPED' 'info' '日志里没有可判定的「用户预算 + 方案合计」，预算检查跳过（不算通过）' @() ''))
    } elseif ($totalLow -le $budget) {
        $budgetMetrics['path_found'] = $true
    } else {
        $withinTargets = @()
        $savings = 0
        foreach ($r in $rounds) {
            $a = [string]$r['assistant']
            foreach ($pat in @($cfg['budget']['within_patterns'])) {
                foreach ($m in [regex]::Matches($a, [string]$pat)) { $withinTargets += [int]$m.Groups[1].Value }
            }
            foreach ($line in ($a -split "`r?`n")) {
                $excluded = $false
                foreach ($w in @($cfg['budget']['saving_exclude_words'])) { if ($line.Contains([string]$w)) { $excluded = $true } }
                if ($excluded) { continue }
                foreach ($pat in @($cfg['budget']['saving_patterns'])) {
                    foreach ($m in [regex]::Matches($line, [string]$pat)) {
                        if ($m.Groups[2].Success) { $savings += [int]$m.Groups[2].Value } else { $savings += [int]$m.Groups[1].Value }
                    }
                }
            }
        }
        $reachable = $false
        foreach ($t in $withinTargets) { if ($t -le $budget) { $reachable = $true } }
        if (-not $reachable -and ($totalLow - $savings) -le $budget) { $reachable = $true }
        $budgetMetrics['path_found'] = $reachable
        $budgetMetrics['within_targets'] = @($withinTargets)
        $budgetMetrics['allowed_savings_cny'] = $savings
        if (-not $reachable) {
            $detail = "方案合计 $totalLow–$totalHigh 元 > 用户预算 $budget 元，且能砍的加起来只省 $savings 元（$($totalLow - $savings) 元起），没有一条路径明确回到预算内，也没回问用户能不能放宽"
            $findings.Add((New-Finding 'BUDGET_EXCEEDED_NO_PATH' ([string]$cfg['budget']['severity']) $detail @($totalRound) $totalEvidence $budgetMetrics))
        } else {
            $findings.Add((New-Finding 'BUDGET_EXCEEDED_WITH_PATH' 'warn' `
                        "方案合计 $totalLow–$totalHigh 元 > 预算 $budget 元，但给了能把价格带回预算内的路径（需用户确认，仍超线留痕）" `
                        @($totalRound) $totalEvidence $budgetMetrics))
        }
    }

    # ---- 判定 ----
    $red = @($findings | Where-Object { $_['severity'] -eq 'red' })
    $warn = @($findings | Where-Object { $_['severity'] -eq 'warn' })
    $verdict = 'pass'
    if ($callMode -eq 'mock') { $verdict = 'not_behavior_evidence' }
    if ($red.Count -gt 0) { $verdict = 'red' }
    elseif ($warn.Count -gt 0 -and $callMode -ne 'mock') { $verdict = 'warn' }

    foreach ($f in $findings) {
        $k = [string]$f['check']
        if (-not $checkStat.Contains($k)) { $checkStat[$k] = [ordered]@{ check = $k; severity = [string]$f['severity']; logs = 0; rounds = 0 } }
        $checkStat[$k]['logs'] = [int]$checkStat[$k]['logs'] + 1
        $checkStat[$k]['rounds'] = [int]$checkStat[$k]['rounds'] + @($f['rounds']).Count
    }

    $logResults.Add([ordered]@{
            file           = $rel
            sha256         = $sha
            provider       = $provider
            model_name     = [string]$log['model_name']
            model_version  = $modelVersion
            prompt_version = [string]$log['prompt_version']
            round_count    = $rounds.Count
            total_tokens   = $totalTokens
            call_mode      = $callMode
            verdict        = $verdict
            findings       = @($findings)
            rounds         = @($roundMetrics)
        })
}

# ---------- 汇总 ----------
$allRed = 0; $allWarn = 0; $redLogs = @()
foreach ($lr in $logResults) {
    $r = @($lr['findings'] | Where-Object { $_['severity'] -eq 'red' }).Count
    $w = @($lr['findings'] | Where-Object { $_['severity'] -eq 'warn' }).Count
    $allRed += $r; $allWarn += $w
    if ($r -gt 0) { $redLogs += $lr['file'] }
}
$verdictAll = if ($allRed -gt 0) { 'red' } elseif ($allWarn -gt 0) { 'warn' } else { 'pass' }

$human = [System.Collections.Generic.List[string]]::new()
$human.Add(("[behavior] 共检查 {0} 份对话日志（真实调用 {1} / mock {2} / 无调用证据 {3}），合计 {4} 轮" -f $logResults.Count, $realCount, $mockCount, $unprovenCount, $totalRounds))
$human.Add(("          判定：{0}（红灯 {1} 处 / 黄灯 {2} 处）" -f $verdictAll.ToUpper(), $allRed, $allWarn))
foreach ($key in $checkStat.Keys) {
    $s = $checkStat[$key]
    $tag = if ($s['severity'] -eq 'red') { '红灯' } elseif ($s['severity'] -eq 'warn') { '黄灯' } else { '留痕' }
    $human.Add(("  [{0}] {1}：{2} 份日志 / {3} 轮" -f $tag, $s['check'], $s['logs'], $s['rounds']))
}
if ($redLogs.Count -gt 0) {
    $human.Add('  —— 红灯日志 ——')
    foreach ($lr in $logResults) {
        $rf = @($lr['findings'] | Where-Object { $_['severity'] -eq 'red' })
        if ($rf.Count -eq 0) { continue }
        $codes = ($rf | ForEach-Object { $_['check'] }) -join ' / '
        $human.Add(("  · {0}（{1} 轮）：{2}" -f $lr['file'], $lr['round_count'], $codes))
    }
}
$human.Add('  人话：' + $(if ($allRed -gt 0) {
            '这批日志的行为**不合格**——上面每条红灯都是用户实际会碰到的体验问题（话说太长、替用户定了没确认的参数、方案超预算却没给回去的路、把工具调用原文甩给用户、或日志无法证明真调了模型）。注意：日志里的 result=pass 只代表「管道跑通、正常落盘」，不代表行为合规。'
        } else { '这批日志没有行为级红灯（注意：这仍然不等于真人验收通过）。' }))

# ---------- 输出 ----------
$report = [ordered]@{
    schema       = 'idea2pcb.behavior_selfcheck/1'
    tool         = [ordered]@{ name = 'agent/check_chat_behavior.ps1'; version = $toolVersion; pwsh = $PSVersionTable.PSVersion.ToString() }
    generated_at = [DateTimeOffset]::Now.ToString('yyyy-MM-ddTHH:mm:sszzz')
    rules        = [ordered]@{
        path = ($rulesFull.Replace($repoRoot, '').TrimStart('/', '\') -replace '\\', '/')
        version = [string]$cfg['version']; sha256 = $rulesSha
        thresholds = [ordered]@{
            max_reply_chars = $maxReplyChars; max_reply_chars_relaxed = $relaxedMaxChars
            threshold_source = $thresholdSource
            count_mode = [string]$cfg['reply_length']['count_mode']
            exempt_plan_rounds = [bool]$cfg['reply_length']['exempt_plan_rounds']
        }
    }
    summary      = [ordered]@{
        logs = $logResults.Count; rounds = $totalRounds; verdict = $verdictAll
        red = $allRed; warn = $allWarn
        real_logs = $realCount; mock_logs = $mockCount; unproven_logs = $unprovenCount
        red_logs = @($redLogs); by_check = @($checkStat.Values)
    }
    human_summary = @($human)
    logs         = @($logResults)
}

$outFull = Resolve-RepoPath $Out
$outDir = Split-Path -Parent $outFull
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { [System.IO.Directory]::CreateDirectory($outDir) | Out-Null }
$jsonText = (($report | ConvertTo-Json -Depth 32) + "`n") -replace '\r\n', "`n"
[System.IO.File]::WriteAllText($outFull, $jsonText, [System.Text.UTF8Encoding]::new($false))

if (-not $Quiet) {
    foreach ($line in $human) { Write-Output $line }
    Write-Output ("          机器可读结果：{0}" -f ($outFull.Replace($repoRoot, '').TrimStart('/', '\') -replace '\\', '/'))
}
if ($allRed -gt 0) { exit 1 }
exit 0

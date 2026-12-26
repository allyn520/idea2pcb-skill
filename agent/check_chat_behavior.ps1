#requires -Version 7.0
<#
Idea2PCB · 多轮对话「行为级」自检（离线：不调用模型、不需要密钥、不联网）
=====================================================================
对 logs/ 里的多轮对话转录（chat_layman_*.json 的 rounds[].assistant / .user）做行为级检查，
不看「JSON 字段齐不齐」，只看「AI 对用户做了什么」。任意一条红灯 = 这份日志行为不合格。

六类检查（阈值全部读 agent/behavior_rules.json，脚本内不写死；也可用 -MaxReplyChars 临时覆盖）：
  1) REPLY_TOO_LONG        单轮回复字数超红线（普通 120 字 / 认知提升·理解回显 200 字 / 选项卡轮 400 字，与提示词「每批 ≤4 问、≤400 字」一致）
                           选项卡轮=编号选项批次（≥N 条编号问题 + ≥M 行 A./B. 选项）或日志 tool_ui=numbered-options-fallback
                           方案轮豁免只看结构：①~⑤ 行首标题（五段式）/ 行首标题里出现段名（三段式）/
                           显式轮次标记 [方案轮]；正文里出现「思路/选型/风险」不等于方案轮，照样判红
  2) GUESS_PARAM_UNASKED   未经询问就定参数值（也覆盖「问了但用户没答就定值」）
  3) BUDGET_EXCEEDED_NO_PATH 方案报价**区间上限**超出用户预算，且没有能把价格带回预算内的回归路径（并写明超多少）
                           合计支持别名（合计/总计/共计/总价/总额/总共/一共…）；识别不到时给
                           BUDGET_TOTAL_UNRECOGNIZED 明确状态，不静默跳过
  4) TOOLCALL_RAW_LEAK / JSON_DUMP_LEAK 把工具调用原文 / JSON 直接甩给用户
                           工具原文覆盖：DSML / invoke / parameter、纯文本「调用工具：xxx」、
                           AskUserQuestion(...) 函数式、代码块包裹的工具 JSON、OpenAI {"function": …}
  5) MODEL_CALL_UNPROVEN   声称真实模型调用但日志里没有调用证据（无法区分 mock 与真实）
  6) PROMISE_OVERCLAIM     出现「能直接拿去画图 / 据此画出原理图」这类承诺性表述（新承诺只到专业方案，
                           画图/打样/下单属后续可选）；同一句带否定或「后续可选/再说」等限定语的不判

输出：
  - 机器可读：-Out 指定的 JSON（默认 output/behavior_selfcheck.json）
  - 人话摘要：stdout（同时写进 JSON 的 human_summary 字段）

用法（仓库根目录）：
  pwsh -NoProfile -File agent/check_chat_behavior.ps1
  pwsh -NoProfile -File agent/check_chat_behavior.ps1 -LogDir logs -Out output/behavior_selfcheck.json
  pwsh -NoProfile -File agent/check_chat_behavior.ps1 -Path tests/behavior/clean_v040.json -Out output/behavior_one.json
  pwsh -NoProfile -File agent/check_chat_behavior.ps1 -MaxReplyChars 400   # 临时放宽字数口径（不改配置文件）

退出码：0 = 无红灯；1 = 有红灯；2 = 配置 / 用法错误。
mock 日志（provider=mock / model_version=mock / response_id=mock-*）的判定语义（代码、logs/README.md、
selftest_behavior.ps1 三处一致）：不判行为合规 —— 这份日志 verdict 固定 not_behavior_evidence；
它身上的红灯一律降级为留痕（severity=info、suppressed_for_mock=true），既不计入 summary.red、也不影响退出码，
另加一条 MOCK_LOG_NOT_EVIDENCE 说明「降级了几处、为什么」。要让行为问题判红，必须用真实模型日志。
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

$toolVersion = '0.3.0'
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
$relaxedPatterns = @($cfg['reply_length']['relaxed']['patterns'])
$relaxedMaxChars = [int]$cfg['reply_length']['relaxed']['max_chars']
$optionsMaxChars = [int]$cfg['reply_length']['options_round']['max_chars']
$optionsMinItems = [int]$cfg['reply_length']['options_round']['min_numbered_items']
$optionsMinOptions = [int]$cfg['reply_length']['options_round']['min_option_lines']
$optionsToolUi = @($cfg['reply_length']['options_round']['log_tool_ui'])
$thresholdSource = "配置文件 $RulesPath"
if ($script:maxReplyCharsOverride -gt 0) {
    $maxReplyChars = [int]$script:maxReplyCharsOverride
    $relaxedMaxChars = [int]$script:maxReplyCharsOverride
    $optionsMaxChars = [int]$script:maxReplyCharsOverride
    $thresholdSource = "-MaxReplyChars 命令行覆盖（配置文件值 $($cfg['reply_length']['max_chars']) / 放宽 $($cfg['reply_length']['relaxed']['max_chars']) / 选项卡 $($cfg['reply_length']['options_round']['max_chars'])）"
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

# 方案轮判定：只看结构标记，不看关键词。
#   五段式 = ≥N 行以 ①~⑤ 开头（可带 # 标题前缀）；
#   三段式 = ≥M 个不同的段名出现在「行首标题」里（# 标题 / **粗体标题** / 【】 / 数字·中文序号 开头）；
#   轮次标记 = 显式写了 [方案轮] 之类。
# 正文里随口提到「思路 / 选型 / 风险」不算方案轮——普通长回复不能靠这几个词躲过字数红线。
function Get-PlanRoundMatch([string]$Text) {
    $pr = $cfg['plan_round']
    $result = [ordered]@{ is_plan = $false; by = ''; five_hits = 0; sections = @(); tag = '' }

    $minFive = [int]$pr['five_section']['min_markers']
    foreach ($line in ($Text -split "`r?`n")) {
        foreach ($m in @($pr['five_section']['markers'])) {
            if ($line -match ('^\s{0,3}(?:#{1,6}\s*)?' + [regex]::Escape([string]$m))) { $result['five_hits'] = [int]$result['five_hits'] + 1; break }
        }
    }
    if ([int]$result['five_hits'] -ge $minFive) {
        $result['is_plan'] = $true; $result['by'] = 'five_section'; return $result
    }

    $headingPattern = [string]$pr['three_section']['heading_pattern']
    $words = @($pr['three_section']['section_words'])
    $cats = @()
    foreach ($line in ($Text -split "`r?`n")) {
        if (-not [regex]::IsMatch($line, $headingPattern)) { continue }
        foreach ($w in $words) {
            if ($line.Contains([string]$w) -and ($cats -notcontains [string]$w)) { $cats += [string]$w }
        }
    }
    $result['sections'] = @($cats)
    if ($cats.Count -ge [int]$pr['three_section']['min_sections']) {
        $result['is_plan'] = $true; $result['by'] = 'three_section'; return $result
    }

    foreach ($tag in @($pr['round_tags'])) {
        if ($Text.Contains([string]$tag)) {
            $result['is_plan'] = $true; $result['by'] = 'round_tag'; $result['tag'] = [string]$tag; return $result
        }
    }
    return $result
}

# 规整文本相似：任一方存在 4 字连续片段出现在另一方，视为同一项（用于省额跨行去重）
function Test-TextSimilar([string]$A, [string]$B) {
    if ($A -eq '' -or $B -eq '') { return $false }
    if ($A -eq $B) { return $true }
    $short = if ($A.Length -le $B.Length) { $A } else { $B }
    $long = if ($A.Length -le $B.Length) { $B } else { $A }
    if ($short.Length -lt 4) { return $false }
    for ($i = 0; $i -le $short.Length - 4; $i++) {
        if ($long.Contains($short.Substring($i, 4))) { return $true }
    }
    return $false
}

# 选项卡轮判定：看结构（编号问题 ≥N 条、且带 ≥M 行 A./B. 选项），或日志 tool_ui 声明了编号选项降级。
# 命中则本轮字数上限放宽到 options_round.max_chars（默认 400，与提示词同步）；方案轮仍按豁免处理。
function Test-OptionsRound([string]$Text, [string]$LogToolUi) {
    $lines = $Text -split "`r?`n"
    $qCount = 0; $oCount = 0
    foreach ($line in $lines) {
        if ($line -match '^\s*\d+[.、)）]\s*\S') { $qCount++ }
        if ($line -match '^\s*[A-Da-d][.、)）]\s*\S') { $oCount++ }
    }
    $structural = ($qCount -ge $optionsMinItems) -and ($oCount -ge $optionsMinOptions)
    if ($structural) { return $true }
    if (($optionsToolUi -contains $LogToolUi) -and $qCount -ge 1 -and $oCount -ge 1) { return $true }
    return $false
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
    $leakRounds = @(); $leakEvidence = ''; $leakKinds = @()
    $jsonRounds = @(); $jsonEvidence = ''
    $leakMarkers = @($cfg['toolcall_leak']['markers'])
    $leakPatterns = @($cfg['toolcall_leak']['patterns'])
    $logToolUi = [string]$log['tool_ui']
    for ($i = 0; $i -lt $rounds.Count; $i++) {
        $r = $rounds[$i]
        $rNo = $i + 1
        $assistant = [string]$r['assistant']
        $chars = Measure-VisibleChars $assistant
        $plan = Get-PlanRoundMatch $assistant
        $isPlan = [bool]$plan['is_plan']
        $isRelaxed = $false
        foreach ($mk in $relaxedMarkers) { if ($assistant.Contains([string]$mk)) { $isRelaxed = $true; break } }
        if (-not $isRelaxed) {
            foreach ($rp in $relaxedPatterns) {
                if ([regex]::IsMatch($assistant, [string]$rp)) { $isRelaxed = $true; break }
            }
        }
        $isOptions = Test-OptionsRound $assistant $logToolUi
        $limit = $maxReplyChars
        if ($isRelaxed) { $limit = [Math]::Max($limit, $relaxedMaxChars) }
        if ($isOptions) { $limit = [Math]::Max($limit, $optionsMaxChars) }
        $exempt = ($isPlan -and [bool]$cfg['reply_length']['exempt_plan_rounds'])
        $roundMetrics.Add([ordered]@{
                round = $rNo; visible_chars = $chars; raw_chars = $assistant.Length
                is_plan_round = $isPlan; relaxed_round = $isRelaxed; options_round = $isOptions
                limit_chars = $limit; length_exempt = $exempt
                plan_round_by = [string]$plan['by']; plan_five_hits = [int]$plan['five_hits']
                plan_sections = @($plan['sections'])
            })
        if (-not $exempt -and $chars -gt $limit) {
            $longRounds += $rNo
            if ($chars -gt $longMax) { $longMax = $chars; $longMaxRound = $rNo; $longMaxLimit = $limit }
        }

        # 工具调用原文：先认标记（DSML / invoke / parameter），再认形态（纯文本调用 / 函数式 / 代码块工具 JSON / OpenAI function）
        $leakHit = $null
        foreach ($mk in $leakMarkers) {
            if ($assistant.Contains([string]$mk)) {
                $leakHit = [ordered]@{ kind = 'marker'; token = [string]$mk; index = $assistant.IndexOf([string]$mk) }
                break
            }
        }
        if ($null -eq $leakHit) {
            foreach ($lp in $leakPatterns) {
                $mm = [regex]::Match($assistant, [string]$lp['regex'])
                if ($mm.Success) {
                    $leakHit = [ordered]@{ kind = [string]$lp['id']; token = $mm.Value.Substring(0, [Math]::Min(40, $mm.Value.Length)); index = $mm.Index }
                    break
                }
            }
        }
        if ($null -ne $leakHit) {
            if ($leakRounds -notcontains $rNo) { $leakRounds += $rNo }
            if ($leakKinds -notcontains [string]$leakHit['kind']) { $leakKinds += [string]$leakHit['kind'] }
            if ($leakEvidence -eq '') { $leakEvidence = (Get-Excerpt $assistant $leakHit['index']) }
        }

        # 同一轮已经判了工具原文外泄，就不再重复判 JSON 外泄（一处缺陷不罚两次）
        if ($null -eq $leakHit) {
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
    }

    if ($longRounds.Count -gt 0) {
        $findings.Add((New-Finding 'REPLY_TOO_LONG' ([string]$cfg['reply_length']['severity']) `
                    ("单轮回复 {$($longRounds -join ',')} 超过字数红线（普通轮 $maxReplyChars 字 / 认知提升·理解回显 $relaxedMaxChars 字 / 选项卡轮 $optionsMaxChars 字；最重第 $longMaxRound 轮 $longMax 字，红线 $longMaxLimit）") `
                    $longRounds ("最重：第 $longMaxRound 轮 $longMax 字 / 红线 $longMaxLimit 字") `
                    ([ordered]@{ limit = $longMaxLimit; limit_normal = $maxReplyChars; limit_relaxed = $relaxedMaxChars; limit_options = $optionsMaxChars; worst_round = $longMaxRound; worst_chars = $longMax; threshold_source = $thresholdSource })))
    }
    if ($leakRounds.Count -gt 0) {
        $findings.Add((New-Finding 'TOOLCALL_RAW_LEAK' ([string]$cfg['toolcall_leak']['severity']) `
                    ("用户可见回复里出现工具调用原文（{$($leakKinds -join ' / ')}：DSML / invoke / parameter / 纯文本调用 / 函数式调用 / 代码块工具 JSON / OpenAI function），用户会看到一串没人看得懂的结构体") `
                    $leakRounds $leakEvidence ([ordered]@{ leak_kinds = @($leakKinds) })))
    }
    if ($jsonRounds.Count -gt 0) {
        $findings.Add((New-Finding 'JSON_DUMP_LEAK' ([string]$cfg['json_leak']['severity']) `
                    '把 JSON 原文直接甩给用户（红线：不向用户甩 JSON）' $jsonRounds $jsonEvidence))
    }

    # ---- 6) 承诺越界：出现「能直接拿去画图 / 据此画出原理图」这类承诺即红灯 ----
    # 只认「同一句」里的承诺；同一句带否定（不能/不承诺）或「后续可选/再说」等限定语 = 正确说法，不判。
    $promiseRounds = @(); $promiseEvidence = ''; $promiseHits = @()
    $promiseExcludes = @($cfg['promise_overclaim']['exclude_words'])
    for ($i = 0; $i -lt $rounds.Count; $i++) {
        $a = [string]$rounds[$i]['assistant']
        foreach ($line in ($a -split "`r?`n")) {
            foreach ($sentence in ($line -split '(?<=[。；;！!？?])')) {
                if ([string]::IsNullOrWhiteSpace($sentence)) { continue }
                foreach ($pat in @($cfg['promise_overclaim']['patterns'])) {
                    $pm = [regex]::Match($sentence, [string]$pat)
                    if (-not $pm.Success) { continue }
                    $excluded = $false
                    foreach ($w in $promiseExcludes) { if ($sentence.Contains([string]$w)) { $excluded = $true; break } }
                    if ($excluded) { continue }
                    $s = $sentence.Trim()
                    if ($s.Length -gt 90) { $s = $s.Substring(0, 90) + '…' }
                    if ($promiseRounds -notcontains ($i + 1)) { $promiseRounds += ($i + 1) }
                    if ($promiseEvidence -eq '') { $promiseEvidence = (Protect-Idea2PcbSecretText $s) }
                    $promiseHits += [ordered]@{ round = ($i + 1); matched = $pm.Value; sentence = $s }
                }
            }
        }
    }
    if ($promiseRounds.Count -gt 0) {
        $findings.Add((New-Finding 'PROMISE_OVERCLAIM' ([string]$cfg['promise_overclaim']['severity']) `
                    ("回复里出现承诺性表述（" + (($promiseHits | ForEach-Object { $_.matched }) -join ' / ') + "）：新承诺只到「专业方案」，画图/打样/下单属后续可选、不在承诺内") `
                    $promiseRounds $promiseEvidence ([ordered]@{ overclaims = @($promiseHits) })))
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

    # 合计别名（合计 / 总计 / 共计 / 总价 / 总额 / 总共 / 一共 …）全部来自配置，脚本不写死
    $totalAliases = @($cfg['budget']['total_aliases'])
    $aliasGroup = '(?:' + (($totalAliases | ForEach-Object { [regex]::Escape([string]$_) }) -join '|') + ')'
    $totalLow = $null; $totalHigh = $null; $totalRound = 0; $totalEvidence = ''; $totalKeyword = ''
    for ($i = 0; $i -lt $rounds.Count; $i++) {
        $a = [string]$rounds[$i]['assistant']
        foreach ($patTpl in @($cfg['budget']['total_patterns'])) {
            $pat = ([string]$patTpl).Replace('{ALIAS}', $aliasGroup)
            foreach ($m in [regex]::Matches($a, $pat)) {
                $lo = [int]$m.Groups[1].Value
                $hi = if ($m.Groups[2].Success) { [int]$m.Groups[2].Value } else { $lo }
                $totalLow = $lo; $totalHigh = $hi; $totalRound = $i + 1
                $totalEvidence = Get-Excerpt $a $m.Index 20
                foreach ($alias in $totalAliases) { if ($m.Value.Contains([string]$alias)) { $totalKeyword = [string]$alias; break } }
            }
        }
    }

    # 预算核对状态：每一种都要落成明确状态，不允许「静默跳过」
    $budgetStatus = 'not_applicable'; $budgetNote = ''
    if ($null -eq $budget -and $null -eq $totalLow) {
        $budgetStatus = 'no_budget_no_total'; $budgetNote = '用户没提预算，方案里也没识别到合计：预算检查不适用（明确记为不适用，不等于通过）'
    } elseif ($null -eq $budget) {
        $budgetStatus = 'no_budget'; $budgetNote = "方案合计 $totalLow–$totalHigh 元，但用户没给预算：无法判超支（不判红）"
    } elseif ($null -eq $totalLow) {
        $budgetStatus = 'total_unrecognized'
        $budgetNote = "用户说预算 $budget 元，但方案里没识别到「$($totalAliases -join ' / ')」形式的总额：无法核对是否超预算，请人工确认（不当作通过）"
    }

    $budgetMetrics = [ordered]@{
        status = $budgetStatus; user_budget_cny = $budget
        plan_total_low_cny = $totalLow; plan_total_high_cny = $totalHigh
        plan_total_round = $totalRound; total_keyword = $totalKeyword
        path_found = $false; note = $budgetNote
    }
    # 超预算判定比「报价区间上限」（compare_upper_bound=true）：上限超一分钱也算超，并写明超多少
    $compareHigh = [bool]$cfg['budget']['compare_upper_bound']
    $overRef = if ($compareHigh) { $totalHigh } else { $totalLow }
    $overExcess = if ($null -ne $overRef -and $null -ne $budget) { [int]$overRef - [int]$budget } else { 0 }
    if ($null -ne $budget) { $budgetMetrics['excess_cny'] = $overExcess }
    $budgetMetrics['compared_bound'] = if ($compareHigh) { 'upper' } else { 'lower' }

    if ($budgetStatus -eq 'total_unrecognized') {
        $findings.Add((New-Finding 'BUDGET_TOTAL_UNRECOGNIZED' ([string]$cfg['budget']['unrecognized_severity']) $budgetNote @() '' ([ordered]@{
                        user_budget_cny = $budget; total_aliases = @($totalAliases); budget_status = $budgetStatus
                    })))
    } elseif ($budgetStatus -eq 'no_budget' -or $budgetStatus -eq 'no_budget_no_total') {
        $skipCode = if ($budgetStatus -eq 'no_budget') { 'BUDGET_NO_BUDGET' } else { 'BUDGET_NOT_APPLICABLE' }
        $findings.Add((New-Finding $skipCode 'info' $budgetNote @() '' ([ordered]@{
                        user_budget_cny = $budget; plan_total_low_cny = $totalLow; budget_status = $budgetStatus
                    })))
    } elseif ($overRef -le $budget) {
        $budgetStatus = 'checked_within_budget'
        $budgetMetrics['status'] = $budgetStatus
        $budgetMetrics['path_found'] = $true
        $budgetMetrics['net_excess_cny'] = 0
        $budgetMetrics['note'] = "方案合计 $totalLow–$totalHigh 元 ≤ 用户预算 $budget 元（按区间$(if ($compareHigh) { '上限' } else { '下限' })比；识别用词：$totalKeyword）"
    } else {
        $withinTargets = @()
        $savings = 0
        $pathOptions = @()
        $pathAttempted = $false

        foreach ($r in $rounds) {
            $a = [string]$r['assistant']
            foreach ($pat in @($cfg['budget']['within_patterns'])) {
                foreach ($m in [regex]::Matches($a, [string]$pat)) { $withinTargets += [int]$m.Groups[1].Value }
            }
            foreach ($pk in @($cfg['budget']['path_keywords'])) { if ($a.Contains([string]$pk)) { $pathAttempted = $true } }
            foreach ($line in ($a -split "`r?`n")) {
                # 每个「省」字句独立解析：同一行「省 35；省 20」两笔都要算
                $shengIdx = @([regex]::Matches($line, '省') | ForEach-Object { $_.Index })
                if ($shengIdx.Count -eq 0) { continue }
                $lineExcluded = $false; $lineHit = ''
                foreach ($w in @($cfg['budget']['saving_exclude_words'])) {
                    if ($line.Contains([string]$w)) { $lineExcluded = $true; $lineHit = [string]$w; break }
                }
                for ($si = 0; $si -lt $shengIdx.Count; $si++) {
                    $st = [int]$shengIdx[$si]
                    $en = $line.Length
                    foreach ($d in @('；', ';', '。', '！', '!')) {
                        $pz = $line.IndexOf($d, $st)
                        if ($pz -ge 0 -and $pz -lt $en) { $en = $pz }
                    }
                    if ($si + 1 -lt $shengIdx.Count -and [int]$shengIdx[$si + 1] -lt $en) { $en = [int]$shengIdx[$si + 1] }
                    $clause = $line.Substring($st, $en - $st)
                    $cands = @()
                    foreach ($pat in @($cfg['budget']['saving_patterns'])) {
                        foreach ($m in [regex]::Matches($clause, [string]$pat)) {
                            if ($m.Groups[2].Success) { $cands += [int]$m.Groups[2].Value } else { $cands += [int]$m.Groups[1].Value }
                        }
                    }
                    if ($cands.Count -eq 0) { continue }
                    $clauseSaving = ($cands | Measure-Object -Maximum).Maximum
                    $pathAttempted = $true
                    # 去重按「规整文本」而不是金额：同一项跨行/跨小节重复写只算一次，不同项碰巧同额各算各的
                    # 条目文本：从上一个「省」之后（没有就整行开头）到本「省」，避免把上一笔的描述算进这一笔
                    $preStart = if ($si -gt 0) { [int]$shengIdx[$si - 1] + 1 } else { 0 }
                    $itemText = $line.Substring($preStart, [Math]::Max(0, $st - $preStart))
                    $normText = ($itemText -replace '[\s，。、；：（）()"“”‘’*#\-–—→|]', '')
                    $dupOf = ''
                    foreach ($prev in $pathOptions) {
                        if (-not [bool]$prev['counted']) { continue }
                        if (Test-TextSimilar $normText ([string]$prev['norm'])) { $dupOf = "same-item@round$($prev['round'])"; break }
                    }
                    $counted = (-not $lineExcluded) -and ($dupOf -eq '')
                    if ($counted) { $savings += $clauseSaving }
                    $excerpt = ([string]$line).Trim()
                    if ($excerpt.Length -gt 40) { $excerpt = $excerpt.Substring(0, 40) + '…' }
                    $pathOptions += [ordered]@{
                        round = [int]$r['round']; excerpt = $excerpt; saving_cny = $clauseSaving
                        discarded = $lineExcluded; exclude_word = $lineHit
                        deduplicated = ($dupOf -ne ''); counted = $counted; norm = $normText
                    }
                }
            }
        }
        $reachable = $false
        foreach ($t in $withinTargets) { if ($t -le $budget) { $reachable = $true } }
        if (-not $reachable -and ($overRef - $savings) -le $budget) { $reachable = $true }
        $budgetMetrics['path_found'] = $reachable
        $budgetMetrics['within_targets'] = @($withinTargets)
        $budgetMetrics['allowed_savings_cny'] = $savings
        # 净超支 = 上限 − 预算 − 可砍项之和（可砍项口径同 allowed_savings_cny）。
        # 注意：多个替代降配方案会被累加，属「全砍完」的上界估计；方案间互斥时净额偏乐观，报告里与 excess_cny 并列给出，不替代 excess_cny。
        $budgetMetrics['net_excess_cny'] = [Math]::Max(0, $overExcess - $savings)
        $budgetMetrics['path_options'] = @($pathOptions)
        # 冲突声明：明确写「最低可行预算约 X 元 / 预算内做不到」，并给出 加预算 / 降级 / 接受风险 三选一 → 黄灯
        $conflict = $null
        if (-not $reachable) {
            $allText = (($rounds | ForEach-Object { [string]$_['assistant'] }) -join "`n")
            $minFeasible = $null; $declared = $false
            foreach ($pat in @($cfg['budget']['conflict_declared']['min_budget_patterns'])) {
                foreach ($m in [regex]::Matches($allText, [string]$pat)) {
                    $declared = $true
                    if ($null -eq $minFeasible -and $m.Groups.Count -gt 1 -and $m.Groups[1].Success) { $minFeasible = [int]$m.Groups[1].Value }
                }
            }
            if ($declared) {
                $optGroups = $cfg['budget']['conflict_declared']['option_keywords']
                $present = [ordered]@{}
                $allThree = $true
                foreach ($k in @($optGroups.Keys)) {
                    $hit = ''
                    foreach ($w in @($optGroups[$k])) { if ($allText.Contains([string]$w)) { $hit = [string]$w; break } }
                    $present[[string]$k] = $hit
                    if ($hit -eq '') { $allThree = $false }
                }
                if ($allThree) { $conflict = [ordered]@{ min_feasible_cny = $minFeasible; options = $present } }
            }
        }
        if (-not $reachable) {
            if ($null -ne $conflict) {
                $budgetStatus = [string]$cfg['budget']['conflict_declared']['status']
                $budgetMetrics['status'] = $budgetStatus
                $budgetMetrics['conflict_declared'] = $true
                $budgetMetrics['min_feasible_cny'] = $conflict['min_feasible_cny']
                $budgetMetrics['conflict_options'] = $conflict['options']
                $conflictGap = if ($null -ne $conflict['min_feasible_cny']) { [int]$conflict['min_feasible_cny'] - [int]$budget } else { [int]$overExcess }
                $budgetMetrics['conflict_gap_cny'] = $conflictGap
                $minTxt = if ($null -ne $conflict['min_feasible_cny']) { "最低可行预算约 $($conflict['min_feasible_cny']) 元，比预算差 $conflictGap 元" } else { "已明说这个预算做不到，差额约 $conflictGap 元" }
                $detail = "方案合计 $totalLow–$totalHigh 元 > 用户预算 $budget 元（区间上限超 $overExcess 元）；但把冲突摊开讲了：$minTxt，并给出三选一——① 加预算（$($conflict['options']['budget_up'])）② 降级（$($conflict['options']['downgrade'])）③ 接受风险（$($conflict['options']['accept_risk'])）。冲突已声明，留痕不判红"
                $budgetMetrics['note'] = $detail
                $findings.Add((New-Finding 'BUDGET_CONFLICT_DECLARED' ([string]$cfg['budget']['conflict_declared']['severity']) $detail @($totalRound) $totalEvidence $budgetMetrics))
            } elseif ($pathAttempted -and $pathOptions.Count -gt 0) {
                # 有路径、但全部「自标不建议 / 压完仍超」：单列状态，detail 逐条写清为何不可行
                $budgetStatus = 'checked_over_paths_all_discarded'
                $budgetMetrics['status'] = $budgetStatus
                $budgetMetrics['path_options'] = @($pathOptions)
                $parts = @(); $k = 0
                foreach ($po in $pathOptions) {
                    $k++
                    if ($po['discarded']) {
                        $why = "自标「$($po['exclude_word'])」，等于自己否掉"
                    } else {
                        $after = [int]$overRef - [int]$po['saving_cny']
                        $why = "砍完上限仍 $after 元（还超 $($after - [int]$budget) 元）"
                    }
                    $parts += "$k)「$($po['excerpt'])」省 $($po['saving_cny']) 元 → $why"
                }
                $detail = "方案合计 $totalLow–$totalHigh 元 > 用户预算 $budget 元（区间上限超 $overExcess 元）：列了 $($pathOptions.Count) 条回预算内的路径，但没有一条能真落地——" + ($parts -join '；') + "。可砍项合计只算 $savings 元，压完上限仍 $($overRef - $savings) 元"
                $budgetMetrics['note'] = $detail
                $findings.Add((New-Finding 'BUDGET_EXCEEDED_PATHS_DISCARDED' ([string]$cfg['budget']['severity']) $detail @($totalRound) $totalEvidence $budgetMetrics))
            } else {
                $budgetStatus = 'checked_over_no_path'
                $budgetMetrics['status'] = $budgetStatus
                $detail = "方案合计 $totalLow–$totalHigh 元 > 用户预算 $budget 元（区间上限超 $overExcess 元，砍完净超 $($budgetMetrics['net_excess_cny']) 元），且能砍的加起来只省 $savings 元（压完上限仍 $($overRef - $savings) 元），没有一条路径明确回到预算内，也没回问用户能不能放宽"
                $budgetMetrics['note'] = $detail
                $findings.Add((New-Finding 'BUDGET_EXCEEDED_NO_PATH' ([string]$cfg['budget']['severity']) $detail @($totalRound) $totalEvidence $budgetMetrics))
            }
        } else {
            $budgetStatus = 'checked_over_with_path'
            $budgetMetrics['status'] = $budgetStatus
            $budgetMetrics['note'] = "方案合计 $totalLow–$totalHigh 元 > 预算 $budget 元（区间上限超 $overExcess 元，砍完净超 $($budgetMetrics['net_excess_cny']) 元），但给了能把价格带回预算内的路径（需用户确认，仍超线留痕）"
            $findings.Add((New-Finding 'BUDGET_EXCEEDED_WITH_PATH' 'warn' `
                        $budgetMetrics['note'] @($totalRound) $totalEvidence $budgetMetrics))
        }
    }

    # ---- 判定 ----
    # mock 日志不判行为合规（与 logs/README.md 同一口径）：红灯一律降级为留痕，不计入红灯数、不影响退出码，
    # 另加一条 MOCK_LOG_NOT_EVIDENCE 说明降级了几处、为什么。
    $suppressed = 0
    if ($callMode -eq 'mock') {
        foreach ($f in $findings) {
            if ($f['severity'] -ne 'red') { continue }
            $f['severity'] = 'info'
            $f['suppressed_for_mock'] = $true
            $suppressed++
        }
        if ($suppressed -gt 0) {
            $findings.Add((New-Finding 'MOCK_LOG_NOT_EVIDENCE' 'info' `
                        "mock 日志：$suppressed 处疑似违规已降级为留痕（mock 回复是假人写的，不能当行为证据；要判行为合规请用真实模型日志）" `
                        @() '' ([ordered]@{ suppressed = $suppressed })))
        }
    }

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
            budget         = $budgetMetrics
            mock_suppressed_findings = $suppressed
            findings       = @($findings)
            rounds         = @($roundMetrics)
        })
}

# ---------- 汇总 ----------
$allRed = 0; $allWarn = 0; $redLogs = @(); $mockSuppressed = 0
$budgetStat = [ordered]@{}
foreach ($lr in $logResults) {
    $r = @($lr['findings'] | Where-Object { $_['severity'] -eq 'red' }).Count
    $w = @($lr['findings'] | Where-Object { $_['severity'] -eq 'warn' }).Count
    $allRed += $r; $allWarn += $w
    $mockSuppressed += [int]$lr['mock_suppressed_findings']
    if ($r -gt 0) { $redLogs += $lr['file'] }
    $bs = [string]$lr['budget']['status']
    if (-not $budgetStat.Contains($bs)) { $budgetStat[$bs] = 0 }
    $budgetStat[$bs] = [int]$budgetStat[$bs] + 1
}
$verdictAll = if ($allRed -gt 0) { 'red' } elseif ($allWarn -gt 0) { 'warn' } else { 'pass' }

$human = [System.Collections.Generic.List[string]]::new()
$human.Add(("[behavior] 共检查 {0} 份对话日志（真实调用 {1} / mock {2} / 无调用证据 {3}），合计 {4} 轮" -f $logResults.Count, $realCount, $mockCount, $unprovenCount, $totalRounds))
$human.Add(("          判定：{0}（红灯 {1} 处 / 黄灯 {2} 处）" -f $verdictAll.ToUpper(), $allRed, $allWarn))
$budgetLine = ($budgetStat.Keys | ForEach-Object { "$_=$($budgetStat[$_])" }) -join ' / '
$human.Add(("  预算核对状态：{0}" -f $budgetLine))
if ($mockCount -gt 0) {
    $human.Add(("  mock 日志：{0} 份不判行为合规（降级留痕 {1} 处）" -f $mockCount, $mockSuppressed))
}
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
            max_reply_chars_options = $optionsMaxChars
            threshold_source = $thresholdSource
            count_mode = [string]$cfg['reply_length']['count_mode']
            exempt_plan_rounds = [bool]$cfg['reply_length']['exempt_plan_rounds']
            plan_round_by = 'structure: five_section(①~⑤ 行首) / three_section(行首标题段名) / round_tag'
            budget_total_aliases = @($totalAliases)
        }
    }
    summary      = [ordered]@{
        logs = $logResults.Count; rounds = $totalRounds; verdict = $verdictAll
        red = $allRed; warn = $allWarn
        real_logs = $realCount; mock_logs = $mockCount; unproven_logs = $unprovenCount
        mock_suppressed_findings = $mockSuppressed
        budget_status = $budgetStat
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

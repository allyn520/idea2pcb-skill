#requires -Version 7.0
<#
Idea2PCB · 多轮人话对话运行器（R-2 / 20 号整改清单）
=====================================================
把一段「用户输入序列」喂给需求探索提示词（默认 agent/prompts/requirement_gate.md），
逐轮调用模型、逐轮打印，并把整段对话落到 logs/chat_layman_<yyyyMMdd_HHmm>.json。

要点（对齐 20 号 R-2）：
  - 必须记录：模型名（响应里的 model，如 deepseek-flash）、时间、每轮输入输出、token 用量、prompt 文件版本（sha256）。
  - 密钥只从环境变量读（deepseek -> DEEPSEEK_API_KEY），不进命令行、不进日志；落盘前脱敏。
  - 不写「已验证」却没有日志文件 —— 每次运行（成功或失败）都会写一份日志。

用法（仓库根目录执行）：
  pwsh -NoProfile -File agent/chat_layman.ps1 `
      -Provider deepseek -Model deepseek-chat `
      -InputFile tests/chat_layman/soil_moisture_replay.txt

  # 离线自测（不联网、不需要密钥）：用 mock 回复跑通「读输入→逐轮→落日志」全流程
  pwsh -NoProfile -File agent/chat_layman.ps1 -Provider mock `
      -MockResponsesFile tests/chat_layman/mock_replies.json `
      -InputFile tests/chat_layman/soil_moisture_replay.txt -LogDir $env:TEMP\chat_layman_test

输入文件格式：每行一句用户的话（空行、以 # 开头的行跳过）。
#>
[CmdletBinding()]
param(
    [ValidateSet('deepseek', 'openai-compatible', 'pollinations', 'mock')][string]$Provider = 'deepseek',
    [string]$Model = '',
    [string]$BaseUrl = '',
    [string]$Prompt = 'agent/prompts/requirement_gate.md',
    [string]$InputFile = 'tests/chat_layman/soil_moisture_replay.txt',
    [string]$LogDir = 'logs',
    [string]$Tag = '',
    [string]$MockResponsesFile = '',
    [int]$TimeoutSec = 120,
    [double]$Temperature = 0.4,
    [int]$MaxTokens = 4000,
    [int]$MaxRetries = 2,
    [int]$MaxRounds = 0
)

$ErrorActionPreference = 'Stop'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $scriptDir 'lib_requirement_card.ps1')

$providerSpecs = @{
    'deepseek'          = @{ baseUrl = 'https://api.deepseek.com'; suffix = '/chat/completions'; defaultModel = 'deepseek-chat'; keyEnv = 'DEEPSEEK_API_KEY' }
    'openai-compatible' = @{ baseUrl = ''; suffix = '/chat/completions'; defaultModel = ''; keyEnv = 'OPENAI_API_KEY' }
    'pollinations'      = @{ baseUrl = 'https://text.pollinations.ai'; suffix = '/openai'; defaultModel = 'openai'; keyEnv = '' }
    'mock'              = @{ baseUrl = ''; suffix = ''; defaultModel = 'mock'; keyEnv = '' }
}
$spec = $providerSpecs[$Provider]
if (-not $Model) { $Model = $spec.defaultModel }

function Resolve-UserPath([string]$p) {
    if ([System.IO.Path]::IsPathRooted($p)) { return $p }
    return (Join-Path (Get-Location).Path $p)
}
function Get-ShortText([string]$s, [int]$n) {
    if ($null -eq $s) { return '' }
    if ($s.Length -le $n) { return $s }
    return $s.Substring(0, $n)
}
function Get-PromptVersion([string]$text, [string]$fallback) {
    $m = [regex]::Match($text, '(?m)^>\s*版本[:：]\s*(.+?)\s*$')
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    $h = [regex]::Match($text, '(?m)^#\s+(.+?)\s*$')
    if ($h.Success) { return $h.Groups[1].Value.Trim() }
    return $fallback
}

# P0-3：本运行器没有工具执行回路。传 tools 只会拿到 tool_calls（content 为空），
# 因此不传 tools；改为在 system 末尾声明「无工具环境」，并要求正文渲染编号选项。
$toolFallbackNote = @'
【运行环境说明】本次对话没有 AskUserQuestion 等交互选项卡工具，也无法执行工具调用。禁止输出工具调用原文、函数名或 JSON（例如 {"name":"AskUserQuestion",...}）。需要用户选择时，直接在正文渲染编号选项（如 1A / 2B），并注明「本环境无点击选项，可回复序号」。
'@

# 兜底：模型仍吐出 AskUserQuestion 的工具调用 JSON 时，就地渲染成编号选项，避免原文甩给用户。
function Convert-Idea2PcbToolCallToOptions {
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $Text }
    $s = $Text.Trim()
    if (-not ($s.StartsWith('{') -or $s.StartsWith('```'))) { return $Text }
    try { $obj = ConvertFrom-Idea2PcbModelJson $s } catch { return $Text }
    if ($obj -isnot [System.Collections.IDictionary]) { return $Text }
    $name = [string](Get-Idea2PcbMapValue $obj 'name')
    if ($name -notmatch 'AskUserQuestion') { return $Text }
    $argsObj = Get-Idea2PcbMapValue $obj 'arguments'
    if ($null -eq $argsObj) { $argsObj = Get-Idea2PcbMapValue $obj 'parameters' }
    if ($null -eq $argsObj) { $argsObj = $obj }
    $questions = Get-Idea2PcbMapValue $argsObj 'questions'
    if (($questions -isnot [System.Collections.IList]) -or ($questions.Count -lt 1)) { return $Text }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('本环境无点击选项，可回复序号（如 1A 2B）：')
    for ($qi = 0; $qi -lt $questions.Count; $qi++) {
        $q = $questions[$qi]
        if ($q -isnot [System.Collections.IDictionary]) { continue }
        $qText = [string](Get-Idea2PcbMapValue $q 'question')
        if ([string]::IsNullOrWhiteSpace($qText)) { $qText = [string](Get-Idea2PcbMapValue $q 'header') }
        if ([string]::IsNullOrWhiteSpace($qText)) { $qText = ('请选择（第 ' + ($qi + 1) + ' 题）') }
        $multi = Get-Idea2PcbMapValue $q 'multiSelect'
        $suffix = ''
        if ($multi -eq $true) { $suffix = '（可多选）' }
        $lines.Add(('{0}. {1}{2}' -f ($qi + 1), $qText, $suffix))
        $opts = Get-Idea2PcbMapValue $q 'options'
        if (($opts -is [System.Collections.IList]) -and ($opts.Count -gt 0)) {
            for ($oi = 0; $oi -lt $opts.Count; $oi++) {
                $o = $opts[$oi]
                if ($o -isnot [System.Collections.IDictionary]) { continue }
                $label = [string](Get-Idea2PcbMapValue $o 'label')
                $desc = [string](Get-Idea2PcbMapValue $o 'description')
                $letter = [string][char](65 + $oi)
                $line = '  ' + $letter + '. ' + $label
                if (-not [string]::IsNullOrWhiteSpace($desc)) { $line += ' —— ' + $desc }
                $lines.Add($line)
            }
        }
    }
    if ($lines.Count -le 1) { return $Text }
    return ($lines -join "`n")
}

$startedDt = [DateTimeOffset]::Now
$startedAt = $startedDt.ToString('yyyy-MM-ddTHH:mm:sszzz')
$sw = [System.Diagnostics.Stopwatch]::StartNew()

$commandParts = @('pwsh', '-NoProfile', '-File', 'agent/chat_layman.ps1', '-Provider', $Provider)
if ($Model) { $commandParts += @('-Model', $Model) }
if ($Provider -ne 'deepseek') { $commandParts += @('-Prompt', $Prompt) }
if ($InputFile -ne 'tests/chat_layman/soil_moisture_replay.txt') { $commandParts += @('-InputFile', $InputFile) }
if ($Tag) { $commandParts += @('-Tag', $Tag) }
$commandText = $commandParts -join ' '

$log = [ordered]@{
    run_type          = 'chat_layman'
    provider          = $Provider
    model_name        = $Model
    model_version     = ''
    model_versions_seen = @()
    started_at        = $startedAt
    finished_at       = ''
    duration_ms       = 0
    command           = $commandText
    prompt_file       = ($Prompt -replace '\\', '/')
    prompt_version    = ''
    prompt_sha256     = ''
    tool_ui           = 'n/a'
    runtime_note      = ''
    temperature       = $Temperature
    max_tokens        = $MaxTokens
    input_file        = ($InputFile -replace '\\', '/')
    input_lines       = 0
    round_count       = 0
    rounds            = @()
    total_usage       = [ordered]@{ prompt_tokens = 0; completion_tokens = 0; total_tokens = 0 }
    result            = 'fail'
    fail_reason       = ''
}

function Write-ChatLog {
    $dir = Resolve-UserPath $LogDir
    [System.IO.Directory]::CreateDirectory($dir) | Out-Null
    $stamp = $startedDt.ToString('yyyyMMdd_HHmm')
    $name = "chat_layman_${stamp}.json"
    if ($Tag) { $name = "chat_layman_${stamp}_${Tag}.json" }
    $path = Join-Path $dir $name
    if (Test-Path -LiteralPath $path) {
        $name = "chat_layman_$($startedDt.ToString('yyyyMMdd_HHmmss')).json"
        if ($Tag) { $name = "chat_layman_$($startedDt.ToString('yyyyMMdd_HHmmss'))_${Tag}.json" }
        $path = Join-Path $dir $name
    }
    $log.finished_at = [DateTimeOffset]::Now.ToString('yyyy-MM-ddTHH:mm:sszzz')
    $log.duration_ms = [int]$sw.ElapsedMilliseconds
    $text = ($log | ConvertTo-Json -Depth 20) + "`n"
    $text = Protect-Idea2PcbSecretText $text
    [System.IO.File]::WriteAllText($path, $text, [System.Text.UTF8Encoding]::new($false))
    return $path
}

function Stop-ChatRun([string]$Reason, [int]$ExitCode) {
    $log.result = 'fail'
    $log.fail_reason = Protect-Idea2PcbSecretText $Reason
    $lp = Write-ChatLog
    Write-Output "[fail] $($log.fail_reason) | log=$($lp.Replace('\', '/'))"
    exit $ExitCode
}

# ---------- 1) 读提示词 / 输入序列 ----------
$promptFull = Resolve-UserPath $Prompt
$inputFull = Resolve-UserPath $InputFile
if (-not (Test-Path -LiteralPath $promptFull -PathType Leaf)) { Stop-ChatRun "提示词文件不存在：$Prompt" 2 }
if (-not (Test-Path -LiteralPath $inputFull -PathType Leaf)) { Stop-ChatRun "输入文件不存在：$InputFile" 2 }

$promptText = [System.IO.File]::ReadAllText($promptFull, [System.Text.UTF8Encoding]::new($false))
$log.prompt_sha256 = Get-Idea2PcbSha256Text $promptText
$log.prompt_version = Get-PromptVersion $promptText '(未标注版本)'

$systemText = $promptText
if ($Provider -ne 'mock' -and $promptText.Contains('AskUserQuestion')) {
    $systemText = $promptText + "`n`n" + $toolFallbackNote
    $log.tool_ui = 'numbered-options-fallback'
    $log.runtime_note = 'no AskUserQuestion tool: render numbered options, forbid tool-call JSON'
}

$userTurns = [System.Collections.Generic.List[string]]::new()
foreach ($line in [System.IO.File]::ReadAllLines($inputFull, [System.Text.UTF8Encoding]::new($false))) {
    $t = $line.Trim()
    if ($t.Length -eq 0) { continue }
    if ($t.StartsWith('#')) { continue }
    $userTurns.Add($t)
}
if ($MaxRounds -gt 0 -and $userTurns.Count -gt $MaxRounds) { $userTurns = $userTurns.GetRange(0, $MaxRounds) }
if ($userTurns.Count -lt 1) { Stop-ChatRun '输入文件里没有可用的用户话术（每行一句，空行/# 跳过）' 2 }
$log.input_lines = $userTurns.Count

# ---------- 2) 端点 / 密钥（密钥只从环境变量读） ----------
$endpoint = ''
$apiKey = ''
if ($Provider -ne 'mock') {
    $base = $BaseUrl
    if (-not $base -and $Provider -eq 'openai-compatible' -and $env:OPENAI_BASE_URL) { $base = $env:OPENAI_BASE_URL }
    if (-not $base) { $base = $spec.baseUrl }
    if (-not $base) { Stop-ChatRun '缺少 -BaseUrl（或环境变量 OPENAI_BASE_URL）' 2 }
    if ($Provider -eq 'openai-compatible' -and $base.TrimEnd('/').EndsWith('/chat/completions')) { $endpoint = $base }
    else { $endpoint = $base.TrimEnd('/') + $spec.suffix }
    $keyEnv = $spec.keyEnv
    if ($keyEnv) { $apiKey = (([string][Environment]::GetEnvironmentVariable($keyEnv))).Trim() }
    if ($keyEnv -and -not $apiKey) { Stop-ChatRun "缺少环境变量 $keyEnv，未发起请求（密钥禁止写入仓库）" 2 }
} else {
    if (-not $MockResponsesFile) { Stop-ChatRun 'mock 模式需要 -MockResponsesFile（JSON 字符串数组，每轮一条）' 2 }
    $mockFull = Resolve-UserPath $MockResponsesFile
    if (-not (Test-Path -LiteralPath $mockFull -PathType Leaf)) { Stop-ChatRun "Mock 回复文件不存在：$MockResponsesFile" 2 }
    $mockData = ([System.IO.File]::ReadAllText($mockFull, [System.Text.UTF8Encoding]::new($false))) | ConvertFrom-Json -AsHashtable -Depth 20 -ErrorAction Stop
    $mockReplies = @()
    if ($mockData -is [System.Collections.IDictionary] -and $mockData.Contains('replies')) { $mockReplies = @($mockData['replies']) }
    elseif ($mockData -is [string]) { $mockReplies = @([string]$mockData) }
    elseif ($mockData -is [System.Collections.IList]) { $mockReplies = @($mockData) }
    else { Stop-ChatRun 'Mock 回复文件格式应为 JSON 字符串数组，或 {"replies":[...]}' 2 }
    if ($mockReplies.Count -lt 1) { Stop-ChatRun 'Mock 回复文件为空' 2 }
}

# ---------- 3) 逐轮对话 ----------
$messages = [System.Collections.Generic.List[object]]::new()
$messages.Add([ordered]@{ role = 'system'; content = $systemText })
$roundLogs = [System.Collections.Generic.List[object]]::new()
$usageTotals = [ordered]@{ prompt_tokens = 0; completion_tokens = 0; total_tokens = 0 }
$modelsSeen = [System.Collections.Generic.List[string]]::new()

for ($i = 0; $i -lt $userTurns.Count; $i++) {
    $roundNo = $i + 1
    $userText = $userTurns[$i]
    $messages.Add([ordered]@{ role = 'user'; content = $userText })

    $reply = ''
    $roundUsage = $null
    $roundModel = ''
    $roundId = ''
    $roundAt = [DateTimeOffset]::Now.ToString('yyyy-MM-ddTHH:mm:sszzz')
    $roundSw = [System.Diagnostics.Stopwatch]::StartNew()

    if ($Provider -eq 'mock') {
        $mIdx = [Math]::Min($i, $mockReplies.Count - 1)
        $reply = [string]$mockReplies[$mIdx]
        $roundModel = 'mock'
        $roundId = "mock-$roundNo"
        $roundUsage = [ordered]@{ prompt_tokens = 0; completion_tokens = 0; total_tokens = 0 }
    } else {
        $payload = [ordered]@{
            model       = $Model
            messages    = @($messages | ForEach-Object { [ordered]@{ role = $_.role; content = $_.content } })
            temperature = $Temperature
            max_tokens  = $MaxTokens
            stream      = $false
        }
        $bodyJson = $payload | ConvertTo-Json -Depth 20 -Compress
        $bodyBytes = [System.Text.UTF8Encoding]::new($false).GetBytes($bodyJson)
        $headers = @{ 'Accept' = 'application/json' }
        if ($apiKey) { $headers['Authorization'] = "Bearer $apiKey" }

        $maxAttempts = 1 + [Math]::Max(0, $MaxRetries)
        $attempt = 0
        $got = $false
        while (-not $got) {
            $attempt++
            $resp = $null
            try {
                $resp = Invoke-WebRequest -Uri $endpoint -Method Post -Headers $headers -Body $bodyBytes `
                    -ContentType 'application/json; charset=utf-8' -TimeoutSec $TimeoutSec -SkipHttpErrorCheck
            } catch {
                Stop-ChatRun ("第 $roundNo 轮 请求/解析失败：{0}: {1}" -f $_.Exception.GetType().Name, $_.Exception.Message) 1
            }
            $httpStatus = [int]$resp.StatusCode
            if ($httpStatus -lt 200 -or $httpStatus -ge 300) {
                $detail = Protect-Idea2PcbSecretText (Get-ShortText ([string]$resp.Content) 500)
                Stop-ChatRun "第 $roundNo 轮 HTTP ${httpStatus}：$detail" 1
            }
            try {
                $data = ($resp.Content | ConvertFrom-Json -AsHashtable -Depth 32 -ErrorAction Stop)
            } catch {
                Stop-ChatRun ("第 $roundNo 轮 响应不是合法 JSON：{0}" -f $_.Exception.Message) 1
            }
            $choices = Get-Idea2PcbMapValue $data 'choices'
            if (($choices -isnot [System.Collections.IList]) -or ($choices.Count -lt 1)) {
                Stop-ChatRun "第 $roundNo 轮 响应缺少 choices[0].message.content" 1
            }
            $message = Get-Idea2PcbMapValue $choices[0] 'message'
            $reply = [string](Get-Idea2PcbMapValue $message 'content')
            $roundModel = [string](Get-Idea2PcbMapValue $data 'model')
            $roundId = [string](Get-Idea2PcbMapValue $data 'id')
            $roundUsage = Get-Idea2PcbMapValue $data 'usage'
            if ([string]::IsNullOrWhiteSpace($reply)) {
                if ($attempt -lt $maxAttempts) { Start-Sleep -Milliseconds 800; continue }
                Stop-ChatRun "第 $roundNo 轮 content 为空（推理 token 占用，可调大 -MaxTokens）" 1
            }
            $got = $true
        }
    }

    $roundSw.Stop()
    $replyRaw = $reply
    $reply = Convert-Idea2PcbToolCallToOptions $reply
    $reply = Protect-Idea2PcbSecretText $reply
    $messages.Add([ordered]@{ role = 'assistant'; content = $reply })

    $promptTok = 0; $completionTok = 0; $totalTok = 0
    if ($roundUsage -is [System.Collections.IDictionary]) {
        $promptTok = [int](Get-Idea2PcbMapValue $roundUsage 'prompt_tokens')
        $completionTok = [int](Get-Idea2PcbMapValue $roundUsage 'completion_tokens')
        $totalTok = [int](Get-Idea2PcbMapValue $roundUsage 'total_tokens')
    }
    $usageTotals.prompt_tokens += $promptTok
    $usageTotals.completion_tokens += $completionTok
    $usageTotals.total_tokens += $totalTok
    if ($roundModel) { $modelsSeen.Add($roundModel) }

    $roundLogs.Add([ordered]@{
        round         = $roundNo
        at            = $roundAt
        user          = $userText
        assistant     = $reply
        model_version = $roundModel
        response_id   = $roundId
        usage         = [ordered]@{ prompt_tokens = $promptTok; completion_tokens = $completionTok; total_tokens = $totalTok }
        tool_call_rendered = ($reply -ne (Protect-Idea2PcbSecretText $replyRaw))
        duration_ms   = [int]$roundSw.ElapsedMilliseconds
    })

    Write-Output ""
    Write-Output ("==== 第 {0} 轮 · 用户 ====" -f $roundNo)
    Write-Output $userText
    Write-Output ("==== 第 {0} 轮 · AI（model={1}，tokens={2}）====" -f $roundNo, $roundModel, $totalTok)
    Write-Output $reply
}

# ---------- 4) 落日志 ----------
$log.rounds = @($roundLogs)
$log.round_count = $roundLogs.Count
$log.total_usage = $usageTotals
$log.model_versions_seen = @($modelsSeen | Select-Object -Unique)
if ($modelsSeen.Count -gt 0) { $log.model_version = $modelsSeen[$modelsSeen.Count - 1] }
$log.result = 'pass'
$log.fail_reason = ''
$lp = Write-ChatLog
Write-Output ""
Write-Output ("[pass] provider={0} model_name={1} model_version={2} rounds={3} total_tokens={4} log={5}" -f `
    $Provider, $Model, $log.model_version, $log.round_count, $usageTotals.total_tokens, ($lp.Replace('\', '/')))
exit 0
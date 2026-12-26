#requires -Version 7.0
<#
Idea2PCB agent runner — 需求闸（case1）B-04 PowerShell 版。

与 agent/run_case.py 等价（同样的日志字段与断言），无需 Python，只用 PowerShell 7 + Invoke-WebRequest。
密钥只从环境变量读取（deepseek -> DEEPSEEK_API_KEY；openai-compatible -> OPENAI_API_KEY），禁止写进仓库/日志/命令行。

用法（在仓库根目录执行）：
  pwsh -NoProfile -File agent/run_case.ps1 -Case case1 -Provider deepseek -Model deepseek-chat `
      -InputFile tests/case1_requirement/input.txt

产物：
  - 需求卡 JSON：默认 tests/case1_requirement/output_requirement_card.json
  - 运行日志：logs/model_run_<provider>_<yyyymmdd_HHmm>.json（字段对齐 logs/README.md）
#>
[CmdletBinding()]
param(
    [ValidateSet('case1')][string]$Case = 'case1',
    [ValidateSet('deepseek', 'openai-compatible', 'pollinations')][string]$Provider = 'deepseek',
    [string]$Model = '',
    [string]$BaseUrl = '',
    [string]$InputFile = 'tests/case1_requirement/input.txt',
    [string]$Prompt = 'agent/prompts/requirement_gate.md',
    [string]$Out = '',
    [string]$LogDir = 'logs',
    [int]$TimeoutSec = 120,
    [double]$Temperature = 0.2,
    [int]$MaxTokens = 6000,
    [int]$MaxRetries = 2
)

$ErrorActionPreference = 'Stop'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $scriptDir 'lib_requirement_card.ps1')

$providerSpecs = @{
    'deepseek' = @{ baseUrl = 'https://api.deepseek.com'; suffix = '/chat/completions'; defaultModel = 'deepseek-chat'; keyEnv = 'DEEPSEEK_API_KEY' }
    'openai-compatible' = @{ baseUrl = ''; suffix = '/chat/completions'; defaultModel = ''; keyEnv = 'OPENAI_API_KEY' }
    'pollinations' = @{ baseUrl = 'https://text.pollinations.ai'; suffix = '/openai'; defaultModel = 'openai'; keyEnv = '' }
}
$spec = $providerSpecs[$Provider]
$modelName = if ($Model) { $Model } else { $spec.defaultModel }
$outRel = if ($Out) { $Out } else { 'tests/case1_requirement/output_requirement_card.json' }

function Resolve-UserPath([string]$p) {
    if ([System.IO.Path]::IsPathRooted($p)) { return $p }
    return (Join-Path (Get-Location).Path $p)
}
function Get-Prefix([string]$s, [int]$n) {
    if ($null -eq $s) { return '' }
    if ($s.Length -le $n) { return $s }
    return $s.Substring(0, $n)
}
function Write-RunLog([string]$LogDirPath, [string]$ProviderName, [DateTimeOffset]$Started, $LogObject) {
    $dir = Resolve-UserPath $LogDirPath
    [System.IO.Directory]::CreateDirectory($dir) | Out-Null
    $name = "model_run_${ProviderName}_$($Started.ToString('yyyyMMdd_HHmm')).json"
    $path = Join-Path $dir $name
    if (Test-Path -LiteralPath $path) {
        $name = "model_run_${ProviderName}_$($Started.ToString('yyyyMMdd_HHmmss')).json"
        $path = Join-Path $dir $name
    }
    $text = ($LogObject | ConvertTo-Json -Depth 20) + "`n"
    [System.IO.File]::WriteAllText($path, $text, [System.Text.UTF8Encoding]::new($false))
    return $path
}

$startedDt = [DateTimeOffset]::Now
$startedAt = $startedDt.ToString('yyyy-MM-ddTHH:mm:sszzz')
$sw = [System.Diagnostics.Stopwatch]::StartNew()

$commandParts = @('pwsh', '-NoProfile', '-File', 'agent/run_case.ps1', '-Case', $Case, '-Provider', $Provider, '-Model', $modelName, '-InputFile', $InputFile)
if ($BaseUrl) { $commandParts += @('-BaseUrl', $BaseUrl) }
if ($Out) { $commandParts += @('-Out', $Out) }
if ($Prompt -ne 'agent/prompts/requirement_gate.md') { $commandParts += @('-Prompt', $Prompt) }
if ($MaxTokens -ne 6000) { $commandParts += @('-MaxTokens', $MaxTokens) }
$commandText = $commandParts -join ' '

$log = [ordered]@{
    provider       = $Provider
    model_name     = $modelName
    model_version  = ''
    started_at     = $startedAt
    duration_ms    = 0
    command        = $commandText
    input_case     = $Case
    input_digest   = ''
    output_digest  = ''
    output_path    = ''
    result         = 'fail'
    fail_reason    = ''
    input_excerpt  = ''
    output_excerpt = ''
    response_id    = ''
    usage          = $null
    api_endpoint   = ''
    raw_response   = ''
    max_tokens     = $MaxTokens
    attempts       = 0
}

function Stop-WithFail([string]$Reason, [int]$ExitCode) {
    $log.duration_ms = [int]$sw.ElapsedMilliseconds
    $log.fail_reason = Protect-Idea2PcbSecretText $Reason
    $lp = Write-RunLog $LogDir $Provider $startedDt $log
    Write-Output "[fail] $($log.fail_reason) | log=$($lp.Replace('\', '/'))"
    exit $ExitCode
}

# 1) 读取输入/提示词
$inputFull = Resolve-UserPath $InputFile
$promptFull = Resolve-UserPath $Prompt
if (-not (Test-Path -LiteralPath $inputFull -PathType Leaf)) { Stop-WithFail "输入文件不存在：$InputFile" 2 }
if (-not (Test-Path -LiteralPath $promptFull -PathType Leaf)) { Stop-WithFail "提示词模板不存在：$Prompt" 2 }

$inputText = [System.IO.File]::ReadAllText($inputFull, [System.Text.UTF8Encoding]::new($false))
$promptText = [System.IO.File]::ReadAllText($promptFull, [System.Text.UTF8Encoding]::new($false))
$log.input_digest = Get-Idea2PcbSha256Text $inputText
$log.input_excerpt = Get-Prefix $inputText 200

# 2) 端点与密钥（密钥仅从环境变量读，不落盘）
$base = $BaseUrl
if (-not $base -and $Provider -eq 'openai-compatible' -and $env:OPENAI_BASE_URL) { $base = $env:OPENAI_BASE_URL }
if (-not $base) { $base = $spec.baseUrl }
if (-not $base) { Stop-WithFail '缺少 -BaseUrl（或环境变量 OPENAI_BASE_URL）' 2 }
if ($Provider -eq 'openai-compatible' -and $base.TrimEnd('/').EndsWith('/chat/completions')) {
    $endpoint = $base
} else {
    $endpoint = $base.TrimEnd('/') + $spec.suffix
}
$log.api_endpoint = $endpoint

$keyEnv = $spec.keyEnv
$apiKey = ''
if ($keyEnv) { $apiKey = [string][Environment]::GetEnvironmentVariable($keyEnv) }
if ($apiKey) { $apiKey = $apiKey.Trim() }
if ($keyEnv -and -not $apiKey) {
    Stop-WithFail "缺少环境变量 $keyEnv，未发起请求（密钥禁止写入仓库）" 2
}

# 3) 发起 chat completion 请求（content 为空时按纪律最多重试 MaxRetries 次）
$payload = [ordered]@{
    model       = $modelName
    messages    = @(
        [ordered]@{ role = 'system'; content = $promptText },
        [ordered]@{ role = 'user'; content = $inputText }
    )
    temperature = $Temperature
    max_tokens  = $MaxTokens
    stream      = $false
}
$bodyJson = $payload | ConvertTo-Json -Depth 12 -Compress
$bodyBytes = [System.Text.UTF8Encoding]::new($false).GetBytes($bodyJson)
$headers = @{ 'Accept' = 'application/json' }
if ($apiKey) { $headers['Authorization'] = "Bearer $apiKey" }

$content = ''
$data = $null
$maxAttempts = 1 + [Math]::Max(0, $MaxRetries)
$attempt = 0
while ($true) {
    $attempt++
    $log.attempts = $attempt
    $resp = $null
    try {
        $resp = Invoke-WebRequest -Uri $endpoint -Method Post -Headers $headers -Body $bodyBytes `
            -ContentType 'application/json; charset=utf-8' -TimeoutSec $TimeoutSec -SkipHttpErrorCheck
    } catch {
        Stop-WithFail ("请求/解析失败：{0}: {1}" -f $_.Exception.GetType().Name, $_.Exception.Message) 1
    }
    $httpStatus = [int]$resp.StatusCode
    if ($httpStatus -lt 200 -or $httpStatus -ge 300) {
        $detail = Protect-Idea2PcbSecretText (Get-Prefix ([string]$resp.Content) 500)
        $log.raw_response = $detail
        Stop-WithFail "HTTP ${httpStatus}：$detail" 1
    }
    try {
        $data = ($resp.Content | ConvertFrom-Json -AsHashtable -Depth 32 -ErrorAction Stop)
    } catch {
        $log.raw_response = Protect-Idea2PcbSecretText (Get-Prefix ([string]$resp.Content) 2000)
        Stop-WithFail ("响应不是合法 JSON：{0}" -f $_.Exception.Message) 1
    }
    $choices = Get-Idea2PcbMapValue $data 'choices'
    if (($choices -isnot [System.Collections.IList]) -or ($choices.Count -lt 1)) {
        $log.raw_response = Protect-Idea2PcbSecretText (Get-Prefix ([string]$resp.Content) 2000)
        Stop-WithFail '响应缺少 choices[0].message.content' 1
    }
    $message = Get-Idea2PcbMapValue $choices[0] 'message'
    $content = [string](Get-Idea2PcbMapValue $message 'content')
    if ([string]::IsNullOrWhiteSpace($content)) {
        if ($attempt -lt $maxAttempts) { Start-Sleep -Milliseconds 800; continue }
        $log.raw_response = Protect-Idea2PcbSecretText (Get-Prefix ([string]$resp.Content) 2000)
        Stop-WithFail 'content 为空（推理 token 占用）' 1
    }
    break
}

$log.response_id = [string](Get-Idea2PcbMapValue $data 'id')
$log.model_version = [string](Get-Idea2PcbMapValue $data 'model')
$log.usage = Get-Idea2PcbMapValue $data 'usage'
$log.raw_response = Protect-Idea2PcbSecretText $content
$log.output_excerpt = Get-Prefix $content 300

# 4) 解析 + 断言（与 run_case.py 相同的规则）
try {
    $cardObj = ConvertFrom-Idea2PcbModelJson $content
    $errors = @(Test-Idea2PcbRequirementCard $cardObj)
} catch {
    $errors = @("输出不是合法需求卡 JSON：$($_.Exception.Message)")
    $cardObj = $null
}
if ($errors.Count -gt 0) {
    Stop-WithFail ("输出不合规：" + ((Get-Prefix (($errors -join '；')) 800))) 1
}

# 5) 写出需求卡与日志
$outFull = Resolve-UserPath $outRel
$outDir = Split-Path -Parent $outFull
if ($outDir) { [System.IO.Directory]::CreateDirectory($outDir) | Out-Null }
$outText = ($cardObj | ConvertTo-Json -Depth 20) + "`n"
[System.IO.File]::WriteAllText($outFull, $outText, [System.Text.UTF8Encoding]::new($false))
$log.output_path = ($outRel -replace '\\', '/')
$log.output_digest = Get-Idea2PcbSha256File $outFull
$log.result = 'pass'
$log.fail_reason = ''
$log.duration_ms = [int]$sw.ElapsedMilliseconds
$lp = Write-RunLog $LogDir $Provider $startedDt $log
Write-Output ("[pass] provider={0} model_name={1} model_version={2} duration_ms={3} out={4} log={5}" -f $Provider, $modelName, $log.model_version, $log.duration_ms, $log.output_path, ($lp.Replace('\', '/')))
exit 0
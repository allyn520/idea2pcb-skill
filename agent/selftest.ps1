#requires -Version 7.0
<#
Idea2PCB 离线自测（不需要任何 API 密钥、不联网）。
覆盖：
  1) 哈希 / JSON 提取 / 需求卡断言（正例 + 各类反例）
  2) agent/run_case.ps1 缺密钥路径端到端（不发起请求、写 fail 日志、退出码 2）
  3) tests/case1_requirement/standard_answer_*.json 标准答案（A-06）通过断言
  4) 全仓密钥形态扫描（API 密钥长串 / gho_ / 明文 Bearer）
用法（在仓库根目录执行）：
  pwsh -NoProfile -File agent/selftest.ps1
退出码 0 = 全过；非 0 = 有失败。
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot
. (Join-Path $PSScriptRoot 'lib_requirement_card.ps1')

$script:passCount = 0
$script:failCount = 0
function Assert-True {
    param($Condition, [string]$Name)
    $ok = if ($Condition -is [array]) { $Condition.Count -gt 0 } else { [bool]$Condition }
    if ($ok) {
        $script:passCount++
        Write-Output "[ok]   $Name"
    } else {
        $script:failCount++
        Write-Output "[FAIL] $Name"
    }
}

function New-ValidCard {
    return @{
        requirement_card = [ordered]@{
            goal      = '做一个能测土壤湿度的小装置，放阳台上养花用'
            items     = @(
                [ordered]@{ id = 'R1'; plain = '插电就能用'; jargon = '5V DC 输入，板载 LDO 转 3.3V'; verify_method = '检查原理图是否存在 5V 输入接口与 3.3V 稳压输出节点'; priority = 'must'; result = 'pending' },
                [ordered]@{ id = 'R2'; plain = '能连手机看干湿'; jargon = '2.4GHz WiFi（802.11 b/g/n），上报间隔 60 s'; verify_method = '上电后串口打印联网成功日志，并在手机页面看到一条湿度数据'; priority = 'should'; result = 'pending' },
                [ordered]@{ id = 'R3'; plain = '探头插土里不会坏'; jargon = '土壤湿度传感器探头工作电压 3.3V，防护等级不低于 IP67'; verify_method = '核对器件规格书中的工作电压与防护等级字段'; priority = 'must'; result = 'pending' },
                [ordered]@{ id = 'R4'; plain = '别太贵'; jargon = '整板 BOM 成本不超过 50 元，优先基础件'; verify_method = '按 BOM 汇总金额字段核对 ≤ 50 元'; priority = 'should'; result = 'pending' },
                [ordered]@{ id = 'R5'; plain = '放阳台不怕淋雨'; jargon = '外壳防护不低于 IP54，工作温度 -10℃~+50℃'; verify_method = '核对外壳与器件工作温度字段'; priority = 'nice'; result = 'pending' }
            )
            questions = @(
                [ordered]@{ q = '连手机是想用家里 WiFi 看，还是走到旁边用蓝牙看？'; why = 'WiFi 需要配网，蓝牙不需要但距离近：可选 WiFi / 蓝牙 / 两者都要' },
                [ordered]@{ q = '预算大概上限多少？'; why = '可选 30 元以内 / 50 元以内 / 100 元以内' },
                [ordered]@{ q = '除了手机看，还需要自动浇水或响铃提醒吗？'; why = '决定是否加继电器或蜂鸣器' }
            )
            confirmed    = $false
            confirmed_at = $null
        }
    }
}

# 1) 哈希：input.txt 的 sha256 与 2026-12-16 失败日志里的 input_digest 一致
$inputText = [System.IO.File]::ReadAllText((Join-Path $repoRoot 'tests/case1_requirement/input.txt'), [System.Text.UTF8Encoding]::new($false))
$digest = Get-Idea2PcbSha256Text $inputText
Assert-True ($digest -eq '5de80c0fcaeefde65fc0a21c39e4508b79d390b2108b0b92ffbf43eda80d4c65') 'input.txt sha256 与既有日志 input_digest 一致'

# 2) JSON 提取
$fenced = "说明文字`n" + '```json' + "`n" + '{"requirement_card": {"goal": "x"}}' + "`n" + '```'
$p = ConvertFrom-Idea2PcbModelJson $fenced
Assert-True ($p['requirement_card']['goal'] -eq 'x') '能从 ```json 代码块提取 JSON'
$withNoise = '模型的解释在前 {"a":1,"b":"中文"} 后面还有废话'
$p2 = ConvertFrom-Idea2PcbModelJson $withNoise
Assert-True ($p2['b'] -eq '中文') '能从前后夹杂文字中提取 JSON'

# 3) 正例
$valid = New-ValidCard
$errs = @(Test-Idea2PcbRequirementCard $valid)
Assert-True ($errs.Count -eq 0) "合法需求卡通过断言（errors=$($errs.Count)）"

$oneQ = New-ValidCard
$oneQ['requirement_card']['questions'] = @([ordered]@{ q = '只有一个追问时也要能被正确识别吗？'; why = '防止 PowerShell 把单元素数组展开成对象' })
$errsOne = @(Test-Idea2PcbRequirementCard $oneQ)
Assert-True ($errsOne.Count -eq 0) "只有 1 条 questions 的合法需求卡也能通过（errors=$($errsOne.Count)）"

function Copy-Card($c) { return ($c | ConvertTo-Json -Depth 12 | ConvertFrom-Json -AsHashtable -Depth 12) }

# 4) 反例：逐条断言必须拦住
$c = Copy-Card $valid; $c['requirement_card']['items'][0].Remove('verify_method')
Assert-True (@(Test-Idea2PcbRequirementCard $c).Count -gt 0) '反例：缺 verify_method 被拦截'

$c = Copy-Card $valid; $c['requirement_card']['items'][0]['plain'] = '加一个去耦电容'
Assert-True (@(Test-Idea2PcbRequirementCard $c) -match '术语') '反例：plain 出现术语被拦截'

$c = Copy-Card $valid; $c['requirement_card']['questions'] = @()
Assert-True (@(Test-Idea2PcbRequirementCard $c) -match 'questions') '反例：questions 为空被拦截'

$c = Copy-Card $valid; $c['requirement_card']['questions'] = @(
    @{ q = 'q1'; why = 'w1' }, @{ q = 'q2'; why = 'w2' }, @{ q = 'q3'; why = 'w3' }, @{ q = 'q4'; why = 'w4' }
)
Assert-True (@(Test-Idea2PcbRequirementCard $c) -match '最多 3 条') '反例：questions 超过 3 条被拦截'

$c = Copy-Card $valid; $c['requirement_card']['confirmed'] = $true
Assert-True (@(Test-Idea2PcbRequirementCard $c) -match 'confirmed') '反例：confirmed=true 被拦截'

$c = Copy-Card $valid; $c['requirement_card']['confirmed_at'] = '2026-12-17T00:00:00+08:00'
Assert-True (@(Test-Idea2PcbRequirementCard $c) -match 'confirmed_at') '反例：confirmed_at 非 null 被拦截'

$c = Copy-Card $valid; $c['requirement_card']['items'][0]['priority'] = 'urgent'
Assert-True (@(Test-Idea2PcbRequirementCard $c) -match 'priority') '反例：priority 非法被拦截'

$c = Copy-Card $valid; $c['requirement_card']['items'][0]['result'] = 'pass'
Assert-True (@(Test-Idea2PcbRequirementCard $c) -match 'pending') '反例：result 非 pending 被拦截'

$c = Copy-Card $valid; $c['requirement_card']['items'] = @($c['requirement_card']['items'][0], $c['requirement_card']['items'][1], $c['requirement_card']['items'][2])
Assert-True (@(Test-Idea2PcbRequirementCard $c) -match '至少 4 条') '反例：items 少于 4 条被拦截'

$c = Copy-Card $valid; $c['requirement_card']['goal'] = '  '
Assert-True (@(Test-Idea2PcbRequirementCard $c) -match 'goal') '反例：goal 为空被拦截'

# 5) run_case.ps1 缺密钥端到端（临时目录，避免污染 logs/）
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('idea2pcb_selftest_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    $oldKey = $env:DEEPSEEK_API_KEY
    $env:DEEPSEEK_API_KEY = $null
    $outFile = Join-Path $tmp 'should_not_exist.json'
    $logDir = Join-Path $tmp 'logs'
    & pwsh -NoProfile -File (Join-Path $PSScriptRoot 'run_case.ps1') -Case case1 -Provider deepseek -Model deepseek-chat `
        -InputFile 'tests/case1_requirement/input.txt' -Out $outFile -LogDir $logDir *> $null
    $exitCode = $LASTEXITCODE
    if ($null -ne $oldKey -and $oldKey -ne '') { $env:DEEPSEEK_API_KEY = $oldKey }
    $logs = @(Get-ChildItem -LiteralPath $logDir -Filter 'model_run_deepseek_*.json' -ErrorAction SilentlyContinue)
    $logOk = $false; $reasonOk = $false
    if ($logs.Count -eq 1) {
        $lj = Get-Content -LiteralPath $logs[0].FullName -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 12
        $logOk = ($lj['result'] -eq 'fail') -and ($lj['attempts'] -eq 0) -and ($lj['input_digest'] -eq $digest)
        $reasonOk = ([string]$lj['fail_reason']) -match '缺少环境变量 DEEPSEEK_API_KEY'
    }
    Assert-True ($exitCode -eq 2) "run_case.ps1 缺密钥退出码=2（实际=$exitCode）"
    Assert-True ($logOk) 'run_case.ps1 缺密钥写出 fail 日志（result=fail, attempts=0, input_digest 一致）'
    Assert-True ($reasonOk) 'run_case.ps1 缺密钥 fail_reason 写明缺少 DEEPSEEK_API_KEY'
    Assert-True (-not (Test-Path -LiteralPath $outFile)) 'run_case.ps1 缺密钥不写需求卡输出文件'
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}

# 6) A-06 标准答案需求卡（存在则校验）
foreach ($name in @('standard_answer_soil_moisture.json', 'standard_answer_watering_reminder.json')) {
    $path = Join-Path $repoRoot "tests/case1_requirement/$name"
    if (Test-Path -LiteralPath $path) {
        $obj = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 32
        $e = @(Test-Idea2PcbRequirementCard $obj)
        Assert-True ($e.Count -eq 0) "A-06 标准答案 $name 通过断言（errors=$($e.Count)）"
    } else {
        Write-Output "[skip] A-06 标准答案 $name 尚未生成"
    }
}

# 7) 全仓密钥形态扫描（排除 .git）
$tracked = & git -C $repoRoot ls-files
$keyPrefix = 's' + 'k-'
$secretPattern = $keyPrefix + '[A-Za-z0-9_-]{20,}|gho_[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{20,}|Bearer\s+[A-Za-z0-9._-]{20,}'
$hits = @()
foreach ($rel in $tracked) {
    $full = Join-Path $repoRoot $rel
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }
    if ($full -match '\.(png|jpg|jpeg|zip|eprj3)$') { continue }
    $text = [System.IO.File]::ReadAllText($full, [System.Text.UTF8Encoding]::new($false))
    if ([regex]::IsMatch($text, $secretPattern)) { $hits += $rel }
}
Assert-True ($hits.Count -eq 0) ("全仓密钥形态扫描 0 命中（实际={0} {1}）" -f $hits.Count, ($hits -join ','))

Write-Output ("[selftest] {0} passed / {1} failed" -f $script:passCount, $script:failCount)
if ($script:failCount -gt 0) { exit 1 }
exit 0
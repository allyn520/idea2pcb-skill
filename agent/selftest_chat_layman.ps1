# Idea2PCB · chat_layman.ps1 离线自测（R-2；不调用真实模型、不需要密钥、不联网）
# 只验证「读输入 → 逐轮 → 落日志」的管道、日志字段、脱敏、缺密钥失败路径。
# 用法（仓库根目录）：pwsh -NoProfile -File agent/selftest_chat_layman.ps1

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

$runner = Join-Path $repoRoot 'agent/chat_layman.ps1'
Check-True (Test-Path -LiteralPath $runner -PathType Leaf) 'R-2 runner 存在：agent/chat_layman.ps1'

$pwshCmd = Get-Command pwsh -ErrorAction SilentlyContinue
if (-not $pwshCmd) { Write-Output '[FAIL] 找不到 pwsh（PowerShell 7），无法运行子进程自测'; exit 2 }

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('chat_layman_selftest_' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmp -Force | Out-Null

try {
    # 1) mock 模式跑通 3 轮
    $inputPath = Join-Path $tmp 'input3.txt'
    $inputLines = @('# 注释行应被跳过', '', '我想做个测土壤湿度的小东西', '对，就是这样', '就这些了')
    [System.IO.File]::WriteAllLines($inputPath, [string[]]$inputLines, [System.Text.UTF8Encoding]::new($false))

    $mockPath = Join-Path $tmp 'mock.json'
    $replies = @(
        '我理解你想做的是：一个小东西。对吗？我哪里理解错了？',
        '这东西你打算放哪儿？我的建议：放阳台 —— 因为省钱。你也可以改。',
        '确认页：…… 校准状态：用户跳过。'
    )
    [System.IO.File]::WriteAllText($mockPath, ((ConvertTo-Json $replies) + "`n"), [System.Text.UTF8Encoding]::new($false))

    $logDir1 = Join-Path $tmp 'logs1'
    $out1 = & pwsh -NoProfile -File $runner -Provider mock -MockResponsesFile $mockPath -InputFile $inputPath -LogDir $logDir1 -Tag t1 2>&1
    $code1 = $LASTEXITCODE
    Check-True ($code1 -eq 0) "mock 模式退出码 0（实际 $code1）"

    $logFile1 = Get-ChildItem -LiteralPath $logDir1 -Filter 'chat_layman_*_t1.json' -ErrorAction SilentlyContinue | Select-Object -First 1
    Check-True ($null -ne $logFile1) 'mock 模式落盘 logs/chat_layman_<时间>_t1.json'
    if ($logFile1) {
        $raw1 = [System.IO.File]::ReadAllText($logFile1.FullName, [System.Text.UTF8Encoding]::new($false))
        $j1 = $raw1 | ConvertFrom-Json
        Check-True ($j1.round_count -eq 3 -and $j1.rounds.Count -eq 3) '日志记录 3 轮（round_count=3）'
        Check-True ($j1.input_lines -eq 3) '输入解析跳过 # 注释与空行（input_lines=3）'
        Check-True ($j1.rounds[0].user -eq '我想做个测土壤湿度的小东西') '第 1 轮 user 原文记录'
        Check-True ($j1.rounds[1].assistant -like '*我的建议：*') '第 2 轮 assistant 原文记录'
        Check-True ($j1.rounds[2].assistant -like '*校准状态：用户跳过*') '第 3 轮 assistant 原文记录'
        Check-True ([string]$j1.prompt_version -ne '' -and $j1.prompt_sha256.Length -eq 64) '记录 prompt 文件版本与 sha256'
        Check-True ($j1.run_type -eq 'chat_layman' -and $j1.provider -eq 'mock' -and $j1.model_version -eq 'mock') '记录 provider/model_version（mock）'
        Check-True ($j1.started_at -ne '' -and $j1.finished_at -ne '' -and $j1.rounds[0].at -ne '') '记录开始/结束/每轮时间'
        Check-True (($j1.rounds[0].PSObject.Properties.Name -contains 'usage') -and ($j1.PSObject.Properties.Name -contains 'total_usage')) '每轮与合计 token 用量字段存在'
        Check-True ($j1.command -like '*chat_layman.ps1*' -and $j1.command -notlike '*sk-*') 'command 字段可复现且不含密钥'
        Check-True ($j1.result -eq 'pass' -and $j1.fail_reason -eq '') 'result=pass / fail_reason 为空'
    }

    # 2) 脱敏：mock 回复里塞一个「s k-」形态的串（拼接构造，避免本文件命中密钥扫描）
    $fake = ('s' + 'k-') + ('A' * 24)
    $mock2 = Join-Path $tmp 'mock_secret.json'
    [System.IO.File]::WriteAllText($mock2, ((ConvertTo-Json -InputObject @('回复里混进 ' + $fake)) + "`n"), [System.Text.UTF8Encoding]::new($false))
    $logDir2 = Join-Path $tmp 'logs2'
    $out2 = & pwsh -NoProfile -File $runner -Provider mock -MockResponsesFile $mock2 -InputFile $inputPath -LogDir $logDir2 -Tag t2 -MaxRounds 1 2>&1
    $logFile2 = Get-ChildItem -LiteralPath $logDir2 -Filter 'chat_layman_*_t2.json' -ErrorAction SilentlyContinue | Select-Object -First 1
    Check-True ($null -ne $logFile2) '脱敏测试日志被写出'
    if ($logFile2) {
        $raw2 = [System.IO.File]::ReadAllText($logFile2.FullName, [System.Text.UTF8Encoding]::new($false))
        Check-True ($raw2.Contains($fake) -eq $false -and $raw2.Contains('s' + 'k-***')) '日志落盘前对密钥形态脱敏（不出现原串）'
    }

    # 2b) P0-3 无工具降级：模型仍吐 AskUserQuestion 工具调用 JSON → 必须就地渲染成编号选项，不许把 JSON 甩给用户
    $toolCall = [ordered]@{
        name      = 'AskUserQuestion'
        arguments = [ordered]@{
            questions = @(
                [ordered]@{
                    header = '缸多大'; question = '龟缸大概多大？'; multiSelect = $false
                    options = @(
                        [ordered]@{ label = '小缸 20L 内（推荐）'; description = '加热棒 50W，几十块' },
                        [ordered]@{ label = '中缸 20–60L'; description = '贵二三十块' }
                    )
                },
                [ordered]@{
                    header = '怎么供电'; question = '打算怎么供电？'
                    options = @(
                        [ordered]@{ label = '插墙电（推荐）'; description = '最省事最便宜' },
                        [ordered]@{ label = '电池'; description = '撑不住，不推荐' }
                    )
                }
            )
        }
    }
    $toolCallJson = ($toolCall | ConvertTo-Json -Depth 12 -Compress)
    $mock3 = Join-Path $tmp 'mock_toolcall.json'
    [System.IO.File]::WriteAllText($mock3, ((ConvertTo-Json -InputObject @($toolCallJson)) + "`n"), [System.Text.UTF8Encoding]::new($false))
    $logDir2b = Join-Path $tmp 'logs2b'
    $out2b = & pwsh -NoProfile -File $runner -Provider mock -MockResponsesFile $mock3 -InputFile $inputPath -LogDir $logDir2b -Tag toolcall -MaxRounds 1 2>&1
    Check-True ($LASTEXITCODE -eq 0) "P0-3 降级：mock 跑通（exit=$LASTEXITCODE）"
    $logFile2b = Get-ChildItem -LiteralPath $logDir2b -Filter 'chat_layman_*_toolcall.json' -ErrorAction SilentlyContinue | Select-Object -First 1
    Check-True ($null -ne $logFile2b) 'P0-3 降级：降级场景日志落盘'
    $j2b = $null
    $a2b = ''
    if ($logFile2b) {
        $j2b = [System.IO.File]::ReadAllText($logFile2b.FullName, [System.Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
        if ($j2b.rounds.Count -gt 0) { $a2b = [string]$j2b.rounds[0].assistant }
    }
    Check-True ($null -ne $j2b -and $j2b.rounds[0].tool_call_rendered -eq $true) 'P0-3 降级：日志逐轮标记 tool_call_rendered=true（渲染发生过）'
    Check-True ($a2b -like '*本环境无点击选项*' -and $a2b -like '*1. *' -and $a2b -like '*2. *' -and $a2b -like '*A. *' -and $a2b -like '*B. *') 'P0-3 降级：正文输出编号选项（题号 1/2 + 选项 A/B）'
    Check-True ($a2b -like '*小缸 20L 内（推荐）*' -and $a2b -like '*插墙电（推荐）*') 'P0-3 降级：原选项 label 原样保留（信息不丢）'
    Check-True (-not ($a2b.Contains('"questions"') -or $a2b.Contains('AskUserQuestion') -or $a2b.Contains('{"name"'))) 'P0-3 降级：无 JSON 原文 / 工具调用原文外泄'
    Check-True ($null -ne $j2b -and (@('n/a', 'numbered-options-fallback') -contains [string]$j2b.tool_ui)) "P0-3 降级：日志带 tool_ui 字段（实际=$($j2b.tool_ui)）"

    # 3) 缺 DEEPSEEK_API_KEY：不发请求、退出码 2、写 fail 日志
    $oldKey = $env:DEEPSEEK_API_KEY
    try {
        $env:DEEPSEEK_API_KEY = $null
        $logDir3 = Join-Path $tmp 'logs3'
        $out3 = & pwsh -NoProfile -File $runner -Provider deepseek -InputFile $inputPath -LogDir $logDir3 -Tag nokey 2>&1
        $code3 = $LASTEXITCODE
        Check-True ($code3 -eq 2) "缺密钥退出码 2（实际 $code3，未发起请求）"
        $logFile3 = Get-ChildItem -LiteralPath $logDir3 -Filter 'chat_layman_*_nokey.json' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($logFile3) {
            $j3 = [System.IO.File]::ReadAllText($logFile3.FullName, [System.Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
            Check-True ($j3.result -eq 'fail' -and $j3.fail_reason -like '*DEEPSEEK_API_KEY*') '缺密钥也写 fail 日志（fail_reason 指向环境变量）'
        } else {
            Check-True $false '缺密钥也写 fail 日志'
        }
    } finally {
        $env:DEEPSEEK_API_KEY = $oldKey
    }

    # 4) 提示词文件不存在：退出码 2 并写 fail 日志
    $logDir4 = Join-Path $tmp 'logs4'
    $out4 = & pwsh -NoProfile -File $runner -Provider mock -MockResponsesFile $mockPath -InputFile $inputPath -Prompt 'agent/prompts/no_such_prompt.md' -LogDir $logDir4 -Tag noprompt 2>&1
    Check-True ($LASTEXITCODE -eq 2) "提示词不存在退出码 2（实际 $LASTEXITCODE）"
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Output ("[selftest_chat_layman] {0} passed / {1} failed" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
exit 0
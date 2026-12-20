#requires -Version 7.0
<#
Idea2PCB 出厂报告自测（B-06 / C-05，离线，不需要密钥、不联网）。
覆盖：
  1) 用 verify/verify_result.json 生成临时 factory_report.json，schema 校验必须通过
  2) 关键字段与来源一致（工程 UUID、DRC 前后、告警 owner、签核栏、BOM hash 可复算）
  3) 逐项篡改（抽错一条），schema 校验必须报错（退出码 1）
用法（仓库根目录）：
  pwsh -NoProfile -File agent/selftest_report.ps1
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
    if ($ok) { $script:passCount++; Write-Output "[ok]   $Name" }
    else { $script:failCount++; Write-Output "[FAIL] $Name" }
}

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('idea2pcb_report_selftest_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    $reportPath = Join-Path $tmp 'factory_report.json'
    & pwsh -NoProfile -File (Join-Path $PSScriptRoot 'build_factory_report.ps1') -UserSaidContinue -Output $reportPath *> $null
    Assert-True ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $reportPath)) 'build_factory_report.ps1 生成报告成功'

    & pwsh -NoProfile -File (Join-Path $PSScriptRoot 'validate_factory_report.ps1') -Path $reportPath *> $null
    Assert-True ($LASTEXITCODE -eq 0) '生成报告通过 schema 校验'

    $vr = Get-Content -LiteralPath 'verify/verify_result.json' -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 64 -DateKind String
    $doc = Get-Content -LiteralPath $reportPath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 64 -DateKind String

    Assert-True ($doc['schema_version'] -eq '0.1.0') 'schema_version = 0.1.0'
    Assert-True ($doc['report_id'].Length -ge 8) 'report_id 长度 >= 8'
    Assert-True ($doc['project']['uuid'] -eq $vr['value']['project']['uuid']) '报告 UUID 与 verify_result 一致'
    Assert-True ($doc['requirement_checklist'].Count -ge 1) 'requirement_checklist 非空'
    $allHaveResult = (@($doc['requirement_checklist'] | Where-Object { @('pass', 'fail', 'manual_confirm', 'not_covered') -contains $_['result'] })).Count -eq $doc['requirement_checklist'].Count
    Assert-True $allHaveResult '需求清单每条都有 result 枚举'
    Assert-True ($doc['bom']['items'].Count -eq 3) 'BOM 为 3 个器件（R1/R2/C1）'
    Assert-True ($doc['bom']['items'][0]['lcsc_id'] -match '^C\d+$') 'BOM 行含合法 C 编号'
    $extDistinct = @($doc['bom']['items'] | Where-Object { $_['part_type'] -eq 'extended' } | ForEach-Object { $_['lcsc_id'] } | Sort-Object -Unique)
    Assert-True ($doc['bom']['rework_fee_cny'] -eq ($extDistinct.Count * 20)) '换料费 = 扩展件种类 × 20 可复算'

    $lines = @($doc['bom']['items'] | Sort-Object { $_['designator'] } | ForEach-Object { '{0}|{1}|{2}|{3}' -f $_['designator'], $_['lcsc_id'], $_['part_type'], $_['name'] })
    $reHash = Get-Idea2PcbSha256Text (($lines -join "`n"))
    Assert-True ($reHash -eq $doc['bom']['hash']) 'BOM hash 可由 items 复算'

    Assert-True (($doc['drc']['before']['violation_objects'] -eq 7) -and ($doc['drc']['before']['dangling_pins'] -eq 6)) 'DRC before = 7 / 6（与 verify_result 一致）'
    Assert-True (($doc['drc']['after']['violation_objects'] -eq 1) -and ($doc['drc']['after']['dangling_pins'] -eq 0)) 'DRC after = 1 / 0（与 verify_result 一致）'
    Assert-True ($doc['drc']['after']['violation_objects'] -lt $doc['drc']['before']['violation_objects']) 'DRC 违规对象数严格下降'
    Assert-True ($doc['warnings'].Count -ge 1 -and (@('platform', 'user_decision', 'tool_limit') -contains $doc['warnings'][0]['owner'])) '残留告警带 owner 且合法'
    Assert-True (([string]$doc['warnings'][0]['message']).Trim().Length -gt 0 -and ([string]$doc['warnings'][0]['handling']).Trim().Length -gt 0) '残留告警有 message 与 handling'
    $so = $doc['signoff']
    $soOk = ($null -ne $so['status']) -and ($null -ne $so['risks_accepted']) -and ($null -ne $so['signed_by']) -and ($null -ne $so['signed_at']) -and ($so['signed_by'] -eq '') -and ($so['pending_approval_by'] -eq '老板') -and ([string]$so['approval_requested_at']).Length -ge 16
    Assert-True $soOk '签核栏 4 个必填字段齐全，且为待老板签正式状态（signed_by 为空、pending_approval_by=老板）'
    Assert-True ($doc['coverage']['lcsc_coverage'] -eq 1.0 -and $doc['coverage']['basic_ratio'] -eq 1.0) 'coverage：lcsc_coverage=1 / basic_ratio=1'

    function Copy-Doc($d) { return ($d | ConvertTo-Json -Depth 32 | ConvertFrom-Json -AsHashtable -Depth 32 -DateKind String) }
    function Test-Mutant {
        param([string]$Name, [scriptblock]$Mutator)
        $m = Copy-Doc $doc
        & $Mutator $m
        $p = Join-Path $tmp ('mutant_' + [guid]::NewGuid().ToString('N') + '.json')
        [System.IO.File]::WriteAllText($p, ($m | ConvertTo-Json -Depth 32) + "`n", [System.Text.UTF8Encoding]::new($false))
        & pwsh -NoProfile -File (Join-Path $PSScriptRoot 'validate_factory_report.ps1') -Path $p *> $null
        $code = $LASTEXITCODE
        Assert-True ($code -ne 0) "$Name → 校验报错（exit=$code）"
    }

    Test-Mutant '篡改1：删除 warnings[0].owner' { param($m) $m['warnings'][0].Remove('owner') }
    Test-Mutant '篡改2：warnings[0].owner 改成非法值 boss' { param($m) $m['warnings'][0]['owner'] = 'boss' }
    Test-Mutant '篡改3：bom.items[0].lcsc_id 改成 X999' { param($m) $m['bom']['items'][0]['lcsc_id'] = 'X999' }
    Test-Mutant '篡改4：signoff.status 改成 approved' { param($m) $m['signoff']['status'] = 'approved' }
    Test-Mutant '篡改5：删除 signoff.signed_at' { param($m) $m['signoff'].Remove('signed_at') }
    Test-Mutant '篡改6：drc.after.dangling_pins 改成 -1' { param($m) $m['drc']['after']['dangling_pins'] = -1 }
    Test-Mutant '篡改7：顶层加多余字段 debug' { param($m) $m['debug'] = 1 }
    Test-Mutant '篡改8：requirement_checklist[0].result 改成 done' { param($m) $m['requirement_checklist'][0]['result'] = 'done' }
    Test-Mutant '篡改9：删除 project.uuid' { param($m) $m['project'].Remove('uuid') }
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}

Write-Output ("[selftest-report] {0} passed / {1} failed" -f $script:passCount, $script:failCount)
if ($script:failCount -gt 0) { exit 1 }
exit 0
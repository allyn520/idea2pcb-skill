#requires -Version 7.0
<#
Idea2PCB 案例 2 BOM 生成器自测（B-05，离线，不需要密钥、不联网）。
用法（仓库根目录）：
  pwsh -NoProfile -File agent/selftest_bom.ps1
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

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('idea2pcb_bom_selftest_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    $out = Join-Path $tmp 'bom.json'
    & pwsh -NoProfile -File (Join-Path $PSScriptRoot 'build_bom.ps1') -UserSaidContinue -Output $out *> $null
    Assert-True ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $out)) 'build_bom.ps1 生成成功'

    $bom = Get-Content -LiteralPath $out -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 32 -DateKind String
    $catalog = Get-Content -LiteralPath 'tests/case2_bom/parts_catalog.json' -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 32 -DateKind String
    $catMap = @{}
    foreach ($p in $catalog['parts']) { $catMap[[string]$p['lcsc_id']] = $p }

    Assert-True ($bom['options'].Count -ge 2) "至少 2 套方案（实际=$($bom['options'].Count)）"
    $allOk = $true; $allLcsc = $true; $allType = $true
    foreach ($opt in $bom['options']) {
        foreach ($it in $opt['items']) {
            if ([string]$it['lcsc_id'] -notmatch '^C\d+$') { $allLcsc = $false }
            if (@('basic', 'extended', 'unknown') -notcontains $it['part_type']) { $allType = $false }
            if (-not $catMap.ContainsKey([string]$it['lcsc_id'])) { $allOk = $false }
            else {
                $expectClass = [string]$catMap[[string]$it['lcsc_id']]['part_class']
                $expectType = if ($expectClass -match '^Basic') { 'basic' } elseif ($expectClass -match '^Extended') { 'extended' } else { 'unknown' }
                if ($it['part_type'] -ne $expectType) { $allOk = $false }
            }
        }
    }
    Assert-True $allLcsc '每行 lcsc_id 均为合法 C 编号'
    Assert-True $allType '每行 part_type ∈ {basic, extended, unknown}'
    Assert-True $allOk '每行 part_type 与目录 part_class 判定一致且 C 编号在目录内'
    $allUrl = $true
    foreach ($opt in $bom['options']) { foreach ($it in $opt['items']) { if ([string]$it['price_source_url'] -notmatch '^https://') { $allUrl = $false } } }
    Assert-True $allUrl '每行带单价/参数来源链接（price_source_url，指向 jlc-smt 商品页）'

    foreach ($opt in $bom['options']) {
        $extIds = @($opt['items'] | Where-Object { $_['part_type'] -eq 'extended' } | ForEach-Object { $_['lcsc_id'] } | Sort-Object -Unique)
        Assert-True ($opt['distinct_extended_types'] -eq $extIds.Count) "方案 $($opt['id'])：扩展件种类数与 items 复算一致"
        Assert-True ($opt['rework_fee_cny'] -eq ($extIds.Count * 20)) "方案 $($opt['id'])：换料费 = 扩展件种类×20 可复算（$($opt['rework_fee_cny'])）"
        $extRows = @($opt['items'] | Where-Object { $_['part_type'] -eq 'extended' })
        foreach ($r in $extRows) {
            $alt = [string]$r['suggest_basic_alt']
            $altOk = ($alt -match '^C\d+$') -and $catMap.ContainsKey($alt) -and ([string]$catMap[$alt]['part_class'] -match '^Basic')
            Assert-True $altOk "方案 $($opt['id'])：扩展件 $($r['lcsc_id']) 给出基础件替代 $alt（且替代件确为目录 Basic）"
        }
    }

    $optA = @($bom['options'] | Where-Object { $_['id'] -eq 'A' })[0]
    $optB = @($bom['options'] | Where-Object { $_['id'] -eq 'B' })[0]
    Assert-True ($optA['rework_fee_cny'] -eq 0 -and $optA['distinct_extended_types'] -eq 0) '方案 A 全基础件，换料费 0'
    Assert-True ($optB['rework_fee_cny'] -eq 20 -and $optB['distinct_extended_types'] -eq 1) '方案 B 含 1 种扩展件，换料费 20'
    $bExt = @($optB['items'] | Where-Object { $_.designator -eq 'R1' })[0]
    Assert-True ($bExt['part_type'] -eq 'extended' -and $bExt['suggest_basic_alt'] -eq 'C25804') '方案 B 的扩展件 R1（C98220）建议替代为 C25804'

    # 反例：引用目录外 C 编号必须报错退出
    $badDemand = Get-Content -LiteralPath 'tests/case2_bom/demand.json' -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 32 -DateKind String
    $badDemand['options'][0]['picks']['R1/R2'] = 'C999999'
    $badPath = Join-Path $tmp 'bad_demand.json'
    [System.IO.File]::WriteAllText($badPath, (($badDemand | ConvertTo-Json -Depth 20) + "`n"), [System.Text.UTF8Encoding]::new($false))
    & pwsh -NoProfile -File (Join-Path $PSScriptRoot 'build_bom.ps1') -UserSaidContinue -Demand $badPath -Output (Join-Path $tmp 'bad_out.json') *> $null
    Assert-True ($LASTEXITCODE -ne 0) "反例：选型含目录外 C 编号 C999999 时生成器报错（exit=$LASTEXITCODE）"

    $bad2 = Get-Content -LiteralPath 'tests/case2_bom/demand.json' -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 32 -DateKind String
    $bad2['options'] = @($bad2['options'][0])
    $badPath2 = Join-Path $tmp 'bad_demand2.json'
    [System.IO.File]::WriteAllText($badPath2, (($bad2 | ConvertTo-Json -Depth 20) + "`n"), [System.Text.UTF8Encoding]::new($false))
    & pwsh -NoProfile -File (Join-Path $PSScriptRoot 'build_bom.ps1') -UserSaidContinue -Demand $badPath2 -Output (Join-Path $tmp 'bad_out2.json') *> $null
    Assert-True ($LASTEXITCODE -ne 0) "反例：方案数只有 1 套时生成器报错（exit=$LASTEXITCODE）"
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}

Write-Output ("[selftest-bom] {0} passed / {1} failed" -f $script:passCount, $script:failCount)
if ($script:failCount -gt 0) { exit 1 }
exit 0
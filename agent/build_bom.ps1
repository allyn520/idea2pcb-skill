#requires -Version 7.0
<#
Idea2PCB 案例 2 BOM 生成器（B-05）。
读取真实 C 编号器件目录 parts_catalog.json + 需求/方案定义 demand.json，输出 ≥2 套 BOM 方案：
  - 每行含 designator / lcsc_id / name / spec / part_type（basic/extended/unknown，来自目录 part_class）
  - 每个方案计算：distinct_extended_types、rework_fee_cny = 扩展件种类数 × 20（可复算）
  - 扩展件给出 suggest_basic_alt（同需求行中基础件候选，且与目录参数一致）
  - 价格不编造：不输出价格字段，注明以下单页实时报价为准
R-4 闸门降级（2026-12-19）：本脚本属于「可选后续模块」——只有用户明确说「继续」（要选型 / 做成板子）才触发；
  用户没说要，就不提、不跑。没带 -UserSaidContinue 时脚本直接跳过（退出码 3，不读不写任何文件）。
用法（仓库根目录，用户说「继续」之后）：
  pwsh -NoProfile -File agent/build_bom.ps1 -UserSaidContinue
  pwsh -NoProfile -File agent/build_bom.ps1 -UserSaidContinue -Catalog tests/case2_bom/parts_catalog.json -Demand tests/case2_bom/demand.json -Output tests/case2_bom/output_bom.json
#>
[CmdletBinding()]
param(
    [switch]$UserSaidContinue,
    [string]$Catalog = 'tests/case2_bom/parts_catalog.json',
    [string]$Demand = 'tests/case2_bom/demand.json',
    [string]$Output = 'tests/case2_bom/output_bom.json'
)

$ErrorActionPreference = 'Stop'
if (-not $UserSaidContinue) {
    Write-Output '[跳过] 选型 / BOM 属于可选后续模块：只有用户明确说「继续」才触发；用户没说继续，就不提、不跑。'
    Write-Output '       用户说「继续」后，加 -UserSaidContinue 再运行。'
    exit 3
}
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot
. (Join-Path $PSScriptRoot 'lib_requirement_card.ps1')

function Resolve-Idea2PcbPath {
    param([string]$Path)
    if ([System.IO.Path]::IsPathRooted($Path)) { return $Path }
    return (Join-Path $repoRoot $Path)
}
function Read-Idea2PcbJson {
    param([string]$Path)
    $full = Resolve-Idea2PcbPath $Path
    if (-not (Test-Path -LiteralPath $full)) { throw "文件不存在：$Path" }
    return (Get-Content -LiteralPath $full -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 64 -DateKind String)
}
function ConvertTo-Idea2PcbPartType {
    param([string]$PartClass)
    if ($PartClass -match '^Basic') { return 'basic' }
    if ($PartClass -match '^Extended') { return 'extended' }
    return 'unknown'
}

$catalogObj = Read-Idea2PcbJson $Catalog
$parts = @{}
foreach ($p in $catalogObj['parts']) {
    $id = [string](Get-Idea2PcbMapValue $p 'lcsc_id')
    if ($id -notmatch '^C\d+$') { throw "目录中存在非法 lcsc_id：$id" }
    $parts[$id] = $p
}
$demandObj = Read-Idea2PcbJson $Demand
$lines = $demandObj['lines']
if (($lines -isnot [System.Collections.IList]) -or $lines.Count -lt 1) { throw 'demand.json 缺少 lines' }
$lineMap = @{}
foreach ($ln in $lines) { $lineMap[[string]$ln['key']] = $ln }

$demandOptions = $demandObj['options']
if (($demandOptions -isnot [System.Collections.IList]) -or $demandOptions.Count -lt 2) {
    throw 'BOM 生成器要求至少 2 套方案（demand.options 数量不足）'
}

$outOptions = [System.Collections.Generic.List[object]]::new()
foreach ($opt in $demandOptions) {
    $optId = [string]$opt['id']
    $picks = $opt['picks']
    $items = [System.Collections.Generic.List[object]]::new()
    foreach ($key in $lineMap.Keys) {
        $ln = $lineMap[$key]
        $pick = [string](Get-Idea2PcbMapValue $picks $key)
        if (-not $pick) { throw "方案 $optId 缺少行 $key 的选型" }
        if (-not $parts.ContainsKey($pick)) { throw "方案 $optId 选用了目录中不存在的 C 编号：$pick" }
        $part = $parts[$pick]
        $partType = ConvertTo-Idea2PcbPartType ([string](Get-Idea2PcbMapValue $part 'part_class'))
        $alt = ''
        if ($partType -eq 'extended') {
            $cands = @($ln['candidates'])
            foreach ($candId in $cands) {
                if ($candId -eq $pick) { continue }
                if (-not $parts.ContainsKey([string]$candId)) { continue }
                $cand = $parts[[string]$candId]
                $candType = ConvertTo-Idea2PcbPartType ([string](Get-Idea2PcbMapValue $cand 'part_class'))
                if ($candType -eq 'basic') {
                    $sameValue = ([string]$cand['value'] -eq [string]$ln['value'])
                    $samePackage = ([string]$cand['package'] -eq [string]$ln['package'])
                    if ($sameValue -and $samePackage) { $alt = [string]$candId; break }
                }
            }
        }
        $designators = @($ln['designators'])
        foreach ($des in $designators) {
            $row = [ordered]@{
                designator = [string]$des
                lcsc_id    = $pick
                name       = [string](Get-Idea2PcbMapValue $part 'name')
                spec       = [string](Get-Idea2PcbMapValue $part 'spec')
                part_type  = $partType
                price_source_url = [string](Get-Idea2PcbMapValue $part 'source_url')
            }
            if ($partType -eq 'extended') {
                if ($alt) {
                    $row['suggest_basic_alt'] = $alt
                } else {
                    $row['suggest_basic_alt'] = ''
                    $row['suggest_basic_alt_note'] = 'TODO: 同需求候选中未找到同参数基础件，需人工核对'
                }
            }
            $items.Add($row)
        }
    }

    $extIds = @($items | Where-Object { $_['part_type'] -eq 'extended' } | ForEach-Object { $_['lcsc_id'] } | Sort-Object -Unique)
    $fee = $extIds.Count * 20
    $withLcsc = @($items | Where-Object { $_['lcsc_id'] -match '^C\d+$' }).Count
    $basicCount = @($items | Where-Object { $_['part_type'] -eq 'basic' }).Count
    $normalized = @($items | Sort-Object { $_['designator'] } | ForEach-Object {
        '{0}|{1}|{2}|{3}' -f $_['designator'], $_['lcsc_id'], $_['part_type'], $_['name']
    })
    $hash = Get-Idea2PcbSha256Text (($normalized -join "`n"))

    $outOptions.Add([ordered]@{
        id                      = $optId
        name                    = [string](Get-Idea2PcbMapValue $opt 'name')
        reason                  = [string](Get-Idea2PcbMapValue $opt 'reason')
        items                   = $items.ToArray()
        bom_hash                = $hash
        distinct_extended_types = $extIds.Count
        extended_lcsc_ids       = $extIds
        rework_fee_cny          = $fee
        rework_fee_formula      = '扩展件种类数 × 20'
        lcsc_coverage           = [Math]::Round($withLcsc / $items.Count, 4)
        basic_ratio             = [Math]::Round($basicCount / $items.Count, 4)
        price_note              = 'TODO: 本文件不含价格；以下单页实时报价为准，不在此编造价格'
    })
}

$result = [ordered]@{
    schema_version = '0.1.0'
    generated_at   = [DateTimeOffset]::Now.ToString('yyyy-MM-ddTHH:mm:sszzz')
    project        = [string](Get-Idea2PcbMapValue $demandObj 'project')
    catalog_version = [string](Get-Idea2PcbMapValue $catalogObj 'catalog_version')
    catalog_note    = [string](Get-Idea2PcbMapValue $catalogObj 'note')
    options_count   = $outOptions.Count
    options         = $outOptions.ToArray()
}

$outFull = Resolve-Idea2PcbPath $Output
$outDir = Split-Path -Parent $outFull
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
[System.IO.File]::WriteAllText($outFull, (($result | ConvertTo-Json -Depth 20) + "`n"), [System.Text.UTF8Encoding]::new($false))
Write-Output ('[ok] bom -> {0} | options={1} | {2}' -f $Output, $outOptions.Count, (($outOptions | ForEach-Object { '{0}:fee={1},ext={2}' -f $_['id'], $_['rework_fee_cny'], $_['distinct_extended_types'] }) -join ' '))
#requires -Version 7.0
<#
Idea2PCB 出厂报告生成器（B-06 / C-05）。
从现有 verify/verify_result.json（22 步实测输出）+ 需求卡生成符合 schemas/factory_report.schema.json 的 factory_report.json。
原则：
  - 所有数值来自 verify_result.json / 需求卡；缺数据的字段不编造，用 not_covered 或 TODO 占位并写明原因。
  - 需求卡未冻结（R4 未实现）时，需求条目不得判 pass，默认全部 not_covered；可用 -ChecklistMap 显式给出映射。
R-4 闸门降级（2026-12-19）：本脚本属于「可选后续模块」——只有用户明确说「继续」（要选型 / 做成板子）才触发；
  用户没说要，就不提、不跑。没带 -UserSaidContinue 时脚本直接跳过（退出码 3，不读不写任何文件）。
用法（仓库根目录，用户说「继续」之后）：
  pwsh -NoProfile -File agent/build_factory_report.ps1 -UserSaidContinue
  pwsh -NoProfile -File agent/validate_factory_report.ps1 -Path output/factory_report.json
#>
[CmdletBinding()]
param(
    [switch]$UserSaidContinue,
    [string]$VerifyResult = 'verify/verify_result.json',
    [string]$RequirementCard = 'tests/case1_requirement/output_requirement_card.json',
    [string]$ChecklistMap = '',
    [string]$Output = 'output/factory_report.json',
    [string]$SignedBy = '',
    [string]$PendingApprovalBy = '老板',
    [string]$ReportId = '',
    [string]$GeneratedAt = '',
    [string]$EdaVersion = 'V4.1.128',
    [string]$SkillVersion = '0.1.0'
)

$ErrorActionPreference = 'Stop'
if (-not $UserSaidContinue) {
    Write-Output '[跳过] 出厂报告属于可选后续模块：只有用户明确说「继续」才触发；用户没说继续，就不提、不跑。'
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
    return (Get-Content -LiteralPath $full -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 64)
}

$vrObj = Read-Idea2PcbJson $VerifyResult
if (-not ($vrObj['ok'] -eq $true)) { throw "verify 结果 ok != true：$VerifyResult" }
$vr = $vrObj['value']
$project = $vr['project']
$uuid = [string](Get-Idea2PcbMapValue $project 'uuid')
if ([string]::IsNullOrWhiteSpace($uuid)) { throw 'verify 结果缺少 project.uuid，不能造数' }

$steps = @{}
foreach ($step in $vr['steps']) {
    $name = [string]$step['name']
    if ($name) { $steps[$name] = $step }
}

# ---------- timestamp / report_id ----------
$now = if ([string]::IsNullOrWhiteSpace($GeneratedAt)) { [DateTimeOffset]::Now } else { [DateTimeOffset]::Parse($GeneratedAt) }
$generatedAtText = $now.ToString('yyyy-MM-ddTHH:mm:sszzz')
if ([string]::IsNullOrWhiteSpace($ReportId)) {
    $rand = -join (1..4 | ForEach-Object { '0123456789abcdef'[(Get-Random -Maximum 16)] })
    $ReportId = '{0}-{1}-{2}' -f $now.ToString('yyyyMMdd-HHmmss'), $uuid.Substring(0, [Math]::Min(8, $uuid.Length)), $rand
}

# ---------- requirement_checklist ----------
$rcObj = Read-Idea2PcbJson $RequirementCard
$rc = $rcObj['requirement_card']
if ($rc -isnot [System.Collections.IDictionary]) { throw "需求卡缺少 requirement_card：$RequirementCard" }
$rcItems = Get-Idea2PcbMapValue $rc 'items'
if (($rcItems -isnot [System.Collections.IList]) -or $rcItems.Count -lt 1) { throw '需求卡 items 为空，schema 要求至少 1 条' }
$rcConfirmed = Get-Idea2PcbMapValue $rc 'confirmed'

$checklistMap = $null
if (-not [string]::IsNullOrWhiteSpace($ChecklistMap)) {
    $mObj = Read-Idea2PcbJson $ChecklistMap
    $checklistMap = Get-Idea2PcbMapValue $mObj 'items'
}

$checklist = [System.Collections.Generic.List[object]]::new()
foreach ($item in $rcItems) {
    $id = [string](Get-Idea2PcbMapValue $item 'id')
    $result = 'not_covered'
    $evidence = '未覆盖：verify_result.json 为固定原理图样例（3 个基础器件 R1/R2/C1），22 步中没有该需求的机器判定步骤'
    if ($null -ne $checklistMap) {
        foreach ($entry in $checklistMap) {
            if ([string]$entry['id'] -eq $id) {
                $result = [string]$entry['result']
                if ($entry.Contains('evidence') -and $entry['evidence']) { $evidence = [string]$entry['evidence'] }
                break
            }
        }
    } elseif ($rcConfirmed -ne $true) {
        $evidence = '需求卡未冻结（R4 未实现，confirmed=false）；verify_result.json 的 22 步也未覆盖该需求，按实记 not_covered'
    }
    $row = [ordered]@{
        id            = $id
        plain         = [string](Get-Idea2PcbMapValue $item 'plain')
        jargon        = [string](Get-Idea2PcbMapValue $item 'jargon')
        verify_method = [string](Get-Idea2PcbMapValue $item 'verify_method')
        result        = $result
        evidence      = $evidence
    }
    $checklist.Add($row)
}

# ---------- bom ----------
function ConvertTo-Idea2PcbPartType {
    param([string]$PartClass)
    if ($PartClass -match '^Basic') { return 'basic' }
    if ($PartClass -match '^Extended') { return 'extended' }
    return 'unknown'
}

$readProps = @()
foreach ($name in ($steps.Keys | Sort-Object)) {
    if ($name -like 'read_*') {
        $v = $steps[$name]['detail']['value']['value']
        $props = $v['properties']
        if ($props -is [System.Collections.IDictionary]) {
            $readProps += [pscustomobject]@{
                designator = [string](Get-Idea2PcbMapValue $v 'designator')
                supplier   = [string](Get-Idea2PcbMapValue $props 'Supplier Part')
                partClass  = [string](Get-Idea2PcbMapValue $props 'JLCPCB Part Class')
                name       = [string](Get-Idea2PcbMapValue $props 'Manufacturer Part')
                spec       = [string](Get-Idea2PcbMapValue $props 'Description')
            }
        }
    }
}

$bomItems = [System.Collections.Generic.List[object]]::new()
$seenDesignators = @{}
foreach ($b in $vr['bom']) {
    $supplier = [string](Get-Idea2PcbMapValue $b 'supplierPart')
    $partClass = [string](Get-Idea2PcbMapValue $b 'partClass')
    $matched = @($readProps | Where-Object { $_.supplier -eq $supplier })
    if ($matched.Count -eq 0) {
        throw "verify 结果的 read_* 步骤中找不到器件 $supplier，不能造数"
    }
    foreach ($rp in $matched) {
        if ($seenDesignators.ContainsKey($rp.designator)) { continue }
        $seenDesignators[$rp.designator] = $true
        $row = [ordered]@{
            designator = $rp.designator
            lcsc_id    = $supplier
            name       = if ($rp.name) { $rp.name } else { [string](Get-Idea2PcbMapValue $b 'name') }
            spec       = if ($rp.spec) { $rp.spec } else { [string](Get-Idea2PcbMapValue $b 'description') }
            part_type  = ConvertTo-Idea2PcbPartType $partClass
        }
        $bomItems.Add($row)
    }
}
if ($bomItems.Count -lt 1) { throw 'BOM 为空，schema 要求至少 1 条' }

# BOM 规范化：按 designator 字典序排序，每行 designator|lcsc_id|part_type|name，LF 连接后取 sha256
$normalizedLines = @($bomItems | Sort-Object { $_['designator'] } | ForEach-Object {
    '{0}|{1}|{2}|{3}' -f $_['designator'], $_['lcsc_id'], $_['part_type'], $_['name']
})
$bomHash = Get-Idea2PcbSha256Text ($normalizedLines -join "`n")
$extendedDistinct = @($bomItems | Where-Object { $_['part_type'] -eq 'extended' } | ForEach-Object { $_['lcsc_id'] } | Sort-Object -Unique)
$reworkFee = $extendedDistinct.Count * 20

# ---------- drc ----------
$drcStages = $vr['drc']
$selfHeal = $vr['selfHeal']
$targetCounts = @($selfHeal['targetCounts'])
$floatingCounts = @($selfHeal['floatingPinCounts'])
$drcBefore = [ordered]@{
    violation_objects = [int]$targetCounts[0]
    dangling_pins     = [int]$floatingCounts[0]
    raw_count         = [int]$drcStages[0]['count']
}
$drcAfter = [ordered]@{
    violation_objects = [int]$targetCounts[$targetCounts.Count - 1]
    dangling_pins     = [int]$floatingCounts[$floatingCounts.Count - 1]
    raw_count         = [int]$drcStages[$drcStages.Count - 1]['count']
}

# ---------- warnings（残留告警，必须带 owner） ----------
$ownerMap = @{
    'ATTRMATCHCODE' = 'platform'
    'CHECKFLOATPIN' = 'tool_limit'
}
$handlingMap = @{
    'platform'      = '记录并向平台反馈库属性不一致；不阻塞放行，签核栏提示用户知悉'
    'user_decision' = '提交用户决定是否接受，并在签核栏 risks_accepted 记录'
    'tool_limit'    = '记入 coverage.not_covered，随版本更新复测'
}
$warnings = [System.Collections.Generic.List[object]]::new()
$afterStage = $drcStages[$drcStages.Count - 1]
foreach ($w in @($afterStage['items'])) {
    $rule = [string]$w['rule']
    $targets = @($w['targets']) -join '、'
    $owner = if ($ownerMap.ContainsKey($rule)) { $ownerMap[$rule] } else { 'user_decision' }
    $warnings.Add([ordered]@{
        code     = $rule
        message  = ('DRC 残留告警：规则 {0}，对象 {1}（阶段：{2}，verify_result.drc 末段 count={3}）' -f $rule, $targets, [string]$afterStage['stage'], $drcAfter.raw_count)
        owner    = $owner
        handling = $handlingMap[$owner]
    })
}

# ---------- coverage ----------
$total = $bomItems.Count
$withLcsc = @($bomItems | Where-Object { $_.lcsc_id -match '^C\d+$' }).Count
$basicCount = @($bomItems | Where-Object { $_.part_type -eq 'basic' }).Count
$notCovered = @(
    '电源极性',
    '安规（爬电距离、隔离耐压）',
    'EMC/EMI',
    '元件降额与热设计',
    '供应链真实性（库存与价格实时变动）',
    '结构与装配干涉',
    'PCB 布局布线 / 制造文件 / 下单页核价（C-04 未开始）',
    '需求冻结流程（R4 未实现）'
)

# ---------- signoff ----------
$fabOk = [bool]$vr['gates']['fabrication']['ok']
$status = if ($fabOk) { 'conditional_pass' } else { 'reject' }
$risks = [System.Collections.Generic.List[string]]::new()
foreach ($wn in $warnings) { $risks.Add(('残留告警 {0}（{1} 归属）：{2}' -f $wn['code'], $wn['owner'], $wn['message'])) }
$risks.Add('需求卡未冻结（R4 未实现），requirement_checklist 仅为按实标注，不构成需求验收通过')
$risks.Add('本次仅覆盖原理图侧最小闭环；coverage.not_covered 列出的检查项未覆盖')

$report = [ordered]@{
    schema_version        = '0.1.0'
    report_id             = $ReportId
    generated_at          = $generatedAtText
    project               = [ordered]@{
        name          = [string](Get-Idea2PcbMapValue $project 'friendlyName')
        uuid          = $uuid
        eda_version   = $EdaVersion
        skill_version = $SkillVersion
    }
    requirement_checklist = $checklist.ToArray()
    bom                   = [ordered]@{
        items          = $bomItems.ToArray()
        hash           = $bomHash
        options_count  = 1
        rework_fee_cny = $reworkFee
    }
    drc                   = [ordered]@{
        before = $drcBefore
        after  = $drcAfter
    }
    warnings              = $warnings.ToArray()
    coverage              = [ordered]@{
        lcsc_coverage = [Math]::Round($withLcsc / $total, 4)
        basic_ratio   = [Math]::Round($basicCount / $total, 4)
        not_covered   = $notCovered
    }
    signoff               = [ordered]@{
        status               = $status
        risks_accepted       = $risks.ToArray()
        signed_by            = $SignedBy
        signed_at            = $generatedAtText
        pending_approval_by  = $PendingApprovalBy
        approval_requested_at = $generatedAtText
        note                 = ('待{0}签：签核栏已进入待审批正式状态（signed_by 为空，未由任何人签署）；{0}回复“通过 / 不通过 + 一句理由”即视为签核指令，须在 24 小时内回填 signed_by / signed_at 并按措辞更新 status；signed_at 在待签阶段记录报告生成时间。数据来源 verify/verify_result.json（22 步）与需求卡；需求卡未冻结，结果不构成需求验收。' -f $PendingApprovalBy)
    }
}

$outFull = Resolve-Idea2PcbPath $Output
$outDir = Split-Path -Parent $outFull
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
$json = $report | ConvertTo-Json -Depth 20
[System.IO.File]::WriteAllText($outFull, $json + "`n", [System.Text.UTF8Encoding]::new($false))
Write-Output ('[ok] factory_report -> {0} | report_id={1} | bom_items={2} | warnings={3} | signed_by={4}' -f $Output, $ReportId, $bomItems.Count, $warnings.Count, $SignedBy)
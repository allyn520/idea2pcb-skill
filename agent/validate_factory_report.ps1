#requires -Version 7.0
<#
Idea2PCB 出厂报告 Schema 校验器（B-06，纯 PowerShell，不依赖第三方模块）。
按 schemas/factory_report.schema.json 校验：required / additionalProperties=false / type / const / enum /
pattern / minLength / minItems / minimum / maximum / format=date-time / 本地 $defs $ref。
用法（仓库根目录）：
  pwsh -NoProfile -File agent/validate_factory_report.ps1 -Path output/factory_report.json
退出码 0 = 通过；1 = 有校验错误。
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Path,
    [string]$Schema = 'schemas/factory_report.schema.json'
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'lib_requirement_card.ps1')

function Resolve-Idea2PcbPath {
    param([string]$p)
    if ([System.IO.Path]::IsPathRooted($p)) { return $p }
    return (Join-Path $repoRoot $p)
}

$schemaFull = Resolve-Idea2PcbPath $Schema
$docFull = Resolve-Idea2PcbPath $Path
if (-not (Test-Path -LiteralPath $schemaFull)) { Write-Output "[invalid] schema 不存在：$Schema"; exit 1 }
if (-not (Test-Path -LiteralPath $docFull)) { Write-Output "[invalid] 报告不存在：$Path"; exit 1 }

$rootSchema = Get-Content -LiteralPath $schemaFull -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 64 -DateKind String
$document = Get-Content -LiteralPath $docFull -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 64 -DateKind String

$script:validationErrors = [System.Collections.Generic.List[string]]::new()

function Test-Idea2PcbIsNumber {
    param($Value)
    return (($Value -is [int]) -or ($Value -is [long]) -or ($Value -is [double]) -or ($Value -is [decimal]) -or ($Value -is [single]))
}

function Test-Idea2PcbIsInteger {
    param($Value)
    if (($Value -is [int]) -or ($Value -is [long]) -or ($Value -is [int16]) -or ($Value -is [byte])) { return $true }
    if (($Value -is [double]) -or ($Value -is [decimal])) { return ([Math]::Floor($Value) -eq $Value) }
    return $false
}

function Resolve-Idea2PcbRef {
    param($Ref)
    if ($Ref -notmatch '^#/\$defs/(.+)$') { return $null }
    $key = $Matches[1]
    $defs = Get-Idea2PcbMapValue $rootSchema '$defs'
    return (Get-Idea2PcbMapValue $defs $key)
}

function Test-Idea2PcbSchemaNode {
    param($Value, $Node, [string]$PathText)

    if ($null -eq $Node) { return }

    if (Test-Idea2PcbHasKey $Node '$ref') {
        $resolved = Resolve-Idea2PcbRef ([string]$Node['$ref'])
        if ($null -eq $resolved) {
            $script:validationErrors.Add("$PathText`: 无法解析 `$ref $($Node['$ref'])")
            return
        }
        Test-Idea2PcbSchemaNode $Value $resolved $PathText
        return
    }

    $type = [string](Get-Idea2PcbMapValue $Node 'type')
    if ($type) {
        $typeOk = switch ($type) {
            'object'  { $Value -is [System.Collections.IDictionary] }
            'array'   { ($Value -is [System.Collections.IList]) -and ($Value -isnot [string]) }
            'string'  { $Value -is [string] }
            'integer' { Test-Idea2PcbIsInteger $Value }
            'number'  { Test-Idea2PcbIsNumber $Value }
            'boolean' { $Value -is [bool] }
            'null'    { $null -eq $Value }
            default   { $true }
        }
        if (-not $typeOk) {
            $script:validationErrors.Add("$PathText`: 类型应为 $type，实际 $(if ($null -eq $Value) { 'null' } else { $Value.GetType().Name })")
            return
        }
    }

    if (Test-Idea2PcbHasKey $Node 'const') {
        $constVal = Get-Idea2PcbMapValue $Node 'const'
        if ($Value -ne $constVal) {
            $script:validationErrors.Add("$PathText`: 必须等于常量 '$constVal'，实际 '$Value'")
        }
    }

    if (Test-Idea2PcbHasKey $Node 'enum') {
        $enumVals = Get-Idea2PcbMapValue $Node 'enum'
        $found = $false
        foreach ($ev in $enumVals) { if ($Value -eq $ev) { $found = $true; break } }
        if (-not $found) {
            $script:validationErrors.Add("$PathText`: 不在枚举 [$($enumVals -join ', ')] 内，实际 '$Value'")
        }
    }

    if ($Value -is [string]) {
        if (Test-Idea2PcbHasKey $Node 'minLength') {
            $minLen = [int](Get-Idea2PcbMapValue $Node 'minLength')
            if ($Value.Length -lt $minLen) {
                $script:validationErrors.Add("$PathText`: 字符串长度 $($Value.Length) 小于 minLength=$minLen")
            }
        }
        if (Test-Idea2PcbHasKey $Node 'pattern') {
            $pat = [string](Get-Idea2PcbMapValue $Node 'pattern')
            if (-not [regex]::IsMatch($Value, $pat)) {
                $script:validationErrors.Add("$PathText`: 不匹配 pattern $pat（实际 '$Value'）")
            }
        }
        if ([string](Get-Idea2PcbMapValue $Node 'format') -eq 'date-time') {
            $dtPat = '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})$'
            if (-not [regex]::IsMatch($Value, $dtPat)) {
                $script:validationErrors.Add("$PathText`: 不是合法 date-time（实际 '$Value'）")
            }
        }
    }

    if (Test-Idea2PcbIsNumber $Value) {
        if (Test-Idea2PcbHasKey $Node 'minimum') {
            $min = [double](Get-Idea2PcbMapValue $Node 'minimum')
            if ([double]$Value -lt $min) { $script:validationErrors.Add("$PathText`: 值 $Value 小于 minimum=$min") }
        }
        if (Test-Idea2PcbHasKey $Node 'maximum') {
            $max = [double](Get-Idea2PcbMapValue $Node 'maximum')
            if ([double]$Value -gt $max) { $script:validationErrors.Add("$PathText`: 值 $Value 大于 maximum=$max") }
        }
    }

    if (($Value -is [System.Collections.IDictionary])) {
        $props = Get-Idea2PcbMapValue $Node 'properties'
        if (Test-Idea2PcbHasKey $Node 'required') {
            $required = Get-Idea2PcbMapValue $Node 'required'
            foreach ($reqKey in $required) {
                if (-not (Test-Idea2PcbHasKey $Value ([string]$reqKey))) {
                    $script:validationErrors.Add("$PathText`: 缺少必填字段 $reqKey")
                }
            }
        }
        if ($null -ne $props) {
            foreach ($k in $Value.Keys) {
                if (-not (Test-Idea2PcbHasKey $props ([string]$k))) {
                    if ((Test-Idea2PcbHasKey $Node 'additionalProperties') -and ((Get-Idea2PcbMapValue $Node 'additionalProperties') -eq $false)) {
                        $script:validationErrors.Add("$PathText`: 不允许的额外字段 $k")
                    }
                } else {
                    Test-Idea2PcbSchemaNode $Value[$k] (Get-Idea2PcbMapValue $props ([string]$k)) "$PathText.$k"
                }
            }
        }
    }

    if (($Value -is [System.Collections.IList]) -and ($Value -isnot [string])) {
        if (Test-Idea2PcbHasKey $Node 'minItems') {
            $minItems = [int](Get-Idea2PcbMapValue $Node 'minItems')
            if ($Value.Count -lt $minItems) {
                $script:validationErrors.Add("$PathText`: 数组长度 $($Value.Count) 小于 minItems=$minItems")
            }
        }
        $itemSchema = Get-Idea2PcbMapValue $Node 'items'
        if ($null -ne $itemSchema) {
            for ($i = 0; $i -lt $Value.Count; $i++) {
                Test-Idea2PcbSchemaNode $Value[$i] $itemSchema "$PathText[$i]"
            }
        }
    }
}

Test-Idea2PcbSchemaNode $document $rootSchema '$'

if ($script:validationErrors.Count -gt 0) {
    Write-Output ("[invalid] {0} 有 {1} 个 schema 校验错误：" -f $Path, $script:validationErrors.Count)
    foreach ($e in $script:validationErrors) { Write-Output "  - $e" }
    exit 1
}
Write-Output ("[valid] {0} 通过 {1} 校验" -f $Path, $Schema)
exit 0
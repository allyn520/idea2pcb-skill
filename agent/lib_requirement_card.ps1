# Idea2PCB 需求卡校验公共函数（PowerShell 版，与 agent/run_case.py 的 validate_requirement_card 等价）
# 被 agent/run_case.ps1 与 agent/selftest.ps1 点源引用；不依赖任何外部模块。

$script:Idea2PcbForbiddenPlainTerms = @('阻抗', '去耦', '上拉', '下拉', '封装', 'ESR')

function Get-Idea2PcbSha256Text {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)
    $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($Text)
    $hash = [System.Security.Cryptography.SHA256]::HashData($bytes)
    return ([System.BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
}

function Get-Idea2PcbSha256File {
    param([Parameter(Mandatory = $true)][string]$Path)
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $hash = [System.Security.Cryptography.SHA256]::HashData($bytes)
    return ([System.BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
}

function Get-Idea2PcbMapValue {
    param($Map, [string]$Key)
    $v = $null
    if ($null -eq $Map) { return $null }
    if ($Map -is [System.Collections.IDictionary]) {
        if ($Map.Contains($Key)) { $v = $Map[$Key] } else { return $null }
    } else {
        $prop = $Map.PSObject.Properties[$Key]
        if ($null -eq $prop) { return $null }
        $v = $prop.Value
    }
    # PowerShell 函数返回数组时会被管道展开；用一元逗号原样保留数组（单条 questions 时很关键）
    if (($v -is [System.Collections.IList]) -and ($v -isnot [string])) { return ,$v }
    return $v
}

function Test-Idea2PcbHasKey {
    param($Map, [string]$Key)
    if ($null -eq $Map) { return $false }
    if ($Map -is [System.Collections.IDictionary]) { return [bool]$Map.Contains($Key) }
    return ($null -ne $Map.PSObject.Properties[$Key])
}

function Test-Idea2PcbNonEmptyString {
    param($Value)
    return (($Value -is [string]) -and ($Value.Trim().Length -gt 0))
}

function ConvertFrom-Idea2PcbModelJson {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)
    $s = $Text.Trim()
    $m = [regex]::Match($s, '```(?:json)?\s*(.*?)```', [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if ($m.Success) { $s = $m.Groups[1].Value.Trim() }
    try {
        return ($s | ConvertFrom-Json -AsHashtable -Depth 32 -ErrorAction Stop)
    } catch { }
    $start = $s.IndexOf('{')
    $end = $s.LastIndexOf('}')
    if ($start -ge 0 -and $end -gt $start) {
        $candidate = $s.Substring($start, $end - $start + 1)
        try {
            return ($candidate | ConvertFrom-Json -AsHashtable -Depth 32 -ErrorAction Stop)
        } catch { }
    }
    throw '响应文本不是合法 JSON'
}

function Test-Idea2PcbRequirementCard {
    param($Object)
    $errors = [System.Collections.Generic.List[string]]::new()

    if ($Object -isnot [System.Collections.IDictionary]) {
        $errors.Add('顶层不是 JSON 对象')
        return $errors.ToArray()
    }
    $card = Get-Idea2PcbMapValue $Object 'requirement_card'
    if ($card -isnot [System.Collections.IDictionary]) {
        $errors.Add('缺少 requirement_card 对象')
        return $errors.ToArray()
    }

    foreach ($key in @('goal', 'items', 'questions', 'confirmed')) {
        if (-not (Test-Idea2PcbHasKey $card $key)) { $errors.Add("requirement_card 缺少字段 $key") }
    }
    $goal = Get-Idea2PcbMapValue $card 'goal'
    if (-not (Test-Idea2PcbNonEmptyString $goal)) { $errors.Add('goal 为空') }

    $items = Get-Idea2PcbMapValue $card 'items'
    if (($items -isnot [System.Collections.IList]) -or ($items.Count -lt 4)) {
        $errors.Add('items 必须为数组且至少 4 条')
    } else {
        for ($i = 0; $i -lt $items.Count; $i++) {
            $item = $items[$i]
            if ($item -isnot [System.Collections.IDictionary]) {
                $errors.Add("items[$i] 不是对象")
                continue
            }
            foreach ($key in @('id', 'plain', 'jargon', 'verify_method', 'priority', 'result')) {
                $v = Get-Idea2PcbMapValue $item $key
                if ($v -isnot [string] -or $v.Trim().Length -eq 0) {
                    $errors.Add("items[$i] 缺少非空字段 $key")
                }
            }
            $priority = Get-Idea2PcbMapValue $item 'priority'
            if (@('must', 'should', 'nice') -notcontains $priority) {
                $errors.Add("items[$i].priority 非法：$priority")
            }
            $result = Get-Idea2PcbMapValue $item 'result'
            if ($result -ne 'pending') { $errors.Add("items[$i].result 应为 pending") }
            $plain = [string](Get-Idea2PcbMapValue $item 'plain')
            foreach ($term in $script:Idea2PcbForbiddenPlainTerms) {
                if ($plain.IndexOf($term, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                    $errors.Add("items[$i].plain 出现了术语 '$term'")
                }
            }
        }
    }

    $questions = Get-Idea2PcbMapValue $card 'questions'
    if (($questions -isnot [System.Collections.IList]) -or ($questions.Count -lt 1)) {
        $errors.Add('questions 必须是非空数组（输入含歧义时必须追问）')
    } else {
        if ($questions.Count -gt 3) { $errors.Add('questions 一次最多 3 条') }
        for ($i = 0; $i -lt $questions.Count; $i++) {
            $q = $questions[$i]
            if ($q -isnot [System.Collections.IDictionary]) {
                $errors.Add("questions[$i] 需要非空 q 与 why")
                continue
            }
            if (-not (Test-Idea2PcbNonEmptyString (Get-Idea2PcbMapValue $q 'q')) -or
                -not (Test-Idea2PcbNonEmptyString (Get-Idea2PcbMapValue $q 'why'))) {
                $errors.Add("questions[$i] 需要非空 q 与 why")
            }
        }
    }

    $confirmed = Get-Idea2PcbMapValue $card 'confirmed'
    if (-not (($confirmed -is [bool]) -and ($confirmed -eq $false))) {
        $errors.Add('questions 非空时 confirmed 必须为 false')
    }
    $confirmedAt = Get-Idea2PcbMapValue $card 'confirmed_at'
    if ($null -ne $confirmedAt) { $errors.Add('未确认时 confirmed_at 必须为 null') }

    return $errors.ToArray()
}

function Protect-Idea2PcbSecretText {
    param([AllowEmptyString()][string]$Text)
    if ($null -eq $Text) { return '' }
    $keyPrefix = 's' + 'k-'
    return ($Text -replace ($keyPrefix + '[A-Za-z0-9_-]{8,}'), ($keyPrefix + '***') -replace 'Bearer\s+[A-Za-z0-9._-]{8,}', 'Bearer ***')
}
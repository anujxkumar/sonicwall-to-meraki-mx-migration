<#
.SYNOPSIS
    Decodes a SonicWall settings export (.exp) into readable CSV files.

.DESCRIPTION
    A SonicOS .exp export is a Base64-encoded, URL-encoded list of key=value pairs joined by '&'.
    This script decodes it, writes every setting to all-settings.csv, and pivots the indexed keys
    it recognises (address objects, NAT policies, access rules) into one row per object.

    Key names differ between SonicOS versions. If a pivot file comes out empty, search
    all-settings.csv (e.g. Import-Csv ... | Where-Object Key -like 'natPolicy*') and adjust the
    prefixes below. Always confirm the result against the SonicWall GUI.

    Pre-shared keys and password fields are masked in the output.

.PARAMETER Path
    The .exp file.

.PARAMETER OutDir
    Output folder. Default .\sonicwall-export

.EXAMPLE
    .\Convert-SonicWallExp.ps1 -Path .\sonicwall.exp -OutDir .\sw-export
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Path,
    [string] $OutDir = '.\sonicwall-export'
)

Add-Type -AssemblyName System.Web
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

$raw = (Get-Content -Path $Path -Raw).Trim()
try {
    $decoded = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($raw))
} catch {
    throw 'File is not Base64. It may be an encrypted export or a different format; re-export without encryption.'
}

$pairs = foreach ($item in $decoded -split '&') {
    if (-not $item) { continue }
    $k, $v = $item -split '=', 2
    $key = [Web.HttpUtility]::UrlDecode($k)
    $val = [Web.HttpUtility]::UrlDecode($v)
    if ($key -match '(?i)secret|psk|passw|sharedkey|presharedkey') { $val = '***masked***' }
    [pscustomobject]@{ Key = $key; Value = $val }
}
$pairs | Export-Csv (Join-Path $OutDir 'all-settings.csv') -NoTypeInformation
"Decoded $($pairs.Count) settings -> $OutDir\all-settings.csv"

# Pivot keys of the form <prefix><Field>_<index> into one object per index
function Convert-Indexed([string] $Prefix, [string] $FileName) {
    $rows = @{}
    foreach ($p in $pairs | Where-Object { $_.Key -like "$Prefix*" }) {
        if ($p.Key -match "^$([regex]::Escape($Prefix))(?<field>[A-Za-z0-9]+)_(?<idx>\d+)$") {
            $i = [int]$Matches.idx
            if (-not $rows.ContainsKey($i)) { $rows[$i] = [ordered]@{ Index = $i } }
            $rows[$i][$Matches.field] = $p.Value
        }
    }
    if ($rows.Count) {
        $objs = $rows.Keys | Sort-Object | ForEach-Object { [pscustomobject]$rows[$_] }
        # union of all columns so Export-Csv keeps every field
        $cols = $objs | ForEach-Object { $_.PSObject.Properties.Name } | Select-Object -Unique
        $objs | Select-Object $cols | Export-Csv (Join-Path $OutDir $FileName) -NoTypeInformation
        "{0,-20} {1} rows -> {2}" -f $Prefix, $rows.Count, $FileName
    } else {
        "{0,-20} no keys found (check all-settings.csv)" -f $Prefix
    }
}

Convert-Indexed -Prefix 'addrObj'   -FileName 'address-objects.csv'
Convert-Indexed -Prefix 'svcObj'    -FileName 'service-objects.csv'
Convert-Indexed -Prefix 'natPolicy' -FileName 'nat-policies.csv'
Convert-Indexed -Prefix 'policy'    -FileName 'access-rules.csv'
Convert-Indexed -Prefix 'iface'     -FileName 'interfaces.csv'

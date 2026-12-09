<#
.SYNOPSIS
    Exports a Meraki MX network's configuration to JSON files using the Dashboard API v1.

.DESCRIPTION
    Read-only. Saves VLANs (incl. DHCP reservations), L3 firewall rules, port forwarding,
    1:1 and 1:Many NAT, static routes, site-to-site VPN settings and the organisation's
    non-Meraki VPN peers (pre-shared keys masked). Use before and after a cut-over as the
    change record.

.PARAMETER OrgName
    Organisation name as shown in the dashboard.

.PARAMETER NetworkName
    Network name containing the MX.

.PARAMETER OutDir
    Output folder. Default .\mx-export

.EXAMPLE
    $env:MERAKI_API_KEY = '<key>'
    .\Export-MerakiMxConfig.ps1 -OrgName 'Contoso' -NetworkName 'Site-A' -OutDir .\mx-after-cutover

.NOTES
    Needs an API key from a dashboard admin (read-only is enough), in $env:MERAKI_API_KEY.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $OrgName,
    [Parameter(Mandatory)] [string] $NetworkName,
    [string] $OutDir = '.\mx-export'
)

if (-not $env:MERAKI_API_KEY) { throw 'Set $env:MERAKI_API_KEY first.' }
$base = 'https://api.meraki.com/api/v1'
$headers = @{ Authorization = "Bearer $($env:MERAKI_API_KEY)"; Accept = 'application/json' }

function Get-Meraki([string] $Uri) {
    for ($try = 1; $try -le 3; $try++) {
        try { return Invoke-RestMethod -Uri "$base$Uri" -Headers $headers -Method Get -ErrorAction Stop }
        catch {
            $code = $_.Exception.Response.StatusCode.value__
            if ($code -eq 429) { Start-Sleep -Seconds (2 * $try); continue }   # rate limited
            Write-Warning "$Uri -> HTTP $code"; return $null
        }
    }
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

$org = Get-Meraki '/organizations' | Where-Object name -eq $OrgName
if (-not $org) { throw "Organisation '$OrgName' not found for this API key." }
$net = Get-Meraki "/organizations/$($org.id)/networks?perPage=1000" | Where-Object name -eq $NetworkName
if (-not $net) { throw "Network '$NetworkName' not found in '$OrgName'." }

$items = [ordered]@{
    'vlans'                 = "/networks/$($net.id)/appliance/vlans"
    'l3-firewall-rules'     = "/networks/$($net.id)/appliance/firewall/l3FirewallRules"
    'port-forwarding-rules' = "/networks/$($net.id)/appliance/firewall/portForwardingRules"
    'one-to-one-nat'        = "/networks/$($net.id)/appliance/firewall/oneToOneNatRules"
    'one-to-many-nat'       = "/networks/$($net.id)/appliance/firewall/oneToManyNatRules"
    'static-routes'         = "/networks/$($net.id)/appliance/staticRoutes"
    'site-to-site-vpn'      = "/networks/$($net.id)/appliance/vpn/siteToSiteVpn"
}

foreach ($name in $items.Keys) {
    $data = Get-Meraki $items[$name]
    if ($null -ne $data) {
        $data | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $OutDir "$name.json")
        "saved $name.json"
    }
}

$peers = Get-Meraki "/organizations/$($org.id)/appliance/vpn/thirdPartyVPNPeers"
if ($peers) {
    foreach ($p in $peers.peers) { if ($p.secret) { $p.secret = '***masked***' } }
    $peers | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $OutDir 'third-party-vpn-peers.json')
    'saved third-party-vpn-peers.json (secrets masked)'
}
"Done -> $OutDir"

# SonicWall → Cisco Meraki MX firewall replacement

> **Use this when:** a SonicWall (TZ/NSa) at a site is being replaced by a Meraki MX (e.g. MX75), and its zones, DHCP, access rules, NAT policies and site-to-site VPNs have to be rebuilt in the Meraki dashboard, usually in one evening cut-over.
> **Platforms:** SonicOS 6.5/7 (source), Meraki MX (MX 18.x+ firmware), Meraki MS switches or third-party cores (e.g. Nexus vPC pair) · **Effort:** 1–2 days build + 2–4 h cut-over · **Risk:** Medium–High (inbound NAT and third-party VPNs)
>
> **Try it:** [Interactive simulation: SonicWall to Meraki MX cutover](https://anujxkumar.github.io/firewall.html), practise the console steps in a safe, modelled environment.

> [!NOTE]
> **In plain words:** Replacing an office firewall means rebuilding all of its settings in the new one: networks, rules, port forwards and VPNs. This guide translates a SonicWall's setup into Meraki MX settings and does the swap in one evening, with the old box kept ready as a fallback.
>
> **Who it helps:** Anyone replacing a SonicWall with Meraki.  
> **What you end up with:** The site running on Meraki with the same services, and a tested way back.  
> **Real-world size:** 1–2 days to build, plus 2–4 hours for the switch-over.

**At a glance**

```mermaid
flowchart LR
  A["SonicWall config:<br/>zones, DHCP, NAT, VPN"] --> B["Map to<br/>Meraki MX"]
  B --> C["Stage MX<br/>in dashboard"]
  C --> D["Cutover window"]
  D --> E["Test and<br/>sign off"]
  D -. "rollback" .-> A
```

## See it in action

[![SonicWall to Meraki firewall cutover simulation](https://anujxkumar.github.io/assets/shot-firewall-brief.jpg)](https://anujxkumar.github.io/firewall.html)

*SonicWall to Meraki firewall cutover simulation. The simulation uses a fictional company (Contoso) and runs in your browser. [Try it yourself](https://anujxkumar.github.io/firewall.html) (free, no sign-up).*

## Contents
- [Repository contents](#repository-contents)
- [1. Overview & scope](#1-overview--scope)
- [2. Review / discovery](#2-review--discovery)
- [3. Planning](#3-planning)
- [4. Deployment / configuration](#4-deployment--configuration)
- [5. Validation & testing](#5-validation--testing)
- [6. Rollback](#6-rollback)
- [7. Findings & exceptions](#7-findings--exceptions)
- [8. Lessons learned](#8-lessons-learned)
- [9. Close-out](#9-close-out)
- [References](#references)

## Repository contents
| Path | What it is | Used in |
|---|---|---|
| [`scripts/Convert-SonicWallExp.ps1`](scripts/Convert-SonicWallExp.ps1) | Decodes a SonicWall `.exp` settings export into a searchable key/value CSV and pulls out address objects, NAT policies and access rules where the keys are recognised | [2. Review](#2-review--discovery) |
| [`scripts/Export-MerakiMxConfig.ps1`](scripts/Export-MerakiMxConfig.ps1) | Exports the MX config (VLANs, DHCP reservations, L3 rules, port forwards, 1:1 NAT, static routes, third-party VPN peers) to JSON via the Dashboard API, before and after cut-over | [4. Deployment](#phase-7--export-and-compare), [9. Close-out](#9-close-out) |
| [`docs/sonicwall-to-meraki-mapping.md`](docs/sonicwall-to-meraki-mapping.md) | Where each SonicWall feature lives in Meraki, and what has no direct equivalent | [3. Planning](#3-planning) |
| [`docs/uplinks-and-core-switches.md`](docs/uplinks-and-core-switches.md) | Connecting the MX to a redundant core (vPC/LACP vs single uplink vs warm spare) | [Phase 1](#phase-1--network-and-uplinks) |
| [`templates/cutover-checklist.md`](templates/cutover-checklist.md) | Cut-over night checklist with go/no-go and rollback points | [5. Validation](#5-validation--testing) |

---

## 1. Overview & scope
| In scope | Out of scope |
|---|---|
| VLANs/subnets, DHCP scopes and reservations, outbound L3 rules, port forwarding / 1:1 NAT, site-to-site VPN (Auto VPN and non-Meraki peers), client VPN, content filtering basics, switch uplinks | SSL VPN portal features with no MX equivalent, SonicWall-specific DPI-SSL policies, re-addressing the LAN |

**End state:** the MX routes and protects the site with the same subnets, published services and VPNs as the SonicWall; the SonicWall is powered off and kept as the rollback for the agreed period.

---

## 2. Review / discovery
1. Export the SonicWall configuration: **Manage → Firmware & Settings → Export configuration** (`.exp`). Also take screenshots or a "tech support report" for anything the export doesn't make obvious.
2. Make the export readable and searchable:
   ```powershell
   .\scripts\Convert-SonicWallExp.ps1 -Path .\sonicwall.exp -OutDir .\sw-export
   # writes all-settings.csv plus address-objects.csv, nat-policies.csv, access-rules.csv when the keys are recognised
   ```
3. Build the inventory:

| Item | Where on SonicWall | Notes |
|---|---|---|
| Interfaces, zones, VLAN sub-interfaces | Network → Interfaces | Note X0/X1/X2 roles and any **DMZ** zones |
| DHCP scopes, options, static mappings | Network → DHCP Server | Lease times, DNS, option 66/150 for phones |
| Address/service objects and groups | Network → Address/Service Objects | Recreate only what rules use |
| Access rules per zone pair | Policy → Rules and Policies → Access Rules | MX L3 rules are **outbound only**; inbound is controlled by forwarding rules |
| NAT policies | Policy → Rules and Policies → NAT Rules | Separate inbound publishing (port forward / 1:1) from outbound "hide" NAT and VPN NAT |
| Site-to-site VPN policies, proposals, local/remote networks, NAT over VPN | Network → IPsec VPN | Third-party peers are **org-wide** on Meraki |
| SSL VPN / Global VPN Client users | Network → SSL VPN | Plan Meraki client VPN or another remote access option |
| Uplink cabling to the core | Physical / Network → Interfaces | SonicWall "redundant/aggregate" interfaces have no 1:1 MX equivalent |

**Questions for the client**
1. Which inbound services are really used (check hit counts)?
2. Who manages each third-party VPN peer, and can they change their side on the night?
3. Are any partner VPNs relying on **NAT over VPN** (the SonicWall translating subnets inside the tunnel)?

---

## 3. Planning
Feature mapping: [`docs/sonicwall-to-meraki-mapping.md`](docs/sonicwall-to-meraki-mapping.md).

| Decision | Choice |
|---|---|
| Addressing mode | Routed, VLANs enabled; same subnets and gateway IPs as the SonicWall so clients and servers don't change |
| Inbound services | Port forwarding (uplink IP) or 1:1 NAT / 1:Many NAT (additional public IPs), each with **Allowed remote IPs** restricted |
| NAT Exceptions (No NAT) | **Leave off** for a normal internet edge; only for routed WAN/MPLS uplinks where the upstream knows your subnets |
| Third-party VPNs | Recreate as non-Meraki peers; agree IKE version and Phase 1/2 settings with each partner |
| VPN NAT (translation inside the tunnel) | VPN subnet translation must be enabled by Meraki Support and is aimed at Auto VPN; for non-Meraki peers plan a re-design or a small NAT device (see F3) |
| Core uplinks | Single uplink for cut-over night unless an MX-supported aggregation design is tested in advance (see [`docs/uplinks-and-core-switches.md`](docs/uplinks-and-core-switches.md)) |
| Switch management | Confirm how Meraki switches get their management IP (DHCP from MX VLAN vs static) before the swap |

---

## 4. Deployment / configuration
Build everything in the dashboard **before** the cut-over; the MX can be claimed and configured offline.

### Phase 1 — Network and uplinks
1. Claim the MX into a new network (Security appliance). Upgrade to the recommended firmware.
2. **Security & SD-WAN → SD-WAN & traffic shaping → Uplink configuration**: static WAN IP, mask, gateway, DNS from the SonicWall WAN interface.
3. Plan the LAN uplink per [`docs/uplinks-and-core-switches.md`](docs/uplinks-and-core-switches.md).

### Phase 2 — VLANs and DHCP
1. **Security & SD-WAN → Addressing & VLANs** → Routed, **VLANs: Enabled**.
2. Add one VLAN per SonicWall zone/sub-interface: name, VLAN ID, subnet, **MX IP = the old SonicWall interface IP**.
3. Per VLAN: **Run a DHCP server**, lease time, DNS servers, custom options, **reserved ranges** and **fixed IP assignments** (MAC → IP) from the SonicWall static mappings.
4. Per MX LAN port: trunk/access, native VLAN, allowed VLANs to match the core.
5. Static routes for any internal networks behind other routers.

### Phase 3 — Outbound rules
**Security & SD-WAN → Firewall → Layer 3 rules**: recreate LAN→WAN and inter-VLAN restrictions in order. The last rule is an implicit *allow any*; add an explicit deny above it if the SonicWall was default-deny between zones. Create policy objects/groups first for readability.

### Phase 4 — Inbound publishing (NAT)
Same page, **Forwarding rules**:
| SonicWall NAT policy | Meraki rule |
|---|---|
| Inbound to the WAN interface IP on specific ports | **Port forwarding**: uplink, protocol, public port, LAN IP, local port, allowed remote IPs |
| Inbound to an extra public IP → one server | **1:1 NAT**: public IP, LAN IP, uplink, allowed inbound protocols/ports and remote IPs |
| Extra public IP → different servers per port | **1:Many NAT** |
| Outbound "hide" NAT of a server/DMZ behind a specific public IP | 1:1 NAT for that host makes its outbound traffic use the mapped public IP |

### Phase 5 — Site-to-site VPN
1. **Security & SD-WAN → Site-to-site VPN**: Hub/Spoke for Auto VPN sites; select local subnets *in VPN*.
2. **Organization-wide settings → Non-Meraki VPN peers → Add a peer**: name, public IP, remote subnets, IKE version, IPsec policy (Phase 1/2 to match the partner), pre-shared key, **Availability** (scope to this network with a tag).
3. Partner updates their peer IP to the MX WAN IP (or the MX takes the old SonicWall WAN IP on the night).

### Phase 6 — Client VPN and extras
Client VPN (or the replacement remote-access method), threat protection, content filtering, and SNMP/syslog as needed.

### Phase 7 — Export and compare
```powershell
$env:MERAKI_API_KEY = '<key>'   # read-only admin key is enough
.\scripts\Export-MerakiMxConfig.ps1 -OrgName 'Contoso' -NetworkName 'Site-A' -OutDir .\mx-before-cutover
```
Compare against the SonicWall inventory line by line before the night.

### Cut-over
Follow [`templates/cutover-checklist.md`](templates/cutover-checklist.md): announce, move WAN and LAN cables (or swap the public IP), clear ARP on the ISP router if needed, test, go/no-go.

---

## 5. Validation & testing
| Test | Expected |
|---|---|
| Client on each VLAN | Gets DHCP from the MX, browses the internet |
| Reserved devices (printers, phones) | Same IP as before |
| Each published service from outside | Reachable only from allowed remote IPs |
| Each VPN | Up in **Security & SD-WAN → VPN status**; traffic both ways |
| Inter-VLAN restrictions | Blocked/allowed as on the SonicWall |
| Meraki switches | Online in the dashboard with the right management IP |

---

## 6. Rollback
Keep the SonicWall configured and powered off but cabled-ready. Rollback = move the WAN/LAN cables back (and the public IP if it moved), ask partners to switch their peer back if they changed it. Decide the rollback deadline in the checklist.

---

## 7. Findings & exceptions
| # | Finding | Impact | Action |
|---|---|---|---|
| F1 | MX L3 rules are outbound-only; inbound is controlled through forwarding rules | Direct translation of SonicWall inbound access rules doesn't work | Rebuilt inbound access as port forwarding / 1:1 NAT with allowed remote IPs |
| F2 | Support suggested enabling **NAT Exceptions (No NAT)** to replicate two custom inbound rules | On an internet uplink, no-NAT means private source IPs go to the ISP and outbound traffic breaks unless every flow gets explicit NAT | Left No NAT off; used standard forwarding rules |
| F3 | A partner VPN relied on SonicWall **NAT over VPN**: partner traffic to a /24 was translated to two real device IPs that couldn't be changed | Meraki VPN subnet translation has to be enabled by Support and is documented for Auto VPN, not non-Meraki peers | Opened a Meraki Support case; fallback options documented: partner-side NAT, or a small NAT device behind the MX on a transit VLAN |
| F4 | The SonicWall connected to two Nexus cores using its proprietary redundant interfaces; Nexus vPC/LACP only covered access-switch downlinks | Cabling the MX the same way risks loops/MAC flapping | Cut-over on a single uplink to one core; redundancy to be redesigned (warm spare MX or a tested aggregation design) |
| F5 | A DMZ host left via a reserved public IP and came back in to another DMZ's public IP (hairpin) | Needed both outbound identity and inbound publishing | 1:1 NAT for the host; verified hairpin behaviour from the LAN |
| F6 | After the firewall swap, a Meraki switch lost its management IP and went offline in the dashboard | Switch unmanaged | Set the management IP locally from a laptop on the switch's management port, then from the dashboard |

**Note:** SonicWall SSL VPN / NetExtender has no like-for-like MX feature; agree the remote-access replacement (MX client VPN or another service) before the cut-over date.

---

## 8. Lessons learned
1. Translate **intent**, not rules. SonicWall zones/NAT and Meraki forwarding rules are built differently.
2. Find NAT-over-VPN early. It's the one thing the MX may not be able to replicate for third-party peers.
3. Don't reproduce proprietary redundancy features on the night. Go single-uplink, then design HA properly.
4. Export the MX config before and after the cut-over; it is your change record.

## 9. Close-out
- [ ] MX config export (after cut-over) saved with the project
- [ ] SonicWall `.exp` and decoded CSVs archived; device kept for the rollback period, then wiped
- [ ] Partner VPN details (peer IPs, subnets, IKE settings) documented
- [ ] Open items: VPN translation case, uplink redundancy design

## Symptoms and error messages this guide helps with

If you searched for one of these, you're in the right place:

- **Replace a SonicWall with a Cisco Meraki MX**: Config decode and rebuild.
- **Read a SonicWall export (.exp) file**: Decoding the configuration.
- **Meraki MX port forwarding and 1:1 NAT**: NAT rebuild.
- **Meraki MX site-to-site VPN to a non-Meraki peer**: Third-party VPN settings.

## References
**Cisco Meraki documentation**
- [Port forwarding and NAT rules on the MX](https://documentation.meraki.com/SASE_and_SD-WAN/MX/Design_and_Configure/Configuration_Guides/NAT_and_Port_Forwarding/Port_Forwarding_and_NAT_Rules_on_the_MX)
- [Troubleshooting port forwarding and NAT rules](https://documentation.meraki.com/SASE_and_SD-WAN/MX/Troubleshooting_and_Support/Troubleshooting/Troubleshooting_Port_Forwarding_and_NAT_Rules)
- [NAT Exceptions (No NAT) on MX](https://documentation.meraki.com/SASE_and_SD-WAN/MX/Design_and_Configure/Configuration_Guides/Networks_and_Routing/NAT_Exceptions-No_NAT_on_MX_Security_Appliances)
- [IPsec VPN configuration settings](https://documentation.meraki.com/SASE_and_SD-WAN/MX/Design_and_Configure/Configuration_Guides/Site-to-site_VPN/IPsec_VPN_Configuration_Settings) · [MX to SonicWall site-to-site VPN](https://documentation.meraki.com/SASE_and_SD-WAN/MX/Design_and_Configure/Configuration_Guides/Site-to-site_VPN/MX_to_Sonicwall_Site-to-Site_VPN_Setup)
- [Using site-to-site VPN translation](https://documentation.meraki.com/SASE_and_SD-WAN/MX/Design_and_Configure/Configuration_Guides/Site-to-site_VPN/Using_Site-to-site_VPN_Translation)
- [MX warm spare / high availability](https://documentation.meraki.com/SASE_and_SD-WAN/MX/Design_and_Configure/Deployment_Guides/MX_Warm_Spare_-_High_Availability_Pair) · [Routed HA failover behaviour](https://documentation.meraki.com/SASE_and_SD-WAN/MX/Design_and_Configure/Configuration_Guides/Networks_and_Routing/Routed_HA_Failover_Behavior)
- [Meraki Dashboard API](https://developer.cisco.com/meraki/api-v1/)

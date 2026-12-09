# Cut-over checklist — SonicWall → Meraki MX

Site: ________  Date/time: ________  Engineer: ________  Client contact on site: ________

## Before the window
- [ ] MX online in the dashboard, firmware current, config exported (`Export-MerakiMxConfig.ps1`)
- [ ] SonicWall config exported and saved
- [ ] Partners for each third-party VPN on call; their peer IP change agreed
- [ ] ISP: does the upstream router need an ARP clear / MAC change when the WAN device changes?
- [ ] Test list ready (one row per published service and VPN)
- [ ] Rollback deadline agreed: ________

## In the window
| Time | Step | Done |
|---|---|---|
| T+0 | Announce start; users informed | |
| T+5 | Shut SonicWall LAN/WAN ports on the switches (or unplug) | |
| T+10 | Connect MX WAN and LAN uplink; confirm MX online and uplink green | |
| T+15 | Client on each VLAN gets DHCP and internet | |
| T+25 | Published services tested from outside | |
| T+35 | VPNs up (Auto VPN + each partner) and passing traffic | |
| T+45 | Switches and APs online in dashboards | |
| T+60 | **Go / no-go** | |

## Rollback (if no-go)
1. Disconnect MX, reconnect SonicWall cables / re-enable its switch ports.
2. Partners revert their peer IP if changed.
3. Confirm internet, services and VPNs on the SonicWall.

## After
- [ ] Post-cut-over MX export saved
- [ ] Monitoring/alerts pointed at the MX
- [ ] SonicWall kept powered off for ____ days, then wiped

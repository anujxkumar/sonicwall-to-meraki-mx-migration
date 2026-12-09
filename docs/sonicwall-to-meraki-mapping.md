# SonicWall → Meraki MX feature mapping

| SonicWall | Meraki MX (dashboard path) | Notes |
|---|---|---|
| Interfaces / zones (LAN, DMZ, custom) | Security & SD-WAN → Addressing & VLANs → VLANs | Zones become VLANs; zone-to-zone rules become L3 rules |
| VLAN sub-interfaces (X0:V10) | VLANs + LAN port settings (trunk, allowed VLANs) | Keep the same gateway IPs |
| WAN interface (static) | SD-WAN & traffic shaping → Uplink configuration | Internet 1 / Internet 2 |
| DHCP scopes | Addressing & VLANs → VLAN → DHCP | Options, lease time, DNS |
| DHCP static mappings | VLAN → Fixed IP assignments | MAC → IP |
| Address / service objects | Organization → Policy objects | Optional, makes rules readable |
| Access rules LAN→WAN, zone→zone | Firewall → Layer 3 rules | Outbound only; implicit allow at the end |
| Access rules WAN→LAN | Firewall → Forwarding rules (allowed remote IPs) | No separate inbound rule list in normal NAT mode |
| NAT: inbound to WAN IP + port | Port forwarding | One public port → one LAN host |
| NAT: inbound to extra public IP | 1:1 NAT or 1:Many NAT | Public IP must not be the MX's own uplink IP |
| NAT: outbound hide behind specific public IP | 1:1 NAT for the host | Otherwise everything uses the uplink IP |
| NAT over VPN (translate inside tunnel) | Site-to-site VPN → VPN subnet translation | Enabled by Meraki Support; aimed at Auto VPN. Third-party peers: re-design |
| Site-to-site VPN (third party) | Site-to-site VPN → Organization-wide settings → Non-Meraki VPN peers | Org-wide; scope with *Availability* tags |
| Site-to-site VPN (SonicWall ↔ SonicWall) | Auto VPN if both ends become MX | |
| SSL VPN / NetExtender | Client VPN (L2TP/IPsec or AnyConnect on supported models) or another remote-access option | Feature parity differs |
| Routes | Addressing & VLANs → Static routes | |
| Content filter (CFS) | Security & SD-WAN → Content filtering | Category names differ |
| Gateway AV / IPS | Threat protection | Licence-dependent |
| High availability | Warm spare (same MX model) | VRRP-based |
| Redundant / aggregate interfaces | No equivalent for LAN redundancy to two separate switches | See uplinks doc |

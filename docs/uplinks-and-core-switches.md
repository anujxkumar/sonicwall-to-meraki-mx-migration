# Connecting the MX to a redundant core

## What the SonicWall was doing
SonicWall *redundant interfaces* let one logical interface use two physical ports to two different switches. Failover is handled inside SonicOS; the switches see two ordinary ports and need no LACP or vPC.

## Why you can't copy that on the MX
The MX has no equivalent feature for its LAN ports. Plugging two trunks into Core 1 and two into Core 2 without a switch-side design creates a Layer 2 loop risk (STP blocking, MAC flapping, broadcast storms).

## Options
| Option | How | When |
|---|---|---|
| **Single uplink** | One trunk from the MX to one core switch | Cut-over night; lowest risk |
| **Aggregation to a vPC pair** | One LACP port-channel from the MX, member ports split across both Nexus switches in the same vPC | Only if your MX model and firmware support LAN link aggregation in that design and you have tested it in a window |
| **Warm spare MX** | Second MX of the same model, each MX uplinked to a different core; VRRP on the LAN | Proper firewall HA; plan as a follow-up project |

## Nexus side for a single uplink (example)
```
interface Ethernet1/10
  description MX75 LAN1
  switchport mode trunk
  switchport trunk allowed vlan 10,20,99
  spanning-tree port type edge trunk
  no shutdown
```
Match the native and allowed VLANs to the MX LAN port settings.

## Checklist
- [ ] Old SonicWall ports on both cores shut down before the MX port is enabled
- [ ] Allowed VLANs identical on both sides
- [ ] Spanning-tree port type agreed with the network owner
- [ ] Follow-up ticket raised for HA design

## References
- [MX warm spare / high availability](https://documentation.meraki.com/SASE_and_SD-WAN/MX/Design_and_Configure/Deployment_Guides/MX_Warm_Spare_-_High_Availability_Pair)
- [Routed HA failover behaviour](https://documentation.meraki.com/SASE_and_SD-WAN/MX/Design_and_Configure/Configuration_Guides/Networks_and_Routing/Routed_HA_Failover_Behavior)

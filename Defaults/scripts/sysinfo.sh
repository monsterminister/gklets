#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
#  System info for Nurdlets – works on any Mac (Apple Silicon & Intel,
#  MacBook/iMac/Mac mini/Studio, with or without Wi-Fi/battery).
#
#  Customize: lines starting with "# " below a "Variants" heading are
#  ready-made alternatives. Remove the leading "# " to enable one; put "# "
#  in front of a line to hide it.
#  Colors: \e[1;31m = bold red, \e[2m = dim, \e[0m = reset.
# ─────────────────────────────────────────────────────────────────────────────

# ── Machine ──────────────────────────────────────────────────────────────────
echo " Machine : $(scutil --get ComputerName)"
echo "Platform : $(sysctl -n machdep.cpu.brand_string)"
echo "      OS : $(sw_vers -productName) $(sw_vers -productVersion) (Build $(sw_vers -buildVersion))"
echo "    User : $(whoami)"
#  Variants:
# echo "   Model : $(sysctl -n hw.model)"                          # e.g. Mac17,3
# echo "  Kernel : Darwin $(uname -r) ($(uname -m))"
# echo "  Serial : $(ioreg -rd1 -c IOPlatformExpertDevice | awk -F'"' '/IOPlatformSerialNumber/{print $4}')"
# echo "   Users : $(who | wc -l | tr -d ' ') logged in"

echo ""

# ── Network ──────────────────────────────────────────────────────────────────
#Wi-Fi IP – find the Wi-Fi device (not en0 on every Mac)
wifidev=$(networksetup -listallhardwareports 2>/dev/null | awk '/Wi-Fi|AirPort|WLAN/{getline; print $2; exit}')
wifiip=""
[ -n "$wifidev" ] && wifiip=$(ipconfig getifaddr "$wifidev" 2>/dev/null)
if [ -z "$wifidev" ]; then
    echo " Wifi IP : none"
elif [ -n "$wifiip" ]; then
    echo " Wifi IP : $wifiip"
else
    echo " Wifi IP : INACTIVE"
fi

#LAN IP – interface of the default route, if it is not Wi-Fi
defdev=$(route -n get default 2>/dev/null | awk '/interface:/{print $2}')
if [ -n "$defdev" ] && [ "$defdev" != "$wifidev" ]; then
    lanip=$(ipconfig getifaddr "$defdev" 2>/dev/null)
    [ -n "$lanip" ] && echo "  LAN IP : $lanip ($defdev)"
fi

#External IP (https, with timeout) – queries api.ipify.org on every run
extip=$(curl --silent --max-time 5 https://api.ipify.org)
echo " Ext. IP : ${extip:-OFFLINE}"
#  Variants:
# echo " Gateway : $(route -n get default 2>/dev/null | awk '/gateway:/{print $2}')"
# echo "     DNS : $(scutil --dns | awk '/nameserver\[0\]/{print $3; exit}')"
# vpn=$(ifconfig | awk '/^utun/{i=$1} /inet /{if(i) print $2; i=""}' | head -1)
# [ -n "$vpn" ] && echo "     VPN : $vpn"                         # only while a VPN is active

echo ""

# ── Resources ────────────────────────────────────────────────────────────────
#RAM
total=$(sysctl -n hw.memsize | awk '{printf "%.0fG", $0/1073741824}')
top -l 1 -n 0 | awk -v tot="$total" '/PhysMem:/ {
    sub(/^PhysMem:[ \t]*/, "     RAM : " tot " total, ");
    gsub(/[0-9]+[GMK]/, "&B");
    sub(/\.$/, "");
    print
}'
#  Variant: memory pressure instead of RAM details (more meaningful, macOS always uses all RAM)
# echo "  Memory : $(memory_pressure 2>/dev/null | awk -F': ' '/free percentage/{print 100-$2"%"}') pressure"

#SSD – data volume of the startup disk (fallback: /)
vol=/System/Volumes/Data
[ -d "$vol" ] || vol=/
df -k "$vol" | awk 'NR==2 {printf "     SSD : %.2fTB total, %.2fTB (%s) used\n", $2*0.000000001024, $3*0.000000001024, $5}'
#  Variant: free space instead of used
# df -k "$vol" | awk 'NR==2 {printf "     SSD : %.2fTB free of %.2fTB\n", $4*0.000000001024, $2*0.000000001024}'

#Battery – only if present, bold red below 20 %
batt=$(pmset -g batt | grep -Eo "[0-9]+%; [a-zA-Z]+" | head -1)
if [ -n "$batt" ]; then
    pct=${batt%%%*}
    if (( pct < 20 )); then
        echo " Battery : "$'\e[1;31m'"$batt"$'\e[0m'
    else
        echo " Battery : $batt"
    fi
fi
#  Variants (only Macs with a battery):
# rest=$(pmset -g batt | grep -Eo "[0-9]+:[0-9]+ remaining" | cut -d' ' -f1)
# [ -n "$rest" ] && echo "    Rest : $rest h"                       # only while on battery
# echo "  Cycles : $(ioreg -rc AppleSmartBattery -d1 | awk '/"CycleCount" =/{print $3}') cycles"
# echo "  Health : $(ioreg -rc AppleSmartBattery -d1 | awk '/"MaxCapacity" =/{print $3"%"}') max. capacity"

#CPU load in percent
load=$(sysctl -n vm.loadavg | awk '{print $2}')
cores=$(sysctl -n hw.logicalcpu)
load_pct=$(awk -v l="$load" -v c="$cores" 'BEGIN {printf "%.0f", (l / c) * 100}')
echo "    Load : $load_pct% ($load on $cores cores)"
#  Variants:
# echo "Load avg : $(sysctl -n vm.loadavg | awk '{print $2", "$3", "$4}') (1/5/15 min)"
# echo " Top CPU : $(ps -Aceo pcpu,comm -r | awk 'NR==2{print $2" ("$1"%)"}')"
# echo "   Procs : $(ps -A | wc -l | tr -d ' ') processes"

echo ""

# ── Uptime ───────────────────────────────────────────────────────────────────
boot=$(sysctl -n kern.boottime | sed -E 's/^\{ sec = ([0-9]+).*/\1/')
sec=$(( $(date +%s) - boot ))
days=$(( sec / 86400 ))
hours=$(( (sec % 86400) / 3600 ))
if [ $days -gt 0 ]; then
    up="${days} days, ${hours} hours"
else
    up="${hours} hours"
fi
echo "    Boot : $(date -r "$boot" "+%d.%m.%Y, %H:%M") ($up)"

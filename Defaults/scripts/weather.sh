#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
#  Weather for Gklets, from wttr.in – works on any Mac, no API key needed.
#  Results are cached, so the script can be called every few seconds.
#
#  Customize: remove the leading "# " of a variant to enable it (and comment out
#  the line above it).
# ─────────────────────────────────────────────────────────────────────────────

LOCATION="Wien"             # place name (most cities work, e.g. "Graz", "Berlin")
# LOCATION=""               # variant: automatic location by IP address

CACHE_MINUTES=15            # fetch new data at most every 15 minutes

UNITS=m                     # metric: °C, km/h
# UNITS=u                   # variant: US units: °F, mph

WTTR_LANG=${LANG%%_*}       # condition text in the system language (de, en, fr, …)
# WTTR_LANG=en              # variant: always English

# Output lines. wttr.in placeholders: %c icon, %C condition, %t temperature,
# %f feels like, %w wind, %h humidity, %p precipitation, %S sunrise, %s sunset,
# %m moon phase, %l location
LINE1='%c %t  %C'
LINE2='💨 %w   💧 %h   🌅 %S   🌇 %s'
# LINE1='%l: %c %t'                     # variant: compact, with the place name
# LINE2=''                              # variant: no second line
# LINE2='🌡 %f   💨 %w   🌙 %m'          # variant: feels like, wind, moon phase

# ─────────────────────────────────────────────────────────────────────────────

format=$LINE1
[ -n "$LINE2" ] && format+=$'\n'"$LINE2"
key=$(printf '%s' "$LOCATION|$UNITS|$WTTR_LANG|$format" | md5)
cache="${TMPDIR:-/tmp}/gklets-weather-$key"

# fresh cache → use it
if [ -s "$cache" ] && [ -n "$(find "$cache" -mmin -"$CACHE_MINUTES" 2>/dev/null)" ]; then
    cat "$cache"; exit 0
fi

enc=$(printf '%s' "$format" | /usr/bin/python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.stdin.read()))' 2>/dev/null) \
    || enc=$(printf '%s' "$format" | sed 's/ /+/g; s/%/%25/g')
loc=$(printf '%s' "$LOCATION" | sed 's/ /+/g')
out=$(curl -s --max-time 6 "https://wttr.in/${loc}?format=${enc}&lang=${WTTR_LANG}&${UNITS}")

# tidy up: 07:27:34 → 07:27, "↘5km/h" → "↘ 5 km/h"
out=$(printf '%s' "$out" | sed -E 's/([0-9]{2}:[0-9]{2}):[0-9]{2}/\1/g; s/([0-9])(km\/h|mph)/\1 \2/g; s/([↖↗↘↙←→↑↓])([0-9])/\1 \2/g')

if [ -n "$out" ] && ! printf '%s' "$out" | grep -qiE 'not found|unknown location|sorry|error|<html'; then
    printf '%s\n' "$out" | tee "$cache"
elif [ -s "$cache" ]; then
    cat "$cache"            # offline or wttr.in unavailable: show the last known weather
else
    echo "–"
fi

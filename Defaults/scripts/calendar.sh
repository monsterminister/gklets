#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
#  Month calendar for Nurdlets – works on any Mac.
#
#  Customize: each setting below lists variants. To enable one, remove the
#  leading "# " and comment out the line above it.
#  Optional argument: a date to show another month, e.g. calendar.sh 2027-04-15
# ─────────────────────────────────────────────────────────────────────────────

WEEK_START=1            # week starts on Monday
# WEEK_START=7          # variant: week starts on Sunday (US style)

TODAY_STYLE=$'\e[7m'    # today shown inverse (highlighted)
# TODAY_STYLE=$'\e[1;31m'   # variant: today bold red
# TODAY_STYLE=$'\e[1;4m'    # variant: today bold and underlined
# TODAY_STYLE=$'\e[30;103m' # variant: today black on yellow

DIM_WEEKEND=1           # weekend dimmed
# DIM_WEEKEND=0         # variant: weekend not dimmed

SHOW_KW=0               # no week numbers
# SHOW_KW=1             # variant: show ISO week numbers on the left

HOLIDAYS_AT=0           # no public holidays
# HOLIDAYS_AT=1         # variant: mark Austrian public holidays in red

LOCALE="${LC_ALL:-${LC_TIME:-${LANG:-en_US.UTF-8}}}"   # month/day names in the system language
# LOCALE=en_US.UTF-8                                   # variant: always English
# LOCALE=de_AT.UTF-8                                   # variant: always German

DAYNAMES=""             # weekday names from LOCALE (Monday first)
# DAYNAMES="Mo Tu We Th Fr Sa Su"   # variant: fixed names, always Monday first

# ─────────────────────────────────────────────────────────────────────────────

ref=${1:-$(date +%Y-%m-%d)}
y=${ref:0:4}; m=${ref:5:2}; today=$((10#${ref:8:2}))
title=$(LC_ALL=$LOCALE date -j -f "%Y-%m-%d" "$y-$m-01" "+%B %Y")
first=$(date -j -f "%Y-%m-%d" "$y-$m-01" +%u)                # weekday of the 1st: 1=Mon … 7=Sun
days=$(date -j -v+1m -v-1d -f "%Y-%m-%d" "$y-$m-01" +%-d)    # last day of the month

RST=$'\e[0m'; DIM=$'\e[2m'; RED=$'\e[31m'

# Two-letter weekday names, Monday first (2026-11-23 is a Monday)
if [ -z "$DAYNAMES" ]; then
    for d in 23 24 25 26 27 28 29; do
        n=$(LC_ALL=$LOCALE date -j -f "%Y-%m-%d" "2026-11-$d" +%a)
        DAYNAMES+="$(printf %s "${n:0:1}" | tr '[:lower:]' '[:upper:]')${n:1:1} "
    done
    DAYNAMES=${DAYNAMES% }
fi

# Austrian public holidays (Easter via the Gauss/Meeus algorithm)
holidays=" "
if (( HOLIDAYS_AT )); then
    a=$((y % 19)); b=$((y / 100)); c=$((y % 100)); d=$((b / 4)); e=$((b % 4))
    f=$(((b + 8) / 25)); g=$(((b - f + 1) / 3)); h=$(((19*a + b - d - g + 15) % 30))
    i=$((c / 4)); k=$((c % 4)); l=$(((32 + 2*e + 2*i - h - k) % 7))
    mm=$(((a + 11*h + 22*l) / 451)); em=$(((h + l - 7*mm + 114) / 31)); ed=$((((h + l - 7*mm + 114) % 31) + 1))
    easter=$(printf "%04d-%02d-%02d" $y $em $ed)
    list="01-01 01-06 05-01 08-15 10-26 11-01 12-08 12-25 12-26"
    for off in 1 39 50 60; do   # Easter Monday, Ascension, Whit Monday, Corpus Christi
        list+=" $(date -j -v+${off}d -f "%Y-%m-%d" "$easter" +%m-%d)"
    done
    for md in $list; do [[ ${md%-*} == "$m" ]] && holidays+="$((10#${md#*-})) "; done
fi

# Column (1–7) of a weekday (1=Mon … 7=Sun) depending on the week start
colof() { echo $(( (($1 - WEEK_START + 7) % 7) + 1 )); }

if (( WEEK_START == 7 )); then
    names="${DAYNAMES:18:2} ${DAYNAMES:0:17}"
else
    names="$DAYNAMES"
fi
if (( DIM_WEEKEND )); then
    if (( WEEK_START == 7 )); then
        names="$DIM${names:0:2}$RST${names:2:15}$DIM${names:17}$RST"
    else
        names="${names:0:15}$DIM${names:15}$RST"
    fi
fi

prefix=""; (( SHOW_KW )) && prefix="   "
width=$(( 20 + ${#prefix} ))
pad=$(( (width - ${#title}) / 2 ))
printf "%*s%s\n" $pad "" "$title"
printf "%s%s\n" "$prefix" "$names"

kw() { date -j -f "%Y-%m-%d" "$y-$m-$(printf %02d $1)" +%V; }

line=""; col=$(colof $first)
for ((i = 1; i < col; i++)); do line+="   "; done
for ((dd = 1; dd <= days; dd++)); do
    cell=$(printf "%2d" $dd)
    wd=$(( ((first - 1 + dd - 1) % 7) + 1 ))
    if (( dd == today )); then
        cell="$TODAY_STYLE$cell$RST"
    elif [[ "$holidays" == *" $dd "* ]]; then
        cell="$RED$cell$RST"
    elif (( DIM_WEEKEND )) && (( wd >= 6 )); then
        cell="$DIM$cell$RST"
    fi
    line+="$cell"
    (( wd == 4 || dd == days )) && [[ -z $kwday ]] && kwday=$dd   # Thursday defines the ISO week
    if (( col == 7 || dd == days )); then
        if (( SHOW_KW )); then
            printf "$DIM%2d$RST %s\n" $((10#$(kw ${kwday:-$dd}))) "$line"
        else
            printf "%s\n" "$line"
        fi
        line=""; col=1; kwday=""
    else
        line+=" "; col=$((col + 1))
    fi
done

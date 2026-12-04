#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
#  Clock, date and weather in one Gklet – one item per line, each line styled
#  via "lineStyles" in config.json. Date names follow the system language.
#
#  Customize: remove the leading "# " of a variant to enable it (and comment out
#  the line above it).
# ─────────────────────────────────────────────────────────────────────────────

TIME_FORMAT='%H:%M'                 # 24-hour clock
# TIME_FORMAT='%H:%M:%S'            # variant: with seconds (set "interval" to 1)
# TIME_FORMAT='%l:%M %p'            # variant: 12-hour clock with AM/PM

DATE_FORMAT=''                      # automatic, matching the system language
# DATE_FORMAT='%A, %e. %B %Y'       # variant: "Freitag, 4. Dezember 2026"
# DATE_FORMAT='%A, %B %e, %Y'       # variant: "Friday, December 4, 2026"
# DATE_FORMAT='%e.%m.%Y · KW %V'    # variant: numeric with ISO week number

SHOW_WEATHER=1                      # weather below the date (see weather.sh)
# SHOW_WEATHER=0                    # variant: clock and date only

# ─────────────────────────────────────────────────────────────────────────────

if [ -z "$DATE_FORMAT" ]; then
    case "${LC_ALL:-${LC_TIME:-$LANG}}" in
        de*) DATE_FORMAT='%A, %e. %B %Y' ;;     # Freitag, 4. Dezember 2026
        en*) DATE_FORMAT='%A, %B %e, %Y' ;;     # Friday, December 4, 2026
        *)   DATE_FORMAT='%A %e %B %Y' ;;       # vendredi 4 décembre 2026
    esac
fi

date "+$TIME_FORMAT" | sed -E 's/^ +//'
date "+$DATE_FORMAT" | sed -E 's/  +/ /g; s/^ +//'
if (( SHOW_WEATHER )); then
    "$(dirname "$0")/weather.sh"
fi

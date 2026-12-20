# SysPet brain - the pet's long-term memory (bonus features).
# Reads the WHOLE history.csv and writes memory.json:
#   - worst day of the week: the weekday with the highest share of
#     "bad" samples (any mood except Happy and Sleeping)
#   - achievements, each earned or not, with a short detail text
#
# Variable passed in with -v: now

BEGIN { FS = "," }

# "$1 + 0 > 0" skips damaged rows: after an unclean power-off a row can start
# with NUL bytes, and awk reads such a time as 0 (bug 15).
NR > 1 && $1 + 0 > 0 {
    n++
    epoch = $1 + 0
    mood = $12
    # Fever-free time counts only time we were WATCHING: a gap over 60 s
    # between two samples means the VM or the collector was off.
    if (n > 1 && epoch - last_epoch <= 60) fever_free += epoch - last_epoch
    last_epoch = epoch

    day = strftime("%A", epoch)          # e.g. "Monday"
    day_total[day]++
    if (mood != "Happy" && mood != "Sleeping") day_bad[day]++

    if (mood == "Feverish") fever_free = 0
    if (mood == "Scared") scared++
    if (mood == "Tired") was_tired = 1
    if (mood == "Happy" && was_tired) survived_stress = 1
    hour = strftime("%H", epoch) + 0
    if (hour < 5) night_owl = 1
}

function achievement(name, earned, detail, last) {
    printf "    {\"name\": \"%s\", \"earned\": %s, \"detail\": \"%s\"}%s\n", \
        name, earned ? "true" : "false", detail, last ? "" : ","
}

END {
    worst = "none yet"
    worst_share = 0
    for (day in day_total) {
        # Ignore days with under 5 minutes of data at a 5 s interval: one
        # bad minute on an almost empty day is not a "worst day".
        if (day_total[day] < 60) continue
        share = day_bad[day] * 100 / day_total[day]
        if (share > worst_share) {
            worst_share = share
            worst = day
        }
    }

    fever_free_hours = fever_free / 3600

    printf "{\n"
    printf "  \"epoch\": %d,\n", now
    printf "  \"samples\": %d,\n", n
    printf "  \"worst_day\": \"%s\",\n", worst
    printf "  \"worst_day_bad_pct\": %.0f,\n", worst_share
    printf "  \"achievements\": [\n"
    achievement("First heartbeat", n >= 1, n " samples logged")
    achievement("1000 heartbeats", n >= 1000, n " / 1000 samples")
    achievement("24 hours without a fever", fever_free_hours >= 24, \
        sprintf("%.1f h fever-free so far", fever_free_hours))
    achievement("Survived a stress test", survived_stress, "was Tired, came back to Happy")
    achievement("Guard dog's first catch", scared > 0, scared + 0 " scared samples")
    achievement("Night owl", night_owl, "awake between midnight and 5 am", 1)
    printf "  ]\n"
    printf "}\n"
}

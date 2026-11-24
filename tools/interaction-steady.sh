#!/system/bin/sh
# Run from tools/: adb shell 'sh -s -- 360 600' < interaction-steady.sh
# Preserve stdout and require a zero exit status before starting the trace.
set -eu
set -o pipefail
export LC_ALL=C

fail() { echo "FAIL $*" >&2; exit 1; }
usage() { echo "usage: sh interaction-steady.sh TARGET_DECI_C [TIMEOUT_SECONDS=900]" >&2; exit 2; }
[ "$#" -ge 1 ] && [ "$#" -le 2 ] || usage
target=$1
timeout_s=${2-900}
case ${target#-} in ''|*[!0-9]*|0?*|????*) usage ;; esac
case $timeout_s in ''|*[!0-9]*|0*|??????*) usage ;; esac
[ "$timeout_s" -le 86400 ] || usage
[ "$(getprop ro.product.device)" = sagit ] || fail 'expected sagit'
[ "$(id -u)" = 2000 ] || fail 'start from adb shell (root probes use su -c)'

# Use boot-time centiseconds for the deadline and streak, not wall clock time.
clock() {
    read -r stamp _ < /proc/uptime || fail 'cannot read /proc/uptime'
    seconds=${stamp%.*}
    fraction=${stamp#*.}
    case $seconds in ''|*[!0-9]*) fail 'invalid /proc/uptime' ;; esac
    case $fraction in [0-9][0-9]) ;; *) fail 'invalid /proc/uptime' ;; esac
    now=$(( (seconds - ${origin:-$seconds}) * 100 + 1$fraction - 100 ))
}
centiseconds() { printf '%d.%02d' "$(( $1 / 100 ))" "$(( $1 % 100 ))"; }

root_probe='
    set -e
    for resource in cpu memory io; do
        echo "@psi_$resource"
        cat "/proc/pressure/$resource"
    done
    echo @ps
    ps -A -o PID,NAME
    echo @cpu_end
    head -n 1 /proc/stat
'
probe() {
    timeout -k 1 "$(centiseconds "$1")" sh -ec '
        echo @cpu_start; su -c "head -n 1 /proc/stat"
        echo @power; dumpsys -t 2 power
        echo @activity; dumpsys -t 2 activity activities
        echo @window; dumpsys -t 2 window displays
        echo @display; dumpsys -t 2 display
        echo @battery; dumpsys -t 2 battery
        exec su -c "$1"
    ' interaction-steady-probe "$root_probe"
}

# Parse the AOSP 17 dumps conservatively: missing or ambiguous fields cannot pass.
parse() {
    awk -v prev_total="$prev_total" -v prev_idle="$prev_idle" '
        function put(key, value) { seen[key]++; data[key] = value }
        function after(line, label,    start, value) {
            start = index(line, label)
            if (!start) return ""
            value = substr(line, start + length(label))
            sub(/[, }].*$/, "", value)
            return value
        }
        function error(reason) { print "FAIL " reason > "/dev/stderr"; exit 1 }
        /^@(power|activity|window|display|battery|cpu_start|cpu_end|psi_cpu|psi_memory|psi_io|ps)$/ {
            section = substr($0, 2)
            next
        }
        /DUMP TIMEOUT|Error dumping service/ { incomplete = 1 }
        { sub(/^[[:space:]]+/, "") }
        section == "power" && /^mWakefulness=[[:alpha:]]/ { put("wake", after($0, "=")) }
        section == "activity" && /^mKeyguardShowing=/ { put("keyguard", after($0, "=")) }
        section == "activity" && /^mAodShowing=/ { put("aod", after($0, "=")) }
        section == "window" && /^mCurrentFocus=/ {
            focus = "none"
            if (match($0, / u[0-9]+ /)) {
                focus = substr($0, RSTART + RLENGTH)
                sub(/[[:space:]}].*$/, "", focus)
            }
            put("focus", focus)
        }
        section == "display" && /^mBaseDisplayInfo=.*displayId 0,/ {
            mode = after($0, ", mode ")
            put("render_hz", after($0, ", renderFrameRate "))
            put("state", after($0, ", committedState "))
            count = split($0, modes, /[{]id=/)
            for (i = 2; i <= count; i++) {
                if (match(modes[i], /^[0-9]+,/) && substr(modes[i], 1, RLENGTH - 1) == mode)
                    put("mode_hz", after(modes[i], ", fps="))
            }
        }
        section == "display" && /^mActualBacklight=/ { put("brightness", after($0, "=")) }
        section == "battery" && /UPDATES STOPPED/ { mocked = 1 }
        section == "battery" && /^(AC|USB|Wireless|Dock) powered:/ { put($1, $3) }
        section == "battery" && /^status:/ { put("battery_status", $2) }
        section == "battery" && /^temperature:/ { put("temp", $2) }
        section ~ /^cpu_(start|end)$/ && $1 == "cpu" && NF >= 9 {
            total = 0
            for (i = 2; i <= 9; i++) {
                if ($i !~ /^[0-9]+$/) invalid_cpu = 1
                total += $i
            }
            put(section "_total", total)
            put(section "_idle", $5)
        }
        section ~ /^psi_/ && ($1 == "some" || $1 == "full") && $2 ~ /^avg10=/ {
            put(section "_" $1, substr($2, 7))
        }
        section == "ps" && $1 == "PID" && $2 == "NAME" { ps_header++ }
        section == "ps" && $1 ~ /^[0-9]+$/ && NF >= 2 {
            processes++
            name = $2
            sub(/^.*\//, "", name)
            if (name ~ /^dex2oat/) dex++
        }
        END {
            if (incomplete || mocked || invalid_cpu || ps_header != 1 || !processes)
                error("incomplete probe, simulated battery, or invalid process/CPU data")
            n = split("wake keyguard aod focus state mode_hz render_hz brightness AC USB Wireless Dock battery_status temp cpu_start_total cpu_start_idle cpu_end_total cpu_end_idle psi_cpu_some psi_memory_some psi_memory_full psi_io_some psi_io_full", required, " ")
            for (i = 1; i <= n; i++) {
                key = required[i]
                if (seen[key] != 1 || data[key] == "") error("missing or ambiguous " key)
            }
            n = split("keyguard aod AC USB Wireless Dock", flags, " ")
            for (i = 1; i <= n; i++) {
                key = flags[i]
                if (data[key] !~ /^(true|false)$/) error("invalid " key)
            }
            n = split("mode_hz render_hz brightness psi_cpu_some psi_memory_some psi_memory_full psi_io_some psi_io_full", numbers, " ")
            for (i = 1; i <= n; i++) {
                key = numbers[i]
                if (data[key] !~ /^-?[0-9]+([.][0-9]+)?([Ee][-+]?[0-9]+)?$/) error("invalid " key)
                numeric[key] = data[key] + 0
                if (key ~ /^psi_/ && (numeric[key] < 0 || numeric[key] > 100)) error("invalid " key)
            }
            if (data["temp"] !~ /^-?(0|[1-9][0-9]?[0-9]?)$/ || data["battery_status"] !~ /^[1-5]$/)
                error("invalid battery reading")
            power = ""
            for (i = 3; i <= 6; i++) {
                key = flags[i]
                if (data[key] == "true") power = power (power == "" ? "" : "+") key
            }
            if (power == "") power = "none"

            # Measure from the end of the last probe to the start of this one.
            dt = data["cpu_start_total"] - prev_total
            di = data["cpu_start_idle"] - prev_idle
            probe_dt = data["cpu_end_total"] - data["cpu_start_total"]
            probe_di = data["cpu_end_idle"] - data["cpu_start_idle"]
            if (probe_dt < 0 || probe_di < 0 || probe_di > probe_dt) error("invalid probe interval")
            busy_bp = prev_total != "" && dt > 0 && di >= 0 && di <= dt ? 10000 * (dt - di) / dt : -1
            reason = "ok"
            if (data["wake"] != "Awake") reason = "not_awake"
            else if (data["keyguard"] != "false" || data["aod"] != "false") reason = "locked"
            else if (data["focus"] !~ /^com[.]android[.]launcher3\//) reason = "not_launcher"
            else if (power == "none") reason = "unpowered"
            else if (data["state"] != "ON" || numeric["brightness"] <= 0 || numeric["brightness"] > 1 ||
                     numeric["mode_hz"] < 59.9 || numeric["mode_hz"] > 60.1 ||
                     numeric["render_hz"] < 59.9 || numeric["render_hz"] > 60.1) reason = "display"
            else if (busy_bp < 0) reason = "cpu_baseline"
            else if (busy_bp > 500) reason = "cpu_busy"
            else if (numeric["psi_cpu_some"] > 5 || numeric["psi_memory_some"] > 1 || numeric["psi_io_some"] > 1 ||
                     numeric["psi_memory_full"] > 0.1 || numeric["psi_io_full"] > 0.1) reason = "pressure"
            else if (dex) reason = "dex2oat"
            printf "%s %s %s %s %s %.0f %.0f %.3f" \
                   " %s %s %s %s %s %s %s" \
                   " %s %s %s %s %s %d %.0f %.0f\n",
                reason, data["temp"], power, data["battery_status"], data["brightness"],
                data["cpu_end_total"], data["cpu_end_idle"], busy_bp, data["mode_hz"], data["render_hz"],
                data["wake"], data["state"], data["keyguard"], data["aod"], data["focus"],
                data["psi_cpu_some"], data["psi_memory_some"], data["psi_memory_full"],
                data["psi_io_some"], data["psi_io_full"], dex, probe_dt, probe_dt - probe_di
        }
    '
}

clock
origin=$seconds
deadline=$((now + timeout_s * 100))
prev_total= prev_idle= prev_time=-1 steady_since=-1
# Battery readings on Sagit are quantized; a one-degree step isn't a throttle event.
temp_tolerance=20
printf 'CONFIG target_dC=%s timeout_s=%s min_uptime_s=900 min_steady_s=120 interval_s=10 max_gap_s=15 temp_tolerance_dC=%s max_temp_span_dC=%s cpu_busy_pct_max=5 psi_avg10_pct_max=5,1,0.1,1,0.1 refresh_hz=59.9..60.1\n' "$target" "$timeout_s" "$temp_tolerance" "$temp_tolerance"
echo 'COLUMNS uptime_s gap_cs streak_cs outcome temp_dC power battery_status brightness cpu_end_total_ticks cpu_end_idle_ticks quiet_cpu_busy_bp mode_hz render_hz wakefulness display keyguard aod focus psi_cpu_some psi_memory_some psi_memory_full psi_io_some psi_io_full dex2oat_count probe_total_ticks probe_busy_ticks'
while :; do
    budget=$((deadline - now))
    [ "$budget" -gt 0 ] || fail 'timeout before a steady window'
    start=$now
    [ "$budget" -le 500 ] || budget=500
    metrics=$(probe "$budget" | parse) || fail 'snapshot failed, timed out or was incomplete'
    read -r reason temp power battery_status brightness total idle rest <<EOF
$metrics
EOF
    clock
    [ "$now" -lt "$deadline" ] || fail 'timeout before a steady window'
    gap=-1
    if [ "$prev_time" -ge 0 ]; then gap=$((now - prev_time)); fi
    prev_total=$total prev_idle=$idle prev_time=$now
    signature=$power/$battery_status/$brightness
    if [ "$reason" = ok ]; then
        if [ "$seconds" -lt 900 ]; then reason=boot_age
        elif [ "$gap" -le 0 ] || [ "$gap" -gt 1500 ]; then reason=sample_gap
        elif [ "$temp" -lt "$((target - temp_tolerance))" ] || [ "$temp" -gt "$((target + temp_tolerance))" ]; then reason=temperature
        fi
    fi
    if [ "$reason" = ok ] && [ "$steady_since" -ge 0 ]; then
        [ "$temp" -ge "$low" ] || low=$temp
        [ "$temp" -le "$high" ] || high=$temp
        if [ "$((high - low))" -gt "$temp_tolerance" ]; then reason=temp_span
        elif [ "$signature" != "$steady_signature" ]; then reason=power_or_brightness_change
        fi
    fi
    if [ "$reason" != ok ]; then
        steady_since=-1
    elif [ "$steady_since" -lt 0 ]; then
        steady_since=$now low=$temp high=$temp steady_signature=$signature
    fi
    streak=0
    if [ "$steady_since" -ge 0 ]; then streak=$((now - steady_since)); fi
    printf 'SAMPLE %s %s %s %s %s %s %s %s %s %s %s\n' \
        "$stamp" "$gap" "$streak" "$reason" "$temp" "$power" "$battery_status" "$brightness" "$total" "$idle" "$rest"
    if [ "$streak" -ge 12000 ]; then
        printf 'READY streak_cs=%s temp_min_dC=%s temp_max_dC=%s\n' "$streak" "$low" "$high"
        exit 0
    fi
    next=$((start + 1000))
    [ "$next" -le "$deadline" ] || next=$deadline
    if [ "$next" -gt "$now" ]; then sleep "$(centiseconds "$((next - now))")"; fi
    clock
done

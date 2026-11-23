#!/system/bin/sh
# adb shell sh < shade-crossover.sh. Run from unlocked sagit home, with root available.
set -eu
[ "$(getprop ro.product.device)" = sagit ]
dumpsys window | grep 'mCurrentFocus=.*com.android.launcher3/' >/dev/null
p=$(mktemp /data/misc/perfetto-configs/sagit-shade.XXXXXX)
trace=/data/misc/perfetto-traces/${p##*/}.pftrace
marker=/sys/kernel/tracing/trace_marker
tracer=''
cleanup() {
    [ -z "$tracer" ] || su -c "kill -TERM $tracer" 2>/dev/null || :
    rm -f "$p"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
cat > "$p" <<'CONFIG'
buffers { size_kb: 4096 fill_policy: RING_BUFFER }
duration_ms: 95000
write_into_file: true
file_write_period_ms: 2000
flush_period_ms: 4000
data_sources { config { name: "android.surfaceflinger.frametimeline" } }
data_sources { config { name: "linux.ftrace" ftrace_config { ftrace_events: "ftrace/print" } } }
CONFIG
sleep 27
perfetto --txt -c "$p" -o "$trace" & tracer=$!
sleep 3
su -c "kill -0 $tracer"
# Read the four ADC readings in the same persistent shell; no fork per sensor read.
su -c 'cd /sys/class/power_supply || exit 1; i=0; while [ "$i" -lt 38 ]; do read -r t rest </proc/uptime; read -r ua <usb/input_current_now; read -r uv <usb/voltage_now; read -r ba <battery/current_now; read -r bv <battery/voltage_now; read -r temp <battery/temp; echo "POWER $t $ua $uv $ba $bv $temp"; sleep 1; i=$((i+1)); done' & sampler=$!
for i in 1 2 3 4 5 6 7 8; do
    for s in shade expand collapse; do
        echo "I|$$|sagit:$i-$s" > "$marker"
        if [ "$s" = collapse ]; then input touchscreen swipe 540 1600 540 120 340; else input touchscreen swipe 540 8 540 1620 360; fi
        sleep 0.65
    done
    input keyevent HOME
    sleep 0.5
done
wait "$sampler"
su -c "kill -TERM $tracer"
wait "$tracer"; tracer=''
echo "TRACE $trace"

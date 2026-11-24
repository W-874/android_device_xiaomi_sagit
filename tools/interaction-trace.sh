#!/system/bin/sh
# Run with: adb shell sh < interaction-trace.sh
# Pull the printed trace path and preserve stdout with each run.
set -eu
[ "$(getprop ro.product.device)" = sagit ]
[ "$(id -u)" = 2000 ]
dumpsys window | grep 'mCurrentFocus=.*com.android.launcher3/' >/dev/null || { echo 'Start on unlocked Quickstep home' >&2; exit 1; }
wm size | grep -qx 'Physical size: 1080x1920'
config=$(mktemp /data/misc/perfetto-configs/sagit-ui.XXXXXX)
tracer=''
marker=/sys/kernel/tracing/trace_marker
trace=/data/misc/perfetto-traces/${config##*/}.pftrace
pid=''
cleanup() {
    [ -z "$pid" ] || kill "$pid" 2>/dev/null || :
    [ -z "$tracer" ] || su -c "kill -TERM $tracer" 2>/dev/null || :
    rm -f "$config"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
snapshot() {
    echo "STATE $1"
    su -c 'cat /proc/uptime /proc/pressure/memory /proc/swaps; grep -E "^(allocstall|pgscan_direct|pswpin |pswpout )" /proc/vmstat; for n in temp current_now voltage_now capacity status; do printf "%s " "$n"; cat "/sys/class/power_supply/battery/$n"; done; dumpsys android.hardware.power.IPower/default | grep -E "^(EXPENSIVE_RENDERING|INTERACTION|DISPLAY_UPDATE_IMMINENT)[[:space:]]"'
    su -c 'for p in /sys/devices/system/cpu/cpufreq/policy{0,4}; do printf "%s max_khz " "$p"; cat "$p/scaling_max_freq"; done; for c in /sys/class/thermal/cooling_device*; do read -r level < "$c/cur_state" || continue; [ "$level" = 0 ] || echo "cooling $(cat "$c/type") $level"; done'
}
step() {
    name=$1; shift
    echo "I|$$|sagit:$name" > "$marker"
    "$@"
    sleep 0.65
}
launcher_step() {
    name=$1; shift
    echo "I|$$|sagit:$name" > "$marker"
    "$@"
    # A cold HOME can take longer than the entire shade measurement window.
    sleep 1.6
}
down() { input touchscreen swipe 540 8 540 1620 360; }
up() { input touchscreen swipe 540 1600 540 120 340; }
qs() { step "$1-shade" down; step "$1-expand" down; step "$1-collapse" up; input keyevent HOME; sleep 0.5; }
drawer() { input touchscreen swipe 540 1640 540 420 330; }
settings() { am start -W -a android.settings.SETTINGS >/dev/null; }
home() { input keyevent HOME; }
snapshot begin
# Leave at least three pre-gesture seconds in the trace after the idle period.
sleep 27
{
    echo 'buffers { size_kb: 49152 fill_policy: RING_BUFFER }'
    echo 'duration_ms: 85000 write_into_file: true file_write_period_ms: 1500 flush_period_ms: 5000'
    echo 'data_sources { config { name: "linux.ftrace" ftrace_config {'
    for ev in ftrace/print sched/sched_switch sched/sched_waking sched/sched_migrate_task power/cpu_frequency power/cpu_idle power/bw_hwmon_update kgsl/adreno_cmdbatch_queued kgsl/adreno_cmdbatch_submitted kgsl/adreno_cmdbatch_retired kgsl/kgsl_gpubusy kgsl/kgsl_pwrlevel kgsl/kgsl_pwr_set_state kgsl/kgsl_buslevel dma_fence/dma_fence_wait_start dma_fence/dma_fence_wait_end vmscan/mm_vmscan_direct_reclaim_begin vmscan/mm_vmscan_direct_reclaim_end binder/binder_transaction binder/binder_transaction_received; do
        [ -d "/sys/kernel/tracing/events/$ev" ] && printf 'ftrace_events: "%s"\n' "$ev"
    done
    echo 'atrace_categories: "gfx" atrace_categories: "view" atrace_categories: "power" atrace_categories: "input" atrace_categories: "wm"'
    echo 'atrace_apps: "com.android.systemui" atrace_apps: "com.android.launcher3" } } }'
    echo 'data_sources { config { name: "android.surfaceflinger.frametimeline" } }'
    echo 'data_sources { config { name: "linux.process_stats" process_stats_config { scan_all_processes_on_start: true } } }'
} > "$config"
perfetto --txt -c "$config" -o "$trace" & tracer=$!
sleep 3
su -c "kill -0 $tracer"
qs first
qs repeat1
qs repeat2
settings; home; sleep 1
qs returned
launcher_step drawer-warm drawer
launcher_step home-warm home
settings; am force-stop com.android.launcher3
launcher_step home-cold home
launcher_step drawer-cold-process drawer
home; sleep 1
# A single low-priority CPU worker, self-expiring even on disconnect.
timeout 9 nice -n 10 yes >/dev/null & pid=$!
qs loaded
wait "$pid" || :; pid=''
su -c "kill -TERM $tracer"
wait "$tracer"
tracer=''
snapshot end
echo "TRACE $trace"

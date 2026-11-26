#!/system/bin/sh
# On sagit: adb shell sh -s -- CLIENT_PACKAGE < mipush-freezer-snapshot.sh
# Read-only, one sample per main process. Re-run before/after the test push.
# This does not prove connection health, callback delivery or notification attribution.
set -eu

# /proc/PID/stat field 2 can contain spaces and parentheses. After the last
# closing parenthesis, starttime (field 22) is the twentieth remaining word.
starttime() {
    IFS= read -r statline < "$1/stat" || return 1
    set -- ${statline##*) }
    [ "$#" -ge 20 ] || return 1
    printf '%s\n' "${20}"
}

snapshot() {
    pkg=$1
    pid=$(pidof "$pkg") || { printf '%s: main process not found\n' "$pkg" >&2; return 1; }
    case $pid in ''|*[!0-9]*) printf '%s: ambiguous PID: %s\n' "$pkg" "$pid" >&2; return 1;; esac
    dir=/proc/$pid
    born=$(starttime "$dir") || return 1
    # Exact argv[0] disambiguates package subprocesses and stale pidof results.
    cmd=$(tr '\000' '\n' < "$dir/cmdline" | head -n 1) || return 1
    [ "$cmd" = "$pkg" ] || return 1
    cg=$(sed -n 's/^0:://p' "$dir/cgroup") || return 1
    case $cg in /*) ;; *) printf '%s: no unified cgroup\n' "$pkg" >&2; return 1;; esac
    path=/sys/fs/cgroup$cg
    IFS= read -r requested < "$path/cgroup.freeze" || return 1
    effective=$(awk '$1 == "frozen" {print $2}' "$path/cgroup.events") || return 1
    case $requested:$effective in 0:0|0:1|1:0|1:1) ;; *) return 1;; esac
    [ "$(sed -n 's/^0:://p' "$dir/cgroup")" = "$cg" ] &&
        [ "$(starttime "$dir")" = "$born" ] || return 1
    read -r uptime rest < /proc/uptime || return 1
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$uptime" "$pkg" "$pid" "$born" "$cg" "$requested" "$effective"
}

[ "$#" = 1 ] || { echo 'usage: mipush-freezer-snapshot.sh CLIENT_PACKAGE' >&2; exit 2; }
case $1 in ''|*[!a-zA-Z0-9._]*|com.xiaomi.xmsf) echo 'expected a distinct client package name' >&2; exit 2;; esac
printf 'uptime_s\tpackage\tpid\tstart_ticks\tcgroup\trequested\tfrozen\n'
status=0
for package in com.xiaomi.xmsf "$1"; do
    if ! snapshot "$package"; then
        printf '%s: freezer state unavailable; do not interpret as thawed\n' "$package" >&2
        status=1
    fi
done
exit "$status"

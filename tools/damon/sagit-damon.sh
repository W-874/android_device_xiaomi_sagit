#!/system/bin/sh
# SPDX-License-Identifier: Apache-2.0
set -eu

base=/sys/kernel/mm/damon/admin/kdamonds
daemon=$base/0
ctx=$daemon/contexts/0
scheme=$ctx/schemes/0

fail() {
    echo "sagit-damon: $*" >&2
    exit 1
}

usage() {
    fail 'usage: sagit-damon {monitor PID|pageout PID|status|stop}'
}

[ "$#" -gt 0 ] || usage
case "$1" in
    monitor|pageout)
        [ "$#" -eq 2 ] || usage
        case "$2" in ''|0*|*[!0-9]*) fail 'PID must be a positive decimal number' ;; esac
        ;;
    status|stop) [ "$#" -eq 1 ] || usage ;;
    *) usage ;;
esac

[ "$(id -u)" -eq 0 ] || fail 'requires the existing debug-build su domain'
[ -e "$base/nr_kdamonds" ] || fail 'DAMON sysfs is unavailable on this kernel'
# Serialize operator commands without leaving a lockfile behind.
exec 9<"$base/nr_kdamonds"
flock -n 9 || fail 'another operator command is running'

put() {
    printf '%s\n' "$1" > "$2" || fail "kernel rejected $2"
}

case "$1" in
    monitor|pageout)
        if [ -e "$daemon/state" ] && [ "$(cat "$daemon/state")" = on ]; then
            fail 'a session is already running; stop it first'
        fi
        put 0 "$base/nr_kdamonds"
        put 1 "$base/nr_kdamonds"
        put 1 "$daemon/contexts/nr_contexts"
        put vaddr "$ctx/operations"
        put 1 "$ctx/targets/nr_targets"
        put "$2" "$ctx/targets/0/pid_target"
        put 1 "$ctx/schemes/nr_schemes"
        if [ "$1" = pageout ]; then
            put pageout "$scheme/action"
            put 0 "$scheme/access_pattern/nr_accesses/max"
            put 10 "$scheme/access_pattern/age/min"
            put 5 "$scheme/quotas/ms"
            put 1048576 "$scheme/quotas/bytes"
            put 1000 "$scheme/quotas/reset_interval_ms"
        else
            put stat "$scheme/action"
        fi
        put on "$daemon/state"
        printf '%s session started for PID %s (expires after 10 seconds)\n' "$1" "$2"
        ;;
    stop)
        if [ -e "$daemon/state" ]; then
            put off "$daemon/state"
        fi
        ;;
    status)
        if [ ! -e "$daemon/state" ]; then
            echo 'state=off'
            exit 0
        fi
        printf 'state=%s\n' "$(cat "$daemon/state")"
        if [ -e "$scheme/action" ]; then
            put update_schemes_stats "$daemon/state"
            printf 'action=%s\n' "$(cat "$scheme/action")"
            for stat in nr_tried sz_tried nr_applied sz_applied qt_exceeds; do
                printf '%s=%s\n' "$stat" "$(cat "$scheme/stats/$stat")"
            done
        fi
        ;;
esac

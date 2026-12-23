#!/usr/bin/env bash
# A median keeps a slow first start from failing the check.
set -euo pipefail
export LC_ALL=C
log=$(mktemp)
trap 'rm -f "$log"' EXIT
for i in 1 2 3 4 5; do
    : > "$log"
    nvim --headless --startuptime "$log" +qa
    awk '/NVIM STARTED/ {print $1; found=1} END {if (!found) exit 1}' "$log"
done | sort -n | awk -v limit="${STARTUP_LIMIT_MS:-150}" '
    {printf "  %s ms\n", $1}
    NR == 3 {median=$1}
    END {
        if (NR != 5 || median <= 0 || median > limit+0) {
            printf "FAIL: expected five starts with median <= %s ms\n", limit
            exit 1
        }
        printf "median %.3f ms (limit %s ms)\n", median, limit
    }'

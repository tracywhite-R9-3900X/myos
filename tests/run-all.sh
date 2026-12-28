#!/usr/bin/env bash
# Runs every test area, two virtual machines at a time, and joins the reports.
# Usage: run-all.sh DISK.qcow2 SSH_KEY NEXT_VERSION_IMAGE
set -uo pipefail

here=$(dirname "$0")
lane() { local area; for area in "$@"; do "$here/boot-test.sh" "$area" "${options[@]}" >"results/$area.out" 2>&1; echo $? >"results/$area.exit"; done; }
options=("$@")
areas=(desktop everyday windows apps update rollback auto-update signed arch old-pc no-3d print easier repair dual-boot secure-boot bring fresh games look erase full)
mkdir -p results
lane windows rollback old-pc dual-boot secure-boot apps arch easier repair games erase & first=$!
lane desktop update auto-update signed no-3d print everyday fresh bring look full & second=$!
wait "$first" "$second"

failed=0
{
    printf '# Test results\n\n| Check | Result |\n|---|---|\n'
    for area in "${areas[@]}"; do
        cat "results/$area/report.md" 2>/dev/null || echo "| $area tests | ❌ did not run |"
    done
} >results/report.md
for area in "${areas[@]}"; do
    code=$(cat "results/$area.exit" 2>/dev/null || echo 1)
    ((code == 0)) || { failed=1; echo "--- $area did not pass"; tail -50 "results/$area.out"; }
done
count=$(grep -c '❌' results/report.md)
if ((failed)); then echo "**$count check(s) failed.**"; else echo "**Everything passed.**"; fi | sed '1i\\' >>results/report.md
cat results/report.md
exit "$failed"

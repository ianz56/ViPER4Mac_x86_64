#!/usr/bin/env bash
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
    printf 'This diagnostic collector must be run on macOS.\n' >&2
    exit 1
fi

timestamp="$(date '+%Y%m%d-%H%M%S')"
output="${1:-"$HOME/Desktop/ViPER4Mac-diagnostics-$timestamp.txt"}"
mkdir -p "$(dirname "$output")"
umask 077

{
    printf '%s\n' 'ViPER4Mac audio diagnostics' "Generated: $(date)"
    printf '\n%s\n' '=== macOS ==='
    sw_vers
    printf 'Architecture: '
    uname -m

    printf '\n%s\n' '=== CoreAudio devices ==='
    system_profiler SPAudioDataType

    printf '\n%s\n' '=== Shared-memory ring ==='
    if [[ -e /tmp/viper4mac_ring.bin ]]; then
        stat -f 'inode=%i mode=%Sp bytes=%z modified=%Sm' /tmp/viper4mac_ring.bin
    else
        printf '%s\n' '(ring file not present)'
    fi

    printf '\n%s\n' '=== Relevant processes ==='
    pgrep -alf 'ViPER4Mac|coreaudiod' || true

    for log_file in \
        "$HOME/Library/Logs/ViPER4Mac/viper.log" \
        "$HOME/Library/Logs/ViPER4Mac/viper.old.log" \
        "/Library/Logs/ViPER4Mac/driver.log" \
        "/Library/Logs/ViPER4Mac/driver.old.log"
    do
        printf '\n=== Log: %s ===\n' "$log_file"
        if [[ -r "$log_file" ]]; then
            tail -n 1000 "$log_file"
        else
            printf '%s\n' '(not present or not readable)'
        fi
    done
} >"$output" 2>&1

chmod 600 "$output"
printf 'Diagnostic report created: %s\n' "$output"

#!/usr/bin/env bash
# Plays the Night Shift episodes in docs/night-shift against a real ledger, and
# checks that every line the ledger is quoted as saying is what it really says.
#
# Usage: tools/night-shift.sh play [n]     read an episode; every close is run live
#        tools/night-shift.sh check [f..]  compare all quotes (used by ./build.sh test)
#        tools/night-shift.sh retake [n]   run it again and write the real output
#                                          into the script, after a wanted change
#
# In an episode file, a "sends" block is one agent's input to ledgerbol-inbox
# BUILD, and a "console" block holds commands ("$ ...") with their output. A line
# "..." in the output stands for any lines left out. ledgerbol-batch empties the
# inbox afterwards. Each episode gets its own temporary ledger. No network.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODE="${1:-}"
[ $# -gt 0 ] && shift
[ -x "$ROOT/bin/ledgerbol-batch" ] || { echo "FAIL: run ./build.sh first" >&2; exit 1; }
export PATH="$ROOT/bin:$PATH"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ledgerbol-night-shift.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

GREEN=''; AMBER=''; PLAIN=''
if [ "$MODE" = play ] && [ -t 1 ]; then
    GREEN=$'\033[32m'; AMBER=$'\033[33m'; PLAIN=$'\033[0m'
fi

ledgerbol-batch() { command ledgerbol-batch "$@"; local rc=$?; rm -f inbox/*; return $rc; }

# Runs one command in this shell, so that cd lasts. The output goes to TOOK.
run_line() {
    set +e
    eval "$1" > "$WORK/out" 2>&1 < /dev/null
    set -e
    TOOK="$(sed 's/[[:space:]]*$//' "$WORK/out")"
}

# Compares the real output with the quoted one, where "..." leaves lines out.
same() { # <real> <quoted>
    local pattern
    pattern="$(printf '%s\n' "$2" | sed 's/[^[:alnum:][:space:]]/\\&/g; s/^\\\.\\\.\\\.$/*/')"
    # shellcheck disable=SC2053
    [[ "$1" == $pattern ]]
}

finish_command() {
    [ -n "$CMD" ] || return 0
    run_line "$CMD"
    QUOTES=$((QUOTES + 1))
    case "$MODE" in
        play)
            [ -z "$TOOK" ] || printf '%s\n' "$GREEN$TOOK$PLAIN" ;;
        retake)
            # A quote with lines left out is kept if it is still true
            if [[ $'\n'"$SAID"$'\n' == *$'\n...\n'* ]] && same "$TOOK" "$SAID"; then TOOK="$SAID"; fi
            [ -z "$TOOK" ] || printf '%s\n' "$TOOK" >> "$WORK/script" ;;
        check)
            if ! same "$TOOK" "$SAID"; then
                echo "FAIL: $NAME line $CMD_LINE: the ledger no longer says this"
                echo "  \$ $CMD"
                diff <(printf '%s\n' "$SAID") <(printf '%s\n' "$TOOK") | sed 's/^</  script:/; s/^>/  ledger:/' || true
                BAD=$((BAD + 1))
            fi ;;
    esac
    CMD=''; SAID=''
}

episode() { # <file>
    local line block='' n=0 agent
    NAME="$(basename "$1")"; CMD=''; SAID=''; CMD_LINE=0; QUOTES=0; BAD=0
    STAGE="$(mktemp -d "$WORK/ep.XXXXXX")"
    mkdir "$STAGE/bank"; cd "$STAGE/bank"
    mkdir inbox master reports schedules
    : > "$WORK/script"
    while IFS= read -r line <&3 || [ -n "$line" ]; do
        n=$((n + 1)); line="${line%$'\r'}"
        if [ -n "$block" ] && [ "$line" = '```' ]; then
            if [ "$block" = console ]; then
                finish_command
            elif [ "$block" = sends ]; then
                agent="$(sed -n '1s/^H|\([^|]*\)|.*/\1/p' "$WORK/pipe")"
                [ -n "$agent" ] || { echo "FAIL: $NAME line $n: a sends block starts with an H line"; exit 1; }
                run_line "ledgerbol-inbox BUILD '$WORK/pipe' 'inbox/$agent.txn'"
                [[ "$TOOK" == "INBOX BUILD OK"* ]] || { echo "FAIL: $NAME line $n: $TOOK"; exit 1; }
            fi
            block=''
            if [ "$MODE" = retake ]; then printf '%s\n' "$line" >> "$WORK/script"; fi
            continue
        fi
        case "$block" in
            '')
                case "$line" in
                    '```sends') block=sends; : > "$WORK/pipe" ;;
                    '```console') block=console ;;
                    '```'*) block=other ;;
                esac
                if [ "$MODE" = play ]; then
                    if [ -z "$block" ]; then printf '%s\n' "$line" | sed 's/\*\*//g; s/^#* *//; s/^&gt;/>/; s/\\$//' ; fi
                    case "$line" in '## '*) if [ -t 0 ] && [ -t 1 ]; then read -r -p "[Enter] " _; fi ;; esac
                fi ;;
            sends)
                printf '%s\n' "$line" >> "$WORK/pipe"
                if [ "$MODE" = play ]; then printf '%s\n' "$AMBER$line$PLAIN"; fi ;;
            console)
                if [[ "$line" == '$ '* ]]; then
                    finish_command
                    CMD="${line#\$ }"; CMD_LINE=$n
                    if [ "$MODE" = play ]; then printf '%s\n' "$AMBER$line$PLAIN"; fi
                    if [ "$MODE" = retake ]; then printf '%s\n' "$line" >> "$WORK/script"; fi
                    continue
                fi
                SAID="${SAID:+$SAID$'\n'}$line"
                continue ;;
            other)
                if [ "$MODE" = play ]; then printf '%s\n' "$line"; fi ;;
        esac
        if [ "$MODE" = retake ]; then printf '%s\n' "$line" >> "$WORK/script"; fi
    done 3< "$1"
    [ -z "$block" ] || { echo "FAIL: $NAME: the last block is not closed"; exit 1; }
    [ "$QUOTES" -gt 0 ] || { echo "FAIL: $NAME: no command was run"; exit 1; }
    cd "$ROOT"
}

pick() { # <n or nothing>: the matching episode files
    local f found=0
    for f in "$ROOT"/docs/night-shift/episode-"${1:-}"*.md; do
        if [ -f "$f" ]; then found=1; printf '%s\n' "$f"; fi
    done
    [ "$found" = 1 ] || { echo "FAIL: no such episode" >&2; return 1; }
}

case "$MODE" in
    play)
        file="$(pick "${1:-1}")"
        episode "$file" ;;
    check)
        if [ $# -eq 0 ]; then files="$(pick)"; mapfile -t list <<< "$files"; else list=("$@"); fi
        total=0
        for file in "${list[@]}"; do
            file="$(cd "$(dirname "$file")" && pwd)/$(basename "$file")"
            episode "$file"
            if [ "$BAD" -eq 0 ]; then echo "PASS: $NAME: all $QUOTES commands said what the script says"; fi
            total=$((total + BAD))
        done
        [ "$total" -eq 0 ] ;;
    retake)
        files="$(pick "${1:-}")"
        while IFS= read -r file <&4; do
            episode "$file"
            cat "$WORK/script" > "$file"
            echo "RETAKE: $NAME, $QUOTES commands. Read it again: is it still true, and still funny?"
        done 4<<< "$files" ;;
    *)
        sed -n '5,8s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 2 ;;
esac

#!/usr/bin/env bash
set -euo pipefail

# Script di raccolta diagnostica avanzata per Window Maker e Telegram
# Da eseguire come root: sudo ./collect_debug_info.sh

OUTPUT_FILE="/tmp/wmaker_debug_dump.txt"

main() {
    local wmaker_pid=""
    local telegram_pid=""

    if [[ "$(id -u)" -ne 0 ]]; then
        echo "ATTENZIONE: Questo script richiede privilegi di root per accedere a gdb e /proc dei processi." >&2
        echo "Esegui: sudo $0" >&2
        exit 1
    fi

    echo "=== Avvio raccolta dati diagnostici Window Maker e Telegram ==="
    echo "Report salvato in: ${OUTPUT_FILE}"

    # Abilita ptrace temporaneamente per consentire l'ispezione non-root
    echo "Configurazione sysctl kernel.yama.ptrace_scope = 0..."
    sysctl -w kernel.yama.ptrace_scope=0 || true

    wmaker_pid="$(pgrep -f '/opt/wmaker/bin/wmaker --for-real' | head -n 1 || true)"
    if [[ -z "${wmaker_pid}" ]]; then
        wmaker_pid="$(pgrep -f 'wmaker --for-real' | head -n 1 || true)"
    fi

    telegram_pid="$(pgrep -f 'Telegram' | head -n 1 || true)"

    {
        echo "================================================================="
        echo "DIAGNOSTIC REPORT: $(date -Iseconds)"
        echo "================================================================="
        echo "Window Maker PID: ${wmaker_pid:-NON TROVATO}"
        echo "Telegram PID:     ${telegram_pid:-NON TROVATO}"
        echo ""

        if [[ -n "${wmaker_pid}" ]]; then
            echo "--- [1] KERNEL STACK WMAKER (PID ${wmaker_pid}) ---"
            cat "/proc/${wmaker_pid}/stack" 2>/dev/null || true
            echo ""

            echo "--- [2] GDB BACKTRACE WMAKER (PID ${wmaker_pid}) ---"
            gdb -batch \
                -ex "set pagination off" \
                -ex "thread apply all bt" \
                -ex "printf \"\n=== STATIC & GLOBAL VARIABLES ===\n\"" \
                -ex "p 'src/snihost.c'::sni_state" \
                -ex "p 'src/snihost.c'::sni_state ? *'src/snihost.c'::sni_state : 0" \
                -ex "p wTelemetry.modal_ns" \
                -ex "p wTelemetry.dispatch_depth" \
                -p "${wmaker_pid}" 2>&1 || true
            echo ""
        fi

        if [[ -n "${telegram_pid}" ]]; then
            echo "--- [3] KERNEL STACK TELEGRAM (PID ${telegram_pid}) ---"
            cat "/proc/${telegram_pid}/stack" 2>/dev/null || true
            echo ""

            echo "--- [4] GDB BACKTRACE TELEGRAM (PID ${telegram_pid}) ---"
            gdb -batch \
                -ex "set pagination off" \
                -ex "thread apply all bt 5" \
                -p "${telegram_pid}" 2>&1 || true
            echo ""
        fi

        echo "--- [5] X11 WINDOW PROPERTIES & TREE ---"
        export DISPLAY=:0
        echo "Root _NET_CURRENT_DESKTOP, _NET_ACTIVE_WINDOW:"
        xprop -root _NET_CURRENT_DESKTOP _NET_ACTIVE_WINDOW _NET_CLIENT_LIST 2>&1 || true
        echo ""

        echo "Window 0x400428 (menu):"
        xwininfo -id 0x400428 -all 2>&1 || true
        xprop -id 0x400428 2>&1 || true
        echo ""

        echo "Window 0x2e00011 (Telegram):"
        xwininfo -id 0x2e00011 -all 2>&1 || true
        xprop -id 0x2e00011 2>&1 || true
        echo ""

        echo "--- [6] WMAKER RECENT LATENCY SPIKES ---"
        cat /run/user/1000/wmaker/latency_spikes.log 2>/dev/null || true
        echo ""

    } > "${OUTPUT_FILE}"

    echo "Raccolta completata con successo in ${OUTPUT_FILE}!"
}

main "$@"

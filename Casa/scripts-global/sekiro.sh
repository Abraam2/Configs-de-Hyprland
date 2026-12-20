#!/bin/bash
# Uso:
#   sekiro.sh -2              -> abre el menú y deja el cursor en el 2º boss
#   sekiro.sh -2 -go          -> igual, y entra al combate (vale también go)
#   sekiro.sh -2 -auto [N]    -> bucle: entra, espera a morir y reaparecer, repite (máx N, 50 por defecto)
#   sekiro.sh calib [espera]  -> eliges 3 píxeles de la escena de reaparición
#   sekiro.sh check           -> 10 s mostrando SI/no y ms por comprobación
#   sekiro.sh probe X Y       -> imprime el RGB de un píxel
#       Casitillo Ashina - Puesto de vigilancia
set -u

# ===== CONFIG =====
KEY_E=18
KEY_UP=103
KEY_DOWN=108
KEY_ENTER=28

STEP=0.20         # pausa entre pulsaciones (s); sube a 0.35 si se come teclas
START_DELAY=3     # segundos para enfocar el juego
CONFIRM_DELAY=0.1 # pausa entre los dos Enter finales (aviso de confirmación)

# Teclas hasta la lista de recuerdos, cada una "tecla:pausa después": E, arriba, Enter.
PRE_KEYS=("$KEY_E:1.2" "$KEY_UP:0" "$KEY_ENTER:0.1")

TOL=30          # tolerancia de color (0-255) por canal
HITS_NEEDED=2   # comprobaciones seguidas para dar por buena la reaparición
AFTER_RESPAWN=0 # pausa extra tras detectar la reaparición, antes de actuar
SIGFILE=~/.sekiro-signature
SHOT=/dev/shm/sekiro-shot.ppm
# ==================

WARNED=0
warn() {
    [ "$WARNED" = 1 ] || {
        echo "AVISO: $1" >&2
        WARNED=1
    }
}

key() {
    ydotool key "$1:1"
    sleep 0.08
    ydotool key "$1:0"
    sleep "$STEP"
}
px() { grim -g "$1,$2 1x1" -t ppm - | tail -c 3 | od -An -tu1 | xargs; }
lap() { awk -v a="$(date +%s.%N)" -v b="$T0" -v m="$1" 'BEGIN { printf "%5.1f s  %s\n", a - b, m }'; }

menu() { # $1 = N, $2 = go|-go (opcional)
    for k in "${PRE_KEYS[@]}"; do
        key "${k%%:*}"
        sleep "${k##*:}"
    done
    for ((i = 1; i < $1; i++)); do key "$KEY_DOWN"; done
    if [ "${2:-}" = "go" ] || [ "${2:-}" = "-go" ]; then
        key "$KEY_ENTER"
        sleep "$CONFIRM_DELAY"
        key "$KEY_ENTER"
    fi
}

# --- detección por píxeles: una captura de pantalla por comprobación ---
grab() {
    local size
    grim -t ppm "$SHOT" || return 1
    HDR=$(head -n3 "$SHOT" | wc -c)
    read -r W H <<<"$(head -n2 "$SHOT" | tail -n1)"
    size=$(stat -c %s "$SHOT")
    if [ -z "${W:-}" ] || [ -z "${H:-}" ] || ((size < HDR + W * H * 3)); then
        warn "captura incompleta (${size} bytes)"
        return 1
    fi
}
pxs() { od -An -tu1 -j $((HDR + ($2 * W + $1) * 3)) -N3 "$SHOT" 2>/dev/null | xargs; }
near() { ((($1 > $2 ? $1 - $2 : $2 - $1) <= TOL)); }

at_idol() { # 0 si TODOS los puntos de la firma coinciden
    grab || return 1
    local s pos want x y r g b wr wg wb
    for s in "${SIGNATURE[@]}"; do
        pos=${s%%:*}
        want=${s#*:}
        x=${pos%,*}
        y=${pos#*,}
        if ((x >= W || y >= H)); then
            warn "el punto $pos queda fuera de la captura (${W}x${H})"
            return 1
        fi
        read -r r g b <<<"$(pxs "$x" "$y")"
        [ -n "${b:-}" ] || {
            warn "no pude leer el píxel $pos"
            return 1
        }
        read -r wr wg wb <<<"$want"
        near "$r" "$wr" && near "$g" "$wg" && near "$b" "$wb" || return 1
    done
}

wait_idol() { # espera a ver la escena de reaparición HITS_NEEDED veces seguidas
    local hits=0
    while true; do
        if at_idol; then hits=$((hits + 1)); else hits=0; fi
        ((hits >= HITS_NEEDED)) && return 0
        sleep 0.05
    done
}

wait_gone() { # espera a que la escena de reaparición deje de verse (carga/arena)
    local misses=0
    while true; do
        if at_idol; then misses=0; else misses=$((misses + 1)); fi
        ((misses >= 3)) && return 0
        sleep 0.05
    done
}

load_sig() {
    [ -s "$SIGFILE" ] || {
        echo "Falta calibrar: $0 calib"
        exit 1
    }
    mapfile -t SIGNATURE <"$SIGFILE"
}

calib() { # $1 = segundos de espera antes del selector
    sleep "${1:-5}"
    : >"$SIGFILE"
    local pos
    for _ in 1 2 3; do
        pos=$(slurp -p -f "%x,%y") || exit 1
        echo "$pos:$(px "${pos%,*}" "${pos#*,}")" >>"$SIGFILE"
    done
    echo "Guardado en $SIGFILE:"
    cat "$SIGFILE"
}

check() {
    load_sig
    sleep "$START_DELAY"
    local t0 t1 r
    for _ in $(seq 40); do
        t0=$(date +%s%N)
        if at_idol; then r="SI"; else r="no"; fi
        t1=$(date +%s%N)
        echo "$r  ($(((t1 - t0) / 1000000)) ms)"
        sleep 0.1
    done
}

auto() { # $1 = N (posición del boss), $2 = máx intentos
    load_sig
    for ((n = 1; n <= $2; n++)); do
        T0=$(date +%s.%N)
        echo "Intento $n/$2"
        menu "$1" go
        lap "dentro del boss"
        wait_gone
        lap "escena de la estatua desaparecida"
        wait_idol
        lap "reaparición detectada"
        sleep "$AFTER_RESPAWN"
    done
}

case "${1:-}" in
probe) while true; do
    px "$2" "$3"
    sleep 0.5
done ;;
calib)
    calib "${2:-5}"
    exit 0
    ;;
check)
    check
    exit 0
    ;;
-[0-9]*) N=${1#-} ;;
*)
    echo "uso: $0 -N [go|-go|auto|-auto [máx]] | calib [espera] | check | probe X Y"
    exit 1
    ;;
esac

sleep "$START_DELAY"
case "${2:-}" in
auto | -auto) auto "$N" "${3:-50}" ;;
go | -go) menu "$N" go ;;
*) menu "$N" ;;
esac
echo "Listo."

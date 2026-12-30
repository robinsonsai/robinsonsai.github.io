#!/bin/bash
# Old iPad as an EXTRA screen. Linux with X11 (Mint, Ubuntu, Debian). Needs Sunshine on this computer and Moonlight on the iPad.
#   ./second-screen.sh check   look only: what is ready and what is missing
#   ./second-screen.sh setup   ONE time: make the computer believe a monitor is plugged in (asks first, needs your password and a restart)
#   ./second-screen.sh start   put the fake screen beside the real one and start Sunshine
#   ./second-screen.sh stop    stop Sunshine and switch the fake screen off
#   ./second-screen.sh undo    remove the one-time setting again
# You can change: SIZE=1024x768 (old iPads are 4:3)  SIDE=right-of (or left-of, above, below)   e.g.  SIZE=1280x960 ./second-screen.sh start
# DRY=1 ./second-screen.sh start   only shows the commands
SIZE="${SIZE:-1024x768}"; SIDE="${SIDE:-right-of}"; CONF=/etc/default/grub.d/ipad-monitor.cfg; LOG="$HOME/.ipad-monitor.log"
run() { if [ -n "$DRY" ]; then echo "would run: $*"; else "$@"; fi; }
forced() { grep -oE 'video=[A-Za-z]+(-[A-Z])?-[0-9]+:[^ ]*e( |$)' /proc/cmdline | head -1 | sed -E 's/video=([^:]*):.*/\1/'; }
free_port() { for k in HDMI-A DP DVI; do for d in /sys/class/drm/card*-"$k"-*; do [ -e "$d/status" ] && [ "$(cat "$d/status")" = disconnected ] && basename "$d" | sed -E 's/^card[0-9]+-//' && return; done; done; }
screens() { xrandr --query 2>/dev/null | awk '$2=="connected"{print $1}'; }
fake() { local p n; p=$(forced); [ -n "$p" ] || return; for n in "${p/-A-/-}" "$p" "$(echo "${p/-A-/-}" | tr -d -)"; do screens | grep -qx -- "$n" && { echo "$n"; return; }; done; }
real() { local f; f=$(fake); { screens | grep -E '^(eDP|LVDS)'; screens; } | grep -vx -- "$f" | head -1; }
case "$1" in
  check)
    [ "$XDG_SESSION_TYPE" = wayland ] && echo "PROBLEM: this is a Wayland session. Choose an X11 (Xorg) session at the login screen."
    command -v xrandr >/dev/null && echo "ok: xrandr" || echo "MISSING: xrandr (sudo apt install x11-xserver-utils)"
    command -v sunshine >/dev/null && echo "ok: Sunshine" || echo "MISSING: Sunshine. Get the .deb for your system: https://github.com/LizardByte/Sunshine/releases"
    [ -n "$(forced)" ] && echo "ok: fake monitor on port $(forced)" || { p=$(free_port); [ -n "$p" ] && echo "TO DO: ./second-screen.sh setup (free port: $p)" || echo "PROBLEM: no free monitor port found"; }
    echo "real screen: $(real)   fake screen: $(fake)";;
  setup)
    [ -n "$(forced)" ] && { echo "Already done: fake monitor on port $(forced)."; exit 0; }
    [ -f "$CONF" ] && { echo "The setting is saved, but not active yet. Restart the computer."; exit 0; }
    p=$(free_port); [ -n "$p" ] || { echo "No free monitor port found. Stopped."; exit 1; }
    command -v update-grub >/dev/null || { echo "This system has no update-grub. Add this to your kernel options by hand: video=$p:1920x1080@60e"; exit 1; }
    echo "I will add this start setting: video=$p:1920x1080@60e   (file: $CONF). ./second-screen.sh undo removes it."
    read -r -p "Continue? (y/n) " a; [ "$a" = y ] || { echo "Nothing changed."; exit 0; }
    run sudo mkdir -p "$(dirname $CONF)"
    [ -n "$DRY" ] && echo "would write $CONF" || echo "GRUB_CMDLINE_LINUX_DEFAULT=\"\$GRUB_CMDLINE_LINUX_DEFAULT video=$p:1920x1080@60e\"" | sudo tee "$CONF" >/dev/null || exit 1
    run sudo update-grub && echo "Done. Restart the computer, then: ./second-screen.sh start";;
  start)
    command -v sunshine >/dev/null || { echo "Sunshine is not installed. Run: ./second-screen.sh check"; exit 1; }
    f=$(fake); r=$(real); [ -n "$f" ] || { echo "No fake monitor yet. Run: ./second-screen.sh setup (one time), then restart."; exit 1; }
    [ -n "$r" ] || { echo "Cannot find the real screen."; exit 1; }
    pgrep -x sunshine >/dev/null && { echo "Sunshine is already running. First: ./second-screen.sh stop"; exit 1; }
    if ! xrandr --query | awk -v f="$f" '$1==f{on=1;next} /connected/{on=0} on{print $1}' | grep -qx -- "$SIZE"; then   # the fake monitor does not know this size yet: teach it
      m=$(cvt "${SIZE%x*}" "${SIZE#*x}" 60 | sed -n 's/^Modeline "[^"]*" *//p'); [ -n "$m" ] || { echo "Cannot make the size $SIZE."; exit 1; }
      run xrandr --newmode "ipad_$SIZE" $m 2>/dev/null; run xrandr --addmode "$f" "ipad_$SIZE"; SIZE="ipad_$SIZE"
    fi
    run xrandr --output "$r" --auto --primary --output "$f" --mode "$SIZE" "--$SIDE" "$r" || { echo "The size $SIZE did not work. See the list with: xrandr"; exit 1; }
    n=$(($(screens | grep -nx -- "$f" | cut -d: -f1) - 1))                       # Sunshine counts the screens from 0
    [ -n "$DRY" ] && { echo "would run: sunshine output_name=$n"; exit 0; }
    nohup sunshine "output_name=$n" > "$LOG" 2>&1 &
    sleep 3; pgrep -x sunshine >/dev/null || { echo "Sunshine did not start. Last lines:"; tail -5 "$LOG"; exit 1; }
    echo "Ready. On the iPad open Moonlight, choose this computer, then Desktop. The first time: type the PIN at https://localhost:47990";;
  stop) run pkill -x sunshine; f=$(fake); r=$(real); [ -n "$f" ] && [ -n "$r" ] && run xrandr --output "$r" --auto --primary --output "$f" --off; echo "Stopped.";;
  undo) [ -f "$CONF" ] || { echo "Nothing to undo: $CONF does not exist. (If you typed the video= setting into /etc/default/grub by hand, remove it there.)"; exit 0; }
    run sudo rm "$CONF" && run sudo update-grub && echo "Removed. Restart the computer.";;
  *) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//';;
esac

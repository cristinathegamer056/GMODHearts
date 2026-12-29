#!/bin/bash
# GMODHearts Setup for the Steam Deck: double-click "GMODHearts Setup", or: bash setup.sh      As text, without the window: bash setup.sh --text
# It installs nothing in the system, needs no password and no internet. Everything it makes is in this folder, and at the end in your Garry's Mod.
T="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"; PY="$T/kit/python/bin/python3"; P="$T/repo/tools/deck/player"
wait_() { [ -t 0 ] && read -r -p "Press Enter to close. " _; exit "$1"; }
# say it and end. After a double-click there is no console: then in a little window of the Deck's own
no() {
    echo "$1"; [ -t 0 ] && wait_ 2
    if command -v kdialog > /dev/null; then kdialog --title "GMODHearts Setup" --error "$1"; elif command -v zenity > /dev/null; then zenity --error --title="GMODHearts Setup" --text="$1"; fi
    exit 2
}
[ "$(id -u)" = 0 ] && no "Please start it without sudo."
[ "$(uname -m)" = x86_64 ] || no "This Setup is for the Steam Deck and other 64-bit PCs."
[ -f "$PY" ] && [ -f "$P/setup.py" ] || no "This folder is not complete. Please unpack the whole download again: right-click the file, then Extract."
# (some ways of unpacking lose the marks that let a program run)
[ -x "$PY" ] || chmod -R u+x "$T/kit" 2>/dev/null
[ -x "$PY" ] || no "Programs cannot run in this folder. Please move it into your Downloads folder and start it there."
unset PYTHONHOME PYTHONPATH LD_LIBRARY_PATH LD_PRELOAD TCL_LIBRARY TK_LIBRARY
cd "$T" || wait_ 2
if [ "$1" = --text ]; then shift; "$PY" -I -B "$P/setup.py" --run "$@"; wait_ $?; fi
if [ -n "$DISPLAY" ]; then
    "$PY" -I -B "$P/window.py" --top "$T" "$@" 2>> "$T/window.log"; rc=$?
    [ $rc = 0 ] && exit 0
fi
# the window could not open: the same Setup as text, in a console
if [ -t 1 ]; then "$PY" -I -B "$P/setup.py" --run "$@"; wait_ $?; fi
for c in konsole xterm; do command -v $c > /dev/null && exec $c -e bash "$T/setup.sh" --text "$@"; done
exit 1

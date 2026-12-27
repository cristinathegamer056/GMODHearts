#!/bin/bash
# Plain test: exits 0 on pass, 1 on fail. Run (Git Bash or Linux): bash tools/tests/deck_script_test.sh   (DeckCopy.Tests.ps1 runs it too)
# The Steam Deck's part of "Copy for my Steam Deck" (tools/deck/copy-to-deck.sh) against a made-up Steam folder, stick and SD card, all under the temp folder.
# It is stopped with kill -9 at chosen places: a stand-in for mv / cp / sha256sum, first on the PATH, does its work and then kills the script.
here=$(cd "$(dirname "$0")" && pwd); script="$here/../deck/copy-to-deck.sh"
export MSYS=winsymlinks:sys CYGWIN=winsymlinks:sys   # (Git Bash: ln -s makes a real link)
root=$(mktemp -d "${TMPDIR:-/tmp}/decktest.XXXXXX") || exit 1
trap 'kill $game 2>/dev/null; rm -rf "$root"' EXIT
fail=0; game=
check() { if [ "$2" = 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; echo "$out" | tail -n 25 | sed 's/^/     | /'; fail=$((fail + 1)); fi; }
ok() { "$@" >/dev/null 2>&1; echo $?; }
no() { if "$@" >/dev/null 2>&1; then echo 1; else echo 0; fi; }
put() { mkdir -p "$(dirname "$1")"; printf '%s' "${2-x}" > "$1"; }
sha() { sha256sum < "$1" | cut -c1-64; }
tree() { (cd "$1" 2>/dev/null && find . -type f -print0 | sort -z | xargs -0 -r sha256sum); }

new_steam() {   # a home with Steam in it; $1 = where Garry's Mod is: home (default) or card
    rm -rf "$root/home" "$root/media"; home="$root/home"; steam="$home/.local/share/Steam"; lib="$steam"
    mkdir -p "$steam/steamapps/common" "$home/.steam" "$root/media"; ln -s "$steam" "$home/.steam/steam"
    [ "$1" = card ] && lib="$root/media/deck/my card"
    mkdir -p "$lib/steamapps/common"; gm="$lib/steamapps/common/GarrysMod"
    put "$gm/garrysmod/gameinfo.txt"; put "$gm/garrysmod/addons/other/addon.json" 'another addon'; put "$lib/steamapps/appmanifest_4000.acf"
    printf '"libraryfolders"\n{\n\t"0"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n\t"1"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n}\n' "$steam" "$lib" > "$steam/steamapps/libraryfolders.vdf"
    addon="$gm/garrysmod/addons/kh2sora"; new="$gm/garrysmod/gmodhearts-new"; kept="$home/GMODHearts-your-files-kept"
}
new_stick() {   # $1 = version text; as tools/DeckCopy.ps1 makes it
    stick="$root/stick of mine/GMODHearts-for-my-Steam-Deck"; rm -rf "$stick"; mkdir -p "$stick"; cp "$script" "$stick/copy-to-deck.sh" 2>/dev/null
    put "$stick/kh2sora/addon.json" '{}'; put "$stick/kh2sora/lua/autorun/kh2sora_init.lua" "init $1"; put "$stick/kh2sora/models/kh2sora/sora body.mdl" "model $1"
    put "$stick/kh2sora/only_$1.txt" "$1"; for i in 1 2 3 4 5; do put "$stick/kh2sora/sound/$i.wav" "sound $i"; done
    { printf '# GMODHearts Setup: the files it put here and their sha256. It deletes or replaces only these, and only while they are unchanged.\r\n'
      (cd "$stick/kh2sora" && find . -type f | sort | while read -r f; do printf '%s %s\r\n' "$(sha "$f")" "$(echo "${f#./}" | tr / '\\')"; done); } > "$root/list.txt"; mv "$root/list.txt" "$stick/kh2sora/gmodhearts-setup.txt"
    seal
}
seal() {
    ( cd "$stick" && what=kh2sora; [ ! -d pad ] || what='kh2sora pad'; n=$(find $what -type f | wc -l) && b=$(find $what -type f -exec cat {} + | wc -c)
      { echo '# GMODHearts, for your own Steam Deck'; echo "# files $((n))"; echo "# bytes $((b))"; find $what -type f | sort | while read -r f; do echo "$(sha "$f")  $f"; done; echo '# end'; } > "$root/files"; mv "$root/files" files.sha256 )
}
run() { out=$(cd / && HOME="$home" GMODHEARTS_MEDIA="$root/media" PATH="${shim:+$shim:}$PATH" bash "$stick/copy-to-deck.sh" "$@" </dev/null 2>&1); code=$?; }
whole() { (cd "$gm/garrysmod/addons" && grep '  kh2sora/' "$stick/files.sha256" | sha256sum -c --status) && [ ! -e "$new" ]; }
shim_kill() {   # $1 program, $2 at its how manyeth call, $3 before|after: kill -9 the script there. Its number is in owner.txt ($PPID may be a subshell of it)
    shim="$root/shim"; rm -rf "$shim"; mkdir -p "$shim"; local real; real=$(command -v "$1")
    printf '#!/bin/bash\nc="%s/count"; n=$(( $(cat "$c" 2>/dev/null) + 1 )); echo $n > "$c"\nif [ $n = %s ]; then [ %s = after ] && "%s" "$@"; kill -9 "$(cat "%s/owner.txt")"; sleep 0.3; exit 1; fi\nexec "%s" "$@"\n' "$shim" "$2" "$3" "$real" "$new" "$real" > "$shim/$1"; chmod +x "$shim/$1"
}

# ---- fresh
new_steam; new_stick one; before=$(tree "$stick"); run
check 'fresh: copied, every file checked, nothing left over' "$([ $code = 0 ] && ok whole)"
check 'fresh: says that it is done and how to go on' "$(ok grep -q 'Become Sora' <<< "$out")"
check 'the other addon is as it was' "$([ "$(cat "$gm/garrysmod/addons/other/addon.json")" = 'another addon' ]; echo $?)"
check 'the stick is only read' "$([ "$(tree "$stick")" = "$before" ]; echo $?)"
stamp=$(stat -c %Y.%i "$addon/addon.json"); run
check 'again: everything is there already, nothing is copied' "$([ $code = 0 ] && grep -q 'already' <<< "$out" && [ "$(stat -c %Y.%i "$addon/addon.json")" = "$stamp" ]; echo $?)"

# ---- an SD card
new_steam card; run; check 'Garrys Mod on an SD card, from its list' "$([ $code = 0 ] && ok whole)"
new_steam card; rm "$steam/steamapps/libraryfolders.vdf"; run; check 'an SD card that its list does not name' "$([ $code = 0 ] && ok whole)"
new_steam card; put "$steam/steamapps/common/GarrysMod/garrysmod/gameinfo.txt"; run
check 'an old folder without its mark at home: the installed one on the card is taken' "$([ $code = 0 ] && [ ! -e "$steam/steamapps/common/GarrysMod/garrysmod/addons" ] && ok whole)"
new_steam; rm -r "$gm"; run; check 'no Garrys Mod: says so, exit 2' "$([ $code = 2 ] && grep -qi "install garry.s mod" <<< "$out"; echo $?)"
mkdir -p "$root/else"; put "$root/else/Garrys Mod/garrysmod/gameinfo.txt"; gm="$root/else/Garrys Mod"; new="$gm/garrysmod/gmodhearts-new"; run "$gm"
check 'the folder can be given' "$([ $code = 0 ] && ok whole)"

# ---- an update
new_steam; new_stick one; run; put "$addon/my own.txt" mine; put "$addon/lua/mine/a.lua" 'my lua'; put "$addon/sound/2.wav" 'my sound'; put "$addon/only_one.txt" 'one'
new_stick two; run
check 'update: whole, and what only the old version had is gone' "$([ $code = 0 ] && [ ! -e "$addon/only_one.txt" ] && ok whole)"
check 'update: the players own files stay' "$([ "$(cat "$addon/my own.txt")$(cat "$addon/lua/mine/a.lua")" = 'minemy lua' ]; echo $?)"
check 'update: a file the player had changed is kept aside, and he is told' "$([ "$(cat "$kept/sound/2.wav")" = 'my sound' ] && grep -qF "$kept" <<< "$out"; echo $?)"
put "$addon/sound/2.wav" 'my second'; new_stick one; run
check 'a second kept file never takes the place of the first' "$([ "$(cat "$kept/sound/2.wav")" = 'my sound' ] && [ "$(cat "$kept/sound/2.wav.2")" = 'my second' ]; echo $?)"

# ---- not ours, links
new_steam; put "$addon/lua/x.lua" 'somebody'; before=$(tree "$gm"); run; check 'a folder kh2sora that is not from Setup is not touched' "$([ $code = 2 ] && [ "$(tree "$gm")" = "$before" ]; echo $?)"
new_steam; put "$new/x" 'somebody'; before=$(tree "$gm"); run; check 'a folder gmodhearts-new that is not ours is not touched' "$([ $code = 2 ] && [ "$(tree "$gm")" = "$before" ]; echo $?)"
for what in addons addons/kh2sora gmodhearts-new; do
    new_steam; mkdir -p "$root/far"; rm -rf "$root/far"/*; put "$root/far/f" far; rm -rf "$gm/garrysmod/$what"; ln -s "$root/far" "$gm/garrysmod/$what"; run
    check "a link at $what: refused, nothing behind it is touched" "$([ $code = 2 ] && [ -L "$gm/garrysmod/$what" ] && [ "$(ls "$root/far")" = f ]; echo $?)"
done
new_steam; new_stick one; run; rm -rf "$root/far"; put "$root/far/f" far; ln -s "$root/far" "$addon/linked"; new_stick two; run
check 'a link inside the installed addon: refused, nothing changed' "$([ $code = 2 ] && [ -e "$addon/only_one.txt" ] && [ "$(ls "$root/far")" = f ] && [ ! -e "$new" ]; echo $?)"
new_steam; new_stick one; run; put "$addon/sound/2.wav" 'my sound'; rm -rf "$root/far"; mkdir "$root/far"; ln -s "$root/far" "$kept"; new_stick two; run
check 'the folder for kept files is a link: refused, nothing changed' "$([ $code = 2 ] && [ -e "$addon/only_one.txt" ] && [ -z "$(ls "$root/far")" ]; echo $?)"

# ---- a stick that is not whole
new_steam; new_stick one; run; new_stick two; was=$(tree "$addon")
printf 'damaged' > "$stick/kh2sora/sound/3.wav"; run; check 'a damaged file on the stick: named, the installed addon stays' "$([ $code = 1 ] && grep -q '3\.wav' <<< "$out" && grep -qi 'stick' <<< "$out" && [ "$(tree "$addon")" = "$was" ] && [ ! -e "$new" ]; echo $?)"
new_stick two; rm "$stick/kh2sora/sound/3.wav"; run; check 'a missing file on the stick: the same' "$([ $code = 1 ] && grep -q '3\.wav' <<< "$out" && [ "$(tree "$addon")" = "$was" ] && [ ! -e "$new" ]; echo $?)"
new_stick two; sed -i '$d' "$stick/files.sha256"; run; check 'a list that is cut off' "$([ $code = 2 ] && [ "$(tree "$addon")" = "$was" ]; echo $?)"
new_stick two; sed -i '6d' "$stick/files.sha256"; run; check 'a list with a line missing' "$([ $code = 2 ] && [ "$(tree "$addon")" = "$was" ]; echo $?)"
new_stick two; put "$root/out.txt" out; sed -i "5s/.*/$(sha "$root/out.txt")  kh2sora\/..\/..\/..\/out.txt/" "$stick/files.sha256"; run; check 'a list that points out of its folder' "$([ $code = 2 ] && [ "$(tree "$addon")" = "$was" ]; echo $?)"
new_stick two; put "$stick/kh2sora/._extra" junk; run; check 'a file on the stick that is not in the list is not copied' "$([ $code = 0 ] && [ ! -e "$addon/._extra" ] && ok whole)"

# ---- room, a running game
new_steam; new_stick one; shim="$root/shim"; rm -rf "$shim"; mkdir -p "$shim"; printf '#!/bin/bash\necho Avail; echo 10\n' > "$shim/df"; chmod +x "$shim/df"; run; shim=
check 'too little room: says how much, nothing is written' "$([ $code = 2 ] && grep -q 'free' <<< "$out" && [ ! -e "$new" ] && [ ! -e "$addon" ]; echo $?)"
(exec -a "$gm/hl2_linux" sleep 60) & game=$!; sleep 0.5; run; check 'Garrys Mod is running: refused' "$([ $code = 2 ] && grep -qi 'close' <<< "$out" && [ ! -e "$addon" ]; echo $?)"; kill $game; wait $game 2>/dev/null
(exec -a "dolphin $gm" sleep 60) & game=$!; sleep 0.5; run; check 'a file window on that folder is not the game' "$([ $code = 0 ]; echo $?)"; kill $game; wait $game 2>/dev/null; game=

# ---- the drive gets full, or something cannot be read, during an update: stand-ins that do their work badly and end with 1, as the real ones do
bad_tool() {   # $1 program, $2 its lines: "$real" is the real one
    mkdir -p "$root/shim"; printf '#!/bin/bash\nreal="%s"\n%s\n' "$(command -v "$1")" "$2" > "$root/shim/$1"; chmod +x "$root/shim/$1"
}
bad_update() { new_steam; new_stick one; run; put "$addon/my own.txt" mine; put "$addon/lua/mine/a.lua" 'my lua'; was=$(tree "$addon"); new_stick two; rm -rf "$root/shim"; }
kept_old() { [ $code = 1 ] && [ "$(tree "$addon")" = "$was" ] && [ ! -e "$new" ] && ! grep -q 'Done' <<< "$out"; }
cut='"$real" "$@"; for a in "$@"; do case "$a" in */gmodhearts-new) : > "$a/kh2sora/addon.json" ;; esac; done'
full='[[ " $* " != *" --no-preserve=mode "* ]] && exit 0; echo "cp: error writing: No space left on device" >&2; exit 1'
lost='if [ "$1" = -c ]; then exec "$real" "$@" > /dev/full; fi; exec "$real" "$@"'
bad_update; bad_tool cp "$cut; $full"; bad_tool sha256sum "$lost"; shim="$root/shim"; run; shim=
check 'the drive is full while copying, and the names of the bad files are lost: stopped, asks for room, the old addon stays' "$(kept_old && grep -q 'enough room' <<< "$out"; echo $?)"
bad_update; bad_tool cp "$cut"; bad_tool sha256sum "$lost"; shim="$root/shim"; run; shim=
check 'the check fails without naming a file: the same' "$(kept_old && grep -q 'enough room' <<< "$out"; echo $?)"
bad_update; bad_tool cp "\"\$real\" \"\$@\" || exit; $full"; shim="$root/shim"; run; shim=
check 'cp says that it failed: the same, with its words' "$(kept_old && grep -q 'enough room' <<< "$out" && grep -q 'No space left' <<< "$out"; echo $?)"
bad_update; bad_tool sha256sum 'if [ "$1" = -z ]; then "$real" "$@" > /dev/full; exit 1; fi; exec "$real" "$@"'; shim="$root/shim"; run; shim=
check 'the installed files cannot be looked at: stopped, says why, the old addon stays' "$(kept_old && grep -q 'Stopped' <<< "$out" && grep -qF "$addon" <<< "$out"; echo $?)"
bad_update; bad_tool find 'case " $* " in *" -print0 "*) "$real" "$@" | grep -zv /mine/; echo "find: ./lua/mine: Permission denied" >&2; exit 1 ;; esac; exec "$real" "$@"'; shim="$root/shim"; run; shim=
check 'a folder of the installed addon cannot be read: stopped, says why, the players files in it are not lost' "$(kept_old && grep -q 'Stopped' <<< "$out" && grep -qF "$addon" <<< "$out"; echo $?)"

# ---- stopped in the middle (kill -9), then started again
stopped() {   # $1 = words, $2 $3 $4 = where
    new_steam; new_stick one; run; put "$addon/my own.txt" mine; was=$(tree "$addon"); new_stick two; shim_kill "$2" "$3" "$4"; run; hit=$([ $code = 137 ] && echo 1); shim=
    now=$(tree "$addon"); state=mixed; [ "$now" = "$was" ] && state=old; [ -e "$addon/only_two.txt" ] && [ ! -e "$addon/only_one.txt" ] && [ -e "$addon/my own.txt" ] && state=new; [ ! -e "$addon" ] && state=none
    check "stopped $1: the installed addon is $5" "$([ "$hit" = 1 ] && [[ " $5 " == *" $state "* ]]; echo $?)"
    run; check "stopped $1: the next start makes it whole" "$([ $code = 0 ] && [ "$(cat "$addon/my own.txt")" = mine ] && [ ! -e "$addon/only_one.txt" ] && ok whole)"
}
stopped 'while copying' cp 1 after old
stopped 'while the copy is checked' sha256sum 1 before old
stopped 'while it looks for the players own files' sha256sum 2 before old
stopped 'just before the old one goes aside' mv 1 before old
stopped 'between the two renames' mv 1 after none
stopped 'just after the new one is in place' mv 2 after new
new_steam; new_stick one; run; put "$addon/my own.txt" mine; was=$(tree "$addon"); new_stick two; shim_kill mv 1 after; run; shim=; rm -r "$stick/kh2sora/sound"; run
check 'stopped between the renames, and then the stick is damaged: the old addon comes back' "$([ $code = 1 ] && [ "$(tree "$addon")" = "$was" ] && [ ! -e "$new" ]; echo $?)"
# the window is closed (hang-up) while it copies
new_steam; new_stick one; shim="$root/shim"; rm -rf "$shim"; mkdir -p "$shim"; printf '#!/bin/bash\nkill -HUP "$(cat "%s/owner.txt")"; exec "%s" "$@"\n' "$new" "$(command -v cp)" > "$shim/cp"; chmod +x "$shim/cp"; run; shim=
check 'the window is closed while it copies: it tidies up, nothing was changed' "$([ $code != 0 ] && [ ! -e "$new" ] && [ ! -e "$addon" ]; echo $?)"
# two at once: the first one is asleep in its copy
new_steam; new_stick one; shim="$root/shim"; rm -rf "$shim"; mkdir -p "$shim"; printf '#!/bin/bash\nsleep 4; exec "%s" "$@"\n' "$(command -v cp)" > "$shim/cp"; chmod +x "$shim/cp"
(run; exit $code) & first=$!; sleep 2; shim=; run; check 'a second double-click while the first one works: it steps back' "$([ $code = 2 ] && grep -qi 'already' <<< "$out"; echo $?)"; wait $first; check 'and the first one finishes' "$([ $? = 0 ] && ok whole)"

# ---- what is written has to be on the drive: a sync that fails
sync_fails() {   # the how manyeth sync ends with 1
    bad_tool sync "c=\"$root/shim/n\"; n=\$((\$(cat \"\$c\" 2>/dev/null) + 1)); echo \$n > \"\$c\"; [ \$n != $1 ] || exit 1; exec \"\$real\" \"\$@\""; shim="$root/shim"
}
count_syncs() { bad_update; bad_tool sync "echo x >> \"$root/shim/n\"; echo \"\$*\" >> \"$root/shim/what\"; exec \"\$real\" \"\$@\""; shim="$root/shim"; run; shim=; syncs=$(wc -l < "$root/shim/n"); }
count_syncs; last=$((syncs))
bad_update; sync_fails $last; run; shim=
check 'the last sync fails, after the swap: it does not say Done, and the Sora of before is still there' "$([ $code = 1 ] && ! grep -q 'Done' <<< "$out" && [ -e "$addon/only_two.txt" ] && [ "$(tree "$new/old")" = "$was" ] && grep -qF "$new/old" <<< "$out"; echo $?)"
run; check 'and the next start: all is right, and only then the old one goes' "$([ $code = 0 ] && [ -e "$addon/only_two.txt" ] && [ "$(cat "$addon/my own.txt")" = mine ] && ok whole)"
bad_update; sync_fails $last; run; shim=; printf 'lost' > "$addon/sound/3.wav"; put "$stick/kh2sora/sound/4.wav" 'damaged'; run
check 'the new one did not reach the drive, and now the stick is damaged: the Sora of before is still kept' "$([ $code = 1 ] && [ "$(tree "$new/old")" = "$was" ] && grep -qF "$new/old" <<< "$out"; echo $?)"
put "$stick/kh2sora/sound/4.wav" 'sound 4'; run
check 'and with a good stick it is made whole' "$([ $code = 0 ] && [ "$(cat "$addon/my own.txt")" = mine ] && ok whole)"
bad_update; put "$addon/sound/2.wav" 'my sound'; was=$(tree "$addon"); bad_tool sync "case \"\$*\" in *files-kept*) exit 1 ;; esac; exec \"\$real\" \"\$@\""; shim="$root/shim"; run; shim=
check 'the files kept aside do not reach their drive: stopped before the swap' "$(kept_old; echo $?)"

# ---- the old addon lies aside after a stop between the two renames: it comes back before anything else can stop the script
aside() { new_steam; new_stick one; run; put "$addon/my own.txt" mine; was=$(tree "$addon"); new_stick two; shim_kill mv 1 after; run; shim=; }
aside; sed -i '$d' "$stick/files.sha256"; run; check 'then the list on the stick is cut off: the old addon is back' "$([ $code = 2 ] && [ "$(tree "$addon")" = "$was" ] && [ ! -e "$new" ]; echo $?)"
aside; rm "$stick/files.sha256"; run; check 'then the list is gone: the old addon is back' "$([ $code = 2 ] && [ "$(tree "$addon")" = "$was" ]; echo $?)"
aside; (exec -a "$gm/hl2_linux" sleep 60) & game=$!; sleep 0.5; run; check 'then the game runs: it says where the old Sora is' "$([ $code = 2 ] && [ "$(tree "$new/old")" = "$was" ] && grep -qF "$new/old" <<< "$out"; echo $?)"; kill $game; wait $game 2>/dev/null; game=

# ---- a power cut right after the folder was made, or while it was tidied up
new_steam; new_stick one; mkdir -p "$new"; run; check 'an empty folder gmodhearts-new: a left-over, not a stranger' "$([ $code = 0 ] && ok whole)"
# (a removal takes the files of a folder in any order: the stand-in takes our mark first when it is given the whole folder, then the power is gone)
bad_update; bad_tool rm "for a in \"\$@\"; do case \"\$a\" in \"$new\"|\"$new\"/*) who=\$(cat \"$new/owner.txt\"); if [ \"\$a\" = \"$new\" ]; then \"\$real\" -f \"$new/gmodhearts-build.txt\"; else \"\$real\" -rf \"\$a\"; fi; kill -9 \$who; exit 1 ;; esac; done; exec \"\$real\" \"\$@\""; shim="$root/shim"; run; shim=; hit=$code
run; check 'the power is gone while it tidies up: the next start still knows the folder as ours' "$([ $hit = 137 ] && [ $code = 0 ] && [ -e "$addon/only_two.txt" ] && ok whole)"

# ---- a read that ends too early looks like the end of a file: the lists are counted
bad_update; bad_tool find 'case " $* " in *" -print0 "*) "$real" "$@" | grep -zv /mine/; exit 0 ;; esac; exec "$real" "$@"'; shim="$root/shim"; run; shim=
check 'the list of the installed files is too short, and nobody says so: stopped, the players files are not lost' "$(kept_old && grep -qF "$addon" <<< "$out"; echo $?)"
bad_update; bad_tool find 'case " $* " in *" -print0 "*) exit 0 ;; esac; exec "$real" "$@"'; shim="$root/shim"; run; shim=
check 'that list is empty: the same' "$(kept_old; echo $?)"
bad_update; bad_tool sha256sum 'if [ "$1" = -z ]; then "$real" "$@" | grep -zv mine; exit 0; fi; exec "$real" "$@"'; shim="$root/shim"; run; shim=
check 'the list of their sums is too short: the same' "$(kept_old && grep -qF "$addon" <<< "$out"; echo $?)"

# ---- our controller file for Garry's Mod under Proton, when the PC's copy brings it
pad_is() { printf 'MZ\0\0\1kh2pad %s SDL 2.30.9\0\0more' "$1"; }
with_pad() { mkdir -p "$stick/pad"; pad_is "$1" > "$stick/pad/gmcl_kh2pad_win64.dll"; seal; }
bin_of() { bin="$gm/garrysmod/lua/bin"; dll="$bin/gmcl_kh2pad_win64.dll"; }
pad_right() { cmp -s "$stick/pad/gmcl_kh2pad_win64.dll" "$dll"; }
new_steam; new_stick one; with_pad 3; bin_of; run
check 'controller file: put there, its folder is made, the addon too' "$([ $code = 0 ] && pad_right && [ "$(ls "$bin")" = gmcl_kh2pad_win64.dll ] && ok whole)"
check 'controller file: says that it is for Proton' "$(ok grep -q 'Proton' <<< "$out")"
stamp=$(stat -c %Y.%i "$dll" "$addon/addon.json"); run; check 'again: nothing is copied, neither the addon nor the controller file' "$([ $code = 0 ] && grep -q 'already' <<< "$out" && [ "$(stat -c %Y.%i "$dll" "$addon/addon.json")" = "$stamp" ]; echo $?)"
rm "$dll"; stamp=$(stat -c %Y.%i "$addon/addon.json"); run; check 'only the controller file is missing: only that is put there' "$([ $code = 0 ] && pad_right && [ "$(stat -c %Y.%i "$addon/addon.json")" = "$stamp" ] && ok whole)"
put "$bin/gmcl_other_win64.dll" other; with_pad 4; run; check 'an older one of ours is replaced, another module stays' "$([ $code = 0 ] && pad_right && [ "$(cat "$bin/gmcl_other_win64.dll")" = other ] && ok whole)"
rm -r "$stick/pad"; seal; was=$(sha "$dll"); run; check 'an old stick without it: works, the one that is there stays' "$([ $code = 0 ] && [ "$(sha "$dll")" = "$was" ] && ok whole)"
new_steam; new_stick one; with_pad 3; bin_of; put "$dll" 'somebody'; run; check 'a file of that name that is not ours: it stays and is named, the addon is there' "$([ $code = 0 ] && [ "$(cat "$dll")" = somebody ] && grep -qF "$dll" <<< "$out" && grep -q 'not from GMODHearts' <<< "$out" && ok whole)"
new_steam; bin_of; mkdir -p "$dll/x"; run; check 'a folder of that name: the same' "$([ $code = 0 ] && [ -d "$dll/x" ] && grep -q 'not from GMODHearts' <<< "$out" && ok whole)"
for what in lua lua/bin lua/bin/gmcl_kh2pad_win64.dll; do
    new_steam; bin_of; rm -rf "$root/far"; mkdir -p "$root/far/bin"; pad_is 1 > "$root/far/gmcl_kh2pad_win64.dll"; far=$(tree "$root/far"); mkdir -p "$(dirname "$gm/garrysmod/$what")"
    case $what in *.dll) ln -s "$root/far/gmcl_kh2pad_win64.dll" "$gm/garrysmod/$what" ;; *) ln -s "$root/far" "$gm/garrysmod/$what" ;; esac; run
    check "a link at $what: nothing is written through it, it is named, the addon is there" "$([ $code = 0 ] && [ -L "$gm/garrysmod/$what" ] && [ "$(tree "$root/far")" = "$far" ] && grep -q 'is a link' <<< "$out" && ok whole)"
done
pad_update() { new_steam; new_stick one; with_pad 3; bin_of; run; was=$(tree "$addon"); padwas=$(sha "$dll"); new_stick two; with_pad 4; }
pad_kept() { [ "$(tree "$addon")" = "$was" ] && [ "$(sha "$dll")" = "$padwas" ]; }
pad_update; printf 'damaged' >> "$stick/pad/gmcl_kh2pad_win64.dll"; run; check 'the controller file on the stick is damaged: named, nothing was changed' "$([ $code = 1 ] && grep -q 'gmcl_kh2pad' <<< "$out" && [ ! -e "$new" ] && pad_kept; echo $?)"
pad_update; rm "$stick/pad/gmcl_kh2pad_win64.dll"; run; check 'it is missing on the stick: the same' "$([ $code = 1 ] && grep -q 'gmcl_kh2pad' <<< "$out" && pad_kept; echo $?)"
pad_update; put "$root/out.dll" out; sed -i "s#^[0-9a-f]*  pad/.*#$(sha "$root/out.dll")  pad/../../../out.dll#" "$stick/files.sha256"; run; check 'a list that names another place for it: damaged' "$([ $code = 2 ] && pad_kept; echo $?)"
pad_stopped() {   # $1 words, $2 which mv, $3 before|after, $4 the installed controller file then: old|new
    pad_update; shim_kill mv "$2" "$3"; run; hit=$code; shim=; now=other; [ "$(sha "$dll")" = "$padwas" ] && now=old; pad_right && now=new
    check "stopped $1: the addon is whole, the controller file is $4" "$([ $hit = 137 ] && [ $now = $4 ] && [ -e "$addon/only_two.txt" ] && [ ! -e "$addon/only_one.txt" ]; echo $?)"
    run; check "stopped $1: the next start makes both right" "$([ $code = 0 ] && pad_right && [ "$(ls "$bin")" = gmcl_kh2pad_win64.dll ] && ok whole)"
}
pad_stopped 'between the addon and the controller file' 3 before old
pad_stopped 'just after the controller file' 3 after new
pad_update; bad_tool mv 'case "$*" in *gmcl_kh2pad*) echo "mv: cannot move" >&2; exit 1 ;; esac; exec "$real" "$@"'; shim="$root/shim"; run; shim=
check 'it cannot be put there: the addon is there, and it says so' "$([ $code = 0 ] && [ "$(sha "$dll")" = "$padwas" ] && grep -q 'could not be put' <<< "$out" && ok whole)"
new_steam; new_stick one; with_pad 3; shim="$root/shim"; rm -rf "$shim"; mkdir -p "$shim"; bin_of; put "$dll" somebody
for t in python3 python awk gawk perl sed grep curl strings xxd od file sudo; do printf '#!/bin/bash\necho %s >> "%s/used"; exit 127\n' $t "$shim" > "$shim/$t"; chmod +x "$shim/$t"; done
run; shim=; check 'and all of that with nothing besides bash, coreutils and findutils' "$([ $code = 0 ] && [ ! -e "$root/shim/used" ] && ok whole)"

# ---- more files than one go takes
new_steam; new_stick one; for i in $(seq 1 450); do put "$stick/kh2sora/many/$i" "$i"; done; seal; run; check 'more than one go of files' "$([ $code = 0 ] && [ "$(cat "$addon/many/450")" = 450 ] && ok whole)"
echo bad > "$stick/kh2sora/many/99"; rm -r "$addon"; run; check 'a damaged one in a later go is found too' "$([ $code = 1 ] && grep -q 'many/99' <<< "$out" && [ ! -e "$addon" ]; echo $?)"

# ---- the file to double-click: its Exec line, read as the desktop does it (first \\\\ is one \\, then the quotes as in a shell; %k = where the file is)
desk="$here/../deck/Copy-GMODHearts-to-this-Deck.desktop"; line=$(grep '^Exec=' "$desk" 2>/dev/null); line=${line#Exec=}; line=${line//\\\\/\\}
for form in '' file://; do
    new_steam; new_stick one; line2=${line/\%k/'"$at"'}; at="$form$stick/x.desktop"; [ -z "$form" ] || at="${at// /%20}"
    if [ -n "$form" ]; then mkdir -p "$root/plain"; rm -rf "$root/plain/s"; cp -r "$stick" "$root/plain/s"; stick="$root/plain/s"; at="file://$stick/x.desktop"; fi
    out=$(cd / && HOME="$home" GMODHEARTS_MEDIA="$root/media" bash -c "at=\$1; $line2" x "$at" </dev/null 2>&1); code=$?
    check "the double-click file starts the copy (${form:-a plain path with blanks})" "$([ -n "$line" ] && [ $code = 0 ] && ok whole)"
done
check 'the double-click file: a program in a window of its own, no Windows line ends' "$(grep -qx 'Type=Application' "$desk" && grep -qx 'Terminal=true' "$desk" && [ "$(head -n 1 "$desk")" = '[Desktop Entry]' ] && [ "$(tr -cd '\r' < "$desk" | wc -c)" -eq 0 ]; echo $?)"

# ---- only what a Deck has: no program besides bash, coreutils, findutils
new_steam; new_stick one; shim="$root/shim"; rm -rf "$shim"; mkdir -p "$shim"
for t in python3 python awk gawk perl sed grep curl jq unzip rsync zenity kdialog pgrep ps flock file sudo; do printf '#!/bin/bash\necho %s >> "%s/used"; exit 127\n' $t "$shim" > "$shim/$t"; chmod +x "$shim/$t"; done
run; shim=; check 'it uses nothing besides bash, coreutils and findutils' "$([ $code = 0 ] && [ ! -e "$root/shim/used" ] && ok whole)"
echo; if [ $fail = 0 ]; then echo 'deck_script_test: all passed'; exit 0; else echo "deck_script_test: $fail failed"; exit 1; fi

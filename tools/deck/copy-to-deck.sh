#!/bin/bash
# GMODHearts: puts the Sora that you made on your PC into Garry's Mod on this Steam Deck, and checks every file.
# Usually started by a double-click on "Copy GMODHearts to this Deck" beside it. By hand, in Konsole:
#   bash copy-to-deck.sh                                finds Garry's Mod by itself, also on an SD card
#   bash copy-to-deck.sh "<folder of Garry's Mod>"
# The files are made from your own Kingdom Hearts II. They are for your own Steam Deck only: please do not share them.
#
# How it works: everything goes into garrysmod/gmodhearts-new first and is checked there. Only then the folder of the addon is swapped, by two renames. Stopped at any
# moment, the next start repairs what is left: the old one stays in gmodhearts-new/old until the new one is known to be on the drive. Nothing goes through a link; a folder that is not from GMODHearts is not touched; your own files in the addon folder stay.
# With it may come pad/gmcl_kh2pad_win64.dll, our controller file for Garry's Mod under Proton. It goes to garrysmod/lua/bin after the addon, by one rename; never through a link,
# never over a file of that name that is not ours. The addon does not wait for it. The Linux game does not look at it.
# Needs nothing but bash, coreutils and find. No password, no internet. (tools/tests/deck_script_test.sh)
# Exit: 0 done (or it was all there), 1 the copy did not work, 2 not started: the message says why.

say() { printf '%s\n' "$*"; }
stop() { local code=$1; shift; echo; say 'Stopped.'; for l in "$@"; do say "$l"; done; exit "$code"; }

here=''; new=''; addon=''; mine=0; spare=0; asked=1; names=(); sums=(); pad_sum=''; pad_do=0; pad_say=''; dll=''   # spare: 1 = in $new/old is the Sora of before, and the installed one is not proven
finish() {   # whatever ends the script comes through here: what it left goes away, an addon that was put aside comes back
    local code=$?
    trap '' HUP INT TERM
    cd /
    if [ $mine = 1 ]; then
        put_back && clear_new
    fi
    if [ $asked = 1 ] && [ -t 0 ]; then echo; read -r -p 'Press Enter to close this window. '; fi
    exit $code
}
put_back() {
    [ -d "$new/old" ] && [ ! -e "$addon" ] || return 0
    mv -T -- "$new/old" "$addon" && return 0
    say "Your Sora of before is in $new/old. Start this again: it puts it back."; return 1
}
# our folder goes away, its mark last: a power cut in the middle must not leave something that looks like a stranger's. With $spare the Sora of before stays in it
clear_new() {
    [ -d "$new" ] || return 0
    if [ $spare = 1 ] && [ -d "$new/old" ]; then
        find "$new" -mindepth 1 -maxdepth 1 ! -name old ! -name gmodhearts-build.txt -exec rm -rf -- {} +
        say "Your Sora of before is still in $new/old. Start this again: it finishes the work."; return
    fi
    find "$new" -mindepth 1 -maxdepth 1 ! -name gmodhearts-build.txt -exec rm -rf -- {} + && rm -f -- "$new/gmodhearts-build.txt" && rmdir -- "$new"
}
aside_is() { if [ -d "$new/old" ] && [ ! -e "$addon" ]; then echo "Your Sora of before is in $new/old. This puts it back when you start it again."; else echo 'What was installed before is as it was.'; fi; }
broken_off() { asked=0; echo; say 'Stopped. What was installed before is as it was.'; exit 1; }

is_link() { if [ -L "$1" ]; then stop 2 "$1 is a link to somewhere else. Nothing is written through links." 'Remove the link, then start this again.'; fi; }

# ---- the list on the stick: some lines about it, "<sha256>  kh2sora/<file>" for each file, maybe one for the controller file, "# end"
read_list() {
    local again='Please make the copy again on your PC, and remove the stick or card safely ("Eject") before you take it out.' line files='' bytes_='' end=''
    [ -r files.sha256 ] && [ -d kh2sora ] || stop 2 'This folder is not whole: files are missing beside copy-to-deck.sh.' "$again"
    while IFS= read -r line; do
        case "$line" in
            '# files '*) files=${line#'# files '} ;;
            '# bytes '*) bytes_=${line#'# bytes '} ;;
            '# end') end=1 ;;
            '#'*) ;;
            *'  pad/gmcl_kh2pad_win64.dll')
                if [[ ! $line =~ ^[0-9a-f]{64}\ \ pad/ ]] || [ -n "$pad_sum" ]; then stop 2 'The list on the stick is damaged.' "$again"; fi
                pad_sum=${line:0:64} ;;
            *)
                if [[ ! $line =~ ^[0-9a-f]{64}\ \ kh2sora/. ]] || [[ "/${line:66}/" == */../* || $line == *\\* ]]; then stop 2 'The list on the stick is damaged.' "$again"; fi
                names+=("${line:66}"); sums+=("${line:0:64}") ;;
        esac
    done < files.sha256
    if [ -z "$end" ] || [ "$files" != $((${#names[@]} + ${#pad_sum} / 64)) ] || [[ ! $bytes_ =~ ^[0-9]+$ ]] || [ ${#names[@]} = 0 ]; then stop 2 'The list on the stick is not whole.' "$again"; fi
    bytes=$bytes_
}

# ---- Garry's Mod: every Steam folder of this Deck, the ones in Steam's own list, and every SD card or stick
find_gmod() {
    local s line lib first='' dirs=()
    for s in "$HOME/.local/share/Steam" "$HOME/.steam/steam" "$HOME/.steam/root" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
        dirs+=("$s")
        [ -r "$s/steamapps/libraryfolders.vdf" ] || continue
        while IFS= read -r line; do if [[ $line =~ \"path\"[[:space:]]+\"([^\"]+)\" ]]; then dirs+=("${BASH_REMATCH[1]}"); fi; done < "$s/steamapps/libraryfolders.vdf"
    done
    local media=${GMODHEARTS_MEDIA:-/run/media}   # (tests)
    for lib in "$media"/* "$media"/*/* "$media"/*/SteamLibrary "$media"/*/*/SteamLibrary; do dirs+=("$lib"); done
    for lib in "${dirs[@]}"; do
        [ -f "$lib/steamapps/common/GarrysMod/garrysmod/gameinfo.txt" ] || continue
        # Steam's own mark that the game is installed there; without it the folder may be a left-over
        if [ -f "$lib/steamapps/appmanifest_4000.acf" ]; then gmod="$lib/steamapps/common/GarrysMod"; return; fi
        [ -n "$first" ] || first="$lib/steamapps/common/GarrysMod"
    done
    gmod=$first
}

game_runs() {
    local p args
    for p in /proc/[0-9]*; do
        args=(); { mapfile -d '' -t args < "$p/cmdline"; } 2>/dev/null
        args="${args[*]} "
        [[ $args == *' AppId=4000 '* ]] && return 0   # (Steam's own starter, for the Linux game and for Proton)
        args=${args//\\//}; [[ $args == *"$gmod/"* ]] || continue
        [[ $args =~ (^|/)(hl2_linux|hl2\.sh|hl2\.exe|gmod|gmod32|gmod\.exe|gmod_win64\.exe|gmod\.sh|srcds[a-z0-9_]*(\.exe)?)\  ]] && return 0
    done
    return 1
}

# one at a time, and what an earlier one left behind: garrysmod/gmodhearts-new with our mark in it. The number of the script that works there is in owner.txt
take_new() {
    local who=''
    if [ -e "$new" ]; then
        [ -e "$new/owner.txt" ] || sleep 1   # (another one may have made it this very moment)
        # (an empty one: the power went right after it was made)
        [ -d "$new" ] && { [ -f "$new/gmodhearts-build.txt" ] || rmdir -- "$new" 2>/dev/null; } || stop 2 "$new is not from GMODHearts. It is not touched." 'Move it away, then start this again.'
        { read -r who < "$new/owner.txt"; } 2>/dev/null
        if [[ $who =~ ^[0-9]+$ ]] && [ "$who" != $$ ]; then
            local args=(); { mapfile -d '' -t args < "/proc/$who/cmdline"; } 2>/dev/null
            if [[ "${args[*]}" == *copy-to-deck.sh* ]]; then stop 2 'The copy is already running in another window. Please wait for that one.'; fi
            if [[ "${args[*]}" == */deck/player/setup.py* ]]; then stop 2 'GMODHearts Setup is putting Sora into the game in another window. Please wait for that one.'; fi
        fi
        if [ -d "$new/old" ] && [ -e "$addon" ]; then spare=1; fi   # (the swap was done, but maybe never reached the drive)
        if [ $spare = 1 ] && [ -d "$new/kh2sora" ] && [ ! -e "$addon/gmodhearts-setup.txt" ]; then stop 2 "Your Sora of before is in $new/old, and there is another one in $addon." 'Move one of them away, then start this again.'; fi
        put_back || exit 1
        clear_new > /dev/null || stop 2 "$new cannot be removed."
    fi
    [ -d "$new" ] || mkdir -- "$new" 2>/dev/null || stop 2 "This Deck did not let the copy write into $gmod/garrysmod" 'Is the SD card write-protected?'
    mine=1
    printf 'Made by GMODHearts Setup, which may replace or delete this whole folder.\r\n' > "$new/gmodhearts-build.txt" && sync -f "$new" && echo $$ > "$new/owner.txt" || stop 1 "This Deck did not let the copy write into $new"
}

check_some() {   # $1 = the first one, $2 = how many; in the folder that kh2sora is in -> the names of those that are not right. Ends with 0 only if all are right: go by that, the names may be missing
    local i text=''
    for ((i = $1; i < $1 + $2 && i < ${#names[@]}; i++)); do text+="${sums[i]}  ${names[i]}"$'\n'; done
    sha256sum -c --quiet - <<< "${text%$'\n'}" 2>/dev/null
}

copy_all() {
    local i step=200 n=${#names[@]} bad=() line out='' words='' all_right=1
    for ((i = 0; i < n; i += step)); do
        cd "$here" 2>/dev/null; words=$(cp --parents --no-preserve=mode -t "$new" -- "${names[@]:i:step}" 2>&1) || all_right=0
        cd "$new" || stop 1 "$new cannot be opened." 'What was installed before is as it was.'
        out=$(check_some $i $step) || all_right=0   # (kept in memory: a file for it would be on the same drive, which may be full)
        while IFS= read -r line; do if [[ $line == *': FAILED'* ]]; then bad+=("${line%%: FAILED*}"); fi; done <<< "$out"
        [ $all_right = 1 ] || break
        [ ! -t 1 ] || printf '\r   %d of %d files copied and checked ' $((i + step < n ? i + step : n)) "$n"
    done
    [ ! -t 1 ] || echo
    [ $all_right = 0 ] || return 0
    # whose fault: read the same file on the stick again
    cd "$here" 2>/dev/null || stop 1 'The stick or card is gone.' 'What was installed before is as it was. Put it in again, then start this again.'
    for ((i = 0; i < n; i++)); do
        [ -n "${bad[0]}" ] && [ "${names[i]}" = "${bad[0]}" ] || continue
        if ! check_some $i 1 > /dev/null; then stop 1 "A file on the stick or card is missing or damaged: ${bad[0]}" 'What was installed before is as it was.' 'Please make the copy again on your PC, and remove the stick or card safely ("Eject") before you take it out.'; fi
    done
    stop 1 "The files did not arrive as they should${bad[0]:+, for example ${bad[0]}}." ${words:+"${words%%$'\n'*}"} 'What was installed before is as it was. Is there enough room? Then start this again.'
}

# the installed addon: files of its own list that are unchanged are Setup's. The others are the player's: those go along into the new folder; one whose place is needed is kept aside
keep_yours() {
    local -A ours=() fresh=(); local line rel sum i have=() aside=() along=() to n seen=0 unread=('It is as it was. Is there enough room? Then start this again.')
    while IFS= read -r line; do line=${line%$'\r'}; if [[ $line =~ ^[0-9a-f]{64}\  ]]; then rel=${line:65}; ours["${line:0:64} ${rel//\\//}"]=1; fi; done < "$addon/gmodhearts-setup.txt"
    for i in "${!names[@]}"; do fresh["${names[i]#kh2sora/}"]=${sums[i]}; done
    cd "$addon" || exit 1
    find . -type f -print0 > "$new/find.txt" || stop 1 "Not every folder in $addon can be read." "${unread[@]}"
    mapfile -d '' -t have < "$new/find.txt"
    # (a read that breaks off looks like the end of the file, so everything is counted; the addon's own list at least is there)
    n=$(find . -type f -printf . | wc -c) || n=0
    [ ${#have[@]} != 0 ] && [ ${#have[@]} = "$n" ] || stop 1 "Not every folder in $addon can be read." "${unread[@]}"
    for ((i = 0; i < ${#have[@]}; i += 200)); do sha256sum -z -- "${have[@]:i:200}" >> "$new/have.txt" || stop 1 "Not every file in $addon can be read." "${unread[@]}"; done
    while IFS= read -r -d '' line; do
        sum=${line:0:64}; rel=${line:68}; seen=$((seen + 1))   # "<sum>  ./<file>"
        case "$rel" in gmodhearts-setup.txt|gmodhearts-setup.txt.new) continue ;; esac
        [ -z "${ours["$sum $rel"]}" ] || continue
        if [ -z "${fresh["$rel"]}" ]; then along+=("$rel"); elif [ "${fresh["$rel"]}" != "$sum" ]; then aside+=("$rel"); fi
    done < "$new/have.txt"
    [ $seen = ${#have[@]} ] || stop 1 "Not every file in $addon can be read." "${unread[@]}"
    if [ ${#along[@]} != 0 ]; then
        for ((i = 0; i < ${#along[@]}; i += 200)); do cp --parents --preserve=timestamps -t "$new/kh2sora" -- "${along[@]:i:200}" || stop 1 'Your own files in the addon folder could not be copied.' 'What was installed before is as it was.'; done
        say "   ${#along[@]} file(s) in the addon folder are your own and stay, for example ${along[0]}"
    fi
    [ ${#aside[@]} != 0 ] || return 0
    local kept="$HOME/GMODHearts-your-files-kept"
    is_link "$kept"
    if [ -d "$kept" ]; then line=$(find "$kept" -type l -print -quit); [ -z "$line" ] || is_link "$line"; fi
    for rel in "${aside[@]}"; do
        to="$kept/$rel"; n=1
        while [ -e "$to" ]; do if cmp -s -- "$rel" "$to"; then continue 2; fi; n=$((n + 1)); to="$kept/$rel.$n"; done
        mkdir -p -- "$(dirname -- "$to")" && cp -- "$rel" "$to" || stop 1 "Your changed file $rel could not be kept in $kept" 'What was installed before is as it was.'
    done
    sync -f "$kept" || stop 1 "Your changed files could not be kept in $kept" 'What was installed before is as it was.'
    say "   ${#aside[@]} file(s) of GMODHearts had been changed by you and are replaced. Your versions are in $kept"
}

# ---- the controller file
sum_of() { local x; x=$(sha256sum < "$1" 2>/dev/null) || return 1; echo "${x%% *}"; }
plan_pad() {   # pad_do=1: it has to go there. pad_say: why it does not
    [ -n "$pad_sum" ] || return 0
    local p bin="$gmod/garrysmod/lua/bin"; dll="$bin/gmcl_kh2pad_win64.dll"
    for p in "$gmod/garrysmod/lua" "$bin" "$dll"; do
        if [ -L "$p" ]; then pad_say="The controller file was left out: $p is a link to somewhere else."; return 0; fi
    done
    if [ -e "$dll" ]; then
        if [ -f "$dll" ] && [ "$(sum_of "$dll")" = "$pad_sum" ]; then return 0; fi
        # (our own text in it, whatever its version; without the zero bytes, which bash cannot hold)
        if [ ! -f "$dll" ] || [[ ! $(tr -d '\0' < "$dll" 2>/dev/null) =~ kh2pad\ [0-9]+\ SDL\  ]]; then pad_say="The controller file was left out: $dll is not from GMODHearts. It is not touched."; return 0; fi
    fi
    pad_do=1
}
take_pad() {   # from the stick into $new, checked
    [ $pad_do = 1 ] || return 0
    local from="$here/pad/gmcl_kh2pad_win64.dll"
    mkdir -- "$new/pad" && cp --no-preserve=mode -- "$from" "$new/pad/pad.dll" 2>/dev/null && [ "$(sum_of "$new/pad/pad.dll")" = "$pad_sum" ] && return 0
    if [ "$(sum_of "$from")" != "$pad_sum" ]; then stop 1 'A file on the stick or card is missing or damaged: pad/gmcl_kh2pad_win64.dll' 'What was installed before is as it was.' 'Please make the copy again on your PC, and remove the stick or card safely ("Eject") before you take it out.'; fi
    stop 1 'The controller file did not arrive as it should.' 'What was installed before is as it was. Is there enough room? Then start this again.'
}
place_pad() {   # one rename; the addon is whole with and without it
    [ $pad_do = 1 ] || return 0
    mkdir -p -- "${dll%/*}" 2>/dev/null && mv -fT -- "$new/pad/pad.dll" "$dll" 2>/dev/null && return 0
    pad_say="The controller file could not be put there: $dll. Sora works without it. Start this again to try once more."
}

main() {
    trap finish EXIT; trap broken_off HUP INT TERM
    export LC_ALL=C
    umask 022
    say 'GMODHearts for your own Steam Deck'
    say '=================================='
    [ "$(id -u)" != 0 ] || stop 2 'Please start it without sudo: it needs no password.'
    here=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd) && cd -- "$here" || stop 2 'The folder of the copy cannot be opened.'

    local gmod=${1%/}
    if [ -z "$gmod" ]; then find_gmod; fi
    [ -n "$gmod" ] || stop 2 "Garry's Mod was not found on this Steam Deck." "Install Garry's Mod from Steam (if it is on an SD card, put the card in), then start this again."
    [ -f "$gmod/garrysmod/gameinfo.txt" ] || stop 2 "This is not the folder of Garry's Mod: $gmod"
    gmod=$(cd -- "$gmod" && pwd -P) || stop 2 "The folder of Garry's Mod cannot be opened."
    say "Garry's Mod: $gmod"
    addon="$gmod/garrysmod/addons/kh2sora"; new="$gmod/garrysmod/gmodhearts-new"
    is_link "$gmod/garrysmod"; is_link "$gmod/garrysmod/addons"; is_link "$addon"; is_link "$new"
    if game_runs; then stop 2 "Garry's Mod is running. Please close it, then start this again." "$(aside_is)"; fi
    # the same lock as the Setup for the Deck itself takes: the two never work in there at once. It ends with this process
    if command -v flock > /dev/null && { exec 9< "$gmod/garrysmod"; } 2>/dev/null; then flock -n 9 || stop 2 'GMODHearts Setup, or another copy, is working in another window. Please wait for that one.'; fi
    take_new    # (first this: it puts back what a stop between the two renames left aside, whatever is wrong with the stick)
    read_list
    plan_pad

    local line='' had=0
    if [ -e "$addon" ]; then
        had=1
        { IFS= read -r line < "$addon/gmodhearts-setup.txt"; } 2>/dev/null
        [[ $line == '# GMODHearts Setup: '* ]] || stop 2 "There is a folder kh2sora that GMODHearts Setup did not make: $addon" 'It is not touched. Move it out of the folder addons, then start this again.'
        line=$(find "$addon" -type l -print -quit); [ -z "$line" ] || is_link "$line"
        if cmp -s -- "$addon/gmodhearts-setup.txt" "$here/kh2sora/gmodhearts-setup.txt"; then
            say 'Looking at what is there already...'
            cd "$gmod/garrysmod/addons" || exit 1
            if check_some 0 ${#names[@]} > /dev/null && sync -f "$gmod/garrysmod"; then
                spare=0; if [ $pad_do = 1 ]; then take_pad; sync -f "$new" || stop 1 "This Deck could not write into $gmod" 'What was installed before is as it was.'; trap '' HUP INT TERM; cd /; place_pad; sync -f "$gmod/garrysmod" || pad_say="$pad_say This Deck could not say that the controller file is safely on the drive. Start this again: it checks it."; fi
                echo; say "Everything is there already: all ${#names[@]} files are right."; say_how; return 0
            fi
        fi
    fi

    local free need
    free=$(df -k --output=avail -- "$new" | tail -n 1); free=${free//[!0-9]/}
    need=$((bytes / 1024 * 11 / 10 + ${#names[@]} * 4 + 51200))
    if [ -n "$free" ] && [ "$free" -lt $need ]; then stop 2 "There is too little free room where Garry's Mod is: $((free / 1024)) MB are free, $((need / 1024)) MB are needed." 'What was installed before is as it was. Free some room, then start this again.'; fi

    say "Copying ${#names[@]} files ($((bytes / 1048576)) MB). This can take some minutes. Please leave the stick or card in."
    take_pad
    copy_all
    [ $had = 0 ] || keep_yours
    mkdir -p -- "$gmod/garrysmod/addons" && sync -f "$new" || stop 1 "This Deck could not write into $gmod" 'What was installed before is as it was.'
    if game_runs; then stop 2 "Garry's Mod was started in the meantime. Please close it, then start this again." 'What was installed before is as it was.'; fi

    # the swap: two renames. From here on it is not stopped by closing the window
    trap '' HUP INT TERM
    cd /
    if [ $spare = 1 ]; then spare=0; rm -rf -- "$new/old" || stop 1 "$new/old cannot be removed." 'What was installed before is as it was.'; fi   # (the one of before that: the new files are whole and on the drive now)
    if [ $had = 1 ]; then mv -T -- "$addon" "$new/old" || stop 1 "The installed addon could not be moved: $addon" 'It is as it was.'; fi
    mv -T -- "$new/kh2sora" "$addon" || stop 1 "The new addon could not be moved to $addon"
    place_pad
    if ! sync -f "$gmod/garrysmod"; then spare=1; stop 1 "The new files are in place, but this Deck could not say that they are safely on the drive." 'Start this again: it checks every file.'; fi
    echo; say "Done: all ${#names[@]} files are there, and every one was checked."
    say_how
}
say_how() {
    if [ -n "$pad_say" ]; then say "$pad_say"; elif [ -n "$pad_sum" ]; then say "The controller file is there too. It is only used when Garry's Mod runs with Proton: READ-ME-FIRST.txt says how."; fi
    say "Now start Garry's Mod, start a game, open the spawn menu (Q) and choose Utilities > GMODHearts > Become Sora."
    say 'You may take the stick or card out now ("Safely remove").'
    say 'Made from your own Kingdom Hearts II, for your own Steam Deck: please do not share these files.'
}
main "$@"; exit

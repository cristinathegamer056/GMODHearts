#!/bin/bash
# The download for the Steam Deck, made in Linux (it keeps the marks that let a program run). Publishes nothing.
#   bash mkpackage.sh <kit of mklinuxkit.py> <public tree of tools/make_public_tree.py> <new GMODHearts-...-SteamDeck.tar.gz>
set -e
K=$(readlink -f "$1") R=$(readlink -f "$2") O=$(readlink -m "$3"); P="$R/tools/deck/player"
[ -f "$K/kit.json" ] && [ -f "$K/LICENSES.md" ] && [ -f "$P/setup.py" ] || { echo "a kit or a public tree is missing"; exit 2; }
[ -e "$O" ] && { echo "$O is there already"; exit 2; }
# (a kit with older tools stops every player's build: the same check as mklinuxkit's, against the tree that goes out)
"$K/python/bin/python3" -I -B -c 'import json, sys; sys.path.insert(0, sys.argv[1] + "/builder/sorabuild"); import sb; s = sb.kit_stale(json.load(open(sys.argv[2] + "/kit.json")), ["sorabake", "partybake", "kh2pick", "trigjson"]); sys.exit("the kit does not fit the tree: %s" % s if s else 0)' "$R" "$K"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; G="$T/GMODHearts"; mkdir "$G"
cp -r "$K" "$G/kit"; find "$G/kit" -name __pycache__ -prune -exec rm -rf {} +
cp -r "$R" "$G/repo"
cp "$P/setup.sh" "$P/GMODHearts Setup.desktop" "$P/READ-ME-FIRST.txt" "$R/LICENSE" "$G/"
find "$G/repo" "$G"/*.txt "$G/LICENSE" -type f -exec chmod 644 {} +; find "$G" -type d -exec chmod 755 {} +; chmod 755 "$G/setup.sh" "$G/GMODHearts Setup.desktop"
grep -rIl "/home/$(id -un)/\|C:.Users." "$G/kit" --include=*.json --include=*.txt --include=*.md --include=*.sh && { echo "a folder of this PC is named in the files above"; exit 1; }
tar -C "$T" --sort=name --owner=0 --group=0 --numeric-owner --mtime=@$(date +%s) -cf - GMODHearts | gzip -9 > "$O.part"; mv "$O.part" "$O"
echo "$(find "$G" -type f | wc -l) files, $(du -sm "$G" | cut -f1) MB unpacked, $(($(stat -c %s "$O") / 1000000)) MB: $O"; sha256sum "$O"

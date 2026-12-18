#!/usr/bin/env bash
# Copy the addons into WoW Forever's AddOns folder, replacing what's there:
# the XpieUI shell and every XpieUI_* module in the repo root
# (each folder holding a .toc of the same name).
# Usage: Tools/deploy.sh   (override the target with WOW_FOREVER_ADDONS=...)
# Works on macOS/Linux (rsync) and Windows Git Bash (robocopy).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [ -n "${WOW_FOREVER_ADDONS:-}" ]; then
    ADDONS="$WOW_FOREVER_ADDONS"
else
    ADDONS=""
    for candidate in \
        "/d/World of Warcraft/_forever_/Interface/AddOns" \
        "/c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns" \
        "/Applications/World of Warcraft/_forever_/Interface/AddOns"; do
        if [ -d "$candidate" ]; then ADDONS="$candidate"; break; fi
    done
    [ -n "$ADDONS" ] || { echo "AddOns folder not found; set WOW_FOREVER_ADDONS" >&2; exit 1; }
fi
[ -d "$ADDONS" ] || { echo "AddOns folder not found: $ADDONS" >&2; exit 1; }

# Mirror one folder (deletes extras in the copy).
mirror() {
    local src="$1" dest="$2"
    if command -v rsync >/dev/null 2>&1; then
        rsync -a --delete --exclude '.DS_Store' "$src/" "$dest/"
    elif command -v robocopy >/dev/null 2>&1; then
        # Exit codes below 8 mean success.
        local code
        set +e
        MSYS_NO_PATHCONV=1 robocopy "$(cygpath -w "$src")" "$(cygpath -w "$dest")" \
            /MIR /XF .DS_Store /NJH /NJS /NFL /NDL /NP >/dev/null
        code=$?
        set -e
        [ "$code" -lt 8 ] || { echo "robocopy failed for $src (exit $code)" >&2; exit 1; }
    else
        echo "Neither rsync nor robocopy is available" >&2
        exit 1
    fi
}

# The folders' names before 0.13 (XpieUI-Forever, XpieUI-Forever_*): remove
# them, or WoW loads the old copies beside the new ones.
for old in "$ADDONS"/XpieUI-Forever "$ADDONS"/XpieUI-Forever_*; do
    [ -d "$old" ] || continue
    rm -rf "$old"
    echo "Removed old $(basename "$old")"
done
# A module the repo no longer has (renamed or merged, e.g. XpieUI_FishingLog
# into XpieUI_Fishing): remove it, or its old copy loads too.
for old in "$ADDONS"/XpieUI_*; do
    [ -d "$old" ] || continue
    [ -d "$ROOT/$(basename "$old")" ] && continue
    rm -rf "$old"
    echo "Removed $(basename "$old") (no longer in the repo)"
done

deployed=0
for src in "$ROOT"/XpieUI "$ROOT"/XpieUI_*; do
    [ -d "$src" ] || continue
    name="$(basename "$src")"
    toc="$src/$name.toc"
    [ -f "$toc" ] || { echo "Skipping $name: no $name.toc" >&2; continue; }
    # Per-version tocs (name_Mainline.toc etc.) should load the same files as
    # the base toc unless a version needs its own; say so when they differ.
    for flavor in "$src/$name"_*.toc; do
        [ -f "$flavor" ] || continue
        if ! diff -q <(grep -v '^#' "$toc" | tr -d '\r' | grep -v '^$') \
                     <(grep -v '^#' "$flavor" | tr -d '\r' | grep -v '^$') >/dev/null; then
            echo "Note: $(basename "$flavor") loads different files from $name.toc" >&2
        fi
    done
    mirror "$src" "$ADDONS/$name"
    version="$(grep -m1 '^## Version:' "$toc" | sed 's/^## Version:[[:space:]]*//' | tr -d '\r')"
    echo "Deployed $name $version"
    deployed=$((deployed + 1))
done
[ "$deployed" -gt 0 ] || { echo "No addon folders found in $ROOT" >&2; exit 1; }

echo "To $ADDONS"
echo "In game: /reload (or restart WoW if files or addons were added)."

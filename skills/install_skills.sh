#!/bin/bash
# install_skills.sh: links each Skill of this repo (skills/<name>/SKILL.md)
# into ~/.claude/skills/<name> so Claude Code finds it. Idempotent: if the
# symlink already points here it does nothing; if something else exists with
# that name, it leaves it alone and warns. See README.md §10.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DEST="${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}"
mkdir -p "$DEST"
for d in "$HERE"/*/; do
    [ -f "$d/SKILL.md" ] || continue
    name=$(basename "$d"); src="${d%/}"; link="$DEST/$name"
    if [ -L "$link" ] && [ "$(readlink -f "$link")" = "$(readlink -f "$src")" ]; then
        echo "ok      $link -> $src (already existed)"
    elif [ -e "$link" ] || [ -L "$link" ]; then
        echo "WARNING $link already exists and does not point to $src; left alone"
    else
        ln -s "$src" "$link"; echo "created $link -> $src"
    fi
done

#!/usr/bin/env bash
# PostToolUse hook: redeploy the addon after Claude edits a file inside it.
# Kept as a script so the hook command is a single unquoted line,
# `C:/PROGRA~1/Git/bin/bash.exe Tools/deploy-hook.sh`, which runs the same whether
# Claude Code launches hooks from bash or PowerShell. Git Bash isn't on the Windows
# PATH, so plain `bash` fails under PowerShell; the 8.3 path avoids quoting the space.
# Reads the hook's JSON payload on stdin.

payload=$(cat)

# Only files under the repo's addon folders (the repo folder is still named
# XpieUI-Forever): XpieUI-Forever/XpieUI/
# (the shell) and XpieUI-Forever/XpieUI_*/ (the modules).
# JSON escapes backslashes, so allow one or more of either separator.
if ! printf '%s' "$payload" | grep -qiE 'XpieUI-Forever[\\/]+XpieUI(_[^\\/"]+)?[\\/]'; then
	exit 0
fi

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if out=$(bash "$here/deploy.sh" 2>&1); then
	echo '{"systemMessage": "Deployed addon to WoW AddOns"}'
else
	echo "Addon deploy failed: $out" >&2
	exit 2
fi

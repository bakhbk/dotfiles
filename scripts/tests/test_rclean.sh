#!/usr/bin/env zsh
# Regression test: rclean must remove project node_modules but never touch
# managed tool installs (Pi, uv tools, fvm, pub-cache).
source "$(cd "$(dirname "${0:A}")/../.." && pwd)/shell/zsh_tools"

T=$(mktemp -d)
cd "$T"

mkdir -p .pi/agent/install/releases/1.6.0/node_modules
mkdir -p .local/share/uv/tools/aider/bin/node_modules
mkdir -p app/node_modules
echo '{}' > .pi/agent/install/releases/1.6.0/package.json
echo '{}' > .local/share/uv/tools/aider/bin/package.json
echo '{}' > app/package.json

rclean > /dev/null 2>&1

pass=0; fail=0
check() { if eval "$2"; then echo "✅ $1"; pass=$((pass+1)); else echo "❌ $1"; fail=$((fail+1)); fi }

check ".pi managed node_modules preserved"   "[ -d $T/.pi/agent/install/releases/1.6.0/node_modules ]"
check "uv tool node_modules preserved"        "[ -d $T/.local/share/uv/tools/aider/bin/node_modules ]"
check "project node_modules removed"          "[ ! -d $T/app/node_modules ]"

echo "pass=$pass fail=$fail"
rm -rf "$T"
[[ $fail -eq 0 ]]

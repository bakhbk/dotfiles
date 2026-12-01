#!/usr/bin/env bash
# Regression test: the local LLM shortcut must resolve the provider from the
# environment (never from a hardcoded employer name).
#   ./scripts/tests/test_ai_wrappers.sh
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0; FAIL=0
check() { local name="$1" cond="$2"; if eval "$cond"; then echo "✅ $name"; PASS=$((PASS+1)); else echo "❌ $name"; FAIL=$((FAIL+1)); fi; }

T=$(mktemp -d)
mkdir -p "$T/.local/bin" "$T/.config/dispatch"
cat > "$T/.local/bin/aigent" <<'EOF'
#!/usr/bin/env bash
echo "$*"
EOF
chmod +x "$T/.local/bin/aigent"
cat > "$T/.config/dispatch/providers.conf" <<'EOF'
[llm]
url=https://llm.example.test/v1
key=sk-test
last_model=lab::model-Q4_K_M
EOF

run_localbot() { HOME="$T" AIGENT_LOCAL_PROVIDER="$1" bash -c "source '$REPO/shell/bash_tools'; localbot hi"; }

check "default provider is llm"                   "[[ \"$(run_localbot '')\" == '--provider llm hi' ]]"
check "provider comes from the env"               "[[ \"$(run_localbot llm)\" == '--provider llm hi' ]]"
check "unknown provider fails fast"               'run_localbot ghost >/dev/null 2>&1; [[ $? -eq 1 ]]'
check "zsh shortcut uses the same env var"        "grep -q AIGENT_LOCAL_PROVIDER '$REPO/shell/zsh_tools'"

rm -rf "$T"
echo "pass=$PASS fail=$FAIL"
[[ $FAIL -eq 0 ]]

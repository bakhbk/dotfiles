#!/usr/bin/env bash
# Regression test for fios: it must fail fast when CocoaPods is missing or
# broken, ensure Homebrew's bin is on PATH (flutter checks `which pod`),
# precache iOS, pod-install, and verify the artifacts flutter needs.
#   ./scripts/tests/test_fios.sh
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0; FAIL=0
check() { local name="$1" cond="$2"; if eval "$cond"; then echo "✅ $name"; PASS=$((PASS+1)); else echo "❌ $name"; FAIL=$((FAIL+1)); fi; }

T=$(mktemp -d); BIN="$T/bin"; mkdir -p "$BIN" "$T/app" "$T/emptybin"
cat > "$BIN/fvm" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "$T/precache.log"
EOF
chmod +x "$BIN/fvm"
make_pod() { cat > "$BIN/pod"; chmod +x "$BIN/pod"; }
make_pod <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "--version" ]]; then echo "1.17.0"; else
  mkdir -p "$T/app/ios/Pods"; touch "$T/app/ios/Podfile.lock"; echo "installed" >> "$T/pod.log"; fi
EOF

run_fios() {
  PATH="$BIN:/bin:/usr/bin" HOMEBREW_PREFIX="$T/emptybin" bash -c "source '$REPO/utils/fvm_tools.sh'; cd '$T/app'; fios" >"$T/out" 2>"$T/err"
  echo $? > "$T/rc"
}

# 1. CocoaPods missing -> fail fast, before touching flutter
rm -f "$BIN/pod"; run_fios
check "missing pod exits 1"               "[ \$(cat $T/rc) -eq 1 ]"
check "missing pod does not precache"     "! test -s $T/precache.log"
check "missing pod explains how to fix"   "grep -qi 'brew install cocoapods' $T/err"

# 2. CocoaPods broken: pod --version exits non-zero -> fail fast
make_pod <<EOF
#!/usr/bin/env bash
echo 'not-a-version'
exit 1
EOF
run_fios
check "broken pod exits 1"                "[ \$(cat $T/rc) -eq 1 ]"
check "broken pod does not precache"      "! test -s $T/precache.log"

# 3. CocoaPods broken: unparseable version -> fail fast
make_pod <<EOF
#!/usr/bin/env bash
echo 'ruby: warning:gems not loaded'
EOF
run_fios
check "garbage version exits 1"           "[ \$(cat $T/rc) -eq 1 ]"
check "garbage version does not precache" "! test -s $T/precache.log"

# 4. No ios directory -> non-zero exit, no pod install
make_pod <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "--version" ]]; then echo "1.17.0"; fi
EOF
run_fios
check "missing ios dir exits non-zero"    "[ \$(cat $T/rc) -ne 0 ]"
check "missing ios dir skips pod install" "! test -s $T/pod.log"

# 5. Happy path: precache + pod install clears stale Pods/Podfile.lock
make_pod <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "--version" ]]; then echo "1.17.0"; else
  mkdir -p "$T/app/ios/Pods"; touch "$T/app/ios/Podfile.lock"; echo "installed" >> "$T/pod.log"; fi
EOF
mkdir -p "$T/app/ios/Pods"; touch "$T/app/ios/Podfile.lock"
rm -f "$T/precache.log" "$T/pod.log"
run_fios
check "happy path exits 0"                "[ \$(cat $T/rc) -eq 0 ]"
check "precaches ios specs"               "grep -q 'precache --ios' $T/precache.log"
check "runs pod install --repo-update"    "grep -q 'installed' $T/pod.log"
check "clears then recreates Pods"        "test -d $T/app/ios/Pods"
check "leaves Podfile.lock for flutter"   "test -f $T/app/ios/Podfile.lock"

# 6. pod install succeeds but produces no artifacts -> fios must fail
make_pod <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "--version" ]]; then echo "1.17.0"; else echo "installed" >> "$T/pod.log"; fi
EOF
rm -rf "$T/app/ios"; mkdir -p "$T/app/ios"
run_fios
check "pod install without lock exits 1"  "[ \$(cat $T/rc) -eq 1 ]"
check "pod install without lock is loud"  "grep -qi 'Podfile.lock' $T/err"

# 7. Homebrew bin is injected into PATH so flutter's `which pod` works
if [[ "$(uname -m)" == arm64 ]]; then
  PATH="/bin:/usr/bin" bash -c "source '$REPO/utils/fvm_tools.sh'; _ensure_homebrew_path; echo \$PATH" > "$T/path"
  check "PATH gains /opt/homebrew/bin"    "grep -q '/opt/homebrew/bin' $T/path"
  PATH="/opt/homebrew/bin:/bin" bash -c "source '$REPO/utils/fvm_tools.sh'; _ensure_homebrew_path; echo \$PATH" > "$T/path2"
  check "existing PATH is not duplicated" "[ \$(grep -o '/opt/homebrew/bin' $T/path2 | wc -l) -eq 1 ]"
fi

# 8. flutter precache fails -> fios fails fast, no pod install
rm -rf "$T/app/ios"; rm -f "$T/pod.log"
cat > "$BIN/fvm" <<EOF
#!/usr/bin/env bash
exit 3
EOF
run_fios
check "precache failure exits 1"        "[ \$(cat $T/rc) -eq 1 ]"
check "precache failure is loud"        "grep -qi 'precache' $T/err"
check "precache failure skips pod"      "! grep -q installed $T/pod.log"

rm -rf "$T"
echo; echo "Passed: $PASS, Failed: $FAIL"
[[ $FAIL -eq 0 ]]

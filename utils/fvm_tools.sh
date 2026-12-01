#!/bin/bash

alias fu="fvm use"
alias fl="fvm list"
alias fld="fvm flutter doctor"
alias fuup="fvm upgrade"
alias f="fvm flutter"
alias fd="fvm dart"
alias fdfa="fvm dart fix --apply ."
alias fdff="fvm dart format ."
alias fbb="fvm dart run build_runner build"
alias fbbd="fvm dart run build_runner build --delete-conflicting-outputs"
alias fdg="fvm dart pub get"
alias fpg="fvm flutter pub get"
alias fcl="fvm flutter clean"
alias frun="fvm flutter run"
alias ffb="fvm flutter build"
alias ftest="fvm flutter test"
alias fre="fvm releases"
alias fan="fvm flutter analyze"
alias fad="fvm flutter pub add"
alias fadd="fvm flutter pub add --dev"

fb() {
  p=${1:-android} # platform: android or ios
  m=${2:-prod}    # mode: prod (release) or debug
  ts=$(date +%Y_%m_%d_%H_%M)
  v=$(grep "^version:" pubspec.yaml | cut -d" " -f2 | tr "+." "_")
  flag=""
  [[ $m == prod ]] && flag="--release"

  case $p in
  android)
    fvm flutter build apk $flag -t lib/main.dart &&
      cp -i build/app/outputs/flutter-apk/app-${m}.apk flutter_${ts}_v_${v}_${m}.apk
    ;;
  ios)
    fvm flutter build ios $flag -t lib/main.dart &&
      cp -i build/ios/ipa/*.ipa flutter_${ts}_v_${v}_${m}.ipa
    ;;
  *)
    echo "Unsupported platform: $p"
    return 1
    ;;
  esac
}

_ensure_homebrew_path() {
  [[ "$OSTYPE" != darwin* ]] && return 0
  prefix=${HOMEBREW_PREFIX:-$( [ -d /opt/homebrew ] && echo /opt/homebrew || echo /usr/local )}
  [[ ":$PATH:" == *":$prefix/bin:"* ]] || export PATH="$PATH:$prefix/bin"
}

fios() {
  _ensure_homebrew_path
  ver=$(pod --version 2>/dev/null)
  if [[ $? -ne 0 || ! $ver =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
    echo "CocoaPods (pod) missing or broken. Install it: brew install cocoapods" >&2
    return 1
  fi
  fvm flutter precache --ios || { echo "flutter precache --ios failed" >&2; return 1; }
  (cd ios && rm -rf Pods Podfile.lock && pod install --repo-update) || return 1
  [[ -f ios/Podfile.lock && -d ios/Pods ]] || {
    echo "pod install finished but produced no ios/Podfile.lock or ios/Pods" >&2
    return 1
  }
  echo "CocoaPods ready: pod $ver, ios/Podfile.lock in place"
}

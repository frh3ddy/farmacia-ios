#!/bin/bash
# Checks renew-profile.sh with fake phones, profiles and alerts: scripts/renew-profile-test.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
failures=0

# run <hours left> <hours left after installing> <signed in: yes|no>  → what it said, in $out
run() {
  local box; box="$(mktemp -d)"
  local profiles="$box/home/Library/Developer/Xcode/UserData/Provisioning Profiles"
  mkdir -p "$box/scripts" "$box/bin" "$box/build" "$profiles"
  cp "$HERE/renew-profile.sh" "$box/scripts/"
  profile() {
    printf '<?xml version="1.0"?><plist version="1.0"><dict><key>Name</key><string>iOS Team Provisioning Profile: com.farmacia.ios</string><key>ExpirationDate</key><date>%s</date></dict></plist>' \
      "$(date -u -v+"$1"H -v+30M +%Y-%m-%dT%H:%M:%SZ)"
  }
  profile "$1" > "$profiles/a.mobileprovision"
  profile "$2" > "$box/next"
  printf '#!/bin/bash\necho INSTALL\ncp "%s" "%s"\n' "$box/next" "$profiles/a.mobileprovision" > "$box/scripts/release-build-install.sh"
  printf '#!/bin/bash\ncat "${@: -1}"\n' > "$box/bin/security"
  printf '#!/bin/bash\necho "SAYS $2"\n' > "$box/bin/osascript"
  printf '#!/bin/bash\n%s\n' "$([ "$3" = yes ] && echo "echo 'identifier = x;'" || echo "echo '{ \"IDE.Identifiers.Prod\" = ( ); }'")" > "$box/bin/defaults"
  printf '#!/bin/bash\n' > "$box/bin/sleep"
  chmod +x "$box"/bin/* "$box"/scripts/*
  # Alerts drop their output in the script: send it to a file instead.
  sed -i '' "s#>/dev/null; }#>>'$box/alerts'; }#" "$box/scripts/renew-profile.sh"
  out="$(HOME="$box/home" PATH="$box/bin:$PATH" "$box/scripts/renew-profile.sh" 2>&1; cat "$box/alerts" 2>/dev/null)"
  rm -rf "$box"
}
has()   { grep -q "$2" <<<"$out" && echo "ok   $1" || { echo "FAIL $1"; echo "$out" | sed 's/^/     /'; failures=1; }; }
hasnt() { grep -q "$2" <<<"$out" && { echo "FAIL $1"; echo "$out" | sed 's/^/     /'; failures=1; } || echo "ok   $1"; }

run 100 100 yes; hasnt "not due: no install" INSTALL; hasnt "not due: says nothing" SAYS
run 26 167 yes;  has "a new profile is a renewal" "App renewed"
run 26 26 yes;   has "the same profile is not a renewal" "display alert"; hasnt "and never says renewed" "App renewed"
run 100 100 no;  has "signed out warns days before" "signed out"; hasnt "without installing" INSTALL
run 26 167 no;   has "signed out and due warns" "signed out"; hasnt "and doesn't reinstall the old profile" INSTALL
exit $failures

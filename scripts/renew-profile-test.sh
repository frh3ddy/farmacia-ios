#!/bin/bash
# Checks renew-profile.sh with fake phones, profiles and alerts: scripts/renew-profile-test.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP="iOS Team Provisioning Profile: com.farmacia.ios"
BOTH="<string>00008110-001E04A92631801E</string><string>00008130-000815941122001C</string>"
failures=0

# A Mac whose profiles have $1 (the app's) and $2 (the widget's) hours left. Like Xcode, its install keeps a profile that is there and
# only makes one (with 167 h) when there is none.
new_mac() {
  box="$(mktemp -d)"; profiles="$box/home/Library/Developer/Xcode/UserData/Provisioning Profiles"
  mkdir -p "$box/scripts" "$box/bin" "$box/build" "$profiles"
  cp "$HERE/renew-profile.sh" "$box/scripts/"
  sed -i '' "s#>/dev/null; }#>>'$box/alerts'; }#" "$box/scripts/renew-profile.sh" # alerts drop their output
  profile "$1" > "$profiles/old.mobileprovision"; profile 167 > "$box/fresh"
  profile "$2" .widget > "$profiles/oldw.mobileprovision"; profile 167 .widget > "$box/freshw"
  cat > "$box/scripts/release-build-install.sh" <<END
#!/bin/bash
echo "INSTALL \$DEVICE_UDID"
if [ -e "$box/no-account" ]; then printf "error: No Accounts\n** ARCHIVE FAILED **\n" > "$box/build/archive.log"; exit 1; fi
[ ! -e "$box/warns" ] || printf "Failed to load credentials\n** ARCHIVE SUCCEEDED **\n" > "$box/build/archive.log"
[ -e "$box/no-new" ] || [ -e "$profiles/old.mobileprovision" ] || cp "$box/fresh" "$profiles/new.mobileprovision"
[ -e "$box/no-new" ] || [ -e "$box/no-new-widget" ] || [ -e "$profiles/oldw.mobileprovision" ] || cp "$box/freshw" "$profiles/neww.mobileprovision"
[ ! -e "$box/dies" ] || kill -9 \$PPID
! grep -qsF "\${DEVICE_UDID%%-*}" "$box/offline"
END
  printf '#!/bin/bash\ncat "${@: -1}"\n' > "$box/bin/security"
  # An alert can stay open for hours: note which profiles are in place meanwhile.
  printf '#!/bin/bash\necho "SAYS $2"\nls "%s" | tr "\\n" " " > "%s"\n' "$profiles" "$box/during-alert" > "$box/bin/osascript"
  printf '#!/bin/bash\n' > "$box/bin/sleep"
  account 'identifier = x;'
  chmod +x "$box"/bin/* "$box"/scripts/*
}
profile() {
  printf '<?xml version="1.0"?><plist version="1.0"><dict><key>Name</key><string>%s</string><key>ExpirationDate</key><date>%s</date><key>ProvisionedDevices</key><array>%s</array></dict></plist>' \
    "$APP${2:-}" "$(date -u -v+"$1"H -v+30M +%Y-%m-%dT%H:%M:%SZ)" "${3-$BOTH}"
}
# What Xcode's setting prints; empty when signed out.
account() { printf '#!/bin/bash\necho '"'"'{ "IDE.Identifiers.Prod" = ( %s ); }'"'"'\n' "$1" > "$box/bin/defaults"; }
run() { : > "$box/alerts"; out="$(HOME="$box/home" PATH="$box/bin:$PATH" "$box/scripts/renew-profile.sh" 2>&1; cat "$box/alerts")"; }
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1"; echo "$out" | sed 's/^/     /'; failures=1; fi; }
has()   { check "$1" "$(grep -q "$2" <<<"$out" && echo y)" y; }
hasnt() { check "$1" "$(grep -q "$2" <<<"$out" && echo y)" ""; }

new_mac 100 100; run
hasnt "not due: no install" INSTALL; hasnt "not due: says nothing" SAYS

new_mac 26 26; run
has "due: a new profile, before the old one ends" "App renewed"
check "and the old one is kept" "$(find "$box/home" -name old.mobileprovision | grep -c backup)" 1

new_mac 26 26; touch "$box/no-new"; run
has "no new profile: not a renewal" "NOT renewed"; hasnt "and never says renewed" "App renewed"
check "and the old one is put back" "$(ls "$profiles" | tr '\n' ' ')" "old.mobileprovision oldw.mobileprovision "

new_mac 26 26; echo 00008130 > "$box/offline"; run
has "one phone away: says which, and what it has left" "renew iPhone lolita.*stops opening in 26h"
rm "$box/offline"; run
has "the next day it gets the app" "INSTALL 00008130"; hasnt "and only that phone" "INSTALL 00008110"; has "and says so" "App renewed"
run; hasnt "then nothing is pending" INSTALL

new_mac 26 26; touch "$box/dies"; run 2>/dev/null
rm "$box/dies"; run
has "stopped halfway: the next run finishes the first phone" "INSTALL 00008110"; has "and the second" "INSTALL 00008130"

new_mac 100 26; run
has "only the widget's is due: renews" "App renewed"
new_mac 26 26; touch "$box/no-new-widget"; run
has "no new one for the widget: not a renewal" "NOT renewed"
check "and the widget's is put back" "$(ls "$profiles" | tr '\n' ' ')" "new.mobileprovision oldw.mobileprovision "

new_mac 26 26; touch "$box/no-account"; run
has "the account is gone when building: says so" "signed out"
check "and the profiles are back while the alert is open" "$(cat "$box/during-alert")" "old.mobileprovision oldw.mobileprovision "
new_mac 26 26; touch "$box/warns"; echo 00008110 > "$box/offline"; run
hasnt "built despite the warning, one phone away: not signed out" "signed out"; has "and the other phone gets the app" "INSTALL 00008130"
new_mac 26 26; touch "$box/no-new"; run
check "same when no new profile came" "$(cat "$box/during-alert")" "old.mobileprovision oldw.mobileprovision "

new_mac 26 26; echo 00008130 > "$box/offline"; profile 167 .widget "<string>00008110-001E04A92631801E</string>" > "$box/freshw"; run
has "a new profile without a phone: says that" "doesn't include iPhone lolita"; hasnt "not to unlock it" "Unlock"

new_mac 100 100; account ''; run
has "signed out: warns days before" "signed out"; hasnt "without installing" INSTALL
new_mac 26 26; account ''; run
has "signed out and due: warns" "signed out"; hasnt "without reinstalling" INSTALL
check "or touching the profile" "$(ls "$profiles" | tr '\n' ' ')" "old.mobileprovision oldw.mobileprovision "
exit $failures

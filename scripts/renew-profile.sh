#!/bin/bash
# Free Apple ID profiles last 7 days. Run daily by launchd (scripts/install-renew-agent.sh):
# when the release profile has under RENEW_HOURS left, set it aside so Xcode asks Apple for a new one,
# reinstall the release on each phone, and post a Mac notification with the result.
# A failed phone gets an alert with the time left, and tomorrow's run tries it again.
# Test: scripts/renew-profile-test.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE_NAMES=("iOS Team Provisioning Profile: com.farmacia.ios" "iOS Team Provisioning Profile: com.farmacia.ios.widget")
RENEW_HOURS="${RENEW_HOURS:-48}"
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
BACKUP="$HOME/Library/Developer/Xcode/profile-backup-farmacia"
PENDING="$BACKUP/pending" # phones still without the last renewal: when their app ends, then one id per line
PHONES=("00008110-001E04A92631801E:iPhone 13 Pro" "00008130-000815941122001C:iPhone lolita")

notify() { osascript -e "display notification \"$2\" with title \"Farmacia\" subtitle \"$1\""; }
# Puts the profiles back first: an alert can stay open for hours.
alert()  { put_back; osascript -e "display alert \"Farmacia: $1\" message \"$2\" as critical giving up after 43200" >/dev/null; }

# The profiles named $2 in folder $1.
release_profiles() {
  local f
  for f in "$1"/*.mobileprovision; do
    [ -e "$f" ] || continue
    [ "$(security cms -D -i "$f" 2>/dev/null | plutil -extract Name raw -o - - 2>/dev/null)" = "$2" ] && echo "$f"
  done
}

# When the app stops opening (epoch seconds): with whichever ends first, its own profile or the widget's. 0 if one is missing.
expiry() {
  local first="" name latest f exp t
  for name in "${PROFILE_NAMES[@]}"; do
    latest=0
    while IFS= read -r f; do
      exp="$(security cms -D -i "$f" 2>/dev/null | plutil -extract ExpirationDate raw -o - - 2>/dev/null)"
      t="$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$exp" +%s 2>/dev/null || echo 0)"
      [ "$t" -gt "$latest" ] && latest="$t"
    done < <(release_profiles "$PROFILES" "$name")
    if [ -z "$first" ] || [ "$latest" -lt "$first" ]; then first="$latest"; fi
  done
  echo "$first"
}

# Xcode reuses a profile that is still valid; without one it asks for a new one, with 7 full days.
set_aside() {
  local name f
  mkdir -p "$BACKUP"
  if [ "$before" -gt 0 ]; then rm -f "$BACKUP"/*.mobileprovision; fi # only the last ones are worth keeping
  for name in "${PROFILE_NAMES[@]}"; do
    while IFS= read -r f; do mv "$f" "$BACKUP/"; done < <(release_profiles "$PROFILES" "$name")
  done
  trap put_back EXIT
}
put_back() {
  local name f
  for name in "${PROFILE_NAMES[@]}"; do
    [ -z "$(release_profiles "$PROFILES" "$name")" ] || continue
    rm -f "$PENDING"
    while IFS= read -r f; do cp "$f" "$PROFILES/"; done < <(release_profiles "$BACKUP" "$name")
  done
}

# Whether the app or its widget has no profile for phone $1.
lacks_phone() {
  local name f found
  for name in "${PROFILE_NAMES[@]}"; do
    found=0
    while IFS= read -r f; do security cms -D -i "$f" 2>/dev/null | grep -qF "$1" && found=1; done < <(release_profiles "$PROFILES" "$name")
    [ "$found" = 1 ] || return 0
  done
  return 1
}

# Only that Xcode lists an account: its password can still be missing, which shows when building.
signed_in() { defaults read com.apple.dt.Xcode DVTDeveloperAccountManagerAppleIDLists 2>/dev/null | grep -qE "identifier|username"; }
signed_out_alert() { alert "Xcode is signed out" "Xcode has no Apple ID, so it can't renew the app (${left}h left). Open Xcode → Settings → Accounts, sign in, and run this right after: FORCE=1 scripts/renew-profile.sh"; }

hours_until() { echo $(( ($1 - $(date +%s)) / 3600 )); }

echo "== $(date) =="
before="$(expiry)"
left="$(hours_until "$before")"
echo "Profile: ${left}h left"
# Every day, not only when it's due: there is time to sign in. Without an account a build reuses the old profile.
if ! signed_in; then echo "Xcode is signed out"; signed_out_alert; exit 1; fi
if [ "${FORCE:-0}" = 1 ] || [ "$left" -lt "$RENEW_HOURS" ]; then
  set_aside
  # Written first: if the Mac stops halfway, tomorrow's run sees the new profile but still installs it.
  { echo "$before"; printf '%s\n' "${PHONES[@]%%:*}"; } > "$PENDING"
elif [ -s "$PENDING" ]; then
  before="$(head -1 "$PENDING")"; left="$(hours_until "$before")"
else
  exit 0
fi

failed=(); failed_ids=""; missing=""
for phone in "${PHONES[@]}"; do
  udid="${phone%%:*}"; label="${phone#*:}"
  if [ -s "$PENDING" ] && ! grep -qF "$udid" "$PENDING"; then continue; fi
  ok=0
  for try in 1 2 3; do
    if DEVICE_UDID="$udid" "$ROOT/scripts/release-build-install.sh"; then ok=1; break; fi
    echo "$label: try $try failed"
    # The credentials error alone also shows up in builds that work.
    if grep -qF "ARCHIVE FAILED" "$ROOT/build/archive.log" 2>/dev/null && grep -qE "No Accounts|Failed to load credentials" "$ROOT/build/archive.log"; then
      signed_out_alert
      exit 1
    fi
    sleep 30
  done
  [ "$ok" = 1 ] && echo "$label installed" || { failed+=("$label"); failed_ids+="$udid"$'\n'; lacks_phone "$udid" && missing="$label"; }
done

after="$(expiry)"
if [ "$after" -le "$before" ]; then
  echo "No new profile"
  rm -f "$PENDING"
  alert "the app was NOT renewed" "Xcode didn't get a newer profile: the app stops opening in ${left}h. Open Xcode → Settings → Accounts to check the account, then run: FORCE=1 scripts/renew-profile.sh"
elif [ ${#failed[@]} -eq 0 ]; then
  rm -f "$PENDING"
  notify "App renewed" "Installed on every iPhone that needed it. The profile lasts $(hours_until "$after")h more."
else
  printf '%s\n%s' "$before" "$failed_ids" > "$PENDING"
  if [ "$left" -le 0 ]; then when="The app has expired there."; else when="The app stops opening in ${left}h."; fi
  if [ -n "$missing" ]; then
    alert "couldn't renew ${failed[*]}" "$when The new profile doesn't include $missing. Open the project in Xcode, choose that iPhone and the Release configuration, and build once. Then run: scripts/renew-profile.sh"
    exit 1
  fi
  alert "couldn't renew ${failed[*]}" "$when Unlock the phone, put it on this Wi-Fi (or plug it in) and run: scripts/renew-profile.sh. Otherwise the daily run tries again tomorrow."
fi

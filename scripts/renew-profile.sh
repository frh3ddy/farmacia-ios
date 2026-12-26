#!/bin/bash
# Free Apple ID profiles last 7 days. Run daily by launchd (scripts/install-renew-agent.sh):
# when the release profile has under RENEW_HOURS left, set it aside so Xcode asks Apple for a new one,
# reinstall the release on each phone, and post a Mac notification with the result.
# A failed phone gets an alert with the time left, and tomorrow's run tries it again.
# Test: scripts/renew-profile-test.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE_NAME="iOS Team Provisioning Profile: com.farmacia.ios"
RENEW_HOURS="${RENEW_HOURS:-48}"
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
BACKUP="$HOME/Library/Developer/Xcode/profile-backup-farmacia"
PENDING="$BACKUP/pending" # phones still without the last renewal: when their app ends, then one id per line
PHONES=("00008110-001E04A92631801E:iPhone 13 Pro" "00008130-000815941122001C:iPhone lolita")

notify() { osascript -e "display notification \"$2\" with title \"Farmacia\" subtitle \"$1\""; }
alert()  { osascript -e "display alert \"Farmacia: $1\" message \"$2\" as critical giving up after 43200" >/dev/null; }

# The release profiles in folder $1.
release_profiles() {
  local f
  for f in "$1"/*.mobileprovision; do
    [ -e "$f" ] || continue
    [ "$(security cms -D -i "$f" 2>/dev/null | plutil -extract Name raw -o - - 2>/dev/null)" = "$PROFILE_NAME" ] && echo "$f"
  done
}

# Latest expiry (epoch seconds) of the release profile, 0 if none.
expiry() {
  local latest=0 f exp t
  while IFS= read -r f; do
    exp="$(security cms -D -i "$f" 2>/dev/null | plutil -extract ExpirationDate raw -o - - 2>/dev/null)"
    t="$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$exp" +%s 2>/dev/null || echo 0)"
    [ "$t" -gt "$latest" ] && latest="$t"
  done < <(release_profiles "$PROFILES")
  echo "$latest"
}

# Xcode reuses a profile that is still valid; without one it asks for a new one, with 7 full days.
set_aside() {
  local f
  mkdir -p "$BACKUP"
  if [ "$before" -gt 0 ]; then rm -f "$BACKUP"/*.mobileprovision; fi # only the last ones are worth keeping
  while IFS= read -r f; do mv "$f" "$BACKUP/"; done < <(release_profiles "$PROFILES")
  trap put_back EXIT
}
put_back() {
  local f
  [ "$(expiry)" = 0 ] || return 0
  rm -f "$PENDING"
  while IFS= read -r f; do cp "$f" "$PROFILES/"; done < <(release_profiles "$BACKUP")
}

signed_in() { defaults read com.apple.dt.Xcode DVTDeveloperAccountManagerAppleIDLists 2>/dev/null | grep -qE "identifier|username"; }
signed_out_alert() { alert "Xcode is signed out" "Xcode has no Apple ID, so it can't renew the app (${left}h left). Open Xcode → Settings → Accounts and sign in."; }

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

failed=(); failed_ids=""
for phone in "${PHONES[@]}"; do
  udid="${phone%%:*}"; label="${phone#*:}"
  if [ -s "$PENDING" ] && ! grep -qF "$udid" "$PENDING"; then continue; fi
  ok=0
  for try in 1 2 3; do
    if DEVICE_UDID="$udid" "$ROOT/scripts/release-build-install.sh"; then ok=1; break; fi
    echo "$label: try $try failed"
    if grep -qE "No Accounts|Failed to load credentials" "$ROOT/build/archive.log" 2>/dev/null; then
      signed_out_alert
      exit 1
    fi
    sleep 30
  done
  [ "$ok" = 1 ] && echo "$label installed" || { failed+=("$label"); failed_ids+="$udid"$'\n'; }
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
  alert "couldn't renew ${failed[*]}" "$when Unlock the phone, put it on this Wi-Fi (or plug it in) and run: scripts/renew-profile.sh. Otherwise the daily run tries again tomorrow."
fi

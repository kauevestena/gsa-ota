#!/usr/bin/env bash
# Deterministic regression for the default-index/official-index mismatch.
# Every APT/DPKG/sudo call is mocked; no network or package installation.
set -euo pipefail
tool=$(cd "$(dirname "$0")" && pwd)/download_replay_carlito.sh
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
mkdir "$temp/bin"
cat >"$temp/bin/apt-get" <<'MOCK'
#!/usr/bin/env bash
set -eu
printf '%s\n' "$*" >> "$LOG"
official=false
for arg in "$@"; do
  if [[ "$arg" == Dir::Etc::sourceparts=* ]]; then
    official=true
    path=${arg#*=}
    grep -Fxq 'URIs: https://archive.ubuntu.com/ubuntu' "$path/ubuntu.sources"
    grep -Fxq 'Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg' "$path/ubuntu.sources"
    [[ "$*" == *'Dir::Etc::sourcelist=/dev/null'* ]]
  fi
done
case "$*" in
  *update*) $official; [[ "$*" == *'APT::Update::Error-Mode=any'* ]]; touch "$UPDATED";;
  *download*) [[ "$*" == *'fonts-crosextra-carlito=20230309-2'* ]]
    if [[ "$MODE" == default ]] || { $official && [[ "$MODE" == cached || ( "$MODE" == refreshed && -f "$UPDATED" ) ]]; }; then
      touch fonts-crosextra-carlito_20230309-2_all.deb
    else
      exit 100
    fi;;
  *) exit 3;;
esac
MOCK
cat >"$temp/bin/dpkg-deb" <<'MOCK'
#!/usr/bin/env bash
set -eu
case "$1" in
  -f) if [[ "$3" == Package ]]; then echo fonts-crosextra-carlito; else echo "${VERSION:-20230309-2}"; fi;;
  -x) mkdir -p "$3/usr/share/fonts/truetype/crosextra"; touch "$3/usr/share/fonts/truetype/crosextra/Carlito-Regular.ttf";;
  *) exit 2;;
esac
MOCK
cat >"$temp/bin/dpkg" <<'MOCK'
#!/usr/bin/env bash
[[ "$*" == --print-architecture ]] && echo amd64
MOCK
cat >"$temp/bin/grep" <<'MOCK'
#!/usr/bin/env bash
if [[ "$*" == "-qx VERSION_CODENAME=noble /etc/os-release" ]]; then exit 0; fi
exec /usr/bin/grep "$@"
MOCK
cat >"$temp/bin/sudo" <<'MOCK'
#!/usr/bin/env bash
exec "$@"
MOCK
chmod +x "$temp/bin/"*
export PATH="$temp/bin:$PATH"
for MODE in default cached refreshed fail; do
  t="$temp/$MODE"
  mkdir "$t"
  export MODE LOG="$t/log" UPDATED="$t/updated"
  if bash "$tool" "$t" >"$t/out" 2>&1; then
    [[ "$MODE" != fail ]]
    grep -Fxq GSA_OTA_REPLAY_CARLITO_READY "$t/out"
    [[ -r "$t/pkg/usr/share/fonts/truetype/crosextra/Carlito-Regular.ttf" ]]
  else
    [[ "$MODE" == fail ]]
    ! grep -Fxq GSA_OTA_REPLAY_CARLITO_READY "$t/out"
  fi
  if [[ "$MODE" == refreshed || "$MODE" == fail ]]; then test -f "$UPDATED"; else test ! -f "$UPDATED"; fi
done
t="$temp/version"
mkdir "$t"
export MODE=default LOG="$t/log" UPDATED="$t/updated" VERSION=bad
if bash "$tool" "$t" >"$t/out" 2>&1; then exit 1; fi
! grep -Fxq GSA_OTA_REPLAY_CARLITO_READY "$t/out"
echo 'GSA_OTA_REPLAY_CARLITO_ACQUISITION_PASS 5'

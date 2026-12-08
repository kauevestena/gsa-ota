#!/usr/bin/env bash
# Ubuntu runner setup only. Keep live APT sources and existing signature
# verification intact; retry a slow acquisition before invoking dpkg.
set -euo pipefail

tools_available() {
  for tool in xvfb-run xauth ffmpeg ffprobe; do
    command -v "$tool" >/dev/null || return 1
  done
}

download_packages() {
  local time_limit=$1
  shift
  sudo timeout --kill-after=10s "$time_limit" bash -eu -c '
    apt=(apt-get -o Acquire::Retries=1 -o Acquire::http::Timeout=25
      -o Acquire::https::Timeout=25 -o APT::Update::Error-Mode=any "$@")
    "${apt[@]}" update
    "${apt[@]}" --download-only -y --no-install-recommends install xvfb xauth ffmpeg
  ' apt-replay-download "$@"
}

if ! tools_available; then
  options=()
  if ! download_packages 125s; then
    # The standard CI job pins Ubuntu Noble x86-64. Use only the official
    # archive and security pockets if its regional mirror is too slow.
    grep -qx 'VERSION_CODENAME=noble' /etc/os-release
    test "$(dpkg --print-architecture)" = amd64
    temp=$(mktemp -d)
    trap 'rm -rf -- "$temp/sources"; rmdir -- "$temp" 2>/dev/null || true' EXIT
    chmod 755 "$temp"
    mkdir "$temp/sources"
    cat >"$temp/sources/ubuntu.sources" <<'SOURCES'
Types: deb
URIs: https://archive.ubuntu.com/ubuntu
Suites: noble noble-updates noble-backports
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: https://security.ubuntu.com/ubuntu
Suites: noble-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
SOURCES
    options=(-o Dir::Etc::sourcelist=/dev/null -o "Dir::Etc::sourceparts=$temp/sources")
    echo 'Default Ubuntu mirror did not finish acquiring replay dependencies; trying the official archive.'
    download_packages 185s "${options[@]}"
  fi
  # Do not use the mirror fallback to mask any package install failure.
  # Once verified archives are on disk, there is no further network wait.
  sudo apt-get "${options[@]}" --no-download -y --no-install-recommends install xvfb xauth ffmpeg
fi
for tool in xvfb-run xauth ffmpeg ffprobe; do command -v "$tool"; done
echo 'GSA_OTA_REPLAY_DEPENDENCIES_READY'

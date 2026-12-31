#!/usr/bin/env bash
# Acquire only the pinned replay font, without installing it globally or
# altering the renderer's other font fixtures. Ubuntu CI runner only.
set -euo pipefail
[[ $# == 1 && -d "$1" ]]
runtime=$(cd "$1" && pwd)
package=fonts-crosextra-carlito
version=20230309-2
options=(-o Acquire::Retries=1 -o Acquire::http::Timeout=25 -o Acquire::https::Timeout=25)
download() (
  cd "$1"
  shift
  timeout --kill-after=10s 50s apt-get "${options[@]}" "$@" download "$package=$version"
)
default_area=$(mktemp -d "$runtime/carlito-default.XXXXXX")
if download "$default_area"; then
  chosen="$default_area"
else
  # The replay dependency installer may have populated the signed official
  # index rather than the regional runner's default index. Reuse it with
  # exactly the same official source definitions before refreshing it.
  grep -qx 'VERSION_CODENAME=noble' /etc/os-release
  test "$(dpkg --print-architecture)" = amd64
  sources=$(mktemp -d)
  trap 'rm -rf -- "$sources"' EXIT
  chmod 755 "$sources"
  cat >"$sources/ubuntu.sources" <<'SOURCES'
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
  official=(-o Dir::Etc::sourcelist=/dev/null -o "Dir::Etc::sourceparts=$sources")
  chosen=$(mktemp -d "$runtime/carlito-official.XXXXXX")
  echo 'Default Carlito index unavailable; trying the signed official archive.'
  if ! download "$chosen" "${official[@]}"; then
    sudo timeout --kill-after=10s 125s apt-get "${options[@]}" "${official[@]}" -o APT::Update::Error-Mode=any update
    chosen=$(mktemp -d "$runtime/carlito-refresh.XXXXXX")
    download "$chosen" "${official[@]}"
  fi
fi
shopt -s nullglob
archives=("$chosen"/fonts-crosextra-carlito_*.deb)
[[ ${#archives[@]} == 1 ]]
test "$(dpkg-deb -f "${archives[0]}" Package)" = "$package"
test "$(dpkg-deb -f "${archives[0]}" Version)" = "$version"
dpkg-deb -x "${archives[0]}" "$runtime/pkg"
test -r "$runtime/pkg/usr/share/fonts/truetype/crosextra/Carlito-Regular.ttf"
echo 'GSA_OTA_REPLAY_CARLITO_READY'

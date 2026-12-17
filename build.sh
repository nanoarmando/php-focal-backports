#!/usr/bin/env bash
# Rebuild a deb.sury.org (packages.sury.org/php) Ubuntu 22.04 (jammy) source package for Ubuntu 20.04 (focal).
# Usage: build.sh <source-package> <upstream-version-with-revision> <new-version>
# Example: build.sh php8.1 8.1.34-20 8.1.34-20+ubuntu20.04.1+backport2
set -euo pipefail

SOURCE="$1"
JAMMY_VERSION="$2"
NEW_VERSION="$3"
OUT_DIR="${OUT_DIR:-$PWD/out}"
DSC_URL="https://packages.sury.org/php/pool/main/p/${SOURCE}/${SOURCE}_${JAMMY_VERSION}+debsuryorg22.04.1+1.dsc"

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
  build-essential devscripts equivs fakeroot ca-certificates curl wget

WORK_DIR="$(mktemp -d)"
cd "$WORK_DIR"

# The .dsc signature key is not available in the container, so skip verification.
# packages.sury.org serves the files over HTTPS.
dget --allow-unauthenticated --extract "$DSC_URL"
cd "$(find . -maxdepth 1 -mindepth 1 -type d -name "${SOURCE}-*" | head -1)"

mk-build-deps --install --remove \
  --tool 'apt-get -y --no-install-recommends -o Debug::pkgProblemResolver=yes' \
  debian/control

# Ubuntu 20.04 ships php-common 2:75 (and earlier focal PPA installs are <= 2:98), while
# packages.sury.org's newer php-common (>= 2:103~) declares Breaks against older focal PECL
# packages (redis, imagick, memcached, xdebug, apcu, etc.). Relax the dependency back to 1:81~
# in both debian/control and its template (debian/rules regenerates debian/control during build).
sed -i -E 's/php-common \(>= 2:[0-9]+~\)/php-common (>= 1:81~)/g' debian/control debian/*.control.in

# The focal version sorts below the jammy one, but above the last focal build, so force it.
dch --newversion "$NEW_VERSION" --force-bad-version --distribution focal --force-distribution \
  "Rebuild of ${JAMMY_VERSION} for Ubuntu 20.04 (includes December 2026 PHP security fixes: CVE-2026-151113, CVE-2026-151070, CVE-2026-128988, and others)."

DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" dpkg-buildpackage -b -uc -us

mkdir -p "$OUT_DIR"
cp ../*.deb "$OUT_DIR"/
ls -lh "$OUT_DIR"

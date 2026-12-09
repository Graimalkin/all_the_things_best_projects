#!/usr/bin/env bash
# Build and install the reSpeaker 2-Mics HAT (WM8960) driver for the running kernel.
#
# Seeed's own seeed-voicecard repo stopped getting updates in 2023 and does not
# build on current kernels. HinTak's fork keeps one branch per kernel version,
# up to v6.14. Kernels 6.15 and newer (current Raspberry Pi OS ships 6.18) need
# the open pull request HinTak/seeed-voicecard#48, which lives on trnila's v6.15
# branch. LVA's lead maintainer tested that branch on 6.18 and reports it works.
#
# Run it on a fresh install, and again whenever a system update moves you to a
# new kernel and the HAT disappears from `arecord -l`.
#
# Usage: ./install-voicecard.sh
set -euo pipefail

KERNEL="$(uname -r)"
MAJOR_MINOR="$(echo "$KERNEL" | cut -d. -f1,2)"
MAJOR="${MAJOR_MINOR%%.*}"
MINOR="${MAJOR_MINOR#*.}"

if [ "$MAJOR" -gt 6 ] || { [ "$MAJOR" -eq 6 ] && [ "$MINOR" -ge 15 ]; }; then
  REPO="https://github.com/trnila/seeed-voicecard.git"
  BRANCH="v6.15"
else
  REPO="https://github.com/HinTak/seeed-voicecard.git"
  BRANCH="v${MAJOR_MINOR}"
fi

echo "Kernel $KERNEL: building seeed-voicecard from $REPO, branch $BRANCH"

cd "$HOME"
rm -rf seeed-voicecard
if ! git clone --single-branch -b "$BRANCH" "$REPO" seeed-voicecard; then
  echo "No branch $BRANCH for kernel $KERNEL. Check the branch list at $REPO"
  exit 1
fi

cd seeed-voicecard
sudo ./install.sh

echo "Done. Reboot, then check that 'arecord -l' lists the HAT."

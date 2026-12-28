#!/usr/bin/env bash
# ci-test-keys.sh — fill a CI build volume with THROWAWAY signing keys and mark it as such.
#
#   EOS_BUILD_VOLUME=<volume> scripts/ci-test-keys.sh
#
# A CI runner needs a package key, a boot key and a Secure Boot key to build a complete image,
# and it should not hold the real ones. This generates what is missing and writes the marker
# build/ci-test-keys, which scripts/ci-build-image.sh reads. Existing keys are kept, so running
# it again changes nothing. No private key is printed. A missing PACKAGE key is left to cookbook,
# which mints one on the first build of a marked tree.
#
# It refuses the volume when its package key is the one the project records: that tree belongs to
# the operator. There is no default volume, because the usual one (eos-work) is that tree.
set -euo pipefail
cd "$(dirname "$0")/.."
VOL="${EOS_BUILD_VOLUME:-}"
IMAGE="${EOS_BUILD_IMAGE:-localhost/redox-base:latest}"
[ -n "$VOL" ] || { echo "ci-test-keys: set EOS_BUILD_VOLUME to the CI build volume" >&2; exit 2; }
podman volume exists "$VOL" || { echo "ci-test-keys: no such volume: $VOL" >&2; exit 2; }

inbox(){ podman run --rm -v "$VOL":/work -v eos-root:/root "$IMAGE" bash -lc "set -euo pipefail; cd /work/redox; $1"; }
pkey(){ sed -n 's/^pkey = "\([0-9a-f]\{64\}\)".*/\1/p'; }

want="$(pkey < keys/eos-pkg-signing.pub.toml)"
have="$(inbox 'if [ -f build/id_ed25519.pub.toml ]; then cat build/id_ed25519.pub.toml; fi' | pkey)"
[ -n "$want" ] || { echo "ci-test-keys: cannot read keys/eos-pkg-signing.pub.toml" >&2; exit 2; }
if [ "$have" = "$want" ]; then
  echo "ci-test-keys: volume '$VOL' holds the project's real package key -- refusing to touch it" >&2
  exit 2
fi
# Keys placed by the operator look the same as generated ones, so an unmarked tree that already
# has boot or Secure Boot keys needs an explicit yes.
if ! inbox 'test -e build/ci-test-keys' && [ -z "${EOS_ADOPT_KEYS:-}" ] \
   && inbox 'test -e build/boot-signing/boot.key || test -e build/sb-signing/mok.key || test -e build/id_ed25519.toml'; then
  echo "ci-test-keys: volume '$VOL' already has signing keys and is not marked as a test tree." >&2
  echo "              If they are throwaway keys, run again with EOS_ADOPT_KEYS=1." >&2
  exit 2
fi

if ! inbox 'test -s build/boot-signing/boot.key'; then
  EOS_BOOT_SELFTEST=1 EOS_BUILD_VOLUME="$VOL" bash scripts/eos-boot-setup-key.sh
fi
if ! inbox 'test -s build/sb-signing/mok.key && test -s build/sb-signing/mok.crt'; then
  EOS_SB_SELFTEST=1 EOS_BUILD_VOLUME="$VOL" bash scripts/eos-sb-setup-key.sh
fi
inbox 'echo "throwaway signing keys for CI; see scripts/ci-test-keys.sh" > build/ci-test-keys'
echo "ci-test-keys: volume '$VOL' is ready and marked as a TEST tree"

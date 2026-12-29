#!/usr/bin/env bash
# ci-build-image.sh — the build half of the two `build-image` CI jobs: check the keys, sync the
# commit into the build tree, build the images, prove they came from THIS commit, export them.
#
#   scripts/ci-build-image.sh aarch64|x86_64
#
# WHY A SCRIPT. The two jobs carried separate copies of these steps, and both had drifted from
# scripts/eos-build.sh: neither rebuilt the host tools, checked the source revisions, or passed
# the index serial. One implementation, two callers.
#
# KEYS ARE CHECKED FIRST, because the failures they cause come last. Without
# build/sb-signing/mok.crt the job died in eos-esp-add-cert.sh AFTER the whole build, and a
# package key other than keys/eos-pkg-signing.pub.toml died at the first package signed.
#
# TEST KEYS. A runner should not hold the project's real signing keys: every job of every project
# that may use the runner can read them. A tree prepared with scripts/ci-test-keys.sh carries the
# marker build/ci-test-keys. Only there is the recorded package key replaced -- inside the build
# tree, never in the repository -- by the tree's own throwaway one, and the artefacts are named
# *.testkeys.*. Without the marker a different key stops the job, as before.
#
# Writes to the current directory: harddrive-<arch>.img, <medium>, keys-<arch>.txt,
# sbom-<arch>.cdx.json, build-<arch>.log, and image-<arch>.env (MEDIUM_FILE, KEYS_SUFFIX).
# Exit: 1 = the build or a check failed, 2 = the runner is not set up for this.
set -euo pipefail

ARCH="${1:-}"
case "$ARCH" in x86_64|aarch64) ;; *) echo "usage: ci-build-image.sh x86_64|aarch64" >&2; exit 2 ;; esac
CONFIG_NAME="${CONFIG_NAME:-eos}"
C="${EOS_CONTAINER:-eosbuild}"
TREE=/work/redox
B="build/$ARCH/$CONFIG_NAME"
LOG="build-$ARCH.log"
RECORD=keys/eos-pkg-signing.pub.toml

inbox(){ podman exec "$C" bash -lc "set -euo pipefail; cd $TREE; $1"; }
pkey(){ sed -n 's/^pkey = "\([0-9a-f]\{64\}\)".*/\1/p'; }

podman exec "$C" test -d "$TREE" || { echo "ci-build: no $TREE in container '$C' (scripts/eos-container-setup.sh)" >&2; exit 2; }

# ── 1. keys, before anything expensive ─────────────────────────────────────
# The volume is read from the container, so eos-esp-add-cert.sh takes the certificate from the
# tree that is actually built instead of from the default volume name.
VOL="$(podman inspect "$C" --format '{{range .Mounts}}{{if eq .Destination "/work"}}{{.Name}}{{end}}{{end}}')"
[ -n "$VOL" ] || { echo "ci-build: container '$C' has no named volume at /work" >&2; exit 2; }

TEST=""
if inbox 'test -e build/ci-test-keys'; then TEST=1; fi
bad=0
for f in build/id_ed25519.toml build/id_ed25519.pub.toml build/sb-signing/mok.key build/sb-signing/mok.crt; do
  # A new test tree has no package key yet; cookbook mints one below.
  case "$TEST$f" in 1build/id_*) continue ;; esac
  inbox "test -s $f" || { echo "ci-build: missing in volume '$VOL': $f" >&2; bad=1; }
done
if [ "$bad" = 1 ]; then
  echo "ci-build: this runner has no complete set of signing keys. For throwaway ones:" >&2
  echo "            EOS_BUILD_VOLUME=$VOL scripts/ci-test-keys.sh" >&2
  exit 2
fi
tree_key(){ inbox 'if [ -f build/id_ed25519.pub.toml ]; then cat build/id_ed25519.pub.toml; fi' | pkey; }
have="$(tree_key)"
want="$(git show "HEAD:$RECORD" | pkey)"
[ -n "$want" ] && [ -n "$have$TEST" ] || { echo "ci-build: cannot read the package public keys" >&2; exit 2; }

KEYS_SUFFIX=""
if [ -n "$TEST" ]; then
  if [ "$have" = "$want" ]; then
    echo "ci-build: volume '$VOL' is marked as holding TEST keys, but its package key is the project's real one." >&2
    echo "          Refusing to label a real identity as a throwaway one." >&2
    exit 2
  fi
  KEYS_SUFFIX=".testkeys"
  echo "ci-build: TEST KEYS -- these images prove that the commit builds, boots and installs. Do not publish them."
elif [ "$have" != "$want" ]; then
  echo "ci-build: volume '$VOL' signs packages with $have" >&2
  echo "          but $RECORD records        $want" >&2
  echo "          Restore the recorded key, or prepare a test tree: scripts/ci-test-keys.sh" >&2
  exit 2
fi

# ── 2. this commit's tracked files ─────────────────────────────────────────
echo "ci-build: sync $(git rev-parse --short HEAD) -> $C:$TREE (volume $VOL)"
git archive --format=tar HEAD | podman exec -i "$C" tar -C "$TREE" -xf -
if [ -n "$TEST" ]; then
  if [ -n "$have" ]; then inbox "cp build/id_ed25519.pub.toml $RECORD"; else inbox "rm -f $RECORD"; fi
fi

# ── 3. build ───────────────────────────────────────────────────────────────
# A shallow clone counts wrong, and a wrong serial is worse than none: clients refuse an index
# older than the one they have seen.
SERIAL=""
if [ "$(git rev-parse --is-shallow-repository)" = false ]; then SERIAL="$(git rev-list --count HEAD)"; fi

MEDIUM="$(inbox "make -s print-installer-medium ARCH=$ARCH CONFIG_NAME=$CONFIG_NAME")"
MEDIUM_FILE="$(basename "$MEDIUM")"
case "$MEDIUM_FILE" in eos-*-"$ARCH"-installer.img) ;; *) echo "ci-build: unexpected medium name '$MEDIUM'" >&2; exit 1 ;; esac
echo "ci-build: medium is $MEDIUM"

# make does not rebuild its own host tools (see eos-build.sh). And it skips cooking while repo.tag
# is newer than the config, whatever the commit changed, so the stamp and the images go first:
# whatever exists afterwards was made by this run. Packages that did not change stay cached.
#
# The output goes to a file. A from-scratch build prints ~35 MB, GitLab cuts a job log at 4 MB,
# and the smoke tests that follow would be invisible.
rc=0
podman exec --env EOS_REPO_SERIAL="$SERIAL" --env GIT_TERMINAL_PROMPT=0 --env JOBS="${COOKBOOK_MAKE_JOBS:-}" "$C" bash -lc "
  set -euo pipefail; cd $TREE
  # One job per CPU, but at most one per GiB of memory.
  if [ -z \"\$JOBS\" ]; then
    JOBS=\$(nproc); gib=\$(awk '/^MemTotal/ {print int(\$2/1048576)}' /proc/meminfo)
    if [ \"\$gib\" -ge 1 ] && [ \"\$gib\" -lt \"\$JOBS\" ]; then JOBS=\$gib; fi
  fi
  export COOKBOOK_MAKE_JOBS=\$JOBS; echo \"jobs: \$JOBS\"
  cargo build --release --bin repo --bin repo_builder --bin cookbook_redoxer
  bash scripts/eos-relibc-fresh.sh $ARCH
  rm -f $B/repo.tag $B/harddrive.img $MEDIUM
  make CI=1 ARCH=$ARCH CONFIG_NAME=$CONFIG_NAME all $MEDIUM
" > "$LOG" 2>&1 || rc=$?
if [ "$rc" != 0 ]; then
  echo "ci-build: FAIL -- the build exited with $rc. Last 80 lines; all of it is in $LOG:" >&2
  tail -n 80 "$LOG" >&2
  exit 1
fi
echo "ci-build: built ($(wc -l < "$LOG" | tr -d ' ') log lines)"

# ── 4. is it what this commit describes? ───────────────────────────────────
inbox 'python3 scripts/eos-check-source-revs.py'
have="$(tree_key)"
# Cookbook compares the key only when it WRITES a package, so a cached one can carry another.
podman exec -i "$C" python3 - "$TREE/repo/$ARCH-unknown-redox" "$have" <<'PY'
import glob, os, sys
repo, want = sys.argv[1:]
files = sorted(glob.glob(os.path.join(repo, "*.pkgar")))
bad = []
for path in files:
    with open(path, "rb") as fh:
        head = fh.read(96)          # signature[64] || public_key[32]
    if head[64:96].hex() != want:
        bad.append(os.path.basename(path))
if not files or bad:
    sys.exit("ci-build: FAIL -- packages signed with another key: %s" % (", ".join(bad) or "no packages found at all"))
print("ci-build: %d packages, all signed with %s..." % (len(files), want[:16]))
PY

# ── 5. export ──────────────────────────────────────────────────────────────
podman cp "$C:$TREE/$B/harddrive.img" "harddrive-$ARCH.img"
podman cp "$C:$TREE/$MEDIUM" "$MEDIUM_FILE"
EOS_BUILD_VOLUME="$VOL" bash scripts/eos-esp-add-cert.sh "$MEDIUM_FILE"

ver="${MEDIUM_FILE#eos-}"; ver="${ver%-"$ARCH"-installer.img}"
# Deterministic: real blake3 and source revisions, stamped with the commit's own date.
inbox "mkdir -p sbom; python3 scripts/gen-sbom.py --repo-dir repo/$ARCH-unknown-redox --target $ARCH-unknown-redox --eos-version $ver --eos-commit $(git rev-parse HEAD) --timestamp $(git show -s --format=%cI HEAD) --out sbom/eos-$ARCH.cdx.json"
podman cp "$C:$TREE/sbom/eos-$ARCH.cdx.json" "sbom-$ARCH.cdx.json"

bootkey="none: kernel and initfs are not signed or verified"
if inbox 'test -s build/boot-signing/boot.pub.bin'; then
  bootkey="$(inbox 'sha256sum build/boot-signing/boot.pub.bin' | cut -c1-64)"
fi
{
  if [ -n "$KEYS_SUFFIX" ]; then echo "TEST KEYS -- do not publish or install on a machine you rely on."; else echo "Keys recorded by the project."; fi
  echo "commit:                   $(git rev-parse HEAD)"
  echo "package key:              $have"
  echo "boot key, sha256:         $bootkey"
  echo "Secure Boot cert, sha256: $(inbox 'openssl x509 -in build/sb-signing/mok.crt -outform DER | sha256sum' | cut -c1-64)"
} > "keys-$ARCH.txt"
cat "keys-$ARCH.txt"
printf 'MEDIUM_FILE=%s\nKEYS_SUFFIX=%s\n' "$MEDIUM_FILE" "$KEYS_SUFFIX" > "image-$ARCH.env"

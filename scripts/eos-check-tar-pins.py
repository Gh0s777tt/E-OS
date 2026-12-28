#!/usr/bin/env python3
"""Every recipe reachable from an image config must pin its source: blake3 for a tarball, rev for git.

WHY. src/cook/fetch.rs warns and continues when a `tar` source carries no `blake3`, and
src/config.rs installs a default mirror rewrite sending every ftp.gnu.org URL to a third-party
mirror. Together that means an unpinned tarball is fetched from a host the project has no
relationship with and built without an integrity check. Measured 2026-08-30: exactly one recipe in
the image closure was in that state -- `mpc`, a dependency of gcc13, the cross-compiler that
produces every E-OS binary.

GIT. A git source with a branch and no `rev` builds whatever the branch holds that day. Measured
2026-12-28: a clean build failed in libgcc because the gcc13 branch had moved on, and five more
recipes in the closure were in the same state.

SCOPE. Only the closure reachable from config/*/eos.toml. Recipes outside it are reported as
advisory, because an unpinned recipe nobody builds is untidy, not dangerous.
"""
import os
import re
import sys

try:
    import tomllib  # Python 3.11+
except ImportError:  # 3.9 / 3.10
    import tomli as tomllib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RECIPES = os.path.join(ROOT, "recipes")


def config_closure():
    """Package names declared across the include chain of every config/*/eos.toml."""
    names, seen = set(), set()

    missing = []

    def load(path, referrer=None):
        if path in seen:
            return
        if not os.path.exists(path):
            # A silent `return` stood here. It made a MISSING config indistinguishable from a
            # config that declares nothing: the closure came back empty, every recipe fell into
            # the "not in the image closure" advisory bucket, and the gate printed
            # "ok: ... (0 recipes walked)" and exited 0. This tree has been reorganised before,
            # so "the config moved" is not a hypothetical. Record it and fail below instead.
            missing.append((os.path.relpath(path, ROOT), referrer))
            return
        seen.add(path)
        with open(path, "rb") as fh:
            data = tomllib.load(fh)
        for name, spec in (data.get("packages") or {}).items():
            if spec != "ignore":
                names.add(name)
        for inc in data.get("include") or []:
            load(os.path.normpath(os.path.join(os.path.dirname(path), inc)),
                 os.path.relpath(path, ROOT))

    for arch in ("x86_64", "aarch64"):
        load(os.path.join(ROOT, "config", arch, "eos.toml"))
    if missing:
        raise SystemExit(
            "tar-pins: FAIL — the image config closure could not be read:\n"
            + "\n".join(
                f"  {rel} is missing"
                + (f" (included from {ref})" if ref else " (top-level image config)")
                for rel, ref in missing
            )
            + "\n  With the closure incomplete this gate cannot tell a pinned tarball from an\n"
              "  unreachable one, so it refuses rather than reporting ok on nothing."
        )

    # The toolchain is NOT reachable from the image configs, and it is exactly where the defect this
    # gate exists for was found: mpc is a dependency of gcc13, which mk/prefix.mk cooks directly.
    # Seed those roots explicitly, parsed from the makefile so the list cannot rot silently.
    prefix = os.path.join(ROOT, "mk", "prefix.mk")
    if not os.path.exists(prefix):
        # Same silence as the config closure above used to have: without this file the toolchain
        # roots are simply absent, and the gate would walk a smaller closure without saying so.
        raise SystemExit(
            "tar-pins: FAIL — mk/prefix.mk is missing, so the toolchain roots could not be\n"
            "  seeded. Those are exactly where the defect this gate exists for was found\n"
            "  (mpc, a dependency of gcc13). Refusing to report on a partial closure."
        )
    text = open(prefix, encoding="utf-8", errors="replace").read()
    for m in re.finditer(r"\$\(REPO_BIN\)\s+cook\s+([^\n]+)", text):
        for token in m.group(1).split():
            if token.startswith("$") or token.startswith("-"):
                continue
            names.add(token.split(":", 1)[-1])
    return names


def recipe_index():
    """name -> (path, parsed recipe), plus the recipes that could not be parsed.

    `except Exception: continue` stood here on its own. A recipe.toml that tomllib cannot read
    fell out of the index, and main()'s `name not in index: continue` then dropped it silently
    from the closure -- so the one gate that checks whether a fetched tarball is pinned never
    looked at it. Two silences compounding: the parse error was swallowed here, and the absence
    was read as "not part of the image" there. Collect the failures instead and let the caller
    refuse; a recipe whose manifest cannot be read is not a recipe whose tarball can be judged.
    """
    out, unreadable, wip = {}, [], []
    for base, dirs, files in os.walk(RECIPES):
        if "recipe.toml" not in files:
            continue
        path = os.path.join(base, "recipe.toml")
        if "wip" in base.split(os.sep):
            wip.append((os.path.basename(base), path))
            continue
        try:
            with open(path, "rb") as fh:
                out[os.path.basename(base)] = (path, tomllib.load(fh))
        except Exception as exc:
            unreadable.append((os.path.relpath(path, ROOT), str(exc).splitlines()[0]))
    # recipes/wip was skipped entirely, yet the image ships recipes from it (bottom, libonig,
    # libxkbcommon, uutils-procps). Index them too; main() drops the ones no image reaches.
    for name, path in wip:
        try:
            with open(path, "rb") as fh:
                out.setdefault(name, (path, tomllib.load(fh)))
        except Exception:
            out.setdefault(name, (path, None))
    return out, unreadable


def main():
    index, unreadable = recipe_index()
    if unreadable:
        print("BAD: %d recipe manifest(s) could not be parsed, so their tarballs were never judged:"
              % len(unreadable))
        for rel, why in unreadable:
            print(f"  {rel}: {why}")
        print("  Fix the TOML. An unparseable recipe is invisible to this gate, which is worse")
        print("  than an unpinned one: nothing reports it at all.")
        return 1
    frontier, closure = list(config_closure()), set()
    while frontier:
        name = frontier.pop()
        if name not in index:
            name = name.split(".", 1)[0]  # "llvm21.dev" is an output of the recipe llvm21
        if name in closure or name not in index:
            continue
        closure.add(name)
        path, recipe = index[name]
        if recipe is None:
            print(f"BAD: {os.path.relpath(path, ROOT)} is in the image closure and could not be parsed")
            return 1
        # Dependencies live in three places depending on the recipe's shape. gcc13 declares them
        # under [build], which the first version of this walker missed entirely — which is how the
        # gate managed to pass while the very recipe it was written for stayed unpinned.
        for section in (recipe, recipe.get("package") or {}, recipe.get("build") or {}):
            if not isinstance(section, dict):
                continue
            for key in ("dependencies", "build_dependencies", "dev-dependencies"):
                value = section.get(key)
                if isinstance(value, list):
                    frontier.extend(v.split(":", 1)[-1] for v in value if isinstance(v, str))

    unpinned_git = []
    unpinned_in, unpinned_out = [], []
    for name, (path, recipe) in sorted(index.items()):
        if name not in closure and (recipe is None or "wip" in path.split(os.sep)):
            continue
        src = recipe.get("source") or {}
        if name in closure and src.get("git") and not src.get("rev"):
            unpinned_git.append((name, os.path.relpath(path, ROOT)))
        has_tar = bool(src.get("tar") or recipe.get("tar"))
        has_b3 = bool(src.get("blake3") or recipe.get("blake3"))
        if has_tar and not has_b3:
            rel = os.path.relpath(path, ROOT)
            (unpinned_in if name in closure else unpinned_out).append((name, rel))

    for name, rel in unpinned_out:
        print(f"  advisory: {name} has a tar source with no blake3 ({rel}) — not in the image closure")

    if unpinned_in:
        print(f"BAD: {len(unpinned_in)} recipe(s) in the image closure fetch a tarball with no blake3:")
        for name, rel in unpinned_in:
            print(f"  {name}  ({rel})")
        print("  Fetch the tarball from its canonical host, verify it against the upstream")
        print("  checksum, compute blake3, and add it to the recipe.")
    if unpinned_git:
        print(f"BAD: {len(unpinned_git)} recipe(s) in the image closure follow a git branch with no rev:")
        for name, rel in unpinned_git:
            print(f"  {name}  ({rel})")
        print("  Add the full commit the image was last tested with as `rev`.")
    if unpinned_in or unpinned_git:
        return 1

    print(f"  ok: every recipe in the image closure pins its source ({len(closure)} recipes walked)")
    return 0


if __name__ == "__main__":
    sys.exit(main())

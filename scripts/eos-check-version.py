#!/usr/bin/env python3
"""Every place where the image states the E-OS version agrees with EOS_VERSION (finding G-17).

Until 2026-12-29 the installation medium was named 0.2.0 and the system it installed called
itself 0.1.0, because nothing compared the two. The number comes from mk/config.mk, the codename
from the milestone table in ROADMAP.md.

    python3 scripts/eos-check-version.py             # exit 0 = agree, 1 = disagree, 2 = cannot run
    python3 scripts/eos-check-version.py --selftest
"""
import re
import sys
from pathlib import Path

CONFIGS = ("config/x86_64/eos.toml", "config/aarch64/eos.toml")
RECIPE = "recipes/other/eos/recipe.toml"
MAKE = "mk/config.mk"
ROADMAP = "ROADMAP.md"


class CannotRun(Exception):
    pass


def expected(files):
    m = re.search(r"^EOS_VERSION\?=(\d+\.\d+\.\d+)$", files[MAKE], re.M)
    if not m:
        raise CannotRun(f"no EOS_VERSION?=x.y.z in {MAKE}")
    ver = m.group(1)
    m = re.search(r'^\| \*\*v' + re.escape(ver) + r' "([A-Za-z]+)"\*\* \|', files[ROADMAP], re.M)
    if not m:
        raise CannotRun(f"no codename for v{ver} in the milestone table of {ROADMAP}")
    return ver, m.group(1)


def problems(files):
    ver, name = expected(files)
    want = {c: (f'PRETTY_NAME="E-OS {ver} ({name})"', f'VERSION="{ver} ({name})"',
                f'VERSION_ID="{ver}"', f"VERSION_CODENAME={name.lower()}",
                f'  E-OS {ver} "{name}"  -', f'Welcome to E-OS {ver} "{name}"') for c in CONFIGS}
    want[RECIPE] = (f"E-OS {ver} {name} ", f"E-OS {ver} ({name})")
    out = []
    for path, lines in want.items():
        out += [f"{path}: missing: {w.strip()}" for w in lines if w not in files[path]]
        # A place added later with another number.
        out += [f"{path}: states {m.group(0)}" for m in re.finditer(r"E-OS (\d+\.\d+\.\d+)", files[path])
                if m.group(1) != ver]
    return out, ver, name


def selftest(files):
    ver, name = expected(files)
    if problems(files)[0]:
        print("selftest: the tree itself disagrees; run without --selftest first")
        return 1
    cases = [
        ("os-release number", CONFIGS[0], f'VERSION_ID="{ver}"', 'VERSION_ID="9.9.9"'),
        ("codename", CONFIGS[1], f"VERSION_CODENAME={name.lower()}", "VERSION_CODENAME=other"),
        ("login banner", CONFIGS[1], f'  E-OS {ver} "{name}"  -', f'  E-OS 9.9.9 "{name}"  -'),
        ("eos-welcome", RECIPE, f"E-OS {ver} {name} ", f"E-OS 9.9.9 {name} "),
        ("a new place", RECIPE, "[build]", "# E-OS 9.9.9\n[build]"),
    ]
    bad = 0
    for label, path, old, new in cases:
        if old not in files[path] or not problems({**files, path: files[path].replace(old, new)})[0]:
            print(f"selftest: NOT caught: {label}")
            bad = 1
    try:
        problems({**files, MAKE: files[MAKE].replace("EOS_VERSION?=", "X?=")})
        print("selftest: NOT caught: EOS_VERSION missing")
        bad = 1
    except CannotRun:
        pass
    print(f"selftest: {'FAIL' if bad else f'{len(cases) + 1} mutations caught'}")
    return bad


def main():
    root = Path(__file__).resolve().parent.parent
    try:
        files = {p: (root / p).read_text(encoding="utf-8") for p in (*CONFIGS, RECIPE, MAKE, ROADMAP)}
        if "--selftest" in sys.argv[1:]:
            return selftest(files)
        out, ver, name = problems(files)
    except (CannotRun, OSError) as e:
        print(f"version: cannot: {e}")
        return 2
    for line in out:
        print(f"  {line}")
    print(f"version: {'the image disagrees with' if out else 'the image states'} E-OS {ver} ({name})")
    return 1 if out else 0


if __name__ == "__main__":
    sys.exit(main())

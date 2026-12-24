#!/usr/bin/env python3
"""Check gamepad files (Controllers/) and example profiles (Examples/profiles/).

Runs anywhere with Python 3, no Mac needed:  python3 Scripts/check-configs.py
Prints every problem with the file it is in; exits with 1 if there is any.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FAMILIES = {"xbox", "dualSense", "dualShock", "nintendoPro", "generic"}
# Keep in step with ControllerDefinition.knownButtons / knownElements.
BUTTONS = {
    "Button A", "Button B", "Button X", "Button Y",
    "Left Shoulder", "Right Shoulder", "Left Trigger", "Right Trigger",
    "Left Thumbstick Button", "Right Thumbstick Button",
    "Button Menu", "Button Options", "Button Home", "Button Share", "Touchpad Button",
    "Paddle 1", "Paddle 2", "Paddle 3", "Paddle 4",
}
SURFACES = {"Direction Pad", "Left Thumbstick", "Right Thumbstick", "Touchpad 1", "Touchpad 2"}
DIRECTIONS = {f"{s} {d}" for s in SURFACES for d in ("Up", "Down", "Left", "Right")}
REQUIRED = {"id": str, "name": str, "family": str, "tested": bool, "match": dict}
OPTIONAL = {"author": str, "notes": str, "labels": dict, "rename": dict}

problems = []


def problem(path, text):
    problems.append(f"{path.relative_to(ROOT)}: {text}")


def unique_keys(pairs):
    seen = {}
    for key, value in pairs:
        if key in seen:
            raise ValueError(f'"{key}" is there twice')
        seen[key] = value
    return seen


def load(path):
    try:
        data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_keys)
    except ValueError as error:
        problem(path, f"not valid JSON: {error}")
        return None
    if not isinstance(data, dict):
        problem(path, "must be a JSON object")
        return None
    return data


def check_gamepad(path, claimed):
    data = load(path)
    if data is None:
        return
    for key, kind in REQUIRED.items():
        if key not in data:
            problem(path, f'"{key}" is missing')
    for key, value in data.items():
        kind = REQUIRED.get(key) or OPTIONAL.get(key)
        if kind is None:
            problem(path, f'unknown field "{key}"')
        elif not isinstance(value, kind):
            problem(path, f'"{key}" must be a {kind.__name__}')
    if any(p.startswith(str(path.relative_to(ROOT))) for p in problems):
        return

    if data["id"] != path.stem:
        problem(path, f'"id" is "{data["id"]}" but the file is called "{path.stem}"')
    if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", data["id"]):
        problem(path, '"id" may have only lowercase letters, digits and single hyphens')
    if not data["name"].strip():
        problem(path, '"name" is empty')
    if data["family"] not in FAMILIES:
        problem(path, f'"family" must be one of {", ".join(sorted(FAMILIES))}')
    if data.get("author") == "your-github-login":
        problem(path, 'put your GitHub login in "author"')

    match = data["match"]
    for key in match.keys() - {"names", "categories"}:
        problem(path, f'unknown field "match.{key}"')
    found = False
    for key in ("names", "categories"):
        values = match.get(key, [])
        if not isinstance(values, list) or not all(isinstance(v, str) and v.strip() for v in values):
            problem(path, f'"match.{key}" must be a list of non-empty strings')
            continue
        for value in values:
            found = True
            other = claimed.setdefault((key, value.lower()), path)
            if other != path:
                problem(path, f'"match.{key}" has "{value}", which {other.name} already has')
    if not found:
        problem(path, '"match" needs at least one name or category')

    for element, label in data.get("labels", {}).items():
        if element not in BUTTONS:
            problem(path, f'unknown button "{element}" in "labels"')
        if not isinstance(label, str) or not 1 <= len(label.strip()) <= 12:
            problem(path, f'the label of "{element}" must be 1 to 12 characters')
    targets = {}
    for source, target in data.get("rename", {}).items():
        if target not in BUTTONS | SURFACES:
            problem(path, f'"rename" turns "{source}" into an unknown element "{target}"')
        elif target in targets:
            problem(path, f'"rename" turns both "{targets[target]}" and "{source}" into "{target}"')
        else:
            targets[target] = source


def inputs(profile):
    """Every element name a profile binds."""
    bindings = list(profile.get("bindings", []))
    for layer in profile.get("layers", []):
        bindings += layer.get("bindings", [])
        bindings.append({"input": layer.get("activator", {})})
    for binding in bindings:
        spec = binding.get("input", {})
        yield from spec.get("elements", [spec["element"]] if "element" in spec else [])


def has_shell(value):
    if isinstance(value, dict):
        return value.get("type") == "shell" or any(map(has_shell, value.values()))
    return isinstance(value, list) and any(map(has_shell, value))


def check_profile(path):
    data = load(path)
    if data is None:
        return
    for key in ("id", "name", "version", "appBundleIDs", "bindings", "layers", "sticks", "triggers"):
        if key not in data:
            problem(path, f'"{key}" is missing')
    # A profile people download must not be able to run programs on their computer.
    if has_shell(data):
        problem(path, 'the "shell" action is not accepted in shared profiles')
    for element in inputs(data):
        if element not in BUTTONS | DIRECTIONS:
            problem(path, f'unknown element "{element}"')


def main():
    gamepads = sorted((ROOT / "Controllers").glob("*.json"))
    profiles = sorted((ROOT / "Examples" / "profiles").glob("*.json"))
    claimed = {}
    for path in gamepads:
        check_gamepad(path, claimed)
    for path in profiles:
        check_profile(path)
    for text in problems:
        print(f"✗ {text}")
    print(f"{len(gamepads)} gamepads, {len(profiles)} profiles, {len(problems)} problems")
    return 1 if problems or not gamepads else 0


if __name__ == "__main__":
    sys.exit(main())

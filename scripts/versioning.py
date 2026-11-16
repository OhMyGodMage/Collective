"""Strict Semantic Versioning 2.0.0 validation and ordering for Collective releases."""
from __future__ import annotations
import re

_SEMVER = re.compile(
    r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)"
    r"(?:-((?:0|[1-9][0-9]*|[0-9A-Za-z-]*[A-Za-z-][0-9A-Za-z-]*)"
    r"(?:\.(?:0|[1-9][0-9]*|[0-9A-Za-z-]*[A-Za-z-][0-9A-Za-z-]*))*))?"
    r"(?:\+([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$"
)

def parse_version(value: str) -> tuple[int, int, int, tuple[int | str, ...] | None]:
    """Parse SemVer; raise ValueError for malformed versions."""
    if not isinstance(value, str):
        raise ValueError("version must be a string")
    match = _SEMVER.fullmatch(value)
    if not match:
        raise ValueError(f"invalid Semantic Version: {value!r}")
    major, minor, patch = (int(match.group(i)) for i in (1, 2, 3))
    prerelease = match.group(4)
    identifiers = None if prerelease is None else tuple(int(x) if x.isdigit() else x for x in prerelease.split("."))
    return major, minor, patch, identifiers

def is_valid_version(value: str) -> bool:
    try:
        parse_version(value)
        return True
    except ValueError:
        return False

def compare_versions(left: str, right: str) -> int:
    """Return -1, 0, or 1 by SemVer precedence; build metadata is ignored."""
    a, b = parse_version(left), parse_version(right)
    if a[:3] != b[:3]:
        return (a[:3] > b[:3]) - (a[:3] < b[:3])
    x, y = a[3], b[3]
    if x is None or y is None:
        return 0 if x is None and y is None else (1 if x is None else -1)
    for p, q in zip(x, y):
        if p == q: continue
        if isinstance(p, int) and isinstance(q, str): return -1
        if isinstance(p, str) and isinstance(q, int): return 1
        return (p > q) - (p < q)
    return (len(x) > len(y)) - (len(x) < len(y))

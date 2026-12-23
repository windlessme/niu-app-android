#!/usr/bin/env python3
"""Fail when lib/ imports cross a layer boundary.

Layers, lowest first; a layer may import only itself and those below it:

    shared   design tokens and widgets
    core     session, storage, network, platform bridges, demo data
    features one folder per feature
    app      startup, routing, the main-tab shell

Features may import one another, but never in a cycle, and core and shared
stay feature-free so they can be reused and tested without any screen.
"""
import re
import sys
from pathlib import Path

LIB = Path(__file__).resolve().parent.parent / "lib"
RANK = {"shared": 0, "core": 1, "features": 2, "app": 3}
IMPORT = re.compile(r"^(?:import|export)\s+'([^']+)'", re.M)


def layer(path: Path) -> str | None:
    parts = path.relative_to(LIB).parts
    return parts[0] if len(parts) > 1 and parts[0] in RANK else None


def cycles(graph):
    """Each strongly connected group of features, as a list (Tarjan)."""
    index, low, stack, on_stack, found = {}, {}, [], set(), []

    def visit(node):
        index[node] = low[node] = len(index)
        stack.append(node)
        on_stack.add(node)
        for other in sorted(graph.get(node, ())):
            if other not in index:
                visit(other)
                low[node] = min(low[node], low[other])
            elif other in on_stack:
                low[node] = min(low[node], index[other])
        if low[node] == index[node]:
            group = []
            while True:
                member = stack.pop()
                on_stack.discard(member)
                group.append(member)
                if member == node:
                    break
            if len(group) > 1:
                found.append(sorted(group))

    for node in sorted(graph):
        if node not in index:
            visit(node)
    return found


def main() -> int:
    errors = []
    for source in sorted(LIB.rglob("*.dart")):
        own = layer(source)
        if own is None:
            continue
        for spec in IMPORT.findall(source.read_text(encoding="utf-8")):
            if spec.startswith("package:niu_mobile/"):
                target = LIB / spec[len("package:niu_mobile/"):]
            elif spec.startswith(("package:", "dart:")):
                continue
            else:
                target = (source.parent / spec).resolve()
            other = layer(target)
            if other is not None and RANK[other] > RANK[own]:
                errors.append(f"{source.relative_to(LIB.parent)}: {own} must not import {other} ({spec})")
    # Features may depend on one another only one way round.
    graph = {}
    for source in sorted(LIB.rglob("*.dart")):
        parts = source.relative_to(LIB).parts
        if parts[0] != "features" or len(parts) < 3:
            continue
        for spec in IMPORT.findall(source.read_text(encoding="utf-8")):
            if spec.startswith(("package:", "dart:")):
                continue
            target = (source.parent / spec).resolve().relative_to(LIB.resolve()).parts
            if target[0] == "features" and target[1] != parts[1]:
                graph.setdefault(parts[1], set()).add(target[1])
    for cycle in cycles(graph):
        errors.append("feature cycle: " + " -> ".join(cycle + [cycle[0]]))

    # One HTTP client factory, so timeouts and defaults stay in one place.
    factory = LIB / "core/network/http_client.dart"
    for source in sorted(LIB.rglob("*.dart")):
        if source == factory or source.name.endswith("_demo.dart"):
            continue
        for number, line in enumerate(source.read_text(encoding="utf-8").splitlines(), 1):
            if re.search(r"(?<![\w.])Dio\(", line):
                errors.append(f"{source.relative_to(LIB.parent)}:{number}: build HTTP clients with niuHttp() (core/network/http_client.dart)")
    # Taipei time goes through core/time/taipei.dart.
    for source in sorted(LIB.rglob("*.dart")):
        rel = source.relative_to(LIB).as_posix()
        if rel.startswith(("core/time/", "shared/")):
            continue
        for number, line in enumerate(source.read_text(encoding="utf-8").splitlines(), 1):
            if "Duration(hours: 8)" in line:
                errors.append(f"{source.relative_to(LIB.parent)}:{number}: use taipeiWallClock/taipeiInstant (core/time/taipei.dart)")
    for error in errors:
        print(error, file=sys.stderr)
    if errors:
        print(f"{len(errors)} architecture violation(s); see tool/check_architecture.py", file=sys.stderr)
        return 1
    print("architecture: layers ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())

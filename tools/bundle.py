#!/usr/bin/env python3
"""Packs src/ into one Luau file so the integration harness can rebuild the Rojo tree without file I/O.

Usage: bundle.py <repo-root> <out-file>
Each entry is { path = "ReplicatedStorage/Shared/BigNum", kind = "ModuleScript"|"Script"|"LocalScript"|"RemoteEvent"|"Folder", source = "..." }.
The mapping mirrors default.project.json.
"""
import os
import sys

root, out = sys.argv[1], sys.argv[2]

MAPPINGS = [
    ("src/shared", "ReplicatedStorage/Shared"),
    ("src/remotes", "ReplicatedStorage/Remotes"),
    ("src/server", "ServerScriptService/Server"),
    ("src/client", "StarterPlayer/StarterPlayerScripts/Client"),
]

entries = []
for folder, target in MAPPINGS:
    base = os.path.join(root, folder)
    for dirpath, dirnames, filenames in os.walk(base):
        dirnames.sort()
        rel = os.path.relpath(dirpath, base)
        prefix = target if rel == "." else target + "/" + rel.replace(os.sep, "/")
        entries.append({"path": prefix, "kind": "Folder", "source": ""})
        for name in sorted(filenames):
            full = os.path.join(dirpath, name)
            if name.endswith(".model.json"):
                entries.append({"path": prefix + "/" + name[: -len(".model.json")], "kind": "RemoteEvent", "source": ""})
            elif name.endswith(".server.luau"):
                entries.append({"path": prefix + "/" + name[: -len(".server.luau")], "kind": "Script", "source": open(full).read()})
            elif name.endswith(".client.luau"):
                entries.append({"path": prefix + "/" + name[: -len(".client.luau")], "kind": "LocalScript", "source": open(full).read()})
            elif name.endswith(".luau"):
                entries.append({"path": prefix + "/" + name[: -len(".luau")], "kind": "ModuleScript", "source": open(full).read()})

with open(out, "w") as f:
    f.write("return {\n")
    for e in entries:
        src = e["source"]
        level = 2
        while ("]" + "=" * level + "]") in src:
            level += 1
        eq = "=" * level
        f.write('\t{ path = %s, kind = %s, source = [%s[\n%s\n]%s] },\n' % (repr(e["path"]).replace("'", '"'), repr(e["kind"]).replace("'", '"'), eq, src, eq))
    f.write("}\n")

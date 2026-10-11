"""Uploads an FBX (as a Model), a PNG (as a Decal) or an .rbxmx KeyframeSequence (as an Animation, from
tools/anim/rbxanim_to_rbxmx.py) to Roblox through Open Cloud and prints the new asset id.
Reads ROBLOX_API_KEY from the environment (or the Windows user environment) and never prints or logs it.
Usage: py tools/art/upload.py <file.fbx|file.png|file.rbxmx> <displayName> <userId>"""
import json
import os
import sys
import time
import urllib.error
import urllib.request
import uuid


# File extension -> (Open Cloud asset type, content type, description).
KINDS = {
    ".png": ("Decal", "image/png", "Lastlight art kit"),
    ".fbx": ("Model", "model/fbx", "Lastlight art kit"),
    ".rbxmx": ("Animation", "model/x-rbxm", "Lastlight character animation"),
}


def api_key():
    key = os.environ.get("ROBLOX_API_KEY")
    if not key and os.name == "nt":
        import winreg

        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as k:
                key = winreg.QueryValueEx(k, "ROBLOX_API_KEY")[0]
        except OSError:
            key = None
    key = (key or "").strip()
    if not key:
        sys.exit("ROBLOX_API_KEY not detected")
    return key


def main():
    try:
        run(api_key())
    except SystemExit:
        raise
    except Exception as e:  # never print exception text: it can carry request headers (the key)
        sys.exit(f"upload failed: {type(e).__name__}")


def run(key):
    path, name, user = sys.argv[1], sys.argv[2], sys.argv[3]
    lower = path.lower()
    kind, content_type, description = KINDS[".png" if lower.endswith(".png") else ".rbxmx" if lower.endswith(".rbxmx") else ".fbx"]
    request = {
        "assetType": kind,
        "displayName": name,
        "description": description,
        "creationContext": {"creator": {"userId": user}},
    }
    boundary = uuid.uuid4().hex
    with open(path, "rb") as f:
        content = f.read()
    body = (
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n{json.dumps(request)}\r\n"
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"{os.path.basename(path)}\"\r\n"
        f"Content-Type: {content_type}\r\n\r\n"
    ).encode() + content + f"\r\n--{boundary}--\r\n".encode()
    req = urllib.request.Request(
        "https://apis.roblox.com/assets/v1/assets",
        data=body,
        method="POST",
        headers={"x-api-key": key, "Content-Type": f"multipart/form-data; boundary={boundary}"},
    )
    try:
        op = json.loads(urllib.request.urlopen(req).read())
    except urllib.error.HTTPError as e:
        sys.exit(f"upload failed: HTTP {e.code}")
    op_id = op.get("operationId") or op.get("path", "").split("/")[-1]
    for _ in range(60):
        time.sleep(2)
        poll = urllib.request.Request(f"https://apis.roblox.com/assets/v1/operations/{op_id}", headers={"x-api-key": key})
        state = json.loads(urllib.request.urlopen(poll).read())
        if state.get("done"):
            print("ASSET", name, (state.get("response") or {}).get("assetId"), json.dumps(state.get("error") or {}))
            return
    print("STILL_PROCESSING", name, op_id)


if __name__ == "__main__":
    main()

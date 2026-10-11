"""Converts a Blender .rbxanim export (assets/anims/export, from the animate-roblox-characters pipeline) into a Roblox
KeyframeSequence saved as .rbxmx, ready for tools/art/upload.py to publish as an Animation asset.

An .rbxanim is zlib-compressed JSON: {"t": length, "kfs": [{"t": time, "kf": {part: [cframe12, easing style,
easing direction]}}]}. Each part's CFrame is its Motor6D Transform for that keyframe; the KeyframeSequence nests the
Poses in the R15 joint tree under HumanoidRootPart. Pure file conversion: no network, no Roblox key.

The Blender rig's legs are longer than a Roblox R15 avatar's (hip to sole 2.19 studs against 2.0, measured in Studio:
thigh 0.82, shin 0.93, ankle to sole 0.25), so the same hip drop would push the avatar's shorter legs into the floor
in every crouch. The root (LowerTorso) translation is therefore scaled by LEG_SCALE, which keeps planted feet on the
floor in game.
Usage: py tools/anim/rbxanim_to_rbxmx.py <in.rbxanim> <out.rbxmx> <Name> [--loop] [--priority Movement|Action|Idle|Core]
"""
import json
import sys
import zlib
from xml.sax.saxutils import escape

# R15 joint tree: each part's Pose sits under its parent part's Pose.
PARENT = {
    "LowerTorso": "HumanoidRootPart",
    "UpperTorso": "LowerTorso",
    "Head": "UpperTorso",
    "LeftUpperArm": "UpperTorso", "LeftLowerArm": "LeftUpperArm", "LeftHand": "LeftLowerArm",
    "RightUpperArm": "UpperTorso", "RightLowerArm": "RightUpperArm", "RightHand": "RightLowerArm",
    "LeftUpperLeg": "LowerTorso", "LeftLowerLeg": "LeftUpperLeg", "LeftFoot": "LeftLowerLeg",
    "RightUpperLeg": "LowerTorso", "RightLowerLeg": "RightUpperLeg", "RightFoot": "RightLowerLeg",
}
PRIORITY = {"Idle": 0, "Movement": 1, "Action": 2, "Core": 1000}
EASING_STYLE = {"Linear": 0, "Constant": 1, "Elastic": 2, "Cubic": 3, "Bounce": 4, "CubicV2": 5}
EASING_DIRECTION = {"In": 0, "Out": 1, "InOut": 2}
CFRAME_FIELDS = ("X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22")
IDENTITY = [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]
LEG_SCALE = 2.0 / 2.19  # Roblox R15 hip height / the Blender rig's hip height above the sole


class Writer:
    def __init__(self):
        self.lines = []
        self.next_ref = 0

    def ref(self):
        self.next_ref += 1
        return f"RBX{self.next_ref}"

    def open(self, cls, props):
        self.lines.append(f'<Item class="{cls}" referent="{self.ref()}"><Properties>{"".join(props)}</Properties>')

    def close(self):
        self.lines.append("</Item>")


def string(name, value):
    return f'<string name="{name}">{escape(value)}</string>'


def cframe(name, values):
    inner = "".join(f"<{field}>{float(v):.7g}</{field}>" for field, v in zip(CFRAME_FIELDS, values))
    return f'<CoordinateFrame name="{name}">{inner}</CoordinateFrame>'


def pose(writer, part, frame):
    values, style, direction = frame.get(part) or (IDENTITY, "Linear", "In")
    if part == "LowerTorso":
        values = [v * LEG_SCALE for v in values[:3]] + list(values[3:])
    writer.open("Pose", [
        string("Name", part),
        cframe("CFrame", values),
        f'<token name="EasingStyle">{EASING_STYLE.get(style, 0)}</token>',
        f'<token name="EasingDirection">{EASING_DIRECTION.get(direction, 0)}</token>',
        f'<float name="Weight">{0 if part == "HumanoidRootPart" else 1}</float>',
    ])
    for child in (c for c, p in PARENT.items() if p == part):
        pose(writer, child, frame)
    writer.close()


def convert(data, name, loop, priority):
    writer = Writer()
    writer.lines.append(
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
    )
    writer.open("KeyframeSequence", [
        string("Name", name),
        f'<bool name="Loop">{"true" if loop else "false"}</bool>',
        f'<token name="Priority">{PRIORITY[priority]}</token>',
    ])
    for key in data["kfs"]:
        writer.open("Keyframe", [string("Name", "Keyframe"), f'<float name="Time">{float(key["t"]):.7g}</float>'])
        pose(writer, "HumanoidRootPart", key["kf"])
        writer.close()
    writer.close()
    writer.lines.append("</roblox>")
    return "\n".join(writer.lines)


def main():
    args = sys.argv[1:]
    if len(args) < 3:
        sys.exit(__doc__)
    source, target, name = args[:3]
    loop = "--loop" in args
    priority = args[args.index("--priority") + 1] if "--priority" in args else "Movement"
    with open(source, "rb") as f:
        data = json.loads(zlib.decompress(f.read()))
    with open(target, "w", encoding="utf-8") as f:
        f.write(convert(data, name, loop, priority))
    print(f"{name}: {len(data['kfs'])} keyframes, {data['t']:.2f} s, loop={loop}, priority={priority} -> {target}")


if __name__ == "__main__":
    main()

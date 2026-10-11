"""Writes a Luau snippet that builds clips as KeyframeSequences inside Studio and plays them on a dummy row, frozen at
chosen times, for screenshots (preview before uploading). Usage: python3 preview.py Clip[,Clip] time[,time] > out.lua
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from animlib import EASING, JOINT_PART, PARENT, PRIORITY  # noqa: E402
from clips import CLIPS  # noqa: E402

names = sys.argv[1].split(",")
times = [float(t) for t in sys.argv[2].split(",")]
origin = sys.argv[3] if len(sys.argv) > 3 else "Vector3.new(0, 226, -40)"

out = ["local clips = {"]
for name in names:
    fn, loop, priority = CLIPS[name]
    out.append("{ name = %r, loop = %s, keys = {" % (name, "true" if loop else "false"))
    for t, pose, easing in fn():
        joints = ", ".join(
            "%s = {%s}" % (j, ", ".join("%g" % round(x, 3) for x in (list(v) + [0] * (6 - len(v))))) for j, v in pose.items()
        )
        out.append("{ %.4f, { %s }, %d, %d }," % (t, joints, EASING[easing][0], EASING[easing][1]))
    out.append("} },")
out.append("}")
out.append("local times = {%s}" % ", ".join(str(t) for t in times))
out.append("local PARENT = {%s}" % ", ".join('%s = "%s"' % (k, v) for k, v in PARENT.items()))
out.append("local JOINT_OF = {%s}" % ", ".join('%s = "%s"' % (v, k) for k, v in JOINT_PART.items()))
out.append("local ORIGIN = " + origin)
out.append(
    r"""
local KSP = game:GetService("KeyframeSequenceProvider")
local Players = game:GetService("Players")
local folder = workspace:FindFirstChild("AnimPreview") or Instance.new("Folder")
folder.Name = "AnimPreview"
folder.Parent = workspace
folder:ClearAllChildren()
local function build(c)
	local seq = Instance.new("KeyframeSequence")
	seq.Name = c.name
	seq.Loop = c.loop
	for _, k in c.keys do
		local kf = Instance.new("Keyframe")
		kf.Time = k[1]
		local poses = {}
		local function pose(part)
			if poses[part] then return poses[part] end
			local p = Instance.new("Pose")
			p.Name = part
			local v = k[2][JOINT_OF[part] or ""] or {0, 0, 0, 0, 0, 0}
			p.CFrame = CFrame.new(v[4], v[5], v[6]) * CFrame.Angles(math.rad(v[1]), math.rad(v[2]), math.rad(v[3]))
			p.EasingStyle = Enum.PoseEasingStyle:FromValue(k[3])
			p.EasingDirection = Enum.PoseEasingDirection:FromValue(k[4])
			p.Weight = if part == "HumanoidRootPart" then 0 else 1
			poses[part] = p
			local parent = PARENT[part]
			p.Parent = if parent then pose(parent) else kf
			return p
		end
		pose("HumanoidRootPart")
		for part in PARENT do pose(part) end
		kf.Parent = seq
	end
	return KSP:RegisterKeyframeSequence(seq)
end
local row = 0
for _, c in clips do
	local id = build(c)
	for col, t in times do
		local rig = Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
		rig.Name = c.name .. "_" .. t
		rig:PivotTo(CFrame.new(ORIGIN + Vector3.new((col - 1) * 6, -row * 8, 0)) * CFrame.Angles(0, math.rad(90), 0))
		rig.HumanoidRootPart.Anchored = true
		rig.Parent = folder
		local anim = Instance.new("Animation")
		anim.AnimationId = id
		local track = rig.Humanoid.Animator:LoadAnimation(anim)
		track:Play(0)
		track:AdjustSpeed(0)
		track.TimePosition = t
	end
	row += 1
end
return { Count = #clips }
"""
)
print("\n".join(out))

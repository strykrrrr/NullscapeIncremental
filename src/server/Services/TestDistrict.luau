-- TestDistrict: a grey-box parkour course for tuning the moves (docs/REWORK.md milestone P1), Studio only. It builds once,
-- high above the lobby, and the DebugCommand "TestDistrict" puts the player at its start. Layout, in order along +X:
-- a runway with low walls to vault, a gap flanked by a long wall to wall-run across, a ledge to mantle, a tall wall,
-- and a long drop onto a landing pad to practise the roll. Nothing here is part of the game: P2's district generator
-- replaces it. Called by DebugService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local VisualStyle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VisualStyle"))

local TestDistrict = {}

local ORIGIN = Vector3.new(0, 220, 0) -- above the lobby centre, clear of every plot
local Palette = VisualStyle.Palette

-- { name, size, centre offset from ORIGIN, colour key }
local BLOCKS = {
	{ "Start", Vector3.new(24, 2, 24), Vector3.new(0, -1, 0), "StoneBase" },
	{ "Runway", Vector3.new(90, 2, 16), Vector3.new(57, -1, 0), "Walkway" },
	{ "Vault1", Vector3.new(1.5, 3, 16), Vector3.new(30, 1.5, 0), "StoneLight" },
	{ "Vault2", Vector3.new(1.5, 2.5, 16), Vector3.new(52, 1.25, 0), "StoneLight" },
	{ "Vault3", Vector3.new(3, 3.5, 16), Vector3.new(74, 1.75, 0), "StoneLight" },
	{ "RunWall", Vector3.new(44, 18, 2), Vector3.new(122, 5, 9), "StoneShadow" }, -- beside the 36 stud gap
	{ "FarSide", Vector3.new(40, 2, 16), Vector3.new(158, -1, 0), "Walkway" },
	{ "Ledge", Vector3.new(14, 5, 16), Vector3.new(185, 2.5, 0), "StoneBase" }, -- mantle from the floor
	{ "HighLedge", Vector3.new(14, 11, 16), Vector3.new(199, 3.5, 0), "StoneShadow" }, -- mantle from the ledge
	{ "TopDeck", Vector3.new(24, 2, 16), Vector3.new(218, 8, 0), "Walkway" },
	{ "DropPad", Vector3.new(40, 2, 40), Vector3.new(250, -61, 0), "StoneBase" }, -- a 69 stud drop: skydive, then roll
	{ "PadWall", Vector3.new(40, 16, 2), Vector3.new(250, -52, -21), "StoneShadow" },
}

local built: Model? = nil

local function build(): Model
	local model = Instance.new("Model")
	model.Name = "TestDistrict"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	for _, block in BLOCKS do
		local part = Instance.new("Part")
		part.Name = block[1]
		part.Size = block[2]
		part.Position = ORIGIN + block[3]
		part.Anchored = true
		part.Color = Palette[block[4]]
		part.Material = VisualStyle.Materials.Stone
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Parent = model
	end
	model.Parent = Workspace
	return model
end

-- Puts the player at the start of the course (built on first use).
function TestDistrict.Send(player: Player)
	built = built or build()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CFrame = CFrame.lookAt(ORIGIN + Vector3.new(0, 3, 0), ORIGIN + Vector3.new(10, 3, 0))
	end
end

return TestDistrict

-- ScreenshotRig: Studio-only scene setup for visual verification (the roblox-visual-verify skill). In EDIT mode it builds
-- plots from fixed seeds with the real TileGen and PlotBuilder, lights them like the game (EnvironmentService), places a
-- stand-in character, gifts and the beacon (raised, its beam off), and returns the named camera presets (plot_topdown,
-- plot_34, player_height, hub_close, gift_close, and spire_view on plots with a spire) so
-- every before/after capture uses the same scene and cameras. It reports the Studio viewport size with every setup and
-- check, and warns when it differs from the baseline's (a wider window shows a plot smaller, so the comparison would be
-- unfair). Teardown removes everything and restores Lighting.
-- Not required by any game code: it is driven from the Studio MCP (execute_luau). Refuses to run outside Studio.
-- Every call to it gets a fresh copy of the module, so all state lives in the DataModel (RIG_FOLDER, BACKUP_FOLDER).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local TileGen = require(Shared.TileGen)
local VisualStyle = require(Shared.VisualStyle)
local EnvironmentService = require(script.Parent.EnvironmentService)
local PlotBuilder = require(script.Parent.PlotBuilder)
local PropBuilder = require(script.Parent.PropBuilder)

local ScreenshotRig = {}

local RIG_FOLDER = "_ScreenshotRig"
local BACKUP_FOLDER = "_ScreenshotRigLighting"
local PLOT_Y = 50 -- same height as live plots (PlotService.slotOrigin)
local PLOT_SPACING = 1400 -- far enough that plots never show up in each other's shots
local LIGHTING_PROPS = {
	"Ambient",
	"OutdoorAmbient",
	"Brightness",
	"EnvironmentDiffuseScale",
	"EnvironmentSpecularScale",
	"ClockTime",
	"FogStart",
	"FogEnd",
	"FogColor",
	"GlobalShadows",
}
local EYE = 5 -- eye height above the surface (a default character is ~5 studs)
local FOLLOW_BACK, FOLLOW_UP = 14, 4 -- player_height: the camera sits behind and above the character, like gameplay
local SIDE_STEP = 5 -- the character stands this far to the side of the hub's centre line, so the camera clears the beacon
local HUB_CLOSE, HUB_CLOSE_UP, HUB_CLOSE_AIM = 16, 9, 6 -- hub_close frames the hub top and the whole raised beacon
local GIFT_CLOSE = 8 -- gift_close: this far from the normal gift nearest the hub, a little above it
local SPIRE_VIEW_BACK, SPIRE_VIEW_UP = 70, 18 -- spire_view: this far from the spire's core, toward the hub, and above its middle
local GIFTS_PER_TILE = 2
local GOLDEN_EVERY = 7 -- every Nth gift placed is golden

export type Camera = { Position: { number }, LookAt: { number } }
export type PlotSpec = { Seed: number, Width: number, Depth: number, Tiers: number? }

local function assertStudio()
	assert(RunService:IsStudio(), "ScreenshotRig is Studio-only")
end

local function backupLighting()
	if ServerStorage:FindFirstChild(BACKUP_FOLDER) then
		return -- already rigged: keep the original backup
	end
	local backup = Instance.new("Folder")
	backup.Name = BACKUP_FOLDER
	for _, name in LIGHTING_PROPS do
		backup:SetAttribute(name, (Lighting :: any)[name])
	end
	for _, child in Lighting:GetChildren() do
		child.Parent = backup
	end
	backup.Parent = ServerStorage
end

local function restoreLighting()
	local backup = ServerStorage:FindFirstChild(BACKUP_FOLDER)
	if not backup then
		return
	end
	Lighting:ClearAllChildren()
	for _, name in LIGHTING_PROPS do
		local value = backup:GetAttribute(name)
		if value ~= nil then -- a backup made by an older rig may lack a property added since
			(Lighting :: any)[name] = value
		end
	end
	for _, child in backup:GetChildren() do
		child.Parent = Lighting
	end
	backup:Destroy()
end

local function vec(v: Vector3): { number }
	return { v.X, v.Y, v.Z }
end

local function camera(position: Vector3, lookAt: Vector3): Camera
	return { Position = vec(position), LookAt = vec(lookAt) }
end

-- What the client adds to every character (EnvironmentController): the cool player light and the teal rim.
local function dressLikeThePlayer(model: Model, root: BasePart)
	local light = Instance.new("PointLight")
	light.Color = VisualStyle.Palette.Ice
	light.Range = Config.Environment.PlayerLightRange
	light.Brightness = Config.Environment.PlayerLightBrightness
	light.Shadows = false
	light.Parent = root
	local rim = Instance.new("Highlight")
	rim.FillTransparency = 1
	rim.OutlineColor = VisualStyle.Palette.FrostTeal
	rim.OutlineTransparency = Config.Environment.PlayerRimTransparency
	rim.DepthMode = Enum.HighlightDepthMode.Occluded
	rim.Parent = model
end

-- A 5-stud block figure in avatar proportions (head, torso, arms, legs) in neutral colours: a scale reference that stands
-- in for a player (a real outfit varies). Built from plain parts so Studio draws no rig or skeleton gizmos over it.
local FIGURE = {
	-- name, size, centre offset from the feet (studs), body (true) or clothes colour
	{ "Head", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 4.4, 0), true },
	{ "Torso", Vector3.new(2, 1.8, 1), Vector3.new(0, 2.9, 0), false },
	{ "LeftArm", Vector3.new(0.9, 1.8, 0.9), Vector3.new(-1.45, 2.9, 0), true },
	{ "RightArm", Vector3.new(0.9, 1.8, 0.9), Vector3.new(1.45, 2.9, 0), true },
	{ "LeftLeg", Vector3.new(0.95, 2, 0.95), Vector3.new(-0.5, 1, 0), false },
	{ "RightLeg", Vector3.new(0.95, 2, 0.95), Vector3.new(0.5, 1, 0), false },
}

local function placeCharacter(parent: Instance, feet: Vector3, facing: Vector3)
	local model = Instance.new("Model")
	model.Name = "Character"
	local base = CFrame.lookAt(feet, feet + facing)
	local torso
	for _, spec in FIGURE do
		local name, size, offset, isBody = spec[1], spec[2], spec[3], spec[4]
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Size = size
		part.CFrame = base * CFrame.new(offset)
		part.Color = if isBody then VisualStyle.Palette.Subtext else VisualStyle.Palette.StoneLight
		part.Material = VisualStyle.Materials.Painted
		part.Parent = model
		torso = if name == "Torso" then part else torso
	end
	model.Parent = parent
	dressLikeThePlayer(model, torso)
end

local function placeGifts(model: Model, parts: { [string]: Part }, seed: number): { Part }
	local gifts = {}
	local rng = Random.new(seed)
	local keys = {}
	for key in parts do
		table.insert(keys, key)
	end
	table.sort(keys)
	local n = 0
	for _, key in keys do
		local tile = parts[key]
		if tile:GetAttribute("GiftSpot") then
			for _ = 1, GIFTS_PER_TILE do
				n += 1
				local golden = n % GOLDEN_EVERY == 0
				local spot = PlotBuilder.GiftSpot(tile, rng:NextNumber() - 0.5, rng:NextNumber() - 0.5)
				local gift = PropBuilder.Gift(if golden then "Golden" else "Normal", spot, true, golden)
				gift:SetAttribute("Golden", golden)
				gift.Parent = model
				table.insert(gifts, gift)
			end
		end
	end
	return gifts
end

-- gift_close: the normal gift nearest the hub, seen from the hub's side and a little above.
local function giftClose(gifts: { Part }, hubTop: Vector3): Camera?
	local best, bestDistance = nil, math.huge
	for _, gift in gifts do
		local d = (gift.Position - hubTop).Magnitude
		if not gift:GetAttribute("Golden") and d < bestDistance then
			best, bestDistance = gift, d
		end
	end
	if not best then
		return nil
	end
	local toHub = Vector3.new(hubTop.X - best.Position.X, 0, hubTop.Z - best.Position.Z)
	toHub = if toHub.Magnitude > 1 then toHub.Unit else Vector3.new(1, 0, 0)
	return camera(best.Position + toHub * GIFT_CLOSE + Vector3.new(0, GIFT_CLOSE * 0.4, 0), best.Position)
end

-- Camera presets for one built plot, plus where the character stands and which way it faces (at the hub's edge, toward
-- the farthest piece). `origin` is the hub's centre column, as in PlotBuilder.Build.
local function presetsFor(plot, origin: Vector3): ({ [string]: Camera }, Vector3, Vector3)
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	local far, farDistance = plot.Hub, -1
	for _, p in plot.Pieces do
		minX, maxX = math.min(minX, p.X - p.SizeX / 2), math.max(maxX, p.X + p.SizeX / 2)
		minZ, maxZ = math.min(minZ, p.Z - p.SizeZ / 2), math.max(maxZ, p.Z + p.SizeZ / 2)
		local d = p.X * p.X + p.Z * p.Z
		if d > farDistance then
			far, farDistance = p, d
		end
	end
	local hubTop = origin + Vector3.new(0, plot.Hub.TopA, 0)
	local centre = origin + Vector3.new((minX + maxX) / 2, plot.Hub.TopA, (minZ + maxZ) / 2)
	local span = math.max(maxX - minX, maxZ - minZ)
	-- plot_34 looks across the hub toward the plot's centre of mass; a centred hub falls back to a fixed diagonal.
	local away = Vector3.new(hubTop.X - centre.X, 0, hubTop.Z - centre.Z)
	away = if away.Magnitude > 5 then away.Unit else Vector3.new(1, 0, 1).Unit
	local farPoint = origin + Vector3.new(far.X, far.TopA, far.Z)
	local facing = Vector3.new(farPoint.X - hubTop.X, 0, farPoint.Z - hubTop.Z).Unit
	local side = facing:Cross(Vector3.yAxis)
	local feet = hubTop + facing * (plot.Hub.SizeX / 2 - 3) + side * SIDE_STEP
	local distance = span * 0.9 + 40
	local cameras = {
		plot_topdown = camera(centre + Vector3.new(0, span * 1.4 + 60, 0.5), centre),
		plot_34 = camera(hubTop + away * distance + Vector3.new(0, distance, 0), centre),
		-- Looks level (eye height) toward the farthest piece, so a tall spire does not tip the camera up off the character.
		player_height = camera(
			feet - facing * FOLLOW_BACK + Vector3.new(0, EYE + FOLLOW_UP, 0),
			Vector3.new(farPoint.X, hubTop.Y + EYE, farPoint.Z)
		),
		hub_close = camera(hubTop + away * HUB_CLOSE + Vector3.new(0, HUB_CLOSE_UP, 0), hubTop + Vector3.new(0, HUB_CLOSE_AIM, 0)),
	}
	-- spire_view: the first spire seen from the hub's side, framed on the middle of its climb.
	local spire = plot.Spires and plot.Spires[1]
	if spire then
		local baseTop = spire.Top
		for _, p in plot.Pieces do
			if p.Key == spire.Base then
				baseTop = p.TopA
			end
		end
		local core = origin + Vector3.new(spire.X, (baseTop + spire.Top) / 2, spire.Z)
		local toHub = Vector3.new(hubTop.X - core.X, 0, hubTop.Z - core.Z)
		toHub = if toHub.Magnitude > 1 then toHub.Unit else Vector3.new(1, 0, 0)
		cameras.spire_view = camera(core + toHub * SPIRE_VIEW_BACK + Vector3.new(0, SPIRE_VIEW_UP, 0), core)
	end
	return cameras, feet, facing
end

-- The Studio viewport size in pixels { width, height }: the size every screen capture comes out at.
function ScreenshotRig.Viewport(): { number }
	assertStudio()
	local size = (Workspace.CurrentCamera :: Camera).ViewportSize
	return { math.round(size.X), math.round(size.Y) }
end

-- The current viewport and, when it differs from `baseline` (the size recorded with the "before" shots), a warning.
-- Call it right before capturing, since the window can change after Setup.
function ScreenshotRig.CheckViewport(baseline: { number }?): ({ number }, string?)
	local now = ScreenshotRig.Viewport()
	if baseline and (baseline[1] ~= now[1] or baseline[2] ~= now[2]) then
		return now,
			string.format(
				"viewport is %dx%d but the baseline was %dx%d: resize the Studio window before capturing",
				now[1],
				now[2],
				baseline[1],
				baseline[2]
			)
	end
	return now, nil
end

-- Builds one plot per spec (deterministic), lights the scene like the game and returns
-- { Plots = { [name] = { Pieces, Parts, Islands, Cameras = { preset = Camera } } }, Viewport = { w, h }, Warning }.
-- Pass the baseline's viewport to get a Warning when this setup's viewport differs from it.
function ScreenshotRig.Setup(specs: { PlotSpec }, baseline: { number }?): { [string]: any }
	assertStudio()
	ScreenshotRig.Teardown()
	backupLighting()
	EnvironmentService.ApplyLighting()
	local folder = Instance.new("Folder")
	folder.Name = RIG_FOLDER
	folder.Parent = Workspace
	EnvironmentService.BuildCloudSea(folder)
	EnvironmentService.ScatterDebris(folder)

	local out = {}
	for index, spec in specs do
		local name = string.format("s%d_w%d_d%d", spec.Seed, spec.Width, spec.Depth)
		local plot = TileGen.Generate(spec.Seed, spec.Width, spec.Depth, 0, spec.Tiers or 1, false)
		local origin = Vector3.new((index - 1) * PLOT_SPACING, PLOT_Y, 0)
		local model = Instance.new("Model")
		model.Name = name
		model.Parent = folder
		local parts = PlotBuilder.Build(plot, model, CFrame.new(origin))
		local gifts = placeGifts(model, parts, spec.Seed)
		local cameras, feet, facing = presetsFor(plot, origin)
		local hubTop = origin + Vector3.new(plot.Hub.X, plot.Hub.TopA, plot.Hub.Z)
		cameras.gift_close = giftClose(gifts, hubTop)
		PropBuilder.Beacon(model, hubTop, nil, false)
		placeCharacter(model, feet, facing)
		local islands, count = {}, 0
		for _, p in plot.Pieces do
			if not islands[p.Island] then
				islands[p.Island], count = true, count + 1
			end
		end
		local partCount = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				partCount += 1
			end
		end
		out[name] = { Pieces = #plot.Pieces, Parts = partCount, Islands = count, Cameras = cameras }
	end
	local viewport, warning = ScreenshotRig.CheckViewport(baseline)
	return { Plots = out, Viewport = viewport, Warning = warning }
end

-- Re-grades the rigged scene to the colour band of `depth` (VisualStyle.BandLook), as a player at that Depth sees it:
-- lighting, fog and sky, plus the cloud sea's tint (in game EnvironmentController tints the sea).
function ScreenshotRig.SetDepth(depth: number)
	assertStudio()
	EnvironmentService.ApplyLighting(depth)
	local folder = Workspace:FindFirstChild(RIG_FOLDER)
	local sea = folder and folder:FindFirstChild("CloudSea")
	if sea then
		local tint = VisualStyle.BandLook(depth).Sea.Color3
		for _, texture in sea:GetDescendants() do
			if texture:IsA("Texture") then
				texture.Color3 = tint
			end
		end
	end
end

-- Removes the rig's plots and scenery and puts Lighting back exactly as it was. Safe to call when nothing is rigged.
function ScreenshotRig.Teardown()
	assertStudio()
	local folder = Workspace:FindFirstChild(RIG_FOLDER)
	if folder then
		folder:Destroy()
	end
	restoreLighting()
end

return ScreenshotRig

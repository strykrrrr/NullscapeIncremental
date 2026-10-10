-- PropBuilder: the 3D props that are not tiles, built to the style guide (sizes in Config.Props / Config.Beacon, colours and
-- materials from VisualStyle). Every prop has one main Part (what the game moves, names and attaches attributes to) and welded,
-- anchored, non-colliding decoration as children, so destroying the main Part destroys the whole prop and PartUtil.MoveTo
-- (or tweening PartUtil.PartsOf) moves it.
--   Gift       the Blender gift (rounded box + ribbon with a looped bow, two MeshParts; parts as a fallback)
--              (golden: metal, ember knot, small light)
--   Beacon     tapered pillar, metal collar, glass lantern with an ember core (also the plum-cored False Beacon decoy)
--   BeaconBeam the gold light beam that grows out of the beacon's lantern when it rises
--   Altar      stacked stone with a hovering gem
--   Mine       low angular disc with a red core that only glows once armed
--   Echo       translucent player-sized silhouette
--   Warden     the boss: a tall shard with a red eye

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local PartUtil = require(script.Parent.PartUtil)

local PropBuilder = {}

local Palette, Materials = VisualStyle.Palette, VisualStyle.Materials
local newPart = PartUtil.New

-- Decoration under `host`, at `offset` from the host's own CFrame.
local function decor(host: Part, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material): Part
	local part = newPart(name, size, host.CFrame * offset, color, material, nil)
	PartUtil.Fixture(host, part)
	return part
end

-- ===== Gifts =====

local GIFT_KINDS = {
	Normal = { Size = Config.Props.Gift.Size, Body = Palette.GiftCream, BodyMaterial = Materials.Painted },
	Golden = { Size = Config.Props.Gift.GoldenSize, Body = Palette.Gold, BodyMaterial = Materials.Metal },
	Prism = { Size = Config.Props.Gift.PrismSize, Body = VisualStyle.VariantColors.Prism, BodyMaterial = Materials.Painted },
	Void = { Size = Config.Props.Gift.Size, Body = VisualStyle.VariantColors.Void, BodyMaterial = Materials.Painted },
	Cracked = { Size = Config.Props.Gift.Size, Body = VisualStyle.VariantColors.Cracked, BodyMaterial = Materials.Painted },
}

-- The gift meshes (modelled in Blender, assets/models/gift.fbx), loaded once. Nil if they cannot load (offline tests,
-- a moderation delay): gifts then fall back to the part-built version below.
local giftMeshes: { Box: MeshPart, Ribbon: MeshPart }? = nil
local meshesTried = false
local function loadGiftMeshes()
	if meshesTried then
		return giftMeshes
	end
	meshesTried = true
	local options = { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Automatic }
	local okBox, box = pcall(AssetService.CreateMeshPartAsync, AssetService, VisualStyle.Meshes.GiftBox, options)
	local okRibbon, ribbon = pcall(AssetService.CreateMeshPartAsync, AssetService, VisualStyle.Meshes.GiftRibbon, options)
	if okBox and okRibbon then
		giftMeshes = { Box = box, Ribbon = ribbon }
	end
	return giftMeshes
end

local function meshGift(meshes, kind: string, look, position: Vector3, size: number): MeshPart
	local cfg = Config.Props.Gift.Mesh
	local body = meshes.Box:Clone()
	body.Name = "Gift"
	body.Size = Vector3.one * size
	body.CFrame = CFrame.new(position)
	body.Color = look.Body
	PartUtil.SetMaterial(body, look.BodyMaterial)
	body.Anchored, body.CanCollide, body.CanTouch, body.CanQuery, body.CastShadow = true, false, false, false, false
	local ribbon = meshes.Ribbon:Clone()
	ribbon.Name = "Ribbon"
	ribbon.Size = Vector3.new(cfg.RibbonWidth, cfg.RibbonHeight, cfg.RibbonWidth) * size
	ribbon.CFrame = body.CFrame * CFrame.new(0, cfg.RibbonLift * size, 0)
	ribbon.Color = if kind == "Prism" then Palette.Text else Palette.Amber
	PartUtil.SetMaterial(ribbon, Materials.Painted)
	PartUtil.Fixture(body, ribbon)
	return body
end

-- A gift at `position`. `detail` adds the ribbon and bow (3 visible parts); a plain cube is the cheap version used when
-- many gifts are waiting. `light` gives a golden gift its small light. Returns the body Part, named by the caller.
function PropBuilder.Gift(kind: string, position: Vector3, detail: boolean, light: boolean): Part
	local look = GIFT_KINDS[kind]
	local cfg = Config.Props.Gift
	local size = look.Size
	local meshes = if detail then loadGiftMeshes() else nil
	if meshes then
		local body = meshGift(meshes, kind, look, position, size)
		if kind == "Golden" then
			local top = (cfg.Mesh.RibbonLift + cfg.Mesh.RibbonHeight / 2) * size
			decor(
				body :: any,
				"Knot",
				Vector3.one * cfg.KnotSize,
				CFrame.new(0, top - cfg.KnotSize, 0),
				Palette.EmberCore,
				Materials.Emissive
			)
			if light then
				local glow = Instance.new("PointLight")
				glow.Color = Palette.Gold
				glow.Range = cfg.LightRange
				glow.Brightness = 1.5
				glow.Parent = body
			end
		end
		return body :: any
	end
	local body = newPart("Gift", Vector3.one * size, CFrame.new(position), look.Body, look.BodyMaterial, nil)
	body.CanCollide, body.CanTouch, body.CanQuery = false, false, false
	if not detail then
		return body
	end
	local ribbon = if kind == "Prism" then Palette.Text else Palette.Amber
	local girdle = size + 0.2
	decor(body, "Ribbon", Vector3.new(girdle, cfg.BandHeight, girdle), CFrame.identity, ribbon, Materials.Painted)
	-- The bow is the focal point: a chunky flat bow tie turned 45 degrees so it reads from any side.
	local bow = decor(
		body,
		"Bow",
		Vector3.new(cfg.BowLength, cfg.BowHeight, cfg.BowDepth),
		CFrame.new(0, size / 2 + cfg.BowHeight / 2, 0) * CFrame.Angles(0, math.rad(45), 0),
		ribbon,
		Materials.Painted
	)
	if kind == "Golden" then
		decor(bow, "Knot", Vector3.one * cfg.KnotSize, CFrame.new(0, cfg.BowHeight / 2, 0), Palette.EmberCore, Materials.Emissive)
		if light then
			local glow = Instance.new("PointLight")
			glow.Color = Palette.Gold
			glow.Range = cfg.LightRange
			glow.Brightness = 1.5
			glow.Parent = body
		end
	end
	return body
end

-- ===== Beacon =====

-- Layout (from the base up): three stacked blocks that taper, a metal collar, a glass lantern around an ember core.
-- `hidden` builds it lowered into the hub (Position = HiddenPosition) so raising it is a single tween of the main Part;
-- the main Part carries FinalPosition / HiddenPosition. `coreColor` recolours the core (the False Beacon decoy is plum).
function PropBuilder.Beacon(parent: Instance, groundTop: Vector3, coreColor: Color3?, hidden: boolean): Part
	local cfg = Config.Beacon
	local width = cfg.PillarWidth
	local segment = cfg.PillarHeight / 3
	local widths = { width, width * 0.75, width * 0.55 }
	local colors = { Palette.StoneBase, Palette.StoneBase, Palette.StoneLight }
	local collar, lantern = 0.6, cfg.LanternSize
	local total = cfg.PillarHeight + collar + lantern

	local final = groundTop + Vector3.new(0, segment / 2, 0)
	local lowered = final - Vector3.new(0, total, 0)
	local main = newPart(
		"Beacon",
		Vector3.new(widths[1], segment, widths[1]),
		CFrame.new(if hidden then lowered else final),
		colors[1],
		Materials.Stone,
		parent
	)
	main.CanCollide, main.CanTouch = false, false
	main:SetAttribute("HubTop", groundTop)
	main:SetAttribute("FinalPosition", final)
	main:SetAttribute("HiddenPosition", lowered)
	for i = 2, 3 do
		decor(main, "Pillar", Vector3.new(widths[i], segment, widths[i]), CFrame.new(0, segment * (i - 1), 0), colors[i], Materials.Stone)
	end
	local aboveMain = segment * 2.5 + collar / 2
	decor(main, "Collar", Vector3.new(width * 0.7, collar, width * 0.7), CFrame.new(0, aboveMain, 0), Palette.Gold, Materials.Metal)
	local lanternY = aboveMain + collar / 2 + lantern / 2
	local shell = decor(main, "Lantern", Vector3.one * lantern, CFrame.new(0, lanternY, 0), Palette.Ice, Materials.Glass)
	shell.Transparency = 0.35
	local core =
		decor(main, "Core", Vector3.one * cfg.CoreSize, CFrame.new(0, lanternY, 0), coreColor or Palette.EmberCore, Materials.Emissive)
	local light = Instance.new("PointLight")
	light.Color = Palette.Amber
	light.Range = cfg.LightRange
	light.Brightness = cfg.LightBrightness
	light.Enabled = not hidden
	light.Parent = core
	main:SetAttribute("LanternTopOffset", lanternY + lantern / 2) -- from the main part's centre, for the beam
	return main
end

local function beam(holder: Part, name: string, width: number, color: Color3, transparency: number): Beam
	local cfg = Config.Beacon
	local b = Instance.new("Beam")
	b.Name = name
	b.Attachment0 = holder:FindFirstChild("Bottom") :: Attachment
	b.Attachment1 = holder:FindFirstChild("Top") :: Attachment
	b.Width0, b.Width1 = width, width
	b.FaceCamera = true
	b.Color = ColorSequence.new(color)
	b.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, transparency),
		NumberSequenceKeypoint.new(cfg.BeamFadeFrom, transparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	b.LightEmission = 1
	b.LightInfluence = 0
	b.Brightness = cfg.BeamBrightness
	b.Segments = 1
	b.Enabled = false
	b.Parent = holder
	return b
end

-- The beacon's light beam: an invisible holder on top of the lantern (a fixture of `beacon`, so it rises with it) with a
-- Bottom and a Top attachment and three camera-facing Beams: gold core, amber glow, and a star texture scrolling upward.
-- Starts disabled and zero-length; RoundService enables it and moves Top up as the beacon rises.
function PropBuilder.BeaconBeam(beacon: Part): Part
	local cfg = Config.Beacon
	local top = beacon:GetAttribute("LanternTopOffset") :: number
	local holder = newPart("BeaconColumn", Vector3.one * 0.2, beacon.CFrame * CFrame.new(0, top, 0), Palette.Gold, Materials.Emissive, nil)
	holder.Transparency = 1
	PartUtil.Fixture(beacon, holder)
	for _, name in { "Bottom", "Top" } do
		local attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.Parent = holder
	end
	beam(holder, "Glow", cfg.BeamGlowWidth, Palette.Amber, cfg.BeamGlowTransparency)
	beam(holder, "Core", cfg.BeamCoreWidth, Palette.Gold, 0)
	local sparkle = beam(holder, "Sparkle", cfg.BeamSparkleWidth, Palette.Gold, 0)
	sparkle.Texture = Config.VFX.Textures.Star
	sparkle.TextureMode = Enum.TextureMode.Wrap
	sparkle.TextureLength = cfg.BeamSparkleLength
	sparkle.TextureSpeed = cfg.BeamSparkleSpeed
	return holder
end

-- ===== Altar =====

-- Stacked stone (base, column, cap) with a gem hovering above, in the colour of what the altar gives.
function PropBuilder.Altar(parent: Instance, groundTop: Vector3, altarId: string): Part
	local cfg = Config.Props.Altar
	local gemColor = Palette[Config.Altars[altarId].Color] or Palette.Amber
	local base = newPart(
		"Altar",
		Vector3.new(cfg.Base, cfg.BaseHeight, cfg.Base),
		CFrame.new(groundTop + Vector3.new(0, cfg.BaseHeight / 2, 0)),
		Palette.StoneBase,
		Materials.Stone,
		parent
	)
	base.CanCollide = false
	decor(
		base,
		"Column",
		Vector3.new(cfg.Column, cfg.ColumnHeight, cfg.Column),
		CFrame.new(0, cfg.BaseHeight / 2 + cfg.ColumnHeight / 2, 0),
		Palette.StoneShadow,
		Materials.Stone
	)
	local capY = cfg.BaseHeight / 2 + cfg.ColumnHeight + cfg.CapHeight / 2
	decor(base, "Cap", Vector3.new(cfg.Cap, cfg.CapHeight, cfg.Cap), CFrame.new(0, capY, 0), Palette.StoneLight, Materials.Stone)
	decor(
		base,
		"Gem",
		Vector3.one * cfg.Gem,
		CFrame.new(0, capY + cfg.GemLift, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
		gemColor,
		Materials.Painted
	)
	return base
end

-- ===== Hazards =====

-- A low angular disc (two blocks, one turned 45 degrees) with a red core that glows only once armed.
function PropBuilder.Mine(parent: Instance, groundTop: Vector3): Part
	local cfg = Config.Props.Mine
	local main = newPart(
		"Mine",
		Vector3.new(cfg.Size, cfg.Height, cfg.Size),
		CFrame.new(groundTop + Vector3.new(0, cfg.Height / 2, 0)),
		Palette.EnemyInk,
		Materials.Painted,
		parent
	)
	main.CanCollide, main.CanTouch = false, false
	decor(
		main,
		"Plate",
		Vector3.new(cfg.Size, cfg.Height, cfg.Size),
		CFrame.Angles(0, math.rad(45), 0),
		Palette.EnemyInk,
		Materials.Painted
	)
	decor(
		main,
		"Core",
		Vector3.new(cfg.Core, cfg.Height * 0.5, cfg.Core),
		CFrame.new(0, cfg.Height / 2, 0),
		Palette.StoneShadow,
		Materials.Painted
	)
	return main
end

-- Lights or darkens the mine's core. Only an armed mine is a visible threat.
function PropBuilder.SetMineArmed(mine: Part, armed: boolean)
	local core = mine:FindFirstChild("Core") :: Part?
	if core then
		core.Color = if armed then Palette.SignalRed else Palette.StoneShadow
		PartUtil.SetMaterial(core, if armed then Materials.Emissive else Materials.Painted)
	end
end

-- A translucent, player-sized silhouette: legs, torso, arms, head and one red eye.
function PropBuilder.Echo(parent: Instance, position: Vector3): Part
	local main =
		newPart("Echo", Vector3.new(2, Config.Props.Echo.Height, 1), CFrame.new(position), Palette.EnemyInk, Materials.Painted, parent)
	main.CanCollide, main.CanTouch = false, false
	main.Transparency = 0.5
	local function limb(name: string, size: Vector3, offset: Vector3)
		decor(main, name, size, CFrame.new(offset), Palette.EnemyInk, Materials.Painted).Transparency = 0.5
	end
	limb("Torso", Vector3.new(2, 2, 1), Vector3.new(0, 0.5, 0))
	limb("Head", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 2.1, 0))
	limb("LegL", Vector3.new(0.9, 2, 0.9), Vector3.new(-0.5, -1.5, 0))
	limb("LegR", Vector3.new(0.9, 2, 0.9), Vector3.new(0.5, -1.5, 0))
	limb("ArmL", Vector3.new(0.8, 2, 0.8), Vector3.new(-1.5, 0.5, 0))
	limb("ArmR", Vector3.new(0.8, 2, 0.8), Vector3.new(1.5, 0.5, 0))
	decor(main, "Eye", Vector3.new(0.5, 0.3, 0.2), CFrame.new(0, 2.15, -0.65), Palette.SignalRed, Materials.Emissive)
	return main
end

-- The Warden: a tall dark shard on a wide base with spikes and one big red eye. The only enemy allowed to be big.
function PropBuilder.Warden(parent: Instance, position: Vector3): Part
	local height = Config.Props.Warden.Height
	local main = newPart("Warden", Vector3.new(10, height * 0.4, 10), CFrame.new(position), Palette.EnemyInk, Materials.Painted, parent)
	main.CanCollide, main.CanTouch = false, false
	decor(main, "Body", Vector3.new(7, height * 0.4, 7), CFrame.new(0, height * 0.4, 0), Palette.EnemyInk, Materials.Painted)
	decor(
		main,
		"Shard",
		Vector3.new(4, height * 0.3, 4),
		CFrame.new(0, height * 0.75, 0) * CFrame.Angles(0, math.rad(45), 0),
		Palette.EnemyInk,
		Materials.Painted
	)
	for i, spike in { { -4.5, 0 }, { 4.5, 0 }, { 0, 4.5 }, { 0, -4.5 } } do
		decor(
			main,
			"Spike" .. i,
			Vector3.new(1.5, height * 0.3, 1.5),
			CFrame.new(spike[1], 0, spike[2]) * CFrame.Angles(0, math.rad(45), 0),
			Palette.EnemyInk,
			Materials.Painted
		)
	end
	decor(main, "Eye", Vector3.new(3, 3, 1.5), CFrame.new(0, height * 0.45, -3.6), Palette.SignalRed, Materials.Emissive)
	return main
end

return PropBuilder

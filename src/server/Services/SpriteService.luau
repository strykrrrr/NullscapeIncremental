-- SpriteService: Gift Sprites, small helpers that walk to the nearest gift and collect it at
-- gift value x 0.5. Sprites never fall or get hit, so idle play has no penalties.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local EnemyLogic = require(Shared.EnemyLogic)
local VisualStyle = require(Shared.VisualStyle)

local SpriteService = {}

local sprites: { [any]: { Part } } = {} -- keyed by plot state
local collectHandler: ((any, number) -> ())? = nil

function SpriteService.SetCollectHandler(handler: (any, number) -> ())
	collectHandler = handler
end

function SpriteService.OnRoundStart(state, count: number)
	SpriteService.OnRoundEnd(state)
	local list = {}
	local spawnTile = state.TileParts[state.Plot.Spawn.X .. "," .. state.Plot.Spawn.Z]
	for i = 1, math.min(count, 8) do
		local part = Instance.new("Part")
		part.Name = "GiftSprite" .. i
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.new(1.5, 1.5, 1.5)
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.Color = VisualStyle.Palette.Ice
		part.Material = VisualStyle.Materials.Emissive
		part.Position = spawnTile.Position + Vector3.new(i * 2, 4, 0)
		part.Parent = state.Model
		table.insert(list, part)
	end
	sprites[state] = list
end

function SpriteService.OnRoundEnd(state)
	sprites[state] = nil
end

function SpriteService.Tick(state, dt: number, safeCollapse: boolean)
	local list = sprites[state]
	if not list then
		return
	end
	local phase = state.Round.Phase
	if phase ~= "Gathering" and phase ~= "Collapsing" then
		return
	end
	-- Golden gifts are only fair game during a collapse, and only with the Safe Collapse node.
	local goldenOk = safeCollapse and phase == "Collapsing"
	local claimed = {} -- gift ids already targeted this tick, so sprites spread out
	for _, sprite in list do
		if not sprite.Parent then
			continue
		end
		local bestId, bestGift, bestDist = nil, nil, math.huge
		for id, gift in state.Gifts do
			if (goldenOk or not gift.Golden) and not claimed[id] then
				local d = (gift.Part.Position - sprite.Position).Magnitude
				if d < bestDist then
					bestId, bestGift, bestDist = id, gift, d
				end
			end
		end
		if bestGift then
			claimed[bestId] = true
			local pos = sprite.Position
			local target = bestGift.Part.Position
			local x, z = EnemyLogic.WispStep(pos.X, pos.Z, target.X, target.Z, Config.Sprites.Speed, dt)
			sprite.Position = Vector3.new(x, target.Y, z)
			if bestDist <= Config.Sprites.CollectRange and collectHandler then
				collectHandler(state, bestId)
			end
		end
	end
end

return SpriteService

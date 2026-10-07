-- PartUtil: the small helpers every model builder needs (PlotBuilder, PropBuilder, EnemyService).
--
-- Two ways to attach decoration to a main Part. Attach WELDS it (unanchored): right for things that fall under physics,
-- like tiles. Fixture ANCHORS it as a child: right for anything a script moves, because Roblox does not reliably drag welded
-- parts along when an anchored part is moved by script. Move such props with MoveTo (and tween them with PartsOf).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VisualStyle = require(ReplicatedStorage:WaitForChild("Shared").VisualStyle)

local PartUtil = {}

-- Sets a part's material and the style's MaterialVariant for it (Stone draws as VoidStone). Use this, not .Material.
function PartUtil.SetMaterial(part: BasePart, material: Enum.Material)
	part.Material = material
	part.MaterialVariant = VisualStyle.MaterialVariants[material] or ""
end

-- An anchored Part with the usual look settings.
function PartUtil.New(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Color = color
	PartUtil.SetMaterial(part, material)
	part.Parent = parent
	return part
end

-- Welds `decor` to `host` so it moves, falls and is destroyed with it. `collide` keeps floor parts solid and queryable;
-- decoration is switched off for collision, queries, touches and (when tiny) shadows, per the style guide.
function PartUtil.Attach(host: Part, decor: Part, collide: boolean)
	decor.Anchored = false
	decor.CanCollide = collide
	decor.CanQuery = collide
	decor.CanTouch = false
	decor.CastShadow = collide
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = host, decor
	weld.Parent = decor
	decor.Parent = host
end

-- Decoration for a prop that scripts move: anchored, a child of `host` (so destroying the host destroys it), no weld.
function PartUtil.Fixture(host: Part, decor: Part)
	decor.Anchored = true
	decor.CanCollide, decor.CanQuery, decor.CanTouch, decor.CastShadow = false, false, false, false
	decor.Parent = host
end

-- `host` and every part under it.
function PartUtil.PartsOf(host: Part): { BasePart }
	local parts: { BasePart } = { host }
	for _, descendant in host:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end
	return parts
end

-- Moves a prop made of anchored parts: `host` goes to `position` and every part under it shifts by the same amount.
function PartUtil.MoveTo(host: Part, position: Vector3)
	local delta = position - host.Position
	for _, part in PartUtil.PartsOf(host) do
		part.Position += delta
	end
end

return PartUtil

-- PartUtil: the two small helpers every model builder needs (PlotBuilder, PropBuilder).

local PartUtil = {}

-- An anchored Part with the usual look settings.
function PartUtil.New(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Color = color
	part.Material = material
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

return PartUtil

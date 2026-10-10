-- MeshKit: turns the art kit's meshes (AssetIds) into MeshParts. Each mesh is created once with
-- AssetService:CreateMeshPartAsync and cached as a template; every request clones it, sized from the kit. If a mesh
-- cannot be loaded (no access, offline Studio) a plain block of the same size stands in, so the game still runs.
-- It never colours or places anything: PropBuilder does that.
-- Called by PropBuilder, PlotBuilder and TileDressing.

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetIds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AssetIds"))

local MeshKit = {}

local templates: { [string]: BasePart } = {}
local warned = false

local function template(mesh: string, size: Vector3): BasePart
	local cached = templates[mesh]
	if cached then
		return cached
	end
	local ok, part = pcall(function()
		return AssetService:CreateMeshPartAsync(mesh, {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
	end)
	local made: BasePart
	if ok and part then
		made = part
	else
		if not warned then
			warned = true
			warn("[MeshKit] art kit mesh unavailable, using blocks:", mesh)
		end
		made = Instance.new("Part")
	end
	made.Size = size
	made.Anchored = true
	made.CanCollide = false
	made.CanTouch = false
	made.CanQuery = false
	made.CastShadow = true
	templates[mesh] = made
	return made
end

-- A fresh MeshPart for `prop`.`part`, at its kit size (times `scale`), plus its offset from the prop's origin.
function MeshKit.Part(prop: string, part: string, scale: number?): (BasePart, Vector3)
	local def = AssetIds.Props[prop][part]
	local s = scale or 1
	local clone = template(def.Mesh, def.Size):Clone()
	clone.Size = def.Size * s
	clone.Name = part
	return clone, def.Offset * s
end

-- Like Part, but stretched to `size` (each axis on its own: rails get longer, rocks deeper). The offset stretches with it.
function MeshKit.PartSized(prop: string, part: string, size: Vector3): (BasePart, Vector3)
	local def = AssetIds.Props[prop][part]
	local clone = template(def.Mesh, def.Size):Clone()
	clone.Size = size
	clone.Name = part
	return clone, def.Offset * size / def.Size
end

-- Loads every mesh up front (yields), so the first round does not stall while gifts are built.
function MeshKit.Preload()
	for _, parts in AssetIds.Props do
		for _, def in parts do
			template(def.Mesh, def.Size)
		end
	end
end

return MeshKit

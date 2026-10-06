-- GiftRenderer: draws the gifts near the camera. The plot can hold thousands of gifts; only the nearest
-- Config.Props.GiftRender.MaxDrawn within DrawRadius get a visual, taken from a per-kind pool (built by GiftVisual.Build,
-- the one function that decides the look) and returned to it when the gift leaves range, is collected or hidden on touch.
-- Drawn gifts bob and spin (off under Reduce Effects); the nearest golden ones keep their light. Purely visual: it reads
-- GiftField and never decides anything. Started by ClientMain.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GiftVisual = require(Shared.GiftVisual)
local ClientState = require(script.Parent.ClientState)
local GiftField = require(script.Parent.GiftField)

local GiftRenderer = {}

local Render = Config.Props.GiftRender
local Look = Config.Props.Gift

type Visual = { Body: BasePart, Parts: { BasePart }, Offsets: { CFrame }, Light: PointLight?, Kind: string }

local folder: Folder
local pool: { [string]: { Visual } } = {} -- free visuals per kind
local drawn: { [number]: Visual } = {} -- gift id -> its visual
local sinceRefresh = math.huge

local function build(kind: string): Visual
	local body = GiftVisual.Build(kind, Vector3.zero, true, true)
	local parts, offsets = { body :: BasePart }, { CFrame.identity }
	for _, descendant in body:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
			table.insert(offsets, body.CFrame:ToObjectSpace(descendant.CFrame))
		end
	end
	return { Body = body, Parts = parts, Offsets = offsets, Light = body:FindFirstChildWhichIsA("PointLight", true), Kind = kind }
end

local function place(visual: Visual, at: CFrame)
	for i, part in visual.Parts do
		part.CFrame = at * visual.Offsets[i]
	end
end

local function acquire(gift: GiftField.Gift): Visual
	local free = pool[gift.Kind]
	local visual = if free and #free > 0 then table.remove(free) :: Visual else build(gift.Kind)
	place(visual, CFrame.new(gift.Position))
	visual.Body.Parent = folder
	return visual
end

local function release(id: number)
	local visual = drawn[id]
	drawn[id] = nil
	visual.Body.Parent = nil
	pool[visual.Kind] = pool[visual.Kind] or {}
	table.insert(pool[visual.Kind], visual)
end

-- Rebuilds the drawn set: the nearest visible gifts within DrawRadius of the camera, at most MaxDrawn.
local function refresh()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local wanted: { { Gift: GiftField.Gift, Distance: number } } = {}
	GiftField.Near(camera.CFrame.Position, Render.DrawRadius, function(gift, distance)
		if not gift.Hidden then
			table.insert(wanted, { Gift = gift, Distance = distance })
		end
	end)
	if #wanted > Render.MaxDrawn then
		table.sort(wanted, function(a, b)
			return a.Distance < b.Distance
		end)
	end
	local keep: { [number]: boolean } = {}
	local lit = 0
	for i = 1, math.min(#wanted, Render.MaxDrawn) do
		local gift = wanted[i].Gift
		keep[gift.Id] = true
		local visual = drawn[gift.Id] or acquire(gift)
		drawn[gift.Id] = visual
		if visual.Light then
			visual.Light.Enabled = lit < Look.LightLimit
			lit += 1
		end
	end
	for id in drawn do
		if not keep[id] then
			release(id)
		end
	end
end

-- Per frame: drop visuals of gifts that were collected or hidden on touch (so a touch shows at once), then animate.
local function animate()
	local still = ClientState.Settings.ReduceEffects == true
	local t = os.clock()
	for id, visual in drawn do
		local gift = GiftField.Get(id)
		if not gift or gift.Hidden then
			release(id)
		elseif not still then
			local bob = math.sin(t * Look.BobSpeed + id) * Look.BobAmplitude
			place(visual, CFrame.new(gift.Position + Vector3.new(0, bob, 0)) * CFrame.Angles(0, t * Look.SpinSpeed + id, 0))
			if gift.Kind == "Prism" then
				-- The prism gift is the only rainbow object in the game, and the cycle stays on the gift itself.
				visual.Body.Color = Color3.fromHSV((t * Look.PrismHueSpeed + id * 0.1) % 1, 0.35, 1)
			end
		end
	end
end

-- Visuals currently drawn (the integration test checks the draw cap with it).
function GiftRenderer.DrawnCount(): number
	local n = 0
	for _ in drawn do
		n += 1
	end
	return n
end

local started = false

function GiftRenderer.Start()
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "GiftVisuals"
	folder.Parent = Workspace
	RunService.RenderStepped:Connect(function(dt)
		sinceRefresh += dt
		if sinceRefresh >= Render.RefreshSeconds then
			sinceRefresh = 0
			refresh()
		end
		animate()
	end)
end

return GiftRenderer

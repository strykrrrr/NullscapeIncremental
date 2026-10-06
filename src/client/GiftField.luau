-- GiftField: this client's copy of the gifts on the plot it plays on, built from the server's "Gifts" messages
-- (GiftReplicator). Holds ids, positions, kinds and the hidden-on-touch flag, indexed by a GiftGrid so nearby lookups stay
-- cheap with thousands of gifts. Never decides what is collected: the server does. Read by CollectController,
-- GiftRenderer, ArrowGuide and RoundController.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GiftGrid = require(Shared.GiftGrid)
local GiftWire = require(Shared.GiftWire)
local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

export type Gift = { Id: number, Position: Vector3, Kind: string, Golden: boolean, Instant: boolean, Hidden: boolean }

local GiftField = {}

local gifts: { [number]: Gift } = {}
local grid = GiftGrid.new(Config.Props.GiftRender.CellSize)
local total, golden = 0, 0

local function add(entry: GiftWire.Entry)
	local old = gifts[entry.Id]
	if old then
		total -= 1
		golden -= if old.Golden then 1 else 0
	end
	local gift: Gift = {
		Id = entry.Id,
		Position = Vector3.new(entry.X, entry.Y, entry.Z),
		Kind = entry.Kind,
		Golden = entry.Kind == "Golden",
		Instant = entry.Instant,
		Hidden = false,
	}
	gifts[gift.Id] = gift
	grid:Insert(gift.Id, entry.X, entry.Z)
	total += 1
	golden += if gift.Golden then 1 else 0
end

local function remove(id: number)
	local gift = gifts[id]
	if gift then
		gifts[id] = nil
		grid:Remove(id)
		total -= 1
		golden -= if gift.Golden then 1 else 0
	end
end

local function clear()
	table.clear(gifts)
	grid:Clear()
	total, golden = 0, 0
end

-- One "Gifts" message: { Reset?, Add = packed GiftWire array, Remove = { id } }. Malformed parts are skipped.
local function apply(message: any)
	if type(message) ~= "table" then
		return
	end
	if message.Reset == true then
		clear()
	end
	if type(message.Add) == "table" then
		for index = 1, #message.Add, GiftWire.Stride do
			local entry = GiftWire.Read(message.Add, index)
			if entry then
				add(entry)
			end
		end
	end
	if type(message.Remove) == "table" then
		for _, id in message.Remove do
			if type(id) == "number" then
				remove(id)
			end
		end
	end
end

function GiftField.Get(id: number): Gift?
	return gifts[id]
end

-- Calls `visit(gift, distance)` for every gift within `radius` of `position` (hidden ones included).
function GiftField.Near(position: Vector3, radius: number, visit: (Gift, number) -> ())
	grid:Query(position.X, position.Z, radius, function(id)
		local gift = gifts[id]
		local distance = (gift.Position - position).Magnitude
		if distance <= radius then
			visit(gift, distance)
		end
	end)
end

-- The nearest gift you can still see (not hidden on touch), searching outward ring by ring; nil if there are none.
function GiftField.Nearest(position: Vector3): Gift?
	if total == 0 then
		return nil
	end
	local radius = Config.Props.GiftRender.CellSize
	while true do
		local best, bestDistance = nil, math.huge
		GiftField.Near(position, radius, function(gift, distance)
			if not gift.Hidden and distance < bestDistance then
				best, bestDistance = gift, distance
			end
		end)
		if best or radius > Config.Props.GiftRender.SearchLimit then
			return best
		end
		radius *= 2
	end
end

-- Gifts on the plot, and how many of them are golden.
function GiftField.Count(): (number, number)
	return total, golden
end

-- Hides a gift on this client only (touched, waiting for the server) or brings it back.
function GiftField.SetHidden(id: number, hidden: boolean)
	local gift = gifts[id]
	if gift then
		gift.Hidden = hidden
	end
end

local started = false

function GiftField.Start()
	if started then
		return
	end
	started = true
	StateSync.OnClientEvent:Connect(function(kind, message)
		if kind == "Gifts" then
			apply(message)
		end
	end)
end

return GiftField

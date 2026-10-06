-- GiftReplicator: tells a plot's members which gifts exist, so the server never builds gift Instances. Spawns and
-- removals are queued per plot and sent once per frame as one StateSync "Gifts" message ({ Reset?, Add, Remove }, spawns
-- packed with GiftWire); a joining or resyncing player gets a full snapshot. It never decides which gifts exist: only
-- GiftService calls Added / Removed / Reset; PlotService calls Snapshot.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GiftWire = require(Shared.GiftWire)
local PlotState = require(script.Parent.PlotState)
local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

type PlotState = PlotState.State
type Gift = PlotState.Gift
type Batch = { Reset: boolean, Add: { number }, Remove: { number } }

local GiftReplicator = {}

local pending: { [PlotState]: Batch } = {}

local function flush(state: PlotState)
	local batch = pending[state]
	pending[state] = nil
	if not batch then
		return
	end
	local message = { Reset = batch.Reset or nil, Add = batch.Add, Remove = batch.Remove }
	for member in state.Members do
		StateSync:FireClient(member, "Gifts", message)
	end
end

local function batchFor(state: PlotState): Batch
	local batch = pending[state]
	if not batch then
		batch = { Reset = false, Add = {}, Remove = {} }
		pending[state] = batch
		task.defer(flush, state)
	end
	return batch
end

local function append(out: { number }, id: number, gift: Gift)
	GiftWire.Append(out, id, gift.Position, gift.Kind, gift.Instant == true)
end

function GiftReplicator.Added(state: PlotState, id: number, gift: Gift)
	append(batchFor(state).Add, id, gift)
end

function GiftReplicator.Removed(state: PlotState, id: number)
	table.insert(batchFor(state).Remove, id)
end

-- Every gift on the plot is gone (new round): anything queued before is dropped too.
function GiftReplicator.Reset(state: PlotState)
	local batch = batchFor(state)
	batch.Reset = true
	table.clear(batch.Add)
	table.clear(batch.Remove)
end

-- Sends `player` every gift on the plot now (joining a plot, returning home, a client resync).
function GiftReplicator.Snapshot(state: PlotState, player: Player)
	local add = {}
	for id, gift in state.Gifts do
		append(add, id, gift)
	end
	StateSync:FireClient(player, "Gifts", { Reset = true, Add = add, Remove = {} })
end

return GiftReplicator

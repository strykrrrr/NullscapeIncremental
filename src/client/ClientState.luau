-- ClientState: read-only mirror of the server's player state for UI and effects.
-- The server is authoritative; this module never sends anything back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BigNum = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BigNum"))
local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

local ClientState = {
	Loaded = false,
	Currencies = {} :: { [string]: any },
	Stats = {} :: { [string]: any },
	Settings = {} :: { [string]: any },
	GiftUpgrades = {} :: { [string]: number }, -- [upgradeId] = level
	Highest = 1, -- highest Depth reached, gates item unlocks
	Items = {} :: { [string]: number },
	Classes = { Owned = {}, Equipped = "Runner", Mastery = {} } :: { [string]: any },
	Meters = { Combo = 0, Momentum = 0 },
	Round = nil :: { [string]: any }?, -- { Phase, Depth, Quota, Collected, PendingGold }
}

local loadedEvent = Instance.new("BindableEvent")
local currencyEvent = Instance.new("BindableEvent")
ClientState.LoadedSignal = loadedEvent.Event
ClientState.CurrencyChanged = currencyEvent.Event -- (name, BigNum)
local upgradeEvent = Instance.new("BindableEvent")
ClientState.UpgradeChanged = upgradeEvent.Event -- (upgradeId, level)
local classEvent = Instance.new("BindableEvent")
ClientState.ClassesChanged = classEvent.Event -- (classes table)
local metersEvent = Instance.new("BindableEvent")
ClientState.MetersChanged = metersEvent.Event -- ({ Combo, Momentum })
local roundEvent = Instance.new("BindableEvent")
ClientState.RoundChanged = roundEvent.Event -- (round table)

local handlers = {}

function handlers.Snapshot(state)
	if type(state) ~= "table" then
		return
	end
	for name, raw in state.Currencies or {} do
		ClientState.Currencies[name] = BigNum.fromString(raw)
	end
	ClientState.Stats = state.Stats or {}
	ClientState.Settings = state.Settings or {}
	ClientState.GiftUpgrades = state.GiftUpgrades or {}
	ClientState.Items = state.Items or {}
	ClientState.Classes = state.Classes or ClientState.Classes
	ClientState.Highest = (state.Stats and state.Stats.HighestDepth) or 1
	ClientState.Loaded = true
	loadedEvent:Fire()
end

function handlers.Currency(name, raw)
	if type(name) ~= "string" or type(raw) ~= "string" then
		return
	end
	local value = BigNum.fromString(raw)
	ClientState.Currencies[name] = value
	currencyEvent:Fire(name, value)
end

function handlers.Upgrade(id, level)
	if type(id) ~= "string" or type(level) ~= "number" then
		return
	end
	ClientState.GiftUpgrades[id] = level
	upgradeEvent:Fire(id, level)
end

function handlers.Round(round)
	if type(round) ~= "table" then
		return
	end
	if type(round.PendingGold) == "string" then
		round.PendingGold = BigNum.fromString(round.PendingGold)
	end
	ClientState.Round = round
	roundEvent:Fire(round)
end

function handlers.Item(id, level)
	if type(id) == "string" and type(level) == "number" then
		ClientState.Items[id] = level
		upgradeEvent:Fire(id, level)
	end
end

function handlers.Classes(classes)
	if type(classes) == "table" then
		ClientState.Classes = classes
		classEvent:Fire(classes)
	end
end

function handlers.Meters(meters)
	if type(meters) == "table" then
		ClientState.Meters = meters
		metersEvent:Fire(meters)
	end
end

local started = false

function ClientState.Start()
	if started then
		return
	end
	started = true
	StateSync.OnClientEvent:Connect(function(kind, ...)
		local handler = handlers[kind]
		if handler then
			handler(...)
		end
	end)
end

return ClientState

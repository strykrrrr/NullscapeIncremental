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
}

local loadedEvent = Instance.new("BindableEvent")
local currencyEvent = Instance.new("BindableEvent")
ClientState.LoadedSignal = loadedEvent.Event
ClientState.CurrencyChanged = currencyEvent.Event -- (name, BigNum)
local upgradeEvent = Instance.new("BindableEvent")
ClientState.UpgradeChanged = upgradeEvent.Event -- (upgradeId, level)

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

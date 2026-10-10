-- ClientState: read-only mirror of the server's player state for UI and effects. The server is authoritative; this
-- module never sends anything back except the one-time ClientReady request. It also carries the client's own prediction
-- of a gift touch, so effects play on the frame of the touch and the server's confirmation doesn't play them twice.
-- Called by every client controller.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local SurgeMath = require(Shared.SurgeMath)
local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

local ClientState = {
	Loaded = false,
	Currencies = {} :: { [string]: any }, -- name -> BigNum
	Stats = {} :: { [string]: any },
	Settings = {} :: { [string]: any },
	Upgrades = {} :: { [string]: number }, -- [upgradeId] = level
	Round = nil :: { [string]: any }?, -- { Phase, Depth, Total, Quota, Collected, GoldenTotal, GoldenCollected, PendingGold }
	Surge = SurgeMath.new(), -- mirrors the server's Surge from the same pickup times (movement speed)
	DeadUntil = 0, -- os.clock() until which the player is waiting to respawn after a fall
}

local function signal(): (BindableEvent, RBXScriptSignal)
	local event = Instance.new("BindableEvent")
	return event, event.Event
end

local loaded, currency, upgrade, stats, round, intro, summary, collapse, pickup, touched, slideFx, fell, toast
loaded, ClientState.LoadedSignal = signal()
currency, ClientState.CurrencyChanged = signal() -- (name, BigNum)
upgrade, ClientState.UpgradeChanged = signal() -- (upgradeId, level)
stats, ClientState.StatsChanged = signal() -- (stats)
round, ClientState.RoundChanged = signal() -- (round)
intro, ClientState.RoundIntro = signal() -- ({ Depth, Total, Quota, Seconds })
summary, ClientState.RoundSummary = signal() -- ({ Depth, Banked, Gifts, Gold, Golden, GoldenTotal, Seconds })
collapse, ClientState.CollapseStarted = signal() -- ({ Seconds, Golden })
pickup, ClientState.Pickup = signal() -- ({ Id, Pos, Value, Golden, Predicted })
touched, ClientState.GiftTouched = signal() -- (giftId, position, golden) on the frame you touch it
slideFx, ClientState.SlideFx = signal() -- (position, direction, speed)
fell, ClientState.Fell = signal() -- ({ Seconds })
toast, ClientState.Toast = signal() -- (text)

-- Gifts touched but not yet confirmed: the server's Pickup for one of these is marked Predicted.
local touchedGifts: { [number]: boolean } = {}

function ClientState.TouchGift(id: number, position: Vector3, golden: boolean)
	touchedGifts[id] = true
	touched:Fire(id, position, golden)
end

-- The server did not take a touched gift (it comes back on screen): forget the prediction.
function ClientState.ForgetGift(id: number)
	touchedGifts[id] = nil
end

function ClientState.EmitSlideFx(position: Vector3, direction: Vector3, speed: number)
	slideFx:Fire(position, direction, speed)
end

function ClientState.ShowToast(text: string)
	toast:Fire(text)
end

local handlers = {}

function handlers.Snapshot(state)
	if type(state) ~= "table" then
		return
	end
	for name, raw in state.Currencies or {} do
		ClientState.Currencies[name] = BigNum.fromString(raw)
		currency:Fire(name, ClientState.Currencies[name])
	end
	ClientState.Stats = state.Stats or {}
	ClientState.Settings = state.Settings or {}
	ClientState.Upgrades = state.Upgrades or {}
	ClientState.Loaded = true
	loaded:Fire()
	stats:Fire(ClientState.Stats)
end

function handlers.Currency(name, raw)
	if type(name) == "string" and type(raw) == "string" then
		ClientState.Currencies[name] = BigNum.fromString(raw)
		currency:Fire(name, ClientState.Currencies[name])
	end
end

function handlers.Upgrade(id, level)
	if type(id) == "string" and type(level) == "number" then
		ClientState.Upgrades[id] = level
		upgrade:Fire(id, level)
	end
end

function handlers.Stats(value)
	if type(value) == "table" then
		ClientState.Stats = value
		stats:Fire(value)
	end
end

function handlers.Round(value)
	if type(value) ~= "table" then
		return
	end
	if type(value.PendingGold) == "string" then
		value.PendingGold = BigNum.fromString(value.PendingGold)
	end
	ClientState.Round = value
	round:Fire(value)
end

function handlers.RoundIntro(info)
	if type(info) == "table" then
		intro:Fire(info)
	end
end

function handlers.RoundSummary(info)
	if type(info) ~= "table" then
		return
	end
	for _, key in { "Gifts", "Gold" } do
		if type(info[key]) == "string" then
			info[key] = BigNum.fromString(info[key])
		end
	end
	summary:Fire(info)
end

function handlers.Collapse(info)
	if type(info) == "table" then
		collapse:Fire(info)
	end
end

function handlers.Pickup(info)
	if type(info) ~= "table" then
		return
	end
	if type(info.Value) == "string" then
		info.Value = BigNum.fromString(info.Value)
	end
	if not info.Golden then
		SurgeMath.Add(ClientState.Surge, os.clock()) -- same pickup time as the server, so both agree on the speed boost
	end
	if type(info.Id) == "number" and touchedGifts[info.Id] then
		touchedGifts[info.Id] = nil
		info.Predicted = true
	end
	pickup:Fire(info)
end

function handlers.Fell(info)
	if type(info) == "table" and type(info.Seconds) == "number" then
		ClientState.DeadUntil = os.clock() + math.min(info.Seconds, 5)
		SurgeMath.Reset(ClientState.Surge)
		fell:Fire(info)
	end
end

function handlers.Toast(text)
	if type(text) == "string" then
		toast:Fire(text)
	end
end

-- Tells the server every controller has connected its handlers, so it re-sends current state. Retries until the first
-- snapshot lands.
function ClientState.RequestSync()
	local ready = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClientReady") :: RemoteEvent
	task.spawn(function()
		for _ = 1, 10 do
			ready:FireServer()
			task.wait(2)
			if ClientState.Loaded then
				return
			end
		end
	end)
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

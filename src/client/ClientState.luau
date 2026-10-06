-- ClientState: read-only mirror of the server's player state for UI and effects.
-- The server is authoritative; this module never sends anything back. It also carries the client's own predictions of a
-- touch (a gift taken, an enemy hit) so effects play on the frame of the touch, and the server's confirmation of the same
-- touch does not play them twice.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BigNum = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BigNum"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local SurgeMath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SurgeMath"))
local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

local ClientState = {
	Loaded = false,
	Currencies = {} :: { [string]: any },
	Stats = {} :: { [string]: any },
	Settings = {} :: { [string]: any },
	GiftUpgrades = {} :: { [string]: number }, -- [upgradeId] = level
	Curses = { Active = {}, NextOfferDepth = 5 } :: { [string]: any },
	Enemies = { Active = {}, NextOfferDepth = 4 } :: { [string]: any },
	Offer = nil :: { [string]: any }?, -- pending { Kind, Options, Skippable, Depth }
	Shields = 0,
	ShieldPoppedAt = -math.huge, -- os.clock() a shield last absorbed a hit (the server grants a moment of safety after)
	Trees = { Embers = {}, Shards = {} } :: { [string]: any },
	TotalGifts = BigNum.Zero,
	Offline = nil :: { Amount: any, Seconds: number }?,
	Event = nil :: { [string]: any }?, -- server-wide: { RushLeft, NextRush, GoalsDone, GoalProgress, GoalTarget, BoostLeft }
	Daily = nil :: { [string]: any }?, -- { NextDay, Streak, Quests }
	Tutorial = {} :: { [string]: boolean },
	Party = { Host = "", Members = {} } :: { [string]: any },
	PartyInvite = nil :: { From: string }?,
	AscendPeakLog = 0,
	RupturePeakLog = 0,
	Surge = SurgeMath.new(), -- mirrors the server's Surge from the same pickup times (movement speed)
	DeadUntil = 0, -- os.clock() until which the player is knocked out
	DazeUntil = 0,
	Trials = { Done = {}, ActiveId = nil } :: { [string]: any },
	Weekly = nil :: { [string]: any }?, -- { Week, Name, Curses, Board = { { Name, Score } }, Best }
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
local offerEvent = Instance.new("BindableEvent")
ClientState.OfferChanged = offerEvent.Event -- (offer or nil)
local hazardEvent = Instance.new("BindableEvent")
ClientState.HazardsChanged = hazardEvent.Event
local knockbackEvent = Instance.new("BindableEvent")
ClientState.Knockback = knockbackEvent.Event -- (Vector3 away)
local stunEvent = Instance.new("BindableEvent")
ClientState.Stunned = stunEvent.Event -- (seconds)
local toastEvent = Instance.new("BindableEvent")
ClientState.Toast = toastEvent.Event -- (text)
local deathEvent = Instance.new("BindableEvent")
ClientState.Died = deathEvent.Event -- ({ Seconds, Reason, Streak, QuotaLost, GoldLost })
local pickupEvent = Instance.new("BindableEvent")
ClientState.Pickup = pickupEvent.Event -- ({ Id, Pos, Value, Golden, Variant, Combo, Predicted })
local giftTouchedEvent = Instance.new("BindableEvent")
ClientState.GiftTouched = giftTouchedEvent.Event -- (giftId, position: Vector3, golden: boolean) on the frame you touch it

-- Gifts touched but not yet confirmed: the server's Pickup for one of these is marked Predicted (its touch effects played).
local touchedGifts: { [number]: boolean } = {}

function ClientState.TouchGift(id: number, position: Vector3, golden: boolean)
	touchedGifts[id] = true
	giftTouchedEvent:Fire(id, position, golden)
end

-- The server did not take a touched gift (it comes back on screen): forget the prediction.
function ClientState.ForgetGift(id: number)
	touchedGifts[id] = nil
end

-- An enemy touch predicted on the client: its stagger or knockback plays now, and the server's own Stun / Knockback for
-- the same hit, arriving a round trip later, is swallowed once (within Config.Contact.PredictTimeout).
local predictedAt: { [string]: number } = {}

function ClientState.PredictHit(kind: string, value)
	predictedAt[kind] = os.clock()
	if kind == "Stun" then
		stunEvent:Fire(value)
	else
		knockbackEvent:Fire(value)
	end
end

local function wasPredicted(kind: string): boolean
	local at = predictedAt[kind]
	predictedAt[kind] = nil
	return at ~= nil and os.clock() - at < Config.Contact.PredictTimeout
end
local introEvent = Instance.new("BindableEvent")
ClientState.RoundIntro = introEvent.Event -- ({ Depth, Quota, Warden, Party })
local summaryEvent = Instance.new("BindableEvent")
ClientState.RoundSummary = summaryEvent.Event -- ({ Depth, Gifts, Gold, Seconds, Collapsed, Perfect, Deaths })
local collapseEvent = Instance.new("BindableEvent")
ClientState.CollapseStarted = collapseEvent.Event -- ({ Seconds, Golden })
local slideFxEvent = Instance.new("BindableEvent")
ClientState.SlideFx = slideFxEvent.Event -- (position: Vector3, direction: Vector3, speed: number)
function ClientState.EmitSlideFx(position, direction, speed)
	slideFxEvent:Fire(position, direction, speed)
end
local offlineEvent = Instance.new("BindableEvent")
ClientState.OfflineChanged = offlineEvent.Event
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
	ClientState.Curses = state.Curses or ClientState.Curses
	ClientState.Enemies = state.Enemies or ClientState.Enemies
	ClientState.Trees = state.Trees or ClientState.Trees
	ClientState.Trials = state.Trials or ClientState.Trials
	ClientState.Tutorial = state.Tutorial or {}
	ClientState.TotalGifts = BigNum.fromString((state.Stats and state.Stats.TotalGifts) or "0;0")
	if state.OfflinePending and BigNum.sign(BigNum.fromString(state.OfflinePending)) > 0 then
		ClientState.Offline = { Amount = BigNum.fromString(state.OfflinePending), Seconds = state.OfflineSeconds or 0 }
	end
	ClientState.AscendPeakLog = (state.Stats and state.Stats.AscendPeakLog) or 0
	ClientState.RupturePeakLog = (state.Stats and state.Stats.RupturePeakLog) or 0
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

function handlers.Offer(offer)
	if type(offer) == "table" then
		ClientState.Offer = offer
		offerEvent:Fire(offer)
	end
end

function handlers.Hazards(h)
	if type(h) == "table" then
		ClientState.Curses = h.Curses or ClientState.Curses
		ClientState.Enemies = h.Enemies or ClientState.Enemies
		ClientState.Offer = nil
		hazardEvent:Fire()
		offerEvent:Fire(nil)
	end
end

function handlers.Shield(count)
	if type(count) == "number" and count < ClientState.Shields then
		ClientState.ShieldPoppedAt = os.clock()
	end
	ClientState.Shields = count
end

function handlers.Knockback(away)
	if typeof(away) == "Vector3" and not wasPredicted("Knockback") then
		knockbackEvent:Fire(away)
	end
end

function handlers.Stun(seconds)
	if type(seconds) == "number" and not wasPredicted("Stun") then
		stunEvent:Fire(math.min(seconds, 3))
	end
end

function handlers.Tree(kind, owned)
	if type(kind) == "string" and type(owned) == "table" then
		ClientState.Trees[kind] = owned
		classEvent:Fire(ClientState.Classes) -- reuse the generic "something changed" signal for menus
	end
end

function handlers.TotalGifts(raw)
	if type(raw) == "string" then
		ClientState.TotalGifts = BigNum.fromString(raw)
		if BigNum.sign(ClientState.TotalGifts) > 0 then
			ClientState.AscendPeakLog = math.max(ClientState.AscendPeakLog, BigNum.log10(ClientState.TotalGifts))
			ClientState.RupturePeakLog = math.max(ClientState.RupturePeakLog, BigNum.log10(ClientState.TotalGifts))
		end
		currencyEvent:Fire("TotalGifts", ClientState.TotalGifts)
	end
end

function handlers.Setting(key, value)
	if type(key) == "string" then
		ClientState.Settings[key] = value
		classEvent:Fire(ClientState.Classes)
	end
end

function handlers.Offline(raw, seconds)
	if type(raw) == "string" and BigNum.sign(BigNum.fromString(raw)) > 0 then
		ClientState.Offline = { Amount = BigNum.fromString(raw), Seconds = seconds }
	else
		ClientState.Offline = nil
	end
	offlineEvent:Fire(ClientState.Offline)
end

function handlers.Event(info)
	if type(info) == "table" then
		ClientState.Event = info
		classEvent:Fire(ClientState.Classes)
	end
end

function handlers.Daily(info)
	if type(info) == "table" then
		ClientState.Daily = info
		classEvent:Fire(ClientState.Classes)
	end
end

function handlers.Badge(_id, name, tokens)
	if type(name) == "string" then
		toastEvent:Fire(string.format("Badge: %s%s", name, if tokens and tokens > 0 then string.format("  (+%d Tokens)", tokens) else ""))
	end
end

function handlers.Party(info)
	if type(info) == "table" then
		ClientState.Party = info
		classEvent:Fire(ClientState.Classes)
	end
end

function handlers.PartyInvite(info)
	if type(info) == "table" and type(info.From) == "string" then
		ClientState.PartyInvite = info
		toastEvent:Fire(info.From .. " invited you to a party - press Q > Party")
		classEvent:Fire(ClientState.Classes)
	end
end

function handlers.Toast(text)
	if type(text) == "string" then
		toastEvent:Fire(text)
	end
end

function handlers.Death(info)
	if type(info) == "table" and type(info.Seconds) == "number" then
		ClientState.DeadUntil = os.clock() + info.Seconds
		SurgeMath.Reset(ClientState.Surge)
		deathEvent:Fire(info)
	end
end

function handlers.Daze(seconds)
	if type(seconds) == "number" then
		ClientState.DazeUntil = os.clock() + math.min(seconds, 10)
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
	pickupEvent:Fire(info)
end

function handlers.RoundIntro(info)
	if type(info) == "table" then
		introEvent:Fire(info)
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
	summaryEvent:Fire(info)
end

function handlers.Collapse(info)
	if type(info) == "table" then
		collapseEvent:Fire(info)
	end
end

function handlers.Weekly(info)
	if type(info) == "table" then
		ClientState.Weekly = info
		classEvent:Fire(ClientState.Classes)
	end
end

function handlers.Trial(info)
	if type(info) == "table" then
		ClientState.Trials = info
		classEvent:Fire(ClientState.Classes) -- generic "something changed" signal for menus
		if ClientState.Round then
			roundEvent:Fire(ClientState.Round)
		end
	end
end

function handlers.Meters(meters)
	if type(meters) == "table" then
		ClientState.Meters = meters
		metersEvent:Fire(meters)
	end
end

local started = false

-- Tells the server every controller has connected its handlers, so it re-sends current state (anything fired before
-- this may have been missed). Retries until the first snapshot lands.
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

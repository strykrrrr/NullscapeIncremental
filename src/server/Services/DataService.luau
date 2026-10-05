-- DataService: loads, session-locks, autosaves and replicates player data.
-- Data is locked to one server at a time so players cannot duplicate progress by server hopping.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local BigNum = require(Shared.BigNum)
local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

type Profile = {
	Data: { [string]: any },
	Key: string,
	Unsaved: boolean, -- true when DataStores are unavailable (e.g. Studio without API access)
	Released: boolean,
}

local DataService = {}

local profiles: { [Player]: Profile } = {}
local profileLoaded = Instance.new("BindableEvent")
local currencyChanged = Instance.new("BindableEvent")

DataService.ProfileLoaded = profileLoaded.Event -- (player, profile)
local clientReady = Instance.new("BindableEvent")
-- Fires once the profile is loaded AND the client has connected its handlers (see ClientReady). Services re-send their
-- current state here, because anything fired before the client connected may have been missed.
DataService.ClientReady = clientReady.Event -- (player)
local clientAsked: { [Player]: boolean } = {}
DataService.CurrencyChanged = currencyChanged.Event -- (player, currencyName, BigNum)

local JOB_ID = if game.JobId ~= "" then game.JobId else "studio-" .. HttpService:GenerateGUID(false)

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[DataService] DataStore unavailable; progress will not be saved this session:", result)
	end
end

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

-- Adds any keys present in the template but missing from saved data (new features after release).
local function reconcile(data, template)
	for key, value in template do
		if data[key] == nil then
			data[key] = deepCopy(value)
		elseif type(value) == "table" and type(data[key]) == "table" then
			reconcile(data[key], value)
		end
	end
end

-- Tries to take the session lock. Returns (acquired, savedData, errored).
local function acquire(key: string): (boolean, any, boolean)
	local acquired, data = false, nil
	local ok, err = pcall(function()
		(store :: DataStore):UpdateAsync(key, function(old)
			acquired = false
			old = old or {}
			local lock = old.Lock
			if lock and lock.JobId ~= JOB_ID and os.time() - lock.Time < Config.SessionLockTimeout then
				return nil -- another live server owns this data
			end
			acquired = true
			data = old.Data
			old.Lock = { JobId = JOB_ID, Time = os.time() }
			return old
		end)
	end)
	if not ok then
		warn("[DataService] Load attempt failed for", key, err)
		return false, nil, true
	end
	return acquired, data, false
end

local function loadProfile(player: Player): Profile?
	local key = "Player_" .. player.UserId
	local saved = nil
	local unsaved = store == nil

	if store then
		local acquired = false
		for _ = 1, Config.LoadRetries do
			local errored
			acquired, saved, errored = acquire(key)
			if acquired or not player.Parent then
				break
			end
			if errored and RunService:IsStudio() then
				unsaved = true -- Studio without API access: play on temporary data
				break
			end
			task.wait(Config.LoadRetryDelay)
		end
		if not acquired and not unsaved then
			return nil
		end
	end

	local data = Config.NewData()
	if type(saved) == "table" then
		for version = saved.Version or 1, Config.DataVersion - 1 do
			local migrate = Config.Migrations[version]
			if migrate then
				migrate(saved)
			end
		end
		reconcile(saved, data)
		data = saved
	end
	data.Version = Config.DataVersion

	return { Data = data, Key = key, Unsaved = unsaved, Released = false }
end

local function saveProfile(profile: Profile, release: boolean)
	if profile.Unsaved or not store or profile.Released then
		return
	end
	if release then
		profile.Released = true
	end
	profile.Data.LastOnline = os.time()
	local ok, err = pcall(function()
		(store :: DataStore):UpdateAsync(profile.Key, function(old)
			old = old or {}
			local lock = old.Lock
			if lock and lock.JobId ~= JOB_ID then
				return nil -- lock was taken over; never overwrite another server's session
			end
			if not release and profile.Released then
				return nil -- a release save already ran; do not re-lock
			end
			return {
				Data = profile.Data,
				Lock = if release then nil else { JobId = JOB_ID, Time = os.time() },
			}
		end)
	end)
	if not ok then
		warn("[DataService] Save failed for", profile.Key, err)
	end
end

local function snapshot(profile: Profile)
	local data = profile.Data
	return {
		Currencies = deepCopy(data.Currencies),
		Stats = deepCopy(data.Stats),
		Settings = deepCopy(data.Settings),
		GiftUpgrades = deepCopy(data.GiftUpgrades),
		Items = deepCopy(data.Items),
		Classes = deepCopy(data.Classes),
		Curses = deepCopy(data.Curses),
		Enemies = deepCopy(data.Enemies),
		Trees = deepCopy(data.Trees),
		Trials = {
			Done = deepCopy(data.Trials.Done),
			ActiveId = if data.Trials.Active then data.Trials.Active.Id else nil,
			WeeklyBest = deepCopy(data.Trials.WeeklyBest),
		},
		Tutorial = deepCopy(data.Tutorial),
		OfflinePending = data.OfflinePending,
		OfflineSeconds = data.OfflineSeconds,
	}
end

local function onPlayerAdded(player: Player)
	local profile = loadProfile(player)
	if not player.Parent then
		if profile then
			saveProfile(profile, true)
		end
		return
	end
	if not profile then
		player:Kick("Your progress is still being saved by another server. Please rejoin in a minute.")
		return
	end
	profiles[player] = profile
	StateSync:FireClient(player, "Snapshot", snapshot(profile))
	profileLoaded:Fire(player, profile)
	if clientAsked[player] then
		clientReady:Fire(player) -- the client was already waiting
	end
end

local function onPlayerRemoving(player: Player)
	clientAsked[player] = nil
	local profile = profiles[player]
	if not profile then
		return
	end
	profiles[player] = nil
	saveProfile(profile, true)
end

-- Re-sends the full snapshot (after a prestige reset, for example).
function DataService.Resync(player: Player)
	local profile = profiles[player]
	if profile then
		StateSync:FireClient(player, "Snapshot", snapshot(profile))
	end
end

function DataService.GetProfile(player: Player): Profile?
	return profiles[player]
end

function DataService.GetCurrency(player: Player, name: string)
	local profile = assert(profiles[player], "DataService: profile not loaded")
	local raw = profile.Data.Currencies[name]
	assert(raw ~= nil, "DataService: unknown currency " .. tostring(name))
	return BigNum.fromString(raw)
end

function DataService.SetCurrency(player: Player, name: string, value)
	local profile = profiles[player]
	if not profile then
		return
	end
	assert(profile.Data.Currencies[name] ~= nil, "DataService: unknown currency " .. tostring(name))
	local number = BigNum.new(value)
	local raw = BigNum.toString(number)
	profile.Data.Currencies[name] = raw
	StateSync:FireClient(player, "Currency", name, raw)
	currencyChanged:Fire(player, name, number)
end

function DataService.AddCurrency(player: Player, name: string, amount)
	if not profiles[player] then
		return
	end
	DataService.SetCurrency(player, name, BigNum.add(DataService.GetCurrency(player, name), amount))
end

local started = false

function DataService.Start()
	if started then
		return
	end
	started = true

	local ClientReadyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClientReady") :: RemoteEvent
	ClientReadyRemote.OnServerEvent:Connect(function(player)
		clientAsked[player] = true
		if profiles[player] then
			DataService.Resync(player)
			clientReady:Fire(player)
		end
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while true do
			task.wait(Config.AutosaveInterval)
			for _, profile in profiles do
				task.spawn(saveProfile, profile, false)
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for _, profile in profiles do
			pending += 1
			task.spawn(function()
				saveProfile(profile, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + Config.ShutdownSaveTimeout
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataService

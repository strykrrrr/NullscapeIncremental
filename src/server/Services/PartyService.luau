-- PartyService: party plots for up to 4 players. The host's plot and Depth are used; every member earns
-- with their own multipliers plus the party bonus. Invites expire; only the host invites; leaving is always free.

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PartyMath = require(Shared.PartyMath)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local PartyInvite = Remotes:WaitForChild("PartyInvite") :: RemoteEvent
local PartyRespond = Remotes:WaitForChild("PartyRespond") :: RemoteEvent
local PartyLeave = Remotes:WaitForChild("PartyLeave") :: RemoteEvent
local StartPrivateParty = Remotes:WaitForChild("StartPrivateParty") :: RemoteEvent

local INVITE_SECONDS = 60

local PartyService = {}

local joinGuest: ((Player, Player) -> boolean)? = nil
local removeGuest: ((Player) -> ())? = nil

-- PlotService registers how members physically join and leave a plot.
function PartyService.SetPlotHandlers(join: (Player, Player) -> boolean, leave: (Player) -> ())
	joinGuest, removeGuest = join, leave
end

local hostOf: { [Player]: Player } = {} -- member -> host (the host maps to themselves)
local members: { [Player]: { Player } } = {} -- host -> ordered members (host first)
local invites: { [Player]: { Host: Player, Expires: number } } = {} -- target -> invite

local function size(player: Player): number
	local host = hostOf[player]
	return if host then #members[host] else 1
end

function PartyService.PartySize(player: Player): number
	return size(player)
end

local function broadcast(host: Player)
	local list = members[host]
	local names = {}
	if list then
		for _, member in list do
			table.insert(names, member.Name)
		end
	end
	for _, member in list or { host } do
		StateSync:FireClient(member, "Party", { Host = host.Name, Members = names })
	end
end

local function clearParty(player: Player)
	StateSync:FireClient(player, "Party", { Host = "", Members = {} })
end

-- Pipeline source and Gold multiplier: x1.25 per extra member (1.75 at four).
EconomyService.RegisterMultProvider(function(player)
	local n = size(player)
	if n >= 2 then
		return { Party = PartyMath.BonusMult(n) }
	end
	return {}
end)
EconomyService.RegisterGoldMult(function(player)
	return PartyMath.BonusMult(size(player))
end)

local function refreshAll(host: Player)
	for _, member in members[host] or {} do
		EconomyService.Refresh(member)
	end
end

function PartyService.Leave(player: Player)
	local host = hostOf[player]
	if not host then
		return
	end
	if host == player then
		-- Host leaves: the party disbands and everyone returns to their own plot.
		local list = members[host]
		members[host] = nil
		for _, member in list do
			hostOf[member] = nil
			if member ~= host and removeGuest then
				removeGuest(member)
			end
			EconomyService.Refresh(member)
			clearParty(member)
		end
		return
	end
	local list = members[host]
	table.remove(list, table.find(list, player) :: number)
	hostOf[player] = nil
	if removeGuest then
		removeGuest(player)
	end
	EconomyService.Refresh(player)
	clearParty(player)
	if #list == 1 then
		-- A party of one is no party.
		hostOf[host], members[host] = nil, nil
		EconomyService.Refresh(host)
		clearParty(host)
	else
		refreshAll(host)
		broadcast(host)
	end
end

function PartyService.Invite(host: Player, target: Player): boolean
	if host == target or not DataService.GetProfile(target) or not DataService.GetProfile(host) then
		return false
	end
	local currentHost = hostOf[host]
	if currentHost and currentHost ~= host then
		return false -- only the host invites
	end
	if hostOf[target] or not PartyMath.CanJoin(size(host)) then
		return false
	end
	invites[target] = { Host = host, Expires = os.clock() + INVITE_SECONDS }
	StateSync:FireClient(target, "PartyInvite", { From = host.Name })
	return true
end

function PartyService.Respond(player: Player, accept: boolean): boolean
	local invite = invites[player]
	invites[player] = nil
	if not invite or not accept or os.clock() > invite.Expires then
		return false
	end
	local host = invite.Host
	if not host.Parent or hostOf[player] or not joinGuest then
		return false
	end
	if hostOf[host] == nil then
		hostOf[host] = host
		members[host] = { host }
	end
	if hostOf[host] ~= host or not PartyMath.CanJoin(#members[host]) then
		return false
	end
	if not joinGuest(host, player) then
		if #members[host] == 1 then
			hostOf[host], members[host] = nil, nil
		end
		return false
	end
	hostOf[player] = host
	table.insert(members[host], player)
	refreshAll(host)
	broadcast(host)
	return true
end

-- ===== Private party servers =====
-- The host moves the whole party to a reserved server (nobody else can join), carrying the party in TeleportData. On the new
-- server the party re-forms automatically as each member arrives, with no invites.

local pendingParties: { [number]: { [number]: boolean } } = {} -- hostUserId -> memberUserIds that should join them

local function formArrived(hostId: number)
	local host = Players:GetPlayerByUserId(hostId)
	local group = pendingParties[hostId]
	if not host or not group or not DataService.GetProfile(host) then
		return
	end
	for memberId in group do
		local member = Players:GetPlayerByUserId(memberId)
		if member and member ~= host and DataService.GetProfile(member) and not hostOf[member] then
			invites[member] = { Host = host, Expires = os.clock() + INVITE_SECONDS }
			PartyService.Respond(member, true)
		end
	end
end

-- Reads TeleportData when a player finishes loading, registers the party they belong to and tries to form it.
local function onArrived(player: Player)
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	local data = ok and joinData and joinData.TeleportData
	if type(data) ~= "table" or type(data.PartyHost) ~= "number" or type(data.Members) ~= "table" then
		return
	end
	local group = pendingParties[data.PartyHost] or {}
	pendingParties[data.PartyHost] = group
	for _, id in data.Members do
		if type(id) == "number" then
			group[id] = true
		end
	end
	formArrived(data.PartyHost)
end

-- Host only: reserve a private server and send every member there. Returns true if the teleport was requested.
function PartyService.StartPrivate(host: Player): boolean
	if hostOf[host] ~= host or not members[host] or #members[host] < 2 then
		return false
	end
	local list, ids = {}, {}
	for _, member in members[host] do
		table.insert(list, member)
		table.insert(ids, member.UserId)
	end
	local ok = pcall(function()
		local code = TeleportService:ReserveServer(game.PlaceId)
		TeleportService:TeleportToPrivateServer(game.PlaceId, code, list, nil, { PartyHost = host.UserId, Members = ids })
	end)
	if not ok then
		StateSync:FireClient(host, "Toast", "Could not start a private server (this only works in a published game)")
	end
	return ok
end

local started = false

function PartyService.Start()
	if started then
		return
	end
	started = true
	PartyInvite.OnServerEvent:Connect(function(player, targetUserId)
		if type(targetUserId) ~= "number" then
			return
		end
		local target = Players:GetPlayerByUserId(targetUserId)
		if target then
			PartyService.Invite(player, target)
		end
	end)
	PartyRespond.OnServerEvent:Connect(function(player, accept)
		PartyService.Respond(player, accept == true)
	end)
	PartyLeave.OnServerEvent:Connect(function(player)
		PartyService.Leave(player)
	end)
	DataService.ProfileLoaded:Connect(function(player)
		onArrived(player)
		-- If this is the host arriving after their guests, form the party now.
		formArrived(player.UserId)
	end)
	StartPrivateParty.OnServerEvent:Connect(function(player)
		PartyService.StartPrivate(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		PartyService.Leave(player)
		invites[player] = nil
	end)
end

return PartyService

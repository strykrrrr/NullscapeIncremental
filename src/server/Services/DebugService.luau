-- DebugService: Studio-only test commands over the DebugCommand remote (fill the quota, give Gifts or Gold, set Depth,
-- restart the round, go to the parkour test district). Does nothing outside Studio: the remote is never connected in a live game.
-- Called by Main.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local PlotState = require(script.Parent.PlotState)
local RoundService = require(script.Parent.RoundService)
local PlotService = require(script.Parent.PlotService)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local TestDistrict = require(script.Parent.TestDistrict)

local DebugService = {}

local commands = {}

function commands.FillQuota(player: Player)
	local state = PlotState.Plots[player]
	if state then
		RoundService.DebugFillQuota(state)
	end
end

function commands.Bank(player: Player)
	local state = PlotState.Plots[player]
	if state then
		RoundService.Bank(state)
	end
end

function commands.GiveGifts(player: Player, amount: unknown)
	DataService.AddCurrency(player, "Gifts", BigNum.new(if type(amount) == "number" then amount else 1e6))
end

function commands.GiveGold(player: Player)
	DataService.AddCurrency(player, "Gold", 100)
end

function commands.SetDepth(player: Player, depth: unknown)
	if type(depth) == "number" and depth >= 1 and depth == math.floor(depth) then
		EconomyService.SetDepth(player, depth)
		PlotService.Restart(player)
	end
end

function commands.TestDistrict(player: Player)
	TestDistrict.Send(player)
end

function commands.Restart(player: Player)
	PlotService.Restart(player)
end

function DebugService.Start()
	if not RunService:IsStudio() then
		return
	end
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DebugCommand") :: RemoteEvent
	remote.OnServerEvent:Connect(function(player, name, arg)
		local command = type(name) == "string" and commands[name]
		if command then
			command(player, arg)
		end
	end)
end

return DebugService

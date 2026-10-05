-- AltarService: the shrines a round may hold (roll, place, use and pay for an altar) and the False Beacons curse
-- decoys. It does not run the round or decide hits; RoundService (via PlotService) calls it when a round begins.
-- Called by PlotService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AltarLogic = require(Shared.AltarLogic)
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local CurseMath = require(Shared.CurseMath)
local VisualStyle = require(Shared.VisualStyle)
local PlotState = require(script.Parent.PlotState)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local EnemyService = require(script.Parent.EnemyService)
local PropBuilder = require(script.Parent.PropBuilder)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent

type PlotState = PlotState.State

local AltarService = {}

local rt = PlotState.Runtime

-- Shrine: from Depth 10 a round may hold one altar (25%). It is a choice; ignoring it costs nothing.
function AltarService.SpawnAltar(state: PlotState)
	local host = DataService.GetProfile(state.Player).Data
	local rng = Random.new(state.Plot.Seed + 31)
	local altar = AltarLogic.Roll(rng, state.Round.Depth, host.Curses.LastAltar or "")
	if not altar then
		return
	end
	local candidates = {}
	for _, part in state.TileParts do
		if part:GetAttribute("Solid") and part:GetAttribute("GiftSpot") then
			table.insert(candidates, part)
		end
	end
	if #candidates == 0 then
		return
	end
	local tile = candidates[rng:NextInteger(1, #candidates)]
	local shrine =
		PropBuilder.Altar(state.Model, Vector3.new(tile.Position.X, tile:GetAttribute("SurfaceY") :: number, tile.Position.Z), altar)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = Config.Altars[altar].Name
	prompt.ObjectText = Config.Altars[altar].Desc
	prompt.KeyboardKeyCode = Enum.KeyCode.G
	prompt.HoldDuration = 0.5
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 12
	prompt.Parent = shrine
	prompt.Triggered:Connect(function(who)
		if state.Members[who] and not state.AltarUsed then
			AltarService.UseAltar(state, who, altar, shrine)
		end
	end)
end

function AltarService.UseAltar(state: PlotState, player: Player, altar: string, shrine: Part)
	local data = DataService.GetProfile(player).Data
	local resolved = AltarLogic.Resolve(altar, data.Curses.LastAltar or "")
	if not resolved then
		return
	end
	local gold = DataService.GetCurrency(player, "Gold")
	local cost = AltarLogic.Cost(resolved, gold, EconomyService.GoldenValue(player), state.Round.Depth)
	if not BigNum.atLeast(gold, cost) then
		StateSync:FireClient(player, "Toast", "Not enough Gold for the " .. Config.Altars[resolved].Name)
		return
	end
	local r = rt(player)
	if resolved == "Cleansing" then
		local target = AltarLogic.CurseToCleanse(data.Curses.Active)
		if not target then
			StateSync:FireClient(player, "Toast", "No curse to cleanse")
			return
		end
		table.remove(data.Curses.Active, table.find(data.Curses.Active, target) :: number)
		StateSync:FireClient(player, "Hazards", { Curses = data.Curses, Enemies = data.Enemies })
		EconomyService.Refresh(player)
	elseif resolved == "Ward" then
		r.Shields += 1
		StateSync:FireClient(player, "Shield", r.Shields)
	elseif resolved == "Passage" then
		state.Mods.Passage = true
		StateSync:FireClient(player, "Toast", "The passage opens: golden gifts will now appear among the gifts this round")
	elseif resolved == "Greed" then
		state.Mods.GoldMult *= 3
		state.Mods.EnemySpeed *= 2
	elseif resolved == "Fortune" then
		local outcome = AltarLogic.FortuneOutcome(Random.new(os.clock() * 1000))
		if outcome == "DoubleGold" then
			state.Mods.GoldMult *= 2
		elseif outcome == "FreeShield" then
			r.Shields += 1
			StateSync:FireClient(player, "Shield", r.Shields)
		else
			EnemyService.AddEnemy(state)
		end
		StateSync:FireClient(player, "Toast", "Fortune: " .. outcome)
	end
	if BigNum.sign(cost) > 0 then
		DataService.SetCurrency(player, "Gold", BigNum.max(BigNum.sub(gold, cost), BigNum.Zero))
	end
	state.AltarUsed = true
	data.Curses.LastAltar = resolved
	shrine:Destroy()
end

-- False Beacons curse: two decoys that stun on touch.
function AltarService.SpawnFalseBeacons(state: PlotState)
	local data = DataService.GetProfile(state.Player).Data
	if not CurseMath.Has(data.Curses.Active, "FalseBeacons") then
		return
	end
	local candidates = {}
	for _, tile in state.TileParts do
		if tile:GetAttribute("Solid") and tile:GetAttribute("GiftSpot") then
			table.insert(candidates, tile)
		end
	end
	for _ = 1, math.min(2, #candidates) do
		local tile = table.remove(candidates, math.random(#candidates))
		-- It looks like the real thing, but its core is curse-plum.
		local decoy = PropBuilder.Beacon(
			state.Model,
			Vector3.new(tile.Position.X, tile:GetAttribute("SurfaceY") :: number, tile.Position.Z),
			VisualStyle.Palette.HexPlum,
			false
		)
		decoy.Name = "FalseBeacon"
		table.insert(state.Decoys, decoy)
	end
end

return AltarService

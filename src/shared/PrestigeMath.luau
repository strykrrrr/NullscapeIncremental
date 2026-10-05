-- PrestigeMath: Ignite gains, the Ember tree and the stat bonuses it grants. Pure.

local BigNum = require(script.Parent.BigNum)
local Config = require(script.Parent.Config)

local PrestigeMath = {}

local P = Config.Prestige

-- Embers gained if the player ignites now: floor((total Gifts / 1e10)^0.25).
function PrestigeMath.EmbersGain(totalGifts)
	local ratio = BigNum.div(totalGifts, P.EmberDivisor)
	if BigNum.compare(ratio, BigNum.One) < 0 then
		return BigNum.Zero
	end
	return BigNum.floor(BigNum.pow(ratio, P.EmberExponent))
end

-- Ignite is offered once it would give at least one Ember.
function PrestigeMath.CanIgnite(totalGifts): boolean
	return BigNum.compare(PrestigeMath.EmbersGain(totalGifts), BigNum.One) >= 0
end

-- Gifts x (1 + Embers)^0.75
function PrestigeMath.EmberMult(embers)
	return BigNum.pow(BigNum.add(embers, 1), P.EmberEffectExponent)
end

function PrestigeMath.BlazeCost(level: number)
	return BigNum.round(BigNum.fromLog10(math.log10(Config.Blaze.BaseCost) + level * math.log10(Config.Blaze.Scale)))
end

-- Can the node be bought? `owned` = { [nodeId] = level }.
function PrestigeMath.CanBuyNode(nodeId: string, owned, embers): (boolean, string?)
	if nodeId == Config.Blaze.Id then
		if not owned[Config.Blaze.Requires] then
			return false, "Needs Ember Echo"
		end
		return BigNum.atLeast(embers, PrestigeMath.BlazeCost(owned.Blaze or 0)), "Not enough Embers"
	end
	local node = Config.EmberTreeById[nodeId]
	if not node then
		return false, "Unknown node"
	end
	if owned[nodeId] then
		return false, "Already owned"
	end
	if node.Requires and not owned[node.Requires] then
		return false, "Needs " .. Config.EmberTreeById[node.Requires].Name
	end
	return BigNum.atLeast(embers, node.Cost), "Not enough Embers"
end

function PrestigeMath.NodeCost(nodeId: string, owned)
	if nodeId == Config.Blaze.Id then
		return PrestigeMath.BlazeCost(owned.Blaze or 0)
	end
	return BigNum.new(Config.EmberTreeById[nodeId].Cost)
end

export type Effects = {
	StartDepth: number,
	Sprites: number,
	AutoBank: boolean,
	AutoBuy: boolean,
	GoldenChanceMult: number,
	KeepItemStacks: number,
	ComboCap: number?,
	OfflineHours: number,
	GiftMult: any, -- BigNum: Kindling x Ember Echo x Blaze (Embers-dependent parts need the balance)
}

-- Aggregates every owned node. `embers` feeds Ember Echo (Gifts x Embers^0.3).
function PrestigeMath.TreeEffects(owned, embers): Effects
	local fx: Effects = {
		StartDepth = P.StartDepth,
		Sprites = 0,
		AutoBank = false,
		AutoBuy = false,
		GoldenChanceMult = 1,
		KeepItemStacks = 0,
		ComboCap = nil,
		OfflineHours = Config.Offline.BaseHours,
		GiftMult = BigNum.One,
	}
	for _, node in Config.EmberTree do
		if owned[node.Id] then
			local e = node.Effect
			fx.StartDepth = math.max(fx.StartDepth, e.StartDepth or 0)
			fx.Sprites += e.Sprites or 0
			fx.AutoBank = fx.AutoBank or e.AutoBank == true
			fx.AutoBuy = fx.AutoBuy or e.AutoBuy == true
			fx.GoldenChanceMult *= e.GoldenChanceMult or 1
			fx.KeepItemStacks = math.max(fx.KeepItemStacks, e.KeepItemStacks or 0)
			fx.ComboCap = math.max(fx.ComboCap or 0, e.ComboCap or 0)
			fx.OfflineHours = math.max(fx.OfflineHours, e.OfflineHours or 0)
			if e.GiftMult then
				fx.GiftMult = BigNum.mul(fx.GiftMult, e.GiftMult)
			end
			if e.EmberEcho and BigNum.sign(embers) > 0 then
				fx.GiftMult = BigNum.mul(fx.GiftMult, BigNum.pow(embers, e.EmberEcho))
			end
		end
	end
	local blaze = owned.Blaze or 0
	if blaze > 0 then
		fx.GiftMult = BigNum.mul(fx.GiftMult, BigNum.fromLog10(blaze * math.log10(Config.Blaze.GiftMultPerLevel)))
	end
	return fx
end

-- The saved data after an Ignite: what resets and what is kept.
-- Returns the Embers gained. Mutates `data` (a profile's Data table) and `currencies` access via the callback.
function PrestigeMath.ApplyIgnite(data, embersGained, fx: Effects)
	data.Currencies.Gifts = "0;0"
	data.Currencies.Gold = "0;0"
	data.Currencies.Embers = BigNum.toString(BigNum.add(BigNum.fromString(data.Currencies.Embers), embersGained))
	data.GiftUpgrades = {}
	-- Keepsake keeps 1 stack of every owned item.
	local kept = {}
	if fx.KeepItemStacks > 0 then
		for id, stacks in data.Items do
			if stacks > 0 then
				kept[id] = math.min(stacks, fx.KeepItemStacks)
			end
		end
	end
	data.Items = kept
	data.Curses.Active = {}
	data.Curses.NextOfferDepth = 5
	data.Enemies.Active = {}
	data.Enemies.NextOfferDepth = 4
	data.Stats.Depth = fx.StartDepth
	data.Stats.TotalGifts = "0;0"
	data.Stats.Ignites = (data.Stats.Ignites or 0) + 1
end

return PrestigeMath

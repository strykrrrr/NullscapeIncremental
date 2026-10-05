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

-- ===== Ascend (second layer) =====

-- Shards = floor((log10(total Gifts) / 300)^3). `log10Total` is the highest log10 reached since the last Ascend.
function PrestigeMath.ShardsGain(log10Total: number): number
	if log10Total <= 0 then
		return 0
	end
	return math.floor((log10Total / P.ShardLogDivisor) ^ P.ShardExponent)
end

-- Gift gain ^ (1 + 0.02 * log10(1 + Shards))
-- ===== Rupture (third layer) =====

-- Null = floor(log10(log10(total Gifts)) - 4). `log10Total` is the highest log10(total Gifts) since the last Rupture.
function PrestigeMath.NullGain(log10Total: number): number
	if log10Total <= 1 then
		return 0
	end
	return math.max(0, math.floor(math.log10(log10Total) - P.NullLogOffset))
end

-- Shard gain is raised to (1 + 0.1 * Null): Rupture feeds the layer below it.
function PrestigeMath.ShardsGainWithNull(log10Total: number, null: number): number
	local base = PrestigeMath.ShardsGain(log10Total)
	if base < 1 or null <= 0 then
		return base
	end
	return math.floor(base ^ (1 + P.NullShardPow * null))
end

-- Rupture resets everything Ascend does plus Shards and the Shard tree; Null is kept forever.
function PrestigeMath.ApplyRupture(data, nullGained: number)
	data.Currencies.Shards = "0;0"
	data.Trees.Shards = {}
	data.Currencies.Embers = "0;0"
	data.Trees.Embers = {}
	local surviving = PrestigeMath.TreeEffects(data.Trees.Embers, BigNum.Zero)
	PrestigeMath.ApplyIgnite(data, BigNum.Zero, surviving)
	data.Stats.Ignites -= 1
	data.Currencies.Null = BigNum.toString(BigNum.add(BigNum.fromString(data.Currencies.Null), nullGained))
	data.Stats.Ruptures = (data.Stats.Ruptures or 0) + 1
	data.Stats.AscendPeakLog = 0
	data.Stats.RupturePeakLog = 0
end

function PrestigeMath.ShardPow(shards): number
	return 1 + P.ShardEffectPerLog * BigNum.log10(BigNum.add(shards, 1))
end

function PrestigeMath.FractureCost(level: number)
	return BigNum.round(BigNum.fromLog10(math.log10(Config.Fracture.BaseCost) + level * math.log10(Config.Fracture.Scale)))
end

function PrestigeMath.CanBuyShardNode(nodeId: string, owned, shards): (boolean, string?)
	if nodeId == Config.Fracture.Id then
		return BigNum.atLeast(shards, PrestigeMath.FractureCost(owned.Fracture or 0)), "Not enough Shards"
	end
	local node = Config.ShardTreeById[nodeId]
	if not node then
		return false, "Unknown node"
	end
	if owned[nodeId] then
		return false, "Already owned"
	end
	if node.Requires and not owned[node.Requires] then
		return false, "Needs " .. Config.ShardTreeById[node.Requires].Name
	end
	return BigNum.atLeast(shards, node.Cost), "Not enough Shards"
end

function PrestigeMath.ShardNodeCost(nodeId: string, owned)
	if nodeId == Config.Fracture.Id then
		return PrestigeMath.FractureCost(owned.Fracture or 0)
	end
	return BigNum.new(Config.ShardTreeById[nodeId].Cost)
end

export type ShardEffects = {
	PrismGifts: boolean,
	VoidGifts: boolean,
	KeepEmberTree: boolean,
	SafeCollapse: boolean,
	AutoIgnite: boolean,
	SpriteValue: number,
	Pow: number, -- product of every exponent source: Power tier, Fracture, and the Shard effect itself
}

function PrestigeMath.ShardTreeEffects(owned, shards): ShardEffects
	local fx: ShardEffects = {
		KeepEmberTree = false,
		SafeCollapse = false,
		AutoIgnite = false,
		PrismGifts = false,
		VoidGifts = false,
		SpriteValue = Config.Sprites.ValueMult,
		Pow = 1,
	}
	local tier = 1
	for _, node in Config.ShardTree do
		if owned[node.Id] then
			local e = node.Effect
			fx.KeepEmberTree = fx.KeepEmberTree or e.KeepEmberTree == true
			fx.SafeCollapse = fx.SafeCollapse or e.SafeCollapse == true
			fx.AutoIgnite = fx.AutoIgnite or e.AutoIgnite == true
			fx.PrismGifts = fx.PrismGifts or e.PrismGifts == true
			fx.VoidGifts = fx.VoidGifts or e.VoidGifts == true
			fx.SpriteValue = math.max(fx.SpriteValue, e.SpriteValue or 0)
			tier = math.max(tier, e.Pow or 1) -- Power I/II/III replace each other
		end
	end
	fx.Pow = tier * (1 + Config.Fracture.PowPerLevel * (owned.Fracture or 0))
	if BigNum.sign(shards) > 0 then
		fx.Pow *= PrestigeMath.ShardPow(shards)
	end
	return fx
end

-- Ascend: everything Ignite resets, plus Embers (and the Ember tree unless Remembrance). Shards are gained.
-- The start Depth comes from whatever Ember tree survives the reset.
function PrestigeMath.ApplyAscend(data, shardsGained: number, fx: ShardEffects)
	if not fx.KeepEmberTree then
		data.Currencies.Embers = "0;0"
		data.Trees.Embers = {}
	end
	local surviving = PrestigeMath.TreeEffects(data.Trees.Embers, BigNum.fromString(data.Currencies.Embers))
	PrestigeMath.ApplyIgnite(data, BigNum.Zero, surviving)
	data.Stats.Ignites -= 1 -- ApplyIgnite counted this as an Ignite; an Ascend is not one
	data.Currencies.Shards = BigNum.toString(BigNum.add(BigNum.fromString(data.Currencies.Shards), shardsGained))
	data.Stats.Ascensions = (data.Stats.Ascensions or 0) + 1
	data.Stats.AscendPeakLog = 0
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
	data.Curses.NextGreaterDepth = Config.GreaterOfferEvery
	data.Enemies.Active = {}
	data.Enemies.NextOfferDepth = 5
	data.Stats.Depth = fx.StartDepth
	data.Stats.TotalGifts = "0;0"
	data.Stats.Ignites = (data.Stats.Ignites or 0) + 1
end

return PrestigeMath

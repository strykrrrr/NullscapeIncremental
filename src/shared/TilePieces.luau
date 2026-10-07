-- TilePieces: the shapes a plot is made of, as pure data. Island shapes in local coordinates (pad at the origin, top 0),
-- launcher pads and bridges between two placed pieces. It never decides WHERE an island goes or whether a plot is valid:
-- that is TileGen (placement) and TileGeometry (gaps, reachability). Called by TileGen only.
--
-- Island shapes (Config.TileGen.Shapes weights): Plus (4 arms), T (3), L (2 at a right angle), Bend (one arm that turns
-- 90 degrees at its tip) and Long (a single long platform). Spire tiers are bare pads.

local Config = require(script.Parent.Config)
local TileGeometry = require(script.Parent.TileGeometry)

local TilePieces = {}

type Piece = TileGeometry.Piece

-- Clockwise around the pad, so neighbours in this list are at right angles (L shapes, bends).
local AROUND = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }
TilePieces.Around = AROUND
local SHAPE_ORDER = { "Plus", "T", "L", "Bend", "Long" } -- fixed order keeps the weighted roll deterministic

function TilePieces.New(kind: string, style: string, x: number, z: number, sx: number, sz: number, top: number): Piece
	return {
		Key = "",
		Island = 0,
		Group = 0,
		Kind = kind,
		Style = style,
		X = x,
		Z = z,
		SizeX = sx,
		SizeZ = sz,
		TopA = top,
		TopB = top,
		Axis = "X",
		Sign = 1,
		Type = "Plain",
		Gifts = false,
		Tier = 0,
	}
end

local function rollShape(rng: Random): string
	local roll, acc = rng:NextNumber(), 0
	for _, name in SHAPE_ORDER do
		acc += Config.TileGen.Shapes[name]
		if roll < acc then
			return name
		end
	end
	return "Plus"
end

-- An arm leaving a pad of `padSize` in direction `d`, `length` long. From the ramps unlock it may be a slope; gentle
-- ramps (Config.TileGen.GiftSlopeMax) still carry gifts, steps never do (their surface is not one plane).
local function makeArm(
	rng: Random,
	depth: number,
	rollType: () -> string,
	d,
	padSize: number,
	length: number,
	width: number,
	slopes: boolean
): Piece
	local cfg = Config.TileGen
	local alongX = d[1] ~= 0
	local centre = padSize / 2 + length / 2
	local arm =
		TilePieces.New("Arm", "Flat", d[1] * centre, d[2] * centre, if alongX then length else width, if alongX then width else length, 0)
	arm.Axis, arm.Sign = if alongX then "X" else "Z", d[1] + d[2]
	arm.Type, arm.Gifts = rollType(), true
	if slopes and depth >= cfg.Unlocks.Ramps and length >= cfg.SlopeMinLength and rng:NextNumber() < cfg.SlopeChance then
		arm.Style = if rng:NextNumber() < 0.5 then "Ramp" else "Steps"
		arm.TopB = rng:NextInteger(cfg.SlopeRiseMin, cfg.SlopeRiseMax) * (if rng:NextNumber() < 0.5 then 1 else -1)
		arm.Gifts = arm.Style == "Ramp" and math.abs(arm.TopB) / length <= cfg.GiftSlopeMax
		if not arm.Gifts then
			arm.Type = "Plain"
		end
	end
	return arm
end

local function armWidth(rng: Random): number
	local cfg = Config.TileGen
	return if rng:NextNumber() < cfg.ArmWideShare then cfg.ArmWide else cfg.ArmNarrow
end

-- The second arm of a Bend: it leaves the tip of `first` at a right angle (`turn` = +1 or -1 around the pad).
local function bendArm(rng: Random, rollType: () -> string, first: Piece, k: number, turn: number): Piece
	local cfg = Config.TileGen
	local d, side = AROUND[k], AROUND[(k - 1 + turn) % 4 + 1]
	local length = rng:NextInteger(cfg.BendArmMin, cfg.BendArmMax)
	local firstWidth = if first.Axis == "X" then first.SizeZ else first.SizeX
	local firstLength = if first.Axis == "X" then first.SizeX else first.SizeZ
	-- The tip of the first arm, then step back half a width so the second arm sits on the end of the first.
	local tipX, tipZ = first.X + d[1] * (firstLength / 2 - firstWidth / 2), first.Z + d[2] * (firstLength / 2 - firstWidth / 2)
	local offset = firstWidth / 2 + length / 2
	local alongX = side[1] ~= 0
	local arm = TilePieces.New(
		"Arm",
		"Flat",
		tipX + side[1] * offset,
		tipZ + side[2] * offset,
		if alongX then length else firstWidth,
		if alongX then firstWidth else length,
		0
	)
	arm.Axis, arm.Sign = if alongX then "X" else "Z", side[1] + side[2]
	arm.Type, arm.Gifts = rollType(), true
	return arm
end

-- A random island shape in local coordinates. `rollType` rolls a tile type for each gift-carrying piece.
function TilePieces.Island(rng: Random, depth: number, rollType: () -> string): { Piece }
	local cfg = Config.TileGen
	local shape = rollShape(rng)
	if shape == "Long" then
		local length, width = rng:NextInteger(cfg.LongMin, cfg.LongMax), rng:NextInteger(cfg.PadMin, cfg.LongWidthMax)
		local alongX = rng:NextNumber() < 0.5
		local pad = TilePieces.New("Pad", "Flat", 0, 0, if alongX then length else width, if alongX then width else length, 0)
		pad.Axis, pad.Type, pad.Gifts = if alongX then "X" else "Z", rollType(), true
		return { pad }
	end
	local size = 2 * rng:NextInteger(cfg.PadMin // 2, cfg.PadMax // 2)
	local pad = TilePieces.New("Pad", "Flat", 0, 0, size, size, 0)
	pad.Type, pad.Gifts = rollType(), true
	local pieces = { pad }
	local first = rng:NextInteger(1, 4)
	local dirs = if shape == "Plus"
		then { 1, 2, 3, 4 }
		elseif shape == "T" then { first, first % 4 + 1, (first + 1) % 4 + 1 }
		elseif shape == "L" then { first, first % 4 + 1 }
		else { first }
	for _, k in dirs do
		local length = if shape == "Bend" then rng:NextInteger(cfg.BendArmMin, cfg.BendArmMax) else rng:NextInteger(cfg.ArmMin, cfg.ArmMax)
		-- A bend's elbow joins two flat arms.
		local arm = makeArm(rng, depth, rollType, AROUND[k], size, length, armWidth(rng), shape ~= "Bend")
		table.insert(pieces, arm)
		if shape == "Bend" then
			table.insert(pieces, bendArm(rng, rollType, arm, k, if rng:NextNumber() < 0.5 then 1 else -1))
		end
	end
	return pieces
end

-- A bare square pad (spire tiers).
function TilePieces.Pad(size: number, tileType: string): Piece
	local pad = TilePieces.New("Pad", "Flat", 0, 0, size, size, 0)
	pad.Type, pad.Gifts = tileType, true
	return pad
end

-- The side of the launcher pad `tile` can hold, or nil when it is too small to hold one with room to spare.
local function launcherSize(tile: Piece): number?
	local cfg = Config.TileGen
	-- LauncherSlack smaller than the tile: a 0.5 inset each side plus slack, so the pad's range is never empty.
	local size = math.min(cfg.LauncherSize, tile.SizeX - cfg.LauncherSlack, tile.SizeZ - cfg.LauncherSlack)
	-- Not a real number (NaN fails size == size): treat it as "no valid launcher", never clamp around it.
	if size ~= size or size < cfg.LauncherMin then
		return nil
	end
	return size
end

-- True when `tile` is big enough to hold a launcher pad.
function TilePieces.HoldsLauncher(tile: Piece): boolean
	return launcherSize(tile) ~= nil
end

-- A launcher pad on the edge of `lower` facing `higher`, aimed at it (Axis / Sign point the way). Returns nil when the
-- lower tile is too small to hold one with room to spare: that link cannot be made (the caller rejects the placement).
function TilePieces.Launcher(lower: Piece, higher: Piece, kind: string): Piece?
	local lx0, lx1, lz0, lz1 = TileGeometry.Bounds(lower)
	local hx0, hx1, hz0, hz1 = TileGeometry.Bounds(higher)
	local size = launcherSize(lower)
	if not size then
		return nil
	end
	local half = size / 2 + 0.5
	local ax, bx = TileGeometry.Nearest1d(lx0, lx1, hx0, hx1)
	local az, bz = TileGeometry.Nearest1d(lz0, lz1, hz0, hz1)
	local px, pz, axis, sign
	if math.abs(ax - bx) > math.abs(az - bz) then -- the other tile is along X
		px = if bx > ax then lx1 - half else lx0 + half
		pz = math.clamp(az, lz0 + half, lz1 - half)
		axis, sign = "X", if bx > ax then 1 else -1
	else
		pz = if bz > az then lz1 - half else lz0 + half
		px = math.clamp(ax, lx0 + half, lx1 - half)
		axis, sign = "Z", if bz > az then 1 else -1
	end
	local pad = TilePieces.New("Launcher", "Flat", px, pz, size, size, lower.TopA + 0.25)
	pad.Type, pad.Island, pad.Group, pad.Tier, pad.Axis, pad.Sign = kind, lower.Island, lower.Group, lower.Tier, axis, sign
	return pad
end

-- A narrow walkway across the gap between two pieces whose facing edges line up, or nil if they do not.
function TilePieces.Bridge(a: Piece, b: Piece, rail: boolean): Piece?
	local cfg = Config.TileGen
	local width = if rail then cfg.RailWidth else cfg.BridgeWidth
	local ax0, ax1, az0, az1 = TileGeometry.Bounds(a)
	local bx0, bx1, bz0, bz1 = TileGeometry.Bounds(b)
	local overlapX, overlapZ = math.min(ax1, bx1) - math.max(ax0, bx0), math.min(az1, bz1) - math.max(az0, bz0)
	local style = if rail then "Rail" else "Beam"
	local bridge
	if overlapZ >= width + 3 and overlapX < 0 and -overlapX >= cfg.BridgeMinGap and -overlapX <= cfg.BridgeMaxGap then
		local low, high = if a.X < b.X then a else b, if a.X < b.X then b else a
		local x0, x1 = low.X + low.SizeX / 2, high.X - high.SizeX / 2
		bridge = TilePieces.New("Bridge", style, (x0 + x1) / 2, (math.max(az0, bz0) + math.min(az1, bz1)) / 2, x1 - x0, width, low.TopA)
		bridge.Axis, bridge.TopB = "X", high.TopA
	elseif overlapX >= width + 3 and overlapZ < 0 and -overlapZ >= cfg.BridgeMinGap and -overlapZ <= cfg.BridgeMaxGap then
		local low, high = if a.Z < b.Z then a else b, if a.Z < b.Z then b else a
		local z0, z1 = low.Z + low.SizeZ / 2, high.Z - high.SizeZ / 2
		bridge = TilePieces.New("Bridge", style, (math.max(ax0, bx0) + math.min(ax1, bx1)) / 2, (z0 + z1) / 2, width, z1 - z0, low.TopA)
		bridge.Axis, bridge.TopB = "Z", high.TopA
	end
	if not bridge then
		return nil
	end
	local length = if bridge.Axis == "X" then bridge.SizeX else bridge.SizeZ
	if math.abs(bridge.TopB - bridge.TopA) > length * cfg.BridgeMaxSlope then
		return nil
	end
	bridge.Type = if rail then "Ice" else "Plain" -- rails are fast lanes
	bridge.Island, bridge.Group, bridge.Tier = a.Island, a.Group, a.Tier
	return bridge
end

return TilePieces

-- TileGeometry: the plot types and the questions you can ask of a laid-out plot: piece rectangles, surface height,
-- which piece is underfoot, how far a jump reaches and whether every piece can be reached from the hub and back.
-- Pure: no instances, no randomness. It does not generate layouts (that is TileGen).
-- Called by TileGen (placement and the reachability proof), PlotService (what a player stands on) and the TileGen tests.

local Config = require(script.Parent.Config)
local CharacterController = require(script.Parent.CharacterController)

local TileGeometry = {}

export type Piece = {
	Key: string,
	Island: number,
	Group: number, -- islands built as one structure share it (a spire's tiers); otherwise the island number
	Kind: string, -- Hub | Pad | Arm | Launcher | Bridge
	Style: string, -- Flat | Ramp | Steps | Beam | Rail
	X: number,
	Z: number,
	SizeX: number,
	SizeZ: number,
	TopA: number, -- surface height at the start of the piece (its near end for slopes)
	TopB: number, -- surface height at the far end (same as TopA when flat)
	Axis: string, -- "X" or "Z": the way a slope runs (for a launcher: the way it points)
	Sign: number, -- +1 or -1: which way along Axis the surface goes from TopA to TopB (launcher: points)
	Type: string, -- tile type (Plain, Rich, Brittle, Ice, Gilded, Bounce, Lift)
	Gifts: boolean, -- gifts, enemies and altars may stand here
	Tier: number,
}
export type Plot = {
	Seed: number,
	Depth: number,
	Tiers: number,
	Pieces: { Piece },
	Hub: Piece,
	Links: { { string } }, -- { parentKey, childKey }: the planned jump that joins each island to the plot
	Spires: { { Base: string, X: number, Z: number, Top: number } }, -- each spire's base tier and core line (for its column)
	Radius: number, -- furthest any piece corner is from the hub
	Removed: number, -- islands the reachability check had to drop (always 0 in practice; tests assert it)
}

-- ===== Rectangles =====

-- The rectangle of a piece as (x0, x1, z0, z1).
function TileGeometry.Bounds(p): (number, number, number, number)
	return p.X - p.SizeX / 2, p.X + p.SizeX / 2, p.Z - p.SizeZ / 2, p.Z + p.SizeZ / 2
end

-- Nearest points of two 1D intervals (the middle of the overlap when they overlap).
function TileGeometry.Nearest1d(a0: number, a1: number, b0: number, b1: number): (number, number)
	if a1 < b0 then
		return a1, b0
	elseif b1 < a0 then
		return a0, b1
	end
	local mid = (math.max(a0, b0) + math.min(a1, b1)) / 2
	return mid, mid
end

-- Distance between the rectangles of two pieces (0 when they touch or overlap).
function TileGeometry.GapBetween(a: Piece, b: Piece): number
	local ax0, ax1, az0, az1 = TileGeometry.Bounds(a)
	local bx0, bx1, bz0, bz1 = TileGeometry.Bounds(b)
	local dx = math.max(0, bx0 - ax1, ax0 - bx1)
	local dz = math.max(0, bz0 - az1, az0 - bz1)
	return math.sqrt(dx * dx + dz * dz)
end

-- How long two pieces lie side by side: when they are apart along one axis only, the length their facing edges overlap
-- along the other; 0 when they are apart diagonally or overlap.
function TileGeometry.SideOverlap(a: Piece, b: Piece): number
	local ax0, ax1, az0, az1 = TileGeometry.Bounds(a)
	local bx0, bx1, bz0, bz1 = TileGeometry.Bounds(b)
	local overlapX, overlapZ = math.min(ax1, bx1) - math.max(ax0, bx0), math.min(az1, bz1) - math.max(az0, bz0)
	if overlapX > 0 and overlapZ <= 0 then
		return overlapX
	elseif overlapZ > 0 and overlapX <= 0 then
		return overlapZ
	end
	return 0
end

-- Surface height of a piece at a point (flat pieces are constant; slopes run from TopA to TopB along their axis).
function TileGeometry.SurfaceY(p: Piece, x: number, z: number): number
	if p.TopA == p.TopB then
		return p.TopA
	end
	local along, size = if p.Axis == "X" then x - p.X else z - p.Z, if p.Axis == "X" then p.SizeX else p.SizeZ
	local t = math.clamp((along * p.Sign + size / 2) / size, 0, 1)
	return p.TopA + (p.TopB - p.TopA) * t
end

-- The piece under (x, z) whose surface is at most `maxSurface`, the highest such one. `isSolid` skips fallen pieces.
function TileGeometry.PieceAt(plot: Plot, x: number, z: number, maxSurface: number, isSolid: ((Piece) -> boolean)?): (Piece?, number?)
	local best, bestY = nil, nil
	for _, p in plot.Pieces do
		local x0, x1, z0, z1 = TileGeometry.Bounds(p)
		if x >= x0 and x <= x1 and z >= z0 and z <= z1 and (not isSolid or isSolid(p)) then
			local y = TileGeometry.SurfaceY(p, x, z)
			if y <= maxSurface and (not bestY or y > bestY) then
				best, bestY = p, y
			end
		end
	end
	return best, bestY
end

-- ===== Reachability (movement numbers come from Config) =====

-- Launch speed of a launcher tile type (Bounce, Lift), or nil for anything you jump from.
function TileGeometry.LaunchSpeed(tileType: string?): number?
	if tileType == "Bounce" then
		return Config.Gifts.BounceVelocity
	elseif tileType == "Lift" then
		return Config.Vertical.PadVelocity
	end
	return nil
end

-- How far you travel horizontally while a jump (or launch) takes you from a surface to one `rise` higher, at base speed.
-- Negative when the surface is out of reach.
function TileGeometry.JumpReach(rise: number, launchSpeed: number?): number
	local params = CharacterController.DefaultParams()
	local v = math.max(params.JumpSpeed, launchSpeed or 0)
	local disc = v * v - 2 * params.Gravity * rise
	if disc < 0 then
		return -1
	end
	return Config.Movement.MaxSpeed * (v + math.sqrt(disc)) / params.Gravity * Config.TileGen.ReachMargin
end

local function canHop(p: Piece, q: Piece): boolean
	local px0, px1, pz0, pz1 = TileGeometry.Bounds(p)
	local qx0, qx1, qz0, qz1 = TileGeometry.Bounds(q)
	local ax, bx = TileGeometry.Nearest1d(px0, px1, qx0, qx1)
	local az, bz = TileGeometry.Nearest1d(pz0, pz1, qz0, qz1)
	local d = math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
	local rise = TileGeometry.SurfaceY(q, bx, bz) - TileGeometry.SurfaceY(p, ax, az)
	return TileGeometry.JumpReach(rise, TileGeometry.LaunchSpeed(p.Type)) >= d
end

-- Returns (ok, keys of pieces that cannot be reached from the hub or cannot get back to it).
function TileGeometry.Reachability(plot: Plot): (boolean, { string })
	local pieces = plot.Pieces
	local n = #pieces
	local forward, backward = {}, {}
	for i = 1, n do
		forward[i], backward[i] = {}, {}
	end
	for i = 1, n do
		for j = 1, n do
			if i ~= j and canHop(pieces[i], pieces[j]) then
				table.insert(forward[i], j)
				table.insert(backward[j], i)
			end
		end
	end
	local function flood(adjacent): { [number]: boolean }
		local seen, queue, head = { [1] = true }, { 1 }, 1
		while head <= #queue do
			local cur = queue[head]
			head += 1
			for _, nxt in adjacent[cur] do
				if not seen[nxt] then
					seen[nxt] = true
					table.insert(queue, nxt)
				end
			end
		end
		return seen
	end
	local out, back = flood(forward), flood(backward)
	local bad = {}
	for i = 1, n do
		if not out[i] or not back[i] then
			table.insert(bad, pieces[i].Key)
		end
	end
	return #bad == 0, bad
end

return TileGeometry

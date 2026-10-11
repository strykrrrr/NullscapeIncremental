-- DistrictGen: seeded rooftop districts (docs/REWORK.md, "The run"), pure data so every layout is tested. A district is a
-- route of rooftops that zigzags across the city: it runs along +X and turns 90 degrees toward one side (+Z or -Z, fixed
-- per district) and back, so roofs never overlap. Roofs are joined by links that each want a move (Jump, WallRun across
-- a gap beside a wall, Drop, Climb onto a higher roof); a Jump or Drop may turn the route, leaving off the roof's side.
-- Roofs carry vault obstacles and Sparks; the dive edge is the last roof's far end; the Hush erases roofs from the start,
-- chasing you to the edge. Coordinates are district-local studs, first roof top at y = 0. Numbers in Config.District.
-- Called by the run service (P2) and tests.

local Config = require(script.Parent.Config)

local DistrictGen = {}

local cfg = Config.District

export type Box = { Kind: string, Roof: number, Center: { number }, Size: { number }, Dir: { number }? }
export type Spark = { Pos: { number }, Route: string }
export type Link = { Kind: string, From: number, To: number, Gap: number, Rise: number, Turn: boolean }
export type District = {
	Seed: number,
	Roofs: { Box },
	Pieces: { Box }, -- roofs, walls and vaults
	Links: { Link },
	Sparks: { Spark },
	Start: { number },
	Exit: { X: number, Y: number, Z: number, Width: number, Dir: { number } },
	CollapseOrder: { number }, -- roof indices, first erased first
}

-- A tiny deterministic generator (no Roblox Random, so tests run anywhere).
local function rng(seed: number): () -> number
	local state = (seed * 2654435761 + 12345) % 4294967296
	return function()
		state = (state * 1664525 + 1013904223) % 4294967296
		return state / 4294967296
	end
end

local function between(rand: () -> number, range: { number }): number
	return range[1] + rand() * (range[2] - range[1])
end

local function pickLink(rand: () -> number): string
	local total = 0
	for _, def in cfg.Links do
		total += def.Weight
	end
	local roll = rand() * total
	for _, name in { "Jump", "WallRun", "Drop", "Climb" } do -- fixed order: deterministic
		roll -= cfg.Links[name].Weight
		if roll <= 0 then
			return name
		end
	end
	return "Jump"
end

-- ===== Roof geometry in its own frame: `dir` is the run direction (unit X or Z), `across` points left of it =====

type Frame = { Entry: { number }, Dir: { number }, Length: number, Width: number, Top: number }

local function along(f: Frame, t: number, side: number): (number, number)
	-- A point `t` studs along the roof from its entry, `side` studs across (positive = +across).
	local ax, az = -f.Dir[2], f.Dir[1]
	return f.Entry[1] + f.Dir[1] * t + ax * side, f.Entry[2] + f.Dir[2] * t + az * side
end

local function boxFrom(
	f: Frame,
	kind: string,
	roof: number,
	t0: number,
	t1: number,
	side0: number,
	side1: number,
	y0: number,
	y1: number
): Box
	local x0, z0 = along(f, t0, side0)
	local x1, z1 = along(f, t1, side1)
	return {
		Kind = kind,
		Roof = roof,
		Center = { (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2 },
		Size = { math.abs(x1 - x0), y1 - y0, math.abs(z1 - z0) },
		Dir = f.Dir,
	}
end

local function roofBox(f: Frame, index: number): Box
	return boxFrom(f, "Roof", index, 0, f.Length, -f.Width / 2, f.Width / 2, f.Top - cfg.BuildingDepth, f.Top)
end

-- Vault obstacles across a roof, kept clear of its ends and each other. Returns their distances along the roof.
local function placeVaults(rand: () -> number, f: Frame, roof: number, pieces: { Box }): { number }
	local ts = {}
	local count = math.floor(between(rand, { cfg.Vaults[1], cfg.Vaults[2] + 0.999 }))
	local usable = f.Length - 2 * cfg.VaultClearance
	if usable <= 0 then
		return ts
	end
	for _ = 1, count do
		local t = cfg.VaultClearance + rand() * usable
		local clear = true
		for _, other in ts do
			if math.abs(other - t) < cfg.VaultClearance then
				clear = false
			end
		end
		if clear then
			local height = between(rand, cfg.VaultHeight)
			local half = cfg.VaultThickness / 2
			table.insert(ts, t)
			table.insert(pieces, boxFrom(f, "Vault", roof, t - half, t + half, -f.Width / 2, f.Width / 2, f.Top, f.Top + height))
		end
	end
	return ts
end

-- Sparks along a roof's centre line, skipping the spots right at a vault (you are mid-air there).
local function roofSparks(f: Frame, vaultTs: { number }, sparks: { Spark })
	local t = cfg.SparkSpacing / 2
	while t < f.Length do
		local nearVault = false
		for _, vt in vaultTs do
			if math.abs(vt - t) < 1.5 then
				nearVault = true
			end
		end
		if not nearVault then
			local x, z = along(f, t, 0)
			table.insert(sparks, { Pos = { x, f.Top + cfg.SparkLift, z }, Route = "Main" })
		end
		t += cfg.SparkSpacing
	end
end

-- The wall beside a straight wall-run gap, on the roofs' `across` side, overlapping both. Sparks run along it.
local function wallRunWall(link: Link, from: Frame, to: Frame, pieces: { Box }, sparks: { Spark })
	local def = cfg.Links.WallRun
	local edge = math.max(from.Width, to.Width) / 2
	local base = math.min(from.Top, to.Top)
	local wallFrame: Frame = { Entry = from.Entry, Dir = from.Dir, Length = 0, Width = 0, Top = base }
	local t0 = from.Length - def.WallOverlap
	local t1 = from.Length + link.Gap + def.WallOverlap
	pieces[#pieces + 1] = boxFrom(wallFrame, "Wall", link.From, t0, t1, edge, edge + def.WallThickness, base - 4, base + def.WallHeight)
	local t = from.Length + 2
	while t < from.Length + link.Gap - 1 do
		local x, z = along(wallFrame, t, edge - 2.5)
		table.insert(sparks, { Pos = { x, base + 4, z }, Route = "WallRun" })
		t += cfg.SparkSpacing
	end
end

local function linkSpark(link: Link, from: Frame, to: Frame, sparks: { Spark })
	if link.Kind ~= "Jump" and link.Kind ~= "Drop" then
		return
	end
	-- Halfway between the two entry/exit points, a little above the higher roof (Jump) or partway down (Drop).
	local fx, fz = along(to, -link.Gap / 2, 0)
	local y = if link.Kind == "Jump" then math.max(from.Top, to.Top) + cfg.SparkLift + 3 else (from.Top + to.Top) / 2
	table.insert(sparks, { Pos = { fx, y, fz }, Route = "Air" })
end

-- Where the next roof starts after `from`, given the link: straight on (with a small sideways drift) or turned 90
-- degrees, leaving off `from`'s side near its far end.
local function nextFrame(rand: () -> number, from: Frame, link: Link, turnSign: number): Frame
	local length, width = between(rand, cfg.RoofLength), between(rand, cfg.RoofWidth)
	if link.Kind == "WallRun" then
		width = from.Width -- the wall lines up with both roofs' edges
	end
	local top = from.Top + link.Rise
	if not link.Turn then
		local drift = if link.Kind == "WallRun" then 0 else (rand() * 2 - 1) * cfg.Drift
		local x, z = along(from, from.Length + link.Gap, drift)
		return { Entry = { x, z }, Dir = from.Dir, Length = length, Width = width, Top = top }
	end
	-- Turning: new direction is the side the district bends to (+Z / -Z) when running along X, or back to +X.
	local dir = if from.Dir[1] ~= 0 then { 0, turnSign } else { 1, 0 }
	local inset = math.min(from.Length - width / 2, cfg.TurnInset + width / 2)
	local cx, cz = along(from, from.Length - math.max(width / 2, inset), 0) -- the new centre line crosses here
	-- Step out from `from`'s centre line to its side edge, then across the gap.
	local reach = from.Width / 2 + link.Gap
	local x, z = cx + dir[1] * reach, cz + dir[2] * reach
	return { Entry = { x, z }, Dir = dir, Length = length, Width = width, Top = top }
end

function DistrictGen.Generate(seed: number, tier: number?): District
	local rand = rng(seed)
	local count =
		math.min(cfg.MaxRoofs, math.floor(between(rand, { cfg.Roofs[1], cfg.Roofs[2] + 0.999 }) + cfg.RoofsPerTier * ((tier or 1) - 1)))
	local turnSign = if rand() < 0.5 then 1 else -1
	local frames: { Frame } = {}
	local roofs, pieces, links, sparks = {}, {}, {}, {}
	for i = 1, count do
		local frame: Frame
		if i == 1 then
			frame =
				{ Entry = { 0, 0 }, Dir = { 1, 0 }, Length = between(rand, cfg.RoofLength), Width = between(rand, cfg.RoofWidth), Top = 0 }
		else
			local kind = pickLink(rand)
			local def = cfg.Links[kind]
			local canTurn = kind == "Jump" or kind == "Drop"
			local link: Link = {
				Kind = kind,
				From = i - 1,
				To = i,
				Gap = between(rand, def.Gap),
				Rise = between(rand, def.Rise),
				Turn = canTurn and rand() < cfg.TurnChance,
			}
			frame = nextFrame(rand, frames[i - 1], link, turnSign)
			table.insert(links, link)
			if kind == "WallRun" then
				wallRunWall(link, frames[i - 1], frame, pieces, sparks)
			else
				linkSpark(link, frames[i - 1], frame, sparks)
			end
		end
		frames[i] = frame
		roofs[i] = roofBox(frame, i)
		table.insert(pieces, roofs[i])
		roofSparks(frame, placeVaults(rand, frame, i, pieces), sparks)
	end
	local first, last = frames[1], frames[count]
	local sx, sz = along(first, 4, 0)
	local ex, ez = along(last, last.Length, 0)
	local order = {}
	for i = 1, count do
		order[i] = i
	end
	return {
		Seed = seed,
		Roofs = roofs,
		Pieces = pieces,
		Links = links,
		Sparks = sparks,
		Start = { sx, first.Top, sz },
		Exit = { X = ex, Y = last.Top, Z = ez, Width = last.Width, Dir = last.Dir },
		CollapseOrder = order,
	}
end

return DistrictGen

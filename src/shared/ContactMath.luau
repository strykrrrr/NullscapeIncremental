-- ContactMath: what counts as touching a gift, a pad or an enemy, as pure rules shared by the client (which sees the touch
-- first and acts on that frame) and the server (which checks the request against the recent path it saw the player take,
-- so lag never turns a real touch into a miss). No instances: positions are plain numbers.
-- Called by CollectController, MovementController, EnemyContactController (client) and GiftService, EnemyService,
-- PlayerHazardService (server).

local Config = require(script.Parent.Config)

local ContactMath = {}

-- A player's recent positions, oldest first: { { t, x, y, z }, ... }.
export type Trail = { { number } }

-- Adds a position sampled at time `t` and drops samples older than Config.Contact.LagWindow. A jump further than any real
-- movement (a teleport or respawn) starts a new trail, so no path runs across the plot between the two places.
function ContactMath.Record(trail: Trail, t: number, x: number, y: number, z: number)
	local last = trail[#trail]
	if last then
		local dx, dy, dz = x - last[2], y - last[3], z - last[4]
		if dx * dx + dy * dy + dz * dz > Config.Contact.TeleportGap * Config.Contact.TeleportGap then
			table.clear(trail)
		end
	end
	table.insert(trail, { t, x, y, z })
	local cutoff = t - Config.Contact.LagWindow
	while #trail > 1 and trail[1][1] < cutoff do
		table.remove(trail, 1)
	end
end

-- Distance from point (px, py, pz) to the segment a-b.
local function segmentDistance(a: { number }, b: { number }, px: number, py: number, pz: number): number
	local dx, dy, dz = b[2] - a[2], b[3] - a[3], b[4] - a[4]
	local lengthSq = dx * dx + dy * dy + dz * dz
	local s = 0
	if lengthSq > 1e-9 then
		s = math.clamp(((px - a[2]) * dx + (py - a[3]) * dy + (pz - a[4]) * dz) / lengthSq, 0, 1)
	end
	local cx, cy, cz = a[2] + dx * s - px, a[3] + dy * s - py, a[4] + dz * s - pz
	return math.sqrt(cx * cx + cy * cy + cz * cz)
end

-- How close the path through `trail` and then the current position `now` ({ t, x, y, z }) came to the point (px, py, pz).
-- A step longer than TeleportGap (a teleport since the last sample) is not a path: only its ends count.
function ContactMath.PathDistance(trail: Trail, now: { number }, px: number, py: number, pz: number): number
	local gap = Config.Contact.TeleportGap
	local best = segmentDistance(now, now, px, py, pz)
	for i, sample in trail do
		local nextSample = trail[i + 1] or now
		local dx, dy, dz = nextSample[2] - sample[2], nextSample[3] - sample[3], nextSample[4] - sample[4]
		local to = if dx * dx + dy * dy + dz * dz > gap * gap then sample else nextSample
		best = math.min(best, segmentDistance(sample, to, px, py, pz))
	end
	return best
end

-- Whether a gift can be taken now. Golden gifts held at risk only count during the collapse; golden gifts that pay at once
-- (rare spawns, Golden Rush) count any time.
function ContactMath.GiftCollectable(golden: boolean, instant: boolean, phase: string?): boolean
	return not golden or instant or phase == "Collapsing"
end

-- A state seen on the server (`on` now, or last true at `lastAt`) still counts for Config.Contact.StateGrace seconds, so a
-- slide or jump the client saw at the touch is not lost to the server seeing it a little earlier or later.
function ContactMath.Recently(on: boolean, lastAt: number, now: number): boolean
	return on or now - lastAt <= Config.Contact.StateGrace
end

-- What to do with a gift claim first seen at `firstAt`: "accept" once the path is within reach, "wait" while it is too far
-- but younger than Config.Contact.PendingWindow (the server's position may still be catching up), then "refuse".
function ContactMath.ClaimVerdict(inReach: boolean, firstAt: number, now: number): string
	if inReach then
		return "accept"
	end
	return if now - firstAt < Config.Contact.PendingWindow then "wait" else "refuse"
end

-- Upward speed a pad launches you with, or nil when the tile is not a pad.
function ContactMath.PadLaunch(tileType: string?): number?
	if tileType == "Bounce" then
		return Config.Gifts.BounceVelocity
	elseif tileType == "Lift" then
		return Config.Vertical.PadVelocity
	end
	return nil
end

-- An enemy's hit radius: a little smaller than its art (Config.Contact.EnemyHitboxScale).
function ContactMath.HitRadius(enemyId: string): number
	return Config.Enemies[enemyId].Radius * Config.Contact.EnemyHitboxScale
end

-- Whether touching an enemy in this `State` attribute hurts. Wisps and Echoes always do, a Mine once armed, a Hopper or
-- Blinker only as it acts (the landing or arrival). Sentries hurt by their bolts and Hollows rot tiles: never on touch.
function ContactMath.TouchHurts(enemyId: string, state: string?): boolean
	if enemyId == "Wisp" or enemyId == "Echo" then
		return true
	elseif enemyId == "Mine" then
		return state == "Armed"
	elseif enemyId == "Hopper" or enemyId == "Blinker" then
		return state == "Act"
	end
	return false
end

-- Whether a player at offset (dx, dy, dz) from an enemy is touching it, with `slack` extra studs of reach.
function ContactMath.Touching(enemyId: string, dx: number, dy: number, dz: number, slack: number): boolean
	local radius = ContactMath.HitRadius(enemyId) + slack
	return dx * dx + dz * dz <= radius * radius and math.abs(dy) < Config.Contact.EnemyHeight + slack
end

return ContactMath

-- ContactMath: what counts as touching a gift or a pad, as pure rules shared by the client (which sees the touch first and
-- acts on that frame) and the server (which checks the request against the recent path it saw the player take, so lag never
-- turns a real touch into a miss). No instances: positions are plain numbers.
-- Called by CollectController, MovementController (client) and GiftService, HazardService (server).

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

-- Whether a gift can be taken now: golden gifts only appear at the collapse and only count while it lasts.
function ContactMath.GiftCollectable(golden: boolean, phase: string?): boolean
	if golden then
		return phase == "Collapsing"
	end
	return phase == "Gathering" or phase == "Collapsing"
end

-- Whether a touch `distance` studs from the gift (along the server's path) is close enough for a pickup reach `radius`.
function ContactMath.WithinReach(distance: number, radius: number): boolean
	return distance <= radius + Config.Collect.Slack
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

return ContactMath

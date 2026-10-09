-- EnemyLogic: pure enemy rules and small state machines. Services own the parts; this owns the decisions.
-- States: Idle -> Telegraph -> Act -> Cooldown (telegraphs are what make hits feel fair).

local Config = require(script.Parent.Config)

local EnemyLogic = {}

local S = Config.EnemyScaling

function EnemyLogic.Available(depth: number): { string }
	local out = {}
	for _, id in Config.EnemyOrder do
		if depth >= Config.Enemies[id].UnlockDepth then
			table.insert(out, id)
		end
	end
	return out
end

-- +1% speed per Depth, capped at +100%.
function EnemyLogic.SpeedMult(depth: number): number
	return 1 + math.min(S.SpeedMax, S.SpeedPerDepth * depth)
end

-- 1 + Depth/15 enemies, capped at 6 per plot. Curses may add `extra` beyond the cap; `countMult` scales (Hungry Void).
function EnemyLogic.Count(depth: number, extra: number?, countMult: number?): number
	local base = math.min(S.MaxCount, 1 + math.floor(depth / S.DepthPerExtra))
	return math.floor(base * (countMult or 1) + 0.5) + (extra or 0)
end

-- Small plots hold fewer enemies: one per `IslandsPerEnemy` islands (at least one).
function EnemyLogic.PlotCap(islands: number): number
	return math.max(1, math.ceil(islands / S.IslandsPerEnemy))
end

-- Which tiles an enemy may spawn on, given each tile's horizontal distance from the spawn hub: only tiles at least
-- `SpawnSafeRadius` away. If none is that far (a tiny plot), the farthest tiles are used so a round still has enemies.
function EnemyLogic.SpawnPool(distances: { number }): { number }
	local pool, farthest, best = {}, {}, -1
	for i, d in distances do
		if d >= S.SpawnSafeRadius then
			table.insert(pool, i)
		end
		if d > best + 1e-6 then
			farthest, best = { i }, d
		elseif math.abs(d - best) <= 1e-6 then
			table.insert(farthest, i)
		end
	end
	return if #pool > 0 then pool else farthest
end

-- Keeps a moving enemy out of the spawn hub: a point inside `radius` of the hub centre is pushed out to its edge.
function EnemyLogic.KeepOut(x: number, z: number, hubX: number, hubZ: number, radius: number): (number, number)
	local dx, dz = x - hubX, z - hubZ
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist >= radius then
		return x, z
	elseif dist < 1e-6 then
		return hubX + radius, hubZ
	end
	return hubX + dx / dist * radius, hubZ + dz / dist * radius
end

-- x1.1 per active enemy type while banking.
function EnemyLogic.SurvivorMult(activeTypes: number): number
	return S.SurvivorPerType ^ activeTypes
end

export type Outcome = { Combo: boolean, Knockback: boolean, Respawn: boolean, LoseCollapseGold: boolean, TileRot: boolean }

-- What a hit does. Falling and heavy hits cost the current collapse's Gold; light hits only break combo.
function EnemyLogic.Hit(enemyId: string, collapsing: boolean): Outcome
	local kind = Config.Enemies[enemyId].Hit
	return {
		Combo = kind == "Combo" or kind == "Respawn",
		Knockback = kind == "Knockback",
		Respawn = kind == "Respawn",
		LoseCollapseGold = kind == "Respawn" and collapsing,
		TileRot = kind == "Tiles", -- Hollow hurts tiles, never the player
	}
end

function EnemyLogic.InRange(dx: number, dz: number, radius: number): boolean
	return dx * dx + dz * dz <= radius * radius
end

-- Wisp: drifts toward the nearest player. Returns the new position.
function EnemyLogic.WispStep(x: number, z: number, tx: number, tz: number, speed: number, dt: number): (number, number)
	local dx, dz = tx - x, tz - z
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist < 1e-6 then
		return x, z
	end
	local step = math.min(dist, speed * dt)
	return x + dx / dist * step, z + dz / dist * step
end

-- Mine: static, arms after ArmTime seconds so spawning on a player is not an instant hit.
function EnemyLogic.MineArmed(age: number): boolean
	return age >= Config.Enemies.Mine.ArmTime
end

-- Generic Idle -> Telegraph -> Act -> Cooldown machine. `def` = { Telegraph, Act, Cooldown } seconds.
export type Machine = { State: string, Time: number, Def: { Telegraph: number, Act: number, Cooldown: number } }

function EnemyLogic.NewMachine(def): Machine
	return { State = "Idle", Time = 0, Def = def }
end

-- Advances the machine. Idle waits for `trigger`. Returns the new state if it changed, else nil.
function EnemyLogic.Update(m: Machine, dt: number, trigger: boolean): string?
	m.Time += dt
	local next
	if m.State == "Idle" then
		if trigger then
			next = "Telegraph"
		end
	elseif m.State == "Telegraph" and m.Time >= m.Def.Telegraph then
		next = "Act"
	elseif m.State == "Act" and m.Time >= m.Def.Act then
		next = "Cooldown"
	elseif m.State == "Cooldown" and m.Time >= m.Def.Cooldown then
		next = "Idle"
	end
	if next then
		m.State, m.Time = next, 0
	end
	return next
end

-- Echo: records the player's path and replays it `delay` seconds behind.
export type Recorder = { Samples: { { T: number, X: number, Z: number } }, Delay: number }

function EnemyLogic.NewRecorder(delay: number): Recorder
	return { Samples = {}, Delay = delay }
end

function EnemyLogic.Record(r: Recorder, t: number, x: number, z: number)
	table.insert(r.Samples, { T = t, X = x, Z = z })
	-- Drop samples older than we can ever replay.
	while #r.Samples > 2 and r.Samples[2].T < t - r.Delay - 1 do
		table.remove(r.Samples, 1)
	end
end

-- Position the player had `Delay` seconds before `t`, or nil if not enough history yet.
function EnemyLogic.Replay(r: Recorder, t: number): (number?, number?)
	local target = t - r.Delay
	local samples = r.Samples
	if #samples == 0 or samples[1].T > target then
		return nil, nil
	end
	for i = #samples, 1, -1 do
		if samples[i].T <= target then
			local a, b = samples[i], samples[i + 1]
			if not b then
				return a.X, a.Z
			end
			local f = (target - a.T) / math.max(1e-6, b.T - a.T)
			return a.X + (b.X - a.X) * f, a.Z + (b.Z - a.Z) * f
		end
	end
	return nil, nil
end

return EnemyLogic

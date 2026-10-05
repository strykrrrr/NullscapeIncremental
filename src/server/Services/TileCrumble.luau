-- TileCrumble: every tile that breaks goes through here, so every break is announced first. A crumbling tile is tagged
-- (Crumbling + CrumbleSeconds) the moment its countdown starts; the client shakes it, flashes it red and marks it with
-- a "!" for exactly that long, then it drops. Nothing falls without warning.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local TileCrumble = {}

-- Starts the warning on a tile (idempotent). `seconds` is how long until it falls.
function TileCrumble.Warn(part: Instance, seconds: number)
	if part:GetAttribute("Crumbling") then
		return
	end
	part:SetAttribute("CrumbleSeconds", math.max(Config.TileWarning.MinSeconds, seconds))
	part:SetAttribute("Crumbling", true)
end

-- Makes the tile fall now: it stops being floor, goes physical and is removed a few seconds later.
function TileCrumble.Drop(part: BasePart)
	if part.Parent and part:GetAttribute("Solid") then
		part:SetAttribute("Solid", false)
		part:SetAttribute("Crumbling", true) -- anything that falls was announced, even if only an instant before
		part.Anchored = false
		task.delay(4, function()
			part:Destroy()
		end)
	end
end

-- Warns, waits `seconds`, then drops. `stillValid` lets a caller cancel (the round ended, the tile is gone).
function TileCrumble.Crumble(part: BasePart, seconds: number, stillValid: (() -> boolean)?)
	if not part.Parent or not part:GetAttribute("Solid") or part:GetAttribute("Crumbling") then
		return
	end
	TileCrumble.Warn(part, seconds)
	task.delay(math.max(Config.TileWarning.MinSeconds, seconds), function()
		if not stillValid or stillValid() then
			TileCrumble.Drop(part)
		end
	end)
end

return TileCrumble

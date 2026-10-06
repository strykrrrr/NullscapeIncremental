-- EnemyContactController: an enemy hits you on the frame you touch it. Each frame it checks the enemies on your plot
-- (parts with an `Enemy` attribute) with the same rule the server uses (ContactMath: slightly smaller hitboxes, only while
-- the enemy's touch hurts) and reports a touch at once through EnemyContact. The stagger or knockback plays straight away;
-- the server re-checks the touch and applies the real outcome (shields, knock-outs, lost progress).
-- A report can only ever hurt the player who sends it; the server's own distance check still catches unreported hits.
-- Never decides damage. Started by ClientMain.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ContactMath = require(Shared.ContactMath)
local EnemyLogic = require(Shared.EnemyLogic)
local ClientState = require(script.Parent.ClientState)
local PlotLocator = require(script.Parent.PlotLocator)
local EnemyContact = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EnemyContact") :: RemoteEvent

local EnemyContactController = {}

local reportedAt: { [Instance]: number } = {} -- enemy part -> when we last reported touching it

local started = false

-- Whether the server will surely take this hit as a plain stagger or knockback (no shield up, not just respawned or
-- shielded). Knock-outs are never predicted: they cost progress, so they wait for the server.
local function predictable(now: number): boolean
	return ClientState.Shields <= 0
		and now >= ClientState.DeadUntil + Config.Death.RespawnInvuln
		and now >= ClientState.ShieldPoppedAt + Config.Contact.ShieldGrace
end

local function predict(enemyId: string, away: Vector3, now: number)
	if not predictable(now) then
		return
	end
	local outcome = EnemyLogic.Hit(enemyId, ClientState.Round ~= nil and ClientState.Round.Phase == "Collapsing")
	if outcome.Respawn then
		return
	end
	if outcome.Combo then
		ClientState.PredictHit("Stun", Config.Death.StaggerSeconds)
	end
	if outcome.Knockback then
		ClientState.PredictHit("Knockback", away)
	end
end

local function step(player: Player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local plot = PlotLocator.Current()
	local now = os.clock()
	if not root or not plot or now < ClientState.DeadUntil then
		return
	end
	for part, at in reportedAt do
		if not part.Parent or now - at > Config.Contact.EnemyCooldown then
			reportedAt[part] = nil
		end
	end
	for _, child in plot:GetChildren() do
		local id = child:GetAttribute("Enemy")
		if id and not reportedAt[child] and child:IsA("BasePart") and ContactMath.TouchHurts(id, child:GetAttribute("State")) then
			local offset = root.Position - child.Position
			if ContactMath.Touching(id, offset.X, offset.Y, offset.Z, 0) then
				reportedAt[child] = now
				local flat = Vector3.new(offset.X, 0, offset.Z)
				-- Predict before reporting, so the server's confirmation (however fast) is recognised as the same hit.
				predict(id, if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(1, 0, 0), now)
				EnemyContact:FireServer(child)
			end
		end
	end
end

function EnemyContactController.Start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	RunService.Heartbeat:Connect(function()
		step(player)
	end)
end

return EnemyContactController

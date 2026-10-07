-- PoseController: animates every R15 character near the camera procedurally (one PoseRig each; PoseMath does the maths).
-- Roblox's own animations are off because we move bodies ourselves, and joint poses do not replicate, so each client
-- poses everyone it can see:
--   * the local player from MovementController (speed, heading, ground, slide) and ClientState (knock-outs, hits);
--   * other players from what does replicate: their root's velocity and facing, plus a short ray to the floor below it
--     (PoseMath.GuessRemote reads grounded and sliding from the root's height: a slide crouches the body).
-- Landing and pad-launch reactions come from the motion itself, so both kinds get them; hit reactions are local only.
-- The pose is written in PreSimulation: after the Animator, before physics places the limbs from each joint's Transform.
-- R6 rigs have none of these joints and are left alone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local PoseMath = require(Shared.PoseMath)
local ClientState = require(script.Parent.ClientState)
local MovementController = require(script.Parent.MovementController)
local PoseRig = require(script.Parent.PoseRig)

local PoseController = {}

local player = Players.LocalPlayer
local Pose = Config.Pose

local localRig: PoseRig.Rig? = nil
local hit = { At = nil :: number?, Side = 0, StunUntil = nil :: number? }

-- ===== The local player =====

local function bindLocal(character: Model)
	if localRig then
		localRig:Destroy()
	end
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	localRig = PoseRig.new(character, humanoid)
end

-- Which side a knockback came from, relative to where the body faces: + = from the right (pushed to the left).
local function hitSide(away: Vector3, yaw: number): number
	local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
	local flat = Vector3.new(away.X, 0, away.Z)
	if flat.Magnitude < 1e-3 then
		return 0
	end
	return math.clamp(-(flat.Unit.X * right.X + flat.Unit.Z * right.Z), -1, 1)
end

local function localSample(now: number): PoseRig.Sample
	local snap = MovementController.Snapshot
	return {
		Speed = snap.Speed,
		Top = snap.Top,
		Yaw = snap.Yaw,
		VY = snap.VY,
		Grounded = snap.Grounded,
		Sliding = snap.Sliding,
		Dead = now < ClientState.DeadUntil,
		HitAt = hit.At,
		HitSide = hit.Side,
		StunUntil = hit.StunUntil,
	}
end

-- ===== Other players =====

type Remote = { Rig: PoseRig.Rig, Root: BasePart, Params: RaycastParams }
local remotes: { [Player]: Remote } = {}

local function dropRemote(other: Player)
	local remote = remotes[other]
	if remote then
		remote.Rig:Destroy()
		remotes[other] = nil
	end
end

-- The other player's root, if their character is near enough to the camera to be worth posing.
local function nearbyRoot(other: Player, camera: Camera?): BasePart?
	local character = other.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not camera then
		return nil
	end
	return if (root.Position - camera.CFrame.Position).Magnitude <= Pose.RemoteRadius then root else nil
end

local function remoteFor(other: Player, root: BasePart): Remote?
	local remote = remotes[other]
	if remote and remote.Root == root then
		return remote
	end
	dropRemote(other) -- a new character (respawn) gets a new rig
	local character = root.Parent :: Model
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	remote = { Rig = PoseRig.new(character, humanoid), Root = root, Params = params }
	remotes[other] = remote
	return remote
end

local function remoteSample(remote: Remote): PoseRig.Sample
	local root = remote.Root
	local v = root.AssemblyLinearVelocity
	local speed = math.sqrt(v.X * v.X + v.Z * v.Z)
	-- One short ray to the floor per frame (a landing must show on its frame; a handful of players at most).
	local result = Workspace:Raycast(root.Position, Vector3.new(0, -Pose.RemoteRayLength, 0), remote.Params)
	local height = if result then root.Position.Y - result.Position.Y else nil
	local grounded, sliding = PoseMath.GuessRemote(height, v.Y, speed)
	local look = root.CFrame.LookVector
	local humanoid = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	return {
		Speed = speed,
		Top = Config.Movement.MaxSpeed,
		Yaw = math.atan2(-look.X, -look.Z),
		VY = v.Y,
		Grounded = grounded,
		Sliding = sliding,
		Dead = humanoid ~= nil and humanoid.Health <= 0,
	}
end

local function stepRemotes(dt: number, now: number)
	local camera = Workspace.CurrentCamera
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local root = nearbyRoot(other, camera)
			local remote = if root then remoteFor(other, root) else nil
			if remote then
				remote.Rig:Step(remoteSample(remote), dt, now)
			else
				dropRemote(other) -- out of range or gone: stop posing (the rig is rebuilt when it comes back)
			end
		end
	end
end

-- The number of other players being posed (the integration test checks other players get animated).
function PoseController.RemoteCount(): number
	local n = 0
	for _ in remotes do
		n += 1
	end
	return n
end

local started = false

function PoseController.Start()
	if started then
		return
	end
	started = true
	player.CharacterAdded:Connect(bindLocal)
	if player.Character then
		task.spawn(bindLocal, player.Character)
	end
	ClientState.Stunned:Connect(function(seconds)
		local now = os.clock()
		hit.At, hit.Side, hit.StunUntil = now, 0, now + seconds
	end)
	ClientState.Knockback:Connect(function(away)
		hit.At, hit.Side = os.clock(), hitSide(away, MovementController.Snapshot.Yaw)
	end)
	Players.PlayerRemoving:Connect(dropRemote)
	RunService.PreSimulation:Connect(function(dt)
		local now = os.clock()
		if localRig then
			localRig:Step(localSample(now), dt, now) -- a respawn rebinds it (CharacterAdded)
		end
		stepRemotes(dt, now)
	end)
end

return PoseController

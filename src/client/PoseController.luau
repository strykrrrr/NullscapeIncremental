-- PoseController: animates the local character with the clips made in Blender. Every frame it reads how the body is
-- moving from MovementController, picks a pose state (PoseMath.State), asks ClipMath which clip that state plays and
-- hands it to ClipPlayer. There are no procedural poses: if a state's clip has not finished downloading yet, the clip
-- already on screen keeps playing. Roblox's default animations are switched off (we move the body ourselves).
-- Owns the timing the states need (how long in the air, how hard the last landing was, when a slide began and ended);
-- must not move the body or touch the joints directly. Started by ClientMain.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ClipMath = require(Shared.ClipMath)
local PoseMath = require(Shared.PoseMath)
local ClientState = require(script.Parent.ClientState)
local ClipPlayer = require(script.Parent.ClipPlayer)
local MovementController = require(script.Parent.MovementController)

local PoseController = {}

local player = Players.LocalPlayer

-- Stops Roblox's default animation so it does not fight ours: the Animate script (also when it arrives after the
-- character) and any track its Animator starts that is not one of our clips. Returns the connections to drop on respawn.
local function silenceDefaultAnimation(character: Model, humanoid: Humanoid): { RBXScriptConnection }
	local connections = {}
	local function silenceScript(child: Instance)
		if child.Name == "Animate" and child:IsA("LocalScript") then
			child.Disabled = true
		end
	end
	local function silenceAnimator(animator: Instance)
		if animator:IsA("Animator") then
			for _, track in animator:GetPlayingAnimationTracks() do
				if not ClipPlayer.IsOwn(track) then
					track:Stop(0)
				end
			end
			table.insert(
				connections,
				animator.AnimationPlayed:Connect(function(track)
					if not ClipPlayer.IsOwn(track) then
						track:Stop(0)
					end
				end)
			)
		end
	end
	for _, child in character:GetChildren() do
		silenceScript(child)
	end
	for _, child in humanoid:GetChildren() do
		silenceAnimator(child)
	end
	table.insert(connections, character.ChildAdded:Connect(silenceScript))
	table.insert(connections, humanoid.ChildAdded:Connect(silenceAnimator))
	return connections
end

-- The timing PoseMath needs, tracked across frames: slide start/end, time in the air, the last landing.
type Timing = {
	SlideStart: number?,
	SlideEnd: number?,
	AirStart: number?,
	LandAt: number?,
	LandStrength: number,
	LastVY: number,
}

local function track(timing: Timing, snap: typeof(MovementController.Snapshot), now: number)
	if snap.Sliding then
		timing.SlideStart, timing.SlideEnd = timing.SlideStart or now, nil
	elseif timing.SlideStart then
		timing.SlideStart, timing.SlideEnd = nil, now
	end
	if not snap.Grounded then
		timing.AirStart = timing.AirStart or now
	elseif timing.AirStart then
		timing.AirStart, timing.LandAt = nil, now
		timing.LandStrength = PoseMath.LandStrength(-timing.LastVY)
	end
	timing.LastVY = snap.VY
end

local function inputFrom(snap: typeof(MovementController.Snapshot), timing: Timing, now: number): PoseMath.Input
	return {
		Speed = snap.Speed,
		Top = snap.Top,
		Grounded = snap.Grounded,
		VY = snap.VY,
		Sliding = snap.Sliding,
		SlideTime = if timing.SlideStart then now - timing.SlideStart else nil,
		SlideExit = if timing.SlideEnd then now - timing.SlideEnd else nil,
		Dead = now < ClientState.DeadUntil,
		AirTime = if timing.AirStart then now - timing.AirStart else nil,
		LandTime = if timing.LandAt then now - timing.LandAt else nil,
		LandStrength = timing.LandStrength,
		Move = snap.Move,
		MoveTime = snap.MoveTime,
		MoveLength = snap.MoveLength,
		WallSide = snap.WallSide,
		Skidding = snap.Skidding,
	}
end

local connections: { RBXScriptConnection } = {}
local clips: ClipPlayer.ClipPlayer? = nil

local function bind(character: Model)
	for _, connection in connections do
		connection:Disconnect()
	end
	if clips then
		clips:Destroy()
		clips = nil
	end
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	connections = silenceDefaultAnimation(character, humanoid)
	-- The server-made Animator: tracks loaded on it replicate, so other players see the clips too.
	local animator = humanoid:WaitForChild("Animator", 5) :: Animator?
	if not animator then
		return
	end
	local characterClips = ClipPlayer.new(animator)
	clips = characterClips
	local timing: Timing = { LandStrength = 0, LastVY = 0 }

	table.insert(
		connections,
		RunService.PreSimulation:Connect(function()
			local snap = MovementController.Snapshot
			local now = os.clock()
			track(timing, snap, now)
			local input = inputFrom(snap, timing, now)
			local choice = ClipMath.Choose(PoseMath.State(input), input)
			if characterClips:Ready(choice.Name) then
				characterClips:Play(choice)
			end -- not downloaded yet: whatever clip is showing keeps playing
		end)
	)
end

local started = false

function PoseController.Start()
	if started then
		return
	end
	started = true
	player.CharacterAdded:Connect(bind)
	if player.Character then
		task.spawn(bind, player.Character)
	end
end

return PoseController

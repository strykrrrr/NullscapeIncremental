-- ClipPlayer: the character clips (Config.Clips.Ids) on one Animator. Loads every track once per character, crossfades
-- from one clip to the next and sets the playback speed. One-shot clips (jump, land, roll) hold their last frame
-- instead of ending, so a state that outlasts its clip never drops to the rest pose.
-- Owns the AnimationTracks only: what to play is decided by PoseController (through ClipMath). Created and destroyed by
-- PoseController for each character.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)
local ClipMath = require(ReplicatedStorage.Shared.ClipMath)

local ClipPlayer = {}
ClipPlayer.__index = ClipPlayer

export type ClipPlayer = typeof(setmetatable({} :: { tracks: { [string]: AnimationTrack }, current: string?, rate: number }, ClipPlayer))

local HOLD_MARGIN = 0.05 -- seconds before a one-shot's end where it freezes (about two frames at 30-60 fps)

-- Every clip's asset id, for telling our tracks apart from Roblox's default animation.
local ownIds: { [string]: boolean } = {}
for _, id in Config.Clips.Ids do
	ownIds[id] = true
end

function ClipPlayer.IsOwn(track: AnimationTrack): boolean
	return track.Animation ~= nil and ownIds[track.Animation.AnimationId] == true
end

-- Loads every clip onto `animator` and starts downloading them all at once, so none is still missing the first time
-- its move happens.
function ClipPlayer.new(animator: Animator): ClipPlayer
	local tracks = {}
	local animations = {}
	for name, id in Config.Clips.Ids do
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		table.insert(animations, animation)
		local ok, track = pcall(animator.LoadAnimation, animator, animation)
		if ok then
			tracks[name] = track
		end
	end
	task.spawn(ContentProvider.PreloadAsync, ContentProvider, animations)
	return setmetatable({ tracks = tracks, current = nil, rate = 1 }, ClipPlayer)
end

-- True once the clip's data has arrived (a track reports a length of 0 until then).
function ClipPlayer.Ready(self: ClipPlayer, name: string): boolean
	local track = self.tracks[name]
	return track ~= nil and track.Length > 0
end

local function rateFor(track: AnimationTrack, choice: ClipMath.Choice): number
	if choice.Seconds then
		return track.Length / math.max(choice.Seconds, 1e-3)
	end
	return choice.Rate or 1
end

-- Shows `choice`: starts it (fading out the previous clip) when it is a different clip, otherwise keeps its speed up
-- to date and holds a finished one-shot on its last frame.
function ClipPlayer.Play(self: ClipPlayer, choice: ClipMath.Choice)
	local track = self.tracks[choice.Name]
	local rate = rateFor(track, choice)
	if self.current ~= choice.Name then
		self:Stop(choice.Fade)
		track:Play(choice.Fade, 1, rate)
		self.current, self.rate = choice.Name, rate
		return
	end
	if not track.Looped then
		if not track.IsPlaying then -- it reached the end and stopped between two checks: show its last frame again
			track:Play(0, 1, 0)
			track.TimePosition = track.Length - HOLD_MARGIN
			self.rate = 0
			return
		elseif track.TimePosition >= track.Length - HOLD_MARGIN then
			rate = 0 -- hold the last frame
		end
	end
	if rate ~= self.rate then
		track:AdjustSpeed(rate)
		self.rate = rate
	end
end

function ClipPlayer.Stop(self: ClipPlayer, fade: number)
	if self.current then
		self.tracks[self.current]:Stop(fade)
		self.current = nil
	end
end

function ClipPlayer.Destroy(self: ClipPlayer)
	for _, track in self.tracks do
		track:Stop(0)
		track:Destroy()
	end
	table.clear(self.tracks)
	self.current = nil
end

return ClipPlayer

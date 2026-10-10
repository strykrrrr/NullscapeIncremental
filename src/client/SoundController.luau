-- SoundController: the game's sound effects, from Config.Sounds. Pickups play on the frame you touch a gift (with a pitch
-- that climbs while you chain them), golden pickups, the collapse starting, banking and falling play from server events.
-- Purely cosmetic; reads ClientState only.
-- Called by ClientMain.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ClientState = require(script.Parent.ClientState)

local SoundController = {}

local sounds: { [string]: Sound } = {}
local chainPitch = Config.Sounds.Pickup.Pitch
local lastPickup = -math.huge

local function make(name: string): Sound
	local def = Config.Sounds[name]
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = def.Id
	sound.Volume = def.Volume
	sound.PlaybackSpeed = def.Pitch
	sound.Parent = SoundService
	return sound
end

local function play(name: string, pitch: number?)
	local sound = sounds[name]
	if not sound then
		return
	end
	if pitch then
		sound.PlaybackSpeed = pitch
	end
	SoundService:PlayLocalSound(sound)
end

local function onGift(golden: boolean)
	if golden then
		play("Golden")
		return
	end
	local now = os.clock()
	local def = Config.Sounds.Pickup
	chainPitch = if now - lastPickup <= Config.Sounds.ChainWindow then math.min(def.PitchMax, chainPitch + def.PitchStep) else def.Pitch
	lastPickup = now
	play("Pickup", chainPitch)
end

local started = false

function SoundController.Start()
	if started then
		return
	end
	started = true
	for _, name in { "Pickup", "Golden", "CollapseStart", "Bank", "Fell" } do
		sounds[name] = make(name)
	end
	ClientState.GiftTouched:Connect(function(_id, _position, golden)
		onGift(golden)
	end)
	ClientState.CollapseStarted:Connect(function()
		play("CollapseStart")
	end)
	ClientState.RoundSummary:Connect(function(info)
		if info.Banked then
			play("Bank")
		end
	end)
	ClientState.Fell:Connect(function()
		play("Fell")
	end)
end

return SoundController

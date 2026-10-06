-- GiftCounter: the big "collected / total" gift counter at the bottom centre. The shown number eases toward the real
-- count (Config.GiftCounter.EaseRate), so a fast sweep ticks up smoothly instead of popping per gift; it only runs a
-- frame loop while it is catching up. Liar's Counter shows random numbers, like the quota bar. Reads ClientState only.
-- Started by ClientMain.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.ClientState)
local UIKit = require(script.Parent.UIKit)
local UIScaler = require(script.Parent.UIScaler)

local GiftCounter = {}

local Settings = Config.GiftCounter

local label: TextLabel
local shown, target, total = 0, 0, 0
local liarAt = 0
local stepping: RBXScriptConnection? = nil

local function liar(): boolean
	return table.find(ClientState.Curses.Active, "LiarsCounter") ~= nil
end

local function render()
	if liar() then
		local now = os.clock()
		if now - liarAt >= Settings.LiarSeconds then
			liarAt = now
			label.Text = string.format("%d / %d", math.random(0, 999), math.random(100, 999))
		end
		return
	end
	label.Text = string.format("%d / %d", math.floor(shown + 0.001), total)
	label.TextColor3 = if total > 0 and shown >= total then VisualStyle.Palette.Gold else UIKit.Currency.Gifts
end

local function step(dt: number)
	shown += (target - shown) * (1 - math.exp(-Settings.EaseRate * dt))
	if target - shown < 0.5 then
		shown = target
	end
	render()
	if shown == target and not liar() and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function onRound(round)
	local gathering = round.Phase == "Gathering" or round.Phase == "BeaconLit" or round.Phase == "Collapsing"
	label.Visible = gathering
	local collected = math.min(round.Collected or 0, round.Quota or 0)
	if (round.Quota or 0) ~= total or collected < shown then
		shown = collected -- a new round or lost progress: no counting down
	end
	target, total = collected, round.Quota or 0
	render()
	if gathering and (shown ~= target or liar()) and not stepping then
		stepping = RunService.RenderStepped:Connect(step)
	end
end

local started = false

function GiftCounter.Start()
	if started then
		return
	end
	started = true
	local gui = Instance.new("ScreenGui")
	gui.Name = "GiftCounter"
	gui.ResetOnSpawn = false
	label = UIKit.Label(
		gui,
		"",
		Settings.TextSize,
		UIKit.Currency.Gifts,
		UDim2.new(0.5, 0, 1, -Settings.BottomOffset),
		"Number",
		Vector2.new(0.5, 1)
	)
	label.Size = UDim2.fromOffset(420, Settings.TextSize + 6)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextStrokeTransparency = 0.5
	label.Visible = false
	UIScaler.Attach(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	ClientState.RoundChanged:Connect(onRound)
	if ClientState.Round then
		onRound(ClientState.Round)
	end
end

return GiftCounter

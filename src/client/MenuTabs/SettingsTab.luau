-- SettingsTab: the Settings tab: number format, toggles, stance, Auto-Ignite.
-- View only: every button is a request the server validates. Called by MenuController when this tab is shown.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.Parent.ClientState)
local MenuWidgets = require(script.Parent.MenuWidgets)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Palette = VisualStyle.Palette
local text, button = MenuWidgets.Text, MenuWidgets.Button

local SettingsTab = {}

function SettingsTab.Render(content: ScrollingFrame)
	local s = ClientState.Settings
	local y = 4
	local function toggle(key: string, name: string)
		text(content, name .. ": " .. (if s[key] then "On" else "Off"), 15, Palette.Text, UDim2.fromOffset(8, y))
		button(content, "Toggle", UDim2.fromOffset(230, y - 2), UDim2.fromOffset(80, 28), Palette.FrostTeal, function()
			Remotes.SetSetting:FireServer(key, not s[key])
		end)
		y += 38
	end
	text(content, "Number format: " .. tostring(s.NumberFormat), 15, Palette.Text, UDim2.fromOffset(8, y))
	button(content, "Switch", UDim2.fromOffset(230, y - 2), UDim2.fromOffset(80, 28), Palette.FrostTeal, function()
		Remotes.SetSetting:FireServer("NumberFormat", if s.NumberFormat == "Suffix" then "Scientific" else "Suffix")
	end)
	y += 38
	toggle("ReduceEffects", "Reduce effects")
	toggle("CameraMotion", "Camera sway and blur")
	toggle("AutoBank", "Auto-bank")
	toggle("AutoBuy", "Auto-buy")
	local order = { "Grip", "Balanced", "Slide" }
	local nextStance = order[(table.find(order, s.Stance or "Balanced") or 2) % 3 + 1]
	text(
		content,
		"Stance: " .. tostring(s.Stance) .. (if (ClientState.Highest or 1) < 8 then " (unlocks at Depth 8)" else ""),
		15,
		Palette.Text,
		UDim2.fromOffset(8, y),
		220
	)
	button(content, "Cycle", UDim2.fromOffset(230, y - 2), UDim2.fromOffset(80, 28), Palette.FrostTeal, function()
		Remotes.SetSetting:FireServer("Stance", nextStance)
	end)
	y += 38
	local presets = { 0, 10, 100, 1000, 10000 }
	local current = s.AutoIgniteAt or 0
	local nextPreset = presets[(table.find(presets, current) or 0) % #presets + 1]
	text(
		content,
		"Auto-Ignite at: " .. (if current == 0 then "Off" else current .. " Embers") .. " (needs Auto-Ignite node)",
		13,
		Palette.Text,
		UDim2.fromOffset(8, y),
		220
	)
	button(content, "Cycle", UDim2.fromOffset(230, y - 2), UDim2.fromOffset(80, 28), Palette.FrostTeal, function()
		Remotes.SetSetting:FireServer("AutoIgniteAt", nextPreset)
	end)
	y += 38
	content.CanvasSize = UDim2.fromOffset(0, y)
end

return SettingsTab

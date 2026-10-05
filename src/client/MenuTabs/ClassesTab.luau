-- ClassesTab: the Classes tab: equip or unlock classes, mastery level.
-- View only: every button is a request the server validates. Called by MenuController when this tab is shown.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.Parent.ClientState)
local MenuWidgets = require(script.Parent.MenuWidgets)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Palette = VisualStyle.Palette
local text, button = MenuWidgets.Text, MenuWidgets.Button

local ClassesTab = {}

function ClassesTab.Render(content: ScrollingFrame)
	local y = 0
	local data = ClientState.Classes
	for _, name in Config.ClassOrder do
		local def = Config.Classes[name]
		local owned = data.Owned[name]
		local mastery = data.Mastery[name]
		local title = name .. (if data.Equipped == name then "  (equipped)" else "")
		text(content, title, 15, if owned then Palette.Text else Palette.Subtext, UDim2.fromOffset(8, y))
		local detail
		if owned then
			detail = "Mastery " .. (if mastery then mastery.Level else 0)
		elseif def.Unlock and def.Unlock.Embers then
			detail = def.Unlock.Embers .. " Embers"
		elseif def.Unlock and def.Unlock.Ascend then
			detail = "Needs Ascend " .. def.Unlock.Ascend
		else
			detail = "Needs a badge"
		end
		text(content, detail, 12, Palette.Subtext, UDim2.fromOffset(8, y + 19))
		if owned and data.Equipped ~= name then
			button(content, "Equip", UDim2.fromOffset(240, y + 2), UDim2.fromOffset(70, 30), Palette.FrostTeal, function()
				Remotes.EquipClass:FireServer(name)
			end)
		elseif not owned then
			button(content, "Unlock", UDim2.fromOffset(240, y + 2), UDim2.fromOffset(70, 30), Palette.Gold, function()
				Remotes.UnlockClass:FireServer(name)
			end)
		end
		y += 40
	end
	content.CanvasSize = UDim2.fromOffset(0, y)
end

return ClassesTab

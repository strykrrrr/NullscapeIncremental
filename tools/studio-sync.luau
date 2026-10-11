-- Loads the model built by tools/studio-sync.ps1 and replaces the game's code with it, the way Rojo would.
-- Run in Studio's Edit data model (MCP execute_luau or the command bar) with ASSET set to the name the script printed.
local ASSET = "rbxasset://lastlight_sync_REPLACE.rbxm"

local targets = {
	Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared"),
	Server = game:GetService("ServerScriptService"):WaitForChild("Server"),
	Client = game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts"):WaitForChild("Client"),
	Remotes = game:GetService("ReplicatedStorage"):WaitForChild("Remotes"),
}
local root = game:GetObjects(ASSET)[1]
assert(root, "nothing loaded from " .. ASSET)
local count = 0
for name, target in targets do
	local source = root:FindFirstChild(name)
	assert(source, "missing " .. name)
	target:ClearAllChildren()
	for _, child in source:GetChildren() do
		child.Parent = target
		count += 1
	end
end
root:Destroy()
return "synced " .. count .. " top-level items"

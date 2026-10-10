-- Mock: just enough of the Roblox API to run the real server and client scripts in the standalone Luau CLI.
-- It is a smoke-test harness, not an emulator: no physics, no rendering. Anything the game calls that is not
-- mocked here fails loudly (nil call), which is how missing APIs and real nil-index bugs get found.

local Mock = {}

-- ===== Virtual clock and scheduler =====

local Sched = { time = 0, queue = {}, errors = {}, warnings = {} }
Mock.Sched = Sched

local function report(kind: string, message: string)
	table.insert(Sched.errors, message)
	print(string.format("  [%s @%.1fs] %s", kind, Sched.time, message))
end

local function resume(co: thread, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		report("SCRIPT ERROR", tostring(err) .. "\n" .. debug.traceback(co))
	end
end

local task = {}

function task.spawn(fn, ...)
	local co = coroutine.create(fn)
	resume(co, ...)
	return co
end
task.defer = task.spawn

function task.delay(seconds: number, fn, ...)
	table.insert(Sched.queue, { at = Sched.time + (seconds or 0), fn = fn, args = table.pack(...) })
end

function task.wait(seconds: number?)
	local co = coroutine.running()
	local started = Sched.time
	table.insert(Sched.queue, { at = Sched.time + (seconds or 0.03), co = co })
	coroutine.yield()
	return Sched.time - started
end

-- ===== Signals =====

local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ handlers = {} }, Signal)
end

function Signal:Connect(fn)
	local conn = { fn = fn, Connected = true }
	function conn:Disconnect()
		self.Connected = false
	end
	table.insert(self.handlers, conn)
	return conn
end

function Signal:Once(fn)
	local conn
	conn = self:Connect(function(...)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function Signal:Fire(...)
	for _, conn in table.clone(self.handlers) do
		if conn.Connected then
			task.spawn(conn.fn, ...)
		end
	end
end

function Signal:Wait()
	local co = coroutine.running()
	self:Once(function(...)
		resume(co, ...)
	end)
	return coroutine.yield()
end

-- ===== Datatypes =====

local Vector3 = {}
Vector3.__index = function(v, key)
	if key == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif key == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		return if m == 0 then v else Vector3.new(v.X / m, v.Y / m, v.Z / m)
	elseif key == "Dot" then
		return function(a, b)
			return a.X * b.X + a.Y * b.Y + a.Z * b.Z
		end
	end
	return rawget(Vector3, key)
end
Vector3.__add = function(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
Vector3.__sub = function(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
Vector3.__mul = function(a, b)
	if type(a) == "number" then
		return Vector3.new(a * b.X, a * b.Y, a * b.Z)
	elseif type(b) == "number" then
		return Vector3.new(a.X * b, a.Y * b, a.Z * b)
	end
	return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
Vector3.__div = function(a, b)
	return Vector3.new(a.X / b, a.Y / b, a.Z / b)
end
Vector3.__unm = function(a)
	return Vector3.new(-a.X, -a.Y, -a.Z)
end
Vector3.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
Vector3.__tostring = function(v)
	return string.format("(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
end
function Vector3.Lerp(a, b, t: number)
	return Vector3.new(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t, a.Z + (b.Z - a.Z) * t)
end
function Vector3.new(x: number?, y: number?, z: number?)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0, _type = "Vector3" }, Vector3)
end
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.xAxis = Vector3.new(1, 0, 0)
Vector3.one = Vector3.new(1, 1, 1)
Vector3.yAxis = Vector3.new(0, 1, 0)
Vector3.zAxis = Vector3.new(0, 0, 1)

local Vector2 = {}
function Vector2.new(x: number?, y: number?)
	return { X = x or 0, Y = y or 0, _type = "Vector2" }
end
Vector2.zero = Vector2.new(0, 0)

local CFrame = {}
CFrame.__index = function(c, key)
	if key == "LookVector" then
		return Vector3.new(0, 0, -1)
	end
	return rawget(CFrame, key)
end
CFrame.__add = function(a, v)
	return CFrame.new(a.Position + v)
end
CFrame.__mul = function(a, b)
	if getmetatable(b) == CFrame then
		return CFrame.new(a.Position + b.Position)
	end
	return a.Position + b -- CFrame * Vector3
end
CFrame.VectorToWorldSpace = function(_, v)
	return v
end
function CFrame.Angles(x, y, z)
	local cf = CFrame.new(0, 0, 0)
	cf.Angles = { x or 0, y or 0, z or 0 } -- kept so tests can read the pose back off a Motor6D.Transform
	return cf
end
-- Rotation is not modelled by the mock: only the position survives.
function CFrame.ToObjectSpace(self, other)
	return CFrame.new(other.Position - self.Position) -- rotation is not modelled
end
function CFrame.fromMatrix(position)
	return CFrame.new(position)
end
function CFrame.new(x, y, z)
	local pos
	if type(x) == "table" then
		pos = x
	else
		pos = Vector3.new(x or 0, y or 0, z or 0)
	end
	return setmetatable({ Position = pos, _type = "CFrame" }, CFrame)
end
CFrame.identity = CFrame.new(0, 0, 0)

local Color3 = {}
local Color3Methods = {}
local Color3Meta = { __index = Color3Methods }
-- A blend is a real Color3 too (it can be blended again, as the colour grade and tile warnings do).
function Color3Methods.Lerp(self, other, alpha)
	local function mix(a, b)
		return (a or 0) + ((b or 0) - (a or 0)) * alpha
	end
	return setmetatable(
		{
			_type = "Color3",
			lerp = alpha,
			from = self,
			to = other,
			R = mix(self.R, other.R),
			G = mix(self.G, other.G),
			B = mix(self.B, other.B),
		},
		Color3Meta
	)
end
function Color3.fromHex(hex: string)
	local r, g, b = tonumber(hex:sub(1, 2), 16) or 0, tonumber(hex:sub(3, 4), 16) or 0, tonumber(hex:sub(5, 6), 16) or 0
	return setmetatable({ _type = "Color3", hex = hex, R = r / 255, G = g / 255, B = b / 255 }, Color3Meta)
end
function Color3.fromRGB(r, g, b)
	return setmetatable({ _type = "Color3", r = r, g = g, b = b, R = r / 255, G = g / 255, B = b / 255 }, Color3Meta)
end
function Color3.new(r, g, b)
	return setmetatable({ _type = "Color3", r = r, g = g, b = b, R = r, G = g, B = b }, Color3Meta)
end
function Color3.fromHSV()
	return Color3.new(1, 1, 1) -- the mock does not model hue
end

local UDim = {
	new = function(s, o)
		return { Scale = s, Offset = o }
	end,
}
local UDim2 = {
	new = function(xs, xo, ys, yo)
		return { X = UDim.new(xs, xo), Y = UDim.new(ys, yo) }
	end,
	fromOffset = function(x, y)
		return { X = UDim.new(0, x), Y = UDim.new(0, y) }
	end,
	fromScale = function(x, y)
		return { X = UDim.new(x, 0), Y = UDim.new(y, 0) }
	end,
}

-- Particle value types: stored as given (the mock does not render).
local function valueType(kind: string)
	return {
		new = function(...)
			return { _type = kind, Args = table.pack(...) }
		end,
	}
end
local ColorSequence = valueType("ColorSequence")
local NumberSequence = valueType("NumberSequence")
local NumberSequenceKeypoint = valueType("NumberSequenceKeypoint")
local NumberRange = valueType("NumberRange")

-- Enum values are memoised so `humanoid.FloorMaterial == Enum.Material.Air` compares by identity.
local Enum = setmetatable({}, {
	__index = function(t, enumName)
		local items = setmetatable({}, {
			__index = function(items, itemName)
				local value = { EnumType = enumName, Name = itemName, Value = 100 }
				rawset(items, itemName, value)
				return value
			end,
		})
		rawset(t, enumName, items)
		return items
	end,
})

local Random = {}
Random.__index = Random
function Random.new(seed: number?)
	return setmetatable({ state = ((seed or 1) * 2654435761 + 12345) % 4294967296 }, Random)
end
function Random:NextNumber(): number
	self.state = (self.state * 1664525 + 1013904223) % 4294967296
	return self.state / 4294967296
end
function Random:NextInteger(lo: number, hi: number): number
	return lo + math.floor(self:NextNumber() * (hi - lo + 1))
end

-- ===== Instances =====

local Instance = {}
Instance.__index = function(self, key)
	local method = rawget(Instance, key)
	if method ~= nil then
		return method
	end
	-- Event properties are created on first use.
	if
		key == "Touched"
		or key == "Triggered"
		or key == "Activated"
		or key == "MouseButton1Down"
		or key == "MouseButton1Up"
		or key == "MouseLeave"
		or key == "Event"
		or key == "OnServerEvent"
		or key == "OnClientEvent"
		or key == "StateChanged"
		or key == "Changed"
		or key == "Died"
		or key == "CharacterAdded"
		or key == "JumpRequest"
		or key == "PreSimulation"
		or key == "Heartbeat"
		or key == "RenderStepped"
		or key == "ChildAdded"
		or key == "DescendantAdded"
	then
		local signal = Signal.new()
		rawset(self, key, signal)
		return signal
	end
	-- `instance.ChildName` finds a child by name, like Roblox.
	local children = rawget(self, "_children")
	if children then
		for _, child in children do
			if child.Name == key then
				return child
			end
		end
	end
	return nil
end

local function setParent(self, parent)
	local old = rawget(self, "_parent")
	if old then
		local list = old._children
		local at = table.find(list, self)
		if at then
			table.remove(list, at)
		end
	end
	rawset(self, "_parent", parent)
	if parent then
		table.insert(parent._children, self)
	end
end

Instance.__newindex = function(self, key, value)
	if key == "Parent" then
		setParent(self, value)
	elseif key == "CFrame" then
		rawset(self, "_pos", value.Position)
	elseif key == "Position" then
		rawset(self, "_pos", value)
	else
		rawset(self, key, value)
	end
end

local ROOT_KEYS = { Parent = true }
local originalIndex = Instance.__index
-- Position and CFrame are virtual (kept in _pos) so writing either updates the other, like a real part.
Instance.__index = function(self, key)
	if key == "Parent" then
		return rawget(self, "_parent")
	elseif key == "Position" then
		return rawget(self, "_pos")
	elseif key == "CFrame" then
		local pos = rawget(self, "_pos")
		return if pos then CFrame.new(pos) else nil
	end
	return originalIndex(self, key)
end

local function newInstance(className: string)
	local inst = setmetatable({
		ClassName = className,
		Name = className,
		_children = {},
		_attributes = {},
	}, Instance)
	if className == "Part" or className == "MeshPart" or className == "SpawnLocation" then
		rawset(inst, "_pos", Vector3.zero)
		rawset(inst, "Size", Vector3.new(1, 1, 1))
		rawset(inst, "AssemblyLinearVelocity", Vector3.zero)
		rawset(inst, "Anchored", false)
	end
	return inst
end

function Instance.new(className: string, parent)
	local inst = newInstance(className)
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Instance:Destroy()
	setParent(self, nil)
	rawset(self, "_destroyed", true)
	for _, child in table.clone(self._children) do
		child:Destroy()
	end
end

-- Copies plain properties, attributes and children (not signals), like Roblox's Clone.
function Instance:Clone()
	local copy = newInstance(self.ClassName)
	for key, value in self do
		local signal = type(value) == "table" and getmetatable(value) == Signal
		if key ~= "_children" and key ~= "_parent" and key ~= "_attributes" and not signal then
			rawset(copy, key, value)
		end
	end
	rawset(copy, "_attributes", table.clone(self._attributes))
	for _, child in self._children do
		child:Clone().Parent = copy
	end
	return copy
end

-- ParticleEmitter:Emit: counts particles so the integration run can report effects.
Mock.Emitted = 0
function Instance:Emit(count: number)
	Mock.Emitted += count
end

function Instance:ClearAllChildren()
	for _, child in table.clone(self._children) do
		child:Destroy()
	end
end

function Instance:GetChildren()
	return table.clone(self._children)
end

function Instance:GetDescendants()
	local out = {}
	local function walk(node)
		for _, child in node._children do
			table.insert(out, child)
			walk(child)
		end
	end
	walk(self)
	return out
end

function Instance:FindFirstChild(name: string)
	for _, child in self._children do
		if child.Name == name then
			return child
		end
	end
	return nil
end

function Instance:FindFirstChildOfClass(className: string)
	for _, child in self._children do
		if child.ClassName == className then
			return child
		end
	end
	return nil
end
Instance.FindFirstChildWhichIsA = Instance.FindFirstChildOfClass

-- Real WaitForChild yields until the child exists; poll the virtual clock for a few seconds, then give up loudly.
function Instance:WaitForChild(name: string, timeout: number?)
	local deadline = Sched.time + (timeout or 5)
	while Sched.time < deadline do
		local found = self:FindFirstChild(name)
		if found then
			return found
		end
		task.wait(0.05)
	end
	report("WaitForChild", "'" .. name .. "' never appeared under " .. tostring(self.Name))
	return nil
end

function Instance:IsA(className: string): boolean
	if className == "Instance" or self.ClassName == className then
		return true
	end
	if className == "BasePart" then
		return self.ClassName == "Part" or self.ClassName == "MeshPart" or self.ClassName == "SpawnLocation"
	end
	if className == "GuiObject" then
		local c = self.ClassName
		return c == "Frame" or c == "TextLabel" or c == "TextButton" or c == "ImageLabel" or c == "ImageButton" or c == "ScrollingFrame"
	end
	return false
end

function Instance:IsDescendantOf(ancestor): boolean
	local node = rawget(self, "_parent")
	while node do
		if node == ancestor then
			return true
		end
		node = rawget(node, "_parent")
	end
	return false
end

function Instance:SetAttribute(key: string, value)
	local changed = self._attributes[key] ~= value
	self._attributes[key] = value
	local signals = rawget(self, "_attrSignals")
	if changed and signals and signals[key] then
		signals[key]:Fire()
	end
end
function Instance:GetAttributeChangedSignal(key: string)
	local signals = rawget(self, "_attrSignals")
	if not signals then
		signals = {}
		rawset(self, "_attrSignals", signals)
	end
	local signal = signals[key]
	if not signal then
		signal = Signal.new()
		signals[key] = signal
	end
	return signal
end
function Instance:Play() end -- Sound:Play

function Instance:GetAttribute(key: string)
	return self._attributes[key]
end

function Instance:PivotTo(cframe)
	local root = self:FindFirstChild("HumanoidRootPart")
	if root then
		root.Position = cframe.Position
	end
end

-- BindableEvent / RemoteEvent behaviour
function Instance:Fire(...)
	self.Event:Fire(...)
end

local currentClientPlayer: any = nil

function Instance:FireServer(...)
	self.OnServerEvent:Fire(currentClientPlayer, ...)
end

function Instance:FireClient(player, ...)
	if player == currentClientPlayer then
		self.OnClientEvent:Fire(...)
	end
end

function Instance:FireAllClients(...)
	self.OnClientEvent:Fire(...)
end

function Instance:ChangeState(_state) end
function Instance:Move(direction)
	rawset(self, "_move", direction)
end

-- ===== Services =====

local services: { [string]: any } = {}

local function makeService(name: string)
	local inst = newInstance(name)
	inst.Name = name
	services[name] = inst
	return inst
end

local ReplicatedStorage = makeService("ReplicatedStorage")
local ServerScriptService = makeService("ServerScriptService")
local StarterPlayer = makeService("StarterPlayer")
local StarterPlayerScripts = newInstance("Folder")
StarterPlayerScripts.Name = "StarterPlayerScripts"
StarterPlayerScripts.Parent = StarterPlayer
local Workspace = makeService("Workspace")
Workspace.Gravity = 196.2
-- Only straight-down rays are supported (that is all the game casts): hits the highest tile top in range.
-- Straight-down casts only (all the game uses): a ray, or a box sweep whose footprint is halfX by halfZ either side.
local function castDown(self, origin, direction, params, halfX, halfZ)
	if direction.X ~= 0 or direction.Z ~= 0 or direction.Y >= 0 then
		return nil
	end
	local ignored = (params and params.FilterDescendantsInstances) or {}
	local function isIgnored(part)
		for _, item in ignored do
			if part == item or part:IsDescendantOf(item) then
				return true
			end
		end
		return false
	end
	local best, bestTop = nil, -math.huge
	local plots = self:FindFirstChild("Plots")
	for _, model in (if plots then plots:GetChildren() else {}) do
		for _, part in model:GetChildren() do
			-- Rotation is not modelled, so a cylinder is taken to be what the game builds: a flat disc lying on its side
			-- (a launcher), Size.X thick and Size.Y across, hit only inside its circle.
			if part:GetAttribute("TileType") and not isIgnored(part) then
				local disc = part.Shape == Enum.PartType.Cylinder
				local dx, dz = origin.X - part.Position.X, origin.Z - part.Position.Z
				-- With a footprint, a disc is hit when the box's nearest point is inside the circle.
				local nx, nz = math.max(0, math.abs(dx) - halfX), math.max(0, math.abs(dz) - halfZ)
				local inside = if disc
					then nx * nx + nz * nz <= (part.Size.Y / 2) ^ 2
					else math.abs(dx) <= part.Size.X / 2 + halfX and math.abs(dz) <= part.Size.Z / 2 + halfZ
				if inside then
					local top = part.Position.Y + (if disc then part.Size.X else part.Size.Y) / 2
					if top <= origin.Y + 1e-6 and top >= origin.Y + direction.Y - 1e-6 and top > bestTop then
						best, bestTop = part, top
					end
				end
			end
		end
	end
	if not best then
		return nil
	end
	return { Instance = best, Position = Vector3.new(origin.X, bestTop, origin.Z) }
end

function Workspace:Raycast(origin, direction, params)
	return castDown(self, origin, direction, params, 0, 0)
end

-- Rotation of the box is not modelled (the game sweeps axis-aligned footprints).
function Workspace:Blockcast(cframe, size, direction, params)
	return castDown(self, cframe.Position, direction, params, size.X / 2, size.Z / 2)
end
Workspace.CurrentCamera = { CFrame = CFrame.new(0, 0, 0), FieldOfView = 70 }

local Players = makeService("Players")
Players.PlayerAdded = Signal.new()
Players.PlayerRemoving = Signal.new()
Players.list = {}
function Players:GetPlayers()
	return table.clone(self.list)
end
function Players:GetPlayerFromCharacter(model)
	for _, p in self.list do
		if p.Character == model then
			return p
		end
	end
	return nil
end
function Players:GetPlayerByUserId(id: number)
	for _, p in self.list do
		if p.UserId == id then
			return p
		end
	end
	return nil
end

function Mock.setLocalPlayer(player)
	currentClientPlayer = player
	Players.LocalPlayer = player
end

local DataStores: { [string]: { [string]: any } } = {}
local DataStoreService = makeService("DataStoreService")
function DataStoreService:GetDataStore(name: string)
	DataStores[name] = DataStores[name] or {}
	local data = DataStores[name]
	return {
		UpdateAsync = function(_, key: string, fn)
			local result = fn(data[key])
			if result ~= nil then
				data[key] = result
			end
			return data[key]
		end,
	}
end
Mock.DataStores = DataStores

local OrderedStores: { [string]: { [string]: number } } = {}
function DataStoreService:GetOrderedDataStore(name: string)
	OrderedStores[name] = OrderedStores[name] or {}
	local data = OrderedStores[name]
	return {
		GetAsync = function(_, key: string)
			return data[key]
		end,
		SetAsync = function(_, key: string, value: number)
			data[key] = value
		end,
		GetSortedAsync = function(_, ascending: boolean, pageSize: number)
			local rows = {}
			for key, value in data do
				table.insert(rows, { key = key, value = value })
			end
			table.sort(rows, function(a, b)
				return if ascending then a.value < b.value else a.value > b.value
			end)
			local page = {}
			for i = 1, math.min(pageSize, #rows) do
				page[i] = rows[i]
			end
			return {
				GetCurrentPage = function()
					return page
				end,
			}
		end,
	}
end
Mock.OrderedStores = OrderedStores
function Players:GetNameFromUserIdAsync(id: number)
	for _, p in self.list do
		if p.UserId == id then
			return p.Name
		end
	end
	return "User" .. id
end

local HttpService = makeService("HttpService")
local guid = 0
function HttpService:GenerateGUID()
	guid += 1
	return "guid-" .. guid
end

local RunService = makeService("RunService")
RunService.PreSimulation = Signal.new()
RunService.Heartbeat = Signal.new()
RunService.RenderStepped = Signal.new()
function RunService:IsStudio()
	return true
end
Mock.renderSteps = {}
function RunService:BindToRenderStep(name: string, _priority, fn)
	Mock.renderSteps[name] = fn
end
function RunService:UnbindFromRenderStep(name: string)
	Mock.renderSteps[name] = nil
end

-- Tweens finish instantly in the mock: Play() writes the goal properties straight onto the instance.
local Lighting = makeService("Lighting")
local AssetService = makeService("AssetService")
function AssetService:CreateEditableImage()
	return { WritePixelsBuffer = function() end }
end
local CollectionService = makeService("CollectionService")
local tagged, tagAdded = {}, {}
function CollectionService:AddTag(instance, tag: string)
	tagged[tag] = tagged[tag] or {}
	table.insert(tagged[tag], instance)
	if tagAdded[tag] then
		tagAdded[tag]:Fire(instance)
	end
end
function CollectionService:GetTagged(tag: string)
	return table.clone(tagged[tag] or {})
end
function CollectionService:GetInstanceAddedSignal(tag: string)
	tagAdded[tag] = tagAdded[tag] or Signal.new()
	return tagAdded[tag]
end
function CollectionService:GetInstanceRemovedSignal()
	return Signal.new()
end
local TweenService = makeService("TweenService")
function TweenService:Create(instance, _info, goals)
	return {
		Play = function()
			for property, value in goals do
				instance[property] = value
			end
		end,
	}
end

local UserInputService = makeService("UserInputService")
UserInputService.JumpRequest = Signal.new()
UserInputService.TouchEnabled = false
function UserInputService:IsKeyDown()
	return false
end
function UserInputService:GetFocusedTextBox()
	return nil
end

local ContextActionService = makeService("ContextActionService")
Mock.Actions = {}
function ContextActionService:BindAction(name: string, fn, _touch, ...)
	Mock.Actions[name] = fn
end
function ContextActionService:SetTitle() end

local MarketplaceService = makeService("MarketplaceService")
MarketplaceService.PromptGamePassPurchaseFinished = Signal.new()
function MarketplaceService:UserOwnsGamePassAsync()
	return false
end

local AnalyticsService = makeService("AnalyticsService")
Mock.Analytics = {}
function AnalyticsService:LogCustomEvent(_player, name)
	table.insert(Mock.Analytics, name)
end
function AnalyticsService:LogOnboardingFunnelStepEvent() end

local TeleportService = makeService("TeleportService")
Mock.Teleports = {}
function TeleportService:ReserveServer(placeId)
	return "reserved-" .. tostring(placeId)
end
function TeleportService:TeleportToPrivateServer(placeId, code, players, _spawn, data)
	table.insert(Mock.Teleports, { PlaceId = placeId, Code = code, Players = players, Data = data })
end

local game = newInstance("DataModel")
game.JobId = ""
game.PlaceId = 12345
function game:GetService(name: string)
	local service = services[name]
	if not service then
		error("Mock: service not mocked: " .. name)
	end
	return service
end
Mock.closeCallbacks = {}
function game:BindToClose(fn)
	table.insert(Mock.closeCallbacks, fn)
end

-- ===== Players and characters =====

local nextUserId = 1000
function Mock.newPlayer(name: string)
	nextUserId += 1
	local player = newInstance("Player")
	player.Name = name
	player.UserId = nextUserId
	player.CharacterAdded = Signal.new()
	player.JoinData = nil -- tests set { TeleportData = ... } before addPlayer
	function player:GetJoinData()
		return self.JoinData or {}
	end
	player.Parent = Players
	local gui = newInstance("PlayerGui")
	gui.Name = "PlayerGui"
	gui.Parent = player
	local scripts = newInstance("Folder")
	scripts.Name = "PlayerScripts"
	scripts.Parent = player
	local module = newInstance("ModuleScript")
	module.Name = "PlayerModule"
	module._path = "PlayerModule"
	module._source = "return { GetControls = function() return { GetMoveVector = function() return Mock_moveVector() end } end }"
	module.Parent = scripts
	function player:Kick(message: string)
		report("KICK", name .. ": " .. tostring(message))
	end
	return player
end

function Mock.addPlayer(player)
	table.insert(Players.list, player)
	Players.PlayerAdded:Fire(player)
end

function Mock.removePlayer(player)
	Players.PlayerRemoving:Fire(player)
	local at = table.find(Players.list, player)
	if at then
		table.remove(Players.list, at)
	end
	player.Parent = nil
end

function Mock.spawnCharacter(player, position)
	local character = newInstance("Model")
	character.Name = player.Name
	local root = newInstance("Part")
	root.Name = "HumanoidRootPart"
	root.Position = position
	root.Parent = character
	local humanoid = newInstance("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.FloorMaterial = Enum.Material.Plastic
	humanoid.MoveDirection = Vector3.zero
	humanoid.PlatformStand = false
	humanoid.WalkSpeed = 16
	humanoid.Health = 100
	humanoid.Parent = character
	-- A minimal R15-style rig: the joints the procedural pose drives, plus the default Animate script it must silence.
	local lowerTorso = newInstance("Part")
	lowerTorso.Name = "LowerTorso"
	lowerTorso.Parent = character
	for _, jointName in
		{ "Waist", "Neck", "RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow", "RightHip", "LeftHip", "RightKnee", "LeftKnee" }
	do
		local motor = newInstance("Motor6D")
		motor.Name = jointName
		motor.Parent = lowerTorso
	end
	local animate = newInstance("LocalScript")
	animate.Name = "Animate"
	animate.Disabled = false
	animate.Parent = character
	player.Character = character
	player.CharacterAdded:Fire(character)
	return character
end

-- ===== Module loading =====

local globalsBase

local function buildEnv(scriptInstance)
	local env = setmetatable({
		Mock_moveVector = function()
			return Mock.moveVector or Vector3.zero
		end,
		task = task,
		game = game,
		Instance = Instance,
		Vector3 = Vector3,
		Vector2 = Vector2,
		CFrame = CFrame,
		Color3 = Color3,
		UDim = UDim,
		UDim2 = UDim2,
		ColorSequence = ColorSequence,
		NumberSequence = NumberSequence,
		NumberSequenceKeypoint = NumberSequenceKeypoint,
		NumberRange = NumberRange,
		Enum = Enum,
		Content = {
			fromObject = function(object)
				return object
			end,
			fromUri = function(uri)
				return uri
			end,
		},
		TweenInfo = {
			new = function()
				return {}
			end,
		},
		Random = Random,
		RaycastParams = {
			new = function()
				return {}
			end,
		},
		script = scriptInstance,
		typeof = function(v)
			if type(v) == "table" and rawget(v, "_type") then
				return rawget(v, "_type")
			elseif type(v) == "table" and getmetatable(v) == Instance then
				return "Instance"
			end
			return type(v)
		end,
		warn = function(...)
			local parts = {}
			for _, v in { ... } do
				table.insert(parts, tostring(v))
			end
			table.insert(Sched.warnings, table.concat(parts, " "))
			print(string.format("  [warn @%.1fs] %s", Sched.time, table.concat(parts, " ")))
		end,
		os = setmetatable({
			clock = function()
				return Sched.time
			end,
			time = function()
				return 1700000000 + math.floor(Sched.time)
			end,
		}, { __index = os }),
	}, { __index = _G })
	return env
end

local moduleCache = {}

local function loadModule(inst)
	if moduleCache[inst] ~= nil then
		return moduleCache[inst].value
	end
	local entry = { value = nil }
	moduleCache[inst] = entry
	local fn, err = loadstring(inst._source, "=" .. inst._path)
	if not fn then
		error("compile error in " .. inst._path .. ": " .. tostring(err))
	end
	local env = buildEnv(inst)
	env.require = function(target)
		if type(target) == "table" and target.ClassName == "ModuleScript" then
			return loadModule(target)
		end
		error("Mock require: not a ModuleScript: " .. tostring(target))
	end
	setfenv(fn, env)
	entry.value = fn()
	return entry.value
end

-- Builds the Rojo tree from the bundle ({ path, kind, source } entries).
function Mock.buildTree(bundle)
	local roots = {
		ReplicatedStorage = ReplicatedStorage,
		ServerScriptService = ServerScriptService,
		StarterPlayer = StarterPlayer,
	}
	local scripts = {}
	for _, entry in bundle do
		local parts = string.split(entry.path, "/")
		local node = roots[parts[1]]
		for i = 2, #parts do
			local child = node:FindFirstChild(parts[i])
			if not child then
				local isLeaf = i == #parts
				local class = if isLeaf and entry.kind ~= "Folder" then entry.kind else "Folder"
				child = newInstance(class)
				child.Name = parts[i]
				child.Parent = node
			end
			node = child
		end
		if entry.kind ~= "Folder" and entry.kind ~= "RemoteEvent" then
			node._source = entry.source
			node._path = entry.path
		end
		if entry.kind == "Script" or entry.kind == "LocalScript" then
			table.insert(scripts, node)
		end
	end
	return scripts
end

function Mock.runScript(inst)
	local fn, err = loadstring(inst._source, "=" .. inst._path)
	if not fn then
		error("compile error in " .. inst._path .. ": " .. tostring(err))
	end
	local env = buildEnv(inst)
	env.require = function(target)
		return loadModule(target)
	end
	setfenv(fn, env)
	task.spawn(fn)
end

-- ===== Time =====

-- Advances the virtual clock by dt, running due tasks and firing frame signals.
function Mock.step(dt: number)
	Sched.time += dt
	local due = {}
	local remaining = {}
	for _, item in Sched.queue do
		if item.at <= Sched.time then
			table.insert(due, item)
		else
			table.insert(remaining, item)
		end
	end
	Sched.queue = remaining
	table.sort(due, function(a, b)
		return a.at < b.at
	end)
	for _, item in due do
		if item.co then
			resume(item.co)
		else
			task.spawn(item.fn, table.unpack(item.args, 1, item.args.n))
		end
	end
	for _, fn in table.clone(Mock.renderSteps) do
		fn(dt)
	end
	RunService.PreSimulation:Fire(dt)
	RunService.Heartbeat:Fire(dt)
	RunService.RenderStepped:Fire(dt)
end

Mock.Players = Players
Mock.Workspace = Workspace
Mock.ReplicatedStorage = ReplicatedStorage
Mock.UserInputService = UserInputService
Mock.RunService = RunService
Mock.StarterPlayer = StarterPlayer
Mock.ServerScriptService = ServerScriptService
Mock.Vector3 = Vector3
Mock.Instance = Instance
Mock.Enum = Enum
Mock.loadModule = loadModule
Mock.task = task

return Mock

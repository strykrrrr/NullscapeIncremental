-- Config: central tuning values shared by server and client.

local Config = {}

Config.DataVersion = 1
Config.DataStoreName = "PlayerData_v1"
Config.AutosaveInterval = 120 -- seconds between background saves
Config.SessionLockTimeout = 1800 -- seconds before a lock left by a crashed server is ignored
Config.LoadRetries = 5
Config.LoadRetryDelay = 2 -- seconds between lock attempts
Config.ShutdownSaveTimeout = 25 -- seconds BindToClose waits for saves

Config.Currencies = { "Gifts", "Gold", "Embers", "Shards", "Tokens" }

-- Fresh data for a new player. BigNum values are stored as "mantissa;exponent" strings.
function Config.NewData()
	local currencies = {}
	for _, name in Config.Currencies do
		currencies[name] = "0;0"
	end
	return {
		Version = Config.DataVersion,
		Currencies = currencies,
		Stats = {
			Depth = 1,
			HighestDepth = 1,
			TotalGifts = "0;0",
			HighestCurseWeight = 0,
		},
		GiftUpgrades = {}, -- [upgradeId] = level
		Items = {}, -- [itemId] = stacks
		Trees = { Embers = {}, Shards = {} }, -- [nodeId] = level
		Classes = { Owned = { Runner = true, Vaulter = true }, Equipped = "Runner", Mastery = {} },
		Badges = {},
		Settings = { NumberFormat = "Suffix", ReduceEffects = false, AutoBank = false },
		LastOnline = 0,
	}
end

return Config

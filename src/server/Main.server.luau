-- Server entry point: starts every service in dependency order.
local Services = script.Parent:WaitForChild("Services")

require(Services.DataService).Start()
require(Services.EconomyService).Start()
require(Services.OfferService).Start()
require(Services.PrestigeService).Start()
require(Services.SettingsService).Start()
local PlotService = require(Services.PlotService)
PlotService.Start()
require(Services.ClassService).Start(function(player, ability)
	PlotService.OnAbility(player, ability)
end)

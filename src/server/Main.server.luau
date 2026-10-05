-- Server entry point: starts every service in dependency order.
local Services = script.Parent:WaitForChild("Services")

require(Services.DataService).Start()
require(Services.EconomyService).Start()
require(Services.PlotService).Start()

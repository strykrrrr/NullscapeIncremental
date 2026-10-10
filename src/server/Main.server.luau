-- Server entry point: starts every service in dependency order.
local Services = script.Parent:WaitForChild("Services")

require(Services.EnvironmentService).Start()
require(Services.DataService).Start()
require(Services.EconomyService).Start()
require(Services.PlotService).Start()
require(Services.DebugService).Start()

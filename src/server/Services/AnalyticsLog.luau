-- AnalyticsLog: thin pcall wrapper over AnalyticsService so a logging failure can never break gameplay.
-- Events follow the design doc's analytics table (tutorial steps, firsts, depth, falls/hits, curses, purchases).

local AnalyticsService = game:GetService("AnalyticsService")

local AnalyticsLog = {}

local firsts: { [Player]: { [string]: boolean } } = {}

function AnalyticsLog.Event(player: Player, name: string, value: number?, fields: { [string]: string }?)
	pcall(function()
		AnalyticsService:LogCustomEvent(player, name, value or 1, fields)
	end)
end

-- Logs a milestone once per session (first collapse, first Ignite...).
function AnalyticsLog.First(player: Player, name: string)
	firsts[player] = firsts[player] or {}
	if not firsts[player][name] then
		firsts[player][name] = true
		AnalyticsLog.Event(player, "First_" .. name)
	end
end

function AnalyticsLog.TutorialStep(player: Player, step: number, name: string)
	pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
	end)
end

function AnalyticsLog.Cleanup(player: Player)
	firsts[player] = nil
end

return AnalyticsLog

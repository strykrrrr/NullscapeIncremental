local Config = require("../shared/Config")
local ContactMath = require("../shared/ContactMath")

return function(test, expect)
	test("contact: a touch is checked against the recent path, not just the last position", function()
		local trail = {}
		ContactMath.Record(trail, 0, 0, 3, 0)
		ContactMath.Record(trail, 0.1, 4, 3, 0)
		ContactMath.Record(trail, 0.2, 8, 3, 0)
		-- The player ran past a gift at x = 4, z = 2 and is now 8 studs on: the path still came within 2 studs.
		local d = ContactMath.PathDistance(trail, { 0.3, 12, 3, 0 }, 4, 3, 2)
		expect(math.abs(d - 2) < 1e-6, "path distance " .. d)
		expect(ContactMath.PathDistance({}, { 0, 12, 3, 0 }, 4, 3, 2) > 8, "with no trail only the current position counts")
	end)

	test("contact: the trail keeps only the lag window and starts over after a teleport", function()
		local trail = {}
		local window = Config.Contact.LagWindow
		for i = 0, 10 do
			ContactMath.Record(trail, i * 0.1, i, 0, 0)
		end
		expect(trail[1][1] >= 1 - window - 1e-6, "old samples kept")
		ContactMath.Record(trail, 1.1, 10 + Config.Contact.TeleportGap + 1, 0, 0)
		expect(#trail == 1, "a teleport must start a new trail")
		-- A teleport since the last sample is not a path either: a gift between the two places stays out of reach.
		local d = ContactMath.PathDistance({ { 0, 0, 0, 0 } }, { 0.1, 100, 0, 0 }, 50, 0, 0)
		expect(d >= 50 - 1e-6, "teleport segment counted as a path")
	end)

	test("contact: golden gifts at risk only count during the collapse", function()
		expect(ContactMath.GiftCollectable(false, false, "Gathering"))
		expect(not ContactMath.GiftCollectable(true, false, "Gathering"))
		expect(ContactMath.GiftCollectable(true, false, "Collapsing"))
		expect(ContactMath.GiftCollectable(true, true, "Gathering"), "instant golden gifts pay any time")
	end)

	test("contact: pads launch with their configured speed", function()
		expect(ContactMath.PadLaunch("Bounce") == Config.Gifts.BounceVelocity)
		expect(ContactMath.PadLaunch("Lift") == Config.Vertical.PadVelocity)
		expect(ContactMath.PadLaunch("Plain") == nil and ContactMath.PadLaunch(nil) == nil)
	end)

	test("contact: enemy hitboxes are slightly smaller and only hurt in their dangerous state", function()
		local r = Config.Enemies.Wisp.Radius
		expect(ContactMath.HitRadius("Wisp") < r and ContactMath.HitRadius("Wisp") > r * 0.7)
		expect(ContactMath.Touching("Wisp", ContactMath.HitRadius("Wisp") - 0.01, 0, 0, 0))
		expect(not ContactMath.Touching("Wisp", r - 0.01, 0, 0, 0), "the edge of the old hitbox no longer hits")
		expect(not ContactMath.Touching("Wisp", 0, Config.Contact.EnemyHeight + 1, 0, 0), "too far above")
		expect(ContactMath.Touching("Wisp", r - 0.01, 0, 0, 1), "slack widens the reach")
		expect(ContactMath.TouchHurts("Wisp", "Idle") and ContactMath.TouchHurts("Echo", nil))
		expect(ContactMath.TouchHurts("Mine", "Armed") and not ContactMath.TouchHurts("Mine", "Idle"))
		expect(ContactMath.TouchHurts("Hopper", "Act") and not ContactMath.TouchHurts("Hopper", "Telegraph"))
		expect(not ContactMath.TouchHurts("Sentry", "Act") and not ContactMath.TouchHurts("Hollow", "Idle"))
	end)
	test("contact: a claim that is only too far waits PendingWindow, then is refused", function()
		local window = Config.Contact.PendingWindow
		expect(ContactMath.ClaimVerdict(true, 0, 0) == "accept")
		expect(ContactMath.ClaimVerdict(false, 0, window * 0.5) == "wait")
		expect(ContactMath.ClaimVerdict(true, 0, window * 0.9) == "accept", "a held claim is taken once in reach")
		expect(ContactMath.ClaimVerdict(false, 0, window) == "refuse")
		expect(window <= 0.5 and Config.Contact.ReachMargin <= 2, "anti-cheat: the claim slack must stay small")
	end)
	test("contact: slide / airborne count for StateGrace after the server last saw them", function()
		local grace = Config.Contact.StateGrace
		expect(ContactMath.Recently(true, -math.huge, 10))
		expect(ContactMath.Recently(false, 10 - grace * 0.5, 10))
		expect(not ContactMath.Recently(false, 10 - grace * 2, 10))
	end)
end

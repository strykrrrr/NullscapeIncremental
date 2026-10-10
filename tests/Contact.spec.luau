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

	test("contact: golden gifts only count during the collapse, normal ones while the round runs", function()
		expect(ContactMath.GiftCollectable(false, "Gathering") and ContactMath.GiftCollectable(false, "Collapsing"))
		expect(not ContactMath.GiftCollectable(false, "Intro") and not ContactMath.GiftCollectable(false, "Banked"))
		expect(not ContactMath.GiftCollectable(true, "Gathering"))
		expect(ContactMath.GiftCollectable(true, "Collapsing"))
	end)

	test("contact: reach includes the server's slack", function()
		expect(ContactMath.WithinReach(6 + Config.Collect.Slack, 6))
		expect(not ContactMath.WithinReach(6 + Config.Collect.Slack + 0.01, 6))
	end)

	test("contact: pads launch with their configured speed", function()
		expect(ContactMath.PadLaunch("Bounce") == Config.Gifts.BounceVelocity)
		expect(ContactMath.PadLaunch("Lift") == Config.Vertical.PadVelocity)
		expect(ContactMath.PadLaunch("Plain") == nil and ContactMath.PadLaunch(nil) == nil)
	end)

end

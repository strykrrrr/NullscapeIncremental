-- Minimal test runner: each spec file returns function(test, expect).
local failures, total = 0, 0

local function test(name: string, fn: () -> ())
	total += 1
	local ok, err = pcall(fn)
	if not ok then
		failures += 1
		print("FAIL " .. name .. "\n     " .. tostring(err))
	end
end

local function expect(cond: boolean, message: string?)
	if not cond then
		error(message or "expectation failed", 2)
	end
end

for _, spec in
	{
		"./BigNum.spec",
		"./Formatter.spec",
		"./UpgradeMath.spec",
		"./Multipliers.spec",
		"./EconomyMath.spec",
		"./TileGen.spec",
		"./RoundLogic.spec",
		"./Movement.spec",
		"./Classes.spec",
		"./Enemies.spec",
		"./Prestige.spec",
		"./Systems.spec",
		"./CharacterController.spec",
		"./Pose.spec",
		"./Trials.spec",
		"./SpriteShapes.spec",
		"./Contact.spec",
		"./VFX.spec",
		"./GiftPattern.spec",
	}
do
	require(spec)(test, expect)
end

print(string.format("%d/%d tests passed", total - failures, total))
if failures > 0 then
	error("tests failed")
end

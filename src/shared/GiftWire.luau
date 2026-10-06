-- GiftWire: the packed form gift spawns travel in over StateSync (the "Gifts" message), so thousands of gifts cost one
-- flat number array instead of thousands of tables. Owns the kind codes and the read-side validation. Pure: never
-- sends anything. Called by GiftReplicator (server, packing) and GiftField (client, unpacking).

local GiftWire = {}

GiftWire.Stride = 5 -- id, x, y, z, flags
GiftWire.Kinds = { "Normal", "Golden", "Prism", "Void", "Cracked" }

local INSTANT_FLAG = 16 -- added to the kind code for rare / rush gold that pays on pickup
local CODES: { [string]: number } = {}
for code, kind in GiftWire.Kinds do
	CODES[kind] = code
end

export type Entry = { Id: number, X: number, Y: number, Z: number, Kind: string, Instant: boolean }

-- Appends one gift to `out`.
function GiftWire.Append(out: { number }, id: number, position: Vector3, kind: string, instant: boolean)
	local n = #out
	out[n + 1], out[n + 2], out[n + 3], out[n + 4] = id, position.X, position.Y, position.Z
	out[n + 5] = (CODES[kind] or 1) + (if instant then INSTANT_FLAG else 0)
end

-- The gift starting at `index` (1, 1 + Stride, ...), or nil if that slot is malformed.
function GiftWire.Read(packed: { any }, index: number): Entry?
	local id, x, y, z, flags = packed[index], packed[index + 1], packed[index + 2], packed[index + 3], packed[index + 4]
	if type(id) ~= "number" or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" or type(flags) ~= "number" then
		return nil
	end
	local instant = flags >= INSTANT_FLAG
	local kind = GiftWire.Kinds[if instant then flags - INSTANT_FLAG else flags]
	if not kind then
		return nil
	end
	return { Id = id, X = x, Y = y, Z = z, Kind = kind, Instant = instant }
end

return GiftWire

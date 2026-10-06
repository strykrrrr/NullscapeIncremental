-- GiftGrid: a flat spatial hash of gift ids (x/z cells), so "gifts near this point" costs a few cells instead of a scan
-- of every gift on the plot. Stores only ids and their cell; the caller keeps positions and checks exact distances.
-- Pure. Called by GiftField (client) and the tests.

local GiftGrid = {}
GiftGrid.__index = GiftGrid

local ROW = 1048576 -- 2^20: cell keys stay unique while |cell z| < 2^19

export type Grid = typeof(setmetatable(
	{} :: { Size: number, Cells: { [number]: { [number]: boolean } }, Where: { [number]: number } },
	GiftGrid
))

function GiftGrid.new(cellSize: number): Grid
	return setmetatable({ Size = cellSize, Cells = {}, Where = {} }, GiftGrid)
end

local function cellKey(cx: number, cz: number): number
	return cx * ROW + cz
end

function GiftGrid.Insert(self: Grid, id: number, x: number, z: number)
	GiftGrid.Remove(self, id)
	local key = cellKey(math.floor(x / self.Size), math.floor(z / self.Size))
	local cell = self.Cells[key]
	if not cell then
		cell = {}
		self.Cells[key] = cell
	end
	cell[id] = true
	self.Where[id] = key
end

function GiftGrid.Remove(self: Grid, id: number)
	local key = self.Where[id]
	if not key then
		return
	end
	self.Where[id] = nil
	local cell = self.Cells[key]
	cell[id] = nil
	if next(cell) == nil then
		self.Cells[key] = nil
	end
end

function GiftGrid.Clear(self: Grid)
	table.clear(self.Cells)
	table.clear(self.Where)
end

-- Calls `visit(id)` for every id in the cells that overlap the square around (x, z) with half-width `radius`.
function GiftGrid.Query(self: Grid, x: number, z: number, radius: number, visit: (number) -> ())
	local size = self.Size
	for cx = math.floor((x - radius) / size), math.floor((x + radius) / size) do
		for cz = math.floor((z - radius) / size), math.floor((z + radius) / size) do
			local cell = self.Cells[cellKey(cx, cz)]
			if cell then
				for id in cell do
					visit(id)
				end
			end
		end
	end
end

return GiftGrid

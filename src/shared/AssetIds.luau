-- AssetIds: the art kit's meshes (assets/blender/kit.py, uploaded with tools/art/upload.py). Generated from
-- assets/blender/out/manifest.json and the uploaded mesh ids: each prop part has its mesh, its size in studs and its
-- centre's offset from the prop's origin (the base of the prop, studs; Y up). PropBuilder assembles props from these.
-- Re-generate after changing kit.py: build, upload, then read the mesh ids in Studio (InsertService:LoadAsset).

local AssetIds = {}

AssetIds.Models = {
	Gift = 112216208087214,
	GoldenGift = 108723510574844,
	Beacon = 121476411013575,
	HubCrest = 99405171380429,
	Debris = 133620606730159,
}

AssetIds.Props = {
	Gift = {
		Body = { Mesh = "rbxassetid://84264158417043", Size = Vector3.new(2.2, 2.2, 2.2), Offset = Vector3.new(0, 0, -0) },
		Ribbon = { Mesh = "rbxassetid://127120328500276", Size = Vector3.new(2.32, 2.32, 2.32), Offset = Vector3.new(0, 0, -0) },
		Bow = { Mesh = "rbxassetid://115744297667384", Size = Vector3.new(1.8086, 1.1474, 1.8086), Offset = Vector3.new(0, 1.512, -0) },
	},
	GoldenGift = {
		Body = { Mesh = "rbxassetid://99732680241271", Size = Vector3.new(2.6, 2.6, 2.6), Offset = Vector3.new(0, 0, -0) },
		Bands = { Mesh = "rbxassetid://124966355586033", Size = Vector3.new(2.74, 2.74, 2.74), Offset = Vector3.new(0, 0, -0) },
		Gem = { Mesh = "rbxassetid://78574902648157", Size = Vector3.new(1.664, 1.612, 1.664), Offset = Vector3.new(0, 2.548, -0) },
	},
	Beacon = {
		Base = { Mesh = "rbxassetid://134005883001201", Size = Vector3.new(4.5033, 1.8, 5.08), Offset = Vector3.new(0, 0.9, -0) },
		Pillar = { Mesh = "rbxassetid://120002348975038", Size = Vector3.new(2.4167, 9, 2.7105), Offset = Vector3.new(0, 6.3, -0) },
		Collar = { Mesh = "rbxassetid://103148321794901", Size = Vector3.new(2.9445, 5.15, 3.34), Offset = Vector3.new(0, 13.375, -0) },
		Cage = { Mesh = "rbxassetid://85685934531640", Size = Vector3.new(2.844, 3, 3.18), Offset = Vector3.new(0, 13.25, -0) },
		Core = { Mesh = "rbxassetid://103780451314896", Size = Vector3.new(1.7, 2.2, 1.7), Offset = Vector3.new(0, 13.25, -0) },
	},
	HubCrest = {
		Ring = { Mesh = "rbxassetid://110302367975040", Size = Vector3.new(15.9, 0.2, 15.9), Offset = Vector3.new(0, 0, -0) },
	},
	Debris = {
		Rock1 = {
			Mesh = "rbxassetid://73657475273664",
			Size = Vector3.new(1.9302, 1.7148, 1.7714),
			Offset = Vector3.new(-0.1103, 0.0154, 0.1372),
		},
		Rock2 = {
			Mesh = "rbxassetid://131514167277007",
			Size = Vector3.new(2.0236, 1.4989, 1.8993),
			Offset = Vector3.new(-0.0355, -0.0142, -0.0433),
		},
		Rock3 = {
			Mesh = "rbxassetid://87400218491378",
			Size = Vector3.new(1.9506, 1.6231, 1.9203),
			Offset = Vector3.new(0.0884, -0.0332, -0.0857),
		},
	},
}

return AssetIds

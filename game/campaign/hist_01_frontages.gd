extends RefCounted
## Authored frontage centres from the original Old Center region; no inferred
## target IDs or evidence from Depot practice. [id, East, North, Up] in metres.
const ORIGIN_ENU := [500000, 7400000, 100]
const FRONTAGES := [
	["facade_01",500020,7400005,101],
	["facade_02",500030,7400005,101],
	["facade_03",500040,7400005,101],
	["facade_04",500050,7400005,101],
	["facade_05",500060,7400005,101],
	["facade_06",500070,7400005,101],
	["facade_07",500080,7400005,101],
	["facade_08",500090,7400005,101],
	["facade_09",500100,7400005,101],
	["facade_10",500110,7400005,101],
	["facade_11",500120,7400005,101],
	["facade_12",500130,7400005,101],
	["facade_13",500140,7400005,101],
	["facade_14",500150,7400005,101],
	["facade_15",500160,7400005,101],
	["facade_16",500170,7400005,101],
	["facade_17",500180,7400005,101],
	["facade_18",500190,7400005,101],
	["facade_19",500200,7400005,101],
	["facade_20",500210,7400005,101],
]


static func local_position(frontage: Array) -> Vector3:
	return Vector3(frontage[1] - ORIGIN_ENU[0],
		frontage[3] - ORIGIN_ENU[2], -(frontage[2] - ORIGIN_ENU[1]))

-- Table copying function because the table library maintains links even with the copy and merge functions -.-
function table_copy(src)
	local this_table = T {};
	for k, v in pairs(src) do
		if (type(v) == 'table') then
			this_table[k] = T {};
			this_table[k] = table_copy(v);
		else
			this_table[k] = v;
		end
	end
	return this_table;
end
function table_merge(target,src)
	for k, v in pairs(src) do
		if (type(v) == 'table') then
			if (type(target[k]) ~= 'table') then target[k] = T {}; end
			table_merge(target[k],v);
		else
			target[k] = v;
		end
	end
end

local data = T {};

data.clamming_hq_body = T {
	-- In-game item.Id for the HQ clamming tops that "Reduce clamming incidents". (Halves the chance of the 'something jumps in you bucket' incident, apparently).
	-- Icons are only different by gender so just need the 2 to cover all of them.
	14457, -- Hume Gilet +1 (Hume M)
	14458, -- Home Top +1 (Hume F)
	14459, -- Elvaan Gilet +1 (Elvaan M)
	14460, -- Elvaan Top +1 (Elvaan F)
	14461, -- Tarutaru Maillot +1 (Taru M)
	14472, -- Tarutaru Top +1 (Taru F) (No idea why the Id's are out of order like this...)
	14462, -- Mithra Top +1 (Mithra)
	14463, -- Galk Gilet +1 (Galka)
};

data.clamming_hq_legs = T {
	-- In-game item.Id for the HQ clamming bottoms that "Improve clamming results". (Apparently makes the higher value stuff slightly more common).
	-- Icons are only different by gender so just need the 2 to cover all of them.
	15415, -- Hume Trunks +1 (Hume M)
	15416, -- Hume Short +1 (Hume F)
	15417, -- Elvaan Trunks +1 (Elvaan M)
	15418, -- Elvaan Shorts +1 (Elvaan F)
	15419, -- Tarutaru Trunks +1 (Taru M)
	15424, -- Tarutaru Shorts +1 (Taru F) (Again out of order, did they forget to add Taru F stuff at first?)
	15420, -- Mithra Shorts +1 (Mithra)
	15421, -- Galka Trunks +1 (Galka)
};

data.clamming_tp_body = T {
	-- In-game item.Id for the HQ swimwear top that teleports to Bibiki Bay.
	-- Icons are only different by gender so just need the 2 to cover all of them.
	11273, -- Custom Gilet +1 (Hume M)
	11274, -- Custom Top +1 (Hume F)
	11275, -- Magna Gilet +1 (Taru M)
	11276, -- Magna Top +1 (Taru F)
	11277, -- Wonder Maillot +1 (Elvaan M)
	11278, -- Wonder Top +1 (Elvaan F)
	11279, -- Savage Top +1 (Mithra)
	11280, -- Elder Gilet +1 (Galka)
};

data.purgonorgo_boundaries = T {
	-- In-game if your x/y position is within these boundaries while in Bibiki Bay then you are on Purgonorgo Island.
	min_x = -700,
	max_x = -100,
	min_y = -1000,
	max_y = -300,
};

data.items_data = T {
	[485] =		{ name = { ['EN'] = 'Bkn. Willow Rod',	['JP'] = '折れたヤナギの釣竿',	}, disabled = {false},	weight = {6},	vendor_low = {0},		vendor_high = {0},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[507] =		{ name = { ['EN'] = 'Goblin Mail',		['JP'] = 'ゴブリンメイル',		}, disabled = {false},	weight = {6},	vendor_low = {0},		vendor_high = {0},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[510] =		{ name = { ['EN'] = 'Goblin Armor',		['JP'] = 'ゴブリンアーマー',		}, disabled = {false},	weight = {6},	vendor_low = {0},		vendor_high = {0},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[511] =		{ name = { ['EN'] = 'Goblin Mask',		['JP'] = 'ゴブリンマスク',		}, disabled = {false},	weight = {6},	vendor_low = {0},		vendor_high = {0},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[624] =		{ name = { ['EN'] = 'Pamtam Kelp',		['JP'] = 'パムタム海苔',		}, disabled = {false},	weight = {6},	vendor_low = {8},		vendor_high = {8},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[690] =		{ name = { ['EN'] = 'Elm Log',			['JP'] = 'エルム原木',			}, disabled = {false},	weight = {6},	vendor_low = {384},		vendor_high = {393},	ah_value = {0},	use_ah = {false},	skill = {101},	},
	[691] =		{ name = { ['EN'] = 'Maple Log',		['JP'] = 'メープル原木',		}, disabled = {false},	weight = {6},	vendor_low = {15},		vendor_high = {16},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[703] =		{ name = { ['EN'] = 'Petrified Log',	['JP'] = '埋れ木',			}, disabled = {false},	weight = {6},	vendor_low = {2150},	vendor_high = {2203},	ah_value = {0},	use_ah = {false},	skill = {101},	},
	[864] =		{ name = { ['EN'] = 'Fish Scales',		['JP'] = '魚の鱗',			}, disabled = {false},	weight = {3},	vendor_low = {24},		vendor_high = {26},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[868] =		{ name = { ['EN'] = 'Pugil Scales',		['JP'] = '陸魚の鱗',			}, disabled = {false},	weight = {3},	vendor_low = {24},		vendor_high = {26},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[881] =		{ name = { ['EN'] = 'Crab Shell',		['JP'] = '陸ガニの甲殻',		}, disabled = {false},	weight = {6},	vendor_low = {383},		vendor_high = {392},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[885] =		{ name = { ['EN'] = 'Turtle Shell',		['JP'] = '海亀の甲羅',		}, disabled = {false},	weight = {6},	vendor_low = {1224},	vendor_high = {1254},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[887] =		{ name = { ['EN'] = 'Coral Fragment',	['JP'] = '珊瑚のかけら',		}, disabled = {false},	weight = {6},	vendor_low = {1750},	vendor_high = {1793},	ah_value = {0},	use_ah = {false},	skill = {10},	},
	[888] =		{ name = { ['EN'] = 'Seashell',			['JP'] = '貝殻',				}, disabled = {false},	weight = {6},	vendor_low = {30},		vendor_high = {33},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[936] =		{ name = { ['EN'] = 'Rock Salt',		['JP'] = '岩塩',				}, disabled = {false},	weight = {6},	vendor_low = {4},		vendor_high = {4},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[1193] =	{ name = { ['EN'] = 'H.Q. Crab Shell',	['JP'] = '上質な陸ガニの甲殻',	}, disabled = {false},	weight = {6},	vendor_low = {3325},	vendor_high = {3408},	ah_value = {0},	use_ah = {false},	skill = {20},	},
	[1311] =	{ name = { ['EN'] = 'Oxblood',			['JP'] = 'オックスブラッド',		}, disabled = {false},	weight = {6},	vendor_low = {13250},	vendor_high = {13581},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[1446] =	{ name = { ['EN'] = 'Lacquer Tree Log',	['JP'] = 'ラッカー原木',		}, disabled = {false},	weight = {6},	vendor_low = {3500},	vendor_high = {3587},	ah_value = {0},	use_ah = {false},	skill = {101},	},
	[1586] =	{ name = { ['EN'] = 'Titanictus Shell',	['JP'] = '甲冑魚の甲殻',		}, disabled = {false},	weight = {6},	vendor_low = {350},		vendor_high = {358},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[1587] =	{ name = { ['EN'] = 'H.Q. Pugil Scls.',	['JP'] = '上質な魚の鱗',		}, disabled = {false},	weight = {6},	vendor_low = {260},		vendor_high = {266},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[1618] =	{ name = { ['EN'] = 'Uragnite Shell',	['JP'] = 'ウラグナイトの殻',		}, disabled = {false},	weight = {6},	vendor_low = {1500},	vendor_high = {1537},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[1654] =	{ name = { ['EN'] = 'Igneous Rock',		['JP'] = '火成岩',			}, disabled = {false},	weight = {35},	vendor_low = {174},		vendor_high = {178},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[1889] =	{ name = { ['EN'] = 'White Sand',		['JP'] = '白砂',				}, disabled = {false},	weight = {7},	vendor_low = {258},		vendor_high = {264},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[4318] =	{ name = { ['EN'] = 'Bibiki Urchin',	['JP'] = 'ビビキーアーチン',		}, disabled = {false},	weight = {6},	vendor_low = {750},		vendor_high = {768},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[4325] =	{ name = { ['EN'] = 'Hobgoblin Pie',	['JP'] = 'ホブゴブリンパイ',		}, disabled = {false},	weight = {6},	vendor_low = {150},		vendor_high = {165},	ah_value = {0},	use_ah = {false},	skill = {101},	},
	[4328] =	{ name = { ['EN'] = 'Hobgoblin Bread',	['JP'] = 'ホブゴブリンパン',		}, disabled = {false},	weight = {6},	vendor_low = {90},		vendor_high = {99},		ah_value = {0},	use_ah = {false},	skill = {101},	},
	[4361] =	{ name = { ['EN'] = 'Nebimonite',		['JP'] = 'ネビムナイト',			}, disabled = {false},	weight = {6},	vendor_low = {52},		vendor_high = {57},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[4468] =	{ name = { ['EN'] = 'Pamamas',			['JP'] = 'パママ',			}, disabled = {false},	weight = {6},	vendor_low = {20},		vendor_high = {22},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[4484] =	{ name = { ['EN'] = 'Shall Shell',		['JP'] = 'シャル貝',			}, disabled = {false},	weight = {6},	vendor_low = {300},		vendor_high = {307},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[5122] =	{ name = { ['EN'] = 'Bibiki Slug',		['JP'] = 'ビビキースラッグ',		}, disabled = {false},	weight = {3},	vendor_low = {10},		vendor_high = {11},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[5123] =	{ name = { ['EN'] = 'Jacknife',			['JP'] = 'ジャックナイフ',		}, disabled = {false},	weight = {11},	vendor_low = {53},		vendor_high = {58},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[5124] =	{ name = { ['EN'] = 'Tropical Clam',	['JP'] = 'トロピカルクラム',		}, disabled = {false},	weight = {20},	vendor_low = {5100},	vendor_high = {5227},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[5131] =	{ name = { ['EN'] = 'Vongola Clam',		['JP'] = 'ボンゴラ',			}, disabled = {false},	weight = {6},	vendor_low = {192},		vendor_high = {196},	ah_value = {0},	use_ah = {false},	skill = {0},	},
	[5187] =	{ name = { ['EN'] = 'Elshimo Coconut',	['JP'] = 'エルシモパームの実',	}, disabled = {false},	weight = {6},	vendor_low = {43},		vendor_high = {47},		ah_value = {0},	use_ah = {false},	skill = {0},	},
	[17296] =	{ name = { ['EN'] = 'Pebble',			['JP'] = '石つぶて',			}, disabled = {false},	weight = {7},	vendor_low = {1},		vendor_high = {1},		ah_value = {0},	use_ah = {false},	skill = {0},	},
};

data.server_items_data = T { -- Server specific modifications. Only HorizoXI for now.
	horizon = T { -- Merge this into a fresh dataset if the server is detected to be HorizonXI.
		-- These items are usually worth putting on the AH on HorizonXI. Pamtam Kelp can also be good if the price is on the upswing.
		[4361] =	{ ah_value = {300},		use_ah = {true},	}, -- Nebimonite
		[4484] =	{ ah_value = {400},		use_ah = {true},	}, -- Shall Shell
		[507] =		{ ah_value = {1000},	use_ah = {true},	}, -- Goblin Mail
		[510] =		{ ah_value = {50},		use_ah = {true},	}, -- Goblin Armor
		[511] =		{ ah_value = {300},		use_ah = {true},	}, -- Goblin Mask
		[690] =		{ ah_value = {3000},	use_ah = {true},	}, -- Elm Log
		[703] =		{ ah_value = {2500},	use_ah = {true},	}, -- Petrified Log
		[887] =		{ ah_value = {2200},	use_ah = {true},	}, -- Coral Fragment
		[1193] =	{ ah_value = {3500},	use_ah = {true},	}, -- H.Q. Crab Shell
		[1446] =	{ ah_value = {5000},	use_ah = {true},	}, -- Lacquer Tree Log
		[1586] =	{ ah_value = {500},		use_ah = {true},	}, -- Titanictus Shell
		[1587] =	{ ah_value = {500},		use_ah = {true},	}, -- H.Q. Pugil Scls.
		-- Disabled Items
		[4468] =	{ disabled = {true} }, -- Pamamas
		[5187] =	{ disabled = {true} }, -- Elshimo Coconut
		[936] =		{ disabled = {true} }, -- Rock Salt
		[1654] =	{ disabled = {true} }, -- Igneous Rock
	},
};

data.items_count = 35;

data.items_sort = T {
	['EN'] = { -- Alphabetical
		[1] = 5122,		-- Bibiki Slug
		[2] = 4318,		-- Bibiki Urchin
		[3] = 485,		-- Bkn. Willow Rod
		[4] = 887,		-- Coral Fragment
		[5] = 881,		-- Crab Shell
		[6] = 690,		-- Elm Log
		[7] = 5187,		-- Elshimo Coconut
		[8] = 864,		-- Fish Scales
		[9] = 510,		-- Goblin Armor
		[10] = 507,		-- Goblin Mail
		[11] = 511,		-- Goblin Mask
		[12] = 1193,	-- H.Q. Crab Shell
		[13] = 1587,	-- H.Q. Pugil Scls.
		[14] = 4328,	-- Hobgoblin Bread
		[15] = 4325,	-- Hobgoblin Pie
		[16] = 1654,	-- Igneous Rock
		[17] = 5123,	-- Jacknife
		[18] = 1446,	-- Lacquer Tree Log
		[19] = 691,		-- Maple Log
		[20] = 4361,	-- Nebimonite
		[21] = 1311,	-- Oxblood
		[22] = 4468,	-- Pamamas
		[23] = 624,		-- Pamtam Kelp
		[24] = 17296,	-- Pebble
		[25] = 703,		-- Petrified Log
		[26] = 868,		-- Pugil Scales
		[27] = 936,		-- Rock Salt
		[28] = 888,		-- Seashell
		[29] = 4484,	-- Shall Shell
		[30] = 1586,	-- Titanictus Shell
		[31] = 5124,	-- Tropical Clam
		[32] = 885,		-- Turtle Shell
		[33] = 1618,	-- Uragnite Shell
		[34] = 5131,	-- Vongola Clam
		[35] = 1889,	-- White Sand
	},
	['JP'] = { -- According to Google Sheets sort. (The order looks familiar... because it's the same as the in-game auto-sort order).

		[1] = 4318,		-- ビビキーアーチン		Bibiki Urchin
		[2] = 4325,		-- ホブゴブリンパイ		Hobgoblin Pie
		[3] = 4328,		-- ホブゴブリンパン		Hobgoblin Bread
		[4] = 4361,		-- ネビムナイト			Nebimonite
		[5] = 4468,		-- パママ				Pamamas
		[6] = 4484,		-- シャル貝			Shall Shell
		[7] = 5122,		-- ビビキースラッグ		Bibiki Slug
		[8] = 5123,		-- ジャックナイフ			Jacknife
		[9] = 5124,		-- トロピカルクラム		Tropical Clam
		[10] = 5131,	-- ボンゴラ			Vongola Clam
		[11] = 5187,	-- エルシモパームの実		Elshimo Coconut
		[12] = 17296,	-- 石つぶて			Pebble
		[13] = 485,		-- 折れたヤナギの釣竿	Bkn. Willow Rod
		[14] = 507,		-- ゴブリンメイル			Goblin Mail
		[15] = 510,		-- ゴブリンアーマー		Goblin Armor
		[16] = 511,		-- ゴブリンマスク			Goblin Mask
		[17] = 624,		-- パムタム海苔			Pamtam Kelp
		[18] = 690,		-- エルム原木			Elm Log
		[19] = 691,		-- メープル原木			Maple Log
		[20] = 703,		-- 埋れ木			Petrified Log
		[21] = 864,		-- 魚の鱗				Fish Scales
		[22] = 868,		-- 陸魚の鱗			Pugil Scales
		[23] = 881,		-- 陸ガニの甲殻		Crab Shell
		[24] = 885,		-- 海亀の甲羅			Turtle Shell
		[25] = 887,		-- 珊瑚のかけら			Coral Fragment
		[26] = 888,		-- 貝殻				Seashell
		[27] = 936,		-- 岩塩				Rock Salt
		[28] = 1193,	-- 上質な陸ガニの甲殻	H.Q. Crab Shell
		[29] = 1311,	-- オックスブラッド		Oxblood
		[30] = 1446,	-- ラッカー原木			Lacquer Tree Log
		[31] = 1586,	-- 甲冑魚の甲殻		Titanictus Shell
		[32] = 1587,	-- 上質な魚の鱗		H.Q. Pugil Scls.
		[33] = 1618,	-- ウラグナイトの殻		Uragnite Shell
		[34] = 1654,	-- 火成岩			Igneous Rock
		[35] = 1889,	-- 白砂				White Sand
	},
};

data.items_lookup = T { -- All text keys set to lowercase for more consistent implementation. Some are the same across multiple keys, doesn't matter functionally, but means they aren't 'missing' from the list.
--	id_numeric			id_text				name_EN							name_JP						log_name_single_EN									log_name_plural_EN
	[4318] =	4318,	['4318'] =	4318,	['bibiki urchin'] =		4318,	['ビビキーアーチン'] =		4318,	['bibiki urchin'] =							4318,	['bibiki urchins'] =						4318,
	[4325] =	4325,	['4325'] =	4325,	['hobgoblin pie'] =		4325,	['ホブゴブリンパイ'] =	4325,	['hobgoblin pie'] =							4325,	['hobgoblin pies'] =						4325,
	[4328] =	4328,	['4328'] =	4328,	['hobgoblin bread'] =	4328,	['ホブゴブリンパン'] =	4328,	['loaf of hobgoblin bread'] =				4328,	['loaves of hobgoblin bread'] =				4328,
	[4361] =	4361,	['4361'] =	4361,	['nebimonite'] =		4361,	['ネビムナイト'] =		4361,	['nebimonite'] =							4361,	['nebimonites'] =							4361,
	[4468] =	4468,	['4468'] =	4468,	['pamamas'] =			4468,	['パママ'] =			4468,	['bunch of pamamas'] =						4468,	['bunches of pamamas'] =					4468,
	[4484] =	4484,	['4484'] =	4484,	['shall shell'] =		4484,	['シャル貝'] =			4484,	['shall shell'] =							4484,	['shall shells'] =							4484,
	[5122] =	5122,	['5122'] =	5122,	['bibiki slug'] =		5122,	['ビビキースラッグ'] =		5122,	['bibiki slug'] =							5122,	['bibiki slugs'] =							5122,
	[5123] =	5123,	['5123'] =	5123,	['jacknife'] =			5123,	['ジャックナイフ'] =		5123,	['jacknife'] =								5123,	['jacknives'] =								5123,
	[5124] =	5124,	['5124'] =	5124,	['tropical clam'] =		5124,	['トロピカルクラム'] =	5124,	['tropical clam'] =							5124,	['tropical clams'] =						5124,
	[5131] =	5131,	['5131'] =	5131,	['vongola clam'] =		5131,	['ボンゴラ'] =			5131,	['vongola clam'] =							5131,	['vongola clams'] =							5131,
	[5187] =	5187,	['5187'] =	5187,	['elshimo coconut'] =	5187,	['エルシモパームの実'] =	5187,	['elshimo coconut'] =						5187,	['elchimo coconuts'] =						5187,
	[17296] =	17296,	['17296'] =	17296,	['pebble'] =			17296,	['石つぶて'] =			17296,	['pebble'] =								17296,	['pebbles'] =								17296,
	[485] =		485,	['485'] =	485,	['bkn. willow rod'] =	485,	['折れたヤナギの釣竿'] =	485,	['broken willow fishing rod'] =				485,	['broken willow fishing rods'] =			485,
	[507] =		507,	['507'] =	507,	['goblin mail'] =		507,	['ゴブリンメイル'] =		507,	['suit of goblin mail'] =					507,	['suits of goblin mail'] =					507,
	[510] =		510,	['510'] =	510,	['goblin armor'] =		510,	['ゴブリンアーマー'] =		510,	['suit of goblin armor'] =					510,	['suits of goblin armor'] =					510,
	[511] =		511,	['511'] =	511,	['goblin mask'] =		511,	['ゴブリンマスク'] =		511,	['goblin mask'] =							511,	['goblin masks'] =							511,
	[624] =		624,	['624'] =	624,	['pamtam kelp'] =		624,	['パムタム海苔'] =		624,	['clump of pamtam kelp'] =					624,	['clumps of pamtam kelp'] =					624,
	[690] =		690,	['690'] =	690,	['elm log'] =			690,	['エルム原木'] =		690,	['elm log'] =								690,	['elm logs'] =								690,
	[691] =		691,	['691'] =	691,	['maple log'] =			691,	['メープル原木'] =		691,	['maple log'] =								691,	['maple logs'] =							691,
	[703] =		703,	['703'] =	703,	['petrified log'] =		703,	['埋れ木'] =			703,	['petrified log'] =							703,	['petrified logs'] =						703,
	[864] =		864,	['864'] =	864,	['fish scales'] =		864,	['魚の鱗'] =			864,	['handful of fish scales'] =				864,	['handfuls of fish scales'] =				864,
	[868] =		868,	['868'] =	868,	['pugil scales'] =		868,	['陸魚の鱗'] =		868,	['handful of pugil scales'] =				868,	['handfuls of pugil scales'] =				868,
	[881] =		881,	['881'] =	881,	['crab shell'] =		881,	['陸ガニの甲殻'] =		881,	['crab shell'] =							881,	['crab shells'] =							881,
	[885] =		885,	['885'] =	885,	['turtle shell'] =		885,	['海亀の甲羅'] =		885,	['turtle shell'] =							885,	['turtle shells'] =							885,
	[887] =		887,	['887'] =	887,	['coral fragment'] =	887,	['珊瑚のかけら'] =		887,	['coral fragment'] =						887,	['coral fragments'] =						887,
	[888] =		888,	['888'] =	888,	['seashell'] =			888,	['貝殻'] =			888,	['seashell'] =								888,	['seashells'] =								888,
	[936] =		936,	['936'] =	936,	['rock salt'] =			936,	['岩塩'] =			936,	['chunk of rock salt'] =					936,	['chunks of rock salt'] =					936,
	[1193] =	1193,	['1193'] =	1193,	['h.q. crab shell'] =	1193,	['上質な陸ガニの甲殻'] =	1193,	['high-quality crab shell'] =				1193,	['high-quality crab shells'] =				1193,
	[1311] =	1311,	['1311'] =	1311,	['oxblood'] =			1311,	['オックスブラッド'] =		1311,	['piece of oxblood'] =						1311,	['pieces of oxblood'] =						1311,
	[1446] =	1446,	['1446'] =	1446,	['lacquer tree log'] =	1446,	['ラッカー原木'] =		1446,	['lacquer tree log'] =						1446,	['lacquer tree logs'] =						1446,
	[1586] =	1586,	['1586'] =	1586,	['titanictus shell'] =	1586,	['甲冑魚の甲殻'] =		1586,	['titanictus shell'] =						1586,	['titanictus shell'] =						1586,
	[1587] =	1587,	['1587'] =	1587,	['h.q. pugil scls.'] =	1587,	['上質な魚の鱗'] =		1587,	['handful of high-quality pugil scales'] =	1587,	['handfuls of high-quality pugil scales'] =	1587,
	[1618] =	1618,	['1618'] =	1618,	['uragnite shell'] =	1618,	['ウラグナイトの殻'] =	1618,	['uragnite shell'] =						1618,	['uragnite shells'] =						1618,
	[1654] =	1654,	['1654'] =	1654,	['igneous rock'] =		1654,	['火成岩'] =			1654,	['igneous rock'] =							1654,	['igneous rocks'] =							1654,
	[1889] =	1889,	['1889'] =	1889,	['white sand'] =		1889,	['白砂'] =			1889,	['sack of white sand'] =					1889,	['sacks of white sand'] =					1889,
-- A couple of extras for use with the manual add/remove item command
	['bkn willow rod'] =	485,
	['willow rod'] =		485,
	['hq crab shell'] =		1193,
	['hq pugil scales'] =	1587,
};

data.items_statistics = T {
	[4318] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Bibiki Urchin
	[4325] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Hobgoblin Pie
	[4328] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Hobgoblin Bread
	[4361] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Nebimonite
	[4468] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Pamams
	[4484] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Shall Shell
	[5122] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Bibiki Slug
	[5123] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Jacknife
	[5124] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Tropical Clam
	[5131] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Vongola Clam
	[5187] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Elshimo Coconut
	[17296] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Pebble
	[485] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Bkn. Willow Rod
	[507] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Goblin Mail
	[510] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Goblin Armor
	[511] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Goblin Mask
	[624] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Pamtam Kelp
	[690] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Elm Log
	[691] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Maple Log
	[703] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Petrified Log
	[864] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Fish Scales
	[868] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Pugil Scales
	[881] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Crab Shell
	[885] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Turtle Shell
	[887] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Coral Fragment
	[888] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Seashell
	[936] =		{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Rock Salt
	[1193] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- H.Q. Crab Shell
	[1311] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Oxblood
	[1446] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Lacquer Tree Log
	[1586] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Titanictus Shell
	[1587] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- H.Q. Pugil Scls.
	[1618] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Uragnite Shell
	[1654] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- Igneous Rock
	[1889] =	{ seen = 0, seen_bucket = 0, gained = 0, gained_bucket = 0, lost = 0, lost_bucket = 0, breaks = 0, }, -- White Sand
};

data.default_statistics = T {
	-- Basic Item Counts
	items_count = 0,				-- Total seen
	items_count_unique = 0,			-- Total uniques seen
	items_count_bucket = 0,			-- Highest total seen in a bucket
	items_count_bucket_unique = 0,	-- Highest uniques seen in a bucket
	items_gained_count = 0,			-- Total gained
	items_gained_count_unique = 0,	-- Total uniques gained
	items_gained_count_bucket = 0,	-- Highest total gained from a bucket
	items_gained_count_bucket_unique = 0,	-- Highest uniques gained from a bucket
	items_lost_count = 0,			-- Total lost
	items_lost_count_unique = 0,	-- Total uniques lost
	items_lost_count_bucket = 0,	-- Highest total lost in a bucket
	items_lost_count_bucket_unique = 0,		-- Highest uniques lost in a bucket
	-- Total value gaine/lost
	value_gained = 0,
	value_lost = 0,
	-- Highest value bucket gained/lost
	value_gained_bucket = 0,
	value_lost_bucket = 0,
	-- Bucket Counts
	buckets_count = 0,
	buckets_upgrades = 0,
	buckets_turnins = 0,
	buckets_empty = 0,
	buckets_broken = 0,
	buckets_incidents = 0,
	-- Genius points
	just_one_more = 0,
	just_one_oops = 0,
	-- Per-Item Stats
	items_data = data.items_statistics,
};
-- Use table_copy function to add the structure so it doesn't link the two tables. (Which while useful in a lot of situations, is problematic for this).
--table_copy(data.default_statistics.items_data,data.items_statistics);

data.colorset_count = 2;
data.colorset_desc = T {
	[1] = "Based on colors used by the game.",
	[2] = "More standardized versions of the games colors.\nMostly a little bit brighter.",
};
data.colorset = T {
	[1] = T {
		name		=	'Defaults', -- Based on ingame default colors.
		default		= T {1.0, 1.0, 1.0, 1.0}, -- WHITE	- Everything else.
		disabled	= T {0.5, 0.5, 0.5, 1.0}, -- GREY	- For disabled/inactive items, no bucket, etc.
		broken		= T {1.0, 0.3, 0.3, 1.0}, -- RED	- For errors / broken bucket, etc.
		dig			= T {0.4, 1.0, 0.2, 1.0}, -- GREEN	- Dig timer text.
		w_vlow		= T {0.8, 1.0, 0.8, 1.0}, -- LGREEN	- Bucket OK, lowest weight threshold -> 35 for non-Horizon, 50 (ie, from the start) for Horizon.
		w_low		= T {0.9, 0.9, 0.2, 1.0}, -- YELLOW	- Low danger, low tier value.
		w_mid		= T {0.9, 0.6, 0.4, 1.0}, -- ORANGE	- Medium danger.
		w_high		= T {1.0, 0.3, 0.3, 1.0}, -- RED	- High danger.
		w_full		= T {1.0, 0.3, 1.0, 1.0}, -- PURPLE	- Full bucket, high tier value.
		v_neg		= T {1.0, 0.3, 0.3, 1.0}, -- RED	- For negative values.
		v_vlow		= T {0.5, 0.5, 0.5, 1.0}, -- GREY	- For very low / no value items, disabled items, no bucket, etc.
		v_low		= T {0.9, 0.9, 0.2, 1.0}, -- YELLOW	- Low danger, low tier value.
		v_mid		= T {0.4, 1.0, 0.2, 1.0}, -- GREEN	- Mid tier value.
		v_high		= T {1.0, 0.3, 1.0, 1.0}, -- PURPLE	- Full bucket, high tier value.
	},
	[2] = T {
		name		=	"Standarized",
		default		= T {1.0, 1.0, 1.0, 1.0}, -- WHITE	- Everything else.
		disabled	= T {0.7, 0.7, 0.7, 1.0}, -- GREY	- For disabled/inactive items, no bucket, etc.
		broken		= T {1.0, 0.0, 0.0, 1.0}, -- RED	- For errors / broken bucket, etc.
		dig			= T {0.0, 1.0, 0.0, 1.0}, -- GREEN	- Dig timer text.
		w_vlow		= T {0.8, 1.0, 0.8, 1.0}, -- LGREEN	- Bucket OK, lowest weight threshold -> 35 for non-Horizon, 50 (ie, from the start) for Horizon.
		w_low		= T {1.0, 1.0, 0.0, 1.0}, -- YELLOW	- Low danger, low tier value.
		w_mid		= T {1.0, 0.5, 0.0, 1.0}, -- ORANGE	- Medium danger.
		w_high		= T {1.0, 0.0, 0.0, 1.0}, -- RED	- High danger.
		w_full		= T {1.0, 0.3, 1.0, 1.0}, -- PURPLE	- Full bucket, high tier value.
		v_neg		= T {1.0, 0.0, 0.0, 1.0}, -- RED	- For negative values.
		v_vlow		= T {0.7, 0.7, 0.7, 1.0}, -- GREY	- For very low / no value items, disabled items, no bucket, etc.
		v_low		= T {1.0, 1.0, 0.0, 1.0}, -- YELLOW	- Low danger, low tier value.
		v_mid		= T {0.0, 1.0, 0.0, 1.0}, -- GREEN	- Mid tier value.
		v_high		= T {1.0, 0.3, 1.0, 1.0}, -- PURPLE	- Full bucket, high tier value.
	},
};
-- party member blue = T {0.7, 1.0, 1.0, 1.0}

data.sounders = T {
	-- Dig ready sounder
	dig_ready = T {
		sound_list_count = 9,
		sound_list = T {
			[1] = T { label = 'Blip',					filename = 'dig_8' },
			[2] = T { label = 'Blip-Blip 1',			filename = 'dig_1' },
			[3] = T { label = 'Blip-Blip 2',			filename = 'dig_2' },
			[4] = T { label = 'Blip-Blip 3',			filename = 'dig_3' },
			[5] = T { label = 'Pop',					filename = 'dig_4' },
			[6] = T { label = 'Sonar',					filename = 'dig_9' },
			[7] = T { label = 'Dig-Dig-Diggy-Digger!',	filename = 'dig_5' },
			[8] = T { label = "He's Dig, Jim!",			filename = 'dig_7' },
			[9] = T { label = 'To Boldly Dig...',		filename = 'dig_6' },
		},
	},
	-- Bucket Break sounder.
	bucket_break = T {
		sound_list_count = 3,
		sound_list = T {
			[1] = T { label = 'Error 1',	filename = 'break_1' },
			[2] = T { label = 'Error 2',	filename = 'break_2' },
			[3] = T { label = 'Shatter',	filename = 'break_3' },
		},
	},
	-- Bucket Full sounder.
	bucket_full = T {
		sound_list_count = 3,
		sound_list = T {
			[1] = T { label = 'Ding 1',			filename = 'full_1' },
			[2] = T { label = 'Ding 2',			filename = 'full_2' },
			[3] = T { label = 'Double Ding',	filename = 'full_3' },
		},
	},
	-- Haha sounder -- Specific Conditions!
	haha = T {
		sound_list_count = 3,
		sound_list = T {
		[1] = T { label = '???',	filename = 'haha_1' },
		[2] = T { label = '???',	filename = 'haha_2' },
		[3] = T { label = '???',	filename = 'haha_3' },
		},
	},
	-- Wow sounder -- Specific Conditions!
	wow	= T {
		sound_list_count = 3,
		sound_list = T {
		[1] = T { label = '???',	filename = 'anime_wow' },
		[2] = T { label = '???',	filename = 'konami_wow' },
		[3] = T { label = '???',	filename = 'owen_wow' },
		},
	},
};

data.sounders_volume = T {
	[1] = 'low',
	[2] = 'med',
	[3] = 'high',
};

data.display_language = T {
	['EN'] = 'English',
	['JP'] = 'Japanese',
};
data.display_language_lookup = T {
	[1] = 'EN',
	[2] = 'JP',
};

data.default_settings = T {
	-- General Settings
	general = T {
		-- General Settings
		advanced = T {false},
		verbose = T {false},
		new_item_msg = T {false},
		easter_eggs = T {true},
		end_session_leave = T {true},
		start_session_arrive = T {true},
		display_language = T {'EN'},
		-- Server Options
		server_horizonxi = false,
		server_disables_items = T {false},
		server_bucket_price = T {500},
		server_bucket_capacity = T {50},
		-- Bucket Mastery Level - Temporary until all the details are known. 101 for unknown. Probably won't go past 3, since beyond that breaks 200pz. Assuming 3/30, not reached lv 30 yet...
		bucket_mastery_1 = T {10},
		bucket_mastery_2 = T {20},
		bucket_mastery_3 = T {30},
	},
	-- Display Options
	display = T {
		colorset = data.colorset[1],
		-- Config Window Display Options
		config_visible = T {false},
		config_timeout = T {600},
		config_tab = 1,
		-- Bucket Window Display Options
		bucket = T {
			visible = T {false},
			timeout = T {600},
			scale = T {1},
			subtract_bucket_price = T {true},
			world_vendor_values = T {true},
			show_always = T {true},
			show_out_of_area = T {false},
			session_extras = T {false},
			fancy_bg_enabled = T {true},
			fancy_bg = T {1},
			fancy_bg_opaque = T {true},
			fancy_bg_frame_enabled = T {false},
			fancy_bg_frame = T {1},
		},
	},
	-- Color Thresholds
	thresholds = T {
		-- Weight
		w_vlow		= T {35},	-- Igneous Rock
		w_low		= T {20},	-- Tropical Clam
		w_mid		= T {11},	-- Jacknife
		w_high		= T {7},	-- Pebble & White Sand
		w_full		= T {5},	-- Bucket counts as full for upgrading.
		w_enabled	= T {true},	-- Are we showing colors based on these thresholds?
		-- Item value
		v_i_neg		= T {0},	-- Negative value, should always be 0.
		v_i_vlow	= T {5},	-- Very low value.
		v_i_low		= T {1000},	-- Low value.
		v_i_mid		= T {2000},	-- Medium value.
		v_i_high	= T {5000},	-- High value.
		v_i_enabled	= T {true},	-- Are we showing colors based on these thresholds?
		-- Bucket value
		v_b_neg		= T {0},
		v_b_vlow	= T {100},
		v_b_low		= T {1000},
		v_b_mid		= T {2000},
		v_b_high	= T {5000},
		v_b_enabled	= T {true},
		-- Session value
		v_s_neg		= T {0},
		v_s_vlow	= T {500},
		v_s_low		= T {25000},
		v_s_mid		= T {50000},
		v_s_high	= T {100000},
		v_s_enabled	= T {true},
	},
	-- Dig Timer - start time is saved per user, this one is used mostly for the display.
	dig_timer = T {
		start_time = 0,
		duration = 16,
		counter = 0,
		count_up = T {false},
	},
	-- Sounders
	sounders = T {
		-- Dig ready sounder
		dig_ready = T {
			enabled = T {true},
			sound_selected = T {1},
			sound_volume = 1, -- 1: Low, 2: Medium, 3: High.
			randomize = T {true},
		},
		-- Bucket Break sounder.
		bucket_break = T {
			enabled = T {true},
			sound_selected = T {1},
			sound_volume = 1; -- 1: Low, 2: Medium, 3: High.
			randomize = T {true},
		},
		-- Bucket Full sounder.
		bucket_full = T {
			enabled = T {true},
			sound_selected = T {1},
			sound_volume = 1; -- 1: Low, 2: Medium, 3: High.
			randomize = T {true},
		},
		-- Haha sounder -- Specific Conditions! -- Not directly user configurable.
		haha = T {
			enabled = T {true}, -- Update this from the bucket_break sounder when it gets played.
			sound_selected = T {1}, -- We'll randomize this when we go to play it.
			sound_volume = 1; -- Update this from the bucket_break sounder when it gets played.
			randomize = T {true},
			sound_list_count = 3,
		},
		-- Wow sounder -- Specific Conditions! -- Not directly user configurable.
		wow	= T {
			enabled = T {true}, -- Update this from the bucket_full sounder when it gets played.
			sound_selected = T {1}, -- We'll randomize this when we go to play it.
			sound_volume = 1; -- Update this from the bucket_full sounder when it gets played.
			randomize = T {true},
			sound_list_count = 3,
		},
	},
	-- Items Data
	items_data = data.items_data,
	--statistics = data.default_statistics,
};

data.default_userdata = T {
	-- General Tracking
	tracking = T {
		last_upgrade_weight = 0, -- Set this to the current bucket weight when we get a new bucket, or upgrade the bucket. (For knowing if the bucket was turned in without adding anything after the purchase/upgrade).
		last_session_time = 0;
		last_session_value = 0;
		last_session_buckets = 0;
		bucket_mastery = 0;
		clamming_skill = 0;
	},
	-- Bucket Tracking
	bucket = T {
		active = false,
		broken = false,
		zoned = false,
		weight = 0,
		capacity = 50,
		items_count = 0,
		items_count_unique = 0,
		contents = T {},
		break_item = 0;
		break_value = 0;
		break_incident = false;
	},
	-- Session Tracking
	session = T {
		start_time = 0,
		buckets_count = 0,
		buckets_upgrades = 0,
		buckets_turnins = 0,
		buckets_breaks = 0,
		items_count = 0,
		items_count_unique = 0,
		items_gained = 0,
		items_gained_unique = 0,
		items_lost = 0,
		items_lost_unique = 0,
		seen = T {},
		gained = T {},
		lost = T {},
	},
};

--[[ %%TEXTSEARCHES%%
	Text string matches for processing the data.
	Potential to upgrade with other client languages.
--]]
data.text_searches = T { -- Text matches to parse incoming text with string.match(). These are all converted to lowercase, to be matched with string.lower(incoming message).

	item_obtained = T { -- Same format for nearly all item gains. We can use it to clear the indication of items still waiting for retrieval from the NPC.
		["EN"] = "you obtain (%d+) (.*)!",
	}, -- Returns (item count) and (log name [plural])

	clamming_skillup = T { -- 
		["EN"] = "your clamming skill has increased by (%d.?%d) raising it to (%d+.?%d?).",
	}, -- Returns (item count) and (log name [plural])

	clamming_full_inventory = T { -- You get this with full inventory when turning in a bucket. We can use it to indicate items still waiting for retrieval from the NPC (This message is always last in the chain).
		["EN"] = "whoa, hold on now. ain't look like you got 'nuff room in that spiffy bag o' yours to carrrry all these darn clams. why don't you trrry thrrrowin' some o' that old junk away before ya come back here 'gain?",
	}, -- Returns the search string if it matches.

	clamming_new_bucket = T { -- A bucket was purchase.
		["EN"] = "obtained key item: clamming kit",
	}, -- Returns the search string if it matches.

	clamming_dig_item = T { -- An item was dug. Should always be a single item.
		["EN"] = "you find a[n]? (.*) and toss it into your bucket.*", -- e.mode = 142
	}, -- Returns (log name)

	clamming_bucket_upgrade = T { -- The bucket was upgraded.
		["EN"] = "your clamming capacity has increased to (%d+) ponzes!",
	}, -- Returns (bucket capacity)

	clamming_weight_check = T { -- NPC weight check.
		["EN"] = "i'd say this bucket here weighs about (%d+) ponzes.",
	}, -- Returns (bucket weight)

	clamming_empty_bucket = T { -- NPC weight check with an empty bucket.
		["EN"] = "whaddaya think i am, stoopid. there ain't no clams in this here bucket! it don't weigh nuthin'!",
	}, -- Returns the search string if it matches.

	clamming_bucket_turnin = T { -- Bucket turnin.
		["EN"] = "you return the clamming kit", -- e.mode = 142
	}, -- Returns the search string if it matches.

	clamming_overweight = T { -- The bucket broke due to weight.
		["EN"] = "but the weight is too much for the bucket and its bottom breaks.*",
	}, -- Returns the search string if it matches.

	clamming_incident = T { -- The bucker broke due to an 'incident'.
		["EN"] = "something jumps into your bucket and breaks through the bottom!",
	}, -- Returns the search string if it matches.

	clamming_no_bucket = T { -- NPC offers you a bucket if you don't have one. Useful for when the ashita get KI function is broken, and double-checking the bucket price.
		["EN"] = "it'll only cost ya a mere (%d+) gil!", -- e.mode = 150
	}, -- Returns (bucket price)

	clamming_toh_zonikki = T { -- Anything from the NPC should start with this, so we can use it as a timeout refresher.
		["EN"] = "toh zonikki :", -- e.mode = 142, 150
	}, -- Returns the search string if it matches.

	clamming_dig_point_1 = T { -- Response from the clamming point, useful as a timeout refresher.
		["EN"] = "it looks like someone has been digging here.", -- e.mode = 142
	}, -- Returns the search string if it matches.

	clamming_dig_point_2 = T { -- Response from the clamming point, useful as a timeout refresher.
		["EN"] = "the area is littered with pieces of broken seashells.", -- e.mode = 151.
	},  -- Returns the search string if it matches.
};

return data;
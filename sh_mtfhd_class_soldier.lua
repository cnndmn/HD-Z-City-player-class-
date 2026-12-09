-- SPDX-License-Identifier: AGPL-3.0-only
-- 本文件是 MTF Nu-7 Hammer Down 的一部分；许可证见仓库根目录 LICENSE。

--[[=====================================================================
	兵种：Soldier（士兵）

	本文件 = 该兵种的"全部数值"，不依赖任何共享配置：
	  · 职业名 / 显示名 / 聊天前缀 / 名字颜色
	  · 模型 + bodygroup + 模型来源工坊
	  · 体质（移速 / 出血 / 腿力 / 耐力 / 抗疼 / 后座 / 近战攻速）
	  · 出生武器（主 / 副 / 投掷物 / 近战 / 医疗 / 工具 / 通信，完整列表）
	  · 护甲：件 ID + 各部位防护值 + 钝伤吸收 + 完整甲板布局
	复制本文件改数值 = 新兵种。
====================================================================]]

MTFHD = MTFHD or {}
MTFHD.SOLDIERS = MTFHD.SOLDIERS or {}
MTFHD.ARMOR_DEFS = MTFHD.ARMOR_DEFS or {}

local YELLOW = Color(250, 255, 0)
local GOLD   = Color(255, 242, 0)

--=====================================================================
-- 1) 职业 / 外观 / 武器 / 体质
--=====================================================================
MTFHD.SOLDIERS["MTFNU7Soldier"] = {
	display = "MTF NU7 HD Soldier",
	prefix  = "MTF NU7 HD Soldier ",
	color   = Color(64, 64, 64),

	-- 外部引用「Nu-7 Autorifleman」（Workshop 3671539653），本包不含模型/材质
	MODEL = "models/player/cheddar/mtf/nu7/nu7_autorifleman.mdl",
	MODEL_WSID = "3671539653",
	BODYGROUPS = {
		headwear      = 4,
		facewear      = 0,
		NVG           = 0,
		face_shield   = 1,
		Gear          = 2,
		backpack      = 0,
		naramienniki  = 0,
		neck          = 0,
		najajnik      = 0,
		kamza         = 0,
		holsters_right = 0,
		holsters_left  = 1,
	},

	-- 体质（本体默认值全是 1）
	PHY = {
		SPEED_MUL     = 1.25, -- 移速 +25%
		BLEEDINGMUL   = 0.84, -- 出血速率 −16%
		LEGSTRENGTH   = 1.25, -- 腿部力量 +25%
		STAMINA_REGEN = 1.25, -- 耐力回复 +25%
		PAINMUL       = 0.88, -- 抗疼：本次新增痛觉 ×0.88
		RECOILMUL     = 0.80, -- 后座 −20%
		MELEE_SPEED   = 1.15, -- 近战攻速 ×1.15
	},

	PRIMARY   = "weapon_m4a1",      -- M4A1（本体）
	SECONDARY = "weapon_glock26",   -- Glock 26（ZCity 本体；和机枪手同款）
	AMMO_MUL  = 3,

	LOADOUT = {
		-- 投掷物 / 爆炸物（本体）
		"weapon_hg_f1_tpik",           -- F1
		"weapon_hg_flashbang_tpik",    -- Flashbang
		"weapon_hg_grenade_tpik",      -- M67
		"weapon_hg_rgd_tpik",          -- RGD-5
		"weapon_hg_smokenade_tpik",    -- Saltpeter Smoke Bomb
		"weapon_hg_type59_tpik",       -- Type-59 Grenade
		"weapon_breachcharge",         -- Breach Charge
		-- 近战（本体）
		"weapon_ram",                  -- Battering Ram
		-- 医疗（本体）
		"weapon_bandage_sh",           -- Bandage
		"weapon_betablock",            -- Beta-Blocker
		"weapon_bigbandage_sh",        -- Big bandage
		"weapon_bloodbag",             -- Bloodbag
		"weapon_needle",               -- Decompression needle
		"weapon_adrenaline",           -- Epinephrine Autoinjector
		"weapon_fentanyl",             -- Fentanyl
		"weapon_mannitol",             -- Mannitol
		"weapon_medkit_sh",            -- Medkit
		"weapon_morphine",             -- Morphine
		"weapon_naloxone",             -- Naloxone
		"weapon_painkillers",          -- Painkillers
		"weapon_thiamine",             -- Thiamine
		"weapon_tourniquet",           -- Tourniquet
		-- 工具 / 通信（本体）
		"weapon_grapplinghook",        -- Grappling Hook
		"weapon_walkie_talkie",        -- Walkie-talkie
	},

	-- 护甲件 ID（部位与数值见下面第 2 段）
	ARMOR = {
		torso = "mtfhd_armor_soldier",
		head  = "mtfhd_helmet_soldier",
		face  = "mask2",        -- 防毒面具（本体原生毒气豁免只认 mask2）
		ears  = "headphones1",  -- 耳机
	},
}

--=====================================================================
-- 2) 护甲部位与数值
--    布局：头（含面部）/ 颈 / 胸 / 上腹 / 下腹 / 大臂 / 骨盆前+后
--    结构：{ 护甲ID, 强度, 骨骼内偏移, 骨骼内角度, 半尺寸, 调试色,
--            true, 该板防护值, 去重标签 }
--=====================================================================
MTFHD.ARMOR_DEFS["MTFNU7Soldier"] = {
	torsoId = "mtfhd_armor_soldier",
	headId  = "mtfhd_helmet_soldier",

	rating     = 13.9, -- 躯干 / 颈 / 腹部 / 大臂 / 骨盆
	headRating = 10.5, -- 头部（含面部，单一盒子）
	blunt      = 0.70, -- 钝伤吸收 30%（伤害保留 70%）
	impact     = 0.70, -- 冲击力保留 70%（与钝伤同值）

	-- 对齐本体新护甲（ent_new_armor_* 默认值）：未击穿 60% / 击穿 80%
	protectedMul  = 0.60,
	penetratedMul = 0.80,

	face = "mask2",
	ears = "headphones1",

	layers = {
		["ValveBiped.Bip01_Head1"] = {
			{ "mtfhd_helmet_soldier", 1, Vector(3, -1.5, 0), Angle(0, 0, 0), Vector(7, 7, 5), YELLOW, true, 10.5, "soldier_head" },
		},
		["ValveBiped.Bip01_Neck1"] = {
			{ "mtfhd_helmet_soldier", 1, Vector(0, 0, 0), Angle(0, 0, 0), Vector(4, 4, 4), YELLOW, true, 13.9, "soldier_neck" },
		},
		["ValveBiped.Bip01_Spine2"] = {
			{ "mtfhd_armor_soldier", 1, Vector(3, 2, 0), Angle(0, 0, 90), Vector(11, 7, 6), GOLD, true, 13.9, "soldier_chest" },
		},
		["ValveBiped.Bip01_Spine1"] = {
			{ "mtfhd_armor_soldier", 1, Vector(0, 0, 0), Angle(0, 0, 0), Vector(7, 7, 6), GOLD, true, 13.9, "soldier_upperabdomen" },
		},
		["ValveBiped.Bip01_Spine"] = {
			{ "mtfhd_armor_soldier", 1, Vector(3, 2, 0), Angle(0, 0, 0), Vector(7, 7, 8), GOLD, true, 13.9, "soldier_abdomen" },
		},
		["ValveBiped.Bip01_L_UpperArm"] = {
			{ "mtfhd_armor_soldier", 1, Vector(3, -1, 0), Angle(0, 0, 90), Vector(5, 4, 4), GOLD, true, 13.9, "soldier_larm" },
		},
		["ValveBiped.Bip01_R_UpperArm"] = {
			{ "mtfhd_armor_soldier", 1, Vector(3, -1, 0), Angle(0, 0, 90), Vector(5, 4, 4), GOLD, true, 13.9, "soldier_rarm" },
		},
		-- 骨盆：前板 + 后板
		["ValveBiped.Bip01_Pelvis"] = {
			{ "mtfhd_armor_soldier", 1, Vector(0, 2, 4),    Angle(0, 0, 0), Vector(5.5, 4, 1), GOLD, true, 13.9, "soldier_pelvis_front" },
			{ "mtfhd_armor_soldier", 1, Vector(0, 2, -5.5), Angle(0, 0, 0), Vector(5.5, 4, 1), GOLD, true, 13.9, "soldier_pelvis_back" },
		},
	},
}

return MTFHD

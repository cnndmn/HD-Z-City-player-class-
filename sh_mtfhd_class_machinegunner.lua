-- SPDX-License-Identifier: AGPL-3.0-only
-- 本文件是 MTF Nu-7 Hammer Down 的一部分；许可证见仓库根目录 LICENSE。

--[[=====================================================================
	兵种：Machine Gunner（机枪兵）

	本文件 = 该兵种的"全部数值"，不依赖任何共享配置：
	  · 职业名 / 显示名 / 聊天前缀 / 名字颜色
	  · 模型 + bodygroup + 模型来源工坊
	  · 体质（移速 / 出血 / 腿力 / 耐力 / 抗疼 / 后座 / 近战攻速 / 跳跃力）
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
MTFHD.SOLDIERS["MTFNU7MachineGunner"] = {
	display = "MTF NU7 HD Machine Gunner",
	prefix  = "MTF NU7 HD Machine Gunner ",
	color   = Color(64, 64, 64),

	-- Nu-7 Exo 模型（同一工坊包 3671539653）
	MODEL = "models/player/cheddar/mtf/nu7/nu7_exo.mdl",
	MODEL_WSID = "3671539653",
	BODYGROUPS = { -- 按 nu7_exo.mdl 的实际 bodypart 名
		head        = 0,
		helmet      = 0,
		Gasmask     = 1,
		headset     = 0,
		NVG         = 0,
		main_body   = 0,
		backpack    = 0,
		containment_gear = 0,
		exo_suit    = 0,
	},

	-- 体质（本体默认值全是 1）
	PHY = {
		SPEED_MUL     = 1.01, -- 移速 +1%
		BLEEDINGMUL   = 0.80, -- 出血速率 −20%
		LEGSTRENGTH   = 1.5,  -- 腿部力量 +50%
		STAMINA_REGEN = 1.5,  -- 耐力回复 +50%
		PAINMUL       = 0.80, -- 抗疼：本次新增痛觉 ×0.80
		RECOILMUL     = 0.70, -- 后座 −30%
		MELEE_SPEED   = 1.11, -- 近战攻速 ×1.11
		JUMPPOWER     = 1.11, -- 跳跃力 ×1.11（本体 sh_inertia.lua:516 读 ply.JumpPowerMul）
	},

	PRIMARY   = "weapon_m249",      -- M249（ZCity 本体）
	SECONDARY = "weapon_glock26",   -- Glock 26（ZCity 本体）
	AMMO_MUL  = 3,

	LOADOUT = {
		-- 投掷物 / 爆炸物
		"weapon_hg_hl2nade_tpik",      -- Combine Frag Grenade
		"weapon_hg_flashbang_tpik",    -- Flashbang
		"weapon_hg_rgd_tpik",          -- RGD-5
		"weapon_breachcharge",         -- Breach Charge
		"weapon_traitor_ied",          -- Improvised Explosive Device
		"weapon_hg_smokenade_tpik",    -- Saltpeter Smoke Bomb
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
		torso = "mtfhd_armor_gunner",
		head  = "mtfhd_helmet_gunner",
		face  = "mask2",        -- 防毒面具
		ears  = "headphones1",  -- 耳机
	},
}

--=====================================================================
-- 2) 护甲部位与数值
--    防护区域：头（含面部）+ 躯干（胸 / 上腹 / 下腹 / 骨盆前+后）
--    不含大臂；小臂 / 大腿 / 手本来就不设层
--    结构：{ 护甲ID, 强度, 骨骼内偏移, 骨骼内角度, 半尺寸, 调试色,
--            true, 该板防护值, 去重标签 }
--=====================================================================
MTFHD.ARMOR_DEFS["MTFNU7MachineGunner"] = {
	torsoId = "mtfhd_armor_gunner",
	headId  = "mtfhd_helmet_gunner",

	rating     = 14.4, -- 躯干 / 颈 / 腹部 / 骨盆
	headRating = 13,   -- 头部（含面部，单一盒子）
	blunt      = 0.60, -- 钝伤吸收 40%（伤害保留 60%）
	impact     = 0.60, -- 冲击力保留 60%（与钝伤同值）

	-- 对齐本体新护甲（ent_new_armor_* 默认值）：未击穿 60% / 击穿 80%
	protectedMul  = 0.60,
	penetratedMul = 0.80,

	face = "mask2",
	ears = "headphones1",

	layers = {
		["ValveBiped.Bip01_Head1"] = {
			{ "mtfhd_helmet_gunner", 1, Vector(3, -1.5, 0), Angle(0, 0, 0), Vector(7, 7, 5), YELLOW, true, 13, "gunner_head" },
		},
		["ValveBiped.Bip01_Neck1"] = {
			{ "mtfhd_helmet_gunner", 1, Vector(0, 0, 0), Angle(0, 0, 0), Vector(4, 4, 4), YELLOW, true, 14.4, "gunner_neck" },
		},
		["ValveBiped.Bip01_Spine2"] = {
			{ "mtfhd_armor_gunner", 1, Vector(3, 2, 0), Angle(0, 0, 90), Vector(11, 7, 6), GOLD, true, 14.4, "gunner_chest" },
		},
		["ValveBiped.Bip01_Spine1"] = {
			{ "mtfhd_armor_gunner", 1, Vector(0, 0, 0), Angle(0, 0, 0), Vector(7, 7, 6), GOLD, true, 14.4, "gunner_upperabdomen" },
		},
		["ValveBiped.Bip01_Spine"] = {
			{ "mtfhd_armor_gunner", 1, Vector(3, 2, 0), Angle(0, 0, 0), Vector(7, 7, 8), GOLD, true, 14.4, "gunner_abdomen" },
		},
		-- 大臂不加防护（按需求）
		-- 骨盆：前板 + 后板
		["ValveBiped.Bip01_Pelvis"] = {
			{ "mtfhd_armor_gunner", 1, Vector(0, 2, 4),    Angle(0, 0, 0), Vector(5.5, 4, 1), GOLD, true, 14.4, "gunner_pelvis_front" },
			{ "mtfhd_armor_gunner", 1, Vector(0, 2, -5.5), Angle(0, 0, 0), Vector(5.5, 4, 1), GOLD, true, 14.4, "gunner_pelvis_back" },
		},
	},
}

return MTFHD

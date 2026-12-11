-- SPDX-License-Identifier: AGPL-3.0-only
-- 本文件是 MTF Nu-7 Hammer Down 的一部分；许可证见仓库根目录 LICENSE。

--[[=====================================================================
	兵种：Commander（指挥官）

	本文件 = 该兵种的"全部数值"，不依赖任何共享配置：
	  · 职业名 / 显示名 / 聊天前缀 / 名字颜色
	  · 模型 + bodygroup + 模型来源工坊
	  · 体质（移速 / 出血 / 腿力 / 耐力 / 抗疼 / 后座 / 近战攻速）
	  · 出生武器（沙漠之鹰 + 近战 + 全套医疗；不带副武器/投掷物）
	  · 护甲：件 ID + 各部位防护值 + 钝伤吸收 + 完整甲板布局
	    头部【无甲】，躯干 16（胸 / 上腹 / 下腹 / 骨盆前+后 / 大臂 / 颈）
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
MTFHD.SOLDIERS["MTFNU7Commander"] = {
	display = "MTF NU7 HD Commander",
	prefix  = "MTF NU7 HD Commander ",
	color   = Color(64, 64, 64),

	-- Nu-7 Officer 模型（同一工坊包 3671539653）
	MODEL = "models/player/cheddar/mtf/nu7/nu7_officer.mdl",
	MODEL_WSID = "3671539653",
	BODYGROUPS = { -- 按 nu7_officer.mdl 的实际 bodypart 名（面板数值 - 1）
		headwear     = 0, -- 面板 1/5
		headset      = 0, -- 面板 1/2
		facewear     = 2, -- 面板 3/4
		Gear         = 0, -- 面板 1/2
		misc_gear    = 1, -- 面板 2/3
		shoulders    = 0, -- 面板 1/2
		holsters_right = 0, -- 面板 1/4
		holsters_left  = 0, -- 面板 1/3
	},

	-- 体质（本体默认值全是 1）
	PHY = {
		SPEED_MUL     = 1.1,  -- 移速 +10%
		BLEEDINGMUL   = 0.85, -- 出血速率 −15%
		LEGSTRENGTH   = 1.24, -- 腿部力量 +24%
		STAMINA_REGEN = 1.08, -- 耐力回复 +8%
		PAINMUL       = 0.85, -- 抗疼：本次新增痛觉 ×0.85
		RECOILMUL     = 0.80, -- 后座 −20%
		MELEE_SPEED   = 1.22, -- 近战攻速 ×1.22
	},

	-- 枪械：只有一把沙漠之鹰（本体），没有副武器
	PRIMARY   = "weapon_deagle",
	SECONDARY = nil,
	AMMO_MUL  = 3,

	LOADOUT = {
		-- 投掷物 / 爆炸物
		"weapon_hg_f1_tpik",           -- F1
		"weapon_hg_flashbang_tpik",    -- Flashbang
		"weapon_hg_rgd_tpik",          -- RGD-5
		"weapon_hg_type59_tpik",       -- Type-59 Grenade
		"weapon_hg_hl2nade_tpik",      -- Combine Frag Grenade
		"weapon_traitor_ied",          -- Improvised Explosive Device
		"weapon_breachcharge",         -- Breach Charge
		"weapon_hg_smokenade_tpik",    -- Saltpeter Smoke Bomb
		-- 近战（本体，照旧）
		"weapon_ram",                  -- Battering Ram
		-- 工具（本体）
		"weapon_grapplinghook",        -- Grappling Hook（钩锁渲染补丁在 sh_mtfhd.lua 里，全局生效）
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
	},

	-- 护甲件 ID：头部无甲（head = nil），所以只穿躯干件
	ARMOR = {
		torso = "mtfhd_armor_commander",
		face  = "mask2",        -- 防毒面具（默认发这一件）
		ears  = "headphones1",  -- 耳机

		-- face 槽白名单（在 face 之外额外允许的装备；其它面槽装备一律拒绝）
		--   "mask1"               = 经典护甲里的防弹面罩
		--   "ent_new_armor_mask1" = 新版装备实体 Balistic Mask（占 HEAD/FACE/EYES）
		faceExtra = { "mask1", "ent_new_armor_mask1" },
	},
}

--=====================================================================
-- 2) 护甲部位与数值
--    头部【不设甲板】→ 打头没有任何护甲判定，全是肉体伤害
--    躯干 16：颈 / 胸 / 上腹 / 下腹 / 大臂 / 骨盆前+后
--    结构：{ 护甲ID, 强度, 骨骼内偏移, 骨骼内角度, 半尺寸, 调试色,
--            true, 该板防护值, 去重标签 }
--=====================================================================
MTFHD.ARMOR_DEFS["MTFNU7Commander"] = {
	torsoId = "mtfhd_armor_commander",
	headId  = nil, -- ★ 头部无甲

	rating     = 13.9, -- 躯干 / 颈 / 腹部 / 大臂 / 骨盆（与士兵一致）
	headRating = 0,    -- 头部无防护
	blunt      = 0.70, -- 钝伤吸收 30%（伤害保留 70%，与士兵一致）
	impact     = 0.70, -- 冲击力保留 70%（与钝伤同值）

	-- 对齐本体新护甲（ent_new_armor_* 默认值）：未击穿 60% / 击穿 80%
	protectedMul  = 0.60,
	penetratedMul = 0.80,

	face = "mask2",
	ears = "headphones1",

	layers = {
		-- 头：不设层（headId = nil，这里也不写 Head1）
		["ValveBiped.Bip01_Neck1"] = {
			{ "mtfhd_armor_commander", 1, Vector(0, 0, 0), Angle(0, 0, 0), Vector(4, 4, 4), YELLOW, true, 13.9, "commander_neck" },
		},
		["ValveBiped.Bip01_Spine2"] = {
			{ "mtfhd_armor_commander", 1, Vector(3, 2, 0), Angle(0, 0, 90), Vector(11, 7, 6), GOLD, true, 13.9, "commander_chest" },
		},
		["ValveBiped.Bip01_Spine1"] = {
			{ "mtfhd_armor_commander", 1, Vector(0, 0, 0), Angle(0, 0, 0), Vector(7, 7, 6), GOLD, true, 13.9, "commander_upperabdomen" },
		},
		["ValveBiped.Bip01_Spine"] = {
			{ "mtfhd_armor_commander", 1, Vector(3, 2, 0), Angle(0, 0, 0), Vector(7, 7, 8), GOLD, true, 13.9, "commander_abdomen" },
		},
		["ValveBiped.Bip01_L_UpperArm"] = {
			{ "mtfhd_armor_commander", 1, Vector(3, -1, 0), Angle(0, 0, 90), Vector(5, 4, 4), GOLD, true, 13.9, "commander_larm" },
		},
		["ValveBiped.Bip01_R_UpperArm"] = {
			{ "mtfhd_armor_commander", 1, Vector(3, -1, 0), Angle(0, 0, 90), Vector(5, 4, 4), GOLD, true, 13.9, "commander_rarm" },
		},
		-- 骨盆：前板 + 后板
		["ValveBiped.Bip01_Pelvis"] = {
			{ "mtfhd_armor_commander", 1, Vector(0, 2, 4),    Angle(0, 0, 0), Vector(5.5, 4, 1), GOLD, true, 13.9, "commander_pelvis_front" },
			{ "mtfhd_armor_commander", 1, Vector(0, 2, -5.5), Angle(0, 0, 0), Vector(5.5, 4, 1), GOLD, true, 13.9, "commander_pelvis_back" },
		},
	},
}

return MTFHD

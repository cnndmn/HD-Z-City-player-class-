-- SPDX-License-Identifier: AGPL-3.0-only
-- 本文件是 MTF Nu-7 Hammer Down 的一部分；许可证见仓库根目录 LICENSE。

--[[=====================================================================
	许可：GNU Affero General Public License v3.0
	      完整文本：https://www.gnu.org/licenses/agpl-3.0.txt
	      （gmpublisher 打包时不认根目录非内容文件，所以不在包根放 LICENSE/NOTICE）

	本文件为原创代码，不含任何第三方插件的改写。
====================================================================]]

--[[=====================================================================
	MTF HD · 职业通用机制（不含任何兵种数值）

	兵种数据全部在：lua/mtfhd/soldiers/sh_mtfhd_class_*.lua
	加兵种 = 复制一个兵种文件（含职业 / 模型 / 武器 / 体质 / 护甲 ID + 护甲部位数值）

	本文件只做：注册职业、外观、体质入账、护甲/夜视仪/语音/钩子等通用逻辑。
	★ 接口备忘（已逐条对照 Z-City 本体源码）：
	  1) 注册职业：player.RegClass(键名)，CLASS.On / Off / GiveEquipment。
	  2) 装备派发：CLASS.On 里 self:PlayerClassEvent("GiveEquipment", self.subClass)。
	     不要写 self:GiveEquipment(...)（self 是玩家，不是 CLASS 表）。
	  3) 外观：本体全局函数 ApplyAppearance(ply, tbl, bRandom, bResponeIsValid, bUseCahsed)，
	     没有 hg.ApplyAppearance。固定模型 = 随机外观之后再 SetModel。
	  4) 装备：hg.AddArmor(ply, "vest8")，按 hg.armor[槽位][名字] 查表，
	     槽位只有 torso / head / face / ears。缺插件会自动跳过。
	  5) 发枪：ply:GiveSwep(class 或 class 表, 弹匣倍数) —— 本体自带，自动填弹匣 + 发弹药。
====================================================================]]

MTFHD = MTFHD or {}
MTFHD.SOLDIERS = MTFHD.SOLDIERS or {}

-- 通用常量（兵种文件里各自写自己的颜色/数值，这里只是兜底与门控用）
MTFHD.COLOR           = MTFHD.COLOR or Color(64, 64, 64) -- 深灰色兜底
MTFHD.DEFAULT_SOLDIER = MTFHD.DEFAULT_SOLDIER or "MTFNU7Soldier"

-- 查某个玩家对应的兵种配置（不是本包职业 → nil）
function MTFHD.SoldierCfg(ply)
	if not IsValid(ply) then return nil end
	return MTFHD.SOLDIERS[ply.PlayerClassName]
end

-- 是否"生效"：兵种键 + 当前模型必须正是本包引用的 Nu-7 皮肤。
--   玩家换了别的皮肤 → 所有机制不运行（CheckSkin 负责提示 + 清理）。
function MTFHD.IsActive(ply)
	local cfg = MTFHD.SoldierCfg(ply)
	if not cfg or not cfg.MODEL then return nil end
	if ply:GetModel() ~= cfg.MODEL then return nil end
	return cfg
end

-- face 槽白名单：默认只允许 cfg.ARMOR.face，cfg.ARMOR.faceExtra 里的额外放行
--   （例如指挥官允许经典 mask1 / 新版实体 ent_new_armor_mask1）
function MTFHD.IsFaceAllowed(cfg, name)
	if not cfg or not name then return false end

	local armor = cfg.ARMOR
	if not armor then return false end
	if armor.face and name == armor.face then return true end

	local extra = armor.faceExtra
	return istable(extra) and table.HasValue(extra, name) or false
end

--=====================================================================
-- 模型来源校验（双检）
--   1) file.Exists：内容真的挂载了 —— 订阅 Workshop 或本地 addons 文件夹都算
--   2) engine.GetAddons：若是 Workshop 安装，必须是作者那一条且 mounted（被禁用返回 false）
--   ★ 不拿 wsid 当硬门槛：wiki 明确 engine.GetAddons() 不含文件夹安装的 addon
--=====================================================================
function MTFHD.HasModelAddon(cfg)
	cfg = cfg or MTFHD.SOLDIERS[MTFHD.DEFAULT_SOLDIER]
	if not cfg or not cfg.MODEL or not file.Exists(cfg.MODEL, "GAME") then return false end

	local addons = engine and engine.GetAddons and engine.GetAddons()
	if addons then
		for _, a in ipairs(addons) do
			if tostring(a.wsid) == cfg.MODEL_WSID then
				return a.mounted ~= false -- 本地禁用了这个模型 mod → false
			end
		end
	end

	return true -- 文件夹安装 / 浮动 gma：不在列表里但文件存在，放行
end


--=====================================================================
-- ZC 本地名字前缀（只动 NWString("PlayerName") + 玩家颜色）
--   zchat 用 ply:GetPlayerColor():ToColor() + GetNWString("PlayerName") 显示
--   （zchat/sh_chat.lua:259-260）→ 所以名字颜色 = 玩家颜色
--   ply:Nick()（计分板 / Steam 名）完全不受影响
--=====================================================================
local function ZCBaseName(ply, prefix)
	local base = ply:GetNWString("PlayerName", "")
	if base == "" then return ply:Nick() end
	-- 防重复叠加
	if string.sub(base, 1, #prefix) == prefix then
		base = string.sub(base, #prefix + 1)
	end
	return base
end

function MTFHD.ZCSetName(ply)
	if not IsValid(ply) then return end
	local cfg = MTFHD.SoldierCfg(ply)
	if not cfg then return end

	-- 已换到其它 ZB 阵营：不再套前缀/颜色，避免把新阵营颜色覆盖回深灰
	if ply.mtfhd_role_name and ply.mtfhd_role_name ~= cfg.display then return end

	-- 只在首次进入时记原名/原色，重复调用（重生）不会把带前缀的名字当原名
	if ply.mtfhd_zc_base_name == nil then
		ply.mtfhd_zc_base_name = ZCBaseName(ply, cfg.prefix)
	end
	if ply.mtfhd_zc_base_color == nil then
		ply.mtfhd_zc_base_color = ply:GetPlayerColor()
	end

	ply:SetNWString("PlayerName", cfg.prefix .. ply.mtfhd_zc_base_name)
	ply:SetPlayerColor((cfg.color or MTFHD.COLOR):ToVector())
end

function MTFHD.ZCRestoreName(ply)
	if not IsValid(ply) then return end

	-- 颜色和名字一起还原：否则换职业/阵营后名字颜色仍是 NU7 的深灰
	if ply.mtfhd_zc_base_color ~= nil then
		ply:SetPlayerColor(ply.mtfhd_zc_base_color)
		ply.mtfhd_zc_base_color = nil
	end
	if ply.mtfhd_zc_base_name == nil then return end

	ply:SetNWString("PlayerName", ply.mtfhd_zc_base_name)
	ply.mtfhd_zc_base_name = nil
end

--=====================================================================
-- 外观：先走本体随机外观（衣料 / 身体组 / 玩家名 NetVar 都靠它），再覆盖固定模型
--=====================================================================
function MTFHD.ApplyAppearance(ply)
	if not IsValid(ply) then return end
	local cfg = MTFHD.SoldierCfg(ply)

	ApplyAppearance(ply, nil, nil, nil, true)

	if not cfg or not MTFHD.HasModelAddon(cfg) then
		if not MTFHD._modelWarned then
			MTFHD._modelWarned = true
			print("[MTFHD] 未检测到 Nu-7 模型（Workshop " .. ((cfg and cfg.MODEL_WSID) or "?") .. "），保留本体随机外观")
		end
		return
	end

	ply:SetModel(cfg.MODEL)
	ply:SetSubMaterial() -- 清掉随机模型残留的衣料材质
	MTFHD.ApplyBodygroups(ply)
end

-- 按模型反查兵种配置（尸体 / 布娃娃这类不是玩家的实体用）
function MTFHD.CfgByModel(model)
	for _, cfg in pairs(MTFHD.SOLDIERS) do
		if cfg.MODEL == model then return cfg end
	end
end

-- 身体组件：按名字匹配（Entity:GetBodyGroups 的 BodyGroupData 有 id/name），一次遍历
function MTFHD.ApplyBodygroups(ent, cfg)
	if not IsValid(ent) then return end
	cfg = cfg or MTFHD.SoldierCfg(ent) or MTFHD.CfgByModel(ent:GetModel())

	local want = cfg and cfg.BODYGROUPS
	if not want then return end

	for _, bg in ipairs(ent:GetBodyGroups()) do
		local v = want[bg.name]
		if v then ent:SetBodygroup(bg.id, v) end
	end
end

--=====================================================================
-- 外部引用：客户端从作者 Workshop 页面下载 Nu-7 模型（本包不含模型/材质）
--   本体自己也是这么声明的（loader.lua 顶部 resource.AddWorkshop ×2）
--=====================================================================
if SERVER then
	local wsids = {}
	for _, cfg in pairs(MTFHD.SOLDIERS) do
		if cfg.MODEL_WSID and not wsids[cfg.MODEL_WSID] then
			wsids[cfg.MODEL_WSID] = true
			resource.AddWorkshop(cfg.MODEL_WSID)
		end
	end
end

--=====================================================================
-- 体质：直接覆写 organism 字段（幂等，可重复调用）
--   ★ 体力是表（org.stamina），只有 regen 是乘区；range / max 由本体每帧重算，不碰
--   ★ 出生时 "Player Spawn" 会走 hg.organism.Clear 把全部字段复位，所以要补挂一次
--=====================================================================

-- 只发给该玩家本人（net.Send），不是广播 → 不会污染其他玩家
local function SyncBuffs(org)
	if not SERVER or not hg.send_organism or not IsValid(org.owner) then return end

	-- fullsend = 客户端整表覆盖（本体 cl_statistics.lua:35 的 force 分支）
	org.owner.fullsend = true
	hg.send_organism(org, org.owner)
end

function MTFHD.ApplyBuffs(ply)
	local org = IsValid(ply) and ply.organism
	local cfg = MTFHD.SoldierCfg(ply)
	if not org or not cfg then return end

	-- ★ 首次进入本职业时记录"原本的字段值"，离开时据此还原，
	--   而不是硬写常量（避免把别的插件设过的值也抹成默认）。
	if ply.mtfhd_buffsPrev == nil then
		ply.mtfhd_buffsPrev = {
			bleedingmul = org.bleedingmul,
			legstrength = org.legstrength,
			recoilmul = org.recoilmul,
			staminaRegen = org.stamina and org.stamina.regen or nil,
			jumpPowerMul = ply.JumpPowerMul,
		}
	end

	local phy = cfg.PHY or {}
	org.bleedingmul = phy.BLEEDINGMUL or 1
	org.legstrength = phy.LEGSTRENGTH or 1
	org.recoilmul   = phy.RECOILMUL or 1
	if org.stamina then org.stamina.regen = phy.STAMINA_REGEN or 1 end

	-- 跳跃力：本体 sh_inertia.lua:516 每帧读 ply.JumpPowerMul（默认 1）
	ply.JumpPowerMul = phy.JUMPPOWER or nil

	SyncBuffs(org)
end

function MTFHD.ClearBuffs(ply)
	local org = IsValid(ply) and ply.organism
	if not org then return end

	local prev = IsValid(ply) and ply.mtfhd_buffsPrev or nil

	org.legstrength = prev and prev.legstrength or nil       -- 本体读取处是 org.legstrength or 1
	org.recoilmul   = prev and prev.recoilmul or nil         -- 本体读取处是 org.recoilmul or 1
	org.bleedingmul = (prev and prev.bleedingmul) or 1       -- ★ 必须还原成数值：sv_blood.lua 直接乘它
	if org.stamina then org.stamina.regen = (prev and prev.staminaRegen) or 1 end

	if IsValid(ply) then
		ply.JumpPowerMul = prev and prev.jumpPowerMul or nil
		ply.mtfhd_buffsPrev = nil
	end

	-- ★ 还原也要推一次，否则离开职业后客户端还残留 0.8 的后座
	SyncBuffs(org)
end

--=====================================================================
-- 装备：护甲 / 头盔 / 面罩 / 耳机（不存在的自动跳过）
--   该槽已穿着同一件就跳过：hg.AddArmor 会先 DropArmor 掉出一个实体，重生时不能重复调用
--=====================================================================
function MTFHD.GiveGear(ply)
	if not (hg and hg.AddArmor and hg.GetArmorPlacement) then return end

	local cfg = MTFHD.SoldierCfg(ply)
	if not cfg or not cfg.ARMOR then return end

	ply.armors = ply.armors or {}

	for _, name in pairs(cfg.ARMOR) do
		local placement = name and hg.GetArmorPlacement(name)
		if placement and ply.armors[placement] ~= name then
			hg.AddArmor(ply, name) -- 内部已 SyncArmor
		end
	end
end

--=====================================================================
-- 出生装备：枪 / 近战 / 对讲机 / 医疗（不存在的 class 自动跳过）
--=====================================================================
-- 缺插件的 class 静默跳过（跨包清单统一用 weapons.GetStored 判注册）
local function GiveIfExists(ply, class)
	if weapons.GetStored(class) then ply:Give(class) end
end

function MTFHD.GiveLoadout(ply)
	local cfg = MTFHD.SoldierCfg(ply)
	if not cfg then return end

	-- 枪械：GiveSwep = 本体自带，自动填满弹匣 + 发备弹
	--   PRIMARY / SECONDARY 都可以为 nil（例如指挥官只配一把沙漠之鹰）
	if cfg.PRIMARY and weapons.GetStored(cfg.PRIMARY) then ply:GiveSwep(cfg.PRIMARY, cfg.AMMO_MUL) end
	if cfg.SECONDARY and weapons.GetStored(cfg.SECONDARY) then ply:GiveSwep(cfg.SECONDARY, cfg.AMMO_MUL) end

	-- 其余：投掷物 / 近战 / 医疗（缺哪个插件就跳过哪个）
	for _, class in ipairs(cfg.LOADOUT or {}) do GiveIfExists(ply, class) end
end

--=====================================================================
-- 职业注册：每个兵种各注册一个（player.classList 的键 = 表的键名）
--=====================================================================
for classKey, cfg in pairs(MTFHD.SOLDIERS) do
	-- ★ Lua 5.1 的循环变量在闭包里是同一个变量，必须先拷成每次迭代的新 local
	local key, config = classKey, cfg
	local CLASS = player.RegClass(key)

	CLASS.CanEmitRNDSound     = false -- 不混入普通人的随机闲聊音
	CLASS.CanUseDefaultPhrase = true  -- 保留挨打 / 换弹等默认语音（不设 = 全禁）

	function CLASS.On(self, data)
		if CLIENT then return end

		MTFHD.ApplyAppearance(self)
		MTFHD.ZCSetName(self) -- 外观流程会写 PlayerName，这里基于最终结果加前缀并刷名字颜色

		-- 甲板模板：模型刚换上，补建一次（幂等；只对本职业模型插，别的模型不动）
		if MTFHD.EnsureArmorLayers then MTFHD.EnsureArmorLayers(self) end

		-- 体质：延迟一帧等 organism 就绪（On 可能早于本次出生初始化）
		timer.Simple(0, function()
			if not IsValid(self) or self.PlayerClassName ~= key then return end
			MTFHD.ApplyBuffs(self)
		end)

		-- 出生装备由本体入口派发（与 rebel / refuge 一致）
		if not (type(data) == "table" and data.bNoEquipment) then
			self:PlayerClassEvent("GiveEquipment", self.subClass)
		end
		self.subClass = nil

		-- 近战攻速：WeaponEquip 钩子只覆盖"刚装上的"，这里把手里的武器再扫一遍
		if MTFHD.ScaleMelee then
			local mul = (config.PHY and config.PHY.MELEE_SPEED) or 1
			for _, wep in ipairs(self:GetWeapons()) do
				MTFHD.ScaleMelee(wep, mul)
			end
		end

		if zb and zb.GiveRole then zb.GiveRole(self, config.display, config.color or MTFHD.COLOR) end
	end

	function CLASS.Off(self)
		if CLIENT then return end

		MTFHD.ZCRestoreName(self) -- 离开职业 → 去掉 ZC 名字前缀并还原颜色
		self.mtfhd_role_name = nil
		if MTFHD.RemoveGear then MTFHD.RemoveGear(self) end -- 换职业卸下夜视仪；死亡时不移除

		-- 体质还原：延迟一帧，避免和紧接着新职业的 On 抢同一帧
		timer.Simple(0, function()
			if not IsValid(self) then return end
			MTFHD.ClearBuffs(self)
		end)

		-- 近战攻速还原：手里的武器计时回到本体默认，避免换职业后还带着加速
		if MTFHD.ScaleMelee then
			for _, wep in ipairs(self:GetWeapons()) do
				if IsValid(wep) and wep.mtfhdMeleeMul then MTFHD.ScaleMelee(wep, 1) end
			end
		end

		-- 卸护甲：延迟一帧再看，确保是"真的换走了"才卸（同职业重设不卸）
		-- ★ 必须把 key 传进去：延迟到下一帧时 PlayerClassName 可能已经是新职业了
		timer.Simple(0, function()
			if not IsValid(self) or self.PlayerClassName ~= key then
				if IsValid(self) and MTFHD.RemoveArmor then MTFHD.RemoveArmor(self, key) end
			end
		end)
	end

	function CLASS.GiveEquipment(self)
		MTFHD.GiveLoadout(self)
		MTFHD.GiveGear(self)
		if MTFHD.EnsureGear then MTFHD.EnsureGear(self) end -- 夜视仪（ent_new_nvg_base）
	end
end

-- ZC 文字内心独白：本体 Combine / Gordon 用 HG_CanThoughts 返回 false 关掉。
--   这里只对本包兵种返回 false，其他职业仍走本体提示。
hook.Add("HG_CanThoughts", "MTFHD_NoThoughts", function(ply)
	if IsValid(ply) and MTFHD.IsActive(ply) then return false end
end)

--=====================================================================
-- 移速：按玩家所属兵种取倍率（所有兵种都是 1.0 时不注册钩子，零开销）
--=====================================================================
local anySpeed = false
for _, cfg in pairs(MTFHD.SOLDIERS) do
	if (cfg.PHY and cfg.PHY.SPEED_MUL or 1) ~= 1 then anySpeed = true break end
end

if anySpeed then
	-- ★ 性能：移动钩子每秒会被调用几十次/人。皮肤校验在这里做 0.25 秒节流，
	--   平时只读一个布尔值；GetModel 比较每人每秒最多 4 次。
	--   受击 / 护甲等低频路径仍然用 MTFHD.IsActive 实时判定（切换皮肤立刻不挡弹）。
	local SKIN_CHECK_INTERVAL = 0.25

	hook.Add("HG_MovementCalc_2", "MTFHD_Speed", function(mul, ply)
		if not IsValid(ply) then return end

		local now = CurTime()
		if (ply.mtfhd_skinCheckAt or 0) <= now then
			ply.mtfhd_skinCheckAt = now + SKIN_CHECK_INTERVAL
			if MTFHD.CheckSkin then MTFHD.CheckSkin(ply) end
		end

		-- 缓存判定：false = 已确认换了皮肤（CheckSkin 负责清理与提示）
		if ply.mtfhd_skinOK == false then return end

		local cfg = MTFHD.SoldierCfg(ply)
		if not cfg then return end

		local speed = cfg.PHY and cfg.PHY.SPEED_MUL or 1
		if speed ~= 1 then mul[1] = (mul[1] or 1) * speed end
	end)
end

--=====================================================================
-- 近战攻击速度 ×1.15（仅本职业）
--   本体 weapon_melee 没有 per-player 攻速字段（org.meleespeed 是死字段；
--   E11 的 MELEESPEED 实际是 ply.MeleeDamageMul 伤害乘区，见 sh_mtfe11.lua:18）。
--   所以按【武器实例】缩放计时字段，换职业 / 被别人捡走时还原，不污染别人。
--   ★ 只动计时：AttackTimeLength（判定窗口）保持原样，避免变相削弱命中。
--=====================================================================
if SERVER then
	local MELEE_FIELDS = { "AttackTime", "Attack2Time", "WaitTime1", "WaitTime2", "AnimTime1" }

	function MTFHD.ScaleMelee(wep, mul)
		if not IsValid(wep) then return end
		if wep.mtfhdMeleeMul == mul then return end

		local prev = wep.mtfhdMeleeMul or 1
		for _, k in ipairs(MELEE_FIELDS) do
			local v = wep[k]
			if isnumber(v) and v > 0 then
				wep[k] = v / prev * mul
			end
		end
		wep.mtfhdMeleeMul = mul
	end

	hook.Add("WeaponEquip", "MTFHD_MeleeSpeed", function(wep, ply)
		if not IsValid(wep) or not IsValid(ply) then return end

		local cfg = IsValid(ply) and MTFHD.IsActive(ply)
		local mul = cfg and cfg.PHY and cfg.PHY.MELEE_SPEED or 1

		if mul ~= 1 then
			MTFHD.ScaleMelee(wep, mul)
		elseif wep.mtfhdMeleeMul then
			MTFHD.ScaleMelee(wep, 1) -- 被别的职业捡到 → 还原
		end
	end)
end

--=====================================================================
-- 体质补挂 / 痛苦入账（纯服务端）
--=====================================================================
if SERVER then
	-- 出生时 hg.organism.Clear 会把体质字段全部复位，这里在"清空之后"再挂一次
	hook.Add("Player Spawn", "MTFHD_Buffs", function(ply)
		local cfg = MTFHD.SoldierCfg(ply)
		if not cfg then return end

		-- 延迟一帧：等本体 homigrad-organism 的 Org Clear 和 homigrad-inventory
		-- 把 stamina / armors 清完，再补体质与装备，避免加载顺序导致被覆盖
		timer.Simple(0, function()
			if not IsValid(ply) or not MTFHD.SoldierCfg(ply) then return end
			MTFHD.ApplyBuffs(ply)
			MTFHD.GiveGear(ply)
			MTFHD.ZCSetName(ply)
		end)
	end)

	-- 本体 "Org Clear"（sv_organism.lua:5-59）会把 100+ 字段硬写回默认值。
	-- 我们的钩子注册晚于本体 "Main"，在这里紧接着重挂一次：
	--   · 不再依赖 Player Spawn 的 timer 去"猜"时序
	--   · 比自己开 timer 轮询干净（本体自己的模块也挂在这里）
	hook.Add("Org Clear", "MTFHD_BuffsOnClear", function(org)
		local owner = org and org.owner
		if not IsValid(owner) or not MTFHD.IsActive(owner) then return end
		MTFHD.ApplyBuffs(owner)
	end)

	-- ZB 阵营切换：换出 NU7 时还原名字/颜色；换回 NU7 时重新套上
	hook.Add("ZB_GettingRole", "MTFHD_RoleChange", function(ply, name)
		local cfg = MTFHD.SoldierCfg(ply)
		if not cfg then return end
		ply.mtfhd_role_name = name

		if name == cfg.display then
			MTFHD.ZCSetName(ply)
		else
			MTFHD.ZCRestoreName(ply)
		end
	end)

	-- 装备限制：face 槽只允许防毒面具（mask2），其它面罩 / 护目镜 / 面槽夜视仪一律拒绝
	--   ★ 只判本包兵种（SoldierCfg 为 nil 的其他玩家直接放行，零影响）
	hook.Add("CanEquipArmor", "MTFHD_ArmorRestrict", function(ply, equipment)
		local cfg = MTFHD.IsActive(ply)
		if not cfg then return end
		if not isstring(equipment) or not (hg and hg.GetArmorPlacement) then return end

		local name = string.Replace(equipment, "ent_armor_", "")
		local placement = hg.GetArmorPlacement(name)
		if placement == "face" and not MTFHD.IsFaceAllowed(cfg, name) then return false end
	end)

	-- 新装备系统（ent_new_armor_* / ent_new_nvg_base）走 ENT:Wear，
	--   不经过 hg.AddArmor / CanEquipArmor → 上面那条 face 限制管不到它。
	--   这里包一层本体装备基类的 Wear：本包兵种只允许防毒面具
	--   （classic mask2 由 GiveGear 自动穿上），任何占用 FACE 槽的新装备一律拒绝穿戴。
	local function RestrictNewFaceWear()
		if MTFHD.EquipWearWrapped then return end

		local base = scripted_ents and scripted_ents.Get and scripted_ents.Get("ent_zcity_equipment_base")
		if not (base and isfunction(base.Wear)) then return end

		MTFHD.EquipWearWrapped = true

		local nativeWear = base.Wear
		local FACE_SLOT = ZC_ARMOR_SLOT_FACE or 5

		function base.Wear(self, entUser, ...)
			if IsValid(entUser) then
				local cfg = MTFHD.IsActive(entUser)
				if cfg then
					local slots = self.SlotOccupation
					if istable(slots) and slots[FACE_SLOT] then
						-- 白名单：指挥官允许 Balistic Mask 等，其余占用 FACE 的新装备拒绝
						local cls = self.GetClass and self:GetClass() or ""
						if not MTFHD.IsFaceAllowed(cfg, cls) then return end
					end
				end
			end

			return nativeWear(self, entUser, ...)
		end
	end
	RestrictNewFaceWear()
	timer.Simple(0, RestrictNewFaceWear) -- 兜底：本体装备类晚于本文件注册时也能包上

	-- face 槽兜底：有些路径（别的插件直接写 ply.armors、旧存档、掉落物替换等）
	--   会绕过 hg.AddArmor / CanEquipArmor，这里把戴错的 face 件摘掉。
	--   ★ 只处理本包兵种本人；不调 hg.DropArmor（那会掉出实体），直接清表 + SyncArmor。
	local function EnforceFaceArmor(ply)
		if not IsValid(ply) then return end

		local cfg = MTFHD.IsActive(ply)
		local allowed = cfg and cfg.ARMOR and cfg.ARMOR.face
		if not allowed then return end

		local armors = ply.armors
		if not armors then return end

		local cur = armors["face"]
		if cur == nil or MTFHD.IsFaceAllowed(cfg, cur) then return end

		armors["face"] = nil
		if ply.SyncArmor then ply:SyncArmor() end
	end
	MTFHD.EnforceFaceArmor = EnforceFaceArmor

	--=================================================================
	-- 皮肤检查：当前模型必须是本包引用的 Nu-7 模型，否则整套机制不运行
	--   换皮肤 → 清体质 / 卸护甲 / 卸夜视仪 / 还原名字，并打印英文控制台提示
	--   换回 Nu-7 → 自动恢复（体质 / 护甲 / 夜视仪 / 名字）
	--   只在状态切换时打印，出生初始化不刷屏
	--=================================================================
	function MTFHD.CheckSkin(ply)
		if not IsValid(ply) then return end

		local cfg = MTFHD.SoldierCfg(ply)
		if not cfg then
			ply.mtfhd_skinOK = nil
			return
		end

		local ok = ply:GetModel() == cfg.MODEL

		if ply.mtfhd_skinOK == nil then -- 首次记录，静默
			ply.mtfhd_skinOK = ok
			return
		end
		if ply.mtfhd_skinOK == ok then return end
		ply.mtfhd_skinOK = ok

		if ok then
			MTFHD.ApplyBuffs(ply)
			MTFHD.GiveGear(ply)
			MTFHD.ZCSetName(ply)
			if MTFHD.EnsureGear then MTFHD.EnsureGear(ply) end

			print("[MTFHD] Nu-7 model detected for " .. tostring(ply:Nick()) .. " - MTF Nu-7 features enabled.")
			ply:PrintMessage(HUD_PRINTCONSOLE, "[MTFHD] Nu-7 model detected. MTF Nu-7 features enabled.")
		else
			MTFHD.ClearBuffs(ply)
			if MTFHD.RemoveArmor then MTFHD.RemoveArmor(ply, ply.PlayerClassName) end
			if MTFHD.RemoveGear then MTFHD.RemoveGear(ply) end
			MTFHD.ZCRestoreName(ply)

			print(string.format("[MTFHD] %s changed model to '%s' (not the Nu-7 model) - MTF Nu-7 features disabled.",
				tostring(ply:Nick()), tostring(ply:GetModel())))
			ply:PrintMessage(HUD_PRINTCONSOLE, "[MTFHD] Your player model is not the Nu-7 model. MTF Nu-7 features are disabled until you switch back.")
		end
	end

	hook.Add("Player Spawn", "MTFHD_FaceRestrict", function(ply)
		timer.Simple(0, function()
			EnforceFaceArmor(ply)
			MTFHD.CheckSkin(ply)
		end)
	end)
	hook.Add("PlayerInitialSpawn", "MTFHD_FaceRestrict", function(ply)
		timer.Simple(0.5, function()
			EnforceFaceArmor(ply)
			MTFHD.CheckSkin(ply)
		end)
	end)

	-- 低频兜底扫描（5 秒一次）：face 兜底 + 皮肤检查；正常情况只是几次表读
	timer.Create("MTFHD_FaceRestrictSweep", 5, 0, function()
		for _, p in ipairs(player.GetAll()) do
			EnforceFaceArmor(p)
			MTFHD.CheckSkin(p)
		end
	end)

	--=================================================================
	-- 疼痛（照抄 E11 NTF · sh_mtfe11.lua:564-589）
	--   疼痛：org.painadd 是本体 sv_input:812 累加的「待入账痛觉」缓冲，
	--         sv_pain 每 tick 从它往 org.avgpain 搬 → 只削「本次新增量」，
	--         不整体缩放（整体缩放会越打越不痛，且和快照时机无关）。
	--   ★ 不能直接乘 org.pain：它由 sv_pain:104 每 tick 用 avgpain 重算，
	--     乘完下一 tick 就被覆盖（等于没生效）。
	--   恐惧：完全不改（ZC 原版行为；这里的封顶逻辑已删除）
	--=================================================================
	-- 活人或其假尸体（倒地）都算
	-- ★ 性能：伤害事件是全服高频路径。原来是 "是玩家 ? 玩家 : hg.RagdollOwner(ent)"，
	--   对 NPC / 世界 / 其他实体每次都要反查主人 → 现在只有布娃娃才反查。
	local function MTFHDOwner(ent)
		if not IsValid(ent) then return end

		if ent:IsPlayer() then
			if MTFHD.SOLDIERS[ent.PlayerClassName] then return ent end
			return
		end

		if not ent:IsRagdoll() then return end
		local ply = hg.RagdollOwner and hg.RagdollOwner(ent)
		if IsValid(ply) and MTFHD.SOLDIERS[ply.PlayerClassName] then return ply end
	end

	-- 疼痛快照：本钩子跑在本体把本次伤害写进 org.painadd（sv_input:812）之前
	hook.Add("PreHomigradDamage", "MTFHD_PainSnapshot", function(ply)
		local owner = MTFHDOwner(ply)
		local org = owner and owner.organism
		if org then org.mtfhd_painBefore = org.painadd or 0 end
	end)

	hook.Add("HomigradDamage", "MTFHD_Toughness", function(ply)
		local owner = MTFHDOwner(ply)
		local org = owner and owner.organism
		if not org then return end

		-- 抗疼：只削本次新增的那一段，连续射击不会越打越不痛
		local before = org.mtfhd_painBefore
		if before then
			local painadd = org.painadd or 0
			if painadd > before then
				local scfg = MTFHD.IsActive(owner)
				local pmul = scfg and ((scfg.PHY or {}).PAINMUL or 1) or 1
				org.painadd = before + (painadd - before) * pmul
			end
			org.mtfhd_painBefore = nil
		end
	end)

end

--=====================================================================
-- 脚步音：照抄 SWAT（sh_swat.lua:51-67）→ zcitysnd/player/footsteps_military/
--   HG_PlayerFootstep 是纯服务端钩子（sh_footsteps.lua:58）：
--   返回真值 = 本体不再走默认脚步。
--   ★ 路径解析按原始音缓存：string.Replace + SoundDuration 不必每一步重算
--=====================================================================
if SERVER then
	local footstepCache = {}

	hook.Add("HG_PlayerFootstep", "MTFHD_Footsteps", function(ply, pos, foot, sound, volume, rf)
		if not (IsValid(ply) and ply:Alive() and MTFHD.IsActive(ply)) then return end

		local ent = hg.GetCurrentCharacter(ply)
		if ply:IsWalking() or ply:Crouching() or ent ~= ply then return end

		local snd = footstepCache[sound]
		if snd == nil then
			snd = "zcitysnd/" .. string.Replace(sound, "player/footsteps", "player/footsteps_military/")
			if SoundDuration(snd) <= 0 then snd = sound end -- 缺文件就退回原音
			footstepCache[sound] = snd
		end

		EmitSound(snd, pos, ply:EntIndex(), CHAN_AUTO, volume, 75, nil, changePitch(math.random(95, 105)))
		return true
	end)
end

--=====================================================================
-- 客户端：本地缺模型时提示一次（订阅链接；只在缺的时候才说话）
--=====================================================================
if CLIENT then
	hook.Add("InitPostEntity", "MTFHD_ModelWarn", function()
		local cfg = MTFHD.SOLDIERS[MTFHD.DEFAULT_SOLDIER]
		if MTFHD.HasModelAddon(cfg) then return end

		print("[MTFHD] 本地未挂载 Nu-7 模型，MTF HD 会显示 ERROR 模型")
		chat.AddText(Color(255, 160, 160), "[MTFHD] 缺少 Nu-7 模型，请订阅：https://steamcommunity.com/sharedfiles/filedetails/?id=" .. ((cfg and cfg.MODEL_WSID) or ""))
	end)

	-- 验证用：客户端控制台 mtfhd_recoil → 打印本地 organism 的后座倍率
	--   切成本职业后应为 0.8；如果还是 1，说明同步没到位
	if not MTFHD._cmdRecoil then
		MTFHD._cmdRecoil = true
		concommand.Add("mtfhd_recoil", function()
			local lply = LocalPlayer()
			if not IsValid(lply) then return end
			local org = lply.organism
			print("[MTFHD] 客户端 recoilmul =", org and org.recoilmul or "nil")
		end)
	end

	-- 钩锁兼容层（照抄 E11）：本体 weapon_grapplinghook 用 `if self.DatWorldModel then`
	-- 判不住 NULL 实体，失效后每帧 DrawModel 报错；只包一层，无常驻 Think
	do
		local tries = 0
		local function PatchGrapple()
			local swep = weapons.GetStored("weapon_grapplinghook")
			if not swep or not isfunction(swep.DrawWorldModel) then
				tries = tries + 1
				if tries < 8 then timer.Simple(2, PatchGrapple) end
				return
			end
			if swep.MTFHD_GrapplePatched then return end
			swep.MTFHD_GrapplePatched = true

			local origDraw = swep.DrawWorldModel
			local warned = false
			function swep:DrawWorldModel()
				if self.DatWorldModel ~= nil and not IsValid(self.DatWorldModel) then
					self.DatWorldModel = nil
				end
				local ok, err = pcall(origDraw, self)
				if not ok then
					self.DatWorldModel = nil
					if not warned then
						warned = true
						print("[MTFHD] Grappling Hook 渲染异常已拦截: " .. tostring(err))
					end
				end
			end
		end
		PatchGrapple()
	end
end

--=====================================================================
-- 测试指令：控制台 mtfhd_class [玩家名/SteamID] [兵种键，默认 Soldier]
--   例：mtfhd_class "张三" MTFNU7MachineGunner
--=====================================================================
if SERVER then
	if not MTFHD._cmdClass then
		MTFHD._cmdClass = true
		concommand.Add("mtfhd_class", function(ply, cmd, args)
			local target = IsValid(ply) and ply or nil

			if args[1] then
				for _, p in ipairs(player.GetAll()) do
					if p:Nick() == args[1] or p:SteamID() == args[1] then
						target = p
						break
					end
				end
			end
			if not IsValid(target) then return end

			local classKey = args[2] or MTFHD.DEFAULT_SOLDIER
			if not MTFHD.SOLDIERS[classKey] then
				if IsValid(ply) then
					ply:ChatPrint("可用兵种: " .. table.concat((function()
						local keys = {}
						for k in pairs(MTFHD.SOLDIERS) do keys[#keys + 1] = k end
						table.sort(keys)
						return keys
					end)(), ", "))
				end
				return
			end

			target:SetPlayerClass(classKey, { bNoEquipment = false })
			if IsValid(ply) then
				ply:ChatPrint("Changed class of " .. target:Name() .. " to " .. classKey)
			end
		end)
	end
end

return MTFHD

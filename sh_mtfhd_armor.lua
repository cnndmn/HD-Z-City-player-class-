-- SPDX-License-Identifier: AGPL-3.0-only
-- 本文件是 MTF Nu-7 Hammer Down 的一部分；许可证见仓库根目录 LICENSE。

--[[=====================================================================
	MTF HD · 护甲机制（不含任何兵种数值）

	结构照本体联合军：hg.armor 注册 + organism.input_list 回调 + 器官层附加盒。
	每个兵种的护甲件 ID / 各部位防护值 / 钝伤吸收 / 甲板布局，都在：
	  lua/mtfhd/soldiers/sh_mtfhd_class_*.lua 的 MTFHD.ARMOR_DEFS 段

	★ 命中链（本体源码）：
	   sv_input.lua 组 boxs → Trace → Trace_Bullet(organ) → input_list 按 organ 第 1 项派发
	  回调第 9 参 organ 的 [8] = 该块甲板自己的防护值 → 同职业不同部位互不影响
	★ 护甲盒是否生效由 sh_hitboxorgans.lua:60 的
	  table.HasValue(ent.armors, organ[1]) 决定 → 必须先穿上对应护甲件
	★ 器官模板是全局共享表（sh_hitboxorgans_manual.lua:459），
	  所以只需插入一次；按第 9 项标签幂等，热重载不会重复叠加
====================================================================]]

MTFHD = MTFHD or {}
MTFHD.ARMOR_DEFS = MTFHD.ARMOR_DEFS or {}
if MTFHD.armorLoaded then return end
MTFHD.armorLoaded = true

--=====================================================================
-- 1) 甲板布局 & 兵种护甲定义
--    数值在兵种文件里：lua/mtfhd/soldiers/*.lua（ARMOR_DEFS 那段）
--    本文件只做：取表 → 注册护甲件 → 插入甲板 → 命中结算
--    organ 结构：{ 护甲ID, 强度, 骨骼内偏移, 骨骼内角度, 半尺寸, 调试色,
--                  true, 该板防护值, 去重标签 }
--=====================================================================

-- 某个兵种忘了写 layers 时兜底（默认布局，含大臂）
for _, def in pairs(MTFHD.ARMOR_DEFS) do
	def.layers = def.layers or {} -- 兵种文件里写死了；缺省就当没有甲板
end

-- 护甲件 ID → 该兵种的护甲定义
MTFHD.ARMOR_BY_ID = {}
for _, def in pairs(MTFHD.ARMOR_DEFS) do
	if def.torsoId then MTFHD.ARMOR_BY_ID[def.torsoId] = def end
	if def.headId then MTFHD.ARMOR_BY_ID[def.headId] = def end
end
--=====================================================================
-- 3) 护甲件注册（模型为空 = 只做防护判定，不渲染）
--=====================================================================
hg.armor = hg.armor or {}
hg.armor.torso = hg.armor.torso or {}
hg.armor.head  = hg.armor.head  or {}

for classKey, def in pairs(MTFHD.ARMOR_DEFS) do
	hg.armor.torso[def.torsoId] = {
		"torso", "", Vector(-9, 2.5, 0), Angle(0, 92, 90),
		protection = def.rating,
		bone = "ValveBiped.Bip01_Spine2",
		model = "", femPos = Vector(0, 0, 0), scale = 1, femscale = 1,
		effect = "MetalSpark", surfaceprop = 77, mass = 8,
		ScrappersSlot = "Armor", nodrop = true, Spawnable = false,
		whitelistClasses = { [classKey] = true },
	}

	if def.headId then
		hg.armor.head[def.headId] = {
			"head", "", Vector(1, -2, 0), Angle(180, 110, 90),
			protection = def.headRating or 0,
			bone = "ValveBiped.Bip01_Head1",
			model = "", viewmaterial = false, femPos = Vector(0, 0, 0), scale = 1, femscale = 1,
			effect = "MetalSpark", surfaceprop = 77, mass = 3,
			ScrappersSlot = "Armor", nodrop = true, Spawnable = false,
			whitelistClasses = { [classKey] = true },
		}
	end
end

--=====================================================================
-- 4) 甲板插入（幂等，按 tag 去重；清理已废弃的旧甲板）
--=====================================================================
local function InsertArmorLayers(def, tbl)
	if not tbl then return end

	local validTags = {}
	local ownIds = { [def.torsoId] = true }
	if def.headId then ownIds[def.headId] = true end
	for _, layers in pairs(def.layers) do
		for _, layer in ipairs(layers) do
			validTags[layer[9]] = true
		end
	end

	for bone, layers in pairs(def.layers) do
		local list = tbl[bone]
		if list then
			-- 清掉本兵种的旧甲板：无标签的，或标签已不在当前布局里的（已删除的部位）
			for i = #list, 1, -1 do
				local o = list[i]
				if istable(o) and ownIds[o[1]] and (o[9] == nil or not validTags[o[9]]) then
					table.remove(list, i)
				end
			end

			-- 按第 9 项唯一标签幂等插入
			for _, layer in ipairs(layers) do
				local exists = false
				for _, o in ipairs(list) do
					if o[9] ~= nil and o[9] == layer[9] then exists = true break end
				end
				if not exists then
					table.insert(list, 1, table.Copy(layer))
				end
			end
		end
	end
end

-- 按实体解析它该用哪套甲板：玩家看职业，尸体/布娃娃看模型
local function DefFor(ent)
	if not IsValid(ent) then return end

	if ent:IsPlayer() then
		return MTFHD.ARMOR_DEFS[ent.PlayerClassName]
	end

	for classKey, cfg in pairs(MTFHD.SOLDIERS or {}) do
		if cfg.MODEL == ent:GetModel() then return MTFHD.ARMOR_DEFS[classKey] end
	end
end

-- GetHitBoxOrgans(model, ent) 需要有效实体（内部 ThatPlyIsFemale 会解引用）
local function EnsureArmorLayers(ent)
	if not IsValid(ent) then return end
	if not hg.organism or not hg.organism.GetHitBoxOrgans then return end

	-- 只给"我们兵种"的实体建甲板：器官模板是全局共享表，给所有模型插会白跑
	local def = DefFor(ent)
	if not def then return end

	local ok, tbl = pcall(hg.organism.GetHitBoxOrgans, ent:GetModel(), ent)
	if ok then
		InsertArmorLayers(def, tbl)
	else
		ErrorNoHalt("[MTFHD] GetHitBoxOrgans 失败: " .. tostring(tbl) .. "\n")
	end
end
MTFHD.EnsureArmorLayers = EnsureArmorLayers -- 供职业 On 里补建（模型刚换上时）

-- 尸体护甲盒可用性修复：
--   本体 ShootMatrix 对 ragdoll 会用 RagdollOwner 的 armors 判断 organ[7] 是否启用，
--   但 PostPlayerDeath 的 TransferItems 会把死者玩家的 armors 清空 → 尸体护甲盒被跳过，
--   子弹直接走肉体伤害 → 未击穿也生成伤口。这里用 ragdoll 自己的 armors 兜底。
--   只对有 armors 的尸体返回 true，活人 / 无甲尸体不受影响。
hook.Add("HG_OrganAvalible", "MTFHD_CorpseArmorAvailable", function(ent, name)
	if not IsValid(ent) then return end

	local rag = ent
	if ent:IsPlayer() and not ent:Alive() then
		rag = IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent:GetNWEntity("RagdollDeath")
	end

	if not IsValid(rag) or not rag:IsRagdoll() then return end
	if rag.armors and table.HasValue(rag.armors, name) then return true end
end)

--=====================================================================
-- 5) 服务端：命中结算 + 穿戴
--=====================================================================
if SERVER then
	-- 调试开关：mtfhd_armor_debug 1 → 每次命中打印"命中的是哪块甲板"
	-- ★ 用本地布尔缓存：连射时每发都 GetBool() 是白白多一次 ConVar 查询
	local armorDebug = ConVarExists("mtfhd_armor_debug") and GetConVar("mtfhd_armor_debug") or CreateConVar("mtfhd_armor_debug", "0", FCVAR_ARCHIVE, "打印 MTFHD 护甲命中判定")
	local armorDebugOn = armorDebug:GetBool()
	cvars.AddChangeCallback("mtfhd_armor_debug", function(_, _, new)
		armorDebugOn = tostring(new) == "1"
	end, "MTFHD_ArmorDebug")

	-- 穿透值：物理子弹拿不到 .bullet.Penetration（inflictor 是开枪玩家，不是子弹），
	-- 缺失时从攻击者当前弹药反查 hg.ammotypeshuy[弹药].BulletSettings.Penetration。
	-- 按 ammoID 记忆化：同一弹种只查一次。
	local penCache = {}

	-- 逐发记账："这一发被护甲挡住了"（键 = dmgInfo，弱键；连射的每发互不干扰）
	local blockedHits = setmetatable({}, { __mode = "k" })
	-- 逐发记账："这一发已经压过伤害倍率"（多块甲板重叠时只压一次）
	local scaledHits = setmetatable({}, { __mode = "k" })

	-- 命中特效：按玩家节流（0.06 秒最多一次）
	--   连射时每发都走判定，但特效/撞击声不会堆成刷屏（判定本身一发不少）。
	local FX_INTERVAL = 0.06
	local curTime = CurTime

	local function GetPenetration(dmgInfo)
		-- ★ 快路径：dmgInfo 自带弹药 ID（原生调用，不遍历实体/武器），命中缓存直接返回。
		local ammoID = dmgInfo:GetAmmoType()
		if ammoID and ammoID > 0 then
			local cached = penCache[ammoID]
			if cached ~= nil then return cached end
		end

		local inf = dmgInfo:GetInflictor()

		if IsValid(inf) and inf.bullet and inf.bullet.Penetration then
			return inf.bullet.Penetration
		end
		if IsValid(inf) and inf.Penetration then
			return inf.Penetration
		end

		-- 爆炸时 GetActiveWeapon 返回 NULL（Lua 里 truthy），必须 IsValid 判武器
		local wep = IsValid(inf) and inf:IsPlayer() and inf:GetActiveWeapon()
		ammoID = (IsValid(wep) and wep.GetPrimaryAmmoType and wep:GetPrimaryAmmoType()) or ammoID

		local cached = ammoID and penCache[ammoID]
		if cached ~= nil then return cached end
		if not ammoID then return 1 end

		local an = game.GetAmmoName(ammoID)
		local t = an and hg.ammotypeshuy and hg.ammotypeshuy[an]
		local pen = (t and t.BulletSettings and t.BulletSettings.Penetration) or 1

		penCache[ammoID] = pen
		return pen
	end

	-- 照抄本体 protec 的公式（protec 是 sv_equipment.lua 的文件局部函数，外部取不到）
	local function MTFHDProtect(org, dmgInfo, placement, armorID, hit, organ)
		local owner = org.owner
		if not IsValid(owner) then return 0 end

		-- 皮肤检查：当前模型不是本包 Nu-7 → 整套护甲机制不运行
		if MTFHD.IsActive and not MTFHD.IsActive(owner) then return 0 end

		local def = MTFHD.ARMOR_BY_ID[armorID]
		local fallback = def and (def.rating or 10) or 10

		-- 命中哪块甲板就用哪块的防护值（organ[8] 是我们自己写入的）
		local rating = (organ and organ[8]) or fallback
		if type(rating) ~= "number" then
			local item = hg.armor[placement] and hg.armor[placement][armorID]
			rating = (item and item.protection) or fallback
		end

		local pen = GetPenetration(dmgInfo)

		-- 不创建新表：没耐久数据时直接按 1 算
		local health = owner.armors_health and owner.armors_health[armorID] or 1
		local prot = (rating - pen) * health

		if armorDebugOn then
			print(string.format("[MTFHD] 甲板=%s rating=%s pen=%.1f → %s",
				tostring(organ and organ[9]), tostring(rating), pen, prot < 0 and "击穿" or "挡住"))
		end

		-- 命中特效（火花 / 撞击声）：纯表现，节流不影响护甲判定
		local now = curTime()
		if (owner.mtfhd_armorFxAt or 0) + FX_INTERVAL <= now then
			owner.mtfhd_armorFxAt = now

			-- 统一金属火花：本体 ArmorEffect 击穿时会固定请求 surfaceprop 67
			-- （impact_plastic），content 没这个粒子就刷屏；这里直接走 77
			if hg.ArmorEffectEx then
				hg.ArmorEffectEx(owner, dmgInfo, "MetalSpark", 77)
			elseif hg.ArmorEffect then
				hg.ArmorEffect(placement, armorID, dmgInfo, org, hit, prot)
			end
		end

		-- 击穿：对齐本体新护甲（sv_equipment.lua protec）：
		--   击穿时也按 PenetratedDamageMul 压一次伤害，然后放行子弹。
		if prot < 0 then
			blockedHits[dmgInfo] = nil
			if def and def.penetratedMul and not scaledHits[dmgInfo] then
				scaledHits[dmgInfo] = true
				dmgInfo:ScaleDamage(def.penetratedMul)
			end
			return 0
		end

		-- 未击穿：先转成钝器，再走削减 / 冲击力处理。
		-- 本体 protec 也是这个顺序；DMG_CLUB 让后续伤害派生不走子弹路径，
		-- blockedHits 再让伤口钩子直接 restricted，双保险防止假伤口。
		blockedHits[dmgInfo] = true
		dmgInfo:SetDamageType(DMG_CLUB)

		-- ★ 对齐本体新护甲（ent_new_armor_* 的 ProtectionDamageMul）：
		--   未击穿时按 protectedMul 压一次伤害（每发只压一次）。
		if def and def.protectedMul and not scaledHits[dmgInfo] then
			scaledHits[dmgInfo] = true
			dmgInfo:ScaleDamage(def.protectedMul)
		end

		-- ★ 兼容旧字段：blockedKeep 仍可用（会在 protectedMul 之后再乘）
		if def and def.blockedKeep then
			dmgInfo:ScaleDamage(def.blockedKeep)
		end

		-- 未击穿：冲击力按该兵种的 impact 值削减（与 blunt 同值；未填则回退 0.4）
		local impactMul = def and (def.impact or def.blunt) or 0.4
		dmgInfo:SetDamageForce(dmgInfo:GetDamageForce() * impactMul)
		return 0.9
	end

	hg.organism = hg.organism or {}
	hg.organism.input_list = hg.organism.input_list or {}

	-- 每个兵种的躯干/头部各注册一个回调（第 9 参 organ 必须透传）
	--   没有头部件（headId = nil，例如指挥官"头部无甲"）就只注册躯干
	for _, def in pairs(MTFHD.ARMOR_DEFS) do
		local torsoId, headId = def.torsoId, def.headId

		if torsoId then
			hg.organism.input_list[torsoId] = function(org, bone, dmg, dmgInfo, boneName, dir, hit, ricochet, organ)
				return MTFHDProtect(org, dmgInfo, "torso", torsoId, hit, organ)
			end
		end

		if headId then
			hg.organism.input_list[headId] = function(org, bone, dmg, dmgInfo, boneName, dir, hit, ricochet, organ)
				return MTFHDProtect(org, dmgInfo, "head", headId, hit, organ)
			end
		end
	end

	--=================================================================
	-- 钝伤吸收前置结算：只作用于「命中点落在甲板内」的子弹
	--   本体 sv_input.lua:612 调本钩子 → :615 才把 GetDamage() 快照进 dmg_before
	--   → 削减必须发生在快照之前，否则流血 / 疼痛 / 休克全按未削减值派生。
	--   ★ hitgroup 在这个版本传进来不可靠，而且手臂 hitgroup 会把前臂 / 手也算进去；
	--     所以直接用 def.layers 的骨骼位置 + 半尺寸做局部盒判定，
	--     没甲板的位置（腿、手、前臂、长官头部等）完全不吃减伤。
	--=================================================================
	local localAng = Angle(0, 0, 0)
	local HIT_TOL = 2 -- 命中点在甲板表面外 2 单位内也算命中，避免贴边漏判

	local function HitProtectedBone(ply, def, dmgInfo)
		if not def or not def.layers then return false end

		local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) or ply
		if not IsValid(body) then return false end

		local armors = ply.armors
		if not armors then return false end

		local dmgPos = dmgInfo:GetDamagePosition()
		for boneName, layers in pairs(def.layers) do
			local boneIndex = body:LookupBone(boneName)
			if boneIndex then
				local bonePos, boneAng = body:GetBonePosition(boneIndex)
				if bonePos then
					local localPos = WorldToLocal(dmgPos, localAng, bonePos, boneAng)
					for _, layer in ipairs(layers) do
						local armorID, _, offset, _, halfSize = layer[1], layer[2], layer[3], layer[4], layer[5]
						if (armors["torso"] == armorID or armors["head"] == armorID) and offset and halfSize then
							if math.abs(localPos.x - offset.x) <= halfSize.x + HIT_TOL
								and math.abs(localPos.y - offset.y) <= halfSize.y + HIT_TOL
								and math.abs(localPos.z - offset.z) <= halfSize.z + HIT_TOL then
								return true
							end
						end
					end
				end
			end
		end
		return false
	end

	hook.Add("PreHomigradDamage", "MTFHD_ArmorBlunt", function(ply, dmgInfo)
		if not IsValid(dmgInfo) then return end
		if not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) then return end

		local def = IsValid(ply) and MTFHD.ARMOR_DEFS[ply.PlayerClassName]
		if not def then return end
		-- 皮肤检查：当前模型不是本包 Nu-7 → 不吃钝伤吸收
		if MTFHD.IsActive and not MTFHD.IsActive(ply) then return end
		if not HitProtectedBone(ply, def, dmgInfo) then return end

		dmgInfo:ScaleDamage(def.blunt or 1)
	end)

	--=================================================================
	-- 没击穿 → 不留枪伤贴图
	--   本体 sv_input.lua:882 调本钩子，:884 只要 hook_info.restricted 为真就跳过
	--=================================================================
	hook.Add("PreHomigradDamageBulletBleedAdd", "MTFHD_NoWoundWhenBlocked", function(ent, org, dmgInfo, hitgroup, harm, hitBoxs, inputHole, hook_info)
		if not hook_info or not blockedHits[dmgInfo] then return end

		hook_info.restricted = true
		hook_info.bleed = 0
	end)

	-- 清理逐发标记：HomigradDamage 排在 wound 结算之后，必定跑到；弱表再兜一层防泄漏
	hook.Add("HomigradDamage", "MTFHD_BlockedCleanup", function(ply, dmgInfo)
		if dmgInfo then blockedHits[dmgInfo] = nil end
	end)

	--=================================================================
	-- 卸下（穿戴统一走 sh_mtfhd.lua 的 MTFHD.GiveGear → hg.AddArmor）
	--=================================================================
	function MTFHD.RemoveArmor(ply, classKey)
		if not IsValid(ply) or not ply.armors then return end

		-- classKey：换职业时下一帧 PlayerClassName 已经是新职业了，必须由调用方传
		local def = MTFHD.ARMOR_DEFS[classKey or ply.PlayerClassName]
		if not def then return end

		local changed = false
		if ply.armors["torso"] == def.torsoId then ply.armors["torso"] = nil changed = true end
		if def.headId and ply.armors["head"] == def.headId then ply.armors["head"] = nil changed = true end

		-- 面罩 / 耳机一起卸，否则换职业后残留
		if def.face and ply.armors["face"] == def.face then ply.armors["face"] = nil changed = true end
		if def.ears and ply.armors["ears"] == def.ears then ply.armors["ears"] = nil changed = true end

		if changed and ply.SyncArmor then ply:SyncArmor() end
	end

	-- 器官模板初始化：只对我们兵种/模型建甲板（全局共享表，别给所有模型插）
	hook.Add("PlayerInitialSpawn", "MTFHD_ArmorLayerInit", EnsureArmorLayers)
	hook.Add("Player Spawn", "MTFHD_ArmorLayerInit", EnsureArmorLayers)

	timer.Simple(1, function()
		for _, p in ipairs(player.GetAll()) do EnsureArmorLayers(p) end
	end)

	--=================================================================
	-- 尸体保留护甲（对齐联合军的 force 语义）
	--=================================================================
	local function ApplyCorpseArmor(ragdoll, def)
		if not IsValid(ragdoll) or not def then return end

		ragdoll.armors = ragdoll.armors or {}
		ragdoll.armors["torso"] = def.torsoId
		if def.headId then ragdoll.armors["head"] = def.headId end

		ragdoll.armors_health = ragdoll.armors_health or {}
		ragdoll.armors_health[def.torsoId] = 1
		if def.headId then ragdoll.armors_health[def.headId] = 1 end

		ragdoll:SetNetVar("Armor", ragdoll.armors)
		EnsureArmorLayers(ragdoll)
	end

	hook.Add("RagdollDeath", "MTFHD_CorpseArmor", function(ply, ragdoll)
		if not IsValid(ply) or not IsValid(ragdoll) then return end

		local def = MTFHD.ARMOR_DEFS[ply.PlayerClassName]
		if not def then return end

		-- 布娃娃同步：模型与 bodygroup（头盔 / 面罩 / 耳机等）跟活人一致
		if ragdoll:GetModel() ~= ply:GetModel() then ragdoll:SetModel(ply:GetModel()) end
		if MTFHD.ApplyBodygroups then MTFHD.ApplyBodygroups(ragdoll) end

		ApplyCorpseArmor(ragdoll, def)
		timer.Simple(0, function() ApplyCorpseArmor(ragdoll, def) end)
	end)

	for classKey, def in pairs(MTFHD.ARMOR_DEFS) do
		print(string.format("[MTFHD] 护甲已加载 %s：头部 %s / 其余 %s，钝伤吸收 %d%%",
			classKey, tostring(def.headRating or 0), tostring(def.rating or 0), math.Round((1 - (def.blunt or 1)) * 100)))
	end
end

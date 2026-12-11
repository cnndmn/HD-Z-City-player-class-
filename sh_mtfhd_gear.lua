-- SPDX-License-Identifier: AGPL-3.0-only
-- 本文件是 MTF Nu-7 Hammer Down 的一部分；许可证见仓库根目录 LICENSE。

--[[=====================================================================
	MTF HD · 夜视仪（照抄 E11 NTF 的 ent_new_nvg_base 逻辑）
	----------------------------------------------------------------------
	夜视仪 = 本体 ent_new_nvg_base（新装备系统，EYES 槽）
	· 穿戴：ents.Create → SetPos → Spawn → Wear(ply)（正常穿戴，写 zc_equipment 数组与槽位映射）
	· 不锁：不拦截 Use / Unwear —— 脱戴、丢弃、被拿走全走本体原逻辑
	· 爆头：hg.ExplodeHead → 夜视仪跟着没
	· 轮盘开关项【只针对新版夜视仪】：
	    玩家身上是 ent_new_nvg_base 时才加 "Night Vision: ON/OFF"；
	    旧版夜视仪（face 槽 nightvision1）或别的 mod 的夜视仪 → 不加我们的项，
	    由 zc 原版项目 / 那个 mod 自己的选项接管（直到玩家用上新版夜视仪）。
	· 耳机 / 防毒面具不在这里：走各兵种配置里的 ARMOR.ears / ARMOR.face
====================================================================]]

MTFHD = MTFHD or {}

if not MTFHD.SOLDIERS then return MTFHD end

local NVG_ENT   = "ent_new_nvg_base"
local EYES_SLOT = ZC_ARMOR_SLOT_EYES or 6

-- 按 EYES 槽映射找夜视仪（双端可用）
local function FindNVGEnt(ply)
	if ply.GetEquipmentBySlot then
		local ent = ply:GetEquipmentBySlot(EYES_SLOT)
		if IsValid(ent) and ent:GetClass() == NVG_ENT then return ent end
	end
	return nil
end


-- 网络串只在服务端注册（客户端 util.AddNetworkString 为 nil，调用会中断 include）
-- ★ 只在服务端注册一次。不要用 util.NetworkStringToID 判重：未注册时它返回 0，
--   而 Lua 里 0 是真值 → not 0 为 false，会把注册整段跳过（客户端就报 unpooled）
if util and util.AddNetworkString and not MTFHD._netNvgToggle then
	MTFHD._netNvgToggle = true
	util.AddNetworkString("mtfhd_nvg_toggle")
end

if SERVER then
	-- 移除夜视仪：先从 NetVar 摘干净再删实体
	--   （否则 zc_equipment 里留下已删实体的索引 → 轮盘 / 装备栏遍历时报错）
	local function RemoveNVG(ent)
		if not IsValid(ent) then return end

		local nvg = FindNVGEnt(ent) or ent.mtfhd_nvg
		if not IsValid(nvg) then return end

		local list = ent:GetNetVar("zc_equipment", {})
		table.RemoveByValue(list, nvg:EntIndex())
		ent:SetNetVar("zc_equipment", list)

		local bySlot = ent:GetNetVar("zc_equipment_slot", {})
		bySlot[EYES_SLOT] = nil
		ent:SetNetVar("zc_equipment_slot", bySlot)

		if ent.mtfhd_nvg == nvg then ent.mtfhd_nvg = nil end
		nvg:Remove()
	end

	local function EnsureGear(ply)
		if not IsValid(ply) or not ply:IsPlayer() then return end

		-- 皮肤校验：模型不是本包 Nu-7 → 不穿夜视仪（重试链会等模型恢复后再补）
		if MTFHD.IsActive and not MTFHD.IsActive(ply) then return end

		ply.armors = ply.armors or {}
		ply.armors_health = ply.armors_health or {}
		ply.mtfhd_gearOwner = true -- 爆头归属标记（不随 CLASS.Off 清）

		-- 夜视仪：EYES 槽已被别的装备占用时【不抢】
		--   （例如指挥官戴 Balistic Mask，它同时占 HEAD / FACE / EYES）
		if not IsValid(FindNVGEnt(ply)) and not ply.mtfhd_headBlown then
			local occ = ply.GetEquipmentBySlot and ply:GetEquipmentBySlot(EYES_SLOT)
			if IsValid(occ) then return end

			local nvg = ents.Create(NVG_ENT)
			if IsValid(nvg) then
				nvg:SetPos(ply:GetPos()) -- 先给坐标，避免 Spawn 时引擎报 Crazy origin
				nvg:Spawn()
				nvg:Wear(ply) -- 正常穿戴：写 zc_equipment 数组与槽位映射

				-- ★ 新版 Z-City 的 ENT:Wear 会【重建实体】（Respawned 机制）：
				--   新建一个实例穿上、原实例 SafeRemoveEntity。所以必须按槽位重新取一次，
				--   不能继续拿局部变量 nvg 判断"是否穿上"。
				local worn = FindNVGEnt(ply)
				if IsValid(worn) then
					ply.mtfhd_nvg = worn
				else
					nvg:Remove() -- 没穿上（槽冲突 / 本体未就绪）→ 清掉，等 0.5s 重试
				end
			end
		end
	end
	MTFHD.EnsureGear = EnsureGear

	-- 爆头：夜视仪随脑袋一起没（死亡时已随 ItemsTransfered 转移到尸体上，这里直接删）
	local function OwnerOf(ent)
		if not IsValid(ent) then return end
		if ent:IsPlayer() then return ent end

		local owner = hg.RagdollOwner and hg.RagdollOwner(ent)
		if IsValid(owner) then return owner end

		for _, p in ipairs(player.GetAll()) do
			if p:GetNWEntity("RagdollDeath") == ent then return p end
		end
	end

	local function WrapExplodeHead()
		if hg.MTFHD_ExplodeWrapped or not hg.ExplodeHead then return end
		hg.MTFHD_ExplodeWrapped = true

		local orig = hg.ExplodeHead
		function hg.ExplodeHead(ent, ...)
			local res = orig(ent, ...)
			local ply = OwnerOf(ent)

			-- 本体在 timer.Simple(0) 里才设置 headexploded，延后一帧等转移完成
			timer.Simple(0, function()
				if not IsValid(ply) or not ply.mtfhd_gearOwner then return end
				ply.mtfhd_headBlown = true
				RemoveNVG(ply)
			end)

			return res
		end
	end
	timer.Simple(0, WrapExplodeHead)

	--=================================================================
	-- 不锁（按需求）：不拦截 Use / Unwear
	--   我们的东西只做"给 NU7 发一件新版夜视仪 + 轮盘开关项"，
	--   脱戴、丢弃、被拿走、以及别的职业/别的 mod 的夜视仪，全部走本体原逻辑。
	--=================================================================

	-- 夜视仪开关：网络串 → 实体自带 ENT:Enable
	--   ★ 本体 ENT:Enable 是 0.4s + 0.2s 两段计时后才 SetEnabled(not GetEnabled)，
	--     0.6 秒内连点两次会"切了又切回去" → 看起来像点了没反应。这里加防抖。
	local lastToggle = {}
	net.Receive("mtfhd_nvg_toggle", function(len, ply)
		if not IsValid(ply) then return end
		if (lastToggle[ply] or 0) > CurTime() then return end
		lastToggle[ply] = CurTime() + 1.2

		local nvg = FindNVGEnt(ply)
		if IsValid(nvg) and nvg.Enable then nvg:Enable(ply) end
	end)

	-- 换职业时卸下；死亡时【不删】随尸体；爆头由 WrapExplodeHead 删除；断线 force=true 清理
	local function RemoveGear(ply, force)
		if not IsValid(ply) then return end

		if force or ply:Alive() then
			RemoveNVG(ply)
			ply.mtfhd_gearOwner = nil
		end
	end
	MTFHD.RemoveGear = RemoveGear

	local pending = {}
	local function TryGear(ply)
		if not IsValid(ply) or not ply:Alive() then return end
		if not MTFHD.SoldierCfg(ply) then return end

		EnsureGear(ply)

		-- 已经穿上了就不必再重试
		if IsValid(FindNVGEnt(ply)) then return end

		pending[ply] = (pending[ply] or 0) + 1
		if pending[ply] > 10 then return end
		timer.Simple(1, function() TryGear(ply) end)
	end

	hook.Add("Player Spawn", "MTFHD_GearEquip", function(ply)
		if IsValid(ply) then
			ply.mtfhd_headBlown = nil -- 复活后允许重新发放夜视仪
			pending[ply] = nil        -- 重置重试计数，避免多次重生后累计超限不再补穿
		end
		TryGear(ply)

		-- 出生强制关闭夜视仪：
		-- 夜视仪实体跨死亡保留（死亡不移除，等爆头掉落），所以上个生命把 NVG 打开后，
		-- 重生仍然是开着的；白天/外景图 + 本体 NVG 的投影灯 + DrawBloom 会直接白到看不清。
		local nvg = IsValid(ply) and FindNVGEnt(ply)
		if IsValid(nvg) and nvg.SetEnabled then
			nvg:SetEnabled(false)
		end
	end)

	hook.Add("PlayerDisconnected", "MTFHD_GearCleanup", function(ply)
		pending[ply] = nil
		lastToggle[ply] = nil
		RemoveGear(ply, true)
	end)
end

if CLIENT then
	local function SendNVGToggle()
		-- 防炸：服务端还没注册该网络串时（例如中途热重载），net.Start 会直接报错
		local ok = pcall(net.Start, "mtfhd_nvg_toggle")
		if not ok then
			if not MTFHD._warnedNvgNet then
				MTFHD._warnedNvgNet = true
				print("[MTFHD] mtfhd_nvg_toggle 尚未注册，重连服务器后夜视仪开关即可使用")
			end
			return
		end
		net.SendToServer()
	end

	-- 轮盘项：左键/右键都切换开关（本体 zc_equipment 正常渲染，不需要额外 RenderOnBody）
	hook.Add("radialOptions", "MTFHD_NVGWheel", function()
		local ply = LocalPlayer()
		if not IsValid(ply) or not ply:Alive() then return end
		-- 客户端只按兵种判断（皮肤是否有效由服务端负责；没有夜视仪实体时下面直接返回）
		if not MTFHD.SoldierCfg(ply) then return end

		local org = ply.organism or {}
		if org.otrub or org.canmove == false then return end

		local nvg = FindNVGEnt(ply)
		if not IsValid(nvg) then return end

		hg = hg or {}
		hg.radialOptions = hg.radialOptions or {}
		local on = nvg.GetEnabled and nvg:GetEnabled() or false
		hg.radialOptions[#hg.radialOptions + 1] = {
			-- 左键、右键都算"点"：本体轮盘里右键通常留给子菜单，
			-- 但这个项没有子菜单，只认左键会让右键玩家以为"点了没反应"
			[1] = function(mouseClick)
				if mouseClick == 1 or mouseClick == 2 then SendNVGToggle() end
			end,
			[2] = "Night Vision: " .. (on and "ON" or "OFF"),
		}
	end)
end

return MTFHD

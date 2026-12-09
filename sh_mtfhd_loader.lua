-- SPDX-License-Identifier: AGPL-3.0-only
-- 本文件是 MTF Nu-7 Hammer Down 的一部分；许可证见仓库根目录 LICENSE。

--[[=====================================================================
	MTF HD · 挂载入口 —— Z-City 扩展（非独立插件）
	----------------------------------------------------------------------
	前置：zcity本体 (3657285193)、zcity content (3657294321)
	模型 / 武器 / 装备不在此处处理，全部见 lua/mtfhd/sh_mtfhd.lua 的接口区。
	----------------------------------------------------------------------
	客户端时序：autorun 在连服前就执行，模块文件要等 AddCSLuaFile 到达，
	故先轮询等文件到齐，再一次性 include（避免静默失败/重复注册）。
=====================================================================]]

MTFHD = MTFHD or {}

local REQUIRED_ADDONS = {
	-- marker = 该插件内部一定会有的文件：文件夹安装的新版 Z-City 不在
	-- engine.GetAddons() 里（工坊编号也可能变），用文件做兜底判断
	["zcity本体"]     = { wsid = "3657285193", marker = "lua/homigrad/playerclass/sh_tier_0.lua" },
	["zcity content"] = { wsid = "3657294321", marker = "materials/overlays/ba_gasmask.vmt" },
}

-- 加载顺序（不要乱）：
--   1) 所有兵种文件 mtfhd/soldiers/*.lua（每个兵种一个文件，自动收集）
--   2) 护甲机制 → 职业机制 → 夜视仪 → 语音
-- ★ 兵种文件必须在机制文件之前：机制文件加载时就要读 MTFHD.SOLDIERS / ARMOR_DEFS
local function GetLoadFiles()
	local list = {}

	local soldiers = file.Find("mtfhd/soldiers/*.lua", "LUA")
	if soldiers then table.sort(soldiers) end
	for _, name in ipairs(soldiers or {}) do
		list[#list + 1] = "mtfhd/soldiers/" .. name
	end

	list[#list + 1] = "mtfhd/sh_mtfhd_armor.lua" -- 护甲机制（注册 hg.armor）
	list[#list + 1] = "mtfhd/sh_mtfhd.lua"       -- 职业机制（注册职业 + 体质 + 装备）
	list[#list + 1] = "mtfhd/sh_mtfhd_gear.lua"  -- 夜视仪
	list[#list + 1] = "mtfhd/sh_mtfhd_voice.lua" -- 语音
	return list
end

-- 检测 Workshop 编号是否已挂载（双端通用）
local function IsWorkshopMounted(wsid)
	wsid = tostring(wsid)

	if engine and engine.GetAddons then
		for _, a in ipairs(engine.GetAddons()) do
			if tostring(a.wsid) == wsid then
				return a.mounted ~= false
			end
		end
	end

	if steamworks and steamworks.GetInstalledAddons then
		for _, a in ipairs(steamworks.GetInstalledAddons()) do
			if tostring(a.wsid) == wsid and a.mounted then return true end
		end
	end

	return false
end

-- 前置是否可用：工坊已挂载，或文件真的在了（文件夹安装 / 新版改了工坊编号）
local function IsAddonPresent(req)
	if IsWorkshopMounted(req.wsid) then return true end
	return req.marker ~= nil and file.Exists(req.marker, "GAME")
end

local function GetMissingRequirements()
	local missing = {}
	for name, req in pairs(REQUIRED_ADDONS) do
		if not IsAddonPresent(req) then
			missing[#missing + 1] = name .. " (wsid:" .. req.wsid .. ")"
		end
	end
	return missing
end

-- 模块文件是否都已就位 + Z-City 职业 API 是否可用
local function AllReady()
	-- ★ 兵种文件是动态收集的：客户端文件还没到齐时 file.Find 会返回空，
	--   这时必须先等，否则会在"没有兵种配置"的情况下把机制文件加载掉
	local soldiers = file.Find("mtfhd/soldiers/*.lua", "LUA")
	if not soldiers or #soldiers == 0 then
		return false, "mtfhd/soldiers/*.lua"
	end

	for _, path in ipairs(GetLoadFiles()) do
		if not file.Exists("lua/" .. path, "GAME") then
			return false, path
		end
	end
	if not (player and player.RegClass) then
		return false, "等待 Z-City 职业 API"
	end
	return true
end

local loaded = false

local function DoLoad()
	if loaded then return true end

	local ok, missing = AllReady()
	if not ok then return false, missing end

	loaded = true
	local loadFiles = GetLoadFiles()
	for _, path in ipairs(loadFiles) do
		if SERVER then AddCSLuaFile(path) end
		-- 每个模块独立 pcall：单个模块报错不中断整包
		local ok2, err = pcall(include, path)
		if not ok2 then
			ErrorNoHalt("[MTFHD] 模块加载失败: " .. path .. " -> " .. tostring(err) .. "\n")
		end
	end

	print("[MTFHD] 已加载: " .. table.concat(loadFiles, ", "))
	return true
end

local function LoadMTFHD()
	if loaded then return end

	local missing = GetMissingRequirements()
	if #missing > 0 then
		print("[MTFHD] 未加载：缺少前置 Z-City 插件 -> " .. table.concat(missing, ", "))
		return
	end

	local ok, missingFile = DoLoad()
	if not ok then
		print("[MTFHD] 等待模块文件到达: " .. tostring(missingFile))
	end
end

if SERVER then
	if player and player.RegClass then
		LoadMTFHD()
	else
		hook.Add("HomigradRun", "MTFHD_Load", function()
			hook.Remove("HomigradRun", "MTFHD_Load")
			LoadMTFHD()
		end)

		hook.Add("InitPostEntity", "MTFHD_Fallback", function()
			hook.Remove("InitPostEntity", "MTFHD_Fallback")
			if player and player.RegClass then LoadMTFHD() end
		end)
	end
else
	-- 客户端：等文件到齐 + 职业 API 可用，每 2 秒查一次，最多 120 秒
	local tries = 0
	timer.Create("MTFHD_ClientLoad", 2, 60, function()
		tries = tries + 1
		local ok, missingFile = DoLoad()
		if ok or tries >= 60 then
			timer.Remove("MTFHD_ClientLoad")
			if not ok then
				print("[MTFHD] 模块文件始终未到达，客户端功能未加载: " .. tostring(missingFile))
			end
		end
	end)
end

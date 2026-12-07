-- SPDX-License-Identifier: AGPL-3.0-only
-- 本文件是 MTF Nu-7 Hammer Down 的一部分；许可证见仓库根目录 LICENSE。

--[[=====================================================================
	MTF HD · 语音：劫持本体 "Do Phrase" 轮盘项
	----------------------------------------------------------------------
	左键随机播一条，右键展开具名列表；点新的会先停旧的。
	两条路径都判 PlayerClassName 属于本包注册的兵种（MTFNU7Soldier / MTFNU7MachineGunner 等）：
	  1) 客户端只替换【本机】的轮盘项
	  2) 服务端 HG_CanDoPhrase 拦截 ZC 原版自动短语 / 独白（自定义轮盘走 mtfhd_voice）
	→ 其他玩家的语音完全不受影响。

	★ 音频格式（GMod 硬限制）：
	  只认 WAV / MP3（44100 / 22050 / 11025 Hz）/ OGG。
	  MP3 采样率不对会被引擎直接拒绝且【没有 Lua 报错】，表现为点了没声音。
	====================================================================]]

MTFHD = MTFHD or {}

local COMM_START = "nu7vo/start_output.wav" -- 开麦开始
local COMM_END   = "nu7vo/end_output.wav"   -- 闭麦 / 打字结束

-- 注册网络串：util.AddNetworkString 是【服务端专属】，
-- 客户端调用会中断整个 include（E11 踩过这个坑）。函数存在才调。
-- ★ 只在服务端注册一次（原因同 gear：NetworkStringToID 未注册时返回 0，0 是真值）
if util and util.AddNetworkString and not MTFHD._netVoice then
	MTFHD._netVoice = true
	util.AddNetworkString("mtfhd_voice")
end

if not MTFHD.SOLDIERS then return MTFHD end

-- 具名语音表：轮盘显示名 = 原始文件名；snd = sound/ 下相对路径（不含 sound/ 前缀）
MTFHD.VOICES = {
	{ name = "FIGHT1",    snd = "nu7vo/fight1.wav" },
	{ name = "FIND1",     snd = "nu7vo/find1.wav" },
	{ name = "FIND2",     snd = "nu7vo/find2.wav" },
	{ name = "GO1",       snd = "nu7vo/go1.wav" },
	{ name = "GO2",       snd = "nu7vo/go2.wav" },
	{ name = "JOKE1",     snd = "nu7vo/joke1.wav" },
	{ name = "SEE YOU 1", snd = "nu7vo/seeyou1.wav" },
	{ name = "SEEYOU 3",  snd = "nu7vo/seeyou3.wav" },
	{ name = "SEEYOU 4",  snd = "nu7vo/seeyou4.wav" },
	{ name = "SEEYOU5",   snd = "nu7vo/seeyou5.wav" },
}

-- 白名单：服务端只接受表内路径，防客户端注入任意音效
MTFHD.VALID_VOICES = {}
for _, v in ipairs(MTFHD.VOICES) do
	MTFHD.VALID_VOICES[v.snd] = true
end

if SERVER then
	-- 把音频登记为下载资源（本地文件夹 addon 的服务器靠这个发给客户端；
	-- Workshop 安装时随 addon 自动分发，这里是双保险）
	for _, v in ipairs(MTFHD.VOICES) do
		resource.AddFile("sound/" .. v.snd)
	end
	for _, snd in ipairs({ COMM_START, COMM_END }) do
		resource.AddFile("sound/" .. snd)
	end

	-- 点新的先停旧的：只记本模块自己播的那条，不碰本体的 lastPhr 冷却机制
	local function PlayVoice(ply, snd)
		if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
		if not MTFHD.SoldierCfg(ply) then return end
		if not MTFHD.VALID_VOICES[snd] then return end

		local prev = ply.mtfhd_currentVoice
		if prev and prev ~= "" then
			ply:StopSound(prev) -- 上一条已播完时也是无害空操作
		end

		ply:EmitSound(snd, 85, 100, 1, CHAN_AUTO)
		ply.mtfhd_currentVoice = snd

		-- lastPhr 让本体死亡/倒地时能顺带停掉；phrCld 只短暂压制本体自动短语
		ply.lastPhr = snd
		ply.phrCld = CurTime() + 0.8
	end

	net.Receive("mtfhd_voice", function(len, ply)
		PlayVoice(ply, net.ReadString())
	end)

	-- 打字发出：联合军式通信结束音（命令以 / 或 ! 开头不触发）
	hook.Add("HG_PlayerSay", "MTFHD_ChatComms", function(ply, txtTbl, text)
		if not IsValid(ply) or not MTFHD.SoldierCfg(ply) then return end
		if not ply:Alive() or (ply.organism and ply.organism.otrub) then return end
		if isstring(text) and (string.sub(text, 1, 1) == "/" or string.sub(text, 1, 1) == "!") then return end

		ply:EmitSound(COMM_END, 75, 100, 1, CHAN_AUTO)
	end)

	-- 禁用 ZC 原版自动短语 / 独白：本兵种只保留自定义语音轮盘（mtfhd_voice）。
	--   以后要做自己的独白，就在这个钩子里接自己的逻辑；极度疼痛的惨叫仍放行本体。
	hook.Remove("HG_CanDoPhrase", "MTFHD_PhraseHijack")
	hook.Add("HG_CanDoPhrase", "MTFHD_BlockPhrase", function(ply)
		if not IsValid(ply) or not MTFHD.SoldierCfg(ply) then return end
		if not ply:Alive() or (ply.organism and ply.organism.otrub) then return true end

		-- 极度疼痛（pain > 60）：放行本体的 Yell / Moan in pain（属于惨叫，不是独白）
		if ply.organism and (ply.organism.pain or 0) > 60 then return end

		return true -- 其余 ZC 原版随机短语 / 自动独白全部拒绝
	end)
end

if CLIENT then
	-- 开麦 / 闭麦：联合军式通信音（客户端事件，照 sh_combine.lua 的写法）
	local function IsMTFHDVoice(ply)
		return IsValid(ply) and ply:Alive() and MTFHD.SoldierCfg(ply)
	end

	hook.Add("PlayerStartVoice", "MTFHD_CommStart", function(ply)
		if IsMTFHDVoice(ply) then
			ply:EmitSound(COMM_START, 75, 100, 1, CHAN_AUTO)
		end
	end)
	hook.Add("PlayerEndVoice", "MTFHD_CommEnd", function(ply)
		if IsMTFHDVoice(ply) then
			ply:EmitSound(COMM_END, 75, 100, 1, CHAN_AUTO)
		end
	end)

	local function SendVoice(snd)
		-- 防炸：服务端还没注册该网络串时（例如中途热重载），net.Start 会直接报错
		local ok = pcall(net.Start, "mtfhd_voice")
		if not ok then
			if not MTFHD._warnedVoiceNet then
				MTFHD._warnedVoiceNet = true
				print("[MTFHD] mtfhd_voice 尚未注册，重连服务器后语音即可使用")
			end
			return
		end
		net.WriteString(snd)
		net.SendToServer()
	end

	-- 只【替换】本体 "Do Phrase" 项，不额外加新项（避免出现两个语音菜单）
	-- hook 名 zz_ 前缀尽量排在本体 "4" 之后；没匹配到就靠服务端兜底
	hook.Add("radialOptions", "zz_MTFHD_VoiceWheel", function()
		local ply = LocalPlayer()
		if not IsValid(ply) or not ply:Alive() then return end
		if not MTFHD.SoldierCfg(ply) then return end

		local org = ply.organism or {}
		if org.otrub or org.canmove == false then return end

		-- ★ 极度疼痛时保留本体原版轮盘项（它会显示 "Yell in pain" / "Moan in pain"
		--   并按 pain 播原版疼痛喊叫），这里不替换
		if (org.pain or 0) > 60 then return end

		local opts = hg and hg.radialOptions
		if not opts then return end

		for _, o in ipairs(opts) do
			if isstring(o[2]) and string.find(o[2], "Do Phrase", 1, true) then
				o[2] = "MTF Voice\nRMB - List"
				o[1] = function(mouseClick)
					if mouseClick == 1 then
						local v = MTFHD.VOICES[math.random(#MTFHD.VOICES)]
						SendVoice(v.snd)
					else
						local sub = {}
						for _, v in ipairs(MTFHD.VOICES) do
							sub[#sub + 1] = {
								[1] = function() SendVoice(v.snd) end,
								[2] = v.name,
							}
						end
						hg.CreateRadialMenu(sub)
					end
				end
				break
			end
		end
	end)
end

return MTFHD

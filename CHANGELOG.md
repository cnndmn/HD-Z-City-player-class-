# Changelog

## 2026-12-17

- Soldier face whitelist fixed: added classic Welding Mask mask3 (the item in the report) and removed ent_new_armor_mask2; mask3 gives face protection 11 (headRating), gas mask mask2 keeps 5.9, neither = 0 with no blunt / impact reduction
- Mask visuals retargeted to classic mask3: hide its worn model via a client RenderArmors wrapper, face_shield -> 0 while worn, facewear -> 1 when the gas mask is removed
- Respawn fix: PlayerDeath records the class and Player Spawn restores it when the core resets the class to none; spawn also re-applies the Nu-7 appearance (GM:PlayerSpawn re-randomizes the model) and checks only living players for skin mismatch — fixes armor disappearing after death

## 2026-12-15 (h)

- Penetrated shots no longer get the blunt damage reduction (Soldier 0.70 / Commander 0.69 / Machine Gunner 0.60); only the impact-force scaling applies on penetration. Blocked shots still get blunt + impact. Pre-hook predicts penetration with the same formula, MTFHDProtect undoes / ensures blunt on a mismatch

## 2026-12-15 (g)

- Commander blunt / impact unified at 0.69 (Soldier stays 0.70 / 0.70; Machine Gunner stays 0.60 / 0.60)

## 2026-12-15 (f)

- Removed the blocked / penetrated damage multipliers (0.60 / 0.80) from the armor system: blunt absorption and impact-force scaling now apply on both blocked and penetrated hits (impact scaled once per shot); no extra damage multiplier is applied after penetration
- Welding Mask plate sync now uses the class impact value for both ProtectionDamageMul and PenetratedDamageMul (no separate 0.6 / 0.8)

## 2026-12-15 (e)

- Restored the mask visual logic: Soldier facewear / face_shield bodygroup toggles (gas mask removed -> facewear 1; Welding Mask worn -> face_shield 0), hidden Welding Mask body render via network flag + client RenderOnBody wrapper, Unwear and Entity:SyncArmor hooks

## 2026-12-15 (d)

- Soldier face protection redefined: gas mask = 5.9 (blunt / impact per head values); Welding Mask (ent_new_armor_mask2) = 11 (per-instance plate synced 11 / 0.6 / 0.8); no mask = 0 and no blunt / impact reduction; the gas-mask face layer steps aside while the Welding Mask is worn
- Removed the mask bodygroup / appearance-hiding visual logic (soldier facewear / face_shield toggles, RenderOnBody wrapper) as requested

## 2026-12-15 (c)

- Removed the .357-only restriction for the Soldier face plate (misread earlier): the Soldier face plate now uses protection 11 and the normal blunt / impact flow for every ammo type, same as the Machine Gunner face plate (9.6); both still require the gas mask to be worn

## 2026-12-15 (b)

- Machine Gunner face plate protection value 13.6 -> 9.6 (other gunner head plates stay 13.6)

## 2026-12-15

- Machine Gunner face plate added: uses the gunner head armor blunt / impact values for all ammo types (while the gas mask is worn); Soldier face plate keeps the .357-only rule (def.face357); Commander unchanged (core armor data)

- Distributed head armor: head plates are now top / back / both ears (layout follows the core SWAT Balistic Helmet); Soldier gets a face plate that only blocks .357 Magnum and only while the gas mask is worn
- Mask linkage: Soldier taking off the gas mask switches model bodygroup facewear to 1; wearing the Steel Welding Mask hides its appearance (per-instance net flag + client RenderOnBody wrapper), switches face_shield to 0, and syncs its protection / damage / impact multipliers to the Soldier head armor values (per-instance plate copy, other players unaffected)
- Fixed scripted entity wrapping: scripted_ents.Get returns a copy, now uses GetStored(name).t so the equipment Wear / RenderOnBody overrides actually apply

## 2026-12-14 (c)

- Physique final: Soldier speed 1.08 / stamina 1.05; MachineGunner speed 1.04 / stamina 1.04; Commander speed 1.09 / stamina 1.06

## 2026-12-14 (b)

- Physique: Soldier speed 1.08 / stamina 1.1; MachineGunner speed 1.04 / stamina 1.08; Commander speed 1.09 / stamina 1.11

## 2026-12-14

- 全部代码注释改为英文（便于外部开发者阅读），代码逻辑与数值未改动
- 护甲数值微调：Soldier 头部 11 / 躯干 13.9；Commander 无头甲 / 躯干 13.9；MachineGunner 头部 13.6 / 躯干 14.4、移速 1.06、耐力回复 1.12

## 2026-12-09

- 适配 Z-City 2026-12 更新：护甲判定回调改为自注册（本体 classic 护甲已不再注册 `input_list`）
- 新增 `protectedMul` / `penetratedMul`：被挡住 / 被击穿时各压一次伤害（对齐本体新护甲默认 0.60 / 0.80），同一发伤害只压一次
- 护甲数值调整：Soldier 头部 11 / 躯干 13.9；Commander 无头甲 / 躯干 13.9；MachineGunner 头部 13.6 / 躯干 14.4
- 体质调整：Soldier 移速 1.08 / 耐力 1.05；Commander 移速 1.1 / 耐力 1.08；MachineGunner 移速 1.06 / 耐力 1.12
- 新增皮肤校验：当前模型不是本包引用的 Nu-7 模型时，整套机制不运行（清体质 / 卸护甲 / 卸夜视仪），换回模型自动恢复；服务端与玩家控制台均有英文提示
- 皮肤校验做了性能节流：移动钩子每 0.25 秒才做一次 GetModel 比较，平时只读布尔值；受击 / 护甲等低频路径仍实时判定
- 指挥官 face 槽白名单：在防毒面具（mask2）之外额外允许 Balistic Mask（新版 ent_new_armor_mask1 / 经典 mask1），其余面槽装备一律拒绝
- 修复夜视仪出生竞态：重试链改为按兵种启动（不再因模型未就绪直接中断），穿上后停止重试；EYES 槽被别的装备占用时不再抢卸（例如指挥官的 Balistic Mask）
- face 槽限制扩展到新装备系统（包 `ent_zcity_equipment_base.Wear`）：本包兵种拒绝任何占用 FACE 槽的新装备
- 移除 ISM（RemorseISM）抑郁 / 恐慌免疫包装，减少每 tick 开销
- 移除 `hg.velocityDamage` 包装（撞压伤不再吃 `PAINMUL`），不再包装无钩子可用的全局函数
- 轮询频率下调：face 兜底 2s → 5s、夜视仪补穿 0.5s×20 → 1s×10、钩锁补丁 1s×10 → 2s×8、客户端加载轮询 1s×60 → 2s×60
- 体质补挂改挂本体 `Org Clear` 钩子（不再依赖 Player Spawn 猜时序），并改为快照还原而非硬写默认值

## 2026-12-07

- 禁用 ZC 原生文字独白 / 状态碎碎念（`HG_CanThoughts` 对落锤兵种返回 `false`，同本体 Combine / Gordon），其他职业不受影响
- 未击穿护甲时改为先转 `DMG_CLUB` 再做后续削减，并保留 `restricted` 伤口拦截，避免假伤口
- 尸体护甲盒按布娃娃自身 `armors` 启用，修复死亡后 `ply.armors` 被清空导致未击穿仍生成伤口的问题
- 钝伤吸收改为按甲板骨骼位置 + 半尺寸判定：未防护部位（腿 / 手 / 前臂 / 长官头部）不再吃减伤
- 各兵种新增 `impact`（未击穿冲击力保留倍率）：Soldier 0.70、MachineGunner 0.60、Commander 0.70
- 未击穿冲击力从固定 0.4 改为按兵种 `impact` 削减
- 机枪手移速 1.05 → 1.01
- 长官躯干护甲 16 → 19，钝伤/冲击数值与士兵统一（0.70 / 0.70）
- 移除 1na 催泪瓦斯兼容：防毒统一走 `mask2` 原生逻辑
- 禁用 ZC 原版自动短语 / 独白（`HG_CanDoPhrase` 对兵种直接拒绝），保留自定义 MTF 语音轮盘
- 士兵副武器从 waz 的 FN Five-seveN 改为 ZCity 本体 Glock 26（`weapon_glock26`，与机枪手一致）
- 新增语音通信音效：开麦开始、闭麦结束、打字发送；音频转为 44100Hz mono WAV
- 新增落锤痛苦语音：替换 `Yell / Moan in pain` 与 ZC 被动痛哼，不加入轮盘语音库
- `pain > 60` 时落锤痛苦声通过 `Org Think` 自动触发，带 12–20 秒冷却；手动轮盘与自动喊痛共用防叠音入口
- 夜视仪爆头改为移除，不再掉落
- 护甲命中特效改用 `ArmorEffectEx(..., 77)`，移除自写 `Impact`（修复 `impact_plastic` 刷屏）
- 修正 RemorseISM 上游链接：`3759394449` → `3811532552`，补 GitHub 源码地址

## 2026-12-03

- 新增 face 槽限制：本包兵种只能佩戴防毒面具（`mask2`），其它面槽装备穿戴时拒绝并兜底摘除
- 护甲命中特效改为按玩家节流（0.06s）+ 未击穿补 `Impact` 弹孔
- 钝伤吸收改为「实际穿着护甲时」才生效
- 新增可选护甲字段 `blockedKeep`（未击穿后保留的伤害比例）

## 2026-11-30

- 兵种表拆分：每个兵种一个独立文件 `lua/mtfhd/soldiers/*.lua`
- 新增兵种 `MTFNU7MachineGunner`（Nu-7 Exo + M249 / Glock 26，躯干 22 / 头 16，移速 1.05，跳跃 1.11）
- 新增兵种 `MTFNU7Commander`（Nu-7 Officer + Desert Eagle，头部无甲 / 躯干 16）
- 原职业注册名 / 显示名 / 聊天前缀统一加 `Soldier` 后缀
- 移除共享配置文件，机制与数值彻底分离

## 2026-11-17

- 首次加入基于 RemorseISM 的抑郁 / 恐慌免疫包装
- 护甲改为每兵种独立护甲件与甲板布局

## 更早

- 职业原型、Voice 轮盘、夜视仪、体质系统等逐步成型

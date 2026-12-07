# NOTICE

本项目以 **GNU Affero General Public License v3.0** 发布，完整文本见 [LICENSE](LICENSE)。

---

## 1. 基于 RemorseISM（AGPL-3.0）的修改

上游项目：REMORSE-ISM (Z-City Fork)

- Steam 创意工坊：<https://steamcommunity.com/sharedfiles/filedetails/?id=3811532552>
- GitHub 源码：<https://github.com/kazoo43/remorseism>
- 上游许可证：AGPL-3.0

### 修改位置

| 文件 | 位置 | 内容 |
|---|---|---|
| `lua/mtfhd/sh_mtfhd.lua` | 「抑郁免疫」段 | 在运行时包装 `hg.organism.module.depression[2]`：本仓库注册的兵种清零抑郁并终止自残；其他玩家原样调用上游原函数 |
| `lua/mtfhd/sh_mtfhd.lua` | 「恐慌发作免疫」段 | 在运行时包装 `hg.organism.AddPanicAttack`：本仓库注册的兵种直接返回当前累积值、不累加；其他玩家原样调用上游原函数 |

### 修改方式与日期

- 方式：**未修改上游任何文件**，仅在本项目 Lua 中于运行时包装上述两个函数
- 日期：2026-11-17

---

## 2. 未随仓库分发的第三方内容

以下内容仅被**引用**（路径 / 编号 / 运行时 API），本仓库不包含其任何文件：

| 内容 | 用途 |
|---|---|
| Z-City 本体 `3657285193` | 职业 / organism / 护甲 / 装备系统 |
| Z-City Content `3657294321` | 护甲模型贴图、夜视仪素材、军靴脚步音 |
| Nu-7 模型包 `3671539653` | 玩家模型（Autorifleman / Exo / Officer）、手模、bodygroup |
| RemorseISM `3811532552` | 抑郁 / 恐慌模块（未安装则不启用） |
| waz 武器包 | FN Five-seveN（`weapon_fivsevn`） |

模型、材质、音效均不随仓库分发，版权归各自作者所有。

---

## 3. 变更记录

见 [CHANGELOG.md](CHANGELOG.md)。

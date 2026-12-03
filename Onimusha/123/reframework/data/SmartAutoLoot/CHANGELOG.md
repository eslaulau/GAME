## Current version: 1.3.4 (restored)
- Restored the Lua source to the exact 1.3.4 revision. Later experimental item-name lookup changes are no longer in the active source.

## 1.3.8
- Remove guessed ItemData name-field assumptions as the sole lookup path.
- Add one-time runtime inspection of the actual ItemData type, name-related fields, and name-related methods to the REFramework log.
- Show an explicit name-lookup failure label instead of displaying nil or a category as though it were an item name.

## 1.3.7
- Restore the original Smart Auto Loot `get_size/get_element` item-list access as the primary path.
- Resolve localized names through the game's `app.GA` item master data before SaveDataHelper fallbacks.
- Keep world labels limited to item name and distance; never use target category as the item-name fallback.

## 1.3.6
- Fixed localized item-name conversion for managed string return values.
- Removed the over-aggressive rule that rejected every item name containing digits.
- Continue filtering recognizable internal IDs; world labels remain item name plus distance only.

# 更新记录

## 1.3.5
- 游戏内标记去掉“采集物 / 地面物品”等类别前缀，只保留物品名称和距离。
- 名称无法解析时使用“未知物品”占位，不再把类别名称当作物品名称显示。

## 1.3.4
- 强化物品名称清洗：剥离名称前后的数字编号包装；仍含数字 ID 的结果不再作为名称显示。
- 名称无法可靠解析时只显示中文目标类别，绝不回退显示物品 ID。

## 1.3.3
- 修复物品名称解析：兼容游戏托管数组的 _Array / _Count 结构，并保留旧列表接口兼容。
- 过滤纯数字、十六进制和常见内部 ID 格式，避免把内部编号当作物品名称显示。
- 放宽鬼灯专用状态判断，避免因通用物品/图标检查接口返回 nil 而漏检。
- 保持只读，不触发拾取、开箱或交互。


## 1.3.2
- 游戏内标记仅显示物品名称和距离，不显示编号。
- REFramework 菜单目标列表移除序号。
- 按目标类型着色：绿色为采集物 / 地面物品，蓝色为鬼灯，橙色为普通宝箱。
- 保持只读，不触发拾取或交互。

## 1.3.1
- 修复只在 REFramework 菜单显示目标、游戏画面没有物品标记的问题。
- 扫描结果保留物品世界坐标，并通过 draw.world_text 在游戏场景中绘制名称和距离。

## 1.3.0
- 将自动拾取改为只读附近物品雷达。
- 删除自动拾取、开启宝箱和成功交互调用。
- 保留原版搜索列表、目标识别、可交互状态判断及主要筛选逻辑。
- 增加游戏物品名称解析、距离排序和中文设置界面。
- 沿用 smart_auto_loot.json，兼容原版配置字段。

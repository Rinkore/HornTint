# Horn Tint 0.3.0

《怪物猎人：荒野》PC 版狩猎笛旋律计时辅助。操作指南里的旋律名称保留紫色或黄色，已消耗的部分变灰。**彩色宽度表示剩余时间占时间上限的比例。** 默认左侧保留原色，文字背景透明，不增加数字或文字提示。

## 安装与更新

1. 确认游戏已安装兼容的 [REFramework](https://github.com/praydog/REFramework/releases)，按 `Insert` 能打开菜单。模组不附带框架。
2. 退出游戏。首次安装时，把安装包中的整个 `reframework` 文件夹合并到 `MonsterHunterWilds.exe` 所在目录。已装 0.2.x 且字体齐全时，只需替换 `reframework/autorun/HornTint.lua`。不要在 `autorun` 中保留改名的旧版脚本。
3. 进入训练场，打开操作指南，装备狩猎笛并吹奏自我强化。旋律生效后，观察名称的分界线。计时暂停时，分界线也会停止移动。

安装后的文件位置如下。

```text
MonsterHunterWilds.exe
reframework/
├── autorun/HornTint.lua
└── fonts/HornTint/
    ├── SourceHanSansCN-Medium.otf
    └── LICENSE.txt
```

若 REFramework 使用独立的数据目录，请将脚本和字体放到它实际加载的 `reframework` 目录，沿用上面的相对路径。

## 日常使用

按 `Insert`，打开 `Script Generated UI → Horn Tint 0.3.0`。用顶部按钮切换中文与英文。设置保存在 `reframework/data/HornTint.json`。

| 设置 | 效果 |
| --- | --- |
| 启用 | 关闭时停止绘制并恢复原名称 |
| 改用名称下方细线 | 保留游戏原文字，在下方显示剩余比例。缺少字体或无法绘制文字时也会尝试细线 |
| 右侧保留原色 | 把剩余部分固定在右边 |
| 已消耗部分亮度 | 调整灰色文字的亮度 |
| 位置与大小 | 调整左右、上下、缩放和行距。先对齐第一行，再调整最后一行 |
| 恢复默认设置 | 重置显示设置，保留菜单语言 |

默认布局按 1920 × 1080 的双列指南计算，每列五格。更改游戏 HUD 缩放或使用超宽屏后，可能需要手动对齐。脚本只对可见且带有效计时的旋律绘制。打开开始菜单、状态页或技能信息页时暂停绘制，返回后重新读取时间。

**从旧版迁移**　0.3.0 移除了预览、诊断面板、诊断导出、截图专用曲目和实验性原生裁切。原来的细线模式继续生效，实验裁切改用名称分色。旧配置中的废弃字段会在下次保存时清除。旧版 `HornTint_debug.json` 不会再被读取或生成，可自行删除。

**卸载**　退出游戏后，删除 `reframework/autorun/HornTint.lua` 和本模组专属的 `reframework/fonts/HornTint` 文件夹。若要同时清空设置，再删除 `reframework/data/HornTint.json`。保留其他模组和 REFramework 文件。

## 遇到问题时

| 现象 | 先检查 |
| --- | --- |
| 没有 Horn Tint 菜单 | 检查是否多嵌套了一层 `reframework`，确认脚本扩展名是 `.lua`。查看 REFramework 日志中的加载错误 |
| 只有英文或只出现细线 | 检查字体的文件名与路径，确认未勾选细线模式。恢复字体后重启游戏 |
| 旋律生效但没有分色 | 确认操作指南中的名称和音符可见，退出游戏内菜单，再切换到细线模式。若细线也没有，按下文检查可见性和计时 |
| 名称重叠或位置偏移 | 检查是否重复加载旧脚本，恢复默认设置后再调位置。可先用细线模式保留原文字 |
| 打开技能页仍有残留，或返回后不再显示 | 记录打开菜单的路径、使用的输入设备及游戏和框架版本，按下文比较进入菜单前、菜单内、返回后的状态 |

## 开发者调试

使用源码包，在副本中临时加日志。正式 Lua 没有调试开关，也不会导出玩家或界面快照。先备份当前脚本，调试时让 `autorun` 中只有一份生效。每次修改后，在 `ScriptRunner` 中选择 `Reset scripts` 重新加载。此操作会重载同一脚本环境中的其他脚本。涉及字体或框架更新时建议重启游戏。

### 定位菜单遮挡

游戏打开技能信息页时，底层指南的 `isHudVisible()` 和其他行的 `get_ActualVisible()` 有时仍为真。因此需要同时检查前台菜单事件、鼠标光标、货币栏及指南组件是否绘制。

在开发副本的 `local function sample()` **之前**加一行 `local lastGate`。在该函数内找到 `local guide = getGuide(gm)`，把下面这段放在它之后、`if not guideShown(gm,guide)` 之前。日志只在状态改变时写入。

```lua
local currency = call(gm, "get_CurrencyCtrl")
local gate = string.format("guide=%s draw=%s event=%s cursor=%s money=%s point=%s",
    tostring(call(guide, "isHudVisible")), tostring(guideShown(gm, guide)),
    tostring(next(menus)), tostring(call(gm, "isMouseCursorAvailable")),
    tostring(call(currency, "isSingleDisp", MONEY)),
    tostring(call(currency, "isSingleDisp", POINT)))
if gate ~= lastGate then
    log.info("[HornTint] " .. gate)
    lastGate = gate
end
```

在训练场吹奏后打开技能信息，再返回狩猎界面。查看 REFramework 数据目录的 `re2_framework_log.txt`，搜索 `[HornTint]`。正常情况下 `draw` 依次为 `true → false → true`。若关闭菜单后 `event` 仍有值，检查对应 `watchMenu` 的关闭与强制退出回调是否仍成对触发。

### 定位计时与文字

在 `sample` 内找到 `local fraction = ratio(skill,id,left,maximum)`，在其后临时插入下面的片段。先在 `sample` 之前声明 `local lastBucket`。示例只观察自我强化，每跨过一个 10% 区间写一条记录。

```lua
if id == 1 then
    local bucket = fraction and math.floor(fraction * 10) or -1
    if bucket ~= lastBucket then
        log.info(("[HornTint] slot=%d id=%d shown=%s remaining=%s max=%s ratio=%s")
            :format(slot, id, tostring(shown), tostring(call(skill, "getSkillTimer"..MUSIC, id)),
                    tostring(number(at(maximum, id))), tostring(fraction)))
        lastBucket = bucket
    end
end
```

若计时正确但文字没有变化，先检查 `shown`，再检查字体、`paintLabel` 的裁切范围及 `anchors` 的位置。脚本成功绘制后可能临时隐藏原文字，此时原文字的 `get_ActualVisible()` 会变为假。需要结合 `masked[slot]` 及同一行音符的实际可见性判断。调试完删除临时变量和日志再打包。

可在 [Object Explorer](https://refdocs.praydog.com/object_explorer/object_explorer.html) 中查看当前游戏版本的类型、字段与重载。日志、脚本回调和方法监听分别参考 [log](https://refdocs.praydog.com/api/log.html)、[re](https://refdocs.praydog.com/api/re.html) 和 [sdk](https://refdocs.praydog.com/api/sdk.html)。

## 维护与发布

源码包包含正式脚本、完整字体与许可证、`tests/run.lua` 和 `build.ps1`。直接编辑 `reframework/autorun/HornTint.lua`，不需要编译。测试在独立 Lua 环境中模拟 REFramework 接口，无需启动游戏。

| 改动范围 | 维护入口与注意事项 |
| --- | --- |
| 武器和曲目 | `getGuide`、`songId`、`sample`。核对 `app.GUI020014._MusicLinePanel`、`_Text_Music`、`_MusicDataParam`。数组从 0 开始，不要压缩空行。武器曲目仅可补全已显示且名称匹配的行 |
| 计时 | `ratio` 使用 `app.cWp05MusicSkill` 的旋律重载和 `_SkillMaxTimer`。缺少上限时以观察到的最大剩余时间估算，若在生效途中加载，初始比例可能偏高 |
| 菜单 | `watchMenu`、`guideShown`、`lineShown`。核对 `GUI030000`、`GUI030212`、`cGUISkillListPartsBase`、`GUI600101`。进入和退出必须配对，保留原方法调用与返回值 |
| 渲染 | `anchors`、`paintLabel`、`underline`、`syncLabels`。绘制失败、过期、切换武器和重载时，都要恢复脚本隐藏的原文字 |
| 配置 | `defaults`、`ranges`、`settings` 和 `menu`。新增字段同时更新默认值、旧配置兼容、中文与英文文案及测试 |

在源码根目录打开 PowerShell 7。已安装 Lua 5.4 且命令名为 `lua` 时，可单独执行测试，也可直接运行打包脚本。

```powershell
lua .\tests\run.lua
pwsh -NoProfile -File .\build.ps1
```

如果 Lua 不在 PATH 里，用 `-Lua 'D:\Tools\Lua54\lua.exe'` 指定本机解释器。Windows 上也可以使用 Python 3 和 Lupa 提供的 Lua 5.4 运行同一套测试。

```powershell
py -3 -m pip install lupa
pwsh -NoProfile -File .\build.ps1 -UsePython
```

发布前同步修改脚本顶部的 `VERSION` 和 README 标题。打包脚本检查版本与临时日志，执行测试，按文件清单生成 `dist/HornTint-<版本>.zip` 和 `dist/HornTint-<版本>-source.zip`，再回读每个条目并校验 SHA-256。同版本重新打包会覆盖对应的两个 ZIP。

**实机验收**　分别用键鼠和手柄检查以下动作。模拟测试不能验证游戏更新后的实际接口和像素对齐。

- 吹奏、重奏、延长、暂停与过期时，分色跟随实际剩余时间，其他行不移位。
- 隐藏操作指南、换武器、打开开始菜单、状态页和技能信息页时，分色与细线都消失。返回后按最新计时恢复。
- 切换语言与显示方式，禁用并重载脚本，检查配置是否保留、原文字是否恢复。

字体使用 Adobe [思源黑体](https://github.com/adobe-fonts/source-han-sans)。随包的 `reframework/fonts/HornTint/LICENSE.txt` 为该字体的 SIL Open Font License 1.1，分发字体时请一同保留。

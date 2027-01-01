# A5 OSK · macOS 悬浮虚拟键盘

**OSK** 是 **On-Screen Keyboard**（屏幕键盘）的缩写。用 A5 OSK，只需鼠标就能在 Mac 上打字、按组合键和操作终端。支持 macOS 14 及以上版本。

没接实体键盘时，点一下输入框，键盘就能自动弹出。它还能记住上次的位置、避开输入框，并在闲置时变为半透明。

**A5 OSK is a floating on-screen keyboard for macOS 14 and later.** Click to type without leaving your current app. The keyboard can appear when you focus a text field without a physical keyboard connected. The interface is in Simplified Chinese.

[下载 1.17.0 通用 DMG](https://github.com/a5566123s/A5-OSK/releases/download/v1.17.0/A5-OSK-1.17.0-universal.dmg) · [Homebrew](#homebrew) · [更新说明 / Release notes](https://github.com/a5566123s/A5-OSK/releases/tag/v1.17.0)

![A5 OSK with a named Ctrl+C shortcut](docs/images/keyboard.png)

点悬浮球的 `</>` 展开 Vibe Coding 快捷栏。下图中的「中断」是用户给 Ctrl+C 起的名字。麦克风按钮可选，需要另行安装和配置豆包输入法。

![Vibe Coding toolbar with custom shortcut labels](docs/images/vibe.png)

## 1.17.0 亮点 / What's new in 1.17.0

- **首次使用引导**　选择鼠标输入、平板远程、终端与编程或偶尔使用，预览推荐配置，试用五种分体中区模式和常用手势。老用户升级时不会自动打开引导，可在「设置 → 关于与更新 → 重新体验使用引导」进入。
- **登录时自动启动**　在「设置 → 启动与权限」中选择是否登录 Mac 后自动运行 A5 OSK。想让它在后台待命，可以同时关闭「启动时显示屏幕键盘」。点按输入框时是否弹出仍由「自动弹出」控制。

- **First-run guide**　Choose a setup for mouse input, remote tablet use, coding or occasional typing. Try the five split keyboard tools and common gestures before applying changes. Existing users can open the guide from Settings → About & Updates.
- **Launch at login**　In Settings → Startup & Permissions, choose whether A5 OSK runs when you sign in to your Mac. You can start with the keyboard hidden and choose when it appears in Auto Pop-up.

<img src="docs/images/onboarding.png" width="640" alt="首次使用引导中的平板远程推荐配置 / Recommended settings for remote tablet use">

<details>
<summary>1.16.0 亮点 / What's new in 1.16.0</summary>

- **平板与电脑分体**　平板布局方便双拇指输入，电脑布局提供 Tab、方向键和 Mac 修饰键。两种布局都可切换[分体中区工具](#split-keyboard)。
- **UU 远程**　修复通过 UU 远程在分体键盘上连续点不同键却重复输入首个字符的问题。
- **日语候选**　macOS 自带日语输入法的候选词可在键盘顶部点选和翻页。
- **地球键**　轻点切换中英文，长按打开已启用的输入法列表，松手后点选或滑到目标后松手。

- **Tablet and desktop split layouts.** Type with both thumbs on the tablet layout, or use Tab, arrow keys and Mac modifiers on the desktop layout. Both offer [switchable center tools](#split-keyboard).
- **UU Remote.** Fixed an issue in UU Remote where tapping different keys could keep repeating the first character.
- **Japanese candidates.** Select and page through built-in macOS Japanese input candidates at the top of the keyboard.
- **Globe key.** Tap to switch between Chinese and English. Hold to show enabled input methods, then tap a choice or slide to it and release.

![日语候选栏示例与 Vibe Coding 工具 / Sample Japanese candidates with Vibe Coding tools](docs/images/split-japanese.png)

</details>

<details>
<summary>1.15.1 亮点 / What's new in 1.15.1</summary>

- 点悬浮球的 `</>`，再点「＋ → 文本宏」，选择已有的宏或新建一个。以后点快捷栏上的宏名即可输入正文，无需展开主键盘。
- 新的毛玻璃面板支持大按钮点选和翻页。宏和快捷键可混合拖动排序，从快捷栏移除宏后，主键盘中的原宏会保留。
- 修复了 Codex 等编辑器中点按宏后没有插入文字的问题。「剪贴板」会记住上次打开的标签页，重启后也能恢复。

- On the floating launcher, click `</>` → **＋** to open a rounded, frosted-glass panel with large buttons. Add an existing text macro or create one directly from the panel.
- Arrange macros alongside shortcuts. The toolbar shares macros with the main keyboard’s **剪贴板 → 文本宏** tab. Removing a macro from the toolbar keeps the original.
- Text macro insertion in Codex is fixed, and the clipboard panel remembers its last active tab.

<img src="docs/images/vibe-picker.png" alt="Vibe Coding 快捷栏的触控面板 / Touch controls for the Vibe Coding toolbar" width="532">

</details>

**从 1.15.x 或 1.16.x 正式版升级**　打开「设置 → 关于与更新」，检查并安装更新。 On a 1.15.x or 1.16.x release build, open **设置 → 关于与更新** (Settings → About & Updates) to check for and install the update.

<details>
<summary>1.15.0 新增功能 / Features introduced in 1.15.0</summary>

**从 1.14.0 或更早版本升级**　先退出 A5 OSK。DMG 用户请下载新版并替换原应用，Homebrew 用户请运行 `brew update && brew upgrade a5566123s/tap/a5-osk`，再执行 `a5-osk`。从 1.15.0 起，正式版可在「设置 → 关于与更新」检查并安装后续更新。

| 功能 | 怎么用 |
| --- | --- |
| 输入法候选 | 使用豆包拼音或 macOS 自带简体拼音，在键盘顶部点选候选词，左右滑动或点箭头翻页 |
| 空格键触控板 | 按住空格滑动移动光标，先点 Shift 再滑动可选中文字 |
| 长按符号 | 长按数字、标点或字母，滑到符号上松手，或松手后点选 |
| 横向分体 | 双手握持平板时可用拇指输入。两侧空格键都支持滑动 |
| 文本宏与剪贴板历史 | 点顶部「剪贴板」保存和插入常用文本。历史记录默认关闭，开启后最多在内存保留 20 条 |
| 悬浮球开关 | 右键点菜单栏键盘图标，单独隐藏或显示悬浮球 |

![横向分体键盘与拼音候选栏，候选词为示例 / Split keyboard with sample Pinyin candidates](docs/images/split-pinyin.png)

**Upgrading from 1.14.0 or earlier**　Quit A5 OSK, then replace the app from the DMG or run `brew update && brew upgrade a5566123s/tap/a5-osk` and start it with `a5-osk`. Starting with 1.15.0, release builds can check for and install future updates from **设置 → 关于与更新**.

Tap or swipe through candidates from Doubao Pinyin or macOS Simplified Pinyin. Slide on either spacebar to move the cursor, tap Shift first to select text, or hold a key for symbols. Choose a split layout in **设置 → 大小** to bring the letters and spacebars closer to your thumbs. Open **剪贴板** for saved text macros and optional in-memory clipboard history. Right-click the menu bar icon to toggle the launcher independently.

</details>

<a id="split-keyboard"></a>

## 平板与电脑分体 / Tablet and desktop split keyboards

在「设置 → 大小 → 横向分体」选择间距，再选「平板」或「电脑」。平板布局将字母错开半个键，左右拇指都能按 G 和 V。字母键面固定显示大写，点 ⇧ 切换下一次输入的大小写。需要 Tab、方向键或组合键时，可切回「电脑」。录制快捷键时会自动显示电脑布局。

![平板分体字母页 / Tablet letter keys](docs/images/tablet-letters.png)

点「123」输入数字和标点，点「符号」查看更多符号，点「ABC」返回字母。空间充足时，数字上方还会显示一排常用符号。

![平板分体数字页 / Tablet numbers and punctuation](docs/images/tablet-numbers.png)

Under **设置 → 大小 → 横向分体**, choose a gap and select **平板** (tablet) or **电脑** (desktop). Both thumbs can reach G and V. Tap **123** for numbers, **符号** for more symbols, or **ABC** to return to letters. The desktop layout includes Tab, arrow keys and Mac modifiers.

在中区顶部或「设置 → 大小 → 分体中间区域」切换五种模式。中区较窄时，点顶部的当前模式展开选单。键盘会记住上次选用的模式。

| 中区模式 | 操作 |
| --- | --- |
| 触控板 / Trackpad | 在板面拖动蓝圈，抬手将鼠标指针定位到圈内。定位后轻点板面单击，长按后松手右键单击。沿右侧滚动条上下滑动可在蓝圈处滚屏。 / Drag on the pad to move the blue ring and lift to place the pointer there. Once positioned, tap to left-click or hold and release to right-click. Swipe up or down along the right edge to scroll at the ring. |
| 光标编辑 / Text editing | 在板面滑动移动文字光标，先点「选择」再滑动可选中文字。下方可复制、粘贴、撤销和重做。 / Swipe to move the text cursor. Tap **选择** before swiping to select text. Use the buttons below to copy, paste, undo or redo. |
| 数字键盘 / Number pad | 三列数字键，含负号和小数点。 / Three columns of number keys with a minus sign and decimal point. |
| Vibe Coding | 在中区点按快捷键和文本宏，与悬浮球的 Vibe Coding 快捷栏共用配置。 / Use shortcuts and text macros in the center, with settings shared by the floating Vibe Coding toolbar. |
| 留白 / Blank | 收起中区工具。点「显示工具」恢复上次使用的工具模式，点旁边的空白处可重新选择。 / Hide the center tools. Tap **显示工具** to restore the last tool mode, or tap the surrounding blank space to pick a mode. |

![分体中区数字键盘 / Split keyboard with number pad](docs/images/split-numpad.png)

Switch modes at the top of the center area or under **设置 → 大小 → 分体中间区域**. In a narrow center area, tap the current mode to open the menu. The keyboard remembers your selection.

## 触控设置与键盘定位 / Touch controls and positioning

用平板远程操作 Mac 时，**长按悬浮球的 OSK 区域约半秒**，看到「设置」后松手。也可以点键盘顶部的齿轮，或右键点菜单栏图标，选择「设置」。独立窗口里的选项即时生效，点「完成」关闭。

- **固定位置**　点拖动横条旁的图钉，防止误拖。再点一次解除。固定时仍能智能避让和手动归位。
- **一键归位**　点图钉右边带下箭头的小键盘，把键盘移回当前屏幕底部中央，并记住这个位置。
- **智能避让**　点按输入框时先尝试挪开键盘。如果上下都放不下，会临时降低键盘高度，保留原来的宽度。切换到无遮挡的输入框后恢复。展开 Fn 或快捷键行时也会重新计算位置。

Hold **OSK** on the floating launcher for half a second and release to open Settings, or click the gear on the keyboard. Pin the keyboard to prevent accidental dragging. The adjacent keyboard-and-arrow button returns it to the bottom center. If a text field would still be covered after moving the keyboard, A5 OSK temporarily reduces its height while preserving its width.

<details>
<summary>查看设置窗口和各页面的功能 / Settings preview and guide</summary>

![A5 OSK 设置窗口，展示全宽键盘和悬浮球缩放选项](docs/images/settings.png)

| 页面 | 可以调整的选项 |
| --- | --- |
| 大小 | 五档固定大小、屏宽 80%、全宽、横向分体（平板／电脑）、分体中间区域、悬浮球缩放 |
| 自动弹出 | 点按输入框时的弹出条件、哪些设备算实体键盘 |
| 显示与位置 | 不透明度、自动半透明、智能避让、固定位置、归位 |
| 入口与按键 | 菜单栏、悬浮球、语音与 Vibe Coding 按钮、空格键触控板、长按符号、文本宏、同步输入法候选词、实体按键高亮、恢复已删除的预设 |
| 启动与权限 | 登录时自动启动、启动时显示屏幕键盘、剪贴板历史、锁屏键盘联动、登录窗口辅助键盘、辅助功能权限 |
| 关于与更新 | 重新体验使用引导、版本和安装来源、检查更新、更新日志、项目与反馈入口 |

</details>

## Install / 安装

**[Download the universal DMG / 下载通用 DMG](https://github.com/a5566123s/A5-OSK/releases/latest)**

Drag A5 OSK to Applications. The app is self-signed and not notarized by Apple. 打开磁盘映像，将 A5 OSK 拖到「应用程序」。应用使用固定自签名，未经 Apple 公证。

### Homebrew

The [Homebrew tap](https://github.com/a5566123s/homebrew-tap) installs the prebuilt universal app for macOS 14+ on Apple silicon and Intel. No Swift compilation is needed. Run the second command to launch.

```sh
brew install a5566123s/tap/a5-osk
a5-osk
```

从 1.11.2 开始，Homebrew 直接安装预编译的通用应用，支持 macOS 14 及以上的 Apple 芯片和 Intel Mac。用 `a5-osk` 启动，`a5-osk --path` 查看应用路径。退出旧版后运行 `brew upgrade a5566123s/tap/a5-osk` 更新，或用 `brew uninstall a5-osk` 卸载。

**Signing / 更新授权**

The DMG and default Homebrew install use the same fixed, self-signed release identity. **No Apple Developer ID or notarization.** Gatekeeper may block the app. Verify downloads against `SHA256SUMS` in the release. Grant Accessibility on first use or when switching identities. Keeping the same identity normally preserves permission across updates.

DMG 与 Homebrew 默认使用同一份固定自签名应用，用户无需创建密钥。**未使用 Apple Developer ID，也未通过 Apple 公证，系统可能拦截启动。** 首次使用或从临时签名迁移时可能需要授权一次，后续更新通常能沿用。请只运行一个副本。

If you already enabled local signing in 1.11.1, keep using `a5-osk` after upgrades. The launcher will reuse the original local key. To switch back to the release identity, quit the app and run `a5-osk --disable-signing`. A new grant may be required.

如果在 1.11.1 中启用了 `a5-osk --enable-signing`，升级后继续通过 `a5-osk` 启动即可复用原钥匙串身份。执行 `a5-osk --disable-signing` 可改用发布签名，可能需要重新授权。关闭或卸载后保留本机密钥和副本。退出应用后可将 `~/Library/Application Support/A5 OSK/Homebrew` 移到废纸篓，删除该副本。

### 检查更新 / Check for updates

在「设置 → 关于与更新」点「检查更新」，可查看 GitHub 上的最新正式版和更新日志。公开发布的 DMG 和 Homebrew 版默认每天检查一次，本机开发版默认关闭。应用通过 [最新正式版链接](https://github.com/a5566123s/A5-OSK/releases/latest) 判断版本，按需读取发布订阅和校验文件，不使用 GitHub REST API。更新日志读取失败时仍可检查版本。检查结果保存在本机，不上传输入内容。

有新版本时，键盘齿轮和「关于与更新」标签会出现红点。点「跳过此版本」只关闭这一版的提醒，需要时点「恢复提醒」。自动检查只做提醒。点「立即更新」才会安装，更新期间可以继续使用键盘，新版启动后旧版退出。

- **Homebrew**　后台执行 `brew update` 和 `brew upgrade a5566123s/tap/a5-osk`，验证安装版本和签名，再启动新版。支持 Apple 芯片和 Intel Mac 上的标准安装路径。仍可点「复制升级命令」，退出旧版后在终端执行，再运行 `a5-osk`。
- **DMG**　从可写位置运行时，下载并验证磁盘映像和应用的固定发布签名，检查版本后整体替换。若系统报告启动失败，会尝试恢复旧版。从只读映像运行或没有写入权限时，请用「下载 DMG」手动安装。
- **本机开发版**　只提供发布页链接，保留本机开发环境。

Open **设置 → 关于与更新** to check the latest GitHub release. The app uses public release links, the Atom feed and release checksums without calling the GitHub REST API. Release builds check daily by default. Local development builds default to manual checks. Choose **立即更新** to upgrade the Homebrew formula or install the verified DMG in a writable location. The old instance exits after the new one launches. Manual updates remain available.

### 启动与权限 / Startup and permissions

右键点菜单栏的键盘图标，打开「设置 → 启动与权限」。Right-click the menu bar keyboard icon and open **设置 → 启动与权限** (Settings → Startup & Permissions).

- **登录时自动启动 / Launch at login**　开关反映 macOS 登录项状态。若需要批准，请到「系统设置 → 通用 → 登录项」批准 A5 OSK。 The switch reflects the macOS login item status. If approval is required, approve A5 OSK in System Settings → General → Login Items.
- **启动时显示屏幕键盘 / Show on-screen keyboard at startup**　此开关独立于「自动弹出」。未设置时沿用旧行为：关闭自动弹出时，启动即显示键盘。明确要求重启后显示键盘，或需要显示辅助功能授权提示时，优先显示键盘。 This switch is independent of automatic pop-up. Until you set it, the keyboard appears at startup if automatic pop-up is off. The keyboard still appears if you explicitly request that it be shown after restart or if A5 OSK needs to prompt for Accessibility permission.

Right-click the menu bar icon and select 设置 → 启动与权限 → 锁屏键盘联动 to show the macOS Accessibility Keyboard when your session locks. A5 OSK only hides the keyboard on unlock if it opened it. Keep A5 OSK running with Accessibility access and the Input menu available. The menu can briefly appear during the switch. Test with a backup unlock method.

**日常锁屏**　右键点菜单栏图标，勾选「设置 → 启动与权限 → 锁屏键盘联动」。锁屏时调用 macOS 输入法菜单的「显示虚拟键盘」，解锁时只收起 A5 OSK 打开的系统键盘。请保持 A5 OSK 运行、授予辅助功能权限，并保留系统输入法菜单。切换时菜单可能短暂展开。此功能默认关闭，依赖系统菜单名称与锁屏通知。首次测试请备好其他解锁方式。

#### 无实体键盘使用指引 / Using your Mac without a physical keyboard

在「设置 → 启动与权限 → 登录窗口辅助键盘」点「打开系统设置」，然后在「锁定屏幕 → 辅助功能选项」中开启 macOS 自带的「辅助功能键盘」。此选项影响所有用户。日常锁屏请使用上面的「锁屏键盘联动」。A5 OSK 不接收锁屏密码。FileVault 开机解锁发生在普通登录之前，届时不保证有屏幕键盘可用。请备好实体键盘。

Open **设置 → 启动与权限 → 登录窗口辅助键盘**, then use **打开系统设置** to enable the macOS Accessibility Keyboard under Lock Screen → Accessibility Options. This applies to all users. Use the lock screen integration above for everyday session locks. FileVault preboot unlock is separate from normal login, and an on-screen keyboard may be unavailable. Keep a physical keyboard handy.

### Build from a checkout / 直接编译

```sh
make portable
open ".build/portable/A5 OSK.app"
```

Source builds require Apple Command Line Tools. `make portable` signs ad hoc. `make universal` builds both architectures. Only the maintainer with the pinned release key can run `make dmg` to build the signed DMG, Homebrew archive and SHA-256 checksums.

从源码编译需要 Apple 命令行工具。`make portable` 使用临时签名，`make universal` 构建双架构应用。`make dmg` 仅供持有固定发布密钥的维护者使用，生成已签名的磁盘映像、Homebrew 压缩包和校验文件。

## 第一次使用

**使用引导**　首次启动时可以按使用场景选择推荐配置，练习五种分体键盘模式和常用手势，再确认启动选项。可随时返回或跳过，练习不会向其他应用发送按键，也不会读写系统剪贴板。点「应用并完成」才会保存配置。在系统设置里授予的权限单独生效。已有 A5 OSK 或 Vikey 配置的用户升级时不会自动弹出引导，可在「设置 → 关于与更新 → 重新体验使用引导」打开。

**First-run guide**　Try five split keyboard modes and common gestures on sample data. Go back or skip at any time. Configuration changes apply only on confirmation. Permissions granted in System Settings take effect separately. Existing A5 OSK and Vikey users can open the guide from **设置 → 关于与更新 → 重新体验使用引导**.

1. 通过上方任一方式启动 A5 OSK。菜单栏会出现键盘图标。首次打开时，按引导选择配置，也可以点「跳过引导」保留默认设置。
2. 在引导中点「打开系统设置」，或稍后点键盘面板顶部的蓝色提示条。在「系统设置 → 隐私与安全性 → 辅助功能」中开启 A5 OSK。如果列表中没有它，点「+」选择安装的 A5 OSK.app。此权限用于识别输入框和向当前应用发送按键，可在同一处撤销。
3. 回到备忘录或其他应用，点一下要打字的位置。使用默认设置且未连接实体键盘时，面板会自动弹出。也可随时点菜单栏键盘图标手动打开。地球键显示「中」时，依次点 n、i、h、a、o，再点空格或候选项的数字。轻点地球键可切换中英文。长按地球键可从本机已启用的输入法中选择日语等输入法，可以松手后再点选，也可以滑到目标输入法后松手。

### 更新后仍显示蓝色授权提示

从 Vikey 首次迁移到 A5 OSK 时，应用标识和签名都会改变。请为 A5 OSK 单独授权一次。旧版的大小、位置、自动弹出和设备选择会在首次启动时迁移。后续在这台 Mac 上使用相同签名身份和应用标识更新，通常可沿用授权。

若提示一直存在，先退出并重新打开 A5 OSK。仍有蓝色提示时，按以下步骤刷新授权。

1. 在「系统设置 → 隐私与安全性 → 辅助功能」列表中选中 A5 OSK，点「−」移除这条旧记录。
2. 点「+」，按 ⇧⌘G 输入实际的应用路径，选择 A5 OSK.app 并开启开关。Homebrew 用户可以用 `a5-osk --path` 查询路径。
3. 等待蓝色提示消失。若已经连接实体键盘，A5 OSK 会留在菜单栏。可以点菜单栏的键盘图标手动打开，检查是否已无蓝色提示条。

## 菜单栏

在屏幕右上方找到键盘图标，指向它会显示 A5 OSK。左键点一次显示键盘，再点一次收起。右键（或按住 Control 点按）可分别切换键盘和悬浮球的显示状态，也能打开设置、重新启动或退出 A5 OSK。选「隐藏悬浮球」后，再次右键点菜单栏图标，选「显示悬浮球」即可恢复。按住 ⌘ 拖动图标，可以调整它在菜单栏里的位置。

在「设置 → 入口与按键」中可分别切换「加宽菜单栏按钮」和「显示悬浮球」。两项默认开启。关闭加宽后，菜单栏只保留键盘图标。

黑色胶囊悬浮球默认在屏幕上方。鼠标移入会展开。点按 OSK 区域开合键盘，长按约半秒，看到「设置」后松开即可直接打开独立设置窗口。右键打开与菜单栏相同的菜单。按住拖动可更换位置，松开不会切换键盘或打开设置。重新启动后会记住所在屏幕和相对位置。

右键点悬浮球，打开「设置 → 大小 → 悬浮球大小」，可选 100%（标准）、125%、150%、175% 或 200%。麦克风、编程按钮和展开的 Vibe Coding 快捷栏会一起缩放。悬浮球与主键盘的大小分开保存。

新版悬浮球默认显示 `</>` 编程按钮，点击可展开或收起 Vibe Coding 快捷栏。点击快捷键后，快捷栏会保持展开，无需打开键盘。可在设置中关闭「悬浮球显示 Vibe Coding」，单独隐藏此入口。

初始默认的七个快捷键从左到右依次为 Esc、Tab、↑、↓、粘贴（⌘V）、Shift+Enter、Enter。单击一次就向当前应用发送一次对应按键。各应用对换行或发送的处理可能不同。粘贴仅发送 ⌘V，不读取剪贴板内容。

点「＋」打开大按钮面板，在「常用按键」「文本宏」「恢复预设」之间点按切换。项目较多时点左右箭头翻页。再点一次「＋」、点右上角的关闭按钮或点面板外即可收起。

在「常用按键」点选按键即可命名。「恢复预设」可以单独或一次恢复全部已删除的默认键。选「自定义按键」后，在屏幕键盘上直接点一个主键，或先点修饰键再点主键。点完主键即可填写显示名称并保存，留空保存则使用默认名称。选键时不会发送按键，点「取消」或关闭窗口都不会添加。已有组合可直接改名，保存后不会重复添加。

点「＋ → 文本宏」选择已有的宏，或点「新建文本宏」，保存后会自动加入快捷栏。打勾的宏已经添加，点它可定位到对应的快捷栏页面。在输入框里放好光标，点宏名称即可插入正文，无需打开主键盘。它不会改写剪贴板或额外发送回车。右键选「编辑文本宏…」可修改名称和正文，主键盘的「剪贴板 → 文本宏」也会同步更新。选「从快捷栏移除」会保留原宏。

快捷键和文本宏可以混合拖动排序。按键过多时可用箭头翻页，也可把按键拖到翻页箭头上跨页调整。右键点快捷键可删除，列表清空后仍保留「＋」。快捷键设置（含显示名称）与主键盘分开保存。

右键点快捷键，选「重命名…」可编辑显示名称，预设也能改名。例如，Ctrl+C（⌃C）可显示为「中断」，原触发组合保持不变。右键选「恢复默认名称」，或将名称留空后保存，即可复原。

「重新启动 A5 OSK」会先启动新进程，确认启动成功再退出原进程。手动打开的键盘会重新显示。选「退出 A5 OSK」则停止运行，之后可从个人「应用程序」文件夹重新打开。

## 自动弹出

右键点菜单栏的键盘图标并打开「设置」，或点面板上的齿轮，在「自动弹出」页选择「仅未连接实体键盘时」（默认）、「每次点按输入框」或「关闭自动弹出」。保持 A5 OSK 在菜单栏运行即可，退出应用后不会监测点击。

- 断开实体键盘后，下一次点按可编辑的输入框会弹出键盘。点到非编辑区域或重新连接实体键盘时，默认模式下自动打开的面板会收起。手动打开的面板由你自己收起。
- 自动弹出时面板使用点击所在屏幕的记忆位置。新屏幕默认靠近底部居中。
- 某些鼠标和无线接收器也会向系统报告键盘功能。在「自动弹出」页找到「实体键盘」，只勾选实际用来打字的设备。此设置按连接方式、厂商、型号和设备名保存，同型号同名设备共用选择。无线键盘的 USB 接收器如果一直在线，macOS 可能无法判断键盘本身是否关机。
- 自动弹出依赖应用提供的辅助功能信息。部分自绘编辑器、游戏和远程桌面可能无法识别，仍可手动唤出键盘。
- 拖动键盘顶部横条后，松手时键盘留在新位置。自动弹出的键盘仍会在下一次点按非编辑区域时收起。
- 自动弹出和智能避让使用其他应用中的鼠标左键点击事件，按需获取控件位置和可编辑状态。手动呼出时，可向多行编辑器查询光标的屏幕位置。以上操作均不读取输入框内容。关闭自动弹出后，智能避让仅在键盘可见时响应。两者都关闭后移除全局鼠标监测。

## 大小、位置与半透明

- 用平板远程操作 Mac 时，点键盘齿轮，在「大小」页选「全宽（平板远程）」。键盘会按当前 Mac 显示器的可用宽度铺开，左右各留 8 点。想多留一些桌面空间，可以选「屏宽 80%」。这两档会随显示器和分辨率变化自动调整，重启后保留选择。
- 拖动顶部横条后，A5 OSK 分别记住每台显示器上的相对位置。更改分辨率时会调整位置，尽量让键盘留在可见区域内。点顶部带下箭头的小键盘图标，可一键移回当前屏幕底部居中位置。
- 点拖动横条旁的图钉可固定键盘，防止误拖，再点一次恢复拖动。固定状态会保留，智能避让和手动归位仍然可用。也可以在「设置 → 显示与位置」中调整。
- 「智能避让输入框」默认开启。点按输入框时，键盘会先尝试移开。空间不足时会临时降低键盘高度，保留宽度。大编辑区优先让出点按位置。手动呼出时，如果应用提供光标位置，键盘也会尽量避开光标。切换到不受遮挡的输入框后，键盘会恢复原来的大小和记忆位置。
- 「鼠标离开后自动半透明」默认开启。鼠标移出约一秒后，不透明度降至 48%，移回后恢复手动选择的数值。在「设置 → 显示与位置」中可以分别关闭避让和自动半透明。

## 触控输入与文本工具

- **空格键触控板**　按住空格键向四个方向滑动移动光标。先点 ⇧ 再滑动可以选择文字。轻点仍输入空格或确认候选词。
- **长按符号**　长按数字、标点或字母约 0.4 秒，滑到符号上松开，也可在原键松手后再点选。点外部取消。手势可在「设置 → 入口与按键」分别关闭。
- **横向分体**　在「设置 → 大小」选择小、中或大间距。默认使用四行平板布局，也可以切换到五行电脑布局。两侧空格键都支持滑动移动光标。选择「连体」恢复标准布局。
- **文本宏**　点顶部「剪贴板」，首次打开显示「文本宏」。之后会记住上次选择的「文本宏」或「剪贴板」标签页，重启后也会恢复。在「文本宏」页点「新建」，填写名称和多行纯文本并保存。点名称插入，点铅笔编辑或删除。文本宏只保存在本机偏好设置中，请勿存放密码。
- **剪贴板历史**　点顶部「剪贴板」，在「剪贴板」标签页中开启历史记录，也可在「设置 → 启动与权限」开启。默认关闭。开启后即使键盘隐藏也会定期检查新复制的内容，最多在内存保留 20 条去重的纯文本。单条文本和宏均限 16 KB。跳过标记为保密或临时的内容，未标记的敏感文本仍可能被记录。支持单条删除和清空，关闭功能或退出应用即清空。

请先点目标输入框再选文本。插入符号、宏或历史条目不会覆盖系统剪贴板。安全输入、可识别的密码框及部分未提供辅助功能的编辑器不支持这些操作。请先完成正在进行的拼音组词。

## 自定义快捷键

1. 先点目标应用，再点键盘顶部的「⌘ 快捷键」（窄布局显示「⌘」）。它和 Fn 一样，可展开或收起数字行正上方的一排大按钮。两排可同时展开，键盘会记住展开状态。
2. 点快捷键按钮即发送，快捷键行保持展开。空间不足时，用左右箭头翻页。预设包括查找、存储、重做、标签页操作、聚焦搜索、切换应用和截屏，按 macOS 常用键位发送，实际动作取决于系统和前台应用的快捷键设置。
3. 点快捷键行右端的「+」，用鼠标依次点一个或多个修饰键和一个主键。点完主键即可填写显示名称并保存，留空保存则使用默认名称。例如依次点 ⌘、⇧、K，留空保存后点「⇧⌘K」即可发送。录入时不会把按键发给前台应用，点「取消」或关闭窗口都不会添加。已有组合可直接改名，保存后不会重复添加。
4. 按住任意快捷键左右拖动，松手保存顺序。预设和自定义组合可混排。拖到翻页箭头上松手可跨页移动，拖出快捷键行松手则取消。
5. 右键点快捷键，选「删除」即可移除。右键点「+」或在「设置 → 入口与按键」中找到「恢复预设快捷键」，可逐个或一起补回已删除的预设，保留现有顺序。全部删空后仍可添加或恢复。自定义组合删除后可重新录入。
6. 右键点快捷键，选「重命名…」可编辑显示名称，预设也能改名。例如，Ctrl+C（⌃C）可显示为「中断」，原触发组合保持不变。名称与 Vibe Coding 快捷栏分开保存。右键选「恢复默认名称」，或将名称留空后保存，即可复原。

## 输入法与候选栏 / Input methods and candidates

轻点地球键切换中英文。长按可查看 Mac 已启用的输入法，点选一项或滑到目标后松手。

Tap the globe key to switch between Chinese and English. Hold it to see enabled input sources, then tap a source or slide to it and release.

![长按地球键选择输入法 / Hold the globe key to choose an input source](docs/images/globe-menu.png)

「设置 → 入口与按键 → 同步输入法候选词」默认开启，需要辅助功能权限。支持豆包拼音、macOS 自带的简体拼音和日语输入法。只有系统通过辅助功能提供可读取的候选列表时，键盘顶部才会显示候选词。用日语罗马字输入法输入 `nihonn`，必要时按空格转换，再点选「日本」。若文字仍带下划线，按回车确认。候选栏临时占用快捷键行，未展开快捷键时使用工具栏。点「×」只收起本次候选栏，不结束组词。输入法自己的候选窗仍然可用。

候选栏每页最多显示九个词。向左滑动或点右箭头翻到下一页，向右滑动或点左箭头返回上一页。可以用鼠标按住候选词横向拖动，也可以用触控板横向滚动。豆包跟随输入法翻页，系统简体拼音和系统日语都在 A5 OSK 内对读取到的候选词独立翻页。

应用或输入法未提供可识别的辅助功能控件时，请继续使用原候选窗。切换输入框或候选内容变化后，已失效的点选会被忽略。安全输入和可识别的密码框不显示候选栏。候选文字仅在本机内存中短暂使用，不保存、不上传。

**同步输入法候选词** (Sync Input Method Candidates) is on by default under **设置 → 入口与按键** and requires Accessibility permission. It supports Doubao Pinyin and the built-in macOS Simplified Pinyin and Japanese input methods. Candidates appear at the top of the keyboard only when macOS exposes a readable candidate list through Accessibility. For Japanese, press Space to start conversion if needed. If the chosen text is still underlined, press Return to confirm it.

Swipe or use the arrows to page through candidates. Doubao follows the input method's paging. For macOS Japanese and Simplified Pinyin, A5 OSK pages through the available list within its own candidate bar. Use the input method's own candidate window when the list is unavailable to A5 OSK.

## 豆包语音输入

设置中的「悬浮球显示豆包语音」可独立切换，默认开启。

1. 点一下目标输入框，再点悬浮球右侧的麦克风，无需打开键盘即可触发豆包免按语音。也可点键盘顶部的「豆包语音」，小号布局只显示麦克风图标。
2. 看到豆包自己的语音浮窗后开始说话，再点同一个按钮结束。录音和转写状态以豆包浮窗为准。收起 A5 OSK 不会停止豆包的录音。
3. 若没有唤起，请检查「豆包输入法 → 语音输入 → 免按模式」是否设为单击右 Option。若没有声音，请在豆包的「麦克风选择」中检查设备。

A5 OSK 会先切换到已启用的豆包输入法，之后保持该输入法。它只模拟右 Option 快捷键，不接收或保存音频。语音识别、麦克风权限及联网由豆包管理。

## 操作

| 目标 | 操作 |
| --- | --- |
| 移动、调整大小 | 拖动顶部横条。点图钉固定位置，点带下箭头的小键盘归位。点齿轮打开「大小」或「显示与位置」 |
| 隐藏和唤回 | 点右上角收起键。点菜单栏键盘图标再次显示，右键打开菜单 |
| 切换输入法 | 轻点地球键可在中文和 ABC 或美式英语之间切换。长按地球键可从本机已启用的输入法中选择日语等输入法，松手后再点选，或滑到目标输入法后松手。右上角对话气泡也可选其他输入法。 |
| 编辑文本 | 顶部提供撤销、全选、剪切、拷贝、粘贴。方向键与退格键可长按连发 |
| 快捷键 | 依次点修饰键和目标键，如 ⌘、C。再点一次修饰键取消。支持多个修饰键 |
| 大写和符号 | ⇧ 对下一个键有效。⇪ 保持字母大写，再点取消。它只影响本面板 |
| 功能键 | 点 Fn 展开或收起 F1 到 F12。系统和目标应用决定功能键的实际行为 |

面板按美式 ANSI 键位显示。输入法自身的中英文状态、标点设置和非美式布局可能改变结果。部分受保护的输入框可能不接受合成按键。工具栏的拷贝和粘贴使用系统快捷键。只有开启剪贴板历史后才会读取新复制的文本。输入法和目标应用按各自的设置处理文本。

设置中的「高亮实体按键」可独立切换，默认开启。仅在键盘显示且高亮开启时，A5 OSK 才读取屏幕键位对应实体键的当前按下状态，按下时高亮，松开即复原。不保存按键历史、不读取字符、不上传按键数据。系统安全输入启用时暂停高亮。屏幕共享时可关闭此开关。

## 构建与验证

日常测试或从源码试用请使用 `make portable`。以下是可选的固定本机签名流程，需要 macOS 14 或以上及 Apple Command Line Tools。

- 首次在本机运行 `make setup-signing`，在登录钥匙串创建专用、不可导出的签名私钥和有效期约十年的自签名证书。证书指纹保存在 `~/Library/Application Support/A5 OSK/Signing/identity.sha1`。无需设置系统信任。首次签名可能要求在钥匙串中确认 codesign 使用该密钥。
- 运行 `make` 构建 `A5 OSK.app`。应用标识固定为 `local.a5osk.keyboard`，签名要求同时匹配该标识和本机证书。缺少身份时构建会停止，不会自动换用临时签名。
- 运行 `make test-signing` 验证不同构建的签名能相互识别，并检查临时签名无法通过。此测试不授予或更改系统权限。安装后如需诊断，可执行 `open -n -g --stdout "$PWD/.build/access.txt" "$HOME/Applications/A5 OSK.app" --args --check-accessibility`，查看 `.build/access.txt` 中的辅助功能和按键发送权限状态。
- 更新时先退出旧版，再将验证通过的应用替换到 `~/Applications/A5 OSK.app`。保留原钥匙串身份和指纹。更换证书、应用标识或 Mac 后可能需要重新授权。此签名只用于本机，开源仓库不包含私钥。

执行 `make test` 校验键位、布局、模拟鼠标事件、修饰键、事件生成及权限拦截。测试将按键送入内存中的记录器，预览图在 `.build/` 下。自动弹出测试覆盖三种模式、设备连接变化、显示与隐藏和手动操作。原生控件测试需要图形会话，无显示器时会标记为跳过。

主要测试环境为 Apple 芯片和 macOS 15.4.1。Intel Mac 和不同第三方编辑器的兼容性仍需验证。

## Privacy / 隐私

A5 OSK uses Accessibility to identify editable controls and post the keys you click. With input method candidate sync enabled, it temporarily displays candidates from Doubao Pinyin or the built-in macOS Simplified Pinyin and Japanese input methods while the keyboard is shown, provided macOS exposes a readable candidate list. These suggestions are never saved or transmitted by A5 OSK. Optional lock screen integration checks the local session state and controls the macOS keyboard through the Input menu. It does not interact with the password field. Optional physical-key highlighting checks the current state of displayed keys while the panel is visible. Settings, shortcut names and user-created text macros are stored locally. Clipboard history is off by default. When enabled, it checks for changes even with the keyboard hidden and retains up to 20 new plain-text entries in memory until disabled or the app quits. Unmarked sensitive content may be included. A5 OSK does not upload clipboard entries or macros, log keystrokes or capture audio. Third-party input methods process input under their own policies.

## License / 许可

[MIT + NO CLAUDE (MITNC-1.0)](LICENSE) · `LicenseRef-MITNC-1.0`

Source available under the [version 1.0 terms](https://github.com/the-shop/mitnc/tree/main/versions/MITNC-1.0). Section 2 excludes Anthropic and the other parties it defines. The license includes redistribution conditions. See [LICENSE](LICENSE) for the complete terms.

本项目公开源码，使用 MITNC-1.0。第 2 节列出的排除方不获授权，其他使用者须遵守许可和再分发条件。完整条款以 [LICENSE](LICENSE) 为准。贡献前请阅读[贡献指南](CONTRIBUTING.md)。

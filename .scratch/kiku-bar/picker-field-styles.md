# Tern list / item / picker 字段与样式矩阵

## 证据范围与阅读约定

本文是字段研究，不是功能落地报告。官方文档按 2026-10-28 在线内容整理；它是持续更新的文档，不保证所有细节与本机 Tern 0.9.5 完全一致。

- **【文档】**：下列官方精确章节直接说明的契约；表格所在段的来源覆盖该表。文档未指定某个子字段的类型、默认值或确切颜色时，不自行补成保证。
- **【本机证据／主代理提供】**：主代理已执行的 GUI 或本机 CSS 读取结果，本文作者没有重复执行。CSS 声明不等于最终计算样式，chat skin、主题和 cascade 仍可能覆盖。
- **【建议／推断】**：针对 kiku-bar 的映射与风险判断，不能当作已实现或已通过视觉验收。

### 官方章节索引

| 代号 | 官方来源 |
| --- | --- |
| L | [list](https://docs.stencil.so/tern/elements/lists.html#list) |
| I | [item](https://docs.stencil.so/tern/elements/lists.html#item) |
| P | [picker](https://docs.stencil.so/tern/elements/lists.html#picker)、[布局与行为](https://docs.stencil.so/tern/elements/lists.html#layout-and-behavior) |
| S | [Sheet props](https://docs.stencil.so/tern/elements/lists.html#sheet-props) |
| R | [Rows: items / order / selection，含 PickerItem 与 Column 表](https://docs.stencil.so/tern/elements/lists.html#rows-items-order-selection) |
| A | [Scopes / tabs / strip / actions](https://docs.stencil.so/tern/elements/lists.html#scopes-tabs-strip-actions) |
| E | [picker Events](https://docs.stencil.so/tern/elements/lists.html#events) |
| H | [picker Styling](https://docs.stencil.so/tern/elements/lists.html#styling) |
| T | [Spans](https://docs.stencil.so/tern/elements/text.html#spans)、[Span style tokens](https://docs.stencil.so/tern/elements/text.html#span-style-tokens)、[Program tokens](https://docs.stencil.so/tern/elements/text.html#program-theme-tokens) |
| V | [Span token colors](https://docs.stencil.so/tern/styles/variables.html#span-token-colors)、[字体与形状变量](https://docs.stencil.so/tern/styles/variables.html#kit-tokens-shape-type-motion-layout)、[Surface grid metrics](https://docs.stencil.so/tern/styles/variables.html#surface-grid-metrics) |
| C | [Plugin sheets](https://docs.stencil.so/tern/styles/index.html#plugin-sheets)、[cascade](https://docs.stencil.so/tern/styles/index.html#the-cascade)、[稳定 hooks](https://docs.stencil.so/tern/styles/index.html#stable-hooks) |
| B | [Blocks regions](https://docs.stencil.so/tern/guides/blocks.html#regions-node-ids-and-keys)、[键盘](https://docs.stencil.so/tern/guides/blocks.html#keys-and-paste)、[overlay](https://docs.stencil.so/tern/elements/chrome.html#overlay) |
| N | [公共 node props](https://docs.stencil.so/tern/elements/index.html#props-every-node-takes) |

## 1. 先分清三种对象

| 对象 | 能力与边界 |
| --- | --- |
| 窗口 API `cx:pick` 的 `PickItem` | 【本机证据／主代理提供】这是窗口选择器路径，现有观察中 `label` / `detail` 按纯文本显示；传入 `value = "working"`、`hint`、`tone` 没有产生对应视觉槽，但选中回传的 JSON 仍保留它们。回传保留任意数据，不代表 renderer 使用这些字段。当前在线 [Window API](https://docs.stencil.so/tern/reference/api-window.html#window-cx) 所展示的 `WindowCx` 声明与成员表没有列出该方法，不能用它替本机版本补全 PickItem 的富文本契约。 |
| `tern.ui.node("item", props)` | 【文档 I】原生 surface 行，具有 `label` / `detail` / `value` 三个 Spans 槽和 `icon` / `hint`；可以放在 `list`，也可以独立显示。 |
| `tern.ui.node("picker", props, preview_children)` | 【文档 P】数据驱动的原生富 UI sheet，支持 Spans、四种行模板、facts、列、scopes、tabs、strip、preview、actions。放 Block `layer`，键盘由 Block `key` 处理；不是 `cx:pick` 的参数扩展。 |

**不能把窗口选择器的纯文本限制说成整个 SDK 不支持富文本，也不能把 `item.value` 直接当作 `PickerItem.value`：后者没有这个字段，右侧数据使用 `facts` + `columns`。**

## 2. `list` 全部专有 props

【文档 L】根节点 `.sf-list[role=listbox]`。行是其 `item` children；其他 kind 即使放入，也不获得行交互。列表不自动过滤、不排序、不移动选择。

| Prop | 类型／默认 | 默认样式、行为及 hooks |
| --- | --- | --- |
| `selected` | string；无 | item 的完整 **node id**，不是业务短 id；`.sf-item.sel`、`aria-selected="true"`。不是子项的 id 则无选中行。默认 accent 浅底 + 左侧 2px accent 内条。设置 `--sf-sel` 可改底色；否则 light 10% / dark 16% accent。overlay card 中改为中性 `--l2` 底 + `--grad` 边。 |
| `filter` | string；`""` | 只在 label 画 `mark.sf-mark`，不隐藏行。trim 后不区分大小写，先取首个连续全串匹配，否则 fuzzy subsequence；连续命中合并，保留原 Span 样式。不是 detail 搜索入口。 |
| `empty` | Spans；无 | 无 children 时 `.sf-list-empty`；未设置不显示文案。非空时该部件 `.sf-hidden`。 |
| `max` | `{lines=n}` 或 number；无 | 前者上限 n 行，后者为窗口高度比例（0.5 = 50vh）；非正数／其他值忽略。设置后 `.sf-list-scroll.max` 内滚，细滚动条、overscroll contained。不是公共 `max={w,h}` 的同一签名。 |
| `virtual` | boolean；false | 超过 200 项自动虚拟化，true 可提前启用。根 `.virtual`，池行 `.sf-item.sf-vrow[data-item]`，spacer `.sf-list-spacer`；上下各 6 行 overscan。虚拟模式 item 自有 actions 和链接不接线，仅 select / activate。 |

行高为终端一行 + 6px，使用 `--sf-lh`。无 `max` 时由外围区域滚动，列表不会替 `main` 滚到选中项；有 `max` 时 selected 改变仅做最短必要滚动。插件没有发送协议 `reveal` 的调用，应以 selected 驱动自身列表的可见性。

稳定 hooks 是 `.sf-list`、`.sf-item`、`data-id`、`data-role`、`data-tone`、ARIA 属性；`.sf-list-scroll`、`.sf-list-slot`、`.sf-list-spacer`、`.sf-list-empty` 是可识别但可能变化的内部结构。list 自己无专有事件，事件来自 item。

## 3. `item` 全部专有 props

【文档 I】一行依次是 icon → label → detail → value → hint；全行不换行，label / detail / value 都可能 ellipsis。

| Prop | 类型／默认 | 默认视觉、Spans 支持、限制／hook |
| --- | --- | --- |
| `label` | Spans；`""` | 主文字，list.filter 的唯一自动标记槽；`.sf-item-label`。支持字符串或 Span 列表，包括语义色、strong、链接和效果，受行布局限制而非任意 CSS。 |
| `detail` | Spans；`""` | label 后辅助文本，默认 `--t3`；占弹性剩余空间、优先收缩截断；`.sf-item-detail`。支持与 label 相同的 Span 结构，但不会自动加入 label 的搜索匹配。 |
| `value` | Spans；`""` | 右对齐、tabular numbers、最多占行宽 40%，默认 `--t3`；空值隐藏；`.sf-item-value`。可用 Span 自设文字色，不等于字符串里能写 CSS。 |
| `hint` | string 数组；`{}` | 尾部 keycaps；`.sf-item-hint.kbds` 内 `.kbd`。只绘制、不绑定快捷键，不是 Spans 槽；空则隐藏。 |
| `icon` | string；无 | 图标名称；未知名称不画；空则隐藏 `.sf-item-ic`。有合法 tone 时读 `--tc`，neutral 图标为 `--t3`；无 tone 的选中行用 `--accent-ink`。 |
| `tone` | tone 名；无 | 写 `data-tone`、主要着色 **icon**，不是自动给全部 label 染色。合法值 neutral / accent / info / success / warning / error / pending / muted / user；其他名称忽略。 |
| `disabled` | boolean；false | `.off`、`aria-disabled="true"`，行 dim 为 `--t4`，不接收 pointer、不发 select / activate。注意不同于 picker disabled。 |

item children 忽略。未选中行 hover 为 `--l1`；reduced motion 关闭 hover / selection transition。无样式、href、fx 的普通 Span 可能直接成为 text node，不保证每段都有 `<span>`。

### item 事件与公共 props

【文档 I / N】单击 `{ev="select", id=<list node id>, item=<item node id>}`；双击 `activate`，第一次 click 的 select 仍会发出。独立 item 的 id 与 item 都是自己的 node id。链接点击由链接规则处理（默认 ⌘ 打开）而不是行选择；自有 `actions.click` / `actions.dblclick` 分别替代 select / activate，虚拟列表除外。更新 state 并返回新 selected 才改变画面；方向键和 Enter 到 Block `key`，不是组件生成的键盘事件。

公共 props 同时适用于 list / item（专有语义优先），完整补充如下：

| 公共 prop | 样式／契约 |
| --- | --- |
| `key` | 同 parent 下稳定身份；生成 node id，重复 sibling key 是错误，不是 CSS class。 |
| `role` | 自有名字写 `data-role`；应以插件 id 命名，适合 scoped CSS。 |
| `tone` | `data-tone` → `--tc`；具体染哪个部件由 kind 决定。 |
| `hidden` | 保留挂载，`.sf-hidden`、`display:none`。 |
| `mark` | `data-mark`；pick 是临时左侧 accent 条，drop 变暗；不同于 Span mark，也不同于 PickerItem avatar mark。 |
| `actions` | 公共 click / dblclick / menu 映射；有 click / dblclick 增 `.sf-act`。picker 的专有 actions 是另一种数组签名。 |
| `title` | 普通 node tooltip；picker Sheet title 则是标题内容。 |
| `aria` | `aria-label`，可覆盖组件默认 accessible name。 |
| `href` | node 链接，写 `data-href`，供 ⌘-click / copy / open 使用。 |
| `grow` / `shrink` | parent row / col 中的 flex grow / shrink，inline style。 |
| `basis` | number 为 parent 比例，或 content；inline flex basis。 |
| `min` / `max` | 公共 `{w?,h?}`，`Nch` / `Nlines` / parent 比例，非 px；max.h 还加 `.sf-clip`。list 专有 max 见上，不能混用签名。 |

## 4. picker Sheet props 全表

【文档 S / P / H】根 `.sf-picker`，内部 `.pk-sheet[role=dialog][aria-modal=true]`。`pk-*` 都是内部结构，hooks 只是定位知识，不是长期稳定 API。

| Prop | 类型／默认 | 默认绘制及边界／hook |
| --- | --- | --- |
| `size` | md / lg / screen；lg | `.sz-*`。lg 顶部居中，最大 1120×760px、距顶 28px；md 最大 680×540px、距顶 72px；screen 填满 surface，无 backdrop / radius / shadow。未知值退 lg。 |
| `layout` | rows / cards / timeline / tree；rows | `.lay-*`；仅改变行模板，不自动推导数据结构，详见后表。 |
| `preview` | side / below / none；通常 side，md 为 none | `.pv-*`；children 画在 `.pk-pv-slot`；没 children 时 Nothing to preview；none 隐藏。 |
| `title` | Spans；无 | `.pk-title .t` 标题，**不是 tooltip**；缺省 `.no-title`，只留 icon / search；无标题的 accessible name 取 placeholder，再取 noun。 |
| `subtitle` | Spans；无 | `.pk-title .sub`；窄于 760px 隐藏。md 仅在未设置 query 时显示，并换到 title 下一行。 |
| `icon` | string；list 图标 | `.pk-ic`，head 图标。 |
| `query` | string；未设 | 未设隐藏搜索（`.no-query`）；`""` 显示 placeholder。只是画 query 和 caret，**没有真正 input，不负责输入、过滤或搜索**。 |
| `cursor` | number；query 末尾 | query 内 **UTF-16 units** 的 caret 位置；不能直接拿 Luau 字符串 byte length 代替。 |
| `placeholder` | string；`Search <noun>…` | `.pk-search .ph`；是普通字符串，不是 Spans。 |
| `noun` | string；items | 搜索占位与空状态里的名词。 |
| `focus` | list / scopes / tabs / strip / preview；list | `.pk-sheet.f-*`。只声明你的键盘目标、画 ring；list 才画 caret，其他分别强调 active scope / active tab / selected strip chip / preview。不自动路由或处理 keys。 |
| `state` | ready / loading / error；ready | loading 为 8 行 skeleton、count 为 `…`；error 为 alert card；根 `.st-loading` / `.st-error`。 |
| `message` | Spans；无 | error 的 `.pk-err` 文案。 |
| `empty` | Spans；`No <noun> yet` | 无行且 query 空时的空状态；不是有 query 时的自动过滤规则。有 query 的空状态提供 Clear search action。 |
| `total` | number；无 | catalog 总数；与显示数不同则 count 为 shown of total；小于 640px count 隐藏。 |

### 布局与响应式

【文档 P / R】picker 行全部虚拟化，固定高度，group header 32px。

| layout | 行高 | 字段与视觉差别 |
| --- | --- | --- |
| `rows` | 36px | label / detail 同行，右侧 facts。适合紧凑单行选择。 |
| `cards` | 54px | detail 独占下一行；允许 label 中组织主标题与弱化辅助文字。**【本机 CSS／主代理提供】多 facts 在右侧纵向堆叠（flex-direction:column、align-items:flex-end、gap:3px），不是多列并排。** |
| `timeline` | 26px，node=user 时 34px | 画时间线 node；`node` 控制 n-user / n-tool / 默认 assistant；dot 不画。不是普通 cards 的二行样式。 |
| `tree` | 24px | depth 引导线和 open chevron；未设 open 为 leaf；dot 无 corner 版本，accent 可点亮 guides。不会根据 depth/open 自动替插件维护展开后的 order。 |

宽度状态：小于 760px scopes 折到 head button（`.narrow`），subtitle 隐藏；小于 980px side preview 自动下移（`.pv-below-auto`）；小于 640px preview 与 count 隐藏（`.pv-hide`）。宽度均为组件的布局条件，不应当作用户桌面窗口尺寸的同义词。actions 溢出先把非 primary 的 Escape action 折回 head（`.fold-esc`），再去 secondary keycaps（`.fold-keys`）。reduced motion 关闭 sheet 入场、最多 8 行每隔 24ms 的 stagger 和 meter 初次增长动画。

## 5. catalog、order 与 selection 全表

【文档 R】picker selected / current 使用 **PickerItem.id**，不同于 list.selected 的完整 node id。

| Prop | 类型／默认 | 样式、数据行为与限制 |
| --- | --- | --- |
| `items` | PickerItem 数组；`{}` | 按 id 建 catalog；替换 items 重建行。PickerItem 是数据，不是 item child node。 |
| `itemsAdd` | PickerItem 数组；无 | 按 id 增加或替换 catalog 项。 |
| `itemsDel` | string 数组；无 | 删除 catalog ids。 |
| `order` | id 或 group header 的数组；items 顺序 | 明确显示哪些 id、顺序如何；未知 id 跳过。插件负责过滤后的 order。 |
| `selected` | string；无 | 当前导航／高亮 id，移动 `.pk-selbar`，更新 aria-activedescendant；row `.sel`。不是“已在使用”的勾选状态。 |
| `current` | string 数组；`{}` | 已在使用的 ids，row `.cur`、尾部 `.pk-cur` 勾。有任一 current 时根 `.has-cur`，所有行预留勾槽。 |
| `hits` | id → 区间数组；无 | 覆盖同 id 的 item.hits；每个 `{from,to}` 是位置 pair，JSON `[[0,2]]`，UTF-16 半开区间 `[from,to)`，相对于 label 的 plain text。 |
| `columns` | Column 数组；`{}` | 最多 8 列，用 facts 的 key 取值。 |
| `confirm` | `{text,act?,label?}`；无 | 选中行上的 confirm strip：trash icon + text + danger button（label 默认 Delete，act 默认 confirm）+ Keep（cancel）；`.pk-confirm[role=alertdialog]`、`.pk-spacer.confirming`。文档未给 text / label 标注 Spans 类型，不将其当作已保证的富文本槽。 |

order group header 子字段：`group` 是判定 header 的字段／分组标识，`label` 为显示文案，`count?` 为可选数量（千位分隔）；显示 `.pk-row.grp`、`.pk-gl`、`.pk-gc`。group header 不发事件。第一可见行所属 group 可 sticky 到顶部 `.pk-sticky`。

picker 在首次打开、layout 改变、selected 改变时滚到选择；数据更新且原来 selection 可见时也保持可见；用户已滚离 selection 的列表在更新时不强拉回来。

### `current`、`selected` 与 hover 不可混淆

- **【文档】current 是尾勾、selected 是导航 selection bar、hover 是 pointer 临时反馈**，可以分别属于不同行。
- **【本机 CSS／主代理提供】** `.pk-selbar` 是独立 absolute 层，`--l2` 底 + 2px `--grad` 内条；`.pk-row.sel` 自身 `background:none`。非 selected hover 为 `color-mix(... --l1 60%, transparent)`。current 默认没有另外的特殊底色，不能见勾就称“高亮选中”。

## 6. `PickerItem` 全字段

【文档 R / H】下表除明确 required / default 的字段外，不臆造默认值；未给字段不会自动生成业务内容。

| 字段 | 类型 | 默认视觉、子字段、限制／hook |
| --- | --- | --- |
| `id` | string，必需 | 没有 id 的项丢弃。row `data-v=<id>`，组件还生成 option id 供 active descendant 使用。 |
| `label` | Spans | `.pk-label` 主文案。mono=true 且 **plain label** 含 `/` 时拆成 `.dir`（dim、优先截断）与 `.name`；不能假设任意复杂 Spans 也走相同路径拆分。 |
| `detail` | Spans | `.pk-detail`；rows 内联，cards 下一行。可显式语义色；不会自动纳入搜索。 |
| `icon` | string | lead 图标名，`.pk-lead`；mark 存在则由 mark 胜出。 |
| `role` | string | icon 未设时按 role 名取 lead icon；这是数据行的角色推导，不等于公共 node.role 写自有 data-role。 |
| `mark` | `{text,seed?}` | initials avatar，取 text 前两个非空白字符，gradient 由 seed 决定（默认 text）；优先于 icon；`.pk-mark`。 |
| `dot` | tone 名 | 无 mark / icon 时作 lead，否则 corner dot；tree 无 corner，timeline 不画；tree 的 accent 使 depth guides 发亮；`.pk-dot[.corner]`。 |
| `mono` | boolean | monospace label；`.pk-label.mono`。这是 **PickerItem 的字体开关**，不是 Span s="mono"（后者仅 tabular numbers）。 |
| `facts` | column id → number 或 Spans | `.pk-facts` / `.pk-fact`；数字统一 compact，如 272k / 1.6M，bar 的 0–1 数字画 meter；字符串／Spans 可保留业务格式。未给 key 不会替你生成状态文字。 |
| `badges` | `{text,tone?,title?}` 数组 | label 后最多显示 3 枚，再加 +N，tooltip 列其余；text 是徽章文案，tone 控制语义色，title 是 tooltip；`.pk-tags .pk-badge`。子表未显式将 text 定义为 Spans，不作扩展承诺。 |
| `chips` | `{text,on?,auto?,dot?}` 数组 | badges 后 role chips；`.pk-chip`；text 为文案、on 为开关标志；auto 字段被列出但本节没有详述视觉语义，不能臆称它会自动筛选或执行。dot 是 **palette name**，用 `--sf-p-<dot>`，不同于 item.dot 的 tone 名。 |
| `tone` | tone 名 | row 上 `data-tone`；文档没有保证自动给主标题着色。**【本机 CSS／主代理提供】未见 row tone 自动给 label 染色规则，应显式 Span 色或自有 CSS。** |
| `disabled` | true 或 string | `.off`，string 是 tooltip 原因；**仍可选择，但不能 activate**，与 item.disabled 禁止 pointer/select 不同。 |
| `hits` | `{from,to}` pair 数组 | label plain text 内 UTF-16 `[from,to)`；`mark.sf-mark`；picker 命中是加粗，不是 list 的有色底标记。顶层 hits 优先。 |
| `node` | string | timeline 的 `.pk-node.n-<node>` / row `data-node`；user、tool（带其 icon）、默认 assistant。不是可嵌套 UI node。 |
| `depth` | number | tree 缩进 guides；`.pk-guides .pk-g`；仅绘制结构信息。 |
| `open` | boolean | tree chevron，true 旋转；未设即 leaf；`.pk-chev`。展开的数据集合和事件后的 state 仍由插件管理。 |
| `title` | string | row tooltip，也作为 bar fact 的 tooltip；与 Sheet title 内容不同。 |

## 7. `Column` 全字段与 format 样式矩阵

【文档 R / P】formats 主要是视觉类别，**不自动把数字变货币／日期／时长**。默认宽度为 px；Column.min 才是字符数。不要把 format 名称当成 formatter。

| 字段 | 默认 | 作用 |
| --- | --- | --- |
| `id` | 必需 | 对应 `facts[id]`。 |
| `head` | `""` | 列头。任一 head 存在时，放首个 group header / sticky header；列表首项非 group 则独立 `.pk-colhead`。 |
| `format` | text | `.pk-fact.c<i>.f-<format>`，下表给宽度与格式边界。 |
| `priority` | 100 | 窄时较低值先隐藏（根 `.h0`–`.h7`）；目标是 label 保留 260px。**高 priority 只是较晚隐藏，不是永不隐藏。** |
| `min` | 无 | 最小宽度的字符数；不是 px。文档没有说它能禁止列被隐藏。 |

| format | 默认宽度 | 实际含义／输入建议 |
| --- | --- | --- |
| text | 96px | 有空间时按最宽内容增长，最多 320px；隐藏列之前先缩回默认宽度，仍截断时 tooltip 显示完整 fact。 |
| num | 52px | 数字视觉类别；number 仍走 compact，若需特定小数位／分隔符由调用方提供字符串。 |
| price | 76px | 货币视觉类别，不加 `$`；数字 3 仍是 3，需传 `$3` 等文本。 |
| bar | 44px | 特例：number 0–1 为 meter，`.pk-meter`；不是自动百分比字符串。不要推断越界数值的处理契约。 |
| time | 44px | 时间视觉类别，不转换 timestamp；先格式化时间文本。 |
| elapsed | 52px | 已耗时的视觉类别，不自动运行计时器；先提供时长文本并由业务更新。 |
| dim | 64px | 弱化视觉类别，不进行业务格式化。 |

【本机 CSS／主代理提供】通用 fact 是右对齐、12px、mono face、`--t2`；cards fact 11.5px，并纵向堆叠。不要把 cards 中两个 facts 想成一直横向并排的两个状态列。

## 8. scopes / tabs / strip / actions 及子字段

【文档 A / H】本节复合结构只在原文明确写 Spans 的位置承诺 Spans；诸如 label / text 的简写字段不自动等同 Sheet.title 的 Spans 类型。

| 顶层 prop | 结构／视觉与状态 |
| --- | --- |
| `scopes` | 左侧 scope 数组；`.pk-scopes[role=tablist]`；相邻同 group 共标题，转到无 group 时加 separator；窄时折 head menu。 |
| `scope` | active scope id；`.pk-scope.on`；不自动改 catalog/order。 |
| `tabs` | tab 数组；最多 4 项为 segmented control（`.pk-tabs.seg`），更多为 chips（`.pk-tabs.chips`）。 |
| `tab` | active tab id；`.pk-tab.on`；不自动切业务数据。 |
| `strip` | `{label?,items={...},selected?}`；bar 上的 switch chip 行 `.pk-strip[role=toolbar]`。 |
| `actions` | action 数组，`.pk-bar[role=toolbar]`；secondary 左，end 右，primary 最后位于角落。不是 node 公共 actions map。 |

| 对象 | 子字段逐项 |
| --- | --- |
| scope | `id`：事件 value / active 标识；`label`：显示文案；`group?`：连续分组标题；`mark?`：头像标记（相关 PickerItem mark 结构见上，scope 表自身没重复细列类型）；`icon?`：图标；`dot?`：状态点；`count?`：数量；`disabled?`：true 或原因，画 lock / tooltip、`.dis`，**仍发送 scope action**，不是自动阻断。 |
| tab | `id`：事件 value / active 标识；`label`：显示名；`count?`：数量（`.pk-tab .n`）。 |
| strip | `label?`：strip 引导标签 `.pk-strip-l`；`items`：chip 数组；`selected?`：哪枚 chip 被描边，配合 focus=strip；不是 items.on。 |
| strip item | `id`：事件 value；`label`：chip 文案；`on?`：勾选状态；`dot?`：点标记，原表未另给详细类型，不能凭同名字段假定与 PickerItem.dot 完全相同。 |
| action | `id`：act 值；`label?`：显示名，默认 id；`keys?`：keycap 数组，只显示，**Block keys 仍自管**；`primary?`：主按钮；`end?`：右端组；`danger?`：危险按钮视觉；`on?`：pressed toggle；`disabled?`：true 或原因，`.off` / tooltip，点击不发事件。 |

keys 含 esc / escape 的 action 同时决定 backdrop 与 head esc 发送的 act；存在该 action 时普通 head esc keycap 不重复显示。无 query 的 empty 状态把第一枚 keys 含 tab 的 action 提供为按钮；error 状态提供 id=retry 的 action。组件只发事件，不代替插件重试请求、清除 query、切 scope 或切 tab。

## 9. picker 事件完整矩阵

【文档 E】所有事件 id 都是 picker **node id**，item / value 才是业务 id；group 不发送事件。

| Gesture | 事件 |
| --- | --- |
| click row | `{ev="select",id,item}` |
| click 已 selected 行、再次 click 上次 click 的行，或 double-click | `{ev="activate",id,item}`；每次 double-click 只一次，disabled 永不 activate。 |
| click scope / narrow menu scope | `{ev="action",id,act="scope",value=<scope id>}` |
| click tab | action，act=tab，value=tab id |
| click strip chip | action，act=strip，value=chip id |
| click bar action | action，act=action id |
| click backdrop / head esc | action，act=escape action id，否则 close |
| confirm danger / Keep | action，act=confirm.act 或 confirm / cancel |
| empty Clear search | action，act=clear |
| empty / error 专属按钮 | action，act=该 action id |

键盘不是这张 pointer event 表的一部分。query、cursor、filtered order、selected、scope、tab、strip、Escape close、Enter activate 都需要 Block.key / state 实现。**detail 不是自动搜索入口**；若希望按 session / branch / cwd 搜索，调用方应把它们纳入自己的 searchable text 并计算过滤结果，只有 label 上的 UTF-16 hits 会绘制。Unicode emoji 等可能占两个 UTF-16 units；Luau 的 `#s` 是 bytes，不能直接充当 hits/cursor。

## 10. Spans：可组合的语义样式，不是任意 CSS

【文档 T / V】Span `{t,s?,href?,fx?}`；字符串等同无样式文字；t 为空不画。s 是空格分隔 token 集合，不是 CSS declaration，也不支持直接传 hex color、font-size 或任意 font-weight。href 是真实链接；fx 为 shimmer / pulse / none，其他按 none；effects 受 reduced motion 和隐藏 pane 暂停规则约束。

| token | 实际默认效果 |
| --- | --- |
| muted / dim | 分别 `--sf-c-muted`（默认 `--t3`）/ `--sf-c-dim`（默认 `--t4`）。 |
| strong | **font-weight:600 且 color:var(--t1)**；不是只加粗，也不保证继承状态色。 |
| em | italic。 |
| accent / success / warning / error / info | 对应 `--sf-c-*` 语义色；默认 accent-ink / ok / warn / bad / sf-info，随主题变。 |
| mono | **只设置 font-variant-numeric:tabular-nums，不切换 font-family**。surface 通常已是 terminal mono face；不可与 PickerItem.mono 混淆。 |
| num | tabular figures + `--sf-c-num`。 |
| code | inline code chip，`--sf-c-code`、chip-bg、细边与圆角。 |
| path | `--sf-c-path`；含 `/` 则目录拆为 `.dir` 使用 muted；text 节点 middle truncate 还支持目录优先缩短，但不能直接假定 item 的固定 ellipsis 也使用 text.truncate 算法。 |
| key | keycap；可识别 ctrl+r 等键名为平台字形；有空格的文案保留原文。不会绑定按键。 |
| link | link 色但不创建真实链接；真实链接需 href。 |
| ins / del | 插入色／删除色，del 还 strike-through。 |
| mark | tint 背景（`--sf-mark-bg`，缺省 accent 16%）；picker 搜索 mark 另有组件覆盖。 |
| typo | spelling-error-color 点状下划线。 |
| icon | Nerd glyph 图标度量：1.2em 宽、Nerd mono face、aria-hidden；下一段不以空白开头时加 gap。 |
| hide | display:none，但仍是文本内容的一部分。 |

program theme token 也可用，映射到语义 token，例如 toolTitle → strong、statusLinePath → path、syntaxNumber → num；不是全部 token 都是颜色（以 Bg 为后缀的 fill token 不用于文字着色）。

**未知 token 机制必须分两层说：**未知 token 不生成 `.sf-t-<unknown>` class；但 s 中首个非语义、非 Bg 结尾、只含字母数字 `_` `-` 的 token（包括未知名）会生成 inline `color:var(--sf-p-<token>, fallback)`。未知名 fallback 为 inherit，因此可在自有作用域的祖先设 `--sf-p-myTone`。不能据“unknown tokens dropped”笼统说自定义 token 完全无效；也不能据此说任何自定义 token 都得到 class 或 CSS 任意属性。无 raw colors。

### 字号、字重与组件覆盖风险

- 【文档 C / V】真正的 `font-size` / `font-family` / 任意字重需求应放自有 scoped CSS；默认 surface 字体 `var(--tv-font,var(--mono))`，字号 `--sf-fs`、行高 `--sf-lh`；这些 region metrics 是 Tern 写入的 read-only 值，不应通过乱改 grid metrics 调局部字号。
- 【文档 T / C】组合 `strong warning` 合法，但 token 顺序不等于 CSS cascade 优先级。strong 同时写 t1，不能承诺“调换字符串先后就能解决状态色优先级”；需要看实际 scoped selector / program inline color / CSS 覆盖。
- 【本机 CSS／实测】普通 picker label 13px / t1；cards label 13.5px / weight500；detail 12.5px / t3；`.pk-label .sf-t-dim` 被组件改成 t3，不能承诺它一定比 muted 更暗。搜索 mark 自身设 t1 / weight600，但渲染器保留内部 Span：本次 `strong warning` 命中部分的计算颜色仍为 warning，不能只看外层 mark 规则就判定状态色丢失。
- 上述数值是本机默认 CSS 声明，不是所有主题和 chat skin 下最终 computed style；需单独比较无命中／有命中、strong／无 strong、正常／选中／hover。

## 11. picker DOM hooks：按部件识别，不把内部类当协议

【文档 H / C】可靠入口是 `.sf-picker`、根 state classes、公共 data-id / data-role / data-tone，以及 region data-surface。所有 `pk-*` 都是内部结构，可做当前版本局部适配，但升级须重核。

| 部件 | 当前 documented hooks |
| --- | --- |
| root size / layout / preview | sz-md / sz-lg / sz-screen，lay-rows / lay-cards / lay-timeline / lay-tree，pv-side / pv-below / pv-none |
| width / content state | narrow / pv-below-auto / pv-hide / fold-esc / fold-keys / h0…h7；no-title / no-query / has-cur / st-loading / st-error |
| backdrop / sheet | pk-dim、pk-sheet.f-list / f-scopes / f-tabs / f-strip / f-preview |
| head | pk-head、pk-ic、pk-title .t / .sub、pk-search .q / .ph / .caret、pk-count、pk-esc、pk-scopebtn |
| scope | pk-scopes、pk-scope.on / .dis、pk-sgh、pk-ssep、pk-lock |
| tabs | pk-tabs.seg / .chips、pk-tab.on、pk-tab .n |
| row | pk-row.sel / .cur / .off / .grp / .arr-a / .arr-b、data-v / data-tone / data-node |
| lead / text / facts | pk-lead / pk-mark / pk-dot.corner / pk-node.n-* / pk-guides .pk-g / pk-chev / pk-label / pk-tags / pk-badge / pk-chip / pk-detail / pk-facts / pk-fact.c<i>.f-* / pk-meter / pk-cur / pk-gl / pk-gc |
| selection / headers / confirm | pk-selbar、pk-sticky、pk-colhead、pk-spacer.confirming、pk-confirm、pk-ct |
| states | pk-state.loading .pk-sk、pk-state.error .pk-err、pk-state.empty .pk-empty |
| preview | pk-pv、pk-pv-empty、pk-pv-slot |
| strip / bar | pk-strip、pk-strip-l、pk-schip、pk-bar、pk-btn.primary / .danger / .on / .off / .esc |
| search hit | `.sf-picker mark.sf-mark` |

插件样式是全窗口 global sheet，不自动 confined。应从 `[data-surface='plugin.<plugin>.<block>']` 或自有 `[data-role='kiku.…']` 开始，避免裸 `.pk-label`、`.sf-t-warning`、全局 font-size 影响其他 picker。palette dot 的 `--sf-p-*` 是上下文变量，缺省值需自备 fallback，不能假设插件天然拿到 omp program palette。颜色用 theme variables，不复制 hex。

## 12. 原始需求的字段映射建议（尚非完整落地）

【建议／推断】用 `layout="cards"` 保留两行：

| 需求 | 推荐字段 | 边界 |
| --- | --- | --- |
| 主标题按状态着色 | label 中标题 Span，按真实状态给 success / warning / error 等 token | row.tone 不自动等同标题色；idle 不加状态色，保持默认原色。主代理 GUI 实测 strong warning / strong error 可上色；命中时 mark 内层显式 Span 色仍保留（见核验记录）。 |
| 同行弱化 tab / branch / cwd | label 中追加独立 muted Spans（需要时显式分隔符） | 仍受 label 截断，不能承诺所有辅助字段在窄宽都可见；dim 在本机 picker 可能被覆盖成 t3。 |
| 下一行 session | detail = session 对应的 Spans／文本 | cards 才是单独下一行；不是自动搜索索引。 |
| 右侧 status | facts.status + columns 的 id=status、format=text | 单一 status fact 最贴合右侧一组；cards 多 facts 会纵向堆叠。高 priority 只能较晚隐藏，不能承诺永不隐藏。 |
| unknown / 不可确认值 | 对应显示值为空或不设置事实 key | 不捏造 working / idle / unknown 占位状态；注意 nil 会省略字段，保留空语义须按真实 view 数据约定处理。 |
| 已在使用 vs 光标选择 | current={active id}；selected=navigation id | 尾勾与 selection bar 分离，hover 再独立；不能只凭视觉底色判断 current。 |

窄宽时列隐藏受 priority 和剩余 label 宽度共同影响；status priority 再高也不是永远可见。unknown status 可留空，不会自动画出 “unknown”；在其他列仍显示时，状态空值不应误判为组件故障。搜索 hits 只标记 label，不会按 query 自动过滤 catalog。

### 窗口承载是独立问题

【文档 P / B】推荐 `return { main=ui.col({...}), layer=ui.col({ui.node("picker",props,preview_children)}) }`；region root 必须为 container，裸 layer=picker 不等于直接绘制这个 root。picker 自己是 sheet，absolute inset:0 覆盖整个 **block**；不需要再为了富文本套 overlay。放 main / lens 时覆盖的是其 container，并非自动变成全窗口 picker。layer 中 picker 使 main / dock `.sf-covered`、暂停底层动画；keys 仍由 block.key 管理。overlay 的 modal backdrop 本身不发关闭事件，而 picker backdrop 有 action，不能混淆。

【建议／授权边界】拥有原生富 UI 组件不等于已解决“从现有窗口打开到哪里”的产品设计。[Window API 的 new_block](https://docs.stencil.so/tern/reference/api-window.html#window-cx) 会创建／放置并 focus 一个 block，replace 还会替换当前 pane。不得为实现这份样式建议而静默创建或替换用户 pane；承载方案须独立确认，不能把另开 pane 的原型当作原始窗口选择器需求已经完成。

## 13. 本机核验（主代理提供）

以下为主代理提供的实际 GUI / tree / computed-style 观察，本文作者没有执行；样本内容是测试数据，不是实际 agent 状态源。

- Tern 0.9.5 私有原生 GUI 中，item 三槽 label / detail / value 已渲染；picker rows 版 label warning Span、detail、facts.status 也已渲染。
- `cx:pick` 额外 value / hint / tone 未显示，但选中回传 JSON 仍包含字段；这不表示原生 `tern.ui.node("picker")` 不支持富 UI。
- cards 行高 54px；detail 确实在第二行；右侧多个 facts 实际上下排列。
- `strong warning` 与 `strong error` label 在 GUI 中状态色有效；命中时 `mark.sf-mark` 包住 `.sf-t-strong.sf-t-warning`，mark 自身设 t1，但内层显式 warning Span 的 computed color 仍保留状态色。只有 `tone=error` 的 idle 样本标题仍为 t1 原色。固定 RGB 只属于本次本机计算结果，不作为主题规范。
- `current=idle` 与 `selected=working` 可分离：idle 尾勾，working selection 底色；hover 是独立状态。
- computed style 对照（测试区域带 `.sf-chat-reader`）：基础 picker CSS 中 cards label 13.5px / weight 500；detail 12.5px；fact 11.5px。当前 reader 中 label 实际 13.5px / 500 / sans / t1，detail 13px / 400（reader 覆盖基础 detail），fact 11.5px / mono（selection 状态还影响其颜色）。Span muted 未加自有 CSS 时随 label 为 13.5px / 500，不会自动缩字号。
- scoped CSS 可覆盖为 label 内 muted 11.5px / weight 400、detail 11px；主标题实际仍 13.5px / weight 600。主行、副文本、第二行的字号层级已实际区分。
- `query="Waiting"` 加 hits 不会过滤：5 行仍在；query/hits 只显示查询与 label 命中，过滤由插件负责。
- sheet 宽 420px：`.h1` 先隐藏较低 priority extra，status 保留 96px；360px：`.h1` 与 `.h0` 全部列隐藏，priority=1000 也不能保证 status 永远可见。
- unknown status fact 为空时不会画出 `unknown`，其他列正常显示；这不是状态空值 bug。

证据根目录：`/private/tmp/kiku-item-proof-f_wjufgh/`。

- 初始 tree / pick 回传：`01-pick-tree.json`、`02-item-tree.json`、`03-picker-tree.json`、`pick-answer.json`。
- cards JSON 位于证据根目录：`04-cards-default-tree.json`、`05-cards-hover-tree.json`、`06-cards-hits-tree.json`、`07-cards-scoped-tree.json`、`08-cards-width420-tree.json`、`09-cards-width360-tree.json`；对应原生 PNG 位于 `style-instance-9d6jbwhk/target/shots/tern/live/`。计算样式为根目录的 `10-default-computed.json`、`10-hits-computed.json`、`10-scoped-computed.json`；裁切截图为 `picker-cards-field-proof.png`。
- 二进制提取的基础 `omp-pickers.css`：`artifact://45:290298-290634`。基础 CSS 声明不等于所有 chat skin 下的最终样式；region 带 `.sf-chat-reader` 时可覆盖基础字号。

本次调查由主会话执行隔离原生 GUI 验证，文档整理子代理未运行验证；没有使用浏览器自动化。探针只注册到私有配置与私有 daemon，不重载用户窗口、不修改用户配置。调查开始后未继续修改功能、测试或既有原型；此前已写入的 idle 修复与单行 label 改动仍保留为未交付工作，不把本报告或样本渲染视为 Kiku Bar 迁移完成。

## 14. 窗口级接入核验

结论：富 picker 的展示能力与窗口级挂载能力是两件事。Tern 0.9.5 (2863c37) 的公开接口中，未找到把任意 `Node` / `BlockView` 直接挂到窗口、或给现有普通终端注入 `layer` 的入口。本轮私有 GUI 实验也没有验证出“不新增 pane、不改变原布局”的窗口级富 picker 路径。不能将另开 Block 的展示样本称为 Kiku Bar 完整接入。

### 接口依据

- [官方 picker](https://docs.stencil.so/tern/elements/lists.html#picker) 与 [overlay](https://docs.stencil.so/tern/elements/chrome.html#overlay) 放在 Block 的 `layer`；键盘仍由该 Block 的 `key` handler 处理。
- 来源需区分：[官网 Window API](https://docs.stencil.so/tern/reference/api-window.html) 列出 `new_block`、`canvas` 等入口；`pick` / `prompt` 的依据是本机二进制导出的 `WindowCx` 声明，官网这页及 Commands 指南没有列出它们。用户随后明确要求不使用官网未列出的 API，因此 `cx:pick` / `cx:prompt` 不再作为后续实施候选。`session:view` 读取可访问树，`session:surface` 读取 surface，`session:event` 发送事件；它们不是写入现有 pane layer 的 API。
- `cx.canvas` 创建持久 `tern.canvas` pane，且官方明确它不接收 keys、不支持 input/editor；不是可搜索的无 pane 弹窗替代品。
- 本机 SDK 证据：`/tmp/kiku-bar-layout-sdk.bHr9OX/tern.d.luau` 的 `CanvasCx`、`SessionCx`、`LayoutCx`、`WindowCx`。核对过的官方 examples 包括 canvas、review-queue、longrun，未发现直接窗口 popup 示例；这不代表未来版本或未公开接口绝不存在。

### 原生 GUI 实测

起点为同一 tab 内两个普通终端；所有载体均由私有插件 `mountproof.carrier` 创建，用户窗口与配置未改动。

| 场景 | 实际观察 | 接入结论 |
| --- | --- | --- |
| `new_block(..., "beside")` | 新增一个 plugin pane，布局从两个终端变为三个 pane；默认富 picker 能在新 Block 内绘制 | 证明 Block 展示可用，不是窗口弹窗 |
| picker 根设 `position:fixed`，再将它的 `.sf-layer` 也固定 | `dump` 给出全窗口 `[0,0,1498,1650]`，但截图看不到窗口中央的 sheet；点击行的几何坐标 `(439,854)` 没有产生 Block pointer event。该点在原载体区域 x=1135…1482 之外 | 几何越界不等于实际绘制、命中或窗口挂载；这两种 CSS 扩展均未成功。具体内部裁剪机制未追到源码，不能仅凭此断言所有 CSS 方案绝无可能 |
| 焦点在载体 Block | `type carrier_input` 到达 Block key handler；`commit "中文"` 以 paste 文本到达 | Block 输入路径可用；只验证了 ctl 模拟提交，不代表真实系统输入法全流程通过 |
| 显式聚焦原终端后输入 | 原终端收到 `source_input`，picker query 不变；未发送回车，之后用 Ctrl+U 清除 | 输入跟随 pane，不因 picker 根的固定定位自动获得窗口级键盘捕获 |
| `new_block(..., "tab", {focus=false})` | 新增 pane 和 tab，原焦点保留；可见树内没有 picker，截图仍是原终端 | 隐藏 tab 不能在当前窗口显示它的 layer |
| 停放载体 | carrier pane 仍存在且 parked；可见树中没有 picker | 不能靠停放载体保留弹层 |
| `new_block(..., "preview")` | 实际仍新增 pane，在来源右侧继续分屏并聚焦载体；不是独立窗口 overlay | `preview` 不能解释为无 pane 弹窗。此阶段保留 fixed CSS，tree 有 picker 节点但截图仍没有窗口中央 sheet |
| Esc 取消与关闭载体 | 探针关闭自己创建的 pane，再恢复先前 snapshot 和焦点；四次 restore 返回 true，取消后原两个 pane ID、布局、焦点一致，最终 pane 集合与布局也一致 | 当前无并发操作场景能恢复，不代表打开期间没有布局变化，也不证明生产级并发恢复安全 |

`layout:restore` 的公开契约在 pane 集合不一致时拒绝恢复。本轮没有同时创建／关闭其他 pane、用户拖动布局、远程断连、插件重载等竞态，不能把这次取消成功推广成可靠的生产生命周期实现。由于没有得到符合目标的窗口级承载，未继续实现或验收真实候选确认跳转；上面的输入与取消只属于私有能力探针。

### 证据与验证范围

- 根目录：`/private/tmp/kiku-window-mount-uv4pl03v/`。
- 汇总：`results.json`；样本插件与脚本：`plugin/`、`proof.py`、`fixed.css`、`fixed-region.css`。
- 覆盖与输入：`01-block-default-*`、`02-picker-fixed-*`、`03-region-fixed-*`、`04-outside-pointer-*`、`06-origin-focus-*`；对应截图在 `instance-bd4n60mj/target/shots/tern/live/`。
- 生命周期：`07-after-cancel-*`、`08-hidden-carrier-*`、`09-parked-carrier-*`、`10-preview-carrier-*`、`11-final-*`、`12-lifecycle-baseline-*`；对应截图在 `instance-v6m65stb/target/shots/tern/live/`。
- 探针先遇到 ctl selector 多余引号的用法错误，已修正。取消阶段的首个等待只轮询磁盘，未观察到 timer 及时推进而超时；后续原生控制调用后记录了关闭／恢复成功。修正为用 `inspect` 原生调用推进并同时检查恢复结果，且每次打开清除上一轮信号，随后剩余生命周期场景执行完成。未把这两个探针失败算成产品失败或隐去。
- 私有实例均由隔离驱动关闭；未使用浏览器自动化，没有重载用户插件、安装探针或修改正式实现。此前未完成的 Bar 改动保持原样。

### 对实施的约束

若继续坚持“完整原型 + 从任意 pane 唤出 + 不新增 pane／不改变布局”，当前缺口是公开的窗口级富 UI 接口，或原生 `cx:pick` 的富字段扩展，而不是 list/item/picker 的字段不足。若改为独立 Block 承载，属于产品交互与生命周期的实质变化，需另行确认；不得静默换成侧栏、新 tab、分屏或 PiP，也不得把 CSS 定位实验当作已验证的等价替代。

## 15. 仅使用官网明确列出的 API

用户最新约束：不使用官网文档未列出的 API。后续方案以本节为准；本机类型声明、二进制符号或曾经运行成功不能替代官网契约。`cx:pick`、`cx:prompt` 排除；历史探针用到的 `cx.layout:park` / `unpark` 也不作为新方案入口，因为当前官网 `LayoutCx` 未列出这两个方法。本节为文档调查，没有修改正式功能、调用用户窗口或新增原生实测。

### 已文档化的浮层候选

| 入口与官网来源 | 能提供什么 | 承载及输入边界 |
| --- | --- | --- |
| [`tern.ui.node("overlay", props, children)`](https://docs.stencil.so/tern/elements/chrome.html#overlay) | 任意子节点组成的玻璃浮层；居中／顶部／底部／锚定节点或 caret；sm、md、lg、full；可加 modal 遮罩 | 放在 Block view 的 `layer`。`full` 填满 layer，不是整个 Tern 窗口。键由 Block.key 处理；modal 遮罩只拦截该 view 的指针，不发关闭事件。通过 view 状态移除节点关闭 |
| [`tern.ui.node("picker", props, preview_children)`](https://docs.stencil.so/tern/elements/lists.html#picker) | 完整富选择器：搜索头、Spans、cards 第二行、右侧 facts、预览和操作栏 | 文档明确放在 Block.layer，覆盖所属 Block；query 是显示值，不是真实 input，过滤、键盘导航、确认／取消由插件管理。无需再套 overlay |
| [`cx.layout:float(pane, over?, corner?, reveal?)`](https://docs.stencil.so/tern/reference/api-window.html#layout-cx) | 把指定的已有 pane 变成依附 owner pane 的原生 PiP 浮动窗格；corner 为 tl/tr/bl/br。`dock(pane, target?, dir?, reveal?)` 回到分屏 | 是已文档化的插件 SDK 方法，float 本身不新建 pane，但自定义 Kiku Bar 内容需要先拥有一个专用 Block pane。它操作 pane 布局，不接受 Node，不承诺窗口居中 modal，也不提供宽高参数 |
| [`cx:toast(level, text, sub?)` / `tern.ui.node("toast", ...)`](https://docs.stencil.so/tern/elements/chrome.html#toast) | 真正显示在窗口 toast layer 的通知，节点展示位于 body 而非其 surface 中 | 短暂通知；toast node 的 children 被忽略、没有 events，不能作为交互列表或搜索窗 |

Block 的 `view` 返回 `main/dock/layer`，各区域的归属和键盘条件见 [Blocks：Regions](https://docs.stencil.so/tern/guides/blocks.html#regions-node-ids-and-keys)、[Keys and paste](https://docs.stencil.so/tern/guides/blocks.html#keys-and-paste)。`overlay` / `picker` 本身不创建 pane，但只有已经拥有 Block 的情况下才能直接向它的 layer 写入内容；这不等于能向任意现存终端写 layer。

### 相关入口，不等于通用窗口弹窗

- [`cx:new_block(kind, args?, how?, reveal?)`](https://docs.stencil.so/tern/reference/api-window.html#window-cx) 创建专用插件 pane。官网 Window API 的签名包含 reveal，Commands 指南的简写未包含；按官方约定以 API Reference 为准。`preview` 是 placement 值，不是窗口 overlay 契约。
- [`cx.canvas:open/set`](https://docs.stencil.so/tern/reference/api-window.html#canvas-cx) 可从窗口插件提供 Node 树，但创建持久 `tern.canvas` pane。官网明确不接收 keys，拒绝 input/editor，只有 action 事件送给 owner，因此不适合 Kiku Bar 搜索输入。
- [PiP scripts](https://docs.stencil.so/tern/scripts/pip.html) 公开了 `pip float/focus/expand/resize/dock/stash/unstash` 等控制命令。它们属于 scripts / `tern ctl`，不能写成不存在的插件 `cx` 方法；`pip new` 创建的是 browser card。脚本能力与插件 SDK 能力需分别说明，不能靠脚本列表承诺 `cx.layout:float` 有 resize/居中参数。
- [内建 PiP 动作](https://docs.stencil.so/tern/reference/actions.html#picture-in-picture) 和 palette、peek 等原生 UI 动作可唤出已有界面，不是自定义富 picker 内容的注册入口。
- [Surface Protocol 的 screen mode](https://docs.stencil.so/tern/protocol/surfaces.html#modes) 与 [regions](https://docs.stencil.so/tern/protocol/surfaces.html#regions) 可覆盖程序自己的 pane，不是 window-level 挂载；screen-over-inline 也仍在同一 pane 内。`tern.pane.write` 是向程序输入 pty 文本，不是往终端输出中注入 surface 的接口。
- [专用控件](https://docs.stencil.so/tern/print.html#checklist) 的 checklist hud 有 popover，[prefs](https://docs.stencil.so/tern/print.html#prefs) 的 choice 有菜单、子 picker 可显示为设置页内卡片。这些是特定控件内部弹出层，不能用其存在证明任意窗口浮层能力。

### 对 Kiku Bar 的可选路线

1. **所属 Block 内浮层**：富 `picker` 或 `overlay + list/item`，展示与事件契约完整，但必须有合法的 Block 承载，不等价于从任意普通终端直接挂窗口弹窗。
2. **原生浮动窗格**：`new_block` 创建专用 Kiku Bar Block，`layout:float` 浮到来源 pane 上；内容仍由该 Block 渲染富 picker。焦点与关闭可使用文档化的 `layout:focus/close`，但具体跨 host/window 状态传递及关闭竞态尚未做完整方案验收。该路线在文档层面可组合，不代表 Kiku Bar 端到端已实现或与原型窗口级交互等价。
3. **严格保持原窗口级命令弹窗交互**：在本次查阅的官网整本手册与 API Reference 中，未找到“不新增 pane、可挂任意富 UI、可接管搜索输入”的通用窗口入口。toast 是窗口级例外，但没有所需交互能力。

本轮只确定候选与边界，没有默认选择 PiP、删除既有 `cx:pick` 实现或新增功能。若继续实施，必须先明确是否接受专用浮动 pane；不能把“仅文档化 API”的约束解释成用户已经接受了新的交互形态。

## 16. `cx:pick` 的 HTML 字符串与源码证据

用户追问 `label` / `detail` 能否传 HTML 标签，并要求查看实现源码。本轮将“类型声明”“编译产物”“原生观察”分开核对，没有修改正式实现，也没有再次调用这个未被官网列出的 API。

### 已证实的显示行为

复用已有隔离原生捕获 `/private/tmp/kiku-picker-capability-2j37evoh/before-tree.json:1138-1161`。它包含 `.ck-item.tn-pk-item` 下的实际节点；下列为 UI 树节选，不是 Tern 实现源码：

```json
{
  "tag": "span",
  "class": "ck-label",
  "text": "<span>Beta</span>",
  "children": [
    {
      "tag": "span",
      "class": "ck-sub",
      "text": "<b>metadata</b>"
    }
  ]
}
```

两个字段中的标签都保留在文本值中；没有因字符串内容生成额外的 `span` 或 `b` 元素。因而这组样本证明它们按文字呈现，不是把输入当 HTML 富文本解析。不能利用 HTML 标签把标题拆成不同颜色／字号的片段。

“按文字显示”不等于 UI 完全不加工：同目录 `filtered-tree.json:1056-1086` 显示，原生搜索命中的 `Gamma` 被组件包进 `mark` 节点，而 detail 仍是 `.ck-sub`。字体、颜色、省略与换行效果还由组件样式决定。未测试 HTML entities 的处理，亦没有据此对任意输入安全性作全面结论。

该早期探针的插件路径文件还在，但所指 `/private/tmp/kiku-bar-layout-sdk.bHr9OX/probe/` 已为空；因此这里引用的是保留的原生输出证据，不声称已经复核完整输入源码或本轮重跑过探针。

### 实现源码仍未取得

- 本机 `/Users/joson/.local/bin/tern` 与 `/Applications/Tern.app/Contents/MacOS/tern` 经 `file` 确认为 arm64 Mach-O 编译产物；已查应用资源未发现独立可读的 picker 实现源码／JS。
- `nm -gU` 没有输出已定义外部符号；普通 `nm` 只见系统导入及 executable header，没有可定位的 picker 实现符号。没有进行反汇编，也没有从机器码恢复源码。
- 已有二进制字符串结果能找到 `tn-pick`、`tn-pk-item`、`ck-sub` 等字面量及 CSS，但未得到可证明 label/detail 赋值路径的函数体。CSS 只能证明样式规则，不能证明使用 `textContent`、`innerHTML` 或某个 escape 函数。
- [官方 SDK 仓库](https://github.com/stencil-hq/tern-sdk) 与其中的 [插件类型声明](https://raw.githubusercontent.com/stencil-hq/tern-sdk/main/plugins/tern.d.luau) 提供 API 类型及示例，不是本轮所需的 Tern 桌面 picker renderer 实现。

结论限定为：**现有原生证据证明 label/detail 的 HTML 标签按字面文本显示；具体内部 setter／转义函数尚未取得源码依据。** 不再将类型为 `string` 本身当作不解析 HTML 的证明，也不把 UI 树伪称为实现源码。

## 17. 四语言 TSP SDK 的能力与承载范围

用户指定 [SDKs](https://docs.stencil.so/tern/protocol/sdks.html) 页面。本节只核对官方文档与官方 TypeScript SDK README，没有安装 SDK、运行示例、改变当前 OMP pane 或修改功能代码。官网当前内容与仓库 `main` 不等于本机 Tern 0.9.5 的全部能力已经实测。

### 它是什么

Rust `tern-sdk`、Python `tern-sdk`、Go `github.com/stencil-hq/tern-sdk/go/tern`、TypeScript `@stencil-hq/tern` 是同一 TSP 协议的客户端库。它们让 pane 内程序通过自己的 PTY 输出节点树，由 Tern 布局、绘制与动画；不属于 WindowCx 窗口管理 API。[协议总览](https://docs.stencil.so/tern/protocol/index.html) 明确说明，插件的 blocks/lenses 已由 Tern 代为发送 TSP，插件只需返回 view。

### 文档明确支持的能力

- **富 UI 与自定义结构**：[同一元素词汇表](https://docs.stencil.so/tern/elements/index.html) 包括 card、Markdown、code/diff、table/tree、image、list/item/picker、input/editor、progress/chart、overlay 等。独立程序与插件使用相同的节点，而非受 `cx:pick` 的 label/detail 两字符串槽限制。
- **受限 HTML 与样式**：[`el`](https://docs.stencil.so/tern/elements/el.html) 可显式创建允许的 div/span/button/table 等元素、嵌套 children、设置自有 class；配合 CSS 可给标题、副标题和状态分别设置样式。`text` 仍是纯文本，不接受 HTML 字符串作为子树。允许的 tags/attrs 有白名单，不能把它当任意网页运行环境。
- **事件与状态**：[SDK 总览](https://docs.stencil.so/tern/protocol/sdks.html) 说明键盘、粘贴、节点事件路由由 SDK 处理；[TypeScript README](https://github.com/stencil-hq/tern-sdk/blob/main/typescript/README.md#handlers) 列出 onClick、onChange、onSelect、onEdit 等处理器。业务状态、筛选和按键逻辑仍由程序拥有，不能把“有 picker”理解成无需维护交互状态。
- **动态更新**：SDK 比较整棵 view 并发送差异；后缀增长文本使用 append，节点 id 由 key/位置派生，credits 限制未确认帧并合并等待期间的 render。[SDK 总览](https://docs.stencil.so/tern/protocol/sdks.html#what-they-do-for-you)
- **CLI 辅助与退出处理**：print（Python 为 show）输出保留在 scrollback 的静态 flow view；ask 返回提交动作和表单 values；SDK 处理握手、终端 raw mode、关闭及输入排空。TypeScript 的 print 在非 TSP 环境可输出 plain/fallback；ask 返回 unsupported，由程序提供自己的询问方式，不能声称所有交互 UI 自动完整降级。[TypeScript README](https://github.com/stencil-hq/tern-sdk/blob/main/typescript/README.md#helpers)
- **远程与调试**：TSP 随 PTY 输出带内传输，支持 SSH 与 Tern session daemon；`TERN_TSP_RECORD` 可记录 JSONL 供 surface-play 回放。具体能力需通过握手判断。[协议总览](https://docs.stencil.so/tern/protocol/index.html)、[SDK 总览](https://docs.stencil.so/tern/protocol/sdks.html)

TypeScript 的 TSX 使用 SDK 自己的 JSX runtime：小写元素是 TSP kinds，`<text>` 内的 `<span s="…">` 构造 styled spans，`html.*` 构造 `el`。它不是 React DOM；onClick 是运行程序中的 SDK 事件处理器，不是允许向 `el.attrs` 写 onclick。[TypeScript README](https://github.com/stencil-hq/tern-sdk/blob/main/typescript/README.md#tsx)、[el attributes](https://docs.stencil.so/tern/elements/el.html#attributes)

### 显示在哪里

[Surfaces](https://docs.stencil.so/tern/protocol/surfaces.html) 定义三个模式，均属于程序所在 pane：

| 模式 | 位置及用途 |
| --- | --- |
| flow | 命令输出中的富表格、表单、进度；关闭后可留在 scrollback |
| inline | 程序会话界面；存活时占用 pane，关闭后恢复底层终端内容 |
| screen | 覆盖整个 pane；可暂盖 inline，关闭后原 inline 保持状态恢复 |

surface 有 main、底部固定的 dock、浮层 layer。这里的 screen/full-screen 是整个 pane，不是整个 Tern 窗口。

还有明确的样式边界：[TSP stylesheets](https://docs.stencil.so/tern/protocol/theme.html#stylesheets) 仅作用于自身 surface 的 main/dock/layer 内部，不能触及窗口 chrome、其他 pane 或其他 surface；`position: fixed` 与 `url()` 声明被丢弃并报告。此规则针对程序的 TSP stylesheet，不能与此前插件全局 CSS 的实测混为一谈。

### 对当前 Kiku Bar 的意义

- **呈现能力足够丰富**：可以通过独立节点表达标题、副标题、session、状态，不必把所有内容塞进 `cx:pick.label`。这些组件并非四语言 SDK 独有，Luau 插件的 view 也使用同一词汇表。
- **不必因使用 TSP 而新增 pane**：当前 pane 内的程序可以主动渲染自己的 surface，或在自己的 inline 上打开 screen。前提是该程序接入并协调输入、事件和 surface 生命周期。
- **不能据此承诺窗口插件可注入现有 OMP 界面**：仅添加 Python/TypeScript SDK 不会让 Kiku 窗口插件获得任意 pane 的 UI setter，也不会自动提供跨 pane 的窗口浮层。若走“在现有 OMP pane 内显示”路线，需要 OMP 自身支持该 view 或提供协作入口；本轮没有调查 OMP 是否已有这样的扩展入口。

## 18. 单行 label 与合并 detail 的原型、原生验证

用户允许以 `cx:pick` 作为“官网明确列出 API”约束的例外，继续先做原型；最新要求取代旧两行稿：label 单行省略，session 与状态放入 detail，保留 current 灰底、hover 暖底与左侧内条。不修改正式实现。

### 字段与降级

- `label = pane.title · tab.title · branch · cwd basename`，不插入换行。
- `detail = status · session name`，unknown 不显示；状态前置，右侧保留宽度，超长 session 在尾部省略。
- 原生结构仍是 `.ck-label` 文本加其内部 `.ck-sub` 文本，没有新增第三个内容元素。session 移入 detail 后不参与原生 label 搜索。
- detail 内没有 session 独立节点，当前结构不能靠 CSS 按剩余空间独立隐藏整段 session。本稿不承诺此行为，也不插入 HTML 或特殊空格伪造分栏。

### 原生观察

使用现有 `tests/native_window.py` 启动私有 GUI、daemon、配置和临时插件，未连接用户真实窗口。证据目录为 `/private/tmp/kiku-two-slot-native-lzgo255j/`；最终已关闭私有 GUI 与 daemon，退出前 state 的 picker 为 null。

- `06-final-css.json`：候选样式 17 条规则，CSS errors 为空。
- `06-final-dump.json`：实际 viewport 为 1200 × 936，picker rect 为 `[80, 200, 1040, 536]`，窗口中心对齐。
- `06-final-tree.json` 与 `single-line-final.png`：八项 label 均为 22px 高的单行；第一项 current 灰底、第二项真实 pointer hover 暖底且有 2px 左内条，对勾不显示。
- `07-final-narrow-dump.json` 与 `single-line-final-400.png`：在同一私有窗口临时约束 picker 为 400px 宽，detail 为 128px；长 label 与 session 尾部均显示省略号，working、waiting、idle、error、parked 保持完整。
- 之前请求窗口缩到 500px，实测 viewport 最小仍为 720px；因此 400px 场景是 CSS 约束组件宽度，不声称实际窗口宽度为 400px。
- 本机二进制内置 CSS 的 `.ck-item[aria-selected='true']::before` 使用 `var(--grad)`。仅覆写背景与 box-shadow 会留下原生渐变色条；候选样式显式隐藏该伪元素，改由暖色 inset 内条表达 hover。
- current 来自 `.tn-pk-check`，导航选中来自 `aria-selected`，二者分开；将现有 current 标记铺成灰色底层，隐藏其 svg，不依赖不支持的 `:has()`。

### 交付物与限制

- `style-preview.html` / `style-preview.png`：可交互 HTML 原型及其浏览器渲染图。
- `style-native.png` / `style-native-narrow.png`：上述 Tern 原生截图按 picker rect 裁切，未重绘；原始全窗口截图及 UI 树保留在证据目录。
- 原生探针日志曾出现 `command open exceeded 50 ms`，picker 仍被绘制；不能把出现界面当作该次命令正常完成，也未定位或宣称解决超限原因。本轮只验证静态字段布局与 pointer hover，不作为正式命令稳定性、实时 Agent 状态或完整导航回归验收。
- HTML 与 Tern 的输入框、页脚、图标和字体栅格化仍可能不同；以原生截图为真实显示依据，不承诺像素完全一致。
- 原生 `.tn-pk` 无插件身份标记，候选全局 CSS 若正式启用会影响其他插件的 `cx:pick`；当前只在隔离实例启用。


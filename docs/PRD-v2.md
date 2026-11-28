# Tachi v2.0 产品需求文档（PRD）

> **状态**：Draft v2.0（已完成产品对齐）  
> **适用范围**：`eacc-panel`（Tachi macOS 原生应用为主体）、`eacc-screen`（可选副屏投影）  
> **核心定位**：面向重度 Vibe Coder 的 **编程陪伴型可委任助手（Coding Companion & Delegation Co-pilot）**

---

## 1. 产品愿景与核心定位

### 1.1 一句话定位
**让你留在 Vibe Coding 的心流里，把主线思考与验收之外的一切杂务委任给 Tachi。**

### 1.2 核心洞察
重度 AI 编程用户往往同时运行 2–5 个 Coding Agent 会话（Claude Code / Claude app、Codex / ChatGPT app、agy CLI / Antigravity app、OpenCode 等）。在理想状态下，人只需要投入两件事：
1. **定义意图与方向（Intent & Taste）**
2. **审核与感受产出（Review & Vibe Check）**

但现实中，人的心流会不断被「非核心编码杂务」打断：频繁切窗检查 Agent 是否卡住、等审批或报错死循环；中途冒出支线想法怕忘又不想切去建任务；需要查文档/看报错日志但不想污染当前对话上下文；盯构建/CI 状态；写完代码后的跑测试、写 Commit/PR 描述、核对花费与额度；以及各种系统通知打扰。

Tachi v2.0 的核心跃迁是：**从「会表达情绪的被动监控面板（Passive Observer）」，进化为「克制守望 + 随时接活的桌面编程副驾（Calm Sentinel & Delegatable Co-pilot）」**。

### 1.3 五条不可妥协的设计原则
1. **Local-First & Zero-Key by Default（本地优先、默认零 Key）**：委任执行优先调度用户本机已登录的 CLI 工具链（`claude` / `codex` / `agy` 等），零额外账号与 API Key 配置，复用现有订阅与 MCP/权限体系；任务历史、收件箱与记忆默认 100% 存储在本地 `~/.eacc/`，绝不上云。
2. **Calm Sentinel（克制守望、分级打断）**：平时隐形于桌面，依靠浮宠姿态/微表情/角标传递全局状态；绝不话痨，绝不反客为主；只在真正需要人类决策或出现异常风险时轻打断。
3. **Safe by Default（分级自治、零污染主工作区）**：只读调研/监控类任务全自动执行；凡涉及代码修改默认在独立 `git worktree` 中完成，绝不直接污染用户正在编辑的工作区；`commit / push / 发 PR / 删文件` 等不可逆或外部副作用操作默认仅生成草稿，由人在收件箱一键确认。
4. **Meta-Companion Above Engines（凌驾于单一工具之上）**：不绑定任何一家厂商，作为跨引擎的统一元伴侣，一等公民支持 **Claude Code & Claude app**、**Codex & ChatGPT app**、**agy CLI & Antigravity app**，并兼容 OpenCode、Pencil。
5. **Desktop Native Closed-Loop（桌面原生闭环）**：所有高频工作流（守望、委任、验收、专注护盾、预算账本）均在 macOS 原生端闭环；Web 版 `eacc-screen` 退居可选的第二屏氛围投影。

---

## 2. 现状基线（v1.3 As-Is）与核心缺口

### 2.1 当前已具备的能力
- **三端形态**：macOS 顶栏字符微表情 + 状态弹窗（`Views.swift`）、无框透明桌面浮宠 + 悬停会话气泡（`FloatingPetWindow.swift`）、Web 副屏电子祭坛（`eacc-screen`）。
- **底层感知**：本地零配置追踪 5 类会话（Claude Code、Claude Design、Codex、OpenCode、Pencil），推导 4 档粗粒度状态（`working / waiting_for_input / idle / completed`）；基于 JSONL 本地去重计算 Claude Code 花费（`ClaudeUsageMonitor.swift`）；通过 `codex app-server` 获取 Codex 5h/7d 配额与重置次数（`CodexRateLimit.swift`）。
- **视觉资产与统一术语**：已完成 4 套主题体系与 Contrast Grounding（`CONTEXT.md`），以及定宽无抖动菜单栏微表情和随并发数加速的浮宠动效。
- **沉睡资产**：仓库内存在 `AgentCore.swift` / `AgentTools.swift`（完整工具调用循环与历史压缩骨架），但目前未接入 UI，也缺少委任与开发工作流工具。

### 2.2 与目标定位的关键落差
| 维度 | 当前状态（v1.3） | 目标状态（v2.0） |
| :--- | :--- | :--- |
| **监控粒度** | 仅展示初始 Prompt 与粗粒度状态，无法分辨「等审批 / 提问题 / 报错死循环」 | 语义级阻塞识别 + 一句话「此刻发生了什么」实时摘要 |
| **任务生命周期** | 完成后 5 分钟自动从浮宠气泡消失，无交付摘要 | 持久化「待验收收件箱（Completed Inbox）」，带 diff/结论/成本，手动划掉 |
| **委任能力** | 零入口（浮宠只能看列表、刷新、跳转） | 全局快捷键指令条（`⌥Space`）+ 浮宠点击/拖拽投喂 + 5 大委任技能 |
| **工具覆盖** | 覆盖 Claude / Codex / OpenCode / Pencil，缺失 Antigravity | 补齐 `agy CLI & Antigravity app` 感知与派活，覆盖三大主力生态 |
| **心流保护** | 专注钟与白噪音孤立在 Web 副屏；桌面完成音效无法静音或分级 | 桌面原生专注钟/白噪音 + macOS Focus 联动 + 分级打断与批量汇报 |
| **成本与额度** | 被动看数；仅算 Claude 费用；原有 80% 告警绑定废弃数据源未生效 | 全工具账本 + 异常烧钱熔断 + Codex 低配额/Reset 过期主动提醒 |
| **既有硬伤** | 面板刷新按钮空转、`0% util` 残留、Bridge 双算 Claude 用量、JSONL 每分钟全量重扫、`lsof` 阻塞主线程、Codex 外网接口每 15s 无缓存请求、浮宠位置不持久化且无显隐开关 | 在 Phase 0 彻底清理修复，夯实常驻应用基础体验 |

---

## 3. 产品形态与信息架构（Surface Architecture）

Tachi v2.0 确立**「三层桌面载体 + 一块可选副屏」**的清晰职责边界：

### 3.1 菜单栏（Menu Bar Extra）— 全局脉搏与控制台
- **顶栏常驻显示**：
  - 保留定宽 Persona 微表情 + 紧凑状态尾标（如活跃会话数 `·3`）。
  - 新增**阻塞状态提示点**（当有会话等待审批/连错时显示醒目状态点）与**专注态剩余时间**（开启 Flow Shield 时可选显示）。
- **点击展开弹窗（控制中心）**：
  - **顶部操作栏**：全局状态标题、专注/心流护盾快捷开关、快速呼出委任框按钮、真实有效的全局刷新、皮肤切换。
  - **核心卡片区**：
    1. **伴侣状态 & 待处理摘要卡**：移除废弃的 `0% util`，改为展示「运行中 / 阻塞 / 待验收」三联计数与今日总花费。
    2. **消费与额度账本卡**：Claude Code 本地消费卡、Codex 额度与重置卡（后续扩展全工具汇总与预算进度条）。
  - **底部控制条**：桌面浮宠显隐开关、静音/通知策略切换、设置入口（开机自启 `SMAppService`、快捷键、默认委任引擎、外网查询隐私开关、预算阈值）。

### 3.2 桌面悬浮伴侣（Floating Companion）— 情感锚点与轻交互中心
- **情绪与状态视觉语言**（延续 `CONTEXT.md` 术语与 Contrast Grounding 规范）：
  - 在既有 5 档 Mood（`feasting / alert / expecting / dozing / sleeping`）基础上，增加两个叠加态：
    - **阻塞警戒态（Needs Attention）**：轻微脉冲光晕 + 琥珀/红色小角标，直观提示“有 Agent 卡住等你拍板或报错了”。
    - **待验收角标（Inbox Count）**：宠物角落展示未验收交付数量，克制提醒不弹窗。
  - 补齐 4 套主题/人格选择（恢复菜单中的 `amber` / Folded Signal），并记住用户拖拽后的坐标与所在显示器；支持随时在菜单栏一键隐藏/呼出。
- **悬停毛玻璃气泡（Live & Inbox 双区）**：
  - **第一区 · 需要关注（置顶）**：所有处于 `blocked_approval / blocked_question / error_loop` 的会话，每条显示「项目 + 引擎标签 + 阻塞原因一句话 + 一键跳转/处理」。
  - **第二区 · 运行中（Live）**：当前活跃的主线会话与 Tachi 后台委任任务，显示当前信号与一句话进度摘要。
  - **第三区 · 待验收收件箱（Completed Inbox）**：已完成的外部会话与委任交付，不再 5 分钟自动消失；展示核心结论/改动文件数/本次成本，支持「查看详情 / 跳转 / 一键确认草稿 / 标记已阅（Dismiss）」。
- **直接交互**：
  - **单击浮宠**：呼出委任输入条（默认锚定当前活跃项目）。
  - **拖拽投喂（Drop Slot）**：支持把报错截图、日志文件、文本片段、URL、代码文件/目录直接拖到浮宠身上，自动携带附件上下文唤起委任输入条。
  - **右键菜单**：切换皮肤、切换专注护盾、隐藏浮宠、静音开关。

### 3.3 全局委任指令条（Quick Delegate Bar）— 零切窗发号施令
- **唤起方式**：全局快捷键（默认 `⌥Space`，可自定义）或单击浮宠，在屏幕中央偏上（或浮宠上方）极速弹出（目标 `< 100ms`），按下 `Esc` 或回车提交后立即消失，**不改变当前窗口层级与编辑焦点的心流体验**。
- **界面构成（极简一行 + 可选上下文药丸）**：
  - **顶部上下文条（自动填充，可键盘切换）**：
    - `@项目名`（自动嗅探当前最活跃会话的 `cwd`，可下拉/输入切换最近项目或设为通用/无项目）；
    - `引擎标签`（`Auto / Claude / Codex / agy`，默认按任务类型智能路由或遵循用户偏好）；
    - `附件标签`（拖拽投喂的图片/文件/URL 或一键附带剪贴板）。
  - **主输入框**：自然语言直接输入委任内容（如 *“帮我查下 macOS 15 公证为什么报 code=3”*、*“记一下回头把设置页的暗色边框调淡，后台顺便开个 worktree 修掉”*、*“给刚才的改动跑下 test 并写好 PR 描述”*）。
  - **快捷意图前缀 / Slash 指令（可选加速）**：如 `/research`、`/todo`、`/dispatch`、`/pr`、`/watch`、`/focus`。

### 3.4 副屏氛围投影（`eacc-screen`）— 聚焦延伸
- 定位收敛为 **Tachi 的可选第二屏全屏氛围投影**，通过本地 WebSocket 实时镜像：
  - 统一主题与皮肤；
  - 真实滑动窗口 `tokensPerSecond` 与粒子强度联动；
  - 全工具活跃会话、阻塞警示与专注倒计时；
  - 补齐 6 档里程碑动效。
- 剥离或隐藏与主定位无关的实验性 `MarketRite`（算力市场）入口，避免产品心智分散。

---

## 4. 核心功能需求规格（Functional Requirements）

### 4.1 统一生态感知与主动哨兵（Active Sentinel）
1. **一等公民生态覆盖**：
   - **Claude Code & Claude app**：延续 JSONL 转录 + `~/.claude/sessions` 进程注册表；完善对 Desktop app 会话识别。
   - **Codex & ChatGPT app**：延续 `~/.codex/sessions` + `session_index.jsonl` + `app-server` 配额查询。
   - **agy CLI & Antigravity app（新增）**：新增 `AntigravitySessionProvider`，从本地 Antigravity 会话状态/目录读取活跃任务、状态与标题，并支持点击跳转回 Antigravity 窗口或宿主终端。
   - **OpenCode & Pencil**：保持既有支持，统一抽象公共 JSONL / 文本清理 / Trace 状态机逻辑。
2. **语义级状态与阻塞检测**：
   - 细化会话状态枚举，在 `working / waiting_for_input / idle / completed` 基础上增加明确的阻塞原因分类（`SessionAttentionReason`）：
     - `approvalNeeded`：最后事件为工具调用等待授权或长时间未产生 `tool_result`；
     - `questionAsked`：助手最后一条消息以明确提问/选项收尾且进入等待态；
     - `errorLoop`：近期连续出现多次构建/测试/工具失败且未收敛；
     - `readyForReview`：任务自然收尾并产出了有效变更/结论。
   - **一句话实时摘要（Live Status Line）**：
     - 优先使用**零成本本地规则解析**（从最近几条 assistant/tool_use 事件提取当前在改哪个文件、跑什么命令、卡在什么错误）；
     - 当本机配置了轻量 API 凭证且用户开启增强时，可异步调用轻量模型生成更自然的一句话摘要（绝不阻塞主流程）。
3. **精准回跳（Smart Jump）**：
   - 将 `SessionLauncher` 的进程扫描全面异步化（禁止在 `@MainActor` 执行 `lsof`）。
   - 支持按 PID → 宿主终端/App 精准激活，并探索针对 iTerm2 / Terminal / Antigravity / Claude / Codex 窗口的按项目标题定位，减少切到 App 后还要在十几个 Tab 里找窗口的摩擦。

### 4.2 本地优先委任执行引擎（Delegation Runtime）
1. **统一执行器抽象（`DelegationRunner`）**：
   - 屏蔽不同本地 CLI 的调用差异，支持非交互后台执行与流式进度回传：
     - `ClaudeCodeRunner`（调用本机已登录 `claude` CLI）
     - `CodexRunner`（调用本机已登录 `codex` CLI）
     - `AntigravityRunner`（调用本机已登录 `agy` CLI）
     - `LightweightAPIRunner`（复用并重构现有 `AgentCore`，仅作为可选的秒级纯文本摘要/路由/轻量调研加速通道）
   - 启动时自动探测本机可用 CLI 与登录状态，在设置中直观展示可用引擎，**无需填写任何 API Key 即可开箱使用**。
2. **分级自治与安全沙箱（Safety Tiers）**：
   | 安全等级 | 适用任务类型 | 默认执行策略 | 人类介入点 |
   | :--- | :--- | :--- | :--- |
   | **Tier 0 · 只读自动** | 异步调研、查报错日志、读代码解释、盯 CI/构建、记录灵感 | 全自动后台完成，结果静默写入收件箱 | 事后阅读即可 |
   | **Tier 1 · 隔离变更** | 支线小功能、修 typo/bug、补测试、重构实验 | 自动在目标仓库创建独立 `git worktree`（命名如 `tachi/<slug>`）中执行，绝不触碰当前工作分支 | 完成后在收件箱查看 diff 摘要，决定「合并 / 打开目录 / 丢弃」 |
   | **Tier 2 · 外部与不可逆动作** | `git commit`、`git push`、创建 PR、删除文件、发外部消息 | **仅生成草稿与待执行命令预览**（如 commit message、PR title/body） | 用户在收件箱点击「确认执行」或「一键复制」后才生效 |
3. **后台任务队列管理**：
   - 支持并发上限配置（默认最多 2 个后台委任任务并行，防止机器过热或挤占主线配额）。
   - 支持单任务中止（Cancel）、重试（Retry）、查看完整执行日志（本地保存于 `~/.eacc/delegations/<id>/`）。

### 4.3 五大核心委任技能（Delegatable Skills）
1. **灵感捕获与后台派活（Capture & Background Dispatch）** `[Phase 1]`
   - **仅记录模式**：把编程途中闪现的想法/待办秒存为结构化灵感卡片（附带当前项目与分支上下文），零打断。
   - **一键派活模式**：直接勾选/指定引擎（`Claude / Codex / agy`），让 Tachi 自动在独立 git worktree 后台执行，完成后进入待验收收件箱。
2. **异步调研与查错（Sidekick Research & Triage）** `[Phase 1]`
   - 用户输入问题、粘贴报错栈或将报错截图/日志/URL 拖到浮宠，Tachi 在后台调用带联网/本地读文件能力的引擎完成排查，输出**「结论 + 关键依据 + 建议动作」**三段式精简卡片，完全不污染主线 Coding Agent 的上下文窗口。
3. **收尾自动化（Housekeeping）** `[Phase 2]`
   - 对任意刚跑完的会话或当前项目，一键委任 Tachi 执行收尾流水线：运行项目测试/构建检查 → 检查未提交改动与遗漏 → 生成规范的 `commit message` / `PR 描述` / `变更摘要` 草稿 → 放入收件箱供人一键复制或确认提交。
4. **构建 / CI / PR 守望（Build & CI Watcher）** `[Phase 2]`
   - 委任 Tachi 盯住某个正在运行的本地长构建/测试命令，或当前分支关联的 GitHub Actions / PR 检查（复用本机 `gh` CLI，零额外 Token 配置）。
   - **通过**：静默记入收件箱（绿色勾）；**失败**：自动拉取失败日志并提炼根因与修复建议后再触发轻提醒。
5. **心流护盾托管（Flow Shield）** `[Phase 2]`
   - 桌面端原生提供**极简专注计时器**（25/50/90 分钟或自由模式）与**内置环境白噪音/氛围音轨**（可独立于浏览器运行）。
   - 开启专注态时自动联动：可选触发 macOS Focus 勿扰（通过 Shortcuts/系统能力）、将 Tachi 自身通知切换为**静默批处理模式**——期间普通完成全部收入待验收收件箱，只在番茄钟结束或用户停笔时集中展示一份简洁汇总。

### 4.4 待验收收件箱与本地记忆（Completed Inbox & Local Memory）
- **待验收收件箱（持久化于 `~/.eacc/inbox.json`）**：
  - 汇聚两类交付：**外部主线会话的完成结果** + **Tachi 后台委任任务的产出**。
  - 每张卡片包含：任务标题、项目、来源引擎、状态标签（成功/需确认/失败）、一句话结论或 diff 统计（`+128 / -34, 4 files`）、耗时与估算花费、快捷按钮（`查看 Diff / 展开结论 / 确认草稿 / 跳回终端 / 已阅划掉`）。
- **轻量本地记忆与每日战报（`~/.eacc/memory/`）**：
  - 每次委任与主线会话完成均写入轻量本地索引（纯 JSON/Markdown，不上传）。
  - 支持在菜单栏一键查看**「今日 Vibe 战报（Daily Digest）」**：今天推进了哪些项目、交付了哪些任务、各工具花费与 Token 总览、哪些分支或待办尚未收尾，方便日终复盘与次日秒速恢复上下文。

### 4.5 资源、成本与异常巡航（Budget & Quota Autopilot）
- **全工具统一账本**：保留并优化 Claude Code JSONL 增量统计（按 `(path, mtime, size)` 缓存），同步补齐 Codex / OpenCode / Antigravity 的本地用量与成本估算；全仓库统一为**单一共享价格表 + 本地时区自然日/自然月口径**。
- **主动异常护栏**：
  - **异常烧钱 / 死循环熔断**：检测到某会话短时间 Token 飙升且伴随连续错误时，浮宠进入警戒态并推送告警（支持一键跳转或中止进程）。
  - **配额预警**：Codex 5h/7d 剩余低于 15%、或 Reset Credit 即将过期前主动提醒。
  - **预算软上限**：支持设置日/周消费软阈值（默认关闭或可调），越线轻提醒。
- **隐私透明**：为 `CodexResetCreditsClient` 增加 60–300s 缓存与失败退避，并在设置中提供「允许查询 Codex 官方重置额度（联网）」开关，保证与“默认本地零外传”的承诺完全一致。

---

## 5. 伴侣性格与分级打断规范（Calm Sentinel Spec）

| 中断级别 | 触发事件 | 日常态表现 | 专注态（Flow Shield）表现 |
| :--- | :--- | :--- | :--- |
| **L0 · 紧急异常** | 单会话异常烧钱/死循环、配额彻底耗尽 | 浮宠警戒态 + 轻提示音 + 系统通知（可一键处理） | **穿透放行**：浮宠警戒态 + 轻量通知（静音或极轻提示） |
| **L1 · 需要决策** | Agent 等权限审批、提出澄清问题、CI/构建失败、委任任务报错 | 浮宠闪烁微光 + 阻塞角标 + 气泡置顶（可选轻音） | **视觉提醒不弹窗**：浮宠亮起阻塞角标，不打断键盘输入 |
| **L2 · 正常交付** | 主线会话完成、后台委任完成（调研/worktree 改动/PR 草稿） | 浮宠简短庆祝动效 + 待验收角标 +1（音效默认可配置） | **完全静默**：直接入待验收收件箱，专注结束统一汇报 |
| **L3 · 背景脉动** | 状态流转、常规进度更新、CI 通过 | 仅反映在浮宠动画节奏与微表情，零通知 | 同左 |

> **伴侣台词调性**：保持冷峻、精炼的赛博助手风格（如 `signal blocked · awaiting approval` / `worktree ready · +42 -8` / `ci green · archived`），克制克己，只在验收或关键里程碑给出一句短反馈。

---

## 6. 分阶段演进路线（Roadmap）

### Phase 0 · 地基修复与工程瘦身（与 Phase 1 同步起步）
- **修复既有缺陷**：
  - 让菜单栏刷新按钮与刷新周期真正触发数据刷新；移除 `0% util` 残留。
  - 消除 `StatsWatcher` 与 `RecipeRuntime` 在 `EACCBridge` 中的 Claude Code 用量双算。
  - 为 `ClaudeUsageMonitor` 增加 `(path, mtime, size)` 增量缓存；合并 `SessionsWatcher` 与 `ViewModel` 的重复扫描，停止每 5s 重建 kqueue FD。
  - 将 `SessionLauncher` 的 `lsof` 进程查找移出 `@MainActor`。
  - 为 `CodexResetCreditsClient` 增加缓存与退避，并补充隐私设置开关。
- **桌面基础补全**：浮宠位置持久化与显隐开关、4 套主题菜单对齐（恢复 `amber`）、音效静音开关、`SMAppService` 开机自启。
- **工程健康**：清理 `APIClient.swift` / `ProviderCard` 等未接通的旧代码，抽出 3 个 SessionProvider 的公共工具函数，补齐 GitHub Actions PR 级 CI（`swift test` + `pnpm build && pnpm test`）。

### Phase 1 · v2.0 MVP：统一感知 + 主动哨兵 + 委任底座
1. **统一生态感知**：新增 `AntigravitySessionProvider`（支持 `agy` CLI & Antigravity app），统一覆盖 Claude / Codex / Antigravity / OpenCode / Pencil。
2. **主动哨兵闭环**：落地语义级阻塞检测（审批 / 提问 / 连错）、一句话实时现状摘要、**持久化待验收收件箱（Completed Inbox）** 及分级打断策略。
3. **委任双入口**：全局快捷键指令条（`⌥Space`）+ 浮宠点击呼出与拖拽投喂 + 当前活跃项目自动锚定。
4. **本地 CLI 委任引擎 & 安全沙箱**：落地 `DelegationRunner`（调度本地 `claude` / `codex` / `agy` CLI）、任务队列与独立 `git worktree` 隔离机制。
5. **首批 2 大高频技能**：
   - **灵感捕获与后台派活（Capture & Dispatch）**
   - **异步调研与查错（Sidekick Research & Triage）**
6. **本地持久化**：收件箱状态与委任历史落盘 `~/.eacc/`。

### Phase 2 · v2.1：自动化守望 + 桌面心流护盾 + 成本巡航
1. **扩展 3 大技能**：
   - **收尾自动化（Housekeeping）**：测试/lint 检查 + Commit/PR 描述草稿 + 一键确认执行；
   - **构建 / CI / PR 守望（Build & CI Watcher）**：盯本地长构建与 GitHub Actions，失败自动定位原因；
   - **桌面原生心流护盾（Flow Shield）**：专注计时器 + 原生白噪音 + macOS Focus 联动 + 专注结束批量汇报。
2. **统一成本与巡航**：补齐多工具成本统计、共享单一价格表与本地时区口径、上线异常烧钱与低配额主动预警、每日 Vibe 战报（Daily Digest）。
3. **副屏投影对齐**：为 `eacc-screen` 接通真实 `tokensPerSecond`、全工具会话与专注态镜像，补齐里程碑特效，剥离 `MarketRite`。

### Phase 3 · v2.2+：对外分发与极致打磨
- Apple Developer ID 签名与公证（消除 Gatekeeper 拦截）、Sparkle 自动更新、Homebrew Cask。
- 深度终端 Tab 精准回跳适配（iTerm2 / Ghostty / Warp / Terminal / Antigravity / Claude Desktop）。
- 可选语音快速委任（按住快捷键口述想法即刻派发）。

---

## 7. 非功能要求与验收指标（NFR & Success Criteria）

| 维度 | 验收标准 |
| :--- | :--- |
| **启动与响应** | 全局委任指令条唤起延迟 `< 100ms`；从按下快捷键输入到回车委任发出 `< 3s` 且不抢占原工作窗口焦点 |
| **常驻功耗** | 空闲态平均 CPU `< 1%`；`ClaudeUsageMonitor` 增量缓存命中后扫描 `< 50ms`；主线程零同步子进程/磁盘大文件读写 |
| **安全与隐私** | 默认零账号、零 API Key 启动；本地记忆与收件箱 100% 留存本机 `~/.eacc/`；任何代码修改委任 100% 隔离于独立 worktree，未确认前绝不执行 `commit / push / PR` |
| **体验北极星** | 1) 用户主动切窗轮询 Agent 状态的频次显著下降；2) 阻塞/报错可在 10 秒内通过浮宠感知并精准回跳；3) 后台并行任务与支线灵感零遗漏，均在收件箱闭环验收 |

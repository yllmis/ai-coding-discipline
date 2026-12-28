# ai-coding-discipline

个人自用的 **AI Coding 纪律** skill：把「AI 写代码时应该遵循什么规范、模型在开发中应该做到什么」固化成一件事。

跨 agent 通用 —— Antigravity、Claude Code、Codex CLI、DSH、opencode 共用同一份真源。

## 来源与背景

提炼自微信公众号文章 **《别只盯着 AI Coding，真正的变化发生在整个研发流程》**（作者 danteyang，2026-10-09），并吸收融合了 `andrej-karpathy-skills`（`karpathy-guidelines`）中关于小任务豁免、主动反驳、孤儿代码清理与目标驱动验证的编码微原则。

原文基于企业微信 **OK 平台**的端到端 AI 研发实践，平台侧的关键数据与机制：

- 运营数据：170 条需求端到端自动交付、66% 实现率、51% 在 2 小时内完成、547 条知识资产。
- 知识飞轮：技术方案模板 223 条、经验复盘 111 条、踩坑记录 112 条、PRD 模板 101 条。
- 知识治理：每条知识带置信度（0~1）与 TTL；到期进待复核队列；代码主干有新 commit 时增量刷新；Agent 发现注入知识与代码不符时反馈降置信度。前置强注入把知识注入率提升到 >90% 确定性覆盖。
- 组织提效：角色间等待常占交付周期 40~60%，所以组织提效是**乘数**而非加法。
- 质量前置实证：需求阶段引入 AI 质量检查后，研发周期 5 天 → 2 天（↓60%），额外发现 30% 的遗漏影响点。

> **这些是背景，不是本 skill 的执行内容。** 它们依赖平台侧的调度、知识库与人工审核队列，单个 agent 无法执行。
> 本 skill 只保留**个体 agent 在日常开发中真正能落实的规范**：开工前读约定文件、改动前列影响面、四阶段门禁、编码三条纪律、审查两档判据。

## 结构

```
ai-coding-discipline/
├── SKILL.md                       # 入口：单一真源约定 + 四条红线 + 阶段门禁摘要 + 主动行为清单
├── references/                    # 规范细节的唯一真源
│   ├── requirements-interview.md   # 阶段1 需求澄清：访谈式四步法 + 可行性否决清单
│   ├── solution-design.md          # 阶段2 技术方案：依赖序/垂直切片/粒度/检查点/找茬自审
│   ├── surgical-coding.md          # 阶段3 编码：三条纪律 + 「完成的定义」权威表述
│   ├── code-review.md              # 阶段4 审查：改善即批准 + 关键/改进两档 + 安全六项
│   └── ability-boundary.md         # 能力边界：四象限 + 支持/不支持清单
├── AGENTS.snippet.md              # 常驻精简版（自包含副本，给无 skill 加载器的 agent）
├── install-portable.sh            # 安装 / 卸载 / 一致性自检
└── README.md                      # 本文件（人类向概览，非规范真源）
```

## 单一真源约定

**规范细节只在 `references/` 里定义一次。** `SKILL.md` 只写红线、阶段门禁的一行摘要和指针，不展开细节。**本文件（README）不复述任何规范表述**，只讲「这是什么、怎么装」。

唯一例外是 `AGENTS.snippet.md`：使用它的 agent 读不到 `references/`，所以它**必须是自包含副本**。

为防漂移，`install-portable.sh` 内置两类自检：

```bash
./install-portable.sh --check
```

| 自检 | 抓什么 |
|---|---|
| 1/2 表述漂移 | 同一行出现「编译通过」「单测通过」却缺第三项「变更说明完整」—— 即「完成的定义」被写残 |
| 2/2 规范点齐平 | `SKILL.md` 与 `AGENTS.snippet.md` 的 `<!-- spec-points: ... -->` 声明必须与注册表三者完全相等 |

规范点用**显式 ID** 而非关键词比对（两份文件对同一规则的措辞本就不同，例如一处叫「粒度控制」、另一处写 `>5 个文件`）。当前 16 个规范点登记在 `install-portable.sh` 的 `SPEC_POINTS` 表中。

> **新增规范点的正确姿势**：① 写进 `references/` 真源 → ② 在 `SPEC_POINTS` 登记一个 ID → ③ 在 `SKILL.md` 与 `AGENTS.snippet.md` 各补上该 ID。

## 核心内容速览

**四条红线**：不清晰不动手 · 只碰该碰的 · 简单优先 · 安全六项命中即阻塞

**四阶段门禁**（需求澄清 → 技术方案 → 编码实现 → 代码审查）见 [`SKILL.md`](SKILL.md) 的工作流表。
本文件不复述门禁内容——那会变成第三份规范表述，正是本 skill 要消除的漂移来源。

**最有价值的几条（原文实证）**

- 需求模糊是最大失败模式 —— 瓶颈在需求侧，不在编码侧。
- 「发现但不碰」：禁止顺手清理相邻代码，发现一律记入交付说明。
- 简单优先让「架构过度复杂」类审查问题下降约一半。
- 约 17% 的需求因「编译通过但单测失败」在早期暴露真实逻辑漏洞。
- 缺乏全局视角的典型事故：标签拆分需求漏改一个关联巡检 Skill，直接产生入库 Bug。

## 安装

### 方式一：通过 `skills` CLI 一键安装（推荐）

```bash
npx skills add yllmis/ai-coding-discipline -g -y
```

### 方式二：克隆仓库后用脚本同步所有本机 Agent

```bash
git clone https://github.com/yllmis/ai-coding-discipline.git
cd ai-coding-discipline
./install-portable.sh                  # 安装/更新（真源整体重建，无残留）
./install-portable.sh --check          # 一致性自检
./install-portable.sh --with-agents-md # 追加常驻规范到 ~/.codex/AGENTS.md（先备份）
./install-portable.sh --uninstall      # 删软链 + 删真源 + 移除 AGENTS.md 托管区块
```

安装后各 agent 的可见路径：

| Agent | skill 根目录 |
|---|---|
| Antigravity | `~/.gemini/config/skills` 或 `~/.agents/skills` |
| Claude Code | `~/.claude/skills` |
| Codex CLI | `~/.codex/skills` |
| DSH | `~/.dsh/skills` 或 `~/.agents/skills` |
| opencode | `~/.config/opencode/skills` |

全部是软链，改 `~/.agents/skills/ai-coding-discipline/` 一处即全部生效。

> 本仓库这份是**源目录**；改完记得跑一次 `./install-portable.sh` 同步到真源。

## 没有 skill 机制的 agent 怎么办

用 `AGENTS.snippet.md`。把它追加到该 agent 的全局指令文件：

| Agent | 指令文件 |
|---|---|
| Codex | `~/.codex/AGENTS.md`（可自动化：`--with-agents-md`） |
| Cursor | Settings → Rules，或项目内 `.cursor/rules/*.mdc` |
| Gemini CLI | `~/.gemini/GEMINI.md` |
| VS Code Copilot | `.github/copilot-instructions.md` |
| 任意 / 项目级 | 仓库根 `AGENTS.md` |

## 只想让某个项目生效

把 `SKILL.md` 与 `references/` 复制到项目的 `.agents/skills/ai-coding-discipline/`（DSH 在项目根扫描，rank 200，优先级高于用户级）。这样规范可以随仓库走、进版本控制。

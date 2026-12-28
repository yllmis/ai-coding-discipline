#!/usr/bin/env bash
# 把 ai-coding-discipline skill 安装到各 agent 的 skill 根目录。
#
# 设计：~/.agents/skills/<name> 是唯一真源（canonical），其余 agent 的 skill
# 目录一律软链到它。这样改一处，所有 agent 同步生效，不会出现多个副本各自漂移。
#
# 用法：
#   ./install-portable.sh              # 安装/更新（真源按源目录整体重建，无残留）
#   ./install-portable.sh --check      # 只做一致性自检，发现漂移则退出码 1
#   ./install-portable.sh --with-agents-md
#                                      # 额外把常驻精简版追加到 ~/.codex/AGENTS.md（先备份）
#   ./install-portable.sh --uninstall  # 卸载：删软链 + 删真源 + 还原 AGENTS.md 托管区块
set -euo pipefail

SKILL_NAME="ai-coding-discipline"
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
CANON_ROOT="${AGENTS_HOME:-$HOME/.agents}/skills"
CANON_DIR="$CANON_ROOT/$SKILL_NAME"
ITEMS=(SKILL.md references AGENTS.snippet.md install-portable.sh README.md LICENSE)

AGENTS_MD="$HOME/.codex/AGENTS.md"
MD_BEGIN='<!-- >>> ai-coding-discipline (managed) >>> -->'
MD_END='<!-- <<< ai-coding-discipline (managed) <<< -->'

log()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
err()  { printf '  \033[31m✗\033[0m %s\n' "$*"; }

# 目标 skill 根目录（相对 $HOME 的路径）
TARGET_ROOTS=(
  ".agents/skills"          # 共享真源 — Antigravity CLI / DSH / opencode / Codex 均可见
  ".gemini/config/skills"   # Antigravity（全局配置目录）
  ".dsh/skills"             # DSH（rank 400，优先于 ~/.agents）
  ".claude/skills"          # Claude Code
  ".codex/skills"           # Codex CLI
  ".config/opencode/skills" # opencode
)

# ---------------------------------------------------------------- 安全护栏
# 任何 rm -rf 之前必须调用：确认路径确实是本 skill 的真源目录。
assert_safe_target() {
  local p="${1:-}"
  case "$p" in
    ""|"/"|"$HOME"|"$HOME/"|"$CANON_ROOT"|"$CANON_ROOT/")
      err "拒绝操作不安全路径：'$p'"; exit 1 ;;
  esac
  [ "${p##*/}" = "$SKILL_NAME" ] || { err "拒绝操作：路径末尾不是 $SKILL_NAME —— $p"; exit 1; }
  case "$p" in
    "$CANON_ROOT"/*) : ;;
    *) err "拒绝操作：$p 不在 $CANON_ROOT 之下"; exit 1 ;;
  esac
}

# ---------------------------------------------------------------- 规范点注册表
# SKILL.md 是「摘要 + 指针」，AGENTS.snippet.md 是「自包含副本」，两者措辞不可能一致
# （同一个规则一处叫「粒度控制」，另一处写「>5 个文件」）。所以不能靠关键词比对。
#
# 改用显式规范点 ID：两份文件各带一行 `<!-- spec-points: ... -->` 注释，声明自己覆盖
# 了哪些规范点。自检要求「注册表 = SKILL.md 声明 = snippet 声明」三者完全相等。
# 这样任一门禁被删掉一半（例如 snippet 只留「四项明确」而丢了否决清单）立刻暴露。
# 新增规范点时：加进本表，并在两份文件里各补一个 ID。
SPEC_POINTS=(
  "tradeoff-trivial|尺度权衡·小任务豁免"
  "redline-ask|红线·不清晰不动手"
  "redline-scope|红线·只碰该碰的"
  "redline-simple|红线·简单优先"
  "redline-security|红线·安全六项命中即阻塞"
  "gate-req-four|阶段1 门禁·四项明确"
  "gate-req-veto|阶段1 门禁·可行性否决清单"
  "gate-design-deporder|阶段2 门禁·依赖序"
  "gate-design-vslice|阶段2 门禁·垂直切片"
  "gate-design-granularity|阶段2 门禁·粒度控制"
  "gate-design-checkpoint|阶段2 门禁·检查点"
  "gate-design-adversarial|阶段2 门禁·找茬式自审"
  "gate-code-dod|阶段3 门禁·完成的定义"
  "gate-review-blocking|阶段4 门禁·关键问题阻塞"
  "gate-review-nonblocking|阶段4 门禁·改进建议不阻塞"
  "boundary-stop|能力边界·停手问人"
)

# 从文件里抽出声明的规范点（已排序去重）
declared_points() {
  sed -n 's/.*<!--[[:space:]]*spec-points:\(.*\)-->.*/\1/p' "$1" 2>/dev/null \
    | tr ' ' '\n' | sed '/^$/d' | sort -u
}

# 注册表里的 ID（已排序去重）
registry_points() {
  printf '%s\n' "${SPEC_POINTS[@]}" | cut -d'|' -f1 | sort -u
}

label_of() { # id -> 人类可读标签
  local e
  for e in "${SPEC_POINTS[@]}"; do
    [ "${e%%|*}" = "$1" ] && { printf '%s' "${e#*|}"; return; }
  done
  printf '(未注册)'
}

# ---------------------------------------------------------------- 一致性自检
check_consistency() {
  local dir="${1:-$SRC_DIR}" bad=0 hits
  local main="$dir/SKILL.md" snip="$dir/AGENTS.snippet.md"

  # 自检 1：完成定义的表述漂移（同一行有编译与单测通过，却缺第三项）
  hits="$(grep -rnE '编译.*单测通过' --include='*.md' "$dir" 2>/dev/null | grep -v '变更说明完整' || true)"
  if [ -n "$hits" ]; then
    warn "「完成的定义」表述漂移（同一行出现编译与单测通过，却缺第三项）："
    printf '%s\n' "$hits" | sed 's/^/      /'
    warn "统一为：编译通过 + 单测通过 + 变更说明完整"
    bad=1
  else
    ok "自检 1/2：完成定义无漂移"
  fi

  # 自检 2：规范点齐平（注册表 ↔ SKILL.md ↔ AGENTS.snippet.md）
  if [ ! -f "$main" ] || [ ! -f "$snip" ]; then
    warn "自检 2/2：跳过（缺少 SKILL.md 或 AGENTS.snippet.md）"
    return "$bad"
  fi
  local parity_bad=0 id
  local reg main_p snip_p
  reg="$(registry_points)"
  main_p="$(declared_points "$main")"
  snip_p="$(declared_points "$snip")"

  if [ -z "$main_p" ] || [ -z "$snip_p" ]; then
    err "缺少 spec-points 声明行（SKILL.md 或 AGENTS.snippet.md）"
    return 1
  fi

  # 注册表里有、但某份文件没声明 -> 该文件漏了这个规范点
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    grep -qxF "$id" <<<"$main_p" || { err "「$(label_of "$id")」未在 SKILL.md 中声明（${id}）"; parity_bad=1; }
    grep -qxF "$id" <<<"$snip_p" || { err "「$(label_of "$id")」未在 AGENTS.snippet.md 中声明（${id}）"; parity_bad=1; }
  done <<<"$reg"

  # 某份文件声明了注册表里没有的 ID -> 拼写错误或忘记登记
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    grep -qxF "$id" <<<"$reg" || { err "未知规范点 ID「${id}」（$(label_of "$id")）"; parity_bad=1; }
  done <<<"$(printf '%s\n%s\n' "$main_p" "$snip_p" | sort -u)"

  if [ "$parity_bad" -eq 0 ]; then
    ok "自检 2/2：规范点齐平（${#SPEC_POINTS[@]} 项，SKILL.md ↔ AGENTS.snippet.md）"
  else
    warn "AGENTS.snippet.md 是自包含副本，必须与 SKILL.md 齐平；补齐后重跑"
    bad=1
  fi
  return "$bad"
}

relpath() { # relpath <from_dir> <to_path> -> 相对路径
  python3 -c 'import os,sys; print(os.path.relpath(os.path.realpath(sys.argv[2]), os.path.realpath(sys.argv[1])))' "$1" "$2"
}

# ---------------------------------------------------------------- 安装
do_install() {
  echo "安装 $SKILL_NAME"
  echo "  源目录: $SRC_DIR"
  echo "  真源  : $CANON_DIR"
  echo

  check_consistency "$SRC_DIR" || true
  echo

  if [ "$SRC_DIR" = "$CANON_DIR" ]; then
    ok "就地安装，真源无需复制"
  else
    # 整体重建，避免源里删掉的文件在真源残留
    if [ -e "$CANON_DIR" ]; then
      assert_safe_target "$CANON_DIR"
      log "重建真源（先清空 ${CANON_DIR}）"
      rm -rf "$CANON_DIR"
    fi
    mkdir -p "$CANON_DIR"
    local copied=0
    for item in "${ITEMS[@]}"; do
      if [ -e "$SRC_DIR/$item" ]; then
        cp -R "$SRC_DIR/$item" "$CANON_DIR/"
        copied=$((copied + 1))
      fi
    done
    ok "真源已重建（$copied 项）"
  fi

  # 各 agent 软链
  for r in "${TARGET_ROOTS[@]}"; do
    dir="$HOME/$r"
    if [ "$r" = ".agents/skills" ]; then ok "$r （真源）"; continue; fi
    mkdir -p "$dir"
    link="$dir/$SKILL_NAME"
    if [ -L "$link" ]; then
      rm "$link"
    elif [ -e "$link" ]; then
      warn "$r/$SKILL_NAME 已存在且不是软链，跳过（请手动处理）"; continue
    fi
    ln -s "$(relpath "$dir" "$CANON_DIR")" "$link"
    ok "$r/$SKILL_NAME"
  done

  echo
  echo "完成。各 agent 的 skill 根目录："
  printf '  %-14s %s\n' "Antigravity" "~/.gemini/config/skills  或  ~/.agents/skills"
  printf '  %-14s %s\n' "DSH"         "~/.dsh/skills  或  ~/.agents/skills"
  printf '  %-14s %s\n' "Claude Code" "~/.claude/skills"
  printf '  %-14s %s\n' "Codex CLI"   "~/.codex/skills"
  printf '  %-14s %s\n' "opencode"    "~/.config/opencode/skills"
  echo
  echo "不支持 skill 的 agent：把 $CANON_DIR/AGENTS.snippet.md 内容追加到"
  echo "它的全局指令文件（Cursor Rules、GEMINI.md、copilot-instructions.md 等）即可。"
}

# ---------------------------------------------------------------- 卸载
do_uninstall() {
  echo "卸载 $SKILL_NAME"
  echo

  # 1) 软链
  for r in "${TARGET_ROOTS[@]}"; do
    [ "$r" = ".agents/skills" ] && continue
    link="$HOME/$r/$SKILL_NAME"
    if [ -L "$link" ]; then rm "$link"; ok "已移除软链 $r/$SKILL_NAME"
    elif [ -e "$link" ]; then warn "$r/$SKILL_NAME 不是软链，跳过"; fi
  done

  # 2) 真源目录
  if [ -d "$CANON_DIR" ]; then
    assert_safe_target "$CANON_DIR"
    rm -rf "$CANON_DIR"
    ok "已删除真源 $CANON_DIR"
  else
    log "真源不存在，跳过"
  fi

  # 3) AGENTS.md 托管区块
  if [ -f "$AGENTS_MD" ]; then
    if grep -qF "$MD_BEGIN" "$AGENTS_MD" 2>/dev/null; then
      python3 - "$AGENTS_MD" "$MD_BEGIN" "$MD_END" <<'PY'
import sys
p, b, e = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(p, encoding='utf-8').read()
i, j = s.find(b), s.find(e)
if i != -1 and j != -1:
    j += len(e)
    tail = s[j:].lstrip('\n')
    new = s[:i].rstrip('\n') + '\n' + tail
    open(p, 'w', encoding='utf-8').write(new)
    print("  \033[32m✓\033[0m 已移除 AGENTS.md 托管区块")
else:
    print("  ! AGENTS.md 托管区块标记不完整，请手动检查")
PY
    else
      log "AGENTS.md 无托管区块，跳过"
    fi
  fi

  echo
  echo "完成。历史备份文件（$AGENTS_MD.bak.*）保留，未删除。"
}

# ---------------------------------------------------------------- 追加常驻规范
append_agents_md() {
  local snippet="$CANON_DIR/AGENTS.snippet.md"
  [ -f "$snippet" ] || { err "找不到 $snippet"; return 1; }
  if [ -f "$AGENTS_MD" ] && grep -qF "$MD_BEGIN" "$AGENTS_MD" 2>/dev/null; then
    ok "$AGENTS_MD 已包含托管区块，跳过（如需更新请先 --uninstall）"; return 0
  fi
  mkdir -p "$(dirname "$AGENTS_MD")"
  if [ -f "$AGENTS_MD" ]; then
    cp "$AGENTS_MD" "$AGENTS_MD.bak.$(date +%Y%m%d%H%M%S)"
    log "已备份原文件"
  fi
  { echo; echo "$MD_BEGIN"; cat "$snippet"; echo "$MD_END"; } >> "$AGENTS_MD"
  ok "已追加常驻规范到 $AGENTS_MD"
}

# ---------------------------------------------------------------- 入口
case "${1:-}" in
  --uninstall)      do_uninstall ;;
  --with-agents-md) do_install; echo; append_agents_md ;;
  --check)          check_consistency "${2:-$SRC_DIR}" ;;
  "")               do_install ;;
  *) echo "未知参数：$1"; echo "用法: $0 [--check|--uninstall|--with-agents-md]"; exit 1 ;;
esac

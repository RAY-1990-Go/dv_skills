#!/usr/bin/env bash
# test_skill_format.sh - SKILL.md 格式与索引一致性检查
# 说明：路径全部相对本脚本，失败即返回非零；不再使用"起始 100 分"计分方式。
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
SKILL_FILE="$ROOT_DIR/SKILL.md"
REF_DIR="$ROOT_DIR/references"

PASS=0; FAIL=0; FAILED=()

check() { # $1=检查项 $2=退出码(0=通过) $3=失败说明
    if [ "$2" -eq 0 ]; then
        PASS=$((PASS + 1)); printf '[PASS] %s\n' "$1"
    else
        FAIL=$((FAIL + 1)); FAILED+=("$1 -- ${3:-}")
        printf '[FAIL] %s -- %s\n' "$1" "${3:-}"
    fi
}

finish() {
    total=$((PASS + FAIL)); score=0
    [ "$total" -gt 0 ] && score=$((PASS * 100 / total))
    printf '\nRESULT: pass=%d fail=%d score=%d/100\n' "$PASS" "$FAIL" "$score"
    if [ "$FAIL" -gt 0 ]; then
        echo "FAILED CHECKS:"
        for d in "${FAILED[@]}"; do echo "  - $d"; done
        exit 1
    fi
    exit 0
}

echo "=== Test 1: SKILL.md 格式与索引一致性 ==="

if [ ! -f "$SKILL_FILE" ]; then
    check "SKILL.md 存在" 1 "$SKILL_FILE 缺失"
    finish
fi
check "SKILL.md 存在" 0

head -1 "$SKILL_FILE" | grep -qx -- '---'
check "首行为 YAML front matter 起始 '---'" $? "实际首行: $(head -1 "$SKILL_FILE")"

FM=$(awk 'NR==1 && $0=="---"{inside=1; next} inside && $0=="---"{exit} inside{print}' "$SKILL_FILE")
[ -n "$FM" ]; check "front matter 非空" $? "front matter 为空"
echo "$FM" | grep -q '^name:';        check "front matter 含 name" $? "缺少 name 字段"
echo "$FM" | grep -q '^description:'; check "front matter 含 description" $? "缺少 description 字段"
echo "$FM" | grep -qE '^version:';    check "front matter 含 version" $? "缺少 version 字段"

NAME=$(echo "$FM" | sed -n 's/^name:[[:space:]]*//p' | head -1 | tr -d '"' | tr -d "'")
[ "$NAME" = "dv_skills" ]
check "name 为 dv_skills（与技能目录一致）" $? "实际: $NAME"
echo "$NAME" | grep -qE '^[a-z0-9_]+$'
check "name 仅含小写字母/数字/下划线" $? "实际: $NAME"

TMP_DESC=$(mktemp)
echo "$FM" | awk '/^description:/{d=1; sub(/^description:[[:space:]]*[|>]?[[:space:]]*/,""); if($0!="") print; next} d && /^[^[:space:]]/{d=0} d{sub(/^[[:space:]]+/,""); print}' > "$TMP_DESC"
DESC_LEN=$(tr -d '\n\r' < "$TMP_DESC" | wc -m | tr -d ' ')
rm -f "$TMP_DESC"
[ "$DESC_LEN" -ge 20 ];   check "description 长度 >= 20 字符" $? "实际 $DESC_LEN"
[ "$DESC_LEN" -le 1024 ]; check "description 长度 <= 1024 字符" $? "实际 $DESC_LEN"

SCENE_CNT=$(echo "$FM" | grep -cE '^[[:space:]]*\([0-9]+\)')
[ "$SCENE_CNT" -ge 4 ]; check "description 列出 >= 4 个触发场景" $? "实际 $SCENE_CNT"

# references/ 下每篇文档都必须被 SKILL.md 索引
MISSING=""
for f in "$REF_DIR"/*.md; do
    [ -f "$f" ] || continue
    b=$(basename "$f")
    grep -q "$b" "$SKILL_FILE" || MISSING="$MISSING $b"
done
[ -z "$MISSING" ]; check "SKILL.md 索引覆盖所有 references 文档" $? "未索引:$MISSING"

# SKILL.md 中写的 references/xxx.md 必须真实存在
BROKEN=""
while IFS= read -r ref; do
    [ -f "$ROOT_DIR/$ref" ] || BROKEN="$BROKEN $ref"
done < <(grep -oE 'references/[a-zA-Z0-9_]+\.md' "$SKILL_FILE" | sort -u)
[ -z "$BROKEN" ]; check "SKILL.md 引用的参考文件全部存在" $? "缺失:$BROKEN"

# 代码围栏必须成对，否则 Markdown 渲染会整段错乱
ODD=""
for f in "$SKILL_FILE" "$ROOT_DIR/README.md" "$ROOT_DIR"/references/*.md "$ROOT_DIR"/test/*.md; do
    [ -f "$f" ] || continue
    n=$(grep -c '^```' "$f")
    [ $((n % 2)) -eq 0 ] || ODD="$ODD $(basename "$f")($n)"
done
[ -z "$ODD" ]; check "所有 Markdown 代码围栏成对" $? "围栏数为奇数:$ODD"

# 不允许硬编码绝对路径（跨机器不可用）；只扫文档，避免扫到测试脚本自身
ABS=$(grep -rnE '/root/|/home/[a-z]|[A-Za-z]:.{1,2}Users' "$ROOT_DIR"/SKILL.md "$ROOT_DIR"/README.md "$ROOT_DIR"/references "$ROOT_DIR"/test 2>/dev/null | wc -l | tr -d ' ')
[ "$ABS" -eq 0 ]; check "仓库内无硬编码绝对路径" $? "发现 $ABS 处"

finish

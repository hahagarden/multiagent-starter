#!/bin/sh
# 도구 실행 직전에 permission-rules.txt의 권한 규칙으로 판정한다. 플러그인은 permissions 설정을 담을 수 없어 훅으로 대신한다.
# Bash 명령은 ; && || | 기준으로 나눠 조각마다 판정한다. deny > ask > allow 순으로 우선하고, allow는 모든 조각이 allow일 때만 낸다.
# 맞는 규칙이 없으면 아무것도 출력하지 않아 평소 권한 흐름을 따른다.
here=$(cd "$(dirname "$0")" && pwd)
rules="$here/../permission-rules.txt"
proj="${CLAUDE_PROJECT_DIR:-$(pwd)}"
cd "$proj" || exit 0
. "$here/log.sh"

input=$(cat)
field() { printf '%s' "$input" | sed -nE "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"(([^\"\\\\]|\\\\.)*)\".*/\1/p" | head -n 1; }
tool=$(field tool_name)

# 판정 대상 조각을 만든다: Bash는 명령 조각들, Read는 파일 경로 하나
case "$tool" in
  Bash) parts=$(field command | sed -e 's/\\n/; /g' -e 's/\\"/"/g' \
          | awk '{ gsub(/[[:space:]]*(&&|\|\||;|\|)[[:space:]]*/, "\n"); print }' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | grep -v '^$') ;;
  Read) parts=$(field file_path) ;;
  *) exit 0 ;;
esac
[ -n "$parts" ] || exit 0

# match 조각 → 그 조각에 걸리는 가장 강한 규칙 "결정<TAB>패턴" (없으면 빈 값)
match() {
  best=; best_rank=0
  while read -r dec t pat; do
    case "$dec" in deny) r=3 ;; ask) r=2 ;; allow) r=1 ;; *) continue ;; esac
    [ "$t" = "$tool" ] || continue
    # Read 패턴의 ./는 프로젝트 폴더 기준 절대 경로로 바꾼다
    [ "$tool" = Read ] && case "$pat" in ./*) pat="$proj/${pat#./}" ;; esac
    # case의 패턴 자리에서 변수를 따옴표 없이 쓰면 *가 글롭으로 동작한다
    case "$1" in $pat) [ "$r" -gt "$best_rank" ] && { best_rank=$r; best="$dec	$pat"; } ;; esac
  done < "$rules"
  printf '%s' "$best"
}

final=; final_rank=0; all_allowed=1
while IFS= read -r part; do
  m=$(match "$part")
  dec=${m%%	*}
  case "$dec" in deny) r=3 ;; ask) r=2 ;; allow) r=1 ;; *) r=0; all_allowed=0 ;; esac
  [ "$r" -gt "$final_rank" ] && { final_rank=$r; final=$m; }
done <<EOF
$parts
EOF

# allow만 걸렸어도 규칙이 없는 조각이 섞여 있으면 판정하지 않는다
[ "$final_rank" -eq 0 ] && { run_log PreToolUse permission-gate.sh 통과; exit 0; }
[ "$final_rank" -eq 1 ] && [ "$all_allowed" -eq 0 ] && { run_log PreToolUse permission-gate.sh 통과; exit 0; }

dec=${final%%	*}; pat=${final#*	}
reason=$(printf '규칙: %s %s(%s)' "$dec" "$tool" "$pat" | sed 's/["\\]/\\&/g')
run_log PreToolUse permission-gate.sh "$dec"
[ "$dec" = deny ] && fail_log "[권한 막음] $tool($pat): $(printf '%s' "$parts" | tr '\n' ' ')"
printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"%s","permissionDecisionReason":"%s"}}\n' "$dec" "$reason"
exit 0

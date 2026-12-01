#!/bin/sh
# 사용법: sh tests/check-plugin.sh   (어느 위치에서 실행해도 된다)
# code-assistant-kit 플러그인의 구조, 권한 훅 판정, 프로젝트 전용 값 제거를 검사한다.
root=$(cd "$(dirname "$0")/.." && pwd)
fail=0
bad() { echo "실패: $1"; fail=1; }

# 구조
command -v claude >/dev/null && { claude plugin validate "$root" >/dev/null 2>&1 || bad "claude plugin validate 실패"; }
grep -q '"name": *"code-assistant-kit"' "$root/.claude-plugin/plugin.json" 2>/dev/null || bad "plugin.json 이름이 code-assistant-kit이 아님"
grep -q '"description": *"[^"]' "$root/.claude-plugin/plugin.json" 2>/dev/null || bad "plugin.json 설명 없음"
[ -f "$root/README.md" ] || bad "README.md 없음"
for a in build plan record research review test; do [ -f "$root/agents/$a.md" ] || bad "에이전트 $a.md 없음"; done
[ -f "$root/skills/new-company-page/SKILL.md" ] || bad "스킬 new-company-page 없음"
grep -q 'disable-model-invocation: true' "$root/skills/new-company-page/SKILL.md" 2>/dev/null || bad "스킬이 직접 호출 전용이 아님"
[ -f "$root/hooks/hooks.json" ] || bad "hooks/hooks.json 없음"
for h in UserPromptSubmit PreToolUse Stop; do grep -q "\"$h\"" "$root/hooks/hooks.json" 2>/dev/null || bad "hooks.json에 $h 없음"; done
grep -q 'permission-gate.sh' "$root/hooks/hooks.json" 2>/dev/null || bad "hooks.json에 권한 훅 없음"

# 권한 훅 판정: 입력 → 기대 결정 (none은 출력 없음)
gate="$root/hooks/scripts/permission-gate.sh"
proj=$(mktemp -d "${TMPDIR:-/tmp}/kit-test.XXXXXX")
decide() {
  out=$(printf '%s' "$1" | CLAUDE_PROJECT_DIR="$proj" CLAUDE_PLUGIN_ROOT="$root" sh "$gate" 2>/dev/null)
  d=$(printf '%s' "$out" | grep -o '"permissionDecision": *"[a-z]*"' | grep -o '[a-z]*"$' | tr -d '"')
  echo "${d:-none}"
}
expect() {
  got=$(decide "$2")
  [ "$got" = "$1" ] || bad "권한 훅: $3 → 기대 $1, 결과 $got"
}
if [ -f "$gate" ]; then
  expect deny  '{"tool_name":"Bash","tool_input":{"command":"rm a.txt"}}' 'rm a.txt'
  expect deny  '{"tool_name":"Bash","tool_input":{"command":"ls && rm -r x"}}' 'ls && rm -r x'
  expect deny  '{"tool_name":"Bash","tool_input":{"command":"git push origin main --force"}}' 'git push --force'
  expect deny  '{"tool_name":"Bash","tool_input":{"command":"sudo ls"}}' 'sudo ls'
  expect ask   '{"tool_name":"Bash","tool_input":{"command":"git reset --hard"}}' 'git reset --hard'
  expect ask   '{"tool_name":"Bash","tool_input":{"command":"git stash pop"}}' 'git stash pop'
  expect allow '{"tool_name":"Bash","tool_input":{"command":"git stash list"}}' 'git stash list'
  expect deny  '{"tool_name":"Bash","tool_input":{"command":"git stash list; git stash drop"}}' 'allow와 deny가 섞인 명령'
  expect none  '{"tool_name":"Bash","tool_input":{"command":"ls -la"}}' 'ls -la'
  expect deny  '{"tool_name":"Read","tool_input":{"file_path":"'"$proj"'/.env"}}' 'Read .env'
  expect none  '{"tool_name":"Read","tool_input":{"file_path":"'"$proj"'/.env.example"}}' 'Read .env.example'
  grep -q '명령 막음\|권한 막음' "$proj/.claude/hook-log.txt" 2>/dev/null || bad "deny가 hook-log.txt에 기록되지 않음"
else
  bad "permission-gate.sh 없음"
fi
rm -rf "$proj"

# 권한 규칙이 settings.json 기본 규칙 개수만큼 있는지 (allow 5, ask 10, deny 35)
rules="$root/hooks/permission-rules.txt"
for pair in allow:5 ask:10 deny:35; do
  k=${pair%:*}; n=${pair#*:}
  c=$(grep -c "^$k " "$rules" 2>/dev/null); c=${c:-0}
  [ "$c" -eq "$n" ] || bad "권한 규칙 $k 개수 $c (기대 $n)"
done

# 이 프로젝트에서만 쓰는 값이 없어야 한다
leak=$(grep -rln 'google-analysis\|code-assistant-a\|AGENT_TEAMS\|WebFetch(domain' "$root" --exclude=check-plugin.sh 2>/dev/null)
[ -z "$leak" ] || bad "프로젝트 전용 값 포함: $(echo $leak)"

[ "$fail" -eq 0 ] && echo "통과: code-assistant-kit"
exit "$fail"

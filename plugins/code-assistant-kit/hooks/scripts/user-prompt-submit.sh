#!/bin/sh
# 요청 제출 시 Stop 훅의 재시도 횟수를 0으로 초기화한다.
here=$(cd "$(dirname "$0")" && pwd)
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
. "$here/log.sh"
echo 0 > .claude/retry-count
run_log UserPromptSubmit user-prompt-submit.sh 통과
exit 0

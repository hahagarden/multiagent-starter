# code-assistant-kit

회사 하나를 분석하는 웹 페이지를 만드는 작업을 돕는 Claude Code 플러그인이다.
역할별 서브에이전트, 새 페이지를 만드는 절차(스킬), 위험한 명령을 막는 권한 규칙, 페이지 규칙 자동 검사를 한 번에 설치한다.

## 구성

| 종류 | 이름 | 하는 일 |
|---|---|---|
| 스킬 | `/new-company-page <회사 이름>` | 회사 확인 → 계획 승인 → 다섯 부분 작성 → 출처 정리 → 실행·검사 명령 안내. 직접 부를 때만 실행된다 |
| 에이전트 | `plan` | 요청을 "만들 것 / 끝난 조건 / 확인 방법"으로 정리한다. 파일을 쓰지 않는다 |
| 에이전트 | `research` | 수치·뉴스의 사실 여부, 출처, 기준일을 확인한다. 파일을 쓰지 않는다 |
| 에이전트 | `build` | 페이지를 만들고 고친 뒤 `check.sh`로 검사한다 |
| 에이전트 | `test` | 통과·실패가 분명한 검사를 `check.sh`에 만들고 실행한다 |
| 에이전트 | `review` | 결과물의 문제만 지적한다. 파일을 쓰지 않는다 |
| 에이전트 | `record` | 변경 이유를 `변경-기록.md`에 남긴다 |
| 훅 | `permission-gate.sh` (PreToolUse) | 아래 권한 규칙으로 deny / ask / allow를 판정한다 |
| 훅 | `pre-bash.sh` (PreToolUse) | 파일 삭제 명령(`rm`, `git clean` 등)을 막는다 |
| 훅 | `pre-bash-install.sh` (PreToolUse) | 설치 명령을 `.claude/danger-log.txt`에 기록한다. 막지는 않는다 |
| 훅 | `stop.sh` (Stop) | 응답이 끝날 때 `check.sh`로 `*-analysis.html`을 검사한다. 실패하면 3회까지 종료를 막는다 |
| 훅 | `user-prompt-submit.sh` (UserPromptSubmit) | Stop 훅의 재시도 횟수를 초기화한다 |

## 권한 규칙

- 플러그인은 `permissions` 설정을 담을 수 없어서, 같은 규칙을 `hooks/permission-rules.txt`와 `permission-gate.sh` 훅으로 건다.
- 규칙 형식은 한 줄에 `결정 도구 패턴` 하나다. 패턴의 `*`는 권한 규칙과 같은 뜻이다.

| 결정 | 개수 | 대상 |
|---|---|---|
| deny | 35 | 파일 삭제, `git push --force`·브랜치 삭제 같은 기록 손실, `sudo`·디스크 지우기, `.env` 읽기 |
| ask | 10 | `git stash pop/apply`, `git reset --hard`, `git restore`, `git checkout --`, `git revert` |
| allow | 5 | `git stash`, `git stash push/save/list` |

- **합친 명령:** `;`, `&&`, `||`, `|`로 이은 명령은 조각마다 판정하고, 하나라도 deny면 전체를 막는다.
- **allow 판정:** 모든 조각이 allow일 때만 allow를 낸다.
- **규칙에 없는 명령:** 판정하지 않고 평소 권한 흐름을 따른다.
- **기록:** deny가 나면 `.claude/hook-log.txt`에 남는다.
- **넣지 않은 것:** 허용 도메인처럼 프로젝트마다 다른 값과 환경 변수는 넣지 않았다. 필요하면 각 프로젝트의 `settings.json`에 둔다.

## 사용하는 프로젝트가 갖출 것

- `CLAUDE.md`: 에이전트와 스킬이 페이지 규칙을 여기서 읽는다.
- `check.sh <페이지.html>`: 페이지 검사 스크립트. 없으면 Stop 훅은 검사를 건너뛴다.
- `peers.txt`: 페이지 파일 이름별 경쟁사 목록. `check.sh`가 경쟁사 비교 검사에 쓴다.
- 페이지 파일 이름: `<회사>-analysis.html`
- 로그와 상태 파일은 플러그인 폴더가 아니라 프로젝트의 `.claude/`에 쓴다.
  - `hook-log.txt`, `hook-run-log.txt`, `danger-log.txt`, `retry-count`

## 설치와 확인

- 바로 써 보기: `claude --plugin-dir <이 폴더 경로>`
- 검사: `sh tests/check-plugin.sh`
- 주의: 같은 훅을 프로젝트 `.claude/settings.json`에도 등록해 두었다면 두 번 실행된다. 둘 중 하나만 쓴다.

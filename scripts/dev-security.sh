#!/usr/bin/env bash
# Local developer security helpers used by `npm run security:scripts`,
# `security:workflows`, and `security:secrets`. Each subcommand skips gracefully ONLY when its
# tool is missing or there is nothing to check; genuine findings still
# produce a non-zero exit code (no `|| true` masking).
set -euo pipefail

run_scripts() {
  if ! command -v shellcheck >/dev/null 2>&1; then
    echo "shellcheck not installed; skipping" >&2
    return 0
  fi
  mapfile -t files < <(find . -type f -name '*.sh' \
    -not -path './node_modules/*' \
    -not -path './.git/*' \
    -not -path './dist/*')
  if [ "${#files[@]}" -eq 0 ]; then
    echo "no shell scripts found; skipping" >&2
    return 0
  fi
  shellcheck "${files[@]}"
}

run_workflows() {
  if ! command -v actionlint >/dev/null 2>&1; then
    echo "actionlint not installed; skipping" >&2
    return 0
  fi
  if ! compgen -G ".github/workflows/*.yml" >/dev/null 2>&1; then
    echo "no GitHub Actions workflows found; skipping" >&2
    return 0
  fi
  actionlint .github/workflows/*.yml
}

run_secrets() {
  if ! command -v betterleaks >/dev/null 2>&1; then
    echo "betterleaks not installed; skipping secret scan (CI enforces it)" >&2
    return 0
  fi
  local flags=(--no-banner --redact --exit-code=2)
  if [[ $(betterleaks --version) == *"version 1."* ]]; then
    if [[ $1 == staged ]]; then
      betterleaks git . --pre-commit --staged "${flags[@]}"
    else
      betterleaks dir . "${flags[@]}"
    fi
  elif [[ $1 == staged ]]; then
    git diff --cached --no-ext-diff --no-textconv --no-color --src-prefix=a/ --dst-prefix=b/ |
      betterleaks stdin --git-diff "${flags[@]}"
  else
    betterleaks filesystem . "${flags[@]}"
  fi
}

case "${1:-}" in
  scripts) run_scripts ;;
  workflows) run_workflows ;;
  secrets|staged) run_secrets "$1" ;;
  *)
    echo "usage: $0 {scripts|workflows|secrets|staged}" >&2
    exit 2
    ;;
esac

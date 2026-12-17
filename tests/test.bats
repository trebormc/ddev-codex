#!/usr/bin/env bats

# Bats is a testing framework for Bash
# Documentation https://bats-core.readthedocs.io/en/stable/
# Bats libraries documentation https://github.com/ztombol/bats-docs

# For local tests, install bats-core, bats-assert, bats-file, bats-support
# And run this in the add-on root directory:
#   bats ./tests/test.bats
# To exclude release tests:
#   bats ./tests/test.bats --filter-tags '!release'
# For debugging:
#   bats ./tests/test.bats --show-output-of-passing-tests --verbose-run --print-output-on-failure

setup() {
  set -eu -o pipefail

  export GITHUB_REPO=trebormc/ddev-codex

  TEST_BREW_PREFIX="$(brew --prefix 2>/dev/null || true)"
  export BATS_LIB_PATH="${BATS_LIB_PATH}:${TEST_BREW_PREFIX}/lib:/usr/lib/bats"
  bats_load_library bats-assert
  bats_load_library bats-file
  bats_load_library bats-support

  export DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." >/dev/null 2>&1 && pwd)"
  export PROJNAME="test-$(basename "${GITHUB_REPO}")"
  mkdir -p "${HOME}/tmp"
  export TESTDIR="$(mktemp -d "${HOME}/tmp/${PROJNAME}.XXXXXX")"
  export DDEV_NONINTERACTIVE=true
  export DDEV_NO_INSTRUMENTATION=true
  ddev delete -Oy "${PROJNAME}" >/dev/null 2>&1 || true
  cd "${TESTDIR}"
  run ddev config --project-name="${PROJNAME}" --project-tld=ddev.site
  assert_success
  run ddev start -y
  assert_success
}

health_checks() {
  run ddev add-on list --installed
  assert_success
  assert_output --partial "ddev-codex"
  run ddev exec -s codex codex --version
  assert_success
  assert_output --partial "codex"
  # The generated system config holds the baked defaults and the MCP server.
  run ddev exec -s codex grep -q 'sandbox_mode = "danger-full-access"' /etc/codex/config.toml
  assert_success
  run ddev exec -s codex grep -q '^\[mcp_servers.playwright\]' /etc/codex/config.toml
  assert_success
  # Codex itself parses the layered config without errors.
  run ddev exec -s codex codex mcp list
  assert_success
  assert_output --partial "playwright"
  # Credentials point at the shared host directory.
  run ddev exec -s codex readlink /home/codex/.codex/auth.json
  assert_output "/host-codex-config/auth.json"
  # The git-policy hook from agents-sync blocks commits by default, with the
  # reason on stderr and exit code 2 (what Codex needs to block).
  run ddev exec -s codex bash -c 'jq -r ".hooks.PreToolUse[0].hooks[0].command" /etc/codex/hooks.json > /tmp/h.sh && printf "%s" "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m x\"}}" | bash /tmp/h.sh'
  assert_failure 2
}

teardown() {
  set -eu -o pipefail
  ddev delete -Oy "${PROJNAME}" >/dev/null 2>&1
  if [ -n "${GITHUB_ENV:-}" ]; then
    [ -e "${GITHUB_ENV:-}" ] && echo "TESTDIR=${HOME}/tmp/${PROJNAME}" >> "${GITHUB_ENV}"
  else
    [ "${TESTDIR}" != "" ] && rm -rf "${TESTDIR}"
  fi
}

@test "install from directory" {
  set -eu -o pipefail
  echo "# ddev add-on get ${DIR} with project ${PROJNAME} in $(pwd)" >&3
  run ddev add-on get "${DIR}"
  assert_success
  run ddev restart -y
  assert_success
  health_checks
}

# bats test_tags=release
@test "install from release" {
  set -eu -o pipefail
  echo "# ddev add-on get ${GITHUB_REPO} with project ${PROJNAME} in $(pwd)" >&3
  run ddev add-on get "${GITHUB_REPO}"
  assert_success
  run ddev restart -y
  assert_success
  health_checks
}

# bats test_tags=command
@test "command and argument handling" {
  set -eu -o pipefail
  run ddev add-on get "${DIR}"
  assert_success
  run ddev restart -y
  assert_success
  run ddev codex --version
  assert_success
  run ddev cx --version
  assert_success
  # Captured output must not carry the tab title escape sequences.
  refute_output --partial $'\033]0;'
  run ddev codex test -f /.dockerenv
  assert_success
}

#!/usr/bin/env bash
# Merges the latest chainguard-forks/ingress-nginx tag of the current line (controller-v<major.minor>.*), sets
# VERSION to that tag (<tag>-SNAPSHOT) and BUILDTOOL_IMAGE to its GOLANG_VERSION, and adds its CHANGELOG.md section.
# Idempotent: run it again after resolving a conflict, or to check that the branch is up to date.
# Procedure: stratio/README.md, "Syncing with upstream".
#   stratio/sync-upstream.sh            # line taken from VERSION (1.15.20-SNAPSHOT -> controller-v1.15.*)
#   LINE=1.16 stratio/sync-upstream.sh  # move to another line
set -euo pipefail

UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/chainguard-forks/ingress-nginx.git}"
cd "$(git rev-parse --show-toplevel)"

if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  echo "The working tree has changes: commit or stash them first." >&2
  exit 1
fi

current=$(<VERSION)
current="${current%-SNAPSHOT}"
line="${LINE:-${current%.*}}"

# Upstream tags go to their own namespace, so they never end up in Stratio/ingress-nginx.
git fetch --quiet --no-tags "${UPSTREAM_URL}" \
  "+refs/tags/controller-v${line}.*:refs/upstream-tags/controller-v${line}.*"
latest=$(git for-each-ref --sort=-v:refname --count=1 --format='%(refname:lstrip=2)' \
  "refs/upstream-tags/controller-v${line}.*")
if [[ -z "${latest}" ]]; then
  echo "No controller-v${line}.* tag in ${UPSTREAM_URL}" >&2
  exit 1
fi
new="${latest#controller-v}"
tag="refs/upstream-tags/${latest}"

merged=
if ! git merge-base --is-ancestor "${tag}" HEAD; then
  # Upstream files that stratio/ depends on: listed before merging, so that a conflict does not hide them.
  changed=$(git diff --name-only "$(git merge-base HEAD "${tag}")" "${tag}" -- \
    Makefile build/build.sh rootfs/Dockerfile images/nginx/rootfs/Dockerfile \
    images/kube-webhook-certgen/rootfs/Dockerfile charts/ingress-nginx/values.yaml .github/workflows)
  if [[ -n "${changed}" ]]; then
    printf 'Review these upstream changes in the PR, stratio/ depends on them:\n%s\n\n' "${changed}"
  fi
  if ! git merge --no-ff --no-edit -m "Merge ${latest} from chainguard-forks/ingress-nginx" "${tag}"; then
    cat >&2 <<EOF

Conflict merging ${latest}. Stratio only adds files, plus the first line of the Makefile
(-include stratio/stratio.mk), and renames upstream's Changelog.md to CHANGELOG.md: keep upstream's version
of everything else and that line (and upstream's changes to Changelog.md in CHANGELOG.md). Then:
  git add -A && git commit --no-edit && stratio/sync-upstream.sh
EOF
    exit 1
  fi
  merged=1
fi

# After a final release hose sets VERSION to the next patch, which upstream may not have tagged yet: never go back.
if [[ "$(printf '%s\n' "${current}" "${new}" | sort -V | tail -n 1)" != "${current}" ]]; then
  echo "${new}-SNAPSHOT" > VERSION
fi
go_version=$(<GOLANG_VERSION)
sed -i -E "s/^([[:space:]]*BUILDTOOL_IMAGE = 'golang:)[^']+'/\1${go_version}'/" Jenkinsfile
# hose only releases a version whose "## <version> (upcoming)" section in CHANGELOG.md lists something.
if [[ "$(<VERSION)" == "${new}-SNAPSHOT" ]] && ! grep -q "^## ${new//./\\.} (" CHANGELOG.md; then
  awk -v entry="## ${new} (upcoming)\n\n* Sync with chainguard-forks/ingress-nginx ${latest}\n" \
    '!done && /^## / { print entry; done = 1 } { print } END { if (!done) print "\n" entry }' \
    CHANGELOG.md > CHANGELOG.md.new
  mv CHANGELOG.md.new CHANGELOG.md
fi

if ! git diff --quiet -- VERSION Jenkinsfile CHANGELOG.md; then
  git commit --quiet -m "Build ${latest}: VERSION $(<VERSION), golang ${go_version}" VERSION Jenkinsfile CHANGELOG.md
elif [[ -z "${merged}" ]]; then
  echo "Up to date with ${latest} (VERSION $(<VERSION))."
  if [[ "${current}" != "${new}" ]]; then
    echo "VERSION is the next patch set by the last release, not an upstream tag yet: there is nothing to release."
  fi
  exit 0
fi
echo "Synced with ${latest}: VERSION $(<VERSION), BUILDTOOL_IMAGE golang:${go_version}."

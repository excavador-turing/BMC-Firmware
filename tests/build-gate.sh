#!/bin/sh
#
# Contract tests for scripts/build-gate.sh, the decision build.yml's `gate`
# job makes: does this push or pull request change anything that reaches the
# board, or is it docs, tests and dashboards that a two-hour build cannot
# see.
#
# The rule that matters is the asymmetry. Building needlessly costs minutes;
# skipping wrongly ships an image nobody built. So most of these assert a
# BUILD, and the few that assert a skip are each the only thing between a
# docs-only change and a full build.
#
# It runs against a scratch git repository: no network, no GitHub, no root.
#
# Run:  sh tests/build-gate.sh      (any POSIX sh; checks.yml also runs ash)
#
set -u

cd "$(dirname "$0")/.." || exit 1
SCRIPT=${SCRIPT:-$PWD/scripts/build-gate.sh}
if [ ! -f "$SCRIPT" ]; then
	echo "cannot find $SCRIPT" >&2
	exit 2
fi

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT INT TERM
R=$WORK/repo
git init -q "$R" || exit 2

g() { git -C "$R" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }

# commit <message> <file>...   appends a line to each file; prints the new HEAD
commit() {
	msg=$1
	shift
	for f in "$@"; do
		mkdir -p "$R/$(dirname "$f")"
		echo "$msg" >> "$R/$f"
	done
	g add -A
	g commit -q -m "$msg" || exit 2
	g rev-parse HEAD
}

# A linear history on the default branch, then branches that leave it.
BASE=$(commit base src/main.c README.md)
DOCS=$(commit docs README.md docs/guide.md notes.md tests/x.sh dashboards/d.json LICENSE .github/workflows/checks.yml)
IMG=$(commit image scripts/configure.sh)
WF=$(commit workflow .github/workflows/build.yml)
TOP=$WF
DEFAULT=$(g rev-parse --abbrev-ref HEAD)

# pull request heads: docs only, code, and a docs-only branch cut BEFORE the
# default branch gained scripts/configure.sh
g checkout -q -b pr-docs "$TOP"
PR_DOCS=$(commit "pr docs" README.md docs/more.md)
g checkout -q -b pr-code "$TOP"
PR_CODE=$(commit "pr code" tp2bmc/package/bmcd/bmcd.mk README.md)
g checkout -q -b pr-old "$DOCS"
PR_OLD=$(commit "pr old" README.md)
g checkout -q "$DEFAULT"

ZERO=0000000000000000000000000000000000000000
BOGUS=1111111111111111111111111111111111111111

# expect <true|false> <what> <EVENT> <REF> <BEFORE> <SHA> <PR_BASE> <PR_HEAD>
expect() {
	want=$1 what=$2
	got=$(cd "$R" && EVENT=$3 REF=$4 BEFORE=$5 SHA=$6 PR_BASE=$7 PR_HEAD=$8 sh "$SCRIPT" 2>/dev/null)
	case "$got" in
	"$want":*) ok "$what" ;;
	*) bad "$what: wanted $want, got '$got'" ;;
	esac
}
push() { expect "$1" "$2" push "${5:-refs/heads/hive}" "$3" "$4" "" ""; }
pr() { expect "$1" "$2" pull_request refs/pull/1/merge "" "$TOP" "$3" "$4"; }

echo "1. a push: docs, tests and dashboards do not build"
push false "docs, tests, a dashboard, LICENSE and checks.yml only" "$BASE" "$DOCS"
push true "a build script among the changes" "$DOCS" "$IMG"
push true "docs and a build script together" "$BASE" "$IMG"
push true "build.yml itself" "$IMG" "$WF"

echo "2. a push: the patterns are anchored"
BASE2=$TOP
A=$(commit anchored src/tests/helper.c)
push true "src/tests/ is not tests/" "$BASE2" "$A"
B=$(commit anchored src/dashboards/x.c)
push true "src/dashboards/ is not dashboards/" "$A" "$B"
C=$(commit anchored notes.md.bak)
push true "notes.md.bak is not a .md file" "$B" "$C"
D=$(commit anchored .github/workflows/upstream-watch.yml)
push true "another workflow than checks.yml" "$C" "$D"

echo "3. a push: every uncertain case builds"
push true "a tag, whatever it changed" "$BASE" "$DOCS" refs/tags/v1.0.0
push true "an all-zero before (a new branch)" "$ZERO" "$DOCS"
push true "an empty before" "" "$DOCS"
push true "a before that does not exist (a force push)" "$BOGUS" "$DOCS"
push true "an empty diff" "$DOCS" "$DOCS"

echo "4. a pull request: the same rule, base...head"
pr false "a docs-only pull request" "$TOP" "$PR_DOCS"
pr true "a pull request that touches a package" "$TOP" "$PR_CODE"
# The default branch has gained scripts/configure.sh since this branch left
# it. Base..head (two dots) would see that and build; base...head sees only
# what the pull request itself changed.
pr false "a docs-only branch cut before the base gained code" "$TOP" "$PR_OLD"

echo "5. a pull request: every uncertain case builds"
# HEAD of the scratch repository is the default branch, a descendant of the
# docs-only pull request's base, so an empty base that git reads as
# "HEAD...head" would see only the docs and skip. It must not get that far.
pr true "no base" "" "$PR_DOCS"
pr true "no head" "$TOP" ""
pr true "a base that does not exist" "$BOGUS" "$PR_DOCS"
pr true "a head that does not exist" "$TOP" "$BOGUS"
pr true "an empty diff" "$TOP" "$TOP"

echo "6. nothing but a push or a pull request is ever skipped"
expect true "a schedule" schedule refs/heads/hive "" "$DOCS" "$BASE" "$DOCS"
expect true "a schedule, with a docs-only diff in every field" schedule refs/heads/hive "$BASE" "$DOCS" "$TOP" "$PR_DOCS"
expect true "a workflow_dispatch" workflow_dispatch refs/heads/hive "$BASE" "$DOCS" "$TOP" "$PR_DOCS"
expect true "an event it has never heard of" release refs/heads/hive "$BASE" "$DOCS" "" ""
expect true "no event at all" "" "" "$BASE" "$DOCS" "" ""

echo "7. the answer is one line, the verdict first"
got=$(cd "$R" && EVENT=push REF=refs/heads/hive BEFORE=$BASE SHA=$IMG PR_BASE='' PR_HEAD='' sh "$SCRIPT" 2>/dev/null)
n=$(printf '%s\n' "$got" | wc -l | tr -d ' ')
[ "$n" = 1 ] && ok "one line on stdout" || bad "stdout was $n lines: $got"
case "$got" in true:*) ok "starts with the verdict" ;; *) bad "does not start with true: or false: ($got)" ;; esac

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]

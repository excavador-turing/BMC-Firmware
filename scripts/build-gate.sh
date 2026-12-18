#!/bin/sh
# shellcheck shell=sh
#
# Does this run need a build?  (Called by the `gate` job of build.yml.)
#
# CHANGELOG.md states the policy this enforces: "a two-hour Buildroot run for
# a file that never reaches the board is waste." It lives in a script, and not
# in the workflow, so tests/build-gate.sh can run every branch of it; until it
# did, the rule below was something nothing checked.
#
# Prints ONE line on stdout, "true: <why>" or "false: <why>", and exits 0
# whatever happens. The list of paths that can change the image goes to
# stderr. The caller treats a non-zero exit or an unreadable line as "true".
#
# Fails OPEN in every uncertain case -- a tag, a workflow_dispatch, a
# schedule, a new branch, a force push, a pull request with no base to
# compare against, an unreadable diff -- because a build that runs needlessly
# costs time, and one that is skipped wrongly ships an untested image. Tags
# always build, so a release can never be skipped by this, whatever it
# decides. A schedule always builds because its whole job is to refresh the
# caches of the default branch.
#
# Inputs, from the environment (build.yml passes them from the event):
#   EVENT     github.event_name
#   REF       github.ref
#   BEFORE    github.event.before                   (push)
#   SHA       github.sha                            (push)
#   PR_BASE   github.event.pull_request.base.sha    (pull_request)
#   PR_HEAD   github.event.pull_request.head.sha    (pull_request)
# Run from inside the checkout, which needs the full history (fetch-depth 0).
set -u

EVENT=${EVENT:-}
REF=${REF:-}
BEFORE=${BEFORE:-}
SHA=${SHA:-}
PR_BASE=${PR_BASE:-}
PR_HEAD=${PR_HEAD:-}

decide() {
	printf '%s: %s\n' "$1" "$2"
	exit 0
}

case "$EVENT" in
push)
	case "$REF" in refs/tags/*) decide true "a tag always builds";; esac
	case "$BEFORE" in ""|0000000000000000000000000000000000000000)
		decide true "no previous commit to compare against";; esac
	changed=$(git diff --name-only "$BEFORE" "$SHA") \
		|| decide true "could not read the diff"
	;;
pull_request)
	# Base...head, three dots: what the pull request ADDS to the point where
	# it left the base. Two dots would also count everything the base gained
	# since, and a docs-only change on a branch cut last week would build
	# because somebody else's code landed on hive in between.
	[ -n "$PR_BASE" ] && [ -n "$PR_HEAD" ] \
		|| decide true "no base to compare the pull request against"
	changed=$(git diff --name-only "$PR_BASE...$PR_HEAD") \
		|| decide true "could not read the diff"
	;;
*)
	decide true "not a push or a pull request ($EVENT)"
	;;
esac

[ -n "$changed" ] || decide true "empty diff"

# Anything NOT matching these can change the image, so it builds.
relevant=$(printf '%s\n' "$changed" | grep -vE \
	'^(dashboards/|tests/|\.github/workflows/checks\.yml$|.*\.md$|LICENSE$)' || true)
if [ -z "$relevant" ]; then
	decide false "nothing changed that reaches the board"
fi
echo "these can change the image:" >&2
printf '%s\n' "$relevant" | sed 's/^/  /' >&2
decide true "$(printf '%s\n' "$relevant" | wc -l | tr -d ' ') path(s) reach the board"

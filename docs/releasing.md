# Releasing a firmware

Workflows do the typing. A person decides four things, and nothing else releases
anything:

| Decision | How it is made |
|---|---|
| A fix goes out as a patch release of `bmcd`, `tpi` or `BMC-UI` | by merging it, with an entry under `Fixed` or `Security` |
| A feature goes out as a minor or major release of a component | by starting `cut-release.yaml` there |
| New components go into the next firmware | by merging the pull request `Pins: ...` here |
| A firmware is released | by testing a candidate on a real board, starting `final-release.yaml` and approving it |

## The way of a fix

1. It is merged in a component. The next night `cut-release.yaml` there tags a
   patch release, and `release.yaml` builds it. `RELEASING.md` in each component
   has the details.
2. The next morning `component-pins.yaml` here sees the release. It moves the
   pin, measures the sum, adds a line under `### Components` in `CHANGELOG.md`
   and opens a pull request.
3. A person presses "Approve workflows to run" there, reads it and merges it.
   GitHub does not start the checks by itself on a pull request that a workflow
   opened.
4. The merge tags a candidate, `vX.Y.Z-rc.N`, and `build.yml` publishes it as a
   pre-release. Boards on the `stable` channel do not see it. **Boards on the
   `edge` channel do.**
5. A person flashes the candidate and checks it (below), and then:

       gh workflow run final-release.yaml --repo excavador-turing/BMC-Firmware -f candidate=vX.Y.Z-rc.N

   and approves the run. It writes the changelog heading, tags `vX.Y.Z`, and
   `build.yml` publishes it.

A change in this repository that is not a pin gets no candidate by itself. Tag
one when you want to test it:

    gh workflow run candidate.yaml --repo excavador-turing/BMC-Firmware

`-f version=X.Y.Z` names the number. Without it a patch follows from fixes and
patch releases of the components, a minor from anything else.

## Before you approve

On a real board, with the candidate and not with a local build:

- the update from the last release passes the promotion gate, and
  `/etc/os-release` names the candidate;
- the nodes kept running, if the board is one where they should;
- what the changelog says is fixed is fixed, on the board;
- the changelog says which board revisions this was tested on, and which not.

For v2.4 boards, write a short post in
[the discussion for testers](https://github.com/excavador-turing/BMC-Firmware/discussions/283)
for each candidate: what is new, and how to check it. Do not wait for an answer
unless the change can cut node power on v2.4. Thank the testers in the changelog.

## "Every pin is the latest"

`tests/pins-are-current.sh` refuses a firmware tag when a component is newer
than its pin. The workflows ask it before they tag, so a stale pin costs a
message and not a tag without a release.

`bmcd` and `tpi` are compared with the tip of their `hive`, not with their last
release. So:

- A commit there that does not change the program (a workflow, a README) makes
  the pin stale too. `component-pins.yaml` takes such commits along with the next
  release. To take them now:
  `gh workflow run component-pins.yaml --repo excavador-turing/BMC-Firmware -f tips=true`
- A fix or a feature that is merged and not released there blocks a firmware
  release. Release it first. That is the rule doing its work.
- A component that is released between the candidate and the approval blocks the
  final release. The pin moves, there is a new candidate, and that one is tested.

## When something does not work

- *The toolchain image is missing* (`cannot pull ghcr.io/...`): a toolchain input
  changed. Run `build.yml` once on `hive`, then `component-pins.yaml` again.
- *A pins pull request has a conflict in `CHANGELOG.md`*: close it and start
  `component-pins.yaml` by hand.
- *A tag is there and nothing was built*:
  `gh workflow run build.yml --repo excavador-turing/BMC-Firmware --ref vX.Y.Z -f logLevel=info`
- *Stop everything*: set the repository variable `AUTO_RELEASE` to anything but
  `true`. The schedules and the automatic candidate stop; starting by hand still
  works.
- *Without the workflows*: `just bump-pins` moves the pins and measures the sums,
  and a tag pushed by a person is built as it always was. The rule about a test on
  a real board is the same.

## Traps

- *The site shows the version as "not released"*: its hourly job ran after the
  changelog heading was written and before the files were published. It corrects
  itself at the next run after the release.
- *A site pull request shows no checks at all*: the hourly job committed to
  `main` and the branch has a conflict. `gh pr view --json mergeable` says so.
  Make a new branch from `main`; do not force-push.
- *The test passed, but does it prove anything?* Put the old code back and watch
  the test fail. Test the type the endpoint takes, not only the inner struct.
- *Is the published sum right?* Download the file and sum it yourself.
- *Is the update really running?* "Done" from `tpi firmware` means written, not
  running. `/mnt/overlay/postupdate.log` on the board has the verdict.

## Settings this needs

Set once by an owner of the organisation; no secret and no token is stored.

- `AUTO_RELEASE` = `true` as a repository variable here, in `bmcd`, in `tpi` and
  in `BMC-UI`.
- Actions, General: "Allow GitHub Actions to create and approve pull requests",
  for the organisation and here.
- The environment `firmware-release` here, with a required reviewer and only the
  branch `hive`. `final-release.yaml` refuses to run without a reviewer.

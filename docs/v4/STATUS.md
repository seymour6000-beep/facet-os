# Vertex OS 4.0.0: build status

Branch `release/4.0.0`. Nothing is merged, tagged or released until Greg says to send it.
Plan: session 1 (Wed Dec 23, 3 am Halifax), session 2 (Wed Dec 23, 2 pm), session 3 (Thu Dec 24, 3 am) finishes and tells Greg.

## Blocker (session 1)
- **This run had no GitHub access to seymour6000-beep/facet-os** (the scheduled task wasn't given the repo).
  Cloning works (public), but push, issues and pull requests were refused by the git proxy. So:
  - the branch could not be pushed; the work is handed over as a patch series (see "Hand-off" below);
  - open GitHub issues could not be read (the review below is of the code only);
  - no draft PR / trial build could be started.
- Greg was notified at ~3:05 am. Fix: in a new claude.ai chat, add the repo with push access and recreate the three scheduled tasks there.

## Done and tested
(see sections below; `bash tests/run-all.sh` green unless noted)

## In progress

## Left to do

## Bug fixes (4.0.0)

## Choices made on Greg's behalf ("just do the recommended option")

## Hand-off

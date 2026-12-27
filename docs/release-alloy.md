# Releasing Alloy 1.0.0

Only when Greg says he's ready. Until then: nothing here is run, and `main` stays Vertex.

1. **Alloy**: on the `alloy` branch set `VERSION` (and vertex-core's version) to 1.0.0, write the 1.0.0 notes in `CHANGELOG.md`, push, and wait for a green build. That publishes `alloy-os:review`. Look at its screenshots, then write the built commit in `RELEASE` and push: `release.yml` makes it `alloy-os:stable`, the one PCs get.
2. **Public**: the `alloy-os` package must be public (Packages > alloy-os > Package settings > Change visibility). Run "Check image is public".
3. **Offer**: bring `vertex-alloy-offer` up to date with `main` and merge it. That builds Vertex 6.5.0, which shows "Upgrade to Alloy 1.0.0". It only shows when alloy-os:stable is 1.0.0 or newer, so 0.x builds are never offered.
4. **After the Vertex 6.5.0 build is green** (not before: a new push cancels a running build): merge `alloy` into `main`, with build.yml building from `main`. Daily rebuilds with Bazzite's fixes only run from `main`. Vertex's last image stays where it is, for "Go back to Vertex".

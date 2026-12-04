# Release checklist

The canonical package trees are `portmaster/minecraftbedrock/` and
`portmaster/horizon/`. Do not release from device dumps or extracted archives.

Before tagging:

1. Update `VERSION`, `portmaster/horizon/horizon/PORT_VERSION`,
   `portmaster/horizon/horizon/edition.json`, and compatibility registry, then
   run `python3 scripts/generate_compat_docs.py`.
2. Build pinned arm64/armhf standard clients and the context bridge
   (`crusty-context-v1.so`) with the checked-in container recipes.
3. Run `bash tests/run_all.sh` and `python3 scripts/check_downloader_policy.py`,
   and record the physical acceptance matrix. A testing prerelease may retain
   explicitly disclosed pending R36S/armhf rows; stable publication requires
   every blocking physical matrix session.
   Confirm 1.16.221.01 remains the recommended default, the original
   1.21.51.01 matches its registered no-RenderDragon library SHA-256, and an
   unknown/reuploaded 1.21.51.01 is visibly marked not recommended.
4. Build the release (`minecraftbedrock-standard`, `horizon-aarch64`, and
   `minecraftbedrock-source`) with `scripts/build_releases.py` twice and
   require identical `SHA256SUMS.txt` and `release-index.json` outputs.
5. Run `scripts/check_release_safety.py` on standard, horizon, and source
   archives. Inspect SBOMs and confirm no APKs, game libraries/assets, worlds,
   profiles, credentials, analysis dumps, device backups, or debug binaries.
6. Verify the exact release-index edition, channel, size, SHA-256, and minimum
   updater version for every asset (`minecraftbedrock.standard` and
   `horizon.aarch64` across `stable` and `testing`).
7. Confirm `README.md`, `portmaster/minecraftbedrock/README.md`, and
   `GETTING-BEDROCK-APKS.md` agree on edition names, shared APK path, ABI,
   recommended version, built-in Google Play downloader availability, and legal
   disclaimer. Validate every local link and every release-asset URL.
8. **Install the built archive on every reachable reference device before or
   immediately upon publishing.** Extract the actual zip or update via
   `update_port.sh`, verify launch/UI/input/Horizon on both RG34XX-SP (Knulli)
   and Anbernic RG DS (ROCKNIX), and record the result in release notes and
   `TESTING.md`.

Publish stable/testing assets only after their required gates pass. Keep code
rollback directories and migration recovery manifests until the first clean
launch on each migrated installation.

## After publishing

1. **Set the release as Latest, and confirm it.** `releases/latest` is what the
   repository's own release page and every deep link resolve to. Every
   prerelease must carry the prerelease flag or GitHub hands that badge to the
   newest tag that does not.
2. **Download every published asset and verify its SHA-256** against the
   published `SHA256SUMS.txt` — downloaded back from the release, not compared
   against the local build directory, so the check covers the upload as well as
   the build.
3. **Commit the built `release-index.json` to `main`, and only now.** The
   on-device updater fetches it from
   `raw.githubusercontent.com/<repo>/main/release-index.json`, so the file in
   the repository is the published index — the copy inside the build artifact
   has no effect until it is committed.

   **This step comes last on purpose.** Every row carries an absolute
   `releases/download/<tag>/` URL and the digest of a file that must already be
   there. Commit it before the release is published and every device on the
   channel is pointed at a URL that 404s, on a schedule you do not control;
   commit it before step 2 and a corrupted upload is published as verified.

   Do not hand-edit it: the build emits both channels' rows already, because a
   stable build is run with `--mirror-channel testing`. Check before committing
   that there is exactly one row per edition-and-channel pair —
   `release_select.py` fails on anything else — and that each pair's two rows
   carry the same asset, URL and SHA-256.
4. **Confirm the updater can actually see the release.** Fetch the raw index URL
   above and run `release_select.py <index> <edition> <channel>` for every
   edition (`minecraftbedrock.standard`, `horizon.aarch64`) and channel; each
   must resolve to the new version.

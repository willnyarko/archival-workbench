# Releasing Archival Workbench

Each [Workbench release](https://github.com/willnyarko/archival-workbench/releases) contains the two spreadsheet workflows, label engine, interface and runtimes. Use one stable version, one Workbench signing identity and three ZIPs. Standalone Label Generator has its own repository, key and installer.

## Prepare a release

1. Work from the reviewed Workbench source. Set `VERSION` in [workbench_updates/__init__.py](workbench_updates/__init__.py) to a higher `X.Y.Z` and update [release-notes.txt](release-notes.txt). Keep the launcher protocol compatible with installed copies. Run the [tests](tests/test_updates.py) with Python 3.12, the [locked dependencies](requirements.lock) and pytest.
2. For production, keep a dedicated [Ed25519 key](https://cryptography.io/en/latest/hazmat/primitives/asymmetric/ed25519/) in protected storage. Give the builder and the verification workflow only the **public** key, as 64 lowercase hexadecimal digits. Protect the private key separately. A different public key requires a new trusted manual install. Use a throwaway key pair for rehearsals.
3. Use the [build prerequisites](README.md#building) for each target. The Python and Java paths must match the target processor. Choose a fresh output directory outside the source tree and keep it free of staff files. Set `BUILDS` and `ASSETS` to separate paths under an existing parent. Run the following for each of `mac-arm64`, `mac-x64` and `windows-x64`, setting `TARGET` and the runtime paths each time.

```sh
python build.py --target "$TARGET" --output "$BUILDS/$TARGET" \
  --python-home "$TARGET_PYTHON" --java-home "$TARGET_JRE" \
  --saxon-dir "$SAXON_JARS" --fop-dir "$FOP_DISTRIBUTION" \
  --update-public-key "$ARCHIVAL_WORKBENCH_UPDATE_PUBLIC_KEY"
```

Review platform signing, notarization and distribution requirements before sharing the first installation. The manifest signature authenticates in-app updates only. Ensure the finished bundles pass the inventory and executable checks before signing the manifest. Never modify a ZIP after signing.

Inject `ARCHIVAL_WORKBENCH_SIGNING_KEY` only into the signing process via a secret manager. It expects the 32-byte private seed encoded as hex. Keep it out of arguments, logs, source, archives and Actions. Set `TAG` to the version with a leading `v`, for example `v0.3.0`.

```sh
python release_desktop.py --builds "$BUILDS" --out "$ASSETS" --tag "$TAG"
```

This local command checks all three applications, inventories, dependency locks, shared code, routes and ZIPs. It writes the signed `latest.json` and three `Archival-Workbench-<target>.zip` files to a new directory. It cannot publish anything.

## Verify before publication

On each matching system, exercise the signed assets with the independent public key. This creates an older test copy in a temporary profile and drives the application through deferral, failed startup, recovery, retry and offline label generation. The test routes GitHub requests to the local assets. Omit `--window` for a bridge-only test. Also check an actual first install, file dialogs, saving and printing on staff hardware.

```sh
python -m pytest -q tests/test_updates.py
python tests/verify_update.py --target "$TARGET" --assets "$ASSETS" \
  --public-key "$ARCHIVAL_WORKBENCH_UPDATE_PUBLIC_KEY" --window
```

After approval to stage a draft, use the standalone repository and an existing reviewed tag pointing at the built source. Protect the `workbench-release` environment, limit it to trusted release tags and set its `ARCHIVAL_WORKBENCH_UPDATE_PUBLIC_KEY` variable. The verification workflow must be on the default branch and the tag.

```sh
gh release create "$TAG" --repo willnyarko/archival-workbench --verify-tag --draft \
  --title "Archival Workbench $TAG" --notes-file release-notes.txt \
  "$ASSETS/latest.json" "$ASSETS/Archival-Workbench-windows-x64.zip" \
  "$ASSETS/Archival-Workbench-mac-arm64.zip" "$ASSETS/Archival-Workbench-mac-x64.zip"
gh workflow run verify-desktop.yml --repo willnyarko/archival-workbench --ref "$TAG"
```

The manual workflow checks the draft on [three matching runners](https://docs.github.com/en/actions/reference/runners/github-hosted-runners). The job needs push access for [draft visibility](https://docs.github.com/en/rest/releases/releases#list-releases). It downloads assets and tests them without publishing or signing. Confirm all three jobs ran successfully. A skipped job is insufficient.

## Make the update available

Publish only an approved, tested draft as the latest stable release. Keep every versioned ZIP under its original tag for clients that have already checked. Confirm the [latest asset link](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases) at `https://github.com/willnyarko/archival-workbench/releases/latest/download/latest.json` returns the signed version and check each tagged download against its signed SHA-256 digest. Use a higher patch version for a correction. Never reuse a tag.

Existing installations without this updater require one manual installation from a trusted source. Keep that application in place. Its launcher selects the verified copy in the user's local application data or Application Support folder. A change of installation path starts a separate update history. If the new window does not confirm startup within 90 seconds, the launcher returns to the previous working copy. Use `--no-update-check` to open without a network check.

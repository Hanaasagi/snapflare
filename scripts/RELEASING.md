# Publishing SnapFlare

Run the release commands from a clean `master` checkout on an Apple silicon Mac. Use the same Xcode and local signing identity as for `make app`. Install Python 3, `uv` and GitHub CLI, then sign in with `gh auth login`. Git must be able to push to `origin`, and the GitHub account needs write access to that public repository.

## Preview and publish

```sh
make release -- --patch --dry-run
make release -- --patch
```

The preview computes the version and displays the destination offline. The second command **pushes all local commits on master and the new tag, then publishes a public GitHub Release marked Latest**. Review your pending commits and run `make check` and `make test-release` before publishing.

Replace `--patch` with `--minor`, `--major`, `--build` or an exact version such as `1.1.0`. Keep the separator `--` so Make forwards the options. The release command includes the version bump. If you already ran `make bump` and HEAD still points to that release commit, use `make release -- --resume`.

The script builds the tagged commit in a temporary checkout, leaving the working copy of `.build/app` alone. It checks the app version, source revision, arm64 architecture, local signature and disk image. It keeps the DMG and SHA-256 file under `.build/dmg/<tag>/`. Each build has its own directory, even when the product version stays the same.

After the atomic push, the script creates a draft with English and Chinese installation notes and the SHA-256 checksum. It checks both attachments against GitHub’s digests before publishing, then downloads both public files without credentials and verifies them again. The app is self-signed and has no Apple notarization.

## Review a draft or recover from an interruption

```sh
make release -- 1.1.0 --draft
make release -- --resume
```

The first command pushes the branch and tag and uploads the files, leaving the release unpublished. You can add release highlights on GitHub. Keep the checksum in the notes. The second command publishes that draft.

After a failure, check the last message and `git status`. If the version commit and annotated tag exist at HEAD, keep the checkout and cached files in place. Use `--resume --draft` to stop at the draft or `--resume` to finish publishing. If the bump never ran, fix the problem and repeat the original command.

Resume reuses the cached build, uploads only missing files and stops on conflicting tags or assets. Once public, a release is only verified. A failed public download check does not retract it. If an upload failed with a conflicting attachment, inspect the draft before removing any files. Rebuilding a DMG can change its bytes.

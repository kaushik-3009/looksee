# Contributing

Thanks for helping improve Looksee. Keep changes focused and preserve the app’s local-first privacy model.

## Before opening a pull request

- Build with Xcode 16 or later on macOS 14 or later: `./scripts/build.sh`.
- Run the smoke checks: `./scripts/test.sh` (add `--snapshots build/screenshots` to review UI changes offscreen).
- Exercise affected behavior on a Mac, especially camera, microphone, Photos, permissions, and window placement changes.
- If Swift files were added, renamed, or removed, run `python3 scripts/generate_xcodeproj.py` and include its project updates.
- Check `git diff --check` and describe what changed and how you verified it.

There are no third-party dependencies. Do not add analytics, account requirements, or network access without updating the product’s privacy model and documentation.

## Bug reports

Include your macOS version, steps to reproduce, and expected behavior. Do not attach camera captures or other private media.

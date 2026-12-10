# AgriTwin Android branding

`agritwin/` holds AgriTwin's build-time brand assets, theme, and lightweight
CI checks. Icon source SVGs are in `brand/src/`; CMake's custom icon inputs are
at `brand/agritwin_logo.svg` and `brand/android/drawable/`. The app theme is
`theme.json`.

Android builds run in GitHub Actions with the **AgriTwin Android** workflow.
The workflow passes the branding options to CMake, checks the theme before
configuration, then checks the packaged APK label and package id.

## Merging an upstream QField release

Fetch upstream tags and merge the selected release into this branch:

```sh
git fetch upstream --tags
git merge vX.Y.Z
```

Then review `AGRITWIN_PATCHES.md` and re-check every listed patch against the
new upstream files. Run the local checks documented in the task workflow before
relying on the next Android CI build.

## Release and device verification

- [Release instructions](RELEASING.md)
- [Phase 1 device checklist](DEVICE_CHECKLIST.md)

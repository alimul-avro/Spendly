# Releasing Spendly

Installed apps update themselves only to a release that is signed with the project's own key.

1. Raise the version in `pubspec.yaml` and in `lib/core/app_version.dart`, and describe the changes in the changelog.
2. Push the tag `v<version>`. GitHub builds both apps and creates a **draft** release.
3. On the PC that holds the keys, sign `Spendly-v<version>-android-unsigned.apk` with the Android key
   (`apksigner sign`, see below) as `Spendly-v<version>-android.apk`. Upload it and delete the unsigned file from the draft.
4. Write `SHA256SUMS.txt` with one line for each file (`sha256sum *.zip *.apk`), and sign it:
   `dart run tool/sign_release.dart sign <update.key> SHA256SUMS.txt`. Upload it.
5. Write the release notes, because the app shows them under "What's new". Then publish the draft.

Keep these file names. Installed apps look for them:
`Spendly-v<version>-win64-portable.zip`, `Spendly-v<version>-android.apk` and `SHA256SUMS.txt`.

## The two Android keys

The first Android copies were signed with the debug key of the owner's PC. So that they can update without
losing data, every release is signed with both keys: the old one first, and the release key with the proof that
it follows the old one. Android 13 and newer then use the release key, older versions stay with the old key.
Leaving this out would lock out the installed copies.

`apksigner sign --lineage spendly.lineage --ks spendly-old-debug.keystore --next-signer --ks spendly-release.jks ...`

Both key files and the lineage are in the key folder on the owner's PC and never in this repository.

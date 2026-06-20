# Local Stable Signing

macOS privacy permissions such as Accessibility and Input Monitoring are tied to an app's code signing requirement. Ad-hoc signing changes whenever the binary changes, so macOS can treat every rebuild as a different app and ask for permissions again.

The app already uses a stable bundle identifier, but development builds also need a stable signing identity. `scripts/setup_local_signing.sh` creates a local self-signed Code Signing certificate, stores it in a dedicated keychain, and marks it trusted for code signing.

Run this once on a development machine:

```bash
scripts/setup_local_signing.sh
```

Then build normally:

```bash
scripts/build_app.sh
```

The first build after switching from ad-hoc signing may need one more manual permission grant because macOS sees a new stable identity. Later rebuilds with the same bundle identifier and local signing certificate should keep the existing permission entry.

Permissions can reset again if the bundle identifier changes, the app is signed with a different certificate, the local signing keychain is deleted, or you authorize a different copy of the app at a different path.

The local certificate is stored in:

```text
~/Library/Keychains/lingdong-cursor-dev-signing.keychain-db
```

To use a different identity or keychain:

```bash
CODE_SIGN_IDENTITY="Your Signing Name" CODE_SIGN_KEYCHAIN="/path/to/keychain.keychain-db" scripts/build_app.sh
```

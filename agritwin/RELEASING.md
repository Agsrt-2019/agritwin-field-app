# AgriTwin release

1. Create the signing key once in a private folder outside every repository. Keep its password private and back up the keystore and password file securely.

   ```sh
   mkdir -p ~/.agritwin-keys
   chmod 700 ~/.agritwin-keys
   cd ~/.agritwin-keys
   openssl rand -hex 24 > release.pass
   openssl req -x509 -newkey rsa:4096 -sha256 -days 9125 -nodes -keyout release.key -out release.crt -subj "/CN=AgriTwin/O=AGSRT"
   openssl pkcs12 -export -inkey release.key -in release.crt -name agritwin -out agritwin-release.p12 -passout file:release.pass -keypbe AES-256-CBC -certpbe AES-256-CBC -macalg sha256
   rm release.key
   ```

2. Add repository Actions secrets using the alias `agritwin`:

   ```sh
   base64 -w0 agritwin-release.p12 | gh secret set AGRITWIN_RELEASE_KEYSTORE_B64 -R Agsrt-2019/agritwin-field-app
   tr -d '\n' < release.pass | gh secret set AGRITWIN_RELEASE_KEYSTORE_PASS -R Agsrt-2019/agritwin-field-app
   printf agritwin | gh secret set AGRITWIN_RELEASE_KEY_ALIAS -R Agsrt-2019/agritwin-field-app
   ```

3. Set `APK_VERSION_CODE` using `major * 10000 + minor * 100 + patch`. The tag format is `agritwin-vMAJOR.MINOR.PATCH`; each numeric component must be from 0 through 99. `APP_VERSION` uses `vMAJOR.MINOR.PATCH`, and `APP_VERSION_STR` uses `MAJOR.MINOR.PATCH`. These values come from the tag.

4. Push the version tag to build and publish the APK: `git tag agritwin-v0.1.0 && git push origin agritwin-v0.1.0`. The workflow uploads `agritwin-0.1.0.apk` and attaches it to that tag's GitHub Release. For a manual release, run the workflow with `release` set to true and enter the tag in the `tag` input; the workflow checks out that tag.

5. Before giving the APK to anyone outside AGSRT, make the GPL source available at the matching public tag. This repository is already public. Download the APK artifact and verify its signer with `apksigner verify --print-certs agritwin-0.1.0.apk`; confirm the certificate belongs to AGSRT.

# AgriTwin changes to QField files

AgriTwin is a fork of [QField](https://github.com/opengisch/QField) by OPENGIS.ch (GPL-2.0-or-later).
Our own code lives in `agritwin/` and `.github/workflows/agritwin-*.yml`.
Every change to an upstream QField file is listed here, so each upstream merge knows what to re-check.

| Id | QField file | Why | Re-check after an upstream merge |
|---|---|---|---|
| P0 | `CMakeLists.txt` (after WITH_TEXTTOSPEECH) | `AGRITWIN_BUILD` switch and `AGRITWIN_QFC_URL`, exposed as compile definitions | Block still present after the option list; default OFF |
| P1 | `CMakeLists.txt`; `cmake/Package.cmake`; `platform/android/AndroidManifest.xml.in`; `platform/android/build.gradle.in`; `src/core/platforms/android/qfield_android.h.in`; `src/core/platforms/android/qfandroidplatformutilities.cpp`; `src/service/qfieldcloudservice.cpp`; `src/service/qfieldpositioningservice.cpp` | Add configurable package prefix and apply it to Android package metadata, configured Java locations, ProGuard rules, JNI service class paths, and native JNI exports while keeping the default `ch.opengis` prefix. | Re-run configure with default prefix and with `APP_PACKAGE_PREFIX=com.agsrt`, verify the Android namespace/manifest, Java package directory and JNI service paths/exports, and confirm the default remains `ch.opengis.qfield`. |
| P2 | `CMakeLists.txt`; `cmake/Package.cmake`; `platform/android/res/drawable/splash.xml.in` | Allow an optional splash background colour while retaining the centered app vector icon and upstream default output. | Confirm a non-empty `APP_SPLASH_COLOR` renders behind the centered app icon, and the default configuration generates byte-identical upstream splash XML. |
| P3 | `src/app/main.cpp`; `src/app/CMakeLists.txt` | In AgriTwin builds, load the bundled Google Sans Flex font when `QFIELD_FONT_NAME` is unset and install the AgriTwin English translator after QField translators; package these resources only when `AGRITWIN_BUILD` is ON. | Configure with `AGRITWIN_BUILD=ON`, inspect the generated resource paths `:/agritwin/fonts/GoogleSansFlex.ttf` and `:/agritwin/i18n/agritwin_en.qm`, and verify default builds contain no AgriTwin resources or font/translator behavior. Run `python3 agritwin/tests/check_wording.py` and parse the TS catalog. |

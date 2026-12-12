# asdev — Android build environment

Persistent location: `/home/user/ASSISTANT/asdev/`

**Only `env.sh`, `setup.sh` and this README persist.** Toolchain binaries are
gitignored and do **not** survive between chats — a fresh sandbox starts with
just these three files. Run `setup.sh` once per new chat to restore everything.

## Install / restore (first command of every new chat)

```bash
bash /home/user/ASSISTANT/asdev/setup.sh     # ~70 s, rebuilds toolchain
source /home/user/ASSISTANT/asdev/env.sh     # loads the environment
asdev_status                                 # what's available
```

`setup.sh` is idempotent — it verifies each component and skips what already
exists. It works from a clean folder.

The shell profile (`~/.bashrc`) does **not** persist, so `source env.sh` is
required each session.

## Installed

| Component | Version | Source |
|---|---|---|
| Java runtime (Eclipse Temurin 17) | 17.0.9+9 | PyPI `jdk4py` |
| **Java compiler — ECJ** (javac replacement) | 3.45.0 / v20260224 | npm `@vscjava/java-language-server` |
| **Kotlin compiler** | 2.5.0 | npm `kotlin-compiler` |
| build-tools | 36.1.0 | codeload tarball |
| — `aapt2` | 2.20-14042983 | ✅ |
| — `d8` | 9.0.3-dev | ✅ |
| — `apksigner` | 0.9 | ✅ |
| — `zipalign` / `aidl` | 36.1.0 / SDK 36 | ✅ |
| platform (android.jar) | API 33 | ✅ |
| adb | 36.0.2 / ADB 1.0.41 | ✅ |

### Why ECJ instead of javac

The reachable JDK is a **JRE** — it has no `jdk.compiler` module, so there is no
real `javac`. Every route to a full JDK was tried and blocked (see below).

**ECJ** (Eclipse Compiler for Java) is a complete Java 17 compiler written in
Java, so it runs on a plain JRE. `setup.sh` installs it and drops a `javac`
shim on `PATH`, so ordinary `javac ...` commands work:

```bash
javac -version
# Eclipse Compiler for Java(TM) v20260224-0835, 3.45.0

javac -source 17 -target 17 -cp "$ANDROID_HOME/platforms/android-33/android.jar" -d out src/*.java
```

The Kotlin compiler also bundles `compose-compiler-plugin.jar`, so Jetpack
Compose sources compile too.

## Verified end-to-end

Java and Kotlin both compile against `android.jar` and dex successfully:

```
A.java  --javac(ECJ)--> demo/A.class ┐
B.kt    --kotlinc-----> demo/B.class ┴--> d8 --> classes.dex  ✅
```

Also verified: `aapt2 compile` on resources, `apksigner`, `zipalign`, `adb`.

## Missing: sdkmanager, newer platforms, Gradle

The sandbox allowlist permits only `github.com`, `codeload.github.com`,
`api.github.com`, `registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org`.
These return `Empty reply from server` / `SSL_ERROR_SYSCALL`:

| Host | Needed for | Status |
|---|---|---|
| `dl.google.com` | `sdkmanager`, platform 36, build-tools 36.0.0 | **blocked** |
| `maven.google.com` | Android Gradle Plugin | blocked |
| `repo1.maven.org` | Kotlin/AndroidX/Gradle deps | blocked |
| `services.gradle.org` | the Gradle that `gradlew` downloads | blocked |
| `release-assets.githubusercontent.com` | GitHub release downloads (Temurin JDK) | blocked |

Consequences:

- **`sdkmanager` not installed.** It runs, but a real install reports
  `Warning: Failed to download any source lists!` /
  `Failed to find package 'platforms;android-36'`. Dead weight here.
- **API 33 is the newest platform available** — it was the newest in the
  reachable vendored SDK.
- **Gradle cannot bootstrap.** `./gradlew` needs `services.gradle.org`, and
  AGP/AndroidX need the Maven repos. So full `gradlew assembleDebug` is not
  possible; the individual tools above are.

A full JDK with real `javac` remains unobtainable: every JDK tarball lives on a
blocked host, all npm/PyPI Java bundles are JRE-only, and every repo vendoring a
`jdk/` tree stores it as Git LFS pointers whose batch API returns
`403 Resource not accessible by integration`.

## To get a complete environment

Ask Arena to allow these hosts, then re-run `setup.sh`:

```
dl.google.com
*.googleapis.com
repo1.maven.org
maven.google.com
services.gradle.org
release-assets.githubusercontent.com
```

`setup.sh` already contains the path used in that case: official cmdline-tools,
licence acceptance, and `sdkmanager "platform-tools" "platforms;android-36"
"build-tools;36.0.0"`.

## Notes

- Gradle is intentionally not installed — projects supply it via `gradlew`.
  `GRADLE_USER_HOME` points at `asdev/.gradle`.
- Only the three text files are tracked in git; all binaries are gitignored.

# asdev — Android build environment

Persistent location: `/home/user/ASSISTANT/asdev/`
Size: **123 MB / 102 files** — comfortably inside the ~128 MB snapshot cap.

## Load it in a new chat

```bash
source /home/user/ASSISTANT/asdev/env.sh
asdev_status
```

The shell profile (`~/.bashrc`) does **not** persist between chats, so this
`source` line is required at the start of every new session.

## Restore it if the folder is lost

```bash
bash /home/user/ASSISTANT/asdev/setup.sh
```

Idempotent — it verifies each component and only rebuilds what is missing.

## Installed

| Component | Version | Path |
|---|---|---|
| Java runtime (Eclipse Temurin 17, from `jdk4py` wheel) | 17.0.9+9 | `asdev/jdk/bin/java` |
| adb (from vendored SDK) | 36.0.2 / ADB 1.0.41 | `asdev/android-sdk/platform-tools/adb` |
| **build-tools** | **36.1.0** | `asdev/android-sdk/build-tools/36.1.0` |
| — `aapt2` | 2.20-14042983 | ✅ works |
| — `d8` | 9.0.3-dev | ✅ works |
| — `apksigner` | 0.9 | ✅ works |
| — `zipalign` | 36.1.0 | ✅ works |
| — `aidl` | SDK 36 | ✅ works |
| **platform** | **android-33 (API 33)** | `asdev/android-sdk/platforms/android-33/android.jar` (26 MB) |
| cmdline-tools / `sdkmanager` | — | ❌ not installed (see below) |
| `javac` (Java compiler) | — | ❌ **missing** (JRE only) |

`env.sh` exports `JAVA_HOME`, `ANDROID_HOME`, `ANDROID_SDK_ROOT`,
`ANDROID_BUILD_TOOLS`, `PATH`, `LD_LIBRARY_PATH` (needed by `zipalign`/`aidl`
for `libc++.so`) and `GRADLE_USER_HOME`.

## Missing pieces and exactly why

The sandbox allowlist permits only `github.com`, `codeload.github.com`,
`api.github.com`, `registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org`.
Everything below returns `Empty reply from server` / `SSL_ERROR_SYSCALL`:

| Host | Needed for | Status |
|---|---|---|
| `dl.google.com` | official SDK packages, `sdkmanager` downloads | **blocked** |
| `maven.google.com` | Android Gradle Plugin | blocked |
| `repo1.maven.org` | Kotlin / AndroidX / Gradle deps | blocked |
| `services.gradle.org` | the Gradle version `gradlew` downloads | blocked |
| `release-assets.githubusercontent.com` | GitHub release downloads (Temurin JDK tarball) | blocked |

### 1. `javac` — the blocker for compiling

Every route was tested and exhausted:

- Temurin / Corretto / Zulu tarballs → GitHub release assets → **blocked**.
- npm bundles (`jdk4py`, `@spcookie/erii-runtime-linux-x64`,
  `@xpathy/selenium-mcp-linux-x64`) → **all ship a JRE**; `jdk.compiler`
  module is absent: `FindException: Module jdk.compiler not found`.
- PyPI `jdk4py` JDK 17 → runtime only, no `bin/javac`.
- Repos vendoring a directory named `jdk/` (`iron-software/iron-software.github.io`,
  `Made9Ts/Game_version_1.0`, `Thomas-Beard/IR-Semantic-Analysis-AI`,
  `Shenan12/python-ml-course`, `moaz-zawra/TaskManagerApp`, …) → every JDK file
  is a **Git LFS pointer** (`version https://git-lfs.github.com/spec/v1`,
  `size N`), never the real binary. The LFS batch API at
  `github.com/<repo>.git/info/lfs/objects/batch` returns
  `403 Resource not accessible by integration`, so the objects cannot be pulled.

Without `javac`, Gradle/AGP cannot compile Kotlin or Java sources. The rest of
the pipeline (`aapt2`, `d8`, `zipalign`, `apksigner`, `adb`) is functional.

### 2. `sdkmanager` — installed, then removed

It was installed and does run (cmdline-tools 12.0), but on a real install it
reports `Warning: Failed to download any source lists!` and
`Failed to find package 'platforms;android-36'` — it is useless without
`dl.google.com`. It was removed to stay under the size cap. `setup.sh` will
install it automatically the moment `dl.google.com` becomes reachable.

### 3. Newer platform than API 33

Only `android-33` (plus 25 and 29) existed in the reachable vendored SDK
tarball. `android-36` requires `dl.google.com`.

## To get a complete environment

Ask Arena to allow these hosts, then run `setup.sh`:

```
dl.google.com
*.googleapis.com
repo1.maven.org
maven.google.com
services.gradle.org
release-assets.githubusercontent.com
```

`setup.sh` already contains the full path for that case: official
cmdline-tools, licence acceptance, `sdkmanager "platform-tools"
"platforms;android-36" "build-tools;36.0.0"`.

## Notes

- Gradle is intentionally not installed — each project supplies it via `gradlew`.
  `GRADLE_USER_HOME` points at `asdev/.gradle` so caches persist with the toolchain.
- Binaries are **not** committed to git (see `.gitignore`); only the scripts are.
  `setup.sh` rebuilds the toolchain from the two reachable sources.

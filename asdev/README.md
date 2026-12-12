# asdev — Android build environment

Persistent location: `/home/user/ASSISTANT/asdev/`

**Only `env.sh`, `setup.sh` and this README persist.** Toolchain binaries are
gitignored and do **not** survive between chats — a fresh sandbox starts with
just these three files. Run `setup.sh` once per new chat.

## Install / restore (first command of every new chat)

```bash
bash /home/user/ASSISTANT/asdev/setup.sh     # ~2 min, rebuilds toolchain
source /home/user/ASSISTANT/asdev/env.sh     # loads the environment
asdev_status                                 # what's available
```

`setup.sh` is idempotent and works from a clean folder.

## Installed

| Component | Version | Source |
|---|---|---|
| Java runtime (Temurin 17) | 17.0.9+9 | PyPI `jdk4py` |
| **Java compiler — ECJ** (`javac` shim) | 3.45.0 | npm `@vscjava/java-language-server` |
| **Kotlin compiler** (+ Compose plugin) | 2.5.0 | npm `kotlin-compiler` |
| **sdkmanager** | 4.0.0 | vendored `cmdline-tools/latest` |
| build-tools | 36.1.0 **and** 35.0.0 | vendored SDKs |
| platform | **android-35** (API 35), android-33 | vendored SDKs |
| adb | 36.0.2 / ADB 1.0.41 | ✅ |

Verified working: `aapt2`, `d8`, `apksigner`, `zipalign`, `aidl`, `adb`,
`javac` (ECJ), `kotlinc`, `sdkmanager --list_installed`.

## Usage

```bash
source /home/user/ASSISTANT/asdev/env.sh

java -version
javac -version                    # ECJ 3.45.0
sdkmanager --list_installed       # lists the SDK
adb version

# compile Java and Kotlin against the platform jar
javac -source 17 -target 17 -cp "$ANDROID_JAR" -d out src/*.java
kotlinc -classpath "$ANDROID_JAR" -jvm-target 17 src/*.kt -d out
d8 --lib "$ANDROID_JAR" --output . $(find out -name '*.class')
```

`env.sh` exports `JAVA_HOME`, `ANDROID_HOME`, `ANDROID_PLATFORM`, `ANDROID_JAR`,
`ANDROID_BUILD_TOOLS`, `KOTLIN_HOME`, `ECJ_JAR`, `GRADLE_USER_HOME`, `PATH` and
`LD_LIBRARY_PATH` (needed by `zipalign`/`aidl` for `libc++.so`).

### Why ECJ instead of javac

The reachable JDK is a **JRE** — no `jdk.compiler` module, so no real `javac`.
ECJ is a complete Java 17 compiler written in Java, so it runs on a plain JRE.
`setup.sh` installs it and puts a `javac` shim on `PATH`.

### Why the sdkmanager wrapper

The vendored cmdline-tools are **4.0.0**, which predates the
`--list_installed` flag (added in cmdline-tools 9+). `.shims/sdkmanager`
translates `--list_installed` into `--list` and prints the installed table, so
the documented command works. All other flags pass straight through.

## Still blocked

Allowlist permits only `github.com`, `codeload.github.com`, `api.github.com`,
`registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org`. These return
`Empty reply from server`:

| Host | Needed for |
|---|---|
| `dl.google.com` | `sdkmanager` **installing new** packages |
| `maven.google.com` | Android Gradle Plugin |
| `repo1.maven.org` / `repo.maven.apache.org` | Kotlin/AndroidX/Gradle deps |
| `services.gradle.org`, `plugins.gradle.org` | the Gradle that `gradlew` downloads |
| `release-assets.githubusercontent.com` | GitHub release downloads |
| `media.githubusercontent.com` | Git LFS objects |

Consequences:

- **`sdkmanager` can only list, not install.** Remote fetches give
  `Warning: Failed to download any source lists!`.
- **Gradle cannot bootstrap.** `./gradlew` needs `services.gradle.org`, and
  AGP/AndroidX need the Maven repos, so full `gradlew assembleDebug` is not
  possible — the individual compile/package tools above are.
- **A full JDK with real `javac` is unobtainable**: JDK tarballs live on blocked
  hosts, all npm/PyPI Java bundles are JRE-only, and every repo vendoring a
  `jdk/` tree stores it as Git LFS pointers (`403` from the LFS batch API).

Attempts that failed and are not worth retrying without new egress:

- Vendored `gradle-8.11.1-bin.zip` in `nt8816/sim-bora-piaui` → **LFS pointer**
  (134 bytes). Same for `Project-Flare/frameworks_base-old`; its media endpoint
  is blocked.
- Maven mirrors on GitHub: `gohoski/android-legacy-maven` (AGP 2.3.2 only) and
  `SciAps/nexus` (AGP ≤ 3.2.0, from 2018) — both far too old.
- `khongtenpro1111-cpu/freelance-finance-hub` has platform `android-36.1` and
  build-tools 37.0.0, but its build-tools are **Windows-only** (`.bat`, no Linux
  binaries), so only the platform is usable.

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

`setup.sh` already has the path for that case: official cmdline-tools, licence
acceptance, and `sdkmanager "platform-tools" "platforms;android-36"
"build-tools;36.0.0"`.

## Notes

- Gradle is intentionally not installed — projects supply it via `gradlew`.
  `GRADLE_USER_HOME` points at `asdev/.gradle`.
- Only `env.sh`, `setup.sh`, `README.md`, `.gitignore` are tracked in git.

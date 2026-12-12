# asdev — Android build environment

Persistent location: `/home/user/ASSISTANT/asdev/`
(~72 MB, 196 files — deliberately kept under the ~128 MB / 10,000 file snapshot cap.)

## Load it in a new chat

```bash
source /home/user/ASSISTANT/asdev/env.sh
```

`asdev_status` then prints the state of every tool.

The shell profile (`~/.bashrc`, `~/.profile`) does **not** persist between chats, so
this `source` command is required at the start of each new session.

## Restore it if the folder is lost

```bash
bash /home/user/ASSISTANT/asdev/setup.sh
```

Idempotent, verifies each tool before skipping, and re-fetches from the hosts that
are reachable in this sandbox.

## What is installed

| Component | Version | Path |
|---|---|---|
| Java runtime (Temurin 17, from `jdk4py` wheel) | 17.0.9 | `asdev/jdk` |
| adb (from `adbutils` wheel) | 36.0.0 / ADB 1.0.41 | `asdev/android-sdk/platform-tools/adb` |
| aapt2 (PyPI `aapt2` wheel) | 2.19 | `asdev/android-sdk/build-tools/aapt2-2.19` |

## What is NOT installed, and why

The sandbox egress allowlist permits only:
`github.com`, `codeload.github.com`, `api.github.com`, `registry.npmjs.org`,
`pypi.org`, `files.pythonhosted.org`.

Every Android/Gradle distribution host is blocked at the TCP level
(`Empty reply from server` / `SSL_ERROR_SYSCALL`):

| Host | Needed for | Status |
|---|---|---|
| `dl.google.com` | cmdline-tools, platform-tools, platform, build-tools | blocked |
| `maven.google.com` | Android Gradle Plugin (AGP) | blocked |
| `repo1.maven.org` | Kotlin/AndroidX/Gradle dependencies | blocked |
| `services.gradle.org` | Gradle distribution used by `gradlew` | blocked |
| `release-assets.githubusercontent.com` | GitHub release downloads (Temurin tarball) | blocked |

Consequently these could not be installed:

- **`sdkmanager` / cmdline-tools** — only distributed from `dl.google.com`.
- **Android platform** (`platforms;android-36`) — only from `dl.google.com`.
- **build-tools 36.x** (`d8`, `apksigner`, `zipalign`, modern `aapt2`) — only from `dl.google.com`.
- **A full JDK with `javac`** — every JDK tarball lives on a blocked host. The npm/PyPI
  packages that bundle Java (`jdk4py`, `@spcookie/erii-runtime-linux-x64`,
  `@xpathy/selenium-mcp-linux-x64`) all ship a **JRE only**: `jdk.compiler` is absent,
  so `java -m jdk.compiler/com.sun.tools.javac.Main` fails with
  `FindException: Module jdk.compiler not found`. Gradle/AGP cannot compile without it.

## To finish the setup

Ask the Arena sandbox to allow these hosts, then re-run `setup.sh`:

```
dl.google.com
*.googleapis.com
repo1.maven.org
maven.google.com
services.gradle.org
release-assets.githubusercontent.com
objects.githubusercontent.com
```

With that access, `setup.sh` already contains the code path that installs
cmdline-tools, accepts licences, and runs
`sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0"`.
A full JDK 17 tarball would then be fetched from Temurin instead of the JRE wheel.

## Notes

- Gradle is intentionally not installed: each project supplies it through `gradlew`.
  `GRADLE_USER_HOME` points at `asdev/.gradle` so caches persist with the toolchain.
- Binaries under `asdev/` are **not** committed to git. Only `env.sh`, `setup.sh` and
  this README should be tracked; the toolchain is rebuilt by `setup.sh`.

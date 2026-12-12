#!/usr/bin/env bash
# Reinstall the Android build environment into asdev/ if it is ever lost.
#   bash /home/user/ASSISTANT/asdev/setup.sh
#
# Idempotent: skips anything already installed and verified.
# Only uses hosts reachable from this sandbox:
#   registry.npmjs.org, pypi.org, files.pythonhosted.org, github.com, api.github.com
#
# NOTE ON THE ANDROID SDK: dl.google.com is blocked by the sandbox egress
# allowlist, so sdkmanager cannot run and the official SDK packages
# (platform, build-tools, cmdline-tools) cannot be fetched here. This script
# installs the substitutes that ARE reachable and reports clearly what is
# missing. See README.md in this folder.

set -uo pipefail

ASDEV="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DL="$ASDEV/.downloads"
mkdir -p "$DL" "$ASDEV/jdk" "$ASDEV/android-sdk/platform-tools" \
         "$ASDEV/android-sdk/build-tools" "$ASDEV/android-sdk/cmdline-tools"

say() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[33m[warning]\033[0m %s\n' "$*"; }
die() { printf '\033[31m[error]\033[0m %s\n' "$*"; exit 1; }

# ---------------------------------------------------------------- net probe
say "Probing reachable hosts"
reachable() { curl -s -o /dev/null -w "%{http_code}" --max-time 8 "https://$1/" 2>/dev/null | grep -qE '^(2|3)'; }
for h in registry.npmjs.org pypi.org files.pythonhosted.org github.com api.github.com dl.google.com repo1.maven.org; do
  if reachable "$h"; then echo "  OK      $h"; else echo "  BLOCKED $h"; fi
done

pyurl() { # pypi: version+filename match -> direct files.pythonhosted.org URL
  python3 - "$1" "$2" <<'PY'
import json, sys, urllib.request
pkg, want = sys.argv[1], sys.argv[2]
d = json.load(urllib.request.urlopen(f"https://pypi.org/pypi/{pkg}/json", timeout=20))
for u in d["urls"]:
    if want in u["filename"]:
        print(u["url"]); break
PY
}

# ---------------------------------------------------------------- JDK 17
say "JDK 17 (Temurin, portable)"
if "$ASDEV/jdk/bin/java" -version >/dev/null 2>&1; then
  echo "  already installed: $("$ASDEV/jdk/bin/java" -version 2>&1 | head -n 1)"
else
  # jdk4py ships an Eclipse Temurin runtime as a manylinux wheel.
  jdk_whl="$DL/jdk4py17.whl"
  if [ ! -s "$jdk_whl" ]; then
    echo "  downloading jdk4py 17.0.9.2 (Temurin 17, JRE runtime)"
    curl -L --fail --retry 3 -o "$jdk_whl" \
      "$(pyurl jdk4py/17.0.9.2 manylinux1_x86_64)" || die "jdk4py download failed"
  fi
  rm -rf "$DL/jdk4py_x"
  unzip -q "$jdk_whl" -d "$DL/jdk4py_x" || die "jdk4py unzip failed"
  cp -a "$DL/jdk4py_x/jdk4py/java-runtime/." "$ASDEV/jdk/" || die "jdk copy failed"
  chmod -R +x "$ASDEV/jdk/bin"
  echo "  installed: $("$ASDEV/jdk/bin/java" -version 2>&1 | head -n 1)"
fi
if [ ! -x "$ASDEV/jdk/bin/javac" ]; then
  warn "javac is MISSING - this runtime is a JRE (no jdk.compiler module)."
  warn "Gradle/AGP cannot compile until a full JDK is added (see README.md)."
fi

# ---------------------------------------------------------------- adb
say "Android platform-tools: adb"
if "$ASDEV/android-sdk/platform-tools/adb" version >/dev/null 2>&1; then
  echo "  already installed: $("$ASDEV/android-sdk/platform-tools/adb" version 2>&1 | sed -n 2p)"
else
  # adbutils bundles the real adb binary in its manylinux wheel.
  wheel="$DL/adbutils.whl"
  if [ ! -s "$wheel" ]; then
    echo "  downloading adbutils 2.12.0 (bundles adb)"
    curl -L --fail --retry 3 -o "$wheel" "$(pyurl adbutils/2.12.0 manylinux1_x86_64)" \
      || die "adbutils download failed"
  fi
  rm -rf "$DL/adbutils_x"
  unzip -q "$wheel" -d "$DL/adbutils_x" || die "adbutils unzip failed"
  cp "$DL/adbutils_x/adbutils/binaries/adb" "$ASDEV/android-sdk/platform-tools/adb" || die "adb copy failed"
  chmod +x "$ASDEV/android-sdk/platform-tools/adb"
  echo "  installed: $("$ASDEV/android-sdk/platform-tools/adb" version 2>&1 | sed -n 2p)"
fi

# ---------------------------------------------------------------- aapt2
say "Android build-tools: aapt2"
AAPT2="$ASDEV/android-sdk/build-tools/aapt2-2.19"
if [ -x "$AAPT2" ] && "$AAPT2" version >/dev/null 2>&1; then
  echo "  already installed: $("$AAPT2" version 2>&1 | head -n 1)"
else
  wheel="$DL/aapt2.whl"
  if [ ! -s "$wheel" ]; then
    echo "  downloading aapt2 0.2.1 (PyPI, Linux binary)"
    curl -L --fail --retry 3 -o "$wheel" "$(pyurl aapt2/0.2.1 py3-none-any)" || die "aapt2 download failed"
  fi
  rm -rf "$DL/aapt2_x"
  unzip -q "$wheel" -d "$DL/aapt2_x" || die "aapt2 unzip failed"
  cp "$DL/aapt2_x/aapt2/bin/Linux/aapt2" "$AAPT2" || die "aapt2 copy failed"
  chmod +x "$AAPT2"
  echo "  installed: $("$AAPT2" version 2>&1 | head -n 1)"
fi

# -------------------------------------------------- official SDK (blocked)
say "Official Android SDK packages (cmdline-tools, platform, build-tools)"
if reachable dl.google.com; then
  CT="$ASDEV/android-sdk/cmdline-tools/latest"
  if [ -x "$CT/bin/sdkmanager" ]; then
    echo "  sdkmanager already present"
  else
    echo "  downloading Android command-line tools"
    curl -L --fail --retry 3 -o "$DL/cmdline-tools.zip" \
      https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip \
      || die "cmdline-tools download failed"
    rm -rf "$DL/ct" && mkdir -p "$DL/ct"
    unzip -q "$DL/cmdline-tools.zip" -d "$DL/ct"
    mkdir -p "$CT"
    cp -a "$DL/ct/cmdline-tools/." "$CT/"
  fi
  export JAVA_HOME="$ASDEV/jdk"
  export PATH="$ASDEV/jdk/bin:$PATH"
  yes | "$CT/bin/sdkmanager" --sdk_root="$ASDEV/android-sdk" --licenses >/dev/null 2>&1
  "$CT/bin/sdkmanager" --sdk_root="$ASDEV/android-sdk" \
      "platform-tools" "platforms;android-36" "build-tools;36.0.0" || warn "sdkmanager install failed"
else
  warn "dl.google.com is BLOCKED - cannot install sdkmanager / platform / build-tools."
  warn "Substitutes above are installed instead. Ask for egress access to:"
  warn "  dl.google.com, *.googleapis.com, repo1.maven.org, maven.google.com"
fi

say "Done"
bash -c "source '$ASDEV/env.sh' && asdev_status"

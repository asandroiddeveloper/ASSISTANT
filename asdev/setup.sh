#!/usr/bin/env bash
# Rebuild the Android build environment in asdev/ if it is ever lost.
#   bash /home/user/ASSISTANT/asdev/setup.sh
#
# Idempotent and verifies each piece. Only uses hosts reachable from this
# sandbox: github.com, codeload.github.com, api.github.com,
# registry.npmjs.org, pypi.org, files.pythonhosted.org.
#
# Two independent sources are used:
#   1. PyPI  - Temurin 17 JRE (`jdk4py`) and real adb (`adbutils`)
#   2. GitHub tarball (codeload) - a vendored Android SDK containing
#      build-tools 36.1.0, platforms/android-33 and platform-tools
#
# See README.md for what cannot be installed and why.

set -uo pipefail

ASDEV="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DL="$ASDEV/.downloads"
SDK_TARBALL="https://codeload.github.com/ItzVladik/android-sdk/tar.gz/refs/heads/main"
BT="$ASDEV/android-sdk/build-tools/36.1.0"

mkdir -p "$DL" "$ASDEV/android-sdk"

say()  { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[33m[warning]\033[0m %s\n' "$*"; }
die()  { printf '\033[31m[error]\033[0m %s\n' "$*"; exit 1; }

reachable() { curl -s -o /dev/null -w "%{http_code}" --max-time 8 "https://$1/" 2>/dev/null | grep -qE '^(2|3)'; }
pyurl() {
  python3 - "$1" "$2" <<'PY'
import json, sys, urllib.request
pkg, want = sys.argv[1], sys.argv[2]
d = json.load(urllib.request.urlopen(f"https://pypi.org/pypi/{pkg}/json", timeout=20))
for u in d["urls"]:
    if want in u["filename"]:
        print(u["url"]); break
PY
}

say "Probing hosts"
for h in registry.npmjs.org pypi.org files.pythonhosted.org github.com codeload.github.com dl.google.com; do
  if reachable "$h"; then echo "  OK      $h"; else echo "  BLOCKED $h"; fi
done

# ------------------------------------------------------------------ JDK
say "JDK 17 (Temurin runtime)"
if "$ASDEV/jdk/bin/java" -version >/dev/null 2>&1; then
  echo "  already installed: $("$ASDEV/jdk/bin/java" -version 2>&1 | head -n 1)"
else
  whl="$DL/jdk4py17.whl"
  [ -s "$whl" ] || curl -L --fail --retry 3 -o "$whl" "$(pyurl jdk4py/17.0.9.2 manylinux1_x86_64)" \
      || die "jdk4py download failed"
  rm -rf "$DL/jdk4py_x"; unzip -q "$whl" -d "$DL/jdk4py_x" || die "jdk4py unzip failed"
  mkdir -p "$ASDEV/jdk"
  cp -a "$DL/jdk4py_x/jdk4py/java-runtime/." "$ASDEV/jdk/" || die "jdk copy failed"
  chmod -R +x "$ASDEV/jdk/bin"
  echo "  installed: $("$ASDEV/jdk/bin/java" -version 2>&1 | head -n 1)"
fi
# javac is provided later as an ECJ shim (the JDK itself is a JRE).

# ------------------------------------------------------------------ SDK
say "Android SDK (build-tools 36.1.0, platforms/android-33, platform-tools)"
need_sdk=0
[ -x "$BT/aapt2" ] || need_sdk=1
[ -f "$ASDEV/android-sdk/platforms/android-33/android.jar" ] || need_sdk=1
[ -x "$ASDEV/android-sdk/platform-tools/adb" ] || need_sdk=1

if [ "$need_sdk" -eq 0 ]; then
  echo "  already installed"
else
  if ! reachable codeload.github.com; then die "codeload.github.com unreachable - cannot fetch SDK tarball"; fi
  tgz="$DL/sdk.tgz"
  [ -s "$tgz" ] || { echo "  downloading vendored SDK (~660 MB)"; curl -L --fail --retry 2 -o "$tgz" "$SDK_TARBALL" || die "SDK download failed"; }
  rm -rf "$DL/sdk"; mkdir -p "$DL/sdk"
  tar xzf "$tgz" -C "$DL/sdk" || die "SDK extract failed"
  SRC="$(find "$DL/sdk" -maxdepth 1 -type d -name 'android-sdk-*' | head -n 1)"
  [ -n "$SRC" ] || die "unexpected SDK tarball layout"

  mkdir -p "$ASDEV/android-sdk/build-tools" "$ASDEV/android-sdk/platforms" "$ASDEV/android-sdk/platform-tools"
  cp -a "$SRC/build-tools/36.1.0" "$ASDEV/android-sdk/build-tools/" || die "build-tools copy failed"
  cp -a "$SRC/platforms/android-33" "$ASDEV/android-sdk/platforms/" || die "platform copy failed"
  cp -a "$SRC/platform-tools/." "$ASDEV/android-sdk/platform-tools/" || die "platform-tools copy failed"
  cp -a "$SRC/licenses" "$ASDEV/android-sdk/" 2>/dev/null
  chmod -R +x "$BT" "$ASDEV/android-sdk/platform-tools" 2>/dev/null

  # Trim build-tools to the pieces APK builds need (keeps snapshot small).
  for f in aapt aapt2 aidl d8 apksigner zipalign dexdump split-select core-lambda-stubs.jar \
           source.properties runtime.properties package.xml NOTICE.txt lib; do
    : # keep list below prunes everything else
  done
  find "$BT" -maxdepth 1 ! -name 'aapt2' ! -name 'aidl' ! -name 'd8' ! -name 'apksigner' \
       ! -name 'zipalign' ! -name 'core-lambda-stubs.jar' ! -name 'source.properties' \
       ! -name 'runtime.properties' ! -name 'package.xml' ! -name 'lib' ! -path "$BT" -exec rm -rf {} + 2>/dev/null
  rm -rf "$BT/lib/lint" 2>/dev/null
  find "$BT/lib" -maxdepth 1 -type f ! -name 'd8.jar' ! -name 'apksigner.jar' -delete 2>/dev/null

  # Native tools need libc++; platform-tools ships a compatible copy.
  mkdir -p "$BT/lib64"
  cp "$ASDEV/android-sdk/platform-tools/lib64/libc++.so" "$BT/lib64/" 2>/dev/null

  # Drop platform bulk that builds do not need.
  P="$ASDEV/android-sdk/platforms/android-33"
  find "$P" -maxdepth 1 -type f ! -name 'android.jar' ! -name 'core-for-system-modules.jar' \
       ! -name 'framework.aidl' ! -name 'source.properties' ! -name 'package.xml' -delete 2>/dev/null
  rm -rf "$P/data" "$P/skins" "$P/templates"
  rm -f "$ASDEV/android-sdk/platform-tools/fastboot" "$ASDEV/android-sdk/platform-tools/sqlite3" 2>/dev/null
  rm -rf "$DL/sdk" "$tgz"
  echo "  installed"
fi

# ---------------------------------------------- optional: sdkmanager
# ------------------------------------------------- Java compiler (ECJ)
# The JDK available here is a JRE: it has no jdk.compiler module, so no javac.
# ECJ (Eclipse Compiler for Java) is a complete Java 17 compiler that runs on a
# plain JRE. It is pulled from the Eclipse JDT language-server npm package and
# exposed as a `javac` shim on PATH.
export JAVA_HOME="$ASDEV/jdk"
export PATH="$JAVA_HOME/bin:$PATH"

say "Java compiler (ECJ, javac replacement)"
if [ -f "$BT/lib/ecj.jar" ] && [ -x "$ASDEV/.shims/javac" ]; then
  echo "  already installed: $("$ASDEV/.shims/javac" -version 2>&1 | head -n 1 | cut -c1-60)"
else
  echo "  downloading Eclipse JDT language server (provides ECJ)"
  curl -L --fail --retry 3 -o "$DL/jls.tgz" \
    "https://registry.npmjs.org/@vscjava/java-language-server/-/java-language-server-0.1.2.tgz" \
    || die "JDT language server download failed"
  rm -rf "$DL/jls"; mkdir -p "$DL/jls"; tar xzf "$DL/jls.tgz" -C "$DL/jls"
  ECJ_SRC="$(find "$DL/jls" -name 'org.eclipse.jdt.core.compiler.batch_*.jar' | head -n 1)"
  [ -n "$ECJ_SRC" ] || die "ECJ jar not found in language-server package"
  mkdir -p "$BT/lib"
  cp "$ECJ_SRC" "$BT/lib/ecj.jar" || die "ECJ copy failed"

  mkdir -p "$ASDEV/.shims"
  cat > "$BT/ecj" <<'WRAP'
#!/usr/bin/env bash
# ECJ - Eclipse Compiler for Java. Drop-in javac replacement for this sandbox.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "${JAVA_HOME:-$HERE/../../../jdk}/bin/java" -jar "$HERE/lib/ecj.jar" "$@"
WRAP
  chmod +x "$BT/ecj"

  cat > "$ASDEV/.shims/javac" <<'SHIM'
#!/usr/bin/env bash
# javac shim -> ECJ, because this sandbox's JDK is a JRE with no compiler.
ASDEV="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec "$ASDEV/android-sdk/build-tools/36.1.0/ecj" "$@"
SHIM
  chmod +x "$ASDEV/.shims/javac"
  echo "  installed: $("$ASDEV/.shims/javac" -version 2>&1 | head -n 1 | cut -c1-60)"
fi

# --------------------------------------------------- Kotlin compiler
say "Kotlin compiler"
if [ -x "$ASDEV/kotlin/bin/kotlinc" ] && "$ASDEV/kotlin/bin/kotlinc" -version >/dev/null 2>&1; then
  echo "  already installed: $("$ASDEV/kotlin/bin/kotlinc" -version 2>&1 | head -n 1)"
else
  echo "  downloading kotlin-compiler 2.5.0 (npm)"
  curl -L --fail --retry 3 -o "$DL/kc.tgz" \
    "https://registry.npmjs.org/kotlin-compiler/-/kotlin-compiler-2.5.0.tgz" || die "kotlin-compiler download failed"
  rm -rf "$DL/kc"; mkdir -p "$DL/kc"; tar xzf "$DL/kc.tgz" -C "$DL/kc"
  SRC_KC="$(find "$DL/kc" -maxdepth 2 -type d -name lib | head -n 1)"
  [ -n "$SRC_KC" ] || die "kotlinc lib dir not found"
  mkdir -p "$ASDEV/kotlin/lib" "$ASDEV/kotlin/bin"
  cp -a "$(dirname "$SRC_KC")/bin/." "$ASDEV/kotlin/bin/" 2>/dev/null
  for f in "$SRC_KC"/*; do
    b=$(basename "$f")
    case "$b" in *.klib|*-sources.jar) continue ;; esac
    cp -a "$f" "$ASDEV/kotlin/lib/"
  done
  rm -f "$ASDEV/kotlin/bin"/*.bat "$ASDEV/kotlin/bin/kotlinc-js"* "$ASDEV/kotlin/bin/kotlinc-wasm"* 2>/dev/null
  chmod +x "$ASDEV/kotlin/bin/"* 2>/dev/null
  echo "  installed: $("$ASDEV/kotlin/bin/kotlinc" -version 2>&1 | head -n 1)"
fi

say "cmdline-tools (sdkmanager)"
if reachable dl.google.com; then
  echo "  dl.google.com reachable - installing official cmdline-tools + latest packages"
  CT="$ASDEV/android-sdk/cmdline-tools/latest"
  if [ ! -x "$CT/bin/sdkmanager" ]; then
    mkdir -p "$CT"
    curl -L --fail --retry 3 -o "$DL/ct.zip" \
      https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip || die "cmdline-tools download failed"
    rm -rf "$DL/ct"; mkdir -p "$DL/ct"; unzip -q "$DL/ct.zip" -d "$DL/ct"
    cp -a "$DL/ct/cmdline-tools/." "$CT/"
  fi
  export JAVA_HOME="$ASDEV/jdk"; export PATH="$JAVA_HOME/bin:$PATH"
  yes | "$CT/bin/sdkmanager" --sdk_root="$ASDEV/android-sdk" --licenses >/dev/null 2>&1
  "$CT/bin/sdkmanager" --sdk_root="$ASDEV/android-sdk" \
    "platform-tools" "platforms;android-36" "build-tools;36.0.0" || warn "sdkmanager install failed"
else
  warn "dl.google.com BLOCKED - skipping sdkmanager (it cannot download anything here)."
  warn "Substitutes from the vendored SDK are used instead."
fi

say "Done - environment summary"
bash -c "source '$ASDEV/env.sh' && asdev_status"

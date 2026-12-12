#!/usr/bin/env bash
# Android build environment - source this file.
#   source /home/user/ASSISTANT/asdev/env.sh
# Safe to source repeatedly. Run `asdev_status` to see what is available.

ASDEV="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export ASDEV

# --- JDK 17 (Temurin runtime, portable) ---
export JAVA_HOME="$ASDEV/jdk"
export PATH="$JAVA_HOME/bin:$PATH"

# --- Java compiler ---
# The JDK here is a JRE (no jdk.compiler). ECJ (Eclipse Compiler for Java) is a
# full Java 17 compiler that runs on a plain JRE, exposed as a `javac` shim.
export ECJ_JAR="$ASDEV/android-sdk/build-tools/36.1.0/lib/ecj.jar"

# --- Android SDK ---
export ANDROID_HOME="$ASDEV/android-sdk"
export ANDROID_SDK_ROOT="$ASDEV/android-sdk"
BT="$ANDROID_HOME/build-tools/36.1.0"
export ANDROID_BUILD_TOOLS="$BT"
export ANDROID_PLATFORM="${ANDROID_PLATFORM:-$ANDROID_HOME/platforms/android-35}"
export ANDROID_JAR="$ANDROID_HOME/platforms/android-35/android.jar"
# .shims first: it holds the javac (ECJ) and sdkmanager wrappers.
export PATH="$ASDEV/.shims:$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$BT:$PATH"

# Build-tools native binaries (zipalign, aidl) need libc++.so next to them.
export LD_LIBRARY_PATH="$BT/lib64:$ANDROID_HOME/platform-tools/lib64:${LD_LIBRARY_PATH:-}"

# --- Kotlin compiler 2.5.0 (JVM + Compose plugin) ---
export KOTLIN_HOME="$ASDEV/kotlin"
export PATH="$KOTLIN_HOME/bin:$PATH"

# --- Gradle ---
# Gradle comes from each project's wrapper (./gradlew); nothing installed here.
export GRADLE_USER_HOME="$ASDEV/.gradle"

asdev_status() {
  echo "ASDEV          : $ASDEV"
  echo "JAVA_HOME      : $JAVA_HOME"
  echo "ANDROID_HOME   : $ANDROID_HOME"
  echo "BUILD TOOLS    : $ANDROID_BUILD_TOOLS"
  echo
  printf '%-14s ' java;       java -version 2>&1 | head -n 1
  if javac -version >/dev/null 2>&1; then
    printf '%-14s ' javac; javac -version 2>&1 | head -n 1
  else
    printf '%-14s %s\n' javac "MISSING"
  fi
  printf '%-14s ' adb;        adb version 2>&1 | sed -n 2p
  printf '%-14s ' aapt2;      "$BT/aapt2" version 2>&1 | head -n 1
  printf '%-14s ' d8;         "$BT/d8" --version 2>&1 | head -n 1
  printf '%-14s ' apksigner;  "$BT/apksigner" --version 2>&1 | head -n 1
  printf '%-14s ' zipalign;   ("$BT/zipalign" 2>&1 | head -n 1)
  printf '%-14s %s\n' aidl "$("$BT/aidl" --version 2>&1 | grep -o 'built for platform SDK version.*' | head -n 1)"
  printf '%-14s ' kotlinc; ("$KOTLIN_HOME/bin/kotlinc" -version 2>&1 | head -n 1)
  printf '%-14s ' android.jar; ls -lh "$ANDROID_HOME/platforms/android-35/android.jar" 2>/dev/null | awk '{print $5" (API 35)"}' || echo MISSING
  printf '%-14s ' sdkmanager; (command -v sdkmanager >/dev/null && sdkmanager --version 2>&1 | grep -v Warning | head -n 1) || echo "not installed"
  echo "  platforms:  $(ls "$ANDROID_HOME/platforms" 2>/dev/null | tr '\n' ' ')"
  echo "  build-tools: $(ls "$ANDROID_HOME/build-tools" 2>/dev/null | tr '\n' ' ')"
}

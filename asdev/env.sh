#!/usr/bin/env bash
# Android build environment - source this file.
#   source /home/user/ASSISTANT/asdev/env.sh
#
# Sets JAVA_HOME, ANDROID_HOME, ANDROID_SDK_ROOT, PATH, and GRADLE_USER_HOME.
# Safe to source repeatedly.

ASDEV="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export ASDEV

# --- JDK 17 (Temurin, portable) ---
export JAVA_HOME="$ASDEV/jdk"
export PATH="$JAVA_HOME/bin:$PATH"

# --- Android SDK ---
export ANDROID_HOME="$ASDEV/android-sdk"
export ANDROID_SDK_ROOT="$ASDEV/android-sdk"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/build-tools:$PATH"

# --- Gradle ---
# Gradle comes from each project's wrapper (./gradlew); no standalone install.
# Keep caches inside asdev/ so they survive with the toolchain.
export GRADLE_USER_HOME="$ASDEV/.gradle"
export PATH="$ASDEV/.gradle/bin:$PATH"

# --- Offline-friendly Maven layout (populated by setup.sh where reachable) ---
export MAVEN_LOCAL="$ASDEV/.m2/repository"

asdev_status() {
  echo "ASDEV         : $ASDEV"
  echo "JAVA_HOME     : $JAVA_HOME"
  echo "ANDROID_HOME  : $ANDROID_HOME"
  echo -n "java          : "; java -version 2>&1 | head -n 1 || echo "MISSING"
  echo -n "javac         : "; (javac -version 2>&1 | head -n 1) || echo "MISSING"
  echo -n "adb           : "; (adb version 2>&1 | head -n 2 | tail -n 1) || echo "MISSING"
  echo -n "sdkmanager    : "; (command -v sdkmanager >/dev/null && sdkmanager --version 2>&1 | head -n 1) || echo "MISSING"
  echo -n "aapt2         : "; ("$ANDROID_HOME/build-tools/aapt2-2.19" version 2>&1 | head -n 1) || echo "MISSING"
}

# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# Sourced by bin/talkover and run.sh: where adb is, in $adb, and the Android SDK, in $sdk. $adb is empty without one.
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}
adb=$(whence -p adb) || adb=$sdk/platform-tools/adb
[[ -x $adb ]] || adb=

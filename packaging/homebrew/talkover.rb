# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# The source of Formula/talkover.rb in the tap jeltehomminga/homebrew-tap. For each release, url and sha256
# change there, as RELEASING.md says; keep this copy in step. The sha256 below is a placeholder.
class Talkover < Formula
  desc "Prints what VoiceOver and TalkBack say in iOS and Android apps and on web pages"
  homepage "https://github.com/jeltehomminga/talkover"
  url "https://github.com/jeltehomminga/talkover/releases/download/v0.16.0/talkover-0.16.0.tar.gz"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"
  license "Apache-2.0"

  # Nothing from Homebrew: zsh, bash, lockf, perl and jq come with macOS, jq in /usr/bin since macOS 15.
  depends_on macos: :sequoia

  def install
    libexec.install Dir["*"]
    bin.install_symlink libexec/"bin/talkover"
  end

  def caveats
    <<~EOS
      For iOS, TalkOver also needs what Homebrew cannot install: Xcode 27.2 or later, selected with
      xcode-select, and a simulator runtime of iOS 27.2 or later. Tried on Xcode 27.2 and 27.3,
      with iOS 27.2 and 27.3. To check them, and a booted simulator:
        talkover doctor

      For Android it needs no Xcode, but the Android SDK (platform tools, build tools and a platform),
      a JDK 17 or later, and an emulator with TalkBack, and with Chrome for web pages. Tried on
      Android 17 only, and on no phone.
      To check them:
        talkover doctor --android
      More: https://jeltehomminga.github.io/talkover/android/

      The first walk on each builds what TalkOver needs there, in a folder under:
        $(getconf DARWIN_USER_CACHE_DIR)talkover
    EOS
  end

  test do
    assert_match "Usage:", shell_output("#{bin}/talkover --help")
    walk = libexec/"examples/settings/lines.jsonl"
    assert_match '"type":"same"', shell_output("#{bin}/talkover diff #{walk} #{walk}")
  end
end

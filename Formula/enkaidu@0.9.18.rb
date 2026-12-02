#
# Inspired by github.com/nickthecook/homebrew-crops
#
class EnkaiduAT0918 < Formula
  desc "CLI tool to use self-hosted AI models for local editing and refinement tasks"
  homepage "https://enkaidu.dev"
  url "https://github.com/enkaidu-dev/enkaidu/archive/refs/tags/0.9.18.tar.gz"
  sha256 "c13ccfa7e754a8f118abf9cd7d1328fd3ccd9e61e6b1d6a529d56a56b89ffc84"
  license "MPL-2.0"

  bottle do
    root_url "https://github.com/enkaidu-dev/homebrew-tap/releases/download/enkaidu@0.9.18-0.9.18"
    sha256 arm64_tahoe:  "b85730d87d58a4cddaf22215022f5b3f4a731ecc0485b7fa3911084c02590301"
    sha256 arm64_linux:  "39c58e138411726f4cb69c057f3c6adefafacc2f2afc2b957e272f3ed1975672"
    sha256 x86_64_linux: "90bdaccc116a0ac3bb2e648ee8a93efc38240038af263eba59a92612f8eaed52"
  end

  depends_on "crystal" => :build
  depends_on "node" => :build
  depends_on "bdw-gc"
  depends_on "libevent"
  depends_on "libxml2"
  depends_on "libyaml"
  depends_on "openssl@4"
  depends_on "pcre2"

  depends_on "zlib-ng-compat" if OS.linux?

  conflicts_with "enkaidu", because: "both install the enkaidu executable"

  def install
    # Build the web UI dist
    system("cd webui && npm i && npm run build && cd ..")
    # Skip postinstall since mime_map's script fails
    system("shards", "install", "--production", "--skip-postinstall")
    # Manually run the mime_map code gen
    system("cd lib/mime_map && make gen && cd ..")
    # Now build Enkaidu
    system("shards", "--production", "build", "--release")
    bin.install "bin/enkaidu"
  end

  test do
    system "#{bin}/enkaidu", "--help"
  end
end

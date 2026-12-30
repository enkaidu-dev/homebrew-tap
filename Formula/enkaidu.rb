#
# Inspired by github.com/nickthecook/homebrew-crops
#
class Enkaidu < Formula
  desc "CLI tool to use self-hosted AI models for local editing and refinement tasks"
  homepage "https://enkaidu.dev"
  url "https://github.com/enkaidu-dev/enkaidu/archive/refs/tags/0.10.0.tar.gz"
  sha256 "9ef75b21e224a2da5da4c97f2cc39c729e350da6d1327cddfc2fe5c46d4b6850"
  license "MPL-2.0"

  bottle do
    root_url "https://github.com/enkaidu-dev/homebrew-tap/releases/download/enkaidu-0.10.0"
    sha256 arm64_tahoe:  "0bb613575dbe6ad9051d7827a8a7e70cce548c6eb99d415a2dc060203db8c9ff"
    sha256 arm64_linux:  "7f1910f1c6388e2c69ac4cf8f1aa8070335bb34ed3f8a952a304e524502f4fa0"
    sha256 x86_64_linux: "a22a256ccf5627a39d6010f519acf33a24214d33f5a5dfbe8aaed490c52c8904"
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

  conflicts_with "enkaidu@0.9.19", because: "both install the enkaidu executable"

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

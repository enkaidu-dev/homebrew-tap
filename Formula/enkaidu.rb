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
    root_url "https://github.com/enkaidu-dev/homebrew-tap/releases/download/enkaidu-0.9.19"
    sha256 arm64_tahoe:  "34ff4f3d36091f6962f15faae6c531873a84ace38819a2b9068dd8ed24d373fc"
    sha256 arm64_linux:  "07ae7a5c0ac5305306adc3f22b22e70609bfd11a206c17d110f5340af703be52"
    sha256 x86_64_linux: "fe81c007d1980bc1dd720533a3d2c5df81d6e9c89684e5fc81eca6750db21628"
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

#
# Inspired by github.com/nickthecook/homebrew-crops
#
class EnkaiduAT0919 < Formula
  desc "CLI tool to use self-hosted AI models for local editing and refinement tasks"
  homepage "https://enkaidu.dev"
  url "https://github.com/enkaidu-dev/enkaidu/archive/refs/tags/0.9.19.tar.gz"
  sha256 "e8fa35db178ffcf7c9f7f1f921f08046d0348c900a5dc72bd425fbf025e6aaf8"
  license "MPL-2.0"

  bottle do
    root_url "https://github.com/enkaidu-dev/homebrew-tap/releases/download/enkaidu@0.9.19-0.9.19"
    sha256 arm64_tahoe:  "b1e9959730649516e3f8492394c55c5d5008f8396bf9e8f121fef344986b417b"
    sha256 arm64_linux:  "0958ae1b13ae8014f2763e2b565b1438eda1302dc305074420d86a3429d4d367"
    sha256 x86_64_linux: "4b149f53f9a0e8921aa39be1d2b28e7d1397b75b908c390e7ce6e6b3f7680602"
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

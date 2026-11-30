require "rails_helper"

RSpec.describe UrlNormalizer do
  describe ".normalize" do
    {
      "in the path" => [ "https://a.com/é", "https://a.com/%C3%A9" ],
      "in the query" => [ "https://a.com?q=é", "https://a.com?q=%C3%A9" ],
      "in the fragment" => [ "https://a.com#é", "https://a.com#%C3%A9" ],
      "that are emoji" => [ "https://a.com/😀", "https://a.com/%F0%9F%98%80" ],
      "next to existing escapes" => [ "https://a.com/%2b%C3%a9é?q=%3d", "https://a.com/%2b%C3%a9%C3%A9?q=%3d" ],
      "after a punycode host" => [ "https://xn--bcher-kva.de/é", "https://xn--bcher-kva.de/%C3%A9" ],
      "after an uppercase scheme" => [ "HTTPS://A.com/é", "HTTPS://A.com/%C3%A9" ],
      "after an empty port" => [ "https://a.com:/é", "https://a.com:/%C3%A9" ],
      "after a newline" => [ "https://a.com/\né", "https://a.com/\n%C3%A9" ]
    }.each do |description, (url, normalized)|
      it "encodes non-ASCII characters #{description}" do
        expect(described_class.normalize(url)).to eq(normalized)
      end

      it "leaves its own output unchanged #{description}" do
        expect(described_class.normalize(normalized)).to eq(normalized)
      end
    end

    it "strips surrounding whitespace" do
      expect(described_class.normalize(" https://a.com/é\n")).to eq("https://a.com/%C3%A9")
    end

    [
      "https://a.com/?sig=aB%2b%2F%3d", "HTTPS://A.com/../b//c", "https://a.com:/x", "https://a.com:443/x",
      "https://a.com", "https://a.com?", "https://a.com#", "https://a.com/a b", "https://a.com/\\x", "",
      "https://é.com/é", "https://İ.com/", "https://ｌｏｃａｌｈｏｓｔ/é", "https://u:é@a.com/é",
      "https://a.com:8é/", "https://a.com\\é/", "/é", "a.com/é", "//a.com/é", "mailto:é@a.com", "javascript:é"
    ].each do |url|
      it "leaves #{url.inspect} unchanged" do
        expect(described_class.normalize(url)).to eq(url)
      end
    end

    it "leaves invalid UTF-8 unchanged" do
      url = " https://a.com/\xE9 "

      expect(described_class.normalize(url)).to eq(url)
    end
  end
end

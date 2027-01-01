require "spec_helper"

RSpec.describe Sso::ReturnPath do
  describe ".safe" do
    ["/", "/fr/registrants", "/en/registrants?page=2&q=a%20b", "/%2F%2Fevil.com"].each do |path|
      it "keeps #{path.inspect}" do
        expect(described_class.safe(path)).to eq(path)
      end
    end

    [
      nil, "", "registrants", "//evil.com", "///evil.com", "https://evil.com", "http:/evil.com",
      "javascript:alert(1)", "/\\evil.com", "\\\\evil.com", "/\t/evil.com", "/\n/evil.com",
      " /registrants", "/a b", "/\u0000", "/caf\u00e9", "/\xff".dup.force_encoding("UTF-8"), "@evil.com"
    ].each do |path|
      it "replaces #{path.inspect} with /" do
        expect(described_class.safe(path)).to eq("/")
      end
    end
  end

  describe ".front_page?" do
    it "knows the front page, in any language and with a query" do
      ["/", "/fr", "/fr/", "/?source=mail", "/de?source=mail"].each { |path| expect(described_class.front_page?(path)).to be(true), path }
      ["/fr/registrants", "/frogs", "/welcome/help"].each { |path| expect(described_class.front_page?(path)).to be(false), path }
    end
  end

  describe ".localized" do
    {
      "/" => "/fr",
      "/?source=mail" => "/fr?source=mail",
      "/welcome/help" => "/fr/welcome/help",
      "/en/welcome/help" => "/en/welcome/help",
      "/de" => "/de",
      "/admin" => "/admin",
      "/not/a/page" => "/not/a/page",
      "/tenants" => "/tenants",
      "//evil.com" => "/fr"
    }.each do |path, expected|
      it "makes #{path.inspect} into #{expected.inspect}" do
        expect(described_class.localized(path, "fr")).to eq(expected)
      end
    end

    it "adds nothing for an unknown locale" do
      expect(described_class.localized("/welcome/help", "evil.com")).to eq("/welcome/help")
    end
  end
end

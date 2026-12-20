cask "mobby" do
  version "0.1.0"
  sha256 "REPLACE_WITH_RELEASE_DMG_SHA256"

  url "https://github.com/manav-Mnv/mobby-macos/releases/download/v#{version}/Mobby-#{version}.dmg"
  name "Mobby"
  desc "Lightweight, zero-login macOS notch music controller with live synced lyrics and Lock Screen widget"
  homepage "https://github.com/manav-Mnv/mobby-macos"

  depends_on macos: ">= :sonoma"

  app "Mobby.app"

  caveats <<~EOS
    If this release is ad-hoc signed (prior to Developer ID notarization),
    macOS Gatekeeper may quarantine the app on first launch. You can allow it with:
      xattr -dr com.apple.quarantine "/Applications/Mobby.app"
  EOS

  zap trash: [
    "~/Library/Caches/app.mobby.macos",
    "~/Library/Preferences/app.mobby.macos.plist",
  ]
end

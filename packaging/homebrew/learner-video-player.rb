cask "learner-video-player" do
  version "1.6.0"
  sha256 "f960c203c04ec541c41e4e25aa11579a83f95d97a3f013dfc10067b9132d8ef8"

  url "https://github.com/nixwins/learner-video-player/releases/download/v#{version}/LearnerVideoPlayer-#{version}-arm64.zip"
  name "Learner Video Player"
  desc "Video player with clickable subtitles and translation for language learners"
  homepage "https://github.com/nixwins/learner-video-player"

  depends_on arch: :arm64
  depends_on formula: "ffmpeg"
  depends_on formula: "yt-dlp"

  app "LearnerVideoPlayer.app"

  # The app is signed ad-hoc (no paid Apple certificate), so Gatekeeper would
  # block the first start.
  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/LearnerVideoPlayer.app"]
  end

  zap trash: [
    "~/Library/Preferences/dev.learner.learnerVideoPlayer.plist",
    "~/Library/Application Support/dev.learner.learnerVideoPlayer",
    "~/Library/Caches/dev.learner.learnerVideoPlayer",
  ]
end

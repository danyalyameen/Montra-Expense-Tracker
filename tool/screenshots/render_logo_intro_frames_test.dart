// Renders the logo animation frame by frame, for review.
//
//   flutter test tool/screenshots/render_logo_intro_frames_test.dart \
//     --dart-define=SCREENSHOT_DIR=build/screenshots/logo_intro

import 'render_screenshots_test.dart'
    as shots; // ignore: always_use_package_imports

void main() => shots.renderLogoIntroFrames();

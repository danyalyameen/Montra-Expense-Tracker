// Renders the add menu's opening animation frame by frame, for review.
//
//   flutter test tool/screenshots/render_add_menu_frames_test.dart \
//     --dart-define=SCREENSHOT_DIR=build/screenshots/add_menu

import 'render_screenshots_test.dart'
    as shots; // ignore: always_use_package_imports

void main() => shots.renderAddMenuFrames();

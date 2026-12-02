// android/frog-ferry — the `general/frog-ferry` pond game on Android.
//
// The whole game (pond, boat physics, frog stack, day cycle, HUD) lives in
// `laplaceliu/tycho_examples/general/frog-ferry`; this entry reuses `run()`
// unchanged so there is a single source of truth.
//
// Android adaptations, all handled without game-code changes:
//   * Orientation — the APK manifest locks the activity to `sensorLandscape`
//     (see tools/android/run-example.py APK_ORIENTATION) because the pond is a
//     wide scene that would be cramped in portrait.
//   * Resolution — on-screen the swapchain follows the surface's current extent
//     (the full device resolution) rather than the 800x600 headless target; the
//     camera re-fits its aspect from `framebuffer_size()` every frame, so the
//     view is correct at any size/orientation.
//   * Input — the bridge maps the primary touch to compatible mouse events, so
//     a tap starts/restarts a run (the desktop click path).

///|
async fn main {
  @frog.run()
}

// Entry point for the native backend.
//
// A virtual package can only be overridden once per package, so one package
// cannot name both implementations. The scene therefore lives in the parent
// (`..`), which is target-neutral, and each backend gets a one-line entry point
// that only differs in its `moon.pkg`. `async` is used on both sides because the
// scene has to await the device on a browser and `async fn main` is supported by
// every backend.

///|
async fn main {
  @scene.run()
}

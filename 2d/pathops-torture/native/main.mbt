// Entry point for the native backend. The scene itself is target-neutral and
// lives in the parent package; only the overrides in `moon.pkg` differ.

///|
async fn main {
  @scene.run()
}

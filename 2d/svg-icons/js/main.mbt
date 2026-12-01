// Entry point for the browser backend.
//
// Identical to `../native/main.mbt` except for the overrides in `moon.pkg` --
// which is the point: if this file ever has to know it is in a browser, the
// layering is wrong.

///|
async fn main {
  @scene.run()
}

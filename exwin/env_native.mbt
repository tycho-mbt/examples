// Native target environment and CLI argument accessors for `exwin`.

///|
fn platform_args() -> Array[String] {
  @env.args()
}

///|
fn platform_env_var(key : String) -> String {
  match @env.get_env_var(key) {
    Some(v) => v
    None => ""
  }
}

///|
fn platform_exit(code : Int) -> Unit {
  @env.exit(code)
}

uniffi::setup_scaffolding!();

#[uniffi::export]
pub fn hello(name: String) -> String {
    format!("hello from core, {name}")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hello_names_the_caller() {
        assert_eq!(hello("Mac".into()), "hello from core, Mac");
    }
}

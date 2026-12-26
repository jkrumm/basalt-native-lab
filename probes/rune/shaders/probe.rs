//! `El::shader` runs a WGSL fragment shader of our own over an element.

use rune::{Color, El, ElementShader, ShaderSpec, col, el};

pub fn view() -> El {
    let rings = ShaderSpec::new(
        r#"
        @fragment
        fn fs_main(in: RuneShaderIn) -> @location(0) vec4<f32> {
            let ring = 0.5 + 0.5 * sin(length((in.uv - 0.5) * 2.0) * 24.0);
            return rune_from_srgb(vec4<f32>(ring * in.uv.x, ring * in.uv.y, ring, 1.0));
        }
    "#,
    );
    col().center().child(el().key("rings").size(160.0, 160.0).fill(Color::WHITE).shader(ElementShader::new(&rings)))
}

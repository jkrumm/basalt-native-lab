// Own shaders: react-native-skia compiles an SkSL fragment shader at run time.
import { Canvas, Fill, Shader, Skia } from "react-native-skia";
import { useEffect } from "react";

import type { Props } from "../App";

const effect = Skia.RuntimeEffect.Make(`
  half4 main(float2 p) {
    float2 uv = p / 300.0;
    float rings = 0.5 + 0.5 * cos(distance(uv, float2(0.5)) * 50.0);
    return half4(float3(uv.x, uv.y, 1.0) * rings, 1.0);
  }
`);

export default function Shaders({ say }: Props) {
  useEffect(() => say(effect ? "Skia compiled the SkSL shader" : "Skia refused the SkSL shader"), [say]);
  if (!effect) return null;
  return (
    <Canvas style={{ width: 300, height: 300 }}>
      <Fill>
        <Shader source={effect} uniforms={{}} />
      </Fill>
    </Canvas>
  );
}

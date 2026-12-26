// Drives the probe in the iPhone simulator: `nsh test --target ios`. Each item is pressed, pictured and its
// shown lines logged.
import { open, test } from "nsh/test";

for (const item of ["shaders", "video", "wide-colour", "pdf-quicklook", "text", "share", "keychain"]) {
  test(item, async () => {
    const app = await open("./App.tsx");
    await app.press(`id:${item}`);
    await new Promise((resolve) => setTimeout(resolve, 3000));
    console.log(`PROOFTEXT ${item} ${JSON.stringify(app.texts())}`);
    await app.screenshot(`${item}/proof.png`);
  }, 60_000);
}

import { colorScheme, List, mount, setTheme, signal, Storage, Text, View } from "nsh";
import { Window } from "nsh/desktop";
import { Lab } from "lab-nsh";
import { theme } from "./theme";

const rows = Array.from({ length: 10_000 }, (_, i) => ({ id: i }));

function App() {
  const pressed = signal(0);
  const contrast = signal(false);
  const count = Lab.photoCount(process.dataDir);
  setTheme(theme(false));

  const followContrast = async () => {
    // The stored "contrast" overrides the system's answer, for tests.
    const forced = await Storage.getItem("contrast");
    const next = forced === null ? await Lab.increasedContrast() : forced === "1";
    if (next === contrast()) return;
    contrast.set(next);
    setTheme(theme(next));
  };

  // A component runs once, before its views show: the frame callbacks are what come after them.
  void followContrast();
  setInterval(() => void followContrast(), 1000);
  requestAnimationFrame(() => {
    Lab.ready();
    requestAnimationFrame(() => Lab.presented());
  });
  setTimeout(() => void Lab.viewDump(), 2000);

  return (
    <View class="flex-1 gap-3 bg-background p-4 pt-[env(safe-area-inset-top)] pb-[env(safe-area-inset-bottom)]">
      <Text class="text-2xl font-semibold text-foreground">{`Hello from nsh: ${count} photos`}</Text>
      <Text class="text-muted-foreground">{`Theme ${colorScheme()}${contrast() ? "-contrast" : ""}`}</Text>
      <View class="rounded-xl p-3" style={{ glassEffect: "regular interactive" }}>
        <View
          role="button"
          accessibilityLabel="Count up"
          onPress={() => pressed.update((n) => n + 1)}
          class="items-center rounded-lg bg-primary px-4 py-2 active:opacity-80"
        >
          <Text class="text-primary-foreground">{`Pressed ${pressed()} times`}</Text>
        </View>
      </View>
      <List each={rows} estimatedItemSize={36} style={{ flex: 1 }}>
        {(row) => (
          <View class="bg-card px-3 py-2" accessibilityLabel={`Row ${row().id + 1}`} role="button">
            <Text class="text-card-foreground">{`Row ${row().id + 1}`}</Text>
          </View>
        )}
      </List>
    </View>
  );
}

mount(() => (
  <Window id="main">
    <App />
  </Window>
));

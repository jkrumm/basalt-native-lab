// SH1 to SH4: the app around its four pages. The hello twin starts the same shell with empty ones.
import { type JSX, mount, platform, Text, View } from "nsh";
import { Window } from "nsh/desktop";
import { installActions } from "./actions";
import { MacShell } from "./components/mac-shell";
import { PhoneShell } from "./components/phone-shell";
import { launch, type ScreenId } from "./store";
import { followContrast } from "./theme";

export type Pages = Record<ScreenId, () => JSX.Element>;

function Failure(props: { reason: string }) {
  return (
    <View class="flex-1 items-center justify-center gap-2 bg-background p-8">
      <Text class="text-lg font-semibold text-foreground">The lab did not open</Text>
      <Text class="text-center text-muted-foreground">{props.reason}</Text>
    </View>
  );
}

function App(props: { pages: Pages }) {
  followContrast();
  installActions();
  if (launch.failure) return <Failure reason={launch.failure} />;
  return platform.desktop ? <MacShell pages={props.pages} /> : <PhoneShell pages={props.pages} />;
}

export function start(pages: Pages): void {
  mount(() => (
    <Window id="main">
      <App pages={pages} />
    </Window>
  ));
}

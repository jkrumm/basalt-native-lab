import { cleanup, Text, View } from "nsh";
import { Button, createNavStack, NavPage, NavStack, SplitView, TitleBar, Toolbar } from "nsh/base";
import { Application, currentWindow, Tray } from "nsh/desktop";
import { RECOLOUR } from "../motion";
import type { Pages } from "../shell";
import { goto, launch, screen, SCREENS, toggleScheme } from "../store";
import { Arrival } from "./arrival";
import { SearchField } from "./search-field";
import { Surface } from "./Surface";

const sidebar = createNavStack(["sidebar"]);
const content = createNavStack(["content"]);

/** Inline, because the twin shares this file and nsh ships only files inside an app's own directory. */
const ICON = `data:image/svg+xml,${encodeURIComponent(
  '<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 18 18"><path d="M9 2l6 3.5v7L9 16l-6-3.5v-7zM3 5.5L9 9l6-3.5M9 9v7" fill="none" stroke="#000" stroke-width="1.5" stroke-linejoin="round"/></svg>',
)}`;

/** SH3: the counts, Open and Quit. The window only hides when it closes, so Open always finds it. */
function installTray(): void {
  const win = currentWindow();
  const show = () => win.focus();
  win.on("closePress", () => win.hide());
  cleanup(Application.on("reopen", show));
  Tray.set({
    icon: ICON,
    tooltip: "Basalt Lab",
    menu: [
      { label: summary(), disabled: true },
      { type: "separator" },
      { label: "Open Basalt Lab", onSelect: show },
      { role: "quit" },
    ],
  });
  cleanup(() => Tray.set(null));
}

export function summary(): string {
  return `${launch.photos.toLocaleString("en-US")} photos, ${launch.cards.toLocaleString("en-US")} cards`;
}

function Sidebar() {
  return (
    <Surface testID="sidebar" class="flex-1 border-r border-border" fill="bg-sidebar">
      <TitleBar class="h-[52px]" />
      <View role="tablist" accessibilityLabel="Screens" class="gap-0.5 px-2">
        {SCREENS.map(({ id, title }) => (
          <Button
            testID={`nav-${id}`}
            role="tab"
            accessibilityLabel={title}
            accessibilityState={{ selected: screen() === id }}
            onPress={() => goto(id)}
            class="h-(--control-h) justify-center rounded-md px-3"
            classList={{ "bg-primary": screen() === id }}
            style={RECOLOUR}
          >
            <Text class="text-sm" classList={{ "text-primary-foreground": screen() === id, "text-sidebar-foreground": screen() !== id }}>
              {title}
            </Text>
          </Button>
        ))}
      </View>
    </Surface>
  );
}

function Bar() {
  return (
    <Surface testID="toolbar" class="h-[52px] border-b border-border" fill="bg-background">
      <TitleBar class="h-[52px]">
        <Toolbar accessibilityLabel="Toolbar" class="flex-1 items-center gap-2 px-4">
          <Text class="flex-1 text-base font-semibold text-foreground">
            {SCREENS.find(({ id }) => id === screen())?.title}
          </Text>
          <Button
            testID="scheme"
            accessibilityLabel="Toggle color scheme"
            onPress={toggleScheme}
            class="size-(--control-h) items-center justify-center rounded-lg hover:bg-muted active:opacity-70"
          >
            <Text class="text-base text-foreground">◐</Text>
          </Button>
          <SearchField class="w-60" />
        </Toolbar>
      </TitleBar>
    </Surface>
  );
}

/** SH1 and SH2 on the Mac: the sidebar, and the toolbar over the page on show. */
export function MacShell(props: { pages: Pages }) {
  installTray();
  return (
    <SplitView
      class="flex-1 bg-background"
      columnVisibility="all"
      sidebarWidth={{ min: 200, ideal: 200, max: 200 }}
      sidebar={<NavStack state={sidebar}>{() => <NavPage>{<Sidebar />}</NavPage>}</NavStack>}
      detail={
        <NavStack state={content}>
          {() => (
            // The bar is the page's first child, not its header: a header is read after the content.
            <NavPage>
              <Bar />
              <View class="flex-1 bg-background">
                {SCREENS.map(({ id }) => (
                  <If when={screen() === id}>
                    <Arrival id={id}>{props.pages[id]()}</Arrival>
                  </If>
                ))}
              </View>
            </NavPage>
          )}
        </NavStack>
      }
    />
  );
}

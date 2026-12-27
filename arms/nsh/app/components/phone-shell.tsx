import { computed, token, View } from "nsh";
import { createNavStack, NavPage, NavStack } from "nsh/base";
import { TabBar } from "nsh/mobile";
import type { Pages } from "../shell";
import { goto, screen, type ScreenId, SCREENS, toggleScheme } from "../store";
import { glass } from "../theme";
import { DetailSheet } from "./detail-sheet";
import { Arrival } from "./arrival";
import { SearchField } from "./search-field";

/** One tab: a system navigation bar with the search field and the scheme toggle over its page. */
function Tab(props: { id: ScreenId; title: string; page: Pages[ScreenId] }) {
  const stack = createNavStack(["root"]);
  return (
    <NavStack state={stack} class="flex-1">
      {() => (
        <NavPage
          title={props.title}
          headerTitle={<SearchField class="w-64" />}
          headerStyle={glass() === "solid" ? { backgroundColor: token("background") } : undefined}
          ios={{
            headerRightItems: [
              { key: "scheme", symbol: "circle.lefthalf.filled", label: "Toggle color scheme", onPress: toggleScheme },
            ],
          }}
        >
          <View class="flex-1 bg-background">
            <Arrival id={props.id}>{props.page()}</Arrival>
          </View>
        </NavPage>
      )}
    </NavStack>
  );
}

/** SH1 and SH2 on the iPhone. A tab is made on its first visit and kept, as UITabBarController does. */
export function PhoneShell(props: { pages: Pages }) {
  const seen = new Set<ScreenId>();
  const visited = computed(() => [...seen.add(screen())]);
  return (
    <View class="flex-1 bg-background">
      {SCREENS.map(({ id, title }) => (
        <If when={visited().includes(id)}>
          <View class="absolute inset-0" style={{ display: screen() === id ? "flex" : "none" }}>
            <Tab id={id} title={title} page={props.pages[id]} />
          </View>
        </If>
      ))}
      <TabBar
        testID="tabs"
        items={SCREENS.map(({ title, symbol }) => ({ title, icon: symbol }))}
        selectedIndex={SCREENS.findIndex(({ id }) => id === screen())}
        onChange={({ index }) => goto(SCREENS[index].id)}
        class="absolute inset-x-0 bottom-0"
      />
      <DetailSheet />
    </View>
  );
}

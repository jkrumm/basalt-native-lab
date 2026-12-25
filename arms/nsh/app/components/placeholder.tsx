import { platform, Text, View } from "nsh";
import { Button } from "nsh/base";
import { announceReady, detail, react, type ScreenId } from "../store";

/** What a page shows until its own row builds it. */
export function Placeholder(props: { id: ScreenId; title: string }) {
  announceReady(props.id);
  const showDetail = () =>
    react(() => detail.set({ title: props.title, body: () => <Text class="text-foreground">No details yet.</Text> }));
  return (
    <View testID={`page-${props.id}`} class="flex-1 items-center justify-center gap-4">
      <Text role="header" class="text-2xl font-semibold text-foreground">
        {props.title}
      </Text>
      <If when={!platform.desktop}>
        <Button onPress={showDetail} class="rounded-lg bg-primary px-4 py-2 active:opacity-80">
          <Text class="text-primary-foreground">Details</Text>
        </Button>
      </If>
    </View>
  );
}

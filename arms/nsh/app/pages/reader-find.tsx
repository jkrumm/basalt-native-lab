// R5, own-drawn: the query is the shell's search field (a native text field, so any input method composes); this bar
// counts the matches and steps through them.
import { Text, View } from "nsh";
import { Button } from "nsh/base";

export function FindBar(props: { count: number; current: number; step: (by: 1 | -1) => void }) {
  return (
    <View testID="reader-find" class="flex-row items-center gap-2 border-b border-border bg-surface-raised px-4 py-1">
      <Text testID="reader-find-count" class="flex-1 text-sm text-muted-foreground">
        {props.count ? `${props.current + 1} of ${props.count}` : "No matches"}
      </Text>
      <Step id="previous" label="Find Previous" glyph="↑" onPress={() => props.step(-1)} />
      <Step id="next" label="Find Next" glyph="↓" onPress={() => props.step(1)} />
    </View>
  );
}

function Step(props: { id: string; label: string; glyph: string; onPress: () => void }) {
  return (
    <Button
      testID={`reader-find-${props.id}`}
      accessibilityLabel={props.label}
      onPress={props.onPress}
      class="size-8 items-center justify-center rounded-lg hover:bg-muted active:opacity-70"
    >
      <Text class="text-base text-foreground">{props.glyph}</Text>
    </Button>
  );
}

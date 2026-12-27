// C2: every card with a due date under its group; a row opens the Board on it.
import { computed, List, Text, View } from "nsh";
import * as board from "../board/model";
import { badge, dayOf, groups } from "../due";
import { announceReady, goto, query } from "../store";

type Row = { key: string; heading: string; count: number } | { key: string; card: board.Card };

function open(id: number): void {
  // A search left in the toolbar would hide the card from its column.
  query.set("");
  goto("board");
  board.show(id);
}

export function Due() {
  announceReady("due", board.loaded);
  board.load();
  const rows = computed((): Row[] =>
    groups(board.allCards(), dayOf(new Date())).flatMap(({ title, cards }) => [
      { key: title, heading: title, count: cards.length },
      ...cards.map((card) => ({ key: String(card.id), card })),
    ]),
  );

  const line = (row: () => Row) => {
    const heading = () => {
      const item = row();
      return "heading" in item ? item : undefined;
    };
    const card = () => {
      const item = row();
      return "card" in item ? item.card : undefined;
    };
    return (
      <View>
        <If when={heading() !== undefined}>
          <View class="h-10 flex-row items-end justify-between px-4 pb-1">
            <Text role="header" class="text-sm font-semibold text-foreground">
              {heading()?.heading}
            </Text>
            <Text class="text-xs text-muted-foreground">{heading()?.count}</Text>
          </View>
        </If>
        <If when={card() !== undefined}>
          <View
            testID={`due-row-${card()?.id}`}
            role="button"
            accessibilityLabel={`${card()?.title}, due ${badge(card()?.due ?? "2000-01-01")}`}
            onPress={() => {
              const found = card();
              if (found) open(found.id);
            }}
            class="mx-2 h-11 flex-row items-center gap-3 rounded-lg border border-border bg-card px-3 active:opacity-70"
          >
            <Text class="flex-1 line-clamp-1 text-sm text-foreground">{card()?.title}</Text>
            <Text class="text-xs text-muted-foreground">{badge(card()?.due ?? "2000-01-01")}</Text>
          </View>
        </If>
      </View>
    );
  };

  return (
    <View testID="page-due" role="group" accessibilityLabel="Due" class="flex-1 bg-background">
      <If when={board.loaded() && rows().length === 0}>
        <Text class="p-8 text-center text-sm text-muted-foreground">No card has a due date.</Text>
      </If>
      <List
        each={rows()}
        keyExtractor={(row) => row.key}
        estimatedItemSize={44}
        contentStyle={{ paddingBottom: 100 }}
        class="flex-1"
      >
        {line}
      </List>
    </View>
  );
}

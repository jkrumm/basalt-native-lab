// B4: Cmd-K on the Mac, a search sheet on the iPhone. nsh's own filter is a substring match, so the rows are ranked here.
import { computed, List, platform, signal, Text, View } from "nsh";
import { Command, type CommandItem, Dialog, Input, Sheet } from "nsh/base";
import { ACTIONS, paletteOpen } from "../actions";
import { react, reactTyped } from "../store";
import { cards, columns, show } from "./model";
import { search } from "./search";

const LIMIT = 30;
const query = signal("");

interface Row {
  id: string;
  label: string;
  hint: string;
  run: () => void;
}

function rows(): Row[] {
  const commands = ACTIONS.filter(({ id }) => id !== "board.search" && id !== "find").map(
    ({ id, title, run }): Row => ({ id, label: title, hint: "Command", run }),
  );
  const found = columns().flatMap(({ id: column, title }) =>
    (cards()[column] ?? []).map(({ id, title: label }): Row => ({ id: `card-${id}`, label, hint: title, run: () => show(id) })),
  );
  return [...commands, ...found];
}

/** Built only while the palette is open: 800 cards are not ranked behind a closed one. */
const results = computed(() => (paletteOpen() ? search(query(), rows(), ({ label }) => label, LIMIT) : []));

export function close(): void {
  query.set("");
  paletteOpen.set(false);
}

function pick(id: string | undefined): void {
  const row = results().find((candidate) => candidate.id === id);
  if (!row) return;
  react(close);
  row.run();
}

function Line(props: { row: Row | undefined }) {
  return (
    <View class="flex-1 flex-row items-center gap-3">
      <Text class="flex-1 line-clamp-1 text-sm text-foreground">
        {props.row?.label}
      </Text>
      <Text class="text-xs text-muted-foreground">{props.row?.hint}</Text>
    </View>
  );
}

const byId = (id: string) => results().find((row) => row.id === id);
const items = (): CommandItem[] => results().map(({ id, label }) => ({ id, label }));
const type = (value: string) => reactTyped(() => query.set(value));
const dismiss = ({ open }: { open: boolean }) => {
  if (!open) react(close);
};

export function Palette() {
  return platform.desktop ? (
    <Dialog
      open={paletteOpen()}
      onOpenChange={dismiss}
      accessibilityLabel="Search cards"
      animation="none"
      class="mt-24 w-[560px] self-center overflow-hidden rounded-xl border border-border bg-popover"
      backdropClass="bg-black/30"
    >
      <Command
        items={items()}
        query={query()}
        filterable={false}
        onQueryChange={({ query: next }) => type(next)}
        onSelect={({ id }) => pick(id)}
        onCancel={() => react(close)}
        autoFocus
        placeholder="Search cards and commands"
        accessibilityLabel="Cards and commands"
        searchAccessibilityLabel="Search cards"
        searchBarClass="border-b border-border px-3"
        searchClass="h-11 flex-1 text-sm text-foreground placeholder:text-muted-foreground"
        listClass="p-1"
        itemClass="h-8 flex-row items-center rounded-md px-2 focus:bg-accent"
        class="h-[360px]"
        renderItem={(entry) => <Line row={byId(entry.id)} />}
      />
    </Dialog>
  ) : (
    <Sheet
      open={paletteOpen()}
      onOpenChange={dismiss}
      detents={["large"]}
      closeOnSwipe
      grabber
      grabberClass="h-1.5 w-9 self-center rounded-full bg-border"
      grabberAccessibilityLabel="Resize"
      accessibilityLabel="Search cards"
      popupClass="gap-2 rounded-t-2xl bg-popover pt-2 pb-[env(safe-area-inset-bottom)]"
      backdropClass="bg-black/40"
    >
      <Input
        testID="search-input"
        accessibilityLabel="Search cards"
        placeholder="Search cards"
        value={query()}
        onChange={({ value }) => type(value)}
        onSubmit={() => pick(results()[0]?.id)}
        autoFocus
        autoCorrect={false}
        autoCapitalize="none"
        returnKeyType="go"
        class="mx-4 h-10 rounded-lg bg-surface-field px-3 text-base text-foreground placeholder:text-muted-foreground"
      />
      <List each={results()} keyExtractor={(row) => row.id} estimatedItemSize={44} class="flex-1">
        {(row) => (
          <View role="button" accessibilityLabel={row().label} onPress={() => pick(row().id)} class="min-h-11 flex-row px-4 active:opacity-70">
            <Line row={row()} />
          </View>
        )}
      </List>
    </Sheet>
  );
}
